INVENTORY: TOTAL_V1_FILES=482 SKIP_GODOT_UI=141 ALREADY_COVERED=169 MIGRATE_HIGH_VALUE=172

# Wave 15 Preparation — v1 -> v2 Historical Content, Narrative & Invariant Test-Gap Inventory (`R8_T01`)

## 1. Executive Summary & Exact Accounting

A complete, file-by-file read-only audit was conducted across all **482** GdUnit4 test suites (`extends DaoTestSuite`, containing `>= 1` `func test_*`) in `C:\Users\xphuo\IdeaProjects\my-game-oracle\tests\**` (`unit/`: 400, `integration/`: 79, `parity/`: 3), cross-referenced against the entire v2 verification baseline:
- **v2 Rust test surface**: `768` `#[test]` functions across 14 workspace crates (`sim-core`, `sim-data`, `sim-rules`, `sim-combat`, `sim-state`, `sim-world`, `sim-story`, `sim-session`, `sim-api`, `napi-sim`, `napi-steam`, `sim-oracle-tests` — ~905 total executed Rust test cases including parameterized/oracle tables), covering `62/62` combat parity fixtures, `70/70` Đạo Đồ effects, `379/379` trigger-action pairs, `633/633` `not_run` skips, `200` DLL fuzz fights, `234` action vectors across `196/196` actions, `32`-hook step replay, and `35`-check multi-seed soak.
- **v2 Web/Desktop test surface**: `249+` Node/Playwright test cases (`v2/apps/web/tests/*.test.ts`, `*.spec.ts`, `v2/apps/web/scripts/test-*.mjs`, `v2/apps/desktop/scripts/test-*.mjs`), including the `40,960`-row `EscRouter` truth table, `L6` 23-route x 2-resolution x 3-locale Playwright matrix, audio/VFX/GLSL checks, and atomic desktop persistence.

| Classification Bucket | v1 GdUnit4 Files | Share | Summary |
|---|---:|---:|---|
| `SKIP_GODOT_UI` | **141** | 29.3% | Godot scene-tree/Control/shader/AccessKit/DebugTerminal UI suites superseded by v2 Playwright/Node/EscRouter 40,960, plus Godot-only GDExtension-adapter, `data.bin`/SoA cache, `NOTIFICATION_PREDELETE`, `--rating-worker`, and parked-LLM tests |
| `ALREADY_COVERED_V2` | **169** | 35.1% | Pure logic, combat, action, economy, auction, sect, tie, save/codec, soak, and agency suites whose assertions are already covered or strictly exceeded by v2 tests (every file cites verified existing v2 test files) |
| `MIGRATE_HIGH_VALUE` | **172** | 35.7% | Uncovered historical content/88-JSON/Tier-2 L10n linters, event/story/quest/dialogue/prose integrity gates, Tribulation AC-TK-68..79 & Ascension, Đạo Đồ/301-Way graph lint, Formula J/100k anti-arbitrage, Achievements/Codex/Karma/Rebirth, Observer twin-world hash invariance, and historical BUG-0004..0052 edge cases |
| **TOTAL (`X = Y + Z + W`)** | **482** | **100.0%** | **100% of v1 GdUnit4 test files accounted for (0 omitted, 0 duplicated)** |

> **Non-GdUnit4 files in `my-game-oracle/tests/` (explicitly accounted for outside `TOTAL_V1_FILES=482`):** `3` GdUnit4 harness/helper files (`framework/{dao_test_suite,scripted_rng,test_fixtures}.gd`), `42` standalone `SceneTree`/`Node` benchmark/probe scripts (`performance/**/*.gd`, 0 `test_*` funcs), `27` Python tooling tests (`unit/tools/test_*.py`, already mirrored in `my-game/tests/unit/tools/`), `3` web-site planner tests (`unit/site/*.test.cjs`), `126` parity fixture JSONs (`parity/**/*.json`), `1` benchmark `.tscn`, `1` debug pipe `.js`, `2` `.txt`, `3` `.md`, and `527` `.uid` sidecars.

### Top 7 Critical Blind Spots Uncovered in v2 (Why Wave 15 Matters)

Direct static cross-probing of all `v2/crates/*/tests/**` files confirmed **zero** (or smoke-only) test coverage in v2 for:
1. **Event/Story Graph & Content Integrity (`sim-story`)**: `sim_story::events::validator::validate_library` has **0** test callers in v2. None of v1's `EventDataValidator` rules run on real `assets/data/events_*.json` (342 stories, 1,112 story events, 915 hooks, 224 pulses): dangling refs, zero repeatable `tree_point` exploits, 50/50 sect coverage, 69 cast Đạo awakening stories, 93 way trials, 54 trait hooks, 0 missing `visible_when_locked` hints, 0 VI/EN `{token}` mismatches.
2. **`visible_when_locked` Special-Branch Contract (`sim-story`)**: Implemented in 5 v2 source files (`defs_story.rs`, `ingest_story.rs`, `convert.rs`, `materialize.rs`, `stories.rs`), **0** tests in v2.
3. **88-JSON Cross-File & Tier-2 L10n Provenance Linters (`sim-data`)**: `full_85_stems_parity.rs` and `loader_and_assets.rs` verify syntax and top-level counts only — **0** tests verify 1,694 provenance lore IDs, 754 named item bases/provenance, 50 diagram origins, 6,051 `combat_effects` overlay keys, `character_stat_labels` completeness, Continent-11 supply coverage, or continent route connectivity.
4. **Tribulation AC-TK-68..79 Lint & 4-Wave Lv110 Ascension (`sim-combat`)**: **0** tests for `tribulation_bosses.json` lint (escape-art ban, multiplier/power/kill-time bounds), `wave_slots` 4-wave Ascension, HP/Qi carryover curves, or all 6 wave-ending rulings (double-KO 1 HP, flight, grave-wound draw).
5. **Economic Anti-Arbitrage & Refining Formula J (`sim-rules` + `sim-world`)**: **0** tests for Refining/Talisman Formula J margin ceilings, telescoping parity, 100k randomized `sell < buy` anti-arbitrage, Pavilion 25% pool cap & 2-year vault expiry, or `compact_keeper` non-conquest doctrine.
6. **Meta-Progression (`sim-session`)**: **0** tests for One Life `death_reloaded` prestige blocking, `rebirth_recognition`, Continue 64-season rebirth tick + destroyed-lineage karma refund, hidden-place candidate masking, and all 13 achievement evaluators.
7. **Observer Twin-World `sim_projection_hash` Invariance & Out-of-Fight Đạo Đồ Effects (`sim-session` + `sim-rules`)**: **0** tests proving different Observer watchlists/memorials produce bit-identical `sim_projection_hash`, and **0** tests for `#6496 Spirit Garden`, `Alchemist's Heart`, `Earth Vein Tap`, or Linh Căn `road_purity` / `land_factor` / Tẩy Tủy Đan draw order.

## 2. Wave 15 Migration Blueprint — `MIGRATE_HIGH_VALUE` Grouped by Target v2 Rust Crate

Every proposed test file obeys the v2 workspace **crate DAG** (`sim-core -> sim-data -> sim-rules -> sim-combat -> sim-state -> sim-world -> sim-story -> sim-session`), stays strictly **`<= 780` LOC**, and is completely file-disjoint so Wave 15 can execute all **21** files across parallel crate lanes with zero merge conflicts.

| Target v2 Crate | Proposed Wave 15 Test Files | Source v1 Suites | Est. Total LOC | Wave 15 Priority |
|---|---:|---:|---:|---|
| `sim-data` | 3 | 21 | ~1,760 | P0 (Data/L10n Gates) |
| `sim-rules` | 4 | 35 | ~2,620 | P0/P1 (Dao/LinhCan/Formula-J/Prose) |
| `sim-combat` | 2 | 11 | ~1,160 | P0/P1 (Tribulation Lint/Ascension) |
| `sim-world` | 4 | 33 | ~2,220 | P1 (Provinces/Anti-Arbitrage/Compact) |
| `sim-story` | 4 | 32 | ~2,680 | P0 (Narrative/Event Graph) |
| `sim-session` | 3 | 36 | ~2,000 | P1 (Achievements/Observer/Time-Turn) |
| `sim-state` | 1 | 4 | ~480 | P1 (WorldDB Property/Compaction) |
| **Total** | **21** | **172** | **~12,920** | **All <= 780 LOC/file, 100% DAG-pure** |

### Crate `sim-data` (3 proposed files, 21 v1 suites)

#### M01. `v2/crates/sim-data/tests/v1_migrated_items_and_crafting_lint.rs` (~620 LOC) — Items, Crafting, Companions, Diagrams & Stat-Key Cross-File Integrity Linter
- **Target v2 crate & file**: `sim-data` -> `v2/crates/sim-data/tests/v1_migrated_items_and_crafting_lint.rs` (estimated `620` LOC, strictly `<= 780`)
- **Source v1 test paths (8 files, 50 v1 tests / 3,515 v1 LOC)**:
  - `unit/beasts/companion_data_lint_test.gd` (4T, 758L)
  - `unit/crafting/refining_data_lint_test.gd` (6T, 548L)
  - `unit/crafting/talisman_data_catalogue_test.gd` (5T, 641L)
  - `unit/crafting/diagram_catalogue_test.gd` (5T, 105L)
  - `unit/items/named_items_test.gd` (13T, 214L)
  - `unit/items/craft_treasures_and_pills_test.gd` (5T, 552L)
  - `unit/character/stat_keys_test.gd` (5T, 68L)
  - `unit/combat/buildcraft_masterworks_and_capstones_test.gd` (7T, 629L)
- **Exact invariants & assertions to migrate**:
  - All 754 `items_named.json` templates reference valid `items_artifacts.bases`, grade `1..=4`, zero `than_thuc` cost / zero dead `than_thuc_cost_pct`, and valid `combat_library`/`combat_effects` IDs.
  - All 50 `crafting_diagrams.json` entries are unique, fit their realm at Lv1, stay strictly under reservation cap, use engine-supported rule ops, monotonically open nodes/links across levels, and enable NPC use on starter; masterwork art pools cover all 32 artifact bases with archetype matching.
  - Companion v2 schemas (`creatures_linh_thu.json` schema v2, retired v1 keys absent, `feed_lt_by_season == [2,10,75,500,3750]`, `beast_base_share == 0.35`, 8 families, 21 authored beasts; `creatures_linh_trung.json` 8 species) and `AC-SB-24a` Continent-11 material supply coverage.
  - `crafting_refining.json` v2 schema (retired keys absent, difficulty `[40,60,75,85,90]`, `v_mat`, R2-R4 materials + Continent-11 supply + shelf-cap reachability) & `crafting_talismans.json` (12 templates, art/ward refs in `combat_library`, Cap #13 & 5 modifier keys).
  - Act X catalogue invariants (28 herbs, 35 pills, 12 abode arrays, 7 treasure kinds), every stat key used across item/trait/dao/formation JSONs exists in `character_stat_labels.json`, all 25 `dao_do_capabilities.json` IDs `1..=25` with closed-set `npc_effect.type`, and every breakthrough pill tag has a recipe in `items_recipes.json`.
- **Bug-catching value**: v2 `sim-data` currently validates only JSON syntax and top-level record counts (`full_85_stems_parity.rs`). Without cross-file ID/stat-key/supply linters, a typo in a stat key silently drops modifiers on `StatSheet`, a broken art ID crashes combat compilation, and missing Continent-11 supply soft-locks crafting.

#### M02. `v2/crates/sim-data/tests/v1_migrated_l10n_and_provenance_lint.rs` (~580 LOC) — Tier-2 L10n Overlays, 1,694 Provenance Lore IDs, Glossary & Achievements Catalogue Lint
- **Target v2 crate & file**: `sim-data` -> `v2/crates/sim-data/tests/v1_migrated_l10n_and_provenance_lint.rs` (estimated `580` LOC, strictly `<= 780`)
- **Source v1 test paths (6 files, 26 v1 tests / 1,910 v1 LOC)**:
  - `unit/l10n/provenance_lore_l10n_test.gd` (2T, 119L)
  - `unit/l10n/tier2_overlays_and_data_bin_test.gd` (3T, 170L)
  - `unit/l10n/glossary_lint_test.gd` (4T, 181L)
  - `unit/l10n/runtime_overlay_and_chrome_l10n_test.gd` (10T, 685L)
  - `unit/items/item_provenance_and_diagrams_test.gd` (3T, 199L)
  - `unit/meta/achievements_catalogue_and_store_test.gd` (4T, 556L)
- **Exact invariants & assertions to migrate**:
  - All 1,694 live provenance lore IDs (`items_named`, `items_cong_phap` templates, `combat_library` arts) resolve clean, non-empty VI and EN entries via `L10nOverlayLoader` with zero `[MISSING:` markers, zero square-bracket glosses `[...]`, and zero forbidden aliases (`Bắc Thần Minh Ước`, `Cửu Châu`).
  - All 754 `items_named` provenance stamps and all 50 `crafting_diagrams` school-lineage origins resolve cleanly with distinct EN vs VI text.
  - `meta_achievements.json`: >= 40 badges across 6 categories, all 18 legacy IDs preserved, zero gameplay rewards, 100% VI & EN overlay coverage for every badge name/desc, and zero glossary Rule C2 `Kim Đan` violations.
  - All 6,051 canonical `combat_effects.json` keys and all `traits.json` tooltip keys intact and present in VI/EN Tier-2 overlays; `events_templates`/`events_hooks`/`world_scripted_events`/`cast_life_events` EN overlays free of raw `{token}` mismatches and Vietnamese leaks (`tin đồn`, `tán tu`, `Nhất Mạch`).
  - All 1,494 places in `world_place_lore.json` have distinct VI & EN lore; all 44 spirit beasts have readable VI & EN overlays; glossary immutability rules C1-C10 hold on shipped data.
- **Bug-catching value**: v2 `loader_and_assets.rs` only verifies the number of overlay JSON files (`53`/`53`/`41`), not key completeness or hygiene. Migrating this catches missing translations, raw placeholder leaks, and forbidden canon aliases across all 106 EN/VI Tier-2 JSON files.

#### M03. `v2/crates/sim-data/tests/v1_migrated_world_and_geo_lint.rs` (~560 LOC) — Continent Graph, 28 Named Routes, Tile Secrets, 50 Sects & Great Projects Static Lint
- **Target v2 crate & file**: `sim-data` -> `v2/crates/sim-data/tests/v1_migrated_world_and_geo_lint.rs` (estimated `560` LOC, strictly `<= 780`)
- **Source v1 test paths (7 files, 43 v1 tests / 2,587 v1 LOC)**:
  - `unit/world/continent_data_test.gd` (11T, 163L)
  - `unit/world/world_named_routes_test.gd` (3T, 343L)
  - `unit/world/world_tile_secrets_and_evergreen_test.gd` (10T, 809L)
  - `unit/world/world_depth_export_test.gd` (6T, 95L)
  - `unit/sects/sect_archetypes_and_wonders_test.gd` (6T, 288L)
  - `unit/world/great_projects_schema_and_save_test.gd` (4T, 556L)
  - `unit/cultivation/progression_edges_config_test.gd` (3T, 333L)
- **Exact invariants & assertions to migrate**:
  - `world_continent.json`: zero broken place/region/route references, approved entity counts, symmetric route graph with positive lengths, BFS connectivity across all settlements except the 2 known off-road minor seats (`AC-TM-128`), all 28 trunk highways/passes/sea lanes have valid endpoints and EN/VI parity, all 3 player origins map to approved start homes, and `land_element_means` sums to `1.0 +/- 1e-6`.
  - `world_history.json`: all 80 `tile_secrets` + 14 `legacy_tile_secrets` have unique names, valid origins, intact head-slot IDs/kinds/candidates, and VI/EN parity; `khuc_lao_dieu` kin tie is `grandparent_of`; exported cast people/beasts/ties/gained traits reference valid technique/sect/place IDs.
  - All 50 active sects map cleanly in `sects_teaching.json` to valid `items_cong_phap` IDs, resolve all 15 suffix-derived Hán-Việt leader titles, and cover 10 `archetype_dials` presets; all 10 `great_projects` kinds and 7 great-sect named wonders reference valid places with static-geography eligibility.
  - `character_edges.json` hygiene, Q1/Q4 locks, and `events_budgets` / `co_duyen` pool guardrails.
- **Bug-catching value**: Prevents disconnected continent routes, bad `land_element_means` normalization (which silently skews every cultivation rate), dangling sect teaching manuals, and broken tile secrets/wonders before worldgen even runs.

### Crate `sim-rules` (4 proposed files, 35 v1 suites)

#### M04. `v2/crates/sim-rules/tests/v1_migrated_dao_graph_and_effects_lint.rs` (~660 LOC) — Đạo Đồ v5 Full Graph Reachability, 863 Cluster Masteries, 301-Way Lint & Out-of-Fight Tree Effects
- **Target v2 crate & file**: `sim-rules` -> `v2/crates/sim-rules/tests/v1_migrated_dao_graph_and_effects_lint.rs` (estimated `660` LOC, strictly `<= 780`)
- **Source v1 test paths (8 files, 81 v1 tests / 4,612 v1 LOC)**:
  - `unit/dao_do/dao_do_tree_test.gd` (28T, 535L)
  - `unit/dao_do/dao_do_effects_test.gd` (9T, 139L)
  - `unit/dao_do/dao_do_mastery_test.gd` (7T, 892L)
  - `unit/dao_do/dao_do_out_of_fight_effects_test.gd` (8T, 568L)
  - `unit/dao_do/dao_do_side_tree_and_respec_test.gd` (12T, 810L)
  - `unit/dao/dao_way_loader_test.gd` (4T, 805L)
  - `unit/dao/dao_way_respec_and_glimpse_test.gd` (8T, 369L)
  - `unit/dao/dao_avatar_and_prep_choices_test.gd` (5T, 494L)
- **Exact invariants & assertions to migrate**:
  - Full BFS reachability of every v5 `dao_do_map.json` node from EVERY valid start (with Chaos gate open); 0 capabilities or keystones placed on roads; `path_to` deterministic tie-break (shortest -> highest value -> lowest ID); Chaos gate opens strictly >30 and scales by weakest; root-change live rescaling; Capability notable requires Core Formation (`AC-KMD-100`).
  - 100% of effect IDs referenced on `dao_do_map.json` exist in `combat_effects.json`; zero pending notables (all 11 live); Hundred Refinements half artifact power.
  - All 863/863 non-keystone clusters classify into the 19 valid `MasteryIndex` groups and all 43 keystones classify empty; monotonic budget curve under level drop; global uniqueness & transactional rollback; mastery unallocate unblocks branch respec.
  - All 4 out-of-fight/hybrid Đạo Đồ tree Effects: `#6496 Spirit Garden` (herb ripening + beast slot cap preserving existing beasts), `Sun That Never Sets` (closings stealth/Cap20/tam_ma_resist), `Alchemist's Heart` (`dan_doc` decay + first pill doubled), `Earth Vein Tap`, `Burning Lifespan`.
  - All 301/301 Dao Way graphs pass structural lint (zero dangling edges, negative fixtures rejected, `MP-04` zero dead prose-only purchasable nodes, K-craft capstones live, 301-way signal scopes exist in `dao.json`, `avatar_way_id` 0.5x `StatSheet` scaling, 5-offer affinity glimpses & reroll).
- **Bug-catching value**: v2 `dao_tests.rs` checks only 6 high-level scenarios and has ZERO tests for full v5 node reachability, 863/863 cluster classification, `Spirit Garden`/`Alchemist's Heart`/`Earth Vein Tap`, or 301-way dead-node linting.

#### M05. `v2/crates/sim-rules/tests/v1_migrated_linh_can_and_cultivation_rules.rs` (~640 LOC) — Linh Căn Birth/Land/Road-Purity/Change, Traits v2, StatSheet Curves & Cultivation Soft-Knee
- **Target v2 crate & file**: `sim-rules` -> `v2/crates/sim-rules/tests/v1_migrated_linh_can_and_cultivation_rules.rs` (estimated `640` LOC, strictly `<= 780`)
- **Source v1 test paths (11 files, 190 v1 tests / 3,780 v1 LOC)**:
  - `unit/character/linh_can_rules_test.gd` (32T, 429L)
  - `unit/character/linh_can_land_test.gd` (9T, 406L)
  - `unit/character/linh_can_purity_test.gd` (10T, 110L)
  - `unit/character/linh_can_change_test.gd` (13T, 189L)
  - `unit/character/character_stats_test.gd` (24T, 326L)
  - `unit/character/npc_traits_v2_test.gd` (15T, 619L)
  - `unit/cultivation/cultivation_rules_test.gd` (35T, 447L)
  - `unit/cultivation/cultivation_overflow_mitigation_test.gd` (4T, 171L)
  - `unit/cultivation/cong_phap_test.gd` (27T, 394L)
  - `unit/cultivation/progression_edges_test.gd` (10T, 173L)
  - `unit/cultivation/progression_edges_stat_sheet_test.gd` (11T, 516L)
- **Exact invariants & assertions to migrate**:
  - Linh Căn birth roll boundaries, exact RNG draw counts (13 uniform draws for 5-element, 0 derived draws for single root), seeded birth-rate distribution matching catalogue, Formula A2/D4 land factors (even land == uniform roll draw-for-draw, self-made reads no land, variant land boost draw-count invariance).
  - Float uncapped road purity (`AC-LC-56..58`, `AC-KMD-97`): unowned road purity does not grant ownership, border roads raise Wind/Thunder past 100 via parents, Ice == Water+roads, island roads stack, Tẩy Tủy Đan stops at 100 counting roads & cycle-order weakest tie-break, Linh Căn Quả named element zero draws & 5th element rolls 3 derived variants in order.
  - Character Stats curves: positive-only herb growth bonus, uncapped alchemy success, pct mult floor 0, grid floor quantization, effective talent clamp vs base grade, resist clamp, toxicity penalty, 1/4 heart-demon natural decay, qi-deviation scaling.
  - Traits v2 Rule 7a catalogue load/validation, Rule 2a caps & opposition, F3 likes/dislikes, F4b root bonds, F5b talent inheritance drift, F6b coping fade/hardening & waning years.
  - Cultivation ladder level costs & overflow waste, C1 soft-knee breakthrough diminishing curve & smooth uncapped overflow backlash mitigation, Công Pháp directional harmony (Light counts as Fire, worst wins, catchup layer cost), itemized `kind:perk` Breakdown (`tho_nguyen` 1.20x lifespan, `dan_tam` alchemy divider, `to_truyen_linh_dien`, `bat_diet_dao_tam`).
- **Bug-catching value**: Cross-probe confirmed ZERO v2 tests for `road_purity`, `land_factor`, Tẩy Tủy Đan/Linh Căn Quả draw-order/tie-breaks, or C1 soft-knee overflow mitigation — regressions here silently break character generation and breakthrough math.

#### M06. `v2/crates/sim-rules/tests/v1_migrated_crafting_and_formula_j.rs` (~660 LOC) — Refining/Talisman Formula J Anti-Arbitrage, 50k Conservation, Herbs Formula B & EquipSlots
- **Target v2 crate & file**: `sim-rules` -> `v2/crates/sim-rules/tests/v1_migrated_crafting_and_formula_j.rs` (estimated `660` LOC, strictly `<= 780`)
- **Source v1 test paths (11 files, 96 v1 tests / 4,159 v1 LOC)**:
  - `unit/crafting/refining_economy_invariants_test.gd` (4T, 615L)
  - `unit/crafting/refining_grade_affix_blueprints_test.gd` (4T, 638L)
  - `unit/crafting/refining_success_fuel_knapsack_test.gd` (5T, 568L)
  - `unit/crafting/talisman_crafting_engine_test.gd` (8T, 716L)
  - `unit/crafting/diagrams_test.gd` (18T, 290L)
  - `unit/items/herb_equivalent_test.gd` (3T, 54L)
  - `unit/crafting/herb_rework_test.gd` (18T, 210L)
  - `unit/world/herb_fit_test.gd` (7T, 101L)
  - `unit/items/equip_slots_test.gd` (13T, 174L)
  - `unit/items/consumable_effects_test.gd` (5T, 240L)
  - `unit/items/item_card_test.gd` (11T, 553L)
- **Exact invariants & assertions to migrate**:
  - Refining anti-arbitrage: bound ops resale == 0, Mode A Delta value == 0, telescoping parity & personal dominance, fine-grid Formula J margin ceiling across full tier/grade/skill grid.
  - Refining F1 failure-divider Breakdown, F2 asymptotic `fuel_cut` (unbound vs personal), F3 `grade_cap`/`forge_scarred` clamp + `grade_cap == 0` guard, F4 affix bias (elementless/wind tie-break, `exclude_roles`), knapsack pinned tie-break, jewellery never rolls `liet`/`kien`.
  - Talisman F1 success Breakdown clamps & negative floors, root affinities (dual/elementless/thunder), F2 asymptotic ink & `p_altar`, calligrapher RNG order, and 50,000-trial Formula H conservation property.
  - Formations F1 strength, polarity-not-sign drawback scaling, F2 fuel rounding, effective level skill cap + keystone, ambush/blind full share, reservation cap & node budget.
  - Herb Formula B 3-part curve (maturity beats plateau, main herb never substituted, short-lived vs long-lived doubling, 5 basic + 6 multi-element fit, `hoa_linh_chi` volcano vs glacier), EquipSlots base/extra/uncapped `than_thuc` stepping + One Treasure x2.5 keystone, PillEffects/TreasureEffects non-mutating previews & `ItemCard` combat labels.
- **Bug-catching value**: Formula J anti-arbitrage, telescoping parity, `forge_scarred`, and Herb Formula B currently have ZERO tests in v2. A single rounding bug in crafting fuel or resale values creates an infinite spirit-stone exploit.

#### M07. `v2/crates/sim-rules/tests/v1_migrated_prose_and_dialogue_lint.rs` (~660 LOC) — ProseComposer EN/VI Corpus Parity, Entropy & Anti-Leak Lint + 12-Row Address Register
- **Target v2 crate & file**: `sim-rules` -> `v2/crates/sim-rules/tests/v1_migrated_prose_and_dialogue_lint.rs` (estimated `660` LOC, strictly `<= 780`)
- **Source v1 test paths (5 files, 62 v1 tests / 5,148 v1 LOC)**:
  - `unit/world/prose_composer_test.gd` (16T, 1818L)
  - `unit/world/test_cycle4_prose_and_chronicle.gd` (30T, 2408L)
  - `unit/world/test_cycle15_prose_polish.gd` (6T, 265L)
  - `unit/l10n/dialogue_voice_multi_locale_test.gd` (4T, 319L)
  - `unit/grand_sim/test_cycle11_opus_92_gates.gd` (6T, 338L)
- **Exact invariants & assertions to migrate**:
  - Real-asset `prose_composer.json` EN & VI 1:1 template ID parity, exact outcome banks preventing semantic contradictions, coda polarity direction (drawn war coda never uses winner language `C11-B`, single fronted clause `C11-C`), zero bereavement on tribulation survival.
  - Zero prose leaks across 600-2,500 composed events: zero English leaks in VI, zero `"Phế động phủ của..."` / `tán tu` / `Nhất Mạch` / `các ngươi` / VI item parens in EN, zero double-sky/summer-frost/double-participle/double-preposition/semicolon-fragment/dangling-punctuation bugs, max-1 location, non-weather opener ratio.
  - 2,500-event combinatorial stem entropy benchmark (`H_stem >= 0.87` VI, `>= 0.88` EN) and corpus recency memory anti-repetition.
  - 12-row multi-locale address register across VI, EN, and synthetic `zh_TW`; Vietnamese sentence-boundary accented capitalization; EN hostile zero orphan commas; all 36 interaction verbs in EN & VI produce zero leftover `{token}` placeholders with NFC determinism and zero RNG draws.
- **Bug-catching value**: 15 audit cycles in v1 were required to eradicate prose contradictions, bilingual leaks, and broken Vietnamese particles. v2 currently spot-checks only ~10 prose scenarios with zero corpus-wide entropy or leak lint.

### Crate `sim-combat` (2 proposed files, 11 v1 suites)

#### M08. `v2/crates/sim-combat/tests/v1_migrated_tribulation_lint_and_ascension.rs` (~640 LOC) — Heavenly Tribulation AC-TK-68..79 Data Lint, 4-Wave Lv110 Ascension, Carryover & Wave Endings
- **Target v2 crate & file**: `sim-combat` -> `v2/crates/sim-combat/tests/v1_migrated_tribulation_lint_and_ascension.rs` (estimated `640` LOC, strictly `<= 780`)
- **Source v1 test paths (9 files, 49 v1 tests / 1,711 v1 LOC)**:
  - `unit/tribulation/tribulation_lint_test.gd` (10T, 252L)
  - `unit/tribulation/tribulation_preflight_and_ascension_test.gd` (6T, 414L)
  - `unit/tribulation/tribulation_draw_test.gd` (6T, 154L)
  - `unit/tribulation/tribulation_carryover_test.gd` (4T, 94L)
  - `unit/tribulation/tribulation_endings_test.gd` (6T, 137L)
  - `unit/tribulation/tribulation_formulas_test.gd` (4T, 147L)
  - `unit/tribulation/tribulation_handoff_test.gd` (4T, 107L)
  - `unit/tribulation/tribulation_runner_test.gd` (4T, 150L)
  - `integration/tribulation/tribulation_combat_test.gd` (5T, 256L)
- **Exact invariants & assertions to migrate**:
  - Full AC-TK-68..79 data lint on shipped `tribulation_rules.json` + `tribulation_bosses.json` (6 Step-1 + 9 Step-2 + 8 Ascension bosses) plus negative boundary fixtures: multiplier `[1.0, 1.5]`, `bm_max <= 1.5`, ramp bounds, power band, kill time, soul share, arts count & escape art strictly forbidden, `equiv_realm` forbidden, positive weights, coverage & kind share, reward & tempered buff budget.
  - 4-wave Lv110 Ascension (`hoa_than_to_ascension`): `wave_slots` 1..4 deterministic slotted draw, `no_heal` preflight inspector flagging healer builds & clearing ward builds, omen checklist Dao Tam bands, sanctuary rest-pulse bonus, and live 4-wave deterministic combat.
  - Boss draw invariants: 1,000 seeds draw 3 distinct bosses (`AC-TK-13`), 10,000 seeds match weighted odds (`AC-TK-14..15`), 20 seasons >= 5 distinct lists (`AC-TK-16`), `setup_h` sensitivity/stability (`AC-TK-17/21`), outer RNG untouched (`AC-TK-19..20`).
  - Exact HP/Qi carryover log curve & curses cleared (`AC-TK-25..32`), all 6 wave ending rulings (`AC-TK-38..43`: double-KO clears with 1 HP, flight with boss alive fails vs boss 0 KO clears, draw with grave wound fails, fatigue mutual-down fails), real-combat wave-1 vitality floor vs wave-2+ carry, status/cooldown/once-trigger reset between waves (`AC-TK-33..37`), handoff `AC-TK-01..04`.
- **Bug-catching value**: Cross-probe confirmed ZERO v2 tests for AC-TK-68..79 boss/rule lint, 4-wave Ascension `wave_slots`, carryover formulas, or double-KO/flight/grave-wound wave endings — a single misconfigured boss escape art or ending branch breaks endgame progression.

#### M09. `v2/crates/sim-combat/tests/v1_migrated_compiler_and_telemetry_regressions.rs` (~520 LOC) — Combat Compiler Historical BUG-0008..0052 Traps, Telemetry Truth & Log-On/Off Bit-Identity
- **Target v2 crate & file**: `sim-combat` -> `v2/crates/sim-combat/tests/v1_migrated_compiler_and_telemetry_regressions.rs` (estimated `520` LOC, strictly `<= 780`)
- **Source v1 test paths (2 files, 44 v1 tests / 2,585 v1 LOC)**:
  - `unit/combat/fight_compiler_and_dao_regressions_test.gd` (26T, 1267L)
  - `unit/combat/fight_telemetry_and_flow_test.gd` (18T, 1318L)
- **Exact invariants & assertions to migrate**:
  - Log-enabled vs log-disabled fights produce byte-identical outcomes & RNG trajectories across real builds (replay determinism guarantee).
  - Historical compiler traps: `BUG-0008` `a_thin_stream_flows_far` cost reduction share, `BUG-0019` `prep_choices` array & `ky_go` clamp + easy trial cap, `BUG-0021` typical kit backfill preserving slotted talisman, `BUG-0022` `swap_variant` preserving Track C hooks, `BUG-0023` second tech ignored when main empty, `BUG-0035` `not_art_id`, `BUG-0037` `no_ward_reserved` & `ward_eff` floor, `BUG-0052` 1-layer cong_phap harmony.
  - Weapon element inheritance & bow physical matching, tag aliasing (`saber`/`sword`/`heavy`/`slow`), multi-beast diminishing power share, rolled vanilla pokes never wiping canon counters/patience, `cloud_in_the_pool` zero-C echo fallback, `add_a_voice` dual-bar soul threshold parity, self-debuff resist bypass, adapted copy -10% efficiency.
  - Second Heavens Rule asymmetric ordering, explicit user guard vs default AI guard, pay refusal reasons & rhythm threshold timestamp, `nguyen_to` excluded from zero-stat jewellery, `fire_undying_ember_lantern` reserve art grants, autopsy hit/evade/fatigue/dry-rhythm fields.
- **Bug-catching value**: Pins 25+ hard-won v1 compiler and telemetry edge cases that sit outside the 62 parity fixtures and catches silent log-on/log-off divergence.

### Crate `sim-world` (4 proposed files, 33 v1 suites)

#### M10. `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` (~620 LOC) — Provinces F1-F6, Mortal Population, Shocks/Blight/Walls, Site Growth, Seat Moves & Land Qi
- **Target v2 crate & file**: `sim-world` -> `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` (estimated `620` LOC, strictly `<= 780`)
- **Source v1 test paths (12 files, 80 v1 tests / 1,524 v1 LOC)**:
  - `unit/world/provinces_test.gd` (10T, 178L)
  - `unit/world/population_test.gd` (4T, 122L)
  - `unit/world/province_events_test.gd` (8T, 274L)
  - `unit/world/access_test.gd` (5T, 91L)
  - `unit/world/site_growth_test.gd` (3T, 84L)
  - `unit/world/seat_moves_test.gd` (11T, 149L)
  - `unit/world/sect_halls_test.gd` (7T, 133L)
  - `unit/world/works_uncapped_test.gd` (5T, 86L)
  - `unit/world/land_qi_test.gd` (7T, 91L)
  - `unit/world/map_production_test.gd` (9T, 135L)
  - `unit/world/map_works_test.gd` (7T, 121L)
  - `unit/world/map_change_test.gd` (4T, 60L)
- **Exact invariants & assertions to migrate**:
  - 705 province records, every place maps to a province, province production sums strictly to regional totals every season, wilderness provinces pass output by border share, F5 slot formula, F1 fixed goods, Rule 10 starting buildings.
  - Formula F3 yearly mortal population: fed/safe growth toward capacity, over-full decay & floor, simultaneous famine + war + beast-tide floor clamp and settlement workforce rescaling.
  - Province shocks & modifiers (F4): kind production multipliers, blight strikes & expires cleanly, warding walls soften raids, beast-tide ruins non-wall buildings while sparing walls and invalidating projection cache; deterministic seed+season.
  - Formula F6 access (`0.5` worked example, settlements >= `0.5`, road raises access), minor-site grade step-up preserving reserve fraction while old & stone sites never grow, seat moves (founder arrays, old seats -> sect halls, vassal seats), sect hall tallies at seat vs away & half-price ruin repair, uncapped Layer-2 works & surcharge above `free_level`.
  - Formula H/I/L resource production (mine 9,104 example, over-mining/recovery, blessed land non-dilution), Formula A/C land match (no ceiling, floor, road purity at unowned rate), Formula J/M abode works & residence rent & water refusal, cycled secret realms & permanent scars.
- **Bug-catching value**: Provinces, mortal population, shocks, site growth, and resource extraction drive the entire continent economy every season yet currently have ZERO dedicated formula unit tests in `sim-world`.

#### M11. `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` (~640 LOC) — Market 100k Anti-Arbitrage Property Test, Pavilion Vault/25% Cap, Stock Bans & Lost-Item Decay
- **Target v2 crate & file**: `sim-world` -> `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` (estimated `640` LOC, strictly `<= 780`)
- **Source v1 test paths (12 files, 87 v1 tests / 4,740 v1 LOC)**:
  - `unit/economy/market_tier1_pricing_and_guards_test.gd` (8T, 840L)
  - `unit/economy/market_pavilion_desk_test.gd` (3T, 695L)
  - `unit/economy/market_tier1_stock_test.gd` (4T, 790L)
  - `unit/economy/market_stock_test.gd` (5T, 100L)
  - `unit/economy/market_shop_test.gd` (8T, 138L)
  - `unit/economy/economy_rules_test.gd` (15T, 138L)
  - `unit/economy/trade_goods_test.gd` (6T, 81L)
  - `unit/economy/craft_economy_test.gd` (11T, 313L)
  - `unit/economy/economy_macro_and_auctions_test.gd` (13T, 690L)
  - `integration/economy/market_barter_and_appraisal_test.gd` (5T, 824L)
  - `unit/items/lost_decay_test.gd` (6T, 78L)
  - `unit/items/named_placement_test.gd` (3T, 53L)
- **Exact invariants & assertions to migrate**:
  - Randomized 10,000-100,000-case F1 + #30 haggle anti-arbitrage property test (`sell_price < buy_price` everywhere), raw `khoang` immunity, off-continent charm clamp, Phù Bảo 3-branch collector resale, embargo/cargo cap/forbidden manual guards.
  - Treasure Pavilion (*Vạn Bảo Lâu*): Turn-1 `pool_start_of_season` 25% cap & reset, forbidden manuals excluded, off-continent guard, showcase buy 50 keyed seeds, vault FIFO & 2-year expiry, village vs great-seat contrast.
  - Market stock bans: Luyện Khí market sells zero late-game pills, markets NEVER stock breakthrough main herbs (`AC-71`) or named items (`AC-ID-91`), Rule 18 shelf-protected par manuals, slippage & import tariffs.
  - Economy Formulas A-L2 worked examples, Trade Goods Formulas B-D composition/scarcity/specialty, Craft Economy zero-demand equilibrium drift (never P_max ceiling), adaptive workshop reweighting preventing herb starvation, chronic shortage streak + cooldown, feud spite-bid/jump-bid/proxy-max conservation, black-market shadow desk embargo bypass & scandal.
  - 2-stage barter appraisal funnel (5-band hierarchy, `max_uses` 0.79 cap, provenance caps), 30-year lost-item decay (named/bound/reserved/rare exempt), unique named item return after `unique_return_years`, and new-world 1-of-each unique placement (`AC-ID-90`).
- **Bug-catching value**: Cross-probe confirmed ZERO tests in v2 for randomized anti-arbitrage (`sell < buy`), haggle clamping, Pavilion vault 2-year expiry, or unique named-item return timers.

#### M12. `v2/crates/sim-world/tests/v1_migrated_sects_compact_and_inheritance.rs` (~600 LOC) — Compact Keeper Doctrine, Bankruptcy Step-Down, Admission, Inheritance Priority & Great Project Perks
- **Target v2 crate & file**: `sim-world` -> `v2/crates/sim-world/tests/v1_migrated_sects_compact_and_inheritance.rs` (estimated `600` LOC, strictly `<= 780`)
- **Source v1 test paths (8 files, 57 v1 tests / 3,388 v1 LOC)**:
  - `unit/sects/compact_keeper_and_bankruptcy_test.gd` (7T, 374L)
  - `unit/sects/sect_admission_test.gd` (5T, 242L)
  - `unit/sects/thien_xu_quang_am_admission_test.gd` (3T, 203L)
  - `unit/sects/sect_politics_rule28_pavilion_enforcement_test.gd` (8T, 826L)
  - `unit/world/inheritance_and_social_ripple_test.gd` (4T, 242L)
  - `unit/world/inheritance_test.gd` (8T, 117L)
  - `unit/world/world_sect_archetypes_and_social_rules_test.gd` (10T, 479L)
  - `unit/world/great_projects_perks_and_bounds_test.gd` (12T, 905L)
- **Exact invariants & assertions to migrate**:
  - `compact_keeper` doctrine caps expansion, blocks conquest, calms drift, conserves `compact_dues` under Formula H, and `compact_enforce` wars take zero land while imposing truce fines; collapsing bankruptcy steps down highest track even when upkeep paid; strained/collapsing sects cannot declare offensive wars.
  - Formula F20 variant/base/no-lean & convergence admission, Rule 20c exceptions, F21 1,000-season intake fill, Thiên Xu Tông `quang`/`am` accepted variants across all ranks, Enforcement Hall warning/expulsion/atonement, Rule 28 opt-in head succession & 3 strategic levers.
  - Inheritance priority chain: living `dao_lu` -> strongest living kin (including parent-child without tie record) -> disciple -> master -> sect_successor; hereditary clan kin weighting; clan attitude ripple to `dao_lu` spouse; unbound inherited & bound lost; celibate elder & sect-restricted celibacy rules.
  - Great Projects Formula F4 canonical scaling (neutral/damaged/unpaid/extreme bounds), all 10 wonder perks (`tu_linh_dai_tran`, `linh_mach_cu`, `linh_dien`, `thien_the`/`hai_de`, `thuong_hoi_quan` zero-arbitrage full grid, `dan_lo` telescoping parity, `tang_kinh_cac`, `tinh_that`), multi-project aggregation & F8 seat defense.
- **Bug-catching value**: `compact_keeper`, bankruptcy track step-down, clan attitude ripple, and 8 of the 10 Great Project perks currently have ZERO dedicated tests in `sim-world`.

#### M13. `v2/crates/sim-world/tests/v1_migrated_build_preflight_analyzer.rs` (~360 LOC) — BuildPreflightAnalyzer 9 Clock-Conflict Rules, Stance Cap & Compiler Parity
- **Target v2 crate & file**: `sim-world` -> `v2/crates/sim-world/tests/v1_migrated_build_preflight_analyzer.rs` (estimated `360` LOC, strictly `<= 780`)
- **Source v1 test paths (1 files, 5 v1 tests / 724 v1 LOC)**:
  - `unit/combat/build_preflight_analyzer_test.gd` (5T, 724L)
- **Exact invariants & assertions to migrate**:
  - Table-driven coverage of all 9 `_detect_clock_conflicts` rules in `sim-world::build_gen::preflight`.
  - `stance_cap` (>2 coexisting stances flagged) and scoped art speed modifying `eff_cd`.
  - Live character extraction across items, way arts, cluster masteries, and `StatSheet` with zero side effects.
  - Strict compiler parity for `art_tag_grant` before `only_tag`, `root_has`, `root_lacks`, and `adapted_copy`.
- **Bug-catching value**: `sim-world/src/build_gen/preflight.rs` (467 LOC) currently has only 2 tiny unit assertions in v2; migrating all 9 clock-conflict rules prevents false warnings or missed build bricks on the Character Sheet.

### Crate `sim-story` (4 proposed files, 32 v1 suites)

#### M14. `v2/crates/sim-story/tests/v1_migrated_event_graph_and_content_lint.rs` (~680 LOC) — Full Event/Story Graph Reachability, 50-Sect/69-Cast-Dao/93-Way-Trial Floors & Zero-Exploit Lint
- **Target v2 crate & file**: `sim-story` -> `v2/crates/sim-story/tests/v1_migrated_event_graph_and_content_lint.rs` (estimated `680` LOC, strictly `<= 780`)
- **Source v1 test paths (6 files, 52 v1 tests / 4,061 v1 LOC)**:
  - `unit/events/event_content_volume_and_validation_test.gd` (15T, 1616L)
  - `unit/events/event_data_conditions_test.gd` (11T, 444L)
  - `unit/events/cast_dao_awakening_stories_test.gd` (4T, 377L)
  - `unit/events/player_dao_world_content_test.gd` (6T, 555L)
  - `unit/narrative/narrative_chronicle_and_wiki_test.gd` (11T, 809L)
  - `unit/events/event_hooks_wiring_test.gd` (5T, 260L)
- **Exact invariants & assertions to migrate**:
  - Run `sim_story::events::validator::validate_library` + extended v1 `EventDataValidator` rules on the real shipped `assets/data/events_*.json` (342 stories, 1,112 story events, 915 hook templates, 224 pulse templates): 0 dangling `event_id`/`story_id`/`followup_id`, 0 cross-pool duplicate IDs, 0 unknown condition/effect/`place_kind`/`good_kind` verbs, 0 retired `dao_an` effects, 0 player-only effects on NPC templates (`AC-EV-33`), 0 missing secret-realm closing events (`AC-EV-45`).
  - Anti-exploit & coverage floors: 0 repeatable `tree_point` grants, all 50/50 active sects explicitly represented in `events_stories`, all 54 trait hooks & 5 hidden chronicles present (`AC-EV-41`), all 7 formerly starved hooks populated, all 69 playable cast Đạo scripted awakening stories match spec & budgets, authored pulse + 10 lineage stories + 20 events + 93 way trials exist & validate cleanly.
  - Narrative bilingual & lock-hint hygiene (`MP-35a`): 0 missing `visible_when_locked` bilingual lock hints (<= 120 chars), 0 non-address `{token}` mismatches between VI & EN overlays across every story & hook template, `events_templates` legacy-to-Act7 ratio guardrails.
  - Event conditions AST & hook wiring: compound `and`/`or`/`not_has_flag`, `player_has_way`/`player_can_glimpse_way` (player & NPC modes), Formula B effective weights, budget ceilings & realm carryover, `on_talk` starts cast stories respecting season guard, `on_season_start` skips closed-door, `on_known_death` binds deceased name.
- **Bug-catching value**: HIGHEST-VALUE SINGLE GAP IN V2: `sim_story::events::validator::validate_library` has ZERO test callers today! Without this gate, broken stage transitions, dead-end follow-ups, repeatable tree-point exploits, and VI/EN `{token}` mismatches slip directly into shipped narrative data.

#### M15. `v2/crates/sim-story/tests/v1_migrated_special_branch_and_story_stages.rs` (~660 LOC) — Visible-When-Locked Contract, Event Runtime Priority/Cooldowns, Stage Binding & Cast Scripted Dao
- **Target v2 crate & file**: `sim-story` -> `v2/crates/sim-story/tests/v1_migrated_special_branch_and_story_stages.rs` (estimated `660` LOC, strictly `<= 780`)
- **Source v1 test paths (7 files, 96 v1 tests / 6,210 v1 LOC)**:
  - `unit/events/special_branch_choices_test.gd` (36T, 1663L)
  - `unit/events/event_story_stages_and_capstones_test.gd` (21T, 1881L)
  - `unit/events/event_engine_runtime_test.gd` (13T, 693L)
  - `unit/events/event_card_ui_and_l10n_test.gd` (4T, 449L)
  - `unit/dao/cast_scripted_dao_test.gd` (10T, 590L)
  - `integration/dao/dao_world_trials_and_slips_test.gd` (4T, 621L)
  - `integration/events/event_chains_npc_chronicle_test.gd` (8T, 313L)
- **Exact invariants & assertions to migrate**:
  - Full `visible_when_locked: true` contract (implemented in 5 v2 source files, currently 0 tests!): default `show_conditions` hides unmet choice, `visible_when_locked` retains choice with localized reasons + anti-softlock free-exit guarantee (also absorbing `narrator_test.gd` free-exit guard), locked choice resolve refusal then unlock succeeds, NPC mode filters & `resolve_npc` skips locked, pending special branch survives save/load still locked, `exclude_cast_keys` skips named speakers & shipped dialogue passes type validation.
  - EventEngine runtime invariants: `followup_only` never fires from 1,000 pulses (`AC-EV-03`), pulse chance Formula A & closed-door skip, hook chance 1.0 fires exactly once, priority queue `followup > hook > pulse`, cooldown / `once_per_life` / `once_per_world`, story stage heartbeat/cap/priority displacement, NPC volume Formula D cap 40, NPC traits F2 choice share over 1,000 keyed trials, Formula K commons pool conservation.
  - Stage binding & capstones: stage-local `new_npc` separates combat target from `other` anchor, `origin` predicate all 3 origins, `sect_attitude` resolves `other_sect_key`, `beast_egg` clamped to realm budget, `on_arrive` priority beats non-priority + anti-starvation, `on_leave_sect` asymmetric gating, `market_shock` domain validation, hidden chronicles uncover cast secrets (`AC-WG-56`).
  - Cast scripted Dao & world trials: `npc_has_scripted_dao` & `npc_dao_awaken` condition/effect/validator, `elements_any`/`elements_at_least`/variant requirements, KD-late & NA scripted awakening without random roll, organic `ev_dao_glimpse_natural_pulse` -> `pending_way_glimpse`, way trials & `dao_slip` appraisal roundtrip.
- **Bug-catching value**: Closes the 0-test `visible_when_locked` P0 soft-lock risk and locks down stage-local NPC binding, priority queuing, and cast Dao awakening end-to-end.

#### M16. `v2/crates/sim-story/tests/v1_migrated_cast_life_and_scripted_geopolitics.rs` (~660 LOC) — CastLife Courtship (`court_03`), Scripted Geopolitics (`border_clash`/`trade_partnership`), Di Nguyện Fallbacks & Evergreen
- **Target v2 crate & file**: `sim-story` -> `v2/crates/sim-story/tests/v1_migrated_cast_life_and_scripted_geopolitics.rs` (estimated `660` LOC, strictly `<= 780`)
- **Source v1 test paths (6 files, 59 v1 tests / 5,915 v1 LOC)**:
  - `unit/world/cast_life_engine_test.gd` (17T, 1732L)
  - `unit/world/scripted_geopolitics_test.gd` (9T, 728L)
  - `unit/world/scripted_world_eras_test.gd` (7T, 789L)
  - `unit/world/scripted_world_events_fallback_test.gd` (5T, 486L)
  - `unit/world/world_connectedness_and_ripples_test.gd` (8T, 778L)
  - `unit/world/evergreen_cycles_and_emergent_sects_test.gd` (13T, 1402L)
- **Exact invariants & assertions to migrate**:
  - CastLifeEngine: expedition cooldowns/max_fires/zero_rng, sect war deployment respects peace/war/sides, 3-stage courtship spark->trial->vow->`dao_lu`, hard player agency guardrail blocks all stages, `court_03` stage2 all 3 branches `leave_sect` + `clear_vow`, interrupted reload preserves `origin_sects`, stage3 detects origin-sect war post-departure, `swe_cr_1345_golden_tide` never promotes departed Vân Thanh Lê, `can_pair_marry` every veto & `allow_vow_break`, timed/pool arrivals Formula H.
  - Scripted Geopolitics & Eras: `sect_diplomacy`, `sect_war_start`/`end`, `border_clash` indemnity + Formula H (0 tests in v2!), `trade_partnership` dual markets + zero money gap (0 tests in v2!), `royal_marriage` player-courting guardrail still resolves treaty, `vassal_loyalty` clamps, `region_qi_shift` positive/negative clamps, `great_project_start` Formula H, `technique_dissemination` sorting, zero session RNG.
  - ScriptedWorldEvents `fallback_actor` (Di Nguyện): primary alive normal branch, primary dead cascade (disciple -> widow -> sect_successor -> elder), all 10 lifespan-broken Y1300-1343 events wired with overlays & live legacy firing.
  - Connected Web ripples & Evergreen Cycles: SWE `sect_relations`/`market_shock`/`reveal_places`/`place_scar`, `pick_world_reaction`/`pick_bond_reaction` self-gossip guard, `news` verb propagates continental SWE within 8 seasons, 4 evergreen cycles past Y1350 save/load idempotency, emergent minor-sect collapse/splinter protects great sects & quests, 24 courtship actors protected & same-surname marriage guard, false-rumour auto-debunk & corroborate/discard.
- **Bug-catching value**: Tests the exact geopolitical mutations (`border_clash`, `trade_partnership`), `court_03` multi-stage departure branches, and 10 lifespan-broken Y1300-1343 Di Nguyện events that currently have ZERO coverage in v2.

#### M17. `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` (~680 LOC) — Shipped Quest Template Lint, Romance Eligibility, Dialogue Registers & Cycles 4-12 Sim Coherence Gates
- **Target v2 crate & file**: `sim-story` -> `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` (estimated `680` LOC, strictly `<= 780`)
- **Source v1 test paths (13 files, 133 v1 tests / 10,274 v1 LOC)**:
  - `unit/quests/quest_rules_validator_test.gd` (10T, 1170L)
  - `unit/quests/quest_lifecycle_endings_test.gd` (10T, 1151L)
  - `unit/quests/quest_reactions_outcomes_test.gd` (3T, 405L)
  - `integration/quests/quest_balance_probe_test.gd` (2T, 246L)
  - `unit/interaction/interaction_data_voice_test.gd` (8T, 329L)
  - `unit/interaction/interaction_rules_test.gd` (11T, 225L)
  - `unit/interaction/dialogue_voice_registers_and_spouses_test.gd` (12T, 960L)
  - `unit/interaction/romance_eligibility_and_social_status_test.gd` (7T, 421L)
  - `unit/world/test_cycle4_cast_and_sim.gd` (27T, 2086L)
  - `unit/world/test_cycle8_helium_gates.gd` (6T, 591L)
  - `unit/world/test_cycle9_hundred_pct_gates.gd` (11T, 755L)
  - `unit/world/npc_memories_milestones_lineages_test.gd` (20T, 1508L)
  - `unit/grand_sim/test_cycle12_92_certification_gates.gd` (6T, 427L)
- **Exact invariants & assertions to migrate**:
  - QuestValidator load-time lint over ALL shipped `quest_templates.json` (`AC-QS-76/118/133/134/142/143/149`), golden table & config bounds (`AC-QS-77/78/138`), Formulas A-C budgets/ratios/deadlines, war-quest warscore shift on `w_wars`, travel-aware remaining seasons & inaccessible distinction, Formula E hostility & knockout/player-death outcomes, lifetime lasting-gain cap `AC-QS-139`.
  - Interaction & DialogueVoice data lint: 17 base verbs + 19 `traits.json` `verb_hooks` 100% synced, generic fallback line for every verb & result (`AC-NI-26`), Formula A acceptance & trait bounds `[-33, +23]`, honest NPC refuses deceitful verb, authentic xianxia `dao_lu` vocatives (no literal `"đạo lữ"`), 18 Ghost Clan kinsmen + 50 world flags + 16 story heroines custom lines VI/EN, married/widowed elder spouse greetings (hostile/single excluded).
  - Romance structural gates: `elderly_visage`, underage, kin, `su_do`, strict celibacy permanently blocked; youthful elder attainable via realm parity; `propose_dual_cultivation` Path A spouse/sect mutual & `chinh` scandal.
  - Cycles 4-12 emergent-sim coherence gates: 10k-life marriage/remarriage integrity (`C9-Gate-1`), strict 3-way tie exclusion (`su_do`/`ket_nghia`/`dao_lu`), single elder seat claim per sect, 24 compound surnames & distinct `su_mon`/`clan` suffixes, mentor betrayal disciple=actor/master=target, vowed widow blocked from `seek_dao_bond`, 128-lineage cap evicting extinct (`C12-A`), per-opponent memory cap & 60-season trait evolution cooldown, shattered sect never emits top-6 exit (`C12-C`), sworn sibling lethal duel blocked without fallout (`C12-D`), already-ruined place deepening wording (`C12-E`).
- **Bug-catching value**: Locks down shipped quest template validity, interaction fallback completeness, social/romance ethical & structural gates, and the exact multi-cycle emergent-sim invariants that prevented bigamy/incest/ghost-leader regressions in v1.

### Crate `sim-session` (3 proposed files, 36 v1 suites)

#### M18. `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` (~660 LOC) — Achievements 13 Evaluators, One-Life `death_reloaded`, Codex 10 Books, Karma Formulas A-C & Rebirth 64-Season Tick
- **Target v2 crate & file**: `sim-session` -> `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` (estimated `660` LOC, strictly `<= 780`)
- **Source v1 test paths (13 files, 65 v1 tests / 3,785 v1 LOC)**:
  - `unit/meta/achievements_rules_test.gd` (5T, 614L)
  - `unit/meta/achievements_test.gd` (7T, 317L)
  - `unit/meta/achievements_query_test.gd` (4T, 410L)
  - `unit/codex/one_life_achievements_test.gd` (6T, 127L)
  - `integration/codex/one_life_reload_integration_test.gd` (1T, 82L)
  - `unit/codex/codex_knowledge_test.gd` (6T, 181L)
  - `unit/codex/karmic_rules_test.gd` (8T, 168L)
  - `integration/codex/playthrough_modes_test.gd` (3T, 105L)
  - `integration/codex/succession_flow_test.gd` (4T, 200L)
  - `integration/codex/rebirth_recognition_test.gd` (3T, 174L)
  - `integration/meta/achievements_milestones_integration_test.gd` (8T, 659L)
  - `integration/meta/achievements_session_integration_test.gd` (6T, 463L)
  - `unit/world/world_chronicle_and_ascension_checks_test.gd` (4T, 285L)
- **Exact invariants & assertions to migrate**:
  - Achievement eligibility Formula F1 (empty `playthrough_id`, `tribulation_enabled`, `cheated`, `tu_dinh`), Formula F2 breakthrough ages, Continue-heir turn-0 anti-exploit, all 13 evaluators & cross-life `ngu_can_hoa_than` persistence, Formula F5 orphan ID clamping & 11th synthetic Codex book, live cross-system milestone hooks & negative controls (full set vs 2-piece, cross-realm win vs spar, NPC isolation), `cheated` persists across `succeed_heir` & `succeed_rebirth`.
  - One Life prestige integrity (`AC-CK-21`): unbroken One Life earns prestige badges; reloading pre-death save latches `death_reloaded` and permanently blocks One Life prestige badges while keeping normal badges; Continue mode never earns One Life badges; `tribulation_off` blocks only `hoa_than`/`do_kiep`.
  - Codex & Karmic Carryover (`AC-CK-01..14, 17, 20, 22`): 10 books metadata, Fated vs Self-made/cheated writing gate, remembered recipes, hidden-place candidate masking never exposes rolled site, Formulas A-C karma earning / overspend refusal / heir costs / rebirth gap, Continue death settles world BEFORE offering heirs & excludes killer, rebirth ticks 64 seasons & spawns age 16, destroyed lineage during 64 ticks refunds karma & falls back, rebirth recognition capped at 2 with zero automatic ties.
  - Post-1349 living-era chronicle determinism & zero-RNG perturbation (`FP-73a`) and Lv110 ascension karma/achievement resolution (`FP-73b`/`FP-74`).
- **Bug-catching value**: Meta-progression (Achievements, One Life `death_reloaded`, Codex masking, Karma & Rebirth 64-season tick) currently has ZERO dedicated behavioral tests in v2 (`death_reloaded=0`, `rebirth_recognition=0`).

#### M19. `v2/crates/sim-session/tests/v1_migrated_observer_invariance_and_succession.rs` (~660 LOC) — Observer Twin-World `sim_projection_hash` Invariance, Sandbox Isolation, Save Hardening & Succession Escrow
- **Target v2 crate & file**: `sim-session` -> `v2/crates/sim-session/tests/v1_migrated_observer_invariance_and_succession.rs` (estimated `660` LOC, strictly `<= 780`)
- **Source v1 test paths (9 files, 61 v1 tests / 6,669 v1 LOC)**:
  - `unit/meta/observer_readonly_isolation_test.gd` (7T, 982L)
  - `unit/meta/sandbox_isolation_test.gd` (4T, 469L)
  - `integration/session/observer_speed_invariance_test.gd` (3T, 643L)
  - `integration/session/observer_lifecycle_test.gd` (4T, 563L)
  - `integration/session/possess_detach_roundtrip_test.gd` (9T, 773L)
  - `unit/session/possess_validation_test.gd` (3T, 313L)
  - `unit/session/succession_escrow_and_legacy_test.gd` (12T, 1088L)
  - `integration/beasts/succession_and_save_roundtrip_test.gd` (6T, 850L)
  - `integration/session/save_load_hardening_test.gd` (13T, 988L)
- **Exact invariants & assertions to migrate**:
  - Twin-world Observer non-perturbation (`ADR-0002`/`ADR-0017`): identical-seed Observer worlds with DIFFERENT watchlists, memorials, and pinned replays produce bit-identical `sim_projection_hash` past Y1215, plus negative control proving an unwatched mutation DOES change the hash; speed/pause/autosave/reload bit-identical across 40 seasons.
  - Sandbox isolation (`AC-OG-05`): zero Codex/Achievement writes in Observer & Sandbox, `sandbox_latched` & `cheated` irreversible across TTD2 save/load, consent gate rejects unlatched ops with zero taint, dead/beast/compacted/archived possess rejected with zero taint, direct host-to-host possession refused.
  - Continue-mode Succession Escrow: death escrows Cave Abode & herb plots (vs One-Life/Reborn/heirless ruining it), heir reclaims escrowed abode (-1 vs reattune fee), biological & adopted child registration, priority heirloom picker blocks bound items, companion succession holding & Cap #17 combined roster guard, failed Continue tribulation runs F6 loss before holding, partial lineage map knowledge & ties transfer, Gen-2 baseline & Dao Stele boon.
  - Save/load session hardening: pre-mutation envelope/version failure leaves live session untouched, Rule 8 prune removed Đạo Đồ tree nodes & re-anchor start, 64-bit seed & negative `int64` RNG state roundtrip, `MapKnowledge` base64/bounds, malformed legacy natal/talisman sanitization, mid-run detach sealing/auction/claim-box cleanup.
- **Bug-catching value**: Observer watchlist invariance currently has ZERO tests in v2 (`twin_world=0`, `sim_projection_hash=0`); if watching an NPC ever touches session RNG or alters S11 retention in sim-visible state, determinism silently breaks.

#### M20. `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` (~680 LOC) — Time/Turn Hardening (AC-TT-21..32), Plant-Plan/Retreat, WorldGen History/Cast/Fates, Travel & BUG-0004..0051
- **Target v2 crate & file**: `sim-session` -> `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` (estimated `680` LOC, strictly `<= 780`)
- **Source v1 test paths (14 files, 139 v1 tests / 6,628 v1 LOC)**:
  - `unit/session/time_and_turn_hardening_test.gd` (11T, 874L)
  - `integration/session/plant_plan_and_retreat_until_ripe_test.gd` (8T, 923L)
  - `unit/world/world_builder_test.gd` (17T, 487L)
  - `unit/world/world_generator_history_test.gd` (4T, 59L)
  - `unit/world/cast_builds_test.gd` (6T, 248L)
  - `unit/world/world_gen_admission_test.gd` (10T, 587L)
  - `integration/world/progression_edges_npc_fate_test.gd` (6T, 570L)
  - `unit/session/session_and_world_regressions_test.gd` (24T, 1212L)
  - `unit/cultivation/progression_edges_co_duyen_test.gd` (13T, 545L)
  - `unit/world/discovery_test.gd` (12T, 156L)
  - `unit/world/travel_grid_test.gd` (7T, 114L)
  - `unit/world/travel_test.gd` (9T, 193L)
  - `unit/beasts/beast_power_mult_by_realm_test.gd` (4T, 163L)
  - `integration/tribulation/tribulation_run_test.gd` (8T, 497L)
- **Exact invariants & assertions to migrate**:
  - Time & Turn hardening (`AC-TT-21..32`): Step 17 fresh `StatSheet` before old-age death, `Cap #8` interval-overlap proration closing double-cultivation exploit, residence upfront rent double-bill skip & pre-cultivation downgrade, `Cap #10` atomic craft, teleport focus-tax split non-negative remainder & beast relocation, 4 unguarded actions & mercy blocks interactions.
  - Staggered `plant_plan` (Formula F2, `Used(k)` isolation, pure peek + atomic apply) & `retreat_until_ripe` (6 zero-season preflight refusals, Cap12/Cap7 warmup, zero auto-harvest, batch ripe, `k=240` chunking without warmup retrigger, opt-in wake stops).
  - WorldGen structural & history invariants: 50 sects + leaders, fixed cast invariant across seeds, Formula A realm headcounts, master ties import without stomping, canonical held/lost legendary items, breakthrough legends ordered & never exceeding present realm, every event ref exists, all 1,748 living cast `thien_phu`/traits/rich_family, birthplace set before root & admission (`AC-WG-42..48`), authored `p.fates` zero RNG draws & old-age claims.
  - Session regressions & edge rules: `BUG-0004` province `proj_sig` post-load parity, `BUG-0014` heir conservation, `BUG-0015` pawn vault return, `BUG-0016` Continue non-unique named heirloom, `BUG-0017` quest knockout/entity_killed cleanup, `BUG-0018` sect war full death cleanup, `BUG-0034` material spendability, `BUG-0039` multi-artifact barter, `BUG-0051` transient `natal_attuned_this_season`; offline `co_duyen` grant-time tracking & 3-channel `co_duyen_pct`; Discovery Formula F & false clues; Travel Formula D/E/K & mixed-tile hazard; `beast.power_mult_by_realm` lookup/clamp/fallback; session Tribulation run (`AC-TK-05` fated NPCs exempt, abort-reload determinism, wave-2 failure without cap9/mercy, `tribulation_enabled` persistence).
- **Bug-catching value**: Closes major gameplay exploit surfaces (`Cap #8` double-cultivation, upfront rent double-bill, `co_duyen` double-grant), verifies WorldGen history/cast integrity across all 1,748 living cast records, and pins historical BUG-0004..0051 traps.

### Crate `sim-state` (1 proposed files, 4 v1 suites)

#### M21. `v2/crates/sim-state/tests/v1_migrated_world_db_property_and_compaction.rs` (~480 LOC) — WorldDB Secondary-Index Property Test, Cyclic Containment & Lossless Dead-Stub Compaction
- **Target v2 crate & file**: `sim-state` -> `v2/crates/sim-state/tests/v1_migrated_world_db_property_and_compaction.rs` (estimated `480` LOC, strictly `<= 780`)
- **Source v1 test paths (4 files, 26 v1 tests / 1,611 v1 LOC)**:
  - `unit/world/world_db_index_test.gd` (3T, 84L)
  - `unit/world/world_db_hardening_test.gd` (11T, 366L)
  - `unit/world/y1400_compaction_and_v3_test.gd` (8T, 820L)
  - `unit/world/test_cycle15_perf_lvr_mdk.gd` (4T, 341L)
- **Exact invariants & assertions to migrate**:
  - Randomized `proptest` verifying `WorldDb` secondary indices (`living`, `by_owner`, `by_place`, `by_sect`, `by_clan`, `children_of`) match brute-force linear table scans across 1,000+ random adds, upserts, moves, deaths, removes, and compactions.
  - Cyclic item containment (`items_of` graph cycle) terminates cleanly without infinite recursion or stack overflow; mismatched key rejection; preassigned numeric ID advances `next_id` monotonically; `log_event` deep-copy & event-index deduplication; `prune_events` preserves tie references.
  - Lossless dead-stranger stub hydration & roundtrip (`y1400` cast slimming allowlist fields preserved on dead stubs, `tref` exact field guard never synthesizes missing fields, continuous vs reload determinism past 30y, `copy_tables=false` non-mutation).
- **Bug-catching value**: Catches silent `WorldDb` secondary-index drift under arbitrary mutation sequences, prevents stack-overflow DoS on cyclic container saves, and guarantees lossless dead-stub compaction across `hydrate_godot`.

## 3. Complete File-by-File Classification Inventory (All 482 v1 GdUnit4 Test Files)

### 3.1 `MIGRATE_HIGH_VALUE` (172 files)

| # | v1 Oracle Test File | Tests | LOC | Target Crate | Proposed v2 Test File |
|---:|---|---:|---:|---|---|
| 1 | `integration/beasts/succession_and_save_roundtrip_test.gd` | 6 | 850 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_observer_invariance_and_succession.rs` |
| 2 | `integration/codex/one_life_reload_integration_test.gd` | 1 | 82 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` |
| 3 | `integration/codex/playthrough_modes_test.gd` | 3 | 105 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` |
| 4 | `integration/codex/rebirth_recognition_test.gd` | 3 | 174 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` |
| 5 | `integration/codex/succession_flow_test.gd` | 4 | 200 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` |
| 6 | `integration/dao/dao_world_trials_and_slips_test.gd` | 4 | 621 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_special_branch_and_story_stages.rs` |
| 7 | `integration/economy/market_barter_and_appraisal_test.gd` | 5 | 824 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` |
| 8 | `integration/events/event_chains_npc_chronicle_test.gd` | 8 | 313 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_special_branch_and_story_stages.rs` |
| 9 | `integration/meta/achievements_milestones_integration_test.gd` | 8 | 659 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` |
| 10 | `integration/meta/achievements_session_integration_test.gd` | 6 | 463 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` |
| 11 | `integration/quests/quest_balance_probe_test.gd` | 2 | 246 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` |
| 12 | `integration/session/observer_lifecycle_test.gd` | 4 | 563 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_observer_invariance_and_succession.rs` |
| 13 | `integration/session/observer_speed_invariance_test.gd` | 3 | 643 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_observer_invariance_and_succession.rs` |
| 14 | `integration/session/plant_plan_and_retreat_until_ripe_test.gd` | 8 | 923 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` |
| 15 | `integration/session/possess_detach_roundtrip_test.gd` | 9 | 773 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_observer_invariance_and_succession.rs` |
| 16 | `integration/session/save_load_hardening_test.gd` | 13 | 988 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_observer_invariance_and_succession.rs` |
| 17 | `integration/tribulation/tribulation_combat_test.gd` | 5 | 256 | `sim-combat` | `v2/crates/sim-combat/tests/v1_migrated_tribulation_lint_and_ascension.rs` |
| 18 | `integration/tribulation/tribulation_run_test.gd` | 8 | 497 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` |
| 19 | `integration/world/progression_edges_npc_fate_test.gd` | 6 | 570 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` |
| 20 | `unit/beasts/beast_power_mult_by_realm_test.gd` | 4 | 163 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` |
| 21 | `unit/beasts/companion_data_lint_test.gd` | 4 | 758 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_items_and_crafting_lint.rs` |
| 22 | `unit/character/character_stats_test.gd` | 24 | 326 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_linh_can_and_cultivation_rules.rs` |
| 23 | `unit/character/linh_can_change_test.gd` | 13 | 189 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_linh_can_and_cultivation_rules.rs` |
| 24 | `unit/character/linh_can_land_test.gd` | 9 | 406 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_linh_can_and_cultivation_rules.rs` |
| 25 | `unit/character/linh_can_purity_test.gd` | 10 | 110 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_linh_can_and_cultivation_rules.rs` |
| 26 | `unit/character/linh_can_rules_test.gd` | 32 | 429 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_linh_can_and_cultivation_rules.rs` |
| 27 | `unit/character/npc_traits_v2_test.gd` | 15 | 619 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_linh_can_and_cultivation_rules.rs` |
| 28 | `unit/character/stat_keys_test.gd` | 5 | 68 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_items_and_crafting_lint.rs` |
| 29 | `unit/codex/codex_knowledge_test.gd` | 6 | 181 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` |
| 30 | `unit/codex/karmic_rules_test.gd` | 8 | 168 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` |
| 31 | `unit/codex/one_life_achievements_test.gd` | 6 | 127 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` |
| 32 | `unit/combat/build_preflight_analyzer_test.gd` | 5 | 724 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_build_preflight_analyzer.rs` |
| 33 | `unit/combat/buildcraft_masterworks_and_capstones_test.gd` | 7 | 629 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_items_and_crafting_lint.rs` |
| 34 | `unit/combat/fight_compiler_and_dao_regressions_test.gd` | 26 | 1267 | `sim-combat` | `v2/crates/sim-combat/tests/v1_migrated_compiler_and_telemetry_regressions.rs` |
| 35 | `unit/combat/fight_telemetry_and_flow_test.gd` | 18 | 1318 | `sim-combat` | `v2/crates/sim-combat/tests/v1_migrated_compiler_and_telemetry_regressions.rs` |
| 36 | `unit/crafting/diagram_catalogue_test.gd` | 5 | 105 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_items_and_crafting_lint.rs` |
| 37 | `unit/crafting/diagrams_test.gd` | 18 | 290 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_crafting_and_formula_j.rs` |
| 38 | `unit/crafting/herb_rework_test.gd` | 18 | 210 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_crafting_and_formula_j.rs` |
| 39 | `unit/crafting/refining_data_lint_test.gd` | 6 | 548 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_items_and_crafting_lint.rs` |
| 40 | `unit/crafting/refining_economy_invariants_test.gd` | 4 | 615 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_crafting_and_formula_j.rs` |
| 41 | `unit/crafting/refining_grade_affix_blueprints_test.gd` | 4 | 638 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_crafting_and_formula_j.rs` |
| 42 | `unit/crafting/refining_success_fuel_knapsack_test.gd` | 5 | 568 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_crafting_and_formula_j.rs` |
| 43 | `unit/crafting/talisman_crafting_engine_test.gd` | 8 | 716 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_crafting_and_formula_j.rs` |
| 44 | `unit/crafting/talisman_data_catalogue_test.gd` | 5 | 641 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_items_and_crafting_lint.rs` |
| 45 | `unit/cultivation/cong_phap_test.gd` | 27 | 394 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_linh_can_and_cultivation_rules.rs` |
| 46 | `unit/cultivation/cultivation_overflow_mitigation_test.gd` | 4 | 171 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_linh_can_and_cultivation_rules.rs` |
| 47 | `unit/cultivation/cultivation_rules_test.gd` | 35 | 447 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_linh_can_and_cultivation_rules.rs` |
| 48 | `unit/cultivation/progression_edges_co_duyen_test.gd` | 13 | 545 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` |
| 49 | `unit/cultivation/progression_edges_config_test.gd` | 3 | 333 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_world_and_geo_lint.rs` |
| 50 | `unit/cultivation/progression_edges_stat_sheet_test.gd` | 11 | 516 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_linh_can_and_cultivation_rules.rs` |
| 51 | `unit/cultivation/progression_edges_test.gd` | 10 | 173 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_linh_can_and_cultivation_rules.rs` |
| 52 | `unit/dao/cast_scripted_dao_test.gd` | 10 | 590 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_special_branch_and_story_stages.rs` |
| 53 | `unit/dao/dao_avatar_and_prep_choices_test.gd` | 5 | 494 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_dao_graph_and_effects_lint.rs` |
| 54 | `unit/dao/dao_way_loader_test.gd` | 4 | 805 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_dao_graph_and_effects_lint.rs` |
| 55 | `unit/dao/dao_way_respec_and_glimpse_test.gd` | 8 | 369 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_dao_graph_and_effects_lint.rs` |
| 56 | `unit/dao_do/dao_do_effects_test.gd` | 9 | 139 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_dao_graph_and_effects_lint.rs` |
| 57 | `unit/dao_do/dao_do_mastery_test.gd` | 7 | 892 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_dao_graph_and_effects_lint.rs` |
| 58 | `unit/dao_do/dao_do_out_of_fight_effects_test.gd` | 8 | 568 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_dao_graph_and_effects_lint.rs` |
| 59 | `unit/dao_do/dao_do_side_tree_and_respec_test.gd` | 12 | 810 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_dao_graph_and_effects_lint.rs` |
| 60 | `unit/dao_do/dao_do_tree_test.gd` | 28 | 535 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_dao_graph_and_effects_lint.rs` |
| 61 | `unit/economy/craft_economy_test.gd` | 11 | 313 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` |
| 62 | `unit/economy/economy_macro_and_auctions_test.gd` | 13 | 690 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` |
| 63 | `unit/economy/economy_rules_test.gd` | 15 | 138 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` |
| 64 | `unit/economy/market_pavilion_desk_test.gd` | 3 | 695 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` |
| 65 | `unit/economy/market_shop_test.gd` | 8 | 138 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` |
| 66 | `unit/economy/market_stock_test.gd` | 5 | 100 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` |
| 67 | `unit/economy/market_tier1_pricing_and_guards_test.gd` | 8 | 840 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` |
| 68 | `unit/economy/market_tier1_stock_test.gd` | 4 | 790 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` |
| 69 | `unit/economy/trade_goods_test.gd` | 6 | 81 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` |
| 70 | `unit/events/cast_dao_awakening_stories_test.gd` | 4 | 377 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_event_graph_and_content_lint.rs` |
| 71 | `unit/events/event_card_ui_and_l10n_test.gd` | 4 | 449 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_special_branch_and_story_stages.rs` |
| 72 | `unit/events/event_content_volume_and_validation_test.gd` | 15 | 1616 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_event_graph_and_content_lint.rs` |
| 73 | `unit/events/event_data_conditions_test.gd` | 11 | 444 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_event_graph_and_content_lint.rs` |
| 74 | `unit/events/event_engine_runtime_test.gd` | 13 | 693 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_special_branch_and_story_stages.rs` |
| 75 | `unit/events/event_hooks_wiring_test.gd` | 5 | 260 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_event_graph_and_content_lint.rs` |
| 76 | `unit/events/event_story_stages_and_capstones_test.gd` | 21 | 1881 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_special_branch_and_story_stages.rs` |
| 77 | `unit/events/player_dao_world_content_test.gd` | 6 | 555 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_event_graph_and_content_lint.rs` |
| 78 | `unit/events/special_branch_choices_test.gd` | 36 | 1663 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_special_branch_and_story_stages.rs` |
| 79 | `unit/grand_sim/test_cycle11_opus_92_gates.gd` | 6 | 338 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_prose_and_dialogue_lint.rs` |
| 80 | `unit/grand_sim/test_cycle12_92_certification_gates.gd` | 6 | 427 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` |
| 81 | `unit/interaction/dialogue_voice_registers_and_spouses_test.gd` | 12 | 960 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` |
| 82 | `unit/interaction/interaction_data_voice_test.gd` | 8 | 329 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` |
| 83 | `unit/interaction/interaction_rules_test.gd` | 11 | 225 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` |
| 84 | `unit/interaction/romance_eligibility_and_social_status_test.gd` | 7 | 421 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` |
| 85 | `unit/items/consumable_effects_test.gd` | 5 | 240 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_crafting_and_formula_j.rs` |
| 86 | `unit/items/craft_treasures_and_pills_test.gd` | 5 | 552 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_items_and_crafting_lint.rs` |
| 87 | `unit/items/equip_slots_test.gd` | 13 | 174 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_crafting_and_formula_j.rs` |
| 88 | `unit/items/herb_equivalent_test.gd` | 3 | 54 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_crafting_and_formula_j.rs` |
| 89 | `unit/items/item_card_test.gd` | 11 | 553 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_crafting_and_formula_j.rs` |
| 90 | `unit/items/item_provenance_and_diagrams_test.gd` | 3 | 199 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_l10n_and_provenance_lint.rs` |
| 91 | `unit/items/lost_decay_test.gd` | 6 | 78 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` |
| 92 | `unit/items/named_items_test.gd` | 13 | 214 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_items_and_crafting_lint.rs` |
| 93 | `unit/items/named_placement_test.gd` | 3 | 53 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` |
| 94 | `unit/l10n/dialogue_voice_multi_locale_test.gd` | 4 | 319 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_prose_and_dialogue_lint.rs` |
| 95 | `unit/l10n/glossary_lint_test.gd` | 4 | 181 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_l10n_and_provenance_lint.rs` |
| 96 | `unit/l10n/provenance_lore_l10n_test.gd` | 2 | 119 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_l10n_and_provenance_lint.rs` |
| 97 | `unit/l10n/runtime_overlay_and_chrome_l10n_test.gd` | 10 | 685 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_l10n_and_provenance_lint.rs` |
| 98 | `unit/l10n/tier2_overlays_and_data_bin_test.gd` | 3 | 170 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_l10n_and_provenance_lint.rs` |
| 99 | `unit/meta/achievements_catalogue_and_store_test.gd` | 4 | 556 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_l10n_and_provenance_lint.rs` |
| 100 | `unit/meta/achievements_query_test.gd` | 4 | 410 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` |
| 101 | `unit/meta/achievements_rules_test.gd` | 5 | 614 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` |
| 102 | `unit/meta/achievements_test.gd` | 7 | 317 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` |
| 103 | `unit/meta/observer_readonly_isolation_test.gd` | 7 | 982 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_observer_invariance_and_succession.rs` |
| 104 | `unit/meta/sandbox_isolation_test.gd` | 4 | 469 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_observer_invariance_and_succession.rs` |
| 105 | `unit/narrative/narrative_chronicle_and_wiki_test.gd` | 11 | 809 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_event_graph_and_content_lint.rs` |
| 106 | `unit/quests/quest_lifecycle_endings_test.gd` | 10 | 1151 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` |
| 107 | `unit/quests/quest_reactions_outcomes_test.gd` | 3 | 405 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` |
| 108 | `unit/quests/quest_rules_validator_test.gd` | 10 | 1170 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` |
| 109 | `unit/sects/compact_keeper_and_bankruptcy_test.gd` | 7 | 374 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_sects_compact_and_inheritance.rs` |
| 110 | `unit/sects/sect_admission_test.gd` | 5 | 242 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_sects_compact_and_inheritance.rs` |
| 111 | `unit/sects/sect_archetypes_and_wonders_test.gd` | 6 | 288 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_world_and_geo_lint.rs` |
| 112 | `unit/sects/sect_politics_rule28_pavilion_enforcement_test.gd` | 8 | 826 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_sects_compact_and_inheritance.rs` |
| 113 | `unit/sects/thien_xu_quang_am_admission_test.gd` | 3 | 203 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_sects_compact_and_inheritance.rs` |
| 114 | `unit/session/possess_validation_test.gd` | 3 | 313 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_observer_invariance_and_succession.rs` |
| 115 | `unit/session/session_and_world_regressions_test.gd` | 24 | 1212 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` |
| 116 | `unit/session/succession_escrow_and_legacy_test.gd` | 12 | 1088 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_observer_invariance_and_succession.rs` |
| 117 | `unit/session/time_and_turn_hardening_test.gd` | 11 | 874 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` |
| 118 | `unit/tribulation/tribulation_carryover_test.gd` | 4 | 94 | `sim-combat` | `v2/crates/sim-combat/tests/v1_migrated_tribulation_lint_and_ascension.rs` |
| 119 | `unit/tribulation/tribulation_draw_test.gd` | 6 | 154 | `sim-combat` | `v2/crates/sim-combat/tests/v1_migrated_tribulation_lint_and_ascension.rs` |
| 120 | `unit/tribulation/tribulation_endings_test.gd` | 6 | 137 | `sim-combat` | `v2/crates/sim-combat/tests/v1_migrated_tribulation_lint_and_ascension.rs` |
| 121 | `unit/tribulation/tribulation_formulas_test.gd` | 4 | 147 | `sim-combat` | `v2/crates/sim-combat/tests/v1_migrated_tribulation_lint_and_ascension.rs` |
| 122 | `unit/tribulation/tribulation_handoff_test.gd` | 4 | 107 | `sim-combat` | `v2/crates/sim-combat/tests/v1_migrated_tribulation_lint_and_ascension.rs` |
| 123 | `unit/tribulation/tribulation_lint_test.gd` | 10 | 252 | `sim-combat` | `v2/crates/sim-combat/tests/v1_migrated_tribulation_lint_and_ascension.rs` |
| 124 | `unit/tribulation/tribulation_preflight_and_ascension_test.gd` | 6 | 414 | `sim-combat` | `v2/crates/sim-combat/tests/v1_migrated_tribulation_lint_and_ascension.rs` |
| 125 | `unit/tribulation/tribulation_runner_test.gd` | 4 | 150 | `sim-combat` | `v2/crates/sim-combat/tests/v1_migrated_tribulation_lint_and_ascension.rs` |
| 126 | `unit/world/access_test.gd` | 5 | 91 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` |
| 127 | `unit/world/cast_builds_test.gd` | 6 | 248 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` |
| 128 | `unit/world/cast_life_engine_test.gd` | 17 | 1732 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_cast_life_and_scripted_geopolitics.rs` |
| 129 | `unit/world/continent_data_test.gd` | 11 | 163 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_world_and_geo_lint.rs` |
| 130 | `unit/world/discovery_test.gd` | 12 | 156 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` |
| 131 | `unit/world/evergreen_cycles_and_emergent_sects_test.gd` | 13 | 1402 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_cast_life_and_scripted_geopolitics.rs` |
| 132 | `unit/world/great_projects_perks_and_bounds_test.gd` | 12 | 905 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_sects_compact_and_inheritance.rs` |
| 133 | `unit/world/great_projects_schema_and_save_test.gd` | 4 | 556 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_world_and_geo_lint.rs` |
| 134 | `unit/world/herb_fit_test.gd` | 7 | 101 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_crafting_and_formula_j.rs` |
| 135 | `unit/world/inheritance_and_social_ripple_test.gd` | 4 | 242 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_sects_compact_and_inheritance.rs` |
| 136 | `unit/world/inheritance_test.gd` | 8 | 117 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_sects_compact_and_inheritance.rs` |
| 137 | `unit/world/land_qi_test.gd` | 7 | 91 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` |
| 138 | `unit/world/map_change_test.gd` | 4 | 60 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` |
| 139 | `unit/world/map_production_test.gd` | 9 | 135 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` |
| 140 | `unit/world/map_works_test.gd` | 7 | 121 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` |
| 141 | `unit/world/npc_memories_milestones_lineages_test.gd` | 20 | 1508 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` |
| 142 | `unit/world/population_test.gd` | 4 | 122 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` |
| 143 | `unit/world/prose_composer_test.gd` | 16 | 1818 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_prose_and_dialogue_lint.rs` |
| 144 | `unit/world/province_events_test.gd` | 8 | 274 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` |
| 145 | `unit/world/provinces_test.gd` | 10 | 178 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` |
| 146 | `unit/world/scripted_geopolitics_test.gd` | 9 | 728 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_cast_life_and_scripted_geopolitics.rs` |
| 147 | `unit/world/scripted_world_eras_test.gd` | 7 | 789 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_cast_life_and_scripted_geopolitics.rs` |
| 148 | `unit/world/scripted_world_events_fallback_test.gd` | 5 | 486 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_cast_life_and_scripted_geopolitics.rs` |
| 149 | `unit/world/seat_moves_test.gd` | 11 | 149 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` |
| 150 | `unit/world/sect_halls_test.gd` | 7 | 133 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` |
| 151 | `unit/world/site_growth_test.gd` | 3 | 84 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` |
| 152 | `unit/world/test_cycle15_perf_lvr_mdk.gd` | 4 | 341 | `sim-state` | `v2/crates/sim-state/tests/v1_migrated_world_db_property_and_compaction.rs` |
| 153 | `unit/world/test_cycle15_prose_polish.gd` | 6 | 265 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_prose_and_dialogue_lint.rs` |
| 154 | `unit/world/test_cycle4_cast_and_sim.gd` | 27 | 2086 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` |
| 155 | `unit/world/test_cycle4_prose_and_chronicle.gd` | 30 | 2408 | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_prose_and_dialogue_lint.rs` |
| 156 | `unit/world/test_cycle8_helium_gates.gd` | 6 | 591 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` |
| 157 | `unit/world/test_cycle9_hundred_pct_gates.gd` | 11 | 755 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` |
| 158 | `unit/world/travel_grid_test.gd` | 7 | 114 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` |
| 159 | `unit/world/travel_test.gd` | 9 | 193 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` |
| 160 | `unit/world/works_uncapped_test.gd` | 5 | 86 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` |
| 161 | `unit/world/world_builder_test.gd` | 17 | 487 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` |
| 162 | `unit/world/world_chronicle_and_ascension_checks_test.gd` | 4 | 285 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` |
| 163 | `unit/world/world_connectedness_and_ripples_test.gd` | 8 | 778 | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_cast_life_and_scripted_geopolitics.rs` |
| 164 | `unit/world/world_db_hardening_test.gd` | 11 | 366 | `sim-state` | `v2/crates/sim-state/tests/v1_migrated_world_db_property_and_compaction.rs` |
| 165 | `unit/world/world_db_index_test.gd` | 3 | 84 | `sim-state` | `v2/crates/sim-state/tests/v1_migrated_world_db_property_and_compaction.rs` |
| 166 | `unit/world/world_depth_export_test.gd` | 6 | 95 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_world_and_geo_lint.rs` |
| 167 | `unit/world/world_gen_admission_test.gd` | 10 | 587 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` |
| 168 | `unit/world/world_generator_history_test.gd` | 4 | 59 | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` |
| 169 | `unit/world/world_named_routes_test.gd` | 3 | 343 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_world_and_geo_lint.rs` |
| 170 | `unit/world/world_sect_archetypes_and_social_rules_test.gd` | 10 | 479 | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_sects_compact_and_inheritance.rs` |
| 171 | `unit/world/world_tile_secrets_and_evergreen_test.gd` | 10 | 809 | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_world_and_geo_lint.rs` |
| 172 | `unit/world/y1400_compaction_and_v3_test.gd` | 8 | 820 | `sim-state` | `v2/crates/sim-state/tests/v1_migrated_world_db_property_and_compaction.rs` |

### 3.2 `ALREADY_COVERED_V2` (169 files)

| # | v1 Oracle Test File | Tests | LOC | Covering v2 Test File(s) | Coverage Rationale |
|---:|---|---:|---:|---|---|
| 1 | `integration/beasts/companion_combat_parity_test.gd` | 9 | 807 | `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-combat/tests/combat_wave13_tests.rs`, `v2/crates/sim-session/tests/wave14_5c_fight_compile.rs` | Companion combat compilation, Cap #16/#17 mutual exclusivity, Holder-conjugate split, no-heal/shield, and parity fixtures covered by v2 combat vectors & wave14_5c_fight_compile. |
| 2 | `integration/beasts/session_actions_and_game_query_test.gd` | 7 | 884 | `v2/crates/sim-session/tests/action_vectors_oracle.rs`, `v2/crates/sim-session/src/actions/abode_misc_tests.rs`, `v2/crates/sim-session/src/views/craft_char_w13_tests.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect.rs` | All companion session actions, guards, and pure-peek beasts_detail DTO covered by action_vectors_oracle + wave14_5a_world_sect + craft_char_w13_tests. |
| 3 | `integration/beasts/step13b_and_world_ticker_test.gd` | 8 | 674 | `v2/crates/sim-session/tests/wave13_rc6_05_5b_world.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_tdp_b.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14_extra.rs`, `v2/crates/sim-session/tests/step_replay_oracle.rs` | Step 13b player beast tick, S2 beast deaths, S6 conserved NPC upkeep, and 21 authored beasts covered by wave13_rc6_05_5b_world, world_sects_ties_w13_tdp_b and step_replay_oracle. |
| 4 | `integration/beasts/supply_market_and_beast_pen_test.gd` | 4 | 580 | `v2/crates/sim-world/tests/world_sects_ties_w13_tdp_b.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect.rs`, `v2/crates/sim-session/tests/wave14_5c_fight_compile.rs` | Beast pen dormancy, owner_has_active_beast_pen exact key/level, and companion market/hall integration covered by world_sects_ties_w13_tdp_b & wave14_5a_world_sect. |
| 5 | `integration/build/npc_breakthrough_growth_regression_test.gd` | 3 | 655 | `v2/crates/sim-world/tests/world_sects_ties_w13_br.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14_extra.rs`, `v2/crates/sim-session/tests/wave14_5b_worldgen.rs` | Lower-realm NPC breakthrough & Dao Do growth, Cap #17 multi-beast guard, and Cap #6 aux-slot allocation covered by world_sects_ties_w13_br & wave14_5b_worldgen. |
| 6 | `integration/combat/spectator_fight_replay_test.gd` | 3 | 430 | `v2/crates/sim-session/tests/wave14_5b_god_lifecycle.rs`, `v2/crates/sim-session/tests/lifecycle_saves.rs`, `v2/crates/sim-session/src/views/fight_w13_tests.rs` | Pre-settlement spectator fight replay, authoritative vs reenactment distinction, and pinned replay cap covered in sim-session lifecycle & fight views. |
| 7 | `integration/crafting/phu_bao_sealing_and_save_test.gd` | 6 | 1081 | `v2/crates/sim-session/src/actions/craft_econ_tests.rs`, `v2/crates/sim-session/tests/wave14_5a_refining.rs`, `v2/crates/sim-session/tests/wave14_save_codec_tests.rs`, `v2/crates/sim-session/src/views/craft_char_w13_tests.rs` | Multi-season Phu Bao sealing escrow, whitelist, cancel/death cleanup, and TTD2 roundtrip covered by craft_econ_tests, wave14_5a_refining and wave14_save_codec_tests. |
| 8 | `integration/crafting/refining_session_economy_save_test.gd` | 9 | 805 | `v2/crates/sim-session/src/actions/craft_econ_tests.rs`, `v2/crates/sim-session/tests/wave14_5a_refining.rs`, `v2/crates/sim-session/tests/wave14_5a_refining_b.rs`, `v2/crates/sim-session/tests/wave14_5a_refining_c.rs` | All refining session actions, kiln fees, commissions, money conservation, lazy natal, and save roundtrips covered across wave14_5a_refining{,_b,_c} & craft_econ_tests. |
| 9 | `integration/crafting/talisman_tribulation_and_economy_test.gd` | 6 | 763 | `v2/crates/sim-session/src/actions/turn_cult_tests.rs`, `v2/crates/sim-session/tests/wave14_5a_cult_dao.rs`, `v2/crates/sim-combat/tests/combat_mechanics_ranking_oracle.rs`, `v2/crates/sim-world/tests/world_econ_w14.rs` | Tribulation talisman carry-over, W1 pre-death Phu Bao deduction, and talisman ink/collector economy covered by turn_cult_tests, wave14_5a_cult_dao & combat_mechanics_ranking_oracle. |
| 10 | `integration/crafting/talisman_utilities_integration_test.gd` | 8 | 635 | `v2/crates/sim-session/src/actions/turn_cult_tests.rs`, `v2/crates/sim-session/src/actions/craft_econ_tests.rs`, `v2/crates/sim-session/tests/wave13_rc6_05_5b_ticker.rs`, `v2/crates/sim-session/tests/wave14_5b_soak_ticker.rs` | Pha Canh breakthrough contract, evade/conceal utility contexts, Suc Dia/An Than travel hazard & flight drain covered by turn_cult_tests, craft_econ_tests & wave13_rc6_05_5b_ticker. |
| 11 | `integration/cultivation/progression_edges_perk_pick_test.gd` | 4 | 553 | `v2/crates/sim-session/tests/wave14_5c_views_fight.rs`, `v2/crates/sim-session/tests/wave14_5b_lifecycle.rs`, `v2/crates/sim-session/tests/action_vectors_oracle.rs` | Perk offer rolling, pending perk modal blocking/commit, and Continue heir perk clamping covered by wave14_5c_views_fight, wave14_5b_lifecycle & action_vectors_oracle. |
| 12 | `integration/dao/dao_way_combat_and_npc_test.gd` | 8 | 686 | `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_br.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_br_extra.rs`, `v2/crates/sim-rules/tests/dao_tests.rs` | Way effects combat parity, build_sig invalidation, NPC point split & Way allocation covered by combat_vectors_oracle, dao_tests & world_sects_ties_w13_br. |
| 13 | `integration/dao/dao_way_session_test.gd` | 5 | 908 | `v2/crates/sim-rules/tests/dao_tests.rs`, `v2/crates/sim-session/tests/wave7a1_combat_trib_dao.rs`, `v2/crates/sim-session/tests/wave14_5a_cult_dao.rs`, `v2/crates/sim-session/src/views/life_dao_w13_tests.rs` | Way glimpse gate, shared pool, rivals/capstone, StatSheet Phase 8, and TTD2 roundtrip covered by dao_tests, wave7a1_combat_trib_dao & wave14_5a_cult_dao. |
| 14 | `integration/dao_do/dao_do_side_trees_test.gd` | 4 | 397 | `v2/crates/sim-rules/tests/dao_tests.rs`, `v2/crates/sim-rules/tests/rules_crafting_tests.rs`, `v2/crates/sim-session/src/views/life_dao_w13_tests.rs`, `v2/apps/web/tests/wave3_dao_do.spec.ts` | Shared-pool side-trees, free spent active gate, ownership-loss refund, and DaoDoScreen UI covered by dao_tests, life_dao_w13_tests & wave3_dao_do.spec.ts. |
| 15 | `integration/economy/market_auctions_lifecycle_test.gd` | 7 | 1372 | `v2/crates/sim-world/tests/world_econ_auction_gp.rs`, `v2/crates/sim-world/tests/world_econ_w13.rs`, `v2/crates/sim-world/tests/world_econ_w13_extra.rs`, `v2/crates/sim-world/tests/world_econ_w14.rs` | Auction lifecycle, T-2 mirror wave, per-lot escrow, stagger schedule, auto-resolve protection, claim box & conservation covered across world_econ_auction_gp & world_econ_w13/14. |
| 16 | `integration/economy/market_auctions_save_foundation_test.gd` | 4 | 642 | `v2/crates/sim-state/tests/import_and_ledger.rs`, `v2/crates/sim-state/tests/ledger_hardening.rs`, `v2/crates/sim-state/tests/wave14_state_tests.rs`, `v2/crates/sim-session/tests/wave14_save_codec_tests.rs` | Auctions WorldDB table, TTD2 roundtrip, dedup lot IDs, escrow seeding, and 5k save/load budgets covered by sim-state ledger tests & wave14_save_codec_tests. |
| 17 | `integration/economy/money_conservation_test.gd` | 1 | 35 | `v2/crates/sim-session/tests/soak_35_checks.rs`, `v2/crates/sim-session/tests/adversarial_fuzz.rs`, `v2/crates/sim-world/tests/world_econ_auction_gp.rs` | Multi-season ticking-world Formula H money conservation strictly exceeded by soak_35_checks, adversarial_fuzz (200 chains) & proptest_200_multiseason_economy_auction_conservation. |
| 18 | `integration/events/event_fight_engine_test.gd` | 6 | 115 | `v2/crates/sim-story/tests/story_engine_events.rs`, `v2/crates/sim-session/tests/wave7a2_story_quests_prose.rs`, `v2/crates/sim-session/tests/wave14_5c_fight_compile.rs` | Event combat checks running real fights deterministically covered by story_engine_events, wave7a2_story_quests_prose & wave14_5c_fight_compile. |
| 19 | `integration/interaction/npc_interaction_e2e_test.gd` | 9 | 685 | `v2/crates/sim-story/tests/wave13_4b_interaction.rs`, `v2/crates/sim-story/tests/wave13_4b_interaction_b.rs`, `v2/crates/sim-story/tests/wave14_4b_regressions_is.rs`, `v2/crates/sim-story/tests/wave14_4b_regressions_is_b.rs` | Full NPC interaction lifecycle (greet, gift, teach, loans, spar, trait verbs, bonds, save/load, loan death write-off) covered across wave13_4b_interaction{,_b} & wave14_4b_regressions_is{,_b}. |
| 20 | `integration/l10n/zero_refactor_cjk_smoke_test.gd` | 3 | 320 | `v2/crates/sim-core/tests/primitives_oracle.rs`, `v2/crates/sim-data/tests/loader_and_assets.rs`, `v2/crates/sim-rules/tests/rules_wave13_p2_p3_tests.rs`, `v2/apps/web/tests/wave13_8a_l10n_client.test.ts` | CJK slot stems, TextNorm NFC/fold, Tier-2 CJK structural guards, and zh_CN .po runtime covered across primitives_oracle, loader_and_assets & wave13_8a_l10n_client. |
| 21 | `integration/quests/quest_session_dialogue_test.gd` | 7 | 619 | `v2/crates/sim-story/tests/wave13_4b_quests.rs`, `v2/crates/sim-story/tests/wave13_4b_quests_b.rs`, `v2/crates/sim-story/tests/wave14_4b_regressions_qe.rs`, `v2/crates/sim-session/tests/wave7a2_story_quests_prose.rs` | Quest session/dialogue bridge, ask-work cap, deliver/orphan/event-stage completion, and defeat fight covered by wave13_4b_quests{,_b}, wave14_4b_regressions_qe & wave7a2. |
| 22 | `integration/sects/sect_lifecycle_integration_test.gd` | 1 | 144 | `v2/crates/sim-world/tests/world_sects_ties_w12.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_sects.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_sects_ops.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14.rs` | Multi-season sect dials, wars, deaths, admission, and works lifecycle covered across world_sects_ties_w12/w13/w14. |
| 23 | `integration/session/combat_odds_and_diagram_presets_test.gd` | 4 | 623 | `v2/crates/sim-session/src/actions/host_obs_story_sects_tests.rs`, `v2/crates/sim-session/src/views/fight_w13_tests.rs`, `v2/crates/sim-session/tests/wave14_5c_fight_compile.rs`, `v2/apps/web/tests/wave13_8b_fight_prep.test.ts` | Foreseen/ambush fight prep, dual diagram presets, and formation board compilation covered by host_obs_story_sects_tests, fight_w13_tests & wave14_5c_fight_compile. |
| 24 | `integration/session/god_mode_duel_and_sects_test.gd` | 3 | 497 | `v2/crates/sim-session/tests/god_mode_rollback.rs`, `v2/crates/sim-session/tests/wave13_rc6_05_5b_core.rs`, `v2/crates/sim-session/tests/wave14_5b_god_lifecycle.rs` | God-mode forced duels, sect geopolitics, forced world cycles, and rolling divine checkpoints covered by god_mode_rollback & wave14_5b_god_lifecycle. |
| 25 | `integration/session/god_mode_v2_conservation_fuzz_test.gd` | 11 | 998 | `v2/crates/sim-session/tests/god_mode_rollback.rs`, `v2/crates/sim-session/tests/wave14_5b_god_lifecycle.rs`, `v2/crates/sim-session/tests/adversarial_fuzz.rs` | All 25 god-mode ops, all 10 story seeds, shatter-sect escrow/last-market guards, and multi-season conservation fuzz covered by god_mode_rollback, wave14_5b_god_lifecycle & adversarial_fuzz. |
| 26 | `integration/session/observer_legacy_v3_load_test.gd` | 2 | 209 | `v2/crates/sim-state/tests/import_and_ledger.rs`, `v2/crates/sim-session/tests/lifecycle_saves.rs`, `v2/crates/sim-session/tests/wave14_save_codec_tests.rs` | Legacy v3 JSON import (active/succession/ended) and contradictory detached tuple rejection covered by import_and_ledger, lifecycle_saves & wave14_save_codec_tests. |
| 27 | `integration/session/post_death_escrow_and_modes_test.gd` | 6 | 764 | `v2/crates/sim-session/tests/wave13_rc6_05_5b_core.rs`, `v2/crates/sim-session/tests/wave14_5b_lifecycle.rs`, `v2/crates/sim-session/src/actions/turn_cult_tests.rs`, `v2/crates/sim-state/tests/ledger_player_identity.rs` | Post-death purse/escrow settlement, possessed sandbox death, finalize_sandbox_death, and canonical session modes covered by wave13_rc6_05_5b_core, wave14_5b_lifecycle & turn_cult_tests. |
| 28 | `integration/session/session_fuzz_invariant_test.gd` | 3 | 856 | `v2/crates/sim-session/tests/adversarial_fuzz.rs`, `v2/crates/sim-session/tests/soak_35_checks.rs`, `v2/crates/sim-session/tests/action_vectors_oracle.rs` | Multi-seed randomized session invariant fuzzing, purse conservation, and save/load roundtrips strictly exceeded by adversarial_fuzz (200 chains) & soak_35_checks. |
| 29 | `integration/session/session_systems_integration_test.gd` | 20 | 2045 | `v2/crates/sim-session/tests/action_vectors_oracle.rs`, `v2/crates/sim-session/tests/wave14_5a_actions_host.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect_b.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect_c.rs` | Cross-system session actions (pavilion, headship, levers, tournaments, discovery, seclusion, consort/consign, side-tree refund) covered across action_vectors_oracle & wave14_5a_*. |
| 30 | `integration/world/cast_ratings_digest_and_census_gate_test.gd` | 4 | 664 | `v2/crates/sim-data/tests/load_contracts.rs`, `v2/crates/sim-session/tests/soak_35_checks.rs`, `v2/crates/sim-session/tests/wave14_5b_worldgen.rs` | Cast ratings header/digest contract, 5,000-NPC census, and stand-in living cast covered by load_contracts, soak_35_checks & wave14_5b_worldgen (note: load_checks validates header/16-hex format, not raw SHA-256). |
| 31 | `integration/world/cave_abode_session_test.gd` | 6 | 177 | `v2/crates/sim-session/src/actions/abode_misc_tests.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect_b.rs`, `v2/crates/sim-world/tests/world_econ_w14.rs` | Starting residence, open/leave abode, grade raise, burn_abode aggregate, and ruin claiming covered by abode_misc_tests, wave14_5a_world_sect & world_econ_w14. |
| 32 | `integration/world/npc_arc_guardrails_test.gd` | 6 | 760 | `v2/crates/sim-story/tests/wave13_4a_cast_life.rs`, `v2/crates/sim-story/tests/wave14_4a_regressions_a2.rs`, `v2/crates/sim-story/tests/wave14_4b_regressions.rs`, `v2/crates/sim-session/tests/wave14_5b_god_lifecycle.rs` | Bidirectional actor_claims lock, player courting fallback, premature actor death, possess arc release, and god_mode trigger_arc covered by sim-story wave13/14 & wave14_5b_god_lifecycle. |
| 33 | `integration/world/npc_arcs_soak_and_compaction_test.gd` | 5 | 805 | `v2/crates/sim-session/tests/soak_35_checks.rs`, `v2/crates/sim-story/tests/wave13_4b_agency_evergreen_b.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_tdp_b.rs`, `v2/crates/sim-session/tests/wave14_5b_lifecycle.rs` | Y1200 arc bootstrap/steady-state, post-1349 turnover, S11 compaction hygiene, and <25 MiB save size covered by soak_35_checks & sim-story/sim-world wave13/14. |
| 34 | `integration/world/npc_colocation_encounters_test.gd` | 2 | 285 | `v2/crates/sim-story/tests/wave14_4b_regressions_b.rs`, `v2/crates/sim-story/tests/wave8_f5_story_parity.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_tdp_b.rs` | Co-location resident intersection, cap-3 priority, watch invariance, and duel conservation covered by wave14_4b_regressions_b & wave8_f5_story_parity. |
| 35 | `integration/world/npc_diagrams_talismans_and_companions_test.gd` | 4 | 1073 | `v2/crates/sim-session/tests/wave14_5c_fight_compile.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_br.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14_extra.rs` | NPC pre-selected diagrams, talisman pouch cohort, and bounded procedural companions covered by wave14_5c_fight_compile & world_sects_ties_w13_br/w14_extra. |
| 36 | `integration/world/npc_dynamic_progression_and_duels_test.gd` | 5 | 742 | `v2/crates/sim-world/tests/world_sects_ties_w13_br.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_tdp_b.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14_extra.rs` | Incremental on_stage_up, breakthrough set equip/aux skills, and rating-backed world duels covered by world_sects_ties_w13_br, w13_tdp_b & w14_extra. |
| 37 | `integration/world/npc_equip_swap_and_beast_compile_parity_test.gd` | 4 | 659 | `v2/crates/sim-world/tests/world_sects_ties_w13_br.rs`, `v2/crates/sim-world/tests/world_econ_w13_extra.rs`, `v2/crates/sim-session/tests/wave14_5c_fight_compile.rs` | NPC acquired item equip/displacement, natal pause, Rule 9/18 protection, and standalone beast compile covered by world_sects_ties_w13_br & wave14_5c_fight_compile. |
| 38 | `integration/world/npc_lazy_natal_and_skills_test.gd` | 6 | 651 | `v2/crates/sim-world/tests/world_sects_ties_w12.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_br.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14_extra.rs`, `v2/crates/sim-session/tests/wave14_5b_worldgen.rs` | Lazy Natal attunement, sync_natal_pause, Cap #3, craft skill synergy, and cast backfill covered by world_sects_ties_w12/w13_br/w14_extra & wave14_5b_worldgen. |
| 39 | `integration/world/npc_travel_and_arrival_test.gd` | 2 | 226 | `v2/crates/sim-story/tests/wave14_4b_regressions.rs`, `v2/crates/sim-story/tests/wave14_4b_regressions_b.rs`, `v2/crates/sim-session/tests/wave13_rc6_05_5b_world.rs` | Multi-season NPC travel, mid-transit reload continuity, arrival hook_dirty, and relocate_npc travel clearing covered by wave14_4b_regressions & wave13_rc6_05_5b_world. |
| 40 | `integration/world/world_ledgers_test.gd` | 1 | 293 | `v2/crates/sim-world/tests/world_sects_ties_w12.rs`, `v2/crates/sim-session/src/views/world_social_w13_tests.rs`, `v2/crates/sim-session/tests/wave14_5b_worldgen.rs` | WorldLedgers 4-tab pagination across multi-decade wars, dynasties, and artifacts covered by world_sects_ties_w12, world_social_w13_tests & wave14_5b_worldgen. |
| 41 | `integration/world/worldgen_scripture_pavilion_and_lineage_test.gd` | 3 | 388 | `v2/crates/sim-world/tests/world_sects_ties_w14_p1b.rs`, `v2/crates/sim-session/tests/wave14_5b_worldgen.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect.rs` | Worldgen ordering preserving Scripture Pavilion buildings, tier lift, and sect lineage techniques covered by world_sects_ties_w14_p1b & wave14_5b_worldgen. |
| 42 | `parity/combat_parity_test.gd` | 9 | 370 | `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-combat/tests/combat_dll_fuzz_oracle.rs` | All 62/62 parity fixtures (49 chance-free exact <=1e-6 + 13 chancy statistical) plus 200 DLL fuzz fights strictly exceeded by combat_vectors_oracle & combat_dll_fuzz_oracle. |
| 43 | `parity/compile_parity_test.gd` | 4 | 103 | `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-combat/tests/combat_wave13_tests.rs`, `v2/crates/sim-combat/tests/wave14_combat_tests.rs` | BuildFileCompiler parity and unknown-field refusal covered by combat_vectors_oracle, combat_wave13_tests & wave14_combat_tests. |
| 44 | `parity/native_compile_parity_test.gd` | 5 | 556 | `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-combat/tests/combat_dll_fuzz_oracle.rs`, `v2/crates/sim-combat/tests/wave14_combat_tests.rs` | Native build compiler parity across typical/cast/diagram builds and refusal parity covered by combat_vectors_oracle & combat_dll_fuzz_oracle. |
| 45 | `unit/beasts/spirit_beast_lifecycle_test.gd` | 11 | 988 | `v2/crates/sim-rules/tests/rules_core_tests.rs`, `v2/crates/sim-session/src/actions/abode_misc_tests.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect_c.rs` | Beast capacity, wild tame, egg hatch, advancement, natal contract, mount travel speed, and pen views covered by rules_core_tests, abode_misc_tests & wave14_5a_world_sect. |
| 46 | `unit/beasts/spirit_insect_colonies_test.gd` | 8 | 871 | `v2/crates/sim-session/src/actions/abode_misc_tests.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect.rs`, `v2/crates/sim-session/tests/wave14_5c_fight_compile.rs`, `v2/crates/sim-session/tests/wave14_5c_views_p2p3.rs` | Colony slots, B_swarm overload/resonance, wake/rehibernate, autofeed, and devouring evolution covered by abode_misc_tests, wave14_5a_world_sect & wave14_5c_fight_compile. |
| 47 | `unit/build/build_generator_allocator_and_config_test.gd` | 8 | 410 | `v2/crates/sim-rules/tests/dao_tests.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_br.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14_extra.rs` | BuildGenerator allocator chaos focus, purity mult, npc:false & Cap #16/#17 exclusivity, and externalized knobs covered by dao_tests & world_sects_ties_w13_br. |
| 48 | `unit/build/build_generator_equip_test.gd` | 7 | 149 | `v2/crates/sim-world/tests/world_sects_ties_w13_br.rs`, `v2/crates/sim-session/tests/wave14_5b_worldgen.rs`, `v2/crates/sim-session/tests/wave14_5c_views_contracts.rs` | Generated NPC realm artifact wielding, tree points, aux technique slotting, and pipeline ordering covered by world_sects_ties_w13_br & wave14_5b_worldgen. |
| 49 | `unit/build/dao_do_allocator_native_parity_test.gd` | 6 | 467 | `v2/crates/sim-rules/tests/dao_tests.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_br.rs` | Deterministic OP-capped Dao Do allocator across realms/roots/archetypes/Cap16-17 covered by dao_tests & world_sects_ties_w13_br (single Rust allocator). |
| 50 | `unit/character/character_to_dict_compact_test.gd` | 4 | 408 | `v2/crates/sim-data/tests/records_wire_roundtrip.rs`, `v2/crates/sim-session/src/save_sparse.rs`, `v2/crates/sim-session/tests/wave14_save_codec_tests.rs` | Compact typed PersonRecord serialization and lossless roundtrip strictly superseded by records_wire_roundtrip & save_sparse. |
| 51 | `unit/character/equip_control_test.gd` | 3 | 54 | `v2/crates/sim-rules/tests/rules_core_tests.rs`, `v2/crates/sim-session/tests/wave14_5b_worldgen.rs`, `v2/crates/sim-session/tests/wave14_5c_fight_compile.rs` | Extra-slot overflow exclusion and StatSheet/CombatPower agreement covered by rules_core_tests & wave14_5c_fight_compile. |
| 52 | `unit/character/linh_thu_test.gd` | 5 | 98 | `v2/crates/sim-session/src/actions/abode_misc_tests.rs`, `v2/crates/sim-session/tests/wave13_rc6_05_5b_world.rs`, `v2/crates/sim-session/tests/wave14_5c_fight_compile.rs` | Baseline beast taming, combat share, feeding/loyalty, step13b growth, and persistence covered by abode_misc_tests & wave13_rc6_05_5b_world. |
| 53 | `unit/character/npc_traits_test.gd` | 19 | 286 | `v2/crates/sim-rules/tests/rules_core_tests.rs`, `v2/crates/sim-rules/tests/rules_wave14_tests.rs`, `v2/crates/sim-session/tests/wave7a1_combat_trib_dao.rs`, `v2/crates/sim-session/tests/wave14_5b_soak_ticker.rs` | Trait rolling, authored cast traits, gained trait fade, StatSheet rows, and S9 expiration covered by rules_core_tests, wave7a1_combat_trib_dao & wave14_5b_soak_ticker. |
| 54 | `unit/character/stat_power_numeric_parity_test.gd` | 4 | 329 | `v2/crates/sim-rules/tests/rules_core_tests.rs`, `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-session/tests/wave7a1_combat_trib_dao.rs` | Unified Rust StatSheet & CombatPower pipeline eliminates GDScript 3-path split; covered by rules_core_tests & wave7a1_combat_trib_dao. |
| 55 | `unit/character/stat_sheet_unification_and_companion_rules_test.gd` | 8 | 604 | `v2/crates/sim-rules/tests/rules_core_tests.rs`, `v2/crates/sim-rules/tests/rules_wave13_tests.rs`, `v2/crates/sim-session/tests/wave14_5c_fight_compile.rs` | Single Rust StatSheet & companion spendability/upkeep rules covered by rules_core_tests & wave14_5c_fight_compile. |
| 56 | `unit/codex/codex_store_test.gd` | 8 | 323 | `v2/apps/desktop/scripts/test-desktop-persistence.mjs`, `v2/crates/sim-session/tests/wave14_5b_lifecycle.rs` | Atomic crash-safe store persistence, corrupt quarantine, and cross-life carryover profile preservation covered by test-desktop-persistence.mjs & wave14_5b_lifecycle. |
| 57 | `unit/combat/art_tag_grant_test.gd` | 4 | 370 | `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-world/tests/world_sects_ties.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_br_extra.rs` | Compile-time art_tag_grant, extra_elements_mask, and only_tag ordering covered by combat_vectors_oracle, combat_mechanics_ranking_oracle & world_sects_ties. |
| 58 | `unit/combat/belt_pill_compile_test.gd` | 3 | 236 | `v2/crates/sim-session/src/views/fight_w13_tests.rs`, `v2/crates/sim-session/tests/wave14_5c_fight_compile.rs` | Armed combat belt pill compilation, multi-slot staggering, and blind-ranking exclusion covered by fight_w13_tests & wave14_5c_fight_compile. |
| 59 | `unit/combat/combat_power_duel_test.gd` | 3 | 82 | `v2/crates/sim-world/tests/world_sects_ties_w13_tdp_b.rs`, `v2/crates/sim-combat/tests/combat_mechanics_ranking_oracle.rs` | Duel win-chance parity, element advantage, and realm gap covered by combat_mechanics_ranking_oracle & world_sects_ties_w13_tdp_b. |
| 60 | `unit/combat/combat_service_test.gd` | 5 | 105 | `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-combat/tests/combat_wave13_tests.rs`, `v2/crates/sim-combat/tests/wave14_combat_tests.rs` | Seeded FightRequest execution, starting shares, refusal handling, and no_heal covered by combat_vectors_oracle & wave14_combat_tests. |
| 61 | `unit/combat/fight_core_reentrancy_and_guards_test.gd` | 20 | 1004 | `v2/crates/sim-combat/tests/combat_dll_fuzz_oracle.rs`, `v2/crates/sim-combat/tests/combat_wave13_tests.rs`, `v2/crates/sim-combat/tests/wave14_combat_tests.rs` | Rust memory safety + reentrant shield_broken/swap_loadout/bounds/vocab guards covered by combat_wave13_tests, wave14_combat_tests & 200-fight combat_dll_fuzz_oracle. |
| 62 | `unit/combat/fight_depth_test.gd` | 68 | 1586 | `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-combat/tests/combat_mechanics_ranking_oracle.rs`, `v2/crates/sim-combat/tests/combat_dll_fuzz_oracle.rs` | All 379 trigger-action pairs, 70 Dao Do effects, 633 not_run skips, and 62 parity fixtures strictly exceed fight_depth_test via combat_vectors_oracle. |
| 63 | `unit/combat/fight_dot_ticks_test.gd` | 4 | 131 | `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-combat/tests/combat_wave13_tests.rs` | Option A batch merge & Option B per-applier DoT pulse ticking & cleanse covered by combat_vectors_oracle & combat_wave13_tests. |
| 64 | `unit/combat/fight_effects_test.gd` | 23 | 384 | `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-combat/tests/combat_wave13_tests.rs` | Effect interpreter mechanisms (delay falloff, refusal, cull, strip/steal, consume, held payload, stances, summons, OR guards) covered by 379 trigger-action pairs in combat_vectors_oracle. |
| 65 | `unit/combat/fight_hooks_and_prep_test.gd` | 21 | 1069 | `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-combat/tests/combat_wave13_tests.rs`, `v2/crates/sim-combat/tests/wave14_combat_tests.rs`, `v2/crates/sim-session/tests/wave14_5c_fight_compile.rs` | Engine hooks (weapon counts, life-skill bridge, foe-debuff alias, qi overflow, dual stances, prep/ground rules) covered by combat_vectors_oracle & wave13/14 combat suites. |
| 66 | `unit/combat/fight_mechanisms_test.gd` | 32 | 596 | `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-combat/tests/combat_mechanics_ranking_oracle.rs`, `v2/crates/sim-combat/tests/combat_wave13_tests.rs` | Core fight mechanics (split arts, charges, health pay, ward bill, log off, shields, bypass cap, conversion resistance) covered by combat_vectors_oracle & combat_mechanics_ranking_oracle. |
| 67 | `unit/combat/fight_meter_writeback_test.gd` | 5 | 285 | `v2/crates/sim-session/tests/wave14_5a_world_sect_b.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect_c.rs`, `v2/crates/sim-combat/tests/combat_mechanics_ranking_oracle.rs` | Real-fight meter writeback & persistence vs non-real spar/practice exclusion covered by wave14_5a_world_sect_b/c & combat_mechanics_ranking_oracle. |
| 68 | `unit/combat/fight_native_parity_test.gd` | 7 | 720 | `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-combat/tests/combat_dll_fuzz_oracle.rs`, `v2/crates/sim-combat/tests/combat_wave13_tests.rs` | All 62 parity fixtures, 28 log kinds, and side-state/stack operations verified bit-identically in combat_vectors_oracle & combat_dll_fuzz_oracle. |
| 69 | `unit/combat/fight_statuses_and_ops_test.gd` | 18 | 687 | `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-combat/tests/combat_wave13_tests.rs`, `v2/crates/sim-combat/tests/wave14_combat_tests.rs` | Status catalogue (eroded, weighed, heat_haze, drowned, rift, sealed_qi, afraid, possessed, hooked, ghost_fire, R24-R28) covered by 379 trigger-action pairs & wave13/14 combat tests. |
| 70 | `unit/combat/fighter_compiler_character_test.gd` | 19 | 352 | `v2/crates/sim-session/tests/wave7a1_combat_trib_dao.rs`, `v2/crates/sim-session/src/views/fight_w13_tests.rs`, `v2/crates/sim-session/tests/wave14_5c_fight_compile.rs` | Character->SimBuild compilation (typical layers, named pieces, pools, gear layer, technique/item ordering, slot caps) covered by wave7a1_combat_trib_dao & wave14_5c_fight_compile. |
| 71 | `unit/combat/fighter_compiler_test.gd` | 5 | 117 | `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-combat/tests/wave14_combat_tests.rs` | Reference fighters across all realms, unknown refusal, constants loading, and art guards covered by combat_vectors_oracle & wave14_combat_tests. |
| 72 | `unit/core/breakdown_test.gd` | 8 | 206 | `v2/crates/sim-core/src/breakdown.rs`, `v2/crates/sim-core/tests/primitives_oracle.rs`, `v2/crates/sim-api/src/view_w14_tests.rs` | Breakdown arithmetic, order independence, one-sided clamps, -0.0 normalization, NaN wire sanitization, and exact oracle parity covered by sim-core & primitives_oracle. |
| 73 | `unit/core/data_registry_test.gd` | 10 | 326 | `v2/crates/sim-data/tests/loader_and_assets.rs`, `v2/crates/sim-data/tests/load_contracts.rs`, `v2/crates/sim-data/tests/loader_and_validation_negatives.rs`, `v2/crates/sim-data/tests/wave14_loader_and_ingest_tests.rs` | Directory JSON loading, schema_version/provinces_version/world_data_version validation, strict duplicate keys, and negative root checks covered by sim-data loader suites. |
| 74 | `unit/core/game_data_test.gd` | 10 | 361 | `v2/crates/sim-data/tests/full_85_stems_parity.rs`, `v2/crates/sim-data/tests/loader_and_assets.rs`, `v2/crates/sim-data/tests/load_contracts.rs` | Real assets/data full load (88 files), collection indexing, duplicate/malformed guards, and accessors covered by full_85_stems_parity & load_contracts. |
| 75 | `unit/core/rng_utils_test.gd` | 12 | 267 | `v2/crates/sim-core/src/rng.rs`, `v2/crates/sim-core/tests/primitives_oracle.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14_p1b.rs` | PCG32 exact parity (5 seeds), FNV-1a (23 keyed vectors), zero-draw chance boundaries, and randi_range covered by primitives_oracle & sim-core. |
| 76 | `unit/core/save_store_binary_test.gd` | 12 | 1045 | `v2/tests/sim-oracle-tests/tests/spike_s4.rs`, `v2/crates/sim-session/src/save_world.rs`, `v2/crates/sim-session/tests/wave14_save_codec_tests.rs`, `v2/crates/sim-session/tests/adversarial_fuzz.rs` | Binary save roundtrip, zip/size bomb rejection, MsgPack nesting <=128, corruption rejection, and arbitrary-bytes fuzzing strictly exceeded by spike_s4, wave14_save_codec_tests & adversarial_fuzz. |
| 77 | `unit/core/save_store_test.gd` | 14 | 630 | `v2/apps/desktop/scripts/test-desktop-persistence.mjs`, `v2/crates/sim-session/tests/lifecycle_saves.rs`, `v2/crates/sim-core/tests/primitives_oracle.rs` | Atomic write/retry/.bak swap recovery, DOS reserved slot validation, 64 MiB cap, and slot delete covered by test-desktop-persistence.mjs & lifecycle_saves. |
| 78 | `unit/core/text_norm_test.gd` | 11 | 326 | `v2/crates/sim-core/src/text_norm.rs`, `v2/crates/sim-core/tests/primitives_oracle.rs`, `v2/apps/web/scripts/test-l10n-audio-units.mjs` | Vietnamese 132-vowel NFC composition, fold, DOS reserved names, safe_slot_stem byte cap, and non-BMP safety covered identically by primitives_oracle & sim-core. |
| 79 | `unit/crafting/formations_burn_test.gd` | 6 | 174 | `v2/crates/sim-rules/tests/rules_crafting_tests.rs`, `v2/crates/sim-session/tests/wave14_5a_cult_dao.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect_b.rs`, `v2/crates/sim-session/tests/wave14_5c_fight_compile.rs` | Diagram fuel burn in foreseen/ambush/blind fights, protective array trigger, and uncapped formation levels covered by rules_crafting_tests & wave14_5a/5c. |
| 80 | `unit/crafting/herb_field_harvest_test.gd` | 6 | 142 | `v2/crates/sim-session/src/actions/abode_misc_tests.rs`, `v2/crates/sim-session/src/actions/craft_econ_tests_b.rs`, `v2/crates/sim-session/tests/wave13_rc6_05_5b_world.rs` | Herb planting at home, harvest maturity, plot cap14, basic herb seed exemption, and pill stack key covered by abode_misc_tests & craft_econ_tests_b. |
| 81 | `unit/crafting/refinery_formations_test.gd` | 8 | 124 | `v2/crates/sim-session/src/actions/craft_econ_tests.rs`, `v2/crates/sim-session/tests/wave13_rc6_05_5b_ticker.rs`, `v2/crates/sim-session/tests/wave14_5a_refining.rs` | Baseline refining material/fuel spend, tier-above-realm refusal, Tu Linh home-only bonus, and formation upkeep covered by craft_econ_tests & wave13_rc6_05_5b_ticker. |
| 82 | `unit/crafting/refining_natal_bond_test.gd` | 11 | 616 | `v2/crates/sim-session/tests/wave14_5a_refining_b.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_br.rs`, `v2/crates/sim-story/tests/wave13_4a_cast_life.rs` | Natal attunement, Cap #3 extra slot, Step 9b pause/resume, single-artifact 2.5x stacking, and tier-raise bond preservation covered by wave14_5a_refining_b & world_sects_ties_w13_br. |
| 83 | `unit/crafting/refining_upgrade_commission_temper_test.gd` | 3 | 857 | `v2/crates/sim-rules/tests/rules_wave13_tests.rs`, `v2/crates/sim-rules/tests/rules_wave14_tests.rs`, `v2/crates/sim-session/tests/wave14_5a_refining.rs`, `v2/crates/sim-session/tests/wave14_5a_refining_b.rs` | Personal tier raise permanent bind, master commission gates, and Mode A/B tempering covered by rules_wave13/14 & wave14_5a_refining{,_b}. |
| 84 | `unit/crafting/talisman_combat_parity_test.gd` | 7 | 586 | `v2/crates/sim-combat/tests/combat_vectors_oracle.rs`, `v2/crates/sim-combat/tests/combat_mechanics_ranking_oracle.rs`, `v2/crates/sim-combat/tests/combat_wave13_tests.rs`, `v2/crates/sim-session/tests/wave14_5c_fight_compile.rs` | Slotted attack/ward/cleanse talismans, W4 separation, stock/p_keep deduction, Phu Bao burn-to-ash, and shared parity fixtures covered by sim-combat oracle & wave14_5c_fight_compile. |
| 85 | `unit/crafting/talisman_query_and_actions_test.gd` | 4 | 378 | `v2/crates/sim-session/src/views/craft_char_w13_tests.rs`, `v2/crates/sim-session/src/actions/craft_econ_tests.rs`, `v2/apps/web/tests/wave13_8b_talismans_unslot.test.ts`, `v2/apps/web/tests/wave14_8b_windows_core.test.ts` | Pure-peek talisman views, session draw/slot/unslot actions, and TalismanScreen UI covered by craft_char_w13_tests, craft_econ_tests & web 8b suites. |
| 86 | `unit/crafting/talismans_test.gd` | 3 | 112 | `v2/crates/sim-session/src/actions/craft_econ_tests.rs`, `v2/crates/sim-session/tests/wave13_rc6_05_5b_ticker.rs`, `v2/crates/sim-session/tests/wave14_5b_soak_ticker.rs` | Baseline talisman drawing, evade utility opt-in, and non-auto-consumption of slotted combat talismans covered by craft_econ_tests & wave13/14 ticker tests. |
| 87 | `unit/cultivation/ladder_test.gd` | 3 | 116 | `v2/crates/sim-rules/tests/rules_core_tests.rs`, `v2/crates/sim-rules/tests/rules_wave13_p2_p3_tests.rs` | Ladder level_cost boundaries, out-of-range clamping, stage_first_level, and points_total covered by rules_core_tests. |
| 88 | `unit/cultivation/realms_dynamic_geometry_and_config_test.gd` | 5 | 289 | `v2/crates/sim-rules/tests/rules_core_tests.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14_p1b.rs`, `v2/crates/sim-data/tests/loader_and_validation_negatives.rs` | Dynamic realm/stage geometry, externalized config loading, and zero-draw chance boundaries covered by rules_core_tests & world_sects_ties_w14_p1b. |
| 89 | `unit/dao_do/side_tree_test.gd` | 3 | 163 | `v2/crates/sim-rules/tests/dao_tests.rs`, `v2/crates/sim-rules/tests/rules_core_tests.rs`, `v2/crates/sim-rules/tests/rules_crafting_tests.rs` | SideTree shared_point_budget, unlock adjacency, rank caps, atomic rollback, and item/technique modifier collection covered by dao_tests & rules_core_tests. |
| 90 | `unit/economy/market_auctions_live_lot_test.gd` | 3 | 437 | `v2/crates/sim-world/src/auctions/bidding_lots.rs`, `v2/crates/sim-world/tests/world_econ_auction_gp.rs`, `v2/crates/sim-world/tests/world_econ_w14.rs` | Live English counter-bid, proxy min-raise, pass/leave advancement, and below-reserve unsold revert covered by bidding_lots & world_econ_auction_gp. |
| 91 | `unit/economy/market_eval_delta_parity_test.gd` | 5 | 484 | `v2/crates/sim-world/tests/world_econ_w13.rs`, `v2/crates/sim-world/tests/world_econ_w14.rs`, `v2/crates/sim-combat/tests/combat_vectors_oracle.rs` | Auction WTP delta evaluation and mirror duel parity covered by world_econ_w13/w14 & combat_vectors_oracle. |
| 92 | `unit/economy/money_and_auction_conservation_test.gd` | 7 | 422 | `v2/crates/sim-state/tests/ledger_player_identity.rs`, `v2/crates/sim-world/tests/world_econ_auction_gp.rs`, `v2/crates/sim-world/tests/world_econ_w13_extra.rs` | Self-transfer conservation, batch NPC helpers, Phu Bao auction lot fields, offline cancel refund, and barter commit validation covered by ledger_player_identity & world_econ_auction_gp. |
| 93 | `unit/economy/money_ledger_divine_test.gd` | 3 | 230 | `v2/crates/sim-session/tests/god_mode_rollback.rs`, `v2/crates/sim-state/tests/ledger_hardening.rs`, `v2/crates/sim-session/tests/wave14_5b_god_lifecycle.rs` | Divine mint/burn bounds, fractional drain, non-finite rejections, and post-reload conservation covered by god_mode_rollback & ledger_hardening. |
| 94 | `unit/economy/money_ledger_test.gd` | 9 | 183 | `v2/crates/sim-state/tests/import_and_ledger.rs`, `v2/crates/sim-state/tests/ledger_hardening.rs`, `v2/crates/sim-state/tests/ledger_player_identity.rs`, `v2/crates/sim-state/tests/wave14_state_tests.rs` | MoneyLedger transfers, player whole-stone rounding, adversarial NaN/Inf/negative rejections, and randomized conservation property test covered across all 4 sim-state ledger suites. |
| 95 | `unit/economy/pool_floor_conservation_test.gd` | 6 | 626 | `v2/crates/sim-world/tests/world_econ_auction_gp.rs`, `v2/crates/sim-world/tests/world_econ_prune.rs`, `v2/crates/sim-state/tests/ledger_hardening.rs` | transfer_above_floor conservation, reserve floor recheck, out-of-tick pool floor, and HT dampener covered by world_econ_auction_gp & world_econ_prune. |
| 96 | `unit/economy/world_economy_test.gd` | 6 | 114 | `v2/crates/sim-world/tests/world_econ_w13.rs`, `v2/crates/sim-world/tests/world_econ_w13_part2.rs`, `v2/crates/sim-world/tests/world_econ_w14.rs`, `v2/crates/sim-world/tests/world_econ_w14_extra.rs` | Regional markets calibration, Formula L1 local prices, supply shocks, player trade impact, and reload continuity covered by world_econ_w13/w14. |
| 97 | `unit/economy/world_money_workshop_fuel_test.gd` | 5 | 1000 | `v2/crates/sim-world/tests/world_econ_prune.rs`, `v2/crates/sim-world/tests/world_econ_auction_gp.rs`, `v2/crates/sim-world/tests/world_econ_w13_extra.rs` | Locked Stage 4b burn order (alchemy -> artifact -> talisman), pool reserve floor, and multi-season Formula H property conservation covered by world_econ_prune & world_econ_auction_gp. |
| 98 | `unit/interaction/interaction_session_test.gd` | 18 | 703 | `v2/crates/sim-story/tests/wave13_4b_interaction.rs`, `v2/crates/sim-story/tests/wave13_4b_interaction_b.rs`, `v2/crates/sim-story/tests/wave14_4b_regressions_is.rs`, `v2/crates/sim-story/tests/wave14_4b_regressions_is_b.rs` | Greet/season limit/focus tax/F7 trait conflict/yearly attitude drift/loans/teaching/wager/threaten/curio trade covered across wave13_4b_interaction{,_b} & wave14_4b_regressions_is{,_b}. |
| 99 | `unit/items/item_sets_test.gd` | 5 | 169 | `v2/crates/sim-rules/tests/rules_core_tests.rs`, `v2/crates/sim-rules/tests/rules_wave13_tests.rs`, `v2/crates/sim-combat/tests/wave14_combat_tests.rs` | ItemSets reverse-index lookup, threshold activation, multi-set stacking, and disable_full_set covered by rules_core_tests, rules_wave13_tests & wave14_combat_tests. |
| 100 | `unit/items/material_bag_test.gd` | 3 | 97 | `v2/crates/sim-session/src/actions/craft_econ_tests.rs`, `v2/crates/sim-session/tests/wave14_5a_refining.rs`, `v2/crates/sim-session/tests/wave14_5a_refining_b.rs` | Material spendability (bound/reserved/consigned/destroyed), cheapest-first consumption, and partial stack splits covered by wave14_5a_refining{,_b}. |
| 101 | `unit/items/session_equip_test.gd` | 5 | 97 | `v2/crates/sim-session/tests/wave14_5a_cult_dao.rs`, `v2/crates/sim-session/tests/action_vectors_oracle.rs`, `v2/crates/sim-rules/tests/rules_core_tests.rs` | Base-then-extra equip flow, named slot validation, unequip, and Cap #3 extra slot covered by wave14_5a_cult_dao & action_vectors_oracle. |
| 102 | `unit/l10n/en_pseudo_test.gd` | 1 | 160 | `v2/crates/sim-rules/tests/rules_crafting_tests.rs`, `v2/crates/sim-rules/tests/rules_wave13_tests.rs`, `v2/apps/web/scripts/test-l10n-audio-units.mjs` | Deterministic en_PSEUDO expansion preserving dynamic tokens and BBCode/markup covered by rules_crafting_tests, rules_wave13_tests & test-l10n-audio-units.mjs. |
| 103 | `unit/l10n/l10n_config_and_data_bin_test.gd` | 4 | 268 | `v2/crates/sim-data/tests/full_85_stems_parity.rs`, `v2/crates/sim-data/tests/loader_and_assets.rs` | l10n_config.json and glossary loading plus strict separation of l10n overlays from base 88 stems covered by full_85_stems_parity & loader_and_assets. |
| 104 | `unit/quests/quest_generator_event_index_test.gd` | 2 | 273 | `v2/crates/sim-story/tests/wave13_4b_quests.rs`, `v2/crates/sim-story/tests/wave14_4b_regressions_qe_b.rs` | Deterministic quest generation and source-fact event lookup covered by wave13_4b_quests & wave14_4b_regressions_qe_b. |
| 105 | `unit/ranking/rating_ladder_clone_parity_test.gd` | 2 | 128 | `v2/crates/sim-combat/tests/combat_mechanics_ranking_oracle.rs`, `v2/crates/sim-combat/tests/combat_wave13_tests.rs` | Rung profile cloning and scaling parity across all fields covered by combat_mechanics_ranking_oracle & combat_wave13_tests. |
| 106 | `unit/ranking/rating_ladder_search_test.gd` | 8 | 137 | `v2/crates/sim-combat/tests/combat_mechanics_ranking_oracle.rs`, `v2/crates/sim-session/tests/wave13_rc6_05_5b_core.rs` | Elo expected score, cold/warm/coarse bisection, K0 index 256 ladder centering, and provisional ratings covered by combat_mechanics_ranking_oracle & wave13_rc6_05_5b_core. |
| 107 | `unit/ranking/rating_native_batch_test.gd` | 10 | 938 | `v2/crates/sim-combat/tests/combat_mechanics_ranking_oracle.rs`, `v2/crates/sim-world/tests/world_sects_ties.rs`, `v2/crates/sim-combat/tests/combat_wave13_tests.rs` | 1T/2T/16T Rayon thread-count invariance, FNV-1a pair seeds, side_reset hygiene, and natal fast-patch parity covered by ranking_serial_vs_parallel_bit_identical & rating_bg_compile_1t_2t_16t_bit_identical. |
| 108 | `unit/ranking/rating_season_batch_test.gd` | 21 | 435 | `v2/crates/sim-world/tests/world_sects_ties_w13_br.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14.rs`, `v2/crates/sim-world/src/rating_bg_compile/service.rs` | Season batch K-halving, offset cap, pair-seed symmetry, panel-before-fights, and matchmaking rules covered by world_sects_ties_w13_br & world_sects_ties_w14. |
| 109 | `unit/ranking/rating_service_test.gd` | 18 | 929 | `v2/crates/sim-world/tests/world_sects_ties_w13_br.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_br_extra.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14_extra.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14_p1b.rs` | RatingService build_sig/ephemeral_key hashing, snapshot_sig, pending-batch roundtrip, and panel budget share covered across world_sects_ties_w13_br & w14. |
| 110 | `unit/ranking/rating_session_test.gd` | 11 | 390 | `v2/crates/sim-session/tests/wave14_5b_soak_ticker.rs`, `v2/crates/sim-session/tests/wave14_5b_god_lifecycle.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14_p1b.rs` | Session rating batches, winter rollback pending-rating hydration, reload determinism, and ranking ordering covered by wave14_5b_soak_ticker & world_sects_ties_w14_p1b. |
| 111 | `unit/relationships/relationships_family_test.gd` | 5 | 229 | `v2/crates/sim-world/tests/world_sects_ties_w13_tdp.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14.rs`, `v2/crates/sim-story/tests/wave14_4a_regressions_a2.rs` | Families.link dead-sibling skip, single living dao_lu enforcement, widow transition, and births covered by world_sects_ties_w13_tdp & wave14_4a_regressions_a2. |
| 112 | `unit/relationships/relationships_property_test.gd` | 1 | 112 | `v2/crates/sim-world/tests/world_sects_ties.rs` | Randomized S8b TieTick property test (no dangling bonds, numeric determinism) directly covered by tie_tick_proptest_no_dangling_bonds_and_numeric_determinism. |
| 113 | `unit/relationships/relationships_season_test.gd` | 24 | 628 | `v2/crates/sim-world/tests/world_sects_ties_w13_tdp.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14_extra_b.rs`, `v2/crates/sim-story/tests/wave8_f5_story_parity.rs` | S8b hardening, betrayal, death/feud inheritance, simultaneous death, debt inheritance/cancellation, and mourning covered across world_sects_ties_w13_tdp & w14. |
| 114 | `unit/relationships/relationships_store_test.gd` | 19 | 307 | `v2/crates/sim-world/src/ties/mod.rs`, `v2/crates/sim-world/tests/world_sects_ties_w12.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_tdp.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14.rs` | One-record-per-pair pinned/soft/debt storage, Formula A-C lazy fade, debt netting, and enmity precedence covered by ties/mod.rs & world_sects_ties_w13_tdp. |
| 115 | `unit/sects/sect_economy_test.gd` | 10 | 162 | `v2/crates/sim-world/tests/world_sects_ties_w13_sects.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_sects_ops.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14.rs` | Sect track cost/upkeep, vassal half-level, seat capacity, tribute, investment, pro-rata upkeep, and cache keys covered by world_sects_ties_w13_sects{,_ops}. |
| 116 | `unit/sects/sect_members_test.gd` | 12 | 224 | `v2/crates/sim-world/tests/world_sects_ties_w13_sects_ops.rs`, `v2/crates/sim-session/src/actions/host_obs_story_sects_tests.rs`, `v2/crates/sim-session/src/actions/host_obs_story_sects_tests_b.rs` | Joining at branch hall, standing/contribution, promotion, desertion, sect missions, and Rule 28 player-not-auto-head covered by world_sects_ties_w13_sects_ops & host_obs_story_sects_tests. |
| 117 | `unit/sects/sect_politics_god_mutators_test.gd` | 11 | 751 | `v2/crates/sim-world/tests/world_sects_ties_w13_sects.rs`, `v2/crates/sim-session/tests/god_mode_rollback.rs`, `v2/crates/sim-session/tests/wave14_5b_god_lifecycle.rs` | Force succession, sect set relation, vassal rebellion, forced evergreen cycle, and divine LandQi scaling covered by god_mode_rollback & wave14_5b_god_lifecycle. |
| 118 | `unit/sects/sect_politics_test.gd` | 11 | 434 | `v2/crates/sim-world/tests/world_sects_ties.rs`, `v2/crates/sim-world/tests/world_sects_ties_w12.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_sects.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14.rs` | Sect attitudes, war defense mult, weariness truce, vassal loyalty/conquest drift, and diplomacy conservation covered across world_sects_ties_w12/w13/w14. |
| 119 | `unit/sects/sect_works_test.gd` | 3 | 79 | `v2/crates/sim-world/tests/world_sects_ties_w12.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_sects.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14.rs` | Sect works_build_best ordering, building array preservation, and unpaid building upkeep covered by world_sects_ties_w12/w13_sects/w14. |
| 120 | `unit/session/advisor_forecast_test.gd` | 12 | 1002 | `v2/crates/sim-session/tests/wave14_5c_views_p2p3.rs`, `v2/crates/sim-session/tests/wave14_5c_views_fight.rs`, `v2/crates/sim-session/tests/wave14_5a_cult_dao.rs` | Breakthrough quotes, upkeep/seclusion wake forecasts, and travel/auction feasibility covered by sim-session views & wave14_5a/5c tests. |
| 121 | `unit/session/advisor_goals_test.gd` | 12 | 183 | `v2/crates/sim-session/tests/action_vectors_oracle.rs`, `v2/crates/sim-session/src/views/life_dao_w13_tests.rs`, `v2/crates/sim-session/tests/wave14_5c_views_contracts.rs` | Action affordances, pending-event precedence, and state view projections covered by action_vectors_oracle & sim-session views. |
| 122 | `unit/session/biography_and_ledgers_test.gd` | 4 | 473 | `v2/crates/sim-session/src/views/world_social_w13_tests.rs`, `v2/crates/sim-session/tests/wave14_5c_views_p2p3.rs`, `v2/crates/sim-session/tests/wave14_5b_worldgen.rs` | Unrestricted paginated biography, artifact provenance, WorldLedgers 4 tabs, and Y1200 seeding covered by world_social_w13_tests & wave14_5c_views_p2p3. |
| 123 | `unit/session/breakthrough_flow_test.gd` | 22 | 342 | `v2/crates/sim-session/src/actions/turn_cult_tests.rs`, `v2/crates/sim-session/tests/wave7a1_combat_trib_dao.rs`, `v2/crates/sim-session/tests/wave14_5a_cult_dao.rs` | Great breakthrough pill/bare/talisman/Cap22-23/burn-life/pavilion flow covered by turn_cult_tests, wave7a1_combat_trib_dao & wave14_5a_cult_dao. |
| 124 | `unit/session/edge_bonus_test.gd` | 2 | 37 | `v2/crates/sim-rules/tests/rules_core_tests.rs`, `v2/crates/sim-session/src/actions/turn_cult_tests.rs` | Protagonist gate breakthrough bonus on pill attempts covered by rules_core_tests & turn_cult_tests. |
| 125 | `unit/session/event_stealth_test.gd` | 3 | 61 | `v2/crates/sim-story/tests/wave13_4a_events.rs`, `v2/crates/sim-story/tests/wave14_4a_regressions.rs`, `v2/crates/sim-rules/tests/rules_core_tests.rs` | Stealth evade/hide checks honoring StatSheet stealth and ignoring raw than_hon covered by wave13_4a_events & wave14_4a_regressions. |
| 126 | `unit/session/fund_building_test.gd` | 2 | 56 | `v2/crates/sim-session/tests/action_vectors_oracle.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect.rs` | Player funding sect province buildings and out-of-territory/funds refusals covered by action_vectors_oracle & wave14_5a_world_sect. |
| 127 | `unit/session/game_query_telemetry_and_delta_test.gd` | 12 | 2115 | `v2/crates/sim-session/src/views/fight_w13_tests.rs`, `v2/crates/sim-session/src/views/craft_char_w13_tests.rs`, `v2/crates/sim-session/tests/wave14_5c_views_fight.rs`, `v2/crates/sim-session/tests/wave14_5c_views_p2p3.rs` | Fight autopsy DTOs, prep context, diagram views, build deltas, and pure-peek projections covered across sim-session/src/views/* & wave14_5c_views_*. |
| 128 | `unit/session/game_session_flow_test.gd` | 8 | 138 | `v2/crates/sim-session/src/host_tests.rs`, `v2/crates/sim-session/tests/lifecycle_saves.rs`, `v2/crates/sim-session/tests/action_vectors_oracle.rs`, `v2/crates/sim-session/tests/soak_35_checks.rs` | End-to-end new_game, determinism, cultivate, herbs, template events, and save/load covered by host_tests, lifecycle_saves & soak_35_checks. |
| 129 | `unit/session/god_mode_ops_test.gd` | 21 | 1939 | `v2/crates/sim-session/tests/god_mode_rollback.rs`, `v2/crates/sim-session/tests/wave13_rc6_05_5b_core.rs`, `v2/crates/sim-session/tests/wave13_rc6_05_5b_world.rs`, `v2/crates/sim-session/tests/wave14_5b_god_lifecycle.rs` | All 25 GodModeOps, consent/revision guards, stone/relic/land-qi/sect/NPC mutations, and conservation covered by god_mode_rollback & wave14_5b_god_lifecycle. |
| 130 | `unit/session/grand_sim_query_and_autopause_test.gd` | 16 | 1978 | `v2/crates/sim-session/src/views/world_map_w13_tests.rs`, `v2/crates/sim-session/src/views/world_social_w13_tests.rs`, `v2/crates/sim-session/tests/wave14_5c_views_p2p3.rs`, `v2/apps/web/tests/wave13_8a_overlays_settings.test.ts` | CharacterFinder 5k pagination/fold-search, WorldLedgers, 10 map lenses, biography v2, and auto-pause covered by world_map_w13_tests & wave14_5c_views_p2p3. |
| 131 | `unit/session/guidance_alerts_and_snapshot_test.gd` | 8 | 609 | `v2/apps/web/tests/wave13_8a_portals_alerts_tooltip.test.ts`, `v2/apps/web/tests/wave14_8a_shell_overlays.test.ts`, `v2/crates/sim-session/src/views/life_dao_w13_tests.rs` | Alert schema, blocking alerts, and snapshot diffs superseded by v2 web alert/overlay suites & sim-session pending modal views. |
| 132 | `unit/session/guidance_focus_and_onboarding_test.gd` | 6 | 507 | `v2/crates/sim-api/src/frontend_block.rs`, `v2/apps/web/tests/wave13_8a_portals_alerts_tooltip.test.ts`, `v2/apps/web/tests/wave14_8a_shell_overlays.test.ts` | ADR-0007 frontend block persistence, onboarding hints, and focus previews covered by frontend_block.rs & web 8a suites. |
| 133 | `unit/session/guidance_previews_and_planning_test.gd` | 12 | 634 | `v2/crates/sim-session/tests/wave14_5c_views_contracts.rs`, `v2/crates/sim-session/tests/wave14_5c_views_fight.rs`, `v2/crates/sim-session/tests/wave14_5b_lifecycle.rs` | Pure-peek event/combat previews, modal precedence, and away-from-home symmetry covered by wave14_5c_views_* & wave14_5b_lifecycle. |
| 134 | `unit/session/observer_autopause_and_rollback_test.gd` | 9 | 678 | `v2/crates/sim-session/tests/god_mode_rollback.rs`, `v2/crates/sim-session/tests/wave13_rc6_05_5b_core.rs`, `v2/crates/sim-session/tests/wave14_5b_god_lifecycle.rs` | Divine checkpoint 3-slot rotation, bit-identical rollback, hash-mismatch refusal, and auto-pause triggers covered by god_mode_rollback & wave13/14 suites. |
| 135 | `unit/session/observer_clock_watchlist_test.gd` | 12 | 1333 | `v2/crates/sim-session/src/actions/host_obs_story_sects_tests_b.rs`, `v2/crates/sim-session/tests/wave14_5c_views_p2p3.rs`, `v2/apps/web/tests/wave13_8a_overlays_settings.test.ts` | Observer watchlist pins/memorials, 40-season Run Until cap, auto-pause coalescing, and TTD2 persistence covered by host_obs_story_sects_tests_b & wave13_8a_overlays_settings. |
| 136 | `unit/session/observer_null_player_audit_test.gd` | 5 | 723 | `v2/crates/sim-session/src/actions/host_obs_story_sects_tests.rs`, `v2/crates/sim-session/tests/lifecycle_saves.rs`, `v2/crates/sim-session/tests/soak_35_checks.rs`, `v2/crates/sim-api/src/frontend_block.rs` | Detached null-player queries, unembodied action guards, winter-to-spring rollover, and frontend block covered by host_obs_story_sects_tests & soak_35_checks. |
| 137 | `unit/session/observer_session_test.gd` | 2 | 135 | `v2/crates/sim-session/tests/soak_35_checks.rs`, `v2/crates/sim-session/tests/wave14_5b_lifecycle.rs`, `v2/crates/sim-session/src/actions/turn_cult_tests.rs` | Detached observer start, 4-season rollover, and pre-mutation detach blocker refusals covered by soak_35_checks, wave14_5b_lifecycle & turn_cult_tests. |
| 138 | `unit/session/query_breakthrough_and_spar_test.gd` | 10 | 921 | `v2/crates/sim-session/tests/wave14_5c_views_fight.rs`, `v2/crates/sim-session/tests/wave14_5c_views_p2p3.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect_b.rs` | Breakthrough quotes, toxicity immunity display, sample spar, and pure-peek isolation covered by wave14_5c_views_* & wave14_5a_world_sect_b. |
| 139 | `unit/session/query_market_ledgers_test.gd` | 3 | 578 | `v2/crates/sim-session/tests/market_view_regression.rs`, `v2/crates/sim-session/src/views/world_map_w13_tests.rs`, `v2/crates/sim-session/src/views/craft_char_w13_tests.rs` | Continental market, auction, and Great Wonders pure-peek views covered by market_view_regression, world_map_w13_tests & craft_char_w13_tests. |
| 140 | `unit/session/query_market_shadow_and_eta_test.gd` | 8 | 1036 | `v2/crates/sim-session/src/views/world_map_w13_tests.rs`, `v2/crates/sim-session/src/actions/abode_misc_tests.rs`, `v2/crates/sim-session/tests/wave14_5c_views_p2p3.rs`, `v2/apps/web/tests/wave13_8c_market_shadow.test.ts` | Shadow Desk at 3 Y200 hubs, embargo bypass, market maxBuyQty, and extra-slot comparison covered by world_map_w13_tests, abode_misc_tests & wave13_8c_market_shadow. |
| 141 | `unit/session/session_breakthrough_and_seclusion_test.gd` | 12 | 954 | `v2/crates/sim-session/src/actions/turn_cult_tests.rs`, `v2/crates/sim-session/tests/wave14_5a_actions_host.rs`, `v2/crates/sim-session/tests/wave14_5a_cult_dao.rs`, `v2/crates/sim-session/tests/wave7a1_combat_trib_dao.rs` | Breakthrough protector/burn-life, atomic Dao Do plan, diagram swap, meditate heart demon, and retreat wake prefs covered by turn_cult_tests & wave14_5a_*. |
| 142 | `unit/session/session_loop_and_event_preview_test.gd` | 7 | 356 | `v2/crates/sim-session/tests/wave7a1_combat_trib_dao.rs`, `v2/crates/sim-session/tests/wave7a2_story_quests_prose.rs`, `v2/crates/sim-session/tests/action_vectors_oracle.rs` | Closed-door multi-step, alchemy/field queries, combat choice preview, and vitals heal covered by wave7a1/7a2 & action_vectors_oracle. |
| 143 | `unit/session/session_reads_test.gd` | 37 | 1974 | `v2/crates/sim-session/src/host_tests.rs`, `v2/crates/sim-session/tests/lifecycle_saves.rs`, `v2/crates/sim-session/tests/wave3_prebarrier_views.rs`, `v2/crates/sim-session/tests/wave14_5c_views_contracts.rs` | ADR-0006 read-only purity across all 18+ view builders (taking `&WorldDb` / `&SimHost` immutably in Rust) enforced at compile time and verified by lifecycle_saves & wave3_prebarrier_views. |
| 144 | `unit/session/test_cycle15_god_checkpoint_and_pacing.gd` | 5 | 218 | `v2/crates/sim-session/tests/god_mode_rollback.rs`, `v2/crates/sim-session/tests/wave14_5b_god_lifecycle.rs`, `v2/crates/sim-session/tests/wave13_rc6_05_5b_core.rs` | Stale checkpoint meta clearing on rollback/load and transactional god-mode story seed checkpoints covered by god_mode_rollback & wave14_5b_god_lifecycle. |
| 145 | `unit/ui/economy_query_test.gd` | 7 | 628 | `v2/crates/sim-session/src/views/craft_char_w13_tests.rs`, `v2/crates/sim-session/src/views/world_map_w13_tests.rs`, `v2/crates/sim-session/tests/wave14_5c_views_p2p3.rs`, `v2/crates/sim-session/tests/wave3_prebarrier_views.rs` | Pure-peek GameQuery provinces/economy/practice-fight DTOs covered in sim-session views; trade-good icon checks superseded by v2 web tests. |
| 146 | `unit/ui/great_projects_query_and_l10n_test.gd` | 6 | 481 | `v2/crates/sim-session/src/views/world_social_w13_tests.rs`, `v2/crates/sim-session/tests/wave14_5c_views_p2p3.rs`, `v2/apps/web/scripts/test-l10n-audio-units.mjs`, `v2/apps/web/tests/wave7_audio.test.ts` | Pure-peek Great Projects DTOs, .po catalog resolution, and GP SFX cues already covered in sim-session views and web audio/l10n suites. |
| 147 | `unit/world/cave_abode_formulas_test.gd` | 5 | 50 | `v2/crates/sim-world/tests/world_econ_w13.rs`, `v2/crates/sim-world/tests/world_econ_w14.rs`, `v2/crates/sim-session/src/views/craft_char_w13_tests.rs` | Cave Abode F1-F5 grade cost, upkeep, slots, claim fee, and NPC raise gate covered by world_econ_w13/w14 & craft_char_w13_tests. |
| 148 | `unit/world/cave_abode_home_test.gd` | 12 | 236 | `v2/crates/sim-world/tests/world_econ_w13.rs`, `v2/crates/sim-world/tests/world_econ_w14.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect.rs` | Abode slots, grade raise next season, grade 4-5 upkeep fade, dormancy swap, and skill caps covered by world_econ_w13/w14 & wave14_5a_world_sect. |
| 149 | `unit/world/cave_abode_leave_test.gd` | 3 | 73 | `v2/crates/sim-session/src/actions/abode_misc_tests.rs`, `v2/crates/sim-session/tests/wave14_5c_views_contracts.rs` | Leaving abode, claiming left abode, and rented vs owned leave guards covered by abode_misc_tests & wave14_5c_views_contracts. |
| 150 | `unit/world/cave_abode_npc_test.gd` | 2 | 40 | `v2/crates/sim-world/tests/world_econ_w13.rs`, `v2/crates/sim-world/tests/world_econ_w14.rs`, `v2/crates/sim-session/tests/step_replay_oracle.rs` | NPC abode raise gate and unpaid clock aggregate covered by world_econ_w13/w14 & step_replay_oracle. |
| 151 | `unit/world/cave_abode_purse_conservation_test.gd` | 2 | 131 | `v2/crates/sim-world/tests/world_econ_auction_gp.rs`, `v2/crates/sim-session/tests/soak_35_checks.rs` | Dirty-purse conservation across S6/S7 and CaveAbode.npc_season strictly covered by soak_35_checks & world_econ_auction_gp. |
| 152 | `unit/world/dynamic_ages_great_powers_ruins_test.gd` | 27 | 2138 | `v2/crates/sim-story/tests/story_engine_events.rs`, `v2/crates/sim-story/tests/wave13_4b_agency_evergreen.rs`, `v2/crates/sim-story/tests/wave13_4b_agency_evergreen_b.rs`, `v2/crates/sim-story/tests/wave14_4b_regressions.rs`, `v2/crates/sim-story/tests/wave14_4b_regressions_b.rs` | Dynamic ages 6 archetypes, GP promotion/demotion hysteresis, coalition overextension, ruin caps/delves, telemetry, and conservation covered across 5 sim-story suites + soak_35_checks. |
| 153 | `unit/world/gp_patronage_cumulative_test.gd` | 2 | 149 | `v2/crates/sim-world/tests/world_econ_w14.rs`, `v2/crates/sim-world/src/provinces/great_projects_tests.rs` | Great Project cumulative patronage and own-ground commissioning covered by world_econ_w14 & great_projects_tests. |
| 154 | `unit/world/great_projects_sim_and_economy_test.gd` | 9 | 916 | `v2/crates/sim-world/src/provinces/great_projects_tests.rs`, `v2/crates/sim-world/tests/world_econ_auction_gp.rs`, `v2/crates/sim-world/tests/world_econ_w13_extra.rs`, `v2/crates/sim-world/tests/world_econ_w13_part2.rs`, `v2/crates/sim-world/tests/world_econ_w14.rs` | Shared construction pool, spillover, priority-4 upkeep, setbacks, retargeting, own-ground upkeep, access gates, and Formula H conservation covered across 5 sim-world suites. |
| 155 | `unit/world/living_world_news_test.gd` | 5 | 306 | `v2/crates/sim-session/src/views/world_social_w13_tests.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_tdp_b.rs`, `v2/crates/sim-story/tests/story_engine_stories.rs` | Living-world news visibility for GP completion/wars/truces, sect diplomacy DTO, and wild beast replenishment covered by world_social_w13_tests & world_sects_ties_w13_tdp_b. |
| 156 | `unit/world/living_world_traits_and_wars_test.gd` | 8 | 866 | `v2/crates/sim-story/tests/wave13_4b_quests.rs`, `v2/crates/sim-story/tests/wave14_4b_regressions_qe.rs`, `v2/crates/sim-session/src/actions/abode_misc_tests.rs`, `v2/crates/sim-session/tests/wave14_5a_world_sect_c.rs` | Evergreen defense bounty Formula A, corroborate clue & set rumor tracking, tournament duel, and sect pinned work covered by wave14_4b_regressions_qe & abode_misc_tests. |
| 157 | `unit/world/npc_agency_cadence_and_scoring_test.gd` | 5 | 389 | `v2/crates/sim-story/tests/story_engine_events.rs`, `v2/crates/sim-story/tests/wave13_4b_agency_evergreen.rs`, `v2/crates/sim-story/tests/wave14_4b_regressions.rs`, `v2/crates/sim-story/tests/wave14_4b_regressions_b.rs` | Formula A cadence, Formula B scoring, Formula E tier promotion/80-season soft demotion, and zero session RNG covered by story_engine_events & wave13/14_4b. |
| 158 | `unit/world/npc_arc_engine_test.gd` | 16 | 1161 | `v2/crates/sim-story/tests/story_engine_events.rs`, `v2/crates/sim-story/tests/wave13_4b_agency_evergreen.rs`, `v2/crates/sim-story/tests/wave13_4b_agency_evergreen_b.rs`, `v2/crates/sim-story/tests/wave14_4b_regressions_b.rs` | Arc mortality, concurrency slots, Y1200 bootstrap, timeout cleanup, claim conflicts, colocation beats, and stage-3/4 resolution covered across sim-story wave13/14. |
| 159 | `unit/world/npc_s11_pruning_hygiene_test.gd` | 11 | 907 | `v2/crates/sim-world/tests/world_sects_ties_w13_tdp_b.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14_p1b.rs`, `v2/crates/sim-world/src/pruning/events_auctions.rs` | S11 npc_agency event pruning, actor_claims cleanup, dead-stranger exemptions, watched retention, and estate item GC covered by world_sects_ties_w13_tdp_b & w14_p1b. |
| 160 | `unit/world/npc_travel_cost_matrix_test.gd` | 7 | 413 | `v2/crates/sim-story/tests/wave14_4b_regressions_b.rs`, `v2/crates/sim-story/tests/wave8_f5_story_parity.rs` | Hybrid travel cost matrix, sea Dijkstra, over-12 disqualification, and realm flight scaling covered by wave14_4b_regressions_b & wave8_f5_story_parity. |
| 161 | `unit/world/npc_travel_resolver_test.gd` | 8 | 476 | `v2/crates/sim-story/tests/wave14_4b_regressions.rs`, `v2/crates/sim-story/tests/wave14_4b_regressions_b.rs`, `v2/crates/sim-session/tests/wave13_rc6_05_5b_world.rs` | Ground/flight countdown, waypoints, mid-transit invalidation, god-mode relocate, and co-location resolution covered by wave14_4b_regressions{,_b}. |
| 162 | `unit/world/scripted_world_events_and_life_portraits_test.gd` | 8 | 615 | `v2/crates/sim-story/tests/story_engine_stories.rs`, `v2/crates/sim-story/tests/wave8_f5_story_parity.rs`, `v2/crates/sim-session/tests/wave14_5c_views_p2p3.rs` | ScriptedWorldEvents timing/branching/dead-skip and typed visual age-band portraits covered by story_engine_stories, wave8_f5_story_parity & wave14_5c_views_p2p3. |
| 163 | `unit/world/storyteller_rules_and_arc_pacing_test.gd` | 9 | 512 | `v2/crates/sim-session/tests/wave13_rc6_05_5b_core.rs`, `v2/crates/sim-session/src/actions/host_obs_story_sects_tests_b.rs`, `v2/crates/sim-story/tests/wave13_4b_agency_evergreen_b.rs`, `v2/crates/sim-session/tests/wave14_5b_soak_ticker.rs` | Storyteller presets, clamps, bypass_caps, arc_tempo_mult single scaling, and custom preset persistence covered by wave13_rc6_05_5b_core & wave14_5b_soak_ticker. |
| 164 | `unit/world/talent_place_test.gd` | 4 | 101 | `v2/crates/sim-world/tests/world_econ_w14.rs`, `v2/crates/sim-session/tests/step_replay_oracle.rs` | TalentPlace realm-stage curve groups, spring mean normalization, and settled cap covered by world_econ_w14 & step_replay_oracle. |
| 165 | `unit/world/world_economy_and_sect_upkeep_test.gd` | 5 | 444 | `v2/crates/sim-session/src/actions/host_obs_story_sects_tests.rs`, `v2/crates/sim-world/tests/world_sects_ties_w12.rs`, `v2/crates/sim-world/tests/world_econ_w13.rs`, `v2/crates/sim-world/tests/world_econ_w14.rs` | Diagram raise cost scaling, ws_zero truce deadlock termination, and auction liquidity covered by host_obs_story_sects_tests, world_sects_ties_w12 & world_econ_w13/14. |
| 166 | `unit/world/world_population_test.gd` | 7 | 142 | `v2/crates/sim-session/tests/soak_35_checks.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14_extra.rs`, `v2/crates/sim-session/tests/wave14_5b_worldgen.rs` | 5,000-living minimum world size, dead replacement intake, and realm gate steps covered by soak_35_checks, world_sects_ties_w14_extra & wave14_5b_worldgen. |
| 167 | `unit/world/world_sim_dao_way_and_cache_invalidation_test.gd` | 7 | 572 | `v2/crates/sim-rules/tests/dao_tests.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_tdp.rs`, `v2/crates/sim-world/tests/world_econ_w14.rs` | DaoWay slot_key_override hashing, TieTick deterministic eviction, and TalentPlace/GP invalidations covered by dao_tests, world_sects_ties_w13_tdp & world_econ_w14. |
| 168 | `unit/world/world_ticker_pruning_test.gd` | 4 | 374 | `v2/crates/sim-world/src/pruning/events_auctions.rs`, `v2/crates/sim-world/tests/world_econ_prune.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_tdp_b.rs`, `v2/crates/sim-world/tests/world_sects_ties_w14_p1b.rs` | S11 dead-stranger stubbing, protected categories, authored/pre-1200 event immunity, and historical auction pruning covered by world_econ_prune & world_sects_ties_w13_tdp_b/w14_p1b. |
| 169 | `unit/world/world_ticker_s11_and_order_test.gd` | 8 | 489 | `v2/crates/sim-session/tests/step_replay_oracle.rs`, `v2/crates/sim-world/tests/world_econ_prune.rs`, `v2/crates/sim-world/tests/world_sects_ties_w13_tdp_b.rs` | Canonical ADR-0014 S1-S11 execution order, 32-hook step replay, S11 Spring pruning exemptions, and 8-season determinism covered by step_replay_oracle & world_econ_prune. |

### 3.3 `SKIP_GODOT_UI` (141 files)

| # | v1 Oracle Test File | Tests | LOC | Skip / Supersession Rationale |
|---:|---|---:|---:|---|
| 1 | `integration/beasts/beasts_window_ui_test.gd` | 13 | 661 | Godot BeastsWindow Control/VBox/CompanionMaterialPicker UI test; superseded by v2 wave13_8b_beasts_insects.test.ts, wave14_8b_windows_core.test.ts and wave4_windows_2b.spec.ts. |
| 2 | `integration/l10n/ime_and_accesskit_guards_test.gd` | 4 | 338 | Godot 4.7.1 AccessKit tri-state and IME preedit test; superseded by v2 wave13_8a_input_esc_shell.test.ts and wave13_8b_fight_daodo_l10n_esc.test.ts. |
| 3 | `integration/l10n/live_locale_switch_test.gd` | 8 | 718 | Godot mounted MapScreen live locale switch and TranslationServer test; superseded by v2 wave5_l6_matrix.spec.ts, apps/web/scripts/test-l10n-audio-units.mjs and wave13_8a_l10n_client.test.ts. |
| 4 | `integration/l10n/ui_l10n_ime_refresh_test.gd` | 4 | 420 | Godot GameWindow.refresh_locale() and RosewoodTheme IME refresh test; superseded by v2 wave5_l6_matrix.spec.ts and wave13_8a_input_esc_shell.test.ts. |
| 5 | `integration/meta/achievements_terminal_parity_test.gd` | 3 | 241 | Godot TerminalApp/TerminalViews achievements CLI parity test; Godot-only debug terminal. |
| 6 | `integration/session/session_predelete_teardown_test.gd` | 5 | 163 | Godot NOTIFICATION_PREDELETE teardown crash guard; Godot-only Object lifecycle. |
| 7 | `integration/session/session_query_and_llm_guards_test.gd` | 7 | 435 | Godot FileAccess l10n bypass guard and parked LlmClient/LlmService transport DI test; Godot-only. |
| 8 | `integration/ui/guidance_ui_and_determinism_test.gd` | 8 | 452 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 9 | `integration/ui/ui_all_screens_crawl_test.gd` | 1 | 780 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 10 | `integration/ui/ui_audio_dropin_and_settings_test.gd` | 4 | 352 | Godot AudioServer/MusicPlayerWidget UI test; superseded by v2 wave7_audio.test.ts, wave7_audio_directors.test.ts, wave7_audio_fades.test.ts and wave13_7b_audio.test.ts. |
| 11 | `integration/ui/ui_barter_and_auction_house_test.gd` | 7 | 526 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 12 | `integration/ui/ui_beast_portraits_and_material_icons_test.gd` | 4 | 347 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 13 | `integration/ui/ui_great_projects_map_test.gd` | 4 | 660 | Godot MapView/TerrainView/AliveLayer shader & Control test; superseded by v2 wave2_map_shell.spec.ts, wave7_map_parity.test.ts, wave13_7a_*.test.ts and wave14_7a_map.test.ts. |
| 14 | `integration/ui/ui_great_projects_windows_test.gd` | 5 | 693 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 15 | `integration/ui/ui_map_streaming_test.gd` | 3 | 75 | Godot MapView/TerrainView/AliveLayer shader & Control test; superseded by v2 wave2_map_shell.spec.ts, wave7_map_parity.test.ts, wave13_7a_*.test.ts and wave14_7a_map.test.ts. |
| 16 | `integration/ui/ui_market_window_test.gd` | 7 | 368 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 17 | `integration/ui/ui_multiturn_soak_test.gd` | 3 | 775 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 18 | `integration/ui/ui_the_way_test.gd` | 4 | 342 | Godot DaoDoCanvas/SideTreeView/WayGraphView UI test; superseded by v2 wave3_dao_do.spec.ts, wave13_7b_glsl_dao_fx.test.ts and wave13_8b_daodo_*.test.ts. |
| 19 | `integration/world/world_core_s2_parity_test.gd` | 11 | 985 | Godot C++17 world_core Kernel 5 S2_people vs GDScript adapter parity; v2 has one pure-Rust S2_people validated by step_replay_oracle.rs and soak_35_checks.rs. |
| 20 | `unit/balance/autoplay_memory_teardown_test.gd` | 3 | 213 | Godot RefCounted/NativePack weakref teardown and GDScript autoplay memory test; Godot-only runtime GC. |
| 21 | `unit/balance/balance_harness_test.gd` | 13 | 668 | Godot headless CLI balance_harness runner and GDScript autoplay loop test; v2 uses Rust sim-cli soak_runner (soak_35_checks.rs). |
| 22 | `unit/codex/codex_ui_test.gd` | 10 | 506 | Godot CodexWindow/SuccessionScreen/GameMenu UI test; superseded by v2 wave4_windows_2b.spec.ts, wave13_8c_succession_gates.test.ts and wave5_l6_matrix.spec.ts. |
| 23 | `unit/combat/combat_feel_and_autopsy_test.gd` | 8 | 995 | Godot FightScreen autopsy/war-room/auto-pace/ascension VFX test; superseded by v2 wave13_7b_fight_safety.test.ts, wave13_8b_fight_flash_cap.test.ts, wave13_8b_fight_prep.test.ts and wave7_fight_vfx.test.ts. |
| 24 | `unit/combat/fight_sensory_vfx_sfx_test.gd` | 5 | 402 | Godot FightScreen companion VFX/SFX and KO climax test; superseded by v2 wave7_fight_vfx.test.ts, wave7_audio.test.ts and wave14_7b_vfx_audio.test.ts. |
| 25 | `unit/combat/fight_vfx_sfx_recipe_test.gd` | 20 | 3799 | Godot FightScreen VFX/SFX shader and .ogg recipe test; superseded by v2 wave7_fight_vfx.test.ts, wave7_audio.test.ts, wave13_7b_fight_safety.test.ts and wave14_7b_vfx_audio.test.ts. |
| 26 | `unit/core/core_native_and_persistence_regressions_test.gd` | 8 | 589 | Godot C++ NativeWorldGeo/WorldSimCore FFI bounds and parked LlmClient IPv6 URL test; Godot-only GDExtension and parked LLM. |
| 27 | `unit/core/data_registry_cache_test.gd` | 10 | 809 | Godot-only Tier-0 data.bin and world_cache.bin binary cache invalidation test; v2 loads typed JSON directly via sim-data. |
| 28 | `unit/core/profile_store_hardening_test.gd` | 4 | 362 | Godot src/core/ static GDScript layering and Godot AtomicFileStore test; superseded by v2 dag_purity.rs and apps/desktop/scripts/test-desktop-persistence.mjs. |
| 29 | `unit/debug_terminal/debug_terminal_protocol_test.gd` | 10 | 472 | Godot DebugTerminal NDJSON --stay-open CLI test; v2 replaced Godot DebugTerminal with sim-cli and sim-api WireRequest. |
| 30 | `unit/debug_terminal/terminal_hardening_test.gd` | 13 | 644 | Godot DebugTerminal CLI hardening test; v2 modal precedence and command dispatch covered in sim-session/tests/wave14_5b_lifecycle.rs and action_vectors_oracle.rs. |
| 31 | `unit/debug_terminal/terminal_io_stdin_test.gd` | 7 | 91 | Godot 4.7.1 Windows stdin pipe read quirk test; Godot-only runtime IO. |
| 32 | `unit/l10n/font_stack_and_symbols_test.gd` | 6 | 387 | Godot RosewoodTheme font stack, OFL subset and icon-file UI test; superseded by v2 web bundle/CSS/L6 matrix tests. |
| 33 | `unit/l10n/loc_runtime_test.gd` | 4 | 547 | Godot TranslationDomain .po/.mo runtime loader test; superseded by v2 apps/web/scripts/test-l10n-audio-units.mjs and wave13_8a_l10n_client.test.ts. |
| 34 | `unit/l10n/locale_format_test.gd` | 5 | 279 | Godot LocaleFormat GDScript helper test; superseded by v2 apps/web/scripts/test-l10n-audio-units.mjs and sim-rules/src/text. |
| 35 | `unit/narrative/narrator_test.gd` | 4 | 278 | Parked v1 LLM Narrator prompt-assembly/fallback test (LLM parked per standing rules; its non-LLM EventValidator free-exit guard is absorbed into sim-story v1_migrated_special_branch_and_story_stages.rs). |
| 36 | `unit/ranking/rating_workers_test.gd` | 6 | 209 | Godot --rating-worker subprocess and TTD_RATING_WORKER=1 recursion guard; v2 uses in-process Rayon threads (rating_bg_compile_1t_2t_16t_bit_identical). |
| 37 | `unit/session/game_query_compliance_test.gd` | 6 | 302 | Godot GameQuery/CharacterWindow static GDScript grep for TerminalViews and FileAccess; enforced by Rust crate DAG (dag_purity.rs). |
| 38 | `unit/session/world_db_cache_eviction_test.gd` | 4 | 254 | Godot WorldDB.evict_all_caches() DIP static-reference guard across GDScript files; enforced by Rust crate DAG (dag_purity.rs). |
| 39 | `unit/tribulation/tribulation_ui_test.gd` | 15 | 916 | Godot TribulationScreen and TerminalViews UI test; superseded by v2 wave13_8b_tribulation_prep.test.ts and wave4_windows_2a.spec.ts. |
| 40 | `unit/ui/audio_toast_and_turn_feel_test.gd` | 6 | 418 | Godot AudioServer/MusicPlayerWidget UI test; superseded by v2 wave7_audio.test.ts, wave7_audio_directors.test.ts, wave7_audio_fades.test.ts and wave13_7b_audio.test.ts. |
| 41 | `unit/ui/character_finder_window_test.gd` | 12 | 827 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 42 | `unit/ui/combat_status_icons_test.gd` | 9 | 460 | Godot FightScreen/VFX CanvasItem/shader UI test; superseded by v2 wave3_fight.spec.ts, wave7_fight_vfx.test.ts, wave13_7b_fight_safety.test.ts and wave14_7b_vfx_audio.test.ts. |
| 43 | `unit/ui/companion_material_picker_test.gd` | 2 | 124 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 44 | `unit/ui/economy_window_test.gd` | 6 | 456 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 45 | `unit/ui/emergent_arcs_ui_contract_test.gd` | 4 | 724 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 46 | `unit/ui/god_mode_v2_ui_contract_test.gd` | 10 | 981 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 47 | `unit/ui/grand_sim_v2_end_to_end_ui_test.gd` | 3 | 359 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 48 | `unit/ui/item_lore_tooltip_test.gd` | 7 | 614 | Godot TooltipLayer/TooltipChain Control test; superseded by v2 apps/web/scripts/test-tooltip-units.mjs and wave13_8a_portals_alerts_tooltip.test.ts. |
| 49 | `unit/ui/ledger_charts_and_biography_v2_test.gd` | 9 | 813 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 50 | `unit/ui/map_lenses_v2_test.gd` | 8 | 841 | Godot MapView/TerrainView/AliveLayer shader & Control test; superseded by v2 wave2_map_shell.spec.ts, wave7_map_parity.test.ts, wave13_7a_*.test.ts and wave14_7a_map.test.ts. |
| 51 | `unit/ui/market_surplus_safety_test.gd` | 2 | 161 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 52 | `unit/ui/music_player_widget_test.gd` | 5 | 326 | Godot AudioServer/MusicPlayerWidget UI test; superseded by v2 wave7_audio.test.ts, wave7_audio_directors.test.ts, wave7_audio_fades.test.ts and wave13_7b_audio.test.ts. |
| 53 | `unit/ui/npc_agency_ui_contract_test.gd` | 5 | 1126 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 54 | `unit/ui/observer_shortcuts_and_layout_test.gd` | 22 | 2533 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 55 | `unit/ui/observer_world_pulse_and_lenses_test.gd` | 6 | 1080 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 56 | `unit/ui/public_doc_comments_and_ui_boundaries_test.gd` | 5 | 135 | Godot GDScript static-grep UI hygiene check; superseded by v2 TypeScript/ESLint and Rust crate DAG enforcement (tests/sim-oracle-tests/tests/dag_purity.rs). |
| 57 | `unit/ui/save_ui_hardening_test.gd` | 19 | 894 | Godot WindowHost/TurnController/GameMenu/Outliner Control test; superseded by v2 apps/web/scripts/test-shell-units.mjs, wave13_8a_*.test.ts, wave14_8a_shell_overlays.test.ts and test-desktop-persistence.mjs. |
| 58 | `unit/ui/side_tree_view_test.gd` | 3 | 219 | Godot DaoDoCanvas/SideTreeView/WayGraphView UI test; superseded by v2 wave3_dao_do.spec.ts, wave13_7b_glsl_dao_fx.test.ts and wave13_8b_daodo_*.test.ts. |
| 59 | `unit/ui/spirit_stone_format_test.gd` | 4 | 167 | Godot UI locale-switch / formatting Control test; superseded by v2 wave5_l6_matrix.spec.ts, apps/web/scripts/test-l10n-audio-units.mjs and wave13_8a_l10n_client.test.ts. |
| 60 | `unit/ui/terrain_view_test.gd` | 6 | 255 | Godot MapView/TerrainView/AliveLayer shader & Control test; superseded by v2 wave2_map_shell.spec.ts, wave7_map_parity.test.ts, wave13_7a_*.test.ts and wave14_7a_map.test.ts. |
| 61 | `unit/ui/test_cycle15_ui_polish.gd` | 6 | 382 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 62 | `unit/ui/test_cycle4_ui_polish.gd` | 28 | 1870 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 63 | `unit/ui/ui_abode_screen_test.gd` | 15 | 533 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 64 | `unit/ui/ui_achievements_test.gd` | 5 | 424 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 65 | `unit/ui/ui_action_router_wiring_test.gd` | 5 | 448 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 66 | `unit/ui/ui_auction_house_test.gd` | 7 | 204 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 67 | `unit/ui/ui_audio_controller_test.gd` | 7 | 376 | Godot AudioServer/MusicPlayerWidget UI test; superseded by v2 wave7_audio.test.ts, wave7_audio_directors.test.ts, wave7_audio_fades.test.ts and wave13_7b_audio.test.ts. |
| 68 | `unit/ui/ui_audio_music_and_foley_test.gd` | 8 | 815 | Godot AudioServer/MusicPlayerWidget UI test; superseded by v2 wave7_audio.test.ts, wave7_audio_directors.test.ts, wave7_audio_fades.test.ts and wave13_7b_audio.test.ts. |
| 69 | `unit/ui/ui_bubble_model_test.gd` | 12 | 155 | Godot MapView/TerrainView/AliveLayer shader & Control test; superseded by v2 wave2_map_shell.spec.ts, wave7_map_parity.test.ts, wave13_7a_*.test.ts and wave14_7a_map.test.ts. |
| 70 | `unit/ui/ui_build_preflight_test.gd` | 6 | 430 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 71 | `unit/ui/ui_buildcraft_breakthrough_and_beasts_test.gd` | 7 | 783 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 72 | `unit/ui/ui_buildcraft_views_test.gd` | 9 | 810 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 73 | `unit/ui/ui_button_press_feedback_test.gd` | 4 | 97 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 74 | `unit/ui/ui_character_window_test.gd` | 42 | 1071 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 75 | `unit/ui/ui_craft_abode_and_refining_test.gd` | 7 | 816 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 76 | `unit/ui/ui_dao_do_mastery_test.gd` | 7 | 826 | Godot DaoDoCanvas/SideTreeView/WayGraphView UI test; superseded by v2 wave3_dao_do.spec.ts, wave13_7b_glsl_dao_fx.test.ts and wave13_8b_daodo_*.test.ts. |
| 77 | `unit/ui/ui_dao_do_poe_vfx_test.gd` | 9 | 573 | Godot DaoDoCanvas/SideTreeView/WayGraphView UI test; superseded by v2 wave3_dao_do.spec.ts, wave13_7b_glsl_dao_fx.test.ts and wave13_8b_daodo_*.test.ts. |
| 78 | `unit/ui/ui_dao_do_test.gd` | 30 | 1217 | Godot DaoDoCanvas/SideTreeView/WayGraphView UI test; superseded by v2 wave3_dao_do.spec.ts, wave13_7b_glsl_dao_fx.test.ts and wave13_8b_daodo_*.test.ts. |
| 79 | `unit/ui/ui_debug_console_test.gd` | 14 | 1205 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 80 | `unit/ui/ui_domain_windows_parity_test.gd` | 16 | 1672 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 81 | `unit/ui/ui_economy_auctions_and_barter_test.gd` | 5 | 636 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 82 | `unit/ui/ui_esc_router_test.gd` | 19 | 370 | Godot EscRouter Control focus test; superseded by v2 EscRouter 40,960 truth table (apps/web/scripts/test-shell-units.mjs) and wave13_8a_input_esc_shell.test.ts. |
| 83 | `unit/ui/ui_fight_autopsy_and_war_room_test.gd` | 7 | 839 | Godot FightScreen/VFX CanvasItem/shader UI test; superseded by v2 wave3_fight.spec.ts, wave7_fight_vfx.test.ts, wave13_7b_fight_safety.test.ts and wave14_7b_vfx_audio.test.ts. |
| 84 | `unit/ui/ui_fight_duel_scroll_test.gd` | 9 | 686 | Godot FightScreen/VFX CanvasItem/shader UI test; superseded by v2 wave3_fight.spec.ts, wave7_fight_vfx.test.ts, wave13_7b_fight_safety.test.ts and wave14_7b_vfx_audio.test.ts. |
| 85 | `unit/ui/ui_fight_hud_telegraphs_test.gd` | 9 | 465 | Godot FightScreen/VFX CanvasItem/shader UI test; superseded by v2 wave3_fight.spec.ts, wave7_fight_vfx.test.ts, wave13_7b_fight_safety.test.ts and wave14_7b_vfx_audio.test.ts. |
| 86 | `unit/ui/ui_fight_log_test.gd` | 36 | 1524 | Godot FightScreen/VFX CanvasItem/shader UI test; superseded by v2 wave3_fight.spec.ts, wave7_fight_vfx.test.ts, wave13_7b_fight_safety.test.ts and wave14_7b_vfx_audio.test.ts. |
| 87 | `unit/ui/ui_fight_playback_test.gd` | 15 | 773 | Godot FightScreen/VFX CanvasItem/shader UI test; superseded by v2 wave3_fight.spec.ts, wave7_fight_vfx.test.ts, wave13_7b_fight_safety.test.ts and wave14_7b_vfx_audio.test.ts. |
| 88 | `unit/ui/ui_focus_comparison_test.gd` | 7 | 304 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 89 | `unit/ui/ui_frontend_rule_test.gd` | 3 | 244 | Godot GDScript static-grep UI hygiene check; superseded by v2 TypeScript/ESLint and Rust crate DAG enforcement (tests/sim-oracle-tests/tests/dag_purity.rs). |
| 90 | `unit/ui/ui_game_menu_test.gd` | 20 | 456 | Godot WindowHost/TurnController/GameMenu/Outliner Control test; superseded by v2 apps/web/scripts/test-shell-units.mjs, wave13_8a_*.test.ts, wave14_8a_shell_overlays.test.ts and test-desktop-persistence.mjs. |
| 91 | `unit/ui/ui_hud_readouts_test.gd` | 12 | 135 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 92 | `unit/ui/ui_interact_tab_test.gd` | 4 | 253 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 93 | `unit/ui/ui_inventory_window_test.gd` | 27 | 595 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 94 | `unit/ui/ui_item_card_test.gd` | 8 | 484 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 95 | `unit/ui/ui_item_icons_test.gd` | 10 | 118 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 96 | `unit/ui/ui_layout_and_reset_regressions_test.gd` | 18 | 1207 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 97 | `unit/ui/ui_link_style_test.gd` | 5 | 61 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 98 | `unit/ui/ui_map_alive_test.gd` | 15 | 431 | Godot MapView/TerrainView/AliveLayer shader & Control test; superseded by v2 wave2_map_shell.spec.ts, wave7_map_parity.test.ts, wave13_7a_*.test.ts and wave14_7a_map.test.ts. |
| 99 | `unit/ui/ui_map_atmosphere_vfx_test.gd` | 11 | 740 | Godot MapView/TerrainView/AliveLayer shader & Control test; superseded by v2 wave2_map_shell.spec.ts, wave7_map_parity.test.ts, wave13_7a_*.test.ts and wave14_7a_map.test.ts. |
| 100 | `unit/ui/ui_map_context_menu_test.gd` | 8 | 727 | Godot MapView/TerrainView/AliveLayer shader & Control test; superseded by v2 wave2_map_shell.spec.ts, wave7_map_parity.test.ts, wave13_7a_*.test.ts and wave14_7a_map.test.ts. |
| 101 | `unit/ui/ui_map_lenses_and_seclusion_test.gd` | 12 | 660 | Godot MapView/TerrainView/AliveLayer shader & Control test; superseded by v2 wave2_map_shell.spec.ts, wave7_map_parity.test.ts, wave13_7a_*.test.ts and wave14_7a_map.test.ts. |
| 102 | `unit/ui/ui_map_lenses_and_turn_wiring_test.gd` | 6 | 728 | Godot MapView/TerrainView/AliveLayer shader & Control test; superseded by v2 wave2_map_shell.spec.ts, wave7_map_parity.test.ts, wave13_7a_*.test.ts and wave14_7a_map.test.ts. |
| 103 | `unit/ui/ui_map_zoom_test.gd` | 47 | 1852 | Godot MapView/TerrainView/AliveLayer shader & Control test; superseded by v2 wave2_map_shell.spec.ts, wave7_map_parity.test.ts, wave13_7a_*.test.ts and wave14_7a_map.test.ts. |
| 104 | `unit/ui/ui_motion_test.gd` | 9 | 116 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 105 | `unit/ui/ui_no_builtin_tooltips_test.gd` | 2 | 118 | Godot TooltipLayer/TooltipChain Control test; superseded by v2 apps/web/scripts/test-tooltip-units.mjs and wave13_8a_portals_alerts_tooltip.test.ts. |
| 106 | `unit/ui/ui_non_combat_vfx_test.gd` | 12 | 827 | Godot FightScreen/VFX CanvasItem/shader UI test; superseded by v2 wave3_fight.spec.ts, wave7_fight_vfx.test.ts, wave13_7b_fight_safety.test.ts and wave14_7b_vfx_audio.test.ts. |
| 107 | `unit/ui/ui_outliner_test.gd` | 10 | 153 | Godot WindowHost/TurnController/GameMenu/Outliner Control test; superseded by v2 apps/web/scripts/test-shell-units.mjs, wave13_8a_*.test.ts, wave14_8a_shell_overlays.test.ts and test-desktop-persistence.mjs. |
| 108 | `unit/ui/ui_perk_picker_and_fate_test.gd` | 5 | 480 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 109 | `unit/ui/ui_placeholder_art_test.gd` | 3 | 26 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 110 | `unit/ui/ui_places_panel_test.gd` | 10 | 459 | Godot MapView/TerrainView/AliveLayer shader & Control test; superseded by v2 wave2_map_shell.spec.ts, wave7_map_parity.test.ts, wave13_7a_*.test.ts and wave14_7a_map.test.ts. |
| 111 | `unit/ui/ui_portraits_test.gd` | 6 | 210 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 112 | `unit/ui/ui_province_panel_test.gd` | 25 | 652 | Godot MapView/TerrainView/AliveLayer shader & Control test; superseded by v2 wave2_map_shell.spec.ts, wave7_map_parity.test.ts, wave13_7a_*.test.ts and wave14_7a_map.test.ts. |
| 113 | `unit/ui/ui_quests_news_event_test.gd` | 5 | 296 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 114 | `unit/ui/ui_rankings_window_test.gd` | 21 | 792 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 115 | `unit/ui/ui_refining_window_test.gd` | 8 | 780 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 116 | `unit/ui/ui_relationships_window_test.gd` | 9 | 132 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 117 | `unit/ui/ui_rosewood_theme_test.gd` | 8 | 167 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 118 | `unit/ui/ui_scale_rule_test.gd` | 8 | 206 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 119 | `unit/ui/ui_sect_window_test.gd` | 15 | 396 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 120 | `unit/ui/ui_symbols_test.gd` | 10 | 331 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 121 | `unit/ui/ui_talisman_screen_test.gd` | 5 | 285 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 122 | `unit/ui/ui_talisman_touchpoints_test.gd` | 9 | 600 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 123 | `unit/ui/ui_text_panel_test.gd` | 17 | 949 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 124 | `unit/ui/ui_title_screen_and_settings_test.gd` | 5 | 492 | Godot WindowHost/TurnController/GameMenu/Outliner Control test; superseded by v2 apps/web/scripts/test-shell-units.mjs, wave13_8a_*.test.ts, wave14_8a_shell_overlays.test.ts and test-desktop-persistence.mjs. |
| 125 | `unit/ui/ui_tooltip_chain_test.gd` | 21 | 234 | Godot TooltipLayer/TooltipChain Control test; superseded by v2 apps/web/scripts/test-tooltip-units.mjs and wave13_8a_portals_alerts_tooltip.test.ts. |
| 126 | `unit/ui/ui_tooltip_layer_test.gd` | 21 | 875 | Godot TooltipLayer/TooltipChain Control test; superseded by v2 apps/web/scripts/test-tooltip-units.mjs and wave13_8a_portals_alerts_tooltip.test.ts. |
| 127 | `unit/ui/ui_trade_goods_views_test.gd` | 8 | 688 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 128 | `unit/ui/ui_turn_controller_test.gd` | 16 | 353 | Godot WindowHost/TurnController/GameMenu/Outliner Control test; superseded by v2 apps/web/scripts/test-shell-units.mjs, wave13_8a_*.test.ts, wave14_8a_shell_overlays.test.ts and test-desktop-persistence.mjs. |
| 129 | `unit/ui/ui_way_icons_and_primitives_test.gd` | 9 | 362 | Godot DaoDoCanvas/SideTreeView/WayGraphView UI test; superseded by v2 wave3_dao_do.spec.ts, wave13_7b_glsl_dao_fx.test.ts and wave13_8b_daodo_*.test.ts. |
| 130 | `unit/ui/ui_wiki_test.gd` | 9 | 147 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 131 | `unit/ui/ui_window_host_test.gd` | 18 | 411 | Godot WindowHost/TurnController/GameMenu/Outliner Control test; superseded by v2 apps/web/scripts/test-shell-units.mjs, wave13_8a_*.test.ts, wave14_8a_shell_overlays.test.ts and test-desktop-persistence.mjs. |
| 132 | `unit/ui/ui_world_sect_and_social_test.gd` | 10 | 756 | Godot scene-tree/Control window/theme/layout UI test; superseded by v2 Playwright E2E (wave3_windows/wave4_windows_2a/wave4_windows_2b/wave5_l6_matrix.spec.ts) and Node wave13/14_8b/8c tests. |
| 133 | `unit/ui/zh_cn_locale_switch_test.gd` | 7 | 504 | Godot UI locale-switch / formatting Control test; superseded by v2 wave5_l6_matrix.spec.ts, apps/web/scripts/test-l10n-audio-units.mjs and wave13_8a_l10n_client.test.ts. |
| 134 | `unit/world/native_dao_do_tree_parity_test.gd` | 5 | 664 | Godot C++17 NativeDaoDoTree GDExtension vs GDScript adapter parity and microbench; v2 has one pure-Rust DaoDoTree. |
| 135 | `unit/world/npc_agency_native_parity_test.gd` | 11 | 1610 | Godot C++17 world_core NPC agency/travel vs GDScript adapter parity; v2 has one pure-Rust sim-story::agency validated by step_replay_oracle.rs and story_engine_events.rs. |
| 136 | `unit/world/observer_throughput_cache_test.gd` | 7 | 339 | Godot FighterCompiler profile cache and GDScript stride4 cache eviction; Godot-only caching layer. |
| 137 | `unit/world/s8_fast_cache_parity_test.gd` | 10 | 815 | Godot S8FastCache / WorldPruningIndex weakref and in-place GDScript dict invalidation cache; Godot-only caching layer. |
| 138 | `unit/world/world_core_bounds_and_safety_test.gd` | 7 | 773 | Godot C++17 world_core GDExtension buffer bounds and GDExtension weakref safety; Godot-only FFI layer. |
| 139 | `unit/world/world_core_native_parity_test.gd` | 7 | 1647 | Godot C++17 world_core GDExtension vs GDScript adapter parity; v2 has one pure-Rust sim-world validated by step_replay_oracle.rs. |
| 140 | `unit/world/world_db_encapsulation_and_peek_test.gd` | 5 | 403 | Godot static grep for external WorldDB._* private accesses across src/ and SoA cache purity; enforced by Rust visibility. |
| 141 | `unit/world/world_db_soa_test.gd` | 8 | 682 | Godot GDScript WorldDB PackedInt32Array SoA mirror and deferred age writeback cache; v2 uses typed Rust WorldDb tables. |

## 4. Recommended Wave 15 Execution Sequence (Zero-Conflict Parallel Lanes)

1. **Stage W15-A (Content & Data Gates — Parallel across `sim-data`, `sim-rules`, `sim-combat`, `sim-story`):**
   - Lane A1 (`sim-data`): `M01`, `M02`, `M03` (88-JSON cross-refs, 1,694 provenance lore IDs, 106 Tier-2 overlays, continent/route/sect lint).
   - Lane A2 (`sim-story`): `M14`, `M15` (`validate_library` + full `EventDataValidator` over 342 stories / 1,112 events / 915 hooks / 224 pulses + `visible_when_locked` contract).
   - Lane A3 (`sim-combat`): `M08`, `M09` (Tribulation AC-TK-68..79 lint, 4-wave Lv110 Ascension, carryover/endings, log-on/off bit-identity & BUG-0008..0052 compiler traps).
   - Lane A4 (`sim-rules`): `M04`, `M07` (Đạo Đồ v5 full reachability + 863 masteries + 301-way lint + out-of-fight tree effects; ProseComposer EN/VI corpus parity/entropy + 12-row address register).
2. **Stage W15-B (Pure-Rule Math, Economy & Emergent Sim — Parallel across `sim-rules`, `sim-world`, `sim-story`, `sim-state`):**
   - Lane B1 (`sim-rules`): `M05`, `M06` (Linh Căn birth/land/road-purity/change, Traits v2, C1 soft-knee; Refining/Talisman Formula J anti-arbitrage, 50k conservation, Herb Formula B).
   - Lane B2 (`sim-world`): `M10`, `M11`, `M12`, `M13` (Provinces F1-F6/population/shocks/land_qi; 100k market anti-arbitrage + Pavilion vault; Compact Keeper/inheritance/10 GP perks; BuildPreflightAnalyzer 9 clock rules).
   - Lane B3 (`sim-story`): `M16`, `M17` (CastLife `court_03` + `border_clash`/`trade_partnership` + 10 Di Nguyện fallbacks; shipped quest lint + romance gates + Cycles 4-12 sim coherence).
   - Lane B4 (`sim-state`): `M21` (`WorldDb` randomized secondary-index property test, cyclic containment, lossless dead-stub compaction).
3. **Stage W15-C (Session Meta-Progression, Observer Invariance & Hardening — `sim-session`):**
   - Lane C1 (`sim-session`): `M18`, `M19`, `M20` (Achievements 13 evaluators + One Life `death_reloaded` + Codex/Karma/64-season Rebirth; Observer twin-world `sim_projection_hash` invariance + Continue succession escrow; Time/Turn `Cap #8` proration + `plant_plan`/`retreat_until_ripe` + WorldGen 1,748-cast/history + BUG-0004..0051).

> **Implementation Note on Real-Data Lints:** Any real-data failure exposed by `M01`-`M03`, `M04`, `M07`, `M08`, `M14`, or `M17` against `assets/data/**` indicates either a missing v2 ingestion field/validator or a genuine historical content drift since the oracle snapshot — triage every failing assertion before relaxing any bound.
