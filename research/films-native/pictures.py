"""The films' "FILM n" pictures in the sizes of the stock "COLOR 2" ones, drawn by firmware/mkicons.py."""
import os, pathlib, struct, sys

FONTS = pathlib.Path(os.environ['OM3_WORK']) / 'fonts'
os.environ.setdefault('OM3_FONT', str(FONTS / 'DejaVuSansCondensed.ttf'))
os.environ.setdefault('OM3_FONT_BOLD', str(FONTS / 'DejaVuSansCondensed-Bold.ttf'))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2] / 'firmware'))
import mkicons as mk

# COLOR 2's stock picture ids: the row's cell, the list's, with '*', the shooting screen, with '*', the control panel, with '*',
# the RAW and JPEG edits', with '*'
STOCK_IDS = (14522, 14523, 14524, 15707, 15711, 15747, 15751, 14577, 14578)
UNCACHED = 0x40000000                # the picture engine reads memory past the cache


def sp_star_film(n, parts, star):
    """The control panel's picture with a '*' after the number"""
    px = mk.sp_film(n, parts)
    used = px.any(axis=0).nonzero()[0]
    room = mk.SPW - star[0].shape[1]
    shift = max(0, used[-1] + 1 + mk.SP_DGAP - room)
    px = px[:, shift:]
    out = mk.np.zeros((mk.SPH, mk.SPW), dtype=mk.np.uint8)
    out[:, :px.shape[1]] = px
    x = used[-1] + 1 - shift + mk.SP_DGAP
    ink = star[0] != 0
    out[:, x:x + ink.shape[1]][ink] = star[0][ink]
    return out


def edit_film(px):
    """The control panel's lettering as the edit pages have it: at the left, with a dark edge"""
    MARGIN, EDGE, SOFT = 3, 9, 7
    columns = px.any(axis=0).nonzero()[0]
    px = mk.np.pad(px[:, columns[0]:columns[-1] + 1], ((0, 0), (MARGIN, MARGIN)))
    px = mk.np.pad(px, ((0, 0), (0, px.shape[1] % 2)))
    ink = px != 0
    near = mk.ndimage.binary_dilation(ink, iterations=2)
    out = mk.np.where(mk.ndimage.binary_dilation(near), SOFT, 0).astype(mk.np.uint8)
    out[near] = EDGE
    out[px > SOFT] = px[px > SOFT]
    return out


def build(at, films):
    """-> the pictures' slots, descriptors and streams as bytes for the address at: STOCK_IDS' styles, each with every film"""
    cell, digits = mk.film_top(), mk.film_digits()
    cell_star = mk.film_top(True)
    row, row_digits = mk.film_ltop(), mk.film_ldigits()
    lv, lv_star, sp, sp_star = mk.lv_parts(), mk.lv_star(), mk.sp_parts(), mk.sp_star()
    styles = (lambda n: mk.film_lcell(n, row, row_digits), lambda n: mk.film_cell(n, cell, digits),
              lambda n: mk.film_cell(n, cell_star, digits, True), lambda n: mk.lv_film(n, lv),
              lambda n: mk.lv_film(n, lv, lv_star), lambda n: mk.sp_film(n, sp), lambda n: sp_star_film(n, sp, sp_star),
              lambda n: edit_film(mk.sp_film(n, sp)), lambda n: edit_film(sp_star_film(n, sp, sp_star)))
    pictures = [f(n) for f in styles for n in range(1, films + 1)]
    slots = at
    descriptors = slots + 4 * len(pictures)
    stream_at = descriptors + 24 * len(pictures) + 7 & ~7
    words, heads, streams = b'', b'', b''
    for i, px in enumerate(pictures):
        h, w = px.shape
        s = mk.encode11(px.flatten().tolist(), w, h)
        words += struct.pack('<I', descriptors + 24 * i + UNCACHED)
        heads += struct.pack('<6H3I', 14, w, h, 8, 0, 0, len(s), stream_at + len(streams) + UNCACHED, 0)
        streams += s.ljust(len(s) + 3 & ~3, b'\0')
    return (words + heads).ljust(stream_at - at, b'\0') + streams
