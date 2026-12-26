#!/usr/bin/env python3
"""Checks the native film prototype (#203) in om-emu: check.py OUT_DIR [CHECK ...]. WORKERS=N cameras run at a time (default 3,
about 1 GB each).

Builds the prototype from the stock image, so none of our own custom-mode repairs are in it. Prints a line per check and
exits 1 if one is not as expected. The controls run a check on the stock image, where it must fail.
"""
import concurrent.futures as cf, json, os, pathlib, shutil, struct, subprocess, sys

import flashed
from proto_films import FILMS
from serve import job as start
from settings_dump import WORDS

HERE = pathlib.Path(__file__).resolve().parent
TURN = lambda way, n=1: f"ok wait ok wait {f'{way} wait ' * n}ok wait menu wait wait s1 wait wait"
PICK, BACK = TURN('right', 4), TURN('left', 4)          # from COLOR 1 to the first film, and back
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
    pick = TURN('right', 4 + film_no)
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
SHADING_HELD = f"{S1} {TURN('right')} ok wait ok wait {'down wait ' * 3}main+1 wait {setting(913, 1)} hold:ok wait wait {setting(913, 1)}"
# What must be drawn, not only stored: the value under the Color Vivid page's wheel, the profile's name in live view
VIVID, NAME = 'expect:ink:625,455,770,495', 'expect:ink:800,372,897,398'
PAGES = ' '.join(f'{number(n)} ok wait wait ok wait wait down wait {VIVID} up wait menu wait menu wait wait {S1} {NAME} {go}'
                 for n, go in ((1, PICK), (5, TURN('right')), (6, '')))              # COLOR 1, then each film
# every film from the list, by its number and its values: on from COLOR 4, and back from COLOR 1 to the last one
AT = [f'{number(5 + n)} {setting(916, *f[:12])}' for n, f in enumerate(FILMS)]
HALF = len(FILMS) // 2
UP = ' '.join(f"{TURN('right', 1 if n else 4)} {at}" for n, at in enumerate(AT[:HALF]))
DOWN = ' '.join(f"{TURN('left')} {at}" for at in AT[:HALF - 1:-1])
# COLOR 2, whose settings the films go by, is still its own: an edit is in setting 940 and in no film
COLOR_2 = (f"{TURN('right')} {number(2)} {setting(916, *SAT[1])} {OPEN} {STEP} "
           f"{setting(940, SAT[1][0] + 1, *SAT[1][1:])} {saved(FILMS)}")
PLACES, STORES = 0x6062555c, 0x632a990c        # stock: a setting's {store, place in it}, and a store's {id, size, address}


def poke(i, value):
    """A value into setting i as the camera keeps it: the low bits of a store's id say how many bytes, 0 for 1"""
    id, place = struct.unpack_from('<HH', stock.read_bytes(), PLACES + 4 * i - flashed.BASE)
    size = id & 7 or 1
    return f'poke:{STORES + 8 * (id >> 4) + 4:x}+{place * size:x}*={(value % 256 ** size).to_bytes(size, 'little').hex()}'


HIDE = f'{poke(1073, 0)} {poke(1075, 0)} expect:val:1073=0 expect:val:1075=0'    # COLOR 2 and 4 out of the lists
EDIT_MODES = ' '.join(poke(i, v) for i, v in {504: 11, 1059: 0, 1060: 5, 1061: 0, 505: 11, 1063: 0, 1064: 6, 1065: 0}.items())
# playback's detailed info: the box of the photo's picture mode
LABEL = lambda name: f'fhash:{name}:126,455,226,500'
SHOOT, PLAY, LEAVE = 's2 wait wait wait', 'play wait wait wait', f'play wait wait {S1}'
# a COLOR 1 and a film photo have the same picture mode in the camera's own tags
PHOTOS = (f'{S1} {SHOOT} {PICK} {SHOOT} {PLAY} info wait wait wait {LABEL("film")} left wait wait wait {LABEL("color")} '
          f'expect:fdiff:film:color right wait wait wait {LABEL("again")} expect:fsame:film:again '
          f'{LEAVE} {TURN("right")} {PLAY} {LABEL("later")} expect:fsame:film:later')
# a COLOR 2 photo keeps its label with a film on, whose pictures stand in for COLOR 2's
PHOTO_2 = (f'{S1} {TURN("right")} {SHOOT} {PLAY} info wait wait wait {LABEL("color")} {LEAVE} {TURN("right", 3)} {number(5)} '
           f'{PLAY} {LABEL("later")} expect:fsame:color:later')
# Picture Mode Settings, the page of ticks: its last rows are the films. Up from the first row goes to the last
TICKS = f"menu wait wait {'right wait ' * 8}down wait ok wait wait up wait"
TO_FILM_1, TICKS_CLOSE = 'up wait ' * (len(FILMS) - 1), f'menu wait menu wait menu wait wait {S1}'
HIDDEN = lambda *films: (f"expect:mem:{flashed.SAVED + flashed.SAVED_HIDDEN:x}="
                         f"{bytes(n in films for n in range(1, len(FILMS) + 1)).hex()}")
BRACKETED = lambda *films: (f"expect:mem:{flashed.SAVED + flashed.SAVED_BRACKETED:x}="
                            f"{bytes(n in films for n in range(1, len(FILMS) + 1)).hex()}")
# ART BKT on, with COLOR 2 and films 19 and 20. The settings are poked for what the menu would take a minute for
ART_IDS = struct.unpack_from('<48H', stock.read_bytes(), 0x61529a18 - flashed.BASE)
ART_PAGE = f"menu wait {'right wait ' * 17}{'down wait ' * 4}ok wait ok wait wait up wait ok wait wait down wait ok wait wait up wait"
ART_CLOSE = f'menu wait menu wait menu wait menu wait wait {S1}'
ART_TICKS = ' '.join(poke(i, int(i == 1048)) for i in ART_IDS)
# COLOR 2 with a value of its own for each of a film's, so that its entry, which stock makes, proves the places in one
COLOR_2_VALUES = [*SAT[1], -2, 3, 1, -3, 2, -1]
COLOR_2_POKES = ' '.join(poke(i, v) for i, v in zip((913, 979, 980, 981, 905, 909), COLOR_2_VALUES[12:]))


def bracket_entry(number, values):
    """A profile as the camera writes it into the record of an ART BKT shot (0x60560e9c)"""
    e = bytearray(44)
    e[0], e[13] = 11, number
    struct.pack_into('<hh', e, 2, values[17], values[16])
    struct.pack_into('<12h', e, 14, *values[:12])
    struct.pack_into('<4b', e, 38, values[15], values[13], values[14], 0)
    struct.pack_into('<b', e, 43, values[12])
    return bytes(e)


def bracket_shot(on, *entries, others=0):
    """A shot: its record holds the entries after the profile that is on and the others, and the menu's lists are as long"""
    numbers = lambda n: struct.pack(f'<{n + 1}H', *range(1, n + 1), 0).hex()
    record = b''.join(bracket_entry(*e) for e in entries) + b'\0'
    return (f'atmem:60560d76:a1+{44 * (others + 1):x}={record.hex()} atmem:60cc0e94:a3+0={numbers(others + len(entries) + 1)} '
            f'atmem:60cebead:a2+0={numbers(others + len(entries))} {on} s2 wait wait wait expect:atmem')


SHOWN = 'expect:val:1072=1 expect:val:1073=1 expect:val:1074=1 expect:val:1075=1'
# an edited COLOR 2 and film 1 and a hidden film 2, then the menu's two resets
AGAIN = lambda n: f"{OPEN.replace('down wait', '')} up wait {'right wait ' * n}ok wait menu wait wait {S1}"
RESET_FROM = (f"{S1} {TURN('right')} {OPEN} {STEP} {CLOSE} {AGAIN(3)} {number(5)} {OPEN} {STEP} {CLOSE} "
              f"poke:{flashed.SAVED + flashed.SAVED_HIDDEN + 1:x}=01 poke:{flashed.SAVED + flashed.SAVED_BRACKETED + 1:x}=01 menu wait wait {'right wait ' * 5}ok wait wait")
RESET_DONE = f'up wait ok wait wait wait {COLOR_1} menu wait wait {S1} {COLOR_1}'
# The RAW and JPEG edits' lists: om-emu cannot open their pages, so the page's own code makes each list in a direct call.
# om-emu has no memory copy in one: COPY stands in for it (a0 to, a1 from, d0 bytes; ret [d2,d3,a2,a3],28)
COPY = '9283af00c80cf049f05a45492bffcaf4dff01c'
MAKE_LIST, LIST_MADE, MEMORY_COPY = 0x612cca84, 0x612cd1ab, 0x50002909
EDIT_LISTS = [{'name': str(i), 'pc': MAKE_LIST, 'regs': {'a0': 'B'}, 'stop': [LIST_MADE], 'max': 1000000,
               'mem': [['SP+76', struct.pack('<4H', *[i] * 4).hex()], [MEMORY_COPY, COPY]],
               'read': [['B+56', 2], ['W(B+64)', 4 * 80]]} for i in (504, 505)]


# and the pages' own look at their rows, for a profile's picture: the rows of the list, or with '*' of an edited profile
ROW_LABEL, ROW_LABELED = 0x611c7785, 0x611c782c
EDIT_LISTS += [{'name': f'{pm} {rows}', 'pc': ROW_LABEL, 'regs': {'d0': pm, 'd1': n, 'a0': 'B+512', 'a1': f'W({at})'}, 'stop': [ROW_LABELED],
                'max': 100000, 'mem': [['SP+28', '=B'], ['B', '00' * 64]], 'read': [['B', 4]]}
               for rows, at, n in (('list', 0x615863c4, 48 + len(FILMS)), ('edited', 0x6120151f, 8 + len(FILMS)))
               for pm in (55, flashed.FIRST_PM, flashed.LAST_PM)]
EDIT_PICTURE, FILM_EDIT_PICTURES = 12, 0x7e00 + 7 * len(FILMS)       # stock's type for these, and the first of ours
EDIT_LABELED = [[EDIT_PICTURE, i] for i in (14577, FILM_EDIT_PICTURES, FILM_EDIT_PICTURES + len(FILMS) - 1, 14578,
                                            FILM_EDIT_PICTURES + len(FILMS), FILM_EDIT_PICTURES + 2 * len(FILMS) - 1)]


# the strip of choices on each page, right after its list: the pictures it finds for them. From after its log line, whose
# library call om-emu does not have either, with the page's records in a2 and the strip at (20,sp). SIX stands in for the
# strip's question about the screen (clr d0; ret [d2,a2],16): 6 pictures at once, not 7. UNEDITED does for COLOR 1 to 4's '*'
# (clr d0; ret [d2,d3,a2],16)
SCREEN_ASKED, SIX = 0x612d0093, '00dfa010'
COLOR_EDITED, UNEDITED = 0x6129ba07, '00dfe010'
MAKE_STRIP, STRIP_MADE, STRIP = 0x612cf1fc, 0x612cf672, 'B+4096'
STRIPS = [{'name': f'strip {i}', 'pc': MAKE_STRIP, 'regs': {'a2': records}, 'stop': [STRIP_MADE], 'max': 1000000,
           'mem': [['SP+20', f'={STRIP}'], [STRIP, '00' * 4872], [f'{STRIP}+4816', struct.pack('<H', i).hex()], [f'{STRIP}+4848', '=B'],
                   [f'{STRIP}+4860', struct.pack('<H', page).hex()], [MEMORY_COPY, COPY], [SCREEN_ASKED, SIX], [COLOR_EDITED, UNEDITED]],
           'read': [[f'{STRIP}+4842', 2], [f'W({STRIP}+4852)', 4 * 80]]} for i, page, records in ((504, 219, 0x616475f8), (505, 220, 0x616476a0))]
EDIT_LISTS[:2] = [EDIT_LISTS[0], STRIPS[0], EDIT_LISTS[1], STRIPS[1]]
STRIP_PICTURES = [14520, 14523, 14526, 14529, *range(0x7e00 + len(FILMS) + 1, 0x7e00 + 2 * len(FILMS) - 1)]   # films 2 to 19


EDIT_LISTED = [54, 55, 56, 64, *range(flashed.FIRST_PM + 1, flashed.LAST_PM)]


# RAW Data Edit's development: the values its record gets (from the edit's own settings, then from a number put in the record),
# and the text of the copy. The record is longer than B's room
VALUES_FROM_SETTINGS, VALUES_BY_NUMBER, VALUES_MADE, TEXT_KEPT, TEXT_MADE = 0x618e580d, 0x618e5ebc, 0x618e60cc, 0x618e57c3, 0x618e57c7
RECORD = 'B-65536'
VALUE_FIELDS = ((37648, 2), (37654, 2), (37694, 24), (37722, 1), (38221, 3))
SOURCE_TEXT = b'FILM 5 ColorPlus 200'.ljust(32, b'\0')
RAW_EDIT, JPEG_EDIT, COLOR, NATURAL = 1, 2, 11, 1
TEXTS = ((RAW_EDIT, COLOR, 10, b'FILM 6 Ektar 100'), (RAW_EDIT, COLOR, 2, b''), (RAW_EDIT, NATURAL, 10, b''),
         (JPEG_EDIT, COLOR, 10, SOURCE_TEXT))


def edit_fields(v):
    return [struct.pack('<h', v[16]), struct.pack('<h', v[17]), struct.pack('<12h', *v[:12]), struct.pack('b', v[12]),
            struct.pack('<3b', v[15], v[13], v[14])]


fields = [[f'{RECORD}+{at}', n] for at, n in VALUE_FIELDS]
EDIT_DEVELOPS = [{'name': 'settings', 'pc': VALUES_FROM_SETTINGS, 'regs': {'d0': RAW_EDIT, 'a0': RECORD}, 'stop': [VALUES_MADE],
                  'read': fields}]
EDIT_DEVELOPS += [{'name': f'number {n}', 'pc': VALUES_BY_NUMBER, 'regs': {'a1': f'{RECORD}+37719', 'a3': RECORD, 'd3': f'{RECORD}+38222'},
                   'stop': [VALUES_MADE], 'read': fields,
                   'mem': [[f'{RECORD}+37719', f'{n:02x}'], ['SP+20', f'={RECORD}+38223'], ['SP+24', f'={RECORD}+38221']]}
                  for n in (2, 10, 24)]
EDIT_DEVELOPS += [{'name': f'text {kind} {mode} {n}', 'pc': TEXT_KEPT, 'regs': {'a3': RECORD}, 'stop': [TEXT_MADE],
                   'mem': [['SP+4', '=B'], ['B', struct.pack('<H', kind).hex()], [f'{RECORD}+37689', f'{mode:02x}'],
                           [f'{RECORD}+37719', f'{n:02x}'], [f'{RECORD}+1448', SOURCE_TEXT.hex()]],
                   'read': [[f'{RECORD}+1448', 32]]} for kind, mode, n, _ in TEXTS]
EDIT_DEVELOPED = [edit_fields(v) for v in (EDITED[0], COLOR_2_VALUES, FILMS[5], FILMS[19])] + [[t.ljust(32, b'\0')] for *_, t in TEXTS]


def edit_develops(path):
    return [[bytes.fromhex(h) for h in made['mem']] for made in json.loads(path.read_text())['out']]


def edit_lists(path):
    """What the two pages listed -> the picture modes from COLOR 1 on, and the pictures in its strip, then the rows' {type, picture}"""
    lists, called = [], json.loads(path.read_text())['out']
    for made, stop, first in zip(called, (LIST_MADE, STRIP_MADE) * 2, (54, 14520) * 2):
        n, modes = (bytes.fromhex(h) for h in made['mem'])
        modes = struct.unpack_from(f"<{int.from_bytes(n, 'little')}I", modes)
        lists.append([*modes[modes.index(first):]] if made['regs']['pc'] == f'{stop:x}' and first in modes else [])
    return lists + [[*struct.unpack('<2H', bytes.fromhex(made['mem'][0]))] for made in called[4:]]


FIRST = [
    job('reset-shooting', film, f'{RESET_FROM} ok wait wait {RESET_DONE} {saved(EDITED)} {HIDDEN(2)} {BRACKETED(2)} {setting(940, SAT[1][0] + 1)}'),
    job('reset-all', film, f'{RESET_FROM} down wait ok wait wait {RESET_DONE} {saved(FILMS)} {HIDDEN()} {BRACKETED()} {COLORS} poweroff'),
    # hidden from the page of ticks: the list goes from COLOR 4 to film 2
    job('hide-film', film, f'{S1} {TICKS} ok wait wait {TO_FILM_1} ok wait wait {HIDDEN(1, 20)} {TICKS_CLOSE} {PICK} {number(6)} '
        f'{saved(FILMS)} {COLORS} {SHOWN} poweroff'),
    job('hide-film-that-is-on', film, f'{S1} {PICK} {number(5)} {TICKS} {TO_FILM_1} ok wait wait {TICKS_CLOSE} {COLOR_1} {HIDDEN(1)}'),
    job('hide-color-that-is-on', stock, f'{S1} {TURN("right")} {number(2)} {TICKS} up wait up wait ok wait wait expect:val:1073=0 {TICKS_CLOSE} {COLOR_1}'),
    job('art-bkt', film, f"s1 wait {ART_TICKS} {ART_PAGE} ok wait wait up wait ok wait wait {ART_CLOSE} "
        f'expect:val:404=1 {BRACKETED(19, 20)} {HIDDEN()} {saved(FILMS)} {COLORS} poweroff'),
    job('photo-labels', film, PHOTOS),
    job('photo-label-color-2', film, PHOTO_2),
    job('photo-labels-control', stock, PHOTOS),
    job('hidden-colors', film, f"{S1} {HIDE} {TURN('right', 2)} {FILM} {TURN('left')} {number(3)}"),
    job('edit-modes', film, f"{S1} {HIDE} {EDIT_MODES} {TURN('right', 2)} {OPEN} {STEP} {CLOSE} poweroff"),
    job('films-up', film, f"{S1} {UP} {COLORS}"),
    job('films-down', film, f"{S1} {DOWN} {TURN('right', len(FILMS) - HALF)} {COLOR_1} {COLORS}"),
    job('color-2', film, f'{S1} {COLOR_2}'),
    job('pages', film, f'{S1} {PAGES}'),
    job('edits-film-1', film, edits(0)),
    job('edits-film-20', film, edits(19)),
    job('stock-shading-held', stock, SHADING_HELD),
    job('pick', film, f'{S1} {PICK} {FILM} {COLORS} poweroff'),
    job('custom-mode', film, f'{S1} {PICK} {ASSIGN_C1} {BACK} {COLOR_1} {DIAL(C1)} {FILM} {DIAL(P)} {COLOR_1} {COLORS} poweroff'),
    job('dials', film, f'{S1} {PICK} cdial:2 wait wait {S1} {setting(897, 898)} {number(0)} cdial:1 wait wait {S1} {FILM} {DIAL(A)} {FILM}'),
    # the photo / video switch: the film stays on, and another is picked and edited in video
    job('video', film, f"{S1} {PICK} pset:1 wait wait {S1} {FILM} {TURN('right')} {number(6)} {OPEN} {STEP} "
        f"{saved([FILMS[0], [FILMS[1][0] + 1, *FILMS[1][1:]], *FILMS[2:]])} {CLOSE} pset:2 wait wait {S1} {number(6)} {COLORS}"),
    job('edit-saved', film, f'{S1} {PICK} {OPEN} {STEP} {saved(EDITED)} {CLOSE} poweroff'),
    job('edit-other-films', film, f'{S1} {PICK} {OPEN} {STEP} {saved(EDITED)} poke:{flashed.SAVED:x}=00000000 {CLOSE} poweroff'),
    job('control', stock, f"{S1} {TURN('right')} {FILM}"),
]
THEN = [
    job('reset-all-kept', film, f'{S1} {COLOR_1} {saved(FILMS)} {HIDDEN()} {COLORS} {PICK} {FILM}', out / 'reset-all-x.nv'),
    job('hide-film-kept', film, f'{S1} {number(6)} {HIDDEN(1, 20)} {TICKS} {TO_FILM_1} ok wait wait {HIDDEN(20)} {TICKS_CLOSE} '
        f'{TURN("left")} {number(5)}', out / 'hide-film-x.nv'),
    job('art-bkt-shot', film, f'{S1} {COLOR_2_POKES} ' + bracket_shot(BRACKETED(19, 20), (2, COLOR_2_VALUES), (23, FILMS[18]), (24, FILMS[19])),
        out / 'art-bkt-x.nv'),
    # the film that is on is not taken a second time
    job('art-bkt-shot-on-film', film, f'{S1} {TURN("left")} {number(24)} {COLOR_2_POKES} ' + bracket_shot('', (2, COLOR_2_VALUES), (23, FILMS[18])),
        out / 'art-bkt-x.nv'),
    # no more than 48 in all: with 44 of the camera's own besides COLOR 1, the first three of twenty films
    job('art-bkt-full', film, f"{S1} {' '.join(poke(i, int(i not in ART_IDS[:3])) for i in ART_IDS)} "
        f"poke:{flashed.SAVED + flashed.SAVED_BRACKETED:x}={'01' * len(FILMS)} "
        + bracket_shot('', *((5 + f, FILMS[f]) for f in range(3)), others=44), out / 'art-bkt-x.nv'),
    # films 1 and 20 are hidden here
    {**job('edit-lists', film, f'{S1} wait ncall', out / 'hide-film-x.nv'),
     'env': {'NCALL': str(out / 'edit-lists.spec'), 'NOUT': str(out / 'edit-lists.out')}},
    # film 1, edited, is the RAW edit's mode here
    {**job('edit-develops', film, f'{S1} {COLOR_2_POKES} ncall', out / 'edit-modes-x.nv'),
     'env': {'NCALL': str(out / 'edit-develops.spec'), 'NOUT': str(out / 'edit-develops.out')}},
    # films 1 and 2 as the RAW and JPEG edits' modes
    job('edit-modes-kept', film, f'{S1} expect:val:1060=5 expect:val:1064=6 {number(5)}', out / 'edit-modes-x.nv'),
    job('power-cycle', film, f'{FILM} {S1} {FILM} {COLORS}', out / 'pick-x.nv'),
    job('stock-starts-on-a-film', stock, f'{S1} {COLORS} {TURN("left")} {number(3)} {setting(916, 4)} {COLORS}', out / 'pick-x.nv'),
    job('stock-turns-to-c1-film', stock, f'{S1} {COLOR_1} {DIAL(C1)} {number(4)} {DIAL(P)} {COLOR_1} {COLORS}',
        out / 'custom-mode-x.nv'),
    job('edit-kept', film, f'{S1} {saved(EDITED)} {setting(916, *EDITED[0][:12])} {COLORS} '
        f'ok wait ok wait hold:ok wait wait {saved(FILMS)} {setting(916, *FILMS[0][:12])}', out / 'edit-saved-x.nv'),
    job('other-films-as-built', film, f'{S1} {TURN("right").replace("right", "up wait right")} {number(6)} {saved(FILMS)} {TURN("left")} {FILM}', out / 'edit-other-films-x.nv'),
    # the dials before the card code is in: the film stays on with its values
    job('early-turns', early, f'{TURNS[0]} {number(5)} {TURNS[1]} {FILM} {COLORS} poweroff', out / 'pick-x.nv'),
    job('after-early-turns', film, f'{S1} {FILM} {COLORS}', out / 'early-turns-x.nv'),
    job('early-turns-control', stock, f'{TURNS[0]} {number(4)}', out / 'pick-x.nv'),
    # no card: another COLOR can be picked, and a custom mode with the film does no harm
    job('no-card-pick', early, f'{S1} {FILM} {COLORS} {TURN("left")} {number(4)} {setting(916, -4)} {COLORS}', out / 'pick-x.nv'),
    job('no-card-c1', early, f'{S1} {COLOR_1} {DIAL(C1)} {FILM} {DIAL(P)} {COLOR_1} {COLORS}', out / 'custom-mode-x.nv'),
]
# a control must fail on this, not on something else
CONTROLS = {'control': 'expect:val 903: 2, not 5', 'photo-labels-control': 'expect:fdiff:film:color'}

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
    if j['name'] == 'edit-lists':
        lists = edit_lists(out / 'edit-lists.out')
        failed = failed or lists != [EDIT_LISTED, STRIP_PICTURES] * 2 + EDIT_LABELED
        lines.append(f'listed: {lists}')
    if j['name'] == 'edit-develops':
        made = edit_develops(out / 'edit-develops.out')
        failed = failed or made != EDIT_DEVELOPED
        lines += [f'made {m}\nnot  {want}' for m, want in zip(made, EDIT_DEVELOPED) if m != want]
    if j['name'] in CONTROLS:
        return j, failed and any(CONTROLS[j['name']] in l for l in lines), lines
    return j, not failed, lines


(out / 'edit-lists.spec').write_text(json.dumps(EDIT_LISTS))
(out / 'edit-lists.out').unlink(missing_ok=True)
(out / 'edit-develops.spec').write_text(json.dumps(EDIT_DEVELOPS))
(out / 'edit-develops.out').unlink(missing_ok=True)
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
