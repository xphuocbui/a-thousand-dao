# Smoke Check — M1 Spirit Beasts Story 001 (`m1-sb-001`)

> **Story**: `production/epics/m1-spirit-beasts/story-001-companion-data-v2-and-supply-pipeline.md`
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

## 2. Targeted Companion Data-Lint & Cross-Epic Verification Batch

**Command:**
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless -s -d --remote-debug tcp://127.0.0.1:0 res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/unit/beasts/companion_data_lint_test.gd -a res://tests/unit/crafting/refining_data_lint_test.gd -a res://tests/unit/crafting/talisman_data_catalogue_test.gd -a res://tests/unit/world/map_production_test.gd --ignoreHeadlessMode
```

**Observed Output:**
- Executed test suites: **`4/4`**
- Executed test cases: **`24/24` PASSED** (`0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans`, total `37s 701ms`, exit code `0`):
  - `res://tests/unit/beasts/companion_data_lint_test.gd`: **`4/4` PASSED** (`2s 410ms`)
    - `test_ac1_spirit_beast_v2_and_insect_catalogue_schemas` — PASSED (`566ms`)
    - `test_ac2_materials_map_resources_works_capabilities_budgets_traits_and_ui` — PASSED (`558ms`)
    - `test_ac3_static_companion_and_economy_data_lint_ac_sb_24a` — PASSED (`655ms`)
    - `test_ac3_data_registry_load_validate_and_freeze_budget` — PASSED (`591ms`)
  - `res://tests/unit/crafting/refining_data_lint_test.gd`: **`6/6` PASSED** (`12s 294ms`) — confirms `m1-ar-001` additions (`earth_fire_furnace`, 8 refining materials, `thien_hoa_tinh = 220`, `thien_thuy_ngoc` in `site_split`, `artifact_blueprint`) 100% intact
  - `res://tests/unit/crafting/talisman_data_catalogue_test.gd`: **`5/5` PASSED** (`8s 614ms`) — confirms `m1-tl-001` additions (`talisman_altar`, `talisman_pattern`, 5 talisman modifier keys, Capability `#13`) 100% intact
  - `res://tests/unit/world/map_production_test.gd`: **`9/9` PASSED** (`14s 383ms`) — confirms 7-material beast `kind_split` (`ω^(rarity-1)` denominator `3.25`) and Continent-11 production invariants
- Report: `reports/report_735/results.xml`

---

## 3. Character, Traits & Capability Compatibility Regression Batch

**Command:**
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless -s -d --remote-debug tcp://127.0.0.1:0 res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/unit/character/linh_thu_test.gd -a res://tests/unit/character/npc_traits_v2_test.gd -a res://tests/unit/character/stat_keys_test.gd --ignoreHeadlessMode
```

**Observed Output:**
- Executed test suites: **`3/3`**
- Executed test cases: **`25/25` PASSED** (`0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans`, total `1min 24s 21ms`, exit code `0`):
  - `res://tests/unit/character/linh_thu_test.gd`: **`5/5` PASSED** (v2 fallback shim in `BeastKeeper` preserves existing legacy callers cleanly until Story 003)
  - `res://tests/unit/character/npc_traits_v2_test.gd`: **`15/15` PASSED** (`beast_tamer.opens: ["craft:beasts"]` via `export_traits.py --check` validates cleanly)
  - `res://tests/unit/character/stat_keys_test.gd`: **`5/5` PASSED** (25 capabilities in order + all stat labels validated)
- Report: `reports/report_736/results.xml`

---

## 4. Verified Data & Architecture Invariants

- **AC-1 (`creatures_linh_thu.json` v2 & `creatures_linh_trung.json` v1)**: Pure UTF-8 JSON (`0` `DataRegistry` errors, recursively read-only under `GameData.freeze()`, `DataRegistry.validate_json_value()` + `freeze()` `< 5 ms`); all 8 canonical Beast Families (`crane_raptor`, `spirit_bird`, `wolf_hound`, `spirit_steed`, `sable_marten`, `lynx_tiger`, `cattle_turtle`, `seal_aquatic`) and all 8 original Spirit Insect Species (`thiet_khai`, `han_tam`, `huyet_sat`, `xich_diem`, `loi_cham`, `thon_linh`, `bich_doc`, `u_anh`) match every numeric table (`feed_lt_by_season`, `beast_lifespan`, `unit_load`, `n_ref`, `n_deploy_min`, `v_core`, `v_evolve`, `min_rarity`, `stone_substitute_mult == 3.5`).
- **AC-2 (Materials v2, Map Resources, Abode, Capabilities, Budgets, Labels, UI & Traits)**: Added remaining 4 R3–R4 materials (`yeu_dan_kim` `160`, `yeu_hon_tinh` `180`, `huyen_bang_tinh` `200`, `hau_tho_tinh` `190`) + preserved ratified `thien_hoa_tinh` (`220`, `weight: 1`) with `resource_kind` & integer `weight` on all material rows and matching `map_resources.json` `unit_value`/`resource_kind`/`site_split`; registered `beast_egg`/`insect_brood` in `items_rarity.json`, `events_budgets.json` (with `per_realm.<realm>` caps and `companion_drops_per_outcome_max: 1`), and `ui_windows.json` (`widths.beasts: 0.62`, `inventory.kind_order`); added `beast_pen` to `map_works.json`; finalized mutually exclusive Capabilities `#16`/`#17` in `dao_do_capabilities.json`; updated `character_stat_labels.json` (`companion_health_pct` → `"Companion Vitality / Endurance"`, `beast_slots`, `swarm_control_pct`, `bonus_slots`); updated `tools/design/traits/export_traits.py` and re-exported `assets/data/traits.json` (`--check` exit `0`).
- **AC-3 (`AC-SB-24a` Static Lint Gate)**: Verified all inline companion hooks against `combat_engine.json` `DTYPES`/`scope_element`/`BUFF`/`DEBUFF`/`ACTIONS`/`MOD_KEYS`/`STATUS`, zero illegal `BUFF.ice`/`DEBUFF.water`/`BUFF/DEBUFF.light`, explicit `"side": "own"|"foe"` on all `stacks`, zero action-level `"cooldown"` inside `"do"`, `burn_qi` `"of": "qi_max"` uncapped, `shield` `"body"`/`"refill"`, zero companion-targeted body/heal payloads in inline hooks or `combat_effects.json`, `8/8` insect species and `21/21` authored beasts in `world_history.json` have legal non-breakthrough `T1–T4`/`FE–DT` advancement inputs, and `linh_thach_khoang` is absent from all diet/evolution/`beast_pen` allowlists.
