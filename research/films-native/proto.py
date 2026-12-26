#!/usr/bin/env python3
"""Throwaway prototype for #203: a stock OM-3 1.1 image with two films as COLOR numbers 5 and 6 (picture modes 66, 67).

proto.py OUT.bin      the films stand in COLOR 2's and COLOR 3's places in the pickers

Reads the decoded main image named by OM3_MAIN, and the assembler from OM3_TOOLCHAIN. The films' own code
is film.s. card_build.py makes SD card files of it for a camera.
"""
import os, pathlib, struct, subprocess, sys, tempfile

from proto_films import FILMS

HERE = pathlib.Path(__file__).resolve().parent
BASE = 0x60021020
FREE = 0x60f49800                    # section 6's extension, blank in the stock image
FIRST_PM, FIRST_COLOR = 66, 5
TEMPLATE_PM = 55                     # all films use COLOR 2's setting ids (film.s sends them to the film's record)
STANDS_FOR = {TEMPLATE_PM: FIRST_PM, TEMPLATE_PM + 1: FIRST_PM + 1} # COLOR 2 and COLOR 3's picture modes -> the films'
LAST_PM = FIRST_PM + len(FILMS) - 1
STOCK = {'value_get': 0x603f15b6, 'value_set': 0x603f1637, 'refresh': 0x604040ff, 'value_default': 0x60bb4a28, 'REFRESH_JOIN': 0x60403c81,
         'record_of': 0x6040547b, 'record_of_2': 0x60405484, 'ROW_TO_VALUE': 0x604050c7, 'VALUE_TO_ROW': 0x604050ee,
         'ROW_TO_VALUE_2': 0x604053a4, 'VALUE_TO_ROW_2': 0x604053d2,
         'screen_get': 0x603f039d, 'WHEEL_COLOR_4': 0x60b1d2ae, 'WHEEL_NONE': 0x60b1d6cc, 'WHEEL_JOIN': 0x60b1d363,
         'PANEL_COLOR_3': 0x60cceab8, 'PANEL_COLOR_4': 0x60cceb67, 'PANEL_JOIN': 0x60cced2b,
         'STAR_JOIN': 0x61247508}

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


# film.s
as_built = struct.pack(f'<{18 * len(FILMS)}i', *sum(FILMS, []))
records, built = place(as_built), place(as_built)        # what the menus change, and what a reset gives
# two stored rows per film, 4 words each: for the picture mode (111, 504, 505), then for the last COLOR (901)
rows = place(b''.join(struct.pack('<4I', *f) for n in range(FIRST_COLOR, FIRST_COLOR + len(FILMS))
                      for f in ((11, 0, n, 0), (11, n, 0, 0))))
tools = pathlib.Path(os.environ['OM3_TOOLCHAIN'])
with tempfile.TemporaryDirectory() as t:
    t = pathlib.Path(t)
    sh = lambda *c: subprocess.run([str(x) for x in c], check=True, capture_output=True, text=True).stdout
    sh(tools / 'gas/as-new', '--defsym', f'RECORDS={records}', '--defsym', f'BUILT={built}', '--defsym', f'FIRST_PM={FIRST_PM}', '--defsym',
       f'LAST_PM={LAST_PM}', '--defsym', f'ROWS={rows}', '--defsym', f'FIRST_COLOR={FIRST_COLOR}', '--defsym',
       f'STAND_IN_COLOR={TEMPLATE_PM - 53}', '-o', t / 'f.o', HERE / 'film.s')
    sh(tools / 'ld/ld-new', '-Ttext', hex(at), '-e', '0', *(f'--defsym={k}={v}' for k, v in STOCK.items()), '-o', t / 'f.elf', t / 'f.o')
    sh(tools / 'binutils/objcopy', '-O', 'binary', '-j', '.text', t / 'f.elf', t / 'f.bin')
    sym = {l.split()[2]: int(l.split()[0], 16) for l in sh(tools / 'binutils/nm-new', t / 'f.elf').splitlines()}
    place((t / 'f.bin').read_bytes())
for adr, was, name in ((0x603f0111, '1ccda414f014', 'film_get'), (0x603f011a, '1ccd1c15e010', 'film_set')):
    patch(adr, bytes.fromhex(was), b'\xdc' + struct.pack('<i', sym[name] - adr) + b'\xcb')

# GetDefault's call: the held OK, the '*' and the Reset guide compare with it
patch(0x60b86e7f, b'\xdd' + struct.pack('<i', STOCK['value_default'] - 0x60b86e7f) + b'\x00\x04',
      b'\xdd' + struct.pack('<i', sym['film_default'] - 0x60b86e7f) + b'\x00\x04')

# the converters between a stored row and a value
for adr, was, name in ((0x604050be, '87821e88cd', 'row_to_value'), (0x604050e5, '87821e88cd', 'value_to_row'),
                       (0x6040539a, '9387821e88', 'row_to_value_2'), (0x604053c8, '9387821e88', 'value_to_row_2')):
    patch(adr, bytes.fromhex(was), b'\xdc' + struct.pack('<i', sym[name] - adr))

# the pictures chosen by COLOR number
for adr, was, name in ((0x61247500, '58188501f1', 'star_film'),
                       (0x60b1d0a9, 'a004c905cc', 'wheel_film'), (0x60cce964, 'a003c905cc', 'panel_film')):
    patch(adr, bytes.fromhex(was), b'\xdc' + struct.pack('<i', sym[name] - adr))

# the refresh: a longer jump table
table = place(bytes(m[o(0x605e0350):o(0x605e0350) + 4 * 66]) + struct.pack('<I', sym['film_refresh']) * len(FILMS))
w32(0x60403320, table, 0x605e0350)
patch(0x60403316, b'\xaa\x41', bytes([0xaa, LAST_PM]))

# the pickers: item 111's three option lists, setting 901's list and the control panel's
lists = [(u32(0x6154c2a8 + 4 * i), 12, 48, (0,)) for i in (2, 5, 8)]
for base, step, n, offs in lists + [(0x6152f850, 20, 4, (0, 8)), (0x61538464, 20, 4, (4,))]:
    for k in range(n):
        for off in offs:
            adr = base + step * k + off
            w32(adr, STANDS_FOR.get(u32(adr), u32(adr)))

# the Picture Mode rows: {picture mode, setting id} for the film, the id COLOR 2's
for tab in (0x61536454, 0x615363b4, 0x6153678c, 0x6154cc60, 0x6154cc20, 0x6154cbc0, 0x615366ec, 0x6153674c, 0x6154cb50):
    template = u32(tab + 12)
    assert u32(tab + 8) == TEMPLATE_PM, hex(tab)
    for k in (1, 2):
        w32(tab + 8 * k, STANDS_FOR[u32(tab + 8 * k)])
        w32(tab + 8 * k + 4, template)
for k in range(8):                                       # the rows a held OK resets
    adr = 0x61536324 + 8 * k
    pm = struct.unpack_from('<H', m, o(adr))[0]
    struct.pack_into('<H', m, o(adr), STANDS_FOR.get(pm, pm))

# the names and icons on the other screens: {picture mode, text or picture id}, searched from the top
for tab in (0x61550fc0, 0x61552720, 0x61553dd0, 0x615561b8, 0x61556b48, 0x6155843c, 0x6155ab1c, 0x615b3044, 0x61646238,
            0x61646a08, 0x61647280, 0x61647748):
    assert [u32(tab + 8 * k) for k in range(3)] == [TEMPLATE_PM - 1, TEMPLATE_PM, TEMPLATE_PM + 1], hex(tab)
    for k in (1, 2):
        w32(tab + 8 * k, STANDS_FOR[u32(tab + 8 * k)])

# the Highlight & Shadow page: {picture mode, cursor id, shadows, highlights, midtones}
for k in (1, 2):
    adr = 0x615fe79c + 20 * k
    w32(adr, STANDS_FOR[u32(adr)])
    for j in range(1, 5):
        w32(adr + 4 * j, u32(0x615fe7b0 + 4 * j))

# `cmp 55` / `cmp 56` in the code that asks for a COLOR's '*', tone ids, and saturation ids
for adr in (0x6129ba18, 0x6129ba83, 0x611d0e2e, 0x611d1872, 0x61234c9f, 0x61234cbc, 0x612ce11c, 0x612cf5c0):
    second = adr + (10 if adr == 0x6129ba18 else 4)
    for site, pm in ((adr, 55), (second, 56)):
        assert m[o(site) + 1] == pm, hex(site)
        m[o(site) + 1] = STANDS_FOR[pm]
w32(0x6129ba1c + 2, 0x6037eca0, 0x6037ed30)                 # and COLOR 2's ids for the second film
w32(0x611d1890 + 2, u32(0x611d1888 + 2))

# the menu's row list: a hash switch on picture mode + 1 (32 slots of {key, code}), taken for modes 0..65
patch(0x611bd87e, b'\xa5\x41', bytes([0xa5, LAST_PM]))
SWITCH = 0x61533520
slot = lambda i: struct.unpack_from('<II', m, o(SWITCH) + 8 * (i & 31))
code = dict(slot(i) for i in range(32))[TEMPLATE_PM + 1]
for pm in range(FIRST_PM, LAST_PM + 1):
    i = pm + 1
    while slot(i)[0]:
        i += 1
    struct.pack_into('<II', m, o(SWITCH) + 8 * (i & 31), pm + 1, code)
assert any(not slot(i)[0] for i in range(32)), 'the switch needs an empty slot'
# two jump tables for modes 21..65
for bound, load, tab in ((0x611bd9a4, 0x611bd9af, 0x6153346c), (0x612cc942, 0x612cc94d, 0x61645990)):
    new = place(bytes(m[o(tab):o(tab) + 4 * 45]) + struct.pack('<I', u32(tab + 4 * (TEMPLATE_PM - 21))) * len(FILMS))
    patch(bound, b'\xa0\x41', bytes([0xa0, LAST_PM]))
    w32(load, new, tab)
pathlib.Path(sys.argv[1]).write_bytes(m)
print(f'{sys.argv[1]}: {FREE:#x}..{at:#x}, records {records:#x}')
