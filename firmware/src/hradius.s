/* Halation Radius: Tight / Medium / Wide.
 *
 * The block's capture code calls HL_RUN = hl_sel, which picks the radius for hr_run: 16 px cells with a peak-preserving
 * spread (research/halation/hr_model.py is its exact model):
 *   A. every 4th row, Y0 of every pair (hr_pa): per 16 x 16 px cell (8 pairs) the excess over HL_T (Ef) and the Y0 >> 2
 *      sum (Qf); no excess anywhere: done, no glow. A 64 px excess grid E6 (2 x the sum of 4 x 4 cells) for the
 *      bright-frame decision: a tight and a broad blur, mixed; n = cells with u >= HL_COVU: no glow at n >= HL_COVHI %
 *      of the cells, full strength up to HL_COVLO %, faded between (sc)
 *   B. v = (32 Ef HR_GAIN + 128) >> 8; across every row, then down every column, forward and back:
 *      v[i] = max(v[i], (v[i -/+ 1] D) >> 8) (hr_dk; D by radius: the glow falls to 10 % at 32 / 64 / 128 px); one
 *      [1 2 1] pass (hl_blur); u by v0.40's table, g = (((u gmax) >> 8) sc) >> 8. Only for a photo with a g >= 2: the
 *      cell's w = min(255, HL_WMUL (255 - 4 Qf / samples)) in place of Qf
 *   C. per row g and w lerped between the two nearest cell rows, then per pair between cell centers:
 *      Y += ((255 - Y) g HL_KY) >> 16 per pixel; with c = (g w) >> 8: Cb / Cr += (c HL_KCB / HL_KCR) >> 8 (floor,
 *      clamped). Bands of 16 rows (8 at the top), segments of 8 pairs (hr_bd / hr_row), the
 *      ends lerped down with wy x 4 (= /16) and across with the step x 4 (= /8): v0.40's paint (halation.s hr_row), a
 *      whole segment by table (hrfast.s). Nothing is drawn where the photo's Border covers a whole segment or row
 * The grids live in a work area at the end of the GX4-proven reserve (build.py checks it is free; #124: not loaded),
 * through its cached view; FLUSH after zeroing and at the end. One pass at a time owns it (hr_busy, bset on the
 * uncached alias). A second pass at the same moment sleeps until the first is done. A frame with more than HR_MAXC
 * cells, and a photo that waited HR_WAIT, get no glow.
 * hr_run's frame (`call ..,[d2,d3,a2,a3],124`), whose locals hr_bd / hr_row read:
 * (4) rec, (8) gmax, (12) W, (16) H, (20) pitch, (24) bus, (28) pairs, (32) GW, (36) GH, (40) Ef / v / g, (44) the
 * list, (48) K / n_lo, (52) y, (56) token, (60) cached, (64) row address / sc, (68) pass C's rows per lock, (72) cells,
 * (76) rows in this group, (80) Qf / w, (84) B row - A row bytes, (88) n / the row estimate, (92) the band's end,
 * (96) the band's A row bytes / cy, (100) n_hi / the list's length / sampled rows of a cell row, (104) the strength word. */

 .section .ext14,"ax"

 .set HR_WRK, 0x60fe6000          /* the work area. #124: scratch RAM above section 6's loaded end, after CV_WRK, to
                                   * 0x6103f000 (not loaded; hr_run zeroes what it reads; build.py checks the place) */
 .set HR_MAXC, 78732              /* fine cells: 324 x 243 = the largest frame (5184 x 3888); a bigger frame gets no glow */
 .set HR_MAXC6, 8192              /* 64 px cells */
 .set HR_WAIT, 3000000            /* us a photo waits for the work area, at most (a pass takes under 1 s) */
 .set HR_EF, HR_WRK               /* Ef, then v, then g (u16) */
 .set HR_QF, HR_EF + 2 * HR_MAXC  /* Qf, then w (u16) */
 .set HR_E6, HR_QF + 2 * HR_MAXC  /* the 64 px excess, then its mix */
 .set HR_E6B, HR_E6 + 2 * HR_MAXC6 /* its broad copy */
 .set HR_LIST, HR_E6B + 2 * HR_MAXC6 /* the band's segments, (first pair, pairs) u16 pairs: GW + 1 <= 513 of them;
                                   * in pass C hr_row's context (HL_XB) is just before it, over the end of HR_E6B */
 .set HR_END, HR_LIST + 4096
 .if HL_WMUL - 2
 .error "w is made with an add: HL_WMUL must be 2"
 .endif
 .set HR_BW, 0x400                /* the strength word's black and white bit (rz_effx's bit 2, << 8) */
 .set HR_GAIN, 66                 /* the edge glow's strength (research tune_one.py) */

/* hl_sel: `call hl_sel,[d2,d3,a2,a3],124`, a0 = buffer record, d0 = strength | radius << 8 (the
 * capture passes each COLOR's Halation Radius, rz_eff), d1 = the photo's Border (-5..5, anything else: none),
 * a1 = the photo's job (crop.s cr_asp).
 * Radius 0 there: hr_rad's (0 in a release; the emulator checks
 * and the fixed-radius test builds set it); still 0: Medium. */
 .globl hl_sel
hl_sel:
 mov d1,d3                        /* the photo's Border, -5..5: its width 0..5 in bits 12..14 */
 cmp 0,d3
 bge 2f
 not d3
 inc d3
2:
 cmp 5,d3
 bls 3f
 clr d3
3:
 asl 12,d3
 mov d0,d2
 and HR_BW,d2                     /* black and white (rz_effx): kept with this photo's strength word */
 mov d0,d1
 lsr 8,d1
 and 3,d1
 and 0xff,d0
 cmp 0,d1
 bne 1f
 movbu (hr_rad),d1
 cmp 0,d1
 bne 1f
 mov 2,d1                         /* menu-order: a film as built gets Medium */
1:
 asl 8,d1
 or d1,d2
 or d3,d2
 lsr 8,d1
 jmp hr_run

/* hr_run: as hl_sel's frame, a0 = record, d0 = strength 1..5, d1 = radius 1..3, d2 = radius << 8 | HR_BW for a gray
 * glow | the Border's width 0..5 << 12, a1 = the photo's job. Nothing global is written before the work area is ours (hr_busy): a second
 * pass at the same moment leaves the first one's hr_lv / hr_d / grid sizes
 * alone and waits. (104,sp) = strength | d2 | the photo's aspect << 24. */
hr_run:
 mov a0,(4,sp)
 or d0,d2
 mov d0,d3
 call cr_asp,[],0                 /* keeps a0 */
 asl 24,d0
 or d0,d2
 mov d3,d0
 mov d2,(104,sp)
 cmp 1,d0
 bcs 99f
 cmp 5,d0
 bhi 99f
 add -1,d0
 asl2 d0
 mov hl_gmax,a1
 add d0,a1
 mov (a1),d0
 mov d0,(8,sp)
 movhu (16,a0),d0                 /* format 0x0c02 only */
 cmp 0x0c02,d0
 bne 99f
 mov (4,a0),d0
 cmp 0,d0
 bne 99f
 movhu (20,a0),d0                 /* W: 64 .. 8192, a multiple of 4 */
 cmp 64,d0
 bcs 99f
 cmp 8193,d0
 bcc 99f
 btst 3,d0
 bne 99f
 mov d0,(12,sp)
 lsr 1,d0
 mov d0,(28,sp)
 movhu (18,a0),d1                 /* memHw >= W */
 mov (12,sp),d0
 cmp d0,d1
 bcs 99f
 btst 1,d1                        /* memHw even and the buffer 4-byte aligned (word stores in pass C) */
 bne 99f
 mov (a0),d0
 btst 3,d0
 bne 99f
 add d1,d1
 mov d1,(20,sp)
 movhu (22,a0),d1                 /* H >= 64 */
 cmp 64,d1
 bcs 99f
 mov d1,(16,sp)
 mov (a0),d0
 mov d0,(24,sp)
 mov (12,sp),d0                   /* GW, GH, cells (16 px) */
 add 15,d0
 lsr 4,d0
 mov d0,(32,sp)
 mov (16,sp),d1
 add 15,d1
 lsr 4,d1
 mov d1,(36,sp)
 mul d1,d0
 mov d0,(72,sp)
 cmp HR_MAXC,d0
 bhi 98f                          /* too many cells for the work area */
 mov (12,sp),d0                   /* the 64 px grid: GW6 x GH6 within HR_MAXC6 */
 add 63,d0
 lsr 6,d0
 mov (16,sp),d1
 add 63,d1
 lsr 6,d1
 mul d1,d0
 cmp HR_MAXC6,d0
 bhi 98f
 clr d3                           /* 1 once this photo waited */
 mov (USCLK),d2
45:
 mov hr_busy + 0x40000000,a0      /* the work area (and hr_run's globals): one pass at a time */
 mov 1,d0
 bset d0,(a0)
 beq 46f
 mov d2,d0                        /* another photo has it: sleep a tick and try again, up to HR_WAIT */
 mov (USCLK),d1                   /* it counts down */
 sub d1,d0
 and 0x7fffffff,d0
 cmp HR_WAIT,d0
 bcc 98f
 mov 1,d3
 mov 1,d0
hr_wdl:                           /* the sleep (tests stop here) */
 call sdl_dly_tsk,[d2,a2,a3],16
 bra 45b
46:
 mov (hr_wn),d0
 add d3,d0
 mov d0,(hr_wn)
 mov (104,sp),d0
 mov hl_cb,a1
 btst HR_BW,d0
 beq 1f
 mov hl_c0,a1                     /* a gray glow: no Cb / Cr */
1:
 mov a1,(hl_cp)
 and 0xff,d0
 mov d0,(hr_lv)
 mov (12,sp),d0
 add 63,d0
 lsr 6,d0
 mov d0,(hr_gw6)
 mov (16,sp),d1
 add 63,d1
 lsr 6,d1
 mov d1,(hr_gh6)
 mul d1,d0
 mov d0,(hr_c6)
 asl 16,d1
 mov (hr_gw6),d0
 or d0,d1
 mov d1,(hr_d6)                   /* GW6 | GH6 << 16 */
 mov (104,sp),d0                  /* D for the radius (1..3; anything else: Medium) */
 lsr 8,d0
 and 3,d0                         /* not HR_BW */
 cmp 0,d0
 bne 2f
 mov 2,d0
2:
 asl2 d0
 mov hr_dtab,a0
 add d0,a0
 mov (a0),d0
 mov d0,(hr_d)
 clr d2                           /* the Border covers B rows and Bp pairs a side (as bd_run): no glow drawn there */
 clr d3
 mov (104,sp),d1
 lsr 12,d1
 and 7,d1
 beq 6f
 movbu (107,sp),d0                /* the photo's aspect. A crop has its Border elsewhere: all rows drawn */
 add -1,d0
 cmp 9,d0
 bcc 4f
 asl 3,d0
 mov cr_bdt,a0
 add d0,a0
 movbu (a0),d0
 cmp 0,d0
 bne 6f
4:
 add -1,d1
 asl2 d1
 mov bd_tab,a0
 add d1,a0
 mov (a0),d2
 mov (12,sp),d0                   /* B = (min(W, H) x the level's width) >> 16, at least 1 */
 mov (16,sp),d1
 cmp d1,d0
 bls 5f
 mov d1,d0
5:
 mul d0,d2
 lsr 16,d2
 bne 7f
 mov 1,d2
7:
 mov d2,d3                        /* Bp = (B + 1) / 2 */
 inc d3
 lsr 1,d3
6:
 mov d2,(hr_by)
 mov d3,(hr_bp)
 mov (16,sp),d0
 sub d2,d0
 mov d0,(hr_ye)
 mov (28,sp),d0
 sub d3,d0
 mov d0,(hr_pe)
 mov HR_EF,d0
 mov d0,(40,sp)
 mov HR_LIST,d0
 mov d0,(44,sp)
 mov HR_QF,d0
 mov d0,(80,sp)
 mov (40,sp),a0                   /* zero Ef and Qf */
 mov (80,sp),a1
 mov (72,sp),d1
 clr d0
3:
 movhu d0,(a0)
 movhu d0,(a1)
 add 2,a0
 add 2,a1
 add -1,d1
 bne 3b
 call FLUSH,[d2,d3],16            /* our lines out, and no stale lines in the window's cached view */
 clr d0
 call hl_tk,[d2,d3],12

 /* ---- A. every 4th row, Y0 of every pair (hr_pa); K sampled rows per lock */
 mov (28,sp),d0                   /* K = max(1, HL_LOCKN / (HL_PA_PAIR pairs + HL_PA_CELL GW + 40)) */
 mov HL_PA_PAIR,d1
 mul d1,d0
 mov (32,sp),d1
 mov HL_PA_CELL,d2
 mul d2,d1
 add d1,d0
 add 40,d0
 mov d0,d1
 mov HL_LOCKN,d0
 call hl_div,[d2,d3,a2,a3],20
 cmp 1,d0
 bcc 5f
 mov 1,d0
5:
 mov d0,(48,sp)
 clr d0
 mov d0,(52,sp)
10:
 mov (16,sp),d1                   /* this group: min(K, the sampled rows left) */
 mov (52,sp),d0
 sub d0,d1
 add 3,d1
 lsr 2,d1
 mov (48,sp),d0
 cmp d0,d1
 bcc 11f
 mov d1,d0
11:
 mov d0,(76,sp)
12:
 mov (76,sp),d1                   /* rows y, y + 4, ..: 4 (K - 1) pitch + 4 pairs bytes */
 add -1,d1
 asl2 d1
 mov (20,sp),d0
 mul d0,d1
 mov (28,sp),d0
 asl2 d0
 add d0,d1
 mov (52,sp),d0
 mov (20,sp),d2
 mul d2,d0
 mov (24,sp),d2
 add d2,d0
 call hl_open,[d2,d3,a2,a3],28
 mov d0,(56,sp)
 cmp 0,a0
 bne 13f
 mov (76,sp),d0                   /* across the window's edge: one row at a time */
 cmp 1,d0
 beq 18f
 mov (56,sp),d0
 call UNLOCK,[d2],8
 mov 1,d0
 mov d0,(76,sp)
 bra 12b
13:
 mov a0,d0
 cmp 0xb8000000,d0
 bcs 14f
 add -0x40000000,d0               /* the window's cached view */
14:
 mov d0,(64,sp)
15:
 mov (52,sp),d0                   /* this row's Ef and Qf rows */
 lsr 4,d0
 mov (32,sp),d1
 mul d1,d0
 add d0,d0
 mov (40,sp),a2
 add d0,a2
 mov (80,sp),a3
 add d0,a3
 mov (64,sp),a0
 mov (28,sp),d0
 call hr_pa,[d2,d3,a2,a3],24
 mov (20,sp),d1
 asl2 d1
 mov (64,sp),d0
 add d1,d0
 mov d0,(64,sp)
 mov (52,sp),d0
 add 4,d0
 mov d0,(52,sp)
 mov (76,sp),d0
 add -1,d0
 mov d0,(76,sp)
 bne 15b
 mov (56,sp),d0                   /* no FLUSH per group: pass A only reads, a remap flushes, and one follows the pass */
 call UNLOCK,[d2],8
 bra 19f
18:                               /* a row across the window's edge: not counted */
 mov (56,sp),d0
 call UNLOCK,[d2],8
 mov (52,sp),d0
 add 4,d0
 mov d0,(52,sp)
19:
 call hl_yld,[d2,d3,a2,a3],20     /* the CPU to the camera while the button is half-pressed */
 mov (52,sp),d0
 mov (16,sp),d1
 cmp d1,d0
 bcs 10b
 call FLUSH,[d2,d3],16
 mov 1,d0
 call hl_tk,[d2,d3],12

 mov (40,sp),a0                   /* nothing above HL_T in the whole photo: no glow, no map */
 mov (72,sp),d1
 clr d2
16:
 movhu (a0),d0
 or d0,d2
 add 2,a0
 add -1,d1
 bne 16b
 cmp 0,d2
 bne 17f
 jmp 90f
17:

 /* ---- E6 += each cell's Ef */
 mov HR_E6,a0
 mov (hr_c6),d1
 clr d0
20:
 movhu d0,(a0)
 add 2,a0
 add -1,d1
 bne 20b
 mov (40,sp),a3
 clr d3                           /* cy */
21:
 mov d3,d0                        /* E6's row */
 lsr 2,d0
 mov (hr_gw6),d1
 mul d1,d0
 add d0,d0
 add HR_E6,d0
 mov d0,a2
 clr d2                           /* cx */
22:
 movhu (a3),d0
 cmp 0,d0
 beq 23f
 mov d2,d1                        /* E6[cy / 4][cx / 4] += Ef */
 lsr 2,d1
 add d1,d1
 mov a2,a0
 add d1,a0
 movhu (a0),d1
 add d1,d0
 movhu d0,(a0)
23:
 add 2,a3
 inc d2
 mov (32,sp),d0
 cmp d0,d2
 bcs 22b
 inc d3
 mov (36,sp),d0
 cmp d0,d3
 bcs 21b

 /* ---- the bright-frame decision on E6 (2 x the sums): its blurs, mix, table and count */
 mov HR_E6,a0
 mov HR_E6B,a1
 mov (hr_c6),d1
30:
 movhu (a0),d0
 add d0,d0
 movhu d0,(a0)
 movhu d0,(a1)
 add 2,a0
 add 2,a1
 add -1,d1
 bne 30b
 mov HR_E6,a0
 mov HL_BLUR,d0
 mov (hr_d6),d1
 call hl_blur,[d2,d3,a2,a3],44
 mov HR_E6B,a0
 mov HL_BLUR2,d0
 mov (hr_d6),d1
 call hl_blur,[d2,d3,a2,a3],44
 mov HR_E6,a0                     /* v6 = (E6 (256 - HL_MIX) + E6B HL_MIX + 128) >> 8; n = cells with u6 >= HL_COVU */
 mov HR_E6B,a1
 mov (hr_c6),d3
 mov 0,a2                         /* n */
31:
 movhu (a0),d0
 mov 256 - HL_MIX,d1
 mul d1,d0
 movhu (a1),d1
 mov HL_MIX,d2
 mul d2,d1
 add d1,d0
 add 128,d0
 lsr 8,d0
 cmp 1024,d0
 bcc 32f
 lsr 2,d0
 mov hl_lo,a3
 bra 34f
32:
 lsr 8,d0
 cmp 255,d0
 bls 33f
 mov 255,d0
33:
 mov hl_hi,a3
34:
 add d0,a3
 movbu (a3),d0                    /* u6 */
 cmp HL_COVU,d0
 bcs 35f
 inc a2
35:
 add 2,a0
 add 2,a1
 add -1,d3
 bne 31b
 mov a2,d0
 mov d0,(88,sp)
 mov (hr_c6),d0                   /* n_lo, n_hi = cells6 x HL_COVLO / 100, x HL_COVHI / 100 */
 mov HL_COVLO,d1
 mul d1,d0
 mov 100,d1
 call hl_div,[d2,d3,a2,a3],20
 mov d0,(48,sp)
 mov (hr_c6),d0
 mov HL_COVHI,d1
 mul d1,d0
 mov 100,d1
 call hl_div,[d2,d3,a2,a3],20
 mov d0,(100,sp)
 mov (88,sp),d2
 cmp d0,d2
 bcc 90f                          /* too much of the frame is bright: no halation */
 mov 256,d0
 mov (48,sp),d1
 cmp d1,d2
 bls 36f
 mov (100,sp),d0                  /* sc = ((n_hi - n) 256) / (n_hi - n_lo) */
 sub d2,d0
 asl 8,d0
 mov (100,sp),d2
 sub d1,d2
 mov d2,d1
 call hl_div,[d2,d3,a2,a3],20
36:
 mov d0,(64,sp)

 /* ---- B. the spread: v = (32 Ef HR_GAIN + 128) >> 8, then hr_dk across every row and down every column, then one
  * [1 2 1] pass */
 clr d0
 mov d0,(96,sp)
38:
 mov (96,sp),d0                   /* row cy */
 mov (32,sp),d1
 mul d1,d0
 add d0,d0
 mov (40,sp),d1
 add d1,d0
 mov d0,a0
 mov d0,a1
 mov (32,sp),d3
 clr d2
37:
 movhu (a1),d0
 cmp 0,d0
 beq 371f
 mov 32 * HR_GAIN,d1
 mul d1,d0
 add 128,d0
 lsr 8,d0
 movhu d0,(a1)
 mov 1,d2
371:
 add 2,a1
 add -1,d3
 bne 37b
 cmp 0,d2
 beq 381f                         /* an empty row spreads nothing */
 mov (32,sp),d0
 mov 2,d1
 call hr_dk,[d2,d3,a2,a3],20
381:
 mov (96,sp),d0
 inc d0
 mov d0,(96,sp)
 mov (36,sp),d1
 cmp d1,d0
 bcs 38b
 clr d0
 mov d0,(96,sp)
39:
 mov (96,sp),d0                   /* column cx */
 add d0,d0
 mov (40,sp),d1
 add d1,d0
 mov d0,a0
 mov (36,sp),d0
 mov (32,sp),d1
 add d1,d1
 call hr_dk,[d2,d3,a2,a3],20
 mov (96,sp),d0
 inc d0
 mov d0,(96,sp)
 mov (32,sp),d1
 cmp d1,d0
 bcs 39b
 mov (36,sp),d1
 asl 16,d1
 mov (32,sp),d0
 or d0,d1
 mov (40,sp),a0
 mov 1,d0
 call hl_blur,[d2,d3,a2,a3],44

 /* ---- the map: u by v0.40's table, g = (((u gmax) >> 8) sc) >> 8 in place; OR of g */
 mov (40,sp),a0
 mov (72,sp),d3
 clr d2
40:
 movhu (a0),d0
 cmp 0,d0                         /* v = 0: u = hl_lo[0] = 1, g = gmax >> 8 = 0 */
 beq 44f
 cmp 1024,d0
 bcc 41f
 lsr 2,d0
 mov hl_lo,a1
 bra 42f
41:
 lsr 8,d0
 cmp 255,d0
 bls 43f
 mov 255,d0
43:
 mov hl_hi,a1
42:
 add d0,a1
 movbu (a1),d0                    /* u */
 mov (8,sp),d1
 mul d1,d0
 lsr 8,d0
 mov (64,sp),d1
 mul d1,d0
 lsr 8,d0
 movhu d0,(a0)
 or d0,d2
44:
 add 2,a0
 add -1,d3
 bne 40b
 cmp 2,d2
 bcs 90f                          /* no g >= 2 anywhere: nothing changes */

 /* ---- w in place of Qf, only for a photo that gets a glow (B = 4 Qf / samples, a full cell: Qf >> 3) */
 mov (80,sp),a2
 clr d0
 mov d0,(96,sp)                   /* cy */
24:
 mov (96,sp),d0                   /* sampled rows of this cell row: (min(16, H - 16 cy) + 3) >> 2 */
 asl 4,d0
 mov (16,sp),d1
 sub d0,d1
 cmp 16,d1
 bls 25f
 mov 16,d1
25:
 add 3,d1
 lsr 2,d1
 mov d1,(100,sp)
 clr d2                           /* cx: the full cells first (8 pairs, 4 sampled rows) */
 cmp 4,d1
 bne 27f
 mov (28,sp),d3
 lsr 3,d3                         /* full cells in a row, >= 4 (W >= 64) */
26:
 movhu (a2),d0
 lsr 3,d0                         /* B = 4 Qf / 32 */
 mov 255,d1
 sub d0,d1
 add d1,d1
 cmp 255,d1
 bls 261f
 mov 255,d1
261:
 movhu d1,(a2)
 add 2,a2
 inc d2
 cmp d3,d2
 bcs 26b
27:                               /* the last column's part cell, or a short last row */
 mov (32,sp),d0
 cmp d0,d2
 bcc 29f
 mov d2,d0                        /* pairs of this cell column: min(8, pairs - 8 cx) */
 asl 3,d0
 mov (28,sp),d1
 sub d0,d1
 cmp 8,d1
 bls 28f
 mov 8,d1
28:
 mov (100,sp),d0
 mul d0,d1                        /* samples */
 movhu (a2),d0
 asl2 d0
 call hl_div,[d2,d3,a2,a3],20     /* B */
 mov 255,d1
 sub d0,d1
 add d1,d1
 cmp 255,d1
 bls 281f
 mov 255,d1
281:
 movhu d1,(a2)
 add 2,a2
 inc d2
 bra 27b
29:
 mov (96,sp),d0
 inc d0
 mov d0,(96,sp)
 mov (36,sp),d1
 cmp d1,d0
 bcs 24b
 mov 2,d0                         /* the map done */
 call hl_tk,[d2,d3],12
 mov HR_LIST - 512,a0             /* this photo's color table (512 B) into hr_row's context, before the list */
 mov (hl_cp),a1
 mov 128,d1
47:
 mov (a1),d0
 mov d0,(a0)
 inc4 a0
 inc4 a1
 add -1,d1
 bne 47b
 call hr_tb,[d2,d3,a2,a3],20

 /* ---- C. bands of rows that share their cell rows: the top rows (y < 8: cell row 0 alone), then per cell row r0
  * the rows 8 + 16 r0 .. + 15 (r0 and r0 + 1, wy = (y - 8) & 15), then the last rows (cell row GH - 1 alone) */
 mov (hr_by),d0
 mov d0,(52,sp)
50:
 mov (52,sp),d0
 mov (hr_ye),d1
 cmp d1,d0
 bcc 90f
 clr d1                           /* A: cell row 0 */
 mov 8,d2                         /* the band's end */
 clr d3                           /* B - A: none */
 cmp 8,d0
 bcs 53f
 add -8,d0
 lsr 4,d0                         /* r0 */
 mov (36,sp),d1
 add -1,d1
 mov (16,sp),d2
 cmp d1,d0
 bcc 53f                          /* r0 >= GH - 1: the last row alone, to the end */
 mov d0,d1
 asl 4,d0
 add 24,d0
 mov d0,d2
 mov (32,sp),d3
 add d3,d3
53:
 mov (hr_ye),d0
 cmp d0,d2
 bls 54f
 mov d0,d2
54:
 mov d2,(92,sp)
 mov d3,(84,sp)
 mov (32,sp),d0
 mul d0,d1
 add d1,d1
 mov d1,(96,sp)
 mov sp,a0
 call hr_bd,[d2,d3,a2,a3],28      /* the list, its length (100), the estimate (88) */
 mov (100,sp),d0
 cmp 0,d0
 beq 69f                          /* nothing can glow in this band */
 mov (88,sp),d1                   /* rows per lock: max(1, HL_LOCKN / the estimate) */
 mov HL_LOCKN,d0
 call hl_div,[d2,d3,a2,a3],20
 cmp 1,d0
 bcc 55f
 mov 1,d0
55:
 mov d0,(68,sp)
56:
 mov (92,sp),d1                   /* this group: min(K, the band's rows left) */
 mov (52,sp),d0
 sub d0,d1
 mov (68,sp),d0
 cmp d0,d1
 bcc 57f
 mov d1,d0
57:
 mov d0,(76,sp)
58:
 mov (76,sp),d1                   /* rows y .. y + K - 1: (K - 1) pitch + 4 pairs bytes */
 add -1,d1
 mov (20,sp),d0
 mul d0,d1
 mov (28,sp),d0
 asl2 d0
 add d0,d1
 mov (52,sp),d0
 mov (20,sp),d2
 mul d2,d0
 mov (24,sp),d2
 add d2,d0
 call hl_open,[d2,d3,a2,a3],28
 mov d0,(56,sp)
 cmp 0,a0
 bne 60f
 mov (76,sp),d0                   /* across the window's edge: one row at a time */
 cmp 1,d0
 beq 66f
 mov (56,sp),d0
 call UNLOCK,[d2],8
 mov 1,d0
 mov d0,(76,sp)
 bra 58b
60:
 mov a0,d0
 clr d1
 cmp 0xb8000000,d0
 bcs 61f
 add -0x40000000,d0               /* the window's cached view */
 mov 1,d1
61:
 mov d1,(60,sp)
 mov d0,(64,sp)
62:
 clr d2                           /* wy x 4: ((y - 8) & 15) x 4 in a band of two cell rows, else 0 (hr_row's lerp is /64) */
 mov (84,sp),d0
 cmp 0,d0
 beq 63f
 mov (52,sp),d2
 add -8,d2
 and 15,d2
 asl2 d2
63:
 mov (64,sp),a0
 mov sp,a1
 call hr_row,[d2,d3,a2,a3],72
 mov (64,sp),d0
 mov (20,sp),d1
 add d1,d0
 mov d0,(64,sp)
 mov (52,sp),d0
 inc d0
 mov d0,(52,sp)
 mov (76,sp),d0
 add -1,d0
 mov d0,(76,sp)
 bne 62b
 mov (60,sp),d0
 cmp 0,d0
 beq 65f
 call FLUSH,[d2,d3],16
65:
 mov (56,sp),d0
 call UNLOCK,[d2],8
 bra 67f
66:                               /* a row across the window's edge: left as it is */
 mov (56,sp),d0
 call UNLOCK,[d2],8
 mov (52,sp),d0
 inc d0
 mov d0,(52,sp)
67:
 call hl_yld,[d2,d3,a2,a3],20
 mov (52,sp),d0
 mov (92,sp),d1
 cmp d1,d0
 bcs 56b
 jmp 50b
69:
 mov (92,sp),d0
 mov d0,(52,sp)
 jmp 50b
90:
 mov 3,d0                         /* the end */
 call hl_tk,[d2,d3],12
 call FLUSH,[d2,d3],16            /* our lines out of this CPU's cache: the next pass may run on another CPU */
 mov hr_busy + 0x40000000,a0
 clr d0
 movbu d0,(a0)
99:
 ret [d2,d3,a2,a3],124
98:                               /* no glow for this photo (the work area is not ours: only the count is written) */
 mov (hr_nn),d0
 inc d0
 mov d0,(hr_nn)
 bra 99b

/* hr_pa: `call hr_pa,[d2,d3,a2,a3],24`, a0 = the row's first pair, d0 = pairs, a2 / a3 = this row's Ef / Qf cells
 * (u16): per cell (8 pairs, fewer in the last column) Ef += sum of max(0, Y0 - HL_T), Qf += sum of Y0 >> 2. A full
 * cell: one run of eight Y0, ORed and compared once (HLA8S); hl_x8s only when the OR is above HL_T. a1 = the row's end. */
hr_pa:
 asl2 d0
 add a0,d0
 mov d0,a1
1:
 mov a1,d0
 sub a0,d0                        /* bytes left in the row */
 beq 9f
 clr d2                           /* Y0 >> 2 sum */
 clr d3                           /* excess sum */
 cmp 32,d0
 bcs 5f
 HLA8S
 add 32,a0
 bra 6f
5:                                /* the last column's part cell: one pair a turn */
7:
 movbu (a0),d0
 mov d0,d1
 lsr 2,d1
 add d1,d2
 cmp HL_T,d0
 bls 8f
 add -HL_T,d0
 add d0,d3
8:
 add 4,a0
 cmp a1,a0
 bne 7b
6:
 movhu (a2),d0
 add d3,d0
 movhu d0,(a2)
 add 2,a2
 movhu (a3),d0
 add d2,d0
 movhu d0,(a3)
 add 2,a3
 bra 1b
9:
 ret [d2,d3,a2,a3],24

/* hr_dk: `call hr_dk,[d2,d3,a2,a3],20`, a0 = first value (u16), d0 = n >= 1, d1 = stride in bytes, in place: forward
 * v[i] = max(v[i], (v[i - 1] D) >> 8) for i = 1..n-1, then back v[i] = max(v[i], (v[i + 1] D) >> 8) for i = n-2..0
 * (D = hr_d). */
hr_dk:
 mov d1,a2                        /* stride */
 mov (hr_d),d3
 mov d0,a3                        /* n */
 movhu (a0),d2                    /* prev */
 mov a0,a1
 mov a3,d1
 add -1,d1
 beq 9f
1:
 add a2,a1
 mov d2,d0
 mul d3,d0
 lsr 8,d0
 movhu (a1),d2
 cmp d2,d0
 bls 2f
 mov d0,d2
 movhu d2,(a1)
2:
 add -1,d1
 bne 1b
 mov a3,d1                        /* back from the last (d2 = its value) */
 add -1,d1
3:
 mov a1,d0
 mov a2,a0
 sub a0,d0
 mov d0,a1
 mov d2,d0
 mul d3,d0
 lsr 8,d0
 movhu (a1),d2
 cmp d2,d0
 bls 4f
 mov d0,d2
 movhu d2,(a1)
4:
 add -1,d1
 bne 3b
9:
 ret [d2,d3,a2,a3],20

/* hr_bd: the band's segments that can glow, as (first pair, pairs) u16 pairs in the list (44), their number in (100),
 * an estimate of a row's instructions in (88): segment j = 0..GW covers the pairs [0, 4) (j = 0), [8 j - 4, min(8 j + 4, pairs))
 * (0 < j < GW), [8 GW - 4, pairs) (j = GW), between the cell columns L = max(j - 1, 0) and R = min(j, GW - 1); listed
 * when g >= 2 at L or R in the band's cell row A (96) or B (A + (84)). `call hr_bd,[d2,d3,a2,a3],28`, a0 = hr_run's
 * frame. Locals (0) call slot, (4) first pair, (8) end. */
hr_bd:
 mov a0,a2
 mov (44,a2),a3
 clr d0
 mov d0,(100,a2)
 mov HL_C_ROW,d0
 mov d0,(88,a2)
 clr d3                           /* j */
1:
 clr d0                           /* first pair, end */
 mov 4,d1
 cmp 0,d3
 beq 4f
 mov d3,d0
 asl 3,d0
 add -4,d0
 mov (28,a2),d1                   /* pairs */
 cmp d1,d0
 bcc 9f                           /* past the row: no more segments */
 mov (32,a2),d2
 cmp d2,d3
 bcc 4f                           /* j = GW: to the row's end */
 mov d0,d2
 add 8,d2
 cmp d1,d2
 bcc 4f
 mov d2,d1
4:
 mov (hr_bp),d2                   /* all of it under the Border */
 cmp d1,d2
 bcc 8f
 mov (hr_pe),d2
 cmp d2,d0
 bcc 8f
 mov d0,(4,sp)
 mov d1,(8,sp)
 mov d3,d0                        /* L */
 cmp 0,d0
 beq 5f
 add -1,d0
5:
 add d0,d0
 mov (40,a2),a0
 mov (96,a2),d1
 add d1,a0
 add d0,a0
 mov (84,a2),d2
 movhu (a0),d0
 movhu (d2,a0),d1
 or d1,d0
 mov (32,a2),d1                   /* R */
 add -1,d1
 cmp d1,d3
 bcc 6f
 mov d3,d1
6:
 add d1,d1
 mov (40,a2),a0
 mov (96,a2),a1
 add a1,a0
 add d1,a0
 movhu (a0),d1
 or d1,d0
 movhu (d2,a0),d1
 or d1,d0
 cmp 2,d0
 bcs 8f                           /* g <= 1 at both ends in both cell rows */
 mov (4,sp),d0
 movhu d0,(a3)
 mov (8,sp),d1
 sub d0,d1
 movhu d1,(2,a3)
 add 4,a3
 mov (100,a2),d0
 inc d0
 mov d0,(100,a2)
 mov HL_C_PAIR,d0
 mul d1,d0
 add HL_C_SEG,d0
 mov (88,a2),d1
 add d1,d0
 mov d0,(88,a2)
8:
 inc d3
 mov (32,a2),d0
 cmp d0,d3
 bls 1b
9:
 ret [d2,d3,a2,a3],28

 .balign 4
hr_dtab:                          /* D by radius: round(256 exp(-16 ln 10 / R)), R = 32, 64, 128 px */
 .long 144, 81, 144, 192
hr_lv:
 .long 0
hr_by:                            /* the Border's rows, its pairs, the row and the pair where it starts again */
 .long 0
hr_bp:
 .long 0
hr_ye:
 .long 0
hr_pe:
 .long 0
hr_d:
 .long 0
hr_gw6:
 .long 0
hr_gh6:
 .long 0
hr_c6:
 .long 0
hr_d6:
 .long 0
hr_wn:                            /* photos that waited for the work area, photos left without a glow (debug log) */
 .long 0
hr_nn:
 .long 0
 .globl hr_rad
hr_rad:                           /* 0 as built (Medium), 1 Tight, 2 Medium, 3 Wide */
 .byte 0
 .balign 64
hr_busy:                          /* bit 0: hr_run has the work area. Uncached alias only, alone in its 64-byte line (as
                                   * hl_hp): the write-back of a cached neighbor would carry an old copy over it */
 .byte 0
 .balign 64
