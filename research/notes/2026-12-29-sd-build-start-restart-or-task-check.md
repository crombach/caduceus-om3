---
date: 2026-12-29
status: emulator
areas: [start-up]
branch: experiment/sd-task-check-log
issues: [223]
stock-index: none
---

## SD card build: which hooks the start needs, and a second start as the race-free way

**Question (#223):** what goes wrong when Caduceus goes in 1.2 to 2.8 s after switch-on, and what would remove all of it?
Research only. No firmware code was written and nothing ran on a camera.

**Update (2026-12-29):** the second start is set aside, and no restart test is planned. The screen goes dark in between, it adds
about 2 s to each start, and extra wear cannot be ruled out. See
[permanent switches](2026-12-29-sd-build-permanent-switches.md) for the comparison.

**Result:** checking the tasks before the switch-over can remove one of two causes. Starting the camera a second time with
the hooks already in RAM would remove both, but three facts about the camera are open.

### Which hooks run, where and when (om-emu 9aa22f3d)
The flashed build of 5e691c4d, with a watch on every changed place that records the CPU and the task. om-emu now runs all
four CPUs natively: a control watch on the stock section loader fired on CPU 2. Five sessions and 78 suite tests reached
117 of the 226 jumps and calls into our code.

| Finding | Number |
|---|---|
| Hooks on CPU 0 | 116 of 117 |
| Hooks on another CPU | 1: `hook_crp`, CPU 3, task 12299 |
| Hooks only in the GUI task, 168 | 81 |
| Hooks in more than one task | 8 |
| Hooks that run in the start, before any button | 30, in 6 tasks (19 in the GUI task, 7 in task 165) |

- 109 hooks were not reached, so another one on CPUs 1 to 3 is possible.
- With the section loads run by the firmware (`loader: native`) the start reaches the same 31 changed places.

### Two causes
1. **A task is inside a function while it changes.** The task check sees this on CPU 0, which has all but one of the hooks
   seen here.
2. **The stock code has already run.** On the SD card build the 30 start hooks come too late. Each needs its work done
   again by hand (`k_refile`, `cv_gx`, `cr_sdr`), or is a bug nobody has found yet. A task check does not help here.

### The second start (analysis)
1. The camera starts as stock. `CORE.BIN` loads Caduceus into RAM that no section load covers, sets a mark, and
   restarts the camera.
2. In the second start the flashed loader finds the mark, clears it, and writes each section's hooks right after that
   section is copied, before its code runs. From there RAM is as in the flashed build.

What supports it:
- The firmware restarts itself with `0x6005e802`, d0 = 1: a 1 s watchdog (om-emu docs 4.7.64). Crashes end that way too.
- RAM outlived such a restart: the loader's 32 bytes at 0xa103ef00 (camera-tested, 2026-12-12). The start-up code clears
  0x628ac700..0x63410088, which is elsewhere.
- Room: 0x60f49800..0x6103f000 is loaded by no section, 982 KB. `CADUCEUS.BIN` is 630 KB.
- One place can take all hooks: the section copy `0x60045ed5`, called once for each of the ten sections. One hook is in
  the main block, which is in RAM before that.
- om-emu's `loader: native` stops at code that runs before its section is in, so the order can be tested there.

What it costs:
- About 2 s more: 1 s of watchdog and a second start of about 1 s (estimate). The screen goes dark in between.
- A new flashed loader, so one flash.
- The start normally writes its power state to flash once (om-emu docs, A-BCUT). A second start writes it twice.

**Reflashing:** the check for the mark would run at every start, also with OK held, and earlier than today's loader. It
only compares and goes on: it never waits. But a mistake in it could block an update. So it needs its own
review and approval before any flash. Further rules:
- No restart with OK held, during an update, or while a file is written.
- The mark is cleared before it is used, so a crash in the second start leads to a normal one.
- One try per power-on. If it fails, the camera stays stock.

### Open, camera only
1. Do 630 KB of RAM outlive the restart, or only the 32 bytes tested?
2. Does the camera come back on by itself every time, and how long does it take?
3. Is a restart at 1 to 3 s safe for the lens, the stabilizer and the card?

These stay open: the restart test is not planned.

### Set aside
- **Each task switches its own hooks at a safe moment.** The GUI task alone would cover 81 hooks, but it does nothing for
  cause 2.

### After the move to om-emu v2026.12.28.2
The diagnostic's card files rebuild to the same sha256. All 21 `sdcard41_test.py` tests pass. The full suite did not run.
