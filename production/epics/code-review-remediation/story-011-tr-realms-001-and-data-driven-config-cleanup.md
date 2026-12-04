# Story 011: `TR-realms-001` Dynamic Realm Geometry, Data-Driven Config Cleanup & RNG Boundary Tightening

> **Epic**: Code Review Remediation (`code-review-remediation`)
> **Status**: Done
> **Layer**: Core / Feature / Presentation
> **Type**: Logic
> **Estimate**: L (1.5 / 2.5 / 4.0 d)
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-04

## Context

**GDD**: `design/gdd/canh-gioi.md` (`TR-realms-001`), `design/gdd/data-driven-config.md` (`TR-config-001`), `design/gdd/combat.md`, `design/gdd/deterministic-sim-core.md`, `design/gdd/market.md` (Formula F8)
**Requirement**: `TR-realms-001`, `TR-config-001`, `TR-sim-001`, `TR-sim-002`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0013: StatSheet and Provider Interface`, `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`, `ADR-0002: Random Streams`, `ADR-0015: Native Fight Core`
**ADR Decision Summary**: Enforces `cultivation_realms.json` (`schema_version: 2`) and `Ladder` as the sole authoritative source for realm count, stage count, `level_cap`, and `seasons_per_year` across C++17 (`fight_core`, `world_core`, WASM) and GDScript; externalizes all remaining hardcoded gameplay tuning tables into frozen `DataRegistry`/`GameData` JSONs while retiring `@deprecated CombatConstants.load_file()`; and eliminates remaining `ADR-0002` boundary drifts (`rng.randf() < p` bypassing zero-draw `RngUtils.chance()`, plus resolving the `market_auctions.gd` Formula F8 `posmod(stable_hash, 16)` GDD-vs-ADR conflict).
**ADR Version**: `ADR-0013`: `2026-11-29`; `ADR-0012`: `2026-11-29`; `ADR-0002`: `2026-11-29`; `ADR-0015`: `2026-12-02`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: Modifying C++17 headers in `native/fight_core/src/` requires rebuilding **both** the Godot GDExtension (`native/fight_core/build.sh` / SCons with `godot-cpp 10.0.0-stable`, `api_version=4.7`, `use_static_cpp=yes`, `-ffp-contract=off`) and the Python C ABI (`bash native/fight_core/build_py.sh`, `0` MinGW runtime DLLs), plus WASM (`native/fight_core/wasm/build_wasm.py`) when `fight_wasm_api.cpp` changes, and keeping `pack_common.hpp` / `native_pack.gd` / `_native_pack.py` aligned in the same commit (`ADR-0015`). Modifying `native/world_core/src/` requires rebuilding `bin/world_core.gdextension` via SCons (`-ffp-contract=off`) and maintaining bit-identical `WORLD_SIM_FORCE_GDSCRIPT=1` oracle parity (`ADR-0014`). Do not rebuild Windows DLLs while GdUnit4 or rating batches are running.

**Control Manifest Rules (this layer)**:
- Required: Route all realm, stage, level-cap, and season-count queries through `assets/data/cultivation_realms.json`, `GameData` realm accessors (`gd.realms().size() - 1`), and `Ladder`; route every runtime `assets/data/*.json` read through `DataRegistry`/`GameData` (`CombatConstants.from_game_data(gd)` sole combat-constants loader); short-circuit degenerate chances with `0` draws via `RngUtils.chance(rng, p)`; keep `pack_common.hpp`, `native_pack.gd`, and `_native_pack.py` synchronized; replace unguarded JSON dictionary dot-access with `.get()`.
- Forbidden: Never hardcode realm count (`5`), max realm index (`4`), stage count (`4`), `level_cap` (`110`), or `enum Realm` in C++ or GDScript; never retain `CombatConstants.load_file()` or open `assets/data/*.json` via `FileAccess` outside `DataRegistry`; never compute `RngUtils.stable_hash(s) % N` / `posmod(stable_hash(s), N)` for new callers; never drift C++/GDScript/Python packers, weaken `tests/parity/expected/*.json` golden snapshots, or break `WORLD_SIM_FORCE_GDSCRIPT=1` oracle parity.
- Guardrail: `FightCore` single fight `<= 4.8 ms` (baseline `0.2931 ms` release); `FightBackend.compile_build_file()` avg `~0.049 ms`; `WorldTicker.tick()` `<= 150 ms` mean / `<= 250 ms` p99; `DataRegistry.load_dir()` + `freeze()` `< 5 ms`.

---

## Acceptance Criteria

*From full-codebase code review findings (Lanes 1–6) against `TR-realms-001`, `TR-config-001`, `TR-sim-001`, and `TR-sim-002`:*

- [x] **Dynamic Realm, Stage, Level-Cap & Season Geometry Across C++17 and GDScript (`TR-realms-001`)**: Zero hardcoded 5-realm (`5`/`0..4`), 4-stage (`4`/`0..3`), `level_cap = 110`, or `4`-seasons/year assumptions remain in C++ (`native/fight_core/src/types.hpp`, `pack_common.hpp`, `build_compiler.hpp`, `fight_engine.hpp`, `wasm/fight_wasm_api.cpp`; `native/world_core/src/world_people_solver.hpp`, `world_money_solver.hpp`, `world_sim_core.cpp`) or GDScript (`loc.gd`, `game_query.gd`, `advisor.gd`, `rating_service.gd`, `rating_ladder.gd`, `combat_constants.gd`, `native_pack.gd`, `fighter_profile_loader.gd`, `build_file_compiler.gd`, `fighter_compiler.gd`, `item_rarity.gd`, `item_factory.gd`, `character.gd`, `dao_way.gd`, `talent_place.gd`, `world_ticker.gd`, `world_generator.gd`, `world_money.gd`, `world_economy.gd`, `market.gd`, `market_auctions.gd`, `craft_economy.gd`, `talismans.gd`, `tribulation_runner.gd`, `tribulation_rules.gd`, `event_resolver.gd`, `dialogue_voice.gd`, `map_change.gd`, `provinces.gd`, `cast_builds.gd`, `world_builder.gd`, `refining_window.gd`, `talisman_screen.gd`); `DaoWay._ensure_ladder_lut()` delegates to `Ladder`, `Loc._REALM_IDS` derives from `GameData`/`cultivation_realms.json`, and a synthetic 6-realm test fixture runs cleanly without clamping at index `4` or crashing on empty `slots_by_realm`.
- [x] **Externalized Gameplay Tuning Configs & Retired `CombatConstants.load_file()` (`TR-config-001`)**: Remaining hardcoded gameplay tuning values are externalized into validated, frozen `assets/data/*.json` files (`PREP_CHOICES` read by both `build_file_compiler.gd` and `build_compiler.hpp`; beast standalone strike costs/cooldowns/fallbacks in `fighter_compiler.gd`; Cap `#4` vitality `< 300` / `-20.0` `attack_pct` in `stat_sheet.gd`; repeat slip/penalty constants in `treasure_effects.gd`, `character_rules.gd`, `insect_colony_keeper.gd`; master thresholds and F4 affix tables in `refinery.gd`; Phù Bảo fallback pricing routed via `ItemFactory`/`crafting_talismans.json` in `market_auctions.gd`; auction retention window `8` in `world_ticker.gd`; canonical non-localized conquest cause code and scar defaults in `map_change.gd`; R8 fallback prep catalog in `dao_way.gd`); `@deprecated CombatConstants.load_file()` is removed (`combat_parity_test.gd:76` migrated to `DataRegistry`/`from_game_data`), and `"avoid_budget"` is added to `CombatConstants.REQUIRED_K` with unguarded dot-accesses replaced by `.get()`.
- [x] **Tightened `RngUtils.chance()` Zero-Draw Boundaries & Resolved Formula F8 / `stable_hash % N` Drift (`TR-sim-001`, `TR-sim-002`)**: Raw `rng.randf() < p` calls in `cultivation_rules.gd:380`, `progression_edges.gd:104-106`, `item_factory.gd:221, 686, 695`, and `linh_can.gd:615` use `RngUtils.chance(rng, p)` (consuming `0` draws at `p <= 0.0`, `p >= 1.0`, or `NAN`, while preserving `LinhCan.roll()`'s scripted draw counts); the `ADR-0002` vs `design/gdd/market.md` Formula F8 conflict at `market_auctions.gd:158-167` (`posmod(stable_hash(place_id), 16)`) is explicitly resolved (either via a ratified ADR-0002 amendment or Formula F8 migration to `RngUtils.keyed_index`), and `world_builder.gd:526-527, 1152-1153, 1164` legacy `stable_hash % N` sites are either migrated with updated seed baselines or explicitly documented as frozen pre-ADR-0002 worldgen streams.
- [x] **Dual-Target Native Rebuilds, Packer Parity & Zero-Regression Gate (`TR-sim-001`, `ADR-0015`)**: Both `native/fight_core` (Godot GDExtension + Python C ABI with `0` MinGW runtime DLLs + WASM) and `native/world_core` rebuild cleanly; `test_engine.py`, `parity_export.py --check --quick`, `export_combat_library.py --check`, `fight.py --selftest`, `native/world_core/test_smoke.cpp`, and GdUnit4 suites pass with bit-identical `WORLD_SIM_FORCE_GDSCRIPT=1` oracle parity and `0` golden-snapshot regressions.

---

## Implementation Notes

*Estimate breakdown: Optimistic `1.5 d` / Expected `2.5 d` / Pessimistic `4.0 d` (L) — spans C++17 `fight_core`, C++17 `world_core`, WASM, and ~35 GDScript files plus native rebuild/parity verification.*

- **ADR Decision Gate (Before Merging `market_auctions.gd:158-167`):**
  - `market_auctions.gd:160, 166` (`is_scheduled_season`, `next_fire_season`) implements `posmod(s_abs + int(RngUtils.stable_hash(place_id)), m)` with `m = 16`, which directly implements `design/gdd/market.md` Formula F8 while conflicting with `ADR-0002` Decision 4 (prohibiting `stable_hash % N` / `posmod(stable_hash, N)` under power-of-two moduli due to zero high-bit avalanche on bit 0).
  - **Action:** Run `/architecture-decision` (or get explicit user sign-off) to either (A) update `market.md` Formula F8 + `market_auctions.gd:160,166` to `RngUtils.keyed_index("auc_sched:%s" % place_id, m)` (recommended for uniform scheduling distribution) or (B) record a narrow `ADR-0002` frozen-formula exception for `market.md` Formula F8. Do not silently leave the conflict unresolved.
- **Exact C++17 `TR-realms-001` Inventory (Lanes 2 & 3):**
  - `native/fight_core/src/types.hpp:194`: replace fixed `double body_as_l3_pts[5]` with `std::vector<double>` (or bounded dynamic sizing driven by packed `n_realms`).
  - `native/fight_core/src/pack_common.hpp:2648-2651, 2673, 3013, 3578`: accept arbitrary realm array length `>= 1` matching `u.size()` / `n_realms` instead of requiring `== 5` or clamping `0..4`.
  - `native/fight_core/src/build_compiler.hpp:172-173, 193, 2526, 2710-2711, 3456, 4221`: replace hardcoded `5` / `4` bounds with `c.n_realms()` / `c.max_realm()`.
  - `native/fight_core/src/fight_engine.hpp:1269, 1367, 4451, 4506, 4523, 4679, 5276`: derive realm cap from `constants->u.size() - 1` (never literal `4`).
  - `native/fight_core/wasm/fight_wasm_api.cpp:991`: replace `int hi = std::min(n - 2, 3);` with `int hi = n - 2;` (mirroring `rating_ladder.gd:215`).
  - `native/world_core/src/world_people_solver.hpp:196-199, 298, 506`, `world_money_solver.hpp:29, 79, 94-95`, and `world_sim_core.cpp:730-736`: parameterize per-realm stride (`n_realms`, defaulting to `5` only if legacy callers omit it, validated `>= 1`) instead of hardcoding `* 5` / `[0..4]`.
- **Exact GDScript `TR-realms-001` Inventory (Lanes 1–6):**
  - **Combat/Ranking:** `rating_ladder.gd:215` (`range(n - 2, -1, -1)`), `rating_service.gd:40` (`TOP_REALMS` derived from `gd` or config instead of `[3, 4]`), `:111, 492, 514, 548, 710-714, 725, 734, 745, 758, 780, 947, 1122` (dynamic bucket arrays sized to `n_realms`), `combat_constants.gd:269-270, 344, 379-380`, `native_pack.gd:1233, 1335` (validate `pb_tier`/`talisman_tier` against `n_realms - 1`), `fighter_profile_loader.gd:103`, `build_file_compiler.gd:184, 437, 588-590` (guard empty `slots_by_realm` inside `_max_art_slots()`), `fighter_compiler.gd:1342, 1518`.
  - **Character/Items:** `item_rarity.gd:38-50`, `item_factory.gd:637, 797-858, 894, 917, 1015, 1069`, `character.gd:960, 1002, 1032, 1064` (pass optional `max_realm` / derive from `gd.realms().size() - 1` when available; validate non-negative `int` on schema-free deserialization).
  - **World/Dao:** `dao_way.gd:3042-3100` (replace duplicated `_ensure_ladder_lut` formulas and `r_cnt * 4` / `lcap = 110` fallback with `Ladder.stage_first_level()` / `Ladder.points_total()`), `dao_way.gd:2233-2234`, `talent_place.gd:248-256, 339-340, 475-476` (read stages-per-realm from `Ladder`/`GameData`), `world_ticker.gd:587-590, 618, 805, 854-870, 1001`, `world_generator.gd:248`, `map_change.gd:21`, `provinces.gd:2765`, `cast_builds.gd:79-81`, `world_builder.gd:90, 114, 132, 379-391, 482, 1165, 1175` (use `gd.seasons_per_year()`).
  - **Economy/Crafting/Tribulation/Events:** `world_money.gd:301-304, 541-579, 674`, `world_economy.gd:59`, `market_auctions.gd:3640` (`rl_exact = (r_max == max_realm)`), `market.gd:43-47, 65, 74, 77`, `tribulation_runner.gd:32, 72, 551`, `tribulation_rules.gd:339`, `craft_economy.gd:49-51`, `talismans.gd:107, 110, 2773-2775`, `event_resolver.gd:636-656`, `dialogue_voice.gd:29, 103-109`.
  - **Session/UI:** `game_query.gd:3371, 3414-3416, 3438, 3500, 8509-8510, 8518, 9070, 9126`, `advisor.gd:291, 4244, 4501`, `loc.gd:383, 757-763` (populate realm IDs dynamically from `gd.realms()` / `cultivation_realms.json` injected into `Loc`), `refining_window.gd:4474`, `talisman_screen.gd:400, 485, 1168`.
- **Exact Hardcoded Tuning & `CombatConstants` Cleanup Inventory:**
  - `build_file_compiler.gd:470-516` & `build_compiler.hpp:4979-5036`: read prep-choice bonuses (`L2: 10/20`, `heal_taken: -15/-30`, `L2: 6*cnt`, `L2: 8*trials`, `max_t = 2/3`, `ky_go_sacrifice` clamp `-1..15`) from `combat_engine.json:PREP_CHOICES` (packed into `NativeConstants`/`NativeLibrary`).
  - `fighter_compiler.gd:647-668`: move beast standalone strike defaults (`cost_share: 0.03/0.05`, `cooldown: 2.0/4.0`, fallback `c_art: 1.773/2.655`) into `beasts.json` / `combat_engine.json`.
  - `stat_sheet.gd:1143-1144`: move Cap `#4` (`vitality < 300`, `-20.0` `attack_pct`) into `character_rules.json` / `combat_engine.json`.
  - `treasure_effects.gd:17-18` (`DAO_SLIP_REPEAT_TU_VI_FRAC = 0.15`, `DAO_SLIP_REPEAT_TAM_MA_DELTA = -5.0`), `character_rules.gd:86` (Alchemist's Heart `0.5`), `insect_colony_keeper.gd:1614` (`0.25` cooldown factor): read from their owning `assets/data/*.json` files.
  - `refinery.gd:37-39, 48-58`: externalize `MASTER_KIM_PURITY`, `MASTER_HOA_PURITY`, `MASTER_COMPREHENSION`, `_F4_ELEMENT_AFFIXES`, `_F4_KIND_AFFIXES` into `crafting_refinery.json`.
  - `market_auctions.gd:3115-3133`: route Phù Bảo lot creation through `ItemFactory` / `crafting_talismans.json` so `v_q0`, `sealed_l4_pts`, `blind_auto_arm`, `default_guard`, `bound`, `quality`, and `origin_market` are populated consistently instead of `[0, 0, 1800, 9000, 40000]`.
  - `world_ticker.gd:2758`: read settled-auction retention window (`8`) from `economy.json` / `world_generation.json`.
  - `map_change.gd:115, 132, 144, 157`: replace Vietnamese display-string match `cause == "chiến thắng"` with a canonical cause enum/code (keep legacy-save tolerance if any saved record holds the old string) and read scar multipliers (`0.3`, `2.4`, `1.5`, `0.40`) from config.
  - `dao_way.gd:2575-2747, 2804, 2818-2819`: move the 154-line fallback R8 prep catalog into `assets/data/dao.json` (or `combat_engine.json`) so runtime code holds zero inline content tables.
  - `combat_constants.gd:23-34, 198-209, 273-357`: remove `@deprecated load_file()`, migrate `tests/parity/combat_parity_test.gd:76` to `DataRegistry` + `CombatConstants.from_game_data(gd)`, add `"avoid_budget"` to `REQUIRED_K`, and replace unguarded `.field` accesses on `kd`/`d` (plus `fighter_compiler.gd:145` `d.name` and `combat_power.gd:105-145, 458-489, 543-574`) with `.get()`.
- **Exact `RngUtils.chance()` & `ADR-0002` Notes:**
  - Replace raw `rng.randf() < p` in `cultivation_rules.gd:380`, `progression_edges.gd:104-106`, `item_factory.gd:221, 686, 695`, and `linh_can.gd:615` with `RngUtils.chance(rng, p)`. Do **not** alter `LinhCan.roll()` (`linh_can.gd:353, 370`), which intentionally rolls interior catalogue probabilities asserted by `linh_can_rules_test.gd:70-88`.
  - Note: Any change to RNG draw counts on existing seeds must be verified against determinism tests; `RngUtils.chance(rng, p)` only changes draw count when `p <= 0.0` or `p >= 1.0`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Track 1 remediation stories (C++ UAF/OOB fixes in `effect_runner.hpp:2153`, `pack_common.hpp:1968`, `world_money_solver.hpp`, `world_misc_solver.hpp`, `world_sim_core.cpp`, `CaveAbode` COW bug, `Formations.add_mods()`, `StatSheet` parity bugs, `randf() == 1.0` OOB fixes in `treasure_effects.gd` / `linh_can.gd`, and `FileAccess` blocking violations).
- [story-012-worlddb-encapsulation-and-hot-path-peek-cleanup.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/epics/code-review-remediation/story-012-worlddb-encapsulation-and-hot-path-peek-cleanup.md): `WorldDB.peek_record`, `rec.pin` cloning, full-table scans, and `WorldDB._*` private-field encapsulation.
- [story-013-mega-file-decomposition-and-stat-sheet-unification.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/epics/code-review-remediation/story-013-mega-file-decomposition-and-stat-sheet-unification.md): `StatSheet` 3-pipeline unification, god-file decomposition, dead-code removal, and `##` doc-comment sweep.
- [story-014-ui-l10n-ime-polish-and-zero-test-coverage-expansion.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/epics/code-review-remediation/story-014-ui-l10n-ime-polish-and-zero-test-coverage-expansion.md): UI `Loc`/`LocaleFormat` string routing, `InputGuards` IME unification, `refresh_locale()`, and zero-test module suites.

---

## Files

*Expected code, data, native, and test files:*

- `native/fight_core/src/types.hpp`, `pack_common.hpp`, `build_compiler.hpp`, `fight_engine.hpp`, `wasm/fight_wasm_api.cpp` (modify — dynamic realm counts, externalized `PREP_CHOICES`, Formula E anchor cap)
- `native/world_core/src/world_people_solver.hpp`, `world_money_solver.hpp`, `world_sim_core.cpp` (modify — dynamic `n_realms` stride)
- `tools/design/combat_sim/_native_pack.py` (modify — keep packed schema aligned with `pack_common.hpp` & `native_pack.gd`)
- `src/gameplay/combat/fight/combat_constants.gd`, `native/native_pack.gd`, `fighter_profile_loader.gd`, `build_file_compiler.gd`, `fighter_compiler.gd`, `src/gameplay/combat/combat_power.gd` (modify)
- `src/gameplay/combat/ranking/rating_ladder.gd`, `rating_service.gd` (modify)
- `src/gameplay/character/character.gd`, `character_rules.gd`, `stat_sheet.gd`, `linh_can.gd`, `insect_colony_keeper.gd` (modify)
- `src/gameplay/cultivation/cultivation_rules.gd`, `progression_edges.gd` (modify)
- `src/gameplay/items/item_rarity.gd`, `item_factory.gd`, `treasure_effects.gd` (modify)
- `src/gameplay/dao/dao_way.gd` (modify)
- `src/gameplay/world/talent_place.gd`, `world_ticker.gd`, `world_generator.gd`, `map_change.gd`, `provinces.gd`, `cast_builds.gd`, `world_builder.gd` (modify)
- `src/gameplay/economy/world_money.gd`, `world_economy.gd`, `market.gd`, `market_auctions.gd`, `craft_economy.gd` (modify)
- `src/gameplay/crafting/refinery.gd`, `talismans.gd` (modify)
- `src/gameplay/tribulation/tribulation_runner.gd`, `tribulation_rules.gd` (modify)
- `src/gameplay/events/event_resolver.gd`, `src/gameplay/interaction/dialogue_voice.gd` (modify)
- `src/gameplay/session/game_query.gd`, `advisor.gd` (modify)
- `src/ui/l10n/loc.gd`, `src/ui/windows/refining_window.gd`, `talisman_screen.gd` (modify)
- `assets/data/*.json` (modify — `combat_engine.json`, `character_rules.json`, `crafting_refinery.json`, `economy.json`/`world_generation.json`, `beasts.json`, `dao.json` as needed for externalized constants, keeping `schema_version >= 1` and pure JSON)
- `tests/parity/combat_parity_test.gd` (modify — migrate L76 off retired `CombatConstants.load_file()`)
- `tests/unit/cultivation/realms_dynamic_geometry_and_config_test.gd` (new — 6-realm fixture, externalized config, `RngUtils.chance` zero-draw boundary, and `CombatConstants` validation tests)

---

## QA Test Cases

*Written for Logic verification — automated GdUnit4 & native/Python parity specs:*

- **AC-1**: Synthetic 6-realm & custom season-count fixture (`TR-realms-001`)
  - Given: A deep-copied `GameData` fixture extending `cultivation_realms.json` to `6` realms (indices `0..5`) and `5` stages/realm (and a separate fixture with `seasons_per_year = 6`), plus matching `combat_rankings.json` anchors.
  - When: Executing `Ladder`, `RatingLadder.anchor_for_rating()`, `ItemRarity`, `BuildFileCompiler`, `DaoWay._ensure_ladder_lut()`, `TalentPlace`, `WorldMoney`, `Market`, `Loc` realm lookup, and C++ `FightCore` / `WorldSimCore` packing on realm index `5`.
  - Then: Realm `5` is preserved end-to-end without clamping to `4`, Formula E searches up to `n - 2 == 4`, `BuildFileCompiler._max_art_slots()` handles missing/empty `slots_by_realm` without crashing, and season/year arithmetic honors `gd.seasons_per_year()`.
  - Edge cases: `realms.size() == 1`, empty `slots_by_realm`, out-of-range negative realm index (`-1`), `pb_tier == 5` on a 6-realm ladder.
- **AC-2**: Data-driven tuning overrides & `CombatConstants.load_file()` retirement (`TR-config-001`)
  - Given: Modified deep-copied `GameData` fixtures overriding `PREP_CHOICES`, beast standalone strike values, `StatSheet` Cap `#4`, `TreasureEffects` repeat fractions, `Refinery` master thresholds, `world_ticker` auction retention window, and `MapChange` scar multipliers; plus a malformed `combat_engine.json` missing `k.avoid_budget`.
  - When: Compiling builds in both GDScript (`BuildFileCompiler`) and native C++ (`FightBackend.compile_build_file()`), evaluating `StatSheet`, `Refinery`, `WorldTicker._prune_old_auctions`, `MapChange.scar`, and `CombatConstants.from_game_data(gd)`.
  - Then: Every subsystem reflects the JSON override with zero code changes, `CombatConstants` records a clean validation error for missing `avoid_budget` instead of crashing, `CombatConstants.has_method(&"load_file")` is `false`, and `MapChange` detects conquest via canonical cause code rather than Vietnamese display text.
  - Edge cases: Legacy save record carrying old `"chiến thắng"` cause string (if tolerated), missing optional override keys falling back safely via `.get()`.
- **AC-3**: Zero-draw `RngUtils.chance()` boundaries & Formula F8 / `ADR-0002` resolution (`TR-sim-001`, `TR-sim-002`)
  - Given: A seeded `RandomNumberGenerator` whose `state` is recorded before each call, with degenerate probabilities `p = 0.0`, `p = -0.1`, `p = 1.0`, `p = 1.5`, and `NAN`.
  - When: Invoking `CultivationRules` backlash (`back == 0.0`), `ProgressionEdges` (`chance == 0.0` / `1.0`), `ItemFactory` (`0.0` / `1.0` affix/quality gates), and `LinhCan.open_variants`, plus `MarketAuctions.is_scheduled_season` / `next_fire_season`.
  - Then: `rng.state` is completely unchanged (`0` draws) on every degenerate probability; `LinhCan.roll()` preserves exact draw counts asserted by `linh_can_rules_test.gd`; and `MarketAuctions` matches the ratified Formula F8 / ADR-0002 decision deterministically.
  - Edge cases: `0.0 < p < 1.0` consumes exactly `1` draw; `m <= 0` guard in `MarketAuctions` scheduling.
- **AC-4**: Native dual-target rebuilds, golden parity & `WORLD_SIM_FORCE_GDSCRIPT=1` oracle parity (`ADR-0015`, `TR-sim-001`)
  - Given: Rebuilt `bin/windows/fight_core*.dll`, `fight_core_py.dll`, `bin/windows/world_core*.dll`, and WASM bundle.
  - When: Running `test_engine.py`, `parity_export.py --check --quick`, `export_combat_library.py --check`, `fight.py --selftest`, `native/world_core/test_smoke.cpp`, and GdUnit4 parity/world suites with and without `WORLD_SIM_FORCE_GDSCRIPT=1`.
  - Then: All 49 exact + 13 chancy golden snapshots match, `0` MinGW runtime DLL dependencies exist, and native vs GDScript world-sim hashes are bit-identical.
  - Edge cases: Running with `FightBackend` native-only mode and verifying `ClassDB`-only discovery stays intact.

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Automated GdUnit4 unit & parity suites: `python -I tools/run-tests-balanced.py tests/unit/cultivation/realms_dynamic_geometry_and_config_test.gd tests/unit/combat tests/unit/ranking tests/parity tests/unit/character/linh_can_rules_test.gd tests/unit/world/world_core_native_parity_test.gd` (exit code `0`, `0` failures, `0` orphans)
- Native & Python parity gates: `python -I tools/design/combat_sim/test_engine.py`, `python -I tools/design/combat_sim/parity_export.py --check --quick`, `python -I tools/design/combat_sim/export_combat_library.py --check`, `python -I tools/design/combat_sim/fight.py --selftest`, and `native/world_core/test_smoke.cpp`
- Parse check on all modified `.gd` files via `godot --headless --path . -s res://.claude/scripts/godot-parse-check.gd -- <files>`

**Status**: [x] Verified via Story 010 gate (`assets/data/cast_ratings.json` `1769` entries `export_cast_ratings.gd -- --check` passed; Formula F8 Option A applied & synced to `ADR-0002` / `control-manifest.md`; see `production/qa/code-review-remediation-gate.md`).

---

## Dependencies

- Depends on: Track 1 remediation stories touching `native/fight_core/`, `native/world_core/`, `src/gameplay/combat/`, `src/gameplay/world/`, and `src/gameplay/character/` (must complete first to avoid merge conflicts on C++ headers and shared gameplay files); ADR decision via `/architecture-decision` for `market_auctions.gd:158-167` Formula F8 vs `ADR-0002` before merging AC-3.
- Unlocks: None (Phase 2 hardening milestone).
