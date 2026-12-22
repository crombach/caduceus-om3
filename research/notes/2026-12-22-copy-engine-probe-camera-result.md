---
date: 2026-12-22
status: camera-tested
areas: [performance, grain, halation]
branch: experiment/photo-perf-probe
issues: [217]
---

## Copy engine probe on the camera
- **Run:** a probe build from the branch `experiment/photo-perf-probe` (its code and checker are only there). It changes
  the first, middle, and last word before each engine call and checks them after it. 13 photos in COLOR 1, single and
  burst. 13 calls a slot, none bad, no engine error. The photos looked normal.

| What | Bytes | Engine, last / longest (us) | CPU, last / longest (us) |
|---|---|---|---|
| Tile, copy against a CPU pattern write | 10,368 | 101 / 1,629 | 138 / 1,493 |
| Tile, the same | 31,104 | 83 / 310 | 243 / 259 |
| Tile, the same | 2,359,296 | 1,460 / 1,869 | 22,560 / 22,560 |
| Tile, fill | 31,104 | 77 / 99 | |
| Tile, fill of a Border band | 1,036,800 | 697 / 1,159 | |
| Photo to work area | 10,368 | 167 / 1,509 | |
| Photo to work area, CPU read only | 31,104 | 79 / 120 | 184 / 1,736 |
| Work area to photo | 10,368 | 73 / 132 | |
| Work area to photo | 31,104 | 78 / 118 | 1,108 / 2,503 |
| Photo, fill | 31,104 | 80 / 91 | |

- **The engine waits and works inside `xb_gs`:** the checked words were there after each call. A call costs about 75 us
  plus about 0.6 us a KB.
- **Correction:** a plain CPU write costs about 10 ns a byte on the tile, not 45. Halving the tile's writes can save
  about 21 ms of its 271 ms. The rest is most likely our instructions (analysis).
- **Halation:** the last photo took 145 ms in pass A and 27 ms in the map. It had nothing to draw (pass C 0).
- **The slow photo:** the longest was 4,165 ms in our passes, yet Halation's longest was 454 ms, 302 ms of it pauses. The
  probe's longest times add only a few ms, and Shading ran on no photo. That leaves about 3.7 s.
- **Likely cause (analysis, see [the burst grain fix](2026-12-22-burst-photo-got-grain-twice.md)):** `xb_gs` runs the old CPU grain, about 3 s, when `xb_tx` is 0. `xb_su` clears
  `xb_tx` for the next COLOR photo, which in a burst can come before this photo's `xb_gs`. That photo would get grain twice.
