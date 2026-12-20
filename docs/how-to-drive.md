# How to Drive This Game

Full on-demand reference for repo tooling, tests, headless execution, screen capture, code maps, and data guards.
Use these tools instead of ad-hoc commands or raw Godot invocations.

## Fast Pre-Push Gate (`tools/check.py`)
- Run all non-Godot gates in parallel (L10n, registries, studio layers, code map, CLI flags, file sizes, exported data, combat/WASM parity, Python/JS tests):
  `python -I tools/check.py`
- Add changed-script Godot parse check: `python -I tools/check.py --scripts`
- Filter or inspect gates: `python -I tools/check.py --list`, `--only l10n,layers`, `--json`, `--since REF`
- Install git pre-push hook (runs `tools/check.py`): `python -I tools/dev/install_git_hooks.py`

## GdUnit4 Tests (`tools/run-tests-balanced.py`)
- **Never call `GdUnitCmdTool.gd` directly** (only exception: single-method debug `-a res://path/to/foo_test.gd:test_name`).
- Changed suites vs `main`: `python -I tools/run-tests-balanced.py --changed main --jobs 6`
- Targeted paths/domains: `python -I tools/run-tests-balanced.py tests/unit/combat tests/unit/session --jobs 6` (or `--domain combat,ui --jobs 6`)
- Fast tier / retry failures: `--tier fast --jobs 8`, `--failed-only --jobs 6`
- Full suite (hard cap 8 jobs): `python -I tools/run-tests-balanced.py --all --jobs 8`
- See `tests/README.md` and `.claude/rules/test-runner.md` / `.agents/rules/test-runner.md` for `--plan`, `--isolate`, `--import`, and `--record-times`.

## Linked Worktree Setup & Save Safety (`tools/dev/setup_worktree.py`)
- Run once in any fresh git worktree (idempotent; `--check` verifies readiness):
  `python -I tools/dev/setup_worktree.py`
- Hardlinks native DLLs under `bin/`, junctions `.godot/imported` to the main checkout, and writes gitignored `override.cfg` isolating `user://` under `Ten Thousand Daos/worktrees/<slug>` so tests and captures never touch real player saves.
- Before invoking Godot `--editor` or `--import` in a worktree, export the isolated env via `python -I tools/dev/setup_worktree.py --env`.

## Fast GDScript Symbol & Dependency Index (`tools/qa/gd_index.py`)
- Zero-RAM static index over `src/**/*.gd` for fast navigation without booting Godot or reading whole monoliths (`docs/gd-index.md`):
  - `python -I tools/qa/gd_index.py outline <file.gd>` — list classes, signals, consts, vars, and functions with line ranges
  - `python -I tools/qa/gd_index.py def <symbol>` — locate definitions across `src/`
  - `python -I tools/qa/gd_index.py refs <symbol>` — find callers and references
  - `python -I tools/qa/gd_index.py signals <name>` — trace signal declarations, emitters, and connections
  - `python -I tools/qa/gd_index.py deps <file.gd>` / `rdeps <file.gd>` — inspect direct dependencies and reverse dependents
  - `python -I tools/qa/gd_index.py affected <file.gd...>` — compute transitively affected scripts and tests

## Headless Debug Terminal (`src/debug_terminal/terminal_main.gd`)
- Launchers: `tools/debug-terminal.sh` (Git Bash) / `tools/debug-terminal.bat` (cmd; auto-re-exports release bench build; set `DEBUG_TERMINAL_EDITOR=1` for editor console).
- **One-shot multi-command NDJSON** (single world boot, pure JSON stdout):
  `C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --no-header --path . -s res://src/debug_terminal/terminal_main.gd -- --json --no-llm --set combat_rankings.enabled=false --commands "new quick Hero 42; status; look; cul 1"`
  (Use repeatable `--cmd "..."` when a command contains semicolons.)
- **Persistent pipe mode** (`--stay-open`, aliases `--repl`, `--batch-stdin`): keeps one live world alive on stdin/stdout (~5–500 ms/command instead of ~25–30 s cold boot). Accepts plain text or `{"id": 1, "cmd": "status"}` and flushes one NDJSON line per command until `quit`/`exit` or EOF.
- Full command list, schema, and examples: `docs/debug-terminal.md`.

## Autoplay, Fuzzers & Headless UI Crawler
- **UI Crawler (full UI screen matrix, 1080p + 720p, EN/VI, text/layout/runtime/orphan checks):**
  `C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/qa/crawl_ui.gd -- --report-json=res://production/qa/reports/ui-crawl.json`
- **Session & save/load invariant fuzzer:**
  `C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/qa/fuzz_session.gd -- --seeds=20 --turns=130`
- **Deep subsystem & native/GDScript parity fuzzer:**
  `C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/qa/fuzz_deep_subsystems.gd`
- **Balance autoplay harness:** `tools/balance/autoplay.gd` (single life) or parallel multi-core runner:
  `python -I tools/balance/run_autoplay_parallel.py --seeds 101,202,303 --origins gia_toc --world 300 --jobs 3 --json`

## Runtime, Screenshot & Test CLI Flags (`docs/cli-flags.md`)
- All custom user flags across `src/**/*.gd` and `tools/**/*.gd` (passed after `--`) are cataloged in `docs/cli-flags.md`.
- Verify freshness / regenerate after adding or changing flags: `python -I tools/qa/export_cli_flags.py --check` / `--write`.

## Reusable Screen Capture & Structured Run Logs (`docs/capture-and-logs.md`)
- **Screen capture (`tools/qa/capture_screen.gd`):**
  - Headless inspection/validation: `--headless --path . -s res://tools/qa/capture_screen.gd -- --list-targets` or `--dry-run --targets=map,character,sect --res=1280x720 --log=reports/runs/capture-dry.jsonl`
  - Live Vulkan PNGs (batch targets in one launch; never `--headless`):
    `C:/Godot/Godot_v4.7.1-stable_win64_console.exe --windowed --resolution 1920x1080 --path . -s res://tools/qa/capture_screen.gd -- --targets=map,character,sect,dao_do --out=production/qa/evidence/run --res=1920x1080 --locale=en --seed=7 --log=reports/runs/capture.jsonl`
- **Structured JSONL run logs (`ttd.run_log.v1`):** `python -I tools/qa/run_log.py wrap|summarize|validate` (GDScript emitter: `tools/qa/run_log.gd`). Full guide: `docs/capture-and-logs.md`.

## Architecture Entry Points & Code Map (`docs/code-map.md`)
- **`GameSession`** (`src/gameplay/session/game_session.gd`): canonical state and mutation entry point.
- **`GameQuery`** (`src/gameplay/session/game_query.gd`): read-only UI/snapshot query facade.
- **System-to-GDD-to-test lookup:** `docs/code-map.md` (rendered from `docs/code-map.json`).
  - Lookup a folder: `python -I tools/qa/validate_code_map.py --lookup-dir src/gameplay/tribulation`
  - Verify / sync markdown after adding a `src/` directory: `python -I tools/qa/validate_code_map.py --check` / `--write-md`

## File Size Ratchet & Exported Data Guards
- **File size ratchet (`tools/qa/check_file_sizes.py`):** 1500-line hard cap for new `src/**/*.gd` files; existing oversized files are ratcheted in `tools/qa/file_size_baseline.json` and cannot grow. Extract sibling modules instead of growing monoliths; run `--tighten` after shrinking.
- **Exported data guard (`tools/qa/check_exported_data.py`):** Manifest at `tools/qa/exported_data_manifest.json` (`--check`, `--list`, `--guard-path <path>`).
  - **`clean` files:** NEVER hand-edit — hard-blocked by `PreToolUse` hooks in **both** Claude Code (`.claude/hooks/guard-exported-data.py`) and Antigravity (`.agents/hooks/guard_exported_data.py`). Edit the upstream source and re-run the owning exporter, then verify with `--check`.
  - **`drifted` files:** Live data carries newer content than the exporter. Live edits are allowed, and drifted exporters self-refuse without `--force` so stale runs cannot wipe live content; run `python -I tools/qa/check_exported_data.py --check` after editing.
  - **`expensive` files:** Heavy precomputed data — do not hand-edit measured/precomputed fields.
