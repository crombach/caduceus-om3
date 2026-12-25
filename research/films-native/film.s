/* The films' own code in the #203 prototype (proto.py). Emulator only, not for a camera.
 * A film's record is 18 words in the order of the stock table IDS.
 * proto.py gives the linker the stock routines: the assembler does not make a call to a fixed address relative.
 *   value_get     d0 setting id -> d0 value
 *   value_set     d0 setting id, d1 value
 *   value_default d0 setting id, a0 the settings manager -> d0 value
 *   refresh       d0 settings set, d1 picture mode: fills the current settings
 *   REFRESH_JOIN  in the refresh, d0 = the last saturation */
 .set IDS, 0x6037eca0              /* stock: 18 x {55, setting id}, COLOR 2's settings */
 .set N_IDS, 18
 .set PICTURE_MODE, 111
 .text

/* film_word: d0 = setting id -> a0 = its word in the film that is on and d1 = the film's picture mode, or a0 = 0.
 * `call film_word,[d2,d3],12`. */
film_word:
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
