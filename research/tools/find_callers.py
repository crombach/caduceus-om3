#!/usr/bin/env python3
"""#127 (2026-12-06, analysis only): list every call site of a firmware function in the decoded OM-3 1.1 main block.

Usage: `python3 research/tools/find_callers.py ADDR [ADDR ...]` (runtime addresses, hex with `0x`). The GPI drawing API,
whose id-space addresses (`0x510Bxxxx`, as om-emu names them) map to runtime `+ 0x10000000` in the block we patch:
`GPI_DRAW_OSD_RECTANGLE 0x610f74e6`, `GPI_DRAW_OSD_LINE 0x610f73db`, `GPI_DRAW_RECT 0x610bceba`, `GPI_DRAW_BITMAP
0x610bd223`, `GPI_DRAW_COPY 0x610bd0b7` (also the OSD block copy), `GPI_SET_PALETTE 0x610bcb4f`.

Instruction encodings (checked this round by disassembly of a known site: `0x610f6640` = `cd 9b 0d f0 54` -> the LINE
port, `0x610f751b` = `dd 35 b3 19 00 ...` -> `0x61292850`): a long call is `dd` + imm32 little endian, relative to the
`dd` byte's own PC, then a mask byte and an extra byte (7 B); a short call is `cd` + imm16, also relative to the `cd`
byte, then mask + extra (5 B). Reads only; the file is `OM3_MAIN`: the decoded block (never committed) or a build's
main.bin (its own `call bl_rect` sites show up too).
"""
import os, struct, sys

main = os.environ.get('OM3_MAIN') or sys.exit('set OM3_MAIN to the decoded main block or a build main.bin')
b = open(main, 'rb').read()
BASE = 0x60021020                     # the block's first byte in the emulator's memory map (see research/README.md)
NAME = {0x610f74e6: 'GPI_DRAW_OSD_RECTANGLE', 0x610f73db: 'GPI_DRAW_OSD_LINE', 0x610bceba: 'GPI_DRAW_RECT',
        0x610bd223: 'GPI_DRAW_BITMAP', 0x610bd0b7: 'GPI_DRAW_COPY / OSD block copy', 0x610bcb4f: 'GPI_SET_PALETTE'}
want = {}
for a in sys.argv[1:]:
    t = int(a, 0)
    want[t] = NAME.get(t, '?')
if not want:
    want = dict(NAME)
hits = {}
for i in range(len(b) - 4):
    if b[i] == 0xdd and i + 7 <= len(b):
        t = (BASE + i + struct.unpack_from('<I', b, i + 1)[0]) & 0xFFFFFFFF
        if t in want:
            hits.setdefault(t, []).append((BASE + i, 'long  ', b[i:i + 7].hex()))
    elif b[i] == 0xcd:
        t = (BASE + i + struct.unpack_from('<h', b, i + 1)[0]) & 0xFFFFFFFF
        if t in want:
            hits.setdefault(t, []).append((BASE + i, 'short ', b[i:i + 5].hex()))
for t, label in sorted(want.items()):
    rows = sorted(hits.get(t, []))
    print(f'{t:#x}  {label}: {len(rows)} call sites')
    for a, kind, hx in rows:
        print(f'  {a:#x}  {kind} {hx}')
