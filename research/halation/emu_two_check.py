#!/usr/bin/env python3
"""Two photos' Halation at the same moment in om-emu: each keeps its own glow, grey for black and white, else color.

    OM3_EMU=... OM3_CARD=... python3 research/halation/emu_two_check.py BUILD_DIR [--out DIR] [--card CARD]

The first photo's pass runs up to the end of its map. There a second photo's pass runs to its end, as from another task,
then the first goes on. Both must equal their models. `radius`: the first has the work area, the second takes Bloom.
`bloom`: the area is taken, both take Bloom. A grey glow is the model's brightness with the photo's own Cb / Cr.
"""
import argparse, json, os, pathlib, subprocess, sys, tempfile
import numpy as np

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE)); sys.path.insert(0, str(HERE.parents[1] / 'tools/test'))
import emu_check, hr_model, model
from emu_test import elf_symbols

FRAME, MEDIUM, GREY, MAP_DONE = 'small5', 2, 0x400, 2      # MAP_DONE: hl_tk's d0 once the map is made


def expected(buf, W, H, pitch, level, bloom, grey):
    e = buf.copy()
    model.halate(e, W, H, pitch, level) if bloom else hr_model.halate(e, W, H, pitch, level, MEDIUM)
    if grey:
        e.reshape(-1)[1::2] = buf.reshape(-1)[1::2]
    return e.tobytes()


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('build', type=pathlib.Path)
    ap.add_argument('--out', type=pathlib.Path)
    ap.add_argument('--card', default=os.environ.get('OM3_CARD'))
    a = ap.parse_args()
    out = (a.out or pathlib.Path(tempfile.mkdtemp(prefix='halation-two-'))).resolve()
    out.mkdir(parents=True, exist_ok=True)
    sym = elf_symbols(a.build / 'p.elf')
    make, level = emu_check.CASES[FRAME]
    buf, W, H, pitch = make()
    buf = np.ascontiguousarray(buf, np.uint8)
    (out / 'in').write_bytes(buf.tobytes())
    size = {'in': str(out / 'in'), 'W': W, 'H': H, 'pitch': pitch}
    word = lambda grey: level | MEDIUM << 8 | (GREY if grey else 0)
    cases, want = [], {}
    for first in ('radius', 'bloom'):
        for grey in (False, True):
            n = f'{first}-{"grey" if grey else "color"}-first'
            cases.append({'name': n, **size, 'out': str(out / f'{n}.1'), 'level': word(grey), 'max': 20000000,
                          'pokes': [[sym['hr_busy'], '01' if first == 'bloom' else '00']],
                          'second': {**size, 'at': sym['hl_tk'], 'd0': MAP_DONE, 'out': str(out / f'{n}.2'), 'level': word(not grey)}})
            want[n] = (expected(buf, W, H, pitch, level, first == 'bloom', grey), expected(buf, W, H, pitch, level, True, not grey))
    (out / 'spec.json').write_text(json.dumps({'hl_run': sym['hl_sel'], 'flush': sym['FLUSH'], 'lock': sym['LOCK'],
                                               'unlock': sym['UNLOCK'], 'cases': cases}))
    r = subprocess.run(['node', HERE / 'emu_hl.mjs', os.environ['OM3_EMU'], a.build / 'main.bin', a.card, out / 'spec.json',
                        out / 'res.json'], env={**os.environ, 'OM_EMU_MODEL': 'E147'}, capture_output=True, text=True)
    if r.returncode:
        sys.exit(f'emu_hl.mjs exit {r.returncode}: {r.stderr[-1500:]}')
    bad = 0
    for o in json.loads((out / 'res.json').read_text()):
        clean = o['done'] and o['regsBack'] and o['guard'] and (o['second'] or {}).get('done')
        for k, photo in enumerate(('first', 'second')):
            same = clean and (out / f'{o["name"]}.{k + 1}').read_bytes() == want[o['name']][k]
            bad += not same
            print(f'{"exact" if same else "DIFF":6}{o["name"]}: the {photo} photo' + ('' if clean else ' (did not come back clean)'))
    sys.exit(bad != 0)


if __name__ == '__main__':
    main()
