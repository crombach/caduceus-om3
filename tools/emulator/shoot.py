#!/usr/bin/env python3
"""Emulator screenshots of a build, booted as emu_test.py boots it.

    shoot.py BUILD_DIR OUT_DIR 'TOKENS' ['TOKENS' ...]

Each TOKENS argument is one boot, with the settings carried to the next. A `shot:NAME.png` token saves
OUT_DIR/NAME.png in RGB. `{NAME}` expands any of emu_test.py's token constants, such as `{OPEN_BORDER}`.
Needs `. ~/om3-work/env.sh` and `OM3_FONT` / `OM3_FONT_BOLD`.
"""
import os
import pathlib
import re
import sys

REPO = pathlib.Path(__file__).resolve().parents[2]
sys.path[:0] = [str(REPO / 'tools/test'), str(REPO / 'research/showcase')]
import emu_test  # noqa: E402
from ycc2rgb import convert  # noqa: E402

CONSTANT = re.compile(r'\{([A-Z][A-Z0-9_]*)\}')
SHOT = re.compile(r'\bshot:(\S+)')


def expand(tokens):
    while (new := CONSTANT.sub(lambda m: getattr(emu_test, m[1]), tokens)) != tokens:
        tokens = new
    return tokens


def main():
    if len(sys.argv) < 4:
        sys.exit(__doc__)
    build, out = (pathlib.Path(p).resolve() for p in sys.argv[1:3])
    emu = os.environ.get('OM3_EMU') or sys.exit('OM3_EMU is not set: . ~/om3-work/env.sh first')
    out.mkdir(parents=True, exist_ok=True)
    card = out / 'card0.omsd'
    emu_test.make_card(emu, build, emu_test.newest_looks(), card)
    shots, syms = [], {}
    for i, tokens in enumerate(sys.argv[3:], 1):
        tokens = SHOT.sub(lambda m: f'shot:{out / m[1]}', expand(tokens))
        shots += SHOT.findall(tokens)
        card, _, errors, fatal = emu_test.run_boot(emu, build, out, i, emu_test.Boot(tokens), card, syms)
        if fatal or errors:
            sys.exit('\n'.join([fatal or '', *errors]).strip())
    for s in shots:
        convert(s, s)
        print(s)


if __name__ == '__main__':
    main()
