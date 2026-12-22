---
date: 2026-12-22
status: camera-tested
areas: [grain, performance]
branch: feature/photo-perf
issues: [217]
---

## Burst photo with grain twice (fixed)
- **Seen on the camera:** in a burst of ten with Film Grain and Halation, one photo spent 4,165 ms in our passes. The
  burst's first photo has more brightness noise than the other twelve photos (11.1 against 10.1) and the same color noise.
- **Cause (code and that measurement):** `xb_gs` ran the old CPU grain when `xb_tx` was 0. `xb_su` clears `xb_tx` for
  the next COLOR photo, which a burst starts before this photo reaches `xb_gs`. The photo already had its grain texture.
- **Fix:** `xb_gs` asks the photo's own job for its texture object (job+8324). The stock clean-up 0x604b9cd9 releases the
  object and leaves the field as it is.
- **Test:** `grain-stays-with-its-photo-in-a-burst` calls `xb_gs` with each mix of the two values. The build without the
  fix is caught in two of four cases.
- **Debug log:** "Shot timing" now names the longest photo by number and counts the photos with the CPU grain.
- **Camera:** the CPU grain ran on 0 photos in three bursts ([camera result](2026-12-22-photo-passes-camera-result.md)).
- **Still shared (analysis):** `xb_dev` and `xb_sel2` use `xb_S`, `xb_rq`, and `xb_tl` while a photo's development is set
  up. If the next photo's set-up came before that, a photo would lack color grain. None of the 13 photos did.
