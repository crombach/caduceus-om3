#!/usr/bin/env python3
"""Throwaway prototype for #203: a stock OM-3 1.1 image with films as COLOR numbers 5 on (picture modes 66 on).

proto.py OUT.bin      the films are in every photo list after COLOR 4. Video and S&Q keep COLOR 1 to 4

Reads the decoded main image named by OM3_MAIN, and the assembler from OM3_TOOLCHAIN. The films' own code
is film.s, and flashed.s and flashed_load.s for the part a loader has to hold. card_build.py makes SD card files of it for a camera.
"""
import itertools, os, pathlib, struct, sys, zlib

import flashed, pictures
from flashed import BASE, FIRST_COLOR, FIRST_PM, LAST_PM, N_SAVED, REFRESH_SITE, SAVED, SAVED_HIDDEN, SAVED_VALUES, SHOW, BRACKET, SAVED_BRACKETED
from proto_films import FILM_NAMES, FILMS

FREE = 0x60f49800                    # section 6's extension, blank in the stock image
TEMPLATE_PM, TEMPLATE_COLOR = 54, 1  # all films use COLOR 1's setting ids (film.s sends them to the film's record)
TEMPLATE_SHOWN, COLOR_4_SHOWN = 1072, 1075                          # the settings that show or hide them
TEMPLATE_BRACKETED = 1047                                           # and that has ART BKT take it
COLOR_4_PM, TEMPLATE_NAME, COLOR_4_NAME = 64, 2755, 4769            # stock text ids "Color Profile 1" and "... 4"
NAME_IDS = 0x7e00                    # our text ids, which stock has none near
PICTURES = 0x7e00                    # and our picture ids: a style of pictures.py after the other
ROW_PICTURES, CELL_PICTURES, EDIT_PICTURES, EDIT_STAR_PICTURES = (PICTURES + len(FILMS) * i for i in (0, 1, 7, 8))
TEXT_SIZE = 36                       # bytes of UTF-16 for each text
PHOTO_TEXT_SIZE = 32                 # ImageDescription's room in a photo's EXIF
PHOTO_FIRST, N_COLORS = 15706, 4     # the label pictures of COLOR 1 to 4 in playback
KIND_111, KIND, KIND_IDS = 116, 0x2800, 1024         # setting ids stock does not have, see film_get
# `mov 111,d0` before a read that picks rows, setting ids or pages by profile
KIND_READS = (0x611bd831, 0x611c2d59, 0x611c2dbb, 0x611c2e1d, 0x611c2e7f, 0x611c2ee1, 0x611c2f43, 0x611c2fa5, 0x611c3006,
              0x611c3038, 0x611c306a, 0x611c309c, 0x611c30ce, 0x611c3100, 0x611d0918, 0x611d18d4, 0x611d19c8,
              0x6129ba6a, 0x612b0524)
KIND_READS_16 = {0x612cc857: 504, 0x612cc8c9: 505, 0x611d1349: 901, 0x611d1864: 901}    # the RAW edit's, JPEG edit's, last COLOR
# lists of profiles: table, row size, rows, ((where its address is, where its row count is, size of the count), ...)
LISTS = ((0x6154b4c4, 12, 48, ((0x6154c2b0, 0x6154c2b4, 4),)), (0x6154b94c, 12, 48, ((0x6154c2bc, 0x6154c2c0, 4),)),
         (0x6154beac, 12, 48, ((0x6154c2c8, 0x6154c2cc, 4),)), (0x6152f850, 20, 4, ((0x6152f8e4, 0x6152f8e0, 4),)),
         (0x61538464, 20, 4, ((0x61538510, 0x61538508, 4),)), (0x61582790, 12, 48, ((0x615863c4, 0x615863c2, 2),)),
         (0x615829d0, 12, 8, ((0x6120151f, 0x61201524, 1),)), (0x6151c160, 12, 56, ((0x6151ffb8, 0x6151ffb6, 2),)))
STOCK = {'value_get': 0x603f15b6, 'value_set': 0x603f1637, 'refresh': 0x604040ff, 'value_default': 0x60bb4a28,
         'NEXT_JOIN': 0x603f12c0, 'PREVIOUS_JOIN': 0x603f1413, 'after_set': 0x603f22cf, 'tell_set': 0x603f2bb8,
         'ALL_RESET_NEXT': 0x603f083e, 'EDIT_SHOWN_JOIN': 0x612cd13e, 'store_get': 0x60063380,
         'BRACKET_RECORD_JOIN': 0x60560d6d, 'BRACKET_COUNT_JOIN': 0x60cc0e94, 'BRACKET_COUNT_2_JOIN': 0x60cebead,
         'store_set': 0x60063431,
         'screen_get': 0x603f039d, 'WHEEL_COLOR_4': 0x60b1d2ae, 'WHEEL_NONE': 0x60b1d6cc, 'WHEEL_JOIN': 0x60b1d363,
         'PANEL_COLOR_3': 0x60cceab8, 'PANEL_COLOR_4': 0x60cceb67, 'PANEL_JOIN': 0x60cced2b,
         'STAR_JOIN': 0x61247508, 'language': 0x610f56bd, 'TEXT_JOIN': 0x610f56ac, 'PICTURE_JOIN': 0x610f561b, 'ROW_LABEL_JOIN': 0x611c778a,
         'photo_tag': 0x6042f92e, 'set_choice': 0x6128abe0, 'PHOTO_TEXT_JOIN': 0x60457580, 'PHOTO_FILM_JOIN': 0x61113424,
         'GUI_STATE': 0x603713a4, 'EDIT_FILLED': 0x618e60cc, 'EDIT_COLOR_1': 0x618e5f05, 'EDIT_COLOR_2': 0x618e5ec2,
         'EDIT_VALUES_JOIN': 0x618e5e36, 'EDIT_TEXT_KIND_7': 0x618e57cb, 'EDIT_TEXT_DONE': 0x618e57dc,
         'BRACKET_HALF': 0x60042e2a, 'BRACKET_TEXT_JOIN': 0x60548ca8,
         'BRACKET_CODE_PUT': 0x60549b60, 'BRACKET_CODE_JOIN': 0x60549b4b,
         'COLOR_EDITED_JOIN': 0x6129ba0e, 'IS_DEFAULT': 0x6129bad6, 'RESET_ROWS_JOIN': 0x611c3bfd}

m = bytearray(open(os.environ['OM3_MAIN'], 'rb').read())
o = lambda adr: adr - BASE
u32 = lambda adr: struct.unpack_from('<I', m, o(adr))[0]
at = FREE


def place(data):
    global at
    assert set(m[o(at):o(at) + len(data)]) == {0xff}, hex(at)
    m[o(at):o(at) + len(data)] = data
    here, at = at, (at + len(data) + 3) & ~3
    return here


def w32(adr, v, was=None):
    assert was is None or u32(adr) == was, (hex(adr), u32(adr), was)
    struct.pack_into('<I', m, o(adr), v)


def patch(adr, was, new):
    assert bytes(m[o(adr):o(adr) + len(was)]) == was and len(was) == len(new), hex(adr)
    m[o(adr):o(adr) + len(new)] = new


_, early = flashed.add(m)

# film.s
values = struct.pack(f'{18 * len(FILMS)}b', *sum(FILMS, [])) + bytes(2 * len(FILMS))     # all shown, none in ART BKT
saved = struct.pack('<I', zlib.crc32(values)) + values   # as the camera keeps them
assert len(saved) == N_SAVED
texts = b''.join((t + '\0').encode('utf-16le').ljust(TEXT_SIZE, b'\0') for t in FILM_NAMES)
assert len(texts) == TEXT_SIZE * len(FILMS)
photo_texts = ['', *(f'FILM {n} {t}' for n, t in enumerate(FILM_NAMES, 1))]
assert max(map(len, photo_texts)) < PHOTO_TEXT_SIZE
photo_texts = b''.join(t.encode('ascii').ljust(PHOTO_TEXT_SIZE, b'\0') for t in photo_texts)
# a film's row in a lookup by label: {picture mode, type (3 a picture, 4 a text), its id, the empty text}
rows_of = lambda kind, ids: b''.join(struct.pack('<IHHI', FIRST_PM + f, kind, ids + f, 0x6154b480) for f in range(len(FILMS)))
now = pictures.STOCK_IDS[3:7]        # the ones that show the profile that is on
data = saved.ljust(len(saved) + 3 & ~3, b'\0')
at_of = {}
for name, d in (('NAME_ROWS', rows_of(4, NAME_IDS)), ('ROW_ROWS', rows_of(3, ROW_PICTURES)), ('CELL_ROWS', rows_of(3, CELL_PICTURES)),
                ('TEXTS', texts), ('PHOTO_TEXTS', photo_texts), ('NOW_PICTURES', struct.pack(f'<{len(now)}H', *now))):
    at_of[name] = at + len(data)
    data += d
at_of['SLOTS'] = at + len(data)
data += pictures.build(at_of['SLOTS'], len(FILMS))
code_at = at + len(data) + 3 & ~3
code, sym = flashed.link('film.s', code_at, dict(
    BUILT=at, SAVED=SAVED, SAVED_VALUES=SAVED_VALUES, SAVED_HIDDEN=SAVED_HIDDEN, N_SAVED=N_SAVED, SHOW=SHOW, TEMPLATE_SHOWN=TEMPLATE_SHOWN,
    SAVED_BRACKETED=SAVED_BRACKETED, TEMPLATE_BRACKETED=TEMPLATE_BRACKETED,
    FIRST_PM=FIRST_PM, LAST_PM=LAST_PM,
    FIRST_COLOR=FIRST_COLOR, TEMPLATE_PM=TEMPLATE_PM, TEMPLATE_COLOR=TEMPLATE_COLOR,
    TEMPLATE_NAME=TEMPLATE_NAME, COLOR_1_IDS=0x6037ec10, TEXT_SIZE=TEXT_SIZE, N_TEXTS=len(FILMS), NAME_IDS=NAME_IDS,
    N_FILMS=len(FILMS), PHOTO_TEXT_SIZE=PHOTO_TEXT_SIZE, PHOTO_FIRST=PHOTO_FIRST, N_COLORS=N_COLORS,
    PICTURES=PICTURES, N_PICTURES=len(FILMS) * len(pictures.STOCK_IDS), NOW_STYLE=3,
    NOW_FIRST=now[0], NOW_LAST=now[-1], ROW_PICTURE=pictures.STOCK_IDS[0], CELL_PICTURE=pictures.STOCK_IDS[1],
    ROW_PICTURES=ROW_PICTURES, CELL_PICTURES=CELL_PICTURES, **at_of,
    KIND_111=KIND_111, KIND=KIND, KIND_IDS=KIND_IDS), {**STOCK, 'refresh_mode': early['refresh_mode'], 'video_load': early['video_load'], 'bank_get': flashed.STOCK['bank_get']})
place(data)
place(code)
flashed.jump(m, REFRESH_SITE, bytes(m[o(REFRESH_SITE):o(REFRESH_SITE) + 5]).hex(), sym['film_refresh'])
# the settings list load: mode_load, with the card code in, around the flashed video_load
patch(flashed.LOAD_SITE, b'\xdd' + struct.pack('<i', early['video_load'] - flashed.LOAD_SITE) + b'\x80\x08',
      b'\xdd' + struct.pack('<i', sym['mode_load'] - flashed.LOAD_SITE) + b'\x80\x08')
for adr, was, name in ((0x603f0111, '1ccda414f014', 'film_get'), (0x603f011a, '1ccd1c15e010', 'film_set')):
    patch(adr, bytes.fromhex(was), b'\xdc' + struct.pack('<i', sym[name] - adr) + b'\xcb')

# GetDefault's call: the held OK, the '*' and the Reset guide compare with it
patch(0x60b86e7f, b'\xdd' + struct.pack('<i', STOCK['value_default'] - 0x60b86e7f) + b'\x00\x04',
      b'\xdd' + struct.pack('<i', sym['film_default'] - 0x60b86e7f) + b'\x00\x04')

patch(0x60bb5025, bytes.fromhex('dd19b883ff'), b'\xdd' + struct.pack('<i', sym['all_reset'] - 0x60bb5025))

# a photo's film: into its EXIF, out of it in playback, and its label drawn again
flashed.jump(m, 0x60457578, '5c08fc6022', sym['photo_text'])
flashed.jump(m, 0x6111341e, 'fab61c0b90', sym['photo_film'])
flashed.jump(m, 0x60548ca2, 'fcac2a2e04', sym['bracket_text'])
flashed.jump(m, 0x60549b45, '80014204f0', sym['bracket_code'])
patch(0x61152282, bytes.fromhex('dd5e891300'), b'\xdd' + struct.pack('<i', sym['photo_label'] - 0x61152282))

# RAW Data Edit: develops with the film's values, and the copy has the name of the profile it developed with
flashed.jump(m, 0x618e5ebc, 'f041a001c8', sym['edit_values'])
flashed.jump(m, 0x618e60c6, 'fc73369300', sym['edit_profile'])
flashed.jump(m, 0x618e57c3, '5c04f060a0', sym['edit_text'])

# the pictures chosen by COLOR number
for adr, was, name in ((0x61247500, '58188501f1', 'star_film'),
                       (0x60b1d0a9, 'a004c905cc', 'wheel_film'), (0x60cce964, 'a003c905cc', 'panel_film')):
    flashed.jump(m, adr, was, sym[name])

# the menus' lookups by picture mode, the '*' check, and the texts
for adr, was, name in ((0x611c7785, '4304080ca9', 'row_label'), (0x611c7738, '0cadc714db', 'row_word'),
                       (0x611c7751, '0cadc715db', 'row_half'), (0x611c776b, '0cadc715db', 'row_byte'),
                       (0x6129ba07, '0cfcde10ec', 'color_edited'), (0x611c3bf8, '421c04460c', 'reset_rows'), (0x610f56a6, '82cd160000', 'film_text'),
                       (0x610f5611, '811da500c9', 'film_picture'), (0x603f12bb, '1cf1e28502', 'show_next'),
                       (0x603f140e, '1cf1e28502', 'show_previous'), (0x612cd139, '1ffacb800c', 'edit_shown'),
                       (0x60560d67, '5d1417f917', 'bracket_record'), (0x60cc0e8e, 'f06204e0f4', 'bracket_count'),
                       (0x60cebea7, '881ce004f4', 'bracket_count_2')):
    flashed.jump(m, adr, was, sym[name])

# the code that asks what kind of profile is on
for adr in KIND_READS:
    patch(adr, b'\x80\x6f', bytes([0x80, KIND_111]))
for adr, was in KIND_READS_16.items():
    patch(adr, b'\x2c' + struct.pack('<H', was), b'\x2c' + struct.pack('<H', KIND + was))

# the held OK's reset sets the strip's cursor column (+88 of the page) to the profile's place in the list (0x611c3cba).
# Stock's four COLORs always fit, so the two are the same there. A film's place is past the strip's width, which then
# starts at COLOR 1 with the cursor off it. The column the strip has is kept
patch(0x611c3cba, bytes.fromhex('f87058'), bytes.fromhex('cbcbcb'))

# the RAW and JPEG edits' '*': any other picture mode goes to the COLORs' check, which is no for a mode it does not know
patch(0x612ce128, b'\xca\x14', b'\xca\x0b')

# the lists: every film after COLOR 4, with its own name or picture for COLOR 4's
SHOWN_AS = {COLOR_4_NAME: NAME_IDS, 14528: ROW_PICTURES, 14529: CELL_PICTURES, 14581: EDIT_PICTURES, 14582: EDIT_STAR_PICTURES}
for base, step, n, uses in LISTS:
    rows = [bytes(m[o(base) + step * k:o(base) + step * (k + 1)]) for k in range(n)]
    pm_at = 4 if step == 20 and rows[0][:4] == bytes(4) else 0
    of_color_4 = [k for k, r in enumerate(rows) if struct.unpack_from('<I', r, pm_at)[0] == COLOR_4_PM]     # one, or one more with '*'
    last = of_color_4[-1]
    new = []
    for f, k in itertools.product(range(len(FILMS)), of_color_4):
        r = bytearray(rows[k])
        for at4 in range(0, step, 4):
            word = struct.unpack_from('<I', r, at4)[0]
            struct.pack_into('<I', r, at4, {COLOR_4_PM: FIRST_PM + f, COLOR_4_SHOWN: SHOW + f}.get(word, word))
        if step == 12:
            struct.pack_into('<H', r, 6, SHOWN_AS[struct.unpack_from('<H', r, 6)[0]] + f)
        new.append(bytes(r))
    to = place(b''.join(rows[:last + 1] + new + rows[last + 1:]))
    for ptr_at, count_at, count_size in uses:
        w32(ptr_at, to, base)
        fmt = {1: '<B', 2: '<H', 4: '<I'}[count_size]
        assert struct.unpack_from(fmt, m, o(count_at))[0] == n, hex(count_at)
        struct.pack_into(fmt, m, o(count_at), n + len(new))

# the picture modes that the RAW and JPEG edits offer: the values that their settings can have
for record, setting in ((0x606195a0, 504), (0x606195b4, 505)):
    id, _, rows, values, size, row_size = struct.unpack_from('<HHIIHH', m, o(record))
    n = size // row_size
    assert id == setting and n == 48 and u32(values + 4 * (n - 1)) == COLOR_4_PM
    new = b''.join(struct.pack('<3I', 11, 0, FIRST_COLOR + f).ljust(row_size, b'\0') for f in range(len(FILMS)))
    w32(record + 4, place(bytes(m[o(rows):o(rows) + size]) + new), rows)
    w32(record + 8, place(bytes(m[o(values):o(values) + 4 * n]) + struct.pack(f'<{len(FILMS)}I', *range(FIRST_PM, LAST_PM + 1))), values)
    struct.pack_into('<H', m, o(record + 12), size + len(new))

# the pictures in the strip of choices on these two pages, {picture mode, picture}. A film's gets its '*' in film_picture
STRIP, STRIP_ROWS = 0x61647118, 49
strip = place(bytes(m[o(STRIP):o(STRIP) + 8 * STRIP_ROWS])
              + b''.join(struct.pack('<2I', FIRST_PM + f, CELL_PICTURES + f) for f in range(len(FILMS))))
for record, setting in ((0x61647604, 504), (0x616476ac, 505)):
    assert u32(record) == setting
    w32(record + 4, strip, STRIP)
    w32(record + 8, STRIP_ROWS + len(FILMS), STRIP_ROWS)

# Two pages of ticks: the profiles the lists show, and the ones ART BKT takes. Their rows' settings, and their labels
def longer(base, row_size, n, ptr_at, count_at, new):
    to = place(bytes(m[o(base):o(base) + row_size * n]) + b''.join(new))
    w32(ptr_at, to, base)
    w32(count_at, n + len(new), n)


for first, (ids, *ids_at), (labels, *labels_at), n in (
        (SHOW, (0x6152999a, 0x61529fa4, 0x61529fa8), (0x6156b5c0, 0x6156cf24, 0x6156cf28), 47),
        (BRACKET, (0x61529a18, 0x61529fd4, 0x61529fd8), (0x6156bca4, 0x6156cf84, 0x6156cf88), 48)):
    longer(ids, 2, n, *ids_at, [struct.pack('<H', first + f) for f in range(len(FILMS))])
    longer(labels, 28, n, *labels_at,
           [struct.pack('<IHH5I', first + f, 4, NAME_IDS + f, 0x6156b26c, 0, 0, 0, 0) for f in range(len(FILMS))])
pathlib.Path(sys.argv[1]).write_bytes(m)
print(f'{sys.argv[1]}: {FREE:#x}..{at:#x}')
