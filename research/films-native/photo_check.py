#!/usr/bin/env python3
"""What the camera wrote into JPEGs about their profile: photo_check.py FILE.JPG ...

The first 256 KB of a file is enough. Prints the text in ImageDescription, the maker notes' profile values, and the film
that has these saturations and tones as built.
"""
import pathlib, struct, sys

from proto_films import FILM_NAMES, FILMS

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / 'sl-steps'))
import makernote

IMAGE_DESCRIPTION, EXIF = 0x10e, 0x8769
FORMATS = {1: 'B', 3: 'H', 4: 'I', 6: 'b', 8: 'h', 9: 'i'}


def directory(b, base, at):
    found = {}
    for i in range(struct.unpack_from('<H', b, base + at)[0]):
        entry = base + at + 2 + 12 * i
        tag, kind, n, value = struct.unpack_from('<HHII', b, entry)
        size = n * {1: 1, 2: 1, 3: 2, 4: 4, 5: 8, 6: 1, 7: 1, 8: 2, 9: 4, 10: 8, 13: 4}.get(kind, 1)
        found[tag] = kind, n, base + value if size > 4 else entry + 8, value
    return found


def values(b, d, tag):
    if tag not in d:
        return None
    kind, n, at, _ = d[tag]
    return struct.unpack_from(f'<{n}{FORMATS[kind]}', b, at) if kind in FORMATS else b[at:at + n]


for path in sys.argv[1:]:
    try:
        b = pathlib.Path(path).read_bytes()[:1 << 18]
        tiff = b.index(b'Exif\0\0') + 6
        main = directory(b, tiff, struct.unpack_from('<I', b, tiff + 4)[0])
        tags = {k: v for k, (_, v) in makernote.read(path).items()}
        text = values(b, main, IMAGE_DESCRIPTION) or b''
        saturations, shading = tags.get('2020.0539'), tags.get('2020.053a')
        tone = tags.get('2020.052e')
        film = [f'FILM {n} {name}' for n, (name, f) in enumerate(zip(FILM_NAMES, FILMS), 1)
                if saturations and tuple(f[:12]) == saturations[2:14] and (f[13], f[15], f[14]) == tone[1:12:4]]
        print(f"{pathlib.Path(path).name}: text {text.rstrip(bytes(1)).decode('ascii', 'replace')!r}, "
              f"mode {tags.get('2020.0520')}")
        print(f"  saturations {saturations and saturations[2:]}, film with these: {', '.join(film) or 'none'}")
        print(f"  shading {shading}, highlights, shadows, midtones {tone and tone[1:12:4]}")
        print(f"  aspect {tags.get('2040.1112')}")
    except Exception as error:
        print(f"{pathlib.Path(path).name}: {error}")
