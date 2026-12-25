---
date: 2026-12-24
status: emulator
areas: [borders, halation, crop, stock-reuse, bugs]
branch: feature/border-aspect-214-3b
issues: [214]
---

## The Border and Halation take the photo's own aspect, not Image Aspect (emulator only, camera test pending)

- **Symptom** (camera, cb10): a RAW shot at XPan and developed to 21:9 in RAW Data Edit had its Border at XPan's edges.
- **Cause:** `cr_bdc` sized the area for the Border from the camera's current Image Aspect (0x629209c2).
  `hr_run` read the same byte to leave out the glow under the Border. Stock ratios are wrong too.
- **Where the photo's own aspect is** (analysis): a u8 in its capture record at +37774 (0x938e).
  - A shot: written at 0x603e7c1f from key 12417.
  - The edits: written at 0x618e4953, then again at 0x618e5827 from key 57185 (function 0x618e580d).
  - The camera computes the photo's sizes from it (from 0x618e24d1) and fills the maker note's AspectRatio
    (+7622 / +7623) in the same record. cb10 read "7 7" there for the RAW developed to 21:9.
- **The way from the job to the record** (analysis): the job S that `xb_gs` gets keeps the still parameters at S+4
  (copied at 0x604b391a). S+4 is a callback, S+8 its context, and the context's +20 the capture record. Two callbacks have
  such a context: 0x60554a65 (set at 0x60553aa9) and 0x605522ea (set at 0x6054f6e1). 0x60554a65 reads context +20 itself.
- **Shading:** not affected. The camera draws its own.
- **Fix:** `xb_gs` hands its job to Halation and the Border in `a1`. `cr_asp` follows the chain from it and returns
  the aspect. For another callback, a missing record or an id outside 1..9 it returns Image Aspect, as before.
- **Dropped:** the first version (2dbf3830) kept the job in a global, `cr_job`. Two photos' passes can overlap, so one could
  have taken the other's aspect.
- **Same fault, older:** the Border's margins past a crop's cut were in globals too (`cr_mr`, `cr_mp`). `cr_bdc` now returns
  them in `d1`. Found by reading: no photo is known to have shown it.
- **Clean-up in the same branch:** [our Shading pass and dead code](2026-12-25-our-shading-pass-and-dead-block-code-removed.md).
- **Not used:** the job's own aspect copy at S+46 / S+47. Some shooting cases set it to 1 (0x60548a7d).
- **Space:** SPACE PENDING.
- **Tests:** TESTS PENDING.
- **Build:** BUILD PENDING.
- **Camera test to do:** om-emu cannot develop a RAW, so the chain has not been seen on a real job.
  1. Border on, a RAW shot at XPan, developed to 21:9: the band is at the picture's edges.
  2. The camera at 16:9, a RAW developed to 4:3 with the Border on.
  3. Ordinary shots at 4:3 and XPan with the Border on, and a burst with Halation and the Border on (photos overlap).
