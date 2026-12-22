---
date: 2026-12-22
status: emulator
areas: [performance, halation, grain, borders]
branch: feature/photo-perf
issues: [217]
---

## Photo passes with less CPU work
- **Grain tile:** the CPU makes rows 0..767. `tg_dup` copies them to rows 768..1535 with the image processor's copy
  (0x604b0d0b). An error there makes the CPU copy them, 8 rows a lock.
- **Border:** `bd_run` fills the top and the bottom with the image processor's fill (0x604b0d41) when the photo is as wide
  as its rows in memory. The sides, narrower crops, and an engine error stay with the CPU.
- **Halation Radius:** `hr_row` now shares Bloom's row code (`HLROW`). The row's values and the color table sit in the end
  of `HR_E6B`, which pass C does not use. Pass A does one FLUSH at its end, as Bloom does.
- **New refusal:** `hr_run` leaves a photo alone when its rows are not 4-byte aligned, as Bloom's `hl_run` did already.
  The camera's buffers are aligned.
- **Counts (om-emu), before and after:**

| Case | Instructions | Bytes the CPU writes | Stack accesses |
|---|---|---|---|
| Halation Medium, `clamp5` | 4,149,313 to 4,132,275 | 215,950, same | 609,317 to 65,756 |
| Halation Wide, `clamp5` | 9,045,814 to 9,060,613 | 566,626, same | 1,252,607 to 72,663 |
| Border +5, 768 x 576 | 232,251 to 98,394 | 218,336 to 86,240 | not counted before |
| Grain tile Fine | 8,558,224 to 7,795,340 | 4,718,592 to 2,359,296 | 526,767 to 518,466 |
| Grain tile Medium | 16,423,790 to 15,336,662 | 4,853,760 to 2,426,880 | 1,170,317 to 1,127,392 |
| Grain tile Coarse | 22,814,817 to 21,562,879 | 4,912,128 to 2,456,064 | 1,479,336 to 1,425,627 |

- **Camera times:** [camera result](2026-12-22-photo-passes-camera-result.md).
- **Expected on the camera (analysis, before the test):** the stack is cached there, so Halation gains little from fewer stack accesses.
  The tile gains 21 ms at the probe's write speed. It gains more if two rows written 2.3 MB apart cost more than one run.
- **Engine not used for Halation's rows (analysis, at the probe's 10 ns a byte):** copying rows in and out costs about 50 us a row. A typical glowing row
  of the 20 MP test photo at Wide has 2 KB to change, about the same time by CPU.
- **Exact:** Radius 57 of 57, Bloom 19 of 19, two photos at once, the grain tile in five cases, and the Border 28 of 28.
  The tile and the Border each have cases where the engine returns an error.
- **Emulator stand-in:** om-emu has no image processor. `emu_hl.mjs` does the copy or fill itself and fails a call made with
  LOCK held. The camera decides whether the real engine does the same.
