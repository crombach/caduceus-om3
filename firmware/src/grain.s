/* Film Grain: our grain tile for the camera's texture route, the still's grain choices, and the Film Grain and
 * Grain Size rows.
 * Entry points: the hooks below, tg_fill (makes the tile), gs_eff (COLOR k's grain now), gs_row, gs_def and gs_wr
 * (the rows). */


/* ---- ft1 (fast grain, texture route; experiment/fast-grain-log, 2026-11-08). The still set-up thunk 0x604b7730
 * (`call 0x604b97db,[d2,d3,a2,a3],136`, a0 = S = the still's context, called `call ..,[],4` from 0x604b5896) jumps
 * here: the stock set-up, then code block +112 (xb_su: a Grainy-Film-style grain texture for a COLOR still with
 * Grain, research/NOTES.md "Grainy Film's grain path in the firmware"). Result d0 kept. */
.section .hook_su,"ax"
 jmp xs_su                        /* stock 0x604b7730: call 0x604b97db,[d2,d3,a2,a3],136 */

.section .ext11,"ax"
xs_su:
 call xs_su2,[d2,a2],12
 exthu d0
 ret [],4
xs_su2:                           /* a0 = S, a1 = the set-up's second argument (kept) */
 mov a0,a2
 call su_stock,[d2,d3,a2,a3],136
 mov d0,d2
 call xp,[],0
 beq 9f
 add 112,a1
 mov a2,a0
 add -4,sp                        /* a fresh return slot for `calls` ((0,sp) is ours) */
 calls (a1)
 add 4,sp
9:
 mov d2,d0
 ret [d2,a2],12

/* ft3: the combiner set-up 0x60504b2b calls the selector itself (0x60504b5d); code block +120 (xb_sel2) answers
 * combiner 1 there for the textured COLOR development, so Grainy Film's blend is set up with COLOR's key. */
.section .hook_sel2,"ax"
 call s_sel2,[d2,a2],12           /* stock 0x60504b5d: call 0x6052cf39,[d2,a2],12 */

.section .ext11,"ax"
s_sel2:                           /* the selector's frame; a0 = context */
 call xp,[],0
 beq 9f
 add 120,a1
 jmp (a1)
9:
 jmp SEL

/* #75: a touch re-arms the open screen's idle timer through shared code (0x612a8db3), with the screen's own id and
 * time. Only Picture Mode's touch layout gives id 500 at 8000 ms. In Picture Mode (GUI state 0x0418) it gets 30000 ms, as Picture Mode's own arms. */
.section .hook_tch,"ax"
 call s_tch,[d2,d3],12            /* stock 0x612a8db3: call 0x612970e8,[d2,d3],12 (d0 timer id, d1 ms) */

.section .ext11,"ax"
s_tch:                            /* the timer start's frame; d2 / d3 are saved by it */
 cmp 500,d0
 bne 9f
 cmp 8000,d1
 bne 9f
 mov a0,d2
 mov (GUI_STATE_PTR),a0           /* the GUI state's two bytes {parent, child}, as fl_pm */
 cmp 0,a0
 beq 8f
 movbu (a0),d3
 cmp 4,d3
 bne 8f
 movbu (1,a0),d3
 cmp 0x18,d3
 bne 8f
 mov 30000,d1
8:
 mov d2,a0
9:
 jmp TMR_ARM

/* ft4: the end of the combiner set-up tail 0x605053ec (combiner 1's case and one other): `mov d0,(152,a2)` then
 * code block +128 (xb_c1e: COLOR's chroma back when flagged), then the stock `ret [d2,d3,a2,a3],28`. */
.section .hook_c1e,"ax"
 jmp s_c1e                        /* stock 0x605053cc: mov d0,(152,a2); ret [d2,d3,a2,a3],28 */
 nop
 nop

.section .ext11,"ax"
s_c1e:
 mov d0,(152,a2)
 call xp,[],0
 beq 9f
 add 120,a1
 add 8,a1
 calls (a1)
9:
 ret [d2,d3,a2,a3],28

/* ft8: the work-list builder 0x604b8cf7 reads the job's key (0x604b8d91: mov d3,a0; mov (a0),a0; mov (5352,a0),d2)
 * and picks the list by it; code block +136 (xb_wl) may give Grainy Film II's key for that pick only. */
.section .hook_wl,"ax"
 jmp s_wl                         /* stock 0x604b8d91: f1ec f000 fa08e814 */
 nop
 nop
 nop

.section .ext11,"ax"
s_wl:
 mov d3,a0
 mov (a0),a0
 mov (5352,a0),d2
 call xp,[],0
 beq 9f
 add 120,a1
 add 16,a1
 mov (4,sp),a0                    /* ft8b: S (the builder keeps it at (4,sp)) */
 calls (a1)
 cmp 0,d0
 beq 9f
 mov d0,d2
9:
 jmp wl_back

/* ---- better grain g1 (2026-11-15, feature/better-grain): our own grain tile, in colour, for the fast route.
 * The texture builder 0x604cf0b9 (TXGET's cache miss) loads the camera's grain tile (resource 0x8001: 1536 x 1536,
 * format 0x0c04 = grey) into a fresh buffer and lets the image processor repeat it over the whole texture.
 * While the code block's xb_tex asks for our texture (tg_own = size 1..5), two call sites in the builder are ours:
 * 0x604cf156 (the tile's size: ours is 1536 x 1536 in 0x0c02, YCbYCr, 3072 B a row, and the source format becomes
 * 0x0c02) and 0x604cf1a4 (the load: tg_fill writes our tile into the buffer instead). Grainy Film's own texture and
 * every other caller are untouched (tg_own 0 -> the stock calls). research/NOTES.md "Better grain g1". */
 .set TG_BYTES, 1536 * 1536 * 2   /* our tile: 1536 x 1536, 0x0c02 */
 .set TG_YM, 48                   /* our tile's Y mid level (the blend adds texture Y as it is: rc1 / rc2a) */
 .set USCLK, 0x98900284           /* the us counter (grain diagnostics gd1-gd4) */
.section .hook_trs,"ax"
 call tr_sz,[d2,d3,a2],16         /* stock 0x604cf156: call 0x601d7546,[d2,d3,a2],16 (the tile's size) */

.section .hook_trl,"ax"
 jmp tr_ld                        /* stock 0x604cf1a4: call 0x604ce6c9,[d2,d3,a2,a3],24 (load the tile) */

.section .ext12,"ax"
tr_sz:                            /* 0x601d7546's frame: the builder's (k,sp) = (16 + k,sp) */
 movbu (tg_own),d2
 cmp 0,d2
 beq 9f
 mov 0x0c02,d2
 movhu d2,(120,sp)                /* the builder's (104,sp): the source's format (0x0c04 grey -> 0x0c02 colour) */
 mov TG_BYTES,d0
 ret [d2,d3,a2],16
9:
 jmp RES_SZ

tr_ld:
 call tr_ld2,[d2,d3,a2,a3],24
 jmp TLD_BACK
tr_ld2:                           /* 0x604ce6c9's frame: the builder's (4,sp) / (8,sp) = (28,sp) / (32,sp), the
                                     buffer's bus address (lo / hi); returns it in d0 / d1 as the stock load does */
 movbu (tg_own),d2
 cmp 0,d2
 bne 1f
 jmp RES_LD
1:
 mov (28,sp),d0
 mov (32,sp),d1
 cmp 0,d1
 bne 2f
 call tg_fill,[d2,d3,a2,a3],40
 bra 3f
2:
 mov 1,d0
 movbu d0,(tg_bad)
3:
 mov (28,sp),d0
 mov (32,sp),d1
 ret [d2,d3,a2,a3],24

/* ---- #91 fix91-1 (2026-11-20): Film Grain with Low ISO Processing = Drive Priority (research/NOTES.md "#91").
 * The camera turns Low ISO Processing (menu setting 1496 = internal id 38993, copied per photo to capture+38249: 0 Drive
 * Priority, 1 Detail Priority) into one choice per photo request, 0x6055aa5c (a0 = the request) -> 1 = the Detail
 * processing, 0 = Drive Priority's: 1 for Single (capture+38216 = 0), some special modes and request kinds, and with
 * Detail Priority; else 0. Its two callers keep it: 0x6054fffd in the development parameters +323 (the passes' noise
 * reduction set-ups 0x6051ab95 read it with the ISO), 0x60558041 in capture+7482. On the camera (#91) a sequential JPEG
 * with our grain at ISO 1600 and below shut the camera off with Drive Priority and saved with Detail Priority. fd_dec
 * answers 1 where the camera chose 0 for a photo that takes our grain texture (fd_g: the code block's xb_cap sets it for
 * this request, just before): such a photo is processed as with Detail Priority, as the camera does for Single shots.
 * Every other photo keeps the camera's own choice. Runs only while a photo's requests are made: nothing at start-up. */
.section .hook_dp1,"ax"
 call fd_g1,[d2,d3,a2,a3],40      /* stock 0x6054fffd: call 0x6055aa5c,[d2,d3,a2,a3],40 */

.section .hook_dp2,"ax"
 jmp fd_g2                        /* stock 0x60558041: call 0x6055aa5c,[d2,d3,a2,a3],40 */

.section .ext1,"ax"
/* Section gates (as mx_g / tn_g): both sites are in section 2 and fd_dec is in section 6; until section 6 is ready (never
 * the case while a photo is made, but the rule holds) the stock call. d0 is free at both (the choice is made from a0). */
fd_g1:                            /* `call fd_g1,[d2,d3,a2,a3],40` from .hook_dp1: the stock choice's frame */
 mov (SEC_READY),d0
 and 0x20,d0
 beq 1f
 jmp fd_dec
1:
 jmp FD_DEC                       /* the stock 0x6055aa5c in this call's frame */
fd_g2:                            /* jmp from .hook_dp2, in its function's frame */
 mov (SEC_READY),d0
 and 0x20,d0
 beq 1f
 call fd_dec,[d2,d3,a2,a3],40
 jmp FD2_BACK
1:
 call FD_DEC,[d2,d3,a2,a3],40     /* the stock 0x60558041 */
 jmp FD2_BACK

.section .ext11,"ax"
fd_dec:                           /* the stock choice's frame and a0 (the request) */
 call FD_DEC,[d2,d3,a2,a3],40
 exthu d0
 movbu (fd_g),d1
 cmp 0,d1
 beq 9f                           /* not a photo with our grain: the camera's choice */
 cmp 0,d0
 bne 8f
 mov (fd_n),d1                    /* Drive Priority's processing chosen: Detail instead */
 inc d1
 mov d1,(fd_n)
 mov 1,d0
 bra 9f
8:
 mov (fd_k),d1                    /* the camera chose Detail itself */
 inc d1
 mov d1,(fd_k)
9:
 ret [d2,d3,a2,a3],40
fd_log:                           /* `call fd_log,[d2,d3],12` from the debug log's report (uses d0, d1, a0, a1, MDR) */
 mov fd_l1,a0
 call lg_s,[],0
 movbu (fd_lo),d0
 mov fd_dr,a0
 cmp 0,d0
 beq 1f
 mov fd_de,a0
 cmp 1,d0
 beq 1f
 mov fd_no,a0
1:
 call lg_s,[],0
 mov fd_l2,a0
 call lg_s,[],0
 mov (fd_n),d0
 call lg_d,[d2,d3],12
 mov fd_l3,a0
 call lg_s,[],0
 mov (fd_k),d0
 call lg_d,[d2,d3],12
 ret [d2,d3],12
fd_l1:
 .asciz "\r\nlow-iso: last=\""
fd_l2:
 .asciz "\" grain_to_detail="
fd_l3:
 .asciz " already_detail="
fd_dr:
 .asciz "Drive Priority"
fd_de:
 .asciz "Detail Priority"
fd_no:
 .asciz "none yet"
 .balign 4
fd_n:                             /* #91: requests of photos with our grain whose Drive Priority processing became Detail */
 .long 0
fd_k:                             /* #91: the same with the camera's own Detail choice */
 .long 0
fd_g:                             /* #91: 1 = this request's photo takes our grain texture (the code block's xb_cap) */
 .byte 0
fd_lo:                            /* #91: the last photo's Low ISO Processing as the camera copied it (capture+38249):
                                   * 0 Drive Priority, 1 Detail Priority, 0xff none yet */
 .byte 0xff
 .balign 4

.section .ext12,"ax"
/* tg_fill: `call tg_fill,[d2,d3,a2,a3],40`, d0 = the tile buffer's 32-bit bus address. Our tile (1536 x 1536, YCbYCr,
 * 3072 B a row): Y = 48 + noise (sigma 16), Cb / Cr = 128 + noise (sigma 16), seamless, rows y and y + 768 the same.
 * g4 (2026-11-19, owner: "lets work on better grain"; research/NOTES.md "Better grain g4"; exact model
 * research/grain/tile_model.py g4_tile / g4_full): the noise comes from small round filters on uniform random bytes
 * (Fine single pixels, Medium 1-3-1, Coarse 1-3-3-1, both ways; Cb / Cr at half width and half height, Coarse 1-3-1)
 * instead of g1..g3's w x w box, so the clumps are round (v0.40's Coarse showed square clumps on the camera). tg_bnd
 * makes P rows of that (period P). When the whole tile is in one bus window segment (tg_op) P = 128 and tg_str makes
 * rows 128..767 from 16 strips of 12 blocks (40 rows x 128 px) of those rows at random places, some upside down, the
 * joins crossfaded: fewer repeats than g3's full-width strips. Otherwise P = 768 (the whole tile that way, rows by
 * tg_put). Rows 768..1535 are a copy (tg_dup). tg_bad = 1 when anything fails (the code block then gives the texture
 * no weight: no grain rather than a wrong one). Time (ms) -> tg_ms, count tg_n, the fast way tg_nf.
 * Locals: (0) call slot, (4) bus, (8) work (malloc), (12) the parameter table (tg_g4p / tg_g4bw), (16) start, (20)
 * failed. The rest in the work buffer (GW_X). */
 .set TG_ROWB, 3072
 .set TG_HALF, 768 * TG_ROWB
 .set TG_BAND, 128
 .set TG_YRND, (48 << 8) + 128   /* tg_bl: mid << 8 + the rounding */
 .set TG_CRND, (128 << 8) + 128
 .set TG_M8, 0x00ff00ff           /* bytes 0 and 2 of a word (two pixels in halfword lanes) */
 .set G4_H, 40                    /* strip rows */
 .set G4_NB, 12                   /* blocks a strip, 128 px = 256 B each */
 .set G4_NST, 16                  /* strips: rows 128..767 */
 .set G4_LK, 8                    /* strip rows a lock (besides the crossfaded ones, one a lock) */
 .set G4_LAST, 16 * G4_NB - 16    /* the last block's table entry */
 .set GW_R, 0                     /* the work buffer: the row being made (3072 B) */
 .set GW_V, 3072                  /* V: 4 B (v[-1]), 1536 halfwords, 4 B (v[N], v[N + 1]) */
 .set GW_RY, GW_V + 3080          /* the Y ring: 3 rows of random words (1536 B each) */
 .set GW_RC, GW_RY + 3 * 1536     /* the Cb / Cr rings: 3 + 3 rows (768 B each) */
 .set GW_TA, GW_RC + 6 * 768      /* two strip tables (tg_tab, 12 x 16 B) */
 .set GW_X, GW_TA + 2 * 192       /* the context: */
 .set CX_BUS, 0                   /* the tile's bus address */
 .set CX_PAR, 4                   /* its size's row of tg_g4p */
 .set CX_P, 8                     /* the band's rows: 128 (fast) or 768 */
 .set CX_FAST, 12
 .set CX_SY, 16                   /* the Y ring's slots, oldest first (3) */
 .set CX_SB, 28                   /* Cb's (3) */
 .set CX_SR, 40                   /* Cr's (3) */
 .set CX_W, 52                    /* the work buffer (its cached alias) */
 .set CX_TA, 56                   /* this strip's table */
 .set CX_TB, 60                   /* the strip before's */
 .set CX_VW, 64                   /* the tile's cached view while locked (tg_lk) */
 .set CX_TOK, 68                  /* its lock token */
 .set TG_WORK, GW_X + 80          /* 15832 B (the malloc pools end at 16448) */
 .set GP_KY, 0                    /* tg_g4p, a row a size: Y's K and add, (K s + add) >> 16 */
 .set GP_AY, 4
 .set GP_KC, 8                    /* Cb's */
 .set GP_AC, 12
 .set GP_TY, 16                   /* Y's taps (1, 3, 4) */
 .set GP_TC, 20                   /* Cb / Cr's vertical taps on full rows (2: 1-1, 4: 1-3-3-1) */
 .set GP_BH, 24                   /* rows crossfaded at a strip's start */
 .set GP_G, 28                    /* 2-px groups crossfaded at a block's start */
 .set GP_WH, 32                   /* the rows' weights (c | s << 16) */
 .set GP_WJ, 36                   /* the groups' bytes' weights */
 .set GP_KR, 40                   /* Cr's K and add (Cr weaker than Cb: blue-yellow colour grain) */
 .set GP_AR, 44
 .set GP_HC, 48                   /* Cb / Cr's horizontal taps (1: 1, 6: 1-6-1) */
 .set G4_PAR, 52
tg_fill:
 mov d0,(4,sp)
 clr d0
 mov d0,(8,sp)
 mov d0,(20,sp)
 movbu d0,(tg_bad)
 mov (USCLK),d0
 mov d0,(16,sp)
 mov (tg_n),d1
 xor d1,d0
 mov 0x9e3779b9,d1
 mul d1,d0
 mov d0,(tg_sb)
 movbu (tg_own),d0                /* the size: 1 Fine, 2 Medium, 3 Coarse (more: 3); + 8 black and white */
 mov d0,d1
 and 7,d0
 cmp 4,d0
 bcs 1f
 mov 3,d0
1:
 cmp 0,d0
 bne 1f
 mov 1,d0
1:
 movbu d0,(tg_w)
 mov d0,d2
 mov tg_g4p,d0                    /* black and white: tg_g4bw's rows (swaprow.s), no Cb / Cr noise (all 128) */
 btst 8,d1
 beq 1f
 mov tg_g4bw,d0
1:
 mov d0,(12,sp)
 mov TG_WORK,d0
 call malloc,[],4
 cmp 0,a0
 beq 90f
 mov a0,(8,sp)
 call FLUSH,[d2,d3],16            /* no stale lines for the work buffer's cached alias */
 mov (8,sp),d0
 cmp 0xa0000000,d0
 bcs 1f
 cmp 0xb8000000,d0
 bcc 1f
 add -0x40000000,d0
1:
 mov d0,a2                        /* W */
 mov d0,a3
 add GW_X,a3                      /* the context */
 mov d0,(CX_W,a3)
 mov (4,sp),d0
 mov d0,(CX_BUS,a3)
 mov d2,d0
 add -1,d0
 mov G4_PAR,d1
 mul d1,d0
 mov (12,sp),d1                   /* tg_g4p, or tg_g4bw for black and white */
 add d1,d0
 mov d0,(CX_PAR,a3)
 mov (4,sp),d0                    /* the fast way when the whole tile is in one 128 MB window segment */
 mov 768,d1
 clr d2
 cmp 0x08000000,d0
 bcs 2f
 and 0x07ffffff,d0
 add TG_BYTES,d0
 cmp 0x08000001,d0
 bcc 2f
 mov TG_BAND,d1
 mov 1,d2
2:
 mov d1,(CX_P,a3)
 mov d2,(CX_FAST,a3)
 mov a2,d0                        /* the rings' slots and the strip tables */
 add GW_RY,d0
 mov d0,(CX_SY,a3)
 add 1536,d0
 mov d0,(CX_SY + 4,a3)
 add 1536,d0
 mov d0,(CX_SY + 8,a3)
 add 1536,d0
 mov d0,(CX_SB,a3)
 add 768,d0
 mov d0,(CX_SB + 4,a3)
 add 768,d0
 mov d0,(CX_SB + 8,a3)
 add 768,d0
 mov d0,(CX_SR,a3)
 add 768,d0
 mov d0,(CX_SR + 4,a3)
 add 768,d0
 mov d0,(CX_SR + 8,a3)
 add 768,d0
 mov d0,(CX_TA,a3)
 add 192,d0
 mov d0,(CX_TB,a3)
 mov a3,a0
 call tg_bnd,[d2,d3,a2,a3],36
 cmp 0,d0
 bne 80f
 mov (CX_FAST,a3),d0
 cmp 0,d0
 beq 84f
 mov a3,a0
 call tg_str,[d2,d3,a2,a3],40
 cmp 0,d0
 bne 80f
 mov (tg_nf),d0
 inc d0
 mov d0,(tg_nf)
84:
 mov a3,a0
 call tg_dup,[d2,d3,a2,a3],32
 cmp 0,d0
 beq 85f
80:
 mov 1,d0
 mov d0,(20,sp)
85:
 call FLUSH,[d2,d3],16            /* the work buffer's lines out of the cache before it goes back */
 mov (8,sp),a0
 call free,[],4
 mov (20,sp),d0
 cmp 0,d0
 bne 90f
 mov (16,sp),d0                   /* g1b: the start; 0x98900284 counts DOWN (NOTES, timing 2026-11-14), so the time */
 mov (USCLK),d1                   /* is start - end (g1 logged end - start: 2^22 - 380 on the camera, 2026-11-16) */
 sub d1,d0
 and 0x7fffffff,d0                /* a 31-bit counter (the firmware's clock = 0x7fffffff - it) */
 lsr 4,d0
 mov 1049,d1
 mul d1,d0                        /* (us / 16) x 1049 / 65536 = us / 999.6: milliseconds (to 65 s) */
 lsr 16,d0
 mov d0,(tg_ms)
 mov (tg_n),d0
 inc d0
 mov d0,(tg_n)
 ret [d2,d3,a2,a3],40
90:
 mov 1,d0
 movbu d0,(tg_bad)
 mov (tg_nb),d0
 inc d0
 mov d0,(tg_nb)
 ret [d2,d3,a2,a3],40

/* tg_bnd: `call tg_bnd,[d2,d3,a2,a3],36`, a0 = the context: rows 0..P - 1 (P = CX_P; row P would be row 0) of the
 * filtered noise. Random bytes per plane row r: tg_seed(r, plane) as xorshift32 words, word g = pixels 4g, 4g + 1,
 * 4g + 2, 4g + 3 from its bytes 0, 2, 1, 3. Y: V = the vertical sum over rows y .. y + T - 1 (tg_vt; the ring keeps
 * T - 1 rows), then the horizontal one (tg_hy) into W's row; Cb / Cr likewise on every row (grain colour, 2026-11-19:
 * full height, so no 2-row steps; 768 samples a row, own taps, Cr its own K), period P. The row to tile row y: fast,
 * tg_rc; else tg_put.
 * -> d0 = 0 done, 1 failed. Locals: (4) y, (8) T, (12) plane, (16) token / bus. a3 = the context, a2 its size's row. */
tg_bnd:
 mov a0,a3
 mov (CX_PAR,a3),a2
 mov a3,a0                        /* the rings: rows 0 .. T - 2 */
 add CX_SY,a0
 mov (GP_TY,a2),d0
 add -1,d0
 clr d1
 mov 384,d2
 call tg_rf,[d2,d3,a2,a3],32
 mov a3,a0
 add CX_SB,a0
 mov (GP_TC,a2),d0
 add -1,d0
 mov 1,d1
 mov 192,d2
 call tg_rf,[d2,d3,a2,a3],32
 mov a3,a0
 add CX_SR,a0
 mov (GP_TC,a2),d0
 add -1,d0
 mov 2,d1
 mov 192,d2
 call tg_rf,[d2,d3,a2,a3],32
 clr d0
 mov d0,(4,sp)
10:                               /* row y: Y from the new random row (y + T - 1) mod P */
 mov (GP_TY,a2),d0
 mov d0,(8,sp)
 add -1,d0
 mov (4,sp),d1
 add d1,d0
 mov (CX_P,a3),d1
 cmp d1,d0
 bcs 11f
 sub d1,d0
11:
 clr d1
 call tg_seed,[],0
 mov a3,a0
 add CX_SY,a0
 mov (CX_W,a3),a1
 add GW_V + 4,a1
 mov 1536,d1
 mov (8,sp),d2
 call tg_vt,[d2,d3,a2,a3],32
 mov (GP_KY,a2),d0
 mov (GP_AY,a2),d1
 mov 1536,d2
 mov (CX_W,a3),a0
 add GW_V + 4,a0
 mov (CX_W,a3),a1
 mov (8,sp),d3
 call tg_hy,[d2,d3,a2,a3],16
 mov 1,d0                         /* every row: Cb (1), Cr (2) from the new chroma row (y + T - 1) mod P */
 mov d0,(12,sp)
12:
 mov (GP_TC,a2),d0
 mov d0,(8,sp)
 add -1,d0
 mov (4,sp),d1
 add d1,d0
 mov (CX_P,a3),d1
 cmp d1,d0
 bcs 13f
 sub d1,d0
13:
 mov (12,sp),d1
 call tg_seed,[],0
 mov a3,a0
 add CX_SB,a0
 mov (12,sp),d1
 cmp 1,d1
 beq 14f
 add CX_SR - CX_SB,a0
14:
 mov (CX_W,a3),a1
 add GW_V + 4,a1
 mov 768,d1
 mov (8,sp),d2
 call tg_vt,[d2,d3,a2,a3],32
 mov (GP_KC,a2),d0
 mov (GP_AC,a2),d1
 mov 768,d2
 mov (CX_W,a3),a0
 add GW_V + 4,a0
 mov (CX_W,a3),a1
 add 1,a1                         /* Cb: bytes 1, 5, ..; Cr: 3, 7, .. (its own K and add) */
 mov (12,sp),d3
 cmp 1,d3
 beq 15f
 add 2,a1
 mov (GP_KR,a2),d0
 mov (GP_AR,a2),d1
15:
 mov (GP_HC,a2),d3
 call tg_hc,[d2,d3,a2,a3],16
 mov (12,sp),d0
 inc d0
 mov d0,(12,sp)
 cmp 3,d0
 bcs 12b
20:                               /* the row to tile row y (tg_dup makes row y + 768) */
 mov (CX_FAST,a3),d0
 cmp 0,d0
 beq 22f
 mov (CX_BUS,a3),d0
 call tg_op,[d2,d3,a2,a3],20
 cmp 0,a0
 beq 78f
 mov d0,(16,sp)
 mov (4,sp),d0
 mov TG_ROWB,d1
 mul d1,d0
 add d0,a0
 mov (CX_W,a3),a1
 call tg_rc,[d2,d3,a2,a3],16
 mov (16,sp),d0
 call tg_cl,[d2,d3,a2,a3],20
 bra 23f
22:
 mov (4,sp),d0
 mov TG_ROWB,d1
 mul d1,d0
 mov (CX_BUS,a3),d1
 add d1,d0
 mov d0,(16,sp)
 mov (CX_W,a3),a0
 mov TG_ROWB,d1
 call tg_put,[d2,d3,a2,a3],40
 cmp 0,d0
 bne 79f
23:
 mov (4,sp),d0
 inc d0
 mov d0,(4,sp)
 mov (CX_P,a3),d1
 cmp d1,d0
 bcs 10b
 clr d0
 ret [d2,d3,a2,a3],36
78:
 call UNLOCK,[d2],8
79:
 mov 1,d0
 ret [d2,d3,a2,a3],36

/* tg_rf: `call tg_rf,[d2,d3,a2,a3],32`, a0 = a ring's slot pointers, d0 = rows (0..3), d1 = the plane, d2 = words a
 * row: rows 0 .. d0 - 1 of that plane's random words (tg_seed, tg_gw) into the slots. Locals: (4) r, (8) rows,
 * (12) plane. */
tg_rf:
 mov a0,a2
 mov d0,(8,sp)
 mov d1,(12,sp)
 mov d2,d3
 clr d0
 mov d0,(4,sp)
1:
 mov (4,sp),d0
 mov (8,sp),d1
 cmp d1,d0
 bge 2f
 mov (12,sp),d1
 call tg_seed,[],0
 mov (a2),a0
 inc4 a2
 mov d3,d1
 call tg_gw,[d2],8
 mov (4,sp),d0
 inc d0
 mov d0,(4,sp)
 bra 1b
2:
 ret [d2,d3,a2,a3],32

/* tg_gw: `call tg_gw,[d2],8`, d0 = a seed, a0 = out, d1 = words (> 0): that many xorshift32 (13, 17, 5) words. */
tg_gw:
1:
 mov d0,d2
 asl 13,d2
 xor d2,d0
 mov d0,d2
 lsr 17,d2
 xor d2,d0
 mov d0,d2
 asl 5,d2
 xor d2,d0
 mov d0,(a0)
 inc4 a0
 add -1,d1
 bne 1b
 ret [d2],8

/* tg_vt: `call tg_vt,[d2,d3,a2,a3],32`, a0 = a ring's slot pointers (oldest first), a1 = V, d0 = the new row's seed,
 * d1 = pixels (1536 / 768), d2 = taps T: 1 (1), 2 (1, 1), 3 (1, 3, 1), 4 (1, 3, 3, 1). V = the vertical sum of the T - 1 rows
 * in the ring and the new row (made here, xorshift32, and put in the oldest slot; the slots turn round), two pixels
 * a word: (word & TG_M8) and (word >> 8 & TG_M8) are pixels 4g, 4g + 1 and 4g + 2, 4g + 3 of word g. Locals: (4) the
 * stream, (8) V's end, (12) the slot pointers. */
tg_vt:
 mov d0,(4,sp)
 mov a0,(12,sp)
 mov a1,a3
 add d1,d1
 mov a1,d0
 add d1,d0
 mov d0,(8,sp)
 cmp 3,d2
 beq 30f
 bcc 40f
 cmp 2,d2
 beq 50f
 mov d0,a0                        /* T = 1: V = the new row */
 mov (4,sp),d2
1:
 mov d2,d3
 asl 13,d3
 xor d3,d2
 mov d2,d3
 lsr 17,d3
 xor d3,d2
 mov d2,d3
 asl 5,d3
 xor d3,d2
 mov d2,d0
 and TG_M8,d0
 mov d0,(a3)
 mov d2,d0
 lsr 8,d0
 and TG_M8,d0
 mov d0,(4,a3)
 add 8,a3
 cmp a0,a3
 bcs 1b
 ret [d2,d3,a2,a3],32
30:                               /* T = 3: oldest x 1, next x 3, the new row x 1 */
 mov (a0),a2
 mov (4,a0),a1
 mov a2,a0
 mov d0,a2                        /* V's end */
31:
 mov (a0),d2
 mov d2,d0
 and TG_M8,d0
 mov d2,d1
 lsr 8,d1
 and TG_M8,d1
 mov (a1),d2
 mov d2,d3
 and TG_M8,d3
 add d3,d0
 add d3,d3
 add d3,d0
 lsr 8,d2
 and TG_M8,d2
 add d2,d1
 add d2,d2
 add d2,d1
 mov (4,sp),d2
 mov d2,d3
 asl 13,d3
 xor d3,d2
 mov d2,d3
 lsr 17,d3
 xor d3,d2
 mov d2,d3
 asl 5,d3
 xor d3,d2
 mov d2,(4,sp)
 mov d2,(a0)
 mov d2,d3
 and TG_M8,d3
 add d3,d0
 lsr 8,d2
 and TG_M8,d2
 add d2,d1
 mov d0,(a3)
 mov d1,(4,a3)
 inc4 a0
 inc4 a1
 add 8,a3
 cmp a2,a3
 bcs 31b
 mov (12,sp),a0                   /* turn round: [y + 1, y + 2] */
 mov (a0),d0
 mov (4,a0),d1
 mov d1,(a0)
 mov d0,(4,a0)
 ret [d2,d3,a2,a3],32
40:                               /* T = 4: oldest x 1, next two x 3, the new row x 1 */
 mov (8,a0),a2
 mov (4,a0),a1
 mov (a0),a0
41:
 mov (a0),d2
 mov d2,d0
 and TG_M8,d0
 mov d2,d1
 lsr 8,d1
 and TG_M8,d1
 mov (a1),d2
 mov d2,d3
 and TG_M8,d3
 add d3,d0
 add d3,d3
 add d3,d0
 lsr 8,d2
 and TG_M8,d2
 add d2,d1
 add d2,d2
 add d2,d1
 mov (a2),d2
 mov d2,d3
 and TG_M8,d3
 add d3,d0
 add d3,d3
 add d3,d0
 lsr 8,d2
 and TG_M8,d2
 add d2,d1
 add d2,d2
 add d2,d1
 mov (4,sp),d2
 mov d2,d3
 asl 13,d3
 xor d3,d2
 mov d2,d3
 lsr 17,d3
 xor d3,d2
 mov d2,d3
 asl 5,d3
 xor d3,d2
 mov d2,(4,sp)
 mov d2,(a0)
 mov d2,d3
 and TG_M8,d3
 add d3,d0
 lsr 8,d2
 and TG_M8,d2
 add d2,d1
 mov d0,(a3)
 mov d1,(4,a3)
 inc4 a0
 inc4 a1
 inc4 a2
 add 8,a3
 mov (8,sp),d2
 cmp d2,a3
 bcs 41b
 mov (12,sp),a0                   /* turn round: [y + 1, y + 2, y + 3] */
 mov (a0),d0
 mov (4,a0),d1
 mov d1,(a0)
 mov (8,a0),d1
 mov d1,(4,a0)
 mov d0,(8,a0)
 ret [d2,d3,a2,a3],32
50:                               /* T = 2: the oldest (the one slot) x 1, the new row x 1, into that slot */
 mov d0,a2                        /* V's end */
 mov (a0),a0
51:
 mov (a0),d2
 mov d2,d0
 and TG_M8,d0
 mov d2,d1
 lsr 8,d1
 and TG_M8,d1
 mov (4,sp),d2
 mov d2,d3
 asl 13,d3
 xor d3,d2
 mov d2,d3
 lsr 17,d3
 xor d3,d2
 mov d2,d3
 asl 5,d3
 xor d3,d2
 mov d2,(4,sp)
 mov d2,(a0)
 mov d2,d3
 and TG_M8,d3
 add d3,d0
 lsr 8,d2
 and TG_M8,d2
 add d2,d1
 mov d0,(a3)
 mov d1,(4,a3)
 inc4 a0
 add 8,a3
 cmp a2,a3
 bcs 51b
 ret [d2,d3,a2,a3],32

/* tg_hy / tg_hc: `call tg_hy,[d2,d3,a2,a3],16` (Y, every 2nd byte) / tg_hc (Cb or Cr, every 4th), d0 = K, d1 = add,
 * d2 = pixels N, d3 = taps T (Y as tg_vt; Cb / Cr 1 or 6), a0 = V (N halfwords; a halfword before and two after are
 * used for the wrap), a1 = the first output byte: out[x] = (K s + add) >> 16 (Y at 3 and 4 taps: at least 0; never
 * above 255), s = v[x] (T 1), v[x - 1] + 3 v[x] + v[x + 1] (3), v[x - 1] + 3 v[x] + 3 v[x + 1] + v[x + 2] (4),
 * v[x - 1] + 6 v[x] + v[x + 1] (6), round the row. */
tg_hy:
 cmp 3,d3
 beq tg_h3y
 bcc tg_h4y
 bra tg_h1y
tg_hc:
 cmp 6,d3
 beq tg_h6c
 bra tg_h1c
 .macro TGH name, taps, stride, clamp
\name:
 mov d2,d3
 add d3,d3
 mov a0,a3
 add d3,a3                        /* &v[N] */
 movhu (-2,a3),d3                 /* the wrap: v[-1] = v[N - 1]; v[N], v[N + 1] = v[0], v[1] */
 movhu d3,(-2,a0)
 mov (a0),d3
 mov d3,(a3)
 mov d0,d2                        /* K */
 mov d1,a2                        /* add */
1:
 TGHP \taps, \clamp, 0, 0
 TGHP \taps, \clamp, 2, \stride
 add \stride * 2,a1
 add 4,a0
 cmp a3,a0
 bcs 1b
 ret [d2,d3,a2,a3],16
 .endm
 .macro TGHP taps, clamp, v, o      /* one output: v = its V byte offset from a0, o = its output offset from a1 */
 .if \taps == 1
 movhu (\v,a0),d1
 .elseif \taps == 3
 movhu (\v,a0),d1
 mov d1,d3
 add d1,d1
 add d3,d1
 movhu (\v - 2,a0),d0
 add d0,d1
 movhu (\v + 2,a0),d0
 add d0,d1
 .elseif \taps == 6
 movhu (\v,a0),d1
 mov d1,d3
 add d1,d1
 add d3,d1
 add d1,d1
 movhu (\v - 2,a0),d0
 add d0,d1
 movhu (\v + 2,a0),d0
 add d0,d1
 .else
 movhu (\v,a0),d1
 movhu (\v + 2,a0),d3
 add d3,d1
 mov d1,d3
 add d1,d1
 add d3,d1
 movhu (\v - 2,a0),d0
 add d0,d1
 movhu (\v + 4,a0),d0
 add d0,d1
 .endif
 mul d2,d1
 add a2,d1
 asr 16,d1
 .if \clamp
 cmp 0,d1
 bge 2f
 clr d1
2:
 .endif
 movbu d1,(\o,a1)
 .endm
 TGH tg_h1y, 1, 2, 0
 TGH tg_h3y, 3, 2, 1
 TGH tg_h4y, 4, 2, 1
 TGH tg_h1c, 1, 4, 0
 TGH tg_h6c, 6, 4, 0

.section .ext13,"ax"               /* g4: the strips (ext12 is full; the GX4-proven reserve) */
/* tg_str: `call tg_str,[d2,d3,a2,a3],40`, a0 = the context (the band in tile rows 0..127): tile rows 128..767
 * from G4_NST strips of G4_H rows (tg_tab, tg_cmp); a strip's first Bh rows crossfaded (tg_bl, weights
 * GP_WH) from the strip before going on (strip 0: the band going on, its rows 0..); then rows 0..Bh - 1 from the last
 * strip going on (the tile's wrap; in order, reading the tile as it is then). A crossfaded row is made in the work
 * buffer (the new row n in W2 = W + 3072, the one going on p in W) and blended once into the tile (speed, 2026-11-19). A lock (tg_lk .. tg_ul) for each
 * crossfaded row, up to G4_LK other rows a lock. -> d0 = 0 done, 1 failed. Locals: (4) k, (8) i, (12) r0, (16) p /
 * rows left this lock, (20) the row. a3 = the context, a2 its size's row. */
tg_str:
 mov a0,a3
 mov (CX_PAR,a3),a2
 clr d0
 mov d0,(4,sp)
10:                               /* strip k: its table (the one before's kept) */
 mov (CX_TA,a3),d0
 mov (CX_TB,a3),d1
 mov d1,(CX_TA,a3)
 mov d0,(CX_TB,a3)
 mov (CX_TA,a3),a0
 mov (4,sp),d0
 call tg_tab,[d2,d3,a2,a3],32
 mov (4,sp),d0
 mov G4_H,d1
 mul d1,d0
 add TG_BAND,d0
 mov d0,(12,sp)
 clr d0
 mov d0,(8,sp)
11:                               /* its first Bh rows, crossfaded, one a lock */
 mov (8,sp),d0
 mov (GP_BH,a2),d1
 cmp d1,d0
 bge 14f
 mov a3,a0
 call tg_lk,[d2,d3,a2,a3],20
 cmp 0,d0
 bne 90f
 mov (12,sp),d0
 mov (8,sp),d1
 add d1,d0
 call tg_tr,[],0
 mov d0,(20,sp)
 mov (CX_W,a3),a0                 /* this strip's row i (n) into W2 (W + 3072, V's room: the band is done) */
 add GW_V,a0
 mov (CX_TA,a3),a1
 mov (8,sp),d0
 mov a3,a2
 call tg_cmp,[d2,d3,a2,a3],56
 mov (CX_PAR,a3),a2
 mov (4,sp),d0
 cmp 0,d0
 bne 12f
 mov (8,sp),d0                    /* strip 0: the band going on = its row i, into W */
 call tg_tr,[],0
 mov d0,a1
 mov (CX_W,a3),a0
 clr d0
 clr d1
 mov TG_ROWB,d2
 call tg_cp,[d2,d3,a2,a3],44
 bra 13f
12:
 mov (CX_W,a3),a0                 /* the strip before going on (its row G4_H + i) into W's row */
 mov (CX_TB,a3),a1
 mov (8,sp),d0
 add G4_H,d0
 mov a3,a2
 call tg_cmp,[d2,d3,a2,a3],56
 mov (CX_PAR,a3),a2
13:
 mov (8,sp),d0
 asl2 d0
 mov (GP_WH,a2),a0
 add d0,a0
 mov (a0),d1
 mov (20,sp),a0
 mov (CX_W,a3),a1
 call tg_bl,[d2,d3,a2,a3],24
 mov a3,a0
 call tg_ul,[d2,d3,a2,a3],20
 mov (8,sp),d0
 inc d0
 mov d0,(8,sp)
 bra 11b
14:                               /* the rest, up to G4_LK rows a lock */
 mov (8,sp),d0
 cmp G4_H,d0
 bcc 17f
 mov a3,a0
 call tg_lk,[d2,d3,a2,a3],20
 cmp 0,d0
 bne 90f
 mov G4_LK,d0
 mov d0,(16,sp)
15:
 mov (12,sp),d0
 mov (8,sp),d1
 add d1,d0
 call tg_tr,[],0
 mov d0,a0
 mov (CX_TA,a3),a1
 mov (8,sp),d0
 mov a3,a2
 call tg_cmp,[d2,d3,a2,a3],56
 mov (CX_PAR,a3),a2
 mov (8,sp),d0
 inc d0
 mov d0,(8,sp)
 cmp G4_H,d0
 bcc 16f
 mov (16,sp),d0
 add -1,d0
 mov d0,(16,sp)
 bne 15b
16:
 mov a3,a0
 call tg_ul,[d2,d3,a2,a3],20
 bra 14b
17:
 mov (4,sp),d0
 inc d0
 mov d0,(4,sp)
 cmp G4_NST,d0
 bcs 10b
 clr d0                           /* the wrap: rows 0..Bh - 1 from the last strip going on */
 mov d0,(8,sp)
18:
 mov (8,sp),d0
 mov (GP_BH,a2),d1
 cmp d1,d0
 bge 19f
 mov a3,a0
 call tg_lk,[d2,d3,a2,a3],20
 cmp 0,d0
 bne 90f
 mov (CX_W,a3),a0
 mov (CX_TA,a3),a1
 mov (8,sp),d0
 add G4_H,d0
 mov a3,a2
 call tg_cmp,[d2,d3,a2,a3],56
 mov (CX_PAR,a3),a2
 mov (8,sp),d0
 call tg_tr,[],0
 mov d0,(20,sp)
 mov d0,a1                        /* the band's row i (n) into W2 */
 mov (CX_W,a3),a0
 add GW_V,a0
 clr d0
 clr d1
 mov TG_ROWB,d2
 call tg_cp,[d2,d3,a2,a3],44
 mov (8,sp),d0
 asl2 d0
 mov (GP_WH,a2),a0
 add d0,a0
 mov (a0),d1
 mov (20,sp),a0
 mov (CX_W,a3),a1
 call tg_bl,[d2,d3,a2,a3],24
 mov a3,a0
 call tg_ul,[d2,d3,a2,a3],20
 mov (8,sp),d0
 inc d0
 mov d0,(8,sp)
 bra 18b
19:
 clr d0
 ret [d2,d3,a2,a3],40
90:
 mov 1,d0
 ret [d2,d3,a2,a3],40

/* tg_bl: `call tg_bl,[d2,d3,a2,a3],24`, a0 = a tile row (cached view), a1 = W (p, the row going on; n, the new row,
 * at a1 + 3072), d1 = weights c | s << 16: out = clamp(mid + ((c (p - mid) + s (n - mid) + 128) >> 8)), mid 48 for Y
 * (even bytes), 128 for Cb / Cr (odd), computed as clamp((c p + s n + K) >> 8), K = mid 256 + 128 - mid (c + s);
 * written at a0. 4 bytes a turn, about 38 K instructions (was 58 K). Locals: (4) p's end. */
 .macro TGCL r                     /* clamp to 0..255: one compare when it is in range (speed, 2026-11-19) */
 cmp 255,\r
 bls 9f
 cmp 0,\r
 blt 8f
 mov 255,\r
 bra 9f
8:
 clr \r
9:
 .endm
 .macro TGBB q, k
 movbu (\q,a1),d0
 mul d3,d0
 movbu (TG_ROWB + \q,a1),d1
 mul d2,d1
 add d1,d0
 add \k,d0
 asr 8,d0
 TGCL d0
 movbu d0,(\q,a1)                 /* speed-1: into p's byte (read already; W is scratch here), stored below */
 .endm
tg_bl:
 mov d1,d3
 exthu d3                         /* c */
 mov d1,d2
 lsr 16,d2                        /* s */
 mov d3,d1
 add d2,d1                        /* c + s */
 mov d1,d0
 asl 4,d0
 asl 5,d1
 add d1,d0                        /* 48 (c + s) */
 mov 48 * 256 + 128,d1
 sub d0,d1
 mov d1,a3                        /* K for Y */
 mov d3,d1
 add d2,d1
 asl 7,d1                         /* 128 (c + s) */
 mov 128 * 256 + 128,d0
 sub d1,d0
 mov d0,a2                        /* K for Cb / Cr */
 mov a1,d0
 add TG_ROWB,d0
 mov d0,(4,sp)
1:
 TGBB 0, a3
 TGBB 1, a2
 TGBB 2, a3
 TGBB 3, a2
 mov (a1),d0                      /* speed-1: one word store through the window */
 mov d0,(a0)
 add 4,a1
 add 4,a0
 mov (4,sp),d0
 cmp d0,a1
 bcs 1b
 ret [d2,d3,a2,a3],24

/* tg_tr: `call tg_tr,[],0` with a3 = the context: d0 = a tile row -> d0 = its address in the cached view. Uses d1,
 * MDR. */
tg_tr:
 mov TG_ROWB,d1
 mul d1,d0
 mov (CX_VW,a3),d1
 add d1,d0
 ret [],0

/* tg_lk: `call tg_lk,[d2,d3,a2,a3],20`, a0 = the context: the tile locked and mapped (tg_op) -> CX_VW, CX_TOK; d0 =
 * 0, or 1 when not mapped (then unlocked). tg_ul: the same frame: FLUSH, UNLOCK (tg_cl). */
tg_lk:
 mov a0,a3
 mov (CX_BUS,a3),d0
 call tg_op,[d2,d3,a2,a3],20
 mov d0,(CX_TOK,a3)
 cmp 0,a0
 beq 1f
 mov a0,(CX_VW,a3)
 clr d0
 ret [d2,d3,a2,a3],20
1:
 call UNLOCK,[d2],8
 mov 1,d0
 ret [d2,d3,a2,a3],20
tg_ul:
 mov (CX_TOK,a0),d0
 call tg_cl,[d2,d3,a2,a3],20
 ret [d2,d3,a2,a3],20

/* tg_tab: `call tg_tab,[d2,d3,a2,a3],32`, a0 = a strip table, d0 = strip k: 12 entries of 16 B, block j: +0 its band
 * row at strip row 0 (sy; upside down sy + 1), +4 1 = upside down, +8 sxb its turn (bytes), +12 Dj its first byte
 * in the row. h = tg_seed(k, 3): x0 = 2 ((h & 0xffff) 768 >> 16) px, Dj = (2 x0 + 256 j) mod 3072; hb = tg_seed(k << 4
 * | j, 4): sy = 2 ((hb & 0xffff) 64 >> 16), flip = hb >> 16 & 1, sxb = 4 ((hb >> 17) 768 >> 15). Locals: (4) k, (8) j,
 * (12) Dj. */
tg_tab:
 mov a0,a2
 mov d0,(4,sp)
 mov 3,d1
 call tg_seed,[],0
 exthu d0
 mov 768,d1
 mul d1,d0
 lsr 16,d0
 asl2 d0
 mov d0,(12,sp)
 clr d0
 mov d0,(8,sp)
1:
 mov (4,sp),d0
 asl 4,d0
 mov (8,sp),d1
 or d1,d0
 mov 4,d1
 call tg_seed,[],0
 mov d0,d2
 exthu d0
 asl 6,d0
 lsr 16,d0
 add d0,d0                        /* sy */
 mov d2,d1
 lsr 16,d1
 and 1,d1                         /* upside down */
 add d1,d0
 mov d0,(a2)
 mov d1,(4,a2)
 mov d2,d0
 lsr 17,d0
 mov 768,d1
 mul d1,d0
 lsr 15,d0
 asl2 d0
 mov d0,(8,a2)
 mov (12,sp),d0
 mov d0,(12,a2)
 add 256,d0
 cmp TG_ROWB,d0
 bcs 2f
 add -TG_ROWB,d0
2:
 mov d0,(12,sp)
 add 16,a2
 mov (8,sp),d0
 inc d0
 mov d0,(8,sp)
 cmp G4_NB,d0
 bcs 1b
 ret [d2,d3,a2,a3],32

/* tg_br: `call tg_br,[d2],8`, a0 = a strip table entry, d0 = strip row i, d1 = the tile's cached view -> a0 = its
 * band row: tile row (row0 + i) & 127, upside down (row0 - i) & 127. Uses d0, d1, MDR. */
tg_br:
 mov d1,d2
 mov (4,a0),d1
 cmp 0,d1
 beq 1f
 clr d1
 sub d0,d1
 mov d1,d0
1:
 mov (a0),d1
 add d1,d0
 and TG_BAND - 1,d0
 mov TG_ROWB,d1
 mul d1,d0
 add d2,d0
 mov d0,a0
 ret [d2],8

/* tg_cmp: `call tg_cmp,[d2,d3,a2,a3],56`, a0 = the row to make (a tile row in the cached view, or W's row), a1 = a
 * strip table, a2 = the context (CX_VW: the tile's view), d0 = strip row i (G4_H.. = the strip going on).
 * Block j: its band row (tg_br) from byte Dj + sxb, 256 B to byte Dj (tg_cp); its first
 * G groups crossfaded from block j - 1 going on (tg_jn). Locals: (4) the row, (8) the entry, (12) the context, (16) i,
 * (24) j, (28) the block before's band row, (32) its sxb, (36) this block's band row. */
tg_cmp:
 mov a0,(4,sp)
 mov a2,(12,sp)
 mov d0,(16,sp)
 mov a1,(8,sp)
 mov a1,a0                        /* the block before block 0: block 11 */
 add G4_LAST,a0
 mov (CX_VW,a2),d1
 call tg_br,[d2],8
 mov a0,(28,sp)
 mov (8,sp),a0
 mov (G4_LAST + 8,a0),d0
 mov d0,(32,sp)
 clr d0
 mov d0,(24,sp)
1:
 mov (8,sp),a0
 mov (16,sp),d0
 mov (12,sp),a2
 mov (CX_VW,a2),d1
 call tg_br,[d2],8
 mov a0,(36,sp)
 mov a0,a1                        /* the block */
 mov (8,sp),a2
 mov (12,a2),d0
 mov (8,a2),d1
 add d0,d1
 cmp TG_ROWB,d1
 bcs 2f
 add -TG_ROWB,d1
2:
 mov (4,sp),a0
 mov 256,d2
 call tg_cp,[d2,d3,a2,a3],44
 mov (12,sp),a2                   /* its start, crossfaded */
 mov (CX_PAR,a2),a3
 mov (GP_G,a3),d2
 cmp 0,d2
 beq 3f
 mov (GP_WJ,a3),a2
 mov (8,sp),a3
 mov (12,a3),d0
 mov (32,sp),d1
 add d0,d1
 cmp TG_ROWB,d1
 bcs 4f
 add -TG_ROWB,d1
4:
 mov (4,sp),a0
 mov (28,sp),a1
 call tg_jn,[d2,d3,a2,a3],44
3:
 mov (36,sp),d0
 mov d0,(28,sp)
 mov (8,sp),a0
 mov (8,a0),d0
 mov d0,(32,sp)
 add 16,a0
 mov a0,(8,sp)
 mov (24,sp),d0
 inc d0
 mov d0,(24,sp)
 cmp G4_NB,d0
 bcs 1b
 ret [d2,d3,a2,a3],56

/* tg_cp: `call tg_cp,[d2,d3,a2,a3],44`, a0 = a row, d0 = its byte offset, a1 = the source row, d1 = its offset,
 * d2 = bytes: row[(d0 + b) mod 3072] = source[(d1 + b) mod 3072] for b < d2 (all multiples
 * of 4). Locals: (4) the row, (8) the source, (12) its offset, (16) left, (20) the row's offset, (24) this piece. */
tg_cp:
 mov a0,(4,sp)
 mov a1,(8,sp)
 mov d1,(12,sp)
 mov d2,(16,sp)
 mov d0,(20,sp)
1:
 mov (16,sp),d2                   /* this piece: min(left, room in the row, room in the source) */
 mov TG_ROWB,d1
 mov (20,sp),d0
 sub d0,d1
 cmp d1,d2
 bls 2f
 mov d1,d2
2:
 mov TG_ROWB,d1
 mov (12,sp),d0
 sub d0,d1
 cmp d1,d2
 bls 3f
 mov d1,d2
3:
 mov d2,(24,sp)
 mov (8,sp),a1
 add d0,a1
 mov (4,sp),a0
 mov (20,sp),d0
 add d0,a0
 mov d2,d1                        /* 16 bytes a turn, then the last 0..3 words */
 lsr 4,d1
 beq 51f
5:
 mov (a1),d0
 mov d0,(a0)
 mov (4,a1),d0
 mov d0,(4,a0)
 mov (8,a1),d0
 mov d0,(8,a0)
 mov (12,a1),d0
 mov d0,(12,a0)
 add 16,a1
 add 16,a0
 add -1,d1
 bne 5b
51:
 mov d2,d1
 and 12,d1
 beq 53f
52:
 mov (a1),d0
 inc4 a1
 mov d0,(a0)
 inc4 a0
 add -4,d1
 bne 52b
53:
 mov (20,sp),d0
 add d2,d0
 cmp TG_ROWB,d0
 bcs 7f
 add -TG_ROWB,d0
7:
 mov d0,(20,sp)
 mov (12,sp),d0
 add d2,d0
 cmp TG_ROWB,d0
 bcs 8f
 add -TG_ROWB,d0
8:
 mov d0,(12,sp)
 mov (16,sp),d0
 sub d2,d0
 mov d0,(16,sp)
 bne 1b
 ret [d2,d3,a2,a3],44

/* tg_jn: `call tg_jn,[d2,d3,a2,a3],44`, a0 = a row, d0 = its byte offset, a1 = the source row (p: the block before
 * going on), d1 = its offset (both multiples of 4), a2 = weights (c | s << 16, one a byte), d2 = groups (4 bytes).
 * Each byte: clamp(mid + ((c (p - mid) + s (n - mid) + 128) >> 8)), n = the row's byte,
 * mid 48 (even bytes: Y) / 128 (odd: Cb, Cr); offsets round the row. Locals: (4) the row, (8) the source, (12) the
 * row's offset, (16) the source's, (20) groups left. */
 .macro TGJB q, mid
 mov (a2),d1
 inc4 a2
 movbu (\q,a1),d0
 add -\mid,d0
 mov d1,d3
 exthu d3
 mul d3,d0
 movbu (\q,a0),d2
 add -\mid,d2
 lsr 16,d1
 mul d1,d2
 add d2,d0
 add \mid * 256 + 128,d0
 asr 8,d0
 TGCL d0
 movbu d0,(\q,a0)
 .endm
tg_jn:
 mov a0,(4,sp)
 mov a1,(8,sp)
 mov d0,(12,sp)
 mov d1,(16,sp)
 mov d2,(20,sp)
1:
 mov (4,sp),a0
 mov (12,sp),d0
 add d0,a0
 mov (8,sp),a1
 mov (16,sp),d0
 add d0,a1
 TGJB 0, 48
 TGJB 1, 128
 TGJB 2, 48
 TGJB 3, 128
 mov (12,sp),d0
 add 4,d0
 cmp TG_ROWB,d0
 bcs 4f
 clr d0
4:
 mov d0,(12,sp)
 mov (16,sp),d0
 add 4,d0
 cmp TG_ROWB,d0
 bcs 5f
 clr d0
5:
 mov d0,(16,sp)
 mov (20,sp),d0
 add -1,d0
 mov d0,(20,sp)
 bne 1b
 ret [d2,d3,a2,a3],44

 .balign 4
tg_g4p:                           /* a row a size (G4_PAR B): GP_KY, GP_AY, GP_KC, GP_AC, GP_TY, GP_TC, GP_BH, GP_G,
                                     GP_WH, GP_WJ, GP_KR, GP_AR, GP_HC; K = round(sigma / (73.9 sqrt(sum k^2)) 65536)
                                     over the 2-D kernel, add = (mid << 16) + 32768 - ((255 (sum k) K) >> 1)
                                     (tile_model.g4_k, g6_c); Y sigma 16, Cb 16, Cr 9 */
 .long 14189, 1369399, 10033, 5862961, 1, 2, 0, 0, 0, 0                  /* Fine: Y 1; Cb / Cr 1-1 down, 1 across */
 .long 5644, 6982156, 1
 .long 1290, -933379, 10033, 5862961, 3, 2, 4, 2, tg_wh2, tg_wj2         /* Medium: Y 1-3-1; Cb / Cr as Fine */
 .long 5644, 6982156, 1
 .long 709, -2606944, 515, 4218976, 4, 4, 6, 3, tg_wh3, tg_wj3           /* Coarse: Y 1-3-3-1; Cb / Cr 1-3-3-1 down, */
 .long 290, 6054976, 6                                                   /* 1-6-1 across */
tg_wh2:                           /* c | s << 16 = round(256 cos / sin ((i + 1) 90 / (B + 1) degrees)) (tile_model.g4_wt) */
 .hword 243, 79, 207, 150, 150, 207, 79, 243
tg_wh3:
 .hword 250, 57, 231, 111, 200, 160, 160, 200, 111, 231, 57, 250
tg_wj2:                           /* the join's bytes: Y over 2G steps, Cb / Cr over G */
 .hword 243, 79, 222, 128, 207, 150, 222, 128, 150, 207, 128, 222, 79, 243, 128, 222
tg_wj3:
 .hword 250, 57, 237, 98, 231, 111, 237, 98, 200, 160, 181, 181, 160, 200, 181, 181, 111, 231, 98, 237, 57, 250
 .hword 98, 237

.section .ext12,"ax"
/* tg_seed: `call tg_seed,[],0`, d0 = row, d1 = channel (0 Y, 1 Cb, 2 Cr) -> d0 = that row's stream seed, never 0
 * (g1..g3's tg_col took a 0 stream as "no row leaving"). Uses d0, d1 and MDR (so `ret`, not `retf`). */
tg_seed:
 asl 28,d1
 xor d1,d0
 mov 0x9e3779b9,d1
 mul d1,d0
 mov (tg_sb),d1
 xor d1,d0
 mov d0,d1
 lsr 16,d1
 xor d1,d0
 mov 0x7feb352d,d1
 mul d1,d0
 mov d0,d1
 lsr 15,d1
 xor d1,d0
 mov 0x846ca68b,d1
 mul d1,d0
 mov d0,d1
 lsr 16,d1
 xor d1,d0
 cmp 0,d0
 bne 1f
 mov 1,d0
1:
 ret [],0

/* tg_put: `call tg_put,[d2,d3,a2,a3],40`, d0 = bus address, a0 = source (cached), d1 = bytes (a multiple of 4)
 * -> d0 = 0 written / 1 not. Through hl_open (the firmware's lock and this CPU's bus window), the window's cached
 * view and FLUSH, as halation; pieces split at the window's 128 MB edges. Locals: (4) bus, (8) source, (12) left,
 * (16) token, (20) this piece. */
tg_put:
 mov d0,(4,sp)
 mov a0,(8,sp)
 mov d1,(12,sp)
1:
 mov (12,sp),d0
 cmp 0,d0
 beq 8f
 mov (4,sp),d1
 and 0x07ffffff,d1
 mov 0x08000000,d2
 sub d1,d2                        /* room before the edge */
 cmp d0,d2
 bls 2f
 mov d0,d2
2:
 mov d2,(20,sp)
 mov (4,sp),d0
 mov d2,d1
 call hl_open,[d2,d3,a2,a3],28
 mov d0,(16,sp)
 cmp 0,a0
 beq 7f
 clr d3
 mov a0,d0
 cmp 0xb8000000,d0
 bcs 3f
 add -0x40000000,d0               /* the window's cached view */
 mov d0,a0
 mov 1,d3
3:
 mov (8,sp),a1
 mov (20,sp),d1
 lsr 2,d1
4:
 mov (a1),d0
 inc4 a1
 mov d0,(a0)
 inc4 a0
 add -1,d1
 bne 4b
 cmp 0,d3
 beq 5f
 call FLUSH,[d2,d3],16
5:
 mov (16,sp),d0
 call UNLOCK,[d2],8
 mov (20,sp),d0
 mov (4,sp),d1
 add d0,d1
 mov d1,(4,sp)
 mov (8,sp),d1
 add d0,d1
 mov d1,(8,sp)
 mov (12,sp),d1
 sub d0,d1
 mov d1,(12,sp)
 bra 1b
7:
 mov (16,sp),d0
 call UNLOCK,[d2],8
 mov 1,d0
 ret [d2,d3,a2,a3],40
8:
 clr d0
 ret [d2,d3,a2,a3],40

/* ---- grain g3 (2026-11-17, owner: "try the faster grain tile method") and g4 (2026-11-19): the AV1 film-grain idea
 * (a template copied at random offsets, the joins crossfaded), with the template a band of the tile itself (128 x 1536)
 * so nothing repeats near itself; g4 copies it in 40 x 128 px blocks. Per tile ~3x fewer instructions and ~5x fewer
 * locks / FLUSHes than g2c (FLUSH is the costly part on the camera: NOTES, xb_grain gr4). research/NOTES.md "Better
 * grain g3", "Better grain g4". */

/* tg_op: `call tg_op,[d2,d3,a2,a3],20`, d0 = the tile's bus address -> a0 = the whole tile's cached view (the window's
 * 0x78.. view, or DRAM's 0x6.. alias), 0 = not mapped; d0 = the lock token for tg_cl (also when a0 = 0). */
tg_op:
 mov TG_BYTES,d1
 call hl_open,[d2,d3,a2,a3],28
 cmp 0,a0
 beq 1f
 mov a0,d1
 add -0x40000000,d1
 mov d1,a0
1:
 ret [d2,d3,a2,a3],20

/* tg_cl: `call tg_cl,[d2,d3,a2,a3],20`, d0 = tg_op's token: FLUSH (the cached view's lines out to memory), UNLOCK. */
tg_cl:
 mov d0,d2
 call FLUSH,[d2,d3],16
 mov d2,d0
 call UNLOCK,[d2],8
 ret [d2,d3,a2,a3],20

/* tg_rc: `call tg_rc,[d2,d3,a2,a3],16`, a0 = a tile row (cached view), a1 = the source row, 16 bytes a turn. */
tg_rc:
 mov TG_ROWB / 16,d2
1:
 mov (a1),d0
 mov d0,(a0)
 mov (4,a1),d0
 mov d0,(4,a0)
 mov (8,a1),d0
 mov d0,(8,a0)
 mov (12,a1),d0
 mov d0,(12,a0)
 add 16,a1
 add 16,a0
 add -1,d2
 bne 1b
 ret [d2,d3,a2,a3],16

/* tg_dup: `call tg_dup,[d2,d3,a2,a3],32`, a0 = the context, no lock held: rows 768..1535 = rows 0..767 (already out of
 * the cache), by the image processor's copy: 1.5 ms on the camera, where the CPU takes 23 ms. An error there: the CPU
 * copies, 8 rows a lock; a tile across the window's edge then fails (no grain). -> d0 = 0 done, 1 failed. Locals: (4) (8) the source's bus address, (12) the row. */
tg_dup:
 mov a0,a3
 mov (CX_BUS,a3),d0
 mov d0,(4,sp)
 clr d1
 mov d1,(8,sp)
 mov d1,(12,sp)
 add TG_HALF,d0
 mov d0,a0
 mov 0,a1
 mov TG_HALF,d0
 call ENG_CP,[d2,a2],64
 exthu d0
 cmp 0,d0
 beq 9f
1:
 mov a3,a0
 call tg_lk,[d2,d3,a2,a3],20
 cmp 0,d0
 bne 9f
2:
 mov (12,sp),d0
 call tg_tr,[],0
 mov d0,a1
 add TG_HALF,d0
 mov d0,a0
 clr d0
 clr d1
 mov TG_ROWB,d2
 call tg_cp,[d2,d3,a2,a3],44
 mov (12,sp),d0
 inc d0
 mov d0,(12,sp)
 and 7,d0
 bne 2b
 mov a3,a0
 call tg_ul,[d2,d3,a2,a3],20
 mov (12,sp),d0
 cmp 768,d0
 bcs 1b
 clr d0
9:
 ret [d2,d3,a2,a3],32

 .balign 4
tg_sb:                            /* this tile's seed */
 .long 0
tg_n:                             /* tiles made this power-on */
 .long 0
tg_nb:                            /* tiles that failed */
 .long 0
tg_ms:                            /* the last tile's time in ms (g1b; g1 logged end - start >> 10, wrong way round) */
 .long 0
tg_nf:                            /* g3: tiles made the fast way (band + strips) */
 .long 0
tg_own:                           /* set by the code block's xb_tex around TXGET: our tile's size 1..5 (+ 8: black and white, grey), 0 = stock */
 .byte 0
tg_bad:                           /* 1: the last tile was not written (the code block gives the texture no weight) */
 .byte 0
tg_w:                             /* the last tile's size */
 .byte 0
 .balign 4
tg_l1:
 .asciz "\r\ngrain-tiles: made="
tg_l2:
 .asciz " failed="
tg_l3:
 .asciz " last_size="
tg_l4:
 .asciz " last_ms="
tg_l5:
 .asciz " fast="
 .balign 4

/* ------------------------------------------------------------------ better grain g2: the Film Grain and Grain Size rows
 * Owner (2026-11-15, the mockup): Film Grain a slider Off, 1..5 (replacing Off / Low / Med / High) and a Grain Size row
 * Fine / Medium / Coarse under it; films saved with Low / Med / High become 2 / 3 / 5. Per COLOR k and so per film:
 * - slot +53 (record +51) = the old level 0 Off, 1 Low, 2 Med, 3 High, kept in step (gs_lv): older firmware, the CPU
 *   grain, LookLab and the photo code read it as before, and BUNDLES / EDITS stay in their ranges for going back;
 * - G = the curves record's spare byte (rgbcurves.inc: a slot's 8 kept bytes, the last one zero until now), live[k]
 *   +25 in cv_ram: it goes wherever COLOR k's curves go (EDITS records ed[r], the per-mode sets, the record in M), and
 *   firmware up to v0.30.3 copies it along without reading it. G = 0: the strength from the level (gs_dv: Low 2, Med 3,
 *   High 5) and Medium; else 0x80 | size << 3 | strength. gs_wr writes 0 whenever the level gives the same, so a film
 *   as built has G = 0 (and its '*' counts G != 0 as a change: ck_kset / ck_jset). */
gs_lv:                            /* strength 0..5 -> level */
 .byte 0, 1, 1, 2, 3, 3
gs_dv:                            /* level 0..3 -> strength */
 .byte 0, 2, 3, 5
 .balign 2

/* gs_ga: `call gs_ga,[d2,d3,a2],16`, a1 = a slot (P + 32 + 64k) -> a0 = &G (cv_ram live[k] +25), or 0 when there is
 * no settings block or a1 is not COLOR k's slot. Uses d0, d1, a0. */
gs_ga:
 mov 0,a0
 PVAL 9f
 mov a1,d0
 sub a2,d0
 add -32,d0
 cmp 256,d0
 bcc 9f
 btst 63,d0
 bne 9f
 lsr 6,d0                         /* k */
 mov d0,d1
 asl 4,d1
 mov d0,d2
 asl 3,d2
 add d2,d1
 add d0,d1
 add d0,d1                        /* 26 k (CV_ESZ) */
 mov cv_ram + CV_LV + 25,a0
 add d1,a0
9:
 ret [d2,d3,a2],16

/* gs_eff: `call gs_eff,[d2,d3,a2],16`, a0 = COLOR k's slot -> d0 strength 0..5 (0: the level is Off), d1 size 0 Fine,
 * 1 Medium, 2 Coarse. Uses a0, a1 (keeps a3). Also the code block's xb_tex (GS_EFF). Card grain: gs_dc, the same
 * `call gs_dc,[d2,d3,a2],16` with d2 = a level, d3 = a G (gs_def: the film as built). */
gs_eff:
 mov a0,a1
 call gs_ga,[d2,d3,a2],16
 movbu (SLOT_GRAIN,a1),d2         /* the level */
 clr d3                           /* G */
 cmp 0,a0
 beq gs_dc
 movbu (a0),d3
gs_dc:
 mov 1,d1                         /* Medium */
 btst 0x80,d3
 bne 1f
 clr d3
 bra 2f
1:
 mov d3,d1
 lsr 3,d1
 and 3,d1
 cmp 3,d1
 bcs 2f
 mov 1,d1
2:
 clr d0
 cmp 0,d2
 beq 9f                           /* Off */
 mov d3,d0
 and 7,d0
 cmp 0,d0
 beq 3f
 cmp 6,d0
 bcs 9f                           /* G's strength 1..5 */
3:
 cmp 4,d2                         /* else the level's: Low 2, Med 3, High 5 (an older 4 / 5: 5) */
 bcs 4f
 mov 3,d2
4:
 mov gs_dv,a0
 add d2,a0
 movbu (a0),d0
9:
 ret [d2,d3,a2],16

/* gs_wr: `call gs_wr,[d2,d3,a2],16`, a0 = COLOR k's slot, d0 strength 0..5, d1 size 0..2 (the callers check them):
 * slot +53 <- its level; G <- 0 when the level gives the same strength and the size is Medium, else 0x80 | size << 3 |
 * strength. Uses d0, d1, a0, a1. */
gs_wr:
 mov a0,a1
 mov d0,d2
 mov d1,d3
 mov gs_lv,a0
 add d2,a0
 movbu (a0),d0
 movbu d0,(SLOT_GRAIN,a1)
 mov gs_dv,a0
 add d0,a0
 movbu (a0),d0
 clr d1
 cmp d2,d0
 bne 1f
 cmp 1,d3
 beq 2f
1:
 mov d3,d1
 asl 3,d1
 or d2,d1
 or 0x80,d1
2:
 mov d1,d3
 call gs_ga,[d2,d3,a2],16
 cmp 0,a0
 beq 9f
 call rz_gk,[],4                  /* Halation Radius: G <- d3 with its radius bits kept (hrrow.s); card grain: frame 4,
                                     it calls ck_gst */
9:
 ret [d2,d3,a2],16

/* gs_row: `call gs_row,[d2,d3,a2,a3],40` from sl_set0, a3 class 15 (Film Grain 0..5) / 16 (Grain Size 0..2), d1 the
 * new value, d2 = P + 64k -> d1 0 stored, 1 out of range. Keeps d0, a0, a1 (s_dirty reads them) and a2. Locals (4) d0,
 * (8) a0, (12) a1, (16) the value, (20) the slot. */
gs_row:
 mov d0,(4,sp)
 mov a0,(8,sp)
 mov a1,(12,sp)
 mov d1,(16,sp)
 add 32,d2
 mov d2,(20,sp)
 mov d2,a0
 call gs_eff,[d2,d3,a2],16        /* d0 strength, d1 size now */
 cmp 15,a3
 bne 2f
 mov (16,sp),d0
 cmp 6,d0
 bcc 8f
 bra 3f
2:
 mov (16,sp),d1
 cmp 3,d1
 bcc 8f
3:
 mov (20,sp),a0
 call gs_wr,[d2,d3,a2],16
 clr d1
 bra 9f
8:
 mov 1,d1
9:
 mov (4,sp),d0
 mov (8,sp),a0
 mov (12,sp),a1
 ret [d2,d3,a2,a3],40

/* gs_def: `call gs_def,[d2,d3,a2,a3],28` (fl_isdef: the row's '*' and Reset guide), d0 = GSB + k or SZB + k, a2 = P
 * -> d0 1 when the row is as built: Film Grain = its film's level as a strength (no film: Off), Grain Size =
 * Medium; card grain: both as the film's level and its G from CURVES.BIN give them (gs_dc); else 0. Locals (4) 0 Film
 * Grain / 1 Grain Size, (8) k, (12) the film's level, then its strength | size << 3. In .ext11 (card grain: .ext12 is
 * full). */
.section .ext11,"ax"
gs_def:
 exthu d0
 clr d1
 add -GSB,d0
 cmp 4,d0
 bcs 1f
 add GSB - SZB,d0
 mov 1,d1
1:
 mov d1,(4,sp)
 mov d0,(8,sp)
 mov d0,d2
 call fl_film,[],0                /* d0 = film j, or -1 */
 clr d1                           /* no film: Off */
 cmp 0,d0
 blt 5f
 mov d0,d3
 mov (LPTR,a2),a0
 call fl_has,[],0
 clr d1
 cmp 0,d0
 beq 5f
 mov (LPTR,a2),a0
 mov d3,d0
 asl 6,d0
 add d0,a0
 movbu (32 + 51,a0),d1            /* the film's level as built (its LOOKS record +51) */
5:
 mov d1,(12,sp)
 mov (8,sp),d0
 call ck_bik,[],4                 /* card grain: the film's G (ck_zero: none) */
 movbu (24,a0),d3
 mov (12,sp),d2
 call gs_dc,[d2,d3,a2],16         /* as built: d0 strength, d1 size */
 asl 3,d1
 or d1,d0
 mov d0,(12,sp)
 mov (8,sp),d0                    /* now */
 asl 6,d0
 add 32,d0
 mov a2,a0
 add d0,a0
 call gs_eff,[d2,d3,a2],16
 asl 3,d1
 or d1,d0
 mov (12,sp),d1
 xor d1,d0
 mov 7,d1                         /* Film Grain: the strength */
 mov (4,sp),d2
 cmp 0,d2
 beq 6f
 mov 0x18,d1                      /* Grain Size: the size */
6:
 and d1,d0
 bne 8f
 mov 1,d0
 ret [d2,d3,a2,a3],28
8:
 clr d0
 ret [d2,d3,a2,a3],28
.section .ext12,"ax"

/* gs_zk: `call gs_zk,[d2],8`, d0 = k: COLOR k's G <- 0 (e_rst, the whole-profile reset: the level is 0 by then);
 * card grain: with CURVES.BIN, G follows its film's again (ck_zp's part 4, as the curves and the mix). */
gs_zk:
 mov 4,d1
 jmp ck_zx
 .balign 4
