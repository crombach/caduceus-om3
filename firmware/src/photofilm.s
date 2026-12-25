/* The film's name and its photo code in the JPEG's Exif.
 * Entry points: ex_hook (the per-shot Exif fill), nm_ex (once a power-on), ex_live. */
.section .ext12,"ax"

/* ---------------------------------------------------------------- v0.27: the film's name in the JPEG's EXIF
 * Owner (2026-11-09 / 11): the film in the photo's data, for sharing and sorting; JPEG is enough. The per-shot EXIF fill
 * (research/NOTES.md "EXIF research, step 2") copies Artist / Copyright into the image's EXIF block ((8,sp)) and then
 * reaches 0x60457578 (.hook_ex) in both cases. There, when the picture mode is COLOR k and k holds a film:
 *   ImageDescription (block + 0x5a8, 32 B, ASCII + NUL): "FILM n Name"   (n = the film's slot 1..20)
 *   UserComment (block + 3972: the 117 characters after its "ASCII" prefix, spaces as stock): "Caduceus OM-3: FILM n Name"
 * Otherwise both get the stock blank back (ImageDescription as first seen, UserComment spaces). */
ex_hook:                          /* jmp from 0x60457578 in the EXIF fill's frame: (8,sp) = the block */
 movm [d2,d3,a2,a3],(sp)
 add -20,sp                       /* (0) call slot, (4) mdr, (8) d1, (12) a1, (16) the block */
 mov mdr,d0
 mov d0,(4,sp)
 mov d1,(8,sp)
 mov a1,(12,sp)
 mov (44,sp),a0                   /* (8,sp) as it was: 20 + 16 + 8 */
 mov a0,(16,sp)
 call ex_fill,[d2,d3,a2,a3],20
 mov (4,sp),d0
 mov d0,mdr
 mov (8,sp),d1
 mov (12,sp),a1
 add 20,sp
 movm (sp),[d2,d3,a2,a3]
 mov (8,sp),a0                    /* the 8 bytes it replaced */
 movhu (37666,a0),d0
 jmp ex_back

/* ex_fill: `call ex_fill,[d2,d3,a2,a3],20`, a0 = the EXIF block */
ex_fill:
 mov a0,(ex_blk)
 mov (lg_np),d0                   /* dl8: photos this power-on, for the debug log (our RAM only) */
 inc d0
 mov d0,(lg_np)
 movbu (ex_sok),d0                /* the stock ImageDescription, once */
 cmp 0,d0
 bne 1f
 mov a0,a1
 add 0x5a8,a1
 mov ex_snap,a2
 mov 32,d1
2:
 movbu (a1),d0
 movbu d0,(a2)
 add 1,a1
 add 1,a2
 add -1,d1
 bne 2b
 mov 1,d0
 movbu d0,(ex_sok)
1:
 mov KEY_PICTURE_MODE,d0          /* the picture mode, as the capture side reads it (wb_get): 6 -> KEY_PICTURE_MODE_6; */
 clr d1                           /* 11 = COLOR, its number 63153 (1..4) */
 mov 0,a0
 call getter,[d2,d3],12
 extbu d0
 cmp 6,d0
 bne 12f
 mov KEY_PICTURE_MODE_6,d0
 clr d1
 mov 0,a0
 call getter,[d2,d3],12
 extbu d0
12:
 cmp 11,d0
 bne 80f
 mov KEY_COLOR_PROFILE,d0
 clr d1
 mov 0,a0
 call getter,[d2,d3],12
 extbu d0
 add -1,d0
 cmp 4,d0
 bcc 80f
 mov d0,d2                        /* COLOR k */
 PVAL 80f                         /* (getter may use d3 / a2: P again) */
 call fl_film,[],0                /* -> film j */
 cmp 0,d0
 blt 80f
 mov d0,d3
 mov (LPTR,a2),a0
 call fl_has,[],0
 cmp 0,d0
 beq 80f
 mov ex_txt,a1                    /* "FILM n Name" */
 mov ex_film,a0
3:
 movbu (a0),d0
 cmp 0,d0
 beq 4f
 movbu d0,(a1)
 add 1,a0
 add 1,a1
 bra 3b
4:
 mov d3,d0                        /* n = j + 1 */
 add 1,d0
 cmp 10,d0
 bcs 5f
 mov 49,d1                        /* "1" */
 cmp 20,d0
 bcs 6f
 mov 50,d1                        /* "2" */
6:
 movbu d1,(a1)
 add 1,a1
 add -10,d0
 cmp 10,d0
 bcs 5f
 add -10,d0
5:
 add 48,d0
 movbu d0,(a1)
 add 1,a1
 mov (LPTR,a2),a0                 /* the name: 16 bytes at 1312 + 16 j, NUL-ended when shorter */
 mov d3,d0
 asl 4,d0
 add d0,a0
 add 1312,a0
 movbu (a0),d0
 cmp 0,d0
 beq 8f
 mov 32,d0
 movbu d0,(a1)
 add 1,a1
 mov 16,d1
7:
 movbu (a0),d0
 cmp 0,d0
 beq 8f
 cmp 32,d0                        /* printable ASCII only */
 bcs 71f
 cmp 127,d0
 bcc 71f
 movbu d0,(a1)
 add 1,a1
71:
 add 1,a0
 add -1,d1
 bne 7b
8:
 clr d0
 movbu d0,(a1)
 call ex_cd1,[d2,d3,a2,a3],20    /* the film's settings as a code, om3.1. (d3 = j, a2 = P still) */
 mov (ex_blk),a2                  /* ImageDescription: the text, zeros after it */
 add 0x5a8,a2
 mov ex_txt,a0
 mov 32,d1
 clr d2
9:
 movbu (a0),d0
 cmp 0,d2
 bne 91f
 cmp 0,d0
 bne 92f
 mov 1,d2
91:
 clr d0
92:
 movbu d0,(a2)
 add 1,a0
 add 1,a2
 add -1,d1
 bne 9b
 mov (ex_blk),a2                  /* UserComment: the code alone (om3.2: owner, 2026-11-24, no "Caduceus", no film */
 add 3972,a2                      /* number or name; ImageDescription keeps "FILM n Name"), spaces after it */
 mov 117,d3
 mov ex_code,a0
 call ex_put,[],0
 mov 32,d0
10:
 cmp 0,d3
 beq 11f
 movbu d0,(a2)
 add 1,a2
 add -1,d3
 bra 10b
11:
 ret [d2,d3,a2,a3],20
80:                               /* no film: the stock blanks */
 mov (ex_blk),a2
 add 0x5a8,a2
 mov ex_snap,a0
 mov 32,d1
81:
 movbu (a0),d0
 movbu d0,(a2)
 add 1,a0
 add 1,a2
 add -1,d1
 bne 81b
 mov (ex_blk),a2
 add 3972,a2
 mov 117,d1
 mov 32,d0
82:
 movbu d0,(a2)
 add 1,a2
 add -1,d1
 bne 82b
 ret [d2,d3,a2,a3],20

/* (om3.2, docs/PHOTO_CODE.md: "om3.2." + 64 characters = these 64 values, the curves slot, the grain byte and, from
 * photo-code-4, the Channel Swap row's value in byte 45; what follows is the om3.1 part, still the first 43.)
 * ex_cd1: `call ex_cd1,[d2,d3,a2,a3],20`, a2 = P, d2 = COLOR k, d3 = film j -> ex_code = "om3.1." + 43 characters:
 * a 64-byte LOOKS.BIN record of the film, one nibble each (value & 15), two to a byte (32 bytes), base64url
 * (A-Z a-z 0-9 - _), no padding. The camera is in the name so another body (E-P7) can have its own. The Control Panel
 * turns it back into the film (firmware/photocode.py is the reference).
 * v0.28 pc1: the film as it is set when the photo is taken (ex_rec: COLOR k's settings and the camera's WB at the
 * half-press before the shot, ex_live), else as built (its LOOKS.BIN record). Bytes 57..62 carry Halation, Tone
 * Balance and the WB (spare until v0.28: older readers skip them). Split toning stays in v0.26 steps for older
 * readers: the strength code v < 0 (an odd number of half steps, 2 |v| - 1) is written as |v| - 1 with its half step
 * in byte 63 (bit 0 Shadows, bit 1 Highlights). */
ex_cd1:
 mov (ex_rk),d0                   /* om3.2: COLOR k's curves slot first (d2, d3 are still k, j): its 24 values (18 */
 cmp d2,d0                        /* curve, 6 mix) -> ex_nb + 32.., 12 bytes; its grain byte G -> ex_nb + 44. COLOR k */
 bne 1f                           /* now (live[k]), else the film's built-in curves, mix and (card grain) G */
 mov d2,d0
 call cv_lk,[],0
 movbu (24,a0),d1                 /* photo-code-4: its Channel Swap 0..5, or 6 black and white (the flags' bits 3..5) */
 call sw_of,[],0
 movbu (25,a0),d1
 bra 2f
1:
 mov d3,d0
 call ck_bij,[],4
 movbu (25,a0),d0                 /* the film's Channel Swap, kept as a slot keeps it (0..5, or 6) */
 movbu (24,a0),d1                 /* card grain: the film's G (CURVES.BIN v2; 0 before) */
2:
 mov ex_nb + 32,a1
 movbu d1,(12,a1)
 cmp 6,d0                         /* photo-code-4: byte 45 = the Color Channels value 0..5 (black and white: 6 + */
 bcs 5f                           /* its filter byte, the slot's +1); bytes 46 / 47 stay 0 (spare) */
 movbu (1,a0),d1
 call sw_flt,[],0
 add d1,d0
5:
 movbu d0,(13,a1)
 mov ex_nb + 44,a3
3:
 movbu (a0),d0
 and 15,d0
 asl 4,d0
 movbu (1,a0),d1
 and 15,d1
 or d1,d0
 movbu d0,(a1)
 add 2,a0
 inc a1
 cmp a3,a1
 bne 3b
 mov (ex_rk),d0
 cmp d2,d0
 bne 1f
 mov ex_rec,a0                    /* COLOR k now */
 bra 2f
1:
 mov (LPTR,a2),a0                 /* the record as built: 32 + 64 j */
 mov d3,d0
 asl 6,d0
 add d0,a0
 add 32,a0
2:
 mov ex_out,a1
 mov 63,d1
3:
 movbu (a0),d0
 movbu d0,(a1)
 inc a0
 inc a1
 add -1,d1
 bne 3b
 mov ex_out,a0
 clr d1                           /* byte 63: the half steps */
 movbu (54,a0),d0
 extb d0
 cmp 0,d0
 bge 4f
 not d0                           /* v -> -v - 1 */
 movbu d0,(54,a0)
 or 1,d1
4:
 movbu (56,a0),d0
 extb d0
 cmp 0,d0
 bge 5f
 not d0
 movbu d0,(56,a0)
 or 2,d1
5:
 call ex_rz,[],0                  /* Halation Radius: byte 63 <- d1 | COLOR k's radius << 2 (hrrow.s) */
 mov ex_nb,a1
 clr d2
1:
 movbu (a0),d0
 and 15,d0
 asl 4,d0
 movbu (1,a0),d1
 and 15,d1
 or d1,d0
 movbu d0,(a1)
 add 2,a0
 add 1,a1
 add 1,d2
 cmp 32,d2
 bcs 1b
 mov ex_code,a1                   /* om3.2: 48 bytes = sixteen groups of 3, 64 characters (photo-code-4; 45 / 60 before) */
 mov ex_cdp,a0
 mov 6,d3
3:
 movbu (a0),d0
 movbu d0,(a1)
 add 1,a0
 add 1,a1
 add -1,d3
 bne 3b
 mov ex_nb,a0
 mov ex_b64,a3
 mov 16,d3
4:
 movbu (a0),d0
 lsr 2,d0
 movbu (d0,a3),d1
 movbu d1,(a1)
 movbu (a0),d0
 and 3,d0
 asl 4,d0
 movbu (1,a0),d1
 lsr 4,d1
 or d1,d0
 movbu (d0,a3),d1
 movbu d1,(1,a1)
 movbu (1,a0),d0
 and 15,d0
 asl 2,d0
 movbu (2,a0),d1
 lsr 6,d1
 or d1,d0
 movbu (d0,a3),d1
 movbu d1,(2,a1)
 movbu (2,a0),d0
 and 63,d0
 movbu (d0,a3),d1
 movbu d1,(3,a1)
 add 3,a0
 add 4,a1
 add -1,d3
 bne 4b
 clr d0
 movbu d0,(a1)
 ret [d2,d3,a2,a3],20

/* ex_put: `call ex_put,[],0`, a0 = an ASCII text (NUL-ended) -> at a2 while d3 > 0 (both moved on). Uses d0. */
ex_put:
 movbu (a0),d0
 cmp 0,d0
 beq 9f
 cmp 0,d3
 beq 9f
 movbu d0,(a2)
 add 1,a0
 add 1,a2
 add -1,d3
 bra ex_put
9:
 ret [],0

ex_film:
 .asciz "FILM "
ex_cdp:
 .ascii "om3.2."
ex_b64:
 .ascii "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
 .balign 4
ex_blk:
 .long 0
ex_sok:
 .byte 0
ex_snap:
 .space 32
ex_txt:
 .space 48
ex_nb:                            /* om3.2: the record's 32 bytes, the curves slot's 12, the grain byte, Channel Swap, 2 spare (0) */
 .space 48
ex_code:                          /* "om3.2." + 64 characters + NUL = 71 bytes */
 .space 72
 .balign 4
ex_rk:                            /* v0.28 pc1: ex_rec holds COLOR ex_rk (-1: none) */
 .long -1
ex_rec:                           /* COLOR k's settings at the last half-press (ex_live) */
 .space 64
ex_out:                           /* the record as coded (ex_cd1) */
 .space 64

/* nm_ex (v0.28 pc1): sd_load's last call (the first half-press of a power-on, ext1 is full): nm_load, then ex_live. */
nm_ex:
 call nm_load,[d2,d3,a2,a3],36
 call ex_live,[d2,d3,a2,a3],48
 ret [d2,d3,a2,a3],36

/* ex_live: `call ex_live,[d2,d3,a2,a3],48` at each half-press (the first: sd_load via nm_ex; then lg_pr after the editor's save),
 * in the HLS_EVENT task only (the gate of pr_gate / lg_write; the settings getter is safe there, not in the capture:
 * v0.24): when the camera is on COLOR k, its settings now (pf_capto) and the camera's WB now (1578 mode -> its index in
 * table 0x615d1944, Custom WB also 107 Kelvin -> v, as fw_keep) -> ex_rec +0..+62, ex_rk = k; else ex_rk = -1.
 * Locals (16) P, (20) k, (24) mode index, (28) Kelvin v (below the 16 B of saved registers). */
ex_live:
 mov -1,d0
 mov d0,(ex_rk)
 call hl_ok,[a2],16
 cmp HL_FAIL,d0
 beq 9f                           /* with or without a medium */
 PVAL 9f
 mov a2,(16,sp)
 mov SID_PICTURE_MODE,d0
 call sget,[],4                   /* the picture mode (sget does not keep a2) */
 mov (16,sp),a2
 mov fl_cvt,a0
 clr d2
1:
 movbu (d2,a0),d1
 cmp d1,d0
 beq 2f
 inc d2
 cmp 4,d2
 bne 1b
 bra 9f                           /* not COLOR 1-4 */
2:
 mov d2,(20,sp)
 mov ex_rec,a3
 call pf_capto,[d2,d3,a2,a3],28   /* COLOR k now -> ex_rec (keeps d2, d3, a2, a3) */
 mov SID_WB_MODE_STILLS,d0
 call sget,[],4                   /* the camera's WB mode */
 mov WB_TUNE_IDS,a0
 clr d3
3:
 mov (a0),d1
 cmp d1,d0
 beq 4f
 add 12,a0
 inc d3
 cmp 13,d3
 bne 3b
 clr d3                           /* not in the table: none */
4:
 mov d3,(24,sp)
 clr d1
 mov d1,(28,sp)
 cmp 9,d0                         /* Custom WB: its Kelvin too */
 bne 6f
 mov SID_CUSTOM_WB_KELVIN,d0
 call sget,[],4
 add -2000,d0
 mov 100,d1
 ext d0
 div d1,d0
 cmp 0,d0
 bge 5f
 clr d0
5:
 cmp 120,d0
 ble 51f
 mov 120,d0
51:
 add -60,d0
 mov d0,(28,sp)
6:
 mov ex_rec,a1
 mov (28,sp),d0
 FWENC
 movbu d0,(59,a1)
 movbu d1,(60,a1)
 mov (24,sp),d0
 FWENC
 movbu d0,(61,a1)
 movbu d1,(62,a1)
 mov (20,sp),d0
 mov d0,(ex_rk)
9:
 ret [d2,d3,a2,a3],48
