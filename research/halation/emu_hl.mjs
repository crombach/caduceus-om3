// Runs the firmware's halation pass (hradius.s `hl_sel`) directly in om-emu on test frames, for the bit-exact check
// against research/halation/hr_model.py and the instruction counts (our script; emu_hr_check.py drives it).
//   OM_EMU_MODEL=E147 node emu_hl.mjs EMU_DIR MAIN.BIN CARD.omsd SPEC.json OUT.json
// SPEC: {hl_run, flush, lock, unlock, cases: [{name, in, out, W, H, pitch, level}]} (addresses as numbers; optional fn and
// frame: another pass with the same record and level, called `call fn,[d2,d3,a2,a3],frame`: research/border). Each case:
// the frame (raw 4:2:2, H x pitch bytes) is written to DRAM at FRAME (uncached view, so hl_open uses it directly, no
// bus window), a guard pattern after it, a buffer record {bus, 0, format 0x0c02, memHw, W, H}; then a stub
// `call hl_run,[d2,d3,a2,a3],124` runs single-stepped (no interrupts) until it returns. FLUSH (0x60070e69) polls a cache
// register forever in om-emu, so it is replaced by `ret [d2,d3],16` (it is camera-proven through xb_grain); FLUSH calls,
// LOCK calls and the most instructions run between a LOCK and its UNLOCK are counted. OUT: per case the steps,
// whether the callee-saved registers and sp came back, the guard, the counts, and (PROFILE=1) steps per pc.
// spec.cost (research/perf/photo_perf.py): each case's result also has cost {picRead, picWrite: bytes of the picture (the
// frame, or the case's pic [lo, hi)), heapRead, heapWrite: other uncached accesses, stack: accesses
// to the call's own stack, which is cached on the camera}.
// A case's engine 'works' / 'fails': the camera's copy (0x604b0d0b) and fill (0x604b0d41), which om-emu has no image
// processor for, replaced by a stand-in that does the work and returns 0, or does nothing and returns 1. Its result:
// o.engine {copy, fill: the bytes of each call, high: calls whose upper address
// words are not 0, locked: calls with LOCK held, which the camera must never see}.
const [EMU, IMAGE, CARD, SPEC, OUT] = process.argv.slice(2);
const fs = await import('node:fs');
const { createHash } = await import('node:crypto');
const zlib = await import('node:zlib');
const { expandImage } = await import(EMU + '/src/fw/expand.mjs');
const { loadBlock } = await import(EMU + '/bin/run.mjs');
const { Player } = await import(EMU + '/src/lab/player.mjs');
const { PLAYER_PARSER } = await import(EMU + '/scenarios/session_replay.mjs');
const { cardFromImage } = await import(EMU + '/src/lab/sdcard.mjs');
const { Debugger } = await import(EMU + '/src/debug/debugger.mjs');
const { S: CPU } = await import(EMU + '/src/core/cpu.mjs');   // the insn limit (the lab session's ~200 M would stop a 20 MP case)
let c0 = cardFromImage(new Uint8Array(fs.readFileSync(CARD)));
const card = { open: () => c0, save: (x) => { c0 = x; } };
const rom = expandImage(new Uint8Array(fs.readFileSync(IMAGE)));
const env = { rom, resBlock: loadBlock(), createHash, card,
  deflate: (b, l) => new Uint8Array(zlib.deflateSync(b, { level: l })), inflate: (b) => new Uint8Array(zlib.inflateSync(b)) };
const pl = new Player({ ...PLAYER_PARSER, no_browser: true, idle: 'off', a15: 'on', out: '<out>', no_wait_on_error: true, device: 'tft' },
  { ...env, wallClock: () => performance.now() / 1000 });
pl.open_session();
const s = pl.session, lab = s.lab;
s.idle_slice(lab.lab_time() + 1500e6);
const spec = JSON.parse(fs.readFileSync(SPEC, 'utf8'));
const dd = Debugger.attach(lab.sim, { lab });
const rd = (a, n) => lab.sim.read(a >>> 0, n);
const u32b = (v) => Uint8Array.from([v & 255, v >> 8 & 255, v >> 16 & 255, v >>> 24 & 255]);
const saved = dd.m.getRegs().slice();
const SP = ((saved[8] - 0x800) & ~3) >>> 0;
const STUB = 0xa7f00000, REC = STUB + 0x100, FRAME = 0xa8000000, GUARD = 0x1000;   // uncached DRAM, unused in om-emu
// (checked: every byte there reads 0 before a case; 0xb2000000 and up are not DRAM in om-emu's E147)
dd.write(spec.flush, Uint8Array.from([0xdf, 0xc0, 0x10]));                       // ret [d2,d3],16
const stub = (fn, frm) => dd.write(STUB, Uint8Array.from([0xdd, ...u32b((fn - STUB) | 0), 0xf0, frm, 0xcb, 0xcb]));   // call hl_run,[d2,d3,a2,a3],124 (or fn, frame)
const RET = STUB + 7;
// A case's second {at, d0, in, out, W, H, pitch, level}: the first time the case's call reaches `at` with that d0, a second
// photo's hl_sel (spec.hl_run) runs on its own frame and stack, as from another task. When it sleeps (spec.sleep), the
// first goes on to its end and then the second does. Its result: o.second {done, steps, sleeps}.
// spec.sleep: a `call sdl_dly_tsk` (7 bytes, its start time in d2). om-emu has no other task to run then, so the call
// is left out and d2 moves by the case's sleepUs, as if that time passed.
const STUB2 = STUB + 0x40, REC2 = STUB + 0x140, FRAME2 = 0xa9000000, SP2 = SP - 0x1000;
const record = (bus, c) => { const r = new Uint8Array(24); r.set(u32b(bus), 0);
  r.set([0x02, 0x0c, (c.pitch >> 1) & 255, c.pitch >> 9, c.W & 255, c.W >> 8, c.H & 255, c.H >> 8], 16); return r; };
function slept(us) {
  const r = dd.m.getRegs().slice();
  r[2] = (r[2] + us) | 0; r[9] = (r[9] >>> 0) + 7; r[0] = r[1] = r[4] = r[5] = 0x5a5a5a5a;   // the scratch registers are lost
  dd.m.setRegs(r);
}
function secondPhoto(c, max, us) {
  const back = dd.m.getRegs().slice(), frame = new Uint8Array(fs.readFileSync(c.in)), was = rd(FRAME2, frame.length);
  dd.write(FRAME2, frame); dd.write(REC2, record(FRAME2, c));
  dd.write(STUB2, Uint8Array.from([0xdd, ...u32b((spec.hl_run - STUB2) | 0), 0xf0, 124, 0xcb, 0xcb]));
  const r = back.slice(); r[0] = c.level; r[4] = REC2; r[5] = c.a1 ?? 0; r[8] = SP2; r[9] = STUB2; dd.m.setRegs(r);
  let k = 0, sleeps = 0, waiting = null;
  const run = (firstDone) => {
    for (; k < max; k++) {
      const pc = dd.m.getRegs()[9] >>> 0;
      if (pc === STUB2 + 7) break;
      if (pc === spec.sleep) {
        sleeps++;
        if (!firstDone) { waiting = dd.m.getRegs().slice(); return; }
        slept(us);
      }
      dd.m.step();
    }
    waiting = null;
    fs.writeFileSync(c.out, rd(FRAME2, frame.length)); dd.write(FRAME2, was);
  };
  run(false); dd.m.setRegs(back);
  return () => {
    if (waiting) { const end = dd.m.getRegs().slice(); dd.m.setRegs(waiting); run(true); dd.m.setRegs(end); }
    return { done: k < max, steps: k, sleeps };
  };
}
// speed-1 (2026-11-19): with spec.malloc / spec.free, every block malloc hands out during the case (its a0 at the
// return) must be given back to free exactly once (hl_run's grids come from hl_ga / hl_gf: aligned, through the cached
// alias, malloc's own pointer kept before each)
const ENG_CP = 0x604b0d0b, ENG_FL = 0x604b0d41;
const ENG_RET = { [ENG_CP]: [0xdf, 0xa0, 0x40], [ENG_FL]: [0xdf, 0xf0, 0x88] };    // ret [d2,a2],64 / ret [d2,d3,a2,a3],136
function engineCall(pc, r, works, log) {
  const n = r[0] >>> 0, to = r[4] >>> 0;
  if (works && pc === ENG_CP) dd.write(to, rd(lab.sim.u32(((r[8] >>> 0) + 68) >>> 0) >>> 0, n));
  else if (works) dd.write(to, new Uint8Array(n).map((_, i) => r[1] >>> (8 * (i & 3)) & 255));
  if (r[5] || (pc === ENG_CP && lab.sim.u32(((r[8] >>> 0) + 72) >>> 0))) log.high++;
  log[pc === ENG_CP ? 'copy' : 'fill'].push(n);
}
const limit0 = CPU.limit; CPU.limit = 0;   // no insn limit while the cases run (restored after)
const out = [];
for (const cs of spec.cases) {
  stub(cs.fn ?? spec.fn ?? spec.hl_run, cs.frame ?? spec.frame ?? 124);
  const frame = new Uint8Array(fs.readFileSync(cs.in));
  if (frame.length !== cs.H * cs.pitch) throw new Error(`${cs.name}: frame is ${frame.length} bytes, not H x pitch`);
  const guard = new Uint8Array(GUARD).map((_, i) => (i * 37 + 11) & 255);
  const before = rd(FRAME, frame.length + GUARD);
  if (before.some((x) => x !== 0)) throw new Error(`${cs.name}: DRAM at ${FRAME.toString(16)} is in use`);
  dd.write(FRAME, frame); dd.write(FRAME + frame.length, guard);
  dd.write(REC, record(FRAME, cs));
  const pokes = (cs.pokes || []).map(([a, hex]) => [a, rd(a, hex.length / 2)]);   // crop round 7: e.g. Image Aspect
  for (const [a, hex] of cs.pokes || []) dd.write(a, Uint8Array.from(Buffer.from(hex, 'hex')));
  const engine = cs.engine ? { copy: [], fill: [], high: 0, locked: 0 } : null;
  if (engine) for (const [a, ret] of Object.entries(ENG_RET)) {
    const code = [0x80, cs.engine === 'works' ? 0 : 1, ...ret];                     // mov 0 or 1,d0; ret
    pokes.push([Number(a), rd(Number(a), code.length)]); dd.write(Number(a), Uint8Array.from(code));
  }
  const r = saved.slice(); r[14] = 0;
  r[0] = cs.level; r[1] = cs.d1 ?? 0x11111111; r[2] = 0x22222222; r[3] = 0x33333333; r[4] = REC; r[5] = cs.a1 ?? 0;   // a1: the photo's job, 0 none
  r[6] = 0x66666666; r[7] = 0x77777777; r[8] = SP; r[9] = STUB; r[11] = 0x12345678;
  dd.m.setRegs(r);
  const mrets = new Map(), got = [], freed = [];
  const prof = process.env.PROFILE ? new Map() : null;
  const max = cs.max || 2e9;
  const cost = spec.cost ? { picRead: 0, picWrite: 0, heapRead: 0, heapWrite: 0, stack: 0 } : null;
  if (cost) {
    const [lo, hi] = cs.pic ?? [FRAME, FRAME + frame.length];
    const watch = [{ id: 0, lo, hi, kind: 3, stop: false }];
    if (lo < 0xa0000000 || lo >= 0xc0000000) watch.push({ id: 1, lo: 0xa0000000, hi: 0xc0000000, kind: 3, stop: false });
    else watch.push({ id: 1, lo: 0xa0000000, hi: lo, kind: 3, stop: false }, { id: 2, lo: hi, hi: 0xc0000000, kind: 3, stop: false });
    dd.m.setWatchpoints(watch, { onLog: (w) => {
      const read = w.dir === 'r';
      if (w.addr >= lo && w.addr < hi) cost[read ? 'picRead' : 'picWrite'] += w.size;
      else if (w.addr < SP - 0x1000 || w.addr >= SP + 0x100) cost[read ? 'heapRead' : 'heapWrite']++;
      else cost.stack++;
    } });
  }
  let second = null;
  let n = 0, sleeps = 0, flushes = 0, locks = 0, inLock = -1, maxLock = 0, lockSum = 0, lockAt = 0;
  for (;;) {
    const pc = dd.m.getRegs()[9] >>> 0;
    if (pc === RET || n >= max) break;
    if (cs.second && !second && pc === cs.second.at && dd.m.getRegs()[0] === cs.second.d0) second = secondPhoto(cs.second, max, cs.sleepUs ?? 1000);
    if (pc === spec.sleep) { slept(cs.sleepUs ?? 1000); sleeps++; continue; }
    if (spec.malloc) {
      if (pc === spec.malloc) { const ra = lab.sim.u32(((dd.m.getRegs()[8] >>> 0) + 4) >>> 0) >>> 0; mrets.set(ra, (mrets.get(ra) || 0) + 1); }
      else if (pc === spec.free) freed.push(dd.m.getRegs()[4] >>> 0);
      else if (mrets.has(pc)) { got.push(dd.m.getRegs()[4] >>> 0); const k = mrets.get(pc) - 1; if (k) mrets.set(pc, k); else mrets.delete(pc); }
    }
    if (engine && (pc === ENG_CP || pc === ENG_FL)) {
      engineCall(pc, dd.m.getRegs(), cs.engine === 'works', engine);
      if (inLock >= 0) engine.locked++;
    }
    if (pc === spec.flush) flushes++;
    else if (pc === spec.lock) { locks++; inLock = n; }
    else if (pc === spec.unlock && inLock >= 0) { const k = n - inLock; lockSum += k; if (k > maxLock) { maxLock = k; lockAt = locks; } inLock = -1; }
    if (prof) prof.set(pc, (prof.get(pc) || 0) + 1);
    dd.m.step(); n++;
    if ((n & 0xfffff) === 0 && (dd.m.lastStop()?.kind ?? 'break') !== 'break') break;   // a fault: reported as not done
  }
  if (cost) dd.m.setWatchpoints([]);
  if (second) second = second();
  const g = dd.m.getRegs();
  const o = { name: cs.name, steps: n, sleeps, done: (g[9] >>> 0) === RET, flushes, locks, maxLock, maxLockAt: lockAt, lockSum,
    heap: spec.malloc ? { got, freed, same: got.length === freed.length && [...got].sort().join() === [...freed].sort().join() } : null,
    regsBack: g[2] === 0x22222222 && g[3] === 0x33333333 && g[6] === 0x66666666 && g[7] === 0x77777777 && (g[8] >>> 0) === SP,
    guard: Buffer.from(rd(FRAME + frame.length, GUARD)).equals(Buffer.from(guard)) };
  fs.writeFileSync(cs.out, rd(FRAME, frame.length));
  if (cost) o.cost = cost;
  if (engine) o.engine = engine;
  if (cs.second) o.second = second;
  if (prof) o.profile = Object.fromEntries([...prof].map(([k, v]) => [k.toString(16), v]));
  dd.write(FRAME, before);
  for (const [a, old] of pokes) dd.write(a, old);
  out.push(o);
  console.log(JSON.stringify({ ...o, profile: undefined }));
}
dd.m.setRegs(saved); CPU.limit = limit0;
fs.writeFileSync(OUT, JSON.stringify(out));
