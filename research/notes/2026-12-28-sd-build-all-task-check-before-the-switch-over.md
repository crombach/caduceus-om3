---
date: 2026-12-28
status: emulator
areas: [start-up, stock-reuse]
branch: feature/sd-boot-hold
issues: [223]
---

## SD card build: check every task before the switch-over (feasible on CPU 0, open on CPUs 1 to 3)

**Question:** can `CORE.BIN` look at every camera task before it writes the hooks, and wait while one is partway through
code it is about to change? Research only: no code was written, nothing ran on a camera.

**Result:** yes for CPU 0's tasks. The camera has four CPUs, and the other three can't be checked the same way.

### How the check works
- Each CPU's kernel block, 0x97f00004 + 4 x CPU, holds at +204 its table of task blocks. A task block has the state at
  +12, the saved stack pointer at +24, the entry at +76, the stack size at +84 and the stack at +88. `k_gidle` in
  `v41.s` already reads these for the GUI task.
- A task that is not running has its return addresses, and the place it was stopped, between its saved stack pointer and
  the end of its stack. If one of those words lies in a function we change, the task will go on through changed code.
- The switch-over already runs with CPU 0's interrupts off, so CPU 0's tasks can't move between the check and the write.

### Tried on om-emu memory dumps (stock 1.1, card patch list of `out-perf-24-sd`)
The 609 changes fall in 159 address ranges, from one call target to the next (approximate function bounds, and they
include data tables).

| Moment | Tasks found in changed code |
|---|---|
| Idle live view | none |
| Control panel open, waiting | none |
| Shutter half-pressed | task 164, in the shutter handler 0x60415196 (`hook_shutter`) |
| 1 ms after OK's release, the panel being drawn | GUI task 168, in the state dispatcher (`hook_gx`) |

- The two hits are the two situations linked to restarts: a half-press (2026-12-12), and OK right after power-on (#216).
  The check found both with no rule of their own.
- No task sat in changed code at idle, so the check would not wait forever in om-emu. It has 53 live tasks. A camera
  has more, so this needs a camera log.
- One dump had two words that only looked like a hit, in a data range. The check must use code ranges only.
- Cost: 12 to 13 KB of stack in use, about 3,200 words. **Estimate:** about 1 ms when run from cached memory as
  `kf_apply` is. The lock is held 0.5 to 5.4 ms today. Not measured.

### Open: CPUs 1 to 3
- Their static tables hold 33, 30 and 16 tasks (0x6003cf84, 0x6003e6d4, 0x6003f108). om-emu runs none of them.
- Turning off CPU 0's interrupts does not stop them. Their waiting tasks can be read, but not where a running one is,
  and it can move on during the check.
- Known case: the subject frame drawing (`hook_crf`, `hook_csf`) runs on CPU 3. Which other hooked functions run there is
  not known. Following calls from their tasks reaches most of the firmware, so it does not answer this.
- Their instruction caches are not emptied by the switch-over either.

### What it does not fix
Screens drawn and settings read before the switch-over. Those need a refresh each, as `k_wake` and `cv_gx` do for
Picture Mode.

### Next step if this goes on
A card-only diagnostic build, flashed loader unchanged. It logs, at the switch-over, which tasks are in changed code and
how long the check takes, and later which CPU runs each hook. It must not change when the switch-over happens.
