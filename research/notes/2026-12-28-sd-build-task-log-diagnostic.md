---
date: 2026-12-28
status: emulator
areas: [debug-log]
branch: experiment/sd-task-check-log
issues: [223]
stock-index: none
---

## SD card build: a diagnostic that logs which tasks stand in the way at the switch-over

**Question (#223):** before `CORE.BIN` writes the hooks, is any camera task partway through code it changes, how long does
looking take, and which CPU runs each hook? The research behind it is on `feature/sd-boot-hold` (the all-task check).
This build only looks: it decides nothing, and the switch-over goes on as in the normal build.

**Not for use or release.** The flashed loader is byte for byte the normal build's (`E1479999.BIN` 4a92c2f4...), so the
diagnostic is card files only and taking the card out gives a stock start.

### What it does

- `firmware/sdcard/taskscan.inc` (in `v41.s` with `TASKLOG`): right before each try at the switch-over, in a short lock of
  its own, every task that is neither running nor dormant: each word from its saved stack pointer to its stack's end,
  against the 150 stock functions with changed code. 53 more changed ranges are data and are left out.
- A waiting task's word counts only right after a call instruction. An interrupted task's words all count. Without this
  rule task 165 was a false hit at every idle start: it keeps 0x611998ec, a function's first address, on its stack.
- `firmware/sdcard/tasklog.py`: the 226 jumps and calls from stock code into ours go through 22-byte stubs in the free end
  of `.ext15`. Each notes its CPU in an uncached table, changes no register or flag, and jumps on. So the hooks do take a
  detour in this build. Hooks reached through a changed table or a changed immediate are not covered.
- `OM3MOD/SDTASKS.TXT`, only with `DEBUG.TXT`: the scans, the hits, then the hooks that ran with their CPUs (bit n = CPU n),
  2 s and 30 s after the switch-over, then every minute for 5 minutes when there is a new one. Not while the shutter
  button is held.

### Results (om-emu only)

| Case | Result |
|---|---|
| Idle start | 52 tasks, 2999 words, no hit, 193 us |
| A page being drawn | 3278 words, 3 tries, no hit, 208 us |
| A return address planted in the GUI task's stack | hit, CPU 0 task 168 |
| An entry address planted: task waiting / interrupted | no hit / hit |
| CPU 1's block pointed at CPU 0's tasks | the same hit for CPU 0 and CPU 1 |

- The GUI task was inside a page's drawing at the switch-over in the second case, but no longer inside a changed function.
  A dump 1 ms after OK's release does show it in one (0x610f60a2, in `hook_gx`'s function). That window is about 1 ms wide.
- The scan saw only CPU 0's tasks in om-emu. A later trace of the flashed build
  ([2026-12-29](2026-12-29-sd-build-start-restart-or-task-check.md)) found 116 of 117 hooks on CPU 0 and one on CPU 3.
  Whether the other CPUs' tasks can be read from CPU 0, and the real time, are open until a camera test. For those CPUs a
  scan is only a hint: they keep running during it.

### Tests

`tools/test/sdcard41_test.py` on the diagnostic: all 21 pass, 3 of them new (`tasklog-*`). `CORE.BIN`'s code without
`TASKLOG` assembles to the same bytes as before. The full suite did not run.

`hooks-wait-for-a-page-being-drawn` failed on unchanged `main` (5e691c4d) too: OK came 190 ms after the half-press, which
no longer meets the drawing. 80 to 120 ms does: now 100.

### Build

    python3 firmware/sdcard/tasklog.py --stock-main $OM3_MAIN --release BUILD --toolchain $OM3_TOOLCHAIN --out TL
    python3 firmware/sdcard/build_sd.py --stock $OM3_STOCK --toolchain $OM3_TOOLCHAIN --out SD \
        --body firmware/sdcard/v41.s --v041 TL/main.bin --tasklog TL

### Next: the camera test (paused 2026-12-28)

Waits until the films-native camera tests are done, to save flashes: that loader (`74bc8814...`) refuses these card files,
and that build has none of `main`'s other hooks. Then:

1. Rebuild with the commands above on a build of 5e691c4d. Expected: `CORE.BIN` 91cb6d32..., `CADUCEUS.BIN` 69a3669b....
2. Back up the card's `OM3MOD` and `DCOLYMP`. Flash the v0.42.1 loader (4a92c2f4...), and copy the card files with the build's
   `GUIDES.BIN` and `CODE.BIN`, and `DEBUG.TXT`.
3. About eight starts, the camera on for a minute or more each: some left alone, some with OK or MENU right after power-on,
   one straight into video, some with half-presses and photos.
4. Read `SDTASKS.TXT` and `SDLOAD.TXT`: hits, scan time, tasks seen on CPUs 1 to 3, CPUs per hook.
