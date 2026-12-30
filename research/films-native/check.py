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
IN_VIDEO = lambda n=1: f'wait wait wait wait wait {setting(1111, n)}'        # video's last COLOR (1111): COLOR 1 for a film

out = pathlib.Path(sys.argv[1]).resolve(); out.mkdir(parents=True, exist_ok=True)
# early: what runs until the card code is in, stock with the flashed part only
stock, film, early = out / 'stock.bin', out / 'film.bin', out / 'early.bin'
shutil.copy(os.environ['OM3_MAIN'], stock)
subprocess.run([sys.executable, HERE / 'proto.py', film], check=True, stdout=subprocess.DEVNULL)
image = bytearray(stock.read_bytes())
flashed.add(image)
early.write_bytes(image)
job = lambda name, image, tokens, nv=None, env=None: {'image': str(image), 'name': name, 'runs': {'x': tokens}, 'nv': nv and str(nv),
                                                   'env': env or {}}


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
# COLOR 1's contrast one up from its menu, and then the first film: the menu opens again on the row last used
CONTRAST = f"ok wait ok wait {'down wait ' * 5}main+1 wait {CLOSE}"
# on a film's page: edit FILM 1's first saturation, then hold OK on the name, which gives the built values back
EDIT_RESET = f'ok wait ok wait down wait main+1 wait {saved(EDITED)} up wait hold:ok wait wait {saved(FILMS)}'
PICK_AGAIN = PICK.replace('ok wait ok wait', 'ok wait ok wait ' + 'up wait ' * 5, 1)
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
# COLOR 1, whose settings the films go by, is still its own: an edit is in setting 928 and in no film
COLOR_1_OWN = (f"{number(1)} {setting(916, *SAT[0])} {OPEN} {STEP} "
               f"{setting(928, SAT[0][0] + 1, *SAT[0][1:])} {saved(FILMS)}")
PLACES, STORES = 0x6062555c, 0x632a990c        # stock: a setting's {store, place in it}, and a store's {id, size, address}


STOCK_BYTES = stock.read_bytes()


def poke(i, value):
    """A value into setting i as the camera keeps it: the low bits of a store's id say how many bytes, 0 for 1"""
    id, place = struct.unpack_from('<HH', STOCK_BYTES, PLACES + 4 * i - flashed.BASE)
    size = id & 7 or 1
    return f'poke:{STORES + 8 * (id >> 4) + 4:x}+{place * size:x}*={(value % 256 ** size).to_bytes(size, "little").hex()}'


HIDE = f'{poke(1073, 0)} {poke(1075, 0)} expect:val:1073=0 expect:val:1075=0'    # COLOR 2 and 4 out of the lists
EDIT_MODES = ' '.join(poke(i, v) for i, v in {504: 11, 1059: 0, 1060: 5, 1061: 0, 505: 11, 1063: 0, 1064: 6, 1065: 0}.items())
# playback's detailed info: the box of the photo's picture mode
LABEL = lambda name: f'fhash:{name}:126,455,226,500'
STRIP_AREA = lambda name: f'fhash:{name}:0,510,900,600'      # the picture mode page's strip of profiles
SHOOT, PLAY, LEAVE = 's2 wait wait wait', 'play wait wait wait', f'play wait wait {S1}'
# a COLOR 1 and a film photo have the same picture mode in the camera's own tags
PHOTOS = (f'{S1} {SHOOT} {PICK} {SHOOT} {PLAY} info wait wait wait {LABEL("film")} left wait wait wait {LABEL("color")} '
          f'expect:fdiff:film:color right wait wait wait {LABEL("again")} expect:fsame:film:again '
          f'{LEAVE} {TURN("right")} {PLAY} {LABEL("later")} expect:fsame:film:later')
# a COLOR 1 photo keeps its label with a film on, whose pictures stand in for COLOR 1's
PHOTO_1 = (f'{S1} {SHOOT} {PLAY} info wait wait wait {LABEL("color")} {LEAVE} {TURN("right", 4)} {number(5)} '
           f'{PLAY} {LABEL("later")} expect:fsame:color:later')
# Picture Mode Settings, the page of ticks: its last rows are the films. Up from the first row goes to the last
TICKS = f"menu wait wait {'right wait ' * 8}down wait ok wait wait up wait"
VIDEO_TICKS = "menu wait wait right wait down wait ok wait wait up wait"       # the same page from video's menu
TICKS_AGAIN = "menu wait wait ok wait wait up wait"                           # and again: the menu opens on its row
GUIDE = lambda name: f'fhash:{name}:690,385,890,445'                  # the page's "Reset [OK Hold]" guide
TICK_ROWS = lambda name: f'fhash:{name}:0,75,850,530'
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
# COLOR 2 gets its own value in each place a film has one. Stock writes COLOR 2's entry, so that entry proves the places.
COLOR_2_VALUES = [*SAT[1], -2, 3, 1, -3, 2, -1]
COLOR_2_POKES = ' '.join(poke(i, v) for i, v in zip((913, 979, 980, 981, 905, 909), COLOR_2_VALUES[12:]))
# and COLOR 1, whose ids the films use, its own
COLOR_1_VALUES = [*SAT[0], 1, -2, 2, -1, 3, -3]
COLOR_1_POKES = ' '.join(poke(i, v) for i, v in zip((912, 976, 977, 978, 904, 908), COLOR_1_VALUES[12:]))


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
               for pm in (54, flashed.FIRST_PM, flashed.LAST_PM)]
EDIT_PICTURE, FILM_EDIT_PICTURES = 12, 0x7e00 + 7 * len(FILMS)       # stock's type for these, and the first of ours
EDIT_LABELED = [[EDIT_PICTURE, i] for i in (14575, FILM_EDIT_PICTURES, FILM_EDIT_PICTURES + len(FILMS) - 1, 14576,
                                            FILM_EDIT_PICTURES + len(FILMS), FILM_EDIT_PICTURES + 2 * len(FILMS) - 1)]


# The strip of choices, run from after its log line (om-emu lacks that library call). The page's records are in a2
# and the strip is at (20,sp). SIX answers the strip's question about the screen (clr d0; ret [d2,a2],16)
# so 6 pictures fit, not 7. UNEDITED answers COLOR 1 to 4's '*' (clr d0; ret [d2,d3,a2],16).
SCREEN_ASKED, SIX = 0x612d0093, '00dfa010'
COLOR_EDITED, UNEDITED = 0x6129ba07, '00dfe010'
MAKE_STRIP, STRIP_MADE, STRIP = 0x612cf1fc, 0x612cf672, 'B+4096'
STRIPS = [{'name': f'strip {i}', 'pc': MAKE_STRIP, 'regs': {'a2': records}, 'stop': [STRIP_MADE], 'max': 1000000,
           'mem': [['SP+20', f'={STRIP}'], [STRIP, '00' * 4872], [f'{STRIP}+4816', struct.pack('<H', i).hex()], [f'{STRIP}+4848', '=B'],
                   [f'{STRIP}+4860', struct.pack('<H', page).hex()], [MEMORY_COPY, COPY], [SCREEN_ASKED, SIX], [COLOR_EDITED, UNEDITED]],
           'read': [[f'{STRIP}+4842', 2], [f'W({STRIP}+4852)', 4 * 80]]} for i, page, records in ((504, 219, 0x616475f8), (505, 220, 0x616476a0))]
EDIT_LISTS[:2] = [EDIT_LISTS[0], STRIPS[0], EDIT_LISTS[1], STRIPS[1]]
# the code the calls stand in for goes back after each, or the camera runs on into it. 0x5000.... mirrors the image
FILM_BYTES = film.read_bytes()
MIRROR = 0x10021020
for c in EDIT_LISTS[:4]:
    c['restore'] = [[a, FILM_BYTES[(a if a >= flashed.BASE else a + MIRROR) - flashed.BASE:][:len(hex) // 2].hex()]
                    for a, hex in c['mem'] if a in (MEMORY_COPY, SCREEN_ASKED, COLOR_EDITED)]
STRIP_PICTURES = [14520, 14523, 14526, 14529, *range(0x7e00 + len(FILMS) + 1, 0x7e00 + 2 * len(FILMS) - 1)]   # films 2 to 19


EDIT_LISTED = [54, 55, 56, 64, *range(flashed.FIRST_PM + 1, flashed.LAST_PM)]


# RAW Data Edit's development: the values its record gets (from the edit's own settings, then from a number put in the record),
# and the text of the copy. The fill ends at FILLED with the profile it develops with in the record. The source photo's record
# goes over the copy's after that (camera, 2026-12-28), so its text and profile are back at TEXT_AT. The record is longer than
# B's room
VALUES_FROM_SETTINGS, VALUES_BY_NUMBER, VALUES_MADE, FILLED = 0x618e580d, 0x618e5ebc, 0x618e60cc, 0x618e60c6
TEXT_AT, TEXT_KIND_7, TEXT_DONE = 0x618e57c3, 0x618e57cb, 0x618e57dc
KIND_AT = 'SP+48'                    # 0x618e580d's caller's (4,sp): where the kind of edit is
RECORD = 'B-65536'
VALUE_FIELDS = ((37648, 2), (37654, 2), (37694, 24), (37722, 1), (38221, 3))
SOURCE_TEXT = b'FILM 5 ColorPlus 200'.ljust(32, b'\0')
CUSTOM_1, CUSTOM_2, COLOR, NATURAL = 1, 2, 11, 1
STALE = 6                            # the source photo's profile, which the record has before the fill and after it
# Custom 2 is kind 2 (camera, 2026-12-28). Every copy the fill made gets its profile's text,
# whatever the kind: a film's name, else empty
TEXTS = ((CUSTOM_1, COLOR, 10, b'FILM 6 Ektar 100'), (CUSTOM_1, COLOR, 2, b''), (CUSTOM_1, NATURAL, 10, b''),
         *((kind, COLOR, 10, b'FILM 6 Ektar 100') for kind in (2, 3, 4, 5, 6, 7)),
         (CUSTOM_2, None, None, SOURCE_TEXT))          # no fill since the last copy: the source's text stays


def edit_fields(v):
    return [struct.pack('<h', v[16]), struct.pack('<h', v[17]), struct.pack('<12h', *v[:12]), struct.pack('b', v[12]),
            struct.pack('<3b', v[15], v[13], v[14])]


def text(k, name):
    """A copy's text at TEXT_AT, with the source's text and profile back in the record"""
    return {'name': name, 'pc': TEXT_AT, 'regs': {'a3': RECORD}, 'stop': [TEXT_KIND_7 if k == 7 else TEXT_DONE],
            'mem': [['SP+4', '=B'], ['B', struct.pack('<H', k).hex()], [f'{RECORD}+37719', f'{STALE:02x}'],
                    [f'{RECORD}+1448', SOURCE_TEXT.hex()]],
            'read': [[f'{RECORD}+1448', 32]]}


def filled(mode, n):
    """The fill's end, with the profile it develops with in the record"""
    return {'name': f'filled {mode} {n}', 'pc': FILLED, 'regs': {'a3': RECORD}, 'stop': [VALUES_MADE],
            'mem': [[f'{RECORD}+37689', f'{mode:02x}'], [f'{RECORD}+37719', f'{n:02x}']]}


fields = [[f'{RECORD}+{at}', n] for at, n in VALUE_FIELDS]
kind = lambda k: [[KIND_AT, '=B'], ['B', struct.pack('<H', k).hex()]]
EDIT_DEVELOPS = [{'name': 'settings', 'pc': VALUES_FROM_SETTINGS, 'regs': {'d0': CUSTOM_1, 'a0': RECORD}, 'stop': [VALUES_MADE],
                  'mem': kind(CUSTOM_1) + [[f'{RECORD}+37719', f'{STALE:02x}']], 'read': fields},
                 text(CUSTOM_1, 'settings text')]
EDIT_DEVELOPS += [{'name': f'number {n}', 'pc': VALUES_BY_NUMBER, 'regs': {'a1': f'{RECORD}+37719', 'a3': RECORD, 'd3': f'{RECORD}+38222'},
                   'stop': [VALUES_MADE], 'read': fields,
                   'mem': kind(CUSTOM_1) + [[f'{RECORD}+37719', f'{n:02x}'], ['SP+20', f'={RECORD}+38223'], ['SP+24', f'={RECORD}+38221']]}
                  for n in (1, 2, 10, 24)]
for k, mode, n, _ in TEXTS:
    EDIT_DEVELOPS += [filled(mode, n)] if mode else []
    EDIT_DEVELOPS += [text(k, f'text {k} {mode} {n}')]
# ART BKT's frame k > 0 gets its own text once its profile is in the record (0x60548ca2), as the EXIF fill ran for frame 0
BRACKET_TEXT_AT, BRACKET_TEXT_DONE = 0x60548ca2, 0x60548ca8
BRACKET_TEXTS = ((COLOR, 23, b'FILM 19 Fujifilm 400'), (COLOR, 2, b''), (NATURAL, 23, b''))
EDIT_DEVELOPS += [{'name': f'bracket text {mode} {n}', 'pc': BRACKET_TEXT_AT, 'regs': {'a2': RECORD}, 'stop': [BRACKET_TEXT_DONE],
                   'mem': [[f'{RECORD}+37689', f'{mode:02x}'], [f'{RECORD}+37719', f'{n:02x}'], [f'{RECORD}+1448', SOURCE_TEXT.hex()]],
                   'read': [[f'{RECORD}+1448', 32]]} for mode, n, _ in BRACKET_TEXTS]
# and its maker-note code from its COLOR number (0x60549b1c): stock knows COLOR 1 to 4, a film gets COLOR 1's, as a single photo
BRACKET_CODE_AT, BRACKET_CODE_DONE = 0x60549b1c, 0x60549b62
BRACKET_CODES = ((23, 9), (2, 10), (5, 9), (24, 9))
EDIT_DEVELOPS += [{'name': f'bracket code {n}', 'pc': BRACKET_CODE_AT, 'regs': {'a3': RECORD, 'a2': f'{RECORD}+5576'},
                   'stop': [BRACKET_CODE_DONE], 'mem': [[f'{RECORD}+37719', f'{n:02x}'], [f'{RECORD}+5576', '0000']],
                   'read': [[f'{RECORD}+5576', 2]]} for n, _ in BRACKET_CODES]
EDIT_DEVELOPED = ([edit_fields(EDITED[0]), [b'FILM 1 Portra 400'.ljust(32, b'\0')]]
                  + [edit_fields(v) for v in (COLOR_1_VALUES, COLOR_2_VALUES, FILMS[5], FILMS[19])]
                  + [x for _, mode, _, t in TEXTS for x in ([[]] if mode else []) + [[t.ljust(32, b'\0')]]]
                  + [[t.ljust(32, b'\0')] for *_, t in BRACKET_TEXTS]
                  + [[struct.pack('<H', c)] for _, c in BRACKET_CODES])


# The '*' check (color_edited 0x6129ba07, d0 picture mode -> d0 1 when edited), called with film 1 on: once with film 1
# edited, once with COLOR 1's contrast edited. COLOR 1's ids
# give the film's values while a film is on, but COLOR 1's '*' is its own. The picture mode page's strip never shows COLOR 1
# while a film is on, so the check is called directly. RETURN stands for its caller: `ret [d2,d3,a2],16` goes to (SP+16)
COLOR_EDITED_AT, RETURN = 0x6129ba07, 0x6129ba04
STARS = [{'name': f'star {pm}', 'pc': COLOR_EDITED_AT, 'regs': {'d0': pm}, 'mem': [['SP+16', f'={RETURN}']], 'stop': [RETURN],
          'max': 10000000}
         for pm in (54, flashed.FIRST_PM)]


def edit_develops(path):
    """What the calls made; a call that did not reach its stop made nothing"""
    made = json.loads(path.read_text())['out']
    return [[bytes.fromhex(h) for h in m['mem']] if int(m['regs']['pc'], 16) in c['stop'] else []
            for m, c in zip(made, EDIT_DEVELOPS)]


def edit_lists(path):
    """What the two pages listed -> the picture modes from COLOR 1 on. Then the strip's pictures, then the rows' {type, picture}"""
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
    job('photo-label-color-1', film, PHOTO_1),
    job('photo-labels-control', stock, PHOTOS),
    job('hidden-colors', film, f"{S1} {HIDE} {TURN('right', 2)} {FILM} {TURN('left')} {number(3)}"),
    job('edit-modes', film, f"{S1} {HIDE} {EDIT_MODES} {TURN('right', 2)} {OPEN} {STEP} {CLOSE} poweroff"),
    job('films-up', film, f"{S1} {UP} {COLORS}"),
    job('films-down', film, f"{S1} {DOWN} {TURN('right', len(FILMS) - HALF)} {COLOR_1} {COLORS}"),
    job('color-1-own', film, f'{S1} {COLOR_1_OWN}'),
    job('pages', film, f'{S1} {PAGES}'),
    job('edits-film-1', film, edits(0)),
    job('edits-film-20', film, edits(19)),
    job('stock-shading-held', stock, SHADING_HELD),
    job('pick', film, f'{S1} {PICK} {FILM} {COLORS} poweroff'),
    job('custom-mode', film, f'{S1} {PICK} {ASSIGN_C1} {BACK} {COLOR_1} {DIAL(C1)} {FILM} {DIAL(P)} {COLOR_1} {COLORS} poweroff'),
    job('dials', film, f'{S1} {PICK} cdial:2 wait wait {S1} {setting(897, 898)} {number(0)} cdial:1 wait wait {S1} {FILM} {DIAL(A)} {FILM}'),
    # the photo / video switch: video reads COLOR 1, and back in photo the film is on with its values
    job('video', film, f"{S1} {PICK} pset:1 {IN_VIDEO()} {S1} {number(1)} pset:2 wait wait wait {S1} {FILM} {COLORS}"),
    # video knows COLOR 1 to 4 only: it gets COLOR 1 for a film, and photo gets the film back, each time
    job('video-keeps-film', film, f"{S1} {PICK} {number(5)} " + f"pset:1 {IN_VIDEO()} pset:2 wait wait wait {S1} {number(5)} {setting(1111, 5)} " * 2),
    # video's strip has COLOR 1 to 4 only, as stock: the four steps that reach FILM 1 in photo come back to COLOR 1
    job('video-colors-only', film, f"{S1} {PICK} pset:1 {IN_VIDEO()} {PICK} {number(1)}"),
    # the tick page and playback still see a film's tick in video: video's page shows the films as photo's does
    job('video-ticks', film, f"{S1} pset:1 {IN_VIDEO()} {VIDEO_TICKS} {TICK_ROWS('video')} {TICKS_CLOSE} pset:2 wait wait wait "
        f"{S1} {TICKS_AGAIN} {TICK_ROWS('photo')} expect:fsame:photo:video"),
    # a COLOR picked in video: photo gets its film back (#284), and a photo COLOR follows video's pick, as stock
    job('video-pick-keeps-film', film, f"{S1} {PICK} pset:1 {IN_VIDEO()} {TURN('right', 2)} {number(3)} pset:2 wait wait wait "
        f"{S1} {FILM} pset:1 {IN_VIDEO()} {number(1)}"),
    job('video-pick-color', film, f"{S1} {TURN('right')} pset:1 {IN_VIDEO(2)} {TURN('right')} {number(3)} pset:2 wait wait wait "
        f"{S1} {number(3)}"),
    job('video-color-2', film, f"{S1} {TURN('right')} {number(2)} pset:1 {IN_VIDEO(2)} pset:2 wait wait wait {S1} {number(2)} {setting(1111, 2)}"),
    # resetting a film (OK held on its name) leaves an edited COLOR 1 as it is. The film is edited first, and the reset gives
    # its built values back
    job('reset-film-keeps-color-1', film, f"{S1} {OPEN} {STEP} {CLOSE} {setting(928, 1, *[0] * 11)} "
        f"{PICK.replace('ok wait ok wait', 'ok wait ok wait up wait', 1)} {number(5)} {EDIT_RESET} {CLOSE} {setting(928, 1, *[0] * 11)} {FILM}"),
    # the same for COLOR 1's contrast, sharpness and shading (904, 908, 912). Set from its menu: expect:val gives up on a
    # film's ids
    job('reset-film-keeps-color-1-tone', film, f"{S1} {CONTRAST} {setting(908, 1)} "
        f"{PICK_AGAIN} {number(5)} {EDIT_RESET} {CLOSE} {BACK} {number(1)} {setting(908, 1)}"),
    # a film's page shows the "Reset [OK Hold]" guide for the film's own edits only, not for COLOR 1's
    job('film-guide-own', film, f"{S1} {PICK} ok wait ok wait {GUIDE('clean')} {CLOSE} {BACK} {CONTRAST} {PICK_AGAIN} "
        f"ok wait ok wait {GUIDE('color-1-edited')} expect:fsame:clean:color-1-edited down wait main+1 wait {GUIDE('edited')} "
        f"expect:fdiff:clean:edited"),
    # the strip of profiles stays where it was after a film's reset, far along the list
    job('reset-film-strip', film, f"{S1} ok wait ok wait {'right wait ' * 13}down wait main+1 wait up wait {STRIP_AREA('before')} "
        f"hold:ok wait wait {saved(FILMS)} {STRIP_AREA('after')} expect:fsame:before:after"),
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
    # the film that is on is not taken a second time, and COLOR 1 is taken with its own values
    job('art-bkt-shot-on-film', film, f'{S1} {TURN("left")} {number(24)} {COLOR_1_POKES} {COLOR_2_POKES} {poke(1047, 1)} '
        + bracket_shot('', (1, COLOR_1_VALUES), (2, COLOR_2_VALUES), (23, FILMS[18])),
        out / 'art-bkt-x.nv'),
    # no more than 48 in all: with 44 of the camera's own besides COLOR 1, the first three of twenty films
    job('art-bkt-full', film, f"{S1} {' '.join(poke(i, int(i not in ART_IDS[:3])) for i in ART_IDS)} "
        f"poke:{flashed.SAVED + flashed.SAVED_BRACKETED:x}={'01' * len(FILMS)} "
        + bracket_shot('', *((5 + f, FILMS[f]) for f in range(3)), others=44), out / 'art-bkt-x.nv'),
    # films 1 and 20 are hidden here
    {**job('edit-lists', film, f'{S1} wait ncall', out / 'hide-film-x.nv'),
     'env': {'NCALL': str(out / 'edit-lists.spec'), 'NOUT': str(out / 'edit-lists.out')}},
    # film 1, edited, is the RAW edit's mode here
    {**job('edit-develops', film, f'{S1} {COLOR_1_POKES} {COLOR_2_POKES} ncall', out / 'edit-modes-x.nv'),
     'env': {'NCALL': str(out / 'edit-develops.spec'), 'NOUT': str(out / 'edit-develops.out')}},
    # COLOR 1's '*' with film 1 on: off while COLOR 1 is as shipped and film 1 edited, on with COLOR 1's contrast edited
    *[{**job(name, film, f'{S1} {steps} ncall', out / nv), 'env': {'NCALL': str(out / 'stars.spec'), 'NOUT': str(out / f'{name}.out')}}
      for name, steps, nv in (('color-1-star', '', 'edit-modes-x.nv'), ('color-1-star-edited', f'{BACK} {CONTRAST} {PICK_AGAIN}', 'pick-x.nv'))],
    # films 1 and 2 as the RAW and JPEG edits' modes
    job('edit-modes-kept', film, f'{S1} expect:val:1060=5 expect:val:1064=6 {number(5)}', out / 'edit-modes-x.nv'),
    # started in video with a film on (its own list, shooting mode 77): video gets COLOR 1, photo the film
    job('video-start', film, f"{S1} {setting(1111, 1)} pset:2 wait wait wait {S1} {FILM}", out / 'pick-x.nv', {'PSET0': '1'}),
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
# om-emu's own errors after a check has made its result. edit-lists: the RAW edit's list call (0x612cca84) leaves om-emu
# stopping on a sub-CPU command later, after `ncall` wrote its lists. art-bkt-full: om-emu counts a bracketed shot's
# frames from the white balance and ISO brackets, so it wants 32 of a 48 frame ART BKT shot, on stock too; the atmem
# checks of the record and the menus' counts run before the frames are encoded
OM_EMU_ERRORS = {'edit-lists': 'om-emu: scpu command 0x20041001', 'art-bkt-full': 'REC_IMAGE encoded 48 times (want 32)'}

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
    known = OM_EMU_ERRORS.get(j['name'])
    if failed and known and any(known in l for l in lines) and not any(l.startswith('atmem ') for l in lines):
        failed = False
        lines.append(f'om-emu stopped after the result ({known}): not counted')
    if j['name'] == 'edit-lists':
        if not (out / 'edit-lists.out').exists():
            failed = True
            lines.append('no edit-lists.out: the job wrote nothing')
        else:
            lists = edit_lists(out / 'edit-lists.out')
            failed = failed or lists != [EDIT_LISTED, STRIP_PICTURES] * 2 + EDIT_LABELED
            lines.append(f'listed: {lists}')
    if j['name'] == 'edit-develops':
        if not (out / 'edit-develops.out').exists():
            failed = True
            lines.append('no edit-develops.out: the job wrote nothing')
        else:
            made = edit_develops(out / 'edit-develops.out')
            failed = failed or made != EDIT_DEVELOPED
            lines += [f'made {m}\nnot  {want}' for m, want in zip(made, EDIT_DEVELOPED) if m != want]
    if j['name'].startswith('color-1-star'):
        made = out / f"{j['name']}.out"
        made = json.loads(made.read_text())['out'] if made.exists() else []
        stars = [int(m['regs']['d0'], 16) if int(m['regs']['pc'], 16) == RETURN else None for m in made]
        want = [1, 0] if j['name'] == 'color-1-star-edited' else [0, 1]
        failed = failed or stars != want
        lines.append(f"the '*' of COLOR 1 and film 1: {stars}, want {want}")
    if j['name'] in CONTROLS:
        return j, failed and any(CONTROLS[j['name']] in l for l in lines), lines
    return j, not failed, lines


(out / 'edit-lists.spec').write_text(json.dumps(EDIT_LISTS))
(out / 'edit-lists.out').unlink(missing_ok=True)
(out / 'edit-develops.spec').write_text(json.dumps(EDIT_DEVELOPS))
(out / 'stars.spec').write_text(json.dumps(STARS))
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
