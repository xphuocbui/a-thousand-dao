# Regression Suite Manifest & Coverage Gap Report

> **Last Updated:** 2026-12-04
> **Mode:** Audit (static inventory & cross-reference; Godot not executed in this pass)
> **Workflow / QA Level:** `modes.rigor: standard` (`workflow: standard`, `qa.level: standard` via `project.yaml`)
> **Total Test Files Inventoried:** `476` non-`.uid` files (`302` GdUnit4 `.gd` suites / `305` runner units, `0` skipped/ignored)
> **Critical-Path Coverage:** `49 / 49` active implemented systems in `design/gdd/systems-index.md` have automated tests (`100%` system-level coverage; `#29` LLM GM is parked, `#38` Audio `story-004` awaits external OGG drop-in). `7` of `224` `src/gameplay/` + `src/ui/` files have `0` direct references in `tests/`, and `21` have only `1` test file reference.

---

## How to Run

```powershell
# Full balanced GdUnit4 suite (Logic, Integration, Parity, UI — 305 units)
python -I tools/run-tests-balanced.py --all --jobs 10

# Non-Godot & native supporting gates
python -I tools/design/combat_sim/test_engine.py
python -I tools/design/combat_sim/parity_export.py --check --quick
python -I tools/design/dao/lint_dao.py --check --selftest
python -I tools/l10n/lint_strings.py --json
python -I tools/l10n/run_l10n_ci.py --skip-godot
```

---

## 1. Test Inventory (`tests/`)

| Category | Subdirectories | File Count (non-`.uid`) | Notes |
|---|---|---:|---|
| `tests/unit/` | `27` (`balance`, `beasts`, `build`, `character`, `codex`, `combat`, `core`, `crafting`, `cultivation`, `dao`, `dao_do`, `debug_terminal`, `economy`, `events`, `interaction`, `items`, `l10n`, `meta`, `quests`, `random`, `ranking`, `relationships`, `sects`, `session`, `tribulation`, `ui`, `world`) | `237` | All `*_test.gd` GdUnit4 suites |
| `tests/integration/` | `18` (`beasts`, `codex`, `crafting`, `cultivation`, `dao`, `dao_do`, `debug_terminal`, `economy`, `events`, `interaction`, `l10n`, `meta`, `quests`, `relationships`, `session`, `tribulation`, `ui`, `world`) | `64` | `62` `.gd` GdUnit4 suites + `2` debug terminal scripts (`pipe_interactive.js`, `smoke_commands.txt`) |
| `tests/parity/` | `(root)`, `compile/`, `expected/`, `fixtures/` | `129` | `3` `.gd` suites (`combat_parity_test.gd` [4 shards], `compile_parity_test.gd`, `native_compile_parity_test.gd`), `2` config/case JSONs, `62` fixtures, `62` expected snapshots |
| `tests/performance/` | `combat/` (`7`), `dao_do/` (`6`), `world/` (`30`) | `43` | Standalone benchmark/probe scripts (not run by `run-tests-balanced.py --all`) |
| `tests/framework/` | `(root)` | `3` | `dao_test_suite.gd`, `scripted_rng.gd`, `test_fixtures.gd` |
| **Total** | **—** | **`476`** | **`302` `.gd` test files (`305` GdUnit4 units), `0` skipped/ignored** |

---

## 2. Registered Regression Tests by System (`design/gdd/systems-index.md`)

| System Range / Domain | Systems Covered | Key Registered Test Suites | Status |
|---|---|---|---|
| **Core & Persistence** (`#1`–`#5`) | Data-Driven Config, Sim Core, World DB, Time & Turn, Save/Load | `tests/unit/core/{data_registry,game_data,rng_utils,save_store,breakdown,text_norm}_test.gd`, `tests/unit/random/rng_utils_stable_hash_test.gd`, `tests/unit/session/{save_load_hardening,time_and_turn_hardening}_test.gd`, `tests/unit/world/{world_db_hardening,world_db_index,world_db_soa,world_core_native_parity}_test.gd` | COVERED |
| **Character & Progression** (`#6`–`#12`) | Spiritual Roots, Character Stats, Realms, Công Pháp, Đạo Đồ + Cluster Mastery, Progression Edges, Codex & Karmic Carryover | `tests/unit/character/*_test.gd` (`12`), `tests/unit/cultivation/*_test.gd` (`6`), `tests/unit/dao_do/*_test.gd` (`4`), `tests/unit/codex/*_test.gd` (`5`), `tests/integration/codex/*_test.gd` (`4`), `tests/integration/cultivation/progression_edges_perk_pick_test.gd`, `tests/integration/dao_do/dao_do_side_trees_test.gd` | COVERED |
| **Economy & Crafting** (`#13`–`#20`, `#43`, `#45`) | Item DB, Spirit Herbs, Alchemy, Artifact Refining, Formations, Talismans, Spirit Beasts/Insects, Market, Regional Economy, Trade Goods | `tests/unit/items/*_test.gd` (`7`), `tests/unit/crafting/*_test.gd` (`17`), `tests/unit/beasts/*_test.gd` (`3`), `tests/unit/economy/*_test.gd` (`12`), `tests/integration/crafting/*_test.gd` (`4`), `tests/integration/beasts/*_test.gd` (`6`), `tests/integration/economy/*_test.gd` (`4`) | COVERED *(thin on `MaterialBag`)* |
| **Combat, Modifiers, Effects, Rankings, Tribulation** (`#21`, `#21a`, `#21b`, `#22`, `#40`, `#41`, `#44`) | Combat, Defence & Healing, Damage Types, Heavenly Tribulation, Modifiers, Effects, Power Rankings | `tests/unit/combat/*_test.gd` (`12`), `tests/parity/{combat,compile,native_compile}_parity_test.gd` (`62` golden fixtures), `tests/unit/ranking/*_test.gd` (`6`), `tests/unit/tribulation/*_test.gd` (`8`), `tests/integration/tribulation/*_test.gd` (`2`) | COVERED |
| **World, Sects, NPC Builds, Provinces, Abode, Great Projects** (`#24`–`#28`, `#47`–`#49`) | NPC Builds, Travel & Map, Sects, World Gen, Living World Tick, Cave Abode, Provinces, Great Projects | `tests/unit/build/*_test.gd` (`3`), `tests/unit/sects/*_test.gd` (`5`), `tests/unit/world/*_test.gd` (`39`), `tests/integration/world/*_test.gd` (`8`) | COVERED |
| **Events, Interaction, Quests, Traits, Relationships** (`#23`, `#30`, `#31`, `#42`, `#46`) | Event Engine, NPC Interaction, Quests, NPC Traits, NPC Relationships | `tests/unit/events/*_test.gd` (`4`), `tests/unit/interaction/*_test.gd` (`3`), `tests/unit/quests/*_test.gd` (`3`), `tests/unit/relationships/*_test.gd` (`3`), `tests/integration/events/*_test.gd` (`2`), `tests/integration/interaction/npc_interaction_e2e_test.gd`, `tests/integration/quests/*_test.gd` (`2`), `tests/integration/relationships/relationships_property_test.gd` | COVERED |
| **The Way (`#39`)** | 93 Ways, Cast Dao, Track B/C Hooks, Way Trials & Slips | `tests/unit/dao/{dao_way_loader,cast_scripted_dao,track_c_r15b_and_prep_choices}_test.gd`, `tests/unit/combat/fight_track_{b1_statuses,b2_ops_and_readables,c_hooks}_test.gd`, `tests/unit/events/{cast_dao_awakening_stories,player_dao_world_content}_test.gd`, `tests/integration/dao/{dao_way_session,dao_way_combat_and_npc,dao_world_trials_and_slips}_test.gd`, `tests/integration/ui/ui_the_way_test.gd` | COVERED |
| **Meta, Guidance, L10n, Debug Terminal, UI, Audio** (`#32`–`#38`) | Achievements, Balance Harness, Localization, Guidance, Debug Terminal, Game UI, Audio | `tests/unit/meta/*_test.gd` (`4`), `tests/unit/balance/balance_harness_test.gd`, `tests/unit/l10n/*_test.gd` (`7`), `tests/unit/debug_terminal/*_test.gd` (`2`), `tests/unit/ui/*_test.gd` (`48`), `tests/integration/meta/*_test.gd` (`3`), `tests/integration/l10n/*_test.gd` (`5`), `tests/integration/ui/*_test.gd` (`12`) | COVERED *(except `#38` `story-004` audio drop-in)* |
| **LLM Game Master (`#29`)** | Parked offline narrative generator | — (`src/gameplay/narrative/narrator.gd`, `llm_service.gd`) | EXEMPT (Parked `2026-11-15`) |

---

## 3. Bug & Recent Commit Drift Audit

### Closed / Resolved Bugs (`production/qa/bugs/*.md`)

| Bug File | System | Severity / Status | Regression Test Status | Notes |
|---|---|---|---|---|
| `production/qa/bugs/2026-11-23-session-test-shutdown-crash.md` | Session / Ranking (`GameSession`, `SeasonBatch`, `RatingWorkerPool`) | S2 / **Fixed** (`ff54e419b`, 2026-12-03) | **HAS REGRESSION TEST** (`tests/integration/session/session_predelete_teardown_test.gd`, 5 cases + `tests/unit/session/session_reads_test.gd`) | Covers `NOTIFICATION_PREDELETE` teardown with `ratings_background = true`, `rating_workers = 2`, and explicit `shutdown()` idempotency |
| `production/qa/bugs/2026-11-23-season-end-waits-for-ratings.md` | Ranking / WorldTick (`SeasonBatch`, `ADR-0015`, `ADR-0014`) | Perf / **Resolved / Superseded** (2026-12-02) | **HAS REGRESSION TEST** (`tests/unit/ranking/rating_native_batch_test.gd`, `rating_season_batch_test.gd`, plus `TenThousandDaos.console.exe -- --world-ticker-profile --ratings on`) | Superseded by C++17 `fight_core` & `world_core` |

### Recent Git History (`git log -n 40 --oneline`)

- **29 of 40** recent commits touched `src/`, `native/`, or `tests/`.
- **28 of 29** code/native commits included corresponding test additions or updates in `tests/`.
- **1 commit without `tests/` changes:** `05f4db677` (`native/fight_core/wasm/build_wasm.py`, `fight_wasm_api.cpp`, `verify_wasm.cjs`) — carries its own Node verification harness (`native/fight_core/wasm/verify_wasm.cjs`) outside `tests/`.
- **Live Working-Tree Drift Note (`production/qa/smoke-2026-12-03.md`):** Uncommitted Trade Goods UI edits written concurrently after the `2026-12-03 22:27` release export introduced `11` banned `★` (`U+2605`) hits and `3` uncovered `G_tofu` glyphs (`U+2605`, `U+2199`, `U+2194`) in `src/ui/windows/economy_window.gd` and `src/ui/windows/province_window.gd`, failing `tests/unit/l10n/font_stack_and_symbols_test.gd` (`2` assertions) on the live tree.

---

## 4. Known Coverage Gaps & High-Risk Blind Spots

### Unreferenced `src/gameplay/` & `src/ui/` Files (`7 / 224` files with 0 direct test refs)

| Source File | Role | Risk / Gap Assessment |
|---|---|---|
| `src/gameplay/items/material_bag.gd` (`MaterialBag`) | Cheapest-first material counting & spending shared by `formations.gd` & `talismans.gd` | **MEDIUM GAP** — Only tested indirectly; no unit test directly verifies cheapest-first `base_value` sort order, rarity floor, partial stack deduction, or `db.remove("items", it.id)` on depletion. |
| `src/gameplay/combat/fight/art_override.gd` | Combat art override data struct | **LOW** — Pure data struct exercised indirectly via `fighter_compiler.gd` / `fight.gd`. |
| `src/gameplay/combat/fight/extra_ward_def.gd` | Combat extra ward data struct | **LOW** — Pure data struct exercised indirectly via `fight.gd`. |
| `src/gameplay/combat/fight/ward_shield_def.gd` | Combat ward shield data struct | **LOW** — Pure data struct exercised indirectly via `fight.gd`. |
| `src/gameplay/combat/fight/native/native_unpack.gd` | Native `fight_core` result unpacker | **LOW** — Exercised indirectly via `fight_backend.gd` & `fight_native_parity_test.gd`. |
| `src/gameplay/narrative/narrator.gd` (`Narrator`) | LLM/template storyteller (`#29`) | **EXEMPT** — System `#29` (LLM GM) is parked (`2026-11-15`). |
| `src/ui/map/terrain_view.gd` (`TerrainView`) | Relief terrain shader renderer (`canvas_map_terrain.gdshader`) | **EXEMPT** — Visual-only rendering layer. |

### Thin Coverage (`21` files with only `1` test file reference)

- **Gameplay (`3` files):**
  - `src/gameplay/combat/fight/stack_math.gd` → only `tests/unit/combat/fight_mechanisms_test.gd`
  - `src/gameplay/dao_do/native_dao_do_allocator.gd` → only `tests/unit/build/dao_do_allocator_native_parity_test.gd`
  - `src/gameplay/items/item_stats.gd` → only `tests/unit/items/named_items_test.gd`
- **UI (`18` files):**
  - `src/ui/dao_do/{dao_do_minimap,side_tree_view}.gd`
  - `src/ui/fight/{fight_log_view,fight_stat_bar,fighter_card_view}.gd`
  - `src/ui/hud/{alert_row,onboarding_hint_banner,ui_scale}.gd`
  - `src/ui/map/{alive_layer,border_mesh,bubble_layout}.gd`
  - `src/ui/tooltip/tooltip_chain.gd`
  - `src/ui/windows/{auction_house,companion_material_picker,perk_picker_overlay,rankings_window,refining_window,talisman_screen}.gd`

### Recommended Actions & High-Risk Blind Spots

| Priority | Area / Suggested Path | Covers | Reason / Risk |
|---|---|---|---|
| **HIGH** | Human Desktop Playtests (`production/qa/playtests/`) | `Gate Blocker #2`, Windows IME (`Telex`/`Unikey`/`EVKey`), NVDA/Narrator `LIVE_POLITE`, `16.7 ms` live frame pacing | `production/qa/playtests/` currently has **`0`** reports; headless tests cannot catch desktop IME, screen-reader, or live GPU/UI hitch regressions. |
| **HIGH** | `m3-audio-integration` `story-004` | `assets/audio/*` OGG drop-in, `4–12 s` silence gap, `4 s` fade-out transitions | Infrastructure is tested (`audio_integration_test.gd`, `ui_audio_dropin_and_settings_test.gd`), but real `.ogg` assets are not yet dropped in or verified in `.pck`. |
| **MEDIUM** | `tests/unit/items/material_bag_test.gd` | `MaterialBag.count()` & `MaterialBag.spend()` | Shared crafting dependency (`formations.gd`, `talismans.gd`) has no direct unit test for cheapest-first ordering, partial stack consumption, or `db.remove()` cleanup. |
| **MEDIUM** | CI / Polish Gate Hook for `verify_wasm.cjs` & `tests/performance/` | `native/fight_core/wasm/verify_wasm.cjs`, `tests/performance/` (`43` probes) | Neither is invoked by `tools/run-tests-balanced.py --all`; WASM or perf probe drift can go unnoticed between manual runs. |
| **LOW** | `tests/unit/combat/stack_math_test.gd` | `src/gameplay/combat/fight/stack_math.gd` | Core combat stack-math helper currently has only `1` test file reference (`fight_mechanisms_test.gd`). |

---

## Quarantined Tests

| Test File | Function | Reason | Quarantined Since |
|---|---|---|---|
| *(none)* | — | `0` skipped or `@ignore` tests found across `tests/` | — |
