---
date: 2026-12-12
status: record
areas: [menus]
branch: feature/menu-order
---

## Picture Mode rows in Lightroom's panel order: the plan

The rows were in an order that was hard to search. They now follow Lightroom's and Camera Raw's panels: Basic, Tone
Curve, colour, Detail, Lens, Effects. LookLab's editor follows the same order. Three steps, all on
`feature/menu-order`, done only after a camera test.

1. **Reorder:** `pm_list` in `firmware/src/editor.s`, LookLab's panels, `docs/USING.md`. The same 19 rows, so no
   code moves. The emulator tests reach rows through `PM_ROWS` in `tools/test/emu_test.py`.
   Pages of five:
   - Picture Mode · WB Compensation · Contrast · Highlight & Shadow · RGB
   - Color wheel · Split toning · Channel Swap · Color Mix · Sharpness
   - Noise Filter · Vignette Correction · Shading · Glow / Clarity · Halation
   - Halation Radius · Film Grain · Grain Size · Border
2. **Halation + Halation Radius and Film Grain + Grain Size, one row each.** INFO steps the row's pages, as on Split
   toning and the curves: Halation: Strength -> Radius; Film Grain: Strength -> Size. The dials set the page's value,
   and the guide names the page. At strength 0 the row reads Off. Unknown: whether INFO reaches our code on a slider
   row (Split toning gets it through `cv_inf` on the wheel's screen). An emulator probe answers that first. If it
   does not, the row needs its own screen.
   Probe (emulator, 2026-12-12, build of d3137ac): INFO on the Halation and on the Film Grain row reaches `cv_inf`
   (the stock hook 0x611c29c2), once a press, so the rows can take INFO. The camera builds the row list from `pm_list`
   once, when Picture Mode opens (`pm_color` hit on the OK only, not on up / down / INFO / dials): its copy is a
   malloc'd u16 array at (column + 100), count at column + 92. Two ways to show the second page:
   A. INFO swaps the row's entry in that array (HL_IT <-> RZ_IT, GS_IT <-> SZ_IT) and redraws the row: both
      camera-tested screens stay as they are. Tried (emulator): Picture Mode open, the array's Halation entry poked
      to RZ_IT, then down to that row: hb_item is still HL_IT and the screen shows Halation. The camera does not read
      the array again after it builds the column, so A is out.
   B. The slider row gets a second mode: its value read, write, ends and labels (editor.s classes 12 / 15) go to the
      radius or size on that page. More code, in four of the column's switches.
   Tried INFO pages on the stock slider (emulator): INFO toggles the mode and the dial writes the radius, but the
   slider panel does not redraw on a write through `manager` (same or changed value). It redraws only from its own
   dial handling, so its first click counts from the stale value. INFO pages on the stock slider are out.
   **Design chosen (2026-12-12, from mock-ups):** each row opens a picture of our own, as Split toning's bar
   (`mkhbar`, `st_place`): a title, the grey note "Photos only: not shown in live view" (neither shows in live view),
   then two stacked bars, wide and centred. Halation: Strength (rear dial) over Radius (front dial). Film Grain:
   Strength (rear dial) over Size (front dial). No INFO. A dial sign beside each bar, the camera's dial labels
   hidden. Values are plain numbers, 1 to the top step. Each scale runs dark on the left to white on the right:
   lower always left.
   **Bloom retired:** Radius is Tight, Medium, Wide = 1, 2, 3. Bloom (v0.40's pass, every film's default) spreads
   about as far as Medium and does not fit a linear scale. Films that use Bloom get Medium, tuned to match Bloom's
   glow: close, not identical. Bloom's code stays as the fallback for a frame too big for the fine cells.
   **Built (emulator only, 2026-12-12, commits d339c4b, 680a7cf):** the moving-widget route of the mock-ups failed on
   the camera before (Split toning panel w4..w6: run-time widget moves are not seen on the camera), so the page uses
   only camera-proven parts. The guide picture widget's static rectangle grows to 680 x 114 (rear x 157, viewfinder x
   116 of its 800); the H / S / L and Split toning bars keep their 400 px at the left, clear after them (mkhbar.PW, the
   stream buffers 16 KB, as w2..w5 had on the camera). The two rows take the wheel row's panel cases (build.py) and
   the Split toning row's Balance footing (page 6 with st_bal: no camera wheel, labels or dial mark); rowpages.s reads
   and writes the values (rear dial through tn_set / sp_all, front dial through st_l / st_r, then the cursor's own step
   for the refresh) and draws card/mkrowpage.py's page (its own 9-bit pool in .ext11; scale colours in palette 62's
   108..116). The front dial steps as Contrast's (om-emu sub+1 down). The row's '*' counts both values (mo_def).
   Bloom: a radius of 0 (as built) runs Medium (hl_sel), and the debug log names it Medium. The Halation Radius and
   Grain Size rows are out of pm_list; their code (hrrow.s row parts, rz_pay icons, the Size row) is now unused.
   Tests: `halation-and-grain-pages-show-both-values`, `halation-page-leaves-the-other-rows-as-they-were`, and the
   radius / grain / dial tests rewritten for the page. Not known (camera only): the wider picture on the camera and in
   the viewfinder, and that the bars still sit where they were.
3. **Highlight & Shadow + RGB as one Tone Curve row.** INFO steps Sh / Hi, Mid, Blk / Wht, Red, Green, Blue. Both
   rows already draw our pages on the camera's H&S screen (`curve5.inc`, `rgbcurves.inc`). Unknown: whether the
   camera's own row name (item 5398) can be replaced. Check that first.
   **Built (emulator only, 2026-12-12, ff7387e):** the row name needs no change: om-emu shows none on the H&S or RGB
   screens. RG_IT is out of pm_list. `cv_inf` takes the H&S row on from Blk / Wht to the RGB page (b5_pg 1, cv_on 1,
   cv_c 0) and steps Red -> Green -> Blue itself (cv_ev5 leaves cv_c alone while b5_pg is 1), then Blue -> Sh / Hi as
   Blk / Wht did. The H&S row's '*' also counts the RGB curves (b5_star calls ck_star). Guides as before: "Color
   [INFO]" on the three colour pages. Tests: `tone-curve-info-steps-through-the-rgb-colours`,
   `tone-curve-star-counts-the-rgb-curves`; the RGB, Mix and five-point tests reach the RGB page by INFO now.
4. **RGB curve pages drawn as Lightroom's.** The graph's area above the diagonal fades toward the channel's colour
   and below it toward the opposite one: red / cyan, green / magenta, blue / yellow. LookLab: an SVG gradient. Camera:
   the curve picture is a paletted OSD stream (`cv_draw`), so a gradient needs palette entries of its own (as the
   Split toning bar's, `mkhbar.PAL_TABLE`) and makes the stream bigger. The curve layer has 32 colours, none a true
   red or blue, and two spare ones already turned blue (`cv_col`). Fallback if a gradient does not fit: one
   semitransparent colour on each side of the diagonal, no gradient: two palette entries, repainted for the selected
   channel. Unknown: whether two entries are free, and whether the layer shows their alpha.
   With the backgrounds, the selected channel's curve and its points are white (camera and LookLab). The other two
   channels' curves are hidden, as in Lightroom.
   **Built (emulator only, 2026-12-12, 5d1ae13):** a 5-step gradient, 64 px a step away from the diagonal, in the
   curve layer's fillers 32..61 (and their copies 160..189): R / G / B x above / below x 5. The entries are opaque,
   mixed in build.py over the graph's grey (29): our picture replaces the graph's pixels on the same plane (om-emu: a
   translucent entry hid the grid and showed the plane's back), so a translucent one would let live view through on
   the camera. cv_draw draws the grid lines (75 / 150 / 225, grey 20) over the tint. om-emu: the 30 entries made
   magenta change none of 34 stock screens (shooting screen and its info views, the super control panel, all 17
   Picture Mode rows, the H&S and wheel pages, 7 menu screens); the worst stream (a zig-zag) is 13.2 KB of the 20 KB
   work area. Mix and the five-point pages pixel-identical to the build before. Test:
   `tone-curve-rgb-pages-tinted-toward-the-colour` (luma at two corners). Not known: that the camera's curve plane
   takes indices past 31 (the palette has 256 entries and the stream 8-bit indices, but the layer's own colours stop
   at 26). If it does not, the RGB pages show wrong colours there: the fallback is two entries (27, 28) rewritten per
   channel.
   The drawn curve already is the applied one (analysis, 2026-12-12): the camera draws each column with `cv_d`, the
   function `st_run` applies, and LookLab plots `curveDelta`, its exact copy (`research/rgbcurves/model.py`). It is a
   smooth monotone cubic (Fritsch-Butland). Unlike Lightroom's spline it never overshoots a point, so a peak is flat
   on top.
5. **RGB curves as smooth as Lightroom's (chosen 2026-12-12).** The tangents change from Fritsch-Butland (monotone,
   flat at a peak) to Catmull-Rom, which overshoots a point as Lightroom's spline does: `cv_prm` / `cv_d` on the camera,
   `webapp/src/curves.ts` and `research/rgbcurves/model.py` together, so the drawing still is the processing. The 20
   built-in films' RGB curves shift slightly; Highlight & Shadow's curves are untouched.
   **Built (emulator only, 2026-12-12, 9a5b6f3):** m[i] = (dQ[i-1] + dQ[i]) >> 1 (the knots are evenly spaced, so
   this is Catmull-Rom), the ends as before. `look-tables-match-the-model` passes on it and catches the build before.
   It overshoots past a lone point by about 7 % of that point's offset (model: black at +7, 336, dips to -23 at
   37 %). The five-point pages' picture uses the same tangents (cv_draw); the camera's own Sh / Mid / Hi processing is
   its own.

**Camera test 1 (cam1, E1479999.BIN 943ff7e5…, 2026-12-12), feedback:** the Halation and Film Grain pages' text too
small; widen the area to the screen's width except the left column; Halation's scales in oranges, not greys; Channel
Swap's left cell needs an icon ("Off" alone does not say what the row is). Done in cam2 (emulator only):
- Width: not possible. The viewfinder already shows the box from x 116 to 796 of its 800, and the one picture serves
  both screens. Height: not either. A taller box needs top padding in the H / S / L and Split toning bars' streams
  (43 tokens a row at 680 px; their worst is 15.6 KB of the 16 KB buffers, the most malloc gives). No spare scratch RAM
  is left for bigger buffers (about 4.7 KB to EXT_END; HR_WRK / dg_b0 are in use at a still).
- Bigger letters in the same 680 x 114: title cap 21 -> 26, note 13 -> 17, names and values 16 -> 21; rows 38 / 38 /
  38. The letters' outline is 2 px dark only (mkguides.edge's outer rings dropped): with them the worst stream was
  18.5 KB, now 15.8 KB.
- Halation's scales dark to bright orange (pg_pal holds both pages' 9 colours; pg_spal picks by pg_key's page).
  Test: `halation-page-scales-orange-film-grain-grey`.
- Channel Swap's left cell: a two-way arrow over red, green and blue squares in the order the swap gives, the word
  below (mkicons swap_cell), in the Halation Radius row's six picture slots (IC_RZ0..+3, IC_RZS, +1).

After steps 2 and 3, 16 rows:
- Picture Mode · WB Compensation · Contrast · Tone Curve · Color wheel
- Split toning · Channel Swap · Color Mix · Sharpness · Noise Filter
- Vignette Correction · Shading · Glow / Clarity · Halation · Film Grain
- Border

## After camera test 1 (emulator only)

- Contrast moved to just above Sharpness (camera rows and LookLab):
  - Picture Mode · WB Compensation · Tone Curve · Color wheel · Split toning
  - Channel Swap · Color Mix · Contrast · Sharpness · Noise Filter
  - Vignette Correction · Shading · Glow / Clarity · Halation · Film Grain
  - Border
- RGB page draw: tint filled by runs, spans for the selected curve only. 10.5M to 9.7M emulated instructions a click,
  pixel-identical.
- Blacks / Whites stay the curve's end points, drawn through the tone step's own remap (b5_map). At ±7: Blacks + lifts
  the floor 5.5 %, Whites - lowers the top 6.8 %, Blacks - / Whites + crush / push the ends' shades (about 3.4 % at
  25 % / 75 %). They act like Lightroom's draggable curve end points, not its Basic Blacks / Whites, so no row of
  their own. Sh / Mid / Hi are still drawn from an estimate (2 CV_STEP a step), not measured.
- Kept as is: curve strength and clicks (RGB ±7 × 1.2 %, Blacks / Whites as built). Changing either changes saved
  looks and presets.
- Sh / Mid / Hi measured in om-emu? No (2026-12-12). The development function 0x605196b4 on a fake live-view job
  (as `live-view-tone-tables-follow-a-change`) builds the gamma tables (O+1252..) and picks the luminance LUT
  (0x605186f4 returns a fixed table, identity for this job), but neither changes with Sh +7 set on the camera's page
  (setting 978) nor with any one request byte R+8..R+2063 set to 3 (bytes R+0..7 and R+1552..1807 crash om-emu's
  heap). So the camera applies Highlight & Shadow somewhere om-emu does not show (a request field set only with
  others, or the image processor). Next way to measure: one RAW developed in the camera at Sh / Mid / Hi values,
  each JPEG compared pixel by pixel with the 0 one.
