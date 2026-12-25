---
date: 2026-12-25
status: emulator
areas: [shading, code-space]
branch: feature/border-aspect-214-3b
issues: [22, 214]
---

## Our own Shading pass and the dead code in GUIDES.BIN removed

- **Shading pass:** gentler Shading s1 (#22) had been switched off (`XB_SH` 0) since 2026-11-18, and the camera's own Shading
  was used. The pass, its model, its log line and its two tests are gone. The Shading row and the camera's Shading stay.
- **To get it back:** the last commit on `main` with it is `cb453f3629abe20629bd08bb6bf7f5239cef2ba0`.
  - [`firmware/src/shading.s`](https://github.com/androidfanman/caduceus-om3/blob/cb453f3629abe20629bd08bb6bf7f5239cef2ba0/firmware/src/shading.s): `vg_run`, the pass.
  - [`firmware/shading.py`](https://github.com/androidfanman/caduceus-om3/blob/cb453f3629abe20629bd08bb6bf7f5239cef2ba0/firmware/shading.py): the exact model and the mask table.
  - [`research/shading/emu_check.py`](https://github.com/androidfanman/caduceus-om3/blob/cb453f3629abe20629bd08bb6bf7f5239cef2ba0/research/shading/emu_check.py): the bit-exact check.
  - [`firmware/src/xblock.s`](https://github.com/androidfanman/caduceus-om3/blob/cb453f3629abe20629bd08bb6bf7f5239cef2ba0/firmware/src/xblock.s): the `XB_SH` blocks and `xb_sh`. `firmware/build.py`
    (`vg_tab.inc`, `VG_*`), `editor.s` (the include and the `shading:` log line), `keys.inc` (`KEY_SHADING` 0xf7c9) and
    `tools/test/emu_test.py` (`shading-matches-the-model`, `shading-taken-over-at-a-still`) have the rest.
  - `cr_bdc` has changed since: it takes the photo's job in `a1`, so `xb_gs` has to pass it to `vg_run` as to `bd_run`.
  - How it worked: [s1](2026-11-18-gentler-shading-s1-our-own-vignette-on-stills.md).
- **Switched-off code no longer in `GUIDES.BIN`:** the Art Effect path (`XB_ART` 0), `xb_own` (`XB_OWNOFF` 0) and the
  fast-grain logger's helpers and data (`XB_LOG` 0). Their source stays behind those switches.
- **Space:** SPACE PENDING.
- **Tests:** TESTS PENDING.
