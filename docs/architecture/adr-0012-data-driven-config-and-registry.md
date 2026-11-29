# ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract

## Status
Accepted (2026-11-29, user ruling A2; TD-ADR & godot-specialist validated 2026-11-29)

## Date
2026-11-29

## Last Verified
2026-11-29 (Godot 4.7.1; verified against `src/core/data/data_registry.gd`, `src/gameplay/game_data.gd`, `src/gameplay/combat/fight/combat_constants.gd`, `src/gameplay/combat/ranking/rating_worker_pool.gd`, `src/gameplay/combat/ranking/rating_worker.gd`, `src/debug_terminal/terminal_main.gd`, `src/ui/greybox/map_screen.gd`, `src/ui/windows/game_menu.gd`, `src/ui/windows/character_window.gd`, `tests/framework/test_fixtures.gd`, `tools/balance/*.gd`, `design/gdd/data-driven-config.md`, `production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md`, and `docs/engine-reference/godot/VERSION.md`, `breaking-changes.md`, `deprecated-apis.md`).

## Decision Makers
The user (2026-11-29 ratifications of Data-Driven Config `#1` OQ #1–#5 in `production/session-logs/decision-log.md` and `#34` Localization Rules 6, 11, & 13), with Lead Architect drafting. Fulfills Required ADR #5 ("Data loading and validation", `docs/architecture/architecture.md:278`).

## Summary
Runtime JSON loading currently lacks startup error halting in Game UI, `schema_version` envelope checks, post-handoff immutability across concurrent threads, atomic worker snapshot writes, and enforcement against direct `FileAccess` bypasses — and Godot 4.7.1's `make_read_only()` is shallow while `store_var(v, false)`/`get_var(false)` silently encodes `Object`s as `EncodedObjectAsID`. This ADR locks the two-layer `DataRegistry`/`GameData` split, single-reader `assets/data/*.json` enforcement (including `CombatConstants` unification), fail-fast startup with lightweight runtime envelope validation, IEEE-754 `2^53` JSON numeric rules, recursive post-order `freeze()` at session/worker handoff, and an atomic, pure-JSON-validated `data.bin` worker snapshot contract.

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.7 (installed 4.7.1 — `4.7.1.stable.official.a13da4feb`) |
| **Domain** | Core (configuration loading, JSON parsing, container immutability, binary Variant IPC serialization) |
| **Layer** | Foundation (`docs/architecture/architecture.md` System Layer Map: `#1 Config` sits in Foundation; `DataRegistry` is pure Foundation while `GameData` is a lean Gameplay/Presentation facade over it) |
| **Knowledge Risk** | LOW for `DirAccess`, `FileAccess`, `JSON`, `Dictionary`, `Array`; MEDIUM for multi-thread lock-free read-only access (`BackgroundCall` / `WorkerThreadPool` threading guarantees are NOT SOURCEABLE in `docs/engine-reference/godot/`) and binary Variant marshalling edge cases — both directly probed on 4.7.1 (`godot-471-api-probes-2026-11-29.md`, Probes #1–#3) |
| **References Consulted** | `docs/engine-reference/godot/VERSION.md`, `docs/engine-reference/godot/breaking-changes.md`, `docs/engine-reference/godot/deprecated-apis.md`, `docs/engine-reference/godot/current-best-practices.md`, `production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md` |
| **Post-Cutoff APIs Used** | None (relies on Godot 4.4's `FileAccess.store_var() -> bool` return type per `breaking-changes.md:90`, verified `TYPE_BOOL` on 4.7.1 in Probe #3; uses pre-cutoff `Dictionary.make_read_only()` / `Array.make_read_only()`, empirically verified shallow-only on 4.7.1 in Probe #2; does not use 4.5 `duplicate_deep()` for pure JSON trees per Probe #1) |
| **Verification Required** | (1) Recursive post-order `DataRegistry.freeze()` / `GameData.freeze()` unit test confirming `is_read_only() == true` at all depths and runtime `SCRIPT ERROR` on accidental post-handoff write (`AC-DC-14b`, Probe #2). (2) Pure-JSON validator unit test confirming `TYPE_OBJECT` / `RefCounted` rejection before `store_var()` and on `set_file()` / `--set` overrides (closing the 4.7.1 `EncodedObjectAsID` gotcha in Probe #3). (3) Atomic `data.bin.tmp` + `DirAccess.rename_absolute()` fault-injection test in `RatingWorkerPool._prepare()` (`AC-DC-20`). (4) Release `.pck` export test: **baseline verified 2026-11-29** (`production/qa/evidence/tech-setup/export-probe-2026-11-29.md` §3a/3c & §4 addendum) — `[preset.1] "Windows Desktop"` (`export_presets.cfg`, with `reports/*, docs/*, addons/gdUnit4/*` excluded locally, saving `210.37 MB`) packed and loaded `67/67` JSON files from `TenThousandDaos.pck` via `GameData.load_from("res://assets/data")` with zero errors; re-verify `AC-DC-12a`/`AC-DC-12c` in an exported build after `schema_version` hardening lands. |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | **ADR-0003** (Fight-Based Power Ratings, Accepted — Decision 13: cross-process `data.bin` binary Variant handoff via `RatingWorkerPool` / `RatingWorker` and `WorkerThreadPool` fallback). |
| **Enables** | **ADR-0006** (`docs/architecture/adr-0006-game-session-facade.md`, GameSession Facade and Frontend Rule, Accepted — Decision 6: Foundation `DataRegistry.freeze()` / `GameData` enables concurrent lock-free read-only access across `BackgroundCall` worker thread and main UI thread); **ADR-0010** (`docs/architecture/adr-0010-string-externalization.md`, String Externalization, Localization, and TextNorm, Accepted — strict flat-directory exclusion of `assets/data/l10n/<locale>/` Tier-2 overlays from `DataRegistry._files` & `data.bin` with `0`-byte delta, plus relocation of `GameData`'s `5` display helpers to `LocaleFormat`/`Loc`); **ADR-0011** (Save Format & WorldDB Persistence, Accepted — IEEE-754 `2^53` integer-string policy, JSON float widening, `is_json_int()`, and positive `provinces_version` / `world_data_version` guards); **ADR-0013** (StatSheet & Realm Ladder Contract, Accepted — `GameData` as single source for realms, stat labels, and precision grids); **ADR-0014** (World Scale & Simulation Budget, Accepted — tick/worldgen/budget config access through frozen `GameData`). |
| **Blocks** | Phase C Milestone 0 Data-Driven Config hardening stories (`AC-DC-01..20`); `CombatConstants.load_file()` retirement (`AC-DC-15`); Game UI fail-fast startup gate (`AC-DC-13`); `/architecture-review` Foundation config TR coverage (`TR-effects-001` shared with ADR-0001, plus new Foundation config TR registration for Data-Driven Config `#1`). |
| **Ordering Note** | Accepted in the Phase C Milestone 0 Foundation ADR batch alongside `ADR-0005`, `ADR-0006`, `ADR-0010`, `ADR-0011`, `ADR-0013`, and `ADR-0014`. Complete `DataRegistry` / `GameData` hardening and `freeze()` before enabling multi-threaded Phase C features or retiring `CombatConstants.load_file()`. |

## Context

### Problem Statement
*Ten Thousand Daos* keeps every gameplay rule parameter, ladder, catalogue, budget, and authored dataset in external JSON files under `assets/data/` (`67` top-level files totaling `12.36 MiB` / `12.97 MB` on disk as of 2026-11-29; Pillar 2, "Every Number Is Bounded and Visible"). While `DataRegistry` (`src/core/data/data_registry.gd`) and `GameData` (`src/gameplay/game_data.gd`) already serve most runtime reads, inspecting the live codebase and probing Godot 4.7.1 revealed six concrete architectural defects that must be governed before Phase C begins:

1. **Silent startup corruption and missing schema envelope:** `GameData.load_from()` ignores `reg.load_dir()`'s `bool` return and runs `setup()` unconditionally (`game_data.gd:32-37`), crashing or spamming `push_warning`s before frontends inspect `errors`. `DataRegistry.load_dir()` silently skips literal-`null` JSON files (`data_registry.gd:34-35`), retains stale `_files` across reloads, iterates unsorted OS filenames, returns `true` on non-JSON-only directories, and performs no `schema_version` check (`combat_effects.json` and `ui_terms.json` omit `schema_version`). Meanwhile, `MapScreen._ready()` (`src/ui/greybox/map_screen.gd:139`) never inspects `gd.registry.errors` and boots straight into `RosewoodTheme.build` and `_new_game`.
2. **Direct `FileAccess` bypasses of `GameData`:** Three live scripts under `src/` bypass `GameData` to read `assets/data/*.json` directly: `src/gameplay/combat/fight/combat_constants.gd:18, 171-182` (`CombatConstants.load_file()`, still called at `24` sites across `6` test files), `src/ui/windows/game_menu.gd:80` (`ui_windows.json` in `_menu_cfg()`), and `src/ui/windows/character_window.gd:1569-1571` (`traits.json` in `_ensure_talent_tiers()`). Direct reads break CLI `--set` overrides, test fixture injection, and worker snapshot parity.
3. **Unenforced multi-thread immutability and shallow `make_read_only()`:** A single `GameData` instance is read concurrently without locks by `BackgroundCall` (ADR-0006), `WorkerThreadPool` (ADR-0003), the main UI thread (`map_screen.gd`), and `RatingWorkerPool._prepare()`. Today `_files` remains fully mutable after handoff, `terminal_main.gd:27-32` mutates `_files` via `--set` without rebuilding `GameData`'s `10` indexes, and `GameData.setup()` omits `_realm_index.clear()`. Empirical Godot 4.7.1 testing (`godot-471-api-probes-2026-11-29.md`, Probe #2) proved that `Dictionary.make_read_only()` and `Array.make_read_only()` are **strictly shallow** — freezing only the outer dictionary leaves every nested table mutable.
4. **Non-atomic `data.bin` writes and the 4.7.1 `EncodedObjectAsID` gotcha:** `RatingWorkerPool._prepare()` (`rating_worker_pool.gd:215-228`) assigns `_data_file` *before* writing, writes `~16.55 MB` (`15.78 MiB`) directly to `data.bin` without `.tmp` + rename, and discards Godot 4.4+'s `FileAccess.store_var() -> bool` return. Critically, Probe #3 on Godot 4.7.1 proved that `store_var(v, false)` + `get_var(false)` does **not** reject `Object`/`RefCounted` values — it silently encodes them as `EncodedObjectAsID` with `err == 0`, producing dangling instance IDs in worker processes.
5. **Unbounded JSON float-to-int assumptions:** Godot's `JSON.parse()` decodes every JSON number as IEEE-754 64-bit `float`. Without an explicit `2^53` integer-ceiling and string-encoding contract, 64-bit seeds/hashes/IDs silently lose low bits and `schema_version` / save-version checks mishandle floats, `NaN`, or `INF`.
6. **Accessor crashes & presentation creep on `GameData`:** `GameData` has `61` public methods including `5` player-facing formatting helpers (with hardcoded English `"%s years %s"` at `game_data.gd:173`), `14` methods with unguarded GDScript 2.0 `Dictionary` dot-access, empty-array `clampi(..., 0, -1)` crashes, and an ambiguous `0` unknown sentinel in `cong_phap_tier_rank()` that collides with valid rank `0` (`"hoang"`).

### Constraints
- **Pure Foundation layering:** `DataRegistry` (`src/core/data/data_registry.gd`) must depend only on Godot built-ins (`RefCounted`, `DirAccess`, `FileAccess`, `JSON`) — zero gameplay, WorldDB, UI, or `Node` dependencies (`docs/architecture/architecture.md` Module Ownership).
- **Pre-session mutability must remain intact:** Live pre-session mutators (`terminal_main.gd` `--set`, `map_screen.gd:170-173` `--ratings-off`, `tests/framework/test_fixtures.gd:12-25`, isolated `set_file()` test fixtures, and four `tools/balance/` scripts) must continue mutating in-memory config strictly *before* session/worker handoff.
- **Localization `0`-byte `data.bin` exclusion (`design/gdd/localization.md` Rule 6):** Tier-2 locale overlays under `assets/data/l10n/<locale>/` must never be loaded into `DataRegistry._files` or serialized into `data.bin`.
- **Binary Variant fidelity for rating workers (ADR-0003 D13):** Worker processes must receive exact IEEE-754 floats via `store_var()`/`get_var()`, never re-parsed JSON.
- **Deterministic headless execution (`TR-sim-001`):** Load order, error ordering, index construction, and duplicate-ID resolution must be identical across Windows NTFS, Linux/macOS filesystems, and Godot `.pck` exports.

### Requirements
- Satisfy all ratified contracts and acceptance criteria in `design/gdd/data-driven-config.md` (`AC-DC-01` through `AC-DC-20`, OQ #1–#5 Option A).
- Co-satisfy `TR-effects-001` ("Effects are validated JSON records", shared with `ADR-0001`: envelope validation and single-reader delivery via `DataRegistry`/`GameData`; semantic validation via offline `--check` and combat loaders) and establish Foundation config TR coverage (`Data-Driven Config #1`) for `/architecture-review`.
- Preserve `<= 16.55 MB` (`15.78 MiB`) worker snapshot budget (zero growth from localization overlays) and zero hot-path deep-copy overhead on `GameData` lookups.
- Guarantee zero silent `EncodedObjectAsID` leakage across `data.bin` IPC boundaries and zero data races across `BackgroundCall` and `WorkerThreadPool`.

## Decision

### 1. Two-Layer Architecture Split (`DataRegistry` Foundation vs. `GameData` Lean Facade)
1. **`DataRegistry` (`src/core/data/data_registry.gd`) stays pure Foundation:**
   - Owns flat-directory discovery (`DirAccess.get_files_at(dir_path)`), JSON parsing, error accumulation, lightweight envelope validation, pure-JSON value validation, in-memory fixture injection (`set_file`), cross-process raw map export/import (`files`/`from_files`), and recursive read-only freezing (`freeze`).
   - Strictly **never traverses subdirectories**. This guarantees by construction that `#34` Localization's Tier-2 overlays under `assets/data/l10n/<locale>/` (`design/gdd/localization.md` Rule 6, `ADR-0010`) add **`0` bytes** to `_files` and `data.bin`.
   - Carries zero domain knowledge, zero `Node`/scene/autoload dependencies, and zero gameplay formatting logic.
2. **`GameData` (`src/gameplay/game_data.gd`) stays a lean Gameplay Facade (`#1` OQ #4 Option A):**
   - Owns the `registry: DataRegistry` reference, `10` eager O(1) ID index dictionaries rebuilt in `setup()` (`_realm_index`, `_herbs`, `_recipes`, `_materials`, `_artifact_bases`, `_named_items`, `_variants`, `_origins`, `_archetypes`, `_place_types`), raw passthrough `file(file_id)`, and existing cross-system typed accessors (`21` legacy files).
   - **No wrapper sprawl:** All newer data files (`46` of `67` files today, plus any future files) are accessed via `gd.file("<file_id>")`. Adding new typed methods to `GameData` is permitted **only** when multiple systems share a derived O(1) ID index or canonical cross-system lookup.
   - **Display-helper relocation (closed by `#34` Localization, `ADR-0010`):** `GameData`'s `5` presentation helpers (`stat_name`, `format_mod`, `grade_name`, `element_name`, `element_label`, plus private `_signed`) relocate out of `GameData` into `LocaleFormat`/`Loc` (`design/gdd/localization.md` Rule 11). `GameData` retains only data-layer precision lookup (`stat_precision()`, hardened with a `> 0.0` fallback guard).

### 2. Single-Reader Rule & `CombatConstants` Unification
1. **Single-reader invariant (`AC-DC-15`, OQ #4 Option A):** Every runtime **content read** of `res://assets/data/*.json` under `src/` **must** pass through `DataRegistry` / `GameData`. Direct `FileAccess.open`, `FileAccess.get_file_as_string`, or `FileAccess.get_file_as_bytes` reads targeting `res://assets/data/*.json` anywhere else under `src/` are forbidden and blocked by an automated static scan test.
2. **Required live migrations:**
   - **`CombatConstants` (`src/gameplay/combat/fight/combat_constants.gd`):** Standardize on `CombatConstants.from_game_data(gd)` (`:187-193`) and `CombatConstants.from_dict(d)` (`:197-312`). Migrate the `24` test call sites across `6` test files (`tests/parity/combat_parity_test.gd`, `tests/performance/combat/combat_bench.gd`, `tests/unit/combat/fighter_compiler_test.gd`, `tests/unit/combat/fight_depth_test.gd`, `tests/unit/combat/fight_effects_test.gd`, `tests/unit/combat/fight_mechanisms_test.gd`) to `CombatConstants.from_game_data(TestFixtures.game_data())` (or an explicit `GameData` fixture), then remove `DEFAULT_PATH` (`:18`) and `CombatConstants.load_file()` (`:171-182`).
   - **`GameMenu` (`src/ui/windows/game_menu.gd:78-82`):** Eliminate `_menu_cfg()`'s direct `FileAccess.get_file_as_string("res://assets/data/ui_windows.json")` read (and mutable static `_cfg_cache`); pass the `"menu"` config sub-dictionary from `MapScreen`'s loaded `gd.file("ui_windows")`.
   - **`CharacterWindow` (`src/ui/windows/character_window.gd:1565-1573`):** Eliminate `_ensure_talent_tiers()`'s direct `FileAccess.get_file_as_string("res://assets/data/traits.json")` read; inject the traits table (or precomputed tier map) from `GameData` / `GameQuery` at window configuration time.
3. **Explicit non-violations (outside scope of the single-reader scan):**
   - Metadata-only `FileAccess.get_modified_time()` test-cache signature scan in `src/ui/greybox/map_screen.gd:666-678` (never reads JSON content).
   - Binary grid files read by `ContinentGrid.load_file()` (`.bin`, not `assets/data/*.json`).
   - Non-`assets/data/` UI asset manifests (`assets/icons/`, `assets/map/`, `assets/portraits/`, `assets/ui/`).
   - Persistent player/profile/cache files under `user://` (`SaveStore`, `CodexStore`, `AchievementStore`, `PlayerSettings`, `OutlinerPins`, test world cache).

### 3. Fail-Fast Startup & Lightweight Runtime Schema Envelope (`#1` OQ #1 & OQ #2)
1. **Deterministic full-scan `DataRegistry.load_dir(dir_path)`:**
   - Clear both `errors` **and** `_files` at entry (`AC-DC-16`) so repeated loads never leak stale entries from an earlier directory.
   - Enumerate top-level files via `DirAccess.get_files_at(dir_path)`. If empty, append `"No files found in %s" % dir_path` and return `false`.
   - Sort filenames deterministically (`var sorted := Array(names); sorted.sort()`) before iteration so error lists are OS- and `.pck`-order independent.
   - Skip files not ending in `".json"` (case-sensitive). Track `var json_count := 0`; if `json_count == 0` after the loop, append `"No JSON files found in %s" % dir_path` and return `false` (`AC-DC-17`).
   - Scan **every** `.json` file without aborting early, accumulating all errors in one pass (`errors.is_empty()` return).
   - **Fix `null`-root silent-skip defect (`AC-DC-02b`):** Distinguish a `load_json_file()` open/parse failure (which incremented `errors.size()`) from a syntactically valid JSON `null` root (`json.parse("null") == OK` with `json.data == null`). Any root where `typeof(parsed) != TYPE_DICTIONARY` — including `null`, arrays, numbers, strings, and booleans — appends `"%s: top level must be an object" % path`, excludes the file from `_files`, and causes `load_dir()` to return `false`.
2. **Lightweight runtime `schema_version` envelope check (`AC-DC-12b`, `AC-DC-12c`):**
   - Every file loaded via `load_dir()` must contain key `"schema_version"` satisfying exact whole-number bounds `[1, 2^53]`:
     ```gdscript
     static func is_json_int(v: Variant) -> bool:
         if typeof(v) == TYPE_INT:
             return v >= -9007199254740992 and v <= 9007199254740992
         if typeof(v) == TYPE_FLOAT:
             var f: float = float(v)
             return is_finite(f) and f >= -9007199254740992.0 and f <= 9007199254740992.0 and floor(f) == f
         return false
     ```
     For `schema_version`: `parsed.has("schema_version") and is_json_int(parsed["schema_version"]) and float(parsed["schema_version"]) >= 1.0`.
   - Failure appends `"%s: missing or invalid schema_version (expected integer >= 1)" % path` to `errors`, excludes the file from `_files`, and continues scanning.
   - `assets/data/combat_effects.json` and `assets/data/ui_terms.json` gain `"schema_version": 1` (coordinated with `design/gdd/localization.md` Rules 6 & 13 and `TR-effects-001`).
   - **`DataRegistry.set_file()` is explicitly exempt** from `schema_version` validation so isolated unit tests can inject minimal fixtures without boilerplate headers.
   - **Save-refusal version-header guard (ADR-0011 coordination):** When `load_dir()` loads `"provinces"` or `"world_history"`, offline `--check` exporters and `GameData` startup validation verify `provinces_version >= 1` and `world_data_version >= 1` (exact JSON integer) so an accidental `0` cannot silently disable ADR-0008 / ADR-0009 save-compatibility refusal gates (isolated minimal unit fixtures without those files remain unaffected).
3. **Schema-trust boundary (offline `--check` + domain validators):**
   - `DataRegistry` validates **envelope safety only** (file readability, JSON syntax, top-level `Dictionary`, `schema_version`, and JSON-pure values).
   - Deep structural schemas, cross-file ID integrity, balance bounds, and Effect/Modifier vocabularies live in offline `--check` exporters/linters (`tools/design/**`) and domain consumer validators (e.g., `CombatConstants.from_game_data(gd)` validating `REQUIRED_K`, `STATUS`, and 5-realm arrays).
4. **`GameData.load_from()` short-circuit & universal frontend fail-fast (`AC-DC-08`, `AC-DC-13`):**
   - When `reg.load_dir(dir)` returns `false`, `GameData.load_from(dir)` **must** assign `gd.registry = reg` and return `gd` immediately **without** calling `gd.setup(reg)` (zero secondary crashes or spurious `setup()` warnings).
   - Every frontend checks `gd.registry.errors` immediately after `GameData.load_from()` (supporting an injectable `--data-dir <path>` seam for integration testing):
     - **Debug Terminal (`src/debug_terminal/terminal_main.gd:22-26`):** prints every error to stderr and exits with code `1`.
     - **Game UI (`src/ui/greybox/map_screen.gd:139`):** halts before `RosewoodTheme.build` and `_new_game`, displays an unthemed built-in fallback fatal-error `PanelContainer` listing every entry in `gd.registry.errors` (safe even when `ui_hud.json` failed), keeps `_job_kind == ""` and `session == null`, and exits non-zero in automated modes (`--demo`, `--shot-and-quit`).

### 4. JSON Numeric Typing & `2^53` Exact-Integer Ceiling
1. **No implicit coercion in `DataRegistry`:** Godot 4.7.1's `JSON.parse()` decodes every JSON number as 64-bit IEEE-754 `float`. `DataRegistry` stores parsed numbers untouched without speculative float-to-int rewriting (which would corrupt intentional float parameters or diverge from `CombatConstants` / `ADR-0011` expectations).
2. **Consumer casting contract:** Consumers convert with `int()` where Godot requires `TYPE_INT` (array indices, realm/tier ranks, capability IDs, loop bounds, dictionary integer keys).
3. **`2^53` (`9,007,199,254,740,992`) exact-integer ceiling (`ADR-0011` alignment):** Because 64-bit `float` loses unit precision above `2^53`, any 64-bit hash, RNG seed, timestamp, or large identifier exceeding `2^53` **must** be serialized as a JSON `String` and parsed via `.is_valid_int()` / `.to_int()`. Exact-integer validators (`schema_version`, save `version`, `provinces_version`, `world_data_version`) must use `DataRegistry.is_json_int()` rather than raw `int()` truncation or `is_equal_approx()`.

### 5. Pre-Session Mutation Lifecycle & Recursive Post-Order `make_read_only()` Freeze (`#1` OQ #3 + Probe #2)
1. **Canonical 5-stage lifecycle:**
   `1. Load (DataRegistry.load_dir)` → `2. Validate (errors.is_empty())` → `3. Pre-Session Overrides` → `4. Index Rebuild (GameData.setup)` → `5. Freeze (gd.freeze()) & Read-Only Handoff`.
2. **Explicit freeze at handoff (not inside `load_from()`):**
   - `GameData.load_from()` returns a **mutable** `GameData` so all legitimate pre-session mutators continue working unchanged:
     1. `src/debug_terminal/terminal_main.gd:27-32, 82-103` (`--set` overrides — hardened to check `has_file()`, validate value types against existing keys, reject trailing `--set`, run pure-JSON validation, and call `gd.setup(gd.registry)` once after the loop before `gd.freeze()` and `TerminalApp.new()`).
     2. `src/ui/greybox/map_screen.gd:170-173` (`--ratings-off` mutating `combat_rankings["enabled"] = false` before `gd.freeze()` and `_job.start(_new_game.bind(seed_v))`).
     3. `tests/framework/test_fixtures.gd:12-25` (one-time init of static `_gd`, calling `gd.freeze()` at the end of initialization so no individual unit test can corrupt the shared singleton).
     4. `DataRegistry.set_file()` in isolated unit tests (tests call `gd.setup(reg)` and optionally `gd.freeze()` when exercising immutability).
     5. Offline Balance Simulation Harness (`#33`) probes (`tools/balance/autoplay.gd:50-57`, `npc_cohort.gd:14-16`, `world_census.gd:16-19`, `world_sim.gd:27-28`), which mutate `world_cultivators*` / `combat_rankings["enabled"]` before constructing `GameSession` / `WorldBuilder`.
   - `GameSession._init()` and `RatingWorkerPool._prepare()` **must** ensure `gd.freeze()` has been called before spawning `BackgroundCall`, `WorkerThreadPool`, or worker processes (calling `freeze()` is idempotent).
3. **Recursive post-order freeze (Empirical Godot 4.7.1 Probe #2):**
   - Probe #2 (`godot-471-api-probes-2026-11-29.md:86-121`) empirically confirmed on Godot 4.7.1 that `Dictionary.make_read_only()` and `Array.make_read_only()` are **strictly shallow** (top-level only; nested containers remain mutable).
   - Therefore `DataRegistry.freeze()` **must** walk `_files` recursively in **post-order** (freeze every child `Dictionary`/`Array` before calling `make_read_only()` on its parent container, terminating at `_files.make_read_only()`), and `GameData.freeze()` calls `registry.freeze()` followed by `make_read_only()` on all `10` index dictionaries (`_realm_index`, `_herbs`, `_recipes`, `_materials`, `_artifact_bases`, `_named_items`, `_variants`, `_origins`, `_archetypes`, `_place_types`).
   - **Verified 4.7.1 behavior:**
     - Attempting `d[k] = v` or `a[i] = v` on a frozen container aborts the GDScript function with `SCRIPT ERROR: Invalid assignment on read-only value`, catching accidental post-handoff writes immediately in tests and play. (`a.append(x)` logs `ERROR: Array is in read-only state` and leaves the array unchanged.)
     - Once frozen, `DataRegistry.set_file()` and `DataRegistry.load_dir()` must reject mutation (guarding `if is_frozen(): push_error(...); return`).
     - Calling `duplicate(true)` on a frozen `Dictionary` yields a fully mutable copy (for callers that genuinely need a mutable scratch copy).
     - Serializing a recursively frozen `_files` via `FileAccess.store_var()` succeeds (`ret == true`), and deserializing via `FileAccess.get_var(false)` yields a **mutable** tree (`is_read_only() == false` at all depths); therefore `RatingWorker._run()` (`src/gameplay/combat/ranking/rating_worker.gd:63-64`) **must** call `gd.freeze()` immediately after `gd.setup(DataRegistry.from_files(files))`.

### 6. Cross-Process `data.bin` Worker Snapshot Contract (`16.55 MB` Budget + Probes #2 & #3)
1. **Pure-JSON value guard (Closing the Godot 4.7.1 `EncodedObjectAsID` security/corruption gotcha):**
   - Empirical Probe #3 (`godot-471-api-probes-2026-11-29.md:124-180`) revealed a critical Godot 4.7.1 marshalling behavior: `FileAccess.store_var(v, false)` does **not** reject `Object` / `RefCounted` / `Resource` values — it silently encodes their raw 64-bit instance ID as `EncodedObjectAsID` — and `FileAccess.get_var(false)` **does not reject `EncodedObjectAsID`**, returning a dangling `<EncodedObjectAsID#...>` object with `err == 0`! (`get_var(false)` raises `ERR_UNAUTHORIZED` only when serialized with `full_objects = true`.)
   - **Mandatory defense:** `DataRegistry` provides `static func validate_json_value(v: Variant, path: String = "") -> String`, recursively accepting **only** `TYPE_NIL`, `TYPE_BOOL`, `TYPE_INT`, `TYPE_FLOAT`, `TYPE_STRING`, `TYPE_ARRAY`, and `TYPE_DICTIONARY` (with `TYPE_STRING` keys inside dictionaries, rejecting any `TYPE_OBJECT`, `Callable`, `Signal`, `RID`, or Godot vector/color object).
   - Enforcement points:
     1. `DataRegistry.set_file()` validates `content` via `validate_json_value()` (rejecting non-JSON values with `push_error` rather than poisoning `_files`).
     2. `terminal_main.apply_override()` only assigns JSON-parsed primitives/containers (never `TYPE_OBJECT`).
     3. `RatingWorkerPool._prepare()` calls `DataRegistry.validate_json_value(_gd.registry.files())` **before** `store_var()`; any non-empty error aborts `_prepare()` cleanly (falling back to `WorkerThreadPool`).
     4. `RatingWorker._run()` verifies `files is Dictionary` and `DataRegistry.validate_json_value(files) == ""` after `_read(data_file)` (rejecting any unexpected `EncodedObjectAsID` or corrupt payload with non-zero exit code `5`).
2. **Atomic `data.bin` write contract (`AC-DC-20`):**
   - `RatingWorkerPool._prepare()` (`src/gameplay/combat/ranking/rating_worker_pool.gd:215-228`) **must**:
     1. Ensure `_gd.freeze()` has been called and `validate_json_value(_gd.registry.files()) == ""`.
     2. Write to `var target := _root.path_join("data.bin")` via `var tmp := target + ".tmp"`.
     3. Open `tmp` with `FileAccess.WRITE`, check **`var wrote: bool = f.store_var(_gd.registry.files(), false)`** (explicit `full_objects = false`, verifying Godot 4.4+ `bool` return), call `f.flush()`, verify `var ferr: int = f.get_error()`, and call `f.close()`.
     4. If `not wrote or ferr != OK`: remove `tmp`, leave `_data_file == ""`, and return `false`.
     5. Commit via `DirAccess.rename_absolute(tmp, target) == OK`. On failure: remove `tmp`, leave `_data_file == ""`, and return `false`.
     6. Assign `_data_file = target` **only after** `rename_absolute()` succeeds.
   - Apply the same `store_var() -> bool` + `flush()` + `get_error() == OK` + `.tmp` cleanup discipline to `batch.bin` (`rating_worker_pool.gd:100`), `job_<k>.bin` (`rating_worker_pool.gd:134-136`), and `RatingWorker._write()` (`rating_worker.gd:41-48`).
   - Support an injectable write/rename seam on `RatingWorkerPool` so `AC-DC-20` fault-injection tests run deterministically.
3. **`16.55 MB` (`15.78 MiB`) snapshot size policy (Full Snapshot Retained for Milestone 0):**
   - Current footprint: `67` top-level JSON files (`12.36 MiB` / `12.97 MB` raw JSON) serialize to `~16.55 MB` (`15.78 MiB`) uncompressed `data.bin`, written **once per session pool** and shared across all batches/waves (`for_batch()` reuses `_data_file`). Roughly `7.14 MiB` (`~7.5 MB` raw JSON: `world_history.json` `3.49 MiB`, `world_provinces.json` `1.60 MiB`, `world_continent.json` `1.31 MiB`, `world_place_lore.json` `0.74 MiB`) is world/lore data unused by `RatingWorker`.
   - **Decision:** Keep the **complete** `_gd.registry.files()` snapshot in `data.bin` for Phase C Milestone 0 (with strict `0`-byte exclusion of `assets/data/l10n/`). Workers start once per season batch (ADR-0003 D13) and load `data.bin` once per batch (`load_s` is a tiny fraction of the `~50 s` batch budget); sending the full map guarantees workers can never fail with missing-file drift when `FighterCompiler` or `RatingService` adds a config dependency.
   - **Deferred optimization gate:** Snapshot allowlist pruning (excluding world/lore files from `data.bin`) is permitted only if release-export profiling shows `wave_stats.load_s_max > 0.5 s` per batch, and **must** use an explicit positive allowlist tested by full worker-vs-thread parity (`tests/unit/ranking/rating_workers_test.gd`).

### 7. `GameData` Accessor Hardening & Hygiene
1. **`setup()` hygiene (`AC-DC-08`, `AC-DC-14b`, `AC-DC-18`):**
   - Guard `reg == null` (clear all `10` index dicts and return).
   - Clear `_realm_index` at entry alongside rebuilding the other `9` dicts.
   - Check `reg.has_file(id)` before indexing each collection so minimal unit-test fixtures emit zero spurious `push_warning` backtraces.
   - Guard `_realm_index` and `_index()` against non-`Dictionary` elements or elements missing `"id"` (emit `push_warning`, skip safely) and duplicate `"id"` values (emit `push_warning` naming the duplicate ID, deterministically retain the **first** entry).
2. **Safe fallbacks & sentinel fix (`AC-DC-08`, `AC-DC-19`):**
   - Guard empty arrays before `clampi(index, 0, arr.size() - 1)` in `realm()`, `realm_label()`, `artifact_grade()`, `artifact_tier()`, and `cong_phap_tier()` (returning `{}` / `""`, with `stage_count()` returning `0` and `realm_budget()` returning `{}`).
   - Replace all `14` unguarded GDScript 2.0 `Dictionary` dot-access sites in `game_data.gd` with safe `.get(...)` lookups (and handle explicit JSON `null` values where `dict.get("k", {})` returns `null`).
   - Change `cong_phap_tier_rank()` unknown sentinel from `0` to **`-1`** (eliminating collision with valid rank `0` `"hoang"`), updating callers at `src/gameplay/session/game_session.gd:382` and `:4301` to handle `-1` explicitly (`maxi(0, rank)`).
   - Validate `stat_precision(stat) > 0.0` (falling back to `0.01` on invalid `<= 0.0` or non-finite values).

### Architecture Diagram
```text
assets/data/*.json (67 top-level files; flat scan ONLY)
  [assets/data/l10n/<locale>/*.json STRICTLY EXCLUDED -> 0 bytes in _files & data.bin]
        │
        ▼ (1) Load + Validate (sorted, full-scan, TYPE_DICTIONARY, schema_version in [1..2^53], JSON-only)
  DataRegistry  [Foundation: src/core/data/data_registry.gd]
        │  errors non-empty? ──► GameData.load_from() short-circuits (no setup())
        │                        ├─ terminal_main.gd -> stderr + exit 1
        │                        └─ map_screen.gd    -> unthemed fatal error panel + non-zero exit
        ▼ (2) Pre-Session Overrides (mutable window ONLY)
  Mutators: --set (terminal_main) | --ratings-off (map_screen) | TestFixtures init | tools/balance/* | set_file()
        │
        ▼ (3) Index Rebuild (clears _realm_index + 9 maps; safe id checks; has_file() guards)
  GameData      [Gameplay Facade: src/gameplay/game_data.gd]
        │       (10 O(1) indexes + gd.file() + CombatConstants.from_game_data(gd);
        │        5 display helpers relocate to LocaleFormat/Loc per ADR-0010)
        ▼ (4) Explicit Recursive Post-Order Freeze: gd.freeze()
        │     _freeze_recursive(_files) + 10 index dicts make_read_only()
        ├──────────────────────────────┬────────────────────────────────────────┐
        ▼ Lock-free read-only          ▼ Lock-free read-only                    ▼ Cross-process IPC (once/pool)
  Main UI Thread +              WorkerThreadPool fallback                RatingWorkerPool._prepare()
  BackgroundCall (ADR-0006)     (ADR-0003 D13)                            1. validate_json_value(_files)
  GameSession / StatSheet /                                               2. store_var(_files, false) -> bool
  WorldTicker / GameQuery                                                 3. flush() + get_error()==OK + close()
                                                                          4. data.bin.tmp -> rename -> data.bin
                                                                                    │
                                                                                    ▼
                                                                         RatingWorker._run() (child process)
                                                                          1. get_var(false) + validate_json_value()
                                                                          2. DataRegistry.from_files() + gd.setup()
                                                                          3. gd.freeze() (re-freeze mutable copy)
```

### Key Interfaces
```gdscript
# Foundation: src/core/data/data_registry.gd
class_name DataRegistry
extends RefCounted

var errors: PackedStringArray

func load_dir(dir_path: String) -> bool                 # Clears _files & errors; sorted flat *.json scan; rejects null/non-Dict/bad schema_version
func load_json_file(path: String) -> Variant            # Appends open/parse error; distinguishes parse failure from valid JSON null
func set_file(file_id: String, content: Dictionary) -> void  # Fixture injection; exempt from schema_version; rejects frozen or non-JSON values
func has_file(file_id: String) -> bool                  # Silent membership check
func get_file(file_id: String) -> Dictionary            # Returns live Dict (read-only after freeze), or warns + {}
func files() -> Dictionary                              # Returns _files map for RatingWorkerPool snapshot
static func from_files(files_v: Dictionary) -> DataRegistry  # Wraps validated file_id -> Dictionary map
func freeze() -> void                                   # Idempotent post-order recursive make_read_only() on _files
func is_frozen() -> bool                                # True after freeze()

static func is_json_int(v: Variant) -> bool             # Exact whole number in [-2^53, 2^53], finite, int or float
static func validate_json_value(v: Variant, path: String = "") -> String  # "" if pure JSON types only; rejects TYPE_OBJECT (EncodedObjectAsID guard)

# Gameplay Facade: src/gameplay/game_data.gd
class_name GameData
extends RefCounted

const DEFAULT_DIR := "res://assets/data"
var registry: DataRegistry

static func load_from(dir: String = DEFAULT_DIR) -> GameData  # Short-circuits setup() if reg.load_dir(dir) fails
func setup(reg: DataRegistry) -> void                   # Guards reg==null; clears _realm_index; rebuilds 10 indexes with has_file() & id guards
func freeze() -> void                                   # Freezes registry recursively + all 10 index dicts (idempotent)
func is_frozen() -> bool
func file(file_id: String) -> Dictionary                # Preferred accessor for all new/non-indexed data files
func cong_phap_tier_rank(tier_id: String) -> int        # Returns -1 when unknown (was 0)
func stat_precision(stat: String) -> float              # Guaranteed > 0.0 (fallback 0.01)

# Unified Combat Constants: src/gameplay/combat/fight/combat_constants.gd
static func from_game_data(gd: GameData) -> CombatConstants   # Sole runtime loader (load_file() retired)
static func from_dict(d: Dictionary) -> CombatConstants       # Domain validator (REQUIRED_K, STATUS, 5-realm arrays)
```

### Implementation Guidelines
- **Foundation isolation:** `DataRegistry` **must never** import gameplay classes, `WorldDB`, UI controls, or localization catalogs, and **must never** traverse subdirectories of `assets/data/`.
- **Single-reader enforcement:** Gameplay, combat, and UI scripts under `src/` **must** read `assets/data/*.json` exclusively through `GameData` (`gd.file()` or existing shared accessors). Code under `src/` **must never** open `res://assets/data/*.json` via `FileAccess` outside `src/core/data/data_registry.gd` (`AC-DC-15`).
- **Fail-fast boot:** `GameData.load_from()` **must never** run `setup()` when `reg.load_dir()` returns `false`. Every frontend entry point (`terminal_main.gd`, `map_screen.gd`) **must** check `gd.registry.errors` immediately after `load_from()` and refuse to boot if non-empty.
- **Schema envelope:** Every JSON file committed to `assets/data/` **must** have a top-level JSON object root and an exact whole-number `"schema_version"` in `[1, 2^53]`. `DataRegistry.set_file()` **must** remain exempt from `schema_version` so unit-test fixtures stay minimal.
- **JSON numbers & `2^53`:** `DataRegistry` **must never** silently rewrite parsed JSON floats to ints. Any 64-bit integer, seed, or hash exceeding `2^53` (`9,007,199,254,740,992`) **must** be stored as a JSON string. Exact-integer checks **must** use `DataRegistry.is_json_int()`.
- **Pre-session mutation & freeze:** All config overrides (`--set`, `--ratings-off`, `TestFixtures` init, `tools/balance/*`, `set_file()`) **must** execute strictly before `gd.setup()` rebuild and `gd.freeze()`. No script **must** mutate `GameData`, `DataRegistry`, or any nested container after `gd.freeze()`.
- **Recursive post-order freeze:** `DataRegistry.freeze()` **must** freeze child `Dictionary`/`Array` values **before** calling `make_read_only()` on their parent container (because Godot 4.7.1 `make_read_only()` is shallow). `RatingWorker._run()` **must** call `gd.freeze()` after `DataRegistry.from_files()`.
- **Pure-JSON & atomic worker snapshots:** Callers **must never** insert a Godot `Object`, `RefCounted`, or `Resource` into `_files`. `RatingWorkerPool._prepare()` **must** run `DataRegistry.validate_json_value()`, check `FileAccess.store_var(..., false) == true`, call `flush()`, verify `get_error() == OK`, close, atomically rename `data.bin.tmp` → `data.bin`, clean up `.tmp` on failure, and assign `_data_file` only after the rename succeeds.
- **Lean `GameData`:** New JSON files **must** be consumed via `gd.file("<stem>")` unless multiple systems require a shared O(1) ID index. Player-facing display helpers **must** live in `LocaleFormat`/`Loc` (`ADR-0010`), not `GameData`.

## Alternatives Considered

### Alternative 1: Return Deep Copies (`duplicate(true)`) from `GameData.file()` / `DataRegistry.get_file()`
- **Description**: Keep `_files` mutable internally and return `.duplicate(true)` on every `get_file()` call to protect concurrent threads.
- **Pros**: Callers cannot mutate shared state; no explicit `freeze()` lifecycle step needed.
- **Cons**: Copying multi-megabyte tables (`world_history.json` `3.49 MiB`, `dao_do_map.json` `1.35 MiB`, `combat_library.json` `1.35 MiB`) on hot lookups causes severe CPU and GC/allocation spikes across the 5,000-cultivator tick and UI refreshes.
- **Rejection Reason**: Rejected by OQ #3 Option A ratification (2026-11-29). Recursive `make_read_only()` provides hard runtime enforcement with **zero** lookup-time copy overhead.

### Alternative 2: Full Structural Schema Validation Inside `DataRegistry.load_dir()`
- **Description**: Embed a JSON Schema validator inside `DataRegistry` to validate every field, type, range, and cross-file ID reference of all `67` files on every game startup.
- **Pros**: Catches all malformed mod/hand-edited data at runtime boot before any system reads it.
- **Cons**: Duplicates the offline Python `--check` exporter/linter validation rules in GDScript, couples Foundation `DataRegistry` to every domain schema, and adds startup latency across `12.36 MiB` of JSON.
- **Rejection Reason**: Rejected by OQ #2 Option A ratification (2026-11-29). Lightweight envelope validation in `DataRegistry` + offline `--check` scripts + domain consumer validators (`CombatConstants.from_game_data()`) keeps Foundation decoupled and startup fast.

### Alternative 3: Immediate Allowlist Pruning or Compression of `data.bin`
- **Description**: Strip world/lore files (`~7.14 MiB` raw JSON) or Zstd-compress `data.bin` in `RatingWorkerPool._prepare()` immediately in Milestone 0.
- **Pros**: Shrinks `data.bin` from `~16.55 MB` (`15.78 MiB`) to `~8–9 MB` (or smaller if compressed).
- **Cons**: Introduces a manual file allowlist that can silently break worker processes whenever `FighterCompiler` or `RatingService` reads a new config file, while `data.bin` is already written only once per session pool and loaded once per `~50 s` batch.
- **Rejection Reason**: Deferred behind a profiling trigger (`load_s_max > 0.5 s`). Retaining the full validated snapshot preserves parity with zero maintenance burden while `assets/data/l10n/` stays strictly excluded (`0`-byte delta).

### Alternative 4: Keep Read-Only Discipline by Convention Only (No `make_read_only()`)
- **Description**: Document that `GameData` is read-only after handoff without calling `make_read_only()`.
- **Pros**: Zero implementation work in `DataRegistry`.
- **Cons**: Any accidental mutation during `BackgroundCall` or `WorkerThreadPool` produces silent nondeterministic memory corruption or intermittent crashes instead of an immediate `SCRIPT ERROR` during testing.
- **Rejection Reason**: Rejected by OQ #3 Option A ratification (2026-11-29).

## Consequences

### Positive
- **Hard runtime thread safety:** Accidental post-handoff writes fail loudly with `SCRIPT ERROR` across every depth of `_files` and all `10` `GameData` index dictionaries, with zero hot-path copy cost.
- **No silent corruption:** Every broken JSON file, `null` root, or missing `schema_version` surfaces cleanly in one sorted pass and halts both Debug Terminal and Game UI before partial state can crash theme building or world generation.
- **Closed 4.7.1 IPC security/corruption hole:** `validate_json_value()` prevents `Object`/`RefCounted` leaks from silently turning into dangling `EncodedObjectAsID` handles inside `RatingWorker` processes, and atomic `.tmp` + rename eliminates half-written `data.bin` crashes.
- **Single source of truth:** Eliminating direct `FileAccess` bypasses (`CombatConstants.load_file()`, `game_menu.gd:80`, `character_window.gd:1569-1571`) ensures CLI `--set` overrides, unit-test fixtures, and worker snapshots govern 100% of `assets/data/*.json` content.
- **Clean `#34` Localization seam:** Flat-directory scanning keeps `assets/data/l10n/<locale>/` strictly out of `_files` and `data.bin`, and relocating the `5` display helpers clears presentation strings out of `GameData`.

### Negative
- **One-time migration effort:** `24` test call sites across `6` test files must migrate off `CombatConstants.load_file()`, `game_menu.gd` and `character_window.gd` must receive config via `GameData`/`GameQuery`, and `game_session.gd:382, 4301` must handle `cong_phap_tier_rank() == -1`.
- **Strict pre-handoff discipline:** Any new test or balance script that mutates loaded config must do so before `gd.freeze()` (or on an isolated `DataRegistry` / `.duplicate(true)` copy).
- **One-time recursive walk cost at handoff:** `freeze()` and `validate_json_value()` traverse the loaded JSON tree once at startup / pool preparation (milliseconds, once per session).

## Risks
- **Godot 4.7.1 `make_read_only()` shallow trap & `append()` non-abort behavior:** Calling `make_read_only()` only on the root dict leaves nested tables writable, and `Array.append()` on a read-only array logs `ERROR` without aborting the function (Probe #2). *Mitigation:* Post-order recursive `_freeze_recursive()` verified by a dedicated multi-depth unit test (`AC-DC-14b`) asserting both `is_read_only() == true` on leaf arrays/dicts and no mutation after `append()` / index assignment.
- **Godot 4.7.1 `store_var(..., false)` / `get_var(false)` `EncodedObjectAsID` silent passthrough:** Relying on `allow_objects = false` alone does NOT block `RefCounted` / `Object` leaks (Probe #3). *Mitigation:* Mandatory `DataRegistry.validate_json_value()` on `set_file()`, before `store_var()` in `RatingWorkerPool._prepare()`, and after `get_var(false)` in `RatingWorker._run()`, covered by a dedicated unit test injecting a `RefCounted`.
- **Newly introduced direct `FileAccess` bypasses (such as `character_window.gd:1569-1571`):** UI windows can easily reintroduce direct JSON reads during rapid iteration. *Mitigation:* BLOCKING automated static scan test (`AC-DC-15`) running in CI over `src/**/*.gd`.
- **Stale `.pck` export presets (`export_presets.cfg` untracked; `build/bench/combat_bench.pck` carries `47` stale JSONs):** `[preset.1] "Windows Desktop"` already verified `67/67` JSON files load from `TenThousandDaos.pck` (`export-probe-2026-11-29.md` §3a/3c) and has `reports/*, docs/*, addons/gdUnit4/*` excluded locally (`210.37 MB` saved, §4 addendum), but untracked presets or stale `.pck` files could regress if lost, and `FileAccess.get_modified_time("res://assets/data/...")` returns `0` inside `.pck` exports. *Mitigation:* Track the verified `[preset.1]` release export preset in git, re-verify `AC-DC-12a`/`AC-DC-12c` inside an exported build after `schema_version` hardening lands, and keep `map_screen.gd`'s mtime cache test-only.
- **Pre-session mutator breakage if `freeze()` fires too early:** Calling `freeze()` inside `GameData.load_from()` would break `--set`, `--ratings-off`, `TestFixtures`, and all `4` `tools/balance/` scripts. *Mitigation:* Freeze explicitly at session/worker handoff (`GameSession._init`, `RatingWorkerPool._prepare`, end of `TestFixtures.game_data()`, and `RatingWorker._run()`), never inside `load_from()`.

## GDD Requirements Addressed

| GDD System | Requirement | How This ADR Addresses It |
|------------|-------------|--------------------------|
| `design/gdd/data-driven-config.md` (`#1`) | Core Rules 1–6 (`AC-DC-01..03`, `02b`, `12a..12c`, `13`, `16`, `17`): flat scan, `null`-root rejection, `schema_version`, fail-fast frontends | Decisions 1 & 3 (`DataRegistry.load_dir()`, `GameData.load_from()` short-circuit, unthemed Game UI fatal error panel) |
| `design/gdd/data-driven-config.md` (`#1`) | Core Rule 7 (`AC-DC-11c`): JSON float typing & `2^53` ceiling | Decision 4 (`is_json_int()`, consumer `int()` casts, string encoding `> 2^53`) |
| `design/gdd/data-driven-config.md` (`#1`) | Core Rules 8–10 (`AC-DC-04..05`, `14a..14b`, `20`): fixture injection, worker `data.bin` snapshot security & atomic writes, pre-session mutators & post-handoff immutability | Decisions 5 & 6 (5-stage lifecycle, recursive post-order `freeze()`, `validate_json_value()`, atomic `data.bin.tmp` + rename) |
| `design/gdd/data-driven-config.md` (`#1`) | Core Rules 11–15 (`AC-DC-06..11b`, `15`, `18`, `19`): single-reader rule, lean `GameData`, safe indexing/clamping, `-1` unknown sentinel, display-helper relocation | Decisions 1, 2 & 7 (`CombatConstants` & UI bypass migrations, `setup()` & dot-access hardening) |
| `design/gdd/localization.md` (`#34`) | Rules 6, 11, & 13: `assets/data/l10n/<locale>/` `0`-byte exclusion from `_files`/`data.bin`, `schema_version: 1` on `ui_terms.json` & `combat_effects.json`, relocation of `5` display helpers | Decisions 1 & 3 (flat-directory scan invariant, envelope check, lean facade) |
| `design/gdd/effects.md` (`#41`, `TR-effects-001`) | `TR-effects-001`: Effects are validated JSON records | Decision 3 (`combat_effects.json` gains `schema_version: 1`; envelope validated on load; semantic checks in offline `--check` and combat loaders, paired with ADR-0001) |
| `design/gdd/power-rankings.md` (`#44`) | ADR-0003 Decision 13: worker processes receive exact coordinator data snapshot | Decision 6 (atomic `data.bin` write, `validate_json_value()`, worker `gd.freeze()`) |
| `design/gdd/save-load.md` (`#5`) | `ADR-0011` alignment: `2^53` integer-string rule, `is_json_int()`, positive `provinces_version` / `world_data_version` | Decisions 3 & 4 |
| `design/gdd/balance-harness.md` (`#33`) | Core Rule 4: `tools/balance/*.gd` pre-session overrides | Decision 5 (freeze at handoff, not inside `load_from()`) |

> **TR-Registry Note (for `/architecture-review`):** This ADR co-covers existing `TR-effects-001` (with `ADR-0001`) and establishes the Foundation configuration contract for `#1 Data-Driven Config` (to be registered as `TR-config-001` in `docs/architecture/tr-registry.yaml` on the next `/architecture-review` run: single-reader `GameData`, fail-fast envelope validation, recursive read-only freeze, and pure-JSON atomic `data.bin` worker snapshots).

## Performance Implications
- **CPU**:
  - `DataRegistry.load_dir()` sorting `67` filenames and checking `schema_version`: `< 0.5 ms` total at startup.
  - Recursive `freeze()` and `validate_json_value()` over `12.36 MiB` of parsed JSON dictionaries/arrays: one-time traversal at startup / worker pool `_prepare()` (low single-digit milliseconds); `0` per-lookup overhead thereafter (no runtime deep copies).
  - `GameData.setup()` adding `has_file()` guards reduces minimal-fixture test overhead by avoiding `9–10` GDScript 4.5+ backtrace warnings per test.
- **Memory**:
  - `make_read_only()` toggles a bit flag in-place on existing Godot `Dictionary`/`Array` instances: **`0` bytes** additional runtime RAM.
  - `data.bin` stays at `~16.55 MB` (`15.78 MiB`) uncompressed on disk under `user://rating_workers/<pid>_<id>/`, written once per session pool and swept after `STALE_S` (`3600 s`); `0` bytes added by `assets/data/l10n/` overlays.
- **Load Time**:
  - Negligible delta (`< 5 ms` startup for `schema_version` + `freeze()`). `RatingWorkerPool._prepare()` writes `data.bin.tmp` and renames atomically once per session pool; workers load `data.bin` once per batch and call `gd.freeze()` once (`< 5 ms`).
- **Network**: None (local filesystem and local IPC only).

## Migration Plan
1. **Data envelope alignment:** Add `"schema_version": 1` to `assets/data/combat_effects.json` and `assets/data/ui_terms.json` (`AC-DC-12c`).
2. **Harden `DataRegistry` (`src/core/data/data_registry.gd`):**
   - Clear `_files` on `load_dir()`, sort filenames, reject `null` roots (`AC-DC-02b`), reject non-JSON-only dirs (`AC-DC-17`), enforce `schema_version` via `is_json_int()` (`AC-DC-12b`), add `validate_json_value()` (`TYPE_OBJECT` guard), add post-order recursive `freeze()` / `is_frozen()`, guard `set_file()` against frozen or non-JSON inputs, and fix misplaced doc comment (`:48`).
3. **Harden `GameData` (`src/gameplay/game_data.gd`):**
   - Short-circuit `setup()` in `load_from()` on `load_dir()` failure (`AC-DC-08`); guard `setup(null)`; clear `_realm_index` on `setup()` (`AC-DC-14b`); add `has_file()` and missing/duplicate `id` checks (`AC-DC-18`); guard empty arrays and all `14` dot-access sites (`AC-DC-08`); add `freeze()` / `is_frozen()`; guard `stat_precision() > 0.0`; change `cong_phap_tier_rank()` unknown return to `-1` and update `src/gameplay/session/game_session.gd:382, 4301` (`AC-DC-19`).
4. **Enforce handoff freeze & harden frontends / CLI:**
   - Call `gd.freeze()` at the end of `TestFixtures.game_data()` (`tests/framework/test_fixtures.gd:25`), in `GameSession._init()`, and after `gd.setup()` in `RatingWorker._run()` (`rating_worker.gd:64`).
   - Add `--data-dir` seam to `terminal_main.gd` and `map_screen.gd`; add unthemed fatal-error panel + non-zero automated exit on `gd.registry.errors` in `map_screen.gd:139` (`AC-DC-13`); harden `terminal_main.gd` `--set` (use `has_file()`, validate value types, reject trailing `--set`, run `gd.setup(gd.registry)` + `gd.freeze()` after `--set` loop, `AC-DC-14b`).
5. **Harden worker snapshot IPC (`rating_worker_pool.gd` / `rating_worker.gd`):**
   - In `RatingWorkerPool._prepare()`, run `gd.freeze()` + `DataRegistry.validate_json_value()`, check `store_var(..., false) -> bool`, `flush()`, `get_error() == OK`, atomic `data.bin.tmp` + `rename_absolute()`, `.tmp` cleanup on failure, and assign `_data_file` only after rename succeeds (`AC-DC-20`). Apply `store_var()` return checks to `batch.bin`, `job_<k>.bin`, and `RatingWorker._write()`, and validate `files` in `RatingWorker._run()`.
6. **Enforce single-reader rule (`AC-DC-15`):**
   - Migrate `src/ui/windows/game_menu.gd:80` (`ui_windows.json`) and `src/ui/windows/character_window.gd:1569-1571` (`traits.json`) to injected `GameData` / `GameQuery` data.
   - Migrate the `24` test call sites across `6` files in `tests/` from `CombatConstants.load_file()` to `CombatConstants.from_game_data()`, then remove `CombatConstants.DEFAULT_PATH` and `CombatConstants.load_file()`.
7. **Relocate display helpers (coordinated with `ADR-0010`):** Move `stat_name`, `format_mod`, `grade_name`, `element_name`, `element_label` (and `_signed`) to `LocaleFormat`/`Loc` per `design/gdd/localization.md` Rule 11.
8. **Docs & export cleanup:** Track the verified `[preset.1] "Windows Desktop"` preset in `export_presets.cfg` (already verified loading `67/67` JSON files from `TenThousandDaos.pck` per `export-probe-2026-11-29.md` §3a/3c, with `reports/*, docs/*, addons/gdUnit4/*` excluded locally), retire stale `build/bench/combat_bench.pck`, update `docs/architecture/architecture.md:78, 80, 200`, and backfill missing JSON entries in `docs/data-schemas.md`.

## Validation Criteria
- **Dedicated Foundation unit suites:** New `tests/unit/core/data_registry_test.gd` and `tests/unit/core/game_data_test.gd` pass all Baseline and Target logic ACs (`AC-DC-01` through `AC-DC-12b`, `AC-DC-14a..14b`, `AC-DC-16..20`), including:
  - Recursive freeze test proving `is_read_only() == true` at root, nested dict, and nested array depths, and verifying `SCRIPT ERROR` / zero mutation on post-freeze writes (Probe #2).
  - `TYPE_OBJECT` / `RefCounted` rejection test on `set_file()` and `validate_json_value()` before `store_var(..., false)` (closing Probe #3's `EncodedObjectAsID` gotcha).
  - Fault-injection test on `RatingWorkerPool._prepare()` confirming `.tmp` cleanup, `_data_file == ""`, and clean `WorkerThreadPool` fallback (`AC-DC-20`).
- **Single-reader static scan (`AC-DC-15`):** Automated test scanning `src/**/*.gd` confirms `src/core/data/data_registry.gd` is the sole content reader of `res://assets/data/*.json` (fails if a direct `FileAccess` read is planted).
- **Live data smoke check (`AC-DC-12a`, `AC-DC-12c`):** `GameData.load_from("res://assets/data")` returns zero errors, loads every top-level `*.json` file with valid `schema_version` in `[1, 2^53]`, and excludes any `assets/data/l10n/` files (`0` bytes in `_files` and `data.bin`).
- **Frontend fail-fast integration & UI evidence (`AC-DC-13`):** Both `terminal_main.run(["--data-dir", bad_dir])` (exit code `1`) and `MapScreen` with `--data-dir <bad_dir>` (unthemed fatal error panel, non-zero exit in `--demo` / `--shot-and-quit`, retained screenshot in `production/qa/evidence/data-driven-config/`) pass.
- **Worker parity regression:** `tests/unit/ranking/rating_workers_test.gd` passes with frozen `GameData`, `validate_json_value()`, and atomic `data.bin` handoff, producing bit-identical ratings to threaded execution.

## Related
- **ADRs:** [ADR-0001](adr-0001-combat-engine-in-godot.md) (`TR-effects-001`, `combat_engine.json`), [ADR-0003](adr-0003-fight-based-power-ratings.md) (Decision 13 worker-process `data.bin` handoff), [ADR-0006](adr-0006-game-session-facade.md) (Decision 6 `BackgroundCall` concurrency, Accepted), [ADR-0008](adr-0008-provinces-as-world-records.md) (`provinces_version`), [ADR-0009](adr-0009-world-depth-export.md) (`world_data_version`), [ADR-0010](adr-0010-string-externalization.md) (`docs/architecture/adr-0010-string-externalization.md`, Accepted — Localization & `assets/data/l10n/` exclusion), [ADR-0011](adr-0011-save-format-and-worlddb-persistence.md) (`2^53` integer policy & `w_meta` guards), [ADR-0013](adr-0013-stat-sheet-and-provider-interface.md) (`GameData` single source for realms/stats), [ADR-0014](adr-0014-world-scale-and-simulation-budget.md) (world scale & tick config).
- **Design & Architecture Docs:** `design/gdd/data-driven-config.md`, `design/gdd/localization.md`, `design/gdd/effects.md`, `design/gdd/power-rankings.md`, `design/gdd/balance-harness.md`, `docs/architecture/architecture.md` (Required ADR #5), `docs/data-schemas.md`.
- **Empirical Evidence & Engine Reference:** `production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md` (Probes #1–#3), `docs/engine-reference/godot/VERSION.md`, `docs/engine-reference/godot/breaking-changes.md`, `docs/engine-reference/godot/deprecated-apis.md`.
- **Live Source Files:** `src/core/data/data_registry.gd`, `src/gameplay/game_data.gd`, `src/gameplay/combat/fight/combat_constants.gd`, `src/gameplay/combat/ranking/rating_worker_pool.gd`, `src/gameplay/combat/ranking/rating_worker.gd`, `src/debug_terminal/terminal_main.gd`, `src/ui/greybox/map_screen.gd`, `src/ui/windows/game_menu.gd`, `src/ui/windows/character_window.gd`, `tests/framework/test_fixtures.gd`, `tools/balance/`.
