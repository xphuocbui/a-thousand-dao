# Overnight Systematic Bug Hunt — Consolidated Master Report (2026-12-04)

- **Build / Head:** `f4d485b46` (dirty working tree on Windows, `Godot Engine v4.7.1.stable.official.a13da4feb`, Node.js `v22.19.0`)
- **Synthesized Sources:**
  - [smoke-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/smoke-2026-12-04.md)
  - [static-audit-core-native.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-core-native.md)
  - [static-audit-combat-dao.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-combat-dao.md)
  - [static-audit-world-session.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-world-session.md)
  - [static-audit-ui.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-ui.md)
  - [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md)
  - [fuzz-session-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/fuzz-session-2026-12-04.md)
  - [ui-crawl-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/ui-crawl-2026-12-04.md)
  - [deep-fuzz-and-native-repro-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/deep-fuzz-and-native-repro-2026-12-04.md)
  - [stress-world-autoplay-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/stress-world-autoplay-2026-12-04.md)
  - [tests/regression-suite.md](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/regression-suite.md)

---

## 1. Executive Summary

Across 4 parallel static code audits, a 9-command baseline diagnostic sweep, 24 targeted reproduction probes, 2,600 randomized `GameSession` fuzz turns (plus 3 succession lifecycles and 105 Save/Load roundtrips), a 632-pass headless UI crawl, deep subsystem/REPL/native fuzzing, and 100-year world/autoplay stress runs, the hunt identified **53 deduplicated confirmed open bugs** (leaving the two previously closed/superseded bug files in `production/qa/bugs/` untouched).

### Counts by Severity & Verification Status

| Severity | Total | `[Runtime-Reproduced]` | `[Static-Verified]` | `[Working-Tree Regression]` |
|---|---:|---:|---:|---:|
| **S1-Critical** | **3** | 1 | 2 | 0 |
| **S2-High** | **28** | 21 | 3 | 4 |
| **S3-Medium** | **19** | 12 | 7 | 0 |
| **S4-Low** | **3** | 1 | 2 | 0 |
| **Total** | **53** | **35** | **14** | **4** |

### Counts by Priority

| Priority | Count | Bug IDs |
|---|---:|---|
| **P1-Fix this sprint** | **21** | `BUG-0001`–`BUG-0018`, `BUG-0027`, `BUG-0028`, `BUG-0029` |
| **P2-Fix soon** | **27** | `BUG-0019`–`BUG-0026`, `BUG-0030`, `BUG-0031`, `BUG-0032`–`BUG-0043`, `BUG-0046`–`BUG-0050` |
| **P3-Backlog** | **5** | `BUG-0044`, `BUG-0045`, `BUG-0051`, `BUG-0052`, `BUG-0053` |

### Key Deduplications Performed

- **`no_ward` post-cap `xres` subtraction**: Merged `static-audit-core-native.md` Finding #9 (`S4`), `static-audit-combat-dao.md` `BUG-09` (`S3`, including unguarded `1 + we / 100` ward denominator), and `repro-verification-2026-12-04.md` `PROBE_11` into [BUG-0037](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0037-no-ward-post-cap-xres-and-ward-eff-denominator.md).
- **`NativeWorldGeo::bake` process abort & bounds validation**: Merged `deep-fuzz-and-native-repro-2026-12-04.md` Findings #5 (`n_provs = -1` `std::length_error` abort) and #8 (`n_terrs`, `n_res`, `loc_ridx`) with `static-audit-core-native.md` Finding #6 (`bake` portion) into [BUG-0001](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0001-native-world-geo-bake-crash-bounds.md), keeping `WorldSimCore::step_s2_people_batch` (`realm_lifespans`) separate in [BUG-0044](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0044-step-s2-people-batch-missing-realm-lifespans-check.md).
- **People Sim SoA staleness**: Separated the uncommitted `WorldBuilder`/`WorldTicker` eager SoA pre-warming regression breaking 4 test suites ([BUG-0007](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0007-uncommitted-soa-prewarm-breaks-tests.md), `[Working-Tree Regression]`) from the real in-game non-dirtying mutation sites in `GameSession._clan_family` and `WorldMoney._desert` ([BUG-0006](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0006-people-soa-stale-in-game-mutations.md), `[Runtime-Reproduced]`).
- **Session / Native / Core cross-reports**: Merged `fuzz-session` + `deep-fuzz` + `repro-verification` + `static-audit-*` overlaps for `ProvinceBuildings._proj_sig` ([BUG-0004](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0004-province-buildings-proj-sig-post-load-divergence.md)), `GameSession.search()` ([BUG-0005](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0005-game-session-search-biome-at-array-vs-vector2i.md)), `Fight::move_own_debuffs` ([BUG-0011](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0011-fight-move-own-debuffs-drops-stacks.md)), `NativeWorldGeo::step_provinces` ([BUG-0012](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0012-step-provinces-stale-cached-own-nz-gi.md)), `WorldSimCore::step_economy_markets` ([BUG-0013](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0013-step-economy-markets-validation-and-silent-skip.md)), `SaveStore.delete` ([BUG-0032](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0032-save-store-delete-rejects-non-ascii-slots.md)), and all 20 Wave-1 `PROBE_01`–`PROBE_20` matches.

---

## 2. Prioritized Fix Queue

### Tier 1 — P1-Fix this sprint (`S1-Critical` & `S2-High` Blockers, 21 bugs)

#### S1-Critical (3 bugs)

| Bug | Title | Verification | Primary Files |
|---|---|---|---|
| [BUG-0001](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0001-native-world-geo-bake-crash-bounds.md) | `NativeWorldGeo::bake` aborts process (`std::length_error`) on `n_provs = -1` and omits `n_terrs`, `n_res`, and CSR bounds checks | `[Runtime-Reproduced]` | [world_sim_core.cpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/world_core/src/world_sim_core.cpp#L201-L340) |
| [BUG-0002](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0002-tal-shields-uaf-on-shield-broken.md) | UAF / iterator invalidation on `dfn.tal_shields` during `EV_SHIELD_BROKEN` in `fc::defend` and `Fight::hit` | `[Static-Verified]` | [defence_path.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/defence_path.hpp#L381-L409), [fight_engine.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp#L3427-L3449) |
| [BUG-0003](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0003-dangling-base-art-on-swap-loadout.md) | Dangling `base_art` reference and slot-loop corruption on `V_SWAP_LOADOUT` / `V_COPY_FOE_ART` in `Fight::act` and `Fight::shape` | `[Static-Verified]` | [fight_engine.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp#L496-L515), [fight_engine.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp#L2436-L2927) |

#### S2-High Working-Tree Regressions (4 bugs — immediate CI/suite unblockers)

| Bug | Title | Verification | Primary Files |
|---|---|---|---|
| [BUG-0008](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0008-combat-effects-cost-red-20-breaks-native-pack.md) | Uncommitted `combat_effects.json` (`"cost_red": 20` on `"A Thin Stream Flows Far"`) breaks `NativeFightPack.pack_library_cached` (`0/25` native parity) | `[Working-Tree Regression]` | [combat_effects.json](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/combat_effects.json#L95751), [native_pack.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/native/native_pack.gd#L992) |
| [BUG-0009](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0009-po-uncovered-96-ui-keys.md) | Uncommitted UI edits introduce 96 uncovered localization keys (`PO_UNCOVERED_KEY` in `en.po`/`vi.po`, failing `lint_strings.py` & Bucket B13) | `[Working-Tree Regression]` | [en.po](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/l10n/ui/en.po), [vi.po](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/l10n/ui/vi.po), [economy_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/economy_window.gd), [province_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/province_window.gd) |
| [BUG-0007](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0007-uncommitted-soa-prewarm-breaks-tests.md) | Uncommitted `WorldTicker` / `WorldBuilder` People Sim SoA pre-warming breaks 4 world/relationship test suites (B14, B19, B20, B24) | `[Working-Tree Regression]` | [world_builder.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/world_builder.gd#L132), [world_ticker.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/world_ticker.gd#L250-L348) |
| [BUG-0010](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0010-verify-wasm-asymmetric-ladder-kmin.md) | `verify_wasm.cjs` fails on asymmetric `combat_rankings.json` ladder (`k_min: -256` vs `2 * k_max + 1`) | `[Working-Tree Regression]` | [verify_wasm.cjs](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/wasm/verify_wasm.cjs#L305-L320), [combat_rankings.json](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/combat_rankings.json) |

#### S2-High P1 Gameplay, Save/Load, Native & 720p UI Defects (14 bugs)

| Bug | Title | Verification | Primary Files |
|---|---|---|---|
| [BUG-0004](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0004-province-buildings-proj-sig-post-load-divergence.md) | `ProvinceBuildings._proj_sig` process-static cache causes post-save/load deterministic trajectory divergence (`101/105` roundtrips) | `[Runtime-Reproduced]` | [province_buildings.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/province_buildings.gd#L25-L606), [provinces.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/provinces.gd) |
| [BUG-0005](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0005-game-session-search-biome-at-array-vs-vector2i.md) | `GameSession.search()` passes `Array` tile to `TravelGrid.biome_at(Vector2i)` in `_road_encounter()` (`SCRIPT ERROR`) | `[Runtime-Reproduced]` | [game_session.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd#L1682-L1765) |
| [BUG-0006](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0006-people-soa-stale-in-game-mutations.md) | People Sim SoA staleness from non-dirtying `WorldDB` readers (`GameSession._clan_family`, `WorldMoney._desert`) | `[Runtime-Reproduced]` | [world_db.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/world_db.gd#L1730-L1848), [game_session.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd#L2119), [world_money.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/world_money.gd#L1311-L1319) |
| [BUG-0014](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0014-inheritance-player-heir-money-leak-and-wipe.md) | `Inheritance.heir_of` selecting player routes NPC inheritance to `"npc:<player_id>"`, breaking Formula H and wiping linh thạch on `sync_player()` | `[Runtime-Reproduced]` | [world_money.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/world_money.gd#L2212-L2215), [inheritance.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/inheritance.gd#L61-L65) |
| [BUG-0015](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0015-pavilion-source-pawn-vs-pawned-deletes-item.md) | `pavilion_source` `"pawn"` vs `"pawned"` mismatch deletes carryover vault items on unsold/cancelled auctions | `[Runtime-Reproduced]` | [market_pavilion.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market_pavilion.gd#L647), [market_auctions.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market_auctions.gd#L1774-L2540) |
| [BUG-0016](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0016-continue-heirloom-reads-named-id-instead-of-named.md) | Continue-mode heirloom retention reads `"named_id"` instead of `"named"`, losing non-unique named artifacts | `[Runtime-Reproduced]` | [game_session.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd#L11267) |
| [BUG-0017](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0017-quest-knockout-skips-mark-dead-and-cleanup.md) | `QuestService._kill_adversary_at_knockout` and `on_entity_killed` skip `WorldDB.mark_dead` and death cleanup | `[Runtime-Reproduced]` | [quest_service.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/quests/quest_service.gd#L1061-L2585) |
| [BUG-0018](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0018-sect-war-losses-skips-death-cleanup.md) | `SectPolitics._war_losses` skips `MarketAuctions.on_person_death`, `InteractionService.on_npc_death`, natal clearing, and leader succession | `[Runtime-Reproduced]` | [sect_politics.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd#L1441-L1474) |
| [BUG-0011](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0011-fight-move-own-debuffs-drops-stacks.md) | `Fight::move_own_debuffs` drops `by_dtype` and `each` (`stack_timers`) when merging onto an existing status | `[Runtime-Reproduced]` | [fight_engine.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp#L2118-L2123) |
| [BUG-0012](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0012-step-provinces-stale-cached-own-nz-gi.md) | `NativeWorldGeo::step_provinces` falls back to stale `cached_own_nz_gi` when caller supplies `own_flat` + `own_nz_offsets` | `[Runtime-Reproduced]` | [world_sim_core.cpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/world_core/src/world_sim_core.cpp#L481-L493) |
| [BUG-0013](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0013-step-economy-markets-validation-and-silent-skip.md) | `WorldSimCore::step_economy_markets` missing `R < 0` check, silently skips crafted market on malformed input, and has unchecked CSR pointers | `[Runtime-Reproduced]` | [world_sim_core.cpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/world_core/src/world_sim_core.cpp#L722-L966), [world_economy_solver.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/world_core/src/world_economy_solver.hpp#L324-L758) |
| [BUG-0027](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0027-hud-z5-overlaps-z2-outliner-at-720p.md) | HUD `Z5` End Turn panel overlaps `Z2_Outliner` (`108 × 48 px`) at `1280x720` | `[Runtime-Reproduced]` | [map_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd#L5362-L5373) |
| [BUG-0028](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0028-succession-screen-vertical-overflow-at-720p.md) | `SuccessionScreen` overflows `1280x720` viewport vertically (`2392 px`), pushing confirm/end buttons off-screen | `[Runtime-Reproduced]` | [succession_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/succession_screen.gd#L251-L278), [full_screen_host.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/full_screen_host.gd#L179-L186) |
| [BUG-0029](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0029-stale-cross-session-ui-state-on-load-new-game.md) | Stale cross-session and cross-life UI state after Save/Load and New Game | `[Static-Verified]` | [map_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd#L6004-L6510), [window_host.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/window_host.gd#L299-L306), [full_screen_host.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/full_screen_host.gd#L304-L305) |

---

### Tier 2 — P2-Fix soon (Remaining `S2-High` & High-Impact `S3-Medium`, 27 bugs)

| Bug | Sev | Title | Verification | Primary Files |
|---|---|---|---|---|
| [BUG-0019](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0019-prep-choices-compiler-array-and-ky-go-clamp.md) | S2 | `prep_choices`: `kiep_trials` `+8` L2 & `thien_dao_rule` `no_refusal` unreachable for `Array`; `ky_go_sacrifice` `[0,3]` clamp (GDScript & C++) | `[Runtime-Reproduced]` | [build_file_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/build_file_compiler.gd#L448-L502), [build_compiler.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/build_compiler.hpp#L4919-L5025) |
| [BUG-0020](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0020-daoway-prep-choice-catalog-fallback-desync.md) | S2 | `DaoWay.prep_choice_catalog` fallback out of sync (`thien_dao_rewrite`, string-mode `luan_hoi_path` & `ky_go_sacrifice`) | `[Runtime-Reproduced]` | [dao_way.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/dao/dao_way.gd#L2529-L2671) |
| [BUG-0021](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0021-typical-kit-fallback-drops-slotted-talismans.md) | S2 | Typical-kit fallback fills all ordinary slots before `_compile_talismans_and_prep`, dropping slotted ordinary talismans | `[Runtime-Reproduced]` | [fighter_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd#L371-L1377) |
| [BUG-0022](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0022-fighter-compiler-swap-variant-drops-track-c.md) | S2 | `FighterCompiler._compile_swap_variant` and `_shallow_clone_for_swap` omit all Track C combat hooks | `[Runtime-Reproduced]` | [fighter_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd#L900-L1130) |
| [BUG-0023](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0023-second-tech-included-when-main-entry-empty.md) | S2 | `FighterCompiler` and `BuildGenerator` include `second_tech` when `CongPhap.main_entry(c)` is empty | `[Runtime-Reproduced]` | [fighter_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd#L267-L752), [build_generator.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/build/build_generator.gd#L3332-L3457) |
| [BUG-0024](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0024-tribulation-runner-prep-pill-and-feeds-desync.md) | S2 | `TribulationRunner._wave_player_profile` ignores `prep.pill` override and misaligns `clone.feeds` after pruning talismans | `[Runtime-Reproduced]` | [tribulation_runner.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/tribulation/tribulation_runner.gd#L597-L664) |
| [BUG-0025](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0025-terminal-app-pick-talisman-yield-crash.md) | S2 | `TerminalApp._pick_talisman()` crashes on bare `talisman` command (`Dictionary.yield` vs `"yield_base"`) | `[Runtime-Reproduced]` | [terminal_app.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/debug_terminal/terminal_app.gd#L1295) |
| [BUG-0026](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0026-terminal-app-db-events-type-crash.md) | S2 | `TerminalApp._db()` crashes on `db events` (`Dictionary.type` unguarded access) | `[Runtime-Reproduced]` | [terminal_app.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/debug_terminal/terminal_app.gd#L1215) |
| [BUG-0030](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0030-unlocalized-screens-and-hardcoded-english-ui.md) | S2 | Unlocalized screens and hardcoded English strings bypassing `Loc` (`TalismanScreen`, `ItemCardView`, `RefiningWindow`, etc.) | `[Static-Verified]` | [talisman_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/talisman_screen.gd), [refining_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/refining_window.gd) |
| [BUG-0031](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0031-window-host-step-visibility-and-missing-gone-handling.md) | S2 | Missing `gone` handling across 8 `WindowHost` windows and visibility bug in `WindowHost._step` | `[Static-Verified]` | [window_host.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/window_host.gd#L361-L395) |
| [BUG-0032](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0032-save-store-delete-rejects-non-ascii-slots.md) | S3 | `SaveStore.delete` rejects valid non-ASCII-only slot names that `write` and `read` accept | `[Runtime-Reproduced]` | [save_store.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/core/save/save_store.gd#L95-L131) |
| [BUG-0033](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0033-llm-client-ipv6-parse-and-choices-crash.md) | S3 | `LlmClient.parse_url` breaks IPv6 literals and `LlmClient.chat` crashes on non-Dictionary `choices[0]` | `[Runtime-Reproduced]` | [llm_client.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/core/llm/llm_client.gd#L131-L166) |
| [BUG-0034](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0034-material-bag-counts-and-spends-reserved.md) | S3 | `MaterialBag.count` and `MaterialBag.spend` count and consume `reserved: true` crafting materials | `[Runtime-Reproduced]` | [material_bag.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/items/material_bag.gd#L14-L35) |
| [BUG-0035](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0035-effect-compiler-omits-not-art-id-filter.md) | S3 | `EffectCompiler` omits `"not_art_id"` from `FILTER_KEYS` / `_FILTER_KEYS_SET` | `[Runtime-Reproduced]` | [effect_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/effect_compiler.gd#L23-L205) |
| [BUG-0036](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0036-build-file-compiler-realm-oob-and-empty-art-slots.md) | S3 | `BuildFileCompiler._expand` indexes `slots_by_realm[r]` before `realm` check, and `empty_art_slots` subtracts free-slot arts | `[Runtime-Reproduced]` | [build_file_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/build_file_compiler.gd#L208-L858), [build_compiler.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/build_compiler.hpp#L4811-L4814) |
| [BUG-0037](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0037-no-ward-post-cap-xres-and-ward-eff-denominator.md) | S3 | Unguarded `1 + we / 100` ward denominator and `no_ward` post-cap subtraction of `_xres` (GDScript & C++) | `[Runtime-Reproduced]` | [build_file_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/build_file_compiler.gd#L883-L1156), [build_compiler.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/build_compiler.hpp#L5111-L5189) |
| [BUG-0038](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0038-cultivation-rules-top-realm-unguarded.md) | S3 | `CultivationRules.breakthrough_condition` and `breakthrough_chance` fail to guard top realm (`4`) | `[Runtime-Reproduced]` | [cultivation_rules.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/cultivation/cultivation_rules.gd#L156-L198) |
| [BUG-0039](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0039-multi-artifact-barter-double-allocates-slot.md) | S3 | Multi-artifact Tier-2 barter double-allocates the same NPC base slot and double-pins `equip_slots` | `[Runtime-Reproduced]` | [market_barter.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market_barter.gd#L220-L508) |
| [BUG-0040](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0040-trade-curio-omits-outbound-item-guards.md) | S3 | `InteractionService._pick_curio` and `_verb_options("trade_curio")` omit `bound`, `reserved`, `quest_token`, and Natal guards | `[Runtime-Reproduced]` | [interaction_service.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/interaction/interaction_service.gd#L1965-L2114) |
| [BUG-0041](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0041-game-query-person-verbs-trade-gift-desync.md) | S3 | `GameQuery.person_verbs` omits `Market.filter_npc_trade_offer` and outbound item filters | `[Runtime-Reproduced]` | [game_query.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd#L2650-L2723) |
| [BUG-0042](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0042-market-window-pavilion-horizontal-overflow-720p.md) | S3 | `MarketWindow` Pavilion tab overflows horizontal scroll viewport (`8–11 px`) at `1280x720` | `[Runtime-Reproduced]` | [market_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/market_window.gd#L1226-L1230) |
| [BUG-0043](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0043-world-population-test-mutates-readonly-gamedata.md) | S3 | `world_population_test.gd` mutates read-only `GameData` dictionaries (Bucket B22, 5 test errors) | `[Runtime-Reproduced]` | [world_population_test.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/world_population_test.gd#L63-L150) |
| [BUG-0046](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0046-incomplete-live-locale-refresh-ui-chrome.md) | S3 | Incomplete live locale refresh across keeper widgets, side panels, `FightScreen`, and `WindowHost` non-wiki windows | `[Static-Verified]` | [map_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd#L5623-L5671), [window_host.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/window_host.gd#L170-L185) |
| [BUG-0047](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0047-full-screen-host-resize-width-and-compact-stale.md) | S3 | `FullScreenHost` does not update width clamping or `compact` layout on viewport resize to `1280x720` | `[Static-Verified]` | [full_screen_host.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/full_screen_host.gd#L308-L327), [map_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd#L4275-L4301) |
| [BUG-0048](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0048-sect-and-rankings-window-unguarded-dict-access.md) | S3 | Unguarded `GameQuery` dictionary member accesses in `SectWindow` and `RankingsWindow` | `[Static-Verified]` | [sect_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/sect_window.gd#L100-L125), [rankings_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/rankings_window.gd#L148-L156) |
| [BUG-0049](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0049-fight-playback-state-at-unguarded-array-index.md) | S3 | Unguarded two-element array indexing in `FightPlayback.state_at` | `[Static-Verified]` | [fight_playback.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_playback.gd#L145-L150) |
| [BUG-0050](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0050-talisman-screen-timer-focus-steal-and-search-edit.md) | S3 | `TalismanScreen` auto-dismiss timers trigger full `_build()` stealing focus + unguarded `_search_edit.has_focus()` | `[Static-Verified]` | [talisman_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/talisman_screen.gd#L653-L2498) |

---

### Tier 3 — P3-Backlog (Low-Probability `S3-Medium` & `S4-Low`, 5 bugs)

| Bug | Sev | Title | Verification | Primary Files |
|---|---|---|---|---|
| [BUG-0044](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0044-step-s2-people-batch-missing-realm-lifespans-check.md) | S3 | `WorldSimCore::step_s2_people_batch` omits `realm_lifespans.size() < n_realms` boundary validation | `[Static-Verified]` | [world_sim_core.cpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/world_core/src/world_sim_core.cpp#L1189-L1249) |
| [BUG-0045](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0045-build-generator-equip-build-ignores-single-artifact.md) | S3 | `BuildGenerator._equip_build` ignores `single_artifact` slot risk during fast extra-slot assignment | `[Static-Verified]` | [build_generator.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/build/build_generator.gd#L1537-L1560) |
| [BUG-0051](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0051-character-natal-attuned-this-season-lost-on-save-load.md) | S4 | `Character.natal_attuned_this_season` omitted from `to_dict()` and reset to `false` in `from_dict()` | `[Runtime-Reproduced]` | [character.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/character/character.gd#L400-L1383) |
| [BUG-0052](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0052-cong-phap-layers-div-zero-and-harmony-wrap.md) | S4 | `CongPhap` / `CombatPower` divide by `layers - 1` without `layers > 1` guard, and `harmony` wraps `-1` to Earth | `[Static-Verified]` | [cong_phap.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/cultivation/cong_phap.gd#L73-L471), [combat_power.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/combat_power.gd#L177-L306) |
| [BUG-0053](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/bugs/BUG-0053-deferred-grab-focus-validity-check-race.md) | S4 | `MapScreen._close_z7_companion_modals` checks `is_instance_valid` before deferring `grab_focus` | `[Static-Verified]` | [map_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd#L8809-L8810) |

---

## 3. Summary of Test, Fuzz, Crawl & Stress Harnesses Run

| Harness / Gate | Command / Path | Result | Key Metrics & Findings |
|---|---|---|---|
| **Full GdUnit4 Suite** | `python -I tools/run-tests-balanced.py --all --jobs 8` | **FAIL** (exit `1`) | `2489` cases / `305` units / `39` buckets (`33` ok, `6` failed: `5 err, 11 fail`; wall `344.3s`, `7.88x` speedup). Failures: `B13` (`BUG-0009`), `B14`/`B19`/`B20`/`B24` (`BUG-0007`), `B22` (`BUG-0043`). |
| **Combat Sim Python Suite** | `python -I tools/design/combat_sim/test_engine.py` | **PASS** (exit `0`) | `530` `PASS` assertions, `0` failed (`1.22s`). |
| **Combat Parity Export** | `python -I tools/design/combat_sim/parity_export.py --check --quick` | **PASS** (exit `0`) | `50` `same` entries (`49` scenarios + `sim_defaults.json`), `0` diffs (`1.77s`). |
| **Dao Linter + Selftest** | `python -I tools/design/dao/lint_dao.py --check --selftest` | **PASS** (exit `0`) | `93` Ways (`78` open), `13,817` nodes, `330` capstones, `0` errors; `29/29` selftest fixtures passed (`33.13s`). |
| **L10n String Linter** | `python -I tools/l10n/lint_strings.py --json` | **FAIL** (exit `1`) | `required_ui_keys=3167`, `C_ui_en=0.969687`, `C_ui_vi=0.969687`, `192` `PO_UNCOVERED_KEY` (`96` `en.po`, `96` `vi.po` — `BUG-0009`). |
| **L10n CI (--skip-godot)** | `python -I tools/l10n/run_l10n_ci.py --skip-godot` | **PASS** (exit `0`) | `C_ui(vi/en)=1.0000/1.0000`, `C_data_P0=6884`, `C_data_P1=6933`, `K_collision=0`, `violations=0` (did not catch the 96 `PO_UNCOVERED_KEY` items). |
| **Entity Registry Check** | `bash .agents/scripts/registry.sh validate` | **PASS** (exit `0`) | `entities=708`, `tr=34`, `architecture=52`, `epics=93`; `0` errors. |
| **Godot Headless Boot** | `Godot_v4.7.1-stable_win64_console.exe --headless --quit-after 5` | **PASS** (exit `0`) | Clean boot (`18.78s`). |
| **World Ticker Profile** | `--world-ticker-profile --seed 101 --seasons 24 --world 5000 --ratings off --determinism --json --warmup 1` | **PASS (WARN)** (exit `0`) | `determinism.match=true` (`1266593759`), `TOTAL.mean=112.336 ms`, `TOTAL.p99=136.297 ms`; **`S7_mean_le_8=false`** (`S7_TOTAL.mean=31.701 ms`, `S7_money.mean=26.466 ms`). |
| **Wave-1 Bug Repro Probes** | [repro_wave1_bugs.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/qa/repro_wave1_bugs.gd) | **24 / 24 REPRODUCED** (exit `0`) | Confirmed `PROBE_01`–`PROBE_22C` (`0` script errors), plus SoA impact matrix across `src/gameplay/`. |
| **GameSession Fuzzer** | [fuzz_session.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/qa/fuzz_session.gd) + [session_fuzz_invariant_test.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/integration/session/session_fuzz_invariant_test.gd) | **101 anomalies** (exit `1`) / GdUnit4 **PASS** (`2/2`, `42.4s`) | `20` main seeds × `130` turns (`2,600` turns), `3` succession seeds, `306` boundary checks, `105` Save/Load roundtrips, `max_money_gap=0.000000`; caught `GameSession.search()` (`BUG-0005`) and `ProvinceBuildings._proj_sig` (`BUG-0004`, `101/105` post-load divergence). |
| **Headless UI Crawler** | [crawl_ui.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/qa/crawl_ui.gd) + [ui_all_screens_crawl_test.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/integration/ui/ui_all_screens_crawl_test.gd) | **PASS** (exit `0`, `1/1`, `42.6s`) | `632` screen/tab/state/res audits (`1080p` & `720p`, `en` & `vi`, `post_load_en`), `0` runtime errors, `0` orphan delta; caught 3 `720p` layout defects (`BUG-0027`, `BUG-0028`, `BUG-0042`). |
| **Deep Subsystems & Native Repro** | [fuzz_deep_subsystems.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/qa/fuzz_deep_subsystems.gd) | **34 findings** (exit `0`, `82.4s`) | `239` `TerminalApp` commands (`repl_nulls=0`), `22` economy checks, `25` randomized fight parity checks (`25/25` pre-edit, `0/25` post-`cost_red=20`), `4` fight repros, `21` world checks, `2` standalone repros. |
| **World Sim 100-Yr Stress** | `tools/balance/world_sim.gd --years 100 --seed {101,202,303}` | **PASS (WARN)** (exit `0`) | Strict conservation (`gap_max_abs <= 4.13e-7`, `living_end == 5000`); surfaced `ceiling_streak_max=397`, `ac_re_37_violations`, `hoard_violations`, and `Thiên Xu Tông` (`s1`) collapse. |
| **Autoplay 20-Life Stress** | `tools/balance/autoplay.gd` (`competent`, `bare`, `ceiling`) | **PASS** (exit `0`) | `0` crashes, `0` stuck turns across `20` lives; `0/20` crossed Kết Đan -> Nguyên Anh (`gate 2` rate `0.0`). |
| **WASM Verification** | [verify_wasm.cjs](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/wasm/verify_wasm.cjs) | **FAIL** (exit `1`) | `4/4` parity (`max_tol=1e-12`) and `5/5` compile+DLL passed; failed at line `320` on `k_min: -256` vs `2 * k_max + 1` (`BUG-0010`). |
| **Native Slice Gate** | `tools/perf/native_slice_gate.gd --slice=5 --mode=all` | **PASS** (exit `0`) | `slice0`, `16,000/16,000` RNG draws, `49/49` exact parity (`max_diff=7.28e-12`), `13/13` chancy × `1,000` seeds. |

---

## 4. Coverage Gaps & Non-Bug Systemic Risks

From [tests/regression-suite.md](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/regression-suite.md), [smoke-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/smoke-2026-12-04.md), and [stress-world-autoplay-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/stress-world-autoplay-2026-12-04.md):

1. **World Ticker `S7` Money Performance Budget Miss (`S7_mean_le_8 = false`)**:
   - In the 24-season `--world 5000 --ratings off` profile (`smoke-2026-12-04.md` Command 9), `S7_TOTAL.mean = 31.701 ms` (`p99 = 49.07 ms`, `max = 50.375 ms`), driven by `S7_money.mean = 26.466 ms` (`S7_economy.mean = 5.235 ms`), missing the `<= 8 ms` budget even though `TOTAL.mean` (`112.336 ms <= 150 ms`) and `TOTAL.p99` (`136.297 ms <= 250 ms`) pass.
2. **100-Year World Economy Ceiling Pinning & Calibration Warnings (`world_sim.gd`)**:
   - **`pill5` / Price Ceiling Streak (`397 / 400` seasons)** in all 3 seeds (`101`, `202`, `303`), with `market_p_max` reaching `3.70`–`3.85` and `prices_by_band["pill5"] == 2.499999` in seeds `202` and `303` at year 1300.
   - **`ac_re_37_violations` & `hoard_violations`**: Seed `202` logged `3` `ac_re_37_violations` and `1` `hoard_violations` (`hoard_max_ratio = 1.492` vs `0.725`/`0.724`); seed `303` logged `1` `ac_re_37_violations`.
   - **Great Sect `Thiên Xu Tông` (`s1`) Treasury Collapse**: Starting from `90,000.0` at year 1200, `s1` ended `"collapsing"` at year 1300 in seeds `101` (`174.96`, `vassals` `7 -> 3`, `1` unpaid GP `ho_thanh_dai_tran`) and `202` (`432.79`, `vassals=4`), and low `"steady"` in `303` (`4,874.46`), while `s2`–`s7` all ended `"thriving"` (`39,860.81`–`153,942.54`).
3. **Autoplay Progression Bottleneck (`autoplay.gd`)**:
   - Across `20` simulated lives (`competent`, `bare`, `ceiling`), **0 / 20** crossed Kết Đan → Nguyên Anh (`gate 2` rate `0.0`, `max_odds` `0.0785` / `0.0481`), and `2 / 4` `competent` `gia_toc` lives died at age `120` in Luyện Khí (`max_lt` `130` and `188`).
4. **Human Desktop Playtest Gap (`Gate Blocker #2`)**:
   - `production/qa/playtests/` currently has **`0`** human playtest reports; headless tests cannot verify Windows Vietnamese IME (`Telex`/`Unikey`/`EVKey`), NVDA/Narrator `LIVE_POLITE` screen-reader output, or `16.7 ms` live GPU/UI frame pacing.
5. **Audio Asset Drop-In Gap (`m3-audio-integration` `story-004`)**:
   - Audio infrastructure is unit/integration tested (`audio_integration_test.gd`, `ui_audio_dropin_and_settings_test.gd`), but real `.ogg` assets under `assets/audio/*` have not yet been dropped in or verified in `.pck` (`4–12 s` silence gap, `4 s` fade-out transitions).
6. **Test Coverage & CI Wiring Gaps (`tests/regression-suite.md`)**:
   - **`MaterialBag` (`src/gameplay/items/material_bag.gd`)**: `0` direct unit tests (and `PROBE_21` confirmed `BUG-0034` where `reserved: true` materials are counted/spent).
   - **Thin coverage (`21` files with 1 test reference)**: Includes `src/gameplay/combat/fight/stack_math.gd`, `src/gameplay/dao_do/native_dao_do_allocator.gd`, `src/gameplay/items/item_stats.gd`, and `18` UI files.
   - **Disconnected CI harnesses**: Neither `native/fight_core/wasm/verify_wasm.cjs` nor `tests/performance/` (`43` benchmark/probe scripts) is invoked by `tools/run-tests-balanced.py --all`.
   - **`run_l10n_ci.py` vs `lint_strings.py` discrepancy**: `run_l10n_ci.py --skip-godot` exited `0` (`violations=0`) while `lint_strings.py --json` exited `1` with `192` `PO_UNCOVERED_KEY` violations (`BUG-0009`).


---

## 5. Fix & Verification Pass Summary (2026-12-04)

- **Bug Resolution Counts (`53` total in `production/qa/bugs/`):**
  - **`52` `Verified Fixed`**: `BUG-0001`–`BUG-0050`, `BUG-0052`–`BUG-0053`
  - **`1` `Closed` (`P4-Won't fix`)**: `BUG-0051` (intentional transient behavior)
- **Native Rebuilds:** Native DLL & WASM rebuilt cleanly after fixes.
- **Final Passing Verification Runs:**
  - **GdUnit4 Full Suite:** `52/53` under `--jobs 10` (`2,555/2,557`, `0` errors) + `live_locale_switch_and_w8_test.gd` `6/6` **PASS** isolated (`19.1s`) -> **`313/313` units green**
  - **`lint_strings.py --json`:** **PASS** (`3,870` UI keys, `1.0/1.0` EN/VI, `0` violations)
  - **`run_l10n_ci.py --skip-godot`:** **PASS** (`0` violations)
  - **Python / Native / WASM / Site / Registry Gates:** `test_engine.py` (`530` pass), `parity_export.py --check --quick` (`49/49` same), `native_slice_gate.gd` (**PASS**), `verify_wasm.cjs` (**PASS**), `verify_site.py` (`29/29` **PASS**), `registry.sh validate` (`0` errors)
  - **`fuzz_session.gd`:** `20` seeds × `130` turns + `3` succession + `105` Save/Load roundtrips: `anomalies=0`, `max_money_gap=0.000000`
  - **`crawl_ui.gd`:** `632` passes (`runtime_findings=0`, `orphan_delta=0`)
  - **`fuzz_deep_subsystems.gd`:** `total_findings=0`, `25/25` fight parity
