# Story 001: Great Projects Schema, `WorldDB` Table, Additive Save & Year-0 Landmarks

> **Epic**: Great Projects (Đại Công Trình — System #49)
> **Status**: Done
> **Layer**: Foundation / Feature
> **Type**: Config/Data
> **Estimate**: M
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/great-projects.md` (Core Rules 1, 2, 3, 4, 5, 6, 14; Tuning Knobs; `AC-GP-01`, `AC-GP-02`, `AC-GP-03`, `AC-GP-20`) & `design/gdd/reviews/great-projects-review-log.md` (R2 non-blocking implementation notes #1 & #2)
**UX Spec**: `design/ux/province-panel.md` (`Data Requirements`, `ADR-0012` single-reader contract), `design/ux/hud.md` (Element 37 Year-0 `manifest.json` parity)
**Requirement**: `TR-config-001`, `TR-save-001`, `TR-save-002`, `TR-save-003`, `TR-sim-001`, `TR-travel-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`, `ADR-0011: Save Format and WorldDB Persistence`, `ADR-0008: Provinces as World Records and the Economy's Unit`, `ADR-0002: Random Streams`
**ADR Decision Summary**: Establishes the pure-JSON top-level config file `assets/data/great_projects.json` (`schema_version: 1`) loaded strictly via frozen `DataRegistry`/`GameData` (`gd.file("great_projects")`), registers `"great_projects": "x"` as the 22nd table in `WorldDB.TABLES` with additive `SAVE_VERSION = 3` persistence (plus player `gp_st_season` / `gp_st_raw_used` on `"people"`), initializes the 8 curated Year-0 `starting_projects` deterministically in `WorldBuilder` with zero Season-0 spirit-stone minting change, and builds the pure `RefCounted` catalog/eligibility loader in `src/gameplay/world/great_projects.gd` reading static geography (`biome`, `elevation_km`, `land`, `elev_max`) from `ContinentData` / `world_provinces.json` without ever touching `design/`.
**ADR Version**: `ADR-0012`: `2026-11-29`; `ADR-0011`: `2026-11-29`; `ADR-0008`: `2026-11-29`; `ADR-0002`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: LOW
**Engine Notes**: `DataRegistry.freeze()` performs recursive post-order `make_read_only()` and `DataRegistry.validate_json_value()` rejects any `TYPE_OBJECT` (`ADR-0012` Probes #2–#3). `assets/data/great_projects.json` must contain pure JSON primitives only (`String` dict keys, no objects). JSON numbers parse as `float`; deserializers in `WorldDB` / `GreatProjects` must cast integer fields (`continent_id`, `stage`, `refinement`, `pool_lt`, `target_cost`, `gp_st_season`, etc.) explicitly back to `int` on load (`ADR-0011`).

**Control Manifest Rules (this layer)**:
- Required: Load `assets/data/great_projects.json` strictly through `DataRegistry`/`GameData` (`gd.file("great_projects")`, `schema_version >= 1`, recursive post-order `freeze()`, pure-JSON `data.bin` inclusion); register `"great_projects": "x"` in `WorldDB.TABLES` (`src/gameplay/world/world_db.gd:31`) while keeping `SAVE_VERSION = 3` additive and idempotent; read static geography fields (`biome`, `elevation_km`, `land`, `elev_max`) from `ContinentData` / `world_provinces.json` (R2 note #1); drop non-existent `miasma_*` place-kind token from `ho_thanh_dai_tran` eligibility (R2 note #2); sort deterministic loops and tie-breakers by ascending numeric `continent_id` (fallback lexicographical `place_id`).
- Forbidden: Never open `assets/data/great_projects.json` via `FileAccess` under `src/` outside `DataRegistry`; never read `design/` files (`design/world/place_catalogue/`) at runtime; never bump `SAVE_VERSION` to `4` for additive tables/fields; never mutate frozen `GameData` containers; never call `gd.freeze()` on shallow clones of `TestFixtures.game_data()`; never buff `linh_thach` spirit-stone mine output at Year 0.
- Guardrail: `DataRegistry.load_dir()` + `validate_json_value()` + post-order `freeze()` remains `< 5 ms`; `WorldBuilder.generate()` remains `<= 30 s` (baseline `3.84–4.02 s`); save snapshot stays `<= 25 MiB` and `<= 2.0 s` p95 off-thread.

---

## Acceptance Criteria

*From GDD `design/gdd/great-projects.md` (Core Rules 1–6, 14; Tuning Knobs; `AC-GP-01`, `AC-GP-02`, `AC-GP-03`, `AC-GP-20`) and R2 review notes #1–#2:*

- [x] **10-Project Catalogue & Arbitrary Stage-List Schema (`TR-config-001`, `AC-GP-01`)**: `assets/data/great_projects.json` (`schema_version: 1`) defines all 10 canonical project kinds matching `assets/map/places/stages/manifest.json` (`tu_linh_dai_tran` `5`, `linh_mach_cu` `3`, `linh_dien` `3`, `thien_the` `4`, `thuong_hoi_quan` `4`, `hai_de` `4`, `ho_thanh_dai_tran` `4`, `tang_kinh_cac` `3`, `dan_lo` `3`, `tinh_that` `2`), exact 4 Upkept / 6 Permanent classifications, all F1–F6 numeric constants (`c0`, `g_stage`, `g_refine = 2.5`, `seas0 = 2`, `u_gp = 0.005`, `cost_int_guard = 10^15`, `gp_invest_share = 0.25`, `min_pledge = 100`, `patron_threshold_frac = 0.25`, `patron_lt_abs = 10000`, `fee_base`, `realm_fee_scale`, `p_base`, `repair_frac = 0.5`), `place_overrides`, and 8 `starting_projects`; loads cleanly via `DataRegistry.load_dir()`, passes `validate_json_value()` + post-order `freeze()` + `data.bin` round-trip; appending a 6th stage entry in a test fixture dynamically extends `N_k` to `6` with zero code changes.
- [x] **Quantified Runtime Eligibility & R2 Implementation Notes #1–#2 (`TR-travel-001`, `AC-GP-01`, `AC-GP-02`)**: `GreatProjects.eligible_kinds(gd, db, place)` evaluates every quantified Rule 3 predicate plus `great_projects.json` `place_overrides` using static geography (`biome`, `elevation_km`, `land`, `elev_max`) sourced from `ContinentData` / `world_provinces.json` (R2 note #1) and without the non-existent `miasma_*` token on `ho_thanh_dai_tran` (R2 note #2), reading zero `design/` files; all 10 `manifest.json` example places (`continent_id 5, 39, 21, 12, 34, 33, 47, 181, 145, 4`) pass their matching kind's eligibility check; dedicated monument slot checks (`can_host_project`, `province_has_active_work`) confirm ordinary building slots (`6/6` or `wild_slots = 1`) never block a Great Project slot while max `1` monument per place and max `1` active `work_phase != "idle"` per province are enforced.
- [x] **`WorldDB` 22nd Table & Additive `SAVE_VERSION = 3` Persistence (`TR-save-001`, `TR-save-002`, `TR-save-003`, `AC-GP-20`)**: `"great_projects": "x"` is registered in `WorldDB.TABLES` (`src/gameplay/world/world_db.gd:31`) keyed by runtime string `place_id` (`"l..."`) storing the complete orthogonal record schema (`place_id`, `continent_id`, `province_id`, `kind`, `stage`, `refinement`, `standing_state`, `work_phase`, `work_mode`, `damaged_stage`, `target_cost`, `pool_lt`, `player_pledged_stage`, `seasons_left`, `unpaid_seasons`, `patron_ids`, `pledges_total`, `owner_player_id`, `founder_sect_id`, `completed_year`); living player record persists additive `gp_st_season: int` and `gp_st_raw_used: Dictionary` on `"people"` with idempotent load-time defaulting for pre-D1 `SAVE_VERSION = 3` saves (zero bump to `SAVE_VERSION = 4`); save/load round-trips are JSON-normalized deep-equal with integer fields properly cast back to `int`.
- [x] **Deterministic Year-0 Curated Landmarks in `WorldBuilder` (`TR-sim-001`, `AC-GP-03`)**: `WorldBuilder.generate()` initializes the 8 curated `starting_projects` (`continent_id 5, 39, 21, 12, 34, 33, 47, 181`) at their authored stages (`4/4, 4/5, 3/3, 1/3, 3/4, 3/4, 2/4, 2/2`) with `standing_state = "intact"`, `work_phase = "idle"`, exact `continent_id -> place_id` & `province_id` mapping, and `8/8` matching stage entries verified in `assets/map/places/stages/manifest.json`; all other eligible places start unbuilt (`Stage 0`); Season-0 world spirit-stone mine output is byte-identical (`±0` LT) to the pre-Great-Projects baseline, and two runs with seed `7` produce bit-identical `"great_projects"` tables.

---

## Implementation Notes

*Measured baseline files (`world_db.gd`: `2,708` non-blank / `814` branch; `world_builder.gd`: `1,225` nb / `259` br; `continent_data.gd`: `164` nb / `46` br; `save_store.gd`: `109` nb / `20` br):*

- **R2 Review Note #1 (Static Geography Lookup):** `WorldBuilder` (`world_builder.gd:181–191`) and `Provinces.build` (`provinces.gd:247–254`) do not copy `biome`, `elevation_km`, `land`, or `elev_max` onto runtime `WorldDB` `"places"`/`"provinces"` records. Implement a lightweight read-only lookup helper in `GreatProjects` (weak-cached by `gd.get_instance_id()`, mirroring `DaoWay` / `ProvinceBuildings`) that indexes static place/province geography from `gd.file("world_continent")` / `gd.file("world_provinces")` / `ContinentData` by integer `continent_id` and `province_id` so eligibility checks stay `O(1)` with zero `WorldDB` bloat.
- **R2 Review Note #2 (`ho_thanh_dai_tran` Predicate):** Omit the non-existent `miasma_*` place-kind token in `great_projects.json`; express the distance check against `beast_lair` (`place.kind == "great_seat"` OR province contains a `beast_lair` OR tile distance to nearest `beast_lair <= 10` OR province borders a foreign great-sect province).
- **Manifest Parity (`place_overrides`):** Include `place_overrides` inside `assets/data/great_projects.json` for any authored lore landmark exceptions (e.g., `Place 33`, `Place 145`, `Place 4`, `Place 5` if needed alongside quantified predicates) so all 10 `manifest.json` example places (`5, 39, 21, 12, 34, 33, 47, 181, 145, 4`) validate strictly from `assets/data/great_projects.json` without ever touching `design/`.
- **WorldDB Table Registration & Pre-D1 Save Compatibility:** In `world_db.gd`, add `"great_projects": "x"` to `TABLES`, ensure `WorldDB.from_dict()` initializes `"great_projects": {}` idempotently when loading an older `SAVE_VERSION = 3` save lacking the key, and cast integer fields/keys back to `int` inside `GreatProjects.normalize_record()` / load migration. Ensure `world_db.gd` `to_dict()` includes `"great_projects"` in the snapshot without duplicating static data.
- **Pure `RefCounted` Design:** Keep `src/gameplay/world/great_projects.gd` (`class_name GreatProjects extends RefCounted`) free of `Node`, scene, `src/ui/`, or global RNG references. Expose clean schema/record/slot helpers (`cfg(gd)`, `kind_def(gd, kind)`, `max_stages(gd, kind)`, `eligible_kinds(gd, db, place)`, `record_for_place(db, place_id)`, `sorted_records(db)`, `make_record(...)`, `init_starting_projects(gd, db)`) ready for Story 002's simulation kernel.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 002: Simulation kernel (F1–F3/F5/F6 math, `gp_holder()`, Shared Construction Pool, `WorldMoney._treasury_rule` / `SectWorks.upkeep` / `Provinces.season` S6 tick wiring, `GameSession` actions).
- Story 003: F4 scaling & 10-project passive levers / active Signature Landmark Perks wired into host systems.
- Story 004: `GameQuery` DTOs, `.po` localization keys, and `audio_config.json` cues.
- Stories 005–006: Map overlays, Chronicle/HUD hooks, `ProvinceWindow`, and `AbodeScreen` UI.

---

## Files

*Expected code, data, and test files:*

- `assets/data/great_projects.json` (new — `schema_version: 1`, 10 canonical kinds, arbitrary `stages` arrays, quantified predicates, `place_overrides`, 8 Year-0 `starting_projects`, F1–F6 tuning constants)
- `src/gameplay/world/great_projects.gd` (new — pure `RefCounted` catalog loader, static-geography eligibility evaluator, record factory, and Year-0 initializer)
- `src/gameplay/world/world_db.gd` (modify — register `"great_projects": "x"` in `TABLES` L31 and ensure additive load defaulting)
- `src/gameplay/world/world_builder.gd` (modify — invoke `GreatProjects.init_starting_projects(gd, db)` deterministically during worldgen with zero Season-0 spirit-stone minting change)
- `src/gameplay/world/continent_data.gd` (modify if needed — expose read-only static place/province geography helper for `GreatProjects` eligibility)
- `src/core/save/save_store.gd` (verify only — keep opaque per `ADR-0011`; add additive `gp_st_season`/`gp_st_raw_used` load default in `game_session.gd` / `world_db.gd` where player record migrates)
- `tests/unit/world/great_projects_schema_and_save_test.gd` (new — GdUnit4 suite covering `AC-GP-01`, `02`, `03`, `20`)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: `great_projects.json` schema, 10 kinds, arbitrary `stages` extensibility & `DataRegistry` freeze (`TR-config-001`, `AC-GP-01`)
  - Setup: Boot `DataRegistry.load_dir("res://assets/data")`, run `validate_json_value()`, post-order `freeze()`, and test `data.bin` serialization round-trip; also build an in-memory test fixture appending a 6th stage to `tu_linh_dai_tran.stages`.
  - Verify: Zero registry errors, exact 10 keys, stage counts `[5, 3, 3, 4, 4, 4, 4, 3, 3, 2]`, 4 Upkept / 6 Permanent split, frozen containers reject mutation, and the 6-stage fixture returns `max_stages == 6` with zero code changes.
  - Pass condition: All assertions pass with `0` errors.
- **AC-2**: Quantified runtime eligibility & dedicated monument slot isolation (`AC-GP-01`, `AC-GP-02`)
  - Setup: Evaluate `GreatProjects.eligible_kinds(gd, db, place)` on all 10 `manifest.json` example places (`5, 39, 21, 12, 34, 33, 47, 181, 145, 4`) and test a `6/6` full settlement province + `1/1` full wilderness province (`wild_slots = 1`).
  - Verify: All 10 example places match their authored project kind without reading `design/`, `ho_thanh_dai_tran` contains zero `miasma_*` checks, dedicated monument slot remains available despite full ordinary building slots, and a second active monument in the same province is flagged busy.
  - Pass condition: 10/10 example places match and all slot/concurrency invariants pass.
- **AC-3**: Year-0 curated landmarks, `WorldDB` 22nd table, additive `SAVE_VERSION = 3` & determinism (`AC-GP-03`, `AC-GP-20`)
  - Setup: Generate two worlds with seed `7`, verify the 8 Year-0 landmarks (`5, 39, 21, 12, 34, 33, 47, 181`) against `manifest.json` and Season-0 spirit-stone mine output, mutate a record + player `gp_st_raw_used`, save & reload via `SaveStore` / `WorldDB.from_dict()`, and load a legacy 21-table `SAVE_VERSION = 3` dict lacking `"great_projects"`.
  - Verify: 8/8 landmarks match authored stages and `manifest.json` sprites, Season-0 `linh_thach` output is unchanged (`±0` LT), both seed-7 worlds are bit-identical, save/load round-trip is JSON-normalized deep-equal with `int` fields intact, and legacy 21-table save loads cleanly with empty `"great_projects": {}` and zero errors.
  - Pass condition: All determinism, Year-0, and save/load assertions pass with `0` orphans.

---

## Test Evidence

**Story Type**: Config/Data
**Required evidence**:
- Automated GdUnit4 unit suite: `python -I tools/run-tests-balanced.py tests/unit/world/great_projects_schema_and_save_test.gd tests/unit/core/data_registry_test.gd tests/unit/core/save_store_test.gd` (exit code `0`, `0` failures, `0` orphans)
- Parse check on `src/gameplay/world/great_projects.gd` and modified files
- Smoke check: `DataRegistry` full boot + `WorldBuilder.generate()` seed `7` clean

**Status**: [x] Verified (2026-12-02 — 61/61 GdUnit4 cases passed across 7 units via `tools/run-tests-balanced.py`, 0 failures, 0 orphans: `great_projects_schema_and_save_test.gd`, `data_registry_test.gd`, `save_store_test.gd`, `world_db_hardening_test.gd`, `world_builder_test.gd`, `save_load_hardening_test.gd`, `market_auctions_save_foundation_test.gd`)

---

## Dependencies

- Depends on: `design/gdd/great-projects.md` (R2 APPROVED `04591bb57`), `design/ux/reviews/great-projects-ux-review-log.md` (R2 APPROVED 3/3)
- Unlocks: `production/epics/d1-great-projects/story-002-great-projects-sim-core-pool-economy-and-tick.md`
