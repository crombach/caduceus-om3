/* The border on the photo.
 * Entry point: bd_run (from the code block's xb_gs). Its live view preview is in borderlive.s. */
.section .ext12,"ax"

/* ================================================================== borders (2026-11-16; feature/image-borders)
 * Our own code. A white border (Y 255, Cb = Cr = 128) painted over the photo's outer edge, the same width on all four
 * sides, on our looks' stills with the Border row 1..5 (slot +50). Called by the code block's xb_gs after halation
 * and grain (buffer 0x1000 complete: YCbYCr 4:2:2 as hr_run takes it), so no glow, halo or grain on the border.
 * The JPEG keeps its size; the photo's outer B pixels are covered. RAW files are not touched.
 *   B = (S bd_tab[level - 1]) >> 16 rows top and bottom, S = min(W, H) (1.5 / 3 / 4.5 / 6 / 7.5 % of the short side,
 *   at least 1); left and right in whole pairs: Bp = (B + 1) / 2 pairs (2 Bp px; a pair shares its Cb / Cr).
 * Rows through hl_open as hr_run: several rows per lock (at most BD_LOCKN instructions by the estimate), written
 * through the window's cached view and FLUSHed before the lock goes; a group across the window's edge is retried one
 * row at a time, and a row across it one pair at a time (a pair that cannot be mapped is left as it is).
 * research/border/model.py is the exact model (research/border/emu_check.py: bit-exact in om-emu). */
 .set BD_LOCKN, 120000            /* instructions under one lock, at most (by the estimate), as HL_LOCKN */
 .set BD_PAIR, 4                  /* the estimate: per pair written, and per row */
 .set BD_ROW, 60
 .set BD_WORD, 0x80ff80ff         /* Y0 255, Cb 128, Y1 255, Cr 128 */
 .set BD_BLACK, 0x80008000        /* 2026-11-18, Border -5..-1: Y0 0, Cb 128, Y1 0, Cr 128 */
 .balign 4
bd_tab:                           /* the width per level, in 1 / 65536 of the short side: 1.5, 3, 4.5, 6, 7.5 % */
 .long 983, 1966, 2949, 3932, 4915

/* bd_run: `call bd_run,[d2,d3,a2,a3],88`, a0 = buffer record, a1 = the photo's job (cr_asp), d0 = level 1..5 white, -1..-5 black (2026-11-18, owner:
 * "make the border black ... so we could have white and black": one Border row -5..+5), anything else: nothing.
 * Locals: (0) call slot, (4) rec, (8) P = W / 2 pairs, (12) H, (16) pitch, (20) bus, (24) B rows, (28) Bp pairs,
 * (32) y, (36) the band's end row, (40) a: pairs from the left, (44) b: the right span's first pair (P - b pairs),
 * (48) K rows per lock, (52) rows in this group, (56) token, (60) cached, (64) the row's CPU address, (68) band 0..2.
 * d2 = BD_WORD or BD_BLACK throughout (the callee-saved registers are ours: xb_gs's call saves them). */
bd_run:
 mov a0,(4,sp)
 mov BD_WORD,d2                   /* 1..5: white */
 cmp 0,d0
 bge 3f
 not d0                           /* -1..-5: black, the same widths */
 inc d0
 mov BD_BLACK,d2
3:
 cmp 1,d0
 bcs 99f
 cmp 5,d0
 bhi 99f
 add -1,d0
 asl2 d0
 mov bd_tab,a3                    /* a1 is kept for cr_bdc */
 add d0,a3
 mov (a3),d3                      /* d3 = the level's width factor */
 movhu (16,a0),d0                 /* format 0x0c02 only (as hr_run) */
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
 mov d0,a2                        /* a2 = W */
 lsr 1,d0
 mov d0,(8,sp)                    /* P */
 movhu (18,a0),d1                 /* memHw >= W */
 cmp a2,d1
 bcs 99f
 add d1,d1
 mov d1,(16,sp)                   /* pitch */
 movhu (22,a0),d1                 /* H >= 64 */
 cmp 64,d1
 bcs 99f
 mov d1,(12,sp)
 mov (a0),d0
 mov d0,(20,sp)                   /* bus */
 mov a2,d0                        /* crop modes: a crop's own area of the buffer (crop.s cr_bdc) */
 mov sp,a0
 call cr_bdc,[d2,d3,a2,a3],28
 mov d0,a2
 mov d1,(32,sp)                   /* the margins past a crop's cut, until 15: (y is not set yet) */
 mov (12,sp),d1
 mov a2,d0                        /* S = min(W, H) */
 cmp d1,d0
 bls 1f
 mov d1,d0
1:
 mul d3,d0
 lsr 16,d0                        /* B */
 cmp 0,d0
 bne 2f
 mov 1,d0
2:
 mov d0,(24,sp)
 add 1,d0
 lsr 1,d0
 mov d0,(28,sp)                   /* Bp */
 /* 2026-11-18 (test 4): past a crop's cut sides the border goes on for cr_bdc's margins (rows, pairs), as far
  * as the buffer goes: the camera cuts its 1600 px preview a few px wider than the photo, and those px showed as a thin
  * line of picture at the preview's edge. The photo is cut where it was; B and Bp grow by the margin on the cut sides. */
 movhu (32,sp),d0
 cmp 0,d0
 beq 14f
 mov (24,sp),d1
 add d0,d1
 mov d1,(24,sp)                   /* B += mr */
 mov (12,sp),d1
 add d0,d1
 add d0,d1
 mov d1,(12,sp)                   /* H += 2 mr */
 mov (16,sp),d1
 mul d0,d1
 mov (20,sp),d0
 sub d1,d0
 mov d0,(20,sp)                   /* bus -= mr pitch */
14:
 movhu (34,sp),d0
 cmp 0,d0
 beq 15f
 mov (28,sp),d1
 add d0,d1
 mov d1,(28,sp)                   /* Bp += mp */
 mov (8,sp),d1
 add d0,d1
 add d0,d1
 mov d1,(8,sp)                    /* P += 2 mp */
 asl2 d0
 mov (20,sp),d1
 sub d0,d1
 mov d1,(20,sp)                   /* bus -= 4 mp */
15:
 clr d0
 mov d0,(68,sp)                   /* band 0: rows 0 .. B - 1, the whole width */
 mov d0,(32,sp)

10:                               /* ---- a band: y (32), its end (36), the spans (40) / (44), K (48) */
 mov (68,sp),d0
 cmp 1,d0
 beq 11f
 mov (8,sp),d1                    /* bands 0 and 2: the whole row (a = P, b = P) */
 mov d1,(40,sp)
 mov d1,(44,sp)
 mov (24,sp),d1                   /* band 0 ends at B, band 2 at H */
 cmp 0,d0
 beq 12f
 mov (12,sp),d1
 bra 12f
11:
 mov (28,sp),d1                   /* band 1: rows B .. H - B - 1, Bp pairs on each side */
 mov d1,(40,sp)
 mov (8,sp),d0
 sub d1,d0
 mov d0,(44,sp)
 mov (12,sp),d1
 mov (24,sp),d0
 sub d0,d1
12:
 mov d1,(36,sp)
 mov (68,sp),d0                   /* bands 0 and 2 of a photo as wide as its rows in memory: one run of bytes, which the */
 cmp 1,d0                         /* image processor fills (3 MB in about 2 ms). An error there: the CPU writes it */
 beq 16f
 mov (8,sp),d0
 asl2 d0
 mov (16,sp),d3
 cmp d3,d0
 bne 16f
 mov (32,sp),d0                   /* from row y, its rows x pitch bytes */
 sub d0,d1
 mul d3,d1
 mul d3,d0
 mov (20,sp),d3
 add d3,d0
 mov d0,a0
 mov 0,a1
 mov d1,d0
 mov d2,d1
 call ENG_FL,[d2,d3,a2,a3],136
 exthu d0
 cmp 0,d0
 bne 16f
 mov (36,sp),d0
 mov d0,(32,sp)
16:
 mov (40,sp),d0                   /* K = max(1, BD_LOCKN / (BD_PAIR (a + P - b) + BD_ROW)) */
 mov (8,sp),d1
 add d1,d0
 mov (44,sp),d1
 sub d1,d0
 asl2 d0                          /* BD_PAIR = 4 */
 add BD_ROW,d0
 mov d0,d1
 mov BD_LOCKN,d0
 call hl_div,[d2,d3,a2,a3],20
 cmp 1,d0
 bcc 13f
 mov 1,d0
13:
 mov d0,(48,sp)

20:                               /* ---- a group: min(K, the band's rows left) */
 mov (32,sp),d0
 mov (36,sp),d1
 cmp d1,d0
 bcc 40f                          /* the band is done */
 sub d0,d1
 mov (48,sp),d0
 cmp d0,d1
 bcc 21f
 mov d1,d0
21:
 mov d0,(52,sp)
22:
 mov (52,sp),d1                   /* (k - 1) pitch + 4 P bytes from row y */
 add -1,d1
 mov (16,sp),d0
 mul d0,d1
 mov (8,sp),d0
 asl2 d0
 add d0,d1
 mov (32,sp),d0
 mov (16,sp),d3
 mul d3,d0
 mov (20,sp),d3
 add d3,d0
 call hl_open,[d2,d3,a2,a3],28
 mov d0,(56,sp)
 cmp 0,a0
 bne 23f
 mov (56,sp),d0                   /* across the window's edge */
 call UNLOCK,[d2],8
 mov (52,sp),d0
 cmp 1,d0
 beq 30f                          /* one row: a pair at a time */
 mov 1,d0
 mov d0,(52,sp)
 bra 22b
23:
 mov a0,d0
 clr d1
 cmp 0xb8000000,d0
 bcs 24f
 add -0x40000000,d0               /* the window's cached view */
 mov 1,d1
24:
 mov d1,(60,sp)
 mov d0,(64,sp)
25:                               /* each row: a pairs from the left, then pairs b .. P - 1 */
 mov (64,sp),a0
 mov (40,sp),d0
 cmp 0,d0
 beq 27f
26:
 mov d2,(a0)
 add 4,a0
 add -1,d0
 bne 26b
27:
 mov (8,sp),d0
 mov (44,sp),d1
 sub d1,d0
 beq 29f
 mov (64,sp),a0
 asl2 d1
 add d1,a0
28:
 mov d2,(a0)
 add 4,a0
 add -1,d0
 bne 28b
29:
 mov (64,sp),d0
 mov (16,sp),d1
 add d1,d0
 mov d0,(64,sp)
 mov (32,sp),d0
 inc d0
 mov d0,(32,sp)
 mov (52,sp),d0
 add -1,d0
 mov d0,(52,sp)
 bne 25b
 mov (60,sp),d0
 cmp 0,d0
 beq 291f
 call FLUSH,[d2,d3],16
291:
 mov (56,sp),d0
 call UNLOCK,[d2],8
 bra 20b

30:                               /* ---- a row across the window's edge: each pair on its own (a3 = pair x) */
 clr d0
 mov d0,a3
31:
 mov (40,sp),d0                   /* x < a, or b <= x < P */
 cmp d0,a3
 bcs 32f
 mov (44,sp),d0
 cmp d0,a3
 bcs 34f                          /* the gap: jump to b */
 mov (8,sp),d0
 cmp d0,a3
 bcc 39f                          /* the row is done */
32:
 mov (32,sp),d0                   /* bus + y pitch + 4 x, 4 bytes */
 mov (16,sp),d1
 mul d1,d0
 mov (20,sp),d1
 add d1,d0
 mov a3,d1
 asl2 d1
 add d1,d0
 mov 4,d1
 call hl_open,[d2,d3,a2,a3],28
 mov d0,(56,sp)
 cmp 0,a0
 beq 33f                          /* not even this pair: left as it is */
 mov a0,d0
 clr d1
 cmp 0xb8000000,d0
 bcs 35f
 add -0x40000000,d0
 mov 1,d1
35:
 mov d0,a0
 mov d2,(a0)
 cmp 0,d1
 beq 33f
 call FLUSH,[d2,d3],16
33:
 mov (56,sp),d0
 call UNLOCK,[d2],8
 inc a3
 bra 31b
34:
 mov (44,sp),a3
 bra 31b
39:
 mov (32,sp),d0
 inc d0
 mov d0,(32,sp)
 bra 20b

40:                               /* ---- the next band */
 mov (68,sp),d0
 inc d0
 mov d0,(68,sp)
 cmp 3,d0
 bcc 99f
 cmp 2,d0
 bne 10b
 mov (12,sp),d1                   /* band 2 starts at H - B */
 mov (24,sp),d0
 sub d0,d1
 mov d1,(32,sp)
 bra 10b
99:
 ret [d2,d3,a2,a3],88
