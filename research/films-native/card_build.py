#!/usr/bin/env python3
"""The #203 prototype as SD card files, for a camera that runs the loader: stock 1.1 and the two films, nothing else of ours.

card_build.py SD_BUILD_DIR OUT_DIR

SD_BUILD_DIR is build_sd.py's output for the loader that is flashed: its image is what the card code checks the camera's
memory against. OUT_DIR gets CADUCEUS.BIN, and CORE.BIN and SDFULL.BIN copied from SD_BUILD_DIR. CADUCEUS-emu.BIN is for
om-emu only, with SD_BUILD_DIR's main-emu.bin.
"""
import hashlib, os, pathlib, re, shutil, struct, subprocess, sys

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1] / 'firmware/sdcard'))
import build_sd as sd
import sdcard as sdc

LABEL = b'films-native 203'
END_4, END_6 = sdc.END_WORDS
END_4_ROOM = 16                      # the format needs a block in section 4 too: blank bytes past its end


def release(stock, flashed, out):
    """The image the camera must end up with: the flashed one without the loader, with the prototype."""
    made = subprocess.run([sys.executable, HERE / 'proto.py', out], check=True, stdout=subprocess.PIPE, text=True,
                          env={**os.environ, 'OM3_MAIN': str(flashed)}).stdout
    code_end = int(re.search(r'\.\.(0x\w+)', made)[1], 16)
    m = bytearray(out.read_bytes())
    o = lambda adr: adr - sdc.BASE
    site, was = sd.SITE
    m[o(site):o(site) + len(was)] = was
    for lo, hi in (sdc.EXT1, sdc.EXT4):
        m[o(lo):o(hi)] = stock[o(lo):o(hi)]
    end_4 = struct.unpack_from('<I', m, o(END_4))[0]
    assert set(m[o(end_4):o(end_4) + END_4_ROOM]) == {0xff}
    struct.pack_into('<I', m, o(END_4), end_4 + END_4_ROOM)
    struct.pack_into('<I', m, o(END_6), (code_end + 15) & ~15)
    return bytes(m)


if __name__ == '__main__':
    src, out = (pathlib.Path(p).resolve() for p in sys.argv[1:3])
    out.mkdir(parents=True, exist_ok=True)
    stock = pathlib.Path(os.environ['OM3_MAIN']).read_bytes()
    assert hashlib.sha256(stock).hexdigest() == sd.MAIN_SHA
    rel = release(stock, src / 'main.bin', out / 'main.bin')
    (out / 'main.bin').write_bytes(rel)
    for image, name in (('main.bin', 'CADUCEUS.BIN'), ('main-emu.bin', 'CADUCEUS-emu.BIN')):
        data, info = sdc.caduceus(stock, rel, (src / image).read_bytes(), LABEL, fmt=2)
        (out / name).write_bytes(data)
        print(name, hashlib.sha256(data).hexdigest(), info)
    for name in ('CORE.BIN', 'SDFULL.BIN'):
        shutil.copy(src / name, out / name)
