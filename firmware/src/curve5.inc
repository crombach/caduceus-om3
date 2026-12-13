/* ------------------------------------------------------------------ five-point curve (owner, 2026-11-22: "brings the
 * black/white grid into the shadow curves as a 1st and 5th point"; mock-up variant A, "pairs with INFO")
 * On a film (COLOR 1-4) the Highlight & Shadow row's INFO steps Sh / Hi -> Mid -> Blk / Wht -> Sh / Hi.
 * menu-order (2026-12-12): Blk / Wht -> the RGB page, Red -> Green -> Blue (b5_pg 1, cv_on 1) -> Sh / Hi: the Tone Curve. The Blk / Wht
 * page is the camera's H&S page in a mode of ours, as the RGB and Mix pages (rgbcurves.inc), cv_on = 3:
 *   Sh (the left header slot, event 0x9032) = the film's Blacks (P slot +47), Hi (the right one, 0x9031) = its Whites
 *   (+48), -7..+7; Mid = CV_MIDV, hidden. The header labels read "Blk" / "Wht" (cv_ic), the guide "Sh/Hi [INFO]".
 *   The picture (cv_draw's curve code on a made-up record, b5_dr): one white curve through five points, Blacks, Sh,
 *   Mid, Hi, Whites at 0 / 25 / 50 / 75 / 100 %, the two ends drawn big.
 * b5_pg (0 / 1 / 3) is the page while the row stays open: cv_hs (the row's update case) copies it to cv_on; another row
 * (cv_pu) or any GUI state change (cv_gx) clears it. On the camera's Mid page b5_mid makes the guide read
 * "B/W [INFO]". The Blacks / Whites grid row is out of the list (pm_list); the H&S row's '*' counts them (b5_star).
 * Camera settings: none written here (the film's two slot bytes, saved as every edit: P+DIRTY). */
.section .ext15,"ax"
 .set HS_SELH, 128                /* the H&S panel's value selectors (om-emu, 2026-11-22: 15 entries each, the entry */
 .set HS_SELS, 132                /* 7 - value): Hi, Sh (Mid's is at 136); a dial moves the entry, whose value it writes */
 .macro B5P miss, r=d1            /* a0 = P when valid (as PVAL, with \r / a0) */
 movhu (STATE),\r
 add -1,\r
 cmp HMAX,\r
 bcc \miss
 btst 3,\r
 bne \miss
 mov \r,a0
 add POOL,a0
 mov (a0),\r
 cmp MAGIC,\r
 bne \miss
 .endm

/* b5_hs <- cv_hs (the column's update case for the H&S row; d0 free): cv_on = the row's page (0 the camera's, 3 ours) */
b5_hs:
 movbu (b5_pg),d0
 mov d0,(cv_on)
 mov (cv_gen),d0                  /* test 5: on every page (the curve picture is ours on all three) */
 inc d0
 mov d0,(cv_gen)
 mov 1,d0                         /* test 3: on the row (b5_lk lays the header out), and the film with its Sh / */
 movbu d0,(b5_row)                /* Mid / Hi for the header's greyed values */
 call b5_rd,[d2,d3,a2,a3],36
 jmp HS_CASE

/* b5_rd (`call b5_rd,[d2,d3,a2,a3],36`; keeps d1, a0, a1, mdr; d0 free): b5_fk = the film k (-1: not a film) and,
 * on a film, its Sh / Mid / Hi in b5_sh / b5_md / b5_hi (the camera's own settings, read as b5_ev0 does) */
b5_rd:
 mov d1,(4,sp)
 mov a0,(8,sp)
 mov a1,(12,sp)
 mov mdr,d1
 mov d1,(16,sp)
 mov 111,d0
 call sget,[],4
 call fl_k,[],0
 mov d0,(b5_fk)
 cmp 0,d0
 blt 9f
 mov d0,d3
 add d0,d0
 add d0,d3                        /* 3k */
 mov d3,d0
 add 976,d0
 call sget,[],4
 movbu d0,(b5_hi)
 mov d3,d0
 add 977,d0
 call sget,[],4
 movbu d0,(b5_md)
 mov d3,d0
 add 978,d0
 call sget,[],4
 movbu d0,(b5_sh)
9:
 mov (16,sp),d1
 mov d1,mdr
 mov (4,sp),d1
 mov (8,sp),a0
 mov (12,sp),a1
 ret [d2,d3,a2,a3],36

/* ---- test 3 (owner, 2026-11-22: "I want it to look like" the first mock-up): five values in the header's one line,
 * Blk  Sh  Mid  Hi  Wht, the page's own white under their dial symbols, the others grey.
 * The header is 12 picture objects of the H&S page's container (object 47, class HD_VT; om-emu): a dial symbol, a
 * name, a sign and a digit for each of the camera's three slots, ids 971..982, their pointers at (HD_KIDS, container),
 * each with its place x / y at +8 / +10 and its box w / h at +12 / +14 (a draw uses them as they are then: om-emu,
 * moved by hand). b5_lk moves them into five 80 px slots (x 494..893) for the page that is on, and back for
 * everything else that uses the header (the camera's own picture modes, the RGB and Mix pages):
 *   layout 1, Sh / Hi:   the left slot's four -> slot 1, the right's -> slot 3; the middle's name / sign / digit
 *                        objects, widened to 80 px, show "Blk v", "Mid v", "Wht v" (b5_cmp) in slots 0 / 2 / 4
 *   layout 2, Mid:       the middle's four stay; the left name / digit and the right name / digit objects show
 *                        "Blk v" / "Sh v" and "Hi v" / "Wht v" in slots 0 / 1 / 3 / 4, the two signs nothing
 *   layout 3, Blk / Wht: the left four -> slot 0, the right four -> slot 4, the middle three show Sh / Mid / Hi
 * The camera greys the objects of the slots its look is not on, ours with them (om-emu).
 * When: every picture object's draw looks its picture up (cv_ic, the return HS_HDRAW) with the object at (16,sp) of
 * the draw's frame. The left column's objects are drawn first in a pass (their container, class LC_VT, is two
 * steps before the header's in the containers' chain at +36), so the header is in place before its own objects are
 * drawn; a header object's own lookup does the same as a fallback. Nothing is searched: each step is a pointer the
 * camera's own objects hold, checked by class and id; a miss leaves the header as it is. */
 .set OB_VT, 0x6135993c           /* a picture object's class (its first word) */
 .set HD_VT, 0x61466f24           /* the H&S page's container (object 47) */
 .set LC_VT, 0x61456090           /* the left column's container (object 237) */
 .set HD_KIDS, 796                /* the container's object pointers, 971.. first */
 .set HD_ID0, 971
b5_lk:
 clr d1
 mov d1,(b5_nx)
 movhu (b5_row),d1                /* b5_row, b5_cur: off the row with the header as stock, nothing to do */
 cmp 0,d1
 bne 1f
 jmp cv_ic_hd
1:
 movm [d2,d3,a2,a3],(sp)
 add -16,sp
 mov d0,(4,sp)
 mov a0,(8,sp)
 mov a1,(12,sp)
 mov (48,sp),a2                   /* the object being drawn */
 mov (a2),d1
 cmp OB_VT,d1
 bne 8f
 mov (20,a2),a3                   /* its container */
 cmp 0,a3
 beq 8f
 mov (a3),d1
 cmp HD_VT,d1
 beq 2f
 cmp LC_VT,d1
 bne 8f
 mov (36,a3),a3
 cmp 0,a3
 beq 8f
 mov (36,a3),a3
 cmp 0,a3
 beq 8f
 mov (a3),d1
 cmp HD_VT,d1
 bne 8f
2:                                /* a3 = the header's container. d2 = the layout wanted */
 clr d2
 movbu (b5_row),d1
 cmp 0,d1
 beq 3f
 mov (cv_on),d1
 cmp 3,d1
 bne 21f
 mov 3,d2
 bra 3f
21:
 cmp 0,d1
 bne 3f
 mov (b5_fk),d1
 cmp 0,d1
 blt 3f
 mov 1,d2
 mov (HD_KIDS + 16,a3),a1         /* the middle's dial symbol shown = the camera's Mid look */
 cmp 0,a1
 beq 3f
 movbu (16,a1),d1
 btst 1,d1
 beq 3f
 mov 2,d2
3:
 mov d2,d0                        /* a0 = the layout's 12 (x, w) */
 asl2 d0
 mov d0,d1
 add d0,d0
 add d1,d0
 asl2 d0
 mov b5_lt,a0
 add d0,a0
 mov (HD_KIDS + 4,a3),a1          /* in place already? (the left name's x differs in all four) */
 cmp 0,a1
 beq 8f
 movhu (8,a1),d0
 movhu (4,a0),d1
 cmp d0,d1
 beq 5f
 clr d3
4:
 mov d3,d0
 asl2 d0
 mov a3,a1
 add d0,a1
 mov (HD_KIDS,a1),a1
 cmp 0,a1
 beq 41f
 mov (a1),d1
 cmp OB_VT,d1
 bne 41f
 movhu (6,a1),d1
 add -HD_ID0,d1
 cmp d3,d1
 bne 41f
 movhu (a0),d1
 movhu d1,(8,a1)
 movhu (2,a0),d1
 movhu d1,(12,a1)
41:
 add 4,a0
 inc d3
 cmp 12,d3
 bne 4b
5:
 movbu d2,(b5_cur)
 movbu (b5_row),d1                /* the Mid page's guide ("B/W [INFO]", b5_mid) goes by the look that is drawn: the */
 cmp 0,d1                         /* panel keeps its look while another row is open (om-emu) */
 beq 51f
 clr d1
 cmp 2,d2
 bne 50f
 inc d1
50:
 movbu d1,(b5_mid)
51:
 cmp 0,d2                         /* the picture of a header object on our layouts */
 beq 8f
 mov (20,a2),d1
 mov a3,d0
 cmp d0,d1
 bne 8f
 movhu (6,a2),d1
 add -HD_ID0,d1
 cmp 12,d1
 bcc 8f
 mov d2,d0
 add -1,d0
 asl2 d0
 mov d0,d3
 add d0,d0
 add d3,d0                        /* 12 (layout - 1) */
 add d1,d0
 mov b5_rp,a0
 add d0,a0
 movbu (a0),d0
 cmp 0,d0
 beq 8f
 cmp 1,d0
 bne 6f
 mov cv_ent + 4 * (CVI_N + 1),a0  /* nothing (a clear 14 x 30) */
 bra 7f
6:
 add -2,d0                        /* a greyed value: its name 0..4 (Blk, Sh, Mid, Hi, Wht) and its number */
 mov d0,d3
 clr d1
 cmp 0,d0
 beq 61f
 cmp 4,d0
 beq 62f
 mov b5_sh - 1,a0
 add d0,a0
 movbu (a0),d1
 bra 64f
61:
 mov 79,d2
 bra 63f
62:
 mov 80,d2
63:
 B5P 65f
 mov (b5_fk),d1
 asl2 d1
 asl2 d1
 asl2 d1
 add d2,d1
 add d1,a0
 movbu (a0),d1
 bra 64f
65:
 clr d1
64:
 extb d1
 add 7,d1
 cmp 15,d1
 bcs 66f
 mov 7,d1
66:
 mov d3,d0                        /* b5_cmp[15 n + v + 7] */
 asl2 d0
 asl2 d0
 sub d3,d0
 add d1,d0
 asl2 d0
 mov b5_cmp,a0
 add d0,a0
7:
 mov a0,(b5_nx)                   /* the draw's second lookup (HS_DRAW2) gets the same */
 mov (4,sp),d0
 mov (12,sp),a1
 add 16,sp
 movm (sp),[d2,d3,a2,a3]
 retf [],0
8:
 mov (4,sp),d0
 mov (8,sp),a0
 mov (12,sp),a1
 add 16,sp
 movm (sp),[d2,d3,a2,a3]
 jmp cv_ic_hd

 .balign 4
b5_nx:                            /* the picture slot b5_lk chose, for the draw's second lookup */
 .long 0
b5_row:                           /* 1 while the H&S row is the open one */
 .byte 0
b5_cur:                           /* the layout the header's objects were last put in (0 stock) */
 .byte 0
 .balign 4
b5_lt:                            /* x, w of 971..982 (dial, name, sign, digit of the left, middle, right slot) */
 .short 578, 36, 544, 38, 582, 13, 595, 16,  701, 36, 655, 50, 705, 13, 718, 16,  811, 36, 777, 38, 815, 13, 828, 16
 .short 614, 36, 580, 38, 618, 13, 631, 16,  701, 36, 494, 80, 654, 80, 814, 80,  774, 36, 740, 38, 778, 13, 791, 16
 .short 578, 36, 494, 80, 582, 13, 574, 80,  701, 36, 655, 50, 705, 13, 718, 16,  811, 36, 734, 80, 815, 13, 814, 80
 .short 532, 36, 496, 40, 536, 13, 549, 16,  701, 36, 574, 80, 654, 80, 734, 80,  860, 36, 814, 50, 864, 13, 877, 16
b5_rp:                            /* layouts 1..3, the 12 objects: 0 the camera's picture, 1 nothing, 2 + name */
 .byte 0, 0, 0, 0,  0, 2, 4, 6,  0, 0, 0, 0
 .byte 0, 2, 1, 3,  0, 0, 0, 0,  0, 5, 1, 6
 .byte 0, 0, 0, 0,  0, 3, 4, 5,  0, 0, 0, 0
 .balign 4

/* cv_pu <- .hook_pu (the screen update's end, (4,sp) -> the current item): the RGB / Mix rows keep cv_on, the H&S row
 * has its page's, any other row -> off; off the H&S row the Blk / Wht page ends. Then pu_hook. Uses d0, a0. */
cv_pu:
 mov (4,sp),a0
 movhu (a0),d0
 cmp 5398,d0
 beq 2f
 mov d0,a0
 clr d0
 movbu d0,(b5_pg)
 movbu d0,(b5_mid)
 movbu d0,(b5_row)
 mov a0,d0
 cmp RG_IT,d0
 beq 1f
 cmp MX_IT,d0
 beq 1f
 mov 0,a0
 mov a0,(cv_on)
 bra 1f
2:
 movbu (b5_pg),d0
 mov d0,(cv_on)
1:
 jmp pu_hook

/* cv_gx <- .hook_gx (d0 = the next GUI state; a0, a1, d1 free): any state change -> off; then gx_map */
cv_gx:
 mov d0,d1
 exthu d1
 cmp 0,d1
 beq 1f
 mov 0,a1
 mov a1,(cv_on)
 clr d1
 movbu d1,(b5_pg)
 movbu d1,(b5_mid)
 movbu d1,(b5_row)
1:
 jmp gx_map

/* cv_inf <- .hook_inf (0x611c29c2 in the column's row event function, d2 = the current item): INFO goes to the row's
 * panel for 5397 / 5398 (stock) and RG_IT / MX_IT (their panel kept in its outer look, mix test 6).
 * 5398 on a film (b5_fk, from b5_ev0 at this INFO): the panel's selector entry (0 outer = Sh / Hi, 1 middle = Mid)
 * and b5_pg give the step: Sh / Hi -> Mid as stock (b5_mid: its guide is ours); Mid -> Blk / Wht (the panel goes to
 * its outer look by itself; its 2191 write is refused by cv_sv); Blk / Wht -> RGB Red; Red -> Green -> Blue (cv_c); Blue -> Sh / Hi (the selector put on entry 1
 * first, so INFO's "up" lands on the outer look). Uses d0, a0. */
cv_inf:
 exthu d2
 cmp 5397,d2
 beq 1f
 cmp ST_IT,d2                     /* the Split toning row: as the wheel's (splitrow.s) */
 beq 1f
 cmp 5398,d2
 beq 5f
 cmp RG_IT,d2
 beq 2f
 cmp MX_IT,d2
 beq 2f
 jmp INF_NO
2:
 mov (8,sp),a0
 mov (4,a0),a0
 cmp 0,a0
 beq 1f
 mov (HS_PSEL,a0),a0
 cmp 0,a0
 beq 1f
 movhu (SEL_N,a0),d0
 cmp 2,d0
 bne 1f
 mov 1,d0
 movhu d0,(SEL_I,a0)
1:
 jmp INF_GO
5:
 mov (8,sp),a0
 mov (4,a0),a0
 cmp 0,a0
 beq 1b
 mov (HS_PSEL,a0),a0
 cmp 0,a0
 beq 1b
 movhu (SEL_N,a0),d0
 cmp 2,d0
 bne 1b
 movbu (b5_pg),d0
 cmp 0,d0
 beq 6f
 cmp 3,d0
 beq 76f
 movbu (cv_c),d0                  /* menu-order: RGB, Red -> Green -> Blue, then Sh / Hi */
 cmp 2,d0
 bcs 77f
 clr d0                           /* Blue (before it Blk / Wht) -> Sh / Hi */
 movbu d0,(b5_pg)
 mov d0,(cv_on)
 mov 1,d0
 movhu d0,(SEL_I,a0)
 movbu (b5_sh),d0                 /* the value selectors back on the film's Sh / Hi (they followed the dials) */
 extb d0
 not d0
 add 8,d0
 movbu d0,(b5_t)
 movbu (b5_hi),d0
 extb d0
 not d0
 add 8,d0
 movbu d0,(b5_t + 1)
 jmp b5_sel
76:
 mov 1,d0                         /* menu-order: Blk / Wht -> RGB, Red (the panel stays in its outer look) */
 movbu d0,(b5_pg)
 mov d0,(cv_on)
 clr d0
 movbu d0,(cv_c)
 bra 78f
77:
 inc d0
 movbu d0,(cv_c)
78:
 mov 1,d0
 movhu d0,(SEL_I,a0)
 mov (cv_gen),d0
 inc d0
 mov d0,(cv_gen)
 jmp INF_GO
6:
 mov (b5_fk),d0                   /* not a film: stock */
 cmp 0,d0
 blt 1b
 movhu (SEL_I,a0),d0
 cmp 0,d0
 bne 7f
 mov 1,d0                         /* Sh / Hi -> Mid */
 movbu d0,(b5_mid)
 bra 1b
7:
 clr d0                           /* Mid -> Blk / Wht */
 movbu d0,(b5_mid)
 mov 3,d0
 movbu d0,(b5_pg)
 mov d0,(cv_on)
 mov (b5_fk),d0
 mov d0,(cv_k)
 mov (cv_gen),d0
 inc d0
 mov d0,(cv_gen)
 mov 7,d0                         /* the value selectors on Blacks / Whites (7 - value; 0 without the table) */
 movbu d0,(b5_t)
 movbu d0,(b5_t + 1)
 B5P b5_sel, d0
 mov (b5_fk),d0
 asl 6,d0
 add d0,a0
 movbu (79,a0),d0
 extb d0
 cmp -7,d0
 blt 71f
 cmp 7,d0
 bgt 71f
 not d0
 add 8,d0
 movbu d0,(b5_t)
71:
 movbu (80,a0),d0
 extb d0
 cmp -7,d0
 blt b5_sel
 cmp 7,d0
 bgt b5_sel
 not d0
 add 8,d0
 movbu d0,(b5_t + 1)
b5_sel:                           /* the panel's Sh selector on entry b5_t, its Hi selector on b5_t + 1; INFO goes on */
 mov (8,sp),a0
 mov (4,a0),a0
 mov (HS_SELS,a0),a0
 cmp 0,a0
 beq 73f
 movhu (SEL_N,a0),d0
 cmp 15,d0
 bne 73f
 movbu (b5_t),d0
 cmp 15,d0
 bcc 73f
 movhu d0,(SEL_I,a0)
73:
 mov (8,sp),a0
 mov (4,a0),a0
 mov (HS_SELH,a0),a0
 cmp 0,a0
 beq 74f
 movhu (SEL_N,a0),d0
 cmp 15,d0
 bne 74f
 movbu (b5_t + 1),d0
 cmp 15,d0
 bcc 74f
 movhu d0,(SEL_I,a0)
74:
 jmp INF_GO

/* b5_ev0 (jumped to from cv_ev with no page of ours on, its frame; d0 = the event): at INFO, is the picture mode a
 * film (b5_fk = k, else -1), and its Sh / Mid / Hi for the Blk / Wht page's picture (they can't change while it shows:
 * cv_sv refuses their writes). Then the event goes on (cv_ev90). */
b5_ev0:
 cmp 0x9014,d0
 bne 9f
 mov 111,d0
 call sget,[],4
 call fl_k,[],0
 mov d0,(b5_fk)
 cmp 0,d0
 blt 9f
 mov d0,d3
 add d0,d0
 add d0,d3                        /* 3k */
 mov d3,d0
 add 976,d0
 call sget,[],4
 movbu d0,(b5_hi)
 mov d3,d0
 add 977,d0
 call sget,[],4
 movbu d0,(b5_md)
 mov d3,d0
 add 978,d0
 call sget,[],4
 movbu d0,(b5_sh)
9:
 jmp cv_ev90

/* b5_ev (jumped to from cv_ev on the Mix or the Blk / Wht page, its frame; d0 the event, d2 = cv_on, d3 the dials'
 * clicks): Mix -> mx_ev. Blk / Wht: 0x9031 Whites (+ clicks), 0x9032 Blacks (- clicks), as the camera's own page
 * pairs Hi / Sh; -7..+7; then cv_dty -> cv_ev80. INFO goes on as it came (cv_inf steps the page); else cv_ev5. */
b5_ev:
 cmp 2,d2
 bne 1f
 jmp mx_ev
1:
 cmp 0x9031,d0
 beq 2f
 cmp 0x9032,d0
 beq 3f
 cmp 0x9014,d0
 bne 11f
 jmp cv_ev90
11:
 jmp cv_ev5
2:
 mov 80,d2
 bra 4f
3:
 mov 79,d2
 not d3
 inc d3
4:
 B5P 9f
 mov (cv_k),d1
 and 3,d1
 asl 6,d1
 add d1,a0
 add d2,a0
 movbu (a0),d2
 extb d2
 cmp -7,d2                        /* a value out of range counts as 0 (as tone reads it) */
 blt 41f
 cmp 7,d2
 ble 42f
41:
 clr d2
42:
 add d3,d2
 cmp -7,d2
 bge 5f
 mov -7,d2
5:
 cmp 7,d2
 ble 6f
 mov 7,d2
6:
 movbu d2,(a0)
 call cv_dty,[d2,d3,a2,a3],20
 jmp cv_ev80
9:
 jmp cv_ev90

/* b5_val (jumped to from cv_val, its frame `ret [d2,d3],12`): d0 = cv_on, d1 = the slot (0 Hi, 1 Mid, 2 Sh), d2 = k.
 * Mix -> mx_val. Blk / Wht: Hi = Whites, Sh = Blacks, Mid = CV_MIDV. */
b5_val:
 cmp 2,d0
 bne 1f
 jmp mx_val
1:
 cmp 1,d1
 bne 2f
 mov CV_MIDV,d0
 ret [d2,d3],12
2:
 mov d1,d3
 clr d0
 B5P 9f
 and 3,d2
 asl 6,d2
 add d2,a0
 movbu (79,a0),d0
 cmp 0,d3
 bne 3f
 movbu (80,a0),d0
3:
 extb d0
 cmp -7,d0
 blt 8f
 cmp 7,d0
 ble 9f
8:
 clr d0
9:
 ret [d2,d3],12

/* ---- test 7 (owner, 2026-11-22: "reset should go back to the film's values"): on a film, the row's held-OK reset
 * and its "Reset [OK Hold]" guide are against the film as built, not 0.
 * The camera's own two pages (om-emu, c6): the reset reads GetDefault for Hi, Sh, Mid (return HS_RSD) and writes each
 * back, on either page; the guide shows when a value differs from the page's GetDefault read (HS_DHI / HS_DSH /
 * HS_DMD). b5_df gives those four callers the film's value (record +46 / +44 / +45) while the COLOR holds a film
 * that is there; everyone else, and a COLOR without a film, the stock default as before.
 * The Blk / Wht page: b5_zk writes the film's Blacks / Whites (record +39 / +40; 0 without a film), b5_chg (the
 * guide) asks fl_isdef as the '*' does. */
 .set HS_RSD, 0x611b88b6          /* the held-OK reset's GetDefault read (om-emu) */

/* b5_chg: `call b5_chg,[d2,d3,a2],20` (cv_dflt: the Blk / Wht page's Reset guide) -> d0 1 when COLOR cv_k's Blacks or
 * Whites differ from the film's (no film: from 0), else 0. Uses d0, d1, a0. */
.section .ext13,"ax"
b5_chg:
 mov a1,(4,sp)                    /* cv_dflt's out pointer (fl_isdef uses a1) */
 mov (cv_k),d0
 and 3,d0
 add BWB,d0
 call fl_isdef,[d2,d3,a2],24
 xor 1,d0
 mov (4,sp),a1
 ret [d2,d3,a2],20

/* b5_frec: `call b5_frec,[d2,d3,a2],16`, d0 = k -> a0 = the record of the film COLOR k holds (LOOKS.BIN copy), 0 when
 * it holds none or the film is not there. Uses d0, d1, a1. */
b5_frec:
 mov d0,d2
 PVAL 9f
 call fl_film,[],0
 cmp 0,d0
 blt 9f
 mov d0,d3
 mov (LPTR,a2),a0
 call fl_has,[],0
 cmp 0,d0
 beq 9f
 mov (LPTR,a2),a0
 asl 6,d3
 add d3,a0
 add 32,a0
 ret [d2,d3,a2],16
9:
 mov 0,a0
 ret [d2,d3,a2],16

/* b5_zk (jumped to from cv_zx on the Blk / Wht page, its frame `ret [d2],8`; d0 = k): Blacks and Whites to the
 * film's as built, 0 without a film */
b5_zk:
 mov d0,d2
 call b5_frec,[d2,d3,a2],16
 mov a0,a1
 B5P 9f
 and 3,d2
 asl 6,d2
 add d2,a0
 clr d0
 clr d1
 cmp 0,a1
 beq 1f
 movbu (39,a1),d0
 movbu (40,a1),d1
1:
 movbu d0,(79,a0)
 movbu d1,(80,a0)
9:
 ret [d2],8

/* b5_df <- cv_dflt's way out to ed_default (the facade GetDefault, CALLS: d0 id, a0 facade, a1 out, MDR return; all
 * kept for ed_default): on the camera's own pages (cv_on 0), COLOR k's Hi / Mid / Sh (976 + 3k ..) for the reset and
 * the page's guide -> the film's value, `rets` as cv_dflt. Frame: (0) call slot, (4) id, (8) a0, (12) a1; a3 MDR. */
b5_df:
 cmp 0,a1
 beq 9f
 mov (cv_on),d1
 cmp 0,d1
 bne 9f
 mov d0,d1
 exthu d1
 add -976,d1
 cmp 12,d1
 bcc 9f
 mov mdr,d1
 cmp HS_RSD,d1
 beq 1f
 cmp HS_DSH,d1
 beq 1f
 cmp HS_DHI,d1
 beq 1f
 cmp HS_DMD,d1
 bne 9f
1:
 movm [d2,d3,a2,a3],(sp)
 add -16,sp
 mov d1,a3
 mov d0,(4,sp)
 mov a0,(8,sp)
 mov a1,(12,sp)
 exthu d0
 add -976,d0
 clr d2                           /* k */
2:
 cmp 3,d0
 bcs 3f
 add -3,d0
 inc d2
 bra 2b
3:
 mov 46,d3                        /* record +46 Hi, +45 Mid, +44 Sh */
 sub d0,d3
 mov d2,d0
 call b5_frec,[d2,d3,a2],16
 cmp 0,a0
 beq 8f
 movbu (d3,a0),d0
 extb d0
 mov (12,sp),a1
 mov d0,(a1)
 mov a3,d0
 mov d0,mdr
 add 16,sp
 movm (sp),[d2,d3,a2,a3]
 clr d0
 rets
8:
 mov a3,d0
 mov d0,mdr
 mov (4,sp),d0
 mov (8,sp),a0
 mov (12,sp),a1
 add 16,sp
 movm (sp),[d2,d3,a2,a3]
9:
 jmp ed_default
.section .ext15,"ax"

/* b5_star: the column's "row changed?" switch (sw13) for the H&S row, in that function's frame ((12,sp) = setting
 * 903, the COLOR 1..4). Test 6 (owner, camera c5: "star only when its changed from the film"): Blacks / Whites are
 * asked as the Blacks / Whites grid row asked them, fl_isdef with the row's id BWB + k (the call of the switch's own
 * default case, 0x611d1ac3): on a film, both against the film as built; without one, either not 0 (ed_isdef).
 * Changed -> d2 0, STAR_END; else the camera's own check (HS_STAR), whose three "is at default" calls for Sh / Mid /
 * Hi already go through fl_isdef (build.py ISDEF_SITES), so they too are against the film. */
b5_star:
 mov (12,sp),d0
 add -1,d0
 cmp 4,d0
 bcc 9f
 add BWB,d0
 call fl_isdef,[d2,d3,a2],24
 cmp 0,d0
 bne 8f
 clr d2
 jmp STAR_END
8:
 mov d2,(b5_sd2)                  /* menu-order: the RGB curves too (as cv_star) */
 mov (12,sp),d0
 add -1,d0
 clr d1
 call ck_star,[d3,a2,a3],16
 cmp 0,d2
 bne 7f
 jmp STAR_END
7:
 mov (b5_sd2),d2
9:
 jmp HS_STAR

/* b5_dr (jumped to from cv_draw on the Blk / Wht page, its frame): the made-up record at b5_rec, channel 0 = the
 * five points as RGB-curve offsets: [0] 0, [2] Sh, [3] Mid, [4] Hi, [5] 0 ([1] is not a point); channels 1, 2 flat.
 * Blacks / Whites go to b5_bk / b5_wh for b5_map (menu-order: drawn as the camera applies them, not as end points). cv_draw doubles the step for this page (2 CV_STEP: +-7 = +-16 %, about the camera's own curve's bend).
 * Then cv_draw's locals: (4) k, (44) the record, (8) colour 0, (12) no selected point -> cvd_go. */
b5_dr:
 mov (b5_fk),d0                   /* test 5: the film of the row (cv_k is only set on the Blk / Wht page) */
 and 3,d0
 mov d0,(4,sp)
 mov b5_rec,a1
 clr d1
 mov d1,(a1)
 mov d1,(4,a1)
 mov d1,(8,a1)
 mov d1,(12,a1)
 mov d1,(16,a1)
 movbu d1,(b5_bk)                 /* menu-order: Blacks / Whites are not record points; b5_map bends the curve */
 movbu d1,(b5_wh)                 /* by them as the camera's tone step does */
 B5P 3f
 asl 6,d0
 add d0,a0
 movbu (79,a0),d0
 extb d0
 cmp -7,d0
 blt 1f
 cmp 7,d0
 bgt 1f
 movbu d0,(b5_bk)
1:
 movbu (80,a0),d0
 extb d0
 cmp -7,d0
 blt 3f
 cmp 7,d0
 bgt 3f
 movbu d0,(b5_wh)
3:
 movbu (b5_sh),d0
 extb d0
 movbu d0,(2,a1)
 movbu (b5_md),d0
 extb d0
 movbu d0,(3,a1)
 movbu (b5_hi),d0
 extb d0
 movbu d0,(4,a1)
 mov a1,(44,sp)
 clr d0
 mov d0,(8,sp)
 mov 5,d0
 mov d0,(12,sp)
 jmp cvd_go

/* b5_map: `call b5_map,[d2,d3],20`, d0 = a curve value 0..4095 -> d0 = it after the film's Blacks / Whites, as the
 * camera's tone step (editor.s tone, on its 10-bit luminance table) remaps it: toe crush (Blacks < 0), lift (> 0),
 * shoulder push (Whites > 0), top lowered (< 0). Both 0: d0 as it was. Locals (4) cW, (8) W. Uses d1, MDR. */
b5_map:
 movbu (b5_bk),d2
 extb d2
 movbu (b5_wh),d3
 extb d3
 mov d2,d1
 or d3,d1
 beq 9f
 mov d3,(8,sp)
 lsr 2,d0                         /* y, 10-bit */
 clr d3                           /* lo */
 cmp 0,d2
 beq 3f
 blt 1f
 mov d2,d3                        /* Blacks > 0: lo = 8 B */
 asl 3,d3
 bra 3f
1:
 mov -12,d1                       /* Blacks < 0: y -= cB ((t t >> 10) t >> 10) >> 10, t = 1023 - y, cB = -12 B */
 mul d2,d1
 mov 1023,d2
 sub d0,d2
 mov d2,d3
 mul d2,d2
 lsr 10,d2
 mul d3,d2
 lsr 10,d2
 mul d1,d2
 lsr 10,d2
 clr d3
 sub d2,d0
 bge 3f
 clr d0
3:
 mov (8,sp),d1
 cmp 0,d1
 beq 6f
 blt 5f
 mov 12,d2                        /* Whites > 0: y += cW ((y y >> 10) y >> 10) >> 10, cW = 12 W */
 mul d1,d2
 mov d2,(4,sp)
 mov d0,d1
 mul d0,d1
 lsr 10,d1
 mul d0,d1
 lsr 10,d1
 mov (4,sp),d2
 mul d2,d1
 lsr 10,d1
 add d1,d0
 cmp 1023,d0
 bls 6f
 mov 1023,d0
6:
 mov 1023,d1
 bra 7f
5:
 mov 10,d2                        /* Whites < 0: hi = 1023 + 10 W */
 mul d2,d1
 add 1023,d1
7:
 sub d3,d1                        /* y = lo + (y (hi - lo) 1025 + 0xFFFFF) >> 20 */
 mov 1025,d2
 mul d2,d1
 mul d1,d0
 add 1048575,d0
 lsr 20,d0
 add d3,d0
 mov d0,d1                        /* back to 12-bit, 1023 -> 4095 */
 lsr 8,d1
 asl2 d0
 add d1,d0
9:
 ret [d2,d3],20

/* ---- test 5 (owner, 2026-11-22, camera p1: "the black and white values dont show up on the curve when it is on
 * shad/high or mid mode"): the one curve through all five points on the camera's own Sh / Hi and Mid pages too.
 * There the camera draws (om-emu, p1) its graph 4145, then the Mid curve's object (4177..4191 white on the Mid page,
 * 4192..4206 grey on Sh / Hi), then the Sh and Hi halves' objects (4147..4161 white, 4162..4176 grey), the crosses
 * being part of the white pictures. On a film's H&S row (b5_row, b5_fk) the halves get the clear picture and the Mid
 * curve's object ours (cv_pic), as on the RGB / Mix / Blk-Wht pages; the Mid object's id says which page it is, so
 * which points are drawn big (b5_mk, bit = point 0..4: 0x0a Sh / Hi, 0x04 Mid, 0x11 Blk / Wht).
 * b5_c0 <- cv_ic with cv_on 0 (d0 the id, kept; d1 the id; a0 free): -> the slot (`retf`), or on to cv_ic8. */
.section .ext13,"ax"
b5_c0:
 cmp 4147,d1
 bcs 9f
 cmp 4207,d1
 bcc 9f
 mov (b5_fk),d1
 cmp 0,d1
 blt 9f
 movbu (b5_row),d1
 cmp 0,d1
 beq 9f
 mov d0,d1
 exthu d1
 cmp 4177,d1
 bcc 1f
 mov cv_ent,a0                    /* a half: clear */
 retf [],0
1:
 cmp 4192,d1
 bcc 2f
 mov 0x04,d1
 bra 3f
2:
 mov 0x0a,d1
3:
 movm [d2],(sp)
 movbu (b5_mk),d2
 cmp d1,d2
 beq 4f
 movbu d1,(b5_mk)
 mov (cv_gen),d1
 inc d1
 mov d1,(cv_gen)
4:
 movm (sp),[d2]
 jmp cv_pic
9:
 jmp cv_ic8

/* b5_cd (`call b5_cd,[d2,d3,a2,a3],20`, from cv_pic in place of cv_draw): on the camera's two pages (cv_on 0) the
 * picture is drawn as the Blk / Wht page's (cv_on 3 for the length of cv_draw), with b5_c0's big points */
b5_cd:
 mov (cv_on),d2
 cmp 3,d2
 bne 1f
 mov 0x11,d0
 movbu d0,(b5_mk)
1:
 cmp 0,d2
 bne 2f
 mov 3,d0
 mov d0,(cv_on)
2:
 call cv_draw,[d2,d3,a2,a3],128
 mov d2,(cv_on)
 ret [d2,d3,a2,a3],20
b5_mk:
 .byte 0
.section .ext15,"ax"
 .balign 4
b5_fk:                            /* the film k at the last INFO off our pages, -1 not a film */
 .long -1
b5_sd2:                           /* b5_star's d2 around ck_star */
 .long 0
b5_rec:
 .space 20
b5_pg:
 .byte 0
b5_t:
 .byte 7, 7
b5_mid:
 .byte 0
b5_sh:
 .byte 0
b5_md:
 .byte 0
b5_hi:
 .byte 0
b5_bk:                            /* the drawn film's Blacks / Whites (b5_dr, b5_map) */
 .byte 0
b5_wh:
 .byte 0
 .balign 4
 .include "curve5pics.inc"        /* "Blk", "Wht", the two guides (rgbpics.py entries 16..19; build.py) */
.section .ext12,"ax"
