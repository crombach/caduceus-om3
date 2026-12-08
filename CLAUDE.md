@AGENTS.md

# Claude sessions only

- **Models:** cad (the main chat) picks its own model; a project session never runs on Fable - only cad does.
- **PR gate:** the hook in `.claude/settings.json` (`tools/test/pr_gate.py`) refuses `gh pr create` until the emulator
  suite has passed on HEAD with a build of this checkout.
- `.claude/rules/firmware-safety.md` auto-loads for `firmware/**` and `card/**` work (same facts as AGENTS.md).
