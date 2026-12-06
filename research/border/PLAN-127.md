# Issue #127 — Border preview in the profile editor (working notes, 2026-12-03)

Status words below mean: **camera-tested** = seen on the owner's OM-3; **emulator only** = om-emu; **analysis / guess**.
This branch is a notes branch: nothing here is built for the card, and no firmware behaviour has changed.

## The request (GitHub issue #127, crombach, 2026-12-01; labels: color profile, live view)

- Today a Border setting only shows as a line in live view. The user wants to see the border in the profile editor too.
- Positive border value → a white border preview; negative → a black border preview.
- The editor's preview position must match where the border appears in live view.
- The live-view border line: white when the active profile / film sim border value is positive, black when negative.
- No noticeable performance impact; as fast and light as possible (high priority).

## Scope decision (settled with the owner in chat)

- "Profile editor" = the **in-camera editor for COLOR 1-4 and FILM 1-20**, not LookLab and not the Picture Mode row
  itself. LookLab already previews borders (`webapp/src/preview.ts:280` `om3Border(...)`, shown by `main.ts:2101`)
  and has no live view, so #127 is firmware work.
- Owner, in chat: the Picture Mode menu renders atop a live view that is **not darkened** — the regular live image with
  the profile editor interface drawn instead of the usual live-view interface. So "editor screen" and "live view" share
  the same image underneath; the placement requirement means the same picture rect and the same B as live view.

## What v0.40/v0.41 already do (camera-tested, main 5f5d972)

| Piece | Where | What |
|---|---|---|
| Border in the photo | `firmware/src/editor.s:19695` `bd_run` (header at 19665) | paints the border into the still's buffer after halation and grain: `BD_WORD 0x80ff80ff` (Y 255 = white) for 1..5, `BD_BLACK 0x80008000` (Y 0 = black) for -1..-5. `bd_tab` = 983 / 1966 / 2949 / 3932 / 4915 = 1.5 / 3 / 4.5 / 6 / 7.5 % of the short side. |
| Width formula | `B = max(1, S * 983 * level >> 16)`, `S = min(W, H)`; `Bp = (B + 1) / 2` pairs | exact model `research/border/model.py`, bit-exact in om-emu (`research/border/emu_check.py`). |
| Slot | slot byte +50 = −5..5 (− = black, + = white), set in the profile editor | `docs/USING.md:62` Border row. |
| Live-view line | `editor.s:23080` `bl_gv` + `23188` `bl_tail`, hooks `hook_bga/bgb/bgC/bgd` (the four grid builders) and `hook_blk` 0x611c7922 | the shooting screen's grid shows the border's inner edge as a frame line; the value read by `gui_get` (0x610fd8ef) is encoded `BL_V | L << 4 | v`, the camera's line-style lookup misses, and `bl_tail` fills the grid's own line slots (`bl_r`: 5 "V" + 3 "H" rects, `{x0,y0,x1,y1}` u16, 2 px wide) so **the camera draws the line with the grid's own pen**. Photo modes only, after the first half-press (`STATE`, `el_hold`); not video / S&Q / the movie grid 446. |
| Tests | `tools/test/emu_test.py` `BORDER_LINE_ON` / `BORDER_LINE_OFF` | emulator: `pokep:685=01` (the editor's dirty byte) makes the line appear; the test asserts a pixel difference along `0,200,320,200`. |

**Why the line is not white/black today (analysis):** the line goes through the camera's grid layer, which draws every
line in the grid colour and never fills a rectangle (`research/NOTES.md:6417`). Making it white/black needs either a
different grid style id or our own draw path.

## Open questions (the real work)

1. **Live-view line colour.** Two candidate paths:
   - *Cheapest:* the frame-lines style table `0x60377760` (styles 22 / 26 / 27 / 29 / 30 / 31 are already used by
     framelines-1, `cr_gvf` on 0x612385d1). Dump the table in the emulator and look for a stock style that draws white
     or black; `bl_gv`/`bl_tail` pick the style instead of leaving the grid pen alone. No new drawing code if a style
     exists. **Not checked yet.**
   - *Heavier:* our own rectangles through the OSD engine — om-emu exposes
     `GPI_DRAW_OSD_RECTANGLE = 0x510bceba`, `GPI_DRAW_OSD_LINE = 0x510bcdaf` (`om-emu emu/src/lab/osd.mjs:33`,
     `rectangle(x, y, w, h, colour, layer, buffer)` at :304). Untested on the camera; a per-frame call in live view is
     exactly where a lag would hurt. Note `dis.sh 0x60021020 0x62021020 | grep 510bceba` found no call in the main
     block, so its callers live in another block (`01_0101_41ec0000` / `02_0106_458c0000`) — search there if needed.
2. **The editor screens.** Do the COLOR 1-4 (HSL wheel pages, `research/NOTES.md:30-244`) and FILM 1-20 (cells,
   `fl_mk`, `mkicons.film_digits` / `film_ldigits` / `lv_parts`, NOTES.md around 1234) screens run one of the four
   grid builders? If yes, the existing `bl_gv` path may already reach them and only needs the style/colour change plus
   a border value known while editing (the slot being edited is on screen). If no, a separate light draw path is needed.
   **Not researched yet.**
3. **Fill vs line in the editor.** *(settled today by the owner - see "The plan for #127 (v2)" at the end).* The issue
   asks for a border *preview*, the live view only has its inner-edge line.
   A filled band needs the OSD rectangle path (or painting into a buffer as `bd_run` does, which is far too heavy for
   live screens). Behaviour difference from the current release → the owner's call: state it, do not decide it.

## Code space / safety

- Code for this would go in section 6 past the sliders branch, or the GUIDES.BIN block (16448 B malloc cap); proven
  space: section 6 tails to 0x60f59800 (+64 KiB, 2026-11-07) and 0x60f99800 (+256 KiB, GX3, 2026-11-10) — a build
  using it must raise the loader's end word as that branch does. `firmware/editor.ld` sizes are checked by `build.py`.
- The empty stretches between sections are NOT loaded on the camera (do not use).
- Per-frame cost matters: live view runs every frame; any new path must be branch-cheap, like `bl_gv`'s pre-checks.

## Environment (built today; how to reproduce)

- Official firmware copy used: `/mnt/c/Users/culle/Desktop/photography/caduceus-om3-main/OLY_E_147_1100_0000_0000.BIN`
  (sha256 `8c133084…`, matches `releases/v0.40.3/SHA256SUMS`). Workspace: `~/om3-work` (toolchain 2.42, decoded main
  block, om-emu at `cafd92d` unpacked/E147, stock, `card.omsd`, `out-check/`); `. ~/om3-work/env.sh` for the paths.
- `research/setup.sh` now completes 6/6 on this machine. Two things were needed:
  - mtools without root: `apt-get download mtools` + `dpkg-deb -x` into `/tmp/opencode/mtools-pkg`, binaries in `~/bin`
    (put `~/bin` on PATH for setup and emulator runs).
  - **Missing font**: `DejaVuSansCondensed.ttf` is not installed here (only `DejaVuSans.ttf`), and the build's icon /
    label makers need the Condensed faces. Debian ships them in **`fonts-dejavu-extra`** (not `fonts-dejavu-core`);
    got the .deb with `apt-get download` + `dpkg-deb -x` into `/tmp/opencode/dej`, copied `DejaVuSansCondensed.ttf`
    and `-Bold.ttf` to `~/om3-work/fonts/` (a libreoffice copy also exists under `~/.lmstudio/extensions/...`;
    same glyphs, slightly different file). `mkicons.py`, `card/mklabels.py` and `card/mkguides.py` only look in the
    Debian / macOS font paths; this branch adds `OM3_FONT` / `OM3_FONT_BOLD` overrides so the build works without
    root. **Build-portability change, not firmware behaviour — the owner decides whether it merges.**
    With the override set, `research/setup.sh` completes 6/6 and `firmware/build.py` exits 0 (`out-check/`).
  - Not yet explained (analysis): this checkout's `build.py` package is `e05a530d…` while `releases/v0.40.3` says
    `DCOLYMP/E1479999.BIN` is `1545404e…`; `firmware/patch.py --release v0.40.3` from `patch.json` does make
    `1545404e…`, and the two 240517120-byte files differ in only 58 bytes (first at `0xF2A3E0`). So the byte-exact
    rebuild check does NOT pass on this machine yet — find those 58 bytes before trusting any build for the card.
- om-emu pin warning at setup: "last checked 9 days ago" — run `tools/emulator/bump_om_emu.sh` (see
  `research/TESTING.md`) if a newer pin is wanted.
- Fork branch `feature/agentify` (crombach) has a `Makefile` with agent/developer entry points
  (`build`, `run`, `test`, `test-emu`, `looklab`, `setup-manual STOCK=…`) — useful for the emulator; it is ahead of
  `main` (it merged `androidfanman:main` and carries LookLab/doc changes), so this session stayed on `main`.

## Emulator probe results so far (emulator only)

- Ran `tools/emulator/session_ed1.mjs` on `out-check/main.bin` with the stock `card.omsd`: the Picture Mode screen
  opens (`gui: SS_MENU_LV/ID_ST_DIRECT_PICTUREMODE_ART`), grid/frame-line path runs.
- Probe attempt "does poking the slot make the line white?": `pokep:50=01,51=10 pokep:685=01` then shots `b1/b2/b0.png`
  and `expect:pxdiff:0,200,320,200,b1,b0` → **no change** (run exited 0). Reason found in the code: `bl_gv` reads the
  Border byte at `(32 + 50, a1)` per slot, i.e. **profile offsets 82, 146, 210, 274** (slot base is 32, stride 64), not
  50. So the probe wrote the wrong byte. Re-run with `pokep:82=01,83=10` (level byte is the next one) — that tells us
  whether the sign of the value is available to `bl_gv` at draw time (it is read there, so it should be).
- Useful session verbs (`session_ed1.mjs`): `pokeb:ADDR=V`, `pokep:OFF=HEX` (offsets from `POOL + u16(STATE) - 1`),
  `pset:`, `shot:NAME.png`, `expect:pxdiff:...` / `expect:pxsame:...`, `tap:X:Y`, `hold:KEY`, `poweroff`.
  The old summary's `set:BD_V:3` is **not** a verb (KeyError) — use `pokep:` instead.

## Testing plan (order fixed by the owner, 2026-11-15: build → emulator → owner's camera test → done)

1. Build in a worktree/branch, then `python3 tools/test/emu_test.py BUILD_DIR --stock STOCK_BIN`
   (`research/TESTING.md`) — must exit 0 before any pull request; pass/known/FAIL lines go in the PR body.
2. New tests in `tools/test/emu_test.py` on the same branch, one behaviour each, checked through the debug log:
   - live-view line is white for +1..+5, black for -1..-5 (pixel colour along the existing line strip, not just "a
     difference");
   - the line still does not appear before the first half-press, in video / S&Q, or with Border 0 (existing
     `BORDER_LINE_ON/OFF` behaviour must still hold);
   - the editor screens show the border preview at the same place as live view (emulator screenshots).
3. Emulator screenshots of the COLOR 1-4 and FILM 1-20 screens with Border +2, +5, -2, -5, 0 sent **to the owner for
   approval** (new images rule) before the owner flashes.
4. Owner's in-camera test decides "done". Performance judgement (no lag in live view) is the owner's too.
5. What stays camera-only: stills output, video, timing — say so in the PR body; for a bug row in "Past regressions".

## Re-check on this machine, 2026-12-04 (emulator only; every status word below is emulator only)

All of this was run again on a fresh build of this checkout:
`firmware/build.py --stock $OM3_STOCK --toolchain $OM3_TOOLCHAIN --out ~/om3-work/out-build`. A machine without the
Debian DejaVu paths needs `OM3_FONT` / `OM3_FONT_BOLD` pointed at `~/om3-work/fonts/DejaVuSansCondensed{,-Bold}.ttf`,
or the card makers stop with `no font` (the build itself, LookLab and the test suite all touch them).

- The live-view border preview is already in and green. On that build these five all `pass`:
  `border-preview-on-at-3-off-at-0`, `border-preview-on-for-black`,
  `border-preview-waits-for-the-first-half-press`, `border-preview-not-in-video`,
  `border-preview-grid-read-asks-only-what-it-needs`. So #127 is only its two asks: the line's colour by sign, and
  the preview on the COLOR / FILM edit screens.
- **The line's colour, measured** with the `px:` verb (now committed in `session_ed1.mjs`): at Border +3 and at
 -3 the line pixels (75,300), (76,300) and (200,25) compose as **Y=26 (rgb 26,26,26)** while the picture inside,
  (100,300) and (200,40), is **Y=11**. Identical bytes at -3: the sign is ignored, exactly as the issue says, and the
  line is only 15 luma steps above the picture, which is why it reads as "not there". A white line is a big jump in
  Y, so a test can check the luma value and not just "these two pixels differ".
- Tool notes: `--only` takes test names, never a group (`--only border` stops at argparse's usage list); the session
  scripts want `BUILD/main.bin`, not the package's `E1479999.BIN` (the wrong file dies with
  `UI_IN record count ... not mov imm8,d3 (8f)`).
- **Correction, for the record.** An earlier message in this chat spoke of a "native grid" test, `research/grid/PLAN-112.md`,
  `tools/emulator/session_grid.mjs`, screenshots `b5`..`b7` and a `pxsame` -> `pxdiff` commit. None of that exists in
  this repository: `git ls-files`, `git log --all`, `ls tools/emulator/` and `git reflog` all come back empty. Do not
  build on it. The claim "the camera's own grid draws a line at those same sample points" is **untested** in this
  repo; check it against the stock build before repeating it.
- The emulator's execution-log route is a dead end as tried: the OSD engine's `exec_log()` (and the debug window's
  total word at 0x8E00002C) gave one row unrelated to the OSD's draws, so it never showed a colour word for the
  line's draw. The probes that do work are `px:` (composed pixels) and `peek:` (any runtime address).
  `peek:` / `scan:` / `dumpexec:` / `drawl:` live only in `/tmp/opencode/probe/session_p.mjs` and get cleaned with
  the session: rebuild them from `tools/emulator/session_ed1.mjs` when the next session needs them.
- Item 2 of the old list is wrong: the style colours are **not** in the image. The image word `0x6004dc04` holds a
  heap pointer (`0x80db15c7`), unchanged at runtime, and the colour entries sit 14 B apart around `0x81887f18`. So
  dumping `0x60377760` finds nothing; read the heap at runtime instead. Looking at those tables is fine, and picking a
  stock style index whose colour we can see is white is fine; writing into them stays out (blind surgery).
- Our own draw cannot be pre-proven here: drawing with the emulator's own API (`lab.line(...)` with colour 13 =
  white) from a play session put nothing on the composed screen, because in a session the firmware's GUI drives
  what composes. So the explicit-draw route (`GPI_DRAW_OSD_LINE` runtime `0x610dddcf`, or the rect-request path) can
  only be judged on the camera.

## Next session, in order

1. Ask the owner the open question in "Question for the owner" above before writing for the editor half: an overlay
   on the COLOR / FILM panel, or the live-view line simply coming back without leaving the menu.
2. Prove a colour mechanism in the emulator first. `peek:` the heap style table (pointer chain from `0x6004dc04`,
   colour entries 14 B at `0x81887f18`) for the style indices the queue site can take (0..179, the grid line is 110)
   and look for one the camera already draws white and one black; queue our line with that index and check with `px:`
   that the line's Y jumps off 26. If no such style exists, the fallback is our own draw with an explicit colour word
   (`GPI_DRAW_OSD_LINE` `0x610dddcf`), which the emulator cannot confirm (previous section) and only the owner's
   camera test can.
3. Keep the sign where the line is built: `bl_gv` stores `0x100 | |border| << 4 | v` (the sign is normalized away by
   `bgt 4f / not / inc`) and the bits above `v` are free, so put the sign there and pick the style from it at
   `bl_tail` / the queue sites.
4. Tests on the same branch, one behaviour each: a new verb for a composed pixel's luma (`expect:py:X,Y=VALUE`), then
   line luma high for +1..+5 and low for -1..-5, with the existing `BORDER_LINE_ON` / `BORDER_LINE_OFF`, first-half-press,
   video and grid-read tests still passing.
5. Editor screens: measure before coding. Inside the COLOR page with a Border set, search the whole frame for the line
   colour and watch `bl_gv` / `bl_tail` (`WATCH=60f94408,60f944da`); the earlier run found the value read running there
   but no line composing, with the menu's own panel over the picture area - so this half likely needs its own draw,
   not `bl_gv`.
6. Code space for the new drawing: the GUIDES.BIN block (16448 B malloc cap) or section 6 past the sliders branch,
   which needs the loader's end word raised to a camera-proven limit (0x60f99800) - see the firmware safety rules
   in `AGENTS.md`.

## Status on this branch (2026-12-04, emulator only)

- **No firmware behaviour change anywhere on this branch.** `git diff feature/agentify..HEAD` is one squashed
  commit: notes, the two probe verbs in `tools/emulator/session_ed1.mjs`, and the `OM3_FONT` / `OM3_FONT_BOLD`
  fallback in `card/mkguides.py`, `card/mklabels.py`, `firmware/mkicons.py`. The branch's built `main.bin` is byte for byte
  main's (`9ea1f27f...`), so neither half of #127 is implemented yet: not the colour by sign, not the editor preview.
- Checked and reported earlier in this chat, then found untrue here, so recorded as void: a "live-view fix" commit
  (`0e49d50`), a fixed `bl_ret` tail, a hook moved to `0x611c794c`, and a colour test red on purpose. None of those
  commits, edits or tests exist: `git log`, `git diff main..HEAD` and grepping `bl_ret` in `firmware/src/editor.s`
  all come back empty. The code to change is what shipped in v0.40.3: `bl_tail` at `firmware/src/editor.s:23188`,
  its loop end jumping to `gl_loop` (23193, 0x611c78cc), hook site 0x611c7922 (`tools/emulator/session_ed1.mjs`'s
  `WFROM` and `tools/test/emu_test.py` watch that same address).
- Only the shipped behaviour is green: the seven border tests pass on a build of this branch -
  `border-dial-steps-as-contrast`, `border-matches-the-model`,
  `border-preview-grid-read-asks-only-what-it-needs`, `border-preview-not-in-video`, `border-preview-on-for-black`,
  `border-preview-waits-for-the-first-half-press`, `border-preview-on-at-3-off-at-0`. Full suite on this branch:
  130 tests, all `pass`, 0 FAIL, exit 0, and it recorded the pull-request check for the branch head.
- Next step, then, is the colour mechanism itself (see "Re-check on this machine" above): swap the style index the
  queue site passes, and write the test in the same branch, one behaviour each - line white for +1..+5, black for
  -1..-5, none at 0, with the seven tests above still passing.
- **The editor half measured today (`px:` with the committed driver, emulator only).** Boot to the shooting screen,
  open Picture Mode (`ok wait ok wait` + 18 x `down wait` = the Border row), set Border +3, and read the composed
  pixels with the submenu still open: (75,300), (76,300) and (100,300) are all the menu panel (`rgb(110,133,1)`,
  `ycc(111,66,127)`) and (200,25) / (200,40) are both `ycc(11,128,128)` - no line anywhere while editing. After
  `menu wait wait s1 wait wait` (menu closed, fresh half-press) the same points give the line at `ycc(26,128,128)`
  on (75,300), (76,300) and (200,25) against the live view's `ycc(11,128,128)` at (100,300) / (200,40). So the
  panel covers the picture's left edge, and the preview while editing needs its own draw, as point 5 above says.
  Border -3 is `expect:p:82=fd` (six `left wait` from +3; `0xfb` is -5, reached by ten `left wait` from 0), and at
  -3 the closed-menu line reads the same `ycc(26,128,128)` as at +3 - the sign changes nothing today.
- Rebased today onto the upstream `feature/agentify` head (`6db5ead`: the root `CLAUDE.md` is now `AGENTS.md`) and
  squashed to one commit, so the pass recorded earlier names older hashes: rerun
  `tools/test/emu_test.py` on a fresh build before opening the pull request. `tools/emulator/om-emu.pin`
  (`cafd92d`) matches `~/om3-work/om-emu`, so no re-setup for the suite.
- Untracked probe files and builds live in `/tmp/opencode` and `~/om3-work` and get cleaned; the notes above are the
  record. Rebuild with `firmware/build.py --stock $OM3_STOCK --toolchain $OM3_TOOLCHAIN --out DIR`, then rerun
  `tools/test/emu_test.py` after any change before opening the pull request. Nothing here is camera-tested, and
  nothing goes on the owner's card until they say so.

## The plan for #127 (v2, 2026-12-04; the owner settled fill vs line today)

**Owner, in chat today:** show the **whole border band**, not just its inner edge, on live view and in the profile
editor; "would have to be a near-zero performance hit". That answers question 3: a filled band, both screens, colour
by sign (white 1..5, black -1..-5 = the photo's own `BD_WORD` / `BD_BLACK`).

**Why the grid path cannot show a band** (camera-tested shape today, `research/NOTES.md:6416`): every grid rect is a
line segment 2 px wide and is never filled, and the grid has only 5 "V" + 3 "H" slots - a band wants 4 filled rects.
So the band needs the OSD engine's own rectangle draw: `GPI_DRAW_OSD_RECTANGLE` runtime `0x610ddeda` (emulator
`om-emu emu/src/lab/osd.mjs:304 rectangle(x, y, w, h, colour, layer, buffer)`), and the engine command under it is a
solid fill (`dev/engine.mjs:92 cmdFill`: colour byte, width, height, target address, guard-checked). The Picture
Mode panel the camera already paints over the live view is the same kind of draw, so filling a band over the live
image is not a new capability - **analysis, not yet tried by us.**

1. **Hook:** keep what is already shipped - the four grid builders' grid read (`bl_gv`, `hook_blk` `0x611c7922`). The
   read runs in live view and in the Picture Mode screen (an earlier run found our value read running there while the
   submenu is open; today's `px:` run finds no line there), so one hook covers both halves of #127, with the picture
   rect and aspect from the same thirds record as now. **The Picture Mode screen part is emulator only, unwatched today
   - re-watch `WATCH=60f94408,60f944da` there before coding on it.**
2. **Draw:** 4 fills per frame (top, bottom, left, right) at the picture's rect, thickness `B = max(1, S 983 L >> 16)`
   exactly as `bd_run`, so the preview matches the saved file bit for bit (`research/border/model.py` covers B).
3. **Colour:** the sign is already in hand at `editor.s:23156`, before `bgt 4f / not / inc` normalizes it: keep it in
   the free bits above `v` (bit 10 and up) and pass white or black at the draw site.
4. **Space:** a few hundred bytes. GUIDES.BIN block (16448 B malloc cap) or section 6 past the sliders branch, which
   means raising the loader's end word to the camera-proven `0x60f99800` (`experiment/firmware-space-probe-256k`).
5. **Cost:** 4 fills instead of 8 thin lines. At Border 5 on the emulator's 800 x 600 picture (B = 45) the band is
   126 000 of 480 000 pixels, about 26 % of the frame, against a Picture Mode panel the camera fills every frame in
   the menu - the same class of work as stock OSD, but **only the owner's in-camera test can judge "no lag"**.
6. **Must stay as now:** nothing in the stills or video files (the band is display only, `bd_run` untouched), no band
   in video / S&Q / the movie grid 446, none before the first half-press, and the grid's own thirds / golden lines
   still draw beside it.
7. **Tests** in `tools/test/emu_test.py` on the same branch, one behaviour each: a luma verb for a composed pixel
   (`expect:py:X,Y=VALUE`), then band present and white for +1..+5, present and black for -1..-5, none at Border 0,
   none before the first half-press, none in video, and the seven border tests above still passing.
8. **The three unknowns, in the order to settle them** (all emulator / analysis until the owner flashes):
   a. **how our code gets the current screen's OSD draw buffer** (`a0` of the rectangle call). The stock callers of
      `0x610ddeda` are in blocks `01_0101_41ec0000` / `02_0106_458c0000`, and the calls are indirect - grepping for a
      call site finds nothing, so look for the word `0x610ddeda` in the data tables instead (scan the decoded blocks,
      or the emulator's runtime memory). This is the piece that decides whether the fill is cheap to write.
   b. **does a solid fill land over the live image** rather than behind it (the `layer` argument; the shooting screen's
      GUI layers are 0/1/2 to the osddraw planes, `SHOOTING_PALETTE_FOR_PLANE`).
   c. **what the colour argument means** there: a colour word or a palette index (the GUI palettes for the shooting
      screen are pids 61 / 62 / 63, heap-built, entries 14 B apart near `0x81887f18` - read them with a `peek:` verb).

## The mechanism hunt, measured today (2026-12-04; emulator only, no firmware written yet)

Ports for this firmware, as om-emu reports them with `OM_EMU_MODEL=E147` (`emu/src/lab/osd.mjs`): `GPI_DRAW_OSD_RECTANGLE`
runtime `0x610f74e6`, `GPI_DRAW_OSD_LINE` runtime `0x610f73db` (`0x610ddeda`, written in point 8a above, did not fire
today - watch the two addresses above instead). GUI layer buffer tables `0x62b8f704` / `0c` / `14` (GUI layer 0 / 1 / 2),
the front/back byte at `0x6036faac`, the three plane palette arrays `0x62b78cbd` (plane 0 = pid 61, 32 colours),
`0x62b784bd` (plane 1 = pid 62, 256), `0x62b77cbd` (plane 2 = pid 63, 256), 4 B per colour (R, G, B, alpha, alpha x 8 =
coverage). Probes: `/tmp/opencode/probe/who_draws.py` and `osd_tables.py`, driver verbs `WATCH=...` and the new `mem:`
(see `tools/emulator/session_ed1.mjs`).

1. **Which buffer the shooting screen draws into - settled in principle.** With live view up, grid on and Border +3,
   the two watches see 317 calls in a run that also opened and closed the Picture Mode submenu: rectangle into
   `0x62b77c84` (112) and `0x62b77c74` (110), line into `0x62b77c74` (35) and `0x62b77c84` (35); the other records
   (`0x62b77c34` / `44` / `54` / `64`) get only the handful of calls the menu pages make. A live-view-only run gives
   66 / 66 and 34 / 33. So the shooting screen draws into exactly two records, **alternating frame to frame** (one
   record is front, the other back). om-emu's own text callback shows how the current one is found
   (`lab/text.mjs:267 front_record`): `record = u32[layer table + 4 * u8[0x6036faac]]`, two loads, no searching, and
   `0x6036faac` read `00` in the sample. **Our code can do the same: read the byte, index the layer's table, pass that
   word as `a0`** - so no hunting for a call site is needed after all, and a fill into the front record cannot lag a
   frame. Which layer's table owns `c74` / `c84` is not settled (the read was 10 B): that picks the osddraw plane, so
   the plane, and so the colour constants. A 16 B read of each table answers it (next session's first run).
2. **The colour argument - a palette index, settled (emulator only).** `dev/engine.mjs:92 cmdFill` writes one colour
   byte per pixel into the plane's 8 bpp surface, so the byte indexes that plane's palette. Dumped greys, alpha 255:
   plane 0 (pid 61) black 2, 15 = 170, 14 = 254, 13 = 85; plane 1 (pid 62) white 6 = 255 (1 = 254), black 33, 2..5 =
   210 / 170 / 130 / 80; plane 2 (pid 63) white 13 = 255 (10 = 254), black 7, 11 = 170, 12 = 85. So white and black are
   two constants once the plane is known. Ignore om-emu's display demo comment that 13 is white in palette 62: the dump
   says palette 62 index 13 is not a grey (its white is 6); that comment is the harness's, not a measurement.
3. **Does a fill land over the live image - still open.** The `fill:` verb added today paints through the camera's
   own rectangle port inside a `drawing()` bracket, as om-emu's `demo_gui` does, and so far it only throws
   `EngineError: outside a drawing() bracket` (firmware error log `0x1c005002` from `0x60062531` = dis `0x50041511`)
   part way through a play session, so no composed pixel has been read yet. Next session: open the bracket where the
   session's lab accepts it (or drive it between the session's own compose steps), then sample the band's pixels with
   `px:` against the live view's `ycc(11,128,128)`, the same way the shipped border line is checked.

## The layer tables settled (2026-12-05; emulator only; probe `/tmp/opencode/probe/mem2.py`, `mem:` verb)

Read in the shooting screen with live view up: front/back byte `0x6036faac` = `01` (a run before live view gave `00`,
so it does flip), and the GUI layer buffer tables are **two words each, 8 B apart**:

| GUI layer | table | its records | record kind |
|---|---|---|---|
| 0 | `0x62b8f704` | `0x62b77c54`, `62b77c64` | kind 1 |
| 1 | `0x62b8f70c` | `0x62b77c74`, `62b77c84` | kind 2 |
| 2 | `0x62b8f714` | `0x62b77c34`, `62b77c44` | kind 0 |

(The `0c` / `14` tables' extra words in the earlier run were the next table's words: the reads were 16 B, the tables 8 B
apart. A record's 16 B is base, kind, stride, height, and kind says the layer: kind `(L + 1) % 3`. The registry
`0x62b77c00` holds pairs (record, id): `62b77c34` 0x10000, `64` 0x10001, `54` 0x10002, `64` 0x10003, `74` 0x10004,
`84` 0x10005.)

**So the shooting screen's own drawing - the grid lines, the HUD boxes, and our band - is GUI layer 1, records `c74` /
`c84`, chosen by the front/back byte.** Which answers unknown 8a in the way our code will use it, two loads:
`record = u32[0x62b8f70c + 4 * u8[0x6036faac]]`, pass it as the rectangle call's record argument. GUI layer 1 draws on
osddraw plane 2 (`SHOOTING_PALETTE_FOR_PLANE`: plane 2 = palette pid 63), whose greys measured today are **white index
13 (255,255,255), black index 7** - the colour argument is one byte.

Unknown 8b (does a fill land over the live image) is answered as strongly as the emulator allows: in one live-view run
the rectangle port gets 66 calls and the line port 34, **all into those same two records**, so the camera already fills
solid boxes into the very record its grid lines are drawn into. A fill there composes where the grid lines do, and the
grid lines over the live view are camera-tested. Emulator only, still.

Unknown 8c, and the harness's own drawing API, are settled too, in the negative: `fill:` throws
`outside a drawing() bracket` because `drawing_enter` starts by `outside_brackets()` (om-emu `lab/osd.mjs:282`), which
dumps the error-log entries the camera's live-view pipeline keeps logging (`0x1c005002` from `0x60062531`); the harness
bracket fights the running live-view engine and also wants exactly one engine interrupt per bracket. **Do not fight it
from the harness: prove the band through our own firmware** - build, then read the composed pixels with `px:` the way
the shipped border-line test does.

## 2026-12-05, the call-frame algebra (measured on the emulator, `out-band5` / `out-band8`)

The band's rects reached the rectangle port with the right x, y, w and record but painted nothing, which looked like a
wrong colour or a wrong plane. It was the arguments' slots, and the fix is a subtraction, so it is written down.

`call f,[regs],N`: the callee's `sp` is the caller's `sp` minus N (measured: `bl_band`'s hit `sp` `1648737868`, its
four rectangle hits `sp` `1648737776` = that minus the call's 92). So the callee reads `(k,sp)` = the caller's
`(k - N,sp)`: with the port's frame of 92, the port's `(4,8,12,sp)` are the caller's `(4,8,12,sp)` itself, NOT
`(96,100,104,sp)` - which is the opposite of what I first assumed from the `WARGS` dumps (they print both placements
of one shared stack, and the values at `(96,100,104,sp)` there were the caller's own locals).

The port's own body settles which slots are the arguments: `0x610f74e6` reads `movhu (96,sp)`, `mov (100,sp)`,
`movhu (104,sp)` (measured disasm today), i.e. the frame the call built sits BELOW the caller's sp and those three
reads are the frame's first words: height, colour, layer, exactly where the shipped grid caller (`0x610f66da`)
leaves them at ITS `(4,8,12,sp)`. `out-band8` writes them there again (frame 96; the frame-108 experiment, writing at
`(96,100,104,sp)`, is kept in the branch history as a dead end: the port then saw the caller's leftovers as its args
and drew nothing, the same symptom as before from the other direction).

Next probe (today, `/tmp/opencode/probe/emu13.py` + the harness's new `eng:N` verb): the emulator's OSD engine debug
window (`lab.engine.exec_log()` / `errors()`, om-emu `src/dev/engine.mjs`) says which commands the engine EXECUTED and
which it refused - `GUARD`, `DMA_RANGE`, `COLOR_HIGH`, `DEPTH`, `SIZE_4096` - a refused command leaves nothing on screen
and no camera error log, so this is the only way to tell "never queued" from "queued and refused". A fill is
`word0 & 0xff = 0x10`: the colour byte is `w[1]` (refused above `0xff`: `COLOR_HIGH`), `w[2] & 7` must be 3 (`DEPTH`),
the rect's size comes from `w[3]` and a stride, and the target must be inside the record's guarded area
(`guarded(dst, stride, width, height)`, else `GUARD`) and inside the mapped span (`DMA_RANGE`). Compare the head
build's fills (the shipped 2 px line: 2 x 548 and 749 x 2) with band8's (800 x 26, 800 x 26, 26 x 522, 26 x 522).

## 2026-12-05, the record argument (measured on the emulator, `out-band9` / run15)

The band's four rectangles reached the port with right x, y, w, h, colour and layer and the engine logged no refusal, yet
nothing painted. The wrong argument was the **record**: the GUI layer buffer table holds *record structs*, and the port
wants the **buffer inside them**.

Measured with `mem:` (Border +3, shooting screen): each struct is `[buffer, kind, stride / height]` -

| struct | buffer | kind | stride, height |
|---|---|---|---|
| `0x62b77c34` | `0xb7c31000` | 0 | 1664, 1200 |
| `0x62b77c44` | `0xb7e18800` | 0 | 1664, 1200 |
| `0x62b77c54` | `0xb7862000` | 1 | 1664, 1200 |
| `0x62b77c64` | `0xb7a49800` | 1 | 1664, 1200 |
| `0x62b77c74` | `0xb7493000` | 2 | 1664, 1200 |
| `0x62b77c84` | `0xb767a800` | 2 | 1664, 1200 |

The six buffers are exactly the emulator's GUI banks (`lab/osd.mjs`'s `GUI.banks`: kind 0 / 1 / 2, two records each,
`stride 1664, height 1200`, and its `EXPECTED_RECORDS` guard list), so the guard list is the *buffer*, and a struct address
is not in it - the fill went into the static-data area around `0x62b77c74`, which is mapped, so `guarded()` never even
noticed. `bl_band` now dereferences: `record = u32[ u32[BANDTAB + 8 * 1 + 4 * front/back] ]` (measured buffer
`0xb7493000` for the frames we probed, the front/back byte at `0x6036faac` reading 0 then 1 as the camera swaps).

Also in this pass: the colour is kept in a second slot (`(44,sp)`) and re-armed before each of the four calls, since the
port's own code is free to write `(8,sp)` - a leftover of the four-index experiment (`125 / 13 / 0 / 32`) had crept into
the branch and is gone; the band's colour is once again index 13 (white, Border 1..5) or 7 (black, -1..-5).

Control measurement for judging band pixels (`out-head`, run14, shooting screen, Border +3, the Picture Mode submenu
closed): at y = 300, `x 40 = 11, x 50 = 26, x 64 = 11, x 75 = 26, x 76 = 26, x 90 = 11` - the picture-box edge at x 50,
the shipped 2 px line at 75 / 76 (B = 26 inside a picture box of x 50..850), everything else dark live view. A painted
white band reads 255 across x 50..75 there.

## 2026-12-05, still nothing painted: what the buffer reads say (emulator only, `out-band10`, probes run14 / run16)

Decisive control run (`/tmp/opencode/probe/emu14.py`, `run14`): the *same* token script on `out-head` and `out-band10`,
shotting screen with the Picture Mode submenu closed, Border +3 (4:3): at y = 300, `x 40 = 11, x 50 = 26, x 64 = 11,
x 75 = 26, x 76 = 26, x 90 = 11` in **both** builds. The shipped 2 px line is there (75 / 76), our band is not. So the
port call runs with right arguments and produces nothing, not "the wrong colour" and not "the wrong geometry".
Note for future border pixel tests: with the border submenu still open the screen is dimmed (that row measured 110 at
every x), and one state later it measured 27 - so `expect:pxdiff:` points for the band must be taken after the submenu
is closed, as `BORDER_LINE_ON` already does.

Raw reads of the GUI banks (`/tmp/opencode/probe/emu16.py`, `run16`; `mem:` of the two kind-2 buffers the layer table
points at, stride 1664, one byte per pixel - the engine's `cmdFill` writes `Uint8Array(width).fill(w[1])`):

| bank address | y = 3, x 440..495 | y = 300, x 40..125 | y = 590, x 440 |
|---|---|---|---|
| `0xb7493000` | `ff` (255) | `47` (71) | `34` (52) |
| `0xb767a800` | `ff` | `47` | `34` |

Neither shows our band's index (13 / 7) - nor the shipped line's `7d`, and `47` / `ff` / `34` are not palette indices at
all (they are the composed screen's own grey / white values, so these two banks are the live-view / letterbox content
planes, not where the shooting screen's OSD marks are blitted). Conclusion: **the record the layer table gives us is not
the buffer the shipped border line draws into.** The dereference is committed (it is one level further than the struct),
but which of the six GUI banks really carries a stock OSD mark is the next question, and the read that answers it is
`/tmp/opencode/probe/emu17.py` (`run17`, still running when this was written): scan x = 40..327 at y = 300 across all
six banks - `0xb7c31000` / `0xb7e18800` (kind 0), `0xb7862000` / `0xb7a49800` (kind 1), `0xb7493000` / `0xb767a800`
(kind 2) - on **stock** firmware, where the only marks in that row are the picture-box edge (x 50), the border line
(x 75, 76) and the thirds grid lines (x 50 + 800/3 and 50 + 1600/3). The bank and x-offset where `7d` shows up is the
buffer and coordinate mapping the band must use; if no bank holds `7d`, the line is drawn somewhere else entirely (an
offscreen OSD surface the compositor reads, not one of these banks), and the band must go through that same path.

Two ruled-out dead ends, kept so nobody repeats them:
- `eng:N` in the harness (the emulator engine's `exec_log()` / `errors()`) prints `cmds 0 errs 0` even when stock draws
  do paint - the engine's debug window is not enabled in the play-session harness, so "did the command reach the
  queue" cannot be read that way (it stays useful only if that window is ever switched on).
- No run of this hunt has an `om-emu: osd-engine ERROR` line in its stderr (`GUARD`, `DMA_RANGE`, `COLOR_HIGH`,
  `DEPTH`, `SIZE_4096` all print there when a command is refused), and none has a firmware error log line: the engine
  accepted every command our band sent, it just went to a place the screen does not show.

Housekeeping in this pass (all committed on `feature/border-127`): the four-index experiment's leftovers (`125 / 13 /
0 / 32` written per call) are gone - the colour is index 13 white / 7 black chosen once from BLB, kept in `(44,sp)`
and re-armed before each of the four port calls; `bl_band` reads the record one level deeper (the buffer inside the
struct). Nothing has been tested on the owner's camera yet, no pull request, `main` untouched (`5f5d972`), and the full
`tools/test/emu_test.py` suite has not been re-run since these edits - it must pass before any PR.

Probe scripts for this hunt live outside the repo in `/tmp/opencode/probe/` (`emu6.py` = the shared boot / card helper,
`emu9` `emu11` `emu12` `emu13` `emu14` `emu16` `emu17` and their `runN/` folders); the only committed probe-only
harness additions are the read-only verbs in `tools/emulator/session_ed1.mjs` (`px:`, `mem:`, `eng:`).

## 2026-12-05, run17 (stock firmware, six-bank scan): the documented GUI banks never carry the line's colour

`/tmp/opencode/probe/emu17.py` (`run17`, `out-head`, Border +3, submenu closed, 120 B requested = `0x78` = 288 bytes,
y = 300, bank x = 40..327) on stock firmware, where the only marks in that row are the picture-box edge, the border
line at screen x 75 / 76 and the two thirds grid lines:

| bank | row contents |
|---|---|
| `0xb7c31000`, `0xb7e18800` (kind 0) | uniform `1f` |
| `0xb7862000`, `0xb7a49800` (kind 1) | uniform `7f` |
| `0xb7493000`, `0xb767a800` (kind 2) | `47`, then `ff` from bank x 110 |

No `7d` (the shipped line's colour index) anywhere, and the rows are otherwise flat: these banks hold each *plane*'s
palette index (31 / 127 / 71 with the letterbox's white 255 kicking in mid-row), and a bank is 1664 x 1200 while our
drawing coordinates run to 864 x 600, so the scan's x, y may also be the wrong place in the bank (scale 2 would put the
line at bank x 150 and the sampled row at screen y 150). Either way the conclusion holds for what we tried: **the
record that the layer table + front/back byte gives us is not how the stock border line reaches the screen** - the
stock rect / line calls seen earlier carried a heap record near `0x62bd72d0`, not `0x62b77c74` and not the bank base.

Next discriminator (not run yet, the plan for it): watch the camera's own **line** port `0x610f73db`
(`GPI_DRAW_OSD_LINE`, `lab/osd.mjs` line 33) with the harness's `hits:` + `WARGS=1` on `out-head` in the state where the
line paints, and read the record value it passes (then `mem:` that struct: its first word is the buffer to draw on, and
`7d` should be found in it at the mapped x, y). The band must take its record the same way the line does - that table is
what `BANDTAB` should point at, and if it is heap-built the band must read the pointer at run time rather than hardcode
an address (a heap address is not stable across sessions).

## 2026-12-05, run22 (out-band10, branch watch inside the rectangle port): stock passes the record STRUCT

`/tmp/opencode/probe/emu22.py` watched the port's own branch pcs (`610f74e6, 610f74fc, 610f7502, 610f751b, 610f7528,
610f752d, 610f7535, 610f753d, 610f7546, 610f754f, 610f7556, 610f7564, 610f7583`, `WARGS=1`) on `out-band10`,
Border +3, shooting screen. Emulator only. 1206 hits, and every one of them belongs to **stock**'s drawing: the return
address (`mdr`) is `610f66df` (the shipped frame-lines' grid helper) on 400 of them and inside the port (`610f86b3`,
`610f7522`) on the rest - **none has an `mdr` at `bl_band`'s call sites, so in that run's state the band's code never
ran** (the token sequence differs from run8's, which did see our four calls: run8 opened the profile submenu with
`expect:p:82=03 menu`, this one did not). What the stock calls say:

- `a0 = 62b77c74` at the port's entry, every time - **the record STRUCT**, exactly the value the layer table
  `0x62b8f704` + `GBUF` gives us. So `dd2f83d`'s dereference (`mov (0,a0),d1`, pass the bank base `0xb7493000`) was
  wrong, and the "draw through the struct address wrote outside the screen" note in it was a misreading: reverted,
  `bl_band` passes the struct as stock does.
- `a1 = 37e` (w = 894), slots `(36,sp) = 62b77c74`, `(40,sp) = 37e` - the port copies its own arguments down into the
  `(36) / (40)` slots early (`610f74fc`), which is why re-arming `(8,sp)` per call was needed.
- `(96,sp) (100,sp) (104,sp) = 1e3 / ff / 1` on one draw and `40 / 34 / 1` on another: h, colour, layer, at the frame
  108 offsets we settled on; colour is `0xff` and `0x34` on these two, so the palette index the port accepts is not
  limited to the greys we probed.
- Branch counters, all 100 entries: `... 610f7535, 610f753d, 610f7546, 610f754d` then **`610f7556`** - the continue
  path - and **`610f754f` zero**: the silent-drop site is never reached by a working stock draw, and `610f7564` (the
  second-rect setup) only 6 times of 100.
- `84:62b8f70c 88:0` in the args dump: the caller's `(84,sp)` holds `BANDTAB + 8`, i.e. the layer table's row for
  layer 1 is read from the same table stock draws through, which is where the value comes from (analysis).

So: right record, right geometry, right slots, and the stock path is the one we already take - still nothing painted
by our four calls (run8 / run11). Next discriminator (`/tmp/opencode/probe/emu24.py`, `run25`, `out-band11`, run8's
token sequence so the band definitely runs): the same branch watch filtered to hits whose `mdr` is one of our call
sites - if our calls stop at `610f754f` (the drop) instead of `610f7556`, some check inside the port rejects them and
the slot dump will say which value it is.

## 2026-12-05, run25 + the port's own checks (out-band11): our calls are not rejected either

`/tmp/opencode/probe/emu25.py` (out-band11, run8's token sequence: `... expect:p:82=03 menu wait wait ...`, `WARGS=1`
+ `HITS=1`, watch = the port's pcs + `bl_band`). Emulator only.

- `bl_band` is entered 20 times with `d0 = 26` (Border +3, B = 26 px) - the band's code runs.
- The rectangle port is entered 255 times: 175 from stock (`mdr 610f66df`) and **20 from each of our four call
  sites** (`mdr 60fbd6ba / 6db / 707 / 724` - the return address is the call site + 7, which is why run22's filter,
  matching the call site itself, saw nothing and led me to think the band had not run).
- Counters: `610f751b` (the DMA-command helper call) 255, `610f7528` 255, `610f7556` 255, **`610f754f` 0**, `610f7564`
  9. So **every call, ours and stock's, passes the port's checks** and pushes a command; the failure is downstream,
  in which surface the command lands on (analysis).
- What the checks are, from the port's disassembly read in ARM order (objdump prints `source, destination`, our
  assembler takes `destination, source` - note this when re-reading): after the helper call `call 0x61292850,[a2,a3],8`
  at `0x610f751b` and the read-back `call 0x610f868c,[],16` at `0x610f7528` (whose `a0`, `a1` are `sp+46` and `sp+44`),
  the port requires `u64(46,sp) + x >= 0`, `+ w <= 1024`, `u64(44,sp) + y >= 0`, `+ h <= 768` or it drops the rect
  (`clr d0` and zeroes both slots). So `(44) / (46)` are the **record's origin offsets** the port fetches itself - not
  slots we fill.

Next step (`/tmp/opencode/probe/emu26.py` `run27` = band vs stock, same state, same `px:` points, plus `mem:` rows of
the six documented GUI banks; `/tmp/opencode/probe/emu27.py` `run28` = the record tables themselves): the emulator
guards its engine from the camera's **registry** records - `lab/osd.mjs:203..205` reads `u32[0x62B26528 + 8 i]` for
i < NRECORDS plus `KIND3_RECORD = 0x62B265C0`, and `lab/osd.mjs record()` unpacks each 16 B as base, kind, stride,
height, x, y, then `engine.guarded()` needs a guard whose stride matches and whose range covers the destination
(`dev/engine.mjs guarded()`). So the question is now whether the struct our band takes (the GUI layer table's
`0x62b77c74` / `84`) is one of the registry's records and which base / stride / height it names: if it names a surface
the live-view composition ignores, a correct fill is written and never shown - which is what all the probes so far say.

## 2026-12-05, two probe bugs found, and the call frames proved identical (`emu26.py` `run29`)

Emulator only, and two of my own harness bugs, which wasted the last three runs:

- `emu6.boot()` returns `(save-card path, stdout+stderr)`. `emu27.py` / `emu29.py` unpacked that the wrong way round,
  so every `mem:` / `px:` line was captured and then thrown away: run27's "REGISTRY [] / struct None" was my parser,
  not the camera. `mem:` prints two lines (`MEM addr n hex` then `MEMW addr words`); parse with `split(" ", 3)`.
- `eng:N` reads the emulator's engine debug window, which the harness clears after every frame (`lab/osd.mjs`
  `engine.clear()` at the end of each frame), so `cmds 0` at an arbitrary token moment proves nothing. Drop that verb.

`run29` (`/tmp/opencode/probe/emu28.py`, out-head vs out-band11, same state, six bank rows at y = 300 and `px:` points)
also settles which call form stock uses, decoded straight from the image with `lab/hle.mjs`'s own table (lines 49..57):
a long call is `0xdd` + imm32 (target = site + imm) + mask byte + extra byte, return = site + 7; a short call is
`0xcd` + imm16 signed + mask byte + extra byte, return = site + 5. Stock's rectangle-port call is at **`0x610f66da`**
(`cd 0c 0e f0 5c`): target `0x610f74e6`, mask `0xf0`, extra `0x5c` = **92**, return `0x610f66df` - which is the `mdr`
run22 saw. Our band build's four sites (`0x60fbd6b3 / d4 / 700 / 71d`) compile to `dd .. 00 f0 5c`: the same mask
`0xf0` and the same extra 92. **So the argument frame our band builds is byte-for-byte the shape stock's own frame-line
draw uses** - the slots the port reads at `(96) (100) (104)` cannot be off by a frame offset, and the hunt is now purely
about which surface the pushed command lands on. Next: `emu29.py` (three passes: dump the registry `0x62B26528` +
`KIND3_RECORD 0x62B265C0`, then the struct behind every registry entry, then, in the shooting state with Border +3
and the submenu closed, rows of every base those records name).

## 2026-12-05 (emulator only): the LINE port, the colour, and why the band build does not boot

Runs 43-50 (`/tmp/opencode/probe/emu43.py` .. `emu50.py`, `~/om3-work/out-head` as control). Status of every line:
emulator only, nothing camera-tested.

- run43 (`WARGS=1` watch on `bl_line = 0x610f73db`, 366 entries on out-head): the shipped border line enters the LINE
  port with `d0 = x` (50 or 850), `d1 = y`, `a1 = w = 0`, `a0` = the record STRUCT (`0x62b77c74` / `0x62b77c84`),
  `mdr 0x610f6645`; the caller's frame slots read at callee `(88) (92) (96)` = h, **colour index 125**, **plane 1**.
  Every entry's `mdr` is `0x610f6645`: all of them come from the grid helper `0x610f658a`'s own call at `0x610f6640`.
- run43/44 ground truth: the stock line's byte `0x7d` sits at bank x 50 / 75 / 76 on row 300 in **both** kind-2 banks
  `0xB7493000` and `0xB767A800`, so painting into those records is visible; the record addresses are the right target.
- run44/47 kill the colour guess: plane-1 palette `0x62b784bd` has index 125 = `0x11262626` (the semi-transparent dark
  grey of the shipped line) and index 13 = `0x1f15346c`, a blue, so the band's 13 / 7 were made up, not read. Plane 1's
  own candidates: white `0`, `6`; black `127` (plane 2, `0x62b77cbd`: white `0`, `13`, black `7` - hence the mistake).
- run45: the harness cannot paint for us - `lab.drawing_enter()` throws `outside a drawing() bracket: error log
  0x1c005002 from 0x60062531` while live view is alive, and a bare port call from the harness writes nothing (run44).
  Only the engine's own persistent exec ring shows what ran: `cmds:` (added to `session_ed1.mjs`, `DBG_EXEC_LOG 0x1000`,
  256 x 64 B rows: seq, source, n, result, command words; plus the error ring `0x100` / 64 rows). `eng:`'s window is
  cleared per frame, so `eng:` was useless; `cmds:` is the tool for "which surface did this command land on".
- run49 is the important one: **the current band build does not boot.** `UI_IN group 1: stopped at 0x60fbd691 (disasm
  0x50f9c671) fault=3` - `0x60fbd691` is `bl_band`'s `mov (a1),d1`, the cell read of the hardcoded `BANDTAB 0x62b8f704`
  row. Both that table and the STRUCTs run43 read (`0x62b77c74` / `84`) are heap: they hold what run43 saw on out-head,
  not on out-127. So a hardcoded heap address is not just fragile, it faults, and on a camera that is a crash. **No
  hardcoded heap address may stay in the patch.**
- run50 (both builds, `recs:` + `cmds:`) is the re-measure that tells us out-127's record addresses and what commands it
  did push, if any.
- Reading the grid helper's own head (`research/tools/dis.sh 0x610f658a 0x610f6660`): it takes the record list from
  **its own frame slot 16** (`mov (16,sp),a0`) and walks it with `mov (12,a0),a0`, testing `movhu (a0),d1 == -1` as the
  end; further down it builds a record address as `asl 3,d0` + a table base (`add 0x62f7...`-style immediate). That
  is where the valid record pointer lives - in the helper's frame, never in ours.
- **Conclusion / next step**: stop synthesising the band from `bl_tail`'s frame (no record context there: the RECT
  port's records and this heap read are both wrong by construction). The only proven paint path is stock's own call
  site: hook `0x610f6640` (`call 0x610f73db,[d2,d3,a2,a3],84`, return `0x610f6645` = the `mdr` every entry shows), do
  the stock call once, then - while `a0` still names a live record and plane 1 / colour slots are set - issue the band
  from there, with plane-1 white `0` / black `127` as the colour (probed, not yet confirmed to composite as solid).
  The band build's `bl_band` stays out of `bl_tail` until that site works.


## 2026-12-05 (emulator only): run50 / run51 - the record addresses are stable, the port call still refuses

- `recs:` on BOTH out-head and out-127: records `62b77c34 44 54 64 74 84 9c` - so the record STRUCTs `0x62b77c74` and
  `0x62b77c84` are the same in both builds; the layer TABLE `0x62b8f704` was not (run49's fault was reading it).
- run51: band with `a0 = 0x62b77c74` / `+0x10` and plane-1 white 0 / black 127 - the port's own writer (`0x60070b3e`)
  lands in MMIO, om-emu refuses, and the frame is then damaged (`stopped at 0x00008940 fault=3`). Five port-call shapes
  tried (runs 8, 11, 25, 48, 51): none paints, and each costs the emulator run. **Band PARKED in `bl_tail`; the dead
  `bl_band` (about 700 B) should be deleted - `.ext13` is at 81408 of 81920, only 512 B free.**
- Next, the only untried shape: hook stock's own LINE call `0x610f6640` (mask `0xf0`, extra 84, return `0x610f6645` =
  the `mdr` every stock entry shows) the way `bl_gv` hooks the four grid reads: `HOOKS` entry `.hook_blc` with stock's
  7 bytes in `build.py`, `.hook_blc 0x610f6640` in `editor.ld`, one `call bl_band,[d2,d3,a2,a3],84` in the section, and
  `bl_band` does the stock `call bl_line,[d2,d3,a2,a3],84` first, then the band with the helper's live record and plane
  (copy site slots `(88) (92) (96)` into our `(4) (8) (12)`; the record is site `(16)` = our `(100)` - no heap address).
  This is a new hook: `static:hook-list` will complain, so the PR body must name the site and the camera-harm read.

## 2026-12-05 (same day, session ended early): the `0x610f6640` hook was NOT built or measured

The owner's order of attempts changed during this round (a colour-only fallback, plus the COLOR 1-4 / FILM 1-20 editor
screens, replaced the band), and the session stopped before the build. **This round measured nothing: no build, no
emulator run, no `px:` sample, no screenshot, no test run.** `firmware/build.py`, `firmware/src/editor.ld` and
`firmware/src/editor.s` are unchanged from `d0f6c20`, so **the hook at `0x610f6640` is NOT wired anywhere**; the band
is still PARKED in `bl_tail` and the dead `bl_band` is still assembled in `.ext13` (the branch builds and boots as in
run51's re-check, unmodified). `~/om3-work/out-127` is still the run49 / run50 band build that does not boot; `~/om3-work
/out-head` is still the control, and no `px:` sample was taken against it today. The MMIO question stays OPEN: stock's
own entry and a band entry were never compared at the port's writer `0x60070b3e`, so "our arguments made a garbage
pointer" versus "om-emu does not map that surface" is still undecided - no `px:` sample changed, because none was taken.

What reading the emulator's own code settles (analysis only, no run, not a camera result):

- `call f,[regs],N` (`src/core/cpu.mjs` 239..256): the return address is written at the CALLER's `(0)` and the mask's
  registers just below it, only then `sp -= N`; so a callee's `(j)` is the caller's `(j - N)`. At an extra-84 entry
  `(88) (92) (96)` = the site's `(4) (8) (12)` (as run43 read), and inside such an entry `(84)` is the return address,
  `(68) (72) (76) (80)` hold the saved `a3 a2 d3 d2` that `ret [d2,d3,a2,a3],84` reads back (`cpu.mjs` 260..266), leaving
  `(0) .. (67)` as the only slots of our own.
- A hook that calls out with extra **0** (`call bl_band,[d2,d3,a2,a3],0` - still 7 bytes, `dd imm f0 00`, and `mx_photo`
  already uses extra 0 in shipped code) leaves `sp` exactly where stock's own call left it, so a `call bl_line,...,84`
  made from it hands the LINE port the same scratch slots `(36) (40) (44) (46) (60) (62) (64) (66)` stock's own call does.
  Every band shape tried so far nested inside our own extra-84 / extra-96 frame, which slides those slots 84 / 96 B into
  the live frames of the callers still on the stack: the likeliest cause of run51's damaged frame. In that shape our locals
  must be globals, not frame slots (the grid helper owns `(0) .. (N-1)`).
- The LINE port takes its record from ITS OWN slot `(36)`, not from the caller's `a0` register (`0x610f73dc`:
  `mov a0,(36,sp)` in objdump's dest,src order): so the record passed in `a0` was never the argument that matters, which
  fits runs 8 / 11 / 25 / 48 / 51 all behaving the same whatever `a0` held.
- `lab/osd.mjs` calls `GPI_DRAW_OSD_RECTANGLE` and `GPI_DRAW_OSD_LINE` identically (`d0 = x, d1 = y, a0 = record,
  a1 = w` plus the stack `h, colour, layer`), so whether the LINE port fills `w x h` at all is still unmeasured - worth
  one `linef:` probe before any new band code.

Next lead (2026-12-06): the live-view histogram's single-colour, semi-transparent background paints fine in live view -
trace how that background is drawn and consider using the same path for the border preview. Analysis only, unverified.
