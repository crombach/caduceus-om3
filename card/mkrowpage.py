#!/usr/bin/env python3
"""The Halation and Film Grain pages (feature/menu-order): one row each in Picture Mode, both values at once.

The page is the guide picture (680 x 114 at y 464, mkhbar.PW / PH) on the colour wheel screen, as the Split toning
row's bar, with the camera's wheel and its dial labels hidden. Top to bottom: the title and a grey note (neither
effect shows in live view), then two bars: Strength (the rear dial) and Radius or Size (the front dial). Each bar: the
dial's sign, its name and value, and a scale of cells dark on the left to bright on the right (Halation's orange,
Film Grain's grey), with a caret above and below the value's cell. Lower values always on the left.

Values: Halation Strength 0..5, Radius 1 Tight, 2 Medium, 3 Wide; Film Grain Strength 0..5, Size 1 Fine, 2 Medium,
3 Coarse.

Each row of the picture is made of parts (rowpages.s pg_join does what stream() does): a title row (680 px) per page,
or a bar row: its label part (PG_LW: margin, sign, name and value), its scale part (PG_SW) and a clear part to the
picture's width. The parts are stored once each in a pool of 9-bit tokens (as card/mkbars.py) with their own colour
map; the scales' colours are palette 62's spare entries 108..116 (mkhbar.SLOT0), written at each draw (pg_pal).

usage: mkrowpage.py OUT.inc [--preview PNG]"""
import argparse
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from mkguides import raster, BOLD
from mkhbar import BG, SLOT0, SHOW, PW, PH, GHDR, row_tokens, pack

TH, BH = 38, 38                       # the title band's rows, each bar's rows (TH + 2 BH = PH)
LW, SW = 262, 408                     # a bar row's label (name, value, filler) and its scale (cells); the rest is clear
NW, DW = 200, 20                      # the label's name part (margin, sign, name) and value part (one digit)
TITLE_CAP, NOTE_CAP, NAME_CAP = 26, 17, 21   # letter heights (camera test 1: 21 / 13 / 16 were too small)
TITLE_BASE, NAME_BASE = 31, 29
PADW = PW - LW - SW
X0 = 24                               # the label part's margin (the block centred under the screen's middle)
SIGN = (X0, X0 + 34)                      # the dial sign's columns
NAME_X = X0 + 44
CELL_Y = (11, 25)                     # the scale cells' rows in a bar band
GAP = 4
STEPS = {'Strength': 6, 'Radius': 3, 'Size': 3}
LOW = {'Strength': 0, 'Radius': 1, 'Size': 1}
SECOND = ('Radius', 'Size')           # page 0 Halation, 1 Film Grain
TITLES = ('Halation', 'Film Grain')
NOTE = 'photos only, not in live view'
DARK, LIGHT = 40, 255
ORANGE = ((70, 28, 6), (255, 150, 40))  # Halation's scales: dark to bright orange (Film Grain's grey)
GREY_TXT = 11                         # palette 62: 0xffaaaaaa
RAMP6 = list(range(SLOT0, SLOT0 + 6))
RAMP3 = list(range(SLOT0 + 6, SLOT0 + 9))
NPAL = 9
assert TH + 2 * BH == PH and PADW > 0


def edge(fillm, soft=None):
    """a white fill in a 2-px dark outline, its soft edge pixels light grey: mkguides.edge without the outer rings,
    so the bigger letters fit HB_BUF (camera test 1)"""
    e = ndimage.distance_transform_edt(~fillm)
    out = np.zeros(fillm.shape, dtype=np.uint8)
    out[(e > 0) & (e <= 2.0)] = 7
    if soft is not None: out[(e > 0) & (e <= 1.0) & soft] = 11
    out[fillm] = 10
    return out


def ramp(n):
    return [round(DARK + (LIGHT - DARK) * k / (n - 1)) for k in range(n)]


def pal(p):
    """page p's 9 colours (ARGB) of entries 108..116: the 6-cell ramp, then the 3-cell one; Halation's orange"""
    if p == 1:
        return [0xff000000 | g << 16 | g << 8 | g for g in ramp(6) + ramp(3)]
    (r0, g0, b0), (r1, g1, b1) = ORANGE
    mix = lambda f: 0xff000000 | round(r0 + (r1 - r0) * f) << 16 | round(g0 + (g1 - g0) * f) << 8 | round(b0 + (b1 - b0) * f)
    return [mix(k / (n - 1)) for n in (6, 3) for k in range(n)]


def text(word, cap, bold=False):
    paths = BOLD if bold else None
    kw = {'paths': paths} if bold else {}
    for fs in range(8, 60):
        r = np.nonzero((raster('H', fs, 1.0, **kw) > 128).any(axis=1))[0]
        if r.max() - r.min() + 1 >= cap: break
    a = raster(word, fs, 1.0, **kw)
    base = np.nonzero((raster('H', fs, 1.0, **kw) > 128).any(axis=1))[0].max()
    return a, base


def put_text(out, word, cap, x, base_row, bold=False, grey=False):
    """word with its baseline on base_row from column x, the camera's outline style -> its width"""
    a, base = text(word, cap, bold)
    m = np.zeros(out.shape, dtype=bool); s = np.zeros(out.shape, dtype=bool)
    y0 = base_row - base
    h, w = a.shape
    ys, xs = slice(max(0, y0), min(out.shape[0], y0 + h)), slice(x, x + w)
    sub = a[ys.start - y0:ys.stop - y0]
    m[ys, xs] = sub > 128; s[ys, xs] = (sub > 40) & (sub <= 128)
    e = edge(m, s & ~m)
    if grey:
        e[e == 10] = GREY_TXT
    out[e != 0] = e[e != 0]
    return w


def sign(out, front):
    """the dial's sign: a toothed arc band, its teeth up (front dial) or down (rear dial)"""
    S = 4
    w, h = SIGN[1] - SIGN[0], 20
    im = Image.new('L', (w * S, h * S), 0); d = ImageDraw.Draw(im)
    cx, ro, ri = w * S / 2, 11 * S, 6 * S
    cy = (h - 3) * S if front else 3 * S
    a0, a1 = (195, 345) if front else (15, 165)
    d.pieslice((cx - ro, cy - ro, cx + ro, cy + ro), a0, a1, fill=255)
    for t in range(5):
        ang = np.radians(a0 + (a1 - a0) * (t + 0.5) / 5)
        tx, ty = cx + (ro + 1.5 * S) * np.cos(ang), cy + (ro + 1.5 * S) * np.sin(ang)
        d.ellipse((tx - 2.5 * S, ty - 2.5 * S, tx + 2.5 * S, ty + 2.5 * S), fill=255)
    d.ellipse((cx - ri, cy - ri, cx + ri, cy + ri), fill=0)
    m = np.array(im.resize((w, h), Image.LANCZOS)) > 100
    y0 = (BH - h) // 2
    reg = np.zeros(out.shape, dtype=bool); reg[y0:y0 + h, SIGN[0]:SIGN[1]] = m
    e = edge(reg)
    put = e != 0
    out[put] = e[put]


def name_part(name, front):
    """NW x BH: the dial's sign and the name"""
    out = np.full((BH, NW), BG, dtype=np.uint8)
    sign(out, front)
    w = put_text(out, name, NAME_CAP, NAME_X, NAME_BASE)
    assert NAME_X + w + 6 <= NW, name
    return out


def digit_part(v):
    """DW x BH: the value, one digit"""
    out = np.full((BH, DW), BG, dtype=np.uint8)
    a, _ = text(str(v), NAME_CAP)
    put_text(out, str(v), NAME_CAP, (DW - a.shape[1]) // 2, NAME_BASE)
    return out


def cell_part(n, k, caret):
    """one cell of an n-cell scale (SW / n wide: its colour, the gap to the next), the caret above and below it or
    not"""
    cw = SW // n
    out = np.full((BH, cw), BG, dtype=np.uint8)
    out[CELL_Y[0]:CELL_Y[1] + 1, GAP // 2:cw - GAP // 2] = (RAMP6 if n == 6 else RAMP3)[k]
    if not caret:
        return out
    cx = cw / 2
    S = 4
    im = Image.new('L', (cw * S, BH * S), 0)
    ImageDraw.Draw(im).polygon([((cx - 5) * S, 3 * S), ((cx + 5) * S, 3 * S), (cx * S, 8.5 * S)], fill=255)
    tri = np.array(im.resize((cw, BH), Image.LANCZOS)) > 100
    low = tri[:CELL_Y[0]][::-1]                   # the lower caret: the upper one mirrored about the cells' middle
    mid2 = CELL_Y[0] + CELL_Y[1]
    for y in range(CELL_Y[0]):
        tri[mid2 - y] |= low[CELL_Y[0] - 1 - y]
    e = edge(tri)
    put = (e != 0) & ((out == BG) | tri)
    out[put] = e[put]
    return out


def title_part(p):
    out = np.full((TH, PW), BG, dtype=np.uint8)
    w = put_text(out, TITLES[p], TITLE_CAP, X0, TITLE_BASE, bold=True)
    put_text(out, NOTE, NOTE_CAP, X0 + w + 18, TITLE_BASE, grey=True)
    return out


NAMES = ('Strength',) + SECOND        # name parts: 0 Strength (rear dial), 1 Radius, 2 Size (front dial)


def clamp(v, lo, hi):
    return max(lo, min(hi, v))


def rows(p, s, b, P=None):
    """page p (0 Halation, 1 Film Grain), strength s (0..5), second value b (1..3) -> the picture's rows as parts"""
    P = P or pieces()
    s, b = clamp(s, 0, 5), clamp(b, 1, 3)
    out = [[P['title'][p][y]] for y in range(TH)]
    for nm, v, n, i in ((0, s, 6, s), (1 + p, b, 3, b - 1)):
        parts = [P['name'][nm], P['digit'][v], P['fill']] + [P['cell'][n][k][int(k == i)] for k in range(n)]
        out += [[q[y] for q in parts] + [np.zeros(PADW, dtype=np.uint8)] for y in range(BH)]
    return out


def pieces():
    return dict(title=[title_part(p) for p in (0, 1)], name=[name_part(n, k > 0) for k, n in enumerate(NAMES)],
                digit=[digit_part(v) for v in range(6)], fill=np.full((BH, LW - NW - DW), BG, dtype=np.uint8),
                cell={n: [[cell_part(n, k, c) for c in (0, 1)] for k in range(n)] for n in (6, 3)})


def render(p, s, b, P=None):
    a = np.array([np.concatenate(r) for r in rows(p, s, b, P)], dtype=np.uint8)
    assert a.shape == (PH, PW)
    return a


def stream(p, s, b, P=None):
    toks = []
    for r in rows(p, s, b, P):
        for part in r: toks += row_tokens(part)
    return pack(toks)


def inc(P=None):
    """rowpage.inc for rowpages.s (.ext11): pg_pool / pg_cmap (9-bit tokens, as mkbars), pg_t (2 x TH title rows),
    then per bar row y (BH): pg_nm (3 name parts x BH), pg_dg (6 digit parts x BH), pg_fl (the filler, BH), pg_c6 (6 cells
    x 2 (caret) x BH), pg_c3 (3 cells x 2 x BH); pg_pal (entries 108..116, Halation's then Film Grain's), PG_WORST
    (the longest stream)."""
    P = P or pieces()
    toks, at = [], {}

    def tid(row):
        t = tuple(row_tokens(row))
        if t not in at:
            at[t] = len(toks); toks.extend(t)
        return at[t]
    pad = tid(np.zeros(PADW, dtype=np.uint8))
    t = [tid(P['title'][p][y]) for p in (0, 1) for y in range(TH)]
    nm = [tid(P['name'][k][y]) for k in range(3) for y in range(BH)]
    dg = [tid(P['digit'][v][y]) for v in range(6) for y in range(BH)]
    fl = [tid(P['fill'][y]) for y in range(BH)]
    c6 = [tid(P['cell'][6][k][c][y]) for k in range(6) for c in (0, 1) for y in range(BH)]
    c3 = [tid(P['cell'][3][k][c][y]) for k in range(3) for c in (0, 1) for y in range(BH)]
    cols = sorted({x >> 4 for x in toks})
    assert len(cols) <= 32 and len(toks) < 65536
    code = {c: i for i, c in enumerate(cols)}
    bits = nb = 0; pool = bytearray()
    for x in toks:
        bits |= (code[x >> 4] << 4 | (x & 15)) << nb; nb += 9
        while nb >= 8:
            pool.append(bits & 255); bits >>= 8; nb -= 8
    if nb: pool.append(bits & 255)
    pool += b'\0\0'
    worst = max(len(stream(p, a, b, P)) for p in (0, 1) for a in range(6) for b in (1, 2, 3))
    hw = lambda xs: ''.join(' .short ' + ','.join(str(x) for x in xs[i:i + 16]) + '\n' for i in range(0, len(xs), 16))
    bw = lambda xs: ''.join(' .byte ' + ','.join(str(x) for x in xs[i:i + 32]) + '\n' for i in range(0, len(xs), 32))
    return (f'.set PG_WORST, {worst}\n.set PG_TH, {TH}\n.set PG_BH, {BH}\n.set PG_LW, {LW}\n.set PG_SW, {SW}\n'
            f'.set PG_PADW, {PADW}\n.set PG_PADT, {pad}\n.set PG_NPAL, {NPAL}\n.set PG_NW, {NW}\n.set PG_DW, {DW}\n'
            f'.set PG_FW, {LW - NW - DW}\n.set PG_C6W, {SW // 6}\n.set PG_C3W, {SW // 3}\n'
            '.balign 4\npg_pal:\n' + ''.join(f' .long {x:#010x}\n' for x in pal(0) + pal(1)) +
            '.balign 2\npg_t:\n' + hw(t) + 'pg_nm:\n' + hw(nm) + 'pg_dg:\n' + hw(dg) + 'pg_fl:\n' + hw(fl) +
            'pg_c6:\n' + hw(c6) + 'pg_c3:\n' + hw(c3) +
            'pg_cmap:\n' + bw(cols) + 'pg_pool:\n' + bw(list(pool)) + '.balign 4\n')


def preview(states, path, scale=2, ground=(30, 30, 30)):
    P = pieces()
    sheet = Image.new('RGB', (PW * scale, (PH + 6) * scale * len(states)), (60, 60, 60))
    for k, st in enumerate(states):
        b = render(*st, P=P)
        show = {**SHOW, BG: ground, 0: ground, 9: tuple(round(x * 0.47) for x in ground),
                **{SLOT0 + i: ((c >> 16) & 255, (c >> 8) & 255, c & 255) for i, c in enumerate(pal(st[0]))}}
        rgb = Image.new('RGB', (PW, PH)); rgb.putdata([show.get(int(v), (255, 0, 255)) for v in b.flatten()])
        sheet.paste(rgb.resize((PW * scale, PH * scale), Image.NEAREST), (0, k * (PH + 6) * scale))
    sheet.save(path)


if __name__ == '__main__':
    ap = argparse.ArgumentParser(); ap.add_argument('out'); ap.add_argument('--preview')
    a = ap.parse_args()
    s = inc()
    open(a.out, 'w').write(s)
    if a.preview:
        preview([(0, 3, 2), (1, 0, 1), (1, 5, 3)], a.preview)
