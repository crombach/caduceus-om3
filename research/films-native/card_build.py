#!/usr/bin/env python3
"""The #203 prototype for a camera: a loader to flash, and SD card files. Stock 1.1 and the films, nothing else of ours.

card_build.py SD_BUILD_DIR OUT_DIR

SD_BUILD_DIR is build_sd.py's output. OUT_DIR gets:
  E1479999.BIN      the firmware to flash: that build's loader and the films' flashed part (flashed.py)
  CADUCEUS.BIN      the card code for it, with CORE.BIN and SDFULL.BIN from SD_BUILD_DIR
  main-emu.bin, CADUCEUS-emu.BIN    the same two for om-emu only

The loader moves up behind the films' part. Its hook then differs from every other build's, so the card code of another
build does not match the camera's memory and changes nothing. It would overwrite the films' part while that is in use.
"""
import hashlib, json, os, pathlib, re, shutil, struct, subprocess, sys

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1] / 'firmware/sdcard'))
import build_sd as sd
import sdcard as sdc

import flashed as films
from flashed import BASE

LABEL = b'films-native 203'
END_4, END_6 = sdc.END_WORDS
END_4_ROOM = 16                      # the format needs a block in section 4 too: blank bytes past its end


def off(adr):
    return adr - BASE


def without_loader(m, stock):
    """m, a main image with a loader, with the loader's places as in the stock image"""
    m = bytearray(m)
    for lo, hi in ((sd.SITE[0], sd.SITE[0] + len(sd.SITE[1])), sdc.EXT1, sdc.EXT4):
        m[off(lo):off(hi)] = stock[off(lo):off(hi)]
    return m


def release(base, out):
    """The image the camera ends up with: base with the prototype"""
    (out / 'base.bin').write_bytes(base)
    made = subprocess.run([sys.executable, HERE / 'proto.py', out / 'main.bin'], check=True, stdout=subprocess.PIPE,
                          text=True, env={**os.environ, 'OM3_MAIN': str(out / 'base.bin')}).stdout
    (out / 'base.bin').unlink()
    code_end = int(re.search(r'\.\.(0x[0-9a-f]+)\s*$', made)[1], 16)
    m = bytearray((out / 'main.bin').read_bytes())
    end_4 = struct.unpack_from('<I', m, off(END_4))[0]
    assert set(m[off(end_4):off(end_4) + END_4_ROOM]) == {0xff}
    struct.pack_into('<I', m, off(END_4), end_4 + END_4_ROOM)
    struct.pack_into('<I', m, off(END_6), (code_end + 15) & ~15)
    (out / 'main.bin').write_bytes(m)
    return bytes(m)


def to_flash(base, out, emu):
    """The image the camera is flashed with -> it, the loader's symbols"""
    m = bytearray(base)
    films_end, _ = films.add(m)
    sd.EXT1 = (films_end, sdc.EXT1[1])
    sdc.TAILS = [t for t in sdc.TAILS if t != films.EXT2]     # flashed, so the card code has nothing to write there
    symbols = sd.loader(os.environ['OM3_TOOLCHAIN'], out, m, emu)
    return bytes(m), symbols


def package(official, m):
    """The official firmware file with the main image m, as build_sd.py packs it"""
    parts = sd.parse(official)
    main = parts[0]
    trailer = bytearray(main['trl'])
    struct.pack_into('<I', trailer, 28, 0)
    total = sum(sd.wordsum(x) for x in (main['hdr'], m, bytes(trailer)))
    struct.pack_into('<I', trailer, 28, -total & 0xffffffff)
    pkg = main['hdr'] + sd.encode(m) + bytes(trailer) + b''.join(p['hdr'] + p['enc'] + p['trl'] for p in parts[1:])
    again = sd.parse(pkg)
    assert len(pkg) == len(official) and all(p['checksum_ok'] for p in again)
    assert [p['dec'] for p in again] == [m] + [p['dec'] for p in parts[1:]]
    return pkg


if __name__ == '__main__':
    src, out = (pathlib.Path(p).resolve() for p in sys.argv[1:3])
    out.mkdir(parents=True, exist_ok=True)
    stock = pathlib.Path(os.environ['OM3_MAIN']).read_bytes()
    assert hashlib.sha256(stock).hexdigest() == sd.MAIN_SHA
    official = pathlib.Path(os.environ['OM3_STOCK']).read_bytes()
    assert hashlib.sha256(official).hexdigest() == sd.STOCK_SHA
    base = without_loader((src / 'main.bin').read_bytes(), stock)
    rel = release(base, out)
    made = {}
    for emu, card in ((False, 'CADUCEUS.BIN'), (True, 'CADUCEUS-emu.BIN')):
        image, symbols = to_flash(base, out, emu)
        made[card], info = sdc.caduceus(stock, rel, image, LABEL, fmt=2)
        print(card, info)
        if emu:
            made['main-emu.bin'] = image
            (out / 'build.json').write_text(json.dumps({'loader_emu': {'sl_task': hex(symbols['sl_task'])}}))
        else:
            made['E1479999.BIN'] = package(official, image)
            made['flashed.bin'] = image
    for name, data in made.items():
        (out / name).write_bytes(data)
        print(name, hashlib.sha256(data).hexdigest())
    for name in ('CORE.BIN', 'SDFULL.BIN'):
        shutil.copy(src / name, out / name)
