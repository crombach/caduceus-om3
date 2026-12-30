"""The flashed part of the #203 prototype (flashed.s and flashed_load.s), put into a main image."""
import os, pathlib, struct, subprocess, tempfile

from proto_films import FILMS

HERE = pathlib.Path(__file__).resolve().parent
BASE = 0x60021020
AT = 0x6031e920                      # section 1's tail, blank in the stock image and loaded before the settings are used
FIRST_PM, FIRST_COLOR = 66, 5
LAST_PM = FIRST_PM + len(FILMS) - 1
STOCK = {'record_of': 0x6040547b, 'record_of_2': 0x60405484, 'ROW_TO_VALUE': 0x604050c7, 'VALUE_TO_ROW': 0x604050ee,
         'ROW_TO_VALUE_2': 0x604053a4, 'VALUE_TO_ROW_2': 0x604053d2,
         'REFRESH_STOCK': 0x6040331d, 'REFRESH_DEFAULT': 0x60403f11, 'REFRESH_JOIN': 0x60403c81,
         'SHOWN_ID_JOIN': 0x60400b72, 'bank_get': 0x604197e2, 'current_get': 0x60419837}
SAVED = 0x62920700 + 0x3c100         # the camera's settings image, in its unused end. Free up to +0x3c400
SAVED_VALUES = 4                     # after a word that names the films. flashed.s reads the values here, 18 bytes per film,
SAVED_HIDDEN = SAVED_VALUES + 18 * len(FILMS)            # and here a 1 for each film hidden from the lists: a camera
SAVED_BRACKETED = SAVED_HIDDEN + len(FILMS)              # keeps its loader, so they must not move. Then a 1 for each
N_SAVED = SAVED_BRACKETED + len(FILMS)                   # film that ART BKT takes
assert N_SAVED <= 0x300
SHOW = 0x2c00                        # setting ids stock does not have: is this film shown, 1 or 0,
BRACKET = SHOW + len(FILMS)          # and does ART BKT take it
EXT2 = (0x607187a8, 0x60718800)       # section 2's tail, blank in the stock image
LOAD_SITE = 0x60404a58               # the settings list load's call of the stored-set read (`call ..,[d2],8`)
REFRESH_SITE = 0x60403316            # cmp 65,d2, and the start of the branch on it
SITES = ((REFRESH_SITE, 'aa41c705cc', 'refresh_mode'),
         (0x604050be, '87821e88cd', 'row_to_value'), (0x604050e5, '87821e88cd', 'value_to_row'),
         (0x6040539a, '9387821e88', 'row_to_value_2'), (0x604053c8, '9387821e88', 'value_to_row_2'),
         (0x60400b6d, 'f1e12c800c', 'shown_id'))


def link(source, at, constants, stock):
    """Assembles `source` (a file of this folder) at `at`. Returns its bytes and {symbol: address}."""
    tools = pathlib.Path(os.environ['OM3_TOOLCHAIN'])
    defs = lambda d: [f'--defsym={k}={v}' for k, v in d.items()]
    sh = lambda *c: subprocess.run([str(x) for x in c], check=True, stdout=subprocess.PIPE, text=True).stdout
    with tempfile.TemporaryDirectory() as t:
        t = pathlib.Path(t)
        sh(tools / 'gas/as-new', *defs(constants), '-o', t / 'f.o', HERE / source)
        sh(tools / 'ld/ld-new', '-Ttext', hex(at), '-e', '0', *defs(stock), '-o', t / 'f.elf', t / 'f.o')
        sh(tools / 'binutils/objcopy', '-O', 'binary', '-j', '.text', t / 'f.elf', t / 'f.bin')
        names = [l.split() for l in sh(tools / 'binutils/nm-new', t / 'f.elf').splitlines()]
        return (t / 'f.bin').read_bytes(), {n[2]: int(n[0], 16) for n in names}


def put(m, adr, data, was=None):
    """data into the image m, over blank bytes or over the bytes was"""
    i = adr - BASE
    assert m[i:i + len(data)] == (was or b'\xff' * len(data)), hex(adr)
    m[i:i + len(data)] = data


def jump(m, adr, was, to):
    put(m, adr, b'\xdc' + struct.pack('<i', to - adr), bytes.fromhex(was))


def add(m):
    """The flashed code and the films' stored rows into the image m -> the first address after them, {symbol: address}"""
    # two rows per film, a word for each setting they fill (stock table 0x605b49d4): for the picture mode (111, 504, 505),
    # then for the last COLOR (901)
    rows = b''.join(struct.pack('<6I', 11, 0, n, 0, 11, n) for n in range(FIRST_COLOR, FIRST_COLOR + len(FILMS)))
    code, sym = link('flashed.s', AT + len(rows),
                     dict(ROWS=AT, VALUES=SAVED + SAVED_VALUES, HIDDEN=SAVED + SAVED_HIDDEN, SHOW=SHOW,
                          FIRST_PM=FIRST_PM, LAST_PM=LAST_PM, FIRST_COLOR=FIRST_COLOR), STOCK)
    put(m, AT, rows + code)
    for adr, was, name in SITES:
        jump(m, adr, was, sym[name])
    load, load_sym = link('flashed_load.s', EXT2[0], dict(FIRST_PM=FIRST_PM, LAST_PM=LAST_PM, FIRST_COLOR=FIRST_COLOR), STOCK)
    assert len(load) <= EXT2[1] - EXT2[0], len(load)
    put(m, EXT2[0], load)
    put(m, LOAD_SITE, b'\xdd' + struct.pack('<i', load_sym['video_load'] - LOAD_SITE) + b'\x80\x08',
        bytes.fromhex('dd8a4d01008008'))
    return (AT + len(rows) + len(code) + 15) & ~15, {**sym, 'video_load': load_sym['video_load']}
