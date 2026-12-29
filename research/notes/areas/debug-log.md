---
area: debug-log
through: 2026-12-28
---

# Debug log

With `OM3MOD/DEBUG.TXT` on the card, the camera writes a text report to `OM3MOD/CADLOG.TXT` and keeps the last power-on's report in `OM3MOD/CADPREV.TXT`. What users read about it is in `debug-log/README.md`.

## Now
- `DEBUG.TXT` is looked for once, at the first gated shutter event of a power-on. Without it nothing else of the log runs (emulator, [#85](../2026-11-19-85-the-debug-log-s-card-write-off-the.md)).
- Every half-press and release is noted. The report is built at a release only, and not at the release that ends a burst (camera-tested, [v0.30.3 test 1](../2026-11-17-v0-30-3-test-1-faster-halation-h7-the-debug.md)).
- The task CADLOG (`lg_wk`) does the card work, polling every 100 ms, with the button up and no new event. File writes took 12 to 506 ms there (camera-tested, [format 2](../2026-12-22-debug-log-format-2-and-cadprev.md)).
- The first write of a power-on copies the old `CADLOG.TXT` to `CADPREV.TXT`, also after a battery pull (camera-tested, [format 2](../2026-12-22-debug-log-format-2-and-cadprev.md)).
- The report is a fixed 9216 B with spaces at the end, because the camera's `fopen "w"` does not truncate (emulator, [v0.30 test 10](../2026-11-15-v0-30-test-10-test-9-debug-log-dl9.md)).
- Building the report takes 1.6 to 3.2 ms at a release (camera-tested, [format 2](../2026-12-22-debug-log-format-2-and-cadprev.md)).
- Lines follow format 2, below (camera-tested, [format 2](../2026-12-22-debug-log-format-2-and-cadprev.md)).

## Format 2
- Title, `log:` line, a `WARN topic: text` line per problem or `OK no warnings`, the sections in `SECTIONS` of `tools/test/log_format.py`, then `[END]`.
- The first log of a power-on is built before the card files are checked. With no other warning it says `OK no warnings yet, card files not checked`.
- A line is `topic: key=value key=value`. Topics and keys are lower case. A value with a space stands in quotes, `-` is no value (not known yet, or not applicable), `yes` / `no` is a flag, and a unit ends the key (`last_ms`).
- A feature has one topic. Its counters go in `[DIAG]`. The Fn lever's come first there: its newest events are last, and a full log cuts the end.
- State a fact once. Explain a code in `debug-log/README.md`, not in the log.
- `tools/test/log_format.py` holds the sections and line patterns. Every emulator test that reads a log fails on a line it rejects.
- Change a key or section: raise `format=` in the `log:` line, and update `log_format.py` and `debug-log/README.md`.

## Code and addresses
| What | Where | Status | Entry |
|---|---|---|---|
| `lg_pr` (event hook), `lg_write` (report), `lg_wk` (writer), `lg_keep` (`CADPREV.TXT`), `lg_chk` (card files), `lg_tick` (clock) | firmware/src/debuglog.s, `.ext13` 0x60fac000 | emulator | [format 2](../2026-12-22-debug-log-format-2-and-cadprev.md) |
| Text helpers `LGS`, `LGD`, `LGY`, `LGT`, `LGN` | debuglog.s, above `lg_pr` | emulator | [format 2](../2026-12-22-debug-log-format-2-and-cadprev.md) |
| Setting ids the log reads (`lg_cid`), GUI state 0x62ce5864 | debuglog.s | camera-tested | [dl9](../2026-11-15-debug-log-dl8-the-report-redone.md) |
| Event ring: 32 entries of 48 B, time at +36, kind at +40 | `lg_ring` | emulator | [format 2](../2026-12-22-debug-log-format-2-and-cadprev.md) |

## Rules and dead ends
- No card work in the shutter's task (HLS_EVENT) but the one look for `DEBUG.TXT`. A file call waits behind the photo being saved and holds up the next shot in Single ([#85](../2026-11-19-85-the-debug-log-s-card-write-off-the.md)).
- Nothing in the writer task may call the settings getter: it is not safe during a capture. So the report is built in the shutter's task ([format 2](../2026-12-22-debug-log-format-2-and-cadprev.md)).
- Read settings only, never write one ([dl9](../2026-11-15-debug-log-dl8-the-report-redone.md)).
- `lg_s` must write nothing past `lg_bend`. A report that crept past it overwrote the file names, and the log stopped ([dl8](../2026-11-15-debug-log-dl8-the-report-redone.md)).
- Do not write at half-presses: it was slower and was dropped in v0.30.3 ([v0.30.3 test 1](../2026-11-17-v0-30-3-test-1-faster-halation-h7-the-debug.md)).

## Open
- The half-press that wakes the camera from a sleep is not in the log ([format 2](../2026-12-22-debug-log-format-2-and-cadprev.md)).
- A freeze during a half-press is not in the log, since the report is written at releases.
- A second restart that writes a log replaces the one that led up to a crash.
- Whether `USCLK` counts while the camera sleeps.
- Not found: battery level, card free space, shots left ([dl9](../2026-11-15-debug-log-dl8-the-report-redone.md)).

## History
- 2026-11-15: dl8 and dl9, the report redone with sections and the camera's own settings, for v0.30.
- 2026-11-17: written at releases only (v0.30.3).
- 2026-11-19: the card write moved to a task of its own (#85).
- 2026-11-20: Halation's longest photo in the shot timing ([r4](../2026-11-20-r4-the-halation-radius-pictures-and-the.md)).
- 2026-12-22: format 2, event times, and `CADPREV.TXT` (#202).
- 2026-12-28: an SD card diagnostic, not for release, writes the tasks in the way at the switch-over to `SDTASKS.TXT` (emulator, [task log](../2026-12-28-sd-build-task-log-diagnostic.md), #223).
