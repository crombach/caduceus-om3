---
date: 2026-12-22
status: emulator
areas: [performance, halation, grain, stock-reuse]
branch: feature/photo-perf
issues: [217]
---

## A cost table for the passes on a photo, and the camera's copy engine as a plain call (emulator and analysis only)
- **Tool:** `research/perf/photo_perf.py BUILD` calls Halation, the Border and the grain tile directly in om-emu. It
  counts instructions, bytes read from and written to the picture, FLUSH and LOCK calls, and the longest lock.
  `emu_hl.mjs` counts the bytes with watchpoints (`spec.cost`). The call's own stack is left out.
- **Repeatable:** two runs with the cases in different groups give the same table. `hl_xt` (the longest photo so far) is
  set to its top first. Without that, the order of the cases changed three counts by 11 instructions.
- **Counts of main at 9931835**, on small frames:

| Case | Instructions | Picture bytes read | Picture bytes written | FLUSH | Lock groups | Longest lock |
|---|---|---|---|---|---|---|
| Halation Medium, `clamp5` | 4,149,311 | 265,214 | 215,950 | 2 | 60 | 97,742 |
| Halation Wide, `clamp5` | 9,045,823 | 615,890 | 566,626 | 2 | 113 | 101,255 |
| Bloom, `clamp5` | 4,971,462 | 440,808 | 342,288 | 3 | 82 | 83,565 |
| Border +5, 768 x 576 | 232,251 | 0 | 218,336 | 0 | 3 | 97,069 |
| Grain tile Fine | 8,558,224 | 1,966,080 | 4,718,592 | 210 | 210 | 37,596 |
| Grain tile Medium | 16,423,790 | 2,310,144 | 4,853,760 | 278 | 278 | 61,172 |
| Grain tile Coarse | 22,814,817 | 2,482,176 | 4,912,128 | 312 | 312 | 72,119 |

- **What it cannot show:** om-emu has no image processor, no cache, and reaches the picture without the bus window. The
  FLUSH after each lock group on the camera is therefore missing from the FLUSH column. These are counts, not time.
- **Test:** `photo-cost-within-budget` holds the counts to about 3 % over this table.
- **The copy engine (analysis):** the texture builder calls the copy 0x604b0d0b right after our `tg_fill`, in the same
  task. Copy and fill (0x604b0d41) build a request and call the submitter 0x604b5b44. It waits in 0x604b5937 with the
  timeout argument 1000. Its slot allocator 0x604b0005 sleeps (0x60031581) when no slot is free. Never call it with
  LOCK held. Whether it really waits for the last byte, how long a call takes, and whether it is safe inside `xb_gs`
  need the camera.
- **Checker corrected:** `emu_hr_check.py` expected Bloom at radius 0. `hl_sel` gives Medium there, so 14 cases showed
  as DIFF on main too. Radii 1 to 3 (48 cases) are exact, `--arg` included, and Radius 0 now is on the four frames run.
