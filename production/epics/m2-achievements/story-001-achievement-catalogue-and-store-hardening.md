# Story 001: 40-Badge Achievement Catalogue, Crash-Safe `AchievementStore` & Test-Run Isolation

> **Epic**: Achievements (Thành Tựu) (`m2-achievements`)
> **Status**: Done
> **Layer**: Foundation
> **Type**: Config/Data
> **Estimate**: S
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/achievements.md` (`#32`, Rules 1 & 9, Curated Roster, Formula F4, `AC-AC-05`, `AC-AC-09`, `AC-AC-15`, `AC-B04`, `AC-B09`)
**Requirement**: `TR-config-001`, `TR-ach-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0012: Data-Driven Config & Worker Snapshot Contract`, `ADR-0011: Save Format & WorldDB Persistence`
**ADR Decision Summary**: Loads `assets/data/meta_achievements.json` strictly through frozen `DataRegistry`/`GameData` with `schema_version >= 1` envelope validation, while keeping profile-level `AchievementStore` (`user://achievements.json`) strictly outside save slots using Windows-safe `<dst>.swap` atomic writes, `<dst>.corrupt.<ts>.bak` quarantine with one-time `take_notice()`, Godot-safe float-int validation, directory-path refusal, and unified test-run isolation.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: MEDIUM risk on Godot 4.7.1 (`ADR-0011`, `ADR-0012` Probes #2–#3): (1) `JSON.parse_string()` parses all JSON numbers as `TYPE_FLOAT`, so `schema_version` and `meta.hoa_than_root_tiers` MUST validate via `DataRegistry.is_json_int()` before casting to `int`; (2) `FileAccess.store_string()` returns `bool` (Godot 4.4+) and must be checked alongside `flush()`, `get_error() == OK`, and `close()`; (3) `DataRegistry.freeze()` walks `_files` recursively in post-order because `make_read_only()` is shallow on 4.7.1; (4) never delete `<dst>.tmp` after `<dst>` has been renamed to `<dst>.swap`.

**Control Manifest Rules (this layer)**:
- Required: Route all runtime reads of `assets/data/meta_achievements.json` exclusively through `DataRegistry`/`GameData` (`schema_version >= 1`, frozen post-order); keep `AchievementStore` outside save slots using the `<dst>.swap` write protocol with injectable file-ops fault testing, strict `<dst>.corrupt.<ts>.bak` quarantine + `take_notice()`, directory-path refusal, and unified `MapScreen._is_test_run()` isolation (`--demo`, `--shot-and-quit`, `--windowed-run`).
- Forbidden: Never open `res://assets/data/meta_achievements.json` via `FileAccess` outside `src/core/data/data_registry.gd`; never embed `AchievementStore` inside `SaveStore` or save slots; never roll back `AchievementStore` on loading an older save; never conflate `.swap` backups with `.corrupt.<ts>.bak` quarantine files; never add any mechanical stat, item, Đạo Đồ point, or Karma reward field to any achievement entry.
- Guardrail: `DataRegistry.load_dir()` + recursive `freeze()` stays `< 5 ms`; `AchievementStore` memory mode (`path == ""`) performs `0` filesystem calls.

---

## Acceptance Criteria

*From GDD `design/gdd/achievements.md` (Rules 1 & 9, Curated Roster, Formula F4, `AC-AC-05`, `AC-AC-09`, `AC-AC-15`), scoped to this story:*

- [x] **AC-1 (Curated `40`-badge / `6`-category catalogue & 18-ID backward compatibility — `AC-AC-15`, `AC-B09`)**: `assets/data/meta_achievements.json` keeps `"schema_version": 1`, fixes `_doc` to document the live condition schema (removing the stale `event {type}` typo), defines a top-level ordered `6`-category list (`realms_roots`, `crafts_abode`, `combat_rankings`, `world_ties`, `dao_do_builds`, `one_life_prestige`) and all `40` achievements (`11 / 11 / 4 / 6 / 4 / 4` per category) with unique snake_case IDs, preserves all `18` legacy IDs verbatim (`truc_co`, `ket_dan`, `nguyen_anh`, `thieu_nien_truc_co`, `tan_tu_ket_dan`, `ngu_hanh_ket_dan`, `dan_su`, `luyen_khi_su`, `phu_su`, `tran_dao`, `ngu_thu`, `di_linh_can`, `truong_tho`, `thay_can`, `one_life_truc_co`, `one_life_ket_dan`, `one_life_nguyen_anh`, `one_life_hoa_than`), updates `thieu_nien_truc_co` description (`"Reach Foundation Establishment (Trúc Cơ) by age 45."`), updates `tan_tu_ket_dan` to `{"type": "realm", "realm": "ket_dan", "sectless_life": true}`, tags `do_kiep_thanh_cong` and `one_life_hoa_than` with `"requires_tribulation": true` (and the `4` Category 6 badges with `"one_life": true`), verifies every `realm` condition resolves `gd.realm_index(id) >= 0` and every `skill` references a valid craft skill ID, loads cleanly through frozen `DataRegistry`/`GameData` with zero errors, and contains **zero** mechanical reward fields (strictly badge-only per Pillar 3 & Q1b).
- [x] **AC-2 (Crash-safe `AchievementStore` Formula F4 parity, Godot float-int validation & quarantine — `AC-AC-09`, `AC-B04`)**: `AchievementStore` (`src/gameplay/meta/achievement_store.gd`, backed by `AtomicFileStore`) passes full Formula F4 verification via an injectable file-ops fault seam: (a) injected failures at `store_string()`, stale `.swap` removal, `rename(dst, swap)`, and `rename(tmp, dst)` never double-delete committed data (`dst` remains intact or recoverable from `.swap`, and `.tmp` is never deleted after `dst` moves); (b) missing `dst` with orphaned valid `dst.swap` recovers `earned` and `meta` automatically; (c) corrupt JSON (`"{bad"`), mistyped `"earned"` (`[1, 2]`, `{"truc_co": 42}`), invalid `schema_version` (`"bad"`, `2`), and invalid `meta.hoa_than_root_tiers` (`[1.5]`, `[6]`, `["1"]`) quarantine to `<dst>.corrupt.<ts>.bak` (disambiguated on collision, untouched by subsequent `save()`), reset in-memory state cleanly, and expose a one-time `take_notice()` (non-empty once, `""` thereafter); (d) legacy pre-Phase-B1 files lacking `"meta"` load verbatim with `meta.hoa_than_root_tiers == []`; (e) saved files containing `meta.hoa_than_root_tiers = [1, 3]` reload cleanly after Godot 4.7.1 `TYPE_FLOAT` JSON parsing as normalized sorted unique `Array[int]` `[1, 3]` with zero false quarantine; (f) existing directory paths refuse cleanly without quarantining, renaming, or modifying the directory; and (g) unknown legacy/modded earned IDs are preserved untouched on `save()`.
- [x] **AC-3 (Unified profile-store test-run isolation & `--achievements-file` precedence — `AC-AC-05`, `AC-B01`)**: `MapScreen._achievements_path()` and `TerminalMain` honor identical precedence: explicit `--achievements-file <path>` always wins; else automated/test runs (`MapScreen._is_test_run()` covering `--demo`, `--shot-and-quit`, and `--windowed-run`; `TerminalMain` `--commands`) resolve to pure in-memory `""` with `0` writes to `user://achievements.json`; else normal play resolves to `"user://achievements.json"`.

---

## Implementation Notes

*Derived from `ADR-0011`, `ADR-0012`, and `design/gdd/achievements.md` Rules 1, 9, Curated Roster & Formula F4:*

- Expand `assets/data/meta_achievements.json` from the `18`-badge stub to the full `40`-badge, `6`-category roster specified in `design/gdd/achievements.md` lines `200–275`. Include a `"categories"` array of `{id, name}` entries (`realms_roots`, `crafts_abode`, `combat_rankings`, `world_ties`, `dao_do_builds`, `one_life_prestige`) and set `"category"` on every badge entry alongside `"id"`, `"name"`, `"desc"`, `"condition"`, and optional `"one_life": true` / `"requires_tribulation": true` flags.
- Note on current codebase baseline: `src/gameplay/meta/achievement_store.gd` already delegates atomic writes and quarantine to `src/core/save/atomic_file_store.gd` (landed in M0 `m0-save-load`), and `MapScreen._achievements_path()` / `TerminalMain` already resolve `--achievements-file` and `_is_test_run()`. Audit every edge case in Formula F4 against the existing code (specifically unknown earned-ID preservation on round-trip, `meta.hoa_than_root_tiers` reload normalization, and `MapScreen` `--windowed-run` / `--demo` / `--shot-and-quit` isolation tests) and fill any gaps.
- Keep `assets/data/meta_achievements.json` pure JSON (`DataRegistry.validate_json_value()` clean) with zero `res://` direct `FileAccess` readers outside `DataRegistry`.
- Add a dedicated catalogue & store data-lint test suite validating all `40` entries, `6` category counts (`11 / 11 / 4 / 6 / 4 / 4`), all `18` legacy IDs, zero reward keys, valid realm/skill IDs, Formula F4 fault injection, and `_achievements_path()` isolation.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 002: `Achievements` eligibility gates (`E_ach`), Formula F2–F3 condition evaluators, Continue-heir anti-exploit predicates, and cross-life `meta.hoa_than_root_tiers` tracking inside `Achievements.check()`.
- Story 003: `GameSession` injection, `newly_earned_achievements` payload emission, durable `Character`/`GameSession` milestone fields, cross-system milestone writers, and Debug Terminal upgrades.
- Story 004–005: `GameQuery.achievements_view()`, synthetic 11th `CodexWindow` tab, bottom-centre HUD Toast stack, and run-and-observe UI screenshots.
- M3 (`m3-localization`): Tier-2 P0 `assets/data/l10n/<locale>/meta_achievements.json` translation overlays and `.po` string tables.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `assets/data/meta_achievements.json`
- `src/gameplay/meta/achievement_store.gd`
- `src/ui/greybox/map_screen.gd`
- `src/debug_terminal/terminal_main.gd`
- `tests/unit/meta/achievements_catalogue_and_store_test.gd`
- `tests/unit/meta/achievements_test.gd`

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: `meta_achievements.json` 40-badge schema, 18-ID compatibility, and zero-reward invariant
  - Given: Fresh `GameData.load_from("res://assets/data")` (frozen via `gd.freeze()`)
  - When: Loading `gd.file("meta_achievements")` and validating every category and badge entry
  - Then: `schema_version == 1`, `gd.registry.errors.is_empty()`, `categories.size() == 6`, `achievements.size() == 40` with per-category counts `11 / 11 / 4 / 6 / 4 / 4`, all `18` legacy IDs exist verbatim with unique IDs across all `40`, every `realm` resolves `gd.realm_index(id) >= 0`, every `skill` is a valid craft skill, `do_kiep_thanh_cong` and `one_life_hoa_than` carry `requires_tribulation == true`, `tan_tu_ket_dan` carries `sectless_life == true`, `_doc` contains no `event {type}` typo, and zero entries contain any stat/item/karma/perk reward key
  - Edge cases: Attempting to mutate the frozen catalogue dictionary raises a read-only error (`is_read_only() == true`)

- **AC-2**: `AchievementStore` Formula F4 fault injection, Godot float-int validation, directory refusal, and quarantine
  - Given: Temporary test directory with `AchievementStore` using an injectable file-ops fault seam
  - When: Exercising (a) injected failures at `store_string()`, stale `.swap` removal, `rename(dst, swap)`, and `rename(tmp, dst)`; (b) missing `dst` with orphaned valid `.swap`; (c) corrupt JSON, mistyped `earned`, invalid `schema_version` (`"bad"`, `2`), and invalid `hoa_than_root_tiers` (`[1.5]`, `[6]`, `["1"]`); (d) pre-Phase-B1 file with no `"meta"`; (e) round-trip save/reload of `meta.hoa_than_root_tiers = [3, 1]` through Godot JSON float parsing; (f) path set to an existing directory; and (g) saving a store with an unknown legacy/modded earned ID
  - Then: (a) No committed file is double-deleted and `.tmp` is never deleted after `dst` moved; (b) `.swap` recovers automatically; (c) corrupt files quarantine to `<dst>.corrupt.<ts>.bak` (disambiguated on collision, untouched by later `save()`), in-memory state resets, and `take_notice()` returns non-empty once then `""`; (d) legacy file loads with `hoa_than_root_tiers == []`; (e) reloads as sorted unique `Array[int]` `[1, 3]` with zero quarantine; (f) directory is untouched and `save()` returns `false`; (g) unknown earned ID survives `save()`/`load_file()` intact
  - Edge cases: `AchievementStore.new("")` performs `0` disk writes and returns `save() == true`

- **AC-3**: Unified test-run isolation and `--achievements-file` precedence
  - Given: `MapScreen` and `TerminalMain` argument lists covering `--demo`, `--shot-and-quit=out.png`, `--windowed-run`, `--commands`, explicit `--achievements-file <tmp>/ach.json`, and empty args
  - When: Resolving the achievements store path
  - Then: `--achievements-file <tmp>/ach.json` always wins even alongside test flags; any test flag without `--achievements-file` resolves to `""` (in-memory only); normal launch without test flags resolves to `"user://achievements.json"`
  - Edge cases: Missing path argument after `--achievements-file` fails cleanly without touching `user://achievements.json`

---

## Test Evidence

**Story Type**: Config/Data
**Required evidence**:
- Config/Data: `tests/unit/meta/achievements_catalogue_and_store_test.gd` passes via headless GdUnit4 + smoke check pass (`production/qa/smoke-*.md`)

**Status**: [x] Verified (2026-12-01)
- Headless GdUnit4 (`Godot_v4.7.1-stable_win64_console.exe`):
  - `res://tests/unit/meta/achievements_catalogue_and_store_test.gd`: **4/4 PASSED** (`0` errors, `0` failures, `0` orphans)
  - `res://tests/unit/meta/achievements_test.gd`: **7/7 PASSED** (`0` errors, `0` failures, `0` orphans)
  - Combined targeted run: **11/11 PASSED** (`0` errors, `0` failures, `0` flaky, `0` skipped, `0` orphans, exit code `0`)

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/m2-achievements/story-002-eligibility-gates-evaluators-and-heir-anti-exploit.md`, `production/epics/m2-achievements/story-003-session-wiring-milestones-and-terminal-parity.md`
