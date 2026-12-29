---
date: 2026-12-28
status: analysis
areas: [start-up, crop, stock-reuse]
branch: feature/sd-boot-hold
issues: [223]
---

## SD card build: the start-up hold is parked, it sits in front of the firmware update (analysis, nothing flashed)

**Parked.** A hold must run from flash before live view. That is also before the camera starts its firmware update
task. A fault there at every start would block reflashing, and no other way to recover a camera is known.
The code on `feature/sd-boot-hold` is unfinished. It has never run in om-emu or on a camera. Do not flash it.

**Rule:** start-up code must never risk the update with OK held. It must fail open, and it must not touch the boot loader.

### How start-up and the update are linked (firmware 1.1, read from the code)
- Order: USTART2, 3, 4, 5.
- USTART4 (ends 0x60219285) waits for sections 6 and 7 (0x60219174, 0x6021917d) and creates HighLevel. Its take-over
  0x60215e42 waits until live view has started or the fast start is declined. Then it polls 0xa32de552 at 0x6021920b
  and 0xa32de55b at 0x60219220, calls SetPermit(5) and starts USTART5.
- USTART5 (0x60219288, task record 0x60039530) starts FIRMUP_SRV at 0x602199cb (entry 0x6106bff1, task record
  0x60039274). No return or `jmp` was found between USTART5's entry and that call.
- FIRMUP_SRV looks in `DCOLYMP` for `E147????.BIN` (names at 0x612ea12c).
- So an update needs start-up to get past USTART4. Any earlier hang or crash at every start blocks it.
- Unknown: whether a start with OK held calls live view (0x60215b60) or declines the fast start (check 0x60216578).

### Designs tried
1. **Withhold the stock signals** (SetPermit(1), (2), (4) and the byte 0xa32de552) until the card code is in. Dropped:
   - It fails closed. If our release never runs, the camera never starts.
   - It changes an instruction in the boot loader (0x600458d0).
   - CPU 2 would store 0 there and could overwrite an earlier release of ours.
2. **Fail-open waits** at 0x60215b60 and 0x6021920b (the code on the branch). They end on OK held, 3 s after power-on
   or 300 passes of 10 ms. No boot loader byte changes. Remaining risk:
   - Every update start passes 0x6021920b, and no hook there has ever run on a camera.
   - The live view hook alone has a lower risk, but not zero. It is a step up from today's loader, whose hook runs
     only after live view has started.

### Evidence on recovery
- An update with OK held worked through earlier boot loops
  ([crop step 1](2026-12-17-crop-built-in-step-1-saved-as-themselves.md), camera-tested).
- Builds sdw1 to sdw3 hooked 0x60215b60, and each was followed by another flash. Updating worked with a hook there.
  This is inferred from the order of the builds, not from a test of its own.

### What om-emu cannot show
v2026.12.28.2, from its docs and code: it cannot run an OM-3 start with OK held as far as FIRMUP_SRV. Its start-up
probes (`ustart.mjs`, `boot.mjs`) are for another model. So no emulator run can prove that an update still starts.

### What would reopen this
- An om-emu that runs an OM-3 start with OK held through to the update, or
- a proven second way to recover a camera.

Until then, work on #223 stays in the card's own code (`CORE.BIN`, `CADUCEUS.BIN`) with today's flashed loader. Taking
the card files out undoes it, apart from settings it saved in the camera. It cannot hold the start: the loader's hook
runs after live view.
