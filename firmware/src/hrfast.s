/* Halation Radius, pass C's inner loop for whole segments (#217): 8 pairs between two cell centers, all with g >= 2.
 * Same bytes as HLPS (halation.s), fewer steps a pair. g in a segment is (8 a + 4 + i (b - a)) >> 3, so a table with one
 * entry for each eighth of g holds what a pair needs, and the pointer into it moves by a fixed step.
 *   HR_TB: 1,664 entries of 8 bytes: C at w = 255 (c = g - 1), then g HL_KY. HR_TC: C for c = 0..255, any other w.
 *   C = (what Cr gains << 24) - (what Cb loses << 8): one add to the pair's word when neither can clamp.
 * hr_tb fills both once a photo, in the grids that pass C no longer needs. */
 .section .ext12,"ax"
 .set HR_TB, HR_E6
 .set HR_TBG, 208                 /* g is 0..207: (255 x 208) >> 8 */
 .set HR_TC, HR_TB + 64 * HR_TBG
 .if HR_TC + 1024 - (HR_LIST - HL_XB) > 0
 .error "the tables reach hr_row's context"
 .endif
 .set HR_CTX, HR_LIST - 512       /* hr_row's context: the photo's hl_cb / hl_cr copy, values before it */
 .set HR_DCR, (255 * HL_KCR) >> 8 /* the most Cr can gain and Cb can lose */
 .set HR_DCB, (255 - 255 * HL_KCB) >> 8

/* hr_tb: `call hr_tb,[d2,d3,a2,a3],20`: the two tables from the context's color table. */
hr_tb:
 mov HR_CTX,a1
 mov HR_TC,a0
 clr d2
1:
 mov d2,a2
 add a1,a2
 mov 256,d1
 movbu (d1,a2),d0
 asl 24,d0
 movbu (a2),d1
 asl 8,d1
 sub d1,d0
 mov d0,(a0)
 inc4 a0
 inc d2
 cmp 256,d2
 bcs 1b
 mov HR_TC,a2                     /* C by c = max(g - 1, 0) */
 mov HR_TB,a0
 clr d2                           /* g HL_KY */
 clr d3                           /* g */
2:
 mov (a2),d0
 mov 8,d1
3:
 mov d0,(a0)
 mov d2,(4,a0)
 add 8,a0
 add -1,d1
 bne 3b
 add HL_KY,d2
 inc d3
 cmp 1,d3
 beq 2b
 inc4 a2
 cmp HR_TBG,d3
 bcs 2b
 ret [d2,d3,a2,a3],20

 .macro HRCH o                    /* d2 = C -> d0 = the pair with its new Cb, Cr (uses d1, a slow pair also d3, a1) */
 mov (\o,a0),d0
 mov d0,d1
 add HR_DCR << 24,d1
 bcs 71f                          /* Cr may pass 255 */
 and 0xff00,d1
 cmp HR_DCB << 8,d1
 bcc 72f
71:                               /* ... or Cb 0 */
 mov 72f,a1
 jmp hr_cl
72:
 add d2,d0
 .endm
/* Both ends below GY: c <= 4, so Cr stays and Cb loses 0 or 1. Y stays too. */
 .set HR_CLO, ((HL_GY32 / 32 - 1) * 255) >> 8
 .if (HR_CLO * HL_KCR) >> 8
 .error "a pair below GY changes Cr"
 .endif
 .if (255 - HR_CLO * HL_KCB) >> 8 > 1
 .error "a pair below GY takes more than 1 from Cb"
 .endif
 .macro HRLO o
 mov (\o,a0),d0
 mov d0,d1
 and 0xff00,d1
 beq 73f
 add d2,d0
 mov d0,(\o,a0)
73:
 .endm
 .macro HRY1 sh                   /* Y0 and Y1 of d0 += ((255 - Y) d3) >> (16 + \sh) (uses d1) */
 mov d0,d1
 not d1
 extbu d1
 mul d3,d1
 lsr 16 + \sh,d1
 add d1,d0
 mov d0,d1
 lsr 16,d1
 not d1
 extbu d1
 mul d3,d1
 .if \sh
 lsr \sh,d1
 .endif
 and 0xffff0000,d1
 add d1,d0
 .endm
 .macro HRF o, y                  /* w = 255: a3 = the entry, a2 = the step */
 mov (a3),d2
 .if \y
 HRCH \o
 mov (4,a3),d3
 HRY1 0
 mov d0,(\o,a0)
 .else
 HRLO \o
 .endif
 add a2,a3
 .endm
 .macro HRG o, y                  /* any w: a2 = HLPS's g and w, a3 = the step */
 mov a2,d0
 and 0xffe0,d0
 mov a2,d2
 lsr 21,d2
 mul d0,d2
 lsr 13,d2                        /* c */
 asl2 d2
 mov HR_TC,a1
 mov (d2,a1),d2
 .if \y
 HRCH \o
 mov a2,d3
 and 0xffe0,d3
 mov HL_KY,d1
 mul d1,d3
 HRY1 5
 mov d0,(\o,a0)
 .else
 HRLO \o
 .endif
 add a3,a2
 .endm
 .macro HR8 m, y
 \m 0, \y
 \m 4, \y
 \m 8, \y
 \m 12, \y
 \m 16, \y
 \m 20, \y
 \m 24, \y
 \m 28, \y
 mov HR_CTX,a1
 jmp hr_nx
 .endm
/* the same 8 pairs, four a turn: the way for bright photo cells (w < 255), smaller for about 1 % more steps */
 .macro HR8L m, y
 mov a0,d0
 add 32,d0
 mov d0,(HR_CTX + HX_TE)
1:
 \m 0, \y
 \m 4, \y
 \m 8, \y
 \m 12, \y
 add 16,a0
 mov (HR_CTX + HX_TE),d0
 cmp d0,a0
 bne 1b
 mov HR_CTX,a1
 jmp hr_nx
 .endm

/* hr_fs: from hr_row (jmp), a1 = the context, the segment's ends in it: 8 pairs, both g >= 2. Back to hr_nx, a1 kept. */
hr_fs:
 mov (HX_FP,a1),d0
 asl2 d0
 mov (HX_ROW,a1),a0
 add d0,a0
 mov (HX_AG,a1),d0
 mov (HX_BG,a1),d1
 mov (HX_AW,a1),d2
 mov (HX_BW,a1),d3
 and d2,d3
 cmp 255,d3
 bne 3f
 mov d1,d3                        /* the entry 8 a + 4, the step b - a */
 sub d0,d3
 asl 3,d3
 mov d3,a2
 mov d0,d3
 asl 6,d3
 add HR_TB + 32,d3
 mov d3,a3
 cmp HL_GY32 / 32,d0              /* both ends below GY: Y stays */
 bcc 2f
 cmp HL_GY32 / 32,d1
 bcc 2f
 HR8 HRF, 0
2:
 HR8 HRF, 1
3:
 mov (HX_BW,a1),d3                /* as hr_row: g and w in one word */
 sub d2,d3
 asl 16,d3
 add d1,d3
 sub d0,d3
 asl2 d3
 mov d3,a3
 asl 5,d2
 add 16,d2
 asl 16,d2
 mov d0,d3
 asl 5,d3
 add 16,d3
 or d3,d2
 mov d2,a2
 cmp HL_GY32 / 32,d0
 bcc 4f
 cmp HL_GY32 / 32,d1
 bcc 4f
 HR8L HRG, 0
4:
 HR8L HRG, 1

/* hr_cl: d0 = a pair, d2 = C, a1 = where to go on -> d2 = C with Cb held at 0 and Cr at 255 (uses d1, d3). */
hr_cl:
 mov d0,d1                        /* a red pair that does not clamp (Cb has room, the add no carry): C as it is */
 and 0xff00,d1
 cmp HR_DCB << 8,d1
 bcs 3f
 mov d0,d1
 add d2,d1
 bcs 3f
 jmp (a1)
3:
 clr d3                           /* what Cb loses */
 sub d2,d3
 lsr 8,d3
 extbu d3
 mov d3,d1
 asl 8,d1
 add d1,d2                        /* d2 = what Cr gains << 24 */
 mov d0,d1
 lsr 8,d1
 extbu d1
 cmp d3,d1
 bcc 1f
 mov d1,d3
1:
 asl 8,d3
 mov d0,d1
 and 0xff000000,d1
 not d1
 and 0xff000000,d1                /* the room Cr has */
 cmp d2,d1
 bcc 2f
 mov d1,d2
2:
 sub d3,d2
 jmp (a1)
