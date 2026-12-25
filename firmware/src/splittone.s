/* Split toning: the shadow and highlight tints on the RGB curves, the two wheels and the page guides.
 * Entry points: st_run (at the tone hook's exit), tn_get and tn_set (the pages' values), tg_sel (the guides). */

/* ------------------------------------------------------------------ split toning (v0.26)
 * research/NOTES.md "Split toning": the RGB gamma stage (0x60516ad9) copies the picture-mode curve into the job three
 * times (O+1252 R / +1892 G / +2532 B: 256 x u16 12-bit + 64 x u16 fine table, 640 B each) before the stage list that
 * holds our tone hook. st_run runs at tone's exit (same context C in d3, all registers as at the hook) and bends each
 * channel: t' = t + ((Ks ws + Kh wh) >> 9), ws = (u s >> 12) s >> 12, wh = (u u >> 12) s >> 12, s = 4095 - u
 * (research/splittone/model.py), clamped 0..4095 and kept rising (running max, the 256 and the 64 entries apart).
 * v0.28: u = t moved by the Tone Balance b (slot +33, -5..+5): the hand-over point c = 2048 - 256 b, u = t 2048 / c
 * below c, 2048 + (t - c) 2047 / (4095 - c) above (b = 0: u = t); + = the highlight colour covers more.
 * K = st_k[colour] x strength: the effective COLOR's slot +55 / +56 (Shadows colour 0..11, strength) and +57 / +58
 * (Highlights). v0.28 t2: strength s 0..10 in half the v0.26 step (>> 9; 10 = v0.26's 5), stored as a code -5..5
 * (v >= 0: s = 2v, so v0.26 values keep their strength; v < 0: s = -2v - 1), inside every firmware's range checks.
 * Camera-proven with fixed values (probe st1). Gates: COLOR still
 * (key 11, or 12 with +1731 0, as tone); P valid; a strength or a curve set; gs_c's mark (livetone.s): the stage copied
 * one curve three times in this pass (#216: a repeated pass never bends twice, also when R, G and B bend alike).
 * Frame: (0) getter return, (4..28) registers, (32..52) Ks R G B, Kh R G B (st_all reads them, keep in sync), (56)
 * strengths / curves mask, (60) k, (64) d0, (68) cv_set's area, (72) its gs_hd or 0, v0.28 (76) c, (80) f1 = 2^27 / c,
 * (84) f2 = 2047 << 16 / (4095 - c), (88) P, (92) the mark, rgb-curves (96) k, then the COLOR's curved channels
 * (rgbcurves.inc: each entry also gets its channel's curve delta D(t); a COLOR with curves and no split toning runs with K = 0).
 * Stores: own stack frame, O+1252..O+3171, the area (gs_own), this CPU's set (gs_put). */
.section .ext11,"ax"
/* s_lv6: s_lv's body. #68: no Glow / Art Effect flags in video or S&Q (recording, its live view), as mx_photo. */
s_lv6:
 call mx_photo,[],0
 cmp 0,d0
 beq 9f
 call xp,[],0
 beq 9f
 add 16,a1
 jmp (a1)
9:
 jmp lv_skip                      /* 0x6046b94f */

/* slot_any: `call slot_any,[d2,d3,a2],16`, d1 want << 8 | mask, a0 byte offset in the block -> d0 1 when P is valid
 * and some COLOR slot k (0..3) has (P + a0 + 64k) & mask == want, else 0. Uses d0, d1. Used by wb_get and hl_pp, each
 * behind a SEC_READY gate right before the call (d0 is the gate's register, so the arguments are in d1 and a0). */
slot_any:
 mov d1,d0
 lsr 8,d0                         /* want */
 extbu d1                         /* mask */
 PVAL 9f
 add a0,a2
 mov 4,d2
1:
 movbu (a2),d3
 and d1,d3
 cmp d0,d3
 beq 2f
 add 64,a2
 add -1,d2
 bne 1b
9:
 clr d0
 ret [d2,d3,a2],16
2:
 mov 1,d0
 ret [d2,d3,a2],16

st_run:
 mov d0,a0                        /* #216: fresh tables only (gs_c's mark, livetone.s; tn_g's call frame is 56) */
 mov (56 + 20,sp),d0
 cmp GS_MINB,d0
 mov a0,d0
 bcc 1f
 mov d3,a0
 jmp tone_next
1:
 add -100,sp
 mov d0,(64,sp)
 mov d1,(4,sp)
 mov d2,(8,sp)
 mov d3,(12,sp)
 mov a1,(16,sp)
 mov a2,(20,sp)
 mov a3,(24,sp)
 mov mdr,d0
 mov d0,(28,sp)
 mov d3,a2                        /* a2 = context C */
 mov (12,a2),a3                   /* a3 = output O */
 mov (4,a2),a1                    /* request R */
 movhu (10,a1),d0
 cmp 11,d0
 beq 1f
 cmp 12,d0
 bne s9
 movbu (1731,a1),d0
 cmp 0,d0
 bne s9
1:
 call mx_photo,[],0               /* #68: photo modes only; video (recording, its live view) stays stock */
 cmp 0,d0
 beq s9
 .if ST_STILL
 movhu (14,a1),d0                 /* sp2: still development only (R+14 0x1000, column 0 of the curve rows) */
 cmp 0x1000,d0
 bne s9
 .endif
 mov a3,d1                        /* the three curve pointers must be the job's own tables (the copier wrote them) */
 add 1252,d1
 mov (3172,a3),d0
 cmp d1,d0
 bne s9
 add 640,d1
 mov (3176,a3),d0
 cmp d1,d0
 bne s9
 add 640,d1
 mov (3180,a3),d0
 cmp d1,d0
 bne s9
 PVAL s9                          /* a2 = P (uses d3, a2) */
 mov a2,(88,sp)                   /* P */
 mov KEY_COLOR_PROFILE,d0         /* effective COLOR profile number */
 clr d1
 mov 0,a0
 call getter,[d2,d3],12           /* keeps a2/a3 */
 mov (88,sp),a2
 add -1,d0
 cmp 4,d0
 bcc s9
 mov d0,(96,sp)                   /* rgb-curves: k */
 mov d0,(60,sp)                   /* k for gs_put ((96) is cv_set's mask later) */
 call gs_own,[d2],8
 mov a0,(68,sp)
 mov d0,(72,sp)
 mov a0,a1                        /* the look first, then the values: gs_put compares */
 add GS_CVLK,a1
 mov (96,sp),d0
 call gs_look,[d2,d3,a2,a3],20
 mov (96,sp),d2
 asl 6,d2
 add d2,a2                        /* a2 = P + 64k: the slot is at +32 */
 clr d2                           /* any strength? */
 mov sp,a1
 add 32,a1                        /* a1 = Ks R */
 mov SLOT_BASE + SLOT_SHADOW_COLOR,d3 /* Shadows: slot +55 / +56 */
2:
 movbu (d3,a2),d0                 /* colour */
 inc d3
 movbu (d3,a2),d1                 /* strength */
 inc d3
 extb d1
 cmp 12,d0
 bcs 3f
 clr d1                           /* no colour: off */
3:
 cmp 0,d1                         /* v0.28 t2: the stored code -5..5 -> strength s 0..10 (v >= 0: 2v, so a v0.26 */
 bge 31f                          /* value keeps its strength; v < 0: -2v - 1, the odd steps) */
 not d1
 add d1,d1
 inc d1
 bra 35f
31:
 add d1,d1
35:
 cmp 10,d1
 ble 32f
 mov 10,d1
32:
 or d1,d2
 mov d0,a0                        /* st_k + 3 colour */
 add d0,a0
 add d0,a0
 add st_k,a0
 movbu (a0),d0                    /* K = st_k x strength, per channel */
 extb d0
 mul d1,d0
 mov d0,(a1)
 movbu (1,a0),d0
 extb d0
 mul d1,d0
 mov d0,(4,a1)
 movbu (2,a0),d0
 extb d0
 mul d1,d0
 mov d0,(8,a1)
 add 12,a1
 cmp SLOT_BASE + SLOT_HIGHLIGHT_STRENGTH + 1,d3 /* then Highlights: slot +57 / +58 */
 bne 2b
 mov d2,(56,sp)                   /* rgb-curves: COLOR k's curves (into the area), as a mask */
 mov (96,sp),d0
 mov (68,sp),a0
 call cv_set,[d2,d3,a2,a3],20
 mov d0,(96,sp)
 mov (56,sp),d2
 or d0,d2
 cmp 0,d2
 beq s8                           /* both strengths 0 and no curve */
 movbu (SLOT_BASE + SLOT_TONE_BALANCE,a2),d1 /* v0.28 Tone Balance b (slot +33), -5..+5 */
 extb d1
 cmp -5,d1
 bge 33f
 mov -5,d1
33:
 cmp 5,d1
 ble 34f
 mov 5,d1
34:
 asl 8,d1
 mov 2048,d0
 sub d1,d0                        /* c = 2048 - 256 b: 768..3328 */
 mov d0,(76,sp)
 mov d0,d1
 mov 134217728,d0                 /* f1 = 2048 << 16 / c */
 ext d0
 div d1,d0
 mov d0,(80,sp)
 mov 4095,d1
 mov (76,sp),d0
 sub d0,d1                        /* 4095 - c */
 mov 134152192,d0                 /* f2 = 2047 << 16 / (4095 - c) */
 ext d0
 div d1,d0
 mov d0,(84,sp)
 mov sp,a0                        /* the table pass (rgbcurves.inc), with this frame's K, c, f1, f2 */
 call st_all,[d2,d3,a2,a3],132
 mov (72,sp),d0
 cmp 0,d0
 beq s9
 mov (12,sp),a0                   /* C */
 mov (4,a0),a0
 movhu (14,a0),d0                 /* a live view job's tables: the set for the next ones */
 cmp 0x1000,d0
 beq s8
 mov (100 + 56 + 20,sp),d0
 mov d0,(92,sp)
 mov sp,a0
 call gs_put,[d2,d3,a2,a3],28
s8:
 mov (72,sp),d0
 cmp 0,d0
 beq s9
 mov d0,a0
 clr d0
 movbu d0,(8,a0)
s9:
 mov (28,sp),d0
 mov d0,mdr
 mov (64,sp),d0
 mov (4,sp),d1
 mov (8,sp),d2
 mov (12,sp),d3
 mov (16,sp),a1
 mov (20,sp),a2
 mov (24,sp),a3
 add 100,sp
 mov d3,a0                        /* displaced 0x605197d7 */
 jmp tone_next                    /* 0x60518fa4; returns to 0x605197de */
st_k:                             /* K per strength step, R G B, for the wheel's 12 colours (v0.26: 4.8 Cb/Cr units at
                                   * the weight peak per step; v0.28 >> 9: 2.4 a step, up to 24 at 10) */
 .byte 7,7,-57          /* Yellow */
 .byte 26,-4,-47          /* Orange */
 .byte 37,-12,-33          /* Orange-red */
 .byte 43,-18,-18          /* Red */
 .byte 39,-26,29          /* Magenta */
 .byte 17,-19,53          /* Violet */
 .byte -11,-5,56          /* Blue */
 .byte -33,9,39          /* Blue-cyan */
 .byte -43,18,18          /* Cyan */
 .byte -45,24,-5          /* Green-cyan */
 .byte -36,25,-36          /* Green */
 .byte -13,17,-55          /* Yellow-green */
 .align 2

/* ------------------------------------------------------------------ split toning wheels (v0.26)
 * The HSL wheel gets two more pages after Luminance: axis 5 Shadows and axis 6 Highlights (INFO: Color -> Color All ->
 * Hue -> Luminance -> Shadows -> Highlights -> Color). On them the 12 colours are the tint's colour: the rear dial on
 * a colour sets its strength (v0.28 t2: 0..10 on the dial's -5..+5, stored as a code -5..5, see st_run; v0.26 had
 * -5..5, minus = the opposite colour) and makes it the page's colour; the other colours
 * read 0. Slot +55 / +56 (Shadows colour 0..11, strength), +57 / +58 (Highlights); LOOKS.BIN record +53..+56.
 * TONEP miss: P valid, the editor's marker, axis 5 or 6 -> a2 = P, d3 = axis. Uses d3, a2. */
 .macro TONEP miss
 PVAL \miss
 mov (EMARK,a2),d3
 cmp EMAGIC,d3
 bne \miss
 movbu (AXIS,a2),d3
 cmp 5,d3
 bcs \miss
 cmp 7,d3
 bcc \miss
 .endm
/* TONEV: d2 = sector id - 928 (12k + colour), a2 = P, d3 = axis -> d0 = the value shown, s - 5 (-5..5 on the camera's
 * dial = strength 0..10; another colour: -5, its 0). Uses d2, d3, a2. */
 .macro TONEV
 clr d0
71:
 cmp 12,d2
 bcs 72f
 add -12,d2
 add 64,d0
 bra 71b
72:
 add d0,a2
 add -5,d3
 add d3,a2
 add d3,a2                        /* a2 = P + 64k + 2 (axis - 5) */
 movbu (SLOT_BASE + SLOT_SHADOW_COLOR,a2),d0 /* the page's colour */
 cmp d2,d0
 bne 73f
 movbu (SLOT_BASE + SLOT_SHADOW_STRENGTH,a2),d0 /* its strength code (st_run: v >= 0 -> 2v, v < 0 -> -2v - 1) */
 extb d0
 cmp 0,d0
 bge 74f
 not d0
 add d0,d0
 inc d0
 bra 76f
74:
 add d0,d0
76:
 cmp 10,d0
 ble 77f
 mov 10,d0
77:
 add -5,d0                        /* v0.28 t2: strength 0..10 on the dial's -5..+5 (no hidden count below 0) */
 bra 75f
73:
 mov -5,d0                        /* another colour: strength 0 */
75:
 .endm
.section .ext11,"ax"
/* tn_get <- sl_get's miss (instead of ed_get): GetValue (CALLS entry: d0 id, a0 facade, a1 out). Sector ids
 * 928 + 12k + colour and the readout's 916..927 (the selected colour of the open editor, with the dial label) on a
 * Shadows / Highlights page; anything else: ed_get with every register as at entry. The page's name is its guide
 * picture under the wheel ("Shadows [INFO]" / "Highlights [INFO]", TONES.BIN: tg_load, tg_sel). */
tn_get:
 cmp 0,a1
 beq 9f
 movm [d2,d3,a2],(sp)
 TONEP 8f
 mov d0,d2
 exthu d2
 add -916,d2
 cmp 12,d2
 bcc 2f
 movbu (EDK,a2),d3                /* the readout: colour d2 of the open editor, the dial label the page's */
 cmp 4,d3
 bcc 8f
 add -4,sp                        /* the call's return slot: it would overwrite the saved a2 */
 call st_vl,[d2,d3,a2,a3],20      /* split-tone strip w1: the strip, then vl_s (stwheel.s) */
 add 4,sp
 mov d3,d0
 add d0,d0
 add d3,d0
 asl2 d0
 add d0,d2                        /* 12k + colour */
 bra 3f
2:
 add -12,d2                       /* 928.. -> 0.. */
 cmp 48,d2
 bcc 8f
3:
 movbu (AXIS,a2),d3
 TONEV
 add -4,sp                        /* w2: on the row's Balance step, Tone Balance instead (stwheel.s) */
 call st_bv,[],0
 add 4,sp
 mov d0,(a1)
 movm (sp),[d2,d3,a2]
t_ret:                            /* emu_test: the caller's d2, d3, a2 are back here */
 clr d0
 rets
8:
 movm (sp),[d2,d3,a2]
9:
 jmp ed_get

/* tn_set <- sl_set's miss (instead of ed_set), entered as ed_set (d0 id, d1 value, a0 inner, a1 mode; d2/d3/a2/a3
 * saved by the setter's call, frame 68). A sector id on a Shadows / Highlights page: value -5..5; not 0 -> this
 * colour and strength; 0 -> strength 0 if this is the page's colour. Then s_cur (dirty, the refresh through the cursor). */
tn_set:
 TONEP 9f
 mov d0,d2
 exthu d2
 add -928,d2
 cmp 48,d2
 bcc 9f
 add -4,sp                        /* split-tone row: with all colours on (left on from the colour wheel row) the */
 call sp_all,[d2,d3,a2,a3],20     /* dial's 12 writes would leave the tint on the last colour: nothing (splitrow.s; */
 add 4,sp                         /* keeps d1, a0, a1) */
 cmp 0,d0
 beq 7f
 jmp st_tset                      /* w2: nothing, or Tone Balance written -> its refresh (stwheel.s) */
7:
 cmp -5,d1                        /* v0.28 t2: the dial's -5..+5 = strength 0..10 (the wheels only add a colour) */
 blt 8f
 cmp 5,d1
 bgt 8f
 add 5,d1                         /* s 0..10 -> the stored code: even s -> s / 2, odd s -> -(s + 1) / 2 */
 btst 1,d1
 beq 5f
 inc d1
 asr 1,d1
 not d1
 inc d1
 bra 6f
5:
 asr 1,d1
6:
 clr d0
1:
 cmp 12,d2
 bcs 2f
 add -12,d2
 add 64,d0
 bra 1b
2:
 add -5,d3
 add d3,d0
 add d3,d0                        /* 64k + 2 (axis - 5) */
 add SLOT_BASE + SLOT_SHADOW_COLOR,d0 /* P offset of the page's colour byte */
 mov d0,a3                        /* kept for s_cur */
 cmp 0,d1
 bne 3f
 movbu (d0,a2),d3
 cmp d2,d3
 bne 4f                           /* 0 on another colour: nothing to change */
 movbu d1,(d0,a2)                 /* off: colour 0 ... */
 inc d0
 movbu d1,(d0,a2)                 /* ... strength 0 */
 bra 4f
3:
 movbu d2,(d0,a2)                 /* colour ... */
 inc d0
 movbu d1,(d0,a2)                 /* ... and strength */
4:
 mov a3,d2
 jmp s_cur
8:
 clr d0
 ret [d2,d3,a2,a3],68
9:
 jmp ed_set

/* tn_poly <- the 48 sector reads of the wheel drawing (build.py points them here instead of ed_poly), `call
 * tn_poly,[],4`, d0 = id: the value shown on a Shadows / Highlights page, else ed_poly. Keeps d2/d3/a2/a3. */
tn_poly:
 movm [d2,d3,a2],(sp)
 TONEP 8f
 mov d0,d2
 exthu d2
 add -928,d2
 cmp 48,d2
 bcc 8f
 TONEV
 movm (sp),[d2,d3,a2]
 ret [],4
8:
 movm (sp),[d2,d3,a2]
 jmp ed_poly

/* ------------------------------------------------------------------ split toning page guides (v0.26 sp2)
 * TONES.BIN (card/mkguides.py): 'OM3S' | u32 total | u32 CRC-32 of bytes 12.. | u32 s1 | u32 s2 | the "Shadows [INFO]"
 * stream | pad 4 | the "Highlights [INFO]" stream (175 x 50, type 11, as GUIDES.BIN's; GUIDES.BIN has no room: its
 * malloc cap). Loaded once per power-on at the half-press load (fl_mk2, before the film list), kept at tg_ptr.
 * Owner (sp1): the guide names the page; the dial label stays the camera's "Vivid". */
.section .ext11,"ax"
.balign 4
tg_ptr:                           /* TONES.BIN heap copy (checked), 0 = none */
 .long 0
tg_path:
 .asciz "C:\\OM3MOD\\TONES.BIN"
.balign 2
/* fl_mk2: ub_pfl's `call fl_mk2,[d2,d3,a2,a3],80` (a2 = P): TONES.BIN, then fl_mk in the same frame. */
fl_mk2:
 call tg_load,[d2,d3,a2,a3],28
 jmp fl_mk
/* tg_load: `call tg_load,[d2,d3,a2,a3],28`. Locals (4) handle, (8) buffer. Stores: tg_ptr, the heap buffer. */
tg_load:
 mov (tg_ptr),d0
 cmp 0,d0
 bne 9f                           /* loaded already */
 mov tg_path,a0
 mov gd_mode,a1
 call fopen,[],4
 cmp 0,a0
 beq 9f
 mov a0,(4,sp)
 clr d0
 mov 1,d1                         /* END */
 call fseek,[d2,d3,a2,a3],20
 cmp 0,d0
 bne 8f
 mov (4,sp),a0
 call ftell,[d2,a2,a3],16
 mov d0,d3                        /* n */
 cmp 21,d3
 bcs 8f
 cmp 16449,d3
 bcc 8f
 mov (4,sp),a0
 clr d0
 mov 2,d1                         /* SET */
 call fseek,[d2,d3,a2,a3],20
 cmp 0,d0
 bne 8f
 mov d3,d0
 call malloc,[],4
 cmp 0,a0
 beq 8f
 mov a0,(8,sp)
 mov 1,d0
 mov d3,d1
 mov (4,sp),a1
 call fread,[d2,d3,a2,a3],24
 cmp d3,d0
 bne 8f                           /* (a failed file leaves its buffer: once per power-on) */
 mov (8,sp),a2
 mov (a2),d0
 cmp 0x53334d4f,d0                /* 'OM3S' */
 bne 8f
 mov (4,a2),d0
 cmp d3,d0
 bne 8f
 mov (12,a2),d0                   /* 20 + align4(s1) + s2 <= n */
 add 3,d0
 and -4,d0
 mov (16,a2),d1
 add d1,d0
 add 20,d0
 cmp d3,d0
 bhi 8f
 mov -1,d0
 mov a2,a0
 add 12,a0
 mov d3,d1
 add -12,d1
 call sd_crc,[d2,d3],12
 not d0
 mov (8,a2),d1
 cmp d1,d0
 bne 8f
 mov a2,(tg_ptr)                  /* published last */
8:
 mov (4,sp),a0
 call fclose,[d2,a2,a3],16
9:
 ret [d2,d3,a2,a3],28

/* tg_sel <- gd_set (jmp, its frame: a0 = GDESC, a1 = P+GPTR's buffer, d0 = page): pages 5 / 6 with TONES.BIN ->
 * its picture into the guide's descriptor, gd_set's return; without the file -> stream 3 (empty: the camera's);
 * other pages -> back to gd_set (gd_s11). */
tg_sel:
 cmp 5,d0
 bcs 9f
 cmp 7,d0
 bcc 9f
 mov (tg_ptr),d1
 cmp 0,d1
 beq 7f
 mov d1,a1
 cmp 5,d0
 bne 1f
 mov (12,a1),d1                   /* Shadows: s1 at +20 */
 mov d1,(12,a0)
 mov a1,d1
 add 20,d1
 mov d1,(16,a0)
 ret [d2,a2],8
1:
 mov (16,a1),d1                   /* Highlights: s2 after align4(s1) */
 mov d1,(12,a0)
 mov (12,a1),d1
 add 3,d1
 and -4,d1
 add 20,d1
 mov a1,d2
 add d2,d1
 mov d1,(16,a0)
 ret [d2,a2],8
7:
 mov 3,d0
9:
 jmp gd_s11
