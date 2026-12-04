# Story 001: Foundation Layering, Profile Store Hardening & `WorldDB` Cache Eviction

> **Epic**: Code Review Remediation (`code-review-remediation`)
> **Status**: Done
> **Layer**: Foundation
> **Type**: Integration
> **Estimate**: M (0.5 / 1.0 / 1.5 d)
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-04

## Context

**GDD**: `design/gdd/data-driven-config.md`, `design/gdd/save-load.md`, `design/gdd/world-database.md`, `design/gdd/codex-karmic-carryover.md`, `design/gdd/achievements.md`
**Requirement**: `TR-config-001`, `TR-save-004`, `TR-codex-001`, `TR-ach-001`, `TR-world-002`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`, `ADR-0011: Save Format and WorldDB Persistence`, `ADR-0014: World Scale, Tick Order, and Simulation Budget`, `ADR-0006: GameSession Facade and Frontend Rule`
**ADR Decision Summary**: Keeps Foundation (`src/core/`) strictly free of upward Gameplay dependencies; enforces bounded defensive reads, crash-safe `<dst>.swap` writes, and strict `<dst>.corrupt.<ts>.bak` quarantine with one-time `take_notice()` alerts across `CodexStore`, `AchievementStore`, and `AtomicFileStore`; and guarantees thread-safe, leak-free `WorldDB` static cache teardown without upward coupling from `WorldDB` to higher-level gameplay/economy modules.
**ADR Version**: `ADR-0012`: `2026-11-29`; `ADR-0011`: `2026-11-29`; `ADR-0014`: `2026-12-02`; `ADR-0006`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: LOW
**Engine Notes**: `FileAccess.store_string()` / `store_buffer()` return `bool` on Godot 4.4+ (`breaking-changes.md`); always check return value alongside `flush()` and `get_error() == OK`. `NOTIFICATION_PREDELETE` teardown on `RefCounted` must never invoke methods or lambdas on `self` (inline cleanup only, matching `game_session.gd:9810-9830`) to avoid resurrection/double-free crashes.

**Control Manifest Rules (this layer)**:
- Required: Keep Foundation (`src/core/`) strictly free of Gameplay/UI imports; enforce defensive `max_bytes` read caps before `get_as_text()` / `JSON.parse()` and `get_buffer()`; keep `<dst>.swap` strictly separate from `<dst>.corrupt.<ts>.bak` quarantine with `take_notice() -> String` alerts; preserve off-thread `GameSession` shutdown safety (`ADR-0006`/`ADR-0011`) and `WorldTicker` M2 `S7_TOTAL <= 16 ms` budget accounting (`control-manifest.md:143`).
- Forbidden: Never import Gameplay classes from `src/core/`; never preload UI scenes or profiler scripts in `src/app/bootstrap.gd` (rating workers must stay headless/lightweight); never conflate `<dst>.swap` backups with `<dst>.corrupt.<ts>.bak` quarantine files; never mutate shared static Dictionaries outside a `Mutex` when old-session teardown runs off-thread; never bump `SAVE_VERSION` to `4`.
- Guardrail: `WorldTicker` S7 budget aligns to M2 `<= 16 ms` (`S7_TOTAL` includes `MarketAuctions.season()`); profile store reads/quarantines stay bounded against OOM (hard byte cap); replaced or shut-down `WorldDB` instances retain `0` live entries across all static per-DB caches.

---

## Acceptance Criteria

*From full-codebase code review (`lane1.md` §1.1, §1.6; `lane3.md` §2.9, §4.1; `lane4.md` §1.5, §2; `lane5.md` §5.1) and governing ADRs (`ADR-0011`, `ADR-0012`, `ADR-0014`):*

- [x] **Foundation Layering Restored & Profiler Budget Updated (`ADR-0012`, `TR-world-002`)**: `src/core/perf/world_ticker_profiler.gd` is moved out of Foundation (`src/core/`) to `tools/perf/world_ticker_profiler.gd` (or `src/gameplay/perf/world_ticker_profiler.gd`), zero files under `src/core/` reference Gameplay classes, `src/app/bootstrap.gd:34` loads the relocated profiler path dynamically on `--profile-world-ticker` without preloading it for rating workers, and the stale `S7_mean_le_8` assertion at `world_ticker_profiler.gd:356` is updated to the ratified M2 `<= 16 ms` S7 budget (`control-manifest.md:143`).
- [x] **Bounded Profile Reads, Safe Quarantine & Strict Schema Validation (`ADR-0011`, `TR-codex-001`, `TR-ach-001`, `TR-save-004`)**: `CodexStore.load()` (`codex_store.gd:61`) and `AchievementStore.load()` (`achievement_store.gd:129`) pass an explicit defensive `max_bytes` cap to `AtomicFileStore.read_text()`, `AtomicFileStore.quarantine_corrupt()` (`atomic_file_store.gd:231`) enforces a defensive byte cap (never calling unbounded `rf.get_buffer(rf.get_length())` into memory), and both `CodexStore` (`codex_store.gd:87-111`) and `AchievementStore` (`achievement_store.gd:165-177`) reject empty `{}` or missing/non-integer `"schema_version"` payloads by quarantining to `<dst>.corrupt.<ts>.bak`, resetting cleanly, and setting `take_notice()`.
- [x] **Thread-Safe `MarketEval` Eviction, Inverted `WorldDB` Cache Teardown & Full Eviction Coverage (`ADR-0014`, `ADR-0006`)**: `MarketEval.evict_db_cache()` (`market_eval.gd:65-77`) synchronizes `_npc_tags_by_db`, `_base_assign_by_db`, and `_baseline_cache` strictly under `_baseline_mutex`; `WorldDB.evict_all_caches()` (`world_db.gd:1432-1448`) no longer statically depends on 14 higher-level gameplay/economy classes (inverted via a `WorldDB` teardown callback registry or `GameSession`-orchestrated teardown); all 4 previously missed caches (`MarketPavilion._cached_mkt`, `SectPolitics`, `EventConditions`, `MapChange`) implement `evict_db_cache(db_id)` and release strong `WorldDB`/record references; and `GameSession` invokes full cache eviction whenever an existing `db` is replaced in `new_game()` (`game_session.gd:274-293`) or `load_dict()` (`game_session.gd:10416-10437`) in addition to `shutdown()` (`game_session.gd:9802-9803`).

---

## Implementation Notes

- **Profiler Relocation (`world_ticker_profiler.gd` & `bootstrap.gd:34`):**
  - Move `src/core/perf/world_ticker_profiler.gd` to `tools/perf/world_ticker_profiler.gd` (preferred so profiling harnesses live alongside `tools/`) or `src/gameplay/perf/world_ticker_profiler.gd`, and update any references in `src/app/bootstrap.gd:34`, `tests/`, and `docs/` if applicable.
  - Keep `bootstrap.gd` using runtime `load(...)` (never `preload`) so rating worker child processes (`-- --rating-worker`) never load the profiler or its 12 Gameplay dependencies.
  - Update line 356 (`S7_mean_le_8`) to check `<= 16.0` (`S7_mean_le_16`) matching `control-manifest.md:143` (M2 `MarketAuctions.season()` runs inside `S7_money`).
- **Profile Store Read Caps & Quarantine Hardening:**
  - Define an explicit `MAX_READ_BYTES` constant on `CodexStore` and `AchievementStore` (e.g., `16 * 1024 * 1024` / 16 MiB, or matching `SaveStore.MAX_READ_BYTES`) and pass it to `AtomicFileStore.read_text(path, _file_ops, MAX_READ_BYTES)`. Oversized profile files must fail load cleanly, trigger quarantine, and set `take_notice()`.
  - In `AtomicFileStore.quarantine_corrupt()` (`atomic_file_store.gd:231`), prefer rename/move or bounded chunked copy with a `max_bytes` guard so a multi-gigabyte corrupt file cannot OOM the process when creating `<dst>.corrupt.<ts>.bak`. Keep `<dst>.swap` completely separate from `.corrupt.<ts>.bak`.
  - In `CodexStore` (`codex_store.gd:87-111`) and `AchievementStore` (`achievement_store.gd:165-177`), require `d.has("schema_version")` and validate it as an exact supported integer via `DataRegistry.is_json_int()` (rejecting `{}`, `{"foo": "bar"}`, floats, strings, or unsupported versions by quarantining and resetting). Verify existing unit tests in `codex_store_test.gd` and `achievements_catalogue_and_store_test.gd` still pass (update any fixture that intentionally wrote `{}` without `schema_version` only if it was expecting acceptance).
- **`MarketEval` Mutex Fix & `WorldDB` Eviction Inversion:**
  - In `src/gameplay/economy/market_eval.gd:65-77`, ensure `_baseline_mutex` (or a dedicated `_cache_mutex`) guards all reads, writes, and `erase(db_id)` calls on `_npc_tags_by_db`, `_base_assign_by_db`, and `_baseline_cache` so off-thread `GameSession.shutdown()` cannot race with active sessions.
  - Replace the 14 hardcoded upward class references in `WorldDB.evict_all_caches(db_id)` (`world_db.gd:1432-1448`) using either:
    1. A lightweight callback registry on `WorldDB` (e.g., `static func register_cache_evictor(key: StringName, fn: Callable) -> void` stored under a `Mutex`, with modules registering lazily on first cache write — avoiding upward imports from `WorldDB`), OR
    2. Moving the explicit 18-module teardown orchestrator up to `GameSession` (or a dedicated `SessionTeardown` helper in `src/gameplay/session/`) while keeping `WorldDB.evict_all_caches()` as a pure callback dispatcher.
  - **ADR Update Note:** If the callback-registry contract on `WorldDB` is introduced as a permanent pattern across all per-DB caches, record a short erratum to `ADR-0014` via `/architecture-decision` after implementation.
  - Implement `static func evict_db_cache(db_id: int) -> void` on the 4 missed modules:
    - `MarketPavilion` (`market_pavilion.gd:34-35, 54-60`): clear `_cached_mkt` when `_cached_mkt != null` and its `_db` matches `db_id` (releasing the strong `WorldDB` + `GameData` reference).
    - `SectPolitics` (`sect_politics.gd:34-63, 1472`): clear all DB-scoped static caches (`_for_db`, `_held`, `_pulls`, `_site_v_db`, `_mat_db_id`, `last_war_dead_recs`, `last_founded_founders`, `_fallen`, etc.) when tied to `db_id`.
    - `EventConditions` (`event_conditions.gd:19-24, 70-80`): clear `_db_cast_*` and `_db_cast_season_map` when tied to `db_id`.
    - `MapChange` (`map_change.gd:37-40`): clear `_cycle_rows` (and associated DB key) when tied to `db_id`.
  - In `GameSession.new_game()` (`game_session.gd:274-293`) and `GameSession.load_dict()` (`game_session.gd:10416-10437` — strictly *after* all pre-mutation validation gates pass and right before replacing `db`), capture `var old_db_id: int = db.get_instance_id() if db != null else 0` and evict caches for `old_db_id` once the old `db` is detached. Also verify `world_economy_session_bugfixes_test.gd`'s `test_pf1_shutdown_evicts_all_db_caches` continues to pass.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- `production/epics/code-review-remediation/story-002-native-fight-core-memory-safety-and-parity.md`: Native `fight_core` C++17 UAF/loop guards and combat GDScript/WASM parity.
- `production/epics/code-review-remediation/story-003-native-world-core-bounds-and-thread-safety.md`: Native `world_core` C++17 bounds checks, atomic `NativeDaoDoTree::bake`, and `WorldSimBackend` thread safety.
- `production/epics/code-review-remediation/story-004-core-stat-sheet-items-and-character-fixes.md`: Core `GameData`-keyed static caches (`ItemFactory`, `LinhCan`, `BeastKeeper`, `ItemSets`, `StatSheet`, `CongPhap`, `EquipSlots`, `NpcTraits`).
- `production/epics/code-review-remediation/story-005-world-conservation-abode-and-economy-fixes.md`: `CaveAbode`, `WorldMoney`, `MoneyLedger`, `Formations`, `Alchemy`, `SectMembers`, `SectEconomy`, `HerbField`, `InteractionRules`, and `MarketAuctions` gameplay fixes.
- Sibling Session/UI remediation stories: `GameSession._init()` `gd.freeze()`, `GameQuery` l10n `FileAccess` bypass, and `LlmService` config persistence.

---

## Files

*Planned code and test files:*

- `src/core/perf/world_ticker_profiler.gd` (moved out of Foundation, with `.uid` sidecar)
- `tools/perf/world_ticker_profiler.gd` (moved destination, with `.uid` sidecar; S7 budget updated to `S7_mean_le_16`)
- `tools/perf/world_ticker_profile.gd` (modify — update `_Profiler` preload path to `res://tools/perf/world_ticker_profiler.gd`)
- `tests/unit/world/world_core_s2_parity_test.gd` (modify — update `_Profiler` preload path to `res://tools/perf/world_ticker_profiler.gd`)
- `src/app/bootstrap.gd` (modify — update `WORLD_PROFILER_SCRIPT` path at L15)
- `src/core/save/atomic_file_store.gd` (modify — bounded `quarantine_corrupt()` with `DEFAULT_QUARANTINE_MAX_BYTES` and `QUARANTINE_CHUNK_BYTES`)
- `src/gameplay/meta/codex_store.gd` (modify — `MAX_READ_BYTES` read/quarantine cap; require valid `schema_version` in `_is_valid_payload`)
- `src/gameplay/meta/achievement_store.gd` (modify — `MAX_READ_BYTES` read/quarantine cap; require valid `schema_version` in `_is_valid_payload`)
- `src/gameplay/economy/market_eval.gd` (modify — guard `_npc_tags_by_db`/`_base_assign_by_db` and `_baseline_cache` under `_baseline_mutex`)
- `src/gameplay/economy/market_pavilion.gd` (modify — add `evict_db_cache(db_id)` clearing `_cached_mkt` and lazy evictor registration)
- `src/gameplay/sects/sect_politics.gd` (modify — update `evict_db_cache(db_id)` clearing all DB-scoped static caches including `_fallen`, `_season_key`, `_seed_s`, `last_war_deaths` and lazy evictor registration)
- `src/gameplay/events/event_conditions.gd` (modify — add `evict_db_cache(db_id)` clearing `_db_cast_*` / `_db_cast_season_map` and lazy evictor registration)
- `src/gameplay/world/map_change.gd` (modify — add lazy evictor registration for `evict_db_cache(db_id)`)
- `src/gameplay/world/world_db.gd` (modify — invert `evict_all_caches()` DIP violation with `Mutex`-protected `register_cache_evictor`/`unregister_cache_evictor` registry)
- `src/gameplay/session/session_teardown.gd` (new — orchestrates registration of all 18 per-`WorldDB` cache evictors into `WorldDB`)
- `src/gameplay/session/game_session.gd` (modify — register `SessionTeardown` in `_init()` and invoke cache eviction on `db` replacement in `new_game()`, `load_dict()`, and `shutdown()`)
- `tests/unit/core/profile_store_hardening_test.gd` (new — `{}` / missing `schema_version` & oversized-file quarantine tests for `CodexStore`, `AchievementStore`, `AtomicFileStore`, plus Foundation layering check)
- `tests/unit/session/world_db_cache_eviction_test.gd` (new — eviction on `new_game()`, `load_dict()`, `shutdown()`, 4 newly wired caches, `WorldDB` DIP check, and concurrent `MarketEval` eviction stress test)

---

## QA Test Cases

*Automated test specs (Integration):*

- **AC-1**: Foundation layering isolation & profiler budget check (`ADR-0012`, `TR-world-002`)
  - Given: All `.gd` files under `src/core/` and `src/app/bootstrap.gd`.
  - When: Scanning `src/core/` for Gameplay class/path references and verifying `bootstrap.gd`'s `--profile-world-ticker` path resolves and loads cleanly.
  - Then: `src/core/perf/world_ticker_profiler.gd` no longer exists under `src/core/`, zero files in `src/core/` import Gameplay symbols, the relocated profiler script parses and exposes the M2 `<= 16 ms` S7 budget check, and `bootstrap.gd` retains dynamic `load()` with zero `preload`.
  - Edge cases: Rating worker boot (`-- --rating-worker`) does not load the profiler; nested worker sentinel `EXIT_NESTED_WORKER = 9` stays intact.
- **AC-2**: Profile store `max_bytes` caps & strict `{}` / `schema_version` quarantine (`ADR-0011`, `TR-codex-001`, `TR-ach-001`)
  - Given: Temporary user paths injected into `CodexStore`, `AchievementStore`, and `AtomicFileStore` (with fault-injection `file_ops`).
  - When: Loading (a) `"{}"`, (b) `'{"foo":"bar"}'`, (c) `'{"schema_version":1.5}'`, and (d) a file exceeding `max_bytes`, plus calling `AtomicFileStore.quarantine_corrupt()` on an oversized file.
  - Then: Every malformed/empty/oversized file is quarantined to `<dst>.corrupt.<ts>.bak` (within the byte cap, without OOM), the store resets to a clean default state with a non-empty `take_notice()` string, and valid v1 profile files still load identically.
  - Edge cases: Second call to `take_notice()` returns `""`; pre-existing `.corrupt.<ts>.bak` collision gets `.<n>` suffix; target path resolving to a directory is refused cleanly.
- **AC-3**: Thread-safe `MarketEval` eviction, inverted `WorldDB` teardown, 4 missed caches & replacement eviction (`ADR-0014`, `ADR-0006`)
  - Given: A live `GameSession` that has populated `MarketPavilion`, `SectPolitics`, `EventConditions`, `MapChange`, and `MarketEval` caches for `db1`.
  - When: (a) Calling `session.new_game(...)` to create `db2`, (b) calling `session.load_dict(...)` to load `db3` (and separately testing a failed `load_dict()` that aborts pre-mutation), and (c) running concurrent worker threads calling `MarketEval` lookups and `MarketEval.evict_db_cache()` across distinct `db_id`s.
  - Then: Replacing `db1 -> db2` and `db2 -> db3` evicts all cached entries for the replaced DB across all registered caches (including `MarketPavilion._cached_mkt`, `SectPolitics`, `EventConditions`, `MapChange`) while preserving `db3`'s entries; a failed `load_dict()` leaves `db2` and its caches intact; concurrent `MarketEval` eviction completes with `0` errors/races; and `world_db.gd` contains zero static references to higher-level gameplay/economy classes in `evict_all_caches()`.
  - Edge cases: Evicting an unknown `db_id` or calling `shutdown()` twice is idempotent; zero orphan instances remain after test teardown.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Automated GdUnit4 suites via balanced runner: `python -I tools/run-tests-balanced.py tests/unit/core/profile_store_hardening_test.gd tests/unit/session/world_db_cache_eviction_test.gd tests/unit/codex/codex_store_test.gd tests/unit/meta/achievements_catalogue_and_store_test.gd tests/unit/core/save_store_test.gd tests/unit/session/save_load_hardening_test.gd tests/unit/session/session_predelete_teardown_test.gd` (exit code `0`, `0` failures, `0` orphans)
- Parse check via `godot --headless --path . -s res://.claude/scripts/godot-parse-check.gd -- <modified files>`
- Existing `world_economy_session_bugfixes_test.gd` (`test_pf1_shutdown_evicts_all_db_caches`) passes with `0` regressions

**Status**: [x] Implemented, read-back verified, and Story 010 gate passed (2026-12-04; see `production/qa/code-review-remediation-gate.md`).

---

## Dependencies

- Depends on: None
- Unlocks: Clean Foundation/teardown baseline for `production/epics/code-review-remediation/story-003-native-world-core-bounds-and-thread-safety.md`, `production/epics/code-review-remediation/story-004-core-stat-sheet-items-and-character-fixes.md`, and `production/epics/code-review-remediation/story-005-world-conservation-abode-and-economy-fixes.md`
