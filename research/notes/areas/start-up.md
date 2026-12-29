---
area: start-up
through: 2026-12-28
---

# Start-up: the SD card build and the firmware update

Covers only how the SD card build's start and the firmware update depend on each other. The area's older entries are not summarized here: `python3 research/tools/notes.py list start-up`.

## Now
- The firmware update with OK held is the only known way to recover a camera. The task that runs it, FIRMUP_SRV, is started late in the normal start-up, by USTART5 (analysis, [hold parked](../2026-12-28-sd-build-start-up-hold-parked.md)).
- The SD card build does not hold the camera's start. Its flashed loader is hooked at FastEndCb, after live view has started (analysis, [hold parked](../2026-12-28-sd-build-start-up-hold-parked.md)).
- The camera has its own list of dropped button events. Card code could use it to block buttons during the load, but only from when `CORE.BIN` runs (analysis, [input block](../2026-12-28-sd-build-input-block-from-the-card.md)).

## Code and addresses

| Address | What |
|---|---|
| 0x60215b60 | The start-up task's live view call. |
| 0x60215e42 | USTART4's take-over: waits until live view has started or the fast start is declined. |
| 0x6021920b | USTART4 polls 0xa32de552 before SetPermit(5). Every start passes it. |
| 0x60219288 | USTART5. Starts FIRMUP_SRV at 0x602199cb. |
| 0x6106bff1 | FIRMUP_SRV: looks in `DCOLYMP` for `E147????.BIN`. |

## Rules and dead ends
- Start-up code must never risk the update with OK held. It fails open and leaves the boot loader alone.
- Holding the start until the card code is in (#223) is parked: the hold sits in front of the update ([hold parked](../2026-12-28-sd-build-start-up-hold-parked.md)).

## Open
- Can the SD card build check every task before it writes the hooks? Works on CPU 0 in om-emu dumps. CPUs 1 to 3 are open ([all-task check](../2026-12-28-sd-build-all-task-check-before-the-switch-over.md)).
- Does a start with OK held call live view, or decline the fast start?
