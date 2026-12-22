---
date: 2026-12-22
status: emulator
areas: [performance, grain, halation]
branch: experiment/photo-perf-probe
issues: [217]
---

## A probe build that times the camera's copy engine against the CPU (camera test pending)
- **Question:** is the image processor's copy (0x604b0d0b) or fill (0x604b0d41) faster than our CPU writes, at which
  size, and are the bytes there when the call returns? Never for a release.
- **Code:** `firmware/src/engprobe.s` (`.ext15`). `pb_tile` runs after `tg_fill`, in the texture builder's task.
  `pb_pic` runs after Halation, inside `xb_gs`. No new hook.
- **Proof that a call waits:** before each engine call the probe inverts the first, middle, and last word it will write.
  It checks them right after the call. A wrong word or a nonzero result counts as bad.
- **The photo keeps its pixels:** the tile's lower half equals its upper half, so the last copy puts it back. The photo's
  three rows go to Halation's work area first, and nothing is written to the photo unless they match. The CPU writes the
  rows back at the end. If the tile is not whole, the photo gets no grain (`tg_bad`).
- **Log:** the debug log gets `Engine probe:` and a line for each slot: last time (us), longest (us), calls, bad.

| Slot | Where | What | Bytes |
|---|---|---|---|
| 0 | tile | engine copy | 10,368 |
| 1 | tile | engine copy | 31,104 |
| 2 | tile | engine fill | 31,104 |
| 3 | tile | engine fill, a Border band | 1,036,800 |
| 4 | tile | CPU write | 10,368 |
| 5 | tile | CPU write | 31,104 |
| 6 | tile | CPU write | 2,359,296 |
| 7 | tile | engine copy | 2,359,296 |
| 8 | photo | engine copy, photo to work area | 10,368 |
| 9 | photo | engine copy, photo to work area | 31,104 |
| 10 | photo | engine copy, work area to photo | 10,368 |
| 11 | photo | engine fill | 31,104 |
| 12 | photo | engine copy, work area to photo | 31,104 |
| 13 | photo | CPU write, work area to photo | 31,104 |
| 14 | photo | CPU read | 31,104 |

- **Emulator:** `research/perf/engprobe_check.py` stands in for the engine three ways: it works, it returns an error, it
  returns 0 and copies nothing. The photo comes out unchanged each time, and the bad calls are counted.
- **A trap found:** `call NAME` with NAME a `.set` constant in the source assembles to a wrong address. The first build
  jumped into nothing in om-emu. Stock addresses belong in `editor.ld`.
- **Card files (sha256):** `CADUCEUS.BIN` 7740f16e, `CORE.BIN` 2b3b5448, `SDFULL.BIN` 5b3c0a03, `GUIDES.BIN` c9869e9e,
  `CODE.BIN` e1add877.
- **Camera test:** `DEBUG.TXT` on the card, a COLOR with Film Grain and Halation on. Three single photos, then a held
  burst of about ten, then a half-press so the log is written.
