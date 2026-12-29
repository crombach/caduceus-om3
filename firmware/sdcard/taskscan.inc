/* Diagnostic only (v41.s with TASKLOG, build_sd.py --tasklog; tasklog.inc = TL_* from tasklog.py): which tasks stand
 * inside a function the switch-over changes, and which CPU runs each of our hooks -> OM3MOD/SDTASKS.TXT, with DEBUG.TXT.
 * It only reads the camera's memory and decides nothing: the switch-over goes on as without it.
 *
 * ks_scan runs from cached memory (K_SC, position independent). Task blocks: k_gidle's notes in v41.s, +16 the id. */
 .set K_SC, K_SLED + K_SLEDLEN     /* the routine and its table; below, uncached: what it found */
 .set K_SCO, K_SC + UNC + 0x1000
 .set KS_CODE, 768                 /* its code's room, then the table */
 .set KS_LEN, KS_CODE + 8 * TL_N
 .set SO_TASKS, 0                  /* the last scan: tasks, stack words, words that hit, tasks per CPU x 4 */
 .set SO_WORDS, 4
 .set SO_HITS, 8
 .set SO_CPU, 12
 .set SO_N, 28                     /* all scans: different hits kept: {CPU << 16 | task, word} x TL_HMAX */
 .set SO_HIT, 32
 .set TL_HMAX, 12
 .set SO_LEN, SO_HIT + 8 * TL_HMAX
 .set TL_IDS, 200                  /* task ids looked at per CPU (CPU 0 has about 160) */
 .set TL_STKMAX, 0x10000
 .set TL_PERIOD, 60000             /* after the first 30 s: new hooks written this often (ms), TL_ROUNDS times */
 .set TL_ROUNDS, 5
 .set RAM, 0x60000000              /* the camera's RAM, cached; + UNC uncached */
 .set RAM_LEN, 0x04000000
 .set KRAM, 0x97f00000             /* the kernel's own memory */
 .set KRAM_LEN, 0x1000

/* a pointer in \reg: 4-aligned and in RAM or the kernel's memory, else to \bad; another CPU's cached one -> the
 * uncached view. (0,sp) = the CPU. Uses d1 */
 .macro PTR reg, bad
 mov \reg,d1
 and 3,d1
 bne \bad
 mov \reg,d1
 add -KRAM,d1
 cmp KRAM_LEN,d1
 bcs 98f
 mov \reg,d1
 add -(RAM + UNC),d1
 cmp RAM_LEN,d1
 bcs 98f
 mov \reg,d1
 add -RAM,d1
 cmp RAM_LEN,d1
 bcc \bad
 mov (0,sp),d1
 cmp 0,d1
 beq 98f
 add UNC,\reg
98:
 .endm

/* ks_scan: `calls`, locked: every task that is neither running nor dormant, each word from its saved stack pointer to
 * its stack's end against the table. A waiting task goes on only at return addresses, so its word counts only just after
 * a call; one stopped by an interrupt can go on anywhere, so all its words count. Locals: 0 the CPU, 4 its task array,
 * 8 the task id, 12 the task's state. */
 .balign 4
ks_scan:
 movm [d2,d3,a2,a3],(sp)
 add -16,sp
 mov K_SCO,a0
 mov SO_N / 4,d1
 clr d0
1:
 mov d0,(a0)
 add 4,a0
 add -1,d1
 bne 1b
 mov d0,(0,sp)
ks_cpu:
 mov (0,sp),d0
 asl2 d0
 mov KCBS,a0
 mov (d0,a0),d0
 PTR d0, ks_ncpu
 mov d0,a0
 mov (204,a0),d0
 PTR d0, ks_ncpu
 mov d0,(4,sp)
 clr d0
 mov d0,(8,sp)
ks_task:
 mov (8,sp),d0
 cmp TL_IDS,d0
 bcc ks_ncpu
 mov d0,d1
 inc d1
 mov d1,(8,sp)
 asl2 d0
 mov (4,sp),a0
 mov (d0,a0),d0
 PTR d0, ks_task
 mov d0,a2
 movhu (16,a2),d0
 mov (8,sp),d1
 cmp d1,d0
 bne ks_task
 movhu (12,a2),d0
 cmp 1,d0                          /* 0 none, 1 running (this task), 0x10 dormant */
 bls ks_task
 cmp 0x10,d0
 beq ks_task
 mov d0,(12,sp)
 mov (84,a2),d3
 cmp TL_STKMAX,d3
 bhi ks_task
 mov (88,a2),d2
 add d2,d3                         /* d2..d3 its stack */
 mov (24,a2),d0
 cmp d2,d0
 bcs ks_task
 cmp d3,d0
 bcc ks_task
 sub d0,d3
 lsr 2,d3
 beq ks_task
 PTR d0, ks_task
 mov d0,a3
 mov d3,a2                         /* a2 = words left */
 mov K_SCO,a0
 mov (SO_WORDS,a0),d0
 add d3,d0
 mov d0,(SO_WORDS,a0)
 mov (SO_TASKS,a0),d0
 inc d0
 mov d0,(SO_TASKS,a0)
 mov (0,sp),d1
 asl2 d1
 add d1,a0
 mov (SO_CPU,a0),d0
 inc d0
 mov d0,(SO_CPU,a0)
ks_word:
 mov (a3),d0
 add 4,a3
 cmp TL_LO,d0
 bcs ks_nword
 cmp TL_HI,d0
 bcc ks_nword
 clr d2                            /* the first range that begins above d0 */
 mov TL_N,d3
1:
 cmp d3,d2
 bcc 3f
 mov d2,d1
 add d3,d1
 lsr 1,d1
 mov d1,a1
 asl 3,d1
 mov d1,a0
 add K_SC + KS_CODE,a0
 mov (a0),d1
 cmp d1,d0
 bcs 2f
 mov a1,d2
 inc d2
 bra 1b
2:
 mov a1,d3
 bra 1b
3:
 cmp 0,d2
 beq ks_nword
 asl 3,d2
 mov d2,a0
 add K_SC + KS_CODE - 4,a0
 mov (a0),d1
 cmp d1,d0
 bcc ks_nword
 mov (12,sp),d1
 cmp 4,d1
 bne ks_hit
 mov d0,a0                         /* waiting: is there a call before it? */
 movbu (-7,a0),d1
 cmp 0xdd,d1                       /* call d32 */
 beq ks_hit
 movbu (-5,a0),d1
 cmp 0xcd,d1                       /* call d16 */
 beq ks_hit
 movbu (-6,a0),d1
 movbu (-5,a0),d2
 asl 8,d1
 or d2,d1
 cmp 0xfcff,d1                     /* calls d32 */
 beq ks_hit
 movbu (-4,a0),d1
 movbu (-3,a0),d2
 asl 8,d1
 or d2,d1
 cmp 0xfaff,d1                     /* calls d16 */
 beq ks_hit
 movbu (-2,a0),d1
 movbu (-1,a0),d2
 asl 8,d1
 or d2,d1
 and 0xfffc,d1
 cmp 0xf0f0,d1                     /* calls (An) */
 bne ks_nword
ks_hit:
 mov K_SCO,a0                      /* a hit: counted, kept once */
 mov (SO_HITS,a0),d1
 inc d1
 mov d1,(SO_HITS,a0)
 mov (0,sp),d1
 asl 16,d1
 mov (8,sp),d2
 or d1,d2                          /* d2 = CPU, task */
 mov (SO_N,a0),d3
 mov a0,a1
 add SO_HIT,a1
4:
 cmp 0,d3
 beq 6f
 mov (a1),d1
 cmp d2,d1
 bne 5f
 mov (4,a1),d1
 cmp d0,d1
 beq ks_nword
5:
 add 8,a1
 add -1,d3
 bra 4b
6:
 mov (SO_N,a0),d1
 cmp TL_HMAX,d1
 bcc ks_nword
 inc d1
 mov d1,(SO_N,a0)
 mov d2,(a1)
 mov d0,(4,a1)
ks_nword:
 add -1,a2
 cmp 0,a2
 bne ks_word
 jmp ks_task
ks_ncpu:
 mov (0,sp),d0
 inc d0
 mov d0,(0,sp)
 cmp 4,d0
 bcs ks_cpu
 add 16,sp
 movm (sp),[d2,d3,a2,a3]
 rets
 .space KS_CODE - (. - ks_scan)
 TL_RANGES
 .if KS_LEN > 0x1000
 .error "ks_scan runs into K_SCO"
 .endif

/* k_tlinit: `call k_tlinit,[d2,d3,a2,a3],24`: ks_scan and its table into place, nothing found yet */
k_tlinit:
 mov ks_scan,a0
 mov K_SC + UNC,a1
 mov KS_LEN / 4,d1
1:
 mov (a0),d0
 mov d0,(a1)
 add 4,a0
 add 4,a1
 add -1,d1
 bne 1b
 mov K_SCO,a0
 mov SO_LEN / 4,d1
 clr d0
2:
 mov d0,(a0)
 add 4,a0
 add -1,d1
 bne 2b
 ret [d2,d3,a2,a3],24

/* k_tlscan: `call k_tlscan,[d2,d3,a2,a3],24`: one scan under its own short lock, timed; the first one's numbers kept */
k_tlscan:
 clr d0
 call LOCK,[d2],8
 mov d0,(4,sp)
 NOW d2
 mov K_SC,a1
 calls (a1)
 NOW d3
 sub d2,d3
 mov (4,sp),d0
 call UNLOCK,[d2],8
 mov (k_tlmax),d0
 cmp d3,d0
 bcc 1f
 mov d3,(k_tlmax)
1:
 mov K_SCO,a2
 mov (SO_HITS,a2),d0
 mov d0,(k_tllast)
 cmp 0,d0
 beq 2f
 mov (k_tlbad),d1
 inc d1
 mov d1,(k_tlbad)
2:
 mov (k_tlnum),d0
 inc d0
 mov d0,(k_tlnum)
 cmp 1,d0
 bne 9f
 mov d3,(k_tlus)
 mov k_tl1,a1
 mov SO_N / 4,d1
3:
 mov (a2),d0
 mov d0,(a1)
 add 4,a2
 add 4,a1
 add -1,d1
 bne 3b
9:
 ret [d2,d3,a2,a3],24

/* k_tlmask: `call k_tlmask,[d2],8`: a0 = a hook's slot (four bytes, one per CPU, then its address) -> d0 = CPUs */
k_tlmask:
 mov (a0),d1
 clr d0
 btst 1,d1
 beq 1f
 or 1,d0
1:
 btst 0x100,d1
 beq 2f
 or 2,d0
2:
 btst 0x10000,d1
 beq 3f
 or 4,d0
3:
 btst 0x1000000,d1
 beq 4f
 or 8,d0
4:
 ret [d2],8

/* k_tllog: `call k_tllog,[d2,d3,a2,a3],24`: the first time the scans' line; each time the hooks whose CPUs changed since
 * the last, " ADDRESS=MASK" (bit n: CPU n). Nothing new, no DEBUG.TXT, or the shutter button held: nothing written. */
k_tllog:
 mov (k_dbg),d0
 cmp 0,d0
 beq k_tl9
 mov (k_tldone),d0
 cmp 0,d0
 beq 2f
 mov TL_SLOTS,a2                   /* anything new? */
 mov k_tlseen,a3
 mov TL_NH,d3
1:
 mov a2,a0
 call k_tlmask,[d2],8
 movbu (a3),d1
 cmp d1,d0
 bne 2f
 add 8,a2
 inc a3
 add -1,d3
 bne 1b
k_tl9:
 jmp k_tlret
2:
 call k_quiet,[d2,d3,a2,a3],24
 cmp 0,d0
 bne k_tl9
 mov k_ptsk,d0
 mov d0,(k_path)
 clr d0
 mov d0,(k_fsz)
 mov 3,d2                          /* as k_logstart: three tries at the old text */
3:
 call k_rdlog,[d2,d3,a2,a3],24
 mov (k_rok),d0
 cmp 0,d0
 bne 4f
 add -1,d2
 beq 4f
 mov 1000,d0
 call sdl_dly_tsk,[d2,a2,a3],16
 bra 3b
4:
 call k_begin,[],4
 mov (k_tldone),d0
 cmp 0,d0
 beq 41f
 jmp 7f
41:
 mov 1,d0
 mov d0,(k_tldone)
 S k_t_1
 S k_hdr + 36
 S k_t_0
 mov (BC + 4),d0
 D
 S k_t_2
 mov (k_tlnum),d0
 D
 S k_t_3
 mov (k_tlbad),d0
 D
 S k_t_4
 mov (k_tllast),d0
 D
 S k_t_5
 mov (k_tl1 + SO_TASKS),d0
 D
 S k_t_6
 mov k_tl1 + SO_CPU,a3
 mov 4,d3
5:
 S k_t_sp
 mov (a3),d0
 D
 add 4,a3
 add -1,d3
 bne 5b
 S k_t_7
 mov (k_tl1 + SO_WORDS),d0
 D
 S k_t_8
 mov (k_tlus),d0
 D
 S k_t_9
 mov (k_tlmax),d0
 D
 S k_t_10
 mov (K_SCO + SO_N),d3
 mov K_SCO + SO_HIT,a3
6:
 cmp 0,d3
 beq 7f
 S k_t_11
 mov (a3),d0
 lsr 16,d0
 D
 S k_t_12
 movhu (a3),d0
 D
 S k_t_13
 mov (4,a3),d0
 call k_x8,[d2,d3,a2],24
 S k_eol
 add 8,a3
 add -1,d3
 bra 6b
7:
 S k_t_14
 NOW d0
 call k_ms,[d2,d3,a2],32
 S k_t_15
 mov TL_SLOTS,a2
 mov k_tlseen,a3
 mov TL_NH,d3
8:
 mov a2,a0
 call k_tlmask,[d2],8
 movbu (a3),d1
 cmp d1,d0
 beq 81f
 movbu d0,(a3)
 mov d0,(4,sp)
 S k_t_sp
 mov (4,a2),d0
 call k_x8,[d2,d3,a2],24
 S k_t_eq
 mov (4,sp),d0
 D
81:
 add 8,a2
 inc a3
 add -1,d3
 bne 8b
 S k_eol
 call k_end,[],4
 call k_wlog,[d2,d3,a2,a3],24
k_tlret:
 ret [d2,d3,a2,a3],24

 .balign 4
k_path:                            /* the log k_rdlog / k_wlog use */
 .long k_plog
k_tlnum:                           /* scans, those with a hit, the last one's hits, the first's and the longest's us */
 .long 0
k_tlbad:
 .long 0
k_tllast:
 .long 0
k_tlus:
 .long 0
k_tlmax:
 .long 0
k_tldone:
 .long 0
k_tl1:                             /* the first scan's numbers */
 .space SO_N
k_tlseen:                          /* each hook's CPUs as last written */
 .space TL_NH
k_ptsk:
 .asciz "C:\\OM3MOD\\SDTASKS.TXT"
k_t_1:
 .asciz "Caduceus SD tasks "
k_t_0:
 .asciz ", start "
k_t_2:
 .asciz ": scans "
k_t_3:
 .asciz ", with a hit "
k_t_4:
 .asciz ", hits in the last "
k_t_5:
 .asciz "; first scan: "
k_t_6:
 .asciz " tasks (by CPU"
k_t_7:
 .asciz "), "
k_t_8:
 .asciz " words, "
k_t_9:
 .asciz " us; longest "
k_t_10:
 .asciz " us\r\n"
k_t_11:
 .asciz "  hit: CPU "
k_t_12:
 .asciz " task "
k_t_13:
 .asciz " at "
k_t_14:
 .asciz "  hooks run by "
k_t_15:
 .asciz " ms (address=CPU mask):"
k_t_sp:
 .asciz " "
k_t_eq:
 .asciz "="
 .balign 4
