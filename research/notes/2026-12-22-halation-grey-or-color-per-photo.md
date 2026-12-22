---
date: 2026-12-22
status: emulator
areas: [halation, performance]
branch: feature/photo-perf
issues: [217]
---

## Halation: two photos at once could swap the grey and the color glow (fixed, emulator only)
- **Bug:** `hl_sel` wrote the glow's color table (`hl_cp`: `hl_cb`, or `hl_c0` for black and white) before the photo
  owned anything. Both passes read it late: Radius in pass C, Bloom after its map. A second photo in between changed it.
  A black and white photo could get an orange glow, and a color photo a grey one. Never reported from a camera.
- **Fix:** the black and white bit (0x400) stays in the photo's strength word. `hr_run` sets `hl_cp` only after it has
  the work area (`hr_busy`). Bloom keeps the table's address in its own buffer and never reads `hl_cp`.
- **Test:** `halation-grey-stays-with-its-photo` (`research/halation/emu_two_check.py`) runs a second photo's pass at the
  end of the first one's map. On main at 9931835 the first photo is wrong in all four cases. With the fix all eight
  photos equal their models.
- **Unchanged:** Radius 48 of 48 exact, its Bloom fallback 8 of 8, `halation-matches-the-model`, the cost budget.
- **Changed test:** `channel-swap-bw-halation-grey` no longer reads `hl_cp` after `hl_sel`. The new test covers the glow.
- **The other shared values (analysis):** `hr_busy` guards the rest of Radius's globals. A second photo during that time
  gets Bloom, so its glow has another shape than Medium's.
- **Open:** the grain state in the code block (`xb_tx`, `xb_S`, `xb_rq`, `xb_tl`, `xb_tz`) and `tg_own` / `tg_bad` are
  global too. `xb_su` already ignores jobs that are not COLOR. Two COLOR photos at once are not checked yet.
