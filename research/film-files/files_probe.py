#!/usr/bin/env python3
"""Runs the files probe's build in om-emu and prints what the camera's file routines returned (#232).

    files_probe.py BUILD_DIR OUT_DIR

Needs `. ~/om3-work/env.sh`, `OM3_FONT` / `OM3_FONT_BOLD`, and a build made with files-probe.patch.
"""
import os
import pathlib
import shutil
import struct
import subprocess
import sys

REPO = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / 'tools/test'))
import emu_test  # noqa: E402

FOLDER = 'OM3MOD/FILMS'
FILES = ['PORTRA.FLM', 'GOLD200.FLM', 'velvia.flm', 'Kodak Portra 400 Custom.FLM', 'NoSpaceLong.FLM', '._PORTRA.FLM',
         'README.TXT']
RECORD, FIRST, ROOM = 280, 64, 24                 # ffprobe.s: ff_buf's records and FF_N
OPENS = ['open velvia.flm', 'open KODAKP~1.FLM', 'open the long name with spaces', 'open NoSpaceLong.FLM',
         'create NoSpaceLong.FLM', 'create MYFILM.FLM', 'open MYFILM.FLM']


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    build, out = (pathlib.Path(p).resolve() for p in sys.argv[1:])
    emu = os.environ.get('OM3_EMU') or sys.exit('OM3_EMU is not set: . ~/om3-work/env.sh first')
    out.mkdir(parents=True, exist_ok=True)
    card, tmp, film = out / 'card0.omsd', out / 'card-next.omsd', out / 'film.bin'
    film.write_bytes(bytes(256))
    emu_test.make_card(emu, build, emu_test.newest_looks(), card)
    for name in FILES:
        subprocess.run([sys.executable, REPO / 'tools/emulator/card_add_file.py', card, tmp, film, FOLDER, name],
                       check=True, capture_output=True)
        shutil.move(tmp, card)
    after, _, errors, fatal = emu_test.run_boot(emu, build, out, 1, emu_test.Boot('s1 wait wait s1 wait wait'), card, {})
    if fatal or errors:
        sys.exit('\n'.join([fatal or '', *errors]).strip())
    got = out / 'FFPROBE.BIN'
    emu_test.card_tool(emu, 'get', after, 'OM3MOD/FFPROBE.BIN', got)
    d = got.read_bytes()
    count, = struct.unpack_from('<I', d, 8)
    for k in range(min(count, ROOM)):
        r = d[FIRST + RECORD * k:][:RECORD]
        print(f'listed  {r[24:].split(bytes(1))[0].decode("latin1"):<30} attributes {r[0]:#x}, '
              f'{struct.unpack_from("<I", r, 16)[0]} bytes')
    for k, what in enumerate(OPENS):
        print(f'{"ok    " if struct.unpack_from("<I", d, 28 + 4 * k)[0] else "failed"}  {what}')
    print(f'{"failed" if struct.unpack_from("<I", d, 60)[0] else "ok    "}  delete GOLD200.FLM')


if __name__ == '__main__':
    main()
