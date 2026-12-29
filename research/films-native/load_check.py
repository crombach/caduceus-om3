#!/usr/bin/env python3
"""Checks a card build in om-emu with its real loader: load_check.py CARD_BUILD_DIR OUT_DIR

CARD_BUILD_DIR is card_build.py's output. The card code loads, films work, edits are saved, the camera starts again with the
card and without it. Exits 1 if one is not as expected.
"""
import json, os, pathlib, shutil, subprocess, sys

HERE = pathlib.Path(__file__).resolve().parent
build, out = (pathlib.Path(p).resolve() for p in sys.argv[1:3])
out.mkdir(parents=True, exist_ok=True)
# check.py's tokens, without its checks
sys.argv = ['check.py', str(out / 'defs')]
source = (HERE / 'check.py').read_text().split('\nFIRST = [')[0]
g = {'__file__': str(HERE / 'check.py'), '__name__': 'defs'}
exec(compile(source, 'check.py', 'exec'), g)
(S1, PICK, BACK, FILM, COLORS, COLOR_1, OPEN, STEP, CLOSE, EDITED, FILMS, TURNS, setting, saved, number) = (g[k] for k in (
    'S1 PICK BACK FILM COLORS COLOR_1 OPEN STEP CLOSE EDITED FILMS TURNS setting saved number').split())
from serve import run
from flashed import BASE

card = out / 'card.omsd'
shutil.copy(pathlib.Path(os.environ['OM3_WORK']) / 'card-blank.omsd', card)
for source, name in (('CADUCEUS-emu.BIN', 'CADUCEUS.BIN'), ('CORE.BIN', 'CORE.BIN'), ('SDFULL.BIN', 'SDFULL.BIN')):
    subprocess.run(['node', f"{os.environ['OM3_EMU']}/bin/card.mjs", 'put', card, build / source, f'OM3MOD/{name}'], check=True,
                   stdout=subprocess.DEVNULL)
task = int(json.loads((build / 'build.json').read_text())['loader_emu']['sl_task'], 16)
final, base = (build / 'main.bin').read_bytes(), BASE
# in before the card code, and after: the menus' setting read, and RAW Data Edit's two hooks
SITES = (0x603f0111, 0x618e5ebc, 0x618e60c6, 0x618e57c3, 0x60548ca2, 0x60549b45)
IN = ' '.join(f'expect:mem:{a:x}={final[a - base:a - base + 5].hex()}' for a in SITES)
OUT, LOAD = 'expect:mem:603f0111=1c', 's1 ' + 'wait ' * 8
EDIT = setting(916, *EDITED[0][:12])


def job(name, tokens, nv=None, card=str(card), env=None):
    return {'image': str(build / 'main-emu.bin'), 'name': name, 'runs': {'x': tokens}, 'nv': nv and str(nv), 'card': card,
            'env': {'OM_WORKER_ENTRY': f'{task:x}', 'CFLUSH_ANY': '1', **(env or {})}}


edited = out / 'save-x.nv'
edited.unlink(missing_ok=True)
first = [job('save', f'{OUT} {LOAD} {IN} {PICK} {FILM} {COLORS} {OPEN} {STEP} {saved(EDITED)} {CLOSE} {EDIT} poweroff'),
         job('colors', f'{LOAD} {IN} {PICK} {FILM} {BACK} {COLOR_1} {COLORS}')]
then = [job('turn-then-card', f'{OUT} cdial:2 wait wait {OUT} cdial:1 wait wait {LOAD} {IN} {number(5)} {EDIT} {saved(EDITED)} {COLORS}', edited),
        job('restart', f'{number(5)} {LOAD} {IN} {EDIT} {saved(EDITED)} ok wait ok wait hold:ok wait wait {saved(FILMS)}', edited),
        # started in video with a film on, before the card code is in: the flashed load gives video COLOR 1, photo the film
        job('video-start', f'{OUT} {setting(1111, 1)} pset:2 wait wait wait {OUT} {setting(1111, 5)} {LOAD} {IN} {number(5)}',
            edited, env={'PSET0': '1'}),
        job('nocard', f'{S1} {OUT} {TURNS[0]} {number(5)} {EDIT} {COLORS}', edited, None)]
bad = 0
for jobs in (first, then):
    if jobs is then and not edited.exists():
        sys.exit('save left no settings to start from')
    for j, lines in zip(jobs, run(out, jobs, 3)):
        ok = any(' rc=0 ' in l for l in lines)
        bad += not ok
        print('pass' if ok else 'FAIL', j['name'], '' if ok else '\n' + '\n'.join(lines), flush=True)
sys.exit(bool(bad))
