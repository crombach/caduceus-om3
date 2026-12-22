---
date: 2026-12-22
status: camera-tested
areas: [performance, halation, grain, borders]
branch: feature/photo-perf
issues: [217]
---

## Photo passes on the camera
- **Build:** 7fa4b8e as SD card files. `CADUCEUS.BIN` fe8c3a24, `GUIDES.BIN` bbdd21d9, `CODE.BIN` ba33e819.
- **Runs (debug log):** 16 photos with Film Grain Medium and Halation, 7 with Halation alone, and two bursts of ten with
  both. The log covers 3 photos of the first burst and all 10 of the second. It was read for times and counts. How the
  photos look is not noted here.

| What | Before | Now | Target of #217 |
|---|---|---|---|
| Longest photo in our passes | 4,165 ms | 842 ms, 301 ms of it pauses | under 1 s, met |
| Film Grain tile, Medium | 271 ms | 173 to 196 ms | under 150 ms, missed |
| Halation that draws no glow | 172 ms | 150 ms | under 350 ms, met |
| Halation at Wide with glow, no pauses | not measured | 534 to 677 ms | under 350 ms, missed |

- **Burst grain fix:** the CPU grain ran on 0 photos in every run, the first photo of each burst included.
- **Engine copy:** 30 tiles made on it in three runs, none failed. The log does not say whether the CPU fallback ran.
- **Writes cost more than the probe said:** the tile lost 98 ms for 2.36 MB fewer CPU writes, about 41 ns a byte. The
  probe's plain run of writes took 10 ns a byte. Why they differ is not known.
- **Halation at Wide, a burst's last photo:** pass A 117 ms, the map 68 ms, pass C 492 ms.
- **Border not confirmed:** the log does not say whether a Border was set, so its fill has no camera result here.
- **Open:** pass C may gain from moving whole rows through the image processor. At 41 ns a byte the estimate in
  [less CPU work](2026-12-22-photo-passes-with-less-cpu-work.md) no longer rules it out.
