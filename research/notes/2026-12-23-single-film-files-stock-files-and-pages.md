---
date: 2026-12-23
status: emulator
areas: [films, menus, code-space]
branch: experiment/film-files
issues: [232]
---

## Single film files: the camera's own file list, menu list and confirmation page work for us (emulator only)
Research for loading and saving one film at a time from `OM3MOD/FILMS/`. The plan is in issue 232. The probes and how
to run them are in [`research/film-files/`](../film-files/README.md).

**Files** (`files-probe.patch`, FAT32 card, run from the first half-press):
- The stock find routines list `C:\OM3MOD\FILMS\*.FLM`. The match ignores case, and other extensions are left out.
- The list shows long names, but the camera opens and creates only 8.3 names. A long name fails with or without
  spaces. Its short alias (`KODAKP~1.FLM`) opens, but the find record does not hold the alias.
- macOS `._` files match the pattern too, so the loader has to skip them.
- Making a folder and deleting a file work.
- Not checked: exFAT, a full folder, the time it takes on a camera.

**Pages** (`pages-probe.patch`): INFO in Picture Mode opens a list of ten names, and OK on a name opens a question.
- A page is a set of GUI variables and a panel. Write the variables with 0x610cd5c4, then show the panel with
  0x61296e8e. Write them again with a1 = 1 to update the page on the screen.
- Picture Mode's event handler still gets the keys while the page is open. The probe takes events 0x9004 to 0x903f there
  and returns d0 = 0, so Picture Mode does nothing with them. Panel 500 brings Picture Mode back.
- Seen working: scrolling past the seventh row, OK, Cancel back to the list, MENU back to Picture Mode, and the arrow
  keys there afterwards. A half-press closes the page to live view, and the probe's "open" flag stays set: a real
  version clears it when the GUI state changes.
- The gray "My" at the top right of the list is still there. Which field hides it is not known.
- Not checked: a camera, the viewfinder's layout, the dials, touch, the 30 s idle close.

**Panel 387, the confirmation page.** Card Formatting opens it, and its class (0x611eeb32) serves 67 screens from the
table at 0x61562fa0. Its title is orange. Variables:

| Variable | Bytes | Fields |
|---|---|---|
| 200 | 512 | The title and the footer. +0 = 4, +4 the title's string id, +6 = 2 (orange). |
| 206 | 376 | +0 = 4, +4 the help text's string id, +6 = 2 (orange), all 0 but +6 for none. Choices at +124 and +248: +0 = 4, +4 the string id, +6 = 1. Their states at +372 and +374: 0x0501 the cursor, 0x0b02 the others. |

**Panel 330, the menu list,** as Button Settings. Seven rows. Variables:

| Variable | Bytes | Fields |
|---|---|---|
| 200 | 512 | As above, +6 = 6 (gray title). |
| 190 | 1932 | +0 = 1. Row names at +4 + 124 x row: +0 = 4, +4 the string id, +6 = 1. Values on the right at +872 + 124 x row, the same fields. Row states at +1910 + 2 x row, as in 206. |
| 187, 283 | 248, 124 | All zero. |

The other fields the pages need are in `dlgprobe.s`. The text goes through the string getter 0x610f56a6, so `st_get`
can answer our own ids. A string may hold a line break and the camera's own signs (`@A002@` is the warning sign).

**Code space:** `.ext15` has 448 bytes free on `main` (02f1feab), and neither probe fits there. It has 11 KB free on
`feature/photo-perf` (92cfdac0, PR 227), where both were built. The loader needs that space or another place.

Builds on 92cfdac0: files probe 516e3242..., pages probe 69246411... (package sha256).
