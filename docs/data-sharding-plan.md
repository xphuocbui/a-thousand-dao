# Mega-JSON Sharding Plan (Follow-Up PR Blueprint)

> **Status:** Design & migration blueprint for the dedicated follow-up runtime sharding PR.  
> **Scope:** Sharding the 4 largest `assets/data/*.json` files without breaking runtime GDScript loaders, `site/` static-web exporters, `l10n/` CI validators, or QA/design tooling.

## 1. Why This Is Isolated Into a Dedicated Follow-Up PR

The four largest data files in `assets/data/` together account for **19.5 MB** and **664,526 lines** (even after compact-leaf formatting `world_provinces.json` from 96k to 50.8k lines):

| File | Live Size | Live Lines | Top-Level Payload Keys | Primary Pain Point |
|---|---:|---:|---|---|
| `assets/data/events_stories.json` | 7,138,449 B (7.1 MB) | 197,218 | `schema_version`, `stories` (342), `events` (1,112) | Single merge bottleneck for parallel story-authoring waves; exceeds single-read editor/agent windows. |
| `assets/data/combat_effects.json` | 5,083,616 B (5.1 MB) | 220,909 | `schema_version`, `_doc`, `effects` (6,051) | 5,459 Dao effects co-mingled with 575 core combat/item/Đạo Đồ effects. |
| `assets/data/world_history.json` | 5,077,158 B (5.1 MB) | 195,610 | `schema_version`, `world_data_version`, `people` (2,014), `cast_builds` (1,851), `events` (1,011), `ties` (2,517), `sects` (50), `beasts` (44), `clans` (9), secrets/sites/territory | People, builds, chronicle events, ties, and world metadata locked in one 5 MB file. |
| `assets/data/world_provinces.json` | 2,223,179 B (2.2 MB) | 50,789 | `_doc`, `schema_version`, `land_element_means`, `provinces` (705) | All 20 continent regions (705 provinces) combined in one file. |

Sharding them requires modifying the **Godot runtime data loader** (`src/core/data/data_registry.gd`), removing one direct `FileAccess.open()` bypass in `src/ui/windows/codex_window.gd`, updating the Godot PCK/export file discovery behavior, and adding a shared dual-read loader across Python tooling. Isolating runtime loader changes from the tooling/QA PR keeps blast radius small and lets the follow-up PR run full Godot headless + GdUnit4 + WASM parity + site-build verification cleanly.

---

## 2. Target Shard Directory Layouts

Every sharded domain moves from `assets/data/<stem>.json` to a sibling directory `assets/data/<stem>/` containing an explicit **`_shard_manifest.json`** plus deterministic, compact-leaf formatted shard files (via `tools/qa/format_json.py`).

### Shard Manifest Contract (`_shard_manifest.json`)

```json
{
  "schema_version": 1,
  "format": "shard_manifest_v1",
  "stem": "<stem>",
  "merge": {
    "stories": "concat_list",
    "events": "concat_list"
  },
  "shards": [
    "01_core_and_misc.json",
    "02_cast_and_world_seeds.json"
  ]
}
```

- **Why an explicit `_shard_manifest.json`?**
  1. Existing test `tests/unit/core/data_registry_test.gd:59` (`test_load_dir_flat_json_skips_non_json_and_subdirs`) requires `DataRegistry.load_dir()` to ignore unrelated subdirectories (such as `assets/data/l10n/`). Only subdirectories containing `_shard_manifest.json` are loaded as sharded data files.
  2. Explicit `shards` ordering guarantees **byte-for-byte deterministic array ordering** across Windows, Linux, macOS, and Godot PCK exports (where `DirAccess.get_files_at()` order can vary).
  3. Supported merge strategies per top-level key:
     - `"scalar"` / `"meta"` — read from `_meta.json` (e.g., `schema_version`, `_doc`, `world_data_version`, `land_element_means`, `start_year`). Duplicate definitions across shards are load errors.
     - `"concat_list"` — concatenate arrays in manifest order; optional `"unique_key"` (e.g., `"id"` or `"key"`) rejects cross-shard duplicates at load time.
     - `"merge_dict"` — merge object keys across shards; **any duplicate key across two shards is a hard load error**.

### 2.1 `assets/data/events_stories/` (7.1 MB -> 9 cohesive packs, ~350 KB–1.2 MB each)

All 1,112 events in `events_stories.json` link cleanly to one of the 342 stories (0 orphan events). Each pack holds both its `stories[]` and the matching `events[]` for those stories so authors edit one self-contained file per arc group:

```text
assets/data/events_stories/
├── _shard_manifest.json       # merge: stories=concat_list(id), events=concat_list(id)
├── _meta.json                 # {"schema_version": 1}
├── core_and_misc.json         # 29 core/chronicle/abode stories + events
├── cast_and_world_seeds.json  # 42 story_seed*, story_ens*, story_b6* stories + events
├── heroines_and_dao_lu.json   # 38 story_her*, story_dl* heroine & dao_lu stories + events
├── dao_ways.json              # 79 story_dao_* Way & lineage stories + events
├── act7_world_a7w.json        # 52 story_a7w* Act VII world stories + events
├── act7_cast_a7c_a7e.json     # 24 story_a7c* + story_a7e* stories + events
├── act7_orders_a7o_a7r.json   # 24 story_a7o* + story_a7r* stories + events
├── act7_misc_a7m_p_f_t.json   # 28 story_a7m*, a7p*, a7f*, a7t* stories + events
└── act8.json                  # 26 story_a8* Act VIII stories + events
```

### 2.2 `assets/data/combat_effects/` (5.1 MB -> 7 domain shards, ~200 KB–950 KB each)

Current breakdown: 5,459 `hosts: ["dao"]` effects, 575 core combat/item/Đạo Đồ effects, and 17 multi-host/specialty effects. Partitioning by host domain and alphabetically for Dao effects keeps every file under ~1 MB and preserves exact `effects` dict parity (required by `tools/l10n/lint_glossary.py:39` key-hash immutability):

```text
assets/data/combat_effects/
├── _shard_manifest.json       # merge: effects=merge_dict (strict no-duplicate keys)
├── _meta.json                 # {"schema_version": 1, "_doc": "..."}
├── core_combat.json           # 575 non-Dao core combat / Đạo Đồ / item / art effects
├── multi_host_and_misc.json   # 17 dual-host (dao+dao_do, dao+item) & subsystem effects
├── dao_a_d.json               # Dao effects whose key starts with A–D
├── dao_e_j.json               # Dao effects whose key starts with E–J
├── dao_k_p.json               # Dao effects whose key starts with K–P
├── dao_q_s.json               # Dao effects whose key starts with Q–S
└── dao_t_z.json               # Dao effects whose key starts with T–Z (and symbols)
```

### 2.3 `assets/data/world_history/` (5.1 MB -> 9 domain shards, ~50 KB–780 KB each)

`world_history.json` already separates cleanly along top-level keys, with `people` (1.73 MB, 2,014 entries) split by cultivation realm or sect-tier bucket so no single file exceeds ~800 KB:

```text
assets/data/world_history/
├── _shard_manifest.json       # merge: people=concat_list(key), cast_builds=merge_dict, ...
├── _meta.json                 # schema_version, world_data_version, data_version, _doc, start_year, living_cast_by_realm, depth_sects
├── sects_and_clans.json       # sects (50), fallen_sects (11), clans (9), legendary_items (34), territory (~65 KB)
├── secrets_and_sites.json     # hidden_slots (28), tile_secrets (80), legacy_tile_secrets (14), famous_sites (14) (~87 KB)
├── people_low_realms.json     # people in Luyện Khí & Trúc Cơ (~650 KB)
├── people_mid_realms.json     # people in Kim Đan (~550 KB)
├── people_high_realms.json    # people in Nguyên Anh & Hóa Thần + deceased (~530 KB)
├── beasts.json                # beasts (44) (~48 KB)
├── cast_builds.json           # cast_builds (1,851) (~782 KB)
├── events.json                # events (1,011) (~462 KB)
└── ties.json                  # ties (2,517) (~185 KB)
```

### 2.4 `assets/data/world_provinces/` (2.2 MB -> 20 regional shards, ~70 KB–180 KB each)

The 705 provinces partition naturally across the 20 canonical continent regions (22–57 provinces per region, zero cross-region ambiguity):

```text
assets/data/world_provinces/
├── _shard_manifest.json       # merge: provinces=concat_list(id)
├── _meta.json                 # _doc, schema_version, land_element_means
├── region_01.json             # Region 1 provinces (sorted by province id)
├── ...
└── region_20.json             # Region 20 provinces (sorted by province id)
```

> **Note on `assets/data/l10n/{en,vi}/*.json`:** Localization overlays (`l10n/en/events_stories.json` 2.5 MB, `l10n/vi/events_stories.json` 2.9 MB, etc.) are loaded independently by `src/ui/l10n/loc.gd` and `tools/site/common.py:134` (`load_l10n()`). Keep l10n overlays unsharded in Phase 1 to halve PR risk; if desired later, the exact same `_shard_manifest.json` loader applies to `l10n/<lang>/<domain>/`.

---

## 3. Complete Consumer & Touchpoint Inventory

Audited via `tools/qa/gd_index.py` and full-repo Python scan across `src/`, `tools/`, and `tests/`.

### 3.1 Godot Runtime (`src/`) — **Centralized Architecture Advantage**

Because every gameplay and UI module accesses game data through `DataRegistry.get_file(stem)` / `GameData.file(stem)`, **only 2 files in `src/` require code changes**:

| File & Lines | Role | Required Change |
|---|---|---|
| `src/core/data/data_registry.gd:85-138` (`DataRegistry.load_dir`) | Loads top-level `assets/data/*.json` into `_files[file_id]` and validates `schema_version` + `world_data_version`. | Scan subdirectories of `dir_path` via `DirAccess.get_directories_at(dir_path)`; if `<sub_dir>/_shard_manifest.json` exists, load `_meta.json` + ordered `shards[]`, merge per manifest strategy, enforce duplicate-key/version checks, and register under `_files[sub_dir]`. Reject if both `<stem>.json` and `<stem>/_shard_manifest.json` exist simultaneously unless dual-read fallback is explicitly configured. |
| `src/ui/windows/codex_window.gd:1817` (`_ensure_named_beast_portraits`) | **Only direct `FileAccess.open("res://assets/data/world_history.json", ...)` bypass in `src/`!** Reads `beasts` array for portrait resolution. | Route through `GameData` / `DataRegistry` (or a small helper reading `world_history/beasts.json` with fallback to `world_history.json`). |

All **55 remaining runtime consumers in `src/`** require **ZERO edits** because they already read via `gd.file(...)` / `registry.has_file(...)`:

- **`events_stories` (9 files):** `src/gameplay/events/event_data_validator.gd:8,84`, `src/gameplay/events/event_engine.gd:890,1130`, `src/gameplay/events/event_resolver.gd:3709,3773,3854`, `src/gameplay/events/event_template_source.gd:483,492,508,552,1657`, `src/gameplay/session/god_mode_ops.gd:2701`, `src/ui/debug/debug_console.gd:767,3367-3368`, `src/ui/hud/outliner_panel.gd:45`, `src/ui/l10n/loc.gd:835,838,840,1325,1330`, `src/ui/windows/centre_window.gd:1632,1722`.
- **`combat_effects` (18 files):** `src/gameplay/build/build_generator.gd:503,574,692,1473,2128,2863,5573`, `src/gameplay/character/stat_sheet.gd:81,115,138,236,506,760,1091`, `src/gameplay/combat/fight/build_file_compiler.gd:319,508,565,601`, `src/gameplay/combat/fight/build_preflight_analyzer.gd:205,1203`, `src/gameplay/combat/fight/fighter_compiler.gd:226-227,1363,1656`, `src/gameplay/combat/fight/native/native_pack.gd:1105,1125`, `src/gameplay/dao/dao_way.gd:1616,1625-1626`, `src/gameplay/dao_do/native_dao_do_allocator.gd:330,958`, `src/gameplay/economy/market_eval.gd:258-259`, `src/gameplay/items/item_card.gd:1012,1060`, `src/gameplay/items/item_factory.gd:596,607-608`, `src/gameplay/session/game_query.gd:7752,14476,14487-14488`, `src/gameplay/session/query_common.gd:110,116`, `src/ui/dao_do/dao_do_screen.gd:4053`, `src/ui/dao_do/way_glimpse_modal.gd:401-402`, `src/ui/greybox/map_screen.gd:12446,12448`, `src/ui/tooltip/tooltip_layer.gd:195,202,205`, `src/ui/windows/tribulation_screen.gd:2798`.
- **`world_history` (22 other files):** `src/gameplay/combat/ranking/rating_service.gd:1996`, `src/gameplay/events/event_conditions.gd:629`, `src/gameplay/events/event_data_validator.gd:9,156`, `src/gameplay/events/event_validator.gd:1309,1325,1329-1330,1426`, `src/gameplay/interaction/dialogue_voice.gd:875,883`, `src/gameplay/interaction/interaction_validator.gd:177-178`, `src/gameplay/meta/codex.gd:353-589`, `src/gameplay/session/game_query.gd:1550-1642,16161,16310`, `src/gameplay/session/query_chronicle.gd:1488-1545`, `src/gameplay/session/query_companions.gd:163,165`, `src/gameplay/session/session_persistence.gd:330-331,1071,1078`, `src/gameplay/world/cast_builds.gd:36,303`, `src/gameplay/world/discovery.gd:1124-1156`, `src/gameplay/world/great_projects_catalog.gd:901-902`, `src/gameplay/world/province_buildings.gd:527`, `src/gameplay/world/world_builder.gd:57,938`, `src/gameplay/world/world_ledgers.gd:22,28,192-193,309`, `src/ui/greybox/map_save_coordinator.gd:107-108`, `src/ui/l10n/loc.gd:190,646-647,721,731`, `src/ui/windows/character_window.gd:179,3073,3083-3084`, `src/ui/windows/codex_window.gd:688-865`, `src/ui/windows/wiki_data.gd:847,852`.
- **`world_provinces` (5 files):** `src/gameplay/character/linh_can.gd:113`, `src/gameplay/session/game_query.gd:1093,1098,1376`, `src/gameplay/session/query_economy.gd:49,61,302`, `src/gameplay/world/great_projects_catalog.gd:548`, `src/gameplay/world/provinces_geo.gd:178`.

### 3.2 Shared Python Loader (`tools/qa/data_loader.py` — New in Sharding PR)

Introduce a tiny stdlib helper `tools/qa/data_loader.py` exposing `load_game_data(root, stem)` (and `resolve_data_sources(root, stem)`), which transparently reads `assets/data/<stem>/_shard_manifest.json` when present or falls back to `assets/data/<stem>.json`. Every Python consumer below switches its direct `json.loads(DATA_DIR / "<stem>.json")` call to `load_game_data()`.

### 3.3 Static Site Builders (`tools/site/`)

All 7 site exporters already delegate through **`tools/site/common.py:120`** (`load_data(filename)`):

| File & Lines | Mega-JSONs Read | Action |
|---|---|---|
| `tools/site/common.py:120-122` (`load_data`) | Central loader for all site exporters | Delegate to `tools/qa/data_loader.load_game_data()` so shard directories load transparently. |
| `tools/site/export_characters.py:357-358,598` | `events_stories`, `world_history` | Works automatically via `load_data()`; check any direct path checks. |
| `tools/site/export_codex.py:570,575,1195,1216,1220,1227,1247` | `combat_effects`, `world_history`, `events_stories` | Works automatically via `load_data()`. |
| `tools/site/export_dao.py:268,287,290,296` | `combat_effects`, `world_history` | Works automatically via `load_data()`. |
| `tools/site/export_dao_do.py:665,674` | `combat_effects` | Works automatically via `load_data()`. |
| `tools/site/export_history.py:419` | `world_history` | Works automatically via `load_data()`. |
| `tools/site/export_places.py:630` | `world_history` | Works automatically via `load_data()`. |
| `tools/site/export_planner.py:344,347,355` | `combat_effects`, `world_history` | Works automatically via `load_data()`. |
| `tools/site/build_site.py:903`, `tools/site/verify_site.py:935` | `world_history`, `combat_effects` | Verify fingerprint / existence checks use `load_data()` or `resolve_data_sources()`. |

### 3.4 Localization Pipeline (`tools/l10n/`)

| File & Lines | Mega-JSONs Read | Required Change |
|---|---|---|
| `tools/l10n/lint_glossary.py:283-305,445-454,561,600` | `combat_effects` (key immutability hash + `schema_version`) | Load via `load_game_data(data_dir, "combat_effects")` when path is a directory or default; preserve exact 6,051-key SHA-256 hash check. |
| `tools/l10n/lint_strings.py:607-609,673-677` | `combat_effects`, `events_stories` (via `_load(stem)`) | Update `_load()` helper to delegate to `load_game_data()`. |
| `tools/l10n/run_l10n_ci.py:142-144,162-183,324-358` | `world_provinces`, `world_history` (`_load()` + `check_world_history_text_en()`) | Update `_load()` and `check_world_history_text_en()` to load via `load_game_data()`. |
| `tools/l10n/backfill_en_overlays.py:253,376` | `world_history`, `events_stories` | Replace direct `.read_text()` with `load_game_data()`. |
| `tools/l10n/scrub_vi_batch.py:452,525,581,623` | `world_history`, `world_provinces`, `combat_effects` | Replace direct `base_wh_path` read with `load_game_data()`. |
| `tools/l10n/translate_zh_batch.py:420` | `world_history` | Replace direct JSON read with `load_game_data()`. |

### 3.5 QA, Design, Asset-Pipeline & Test Runners (`tools/`, `tests/`)

| File & Lines | Mega-JSONs Read | Required Change |
|---|---|---|
| `tools/qa/check_exported_data.py` + `tools/qa/exported_data_manifest.json` | `combat_effects`, `world_history`, `world_provinces` | Teach `check_entry()` to load sharded directory entries via `load_game_data()` so all declarative `guards` keep enforcing floors on the merged document. |
| `tools/qa/check_data_refs.py` | `combat_effects`, `world_history`, `world_provinces` | Load via `load_game_data()` (preserving duplicate-key detection across shards). |
| `tools/qa/check_event_hooks.py:55` | `events_stories` | Load via `load_game_data()`. |
| `tools/qa/gemini_prose_qa.py:347,688` | `world_history`, `events_stories` | Load via `load_game_data()`. |
| `tools/qa/audit_high_realm_breakthrough_growth.gd:45`, `tools/qa/audit_npc_breakthrough_growth.gd:44` | `events_stories` (direct `_load_json_dict`) | Load via `DataRegistry` / `GameData` instead of direct file read. |
| `tools/design/combat_sim/export_combat_library.py:22,364,386,409`, `compile_parity_export.py:101`, `export_rankings_calibration.py:34`, `fight.py:255-258`, `test_engine.py:1422,2737` | `combat_effects`, `world_history` | Load via `load_game_data()`. |
| `tools/design/dao/lint_dao.py:29,194,683,739,1129-1137` | `combat_effects` | Load via `load_game_data()`. |
| `tools/design/ranking/export_cast_ratings.gd:128-129,343` | `world_history` (uses `GameData` + hash digest) | Verify `world_history_version` digest hashes deterministic merged JSON or shard manifest + sorted shards. |
| `tools/design/export_notebooklm_bundle.py:2337,2340`, `tools/design/world/assign_build_levels.py:1786`, `assign_content_levels.py:940,949`, `check_act7_packs.py:318`, `check_act8_packs.py:390`, `lint_compiled_builds.py:22,345`, `detect_undertuned_components.py:64`, `sync_cast_dao.py:23`, `tools/design/map/land_birth_measure.py:30` | `events_stories`, `world_history`, `world_provinces` | Load via `load_game_data()`. |
| `tools/asset-pipeline/places/build_pilot_comparison.py:27`, `build_place_dossiers.py:387-388`, `portraits/gen_*.py`, `portraits/install_authored.py:23` | `world_provinces`, `world_history` | Load via `load_game_data()`. |
| `tools/run-tests-balanced.py:540` | Path-to-test-suite mapping (`world_history.json`) | Match both `assets/data/<stem>.json` and `assets/data/<stem>/*` prefixes in affected-test routing. |
| `tests/unit/tools/test_qa_and_l10n_gates.py:58,95`, `tests/unit/tools/test_exported_data.py:371,425` | Direct file assertions on `events_stories.json` / `world_provinces.json` | Update assertions to validate sharded directory + manifest when sharded. |

---

## 4. Backwards-Compatible Dual-Read Migration Sequence

Execute the follow-up PR in 4 clean commits (or staged checkpoints) so every intermediate state is green and bisectable:

1. **Stage 1 — Dual-Read Loaders (Zero Data Move Yet):**
   - Implement `_shard_manifest.json` support in `src/core/data/data_registry.gd` (`DataRegistry.load_dir()`), keeping `test_load_dir_flat_json_skips_non_json_and_subdirs` green for non-manifest folders.
   - Replace direct `FileAccess.open("res://assets/data/world_history.json")` in `src/ui/windows/codex_window.gd:1817` with `DataRegistry` / dual-read access.
   - Add `tools/qa/data_loader.py` (stdlib-only) with unit tests covering single-file fallback, sharded merge, duplicate-key rejection, and deterministic order.
   - Migrate `tools/site/common.py`, `tools/l10n/*`, `tools/qa/*`, `tools/design/*`, and `tools/asset-pipeline/*` to `load_game_data()`.
   - **Gate:** Entire existing test suite (`python -I tools/check.py` + GdUnit4) passes with the original monolithic files still untouched.

2. **Stage 2 — One-Shot Sharder Script & Semantic Equivalence Proof:**
   - Write a deterministic migration script (e.g., `tools/qa/shard_mega_json.py --verify`) that splits each target file into its shard directory, formats every shard with `tools/qa/format_json.py`, reloads the merged document through `data_loader.load_game_data()`, and asserts **`json.loads(original) == merged_doc` (strict equality, 100% lossless)**.
   - Migrate **one file at a time** in lowest-risk-first order:
     1. `world_provinces.json` -> `assets/data/world_provinces/` (20 regions; smallest consumer set)
     2. `combat_effects.json` -> `assets/data/combat_effects/` (verify `lint_glossary.py` 6,051-key SHA-256 + `export_combat_library.py --check` + `lint_dao.py --check`)
     3. `events_stories.json` -> `assets/data/events_stories/` (verify `check_event_hooks.py` + `event_data_validator.gd`)
     4. `world_history.json` -> `assets/data/world_history/` (verify `world_data_version` check + `codex_window.gd` beast portraits + `cast_ratings.json` digest)
   - Remove the superseded monolithic `assets/data/<stem>.json` in the same commit as its shard directory so single-source-of-truth never splits into two drifting copies.

3. **Stage 3 — Update Manifests, Export Presets & Affected-Test Routing:**
   - Update `tools/qa/exported_data_manifest.json` paths for the 3 retired-exporter sharded domains (`combat_effects`, `world_history`, `world_provinces`) to point at their shard directories (`assets/data/<stem>`).
   - Verify `export_presets.cfg` includes `*.json` under subdirectories of `assets/data/` in exported `.pck` / Web WASM builds!
   - Update `tools/run-tests-balanced.py` path prefix mappings so editing any file under `assets/data/<stem>/` triggers the domain's unit & integration test suites.

4. **Stage 4 — Full Verification Checklist (PR Exit Gate):**
   - [ ] `python -I tools/check.py --scripts` -> PASS (including `exported_data`, `data_refs`, `l10n`, `glossary`, `event_hooks`, `combat_library`, `dao_lint`)
   - [ ] `python -I tools/qa/format_json.py --check assets/data/*/*.json` -> PASS
   - [ ] `python -I tools/qa/check_data_refs.py --check` -> PASS (all 126k+ IDs/refs)
   - [ ] `python -I tools/site/build_site.py --check` (or full rebuild + `verify_site.py`) -> PASS
   - [ ] `python -I -m unittest discover -s tests/unit/tools -v` -> PASS
   - [ ] `python -I tools/run-tests-balanced.py tests/unit/core/data_registry_test.gd tests/unit/events tests/unit/combat tests/unit/world tests/unit/character/linh_can_land_test.gd` -> PASS
   - [ ] Full `python -I tools/run-tests-balanced.py --all --jobs 8` -> PASS
   - [ ] Launch game in headless / interactive smoke check (title -> new world -> province panel -> codex beast portraits -> combat preview) -> PASS with retained screenshot evidence.
