/* Border in live view: the frame line and the solid band over the picture, and the Border row's slider.
 * Entry points: bl_gv, bl_tail and bl_band (the grid builders), bz_osd1 and bz_osd2 (the overlay's level), bz_dot and
 * bz_ic (the slider). Their hooks are in editor.s. */

/* ---- Border preview in live view (feature/border-live-view, owner 2026-11-17: "borders don't show up in live view"
 * -> "Add a live view preview"). With a Border 1..5 on the look on screen (a COLOR picture mode, its slot +50), the
 * shooting screen's grid shows the border's inner edge as a frame line: where the photo's white border will start
 * (bd_run's width, 1.5 / 3 / 4.5 / 6 / 7.5 % of the picture's short side). Drawn by the camera's own grid layer on
 * every screen it has (the four grid builders; the rear screen one at 0x612380bf), at the picture's place for the
 * aspect (the table's thirds record), so nothing is drawn by us and nothing in live view or capture changes.
 * Displayed Grid: thirds and golden keep their lines with the frame; Off, 6x4, scale, diagonal and the 16:9 frame show
 * the frame alone while a Border is set. Photo modes only (mx_photo), after the first shutter event (STATE and
 * el_hold: the start-up rule); video, S&Q and the movie grid (446) stay stock. research/NOTES.md "Border preview".
 *
 * bl_gv <- `call bl_gv,[d2,d3,a2,a3],28` at the four builders' grid read (stock: the GUI's setting read gui_get,
 * d0 = 155 or 2047 (stills grid) / 446 (movie grid), a0 -> the value; d0 = 0 when read). After the stock read, with a
 * Border L the value v (0..15) becomes BL_V | L << 4 | v: a line grid (kind 1) that no table holds, so the line lookup
 * misses and bl_tail draws it. Frame: (0) call slot, (4) id, then the picture mode, (8) -> the value. */
 .set BL_V, 0x100
 .set BL_C, 0x200                 /* crop modes (crop.s cr_gm): the lines fit the crop's strip */
 .set BLB, 0x400                  /* #127: the Border is -1..-5, so the band is black (the sign of slot +50's value) */
 .set BANDTAB, 0x62b8f704         /* the GUI layer's two buffer records, 8 B per layer (probed: layer 1's 0x62b77c74 / 84) */
/* RECT (0x610f74e6, GPI_DRAW_OSD_RECTANGLE's port that stock 0x610f659b calls) is set in the linker
   script, not a .set here: `call` immediates are PC-relative, so a stock address only works as a link
   delta when it is a script symbol (as crop.s's `jmp cr_za1_back` is). Its args: d0 x, d1 y, a0 record,
   a1 w, (4,sp) h, (8,sp) the palette index, (12,sp) the GUI layer. */
 .set BANDMAX, 56                 /* no band at 56 px or more: Border 5 is 44 px on 4:3, 50 at viewfinder Styles
                                     * 1 / 2 (48 hid it there, camera 2026-12-09): every Border shows (#127 step 3) */
 .set BLC_W, 6                    /* #127: the band's colours, indices in layer 0's palette (0x62b784bd): 6 =
                                     * 1fffffff white ... */
 .set BLC_B, 33                   /* ... 33 = 1f000000 opaque black (camera probe 2026-12-08: solid, as 6) */
 .set BLC_G, 32                   /* ... and 32 = 1f666666 dark gray, the black band's outer line (4, 1f828282, was too light
                                    * against the overlay's white text, camera 2026-12-10) */
.section .ext12,"ax"
bl_gv:
 mov d0,(4,sp)
 mov a0,(8,sp)
 mov 0,a3                         /* mx_photo's answer, for cr_gm (crop.s): 0 not asked */
 call gui_get,[d2,d3,a2,a3],28    /* the stock read */
 mov d0,d2                        /* its answer, given back */
 mov (4,sp),d0
 cmp 155,d0
 beq 1f
 cmp 2047,d0
 bne 9f
1:
 call mx_photo,[],0               /* photo modes only (#68): video and S&Q keep their grid */
 mov d0,a3
 cmp 0,d0
 beq 9f
 movbu (el_hold),d0               /* after the early load: not before the first shutter event */
 cmp 0,d0
 bne 9f
 PVAL 9f                          /* a2 = P (STATE is 0 until the films load) */
 /* some COLOR slot with a Border (+50: 1..5 white, -1..-5 black)? Else no picture mode read (PR #82; the black range
  * added at its merge into v0.41, cad) */
 mov a2,a1
 mov 4,d1
4:
 movbu (SLOT_BASE + SLOT_BORDER,a1),d0
 extb d0
 add 5,d0                         /* -5..5 -> 0..10; 5 is Border 0 */
 cmp 11,d0
 bcc 6f
 cmp 5,d0
 bne 5f
6:
 add 64,a1
 add -1,d1
 bne 4b
 bra 9f
5:
 mov SID_PICTURE_MODE,d0          /* the picture mode, through the GUI's own read (ex_live's id) */
 mov sp,a0
 add 4,a0
 call gui_get,[d2,d3,a2,a3],28    /* keeps d2, d3, a2, a3 */
 cmp 0,d0
 bne 9f
 mov (4,sp),d0
 mov fl_cvt,a0                    /* COLOR k's picture mode value */
 clr d1
2:
 movbu (d1,a0),d3
 cmp d3,d0
 beq 3f
 inc d1
 cmp 4,d1
 bcs 2b
 bra 9f                           /* not COLOR 1..4 */
3:
 asl 6,d1
 add 32,d1
 add d1,a2                        /* COLOR k's slot */
 movbu (SLOT_BORDER,a2),d0        /* the Border -5..-1 / 1..5 (as xb_gs; 2026-11-18: either colour, the same frame) */
 extb d0
 clr d2                           /* d2: BLB for -1..-5 (the sign is lost by the abs below; bl_band reads it back) */
 cmp 0,d0
 beq 9f
 bgt 4f
 or BLB,d2
 not d0
 inc d0
4:
 cmp 6,d0
 bcc 9f
 mov (8,sp),a0
 mov (a0),d1                      /* the grid chosen */
 cmp 16,d1
 bcc 9f
 asl 4,d0
 or d1,d0
 or BL_V,d0
 or d2,d0                         /* #127: BLB for a black Border (bl_tail's mask keeps bit 10, crop.s cr_gm too) */
 mov d0,(a0)
9:
 mov (8,sp),a0                    /* crop modes: a crop's grid lines go inside the strip (crop.s cr_gm, BL_C) */
 call cr_gm,[d2,d3,a2,a3],28
 mov (8,sp),a0
 mov (a0),d0
 and BL_V,d0
 bne 8f
 mov d0,(bb_on)                   /* #127: no Border in the value, so the line lookup finds a stock record and bl_tail never
                                    * clears the band (Border 0 with thirds kept the old band, camera 2026-12-10) */
8:
 mov d2,d0
 ret [d2,d3,a2,a3],28

.set EV_L, 13                     /* the inset: left, right, top, bottom */
.set EV_R, 13                     /* (14 before bb_w took in x1: the same right edge) */
.set EV_T, 14
.set EV_B, 12
.set EV_YMAX, 692                 /* Styles 1 / 2: the picture area's rows end at 691 (om-emu, 4:3) */
 .macro BZMAP g0, gw, t0, tw       /* d0 = t0 + (d0 - g0) tw / gw: the picture's rect onto the band's inner one.
                                     * Uses d1 and mdr */
 mov (\g0),d1
 sub d1,d0
 mov (\tw),d1
 mul d1,d0
 mov (\gw),d1
 ext d0
 div d1,d0
 mov (\t0),d1
 add d1,d0
 .endm

/* bl_tail <- jmp from the line lookup's loop end 0x611c7922 (`inc d3; add 68,a1; cmp d1,d3; lcs`; frame-lines' hook
 * site; the lookup 0x611c78c7 runs in its caller's `call ..,[d2,d3,a2,a3],16`, ending with retf). Reached after each
 * record that is not the value: d0 the value, d1 the count, d3 the index, a1 the record, (20,sp) -> the grid's 5 "V"
 * rects, (24,sp) -> its 3 "H" rects ({x0, y0, x1, y1} u16; each draws a line from (x0, y0) to (x1, y1), 2 px wide,
 * om-emu). The loop goes on as stock; at its end a value of ours (BL_V | L << 4 | v) gets: v's lines when v is thirds
 * (1) or golden (6), then the frame B inside the picture (the thirds record's V[0] y0..y1 and H[0] x0..x1),
 * B = max(1, min(w, h) 983 L >> 16) as bd_run, in the first empty slots, and (#127) jmp bl_binit: the band's rects,
 * colour and bb_on, so bl_band can fill the band through the grid helper's RECT call (not here); the lines stay: bl_band
 * triggers on the left one, and bz_nol paints all four clear while the band shows.
 * Returns through the stack (mul uses mdr). */
bl_tail:
 inc d3
 add 68,a1
 cmp d1,d3
 bcc 1f
 jmp gl_loop                      /* 0x611c78cc: the next record */
1:
 mov 0,d2
 mov d2,(bb_on)                   /* #127: the band off until a rebuild below says otherwise */
 mov d0,d2
 and 0xfffff800,d2                /* ours: only bits 8 (BL_V, a Border), 9 (BL_C, a crop: crop.s cr_gm) and 10 (BLB,
                                     * a black Border: #127) above v, L */
 bne 0f
 mov d0,d2
 and 0x700,d2
 bne 2f
 cmp 10,d0                        /* #104 framing lines: Cross / Ticks (gridlines.s) */
 beq 2f
 cmp 11,d0
 beq 2f
0:
 jmp gl_ret                       /* 0x611c7927: retf (a miss writes nothing, as stock) */
2:
 mov d0,(bl_v)
 mov d1,d3                        /* back to the first record (count >= 1 here) */
3:
 add -68,a1
 add -1,d3
 bne 3b
 mov bl_r,a2
 clr d2
 clr d3
4:
 mov d2,(d3,a2)
 add 4,d3
 cmp 64,d3
 bcs 4b
 mov (bl_v),d2
 and 15,d2
 cmp 1,d2
 beq 5f
 cmp 6,d2
 beq 5f
 cmp 5,d2                         /* crop modes: 6x4 too (a crop's value always misses its own record) */
 bne 6f
 mov (bl_v),d0
 and BL_C,d0
 beq 6f
5:
 mov a1,a0                        /* v's record -> bl_r */
 mov d1,d3
51:
 mov (a0),d0
 cmp d2,d0
 beq 52f
 add 68,a0
 add -1,d3
 bne 51b
 bra 6f
52:
 add 4,a0
 clr d3
53:
 mov (d3,a0),d0
 mov d0,(d3,a2)
 add 4,d3
 cmp 64,d3
 bcs 53b
6:
 mov a1,a0                        /* the thirds record: the picture's place */
 mov d1,d3
61:
 mov (a0),d0
 cmp 1,d0
 beq 62f
 add 68,a0
 add -1,d3
 bne 61b
 bra 8f                           /* none: no frame */
62:
 movhu (44,a0),d0                 /* x0 */
 movhu (48,a0),d1                 /* x1 */
 movhu (6,a0),d2                  /* y0 */
 movhu (10,a0),d3                 /* y1 */
 mov bl_q,a3
 movhu d0,(0,a3)
 movhu d1,(2,a3)
 movhu d2,(4,a3)
 movhu d3,(6,a3)
 mov (bl_v),d0                    /* crop modes: the lines and the picture's place -> the crop's strip (crop.s cr_gx) */
 and BL_C,d0
 beq bl_cgb
 jmp cr_gx
bl_cgb:                           /* (back from cr_gx: the strip in bl_q) */
 jmp fg_ln                        /* #104: Cross / Ticks lines first (gridlines.s) */
bl_cg2:
 movhu (0,a3),d0
 movhu (2,a3),d1
 movhu (4,a3),d2
 movhu (6,a3),d3
 sub d0,d1                        /* w */
 sub d2,d3                        /* h */
 cmp d1,d3
 bcc 63f
 mov d3,d1                        /* the short side */
63:
 mov (bl_v),d0
 lsr 4,d0
 and 15,d0
 bne 66f
 jmp 8f                           /* crop modes: no Border (L 0), no frame */
66:
 mov 983,d2
 mul d2,d0
 mul d1,d0
 lsr 16,d0
 cmp 0,d0
 bne 64f
 mov 1,d0                         /* B */
64:
 mov d0,(bb_b)                    /* #127: B for bl_binit */
 jmp bl_binit                     /* #127: the band's rects and colour, while bl_q still holds x0 x1 y0 y1; it
                                    * keeps a1 / a2 / a3 and jmps back with d0 = B (no calls: the frame has no free word) */
bl_bret:
 movhu (0,a3),d1                  /* #127: v's lines (bl_r) from the picture into the band's inner rect, so they
                                     * divide the picture inside the band and end at it. The grid's rect: */
 mov d1,(bl_gx)
 movhu (2,a3),d2
 sub d1,d2
 mov d2,(bl_gw)
 movhu (4,a3),d1
 mov d1,(bl_gy)
 movhu (6,a3),d2
 sub d1,d2
 mov d2,(bl_gh)
 movhu (0,a3),d1                  /* the inner rect: x0 + B .. x1 + 1 - B, y0 + B .. y1 + 1 - B (as bl_binit) */
 add d0,d1
 mov d1,(bl_tx)
 movhu (2,a3),d2
 inc d2
 sub d0,d2
 sub d1,d2
 mov d2,(bl_tw)
 movhu (4,a3),d1
 add d0,d1
 mov d1,(bl_ty)
 movhu (6,a3),d2
 inc d2
 sub d0,d2
 sub d1,d2
 mov d2,(bl_th)
 add -8,sp                        /* viewfinder Styles 1 / 2: the band widened as bz_evi does, by the display now (a */
 mov d0,(4,sp)                    /* flag the last band left was the other display's after the eye moved: the lines'
                                    * first draw there was offset from their later pieces, camera 2026-12-10) */
 calls bz_evq
 mov d0,d1
 mov (4,sp),d0
 add 8,sp
 cmp 2,d1
 bne 27f
 mov (bl_tw),d1                   /* viewfinder Style 3: the band stops at x1 (bz_evi), so the lines do too */
 add -1,d1
 mov d1,(bl_tw)
 bra 2f
27:
 cmp 0,d1
 beq 2f
 mov (bl_tx),d1
 add -EV_L,d1
 mov d1,(bl_tx)
 mov (bl_tw),d1
 add EV_L + EV_R,d1
 mov d1,(bl_tw)
 movhu (4,a3),d1
 add -EV_T,d1
 cmp 0,d1
 bge 3f
 clr d1
3:
 add d0,d1
 mov d1,(bl_ty)
 movhu (6,a3),d2
 add EV_B + 1,d2
 cmp EV_YMAX,d2
 ble 4f
 mov EV_YMAX,d2
4:
 sub d0,d2
 sub d1,d2
 mov d2,(bl_th)
2:
 clr d3                           /* each used slot: both ends mapped */
5:
 mov a2,a0
 add d3,a0
 mov (a0),d1
 mov (4,a0),d2
 or d2,d1
 beq 7f
 movhu (0,a0),d0
 BZMAP bl_gx, bl_gw, bl_tx, bl_tw
 movhu d0,(0,a0)
 movhu (4,a0),d0
 BZMAP bl_gx, bl_gw, bl_tx, bl_tw
 movhu d0,(4,a0)
 movhu (2,a0),d0
 BZMAP bl_gy, bl_gh, bl_ty, bl_th
 movhu d0,(2,a0)
 movhu (6,a0),d0
 BZMAP bl_gy, bl_gh, bl_ty, bl_th
 movhu d0,(6,a0)
 movhu (2,a0),d0                  /* a line across half the rect or more ends at the band (stock's stop short) */
 movhu (6,a0),d1
 cmp d0,d1
 bne 6f
 movhu (4,a0),d1                  /* horizontal */
 movhu (0,a0),d0
 sub d0,d1
 mov (bl_tw),d0
 asr 1,d0
 cmp d0,d1
 blt 7f
 mov (bl_tx),d0
 movhu d0,(0,a0)
 mov (bl_tw),d1
 add d1,d0
 add -1,d0                        /* a line draws its end pixel (om-emu): the last column inside */
 movhu d0,(4,a0)
 bra 7f
6:
 movhu (0,a0),d0
 movhu (4,a0),d1
 cmp d0,d1
 bne 7f
 movhu (6,a0),d1                  /* vertical */
 movhu (2,a0),d0
 sub d0,d1
 mov (bl_th),d0
 asr 1,d0
 cmp d0,d1
 blt 7f
 mov (bl_ty),d0
 movhu d0,(2,a0)
 mov (bl_th),d1
 add d1,d0
 add -1,d0                        /* the last row inside */
 movhu d0,(6,a0)
7:
 add 8,d3
 cmp 64,d3
 bcs 5b
 mov (bb_b),d0                    /* B again */
 movhu (6,a3),d1                  /* yb = y1 - B (kept where the bottom line's y1 goes) */
 sub d0,d1
 movhu d1,(30,a3)
 movhu (0,a3),d1                  /* xl = x0 + B, xr = x1 - B, yt = y0 + B */
 add d0,d1
 movhu (2,a3),d2
 sub d0,d2
 movhu (4,a3),d3
 add d0,d3
 movhu (30,a3),d0                 /* d1 xl, d2 xr, d3 yt, d0 yb */
 movhu d1,(0,a3)                  /* bl_q: the 4 lines {left, right, top, bottom} */
 movhu d3,(2,a3)
 movhu d1,(4,a3)
 movhu d0,(6,a3)
 movhu d2,(8,a3)
 movhu d3,(10,a3)
 movhu d2,(12,a3)
 movhu d0,(14,a3)
 movhu d1,(16,a3)
 movhu d3,(18,a3)
 movhu d2,(20,a3)
 movhu d3,(22,a3)
 movhu d1,(24,a3)
 movhu d0,(26,a3)
 movhu d2,(28,a3)
 movhu d0,(30,a3)
 clr d2                           /* line i * 8 */
71:
 clr d3                           /* slot k * 8: the first empty one */
72:
 mov a2,a1
 add d3,a1
 mov (a1),d0
 mov (4,a1),d1
 or d1,d0
 beq 73f
 add 8,d3
 cmp 64,d3
 bcs 72b
 bra 8f                           /* no empty slot left */
73:
 mov a3,a0
 add d2,a0
 mov (a0),d0
 mov d0,(a1)
 mov (4,a0),d0
 mov d0,(4,a1)
 add 8,d2
 cmp 8,d2                         /* #127: the left line only: bl_band's trigger (bz_nol keeps it off the screen) */
 bcs 71b
8:
 mov (20,sp),a1                   /* bl_r -> the grid's 5 + 3 rects (halfwords, as the stock lookup) */
 clr d0
81:
 movhu (d0,a2),d1
 movhu d1,(d0,a1)
 add 2,d0
 cmp 40,d0
 bcs 81b
 mov (24,sp),a1
 add 40,a2
 clr d0
82:
 movhu (d0,a2),d1
 movhu d1,(d0,a1)
 add 2,d0
 cmp 24,d0
 bcs 82b
 ret [d2,d3,a2,a3],16
 .set BLC_CLR, 127                /* #127 step 5: the clear index stock's own layer-0 clear uses */
 .balign 4
bl_r:                             /* the grid's lines: 5 "V" then 3 "H" rects */
 .space 64
bl_q:                             /* the picture's x0 x1 y0 y1, then the frame's 4 lines */
 .space 32
bl_v:                             /* the value */
 .long 0
bl_gx:                            /* the grid's rect and the band's inner rect, for bl_bret's lines: x, w, y, h */
 .long 0
bl_gw:
 .long 0
bl_gy:
 .long 0
bl_gh:
 .long 0
bl_tx:
 .long 0
bl_tw:
 .long 0
bl_ty:
 .long 0
bl_th:
 .long 0

.section .ext12,"ax"              /* #127: the live-view band (.ext13 and .ext15 are full) */
/* bl_binit <- jmp from bl_tail at its B (bl_q still holds the picture's x0 x1 y0 y1, B in bb_b). The #127 band:
 * Border +1..+5 previews a white band, -1..-5 a black one. Here we only keep the four rects (left, right, top,
 * bottom; corners counted once) and the colour; bl_band draws them. bl_tail has no free frame word and its retf
 * needs MDR, so this is jmp in and jmp back (bl_bret) with d0 = B, a1 / a2 / a3 untouched. */
bl_binit:
 mov (bb_b),d0                    /* B (bl_tail kept it: the queue math clobbers d0 before the jmp here) */
 cmp BANDMAX,d0
 bge 1f
 mov 1,d1
 mov d1,(bb_on)                   /* #127: the band is on for this frame (bl_band draws it on the next RECT pass) */
 movbu (CR_A1),d1
 mov d1,(bp_asp)                  /* #127 step 5: the aspect this rect belongs to (bz_page) */
 mov d0,(bb_b)                    /* the band's thickness (the side bands' width) */
 mov bl_q,a0
 movhu (0,a0),d1                  /* x0 */
 mov d1,(bb_x0)
 movhu (4,a0),d1                  /* y0 */
 mov d1,(bb_y0)
 movhu (2,a0),d1
 inc d1                           /* x1 is a picture column too: the camera's edge line sits on it, as on x0, y0 and y1,
                                    * and the live picture shows there (rear 4:3 x 850, om-emu 2026-12-10) */
 sub d0,d1                        /* x1 + 1 - B: the right band's x (B stays in d0 all through) */
 mov d1,(bb_x1m)
 movhu (6,a0),d1
 inc d1                           /* y1 is the picture's last row: the band covers it (a 1 px gap under it) */
 sub d0,d1                        /* y1 + 1 - B: the bottom band's y */
 mov d1,(bb_y1m)
 movhu (0,a0),d1
 movhu (2,a0),d2
 sub d1,d2
 inc d2
 mov d2,(bb_w)                    /* w = x1 + 1 - x0: the top and bottom bands' width */
 movhu (4,a0),d1
 movhu (6,a0),d2
 sub d1,d2
 inc d2
 mov d2,(bb_h)                    /* h = y1 + 1 - y0: the side bands' height */
 mov (bl_v),d1
 and BLB,d1
 mov BLC_W,d2
 mov BLC_B,d3
 cmp 0,d1
 beq 0f
 mov d3,d2                        /* a black Border (-1..-5): black, else white */
0:
 mov d2,(bb_c)
1:
 mov (bb_b),d0                    /* B again for bl_tail's line math */
 jmp bl_bret                      /* back into bl_tail: it was a jmp, so never rets (that popped the grid builder's
                                    * return word and skipped bl_tail's ret: the run34 fault) */

/* bl_band <- `call .hook_band,[d2,d3,a2,a3],16` at 0x610f66d3: the grid helper's RECT branch, just before its own
 * `call 0x610f74e6,[d2,d3,a2,a3],92`. The 7 stock bytes it replaced are replayed at 9:, so that call runs as
 * stock. The site's sp is S; ours is S - 16, so the stock-written port args h / palette index / GUI layer at
 * S + 4 / 8 / 12 are our (20)/(24)/(28,sp), read only. The band draws once per frame cycle: on the shipped line's
 * own full-height left entry (index 125, h >= bb_h / 2, x left of the centre), so dirty-refresh pieces of the
 * line and the thirds grid pass through. It goes into GUI layer 0 (record load32[BANDTAB + d2], d2 = 4 * the
 * front/back byte as stock set it at 0x610f66c3): live view draws nothing else there, so the band sits above
 * the image and bars and below every GUI draw (research/border/README.md). a0 / a1 are the stock call's record and w:
 * kept and put back. */
.set BANDEXTRA, 16
.set CLR_MINW, 800                /* a layer-0 clear this wide or wider is a whole-screen one (the GUI is 800 wide) */
.set PNL_NOW, 0x6037e8cc          /* u16: the panel on screen, set by the panel switch 0x61296e8e before its draws */
.set PNL_LV, 10                   /* the live-view panel, every display style */
.set PNL_REC, 11                  /* the same while a movie records */
.set PNL_SCP, 467                 /* the super control panel */
.set GS_REC, 2                    /* the GUI state's parents (its first byte) whose screens show the live picture, */
.set GS_MENU_LV, 4
.set GS_LV_SCP, 3                 /* but for this child of GS_MENU_LV: the super control panel */
bl_band:
 mov a0,(bb_a0)
 mov a1,(bb_a1)
 add -4,sp                        /* our (0,sp) is the saved a3: calls writes its return word at (0,sp) */
 calls bz_scr
 add 4,sp
 mov (bb_a0),a0
 cmp 0,d0
 bne 30f
 add -4,sp                        /* #207: no live picture on this screen: a band still there goes, the rect as stock */
 call bz_off,[d2,d3,a2,a3],16
 add 4,sp
 mov (bb_a0),a0
 mov (bb_a1),a1
 jmp bl_brep
30:
 mov (24,sp),d0
 cmp BLC_CLR,d0
 bne 20f
 mov (28,sp),d0
 cmp 0,d0
 bne 20f                          /* stock's layer-0 clear */
 cmp CLR_MINW,a1
 bcs 20f                          /* of the whole width: 1024, or 900 (om-emu, 0,0 900 x 600) */
 mov a0,(bb_a0)
 mov a1,(bb_a1)
 mov (GUI_STATE_PTR),a0
 cmp 0,a0
 beq 21f
 movbu (a0),d0
 cmp 4,d0
 bne 22f
 movbu (1,a0),d0
 cmp 0x18,d0
 bne 21f                          /* on the Picture Mode screen (GUI state 0x0418, as fl_pm) */
 mov (68,sp),d0                   /* the helper's return word: S + 52, S = our sp + 16 */
 mov d0,(bt_ret)
 mov bz_tr,d0
 mov d0,(68,sp)                   /* bz_tr draws the band again once the clear has run */
 mov a2,d0
 exth d0
 mov d0,(bs_x)                    /* the clear's rect, for bz_spl */
 movhu (32,sp),d0
 mov d0,(bs_y)
 mov a1,(bs_w)
 mov (20,sp),d0
 mov d0,(bs_h)
 add -4,sp
 calls bz_spl
 add 4,sp
 cmp 0,d0
 beq 21f
 mov (bb_a0),a0                   /* the clear's own call clears inside the band: its rect from bz_spl */
 mov (bs_w),a1
 mov (bs_h),d0
 mov d0,(20,sp)                   /* the call's h (S + 4): stock reads it no more after the call */
 mov (bs_y),d1
 mov (bs_x),d0
 ret [d2,d3,a2,a3],BANDEXTRA
22:
 cmp 1,d0                         /* live view (GUI state 0x0108, om-emu): with a band on, it goes back on after the */
 bne 21f                          /* clear (bz_lvt). At viewfinder Styles 1 / 2 the info bar shares layer 0, and the band */
 movbu (1,a0),d0                  /* stayed off after a power-on at the viewfinder until the eye moved, with the grid */
 cmp 8,d0                         /* lines set for it (camera 2026-12-10) */
 bne 21f
 mov (bb_on),d0
 cmp 0,d0
 beq 21f
 mov (68,sp),d0                   /* the helper's return word, as for bz_tr */
 mov d0,(bt_ret)
 mov bz_lvt,d0
 mov d0,(68,sp)
21:
 mov (bb_a0),a0
 mov (bb_a1),a1                   /* bz_spl may have used a1 */
 jmp 9f
20:
 mov (bb_on),d0
 cmp 0,d0
 beq 9f
 mov (24,sp),d0
 cmp 125,d0
 bne 9f                           /* only the shipped line's own entries */
 mov (bb_h),d1
 asr 1,d1
 mov (20,sp),d0
 cmp d1,d0
 blt 9f                           /* the full-height side line only, not a dirty-refresh piece or the top line */
 mov (bb_w),d1
 asr 1,d1
 mov (bb_x0),d0
 add d0,d1
 mov a2,d0
 exth d0
 cmp d1,d0
 bge 9f                           /* the left side line only: once per cycle */
 mov a0,(bb_a0)                   /* the stock call's record */
 mov a1,(bb_a1)                   /* the stock call's w */
 clr d0
 mov d0,(bb_l)                    /* GUI layer 0: above the image and bars, below every GUI draw */
 add -4,sp                        /* our (0,sp) is the saved a3: calls writes its return word at (0,sp) */
 calls bz_evi                     /* viewfinder Styles 1 / 2: the rects out to the picture's edges */
 calls bz_old                     /* a band at another rect before: cleared */
 mov BANDTAB,a0
 mov (a0),a0
 mov a0,(bb_rec)
 calls bz_lv4
 mov BANDTAB,a0
 mov (4,a0),a0
 mov a0,(bb_rec)
 calls bz_lv4                     /* both layer-0 buffers: after a power-on this may run once, and the screen
                                     * alternates the two (the band blinked on, off, on) */
 calls bz_evo                     /* the grid's own rects back, for bz_nol */
 add 4,sp
 mov (bb_a0),a0
 mov (bb_a1),a1
9:
 mov (24,sp),d0
 cmp 125,d0
 bne bl_brep
 jmp bz_nol
bl_brep:
 movhu (32,sp),d1
 mov a2,d0
 exth d0
 exth d1
 ret [d2,d3,a2,a3],BANDEXTRA

/* bz_fill <- calls, with d0 x, d1 y, a1 w, d2 h; bb_c palette index, bb_l GUI layer, bb_rec record. The RECT
 * port reads h / index / layer at its caller's (4)/(8)/(12,sp) (mn10300-isa-spec 4.10), so they go into our own
 * 16 bytes below the caller's return word. */
bz_fill:
 add -16,sp
 mov d2,(4,sp)
 mov (bb_c),d2
 mov d2,(8,sp)
 mov (bb_l),d2
 mov d2,(12,sp)
 mov (bb_rec),a0
 call bl_rect,[d2,d3,a2,a3],92
 add 16,sp
 rets

.section .ext12,"ax"
/* bz_nol <- jmp from bl_band on a line rect (index 125), back to bl_brep. While the band shows, the left frame line
 * (bl_tail's only one: bl_band's trigger) and its dirty-refresh pieces, a vertical rect within 2 px of the band's inner
 * left edge, become one band-coloured pixel at the band's inner corner, inside the band on every display: no thin
 * line on the band (camera 2026-12-08), and no
 * clear strip that would cut the grid lines crossing it. The grid's own lines pass (bl_tail placed them in the band).
 * d0..d3 are free here: bl_brep sets d0 / d1 and the ret restores d2 / d3. */
bz_nol:
 mov (bb_on),d0
 cmp 0,d0
 beq 8f
 mov (20,sp),d0
 cmp 2,d0
 ble 8f                           /* a horizontal piece or a line's end dot */
 mov a2,d2
 exth d2                          /* x */
 mov (bb_x0),d0
 mov (bb_b),d1
 add d1,d0
 add 2,d0
 add a1,d2                        /* x + w */
 cmp d0,d2
 bgt 8f
 mov (bb_c),d0                    /* the band's own colour: the clear index left a 1 px hole where the band is */
 mov d0,(24,sp)                   /* widened (viewfinder Styles 1 / 2, om-emu 2026-12-10) */
 mov 1,a1
 mov 1,d0
 mov d0,(20,sp)
 mov (bb_b),d2
 add -1,d2
 mov (bb_x0),d0
 add d2,d0
 mov (bb_y0),d1
 add d2,d1
 ret [d2,d3,a2,a3],BANDEXTRA     /* bl_brep with x in d0 and y in d1 */
8:
 jmp bl_brep

.section .ext1,"ax"
/* bz_osd1 <- jmp from 0x601f368f, in the OSD level setter 0x601f3639 (d2 = the level, d0 = the channel). The
 * viewfinder sets OSD1-3 to level 89 (70 %), which made the band see-through there. In live view OSD1 (GUI layer
 * 0) holds only the band, so OSD1 gets the full level 128 and OSD2 / OSD3 keep the camera's. The setter runs while
 * the camera starts, before section 6 is copied, so this stays in section 1's tail (in .ext12 it boot-looped). */
bz_osd1:
 clr d1                           /* OSD1 */
 mov 128,a0
 call bz_lvl,[d2,d3],8
 jmp bz_lvret

/* bz_osd2 <- jmp from 0x6020dcaa, in the camera's other level write 0x6020dc80 (d3 = the channel; a2 = 128, or the
 * setter's stored level when d1 was 0: at power-on and after playback). At the viewfinder that stored level is 89, so
 * it undid bz_osd1 there (see-through after a power-on at the viewfinder, camera 2026-12-10; om-emu after playback).
 * OSD1 gets 128 as in bz_osd1. Runs while the camera starts: section 1's tail. */
bz_osd2:
 clr d1                           /* OSD1 */
 mov 128,a0
 mov d3,d0
 call bz_lvl,[d2,d3],8
 jmp bz_lvret2

.section .ext12,"ax"
/* bz_evi / bz_evo <- calls from bl_band, around its two bz_lv4 calls. At viewfinder Styles 1 / 2 the GUI's layer 1
 * (the grid, the frame line) is scaled into the picture, but OSD1 (layer 0, the band) is not: drawn with the grid's
 * rect, the band sat 13 px inside the picture on each side (om-emu, camera 2026-12-09). bl_band and bz_page call
 * these around their draws. bz_evi widens the rects by
 * the measured inset (om-emu, Style 1 and 2, five aspects) and keeps them within the picture area (rows 0..691, the
 * info bar below is on layer 0 too); bz_evo puts the grid's rects back. Styles 1 / 2: the display word has the
 * viewfinder's bit and EVF Style is not 3. Not the viewfinder channel's DMAEN: when the eye moves to the viewfinder the
 * band redraws before DMAEN turns on (camera and om-emu 2026-12-09). Not OSD1's RSZ1 (0 at Styles 1 / 2): the band
 * draws as the menu closes, a frame before the new style's registers are written. */
.set DISP_DEVS, 0xa32da62c        /* the displays the GUI draws for: bit 0 rear screen, bit 1 viewfinder (om-emu) */
.set DISP_EVF, 2
.set EVF_STYLE, 453               /* the setting EVF Style: 1, 2, 3 (om-emu) */
/* bz_evq: `calls bz_evq`, d0 = 1 at viewfinder Styles 1 / 2, 2 at Style 3, else 0. Keeps d2 / d3 / a2 / a3. */
bz_evq:
 add -4,sp                        /* our (0,sp) is our return word: sget's call writes its own there */
 mov (DISP_DEVS),d0
 and DISP_EVF,d0
 beq 9f
 mov EVF_STYLE,d0
 call sget,[],4                   /* keeps d2 / d3 / a2 / a3 */
 cmp 3,d0
 beq 8f
 mov 1,d0
 bra 9f
8:
 mov 2,d0
9:
 add 4,sp
 rets

bz_evi:
 add -4,sp                        /* our (0,sp) is our return word: bz_evq's calls writes its own there */
 clr d0
 mov d0,(bz_evs)
 calls bz_evq
 cmp 0,d0
 beq 9f
 mov d0,(bz_evs)                  /* 1 / 2 (bz_evo puts the rects back on either) */
 mov bb_x0,a0
 mov bz_evk,a1
 clr d1
1:
 mov (d1,a0),d0                   /* keep x0, y0, x1 - B, y1 - B, w, h */
 mov d0,(d1,a1)
 add 4,d1
 cmp 24,d1
 bcs 1b
 mov (bz_evs),d0
 cmp 2,d0
 bne 4f
 mov (bb_w),d0                    /* Style 3: the band ends at x1 - 1 as before the rear screen's x1 column: x1 */
 add -1,d0                        /* scales past the screen's right edge and cut the line there to 1 px (om-emu) */
 mov d0,(bb_w)
 mov (bb_x1m),d0
 add -1,d0
 mov d0,(bb_x1m)
 bra 5f
4:
 mov (bb_x0),d0
 add -EV_L,d0
 mov d0,(bb_x0)
 mov (bb_w),d0
 add EV_L + EV_R,d0
 mov d0,(bb_w)
 mov (bb_y0),d0
 mov (bb_h),d1
 add -EV_T,d0
 add EV_T + EV_B,d1
 cmp 0,d0
 bge 2f
 add d0,d1                        /* above the top: cut */
 clr d0
2:
 mov d0,(bb_y0)
 add d1,d0
 cmp EV_YMAX,d0
 ble 3f
 add -EV_YMAX,d0
 sub d0,d1                        /* into the info bar: cut */
3:
 mov d1,(bb_h)
 mov (bb_b),d1
 mov (bb_w),d0
 sub d1,d0
 mov (bb_x0),d1
 add d1,d0
 mov d0,(bb_x1m)                  /* x0 + w - B */
 mov (bb_b),d1
 mov (bb_h),d0
 sub d1,d0
 mov (bb_y0),d1
 add d1,d0
 mov d0,(bb_y1m)                  /* y0 + h - B */
5:
 mov 1,d0
 mov d0,(bz_evs)
9:
 add 4,sp
 rets

bz_evo:
 mov (bz_evs),d0
 cmp 0,d0
 beq 9f
 mov bz_evk,a0
 mov bb_x0,a1
 clr d1
1:
 mov (d1,a0),d0
 mov d0,(d1,a1)
 add 4,d1
 cmp 24,d1
 bcs 1b
9:
 rets

/* bz_old <- calls from bl_band before it draws: the band's rect (bb_x0 .. bb_b, 7 words) against the one it drew
 * last (bz_lst). Another rect: the last band is cleared from both layer-0 records first. When the eye moves between
 * the viewfinder and the rear screen, the band can draw once with the other display's rect, and the next draw left
 * its outer parts (camera 2026-12-09). Keeps a2 / a3 (bl_brep reads a2). */
.set BZ_RW, 28                    /* bb_x0, bb_y0, bb_x1m, bb_y1m, bb_w, bb_h, bb_b */
bz_old:
 add -4,sp
 mov (bz_lst + BZ_RW - 4),d0
 cmp 0,d0
 beq 7f                           /* none drawn yet */
 mov bb_x0,a0
 mov bz_lst,a1
 clr d1
1:
 mov (d1,a0),d0
 mov (d1,a1),d2
 cmp d0,d2
 bne 2f
 add 4,d1
 cmp BZ_RW,d1
 bcs 1b
 bra 7f                           /* the same rect */
2:
 calls bz_olc
7:
 mov bb_x0,a0
 mov bz_lst,a1
 clr d1
8:
 mov (d1,a0),d0
 mov d0,(d1,a1)
 add 4,d1
 cmp BZ_RW,d1
 bcs 8b
 add 4,sp
 rets

/* bz_olc <- calls: the band at bz_lst's rect cleared from both layer-0 records. Keeps a2 / a3. */
bz_olc:
 add -4,sp
 calls bz_swp                     /* the last rect in place */
 mov (bb_c),d0
 mov d0,(bz_lc)
 mov BLC_CLR,d0
 mov d0,(bb_c)
 clr d3
3:
 mov BANDTAB,a0
 mov (d3,a0),a0
 mov a0,(bb_rec)
 calls bz_lv4
 add 4,d3
 cmp 8,d3
 bcs 3b
 mov (bz_lc),d0
 mov d0,(bb_c)
 calls bz_swp                     /* this band's rect back */
 add 4,sp
 rets

.section .ext15,"ax"
/* bz_scr <- calls from bl_band: d0 = 1 when the screen shows the live picture, so the band may be on it, else 0
 * (#207). The panel first: at live view's own GUI state 0x0108 the camera also opens the rear super control panel and
 * Device Connection (panel 447), and the band went over both. Live view's first draws can come before the state
 * changes. Any other panel goes by the state, and the parent of 0x0108 is not enough. Uses a0, d0, d1. */
bz_scr:
 movhu (PNL_NOW),d0
 cmp PNL_LV,d0
 beq 1f
 cmp PNL_REC,d0
 beq 1f
 cmp PNL_SCP,d0
 beq 8f
 mov (GUI_STATE_PTR),a0
 cmp 0,a0
 beq 8f                           /* no GUI yet */
 movbu (a0),d0
 cmp GS_REC,d0
 beq 1f
 cmp GS_MENU_LV,d0
 bne 8f
 movbu (1,a0),d1
 cmp GS_LV_SCP,d1
 bne 1f
8:
 clr d0
 rets
1:
 mov 1,d0
 rets

/* bz_off <- call from bl_band at each rect of a screen without the live picture: live view's band and the page's, if
 * drawn, cleared from both layer-0 records through the RECT port. In its queue the clear follows the band's own
 * draws and comes before the screen's. */
bz_off:
 add -4,sp                        /* our (0,sp) is the saved a3: calls writes its return word at (0,sp) */
 mov (bz_lst + BZ_RW - 4),d0
 cmp 0,d0
 beq 1f
 clr d0
 mov d0,(bb_l)
 calls bz_olc
 clr d0
 mov d0,(bz_lst + BZ_RW - 4)      /* none drawn */
1:
 mov (bp_b),d0
 cmp 0,d0
 beq 2f
 mov 1,d0
 mov d0,(bt_on)                   /* through the RECT port */
 clr d0
 mov d0,a2
 call bz_page,[d2,d3,a2,a3],16
 clr d0
 mov d0,(bt_on)
2:
 add 4,sp
 ret [d2,d3,a2,a3],16

.section .ext12,"ax"
/* bz_swp <- calls: bb_x0 .. bb_b and bz_lst change places. */
bz_swp:
 mov bb_x0,a0
 mov bz_lst,a1
 clr d1
1:
 mov (d1,a0),d0
 mov (d1,a1),d2
 mov d2,(d1,a0)
 mov d0,(d1,a1)
 add 4,d1
 cmp BZ_RW,d1
 bcs 1b
 rets

/* bz_spl <- calls from bl_band at stock's full layer-0 clear on the Picture Mode screen, its rect in bs_x / bs_y /
 * bs_w / bs_h. With the page's band drawn (bp_b), the clear goes round it: the four strips outside the band here,
 * the part inside it by the clear's own call (bs_* -> that rect, d0 = 1). The band then never leaves the screen for
 * a frame: at viewfinder Style 3 a press past -5 or +5 made it flicker (camera 2026-12-09). d0 = 0: the clear as
 * stock. Keeps a2 / a3 (bl_brep reads a2). */
bz_spl:
 add -4,sp
 clr d0
 mov d0,(bs_ok)
 mov (bp_b),d0
 cmp 0,d0
 beq 9f                           /* no band of ours on the page */
 calls bz_evi                     /* viewfinder Styles 1 / 2: the page band's rect */
 mov (bb_x0),d0
 mov (bs_x),d1
 cmp d1,d0
 blt 8f
 mov (bb_y0),d0
 mov (bs_y),d1
 cmp d1,d0
 blt 8f
 mov (bb_w),d0
 mov (bb_x0),d1
 add d1,d0
 mov d0,(bs_x1)                   /* the band's right end */
 mov (bs_w),d1
 mov (bs_x),d2
 add d2,d1
 cmp d1,d0
 bgt 8f
 mov (bb_h),d0
 mov (bb_y0),d1
 add d1,d0
 mov d0,(bs_y1)                   /* the band's bottom end */
 mov (bs_h),d1
 mov (bs_y),d2
 add d2,d1
 cmp d1,d0
 bgt 8f                           /* the band is not inside the clear: the clear as stock */
 mov (bb_c),d0
 mov d0,(bs_sc)
 mov BLC_CLR,d0
 mov d0,(bb_c)
 clr d0
 mov d0,(bb_l)
 mov (bb_a0),a0
 mov a0,(bb_rec)
 mov (bb_y0),d2                   /* top: the clear's width, down to the band */
 mov (bs_y),d1
 sub d1,d2
 ble 1f
 mov (bs_x),d0
 mov (bs_w),a1
 calls bz_fill
1:
 mov (bs_h),d2                    /* bottom: from the band's bottom end down */
 mov (bs_y),d1
 add d1,d2
 mov (bs_y1),d1
 sub d1,d2
 ble 2f
 mov (bs_x),d0
 mov (bs_w),a1
 calls bz_fill
2:
 mov (bb_x0),d0                   /* left of the band */
 mov (bs_x),d1
 sub d1,d0
 ble 3f
 mov d0,a1
 mov (bs_x),d0
 mov (bb_y0),d1
 mov (bb_h),d2
 calls bz_fill
3:
 mov (bs_w),d0                    /* right of the band */
 mov (bs_x),d1
 add d1,d0
 mov (bs_x1),d1
 sub d1,d0
 ble 4f
 mov d0,a1
 mov (bs_x1),d0
 mov (bb_y0),d1
 mov (bb_h),d2
 calls bz_fill
4:
 mov (bp_b),d1                    /* inside the band: the clear's own call */
 mov (bb_x0),d0
 add d1,d0
 mov d0,(bs_x)
 mov (bb_y0),d0
 add d1,d0
 mov d0,(bs_y)
 add d1,d1
 mov (bb_w),d0
 sub d1,d0
 mov d0,(bs_w)
 mov (bb_h),d0
 sub d1,d0
 mov d0,(bs_h)
 mov (bs_sc),d0
 mov d0,(bb_c)
 mov 1,d0
 mov d0,(bs_ok)
8:
 calls bz_evo
9:
 mov (bs_ok),d0
 add 4,sp
 rets

.balign 4
bz_evs:                           /* 1 while bz_evi's rects are in place */
 .space 4
bz_evk:                           /* the grid's rects while bz_evi's draw */
 .space 24
bs_x:                             /* bz_spl: the clear's rect, then the part inside the band */
 .space 4
bs_y:
 .space 4
bs_w:
 .space 4
bs_h:
 .space 4
bs_x1:                            /* the band's right and bottom ends */
 .space 4
bs_y1:
 .space 4
bs_sc:                            /* bb_c, kept */
 .space 4
bs_ok:
 .space 4
bz_lst:                           /* bz_old: the rect bl_band drew last (as bb_x0 .. bb_b), B 0 none */
 .space BZ_RW
bz_lc:                            /* bb_c, kept */
 .space 4

.section .ext12,"ax"
/* bz_lv4 <- calls from bl_band: the band's 4 rects into bb_rec, and a black band's gray outer line. A black band's
 * rects stop 2 px inside its outer edge, so the gray line is never drawn black first: the screen shows the buffer
 * being drawn, and black then gray every cycle made the line flicker (camera 2026-12-10). */
.set RING, 2                      /* the gray line's width */
bz_lv4:
 add -4,sp
 mov (bb_c),d0
 cmp BLC_B,d0
 bne 1f
 mov (bb_b),d0
 cmp RING,d0
 ble 8f                           /* B within the line: the line alone */
 mov RING,d1
 call bz_rin,[],4
1:
 mov (bb_h),d2
 mov (bb_b),a1
 mov (bb_x0),d0
 mov (bb_y0),d1
 calls bz_fill
 mov (bb_h),d2
 mov (bb_b),a1
 mov (bb_x1m),d0
 mov (bb_y0),d1
 calls bz_fill
 mov (bb_b),d2
 mov (bb_w),a1
 mov (bb_x0),d0
 mov (bb_y0),d1
 calls bz_fill
 mov (bb_b),d2
 mov (bb_w),a1
 mov (bb_x0),d0
 mov (bb_y1m),d1
 calls bz_fill
 mov (bb_c),d0
 cmp BLC_B,d0
 bne 9f
 mov -RING,d1
 call bz_rin,[],4                 /* the rect back */
8:
 calls bz_ring                    /* the gray outer line of a black band, against black bars and dark scenes */
 mov BLC_B,d0
 mov d0,(bb_c)                    /* bz_ring leaves gray: the next cycle may draw with no bl_binit between */
9:
 add 4,sp
 rets

/* bz_rin <- call: the band's rect d1 px in from its outer edge (d1 < 0: back out). bb_x1m / bb_y1m stay. */
bz_rin:
 mov (bb_x0),d0
 add d1,d0
 mov d0,(bb_x0)
 mov (bb_y0),d0
 add d1,d0
 mov d0,(bb_y0)
 mov (bb_b),d0
 sub d1,d0
 mov d0,(bb_b)
 add d1,d1
 mov (bb_w),d0
 sub d1,d0
 mov d0,(bb_w)
 mov (bb_h),d0
 sub d1,d0
 mov d0,(bb_h)
 ret [],4

/* bz_ring <- calls from bl_band and bz_both for a black band: a 2 px gray line on its outer edge, the picture
 * rect, through bb_fn with bb_c set to BLC_G. Entered by calls at a caller's (0,sp) below its saved a3: it keeps
 * those 4 bytes, so its fills' return words land below. */
bz_ring:
 add -4,sp
 mov BLC_G,d0
 mov d0,(bb_c)
 mov (bb_x0),d0
 mov (bb_y0),d1
 mov 2,a1
 mov (bb_h),d2
 mov (bb_fn),a0
 calls (a0)                       /* left */
 mov (bb_x0),d0
 mov (bb_w),d1
 add d1,d0
 add -2,d0
 mov (bb_y0),d1
 mov 2,a1
 mov (bb_h),d2
 mov (bb_fn),a0
 calls (a0)                       /* right */
 mov (bb_x0),d0
 mov (bb_y0),d1
 mov (bb_w),a1
 mov 2,d2
 mov (bb_fn),a0
 calls (a0)                       /* top */
 mov (bb_x0),d0
 mov (bb_y0),d1
 mov (bb_h),d2
 add d2,d1
 add -2,d1
 mov (bb_w),a1
 mov 2,d2
 mov (bb_fn),a0
 calls (a0)                       /* bottom */
 add 4,sp
 rets

/* bz_dot <- jmp from 0x611d10fb (the slider dot, sl_dot's site; the stock frame, d0 = the row's item, a2 = its value).
 * The COLOR / FILM pages run no live-view draw site, and their navigation clears layer 0, but this site runs once at
 * page open and once per value step. On the Border row it calls bz_page, then goes on to sl_dot with every register
 * it reads as it was. call writes its return word at the stock frame's (0,sp): that word is put back. */
bz_dot:
 cmp FR_IT,d0
 beq 1f
 mov a1,(bp_a1)
 mov 0,a1
 mov a1,(bz_row)
 mov d0,(bq_d0)                   /* any other row: the band from the profile's own Border, then sl_dot as it was */
 mov d1,(bq_d1)
 mov a0,(bq_a0)
 mov mdr,d0
 mov d0,(bq_mdr)
 mov (0,sp),d0
 mov d0,(bp_s0)
 call bz_prof,[d2,d3,a2,a3],16
 mov (bp_s0),d0
 mov d0,(0,sp)
 mov (bq_mdr),d0
 mov d0,mdr
 mov (bq_d0),d0
 mov (bq_d1),d1
 mov (bq_a0),a0
 mov (bp_a1),a1
 jmp sl_dot
1:
 mov (0,sp),d0
 mov d0,(bp_s0)
 call bz_page,[d2,d3,a2,a3],16
 mov (bp_s0),d0
 mov d0,(0,sp)
/* #127 step 8: the rest of the slider builder for the Border row, as its Shading path writes it (0x611d10c3 ..
 * 0x611d1181 with item 5399): the dot at the centre (d2) + value x 62, the ends as the icon parts +21 / +24 (2 and
 * greyed at that end of the scale), their pressed byte +23 / +26 on key 280 / 281, the page's bar style 2
 * (page + 150 = the block - 4554, 0x611d0fe3); then the builder's tail. bz_ic swaps the ends' pictures for ours. */
 mov 1,d0
 mov d0,(bz_row)
 mov (16,sp),a0
 mov a0,(bz_itp)
 mov (8,sp),a0
 mov a2,d0
 mov 62,d1
 mul d1,d0
 add d2,d0
 movhu d0,(6,a0)
 mov 1,d0
 clr d1
 cmp a2,a3
 bne 2f
 mov 2,d0
 mov 4,d1
2:
 movbu d0,(21,a0)
 movbu d1,(22,a0)
 movhu (20,sp),d3
 cmp 280,d3
 bne 3f
 mov 1,d0
 movbu d0,(23,a0)
3:
 mov 1,d0
 clr d1
 mov (4,sp),d2
 cmp a2,d2
 bne 4f
 mov 2,d0
 mov 4,d1
4:
 movbu d0,(24,a0)
 movbu d1,(25,a0)
 cmp 281,d3
 bne 5f
 mov 1,d0
 movbu d0,(26,a0)
5:
 mov 2,d0
 movbu d0,(-4554,a0)
 jmp bar_tail

/* bz_ic <- jmp from ic_get (d1 = the picture id, d0 as ic_get was given it): while the open slider is the Border
 * row, Shading's end pictures 2975 / 16249 ('-', greyed) and 3494 / 16250 ('+', greyed) -> ours (bzs_ent). */
bz_ic:
 mov (bz_row),a0
 cmp 0,a0
 beq 9f
 mov d0,(bzi_d0)
 mov (bz_itp),a0
 movhu (a0),d0
 cmp FR_IT,d0
 bne 8f
 mov bzs_ent,a0
 cmp 2975,d1
 beq 7f
 add 4,a0
 cmp 16249,d1
 beq 7f
 add 4,a0
 cmp 3494,d1
 beq 7f
 add 4,a0
 cmp 16250,d1
 bne 8f
7:
 retf [],0
8:
 mov (bzi_d0),d0
9:
 jmp ic_get1

/* bz_prof <- call from bz_dot on any row but Border, gr_end and bz_tr: the open profile's Border (slot +50, as sl_val
 * reads it) -> bz_page. */
/* bz_tr <- ret of the rect helper 0x610f6649 (bl_band put it in the helper's return word): stock's full layer-0 clear on
 * the Picture Mode screen is that screen's last draw at page open, and it is queued, so the profile's band goes back
 * on here through the same port, after it. Then as
 * the helper's own `clr d0; ret` would: d0 = 0, to its caller. */
bz_tr:
 add -4,sp
 clr d0
 mov d0,(bp_b)                    /* the clear runs after this: draw the whole band again */
 inc d0
 mov d0,(bt_on)
 call bz_prof,[d2,d3,a2,a3],16
 clr d0
 mov d0,(bt_on)
 add 4,sp
 clr d0
 mov (bt_ret),a0
 jmp (a0)

/* bz_lvt <- ret of the rect helper 0x610f6649 (bl_band put it in the helper's return word): stock's full layer-0 clear
 * in live view has run (queued), so the band goes back on after it, as bl_band draws it. Then d0 = 0 to the helper's
 * caller, as its own `clr d0; ret`. */
bz_lvt:
 add -4,sp
 call bz_lvd,[d2,d3,a2,a3],16
 add 4,sp
 clr d0
 mov (bt_ret),a0
 jmp (a0)

bz_lvd:
 add -4,sp                        /* our (0,sp) is the saved a3: calls writes its return word at (0,sp) */
 mov (bb_on),d0
 cmp 0,d0
 beq 9f
 clr d0
 mov d0,(bb_l)
 calls bz_evi
 calls bz_old
 mov BANDTAB,a0
 mov (a0),a0
 mov a0,(bb_rec)
 calls bz_lv4
 mov BANDTAB,a0
 mov (4,a0),a0
 mov a0,(bb_rec)
 calls bz_lv4
 calls bz_evo
9:
 add 4,sp
 ret [d2,d3,a2,a3],16

bz_prof:
 add -4,sp                        /* our (0,sp) is the saved a3: call writes its return word at (0,sp) */
 mov FR_IT,d0
 call sl_slot,[d2,d3,a2],16       /* a0 = the profile's slot, or 0 */
 mov 0,a2
 cmp 0,a0
 beq 1f
 movbu (SLOT_BORDER,a0),d0
 extb d0
 mov d0,a2
1:
 call bz_page,[d2,d3,a2,a3],16
 add 4,sp
 ret [d2,d3,a2,a3],16

/* bz_page <- call, a2 = the Border -5..5. Draws the band into both layer-0 records (the page may swap them), and
 * changes only what differs from the band it drew last: a wider band of the same colour draws only its new inner
 * strip, a narrower one only clears the strip it no longer covers, a new colour draws the whole band before that clear.
 * No frame shows the page without a band. Stock's own layer-0 clear (navigation) is seen by a pixel of
 * the last band no longer holding its colour. The rect is the last live-view picture rect (bl_binit), used only
 * while Image Aspect is still the one it was taken at: no band on a page before a live-view band at this aspect.
 * bb_c is the live-view band's colour: kept and put back. */
bz_page:
 add -4,sp                        /* our (0,sp) is the saved a3: calls writes its return word at (0,sp) */
 mov (bb_c),d0
 mov d0,(bp_sc)
 mov bz_cpu,d0                    /* the RECT port's commands from here never run (research/border/README.md): CPU fills, */
 mov (bt_on),d1                   /* except after stock's queued clear (bz_tr), which they must follow */
 cmp 0,d1
 beq 1f
 mov bz_fill,d0
1:
 mov d0,(bb_fn)
 mov a2,d0                        /* the new band: B in bp_nb (0 none), colour in bp_nc */
 cmp 0,d0
 beq 7f
 bgt 2f
 not d0
 inc d0
 mov BLC_B,d1
 bra 3f
2:
 mov BLC_W,d1
3:
 mov d1,(bp_nc)
 mov (bb_w),d1
 cmp 0,d1
 beq 7f                           /* no live-view rect yet */
 movbu (CR_A1),d2
 mov (bp_asp),d3
 cmp d2,d3
 bne 7f                           /* the rect is another aspect's */
 mov (bb_h),d2
 add -1,d2                        /* bl_tail's h: bb_h counts the last row too */
 cmp d1,d2
 bcc 4f
 mov d2,d1                        /* S, the short side */
4:
 mov 983,d2                       /* B = max(1, S 983 L >> 16): keep in sync with bl_tail */
 mul d2,d0
 mul d1,d0
 lsr 16,d0
 cmp 0,d0
 bne 5f
 mov 1,d0
5:
 cmp BANDMAX,d0
 blt 6f
7:
 clr d0
6:
 mov d0,(bp_nb)
 calls bz_evi                     /* viewfinder Styles 1 / 2: the rects out to the picture's edges (B as bl_tail's) */
 mov (bp_b),d0                    /* the last band still there? its left edge, half way down, in both records */
 cmp 0,d0
 beq 10f
 mov (bp_lc),d3
 cmp BLC_B,d3
 bne 11f
 mov BLC_G,d3                     /* a black band's edge is its gray line */
11:
 mov BANDTAB,a1
13:
 mov (a1),a0
 movhu (8,a0),d1
 mov (a0),a0
 mov (bb_h),d2
 asr 1,d2
 mov (bb_y0),d0
 add d0,d2
 mul d1,d2
 add d2,a0
 mov (bb_x0),d2
 add d2,a0
 movbu (a0),d1
 cmp d3,d1
 bne 14f
 add 4,a1
 cmp BANDTAB + 8,a1
 bne 13b
 bra 10f
14:
 clr d0
 mov d0,(bp_b)                    /* stock cleared layer 0: nothing of ours is left */
10:
 mov (bp_nb),d0
 mov (bp_b),d1
 cmp d0,d1
 bne 12f
 cmp 0,d0
 beq 8f                           /* no band, none drawn */
 mov (bp_nc),d2
 mov (bp_lc),d3
 cmp d2,d3
 beq 8f                           /* the same band: nothing to do (a step past -5 or +5) */
12:
 mov (bb_x0),d1
 mov d1,(bq_x)
 mov (bb_y0),d1
 mov d1,(bq_y)
 mov (bb_w),d1
 mov d1,(bq_w)
 mov (bb_h),d1
 mov d1,(bq_h)
 mov (bp_nb),d0
 cmp 0,d0
 beq 13f
 mov (bp_nc),d1
 mov d1,(bb_c)
 mov (bp_b),d1
 cmp 0,d1
 beq 15f
 mov (bp_lc),d2
 mov (bp_nc),a1
 cmp a1,d2
 bne 15f                          /* a new colour: the whole band */
 cmp d1,d0
 ble 13f                          /* narrower, same colour: only the clear below */
 sub d1,d0                        /* wider, same colour: only the strip from the old B to the new */
 mov (bq_x),d2
 add d1,d2
 mov d2,(bq_x)
 mov (bq_y),d2
 add d1,d2
 mov d2,(bq_y)
 add d1,d1
 mov (bq_w),d2
 sub d1,d2
 mov d2,(bq_w)
 mov (bq_h),d2
 sub d1,d2
 mov d2,(bq_h)
15:
 mov d0,(bp_bw)
 calls bz_both                    /* the new band over the old */
13:
 mov (bp_nb),d0
 mov (bp_b),d1
 cmp d1,d0
 bge 14f                          /* the new band covers the old one */
 sub d0,d1
 mov d1,(bp_bw)                   /* the strip between the new B and the old B */
 mov (bq_x),d1
 add d0,d1
 mov d1,(bq_x)
 mov (bq_y),d1
 add d0,d1
 mov d1,(bq_y)
 add d0,d0
 mov (bq_w),d1
 sub d0,d1
 mov d1,(bq_w)
 mov (bq_h),d1
 sub d0,d1
 mov d1,(bq_h)
 mov BLC_CLR,d0
 mov d0,(bb_c)
 calls bz_both
14:
 mov (bp_nb),d0
 mov d0,(bp_b)
 mov (bp_nc),d0
 mov d0,(bp_lc)
8:
 calls bz_evo
 mov (bp_sc),d0
 mov d0,(bb_c)
 mov bz_fill,d0
 mov d0,(bb_fn)
 add 4,sp
 ret [d2,d3,a2,a3],16

/* bz_both <- calls: the band (B in bp_bw, colour in bb_c) into both layer-0 records.
 * bz_fill keeps d3. */
bz_both:
 add -4,sp
 clr d3
1:
 mov BANDTAB,a0
 mov (d3,a0),a0
 mov a0,(bb_rec)
 clr d0
 mov d0,(bb_l)
 calls bz_four
 mov (bb_c),d0
 cmp BLC_B,d0
 bne 2f
 mov (bq_w),d0
 mov (bb_w),d1
 cmp d1,d0
 bne 2f                           /* only with the band's outer edge: a strip inside leaves the line as it is */
 calls bz_ring
 mov BLC_B,d0
 mov d0,(bb_c)                    /* bz_ring left it gray */
2:
 add 4,d3
 cmp 8,d3
 bcs 1b
 add 4,sp
 rets

/* bz_four <- calls: the band's four rects, B = bp_bw, inside bq_x / bq_y / bq_w / bq_h. */
bz_four:
 add -4,sp
 mov (bq_x),d0
 mov (bq_y),d1
 mov (bp_bw),a1
 mov (bq_h),d2
 mov (bb_fn),a0
 calls (a0)                       /* left */
 mov (bq_x),d0
 mov (bq_w),d1
 add d1,d0
 mov (bp_bw),d1
 sub d1,d0
 mov (bq_y),d1
 mov (bp_bw),a1
 mov (bq_h),d2
 mov (bb_fn),a0
 calls (a0)                       /* right */
 mov (bq_x),d0
 mov (bq_y),d1
 mov (bq_w),a1
 mov (bp_bw),d2
 mov (bb_fn),a0
 calls (a0)                       /* top */
 mov (bq_x),d0
 mov (bq_y),d1
 mov (bq_h),d2
 add d2,d1
 mov (bp_bw),d2
 sub d2,d1
 mov (bq_w),a1
 mov (bb_fn),a0
 calls (a0)                       /* bottom */
 add 4,sp
 rets

/* bz_cpu <- calls, as bz_fill (d0 x, d1 y, a1 w, d2 h; bb_c index, bb_rec record), written by the CPU into the
 * record's buffer: base at +0, row stride (u16) at +8. Four bytes a store where aligned, so a band lands in about a
 * quarter of the time. Keeps d3 and a2. */
bz_cpu:
 cmp 0,a1
 ble 9f
 cmp 0,d2
 ble 9f
 mov d3,(bc_d3)
 mov a2,(bc_a2)
 mov d2,(bc_n)
 mov (bb_rec),a0
 movhu (8,a0),d3
 mov (a0),a0
 mul d3,d1
 add d1,a0
 add d0,a0                        /* the rect's first byte */
 mov (bb_c),d0
 and 255,d0
 mov d0,d1
 asl 8,d1
 or d1,d0
 mov d0,d1
 asl 16,d1
 or d1,d0                         /* the index in all four bytes */
1:
 mov a1,d1
 mov a0,a2
2:
 cmp 0,d1
 beq 6f
 mov a2,d2
 and 3,d2
 beq 3f
 movbu d0,(a2)                    /* bytes up to a word boundary */
 inc a2
 add -1,d1
 bra 2b
3:
 cmp 4,d1
 bcs 5f
 mov d0,(a2)                      /* words */
 add 4,a2
 add -4,d1
 bra 3b
5:
 cmp 0,d1
 beq 6f
 movbu d0,(a2)                    /* the last bytes */
 inc a2
 add -1,d1
 bra 5b
6:
 add d3,a0
 mov (bc_n),d2
 add -1,d2
 mov d2,(bc_n)
 bne 1b
 mov (bc_d3),d3
 mov (bc_a2),a2
9:
 rets

.balign 4
bb_fn:                            /* the fill bz_four calls: bz_fill, or bz_cpu while bz_page draws */
 .long bz_fill
bc_d3:
 .space 4
bc_a2:
 .space 4
bc_n:                             /* bz_cpu's rows left */
 .space 4
bq_x:                             /* bz_four's rect */
 .space 4
bq_y:
 .space 4
bq_w:
 .space 4
bq_h:
 .space 4
bp_nb:                            /* bz_page: the new band's B (0 none) and colour */
 .space 4
bp_nc:
 .space 4
bp_lc:                            /* the colour of the band this page drew last */
 .space 4
bq_d0:                            /* bz_dot's and gr_end's registers around bz_prof */
 .space 4
bq_d1:
 .space 4
bq_a0:
 .space 4
bq_mdr:
 .space 4
bp_asp:                           /* Image Aspect when bl_binit took the rect */
 .space 4
bp_b:                             /* B of the band this page drew last, 0 none */
 .space 4
bp_bw:                            /* B for bz_four */
 .space 4
bp_sc:
 .space 4
bp_a1:
 .space 4
bp_s0:
 .space 4
bz_row:                           /* 1 while the open slider is the Border row (bz_dot) */
 .space 4
bz_itp:                           /* -> that slider's item id */
 .space 4
bzi_d0:
 .space 4
bt_ret:                           /* the clear helper's own return word, while bz_tr stands in for it */
 .space 4
bt_on:                            /* 1 while bz_tr draws: through the RECT port, after the clear in its queue */
 .space 4
 .include "bzs.inc"
.section .ext12,"ax"

.balign 4
bb_on:                            /* #127: the band may draw (bl_binit sets it, bl_tail clears it on every rebuild) */
 .space 4
bb_x0:                            /* #127: the band's rects: x0, y0, x1 - B, y1 - B, w, h, B, palette index */
 .space 4
bb_y0:
 .space 4
bb_x1m:
 .space 4
bb_y1m:
 .space 4
bb_w:
 .space 4
bb_h:
 .space 4
bb_b:
 .space 4
bb_c:
 .space 4
bb_rec:                           /* #127: bz_fill's record and GUI layer */
 .space 4
bb_a1:                            /* #127: the stock RECT call's w and record, kept while the band draws */
 .space 4
bb_a0:
 .space 4
bb_l:
 .space 4
