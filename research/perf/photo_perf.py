#!/usr/bin/env python3
"""What Halation, Film Grain and the Border cost on a photo: our passes called directly in om-emu.

    python3 research/perf/photo_perf.py BUILD_DIR [--big] [--only CASE ...] [--jobs N] [--out DIR] [--json FILE]

BUILD_DIR is a firmware/build.py --out folder. Halation runs at each radius (hl_sel, and Bloom's hl_run, the fallback),
the Border (bd_run) white and black, the grain tile (tg_fill) at each size. --big adds the camera-sized frames.
Columns: instructions, bytes read from and written to the picture (or the tile) by the CPU, bytes written by the image
processor (its copy and fill, a stand-in here: about 0.6 us a KB and 75 us a call on the camera), other uncached accesses, stack
accesses (cached on the camera: the capture task's stack is at 0x62ed....), FLUSH and LOCK calls, the most instructions under one lock. These are counts, not time: om-emu has no image processor and no cache.
om-emu also reaches the picture without the bus window. `flushes` therefore leaves out the FLUSH that the camera does
after each lock group. `locks` counts those groups.
"""
import argparse, concurrent.futures as cf, json, os, pathlib, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parents[1]
for p in ('tools/test', 'research/halation'):
    sys.path.insert(0, str(REPO / p))

HL_FRAME, BD_FRAME, TG_FRAME = 124, 88, 40        # the stack frames of our passes' calls
TILE_BUS, TILE_VIEW, TILE_BYTES = 0xb0100000, 0x70100000, 1536 * 3072
MAX_STEPS = 400000000
RADII = {'tight': 1, 'medium': 2, 'wide': 3}
SMALL, BIG = ('small5', 'clamp5', 'day5'), ('big5',)
FIELDS = ('steps', 'picRead', 'picWrite', 'engine', 'heap', 'stack', 'flushes', 'locks', 'maxLock')


def cases(sym, big=False):
    """name -> (fn, call frame, picture maker or None, the case's d0, pokes)"""
    from emu_check import CASES
    # hl_xt: the longest photo so far, for the debug log. At its top no case becomes it, so the order does not matter.
    log = [[sym['hl_xt'], 'ffffffff']]
    out = {}
    for n in SMALL + (BIG if big else ()):
        make, level = CASES[n]
        out[f'halation/{n}/bloom'] = (sym['hl_run'], HL_FRAME, make, level, log)
        for name, r in RADII.items():
            out[f'halation/{n}/{name}'] = (sym['hl_sel'], HL_FRAME, make, level | r << 8, log + [[sym['hr_busy'], '00']])
    frames = {'small': lambda: border_frame(768, 576), **({'big': lambda: border_frame(5184, 3888)} if big else {})}
    for n, make in frames.items():
        for level in (5, -5):
            out[f'border/{n}/{level:+d}'] = (sym['bd_run'], BD_FRAME, make, level, [])
    for name, size in (('fine', 1), ('medium', 2), ('coarse', 3)):
        out[f'grain/{name}'] = (sym['tg_fill'], TG_FRAME, None, TILE_BUS, [[sym['tg_own'], f'{size:02x}'], [sym['tg_bad'], '00']])
    return out


def border_frame(W, H):
    return bytes(2 * W * H), W, H, 2 * W


def measure(build, card, out, big=False, only=None, jobs=5):
    """-> {case: {field: count}}; a case that did not come back raises"""
    from emu_test import elf_symbols
    sym = elf_symbols(build / 'p.elf')
    table = {n: c for n, c in cases(sym, big).items() if not only or n in only}
    out.mkdir(parents=True, exist_ok=True)

    def prepare(item):
        name, (fn, frame, make, level, pokes) = item
        base = out / name.replace('/', '-')
        buf, W, H, pitch = make() if make else border_frame(64, 64)   # the tile is not in the frame
        base.with_suffix('.in').write_bytes(bytes(buf))
        case = {'name': name, 'in': f'{base}.in', 'out': f'{base}.out', 'W': W, 'H': H, 'pitch': pitch, 'level': level,
                'pokes': pokes, 'max': MAX_STEPS, 'fn': fn, 'frame': frame}
        if not name.startswith('halation'):
            case['engine'] = 'works'
        if not make:
            case['pic'] = [TILE_VIEW, TILE_VIEW + TILE_BYTES]
        return (W * H * 10 if make else 10000000 * level_size(pokes)), case

    def run(k, group):
        spec, res = out / f'spec{k}.json', out / f'res{k}.json'
        spec.write_text(json.dumps({'flush': sym['FLUSH'], 'lock': sym['LOCK'], 'unlock': sym['UNLOCK'], 'cost': True,
                                    'cases': group}))
        r = subprocess.run(['node', REPO / 'research/halation/emu_hl.mjs', os.environ['OM3_EMU'], build / 'main.bin', card,
                            spec, res], env={**os.environ, 'OM_EMU_MODEL': 'E147'}, capture_output=True, text=True)
        if r.returncode:
            raise RuntimeError(f'emu_hl.mjs exit {r.returncode}: {r.stderr[-2000:]}')
        return json.loads(res.read_text())

    groups = [[0, []] for _ in range(jobs)]           # a boot takes ~20 s: a few cases each, evenly loaded
    for weight, case in sorted(map(prepare, table.items()), key=lambda x: -x[0]):
        g = min(groups, key=lambda g: g[0])
        g[0] += weight
        g[1].append(case)
    groups = [g for _, g in groups if g]
    with cf.ThreadPoolExecutor(len(groups)) as pool:
        got = {o['name']: o for res in pool.map(run, range(len(groups)), groups) for o in res}
    result = {}
    for name in table:
        o = got[name]
        for ext in ('.in', '.out'):
            (out / name.replace('/', '-')).with_suffix(ext).unlink()
        if not (o['done'] and o['regsBack'] and o['guard']):
            raise RuntimeError(f'{name}: did not come back clean: {o}')
        c, e = o['cost'], o.get('engine', {'copy': [], 'fill': [], 'high': 0, 'locked': 0})
        if e['locked'] or e['high']:
            raise RuntimeError(f'{name}: the image processor was called with LOCK held or a wrong address: {e}')
        result[name] = {**{k: o[k] for k in ('steps', 'flushes', 'locks', 'maxLock')}, 'picRead': c['picRead'],
                        'picWrite': c['picWrite'], 'engine': sum(e['copy'] + e['fill']), 'heap': c['heapRead'] + c['heapWrite'],
                        'stack': c['stack']}
    return result


def level_size(pokes):
    return int(pokes[0][1], 16)                       # the tile's size 1..3: about 8, 16 and 23 M instructions


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('build', type=pathlib.Path)
    ap.add_argument('--big', action='store_true')
    ap.add_argument('--only', nargs='+')
    ap.add_argument('--jobs', type=int, default=5)
    ap.add_argument('--out', type=pathlib.Path)
    ap.add_argument('--json', type=pathlib.Path)
    a = ap.parse_args()
    if not os.environ.get('OM3_EMU') or not os.environ.get('OM3_CARD'):
        sys.exit('OM3_EMU / OM3_CARD not set: . $OM3_WORK/env.sh')
    out = (a.out or pathlib.Path(tempfile.mkdtemp(prefix='photo-perf-'))).resolve()
    res = measure(a.build.resolve(), os.environ['OM3_CARD'], out, a.big, a.only, a.jobs)
    print(f'{"case":26}' + ''.join(f'{f:>13}' for f in FIELDS))
    for n, r in res.items():
        print(f'{n:26}' + ''.join(f'{r[f]:13,}' for f in FIELDS))
    if a.json:
        a.json.write_text(json.dumps(res, indent=1) + '\n')


if __name__ == '__main__':
    main()
