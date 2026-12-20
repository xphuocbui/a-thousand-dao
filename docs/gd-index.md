# Zero-RAM GDScript Symbol & Dependency Index (`tools/qa/gd_index.py`)

Fast, pure-stdlib Python symbol indexer and dependency analyzer for this Godot 4 codebase (~838 `.gd` files, ~770k LOC across `src/`, `tests/`, `tools/`, plus `.tscn` scenes). Delivers outline, definition, reference, signal, dependency, and affected-test queries in **tens of milliseconds warm** with **0 resident RAM** and **0 git-tracked churn** (incremental cache lives in gitignored `reports/cache/gd_index.json`).

> **Why**: Godot's headless LSP takes ~33–39 s cold start and ~2.1 GB resident RAM. Use `gd_index.py` for fast navigation, extraction planning, caller lookup, and targeted test selection; keep Godot/GdUnit4 for semantic type checks (`tools/check.py`) and runtime tests (`tools/run-tests-balanced.py`).

---

## Quick Command Reference

All subcommands accept `--json` (machine-readable output), `--root <dir>`, `--no-cache`, and `--rebuild` either before or after the subcommand.

```powershell
# 1. Index health, counts, and cache latency
python -I tools/qa/gd_index.py stats

# 2. Navigate giant monoliths (prints exact L<start>-L<end> ranges for read_file)
python -I tools/qa/gd_index.py outline src/ui/greybox/map_screen.gd --funcs-only
python -I tools/qa/gd_index.py outline src/ui/greybox/map_screen.gd --funcs-only --filter lens
python -I tools/qa/gd_index.py outline src/gameplay/session/game_session.gd --filter breakthrough

# 3. Find symbol declarations across the repo
python -I tools/qa/gd_index.py def GameSession --exact --kind class
python -I tools/qa/gd_index.py def play_entrance_fade --kind func --scope src

# 4. Find lexical call sites / references (ignores comments & strings, reports enclosing func)
python -I tools/qa/gd_index.py refs play_entrance_fade
python -I tools/qa/gd_index.py refs play_entrance_fade --scope src --limit 50

# 5. Trace signal declarations, .emit / emit_signal sites, and .connect sites
python -I tools/qa/gd_index.py signals GameSession
python -I tools/qa/gd_index.py signals breakthrough_succeeded
python -I tools/qa/gd_index.py signals src/ui/audio/audio_cue_router.gd

# 6. Outgoing dependencies & reverse dependents (.gd + .tscn)
python -I tools/qa/gd_index.py deps src/debug_terminal/terminal_app.gd --depth 1
python -I tools/qa/gd_index.py rdeps src/ui/windows/window_ui_helpers.gd --depth 1
python -I tools/qa/gd_index.py rdeps src/debug_terminal/terminal_json.gd --depth 0

# 7. Transitively affected src files, scenes, and GdUnit4 test suites
python -I tools/qa/gd_index.py affected --files src/debug_terminal/terminal_json.gd
python -I tools/qa/gd_index.py affected --since main
python -I tools/qa/gd_index.py affected --since HEAD --json
```

---

## Common Workflows

### 1. Navigating Monolith Files (`map_screen.gd`, `game_session.gd`)

Avoid reading a 16k–23k line file blindly. Get the symbol map with exact line spans first, then read only the target function range:

```powershell
# Find every function matching a topic and its exact L<start>-L<end> range
python -I tools/qa/gd_index.py outline src/gameplay/session/game_session.gd --funcs-only --filter observer

# Inspect class header, signals, consts, enums, vars, inner classes, and functions as JSON
python -I tools/qa/gd_index.py outline src/ui/windows/window_ui_helpers.gd --json
```

### 2. Planning a Refactor or Helper Extraction

Before moving or renaming a function, signal, or script:

```powershell
# Check every caller (annotated with enclosing function name)
python -I tools/qa/gd_index.py refs play_entrance_fade --scope all

# Check every script and .tscn scene depending on the file
python -I tools/qa/gd_index.py rdeps src/ui/windows/window_ui_helpers.gd --depth 1

# Check signal emitters and listeners before altering signal payloads
python -I tools/qa/gd_index.py signals GameSession
```

### 3. Targeted Verification After Edits (`affected` -> `run-tests-balanced.py` / `check.py`)

`affected` walks reverse dependencies (preloads/loads, `extends`, `class_name` references, `.tscn` `[ext_resource]` links, plus `<stem>_test.gd` stem matches) and prints ready-to-run verification commands:

```powershell
# Everything affected by your current uncommitted changes (diff vs HEAD + untracked)
python -I tools/qa/gd_index.py affected

# Everything affected since a branch point
python -I tools/qa/gd_index.py affected --since origin/main

# Explicit file list (e.g. before editing, to estimate test blast radius)
python -I tools/qa/gd_index.py affected --files src/debug_terminal/terminal_json.gd --depth 0
```

---

## Subcommands & Flags

| Subcommand | Key Flags | What It Returns |
|---|---|---|
| `outline <file.gd>` | `--funcs-only`, `--filter <substr>`, `--json` | `class_name`, `extends`, `signals`, `enums`, `consts`, class-level `vars`, `inner_classes`, and `functions` with exact `L<start>-L<end>` ranges. Fast-paths single-file lookup without scanning the whole repo. |
| `def <symbol>` | `--kind func\|class\|signal\|const\|enum\|var\|all`, `--scope src\|tests\|tools\|all`, `--exact`, `--json` | Matching declarations ranked exact -> prefix -> substring (`src` -> `tools` -> `tests`) with `file:line-end_line` and signature. |
| `refs <symbol>` | `--scope src\|tests\|tools\|all`, `--limit N`, `--json` | Fast lexical token scan ignoring comments, string literals, and triple-quoted strings; annotates every hit with `enclosing_func`, `is_def`, and trimmed snippet. |
| `signals <target>` | `--json` | Resolves `<target>` as file path, `class_name` / inner class, or signal name; lists declarations plus all `.emit(...)`, `emit_signal(...)`, and `.connect(...)` sites with enclosing function. |
| `deps <file>` | `--depth N` (default `1`, `0` = unlimited), `--json` | Outgoing dependencies (`preload`/`load`, `extends`, `class_ref`, `.tscn` `ext_resource`). |
| `rdeps <file>` | `--depth N` (default `1`, `0` = unlimited), `--json` | Incoming reverse dependents (`.gd` and `.tscn`) with edge reasons. |
| `affected` | `--since REF`, `--files p1 p2 ...`, `--depth N` (default `0` = unlimited), `--json` | Transitively affected `src/`, `tools/`, `.tscn` scenes, and runnable `*_test.gd` suites, plus copy-paste `run-tests-balanced.py` and `check.py --scripts` commands. |
| `stats` | `--json` | File counts, LOC, symbol counts, cache path/size, incremental update counts, and elapsed ms. |

---

## Indexing Scope & Cache Details

- **Indexed files**: `src/**/*.gd`, `tests/**/*.gd`, `tools/**/*.gd`, and `**/*.tscn` (excluding `addons/`, `prototypes/`, `.godot/`, `reports/`, `build/`, `dist/`, and non-scene asset/docs/vendor top-level directories, while preserving nested game dirs such as `src/gameplay/build/` and `src/gameplay/combat/fight/native/`).
- **Incremental cache**: Stored atomically in `reports/cache/gd_index.json` (gitignored, schema-versioned) with per-file `[mtime_ns, size]`. On every run, `os.scandir` checks metadata and only re-parses added/modified files (and prunes deleted files). If a new `class_name` is introduced or removed, `class_refs` across unchanged files synchronize automatically.
- **Recovery & isolation**: Corrupted or mismatched-schema caches rebuild automatically. Pass `--rebuild` to force a full refresh, `--no-cache` to run without reading/writing disk cache, or `--root <dir>` for hermetic testing.
