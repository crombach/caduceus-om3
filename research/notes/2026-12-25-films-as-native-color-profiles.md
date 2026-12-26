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
| The RAW and JPEG edits' lists, made by the page's own code, with films 1 and 20 hidden | COLOR 1 to 4, then films 2 to 19. |
| Hide a film in Picture Mode Settings, power cycle, show it again | The lists skip it until it is shown. |
| Hide the film that is on | COLOR 1 comes on, as when stock hides COLOR 2. |
| Reset Shooting Settings | COLOR 1 comes on. Film edits, hidden films, and ART BKT ticks stay, as COLOR 2's do. |
| Initialize All Settings, then a power cycle | Films are as built, shown, and not in ART BKT. |
| ART BKT with COLOR 2 and films 19 and 20 | The shot's record holds each one's values. The menus count the same number of frames. |
| ART BKT with a film on that is ticked too | It is taken once. |
| ART BKT with 44 stock profiles and 20 films ticked | 48 frames, the camera's limit: COLOR 1, the 44, and three films. |
| Switch to video and back, pick and edit a film in video | As COLOR 2 and 3 do. |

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
  read and write them, so the camera saves them. After the values stand two flags per film, hidden and taken by ART BKT.
  20 films take 404 of 768 free bytes.
- **Shown or hidden.** 0x60400b6d gives the setting that shows or hides a profile. A shown film goes by Natural's (345), which
  is always on. A hidden film gets an id that reads 0.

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

### RAW and JPEG edits (#155)

om-emu cannot open these edits, so only a camera test can show them.

- **Camera, 2026-12-26: no films in RAW Data Edit**, on a version that added them to the page's rows 0x61582790 only.
- The page 0x612cca84 asks for the count and each value of its setting. They come from the validator records of 504
  (0x606195a0) and 505 (0x606195b4): 48 rows of 64 B and 48 values. `proto.py` now points both at copies with the 20 films
  added, as the crops do for 510 and 511. No new flash.
- Its filter 0x612cd0d4 then drops the hidden profiles. It keeps any profile that its table 0x61645af0 lacks.
- The row choice reads 504 at 0x612cc857 and 505 at 0x612cc8c9. Both get "COLOR 2" for a film.
- The '*' at 0x612ce106 goes to the COLORs' check for a film. That check compares the film's own values, not those of the
  profile that is on.
- 0x60402192 sets 504 and 505 to Natural when their profile is hidden. It runs when a custom mode is left (seen in om-emu)
  and when a profile is shown or hidden.

- **Camera, 2026-12-26, with the longer validator records:** the films are in RAW Data Edit's list, but the box that should
  name one is empty.
- Cause: the page looks its choice up in its rows with 0x611c7785. `row_label` answered there with a type 3 row and the
  100 x 76 picture of the Picture Mode list. These rows are type 12, with pictures 48 high (14575 to 14582, 134 to 154
  wide, dark edge). Reproduced in om-emu by calling 0x611c7785 with the page's rows.
- Now `row_label` leaves a table with other pictures to the stock code, which finds the film's own row. The films have
  pictures in the page's style there. An edited profile's rows (0x615829d0) have the ones with '*'.
- 0x6151c160 has two rows for each COLOR, without and with '*'. The films have two there too.
- The new pictures make the card code 134 KB larger. `check.py edit-lists` checks the rows.
- **Camera, 2026-12-26: the page's left column and the line above the strip name the film.** The strip of choices at the
  bottom shows COLOR 1 to 4, then unrelated icons for the films.
- Cause: 0x612cf3c4 looks each choice's picture up in a table of its own, 0x61647118 (49 x {picture mode, picture}). For a
  value that is not there it leaves the memory it was given as it is, so the picture is whatever number was there before.
- Both of the table's records (504 at 0x61647604, 505 at 0x616476ac) now point at a copy with the films' pictures of the
  Picture Mode list. `film_picture` gives an edited film its '*'. The strip draws up to 7 at once, so its length is no
  limit. `check.py edit-lists` runs the strip's code too.
- **Camera, 2026-12-26: the list, the strip, and the names in RAW Data Edit are right.** JPEG Edit offers neither COLOR 1 to 4
  nor the films, though setting 505 can hold them.
- **Camera, same version: a copy had COLOR 1's values and the source photo's film name.** Its maker notes hold 0 for all
  12 saturations and shading, and its text is the source's "FILM 5 ColorPlus 200". Another film had been picked.
- Cause of the values: 0x618e580d fills a developed copy's record from the edit's settings. At 0x618e5ebc it knows COLOR 1
  to 4 and takes COLOR 1's values for any other number. `edit_values` fills in the film's there.
- Cause of the name: the copy's EXIF fill does run 0x60457578, but 0x618e5780 then copies the source's description over it.
  `edit_text` writes the profile's again at 0x618e57c3. JPEG Edit's copies keep the source's.
- `check.py edit-develops` runs both. COLOR 2 through stock's own code proves the places of the values. Not on a camera yet.
- The same copy is 21:9 (maker note 0x1112 = 7 7), which this version does not offer. The likely source is setting 510, kept
  in the camera from a build with the crops. That is a guess.

**Open: a freeze and a list without films (camera, 2026-12-26, same version).**
- Playback was pressed a second or less after power-on, the first press on that version. The camera froze, and the power
  switch did nothing. The newest photo was a RAW+JPEG pair.
- After the battery was out, playback opened. RAW Data Edit had no films the first time, and had them the second time.
- `SDLOAD.TXT` has two starts of that version, complete at 2.3 and 2.0 s. The first waited 40 ms for the GUI. Which
  one froze is not known, as a start that freezes before about 4 s leaves no line.
- So the press came before the card code was in. That the switch-over during playback's opening is the cause is a guess.
  The loader waits for the shutter button and for the GUI task, not for playback's other tasks.
- om-emu goes through six timings of the press without a fault. It has one processor and no caches.
- The page makes its list anew at each opening (0x612cca1f), so a list kept from before the card code is not the reason.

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

**Camera, 2026-12-26: pass for photos as shot.** The detailed page names the film, and the RAW and the JPEG both hold the text.
The page with the details over the picture has no profile name, on stock either (om-emu).

### Showing and hiding profiles

Shooting Menu 1 > 2. Picture Mode/WB > Picture Mode Settings is a list of ticks for every picture mode. The films follow
Color Profile 1 to 4 there. The page's setting ids (0x6152999a) and labels (0x6156b5c0) are copied with 20 more rows.

A film's tick is a setting id that stock does not have, 0x2c00 on. `film_get`, `film_set`, `film_default`, and the two
steps of a setting's value (0x603f12bb, 0x603f140e) answer for it. After a change they call what stock calls for COLOR 2's
tick, 0x603f22cf and 0x603f2bb8, so the camera leaves a hidden film by itself. The RAW and JPEG edits' lists ask at
0x612cd139.

Initialize All Settings restores the films at 0x60bb5025.

### ART BKT

The films are in ART BKT Setting too, with ids 0x2c14 on, after the 48 stock rows (0x61529a18, labels 0x6156bca4).

The camera makes three lists of the ticked profiles. Each skips the profile that is on, and each gets the films at its end:

| List | Hook | Holds |
|---|---|---|
| 0x60560af1, the photo's record + 38252 | 0x60560d67 | Up to 48 entries of 44 bytes: the engine mode, the profile number, and every value |
| 0x60cc08c2, a menu's | 0x60cc0e8e | Running numbers, with the profile that is on |
| 0x60ceb96e, a menu's | 0x60cebea7 | Running numbers, without it |

- 0x60549980 copies entry k into the record's own fields before frame k is developed (analysis). These are the fields a
  single photo of a film fills, and those photos passed on a camera. So the photo's "FILM n" label should be right as well.
- 0x60560e9c writes the entry of COLOR 1 to 4. A check gives COLOR 2 a value of its own in each field and finds
  the film entries in the same layout.
- After its last tick (1476), stock does not advance the running number. A film's number comes from the list's length.
- om-emu goes through the frames but saves only the first, on stock too. The developed pictures need a camera.

**Conflict with #114.** The release leaves COLOR 1 to 4 out of ART BKT, because Film Grain with ART BKT restarted the camera.
This patch has no grain. A build with grain needs that settled before films can stay in the list.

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

Not reported or not tested: video, the RAW edit, C1 to C5, ART BKT, hiding, and the resets.

### Camera test of the version with the flashed part (2026-12-26)

- **Power cycle: pass.** An edited film stays on with its edit through repeated restarts.
- **No card: pass.** The camera starts with a film on. The profile's name is blank in the control panel, as the names are in
  the card part. The profile page opens.
- **Open bug: two restarts at one start.** It was the first start after a film was edited, in the first session after the
  flash. SDLOAD.TXT has no line for it. That line is written 2 s after the hooks go in, so no failed start got that far.
  The cause is not known. The same steps repeated gave no restart, nor did COLOR 1, an unedited film, or no card.
  SD card builds without this code have had rare restarts at start-up too, cause unknown
  ([two in a row](2026-12-19-half-press-restart-from-the-color-mix-page.md),
  [one after the card was written](2026-12-23-color-mix-wheel-as-one-picture.md)). That this is the same fault is a guess.

### Decision

**Go: build on the native number, not on a film layer over COLOR k.** #203 advised against a new picture mode value
because every reader of the mode would need a mapping. The converter removes that need for the engine, and the shared
lookups remove most of it for the menus.

Open:

1. **The restart at start-up** in the camera test of 2026-12-26, and the rest of that test.
2. **ART BKT.** The developed frames on a camera, and the grain conflict of #114.
3. **Lists at run time.** `proto.py` copies the eight lists and the edits' two value lists from the stock image when it builds. A patch must not hold stock
   data, so a shipping build has to copy them on the camera.
4. **RAW Data Edit's copies on a camera.** Their values and film name, after the fix.
5. **Maker notes.** A film's photo says COLOR 1 to other software. Its name is in ImageDescription only.
6. **Changed sets.** The camera's copy has one id for the whole set. Films that are loaded one at a time (#232) need an id each.
7. **The camera's memory of the films.** A different set, or the same one with changed values, replaces all edits.
8. **Our own features.** `xb_slot` accepts profile numbers 1 to 4, and `editor.s` finds the film through `LIDX`. Both need the
   number instead.
9. **Moving over.** Saved films, `EDITS.BIN`, custom modes, and COLOR values a film has overwritten.

### Code space

The card part is 289 KB in the section 6 extension, 0x60f49800 to 0x60f916b0. Pictures take about 280 KB of it. The
flashed part is in section 1's tail, before the loader.
