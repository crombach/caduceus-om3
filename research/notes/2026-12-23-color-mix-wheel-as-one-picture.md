---
date: 2026-12-23
status: camera-tested
areas: [tone-colour]
branch: feature/mix-wheel
issues: [234]
---

## The Color Mix page's own wheel (camera-tested)
- **What it is:** a gradient of the mix's real hues, with the strength exaggerated from near-gray to a muted color. Hue is 7 degrees
  a step, and strength runs from radius 35 to 138 with 87 at 0. The rim, its shadow, the lines between the thirds and the rings at the
  start points are part of the picture. The gradient was 85 % opaque in the build tested on the camera. Over it go a line from the center to each dot, and the camera's
  own red, green and blue dots (sprites 353, 361 and 357, and 12 more for the chosen one).
- **Not the camera's wheel art:** its colors do not match the mix. Red at strength -7 comes out at hue 0, saturation 43 %. The
  camera's wheel shows hue 26, saturation 3 % at that place (the mix's matrix on a muted red, and the wheel's decoded picture). `hv_wbg` (`.hook_hvw`, 0x61050dbf) skips the camera's
  background on this page only.
- **How it is drawn:** the page asks for the wheel view with word +268 of the row's update block. `mw_gen` paints 320 x 320 pixels with
  whole numbers on CPU 1, once each time the view opens. `mw_img` keeps the picture in slot 0 of the view's own tables (0x62f490d4
  handles, 0x62f49110 memory). Slot 0 is unused in this view, zeroed as it opens (0x61050337) and freed as it closes (0x61050591).
  A dial click then draws one picture, one path and three dots.
- **If the graphics engine refuses the picture** (never seen on the camera): its memory stays in slot 0 without a handle, and `mw_img`
  takes that as "do not try again" until the view opens anew. The page then shows the lines and dots alone. Emulator only, with
  stand-ins for the engine's calls.
- **Camera, build `out-mix-wheel7`** (an earlier version, over 90 draws a click with new paths and paints each time):
  - The shapes were broken. The curves used path segment code 10, which is quadratic. A cubic is 12. Lines are 4, moves 2.
  - The camera restarted when the red hue was turned quickly. The saved logs hold no trace of it. The per-click work is the
    suspect, **not proven**. A restart from this page is also on record without this wheel, at a half-press
    ([open](2026-12-19-half-press-restart-from-the-color-mix-page.md)).
- **Camera, build `out-mix-wheel9`** (this design, SD card build, package sha256 0d56c1f42cecc2c6eb9b1244838f6a548a61167b011459738f96b88ae75776de):
  no restart, and no issues seen in the test. The time the first painting takes was not measured.
- **Opacity after that test** (`out-mix-wheel10`, package sha256 fff3043dca4d0e55d7d3a1b212426d16ab0d1f2ca68b4cbbe8cb7d17a0945acb,
  camera-tested, the look is good): the gradient now fades as the camera's color wheel does. That picture's alpha is about 34 of 255 at the center,
  99 at radius 52 and 128 from radius 96 on, with its lines and rim at 255. Ours eases from 34 to 128 at radius 86 (`mix_alpha`).
- **The look of the camera's wheel** (`out-mix-wheel16`, package sha256 edffe3e4c6091eb1cadd4bc14326bba189c7d9cc3c1dc653df9ce7286d5770a0, camera-tested, the look is good): the outline is now a shape of 12 flat sides with corners at 0, 30, 60 ...
  degrees, a rim 9.5 pixels wide, opaque and in the full hues, and a shadow 8 pixels wide. The dividers are gray 100, 2 pixels wide,
  86 % opaque, as the camera's ticks, and so are the start rings. This replaced the round rim and lines in white on black. The camera's sprite 350 measures: corners at
  radius 148, a rim about 11 pixels wide, a black shadow from about alpha 90 of 255 to 0 over 11 pixels.
- **The camera's wheel's size and paler colors** (camera-tested, `out-mix-wheel26`, SD card build, package sha256
  d6da7f2308bb670838e6fa72284e643917f4b82524df2d1195b61b98e8be810e, no issues, also beside Color Channels and Color Filter): on the camera (`out-mix-wheel24`) our wheel looked slightly
  larger than the color wheel. Both have their center at x 694 (viewfinder 614), y 300: the renderer draws sprite 350, 312 x 312, at the center - 156 x
  the horizontal scale, y 144 (0x61050d46..0x61050dbf). Measured in the sprite: corners at radius 148.5, the middle of a side at 143.5, a rim 10.3
  pixels wide, a shadow of alpha 71, 48, 23, 8 of 255 at 1.5, 3.5, 5.5 and 7.5 pixels out. `MX_RIM` and `MX_SHADOW` now give the same. The
  gradient goes from 5 % of the full hue at strength -7 to 62 % at +7 (`MX_SAT`), and the rim has the 62 %. The camera's wheel goes from about 2 % at radius
  25 to 36..61 % at 125. The hue at each angle is unchanged. A dot at strength +7 (radius 138) now sits on the rim, not inside it.
- **How true the hues are** (computed, OKLCH hue, the mix's matrix on a muted color at every step): the wheel is 1 to 3 degrees off on
  average, more near the rim. From hue -7 to +7 at strength +7 the wheel turns red by 47, green by 14 and blue by 35 degrees. The mix
  gives 66, 22 and 50. Vivid colors hide part of the turn, and green turns the least either way. A wheel painted with the mix's own results on a muted
  color has the right turn but a paler rim. The vivid one was picked for its look, then replaced (below).
- **One restart as the camera started** (camera, `out-mix-wheel10`, SD card build, the first power-on after the card was written). Not
  seen again in the next session on the same build. **The cause is not known.** `SDLOAD.TXT` had passed its size limit and begun again, so
  it holds only a good start, where the hooks waited 10 ms for the GUI (stack 1612). The wheel's code runs only with its page open.
  Against `out-mix-wheel9` the build differs only in moved addresses, build tags and the wheel's own code and tables. Restarts at
  start-up are on record without this wheel too ([open](2026-12-19-half-press-restart-from-the-color-mix-page.md)).
- **The header over the wheel** (camera-tested, `out-mix-wheel24`, package sha256 dc07ed3b1ea6600a887379c2036b18bcbaceeca4017e56bf8441c7792554cca3): the letter stands alone, centered between the values (x 693.5), as tall as
  their digits and on their line (y 113..136, was 20 rows tall at 124..143). The "±0" beside it came back when `cv_ic` began to call `cv_gear` first: `a0`,
  the layout record it tells the slots apart by, was overwritten. It is kept in `cv_ga0` now. The drawn picture is the second
  lookup's (0x610eb160), so the first one marks it to be cleared. The curve pages share this code: their "±0" and the
  sign before "Pt" are gone too.
- **INFO steps red, blue, green** on this page, clockwise round the wheel. The curve pages keep red, green, blue.
- **The row's cell** (camera-tested, `out-mix-wheel24`) is the wheel, small, as the HSL cell is drawn: red, green and blue thirds, gray lines, black lines to
  the dots. Flat colors, because the left column shows palette 62, whose only free entries (108..120) the row pages write.
- **Dead ends:** vgImageSubData refuses a picture made by vgCreateImageStandardDataDMP, so the pixels are painted before the picture is
  made. That call needs a width in 16s, a height in 8s and pixels aligned to 128. Format 1 is A, B, G, R in memory, the bottom row first.
- **Test:** `mix-page-wheel-painted-as-designed` runs `mw_gen` in om-emu and compares it with the wheel's geometry, then `mw_img`
  with stand-ins for the graphics calls: a refused picture is painted once, a made one is reused. om-emu does not run the real calls.
- **LookLab's** Mix page draws the same wheel from the same numbers (`webapp/src/mixwheel.ts`), with dots of its own. Seen in a browser.
  `webapp/tests/mixwheel.test.ts` compares its numbers with `firmware/rgbpics.py`.
