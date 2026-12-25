/* Halation: the numbers, tables and row routines. The pass itself is hr_run in hradius.s.
 * Entry points: hl_open (a bus window on the photo), hl_blur, hr_row, hl_div. */

/* ================================================================== v0.28 halation (h2; h7 2026-11-16: faster, same bytes)
 * Our own code. The method follows Caduceus for the E-P7's halation by cakelesscoder (credited in NOTICE / README);
 * the numbers are ours (firmware/halation.py -> hl_tab.inc) and research/halation/model.py is the exact model.
 * Called by the code block's xb_gs after the Soft Focus blend (buffer 0x1000 complete: YCbYCr 4:2:2, byte 1 = Cb,
 * byte 3 = Cr, offset-binary: camera probe h0). Runs in the capture job's task. Image rows through this CPU's bus window under the firmware's lock, as
 * xb_grain (camera-proven): the window's cached view, written back (FLUSH) before the lock goes.
 * hradius.s has the pass (hr_run); here are its numbers, its tables, and the parts it calls.
 *   C: a pair with g <= 1 is left as it is (Y: 255 KY < 2^16; chroma: c = (w) >> 8 = 0), so only the pairs from the first
 *      to the last g >= 2 are drawn (g is monotonic along a segment), g and w in one accumulator, the chroma change by
 *      table (hl_cb / hl_cr: one clamp each, Cb only falls, Cr only rises), g KY once per pair and Y left out while
 *      g < GY (HLPS).
 *   Several rows per lock (and per FLUSH): as many as an estimate of the work keeps under HL_LOCKN instructions with
 *   interrupts masked. A group across the window's edge is retried one row at a time; the one row across it is left as
 *   it is. */
.section .ext12,"ax"
 .include "hl_tab.inc"
 .balign 4
 .set HL_LOCKN, 120000            /* h7: instructions under one lock, at most (by the estimate) */
 .set HL_PA_PAIR, 10              /* h7: pass A's estimate per pair and per cell (the slow path included) */
 .set HL_PA_CELL, 20
 .set HL_C_PAIR, 44               /* h7: pass C's estimate per pair, per segment and per row (hr_row) */
 .set HL_C_SEG, 120
 .set HL_C_ROW, 100
 .set HL_XB, 64 + 512             /* speed-1: hr_row's context (just before the band's list): 64 B of values,
                                     then this photo's copy of hl_cb / hl_cr */

 .macro HLA8S                      /* eight pairs at a0: d2 += Y0 >> 2; hl_x8s only when their OR is above HL_T */
 clr d1
 .irp k, 0, 4, 8, 12, 16, 20, 24, 28
 movbu (\k,a0),d0
 or d0,d1
 lsr 2,d0
 add d0,d2
 .endr
 cmp HL_T,d1
 bls 96f
 call hl_x8s,[],0
96:
 .endm
/* hl_x8s: `call hl_x8s,[],0` (leaf), a0 = eight pairs: d3 += sum of max(0, Y0 - HL_T);
 * d0 used. */
hl_x8s:
 .irp k, 0, 4, 8, 12, 16, 20, 24, 28
 movbu (\k,a0),d0
 cmp HL_T,d0
 bls 95f
 add -HL_T,d0
 add d0,d3
95:
 .endr
 retf [],0

.section .ext13,"ax"
 .balign 2
/* hr_row (h7; speed-1 2026-11-19): `call hr_row,[d2,d3,a2,a3],72`, a0 = the row's first pair (CPU address), a1 =
 * hr_run's frame, d2 = wy x 4 (0..60; 0 in a band of one cell row). For each segment in the band's list: g and w at its
 * ends (HLPL; the right end carried to the next segment when it follows), then the pairs from the first with g >= 2 when
 * an end has g >= 2. A whole segment with both ends g >= 2 goes to hrfast.s (hr_fs).
 * The camera's task stacks are uncached (a stack access ~50 ns on the camera), so the row's values live in a context
 * (HL_XB bytes before the list, through the cached alias): 64 bytes of values, then this photo's copy of hl_cb / hl_cr,
 * so a1 is the table and the context at once (the values at negative offsets, HX_*). */
 .set HX_ROW, 0 - 64                   /* the row's first pair */
 .set HX_WY, 4 - 64
 .set HX_DB, 8 - 64                    /* B - A (bytes) */
 .set HX_LST, 12 - 64                  /* the next entry */
 .set HX_N, 16 - 64                    /* entries left */
 .set HX_PJ, 20 - 64                   /* the previous j */
 .set HX_BG, 24 - 64                   /* b_g, b_w (the right end, carried) */
 .set HX_BW, 28 - 64
 .set HX_AG, 32 - 64                   /* a_g, a_w */
 .set HX_AW, 36 - 64
 .set HX_G, 40 - 64                    /* the G grid's row A, the w grid's row A */
 .set HX_W, 44 - 64
 .set HX_GW, 48 - 64
 .set HX_FP, 52 - 64                   /* this entry: first pair, pairs */
 .set HX_NP, 56 - 64
 .set HX_TE, 60 - 64                /* the segment's end */
 .set HX_T, HX_FP                 /* HLP's staged word (HX_FP is free once the pairs start) */
 .macro HLPL                      /* a0 = A's value (u16), a1 = the context -> d0 = (64 A + (B - A) wy + 32) >> 6 ; d1, d2
                                     used */
 movhu (a0),d0
 mov (HX_DB,a1),d1
 movhu (d1,a0),d1
 sub d0,d1
 mov (HX_WY,a1),d2
 mul d2,d1
 asl 6,d0
 add d1,d0
 add 32,d0
 lsr 6,d0
 .endm
 .macro HLPS o                    /* one pair at \o (a0 + \o, 4-byte aligned): g >= 2 or out to 9f; a1 = hl_cb (the
                                     context's copy) */
 mov a2,d0
 and 0xffe0,d0                    /* 32 g */
 cmp 64,d0
 bcs 92f                          /* g <= 1: this pair and the rest of the segment stay as they are */
 mov a2,d1
 lsr 21,d1                        /* w */
 mul d0,d1
 lsr 13,d1                        /* c = (g w) >> 8 */
 movbu (d1,a1),d2                 /* Cb += (c HL_KCB) >> 8 (<= 0): - hl_cb[c], clamped at 0 */
 movbu (\o+1,a0),d3
 sub d2,d3
 bcc 97f
 clr d3
97:
 cmp HL_GY32,d0
 bcc 95f                          /* g >= GY: all four bytes change (speed-1: one word store, below) */
 movbu d3,(\o+1,a0)               /* g < GY: ((255 - Y) g HL_KY) >> 16 = 0, Cb and Cr only */
 add 256,d1
 movbu (d1,a1),d2                 /* Cr += (c HL_KCR) >> 8 (>= 0): hl_cr[c], clamped at 255 */
 movbu (\o+3,a0),d3
 add d2,d3
 cmp 255,d3
 bls 98f
 mov 255,d3
98:
 movbu d3,(\o+3,a0)
 bra 99f
92:
 jmp 9f
95:
 movbu d3,(HX_T + 1,a1)           /* the new bytes staged in the context (cached), then one store to the photo */
 add 256,d1
 movbu (d1,a1),d2                 /* Cr */
 movbu (\o+3,a0),d3
 add d2,d3
 cmp 255,d3
 bls 93f
 mov 255,d3
93:
 movbu d3,(HX_T + 3,a1)
 mov HL_KY,d2
 mul d2,d0                        /* 32 g HL_KY */
 movbu (\o,a0),d2                 /* Y0 += ((255 - Y0) 32 g HL_KY) >> 21 */
 mov d2,d3
 xor 255,d3
 mul d0,d3
 lsr 21,d3
 add d3,d2
 movbu d2,(HX_T,a1)
 movbu (\o+2,a0),d2               /* Y1 */
 mov d2,d3
 xor 255,d3
 mul d0,d3
 lsr 21,d3
 add d3,d2
 movbu d2,(HX_T + 2,a1)
 mov (HX_T,a1),d2
 mov d2,(\o,a0)                   /* one store through the bus window (was four byte stores) */
99:
 add a3,a2
 .endm
hr_row:
 mov (44,a1),d3
 add -512,d3                      /* the table copy (a1 from here on) */
 mov d3,a2
 mov a0,(HX_ROW,a2)
 mov d2,(HX_WY,a2)
 mov (84,a1),d0
 mov d0,(HX_DB,a2)
 mov (44,a1),d0
 mov d0,(HX_LST,a2)
 mov (100,a1),d0
 mov d0,(HX_N,a2)
 mov -2,d0
 mov d0,(HX_PJ,a2)
 mov (96,a1),d1
 mov (40,a1),d0
 add d1,d0
 mov d0,(HX_G,a2)
 mov (80,a1),d0
 add d1,d0
 mov d0,(HX_W,a2)
 mov (32,a1),d0
 mov d0,(HX_GW,a2)
 mov a2,a1                        /* a1 = the tables and the context */
1:
 mov (HX_LST,a1),a0
 movhu (a0),d3                    /* first pair */
 movhu (2,a0),d0
 add 4,a0
 mov a0,(HX_LST,a1)
 mov d0,(HX_NP,a1)
 mov d3,(HX_FP,a1)
 add 4,d3
 lsr 3,d3                      /* j */
 mov (HX_PJ,a1),d0
 inc d0
 cmp d0,d3
 bne 2f
 mov (HX_BG,a1),d0                /* follows the last one: its right end is this left end */
 mov d0,(HX_AG,a1)
 mov (HX_BW,a1),d0
 mov d0,(HX_AW,a1)
 bra 3f
2:
 mov d3,d0                        /* L = max(j - 1, 0) */
 cmp 0,d0
 beq 21f
 add -1,d0
21:
 add d0,d0
 mov d0,a3                        /* 2 L */
 mov (HX_G,a1),a0
 add a3,a0
 HLPL
 mov d0,(HX_AG,a1)
 mov (HX_W,a1),a0
 add a3,a0
 HLPL
 mov d0,(HX_AW,a1)
3:
 mov (HX_AG,a1),d0                /* R = min(j, GW - 1); R = L (j = 0 or j = GW): b = a */
 mov d0,(HX_BG,a1)
 mov (HX_AW,a1),d0
 mov d0,(HX_BW,a1)
 cmp 0,d3
 beq 4f
 mov (HX_GW,a1),d0
 cmp d0,d3
 bcc 4f
 mov d3,d0
 add d0,d0
 mov d0,a3                        /* 2 R */
 mov (HX_G,a1),a0
 add a3,a0
 HLPL
 mov d0,(HX_BG,a1)
 mov (HX_W,a1),a0
 add a3,a0
 HLPL
 mov d0,(HX_BW,a1)
4:
 mov d3,(HX_PJ,a1)
 mov (HX_AG,a1),d0                /* g <= 1 at both ends: nothing changes */
 mov (HX_BG,a1),d1
 or d1,d0
 cmp 2,d0
 bcs 8f
 mov (HX_NP,a1),d3                /* 8 pairs, both ends g >= 2: the short way (hrfast.s) */
 cmp 8,d3
 bne 10f
 mov (HX_AG,a1),d0
 cmp 2,d0
 bcs 10f
 cmp 2,d1
 bcs 10f
 jmp hr_fs
10:
 mov (HX_AW,a1),d2                /* acc = (32 a_w + 16) << 16 | (32 a_g + 16), step = (b_w - a_w) << 16 + b_g - a_g */
 mov (HX_BW,a1),d3
 sub d2,d3
 asl 16,d3
 mov (HX_BG,a1),d0
 mov (HX_AG,a1),d1
 sub d1,d0
 add d0,d3
 asl2 d3                          /* 8 pairs a cell: four times the step */
 asl 5,d2
 add 16,d2
 asl 16,d2
 asl 5,d1
 add 16,d1
 or d1,d2
 mov (HX_FP,a1),d0
 asl2 d0
 mov (HX_ROW,a1),a0
 add d0,a0
 mov (HX_NP,a1),d0
 /* a0 = first pair, d0 = pairs >= 1, d2 = acc, d3 = step; per pair g = (acc & 0xffe0) >> 5,
  * w = acc >> 21; the leading pairs with g <= 1 skipped, the segment ends at the next g <= 1 (g is monotonic) */
 mov d2,a2
 mov d3,a3
11:
 mov a2,d1
 and 0xffc0,d1
 bne 12f
 add a3,a2
 add 4,a0
 add -1,d0
 bne 11b
 bra 9f
12:
 asl2 d0                          /* a1 = this photo's hl_cb / hl_cr (and the context) */
 mov a0,d1
 add d0,d1
 mov d1,(HX_TE,a1)
 mov (HX_TE,a1),d0
 cmp d0,a0
 beq 9f
16:
 HLPS 0
 add 4,a0
 mov (HX_TE,a1),d0
 cmp d0,a0
 beq 9f
 jmp 16b
9:
8:
hr_nx:
 mov (HX_N,a1),d0
 add -1,d0
 mov d0,(HX_N,a1)
 beq 29f
 jmp 1b
29:
 ret [d2,d3,a2,a3],72
.section .ext12,"ax"

/* hl_div: `call hl_div,[d2,d3,a2,a3],20`, d0 / d1 (unsigned, d1 > 0) -> d0, shift and subtract. */
hl_div:
 mov d0,d2
 mov d1,d3
 clr d0
 clr d1
 mov 32,a2
1:
 asl 1,d1
 cmp 0,d2
 bge 2f
 or 1,d1
2:
 asl 1,d2
 asl 1,d0
 cmp d3,d1
 bcs 3f
 sub d3,d1
 or 1,d0
3:
 add -1,a2
 cmp 0,a2
 bne 1b
 ret [d2,d3,a2,a3],20


/* hl_blur: `call hl_blur,[d2,d3,a2,a3],44` (h4; h7: in place, no temp), a0 = grid (u16 GW x GH), d0 = passes >= 1,
 * d1 = GW | GH << 16: passes [1 2 1] across every row, then passes down every column.
 * Locals (0) call slot, (4) grid, (8) passes, (12) GW, (16) GH, (20) row / column, (24) passes left. */
hl_blur:
 mov a0,(4,sp)
 mov d0,(8,sp)
 mov d1,d0
 and 0xffff,d0
 mov d0,(12,sp)
 lsr 16,d1
 mov d1,(16,sp)
 mov (8,sp),d0
 mov d0,(24,sp)
1:
 clr d0
 mov d0,(20,sp)
2:
 mov (20,sp),d0
 mov (12,sp),d1
 mul d1,d0
 add d0,d0
 mov (4,sp),d1
 add d1,d0
 mov d0,a0
 mov (12,sp),d0
 mov 2,d1
 call hl_b1,[d2,d3,a2,a3],20
 mov (20,sp),d0
 inc d0
 mov d0,(20,sp)
 mov (16,sp),d1
 cmp d1,d0
 bcs 2b
 mov (24,sp),d0
 add -1,d0
 mov d0,(24,sp)
 bne 1b
 mov (8,sp),d0
 mov d0,(24,sp)
3:
 clr d0
 mov d0,(20,sp)
4:
 mov (20,sp),d0
 add d0,d0
 mov (4,sp),d1
 add d1,d0
 mov d0,a0
 mov (16,sp),d0
 mov (12,sp),d1
 add d1,d1
 call hl_b1,[d2,d3,a2,a3],20
 mov (20,sp),d0
 inc d0
 mov d0,(20,sp)
 mov (12,sp),d1
 cmp d1,d0
 bcs 4b
 mov (24,sp),d0
 add -1,d0
 mov d0,(24,sp)
 bne 3b
 ret [d2,d3,a2,a3],44

/* hl_b1: `call hl_b1,[d2,d3,a2,a3],20`, a0 = first value (u16), d0 = n >= 1, d1 = stride in bytes, in place (h7):
 * v[i] = (t[i] + 2 t[i+1] + t[i+2] + 2) >> 2 with t = v[0], v[0..n-1], v[n-1]; the old v[i - 1] is kept in d1. */
hl_b1:
 mov d1,d3                        /* stride */
 add -1,d0
 mul d3,d0
 mov a0,d1
 add d0,d1
 mov d1,a1                        /* the last value */
 movhu (a0),d2                    /* cur */
 mov d2,d1                        /* prev (t[0] = v[0]) */
 cmp a1,a0
 beq 3f
1:
 movhu (d3,a0),d0                 /* next */
 add d2,d1
 add d2,d1
 add d0,d1
 add 2,d1
 lsr 2,d1
 movhu d1,(a0)
 mov d2,d1
 mov d0,d2
 add d3,a0
 cmp a1,a0
 bne 1b
3:                                /* the last: next = itself */
 add d2,d1
 add d2,d1
 add d2,d1
 add 2,d1
 lsr 2,d1
 movhu d1,(a0)
 ret [d2,d3,a2,a3],20

/* hl_open: as the block's xb_open: `call hl_open,[d2,d3,a2,a3],28`, d0 = bus address, d1 = length -> a0 = CPU
 * address or 0, d0 = lock token (held: give it back with `call UNLOCK,[d2],8`), d1 = 1 window / 0. */
hl_open:
 mov d0,a3
 mov d1,d3
 clr d0
 call LOCK,[d2],8
 mov d0,a2
 clr d2
 mov a3,d0
 cmp 0x08000000,d0
 bcs 7f
 cmp 0xa0000000,d0
 bcs 3f
 cmp 0xb8000000,d0
 bcc 3f
 mov a3,a0
 bra 8f
3:
 and 0x07ffffff,d0
 add d3,d0
 cmp 0x08000001,d0
 bcc 7f
 mov (0x8050),d1
 mov 0x98100058,a0
 cmp 0,d1
 beq 4f
 add 0x400,a0
 cmp 1,d1
 beq 4f
 add 0x400,a0
 cmp 2,d1
 beq 4f
 add 0x800,a0
4:
 mov (a0),d1
 lsr 24,d1
 mov a3,d0
 lsr 27,d0
 cmp d0,d1
 bne 5f
 mov a3,d0
 and 0x07ffffff,d0
 or 0xb8000000,d0
 mov d0,a0
 mov 1,d2
 bra 8f
5:
 mov a3,a0
 call WINMAP,[d2,d3,a2,a3],28
 mov 1,d2
 bra 8f
7:
 mov 0,a0
8:
 mov a2,d0
 mov d2,d1
 ret [d2,d3,a2,a3],28
