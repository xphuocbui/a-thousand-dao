# Code Map

<!-- Generated from docs/code-map.json by tools/qa/validate_code_map.py --write-md. Do not edit by hand. -->

Canonical directory-to-design-doc, test, and entry-point index for Ten Thousand Daos.
Machine-readable source of truth: [`docs/code-map.json`](code-map.json).

- **Systems mapped:** 31 (49 `src/` directories; 2 explicitly doc-exempt)
- **Verify sync:** `python -I tools/qa/validate_code_map.py --check`
- **Regenerate this file:** `python -I tools/qa/validate_code_map.py --write-md`
- **Query a directory:** `python -I tools/qa/validate_code_map.py --lookup-dir src/gameplay/tribulation`

## Quick Lookup Table

| ID | System | Code Dirs | Design Docs | Test Dirs | Key Entry Points |
|---|---|---|---|---|---|
| `app_bootstrap` | App Startup Bootstrap | `src/app` | _Exempt:_ Minimal engine startup dispatcher (ADR-0003 D13a) selecting between MapScreen and headless rating-worker mode; no standalone GDD. | `tests/unit/ranking` | `src/app/bootstrap.gd` |
| `character` | Character Stats, Roots, Traits & Companions | `src/gameplay/character` | `design/gdd/character-stats.md`, `design/gdd/linh-can.md`, `design/gdd/modifiers.md`, `design/gdd/npc-traits.md`, `design/gdd/npc-traits-catalogue.md`, `design/gdd/spirit-beasts.md` | `tests/unit/character`, `tests/unit/beasts`, `tests/integration/beasts` | `src/gameplay/character/character.gd`, `src/gameplay/character/stat_sheet.gd`, `src/gameplay/character/linh_can.gd`, `src/gameplay/character/npc_traits.gd` |
| `combat` | Combat Engine & Native FightCore Bridge | `src/gameplay/combat`, `src/gameplay/combat/fight`, `src/gameplay/combat/fight/native` | `design/gdd/combat.md`, `design/gdd/combat-defence.md`, `design/gdd/combat-damage-types.md`, `design/gdd/modifiers.md`, `design/gdd/effects.md` | `tests/unit/combat`, `tests/integration/combat`, `tests/parity`, `tests/performance/combat` | `src/gameplay/combat/fight/combat_service.gd`, `src/gameplay/combat/fight/fight.gd`, `src/gameplay/combat/fight/fighter_compiler.gd`, `src/gameplay/combat/fight/native/fight_backend.gd` |
| `core_foundation` | Core Foundation (Data, Math, RNG, Save, TextNorm) | `src/core`, `src/core/data`, `src/core/math`, `src/core/random`, `src/core/save` | `design/gdd/data-driven-config.md`, `design/gdd/deterministic-sim-core.md`, `design/gdd/save-load.md`, `design/gdd/localization.md` | `tests/unit/core` | `src/core/data/data_registry.gd`, `src/core/math/breakdown.gd`, `src/core/random/rng_utils.gd`, `src/core/save/save_store.gd` |
| `crafting` | Crafting (Alchemy, Herbs, Refining, Formations, Talismans) | `src/gameplay/crafting` | `design/gdd/alchemy.md`, `design/gdd/artifact-refining.md`, `design/gdd/formations.md`, `design/gdd/spirit-herbs.md`, `design/gdd/talismans.md` | `tests/unit/crafting`, `tests/integration/crafting` | `src/gameplay/crafting/alchemy.gd`, `src/gameplay/crafting/refinery.gd`, `src/gameplay/crafting/formations.gd`, `src/gameplay/crafting/talismans.gd` |
| `cultivation` | Cultivation Realms, Techniques & Progression Edges | `src/gameplay/cultivation` | `design/gdd/canh-gioi.md`, `design/gdd/cong-phap.md`, `design/gdd/progression-edges.md` | `tests/unit/cultivation`, `tests/integration/cultivation` | `src/gameplay/cultivation/cultivation_rules.gd`, `src/gameplay/cultivation/cong_phap.gd`, `src/gameplay/cultivation/ladder.gd`, `src/gameplay/cultivation/progression_edges.gd` |
| `dao` | The Way (Dao) | `src/gameplay/dao` | `design/gdd/dao.md` | `tests/unit/dao`, `tests/integration/dao` | `src/gameplay/dao/dao_way.gd` |
| `dao_do` | Dao Do Skill Tree | `src/gameplay/dao_do` | `design/gdd/dao-do.md` | `tests/unit/dao_do`, `tests/integration/dao_do`, `tests/performance/dao_do` | `src/gameplay/dao_do/dao_do_tree.gd`, `src/gameplay/dao_do/dao_do_mastery.gd`, `src/gameplay/dao_do/side_tree.gd` |
| `debug_terminal` | Debug Terminal & In-Game Debug Console | `src/debug_terminal`, `src/ui/debug` | `design/gdd/debug-terminal.md` | `tests/unit/debug_terminal`, `tests/integration/debug_terminal` | `src/debug_terminal/terminal_app.gd`, `src/debug_terminal/terminal_main.gd`, `src/ui/debug/debug_console.gd` |
| `economy` | Regional Economy, Markets, Auctions & Trade Goods | `src/gameplay/economy` | `design/gdd/market.md`, `design/gdd/regional-economy-trade.md`, `design/gdd/trade-goods.md` | `tests/unit/economy`, `tests/integration/economy` | `src/gameplay/economy/world_economy.gd`, `src/gameplay/economy/market.gd`, `src/gameplay/economy/money_ledger.gd`, `src/gameplay/economy/trade_goods.gd` |
| `events` | Event Engine | `src/gameplay/events` | `design/gdd/event-engine.md` | `tests/unit/events`, `tests/integration/events` | `src/gameplay/events/event_engine.gd`, `src/gameplay/events/event_resolver.gd`, `src/gameplay/events/event_conditions.gd`, `src/gameplay/events/event_store.gd` |
| `game_data` | Typed Game Data Facade | `src/gameplay` | `design/gdd/data-driven-config.md` | `tests/unit/core` | `src/gameplay/game_data.gd` |
| `interaction` | NPC Interaction & Dialogue | `src/gameplay/interaction` | `design/gdd/npc-interaction-dialogue.md` | `tests/unit/interaction`, `tests/integration/interaction` | `src/gameplay/interaction/interaction_service.gd`, `src/gameplay/interaction/dialogue_voice.gd`, `src/gameplay/interaction/interaction_rules.gd` |
| `items` | Item Database, Generation & Sets | `src/gameplay/items` | `design/gdd/item-database.md` | `tests/unit/items` | `src/gameplay/items/item_factory.gd`, `src/gameplay/items/item_stats.gd`, `src/gameplay/items/item_sets.gd`, `src/gameplay/items/equip_slots.gd` |
| `meta` | Meta Progression (Achievements, Codex, Karma, Observer Journal) | `src/gameplay/meta` | `design/gdd/achievements.md`, `design/gdd/codex-karmic-carryover.md`, `design/gdd/observer-god-mode.md` | `tests/unit/meta`, `tests/integration/meta`, `tests/unit/codex`, `tests/integration/codex` | `src/gameplay/meta/achievements.gd`, `src/gameplay/meta/codex.gd`, `src/gameplay/meta/karmic_rules.gd`, `src/gameplay/meta/observer_journal_store.gd` |
| `narrative_llm` | LLM Narrator & Client (Parked System #29) | `src/core/llm`, `src/gameplay/narrative` | _Exempt:_ System #29 (LLM Game Master) is parked (2026-11-15); dormant mock-tested fallback code only (see design/gdd/systems-index.md). | `tests/unit/narrative` | `src/gameplay/narrative/narrator.gd`, `src/gameplay/narrative/llm_service.gd`, `src/core/llm/llm_client.gd` |
| `npc_builds` | NPC Build Generation | `src/gameplay/build` | `design/gdd/npc-builds.md` | `tests/unit/build`, `tests/integration/build` | `src/gameplay/build/build_generator.gd` |
| `power_rankings` | Fight-Based Power Rankings | `src/gameplay/combat/ranking` | `design/gdd/power-rankings.md` | `tests/unit/ranking` | `src/gameplay/combat/ranking/rating_service.gd`, `src/gameplay/combat/ranking/rating_ladder.gd`, `src/gameplay/combat/ranking/season_batch.gd` |
| `quests` | Quests & Quest Board | `src/gameplay/quests` | `design/gdd/quests.md` | `tests/unit/quests`, `tests/integration/quests` | `src/gameplay/quests/quest_service.gd`, `src/gameplay/quests/quest_generator.gd`, `src/gameplay/quests/quest_board.gd` |
| `relationships` | NPC Relationships & Families | `src/gameplay/relationships` | `design/gdd/npc-relationships.md` | `tests/unit/relationships` | `src/gameplay/relationships/ties.gd`, `src/gameplay/relationships/tie_tick.gd`, `src/gameplay/relationships/families.gd` |
| `sects` | Sects, Politics & Missions | `src/gameplay/sects` | `design/gdd/sects.md` | `tests/unit/sects`, `tests/integration/sects` | `src/gameplay/sects/sect_politics.gd`, `src/gameplay/sects/sect_economy.gd`, `src/gameplay/sects/sect_admission.gd`, `src/gameplay/sects/sect_members.gd` |
| `session` | Game Session Facade, Queries, Advisor & God Mode Ops | `src/gameplay/session` | `design/gdd/time-and-turn.md`, `design/gdd/save-load.md`, `design/gdd/guidance-layer.md`, `design/gdd/observer-god-mode.md` | `tests/unit/session`, `tests/integration/session` | `src/gameplay/session/game_session.gd`, `src/gameplay/session/game_query.gd`, `src/gameplay/session/advisor.gd`, `src/gameplay/session/god_mode_ops.gd` |
| `tribulation` | Heavenly Tribulation (Thien Kiep) | `src/gameplay/tribulation` | `design/gdd/thien-kiep.md` | `tests/unit/tribulation`, `tests/integration/tribulation` | `src/gameplay/tribulation/tribulation_runner.gd`, `src/gameplay/tribulation/tribulation_rules.gd`, `src/gameplay/tribulation/tribulation_harness.gd` |
| `ui_audio` | Audio System (Music, Foley & Combat SFX) | `src/ui/audio` | `design/audio/music-direction.md`, `design/audio/music-generation-process.md` | `tests/unit/ui/*audio*_test.gd`, `tests/unit/ui/music_*_test.gd`, `tests/integration/ui/ui_audio_*_test.gd` | `src/ui/audio/audio_manager.gd`, `src/ui/audio/music_director.gd`, `src/ui/audio/audio_cue_router.gd`, `src/ui/audio/combat_sfx_mixer.gd` |
| `ui_dao_do` | Dao Do & The Way UI Screens | `src/ui/dao_do` | `design/ux/dao-do-view.md`, `design/gdd/dao-do.md`, `design/gdd/dao.md` | `tests/unit/ui/*dao_do*_test.gd`, `tests/unit/ui/side_tree*_test.gd`, `tests/unit/ui/ui_way_*_test.gd`, `tests/integration/ui/ui_the_way_test.gd` | `src/ui/dao_do/dao_do_screen.gd`, `src/ui/dao_do/dao_do_canvas.gd`, `src/ui/dao_do/way_graph_view.gd`, `src/ui/dao_do/side_tree_view.gd` |
| `ui_fight` | Fight Screen, Combat VFX & Formation Board UI | `src/ui/fight`, `src/ui/formations` | `design/ux/fight-screen.md`, `design/ux/diagram-editor.md` | `tests/unit/ui/ui_fight_*_test.gd`, `tests/unit/ui/combat_status_*_test.gd`, `tests/unit/ui/ui_build_preflight_test.gd` | `src/ui/fight/fight_screen.gd`, `src/ui/fight/fight_vfx_layer.gd`, `src/ui/fight/fight_playback.gd`, `src/ui/formations/formation_board.gd` |
| `ui_l10n` | Localization Runtime & Accessibility Input Guards | `src/ui/l10n`, `src/ui/input` | `design/gdd/localization.md`, `design/accessibility-requirements.md` | `tests/unit/l10n`, `tests/integration/l10n` | `src/ui/l10n/loc.gd`, `src/ui/l10n/locale_format.gd`, `src/ui/input/input_guards.gd` |
| `ui_map_shell` | Map Shell, Campaign Map View, HUD, Tooltips & Turn Controller | `src/ui/greybox`, `src/ui/map`, `src/ui/hud`, `src/ui/turn`, `src/ui/tooltip`, `src/ui/settings` | `design/ux/hud.md`, `design/ux/interaction-patterns.md`, `design/ux/outliner.md`, `design/ux/game-menu.md`, `design/ux/observer-and-chronicle.md` | `tests/unit/ui/ui_map_*_test.gd`, `tests/unit/ui/ui_hud_*_test.gd`, `tests/unit/ui/ui_outliner*_test.gd`, `tests/unit/ui/ui_turn_*_test.gd`, `tests/unit/ui/*tooltip*_test.gd`, `tests/unit/ui/observer_*_test.gd`, `tests/unit/ui/terrain_view_test.gd`, `tests/unit/ui/ui_*router*_test.gd`, `tests/unit/ui/ui_title_screen*_test.gd`, `tests/unit/ui/ui_bubble_model_test.gd`, `tests/unit/ui/ui_layout_and_reset_*_test.gd`, `tests/integration/ui/ui_map_*_test.gd`, `tests/integration/ui/ui_great_projects_map_test.gd`, `tests/integration/ui/guidance_ui_*_test.gd`, `tests/integration/ui/ui_multiturn_soak_test.gd` | `src/ui/greybox/map_screen.gd`, `src/ui/map/map_view.gd`, `src/ui/turn/turn_controller.gd`, `src/ui/tooltip/tooltip_layer.gd` |
| `ui_theme_assets` | UI Rosewood Theme, Portraits & Missing-Art Placeholders | `src/ui`, `src/ui/theme`, `src/ui/portraits` | `design/art/art-bible.md`, `design/ux/interaction-patterns.md` | `tests/unit/ui/ui_rosewood_*_test.gd`, `tests/unit/ui/ui_portraits*_test.gd`, `tests/unit/ui/ui_placeholder_art*_test.gd`, `tests/unit/ui/ui_motion*_test.gd`, `tests/unit/ui/ui_symbols*_test.gd`, `tests/unit/ui/ui_link_style*_test.gd`, `tests/unit/ui/ui_scale_rule*_test.gd`, `tests/unit/ui/ui_button_press*_test.gd`, `tests/unit/ui/ui_item_icons*_test.gd`, `tests/unit/ui/ui_non_combat_vfx*_test.gd`, `tests/integration/ui/ui_beast_portraits*_test.gd` | `src/ui/theme/rosewood_theme.gd`, `src/ui/portraits/portrait_picker.gd`, `src/ui/placeholder_art.gd` |
| `ui_windows` | Illustrated Game Windows & Fullscreen Screens | `src/ui/windows`, `src/ui/widgets` | `design/ux/abode-screen.md`, `design/ux/beasts-window.md`, `design/ux/birth-creation.md`, `design/ux/character-sheet.md`, `design/ux/codex-achievements-book.md`, `design/ux/economy-window.md`, `design/ux/game-menu.md`, `design/ux/inventory.md`, `design/ux/market-window.md`, `design/ux/observer-and-chronicle.md`, `design/ux/person.md`, `design/ux/province-panel.md`, `design/ux/rankings.md`, `design/ux/refining-window.md`, `design/ux/relationships-page.md`, `design/ux/sect-window.md`, `design/ux/talisman-screen.md`, `design/ux/wiki.md` | `tests/unit/ui/*window*_test.gd`, `tests/unit/ui/ui_*_panel_test.gd`, `tests/unit/ui/ui_abode_*_test.gd`, `tests/unit/ui/ui_talisman_*_test.gd`, `tests/unit/ui/ui_auction_house_test.gd`, `tests/unit/ui/ui_economy_*_test.gd`, `tests/unit/ui/ui_*craft*_test.gd`, `tests/unit/ui/ui_achievements_test.gd`, `tests/unit/ui/ui_game_menu_test.gd`, `tests/unit/ui/ui_wiki_test.gd`, `tests/unit/ui/ui_quests_news_*_test.gd`, `tests/unit/ui/ui_world_sect_*_test.gd`, `tests/unit/ui/ui_focus_comparison_test.gd`, `tests/unit/ui/ui_item_card_test.gd`, `tests/unit/ui/ui_interact_tab_test.gd`, `tests/unit/ui/ui_perk_picker_*_test.gd`, `tests/unit/ui/ui_trade_goods_*_test.gd`, `tests/unit/ui/companion_material_picker_test.gd`, `tests/integration/ui/ui_all_screens_crawl_test.gd`, `tests/integration/ui/ui_barter_and_auction_house_test.gd`, `tests/integration/ui/ui_great_projects_windows_test.gd`, `tests/integration/ui/ui_market_window_test.gd` | `src/ui/windows/window_host.gd`, `src/ui/windows/character_window.gd`, `src/ui/windows/province_window.gd`, `src/ui/windows/economy_window.gd` |
| `world` | World Database, Continent, Provinces, Living World & NPC Agency | `src/gameplay/world` | `design/gdd/world-database.md`, `design/gdd/world-generation.md`, `design/gdd/living-world-tick.md`, `design/gdd/travel-map.md`, `design/gdd/provinces.md`, `design/gdd/cave-abode.md`, `design/gdd/great-projects.md`, `design/gdd/npc-agency-and-arcs.md` | `tests/unit/world`, `tests/integration/world`, `tests/performance/world` | `src/gameplay/world/world_db.gd`, `src/gameplay/world/world_ticker.gd`, `src/gameplay/world/world_builder.gd`, `src/gameplay/world/npc_agency_engine.gd` |

## System Summaries

### `app_bootstrap` — App Startup Bootstrap

Headless-safe startup dispatcher choosing between the main map scene and rating-worker processes.

- **Code dirs:** `src/app`
- **Design docs:** _Exempt_ — Minimal engine startup dispatcher (ADR-0003 D13a) selecting between MapScreen and headless rating-worker mode; no standalone GDD.
- **Test dirs:** `tests/unit/ranking`
- **Key entry points:** `src/app/bootstrap.gd`

### `character` — Character Stats, Roots, Traits & Companions

Character model, spiritual roots (linh can), StatSheet modifier aggregation, NPC traits, and spirit beast/insect keepers.

- **Code dirs:** `src/gameplay/character`
- **Design docs:** `design/gdd/character-stats.md`, `design/gdd/linh-can.md`, `design/gdd/modifiers.md`, `design/gdd/npc-traits.md`, `design/gdd/npc-traits-catalogue.md`, `design/gdd/spirit-beasts.md`
- **Test dirs:** `tests/unit/character`, `tests/unit/beasts`, `tests/integration/beasts`
- **Key entry points:** `src/gameplay/character/character.gd`, `src/gameplay/character/stat_sheet.gd`, `src/gameplay/character/linh_can.gd`, `src/gameplay/character/npc_traits.gd`

### `combat` — Combat Engine & Native FightCore Bridge

Deterministic combat simulation, fighter compilation, effect rules, defence/damage-type layers, and C++ FightCore GDExtension bridge.

- **Code dirs:** `src/gameplay/combat`, `src/gameplay/combat/fight`, `src/gameplay/combat/fight/native`
- **Design docs:** `design/gdd/combat.md`, `design/gdd/combat-defence.md`, `design/gdd/combat-damage-types.md`, `design/gdd/modifiers.md`, `design/gdd/effects.md`
- **Test dirs:** `tests/unit/combat`, `tests/integration/combat`, `tests/parity`, `tests/performance/combat`
- **Key entry points:** `src/gameplay/combat/fight/combat_service.gd`, `src/gameplay/combat/fight/fight.gd`, `src/gameplay/combat/fight/fighter_compiler.gd`, `src/gameplay/combat/fight/native/fight_backend.gd`

### `core_foundation` — Core Foundation (Data, Math, RNG, Save, TextNorm)

Zero-dependency foundation utilities for JSON data loading, explainable Breakdown numbers, seeded RNG, atomic saves, and Unicode/Vietnamese text normalization.

- **Code dirs:** `src/core`, `src/core/data`, `src/core/math`, `src/core/random`, `src/core/save`
- **Design docs:** `design/gdd/data-driven-config.md`, `design/gdd/deterministic-sim-core.md`, `design/gdd/save-load.md`, `design/gdd/localization.md`
- **Test dirs:** `tests/unit/core`
- **Key entry points:** `src/core/data/data_registry.gd`, `src/core/math/breakdown.gd`, `src/core/random/rng_utils.gd`, `src/core/save/save_store.gd`

### `crafting` — Crafting (Alchemy, Herbs, Refining, Formations, Talismans)

All cultivation craft subsystems: spirit herb fields, alchemy brewing, artifact refining, combat/home formation diagrams, and talismans.

- **Code dirs:** `src/gameplay/crafting`
- **Design docs:** `design/gdd/alchemy.md`, `design/gdd/artifact-refining.md`, `design/gdd/formations.md`, `design/gdd/spirit-herbs.md`, `design/gdd/talismans.md`
- **Test dirs:** `tests/unit/crafting`, `tests/integration/crafting`
- **Key entry points:** `src/gameplay/crafting/alchemy.gd`, `src/gameplay/crafting/refinery.gd`, `src/gameplay/crafting/formations.gd`, `src/gameplay/crafting/talismans.gd`

### `cultivation` — Cultivation Realms, Techniques & Progression Edges

Realm ladder and bottleneck breakthroughs (canh gioi), cultivation techniques (cong phap), and destiny perk / fortuitous encounter edges.

- **Code dirs:** `src/gameplay/cultivation`
- **Design docs:** `design/gdd/canh-gioi.md`, `design/gdd/cong-phap.md`, `design/gdd/progression-edges.md`
- **Test dirs:** `tests/unit/cultivation`, `tests/integration/cultivation`
- **Key entry points:** `src/gameplay/cultivation/cultivation_rules.gd`, `src/gameplay/cultivation/cong_phap.gd`, `src/gameplay/cultivation/ladder.gd`, `src/gameplay/cultivation/progression_edges.gd`

### `dao` — The Way (Dao)

The 301-Way constellation graph loader, node allocation, capstones, Way trials, and glimpse progression.

- **Code dirs:** `src/gameplay/dao`
- **Design docs:** `design/gdd/dao.md`
- **Test dirs:** `tests/unit/dao`, `tests/integration/dao`
- **Key entry points:** `src/gameplay/dao/dao_way.gd`

### `dao_do` — Dao Do Skill Tree

Frozen v5 Dao Do passive graph, cluster masteries, side-tree allocations, and native NPC allocator bridge.

- **Code dirs:** `src/gameplay/dao_do`
- **Design docs:** `design/gdd/dao-do.md`
- **Test dirs:** `tests/unit/dao_do`, `tests/integration/dao_do`, `tests/performance/dao_do`
- **Key entry points:** `src/gameplay/dao_do/dao_do_tree.gd`, `src/gameplay/dao_do/dao_do_mastery.gd`, `src/gameplay/dao_do/side_tree.gd`

### `debug_terminal` — Debug Terminal & In-Game Debug Console

Headless CLI debug terminal and in-game backtick developer console (ADR-0006 exempted raw state access).

- **Code dirs:** `src/debug_terminal`, `src/ui/debug`
- **Design docs:** `design/gdd/debug-terminal.md`
- **Test dirs:** `tests/unit/debug_terminal`, `tests/integration/debug_terminal`
- **Key entry points:** `src/debug_terminal/terminal_app.gd`, `src/debug_terminal/terminal_main.gd`, `src/ui/debug/debug_console.gd`

### `economy` — Regional Economy, Markets, Auctions & Trade Goods

Spirit stone conservation ledger (MoneyLedger), regional supply/demand economy, markets, pavilions, barter, and auctions.

- **Code dirs:** `src/gameplay/economy`
- **Design docs:** `design/gdd/market.md`, `design/gdd/regional-economy-trade.md`, `design/gdd/trade-goods.md`
- **Test dirs:** `tests/unit/economy`, `tests/integration/economy`
- **Key entry points:** `src/gameplay/economy/world_economy.gd`, `src/gameplay/economy/market.gd`, `src/gameplay/economy/money_ledger.gd`, `src/gameplay/economy/trade_goods.gd`

### `events` — Event Engine

Deterministic event templates, stories, hooks, seasonal budgets, condition evaluation, validation, and resolution.

- **Code dirs:** `src/gameplay/events`
- **Design docs:** `design/gdd/event-engine.md`
- **Test dirs:** `tests/unit/events`, `tests/integration/events`
- **Key entry points:** `src/gameplay/events/event_engine.gd`, `src/gameplay/events/event_resolver.gd`, `src/gameplay/events/event_conditions.gd`, `src/gameplay/events/event_store.gd`

### `game_data` — Typed Game Data Facade

Typed, indexed gameplay facade over assets/data/*.json consumed via dependency injection across all systems (ADR-0012).

- **Code dirs:** `src/gameplay`
- **Design docs:** `design/gdd/data-driven-config.md`
- **Test dirs:** `tests/unit/core`
- **Key entry points:** `src/gameplay/game_data.gd`

### `interaction` — NPC Interaction & Dialogue

Trait-driven NPC interaction verbs, reactive world-flag/bond/rumour dialogue voice lines, and validation.

- **Code dirs:** `src/gameplay/interaction`
- **Design docs:** `design/gdd/npc-interaction-dialogue.md`
- **Test dirs:** `tests/unit/interaction`, `tests/integration/interaction`
- **Key entry points:** `src/gameplay/interaction/interaction_service.gd`, `src/gameplay/interaction/dialogue_voice.gd`, `src/gameplay/interaction/interaction_rules.gd`

### `items` — Item Database, Generation & Sets

Item generation, equipment slots, rarity tiers, named set bonuses, pill/treasure effects, and material bags.

- **Code dirs:** `src/gameplay/items`
- **Design docs:** `design/gdd/item-database.md`
- **Test dirs:** `tests/unit/items`
- **Key entry points:** `src/gameplay/items/item_factory.gd`, `src/gameplay/items/item_stats.gd`, `src/gameplay/items/item_sets.gd`, `src/gameplay/items/equip_slots.gd`

### `meta` — Meta Progression (Achievements, Codex, Karma, Observer Journal)

Cross-life Codex unlocks, karmic carryover and succession rules, profile achievements, and observer journal persistence.

- **Code dirs:** `src/gameplay/meta`
- **Design docs:** `design/gdd/achievements.md`, `design/gdd/codex-karmic-carryover.md`, `design/gdd/observer-god-mode.md`
- **Test dirs:** `tests/unit/meta`, `tests/integration/meta`, `tests/unit/codex`, `tests/integration/codex`
- **Key entry points:** `src/gameplay/meta/achievements.gd`, `src/gameplay/meta/codex.gd`, `src/gameplay/meta/karmic_rules.gd`, `src/gameplay/meta/observer_journal_store.gd`

### `narrative_llm` — LLM Narrator & Client (Parked System #29)

Dormant OpenAI-compatible LLM client and templated narrator fallback kept offline-safe after System #29 was parked.

- **Code dirs:** `src/core/llm`, `src/gameplay/narrative`
- **Design docs:** _Exempt_ — System #29 (LLM Game Master) is parked (2026-11-15); dormant mock-tested fallback code only (see design/gdd/systems-index.md).
- **Test dirs:** `tests/unit/narrative`
- **Key entry points:** `src/gameplay/narrative/narrator.gd`, `src/gameplay/narrative/llm_service.gd`, `src/core/llm/llm_client.gd`

### `npc_builds` — NPC Build Generation

Constructs legal NPC builds (techniques, Dao Do, items, ways) under the player's own mechanical rules.

- **Code dirs:** `src/gameplay/build`
- **Design docs:** `design/gdd/npc-builds.md`
- **Test dirs:** `tests/unit/build`, `tests/integration/build`
- **Key entry points:** `src/gameplay/build/build_generator.gd`

### `power_rankings` — Fight-Based Power Rankings

Elo-style fight-based power rating service, realm ladder search, seasonal batches, and parallel rating worker pool.

- **Code dirs:** `src/gameplay/combat/ranking`
- **Design docs:** `design/gdd/power-rankings.md`
- **Test dirs:** `tests/unit/ranking`
- **Key entry points:** `src/gameplay/combat/ranking/rating_service.gd`, `src/gameplay/combat/ranking/rating_ladder.gd`, `src/gameplay/combat/ranking/season_batch.gd`

### `quests` — Quests & Quest Board

Template quest generation, quest board lifecycle, quest validation, and Event Engine story execution.

- **Code dirs:** `src/gameplay/quests`
- **Design docs:** `design/gdd/quests.md`
- **Test dirs:** `tests/unit/quests`, `tests/integration/quests`
- **Key entry points:** `src/gameplay/quests/quest_service.gd`, `src/gameplay/quests/quest_generator.gd`, `src/gameplay/quests/quest_board.gd`

### `relationships` — NPC Relationships & Families

Sparse directional ties (bonds, grudges, dao_lu, feuds, debts), seasonal S8b TieTick, and family lineage links.

- **Code dirs:** `src/gameplay/relationships`
- **Design docs:** `design/gdd/npc-relationships.md`
- **Test dirs:** `tests/unit/relationships`
- **Key entry points:** `src/gameplay/relationships/ties.gd`, `src/gameplay/relationships/tie_tick.gd`, `src/gameplay/relationships/families.gd`

### `sects` — Sects, Politics & Missions

Sect membership, admission rules, diplomacy/wars, treasury economy, development works, and policy dials.

- **Code dirs:** `src/gameplay/sects`
- **Design docs:** `design/gdd/sects.md`
- **Test dirs:** `tests/unit/sects`, `tests/integration/sects`
- **Key entry points:** `src/gameplay/sects/sect_politics.gd`, `src/gameplay/sects/sect_economy.gd`, `src/gameplay/sects/sect_admission.gd`, `src/gameplay/sects/sect_members.gd`

### `session` — Game Session Facade, Queries, Advisor & God Mode Ops

Top-level gameplay facade (GameSession), read-only UI query layer (GameQuery, ADR-0006), Advisor/StateSnapshot guidance, persistence, succession, and God Mode interventions.

- **Code dirs:** `src/gameplay/session`
- **Design docs:** `design/gdd/time-and-turn.md`, `design/gdd/save-load.md`, `design/gdd/guidance-layer.md`, `design/gdd/observer-god-mode.md`
- **Test dirs:** `tests/unit/session`, `tests/integration/session`
- **Key entry points:** `src/gameplay/session/game_session.gd`, `src/gameplay/session/game_query.gd`, `src/gameplay/session/advisor.gd`, `src/gameplay/session/god_mode_ops.gd`

### `tribulation` — Heavenly Tribulation (Thien Kiep)

Heavenly Tribulation breakthrough wave orchestration, strike rules, survival checks, and test harness.

- **Code dirs:** `src/gameplay/tribulation`
- **Design docs:** `design/gdd/thien-kiep.md`
- **Test dirs:** `tests/unit/tribulation`, `tests/integration/tribulation`
- **Key entry points:** `src/gameplay/tribulation/tribulation_runner.gd`, `src/gameplay/tribulation/tribulation_rules.gd`, `src/gameplay/tribulation/tribulation_harness.gd`

### `ui_audio` — Audio System (Music, Foley & Combat SFX)

Five-bus audio controller, adaptive music director, UI/event cue router, combat SFX mixer, and in-game music widget.

- **Code dirs:** `src/ui/audio`
- **Design docs:** `design/audio/music-direction.md`, `design/audio/music-generation-process.md`
- **Test dirs:** `tests/unit/ui/*audio*_test.gd`, `tests/unit/ui/music_*_test.gd`, `tests/integration/ui/ui_audio_*_test.gd`
- **Key entry points:** `src/ui/audio/audio_manager.gd`, `src/ui/audio/music_director.gd`, `src/ui/audio/audio_cue_router.gd`, `src/ui/audio/combat_sfx_mixer.gd`

### `ui_dao_do` — Dao Do & The Way UI Screens

PoE-style zoomable Dao Do canvas, minimap, cluster mastery picker, side-tree view, and The Way constellation screen.

- **Code dirs:** `src/ui/dao_do`
- **Design docs:** `design/ux/dao-do-view.md`, `design/gdd/dao-do.md`, `design/gdd/dao.md`
- **Test dirs:** `tests/unit/ui/*dao_do*_test.gd`, `tests/unit/ui/side_tree*_test.gd`, `tests/unit/ui/ui_way_*_test.gd`, `tests/integration/ui/ui_the_way_test.gd`
- **Key entry points:** `src/ui/dao_do/dao_do_screen.gd`, `src/ui/dao_do/dao_do_canvas.gd`, `src/ui/dao_do/way_graph_view.gd`, `src/ui/dao_do/side_tree_view.gd`

### `ui_fight` — Fight Screen, Combat VFX & Formation Board UI

Interactive B2 fight screen, playback timeline, combat VFX/shader layer, HUD telegraphs, and formation diagram editor board.

- **Code dirs:** `src/ui/fight`, `src/ui/formations`
- **Design docs:** `design/ux/fight-screen.md`, `design/ux/diagram-editor.md`
- **Test dirs:** `tests/unit/ui/ui_fight_*_test.gd`, `tests/unit/ui/combat_status_*_test.gd`, `tests/unit/ui/ui_build_preflight_test.gd`
- **Key entry points:** `src/ui/fight/fight_screen.gd`, `src/ui/fight/fight_vfx_layer.gd`, `src/ui/fight/fight_playback.gd`, `src/ui/formations/formation_board.gd`

### `ui_l10n` — Localization Runtime & Accessibility Input Guards

Dependency-injected Gettext localization runtime (ADR-0010), locale number/date formatting, Vietnamese IME guards, and AccessKit checks.

- **Code dirs:** `src/ui/l10n`, `src/ui/input`
- **Design docs:** `design/gdd/localization.md`, `design/accessibility-requirements.md`
- **Test dirs:** `tests/unit/l10n`, `tests/integration/l10n`
- **Key entry points:** `src/ui/l10n/loc.gd`, `src/ui/l10n/locale_format.gd`, `src/ui/input/input_guards.gd`

### `ui_map_shell` — Map Shell, Campaign Map View, HUD, Tooltips & Turn Controller

Root MapScreen shell, painted paper/relief campaign map and alive layer, HUD/outliner/observer bars, nested lockable tooltip layer, turn controller, and player settings.

- **Code dirs:** `src/ui/greybox`, `src/ui/map`, `src/ui/hud`, `src/ui/turn`, `src/ui/tooltip`, `src/ui/settings`
- **Design docs:** `design/ux/hud.md`, `design/ux/interaction-patterns.md`, `design/ux/outliner.md`, `design/ux/game-menu.md`, `design/ux/observer-and-chronicle.md`
- **Test dirs:** `tests/unit/ui/ui_map_*_test.gd`, `tests/unit/ui/ui_hud_*_test.gd`, `tests/unit/ui/ui_outliner*_test.gd`, `tests/unit/ui/ui_turn_*_test.gd`, `tests/unit/ui/*tooltip*_test.gd`, `tests/unit/ui/observer_*_test.gd`, `tests/unit/ui/terrain_view_test.gd`, `tests/unit/ui/ui_*router*_test.gd`, `tests/unit/ui/ui_title_screen*_test.gd`, `tests/unit/ui/ui_bubble_model_test.gd`, `tests/unit/ui/ui_layout_and_reset_*_test.gd`, `tests/integration/ui/ui_map_*_test.gd`, `tests/integration/ui/ui_great_projects_map_test.gd`, `tests/integration/ui/guidance_ui_*_test.gd`, `tests/integration/ui/ui_multiturn_soak_test.gd`
- **Key entry points:** `src/ui/greybox/map_screen.gd`, `src/ui/map/map_view.gd`, `src/ui/turn/turn_controller.gd`, `src/ui/tooltip/tooltip_layer.gd`

### `ui_theme_assets` — UI Rosewood Theme, Portraits & Missing-Art Placeholders

Carved-hardwood and brass RosewoodTheme builder, UI motion/symbols, cast/type-set PortraitPicker, and PlaceholderArt fallback.

- **Code dirs:** `src/ui`, `src/ui/theme`, `src/ui/portraits`
- **Design docs:** `design/art/art-bible.md`, `design/ux/interaction-patterns.md`
- **Test dirs:** `tests/unit/ui/ui_rosewood_*_test.gd`, `tests/unit/ui/ui_portraits*_test.gd`, `tests/unit/ui/ui_placeholder_art*_test.gd`, `tests/unit/ui/ui_motion*_test.gd`, `tests/unit/ui/ui_symbols*_test.gd`, `tests/unit/ui/ui_link_style*_test.gd`, `tests/unit/ui/ui_scale_rule*_test.gd`, `tests/unit/ui/ui_button_press*_test.gd`, `tests/unit/ui/ui_item_icons*_test.gd`, `tests/unit/ui/ui_non_combat_vfx*_test.gd`, `tests/integration/ui/ui_beast_portraits*_test.gd`
- **Key entry points:** `src/ui/theme/rosewood_theme.gd`, `src/ui/portraits/portrait_picker.gd`, `src/ui/placeholder_art.gd`

### `ui_windows` — Illustrated Game Windows & Fullscreen Screens

WindowHost/FullScreenHost managers and all domain UI windows (character, province, sect, abode, market, economy, crafting, beasts, wiki, god-mode drawer, observer journal).

- **Code dirs:** `src/ui/windows`, `src/ui/widgets`
- **Design docs:** `design/ux/abode-screen.md`, `design/ux/beasts-window.md`, `design/ux/birth-creation.md`, `design/ux/character-sheet.md`, `design/ux/codex-achievements-book.md`, `design/ux/economy-window.md`, `design/ux/game-menu.md`, `design/ux/inventory.md`, `design/ux/market-window.md`, `design/ux/observer-and-chronicle.md`, `design/ux/person.md`, `design/ux/province-panel.md`, `design/ux/rankings.md`, `design/ux/refining-window.md`, `design/ux/relationships-page.md`, `design/ux/sect-window.md`, `design/ux/talisman-screen.md`, `design/ux/wiki.md`
- **Test dirs:** `tests/unit/ui/*window*_test.gd`, `tests/unit/ui/ui_*_panel_test.gd`, `tests/unit/ui/ui_abode_*_test.gd`, `tests/unit/ui/ui_talisman_*_test.gd`, `tests/unit/ui/ui_auction_house_test.gd`, `tests/unit/ui/ui_economy_*_test.gd`, `tests/unit/ui/ui_*craft*_test.gd`, `tests/unit/ui/ui_achievements_test.gd`, `tests/unit/ui/ui_game_menu_test.gd`, `tests/unit/ui/ui_wiki_test.gd`, `tests/unit/ui/ui_quests_news_*_test.gd`, `tests/unit/ui/ui_world_sect_*_test.gd`, `tests/unit/ui/ui_focus_comparison_test.gd`, `tests/unit/ui/ui_item_card_test.gd`, `tests/unit/ui/ui_interact_tab_test.gd`, `tests/unit/ui/ui_perk_picker_*_test.gd`, `tests/unit/ui/ui_trade_goods_*_test.gd`, `tests/unit/ui/companion_material_picker_test.gd`, `tests/integration/ui/ui_all_screens_crawl_test.gd`, `tests/integration/ui/ui_barter_and_auction_house_test.gd`, `tests/integration/ui/ui_great_projects_windows_test.gd`, `tests/integration/ui/ui_market_window_test.gd`
- **Key entry points:** `src/ui/windows/window_host.gd`, `src/ui/windows/character_window.gd`, `src/ui/windows/province_window.gd`, `src/ui/windows/economy_window.gd`

### `world` — World Database, Continent, Provinces, Living World & NPC Agency

WorldDB persistence layer, continent/province simulation, travel, cave abodes, great projects, seasonal living-world tick, scripted events, cast life, and all-agent NPC agency/arcs.

- **Code dirs:** `src/gameplay/world`
- **Design docs:** `design/gdd/world-database.md`, `design/gdd/world-generation.md`, `design/gdd/living-world-tick.md`, `design/gdd/travel-map.md`, `design/gdd/provinces.md`, `design/gdd/cave-abode.md`, `design/gdd/great-projects.md`, `design/gdd/npc-agency-and-arcs.md`
- **Test dirs:** `tests/unit/world`, `tests/integration/world`, `tests/performance/world`
- **Key entry points:** `src/gameplay/world/world_db.gd`, `src/gameplay/world/world_ticker.gd`, `src/gameplay/world/world_builder.gd`, `src/gameplay/world/npc_agency_engine.gd`
