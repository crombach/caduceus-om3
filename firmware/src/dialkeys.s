/* The Creative Dial's own films per position, and the four arrow keys' functions.
 * Entry points: sx_set (setting 897 written), dm_ok, dm_get, ar_get (a key's function), dl_get and dl_look (long
 * presses and releases). */

/* ---------------------------------------------------------------- v0.27 Creative Dial mapping (feature/v0.27-buttons)
 * The dial sets sid 897 (the picture-mode family) through the facade SetValue (camera dl8 + om-emu trace, 2026-11-10):
 * CRT 900, ART 899, COLOR 901, MONO 988. For a mapped position: 897 <- 901 (COLOR) through the manager, then 901 <- the
 * target through fl_set, as the Picture Mode list does (same SetValue: a0 inner, a1 mode; frame 68). Unmapped: stock.
 * dm_map per position (CRT, ART, COLOR, MONO): 0 stock, 1..4 COLOR k, 11..30 FILM 1..20.
 * Not yet: power-on (the start-up path sets 897 without the facade), MONO targets, the Control Panel setting. */
.section .ext12,"ax"
sx_set:                           /* from sl_set (entered as the manager: d0 id, d1 value, a0, a1; frame 68) */
 mov a0,(rc_in)                   /* v0.30-dev k1 (#41): the manager's own handle (one per power-on), for rc_put */
 jmp fnl_sx                       /* #31 (fnlever.s): Drive / Subject Detection noted, in this frame; back at fnl_sxb */
fnl_sxb:
 cmp SID_MODE_DIAL_DONE,d0        /* k2: 1440 closes every mode-dial change (om-emu: ... 682, [162], 2188, 1440, */
 bne 0f                           /* 2136 / 2137), after the camera swapped COLOR 1..4's settings for the mode's own
                                   * (a photo C mode assigned in P keeps 162 at P's 76: k1's 162 missed it); with the
                                   * films in, rc_go re-applies them */
 mov d1,d2                        /* the value (d2 / d3 are free here, as below) */
 mov a1,d3                        /* the mode */
 clr d0                           /* a mode-dial turn: the camera's start-up is over (it writes no 1440 before the */
 movbu d0,(el_hold)               /* first shutter event, bp1), so the films follow the dial now */
 call dm_ok,[],0                  /* films loaded? (d1; d0, a0, a1 kept) */
 cmp 0,d1
 beq 01f
 call rc_go,[d2,d3,a2,a3],24      /* k4: now, in the camera's own mode-change step (task 165, where dm_turn already
                                   * switches films at 897), not at a later GUI event: on the camera the GUI got no
                                   * event until a half-press (k3: "it switches after a half-press") */
01:
 mov SID_MODE_DIAL_DONE,d0
 mov d2,d1
 mov (rc_in),a0
 mov d3,a1
 mov (68,sp),d2                   /* MDR = the setter's return address again, as fl_set leaves it */
 mov d2,mdr
 jmp sl_set0                      /* 1440 itself: stock */
0:
 cmp SID_COLOR_MODE,d0
 bne 1f
 mov 1,d2                         /* a picture-mode change: the group's settings are kept at the next GUI event */
 movbu d2,(el_pk)                 /* (gx_map), not only at the next shutter event */
 movbu (cm_ram + CM_LAST),d2      /* k3 / k6: the group's choice now (the picture mode the camera sets is not the */
 cmp 0xff,d2                      /* mode's own after a dial change: noted here, as it is set, not afterwards) */
 beq 02f
 mov d1,d3
 add -8,sp                        /* (0) call slot, (4) a0 */
 mov a0,(4,sp)
 call cm_gnow,[],0
 mov (4,sp),a0
 add 8,sp
 mov d3,d1
 cmp d2,d0
 bne 04f                          /* a live dial turn not yet looked at (rc_go waits for the code, #54): the camera
                                   * sets the new mode's picture mode, which is not the group's choice */
 movbu d1,(cm_gpm)
 bra 03f
04:
 call lv_due,[d2,d3],12           /* #54: and the label shows no picture until the switch (d1, a0, a1 kept) */
03:
 mov SID_COLOR_MODE,d0
02:
 add -16,sp                       /* dr5: the dial position on COLOR keeps this choice (dm_rec); */
 mov a0,(4,sp)                    /* dr6: all on the stack (the camera's dial handler and the power-on */
 mov a1,(8,sp)                    /* mapping may run here at the same time) */
 mov d1,(12,sp)
 call dm_rec,[d2,d3,a2,a3],36     /* a0 / a1 / d1 as they are */
 mov (4,sp),a0
 mov (8,sp),a1
 mov (12,sp),d1
 add 16,sp
 mov SID_COLOR_MODE,d0
 jmp fl_set
1:
 cmp SID_MODE_FAMILY,d0
 beq 2f
 jmp sl_set0
2:
 clr d2
 mov dm_fam,a3
3:
 mov (a3),d3
 cmp d3,d1
 beq 4f
 inc4 a3
 inc d2
 cmp 4,d2
 bcs 3b
 jmp sl_set0                      /* not a dial family: stock (d0, d1 untouched) */
4:                                /* d2 = position 0..3 (CRT, ART, COLOR, MONO), a3 -> its family */
 call dm_ok,[],0                  /* films loaded? (uses d1) */
 cmp 0,d1
 bne 41f
40:
 mov SID_MODE_FAMILY,d0           /* stock, with the family back in d1 */
 mov (a3),d1
 jmp sl_set0
41:                               /* v0.27 dr3 (owner): each position -> a mode (its own / CRT / ART / COLOR / MONO);
                                   * a position on COLOR keeps its own COLOR choice (dm_turn) */
 add -16,sp                       /* (0) call slot, (4) a0, (8) a1, (12) the position before (k5) */
 mov a0,(4,sp)
 mov a1,(8,sp)
 movbu (dm_pos),d0
 mov d0,(12,sp)
 call dm_turn,[d2,d3,a2,a3],24    /* -> d0 = the mode 0..3 (CRT, ART, COLOR, MONO), d1 = its COLOR choice or 0 */
 mov (4,sp),a0
 mov (8,sp),a1
 mov (12,sp),d3
 add 16,sp
 cmp 2,d0
 beq 43f
 mov dm_fam,a3                    /* not COLOR: that mode's family, the stock way */
 asl2 d0
 add d0,a3
 mov SID_MODE_FAMILY,d0
 mov (a3),d1
 jmp sl_set0
43:
 cmp 0,d1
 beq 44f                          /* COLOR, nothing remembered yet: as it is */
 cmp d2,d3                        /* k5 (#41): its choice comes back only when the Creative Dial really moved: 897 is */
 beq 44f                          /* also written at every half-press and mode-dial change, where it put its old film */
 cmp 0xff,d3                      /* back over the custom mode's; the first 897 after a power-on: as before, unless */
 bne 45f                          /* the custom modes keep films (theirs decide then) */
 add -12,sp
 mov a0,(4,sp)
 mov a1,(8,sp)
 mov d1,d3
 call cm_ld,[d2,d3,a2,a3],20
 mov (4,sp),a0
 mov (8,sp),a1
 add 12,sp
 mov d3,d1
 movbu (cm_ram + CM_FL),d0
 cmp 0,d0
 bne 44f
45:
 mov d1,d3
 bra 55f
44:
 mov SID_MODE_FAMILY,d0
 mov SID_COLOR_MODE,d1
 jmp sl_set0
55:
 add -12,sp                       /* (0) call slot, (4) a0, (8) a1 */
 mov a0,(4,sp)
 mov a1,(8,sp)
 mov SID_MODE_FAMILY,d0
 mov SID_COLOR_MODE,d1
 call manager,[d2,d3,a2,a3],68    /* the family: COLOR */
 mov (4,sp),a0
 mov (8,sp),a1
 add 12,sp
 mov SID_COLOR_MODE,d0
 cmp 11,d3
 bcc 6f
 add -1,d3                        /* COLOR k */
 and 3,d3
 mov fl_cvt,a3
 add d3,a3
 movbu (a3),d1
 jmp fl_set
6:
 add FV0 - 11,d3                  /* FILM n = code - 10 -> FV0 + n - 1 */
 mov d3,d1
 jmp fl_set
/* dm_turn: `call dm_turn,[d2,d3,a2,a3],24`, d2 = the position the dial is on now (0..3: CRT, ART, COLOR, MONO) ->
 * d0 = its mode (0..3), d1 = the COLOR choice it keeps (dm_map code, 0 none). Reads only: no setting is written here
 * (dr4 on the camera: writing settings from the power-on path made the start slow and once froze it). The choices are
 * written when the owner changes the COLOR choice (dm_rec, from the SetValue(901) in sx_set). */
dm_turn:                          /* frame 24: (4) the mode */
 movbu d2,(dm_pos)
 mov d2,d3
 call dm_mode,[d2,d3],12
 mov d0,(4,sp)
 clr d1
 cmp 2,d0
 bne 9f
 mov dm_psid,a2                   /* its own COLOR choice */
 mov d2,d0
 asl2 d0
 add d0,a2
 mov (a2),d0
 call sget,[],4
 add -PV0,d0
 mov d0,d1
 cmp 1,d1
 bcs 8f
 cmp 5,d1
 bcs 9f
 cmp 11,d1
 bcs 8f
 cmp 31,d1
 bcs 9f
8:
 clr d1
9:
 mov (4,sp),d0
 ret [d2,d3,a2,a3],24

/* dm_rec: `call dm_rec,[d2,d3,a2,a3],36` from sx_set's SetValue(901, d1) before fl_set (a0 / a1 its own):
 * when the dial's position (dm_pos, known after the first dial event or the power-on mapping) is on COLOR, its own
 * choice = this value (COLOR k -> k + 1, film j -> 11 + j), written to its dm_psid setting if it changed. */
dm_rec:                           /* frame 36: (4) a0, (8) a1 of the SetValue, (12) tid, (16) d1 */
 mov a0,(4,sp)
 mov a1,(8,sp)
 movbu (el_hold),d0               /* after the early load, before the first shutter event: a menu pick (GUI task) only, */
 cmp 0,d0                         /* never a camera start-up write */
 beq 01f
 mov d1,(16,sp)
 mov sp,a0
 add 12,a0
 call get_tid,[a2],4
 mov (16,sp),d1
 cmp 0,d0
 bne 9f
 movhu (12,sp),d0
 movhu (el_tid),d3
 cmp d3,d0
 bne 9f
 mov 1,d0
 movbu d0,(el_pick)
 clr d0                           /* a menu pick: the camera's start-up is over, the first look (gx_map) need not */
 movbu d0,(el_hold)               /* wait for a shutter event */
01:
 movbu (dm_pos),d3
 cmp 4,d3
 bcc 9f
 mov d1,d2                        /* the value -> a dm_map code */
 mov d1,d0
 call fl_k,[],0
 cmp 0,d0
 blt 1f
 add 1,d0
 bra 2f
1:
 mov d2,d0
 add -FV0,d0
 cmp 20,d0
 bcc 9f
 add 11,d0
2:
 mov d0,d2                        /* code */
 call dm_mode,[d2,d3],12          /* (d3 = the position) */
 cmp 2,d0
 bne 9f
 mov dm_psid,a2
 mov d3,d0
 asl2 d0
 add d0,a2
 mov (a2),d0
 call sget,[],4
 mov d2,d1
 add PV0,d1
 cmp d1,d0
 beq 9f
 mov (a2),d0
 mov (4,sp),a0
 mov (8,sp),a1
 call dm_put,[d2,d3,a2,a3],80
9:
 ret [d2,d3,a2,a3],36

/* dm_mode: `call dm_mode,[d2,d3],12`, d3 = a position 0..3 -> d0 = its mode 0..3 (its row: Normal = its own). Uses
 * a0, a1, d1. */
dm_mode:
 mov dm_sid,a0
 mov d3,d0
 asl2 d0
 add d0,a0
 mov (a0),d0
 call sget,[],4
 add -DV1,d0
 cmp 5,d0
 bcc 1f
 cmp 0,d0
 beq 1f
 add -1,d0
 ret [d2,d3],12
1:
 mov d3,d0
 ret [d2,d3],12

/* dm_put: `call dm_put,[d2,d3,a2,a3],80`, d0 = a setting, d1 = its value, a0 / a1 = the SetValue's: through the
 * manager (as sx_set's own family write) */
dm_put:
 call manager,[d2,d3,a2,a3],68
 ret [d2,d3,a2,a3],80

 .balign 4
dm_fam:
 .long SID_CRT_MODE, SID_ART_MODE, SID_COLOR_MODE, SID_MONO_MODE
dm_ok:                            /* `call dm_ok,[],0` -> d1 1 when P is valid and the films are loaded, else 0
                                   * (PVAL's checks with d1 / a1; d0, a0 and a1 kept: a1 is the SetValue's mode).
                                   * dr6: a1 on the stack, not in a global (two tasks may be here at once) */
 add -4,sp
 mov a1,(0,sp)
 movbu (el_hold),d1               /* L1: not after the early load until the first shutter event (the camera's own */
 cmp 0,d1                         /* start-up writes) */
 bne 9f
 movhu (STATE),d1
 add -1,d1
 cmp HMAX,d1
 bcc 9f
 btst 3,d1
 bne 9f
 mov d1,a1
 add POOL,a1
 mov (a1),d1
 cmp MAGIC,d1
 bne 9f
 mov (LPTR,a1),d1
 cmp 0,d1
 beq 9f
 mov 1,d1
 mov (0,sp),a1
 add 4,sp
 ret [],0
9:
 clr d1
 mov (0,sp),a1
 add 4,sp
 ret [],0

/* v0.27 dial rows (owner, 2026-11-10: set in the camera's Button Function menu, as the other buttons). One row per
 * position: CRT -> sid 571, ART -> 54, COLOR -> 55, MONO -> 1966 (buttons of other OM bodies with row, item and picker
 * entries; 571's validator record is 1967's, an unused movie button). Values DV0 + code: 0 Normal (the position's own
 * mode), 1..4 COLOR k, 11..30 FILM 1..20. Pickers: variants of keys 9 / 11 / 12 / 13 with our 25 options (build.py). */
 .set DV0, 3800                   /* dr1 / dr2 values (read as Normal now) */
 .set DV1, 3900                   /* dr3: DV1 + 0 Normal, 1 CRT, 2 ART, 3 COLOR, 4 MONO */
 .set PV0, 4000
 .set LV0, 4100
 .set ST_DC0, 0x7f48              /* "CRT", "ART", "COLOR", "MONO" (dr3) */
 .set ST_DH, 0x7f4c               /* the options' help text */
 .set ST_DF0, 0x7f50              /* "FILM 1".."FILM 20" (cells and the row's value; the title has the film's name) */
 .balign 4
dm_sid:
 .long 571, 54, 55, 1966          /* CRT, ART, COLOR, MONO */
dm_psid:                          /* dr3: each position's own COLOR choice (PV0 + dm_map code): unused movie buttons */
 .long 1958, 1277, 1275, 1284
dm_pos:                           /* the dial's position (0..3) once known this power-on, else 0xff */
 .byte 0xff
 .balign 4
dm_plist:                         /* their values: PV0 (none), PV0 + 1..4 (COLOR k), PV0 + 11..30 (FILM n) */
 .short PV0, PV0 + 1, PV0 + 2, PV0 + 3, PV0 + 4
 .short PV0 + 11, PV0 + 12, PV0 + 13, PV0 + 14, PV0 + 15, PV0 + 16, PV0 + 17, PV0 + 18, PV0 + 19, PV0 + 20
 .short PV0 + 21, PV0 + 22, PV0 + 23, PV0 + 24, PV0 + 25, PV0 + 26, PV0 + 27, PV0 + 28, PV0 + 29, PV0 + 30
dm_pend:
dm_llist:
 .short LV0, LV0 + 1, LV0 + 2, LV0 + 3
dm_llend:
 .balign 4
/* dm_boot (dr3..dr6: the power-on mapping) removed in dr7: with the dial moved while off, every version of it hung
 * the camera at power-on (dr3 / dr5 / dr6 on the camera). A half-press or a dial turn applies the mapping. */
dm_get:                           /* from sl_get (d0 one of the four, a1 -> the value; `rets`): the stored value, any
                                   * value that is not one of ours (the other bodies' defaults) read as Normal */
 add -12,sp                       /* (0) call slot, (4) a1, (8) mdr */
 mov a1,(4,sp)
 mov mdr,d1
 mov d1,(8,sp)
 call sget,[],4
 mov (8,sp),d1
 mov d1,mdr
 mov (4,sp),a1
 add 12,sp
 mov d0,d1
 add -DV1,d1
 cmp 5,d1
 bcs 1f
 clr d1
1:
 add DV1,d1
 mov d1,(a1)
 clr d0
 rets
 .balign 4
dm_list:                          /* the options (validator list), in the picker's order */
 .short DV1, DV1 + 1, DV1 + 2, DV1 + 3, DV1 + 4
dm_lend:
 .balign 4
dm_lab:                           /* {value, string << 16 | 4, 0x61570e04}: Normal (616), COLOR k, film n's name */
 .space 12 * 25
dm_hlp:                           /* the same with the help text */
 .space 12 * 25
dm_tit:                           /* the same with the picker titles: film n's name (ST_F0 + n - 1) */
 .space 12 * 25
dm_strs:                          /* ST_DC0 .. ST_DF0 + 19 */
 .long dm_s1, dm_s2, dm_s3, dm_s4, dm_sh, dm_sh, dm_sh, dm_sh
 .long dm_f1, dm_f2, dm_f3, dm_f4, dm_f5, dm_f6, dm_f7, dm_f8, dm_f9, dm_f10, dm_f11, dm_f12, dm_f13, dm_f14, dm_f15, dm_f16, dm_f17, dm_f18, dm_f19, dm_f20
dm_f1:
 .short 70, 73, 76, 77, 32, 49, 0
dm_f2:
 .short 70, 73, 76, 77, 32, 50, 0
dm_f3:
 .short 70, 73, 76, 77, 32, 51, 0
dm_f4:
 .short 70, 73, 76, 77, 32, 52, 0
dm_f5:
 .short 70, 73, 76, 77, 32, 53, 0
dm_f6:
 .short 70, 73, 76, 77, 32, 54, 0
dm_f7:
 .short 70, 73, 76, 77, 32, 55, 0
dm_f8:
 .short 70, 73, 76, 77, 32, 56, 0
dm_f9:
 .short 70, 73, 76, 77, 32, 57, 0
dm_f10:
 .short 70, 73, 76, 77, 32, 49, 48, 0
dm_f11:
 .short 70, 73, 76, 77, 32, 49, 49, 0
dm_f12:
 .short 70, 73, 76, 77, 32, 49, 50, 0
dm_f13:
 .short 70, 73, 76, 77, 32, 49, 51, 0
dm_f14:
 .short 70, 73, 76, 77, 32, 49, 52, 0
dm_f15:
 .short 70, 73, 76, 77, 32, 49, 53, 0
dm_f16:
 .short 70, 73, 76, 77, 32, 49, 54, 0
dm_f17:
 .short 70, 73, 76, 77, 32, 49, 55, 0
dm_f18:
 .short 70, 73, 76, 77, 32, 49, 56, 0
dm_f19:
 .short 70, 73, 76, 77, 32, 49, 57, 0
dm_f20:
 .short 70, 73, 76, 77, 32, 50, 48, 0
dm_s1:
 .short 67, 82, 84, 0
dm_s2:
 .short 65, 82, 84, 0
dm_s3:
 .short 67, 79, 76, 79, 82, 0
dm_s4:
 .short 77, 79, 78, 79, 0
dm_sh:
 .short 84, 104, 101, 32, 112, 105, 99, 116, 117, 114, 101, 32, 109, 111, 100, 101, 32, 116, 104, 105, 115, 13, 10, 67, 114, 101, 97, 116, 105, 118, 101, 32, 68, 105, 97, 108, 32, 112, 111, 115, 105, 116, 105, 111, 110, 32, 117, 115, 101, 115, 46, 13, 10, 79, 110, 32, 67, 79, 76, 79, 82, 32, 105, 116, 32, 107, 101, 101, 112, 115, 32, 105, 116, 115, 32, 111, 119, 110, 32, 99, 104, 111, 105, 99, 101, 46, 0

/* ---------------------------------------------------------------- v0.27 arrow keys (feature/v0.27-buttons)
 * Owner (ak5): the camera's own Direct Function (▲ Exp comp, ◀ AF area, ▶ ▼ assignable) is replaced by ours: with
 * ✥ = Direct Function all four keys run their assigned functions, shown with our ▲◀▶▼ picture (Off / [·:·] grey the
 * four rows as stock).
 * All four arrow keys in the stills Button Function menu with one list (ar_list): the Fn buttons' functions without
 * the six that cannot work from an arrow (Magnify, Multi Function, HDR, High Res, Live ND, Live GND: PR #26 camera test
 * 2; they use the arrows themselves), plus the arrows' own Flash, Drive, Power Zoom and Touch Lock. build.py: the
 * validator records of ▶ (53) and ▼ (51) point at ar_list; ▲ (50) and ◀ (52) take the validator / row / picker entries
 * of sids 1957 and 572 (buttons of other OM bodies, not on the OM-3; ▲ as PR #26, camera-tested); the stills row list
 * and item-info records gain ▲ ◀; the ▲ / ◀ rules lose their Direct Function branch; the arrows' releases and long
 * presses reach the functions' states by dl_look. Based on PR #26 by ryanbughuang (research/upkey, research/BUTTONS.md).
 * Keystone Comp. (682) and Flicker Scan (3428) are not in ar_list: their screens take the arrows' presses for their
 * own adjustment, so an arrow turns them on and not off (camera-tested, #101, #213). REC (44) is out too: a press on an
 * arrow starts no recording (camera-tested, #213). An arrow that has one of the three stored reads Off (ar_rd). */
.section .ext12,"ax"
ar_get:                           /* .hook_ag (the dispatcher's value read, frame `call ..,[d2],8`, d0 = the key's sid):
                                   * ▲ (50) / ◀ (52) by the arrow-pad mode (sid 158): Direct Function -> the assigned
                                   * function; [·:·] -> AF area (85); Off -> nothing (▲) / AF area (◀, as stock) */
 mov d0,d2
 cmp 50,d2
 beq 1f
 cmp 52,d2
 beq 1f
 mov 3413,d1                      /* the stock bytes */
 mov d1,d0
 jmp ar_vback
1:
 mov 158,d0
 call ar_getv,[d2,a2],24          /* d0 = the arrow-pad mode */
 cmp 2,d0
 beq 8f
 cmp 52,d2
 beq 7f
 cmp 1,d0
 bne 6f
7:
 mov 85,d0
 ret [d2],8
6:
 mov 3200,d0
 ret [d2],8
8:
 jmp ar_vget                      /* mov d2,d0; call the getter; ret [d2],8: the assigned value */
 .set DG0, 0x7fd0                 /* v0.27 polish 2 body diagrams (dg_get) */
 .set NDG, 12
 .set DGW, 422
 .set DGH, 446
 .set DGCAP, 65536
 .set DG_WRK, 0x60fbd000          /* #124: the two output buffers (dg_b0): scratch RAM above section 6's loaded end */
 .set DGBG, 33
ar_ic:                            /* .hook_ic: our ▲ / ◀ / ▲◀▶▼ pictures (AR_IC0 + 0..2), else ic_get */
 mov d0,d1
 exthu d1
 cmp DG0,d1                       /* v0.27 polish 2: the body diagrams (dg_get) */
 bcs 0f
 cmp DG0 + NDG,d1
 bcc 0f
 jmp dg_get
0:
 cmp AR_IC0,d1
 bcs 1f
 cmp AR_IC0 + 32,d1
 bcc 1f
 add -AR_IC0,d1
 asl2 d1
 mov ar_ent,a0
 add d1,a0
 retf [],0
1:
 jmp ls_ic                        /* Lowest S/S on a dial: its Dial Function picture (minss.s ls_ic), then Dial Swap's row picture (dialswap.s ds_ic), then crop modes: our labels (crop.s), then ic_get */
 .set AR_IC0, 0x7fe0              /* clear of Caduceus' 0x7f80..0x7fc3 (PR #26's ▲ id) */
 .balign 4
ar_ent:
 .long ar_d0, ar_d1, ar_d2, ar_d3, ar_d4, ar_d5, ar_d6, ar_d7, ar_d8, ar_d9, ar_d10, ar_d11, ar_d12, ar_d13, ar_d14
 .long ar_d15, ar_d16, ar_d17, ar_d18, ar_d19, ar_d20, ar_d21, ar_d22, ar_d23, ar_d24, ar_d25, ar_d26, ar_d27, ar_d28
 .long ar_d29, ar_d30, ar_d31
ar_d0:                            /* <6H3I> descriptors, filled by build.py (firmware/mkicons.py arrow_streams) */
 .short 14, 0, 0, 8, 0, 0
 .long 0, 0, 0
ar_d1:
 .short 14, 0, 0, 8, 0, 0
 .long 0, 0, 0
ar_d2:
 .short 14, 0, 0, 8, 0, 0
 .long 0, 0, 0
/* v0.27 dial rows (mkicons.dial_streams): 3..6 the icons CRT, ART, COLOR, MONO; 7..31 the value pictures Normal,
 * COLOR 1-4, FILM 1-20 (ids AR_IC0 + n) */
 .irp n, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31
ar_d\n:
 .short 14, 0, 0, 8, 0, 0
 .long 0, 0, 0
 .endr
ar_l158:                          /* the arrow-pad mode's option labels (build.py: Direct Function's picture -> ours) */
 .space 12 * 3
ar_vp:                            /* the same for the ✥ choice screen's picture list (picker variant 0x61571c48) */
 .space 12 * 3
ar_list:                          /* the arrows' functions (codes; their names: research/NOTES.md "v0.27 arrow keys") */
 .short 3348, 3349, 3350, 3351, 3456, 22, 9, 84, 6, 3341, 3437, 157, 3462, 1356, 266, 2136, 1468
 .short 475, 90, 140, 216, 404, 856, 69, 88, 1327, 3450, 1712, 1175, 85, 3297, 567, 1898, 106, 2133, 36, 3408
 .short 452, 1108, 3279, 16, 3265, 3409, 425, 3200
ar_lend:
 .balign 4
ar_lab:                           /* value labels {code, string << 16 | type, ptr} for ar_list (build.py, from the Fn
                                   * buttons' and the arrows' label lists) */
 .space 12 * 45
ar_rows:                          /* the stills Button Function rows (build.py) */
 .space 2 * 16
 .balign 4
ar_items:                         /* their item-info records, 28 B each (build.py) */
 .space 28 * 16
ar_pay:                           /* the ▲ / ◀ / ▲◀▶▼ / dial-row picture streams (build.py fills them: 19061 B in v0.27.1;
                                   * v0.28 space: was 81920, sized to fit, build.py asserts they still fit) */
 .space 20480
ar_pend:
 .balign 4
dl_keys:                          /* the stock key table plus Delete's record (build.py fills it) */
 .space 16 * 29
dl_kend:
dl_full:                          /* the stock full-button press list plus Delete's (build.py fills it) */
 .space 4 * 16
dl_fend:
dl_oks:                           /* the stills Button Function's OK entries plus Delete's (build.py fills it) */
 .space 24 * 16
dl_moks:                          /* the movie Button Function's OK entries plus Delete's (build.py fills it) */
 .space 24 * 16
dl_mitems:                        /* the movie rows' item-info records plus Delete's, 28 B each (build.py) */
 .space 28 * 10
dl_mrows:                         /* the movie Button Function rows plus Delete's (build.py) */
 .space 2 * 10
 .balign 4
 .set DL_SID, 570
 .set DL_MSID, 1276
 .set AR_UPP, 0x100000a            /* ▲'s press event; ▼ ◀ ▶ are + 4 / 8 / 12 */
 .set AFON_PRESS, 0x1000032
 .set DL_PRESS, 0x1000026          /* Delete's press event (its release is + 1) */
 .set DL_IC, 14135                /* the camera's trash picture, as on its name-entry screens */
 .set DL_OTHER, 3333              /* the other body's default, no function and not in Fn's list */
dl_get:                           /* from sl_get (d0 DL_SID / DL_MSID, a1 -> the value; `rets`): DL_OTHER reads
                                   * None, so the picker finds the value in its list */
 add -12,sp                       /* (0) call slot, (4) a1, (8) mdr */
 mov a1,(4,sp)
 mov mdr,d1
 mov d1,(8,sp)
 call sget,[],4
 mov (8,sp),d1
 mov d1,mdr
 mov (4,sp),a1
 add 12,sp
 cmp DL_OTHER,d0
 bne 1f
 mov 3200,d0
1:
 mov d0,(a1)
 clr d0
 rets
.set AR_KEYST, 682                /* Keystone Comp. */
.set AR_FLICK, 3428               /* Flicker Scan */
.set AR_REC, 44                   /* REC */
ar_rd:                            /* from sl_get (d0 50..53, a1 -> the value; `rets`): one that does not
                                   * work on an arrow (AR_KEYST, AR_FLICK, AR_REC) reads as Off */
 add -12,sp                       /* (0) call slot, (4) a1, (8) mdr */
 mov a1,(4,sp)
 mov mdr,d1
 mov d1,(8,sp)
 call sget,[],4
 mov (8,sp),d1
 mov d1,mdr
 mov (4,sp),a1
 add 12,sp
ar_rdv:                           /* d0 = the stored value (emu_test enters here) */
 cmp AR_KEYST,d0
 beq 1f
 cmp AR_FLICK,d0
 beq 1f
 cmp AR_REC,d0
 bne 2f
1:
 mov 3200,d0
2:
 mov d0,(a1)
 clr d0
ar_rdx:
 rets
dl_lv:                            /* live view's Delete press handler (a0, a1 as the state machine passes them): a
                                   * Multiple Exposure frame to delete -> stock; else the button function, as AF-ON */
 add -16,sp                       /* (0) call slot, (4) a0, (8) a1, (12) mdr */
 mov a0,(4,sp)
 mov a1,(8,sp)
 mov mdr,d0
 mov d0,(12,sp)
 call dl_mexp,[d2,d3,a2],28
 mov (12,sp),d1
 mov d1,mdr
 mov (8,sp),a1
 mov (4,sp),a0
 add 16,sp
 cmp 0,d0
 beq 1f
 jmp dl_mx
1:
 jmp dl_fn
dl_look:                          /* .hook_dl (a3 = found, a2 = its handler, d0 = the event, a1 = the block's end,
                                   * d1 = its length): a shooting state with no entry for a Delete press / release /
                                   * long press walks its block again for AF-ON's, so Delete leaves a function's state
                                   * as AF-ON does. #101: the long press too (AF-ON's runs the function's long-press
                                   * step, e.g. Keystone off, by the pressed button's own setting). Playback (0x57xx)
                                   * keeps its own.
                                   * #213: an arrow's release / long press the same, in the button functions' states
                                   * (0x59xx). Only for the arrow that opened the function (ak_op): one pressed while
                                   * another button is held changes nothing. Not in 0x5916, where the arrows have a use
                                   * of their own. Uses d3: the walk starts it again and its return restores it. */
 mov d0,d2
 add -AR_UPP,d2
 cmp 16,d2                        /* ▲ ▼ ◀ ▶: + 0 / 4 / 8 / 12, each press, release, long press */
 bcc ak_no
 mov (40,sp),a0                   /* the state machine; (188) = the current state */
 mov (188,a0),d3
 add -0x5900,d3
 and 3,d2
 beq ak_press
 cmp 0,a2
 bne ak_no                        /* the state has its own handler */
 cmp 0x16,d3
 beq ak_no
 cmp 0x100,d3
 bcc ak_no
 mov d0,d3
 sub d2,d3                        /* this arrow's press event */
 mov (ak_op),a0
 cmp d3,a0
 bne ak_no
 mov AFON_PRESS,d3
 add d2,d3                        /* AF-ON's release / long press */
 cmp 0,a3
 bne ak_null
 mov d3,d0
 bra dl_again
ak_press:                         /* ak_op = the arrow, or 0 when a button function is already open */
 cmp 0x100,d3
 bcs 1f
 mov d0,d2
1:
 mov d2,(ak_op)
 bra ak_no
ak_null:                          /* listed without a handler: AF-ON's entry is further on among the key events */
 add 16,a1
 mov (a1),d2
 cmp d3,d2
 beq 2f
 add -0x1000000,d2
 cmp 0x100,d2
 bcs ak_null
 bra ak_no
2:
 mov d3,d0
 mov 1,d1
 jmp dl_walk
 .balign 4
ak_op: .long 0                    /* the press event of the arrow that opened a button function, else 0 */
ak_no:
 cmp 0,a3
 bne 8f
 cmp DL_PRESS,d0                  /* d0 = DL_PRESS .. DL_PRESS + 2 (press, release, long press); d0 kept otherwise */
 bcs 9f
 cmp DL_PRESS + 3,d0
 bcc 9f
 mov (40,sp),a0                   /* the state machine; (188) = the current state */
 mov (188,a0),d2
 add -0x5100,d2
 cmp 0x600,d2                     /* 0x5100..0x56ff */
 bcs 2f
 add -0x700,d2
 cmp 0x400,d2                     /* 0x5800..0x5bff */
 bcc 9f
2:
 add AFON_PRESS - DL_PRESS,d0     /* AF-ON's press / release / long press */
dl_again:                         /* walk the block again for d0 */
 mov d1,d2
 asl2 d2
 asl2 d2
 sub d2,a1
 jmp dl_walk
8:
 cmp 0,a2
 beq 9f
 mov sp,a0
 jmp dl_hit
9:
 jmp dl_none
