#!/usr/bin/env python3
"""The copy engine probe (firmware/src/engprobe.s) in om-emu, with a stand-in for the camera's engine calls.

    python3 research/perf/engprobe_check.py BUILD_DIR

om-emu has no image processor, so the two calls are replaced: `works` copies, `error` returns 40648, `lies` returns 0
and copies nothing. Each time the photo and the tile must come out as they went in, and pb_r must show the bad calls.
"""
import json, os, pathlib, struct, subprocess, sys, tempfile
import numpy as np

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parents[1]
sys.path.insert(0, str(REPO / 'tools/test'))
from emu_test import elf_symbols

ENG_CP, ENG_FL, PB_N = 0x604b0d0b, 0x604b0d41, 15
FRAME = 0xa8000000                                # emu_hl.mjs puts the picture there
LOOP = {'cp': ' mov (68,sp),a1\n lsr 2,d0\n1:\n mov (a1),d1\n inc4 a1\n mov d1,(a0)\n inc4 a0\n add -1,d0\n bne 1b\n',
        'fl': ' lsr 2,d0\n1:\n mov d1,(a0)\n inc4 a0\n add -1,d0\n bne 1b\n'}
RET = {'cp': ' ret [d2,a2],64\n', 'fl': ' ret [d2,d3,a2,a3],136\n'}
ENGINES = {'works': lambda k: LOOP[k] + ' clr d0\n' + RET[k], 'error': lambda k: ' mov 40648,d0\n' + RET[k],
           'lies': lambda k: ' clr d0\n' + RET[k]}
PHOTO_ENG, TILE_ENG = (8, 9, 10, 11, 12), (0, 1, 2, 3, 7)


def assemble(src, d):
    tc = pathlib.Path(os.environ['OM3_TOOLCHAIN'])
    (d / 'e.s').write_text(' .text\n' + src)
    subprocess.run([tc / 'gas/as-new', '-o', d / 'e.o', d / 'e.s'], check=True)
    subprocess.run([tc / 'ld/ld-new', '-Ttext', '0', '-e', '0', '-o', d / 'e.elf', d / 'e.o'], check=True)
    subprocess.run([tc / 'binutils/objcopy', '-O', 'binary', '-j', '.text', d / 'e.elf', d / 'e.bin'], check=True)
    return (d / 'e.bin').read_bytes().hex()


def main():
    build = pathlib.Path(sys.argv[1]).resolve()
    sym = elf_symbols(build / 'p.elf')
    d = pathlib.Path(tempfile.mkdtemp(prefix='engprobe-'))
    rng = np.random.default_rng(217)
    photo = rng.integers(0, 256, 512 * 1536, np.uint8).tobytes()
    half = rng.integers(0, 256, 768 * 3072, np.uint8).tobytes()
    (d / 'photo.in').write_bytes(photo)
    (d / 'tile.in').write_bytes(half + half)
    cases = []
    for eng, code in ENGINES.items():
        pokes = [[ENG_CP, assemble(code('cp'), d)], [ENG_FL, assemble(code('fl'), d)], [sym['hr_busy'], '00'],
                 [sym['pb_r'], '00' * 16 * PB_N], [sym['pb_err'], '00' * 4], [sym['pb_cmpn'], '00' * 4], [sym['tg_bad'], '00']]
        assert len(pokes[0][1]) // 2 <= ENG_FL - ENG_CP
        peek = [[sym['pb_r'], 16 * PB_N], [sym['pb_err'], 4], [sym['pb_cmpn'], 4], [sym['tg_bad'], 1], [sym['hr_busy'], 1]]
        common = {'pokes': pokes, 'peek': peek, 'max': 60000000}
        cases += [{'name': f'photo/{eng}', 'in': str(d / 'photo.in'), 'out': str(d / f'photo-{eng}.out'), 'W': 768, 'H': 512,
                   'pitch': 1536, 'level': 0, 'fn': sym['pb_pic'], 'frame': 24, **common},
                  {'name': f'tile/{eng}', 'in': str(d / 'tile.in'), 'out': str(d / f'tile-{eng}.out'), 'W': 1536, 'H': 1536,
                   'pitch': 3072, 'level': FRAME, 'fn': sym['pb_tile'], 'frame': 24, **common}]

    def boot(k):
        (d / f's{k}.json').write_text(json.dumps({'flush': sym['FLUSH'], 'lock': sym['LOCK'], 'unlock': sym['UNLOCK'],
                                                  'cases': cases[k::3]}))
        return subprocess.Popen(['node', REPO / 'research/halation/emu_hl.mjs', os.environ['OM3_EMU'], build / 'main.bin',
                                 os.environ['OM3_CARD'], d / f's{k}.json', d / f'r{k}.json'],
                                env={**os.environ, 'OM_EMU_MODEL': 'E147'}, stdout=subprocess.DEVNULL)
    if any(p.wait() for p in [boot(k) for k in range(3)]):
        sys.exit('emu_hl.mjs failed')
    bad = 0
    for o in sorted((o for k in range(3) for o in json.loads((d / f'r{k}.json').read_text())), key=lambda o: o['name']):
        what, eng = o['name'].split('/')
        same = (d / f'{what}-{eng}.out').read_bytes() == (d / f'{what}.in').read_bytes()
        rows = list(struct.iter_unpack('<4I', bytes.fromhex(o['peek'][0])))
        calls, bads = [r[2] for r in rows], [r[3] for r in rows]
        err, put_back = (struct.unpack('<I', bytes.fromhex(x))[0] for x in o['peek'][1:3])
        engine = PHOTO_ENG if what == 'photo' else TILE_ENG
        ran = [i for i in engine if calls[i]]
        ok = o['done'] and o['regsBack'] and o['guard'] and o['peek'][4] == '00' and err == (40648 if eng == 'error' else 0)
        if eng == 'works':
            ok = ok and same and ran == list(engine) and not any(bads) and o['peek'][3] == '00' and put_back == 0
        else:
            ok = ok and all(bads[i] for i in ran) and (same and put_back == 1 if what == 'photo' else o['peek'][3] == '01')
        bad += not ok
        print(f'{"ok" if ok else "FAIL":5}{o["name"]:14} same {same} calls {calls} bad {bads} err {err} back {put_back} '
              f'tg_bad {o["peek"][3]} steps {o["steps"]:,} maxlock {o["maxLock"]:,} done {o["done"]} regs {o["regsBack"]}')
    sys.exit(bad != 0)


if __name__ == '__main__':
    main()
