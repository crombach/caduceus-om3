---
date: 2026-12-24
status: emulator
areas: [borders, shading, halation, crop, stock-reuse, bugs]
branch: feature/border-aspect-214
issues: [214]
---

## The Border, Shading and Halation take the photo's own aspect, not Image Aspect (emulator only, camera test pending)

- **Symptom** (camera, cb10): a RAW shot at XPan and developed to 21:9 in RAW Data Edit had its Border at XPan's edges.
- **Cause:** `cr_bdc` sizes the area for the Border and Shading from Image Aspect now (0x629209c2). `hr_run` read the same
  byte to leave out the glow under the Border. Stock ratios are wrong too.
- **Where the photo's own aspect is** (analysis): a u8 in its capture record at +37774 (0x938e).
  - A shot: written at 0x603e7c1f from key 12417.
  - The edits: written at 0x618e4953, then again at 0x618e5827 from key 57185 (function 0x618e580d).
  - The camera computes the photo's sizes from it (from 0x618e24d1) and fills the maker note's AspectRatio
    (+7622 / +7623) in the same record. cb10 read "7 7" there for the RAW developed to 21:9.
- **The way from the job to the record** (analysis): the job S that `xb_gs` gets keeps the still parameters at S+4
  (copied at 0x604b391a). S+4 is a callback, S+8 its context, and the context's +20 the capture record. Two callbacks have
  such a context: 0x60554a65 (set at 0x60553aa9) and 0x605522ea (set at 0x6054f6e1). 0x60554a65 reads context +20 itself.
- **Fix:** `xb_gs` stores its job in `cr_job`. `cr_asp` follows the chain and returns the aspect. For another callback or
  a missing record it returns Image Aspect, as before. `cr_bdc` and `hr_run` call it.
- **Not used:** the job's own aspect copy at S+46 / S+47. Some shooting cases set it to 1 (0x60548a7d).
- **Space:** `GUIDES.BIN` is 16448 B, exactly its limit. The base has 16440 B. The next change to the block has to free
  space first.
- **Tests** (om-emu 22b0dc9, with made-up jobs and capture records): the new `border-area-takes-the-photos-own-aspect`,
  and new cases in `border-matches-the-model`, `shading-matches-the-model` and
  `halation-leaves-out-the-glow-under-the-border`. All four fail on the base (3a963e87) and pass with the fix. The grain,
  Art Filter, Halation radius, photo cost and crop tag tests and the static checks pass too. The full suite has not run.
- **Build:** package d9ee1251c192a89f..., `GUIDES.BIN` 2d00ab3a1e1924ea...
- **Camera test to do:** om-emu cannot develop a RAW, so the chain has not been seen on a real job.
  1. Border on, a RAW shot at XPan, developed to 21:9: the band is at the picture's edges. The same with Shading.
  2. The camera at 16:9, a RAW developed to 4:3 with the Border on.
  3. Ordinary shots at 4:3 and XPan with the Border on, and a burst.
