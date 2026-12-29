---
date: 2026-12-29
status: emulator
areas: [start-up]
branch: experiment/sd-task-check-log
issues: [223]
stock-index: none
---

## SD card build: permanent switches at the hook places, and what a late start leaves behind

**Question (#223):** flash a small switch at each hook place, all set to stock, and turn them on together once the card has
loaded. Does that remove the start-up races? Research only: no switch was built, nothing ran on a camera.

**Result:** not worth building. The switches solve only part of the problem and bring the start-up risk of the firmware
build. The late start itself leaves less behind than feared: two small faults are not repaired yet.

### What the switches would need (static, build of 5e691c4d)
| Fact | Number |
|---|---|
| Hook places | 226, to 123 targets |
| Replaced calls, where only the call's target changes | 126, one with another frame (`cn_open`) |
| Stock code to move into the stubs | 1,584 bytes |
| Places that need flags set before them | 0 |
| Stub code | about 7 KB (estimate) |
| Other changed places | 439, 2,720 bytes. 202 hold a pointer to our code or data |
| Hook places added / removed, v0.41.1 to v0.42 | 39 / 4. None in v0.41 to v0.41.1 and v0.42 to v0.42.1 |

- 53 places are in sections 1 to 5. Their stubs must be in those sections' own tails, which are small.
- The 439 other places are not code a switch can cover. They would still be written while the camera runs.
- A task can be between two hooks that belong together when the switch flips. So the task check is still needed.
- The stubs run at every start, some perhaps before the firmware update task. A mistake there can stop the camera from
  starting, as in the firmware build. Today's loader has one hook.
- A release that adds hooks needs a new flash.

### What a late start leaves behind (om-emu 9aa22f3d)
Three measurements with default settings:
1. RAM after the start and after opening the menu twice: flashed build, SD card build and stock, two or three runs each.
2. Every read of the 439 other changed places, from switch-on. 68 are read during the start.
3. The code behind the start hooks that are not plain drawing.

| Left behind | State |
|---|---|
| The setting index, built once at the start | Repaired by `k_refile`. The only copy of changed data the start keeps, in this run |
| Image Aspect in the autofocus module and live view | Repaired by the crop start-up kit and `cr_sdr` |
| Picture Mode opened before the switch-over | Repaired by `cv_gx` / `k_wake` |
| Level line timer (`hook_lvt`) | **Not repaired** (analysis). The line follows at the camera's 200 ms, not 50 ms, until live view starts again |
| Overlay level (`hook_evl`, `hook_evm`) | **Not repaired** (analysis). After a start at the viewfinder the Border band can be see-through until the level is set again |
| Our own blocks (`OM3C`, `OM3L`, `OM3R`, `OM3S`) | Filled a little later, the same after the menu |

The other start hooks draw, answer a button or read a value, and do it again the next time.

**Limits:** om-emu does not run live view or autofocus. Saved crops, custom modes and other settings were not measured.

### The options compared
| Option | Changes under a running task | Work the start already did | Reflash risk |
|---|---|---|---|
| Today's SD card build | open | repaired by hand, two faults left | one flashed hook, no wait |
| Plus the task check | closed for the tasks it sees on CPU 0 | the same | no change: card files only |
| Switches plus the task check | closed for code, not for the other 439 places | the same | near the firmware build's |
| Second start | none | none | an early check at every start. Set aside |
| Firmware build | none | none | known, and the way back is camera-tested |

### Next
1. The task log on the camera, as planned. It shows whether the check can find a free moment on a real start.
2. If it can: the task check, plus repairs for the level line timer and the overlay level. All in card files.
3. Until then the firmware build is the one without these races.
