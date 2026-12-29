#!/usr/bin/env python3
"""Decodes the camera's settings store from read-only memory dumps, to see what a RAW Data Edit pick changes (#155).

The dump is one read of the USB debug tool (`usb-debug` skill), which writes nothing:
    Om3Usb.exe read 62952000 8000 > before.txt      (or om3usb.py read ...)
settings_dump.py before.txt               the picture settings
settings_dump.py before.txt after.txt     every setting that differs between two dumps

Checked in om-emu against the camera's getter on each numbered setting. Not yet run on a camera.
"""
import re, struct, sys

AREA, SIZE = 0x62952000, 0x8000       # the settings store and its live 16-bit copy
WORDS, HALVES = 0x62952724, 0x62959262  # one entry per setting id
LAST_COLOR = 0x62953880               # the number of the COLOR picked last. It stays when another mode family is on
NAMES = {897: 'mode family', 8: 'contrast', 7: 'sharpness', 1016: 'shading', 382: 'shadows', 690: 'midtones',
         383: 'highlights', **{916 + i: f'saturation {i}' for i in range(12)}}
NAMED = {**{WORDS + 4 * i: f'{n} ({i})' for i, n in NAMES.items()}, LAST_COLOR: 'last COLOR number'}


def load(path):
    mem = {}
    raw = open(path, 'rb').read()  # PowerShell 5 writes UTF-16 with a BOM
    enc = 'utf-16' if raw[:2] in (b'\xff\xfe', b'\xfe\xff') else 'utf-8-sig' if raw[:3] == b'\xef\xbb\xbf' else 'latin-1'
    for line in raw.decode(enc).splitlines():
        m = re.match(r'\s*([0-9a-fA-F]{8}):((?: [0-9a-fA-F]{2}\b)+)', line)
        if m:
            for i, x in enumerate(m[2].split()):
                mem[int(m[1], 16) + i] = int(x, 16)
    missing = sum(a not in mem for a in range(AREA, AREA + SIZE))
    if missing:
        sys.exit(f'{path}: {missing} of {SIZE} bytes missing. Read {AREA:x} {SIZE:x} again.')
    return dict(zip(range(AREA, AREA + SIZE, 4),
                    struct.unpack(f'<{SIZE // 4}i', bytes(mem[a] for a in range(AREA, AREA + SIZE)))))


if __name__ == '__main__':
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    first, last = load(sys.argv[1]), load(sys.argv[-1])
    if len(sys.argv) == 2:
        for a, name in NAMED.items():
            print(f'{a:08x} {name:24} {first[a]}')
    else:
        for a in first:
            if a < HALVES - 2:
                if first[a] != last[a]:
                    kind = NAMED.get(a) or (f'word {(a - WORDS) // 4}' if a >= WORDS else 'not a numbered setting')
                    print(f'{a:08x} {kind:24} {first[a] & 0xffffffff:08x} -> {last[a] & 0xffffffff:08x}')
            else:
                for b, s in ((a, 0), (a + 2, 16)):
                    fv, lv = (first[a] >> s) & 0xffff, (last[a] >> s) & 0xffff
                    if fv != lv:
                        n = (b - HALVES) // 2
                        kind = NAMED.get(b) or ('not a numbered setting' if b == HALVES - 2 else f'live copy, id {n}')
                        print(f'{b:08x} {kind:24} {fv:04x} -> {lv:04x}')
