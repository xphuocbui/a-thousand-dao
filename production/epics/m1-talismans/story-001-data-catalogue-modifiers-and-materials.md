# Story 001: Talisman Data Catalogue, 8 R2–R4 Materials Sourcing & Stat Modifiers

> **Epic**: Talismans (Phù Lục / Phù Đạo)
> **Status**: Done
> **Layer**: Feature
> **Type**: Config/Data
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/gdd/talismans.md` (`#18`, Core Rules 4, 6–8; Data Schema Contract; Formulas F1–F6; Boundary Checks; `AC-TL-03b`, `AC-TL-04`, `AC-TL-06a`, `AC-TL-06b`, `AC-TL-14a`, `AC-TL-14b`)
**Requirement**: `TR-config-001`, `TR-modifiers-001`, `TR-stats-001`, `TR-items-001`, `TR-effects-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0012: Data-Driven Config & Worker Snapshot Contract`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: All runtime JSON configs under `assets/data/*.json` load strictly through `DataRegistry`/`GameData` with `schema_version >= 1` validation and recursive post-order `freeze()` (`ADR-0012`); all five finalized talisman stat keys aggregate through `StatSheet.build()` on the integer-quantized provider interface returning `Breakdown` (`ADR-0013`).
**ADR Version**: 2026-11-29 (`ADR-0012`: 2026-11-29; `ADR-0013`: 2026-11-29)

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `ADR-0012` (MEDIUM risk): `DataRegistry.freeze()` must freeze nested arrays/dicts recursively in post-order because Godot 4.7.1 `make_read_only()` is shallow; pure-JSON validation (`DataRegistry.validate_json_value()`) rejects `TYPE_OBJECT` before `data.bin` serialization. `ADR-0013` (LOW risk): plain `RefCounted` GDScript with `GameData.stat_precision(stat) > 0.0` integer-grid quantization and explicit `return` on typed overrides.

**Control Manifest Rules (this layer)**:
- Required: Route every runtime read of `assets/data/*.json` through `DataRegistry`/`GameData` (`gd.file("crafting_talismans")` etc.) with `schema_version >= 1` and recursive post-order `freeze()`; aggregate all 5 talisman keys inside `StatSheet.build()` returning structured `Breakdown` (`ADR-0012`, `ADR-0013`).
- Forbidden: Never open `res://assets/data/*.json` via `FileAccess` under `src/` outside `data_registry.gd`; never add `than_thuc` affixes to worn items or hardcode realm counts (`5`) or static tables in GDScript; never insert `Object`/`Resource` into `DataRegistry._files` (`ADR-0012`, `ADR-0013`).
- Guardrail: `DataRegistry.load_dir()` `< 0.5 ms`, recursive `freeze()` `< 5 ms`, `StatSheet.build()` `< 0.5 ms` per character; no per-frame performance impact expected — static JSON loading runs once at boot and stat aggregation runs on demand (`ADR-0012`, `ADR-0013`).

---

## Acceptance Criteria

*From GDD `design/gdd/talismans.md`, scoped to this story:*

- [x] **AC-1 (`crafting_talismans.json` Schema, 12 Starter Templates, & Formula J / Art / Ward Lint Verification — `AC-TL-03b`, `AC-TL-06a`, `AC-TL-06b`)**: `assets/data/crafting_talismans.json` (`schema_version >= 1`) defines all top-level F1–F7 and `phu_bao` parameters (`V_mat_talisman = [10, 55, 300, 1600, 9000]`, `min_rarity = [1, 2, 3, 4, 4]`, `talisman_value_scale = [1, 6, 35, 200, 1200]`, `min_level_by_tier = [0, 2, 4, 6, 8]`, `xp_base = [25, 50, 100, 180, 280]`, `prep_base_pts = [12, 16, 20, 25, 30]`, `ink_frac = 0.625`, `phu_bao_ink_frac = 1.25`, `min_ink_mult = 0.50`, `talisman_equiv_cost_share = 0.05`, `base_stock = 3`, `keep_half_k = 100.0`, `phu_bao` block with `charges = 3`, `seasons = [2, 3, 4]`, `base_M = [45.0, 62.0, 80.0]`, `pb_blood_ratio = 0.50`, and pattern base values `[150, 600, 2400, 9000]` / `[2400, 6000, 12000]`) plus all 12 starter templates (`hoa_cau`, `kim_cuong`, `thanh_tam`, `liet_hoa_phu`, `canh_kim_phu`, `doc_sat_phu`, `thiet_cot_phu`, `huyen_thuan_phu`, `than_hanh`, `an_than`, `suc_dia`, `pha_canh` with `market_shelved: false`). Load-time data lint passes: every template satisfies Formula J (`sr_fin = 0.60, bm_raw = 1.10`: baseline `< 1.0`, infinite asymptote `< 2.0` for normal templates, `<= 0.425` for `pha_canh`, `<= 0.419` for *Phù Bảo*; at `sr_fin = 0.792` all infinite asymptotes `< 2.5`), shelved fixed utilities satisfy `draw_cost(0.80) <= 1.50 * base_value` both nominally and with quantized real materials, `hoa_cau` (`c_art = 2.60`, `cd = 3.0 s`) passes Talisman Art Lint (`<= 2.70`, while `c_art = 2.71` fails lint), and `kim_cuong` (`s_tal = 4.5`) passes Talisman Ward Lint (`0.1731 <= 0.1905` and `3.462 <= 3.8125` at `κ_equiv = 0.05`).
- [x] **AC-2 (8 R2–R4 Prerequisite Materials Continent 11 `S_own > 0` Sourcing, `talisman_altar`, & Item Kinds — `AC-TL-04`, `AC-TL-14a`, `AC-TL-14b`)**: All 8 R2–R4 prerequisite materials (`yeu_dan`, `han_ngoc`, `xich_dong`, `linh_moc_tam`, `huyen_hoang_thach`, `dia_hoa_tinh`, `loi_kich_moc`, `tu_kim_sa`) are verified present in `assets/data/items_materials.json` and `assets/data/map_resources.json` with valid rarity/element/value fields AND every one of the 8 yields positive regional own-supply `S_own > 0` across Continent 11 (`world_continent.json` / `MapProduction` / `WorldEconomy` initialization) so all 5 elements across Tiers `0..4` are craftable without `linh_thach_khoang`. `assets/data/map_works.json` registers layer-1 upkept work `talisman_altar` (`stat: "talisman_altar"`, `cost_lt: 800`, `cost_growth: 2.4`, `materials_per_level: 1`, `rarity_min: 2`, `material_elements: ["thuy", "moc"]`, `seasons_per_level: 0`, `upkeep: 12`, `fade_seasons: 2`). `ItemFactory` supports non-stacking `kind: "talisman_pattern"` (`rarity: 2..6`, `qty: 1`, `template_id`, `tier_hint`, `is_phu_bao_pattern`), tiered `kind: "talisman"` stacks (`stack_key = (kind, template, tier, quality=0, owner_id, bound, reserved, origin_market)`), and non-merging `is_phu_bao: true` instances (`rarity = tier + 2`, `charges = 3`, `max_charges = 3`, `sealed_art_id`, `sealed_element`, `sealed_l4_pts`, `maker_id`, `blind_auto_arm = true`).
- [x] **AC-3 (5 Finalized Modifier System Keys, Capability `#13` Migration, & Performance Budget — `AC-TL-07`, `AC-TL-14b`)**: `assets/data/character_stat_labels.json` and `StatSheet` register and finalize all five Modifier System talisman keys (`talisman_power_pct`, `talisman_keep_pct`, `talisman_stock`, `talisman_ink_pct`, `talisman_success` with op `D` dampened divider), returning itemized `Breakdown` entries without mutating frozen `GameData`. Đạo Đồ Capability `#13` (*Endless Talismans*, `assets/data/dao_do_capabilities.json`) grants `+30` to `talisman_keep_pct` inside `StatSheet.build()` Phase 6 (replacing the special-case `has_capability(13)` check in `talismans.gd`). Startup `DataRegistry` load + recursive `freeze()` stays `< 5 ms` and single `StatSheet.build()` stays `< 0.5 ms` (no per-frame performance impact expected — config loads once at startup and `StatSheet` is built on demand).

---

## Implementation Notes

*Derived from `ADR-0012` & `ADR-0013` Implementation Guidelines:*

1. **`assets/data/crafting_talismans.json` (`ADR-0012`):** Replace the 4-entry quick-spec stub with the full Data Schema Contract from `design/gdd/talismans.md` (`schema_version: 2` or additive `schema_version: 1` with `DataRegistry.is_json_int()` valid `>= 1`). Keep all numbers pure JSON (no comments, no Godot `Object` values). Verify `DataRegistry.load_dir()` + `GameData.setup()` + `gd.freeze()` succeed with `0` errors and `0` regression on `data.bin` worker snapshots.
2. **8 R2–R4 Materials & Continent 11 `S_own > 0` Audit (`ADR-0012`):** All 8 IDs (`yeu_dan`, `han_ngoc`, `xich_dong`, `linh_moc_tam`, `huyen_hoang_thach`, `dia_hoa_tinh`, `loi_kich_moc`, `tu_kim_sa`) already exist in `assets/data/items_materials.json` and `assets/data/map_resources.json`; audit `assets/data/world_continent.json` / `map_resources.json` (and add a deterministic GdUnit4 data/sourcing test) to prove `S_own > 0` for all 8 across Continent 11 markets after initial `MapProduction` / `WorldEconomy` setup, fixing any missing site/ore mapping in `map_resources.json` if a material currently computes `S_own == 0`.
3. **`assets/data/map_works.json` (`talisman_altar`):** Add `"talisman_altar"` under `"works"` with `"layer": 1`, `"kind": "upkept"`, `"stat": "talisman_altar"`, `"cost_lt": 800`, `"cost_growth": 2.4`, `"materials_per_level": 1`, `"rarity_min": 2`, `"material_elements": ["thuy", "moc"]`, `"seasons_per_level": 0`, `"upkeep": 12`, `"fade_seasons": 2`.
4. **Item Schema & `stack_key` (`src/gameplay/items/item_factory.gd`):** Add `ItemFactory.talisman_pattern(...)` and `ItemFactory.phu_bao(...)`, and extend `ItemFactory.talisman(template_id, qty, tier, origin_market, bound, reserved)` so normal talismans compute canonical `stack_key` while `is_phu_bao: true` instances never merge.
5. **5 Modifier Keys & Capability `#13` (`ADR-0013`):** Add/verify labels and precision entries for `talisman_power_pct`, `talisman_keep_pct`, `talisman_stock`, `talisman_ink_pct`, and `talisman_success` in `assets/data/character_stat_labels.json`. Wire Capability `#13` in `StatSheet.build()` Phase 6 (`add_mod("Capability #13: Endless Talismans", "talisman_keep_pct", 30.0)`) and ensure `talisman_hall` (`province_buildings.json`) continues feeding `talisman_success` through Phase 6.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- `production/epics/m1-talismans/story-002-slip-crafting-engine-and-ledger.md`: Drawing formulas F1/F2/F6, smart-default material/catalyst picker, `CaveAbode.eff_level` altar integration, and `MoneyLedger` `burn_craft` accounting.
- `production/epics/m1-talismans/story-003-phu-bao-sealing-escrow-and-save.md`: Multi-season `seal_phu_bao` state machine, `sealing_job` persistence, `W1` death escrow restoration, and save migration.
- `production/epics/m1-talismans/story-004-combat-pouch-and-dual-engine-parity.md`: Combat compilation, `W4_tal`, cleanse rolls, *Phù Bảo* combat execution, and Python parity engine.
- `production/epics/m1-talismans/story-005-tribulation-multiwave-and-economy.md`: `WorldEconomy._calibrate()`, `WorldMoney.season()` NPC ink burns, `market.gd` crafted-class `Dp`, and Heavenly Tribulation multi-wave carry-over.
- `production/epics/m1-talismans/story-007-talisman-screen-workshop-ui.md`: `TalismanScreen` UI and `GameQuery` preview methods.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `assets/data/crafting_talismans.json`
- `assets/data/map_works.json`
- `assets/data/items_rarity.json`
- `assets/data/character_stat_labels.json`
- `assets/data/dao_do_capabilities.json`
- `src/gameplay/items/item_factory.gd`
- `src/gameplay/items/item_rarity.gd`
- `src/gameplay/economy/market.gd`
- `src/gameplay/character/stat_sheet.gd`
- `tests/unit/crafting/talisman_data_catalogue_test.gd` (new)
- `production/qa/smoke-m1-talismans-data.md` (new — Config/Data smoke evidence)

*(Verified unchanged: `assets/data/items_materials.json` and `assets/data/map_resources.json` already yielded Continent 11 `S_own > 0` for all 8 R2–R4 prerequisite materials.)*

---

## QA Test Cases

*Written by `qa-lead` at story creation (`review_mode: full`). Implement automated assertions in `tests/unit/crafting/talisman_data_catalogue_test.gd` and run smoke verification.*

- **AC-1**: `crafting_talismans.json` schema, 12 starter templates, Formula J bounds, & Art/Ward lint
  - Given: Fresh `GameData.load_from("res://assets/data")` followed by `gd.freeze()`.
  - When: Validating top-level F1–F7/`phu_bao` keys, all 12 starter template definitions, Formula J baseline and infinite-asymptote margins at `sr_fin = 0.60` and `0.792`, quantized buy-vs-draw `draw_cost(0.80)` for `than_hanh`/`an_than`/`suc_dia`, and Talisman Art/Ward Lint rules.
  - Then: `gd.registry.errors` is empty; all 12 templates exist with exact GDD attributes (`pha_canh.market_shelved == false`); all baseline Formula J margins are `< 1.0`, normal asymptotes `< 2.0` at `0.60` and `< 2.5` at `0.792`, `pha_canh` asymptote `<= 0.425` (`0.60`), *Phù Bảo* asymptote `<= 0.419` (`0.60`); quantized `draw_cost(0.80)` is `58.8 <= 60.0` (`than_hanh`), `62.7 <= 63.0` (`an_than`), `305.8 <= 322.5` (`suc_dia`); `hoa_cau` (`2.60 <= 2.70`) and `kim_cuong` (`0.1731 <= 0.1905`, `3.462 <= 3.8125`) pass lint.
  - Edge cases: Mutated fixture with `hoa_cau` `c_art = 2.71` at `cd = 3.0 s` or `kim_cuong` `s_tal = 5.0` fails lint cleanly; mutating a frozen `gd.file("crafting_talismans")` child dictionary is rejected.

- **AC-2**: 8 R2–R4 prerequisite materials Continent 11 `S_own > 0`, `talisman_altar`, & `ItemFactory` schemas
  - Given: Loaded `GameData` (`items_materials.json`, `map_resources.json`, `world_continent.json`, `map_works.json`) and an initialized Continent 11 `WorldDB` + `MapProduction` snapshot.
  - When: Checking each of the 8 R2–R4 IDs (`yeu_dan`, `han_ngoc`, `xich_dong`, `linh_moc_tam`, `huyen_hoang_thach`, `dia_hoa_tinh`, `loi_kich_moc`, `tu_kim_sa`) for Continent 11 total regional own-supply `S_own`, reading `map_works.json["works"]["talisman_altar"]`, and constructing `talisman`, `talisman_pattern`, and `phu_bao` records via `ItemFactory`.
  - Then: Every one of the 8 materials has `S_own > 0.0` across Continent 11; `talisman_altar` matches exact `800 / 2.4 / 12 / rarity_min 2 / ["thuy", "moc"] / seasons_per_level 0 / fade_seasons 2`; two `is_phu_bao: true` records with identical template/tier/owner never share a mergeable `stack_key`, while two normal `hoa_cau` stacks with identical `(template, tier, owner_id, bound, reserved, origin_market)` produce identical `stack_key`s and different `origin_market` or `bound` produce distinct `stack_key`s.
  - Edge cases: `linh_thach_khoang` is flagged/excluded from structural substrate eligibility; `talisman_pattern` enforces `qty == 1` and `rarity in [2..6]` (*Phù Bảo* patterns `rarity = tier + 2`).

- **AC-3**: 5 finalized Modifier keys & Capability `#13` migration in `StatSheet`
  - Given: A test `Character` holding Capability `#13` (*Endless Talismans*) and mock sources adding `talisman_power_pct`, `talisman_keep_pct`, `talisman_stock`, `talisman_ink_pct`, and `talisman_success`.
  - When: Running `StatSheet.build(c, gd, db, tree)`.
  - Then: All 5 keys exist in `character_stat_labels.json` with valid precision `> 0.0`, `sheet.total("talisman_keep_pct")` includes `+30.0` from Capability `#13` with an itemized `Breakdown` line, `sheet.total("talisman_success")` remains signed/unclamped for downstream F1 clamping, and `StatSheet.build()` completes in `< 0.5 ms` average over 100 calls.
  - Edge cases: Character without Capability `#13` gets `0.0` baseline `talisman_keep_pct`; negative `talisman_ink_pct` and positive `talisman_ink_pct` both round-trip with exact precision without clamping inside `StatSheet`.

---

## Test Evidence

**Story Type**: Config/Data
**Required evidence**:
- Smoke check pass (`production/qa/smoke-m1-talismans-data.md`) verifying headless boot (`--headless --quit-after 5`, exit code `0`, `0` `DataRegistry`/script errors), plus automated GdUnit4 verification:
  - `tests/unit/crafting/talisman_data_catalogue_test.gd`: **5/5 PASSED** (`0 errors | 0 failures | 0 orphans`, `12s 324ms`, `reports/report_733/results.xml`)
  - Regression batch (`talisman_data_catalogue_test.gd`, `refining_data_lint_test.gd`, `refining_grade_affix_blueprints_test.gd`, `tests/unit/items`, `tests/unit/character`): **20/20 suites, 197/197 test cases PASSED** (`0 errors | 0 failures | 0 orphans`, `3min 4s 669ms`, `reports/report_734/results.xml`)

**Status**: [x] Verified (2026-11-30)

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/m1-talismans/story-002-slip-crafting-engine-and-ledger.md`, `production/epics/m1-talismans/story-004-combat-pouch-and-dual-engine-parity.md`
