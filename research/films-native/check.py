#!/usr/bin/env python3
"""Checks the native film prototype (#203) in om-emu: check.py OUT_DIR [CHECK ...]. WORKERS=N cameras run at a time (default 3,
about 1 GB each).

Builds the prototype from the stock image, so none of our own custom-mode repairs are in it. Prints a line per check and
exits 1 if one is not as expected. The control runs the pick check on the stock image, where it must fail.
"""
import concurrent.futures as cf, os, pathlib, shutil, struct, subprocess, sys

import flashed
from proto_films import FILMS
from serve import job as start
from settings_dump import WORDS

HERE = pathlib.Path(__file__).resolve().parent
PICK = 'ok wait ok wait right wait ok wait menu wait wait s1 wait wait'         # from COLOR 1, the next entry
BACK = PICK.replace('right', 'left')
ASSIGN_C1 = ('menu wait' + ' right wait' * 7 +
             ' ok wait ok wait down wait ok wait ok wait menu wait menu wait menu wait wait s1 wait wait')
DIAL = lambda n: f'mode:{n} wait wait wait s1 wait wait'
C1, P, A = 7, 2, 1


def store(address, *values):
    """A check of the settings store itself (settings_dump.py), one read where the camera's getter needs a call each."""
    return f"expect:mem:{address:x}={struct.pack(f'<{len(values)}i', *values).hex()}"


number = lambda n: f'expect:val:903={n}'                              # the COLOR number, through the getter
setting = lambda i, *values: store(WORDS + 4 * i, *values)
# the first film's values, in the camera's current settings
FILM = ' '.join([number(5), setting(916, *FILMS[0][:12]), setting(7, *FILMS[0][16:18]),
                 setting(1016, FILMS[0][12]), setting(382, FILMS[0][15], FILMS[0][13]),
                 setting(690, FILMS[0][14])])
COLOR_1 = ' '.join([number(1), setting(916, *[0] * 12), setting(7, 0, 0), setting(1016, 0)])
SAT = [[0] * 12, [1, 1, 0, 0, 0, 0, 1, 1, 0, 0, 1, 1], [4] * 5 + [3] + [4] * 6, [-4, 0, 0, 0, -1, -1, -1, 0, 0, 0, 0, -4]]
TONE = [0, 0, 0, 3, 0, -3, 4, 0, -4, -3, 0, 3]                       # highlights, midtones, shadows of COLOR 1-4
COLORS = f'{setting(904, *[0] * 12)} {setting(928, *sum(SAT, []), *TONE)}'      # all 72, as shipped
S1 = 's1 wait wait'

out = pathlib.Path(sys.argv[1]).resolve(); out.mkdir(parents=True, exist_ok=True)
# early: what runs until the card code is in, stock with the flashed part only
stock, film, early = out / 'stock.bin', out / 'film.bin', out / 'early.bin'
shutil.copy(os.environ['OM3_MAIN'], stock)
subprocess.run([sys.executable, HERE / 'proto.py', film], check=True, stdout=subprocess.DEVNULL)
image = bytearray(stock.read_bytes())
flashed.add(image)
early.write_bytes(image)
job = lambda name, image, tokens, nv=None: {'image': str(image), 'name': name, 'runs': {'x': tokens}, 'nv': nv and str(nv)}


def saved(films):
    """A check of the films' values in the camera's settings image"""
    values = sum(films, [])
    return f"expect:mem:{flashed.SAVED + flashed.SAVED_VALUES:x}={struct.pack(f'{len(values)}b', *values).hex()}"


def edits(film_no):
    """Changes three rows of a film and resets them. Each step changes this film's values only, never a COLOR."""
    rows = [list(f) for f in FILMS]
    r = rows[film_no]
    SATURATION, SHADING, SHADOWS = 0, 12, 15               # places in a film's values
    kept = lambda: f'{saved(rows)} {COLORS}'
    pick = PICK.replace('right wait', 'right wait ' * (film_no + 1))
    t = [S1, pick, number(5 + film_no), 'ok wait ok wait down wait main+1 wait']
    r[SATURATION] += 1
    t += [kept(), 'down wait main+1 wait']
    r[SHADOWS] += 1
    t += [kept(), 'hold:ok wait wait']
    r[SHADOWS] -= 1
    t += [kept(), 'down wait main+1 wait']
    r[SHADING] += 1
    t += [kept(), 'hold:ok wait wait', kept(), 'up wait up wait up wait hold:ok wait wait']    # OK held on the name
    rows = [list(f) for f in FILMS]
    return ' '.join(t + [kept()])


# one step on the first film's first saturation, saved as the menu closes
EDITED = [[FILMS[0][0] + 1, *FILMS[0][1:]], *FILMS[1:]]
OPEN, STEP, CLOSE = 'ok wait ok wait down wait', 'main+1 wait', f'menu wait menu wait wait {S1}'
TURNS = f'cdial:2 wait wait cdial:1 wait wait {S1}', f'{DIAL(A)} {DIAL(P)}'

# stock: OK held on COLOR 2's Shading Effect row changes nothing (setting 913)
SHADING_HELD = f"{S1} {PICK} ok wait ok wait {'down wait ' * 3}main+1 wait {setting(913, 1)} hold:ok wait wait {setting(913, 1)}"
# What must be drawn, not only stored: the value under the Color Vivid page's wheel, the profile's name in live view
VIVID, NAME = 'expect:ink:625,455,770,495', 'expect:ink:800,372,897,398'
PAGES = ' '.join(f'{number(n)} ok wait wait ok wait wait down wait {VIVID} up wait menu wait menu wait wait {S1} {NAME} {go}'
                 for n, go in ((1, PICK), (5, PICK), (6, '')))              # COLOR 1, then each film
FIRST = [
    job('pages', film, f'{S1} {PAGES}'),
    job('edits-film-1', film, edits(0)),
    job('edits-film-2', film, edits(1)),
    job('stock-shading-held', stock, SHADING_HELD),
    job('pick', film, f'{S1} {PICK} {FILM} {COLORS} poweroff'),
    job('custom-mode', film, f'{S1} {PICK} {ASSIGN_C1} {BACK} {COLOR_1} {DIAL(C1)} {FILM} {DIAL(P)} {COLOR_1} {COLORS} poweroff'),
    job('dials', film, f'{S1} {PICK} cdial:2 wait wait {S1} {setting(897, 898)} {number(0)} cdial:1 wait wait {S1} {FILM} {DIAL(A)} {FILM}'),
    job('edit-saved', film, f'{S1} {PICK} {OPEN} {STEP} {saved(EDITED)} {CLOSE} poweroff'),
    job('edit-other-films', film, f'{S1} {PICK} {OPEN} {STEP} {saved(EDITED)} poke:{flashed.SAVED:x}=00000000 {CLOSE} poweroff'),
    job('control', stock, f'{S1} {PICK} {FILM}'),
]
THEN = [
    job('power-cycle', film, f'{FILM} {S1} {FILM} {COLORS}', out / 'pick-x.nv'),
    job('stock-starts-on-a-film', stock, f'{S1} {COLORS} {BACK} {number(3)} {setting(916, 4)} {COLORS}', out / 'pick-x.nv'),
    job('stock-turns-to-c1-film', stock, f'{S1} {COLOR_1} {DIAL(C1)} {number(4)} {DIAL(P)} {COLOR_1} {COLORS}',
        out / 'custom-mode-x.nv'),
    job('edit-kept', film, f'{S1} {saved(EDITED)} {setting(916, *EDITED[0][:12])} {COLORS} '
        f'ok wait ok wait hold:ok wait wait {saved(FILMS)} {setting(916, *FILMS[0][:12])}', out / 'edit-saved-x.nv'),
    job('other-films-as-built', film, f'{S1} {PICK.replace('right', 'up wait right')} {number(6)} {saved(FILMS)} {BACK} {FILM}', out / 'edit-other-films-x.nv'),
    # the dials before the card code is in: the film stays on with its values
    job('early-turns', early, f'{TURNS[0]} {number(5)} {TURNS[1]} {FILM} {COLORS} poweroff', out / 'pick-x.nv'),
    job('after-early-turns', film, f'{S1} {FILM} {COLORS}', out / 'early-turns-x.nv'),
    job('early-turns-control', stock, f'{TURNS[0]} {number(4)}', out / 'pick-x.nv'),
    # no card: another COLOR can be picked, and a custom mode with the film does no harm
    job('no-card-pick', early, f'{S1} {FILM} {COLORS} {BACK} {number(4)} {setting(916, -4)} {COLORS}', out / 'pick-x.nv'),
    job('no-card-c1', early, f'{S1} {COLOR_1} {DIAL(C1)} {FILM} {DIAL(P)} {COLOR_1} {COLORS}', out / 'custom-mode-x.nv'),
]
CONTROL_FAILS_ON = 'expect:val 903: 2, not 5'     # the control must fail on the COLOR number, not on something else

named = set(sys.argv[2:])
if named:                                               # only the checks named, and the ones they start from
    unknown = named - {j['name'] for j in FIRST + THEN}
    if unknown:
        sys.exit(f"no such check: {' '.join(sorted(unknown))}")
    for j in reversed(THEN):                            # a check stands after the one it starts from
        if j['name'] in named:
            named.add(pathlib.Path(j['nv']).name.removesuffix('-x.nv'))
    FIRST, THEN = ([j for j in jobs if j['name'] in named] for jobs in (FIRST, THEN))


def check(j):
    if j['nv'] and not pathlib.Path(j['nv']).exists():
        return j, False, [f"no settings file to start from: {j['nv']}"]
    lines = start(out, j)
    failed = not any(' rc=0 ' in l for l in lines)
    if j['name'] == 'control':
        return j, failed and any(CONTROL_FAILS_ON in l for l in lines), lines
    return j, not failed, lines


for j in THEN:                                          # an earlier run's settings must not stand in for this run's
    pathlib.Path(j['nv']).unlink(missing_ok=True)
bad = 0
with cf.ThreadPoolExecutor(int(os.environ.get('WORKERS', 3))) as ex:
    todo, waiting = {ex.submit(check, j) for j in FIRST}, list(THEN)
    while todo:
        done, todo = cf.wait(todo, return_when=cf.FIRST_COMPLETED)
        for f in done:
            j, ok, lines = f.result()
            bad += not ok
            print(f"{'pass' if ok else 'FAIL'} {j['name']}", flush=True)
            if not ok:
                print('\n'.join(lines))
            for k in [k for k in waiting if k['nv'] == str(out / f"{j['name']}-x.nv")]:
                waiting.remove(k)
                todo.add(ex.submit(check, k))
sys.exit(bool(bad))
