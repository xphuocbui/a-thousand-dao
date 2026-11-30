# Smoke Check — M1 Artifact Refining Story 001 (`m1-ar-001`)

> **Story**: `production/epics/m1-artifact-refining/story-001-refining-data-schema-and-furnace-config.md`
> **Date**: 2026-11-30
> **Engine**: Godot `4.7.1.stable.official.a13da4feb` (`C:/Godot/Godot_v4.7.1-stable_win64_console.exe`)
> **Verdict**: **PASS** (all automated suites 100% green, headless boot exit 0 with 0 script/data errors)

---

## 1. Headless Boot Smoke Check

**Command:**
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --quit-after 5
```

**Observed Output:**
- Engine banner: `Godot Engine v4.7.1.stable.official.a13da4feb - https://godotengine.org`
- Exit code: **`0`**
- Script / parse / `DataRegistry` load errors: **`0`**
- Notes: Only standard Godot `--quit-after` forced-exit cleanup warnings (`DummyTexture`/`FontAdvanced` RIDs and `ObjectDB` instances still alive at abrupt quit), zero gameplay or data errors.

---

## 2. Targeted Data Lint Suite (`refining_data_lint_test.gd`)

**Command:**
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless -s -d --remote-debug tcp://127.0.0.1:0 res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/unit/crafting/refining_data_lint_test.gd --ignoreHeadlessMode
```

**Observed Output:**
- Suites: **`1/1`**
- Test cases: **`6/6` PASSED** (`0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans`, total `12s 247ms`, exit code `0`):
  - `test_ac1_refining_v2_and_supporting_config_schemas` — PASSED (`554ms`)
  - `test_ac2_r2_r4_materials_beast2_and_continent_11_supply` — PASSED (`11s 26ms`)
  - `test_ac3_shelf_cap_reachability` — PASSED (`4ms`)
  - `test_ac3_named_templates_uniqueness_boundary_and_synthetic_rejection` — PASSED (`10ms`)
  - `test_ac3_formula_j_margin_bounds_and_telescoping_parity` — PASSED (`17ms`)
  - `test_ac3_data_registry_freeze_and_validation_budget` — PASSED (`603ms`)
- Report: `reports/report_724/results.xml`

---

## 3. Regression Suites (`crafting`, `economy`, `core`, and affected `world` suites)

**Command:**
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless -s -d --remote-debug tcp://127.0.0.1:0 res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/unit/crafting -a res://tests/unit/economy -a res://tests/unit/core -a res://tests/unit/world/map_production_test.gd -a res://tests/unit/world/map_works_test.gd -a res://tests/unit/world/cave_abode_home_test.gd -a res://tests/unit/world/works_uncapped_test.gd -a res://tests/unit/world/provinces_test.gd --ignoreHeadlessMode
```

**Observed Output:**
- Executed test suites: **`26/26`**
- Executed test cases: **`217/217` PASSED** (`0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans`, total `4min 42s 346ms`, exit code `0`)
- Report: `reports/report_725/results.xml`

---

## 4. Verified Data & Architecture Invariants

- **AC-1**: `crafting_refining.json` migrated to `schema_version: 2` (retired v1 keys `materials`, `fuel_mult`, `xp` removed; all F1–F8 keys in exact units); `items_rarity.json` sets `kind_offset["artifact_blueprint"] = 2`; `ui_windows.json` inserts `["artifact_blueprint", "Đồ phổ"]` directly after `["diagram_manual", "Trận đồ"]`; `map_works.json` defines layer-1 upkept `earth_fire_furnace` (`stat: "refining_furnace"`, `material_elements: ["hoa", "kim"]`, `seasons_per_level: 0`, `upkeep: 15`, `fade_seasons: 2`); `character_stat_labels.json` adds `refining_furnace` and renames `refining_success` to `"luyện bảo success"`.
- **AC-2**: All 8 R2–R4 materials (`huyen_thiet`, `han_thiet`, `huyen_bang_thach`, `yeu_vuong_cot`, `thien_hoa_tinh` at ratified `220` / `weight: 1` / `special` / `hoa`, `thien_thuy_ngoc`, `cuu_u_hoang_thach`, `hoa_hinh_yeu_dan`) added to `items_materials.json` and `map_resources.json` (`unit_value` + explicit `resource_kind`); `WorldEconomy.class_ids(gd)` opens 9th raw class `beast2`; Continent 11 `S_own > 0` verified across all 8 new materials via `world_continent.json` authored mines (`168`, `173`, `174`, `180`), `map_resources.json` `site_split` (`dia_hoa_tinh`, `linh_tuyen_thuy`) in `MapProduction`, and `beast_lair` `kind_split`.
- **AC-3**: Shelf-cap reachability (`shelf.material_max = 20`), 131 craftable repeatable named templates with 0 unique/grade-4 leaks + synthetic blueprint rejection, Formula J resale margins (`<= 1.50` at `sr_fin = 0.60`, `<= 2.00` at max city `0.792`, `< 2.5`), exact telescoping parity, and `ADR-0012` pure-JSON / recursive `freeze()` latency budgets all pass.
