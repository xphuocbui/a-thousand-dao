# Story 001: Refining Data Schema, R2–R4 Materials & Earth-Fire Furnace Config

> **Epic**: Artifact Refining (Luyện Chế Pháp Bảo) (`m1-artifact-refining`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Config/Data
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/gdd/artifact-refining.md` (`#16`, Rules 4–6, Formulas F1–F8, Migration Table, `AC-AR-18`)
**Requirement**: `TR-config-001`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`, `ADR-0008: Provinces as World Records and the Economy's Unit`
**ADR Decision Summary**: All runtime reads of `assets/data/*.json` pass through `DataRegistry` / `GameData` with `schema_version >= 1` envelope validation, recursive post-order `freeze()` at session handoff, and pure-JSON worker `data.bin` serialization; Cave Abode layer-1 works (`map_works.json`) remain uncapped and track-priced without duplicating province buildings.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `DirAccess`, `FileAccess`, `JSON`, `Dictionary`, and `Array` are LOW risk on Godot 4.7.1. MEDIUM risk applies to post-handoff immutability and binary Variant IPC (`ADR-0012` Probes #2–#3): `make_read_only()` is shallow (requires recursive post-order `DataRegistry.freeze()`) and `store_var(v, false)` silently encodes `Object`s, so every added JSON table must remain pure JSON (`String` keys, no `Object`/`Resource` types) and stay strictly top-level under `assets/data/*.json`.

**Control Manifest Rules (this layer)**:
- Required: Route 100% of `assets/data/*.json` reads through `DataRegistry` / `GameData` (`gd.file("<stem>")`) with `schema_version >= 1`, recursive post-order `freeze()`, and pure-JSON `validate_json_value()`; keep `earth_fire_furnace` as a layer-1 Cave Abode work in `map_works.json` with uncapped pricing.
- Forbidden: Never open `res://assets/data/*.json` directly via `FileAccess` outside `src/core/data/data_registry.gd`; never hardcode balance constants in GDScript; never duplicate place works into `province_buildings.json`.
- Guardrail: `DataRegistry.load_dir()` `< 0.5 ms` and recursive `freeze()` + `validate_json_value()` `< 5 ms` startup and `< 5 ms` worker re-freeze (`0` bytes from `assets/data/l10n/`).

---

## Acceptance Criteria

*From GDD `design/gdd/artifact-refining.md` (`AC-AR-18`, Rules 4–6, Formulas F1–F8, Migration Table), scoped to this story:*

- [x] **AC-1 (`crafting_refining.json` v2 & supporting config schemas)**: `assets/data/crafting_refining.json` migrates to `schema_version: 2` with all F1–F8 keys in exact units (`difficulty: [40, 60, 75, 85, 90]`, `min_level: [0, 2, 4, 6, 8]`, `min_rarity: [1, 2, 3, 4, 4]`, `v_mat: [30, 120, 450, 1200, 2400]`, `xp_base: [40, 80, 140, 220, 320]`, `base_fuel_rate: 0.85`, `personal_fuel_rate: 1.00`, `named_fuel_mult: 1.35`, `raise_fuel_mult: 1.35`, `rho_fuel_k: 0.0`, `hoa_success_per_purity: 0.08`, `named_diff_offset: [0, 5, 10, 15]`, `temper_diff_relief: 10`, `elevate_diff_step: 5`, `rho_bonus_k: 8.0`, `rho_bonus_cap: 15.0`, `blueprint_min_tier: [0, 0, 1, 2]`, `blueprint_min_level: [0, 1, 3, 5]`, `named_mat_mult: [1.0, 1.2, 1.5, 2.0]`, `blueprint_value_mult: 1.5`, `hoa_fuel_cut_per_purity: 0.003`, `furnace_fuel_cut_per_level: 0.03`, `fuel_cut_asym: 0.40`, `fuel_cut_half: 0.30`, `points_per_grade_cap: 10`, `grade_mod_k: 0.025`, `rho_grade_k: 0.65`, `rarity_heat_k: 0.25`, `furnace_grade_heat: 0.08`, `furnace_success_per_level: 4.0`, `crit_per_khi_van: 0.0015`, `crit_cap: 0.50`, `affix_bias_k: 2.0`, `affix_elem_share_min: 0.25`, `raise_mat_mult: 1.0`, `commission_fuel_mult: 1.50`, `temper_mat_frac: 0.50`, `temper_fuel_mult: 0.50`, `lock_fuel_mult: 2.0`, `elevate_mat_mult: 1.0`, `elevate_fuel_mult: 2.50`, `natal_k: 5.0`, `natal_break_heart_demon: 8`, `op_xp_mult: {custom: 1.0, named: 1.5, tier_raise: 1.0, temper_a: 0.5, temper_b: 0.75, commission: 0.0}`); `assets/data/items_rarity.json` sets `kind_offset["artifact_blueprint"] = 2`; `assets/data/ui_windows.json` inserts `["artifact_blueprint", "Đồ phổ"]` in `inventory.kind_order` immediately after `["diagram_manual", "Trận đồ"]`; `assets/data/map_works.json` defines `earth_fire_furnace` (`layer: 1`, `kind: "upkept"`, `stat: "refining_furnace"`, `per_level: 1.0`, `material_elements: ["hoa", "kim"]`, `cost_lt: 1000`, `cost_growth: 2.5`, `materials_per_level: 1`, `rarity_min: 2`, `seasons_per_level: 0`, `upkeep: 15`, `fade_seasons: 2`); and `assets/data/character_stat_labels.json` registers `"refining_furnace"` and renames `"refining_success"` display label away from `"luyện khí success"` to `"luyện bảo success"` (avoiding the Qi Refining realm clash).
- [x] **AC-2 (8 new R2–R4 materials, `beast2` raw class, & Continent 11 `S_own > 0`)**: `assets/data/items_materials.json` and `assets/data/map_resources.json` add all 8 prerequisite rows with BOTH explicit `resource_kind` AND `unit_value` on every row: `huyen_thiet` (`kim`, `"ore"`, R2, 35), `han_thiet` (`kim`, `"ore"`, R3, 65), `huyen_bang_thach` (`thuy`, `"ore"`, R3, 65), `yeu_vuong_cot` (`""`, `"beast"`, R3, 70), `thien_hoa_tinh` (`hoa`, `"special"`, R4, 220, `weight: 1` — ratified 2026-11-30 matching `spirit-beasts.md:138`), `thien_thuy_ngoc` (`thuy`, `"special"`, R4, 160), `cuu_u_hoang_thach` (`tho`, `"ore"`, R4, 160), and `hoa_hinh_yeu_dan` (`""`, `"beast"`, R4, 160); `WorldEconomy.class_ids` classifies R3/R4 beast materials into the 9th raw economy class `beast2`; and Continent 11 sourcing (`assets/data/world_continent.json` site assignments and/or `MapProduction` multi-rarity ore/special splits, including `lava_vent` `site_split["dia_hoa_tinh"]` for `thien_hoa_tinh`) guarantees positive Continent 11 production `S_own > 0` for all 8 rows (including the 6 non-beast rows).
- [x] **AC-3 (Load-time data lint, shelf-cap reachability, & performance budget)**: Automated data lint (`tests/unit/crafting/refining_data_lint_test.gd`) passes verifying: (a) all F1 pp keys and F2–F8 parameter bounds validate (`named_fuel_mult == raise_fuel_mult == 1.35`, `personal_fuel_rate == 1.00`, `rho_fuel_k == 0.0`); (b) every Tier `0..4` custom craft and Grade `1..3` repeatable named blueprint fits within `shelf.material_max = 20` per good; (c) zero blueprints or craftable flags exist for any `is_unique(id)` (`unique == true` OR `grade + rarity_offset >= unique_rarity_min`) or non-`"craft"` template in `assets/data/items_named.json` (confirming exactly 131 craftable repeatable templates); (d) all refining crafts pass Trade Goods Formula J (`margin < 2.5`); and (e) `DataRegistry.load_dir()` + recursive `freeze()` + `validate_json_value()` remain within `ADR-0012` budgets (`< 0.5 ms` load scan, `< 5 ms` freeze/validation; no runtime frame performance impact expected — data files are loaded once at boot and frozen read-only).

---

## Implementation Notes

*Derived from `ADR-0012`, `ADR-0008`, and `design/gdd/artifact-refining.md` Migration Table:*

- Keep all F1 success keys (`difficulty`, `success_per_level`, `kim_success_per_purity`, `hoa_success_per_purity`, `ngo_tinh_per_point`, `min_success`, `max_success`, `named_diff_offset`, `temper_diff_relief`, `elevate_diff_step`, `rho_bonus_k`, `rho_bonus_cap`, `furnace_success_per_level`) in percentage points (`0–100`) so there is zero `100×` unit mismatch.
- Remove retired `schema_version: 1` keys `materials`, `fuel_mult`, and `xp` cleanly only after updating any live reference in `src/gameplay/economy/craft_economy.gd` or `src/gameplay/crafting/refinery.gd` (or keep Story 001 atomic with load-time accessors so existing tests do not break before Story 002/006 land; if keeping a transitional fallback during M1, remove it in Story 006).
- In `assets/data/map_resources.json`, `WorldEconomy.class_ids` (`src/gameplay/economy/world_economy.gd`) checks `resource_kind` first and falls back only to `ore_by_element.values()` and `"tu_kim_sa"`. Therefore ALL 8 new material IDs MUST carry explicit `resource_kind` (`"ore"`, `"beast"`, or `"special"`) AND `unit_value` entries in `map_resources.json` so none are silently dropped from `class_ids`.
- Verify `assets/data/items_rarity.json` stays valid `schema_version: 1` (or bumped only if needed — `kind_offset` addition is additive).
- Keep all JSON files pure UTF-8 JSON with `String` keys so `DataRegistry.validate_json_value()` and `RatingWorkerPool` `data.bin` serialization stay green.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 002: `Refinery` F1/F2 math, `MapWorks.build` mixed-element logic, two-step `CaveAbode.eff_level` pre-guards, pre-flight gates, and two-stage knapsack auto-fill.
- Story 003: F3 grade rolls, F4 affix biasing, `ItemRarity.of` `"artifact_blueprint"` runtime match branch, `learn_blueprint`, and Named-Item Forging logic.
- Story 004: Tier Raising, Master Refiner Commissions (`W4`), Affix Tempering Modes A & B, and exhaustive fine-grid Formula J test.
- Story 005: Natal Treasure attunement, `EquipSlots`/`CombatPower` priority, Step 9b nourishment, and `W4` Cap `#3` slot gating.
- Story 006: `CraftEconomy` `v_mat[t]` migration, `WorldMoney.season` step 4b workshop fuel burn, `WorldEconomy._calibrate()` (`AC-RE-51`), `GameSession`/`GameQuery` wiring, and `SAVE_VERSION = 3` save/load migration.
- Story 007–008: `RefiningWindow` UI, cross-window UI updates, and Art Bible visual/colourblind verification.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `assets/data/crafting_refining.json`
- `assets/data/items_materials.json`
- `assets/data/map_resources.json`
- `assets/data/world_continent.json`
- `assets/data/map_works.json`
- `assets/data/items_rarity.json`
- `assets/data/character_stat_labels.json`
- `assets/data/ui_windows.json`
- `src/gameplay/world/map_production.gd`
- `src/gameplay/economy/world_economy.gd`
- `src/gameplay/economy/craft_economy.gd` (transitional v2 `v_mat` reader keeping existing tests green until Story 006)
- `src/gameplay/crafting/refinery.gd` (transitional v2 `v_mat`/`base_fuel_rate`/`xp_base` fallback reader until Story 002)
- `tests/unit/crafting/refining_data_lint_test.gd` (new)
- `tests/unit/economy/world_economy_test.gd` (updated expected raw class list for 9th class `beast2`)
- `tests/unit/world/map_production_test.gd` (updated expected 5-material `beast` split)
- `production/qa/smoke-m1-artifact-refining-data.md` (new)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: `crafting_refining.json` v2 and supporting config schemas validate cleanly through `DataRegistry` / `GameData`
  - Given: Freshly loaded and frozen `DataRegistry` / `GameData` from `res://assets/data/`
  - When: Reading `gd.file("crafting_refining")`, `gd.file("items_rarity")`, `gd.file("ui_windows")`, `gd.file("map_works")`, and `gd.file("character_stat_labels")`
  - Then: `crafting_refining.schema_version == 2`, `named_fuel_mult == 1.35`, `raise_fuel_mult == 1.35`, `personal_fuel_rate == 1.0`, `rho_fuel_k == 0.0`, `items_rarity.kind_offset["artifact_blueprint"] == 2`, `ui_windows.inventory.kind_order` has `["artifact_blueprint", "Đồ phổ"]` directly after `["diagram_manual", "Trận đồ"]`, `map_works.works["earth_fire_furnace"]` matches all fields (`stat == "refining_furnace"`, `material_elements == ["hoa", "kim"]`, `seasons_per_level == 0`, `rarity_min == 2`, `cost_lt == 1000`, `cost_growth == 2.5`, `upkeep == 15`, `fade_seasons == 2`), and `character_stat_labels.labels["refining_success"].name` does not contain `"luyện khí"` while `"refining_furnace"` is defined
  - Edge cases: `gd.registry.errors` is empty; recursive `is_read_only()` is `true` on every nested array/dictionary after `gd.freeze()`

- **AC-2**: 8 new R2–R4 materials carry explicit `resource_kind` + `unit_value`, open `beast2`, and achieve Continent 11 `S_own > 0`
  - Given: Loaded `GameData` and Continent 11 world places from `world_continent.json`
  - When: Inspecting `items_materials.json`, `map_resources.json`, `WorldEconomy.class_ids(gd)`, and computing seasonal Continent 11 `MapProduction` supply `S_own` for every material ID
  - Then: All 8 new IDs (`huyen_thiet`, `han_thiet`, `huyen_bang_thach`, `yeu_vuong_cot`, `thien_hoa_tinh` at ratified `base_value == 220` / `unit_value == 220` / `weight == 1` / `resource_kind == "special"` / `element == "hoa"`, `thien_thuy_ngoc`, `cuu_u_hoang_thach`, `hoa_hinh_yeu_dan`) exist in `items_materials.json` and `map_resources.json.unit_value` with explicit `resource_kind`, `WorldEconomy.class_ids(gd)["beast2"]` includes `"yeu_vuong_cot"` and `"hoa_hinh_yeu_dan"`, and `S_own > 0.0` for all 8 IDs on Continent 11
  - Edge cases: `linh_thach_khoang` remains excluded from craft material groups; no duplicate material IDs exist

- **AC-3**: Load-time data lint passes shelf-cap reachability, 131-template uniqueness boundary, Formula J sanity, and freeze budget
  - Given: Full `GameData` with `crafting_refining.json` v2, `items_artifacts.json`, `items_named.json`, `items_materials.json`, and `economy.json`
  - When: Running `tests/unit/crafting/refining_data_lint_test.gd` and headless `--quit-after 5` smoke check
  - Then: Every Tier `0..4` `v_mat[t]` and Grade `1..3` `ceil(v_mat[t] * named_mat_mult[g] - 1e-6)` is reachable within `shelf.material_max = 20` per good (with Tier 4 Grade 3 `4,800` fitting within combined R4 shelves without any single good exceeding `20`); `items_named.json` has `0` craftable entries with `unique == true` or `grade + rarity_offset >= unique_rarity_min` and exactly `131` craftable repeatable templates; baseline Formula J margins stay `< 2.5`; and `DataRegistry.freeze()` completes in `< 5 ms`
  - Edge cases: Attempting to validate a synthetic blueprint pointing at a `unique: true` or grade-4 named item is rejected by the lint helper

---

## Test Evidence

**Story Type**: Config/Data
**Required evidence**:
- Smoke check pass (`production/qa/smoke-m1-artifact-refining-data.md`) + automated data lint suite `tests/unit/crafting/refining_data_lint_test.gd` passing under gdUnit4

**Status**: [x] Verified 2026-11-30 — `production/qa/smoke-m1-artifact-refining-data.md` PASS (`--headless --quit-after 5` exit 0), `refining_data_lint_test.gd` 6/6 PASS, and full `crafting` + `economy` + `core` + targeted `world` regression run 26/26 suites / 217/217 tests PASS (0 errors, 0 failures)

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/m1-artifact-refining/story-002-success-fuel-furnace-and-knapsack.md`, `production/epics/m1-artifact-refining/story-003-custom-grade-affix-and-named-blueprints.md`, `production/epics/m1-artifact-refining/story-006-session-economy-and-save-integration.md`
