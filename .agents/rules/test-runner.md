---
trigger: glob
globs: "**/*"
---

# GdUnit4 Test Runner Rules

## Default Runner
- **ALWAYS** run GdUnit4 tests (1+ files, folders, or `--all`) through `python -I tools/run-tests-balanced.py <paths...> --jobs 6` (or `tools/run-tests-balanced.sh <paths...>`).
- **NEVER invoke `GdUnitCmdTool.gd` directly** via Godot (enforced by `.agents/hooks/guard_shell.py`), even for 1–2 files or retries — always pass all target files/folders in **one** `python -I tools/run-tests-balanced.py <paths...> --jobs 6` call.
- **Only exception:** targeted single-method debugging (`-a res://path/to/foo_test.gd:test_method`).
- **Do not split** multiple test files across separate shell calls when they can be passed together in one balanced command (e.g., `python -I tools/run-tests-balanced.py tests/unit/a_test.gd tests/unit/b_test.gd --jobs 6`).
- **Hard concurrency cap:** Maximum **8 concurrent jobs** (`--jobs 8`, never `> 8`; enforced by `MAX_JOBS = 8` in `tools/run-tests-balanced.py`).

## Why
- Uses boot-aware LPT bin-packing from `reports/test-times.tsv` to run heavy/sharded suites on dedicated cores while packing small suites together via multiple `-a res://...` arguments per Godot process.
- Skips redundant `--import` passes and writes to a unique temporary `-rd` directory so concurrent subagents never collide.

## Common Invocations
- **Fast dev loop (tier / domain / changed / failed):**
  - `python -I tools/run-tests-balanced.py --tier fast --jobs 8` (unit + parity suites `<= 10s` plus unrecorded unit suites; `--tier` accepts `all|unit|integration|parity|fast`)
  - `python -I tools/run-tests-balanced.py --domain combat,ui --jobs 6` (resolves comma-separated domains across `tests/unit/<d>`, `tests/integration/<d>`, or `tests/parity`)
  - `python -I tools/run-tests-balanced.py --changed [ref] --jobs 6` (maps changed files from `git diff` / `git status` to matching suites)
  - `python -I tools/run-tests-balanced.py --failed-only --jobs 6` (re-runs only suites recorded in `reports/.last-failures.txt`)
  - `python -I tools/run-tests-balanced.py --all --max-secs 10 --jobs 8` (filters discovered suites to recorded time `<= N` seconds)
- **Targeted suites (subagents / per-change):**
  `python -I tools/run-tests-balanced.py tests/unit/combat tests/unit/ranking --jobs 6`
  (Lower to `--jobs 4` if another session is testing concurrently.)
- **Full suite:**
  `python -I tools/run-tests-balanced.py --all --jobs 8`
  (Add `--record-times --prune-stale` after a clean full run to refresh `reports/test-times.tsv` and drop stale/superseded entries.)
- **Retained reports & logs:** `--report-dir <dir>` (writes `<dir>/bNN` reports and `<dir>/logs/bucket_NN.log`)
- **Dry-run schedule check:** `--plan`
- **Debug cross-test isolation (1 file per Godot process):** `--isolate`
- **Force asset reimport (when `.import` / assets changed):** `--import`
- **Runner documentation & full CLI cheat sheet:** see `tests/README.md`.

## Legacy Scripts
- `tools/run-tests-parallel.sh` and `tools/run-tests.sh` remain available for smoke or serial fallback only.
