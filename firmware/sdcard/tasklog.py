#!/usr/bin/env python3
"""Diagnostic only, never for a release: a release build whose hooks note the CPU that runs them, and the table of
functions the switch-over changes, for v41.s built with TASKLOG (build_sd.py --tasklog).

usage: tasklog.py --stock-main STOCK_MAIN --release RELEASE_BUILD_DIR --toolchain BINUTILS_BUILD_DIR --out NEW_DIR

NEW_DIR gets main.bin, build.json, p.elf and VERSION (a release folder for build_sd.py --v041), tasklog.inc (for v41.s)
and tasklog.json (the sites and ranges, to read SDTASKS.TXT with).

Each jump or call from the firmware's own code into ours goes through a stub in the free end of .ext15: it saves the
registers it uses, sets one byte for this CPU in an uncached table, puts the registers back (no flag changes) and jumps
on. Sites changed in another way (a table, an immediate) are not covered.
"""
import argparse, bisect, hashlib, json, shutil, struct, subprocess, sys
from pathlib import Path
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import sdcard as sdc

BASE = sdc.BASE
FREE = (0x60f9c000, 0x60fbd000)     # .ext15: its unused end takes the table and the stubs
UNC = 0x40000000
JUMPS = ((b'\xdc', 5, 1), (b'\xdd', 7, 1), (b'\xfc\xff', 6, 2))    # jmp, call, calls: opcode, length, displacement at
STUB = """ movm [other],(sp)
 mov (0x8050),d0
 mov {slot:#x},a0
 mov 1,d1
 movbu d1,(d0,a0)
 movm (sp),[other]
 jmp {target}
"""
FN_MAX = 20000                       # a longer "function" is code and data the call targets do not separate
FN_MAX_PLAIN = 4096                  # the same for one with no jump of ours in it (most often a data table)


def u32(b, a):
    return struct.unpack_from('<I', b, a - BASE)[0]


def our_space(stock, rel):
    return [(u32(stock, w), u32(rel, w)) for w in sdc.END_WORDS] + sdc.TAILS


def sites(stock, rel, runs, ours):
    """{address: (opcode, length, displacement offset, target)}: the new jumps and calls into our own code"""
    out = {}
    for lo, hi in runs:
        for i in range(lo - 6, hi + 1):
            for op, n, at in JUMPS:
                if rel[i:i + len(op)] != op or rel[i:i + n] == stock[i:i + n]:
                    continue
                t = (BASE + i + struct.unpack_from('<i', rel, i + at)[0]) & 0xffffffff
                if any(a <= t < b for a, b in ours):
                    out[i + BASE] = (op, n, at, t)
    return out


def call_targets(stock):
    """the addresses the stock code calls (call d16 / d32): where its functions begin"""
    end, out = BASE + len(stock), set()
    for op, n, fmt, regs in ((b'\xdd', 7, '<i', 5), (b'\xcd', 5, '<h', 3)):
        i = stock.find(op)
        while 0 <= i <= len(stock) - n:
            t = BASE + i + struct.unpack_from(fmt, stock, i + 1)[0]
            if BASE <= t < end and stock[i + regs] & 7 == 0:
                out.add(t)
            i = stock.find(op, i + 1)
    return sorted(out)


def functions(starts, runs, jumps):
    """[(start, end)]: the stock functions that hold a changed byte"""
    out = {}
    for lo, _ in runs:
        k = bisect.bisect_right(starts, lo + BASE)
        if 0 < k < len(starts):
            f = (starts[k - 1], starts[k])
            out[f] = out.get(f, False) or any(f[0] <= j < f[1] for j in jumps)
    return sorted(f for f, jump in out.items() if f[1] - f[0] <= (FN_MAX if jump else FN_MAX_PLAIN)), len(out)


def assemble(tc, out, at, slots, targets):
    """one stub per (slot, target), from `at` on. The targets are linker symbols: as a number, `jmp` takes an offset"""
    src, obj, elf, blob = (out / f'stubs.{x}' for x in ('s', 'o', 'elf', 'bin'))
    src.write_text(' .am33_2\n .text\n .global _start\n_start:\n' + ''.join(
        STUB.format(slot=s, target=f'target{k}') for k, s in enumerate(slots)))
    syms = [f'--defsym=target{k}={t:#x}' for k, t in enumerate(targets)]
    for cmd in ((tc / 'gas/as-new', '-o', obj, src), (tc / 'ld/ld-new', *syms, '-Ttext', hex(at), '-o', elf, obj),
                (tc / 'binutils/objcopy', '-O', 'binary', '-j', '.text', elf, blob)):
        subprocess.run([str(x) for x in cmd], check=True)
    data = blob.read_bytes()
    for f in (src, obj, elf, blob):
        f.unlink()
    return data


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for x in ('--stock-main', '--release', '--toolchain', '--out'):
        ap.add_argument(x, required=True, type=Path)
    a = ap.parse_args()
    a.out.mkdir(parents=True, exist_ok=False)
    stock, rel = a.stock_main.read_bytes(), bytearray((a.release / 'main.bin').read_bytes())
    info = json.loads((a.release / 'build.json').read_text())
    assert hashlib.sha256(rel).hexdigest() == info['main_sha256'], "main.bin is not its build.json's"
    ours = our_space(stock, rel)
    skip = {i for w in sdc.END_WORDS for i in range(w - BASE, w - BASE + 4)}
    runs = [r for r in sdc.runs_of([i for i in sdc.diffs(stock, rel) if i not in skip], 4)
            if not any(lo <= r[0] + BASE < hi for lo, hi in ours)]
    found = sorted(sites(stock, rel, runs, ours).items())
    nm = subprocess.run([str(a.toolchain / 'binutils/nm-new'), str(a.release / 'p.elf')], capture_output=True, text=True,
                        check=True).stdout
    known = {int(l.split()[0], 16) for l in nm.splitlines() if len(l.split()) == 3}
    stray = [hex(x) for x, s in found if s[3] not in known]
    assert not stray, ('a jump to no symbol of ours: not a jump?', stray)

    end = FREE[1] - BASE
    while rel[end - 1] == 0xff:
        end -= 1
    table = (end + BASE + 15) & ~15
    stubs = (table + 8 * len(found) + 15) & ~15
    slots, targets = [table + UNC + 8 * k for k in range(len(found))], [s[3] for _, s in found]
    size = len(assemble(a.toolchain, a.out, stubs, slots[:1], targets[:1]))
    code = assemble(a.toolchain, a.out, stubs, slots, targets)
    assert len(code) == size * len(found) and stubs + len(code) <= FREE[1], (len(code), size, len(found))
    assert set(rel[table - BASE:FREE[1] - BASE]) == {0xff}
    for k, t in enumerate(targets):  # each stub ends in `jmp` to its site's old target
        at = size * (k + 1) - 5
        assert code[at] == 0xdc and stubs + at + struct.unpack_from('<i', code, at + 1)[0] == t, (k, hex(t))
    blank = b''.join(struct.pack('<II', 0, x) for x, _ in found)
    rel[table - BASE:table - BASE + len(blank)] = blank
    rel[stubs - BASE:stubs - BASE + len(code)] = code
    for k, (x, (_, _, at, _)) in enumerate(found):
        struct.pack_into('<i', rel, x - BASE + at, stubs + size * k - x)

    fns, seen = functions(call_targets(stock), runs, [x for x, _ in found])
    (a.out / 'tasklog.inc').write_text(
        f' .set TL_NH, {len(found)}\n .set TL_SLOTS, {table + UNC:#x}\n .set TL_N, {len(fns)}\n .set TL_LO, {fns[0][0]:#x}\n'
        f' .set TL_HI, {fns[-1][1]:#x}\n .macro TL_RANGES\n' + ''.join(f' .long {lo:#x}, {hi:#x}\n' for lo, hi in fns)
        + ' .endm\n')
    hooks = {int(h['addr'], 16): n for n, h in
             json.loads((HERE.parents[1] / 'tools/test/hooks.json').read_text())['hooks'].items()}
    (a.out / 'tasklog.json').write_text(json.dumps(dict(
        sites=[dict(addr=f'{x:#x}', target=f'{s[3]:#x}', hook=hooks.get(x)) for x, s in found],
        not_covered=[f'{lo + BASE:#x}' for lo, hi in runs if not any(lo - 6 <= x - BASE <= hi for x, _ in found)],
        ranges=[[f'{lo:#x}', f'{hi:#x}'] for lo, hi in fns]), indent=1) + '\n')
    (a.out / 'main.bin').write_bytes(rel)
    info['main_sha256'] = hashlib.sha256(rel).hexdigest()
    (a.out / 'build.json').write_text(json.dumps(info, indent=1) + '\n')
    (a.out / 'VERSION').write_text('tasklog\n')
    shutil.copy(a.release / 'p.elf', a.out)
    for n in ('GUIDES.BIN', 'LABELS.BIN', 'TONES.BIN'):
        shutil.copy(a.release / n, a.out)
    print(f'{len(found)} jumps and calls through stubs of {size} bytes at {stubs:#x}, table at {table:#x}; '
          f'{len(runs)} changed places in {seen} functions, {len(fns)} of them in the scan table')


if __name__ == '__main__':
    main()
