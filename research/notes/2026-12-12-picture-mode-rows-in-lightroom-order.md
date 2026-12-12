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
3. **Highlight & Shadow + RGB as one Tone Curve row.** INFO steps Sh / Hi, Mid, Blk / Wht, Red, Green, Blue. Both
   rows already draw our pages on the camera's H&S screen (`curve5.inc`, `rgbcurves.inc`). Unknown: whether the
   camera's own row name (item 5398) can be replaced. Check that first.
4. **RGB curve pages drawn as Lightroom's.** The graph's area above the diagonal fades toward the channel's colour
   and below it toward the opposite one: red / cyan, green / magenta, blue / yellow. LookLab: an SVG gradient. Camera:
   the curve picture is a paletted OSD stream (`cv_draw`), so a gradient needs palette entries of its own (as the
   Split toning bar's, `mkhbar.PAL_TABLE`) and makes the stream bigger. The curve layer has 32 colours, none a true
   red or blue, and two spare ones already turned blue (`cv_col`). Fallback if a gradient does not fit: one
   semitransparent colour on each side of the diagonal, no gradient: two palette entries, repainted for the selected
   channel. Unknown: whether two entries are free, and whether the layer shows their alpha.
   With the backgrounds, the selected channel's curve and its points are white (camera and LookLab). The other two
   channels' curves are hidden, as in Lightroom.
   The drawn curve already is the applied one (analysis, 2026-12-12): the camera draws each column with `cv_d`, the
   function `st_run` applies, and LookLab plots `curveDelta`, its exact copy (`research/rgbcurves/model.py`). It is a
   smooth monotone cubic (Fritsch-Butland). Unlike Lightroom's spline it never overshoots a point, so a peak is flat
   on top.

After steps 2 and 3, 16 rows:
- Picture Mode · WB Compensation · Contrast · Tone Curve · Color wheel
- Split toning · Channel Swap · Color Mix · Sharpness · Noise Filter
- Vignette Correction · Shading · Glow / Clarity · Halation · Film Grain
- Border
