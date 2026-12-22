# How to Drive This Game

Full on-demand reference for repo tooling, tests, headless execution, screen capture, code maps, and data guards.
Use these tools instead of ad-hoc commands or raw Godot invocations.

## Fast Pre-Push Gate (`tools/check.py`)
- Run all non-Godot gates in parallel (L10n, registries, studio layers, code map, CLI flags, file sizes, exported data, data refs, combat/WASM parity, Python/JS tests):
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

## Fast GDScript & Native C++ Symbol Index (`tools/qa/gd_index.py`)
- Zero-RAM static index over `src/**/*.gd`, `tests/**/*.gd`, `tools/**/*.gd`, `.tscn` scenes, and native C++ (`native/{world_core,fight_core,sim_cli}/`, skipping `godot-cpp`) for fast navigation without booting Godot or reading whole monoliths (`docs/gd-index.md`):
  - `python -I tools/qa/gd_index.py outline <file>` — list classes/structs, signals, consts, vars, and functions with line ranges
  - `python -I tools/qa/gd_index.py slice <file> <symbol>` — print exact line-numbered body of a bare or qualified symbol (`Inner.fn`, `Cls::method`)
  - `python -I tools/qa/gd_index.py def <symbol>` / `refs <symbol>` — locate declarations and callers (`--scope src|tests|tools|native|all`)
  - `python -I tools/qa/gd_index.py signals <name>` — trace signal declarations, emitters, and connections (GDScript)
  - `python -I tools/qa/gd_index.py deps <file>` / `rdeps <file>` — inspect direct dependencies, reverse dependents, and C++ `#include` graphs
  - `python -I tools/qa/gd_index.py affected --files <file...>` (or `--since main`) — compute transitively affected scripts, native files, and tests

## Fast Data JSON Query CLI (`tools/qa/data_query.py`)
- Pure-stdlib CLI for inspecting large `assets/data/*.json` files and `_shard_manifest.json` shard directories without loading multi-MB JSON into context (`docs/data-query.md`):
  - `python -I tools/qa/data_query.py list` — list JSON files and sharded data directories under `assets/data` sorted by size
  - `python -I tools/qa/data_query.py summary <target>` / `keys <target>` — inspect schema, counts, ID fields, and list record keys
  - `python -I tools/qa/data_query.py get <target> <id> [...]` — fetch exact record(s) with optional `--fields` projection
  - `python -I tools/qa/data_query.py find <target> --where <expr>` — filter records (`--contains`, `--has`, `--text`, `--count-only`, `--full`)

## Fast Markdown Heading & Section Index (`tools/qa/doc_index.py`)
- Pure-stdlib CLI enforcing `AGENTS.md` Rule #6 on >40 KB GDDs (`design/gdd/*.md`), UX specs (`design/ux/*.md`), and docs (`docs/**/*.md`) (`docs/doc-index.md`):
  - `python -I tools/qa/doc_index.py toc <file.md>` — indented table of contents with exact `L<start>-L<end>` spans and `~tok` estimates
  - `python -I tools/qa/doc_index.py section <file.md> <query>` — print the matched section with line numbers (`--shallow`, `--max-lines`)
  - `python -I tools/qa/doc_index.py search <query>` — search headings across docs (`--scope gdd|ux|docs|design|all`, `--body`)
  - `python -I tools/qa/doc_index.py stats --top 15` — doc counts, KB/lines/headings, and largest Markdown docs

## Headless Debug Terminal (`tools/qa/drive_terminal.py` / `src/debug_terminal/terminal_main.gd`)
- **Recommended worktree-aware Python driver (`tools/qa/drive_terminal.py`):** auto-resolves the Godot 4.7.1 editor console binary, anchors `--path` to the active worktree, runs `--headless --no-header --json --stay-open --no-llm`, and emits a JSON summary (or `--compact` / `--ndjson` and `--log <path.jsonl>`):
  `python -I tools/qa/drive_terminal.py --seed 42 --set combat_rankings.enabled=false --cmd "new quick Hero 42" --cmd "snapshot save s0" --cmd "query clock" --cmd "cul 1" --cmd "snapshot load s0" --compact`
  - Also supports `--commands "cmd1; cmd2"`, `--script commands.txt`, `--save-slot <slot>`, and the importable `TerminalClient` Python context manager for multi-turn persistent sessions (~5–500 ms/command instead of ~25–30 s cold boot).
- **In-memory checkpoints & read-only queries:** `snapshot save|load|list|drop|clear <name>` rewinds full session state in memory in milliseconds; `query <method> [args]` reads structured `GameQuery` / `clock` / `world_ledgers` JSON without mutating state.
- **Interactive / raw launchers:** `tools/debug-terminal.sh` (Git Bash) / `tools/debug-terminal.bat` (cmd; auto-uses editor console for automation flags or missing `export_presets.cfg`; `--release` for release bench build). Direct `--stay-open` pipe mode accepts plain text or `{"id": 1, "cmd": "status"}` NDJSON on stdin until `quit`/`exit` or EOF.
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
- **Recommended worktree-aware Python wrapper (`tools/qa/capture.py`):** auto-resolves Godot 4.7.1, anchors `--path` to the active worktree, auto-enables `--headless` for `--list-targets` / `--dry-run`, writes `ttd.run_log.v1` JSONL logs, and exposes the persistent `CaptureClient` context manager (`--stay-open`):
  - Headless inspection/validation:
    `python -I tools/qa/capture.py --list-targets --json`
    `python -I tools/qa/capture.py --dry-run --targets map,character,sect --res 1280x720 --json`
  - Live Vulkan PNGs (batch targets in one launch; never `--headless`; `--audit-layout` is on by default — disable with `--no-audit`, gate with `--fail-on-audit`):
    `python -I tools/qa/capture.py --targets map,character,sect,dao_do --out production/qa/evidence/run --res 1920x1080 --locale en --seed 7 --fail-on-audit --json`
  - Persistent NDJSON UI driver (`--stay-open`): boots once and accepts `open_target`, `set_locale`, `set_lens`, `advance_seasons`, `audit_layout`, `screenshot`, and `quit` over stdin/stdout (via `CaptureClient` or `capture_screen.gd -- --stay-open`).
- **Underlying GDScript entrypoint & structured run logs (`ttd.run_log.v1`):** `tools/qa/capture_screen.gd`, `python -I tools/qa/run_log.py wrap|summarize|validate` (GDScript emitter: `tools/qa/run_log.gd`). Full guide: `docs/capture-and-logs.md`.

## Architecture Entry Points & Code Map (`docs/code-map.md`)
- **`GameSession`** (`src/gameplay/session/game_session.gd`): canonical state and mutation entry point.
- **`GameQuery`** (`src/gameplay/session/game_query.gd`): read-only UI/snapshot query facade.
- **System-to-GDD-to-test lookup:** `docs/code-map.md` (rendered from `docs/code-map.json`).
  - Lookup a folder: `python -I tools/qa/validate_code_map.py --lookup-dir src/gameplay/tribulation`
  - Verify / sync markdown after adding a `src/` directory: `python -I tools/qa/validate_code_map.py --check` / `--write-md`

## File Size Ratchet, Data Integrity & JSON Tooling
- **File size ratchet (`tools/qa/check_file_sizes.py`):** 1500-line hard cap for new `src/**/*.gd` files; existing oversized files are ratcheted in `tools/qa/file_size_baseline.json` and cannot grow. Extract sibling modules instead of growing monoliths; run `--tighten` after shrinking.
- **Exported data guard (`tools/qa/check_exported_data.py`):** Manifest at `tools/qa/exported_data_manifest.json` (`--check`, `--list`, `--guard-path <path>`).
  - **`clean` files:** NEVER hand-edit — hard-blocked by `PreToolUse` hooks in **both** Claude Code (`.claude/hooks/guard-exported-data.py`) and Antigravity (`.agents/hooks/guard_exported_data.py`). Edit the upstream source and re-run the owning exporter, then verify with `--check`.
  - **`drifted` files:** Live data carries newer content than the exporter. Live edits are allowed, and drifted exporters self-refuse without `--force` so stale runs cannot wipe live content; run `python -I tools/qa/check_exported_data.py --check` after editing.
  - **`expensive` files:** Heavy precomputed data — do not hand-edit measured/precomputed fields.
- **Cross-file data ID & reference validator (`tools/qa/check_data_refs.py`):** `python -I tools/qa/check_data_refs.py --check` (`--verbose`, `--json`) — fast stdlib check verifying unique IDs (including raw duplicate JSON keys) and cross-file references across `assets/data/*.json` and `assets/map/`; runs automatically in `tools/check.py` as `data_refs`.
- **Compact-leaf JSON formatter (`tools/qa/format_json.py`):** `python -I tools/qa/format_json.py --write <files...>` / `--check <files...>` — deterministic 2-space outer indent with single-line leaf collections (<= `--max-line`, default 120), LF endings, and semantic-equality verification before writing.
- **Mega-JSON sharding blueprint (`docs/data-sharding-plan.md`):** Follow-up migration blueprint and `_shard_manifest.json` contract for sharding the 4 largest `assets/data/*.json` files (`events_stories.json`, `combat_effects.json`, `world_history.json`, `world_provinces.json`).
