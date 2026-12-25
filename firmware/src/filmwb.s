/* A film's own white balance: its mode, Kelvin and shift, and the WB '*' on the panel and menus.
 * Entry points: fw_keep and fw_apply (a film is left / taken), fw_get, fw_ued and fw_wbg (the WB reads and
 * writes), fw_ttl (the menu's WB row). */

/* ------------------------------------------------------------------ v0.28 film WB (w3)
 * Owner: a film (and each COLOR's own settings) remembers the camera's WB last used with it, as its HSL does; one
 * that never had one gets Auto. The camera's own WB controls are the UI. Settings 1578 = stills WB mode (the 13-mode
 * table 0x615d1944 {mode, A-B id, movie id}: 0 Auto .. 9 CWB), 107 = Custom WB Kelvin (2000..14000); camera-proven
 * (probes w1 / w2). Slot +34 / +35: Kelvin, v = (K - 2000) / 100 - 60 (CWB only, else 0); +36 / +37: mode code = the
 * mode's index in the table (0 = Auto: none). Each as balanced base-11 digits v = lo + 11 hi (lo, hi -5..5): zero
 * bytes mean none, and every firmware's range checks pass. LOOKS / EDITS record +59..+62 (pf_bt). */
.section .ext12,"ax"
 .balign 4
fw_chg:                           /* 1: fl_set saw a change (fw_keep) and applies the new look's WB (fw_apply) */
 .byte 0
 .balign 2
 .macro FWENC                     /* d0 = v (-60..60) -> d0 = lo, d1 = hi (v = lo + 11 hi, both -5..5) */
 clr d1
91:
 cmp 5,d0
 ble 92f
 add -11,d0
 inc d1
 bra 91b
92:
 cmp -5,d0
 bge 93f
 add 11,d0
 add -1,d1
 bra 92b
93:
 .endm
 .macro FWDEC                     /* d0 = lo, d1 = hi (s8) -> d0 = lo + 11 hi. Uses d1, d2 */
 mov 11,d2
 mul d2,d1
 add d1,d0
 .endm
/* fw_keep: `call fw_keep,[d2,d3,a2,a3],48` from fl_set (inside the manager's 901 call), a2 = P, d0 = k (the COLOR
 * picked), d1 = its new look n, d2 = its look before -> d0 1 when the look or the picture mode changes, else 0 (the
 * camera writes 901 again at each half-press). On a change from COLOR 1-4, the camera's WB first goes into the slot of
 * the COLOR being left (then fl_sw saves a film being left on COLOR k with it). Locals (4) k, (8) changed, (12) 64 x
 * the COLOR left, (16) mode code, (20) Kelvin v, (24) P (locals stay below the 16 B of saved registers at the
 * frame's top). Stores: that slot's +34..+37, P+DIRTY. */
fw_keep:
 mov d0,(4,sp)
 mov a2,(24,sp)                   /* P (sget does not keep a2) */
 clr d3
 cmp d1,d2
 beq 1f
 mov 1,d3
1:
 mov d3,(8,sp)
 mov SID_PICTURE_MODE,d0
 call sget,[],4                   /* the picture mode now (keeps d2, d3) */
 mov fl_cvt,a0
 clr d1
2:
 movbu (d1,a0),d2
 cmp d2,d0
 beq 3f
 inc d1
 cmp 4,d1
 bne 2b
 mov 1,d0                         /* not on COLOR 1-4 now: a change, nothing to keep */
 ret [d2,d3,a2,a3],48
3:
 mov (4,sp),d2
 cmp d1,d2
 beq 4f
 mov 1,d3
 mov d3,(8,sp)                    /* another COLOR */
4:
 mov (8,sp),d3
 cmp 0,d3
 bne 5f
 clr d0                           /* the same look on the same COLOR */
 ret [d2,d3,a2,a3],48
5:
 asl 6,d1
 mov d1,(12,sp)
 mov SID_WB_MODE_STILLS,d0
 call sget,[],4                   /* the camera's WB mode */
 mov WB_TUNE_IDS,a0
 clr d2
6:
 mov (a0),d1
 cmp d1,d0
 beq 7f
 add 12,a0
 inc d2
 cmp 13,d2
 bne 6b
 clr d2                           /* not in the table: none */
7:
 mov d2,(16,sp)
 clr d1
 mov d1,(20,sp)
 cmp 9,d0                         /* CWB: its Kelvin too */
 bne 8f
 mov SID_CUSTOM_WB_KELVIN,d0
 call sget,[],4
 add -2000,d0
 mov 100,d1
 ext d0
 div d1,d0
 cmp 0,d0
 bge 71f
 clr d0
71:
 cmp 120,d0
 ble 72f
 mov 120,d0
72:
 add -60,d0
 mov d0,(20,sp)
8:
 mov (12,sp),d2
 add SLOT_BASE + SLOT_WB_KELVIN,d2 /* P + 32 + 64 k + 34 */
 mov (24,sp),a2
 mov a2,a0
 add d2,a0
 mov (20,sp),d0
 FWENC
 movbu d0,(a0)
 movbu d1,(1,a0)
 mov (16,sp),d0
 FWENC
 movbu d0,(2,a0)
 movbu d1,(3,a0)
 mov 1,d0
 movbu d0,(DIRTY,a2)
 ret [d2,d3,a2,a3],48
/* fw_apply: `call fw_apply,[d2,d3,a2,a3],32` from fl_set after a change, a2 = P, d0 = k, a0 inner, a1 mode: COLOR k's
 * slot (the new look, put there by fl_sw) -> the camera's WB through the settings manager (as pf_put): Kelvin first
 * for CWB, then the mode; none -> Auto. (The slot's A-B / G-M stay in the slot: separate WB shifts.) Locals (4) a0, (8) a1, (12) k, then the mode. */
fw_apply:
 mov a0,(4,sp)
 mov a1,(8,sp)
 mov d0,(12,sp)
 mov (12,sp),d0
 asl 6,d0
 add SLOT_BASE + SLOT_WB_KELVIN,d0
 mov a2,a0
 add d0,a0                        /* slot +34 of COLOR k */
 movbu (2,a0),d0
 extb d0
 movbu (3,a0),d1
 extb d1
 FWDEC                            /* mode code */
 clr d2                           /* Auto */
 cmp 1,d0
 blt 1f
 cmp 13,d0
 bge 1f
 mov d0,d1
 asl2 d1
 mov d1,d2
 add d1,d1
 add d2,d1                        /* 12 x code */
 mov WB_TUNE_IDS,a1
 add d1,a1
 mov (a1),d2                      /* the mode */
1:
 mov d2,(12,sp)
 cmp 9,d2
 bne 2f
 movbu (a0),d0
 extb d0
 movbu (1,a0),d1
 extb d1
 FWDEC
 add 60,d0
 mov 100,d1
 mul d1,d0
 add 2000,d0
 mov d0,(12,sp)                   /* K in the mode's local (the mode is CWB, 9, here) */
 mov d0,d1
 mov 1632,d0                      /* the stills CWB Kelvin too: OK on CWB in the WB screen loads it into 107 (before:
                                     the camera's old Kelvin came back and the film got a '*') */
 mov (4,sp),a0
 mov (8,sp),a1
 call manager,[d2,d3,a2,a3],68
 mov (12,sp),d1
 mov SID_CUSTOM_WB_KELVIN,d0
 mov (4,sp),a0
 mov (8,sp),a1
 call manager,[d2,d3,a2,a3],68
 mov 9,d0
 mov d0,(12,sp)                   /* the mode back */
2:
 mov SID_WB_MODE_STILLS,d0
 mov (12,sp),d1
 mov (4,sp),a0
 mov (8,sp),a1
 call manager,[d2,d3,a2,a3],68
 ret [d2,d3,a2,a3],32

/* #88 (v0.40.1) put a film's WB Compensation into the camera's own stills fine-tune so the super control panel showed
 * it, and #99's fixes swapped it with the camera modes' own; both are gone (2026-11-21, "separate WB shifts" below).
 * Kept from them: fw_cur, fw_nf (a new film set's film on screen gets its WB mode and Kelvin, fw_apply). */
.section .ext13,"ax"
 .balign 2
 .macro FWCL r                    /* -7..7 kept, else 0 (as wb_get skipped a slot value out of range) */
 cmp -7,\r
 blt 95f
 cmp 7,\r
 ble 96f
95:
 clr \r
96:
 .endm
/* fw_cur: `call fw_cur,[d2,d3,a2,a3],20` -> d0 = the COLOR (0..3) the camera is on (setting 111 in fl_cvt), -1 when
 * on none of them. */
fw_cur:
 mov SID_PICTURE_MODE,d0
 call sget,[],4
 mov fl_cvt,a0
 clr d2
1:
 movbu (d2,a0),d1
 cmp d1,d0
 beq 2f
 inc d2
 cmp 4,d2
 bne 1b
 mov -1,d2
2:
 mov d2,d0
 ret [d2,d3,a2,a3],20
/* fw_nf: `call fw_nf,[d2,d3,a2,a3],24` from nf_post after it made COLORs from a new film set, d0 = those COLORs (bit
 * k), a2 = P (rc_go): when the camera is on one of them, that film's WB to the camera (fw_apply: mode, Kelvin and now
 * the shift), handle rc_in, mode 0 as rc_put. Before: the old film's WB stayed, and leaving the film stored it into the
 * new film with a '*' (om-emu, 2026-11-19). Local (4) the COLORs. */
fw_nf:
 mov d0,(4,sp)
 call fw_cur,[d2,d3,a2,a3],20
 cmp 0,d0
 blt 9f
 mov (4,sp),d1
 mov d0,d2
 mov 1,d3
 asl d2,d3
 and d3,d1
 beq 9f
 mov (rc_in),a0
 mov 0,a1
 call fw_apply,[d2,d3,a2,a3],32
9:
 ret [d2,d3,a2,a3],24
/* ------------------------------------------------------------------ separate WB shifts (2026-11-21), in place of #88's
 * and #99's swapping. Owner: a film's WB shift and the camera's own are two things, each there at once when you are on
 * it, each changed at once, no half-press between. #88 (v0.40.1) made a film's shift the camera's own fine-tune so the
 * panel showed it; then the camera's own picture modes had the film's (#99), and every moment tried for swapping them
 * (the 897 write, Picture Mode opening, a pick) restarted the owner's camera except the half-press (fix99-1..5).
 * Now nothing is swapped and the camera's own fine-tunes (1580..1605, one per WB mode) are never written by us:
 * - the film's shift lives in its slot (+25 flag, +26 A-B, +27 G-M; one per film, whatever the WB mode), as to v0.40;
 * - photos: on COLOR k the capture's fine-tune reads answer the slot's shift in place of the camera's (wb_get ->
 *   fw_wbg; v0.21..v0.40 added it on top);
 * - the camera's screens (super control panel, WB screen): on COLOR k their reads of a stills fine-tune answer the
 *   slot's (sl_get's chain -> fw_get), and their writes go into the slot (sl_set0 -> fw_ued), the camera's own value
 *   written back as it is (s_dirty, as the Picture Mode row's writes);
 * - on the camera's own picture modes everything is stock.
 * No state, nothing at a dial turn or a pick, nothing saved by us but the film's own edits (P+DIRTY, as its HSL). */
.section .ext15,"ax"
 .balign 2
/* hl_go <- hl_pp (section 1), in the COLOR stage's frame, a2 = C: COLOR k's Hue / Luminance into the 12 records. Every
 * register but d0, d1, a0, a1 kept. Frame: (4..16) registers, (20) the 24 values + 7, read from the slot in words (P is
 * uncached) and checked -7..7 before any write. */
hl_go:
 mov 0x202,d1                     /* want 2 << 8 | mask 2 */
 mov SLOT_BASE + SLOT_FLAGS,a0
 call slot_any,[d2,d3,a2],16      /* P valid and some COLOR slot with H/L on (+31 & 2)? Else no getter call */
 cmp 0,d0
 beq 9f
 mov KEY_COLOR_PROFILE,d0         /* effective COLOR profile number (as capture population) */
 clr d1
 mov 0,a0
 call getter,[d2,d3],12
 extbu d0
 add -1,d0
 cmp 4,d0
 bcc 9f                           /* not COLOR1..4 */
 mov d0,d1                        /* d1 = slot 0..3 */
 movhu (STATE),d0                 /* P, valid since slot_any: STATE and the header change only before publish */
 add -1,d0
 mov d0,a1
 add POOL,a1                      /* a1 = block (uncached) */
 asl 6,d1
 add d1,a1
 add 32,a1                        /* a1 = slot entry */
 movbu (SLOT_FLAGS,a1),d0
 btst 2,d0
 beq 9f                           /* H/L not enabled for this slot */
 add -44,sp
 mov d2,(4,sp)
 mov d3,(8,sp)
 mov a2,(12,sp)
 mov a3,(16,sp)
 clr d2
 .irp o, 0, 4, 8, 12, 16, 20      /* per byte v + 7, each 0..14: no borrow or carry between bytes while that holds */
 mov (\o,a1),d0
 xor 0x80808080,d0
 add -0x79797979,d0
 mov d0,(20 + \o,sp)
 or d0,d2
 add 0x01010101,d0
 or d0,d2
 .endr
 and 0xf0f0f0f0,d2
 bne 8f
 mov (12,a2),a0
 add 854,a0                       /* output record 0, hue field (+18) */
 mov sp,a1
 add 20,a1
 mov hl_lut,a3
 mov hue_tab,a2
 clr d2
1:
 mov d2,d3
 add 30,d3
 movbu (d3,a3),d0                 /* w = perm[r] (UI sector of record r) */
 movbu (d0,a1),d1
 mov d0,d3
 asl 4,d3
 add d3,d1                        /* #172: row w (16 hw), column ui + 7 */
 add d1,d1
 movhu (d1,a2),d1                 /* hue table */
 movhu d1,(a0)
 add 12,d0
 movbu (d0,a1),d1
 add d1,d1
 movhu (d1,a3),d1                 /* lightness LUT */
 movhu d1,(4,a0)
 add 24,a0
 inc d2
 cmp 12,d2
 bne 1b
8:
 mov (4,sp),d2
 mov (8,sp),d3
 mov (12,sp),a2
 mov (16,sp),a3
 add 44,sp
9:
 jmp hl_out

/* fw_cs: `call fw_cs,[d2,d3,a2,a3],20` -> a0 = the slot of the COLOR the camera is on (P + 32 + 64 k), a1 = P; a0 0
 * when the films are not in or the camera is on one of its own picture modes. Reads only. */
fw_cs:
 PVAL 8f
 call fw_cur,[d2,d3,a2,a3],20     /* (keeps a2 = P) */
 cmp 0,d0
 blt 8f
 asl 6,d0
 add 32,d0
 mov a2,a0
 add d0,a0
 mov a2,a1
 ret [d2,d3,a2,a3],20
8:
 mov 0,a0
 ret [d2,d3,a2,a3],20
/* fw_sv: `call fw_sv,[],0`, a0 = a slot, d0 = a stills fine-tune id - 1580 (0..25) -> d0 = the slot's shift for it
 * (A-B for 0..12, G-M for 13..25; -7..7), 0 when the slot's shift is off (+25 & 0x81 != 1). Uses d0, d1. */
fw_sv:
 movbu (SLOT_WB_FLAGS,a0),d1
 and 0x81,d1
 cmp 1,d1
 bne 8f
 cmp 13,d0
 bcc 1f
 movbu (SLOT_WB_AB,a0),d0
 bra 2f
1:
 movbu (SLOT_WB_GM,a0),d0
2:
 extb d0
 FWCL d0
 ret [],0
8:
 clr d0
 ret [],0
/* ------------------------------------------------------------------ the WB '*' on a COLOR (#208). The camera draws it when
 * a WB mode's A-B or G-M is not 0, so a film's built-in shift starred every mode. On a COLOR the '*' now means changed:
 * only on the WB mode in use, while its shift differs from the film's own (from 0 without a film). Only the '*' checks
 * are answered here: the values shown and the photo's reads stay fw_get's and fw_wbg's. */
/* fw_pk: `call fw_pk,[],0`, a0 = a slot -> d0 = its WB shift, A-B and G-M in one number, 0 when it is off (+25 & 0x81
 * != 1). Uses d1. */
fw_pk:
 movbu (SLOT_WB_FLAGS,a0),d0
 and 0x81,d0
 cmp 1,d0
 bne 8f
 movbu (SLOT_WB_AB,a0),d0
 asl 8,d0
 movbu (SLOT_WB_GM,a0),d1
 or d1,d0
 ret [],0
8:
 clr d0
 ret [],0
/* fw_two: `call fw_two,[d2,d3,a2,a3],20`, a0 = a COLOR's slot, a1 = P (as fw_cs gives them) -> d0 = its WB shift
 * (fw_pk), d1 = its film's as built (0 without a film). Reads only. */
fw_two:
 mov a1,a2
 mov a0,d2
 sub a2,d2                        /* 32 + 64 k */
 lsr 6,d2
 call fw_pk,[],0
 mov d0,d3                        /* the slot's */
 call fl_film,[],0
 cmp 0,d0
 blt 1f
 mov d0,d2
 mov (LPTR,a2),a0
 call fl_has,[],0
 cmp 0,d0
 beq 1f
 asl 6,d2
 mov (LPTR,a2),a0
 add d2,a0
 add 32 + 36 - SLOT_WB_FLAGS,a0   /* the film's record as a slot: its +36..+38 are the slot's +25..+27 */
 call fw_pk,[],0
 mov d0,d1
 mov d3,d0
 ret [d2,d3,a2,a3],20
1:
 clr d1
 mov d3,d0
 ret [d2,d3,a2,a3],20
/* fw_dif: `call fw_dif,[d2,d3,a2,a3],20`, a0, a1 as fw_two's -> d0 1 when the two differ, else 0. Reads only. */
fw_dif:
 call fw_two,[d2,d3,a2,a3],20
 sub d1,d0
 beq 1f
 mov 1,d0
1:
 ret [d2,d3,a2,a3],20
/* fw_star: `call fw_star,[d2,d3,a2,a3],20`, d0 = a stills fine-tune id - 1580 (0..25), a0 = the slot of the COLOR in use,
 * a1 = P -> d0 1 for a '*'. The camera's checks read a mode's A-B and G-M and take either: the A-B read answers for
 * both, the G-M read is 0. */
fw_star:
 cmp 13,d0
 bcc 8f
 mov a0,a2
 mov a1,a3
 add 1580,d0
 mov WB_TUNE_IDS,a0               /* 13 x {mode, stills A-B id, movie id}: the id is in it */
1:
 mov (4,a0),d1
 cmp d0,d1
 beq 2f
 add 12,a0
 bra 1b
2:
 mov (a0),d2                      /* its WB mode */
 mov SID_WB_MODE_STILLS,d0
 call sget,[],4
 cmp d2,d0                        /* the one in use? */
 bne 8f
 mov a2,a0
 mov a3,a1
 call fw_dif,[d2,d3,a2,a3],20
 ret [d2,d3,a2,a3],20
8:
 clr d0
 ret [d2,d3,a2,a3],20
/* fw_ttl: `call fw_ttl,[],4` from .hook_wbt (0x611d1efd, the WB menu's WB row on the left; the caller's frame is at
 * (4,sp): (36) the menu, its +5252 not 0 for the movie WB, (88) A-B, (84) G-M) -> d0 not 0 for the '*'. Off a COLOR and
 * for the movie WB: the camera's own test. */
fw_ttl:
 mov (4 + 36,sp),a0
 movhu (5252,a0),d0
 cmp 0,d0
 bne 1f
 call fw_cs,[d2,d3,a2,a3],20
 cmp 0,a0
 beq 1f
 call fw_dif,[d2,d3,a2,a3],20
 ret [],4
1:
 mov (4 + 88,sp),d0
 mov (4 + 84,sp),d1
 or d1,d0
 ret [],4
/* fw_dst: in place of the panel's and the shooting screen's `call gui_get,[d2,d3,a2,a3],28` for the A-B (39) and G-M
 * (132) of the WB mode in use, read only for the '*' (build.py WB_STAR_SITES; d0 id, a0 out). On a COLOR in a photo
 * mode: A-B 1 when the shift was changed, else 0, and G-M 0 (the camera takes either). Everything else: on to the stock
 * read, in the same frame. fw_ws keeps the last answer for the debug log. */
fw_dst:
 mov d0,(4,sp)
 mov a0,(8,sp)
 movbu (cm_init),d0               /* the shooting screen also draws while the camera starts and the films load: the */
 movbu (el_hold),d1               /* stock read until the first look put the films in (cm_go), or the early load did */
 or d1,d0                         /* (el_hold: this task made it, and a shift can be changed before a half-press) */
 beq 9f
 call mx_photo,[],0
 cmp 0,d0
 beq 9f
 call fw_cs,[d2,d3,a2,a3],20
 cmp 0,a0
 beq 9f
 mov (4,sp),d1
 clr d0
 cmp 39,d1
 bne 1f
 call fw_dif,[d2,d3,a2,a3],20
 mov d0,d1
 inc d1
 movbu d1,(fw_ws)
1:
 mov (8,sp),a0
 mov d0,(a0)
 clr d0                           /* read */
 ret [d2,d3,a2,a3],28
9:
 clr d0
 movbu d0,(fw_ws)
 mov (4,sp),d0
 mov (8,sp),a0
 jmp gui_get
 .balign 4
fw_rds:                           /* return addresses of the reads for the '*' only */
 .long 0x611d2234, 0x611d223f     /* the WB menu's list of modes, 7 shown: A-B, G-M */
 .long 0x611d238d, 0x611d2398     /* 6 shown */
 .long 0x612ce53e, 0x612ce579     /* the WB icon builders (analysis: not seen running in om-emu) */
 .long 0x612d0115, 0x612d0150
 .long 0x6120093d, 0x61200951
FW_RDN = (. - fw_rds) / 4
fw_ws:                            /* fw_dst's last answer: 0 the camera's own, 1 no '*', 2 a '*' */
 .byte 0
 .balign 2
/* fw_get <- jmp from sl_get's chain for a stills fine-tune id 1580..1605, where it went on to vf_get (GetValue as it
 * came: d0 id, a0 facade, a1 out, `rets`): read by the camera's screens while the camera is on COLOR k -> the
 * slot's shift, d0 0. Everything else: on to vf_get as it came (MDR too). */
fw_get:
 cmp 0,a1
 beq 9f
 movm [d2,d3,a2,a3],(sp)
 add -20,sp                       /* (0) call slot, (4) d0, (8) a0, (12) a1, (16) MDR */
 mov d0,(4,sp)
 mov a0,(8,sp)
 mov a1,(12,sp)
 mov mdr,d0
 mov d0,(16,sp)
 call fw_cs,[d2,d3,a2,a3],20
 cmp 0,a0
 beq 7f
 mov (16,sp),d0                   /* read only for a '*' (#208)? By the reader's return address */
 cmp 0x611d2876,d0                /* the WB menu's A-B / G-M readers give the values shown too: by theirs */
 beq 1f
 cmp 0x611d28c2,d0
 bne 2f
1:
 mov (36 + 20,sp),d0
2:
 mov fw_rds,a2
 mov FW_RDN,d2
3:
 mov (a2),d1
 cmp d0,d1
 beq 4f
 inc4 a2
 add -1,d2
 bne 3b
 bra 5f
4:
 mov (4,sp),d0
 add -1580,d0
 call fw_star,[d2,d3,a2,a3],20
 bra fw_gs
5:
 mov (4,sp),d0
 add -1580,d0
 call fw_sv,[],0
 mov (4,sp),d1
 add -1580,d1
fw_gv:                            /* (the tests' mark: d0 = the shift given, d1 = id - 1580) */
 nop
fw_gs:
 mov (12,sp),a1
 mov d0,(a1)
 mov (16,sp),d0
 mov d0,mdr
 add 20,sp
 movm (sp),[d2,d3,a2,a3]
 clr d0
 rets
7:
 mov (16,sp),d0
 mov d0,mdr
 mov (4,sp),d0
 mov (8,sp),a0
 mov (12,sp),a1
 add 20,sp
8:
 movm (sp),[d2,d3,a2,a3]
9:
 jmp vf_get
/* fw_ued <- jmp from sl_set0 (the settings manager's frame: its return address at (68,sp)) for a stills WB
 * fine-tune id the camera's screens write, d2 = id - 1580 (0..25), d0 the id, d1 the value, a0 / a1 the SetValue's;
 * d2, d3, a2, a3 free. On COLOR k (not in the Picture Mode row's own screen, gr_flag, whose path stores it): the
 * value -7..7 into the slot's A-B / G-M, its flag on (+25 bit 0 on, bit 7 off, as the row), then s_dirty (the film's
 * edit to save; the manager gets the camera's own value back as it is, as for the row). Else on at sl_set0b with
 * d0, d1, a0, a1 and MDR as they came. */
fw_ued:
 movbu (gr_flag),d3
 cmp 0,d3
 bne fw_ueb
 cmp -7,d1
 blt fw_ueb
 cmp 7,d1
 bgt fw_ueb
 add -20,sp                       /* (0) call slot, (4) d0, (8) d1, (12) a0, (16) a1 */
 mov d0,(4,sp)
 mov d1,(8,sp)
 mov a0,(12,sp)
 mov a1,(16,sp)
 call fw_cs,[d2,d3,a2,a3],20
 cmp 0,a0
 beq 7f
 mov a0,a3                        /* the slot */
 mov a1,a2                        /* P (s_dirty) */
 mov (8,sp),d1
 mov (4,sp),d0
 add -1580,d0
 cmp 13,d0
 bcc 1f
 movbu d1,(SLOT_WB_AB,a3)
 bra 2f
1:
 movbu d1,(SLOT_WB_GM,a3)
2:
 movbu (SLOT_WB_FLAGS,a3),d3
 or 1,d3
 and 0x7f,d3
 movbu d3,(SLOT_WB_FLAGS,a3)
 mov (4,sp),d0
 mov (12,sp),a0
 mov (16,sp),a1
 add 20,sp
 jmp s_dirty
7:
 mov (4,sp),d0
 mov (8,sp),d1
 mov (12,sp),a0
 mov (16,sp),a1
 add 20,sp
 mov (68,sp),d2                   /* MDR = the setter's return address again, as sl_set0b reads it */
 mov d2,mdr
fw_ueb:
 jmp sl_set0b
/* fw_wbg <- jmp from wb_get (the capture's WB fine-tune reads, the getter's own frame: d0 key, d1 idx, a0 0; d2 / d3
 * saved by the site's call; section 6 in): the stock value; on a COLOR profile with the films in, the profile's slot
 * shift in its place (KEY_WB_AB and KEY_WB_AUTO_AB*; KEY_WB_GM and KEY_WB_AUTO_GM*), 0 when its shift is
 * off. As v0.21..v0.40's wb_get, which added it to the stock value. */
fw_wbg:
 mov d0,d2                        /* key */
 call getter,[d2,d3],12           /* the stock value */
 mov d0,d3
 clr d1                           /* any slot: P valid? */
 mov 32,a0
 call slot_any,[d2,d3,a2],16
 cmp 0,d0
 beq 9f
 mov KEY_PICTURE_MODE,d0          /* picture mode (6 -> KEY_PICTURE_MODE_6), as capture population reads it */
 clr d1
 mov 0,a0
 call getter,[d2,d3],12
 extbu d0
 cmp 6,d0
 bne 1f
 mov KEY_PICTURE_MODE_6,d0
 clr d1
 mov 0,a0
 call getter,[d2,d3],12
 extbu d0
1:
 cmp 11,d0                        /* COLOR profiles only */
 bne 9f
 mov KEY_COLOR_PROFILE,d0
 clr d1
 mov 0,a0
 call getter,[d2,d3],12
 extbu d0
 add -1,d0
 cmp 4,d0
 bcc 9f
 mov d0,d1                        /* slot 0..3 */
 movhu (STATE),d0                 /* P, valid since slot_any */
 add -1,d0
 mov d0,a0
 add POOL,a0
 asl 6,d1
 add d1,a0
 add 32,a0                        /* the slot */
 clr d0                           /* A-B */
 cmp KEY_WB_AB,d2
 beq 2f
 cmp KEY_WB_AUTO_AB,d2
 beq 2f
 cmp KEY_WB_AUTO_AB_2,d2
 beq 2f
 mov 13,d0                        /* G-M */
 cmp KEY_WB_GM,d2
 beq 2f
 cmp KEY_WB_AUTO_GM,d2
 beq 2f
 cmp KEY_WB_AUTO_GM_2,d2
 bne 9f
2:
 call fw_sv,[],0
 mov d0,d3
9:
 mov d3,d0
 ret [d2,d3],12
