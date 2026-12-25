/* Each shooting mode's own films and settings: the label during a live dial turn, the custom modes' films, and the
 * settings kept for each mode.
 * Entry points: cm_hp (each shutter event), cm_ld and ss_ld (read the records once a power-on), ss_photo (is this
 * a photo mode). */
.section .ext12,"ax"

/* ---- The shooting screen's label during a live dial turn (#54, owner 2026-11-15: no picture while the switch waits).
 * The camera sets the new mode's picture mode at the turn and draws the label from the films still loaded, so it
 * showed the old looks' "COLOR1*" until the switch. lv_hold is set while rc_go waits for the mode's code (its wait,
 * and the 901 hook when the camera writes first), and fl_lvp then answers lv_slot, a picture with no ink. Every other
 * way out of rc_go clears it (lv_end). The label is drawn only when the shooting screen's record (data item 38, 464 B)
 * is written: the camera writes it (0x6122fb93) only when its contents differ (0x61230448), so neither a same-value
 * 901 write nor none at all redraws it. lv_end writes the record back as it is, as the camera does, which marks it
 * changed, and the screen then asks the label again. */
 .set LV_ITEM, 38                 /* the shooting screen's record in the camera's data store (0x6036f6e4) */
 .set LV_RLEN, 464
lv_due:                           /* `call lv_due,[d2,d3],12` from sx_set's 901: lv_hold <- 1 when a photo mode's switch
                                   * waits (rc_pend) or the mode's code is not yet a mode (cm_code 0xC0..). Keeps d1, a0,
                                   * a1. Only with the films in: without them no rc_go runs to clear the hold, and the
                                   * camera's own label would stay blank. */
 mov d1,d2
 mov a0,d3
 call dm_ok,[],0                  /* films loaded? (d1; d0, a0, a1 kept) */
 cmp 0,d1
 beq 9f
 movbu (rc_pend),d0
 cmp 0,d0
 bne 1f
 movbu (cm_code),d0
 cmp 0xc0,d0
 bcs 9f
1:
 call ss_photo,[],0
 cmp 0,d0
 beq 9f
 mov 1,d0
 movbu d0,(lv_hold)
9:
 mov d2,d1
 mov d3,a0
 ret [d2,d3],12

lv_end:                           /* `call lv_end,[],4` from rc_go: lv_hold <- 0; when it was set, the shooting screen's
                                   * record written back (the label redrawn). Uses d0, d1, a0, a1. */
 movbu (lv_hold),d0
 cmp 0,d0
 beq 9f
 clr d0
 movbu d0,(lv_hold)
 mov lv_rec,a0
 mov LV_ITEM,d0
 mov LV_RLEN,d1
 call ds_get,[],4
 cmp 0,d0
 beq 9f
 mov lv_rec,a0
 mov LV_ITEM,d0
 mov LV_RLEN,d1
 mov 0,a1
 call prop_set,[d2,a2],16
9:
 ret [],4

lv_chk:                           /* `call lv_chk,[],4` from fl_lvp -> d0 1 for no picture: lv_hold set, or a photo
                                   * look after the first whose dial mode (cm_gnow) is not the group the films are in
                                   * (CM_LAST). The camera can change the picture mode at a turn with no 901 write and
                                   * read as video until the mode's code comes (DS3d), so rc_go cannot hold it. Sets
                                   * lv_hold, so the switch's lv_end redraws. Uses d0, d1, a0, a1. */
 movbu (lv_hold),d0
 cmp 0,d0
 bne 8f
 movbu (cm_init),d0
 cmp 0,d0
 beq 9f
 movbu (UI_PSW),d0
 cmp 2,d0
 bne 7f
 call dm_ok,[],0
 cmp 0,d1
 beq 7f
 call cm_gnow,[],0
 movbu (cm_ram + CM_LAST),d1
 cmp d1,d0
 beq 7f
 mov 1,d0
 movbu d0,(lv_hold)
8:
 mov 1,d0
 ret [],4
7:
 clr d0
9:
 ret [],4

lv_hold:
 .byte 0
 .balign 4
lv_slot:                          /* a slot word, as ic_get answers */
 .long lv_desc
lv_desc:                          /* as fl_lvp's: format 14, 96 x 44, the picture by its uncached address */
 .short 14, 96, 44, 8, 0, 0
 .long lv_pend - lv_pic, lv_pic + 0x40000000, 0
 .balign 8
lv_pic:                           /* type-11 stream (mkicons.encode11): 96 x 44 of color 0, as "FILM N" around its ink */
 .byte 43, 0xf0, 5, 11
 .rept 52
 .long 0x0f00f00f, 0x000f00f0     /* 5 runs of 16 */
 .endr
 .long 0x0f00f00f, 0x000000f0     /* the last 4 */
lv_pend:
 .balign 4
lv_rec:
 .space LV_RLEN

/* ---- Custom modes keep their own films (v0.30-dev k2, #41, owner 2026-11-14: "film saved with Assign"). Assign
 * (Shooting menu 1 > Custom Mode > Cn > Assign > Set) calls the facade's entry 18 (vtable word 0x60e574bc, stock
 * 0x60b8764c) with d0 = n - 1 (C1..C5 = 0..4), d1 = 0 (om-emu, menu 0x611a93be); cm_asg notes the films in use then
 * (P+LIDX, one look per COLOR) for that custom mode. At each mode-dial change (rc_go, after the camera's own swap) the
 * mode's code (the settings object's byte +24, behind the manager's handle: P 1, A 2, C1..C5 53..57) picks the group;
 * on a group change P / A / S / M / B's films are kept when leaving them, and the new group's come back: a custom mode
 * its Assign films, P / A / S / M / B theirs (a custom mode's changes are forgotten, the camera's "Save Settings:
 * Reset"; "Keep" is not followed yet). A film switch here is fl_sw's own (its no-capture reset flag: the camera's
 * settings already hold the new mode's, so nothing is captured into the film being left). Kept in M's free tail at
 * +0x3B000 ('OM3C', CRC), written as ub_put writes its block. The first GUI event after the films are in looks once,
 * so a dial moved while the camera was off is handled then (not at start-up: STATE is 0 until the first half-press). */
 .set CM_C, 0x6295b700            /* M image + 0x3B000 */
 .set CM_U, 0xa295b700
 .set CM_MAGIC, 0x43334d4f        /* "OM3C" */
 .set CM_LEN, 48                  /* +0 magic, +4 u16 2, +6 u16 len, +8 crc(12..), +12 flags (bit n: Cn+1 set, bit 7: P
                                   * group's films kept), +13 last group (0..4 C1..C5, 5 P group, 0xff none), +14 the P
                                   * group's choice, +16 the P group's 4 looks, +20 C1..C5's 4 looks each, +40 C1..C5's
                                   * choice. A choice (k3) = the picture mode's 901 value: FV0 + j for film j, else
                                   * COLOR k's own picture mode (54, 55, 56, 64); 0 = not COLOR 1..4 (left alone) */
 .set CM_VER, 2                   /* k3: v1 records (k2, no choice) are not read */
 .set CM_FL, 12
 .set CM_LAST, 13
 .set CM_PM, 14
 .set CM_P, 16
 .set CM_S, 20
 .set CM_SPM, 40

cm_asg:                           /* facade entry 18 (Assign), entered by `calls`: d0 slot, d1 0 Set, a0 the facade */
 movm [d2,d3,a2,a3],(sp)
 add -16,sp                       /* (0) call slot, (4) d0, (8) d1, (12) a0 */
 mov d0,(4,sp)
 mov d1,(8,sp)
 mov a0,(12,sp)
 call cm_rec,[d2,d3,a2,a3],20     /* d0, d1 as entered */
 mov (4,sp),d0
 mov (8,sp),d1
 mov (12,sp),a0
 add 16,sp
 movm (sp),[d2,d3,a2,a3]
 jmp cm_stock                     /* the camera's own Assign (0x60b8764c, editor.ld) */

cm_rst:                           /* per-mode p2: facade entry 19 (Assign > Reset; vtable word 0x60e574c0, stock 0x60b86aaf,
                                   * om-emu: the menu's Reset > OK calls it with d0 = the custom mode 0..4; Set is entry 18),
                                   * entered by `calls`: no films of ours for it any more, and its rows built from the
                                   * films as built at its next entry (cm_rec's clear path, ss_rst); then the camera's own */
 movm [d2,d3,a2,a3],(sp)
 add -20,sp                       /* (0) call slot, (4) d0, (8) d1, (12) a0, (16) a1 */
 mov d0,(4,sp)
 mov d1,(8,sp)
 mov a0,(12,sp)
 mov a1,(16,sp)
 mov 1,d1
 call cm_rec,[d2,d3,a2,a3],20
 mov (4,sp),d0
 mov (8,sp),d1
 mov (12,sp),a0
 mov (16,sp),a1
 add 20,sp
 movm (sp),[d2,d3,a2,a3]
 jmp cm_xstock

cm_rec:                           /* `call cm_rec,[d2,d3,a2,a3],20`: d0 = slot 0..4, d1 = 0 (Set) or other (clear) */
 mov d0,d2
 mov d1,d3
 cmp 5,d2
 bcc 9f
 call fnl_as,[d2,d3,a2,a3],20     /* #144: the Fn lever's set for that custom mode too (fnlever.s; d0, d1 as entered) */
 call cm_ld,[d2,d3,a2,a3],20
 movbu (cm_ram + CM_FL),d0
 mov 1,d1
 asl d2,d1
 cmp 0,d3
 beq 1f
 not d1                           /* not Set: no films for that custom mode */
 and d1,d0
 movbu d0,(cm_ram + CM_FL)
 mov d2,d0
 call ss_rst,[d2,d3,a2,a3],20     /* p1: its rows built from the films at its next entry */
 bra 8f
1:
 PVAL 9f
 mov (LPTR,a2),a0
 cmp 0,a0
 beq 9f                           /* no films loaded: nothing to keep */
 movbu (cm_ram + CM_FL),d0
 mov 1,d1
 asl d2,d1
 or d1,d0
 movbu d0,(cm_ram + CM_FL)
 mov d2,d0
 asl2 d0
 mov cm_ram + CM_S,a0
 add d0,a0
 mov a2,a1
 add LIDX,a1
 mov 4,d1
 call ub_cpy,[],0
 call cm_val,[d2,d3,a2,a3],20     /* k3: the picture mode chosen, too */
 mov cm_ram + CM_SPM,a0
 movbu d0,(d2,a0)
 mov (cm_na),d0
 inc d0
 mov d0,(cm_na)
 mov d2,d0
 call ss_asg,[d2,d3,a2,a3],20     /* p1: its rows <- the mode now */
8:
 call cm_wr,[d2,d3,a2,a3],20
 call ss_wr,[d2,d3,a2,a3],20      /* p1 */
9:
 ret [d2,d3,a2,a3],20

cm_go:                            /* `call cm_go,[d2,d3,a2,a3],24` from rc_go, a2 = P (films in). The group now
                                   * (cm_gnow); the first look after the films are in enters it whatever came before; a
                                   * change saves the group being left when it keeps its changes (P / A / S / M always,
                                   * a custom mode set to Save Settings: Hold, k6) and enters the new one (its kept
                                   * films and choice, cm_load). A Recall (cm_force, k6) loads that custom mode's films
                                   * into the group now and keeps them there when the group keeps its changes. */
 call cm_ld,[d2,d3,a2,a3],20
 movbu (cm_init),d0
 movbu d0,(cm_first)              /* 0: the first look */
 mov 1,d0
 movbu d0,(cm_init)
 mov (cm_sw),d0
 mov d0,(cm_sw0)
 clr d0
 movbu d0,(cm_pmw)
 call cm_gnow,[],0
 movbu d0,(cm_grp)
 movbu (cm_ram + CM_LAST),d1
 movbu d1,(cm_lst)
 movbu d0,(cm_ram + CM_LAST)
 movbu (cm_force),d1
 cmp 0,d1
 beq 1f
 clr d0                           /* a Recall of C(d1): its films into the group now */
 movbu d0,(cm_force)
 add -1,d1
 mov d1,d0
 call cm_src,[d2,d3,a2],16
 cmp 0,a3
 beq 8f
 call cm_load,[d2,d3,a2,a3],24
 movbu (cm_grp),d0
 call cm_hold,[d2,d3,a2,a3],20
 cmp 0,d0
 beq 8f
 movbu (cm_grp),d0
 call cm_save,[d2,d3,a2,a3],20
 bra 8f
1:
 movbu (cm_first),d1
 cmp 0,d1
 beq 05f                          /* the first look: enter the group now */
 movbu (cm_lst),d1
 movbu (cm_grp),d0
 cmp d0,d1
 bne 2f
 jmp 90f                          /* the same group: nothing */
2:
 mov d1,d0                        /* leaving cm_lst: kept when that group keeps its changes */
 call cm_hold,[d2,d3,a2,a3],20
 cmp 0,d0
 beq 3f
 movbu (cm_lst),d0
 call cm_save,[d2,d3,a2,a3],20
3:
 movbu (cm_grp),d0                /* entering cm_grp */
 call cm_src,[d2,d3,a2],16
 cmp 0,a3
 bne 4f
 call cm_val,[d2,d3,a2,a3],20     /* nothing kept for it: as it is (P keeps this from now) */
 movbu d0,(cm_gpm)
 movbu (cm_grp),d0
 cmp 5,d0
 bne 8f
 call cm_save,[d2,d3,a2,a3],20
 bra 8f
05:
 movbu (el_pick),d1               /* a film or COLOR picked after the early load, before this look: what is shown stays */
 cmp 0,d1
 beq 3b
 bra 8f
4:
 call cm_load,[d2,d3,a2,a3],24
8:
 call cm_wr,[d2,d3,a2,a3],20
90:
 movbu (rc_ti),d0                 /* the trace: shutter events, code, group | first, switched | picture mode */
 and 7,d0
 asl2 d0
 mov rc_tr,a0
 add d0,a0
 mov (lg_n),d0
 movbu d0,(a0)
 movbu (cm_code),d0
 movbu d0,(1,a0)
 movbu (cm_grp),d0
 movbu (cm_first),d1
 cmp 0,d1
 bne 98f
 or 0x80,d0
98:
 movbu d0,(2,a0)
 mov (cm_sw),d0
 mov (cm_sw0),d1
 sub d1,d0
 movbu (cm_pmw),d1
 or d1,d0
 movbu d0,(3,a0)
 movbu (rc_ti),d0
 inc d0
 movbu d0,(rc_ti)
 ret [d2,d3,a2,a3],24

/* cm_src (k6): `call cm_src,[d2,d3,a2],16`, d0 = a group -> a3 = its kept 4 looks (0: none), d1 = its choice. */
cm_src:
 movbu (cm_ram + CM_FL),d1
 mov 0,a3
 cmp 5,d0
 bne 1f
 btst 0x80,d1
 beq 9f
 mov cm_ram + CM_P,a3
 movbu (cm_ram + CM_PM),d1
 ret [d2,d3,a2],16
1:
 cmp 5,d0
 bcc 9f
 mov 1,d2
 asl d0,d2
 and d2,d1
 beq 9f
 mov d0,d2
 asl2 d0
 mov cm_ram + CM_S,a3
 add d0,a3
 mov cm_ram + CM_SPM,a0
 movbu (d2,a0),d1
 ret [d2,d3,a2],16
9:
 clr d1
 ret [d2,d3,a2],16

/* cm_hold (k6): `call cm_hold,[d2,d3,a2,a3],20`, d0 = a group -> d0 = 1 when it keeps its changes: P / A / S / M /
 * B always, a custom mode when its Save Settings is Hold (settings 1880..1883 for C1..C4, 2176 for C5 (#116):
 * 0 Reset, 1 Hold; om-emu). */
cm_hold:
 cmp 5,d0
 beq 1f
 bcc 8f
 add 1880,d0
 cmp 1884,d0                      /* #116: C5's Save Settings is 2176, not 1884 (om-emu: the menu's Hold writes 2176) */
 bne 2f
 mov 2176,d0
2:
 call sget,[],4
 cmp 1,d0
 beq 1f
8:
 clr d0
 ret [d2,d3,a2,a3],20
1:
 mov 1,d0
 ret [d2,d3,a2,a3],20

/* cm_save (k6): `call cm_save,[d2,d3,a2,a3],20`, d0 = a group, a2 = P: its kept looks <- P+LIDX, its choice <- cm_gpm,
 * its flag set -> d0 = 1 when anything changed. */
cm_save:
 clr d3
 cmp 5,d0
 bne 1f
 mov cm_ram + CM_P,a3
 mov cm_ram + CM_PM,a1
 mov 0x80,d2
 bra 2f
1:
 mov d0,d2
 asl2 d0
 mov cm_ram + CM_S,a3
 add d0,a3
 mov cm_ram + CM_SPM,a1
 add d2,a1
 mov 1,d0
 asl d2,d0
 mov d0,d2
2:
 movbu (cm_ram + CM_FL),d0
 mov d0,d1
 or d2,d1
 cmp d0,d1
 beq 3f
 movbu d1,(cm_ram + CM_FL)
 mov 1,d3
3:
 movbu (cm_gpm),d0
 movbu (a1),d1
 cmp d0,d1
 beq 4f
 movbu d0,(a1)
 mov 1,d3
4:
 clr d2
5:
 mov a2,a0
 add d2,a0
 movbu (LIDX,a0),d0
 movbu (d2,a3),d1
 cmp d0,d1
 beq 6f
 movbu d0,(d2,a3)
 mov 1,d3
6:
 inc d2
 cmp 4,d2
 bcs 5b
 mov d3,d0
 ret [d2,d3,a2,a3],20

/* cm_load (k6, k3..k5's switch): `call cm_load,[d2,d3,a2,a3],24`, a2 = P, a3 = 4 looks, d1 = their choice: each
 * COLOR whose look differs switches with fl_sw's no-capture flag; then the choice's picture mode through the manager
 * when it differs or a film switched (the camera redraws), then the Creative Dial position's memory (dm_rec). cm_gpm =
 * the choice after. Local (4) the choice. */
cm_load:
 mov d1,(4,sp)
 clr d2
7:
 movbu (d2,a3),d3
 extb d3
 cmp 0,d3
 blt 8f
 cmp 5,d3
 bgt 8f
 mov a2,a0
 add d2,a0
 movbu (LIDX,a0),d0
 extb d0
 cmp d3,d0
 beq 8f
 movbu d3,(LIDX,a0)               /* what the wheel and readout show */
 movbu (ss_tm),d0                 /* p1: a trusted set: the camera already holds its values; only our slot */
 cmp 0,d0
 beq 81f
 call ss_lib,[d2,d3,a2,a3],20
 bra 82f
81:
 mov (TORG,a2),a0
 add TWO,a0
 mov 1,d0
 movbu d0,(TW_LEN + 1,a0)         /* fl_sw: no capture (the camera's settings now are the new mode's) */
 clr d0
 mov (rc_in),a0
 mov 0,a1
 call fl_sw,[d2,d3,a2,a3],40
82:
 mov 1,d0
 movbu d0,(DIRTY,a2)              /* the selection saved at the next half-press */
 mov (cm_sw),d0
 inc d0
 mov d0,(cm_sw)
8:
 inc d2
 cmp 4,d2
 bcs 7b
 mov (4,sp),d1
 cmp 0,d1
 bne 91f
 call cm_val,[d2,d3,a2,a3],20     /* no choice kept: the one now */
 movbu d0,(cm_gpm)
 ret [d2,d3,a2,a3],24
91:
 movbu d1,(cm_gpm)
 mov d1,d0                        /* -> COLOR k's own picture mode */
 cmp FV0,d0
 blt 93f
 add -FV0,d0
 clr d2
94:
 cmp 5,d0
 bcs 95f
 add -5,d0
 inc d2
 bra 94b
95:
 mov fl_cvt,a0
 add d2,a0
 movbu (a0),d0
93:
 mov d0,d3
 mov SID_PICTURE_MODE,d0
 call sget,[],4
 cmp d3,d0
 bne 96f
 mov (cm_sw),d0
 mov (cm_sw0),d1
 cmp d1,d0
 beq 97f
96:
 mov SID_COLOR_MODE,d0
 mov d3,d1
 mov (rc_in),a0
 mov 0,a1
 call manager,[d2,d3,a2,a3],68
 mov (cm_pms),d0
 inc d0
 mov d0,(cm_pms)
 mov 0x80,d0
 movbu d0,(cm_pmw)
97:
 call dm_know,[d2],8              /* the Creative Dial position if the dial code doesn't know it yet (k5) */
 mov (4,sp),d1
 mov (rc_in),a0
 mov 0,a1
 call dm_rec,[d2,d3,a2,a3],36
 ret [d2,d3,a2,a3],24

/* dm_know: `call dm_know,[d2],8`: dm_pos <- the Creative Dial's position from its family (897) when it is not known
 * yet. Reads only. Uses d0, d1, a0. */
dm_know:
 movbu (dm_pos),d0
 cmp 4,d0
 bcs 9f
 mov SID_MODE_FAMILY,d0
 call sget,[],4
 mov dm_fam,a0
 clr d1
1:
 mov (a0),d2
 cmp d2,d0
 beq 2f
 inc4 a0
 inc d1
 cmp 4,d1
 bcs 1b
 bra 9f
2:
 movbu d1,(dm_pos)
9:
 ret [d2],8

/* cm_val: `call cm_val,[d2,d3,a2,a3],20`, a2 = P -> d0 = the choice now (FV0 + j for a film on the picture mode's
 * COLOR k, else COLOR k's picture mode; 0 when the picture mode is not COLOR 1..4). */
cm_val:
 mov SID_PICTURE_MODE,d0
 call sget,[],4
 mov d0,d3
 call fl_k,[],0
 cmp 0,d0
 blt 8f
 mov d0,d2
 mov a2,a0
 add d2,a0
 movbu (LIDX,a0),d1
 extb d1
 cmp 1,d1
 blt 7f
 cmp 5,d1
 bgt 7f
 mov d2,d0
 asl2 d0
 add d2,d0
 add d1,d0
 add FV0 - 1,d0
 ret [d2,d3,a2,a3],20
7:
 mov d3,d0
 ret [d2,d3,a2,a3],20
8:
 clr d0
 ret [d2,d3,a2,a3],20

cm_ld:                            /* `call cm_ld,[d2,d3,a2,a3],20`: the record into cm_ram, once per power-on */
 movbu (cm_ok),d0
 cmp 0,d0
 bne 9f
 mov 1,d0
 movbu d0,(cm_ok)
 mov CM_C,a3
 mov (a3),d0
 cmp CM_MAGIC,d0
 bne 8f
 movhu (4,a3),d0
 cmp CM_VER,d0
 bne 8f
 movhu (6,a3),d0
 cmp CM_LEN,d0
 bne 8f
 mov -1,d0
 mov a3,a0
 add 12,a0
 mov CM_LEN - 12,d1
 call sd_crc,[d2,d3],12
 not d0
 mov (8,a3),d1
 cmp d1,d0
 bne 8f
 mov cm_ram,a0
 mov a3,a1
 mov CM_LEN,d1
 call ub_cpy,[],0
 mov 1,d0
 movbu d0,(cm_v0)
 bra 9f
8:
 mov cm_ram,a0
 mov CM_LEN,d1
 call ub_zero,[],0
 mov 0xff,d0
 movbu d0,(cm_ram + CM_LAST)
9:
 ret [d2,d3,a2,a3],20

cm_wr:                            /* `call cm_wr,[d2,d3,a2,a3],20`: cm_ram -> M (both aliases), as ub_put writes */
 mov CM_MAGIC,d0
 mov d0,(cm_ram)
 mov CM_VER,d0
 movhu d0,(cm_ram + 4)
 mov CM_LEN,d0
 movhu d0,(cm_ram + 6)
 mov -1,d0
 mov cm_ram + 12,a0
 mov CM_LEN - 12,d1
 call sd_crc,[d2,d3],12
 not d0
 mov d0,(cm_ram + 8)
 clr d0
 call LOCK,[d2],8
 mov d0,d3
 movbu (UB_BUSY),d0
 cmp 0,d0
 bne 8f                           /* the camera is saving M: again at the next GUI event */
 mov CM_C,a0
 mov cm_ram,a1
 mov CM_LEN,d1
 call ub_cpy,[],0
 mov CM_U,a0
 mov cm_ram,a1
 mov CM_LEN,d1
 call ub_cpy,[],0
 mov 1,d0
 movbu d0,(UB_DIRTY)              /* M changed: the camera saves it at the next return to shooting or power-off */
 clr d0
 movbu d0,(cm_pend)
 mov (cm_nw),d0
 inc d0
 mov d0,(cm_nw)
 mov d3,d0
 call UNLOCK,[d2],8
 bra 9f
8:
 mov 1,d0
 movbu d0,(cm_pend)
 mov d3,d0
 call UNLOCK,[d2],8
9:
 ret [d2,d3,a2,a3],20


 .balign 4
cm_na:
 .long 0
cm_sw:
 .long 0
cm_nw:
 .long 0
cm_ram:
 .space CM_LEN
cm_ok:
 .byte 0
cm_v0:
 .byte 0
cm_init:
 .byte 0
cm_pend:
 .byte 0
cm_code:
 .byte 0
cm_pm:
 .byte 0
cm_gpm:
 .byte 0
cm_grp:
 .byte 0
rc_busy:
 .byte 0
rc_ti:
 .byte 0
 .balign 4
cm_sw0:
 .long 0
rc_tr:                            /* k4: the last 8 cm_go runs {shutter events & 255, code, group | 0x80 first look,
                                   * films switched | 0x80 picture mode written} */
 .space 32
 .balign 4
cm_pms:
 .long 0

cm_hp:                            /* k4..k6: `call cm_hp,[d2,d3,a2,a3],24` from lg_pr (every shutter event with the
                                   * films in, HLS_EVENT task): the group now keeps its films and choice when it keeps its
                                   * changes (P / A / S / M / B; a custom mode set to Hold, k6), so they are right when
                                   * the camera next leaves it, also over a power-off. Not before the first look, not
                                   * while rc_go runs, only when the last look was this group. */
 movbu (cm_init),d0
 cmp 0,d0
 beq 9f
 call cm_gnow,[],0
 mov d0,d2
 movbu (cm_ram + CM_LAST),d1
 cmp d2,d1
 bne 9f
 PVAL 9f                          /* (d2 kept) */
 mov (LPTR,a2),d0
 cmp 0,d0
 beq 9f
 mov d2,d0
 call cm_hold,[d2,d3,a2,a3],20
 cmp 0,d0
 beq 9f
 clr d0                           /* rc_go's busy flag: not while it runs */
 call LOCK,[d2],8
 mov d0,d3
 movbu (rc_busy),d0
 cmp 0,d0
 beq 2f
 mov d3,d0
 call UNLOCK,[d2],8
 bra 9f
2:
 mov 1,d0
 movbu d0,(rc_busy)
 mov d3,d0
 call UNLOCK,[d2],8
 call cm_val,[d2,d3,a2,a3],20
 movbu d0,(cm_gpm)
 mov d2,d0
 call cm_save,[d2,d3,a2,a3],20
 cmp 0,d0
 beq 7f
 call cm_wr,[d2,d3,a2,a3],20
 mov (cm_nhp),d0
 inc d0
 mov d0,(cm_nhp)
7:
 call ss_hp,[d2,d3,a2,a3],20      /* p1: and its rows (d2 = the set) */
 clr d0
 movbu d0,(rc_busy)
9:
 ret [d2,d3,a2,a3],24

/* cm_rcl (k6): the facade's entry 18 + 2 = 20 (Recall; vtable word 0x60e574c4, stock 0x60b871f3, om-emu: the menu's
 * Recall > Yes calls it with d0 = the custom mode 0..4), entered by `calls`: the camera's own Recall first, then that
 * custom mode's films into the mode now (cm_force, rc_go), and once more at the next GUI event (rc_pend, compare only)
 * in case the camera applies its part later. */
cm_rcl:
 movm [d2,d3,a2,a3],(sp)
 add -16,sp                       /* (0) call slot, (4) d0, (8) the result */
 mov d0,(4,sp)
 call cm_rstock,[],0              /* d0, d1, a0 as entered */
 mov d0,(8,sp)
 mov (4,sp),d0
 call fnl_rc,[d2,d3,a2,a3],20     /* #144: the Fn lever's set of that custom mode, at the next look (fnlever.s) */
 mov (4,sp),d0
 cmp 5,d0
 bcc 1f
 call dm_ok,[],0                  /* films loaded? (d1; d0 kept) */
 cmp 0,d1
 beq 1f
 inc d0
 movbu d0,(cm_force)
 call rc_go,[d2,d3,a2,a3],24
 mov 1,d0
 movbu d0,(rc_pend)
1:
 mov (8,sp),d0
 add 16,sp
 movm (sp),[d2,d3,a2,a3]
 rets

 .balign 4
cm_nhp:
 .long 0
cm_first:
 .byte 0
cm_pmw:
 .byte 0
cm_lst:
 .byte 0
cm_force:
 .byte 0

/* cm_gnow (k5): `call cm_gnow,[],0` -> d0 = the group now: C1..C5 0..4, P / A / S / M / B 5. The mode's code (the
 * settings object's byte +24: 1..5 P A S M B, 53..56 C1..C4, 63 C5) when it is one of those; else the mode dial's position
 * (UI_IN's index at 0xa32d9d0c, om-emu E147: 0 S, 1 A, 2 P, 3..7 C5..C1, 8 B, 9 M), since on the camera the code
 * read 0 at the first look after a power-on (k4's CADLOG: "code 0", so P's films went onto a custom mode). Notes the
 * code in cm_code, or 0xc0 | the position when the position decided. Uses d0, d1, a0. */
 .set MC_B, 62                    /* #54: B's code in om-emu. On the camera B's code reads 0 (DS4 CADLOG, dial 8) */
 .set DIAL_B, 8
 .set MC_C5, 63                   /* #116: C5's code is 63, not 57 (om-emu runs the camera's own code: C1..C4 53..56,
                                   * C5 63, its screen showing C5). Read as no mode, a live turn to C5 waited for a
                                   * code that never came (#54's DS1), so C5 kept the films of the mode before it. */
cm_gnow:
 mov (rc_in),a0
 cmp 0,a0
 beq 2f
 movbu (24,a0),d0
 movbu d0,(cm_code)
 cmp MC_B,d0                      /* #54: B is a mode with no code of 1..5, so it counts as P / A / S / M / B */
 beq 4f
 cmp 0,d0
 bne 5f
 movbu (UI_DIAL),d1
 cmp DIAL_B,d1
 bne 5f
4:
 mov 5,d0
 ret [],0
5:
 cmp 53,d0
 bcs 1f
 cmp 58,d0
 bcs 6f
 cmp MC_C5,d0                     /* #116: C5 */
 bne 2f
 mov 57,d0
6:
 add -53,d0
 ret [],0
1:
 cmp 1,d0
 bcs 2f
 cmp 6,d0
 bcc 2f
 mov 5,d0
 ret [],0
2:
 movbu (UI_DIAL),d0
 mov d0,d1
 or 0xc0,d1
 movbu d1,(cm_code)
 cmp 3,d0
 bcs 3f
 cmp 8,d0
 bcc 3f
 mov 7,d1
 sub d0,d1
 mov d1,d0
 ret [],0
3:
 mov 5,d0
 ret [],0

/* ---- Per-mode settings, p1 (feature/per-mode-settings, owner 2026-11-14: "Every setting in each custom mode should be
 * independant of the other custom modes and the apsm modes"). The camera already keeps COLOR 1..4's 18 settings per
 * set (P / A / S / M / B one set, C1..C5 one each; om-emu, stock firmware) with its own Save Settings: Reset / Hold.
 * Our rows live in COLOR k's slot (P+32+64k), one copy only. p1 gives each set its own copy of the four slots (and the
 * looks they belong to), swapped in RAM at the dial change, and stops putting the films' shared records over the
 * camera's own values (rc_put) when the camera holds them for the set. Sets: 0..4 C1..C5, 5 P group. A set is
 * "trusted" (the camera's values belong to its films) for P and for a custom mode with films of its own (Assign);
 * a custom mode without (never assigned through us, or after Assign > Reset) is put back as before every time it is
 * entered (after Assign > Reset: the films as built, neutral rows). Video / S&Q (mode code 10): no film work (rc_go).
 * Record 'OM3S' in M's free tail at +0x3D000 (the films block is at +0x3A000, 'OM3C' at +0x3B000, other branches use
 * +0x3C000): +0 magic, +4 u16 1, +6 u16 len, +8 CRC-32 of 12.., +12 sets kept (bit n), +13 sets to build from the films
 * after Assign > Reset (bit n), +14 zero, +16 6 sets x 332 B {+0 looks[4] (#86: + 0x40 NF_MK when a new film set
 * changed that look's film since the set kept it, newfilms.s), +4 slots[256], +260 the camera's 18
 * settings x 4 when the set was made (Assign, or its first entry; only for the Reset check below), +332 the set's own
 * film changes (an EDITS image: every film's and COLOR k's own saved changes; owner 2026-11-15: Assign copies every
 * setting, and nothing done in another mode, edits or a film reset, changes a custom mode's copy)}. */
 .set SS_C, 0x6295d700            /* M image 0x62920700 + 0x3D000 */
 .set SS_U, 0xa295d700
 .set SS_MAGIC, 0x53334d4f        /* "OM3S" */
 .set SS_VER, 1
 .set SS_SZ, 332 + TW_LEN         /* + the set's own film changes (an EDITS image, 1648 B) */
 .set SS_LEN, 16 + 6 * SS_SZ      /* 11896: ends at M + 0x3FE78 */

/* rc_rec: `call rc_rec,[d2,d3,a2],20`, a2 = P, d2 = k, d3 = look 1..5 -> a3 = that film's record: its saved changes
 * when valid and made from this build of the film, else the film as built (as built always while rc_ab). rc_put's
 * own choice before p1. Uses d0, d1, a0, a1. Local (4) the saved record. */
rc_rec:
 mov d2,d0                        /* r = 5k + look - 1 */
 asl2 d0
 add d2,d0
 add d3,d0
 add -1,d0
 mov d0,d1
 asl 6,d1
 add 32,d1
 mov (LPTR,a2),a3
 add d1,a3                        /* the film as built */
 movbu (rc_ab),d1
 cmp 0,d1
 bne 8f
 mov (TORG,a2),a1
 add TWO,a1
 mov 1,d1
 asl d0,d1
 mov (12,a1),d3
 and d1,d3
 beq 8f                           /* no saved changes: as built */
 mov d0,d1                        /* the saved record: TWO + 16 + 68 r, its check at +64 */
 asl 6,d1
 asl2 d0
 add d0,d1
 add 16,d1
 add d1,a1
 mov a1,(4,sp)
 mov a3,a0                        /* only changes made from this build of the film (fl_sw's test) */
 mov -1,d0
 mov 64,d1
 call sd_crc,[d2,d3],12
 not d0
 mov (4,sp),a1
 mov (64,a1),d1
 cmp d0,d1
 bne 8f
 mov a1,a3
8:
 ret [d2,d3,a2],20

/* ss_slot: `call ss_slot,[d2,d3,a2,a3],20`, a2 = P, d2 = k, a3 = a record (0 = neutral): COLOR k's slot <- the record,
 * as pf_put1 fills it, without the camera's 18 settings (no settings-manager call). */
ss_slot:
 call cv_rec,[d2,d3,a2,a3],20     /* rgb-curves: the record's curves into COLOR k's */
 mov d2,d0
 asl 6,d0
 add 32,d0
 mov a2,a0
 add d0,a0                        /* slot entry */
 mov a3,a1
 mov 24,d1
2:
 clr d0
 cmp 0,a1
 beq 3f
 movbu (a1),d0
 inc a1
3:
 movbu d0,(a0)
 inc a0
 add -1,d1
 bne 2b
 mov pf_bt,a1
8:
 movbu (a1),d2
 movbu (1,a1),d3
 clr d0
 cmp 0,a3
 beq 7f
 movbu (d2,a3),d0
7:
 movbu d0,(d3,a0)
 add 2,a1
 cmp pf_bt+42,a1
 bne 8b
 movbu (7,a0),d0
 or 2,d0
 movbu d0,(7,a0)                  /* +31 flags: H/L on */
 ret [d2,d3,a2,a3],20

/* ss_lib: `call ss_lib,[d2,d3,a2,a3],20`, a2 = P, d2 = k, d3 = look 0..5: COLOR k's slot <- that film's record
 * (rc_rec), or neutral for look 0. No settings-manager call. */
ss_lib:
 mov 0,a3
 cmp 0,d3
 beq 1f
 call rc_rec,[d2,d3,a2],20
1:
 call ss_slot,[d2,d3,a2,a3],20
 ret [d2,d3,a2,a3],20

/* ss_ld: `call ss_ld,[d2,d3,a2,a3],20`: the record into ss_ram, once per power-on (none valid: all zero). */
ss_ld:
 movbu (ss_ok),d0
 cmp 0,d0
 bne 9f
 mov 1,d0
 movbu d0,(ss_ok)
 mov SS_C,a3
 mov (a3),d0
 cmp SS_MAGIC,d0
 bne 8f
 movhu (4,a3),d0
 cmp SS_VER,d0
 bne 8f
 movhu (6,a3),d0
 cmp SS_LEN,d0
 bne 8f
 mov -1,d0
 mov a3,a0
 add 12,a0
 mov SS_LEN - 12,d1
 call sd_crc,[d2,d3],12
 not d0
 mov (8,a3),d1
 cmp d1,d0
 bne 8f
 mov ss_ram,a0
 mov a3,a1
 mov SS_LEN,d1
 call ub_cpy,[],0
 mov 1,d0
 movbu d0,(ss_v0)
 bra 9f
8:
 mov ss_ram,a0
 mov SS_LEN,d1
 call ub_zero,[],0
9:
 ret [d2,d3,a2,a3],20

/* ss_wr: `call ss_wr,[d2,d3,a2,a3],20`: when ss_dirty, ss_ram -> M (both aliases), as cm_wr writes; held back while
 * the camera saves M (cm_pend: gx_map runs rc_go again, which ends with ss_wr). */
ss_wr:
 movbu (ss_dirty),d0
 cmp 0,d0
 beq 9f
 mov SS_MAGIC,d0
 mov d0,(ss_ram)
 mov SS_VER,d0
 movhu d0,(ss_ram + 4)
 mov SS_LEN,d0
 movhu d0,(ss_ram + 6)
 mov -1,d0
 mov ss_ram + 12,a0
 mov SS_LEN - 12,d1
 call sd_crc,[d2,d3],12
 not d0
 mov d0,(ss_ram + 8)
 mov (ub_gen),d0                  /* rgb-curves: the curves record (the sets' curves), with the block in M now */
 mov CV_STS,a0
 call cv_hdr,[d2,d3,a2,a3],20
 clr d0
 call LOCK,[d2],8
 mov d0,d3
 movbu (UB_BUSY),d0
 cmp 0,d0
 bne 8f
 mov SS_C,a0
 mov ss_ram,a1
 mov SS_LEN,d1
 call ub_cpy,[],0
 mov SS_U,a0
 mov ss_ram,a1
 mov SS_LEN,d1
 call ub_cpy,[],0
 mov CV_STS,a1                    /* rgb-curves 2b: only a copy with interrupts off */
 call cv_put,[d2],8
 mov 1,d0
 movbu d0,(UB_DIRTY)              /* M changed: the camera saves it at the next return to shooting or power-off */
 clr d0
 movbu d0,(ss_dirty)
 mov (ss_nw),d0
 inc d0
 mov d0,(ss_nw)
 mov d3,d0
 call UNLOCK,[d2],8
 bra 9f
8:
 mov 1,d0
 movbu d0,(cm_pend)
 mov d3,d0
 call UNLOCK,[d2],8
9:
 ret [d2,d3,a2,a3],20

/* ss_photo: `call ss_photo,[],0` -> d0 1 when the mode now is a photo mode: the mode's code 1..5 / 53..56 / 63, or, while
 * the code is still 0 after a power-on, the photo / movie / S&Q switch (UI_IN index 0xa32d9d0d, beside the mode
 * dial's 0xa32d9d0c: 2 photo, 1 movie, 0 S&Q; om-emu). Video / S&Q read 10. Notes ss_ph. Uses d0, d1, a0. */
ss_photo:
 mov (rc_in),a0
 cmp 0,a0
 beq 8f
 movbu (24,a0),d0
 movbu d0,(ss_ph)
 cmp 0,d0
 beq 3f
 cmp 6,d0
 bcs 1f
 cmp MC_B,d0                      /* #54: B */
 beq 1f
 cmp 53,d0
 bcs 8f
 cmp 58,d0
 bcs 1f
 cmp MC_C5,d0                     /* #116: C5 */
 bne 8f
1:
 mov 1,d0
 ret [],0
3:
 movbu (UI_PSW),d0
 mov d0,d1
 or 0xc0,d1
 movbu d1,(ss_ph)
 cmp 2,d0
 beq 1b
8:
 clr d0
 ret [],0

/* ss_trust: `call ss_trust,[],0`, d0 = a set -> d0 1 when the camera's values belong to its films: P group, or a
 * custom mode with films of its own (OM3C flag). Uses d0, d1. */
ss_trust:
 cmp 5,d0
 beq 1f
 bcc 8f
 mov 1,d1
 asl d0,d1
 movbu (cm_ram + CM_FL),d0
 and d1,d0
 beq 8f
1:
 mov 1,d0
 ret [],0
8:
 clr d0
 ret [],0

/* ss_base: `call ss_base,[],0`, d0 = a set -> a0 = its 332 bytes in ss_ram. Uses d0, d1, a0 (and MDR). */
ss_base:
 mov SS_SZ,d1
 mul d1,d0
 mov ss_ram + 16,a0
 add d0,a0
 ret [],0

/* ss_cc: `call ss_cc,[d2],8`: d1 bytes from a1 to a0, ss_chg = 1 when any differed. Uses d0, d1, a0, a1. */
ss_cc:
1:
 movbu (a1),d0
 movbu (a0),d2
 cmp d0,d2
 beq 2f
 movbu d0,(a0)
 mov 1,d2
 movbu d2,(ss_chg)
2:
 inc a0
 inc a1
 add -1,d1
 bne 1b
 ret [d2],8

/* ss_id: `call ss_id,[],0`, d2 = k, d3 = i 0..17 -> d0 = COLOR k's camera setting i (pf_ids). Uses d0, d1, a0. */
ss_id:
 mov pf_ids,a0
 mov d3,d0
 asl2 d0
 add d0,a0
 movbu (2,a0),d1
 mul d2,d1
 movhu (a0),d0
 add d1,d0
 ret [],0

/* ss_put: `call ss_put,[d2,d3,a2,a3],32`, a2 = P, d0 = a set, d1 = 1: also note the camera's 18 settings x 4 now.
 * The set <- P+LIDX and the four slots; kept bit set; ss_dirty when anything changed. Locals (4) set, (8) flag,
 * (12) its base. */
ss_put:
 mov d0,(4,sp)
 mov d1,(8,sp)
 call ss_ld,[d2,d3,a2,a3],20
 clr d0
 movbu d0,(ss_chg)
 mov (4,sp),d0
 call ss_base,[],0
 mov a0,(12,sp)
 mov a2,a1
 add LIDX,a1
 mov 4,d1
 call ss_cc,[d2],8
 mov (12,sp),a0
 add 4,a0
 mov a2,a1
 add 32,a1
 mov 256,d1
 call ss_cc,[d2],8
 mov (TORG,a2),a1                 /* the film changes in use (live EDITS image) */
 cmp 0,a1
 beq 4f
 add TWO,a1
 mov (12,sp),a0
 add 332,a0
 mov TW_LEN,d1
 call ss_cc,[d2],8
4:
 mov (4,sp),d0                    /* rgb-curves: the set's curves */
 call cv_sput,[d2,d3,a2,a3],20
 mov (8,sp),d0
 cmp 0,d0
 beq 5f
 clr d2
1:
 clr d3
2:
 call ss_id,[],0
 call sget,[],4                   /* d0 = the camera's value now (keeps d2, d3, a2, a3) */
 and 255,d0
 mov (12,sp),a0
 add 260,a0
 mov d2,d1
 asl 4,d1
 add d1,a0
 add d2,a0
 add d2,a0                        /* + 18 k */
 add d3,a0
 movbu (a0),d1
 cmp d0,d1
 beq 3f
 movbu d0,(a0)
 mov 1,d0
 movbu d0,(ss_chg)
3:
 inc d3
 cmp 18,d3
 bcs 2b
 inc d2
 cmp 4,d2
 bcs 1b
5:
 mov (4,sp),d0
 mov 1,d1
 asl d0,d1
 movbu (ss_ram + 12),d0
 mov d0,d2
 or d1,d0
 cmp d0,d2
 beq 6f
 movbu d0,(ss_ram + 12)
 mov 1,d0
 movbu d0,(ss_chg)
6:
 movbu (ss_chg),d0
 cmp 0,d0
 beq 7f
 movbu d0,(ss_dirty)
 mov (ss_np),d0
 inc d0
 mov d0,(ss_np)
7:
 ret [d2,d3,a2,a3],32

/* ss_get: `call ss_get,[d2,d3,a2,a3],24`, a2 = P, d0 = a set -> d1 1 when it is kept (else d0 = d1 = 0); then each
 * COLOR k whose look now (P+LIDX) is the set's gets the set's slot; d0 = those COLORs (bit k). Locals (4) set,
 * (8) its base. */
ss_get:
 mov d0,(4,sp)
 call ss_ld,[d2,d3,a2,a3],20
 mov (4,sp),d0
 mov 1,d1
 asl d0,d1
 movbu (ss_ram + 12),d0
 and d1,d0
 bne 1f
 clr d0
 clr d1
 ret [d2,d3,a2,a3],24
1:
 mov (4,sp),d0
 call ss_base,[],0
 mov a0,(8,sp)
 clr d2
 clr d3
2:
 mov (8,sp),a0
 movbu (d2,a0),d0
 mov a2,a1
 add d2,a1
 movbu (LIDX,a1),d1
 cmp d0,d1
 bne 3f
 mov d2,d0
 asl 6,d0
 mov (8,sp),a1
 add 4,a1
 add d0,a1
 mov a2,a0
 add 32,a0
 add d0,a0
 mov 64,d1
 call ub_cpy,[],0
 mov (4,sp),d0                    /* rgb-curves: and its curves */
 call cv_sget,[d2,d3,a2,a3],20
 mov 1,d0
 asl d2,d0
 or d0,d3
 mov (ss_ng),d0
 inc d0
 mov d0,(ss_ng)
3:
 inc d2
 cmp 4,d2
 bcs 2b
 mov d3,d0
 mov 1,d1
 ret [d2,d3,a2,a3],24

/* ss_chk: `call ss_chk,[d2,d3,a2,a3],36`, d0 = a custom mode on Reset, d1 = its COLORs put back: each of their 18
 * camera settings now against the values noted when the set was made; a difference counts in ss_nm, the last in
 * ss_ml (set << 24 | k << 16 | id). Diagnostic only (CADLOG). Locals (4) set, (8) COLORs, (12) base, (16) id. */
ss_chk:
 mov d0,(4,sp)
 mov d1,(8,sp)
 call ss_base,[],0
 mov a0,(12,sp)
 clr d2
1:
 mov (8,sp),d0
 mov 1,d1
 asl d2,d1
 and d1,d0
 beq 5f
 clr d3
2:
 call ss_id,[],0
 mov d0,(16,sp)
 call sget,[],4
 and 255,d0
 mov (12,sp),a0
 add 260,a0
 mov d2,d1
 asl 4,d1
 add d1,a0
 add d2,a0
 add d2,a0
 add d3,a0
 movbu (a0),d1
 cmp d0,d1
 beq 3f
 mov (ss_nm),d0
 inc d0
 mov d0,(ss_nm)
 mov (4,sp),d0
 asl 8,d0
 or d2,d0
 asl 16,d0
 mov (16,sp),d1
 or d1,d0
 mov d0,(ss_ml)
3:
 inc d3
 cmp 18,d3
 bcs 2b
5:
 inc d2
 cmp 4,d2
 bcs 1b
 ret [d2,d3,a2,a3],36

/* ss_pre: `call ss_pre,[d2,d3,a2,a3],24` from rc_go before cm_go, a2 = P: photo or not, Recall or not; the set the
 * slots belong to (ss_cur) is kept when leaving it, if the camera's values belong to it and it holds its changes
 * (P group always, a custom mode on Hold); ss_tm = the set entered is trusted (cm_load then switches films without the
 * camera's 18 settings). Photo only (rc_go). */
ss_pre:
 clr d0
 movbu d0,(ss_tm)
 movbu d0,(rc_ab)
 mov 0x0f,d0
 movbu d0,(ss_mask)
 mov 0xff,d0
 movbu d0,(ss_fn)
 call cm_ld,[d2,d3,a2,a3],20
 call ss_ld,[d2,d3,a2,a3],20
 movbu (cm_force),d1
 cmp 0,d1
 beq 2f
 add -1,d1                        /* a Recall of C(d1 + 1): its film changes now, as before, then its rows */
 movbu d1,(ss_fn)
 mov d1,d0
 call ss_ed,[d2,d3,a2,a3],20
 bra 9f
2:
 call cm_gnow,[],0
 mov d0,d2
 movbu (ss_cur),d3
 cmp 6,d3
 bcc 5f
 cmp d2,d3
 beq 5f
 mov d3,d0
 call ss_trust,[],0
 cmp 0,d0
 beq 5f
 mov d3,d0
 call cm_hold,[d2,d3,a2,a3],20
 cmp 0,d0
 beq 5f
 mov d3,d0                        /* leaving a set that holds: its slots and looks now (our slots are not swapped by */
 clr d1                           /* the camera, and cm_go has not switched the films yet) */
 call ss_put,[d2,d3,a2,a3],32
5:
 mov d2,d0
 call ss_trust,[],0
 movbu d0,(ss_tm)
 cmp 0,d0
 beq 9f
 cmp d2,d3
 beq 9f
 mov d2,d0                        /* entering another trusted set: its own film changes before cm_go switches films */
 call ss_ed,[d2,d3,a2,a3],20
9:
 ret [d2,d3,a2,a3],24

/* ss_post: `call ss_post,[d2,d3,a2,a3],24` from rc_go after cm_go, a2 = P: ss_mask = the COLORs rc_put still puts
 * back (0x0f = all, as before p1). Photo, a set change: trusted -> the set's slots where its looks are the films now
 * (first time for the set: the set made from what is shown now), nothing put back; a custom mode on Reset is checked
 * against its noted camera values (CADLOG). Untrusted custom mode: as before; after Assign > Reset its films as built
 * and neutral rows (rc_ab). The same set again (P <-> A, a GUI retry): nothing. Recall: as before, then the custom
 * mode's slots, kept when the mode now holds. Photo only (rc_go). */
ss_post:
 movbu (ss_fn),d0
 cmp 0xff,d0
 beq 3f
 call ss_get,[d2,d3,a2,a3],24
 movbu (cm_grp),d0
 mov d0,d2
 movbu d0,(ss_cur)
 call ss_trust,[],0
 cmp 0,d0
 beq 9f
 mov d2,d0
 call cm_hold,[d2,d3,a2,a3],20
 cmp 0,d0
 beq 9f
 mov d2,d0
 clr d1
 call ss_put,[d2,d3,a2,a3],32
 bra 9f
3:
 movbu (cm_grp),d0
 mov d0,d2
 movbu (ss_cur),d1
 cmp d1,d0
 bne 4f
 clr d0
 movbu d0,(ss_mask)
 bra 9f
4:
 movbu d2,(ss_cur)
 movbu (ss_tm),d0
 cmp 0,d0
 beq 6f
 clr d0
 movbu d0,(ss_mask)
 mov (ss_ntr),d0
 inc d0
 mov d0,(ss_ntr)
 mov d2,d0
 call ss_get,[d2,d3,a2,a3],24
 cmp 0,d1
 bne 5f
 mov d2,d0                        /* the set's first time: made from what it shows now */
 mov 1,d1
 call ss_put,[d2,d3,a2,a3],32
 mov (ss_nl),d0
 inc d0
 mov d0,(ss_nl)
 bra 9f
5:
 mov d0,d3
 cmp 5,d2
 bcc 9f
 mov d2,d0
 call cm_hold,[d2,d3,a2,a3],20
 cmp 0,d0
 bne 9f
 mov d2,d0
 mov d3,d1
 call ss_chk,[d2,d3,a2,a3],36
 bra 9f
6:
 movbu (ss_ram + 13),d0
 mov 1,d1
 asl d2,d1
 and d1,d0
 beq 9f
 mov 1,d0
 movbu d0,(rc_ab)
 mov (ss_nab),d0
 inc d0
 mov d0,(ss_nab)
 mov (TORG,a2),a0                 /* the films as built: no saved changes in use while in it */
 cmp 0,a0
 beq 70f
 add TWO,a0
 clr d0
 mov d0,(12,a0)
 mov 1,d0
 movbu d0,(TW_LEN,a0)
 movbu d0,(DIRTY,a2)
70:
 clr d2
7:
 mov a2,a0
 add d2,a0
 movbu (LIDX,a0),d3
 extb d3
 cmp 1,d3
 blt 71f
 cmp 5,d3
 ble 72f
71:
 clr d3
72:
 call ss_lib,[d2,d3,a2,a3],20
 inc d2
 cmp 4,d2
 bcs 7b
9:
 ret [d2,d3,a2,a3],24

/* ss_hp: `call ss_hp,[d2,d3,a2,a3],20` from cm_hp (a set that holds, its films just kept), d2 = the set, a2 = P:
 * photo, the slots belong to it and it is trusted -> its slots and looks kept (written when changed). */
ss_hp:
 call ss_photo,[],0
 cmp 0,d0
 beq 9f
 movbu (ss_cur),d0
 cmp d2,d0
 bne 9f
 mov d2,d0
 call ss_trust,[],0
 cmp 0,d0
 beq 9f
 mov d2,d0
 clr d1
 call ss_put,[d2,d3,a2,a3],32
 call ss_wr,[d2,d3,a2,a3],20
9:
 ret [d2,d3,a2,a3],20

/* ss_ed: `call ss_ed,[d2,d3,a2,a3],20`, a2 = P, d0 = a set: when it is kept, its film changes become the ones in use
 * (live EDITS image <- the set's; to be saved with the films block). */
ss_ed:
 mov d0,d2
 call ss_ld,[d2,d3,a2,a3],20
 mov 1,d1
 asl d2,d1
 movbu (ss_ram + 12),d0
 and d1,d0
 beq 9f
 mov (TORG,a2),a3
 cmp 0,a3
 beq 9f
 mov d2,d0
 call ss_base,[],0
 mov a0,a1
 add 332,a1
 mov a3,a0
 add TWO,a0
 mov TW_LEN,d1
 call ub_cpy,[],0
 mov d2,d0                        /* rgb-curves: and their curves */
 call cv_sed,[d2,d3,a2,a3],20
 mov a3,a0
 add TWO,a0
 mov 1,d0
 movbu d0,(TW_LEN,a0)             /* EDITS image to save */
 movbu d0,(DIRTY,a2)
 mov (ss_ne),d0
 inc d0
 mov d0,(ss_ne)
9:
 ret [d2,d3,a2,a3],20

/* ss_pm: `call ss_pm,[d2,d3,a2,a3],20` from pm_save after the films block was written (leaving Picture Mode, GUI
 * task), a2 = P: the set now keeps its slots and film changes when it holds (as at a half-press), so a power-off
 * without a half-press finds them at the next start. Not before the first look, not while rc_go runs. */
ss_pm:
 movbu (cm_init),d0
 cmp 0,d0
 beq 9f
 call cm_gnow,[],0
 mov d0,d2
 movbu (ss_cur),d1
 cmp d2,d1
 bne 9f
 mov d2,d0
 call cm_hold,[d2,d3,a2,a3],20
 cmp 0,d0
 beq 9f
 clr d0
 call LOCK,[d2],8
 mov d0,d3
 movbu (rc_busy),d0
 cmp 0,d0
 beq 2f
 mov d3,d0
 call UNLOCK,[d2],8
 bra 9f
2:
 mov 1,d0
 movbu d0,(rc_busy)
 mov d3,d0
 call UNLOCK,[d2],8
 call ss_hp,[d2,d3,a2,a3],20
 clr d0
 movbu d0,(rc_busy)
9:
 ret [d2,d3,a2,a3],20

/* ss_asg / ss_rst: `call ss_asg,[d2,d3,a2,a3],20` (Assign > Set of C(d0 + 1), a2 = P): the set <- the mode now, its
 * camera values noted, built-from-films bit cleared. `call ss_rst,[d2,d3,a2,a3],20` (Assign > Reset): not kept, built
 * from the films at its next entry. */
ss_asg:
 mov d0,d2
 mov 1,d1
 call ss_put,[d2,d3,a2,a3],32
 mov 1,d1
 asl d2,d1
 not d1
 movbu (ss_ram + 13),d0
 and d1,d0
 movbu d0,(ss_ram + 13)
 mov 1,d0
 movbu d0,(ss_dirty)
 ret [d2,d3,a2,a3],20

ss_rst:
 mov d0,d2
 call ss_ld,[d2,d3,a2,a3],20
 mov 1,d1
 asl d2,d1
 mov d1,d3
 not d3
 movbu (ss_ram + 12),d0
 and d3,d0
 movbu d0,(ss_ram + 12)
 movbu (ss_ram + 13),d0
 or d1,d0
 movbu d0,(ss_ram + 13)
 mov 1,d0
 movbu d0,(ss_dirty)
 ret [d2,d3,a2,a3],20


 .balign 4
ss_ram:
 .space SS_LEN
ss_ntr:
 .long 0
ss_nl:
 .long 0
ss_ng:
 .long 0
ss_np:
 .long 0
ss_nw:
 .long 0
ss_nab:
 .long 0
ss_nm:
 .long 0
ss_ne:
 .long 0
ss_ml:
 .long 0
ss_ok:
 .byte 0
ss_v0:
 .byte 0
ss_cur:
 .byte 0xff
ss_dirty:
 .byte 0
ss_chg:
 .byte 0
ss_tm:
 .byte 0
ss_mask:
 .byte 0x0f
ss_ph:
 .byte 0
ss_fn:
 .byte 0xff
rc_ab:
 .byte 0
 .balign 2
