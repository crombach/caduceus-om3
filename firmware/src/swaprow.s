/* Color Channels: a row on COLOR 1-4, "Channel Swap" in the code and the formats.
 * Off, B&W, then R-G / G-B / R-B / GBR / BRG, which swap the color channels for infrared-film looks. Per COLOR and so
 * per film. The colour mix hook (colourmix.inc mx_go, photos only, as the mix) takes the camera's colours with two
 * channels swapped (or the three turned round) before our mix: ours = Mix x P, P[i][p[i]] = 1, so output channel i is
 * the input channel p[i].
 *   1 R-G p = 1,0,2   2 G-B p = 0,2,1   3 R-B p = 2,1,0   4 GBR p = 1,2,0   5 BRG p = 2,0,1
 * 6 black and white: every row of ours = w x Mix (sw_bw, sum 256), so the camera's output has R = G = B. The mix, made
 * first, works as a colour filter of the user's own on the greys. w is the brightness of the camera's Color Filter
 * matrix for the filter and level of the row below (filterrow.s). Halation on such a film is grey (rz_effx -> hl_sel).
 * Storage: the curves record's flags byte (cv_ram live[k] +24) bits 3..5 = the choice 0..6 (bit 7 = the flags are
 * set), so it goes wherever COLOR k's curves and mix go (EDITS records, the per-mode sets, the record in M). The
 * filter byte is the slot's +1: bits 0..3 the filter 0..8, bits 4..5 the level XOR 2.
 * One value in CURVES.BIN, the photo code and the XMP: 0..5 the swap, or 6 + the filter byte.
 * The row shows them in another order (sw_val). Written through ck_fl so the other flags stay as they were.
 * Ids: SW_IT 5374, bars SWB + k (class 18), strings ST_SWT .. ST_SWS + 6. Debug log: [NOW]'s "channel-swap: colors=". */
 .section .ext16,"ax"
 .balign 4
sw_tab:                           /* picture mode -> the row's bar id (as nr_tab) */
 .long 54, SWB, 55, SWB + 1, 56, SWB + 2, 64, SWB + 3
sw_title:
 .short 4, ST_SWT
 .long LABEL_TAIL
sw_l0:                            /* the title with its value; the row's order: Off, B&W, then the swaps (sw_val) */
 OPT 0, 4, ST_SW0
 OPT 1, 4, ST_SW0 + 6
 OPT 2, 4, ST_SW0 + 1
 OPT 3, 4, ST_SW0 + 2
 OPT 4, 4, ST_SW0 + 3
 OPT 5, 4, ST_SW0 + 4
 OPT 6, 4, ST_SW0 + 5
sw_l1:                            /* the left column: an icon over the word (menu-order; mkicons swap_cell, type 3: the
                                   * pictures that were Halation Radius's, its row out of the list;
                                   * black and white: mkicons bw_cell, IC_V1) */
 OPT 0, 3, IC_RZ0
 OPT 1, 3, IC_V1
 OPT 2, 3, IC_RZ0 + 1
 OPT 3, 3, IC_RZ0 + 2
 OPT 4, 3, IC_RZ0 + 3
 OPT 5, 3, IC_RZS
 OPT 6, 3, IC_RZS + 1
sw_l2:                            /* the strip: the same words */
 OPT 0, 4, ST_SWS
 OPT 1, 4, ST_SWS + 6
 OPT 2, 4, ST_SWS + 1
 OPT 3, 4, ST_SWS + 2
 OPT 4, 4, ST_SWS + 3
 OPT 5, 4, ST_SWS + 4
 OPT 6, 4, ST_SWS + 5
sw_strs:
 .long swt_str, sw0_str, sw1_str, sw2_str, sw3_str, sw4_str, sw5_str, sw6_str
 .long sws0_str, sws1_str, sws2_str, sws3_str, sws4_str, sws5_str, sws6_str
sw_perms:                         /* p for swap 1..5 */
 .byte 1, 0, 2, 0, 2, 1, 2, 1, 0, 1, 2, 0, 2, 0, 1
 .balign 2
swt_str:                          /* "Color Channels" */
 .short 67, 111, 108, 111, 114, 32, 67, 104, 97, 110, 110, 101, 108, 115, 0
sw0_str:                          /* "Color Channels: Off" */
 .short 67, 111, 108, 111, 114, 32, 67, 104, 97, 110, 110, 101, 108, 115, 58, 32, 79, 102, 102, 0
sw1_str:                          /* "Color Channels: R-G" */
 .short 67, 111, 108, 111, 114, 32, 67, 104, 97, 110, 110, 101, 108, 115, 58, 32, 82, 45, 71, 0
sw2_str:                          /* "Color Channels: G-B" */
 .short 67, 111, 108, 111, 114, 32, 67, 104, 97, 110, 110, 101, 108, 115, 58, 32, 71, 45, 66, 0
sw3_str:                          /* "Color Channels: R-B" */
 .short 67, 111, 108, 111, 114, 32, 67, 104, 97, 110, 110, 101, 108, 115, 58, 32, 82, 45, 66, 0
sw4_str:                          /* "Color Channels: GBR" */
 .short 67, 111, 108, 111, 114, 32, 67, 104, 97, 110, 110, 101, 108, 115, 58, 32, 71, 66, 82, 0
sw5_str:                          /* "Color Channels: BRG" */
 .short 67, 111, 108, 111, 114, 32, 67, 104, 97, 110, 110, 101, 108, 115, 58, 32, 66, 82, 71, 0
sw6_str:                          /* "Color Channels: B&W" */
 .short 67, 111, 108, 111, 114, 32, 67, 104, 97, 110, 110, 101, 108, 115, 58, 32, 66, 38, 87, 0
sws0_str:                         /* "Off" */
 .short 79, 102, 102, 0
sws1_str:                         /* "R-G" */
 .short 82, 45, 71, 0
sws2_str:                         /* "G-B" */
 .short 71, 45, 66, 0
sws3_str:                         /* "R-B" */
 .short 82, 45, 66, 0
sws4_str:                         /* "GBR" */
 .short 71, 66, 82, 0
sws5_str:                         /* "BRG" */
 .short 66, 82, 71, 0
sws6_str:                         /* "B&W" */
 .short 66, 38, 87, 0
 .balign 2

/* sw_str <- jmp from st_get (its frame: ret [d2],8), d0 = ST_SWT .. ST_SWS + 6 -> a0 the UTF-16 string. */
sw_str:
 mov d0,d2
 add -ST_SWT,d2
 asl2 d2
 mov sw_strs,a0
 add d2,a0
 mov (a0),a0
 ret [d2],8

/* sw_lc <- jmp from gr_lc (same frame), d0 = SW_IT: sw_tab, 4 entries. */
sw_lc:
 mov sw_tab,a3
 mov 4,d2
 jmp lc_back

/* Row-switch cases (build.py sw_add, as Noise Filter's): the choice row's id is ours, SWB + k. */
 .macro CFC name, back           /* the dial and arrow steps: the Picture Mode row's own case, which steps the value and
                                    makes the row list again, so Color Filter comes and goes (filterrow.s cf_bw) */
\name:
 mov 1,d0
 movbu d0,(cf_keep)
 jmp \back
 .endm
 CFC sw_a, pm_casea
 CFC sw_b, pm_caseb
 CFC sw_c, pm_casec
 CFC sw_d, pm_cased
 CHC sw_f, SWB, chf_back
lc_sw:                            /* row switch 0x6155124c (the left column's cell): as lc_nr */
 mov SW_IT,d2
 jmp lc_go

/* sw_fa: `call sw_fa,[d2,d3,a2],16`, a1 = COLOR k's slot (P + 32 + 64k) -> a0 = &flags (cv_ram live[k] +24), or 0.
 * Uses d0, d1, a0. */
sw_fa:
 call gs_ga,[d2,d3,a2],16
 cmp 0,a0
 beq 9f
 add -1,a0
9:
 ret [d2,d3,a2],16

/* sw_eff: `call sw_eff,[d2,d3,a2],16`, a0 = COLOR k's slot -> d0 its swap 0..5, or 6 black and white (0 also with no
 * settings block). Uses d0, d1, a0, a1 (keeps a3). */
sw_eff:
 mov a0,a1
 call sw_fa,[d2,d3,a2],16
 clr d0
 cmp 0,a0
 beq 9f
 movbu (a0),d1
 call sw_of,[],0
9:
 ret [d2,d3,a2],16

/* sw_val: `call sw_val,[d2,d3,a2],16`, a0 = COLOR k's slot -> d0 the row's place 0..6: Off, B&W, then the swaps 1..5.
 * Uses d0, d1, a0, a1 (keeps a3). */
sw_val:
 call sw_eff,[d2,d3,a2],16
 cmp 0,d0
 beq 9f
 inc d0
 cmp 7,d0
 bcs 9f
 mov 1,d0
9:
 ret [d2,d3,a2],16

/* sw_flt: `call sw_flt,[],0`, d1 = a slot's byte +1 -> d1 the filter byte (bits 0..3 the filter 0..8, bits 4..5 the
 * level XOR 2), 0 when out of range. */
sw_flt:
 cmp 0x40,d1
 bcc 1f
 btst 8,d1
 beq 9f
 btst 7,d1
 beq 9f
1:
 clr d1
9:
 ret [],0

/* rz_effx (the code block's RZ_EFF, xblock's Halation set-up): `call rz_effx,[d2,d3,a2],16`, a0 = COLOR k's slot ->
 * d0 = its Halation Radius 0..3 (rz_eff) | 4 when the COLOR is black and white, so hl_sel gets bit 10 of the strength
 * word: a grey glow. Uses d0, d1, a0, a1 (d2, d3, a2 come back). */
rz_effx:
 mov a0,a2
 call rz_eff,[d2,d3,a2],16
 mov d0,d3
 mov a2,a0
 call sw_eff,[d2,d3,a2],16
 cmp 6,d0
 bcs 1f
 or 4,d3
1:
 mov d3,d0
 ret [d2,d3,a2],16

/* sw_of: `call sw_of,[],0`, d1 = a flags byte -> d0 its swap 0..5, or 6 black and white (0 when the flags are not set
 * or out of range). Uses d0. */
sw_of:
 clr d0
 btst 0x80,d1
 beq 9f
 mov d1,d0
 lsr 3,d0
 and 7,d0
 cmp 7,d0
 bcs 9f
 clr d0
9:
 ret [],0

/* sw_row: `call sw_row,[d2,d3,a2,a3],40` from sl_set0 (class 18), d1 the new value, d2 = P + 64k -> d1 0 stored, 1 out
 * of range. Keeps d0, a0, a1 (s_dirty reads them) and a2. Locals (4) d0, (8) a0, (12) a1. */
sw_row:
 mov d0,(4,sp)
 mov a0,(8,sp)
 mov a1,(12,sp)
 cmp 7,d1
 bcc 8f
 mov d1,d3                        /* the row's place (sw_val) -> 0..5 the swap, 6 black and white */
 cmp 0,d3
 beq 1f
 add -1,d3
 bne 1f
 mov 6,d3
1:
 mov d2,a1
 add 32,a1
 call sw_fa,[d2,d3,a2],16
 cmp 0,a0
 beq 7f
 mov a0,a2
 add -24,a2                       /* the slot (ck_fl: its flags, set) */
 call ck_fl,[d2],8
 and 0xc7,d0
 movbu (ck_have),d1               /* Channel Swap: with CURVES.BIN the mix (and so the swap) is the user's own from
                                     now on, as ck_own; the Mix row's reset makes both follow the film again */
 cmp 0,d1
 beq 6f
 and 0xfd,d0
6:
 asl 3,d3
 or d3,d0
 movbu d0,(24,a2)
7:
 clr d1
 bra 9f
8:
 mov 1,d1
9:
 mov (4,sp),d0
 mov (8,sp),a0
 mov (12,sp),a1
 ret [d2,d3,a2,a3],40

/* sw_def: `call sw_def,[d2,d3,a2],16` (fl_isdef: the row's '*' and Reset guide), d0 = SWB + k, a2 = P -> d0 1 when
 * the row is its film's own swap (Channel Swap: CURVES.BIN's, Off without one), else 0. */
sw_def:
 exthu d0
 add -SWB,d0
 mov d0,d3
 asl 6,d0
 add 32,d0
 mov a2,a0
 add d0,a0
 call sw_eff,[d2,d3,a2],16
 mov d0,d2
 mov d3,d0
 call ck_bik,[],4
 movbu (25,a0),d0                 /* the film's swap 0..5 / 6 (the filter has its own row and '*', cf_def) */
 cmp d0,d2
 beq 1f
 clr d0
 ret [d2,d3,a2],16
1:
 mov 1,d0
 ret [d2,d3,a2],16

/* sw_bw: `call sw_bw,[d2,d3,a2,a3],36` (mx_go, ours built), a0 = ours (3 x 3 s16, row-major), d0 = the filter byte
 * (sw_flt) -> each row of ours = w x ours: every output channel the same grey. w = L x F: L the brightness weights
 * SWL_R / SWL_G / SWL_B (Rec. 709, sum 256), F the camera's own matrix for the filter at its level (FLT_MTX; none:
 * w = L), so w sums to 256 too. Locals (4..9) the row, (12..17) w. Uses d0, d1, a0, a1, MDR. */
 .set SWL_R, 54
 .set SWL_G, 183
 .set SWL_B, 19
sw_bw:
 mov a0,a2
 mov SWL_R,d1
 movhu d1,(12,sp)
 mov SWL_G,d1
 movhu d1,(14,sp)
 mov SWL_B,d1
 movhu d1,(16,sp)
 mov d0,d1
 and 15,d1
 beq 3f                           /* None */
 xor CF_LV0 << 4,d0
 or 0x80,d0                       /* the camera's id: 0x80 | level << 4 | filter; no matrix at level 0 */
 call FLT_MTX,[],0
 cmp 0,a0
 beq 3f
 mov a0,a3
 call sw_wt,[],4                  /* w of red, of blue; green the rest of 256 */
 movhu d0,(12,sp)
 mov d0,d3
 mov a3,a0
 add 4,a0
 call sw_wt,[],4
 movhu d0,(16,sp)
 add d0,d3
 mov 256,d0
 sub d3,d0
 movhu d0,(14,sp)
3:
 clr d2                           /* j */
1:
 mov a2,a0
 add d2,a0
 add d2,a0                        /* ours[0][j] */
 movhu (a0),d0
 exth d0
 movhu (12,sp),d1
 exth d1
 mul d1,d0
 mov d0,d3
 movhu (6,a0),d0
 exth d0
 movhu (14,sp),d1
 exth d1
 mul d1,d0
 add d0,d3
 movhu (12,a0),d0
 exth d0
 movhu (16,sp),d1
 exth d1
 mul d1,d0
 add d0,d3
 add 128,d3
 asr 8,d3
 mov sp,a0
 add d2,a0
 add d2,a0
 movhu d3,(4,a0)
 inc d2
 cmp 3,d2
 bcs 1b
 mov a2,a0
 mov 3,d1
2:
 movhu (4,sp),d0
 movhu d0,(a0)
 movhu (6,sp),d0
 movhu d0,(2,a0)
 movhu (8,sp),d0
 movhu d0,(4,a0)
 add 6,a0
 add -1,d1
 bne 2b
 ret [d2,d3,a2,a3],36

/* sw_wt: `call sw_wt,[],4`, a0 = a column of a 3 x 3 s16 matrix -> d0 = (L x the column + 128) >> 8. Uses d1, a1, MDR
 * (keeps d2, d3, a2, a3). */
sw_wt:
 movhu (a0),d0
 exth d0
 mov SWL_R,d1
 mul d1,d0
 mov d0,a1
 movhu (6,a0),d0
 exth d0
 mov SWL_G,d1
 mul d1,d0
 add d0,a1
 movhu (12,a0),d0
 exth d0
 mov SWL_B,d1
 mul d1,d0
 add d0,a1
 mov a1,d0
 add 128,d0
 asr 8,d0
 ret [],4

/* sw_perm: `call sw_perm,[d2,d3,a2,a3],56` (mx_go, ours built), a0 = ours (3 x 3 s16, row-major), d0 = swap 1..5 ->
 * ours = ours x P: column j moves to column p[j]. Locals (4..21) a copy. Uses d0, d1, a0, a1, MDR. */
sw_perm:
 mov a0,a2
 mov sw_perms - 3,a3
 mov d0,d1
 add d0,d0
 add d1,d0
 add d0,a3                        /* p */
 mov sp,a1
 add 4,a1
 mov 9,d1
1:
 movhu (a0),d0
 movhu d0,(a1)
 add 2,a0
 add 2,a1
 add -1,d1
 bne 1b
 clr d2                           /* j */
2:
 mov a3,a0
 add d2,a0
 movbu (a0),d3
 add d3,d3                        /* 2 p[j] */
 mov d2,d0
 add d0,d0
 add 4,d0
 mov sp,a0
 add d0,a0                        /* copy[0][j] */
 mov a2,a1
 add d3,a1                        /* ours[0][p[j]] */
 mov 3,d1
3:
 movhu (a0),d0
 movhu d0,(a1)
 add 6,a0
 add 6,a1
 add -1,d1
 bne 3b
 inc d2
 cmp 3,d2
 bcs 2b
 ret [d2,d3,a2,a3],56

/* lg_swn: `call lg_swn,[d2,d3,a2,a3],24`: NOW's Color Channels of COLOR 1-4 (sw_eff), black
 * and white with a filter as "B&W Yellow +2". */
lg_swn:
 LGS lg_sw0
 PVAL 9f
 clr d3
1:
 cmp 0,d3
 beq 2f
 LGS lg_cm
2:
 mov d3,d0
 asl 6,d0
 add 32,d0
 mov a2,a0
 add d0,a0
 call sw_eff,[d2,d3,a2],16
 mov d0,d2
 mov a0,a3                        /* its flags byte (sw_fa) */
 mov lg_sww,a0
 call lg_nth,[],0
 call lg_s,[],0
 cmp 6,d2
 bne 3f
 movbu (-23,a3),d1
 call sw_flt,[],0
 mov d1,d2
 and 15,d1
 beq 3f
 mov d1,d0
 mov lg_swf,a0
 call lg_nth,[],0
 call lg_s,[],0
 mov d2,d0
 lsr 4,d0
 xor CF_LV0,d0
 mov lg_swl,a0
 call lg_nth,[],0
 call lg_s,[],0
3:
 inc d3
 cmp 4,d3
 bcs 1b
9:
 LGS lg_qt
 ret [d2,d3,a2,a3],24
lg_sw0:
 .asciz "\r\nchannel-swap: colors=\""
lg_sww:
 .ascii "Off\000R-G\000G-B\000R-B\000GBR\000BRG\000B&W\000"
lg_swf:
 .ascii "\000 Yellow\000 Orange\000 Red\000 Green\000 Yellow-Green\000 Magenta\000 Blue\000 Cyan\000"
lg_swl:
 .ascii " Off\000 +1\000 +2\000 +3\000"
 .balign 4

/* hl_c0: black and white films' halation color table: all zero in place of hl_cb / hl_cr (hr_run), so the
 * glow adds no Cb / Cr, only its brightness. */
 .balign 4
hl_c0:
 .space 512

/* tg_g4bw: black and white films' grain tile parameters (grain.s tg_fill with tg_own + 8, from xb_tex): */
 .balign 4
tg_g4bw:
 /* tg_g4p's three rows with Cb / Cr K 0, add (128 << 16) + 32768,
  * so every Cb / Cr byte is 128 and the grain adds no colour; Y as above (the random rings are drawn the same) */
 .long 14189, 1369399, 0, 8421376, 1, 2, 0, 0, 0, 0
 .long 0, 8421376, 1
 .long 1290, -933379, 0, 8421376, 3, 2, 4, 2, tg_wh2, tg_wj2
 .long 0, 8421376, 1
 .long 709, -2606944, 0, 8421376, 4, 4, 6, 3, tg_wh3, tg_wj3
 .long 0, 8421376, 6
