---
date: 2026-12-25
status: emulator
areas: [films, custom-modes]
branch: experiment/films-native-203
issues: [203, 155]
---

## Films as native COLOR profiles: the camera can store, save and recall a film itself (emulator only)

**A film can be COLOR number 5 to 24.** The camera then stores it, saves it to a custom mode, recalls it and restores it
at power-on with its own code. COLOR 1-4 keep their own values. A throwaway patch of the stock 1.1 image with one film
(picture mode 66, COLOR number 5) shows this in om-emu. The patch holds none of our custom-mode repairs (`cm_*`, `rc_*`,
`ss_*`). Nothing here has run on a camera.

Rerun it with `python3 research/films-native/check.py OUT_DIR`. The patch is `research/films-native/proto.py`.

### Results (om-emu)

| Check | Result |
|---|---|
| Pick the film | The current settings hold the film's 18 values. All 72 COLOR settings are unchanged. |
| Assign to C1, pick COLOR 1 in P, turn to C1, back to P | C1 has the film, P has COLOR 1. |
| Creative Dial off COLOR and back, mode dial to A | The film comes back. |
| Power cycle | The film is still on. |
| Stock firmware started on those settings | It starts and runs. The picture mode label is wrong (ART16) until another mode is picked. |
| Stock firmware turned to that C1 | It falls back to COLOR 4. All 72 COLOR settings are unchanged. |
| Control: the pick check on the stock image | Fails, as it must. |

The two stock checks also stand for the SD card build before its card code loads, and for that build with no card. That
is a deduction. The loader itself was not run.

### How it works

- **Identity.** Setting 111 (picture mode) is not a number in the store. A converter turns it into engine mode 11 (COLOR)
  or 12 (MONO) plus a profile number. The rows are in the validator records at 0x6061912c, 20 bytes each: setting id,
  rows, values, size, row size (64). A film is one more row, `11, 0, n, 0`, and one more value.
- **Which records.** 111 (record 31, rows 0x606069ec, values 0x60600e9c), 901, the last COLOR (record 98, rows
  0x6060edac, values 0x606016d8), 504, the RAW edit (record 57), and 505, the JPEG edit (record 58).
- **Values.** The refresh 0x604032a4 jumps by picture mode through 0x605e0350 (modes 0..65). A film needs a longer table
  and one branch that loads its values and joins the COLOR branches at 0x60403c81.
- **Engine.** Key 38017 still reads 11, so its readers need no change. The profile number (key 63153, setting 903) reads
  5 or more. The capture's reader 0x604568fd gives an unknown number the same code as COLOR 1 (analysis).

### Picture Mode rows (partly shown)

- The row list is a hash switch at 0x61533520, keyed by picture mode + 1, bound at 0x611bd87e. Without an entry the film
  gets the Art Filter's rows. With one it gets all of COLOR's.
- Two more jump tables have the same bound: 0x6153346c (code 0x611bd9a4) and 0x61645990 (code 0x612cc942).
- Contrast, Sharpness and Shading find their setting in `{picture mode, setting id}` tables: 0x61536434, 0x61536394,
  0x6153676c, and for the '*' 0x6154cc40, 0x6154cc00, 0x6154cba0. The film's Shading and Sharpness showed its values.
- **Dead end: pointing these rows at the current settings.** Setting 1016 (Shading) has no validator, so one step took
  it from 2 to 12.
- **Not solved:** the saturation and Highlight & Shadow pages wrote into COLOR 2, the profile the film stood in for.
- The '*' comes from 0x6129ba07, a table per COLOR. A changed COLOR setting refreshes only if that COLOR is on
  (0x60400fdb and its siblings). A film needs its own of each.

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

### Decision

**Go: build on the native number, not on a film layer over COLOR k.** #203 advised against a new picture mode value
because every reader of the mode would need a mapping. The converter removes that need for the engine.

Open, in the order they can stop the build:

1. **Where a film's edits live.** The rows need setting ids with validators. Likely our own ids, answered by our getter
   and setter.
2. **Code space.** Full rows for 20 films in 111, 901, 504 and 505 take about 14.6 KB. `.ext12` had about 3 KB free when
   last recorded. Answering films inside the four converters (0x604050be, 0x604050e5, 0x6040539a, 0x604053c8) would
   avoid the rows.
3. **A real photo.** Live view, capture and development with a number above 4 need a camera test.
4. **Other screens.** The picture service 0x60b1d08d draws nothing for a number above 4, and 0x60cce94e treats it as
   COLOR 4.
5. **Moving over.** Saved films, `EDITS.BIN`, custom modes and COLOR values a film has overwritten.
6. **ART BKT.** Its tables are 0x61529a18 and 0x60380070. Not traced further.
