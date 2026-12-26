---
date: 2026-12-25
status: emulator
areas: [films, custom-modes]
branch: experiment/films-native-203
issues: [203, 155]
---

## Films as native COLOR profiles: the camera can store, save and recall a film itself

**Films can be COLOR numbers 5 to 24.** The camera stores a film, saves it to a custom mode, recalls it, and restores it at
power-on with its own code. Its own pages list, edit, and reset films. COLOR 1-4 keep their own values.

A throwaway patch of the stock 1.1 image with 20 films (picture modes 66 to 85) shows this in om-emu. The patch holds none
of our custom-mode repairs (`cm_*`, `rc_*`, `ss_*`). **This version is not camera-tested.** An earlier one with two films
took correct photos on an OM-3 and lost its film at power-off ("Camera result").

Rerun it with `python3 research/films-native/check.py OUT_DIR`. The patch is `proto.py`, `film.s` (card part), `flashed.s`
(flashed part), and `pictures.py` in `research/films-native/`.

### Results (om-emu)

`check.py` passes all of these. The two controls, a pick and the photo labels on the stock image, fail as they must.

| Check | Result |
|---|---|
| Pick a film | The current settings hold its 18 values. All 72 COLOR settings are unchanged. |
| Walk the list from COLOR 4 up and from COLOR 1 down | All 20 films are there in order, each with its own values. |
| COLOR 2 and 4 hidden with the camera's own settings | They leave the list. The films stay. |
| Edit COLOR 2 | Only COLOR 2 changes. |
| Edit film 1 and film 20: a saturation, a shadow, the shading. Reset with OK held on the page and on the name | Only that film changes. A reset gives the film's built values. |
| Assign to C1, pick COLOR 1 in P, turn to C1 and back | C1 has the film, P has COLOR 1. |
| Creative Dial off COLOR and back, mode dial to A | The film comes back. |
| Power cycle, with and without an edit | The film is on with its edit. |
| Dials turned before the card code is in | The film stays. Without the flashed part the camera takes COLOR 4. |
| No card | The film stays on. Another COLOR and C1 can be picked. |
| A different set of films on the card | The camera's copy is made again as built. |
| Stock firmware started on those settings, or turned to that C1 | It runs, and falls back to a stock COLOR. The 72 COLOR settings are unchanged. |
| Photos on COLOR 1 and film 1, then playback with another film on | Each photo keeps its own label, also when stepping between the two. |
| A COLOR 2 photo in playback with a film on | "COLOR 2". |
| Films as the modes of the RAW and JPEG edits (504, 505) over a power cycle | Kept. |

Screenshots show the names, the "FILM n" pictures, and the '*' of an edited film in the list, on the shooting screen, and
on the control panel.

`card_build.py` makes the SD card files. With the real loader in om-emu the card code loads (301 KB), and an edit
survives a restart. The camera also starts without the card. Card code from other builds is refused, because the loader's
hook differs. These runs are not a committed check.

### How it works

- **Identity.** Setting 111 (picture mode) is not a number in the store. A converter turns it into engine mode 11 (COLOR)
  plus a profile number. Four stubs in the converters (0x604050be, 0x604050e5, 0x6040539a, 0x604053c8) answer for films and
  leave the rest to stock. They cover 111, 901 (the last COLOR), 504 (the RAW edit), and 505 (the JPEG edit).
- **Values.** The refresh 0x604032a4 fills the current settings by picture mode. `refresh_mode` loads a film's 18 values and
  joins the COLOR branches at 0x60403c81.
- **Engine.** Key 38017 still reads 11, so its readers need no change. The profile number (key 63153, setting 903) reads
  5 or more. The capture's reader 0x604568fd gives an unknown number the same code as COLOR 1 (analysis).
- **Storage.** The films' values are in the unused end of the camera's settings image, 0x62920700 + 0x3c100: a word that
  names the set, then 18 signed bytes per film. The camera's own `store_get` (0x60063380) and `store_set` (0x60063431)
  read and write them, so the camera saves them. 20 films take 364 of 768 free bytes.
- **Shown or hidden.** 0x60400b6d gives the setting that shows or hides a profile. A film goes by Natural's (345), which is
  always on.

The converters, the refresh, and that lookup run before the card code is in. They are in the flashed part, in section 1's
tail, with the loader after them.

### The camera's pages

**All films borrow COLOR 2's setting ids, and three hooks send those ids to the film's own values.** The ids keep their valid
ranges, and the pages need no code of ours.

| Hook | Job |
|---|---|
| 0x603f0111 | The menus' read. Gives the film's value. |
| 0x603f011a | The menus' write. Changes the film's value, then runs the refresh. |
| 0x60b86e7f, the call in GetDefault | Gives the film's built value. The held OK, the '*', and the "Reset [OK Hold]" guide use it. |

Code that only asks what a profile can do gets "COLOR 2" for a film. 24 reads of 111, 504, 505, and 901 use an alias id
that `film_get` answers (`KIND_READS`).

The menus look a picture mode up in `{picture mode, label or id}` tables through four shared routines. One hook in each
answers for films from COLOR 2's row, so no table is copied: 0x611c7738, 0x611c7751, 0x611c776b, and 0x611c7785.

The lists of profiles are the exception. Eight are copied with 20 more rows (`LISTS` in `proto.py`): the pickers', the
control panel's, the second screen's, and the RAW edit's two.

Names come from the text getter 0x610f56a6 and pictures from the lookup 0x610f5611. Three pictures are chosen by COLOR
number and know 1 to 4 only:

| Site | Picture | Without the branch |
|---|---|---|
| 0x60b1d0a9 | The Color Vivid page's wheel | The page never opens. |
| 0x60cce964 | A second picture of the same 13 bytes. Not seen on a screen yet. | COLOR 4's values |
| 0x61247500 | The '*' beside the profile's name on the shooting screen | A picture past the four COLORs' |

OK held on the Shading Effect row changes nothing, on a film and on stock COLOR 2.

Dead end: pointing the rows at the current settings. Setting 1016 (Shading) has no validator, so one step took it from
2 to 12.

### RAW and JPEG edits (#155, analysis)

om-emu cannot open these edits, so only a camera test can show them.

- The RAW edit's list 0x61582790 holds the films. Its filter 0x612cd0d4 keeps any profile that its table 0x61645af0 lacks.
- The row choice reads 504 at 0x612cc857 and 505 at 0x612cc8c9. Both get "COLOR 2" for a film.
- The '*' at 0x612ce106 goes to the COLORs' check for a film. That check compares the film's own values, not those of the
  profile that is on.
- 0x60402192 sets 504 and 505 to Natural when their profile is hidden. It runs when a custom mode is left (seen in om-emu)
  and when a profile is shown or hidden.

### Playback

A film's photo has COLOR 1's code in the camera's own tags, so playback cannot tell them apart. Three of the camera's test
photos show it: tag 0x520 of the maker notes is (9, 2) for COLOR 1 and for both films.

The fix is the release's way for #93, with a better source for the film:

| Hook | Job |
|---|---|
| 0x60457578 | Writes "FILM n Name" into ImageDescription as the camera fills a photo's EXIF. |
| 0x6111341e | Reads that text with the camera's own tag read 0x6042f92e as playback collects a photo's details. |
| 0x61152282 | Makes the label draw again between two photos with the same code. |

`film_picture` then answers the label pictures 15706 to 15709 with the photo's film, or with the camera's own COLOR picture.

**The film comes from the photo's own record, not from the setting.** The record that the EXIF is filled from holds the
engine mode at +37689 (11 = COLOR) and the profile number at +37719. For the ART BKT and RAW edit photos this should give the
film of that picture (analysis).

Photos taken on a film before this fix still read "COLOR 1".

### Showing and hiding profiles

Shooting Menu 1 > 2. Picture Mode/WB > Picture Mode Settings is a list of ticks for every picture mode. Color Profile 1 to 4
are its last rows (seen in om-emu). The ticks are settings 1072 to 1075 for COLOR 1 to 4. Films are not in the list.

### ART BKT (analysis, one step not found)

- A profile's tick is an ordinary setting: 1047 to 1050 for COLOR 1 to 4, 1051 to 1054 for MONO 1 to 4. ART BKT itself is 404.
- The page draws from the 48 setting ids at 0x61529a18.
- Two builders read the ticks with 0x60419315: 0x60cc08c2 and 0x60ceb96e. Each skips the profile that is on.
- The builders store running numbers 1, 2, 3, not picture modes. 0x60ceb96e also stores the count at 0x60366ec6.
- 0x60cc077a (`[RecView]getPicBkt` in its log text) hands out the next number for the review of the shots.
- `CmpERaw_EditRawComponent` develops each frame through `EditRaw::startArtBktEdit` (0x60b96f45).
- **Not found:** the code that turns number k into the k-th ticked profile. Films need it as well as ticks and rows.
- Dead ends: tables that pair a tick with a picture mode, and compares with the tick ids. The ids in 0x618231f3 are log codes.
- Next: read the RAW edit's settings over USB on a camera while it develops a bracket.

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
because every reader of the mode would need a mapping. The converter removes that need for the engine, and the shared
lookups remove most of it for the menus.

Open:

1. **Camera test of this version.** It needs one flash, as the loader moves behind the films' flashed part.
2. **ART BKT.** Films are not offered there. See above for the step to find.
3. **Lists at run time.** `proto.py` copies the eight lists from the stock image when it builds. A patch must not hold stock
   data, so a shipping build has to copy them on the camera.
4. **Playback on a camera.** The labels are seen in om-emu only. RAW photos and edited copies are not checked.
5. **Hiding.** Films need show settings of their own and rows in Picture Mode Settings.
6. **Changed sets.** The camera's copy has one id for the whole set. Films that are loaded one at a time (#232) need an id each.
   The menu's own Reset of all settings is not checked.
7. **Not traced.** The White Balance row, INFO on the tone page, and `cmp` sites at 0x60bb4e60, 0x60bb5107, 0x60bb6831, and
   0x60c1be6f.
8. **Our own features.** `xb_slot` accepts profile numbers 1 to 4, and `editor.s` finds the film through `LIDX`. Both need the
   number instead.
9. **Moving over.** Saved films, `EDITS.BIN`, custom modes, and COLOR values a film has overwritten.

### Code space

The card part is 288 KB in the section 6 extension, 0x60f49800 to 0x60f90468. Pictures take about 280 KB of it. The
flashed part is in section 1's tail, before the loader.
