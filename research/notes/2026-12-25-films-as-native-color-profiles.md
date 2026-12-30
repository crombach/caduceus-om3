---
date: 2026-12-25
status: emulator
areas: [films, custom-modes]
branch: experiment/films-native-203
issues: [203, 155]
---

## Films as native COLOR profiles

**Films can be COLOR numbers 5 to 24.** The camera stores a film, saves it to a custom mode, recalls it, and restores it at
power-on with its own code. Its own pages list, edit, and reset films. COLOR 1-4 keep their own values.

A throwaway patch of the stock 1.1 image with 20 films (picture modes 66 to 85) shows this in om-emu. The patch holds none
of our custom-mode repairs (`cm_*`, `rc_*`, `ss_*`). Camera-tested for photos, restarts, no card, and RAW Data Edit's lists, names, and Custom 1 and 2 (see below). ART BKT, hiding, a film's reset and video were camera-tested later (below). Not yet camera-tested: Reset Shooting
Settings and Initialize All Settings. An earlier one with two films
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
| Hide a film in Picture Mode Settings, power cycle, show it again | The lists skip it until it is shown. Passed (camera, 2026-12-28). |
| Hide the film that is on | COLOR 1 comes on, as when stock hides COLOR 2. Passed (camera, 2026-12-28). |
| Reset Shooting Settings | COLOR 1 comes on. Film edits, hidden films, and ART BKT ticks stay, as COLOR 2's do. |
| Initialize All Settings, then a power cycle | Films are as built, shown, and not in ART BKT. |
| ART BKT with COLOR 2 and films 19 and 20 | The shot's record holds each one's values. The menus count the same number of frames. |
| ART BKT with a film on that is ticked too | It is taken once. |
| ART BKT with 44 stock profiles and 20 films ticked | 48 frames, the camera's limit: COLOR 1, the 44, and three films. |
| Switch to video with an edited film on, take a clip, and switch back | The photo film and its edit stay (camera, 2026-12-28, on a video preset). With Same as photo, video lists COLOR 1 to 4 only. |

Screenshots show the names, the "FILM n" pictures, and the '*' of an edited film in the list, on the shooting screen, and
on the control panel.

`card_build.py` makes the SD card files. `load_check.py` starts them in om-emu with the real loader. The card code loads, an
edit survives a restart, and the camera also starts without the card. Card code from other builds is refused, because the
loader's hook differs. `photo_check.py` prints what the camera wrote into a JPEG about its profile.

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

**All films borrow COLOR 1's setting ids (COLOR 2's until 2026-12-29, see below), and three hooks send those ids to the film's own values.** The ids keep their valid
ranges, and the pages need no code of ours.

| Hook | Job |
|---|---|
| 0x603f0111 | The menus' read. Gives the film's value. |
| 0x603f011a | The menus' write. Changes the film's value, then runs the refresh. |
| 0x60b86e7f, the call in GetDefault | Gives the film's built value. The held OK, the '*', and the "Reset [OK Hold]" guide use it. |

Code that only asks what a profile can do gets "COLOR 1" for a film. 24 reads of 111, 504, 505, and 901 use an alias id
that `film_get` answers (`KIND_READS`).

The menus look a picture mode up in `{picture mode, label or id}` tables through four shared routines. One hook in each
answers for films from COLOR 1's row, so no table is copied: 0x611c7738, 0x611c7751, 0x611c776b, and 0x611c7785.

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
- The row choice reads 504 at 0x612cc857 and 505 at 0x612cc8c9. Both get "COLOR 1" for a film.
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
  `edit_profile` keeps the profile at 0x618e60c6, the end of 0x618e580d, and `edit_text` writes its name at 0x618e57c3,
  after that copy. JPEG Edit's copies keep the source's.
- `check.py edit-develops` runs both. COLOR 2 through stock's own code proves the places of the values.
- **Camera, 2026-12-28, the build with both hooks (rebased onto `main` at 21311e1b, card files the same as 57e79a27's):**
  a RAW+JPEG on FILM 1 is tagged "FILM 1 Portra 400" with its values. Opening RAW Data Edit > Custom 1 on that RAW
  restarts the camera, three times out of four. `SDLOAD.TXT` shows the card code in at every start. Once, with no
  restart, the strip had no films.
- **Camera, same day, the same build without `edit_values` and `edit_text`:** no restart in Custom 1 or Custom 2, and
  the films are in the strip. So one of the two hooks causes it. Reading both against stock finds no fault: no stock
  branch lands inside the bytes they replace, and the shadows, highlights, and midtones go where stock's pointers point.
- **Cause (found by reading, then camera-tested):** `edit_text` was at 0x618e57c3 and went back to 0x618e57c7. Its own 5-byte
  jump covers 0x618e57c3..0x618e57c7, so the camera ran the jump's last byte as code. `check.py edit-develops` stopped at
  0x618e57c7 and never ran it. The check now runs on to stock's next step. With the fix (`cmp 7,d0` in our code), RAW Data
  Edit opens and saves in Custom 1 and Custom 2 (camera, 2026-12-28).
- **Camera, same day: a Custom 2 copy on FILM 9 has FILM 9's values but the name "FILM 1 Portra 400".** `edit_text` skipped
  kinds 6 and 7. With them in, the name was still FILM 1 (camera). Cause: the record is made at 0x618e4793 (0x618e57c3 is
  inside it), and 0x618e4b39 fills its profile number from the camera's own profile (key 63153, place 0). The edit's
  settings fill it again later, in 0x618e580d (called at 0x618e4df6). Custom 1 named the right film only because it matched
  the camera's. `edit_text` moved to the end of 0x618e580d, at 0x618e60c6, and 0x618e57c3 was stock again.
- **Camera, same day, that build: Custom 2 on FILM 9 and Custom 1 on FILM 10 both give copies named "FILM 1".** The name
  written at 0x618e60c6 comes before 0x618e5780, which puts the source's description back. The emulator check started at
  0x618e60c6 and stopped at the ret, so it never ran 0x618e5780.
- Fix: `edit_profile` at 0x618e60c6 keeps the fill's profile in `EDIT_COLOR`. `edit_text` at 0x618e57c3
  writes that profile's name, and clears `EDIT_COLOR` for the next copy. Neither reads +37719 at 0x618e57c3, because by then
  it can hold a profile other than the edit's (camera). `check.py edit-develops` runs the two in turn, with the source's
  text and profile put back in the record between them. The check fails on the build before the fix.
- **Camera, same day, that build: Custom 1 on FILM 10 is named FILM 10. Custom 2 on FILM 9 has FILM 9's values but the
  source's "FILM 1 Portra 400".** `edit_text` skipped kind 2, taken for JPEG Edit. Custom 2 is kind 2, which explains each
  earlier Custom 2 result too. `edit_text` now gives every copy the fill made its profile's text, whatever its kind: a film's name, else empty. A copy made without the
  fill keeps the source's text, as `EDIT_COLOR` is unset. JPEG Edit's copy keeps the source's film (camera).
- **Camera, 2026-12-28, the build with that fix (CADUCEUS sha256 `22ad626caaa6a679`): passed.** Custom 2 on FILM 9 and Custom 1 on
  FILM 10 each name their own film in playback, and JPEG Edit's copy keeps the source's. No restarts.
- **Camera, same day, same build:** a film's RAW edited with COLOR 2 gives a copy that says COLOR 2.
- **Camera, same day, same build:** a film hidden in Picture Mode Settings is gone from the picker and from RAW Data Edit.
- **Camera, same day, same build:** a film on C1 and COLOR 1 on P each stay when turning to C1 and back. ART BKT with COLOR 2
  and films takes a picture for each, but playback names only COLOR 2's: the films' pictures carry no film name.
- **Cause (camera, 2026-12-28, a debug build that logged each call of 0x60457578):** one ART BKT shot of COLOR 1 with COLOR 2,
  FILM 1, and FILM 6 ticked called the EXIF fill once: record 0xb5adf700, mode 11, COLOR 1. The fill is 0x60456793, called
  from 0x60454b7c. The burst loop at 0x60548c9d then copies frame k's profile into the same record (0x6054994d, a0 =
  record, d0 = k) and saves each frame from it, so every frame keeps frame 0's text. The frames' tags: text empty,
  maker-note mode 0 for the films, their saturations right, and shadows, highlights, and midtones 0.
- Fix (emulator only): `bracket_text` at 0x60548ca2, right after that copy, writes frame k's text into the record. om-emu
  does not reach the burst loop, so `edit-develops` calls the hook directly.
  0x6054994d's other caller, 0x60549920, copies the whole record for a frame first. It is not the path these frames took.
- **Camera, same day, that fix:** the film frames' text is "FILM 1 Portra 400" and "FILM 6 Ektar 100". Playback still names
  no film on them: their maker-note mode (0x520) is 0, not COLOR 1's 9 as on a single film photo, so the camera draws no
  COLOR label for `film_picture` to replace. A COLOR 2 entry in stock's own layout (0x60560e9c) holds the same fields as a
  film's, so the code comes from the profile number later.
- Where: the maker-note table 0x6062c4c8 puts tag 0x520 at +5576 of the record, two halves. The EXIF fill sets the first
  from the COLOR number at 0x604568fb: 2, 3, 4 give 10, 11, 17, and any other number 9. So a single film photo has COLOR 1's
  code. ART BKT's 0x60549a78, after each frame's copy, does the same at 0x60549b1c, but gives only 1 to 4 a code. Any other
  number is logged and gets 0 (0x60549b45).
- Fix: `bracket_code` at 0x60549b45 gives a film's frame 9, as the EXIF fill gives a single film photo.
- **Camera, same day, that build: passed.** ART BKT of COLOR 1 with COLOR 2, FILM 1, and FILM 6: playback names each frame,
  FILM 1 and FILM 6 on the films'. Their tags: text "FILM 1 Portra 400" and "FILM 6 Ektar 100", maker-note mode (9, 2),
  their saturations.
- Every ART BKT frame's maker notes hold 0 for shading, highlights, shadows, and midtones. A single FILM 1 photo holds
  (2, -1, 2). Stock does the same with its own COLOR 2: the same day, a RAW Data Edit copy with COLOR 2 holds (3, -3, 0),
  and each of the four ART BKT frames of COLOR 2 holds (0, 0, 0) (camera). So it is the camera's way, not the films'.
  Whether the frames are developed with those values is not known.
- **Follow-up, decided 2026-12-28:** playback should name a photo's profile in words, not as a picture: "Portra 400" for a
  film, and the name a COLOR 1 to 4 profile had when the photo was taken (#196 lets those be renamed). So a COLOR 1 to 4
  photo needs its name written into it at the shot, as a film's is. Whether a stock text routine fits playback's label is
  not yet checked (`docs/DESIGN.md`).
  Each photo carries both the profile's number and its name, "FILM 1 Portra 400" or "COLOR 2 <its name>", as films' do
  now. Playback shows the name, or the number when the photo has no name. Decided the same day: the name also goes alone
  into a field of its own, UserComment, which `main`'s film-name hook (0x60457578) already writes.
- The same copy is 21:9 (maker note 0x1112 = 7 7), which this version does not offer. The likely source is setting 510, kept
  in the camera from a build with the crops. That is a guess.

**Fixed (camera, 2026-12-29): video live view froze with a film on (camera, 2026-12-28).**
- With a film on, edited or not, switching to video freezes the picture. The overlay keeps updating. Back to photo
  brings the picture back at once. Pressing record in video then locks the camera until the battery is out. COLOR 2
  works in video. The switch looks unfinished: the photo live view stays, maybe with the video overlay.
- Guess: a reader of the profile number (key 63153) on video's start knows only 1 to 4, as ART BKT's did.
- Not it: 0x6043c0e6 maps the record's number (+37719) 1 to 4 to a code (9, 10, 11, 17), and for 5 and up writes 0 and
  logs error 0x04018001. Test build fn-fix8 hooked it at 0x6043c13f (`record_code`): a film gets COLOR 1's code there,
  and RAM at 0x60facb68 counts the films seen. Camera: still frozen, count 0 after video (read over USB, with the hook's
  jmp in place). Video does not come this way.
- Not it alone: 0x603e762c fills the record's mode and number (number at 0x603e7e1a). It runs for photos too (om-emu,
  once per S2 with a film on), so photos with films pass through it.
- Not it alone: the store value of key 63153 is at 0x62959978, byte 0 (om-emu and camera agree: 5 for FILM 1). Poked to
  2 over USB with a film on, video still froze (camera, twice). Whether the switch sets it back to 5 is not read yet.
- Store addresses (om-emu, a FILM 1 and a COLOR 2 dump compared; the camera read the same values): picture mode at
  0x629548b8 (66 for FILM 1, 55 for COLOR 2). The COLOR number at 0x62959978, 0x62953880 (the last COLOR picked), and
  0x629596fb (a byte), 5 for FILM 1 and 2 for COLOR 2.
- Camera, 2026-12-29, USB pokes with FILM 1 on: the picture mode alone to 55, still frozen. It stayed 55 over the
  switch. Then all three COLOR numbers to 2 as well: **video started**, and stayed so. So video's start reads the
  films' numbers, and 0x62953880 or 0x629596fb is among what it reads.
- Camera, same day, after a power cycle (FILM 1 back, all at 66 and 5): only 0x62953880 poked to 2. **Video started.**
  So video's start reads the last COLOR picked (0x62953880, setting word 1111), and stalls on a number above 4.
- Debug build fn-dbg1 logged every caller of the stored-set and current reads of 1111 (camera, 2026-12-29). At the
  switch only the settings bookkeeping read it: the combined-setting builder (0x603f2132), the save loop (0x60404b16)
  and the load loop (0x60404a5f). In video, the current 1111 was 5 and word 2149 was 66.
- Cause: entering video saves photo's settings and loads video's (list 0x605efd30). Both lists keep 1111 in the same
  stored slot, so video loads the film's number, and its start stalls on it.
- First fix (`video_load` on video's list 0x605efd30 only, `video_save` putting the film back on leaving): passed om-emu,
  failed on the camera (2026-12-29). Video still froze, with 1111 = 5 in video, and starting the camera in video gave a
  black screen until the battery came out. The camera's video loads the list of shooting mode 90 (setting 26 read over
  USB). om-emu's uses 76, and a start in video loads 77 first. Each list holds 1111.
- Fix (`video_load`, at the load of any list): for the video shooting modes (76, 77, 89, 90, stock's own test) a film's
  number becomes COLOR 2 (COLOR 1 since 07e13b68, below). For any other mode, while the picture mode (word 2149, one for all modes) is a film, the load
  gives the film's number, whatever the slot holds. No save hook. om-emu: `check.py video video-keeps-film video-color-2 video-start`
  pass, and `video-keeps-film` and `video-start` fail without the hook. Modes 89 and 90
  are not reachable in om-emu (the camera, which uses 90, passed: below).
- The `record_code` hook (0x6043c13f) and the logger are gone.
- Camera, 2026-12-29, build 291c57af: the photo to video switch works with FILM 1 on (no freeze). Starting the
  camera in video with FILM 1 on still gives a black screen until the battery comes out. USB does not reach it.
- Why start-up differs: on the SD card build our code goes in 1 to 2 s after power-on
  ([SD loader](2026-12-12-sd-card-v0-41-from-the-card-sl2.md)), so the stock start runs alone. It loads 1111 from the
  camera's saved settings (M), and in om-emu (started in video, patched from the start) it saves that value into the
  shared slot (0x60404b16 from list 0x605e291c) and reads it through the settings builder (0x603f2132) before the
  video list loads. So a film's number saved in M at power-off reaches video before any hook can act.
- Camera, USB pokes (RAM only): with FILM 1 on in photo, 1111 and the slot (0x62955c70) set to 2, the copies
  (0x62959978, 0x629596fb) left at 5, then power-off (it saves M), switch to video, power-on: **video started**, and
  photo after it showed FILM 1. The same pokes and a power-on in photo: COLOR 2 (2149 still 66, 1111 and copies 2).
  So the copies do not matter, and a photo start needs the film put back after the stock start's own list load.
- Options weighed: a hook on the camera's save of M (0x60063d73 after menus, 0x60419e15 at power-off) plus a put-back
  when the card code goes in (no reflash, but a battery pull after a menu save leaves a film's number in M); films
  that never store their number in 1111 (a rewrite of the lists, names, EXIF, ART BKT and playback); a flashed hook.
  Chosen: the flashed hook.
- Fix: `video_load` moved into the flashed part (`flashed_load.s`), in section 2's tail (0x607187a8, 70 of 88 B):
  section 1's tail had no room next to the loader, section 4's tail may not be loaded yet at start-up, and section 2
  holds the hook site and both stock reads. It runs from power-on, so the stock start's own list load gives video
  COLOR 2 (COLOR 1 since 07e13b68) and photo the film. `load_check.py video-start` (real loader, before the card code) passes. New flashed
  firmware E1479999.BIN dc9b8dc8.
- Camera, 2026-12-29, dc9b8dc8 flashed: a start in video with FILM 1 on starts normally, a start in photo shows FILM 1,
  the switch between photo and video does not freeze, and FILM 1 stays after the mode dial turns away and back.
- om-emu does not run the video pipeline (take_mov, 0x603c....-0x603e....). Started in video (PSET0=1) with FILM 1 on, it
  draws the video screen with "FILM1", as with COLOR 2. All 18 to 19 reads of key 63153 there come through 0x6041a202.

**Resetting FILM 1 reset COLOR 1 too (camera, 2026-12-28, once).** OK held on FILM 1's name, after a USB poke of the
number to 2 and a video freeze. COLOR 1 lost its edits and its '*'. A second try without the poke kept COLOR 1's edit.
om-emu does not show it: `check.py reset-film-keeps-color-1` and `-tone` pass, also with the number poked to 2.

**Fixed: COLOR 2's '*' with an edited film under the cursor (camera, 2026-12-28; om-emu, 2026-12-29).**
- With a film's contrast edited, the picture mode page's strip showed "COLOR 2*" while the cursor was on that film.
  FILM 1 and FILM 2 both did it. Resetting the film cleared both '*'.
- The strip asks 0x6129ba07 (`color_edited`) for each profile it shows. The call returns to 0x611d0e54 with d2 = the
  picture mode. It runs only with the cursor on the page's top row. With the film edited, it returned 1 for COLOR 2 (55).
- Cause: stock's loop calls 0x6129bad6 (IS_DEFAULT) on each of COLOR 2's 18 ids. While a film is on, `film_index`
  sends those ids to the film's values.
- Fix: for COLOR 2, `color_edited` runs the same loop with `COLOR_2_OWN` set. `film_index` passes through while it is
  set. `check.py color-2-star-*` fail before the fix for every row (saturation, tone with both dials, shading,
  sharpness, contrast, and with COLOR 1 edited too), and pass after it. Superseded: the films use COLOR 1's ids
  now, and `check.py color-1-star` and `color-1-star-edited` cover the '*'.
- Also seen: the strip scrolls back to its start after a reset. Fixed, see below.

**Fixed: the strip scrolled back to COLOR 1 after a film's reset (om-emu, 2026-12-29).**
- After OK held on FILM 10's page, the strip showed COLOR 1 to FILM 3 with the cursor off screen.
- Cause: the held OK's reset (0x611c3bd5) stores the profile's place in the list as the strip's cursor column, at
  0x611c3cba (`movhu d0,(88,a0)`). The draw (0x611d0c80) reads that column through 0x611c225f. A film's place (13 for
  FILM 10) is past the strip's 7 columns. Stock's four COLORs always fit, so there the place and the column agree.
- Fix: `proto.py` turns that store into three `nop`s. The strip keeps the column it had.
- `check.py reset-film-strip` hashes the strip before and after the reset. It fails without the fix and passes with it.

**Fixed: films in video's Color Profile strip (om-emu, 2026-12-29).**
- The camera's movie Picture Mode setting (video menu, "2. Picture Mode/WB", first row) has COLOR 1 to 4 in video only
  with **Same as photo**, om-emu's start value. Its other choices (Cine, Flat, OM-Log400, HLG) are video's own presets,
  and with one of those the films never show ([films kept out of video](2026-12-29-films-kept-out-of-video.md), #284).
  The camera tests here ran on OM-Log400.
- With Same as photo, video's strip listed COLOR 1 to 4 and FILM 1 to 20. Stock lists COLOR 1 to 4. A film picked there
  puts a film's number in video, which stalled the start of video before `video_load`.
- Fix: `film_get` answers 0 (hidden) for a film's shown tick while the photo / movie / S&Q switch `UI_PSW` 0xa32d9d0d is
  not 2 (photo). Stock's own hidden-profile skip then leaves the films out. The menus (GUI state parent 0x0b) and
  playback (5 to 7) still see the stored tick: the photo menus open in video too, with Picture Mode Settings, and
  RAW Data Edit runs in playback. `check.py video-ticks` compares that page from video and from photo. It fails
  with the gate on every read.
- `check.py video-colors-only`: in video, the four steps that reach FILM 1 in photo come back to COLOR 1. It gives 5
  without the fix. `video`, `video-keeps-film`, `video-color-2`, `video-start` and `hide-film` pass.
- Decided (2026-12-29), replacing a first decision that a COLOR picked in video stays on in photo: keep #284's
  behavior. Photo gets its film back after a visit to video, whatever COLOR was picked there.

**Fixed: photo gets its film back after video (om-emu, 2026-12-29).**
- The profile travels in the last COLOR's slot (1111, set 0, in every mode's list). Engine 901 holds 11 and the number
  sits in 1111. Setting 111 loads as 2 and is not the profile. A `pcdump` at 0x60404a5f (after the stored-set read)
  showed both.
- Fix: `mode_load` in `film.s` replaces `video_load` at LOAD_SITE 0x60404a58, from the card. On the 1111 entry of a
  video list (modes 76, 77, 89, 90) it keeps a film's number in RAM byte `KEPT_COLOR` and loads COLOR 1. On the next
  load of any other list it hands the kept film back, unless that list's own value is already a film. Other entries go
  to `video_load` unchanged. The flashed bytes do not change.
- Limit: memory only. A start after power-off in video takes what video had, as before.
- Camera, 2026-12-29, card build c0d26956 (loader 07e13b68, no flash): FILM 1 in photo, COLOR 3 in video, photo shows
  FILM 1 again. A COLOR picked in either mode stays on in the other, as on stock. No freeze.
- `check.py video-pick-keeps-film` (FILM 1 in photo, COLOR 3 picked in video, photo shows FILM 1 again, video COLOR 1)
  and `video-pick-color` pass. Without `mode_load` the first fails.

**Audit, 2026-12-29 (om-emu).**
- `film_edited` and `bracketed` read the films' saved area without `film_init`. Both call it now, so a first read
  after the card code goes in cannot see another set's values. `bracketed` keeps d1 for its callers.
- `reset-film-keeps-color-1`, `-tone` and `reset-film-strip` now edit the film before the held OK and check its built
  values after it. Before, a reset that did nothing passed.
- `serve.py` keeps the driver's `atmem` lines, so `art-bkt-full` no longer forgives a failed atmem check.
- A scan of our 10 internal calls found no `call` / `ret` frame mismatch (the #271 kind).
- Not changed, to look at: `EDIT_COLOR` stays set after a fill whose edit is cancelled. `TEMPLATE_OWN` is one global
  flag while `color_edited` loops. Nothing checks the edits' '*' patch 0x612ce128, `star_film` or `panel_film`.

**Camera, 2026-12-29, card build bfe84365 (loader 07e13b68, no flash).**
- A film's reset keeps the strip in place.
- Video with Same as photo: the strip has COLOR 1 to 4 only. COLOR 3 picked in video stays on in photo. No freeze.
- Picture Mode Settings from video's menu lists the films as photo's does.
- Playback with the lever at video offers JPEG Edit only, no RAW Data Edit, also for RAW+JPEG photos. Our code does not
  touch which edits are offered, and the camera's own firmware does the same (camera).
- A card with no OM3MOD folder starts normally. Reset Shooting Settings is left to om-emu (`reset-shooting`, `reset-all`).

**Sweep of stock's COLOR 1 to 4 code (static analysis, 2026-12-29).** Every read of 111, 903, 901, 1111 and 2149, the
compares and jump tables on 54 to 57 and 64, and the users of COLOR 1 to 4's ids tables, pictures and names. 18
handled, 21 safe as they are, 2 gaps, 5 unsure. Ids built at run time and unfound tables would be missed.
- Gap, fixed: the page's "Reset [OK Hold]" guide reads 111 at 0x611d1640 and asks `color_edited` (0x611d182f). As a
  `KIND_READS` alias it read 54 for a film, so a film's page showed the guide for COLOR 1's edits. 0x611d1640 is no
  alias now. Its other check, 0x6129b9c4, knows only 57, 58, 59 and 65 (MONO) and answers 0 for a film.
  `check.py film-guide-own` (om-emu screenshot before the fix: the guide on an unedited FILM 1 with COLOR 1 edited).
  Camera, card build fca315c1: no guide on an unedited FILM 1 with COLOR 1 edited, and the guide once FILM 1 is edited.
- Gap, open: 0x603f66be -> 0x6040234f replaces a hidden last profile (901) from COLOR 1 to 4 only (table 0x605e023c).
  With all four hidden it gives a hidden COLOR 1. Camera, 2026-12-29: FILM 1 on and unticked goes to COLOR 1. With COLOR 1
  to 4 unticked too, COLOR 1 stays on and in the strip. That is stock's own fallback, so it is kept.
- Settled on the camera, 2026-12-29: OI.Share has no Picture Mode control. Its remote shot on FILM 1 and FILM 7 gives
  the film's look, and the camera's detailed playback names the film.
- Unsure: the remote app's record for 111 (0x60619398), not extended as 504 and 505 are (no Picture Mode control in
  OI.Share, see above). The record code 0x6043c0e6
  (5 and up give 0 and log 0x04018001) in modes not tried. 0x611ebb92 (table 0x615605c8), 0x60ce4971 and 0x60cca07a
  (a settings copy), 0x612242e1 (drawing): the value's reader is not traced.

**Films use COLOR 1's setting ids, not COLOR 2's (om-emu and camera, 2026-12-29).**
- Why: no reason for COLOR 2 was recorded, and the first COLOR reads as the plain choice. COLOR 2 to 4 ship with tone
  and Color Vivid values of their own. A film never took them: its 18 values replace the ids' values while it is on.
- COLOR 1 has a stock counterpart for each COLOR 2 address the films used: picture mode 54 (55), ids table 0x6037ec10
  with ids 904 to 978 in the same order (0x6037eca0, 905 to 981), shown tick 1072 (1073), ART BKT tick 1047 (1048),
  name text 2755 (2756), chosen color on the wheel page 2197 (2198) and in the panel picture 1120 (1125), the
  shooting screen's '*' 53 (54), and pictures 14519, 14520, 14521, 15706, 15710, 15746, 15750, 14575, 14576 (14522,
  14523, 14524, 15707, 15711, 15747, 15751, 14577, 14578). The refresh's COLOR 1 and COLOR 2 branches (0x604037f9, 0x6040391a) join at the same
  0x60403c7a, so `refresh_mode` needs no change. The table lookups (`FILM_ROW`) now find the row of 54 before 55 and 56.
- Video gets COLOR 1 for a film (`flashed_load.s`), so the flashed part changes: firmware E1479999.BIN 07e13b68,
  card file CADUCEUS.BIN a12166a4 (a rebuild gives the same bytes).
- The strip never shows COLOR 1 while a film is on: with a film picked it starts at COLOR 2. So COLOR 1's '*' is checked
  by a direct call of `color_edited` (`check.py color-1-star`: 0 for COLOR 1 with film 1 on and edited, 1 for film 1;
  `color-1-star-edited`: 1 with COLOR 1's contrast edited). `TEMPLATE_OWN` is `COLOR_2_OWN` renamed.
- New checks: COLOR 1's own values in an ART BKT shot with a film on (`art-bkt-shot-on-film`) and in RAW Data Edit
  (`edit-develops`, number 1). om-emu: `check.py` all 50 pass. `edit-lists` and `art-bkt-full` make their results,
  then om-emu stops on its own error, which `check.py` now accepts by name and for those two only (`OM_EMU_ERRORS`):
  the RAW edit's list call (0x612cca84) leaves om-emu stopping on sub-CPU command 0x20041001 later (restoring the
  code the call patched and freeing the list do not help), and om-emu counts a bracketed shot's frames from the white
  balance and ISO brackets, so a 48 frame ART BKT shot wants 32: stock's own 48 frame shot stops the same way.
  `load_check.py`: all 6 pass.
- om-emu's `expect:val` gives up before a read of a film's id returns (the picture mode read in `film_index` is long):
  checks read COLOR 1's values from the current settings once COLOR 1 is on.
- Camera, 2026-12-29, 07e13b68 flashed: passed. With FILM 1 on, video keeps its own picture mode (OM-Log400 here): video
  applies no COLOR, so the 1 in 1111 is bookkeeping only. Back in photo FILM 1 is on. A start in video works. The
  Picture Mode list shows COLOR 1 to 4, then the films, with their names and pictures. Editing FILM 1 gives COLOR 1 no
  '*'. Editing COLOR 1 gives it one, and resetting FILM 1 leaves it.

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
- Again on 2026-12-28: MENU pressed right after a restart, the menu never came, and the camera froze until the battery
  was out. `SDLOAD.TXT`'s last start finished loading (done at 1843 ms). Across its 18 starts the card code is in
  between 1.3 and 3.7 s, so a button pressed in the first few seconds can meet the switch-over. A fix would be in
  `firmware/sdcard/v41.s`, which all SD card builds share.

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
engine mode at +37689 (11 = COLOR) and the profile number at +37719. For ART BKT photos this should give the film of that picture (analysis). RAW Data Edit copies get theirs from `edit_text`.

Photos taken on a film before this fix still read "COLOR 1".

**Camera, 2026-12-26: pass for photos as shot.** The detailed page names the film, and the RAW and the JPEG both hold the text.
The page with the details over the picture has no profile name, on stock either (om-emu).

### Showing and hiding profiles

Shooting Menu 1 > 2. Picture Mode/WB > Picture Mode Settings is a list of ticks for every picture mode. The films follow
Color Profile 1 to 4 there. The page's setting ids (0x6152999a) and labels (0x6156b5c0) are copied with 20 more rows.

A film's tick is a setting id that stock does not have, 0x2c00 on. `film_get`, `film_set`, `film_default`, and the two
steps of a setting's value (0x603f12bb, 0x603f140e) answer for it. After a change they call what stock calls for COLOR 1's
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

### Camera test, flashed part (2026-12-26)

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
2. **ART BKT.** Whether the frames are developed with their shading and tones, and the grain conflict of #114.
3. **Lists at run time.** `proto.py` copies the eight lists and the edits' two value lists from the stock image when it builds. A patch must not hold stock
   data, so a shipping build has to copy them on the camera.
4. **Maker notes.** A film's photo says COLOR 1 to other software. Its name is in ImageDescription only.
5. **Changed sets.** The camera's copy has one id for the whole set. Films that are loaded one at a time (#232) need an id each.
6. **The camera's memory of the films.** A different set, or the same one with changed values, replaces all edits.
7. **Our own features.** `xb_slot` accepts profile numbers 1 to 4, and `editor.s` finds the film through `LIDX`. Both need the
   number instead.
8. **Moving over.** Saved films, `EDITS.BIN`, custom modes, and COLOR values a film has overwritten.

### Code space

The card part is 426 KB in the section 6 extension, 0x60f49800 to 0x60fb1800, inside the room the GX4 probe proved on a
camera (to 0x6103f000). Pictures take 396 KB of it: 9 styles for each of the 20 films, about 4 bits a pixel
in type 11's runs. The flashed part
is in section 1's tail, before the loader, and `video_load` is in section 2's tail.

**Build, check, and card (2026-12-28).**
- `card_build.py OUT_BASE_SD OUT` makes the card files from the ordinary SD card build (`firmware/sdcard/build_sd.py`
  with `--body firmware/sdcard/v41.s`). The camera runs only card files whose `E1479999.BIN` matches the flashed loader
  (07e13b68 in the test camera). A change of `flashed.s`, `flashed_load.s`, `flashed.py`, the number of films, or the base build's
  flashed part needs a flash first.
- `check.py OUT [CHECK ...]` runs the om-emu checks. One emulated camera takes about 1 GB.
- A routine that uses `mul` must end in `ret` or save MDR first: `mul` changes MDR, and `retf` returns to it.
  `edit-develops` caught this before it reached a camera.
- Camera steps not yet run: a card with no `OM3MOD` folder (expect: as without a card), and Reset Shooting Settings >
  Basic. Initialize All Settings is not tested on the camera.
- Undecided: whether FILM 1 to 20 should be called COLOR 5 to 24, with the film's name kept.
