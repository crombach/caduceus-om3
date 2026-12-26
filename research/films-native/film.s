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
 * and the places the pictures go on from: WHEEL_*, PANEL_*, and STAR_JOIN. */
 .set IDS, 0x6037eca0              /* stock: 18 x {55, setting id}, COLOR 2's settings */
 .set N_IDS, 18
 .set FIRST_ID, 905                /* the lowest and the highest id in IDS */
 .set LAST_ID, 981
 .set PICTURE_MODE, 111
 .set SIGNED_BYTE, 34041          /* a stock setting's id: its low bits say signed bytes */
 .set N_SATURATIONS, 12
 .set WHEEL_CURSOR, 2198          /* COLOR 2's chosen color on the wheel page */
 .set PANEL_CURSOR, 1125          /* and in the other wheel picture */
 .text

/* film_init: the films' values as built into the camera's settings, when what is there is not of these films.
 * `call film_init,[d2,d3,a2],16`. SAVED_ID stands at the start of both and goes in last. */
film_init:
 mov (SAVED),d0
 mov (BUILT),d1
 cmp d0,d1
 beq 9f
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

/* film_index: d0 = setting id -> d0 = its place in SAVED for the film that is on, d1 = the film's picture mode.
 * d0 = 0: not a film's setting, or no film is on. `call film_index,[d2,d3],12`. */
film_index:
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

/* film_get: in place of 0x603f0111's body, the menus' read. d0 = setting id -> d0. */
 .global film_get
film_get:
 exthu d0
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

/* film_default: in place of GetDefault's call of value_default. d0 = setting id -> d0 = the film's value as built. */
 .global film_default
film_default:
 exthu d0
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
 * A film takes the COLOR's whose place it stands in. Leaves d1 = 1, as stock. */
 .global star_film
star_film:
 mov (24,sp),d0
 cmp FIRST_COLOR,d0
 bcs 1f
 add STAND_IN_COLOR - FIRST_COLOR,d0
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
