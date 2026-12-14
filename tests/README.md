# Test Suite Guide

This repository uses **GdUnit4** (via `DaoTestSuite`) for GDScript unit, integration, and parity suites, plus **Python `unittest`** gates for tooling and static suite hygiene.

---

## 1. Directory Organization & Tier Budgets

| Directory | Purpose | Target Body Budget | Fixture Guidance |
|---|---|---|---|
| `tests/unit/<domain>/` | Fast, isolated unit suites | `< 2s` body | MUST use `TestFixtures.game_data()`, `TestFixtures.small_game_data()`, `TestFixtures.minimal_world()`, `TestFixtures.minimal_session()`, or `TestFixtures.cached_small_session()`. Never call `GameData.load_from()` or uncached `WorldBuilder.generate()` unless testing `GameData` or `WorldBuilder` itself. |
| `tests/integration/<domain>/` | Multi-system, save/load, UI crawl & soak suites | `< 30s` body | Use `TestFixtures.small_game_data()` / `cached_small_session()` unless specifically verifying full world cast invariants. |
| `tests/parity/` | Cross-runtime golden parity (`GDScript <-> Python`) | Fast / exact | Consumes `tests/parity/fixtures/*.json` and `tests/parity/expected/*.json`. |
| `tests/unit/tools/` | Pure-Python `unittest` gates (`test_*.py`) | `< 2s` total | Auto-discovered in CI via `unittest discover`; includes `test_suite_hygiene_static.py`. |
| `tests/performance/` | Standalone `SceneTree`/`Node` ADR benchmarks & standing probes (`combat/`, `dao_do/`, `world/`) | Excluded from `--all` | Archived historical Nov-2026 probes live under `tests/performance/probes/`; see `tests/performance/README.md`. |
| `tests/framework/` | Shared test base & doubles: `DaoTestSuite`, `TestFixtures`, `ScriptedRng` | — | Never add `*_test.gd` suites here. |

---

## 2. Naming & Anti-Sprawl Rules

Enforced automatically in CI by `tests/unit/tools/test_suite_hygiene_static.py`:

- **Domain-first naming:** Always name files by permanent domain and feature:
  `tests/unit/<domain>/<system>_<feature>_test.gd` (or `tests/integration/<domain>/...`) with `test_<scenario>_<expected>()`.
- **Zero campaign/sprawl filenames:** NEVER create files matching `wave_*`, `phase_*`, `polish_*`, `lane_*`, `act[0-9]+_*`, `p3_fp[0-9]+`, `*_remediation_test.gd`, `*_bugfixes_test.gd`, `track_*`, or `*_sprint[0-9]+_*`. Append regression tests to the owning domain suite instead.
- **No stray/duplicate directories:** `tests/unit/{random,save,fight,audio}` and `tests/integration/relationships` are forbidden (use the existing canonical domains such as `core`, `session`, `combat`, `relationships`).
- **Base class & lifecycle hooks:** 100% of `*_test.gd` suites under `tests/unit/`, `tests/integration/`, and `tests/parity/` MUST `extends DaoTestSuite`. Always call `super()` in `before()` (checked by CI) as well as any `before_test()`, `after_test()`, or `after()` override so fixture/UI/session cleanup executes.
- **Clean assertions & determinism:**
  - Zero bare GDScript `assert(...)` calls in `tests/unit/` and `tests/integration/` — use `DaoTestSuite` / GdUnit4 helpers (`assert_eq`, `assert_near`, `assert_true`, `assert_false`, `assert_ok`, `assert_err`, `assert_dict_has`, `assert_int`, `assert_str`, etc.).
  - Zero unseeded `RandomNumberGenerator.new()` calls — set `.seed = ...` (or `.set_seed(...)`) immediately, use `DaoTestSuite.rng(seed)`, or inject `ScriptedRng`.
  - Zero empty or `pass`-only `func test_*` stubs.
  - Zero orphan `.uid` sidecars under `tests/`.
- **Wall-clock performance & log gating:** Gate opt-in wall-clock performance assertions behind `OS.get_environment("DAO_PERF_GATES") == "1"` and verbose diagnostic logs behind `DAO_TEST_VERBOSE` (`OS.has_environment("DAO_TEST_VERBOSE")` / `OS.get_environment("DAO_TEST_VERBOSE")`).

---

## 3. Multi-File Bucket Isolation Contract

`tools/run-tests-balanced.py` packs multiple suites into a single Godot process (`-a res://...`) to amortize boot overhead. Every suite MUST leave shared process state clean:

- **Frozen shared data:** `TestFixtures.game_data()` and `TestFixtures.small_game_data()` return **frozen** (`is_frozen() == true`) `GameData` instances. Never mutate them in place. When a test needs modified config, use `TestFixtures.mutable_game_data(overrides, base_gd)` or `TestFixtures.clone_game_data(unfreeze_stems, base_gd)`.
- **Sessions:** Register every created `GameSession` with `track_session(s)` so `DaoTestSuite.after_test()` calls `s.shutdown()` even if an assertion fails.
- **UI & Nodes:** Mount UI controls via `mount_control(ctrl)` (which calls `auto_free(ctrl)` and `add_child(ctrl)`) or `auto_free(node)` for standalone nodes so GdUnit4 exits with 0 orphans.
- **Temp files:** Use `make_tmp_dir(tag)` for unique worker-safe `user://` paths (keyed by PID and monotonic counter, cleaned up recursively in `after()`).
- **Locale & UI globals:** Use `with_locale(code, fn)` for temporary locale overrides and `TestFixtures.shared_loc(code)` for read-only lookups (`TestFixtures.test_loc(code)` if mutating locale dynamically). `DaoTestSuite` automatically snapshots and restores `HudReadouts.active_loc()`, `TranslationServer.get_locale()`, root `Window` size/min_size/content_scale, `UiSymbols.is_colourblind()`, and `InputGuards` IME preedit state between tests.

---

## 4. Quick-Run CLI Cheat Sheet

Always run GdUnit4 tests through `tools/run-tests-balanced.py` (never invoke `GdUnitCmdTool.gd` directly; max `--jobs 8`).

### Fast Dev Loop
```powershell
# Fast tier: unit + parity suites <= 10s (plus unrecorded unit suites)
python -I tools/run-tests-balanced.py --tier fast --jobs 8

# Filter by domain(s) across unit, integration, and parity
python -I tools/run-tests-balanced.py --domain combat,ui --jobs 6

# Run suites matching changed files (git diff + working tree)
python -I tools/run-tests-balanced.py --changed --jobs 6

# Re-run only suites that failed in the previous run (reports/.last-failures.txt)
python -I tools/run-tests-balanced.py --failed-only --jobs 6

# Cap discovery to recorded suites <= 10s
python -I tools/run-tests-balanced.py --all --max-secs 10 --jobs 8
```

### Isolation & Full Suite
```powershell
# Debug cross-test pollution (1 file per Godot process)
python -I tools/run-tests-balanced.py tests/unit/ui --isolate --jobs 6

# Dry-run bucket schedule without launching Godot
python -I tools/run-tests-balanced.py --all --jobs 8 --plan

# Full GdUnit4 suite (unit + integration + parity)
python -I tools/run-tests-balanced.py --all --jobs 8

# Full suite + refresh reports/test-times.tsv and prune deleted/superseded entries
python -I tools/run-tests-balanced.py --all --jobs 8 --record-times --prune-stale

# Retain GdUnit4 reports (<dir>/bNN) and bucket logs (<dir>/logs/bucket_NN.log)
python -I tools/run-tests-balanced.py --tier fast --jobs 8 --report-dir reports/ci
```

### Non-Godot & Standalone Gates
```powershell
# All pure-Python unit & static hygiene gates (includes test_suite_hygiene_static.py)
python -I -m unittest discover -s tests/unit/tools -p "test_*.py" -v

# Runner self-tests
python -I tools/run-tests-balanced.py --selftest

# Python combat simulation mechanism tests & parity drift check
python -I tools/design/combat_sim/test_engine.py
python -I tools/design/combat_sim/parity_export.py --check --quick

# Localization CI gate (pass --skip-godot for Python-only static checks)
python -I tools/l10n/run_l10n_ci.py

# Headless UI crawler
C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/qa/crawl_ui.gd
```
