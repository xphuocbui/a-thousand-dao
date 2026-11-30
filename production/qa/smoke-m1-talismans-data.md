# Smoke Check — M1 Talismans Story 001 (`m1-tl-001`)

> **Story**: `production/epics/m1-talismans/story-001-data-catalogue-modifiers-and-materials.md`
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
- Notes: Only standard Godot `--quit-after` abrupt-exit cleanup warnings (`DummyTexture`/`FontAdvanced` RIDs and `ObjectDB` instances still alive at forced quit), zero gameplay, script, or data errors.

---

## 2. Targeted Data Catalogue & Lint Suite (`talisman_data_catalogue_test.gd`)

**Command:**
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless -s -d --remote-debug tcp://127.0.0.1:0 res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/unit/crafting/talisman_data_catalogue_test.gd --ignoreHeadlessMode
```

**Observed Output:**
- Suites: **`1/1`**
- Test cases: **`5/5` PASSED** (`0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans`, total `12s 324ms`, exit code `0`):
  - `test_ac1_schema_12_templates_and_freeze_integrity` — PASSED (`572ms`)
  - `test_ac1_formula_j_bounds_quantized_buy_vs_draw_and_art_ward_lint` — PASSED (`281ms`)
  - `test_ac2_materials_continent11_supply_and_talisman_altar` — PASSED (`10s 861ms`)
  - `test_ac2_item_factory_talisman_pattern_phu_bao_and_stack_keys` — PASSED (`4ms`)
  - `test_ac3_five_modifier_keys_capability_13_and_stat_sheet_perf` — PASSED (`565ms`)
- Report: `reports/report_733/results.xml`

---

## 3. Targeted Regression Batch (`crafting`, `items`, `character`)

**Command:**
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless -s -d --remote-debug tcp://127.0.0.1:0 res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/unit/crafting/talisman_data_catalogue_test.gd -a res://tests/unit/crafting/refining_data_lint_test.gd -a res://tests/unit/crafting/refining_grade_affix_blueprints_test.gd -a res://tests/unit/items -a res://tests/unit/character --ignoreHeadlessMode
```

**Observed Output:**
- Executed test suites: **`20/20`**
- Executed test cases: **`197/197` PASSED** (`0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans`, total `3min 4s 669ms`, exit code `0`)
  - `talisman_data_catalogue_test.gd`: `5/5` PASSED
  - `refining_data_lint_test.gd`: `6/6` PASSED
  - `refining_grade_affix_blueprints_test.gd`: PASSED (`m1-ar-003`/`004` `ItemFactory` additions 100% intact)
  - `tests/unit/items` (all suites): PASSED
  - `tests/unit/character` (all suites, including `character_stats_test.gd`, `stat_keys_test.gd`, `npc_traits_v2_test.gd`): PASSED
- Report: `reports/report_734/results.xml`

---

## 4. Verified Data & Architecture Invariants

- **AC-1**: `assets/data/crafting_talismans.json` migrated to `schema_version: 2` (pure UTF-8 JSON, `0` `DataRegistry` errors, recursively read-only under `gd.freeze()`, validate + freeze `< 5 ms`); defines all F1–F7 and 29 `phu_bao` parameters plus all 12 starter templates (`pha_canh.market_shelved == false`, `CultivationRules.talisman_value(gd) == 0.05`); Formula J margins pass baseline `< 1.0`, normal asymptotes `< 2.0` (`0.60`) & `< 2.5` (`0.792`), `pha_canh <= 0.425` (`0.60`), *Phù Bảo* `<= 0.419` (`0.60`); quantized `draw_cost(0.80)` passes (`than_hanh 58.75 <= 60.0`, `an_than 62.71 <= 63.0`, `suc_dia 305.83 <= 322.5`); Talisman Art Lint (`hoa_cau 2.60 <= 2.70`; `2.71` fails) and Talisman Ward Lint (`kim_cuong 0.1731 <= 0.1905`, `3.462 <= 3.8125`; `s_tal = 5.0` fails) verified.
- **AC-2**: All 8 R2–R4 prerequisite materials (`yeu_dan`, `han_ngoc`, `xich_dong`, `linh_moc_tam`, `huyen_hoang_thach`, `dia_hoa_tinh`, `loi_kich_moc`, `tu_kim_sa`) verified present in `items_materials.json` / `map_resources.json` with Continent 11 `S_own > 0.0` (no changes needed to `items_materials.json` or `map_resources.json`, preserving `m1-ar-001` additions untouched); `talisman_altar` registered in `map_works.json`; `ItemFactory` (`talisman`, `talisman_pattern`, `phu_bao`, `stack_key`, `is_stackable`, `can_stack`, `value_of`, `describe`), `ItemRarity.of`, and `Market.add_or_merge` enforce tiered stacking on normal talismans, `qty == 1` & `rarity in [2..6]` on patterns (*Phù Bảo* `tier + 2`), and non-merging `is_phu_bao: true` instances (`rarity = tier + 2`, `4200` at 2/3 charges).
- **AC-3**: All 5 finalized modifier keys (`talisman_power_pct`, `talisman_keep_pct`, `talisman_stock`, `talisman_ink_pct`, `talisman_success`) plus `talisman_altar` registered in `character_stat_labels.json` with positive precisions; Capability `#13` (*Endless Talismans*) wired in `dao_do_capabilities.json` and `StatSheet.build()` Phase 6 (`+30.0` `talisman_keep_pct` with itemized `Breakdown` via `StatSheet.explain()`); `talisman_success` and `talisman_ink_pct` remain signed/unclamped; `StatSheet.build()` averages `< 0.5 ms` over 100 calls.
