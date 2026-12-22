---
trigger: glob
globs: "**/*"
---

# How to Drive This Game

Use existing repo tooling instead of ad-hoc commands. Full recipes and flags: `docs/how-to-drive.md`.

| Need | Command / Reference |
|---|---|
| Pre-push / CI gates | `python -I tools/check.py` (`--scripts`, `--only`) |
| GdUnit4 tests | `python -I tools/run-tests-balanced.py --changed main` (never raw `GdUnitCmdTool.gd`) |
| Worktree setup & save isolation | `python -I tools/dev/setup_worktree.py` (`--check`, `--env`) |
| Fast GDScript & C++ symbol/caller lookup | `python -I tools/qa/gd_index.py` (`outline`, `slice`, `def`, `refs`, `signals`, `deps`, `rdeps`, `affected`; `docs/gd-index.md`) |
| Large JSON & GDD/doc section lookup | `python -I tools/qa/data_query.py` (`summary`, `keys`, `get`, `find`; `docs/data-query.md`) & `python -I tools/qa/doc_index.py` (`toc`, `section`, `search`; `docs/doc-index.md`) |
| System/GDD/test map & file-size ratchet | `docs/code-map.md` (`validate_code_map.py`), `tools/qa/check_file_sizes.py` (1500-line cap) |
| Headless terminal, capture, CLI flags, fuzzers | `docs/how-to-drive.md`, `docs/debug-terminal.md`, `docs/capture-and-logs.md`, `docs/cli-flags.md` |
| Exported data guard | `tools/qa/check_exported_data.py` (`clean` files hard-blocked by `PreToolUse` hooks in **both** Claude Code and Antigravity; drifted exporters self-refuse without `--force`) |
