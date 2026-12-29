#!/usr/bin/env python3
"""#203: list the code sites that load a picture-mode setting id or store key, and the tables that hold COLOR 1-4.

Usage: OM3_MAIN=decoded_main python3 research/films-native/readers.py [ID ...]
A site is a byte match on `mov imm,reg` (8, 16 and 32 bit forms), so a constant with another meaning also shows.
`near` names the first call within 40 bytes after it: that call tells a setting id from an unrelated number.
"""
import os, struct, sys

BASE = 0x60021020
IDS = [111, 897, 898, 901, 903, 38017, 40209, 63153]
COLOR = (54, 55, 56, 64)
# code runs to 0x61440000, and the RAW edit module's code starts near 0x618c0000
CODE = ((BASE, 0x61440000), (0x618c0000, 0x61990000))
b = open(os.environ['OM3_MAIN'], 'rb').read()


def in_code(a):
    return any(lo <= a < hi for lo, hi in CODE)


def call_after(i, span=40):
    for j in range(i, min(i + span, len(b) - 7)):
        if b[j] == 0xdd:
            t = (BASE + j + struct.unpack_from('<i', b, j + 1)[0]) & 0xffffffff
        elif b[j] == 0xcd:
            t = (BASE + j + struct.unpack_from('<h', b, j + 1)[0]) & 0xffffffff
        else:
            continue
        if in_code(t):
            return t
    return 0


def sites(v):
    pats = []
    if v < 128:
        pats += [(bytes([op | r | r << 2, v]), 'imm8') for op in (0x80, 0x90) for r in range(4)]
    if v < 0x10000:
        pats += [(bytes([op | r]) + struct.pack('<H', v), 'imm16') for op in (0x2c, 0x24) for r in range(4)]
    pats += [(bytes([0xfc, op | r]) + struct.pack('<I', v), 'imm32') for op in (0xcc, 0xdc) for r in range(4)]
    out = []
    for p, kind in pats:
        i = b.find(p)
        while i >= 0:
            if in_code(BASE + i):
                out.append((BASE + i, kind, call_after(i + len(p))))
            i = b.find(p, i + 1)
    return sorted(out)


def tables():
    out = []
    for stride in (4, 8, 12, 16, 20, 24):
        i = b.find(struct.pack('<I', COLOR[0]))
        while i >= 0:
            if i + 3 * stride + 4 <= len(b) and all(struct.unpack_from('<I', b, i + k * stride)[0] == v
                                                    for k, v in enumerate(COLOR)):
                out.append((BASE + i, stride))
            i = b.find(struct.pack('<I', COLOR[0]), i + 1)
    return sorted(out)


if __name__ == '__main__':
    for v in [int(a, 0) for a in sys.argv[1:]] or IDS:
        rows = sites(v)
        callees = {}
        for a, kind, c in rows:
            callees.setdefault(c, []).append(a)
        print(f'== {v}: {len(rows)} sites')
        for c, at in sorted(callees.items(), key=lambda t: -len(t[1])):
            print(f'  near {c:#x}: {len(at)}  ' + ' '.join(f'{a:#x}' for a in at[:12]) + (' ...' if len(at) > 12 else ''))
    if not sys.argv[1:]:
        t = tables()
        print(f'== tables with COLOR 1-4 in a row: {len(t)}')
        for a, s in t:
            print(f'  {a:#x} stride {s}')
