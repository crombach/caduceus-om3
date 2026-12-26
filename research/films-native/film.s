/* The films' own code in the #203 prototype (proto.py). A test build, not for use.
 * A film's record is 18 words in the order of the stock table IDS.
 * proto.py gives the linker the stock routines: the assembler does not make a call to a fixed address relative.
 *   value_get     d0 setting id -> d0 value
 *   value_set     d0 setting id, d1 value
 *   value_default d0 setting id, a0 the settings manager -> d0 value
 *   refresh       d0 settings set, d1 picture mode: fills the current settings
 *   REFRESH_JOIN  in the refresh, d0 = the last saturation
 *   screen_get    d0 setting id -> d0 value, the screens' read
 * and the places the pictures go on from: WHEEL_*, PANEL_*, and STAR_JOIN. */
 .set IDS, 0x6037eca0              /* stock: 18 x {55, setting id}, COLOR 2's settings */
 .set N_IDS, 18
 .set FIRST_ID, 905                /* the lowest and the highest id in IDS */
 .set LAST_ID, 981
 .set PICTURE_MODE, 111
 .set ENGINE_COLOR, 11            /* a stored row's first word on a COLOR */
 .set N_SATURATIONS, 12
 .set WHEEL_CURSOR, 2198          /* COLOR 2's chosen color on the wheel page */
 .set PANEL_CURSOR, 1125          /* and in the other wheel picture */
 .text

/* film_word: d0 = setting id -> a0 = its word in the film that is on and d1 = the film's picture mode, or a0 = 0.
 * `call film_word,[d2,d3],12`. */
film_word:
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
 mov 0,a0
 ret [d2,d3],12
2:
 mov PICTURE_MODE,d0
 call value_get,[d2,d3,a2,a3],20
 mov d0,d1
 cmp FIRST_PM,d1
 bcs 9b
 cmp LAST_PM,d1
 bhi 9b
 mov d1,d3
 add -FIRST_PM,d3
 mov N_IDS,d0
 mul d0,d3
 add d2,d3
 asl2 d3
 mov RECORDS,a0
 add d3,a0
 ret [d2,d3],12

/* film_get: in place of 0x603f0111's body, the menus' read. d0 = setting id -> d0. */
 .global film_get
film_get:
 exthu d0
 add -4,sp
 mov d0,(4,sp)
 call film_word,[d2,d3],12
 cmp 0,a0
 beq 1f
 mov (a0),d0
 add 4,sp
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
 call film_word,[d2,d3],12
 cmp 0,a0
 beq 1f
 mov (8,sp),d0
 mov d0,(a0)
 clr d0                           /* d1 is still the picture mode */
 call refresh,[d2],160
 clr d0
 add 8,sp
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
 call film_word,[d2,d3],12
 cmp 0,a0
 beq 1f
 add BUILT - RECORDS,a0
 mov (a0),d0
 add 8,sp
 ret [],4
1:
 mov (4,sp),d0
 mov (8,sp),a0
 add 8,sp
 call value_default,[],4
 ret [],4

/* film_refresh: the film's branch in the refresh 0x604032a4, as COLOR 2's 0x6040391a. d2 = picture mode * 4, d3 = 0. */
 .global film_refresh
film_refresh:
 add -4 * FIRST_PM,d2
 mov N_IDS,d0
 mul d0,d2
 mov RECORDS,a1
 add d2,a1
 mov d3,(36,sp)
 mov d3,(28,sp)
 mov 1,d0
 mov d0,(24,sp)
 .macro TAKE from, to
 mov (4 * \from,a1),d0
 mov d0,(\to,sp)
 .endm
 TAKE 17, 16                       /* contrast */
 TAKE 16, 32                       /* sharpness */
 TAKE 12, 80                       /* shading */
 TAKE 13, 8                        /* 979 */
 mov (4 * 14,a1),a3                /* 980 */
 mov (4 * 15,a1),d3                /* 981 */
 TAKE 0, 132
 TAKE 1, 136
 TAKE 2, 60
 TAKE 3, 64
 TAKE 4, 68
 TAKE 5, 48
 TAKE 6, 52
 TAKE 7, 56
 TAKE 8, 72
 TAKE 9, 88
 TAKE 10, 92
 mov (4 * 11,a1),d0
 jmp REFRESH_JOIN

/* film_id: d2 = setting id -> d0 = 8 for a picture mode (111, 504, 505), 4 for the last COLOR (901), else 0: where a
 * stored row holds the COLOR number. Leaf, `call film_id,[],0`. */
film_id:
 mov 4,d0
 cmp 901,d2
 beq 1f
 mov 8,d0
 cmp PICTURE_MODE,d2
 beq 1f
 cmp 504,d2
 beq 1f
 cmp 505,d2
 beq 1f
 clr d0
1:
 retf [],0

/* film_of_row: d2 = setting id, d3 = its stored row -> d0 = the film's picture mode, or 0. `call film_of_row,[],4`. */
film_of_row:
 call film_id,[],0
 cmp 0,d0
 beq 9f
 mov d3,a0
 mov (a0),d1
 cmp ENGINE_COLOR,d1
 bne 8f
 add d0,a0
 mov (a0),d0
 add FIRST_PM - FIRST_COLOR,d0
 cmp FIRST_PM,d0
 bcs 8f
 cmp LAST_PM,d0
 bls 9f
8:
 clr d0
9:
 ret [],4

/* row_of_film: d2 = setting id, d3 = value -> a0 = the film's stored row, or 0. `call row_of_film,[],4`. */
row_of_film:
 mov 0,a0
 cmp FIRST_PM,d3
 bcs 9f
 cmp LAST_PM,d3
 bhi 9f
 call film_id,[],0
 cmp 0,d0
 beq 9f
 mov d3,d1
 add -FIRST_PM,d1
 asl 5,d1
 add ROWS,d1
 cmp 4,d0
 bne 1f
 add 16,d1
1:
 mov d1,a0
9:
 ret [],4

/* In place of the starts of 0x604050be, 0x604050e5 (d0 = setting id, d1 = row or value -> d0). */
 .global row_to_value, value_to_row
row_to_value:
 mov d1,d3
 mov d0,d2
 exthu d2
 call film_of_row,[],4
 cmp 0,d0
 beq 1f
 ret [d2,d3,a2],16
1:
 mov d2,d0
 call record_of,[],4
 jmp ROW_TO_VALUE
value_to_row:
 mov d1,d3
 mov d0,d2
 exthu d2
 call row_of_film,[],4
 cmp 0,a0
 beq 1f
 mov a0,d0
 ret [d2,d3,a2],16
1:
 mov d2,d0
 call record_of,[],4
 jmp VALUE_TO_ROW

/* In place of the starts of 0x6040539a, 0x604053c8 (d0 = setting id, a0 = row or value, d1 = settings set -> d0). */
 .global row_to_value_2, value_to_row_2
row_to_value_2:
 mov a0,a3
 mov a0,d3
 mov d1,a2
 mov d0,d2
 exthu d2
 call film_of_row,[],4
 cmp 0,d0
 beq 1f
 ret [d2,d3,a2,a3],20
1:
 mov a2,d1
 mov d1,d3
 mov d2,d0
 call record_of_2,[],4
 jmp ROW_TO_VALUE_2
value_to_row_2:
 mov a0,a3
 mov a0,d3
 mov d1,a2
 mov d0,d2
 exthu d2
 call row_of_film,[],4
 cmp 0,a0
 beq 1f
 mov a0,d0
 ret [d2,d3,a2,a3],20
1:
 mov a2,d1
 mov d1,d3
 mov d2,d0
 call record_of_2,[],4
 jmp VALUE_TO_ROW_2

/* The wheel pictures take the 12 saturations and the chosen color by COLOR number (d0), and know 1..4 only.
 * SATURATIONS: d0 = COLOR number -> a film's 12 as bytes at (\at,sp), or on to \other. */
 .macro SATURATIONS at, other
 add -FIRST_COLOR,d0
 cmp LAST_PM - FIRST_PM,d0
 bls 1f
 jmp \other
1:
 mov 4 * N_IDS,d1
 mul d1,d0
 add RECORDS,d0
 mov d0,a0
 mov sp,a1
 add \at,a1
 mov N_SATURATIONS,d1
2:
 mov (a0),d0
 movbu d0,(a1)
 add 4,a0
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
