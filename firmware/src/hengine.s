/* Halation Radius, pass C through the image processor (#217): a band's rows go to the work area three at a time
 * (HR_E6 .. hr_row's context, free in pass C), hr_row draws the glow there, and they go back. No lock is held.
 * Test build: every other photo takes this way, and pc_t holds where each way's time goes (debug log). */
 .section .ext15,"ax"
 .set HR_STGN, 32192              /* bytes of rows the staging area holds: 32 KB less hr_row's context */
 .set HR_STG, HR_E6 + 0x40000000  /* its uncached alias, which is its bus address */

 .macro PCT v, k                  /* the time since pc_ts -> way \v's part \k (uses d0, d1) */
 mov (USCLK),d0
 mov (pc_ts),d1
 mov d0,(pc_ts)
 sub d0,d1
 and 0x7fffffff,d1
 mov (pc_t + 48 * \v + 4 * \k),d0
 add d1,d0
 mov d0,(pc_t + 48 * \v + 4 * \k)
 .endm
 .macro PCG v                     /* a group: a2 = hr_run's frame, d1 = its rows (uses d0, d1, a0) */
 mov (pc_t + 48 * \v + 20),d0
 inc d0
 mov d0,(pc_t + 48 * \v + 20)
 mov (pc_t + 48 * \v + 24),d0
 add d1,d0
 mov d0,(pc_t + 48 * \v + 24)
 mov (88,a2),d0
 mul d0,d1
 lsr 10,d1
 mov (pc_t + 48 * \v + 28),d0
 add d1,d0
 mov d0,(pc_t + 48 * \v + 28)
 .endm

/* hr_eg: `call hr_eg,[d2,d3,a2,a3],52`, a0 = hr_run's frame with the band's list made, no lock held -> d0 = 0 the band is
 * drawn, 1 not from row (52) on (the CPU's way does it). A copy back that fails is done by the CPU.
 * Locals: (4) (8) the copy's source, (12) this turn's rows, (16) rows left in it, (20) its bus address, (24) its bytes,
 * (28) rows a turn. */
hr_eg:
 mov a0,a2
 mov (20,a2),d1
 mov HR_STGN,d0
 call hl_div,[d2,d3,a2,a3],20
 mov d0,(28,sp)
 cmp 0,d0
 beq 8f
 clr d0
 mov d0,(8,sp)
 mov (USCLK),d0
 mov d0,(pc_ts)
 call FLUSH,[d2,d3],16            /* no line of the staging area left in the cache */
 PCT 1, 2
1:
 mov (92,a2),d1
 mov (52,a2),d0
 sub d0,d1
 mov (28,sp),d0
 cmp d0,d1
 bcc 2f
 mov d1,d0
2:
 mov d0,(12,sp)
 mov d0,(16,sp)
 mov d0,d1
 PCG 1
 mov (20,a2),d1
 mov (12,sp),d0
 add -1,d0
 mul d1,d0
 mov (28,a2),d2
 asl2 d2
 add d2,d0
 mov d0,(24,sp)
 mov (52,a2),d2
 mul d1,d2
 mov (24,a2),d1
 add d1,d2
 mov d2,(20,sp)
 mov d2,(4,sp)
 mov HR_STG,a0
 mov 0,a1
 call ENG_CP,[d2,a2],64
 exthu d0
 cmp 0,d0
 bne 8f
 PCT 1, 0
 mov HR_E6,a3
3:
 clr d2                           /* wy x 4, as hr_run */
 mov (84,a2),d0
 cmp 0,d0
 beq 4f
 mov (52,a2),d2
 add -8,d2
 and 15,d2
 asl2 d2
4:
 mov a3,a0
 mov a2,a1
 call hr_row,[d2,d3,a2,a3],72
 mov (20,a2),d0
 add d0,a3
 mov (52,a2),d0
 inc d0
 mov d0,(52,a2)
 mov (16,sp),d0
 add -1,d0
 mov d0,(16,sp)
 bne 3b
 PCT 1, 1
 call FLUSH,[d2,d3],16
 PCT 1, 2
 mov HR_STG,d0
 mov d0,(4,sp)
 mov (24,sp),d0
 mov (20,sp),a0
 mov 0,a1
 call ENG_CP,[d2,a2],64
 exthu d0
 cmp 0,d0
 beq 5f
 mov a2,a0
 mov (20,sp),d0
 mov (12,sp),d1
 call hr_cb,[d2,d3,a2,a3],36
5:
 PCT 1, 3
 call hl_yld,[d2,d3,a2,a3],20
 PCT 1, 4
 mov (52,a2),d0
 mov (92,a2),d1
 cmp d1,d0
 bcc 7f
 jmp 1b
7:
 clr d0
 bra 9f
8:
 mov 1,d0
9:
 ret [d2,d3,a2,a3],52

/* hr_cb: `call hr_cb,[d2,d3,a2,a3],36`, a0 = hr_run's frame, d0 = bus address, d1 = rows: the staging area's rows to the
 * photo by the CPU, a row a lock. A row across the window's edge stays as it is. Locals: (4) token, (8) rows left, (12) bus. */
hr_cb:
 mov a0,a2
 mov d0,(12,sp)
 mov d1,(8,sp)
 mov HR_STG,a3
1:
 mov (12,sp),d0
 mov (28,a2),d1
 asl2 d1
 call hl_open,[d2,d3,a2,a3],28
 mov d0,(4,sp)
 cmp 0,a0
 beq 3f
 mov a3,a1
 mov (28,a2),d1
2:
 mov (a1),d0
 mov d0,(a0)
 inc4 a1
 inc4 a0
 add -1,d1
 bne 2b
3:
 mov (4,sp),d0
 call UNLOCK,[d2],8
 mov (20,a2),d1
 add d1,a3
 mov (12,sp),d0
 add d1,d0
 mov d0,(12,sp)
 mov (8,sp),d0
 add -1,d0
 mov d0,(8,sp)
 bne 1b
 ret [d2,d3,a2,a3],36

pc_log:                           /* `call pc_log,[d2,d3,a2,a3],20` */
 mov pc_t,a2
 mov 2,d2
1:
 LGS pc_s
 mov 9,d3
2:
 LGS lg_sp
 mov (a2),d0
 inc4 a2
 LGD
 add -1,d3
 bne 2b
 add 12,a2
 add -1,d2
 bne 1b
 ret [d2,d3,a2,a3],20
pc_s:
 .asciz "\r\nGlow rows: "         /* CPU's way, then the engine's: us in open / copy in, rows, FLUSH, unlock / copy out, pauses; groups, rows, work, photos */
 .balign 4
pc_t:
 .space 96
pc_ts:
 .long 0
pc_n:                             /* photos that drew a glow; pc_w: 0 by turns, 1 CPU, 2 engine (checks) */
 .long 0
pc_w:
 .long 0
