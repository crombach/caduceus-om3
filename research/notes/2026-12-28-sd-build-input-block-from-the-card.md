---
date: 2026-12-28
status: analysis
areas: [start-up, buttons-dials, stock-reuse]
branch: feature/sd-boot-hold
issues: [223]
---

## SD card build: block the buttons from the card while Caduceus loads (research, nothing built)

**Result:** possible without flash changes or code patches, because the stock firmware already keeps a list of button
events to drop. But it starts only when `CORE.BIN` runs, so it misses most of a slow start.

### The stock list (firmware 1.1, read from the code, not run)
- Every button, switch and dial event is posted through 0x600460ff, which asks 0x604160a8 (d0 = event) for each one.
  That returns 0, and the event is dropped, when the event is in the table at 0xa31f1ccc: 75 entries of
  {u32 event, u32 state}, ended by event 0. The state (65535 = any) counts only for switches, 0x0202xxxx.
- 0x6041602b `[d2,d3,a2,a3],24` (d0 = count, a0 = list) replaces the whole table. Count 0 empties it.
- Users: the camera app's `cancelKeyEvent` (call at 0x60b9c3bb) and `resetKeyEvent` (0x60b9c3f1, call at 0x60b9c40f),
  and the event set-up at start-up (0x602ee42f), which empties it.
- Presses (0x0200xxxx), releases (0x0201xxxx) and switches are separate events. So presses can be dropped while
  releases and the power switch still get through.
- Not covered: touch, which takes another path (from om-emu's input document for the OM-1, not checked here), and code
  that reads a button's state directly through 0x601780e5. Which of the shutter's code does that is not traced.

### How a block would work
1. `CORE.BIN` starts. OK held (0x601780e5, key 4): no block, so a firmware update from the same card is left alone.
2. Under the lock: keep the stock list, then set it to the stock entries plus every press.
3. Load `CADUCEUS.BIN` and switch over.
4. On success, failure or a time limit: put the kept list back, only if the table is still ours. The camera app may
   have set its own list since.

If the camera app replaces the list during the load, the block ends early and the buttons work as today.
OK can be blocked too when it is not held at the start: a press of OK right after power-on is what restarted the camera
in #216.

### How much of the load it covers (camera logs)
50 different starts in saved `SDLOAD.TXT` logs of one camera (v0.41.1 to v0.42-beta). Medians, ms after power-on:

| `CORE.BIN` opened | Starts | Loader hook | `CORE.BIN` open | Caduceus in | Blocked |
|---|---|---|---|---|---|
| at the first try | 42 | 966 | 1021 | 1591 | 480 |
| at the second try | 8 | 511 | 2674 | 2881 | 211 |

- Live view is up about 0.2 s before the hook ([timeline probe](2026-12-20-sd-card-build-the-crop-at-the-first-frame.md)
  and its branch `feature/sd-load-wait`, another camera).
- So a first-try start leaves about 0.25 s open and blocks about 0.5 s. A second-try start leaves about 2.4 s open and
  blocks about 0.2 s.
- All 8 slow starts had the hook before 540 ms. The first try came too early for the card. The loader's 1 s wait
  explains about half of the delay. The rest passes inside the file open calls (inferred from the times).

### What it would not replace
The shutter-button wait and the GUI wait in `v41.s` must stay: a button can go down before the block starts.
The block does not change what the camera draws before Caduceus is in.
