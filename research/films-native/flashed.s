/* The part of the #203 prototype that is flashed with the SD card loader. A test build, not for use.
 * The camera uses its picture mode before the card code is in: it takes COLOR 4 when it meets a stored mode it does not
 * know, and fills the current settings from the mode's values. So the films' converters and values are needed by then.
 * The rest of the films' code is film.s. */
 .set PICTURE_MODE, 111
 .set ENGINE_COLOR, 11            /* a stored row's first word on a COLOR */
 .set N_IDS, 18                   /* a film's values, signed bytes */
 .set LAST_STOCK_PM, 65
 .set NATURAL, 1
 .text

/* refresh_mode: in place of the start of the jump by picture mode in the refresh 0x604032a4. d2 = picture mode, d3 = 0.
 * A film's values go where COLOR 2's branch 0x6040391a puts them. */
 .global refresh_mode
refresh_mode:
 cmp LAST_STOCK_PM,d2
 bhi 1f
 jmp REFRESH_STOCK
1:
 cmp FIRST_PM,d2
 bcs 2f
 cmp LAST_PM,d2
 bls 3f
2:
 jmp REFRESH_DEFAULT
3:
 add -FIRST_PM,d2
 mov N_IDS,d0
 mul d0,d2
 mov VALUES,a1
 add d2,a1
 mov d3,(36,sp)
 mov d3,(28,sp)
 mov 1,d0
 mov d0,(24,sp)
 .macro TAKE from, to
 movbu (\from,a1),d0
 extb d0
 mov d0,(\to,sp)
 .endm
 TAKE 17, 16                       /* contrast */
 TAKE 16, 32                       /* sharpness */
 TAKE 12, 80                       /* shading */
 TAKE 13, 8                        /* highlights */
 movbu (14,a1),d0                 /* midtones */
 extb d0
 mov d0,a3
 movbu (15,a1),d3                 /* shadows */
 extb d3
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
 movbu (11,a1),d0
 extb d0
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
 mov d3,d1                        /* * 24, a film's two rows: 4 words, then 2 */
 add -FIRST_PM,d1
 mov d1,a0
 add d1,d1
 add a0,d1
 asl 3,d1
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

/* shown_id: at 0x60400b6d, picture mode -> the id of the setting that shows or hides it in the lists. A film goes by
 * Natural's, which is always shown: the camera falls back to it. A hidden film has an id that is in no store: it reads 0. */
 .global shown_id
shown_id:
 mov d0,d2
 add -FIRST_PM,d2
 cmp LAST_PM - FIRST_PM,d2
 bhi 1f
 mov HIDDEN,a0
 movbu (d2,a0),d1
 mov NATURAL,d0
 cmp 1,d1
 bne 1f
 mov d2,d0
 add SHOW,d0
 retf [d2,d3],8
1:
 mov d0,a1
 mov 3200,d0
 jmp SHOWN_ID_JOIN
