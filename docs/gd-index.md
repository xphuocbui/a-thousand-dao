# Zero-RAM GDScript & Native C++ Symbol & Dependency Index (`tools/qa/gd_index.py`)

Fast, pure-stdlib Python symbol indexer and dependency analyzer for this Godot 4 codebase (~887 `.gd` files across `src/`, `tests/`, `tools/`, `.tscn` scenes, plus native C++ modules under `native/{world_core,fight_core,sim_cli}/`). Delivers outline, direct symbol slicing, definition, reference, signal, dependency, and affected-file queries in **tens of milliseconds warm** with **0 resident RAM** and **0 git-tracked churn** (incremental schema-v2 cache lives in gitignored `reports/cache/gd_index.json`).

> **Why**: Godot's headless LSP takes ~33–39 s cold start and ~2.1 GB resident RAM. Use `gd_index.py` for fast navigation, one-shot symbol slicing, extraction planning, caller lookup, native C++ `#include` graph traversal, and targeted test selection; keep Godot/GdUnit4 for semantic type checks (`tools/check.py`) and runtime tests (`tools/run-tests-balanced.py`).

---

## Quick Command Reference

All subcommands accept `--json` (compact single-line machine-readable JSON), `--root <dir>`, `--no-cache`, and `--rebuild` either before or after the subcommand.

```powershell
# 1. Index health, counts, and cache latency
python -I tools/qa/gd_index.py stats

# 2. Navigate giant monoliths (GDScript or native C++ — prints exact L<start>-L<end> ranges)
python -I tools/qa/gd_index.py outline src/ui/greybox/map_screen.gd --funcs-only
python -I tools/qa/gd_index.py outline src/ui/greybox/map_screen.gd --funcs-only --filter lens
python -I tools/qa/gd_index.py outline src/gameplay/session/game_session.gd --filter breakthrough
python -I tools/qa/gd_index.py outline native/world_core/src/world_sim_core.cpp --funcs-only

# 3. Slice a symbol body directly (saves an outline -> read_file round-trip; works on .gd & C++)
python -I tools/qa/gd_index.py slice src/gameplay/session/game_session.gd new_game --max-lines 25
python -I tools/qa/gd_index.py slice native/fight_core/src/fight_engine.hpp Fight::reset --max-lines 25
python -I tools/qa/gd_index.py slice src/core/save/atomic_file_store.gd DefaultFileOps.globalize_path --context 2 --json

# 4. Find symbol declarations across the repo (.gd + native C++)
python -I tools/qa/gd_index.py def GameSession --exact --kind class
python -I tools/qa/gd_index.py def play_entrance_fade --kind func --scope src
python -I tools/qa/gd_index.py def Fight --kind class --scope native --exact
python -I tools/qa/gd_index.py def WorldGeoTopology --kind struct --scope native

# 5. Find lexical call sites / references (ignores comments, strings & C++ raw strings; reports enclosing func)
python -I tools/qa/gd_index.py refs play_entrance_fade
python -I tools/qa/gd_index.py refs play_entrance_fade --scope src --limit 50
python -I tools/qa/gd_index.py refs reset_side --scope native

# 6. Trace signal declarations, .emit / emit_signal sites, and .connect sites (GDScript)
python -I tools/qa/gd_index.py signals GameSession
python -I tools/qa/gd_index.py signals breakthrough_succeeded
python -I tools/qa/gd_index.py signals src/ui/audio/audio_cue_router.gd

# 7. Outgoing dependencies & reverse dependents (.gd, .tscn, and C++ #include graph)
python -I tools/qa/gd_index.py deps src/debug_terminal/terminal_app.gd --depth 1
python -I tools/qa/gd_index.py rdeps src/ui/windows/window_ui_helpers.gd --depth 1
python -I tools/qa/gd_index.py rdeps src/debug_terminal/terminal_json.gd --depth 0
python -I tools/qa/gd_index.py rdeps native/world_core/src/world_agency_solver.hpp --depth 2

# 8. Transitively affected src files, native C++ files, scenes, and GdUnit4 test suites
python -I tools/qa/gd_index.py affected --files src/debug_terminal/terminal_json.gd
python -I tools/qa/gd_index.py affected --files native/world_core/src/world_agency_solver.hpp
python -I tools/qa/gd_index.py affected --since main
python -I tools/qa/gd_index.py affected --since HEAD --json
```

---

## Common Workflows

### 1. Navigating Monolith Files (`map_screen.gd`, `game_session.gd`, `world_sim_core.cpp`, `fight_engine.hpp`)

Avoid reading a 6k–24k line file blindly. Slice a known symbol directly in one call, or get the symbol map with exact line spans first:

```powershell
# Directly print the line-numbered body of a function, class, struct, or enum
python -I tools/qa/gd_index.py slice src/gameplay/session/game_session.gd event_context
python -I tools/qa/gd_index.py slice native/fight_core/src/fight_engine.hpp Fight::reset --max-lines 25

# Find every function matching a topic and its exact L<start>-L<end> range
python -I tools/qa/gd_index.py outline src/gameplay/session/game_session.gd --funcs-only --filter observer
python -I tools/qa/gd_index.py outline native/world_core/src/world_sim_core.cpp --funcs-only --filter agency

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
| `outline <file>` | `--funcs-only`, `--filter <substr>`, `--full-sigs`, `--json` | Structured symbol outline with exact `L<start>-L<end>` ranges for a `.gd` or C++ file (`class_name`/`extends`/signals/vars/inner classes for `.gd`; namespaces/classes/structs/enums/consts/macros/functions/`#include`s for C++). Fast-paths single-file lookup without scanning the whole repo. Plain-text signatures compact to `<= 120` chars by default (preserving short return types / C++ qualifiers); pass `--full-sigs` for full signatures (`--json` always emits full signatures). |
| `slice <file> <symbol>` | `--kind func\|class\|struct\|signal\|const\|enum\|var\|all`, `--context N`, `--max-lines N` (default `200`; `0` = unlimited), `--index N`, `--json` | Directly prints the exact `L<n>:` line-numbered source body of a bare or qualified symbol (`InnerClass.foo`, `ClassName::method`) in a `.gd` or C++ file without needing an `outline` -> `read_file` round-trip. Truncates safely at 200 lines by default (pass `--max-lines 0` for the full body); in `--json` mode emits compact JSON with `text` and `line_count` (no duplicate `lines` array). Supports overload disambiguation (`--index`) and suggests nearby candidates on miss. |
| `def <symbol>` | `--kind func\|class\|struct\|signal\|const\|enum\|var\|all`, `--scope src\|tests\|tools\|native\|all`, `--exact`, `--full-sigs`, `--json` | Matching declarations ranked exact -> prefix -> substring (`src` -> `native` -> `tools` -> `tests`) with `file:line-end_line` and signature. Supports qualified `Owner::method` / `Inner.method` lookups. Plain-text signatures compact to `<= 120` chars by default; pass `--full-sigs` for full signatures (`--json` always emits full signatures). |
| `refs <symbol>` | `--scope src\|tests\|tools\|native\|all`, `--limit N`, `--json` | Fast lexical token scan across `.gd` and native C++ files ignoring comments (`#`, `//`, `/* */`), string/char literals, triple-quoted strings, and C++11 raw strings (`R"delim(...)delim"`); annotates every hit with `enclosing_func`, `is_def`, and trimmed snippet. |
| `signals <target>` | `--json` | Resolves `<target>` as file path, `class_name` / inner class, or signal name; lists declarations plus all `.emit(...)`, `emit_signal(...)`, and `.connect(...)` sites with enclosing function. |
| `deps <file>` | `--depth N` (default `1`, `0` = unlimited), `--json` | Outgoing dependencies (`preload`/`load`, `extends`, `class_ref`, `.tscn` `ext_resource`, and C++ `#include "..."`). |
| `rdeps <file>` | `--depth N` (default `1`, `0` = unlimited), `--json` | Incoming reverse dependents (`.gd`, `.tscn`, and native C++) with edge reasons. |
| `affected` | `--since REF`, `--files p1 p2 ...`, `--depth N` (default `0` = unlimited), `--json` | Transitively affected `src/`, `native/` (reported separately in `affected_native` so GDScript script checks stay isolated), `tools/`, `.tscn` scenes, and runnable `*_test.gd` suites, plus copy-paste `run-tests-balanced.py` and `check.py --scripts` commands. |
| `stats` | `--json` | File counts (`.gd`, `.tscn`, native C++), LOC, symbol counts, cache path/size, schema version, incremental update counts, and elapsed ms. |

---

## Indexing Scope & Cache Details

- **Indexed files**:
  - **GDScript & Scenes**: `src/**/*.gd`, `tests/**/*.gd`, `tools/**/*.gd`, and `**/*.tscn` (excluding `addons/`, `prototypes/`, `.godot/`, `reports/`, `build/`, `dist/`, and non-scene asset/docs/vendor top-level directories, while preserving nested game dirs such as `src/gameplay/build/` and `src/gameplay/combat/fight/native/`).
  - **Native C++ (`--scope native`)**: `.h`, `.hpp`, `.c`, `.cc`, `.cpp` under `native/world_core/`, `native/fight_core/`, and `native/sim_cli/` only. Vendored `native/godot-cpp/` and native build artifacts (`build/`, `bin/`, `obj/`, `out/`) are strictly skipped.
  - **C++ `#include "..."` graph**: Resolves quoted includes relative to the including file, module `src/` and `c_api/` roots, and cross-module headers (such as `native/sim_cli/` referencing `world_core/src/` or `fight_core/{src,c_api}/`), ignoring angle-bracket system includes `#include <...>`.
- **Incremental cache**: Stored atomically in `reports/cache/gd_index.json` (gitignored, schema v2) with per-file `[mtime_ns, size]`. On every run, `os.scandir` checks metadata and only re-parses added/modified files (and prunes deleted files). If a new `class_name` is introduced or removed, `class_refs` across unchanged files synchronize automatically.
- **Recovery & isolation**: Corrupted or older-schema caches (e.g. v1 -> v2) rebuild automatically. Pass `--rebuild` to force a full refresh, `--no-cache` to run without reading/writing disk cache, or `--root <dir>` for hermetic testing.
