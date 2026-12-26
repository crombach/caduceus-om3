---
date: 2026-12-25
status: camera-tested
areas: [films, custom-modes]
branch: experiment/films-native-203
issues: [203, 155]
---

## Films as native COLOR profiles: the camera can store, save and recall a film itself

**A film can be COLOR number 5 to 24.** The camera then stores it, saves it to a custom mode, recalls it and restores it
at power-on with its own code. The camera's own pages edit and reset it. COLOR 1-4 keep their own values.

A throwaway patch of the stock 1.1 image with two films (picture modes 66 and 67, COLOR numbers 5 and 6) shows this
in om-emu. The patch holds none of our custom-mode repairs (`cm_*`, `rc_*`, `ss_*`). On an OM-3, photos and edits work with
a film on. A film does not survive a power cycle on the SD card build ("Camera result").

Rerun it with `python3 research/films-native/check.py OUT_DIR`. The patch is `research/films-native/proto.py` and
`film.s`.

### Results (om-emu)

| Check | Result |
|---|---|
| Pick the film | The current settings hold the film's 18 values. All 72 COLOR settings are unchanged. |
| Assign to C1, pick COLOR 1 in P, turn to C1, back to P | C1 has the film, P has COLOR 1. |
| The Color Vivid page and the name on the shooting screen, on COLOR 1 and each film | Drawn. |
| Creative Dial off COLOR and back, mode dial to A | The film comes back. |
| Power cycle | The film is still on. |
| Each of the two films: change a saturation, a shadow, and the shading. Hold OK on the tone page, then on the name. | Only that film's record changes. A reset gives the film's values as built, not COLOR 2's. All 72 COLOR settings are unchanged. |
| Stock firmware started on those settings | It starts and runs. The picture mode label is wrong (ART16) until another mode is picked (seen on a screenshot, not checked by the script). |
| Stock firmware turned to that C1 | It falls back to COLOR 4. All 72 COLOR settings are unchanged. |
| Control: the pick check on the stock image | Fails, as it must. |

### SD card test build

`research/films-native/card_build.py` makes card files for a camera that runs the SD card loader: stock 1.1 plus the two
films, with none of our other features. In om-emu, with the loader and these files (one run, not a committed check):

| Check | Result |
|---|---|
| Card code loads, pick the film, COLOR 1, the film | The film's values are in the current settings. The COLOR settings are unchanged. |
| Edit and reset the first film's rows | As in the table above. |
| Restart with the film on | The number reads 5 before the card code loads and after. The film's values are back after it. |
| The same restart without the card | Starts. Another COLOR can be picked. |
| The same, Creative Dial off COLOR | The COLOR number reads 0. |

An edit is lost at power-off: the records are in RAM.

On an OM-3 the first build loaded at each of its six starts in `SDLOAD.TXT`. Its Color Vivid page did not open, as the
wheel's branch was missing.

A camera that starts on COLOR 2 or 3 shows a blank name and an empty Color Vivid page until COLOR 1 is picked. The films
stand in the places of those two in this build only.

### How it works

- **Identity.** Setting 111 (picture mode) is not a number in the store. A converter turns it into engine mode 11 (COLOR)
  or 12 (MONO) plus a profile number. The rows are in the validator records at 0x6061912c, 20 bytes each: setting id,
  rows, values, size, row size (64). A film's row is `11, 0, n, 0`, and for 901 `11, n`.
- **Where films are added.** Not in those tables: each would have to be copied whole, about 14.6 KB for 20 films. Four
  stubs in the converters (0x604050be, 0x604050e5, 0x6040539a, 0x604053c8) answer for films from a 16-byte row and leave
  the rest to stock. They cover 111, 901 (the last COLOR), 504 (the RAW edit) and 505 (the JPEG edit). 504 and 505 have
  not been exercised.
- **Values.** The refresh 0x604032a4 jumps by picture mode through 0x605e0350 (modes 0..65). A film needs a longer table
  and one branch that loads its values and joins the COLOR branches at 0x60403c81.
- **Engine.** Key 38017 still reads 11, so its readers need no change. The profile number (key 63153, setting 903) reads
  5 or more. The capture's reader 0x604568fd gives an unknown number the same code as COLOR 1 (analysis).

### Picture Mode rows

**All films borrow COLOR 2's setting ids, and three small hooks send those ids to the film's own record.** The ids keep
their valid ranges, and the pages need no code of ours.

| Hook | Job |
|---|---|
| 0x603f0111 | The menus' read. Gives the film's value. |
| 0x603f011a | The menus' write. Changes the film's record, then runs the refresh. |
| 0x60b86e7f, the call in GetDefault | Gives the film's value as built. The held OK, the '*', and the "Reset [OK Hold]" guide use it. |

The engine reads through 0x603f34ec, not through these, so it is not affected.

Three pictures are chosen by the COLOR number, and know 1 to 4 only. Each needs a branch for films (`film.s`):

| Site | Picture | Without the branch |
|---|---|---|
| 0x60b1d0a9 | The Color Vivid page's wheel | The page never opens. |
| 0x60cce964 | A second picture of the same 13 bytes. Not seen on a screen yet. | COLOR 4's values |
| 0x61247500 | The '*' beside the profile's name on the shooting screen | A picture past the four COLORs' |

The names and icons on the other screens come from `{picture mode, id}` lists. The shooting screen shows no name without
an entry. The prototype changes the twelve lists that `proto.py` names. Two availability lists (0x605dfed4, 0x61645c50)
and the RAW edit's are left alone.

The pages look up the picture mode in these places. Each needs the films:

- The pickers' lists: 0x6154c2a8 (a pointer table, item 111's three lists are entries 2, 5 and 8), 0x6152f850 (setting
  901), and 0x61538464 (the control panel).
- The row list, a hash switch at 0x61533520 keyed by picture mode + 1, bound at 0x611bd87e.
- Two jump tables with the same bound: 0x6153346c (code 0x611bd9a4) and 0x61645990 (code 0x612cc942).
- The `{picture mode, setting id}` tables. COLOR 2's entry is 8 bytes after 0x61536454, 0x615363b4, 0x6153678c,
  0x6154cc60, 0x6154cc20, 0x6154cbc0, 0x615366ec, 0x6153674c, and 0x6154cb50.
- The held-OK reset table 0x61536324.
- The Highlight & Shadow page: 0x6129ba5c finds the ids in 0x615fe74c,
  `{picture mode, cursor id, shadow, highlight and midtone ids}` in 20-byte rows. Without an entry the page shows 0.
- The '*': 0x6129ba07, with one id table per COLOR (COLOR 2: 0x6037eca0).
- `cmp 55` / `cmp 56` pairs at 0x611d0e2e, 0x611d1872, 0x61234c9f, 0x61234cbc, 0x612ce11c, and 0x612cf5c0.

OK held on the Shading Effect row changes nothing, on a film and on stock COLOR 2.

Not covered: the White Balance row, INFO on the tone page, and `cmp` sites at 0x60bb4e60, 0x60bb5107, 0x60bb6831,
0x60c1be6f, and 0x612b052e. The two films stand in COLOR 2's and COLOR 3's places, so the picker still names them so.

Dead end: pointing the rows at the current settings. Setting 1016 (Shading) has no validator, so one step took it from
2 to 12.

### RAW Data Edit (#155, analysis)

- The edit's list 0x61582790 has the same 48 modes in the same order as setting 504's values, and 504 has the same kind
  of rows as 111. So films should appear beside COLOR 1-4 through rows and list entries, with no film logic of the
  edit's own.
- 0x60402192 sets 504 and 505 to 1 when the mode's availability setting is off. The lookup is 0x60400b6d, table
  0x605dfe04. A film needs an entry there.
- om-emu cannot open the edit. `research/films-native/settings_dump.py` compares two read-only USB dumps, taken before
  and after a pick. Not yet run on a camera.

### Our own features (analysis)

- `xb_slot` reads the profile in effect (key 63153) and accepts 1..4. With films that number names the film, so its
  seven callers in `xblock.s` need no guess about which film is on COLOR k. Whether the key holds the edited photo's
  profile during a RAW Data Edit is not shown.
- `editor.s` finds the film through `LIDX` in COLOR k's slot. Each of those reads needs the film from the number
  instead. They are not listed one by one yet.

### Camera result

The fixed SD card build on an OM-3, 2026-12-25:

- **Photos: pass.** One RAW+JPEG with each film and one with COLOR 1. Each file's maker notes hold that film's values, with
  the saturation edits made just before: 12 saturations, shading, sharpness, and contrast. The shading shows in the JPEGs.
- **Edits on the Color Vivid page: pass**, until power-off. They are then lost, as the records are in RAM.
- **Power cycle: fail.** The camera was switched off on the second film and came back on COLOR 4.

The power cycle fails because the stock firmware runs for 1.4 to 2.9 s before the card code is in. In om-emu, stock 1.1
started on a film's settings keeps number 6 while idle. A Creative Dial or mode dial event makes it 4, and loading the card
code afterwards does not bring the film back. With the converters patched from the start, the same events keep the film.
That the camera handles its dials in that time at power-on is a deduction.

So the four converter stubs have to be in the flashed loader, as the crops' start-up tables are. A firmware build that is
flashed whole does not have the problem. A custom mode holding a film has the same risk.

Not reported or not tested: video, the RAW edit, C1 to C5, ART BKT.

### Decision

**Go: build on the native number, not on a film layer over COLOR k.** #203 advised against a new picture mode value
because every reader of the mode would need a mapping. The converter removes that need for the engine.

Open, in the order they can stop the build:

1. **Films at power-on on the SD card build.** The converter stubs must be in the flashed loader, which means one new flash.
   The loader's section-1 tail has 968 bytes free.
2. **Saving a film's edits.** The records are in RAM. They need a place that survives power-off, and a custom mode
   keeps the film's number but not its edits. The block our films already use in the camera's memory
   ([f1](2026-11-13-films-in-camera-memory-step-1-f1.md)) is camera-tested.
3. **Code space.** The prototype takes 1.7 KB with two films: 716 bytes of code, 648 bytes for three longer jump tables,
   and 176 bytes per film. Twenty films would take about 5 KB. `.ext12` had 3,080 bytes free on 2026-12-22. #261
   leaves about 13 KB free in `.ext13`, which has room for all of it. The values as built are 72 of the 176 bytes. Whether they can come from the card's film files instead is not checked.
4. **Other screens.** Of the readers of setting 903, only the three pictures above depend on its value. A new screen that
   does would show in `readers.py 903`.
5. **Moving over.** Saved films, `EDITS.BIN`, custom modes and COLOR values a film has overwritten.
6. **ART BKT.** Its tables are 0x61529a18 and 0x60380070. Not traced further.
