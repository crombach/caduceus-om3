# Single film files: probes

Test code for issue 232, loading and saving one film at a time from the SD card. It answers what the camera's own
routines can do. It is not for use on a camera. Results:
[the note](../notes/2026-12-23-single-film-files-stock-files-and-pages.md).

| File | What it does |
|---|---|
| `files-probe.patch` | At the first half-press, lists `OM3MOD/FILMS/*.FLM`, tries to open, create, and delete files, and writes the results to `OM3MOD/FFPROBE.BIN`. |
| `files_probe.py` | Makes a card with test files, runs that build in om-emu, and prints the results. |
| `pages-probe.patch` | INFO in Picture Mode opens the camera's menu list with film names. OK opens its confirmation page. Nothing is loaded. |

## Running them

The patches apply to 92cfdac0 (`feature/photo-perf`). They also apply to `main` at 02f1feab, but `.ext15` is too full
there to build them. Build each patch on its own:

```bash
. ~/om3-work/env.sh
git worktree add --detach ../film-files-probe 92cfdac0
cd ../film-files-probe
git apply PATH_TO/files-probe.patch
python3 firmware/build.py --stock $OM3_STOCK --toolchain $OM3_TOOLCHAIN --out BUILD_DIR
```

Then, from this branch:

```bash
python3 research/film-files/files_probe.py BUILD_DIR OUT_DIR
python3 tools/emulator/shoot.py BUILD_DIR OUT_DIR 's1 wait wait ok wait ok wait info wait shot:list.png ok wait shot:confirm.png'
```

The second command is for the pages probe.
