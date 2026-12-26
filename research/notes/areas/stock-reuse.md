---
area: stock-reuse
through: 2026-12-25
---

# Stock routines and assets we can reuse

The index for the "Reuse the stock firmware" rule in `AGENTS.md`. Check here before you write a routine, picture or font. Add a line when you find or call a stock routine: address, arguments, return value, what it clobbers, status, and the entry that shows it. Addresses are firmware 1.1 only. "unknown" means the notes do not say. No entry states what a routine clobbers beyond the calling convention (`call` overwrites MDR), so read the call sites before you rely on a register. This list came from one sweep of the notes, not all of them, and its addresses were spot-checked against the cited entries (12 of about 60). The areas menus, screen-info and start-up would add more.

## Text and fonts
- DrawText 0x610e7818: a0 gc, d0 24-byte style {colour, 2 words, h-align, v-align, 4 margins, edge}, d1 UTF-16 string, a1 box {x1,y1,x2,y2}, `call ..,[d2,d3,a2,a3],16`. Camera-tested ([row page titles](../2026-12-13-row-page-titles-in-camera-font.md)).
- DrawTextById 0x610eaf25: d0 string id, calls the string getter then DrawText. Analysis (same entry).
- Slider title gc 0x62bb6cd8: colour 13/15/15, centered, edge 7, box 409 x 61 at (245,446). Camera-tested (same entry).
- GcSetFontById 0x610f459d (id 1), font lookup 0x610f55f8: table[language] at 0x603794ec, + 74 x id. Only id 1 is filled. Camera-tested ([font table over USB](../2026-12-14-camera-font-table-read-over-usb.md)).
- String getter 0x610f56a6: `call ..,[d2],8`, d0 id returns a0 UTF-16 string. Camera-tested via the version screen ([version screen](../2026-11-18-our-version-on-the-firmware-version-screen.md)).
- Wide sprintf 0x610fc42c, wide copy 0x610fce25: arguments unknown. Analysis.

## Pictures and icons
- Picture table `*(0x60379740) + 4 x id` (`PICTURE_TABLE_PTR`) gives the descriptor (WB± 12545 is type 11, 82 x 30). Camera-tested ([design language](../../../docs/DESIGN.md)).
- Picture lookup 0x610f5611: d0 picture id returns the descriptor ([HS curve](../2026-11-13-the-highlight-shadow-curve-on-the-camera-s.md)).
- Picture draw 0x610eb153: d0 id, d1 / a1 x / y, (4,sp) / (8,sp) w / h. Analysis. GUI bitmap draw 0x610f784f: arguments unknown. Analysis.
- Guide picture widget place 0x61451e50 / 0x61451e58. Camera-tested ([Lightroom-order rows](../2026-12-12-picture-mode-rows-in-lightroom-order.md)).

## Menus and row pages
- Label tail 0x6154b480 (`LABEL_TAIL`): a zero word that ends each stock label {u16 type, u16 id, u32}. Camera-tested ([slider rows](../2026-11-07-picture-mode-sliders-tests-2-4.md)).
- Wheel screen constructor 0x61176e92, vtable 0x61452398, pointer list 0x60377954 + 4k (12 slots, none free). Analysis ([row page titles](../2026-12-13-row-page-titles-in-camera-font.md)).
- Label widget 0x6128b0fd (record type 4 uses the string getter). Analysis.
- GUI variable setter 0x610cd5c4 (`prop_set`). Camera-tested ([film rolls](../2026-11-21-film-rolls-v2-round-2-the-viewfinder-s-count.md); its hook went with Film Rolls, [2026-12-21](../2026-12-21-film-rolls-taken-out-of-main.md)).
- WB menu, WB row on the left 0x611d1efd: 12 stock bytes hooked to `fw_ttl` (the '*' follows our film shift). Camera-tested ([WB '*'](../2026-12-18-wb-star-on-a-film-means-changed.md)).
- Colour-profile descriptor table 0x615ae61c, router 0x61223ca6, child refresh 0x611b20ea. Emulator only ([emulator traces](../2026-11-04-colour-profile-editor-emulator-traces-om-emu.md)).
- Picture Mode row list: hash switch 0x61533520 (32 slots, key = picture mode + 1), bound 0x611bd87e. Jump tables 0x6153346c (code 0x611bd9a4) and 0x61645990 (code 0x612cc942) cover modes 21..65. Emulator ([native films](../2026-12-25-films-as-native-color-profiles.md)).
- Row settings by picture mode, {mode, setting id}: Contrast 0x61536434, Sharpness 0x61536394, Shading 0x6153676c, and for the '*' 0x6154cc40, 0x6154cc00, 0x6154cba0. COLOR's own '*' 0x6129ba07. Emulator (same entry).
- RAW Data Edit's picture mode list 0x61582790: 48 x 12 B, in the order of setting 504's values. An edited profile's rows, with '*': 0x615829d0, 8 x 12 B. Both are type 12 with pictures 48 high. The strip of choices: 0x61647118, 49 x {picture mode, picture}. ART BKT tables 0x61529a18 and 0x60380070. Analysis (same entry).
- ART BKT: a profile's tick is a setting (1047 to 1050 for COLOR 1 to 4, ART BKT itself 404). The shot's list 0x60560af1 (a0 = the photo's record) puts up to 48 entries of 44 B at record + 38252, COLOR 1 to 4 through 0x60560e9c (a0 = row of 0x606e6780, a1 = entry). 0x60549980 copies an entry into the record's own fields. 0x60547fa4 gives an entry's mode and number. Menu lists of running numbers: 0x60cc08c2 and 0x60ceb96e. Next number for the review: 0x60cc077a. Emulator, 0x60549980 analysis ([native films](../2026-12-25-films-as-native-color-profiles.md)).
- Pages of ticks: Picture Mode Settings has its setting ids at 0x6152999a (47 x 2 B, pointer 0x61529fa4) and labels at 0x6156b5c0 (47 x 28 B, pointer 0x6156cf24). ART BKT Setting has 0x61529a18 (48, pointer 0x61529fd4) and 0x6156bca4 (pointer 0x6156cf84). Steps of a setting's value from a menu: next 0x603f12bb, previous 0x603f140e (d0 id, returns the new value). After a write the menus call 0x603f22cf (what depends on the setting) and 0x603f2bb8 (tells the screens), d0 id for both. Emulator (same entry).
- Initialize All Settings calls 0x603f083e at 0x60bb5025, after the defaults are in. Emulator (same entry).
- A photo's EXIF record as 0x60457578 fills it: ImageDescription +0x5a8, engine mode byte +37689 (11 = COLOR), COLOR number byte +37719. Playback reads a tag's text back with 0x6042f92e. Emulator (same entry).
- Lookups by picture mode, {value, what it stands for}, shared by the menus: 0x611c7738 (word), 0x611c7751 (half), 0x611c776b (byte), 0x611c7785 (label, 12-byte rows). Hooked for films. Emulator ([native films](../2026-12-25-films-as-native-color-profiles.md)).
- Settings store: `store_get` 0x60063380 (d0 store id, d1 place, a0 table -> d0), `store_set` 0x60063431 (the same, a1 value; marks the settings as changed). A setting's {store id, place} is at 0x6062555c + 4 * id. The stores' addresses are at 0xa32a9910 + 8 * (store id >> 4). A setting's member ids (504 = 504, 1059, 1060, 1061) are in 0x605b49d4, 34 B rows. Emulator (same entry).
- Show or hide a profile: 0x60400b6d, picture mode -> setting id (table 0x605dfe04). 0x60402192 sets the RAW and JPEG edits' modes to Natural when hidden. Emulator (same entry).
- Text getter 0x610f56a6 (d0 id -> a0 UTF-16) and picture lookup 0x610f5611 (d0 id -> a0 slot), both hooked for films. Held-OK reset rows 0x611c3bf8. Edits' '*' 0x612ce106. RAW edit list filter 0x612cd0d4 (table 0x61645af0). Emulator, the last two analysis (same entry).
- COLOR number on screens: picture service 0x60b1d08d (1..4, else the Color Vivid page never opens. Emulator and camera), 0x60cce94e (else COLOR 4. Analysis), the shooting screen's '*' 0x61247500 (picture 52 + number. Emulator). Same entry.
- Color Filter page (item 5396): object lookup 0x611c3058 (table 0x615366cc, {picture mode, object}), '*' lookup 0x611d18c1 (table 0x6154cb70, {mode, filter id, level id}). `build.py` points both at tables of ours with 8 entries. It changes the pointers at 0x611c306e and 0x611d18d9 and the counts at 0x611c3083 and 0x611d1907. Page update 0x611d14d6. Emulator ([Color Filter](../2026-12-23-color-filter-page-on-color-1-to-4.md)).
- Picture Mode row's own four step cases 0x611c23ca, 0x611c2525, 0x611c2688, 0x611c27e9: step the value, then make the row list again. Our cases jump there. Emulator (same entry).
- Picture service 0x60b1ced8: draws the page pictures by type (7 = Color Filter). It reads settings with 0x603f039d and returns 0xF0000001 when setting 989 (the MONO profile) is 0. `build.py` points its three reads at 0x60b1d375, 0x60b1d391 and 0x60b1d3f0 at `cf_draw`. Emulator (same entry).
- Color Filter picture 0x61051129: draws the wheel, the level's ring, the spoke and the knob from the level (0..3) and the filter's place (0..8); names by place at 0x6154b890. Read only, not called by us ([wheel](../2026-12-24-the-color-filter-page-s-wheel.md)).

## Files and card
- fopen 0x608d4d22, fclose 0x608d4d2b, fseek 0x608d4fb1 (2 SET, 0 CUR, 1 END), ftell 0x608d4f47, fread 0x608d4eb7, fwrite 0x608d4da9. Camera-tested ([proven on the camera](../2026-11-04-proven-on-the-camera.md)). The camera's fopen "w" does not truncate ([curves build](../2026-11-15-per-film-r-g-b-tone-curves-build.md)).
- malloc 0x60024068 (pools up to 192 / 2112 / 16448 B, larger returns 0), free 0x6002409a. Camera-tested (same entry).
- Card gate: media word 0x603692f8 == 0xF000, get_tid 0x6003193e. Camera-tested (same entry).

## Settings storage
- Settings getter 0x60063380 (`getter`): d0 id, d1 0, a0 0, `[d2,d3],12`, returns the value. Camera-tested. Not safe during the capture (v0.24 reboot) (same entry).
- Setters 0x603f1b24 and the facade setter 0x61085d05. The facade is camera-tested ([Fn lever](../2026-12-04-31-fn-lever-keeps-drive-and-subject.md)).
- Validator table 0x6061912c: 1712 records of 20 B. Analysis ([arrow keys](../2026-11-09-arrow-keys-and-button-function.md)).
- Menus' setting access: read 0x603f0111 (d0 id, returns d0, body 0x603f15b6), write 0x603f011a (d0 id, d1 value, body 0x603f1637). GetDefault 0x60b86e44 calls 0x60bb4a28 at 0x60b86e7f (d0 id, a0 settings manager, returns d0). The engine reads through 0x603f34ec instead. Emulator ([native films](../2026-12-25-films-as-native-color-profiles.md)).
- COLOR's '*': 0x6129ba07 (d0 picture mode, returns 1 when changed), 18 `{picture mode, id}` pairs per COLOR from 0x6037ec10. Tone page ids: 0x6129ba5c (a0 = 5 words out), rows at 0x615fe74c. Emulator (same entry).
- Validator record of a setting: 0x6040547b (d0 setting id) and 0x60405484 (d0 setting id, d1 = the record's second halfword, for ids with more than one), both `[],4`: return a0 = the 20-byte record or 0, clobber d0, d1, a0, a1. The converters call them. Emulator (same entry).
- RAW Data Edit's development: 0x618e4793 makes a copy's record (a3 inside, the kind of edit at *(4,sp): 1 RAW, 2 JPEG). 0x618e580d (d0 kind, a0 record) fills it from the edit's settings, with COLOR 1 to 4's values from 0x618e5ebc on (a1 = the number, joins at 0x618e5e36). 0x618e5780 copies the source's EXIF text into it. Emulator (same entry).
- RAW and JPEG edits' page 0x612cca84 (a0 = page, setting id at (76,sp)): lists the values of 504 or 505 from their validator records 0x606195a0 / 0x606195b4 (+4 rows, +8 values, +12 u16 size in bytes, +14 u16 row size). Filter by shown or hidden: 0x612cd0d4. Emulator (same entry).
- Picture mode pickers: item 111's option lists by the pointer table 0x6154c2a8 (entries 2, 5, 8, 12-byte rows), setting 901's list 0x6152f850, the control panel's 0x61538464 (both 4 x 20 B). Held-OK reset rows 0x61536324 (8 x `{mode, count, ids}`). Emulator (same entry).
- More row tables, {mode, setting id}, COLOR 2 at +8: 0x615366ec, 0x6153674c, 0x6154cb50. COLOR's tone page rows start at 0x615fe79c. Emulator (same entry).
- Code that compares the picture mode with 55 and 56 one by one: 0x6129ba18, 0x6129ba83, 0x611d0e2e, 0x611d1872, 0x61234c9f, 0x61234cbc, 0x612ce11c, 0x612cf5c0. Emulator (same entry).
- Picture mode converter: 0x604050be and 0x6040539a (stored row to value), 0x604050e5 and 0x604053c8 (value to row). Records in the validator table: 111 (rows 0x606069ec, values 0x60600e9c), 901 (rows 0x6060edac, values 0x606016d8), 504 and 505. A row for a new number, added there or answered in the converter, makes a new picture mode the camera saves and recalls. Emulator ([native films](../2026-12-25-films-as-native-color-profiles.md)).
- Picture mode refresh 0x604032a4 (wrapper 0x604040ff: d0 settings set, d1 picture mode): fills the current settings from the profile's. Jump table 0x605e0350, modes 0..65. The COLOR branches join at 0x60403c81. A COLOR setting's change calls it through 0x60400fdb and its siblings. Emulator (same entry).
- Picture mode availability 0x60400b6d: table 0x605dfe04, {mode, setting id}. 0x60402192 resets the edits' modes with it. Analysis (same entry).
- Capture's profile code 0x604568fd: COLOR or MONO number to a code, an unknown number as COLOR 1. Analysis (same entry).
- WB fine-tune ids, table 0x615d1944 (`WB_TUNE_IDS`): 13 x u32 {WB mode, stills A-B id, movie A-B id}. Camera-tested ([film WB](../2026-11-12-film-wb-a-film-sets-the-camera-s-wb.md)).

## Other
- GUI state 0x62ce5864 (`GUI_STATE`): u8 parent, u8 child. The word 0x603713a4 (`GUI_STATE_PTR`) points at it. Emulator ([debug log dl8](../2026-11-15-debug-log-dl8-the-report-redone.md)).
- Mode dial position 0xa32d9d0c (`UI_DIAL`) and photo / movie / S&Q switch 0xa32d9d0d (`UI_PSW`, 2 photo), one byte each. Emulator (same entry).
- Color Filter matrix lookup 0x60514687: `call ..,[],0`, d0 id 0x80 | level << 4 | filter, returns a0 = 3 x 3 s16 (rows sum to 256) or 0, uses d1 / a1 / MDR. Called by the matrix function 0x605147a2. Emulator ([Color Filter](../2026-12-23-color-filter-page-on-color-1-to-4.md)).
- Colour builder 0x60518381 (records at output + 836, stride 24). Camera-tested (proven on the camera).
- Stock 12 colour areas, table 0x606ba608. Camera-tested ([colour areas](../2026-12-17-stock-colour-areas-found.md)).
- The firmware's clock 0x60023c0d: 0x7fffffff minus the microsecond down-counter at 0x98900284 = time since power-on. Camera-tested ([films at start-up](../2026-11-14-films-at-start-up-from-the-camera-s-memory.md)); `cr_sdr` reads the counter the same way ([review 2](../2026-12-20-crop-built-in-review-2-playback-label-and-start-up-log.md)).
- Section loader 0x60045ed5, loaded-end word 0x60045e9c. Camera-tested (proven on the camera).
- OpenVG calls (vgCreatePath 0x617b4958, eglSwapBuffers 0x617997b3): arguments unknown. Analysis, not opened in the sweep.
- Gamma curve copier 0x605169a4: `call ..,[d2,d3,a2,a3],32`, a0 the output block (tables go to +1252, 640 bytes apart), a1 / d0 / d1 the R / G / B curve objects (256 entries at +144). Called from the RGB gamma stage 0x60516ad9, which skips it when the curves are the last pass's. Emulator ([live tone](../2026-12-19-live-view-keeps-its-tone-tables.md)).
- GPISetPalette 0x610f717b: d0 the first entry, d1 how many, a0 a layer object ((72) gives the layer number), a1 the ARGB words, `calls`. The curve pages' 256 entries are at 0x614a5fe0 (`CURVE_PALETTE`), their record at 0x614a63e0. Palette 62 (Picture Mode's left column and guide) is at 0x614a67f0; `cf_blue` sends its entry 53 ([see-through colors](../2026-12-23-left-column-colors-see-through.md)). Emulator ([menu before the hooks](../2026-12-19-half-press-restart-from-the-color-mix-page.md)).
- GUI message builder 0x610f48c3: `call ..,[d2,d3,a2,a3],44`, d0 the event, d1 its parameter, a0 = a1 = 0, (4,sp) where the 7 words go. Sender 0x610f48ef: `call ..,[d2,d3,a2,a3],24`, d0 0, the 7 words at (4,sp). Emulator (same entry).
- GUI state dispatcher 0x610f5f88: the next state in d0 at 0x610f6016 (0x0403 the control panel, 0x0418 Picture Mode). It frees and makes the screens. Emulator (same entry).
- Panel asked for last, u16 0x6037a360: cleared at 0x611d04ec, Picture Mode's update shows its panel (500) anew through ShowPanelEx 0x61296e8e (d0 the panel, d1 1; we do not call it). The screen's constructor 0x611c76db sets the number to the panel on the screen. Emulator (same entry).
- Data cache write back and empty 0x60070e69: `call ..,[d2,d3],16`, no arguments, this CPU only. It leaves the instruction cache alone, and no stock routine empties that after start-up. Emulator (same entry).
- The level gauge's selfie rule, at 0x60b9cd86 in getSlope: the side tilt changes its sign when 0x60aeb531 (`call ..,[d2,d3,a2,a3],24`, d0 1, d1 0) returns 1, 0x60ae907a (`call ..,[],4`, no arguments: the monitor is in the selfie position) is not 0, and setting 678 read with 0x603f039d is 1. `hz_mir` makes the same three calls. Emulator ([label and level line](../2026-12-24-playback-label-and-selfie-level-line.md)).
- Software timers of the application: make 0x60b3938c (`call ..,[d2,d3,a2,a3],36`, d0 the number 1..32, d1 the period in ms, a0 the callback, a1 its argument, (4,sp) 2 = periodic), start 0x60b39420 (`call ..,[d2,a2],24`, d0 the number), stop 0x60b394ae (`call ..,[d2],20`, d0). We change what the camera passes, we do not call them. Emulator ([level line lv20](../2026-12-23-level-line-lv20-side-colour-and-faster-refresh.md)).
- Shooting screen refresh 0x610a0184: `calls` with a0 the state machine (0: nothing), posts event 0x3000065, ends in GUI event 0xf001 and the updater 0x6122fb93; uses d0 / d1 / a0 / a1. Run by timer 11 every 200 ms in live view. `hz_tcb` jumps to it. Emulator (same entry).
- LOCK 0x60075f73 / UNLOCK 0x60075fbc: `call ..,[d2],8`. Emulator (same entry).
- Image processor copy 0x604b0d0b: `call ..,[d2,a2],64`, d0 bytes, a0 / a1 destination bus address (low / high), (4,sp) / (8,sp) source. Returns a u16, 0 = done. Never with LOCK held: it may sleep. FLUSH first when the CPU wrote the source through its cache. It waits for its last byte: about 75 us a call plus 0.6 us a KB. `tg_dup` makes the grain tile's lower half with it. Camera-tested in the probe ([probe](../2026-12-22-copy-engine-probe-camera-result.md)).
- Image processor fill 0x604b0d41: `call ..,[d2,d3,a2,a3],136`, d0 bytes, d1 a 32-bit pattern, a0 / a1 destination. Same return, rule and speed. `bd_run` fills the Border's top and bottom with it. Camera-tested in the probe (same entry).
- Their submitter 0x604b5b44: `call ..,[d2,d3,a2],56`, a0 the request, a1 0. It waits in 0x604b5937, and its slot allocator 0x604b0005 sleeps through 0x60031581. We do not call these. Analysis ([photo cost table](../2026-12-22-photo-pass-cost-table.md)).
- Sleep `sdl_dly_tsk` 0x60031581: `call ..,[d2,a2,a3],16`, d0 ticks (about 1 ms each). Never with LOCK held: it does nothing with dispatch off. Camera-tested in the photo task and the log writer ([pauses](../2026-11-19-glow-shots-2-halation-gives-its-cpu-back.md), [waiting photo](../2026-12-23-second-halation-photo-waits-bloom-removed.md)).
- CPU address to bus address 0x60070fd4: `call ..,[d2],4`, d0 in and out, uses d1. Analysis (same entry).

## Wheel view (command 13, CPU 1)
- Wheel picture draw 0x61051804: `call ..,[d2,d3,a2],32`, d0 2, d1 sprite, a0 / a1 float x / y, (4,sp) horizontal scale. 350 is the wheel, 351..362 the dots, 12 more the chosen dot. Camera-tested ([Color Mix wheel](../2026-12-23-color-mix-wheel-as-one-picture.md)).
- The view's 13-point path *(0x62f49160) and dark line paint *(0x62f49164), made as it opens. Camera-tested (same entry).
- The view's 15 picture handles 0x62f490d4 and their memory 0x62f49110: zeroed as it opens (0x61050337), freed as it closes (0x61050591). Slot 0 is unused here. Camera-tested (same entry).
- Graphics memory 0x6104e12a: `[d2],8`, d0 bytes, d1 alignment, returns a0 (0 none). The view frees it as it closes, with or without a picture on it (0x610505a9). Camera-tested (same entry).
- vgCreateImageStandardDataDMP 0x617b552c: `[d2,d3,a2,a3],36`, d0 format (1 = A, B, G, R bytes), d1 / a1 width / height in 16s / 8s, a0 pixels aligned to 128, (4,sp) bytes, (8,sp) 7. Returns d0 the handle, or 0, 0x1001 or 0x1004 on failure. Camera-tested (same entry).
- vgDrawSubImageDMP 0x617b53c4: `[d2,d3,a2,a3],32`, d0 picture, d1 / a0 x / y, a1 width, (4,sp) height. Camera-tested (same entry).
- vgModifyPathCoords 0x617b4a5b: `[d2,d3,a2,a3],28`, d0 path, d1 first segment, a0 floats, a1 count. Camera-tested (same entry).
- vgScale 0x617b422b and vgSetf 0x617b4277: `[d2,d3],12`, d0 / d1 the arguments. Camera-tested (same entry).
- vgTranslate 0x617b4211: `[d2,d3],12`, d0 / d1 the floats x / y. vgLoadIdentity 0x617b41b3: `[],4`, no arguments. Camera-tested (same entry).
- vgSetPaint 0x617b4bf0: `[d2,d3],12`, d0 paint, d1 what it is for (1 lines, 2 fills). vgDrawPath 0x617b4b85: `[d2,d3,a2],20`, d0 path, d1 the same. Both addresses are past the routine's own prologue. Camera-tested (same entry).
- Floats in d0 and d1, result d0, `[],0`: from a whole number 0x6004c256, add 0x6004c188, multiply 0x6004c1ad. Round to a whole float 0x61051866, `[d2,d3],12`. Camera-tested (same entry).

## Crop modes (Image Aspect 5:4, XPan, 21:9)
Image Aspect is setting 269 (1 4:3, 2 3:2, 3 16:9, 4 1:1, 5 5:4, 6 XPan, 7 21:9; ids 6 / 7 are the stock's hidden 7:6 / 6:5, which the stock menus cannot pick). `firmware/crop.py` asserts the stock bytes at each site before it changes them. Camera-tested on the crop built-in builds ([crop built-in review fixes](../2026-12-19-crop-built-in-review-fixes-cb13.md), [the crop at the first frame](../2026-12-20-sd-card-build-the-crop-at-the-first-frame.md)).
- Settings: the facade setter 0x61085d05 (`ar_setv`) sets 269 after an SD card start (`cr_sdr`, `sl_crx`). 269's validator 0x6061b670 (list 0x60616696), the stills rule 0x605d1134 (map 0x605d100c): the crops added.
- Size tables, rows 5 / 6 / 7: photo sizes W 0x606e60c0 / H 0x606e6270 (ids 1..9 x 24 classes), the recorded-size lists 0x60f15360, {w, h, code} 0x60663af4, {id, 0, w, h} 0x60e97f28, the rec-view arrays 0x606e6420 / 0x606e6444, the Image Aspect screen's size records 0x61577278 and its names 0x61577208, the size text table 0x61600c10.
- Ratio switches: the live view / histogram ratio 0x60bf2cc8 (jump table 0x60e81df0; id 6 / 7 cases 0x60bf2d01 / 0x60bf2d09, the 16:9 tail 0x60bf2d1f), ratioToConvertSize 0x60c0d30b (table 0x60e905b8; cases 0x60c0d338 / 0x60c0d33f, tail 0x60c0d32a), getOutputAspect 0x60c14b28 (table 0x60e90efc; cases 0x60c14b6b / 0x60c14b73, tail 0x60c14b89), the wide / tall split 0x60c0e135 (table 0x60e90610, wide case 0x60c0e163), RAW AspectFrame 0x605580b1 (table 0x606e5fbc, width-limited case 0x605580c8). The SD card build changes the three cases' immediates in place (65 : 24, 21 : 9) and flashes the rows and the two jump table entries (`crop.sd_start_runs`, 800 B).
- Live view and focus: the display set-up's areas 0x602ed11e / 0x602ed152 / 0x602ed186 (rows at 0x602ed132 / 166 / 19a), the AF point grids 0x60a3cd1e / 0x60a3cd4a (rows at 0x60a3cd32 / 0x60a3cd5e; a 0 x 0 row logs 0x0f804001 at 0x60903f0f), the window made from them 0xa33ca38e (0x60903e88; columns / rows by 0x60913aad; emulator, [focus points](../2026-12-22-crop-built-in-focus-points-and-area.md)), the AF target limits x 0x6035f79c / y 0x6035f7c8, the target screens' area table 0x615ee5c0 (lookups 0x6129212b, 0x61291330, 0x612926b2; a fourth, 0x61290b62, compares on an 11-column grid and stays on the stock table), getAspectRatio 0x60c14644 (Magnify), the viewfinder Style 1 / 2 box table 0x60378140 (read at 0x6117d036), the frame-line styles 0x60377760.
- AF result to the display (read only, not called): On1 / On2's boxes from 0x60907645 (the in-focus points, area numbers row x 39 + column) through 0x60046885 (d0 kind, a0 boxes of 8 B, d1 count; count at 0xa320e766). Analysis ([focus points](../2026-12-22-crop-built-in-focus-points-and-area.md)).
- Labels and menus: the GUI value read 0x610fd8ef (16 call sites, `cr_gvl`), the picture lookup 0x610f5611 (`cr_ic`), the playback labels' choice setter 0x6128abe0 (`cr_lbs`, read at 0x611509bc; `pb_lbs`), the SCP strip 0x61560388 and its list 0x615491c0, the panel cell list 0x615582b4, RAW Data Edit / JPEG Edit validators 0x6061c50c / 0x6061c520 and picture lists 0x616462e8 / 0x61647330.
- Frames and places by ratio: focus stacking's frame style 0x61238902 and its rectangle lookup 0x6117df23 (table 0x603781d4, 10 x {u16 style, i16 x0, y0, x1, y1}, count at 0x6117df60), Magnify's place after AF 0x60c0dfa0 (jump table 0x60e905e4, cases 0x60c0e22a / 0x60c0e283; its read at 0x60c0e18e, call 0x60c0e191; hands over to 0x60c16495). Emulator ([reads fixed](../2026-12-23-image-aspect-reads-fixed-at-the-crops.md)).
- Subject detection hands its frames over with its ratio (mdet_laf_dl_get_subject_detect_frame 0x6087256d; knows 1, 2, 3, 4, 9, 10 only).
- Tried and dropped: holding the SD card build's start at the start-up task's live view call 0x60215b60 until the card code is in (`feature/sd-load-wait`): it reorders the camera's own start-up.

## Patch sites

Each row is a place in stock code where we overwrite a few bytes to jump into ours (`tools/test/hooks.json`, 113 sites). A patch site is not a stock routine we call: it is where our code takes over a stock one. `research/tools/check_stock_hooks.py` fails when `hooks.json` has a site this table lacks. Add a row with the hook. The text is taken from the comments in `firmware/src/`, not read from the stock code. The "our use" of the sites marked * is thin: it comes from the target function's name and nearby comment.

| Address | Hook | Stock code there | Our use | Source |
|---|---|---|---|---|
| 0x60046a19 | hook_crp | The boxes' screen row picker: cmp 10,d0; beq 0x60046a2f; bra 0x60046a31 (d0 the ratio). | cr_rowp gives XPan / 21:9 16:9's row, 5:4 keeps 4:3's, so the green AF box sits on the target. | crop.s |
| 0x601f368f | hook_evl | The OSD level setter 0x601f3639 makes its OSD1 call: clr d1, mov a2,a0, call 0x60211d01. | bz_osd1 sets OSD1 to full level 128 so the black band is not see-through. | editor.s |
| 0x6020dcaa | hook_evm | The camera's other OSD level write 0x6020dc80 makes its OSD1 call: clr d1, mov a2,a0, mov d3,d0, call 0x60211d01. | bz_osd2 sets OSD1 to full level 128, as bz_osd1 does. | editor.s |
| 0x603c8038 | hook_nr1 | Calls the stills Noise Filter getter (0x9719): call getter, 12 byte frame. | s_nr lets the code block answer the value, else stock getter. | editor.s |
| 0x603e767f | hook_sh | Calls the Sharpness getter (0x8119, capture +37648). | s_nr lets the code block answer the value, else stock getter. | editor.s |
| 0x603e7891 | hook_nr2 | Calls the noise filter getter at capture +37674. | s_nr lets the code block answer the value, else stock getter. | editor.s |
| 0x60415216 | hook_shutter | The half-press path calls 0x60415343,[d2,d3,a2,a3],36 inside the frame of 0x60415111. | pr_hook runs the displaced call, then loads the code block and card files on the first event per power-on. | 2026-11-04-proven-on-the-camera.md |
| 0x60455cfa | hook_crx | The JPEG XMP writer's entry: mov 255,d0; movbu d0,(a1). | cr_xsv keeps the photo-info block so the crop tag (`cad:Crop`) can name the photo's own crop. | crop.s |
| 0x60455d39 | hook_xmp | The EXIF APP1 writer copies the 2301-byte packet 0x62a982e6, then does mov 2301,a0, add d2,a0 and returns d2+2301. | xm_g jumps to s_xmp, which writes the look into the copy, else the stock instructions. | editor.s |
| 0x60457578 | hook_ex | The per-shot EXIF fill after Artist and Copyright: mov (8,sp),a0, movhu (37666,a0),d0. | ex_hook writes the film name into ImageDescription and UserComment when COLOR k holds a film. | 2026-11-10-v0-27-buttons-release-plan-and-first-research.md |
| 0x6046b8bb | hook_lv | Record to development request, Art Effect gate: checks record+234 and record+644, then the picture mode (record+250). | Same checks in fewer bytes, plus COLOR (mode 11) goes to s_lv. | editor.s |
| 0x604955f1 | hook_cl | Request configuration at 0x604955f1 calls a getter (12 byte frame, a0 = context). | s_cl asks the code block to mark a plain COLOR still for the camera grain. | editor.s |
| 0x604b7730 | hook_su | The still set-up thunk calls 0x604b97db,[d2,d3,a2,a3],136. | xs_su runs the stock set-up, then the code block adds a grain texture for COLOR stills with Grain. | editor.s |
| 0x604b8d91 | hook_wl | The work-list builder reads the job key: mov d3,a0, mov (a0),a0, mov (5352,a0),d2. | s_wl lets the code block give Grainy Film II's key for the list pick only. | editor.s |
| 0x604cf156 | hook_trs | The texture builder 0x604cf0b9 calls 0x601d7546,[d2,d3,a2],16 for the grain tile size. | tr_sz returns our 1536 x 1536 tile size and format while our texture is asked for. | editor.s |
| 0x604cf1a4 | hook_trl | The texture builder calls 0x604ce6c9,[d2,d3,a2,a3],24 to load the grain tile. | tr_ld writes our own grain tile into the buffer instead, while our texture is asked for. | editor.s |
| 0x605048c1 | hook_wt | mov (48,a0),a1, mov 600,d0 in the combiner context (job key at +48). | s_wt handles job key 11 (COLOR) through the code block, else the stock path. | editor.s |
| 0x60504b5d | hook_sel2 | The combiner set-up calls the selector 0x6052cf39,[d2,a2],12. | s_sel2 asks the code block to answer combiner 1 for textured COLOR development. | editor.s |
| 0x605053cc | hook_c1e | End of the combiner set-up tail: mov d0,(152,a2), ret [d2,d3,a2,a3],28. | s_c1e runs the stock store, then the code block restores COLOR's chroma when flagged. | editor.s |
| 0x6051485a | hook_mx | The matrix function calls 0x605144ef,[d2,d3,a2,a3],20 (row scaling). | mx_g runs the colour mix for a COLOR job once section 6 is in, else the stock call. | colourmix.inc |
| 0x60516c89 | hook_gs | The RGB gamma stage calls its curve copier 0x605169a4,[d2,d3,a2,a3],32. | gs_g hands the copier our finished curves for a COLOR job once section 6 is in, else the stock call. | livetone.s |
| 0x60518615 | hook_color | The Hue/lightness builder 0x60518381 makes a single call 0x60518615,[d2,d3,a2,a3],96 (color_builder). | hl_pp runs the stock call, then applies Hue and Light into the output records. | 2026-11-04-proven-on-the-camera.md |
| 0x605197d7 | hook_tone | mov d3,a0, call 0x60518fa4,[d2,d3,a2,a3],56. | tn_g runs the tone change once section 5 and 6 are in. | editor.s |
| 0x6054fffd | hook_dp1 | Development parameters +323 calls 0x6055aa5c,[d2,d3,a2,a3],40 (Low ISO Processing choice). | fd_g1 answers Detail Priority for a photo that takes our grain texture. | editor.s |
| 0x60555e50 | hook_fx | movbu (a1),d0, cmp 0,d0, blt 0x60555ebc (capture flags read). | s_cap lets the code block set capture flags for the Extras effects. | editor.s |
| 0x60558041 | hook_dp2 | Capture +7482 calls 0x6055aa5c,[d2,d3,a2,a3],40 (Low ISO Processing choice). | fd_g2 answers Detail Priority for a photo that takes our grain texture. | editor.s |
| 0x60903ff5 | hook_cgw | The AF module's point window 0x60903e88, after the photo branch's table read: mov sp,a0; add 30,a0; movhu (a0),d0 ((28,sp) rows, (30,sp) columns, d2 the settings block). | cr_afw gives the crops their strip's rows / columns, so AF picks no point in the bars. | crop.s |
| 0x609b3c2c | hook_cai | The AF module's Image Aspect read 0x609b3c1f: mov d0,d1; extbu d1; cmp 10,d1; bne +4 (17:9 already goes as 16:9). | cr_afi gives XPan / 21:9 to the AF module as 16:9, 5:4 as 4:3. | crop.s |
| 0x60b8798b | hook_set | The facade SetValue calls the settings manager 0x60bb528f,[d2,d3,a2,a3],68. | cv_sv keeps the camera's H&S values while our rgb-curves page is on, else sl_set. | editor.s |
| 0x60c13f97 | hook_cz2 | adjustZoomFrameLimitPos calls 0x60c14644,[d2],16. | cr_za2 makes Magnify work inside a crop. | crop.s |
| 0x60c140a6 | hook_czl | adjustZoomFrameLimitPos after its row pick: asl 4,d0; add d0,a0. | cr_zl takes Magnify's movement limits from the crop's strip. | crop.s |
| 0x60c15483 | hook_cz1 | getZoomArea calls 0x60c14644,[d2],16. | cr_za1 makes Magnify work inside a crop. | crop.s |
| 0x60c7c18a | hook_crq* | mov d0,d3, mov 57,a3, mov a3,(sp) in a [d2,d3,a2,a3],20 frame. | cr_pqo handles crop picture records for the playback label. | crop.s |
| 0x60dc4bb1 | hook_crh* | movm [d2,d3,a2,a3],(sp), add -256,sp at the function start. | cr_dhm draws the live histogram for a crop. | crop.s |
| 0x61042760 | hook_crf | The subject frame drawing's ratio compare (CPU 3). | cr_sf hands XPan / 21:9 16:9's row and 5:4 4:3's, so the face / eye frames draw at the crops (#197). | crop.s |
| 0x610427a0 | hook_csf | The frame hand-over after its row pick (CPU 3): mov d1,(12,sp); movhu (16,sp),d3. | cr_sfr cuts the subject frames to the crop's strip. | crop.s |
| 0x61050bbb | hook_hv | The command 13 renderer calls 0x610502fc,[],16 just before its frame swap, then ret [a2,a3],28. | hv_c13 draws the sliders' gradients when the guide shows the published buffer. | hvbars.s |
| 0x61050dbf | hook_hvw | Command 13's wheel drawing calls 0x61051804,[d2,d3,a2],32 for the background picture (sprite 350). | hv_wbg skips it on the Color Mix page and draws the Color Mix wheel instead. | hvbars.s |
| 0x61050dcf | hook_hvb | Command 13's wheel drawing calls vg_seti,[d2,d3],12 after the background picture (sprite 350). | hv_bg dims the wheel background for Split toning's Balance step. | hvbars.s |
| 0x61083040 | hook_dsk | The key dispatcher: mov d3,d0, call 0x610830c9,[d2,d3,a2,a3],20. | ds_k1 records the key event and the key handler's questions, then the stock code. | dialswap.s |
| 0x61083052 | hook_dsv | mov d0,d2, mov d3,d0, call 0x610831c2,[d2,d3],8. | ds_val logs the button's function code and setting, then goes on. | dialswap.s |
| 0x610833b3 | hook_ag | The key dispatcher's value read: mov d0,d2, mov 3413,d1, mov d1,d0. | ar_get adds the up and left arrow keys as buttons. | editor.s |
| 0x61083554 | hook_dsr | call 0x610835de,[d2,d3,a2,a3],28, mov a0,a2 in the dial event handler 0x610834f4. | ds_res swaps the dial event for the chosen Dial Swap position. | dialswap.s |
| 0x610836d8 | hook_dss | cmp 8,d0, beq +5, jmp 0x6108376c in the Fn Lever Function selector. | ds_sel picks the position 1 or position 2 tables for the lever. | dialswap.s |
| 0x6108c7a4 | hook_fl* | changeLeverSwitch: mov d2,(0x62b7f7d8). | fnl_g runs our Fn Lever handling. | fnlever.s |
| 0x6109355f | hook_dmg | The Creative Dial handler: cmp d2,d0, beq +0x16 skipped writing 897 when the family was unchanged. | Patched to never skip, so a mapped dial position acts even then. | editor.s |
| 0x6109ff66 | hook_lvt | The shooting screen's refresh timer is made: mov 200,d1; mov 0x610a0184,a0 (d0 = timer 11, a1 loaded after). | hz_tmk makes it at 50 ms with hz_tcb: the camera's callback every fourth tick, and between them while the level line shows. | level.s |
| 0x610ba015 | hook_dl | The state block walk's end: cmp 0,a2, beq, mov sp,a0. | pm_look handles Picture Mode on a button, then dl_look. | editor.s |
| 0x610cdf05 | hook_sc | A holder element gets its scene: mov d0,a3, mov a0,d3, mov 1,d0. | sc_cap remembers the start-up holder of scene 485 (WB fine-tune grid) for our row. | editor.s |
| 0x610dabe4 | hook_rt | mov (36,sp),a0, mov a3,a1, call 0x610e59ef,[],4. | rt_draw draws the title of our row pages. | rowtitle.s |
| 0x610f5611 | hook_ic | Picture id to its slot in the picture table: mov d0,d1, exthu d1, cmp 0,d1, bne 0x610f561b. | cv_ic gives pictures for the rgb-curves rows and the arrow pictures, then ic_get. | editor.s |
| 0x610f56a6 | hook_str | The string getter: mov d0,d2, call 0x610f56bd,[],0 (language index). | st_get returns our own strings, else the stock lookup. | editor.s |
| 0x610f6016 | hook_gx | After a screen handler (d0 = next state): mov d0,d3, exthu d3, mov d3,d2, asr 8,d2. | cv_gx turns the curves page off on any state change, then gx_map. | editor.s |
| 0x610f66d3 | hook_band | The grid helper's RECT branch: movhu (16,sp),d1, mov a2,d0, exth d0, exth d1, before its own RECT call. | bl_band fills the band's four rects. | editor.s |
| 0x611133cd | hook_crr* | SimplePlayCommon: mov (1012,sp),d0, mov (1016,sp),d1 (file type, record mode). | cr_pqg handles the crop record for playback. | crop.s |
| 0x6111341e | hook_crk* | mov (2844,sp),d2, mov 78,a0 in the playback code. | cr_pbk1 updates the playback ratio label for crops. | crop.s |
| 0x611356e6 | hook_rr | Property 275's handler, the row refresh: movm [d2,a2,a3],(sp), add -16,sp, mov a0,a2. | rr_g runs the row refresh for our rows once section 6 is in. | editor.s |
| 0x611509c2 | hook_crl | The playback ratio label's update: call 0x6128abe0,[d2,a2],12 (the choice setter, which skips a choice the widget already holds). | cr_lbs sets another choice first when the photo's crop shape changed, so XPan / 21:9 / 5:4 labels draw again. | crop.s |
| 0x61152282 | hook_pbl | The playback picture mode label's update on the detailed info screen: call 0x6128abe0,[d2,a2],12 (the choice setter). | pb_lbs sets another choice first when the photo's film changed, so the label draws again. | playfilm.s |
| 0x61157d30 | hook_scw | The super control panel update calls 0x6128abe0,[d2,a2],12 (a0 the Picture Mode cell widget, d0 its choice). | fl_scw redraws the cell after a film change by setting the neighbouring choice first. | editor.s |
| 0x6119a063 | hook_pmp | The application table post: mov sp,a2, add 36,a2, mov a2,(4,sp), mov 0,a0, mov a0,a1. | pm_post requests Picture Mode after our button's release. | pmbtn.s |
| 0x611b201b | hook_stp | A bar stops at its ends if its id is in table 0x6152d520: clr d0, mov 116,a0, add a3,a0, mov d0,(a0). | st_chk makes Blacks and Whites stop at their ends. | editor.s |
| 0x611b21e8 | hook_rev | A bar's value list is top-down if its id is in table 0x6152d6fe. | rv_chk builds our slider bars top-down too. | editor.s |
| 0x611c296f | hook_rsi | The held-OK reset in the column's row event function (5052, 5396 to 5398). | cv_rsi also resets the Mix row and our own rows. | rgbcurves.inc |
| 0x611c29c2 | hook_inf | The row event function sends INFO to the row's panel for 5397 and 5398. | cv_inf also sends INFO to the Mix panel and cycles the film curve pages. | rgbcurves.inc |
| 0x611c3709 | hook_pg2 | Cursor to slot: cursor > 4 ? cursor - 5. | pg_mod uses cursor mod 5 so pages of 5 work for 11 rows. | editor.s |
| 0x611c3cb5 | hook_rsp | The held-OK reset's end: mov (20,sp),a0, movhu (32,sp),d0, movhu d0,(88,a0) (cursor place on screen). | rs_pos keeps the cursor's place when it still fits the index. | editor.s |
| 0x611c7922 | hook_blk | inc d3, add 68,a1, cmp d1,d3, lcs (grid line loop tail). | bl_tail computes the band's rects and colors in the first empty slots. | editor.s |
| 0x611cb24d | hook_crg | mov (8,sp),a0, mov (a0),d0, movbu d0,(9,a3) (store the ratio into the spec). | cr_spec maps a crop ratio to its base ratio so layouts and AF target draw. | crop.s |
| 0x611cb433 | hook_bgb | The grid builder 0x611cb359 calls 0x610fd8ef,[d2,d3,a2,a3],28 (line color read). | bl_gv returns our band colors. | editor.s |
| 0x611d04ec | hook_pu | Picture Mode update: mov (0x6037a360),d0. | cv_pu keeps the rgb-curves and mix rows on, shows the panel anew after cv_gx opened the page again, then pu_hook. | editor.s |
| 0x611d059c | hook_pe | The Picture Mode update's end: mov (12,sp),d0, cmp 0,d0, bne 0x611d05b2. | gr_end gives the holder its bottom bar back after the new row's values publish. | editor.s |
| 0x611d07a4 | hook_pg | Left column window: 2 pages of 5 rows max. | pg_fix pages of 5 rows, as many as needed. | editor.s |
| 0x611d0be0 | hook_arw | Scroll arrows: up on page 2, down on page 1. | pg_arw shows the arrows for more than two pages. | editor.s |
| 0x611d1035 | hook_bar | Bar setup: cmp 59,d0, beq, cmp 5399,d0, beq, bra 0x611d1092 (no value). | rw_bar sets Blacks and Whites bar value and the -5..+5 ends. | editor.s |
| 0x611d1041 | hook_rng | The Sharpness slider bar setup: call facade, mov 7,d0, bra (range -2..+2). | sl_rng gives -5..+2 on COLOR 1 to 4, else stock. | editor.s |
| 0x611d10fb | hook_dot | The slider dot: mov (8,sp),a0, mov a2,d1, mul 155,d1. | bz_dot runs bz_page on the Border row, then sl_dot. | editor.s |
| 0x611d16b4 | hook_rda | Readout sign glyph lookup: cmp 1011, beq, cmp 5397, beq, bra. | rd_a adds Blacks and Whites to the -5..+5 table. | editor.s |
| 0x611d1725 | hook_rdb | Readout digit glyph lookup, as the sign lookup. | rd_b adds Blacks and Whites to the -5..+5 table. | editor.s |
| 0x611d1982 | hook_lc | Left-column id lookup: cmp 5400,d0, beq 0x611d19ac, bra 0x611d19b4. | gr_lc searches our grain table gr_tab for Film Grain Effect. | editor.s |
| 0x611d33d8 | hook_lv2 | mov 2664,a2, add d3,a2 in the viewfinder level updater (shutter speed and ISO buffers). | hz_h2 puts the dial's mark on shutter speed and ISO after the level. | level.s |
| 0x611d5187 | hook_rg3 | mov 269,d0, calls (a2): Image Aspect read for the area choice in a third shooting screen. | cr_rb hands 5:4 on as 4:3, XPan and 21:9 as 16:9. | crop.s |
| 0x611e429e | hook_rg1 | mov 269,d0, calls (a2): Image Aspect read for the area choice in the position guide 0x611e4221. | cr_rb hands 5:4 on as 4:3, XPan and 21:9 as 16:9. | crop.s |
| 0x611e44d7 | hook_bgc | The grid builder 0x611e4221 makes the same line color read. | bl_gv returns our band colors. | editor.s |
| 0x611eabe5 | hook_rg2 | mov 269,d0, calls (a2): Image Aspect read for the area choice in the second panel layout's guide 0x611eab68. | cr_rb hands 5:4 on as 4:3, XPan and 21:9 as 16:9. | crop.s |
| 0x611eae1e | hook_bgd | The grid builder 0x611eab68 makes the same line color read. | bl_gv returns our band colors. | editor.s |
| 0x611f965a | hook_cz3 | add 0x61577278,a1 (size record in the Image Aspect screen builder 0x611f9572). | cr_szr uses our size records for 5:4, XPan and 21:9. | crop.s |
| 0x6120b698 | hook_fv | mov (20,sp),a0, mov a3,d0, movbu d0,(a0) when the version page opens. | fv_add adds our own line to the firmware version page. | fwver.s |
| 0x6122bc2d | hook_rc1 | mov 269,d0, calls (a2): Image Aspect read for the area choice in sequential shooting. | cr_rb hands 5:4 on as 4:3, XPan and 21:9 as 16:9. | crop.s |
| 0x6122c2ba | hook_rc2 | mov 269,d0, calls (a2): Image Aspect read for the area choice in sequential shooting. | cr_rb hands 5:4 on as 4:3, XPan and 21:9 as 16:9. | crop.s |
| 0x6122c348 | hook_rc3 | mov 269,d0, calls (a2): Image Aspect read for the area choice in sequential shooting. | cr_rb hands 5:4 on as 4:3, XPan and 21:9 as 16:9. | crop.s |
| 0x6122d5b9 | hook_df1 | Screen state filler 0x6122d04b: mov (68,sp),d0, cmp 4,d0, beq +6. | ds_f1 picks the position 1 or 2 Dial Function settings for the dial jobs. | dialswap.s |
| 0x6122d67c | hook_df2 | Screen state filler 0x6122d04b: mov (68,sp),d0, cmp 4,d0, beq +6. | ds_f2 picks the position 1 or 2 Dial Function settings for the dial jobs. | dialswap.s |
| 0x6122d73f | hook_df3 | Screen state filler 0x6122d04b: mov (68,sp),d0, cmp 4,d0, beq +6. | ds_f3 picks the position 1 or 2 Dial Function settings for the dial jobs. | dialswap.s |
| 0x6122d802 | hook_df4 | Screen state filler 0x6122d04b: mov (68,sp),d0, cmp 4,d0, beq +6. | ds_f4 picks the position 1 or 2 Dial Function settings for the dial jobs. | dialswap.s |
| 0x6122d8c5 | hook_df5 | Screen state filler 0x6122d04b: mov (44,sp),d0, cmp 4,d0, beq +6. | ds_f5 picks the position 1 or 2 Dial Function settings for the dial jobs. | dialswap.s |
| 0x6122d986 | hook_df6 | Screen state filler 0x6122d04b: mov (44,sp),d0, cmp 4,d0, beq +6. | ds_f6 picks the position 1 or 2 Dial Function settings for the dial jobs. | dialswap.s |
| 0x6122da47 | hook_df7 | Screen state filler 0x6122d04b: mov (44,sp),d0, cmp 4,d0, beq +6. | ds_f7 picks the position 1 or 2 Dial Function settings for the dial jobs. | dialswap.s |
| 0x6122db08 | hook_df8 | Screen state filler 0x6122d04b: mov (44,sp),d0, cmp 4,d0, beq +6. | ds_f8 picks the position 1 or 2 Dial Function settings for the dial jobs. | dialswap.s |
| 0x6122db7e | hook_df9 | Screen state filler 0x6122d04b: mov (44,sp),d0, cmp 4,d0, beq +6. | ds_f9 picks the position 1 or 2 Dial Function settings for the dial jobs. | dialswap.s |
| 0x6123043d | hook_si | mov 0x62ceeb54,a0 in the screen info updater. | si_upd clears items the screen should not show. | screeninfo.s |
| 0x6123825e | hook_bga | The grid builder 0x612380bf calls 0x610fd8ef,[d2,d3,a2,a3],28 (line color read). | bl_gv returns our band colors. | editor.s |
| 0x6124433d | hook_dm1 | mov (68,sp),d0, cmp 4,d0, beq 0x61244369 in the Dial Function builder. | ds_m1 picks position 1 or 2 tables. | dialswap.s |
| 0x61244ae3 | hook_dm2 | mov (68,sp),d0, cmp 4,d0, beq 0x61244b0f in the Dial Function builder. | ds_m2 picks position 1 or 2 tables. | dialswap.s |
| 0x61245084 | hook_dm3 | mov (156,sp),d0, cmp 4,d0, beq 0x612450b2 in the Dial Function builder. | ds_m3 picks position 1 or 2 tables. | dialswap.s |
| 0x6125becc | hook_pme | Picture Mode's event handler start: movm [d2,a2,a3],(sp), add -60,sp. | cv_ev handles the rgb-curves rows' events, then pm_ev. | editor.s |
| 0x6128b1d3 | hook_stw | A text widget's string id from d0: call 0x6128ab86,[],4, jmp 0x6128b2c6. | fl_stw draws the film's name for the Color Profile panel title. | editor.s |
| 0x6128f5ab | hook_msr1* | mov 0x6037e2c4,d0, bra 0x6128f628 (Dial Function screen A page, exposure comp.). | ls_rg handles the register read for our dial function. | minss.s |
| 0x6128f5ba | hook_msr2* | mov 0x6037e2fc,d0, bra 0x6128f628 (Dial Function screen A page, flash comp.). | ls_rg handles the register read for our dial function. | minss.s |
| 0x61291370 | hook_cam | The AF target move 0x61291330's area key: mov 0x615f11be,d1. | cr_akm gives the move the crop's key. | crop.s |
| 0x6129212f | hook_cak | The AF target screens' area lookup 0x6129212b: mov 0x615ee5c0,a2 (the area table). | cr_akr looks the area up in a copy with rows for XPan, 21:9 and 5:4. | crop.s |
| 0x612926ad | hook_caq | The AF target step 0x612926b2's key: mov d2,d0; extbu d0; ret [d2,d3,a2],32. | cr_akq gives the step the crop's key (also at the half-size area, setting 34). | crop.s |
| 0x6129ba07 | hook_pmod | COLOR profile changed?: clr d3, mov 0x6037ec10,a2. | fl_pmod makes a COLOR holding a film follow its own settings flag, else ed_pmod. | editor.s |
| 0x612a8db3 | hook_tch | A touch re-arms the idle timer: call 0x612970e8,[d2,d3],12 (d0 timer id, d1 ms). | s_tch extends Picture Mode's touch timer from 8000 to 30000 ms. | editor.s |
