/* The films, edits and settings in camera memory, the card files built into the firmware, and the look at the mode
 * dial's real position.
 * Entry points: ub_chk, ub_put and ub_try (check, write, write again), fopen, fread, fseek and ftell (our file
 * reads), rc_go (a dial turn's switch). */

/* ---------------------------------------------------------------- films in camera memory, step 1 (2026-11-13)
 * The user's films (LOOKS.BIN image), on-camera edits (EDITS.BIN image) and Extras settings (BUNDLES.BIN image) live in
 * a block in the unused tail of the camera's settings store M, which the camera saves itself (issue #35, design by iancw
 * in PR #36; camera probe mp1 2026-11-13: the tail is kept over battery pulls). Owner, 2026-11-13: the camera takes a
 * card's films only when it never had that set before; no copies are written to the card.
 * Block at M image + 0x3A000 (RAM 0x6295a700, uncached 0xa295a700), UB_LEN bytes:
 *   +0 'OM3U' | +4 u16 version 1 | +6 u16 length | +8 CRC-32 of 16.. | +12 generation (+1 per write) | +16 seen-ring
 *   index | +20 0 | +24 16 x u32 seen identities (CRC-32 of a LOOKS image's bytes 32..: records and names) |
 *   +UB_LK LOOKS.BIN image | +UB_ED EDITS.BIN image | +UB_BN BUNDLES.BIN image.
 * Load (first gated half-press, sd_load): block valid -> the Extras and edits from it; the films from it, unless the
 * card's LOOKS.BIN is valid and its identity is not in the ring (new films: taken, with the camera's selection, the
 * camera's edits kept: changes of a film whose record changed drop by their own check). No valid block -> the card's
 * files as before, written into the block at once (migration). Save (ed_trig, a half-press after edits): the block
 * instead of BUNDLES / EDITS / LOOKS on the card. A write builds the block in ub_stg, then, with dispatch held (LOCK),
 * copies it into M (cached and uncached) and sets the changed byte 0xa32bfb32, only while the camera's save of M is not
 * running (its busy byte 0xa32a9904, set by 0x60063d73 before the checksum, cleared when the flash write is done);
 * else, or while the other task writes (ub_run), ub_pend and again at the next shutter event (ub_try). The camera
 * saves M at the return to shooting after a menu and at power-off (om-emu S-NVRAM + S-SHUTDOWN, 2026-11-13). We
 * never write flash.
 * Frames: a function that calls another keeps (0,sp) free for the call's return address (f2: ub_chk / ub_bun / ub_put
 * were 16 with four registers saved, so each call overwrote a saved register; harmless for their callers in f1). */
.section .ext12,"ax"
 .set UB_C, 0x6295a700             /* M image 0x62920700 + 0x3A000 */
 .set CV_STU, 0xa0fe3000           /* rgb-curves 2b: the curves record's buffers for ub_wr / ss_wr (rgbcurves.inc CW_SU / */
 .set CV_STS, 0xa0fe4000           /* CW_SS in its work area; checked there) */
 .set UB_U, 0xa295a700
 .set UB_DIRTY, 0xa32bfb32
 .set UB_BUSY, 0xa32a9904
 .set UB_MAGIC, 0x55334d4f         /* "OM3U" */
 .set UB_PFL, 1632                 /* PF_LEN, FILE_LEN, HDR_LEN, CRC_TAIL (editor.ld) as numbers for .set / .space */
 .set UB_FL, 544
 .set UB_HDR, 32
 .set UB_CT, 524
 .set UB_LK, 88
 .set UB_ED, UB_LK + UB_PFL
 .set UB_BN, UB_ED + TW_LEN
 .set UB_LEN, UB_BN + UB_FL

ub_cpy:                           /* `call ub_cpy,[],0`: d1 bytes (a multiple of 4, > 0) from a1 to a0; uses d0, d1, a0, a1 */
 mov (a1),d0
 mov d0,(a0)
 add 4,a1
 add 4,a0
 add -4,d1
 bne ub_cpy
 ret [],0

ub_zero:                          /* `call ub_zero,[],0`: d1 bytes (a multiple of 4, > 0) at a0 <- 0; uses d0, d1, a0 */
 clr d0
1:
 mov d0,(a0)
 add 4,a0
 add -4,d1
 bne 1b
 ret [],0

ub_id:                            /* `call ub_id,[d2,d3],12`: a0 = a LOOKS image -> d0 = its films' identity (CRC-32 of 32..) */
 add 32,a0
 mov -1,d0
 mov UB_PFL - 32,d1
 call sd_crc,[d2,d3],12
 not d0
 ret [d2,d3],12

ub_chk:                           /* `call ub_chk,[d2,d3,a2,a3],20` -> d0 = ub_ok; the block is checked once per power-on */
 movbu (ub_st),d0
 cmp 0,d0
 bne 9f
 mov 1,d0
 movbu d0,(ub_st)
 mov UB_C,a3
 mov (a3),d0
 cmp UB_MAGIC,d0
 bne 9f
 movhu (4,a3),d0
 cmp 1,d0
 bne 9f
 movhu (6,a3),d0
 cmp UB_LEN,d0
 bne 9f
 mov -1,d0
 mov a3,a0
 add 16,a0
 mov UB_LEN - 16,d1
 call sd_crc,[d2,d3],12
 not d0
 mov (8,a3),d1
 cmp d1,d0
 bne 9f
 mov (12,a3),d0
 mov d0,(ub_gen0)
 mov d0,(ub_gen)
 mov 1,d0
 movbu d0,(ub_ok)
 movbu d0,(ub_ok0)
9:
 movbu (ub_ok),d0
 ret [d2,d3,a2,a3],20

ub_bun:                           /* `call ub_bun,[d2,d3,a2,a3],20` from sd_load before P is published, a2 = P */
 call ub_chk,[d2,d3,a2,a3],20
 cmp 0,d0
 beq 9f
 mov a2,a0
 mov UB_C + UB_BN,a1
 mov UB_FL,d1
 call ub_cpy,[],0
9:
 ret [d2,d3,a2,a3],20

ub_pfl:                           /* `call ub_pfl,[d2,d3,a2,a3],28` from sd_load, a2 = P.
                                   * Local (8) buffer. With the block (above). */
 clr d0
 mov d0,(TTAB,a2)
 mov d0,(TORG,a2)
 mov d0,(STC,a2)
 mov d0,(SATB,a2)
 mov d0,(LVB,a2)
 movbu d0,(ub_new)
 movbu d0,(ub_cv)                 /* the card's LOOKS.BIN: 0 none, 1 valid, 2 there but not valid */
 mov 3,d0
 movbu d0,(ub_src)
 mov UB_PFL + FL_SB,d0
 call malloc,[],4
 cmp 0,a0
 bne 1f
 jmp 99f
1:
 mov a0,(8,sp)
 call ub_rd,[d2,d3,a2,a3],28
 call ub_chk,[d2,d3,a2,a3],20
 cmp 0,d0
 beq 30f
 movbu (ub_cv),d0                 /* a valid block: the card's films only when the camera never had them */
 cmp 1,d0
 bne 20f
 mov (8,sp),a0
 call ub_kn,[d2,d3],12
 cmp 0,d0
 bne 20f                          /* had them: the camera's films */
 mov 1,d0                         /* new films: taken, with the camera's selection */
 movbu d0,(ub_src)
 movbu d0,(ub_new)
 mov (8,sp),a0
 mov (UB_C + UB_LK + 16),d0
 mov d0,(16,a0)
 mov (8,sp),a1                    /* #86: which films changed (newfilms.s) */
 call nf_blk,[d2,d3,a2,a3],20
 bra 40f
20:
 mov (8,sp),a0
 mov UB_C + UB_LK,a1
 mov UB_PFL,d1
 call ub_cpy,[],0
 clr d0
 movbu d0,(ub_src)
 bra 40f
30:
 movbu (ub_cv),d0                 /* no block: the card's films as before, then kept in the camera */
 cmp 1,d0
 bne 31f
 mov 2,d0
 movbu d0,(ub_src)
 mov 1,d0
 movbu d0,(ub_new)
 bra 40f
31:
 cmp 2,d0
 beq 98f                          /* a file that fails the check and no block: no bank */
 mov (8,sp),a0                    /* no file and no block: a neutral bank (not written into the block) */
 mov UB_PFL,d1
 call ub_zero,[],0
 mov (8,sp),a0
 mov PFMAGIC,d0
 mov d0,(a0)
 mov UB_PFL,d0
 mov d0,(4,a0)
 mov 1,d0
 movhu d0,(12,a0)
 mov 20,d0
 movhu d0,(14,a0)
40:
 mov (8,sp),a0                    /* the selection -> P+LIDX */
 clr d2
41:
 mov a0,a1
 add d2,a1
 movbu (16,a1),d0
 mov a2,a1
 add d2,a1
 movbu d0,(LIDX,a1)
 inc d2
 cmp 4,d2
 bne 41b
 mov (8,sp),d0
 mov d0,(LPTR,a2)                 /* published last */
 call fl_mk2,[d2,d3,a2,a3],80     /* film pictures, TONES.BIN, the card's EDITS.BIN */
 movbu (ub_ok),d0                 /* a valid block: the camera's edits instead */
 cmp 0,d0
 beq 42f
 mov (TORG,a2),a0
 cmp 0,a0
 beq 42f
 add TWO,a0
 mov UB_C + UB_ED,a1
 mov TW_LEN,d1
 call ub_cpy,[],0
42:
 call cv_load,[d2,d3,a2,a3],20    /* rgb-curves: the curves record, with this block only */
 movbu (ub_new),d0                /* new or first films: into the block now */
 cmp 0,d0
 beq 99f
 call ub_put,[d2,d3,a2,a3],20
 bra 99f
98:
 mov (8,sp),a0
 call free,[],4
99:
 ret [d2,d3,a2,a3],28

ub_rd:                            /* `call ub_rd,[d2,d3,a2,a3],28`, a0 = a buffer of UB_PFL: the card's LOOKS.BIN into it
                                   * -> ub_cv (0 on entry). Locals (4) handle, (8) buffer. */
 mov a0,(8,sp)
 call pf_open,[],4
 cmp 0,a0
 beq 9f
 mov a0,(4,sp)
 mov 2,d0
 movbu d0,(ub_cv)
 mov (8,sp),a0
 mov 1,d0
 mov UB_PFL,d1
 mov (4,sp),a1
 call fread,[d2,d3,a2,a3],24
 mov d0,d2
 mov (4,sp),a0
 call fclose,[d2,a2,a3],16
 cmp UB_PFL,d2
 bne 9f
 mov (8,sp),a0
 mov UB_PFL,d3
 call pf_check,[d2,d3,a2,a3],20
 cmp 0,d0
 bne 9f
 mov 1,d0
 movbu d0,(ub_cv)
9:
 ret [d2,d3,a2,a3],28

ub_kn:                            /* `call ub_kn,[d2,d3],12`, a0 = a LOOKS image -> d0 1 when its films are the ones the
                                   * camera has now (the block's LOOKS image), else 0. Stores ub_cid. Owner, 2026-12-01
                                   * ("lets change the rule"): a card's set is taken whenever it differs from the films in
                                   * use, so swapping cards swaps films; before, any set in the block's ring of the last
                                   * 16 was ignored. */
 call ub_id,[d2,d3],12
 mov d0,(ub_cid)
 mov UB_C + UB_LK,a0
 call ub_id,[d2,d3],12
 mov (ub_cid),d1
 cmp d1,d0
 beq 2f
 clr d0
 ret [d2,d3],12
2:
 mov 1,d0
 ret [d2,d3],12

ub_put:                           /* `call ub_put,[d2,d3,a2,a3],20`, a2 = P: films, edits and Extras now -> the block
                                   * -> d0 1 written, 0 not (no films loaded; or the camera saving M, or a write
                                   * already running in another task: ub_pend). ed_trig (HLS_EVENT task) and pm_save
                                   * (GUI task) both build the block in ub_stg, so one at a time (ub_run). */
 clr d0
 call LOCK,[d2],8
 mov d0,d3
 movbu (ub_run),d0
 mov d0,a3
 mov 1,d0
 movbu d0,(ub_run)
 mov d3,d0
 call UNLOCK,[d2],8
 mov a3,d0
 cmp 0,d0
 bne 8f
 call ub_wr,[d2,d3,a2,a3],20
 clr d1
 movbu d1,(ub_run)
 ret [d2,d3,a2,a3],20
8:
 mov 1,d0
 movbu d0,(ub_pend)
 clr d0
 ret [d2,d3,a2,a3],20

ub_wr:                            /* ub_put's write, with ub_run held */
 mov (LPTR,a2),a3
 cmp 0,a3
 bne 1f
 clr d0
 ret [d2,d3,a2,a3],20
1:
 clr d2                           /* LOOKS: the selection bytes and the CRC */
2:
 mov a2,a0
 add d2,a0
 movbu (LIDX,a0),d0
 extb d0
 cmp 1,d0
 blt 3f
 cmp 5,d0
 ble 4f
3:
 clr d0
4:
 mov a3,a0
 add d2,a0
 movbu d0,(16,a0)
 inc d2
 cmp 4,d2
 bne 2b
 mov -1,d0
 mov a3,a0
 add 12,a0
 mov UB_PFL - 12,d1
 call sd_crc,[d2,d3],12
 not d0
 mov d0,(8,a3)
 mov ub_stg + UB_LK,a0
 mov a3,a1
 mov UB_PFL,d1
 call ub_cpy,[],0
 mov (TORG,a2),a3                 /* EDITS: header and CRC */
 cmp 0,a3
 beq 6f
 add TWO,a3
 clr d0
 movbu d0,(TW_LEN,a3)
 mov TWMAGIC,d0
 mov d0,(a3)
 mov TW_LEN,d0
 mov d0,(4,a3)
 mov -1,d0
 mov a3,a0
 add 12,a0
 mov TW_LEN - 12,d1
 call sd_crc,[d2,d3],12
 not d0
 mov d0,(8,a3)
 mov ub_stg + UB_ED,a0
 mov a3,a1
 mov TW_LEN,d1
 call ub_cpy,[],0
 bra 8f
6:
 mov ub_stg + UB_ED,a0            /* no film block: the camera's edits as they were, or none */
 mov TW_LEN,d1
 movbu (ub_ok),d0
 cmp 0,d0
 beq 7f
 mov UB_C + UB_ED,a1
 call ub_cpy,[],0
 bra 8f
7:
 call ub_zero,[],0
8:
 mov ub_stg + UB_BN,a0            /* Extras: P[0..543], slots in range, header CRC */
 mov a2,a1
 mov UB_FL,d1
 call ub_cpy,[],0
 mov ub_stg + UB_BN + UB_HDR,a0
 call sd_san,[d2,d3],12
 mov -1,d0
 mov ub_stg + UB_BN,a0
 mov 16,d1
 call sd_crc,[d2,d3],12
 mov ub_stg + UB_BN + 20,a0
 mov UB_CT,d1
 call sd_crc,[d2,d3],12
 not d0
 mov d0,(ub_stg + UB_BN + 16)
 mov ub_stg + 16,a0               /* the seen ring and generation: the block's, or new */
 mov 72,d1
 movbu (ub_ok),d0
 cmp 0,d0
 beq 9f
 mov UB_C + 16,a1
 call ub_cpy,[],0
 mov (UB_C + 12),d0
 bra 10f
9:
 call ub_zero,[],0
 clr d0
10:
 inc d0
 mov d0,(ub_stg + 12)
 mov ub_stg + UB_LK,a0            /* these films' identity into the ring (once) */
 call ub_id,[d2,d3],12
 mov d0,d2
 mov ub_stg + 24,a0
 mov 16,d1
11:
 mov (a0),d0
 cmp d2,d0
 beq 12f
 add 4,a0
 add -1,d1
 bne 11b
 mov (ub_stg + 16),d0
 mov d0,d1
 and 15,d1
 asl2 d1
 mov ub_stg + 24,a0
 add d1,a0
 mov d2,(a0)
 inc d0
 mov d0,(ub_stg + 16)
12:
 mov UB_MAGIC,d0                  /* header and CRC */
 mov d0,(ub_stg)
 mov 1,d0
 movhu d0,(ub_stg + 4)
 mov UB_LEN,d0
 movhu d0,(ub_stg + 6)
 clr d0
 mov d0,(ub_stg + 20)
 mov -1,d0
 mov ub_stg + 16,a0
 mov UB_LEN - 16,d1
 call sd_crc,[d2,d3],12
 not d0
 mov d0,(ub_stg + 8)
 mov (ub_stg + 12),d0             /* rgb-curves: the curves record goes with this block (packed here, before LOCK) */
 mov CV_STU,a0
 call cv_hdr,[d2,d3,a2,a3],20
 clr d0                           /* into M with dispatch held, only while the camera is not saving it */
 call LOCK,[d2],8
 mov d0,d3
 movbu (UB_BUSY),d0
 cmp 0,d0
 bne 20f
 mov UB_C,a0
 mov ub_stg,a1
 mov UB_LEN,d1
 call ub_cpy,[],0
 mov UB_U,a0
 mov ub_stg,a1
 mov UB_LEN,d1
 call ub_cpy,[],0
 mov CV_STU,a1                    /* rgb-curves 2b: only a copy with interrupts off */
 call cv_put,[d2],8
 mov 1,d0
 movbu d0,(UB_DIRTY)              /* M changed: the camera saves it at the next return to shooting or power-off */
 mov d3,d0
 call UNLOCK,[d2],8
 mov 1,d0
 movbu d0,(ub_ok)
 clr d0
 movbu d0,(ub_pend)
 mov (ub_stg + 12),d0
 mov d0,(ub_gen)
 mov (ub_nw),d0
 inc d0
 mov d0,(ub_nw)
 mov 1,d0
 ret [d2,d3,a2,a3],20
20:
 mov d3,d0
 call UNLOCK,[d2],8
 mov 1,d0
 movbu d0,(ub_pend)
 clr d0
 ret [d2,d3,a2,a3],20

pm_save:                          /* `call pm_save,[d2,d3,a2,a3],24` from gx_map leaving Picture Mode (GUI task):
                                   * edits not saved yet -> the block in M now, so a power-off without a half-press
                                   * keeps them (the camera saves M at the return to shooting and at power-off) */
 PVAL 9f
 clr d0
 call LOCK,[d2],8
 mov d0,d3
 movbu (DIRTY,a2),d0
 mov d0,a3
 clr d0
 movbu d0,(DIRTY,a2)              /* taken here; ed_trig reads it unlocked, so at worst both save (harmless) */
 mov d3,d0
 call UNLOCK,[d2],8
 mov a3,d0
 cmp 1,d0
 bne 9f
 call ub_put,[d2,d3,a2,a3],20
 cmp 0,d0
 bne 8f
 mov 1,d0                         /* not written (held back, or the other task's write): ed_trig tries again */
 movbu d0,(DIRTY,a2)
 bra 9f
8:
 call ss_pm,[d2,d3,a2,a3],20      /* per-mode settings p1: the set's copy too */
9:
 ret [d2,d3,a2,a3],24

ub_save:                          /* `call ub_save,[d2,d3,a2,a3],24` from ed_trig (owner,
                                   * 2026-11-13: no card copies), a2 = P -> d0 status 1 */
 call ub_put,[d2,d3,a2,a3],20
 mov (XPTR,a2),a1                 /* code block +72 after each half-press save */
 cmp 0,a1
 beq 7f
 add 72,a1
 calls (a1)
7:
 mov 1,d0
 ret [d2,d3,a2,a3],24

ub_try:                           /* `call ub_try,[d2,d3,a2,a3],36` from lg_pr after ed_trig: a held-back write again,
                                   * with ed_trig's gate (card mounted, HLS_EVENT task, shooting state) */
 movbu (ub_pend),d0
 cmp 0,d0
 beq 9f
 PVAL 9f
 call hl_ok,[a2],16
 cmp 0,d0
 bne 9f
 call ub_put,[d2,d3,a2,a3],20
9:
 ret [d2,d3,a2,a3],36


 .balign 4
ub_cid:
 .long 0
ub_gen0:
 .long 0
ub_gen:
 .long 0
ub_nw:
 .long 0
ub_st:
 .byte 0
ub_ok:
 .byte 0
ub_ok0:
 .byte 0
ub_cv:
 .byte 0
ub_src:
 .byte 3
ub_new:
 .byte 0
ub_pend:
 .byte 0
ub_run:
 .byte 0
 .balign 4
ub_stg:
 .space UB_LEN

 .balign 4


/* ---------------------------------------------------------------- films in camera memory, step 2 (2026-11-13)
 * GUIDES.BIN (guide pictures and the code block), LABELS.BIN and TONES.BIN are built into the firmware: build.py puts
 * them in the GX4-proven reserve after ext12 (0x60f99800.., camera-tested 2026-11-12) and raises the loader's end word
 * to cover them; bf_tab holds their addresses and sizes. Every fopen / fread / fseek / ftell / fclose of ours (and of
 * the code block: build.py links it to these) goes through the wrappers below: a read of one of the three names gets a
 * handle on the built-in copy, anything else goes to the camera's own functions (OS_*, editor.ld). So a card without
 * OM3MOD works in full, and the card's copies of these files are never read. Handles: a pool of VF_SLOTS
 * {in use, address, size, position} in ext12 RAM (taken with dispatch held). */
.section .ext12,"ax"
 .set VF_N, 3
 .set VF_SLOTS, 4
 .macro VFCHK reg, notours        /* \reg not one of our handles -> \notours (flags only) */
 cmp bf_pool,\reg
 bcs \notours
 cmp bf_pool + 16 * VF_SLOTS,\reg
 bcc \notours
 .endm

fopen:                            /* `call fopen,[],4`: a0 path, a1 mode -> a0 handle or 0 */
 call vf_find,[d2,d3,a2,a3],16
 cmp 0,d0
 blt 1f
 call vf_new,[d2,d3,a2,a3],20
 ret [],4
1:
 movbu (el_nc),d0                 /* L1: the early load takes nothing from the card */
 cmp 0,d0
 beq 2f
 mov 0,a0
 ret [],4
2:
 call fs_open,[d2,d3,a2,a3],64    /* a part of FILMS.BIN, else the card's own file (filmsfile.s) */
 ret [],4

vf_find:                          /* `call vf_find,[d2,d3,a2,a3],16`: a0 path, a1 mode -> d0 = the bf_tab row of a read
                                   * of a built-in file, else -1; keeps a0, a1 */
 mov a0,a2
 mov a1,a3
 mov -1,d3
 movbu (a3),d0
 cmp 114,d0                       /* 'r' */
 bne 9f
 clr d2
1:
 mov d2,d0
 mov d0,d1
 asl 3,d0
 asl2 d1
 add d1,d0
 mov bf_tab,a0
 add d0,a0
 mov (8,a0),d0                    /* not built in (size 0): the card */
 cmp 0,d0
 beq 3f
 mov (a0),a0
 mov a2,a1
2:
 movbu (a0),d0
 movbu (a1),d1
 cmp d0,d1
 bne 3f
 cmp 0,d0
 beq 8f
 inc a0
 inc a1
 bra 2b
3:
 inc d2
 cmp VF_N,d2
 bne 1b
 bra 9f
8:
 mov d2,d3
9:
 mov d3,d0
 mov a2,a0
 mov a3,a1
 ret [d2,d3,a2,a3],16

vf_new:                           /* `call vf_new,[d2,d3,a2,a3],20`: d0 = bf_tab row -> a0 = a handle on it, 0 if none free */
 mov d0,d2
 clr d0
 call LOCK,[d2],8
 mov d0,d3
 mov bf_pool,a2
 mov VF_SLOTS,d1
1:
 mov (a2),d0
 cmp 0,d0
 beq 2f
 add 16,a2
 add -1,d1
 bne 1b
 mov 0,a2
 bra 3f
2:
 mov 1,d0
 mov d0,(a2)
3:
 mov d3,d0
 call UNLOCK,[d2],8
 cmp 0,a2
 beq 9f
 mov d2,d0
 mov d0,d1
 asl 3,d0
 asl2 d1
 add d1,d0
 mov bf_tab,a0
 add d0,a0
 mov (4,a0),d0
 mov d0,(4,a2)
 mov (8,a0),d0
 mov d0,(8,a2)
 clr d0
 mov d0,(12,a2)
9:
 mov a2,a0
 ret [d2,d3,a2,a3],20

fread:                            /* `call fread,[d2,d3,a2,a3],24`: a0 buffer, d0 item size, d1 count, a1 handle -> d0 items */
 VFCHK a1, 1f
 mov (a1),d2                      /* a part of FILMS.BIN (filmsfile.s) */
 cmp 1,d2
 beq 0f
 jmp fs_read
0:
 mov d0,d2
 mov d1,d3
 clr d0
 cmp 0,d2
 beq 8f
2:
 cmp 0,d3                         /* bytes wanted = size x count */
 beq 3f
 add d2,d0
 add -1,d3
 bra 2b
3:
 mov (8,a1),d3                    /* bytes left = size - position */
 mov (12,a1),d1
 sub d1,d3
 cmp d3,d0
 bls 4f
 mov d3,d0
4:
 mov d0,d3                        /* d3 = bytes to copy */
 mov (4,a1),a2
 add d1,a2
 cmp 0,d0
 beq 6f
5:
 movbu (a2),d1
 movbu d1,(a0)
 inc a2
 inc a0
 add -1,d0
 bne 5b
6:
 mov (12,a1),d1
 add d3,d1
 mov d1,(12,a1)
 mov d3,d0                        /* items = bytes / size */
 cmp 1,d2
 beq 8f
 clr d1
7:
 cmp d2,d0
 bcs 71f
 sub d2,d0
 inc d1
 bra 7b
71:
 mov d1,d0
8:
 ret [d2,d3,a2,a3],24
1:
 call OS_FREAD,[d2,d3,a2,a3],24
 ret [d2,d3,a2,a3],24

fseek:                            /* `call fseek,[d2,d3,a2,a3],20`: a0 handle, d0 offset, d1 whence (0 here, 1 end, 2 start) -> d0 0 */
 VFCHK a0, 1f
 cmp 2,d1
 beq 3f
 cmp 1,d1
 bne 2f
 mov (8,a0),d1
 add d1,d0
 bra 3f
2:
 mov (12,a0),d1
 add d1,d0
3:
 cmp 0,d0
 blt 4f
 mov (8,a0),d1
 cmp d1,d0
 bgt 4f
 mov d0,(12,a0)
 clr d0
 ret [d2,d3,a2,a3],20
4:
 mov -1,d0
 ret [d2,d3,a2,a3],20
1:
 call OS_FSEEK,[d2,d3,a2,a3],20
 ret [d2,d3,a2,a3],20

/* ftell / fclose in .ext13 (section 6, as .ext12, which is full: Film Rolls with #105's crop fix ran it 16 B over). */
.section .ext13,"ax"
ftell:                            /* `call ftell,[d2,a2,a3],16`: a0 handle -> d0 position */
 VFCHK a0, 1f
 mov (12,a0),d0
 ret [d2,a2,a3],16
1:
 call OS_FTELL,[d2,a2,a3],16
 ret [d2,a2,a3],16

/* fclose: in filmsfile.s (ext12) */
.section .ext12,"ax"

 .balign 4
bf_tab:                           /* {name, address, size} x VF_N; address and size: build.py (0 = not built in) */
 .long lg_f0, 0, 0                /* GUIDES.BIN */
 .long lg_f1, 0, 0                /* LABELS.BIN */
 .long lg_f2, 0, 0                /* TONES.BIN */
bf_pool:
 .space 16 * VF_SLOTS

pr_nmd:                           /* v0.29.1 (#38): jmp from pr_gate (its frame) when no medium is mounted. With a valid
                                   * block the films come from the camera's memory: load now, so a camera with no card
                                   * gets its films too (v0.29 waited for a card for ever). A card's new LOOKS.BIN, if
                                   * its card was not mounted yet at this shutter event, is then taken at the next
                                   * power-on. No block: wait for a card as before. */
 call ub_chk,[d2,d3,a2,a3],20
 cmp 0,d0
 beq 1f
 jmp pr_go
1:
 jmp pr_gout

/* ---- Films and the shooting mode (v0.30-dev k1, #41). Turning the mode dial (P / A / S / M / B / C1..C5) makes the
 * camera swap COLOR 1..4's own settings (saturation, contrast, tone and the rest of a film's 18 camera settings) for
 * that mode's saved ones in one block, past the settings manager (om-emu: P -> C2 gave COLOR 3 +4 saturation on every
 * colour, C2's own; back to P restored P's). Our film choice (P+LIDX) does not change, so the camera then shot the film
 * mixed with those settings, and the next film switch captured them into the film being left (its '*'). sx_set notes a
 * shooting-mode write (id 162) while the films are in; at the next GUI event rc_go puts each COLOR's film (its saved
 * changes when valid, else as built: fl_sw's own choice) back with pf_put1, through the manager with its own handle,
 * as a film pick does. Nothing is captured and nothing is marked to save. COLOR k on its own settings: left as the
 * mode has them (stock). */
rc_go:                            /* `call rc_go,[d2,d3,a2,a3],24` from sx_set's 1440 (k4) or gx_map (GUI task) */
 clr d0
 movbu d0,(rc_pend)
 clr d0                           /* k4: one at a time (two tasks may get here); a busy one is retried by gx_map */
 call LOCK,[d2],8
 mov d0,d3
 movbu (rc_busy),d0
 cmp 0,d0
 beq 02f
 mov d3,d0
 call UNLOCK,[d2],8
 mov 1,d0
 movbu d0,(rc_pend)
 ret [d2,d3,a2,a3],24
02:
 mov 1,d0
 movbu d0,(rc_busy)
 mov d3,d0
 call UNLOCK,[d2],8
 mov (rc_in),d0
 cmp 0,d0
 beq 9f                           /* no manager handle seen yet */
 call ss_photo,[],0
 cmp 0,d0
 beq 9f                           /* video / S&Q: no film work. Films are photo only, and the camera's settings written
                                   * while video live view starts freeze its image (#53); the next photo look does it */
 movbu (cm_init),d0
 cmp 0,d0
 beq 03f                          /* the first look: the dial stands for the code still 0 after a power-on */
 call cm_gnow,[],0
 movbu (cm_code),d0
 cmp 0xc0,d0
 bcs 03f
 mov 1,d0                         /* a live dial turn: the dial has moved and the camera's code has not. The camera
                                   * still holds the old mode's settings, so wait for the real code (gx_map, #54) */
 movbu d0,(rc_pend)
 movbu (rc_fb),d1                 /* #173: after a first look on the dial, the films shown are the mode's: no hold */
 cmp 0,d1
 bne 91f
 movbu d0,(lv_hold)               /* #54: the label shows no picture until then */
 bra 91f
03:
 PVAL 9f
 mov (LPTR,a2),d0
 cmp 0,d0
 beq 9f
 mov (TORG,a2),d0
 cmp 0,d0
 beq 9f
 movbu (cm_pend),d0
 cmp 0,d0
 beq 01f
 call cm_wr,[d2,d3,a2,a3],20      /* k2: a held-back record write */
01:
 call ss_pre,[d2,d3,a2,a3],24     /* p1: per-mode settings, before the films switch */
 call cm_go,[d2,d3,a2,a3],24      /* k2: the custom mode's films (film saved with Assign), a2 = P */
 call pi_fix,[d2,d3,a2,a3],24     /* Film ISO: the active film's own ISO after a mode change (isocard.s) */
 call nf_post,[d2,d3,a2,a3],28    /* p1: ss_post, the set's own rows; ss_mask = the COLORs still put back; #86: and
                                     the COLORs on films a new set changed (newfilms.s) */
 clr d2
 movbu d2,(rc_wbm)
1:
 mov 1,d0                         /* p1: only the COLORs ss_post left to put back */
 asl d2,d0
 movbu (ss_mask),d1
 and d1,d0
 beq 2f
 mov a2,a0
 add d2,a0
 movbu (LIDX,a0),d3
 extb d3
 cmp 1,d3
 blt 2f
 cmp 5,d3
 bgt 2f                           /* COLOR k on its own settings: as the mode has them */
 call rc_put,[d2,d3,a2,a3],40
 mov (rc_n),d0
 inc d0
 mov d0,(rc_n)
 mov 1,d0                         /* #174: and its WB, if the camera is on it (below) */
 asl d2,d0
 movbu (rc_wbm),d1
 or d1,d0
 movbu d0,(rc_wbm)
2:
 inc d2
 cmp 4,d2
 bcs 1b
 movbu (rc_wbm),d0                /* #174: a custom mode's own WB (saved with it, before Caduceus say) came with the
                                   * camera's recall too; the film on screen gets its own back (fw_apply), as at a film
                                   * pick. Before: the film ran with the mode's WB, showed a '*', and the next pick
                                   * saved that WB into it (fw_keep). Only the COLORs put back above. */
 cmp 0,d0
 beq 3f
 call fw_nf,[d2,d3,a2,a3],24
3:
 clr d0
 movbu d0,(rc_ab)
 call ss_wr,[d2,d3,a2,a3],20      /* p1 */
 movbu (cm_code),d0               /* #173: a first look on the dial's position (a power-on: the camera's code still
                                   * 0) came before the camera recalled the mode's own settings, so a custom mode's
                                   * saved COLOR values (from before Caduceus, say) land on top of the films after it.
                                   * Look again once the real code is there (gx_map), as a new entry into the set: an
                                   * untrusted custom mode gets its films put back then (ss_post). Same group, so cm_go
                                   * switches nothing. Trusted sets (P group, a custom mode with films of ours): the
                                   * camera's values are their films', so no second look (it would read their kept rows
                                   * over newer changes). */
 clr d1
 cmp 0xc0,d0
 bcs 04f
 movbu (cm_grp),d0
 cmp 5,d0
 bcc 04f
 call ss_trust,[],0
 clr d1
 cmp 0,d0
 bne 04f
 mov 1,d1
 movbu d1,(rc_pend)
 mov 0xff,d0
 movbu d0,(ss_cur)
04:
 movbu d1,(rc_fb)
9:
 call lv_end,[],4                 /* #54: every way out but the wait: the label back, redrawn */
91:
 clr d0
 movbu d0,(rc_busy)
 ret [d2,d3,a2,a3],24

rc_put:                           /* `call rc_put,[d2,d3,a2,a3],40`, a2 = P, d2 = k, d3 = look 1..5: COLOR k's 18
                                   * camera settings (pf_ids) <- that film (its saved changes when valid, else as built:
                                   * fl_sw's choice), each only when the camera's value differs (a P <-> A turn writes
                                   * nothing). Our slot is not touched (the camera's swap leaves it alone). Locals
                                   * (4) k, (8) the record, (12) i, (16) id, (20) the film's value (frame 40: the four
                                   * saved registers sit above them, at (24..39)). */
 mov d2,(4,sp)
 call rc_rec,[d2,d3,a2],20       /* p1: the record choice moved to rc_rec */
 mov a3,(8,sp)
 clr d0
 mov d0,(12,sp)
1:
 mov (12,sp),d3
 mov pf_ids,a0
 mov d3,d0
 asl2 d0
 add d0,a0
 movbu (2,a0),d1
 mov (4,sp),d2
 mul d2,d1
 movhu (a0),d0
 add d1,d0                        /* id */
 mov d0,(16,sp)
 movbu (3,a0),d2                  /* record offset */
 mov (8,sp),a1
 movbu (d2,a1),d1
 extb d1
 mov d1,(20,sp)
 call sget,[],4                   /* d0 = the camera's value now (keeps d2, d3, a2, a3) */
 mov (20,sp),d1
 cmp d1,d0
 beq 2f
 mov (16,sp),d0
 mov (rc_in),a0                   /* the manager's handle and mode 0, as every write the camera makes (om-emu) */
 mov 0,a1
 call manager,[d2,d3,a2,a3],68
 mov (rc_w),d0
 inc d0
 mov d0,(rc_w)
2:
 mov (12,sp),d3
 inc d3
 mov d3,(12,sp)
 cmp 18,d3
 bcs 1b
 ret [d2,d3,a2,a3],40

 .balign 4
rc_in:
 .long 0
rc_d0:
 .long 0
rc_n:
 .long 0
rc_w:
 .long 0
rc_pend:
 .byte 0
rc_fb:                            /* #173: 1 after a look on the dial's position, until the look at the real code */
 .byte 0
rc_wbm:                           /* #174: the COLORs rc_put put back this look (bit k) */
 .byte 0
