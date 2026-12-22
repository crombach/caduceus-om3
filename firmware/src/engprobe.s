/* engprobe (experiment/photo-perf-probe, #217): times the camera's copy engine against the CPU on a photo. Never for a
 * release. pb_tile runs after tg_fill (the texture builder's task), pb_pic after hl_sel (inside xb_gs). Each engine call
 * first changes the first, middle and last word it will write, and checks them right after the call: a call that comes
 * back before its bytes are there shows as bad. What a step overwrites is put back and compared; the CPU puts it back if
 * the engine did not. research/notes/2026-12-22-copy-engine-probe-build.md has the slots. */
.section .ext15,"ax"
/* ENG_CP (editor.ld): call ..,[d2,a2],64: d0 bytes, a0 / a1 destination, (4,sp) / (8,sp) source. ENG_FL: call ..,[d2,d3,a2,a3],136: d0 bytes, d1 pattern, a0 / a1 destination. */
 .set PB_1R, 10368                /* a row of a 20 MP photo */
 .set PB_3R, 31104                /* three rows: what fits in HR_E6 .. HR_LIST */
 .set PB_BND, 1036800             /* 100 rows: a Border band */
 .set PB_PAT, 0x80ff80ff
 .set PB_STG, HR_E6 + 0x40000000  /* the staging area's uncached alias, which is its bus address */
 .set PB_N, 15
 .balign 4
pb_r:                             /* PB_N x {last us, longest us, calls, bad} */
 .space PB_N * 16
pb_err:                           /* the engine's last nonzero result */
 .long 0
pb_ptr:                           /* the last photo's bus address, its bytes a row, the last tile's bus address */
 .long 0, 0, 0
pb_cmpn:                          /* photos whose rows were not back after the engine (the CPU wrote them) */
 .long 0

/* `call pb_rd,[d2,d3],12`: d0 a bus address -> d0 its word. pb_wr: d1 written there. pb_mk: the word inverted, -> old. */
pb_rd:
 mov 4,d1
 call hl_open,[d2,d3,a2,a3],28
 mov d0,d3
 clr d2
 cmp 0,a0
 beq 1f
 mov (a0),d2
1:
 mov d3,d0
 call UNLOCK,[d2],8
 mov d2,d0
 ret [d2,d3],12
pb_wr:
 mov d1,d2
 mov 4,d1
 call hl_open,[d2,d3,a2,a3],28
 cmp 0,a0
 beq 1f
 mov d2,(a0)
 mov (a0),d1                      /* read back: the write has left the CPU */
1:
 call UNLOCK,[d2],8
 ret [d2,d3],12
pb_mk:
 mov 4,d1
 call hl_open,[d2,d3,a2,a3],28
 mov d0,d3
 clr d2
 cmp 0,a0
 beq 1f
 mov (a0),d2
 mov d2,d1
 not d1
 mov d1,(a0)
 mov (a0),d1
1:
 mov d3,d0
 call UNLOCK,[d2],8
 mov d2,d0
 ret [d2,d3],12

/* pb_end: `call pb_end,[d2,d3],12`: d0 slot, d1 us, a0 bad 0 / 1 -> pb_r. */
pb_end:
 mov a0,d3
 asl 4,d0
 add pb_r,d0
 mov d0,a0
 mov d1,(a0)
 mov (4,a0),d2
 cmp d2,d1
 bls 1f
 mov d1,(4,a0)
1:
 mov (8,a0),d2
 inc d2
 mov d2,(8,a0)
 mov (12,a0),d2
 add d3,d2
 mov d2,(12,a0)
 ret [d2,d3],12

/* pb_eng: `call pb_eng,[d2,d3,a2,a3],60`: d0 bytes, d1 slot, a0 destination, a1 source (0: fill with PB_PAT) -> d0 = 0
 * the call returned 0 and the three words are there. Bad: the three words as they were.
 * Locals: (4) (8) source, (12) slot, (16) bad, (20) (24) (28) old words, (32) (36) the offsets of words 2, 3. */
pb_eng:
 mov a0,a2
 mov a1,a3
 mov d0,d2
 mov d1,(12,sp)
 clr d1
 mov d1,(16,sp)
 mov d1,(8,sp)
 mov a3,d1
 mov d1,(4,sp)
 lsr 1,d0
 and -4,d0
 mov d0,(32,sp)
 mov d2,d0
 add -4,d0
 mov d0,(36,sp)
 mov a2,d0
 call pb_mk,[d2,d3],12
 mov d0,(20,sp)
 mov (32,sp),d0
 add a2,d0
 call pb_mk,[d2,d3],12
 mov d0,(24,sp)
 mov (36,sp),d0
 add a2,d0
 call pb_mk,[d2,d3],12
 mov d0,(28,sp)
 mov (USCLK),d3
 mov d2,d0
 mov a2,a0
 mov 0,a1
 cmp 0,a3
 beq 1f
 call ENG_CP,[d2,a2],64
 bra 2f
1:
 mov PB_PAT,d1
 call ENG_FL,[d2,d3,a2,a3],136
2:
 mov (USCLK),d1
 sub d1,d3
 and 0x7fffffff,d3
 exthu d0
 cmp 0,d0
 beq 3f
 mov d0,(pb_err)
 mov 1,d0
 mov d0,(16,sp)
3:
 clr d0
 call pb_ck,[d2,d3],12
 mov (32,sp),d0
 call pb_ck,[d2,d3],12
 mov (36,sp),d0
 call pb_ck,[d2,d3],12
 mov (12,sp),d0
 mov d3,d1
 mov (16,sp),a0
 call pb_end,[d2,d3],12
 mov (16,sp),d0
 cmp 0,d0
 beq 9f
 mov a2,d0
 mov (20,sp),d1
 call pb_wr,[d2,d3],12
 mov (32,sp),d0
 add a2,d0
 mov (24,sp),d1
 call pb_wr,[d2,d3],12
 mov (36,sp),d0
 add a2,d0
 mov (28,sp),d1
 call pb_wr,[d2,d3],12
 mov (16,sp),d0
9:
 ret [d2,d3,a2,a3],60
/* pb_ck: pb_eng's own: d0 an offset: the word at a2 + d0 is not a3's (or PB_PAT) -> pb_eng's (16,sp) = 1. */
pb_ck:
 mov d0,d2
 mov PB_PAT,d3
 cmp 0,a3
 beq 1f
 add a3,d0
 call pb_rd,[d2,d3],12
 mov d0,d3
1:
 mov d2,d0
 add a2,d0
 call pb_rd,[d2,d3],12
 cmp d3,d0
 beq 2f
 mov 1,d0
 mov d0,(12 + 16,sp)
2:
 ret [d2,d3],12

/* pb_cpu: `call pb_cpu,[d2,d3,a2,a3],48`: the CPU's write as our passes do it (cached view, PB_3R a lock, FLUSH):
 * d0 bytes, d1 slot, a0 destination, a1 source (cached) or 0 (PB_PAT).
 * Locals: (4) slot, (8) start, (12) bad, (16) token, (20) this lock's bytes. */
pb_cpu:
 mov a0,a2
 mov a1,a3
 mov d0,d2
 mov d1,(4,sp)
 clr d1
 mov d1,(12,sp)
 mov (USCLK),d1
 mov d1,(8,sp)
1:
 mov PB_3R,d3
 cmp d3,d2
 bcc 2f
 mov d2,d3
2:
 mov d3,(20,sp)
 mov a2,d0
 mov d3,d1
 call hl_open,[d2,d3,a2,a3],28
 mov d0,(16,sp)
 cmp 0,a0
 bne 3f
 mov 1,d0
 mov d0,(12,sp)
 bra 7f
3:
 add -0x40000000,a0
 cmp 0,a3
 bne 5f
 mov PB_PAT,d0
4:
 mov d0,(a0)
 mov d0,(4,a0)
 mov d0,(8,a0)
 mov d0,(12,a0)
 add 16,a0
 add -16,d3
 bne 4b
 bra 6f
5:
 mov (a3),d0
 mov d0,(a0)
 mov (4,a3),d0
 mov d0,(4,a0)
 mov (8,a3),d0
 mov d0,(8,a0)
 mov (12,a3),d0
 mov d0,(12,a0)
 add 16,a3
 add 16,a0
 add -16,d3
 bne 5b
6:
 call FLUSH,[d2,d3],16
7:
 mov (16,sp),d0
 call UNLOCK,[d2],8
 mov (20,sp),d3
 add d3,a2
 sub d3,d2
 bne 1b
 mov (8,sp),d1
 mov (USCLK),d0
 sub d0,d1
 and 0x7fffffff,d1
 mov (4,sp),d0
 mov (12,sp),a0
 call pb_end,[d2,d3],12
 ret [d2,d3,a2,a3],48

/* pb_cmp: `call pb_cmp,[d2,d3,a2,a3],24`: d0 a bus address, PB_3R bytes there against the staging area, both uncached
 * -> d0 = words that differ (all when it is not mapped). */
pb_cmp:
 mov PB_3R,d1
 call hl_open,[d2,d3,a2,a3],28
 mov d0,(4,sp)
 mov PB_3R / 4,d2
 mov d2,d3
 cmp 0,a0
 beq 3f
 clr d3
 mov PB_STG,a1
1:
 mov (a0),d0
 mov (a1),d1
 cmp d1,d0
 beq 2f
 inc d3
2:
 inc4 a0
 inc4 a1
 add -1,d2
 bne 1b
3:
 mov (4,sp),d0
 call UNLOCK,[d2],8
 mov d3,d0
 ret [d2,d3,a2,a3],24

/* pb_tile: `call pb_tile,[d2,d3,a2,a3],24`: d0 = the finished tile's bus address. Rows 768 .. 1535 equal rows 0 .. 767, so
 * the last copy puts back all that the steps before it overwrote. Not back at one of 256 places: tg_bad (no grain). */
pb_tile:
 mov d0,(pb_ptr + 8)
 mov d0,a2
 mov d0,a3
 add TG_HALF,a3                   /* a3 the lower half */
 mov PB_1R,d0
 mov 0,d1
 mov a3,a0
 mov a2,a1
 call pb_eng,[d2,d3,a2,a3],60
 mov PB_3R,d0
 mov 1,d1
 mov a3,a0
 mov a2,a1
 call pb_eng,[d2,d3,a2,a3],60
 mov PB_3R,d0
 mov 2,d1
 mov a3,a0
 mov 0,a1
 call pb_eng,[d2,d3,a2,a3],60
 mov PB_BND,d0
 mov 3,d1
 mov a3,a0
 mov 0,a1
 call pb_eng,[d2,d3,a2,a3],60
 mov PB_1R,d0
 mov 4,d1
 mov a3,a0
 mov 0,a1
 call pb_cpu,[d2,d3,a2,a3],48
 mov PB_3R,d0
 mov 5,d1
 mov a3,a0
 mov 0,a1
 call pb_cpu,[d2,d3,a2,a3],48
 mov TG_HALF,d0
 mov 6,d1
 mov a3,a0
 mov 0,a1
 call pb_cpu,[d2,d3,a2,a3],48
 mov TG_HALF,d0
 mov 7,d1
 mov a3,a0
 mov a2,a1
 call pb_eng,[d2,d3,a2,a3],60
 mov d0,(4,sp)
 mov 256,d2
1:
 mov a2,d0
 call pb_rd,[d2,d3],12
 mov d0,d3
 mov a3,d0
 call pb_rd,[d2,d3],12
 cmp d3,d0
 beq 2f
 mov 1,d0
 mov d0,(4,sp)
2:
 add TG_HALF / 256,a2
 add TG_HALF / 256,a3
 add -1,d2
 bne 1b
 mov (4,sp),d0
 cmp 0,d0
 beq 3f
 mov 1,d0
 movbu d0,(tg_bad)
3:
 ret [d2,d3,a2,a3],24

/* pb_sel: hl_sel's own call (xb_gs's HL_RUN), then the photo's steps. */
pb_sel:
 mov a0,(4,sp)
 call hl_sel,[d2,d3,a2,a3],124
 mov (4,sp),a0
 call pb_pic,[d2,d3,a2,a3],24
 ret [d2,d3,a2,a3],124

/* pb_pic: `call pb_pic,[d2,d3,a2,a3],24`: a0 = the buffer record. Three rows from the photo's middle to the staging area
 * and back. Only as hr_run takes a photo, and only while the work area is free. */
pb_pic:
 movhu (16,a0),d0
 cmp 0x0c02,d0
 bne 9f
 mov (4,a0),d0
 cmp 0,d0
 bne 9f
 mov (a0),d2
 mov d2,(pb_ptr)
 movhu (18,a0),d1
 add d1,d1
 mov d1,(pb_ptr + 4)
 movhu (22,a0),d0
 lsr 1,d0
 mul d1,d0
 cmp PB_3R,d0
 bcs 9f
 add d0,d2
 mov d2,a2                        /* a2 the middle row's bus address */
 mov hr_busy + 0x40000000,a0
 mov 1,d0
 bset d0,(a0)
 bne 9f
 call FLUSH,[d2,d3],16            /* no line of the staging area left in the cache */
 mov PB_1R,d0
 mov 8,d1
 mov PB_STG,a0
 mov a2,a1
 call pb_eng,[d2,d3,a2,a3],60
 mov PB_3R,d0
 mov 9,d1
 mov PB_STG,a0
 mov a2,a1
 call pb_eng,[d2,d3,a2,a3],60
 mov a2,d0
 call pb_cmp,[d2,d3,a2,a3],24
 cmp 0,d0
 bne 7f                           /* the staging area is not the photo's rows: nothing is written to the photo */
 mov PB_1R,d0
 mov 10,d1
 mov a2,a0
 mov PB_STG,a1
 call pb_eng,[d2,d3,a2,a3],60
 mov PB_3R,d0
 mov 11,d1
 mov a2,a0
 mov 0,a1
 call pb_eng,[d2,d3,a2,a3],60
 mov PB_3R,d0
 mov 12,d1
 mov a2,a0
 mov PB_STG,a1
 call pb_eng,[d2,d3,a2,a3],60
 mov a2,d0
 call pb_cmp,[d2,d3,a2,a3],24
 mov d0,d2
 mov PB_3R,d0                     /* the CPU's write of the same rows: also puts them back when the engine did not */
 mov 13,d1
 mov a2,a0
 mov HR_E6,a1
 call pb_cpu,[d2,d3,a2,a3],48
 cmp 0,d2
 beq 8f
7:
 mov (pb_cmpn),d0
 inc d0
 mov d0,(pb_cmpn)
8:
 mov (USCLK),d2                   /* slot 14: the CPU's read of three rows */
 mov a2,d0
 mov PB_3R,d1
 call hl_open,[d2,d3,a2,a3],28
 mov d0,d3
 cmp 0,a0
 beq 2f
 add -0x40000000,a0
 mov PB_3R / 16,d1
1:
 mov (a0),d0
 mov (4,a0),d0
 mov (8,a0),d0
 mov (12,a0),d0
 add 16,a0
 add -1,d1
 bne 1b
2:
 mov d3,(4,sp)
 call FLUSH,[d2,d3],16
 mov (4,sp),d0
 call UNLOCK,[d2],8
 mov (USCLK),d1
 sub d1,d2
 and 0x7fffffff,d2
 mov d2,d1
 mov 14,d0
 mov 0,a0
 call pb_end,[d2,d3],12
 mov hr_busy + 0x40000000,a0
 mov 1,d0
 bclr d0,(a0)
9:
 ret [d2,d3,a2,a3],24

/* pb_log: `call pb_log,[d2,d3,a2,a3],20`: the debug log's lines. */
pb_log:
 LGS pb_t1
 mov (pb_err),d0
 LGD
 LGS pb_t2
 mov (pb_cmpn),d0
 LGD
 LGS pb_t3
 mov (pb_ptr),d0
 call lg_h,[],0
 LGS lg_sp
 mov (pb_ptr + 4),d0
 LGD
 LGS lg_sp
 mov (pb_ptr + 8),d0
 call lg_h,[],0
 mov pb_r,a2
 clr d2
1:
 LGS pb_t4
 mov d2,d0
 LGD
 mov 4,d3
2:
 LGS lg_sp
 mov (a2),d0
 inc4 a2
 LGD
 add -1,d3
 bne 2b
 inc d2
 cmp PB_N,d2
 bcs 1b
 ret [d2,d3,a2,a3],20
pb_t1:
 .asciz "\r\nEngine probe: error "
pb_t2:
 .asciz ", rows put back by the CPU "
pb_t3:
 .asciz "; photo, row bytes, tile "
pb_t4:
 .asciz "\r\n  slot "                /* slot, last us, longest us, calls, bad */
 .balign 2
