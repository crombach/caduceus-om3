/* The films in the Picture Mode list: the list's tables, taking a film, its name and its cell.
 * Entry points: fl_set, fl_get and fl_sel (setting 901's value), fl_str (names), fl_ic (cells), fl_mk (draws the
 * cells when the films load), fl_has and fl_k (is film j there, which film COLOR k holds). */
.section .ext11,"ax"

/* ------------------------------------------------------------------ v0.24 film list (test 1)
 * The Picture Mode list on the COLOR position shows COLOR 1-4 and then every film (look) on the card, by name.
 * The list is setting 901's value table (0x6152f8a0: {setting, count, records}; COLOR 1-4 = 4 records of 20 B at
 * 0x6152f850 {value, availability id, value, 0, 0}). build.py points 901 at fl_rec (the stock four, then FV0 + j) and
 * item 111's three option lists (title, left column, strip) at fl_l0 / fl_l1 / fl_l2 (the stock 48, then type-4
 * strings ST_F0 + j). A film value is never stored: choosing it sets COLOR k and its look number (as the Film page),
 * and only the list and the left column (GetValue 901 from 0x611b32ae / 0x611d1869) read the film value back. */
.balign 4
fl_rec:
 .long 54, 1072, 54, 0, 0         /* the stock four (build.py checks them) */
 .long 55, 1073, 55, 0, 0
 .long 56, 1074, 56, 0, 0
 .long 64, 1075, 64, 0, 0
 .irp j, 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19
 .long FV0 + \j, FLB + \j, FV0 + \j, 0, 0
 .endr
 .macro FLOPT base
 .irp j, 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19
 .long FV0 + \j
 .short 4, \base + \j
 .long LABEL_TAIL
 .endr
 .endm
fl_l0:                            /* item 111's title list: the stock 48 (build.py), then the films */
 .space 48 * 12
 FLOPT ST_F0
fl_l1:                            /* the left column */
 .space 48 * 12
 .irp j, 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19
 .long FV0 + \j
 .short 3, IC_FL0 + \j
 .long LABEL_TAIL
 .endr
fl_l2:                            /* the strip */
 .space 48 * 12
 .irp j, 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19
 .long FV0 + \j
 .short 3, IC_FM0 + \j
 .long LABEL_TAIL
 .endr
fl_rtab:                          /* the held-OK reset's {picture mode, row count, rows} table (stock 0x61536324, 8
                                   * entries: MONO / COLOR 1-4), then the films with COLOR's rows (film test 4) */
 .space 8 * 8
 .irp j, 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19
 .short FV0 + \j, 1
 .long fl_rrow
 .endr
fl_rrow:                          /* a film: only the wheel row gets the event (its handler loads the whole film; the
                                   * stock rows would put their own settings back to the factory values after it) */
 .long 5397
fl_cvt:                           /* COLOR k -> picture mode value */
 .byte 54, 55, 56, 64
.balign 2
fl_none:                          /* "Film" (no bank) */
 .short 70, 105, 108, 109, 0

/* fl_k: `call fl_k,[],0`, d0 picture mode -> d0 COLOR k 0..3, else -1. */
fl_k:
 cmp 54,d0
 bne 1f
 clr d0
 ret [],0
1:
 cmp 55,d0
 bne 2f
 mov 1,d0
 ret [],0
2:
 cmp 56,d0
 bne 3f
 mov 2,d0
 ret [],0
3:
 cmp 64,d0
 bne 4f
 mov 3,d0
 ret [],0
4:
 mov -1,d0
 ret [],0

/* fl_has: `call fl_has,[],0`, d0 film j 0..19, a0 the LOOKS.BIN copy -> d0 1 when it has a name or any non-zero
 * byte (as the Control Panel's Empty), else 0. Uses d1, a1. */
fl_has:
 mov d0,d1
 asl 4,d1
 mov a0,a1
 add d1,a1
 movbu (1312,a1),d1
 cmp 0,d1
 bne 3f
 mov d0,d1
 asl 6,d1
 mov a0,a1
 add d1,a1
 add 32,a1
 mov 64,d1
1:
 movbu (a1),d0
 cmp 0,d0
 bne 3f
 inc a1
 add -1,d1
 bne 1b
 clr d0
 ret [],0
3:
 mov 1,d0
 ret [],0

/* fl_get <- sl_get (CALLS: d0 id, a0 facade, a1 out != 0, mdr return): FLB + j -> 1 / 0 (film j there?); 901 asked
 * by the list builder (0x611b32ae) while COLOR k has look n -> FV0 + 5k + n - 1.
 * Anything else: back to sl_gb with the registers as at entry. Stores: (a1), own frame. */
fl_get:
 movm [d2,d3,a2,a3],(sp)
 add -20,sp                       /* (0) call slot, (4) return, (8) a0, (12) a1, (16) d0 */
 mov mdr,d1
 mov d1,(4,sp)
 mov a0,(8,sp)
 mov a1,(12,sp)
 mov d0,(16,sp)
 mov d0,d2
 exthu d2
 PVAL 8f
 mov (LPTR,a2),a3
 cmp 0,a3
 beq 8f
 cmp SID_COLOR_MODE,d2
 beq 1f
 cmp SID_PICTURE_MODE,d2          /* film test 6: the Picture Mode row's left cell (0x611d08f4) shows the film too */
 bne 12f
 mov (4,sp),d1
 cmp 0x611d08f4,d1
 beq fl_g2
 cmp 0x611c6e79,d1                /* sd3: the super control panel's dial step (0x611c6e44) reads where it is: the film, so the next is the next film */
 beq fl_g2
 bra 8f
12:
 add -FLB,d2
 cmp NF,d2
 bcc 8f
 mov d2,d0
 mov a3,a0
 call fl_has,[],0
 bra 7f
1:
 mov (4,sp),d1
 cmp 0x611b32ae,d1                /* only the list builder (film test 4: 0x611d1869 is the "COLOR k changed?" check */
 bne 8f                           /* behind the Reset guide and the held-OK reset: it must see COLOR k) */
fl_g2:
 mov SID_PICTURE_MODE,d0
 call sget,[],4                   /* the picture mode (keeps d2, d3, a2, a3) */
 call fl_k,[],0
 cmp 0,d0
 blt 8f
 mov d0,d2                        /* k */
 mov a2,a0
 add d2,a0
 movbu (LIDX,a0),d1
 extb d1
 cmp 1,d1
 blt 8f
 cmp 5,d1
 bgt 8f
 mov d2,d0
 asl2 d0
 add d2,d0
 add d1,d0
 add -1,d0                        /* j = 5k + n - 1 */
 mov d0,d2
 mov a3,a0
 call fl_has,[],0
 cmp 0,d0
 beq 8f
 mov d2,d0
 add FV0,d0
7:
 mov (12,sp),a1
 mov d0,(a1)
 mov (4,sp),d1
 mov d1,mdr
 add 20,sp
 movm (sp),[d2,d3,a2,a3]
 clr d0
 rets
8:
 mov (4,sp),d1
 mov d1,mdr
 mov (8,sp),a0
 mov (12,sp),a1
 mov (16,sp),d0
 add 20,sp
 movm (sp),[d2,d3,a2,a3]
 jmp sl_gb

/* fl_sel <- sl_sel (d0 901, d1 value >= FV0, a0; CALLS) -> d0 1 when film value - FV0 is there, else 0. */
fl_sel:
 movm [d2,d3,a2,a3],(sp)
 add -4,sp
 PVAL 8f
 mov mdr,d3
 mov (LPTR,a2),a0
 cmp 0,a0
 beq 8f
 add -FV0,d1
 cmp NF,d1
 bcc 8f
 mov d1,d0
 call fl_has,[],0
 mov d3,mdr
 bra 9f
8:
 clr d0
9:
 add 4,sp
 movm (sp),[d2,d3,a2,a3]
 rets

/* fl_set <- sl_set (as the settings manager: d0 901, d1 value, a0 inner, a1 mode; d2/d3/a2/a3 saved by the call,
 * frame 68, its return address at (68,sp)). A film FV0 + j: COLOR k = j / 5 gets look n = j % 5 + 1 (pf_put, as the
 * Film page), then the manager sets the picture mode to COLOR k. COLOR k itself: look 0 (none), then the manager.
 * A film that is not there -> refused. Stores: P+LIDX+k, P+DIRTY, the camera settings (pf_put), own frame. */
fl_set:
 PVAL 9f
 mov (LPTR,a2),a3
 cmp 0,a3
 beq 9f
 add -28,sp                       /* (0) call slot, (4) d0, (8) a0, (12) a1, (16) k, (20) n, (24) d1 */
 mov d0,(4,sp)
 mov a0,(8,sp)
 mov a1,(12,sp)
 mov d1,(24,sp)
 cmp FV0,d1
 bge 1f
 mov d1,d0                        /* COLOR k itself: no look */
 call fl_k,[],0
 cmp 0,d0
 blt 6f
 mov d0,(16,sp)
 clr d0
 mov d0,(20,sp)
 bra 3f
1:
 add -FV0,d1
 cmp NF,d1
 bcc 5f
 mov d1,(20,sp)
 mov d1,d0
 mov a3,a0
 call fl_has,[],0
 cmp 0,d0
 beq 5f
 mov (20,sp),d1
 clr d0
2:
 cmp 5,d1
 bcs 21f
 add -5,d1
 inc d0
 bra 2b
21:
 inc d1
 mov d0,(16,sp)                   /* k */
 mov d1,(20,sp)                   /* n */
3:
 mov (16,sp),d2
 mov a2,a0
 add d2,a0
 movbu (LIDX,a0),d0
 extb d0
 cmp 1,d0
 blt 31f
 cmp 5,d0
 ble 32f
31:
 clr d0
32:
 mov d0,(24,sp)                   /* v0.28 film WB: the look before (the COLOR path no longer needs the value) */
 mov (16,sp),d0
 mov (20,sp),d1
 mov d0,d2
 mov (24,sp),d2
 call fw_keep,[d2,d3,a2,a3],48    /* a change? then the camera's WB into the slot of the COLOR being left */
 movbu d0,(fw_chg)
 mov (16,sp),d2
 mov a2,a0
 add d2,a0
 mov (24,sp),d0
 mov (20,sp),d3
 movbu d3,(LIDX,a0)
 cmp d0,d3
 beq 4f
 mov (8,sp),a0
 mov (12,sp),a1
 call fl_sw,[d2,d3,a2,a3],40      /* the film being left keeps its changes; the look (0: neutral) into the slot */
 mov 1,d1
 movbu d1,(DIRTY,a2)
 movbu d1,(fl_scf)                /* sd3: the super control panel draws its cell again (fl_scw) */
 movbu d1,(fl_scf + 1)            /* ... and its title (fl_stw) */
4:
 movbu (fw_chg),d0                /* v0.28 film WB: after a change, the new look's WB to the camera */
 cmp 0,d0
 beq 41f
 clr d0
 movbu d0,(fw_chg)
 mov (16,sp),d0
 mov (8,sp),a0
 mov (12,sp),a1
 call fw_apply,[d2,d3,a2,a3],32
41:
 mov (16,sp),d0
 mov fl_cvt,a0
 add d0,a0
 movbu (a0),d1                    /* COLOR k's picture mode */
 bra 7f
6:
 mov (24,sp),d1                   /* not COLOR: as stock */
7:
 mov (4,sp),d0
 mov (8,sp),a0
 mov (12,sp),a1
 add 28,sp
 mov (68,sp),d2
 mov d2,mdr
 jmp manager
5:
 add 28,sp
 jmp s_bad
9:
 cmp FV0,d1
 blt 91f
 jmp s_bad
91:
 jmp manager

/* fl_str <- st_get (the string getter's frame: ret [d2],8; d0 = ST_F0 + j): film j's name as UTF-16 in its own
 * buffer after the LOOKS.BIN copy; a film without a name reads "Look n" (n = j + 1); no bank -> "Film". */
fl_str:
 add -8,sp
 mov d3,(0,sp)
 mov a2,(4,sp)
 mov d0,d2
 add -ST_F0,d2                    /* j (ST_N0 + j: + 32) */
 PVAL 8f
 mov (LPTR,a2),a0
 cmp 0,a0
 beq 8f
 cmp NF,d2
 bcs 10f
 add -(ST_N0 - ST_F0),d2
 jmp fl_lbl
10:
 mov d2,d1
 asl 5,d1
 add d2,d1
 add d2,d1                        /* 34 j */
 mov a0,a1
 add d1,a1
 add PF_LEN,a1                    /* out */
 mov d2,d1
 asl 4,d1
 add d1,a0
 add 1312,a0                      /* name */
 mov a1,a2                        /* keep the start */
 movbu (a0),d0
 cmp 0,d0
 beq 4f
 mov 15,d1
1:
 movbu (a0),d0
 cmp 0,d0
 beq 3f
 movhu d0,(a1)
 inc a0
 add 2,a1
 add -1,d1
 bne 1b
 bra 3f
4:                                /* "Look n" */
 mov 76,d0
 movhu d0,(a1)
 mov 111,d0
 movhu d0,(2,a1)
 movhu d0,(4,a1)
 mov 107,d0
 movhu d0,(6,a1)
 mov 32,d0
 movhu d0,(8,a1)
 add 10,a1
 inc d2                           /* n = j + 1 (1..20) */
 cmp 10,d2
 bcs 5f
 mov 49,d0                        /* "1" */
 cmp 20,d2
 bcs 6f
 mov 50,d0                        /* "2" */
 add -10,d2
6:
 add -10,d2
 movhu d0,(a1)
 add 2,a1
5:
 add 48,d2
 movhu d2,(a1)
 add 2,a1
3:
 clr d0
 movhu d0,(a1)
 mov a2,a0
 bra fl_sx
8:
 mov fl_none,a0
fl_sx:
 mov (0,sp),d3
 mov (4,sp),a2
 add 8,sp
 ret [d2],8

/* fl_lbl <- fl_str (its frame; d2 = j, a0 = the LOOKS.BIN copy): film j's cell label "FILM", a line break and its
 * number among the films there (1 = the first after COLOR 4), into its label buffer. Then fl_sx (a0 = the string). */
fl_lbl:
 mov a0,a2                        /* the LOOKS.BIN copy */
 add -12,sp                       /* (0) call slot, (4) i, (8) j */
 mov d2,(8,sp)
 clr d3                           /* films before j */
 clr d0
 mov d0,(4,sp)
1:
 mov (4,sp),d0
 mov (8,sp),d1
 cmp d1,d0
 bcc 2f
 mov a2,a0
 call fl_has,[],0
 add d0,d3
 mov (4,sp),d0
 inc d0
 mov d0,(4,sp)
 bra 1b
2:
 inc d3                           /* n = 1.. */
 mov (8,sp),d2
 mov d2,d1
 asl 5,d1
 add d2,d1
 add d2,d1                        /* 34 j */
 mov a2,a1
 add d1,a1
 add PF_LEN + NF * 34,a1          /* out */
 mov a1,a2                        /* keep the start */
 mov 70,d0                        /* "Film " */
 movhu d0,(a1)
 mov 105,d0
 movhu d0,(2,a1)
 mov 108,d0
 movhu d0,(4,a1)
 mov 109,d0
 movhu d0,(6,a1)
 mov 32,d0
 movhu d0,(8,a1)
 add 10,a1
 cmp 10,d3
 bcs 5f
 mov 49,d0                        /* "1" */
 cmp 20,d3
 bcs 6f
 mov 50,d0                        /* "2" */
 add -10,d3
6:
 add -10,d3
 movhu d0,(a1)
 add 2,a1
5:
 add 48,d3
 movhu d3,(a1)
 clr d0
 movhu d0,(2,a1)
 mov a2,a0
 add 12,sp
 jmp fl_sx

/* ------------------------------------------------------------------ v0.24 film cells (film test 2)
 * The list cell of film j is "FILM" over its number among the films there (1 = the first after COLOR 4), in the stock
 * "COLOR / 1" cell's size and style (firmware/mkicons.py, our own font). fl_mk draws the 20 pictures once, when the
 * films load (ub_pfl, HLS task): each row from fl_top (the "FILM" line, rows 0..39) or from the digit pictures fl_dig
 * (rows 40..75; one digit centred at x 40, two at x 31 and 49), then runs of up to 16 pixels (not past the row's end)
 * as OSD type-11 tokens, five to a 64-bit word. Heap: up to 3 blocks of FL_BLK; block 0 starts with 20 slot words
 * and 20 descriptors <6H3I>. P+TTAB = the slot words (0 = none). ic_get answers IC_FM0 + j through fl_ic. */
 .section .ext16,"ax"              /* Channel Swap: the film pictures moved to section 4's gap (room in .ext11) */
 .include "films.inc"
 .section .ext11,"ax"
                                  /* fl_top (100 x 40), fl_dig (10 x 20 x 36), 4 bits a pixel, low nibble first */
 .include "wheeldef.inc"           /* WLL, XL_W0 (build.py) */

/* fl_emit: `call fl_emit,[],0` from fl_mk (its frame: (24) out, (32) tokens in the word, (36) / (40) the word),
 * d0 = token. Uses d0, d1, a0. */
fl_emit:
 mov (32,sp),d1
 cmp 0,d1
 bne 1f
 mov d0,(36,sp)
 bra 8f
1:
 cmp 1,d1
 bne 2f
 asl 12,d0
 mov (36,sp),d1
 or d0,d1
 mov d1,(36,sp)
 bra 8f
2:
 cmp 2,d1
 bne 3f
 mov d0,d1
 lsr 8,d1
 mov d1,(40,sp)
 asl 24,d0
 mov (36,sp),d1
 or d0,d1
 mov d1,(36,sp)
 bra 8f
3:
 cmp 3,d1
 bne 4f
 asl 4,d0
 mov (40,sp),d1
 or d0,d1
 mov d1,(40,sp)
 bra 8f
4:
 asl 16,d0
 mov (40,sp),d1
 or d0,d1
 mov (24,sp),a0
 mov (36,sp),d0
 mov d0,(a0)
 mov d1,(4,a0)
 add 8,a0
 mov a0,(24,sp)
 clr d0
 mov d0,(36,sp)
 mov d0,(40,sp)
 mov -1,d1
 mov d1,(32,sp)
8:
 mov (32,sp),d1
 inc d1
 mov d1,(32,sp)
 ret [],0

/* fl_dg2: `call fl_dg2,[],0` from fl_rc (its frame: (4) the layout, (28) row y), d0 digit, d1 x: the digit's row
 * (y - top rows) onto the row; a digit pixel replaces a clear or edge pixel. Uses d0..d3, a0, a1. */
fl_dg2:
 mov (4,sp),a0
 mov (28,a0),d2                   /* bytes a digit */
 mul d0,d2
 mov (28,sp),d0
 mov (8,a0),d3                    /* top rows */
 sub d3,d0
 mov (24,a0),d3                   /* bytes a digit row */
 mul d0,d3
 add d3,d2
 mov (20,a0),d0                   /* the digits */
 add d2,d0
 mov (24,a0),d3
 mov d0,a0
 mov sp,a1
 add ROW,a1
 add d1,a1
1:
 movbu (a0),d2
 mov d2,d0
 and 15,d0
 cmp 0,d0
 beq 2f
 movbu (a1),d1
 cmp 0,d1
 beq 3f
 cmp 7,d1
 bne 2f
3:
 movbu d0,(a1)
2:
 lsr 4,d2
 cmp 0,d2
 beq 4f
 movbu (1,a1),d1
 cmp 0,d1
 beq 5f
 cmp 7,d1
 bne 4f
5:
 movbu d2,(1,a1)
4:
 inc a0
 add 2,a1
 add -1,d3
 bne 1b
 ret [],0

/* film cell layouts (film test 8): {width, height, top rows, stream header, top picture, digit pictures, bytes a digit
 * row, bytes a digit, x of one digit, x of the first / second of two}; firmware/mkicons.py film_cell / film_lcell */
.balign 4
fl_L0:                            /* the list cell, 100 x 76 */
 .long 100, 76, 40, 0x0b06304b, fl_top, fl_dig, FDB, FDS, FX1, FX2, FX2B
fl_L1:                            /* the list cell of a changed film: "FILM*" */
 .long 100, 76, 40, 0x0b06304b, fl_tops, fl_dig, FDB, FDS, FX1, FX2, FX2B
fl_L2:                            /* the row's left cell, 82 x 62 */
 .long 82, 62, 30, 0x0b05103d, fl_ltop, fl_ldig, LDB, LDS, LX1, LX2, LX2B

/* fl_rc: `call fl_rc,[d2,d3,a2,a3],200`, a0 = a layout, d0 = the number 1..20, a1 = out -> d0 = the bytes written:
 * the cell as OSD type 11 (each row from the top picture or the digits, then runs of up to 16 pixels, not past the
 * row's end, five tokens to a 64-bit word: fl_emit). Frame: (0) call slot, (4) layout, (8) number, (12) units digit,
 * (24) out, (28) y, (32) / (36) / (40) the token word, (44) start, (52) width, (ROW) the row. */
fl_rc:
 mov a0,(4,sp)
 mov d0,(8,sp)
 mov a1,(44,sp)
 mov (a0),d0
 mov d0,(52,sp)
 mov (12,a0),d0                   /* the header */
 mov d0,(a1)
 add 4,a1
 mov a1,(24,sp)
 clr d0
 mov d0,(32,sp)
 mov d0,(36,sp)
 mov d0,(40,sp)
 mov d0,(28,sp)
10:                               /* row y */
 mov (4,sp),a0
 mov (28,sp),d0
 mov (8,a0),d1
 cmp d1,d0
 bcc 25f
 mov (52,sp),d2                   /* the top: its row y, two pixels a byte */
 lsr 1,d2
 mov d2,d1
 mul d0,d1
 mov (16,a0),d3
 add d1,d3
 mov d3,a0
 mov sp,a1
 add ROW,a1
21:
 movbu (a0),d0
 mov d0,d1
 and 15,d1
 movbu d1,(a1)
 lsr 4,d0
 movbu d0,(1,a1)
 inc a0
 add 2,a1
 add -1,d2
 bne 21b
 bra 30f
25:                               /* the number */
 mov (52,sp),d2
 mov sp,a1
 add ROW,a1
 clr d1
26:
 movbu d1,(a1)
 inc a1
 add -1,d2
 bne 26b
 mov (8,sp),d0
 cmp 10,d0
 bcc 27f
 mov (4,sp),a0
 mov (32,a0),d1
 call fl_dg2,[],0
 bra 30f
27:
 clr d1
28:
 cmp 10,d0
 bcs 29f
 add -10,d0
 inc d1
 bra 28b
29:
 mov d0,(12,sp)
 mov d1,d0
 mov (4,sp),a0
 mov (36,a0),d1
 call fl_dg2,[],0
 mov (12,sp),d0
 mov (4,sp),a0
 mov (40,a0),d1
 call fl_dg2,[],0
30:                               /* the row as runs: a1 the pixel, a2 the row's end */
 mov sp,a1
 add ROW,a1
 mov a1,a2
 mov (52,sp),d0
 add d0,a2
31:
 cmp a2,a1
 bcc 39f
 movbu (a1),d3
 mov 1,d1
 mov a1,a0
 inc a0
32:
 cmp 16,d1
 bcc 33f
 cmp a2,a0
 bcc 33f
 movbu (a0),d0
 cmp d3,d0
 bne 33f
 inc d1
 inc a0
 bra 32b
33:
 add d1,a1
 mov d3,d0
 asl 4,d0
 add d1,d0
 add -1,d0
 call fl_emit,[],0                /* keeps d3, a1, a2 */
 bra 31b
39:
 mov (28,sp),d0
 inc d0
 mov d0,(28,sp)
 mov (4,sp),a0
 mov (4,a0),d1
 cmp d1,d0
 bcc 40f
 jmp 10b
40:
 mov (32,sp),d0                   /* the last word */
 cmp 0,d0
 beq 41f
 mov (24,sp),a0
 mov (36,sp),d1
 mov d1,(a0)
 mov (40,sp),d1
 mov d1,(4,a0)
 add 8,a0
 mov a0,(24,sp)
41:
 mov (24,sp),d0
 mov (44,sp),d1
 sub d1,d0
 ret [d2,d3,a2,a3],200

/* fl_desc: `call fl_desc,[],0`, a1 = descriptor, a0 = layout, d0 = bytes, d1 = payload: the descriptor <6H3I> 14,
 * width, height, 8, 0, 0, size, payload, 0. Uses d0, d1. */
fl_desc:
 mov d0,(12,a1)
 mov d1,(16,a1)
 mov 14,d0
 movhu d0,(a1)
 mov (a0),d0
 movhu d0,(2,a1)
 mov (4,a0),d0
 movhu d0,(4,a1)
 mov 8,d0
 movhu d0,(6,a1)
 clr d0
 movhu d0,(8,a1)
 movhu d0,(10,a1)
 mov d0,(20,a1)
 ret [],0

/* fl_mk: `call fl_mk,[d2,d3,a2,a3],80` from fl_mk2, a2 = P: the 20 list cells (fl_rc, layout fl_L0) into heap blocks
 * of FL_BLK (block 0 starts with 20 slot words and 20 descriptors), P+TTAB; the cell cache (fl_cget) block, P+STC; the
 * quick menu block with the EDITS.BIN image, P+TORG. Frame: (0) call slot, (4) block cursor, (8) block end, (12)
 * blocks, (16) n, (20) block 0, (52) P, (56) / (60) / (64) EDITS.BIN load. Stores: the heap blocks, P+TTAB / STC /
 * TORG, own frame. */
fl_mk:
 mov a2,(52,sp)
 mov FL_BLK,d0
 call malloc,[],4
 cmp 0,a0
 bne 1f
 jmp 90f
1:
 mov a0,(20,sp)
 mov a0,d0
 add FL_BLK,d0
 mov d0,(8,sp)
 mov 1,d0
 mov d0,(12,sp)
 mov 20,d1
 clr d0
2:
 mov d0,(a0)                      /* slot words 0 */
 add 4,a0
 add -1,d1
 bne 2b
 mov (20,sp),a0
 add 20 * 4 + 20 * 24,a0
 mov a0,(4,sp)
 mov 1,d0
 mov d0,(16,sp)
10:                               /* cell n */
 mov (8,sp),d0
 mov (4,sp),d1
 sub d1,d0
 cmp 2400,d0
 bge 11f
 mov (12,sp),d0
 cmp 3,d0
 bcs 12f
 jmp 20f
12:
 mov FL_BLK,d0
 call malloc,[],4
 cmp 0,a0
 bne 13f
 jmp 20f
13:
 mov a0,(4,sp)
 mov a0,d0
 add FL_BLK,d0
 mov d0,(8,sp)
 mov (12,sp),d0
 inc d0
 mov d0,(12,sp)
11:
 mov fl_L0,a0
 mov (16,sp),d0
 mov (4,sp),a1
 call fl_rc,[d2,d3,a2,a3],200
 mov d0,d2                        /* bytes */
 mov (16,sp),d1
 add -1,d1
 mov d1,d3
 asl 4,d1
 asl 3,d3
 add d3,d1                        /* 24 (n - 1) */
 mov (20,sp),a1
 add 80,a1
 add d1,a1
 mov fl_L0,a0
 mov d2,d0
 mov (4,sp),d1
 call fl_desc,[],0
 mov (16,sp),d0
 add -1,d0
 asl2 d0
 mov (20,sp),a0
 add d0,a0
 mov a1,(a0)                      /* slot word -> descriptor */
 mov (4,sp),d0
 add d2,d0
 add 7,d0
 and 0xfffffff8,d0
 mov d0,(4,sp)
 mov (16,sp),d0
 inc d0
 mov d0,(16,sp)
 cmp 21,d0
 bcc 20f
 jmp 10b
20:
 mov (52,sp),a2
 mov (20,sp),d0
 mov d0,(TTAB,a2)                 /* published */
 mov CC_BLK,d0                    /* the cell cache */
 call malloc,[],4
 cmp 0,a0
 beq 90f
 clr d0
 mov d0,(a0)                      /* next victim */
 mov a0,a1
 add 228,a1
 mov 8,d1
21:
 mov d0,(a1)                      /* keys: empty */
 add 4,a1
 add -1,d1
 bne 21b
 mov (52,sp),a2
 mov a0,(STC,a2)
 mov SAT_LEN,d0                   /* film test 8: the Saturation page's pictures, into the heap (gd_sel) */
 call malloc,[],4
 cmp 0,a0
 beq 90f
 mov (52,sp),a2
 mov a0,(SATB,a2)
 mov SLS,d0
 mov d0,(a0)
 mov SGS,d0
 mov d0,(4,a0)
 add 8,a0
 mov fl_slab,a1
 mov SAT_LEN - 8,d1
 call ub_cpy,[],0
 mov LV_BLK,d0                    /* film test 9: the shooting screen's "FILM N" block, no pictures yet */
 call malloc,[],4
 cmp 0,a0
 beq 90f
 clr d0
 mov 128 / 4,d1
 mov a0,a1
23:
 mov d0,(a1)
 add 4,a1
 add -1,d1
 bne 23b
 mov (52,sp),a2
 mov a0,(LVB,a2)
90:
 mov SP_BLK,d0                    /* the quick menu's pictures (fl_scp) and the EDITS.BIN image */
 call malloc,[],4
 cmp 0,a0
 bne 91f
 jmp 99f
91:
 mov a0,a1                        /* v0.26.2: the whole block zeroed (the heap does not: record bytes that were never written kept what the memory held) */
 mov SP_BLK / 4,d1
 clr d0
97:
 mov d0,(a1)
 add 4,a1
 add -1,d1
 bne 97b
 mov a0,a1
 mov d0,(a1)
 mov d0,(4,a1)
 mov d0,(8,a1)
 mov d0,(12,a1)
 add 16 + 4 * 24,a1
 mov d0,(a1)
 mov d0,(4,a1)
 mov d0,(8,a1)
 mov d0,(12,a1)
 mov a0,(56,sp)                   /* the block */
 add TWO,a0
 mov a0,(60,sp)                   /* the EDITS.BIN image: none valid until read */
 mov d0,(12,a0)
 movbu d0,(TW_LEN,a0)
 movbu d0,(TW_LEN + 1,a0)
 movbu (ub_ok),d0                 /* a valid block: ub_pfl overwrites the whole image, so no read */
 cmp 0,d0
 bne 95f
 mov tw_path,a0
 mov sd_mode,a1
 call fopen,[],4
 cmp 0,a0
 beq 95f
 mov a0,(64,sp)
 mov (60,sp),a0
 mov 1,d0
 mov TW_LEN,d1
 mov (64,sp),a1
 call fread,[d2,d3,a2,a3],24
 mov d0,d2
 mov (64,sp),a0
 call fclose,[d2,a2,a3],16
 cmp TW_LEN,d2
 bne 94f
 mov (60,sp),a3
 mov (a3),d0
 cmp TWMAGIC,d0
 bne 94f
 mov (4,a3),d0
 cmp TW_LEN,d0
 bne 94f
 mov -1,d0
 mov a3,a0
 add 12,a0
 mov TW_LEN - 12,d1
 call sd_crc,[d2,d3],12
 not d0
 mov (8,a3),d1
 cmp d0,d1
 beq 96f
94:
 mov (60,sp),a0                   /* a bad file: nothing valid */
 clr d0
 mov d0,(12,a0)
 bra 95f
96:
 mov (60,sp),a0                   /* v0.26.2: a good file: out-of-range split toning in its records <- 0 */
 call tw_san,[d2,a2],12
95:
 mov (56,sp),a0
 mov (52,sp),a2
 mov a0,(TORG,a2)
 mov WLL,d0                       /* #64: the wheel pages' dial labels, into the heap (a picture in flash blanked */
 call malloc,[],4                 /* the camera menu), last: the blocks above matter more. None: wl_blk stays 0 */
 cmp 0,a0                         /* and xb_vl draws the labels */
 beq 99f
 mov a0,d2
 mov wl_tab,a1
 mov WLL,d1
 call ub_cpy,[],0
 mov d2,(wl_blk)
99:
 mov (52,sp),a2
 jmp hb_alloc                     /* wheel-hsl-view: the bar's two buffers, then ret [d2,d3,a2,a3],80 */

/* fl_cget: `call fl_cget,[d2,d3,a2,a3],40`, a2 = P, d0 = key (kind << 8 | n: kind 1 "FILM*" list cell, 2 left cell)
 * -> a0 = its slot word (0: none). P+STC block: (0) next victim, (4) 8 slot words, (36) 8 descriptors, (228) 8 keys,
 * (264) 8 pictures of CC_SLOT; a miss draws into the next slot round robin (8 >= the cells on screen at once).
 * Locals (4) key, (8) the picture, (12) layout. */
fl_cget:
 mov d0,(4,sp)
 mov (STC,a2),a3
 cmp 0,a3
 beq 9f
 clr d2
1:
 mov d2,d1
 asl2 d1
 mov a3,a0
 add 228,a0
 add d1,a0
 mov (a0),d1
 mov (4,sp),d0
 cmp d0,d1
 beq 5f
 inc d2
 cmp 8,d2
 bcs 1b
 mov (a3),d2                      /* miss: the next slot */
 mov d2,d0
 inc d0
 and 7,d0
 mov d0,(a3)
 mov CC_SLOT,d1
 mul d2,d1
 mov a3,a1
 add 264,a1
 add d1,a1
 mov a1,(8,sp)
 mov (4,sp),d0
 lsr 8,d0
 mov fl_L1,a0
 cmp 1,d0
 beq 2f
 mov fl_L2,a0
2:
 mov a0,(12,sp)
 mov (4,sp),d0
 and 0xff,d0
 call fl_rc,[d2,d3,a2,a3],200     /* keeps d2, a3 */
 mov d2,d1
 asl 3,d1
 mov a3,a1
 add 36,a1
 add d1,a1
 add d1,a1
 add d1,a1
 mov (12,sp),a0
 mov (8,sp),d1
 call fl_desc,[],0
 mov d2,d1
 asl2 d1
 mov a3,a0
 add 4,a0
 add d1,a0
 mov a1,(a0)
 mov a3,a0
 add 228,a0
 add d1,a0
 mov (4,sp),d0
 mov d0,(a0)
5:
 mov d2,d1
 asl2 d1
 mov a3,a0
 add 4,a0
 add d1,a0
 ret [d2,d3,a2,a3],40
9:
 mov 0,a0
 ret [d2,d3,a2,a3],40

/* fl_ic <- ic_get (d0 / d1 = IC_FM0 + j, the list cell, or IC_FL0 + j, the row's left cell; returns as ic_get: a0 =
 * the slot word, or 0): film j's number among the films there picks its picture; a list cell of a film changed from
 * how it was built (fl_fch) gets the "FILM*" one (slot 20 + n - 1) when it was drawn. Saves mdr (retf). */
fl_ic:
 movm [d2,d3,a2,a3],(sp)
 add -16,sp                       /* (0) call slot, (4) i, (8) the return address, (12) star allowed */
 mov mdr,d0
 mov d0,(8,sp)
 mov d1,d2
 clr d0
 cmp IC_FL0,d2
 bcs 1f
 add -(IC_FL0 - IC_FM0),d2
 bra 2f
1:
 mov 1,d0
2:
 mov d0,(12,sp)
 add -IC_FM0,d2                   /* j */
 cmp NF,d2
 bcc 8f
 PVAL 8f
 mov (LPTR,a2),d0
 cmp 0,d0
 beq 8f
 mov (TTAB,a2),a3
 cmp 0,a3
 beq 8f
 clr d3
 clr d0
 mov d0,(4,sp)
3:
 mov (4,sp),d0
 cmp d2,d0
 bcc 4f
 mov (LPTR,a2),a0
 call fl_has,[],0
 add d0,d3
 mov (4,sp),d0
 inc d0
 mov d0,(4,sp)
 bra 3b
4:                                /* d3 = n - 1 */
 mov (12,sp),d0
 cmp 0,d0
 bne 41f
 mov d3,d0                        /* the row's left cell: the small cell (cache kind 2) */
 inc d0
 add 0x200,d0
 call fl_cget,[d2,d3,a2,a3],40
 cmp 0,a0
 bne 9f
 bra 8f
41:
 mov d2,d0
 call fl_fch,[d2,d3,a2,a3],28
 cmp 0,d0
 beq 6f
 mov d3,d0                        /* a changed film: "FILM*" (cache kind 1) */
 inc d0
 add 0x100,d0
 call fl_cget,[d2,d3,a2,a3],40
 cmp 0,a0
 bne 9f
6:
 asl2 d3
 mov a3,a0
 add d3,a0
 mov (a0),d0
 cmp 0,d0
 bne 9f
8:
 mov 0,a0
9:
 mov (8,sp),d0
 mov d0,mdr
 add 16,sp
 movm (sp),[d2,d3,a2,a3]
 retf [],0
