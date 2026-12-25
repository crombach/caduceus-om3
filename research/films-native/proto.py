#!/usr/bin/env python3
"""Throwaway prototype for #203: a stock OM-3 1.1 image with one film as COLOR number 5 (picture mode 66).

proto.py OUT.bin            the film in the settings rows, the refresh, and COLOR 2's place in the pickers
proto.py OUT.bin --rows     the settings rows only (no refresh branch, stock pickers)

Emulator only. Reads the decoded main image named by OM3_MAIN.
"""
import argparse, os, struct

BASE = 0x60021020
FREE = 0x60f49800            # section 6's extension, blank in the stock image
FILM_PM, FILM_COLOR = 66, 5
COLOR2_PM = 55
REC_PM, REC_LAST_COLOR = 0x60619398, 0x6061912c + 20 * 98     # the converter records of settings 111 and 901
JUMP, JUMP_LOAD, JUMP_BOUND = 0x605e0350, 0x6040331e, 0x60403316
TAIL = 0x60403c81            # the refresh, after a COLOR branch's last read
FILM = dict(sat=[-2, 1, 0, -1, 2, -2, 1, -1, 0, 1, 2, -1], contrast=1, sharp=-1, shading=2, hs=[1, -1, 2])

ap = argparse.ArgumentParser()
ap.add_argument('out')
ap.add_argument('--rows', action='store_true')
a = ap.parse_args()
m = bytearray(open(os.environ['OM3_MAIN'], 'rb').read())
o = lambda adr: adr - BASE
at = FREE


def place(data):
    global at
    assert set(m[o(at):o(at) + len(data)]) == {0xff}, hex(at)
    m[o(at):o(at) + len(data)] = data
    here, at = at, (at + len(data) + 3) & ~3
    return here


def add_row(rec, sid, fields):
    got, _, rows, vals, size, stride, _ = struct.unpack_from('<HHIIHHI', m, o(rec))
    assert (got, stride) == (sid, 64), (got, stride)
    new_rows = place(bytes(m[o(rows):o(rows) + size]) + struct.pack('<16I', *fields, *[0] * (16 - len(fields))))
    n = size // 64
    new_vals = place(bytes(m[o(vals):o(vals) + 4 * n]) + struct.pack('<I', FILM_PM))
    struct.pack_into('<IIH', m, o(rec) + 4, new_rows, new_vals, size + 64)


add_row(REC_PM, 111, (11, 0, FILM_COLOR, 0))
add_row(REC_LAST_COLOR, 901, (11, FILM_COLOR))
if not a.rows:
    d0 = lambda v: bytes([0x80, v & 255])                    # mov imm8,d0
    put = lambda off, v: d0(v) + bytes([0x42, off])          # mov imm8,d0 ; mov d0,(off,sp)
    s = FILM['sat']
    # the refresh's locals, as COLOR 2's branch 0x6040391a fills them
    code = put(16, FILM['contrast']) + put(32, FILM['sharp']) + put(36, 0) + put(28, 0) + put(24, 1)
    code += put(8, FILM['hs'][0]) + d0(FILM['hs'][1]) + b'\xf1\xe3' + bytes([0x8f, FILM['hs'][2] & 255])
    for off, v in zip((80, 132, 136, 60, 64, 68, 48, 52, 56, 72, 88, 92), [FILM['shading'], *s]):
        code += put(off, v)
    code += d0(s[-1])
    branch = place(code + b'\xdc' + struct.pack('<i', TAIL - (at + len(code))))
    table = place(bytes(m[o(JUMP):o(JUMP) + 4 * 66]) + struct.pack('<I', branch))
    assert bytes(m[o(JUMP_LOAD):o(JUMP_LOAD) + 6]) == b'\xfc\xdc' + struct.pack('<I', JUMP)
    struct.pack_into('<I', m, o(JUMP_LOAD) + 2, table)
    assert bytes(m[o(JUMP_BOUND):o(JUMP_BOUND) + 2]) == b'\xaa\x41'
    m[o(JUMP_BOUND) + 1] = FILM_PM
    # the pickers: COLOR 2's entries offer the film instead
    for i in (2, 5, 8):                                      # item 111's three option lists
        lst = struct.unpack_from('<I', m, o(0x6154c2a8) + 4 * i)[0]
        n = 0
        for k in range(48):
            if struct.unpack_from('<I', m, o(lst) + 12 * k)[0] == COLOR2_PM:
                struct.pack_into('<I', m, o(lst) + 12 * k, FILM_PM); n += 1
        assert n == 1, hex(lst)
    for adr in (0x6152f850 + 20, 0x6152f850 + 28, 0x61538464 + 24):   # setting 901's list, the control panel's
        assert struct.unpack_from('<I', m, o(adr))[0] == COLOR2_PM, hex(adr)
        struct.pack_into('<I', m, o(adr), FILM_PM)
    # the Picture Mode rows: each {picture mode, setting id} entry of COLOR 2 becomes the film's. Contrast, Sharpness and
    # Shading point at the camera's current settings, which the refresh fills
    for tab, was, sid in ((0x61536454, 909, 8), (0x615363b4, 905, 7), (0x6153678c, 913, 1016), (0x6154cc60, 909, 8),
                          (0x6154cc20, 905, 7), (0x6154cbc0, 913, 1016), (0x615366ec, 5441, 5441),
                          (0x6153674c, 5449, 5449), (0x6154cb50, 2202, 2202)):
        assert struct.unpack_from('<II', m, o(tab) + 8) == (COLOR2_PM, was), hex(tab)
        struct.pack_into('<II', m, o(tab) + 8, FILM_PM, sid)
    for k in range(8):                                       # which rows each picture mode has
        adr = 0x61536324 + 8 * k
        if struct.unpack_from('<H', m, o(adr))[0] == COLOR2_PM:
            struct.pack_into('<H', m, o(adr), FILM_PM)
    # the menu's row list: a hash switch on picture mode + 1 (32 slots of {key, code}), taken for modes 0..65
    assert bytes(m[o(0x611bd87e):o(0x611bd880)]) == b'\xa5\x41'
    m[o(0x611bd87f)] = FILM_PM
    slots = [struct.unpack_from('<II', m, o(0x61533520) + 8 * i) for i in range(32)]
    i = (FILM_PM + 1) & 31
    while slots[i][0]:
        i = (i + 1) & 31
    struct.pack_into('<II', m, o(0x61533520) + 8 * i, FILM_PM + 1, dict(slots)[COLOR2_PM + 1])
    assert sum(not k for k, _ in slots) >= 2, 'the switch needs an empty slot left'
    print('row switch: free slots', sum(not k for k, _ in slots) - 1)
    # two jump tables for modes 21..65
    for bound, load, tab in ((0x611bd9a4, 0x611bd9ad, 0x6153346c), (0x612cc942, 0x612cc94b, 0x61645990)):
        assert bytes(m[o(bound):o(bound) + 2]) == b'\xa0\x41' and m[o(load):o(load) + 6] == b'\xfc\xdc' + struct.pack('<I', tab)
        new = place(bytes(m[o(tab):o(tab) + 4 * 45]) + bytes(m[o(tab) + 4 * (COLOR2_PM - 21):o(tab) + 4 * (COLOR2_PM - 20)]))
        m[o(bound) + 1] = FILM_PM
        struct.pack_into('<I', m, o(load) + 2, new)
open(a.out, 'wb').write(m)
print(f'{a.out}: film at {FREE:#x}..{at:#x}')
