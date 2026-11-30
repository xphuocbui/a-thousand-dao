# Story 001: Companion Data v2 Schemas, Material Catalogue & Data-Lint Gate

> **Epic**: Spirit Beasts & Spirit Insects (Linh Thú & Linh Trùng)
> **Status**: Done
> **Layer**: Feature
> **Type**: Config/Data
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/gdd/spirit-beasts.md` (Rules 1, 4, 6, 8, 9, 11; Appendix A; `AC-SB-24a`)
**Requirement**: `TR-config-001`, `TR-effects-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0012: Data-Driven Config & Worker Snapshot Contract`, `ADR-0001: Combat Engine in Godot`
**ADR Decision Summary**: All runtime reads of `assets/data/*.json` pass through `DataRegistry`/`GameData` with fail-fast `schema_version >= 1` validation, recursive post-order `freeze()`, and pure-JSON `data.bin` worker snapshots (`ADR-0012`); combat Effects compile from one shared JSON vocabulary across GDScript and Python failing immediately on unknown tokens (`ADR-0001`).
**ADR Version**: `ADR-0012`: `2026-11-29`; `ADR-0001`: `2026-11-13`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: `DataRegistry` uses `DirAccess.get_files_at()` top-level flat scan and recursive post-order `make_read_only()` because Godot 4.7.1 `make_read_only()` is shallow (`godot-471-api-probes-2026-11-29.md` Probe #2). `DataRegistry.validate_json_value()` enforces pure JSON types (no `TYPE_OBJECT`) before binary Variant IPC (`Probe #3`). `ADR-0001` combat Effect vocabulary is pure GDScript/Python JSON with zero engine nodes.

**Control Manifest Rules (this layer)**:
- Required: Every `assets/data/*.json` file declares integer `schema_version >= 1` (`DataRegistry.is_json_int()`), passes `DataRegistry.validate_json_value()`, and loads exclusively through `DataRegistry`/`GameData` (`gd.file("<stem>")`); Effects use validated `DTYPES`, `BUFF`/`DEBUFF`, `ACTIONS`, and `MOD_KEYS` across GDScript and Python.
- Forbidden: Never read `res://assets/data/*.json` via `FileAccess` under `src/` outside `data_registry.gd`, never silently ignore unknown Effect vocabulary tokens, never hand-edit `assets/data/world_history.json`, and never place `linh_thach_khoang` in diet/evolution/pen allowlists.
- Guardrail: `DataRegistry.load_dir()` + `schema_version` validation `< 0.5 ms`; recursive `freeze()` + `validate_json_value()` `< 5 ms` startup and `< 5 ms` worker re-freeze; `data.bin` snapshot overhead stays negligible (`< 50 KB` added by companion JSONs).

---

## Acceptance Criteria

*From GDD `design/gdd/spirit-beasts.md` (`AC-SB-24a`, Rules 4, 6, 8, 9, 11, Appendix A) and `design/ux/beasts-window.md` (§5.3, §15):*

- [x] **Spirit Beast v2 & Spirit Insect Catalogue Schemas (`AC-SB-24a`)**: `assets/data/creatures_linh_thu.json` upgrades to `schema_version: 2` with seasonal `feed_lt_by_season: [2, 10, 75, 500, 3750]`, `beast_base_share: 0.35`, `loyalty: {start: 80, max: 100, fed_gain: 2, unfed_loss: 8}`, `xp_per_season_fed: 3.0`, `xp_per_hatch_beast: 60.0`, `xp_per_advance: [0, 80, 160, 320, 600]`, `stage_req: 100.0`, `max_stage: 3`, `beast_base_tu_vi: 10.0`, `beast_lifespan: [150, 260, 650, 1400, 3000]`, `feed_cut_asym: 0.45`, `feed_cut_half: 0.45`, `cross_realm_feed_mult: 2.0`, `adv_fuel_frac: 0.35`, `adv_base: [0.0, 0.55, 0.45, 0.35, 0.25]`, `v_core: [0, 80, 240, 800, 2800]`, `min_rarity: [0, 2, 3, 4, 5]`, `base_injure: {narrow_win: 0.25, draw_time: 0.35, flee: 0.50, loss: 0.75}`, and all 8 canonical `beast_families` (`crane_raptor`, `spirit_bird`, `wolf_hound`, `spirit_steed`, `sable_marten`, `lynx_tiger`, `cattle_turtle`, `seal_aquatic`) covering all 21 authored beasts in `assets/data/world_history.json`; `assets/data/creatures_linh_trung.json` (`schema_version: 1`) defines all 8 original species (`thiet_khai`, `han_tam`, `huyet_sat`, `xich_diem`, `loi_cham`, `thon_linh`, `bich_doc`, `u_anh`) with `unit_load: [0.25, 0.5, 1.0, 2.0, 4.0]`, `n_ref: [50, 120, 300, 750, 1800]`, `n_deploy_min: [5, 12, 30, 75, 180]`, `feed_per_ref: [3, 15, 110, 750, 5500]`, `diet_val_per_ref: [12, 48, 190, 760, 3000]`, `evolve_min_count: [100, 250, 600, 1500]`, `v_evolve: [0, 100, 320, 1100, 3800]`, `evolve_base: [0.0, 0.65, 0.55, 0.45, 0.35]`, `g_breed_base: 0.16`, `c_swarm_base: 0.45`, `s_n_exp: 0.35`, `swarm_budget_per_level: 0.12`, `cross_realm_load_mult: 3.0`, `sovereign_load_mult: 0.85`, `stone_substitute_mult: 3.5`, `evolve_fuel_frac: 0.40`, `devour_ratio: 0.80`, `devour_survivor_floor: 10`, and `base_loss: {narrow_win: 0.08, draw_time: 0.12, flee: 0.20, loss: 0.30}`.
- [x] **Materials v2, Map Resources, Abode Work, Capabilities, Traits & UI Config Registrations**: `assets/data/items_materials.json` adds `resource_kind` (`"ore"|"beast"|"special"`), integer cargo `weight`, and the 5 new R3–R4 materials (`yeu_dan_kim` R3 `160` `beast` `weight: 1`, `yeu_hon_tinh` R4 `180` `beast` `weight: 1`, `huyen_bang_tinh` R4 `200` `special` `thuy` `weight: 2`, `thien_hoa_tinh` R4 `220` `special` `hoa` `weight: 1` [ratified 2026-11-30 across `spirit-beasts.md` & `artifact-refining.md`], `hau_tho_tinh` R4 `190` `ore` `tho` `weight: 5`) registered with matching `resource_kind`, `unit_value`, and `site_split` (`linh_tuyen_thuy`, `dia_hoa_tinh`, `huyen_hoang_thach`) in `assets/data/map_resources.json`; `assets/data/items_rarity.json` registers `kind_offset["beast_egg"] = 0` and `kind_offset["insect_brood"] = 1`; `assets/data/map_works.json` adds `beast_pen` (`cost_lt: 250`, `cost_growth: 2.4`, `upkeep: 4`, `fade_seasons: 4`, `seasons_per_level: 0`, `materials_per_level: 1`, `rarity_min: 2`, `material_elements: ["moc"]`, `material_resource_kinds: ["beast"]`); `assets/data/dao_do_capabilities.json` finalizes mutually exclusive `#16` and `#17` params; `assets/data/events_budgets.json` registers `"beast_egg"`/`"insect_brood"` in `allowed_effect_types`/`item_effect_types`, `per_realm.<realm>` `beast_egg_rarity_max: 2/3/4/5/5` & `insect_brood_tier_max: 0/1/2/3/4`, and `companion_drops_per_outcome_max: 1`; `assets/data/character_stat_labels.json` registers/updates `companion_health_pct` (`"Companion Vitality / Endurance"`), `beast_slots`, `swarm_control_pct`, and `bonus_slots`; `assets/data/ui_windows.json` adds `"widths": {"beasts": 0.62}` and `["beast_egg", "Trứng Linh Thú"]`/`["insect_brood", "Trùng Noãn"]` in `inventory.kind_order`; and `tools/design/traits/export_traits.py` re-exports `assets/data/traits.json` adding `"opens": ["craft:beasts"]` to `beast_tamer`.
- [x] **Static Companion & Economy Data-Lint Gate (`AC-SB-24a`) & Startup Budget**: A deterministic GdUnit4 lint suite verifies zero `DataRegistry.load_dir()` errors, recursive `GameData.freeze()` + `validate_json_value()` pass in `< 5 ms`, every companion `dtype` is in `DTYPES`, every element is in `scope_element`, zero illegal `BUFF.ice`/`DEBUFF.water`/`BUFF/DEBUFF.light` keys exist (`AC-EF-66`), every inline `stacks` action specifies `"side": "own"|"foe"`, zero action-level `"cooldown"` keys appear inside companion `"do"` arrays, every `burn_qi` specifies `"of": "qi_max"` with no internal cap (`AC-EF-87`), every `shield` specifies `"body"` or `"refill"`, zero companion Effects apply body/heal payloads targeting a companion, all 8 insect species and all 21 authored beasts have `>= 1` legal non-breakthrough `T1–T4`/`FE–DT` advancement input at `ItemRarity.of >= min_rarity`, and `linh_thach_khoang` appears in zero diet/evolution/pen allowlists.

---

## Implementation Notes

*Derived from `ADR-0012` and `ADR-0001` Implementation Guidelines:*

- Keep every modified and newly added JSON file at the top level of `assets/data/` with an exact integer `schema_version >= 1` and pure JSON values (`Dictionary`/`Array`/`String`/`int`/`float`/`bool`/`null` — zero Godot objects).
- Preserve all existing keys in `assets/data/world_history.json` (read-only; never hand-edit `world_history.json`). Ensure `creatures_linh_thu.json` v2 provides deterministic family inference rules mapping all 21 authored beasts in Appendix A.2 to one of the 8 `beast_families`.
- Keep all cooldown constraints on inline companion Effect records strictly at the Effect `limit` level (`{"per_pulse": 1, "cooldown": <sec>}`), never inside an action dict inside `"do"`, splitting mixed un-cooled + cooled kits into Effect A and Effect B definitions.
- Export `assets/data/traits.json` via `python -I tools/design/traits/export_traits.py` after updating `beast_tamer`, never by hand-editing `traits.json` out of sync with its exporter.
- Performance: `DataRegistry.load_dir()` + `GameData.freeze()` must remain `< 5 ms` total; no runtime gameplay-loop performance impact expected from static config authoring beyond `DataRegistry` startup load.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 002: Runtime `MapProduction.kind_split()`, `Provinces._staple_cover()`, `Market.restock_raw()` shelf floor, `ItemRarity.of()`, `MapWorks.build()`, and `CaveAbode.lines()` GDScript implementation.
- Story 003–005: `BeastKeeper` lifecycle, Step 13b, `WorldTicker` S6, and Spirit Insect colony runtime logic.
- Story 006: `FighterCompiler`/`BuildFileCompiler`/`fight.gd`/`engine.py` combat compilation and parity fixtures.
- Story 009: `BeastsWindow` UI rendering (all Phase D beast portraits stay unpainted behind `PlaceholderArt`; `assets/portraits/` is untouched).

---

## Files

*Implemented code, data, and test files:*

- `assets/data/creatures_linh_thu.json`
- `assets/data/creatures_linh_trung.json` (new)
- `assets/data/items_materials.json`
- `assets/data/map_resources.json`
- `assets/data/items_rarity.json`
- `assets/data/map_works.json`
- `assets/data/dao_do_capabilities.json`
- `assets/data/events_budgets.json`
- `assets/data/character_stat_labels.json`
- `assets/data/ui_windows.json`
- `tools/design/traits/export_traits.py`
- `assets/data/traits.json`
- `src/gameplay/character/beast_keeper.gd` (minimal v1/v2 fallback shim until Story 003)
- `src/debug_terminal/terminal_views.gd` (1-line `beast_base_share` fallback shim)
- `tests/unit/beasts/companion_data_lint_test.gd` (new)
- `tests/unit/world/map_production_test.gd` (updated 7-material beast `kind_split` expectation)
- `production/qa/smoke-m1-spirit-beasts-data.md` (new)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Spirit Beast v2 & Spirit Insect catalogue schema completeness
  - Given: `DataRegistry.load_dir("res://assets/data")` followed by `GameData.setup()` and `gd.freeze()`
  - When: Loading `creatures_linh_thu` and `creatures_linh_trung` via `gd.file(...)`
  - Then: `creatures_linh_thu.schema_version == 2`, `creatures_linh_trung.schema_version == 1`, all 8 Beast Families and all 8 Insect Species exist with exact numeric tables (`feed_lt_by_season`, `beast_lifespan`, `unit_load`, `n_ref`, `n_deploy_min`, `v_core`, `v_evolve`, `min_rarity`, `stone_substitute_mult == 3.5`), and `reg.errors.is_empty()`
  - Edge cases: Attempting post-freeze mutation on nested family/species dicts raises/fails read-only check; `validate_json_value()` passes on every top-level file.
- **AC-2**: Economy, Abode, Capability, Event Budget, Trait & UI config registrations
  - Given: Frozen `GameData` loaded from `res://assets/data`
  - When: Inspecting `items_materials`, `map_resources`, `items_rarity`, `map_works`, `dao_do_capabilities`, `events_budgets`, `character_stat_labels`, `ui_windows`, and `traits`
  - Then: All 5 new R3–R4 materials (`yeu_dan_kim`, `yeu_hon_tinh` at `180`, `huyen_bang_tinh`, `thien_hoa_tinh` at ratified `220` / `weight: 1`, `hau_tho_tinh`) have integer `weight` and matching `map_resources` `resource_kind`/`unit_value`/`site_split`; `beast_pen` exists in `map_works`; `#16`/`#17` carry final params and mutual-exclusivity link; `events_budgets` lists `"beast_egg"`/`"insect_brood"` and `per_realm.<realm>` caps; `ui_windows.widths.beasts == 0.62`; `traits.beast_tamer.opens` includes `"craft:beasts"`.
  - Edge cases: `linh_thach_khoang` is absent from all diet, evolution, and `beast_pen` allowlists; `yeu_hon_tinh` has exact `base_value == 180` and `unit_value == 180` (not `480`); `thien_hoa_tinh` has exact ratified `base_value == 220`, `unit_value == 220`, and `weight == 1` (not `160`).
- **AC-3**: Static companion & economy data-lint gate (`AC-SB-24a`)
  - Given: All companion data files, `combat_engine.json`, `combat_effects.json`, and `world_history.json` (21 authored beasts)
  - When: Running `tests/unit/beasts/companion_data_lint_test.gd`
  - Then: Zero invalid `DTYPES`/`scope_element`/`BUFF`/`DEBUFF`/`MOD_KEYS`, every `stacks` action has `"side": "own"|"foe"`, zero action-level `"cooldown"` keys inside `"do"`, every `burn_qi` has `"of": "qi_max"` and no internal cap, every `shield` has `"body"` or `"refill"`, 8/8 insect species and 21/21 authored beasts have `>= 1` legal non-breakthrough `T1–T4`/`FE–DT` advancement input, and `DataRegistry.load_dir()` + `freeze()` finishes in `< 5 ms`.
  - Edge cases: Light `spirit_bird` uses `DEBUFF.fire` + `heal` (never `BUFF.light`/`DEBUFF.light`); `han_tam`/`seal_aquatic`/Ice `wolf_hound` use `BUFF.water`/`DEBUFF.ice` (never `BUFF.ice`/`DEBUFF.water`).

---

## Test Evidence

**Story Type**: Config/Data
**Required evidence**:
- Config/Data: Smoke check pass (`production/qa/smoke-m1-spirit-beasts-data.md`) + static lint suite `tests/unit/beasts/companion_data_lint_test.gd` passing under GdUnit4

**Status**: [x] Verified 2026-11-30
- `tests/unit/beasts/companion_data_lint_test.gd`: **4/4 PASSED** (`0 errors, 0 failures, 0 orphans`)
- Cross-epic targeted batch (`companion_data_lint_test.gd`, `refining_data_lint_test.gd`, `talisman_data_catalogue_test.gd`, `map_production_test.gd`): **24/24 PASSED** (`reports/report_735/results.xml`)
- Character/traits/stat-keys compatibility batch (`linh_thu_test.gd`, `npc_traits_v2_test.gd`, `stat_keys_test.gd`): **25/25 PASSED** (`reports/report_736/results.xml`)
- Headless boot smoke (`--headless --quit-after 5`): exit `0`, `0` script/data errors — logged in `production/qa/smoke-m1-spirit-beasts-data.md`
- `python -I tools/design/traits/export_traits.py --check`: exit `0`

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/m1-spirit-beasts/story-002-continent-supply-market-and-abode-beast-pen.md`, `production/epics/m1-spirit-beasts/story-003-spirit-beast-lifecycle-contract-and-advancement.md`, `production/epics/m1-spirit-beasts/story-004-step-13b-world-ticker-and-npc-beast-upkeep.md`, `production/epics/m1-spirit-beasts/story-005-spirit-insect-colonies-care-and-devouring-evolution.md`, `production/epics/m1-spirit-beasts/story-006-companion-combat-compilation-and-dual-engine-parity.md`
