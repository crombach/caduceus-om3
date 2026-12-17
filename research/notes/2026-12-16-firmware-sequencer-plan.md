---
date: 2026-12-16
status: record
areas: [tone-colour, buttons-dials]
branch: experiment/sequencer
---

## Firmware sequencer: plan and the shutter facts so far

Goal: the camera runs a list of H/S/L settings from the card, one photo per line, so the 144 or 360 photos for the
colour-step measurement need one button press.

Shot list, `OM3MOD/SEQ.TXT` (one line per shot; `#` starts a comment):

    # colour axis value
    yellow sat +5
    yellow sat -5

Colours are the 12 wheel names used in `docs/USING.md`; axes hue, sat, lum; values -5..+5.

Steps (each needs its check before the next):
1. Fire the shutter from our code: call `ctrlRelease` with a key release from a hook. Check: om-emu takes a still with no
   button press and the file count goes up. Not done.
2. Set an H/S/L value from our code: call `ed_set` (`firmware/src/editor.s`) for one colour and axis. Check: the
   emulator's picture log shows the value. Not done.
3. Run a list: read `OM3MOD/SEQ.TXT`, then steps 1 and 2 for each line. Check: N lines give N files, each log line
   matches its line. Not done.
4. Start and stop from the camera (one button combination; any other press stops). Check: clean start and stop in
   om-emu. Not done.
5. Camera test by the owner. Not done.

Facts found so far (analysis, nothing run):
- `ctrlRelease` takes releaseGo in d0 and key_1st / key_2nd in d2 / d3. A full press makes two calls: releaseGo 1 with
  key 0 / 0, then releaseGo 0 with key 2 / 3 (`research/notes/2026-11-21-film-rolls-v2-round-3-the-shutter-stops-at-a.md`).
  The exact arguments for a press with no button are not yet proven.
- The camera calls ctrlRelease at start-up and at power-off (releaseGo 1, key_1st 0). A sequencer must not fire then.
- `ed_set` stores a value -5..5 and refreshes the screen (`firmware/src/editor.s`, `ed_set` / `s_cur`).
- Code goes after `.ext11` (0x60f49800), per `.claude/rules/firmware-safety.md`.

Not done: no firmware code written. Step 1 needs om-emu WATCH runs to confirm the call arguments.
