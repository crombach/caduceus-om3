/* The films' own code in the #203 prototype (proto.py). A test build, not for use.
 * A film's values are 18 signed bytes in the order of the stock table IDS. They are in SAVED, in the unused end of the
 * camera's settings image, and are read and written with the camera's own routines, so the camera saves them.
 * proto.py gives the linker the stock routines: the assembler does not make a call to a fixed address relative.
 *   value_get     d0 setting id -> d0 value
 *   value_set     d0 setting id, d1 value
 *   value_default d0 setting id, a0 the settings manager -> d0 value
 *   refresh       d0 settings set, d1 picture mode: fills the current settings
 *   store_get     d0 type, d1 index, a0 table -> d0 value
 *   store_set     the same and a1 value: marks the settings as changed when d0 is a setting's id that is saved
 *   screen_get    d0 setting id -> d0 value, the screens' read
 *   language      -> d0 the language
 *   photo_tag     d0 group, d1 tag, a0 a copy to make or 0, a1 its size -> a0 the tag's text in the photo shown, or 0
 *   set_choice    a0 widget, d0 which of its pictures
 * and the places the pictures go on from: WHEEL_*, PANEL_*, and STAR_JOIN. */
 .set IDS, 0x6037ec10              /* stock: 18 x {54, setting id}, COLOR 1's settings */
 .set N_IDS, 18
 .set FIRST_ID, 904                /* the lowest and the highest id in IDS */
 .set LAST_ID, 978
 .set PICTURE_MODE, 111
 .set UI_PSW, 0xa32d9d0d           /* stock: the photo / movie / S&Q switch, one byte */
 .set PHOTO_SWITCH, 2
 .set LIST_KEY, -8                 /* at the list load: the shooting mode (setting 26) of the list, from a2 */
 .set VIDEO_MODE_1, 76             /* stock's video shooting modes, as flashed_load.s has them */
 .set VIDEO_MODE_2, 77
 .set VIDEO_MODE_3, 89
 .set VIDEO_MODE_4, 90
 .set LAST_COLOR_ID, 1111
 .set VIDEO_COLOR, TEMPLATE_COLOR  /* what video gets for a film, as flashed_load.s */
 .set GUI_MENU, 0x0b                /* the GUI state's parent: the menus, and 5 to 7 playback */
 .set GUI_PLAYBACK, 5
 .set GUI_PLAYBACK_LAST, 7
 .set N_TICKS, 2 * N_FILMS        /* the setting ids from SHOW on: is a film shown, then does ART BKT take it */
 .set ENGINE_COLOR, 11
 .set SIGNED_BYTE, 34041          /* a stock setting's id: its low bits say signed bytes */
 .set N_SATURATIONS, 12
 .set WHEEL_CURSOR, 2197          /* COLOR 1's chosen color on the wheel page */
 .set PANEL_CURSOR, 1120          /* and in the other wheel picture */
 .text

/* film_init: the films' values as built into the camera's settings, when what is there is not of these films.
 * `call film_init,[d2,d3,a2],16`. The word that names the films stands at the start of both and goes in last. film_build
 * puts them in at any time. */
film_init:
 mov (SAVED),d0
 mov (BUILT),d1
 cmp d0,d1
 beq 9f
film_build:
 mov N_SAVED,d2
1:
 add -1,d2
 mov BUILT,a0
 movbu (d2,a0),d0
 extb d0
 mov d0,a1
 mov d2,d1
 mov SIGNED_BYTE,d0
 mov SAVED,a0
 call store_set,[d2,d3,a2,a3],40
 cmp 0,d2
 bne 1b
9:
 ret [d2,d3,a2],16

/* all_reset: in place of 0x60bb5025's call of ALL_RESET_NEXT, as Initialize All Settings has every setting at its default. */
 .global all_reset
all_reset:
 call film_build,[d2,d3,a2],16
 jmp ALL_RESET_NEXT

/* film_index: d0 = setting id -> d0 = its place in SAVED for the film that is on, d1 = the film's picture mode.
 * d0 = 0: not a film's setting, or no film is on. `call film_index,[d2,d3],12`. */
film_index:
 movbu (TEMPLATE_OWN),d1          /* color_edited asks about COLOR 1 itself */
 cmp 0,d1
 bne 9f
 cmp FIRST_ID,d0                  /* nearly every read of a menu is another setting */
 bcs 9f
 cmp LAST_ID,d0
 bhi 9f
 mov IDS + 4,a0
 clr d2
1:
 mov (a0),d1
 cmp d1,d0
 beq 2f
 add 8,a0
 inc d2
 cmp N_IDS,d2
 bcs 1b
9:
 clr d0
 ret [d2,d3],12
2:
 mov PICTURE_MODE,d0
 call value_get,[d2,d3,a2,a3],20
 mov d0,d3
 cmp FIRST_PM,d3
 bcs 9b
 cmp LAST_PM,d3
 bhi 9b
 call film_init,[d2,d3,a2],16
 mov d3,d1
 mov d3,d0
 add -FIRST_PM,d0
 mov N_IDS,d3
 mul d3,d0
 add d2,d0
 add SAVED_VALUES,d0
 ret [d2,d3],12

/* film_tick: d1 = a setting's place from SHOW on -> d0 = 1 or 0. `call film_tick,[d2,d3],12`. The flags of the first
 * N_FILMS are 1 for hidden, so they read the other way around. */
film_tick:
 mov d1,d2
 call film_init,[d2,d3,a2],16
 mov d2,d1
 add SAVED_HIDDEN,d1
 mov SIGNED_BYTE,d0
 mov SAVED,a0
 call store_get,[d2,d3],12
 cmp N_FILMS,d2
 bcc 1f
 xor 1,d0
1:
 ret [d2,d3],12

/* film_set_tick: the same d1, d0 = 1 or 0. `call film_set_tick,[d2,d3],12`. The camera then does what it does after
 * COLOR 1's setting: it leaves a profile that is on and hidden. */
film_set_tick:
 mov d0,d3
 mov d1,d2
 call film_init,[d2,d3,a2],16
 cmp N_FILMS,d2
 bcc 1f
 xor 1,d3
1:
 mov d3,a1
 mov d2,d1
 add SAVED_HIDDEN,d1
 mov SIGNED_BYTE,d0
 mov SAVED,a0
 call store_set,[d2,d3,a2,a3],40
 mov TEMPLATE_SHOWN,d3
 cmp N_FILMS,d2
 bcs 2f
 mov TEMPLATE_BRACKETED,d3
2:
 mov d3,d0
 call after_set,[d2,d3,a2,a3],32
 mov d3,d0
 call tell_set,[d2],8
 ret [d2,d3],12

/* film_get: in place of 0x603f0111's body, the menus' read. d0 = setting id -> d0.
 * KIND_111 and KIND + id read a picture mode setting as the kind of profile it is: COLOR 1 for each film. The code that
 * only asks what a profile can do reads those (proto.py's KIND_READS), and so needs no film of its own. */
 .global film_get
film_get:
 exthu d0
 cmp KIND_111,d0
 bne 1f
 mov KIND + PICTURE_MODE,d0
1:
 mov d0,d1
 add -KIND,d1
 cmp KIND_IDS,d1
 bcc 2f
 mov d1,d0
 call value_get,[d2,d3,a2,a3],20
 mov d0,d1
 add -FIRST_PM,d1
 cmp LAST_PM - FIRST_PM,d1
 bhi 1f
 mov TEMPLATE_PM,d0
1:
 ret [],4
2:
 add KIND - SHOW,d1
 cmp N_TICKS,d1
 bcc film_value
 cmp N_FILMS,d1
 bcc 3f
 movbu (UI_PSW),d0                /* video and S&Q have COLOR 1 to 4 only: there a film reads hidden, so stock lists */
 cmp PHOTO_SWITCH,d0              /* and steps leave it out. The menus' tick page and playback's edits still see */
 beq 3f                           /* the tick */
 mov (GUI_STATE),a0
 cmp 0,a0
 beq 4f
 movbu (a0),d0
 cmp GUI_MENU,d0
 beq 3f
 add -GUI_PLAYBACK,d0
 cmp GUI_PLAYBACK_LAST-GUI_PLAYBACK,d0
 bls 3f
4:
 clr d0
 ret [],4
3:
 call film_tick,[d2,d3],12
 ret [],4
film_value:
 add -4,sp
 mov d0,(4,sp)
 call film_index,[d2,d3],12
 cmp 0,d0
 beq 1f
 mov d0,d1
 mov SIGNED_BYTE,d0
 mov SAVED,a0
 add 4,sp
 call store_get,[d2,d3],12
 ret [],4
1:
 mov (4,sp),d0
 add 4,sp
 call value_get,[d2,d3,a2,a3],20
 ret [],4

/* film_set: in place of 0x603f011a's body, the menus' write. d0 = setting id, d1 = value. */
 .global film_set
film_set:
 exthu d0
 mov d0,a0
 add -SHOW,d0
 cmp N_TICKS,d0
 bcc 2f
 mov d1,a0
 mov d0,d1
 mov a0,d0
 call film_set_tick,[d2,d3],12
 clr d0
 ret [],4
2:
 mov a0,d0
 add -8,sp
 mov d0,(4,sp)
 mov d1,(8,sp)
 call film_index,[d2,d3],12
 cmp 0,d0
 beq 1f
 mov (8,sp),a1
 mov d1,(8,sp)
 mov d0,d1
 mov SIGNED_BYTE,d0
 mov SAVED,a0
 call store_set,[d2,d3,a2,a3],40
 clr d0
 mov (8,sp),d1
 add 8,sp
 call refresh,[d2],160
 clr d0
 ret [],4
1:
 mov (4,sp),d0
 mov (8,sp),d1
 add 8,sp
 call value_set,[d2,d3,a2],16
 ret [],4

/* show_next and show_previous: at 0x603f12bb and 0x603f140e, `call ..,[d2,d3,a2,a3],100`: a step of a setting's value from
 * a menu, d0 = id -> d0 = the new value. A film's tick has two values. */
 .macro SHOW_STEP name, join
 .global \name
\name:
 exthu d0
 mov d0,d2
 add -SHOW,d2
 cmp N_TICKS,d2
 bcs show_step
 mov d0,a2
 mov 2,d1
 jmp \join
 .endm
 SHOW_STEP show_next, NEXT_JOIN
 SHOW_STEP show_previous, PREVIOUS_JOIN
show_step:
 mov d2,d1
 call film_tick,[d2,d3],12
 xor 1,d0
 mov d0,d3
 mov d2,d1
 call film_set_tick,[d2,d3],12
 mov d3,d0
 ret [d2,d3,a2,a3],100

/* film_default: in place of GetDefault's call of value_default. d0 = setting id -> d0 = the film's value as built. */
 .global film_default
film_default:
 exthu d0
 mov d0,d1
 add -SHOW,d1
 cmp N_TICKS,d1
 bcc 2f
 clr d0
 cmp N_FILMS,d1
 bcc 1f
 inc d0
1:
 ret [],4
2:
 add -8,sp
 mov d0,(4,sp)
 mov a0,(8,sp)
 call film_index,[d2,d3],12
 cmp 0,d0
 beq 1f
 mov BUILT,a0
 movbu (d0,a0),d0
 extb d0
 add 8,sp
 ret [],4
1:
 mov (4,sp),d0
 mov (8,sp),a0
 add 8,sp
 call value_default,[],4
 ret [],4

/* mode_load: in place of the flashed video_load at the settings list load (0x60404a58), with the card code in. Same
 * registers: d0, d1 = the stored-set read's id and set, a3 = the entry {id, set}, a2 = its table entry + 8.
 * `call mode_load,[d2],8`. A COLOR's profile number is the last COLOR (1111), one slot for every shooting mode. Video
 * and S&Q know COLOR 1 to 4 only, so a COLOR picked there replaces the photo film's number in it. The load into video
 * keeps the film's number, and the next load into another mode gives it back in place of a COLOR's. In memory only, so
 * nothing is written at a switch: a start after power off in video takes what video had. */
 .global mode_load
mode_load:
 movhu (a3),d2
 cmp LAST_COLOR_ID,d2
 beq 1f
 jmp video_load
1:
 movhu (LIST_KEY,a2),d2
 cmp VIDEO_MODE_1,d2
 beq 2f
 cmp VIDEO_MODE_2,d2
 beq 2f
 cmp VIDEO_MODE_3,d2
 beq 2f
 cmp VIDEO_MODE_4,d2
 beq 2f
 call video_load,[d2],8
 movbu (KEPT_COLOR),d1
 cmp 0,d1
 beq 9f
 clr d2
 movbu d2,(KEPT_COLOR)
 mov d0,d2
 add -FIRST_COLOR,d2
 cmp N_FILMS,d2
 bcs 9f
 mov d1,d0
 bra 9f
2:
 call bank_get,[d2],8
 mov d0,d2
 add -FIRST_COLOR,d2
 cmp N_FILMS,d2
 bcc 9f
 movbu d0,(KEPT_COLOR)
 mov VIDEO_COLOR,d0
9:
 ret [d2],8

/* film_refresh: the refresh comes here first with the card code in. d2 = picture mode, d3 = 0: kept. */
 .global film_refresh
film_refresh:
 call film_init,[d2,d3,a2],16
 jmp refresh_mode

/* The wheel pictures take the 12 saturations and the chosen color by COLOR number (d0), and know 1..4 only.
 * SATURATIONS: d0 = COLOR number -> a film's 12 as bytes at (\at,sp), or on to \other. */
 .macro SATURATIONS at, other
 add -FIRST_COLOR,d0
 cmp LAST_PM - FIRST_PM,d0
 bls 1f
 jmp \other
1:
 mov N_IDS,d1
 mul d1,d0
 add SAVED + SAVED_VALUES,d0
 mov d0,a0
 mov sp,a1
 add \at,a1
 mov N_SATURATIONS,d1
2:
 movbu (a0),d0
 movbu d0,(a1)
 inc a0
 inc a1
 add -1,d1
 bne 2b
 .endm

/* star_film: in place of 0x61247500, the picture of an edited COLOR's '*' on the shooting screen: 53 on for COLOR 1..4.
 * A film takes COLOR 1's, which film_picture answers. Leaves d1 = 1, as stock. */
 .global star_film
star_film:
 mov (24,sp),d0
 cmp FIRST_COLOR,d0
 bcs 1f
 mov TEMPLATE_COLOR,d0
1:
 add 52,d0
 mov 1,d1
 jmp STAR_JOIN

/* wheel_film: in place of 0x60b1d0a9, the wheel page's picture. */
 .global wheel_film
wheel_film:
 cmp 4,d0
 bne 1f
 jmp WHEEL_COLOR_4
1:
 SATURATIONS 160, WHEEL_NONE
 mov WHEEL_CURSOR,d0
 call screen_get,[],4
 movbu d0,(172,sp)
 mov sp,a0
 mov a0,d2
 add 160,d2
 jmp WHEEL_JOIN

/* panel_film: in place of 0x60cce964, a second picture of the same 13 bytes. */
 .global panel_film
panel_film:
 cmp 3,d0
 bne 1f
 jmp PANEL_COLOR_3
1:
 SATURATIONS 44, PANEL_COLOR_4
 mov PANEL_CURSOR,d0
 call screen_get,[],4
 movbu d0,(56,sp)
 mov sp,a3
 add 44,a3
 jmp PANEL_JOIN

/* The menus look a picture mode up in tables of {value, what it stands for}. FILM_ROW: d0 = the value, d1 = the table's
 * rows, a1 = the table: on to \stock unless the value is a film's and the table is one of picture modes without films:
 * COLOR 1, 2 and 3 in a row. Then a0 = COLOR 1's row. Uses d2, d3. */
 .macro FILM_ROW size, stock
 mov d0,d2
 add -FIRST_PM,d2
 cmp LAST_PM - FIRST_PM,d2
 bhi \stock
 mov a1,a0
 mov d1,d3
1:
 add -1,d3
 cmp 2,d3                         /* two more rows after this one */
 blt \stock
 mov (a0),d2
 cmp TEMPLATE_PM,d2
 bne 2f
 mov (\size,a0),d2
 cmp TEMPLATE_PM + 1,d2
 bne 2f
 mov (2 * \size,a0),d2
 cmp TEMPLATE_PM + 2,d2
 beq 3f
2:
 add \size,a0
 bra 1b
3:
 .endm

/* row_label: at 0x611c7785, {value, type, id, text}. A film's row is its own (NAME_ROWS, ROW_ROWS, CELL_ROWS), with its name where COLOR 1's
 * has the name, else with its picture: the small one of the open row, or the list's. A table with other pictures (the RAW
 * and JPEG edits') has rows for the films. */
 .global row_label
row_label:
 mov a0,(4,sp)
 FILM_ROW 12, 8f
 movhu (6,a0),d2
 mov NAME_ROWS,d3
 cmp TEMPLATE_NAME,d2
 beq 4f
 mov ROW_ROWS,d3
 cmp ROW_PICTURE,d2
 beq 4f
 mov CELL_ROWS,d3
 cmp CELL_PICTURE,d2
 bne 8f
4:
 add -FIRST_PM,d0
 mov 12,d2
 mul d2,d0
 add d3,d0
 mov d0,a1
 mov (a1),d0
 mov 1,d1
8:
 clr d2
 clr d3
 cmp d2,d1
 jmp ROW_LABEL_JOIN

/* row_word, row_half and row_byte: in place of 0x611c7738, 0x611c7751 and 0x611c776b, {value, what it stands for}. */
 .macro ROW_ID name, store
 .global \name
\name:
 FILM_ROW 8, 8f
 mov (4,a0),d2
 mov NAME_IDS - FIRST_PM,d3
 cmp TEMPLATE_NAME,d2
 beq 6f
 mov ROW_PICTURES - FIRST_PM,d3
 cmp ROW_PICTURE,d2
 beq 6f
 mov CELL_PICTURES - FIRST_PM,d3
 cmp CELL_PICTURE,d2
 bne 7f
6:
 add d3,d0
 mov (12,sp),a0
 \store d0,(a0)
 retf [d2,d3],8
7:
 mov a0,a1
 mov TEMPLATE_PM,d0
 mov 1,d1
8:
 cmp 0,d1
 beq 9f
 mov (a1),d2
 cmp d2,d0
 beq 5f
 add 8,a1
 add -1,d1
 bra 8b
5:
 mov (12,sp),a0
 mov (4,a1),d0
 \store d0,(a0)
9:
 retf [d2,d3],8
 .endm
 ROW_ID row_word, mov
 ROW_ID row_half, movhu
 ROW_ID row_byte, movbu

/* reset_rows: at 0x611c3bf8, which of a profile's settings a held OK resets. d0 = the picture mode picked. */
 .global reset_rows
reset_rows:
 mov d0,d1
 add -FIRST_PM,d1
 cmp LAST_PM - FIRST_PM,d1
 bhi 1f
 mov TEMPLATE_PM,d0
1:
 mov d0,(28,sp)
 clr d1
 mov d1,(12,sp)
 jmp RESET_ROWS_JOIN

/* color_edited: at 0x6129ba07, d0 = picture mode -> d0 = 1 when a COLOR's values are not the default ones. */
 .global color_edited
color_edited:
 mov d0,d1
 add -FIRST_PM,d1
 cmp LAST_PM - FIRST_PM,d1
 bhi 1f
 mov d1,d0
 call film_edited,[d2,d3],12
 ret [d2,d3,a2],16
1:
 cmp TEMPLATE_PM,d0
 beq 2f
 clr d3
 mov COLOR_1_IDS,a2
 jmp COLOR_EDITED_JOIN
/* COLOR 1's '*' asks about COLOR 1's own values, not the film's that its ids give while a film is on: stock's loop
 * (0x6129ba30) with TEMPLATE_OWN set. */
2:
 mov 1,d0
 movbu d0,(TEMPLATE_OWN)
 clr d3
 clr d2
 mov IDS,a2
3:
 mov (4,a2),d0
 call IS_DEFAULT,[d2,d3,a2],24
 cmp d3,d0
 bne 4f
 mov 1,d3
 bra 5f
4:
 inc d2
 add 8,a2
 cmp N_IDS,d2
 bcs 3b
5:
 clr d0
 movbu d0,(TEMPLATE_OWN)
 mov d3,d0
 ret [d2,d3,a2],16

/* edit_shown: at 0x612cd139, the RAW and JPEG edits' lists: d2 = picture mode, d3 = the id of the setting that shows it. */
 .global edit_shown
edit_shown:
 exthu d3
 mov d2,d0
 add -FIRST_PM,d0
 cmp N_FILMS,d0
 bcc 1f
 mov d0,d3
 add SHOW,d3
1:
 cmp 3200,d3                      /* stock: no setting */
 jmp EDIT_SHOWN_JOIN

/* bracketed: d0 = 0..: the film to start at, d1 = the film that is on -> d0 = the next film that ART BKT takes besides
 * that one, or N_FILMS. Keeps d1. `call bracketed,[d2,d3],12`. */
bracketed:
 mov d0,d2
 mov d1,d3
 call film_init,[d2,d3,a2],16
 mov d2,d0
 mov d3,d1
 mov SAVED + SAVED_BRACKETED,a0
1:
 cmp N_FILMS,d0
 bcc 9f
 cmp d1,d0
 beq 2f
 movbu (d0,a0),d2
 cmp 0,d2
 bne 9f
2:
 inc d0
 bra 1b
9:
 ret [d2,d3],12

/* ART BKT takes the profile that is on and then the ticked ones, MAX_BRACKET in all. The camera lists them three times, and
 * the films go in after the others in each. bracket_record: at 0x60560d67, a photo's record. (20,sp) = the record,
 * (24,sp) and (27,sp) = the mode and COLOR number that are on, d3 = the entries so far. An entry is as 0x60560e9c makes
 * COLOR 1 to 4's. */
 .set MAX_BRACKET, 48
 .set BRACKET_ENTRIES, 38252      /* in the record */
 .set BRACKET_ENTRY, 44           /* bytes */
 .macro PUT from, to
 movbu (\from,a0),d0
 movbu d0,(\to,a2)
 .endm
 .macro PUT_HALF from, to
 movbu (\from,a0),d0
 extb d0
 movhu d0,(\to,a2)
 .endm
 .global bracket_record
bracket_record:
 extbu d3
 movbu (27,sp),d1
 movbu (24,sp),d0
 cmp ENGINE_COLOR,d0
 beq 1f
 clr d1
1:
 add -FIRST_COLOR,d1
 mov d1,a3
 clr d0
2:
 mov a3,d1
 call bracketed,[d2,d3],12
 cmp N_FILMS,d0
 bcc 9f
 cmp MAX_BRACKET,d3
 bcc 9f
 mov d0,d2
 mov N_IDS,d1
 mul d1,d0
 add SAVED + SAVED_VALUES,d0
 mov d0,a0
 mov d3,d0
 mov BRACKET_ENTRY,d1
 mul d1,d0
 add BRACKET_ENTRIES,d0
 mov (20,sp),a2
 add d0,a2
 mov ENGINE_COLOR,d0
 movbu d0,(a2)
 mov d2,d0
 add FIRST_COLOR,d0
 movbu d0,(13,a2)
 PUT_HALF 17, 2                   /* contrast */
 PUT_HALF 16, 4                   /* sharpness */
 PUT 15, 38                       /* shadows */
 PUT 13, 39                       /* highlights */
 PUT 14, 40                       /* midtones */
 PUT 12, 43                       /* shading */
 .irp n, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11
 PUT_HALF \n, 14 + 2 * \n
 .endr
 inc d3
 mov d2,d0
 inc d0
 bra 2b
9:
 mov (20,sp),a1
 mov BRACKET_ENTRY,d0
 mul d0,d3
 jmp BRACKET_RECORD_JOIN

/* bracket_count: at 0x60cc0e8e, a menu's list of running numbers. a3 = the list, a2 = where its length is, d3 = the picture
 * mode that is on. The camera's own next number is one short after its last profile, so a number is its place + 1. */
 .global bracket_count
bracket_count:
 add -FIRST_PM,d3
 clr d0
1:
 mov d3,d1
 call bracketed,[d2,d3],12
 cmp N_FILMS,d0
 bcc 9f
 movhu (a2),d1
 cmp MAX_BRACKET,d1
 bcc 9f
 mov d1,d2
 inc d2
 movhu d2,(a2)
 add d1,d1
 movhu d2,(d1,a3)
 inc d0
 bra 1b
9:
 movhu (a2),d0
 clr d1
 add d0,d0
 movhu d1,(d0,a3)
 jmp BRACKET_COUNT_JOIN

/* bracket_count_2: at 0x60cebea7, the same without the profile that is on. a2 = the list, d2 = its length, a3 = the
 * picture mode that is on. */
 .global bracket_count_2
bracket_count_2:
 mov a3,d0
 add -FIRST_PM,d0
 mov d0,a3
 exthu d2
 clr d0
1:
 mov a3,d1
 call bracketed,[d2,d3],12
 cmp N_FILMS,d0
 bcc 9f
 cmp MAX_BRACKET - 1,d2
 bcc 9f
 mov d2,d1
 add d1,d1
 inc d2
 movhu d2,(d1,a2)
 inc d0
 bra 1b
9:
 mov d2,d0
 add d0,d0
 clr d1
 movhu d1,(d0,a2)
 jmp BRACKET_COUNT_2_JOIN

/* film_text: at 0x610f56a6, the texts by id: d0 = id -> a0 = UTF-16. The films' are at TEXTS in the order of their ids. */
 .global film_text
film_text:
 exthu d0
 mov d0,d2
 add -NAME_IDS,d2
 cmp N_TEXTS,d2
 bcc 1f
 mov TEXT_SIZE,d1
 mul d1,d2
 add TEXTS,d2
 mov d2,a0
 ret [d2],8
1:
 mov d0,d2
 call language,[],0
 jmp TEXT_JOIN

/* film_edited: `call film_edited,[d2,d3],12`, d0 = 0..: the film -> d0 = 1 when its values are not as built. */
film_edited:
 mov d0,d2
 call film_init,[d2,d3,a2],16     /* the first read after the card code is in may come before any other */
 mov d2,d0
 mov N_IDS,d1
 mul d1,d0
 mov d0,d2
 add SAVED + SAVED_VALUES,d0
 mov d0,a0
 add BUILT + SAVED_VALUES,d2
 mov d2,a1
 mov N_IDS,d3
1:
 movbu (a0),d0
 movbu (a1),d1
 cmp d0,d1
 bne 2f
 inc a0
 inc a1
 add -1,d3
 bne 1b
 clr d0
 ret [d2,d3],12
2:
 mov 1,d0
 ret [d2,d3],12

/* film_picture: at 0x610f5611, `call ..,[],0`: d0 = picture id -> a0 = its slot. The films' ids are at PICTURES, by style
 * (pictures.py) and film. The list's gets its '*' here. COLOR 1's pictures of the profile that is on (NOW_PICTURES) are
 * the film's while a film is on, with a '*' when it is edited. In playback COLOR 1..4's (PHOTO_FIRST) are the photo's. */
 .global film_picture
film_picture:
 exthu d0
 cmp 0,d0
 bne 1f
 mov 0,a0
 retf [],0
1:
 mov d0,d1
 add -PICTURES,d1
 cmp N_PICTURES,d1
 bcs film_own
 mov d0,d1
 add -PHOTO_FIRST,d1
 cmp N_COLORS,d1
 bcc 6f
 mov (GUI_STATE),a0               /* 5..7: playback and the review of a shot */
 cmp 0,a0
 beq 7f
 movbu (a0),d1
 add -5,d1
 cmp 2,d1
 bhi 7f
 movbu (PHOTO_FILM),d1
 cmp 0,d1
 bne 8f
 jmp PICTURE_JOIN
8:
 mov NOW_STYLE * N_FILMS - 1,d0
 add d1,d0
 asl2 d0
 add SLOTS,d0
 mov d0,a0
 retf [],0
7:
 clr d1
 movbu d1,(PHOTO_FILM)
6:
 mov d0,d1
 add -NOW_FIRST,d1
 cmp NOW_LAST - NOW_FIRST,d1
 bls 2f
 jmp PICTURE_JOIN
2:
 movm [d2,d3],(sp)
 add -12,sp
 mov mdr,d1
 mov d1,(4,sp)
 mov d0,(8,sp)
 mov NOW_PICTURES,a0
 clr d2
3:
 movhu (a0),d1
 cmp d1,d0
 beq 4f
 add 2,a0
 inc d2
 cmp 4,d2
 bcs 3b
 bra 5f
4:
 mov PICTURE_MODE,d0
 call value_get,[d2,d3,a2,a3],20
 add -FIRST_PM,d0
 cmp LAST_PM - FIRST_PM,d0
 bhi 5f
 mov d0,(8,sp)
 call film_edited,[d2,d3],12
 and 2,d2                         /* the first two are one style and its '*', and so are the last two */
 add NOW_STYLE,d2
 add d0,d2
 mov N_FILMS,d1
 mul d1,d2
 mov (8,sp),d0
 add d2,d0
 bra film_slot
5:
 mov (8,sp),d0
 mov (4,sp),d1
 mov d1,mdr
 add 12,sp
 movm (sp),[d2,d3]
 jmp PICTURE_JOIN
film_own:
 movm [d2,d3],(sp)
 add -12,sp
 mov mdr,d0
 mov d0,(4,sp)
 mov d1,d2
 mov d1,d0
 add -(CELL_PICTURES - PICTURES),d0
 cmp N_FILMS,d0
 bcc 1f
 call film_edited,[d2,d3],12
 cmp 0,d0
 beq 1f
 add N_FILMS,d2
1:
 mov d2,d0
film_slot:                        /* d0 = the picture's place */
 asl2 d0
 add SLOTS,d0
 mov d0,a0
 mov (4,sp),d1
 mov d1,mdr
 add 12,sp
 movm (sp),[d2,d3]
 retf [],0

/* photo_text: at 0x60457578, where the camera fills a photo's EXIF. (8,sp) = the photo's record, with its own picture
 * mode and COLOR number. A film's text goes into ImageDescription, else the zeros the camera has there. */
 .set RECORD_MODE, 37689          /* 11 = a COLOR */
 .set RECORD_COLOR, 37719
 .set RECORD_ORIENTATION, 37666   /* what the camera reads next */
 .set RECORD_DESCRIPTION, 0x5a8
 .global photo_text
photo_text:
 mov (8,sp),a0
 add -8,sp
 mov d1,(4,sp)
 mov a1,(8,sp)
 call describe,[],4
 mov (4,sp),d1
 mov (8,sp),a1
 add 8,sp
 mov (8,sp),a0
 movhu (RECORD_ORIENTATION,a0),d0
 jmp PHOTO_TEXT_JOIN

/* bracket_text: at 0x60548ca2, once ART BKT's frame k (k > 0) has its profile in the photo's record (a2). The EXIF fill
 * ran once, for frame 0, so the record still holds that frame's text: each frame gets its own here (camera, 2026-12-28).
 * The hook took movhu (BRACKET_HALF),d0. d1 is kept for 0x6055c734. */
 .global bracket_text
bracket_text:
 add -8,sp
 mov d1,(4,sp)
 mov a2,a0
 call describe,[],4
 mov (4,sp),d1
 add 8,sp
 movhu (BRACKET_HALF),d0
 jmp BRACKET_TEXT_JOIN

/* bracket_code: at 0x60549b45, where ART BKT's frame gets the maker-note code of its COLOR number (a0 = where it is) and
 * finds none: stock knows COLOR 1 to 4 only, logs, and puts 0. A film's frame gets COLOR 1's code instead, as a single
 * photo of a film gets from the EXIF fill (0x604568fb). */
 .set COLOR_1_CODE, 9
 .global bracket_code
bracket_code:
 movbu (a0),d0
 add -FIRST_COLOR,d0
 cmp N_FILMS,d0
 bcc 1f
 mov COLOR_1_CODE,d0
 jmp BRACKET_CODE_PUT
1:
 mov 1,d0                         /* stock's own steps from the hook on */
 mov d0,(4,sp)
 movbu (a0),d0
 jmp BRACKET_CODE_JOIN


/* describe: a0 = a photo's record. `call describe,[],4`: mul changes MDR, so not retf. */
describe:
 movbu (RECORD_MODE,a0),d0
 cmp ENGINE_COLOR,d0
 beq 1f
 clr d0
 bra describe_color
1:
 movbu (RECORD_COLOR,a0),d0
/* describe_color: a0 = a photo's record, d0 = its COLOR number, 0 for none. `call describe_color,[],4`. */
describe_color:
 mov PHOTO_TEXTS,a1
 add -FIRST_COLOR,d0
 cmp N_FILMS,d0
 bcc 1f
 inc d0                           /* the first text is the empty one */
 mov PHOTO_TEXT_SIZE,d1
 mul d1,d0
 add d0,a1
1:
 add RECORD_DESCRIPTION,a0
 mov PHOTO_TEXT_SIZE,d1
2:
 movbu (a1),d0
 movbu d0,(a0)
 inc a0
 inc a1
 add -1,d1
 bne 2b
 ret [],4

/* edit_profile: at 0x618e60c6, the end of the fill 0x618e580d, once a copy's record (a3) holds the profile it develops
 * with. Keeps that profile in EDIT_COLOR for edit_text: the source photo's record goes over the copy's after this. */
 .set RECORD_LAST, 37686
 .set EDIT_SET, 0x80
 .global edit_profile
edit_profile:
 movhu d0,(RECORD_LAST,a3)        /* the step the hook took */
 movbu (RECORD_MODE,a3),d0
 cmp ENGINE_COLOR,d0
 beq 1f
 clr d0
 bra 2f
1:
 movbu (RECORD_COLOR,a3),d0
2:
 or EDIT_SET,d0
 movbu d0,(EDIT_COLOR)
 jmp EDIT_FILLED

/* edit_text: at 0x618e57c3, an edited copy's record (a3) after the source photo's description went into it. (4,sp) = the
 * kind of edit. A copy developed since the last one names the profile edit_profile kept, Custom 2's (kind 2) too
 * (camera). A copy made without the fill keeps the source's film. */
 .global edit_text
edit_text:
 movbu (EDIT_COLOR),d0
 clr d1
 movbu d1,(EDIT_COLOR)
 btst EDIT_SET,d0
 beq 1f
 and ~EDIT_SET,d0
 mov a3,a0
 call describe_color,[],4
1:
 mov (4,sp),a0                    /* stock's own steps from the hook on: the jump took the first byte of cmp 7,d0 */
 movhu (a0),d0
 cmp 7,d0
 bne 2f
 jmp EDIT_TEXT_KIND_7
2:
 jmp EDIT_TEXT_DONE

/* edit_values: at 0x618e5ebc, a developed RAW's record (a3) gets its profile's values. a1 = where the COLOR number is. */
 .set RECORD_CONTRAST, 37654
 .set RECORD_SHARPNESS, 37648
 .set RECORD_SATURATIONS, 37694
 .set RECORD_SHADING, 37722
 .set RECORD_SHADOWS, 38221
 .set RECORD_HIGHLIGHTS, 38222
 .set RECORD_MIDTONES, 38223
 .global edit_values
edit_values:
 movbu (a1),d0
 mov d0,d1
 add -FIRST_COLOR,d1
 cmp N_FILMS,d1
 bcs 2f
 cmp 1,d0
 beq 1f
 jmp EDIT_COLOR_2
1:
 jmp EDIT_COLOR_1
2:
 mov N_IDS,d0
 mul d0,d1
 add SAVED + SAVED_VALUES,d1
 mov d1,a0
 mov a3,a2
 add RECORD_SHARPNESS,a2
 PUT_HALF 17, RECORD_CONTRAST - RECORD_SHARPNESS
 PUT_HALF 16, 0
 PUT 15, RECORD_SHADOWS - RECORD_SHARPNESS
 PUT 13, RECORD_HIGHLIGHTS - RECORD_SHARPNESS
 PUT 14, RECORD_MIDTONES - RECORD_SHARPNESS
 PUT 12, RECORD_SHADING - RECORD_SHARPNESS
 .irp n, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11
 PUT_HALF \n, RECORD_SATURATIONS - RECORD_SHARPNESS + 2 * \n
 .endr
 jmp EDIT_VALUES_JOIN

/* photo_film: at 0x6111341e, as playback collects what it shows of a photo: PHOTO_FILM = its film, 1.., or 0. */
 .global photo_film
photo_film:
 add -16,sp
 mov d0,(4,sp)
 mov d1,(8,sp)
 mov a1,(12,sp)
 mov 1,d0                         /* the tag's group */
 mov 270,d1                       /* ImageDescription */
 mov 0,a0
 mov a0,a1
 call photo_tag,[d2,d3,a2,a3],80
 clr d2
 cmp 0,a0
 beq 3f
 mov PHOTO_TEXTS + PHOTO_TEXT_SIZE,a1
 mov 5,d2                         /* as long as "FILM " */
1:
 movbu (a0),d0
 movbu (a1),d1
 cmp d0,d1
 bne 8f
 inc a0
 inc a1
 add -1,d2
 bne 1b
2:
 movbu (a0),d0                    /* the number, to the space or the end */
 inc a0
 cmp 0,d0
 beq 3f
 cmp 32,d0
 beq 3f
 add -48,d0
 cmp 9,d0
 bhi 8f
 mov 10,d1
 mul d1,d2
 add d0,d2
 cmp N_FILMS,d2
 bls 2b
8:
 clr d2
3:
 movbu d2,(PHOTO_FILM)
 mov (4,sp),d0
 mov (8,sp),d1
 mov (12,sp),a1
 add 16,sp
 mov (2844,sp),d2
 mov 78,a0
 jmp PHOTO_FILM_JOIN

/* photo_label: for 0x61152282's call of set_choice: a0 = the label of the photo's picture mode, d0 = its choice. The
 * label is not drawn again for the choice it has, so between photos of two films it gets another one first. */
 .global photo_label
photo_label:
 movbu (PHOTO_FILM),d1
 mov d1,a1
 movbu (LABEL_FILM),d1
 cmp a1,d1
 beq 9f
 mov a1,d1
 movbu d1,(LABEL_FILM)
 add -12,sp
 mov a0,(4,sp)
 mov d0,(8,sp)
 mov d0,d1
 clr d0
 cmp 0,d1
 bne 1f
 inc d0
1:
 call set_choice,[d2,a2],12
 mov (4,sp),a0
 mov (8,sp),d0
 add 12,sp
 mov (sp),d1                      /* set_choice returns to where MDR says */
 mov d1,mdr
9:
 jmp set_choice

PHOTO_FILM:
 .byte 0
KEPT_COLOR:                       /* the photo film's profile number while in video, or 0 */
 .byte 0
LABEL_FILM:
 .byte 0
 .balign 4
TEMPLATE_OWN:                     /* 1 while color_edited reads COLOR 1's own values */
 .byte 0
EDIT_COLOR:                       /* the profile of the copy being made, with EDIT_SET, or 0 */
 .byte 0
