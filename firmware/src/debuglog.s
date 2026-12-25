/* The debug log (OM3MOD/CADLOG.TXT), on only with DEBUG.TXT on the card, and the shot timing it reports. Line
 * format: research/notes/areas/debug-log.md.
 * Entry points: lg_pr and lg_rel (shutter press / release), lg_s, lg_d and lg_n (write text, a number, a signed
 * number), hl_tk and hl_yld (halation's timing and its sleeps). */

/* ---------------------------------------------------------------- debug log
 * Off unless the card holds OM3MOD/DEBUG.TXT (any content), checked once, at the first gated shutter event of a
 * power-on. When on, every shutter button event (half-press, release) is noted in lg_ring, and a release rewrites
 * OM3MOD/CADLOG.TXT. CADPREV.TXT keeps the last power-on's log (lg_keep).
 *
 * Nobody may notice the log. The shutter waits for this task (HLS_EVENT), so here it opens no file but DEBUG.TXT,
 * writes nothing at a half-press, and builds the text in memory. All other card work is the writer task's (lg_wk).
 * The text is built here, not in the writer: it needs the settings getter, which is not safe during a capture.
 *
 * The format (tools/test/log_format.py checks every log the tests read; research/notes/areas/debug-log.md):
 *   - a fixed 9216 B, spaces at the end: the camera's fopen "w" does not truncate;
 *   - the title, the "log:" line, a "WARN topic: text" line per problem (or "OK no warnings"), then the sections:
 *     [NOW] [STARTUP] [CAMERA] [SAVES] [CUSTOM MODES] [BUTTONS] [EVENTS] [DIAG] [END];
 *   - a line is "topic: key=value key=value". Names are lower case. A value with a space stands in quotes, "-" is not
 *     known, yes / no is a flag, and a unit is in the key (last_ms). Only [EVENTS] is a table;
 *   - a feature's counters are one topic in [DIAG], which a full report cuts first ("[END] truncated=yes").
 *
 * Lives in ext13 (0x60fac000), its variables too. Stores: its own variables, buffers and frames, and one counter in
 * ex_fill (lg_np). No settings writes, nothing at start-up. */
.section .ext13,"ax"
 .macro LGS s                     /* append the string at \s (uses d0, a0, a1) */
 mov \s,a0
 call lg_s,[],0
 .endm
 .macro LGD                       /* append d0 in decimal (uses d0, d1, a0, a1, MDR) */
 call lg_d,[d2,d3],12
 .endm
 .macro LGY                       /* append "yes" (d0 != 0) or "no" */
 call lg_y,[],0
 .endm
 .macro LGT col                   /* spaces up to column \col of the line begun by LGN (uses d0, d1, a0, a1) */
 mov \col,d0
 call lg_tab,[],0
 .endm
 .macro LGN                       /* CR LF; the next line starts (uses d0, a0, a1) */
 call lg_nl,[],0
 .endm
 .set LSLOT, 108                  /* dl8: one stored event line (lg_lines): up to 106 characters, CR LF */
 .set LG_ENDR, 128                /* kept free for [END] after the last line: more than lg_s's longest string */
 .set LG_NC, 63                   /* dl8: lg_cid / lg_cv entries */
 .set CI_KEL, 62
 .set CI_TVS, 17                  /* lg_cv indexes (lg_cid's order) */
 .set CI_AVS, 18
 .set CI_MET, 5
 .set CI_FL, 6
 .set CI_FC, 7
 .set CI_IS, 8
 .set CI_ASP, 9
 .set CI_FACE, 10
 .set CI_AFT, 11
 .set CI_VQ, 12
 .set CI_HS, 13
 .set CI_MWB, 14
 .set CI_LEV, 15
 .set CI_PAD, 16
 .set CI_MPAD, 19
 .set CI_BTN, 20
 .set CI_DROW, 31
 .set CI_MBTN, 35
 .set CI_DIAL, 46
 .set KST_W, 26                   /* dl8: key words of STARTUP, CUSTOM MODES, BUTTONS */
 .set KCM_W, 40
 .set KBT_W, 42                   /* lg_cv[CI_BTN .. CI_DIAL + 15] */
lg_pr:                            /* jmp from pr_ed, pr_hook's frame: as `call ed_trig; jmp trig_resume` there */
 mov (USCLK),d0                   /* glow-shots-1: when our code at this shutter event starts (lg_ptm) */
 mov d0,(lg_pt0)
 movbu (18,sp),d0                 /* v0.30.3: the shutter handler's event word (16,sp) {0x0100 half-press, 0x0101 its
                                   * release} (om-emu trace at 0x60415216, 2026-11-17): byte 18 is 1 at the release */
 movbu d0,(lg_rel)
 cmp 0,d0                         /* glow-shots-2: hl_hp 1 at a half-press, 0 at its release (hl_yld reads it) */
 mov 1,d0
 beq 1f
 clr d0
1:
 movbu d0,(hl_hp + 0x40000000)
 clr d0                           /* L1: the first shutter event releases the hooks held since the early load */
 movbu d0,(el_hold)
 call lg_pre,[d2,d3,a2,a3],36
 call ed_trig,[d2,d3,a2,a3],36
 call ub_try,[d2,d3,a2,a3],36     /* films in camera memory: a block write held back by the camera's own save */
 call el_card,[d2,d3,a2,a3],36
 call ck_card,[d2,d3,a2,a3],24    /* v0.30 test 9: CURVES.BIN, after el_card's films */
 call cr_sdr,[d2,d3,a2,a3],20     /* crop built-in, SD card build: as at a GUI state change (crop.s) */
 call fnl_cm,[d2,d3,a2,a3],24     /* k4: cm_hp (P / A / S / M, their films and choice now, kept in M); #31: then fnl_hp,
                                   * the Fn lever's Drive / Subject Detection from the first release on (fnlever.s) */
 call ab_clr,[d2,d3,a2,a3],20     /* #114: no COLOR 1-4 tick left in ART BKT (abkt.s) */
 call pi_fchp,[d2,d3,a2,a3],24    /* peaking from the menu's pk_hp, then Film ISO's pi_hp (isocard.s): one call for
                                     both, .ext13 is full */
 call lg_write,[d2,d3,a2,a3],40
 call ex_live,[d2,d3,a2,a3],48    /* v0.28 pc1: the film's settings now, for the next photo's code */
 call lg_ptm,[d2,d3],12           /* glow-shots-1: how long the shutter waited for our code at this event */
 jmp trig_resume
lg_pre:                         /* edits waiting before ed_trig (it saves them and clears DIRTY) */
 clr d0
 movbu d0,(lg_dty)
 PVAL 1f
 movbu (DIRTY,a2),d0
 movbu d0,(lg_dty)
1:
 ret [d2,d3,a2,a3],36

lg_write:                         /* frame 40: (0) call slot, (4) handle */
 movbu (lg_on),d0                 /* 0 not checked yet, 1 on, 2 off */
 cmp 2,d0
 beq lg_out                       /* off: before the card gate, so no card work at all */
 call hl_ok,[a2],16               /* the card gate (as the loaders and the GX probes) */
 cmp 0,d0
 bne lg_out
 movbu (lg_on),d0
 cmp 1,d0
 beq 2f
 mov 2,d0
 movbu d0,(lg_on)
 mov lg_pon,a0
 mov lg_mr,a1
 call fopen,[],4
 cmp 0,a0
 beq lg_out
 call fclose,[d2,a2,a3],16
 mov 1,d0
 movbu d0,(lg_on)
 call lg_mkw,[d2,d3,a2,a3],32     /* #85: the log writer task (lg_wk), once: all of the log's other card work */
 mov (lg_tid),d0
 cmp 0,d0
 bgt 2f
 mov 2,d0                         /* no task: no log (never from this task: the shutter waits for it) */
 movbu d0,(lg_on)
 jmp lg_out
2:
 mov (lg_n),d2                    /* the event (lg_ring) */
 inc d2
 mov d2,(lg_n)
 mov d2,d1
 and 31,d1
 asl 4,d1
 mov d1,d0
 add d1,d1
 add d0,d1                        /* x 48 (dl8: was 16) */
 mov lg_ring,a3
 add d1,a3
 mov d2,(a3)
 mov SID_PICTURE_MODE,d0
 call sget,[],4                   /* d0 = the picture mode setting (keeps d2/d3/a2/a3) */
 mov d0,(4,a3)
 mov SID_MODE_FAMILY,d0           /* v0.27 research: the active picture-mode family (the Creative Dial) */
 call sget,[],4
 movhu d0,(12,a3)
 call lg_mode,[],0                /* dl2: the shooting mode */
 movbu d0,(14,a3)
 movbu d1,(15,a3)
 call lg_tick,[d2,d3],16
 mov d0,(36,a3)
 movbu (lg_rel),d0
 movbu d0,(40,a3)
 mov (4,a3),d0
 call fl_k,[],0                   /* dl5 (camera dl3: a film reads as its COLOR, 54): COLOR k, and its look n -> */
 movbu d0,(11,a3)                 /* +11 k (255 = not a COLOR), +10 film 5k + n (1..20, 0 = none), as fl_get */
 clr d1
 movbu d1,(10,a3)
 cmp 0,d0
 blt 13f
 PVAL 13f
 mov a2,a0
 add d0,a0
 movbu (LIDX,a0),d1
 extb d1
 cmp 1,d1
 blt 13f
 cmp 5,d1
 bgt 13f
 mov d0,d2
 asl2 d2
 add d0,d2
 add d1,d2
 movbu d2,(10,a3)
13:
 movbu (lg_dty),d0
 movbu d0,(8,a3)
 mov 255,d0
 movbu d0,(9,a3)
 PVAL 3f
 movbu (STATUS,a2),d0
 movbu d0,(9,a3)
 movbu (lg_dty),d0                /* dl2: edits saved at shutter events (ed_trig had them waiting) */
 cmp 1,d0
 bne 3f
 mov (lg_ns),d0
 inc d0
 mov d0,(lg_ns)
3:
 call lg_cam,[d2,d3,a2,a3],24     /* dl8: the camera's own values at this event (a3 = the entry) */
 call lg_crf,[d2,d3,a2,a3],24     /* dl8: a few cached reads (buttons, dials, the rest of the camera) */
 call lg_line,[d2,d3,a2,a3],24    /* dl8: this event's line, made once */
 call lg_due,[],0                 /* v0.30.3: write the file now? (d0; uses d0, d1) */
 cmp 0,d0
 bne 18f
 jmp lg_out                       /* noted in memory only; the next write has it */
18:
 clr d0                           /* #85: not while the writer copies lg_buf (lg_bc); else lg_bb = 1. (8,sp) LOCK's
                                   * token, (12,sp) lg_bc: d2 / d3 / a2 / a3 stay as the build had them */
 call LOCK,[d2],8
 mov d0,(8,sp)
 movbu (lg_bc),d0
 mov d0,(12,sp)
 cmp 0,d0
 bne 1f
 mov 1,d0
 movbu d0,(lg_bb)
1:
 mov (8,sp),d0
 call UNLOCK,[d2],8
 mov (12,sp),d0
 cmp 0,d0
 beq 19f
 jmp lg_out                       /* noted in memory only; the next release's report has it */
19:
 mov (USCLK),d0
 mov d0,(lg_bt0)
 mov (lg_w),d0
 inc d0
 mov d0,(lg_w)
 mov lg_buf,a0                    /* the text */
 mov a0,(lg_cur)
 mov a0,(lg_ls)
 mov lg_bend - LG_ENDR,a0
 mov a0,(lg_lim)
 clr d0
 movbu d0,(lg_cut)
 call lg_sum,[d2,d3,a2,a3],24     /* the build, the counters, the warnings */
 call lg_now,[d2,d3,a2,a3],24     /* NOW (ours) */
 call lg_stc,[d2,d3,a2,a3],24     /* STARTUP (kept text while its inputs are the same) */
 call lg_cnow,[d2,d3,a2,a3],24    /* CAMERA */
 call lg_svt,[d2,d3,a2,a3],24     /* SAVES */
 call lg_cmc,[d2,d3,a2,a3],24     /* CUSTOM MODES (the same) */
 call lg_btc,[d2,d3,a2,a3],24     /* BUTTONS (the same) */
 call lg_evt,[d2,d3,a2,a3],24     /* the last 32 events, newest first */
 call lg_diag,[d2,d3,a2,a3],24    /* DIAG: the features' counters, last, so a full report loses these first */
 mov (lg_cur),a0
 cmp lg_bend - LG_ENDR,a0
 bcs 21f
 mov 1,d0
 movbu d0,(lg_cut)
21:
 mov lg_bend,a0
 mov a0,(lg_lim)
 LGS lg_end
 movbu (lg_cut),d0
 cmp 0,d0
 beq 22f
 LGS lg_tr
22:
 mov (lg_cur),a0                  /* camera: fopen "w" does not truncate (dl3, 2026-11-10): always the same length, */
 mov lg_bend,a1                   /* spaces after the text, CR LF last; dl8: only up to where the last report's text */
 add -2,a1                        /* ended (lg_pend; 0 at the first write: all), the rest is spaces already */
 mov (lg_pend),d0
 mov a0,(lg_pend)
 cmp 0,d0
 beq 17f
 cmp a1,d0
 bcc 17f
 mov d0,a1
17:
 mov 32,d0
11:
 cmp a1,a0                        /* a0 - a1 */
 bcc 12f
 mov a0,d1
 and 3,d1
 beq 14f
 movbu d0,(a0)
 inc a0
 bra 11b
14:
 mov 0x20202020,d0                /* dl2: whole words */
15:
 mov a0,d1
 add 4,d1
 cmp a1,d1                        /* d1 - a1 */
 bhi 16f
 mov d0,(a0)
 inc4 a0
 bra 15b
16:
 cmp a1,a0
 bcc 12f
 movbu d0,(a0)
 inc a0
 bra 16b
12:
 mov lg_bend - 2,a1
 mov 13,d0
 movbu d0,(a1)
 mov 10,d0
 movbu d0,(1,a1)
 mov 1,d0                         /* #85: the log writer task writes it (lg_wk), not this task (the shutter's) */
 movbu d0,(lg_rdy)
 clr d0
 movbu d0,(lg_bb)
 mov (lg_bt0),d0                  /* how long the build took (us) */
 mov (USCLK),d1
 sub d1,d0
 and 0x7fffffff,d0
 mov d0,(lg_bus)
 mov (lg_bmx),d1
 cmp d1,d0
 bls lg_out
 mov d0,(lg_bmx)
lg_out:
 ret [d2,d3,a2,a3],40

/* ---- #85 (crombach, v0.40-alpha / beta): with DEBUG.TXT on, a quick second shot in Single / Silent Single waited for
 * the card. lg_write wrote CADLOG.TXT at each release in the shutter's own task (HLS_EVENT); the camera's file calls go
 * to its file task in order, so on a card still busy with the last photo the write, and the next shot with it, waited.
 * Now lg_write still notes every event and builds the report at a release (lg_due, as before; no card work), and a
 * task of ours, CADLOG (lg_wk), copies the report and writes the file. Made once, at the first event of a power-on
 * with DEBUG.TXT (after the first half-press: nothing at start-up); with DEBUG.TXT off nothing changes (no task).
 * If it cannot be made (lg_tid -1) there is no log. research/notes/areas/debug-log.md. */
 .set LG_POLL, 100                /* the writer's poll: sdl_dly_tsk ticks (ms) */
 .set LG_WPRI, 56                 /* its priority (the SDLOAD worker's, camera-run in sd1..sd3) */
 .set LG_WSTK, 4096               /* its stack (heap, as SDLOAD's 2048; fopen / fwrite / fclose call the file task) */

/* lg_mkw: `call lg_mkw,[d2,d3,a2,a3],32` from lg_write (HLS_EVENT task), once: the writer's buffer (malloc, as sd_load
 * and the code block) and stack (sdl_heap_alloc), the task (the stock create wrapper and start)
 * -> lg_tid (> 0), else lg_tid -1. Frame: (0) call slot, (4) priority, (8) stack size, (12) stack: task_create's. */
lg_mkw:
 mov -1,d0
 mov d0,(lg_tid)
 mov lg_bend - lg_buf,d0
 call malloc,[],4
 cmp 0,a0
 beq 9f
 mov a0,(lg_wbf)
 mov LG_WSTK,d0
 mov sdl_heap_tag,a0
 mov 260,d1
 call sdl_heap_alloc,[],4
 cmp 0,a0
 beq 9f
 mov LG_WPRI,d0
 mov d0,(4,sp)
 mov LG_WSTK,d0
 mov d0,(8,sp)
 mov a0,(12,sp)
 mov lg_wkn,a0
 clr d0
 mov d0,d1
 mov lg_wk,a1
 call sdl_task_create,[d2,d3,a2,a3],56
 cmp 0,d0
 ble 9f
 exth d0
 mov d0,d2
 call sdl_task_start,[d2,d3,a2],16
 cmp 0,d0
 blt 9f
 mov d2,(lg_tid)
9:
 ret [d2,d3,a2,a3],32

/* lg_wk: task CADLOG's entry. Every LG_POLL ms: when a report waits (lg_rdy), the shutter button is up (lg_rel) and
 * no shutter event came since the last poll, it takes the report under LOCK (not while lg_write builds it: lg_bb;
 * lg_bc while it copies), copies lg_buf to its own buffer (lg_wbf) by words and writes CADLOG.TXT from there (the
 * card's medium word checked first, as hl_ok). It never ends (the camera's power-off ends it). d3: lg_n at the last
 * poll; (4,sp) the file handle. Also once a power-on: lg_keep before the first write, lg_chk when no report waits. */
lg_wk:
 add -8,sp                        /* (0,sp) belongs to CALL: it writes the return address there */
 clr d3
1:
 mov LG_POLL,d0
 call sdl_dly_tsk,[d2,a2,a3],16
 call lg_tick,[d2,d3],16          /* at least once per USCLK turn (about 35 min), so no time is lost */
 mov (lg_n),d0
 mov d0,d1
 sub d3,d1
 mov d0,d3
 cmp 0,d1
 bne 1b                           /* a shutter event since the last poll */
 movbu (lg_rel),d0
 cmp 0,d0
 beq 1b                           /* the shutter button held (a half-press) */
 call lg_med,[],0
 cmp 0,d0
 beq 1b                           /* no card: the report waits (lg_rdy stays) */
 movbu (lg_rdy),d0                /* one piece of card work a poll, so a new half-press never meets two */
 cmp 0,d0
 bne 4f
 movbu (lg_ckd),d0
 cmp 0,d0
 bne 1b
 mov 1,d0
 movbu d0,(lg_ckd)
 call lg_chk,[d2,d3,a2,a3],40     /* dl6: the card files' presence and header checksums, once */
 bra 1b
4:
 movbu (lg_kpt),d0
 cmp 0,d0
 bne 5f
 call lg_keep,[d2,d3,a2,a3],24    /* #202: once, before the first write replaces the last power-on's log */
 bra 1b
5:
 clr d0
 call LOCK,[d2],8
 mov 0,a3
 movbu (lg_bb),d1
 cmp 0,d1
 bne 2f
 movbu (lg_rdy),d1
 cmp 0,d1
 beq 2f
 mov 1,d1
 movbu d1,(lg_bc)
 clr d1
 movbu d1,(lg_rdy)
 mov 1,a3
2:
 call UNLOCK,[d2],8               /* d0: LOCK's token */
 cmp 0,a3
 beq 1b
 mov lg_buf,a0
 mov (lg_wbf),a1
 mov lg_bend - lg_buf,d1
 lsr 2,d1
3:
 mov (a0),d0
 mov d0,(a1)
 inc4 a0
 inc4 a1
 add -1,d1
 bne 3b
 clr d0
 movbu d0,(lg_bc)
 call lg_med,[],0                 /* still mounted after the copy */
 cmp 0,d0
 beq 1b
 mov (USCLK),d0                   /* glow-shots-1: the write's time, its wait behind the camera's own card work included */
 mov d0,(lg_wt0)
 mov lg_plog,a0                   /* CADLOG.TXT */
 mov lg_mw,a1
 call fopen,[],4
 cmp 0,a0
 beq 1b
 mov a0,(4,sp)
 mov (4,sp),a1
 mov lg_bend - lg_buf,d1
 mov 1,d0
 mov (lg_wbf),a0
lg_wkw:                           /* the writer's fwrite (tests watch it) */
 call fwrite,[d2,d3,a2,a3],24
 mov (4,sp),a0
 call fclose,[d2,a2,a3],16
 mov (lg_wt0),d0                  /* glow-shots-1: -> lg_wms (this write), lg_wmx (the longest) */
 mov (USCLK),d1
 sub d1,d0
 call lg_ums,[],0
 mov d0,(lg_wms)
 mov (lg_wmx),d1
 cmp d1,d0
 bls 6f
 mov d0,(lg_wmx)
6:
 mov (lg_wd),d0
 inc d0
 mov d0,(lg_wd)
 bra 1b
lg_wkn:
 .asciz "CADLOG"
 .balign 4

/* lg_med: `call lg_med,[],0` -> d0 1 when a card is mounted (hl_ok's medium words), else 0. Uses d1. */
lg_med:
 mov 61440,d1
 mov (MS_A),d0
 cmp d1,d0
 beq 1f
 mov (MS_B),d0
 cmp d1,d0
 beq 1f
 mov (MS_C),d0
 cmp d1,d0
 beq 1f
 clr d0
 ret [],0
1:
 mov 1,d0
 ret [],0

/* lg_keep (#202): `call lg_keep,[d2,d3,a2,a3],24` from lg_wk, once a power-on, before its first write: CADLOG.TXT (the
 * last power-on's log) -> CADPREV.TXT, through lg_wbf (free until lg_wk copies a report into it). lg_wbf starts as
 * spaces, so a shorter log from an older version is padded: fopen "w" does not truncate. CADLOG.TXT stays whole until
 * the copy is closed. No CADLOG.TXT: CADPREV.TXT stays as it is. (4,sp) the file handle. */
lg_keep:
 mov 1,d0
 movbu d0,(lg_kpt)
 mov (lg_wbf),a0
 mov lg_bend - lg_buf,d1
 lsr 2,d1
 mov 0x20202020,d0
1:
 mov d0,(a0)
 inc4 a0
 add -1,d1
 bne 1b
 mov lg_plog,a0
 mov lg_mr,a1
 call fopen,[],4
 cmp 0,a0
 beq 9f
 mov a0,(4,sp)
 mov (4,sp),a1
 mov lg_bend - lg_buf,d1
 mov 1,d0
 mov (lg_wbf),a0
 call fread,[d2,d3,a2,a3],24
 mov (4,sp),a0
 call fclose,[d2,a2,a3],16
 mov (lg_wbf),a0                  /* nothing read: keep the older copy */
 mov (a0),d0
 cmp 0x20202020,d0
 beq 9f
 mov lg_pprv,a0
 mov lg_mw,a1
 call fopen,[],4
 cmp 0,a0
 beq 9f
 mov a0,(4,sp)
 mov (4,sp),a1
 mov lg_bend - lg_buf,d1
 mov 1,d0
 mov (lg_wbf),a0
 call fwrite,[d2,d3,a2,a3],24
 mov (4,sp),a0
 call fclose,[d2,a2,a3],16
9:
 ret [d2,d3,a2,a3],24

/* lg_tick: `call lg_tick,[d2,d3],16` -> d0 = ms since power-on, time asleep may be missing (USCLK counts down from
 * 0x7fffffff in us and starts again about every 35 min). Under LOCK: lg_write and lg_wk both call it. lg_upl: USCLK
 * at the last whole ms counted. */
lg_tick:
 clr d0
 call LOCK,[d2],8
 mov d0,(4,sp)
 mov (USCLK),d3
 and 0x7fffffff,d3
 mov (lg_upl),d0
 sub d3,d0
 and 0x7fffffff,d0
 clr d1
 mov d1,mdr
 mov 1000,d1
 divu d1,d0
 mov mdr,d1                       /* the us left over: counted next time */
 add d3,d1
 and 0x7fffffff,d1
 mov d1,(lg_upl)
 mov (lg_up),d2
 add d0,d2
 mov d2,(lg_up)
 mov (4,sp),d0
 call UNLOCK,[d2],8
 mov d2,d0
 ret [d2,d3],16

/* lg_sec: `call lg_sec,[d2,d3],12`, d0 = ms -> seconds with 3 decimals. */
lg_sec:
 clr d1
 mov d1,mdr
 mov 1000,d1
 divu d1,d0
 mov mdr,d3
 LGD
 LGS lg_dot
 cmp 100,d3
 bcc 1f
 LGS lg_ze
 cmp 10,d3
 bcc 1f
 LGS lg_ze
1:
 mov d3,d0
 LGD
 ret [d2,d3],12
 .balign 4
lg_upl:
 .long 0x7fffffff
lg_up:                            /* ms counted so far */
 .long 0

/* ---- glow-shots-1 (2026-11-19, owner: "I cannot take more than one picture in a row if I have glow or halation on"):
 * the debug log's [DIAG] gets the shot timing, so a camera test shows where a quick second shot waits. USCLK is
 * the camera's microsecond counter (it counts down; camera-read since the start-up timing of 2026-11-14 and grain g1b).
 *   - our code at each shutter event (lg_pr to trig_resume, the shutter waits for it): last and longest, and the
 *     longest's event number; a report shows the times up to the event before it (its own is still running);
 *   - the log writer's CADLOG.TXT writes (fopen to fclose: the wait behind the camera's own card work included);
 *   - photos where xb_gs ran a pass of ours on the finished picture (Halation, CPU grain, gentler Shading, Border):
 *     count, last and longest (xblock.s writes pt_n / pt_us / pt_mx; several CPUs may develop stills at once, so a
 *     count can miss one: a diagnostic only). research/NOTES.md, "Glow / Halation: the next shot waits". */
/* lg_ums: `call lg_ums,[],0`, d0 = start - end of USCLK -> d0 = ms (to 65 s, as tg_ms); uses d1, MDR. */
lg_ums:
 and 0x7fffffff,d0
 lsr 4,d0
 mov 1049,d1
 mul d1,d0                        /* (us / 16) x 1049 / 65536 = us / 999.6 */
 lsr 16,d0
 ret [],0

/* lg_ptm: `call lg_ptm,[d2,d3],12` at the end of lg_pr (HLS_EVENT task): this event's time in our code -> lg_pms,
 * the longest -> lg_pmx and its event (lg_n) -> lg_pme. Uses d0, d1, MDR. */
lg_ptm:
 mov (lg_pt0),d0
 mov (USCLK),d1
 sub d1,d0
 call lg_ums,[],0
 mov d0,(lg_pms)
 mov (lg_pmx),d1
 cmp d1,d0
 bls 9f
 mov d0,(lg_pmx)
 mov (lg_n),d0
 mov d0,(lg_pme)
9:
 ret [d2,d3],12
 .balign 4
lg_pt0:                           /* glow-shots-1: USCLK at lg_pr's start */
 .long 0
lg_pms:                           /* the last finished shutter event's time in our code (ms) */
 .long 0
lg_pmx:                           /* the longest (ms) */
 .long 0
lg_pme:                           /* its event (lg_n) */
 .long 0
lg_wt0:                           /* USCLK before the writer's fopen */
 .long 0
lg_bt0:                           /* USCLK when lg_write starts a report */
 .long 0
lg_bus:                           /* the last report's build (us) */
 .long 0
lg_bmx:                           /* the longest (us) */
 .long 0
lg_wms:                           /* the writer's last CADLOG.TXT write (ms) */
 .long 0
lg_wmx:                           /* the longest (ms) */
 .long 0
pt_n:                             /* photos with a pass of ours in xb_gs (xblock.s) */
 .long 0
pt_us:                            /* the last one's passes (us) */
 .long 0
pt_mx:                            /* the longest (us) */
 .long 0
pt_mn:                            /* its number, counted as pt_n */
 .long 0
pt_gn:                            /* photos with the CPU grain (no texture) */
 .long 0

/* ---- glow-shots-2 (2026-11-19; cad: "glow is faster, but halation still seems very slow"). glow-shots-1 on the camera:
 * our passes 1361 / 1742 ms a photo (Halation alone, indoors), and in Single the presses during them took no shot,
 * while Glow (the camera's own passes on the image processor, no CPU of ours) shot freely and the shutter handler ran
 * at once (our code at shutter events 0 ms). hr_run runs in the capture job's task with the lock (interrupts and
 * dispatch off) held for most of its 1.4-1.7 s, so the camera's own tasks on that CPU barely run; the guess
 * (analysis): live view / AF work there, and Single (S-AF) waits for them. So:
 *   - hl_yld at the end of each of hr_run's lock groups (passes A and C, lock given back): while the shutter button
 *     is half-pressed (hl_hp), sleep one tick (sdl_dly_tsk 1: the OS's delay, as the log writer
 *     calls it; it does nothing with dispatch off) so the camera's tasks get this CPU; until the photo's sleeps add up
 *     to HL_YUS (r1, 2026-11-20; was at most 800 sleeps: a held burst stretched a photo to 4.9 s on the camera, each
 *     sleep lasting ~5 ms while the burst's own work ran). The measured time decides, so a long tick can't stretch it.
 *   - hl_tk: the times of pass A (reading the frame), the map (blur, curve) and pass C (drawing) for the log.
 * The picture is the same byte for byte (only when the pass runs changes). research/NOTES.md, "glow-shots-2". */
 .set HL_YUS, 300000              /* r1: the photo's sleeps stop once they add up to 0.3 s (us, hl_yus) */
 .balign 8
rz_pay2:                          /* r4: the Halation Radius cells that rz_pay (.ext14) has no room for (build.py) */
 .space 4352
rz_pend2:
 .balign 2
.section .ext11,"ax"               /* r5: hl_yld .. hl_c2 moved here from .ext13 (room for rz_pay2) */
 .balign 4
/* hl_yld: `call hl_yld,[d2,d3,a2,a3],20`, no lock held (capture job's task): the sleep above; counts hl_yn, hl_yus. */
hl_yld:
 movbu (hl_hp + 0x40000000),d0    /* the uncached alias (written by lg_pr on another CPU) */
 cmp 0,d0
 beq 9f
 mov (hl_yus),d0                  /* r1: at most HL_YUS of sleeps a photo (measured, not counted) */
 cmp HL_YUS,d0
 bcc 9f
 mov (hl_yn),d0
 inc d0
 mov d0,(hl_yn)
 mov (USCLK),d2
 mov 1,d0
hl_ydl:                           /* the sleep (tests stop here) */
 call sdl_dly_tsk,[d2,a2,a3],16
 mov (USCLK),d1
 sub d1,d2                        /* start - end: the counter counts down */
 and 0x7fffffff,d2
 mov (hl_yus),d0
 add d2,d0
 mov d0,(hl_yus)
 mov (hl_ysx),d0                  /* r4: the longest single sleep this power-on (us, debug log) */
 cmp d0,d2
 bls 9f
 mov d2,(hl_ysx)
9:
 ret [d2,d3,a2,a3],20

/* hl_tk: `call hl_tk,[d2,d3],12`, d0 = 0 before pass A, 1 after it, 2 before pass C, 3 at the end: USCLK -> hl_tv[d0]
 * (and the later slots, for a frame that stops early). At 0 the photo's sleeps are reset; at 3 its times (ms) ->
 * hl_ma (pass A), hl_mb (the map), hl_mc (pass C: 0 when the frame stopped before it), its sleeps -> hl_lyn / hl_lym,
 * hl_tn + 1. Uses d0, d1, a0, a1, MDR. */
hl_tk:
 mov d0,d2
 mov (USCLK),d1
 mov hl_tv,a0
 mov d2,d0
 asl2 d0
 add d0,a0
 mov d2,d0
1:
 mov d1,(a0)
 inc4 a0
 inc d0
 cmp 4,d0
 bcs 1b
 cmp 0,d2
 bne 2f
 clr d0
 mov d0,(hl_yn)
 mov d0,(hl_yus)
 movbu d0,(hl_c2)
 bra 9f
2:
 cmp 2,d2
 bne 3f
 mov 1,d0
 movbu d0,(hl_c2)
 bra 9f
3:
 cmp 3,d2
 bne 9f
 mov (hl_tv),d0                   /* pass A: tv0 - tv1 */
 mov (hl_tv + 4),d1
 sub d1,d0
 call lg_ums,[],0
 mov d0,(hl_ma)
 movbu (hl_c2),d0
 cmp 0,d0
 bne 4f
 mov (hl_tv + 4),d0               /* stopped before pass C: the map is tv1 - tv3, pass C 0 */
 mov (hl_tv + 12),d1
 sub d1,d0
 call lg_ums,[],0
 mov d0,(hl_mb)
 clr d0
 mov d0,(hl_mc)
 bra 5f
4:
 mov (hl_tv + 4),d0
 mov (hl_tv + 8),d1
 sub d1,d0
 call lg_ums,[],0
 mov d0,(hl_mb)
 mov (hl_tv + 8),d0
 mov (hl_tv + 12),d1
 sub d1,d0
 call lg_ums,[],0
 mov d0,(hl_mc)
5:
 mov (hl_yn),d0
 mov d0,(hl_lyn)
 mov (hl_yus),d0
 call lg_ums,[],0
 mov d0,(hl_lym)
 mov (hl_tn),d0
 inc d0
 mov d0,(hl_tn)
 call hl_xrec,[d2,d3],12          /* r4: the longest photo's parts and pauses (debug log) */
9:
 ret [d2,d3],12
 .balign 4
hl_tv:                            /* USCLK at hr_run's four points (hl_tk) */
 .long 0, 0, 0, 0
hl_yn:                            /* this photo's sleeps (hl_yld) */
 .long 0
hl_yus:                           /* their time (us) */
 .long 0
hl_ma:                            /* the last photo: pass A (ms) */
 .long 0
hl_mb:                            /* the map (ms) */
 .long 0
hl_mc:                            /* pass C (ms) */
 .long 0
hl_lyn:                           /* its sleeps */
 .long 0
hl_lym:                           /* their time (ms) */
 .long 0
hl_tn:                            /* photos timed */
 .long 0
hl_cp:                            /* the color table hr_run's photo adds (hl_cb, or hl_c0 for black and white); hr_busy guards it */
 .long hl_cb
hl_c2:                            /* pass C reached on this photo */
 .byte 0
.section .ext13,"ax"
 .balign 64
hl_hp:                            /* 1 while the shutter button is half-pressed (lg_pr): written and read through the
                                   * uncached alias only, alone in its 64-byte line (no cached neighbour's write-back
                                   * can carry an old copy over it) */
 .byte 0
 .balign 64
lg_tid:                       /* #85: the log writer task's id (0 not made yet, -1 could not be made) */
 .long 0
lg_wbf:                            /* its buffer (malloc, lg_bend - lg_buf B) */
 .long 0
lg_wd:                            /* CADLOG.TXT writes it made this power-on */
 .long 0
lg_rdy:                           /* a report in lg_buf it has not taken yet (lg_write sets it, lg_wk clears it) */
 .byte 0
lg_bb:                            /* lg_write building lg_buf */
 .byte 0
lg_bc:                            /* lg_wk copying lg_buf */
 .byte 0
lg_ckd:                           /* 1: lg_wk has checked the card files (lg_chk) */
 .byte 0
lg_kpt:                           /* #202: lg_keep ran this power-on */
 .byte 0
 .balign 4

/* lg_top: `call lg_top,[d2,d3,a2,a3],24`: STARTUP and the card files. */
lg_top:
 LGS lg_t4
 PVAL 5f
 LGS lg_found
 LGS lg_u1                        /* the films: from where */
 movbu (ub_st),d0
 cmp 0,d0
 bne 1f
 LGS lg_u0
 bra 2f
1:
 movbu (ub_src),d0
 asl2 d0
 mov lg_srt,a0
 add d0,a0
 mov (a0),a0
 call lg_s,[],0
 LGS lg_u2
 movbu (ub_ok0),d0
 cmp 0,d0
 bne 3f
 LGS lg_u3
 bra 2f
3:
 LGS lg_u4
 mov (ub_gen0),d0
 LGD
2:
 LGS lg_k1
 mov (LPTR,a2),d0
 LGY
 LGS lg_k5
 mov (TORG,a2),d0
 LGY
 LGS lg_k4
 mov (tg_ptr),d0
 LGY
 LGS lg_k2
 mov (XPTR,a2),d0
 LGY
 LGS lg_k3
 mov (GPTR,a2),d0
 LGY
 LGS lg_k6
 mov (NPTR,a2),d0
 LGY
 bra 7f
5:
 LGS lg_miss
 movhu (STATE),d0
 LGD
7:
 PVAL 15f                         /* dl6: card files vs this firmware (a2 = P, or 0) */
 bra 16f
15:
 mov 0,a2
16:
 LGS lg_c0
 clr d2
 mov lg_ft,a3
 mov LG_NF,d3
17:
 call lg_vd,[],0
 cmp 1,d0
 bcs 18f
 cmp 5,d0
 bcc 18f
 inc d2                           /* verdicts 1..4: a mismatch */
18:
 add 20,a3
 add -1,d3
 cmp 0,d3
 bne 17b
 mov lg_yes,a0
 cmp 0,d2
 beq 18f
 mov lg_no,a0
18:
 mov (lg_ft + 20 * (LG_NF - 1) + 12),d0
 cmp 0,d0
 bne 19f
 mov lg_dash,a0                   /* the writer has not checked them yet */
19:
 call lg_s,[],0
 mov lg_ft,a3
 mov LG_NF,d3
20:
 LGS lg_c6
 mov (a3),a0
 add 10,a0                        /* the name after C:\OM3MOD\ */
 call lg_s,[],0
 LGS lg_c3
 call lg_vd,[],0
 mov d0,d2
 asl2 d0
 mov lg_vt,a0
 add d0,a0
 mov (a0),a0
 call lg_s,[],0
 cmp 3,d2
 beq 22f
 LGS lg_qt
 bra 21f
22:
 LGS lg_c4
 mov (16,a3),d0
 call lg_h,[],0
 LGS lg_c5
 mov (8,a3),d0
 call lg_h,[],0
21:
 add 20,a3
 add -1,d3
 cmp 0,d3
 bne 20b
 LGS lg_q9                        /* v0.30 test 10: CURVES.BIN (curvesfile.inc), as test 9's ck_txt */
 movbu (ck_have),d0
 LGY
 LGS lg_qa
 movbu (ck_st),d0
 mov lg_qst,a0
 call lg_nth,[],0
 call lg_s,[],0
 LGS lg_qb
 mov (ck_nm),d0
 LGD
 ret [d2,d3,a2,a3],24

/* lg_wst: `call lg_wst,[d2,d3,a2,a3],24`: NOW's line on the WB '*' (#208): on a COLOR its shift, its film's, whether they
 * differ (fw_dif), and fw_dst's last answer to the panel or the shooting screen. */
lg_wst:
 call fw_cs,[d2,d3,a2,a3],20
 cmp 0,a0
 beq 9f
 mov a0,a2
 mov a1,a3
 LGS lg_ws0
 mov a2,a0
 mov a3,a1
 call fw_two,[d2,d3,a2,a3],20
 mov d1,d2
 call lg_wsp,[d2,d3],12
 LGS lg_ws1
 mov d2,d0
 call lg_wsp,[d2,d3],12
 LGS lg_ws2
 mov a2,a0
 mov a3,a1
 call fw_dif,[d2,d3,a2,a3],20
 LGY
 LGS lg_ws3
 movbu (fw_ws),d0
 mov lg_wsw,a0
 call lg_nth,[],0
 call lg_s,[],0
 LGS lg_qt
9:
 ret [d2,d3,a2,a3],24
lg_wsp:                           /* `call lg_wsp,[d2,d3],12`: d0 = a shift (fw_pk) -> "A-B n, G-M n" */
 mov d0,d3
 LGS lg_wsa
 mov d3,d0
 lsr 8,d0
 call lg_wsn,[d2,d3],12
 LGS lg_wsg
 mov d3,d0
 call lg_wsn,[d2,d3],12
 ret [d2,d3],12
lg_wsn:                           /* `call lg_wsn,[d2,d3],12`: d0's low byte, signed, in decimal */
 extb d0
 mov d0,d2
 cmp 0,d2
 bge 1f
 LGS lg_wsm
 clr d0
 sub d2,d0
 mov d0,d2
1:
 mov d2,d0
 LGD
 ret [d2,d3],12
lg_ws0:
 .asciz "\r\nwb-star: set=\""
lg_ws1:
 .asciz "\" film=\""
lg_ws2:
 .asciz "\" changed="
lg_ws3:
 .asciz " on_screen=\""
lg_wsa:
 .asciz "A-B "
lg_wsg:
 .asciz ", G-M "
lg_wsm:
 .asciz "-"
lg_wsw:
 .ascii "camera's own\000no\000yes\000"
 .balign 4

/* lg_now: `call lg_now,[d2,d3,a2,a3],24`: NOW: the shooting mode (and a custom mode's Save Settings), the picture mode
 * and its film, the film on each COLOR, the films with changes (fl_fch: the camera's '*'), the editor. */
lg_now:
 LGS lg_w0
 call lg_mode,[],0
 mov d0,d2
 mov d1,d3
 call lg_mn,[d2,d3],12
 LGS lg_w1
 mov d2,d0
 LGD
 LGS lg_w2
 mov d3,d0
 and 15,d0
 LGD
 LGS lg_w3
 mov d3,d0
 lsr 4,d0
 LGD
 cmp 53,d2                        /* a photo custom mode: its Save Settings (1880..1884) */
 bcs 1f
 cmp 58,d2
 bcc 1f
 LGS lg_w4
 mov d2,d0
 add -53,d0
 asl2 d0
 mov lg_cv,a0                     /* dl8: the cached 1880 + n */
 add d0,a0
 mov (a0),d0
 call lg_rh,[d2,d3],12
1:
 call lg_gp,[d3],8                /* a2 = P or 0 */
 LGS lg_w5
 mov SID_PICTURE_MODE,d0
 call sget,[],4
 mov d0,d2
 call fl_k,[],0
 mov d0,d3
 cmp 0,d3
 blt 4f
 LGS lg_col
 mov d3,d0
 inc d0
 LGD
 mov lg_cm,a3
 mov d3,d0
 call lg_kf,[d2,d3,a3],16
 bra 5f
4:
 LGS lg_pmn
 mov d2,d0
 LGD
5:
 LGS lg_w6
 mov d2,d0
 LGD
 LGS lg_w7
 mov SID_MODE_FAMILY,d0
 call sget,[],4
 call lg_fm,[d2,d3],12
 cmp 0,a2
 beq 9f
 mov (LPTR,a2),d0
 cmp 0,d0
 bne 6f
 LGS lg_w8                        /* no films */
 bra 8f
6:
 clr d2                           /* COLOR 1..4 */
7:
 LGS lg_w9
 mov d2,d0
 inc d0
 LGD
 LGS lg_w9b
 mov 0,a3
 mov d2,d0
 call lg_kf,[d2,d3,a3],16
 cmp 0,d0
 bge 71f
 LGS lg_none
71:
 LGS lg_qt
 inc d2
 cmp 4,d2
 bcs 7b
 LGS lg_wb                        /* the films with changes (lg_chg) */
 clr d2
 clr d3
72:
 mov d2,d0
 call lg_chg,[d2,d3,a2,a3],24
 cmp 0,d0
 beq 74f
 cmp 0,d3
 beq 73f
 LGS lg_cm
73:
 inc d3
 mov d2,d0
 inc d0
 LGD
74:
 inc d2
 cmp 20,d2
 bcs 72b
 cmp 0,d3
 bne 75f
 LGS lg_none
75:
 LGS lg_qt
8:
 LGS lg_k7
 mov (EMARK,a2),d1
 clr d0
 cmp EMAGIC,d1
 bne 81f
 mov 1,d0
81:
 LGY
 call lg_ckn,[d2,d3,a2,a3],24     /* v0.30 test 10: curves / mix */
 call lg_gsn,[d2,d3,a2,a3],24     /* better grain g2: each COLOR's Film Grain strength and Grain Size */
 call lg_rzn,[d2,d3,a2,a3],24     /* Halation Radius: each COLOR's (hrrow.s) */
 call lg_swn,[d2,d3,a2,a3],24     /* Channel Swap: each COLOR's Channel Swap (swaprow.s) */
 call lg_wst,[d2,d3,a2,a3],24     /* #208: the WB '*' */
9:
 ret [d2,d3,a2,a3],24

/* lg_svt: `call lg_svt,[d2,d3,a2,a3],24`: SAVES. */
lg_svt:
 call lg_gp,[d3],8
 LGS lg_x0
 cmp 0,a2
 beq 1f
 movbu (DIRTY,a2),d0
 LGY
 LGS lg_k9
 movbu (STATUS,a2),d0
 call lg_st,[d2,d3],12
 bra 2f
1:
 LGS lg_nb
2:
 LGS lg_x1
 mov (lg_ns),d0
 LGD
 LGS lg_x2
 mov (ub_nw),d0
 LGD
 LGS lg_x3
 mov (ub_gen),d0
 LGD
 LGS lg_x4
 movbu (ub_pend),d0
 LGY
 LGS lg_x5
 movbu (UB_DIRTY),d0
 LGD
 LGS lg_x6
 mov (cm_nw),d0
 LGD
 LGS lg_x7
 movbu (cm_pend),d0
 LGY
 LGS lg_x8
 mov (ss_nw),d0
 LGD
 LGS lg_x9
 movbu (ss_dirty),d0
 LGY
 LGS lg_xa
 mov (rc_n),d0
 LGD
 LGS lg_xb
 mov (rc_w),d0
 LGD
 LGS lg_xc
 movbu (rc_pend),d0
 LGY
 LGS lg_qc                        /* v0.30 test 10: CURVES.BIN */
 mov (ck_nw),d0
 LGD
 LGS lg_x7
 movbu (ck_pend),d0
 LGY
 ret [d2,d3,a2,a3],24

/* cm_txt: `call cm_txt,[d2,d3,a2,a3],24`: CUSTOM MODES: a row per group (P / A / S / M / B, C1..C5): Save Settings,
 * its films (OM3C), its picture mode choice, its own copy (OM3S); then the counters and the last 8 mode changes. */
cm_txt:
 LGS cm_s1
 movbu (cm_v0),d0
 LGY
 LGS cm_s2
 movbu (ss_v0),d0
 LGY
 mov 5,d2                         /* P group first, then C1..C5 */
1:
 LGS cm_s3
 mov d2,d0
 call lg_gn,[d2,d3],12
 LGS cm_s3b
 cmp 5,d2
 bne 2f
 LGS lg_dash
 mov cm_ram + CM_P,a3
 mov cm_ram + CM_PM,a2
 bra 3f
2:
 mov d2,d0
 asl2 d0
 mov lg_cv,a0                     /* dl8: the cached 1880 + n */
 add d0,a0
 mov (a0),d0
 call lg_rh,[d2,d3],12
 mov d2,d0
 asl2 d0
 mov cm_ram + CM_S,a3
 add d0,a3
 mov cm_ram + CM_SPM,a2
 add d2,a2
3:
 LGS cm_s3c
 mov 0x80,d1                      /* the group's flag: bit n (Cn+1), bit 7 the P group */
 cmp 5,d2
 beq 32f
 mov 1,d1
 asl d2,d1
32:
 movbu (cm_ram + CM_FL),d0
 and d1,d0
 bne 4f
 mov cm_s4,a0                     /* no films of ours kept */
 cmp 5,d2
 bne 31f
 mov cm_s5,a0
31:
 call lg_s,[],0
 LGS cm_s3d
 LGS lg_dash
 bra 6f
4:
 clr d3
5:
 cmp 0,d3
 beq 51f
 LGS lg_sp
51:
 mov a3,a0
 add d3,a0
 movbu (a0),d1
 mov d3,d0
 call lg_lk,[d2,d3],12
 inc d3
 cmp 4,d3
 bcs 5b
 LGS cm_s3d
 movbu (a2),d0
 call lg_ch,[d2,d3],12
6:
 LGS cm_s3e
 mov 1,d1                         /* the per-mode set */
 asl d2,d1
 mov lg_kept,a0
 movbu (ss_ram + 12),d0
 and d1,d0
 bne 7f
 mov cm_s6,a0
 movbu (ss_ram + 13),d0
 and d1,d0
 bne 7f
 mov cm_s7,a0
7:
 call lg_s,[],0
 LGS lg_qt
 cmp 5,d2
 bne 8f
 clr d2
 bra 1b
8:
 inc d2
 cmp 5,d2
 bcs 1b
 LGS cm_s8                        /* now */
 movbu (cm_ram + CM_LAST),d0
 call lg_gn,[d2,d3],12
 movbu (cm_code),d2               /* the code, or 0xc0 | the mode dial's position */
 mov cm_s9,a0
 cmp 0xc0,d2
 bcs 60f
 mov cm_s9b,a0
 and 15,d2
60:
 call lg_s,[],0
 mov d2,d0
 LGD
 LGS cm_sa
 movbu (ss_cur),d0
 call lg_gn,[d2,d3],12
 movbu (ss_ph),d2                 /* the code, or 0xc0 | the photo / movie / S&Q switch */
 mov cm_sb,a0
 cmp 0xc0,d2
 bcs 61f
 mov cm_sbb,a0
 and 15,d2
61:
 call lg_s,[],0
 mov d2,d0
 LGD
 LGS cm_sc                        /* counters */
 mov (cm_na),d0
 LGD
 LGS cm_sd
 mov (cm_sw),d0
 LGD
 LGS cm_se
 mov (cm_pms),d0
 LGD
 LGS ss_s6
 mov (ss_ntr),d0
 LGD
 LGS ss_s7
 mov (ss_nl),d0
 LGD
 LGS ss_s8
 mov (ss_ng),d0
 LGD
 LGS ss_s9
 mov (ss_np),d0
 LGD
 LGS ss_s11
 mov (ss_nab),d0
 LGD
 LGS ss_s14
 mov (ss_ne),d0
 LGD
 call nf_txt,[d2,d3],12           /* #86: new film sets (newfilms.s) */
 LGS ss_s12
 mov (ss_nm),d0
 LGD
 mov (ss_nm),d0
 cmp 0,d0
 beq 9f
 LGS ss_s13                       /* ss_ml: set << 24 | k << 16 | id */
 mov (ss_ml),d0
 lsr 24,d0
 call lg_gn,[d2,d3],12
 LGS ss_s15
 mov (ss_ml),d0
 lsr 16,d0
 and 255,d0
 inc d0
 LGD
 LGS ss_s16
 mov (ss_ml),d0
 and 0xffff,d0
 LGD
9:                                /* rc_tr: the last 8 cm_go runs, newest first */
 clr d2
10:
 movbu (rc_ti),d0
 sub d2,d0
 add -1,d0
 and 7,d0
 asl2 d0
 mov rc_tr,a3
 add d0,a3
 mov (a3),d0
 cmp 0,d0
 beq 19f
 LGS cm_sg                        /* the event number (the low 8 bits kept: the nearest number) */
 movbu (a3),d1
 mov (lg_n),d0
 sub d1,d0
 and 255,d0
 mov (lg_n),d1
 sub d0,d1
 mov d1,d0
 LGD
 LGS cm_sm
 movbu (1,a3),d0                  /* the code, or 0xc0 | the mode dial's position */
 cmp 0xc0,d0
 bcs 11f
 and 15,d0
 mov d0,d1
 or 0x20,d1
 clr d0
 call lg_mn,[d2,d3],12
 LGS cm_sh
 movbu (1,a3),d0
 and 15,d0
 LGD
 bra 12f
11:
 mov 0x2f,d1
 call lg_mn,[d2,d3],12
 LGS lg_w1b
 movbu (1,a3),d0
 LGD
12:
 LGS cm_si
 movbu (2,a3),d0
 and 0x7f,d0
 call lg_gn,[d2,d3],12
 movbu (2,a3),d0
 btst 0x80,d0
 beq 13f
 LGS cm_sj
13:
 LGS cm_sd
 movbu (3,a3),d0
 and 0x7f,d0
 LGD
 movbu (3,a3),d0
 btst 0x80,d0
 beq 19f
 LGS cm_sl
19:
 inc d2
 cmp 8,d2
 bcs 10b
 ret [d2,d3,a2,a3],24

/* lg_evt: `call lg_evt,[d2,d3,a2,a3],24`: EVENTS: the last 32 events, newest first: their stored lines (lg_line, LSLOT B
 * each, CR LF included), copied by words (spaces before the header's CR LF bring lg_cur to a 4-byte boundary); only
 * whole lines, while they fit before lg_bend. */
lg_evt:
 LGS lg_t7
 LGN
 LGS lg_e0
 mov (lg_cur),a1
 mov (lg_lim),d1
 cmp d1,a1
 bcc 9f
 mov 32,d0
1:
 mov a1,d1
 add 2,d1
 and 3,d1
 beq 2f
 movbu d0,(a1)
 inc a1
 bra 1b
2:
 mov 13,d0
 movbu d0,(a1)
 mov 10,d0
 movbu d0,(1,a1)
 add 2,a1
 mov a1,(lg_cur)
 mov (lg_n),d2
 clr d3
 cmp 33,d2
 bcs 3f
 mov d2,d3
 add -32,d3
3:
 cmp d3,d2                        /* d2 - d3 */
 bls 9f
 mov (lg_cur),a1
 mov a1,d0
 add LSLOT,d0
 cmp lg_bend - LG_ENDR,d0
 bhi 8f
 mov d2,d0
 and 31,d0
 mov LSLOT,d1
 mul d1,d0
 mov lg_lines,a0
 add d0,a0
 mov LSLOT / 4,d1
4:
 mov (a0),d0
 mov d0,(a1)
 inc4 a0
 inc4 a1
 add -1,d1
 bne 4b
 mov a1,(lg_cur)
 add -1,d2
 bra 3b
8:
 mov 1,d0
 movbu d0,(lg_cut)
9:
 ret [d2,d3,a2,a3],24

/* lg_cam: `call lg_cam,[d2,d3,a2,a3],24`, a3 = this event's lg_ring entry: the camera's own values now (getter only):
 * shutter / aperture as the AE left them (4000 / 4001, APEX x 256), ISO (6), exp comp (2), WB (1578, movie 1579), Custom
 * WB (107, K; read only when WB is Custom), the screen (GUI_STATE), photos so far; drive (3265), AF mode (289), image
 * quality (861) cost ~2k instructions each, so one of them is read per event (lg_fv, at most 3 events old). */
lg_cam:
 mov 4000,d0
 call sget,[],4
 movhu d0,(16,a3)
 mov 4001,d0
 call sget,[],4
 movhu d0,(18,a3)
 movhu (16,a3),d1                 /* both 0: no exposure worked out yet -> 0x8000 ("-") */
 or d1,d0
 exthu d0
 cmp 0,d0
 bne 0f
 mov 0x8000,d0
 movhu d0,(16,a3)
 movhu d0,(18,a3)
0:
 mov 6,d0
 call sget,[],4
 movhu d0,(20,a3)
 mov 2,d0
 call sget,[],4
 movhu d0,(22,a3)
 movbu (UI_PSW),d1                /* the photo / movie / S&Q switch: 2 photo */
 mov SID_WB_MODE_STILLS,d0
 cmp 2,d1
 beq 1f
 mov SID_WB_MODE_MOVIE,d0
1:
 call sget,[],4
 movbu d0,(24,a3)
 clr d1
 movbu d1,(25,a3)
 cmp 9,d0                         /* Custom WB: its Kelvin */
 bne 2f
 mov SID_CUSTOM_WB_KELVIN,d0
 call sget,[],4
 clr d1
 mov d1,mdr
 mov 100,d1
 divu d1,d0
 movbu d0,(25,a3)
2:
 movbu (lg_fi),d2                 /* one of drive / AF mode / quality */
 mov d2,d0
 add d0,d0
 mov lg_fid,a0
 add d0,a0
 movhu (a0),d0
 call sget,[],4
 mov d2,d1
 asl2 d1
 mov lg_fv,a0
 add d1,a0
 mov d0,(a0)
 inc d2
 cmp 3,d2
 bcs 3f
 clr d2
3:
 movbu d2,(lg_fi)
 mov (lg_fv),d0
 movhu d0,(26,a3)
 mov (lg_fv + 4),d0
 movhu d0,(28,a3)
 mov (lg_fv + 8),d0
 movhu d0,(30,a3)
 movhu (GUI_STATE),d0
 movhu d0,(32,a3)
 mov (lg_np),d0
 movhu d0,(34,a3)
 ret [d2,d3,a2,a3],24

/* lg_crf: `call lg_crf,[d2,d3,a2,a3],24`: the next 4 of lg_cid into lg_cv, so each is at most 16 events old (-1 until
 * first read: shown as "-"). */
lg_crf:
 mov 4,d3
 mov (lg_cr),d2
2:
 mov d2,d0
 add d0,d0
 mov lg_cid,a0
 add d0,a0
 movhu (a0),d0
 call sget,[],4
 mov d2,d1
 asl2 d1
 mov lg_cv,a0
 add d1,a0
 mov d0,(a0)
 inc d2
 cmp LG_NC,d2
 bcs 3f
 clr d2
 mov 1,d0
 mov d0,(lg_cful)
3:
 add -1,d3
 bne 2b
 mov d2,(lg_cr)
 ret [d2,d3,a2,a3],24

/* lg_line: `call lg_line,[d2,d3,a2,a3],24`, a3 = this event's lg_ring entry -> its line in lg_lines (LSLOT B: the
 * text, spaces, CR LF), made in lg_tl once, so a write only copies the 32 lines. */
lg_line:
 mov lg_tl,a0
 mov a0,(lg_cur)
 mov a0,(lg_ls)
 add LSLOT - 4,a0
 mov a0,(lg_lim)
 mov (a3),d0
 LGD
 LGT 5
 mov (36,a3),d0
 call lg_sec,[d2,d3],12
 LGT 15
 movbu (40,a3),d0
 mov lg_ha,a0
 cmp 0,d0
 beq 5f
 mov lg_re,a0
5:
 call lg_s,[],0
 LGT 20
 movbu (14,a3),d0
 movbu (15,a3),d1
 call lg_mn,[d2,d3],12
 LGT 29
 movhu (32,a3),d0
 call lg_scr,[d2,d3],12
 LGT 37
 movhu (16,a3),d0
 exth d0
 call lg_tv,[d2,d3],12
 LGT 45
 movhu (18,a3),d0
 exth d0
 call lg_av,[d2,d3],12
 LGT 51
 movhu (20,a3),d0
 call lg_iso,[d2,d3],12
 LGT 58
 movhu (22,a3),d0
 exth d0
 call lg_ev,[d2,d3],12
 LGT 63
 movbu (24,a3),d0
 movbu (25,a3),d1
 call lg_wbn,[d2,d3],12
 LGT 75
 mov a3,a0
 call lg_pic,[d2,d3],12
 LGT 84
 movhu (26,a3),d0
 call lg_dvh,[d2,d3],12
 LGS lg_sl
 movhu (28,a3),d0
 call lg_dvh,[d2,d3],12
 LGS lg_sl
 movhu (30,a3),d0
 call lg_dvh,[d2,d3],12
 LGT 96
 movbu (8,a3),d0
 LGY
 LGT 100
 movbu (9,a3),d0
 cmp 255,d0
 bne 1f
 LGS lg_dash
 bra 2f
1:
 LGD
2:
 LGT 103
 movhu (34,a3),d0
 LGD
 mov (a3),d0                      /* the slot */
 and 31,d0
 mov LSLOT,d1
 mul d1,d0
 mov lg_lines,a1
 add d0,a1
 mov lg_tl,a0
 mov (lg_cur),d2
 mov LSLOT - 2,d3
3:
 mov 32,d0
 cmp d2,a0                        /* a0 - the text's end */
 bcc 4f
 movbu (a0),d0
4:
 movbu d0,(a1)
 inc a0
 inc a1
 add -1,d3
 bne 3b
 mov 13,d0
 movbu d0,(a1)
 mov 10,d0
 movbu d0,(1,a1)
 ret [d2,d3,a2,a3],24

/* lg_new: `call lg_new,[],0` -> a3 = the newest lg_ring entry (uses d0, d1). */
lg_new:
 mov (lg_n),d0
 and 31,d0
 asl 4,d0
 mov d0,d1
 add d0,d0
 add d1,d0
 mov lg_ring,a3
 add d0,a3
 ret [],0

 .macro LGF s                     /* a WARN line (d3 counts) */
 LGS \s
 inc d3
 .endm
 .macro LGC i                     /* append lg_cv[\i] in decimal, "-" when not read yet */
 mov (lg_cv + 4 * \i),d0
 call lg_dv,[d2,d3],12
 .endm
 .macro LGCB i                    /* append " [" lg_cv[\i] "]" */
 LGS lg_lb
 LGC \i
 LGS lg_rb
 .endm

/* lg_sum: `call lg_sum,[d2,d3,a2,a3],24`: the title, the log line (the build, the counters), the warnings. */
lg_sum:
 LGS lg_t1
 LGS lg_ver
 LGS lg_t1b
 call lg_new,[],0
 mov (36,a3),d0
 call lg_sec,[d2,d3],12
 LGS lg_t2
 mov (lg_n),d0
 LGD
 LGS lg_t3
 mov (lg_w),d0
 LGD
 LGS lg_t3d
 mov (lg_np),d0
 LGD
 LGS lg_t3e
 movbu (rc_ti),d0
 LGD
 call lg_gp,[d3],8                /* a2 = P or 0; the card files that do not match -> lg_mm */
 clr d2
 mov lg_ft,a3
 mov LG_NF,d3
1:
 call lg_vd,[],0
 cmp 1,d0
 bcs 2f
 cmp 5,d0
 bcc 2f
 inc d2
2:
 add 20,a3
 add -1,d3
 cmp 0,d3
 bne 1b
 mov d2,(lg_mm)
 clr d3
 cmp 0,a2
 bne 21f
 LGF lg_la0
21:
 mov (lg_mm),d0
 cmp 0,d0
 beq 22f
 LGF lg_la1
22:
 movbu (ub_st),d0
 cmp 0,d0
 beq 23f
 movbu (ub_src),d0
 cmp 3,d0
 bne 23f
 LGF lg_la2
23:
 movbu (ub_pend),d0
 cmp 0,d0
 beq 24f
 LGF lg_la3
24:
 movbu (cm_pend),d0
 cmp 0,d0
 beq 25f
 LGF lg_la4
25:
 movbu (ss_dirty),d0
 cmp 0,d0
 beq 26f
 LGF lg_la5
26:
 movbu (rc_pend),d0
 cmp 0,d0
 beq 27f
 LGF lg_la6
27:
 mov (ss_nm),d0
 cmp 0,d0
 beq 28f
 LGF lg_la7
28:
 cmp 0,d3
 bne 29f
 mov (lg_ft + 20 * LG_NF - 8),d0   /* the last file's found word: 0 until lg_chk is through */
 cmp 0,d0
 bne 30f
 LGS lg_la9
 bra 29f
30:
 LGS lg_la8
29:
 ret [d2,d3,a2,a3],24

/* lg_diag: `call lg_diag,[d2,d3,a2,a3],24`: DIAG: each feature's counters, a line each. The Fn lever's are first: up to
 * 32 lines of events. */
lg_diag:
 LGS lg_dh
 call fnl_log,[d2,d3,a2,a3],24     /* #31 fl2: Fn lever flips, Drive / Subject Detection kept and put back (fnlever.s).
                                   * First: its newest events are last, and a full report cuts the end */
 LGS tg_l1                        /* better grain g1: our grain tiles */
 mov (tg_n),d0
 LGD
 LGS tg_l2
 mov (tg_nb),d0
 LGD
 LGS tg_l3
 movbu (tg_w),d0
 LGD
 LGS tg_l4
 mov (tg_ms),d0
 LGD
 LGS tg_l5                        /* g3: tiles made the fast way */
 mov (tg_nf),d0
 LGD
 call fd_log,[d2,d3],12           /* #91: Low ISO Processing and the photos given the Detail processing (ext4) */
 call ds_log,[d2,d3,a2,a3],24      /* Dial Swap: on / off, presses (dialswap.s) */
 call pm_log,[d2,d3,a2,a3],24      /* #137 Picture Mode on a button: presses, opened (pmbtn.s) */
 call ls_log,[d2,d3,a2,a3],24      /* Lowest S/S on a dial: its value, steps (minss.s) */
 call cv_glog,[d2,d3,a2,a3],24     /* camera test 2: the Curves title's guide object (rgbcurves.inc cv_gfd) */
 LGS gs1_t1                        /* glow-shots-1: shot timing (ms) */
 mov (lg_pms),d0
 LGD
 LGS gs1_t2
 mov (lg_pmx),d0
 LGD
 LGS gs1_t3
 mov (lg_pme),d0
 LGD
 LGS gs1_t7
 mov (lg_bus),d0
 LGD
 LGS gs1_t8
 mov (lg_bmx),d0
 LGD
 LGS gs1_t4
 mov (lg_wms),d0
 LGD
 LGS gs1_t2
 mov (lg_wmx),d0
 LGD
 LGS gs1_t5
 mov (pt_n),d0
 LGD
 LGS gs1_t6
 mov (pt_us),d0
 call lg_ums,[],0
 LGD
 LGS gs1_t2
 mov (pt_mx),d0
 call lg_ums,[],0
 LGD
 LGS gs1_t9
 mov (pt_mn),d0
 LGD
 LGS gs1_ta
 mov (pt_gn),d0
 LGD
 LGS gs2_t1                       /* glow-shots-2: Halation's last photo, per pass */
 mov (hl_ma),d0
 LGD
 LGS gs2_t2
 mov (hl_mb),d0
 LGD
 LGS gs2_t3
 mov (hl_mc),d0
 LGD
 LGS gs2_t4
 mov (hl_lyn),d0
 LGD
 LGS gs2_t6
 mov (hl_lym),d0
 LGD
 call lg_hlx,[d2,d3,a2,a3],20     /* r4: Halation's longest photo and longest single pause */
 call lg_gp,[d3],8
 cmp 0,a2
 beq 1f
 call pi_txt,[d2,d3,a2,a3],24     /* peaking from the menu's line, then Film ISO's (isocard.s) */
1:
 call cr_txt,[d2,d3,a2,a3],24     /* the crop (crop.s) */
 call hz_txt,[d2,d3,a2,a3],24     /* #167 lv3: the level (level.s) */
 ret [d2,d3,a2,a3],24

/* lg_cnow: `call lg_cnow,[d2,d3,a2,a3],24`: CAMERA: the newest event's values (lg_cam) and the cached ones (lg_crf). */
lg_cnow:
 call lg_new,[],0
 LGS lg_z0
 movhu (16,a3),d0
 exth d0
 call lg_tv,[d2,d3],12
 LGS lg_z0b
 movhu (18,a3),d0
 exth d0
 call lg_av,[d2,d3],12
 LGS lg_z1
 mov (lg_cv + 4 * CI_TVS),d0
 mov lg_tv,a0
 call lg_gxv,[d2,d3],12
 LGS lg_z1b
 mov (lg_cv + 4 * CI_AVS),d0
 mov lg_av,a0
 call lg_gxv,[d2,d3],12
 LGS lg_z2
 movhu (20,a3),d0
 call lg_iso,[d2,d3],12
 LGS lg_z2b
 movhu (22,a3),d0
 exth d0
 call lg_ev,[d2,d3],12
 LGS lg_z2c
 mov (lg_cv + 4 * CI_FC),d0
 mov lg_ev,a0
 call lg_gxv,[d2,d3],12
 LGS lg_z3                        /* white balance */
 movbu (24,a3),d0
 movbu (25,a3),d1
 call lg_wbn,[d2,d3],12
 LGS lg_z3a
 movbu (24,a3),d0
 LGD
 LGS lg_z3b
 LGC CI_KEL
 LGS lg_z3c
 LGC CI_MWB
 LGS lg_z4                        /* the rest, as the camera's codes */
 movhu (26,a3),d0
 call lg_dvh,[d2,d3],12
 LGS lg_z4b
 movhu (28,a3),d0
 call lg_dvh,[d2,d3],12
 LGS lg_z4c
 LGC CI_AFT
 LGS lg_z4d
 LGC CI_FACE
 LGS lg_z4e
 LGC CI_MET
 LGS lg_z5
 LGC CI_FL
 LGS lg_z5b
 LGC CI_IS
 LGS lg_z5c
 LGC CI_ASP
 LGS lg_z5d
 movhu (30,a3),d0
 call lg_dvh,[d2,d3],12
 LGS lg_z5e
 LGC CI_VQ
 LGS lg_z5f
 LGC CI_HS
 LGS lg_z6                        /* the Fn lever, the arrow pad */
 LGC CI_LEV
 LGS lg_z6b
 mov (lg_cv + 4 * CI_PAD),d0
 call lg_pad,[d2,d3],12
 LGS lg_z6c
 mov (lg_cv + 4 * CI_MPAD),d0
 call lg_pad,[d2,d3],12
 LGS lg_qt
 LGS lg_z7                        /* the screen */
 movhu (32,a3),d0
 mov d0,d2
 call lg_scr,[d2,d3],12
 LGS lg_z7b
 mov d2,d0
 call lg_h4,[],0
 ret [d2,d3,a2,a3],24

/* lg_btn: `call lg_btn,[d2,d3,a2,a3],24`: BUTTONS from lg_cv: photo and video buttons, our Creative Dial
 * rows, the dial functions in P / A / S / M for both Fn lever positions. */
lg_btn:
 LGS lg_b0
 mov CI_BTN,d2                    /* photo buttons */
 mov lg_bn,a3
 mov 11,d3
 call lg_bl,[d2,d3,a2,a3],24
 LGS lg_b1                        /* video buttons */
 mov CI_MBTN,d2
 mov lg_bn,a3
 mov 11,d3
 call lg_bl,[d2,d3,a2,a3],24
 LGS lg_b2                        /* the Creative Dial rows (ours: DV1 + 0 Normal, 1 CRT, 2 ART, 3 COLOR, 4 MONO) */
 clr d2
1:
 cmp 0,d2
 beq 2f
 LGS lg_cm
2:
 mov d2,d0
 asl2 d0
 mov lg_dpn,a0
 add d0,a0
 mov (a0),a0
 call lg_s,[],0
 LGS lg_sp
 mov d2,d0
 add CI_DROW,d0
 asl2 d0
 mov lg_cv,a0
 add d0,a0
 mov (a0),d0
 mov lg_dash,a0
 cmp -1,d0
 beq 4f
 add -3900,d0                     /* DV1: 0 Normal, 1 CRT, 2 ART, 3 COLOR, 4 MONO */
 cmp 5,d0
 bcs 3f
 clr d0
3:
 asl2 d0
 mov lg_dvn,a0
 add d0,a0
 mov (a0),a0
4:
 call lg_s,[],0
 inc d2
 cmp 4,d2
 bcs 1b
 LGS lg_qt
 LGS lg_b3                        /* dials, lever position 1, then 2 */
 mov CI_DIAL,d2
 call lg_dl,[d2,d3,a2,a3],24
 LGS lg_qt
 LGS lg_b4
 mov CI_DIAL + 2,d2
 call lg_dl,[d2,d3,a2,a3],24
 LGS lg_qt
 ret [d2,d3,a2,a3],24

/* lg_bl: `call lg_bl,[d2,d3,a2,a3],24`, d2 = the first lg_cv index, a3 = the names (pointers), d3 = how many ->
 * a name="function" pair each */
lg_bl:
1:
 LGS lg_sp
 mov (a3),a0
 call lg_s,[],0
 LGS lg_eq
 mov d2,d0
 asl2 d0
 mov lg_cv,a0
 add d0,a0
 mov (a0),d0
 call lg_fn,[d2,d3],12
 LGS lg_qt
 inc d2
 inc4 a3
 add -1,d3
 bne 1b
 ret [d2,d3,a2,a3],24

/* lg_dl: `call lg_dl,[d2,d3,a2,a3],24`, d2 = lg_cv index of P's front dial at this lever position -> "P a / b, A ...,
 * S ..., M ..." (lg_cid: P, A, S, M, each 1 front, 1 rear, 2 front, 2 rear). */
lg_dl:
 clr d3
1:
 cmp 0,d3
 beq 2f
 LGS lg_cm
2:
 mov d3,d0
 asl2 d0
 mov lg_dmn,a0
 add d0,a0
 mov (a0),a0
 call lg_s,[],0
 LGS lg_sp
 mov d2,d0
 asl2 d0
 mov lg_cv,a0
 add d0,a0
 mov (a0),d0
 call lg_fn,[d2,d3],12
 LGS lg_sl2
 mov d2,d0
 inc d0
 asl2 d0
 mov lg_cv,a0
 add d0,a0
 mov (a0),d0
 call lg_fn,[d2,d3],12
 add 4,d2
 inc d3
 cmp 4,d3
 bcs 1b
 ret [d2,d3,a2,a3],24

/* lg_pic: `call lg_pic,[d2,d3],12`, a0 = an lg_ring entry -> "FILM n", "COLOR k", or the dial family and the picture
 * mode's number. */
lg_pic:
 mov a0,d2
 movbu (11,a0),d0
 cmp 4,d0
 bcc 3f
 movbu (10,a0),d3
 cmp 0,d3
 beq 2f
 LGS lg_film0
 mov d3,d0
 LGD
 bra 9f
2:
 LGS lg_col
 mov d2,a0
 movbu (11,a0),d0
 inc d0
 LGD
 bra 9f
3:
 movhu (12,a0),d0
 call lg_fm,[d2,d3],12
 LGS lg_sp
 mov d2,a0
 mov (4,a0),d0
 LGD
9:
 ret [d2,d3],12

/* lg_scr: `call lg_scr,[d2,d3],12`, d0 = the GUI state (child << 8 | parent, as GUI_STATE) -> a short name. */
lg_scr:
 mov d0,d2
 mov d0,d1
 lsr 8,d1
 and 255,d0
 mov lg_g7,a0
 cmp 1,d0
 bne 1f
 mov lg_g1b,a0
 cmp 8,d1
 bne 8f
 mov lg_g1,a0
 bra 8f
1:
 cmp 2,d0
 bne 2f
 mov lg_g2,a0
 bra 8f
2:
 cmp 3,d0
 beq 21f
 cmp 11,d0
 bne 3f
21:
 mov lg_g3,a0
 bra 8f
3:
 cmp 4,d0
 bne 4f
 mov lg_g4,a0
 cmp 0x18,d1
 bne 31f
 mov lg_g4p,a0
 bra 8f
31:
 cmp 0x17,d1
 bne 32f
 mov lg_g4w,a0
 bra 8f
32:
 cmp 0x16,d1
 bne 8f
 mov lg_g4q,a0
 bra 8f
4:
 cmp 5,d0
 bcs 5f
 cmp 8,d0
 bcc 5f
 mov lg_g5,a0
 bra 8f
5:
 cmp 12,d0
 bne 8f
 mov lg_g6,a0
8:
 call lg_s,[],0
 ret [d2,d3],12

/* lg_nth: `call lg_nth,[],0`, a0 = NUL-separated strings, d0 = an index -> a0 = that string (uses d0, d1). */
lg_nth:
1:
 cmp 0,d0
 beq 3f
2:
 movbu (a0),d1
 inc a0
 cmp 0,d1
 bne 2b
 add -1,d0
 bra 1b
3:
 ret [],0

/* lg_tv: `call lg_tv,[d2,d3],12`, d0 = shutter as APEX Tv x 256 (signed) -> the nearest 1/3 step, 60" .. 1/32000. */
lg_tv:
 mov d0,d2
 cmp -32768,d2                    /* 0x8000: not worked out yet */
 bne 0f
 LGS lg_dash
 bra 9f
0:
 mov d0,d1
 add d1,d0
 add d1,d0
 add 128,d0
 asr 8,d0
 add 18,d0
 cmp 64,d0
 bcc 8f
 mov lg_tvs,a0
 call lg_nth,[],0
 call lg_s,[],0
 bra 9f
8:
 LGS lg_q
 mov d2,d0
 exthu d0
 LGD
9:
 ret [d2,d3],12

/* lg_av: `call lg_av,[d2,d3],12`, d0 = aperture as APEX Av x 256 (signed) -> "f/" the nearest 1/3 step, 1.0 .. 32. */
lg_av:
 mov d0,d2
 cmp -32768,d2
 bne 0f
 LGS lg_dash
 bra 9f
0:
 mov d0,d1
 add d1,d0
 add d1,d0
 add 128,d0
 asr 8,d0
 cmp 31,d0
 bcc 8f
 mov d0,d3
 LGS lg_fs
 mov d3,d0
 mov lg_avs,a0
 call lg_nth,[],0
 call lg_s,[],0
 bra 9f
8:
 LGS lg_fq
 mov d2,d0
 exthu d0
 LGD
9:
 ret [d2,d3],12

/* lg_iso: `call lg_iso,[d2,d3],12`, d0 = the ISO setting (6): 0 Auto, else APEX Sv x 256 (ISO 100 = 1280) -> n. */
lg_iso:
 mov d0,d2
 cmp 0,d2
 bne 1f
 LGS lg_auto
 bra 9f
1:
 mov d2,d0
 add -1280,d0
 mov d0,d1
 add d1,d0
 add d1,d0
 add 128,d0
 asr 8,d0
 add 2,d0
 cmp 33,d0
 bcc 8f
 asl2 d0
 mov lg_isot,a0
 add d0,a0
 mov (a0),d0
 LGD
 bra 9f
8:
 LGS lg_q
 mov d2,d0
 LGD
9:
 ret [d2,d3],12

/* lg_ev: `call lg_ev,[d2,d3],12`, d0 = EV x 256 (signed) -> "+0.3", "-1.0", "0.0". */
lg_ev:
 mov d0,d2
 cmp 0,d2
 beq 3f
 blt 1f
 LGS lg_plus
 bra 3f
1:
 LGS lg_minus
 clr d0
 sub d2,d0
 mov d0,d2
3:
 mov d2,d0
 asl 3,d0
 add d2,d0
 add d2,d0
 add 128,d0
 lsr 8,d0
 clr d1
 mov d1,mdr
 mov 10,d1
 divu d1,d0
 mov mdr,d3
 LGD
 LGS lg_dot
 mov d3,d0
 LGD
 ret [d2,d3],12

/* lg_wbn: `call lg_wbn,[d2,d3],12`, d0 = the WB mode (1578: lg_wbt; 9 Custom), d1 = Custom WB / 100 K -> its name. */
lg_wbn:
 mov d0,d2
 mov d1,d3
 cmp 9,d2
 bne 1f
 LGS lg_cwb
 mov d3,d0
 mov 100,d1
 mul d1,d0
 LGD
 LGS lg_kk
 bra 9f
1:
 mov lg_wbt,a0
2:
 mov (a0),d1
 cmp -1,d1
 beq 3f
 cmp d1,d2
 beq 4f
 add 8,a0
 bra 2b
3:
 LGS lg_wbq
 mov d2,d0
 LGD
 bra 9f
4:
 mov (4,a0),a0
 call lg_s,[],0
9:
 ret [d2,d3],12

/* lg_fn: `call lg_fn,[d2,d3],12`, d0 = a button / dial function code -> its name (lg_fnt), else "[n]". */
lg_fn:
 mov d0,d2
 cmp -1,d2
 bne 0f
 LGS lg_dash
 bra 9f
0:
 mov lg_fnt,a0
1:
 mov (a0),d1
 cmp 0,d1
 beq 2f
 cmp d1,d2
 beq 3f
 add 8,a0
 bra 1b
2:
 LGS lg_lb0
 mov d2,d0
 LGD
 LGS lg_rb
 bra 9f
3:
 mov (4,a0),a0
 call lg_s,[],0
9:
 ret [d2,d3],12

/* lg_pad: `call lg_pad,[d2,d3],12`, d0 = the arrow-pad mode (158 / 1279): 0 Off, 1 [.:.] (AF target), 2 Direct. */
lg_pad:
 mov d0,d2
 cmp -1,d2
 bne 0f
 LGS lg_dash
 bra 9f
0:
 cmp 3,d2
 bcc 8f
 mov d2,d0
 mov lg_pads,a0
 call lg_nth,[],0
 call lg_s,[],0
 bra 9f
8:
 LGS lg_lb0
 mov d2,d0
 LGD
 LGS lg_rb
9:
 ret [d2,d3],12

/* lg_dv: `call lg_dv,[d2,d3],12`, d0 -> decimal, "-" for -1 (not read yet). lg_dvh: the same for a u16 (0xffff). */
lg_dv:
 cmp -1,d0
 bne 1f
 LGS lg_dash
 bra 9f
1:
 LGD
9:
 ret [d2,d3],12
lg_dvh:
 cmp 0xffff,d0
 bne 1f
 LGS lg_dash
 bra 9f
1:
 LGD
9:
 ret [d2,d3],12

/* lg_gx: `call lg_gxv,[d2,d3],12`, d0 = a cached value (-1: not read yet), a0 = lg_tv, lg_av or lg_ev -> that, or "-". */
lg_gxv:
 cmp -1,d0
 bne 1f
 LGS lg_dash
 bra 9f
1:
 exth d0
 cmp lg_tv,a0
 bne 2f
 call lg_tv,[d2,d3],12
 bra 9f
2:
 cmp lg_av,a0
 bne 3f
 call lg_av,[d2,d3],12
 bra 9f
3:
 call lg_ev,[d2,d3],12
9:
 ret [d2,d3],12

/* Kept section text (dl8): STARTUP, CUSTOM MODES and BUTTONS change rarely, so each is made only when its
 * inputs (a key of words: lg_kstb / lg_kcmb / lg_kbtb) differ from the last time, and otherwise copied by words from
 * its kept text (ext11). A section starts and ends on a 4-byte boundary (spaces at the ends of lines). */
lg_al4:                           /* `call lg_al4,[],0`: spaces up to a 4-byte boundary (uses d0, d1, a1) */
 mov (lg_cur),a1
 mov 32,d0
1:
 mov a1,d1
 and 3,d1
 beq 2f
 movbu d0,(a1)
 inc a1
 bra 1b
2:
 mov a1,(lg_cur)
 ret [],0
lg_kw:                            /* `call lg_kw,[],0`: d1 words from a0 to a1 (uses d0, d1, a0, a1) */
 cmp 0,d1
 beq 2f
1:
 mov (a0),d0
 mov d0,(a1)
 inc4 a0
 inc4 a1
 add -1,d1
 bne 1b
2:
 ret [],0

/* lg_kc: `call lg_kc,[d2,d3,a2,a3],24`, a3 = a section record {+0 key words, +4 saved key, +8 kept text, +12 room,
 * +16 kept length (0: none)}, lg_key = the key now -> d0 1 when the kept text was copied; else 0 (lg_scs = here). */
lg_kc:
 call lg_al4,[],0
 mov (lg_cur),a1
 mov a1,(lg_scs)
 mov (16,a3),d2
 cmp 0,d2
 beq 8f
 mov (a3),d3
 mov (4,a3),a0
 mov lg_key,a2
1:
 mov (a0),d0
 mov (a2),d1
 cmp d1,d0
 bne 8f
 inc4 a0
 inc4 a2
 add -1,d3
 bne 1b
 mov a1,d0
 add d2,d0
 cmp lg_bend - LG_ENDR,d0
 bhi 8f
 mov (8,a3),a0
 mov d2,d1
 lsr 2,d1
 call lg_kw,[],0
 mov a1,(lg_cur)
 mov 1,d0
 ret [d2,d3,a2,a3],24
8:
 clr d0
 ret [d2,d3,a2,a3],24

/* lg_ks: `call lg_ks,[d2,d3,a2,a3],24`, a3 = the section record: keeps the text made since lg_scs and lg_key (not when
 * it reached the buffer's end or is longer than its room). */
lg_ks:
 call lg_al4,[],0
 clr d0
 mov d0,(16,a3)
 mov (lg_cur),d2
 cmp lg_bend - LG_ENDR,d2
 bcc 9f
 mov (lg_scs),a0
 mov a0,d0
 sub d0,d2                        /* its length */
 mov (12,a3),d0
 cmp d0,d2
 bhi 9f
 mov (8,a3),a1
 mov d2,d1
 lsr 2,d1
 call lg_kw,[],0
 mov lg_key,a0
 mov (4,a3),a1
 mov (a3),d1
 call lg_kw,[],0
 mov d2,(16,a3)
9:
 ret [d2,d3,a2,a3],24

lg_stc:                           /* `call lg_stc,[d2,d3,a2,a3],24`: STARTUP (lg_top), kept */
 call lg_kstb,[d2,d3,a2,a3],24
 mov lg_sst,a3
 call lg_kc,[d2,d3,a2,a3],24
 cmp 0,d0
 bne 9f
 call lg_top,[d2,d3,a2,a3],24
 mov lg_sst,a3
 call lg_ks,[d2,d3,a2,a3],24
9:
 ret [d2,d3,a2,a3],24
lg_cmc:                           /* `call lg_cmc,[d2,d3,a2,a3],24`: CUSTOM MODES (cm_txt), kept */
 call lg_kcmb,[d2,d3,a2,a3],24
 mov lg_scm,a3
 call lg_kc,[d2,d3,a2,a3],24
 cmp 0,d0
 bne 9f
 call cm_txt,[d2,d3,a2,a3],24
 mov lg_scm,a3
 call lg_ks,[d2,d3,a2,a3],24
9:
 ret [d2,d3,a2,a3],24
lg_btc:                           /* `call lg_btc,[d2,d3,a2,a3],24`: BUTTONS (lg_btn), kept; a line only until
                                   * lg_crf has read them all once (else the text changed at every event meanwhile) */
 mov (lg_cful),d0
 cmp 0,d0
 bne 1f
 LGS lg_b5
 bra 9f
1:
 mov lg_cv + 4 * CI_BTN,a0
 mov lg_key,a1
 mov KBT_W,d1
 call lg_kw,[],0
 mov lg_sbt,a3
 call lg_kc,[d2,d3,a2,a3],24
 cmp 0,d0
 bne 9f
 call lg_btn,[d2,d3,a2,a3],24
 mov lg_sbt,a3
 call lg_ks,[d2,d3,a2,a3],24
9:
 ret [d2,d3,a2,a3],24

/* lg_kstb: `call lg_kstb,[d2,d3,a2,a3],24`: STARTUP's inputs -> lg_key (KST_W words): STATE, P's LOOKS / EDITS /
 * code block / guide pictures / NAMES pointers, tg_ptr, the films block's state, each card file's {found, CRC}. */
lg_kstb:
 mov lg_key,a3
 movhu (STATE),d0
 mov d0,(a3)
 call lg_gp,[d3],8
 clr d0
 mov d0,(4,a3)
 mov d0,(8,a3)
 mov d0,(12,a3)
 mov d0,(16,a3)
 mov d0,(20,a3)
 cmp 0,a2
 beq 1f
 mov (LPTR,a2),d0
 mov d0,(4,a3)
 mov (TORG,a2),d0
 mov d0,(8,a3)
 mov (XPTR,a2),d0
 mov d0,(12,a3)
 mov (GPTR,a2),d0
 mov d0,(16,a3)
 mov (NPTR,a2),d0
 mov d0,(20,a3)
1:
 mov (tg_ptr),d0
 mov d0,(24,a3)
 movbu (ub_st),d0
 mov d0,(28,a3)
 movbu (ub_src),d0
 mov d0,(32,a3)
 movbu (ub_ok0),d0
 mov d0,(36,a3)
 movbu (ub_ok),d0
 mov d0,(40,a3)
 mov (ub_gen0),d0
 mov d0,(44,a3)
 mov lg_ft,a0
 add 48,a3
 mov LG_NF,d1
2:
 mov (12,a0),d0
 mov d0,(a3)
 mov (16,a0),d0
 mov d0,(4,a3)
 add 20,a0
 add 8,a3
 add -1,d1
 bne 2b
 movbu (ck_have),d0               /* v0.30 test 10: CURVES.BIN */
 movbu (ck_st),d1
 asl 8,d1
 or d1,d0
 mov d0,(a3)
 mov (ck_nm),d0
 mov d0,(4,a3)
 ret [d2,d3,a2,a3],24

/* lg_kcmb: `call lg_kcmb,[d2,d3,a2,a3],24`: CUSTOM MODES' inputs -> lg_key (KCM_W words): the records' flags, the
 * Save Settings read, OM3C in RAM, OM3S's kept / to-build bytes, the counters, the last 8 mode changes. (Its "after
 * event N" also follows lg_n, which only matters past 256 events.) */
lg_kcmb:
 mov lg_key,a1
 movbu (cm_v0),d0
 movbu (ss_v0),d1
 asl 8,d1
 or d1,d0
 movbu (ss_cur),d1
 asl 16,d1
 or d1,d0
 movbu (ss_ph),d1
 asl 24,d1
 or d1,d0
 mov d0,(a1)
 movbu (cm_code),d0
 movbu (rc_ti),d1
 asl 8,d1
 or d1,d0
 mov d0,(4,a1)
 add 8,a1
 mov lg_cv,a0                     /* Save Settings C1..C5 */
 mov 5,d1
 call lg_kw,[],0
 mov cm_ram,a0
 mov 12,d1                        /* CM_LEN / 4 */
 call lg_kw,[],0
 mov (ss_ram + 12),d0
 mov d0,(a1)
 mov (cm_na),d0
 mov d0,(4,a1)
 mov (cm_sw),d0
 mov d0,(8,a1)
 mov (cm_pms),d0
 mov d0,(12,a1)
 mov (ss_ntr),d0
 mov d0,(16,a1)
 mov (ss_nl),d0
 mov d0,(20,a1)
 mov (ss_ng),d0
 mov d0,(24,a1)
 mov (ss_np),d0
 mov d0,(28,a1)
 mov (ss_nab),d0
 mov d0,(32,a1)
 mov (ss_ne),d0
 mov d0,(36,a1)
 mov (ss_nm),d0
 mov d0,(40,a1)
 mov (ss_ml),d0
 mov d0,(44,a1)
 clr d0                           /* v0.30 test 12: was our first #54 fix's count (rc_turn), replaced by PR #59 */
 mov d0,(48,a1)
 add 52,a1
 mov rc_tr,a0
 mov 8,d1
 call lg_kw,[],0
 ret [d2,d3,a2,a3],24

/* lg_gsn: `call lg_gsn,[d2,d3,a2,a3],24` (better grain g2): NOW's "Film Grain on COLOR 1-4: Off, 3 Medium, ..." (each
 * COLOR's strength 1..5 and Grain Size from gs_eff; Off when its level is 0). */
lg_gsn:
 LGS lg_gz0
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
 call gs_eff,[d2,d3,a2],16        /* d0 strength, d1 size */
 cmp 0,d0
 bne 3f
 LGS lg_gz1
 bra 4f
3:
 mov d1,d2
 LGD
 LGS lg_sp
 mov d2,d0
 mov lg_gw,a0
 call lg_nth,[],0
 call lg_s,[],0
4:
 inc d3
 cmp 4,d3
 bcs 1b
9:
 LGS lg_qt
 ret [d2,d3,a2,a3],24

/* lg_ckn: `call lg_ckn,[d2,d3,a2,a3],24` (v0.30 test 10): NOW's curves and mix: each COLOR's slot against the
 * built-in of its film (CURVES.BIN, ck_bik; as test 9's ck_txt), then the picture mode's COLOR's 15 curve values (R, G,
 * B x 5 points), its 6 mix values and whether each part follows its film's built-in (the slot's flags). */
lg_ckn:
 LGS lg_q0
 clr d2
1:
 cmp 0,d2
 beq 2f
 LGS lg_cm
2:
 mov d2,d0
 call ck_bik,[],4
 mov a0,a3
 mov d2,d0
 call cv_lk,[],0
 mov a0,a2
 mov a3,a1
 mov 24,d1                        /* card grain: the curves and mix only (the built-in's G is after them) */
 call ck_cmp,[d2],8
 mov d0,d3                        /* 1: differs from its film's built-in */
 mov a2,a0
 mov 24,d1
 call ck_nz,[],0                  /* 1: has values */
 add d0,d0
 add d3,d0
 mov lg_qw,a0
 call lg_nth,[],0
 call lg_s,[],0
 inc d2
 cmp 4,d2
 bcs 1b
 LGS lg_qt
 call lg_new,[],0                 /* the picture mode's COLOR */
 movbu (11,a3),d2
 cmp 4,d2
 bcc 9f
 LGS lg_q1
 mov d2,d0
 inc d0
 LGD
 mov d2,d0
 call cv_lk,[],0
 mov a0,a2
 clr d3
3:
 mov lg_sp,a0
 cmp 0,d3
 bne 31f
 mov lg_q2,a0
 bra 34f
31:
 cmp 5,d3
 bne 32f
 mov lg_q3,a0
 bra 34f
32:
 cmp 10,d3
 bne 33f
 mov lg_q4,a0
 bra 34f
33:
 cmp 15,d3
 bne 34f
 mov lg_q5,a0
34:
 call lg_s,[],0
 mov lg_qo,a0
 add d3,a0
 movbu (a0),d0
 mov a2,a0
 add d0,a0
 movbu (a0),d0
 extb d0
 call lg_sd,[d2,d3],12
 inc d3
 cmp 21,d3
 bcs 3b
 movbu (24,a2),d2                 /* the flags: bit 0 the curves, bit 1 the mix follow the film; bit 7 set */
 btst 0x80,d2
 bne 35f
 LGS lg_q8
 bra 9f
35:
 LGS lg_q6
 mov d2,d0
 and 1,d0
 LGY
 LGS lg_q7
 mov d2,d0
 and 2,d0
 LGY
9:
 ret [d2,d3,a2,a3],24

/* lg_sd: `call lg_sd,[d2,d3],12`, d0 (signed) -> decimal with a "-" when below 0. */
lg_sd:
 cmp 0,d0
 bge 1f
 mov d0,d2
 LGS lg_minus
 clr d0
 sub d2,d0
1:
 LGD
 ret [d2,d3],12

/* lg_h4: `call lg_h4,[],0`: d0 -> 4 hex digits (uses d0, d1, a0, a1). */
lg_h4:
 mov (lg_cur),a1
 mov (lg_lim),d1
 cmp d1,a1
 bcc 3f
 asl 16,d0
 mov 4,a0
1:
 mov d0,d1
 lsr 28,d1
 cmp 10,d1
 bcs 2f
 add 7,d1
2:
 add 48,d1
 movbu d1,(a1)
 inc a1
 asl 4,d0
 add -1,a0
 cmp 0,a0
 bne 1b
 mov a1,(lg_cur)
3:
 ret [],0


lg_chk:                           /* `call lg_chk,[d2,d3,a2,a3],40`: each lg_ft file -> found 1 missing / 2 there, and
                                   * its header's CRC word (+8). Frame: (0) call slot, (4) handle */
 mov lg_ft,a3
 mov LG_NF,d3
1:
 mov (a3),a0
 mov lg_mr,a1
 call fopen,[],4
 mov 1,d0
 cmp 0,a0
 beq 2f
 mov a0,(4,sp)
 clr d0
 mov d0,(lg_hdr+8)
 mov 1,d0
 mov 16,d1
 mov lg_hdr,a0
 mov (4,sp),a1
 call fread,[d2,d3,a2,a3],24
 mov (4,sp),a0
 call fclose,[d2,a2,a3],16
 mov (lg_hdr+8),d0
 mov d0,(16,a3)
 mov 2,d0
2:
 mov d0,(12,a3)
 add 20,a3
 add -1,d3
 cmp 0,d3
 bne 1b
 ret [d2,d3,a2,a3],40
lg_vd:                            /* `call lg_vd,[],0`: a3 = lg_ft row, a2 = P or 0 -> d0 verdict (lg_vt) */
 mov (12,a3),d0
 cmp 0,d0
 bne 10f
 mov 12,d0
 ret [],0
10:
 mov (4,a3),d1                    /* films in camera memory: LOOKS / EDITS / BUNDLES when the camera has its block */
 cmp 3,d1
 bcs 20f
 movbu (ub_ok),d0
 cmp 0,d0
 beq 20f
 mov (12,a3),d0
 cmp 2,d0
 beq 21f
 mov 9,d0                         /* not on the card: normal */
 ret [],0
21:
 mov 10,d0                        /* LOOKS.BIN on the card */
 cmp 3,d1
 beq 22f
 mov 11,d0                        /* EDITS / BUNDLES on the card: not used */
22:
 ret [],0
20:
 mov (12,a3),d0
 mov (4,a3),d1
 cmp 2,d0
 beq 1f
 mov 1,d0                         /* missing */
 cmp 4,d1
 bne 9f
 mov 7,d0                         /* the camera's own file: not made yet */
 bra 9f
1:
 cmp 4,d1
 bne 2f
 mov 6,d0
 bra 9f
2:
 cmp 3,d1
 bcc 4f
 cmp 0,d1
 beq 4f
 mov (16,a3),d0                   /* LABELS / TONES: the header checksum vs this build's copy (TONES loads only */
 mov (8,a3),d1                    /* after LOOKS, so its own content decides, not whether it is loaded) */
 cmp d1,d0
 beq 8f
 mov (4,a3),d1
 cmp 2,d1
 bne 3f
 mov (tg_ptr),d0                  /* a different TONES.BIN the camera refused */
 cmp 0,d0
 beq 7f
3:
 mov 3,d0
 bra 9f
4:
 cmp 0,a2
 bne 5f
 mov 8,d0
 bra 9f
5:
 cmp 3,d1
 bne 6f
 mov (LPTR,a2),d0                 /* LOOKS.BIN: loaded = valid */
 cmp 0,d0
 beq 7f
 mov 5,d0
 bra 9f
6:
 mov (GPTR,a2),d0                 /* GUIDES.BIN: pictures loaded = valid; code block = same build (x_load's tag) */
 cmp 0,d0
 beq 7f
 mov (XPTR,a2),d0
 cmp 0,d0
 bne 8f
 mov 2,d0
 bra 9f
7:
 mov 4,d0
 bra 9f
8:
 clr d0
9:
 ret [],0

/* lg_mode: `call lg_mode,[],0` -> d0 the mode's code (the settings object +24 behind the manager's handle: P 1, A 2,
 * S 3, M 4, B 62, C1..C5 53..57, video / S&Q 10 (om-emu); 0 not known yet), d1 the mode dial's position (0 S, 1 A, 2 P,
 * 3..7 C5..C1, 8 B, 9 M) | the photo / movie / S&Q switch (2 / 1 / 0) << 4. Reads only. Uses d0, d1, a0. */
lg_mode:
 movbu (UI_PSW),d1
 asl 4,d1
 movbu (UI_DIAL),d0
 and 15,d0
 or d0,d1
 clr d0
 mov (rc_in),a0
 cmp 0,a0
 beq 1f
 movbu (24,a0),d0
1:
 ret [],0

/* lg_mn: `call lg_mn,[d2,d3],12`: d0 = a mode's code, d1 = as lg_mode -> its name: from the code when it names one,
 * else from the mode dial's position; " video" / " S&Q" after it by the switch. */
lg_mn:
 mov d0,d2
 mov d1,d3
 cmp 53,d2
 bcs 1f
 cmp 58,d2
 bcc 1f
 LGS lg_mC
 mov d2,d0
 add -52,d0
 LGD
 bra 5f
1:
 cmp 1,d2
 bcs 3f
 cmp 5,d2
 bcc 2f
 mov d2,d0
 add -1,d0
 asl2 d0
 mov lg_cpt,a0
 add d0,a0
 mov (a0),a0
 call lg_s,[],0
 bra 5f
2:
 cmp 62,d2
 bne 3f
 LGS lg_mB
 bra 5f
3:
 mov d3,d0
 and 15,d0
 cmp 10,d0
 bcc 4f
 asl2 d0
 mov lg_dpt,a0
 add d0,a0
 mov (a0),a0
 call lg_s,[],0
 bra 5f
4:
 cmp 10,d2
 bne 41f
 LGS lg_mvq
 bra 6f
41:
 LGS lg_q
5:
 mov d3,d0
 lsr 4,d0
 cmp 1,d0
 bne 51f
 LGS lg_mv
 bra 6f
51:
 cmp 0,d0
 bne 6f
 LGS lg_mq
6:
 ret [d2,d3],12

/* lg_gn: `call lg_gn,[d2,d3],12`: d0 = a group (0..4 C1..C5, 5 P / A / S / M / B, else none) -> its name. */
lg_gn:
 cmp 5,d0
 bcs 1f
 bne 2f
 LGS lg_gP
 bra 9f
2:
 LGS lg_gx
 bra 9f
1:
 mov d0,d2
 LGS lg_mC
 mov d2,d0
 inc d0
 LGD
9:
 ret [d2,d3],12

/* lg_rh: `call lg_rh,[d2,d3],12`: d0 = a custom mode's Save Settings (1880 + n) -> Reset / Hold (else the number). */
lg_rh:
 cmp -1,d0
 bne 0f
 LGS lg_dash
 bra 9f
0:
 cmp 0,d0
 bne 1f
 LGS lg_rst
 bra 9f
1:
 cmp 1,d0
 bne 2f
 LGS lg_hld
 bra 9f
2:
 LGD
9:
 ret [d2,d3],12

/* lg_lk: `call lg_lk,[d2,d3],12`: d0 = COLOR k, d1 = a look (LIDX: 1..5 film 5k + n, 0 its own) -> the film's number,
 * "own", or "-". */
lg_lk:
 extb d1
 cmp 0,d1
 bne 1f
 LGS lg_own
 bra 9f
1:
 cmp 1,d1
 blt 2f
 cmp 5,d1
 bgt 2f
 mov d0,d2
 asl2 d2
 add d0,d2
 add d1,d2
 mov d2,d0
 LGD
 bra 9f
2:
 LGS lg_dash
9:
 ret [d2,d3],12

/* lg_ch: `call lg_ch,[d2,d3],12`: d0 = a group's choice (OM3C: the 901 value, FV0 + j film j, 54 / 55 / 56 / 64
 * COLOR k's own, 0 none) -> "FILM n", "COLOR k", "-" (else the number). */
lg_ch:
 mov d0,d2
 cmp 0,d2
 bne 1f
 LGS lg_dash
 bra 9f
1:
 mov d2,d0
 add -FV0,d0
 cmp 20,d0
 bcc 2f
 mov d0,d3
 LGS lg_film0
 mov d3,d0
 inc d0
 LGD
 bra 9f
2:
 mov d2,d0
 call fl_k,[],0
 cmp 0,d0
 blt 3f
 mov d0,d3
 LGS lg_col
 mov d3,d0
 inc d0
 LGD
 bra 9f
3:
 mov d2,d0
 LGD
9:
 ret [d2,d3],12

/* lg_kf: `call lg_kf,[d2,d3,a3],16`: d0 = COLOR k, a2 = P or 0, a3 = a string to put first (0: none) -> when COLOR k
 * holds a film (LIDX 1..5): a3's string, "FILM n" and its name (LOOKS +1312 + 16 j); d0 = the film j, else -1. */
lg_kf:
 mov d0,d2
 mov -1,d3
 cmp 0,a2
 beq 9f
 mov (LPTR,a2),d0
 cmp 0,d0
 beq 9f
 mov a2,a0
 add d2,a0
 movbu (LIDX,a0),d1
 extb d1
 cmp 1,d1
 blt 9f
 cmp 5,d1
 bgt 9f
 mov d2,d3
 asl2 d3
 add d2,d3
 add d1,d3
 add -1,d3                        /* j = 5k + n - 1 */
 cmp 0,a3
 beq 1f
 mov a3,a0
 call lg_s,[],0
1:
 LGS lg_film0
 mov d3,d0
 inc d0
 LGD
 mov (LPTR,a2),a0
 mov d3,d0
 asl 4,d0
 add d0,a0
 add 1312,a0
 movbu (a0),d0
 cmp 0,d0
 beq 9f
 mov (lg_cur),a1
 mov (lg_lim),d1
 cmp d1,a1
 bcc 9f
 mov 32,d0
 movbu d0,(a1)
 inc a1
 mov 16,d1
2:
 movbu (a0),d0
 cmp 0,d0
 beq 3f
 cmp 32,d0                        /* printable ASCII only */
 bcs 21f
 cmp 127,d0
 bcc 21f
 cmp 34,d0                        /* no quote: the value stands in quotes */
 beq 21f
 movbu d0,(a1)
 inc a1
21:
 inc a0
 add -1,d1
 bne 2b
3:
 mov a1,(lg_cur)
9:
 mov d3,d0
 ret [d2,d3,a3],16

/* lg_chg: `call lg_chg,[d2,d3,a2,a3],24`, a2 = P (films in), d0 = film j -> d0 1 when it is changed from how it was
 * built, as fl_fch (the camera's '*'): a film on its COLOR k -> fl_live (the camera's values now), else lg_fc (its
 * saved changes). fl_live reads the camera's 18 settings (up to ~11k instructions when nothing differs), so one COLOR
 * per write is asked again (k = lg_w & 3) and the others give their last answer for the same film (at most 3 events
 * old); a film newly on a COLOR is asked at once. */
lg_chg:
 mov d0,a3
 clr d2
 mov d0,d1
1:
 cmp 5,d1
 bcs 2f
 add -5,d1
 inc d2
 bra 1b
2:
 inc d1                           /* n; d2 = k */
 mov a2,a0
 add d2,a0
 movbu (LIDX,a0),d0
 extb d0
 cmp d1,d0
 beq 3f
 mov a3,d0
 call lg_fc,[d2,d3],12
 ret [d2,d3,a2,a3],24
3:
 mov lg_lv,a0
 add d2,a0
 movbu (a0),d0
 mov a3,d1
 inc d1
 cmp d1,d0
 bne 4f
 mov (lg_w),d0
 and 3,d0
 cmp d2,d0
 beq 4f
 mov lg_lr,a0
 add d2,a0
 movbu (a0),d0
 ret [d2,d3,a2,a3],24
4:
 call fl_live,[d2,d3,a2,a3],24
 mov lg_lr,a0
 add d2,a0
 movbu d0,(a0)
 mov lg_lv,a0
 add d2,a0
 mov a3,d1
 inc d1
 movbu d1,(a0)
 ret [d2,d3,a2,a3],24

/* lg_fc: `call lg_fc,[d2,d3],12`, a2 = P, d0 = film j -> d0 1 when its saved changes (EDITS record j, valid) differ
 * from the film as built in bytes 0..62: fl_fch's own test for a film not on its COLOR, by words when aligned. */
lg_fc:
 mov (TORG,a2),a1
 cmp 0,a1
 beq 8f
 add TWO,a1
 mov 1,d1
 asl d0,d1
 mov (12,a1),d2
 and d1,d2
 beq 8f
 mov d0,d2                        /* #86: only changes made from this build of the film (fl_fch); a1 kept */
 call nf_cur,[d2,d3,a2,a3],20
 cmp 0,d0
 beq 8f
 mov d2,d0
 mov d0,d1
 asl 6,d1
 mov d0,d2
 asl2 d2
 add d2,d1
 add 16,d1
 add d1,a1                        /* its saved changes */
 asl 6,d0
 mov (LPTR,a2),a0
 add d0,a0
 add 32,a0                        /* as built */
 mov 63,d3
 mov a0,d0
 mov a1,d1
 or d1,d0
 and 3,d0
 bne 5f
 mov 15,d3                        /* bytes 0..59 by words, then 60..62 */
1:
 mov (a0),d0
 mov (a1),d1
 cmp d1,d0
 bne 7f
 inc4 a0
 inc4 a1
 add -1,d3
 bne 1b
 mov 3,d3
5:
 movbu (a0),d0
 movbu (a1),d1
 cmp d1,d0
 bne 7f
 inc a0
 inc a1
 add -1,d3
 bne 5b
8:
 clr d0
 ret [d2,d3],12
7:
 mov 1,d0
 ret [d2,d3],12

/* lg_gp: `call lg_gp,[d3],8` -> a2 = P (the settings block), or 0. */
lg_gp:
 PVAL 1f
 ret [d3],8
1:
 mov 0,a2
 ret [d3],8

lg_s:                             /* `call lg_s,[],0`: a0 = string -> appended (uses d0, d1, a0, a1); nothing once lg_cur
                                   * is at lg_lim, so a full report never creeps into lg_pon / lg_plog (a string begun
                                   * before it may run on: lg_bend's 256 B, lg_tl's 64; the longest is 120 B) */
 mov (lg_cur),a1
 mov (lg_lim),d1
 cmp d1,a1
 bcc 2f
1:
 movbu (a0),d0
 cmp 0,d0
 beq 2f
 movbu d0,(a1)
 inc a0
 inc a1
 bra 1b
2:
 mov a1,(lg_cur)
 ret [],0
lg_nl:                            /* `call lg_nl,[],0`: CR LF, and the next line starts (uses d0, a0, a1) */
 mov (lg_cur),a1
 mov (lg_lim),d0
 cmp d0,a1
 bcc 1f
 mov 13,d0
 movbu d0,(a1)
 mov 10,d0
 movbu d0,(1,a1)
 add 2,a1
 mov a1,(lg_cur)
1:
 mov a1,(lg_ls)
 ret [],0
lg_tab:                           /* `call lg_tab,[],0`: d0 = a column -> spaces up to it in the line, at least one (uses
                                   * d0, d1, a0, a1) */
 mov (lg_ls),a0
 add d0,a0
 mov (lg_lim),d1
 cmp d1,a0
 bls 1f
 mov d1,a0
1:
 mov (lg_cur),a1
 mov 32,d0
 cmp d1,a1
 bcc 3f
 movbu d0,(a1)
 inc a1
2:
 cmp a0,a1                        /* a1 - a0 */
 bcc 3f
 movbu d0,(a1)
 inc a1
 bra 2b
3:
 mov a1,(lg_cur)
 ret [],0
lg_h:                             /* `call lg_h,[],0`: d0 -> 8 hex digits (uses d0, d1, a0, a1) */
 mov (lg_cur),a1
 mov (lg_lim),d1
 cmp a1,d1
 bcs 3f
 mov 8,a0
1:
 mov d0,d1
 lsr 28,d1
 cmp 10,d1
 bcs 2f
 add 7,d1
2:
 add 48,d1
 movbu d1,(a1)
 inc a1
 asl 4,d0
 add -1,a0
 cmp 0,a0
 bne 1b
 mov a1,(lg_cur)
3:
 ret [],0
lg_y:                             /* `call lg_y,[],0`: d0 != 0 -> "yes", else "no" */
 mov lg_yes,a0
 cmp 0,d0
 bne lg_s
 mov lg_no,a0
 bra lg_s
lg_st:                            /* `call lg_st,[d2,d3],12`: d0 = a save result -> its number and meaning */
 mov d0,d2
 LGD
 cmp 2,d2
 bcc 1f
 asl2 d2
 mov lg_stt,a0
 add d2,a0
 mov (a0),a0
 call lg_s,[],0
1:
 ret [d2,d3],12
lg_fm:                            /* `call lg_fm,[d2,d3],12`: d0 = a sid-897 family -> its name (or the number) */
 mov lg_fmt,a0
1:
 mov (a0),d1
 cmp 0,d1
 beq 2f
 cmp d1,d0
 beq 3f
 add 8,a0
 bra 1b
2:
 jmp lg_d                         /* unknown: the number (lg_d's frame is the same) */
3:
 mov (4,a0),a0
 call lg_s,[],0
 ret [d2,d3],12
lg_d:                             /* `call lg_d,[d2,d3],12`: d0 -> unsigned decimal (dl2: by divu; uses d0, d1, a0, a1,
                                   * MDR) */
 mov (lg_cur),a1
 mov (lg_lim),d1
 cmp d1,a1
 bhi 5f
 mov lg_dg + 12,a0                /* the digits, last first */
 mov 10,d2
1:
 clr d1
 mov d1,mdr
 divu d2,d0
 mov mdr,d1
 add 48,d1
 add -1,a0
 movbu d1,(a0)
 cmp 0,d0
 bne 1b
2:
 movbu (a0),d1
 movbu d1,(a1)
 inc a0
 inc a1
 cmp lg_dg + 12,a0
 bcs 2b
 mov a1,(lg_cur)
5:
 ret [d2,d3],12

 .balign 4
lg_stt:
 .long lg_s0, lg_s1
lg_n:                             /* events so far this power-on */
 .long 0
lg_w:                             /* CADLOG.TXT writes this power-on */
 .long 0
/* lg_due (v0.30.3, issue #65's comment by flrvr: with DEBUG.TXT on, the shutter fired late and bursts went on after
 * release, because the whole report was built and written to the card at every half-press and release, in the
 * shutter's own task): `call lg_due,[],0` -> d0 1 to write the file now. Every event is still noted in memory (the
 * ring, the camera's values); the file is written only at a release (never at a half-press, so the shutter is not
 * held up), and not at the release that ends a burst (2 or more photos since that half-press: the burst's end is not
 * held up either); the next qualifying release writes it, with everything noted meanwhile. Uses d0, d1. */
lg_due:
 movbu (lg_rel),d0
 cmp 0,d0
 bne 1f
 mov (lg_np),d0                   /* a half-press: no write; the photo count it starts from */
 mov d0,(lg_npp)
 clr d0
 retf [],0
1:
 mov (lg_np),d0
 mov (lg_npp),d1
 sub d1,d0
 cmp 2,d0
 bcs 2f
 clr d0                           /* a burst's release: no write */
 retf [],0
2:
 mov 1,d0
 retf [],0
 .balign 4
lg_npp:                           /* lg_np at the last half-press */
 .long 0
lg_rel:                           /* this shutter event: 0 half-press, 1 release (lg_pr) */
 .byte 0
 .balign 4
lg_ns:                            /* dl2: saves at shutter events (edits waiting before ed_trig, settings block there) */
 .long 0
lg_cur:
 .long 0
lg_lim:                           /* dl8: where lg_s / lg_d / lg_nl / lg_tab / lg_h / lg_kf stop (lg_bend, or lg_tl's) */
 .long 0
lg_np:                            /* dl8: photos this power-on (ex_fill, once per photo's EXIF) */
 .long 0
lg_cr:                            /* dl8: the next lg_cid entry lg_crf reads */
 .long 0
lg_ls:                            /* dl2: where the line began (lg_nl), for lg_tab */
 .long 0
lg_dg:
 .space 12
lg_lv:                            /* dl2: per COLOR k, the film j + 1 that lg_lr[k] answers for (0: none yet) */
 .space 4
lg_lr:                            /* dl2: per COLOR k, fl_live's last answer */
 .space 4
lg_on:
 .byte 0
lg_dty:
 .byte 0
lg_cut:                           /* 1: this report ran out of room */
 .byte 0
 .balign 4
lg_ft:                            /* {path, kind, this build's header CRC (build.py), found, header CRC} (20 B):
                                   * kind 0 GUIDES, 1 LABELS, 2 TONES, 3 LOOKS, 4 written by the camera */
 .long lg_f0, 0, 0, 0, 0
 .long lg_f1, 1, 0x4c475831, 0, 0
 .long lg_f2, 2, 0x4c475831, 0, 0
 .long lg_f3, 3, 0, 0, 0
 .long lg_f4, 4, 0, 0, 0
 .long lg_f5, 4, 0, 0, 0
 .set LG_NF, 6
lg_fmt:                           /* sid 897 family -> name */
 .long SID_COLOR_MODE, lg_n1, SID_MONO_MODE, lg_n2, SID_ART_MODE, lg_n3, SID_CRT_MODE, lg_n4, 0
lg_vt:
 .long lg_v0, lg_v1, lg_v2, lg_v3, lg_v4, lg_v5, lg_v6, lg_v7, lg_v8, lg_v9, lg_v10, lg_v11, lg_v12
lg_srt:                           /* ub_src: where the films came from */
 .long lg_r0, lg_r1, lg_r2, lg_r3
lg_cpt:                           /* mode codes 1..4 */
 .long lg_mP, lg_mA, lg_mS, lg_mM
lg_dpt:                           /* the mode dial's positions 0..9 */
 .long lg_mS, lg_mA, lg_mP, lg_mC5, lg_mC4, lg_mC3, lg_mC2, lg_mC1, lg_mB, lg_mM
lg_mm:                            /* dl8: card files that do not match (lg_sum) */
 .long 0
lg_fv:                            /* dl8: drive (3265), AF mode (289), image quality (861), -1 until read (lg_cam) */
 .long -1, -1, -1
lg_fid:
 .short SID_DRIVE, 289, 861
lg_fi:
 .byte 0
 .balign 4
lg_scs:                           /* dl8: where the section being made began (lg_kc / lg_ks) */
 .long 0
lg_pend:                          /* dl8: where the last report's text ended (0: no report yet) */
 .long 0
lg_cful:                          /* dl8: lg_crf has read every lg_cid once */
 .long 0
lg_sst:                           /* dl8: section records {key words, saved key, text, room, cached length} */
 .long KST_W, lg_kst, lg_tst, 1024, 0
lg_scm:
 .long KCM_W, lg_kcm, lg_tcm, 2048, 0
lg_sbt:
 .long KBT_W, lg_kbt, lg_tbt, 1024, 0
lg_cid:                           /* dl8: the settings lg_crf reads into lg_cv, a few per event (sget, read only):
                                   * 0..4 Save Settings C1..C5 (1880..1884); 5 metering (1), 6 flash (16), 7 flash comp
                                   * (17), 8 stabiliser (157), 9 aspect (269), 10 face / eye (1712), 11 AF target (85),
                                   * 12 video quality (2236), 13 the quick panel's item 1714, 14 movie WB (1579), 15 the
                                   * Fn lever (534), 16 / 19 the arrow pad photo / video (158 / 1279), 17 / 18 shutter /
                                   * aperture as set (1699 / 1697); 20.. photo buttons Fn, REC, |o|, CP, AF-ON, up, left,
                                   * right, down, Delete, L-Fn; 31.. the Creative Dial rows CRT, ART, COLOR, MONO; 35..
                                   * video buttons (same order); 46.. dials P, A, S, M x {lever 1 front, rear, lever 2
                                   * front, rear} (research/BUTTONS.md) */
 .short 1880, 1881, 1882, 1883, 2176, 1, 16, 17, 157, 269, 1712, 85, 2236, 1714, 1579, 534, 158, 1699, 1697, 1279
 .short 47, 48, 1292, 49, 1964, 50, 52, 53, 51, 570, 56
 .short 571, 54, 55, 1966
 .short 1272, 1273, 1278, 1274, 1965, 1280, 1282, 1283, 1281, 1276, 1291
 .short 70, 71, 1302, 1303, 72, 73, 1306, 1307, 74, 75, 1304, 1305, 76, 77, 1308, 1309
 .short 107                       /* 62: Custom WB, K */
 .balign 4
lg_cv:                            /* -1 = not read yet (loaded with the image at power-on) */
 .fill LG_NC, 4, 0xffffffff
lg_bn:                            /* button names, lg_cid's order */
 .long lg_bn0, lg_bn1, lg_bn2, lg_bn3, lg_bn4, lg_bn5, lg_bn6, lg_bn7, lg_bn8, lg_bn9, lg_bn10
lg_dpn:                           /* the Creative Dial's positions */
 .long lg_n4, lg_n3, lg_n1, lg_n2
lg_dvn:                           /* a dial row's choice (DV1 + 0..4) */
 .long lg_dv0, lg_n4, lg_n3, lg_n1, lg_n2
lg_dmn:                           /* the modes of the dial functions */
 .long lg_mP, lg_mA, lg_mS, lg_mM
lg_wbt:                           /* WB (1578 / 1579) -> name (research/NOTES.md, "Film WB"); 9 Custom: lg_wb */
 .long 0, lg_wb0, 1, lg_wb1, 3, lg_wb3, 6, lg_wb6, 7, lg_wb7, 8, lg_wb8, 13, lg_wb13, 14, lg_wb14, 15, lg_wb15
 .long 16, lg_wb16, 17, lg_wb17, 18, lg_wb18, -1
lg_fnt:                           /* button / dial function codes -> name (research/BUTTONS.md; the rest as numbers) */
 .long 3200, lg_fn0, 3333, lg_fn0, 3341, lg_fn1, 9, lg_fn2, 6, lg_fn3, 16, lg_fn4, 3265, lg_fn5, 88, lg_fn6
 .long 85, lg_fn7, 3409, lg_fn8, 425, lg_fn9, 1356, lg_fn10, 3348, lg_mC1, 3457, lg_mC1, 86, lg_fn11
 .long 1697, lg_fn13, 1699, lg_fn12, 2, lg_fn1, 17, lg_fn14, 1701, lg_fn2, 1578, lg_fn3, 0
lg_isot:                          /* ISO in 1/3 steps from 64 (Sv x 256 - 1280) x 3 / 256 + 2 */
 .long 64, 80, 100, 125, 160, 200, 250, 320, 400, 500, 640, 800, 1000, 1250, 1600, 2000, 2500, 3200, 4000, 5000, 6400, 8000, 10000, 12800, 16000, 20000, 25600, 32000, 40000, 51200, 64000, 80000, 102400
lg_tvs:                           /* shutter in 1/3 steps, 60s (Tv -6) .. 1/32000 (Tv 15) */
 .ascii "60s\00050s\00040s\00030s\00025s\00020s\00015s\00013s\00010s\0008s\0006s\0005s\0004s\0003.2s\0002.5s\0002s\0001.6s\0001.3s\0001s\0001/1.3\0001/1.6\0001/2\0001/2.5\0001/3\0001/4\0001/5\0001/6\0001/8\0001/10\0001/13\0001/15\0001/20\0001/25\0001/30\0001/40\0001/50\0001/60\0001/80\0001/100\0001/125\0001/160\0001/200\0001/250\0001/320\0001/400\0001/500\0001/640\0001/800\0001/1000\0001/1250\0001/1600\0001/2000\0001/2500\0001/3200\0001/4000\0001/5000\0001/6400\0001/8000\0001/10000\0001/12800\0001/16000\0001/20000\0001/25600\0001/32000\000"
lg_avs:                           /* f-number in 1/3 steps, f/1.0 (Av 0) .. f/32 (Av 10) */
 .ascii "1.0\0001.1\0001.2\0001.4\0001.6\0001.8\0002.0\0002.2\0002.5\0002.8\0003.2\0003.5\0004.0\0004.5\0005.0\0005.6\0006.3\0007.1\0008.0\0009.0\00010\00011\00013\00014\00016\00018\00020\00022\00025\00029\00032\000"
 .balign 4
lg_hdr:
 .space 16
 .balign 16
lg_ring:                          /* 32 x 48 B {u32 number, u32 picture mode, u8 edits waiting, u8 save result (255 =
                                   * no P), u8 film 1..20 (0 = none), u8 COLOR k (255 = none), u16 the Creative Dial's
                                   * family (897), u8 the mode's code, u8 the mode dial's position | the switch << 4
                                   * (lg_mode); dl8 (lg_cam): +16 s16 shutter (4000) and +18 aperture (4001) at the
                                   * half-press, +20 ISO (6), +22 exp comp (2), +24 u8 WB (1578 / movie 1579), +25 Custom
                                   * WB / 100 K (107), +26 drive (3265), +28 AF mode (289), +30 image quality (861), +32
                                   * the screen (GUI state), +34 photos so far (lg_np),
                                   * +36 u32 ms since power-on (lg_tick), +40 u8 1 a release, 0 a half-press} */
 .space 32 * 48
lg_buf:
 .space 9216                       /* v0.30 test 10: 8192 -> 9216 (curves / CURVES.BIN / #54 lines) */
lg_bend:                          /* lg_s / lg_d / lg_kf / lg_h / lg_nl / lg_tab write nothing once at lg_bend; one
                                   * begun before it may run on, at most 117 B (lg_s's longest string) */
 .space 256
lg_pon:
 .asciz "C:\\OM3MOD\\DEBUG.TXT"
lg_plog:
 .asciz "C:\\OM3MOD\\CADLOG.TXT"
lg_pprv:                          /* #202: the last power-on's log */
 .asciz "C:\\OM3MOD\\CADPREV.TXT"
lg_mr:
 .asciz "r"
lg_mw:
 .asciz "w"
 .include "lgver.inc"
lg_t1:
 .asciz "Caduceus for OM-3 debug log\r\nlog: format=2 build=\""
lg_t1b:
 .asciz "\" uptime_s="
lg_t2:
 .asciz " events="
lg_t3:
 .asciz " writes="
lg_t3d:
 .asciz " photos="
lg_t3e:
 .asciz " mode_changes="
gs1_t1:                            /* glow-shots-1: shot timing (lg_sum) */
 .asciz "\r\nshot-timing: last_ms="
gs1_t2:
 .asciz " max_ms="
gs1_t3:
 .asciz " max_at_event="
gs1_t7:                           /* the report's build, in the shutter's task */
 .asciz "\r\nlog-build: last_us="
gs1_t8:
 .asciz " max_us="
gs1_t4:
 .asciz "\r\nlog-writes: last_ms="
gs1_t5:
 .asciz "\r\nphoto-passes: photos="
gs1_t6:
 .asciz " last_ms="
gs1_t9:
 .asciz " max_at_photo="
gs1_ta:
 .asciz " cpu_grain="
gs2_t1:                           /* glow-shots-2 */
 .asciz "\r\nhalation-last: pass_a_ms="
gs2_t2:
 .asciz " map_ms="
gs2_t3:
 .asciz " pass_c_ms="
gs2_t4:
 .asciz " pauses="
gs2_t6:
 .asciz " pause_ms="
lg_t4:
 .asciz "\r\n\r\n[STARTUP]\r\nsettings: block="
lg_found:
 .asciz "found"
lg_miss:
 .asciz "missing state="
lg_u1:
 .asciz "\r\nfilms: from=\""
lg_u0:
 .asciz "not read yet\""
lg_r0:
 .asciz "the camera"
lg_r1:
 .asciz "the card, unlike the camera's"
lg_r2:
 .asciz "the card, first time"
lg_r3:
 .asciz "none"
lg_u2:
 .asciz "\" camera_block="
lg_u3:
 .asciz "none-or-invalid"
lg_u4:
 .asciz "valid generation="
lg_k1:
 .asciz "\r\nloaded: films="
lg_k5:
 .asciz " edits="
lg_k4:
 .asciz " tones="
lg_k2:
 .asciz " guides_code="
lg_k3:
 .asciz " guide_pictures="
lg_k6:
 .asciz " names="
lg_f0:
 .asciz "C:\\OM3MOD\\GUIDES.BIN"
lg_f1:
 .asciz "C:\\OM3MOD\\LABELS.BIN"
lg_f2:
 .asciz "C:\\OM3MOD\\TONES.BIN"
lg_f3:
 .asciz "C:\\OM3MOD\\LOOKS.BIN"
lg_f4:
 .asciz "C:\\OM3MOD\\EDITS.BIN"
lg_f5:
 .asciz "C:\\OM3MOD\\BUNDLES.BIN"
lg_n1:
 .asciz "COLOR"
lg_n2:
 .asciz "MONO"
lg_n3:
 .asciz "ART"
lg_n4:
 .asciz "CRT"
lg_c0:
 .asciz "\r\ncard-files: match="
lg_c6:
 .asciz "\r\ncard-file: name="
lg_c3:
 .asciz " state=\""
lg_c4:
 .asciz "\" checksum="
lg_c5:
 .asciz " expected="
lg_v0:
 .asciz "OK"
lg_v1:
 .asciz "MISSING"
lg_v2:
 .asciz "MISMATCH: made for a different firmware build"
lg_v3:
 .asciz "MISMATCH: a different version"
lg_v4:
 .asciz "MISMATCH: damaged or the wrong format"
lg_v5:
 .asciz "OK, your own films"
lg_v6:
 .asciz "OK, written by the camera"
lg_v7:
 .asciz "not made yet"
lg_v8:
 .asciz "not checked, no settings block"
lg_v9:
 .asciz "not needed, kept in the camera"
lg_v10:
 .asciz "on the card, taken when unlike the camera's films"
lg_v11:
 .asciz "on the card, not used"
lg_v12:
 .asciz "not checked yet"
lg_w0:
 .asciz "\r\n\r\n[NOW]\r\nmode: name=\""
lg_w1:
 .asciz "\" code="
lg_w1b:
 .asciz "\" code="
lg_w2:
 .asciz " dial="
lg_w3:
 .asciz " switch="
lg_w4:
 .asciz " save_settings="
lg_w5:
 .asciz "\r\npicture: name=\""
lg_col:
 .asciz "COLOR "
lg_cm:
 .asciz ", "
lg_pmn:
 .asciz "picture mode "
lg_w6:
 .asciz "\" setting="
lg_w7:
 .asciz " dial="
lg_w8:
 .asciz "\r\nfilms: loaded=no"
lg_w9:
 .asciz "\r\ncolor"
lg_w9b:
 .asciz ": film=\""
lg_wb:
 .asciz "\r\nfilms-changed: films=\""
lg_none:
 .asciz "none"
lg_k7:
 .asciz "\r\neditor: opened="
lg_x0:
 .asciz "\r\n\r\n[SAVES]\r\nedits: waiting="
lg_k9:
 .asciz " last_result=\""
lg_nb:
 .asciz "- last_result=\"-"
lg_x1:
 .asciz "\" at_events="
lg_x2:
 .asciz "\r\nfilms-block: writes="
lg_x3:
 .asciz " generation="
lg_x4:
 .asciz " held="
lg_x5:
 .asciz " changed_byte="
lg_x6:
 .asciz "\r\ncustom-record: writes="
lg_x7:
 .asciz " held="
lg_x8:
 .asciz "\r\nper-mode-record: writes="
lg_x9:
 .asciz " waiting="
lg_xa:
 .asciz "\r\nfilms-put-back: count="
lg_xb:
 .asciz " settings_written="
lg_xc:
 .asciz " waiting="
cm_s1:
 .asciz "\r\n\r\n[CUSTOM MODES]\r\nrecords: custom_valid="
cm_s2:
 .asciz " per_mode_valid="
cm_s3:
 .asciz "\r\ngroup: name="
cm_s3b:
 .asciz " save="
cm_s3c:
 .asciz " films=\""
cm_s3d:
 .asciz "\" picture=\""
cm_s3e:
 .asciz "\" own_copy=\""
cm_sm:
 .asciz " mode=\""
cm_s4:
 .asciz "not assigned"
cm_s5:
 .asciz "not kept yet"
cm_s6:
 .asciz "to build"
cm_s7:
 .asciz "not yet"
lg_kept:
 .asciz "kept"
lg_dash:
 .asciz "-"
lg_sp:
 .asciz " "
lg_qt:
 .asciz "\""
lg_eq:
 .asciz "=\""
lg_own:
 .asciz "own"
cm_s8:
 .asciz "\r\ngroup-now: name="
cm_s9:
 .asciz " mode_code="
cm_s9b:
 .asciz " dial="
cm_sa:
 .asciz " per_mode="
cm_sb:
 .asciz " photo_code="
cm_sbb:
 .asciz " switch="
cm_sc:
 .asciz "\r\ncustom-modes: assigns="
cm_sd:
 .asciz " films_switched="
cm_se:
 .asciz " pictures_set="
ss_s6:
 .asciz "\r\nper-mode: from_camera="
ss_s7:
 .asciz " sets_made="
ss_s8:
 .asciz " rows_put_back="
ss_s9:
 .asciz " sets_saved="
ss_s11:
 .asciz " from_films="
ss_s14:
 .asciz " changes_swapped="
ss_s12:
 .asciz "\r\nreset-mismatch: count="
ss_s13:
 .asciz " last_set="
ss_s15:
 .asciz " color="
ss_s16:
 .asciz " setting="
cm_sg:
 .asciz "\r\nmode-change: after_event="
cm_sh:
 .asciz "\" dial="
cm_si:
 .asciz " group="
cm_sj:
 .asciz " first_look=yes"
cm_sl:
 .asciz " picture_set=yes"
lg_t7:
 .asciz "\r\n\r\n[EVENTS]"
lg_e0:
 .asciz "#    Time s    Ev   Mode     Screen  Shutter Aper. ISO    EC   WB          Picture  Drv/AF/Qual Ed  Sv Photos"
lg_ha:
 .asciz "half"
lg_re:
 .asciz "rel"
lg_ze:
 .asciz "0"
lg_dh:
 .asciz "\r\n[DIAG]"
lg_end:
 .asciz "\r\n[END]"
lg_tr:
 .asciz " truncated=yes"
lg_film:
 .asciz " FILM "
lg_film0:
 .asciz "FILM "
lg_yes:
 .asciz "yes"
lg_no:
 .asciz "no"
lg_s0:
 .asciz " (none yet)"
lg_s1:
 .asciz " (saved)"
lg_mC:
 .asciz "C"
lg_mP:
 .asciz "P"
lg_mA:
 .asciz "A"
lg_mS:
 .asciz "S"
lg_mM:
 .asciz "M"
lg_mB:
 .asciz "B"
lg_mC1:
 .asciz "C1"
lg_mC2:
 .asciz "C2"
lg_mC3:
 .asciz "C3"
lg_mC4:
 .asciz "C4"
lg_mC5:
 .asciz "C5"
lg_mv:
 .asciz " video"
lg_mq:
 .asciz " S&Q"
lg_mvq:
 .asciz "video / S&Q"
lg_q:
 .asciz "?"
lg_gP:
 .asciz "P/A/S/M/B"
lg_gx:
 .asciz "none"
lg_rst:
 .asciz "Reset"
lg_q0:
 .asciz "\r\ncurves-mix: colors=\""
lg_gz0:                           /* better grain g2 */
 .asciz "\r\nfilm-grain: colors=\""
lg_gz1:
 .asciz "Off"
lg_gw:
 .ascii "Fine\000Medium\000Coarse\000"
lg_qw:
 .ascii "none\000none (its film has some)\000its film's\000changed\000"
lg_q1:
 .asciz "\r\ncurves-now: color="
lg_q2:
 .asciz " r=\""
lg_q3:
 .asciz "\" g=\""
lg_q4:
 .asciz "\" b=\""
lg_q5:
 .asciz "\" mix=\""
lg_q6:
 .asciz "\" follows_curves="
lg_q7:
 .asciz " follows_mix="
lg_q8:
 .asciz "\" follows_curves=- follows_mix=-"
lg_q9:
 .asciz "\r\ncurves-file: in_camera="
lg_qa:
 .asciz " card=\""
lg_qb:
 .asciz "\" films_matched="
lg_qc:
 .asciz "\r\ncurves-record: writes="
lg_qst:
 .ascii "none\000taken\000the same\000not valid\000matches no film, the copy kept\000"
lg_qo:                            /* the slot's bytes of the 15 curve values (curvesfile.inc ck_map), then the 6 mix */
 .byte 0, 2, 3, 4, 5, 6, 8, 9, 10, 11, 12, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23
lg_hld:
 .asciz "Hold"
lg_la0:
 .asciz "\r\nWARN settings: no settings block"
lg_la1:
 .asciz "\r\nWARN card-files: some do not match this firmware, see [STARTUP]"
lg_la2:
 .asciz "\r\nWARN films: none on the card or in the camera"
lg_la3:
 .asciz "\r\nWARN films: write to camera memory held back"
lg_la4:
 .asciz "\r\nWARN custom-modes: record write held back"
lg_la5:
 .asciz "\r\nWARN per-mode: record not written yet"
lg_la6:
 .asciz "\r\nWARN films: waiting to be put back"
lg_la7:
 .asciz "\r\nWARN custom-modes: a Reset custom mode's values differ"
lg_la8:
 .asciz "\r\nOK no warnings"
lg_la9:
 .asciz "\r\nOK no warnings yet, card files not checked"
lg_z0:
 .asciz "\r\n\r\n[CAMERA]\r\nexposure: shutter="
lg_z0b:
 .asciz " aperture="
lg_z1:
 .asciz " shutter_set="
lg_z1b:
 .asciz " aperture_set="
lg_z2:
 .asciz " iso="
lg_z2b:
 .asciz " ec="
lg_z2c:
 .asciz " flash_ec="
lg_z3:
 .asciz "\r\nwhite-balance: mode=\""
lg_z3a:
 .asciz "\" code="
lg_z3b:
 .asciz " kelvin="
lg_z3c:
 .asciz " video_code="
lg_z4:
 .asciz "\r\ncodes: drive="
lg_z4b:
 .asciz " af_mode="
lg_z4c:
 .asciz " af_target="
lg_z4d:
 .asciz " face_eye="
lg_z4e:
 .asciz " metering="
lg_z5:
 .asciz " flash="
lg_z5b:
 .asciz " stabilizer="
lg_z5c:
 .asciz " aspect="
lg_z5d:
 .asciz " image_quality="
lg_z5e:
 .asciz " video_quality="
lg_z5f:
 .asciz " panel_1714="
lg_z6:
 .asciz "\r\ncontrols: fn_lever="
lg_z6b:
 .asciz " arrows_photo=\""
lg_z6c:
 .asciz "\" arrows_video=\""
lg_z7:
 .asciz "\r\nscreen: name="
lg_z7b:
 .asciz " code="
lg_b0:
 .asciz "\r\n\r\n[BUTTONS]\r\nphoto:"
lg_b1:
 .asciz "\r\nvideo:"
lg_b5:
 .asciz "\r\n\r\n[BUTTONS]\r\nbuttons: read=partial"
lg_b2:
 .asciz "\r\ncreative-dial: rows=\""
lg_b3:
 .asciz "\r\ndials-lever1: front_rear=\""
lg_b4:
 .asciz "\r\ndials-lever2: front_rear=\""
lg_bn0:
 .asciz "fn"
lg_bn1:
 .asciz "rec"
lg_bn2:
 .asciz "o_button"
lg_bn3:
 .asciz "cp"
lg_bn4:
 .asciz "af_on"
lg_bn5:
 .asciz "up"
lg_bn6:
 .asciz "left"
lg_bn7:
 .asciz "right"
lg_bn8:
 .asciz "down"
lg_bn9:
 .asciz "delete"
lg_bn10:
 .asciz "l_fn"
lg_dv0:
 .asciz "Normal"
lg_fn0:
 .asciz "Off"
lg_fn1:
 .asciz "Exp comp"
lg_fn2:
 .asciz "WB"
lg_fn3:
 .asciz "ISO"
lg_fn4:
 .asciz "Flash"
lg_fn5:
 .asciz "Drive"
lg_fn6:
 .asciz "MF"
lg_fn7:
 .asciz "AF area"
lg_fn8:
 .asciz "e-zoom"
lg_fn9:
 .asciz "Touch lock"
lg_fn10:
 .asciz "Focus stacking"
lg_fn11:
 .asciz "Ps"
lg_fn12:
 .asciz "Aperture"
lg_fn13:
 .asciz "Shutter"
lg_fn14:
 .asciz "Flash comp"
lg_wb0:
 .asciz "Auto"
lg_wb1:
 .asciz "Tungsten"
lg_wb3:
 .asciz "Fluorescent"
lg_wb6:
 .asciz "Sunny"
lg_wb7:
 .asciz "Cloudy"
lg_wb8:
 .asciz "Shade"
lg_wb13:
 .asciz "1-touch 1"
lg_wb14:
 .asciz "1-touch 2"
lg_wb15:
 .asciz "1-touch 3"
lg_wb16:
 .asciz "1-touch 4"
lg_wb17:
 .asciz "Flash"
lg_wb18:
 .asciz "Underwater"
lg_cwb:
 .asciz "CWB "
lg_kk:
 .asciz "K"
lg_wbq:
 .asciz "WB "
lg_auto:
 .asciz "Auto"
lg_fs:
 .asciz "f/"
lg_fq:
 .asciz "f/?"
lg_plus:
 .asciz "+"
lg_minus:
 .asciz "-"
lg_dot:
 .asciz "."
lg_sl:
 .asciz "/"
lg_sl2:
 .asciz " / "
lg_lb:
 .asciz " ["
lg_lb0:
 .asciz "["
lg_rb:
 .asciz "]"
lg_pads:
 .ascii "Off\000[.:.]\000Direct Function\000"
lg_g1:
 .asciz "shoot"
lg_g1b:
 .asciz "camera"
lg_g2:
 .asciz "set"
lg_g3:
 .asciz "menu"
lg_g4:
 .asciz "panel"
lg_g4p:
 .asciz "picmode"
lg_g4w:
 .asciz "WB"
lg_g4q:
 .asciz "quality"
lg_g5:
 .asciz "play"
lg_g6:
 .asciz "edit"
lg_g7:
 .asciz "other"

/* dl8: the 32 stored event lines and the line being made (v0.30 test 10: all of the log in ext13) */
 .balign 4
lg_lines:
 .space 32 * LSLOT
lg_tl:
 .space LSLOT + 64
lg_key:                           /* dl8: the key being built (lg_kst / lg_kcm / lg_kbt) */
 .space 4 * 64
lg_kst:
 .space 4 * KST_W
lg_kcm:
 .space 4 * KCM_W
lg_kbt:
 .space 4 * KBT_W
lg_tst:                           /* the kept text of STARTUP, CUSTOM MODES, BUTTONS */
 .space 1024
lg_tcm:
 .space 2048
lg_tbt:
 .space 1024
