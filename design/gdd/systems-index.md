# Systems Index: Ten Thousand Daos

> **Status**: Approved (system list, dependencies and priority tiers approved by the user, 2026-11-03; Priority Tiers, Categories, statuses, and reciprocal dependency echoes synced 2026-11-30 across 50 systems / 47 system GDDs; System `#49` Great Projects added 2026-12-02 across 51 systems / 48 system GDDs)
> **Created**: 2026-11-03
> **Last Updated**: 2026-12-04 (**301 Ways**, **1,784 living cast / 1,805 rated** [`1,945` total people, `979` world-history events], and **Thiên Xu Tông world-police rework**: `compact_keeper` doctrine / `compact_dues` / `compact_enforce`, +36 cast/portraits/history/events, `Quang+Ám` admission & 4-tier ladder, `tu_nhat_minh` #1 NA `86,012.8` Elo, economy `d_scale` & collapsing bankruptcy step-down safety net, `autoplay.gd` 0-leak teardown + parallel runner, `QuestGenerator` 4k–15k× event-index speedup). Earlier 2026-12-03: (Doc-hygiene & continuity sync: `#39` The Way [`design/gdd/dao.md`] R2 `full` `/design-review` `APPROVED` 2026-12-03 [`0` blocking, `design/gdd/reviews/dao-review-log.md`; `combat_effects.json` backfilled to `1,723` Dao-hosted entries / `0` legacy omissions, `ev_dao_glimpse_insight` gated on `player_can_glimpse_way`, `RatingService.build_sig(p)` fingerprinting `avatar_way_id`, `ADR-0016` amended]; `#10` Đạo Đồ Cluster Mastery [`19` groups / `95` choices + NPC masteries enabled, `2ccf91193`]; `#44` Power Rankings `k_max = 416` [`833` rungs/realm, `data_version = bbb503143e78d83c`, `cast_ratings.json` `1,769/1,769`, `0` clips] + Balance `WATCH` pass `HEALTHY` [`post-mastery-balance-check-2026-12-03.md`, `777/777` PASS]; `#19`/`#37` Phase D art [`21/21` Spirit Beast portraits & `25/25` refining material icons installed]; `#38` Audio [`m3-audio-integration` Stories `001–003` Done, `004` Ready for file drop-in]; `6` `#49` back-links + `trade-goods.md` / `power-rankings.md` / `entities.yaml` synced; `51` catalogued systems, `48` system GDDs across `53` top-level `.md` files, **`36` individually approved / `12` cross-review waived / `0` In Review**, `entities.yaml` **`708` entries / `0` errors**). Earlier 2026-12-02: (System `#49` Great Projects [*Đại Công Trình*] Phase D1 **Implemented** — `d1-great-projects` `7/7` stories Done 2026-12-02: Schema & `SAVE_VERSION = 3` [`c050ac5f9`], Sim Core/Pool/Sparse S6 [`226b24309`], F4 Levers & 10 Signature Landmark Perks [`16e1d4f41`], `GameQuery`/L10n/Audio [`7ef2e5619`], Map Overlays/HUD/`ProvinceWindow`/`AbodeScreen`/themed `LockBadge` [`f38bc2c82`], and Story 007 400-Season Multi-Seed E2E Balance, Perf & Regression Gate [`production/qa/evidence/great-projects-e2e-verification-2026-12-02.md`, `S6_gp = 0.564 ms` mean, `|gap| == 0`, `max_unpaid = 0`, `L10N CI PASS`, `registry.sh validate` `703` entries / `0` errors]; `#49` GDD R2 `full` `/design-review` `APPROVED` & 3 UX specs `APPROVED`). Earlier: 2026-11-30 (Phase C Milestone 0 Track 3 sync closing `gate-technical-setup-2026-11-29.md` Risk #1: reconciled Categories & Priority Tiers tables across all 50 catalogued systems [`33` MVP incl. parked `#29`, `8` Vertical Slice, `8` Alpha, `1` Full Vision], synced reciprocal dependency echoes across the 12 flagged pairs, updated statuses/counts to Technical Setup state [`52` top-level `.md` files = `47` system GDDs + `5` non-system, `674` entities / `0` errors, `/review-all-gdds` R1+R2 `0` blockers, `14/14` Accepted ADRs, `/architecture-review` `CONCERNS` `0` blockers, `control-manifest.md` generated, Track 2A/2B/2C landed at `1,774/1,774` GdUnit4 tests across `187` processes, `W1–W10` owned, and bounded M0–M3 staging plan in `production/plans/phase-c-milestones.md`]). Earlier: 2026-11-29 (5/5 independent `/design-review` `APPROVED` for `#24`, `#11`, `#32`, `#35`, `#34`; Group-2 backfill across 43 GDDs; 36 OQs ratified; `#16`, `#18`, `#19`, `#20`, `#1–5`, `#33`, `#36` `APPROVED`; `/review-all-gdds` R1+R2 `0` blockers + `/gate-check` `Systems Design -> Technical Setup`). Earlier: 2026-11-28 (Phase A complete; commits `3941106f`, `31cd736e`, `84bc1692`).
> **Source Concept**: design/gdd/game-concept.md

---

## Overview

Ten Thousand Daos is a roguelite cultivation game: one life of 60–120 minutes, an authored fixed
continent with centuries of recorded history (per-life rolls for ordinary cultivators, hidden spots,
secrets and reserves), and a build the player constructs rather than picks (Pillar 3, Power Is Built,
Not Given). Its mechanical scope is four interlocking layers. A **character layer** (spiritual roots
[linh căn], innate talent [thiên phú], realms [cảnh giới], cultivation techniques [công pháp], the
Đạo Đồ, destiny perk [thiên mệnh] edges, Codex & karmic carryover) decides how fast and how safely a
life advances. An **economy layer** (provinces, cave abodes, spirit herbs [linh thảo] that age,
alchemy [luyện đan], artifact refining [luyện khí], formations [trận pháp], talismans [phù lục],
spirit beasts [linh thú], regional markets & trade goods, spirit stones [linh thạch]) turns time and
spiritual root affinity into assets (Pillar 4, Every Season Counts). A **world layer** (authored
world history with 50 active / 11 fallen sects and 1,909 named people, seasonal living-world tick,
NPC traits v2 & sparse relationships, NPC builds and fight-based Power Rankings under the player's
own rules) gives every life a living society (Pillar 5, A World That Remembers). A **bounded story
layer** (deterministic Event Engine chains/stories/hooks, template quests, CK-style trait-driven NPC
interaction & dialogue; LLM Game Master parked 2026-11-15 so the game plays completely offline)
delivers emergent stories inside visible budgets (Pillar 2, Every Number Is Bounded and Visible).
Presentation ships as a Godot 2D map-centric HUD with carved-hardwood & brass illustrated windows and
a PoE-style `DaoDoScreen`, alongside the debug terminal.

**Where the project actually is (2026-11-30 — Stage: Technical Setup / Phase C Milestone 0).** 46 of the 50 catalogued systems (48 numbered plus `#21a` and `#21b`) are implemented in Godot (`src/gameplay/`, `src/core/`, `src/ui/`, `src/debug_terminal/`, `src/app/`; **187 GdUnit4 test processes / 1,774 test cases** after M0 Track 2A/2B/2C plus Python combat/world/lint/parity suites), with **52 top-level `.md` files** in `design/gdd/` (**47 system GDDs** plus 5 non-system files: `npc-traits-catalogue.md`, `game-concept.md`, `systems-index.md`, `gdd-cross-review-2026-11-05.md`, `gdd-cross-review-2026-11-29.md`; 68 `.md` files / 43 `*-review-log.md` in `design/gdd/reviews/`). Phase B closed on `2026-11-29`: all 47/47 system GDDs passed `/review-all-gdds` Round 1 (`44d95183`) and Round 2 (`c89b0b2b`) with **0 remaining blockers** (`design/gdd/gdd-cross-review-2026-11-29.md`, `entities.yaml` **674 entries, 0 errors**), and `/gate-check` (`production/gate-checks/gate-technical-setup-2026-11-29.md`) advanced the project from **Systems Design → Technical Setup** (user accepted Risks #1–#4, including the formal cross-GDD review waiver for the 10 already-built MVP GDDs `#6–10`, `#13`, `#15`, `#23`, `#25`, `#27` + 2 Vertical Slice GDDs `#28`, `#30`). All **14/14 ADRs (`ADR-0001`–`0014`)** are `Accepted` with `0` cycles (`docs/architecture/architecture-review-2026-11-29.md`: `CONCERNS`, `0` blockers, `30/32` active TRs = `93.8%`, `100%` critical TRs; `docs/architecture/control-manifest.md` generated `2026-11-29`). LLM GM (`#29`) is parked with mock-tested fallback code; only Localization (`#34`), Audio (`#38`, separate thread), The Way (`#39`, scoped Alpha subset in M3), and spirit insects inside `#19` (M1) remain unbuilt. Post-M0 Phase C work is partitioned into bounded sub-milestones **M1–M3** in `production/plans/phase-c-milestones.md`.

**Priority tiers follow the concept's milestones** (MVP, Vertical Slice, Alpha, Full Vision).
A built system keeps its later tier: the tier says when the system ships in the product plan,
the Status column says whether it exists.

> **Review gates**: TD-SYSTEM-BOUNDARY, PR-SCOPE and CD-SYSTEMS were skipped (Lean review mode).

---

## Systems Enumeration

Short names used in "Depends On": Config, Sim Core, World DB, Time & Turn, Save/Load,
Spiritual Roots (Linh Căn), Character Stats, Realms (Cảnh Giới), Cultivation Techniques (Công Pháp),
Đạo Đồ, Edges, Codex, Item DB, Spirit Herbs (Linh Thảo), Alchemy (Luyện Đan),
Artifact Refining (Luyện Khí), Formations (Trận Pháp), Talismans (Phù Lục), Spirit Beasts (Linh Thú),
Market, Combat, Modifiers, Heavenly Tribulation (Thiên Kiếp), Event Engine, NPC Builds, Travel, Sects, World Gen,
Living World, LLM GM, Dialogue, Quests, Achievements (Thành Tựu), Balance Harness, Localization,
Guidance, Debug Terminal, Game UI, Audio.

| # | System Name | Category | Priority | Status | Design Doc | Depends On |
|---|-------------|----------|----------|--------|------------|------------|
| 1 | Data-Driven Config (inferred) | Core | MVP | Implemented; GDD **Approved** 2026-11-28 (reverse-documented, R3 full review, 0 blocking; all 5 OQs ratified 2026-11-29) | design/gdd/data-driven-config.md | — (Foundation; soft schema coupling via `GameData` helpers) |
| 2 | Deterministic Simulation Core: seeded RNG, explainable numbers (inferred) | Core | MVP | Implemented; GDD **Approved** 2026-11-28 (reverse-documented, R4 full review, 0 blocking; all 4 OQs ratified 2026-11-29) | design/gdd/deterministic-sim-core.md | — (Foundation) |
| 3 | World Database | Core | MVP | Implemented; GDD **Approved** 2026-11-28 (reverse-documented, R3 full review, 0 blocking; all 7 OQs ratified 2026-11-29) | design/gdd/world-database.md | — (Foundation; zero Config dependency) |
| 4 | Time & Turn Structure | Core | MVP | Implemented; GDD **Approved** 2026-11-28 (reverse-documented, R3 full review, 0 blocking; all 4 OQs ratified 2026-11-29) | design/gdd/time-and-turn.md | Config, Sim Core, World DB; soft: Character Stats, Realms, Cultivation Techniques, Đạo Đồ, Progression Edges, Spirit Herbs, Alchemy, Artifact Refining, Formations, Talismans, Spirit Beasts, Market, Heavenly Tribulation, Event Engine, Travel & Map, Sects, Living World Tick, Dialogue, Quests, Achievements, Regional Economy & Trade, Power Rankings, NPC Relationships, Cave Abode, Provinces |
| 5 | Save/Load (inferred) | Persistence | MVP | Implemented; GDD **Approved** 2026-11-28 (reverse-documented, R4 full review, 0 blocking; all 5 OQs ratified 2026-11-29) | design/gdd/save-load.md | Config, Sim Core, World DB, Time & Turn, Realms, World Gen; soft: Spiritual Roots, Cultivation Techniques, Đạo Đồ, Progression Edges, Codex, Artifact Refining, Formations, Talismans, Spirit Beasts, Market, Heavenly Tribulation, NPC Builds, Travel & Map, Achievements, Localization, Guidance, Power Rankings, NPC Relationships, Cave Abode, Provinces |
| 6 | Spiritual Roots (Linh Căn) (incl. changing spiritual roots) | Progression | MVP | **Implemented** (float uncapped purity, variant roots, province land roll Formulas A2/D4 & sect admission F20/F21, commit `c75beac2`). GDD **Cross-Review Waived** 2026-11-29 (`gdd-cross-review-2026-11-29.md` R1+R2 0 blockers; `gate-technical-setup-2026-11-29.md` Risk #1). | design/gdd/linh-can.md | Config, Sim Core; soft: Realms (breakthrough event, stage group), Character Stats (capability set) |
| 7 | Character Stats (innate talent [thiên phú], derived, craft mastery [đạo nghệ]) | Progression | MVP | **Implemented** (`StatSheet` bonus curves, Traits v2 integration, C3 shifted talent grades in `CharacterWindow`, commit `c5e2ecec`; `ADR-0013` Accepted). GDD **Cross-Review Waived** 2026-11-29 (`gdd-cross-review-2026-11-29.md` R1+R2 0 blockers; `gate-technical-setup-2026-11-29.md` Risk #1). | design/gdd/character-stats.md | Spiritual Roots, Sim Core, Config; soft (via `StatSheet` provider interface): Realms, Đạo Đồ, Cultivation Techniques, Item DB, Progression Edges, Spirit Herbs & Spirit Fields, Alchemy (#15), Artifact Refining (#16), Formations (#17), Talismans (#18), Spirit Beasts (#19), Modifier System (#40), Effects System (#41), NPC Traits (#42), NPC Relationships (#46) |
| 8 | Realms & Bottlenecks (Cảnh Giới & Bình Cảnh) | Progression | MVP | **Implemented** (110-level ladder, Đạo Đồ breakthrough curve, heavenly suppression, gate calibration measured in v5 loader 2026-11-20 & Stage 11B 2026-11-28 — on target, no retune needed; `ADR-0013` Accepted). GDD **Cross-Review Waived** 2026-11-29 (`gdd-cross-review-2026-11-29.md` R1+R2 0 blockers; `gate-technical-setup-2026-11-29.md` Risk #1). | design/gdd/canh-gioi.md | Config, Sim Core, Time & Turn, Spiritual Roots, Character Stats, Item DB; soft: Cultivation Techniques, Spirit Herbs, Alchemy, Formations, Travel & Map, Event Engine, Progression Edges |
| 9 | Cultivation Techniques (Công Pháp) | Progression | MVP | **Implemented** (`items_cong_phap.json`: 247 techniques carrying 428 signature arts, layers/mastery/slots/harmony). GDD **Cross-Review Waived** 2026-11-29 (`gdd-cross-review-2026-11-29.md` R1+R2 0 blockers; `gate-technical-setup-2026-11-29.md` Risk #1). | design/gdd/cong-phap.md | Sim Core, Spiritual Roots, Realms, Character Stats, Item DB; soft: Time & Turn, Đạo Đồ, Market (#20), Sects & Missions (#26) |
| 10 | Đạo Đồ (added by request) | Progression | MVP | **Implemented** (frozen v5 map `assets/data/dao_do_map.json` via `DaoDoTree.load_map()`, ADR-0004: 8,051 nodes / 7,289 Dao marks / 11 starts / 43 keystones / 55 tree Effects across Python + GDScript, float road purity, Chaos gate, breakthrough curve, optimized NPC allocator, save migration, PoE-style `DaoDoScreen` UI; old generator retired; v5 content approved 2026-11-28; 4 out-of-fight Effects + Side-Tree tab shipped M2; **Cluster Mastery** shipped 2026-12-03 [`2ccf91193`]: `dao_do_masteries.json` 19 groups / 95 choices + NPC masteries enabled, `DaoDoCanvas` sigils & `DaoDoScreen` Mastery Picker). GDD **Cross-Review Waived** 2026-11-29 (`gdd-cross-review-2026-11-29.md` R1+R2 0 blockers; Locked Ruling A1 synced). | design/gdd/dao-do.md | Spiritual Roots, Character Stats, Realms, Config, Sim Core; soft: Event Engine, Item DB, Cultivation Techniques, World DB, Edges, The Way (#39) |
| 11 | Progression Edges: destiny perk (thiên mệnh), fortuitous encounters (cơ duyên), NPC edges (added by request) | Progression | MVP | Implemented (Part A baseline at `e609396a`; Phases B1–B3 staged in M2); GDD **Approved** 2026-11-29 (Hybrid Reverse-Doc + Targeted Redesign, R2 `full` `/design-review` APPROVED 2026-11-29, 0 blocking, 2 recommended, review log `design/gdd/reviews/progression-edges-review-log.md`; UX flag `design/ux/birth-creation.md`) | design/gdd/progression-edges.md | Config (#1), Sim Core (#2), World DB (#3), Save/Load (#5), Spiritual Roots (#6), Character Stats (#7), Realms & Bottlenecks (#8), Đạo Đồ (#10), Codex & Karmic Carryover (#12), Talismans (#18), Event Engine (#23), NPC Build Generation (#24), Living World Tick (#28), Modifier System (#40), Effects System (#41), NPC Traits (#42), Provinces (#48); soft: Spirit Herbs (#14), Alchemy (#15), Travel & Map (#25), Cave Abode (#47), The Way (#39), Balance Harness (#33), Debug Terminal (#36), Game UI (#37) |
| 12 | Codex & Karmic Carryover | Progression | Vertical Slice | **Implemented** (commit `5804f812`: One Life & Continue modes, profile Codex, karma, heir/rebirth succession, `CodexWindow` & `SuccessionScreen`; `ADR-0011` Accepted); GDD **Approved** 2026-11-21 (round 2 lean APPROVED; Locked Ruling A2 Rule 4a–4c synced 2026-11-29). | design/gdd/codex-karmic-carryover.md | Time & Turn, Save/Load, World DB, Item DB, Alchemy, Spiritual Roots; soft: Spirit Beasts (#19), Artifact Refining (#16), NPC Relationships (#46), Achievements (#32) |
| 13 | Item Database & Generation (inferred) | Economy | MVP | **Implemented** (`items_named.json` 661 items / 516 unique, `items_sets.json` 166 sets, set bonuses on `StatSheet`). GDD **Cross-Review Waived** 2026-11-29 (`gdd-cross-review-2026-11-29.md` R1+R2 0 blockers; `AC-ID-68` & extra-slot clamp synced 2026-11-29). | design/gdd/item-database.md | Config, Sim Core, World DB, Save/Load; soft: Character Stats (lifespan-cap preview), Artifact Refining (#16), Talismans (#18), Market (#20), NPC Builds (#24) |
| 14 | Spirit Herbs & Spirit Fields (Linh Thảo & Linh Điền) | Economy | MVP | **Implemented** (herb aging, home garden & Linh Điền plots, herb element rework); GDD **Approved** 2026-11-21 (lean round 5; integer `field_plots` synced 2026-11-29). | design/gdd/spirit-herbs.md | Item DB, Character Stats, Time & Turn, Travel & Map, Trade Goods, Cave Abode |
| 15 | Alchemy (Luyện Đan) | Economy | MVP | **Implemented** (element-value recipes, Formula B equivalents, `p_brew` dampener, crafting fuel sink). GDD **Cross-Review Waived** 2026-11-29 (`gdd-cross-review-2026-11-29.md` R1+R2 0 blockers; Locked Ruling A2 brewer-bound breakthrough pills synced). | design/gdd/alchemy.md | Sim Core, Time & Turn, Spirit Herbs, Item DB, Character Stats, Realms, Trade Goods; soft: Codex (#12), Regional Economy & Trade (#43) |
| 16 | Artifact Refining (Luyện Khí) | Economy | Vertical Slice | **Implemented** (early stub; full redesign staged in M1); GDD **Approved** 2026-11-29 (round 4 `full` review, 0 blocking, 1 non-blocking OQ #4 rec, 20/20 ACs PASS, review log `design/gdd/reviews/artifact-refining-review-log.md`; UX flag `design/ux/refining-window.md`) | design/gdd/artifact-refining.md | Sim Core, Save/Load, Item DB, Character Stats, Spiritual Roots, Trade Goods, Regional Economy & Trade, Modifier System, Effects System, Time & Turn; soft: Cave Abode, Provinces, Sects, NPC Traits, Đạo Đồ, The Way (#39), Market (#20), NPC Builds (#24) |
| 17 | Formations (Trận Pháp) | Economy | Alpha | **Implemented** (50 combat formation diagrams in `diagrams.gd`, Combat tab editor, B2 fight screen, `diagram_always` Track 2 W1-C (commit `3941106f`), plus home/world arrays; NPC combat diagrams gated to M2 `#24` B4); GDD **Approved** 2026-11-21 (lean round 6; `canh_gioi_tran` & split presets synced 2026-11-29). | design/gdd/formations.md | Item DB, Character Stats, Time & Turn, Combat, Combat Defence & Healing, Modifier System, Effects System, Regional Economy & Trade; soft: Cave Abode (#47), Guidance Layer (#35), Power Rankings (#44) |
| 18 | Talismans (Phù Lục) | Economy | Alpha | **Implemented** (4-entry stub; full redesign + 8 R2–R4 materials staged in M1); GDD **Approved** 2026-11-29 (round 5 `lean` review, 0 blocking, 0 recommended, 19/19 ACs PASS, review log `design/gdd/reviews/talismans-review-log.md`; UX flag `design/ux/talisman-screen.md`) | design/gdd/talismans.md | Item DB, Character Stats, Spiritual Roots, Combat, Realms, Modifier System, Effects System, Trade Goods, Regional Economy & Trade, Time & Turn, Save/Load; soft: Cave Abode, Provinces, NPC Traits, Đạo Đồ, Heavenly Tribulation, Travel & Map (#25), Market (#20) |
| 19 | Spirit Beasts & Spirit Insects (Linh Thú & Linh Trùng) | Economy | Alpha | **Implemented** (full v2 spirit beasts & spirit insects shipped in M1 `9/9` Done; 21 authored beasts in `world_history.json` with **21/21 Spirit Beast portraits installed**); GDD **Approved** 2026-11-29 (round 5 `full` review, 0 blocking, 6 recommended, 11 notes, 28/28 ACs PASS, review log `design/gdd/reviews/spirit-beasts-review-log.md`; UX spec `design/ux/beasts-window.md` `APPROVED`) | design/gdd/spirit-beasts.md | World DB, Time & Turn, Save/Load, Character Stats, Spiritual Roots, Combat, Effects, Modifier System, Regional Economy & Trade, Trade Goods; soft: Cave Abode, Đạo Đồ, NPC Traits, Travel & Map, Sects & Missions (#26), Living World Tick (#28), Power Rankings, Heavenly Tribulation, Codex, Market |
| 20 | Market & Spirit Stone (Linh Thạch) Economy (inferred) | Economy | MVP | Implemented (Part A baseline at `7b8db322`; Tier-2 Auctions & 21st `WorldDB` table staged in M1); GDD **Approved** 2026-11-29 (reverse-doc + half-redesign, round 6 `full` review, 0 blocking, 0 recommended, 7 notes, 30/30 ACs PASS, review log `design/gdd/reviews/market-review-log.md`; UX flag `design/ux/market-window.md`) | design/gdd/market.md | World DB, Time & Turn, Save/Load (#5), Item DB, Regional Economy & Trade, Trade Goods, Sects, Character Stats, Modifier System, Cultivation Techniques, Realms, Alchemy, Provinces (#48); soft: Artifact Refining, Formations, Talismans, Spirit Beasts, Travel & Map, World Gen, Living World Tick (#28), Power Rankings (#44), Localization (#34) |
| 21 | Combat | Gameplay | MVP | **Implemented** in both Python (`tools/design/combat_sim/engine.py`) and Godot (`src/gameplay/combat/fight/`; full parity across exact + chancy fixtures including `t34_curse_reflect_exact` & `t35_darkness_erosion_exact`, real-fight `save_fight_meters` writeback, commit `3941106f`, B2 fight screen; 31 multi-fighter/ally records parked); GDD **Approved** 2026-11-10 (amended 2026-11-25/29; `ADR-0001` Accepted). | design/gdd/combat.md | Sim Core, Character Stats, Realms, Cultivation Techniques, Đạo Đồ, Combat Defence & Healing (#21a), Combat Damage Types (#21b), Modifier System (#40), Effects System (#41), Artifact Refining, Formations, Talismans, Spirit Beasts; consumed by: Heavenly Tribulation (#22), Event Engine (#23), Power Rankings (#44) |
| 21a | Combat Defence & Healing (Phòng Ngự & Trị Thương), a **sub-system of Combat (#21)** (added by request 2026-11-07): wards (hộ thể) and their records and cost models, resistance by damage type, block, shields (uncapped), evade, soul and status resistance, maximum health, and healing in a fight | Gameplay | MVP | **Implemented** (`src/gameplay/combat/fight/defence_path.gd`, full parity with Python engine); GDD **Approved** 2026-11-10. | design/gdd/combat-defence.md | Combat (Formulas A, D, E, F, I; rules 11, 22), Character Stats, Modifier System (#40: defence and healing stats); read by: Effects System (#41: heal and lifesteal sources), Item DB, Artifact Refining, Cultivation Techniques, NPC Builds (#24), The Way (#39) |
| 21b | Combat Damage Types (Loại Sát Thương), a **sub-system of Combat (#21)** (added by request 2026-11-07): eight damage types (Physical, Force, Fire, Cold, Lightning, Light, Chaos, Soul), elements as art tags only, no element cycle in fights, conversion (at most 2 per hit, by step), and which defence each damage type meets | Gameplay | MVP | **Implemented** (all 8 damage types, conversion, element tags; Darkness `am` stacks + 9 `attack_pct [am]` lines landed 2026-11-28 (commit `3941106f`), `combat-damage-types.md` synced); GDD **Approved** 2026-11-10. | design/gdd/combat-damage-types.md | Combat (rules 4, 6, 7; Formulas C, F), Combat Defence & Healing (#21a: resistance by final damage type), Spiritual Roots (elements, variants), Modifier System (#40: damage and penetration stats); read by: Effects System (#41), The Way (#39), Cultivation Techniques, Item DB, NPC Builds (#24) |
| 22 | Heavenly Tribulation (Thiên Kiếp) | Gameplay | MVP | **Implemented** (commit `5804f812` + Track 2 W1-B (`3941106f`): `TribulationRunner`, `TribulationScreen`, `tribulation_rules.json` default-on playthrough toggle in `GameMenu`, real-fight meter writeback; Locked Ruling A4 post-Đạo-Đồ lints in M0); GDD **Approved** for rules (2026-11-06; #44 pass 2026-11-10; R1/R2 Rule 26 & `AC-TK-33` synced 2026-11-29). | design/gdd/thien-kiep.md | Sim Core, Combat, Realms, Event Engine, Time & Turn, Save/Load; soft: Formations (#17), Talismans (#18), Spirit Beasts (#19), Travel & Map (#25), Achievements (#32) |
| 23 | Event Engine: templates, budgets, validator, resolver; flags, follow-ups, stories, hooks, NPC events | Gameplay | MVP | **Implemented** (commit `facc5a41`: full Paradox-style chains, stories, flags, hooks, NPC events, shared budgets, real-fight meter writeback). GDD **Cross-Review Waived** 2026-11-29 (`gdd-cross-review-2026-11-29.md` R1+R2 0 blockers; `AC-EV-29` synced). | design/gdd/event-engine.md | World DB, Time & Turn, Character Stats, Realms, Item DB, NPC Builds, Combat, NPC Traits, Regional Economy & Trade; soft: Travel & Map, Sects, World Gen, Power Rankings, Progression Edges, Alchemy, Formations (#17), Talismans, Spirit Beasts, Cave Abode (#47), Provinces (#48), Localization (#34) |
| 24 | NPC Build Generation (inferred) | Gameplay | MVP | Implemented (Part A baseline at `d154b047`; Phases B1–B4 + `cast_ratings.json` regen staged in M2); GDD **Approved** 2026-11-29 (Hybrid Reverse-Doc + Targeted Redesign, R2 `full` `/design-review` APPROVED 2026-11-29 + Locked Author Ruling A1 Option A, 0 blocking, 3 recommended, review log `design/gdd/reviews/npc-builds-review-log.md`) | design/gdd/npc-builds.md | Data-Driven Config (#1), Deterministic Simulation Core (#2), World Database (#3), Save/Load (#5), Spiritual Roots (#6), Character Stats (#7), Realms & Bottlenecks (#8), Cultivation Techniques (#9), Đạo Đồ (#10), Progression Edges (#11), Item Database (#13), Artifact Refining (#16), Formations (#17), Talismans (#18), Spirit Beasts & Spirit Insects (#19), Market & Spirit Stone Economy (#20), Combat (#21, #21a, #21b), Sects & Missions (#26), World Generation & History (#27), Living World Tick (#28), NPC Interaction & Dialogue (#30), Balance Simulation Harness (#33), Modifier System (#40), Effects System (#41), NPC Traits (#42), Power Rankings (#44), NPC Relationships (#46), Provinces (#48) |
| 25 | Travel & Map (with the geography half of #27) | Gameplay | MVP | **Implemented** (fixed continent `world_continent.json`, 705 provinces with land qi & biomes, painted far paper + near diorama relief map, travel, clues, secrets, resource sites, `MapScreen` / `ProvinceWindow`; `ADR-0008`/`0009`/`0011` Accepted). GDD **Cross-Review Waived** 2026-11-29 (`gdd-cross-review-2026-11-29.md` R1+R2 0 blockers; `AC-TM-138` synced to `ADR-0011` D4 2026-11-30). | design/gdd/travel-map.md | Sim Core, World Gen & History, Map build (tool), World DB, Time & Turn, Save/Load, Spiritual Roots, Character Stats, Provinces (#48), Cave Abode (#47); soft: Formations (#17), Talismans (#18), Spirit Beasts (#19), Market (#20), Regional Economy & Trade (#43) |
| 26 | Sects & Missions | Gameplay | MVP | **Implemented** (50 active + 11 fallen sects, seats & founder arrays, lineages, admission F20/F21, 4 development tracks, 5 policy dials, missions, war-weariness retune Track 2 W1-A (`3941106f`, 2026-11-28), `SectWindow`); GDD **Approved** 2026-11-14 (amended 2026-11-25 for world-depth seats, lineages, admission, 11 no-lean sects, titles). | design/gdd/sects.md | World Gen, Travel & Map, Character Stats, Realms, Time & Turn, Living World Tick, Provinces (#48); soft: NPC Traits, Regional Economy & Trade, Event Engine, Market, Spirit Beasts (#19), NPC Relationships (#46) |
| 27 | World Generation & History | Narrative | MVP | **Implemented** (World Depth Stage 8 `bfc48f75` + Stage 9 `c75beac2`: `world_history.json` with 56 depth owners [50 sects + 6 outside groups], 1,909 authored people [1,748 living + 161 dead], 965 events, 2,054 ties, 21 beasts, `world_data_version: 1`; `N >= 5,000` fill; `ADR-0009` Accepted). GDD **Cross-Review Waived** 2026-11-29 (`gdd-cross-review-2026-11-29.md` R1+R2 0 blockers). | design/gdd/world-generation.md | World DB, NPC Builds, Item DB, Config, Sim Core, Save/Load, Provinces (#48) |
| 28 | Living World Tick | Narrative | Vertical Slice | **Implemented** (full S1–S11 seasonal tick: economy, sects & wars, ties S8b, NPC events, loans, land-roll births, succession; `ADR-0014` Accepted, M0 Track 2D `<= 150 ms` profiling gate). GDD **Cross-Review Waived** 2026-11-29 (`gdd-cross-review-2026-11-29.md` R1+R2 0 blockers; S5 duel prose synced to `ADR-0014` 2026-11-30). | design/gdd/living-world-tick.md | Sim Core, World DB, Save/Load, Realms, NPC Builds, Edges (NPC half), Time & Turn, Sects & Missions (#26), Travel & Map (#25), Regional Economy & Trade (#43), Market (#20), Spirit Beasts (#19), Event Engine (#23), NPC Interaction & Dialogue (#30), NPC Relationships (#46), NPC Traits (#42), Power Rankings (#44), Cave Abode (#47), Provinces (#48); soft: Artifact Refining (#16), Talismans (#18), Localization (#34) |
| 29 | LLM Game Master: events, narration, epitaph, provider config | Narrative | MVP | **Parked** 2026-11-15 (user decision): the game plays completely without an LLM; authored Event Engine (#23), Quests (#31), Interaction (#30) and templates carry narrative, and player-facing text is Vietnamese. Built mock-tested code stays dormant (`TR-llm-001`/`002` deprecated). | — | Event Engine, World DB, Config |
| 30 | NPC Interaction & Dialogue | Narrative | Vertical Slice | **Implemented** (commit `86fac3cd`: 17 base verbs + 19 trait `verb:` hooks, Formula A acceptance breakdown, focus tax, loans/ties/spar/`on_talk`, live `CharacterWindow` `Interact` tab). GDD **Cross-Review Waived** 2026-11-29 (`gdd-cross-review-2026-11-29.md` R1+R2 0 blockers). | design/gdd/npc-interaction-dialogue.md | World DB, NPC Traits, Character Stats, Event Engine, Time & Turn; soft: Quests, Sects, Market, Regional Economy & Trade, Combat, Power Rankings, Travel & Map, Công Pháp, Localization (#34) |
| 31 | Quests | Narrative | Vertical Slice | **Implemented** (commit `facc5a41`: authored template quests running as Event Engine stories, `QuestsWindow`, lasting Major/Legendary quest boons); GDD **Approved** 2026-11-08 (revised 2026-11-15 for no-LLM templates; Locked Ruling A3 `MoneyLedger.transfer` synced 2026-11-29). | design/gdd/quests.md | Sim Core, Time & Turn, Save/Load, Event Engine, Dialogue, World DB; soft: Regional Economy & Trade (#43), Localization (#34); LLM GM parked |
| 32 | Achievements (Thành Tựu) | Meta | Vertical Slice | Implemented (Part A baseline at `e05ec249`, Terminal-only; Phases B1–B3 staged in M2); GDD **Approved** 2026-11-29 (Hybrid Reverse-Doc + Targeted Redesign, R2 `full` `/design-review` APPROVED 2026-11-29 + Locked Author Ruling A2 Option A, 0 blocking, 3 recommended, review log `design/gdd/reviews/achievements-review-log.md`; UX flag `design/ux/codex-achievements-book.md`) | design/gdd/achievements.md | Config (#1), Sim Core (#2), World DB (#3), Time & Turn (#4), Save/Load (#5), Spiritual Roots (#6), Character Stats (#7), Realms (#8), Codex & Karmic Carryover (#12), Guidance Layer (#35), Debug Terminal (#36), Game UI (#37), Localization (#34); soft: Đạo Đồ (#10), Item DB (#13), Alchemy (#15), Artifact Refining (#16), Formations (#17), Talismans (#18), Spirit Beasts (#19), Market (#20), Combat (#21), Heavenly Tribulation (#22), Sects (#26), Quests (#31), Power Rankings (#44), NPC Relationships (#46), Cave Abode (#47) |
| 33 | Balance Simulation Harness | Meta | MVP | Implemented (`tools/balance/`: `autoplay.gd`, `npc_cohort.gd`, `world_census.gd`, `world_sim.gd`, parallel runs; Option B P0 fixes landed Track 2C 2026-11-30); GDD **Approved** 2026-11-28 (reverse-documented, R3 full review, 0 blocking; all 5 OQs ratified 2026-11-29) | design/gdd/balance-harness.md | Config, Sim Core, World DB, Time & Turn, Spiritual Roots, Character Stats, Realms, Cultivation Techniques, Đạo Đồ, Edges, Item DB, Spirit Herbs, Alchemy, Market, Heavenly Tribulation, Event Engine, NPC Builds, Travel & Map, Sects, World Gen, Living World Tick, Guidance, Regional Economy & Trade, Trade Goods; soft: Artifact Refining, Formations, Talismans, Combat, LLM GM (parked), NPC Traits, Power Rankings, NPC Relationships, Cave Abode, Provinces |
| 34 | Localization & Hán-Việt Glossary | Meta | Alpha | Not Built (`src/core/text_norm.gd` landed M0 Track 2A; Phases L1–L4 staged in M3); GDD **Approved** 2026-11-29 (Greenfield + Baseline-Grounded at `83a50f64`, R2 `full` `/design-review` APPROVED 2026-11-29 + Locked Author Ruling A4 Option A, 0 blocking, 3 recommended, review log `design/gdd/reviews/localization-review-log.md`; **`ADR-0010` Accepted 2026-11-29**) | design/gdd/localization.md | Config (#1), Sim Core (#2), World DB (#3), Time & Turn (#4), Save/Load (#5), Character Stats (#7), Realms (#8), Đạo Đồ (#10), Artifact Refining (#16), Market (#20), Event Engine (#23), Living World Tick (#28), NPC Interaction & Dialogue (#30), Quests (#31), Achievements (#32), Guidance Layer (#35), Game UI (#37), Effects System (#41), Power Rankings (#44); soft/exempt: LLM GM (#29, parked), Balance Harness (#33), Debug Terminal (#36) |
| 35 | Guidance Layer: Advisor, StateSnapshot change-line, GameQuery read facade, & contextual onboarding hints | UI | Vertical Slice | Implemented (Part A baseline at `e05ec249`; M0 Track 2B `GameQuery` compliance fixes landed; Phases B1–B4 staged in M2); GDD **Approved** 2026-11-29 (Hybrid Reverse-Doc + Targeted Redesign, R2 `full` `/design-review` APPROVED 2026-11-29 + Locked Author Ruling A3 Option A, 0 blocking, 4 recommended, review log `design/gdd/reviews/guidance-layer-review-log.md`; closes `combat.md` OQ `#7`, `formations.md` OQ `#8`, `debug-terminal.md` OQ `#2`; queues `game-concept.md:276` onboarding amendment) | design/gdd/guidance-layer.md | Config (#1), Sim Core (#2), World DB (#3), Time & Turn (#4), Save/Load (#5), Character Stats (#7), Realms (#8), Đạo Đồ (#10), Progression Edges (#11), Codex (#12), Spirit Herbs (#14), Alchemy (#15), Artifact Refining (#16), Formations (#17), Talismans (#18), Spirit Beasts (#19), Market (#20), Combat (#21, #21a), Heavenly Tribulation (#22), Event Engine (#23), Travel & Map (#25), Sects (#26), Quests (#31), Achievements (#32), Balance Harness (#33), Localization (#34), Debug Terminal (#36), Game UI (#37), The Way (#39), Power Rankings (#44), Cave Abode (#47) |
| 36 | Debug Terminal (added by request) | UI | MVP | Implemented (Option C+A P0 fixes landed M0 Track 2C 2026-11-30; `ADR-0006` D5 permanent raw-access exemption); GDD **Approved** 2026-11-29 (reverse-documented, R4 full review, 0 blocking; all 6 OQs ratified 2026-11-29) | design/gdd/debug-terminal.md (companion operator guide: docs/debug-terminal.md) | Config, Sim Core, World DB, Time & Turn, Save/Load, Guidance, Codex, Achievements, Cave Abode, World Gen, plus ADR-0006 exempted direct gameplay reads; soft: NPC Traits, Modifiers, LLM GM (parked) |
| 37 | Game UI: Godot 2D map-centric HUD & illustrated carved-hardwood/brass windows | UI | Vertical Slice | **Implemented** (map-centric HUD over painted far paper + near relief continent, `UiScale`, `WindowHost` / `FullScreenHost`, illustrated windows & full-screen views; `ADR-0005`/`0006`/`0007` Accepted; M0 Track 2B UI compliance fixes landed; 1,909 cast portraits, 80 v2 trait medallions, 63 sect silhouettes, **21/21 Spirit Beast portraits, & 25/25 refining material icons installed**). | UX specs in `design/ux/` | Guidance, Time & Turn, Save/Load, World DB (via `GameQuery` only; `ADR-0006`), Localization (#34) |
| 38 | Audio | Audio | Full Vision | In Progress (`m3-audio-integration` **Stories 001–003 Done**: 5-bus layout, `MusicDirector`, `AudioCueRouter`, `AudioManager`, `GameMenu` sliders & `MapScreen` hooks; **Story 004 Ready** for final OGG file drop-in) | `design/audio/` (separate thread) | Game UI, Event Engine |
| 39 | The Way (Đạo) (added by request; holds the mutations moved out of the root) | Progression | Alpha (provisional) | **Implemented** (93 shipped Ways across 10 categories [`13,817` nodes, `16,935` edges, `330` capstones, `1,722` unique Way Effects across `1,723` Dao-hosted `combat_effects.json` entries with `0` omissions, `1` rare Way Art], `#83` ◇ *Binh Đạo* archived; Track B & C `FightCore` hooks, R15b 5th Dao slot, themed glimpses, 10 Lineage Stories, 93 Way Trials, Way-attuned & unattuned `dao_slip`, 202 Cast Elders [`133` Held + `69` Scripted], `DaoDoScreen` `TAB_THE_WAY` & `WayGlimpseModal`; `ADR-0016` Accepted & amended 2026-12-03); GDD **Approved** 2026-12-03 (R2 `full` `/design-review` `APPROVED`, `0` blocking, review log `design/gdd/reviews/dao-review-log.md`). | design/gdd/dao.md | Sim Core, Spiritual Roots, Đạo Đồ (shared skill points), Modifier System (#40), Effects System (#41), Combat (arts only); soft: Cultivation Techniques, Realms, Progression Edges (#11), Artifact Refining (#16) |
| 40 | Modifier System (added by request 2026-11-07; the base every build piece draws from; plain numbers on a stat only, user decision 2026-11-07) | Gameplay | MVP | **Implemented** (`StatSheet`, `assets/data/combat_engine.json`, `FighterCompiler`, full parity; `ADR-0013` Accepted); GDD **Approved** 2026-11-08b / 2026-11-10 (`artifact_slots` & duel-reading scopes synced 2026-11-29). | design/gdd/modifiers.md | Sim Core, Combat (damage layers L1–L5 and their caps, channels, ward models), Character Stats; read by: Đạo Đồ, The Way (Đạo), Cultivation Techniques, Item DB, Artifact Refining, Formations, Talismans, Spirit Beasts |
| 41 | Effects System (added by request 2026-11-07): every build piece with a rule in it (conditions, scaling, triggers, conditional conversion, overflow, rule changes, keystones, enablers), each granting Modifier System modifiers as its payload | Gameplay | MVP | **Implemented** (`effect_runner.gd` & `engine.py`, `combat_effects.json`, 55 Đạo Đồ Effects, 363 world-depth Effects, `curse_reflect` [`A Fair Copy`] & Darkness `Shadow Veil`/`Shadow Erosion` stacks + `The Banner Is Raised` landed 2026-11-28 (commit `3941106f`), `effects.md` synced; 4 out-of-fight tree Effects queued in M2); GDD **Approved** 2026-11-08c / 2026-11-10 (amended 2026-11-25). | design/gdd/effects.md | Sim Core, Modifier System (#40), Combat (#21, #21a), Character Stats; read by: Đạo Đồ, The Way, Cultivation Techniques, Item DB, Formations, Talismans, Spirit Beasts |
| 42 | NPC Traits (added by request 2026-11-10; personality traits in the manner of grand-strategy character games) | Narrative | Alpha (provisional; later) | **Implemented** (Stage 10 `c5e2ecec`: `traits.json` 151 traits [71 v1 + 80 v2 across 10 kinds], `NpcTraits` runtime, 4 `policy_hooks`, 19 `verb_hooks`, C3 shifted talent grades in `CharacterWindow`; 80 v2 medallions wired in `ea068afd`); GDD & Catalogue **Approved** 2026-11-14 (amended 2026-11-25 for traits v2). | design/gdd/npc-traits.md, design/gdd/npc-traits-catalogue.md | NPC Builds, Living World Tick, Event Engine, Character Stats, Modifier System, NPC Interaction & Dialogue |
| 43 | Regional Economy & Trade (added by request 2026-11-10; split out of Travel & Map) | Economy | MVP (provisional) | **Implemented** (regional markets, supply/demand prices, trade flows, Formula H conservation via `MoneyLedger`, stone absorption, provisioned factor; Locked Ruling A3 macro `world_sim.gd` sink calibration staged in M1); GDD **Approved** 2026-11-23 (lean round 6; A3 OQ 19 synced 2026-11-29). | design/gdd/regional-economy-trade.md | Travel & Map, Market, Item DB, Time & Turn, Sects & Missions, Provinces; soft: Alchemy (#15), Artifact Refining (#16), Talismans (#18), Spirit Beasts (#19), Cave Abode (#47) |
| 44 | Power Rankings (added by request 2026-11-14): fight-based power ratings (Elo-style, ladder panels, seasonal matchmaking and round robins); the one power number replacing chiến lực and `display_power`; NPC-against-NPC world fights decided from ratings | Gameplay | MVP | **Implemented** (`RatingService`, `RankingsWindow`, `combat_rankings.json` widened 2026-12-03 to **`k_max = 416`** / `833` rungs/realm, **`data_version = bbb503143e78d83c`**, `cast_ratings.json` refreshed `1,769/1,769` with **`0` clips** across all 5 realms; `ADR-0003` D13a release-export bootstrap & Locked Ruling A4 Option B landed); GDD **Approved** 2026-11-14 (`draw` scoring, A4 OQ 10, & `k_max = 416` widening synced 2026-12-03). | design/gdd/power-rankings.md | Sim Core, Combat, Combat Defence & Healing, Realms, Character Stats, Cultivation Techniques, Item DB, Đạo Đồ, NPC Build Generation, Living World Tick, Time & Turn, Save/Load; soft: Formations (#17), Spirit Beasts (#19), Market (#20), Event Engine, Sects & Missions, Localization (#34), Game UI, Debug Terminal |
| 45 | Trade Goods (added by request 2026-11-14): the goods that are traded, as items | Economy | MVP | **Implemented** (23 named raw goods in 8 classes, regional specialties, crafted-good pricing & craft plans); GDD **Approved** 2026-11-15 (lean round 12). | design/gdd/trade-goods.md | Regional Economy & Trade (#43), Item Database, Travel & Map (#25), Market (#20); soft: Sects & Missions (#26), Alchemy, Artifact Refining, Talismans (#18), Spirit Beasts (#19) |
| 46 | NPC Relationships (added by request 2026-11-15): lasting bonds and grudges between people, NPC to NPC and NPC to player | Narrative | Alpha (provisional) | **Implemented** (`Ties`, S8b `TieTick`, families/births, blood feuds, debts, build hooks, `RelationshipsWindow`); GDD **Approved** 2026-11-21 (lean round 11; R2-4 errand escrow & net `burn_fees` synced 2026-11-29). | design/gdd/npc-relationships.md | NPC Traits (#42), Living World Tick, NPC Interaction & Dialogue, Sects & Missions, World DB, Time & Turn, Save/Load; soft: Codex & Karmic Carryover (#12), Event Engine (#23), Power Rankings (#44) |
| 47 | Cave Abode & Home Works (Động Phủ) (added by request 2026-11-21; split from Travel & Map by the user) | Economy | Alpha (provisional) | **Implemented** (`CaveAbode`, `AbodeScreen`, grade 1–5 work slots, Tụ Linh home array, NPC aggregate); GDD **Approved** 2026-11-21 (lean round 5; Rule 6/9 uncapped works, Rule 14 Formula H burns, and `canh_gioi_tran` synced 2026-11-29). | design/gdd/cave-abode.md | Travel & Map, Formations, Regional Economy & Trade, Sects & Missions, Realms, Item DB, Character Stats, Time & Turn, Provinces (#48); soft: Save/Load (#5), Spirit Herbs (#14), Artifact Refining (#16), Talismans (#18), Spirit Beasts (#19) |
| 48 | Provinces (Tỉnh / Châu) (added by request 2026-11-23): fixed continent provinces as the economy's unit (705 provinces in `world_continent.json` with land qi, mortal population, production, buildings, market access) | Economy | MVP | **Implemented** (`world_continent.json`, province buildings, market access, land qi & `variant_max`, `ProvinceWindow`; `ADR-0008` Accepted); GDD **Approved** 2026-11-23 (lean round 7; amended 2026-11-25). | design/gdd/provinces.md | Travel & Map, Sects & Missions, Living World Tick, World DB, Item DB, Time & Turn, Modifiers, Effects |
| 49 | Great Projects (Đại Công Trình) (added by user 2026-12-02) | Economy | Full Vision | **Implemented** (`7/7` stories Done, 2026-12-02 — `d1-great-projects`: `c050ac5f9`, `226b24309`, `16e1d4f41`, `7ef2e5619`, `f38bc2c82`, Story 007 QA evidence in `production/qa/evidence/great-projects-e2e-verification-2026-12-02.md`); GDD **Approved** 2026-12-02 (R2 full /design-review APPROVED, 0 blocking, 3 non-blocking Phase D notes, 28/28 ACs; CD-GDD-ALIGN APPROVED; review log design/gdd/reviews/great-projects-review-log.md; 10 named landmarks, 8/8 Year-0 landmarks with Day-1 painted stage art in assets/map/places/stages/manifest.json); UX specs **Approved** 2026-12-02 (R2 full /ux-review APPROVED 3/3, 0 blocking; design/ux/province-panel.md, hud.md, abode-screen.md; review log design/ux/reviews/great-projects-ux-review-log.md) | design/gdd/great-projects.md | Travel & Map (#25), Sects & Missions (#26), Provinces (#48), Regional Economy & Trade (#43), World Gen (#27), Save/Load (#5), Sim Core (#2); soft: Cave Abode (#47), Realms (#8), Cultivation Techniques (#9), Spirit Herbs (#14), Alchemy (#15), Artifact Refining (#16), Market (#20), Living World Tick (#28), Event Engine (#23), Localization (#34), Game UI (#37), Audio (#38) |

**Build design order (user decision 2026-11-07).** Builds are the game: a concept with modifiers stacked on it, sometimes opened by an enabler. Content is designed from the shared pieces up, and builds come last as tests. **Before step 1 is finished (user decision 2026-11-07):** Combat Defence & Healing (#21a) and Combat Damage Types (#21b) are designed first as sub-systems of Combat (files prefixed `combat-`, flat in `design/gdd/` for now. **User decision 2026-11-07:** the combat GDDs move into `design/gdd/combat/` later, once more combat docs exist. Before the move, the skills and hooks that read `design/gdd/*.md` without subfolders (about 28 sites) must be made to read subfolders, and the 46 files that cite `combat.md` updated, so no review silently skips a combat GDD), then the Modifier System is resumed, then the Effects System (#41), then one Combat revision that folds in #21a and the Modifier and Effects contracts. The steps: (1) the Modifier System (#40), the shared vocabulary of modifiers by layer and channel; (2) The Way (Đạo) as broad Ways, each with three branches drawn mostly from that vocabulary; (3) Cultivation Techniques (Công Pháp); (4) items and enablers; (5) builds, which check that a fantasy can be made from existing pieces and add a new piece only when a second build would use it too. The overnight build campaign of 2026-11-07 (`design/builds/overnight-2026-11-07/`, 69 builds) went builds-first: its builds and content are **proposals to be re-evaluated and filtered** against the new pieces, not adopted content. Its rule findings (`decisions.md`) stand on their own.

**Implementation note (2026-11-05).** Systems 6-10 are now built in the debug terminal from their GDDs (uncommitted on feature/debug-terminal). The Đạo Đồ GDD was revised to match by rule 21 (generic roads, smaller clusters, border gap clusters, region capacity, drawing rules), so it is back In Review. Results: `production/qa/evidence/balance/2026-11-05-gdd-bot-run.txt`.

**In Review (2026-11-04). The sixth cross-GDD pass, `reviews/cross-gdd/gdd-cross-review-2026-11-04f.md`, gave FAIL with 3 blockers; all three were revised the same day with user decisions (discrete brews, best plot play, the odds lever, one talisman per realm step, ceilings 10 / 3 / 15 %, mutation herb growth under the ceiling). Each revised GDD awaits a /design-review re-review, then a /review-all-gdds re-run. The seventh pass, `gdd-cross-review-2026-11-04g.md`, gave FAIL with 3 mechanical blockers (registry `breakthrough_guard` and `lifespan_cap`, h = 0 in Realms Formulas D) and design warnings F2, F11, F13-F16 and C5 awaiting user rulings.**
- 6 Spiritual Roots: In Review. Independent review 2026-11-05 found 1 blocker (sector "spendable" against the Đạo Đồ frontier rule), fixed, with the plain-error items; a third review's 1 was also fixed. A second review found 2 more, also fixed. Left open: what Void's `co_duyen_pct` does (deferred by the user). The earlier lean /design-review of 2026-11-04 on the redesign (five elements + eight variant roots; the 22 old mutations moved to the Way) found no blocking items and 8 recommended revisions (4 applied). Open: Đạo Đồ variant sectors (its Open Question 15), Wind and Void weights (guess), the Way (undesigned).
- 7 Character Stats: In Review after the 2026-11-05 review (7 blockers, fixed). Earlier: Fourth lean review (2026-11-04) NEEDS REVISION, revised: AC-CS-28, penalties apply after the cap, rule 12 / 14 source lists (nine kinds), craft mastery AC and Dependencies row, Formulas G rows.
- 8 Realms & Bottlenecks: In Review. Independent review 2026-11-05 found 6 blockers, fixed, with the plain-error items; a third review's 5 were also fixed. After it, the user set NPC odds of 1 in 8 / 12 / 15 / 20 and a world of 5,000 cultivators (never fewer than 3,000; 2026-11-25: floor 5,000, World Generation Open Question 8). A second review found 5 more, also fixed. Earlier: Needs Revision per 04g (its h = 0 blocker is fixed). Revised after 04g with user rulings: CF/NS recipes 4x60+10 / 4x100+80, pill_chance 0.04 / 0.045 / 0.02 / 0.0225, failure insight (+2 pp per failed attempt, cap 4), q-extras ceiling 10 pp, root factors and holder raises outside the target, Advisor plant plan; means 0.30 at every gate, ceiling run 0.44-0.46 accepted within AC-CG-60. Cross-GDD review 04h (FAIL: C1 insight-cap knob limit, F20 alchemy_yield scope) closed the balancing passes by user direction: macro targets hold, slightly overpowered builds are acceptable.
- 9 Cultivation Techniques: In Review after the 2026-11-05 review (7 blockers, fixed). Built, including layers, mastery, slots and harmony; unbuilt display items are in its Open Question 8.
- 10 Đạo Đồ: In Review after the 2026-11-05 review (10 blockers, fixed); built gaps are in its Known gaps table. Earlier: Cleanup 2026-11-04: Formulas E2 guard handles a talisman on a #22 attempt (user decision). 04f warnings: F7 (linear W prices for a step growth payoff) and I1 (host labels).

**Pending obligations from earlier reviews (04c W7, 04d W12):**
- Time & Turn (#4 — now documented in `design/gdd/time-and-turn.md`, Rule 8 & `AC-TT-28`): a one-click "retreat until ripe" so the bottleneck wait at CF and NS (about 54 % / 57 % of W at a full bar) costs no attention (Realms Open Question 18; cross-GDD review 04g F2, user decision; implementation queued in `time-and-turn.md` P1 backlog).
- Spirit Herbs & Spirit Fields (#14): plots are a build outside the breakthrough targets; the tree gives no plots at launch values; seed supply and plot cost are unassessed (04g F11).
- Item DB (#13): the unequip-treasure preview that Realms rule 14 needs when a change would end the life is designed (rule 12) and not built.
- Market (#20 — now documented and **Approved** in `design/gdd/market.md`, Rules 5 & 18; `w_meta["par_manual_ids"]` & `shelf_protected: true`), Sects (#26), World Gen (#27) and World DB (#3 — now documented in `design/gdd/world-database.md`, Rule 15 & `OQ #1` / `AC-WD-16a`): the Cultivation Techniques rule 18 duties (reserved copy, fallback stock, recording the new location).

**Folded in, not listed separately:** craft mastery (into Character Stats), the life chronicle and
LLM provider settings (into LLM GM), changing spiritual roots (into Spiritual Roots). The `GameSession`
facade is an architecture decision (an ADR), not a design system.

---

## Categories

| Category | Description | Systems |
|----------|-------------|---------|
| **Core** | Foundation everything reads | 4: 1, 2, 3, 4 |
| **Persistence** | Save state and continuity | 1: 5 |
| **Progression** | How a life, and across lives, grows | 8: 6, 7, 8, 9, 10, 11, 12, 39 |
| **Economy** | Resources, crafts and assets | 13: 13–20, 43, 45, 47, 48, 49 |
| **Gameplay** | Rules the player acts through | 11: 21, 21a, 21b, 22–26, 40, 41, 44 |
| **Narrative** | World, history, story, dialogue | 7: 27, 28, 29 *(parked)*, 30, 31, 42, 46 |
| **Meta** | Outside the core loop | 3: 32, 33, 34 |
| **UI** | Player-facing information | 3: 35, 36, 37 |
| **Audio** | Sound and music | 1: 38 |

*(Total: **51** catalogued systems — 49 numbered plus Combat sub-systems `#21a` and `#21b`; `#29` LLM GM parked 2026-11-15.)*

---

## Priority Tiers

| Tier | Definition | Target Milestone | Design Urgency | Systems |
|------|------------|------------------|----------------|---------|
| **MVP** | Required for the core loop; without these you cannot test "is this fun?" | First playable / M0 baseline | Design FIRST | **33** (`32` active + `1` parked): 1–11, 13, 14, 15, 20, 21, 21a, 21b, 22–27, 29 *(parked)*, 33, 36, 40, 41, 43, 44, 45, 48 |
| **Vertical Slice** | One complete, polished area | Vertical slice / M1–M2 | Design SECOND | **8**: 12, 16, 28, 30, 31, 32, 35, 37 |
| **Alpha** | All features present in rough form | Alpha / M1–M3 | Design THIRD | **8**: 17, 18, 19, 34, 39 *(scoped 10–15 Ways in M3)*, 42, 46, 47 |
| **Full Vision** | Polish and content-complete features | M3 / Beta / release / Phase D | Design as needed | **2**: 38 *(separate audio thread)*, 49 *(Phase D)* |

*(Sum: `33 + 8 + 8 + 2 = 51` catalogued systems; reconciled 2026-11-30 against Systems Enumeration to close `gate-technical-setup-2026-11-29.md` Risk #1, plus `#49` Great Projects added 2026-12-02. Post-M0 implementation staging is governed by `production/plans/phase-c-milestones.md` [M0–M3].)*

**Why these placements** (from the concept's MVP definition and scope tiers):
- MVP holds the whole engine chain (spiritual roots [linh căn] → herbs → pills → breakthrough → combat, including `#21a` Defence, `#21b` Damage Types, `#40` Modifiers, `#41` Effects, and `#44` Power Rankings), because Pillar 3 (Power Is Built) cannot be tested without all of it; the Event Engine, because Pillar 2 enforces visible budgets (with `#29` LLM Game Master parked 2026-11-15 so the game plays 100% offline); World DB, World Gen, Provinces (`#48`), Regional Economy (`#43`), Trade Goods (`#45`), and NPC Builds, because Pillar 5 (A World That Remembers) needs a living world to recall.
- Systems 10 (Đạo Đồ) and 11 (Progression Edges) are MVP because the user required them for the first playable terminal; the concept's own MVP list does not mention them.
- Artifact Refining (Luyện Khí), Living World Tick, Codex, NPC Interaction, Quests, Achievements, Guidance Layer, and Game UI are Vertical Slice, while Formations (Trận Pháp), Talismans (Phù Lục), Spirit Beasts & Spirit Insects (Linh Thú & Linh Trùng), NPC Traits (`#42`), NPC Relationships (`#46`), Cave Abode (`#47`), and The Way (`#39`) are Alpha — a built system keeps its product tier while Status tracks whether it exists.
- Localization (`#34`) is Alpha although the concept's Scope tiers put localization at Full Vision; its market risk says "matters early", and `ADR-0010` (string externalization) is already Accepted (`2026-11-29`) ahead of M3 implementation.

---

## Dependency Map

Design and build from top to bottom.

### Foundation Layer (no dependencies)

1. **Data-Driven Config** — every gameplay number lives in data; everything reads it.
2. **Deterministic Simulation Core** — seeded RNG and explainable numbers; the base of Pillar 2's "visible" numbers and of headless balancing.
3. **World Database** — the single record of people, sects, places, items and events.

### Core Layer

1. **Time & Turn Structure** — depends on: Config, Sim Core, World DB (plus soft S0 hooks). The season is the unit crafts, herbs and aging count in.
2. **Item Database & Generation** — depends on: Config, Sim Core, World DB.
3. **Spiritual Roots (Linh Căn)** — depends on: Config, Sim Core.
4. **Save/Load** — depends on: Config, Sim Core, World DB, Time & Turn, Realms, World Gen (plus soft migrations/stores).
5. **Character Stats** — depends on: Spiritual Roots, Sim Core, Config. *Bottleneck.*
6. **Realms & Bottlenecks (Cảnh Giới & Bình Cảnh)** — depends on: Character Stats, Spiritual Roots, Time & Turn, Item DB.
7. **Cultivation Techniques (Công Pháp)** — depends on: Sim Core, Item DB, Spiritual Roots, Realms (realm ladder as data).

### Feature Layer

1. **Modifier System (#40) & Effects System (#41)** — Sim Core, Combat (layers, caps, channels), Character Stats. *(Sit in **Core** in `docs/architecture/architecture.md` because `StatSheet` and all build pieces consume them.)*
2. **Spirit Herbs & Spirit Fields (Linh Thảo & Linh Điền)** — Item DB, Character Stats, Time & Turn, Cave Abode (#47).
3. **Alchemy (Luyện Đan)** — Sim Core, Time & Turn, Spirit Herbs, Item DB, Character Stats, Trade Goods (#45).
4. **Đạo Đồ (#10)** — Spiritual Roots, Character Stats, Realms, Config, Sim Core.
5. **Artifact Refining (#16) / Formations (#17) / Talismans (#18) / Spirit Beasts & Spirit Insects (#19)** — each on Item DB (Spirit Beasts on World DB), Character Stats, Time & Turn, Save/Load (`#16`, `#18`, `#19`), Modifiers/Effects; each exposes a combat contribution and nothing back.
6. **NPC Build Generation (#24)** — Config, Sim Core, World DB, Save/Load, Character Stats, Cultivation Techniques, Đạo Đồ, Item DB, Edges (NPC half), and world/combat/economy consumers.
7. **World Generation & History (#27)** — World DB, NPC Builds, Item DB, Config, Sim Core, Save/Load, Provinces (#48).
8. **Travel & Map (#25), Provinces (#48), Cave Abode (#47), Regional Economy & Trade (#43), Trade Goods (#45), Market (#20), Sects & Missions (#26)** — World Gen plus Character Stats, Realms, Time & Turn, Sim Core, Save/Load.
9. **Combat (#21), Combat Defence & Healing (#21a), Combat Damage Types (#21b)** — Sim Core, Character Stats, Realms, Cultivation Techniques, Đạo Đồ, Modifiers, Effects, and the four asset systems (read-only).
10. **Power Rankings (#44)** — Combat (`#21`, `#21a`), Realms, Character Stats, NPC Builds, Living World Tick, Time & Turn, Save/Load (`ADR-0003`).
11. **Event Engine (#23)** — World DB, Character Stats, Item DB, NPC Builds, Alchemy, Talismans, Spirit Beasts, Combat, NPC Traits, Regional Economy & Trade. *Bottleneck.*
12. **Progression Edges (#11)** — Character Stats, Realms, Event Engine (player half: fortuitous encounters [cơ duyên]).
13. **Heavenly Tribulation (Thiên Kiếp, #22)** — Sim Core, Combat, Realms, Event Engine, Time & Turn, Save/Load.
14. **Living World Tick (#28), NPC Traits (#42), NPC Relationships (#46)** — Sim Core, World DB, Save/Load, Realms, NPC Builds, Edges (NPC half), Time & Turn, plus S1–S11 callees (`ADR-0014`).
15. **The Way (Đạo, #39)** — Sim Core, Spiritual Roots (read-only), Đạo Đồ (shared skill points, `dao_node_cost = 2`), Modifiers, Effects; soft: Cultivation Techniques, Realms, Progression Edges, Artifact Refining. Scoped Alpha subset (`10–15` flagship Ways + `TR-dao-001` ADR) staged in M3.

### Presentation Layer

1. **LLM Game Master** — Event Engine, World DB, Config *(parked 2026-11-15)*.
2. **NPC Interaction & Dialogue** — World DB, Time & Turn, NPC Traits, Character Stats, Event Engine *(LLM GM parked)*.
3. **Quests** — Sim Core, Time & Turn, Save/Load, Event Engine, Dialogue, World DB *(LLM GM parked)*.
4. **Guidance Layer** — reads most Feature systems (read-only).
5. **Debug Terminal** — Config, Sim Core, World DB, Time & Turn, Save/Load, Guidance, Codex, Achievements, Cave Abode, World Gen, plus ADR-0006 exempted direct gameplay reads; soft: NPC Traits, Modifiers, LLM GM (parked).
6. **Game UI** — Guidance, Time & Turn, Save/Load, World DB.

### Polish Layer

1. **Codex & Karmic Carryover** — Time & Turn, Save/Load, World DB, Item DB, Alchemy, Spiritual Roots.
2. **Achievements (Thành Tựu)** — Config, Sim Core, World DB, Time & Turn, Save/Load, Spiritual Roots, Character Stats, Realms, Codex, Guidance, Debug Terminal, Game UI.
3. **Balance Simulation Harness** — headless CLI probes (`autoplay.gd`, `npc_cohort.gd`, `world_census.gd`, `world_sim.gd`) over Config, Sim Core, World DB, Time & Turn, `GameSession`, World Gen, Living World Tick, Economy/Trade, Guidance, and feature systems.
4. **Localization & Hán-Việt Glossary** — every text-producing system.
5. **Audio** — Game UI, Event Engine.

**Bottlenecks** (many dependents; high design risk): Character Stats (about 20), Item DB,
World DB, Config, Event Engine, Combat. **Leaves** (low risk, design late): Audio, Localization,
Balance Harness, Game UI, Debug Terminal, Achievements, Codex.

---

## Recommended Design Order

Built systems: `/reverse-document design src/gameplay/<area>`, then `/design-review`.
Unbuilt systems (22, 31, 12, 37, 34, 38, 39, 40, 21a, 21b, 41): `/design-system`. Effort: S = 1 session, M = 2–3, L = 4+.

| Order | System | Priority | Layer | Agent(s) | Est. Effort |
|-------|--------|----------|-------|----------|-------------|
| 1 | Data-Driven Config | MVP | Foundation | lead-programmer | S |
| 2 | Deterministic Simulation Core | MVP | Foundation | systems-designer | S |
| 3 | World Database | MVP | Foundation | game-designer | M |
| 4 | Time & Turn Structure | MVP | Core | game-designer | M |
| 5 | Item Database & Generation | MVP | Core | economy-designer | M |
| 6 | Spiritual Roots (Linh Căn) | MVP | Core | systems-designer | L |
| 7 | Character Stats | MVP | Core | systems-designer | M |
| 8 | Realms & Bottlenecks (Cảnh Giới & Bình Cảnh) | MVP | Core | systems-designer | L |
| 9 | Cultivation Techniques (Công Pháp) | MVP | Core | game-designer | M |
| 10 | Save/Load | MVP | Core | gameplay-programmer | S |
| 11 | Spirit Herbs & Spirit Fields (Linh Thảo & Linh Điền) | MVP | Feature | economy-designer | M |
| 12 | Alchemy (Luyện Đan) | MVP | Feature | economy-designer | M |
| 13 | Đạo Đồ | MVP | Feature | systems-designer | M |
| 14 | NPC Build Generation | MVP | Feature | systems-designer | M |
| 15 | World Generation & History | MVP | Feature | world-builder | L |
| 16 | Travel & Map | MVP | Feature | level-designer | S |
| 17 | Market & Spirit Stone (Linh Thạch) Economy | MVP | Feature | economy-designer | M |
| 18 | Sects & Missions | MVP | Feature | game-designer | M |
| 19 | Combat | MVP | Feature | systems-designer | L |
| 20 | Event Engine | MVP | Feature | systems-designer | L |
| 21 | Progression Edges | MVP | Feature | systems-designer | M |
| 22 | Heavenly Tribulation (Thiên Kiếp) | MVP | Feature | game-designer | M |
| 23 | LLM Game Master | MVP | Presentation | narrative-director | L |
| 24 | Debug Terminal | MVP | Presentation | ux-designer | S |
| 25 | Balance Simulation Harness | MVP | Polish | qa-lead | S |
| 26 | Artifact Refining (Luyện Khí) | Vertical Slice | Feature | economy-designer | M |
| 27 | Living World Tick | Vertical Slice | Feature | world-builder | M |
| 28 | NPC Interaction & Dialogue | Vertical Slice | Presentation | narrative-director | M |
| 29 | Quests | Vertical Slice | Presentation | narrative-director | L |
| 30 | Guidance Layer | Vertical Slice | Presentation | ux-designer | S |
| 31 | Game UI | Vertical Slice | Presentation | ux-designer | L |
| 32 | Codex & Karmic Carryover | Vertical Slice | Polish | game-designer | M |
| 33 | Achievements (Thành Tựu) | Vertical Slice | Polish | game-designer | S |
| 34 | The Way (Đạo) | Alpha (provisional) | Feature | game-designer | L |
| 35 | Formations (Trận Pháp) | Alpha | Feature | economy-designer | M |
| 36 | Talismans (Phù Lục) | Alpha | Feature | economy-designer | M |
| 37 | Spirit Beasts & Spirit Insects (Linh Thú & Linh Trùng) | Alpha | Feature | systems-designer | L |
| 38 | Localization & Hán-Việt Glossary | Alpha | Polish | localization-lead | M |
| 39 | Audio | Full Vision | Polish | audio-director | M |
| 40 | Combat Defence & Healing (#21a; approved 2026-11-10) | MVP | Feature | game-designer, systems-designer | M |
| 40b | Combat Damage Types (#21b; approved 2026-11-10) | MVP | Feature | game-designer, systems-designer | M |
| 41 | Modifier System (#40; approved) | MVP | Feature | systems-designer | M |
| 42 | Effects System (#41; approved) | MVP | Feature | game-designer, systems-designer | L |
| 43 | Combat revision (folds in #21a, #40, #41); then the Đạo Đồ redesign, the Đạo catalogue, Cultivation Techniques, items — **applied 2026-11-08** (combat.md parts 1–5; back-reference sweep in nine older GDDs) | MVP | Feature | systems-designer | M |
| 44 | Combat economy revision (sustain-first fights, element stacks), **done 2026-11-10** (`design/research/economy-revision-44-decisions.md`; applied to combat.md, combat-defence.md, effects.md, modifiers.md, character-stats.md) | MVP | Feature | game-designer, systems-designer | L |

---

## Circular Dependencies

Four were found; all are resolved by splitting a contract, not by designing the systems together.

1. **Realms (Cảnh Giới) ↔ Cultivation Techniques (Công Pháp).** Technique speed feeds the cultivation rate; technique tiers cap
   at a realm. *Resolution:* the realm ladder (ids, names, stage counts) is a data contract owned
   by Realms; Cultivation Techniques depends on it, and the rate formula consumes techniques through the
   stat interface.
2. **Combat ↔ Talismans (Phù Lục) / Spirit Beasts (Linh Thú) / Formations (Trận Pháp).** The assets feed combat power; combat outcomes
   consume talismans and trigger taming. *Resolution:* assets only expose a read-only combat
   contribution; the hooks "on a won fight, offer taming" and "consume the talisman" belong to
   the Event Engine.
3. **Progression Edges ↔ Event Engine.** Fortuitous encounters (cơ duyên) are events, and the engine reads the edge
   state. *Resolution:* the Event Engine defines a generic gated-gift rule keyed on context flags
   (edge, fortuitous encounters left, at a bottleneck [bình cảnh]); Edges supplies the flags and the templates.
4. **Progression Edges → Event Engine → NPC Builds → Progression Edges** (found while writing
   this index). NPC Builds assigns NPC edges, the Event Engine creates NPCs through NPC Builds,
   and the player half of Edges (fortuitous encounters) depends on the Event Engine. *Resolution:* design
   Edges in two halves: the **NPC half** (edge score and fate, a pure function over a record,
   no Event Engine dependency) sits below NPC Builds; the **player half** (destiny perk [thiên mệnh], starting
   items, fortuitous encounters) sits above the Event Engine. One GDD, two dependency layers.

---

## High-Risk Systems

| System | Risk Type | Risk Description | Mitigation |
|--------|-----------|-----------------|------------|
| Event Engine, LLM Game Master (`#29` Parked) | Technical | Pillar 2 rests on visible budgets. `#29` LLM Game Master was **parked 2026-11-15** so the shipped game runs 100% offline on authored templates, chains, stories, and quests (`TR-llm-001`/`002` deprecated) | Resolved via offline authored data + `EventValidator` budgets; dormant LLM code never invoked during gameplay |
| Combat, Heavenly Tribulation (Thiên Kiếp), Power Rankings (`#44`) | Design / Calibration | Full dual-engine Combat + Tribulation + Elo Ratings shipped (`ADR-0001`, `ADR-0003`); post-Đạo-Đồ `NS → DT` Elo anchor step and `#22` Tribulation boss/pool lints require calibration | Locked Ruling A4 calibration in **Phase C M0** via Balance Harness (`power-rankings.md` OQ 10, `thien-kiep.md` OQ) |
| Living World Tick (`#28`), World Scale (`ADR-0014`) | Performance | Baseline `WorldTicker.tick()` averages `~459 ms/season` at `>= 5,000` cultivators vs. `TR-world-002` (`<= 150 ms` mean / `<= 250 ms` p99) | **Phase C M0 Track 2D** profiling & optimization gate (`ADR-0014`), backed by S11 compaction & `WorldDB` index hardening |
| Market & Spirit Stone Economy, Crafts (`#16`, `#18`, `#19`, `#20`, `#43`) | Economy | Empirical `+58k–63k LT/season` `world_sim.gd` surplus before M1 craft/companion sinks land; degenerate-strategy risk across five crafts | Locked Ruling A3: wire `#16`/`#18`/`#19`/`#20`/`#47`/`#48` sinks + unified `_workshop_fuel()` (`W3`) in **M1** and calibrate inside `AC-RE-37` (`−2%` to `+5%/yr`, `|gap| == 0`) |
| Post-M0 Feature Scope & `#39` The Way | Scope | Full Phase C (`#16/#18/#19/#20`, `#11/#24/#32/#35`, `#34`, `#38`, 94-Way `#39`) exceeds a single small-team sprint | Closed via bounded **M0 → M1 → M2 → M3** staging plan (`production/plans/phase-c-milestones.md`), scoping `#39` Alpha to `10–15` flagship Ways + `TR-dao-001` ADR |
| Game UI (`#37`), Guidance Layer (`#35`) | UX / Accessibility | Map-centric HUD & illustrated windows shipped (`ADR-0005`/`0006`/`0007` Accepted; M0 Track 2B compliance landed); mid/endgame stacks 7–9 active systems; desktop NVDA/Narrator + IME QA open | Prioritize `retreat_until_ripe()`, Z1a top-`4` alert cap, and `#35` Phase B1–B4 in **M2**; desktop tooltip/AccessKit/IME QA gates in **M2–M3** |
| Localization (`#34`) | Scope / Technical | Vietnamese text sits inside data files; `vi`, `en`, and post-launch `zh_CN`/`zh_TW` planned; `OptimizedTranslation` drops `msgctxt` in 4.7.1 | **`ADR-0010` Accepted (2026-11-29)** (raw `.po`/`.mo` via `ResourceLoader.load()`, `TranslationDomain`, `TextNorm` landed Track 2A); Phases L1–L4 + `W8–W10` staged in **M3** |
| Design debt | Process | **Resolved (2026-11-29):** `47/47` system GDDs authored (`0` built/Alpha systems without GDDs), `/review-all-gdds` R1+R2 `0` blockers, `project.stage` advanced to **`Technical Setup`** (`gate-technical-setup-2026-11-29.md`) | Risk #1 (`systems-index.md` & doc hygiene) and Risk #4 (M1–M3 staging plan) closed `2026-11-30` ahead of `Technical Setup → Pre-Production` gate |

---

## Progress Tracker

| Metric | Count (2026-12-03) |
|--------|-------|
| Systems identified | 51 (49 numbered, plus Combat sub-systems `#21a` and `#21b`: `33` MVP [`#29` parked], `8` Vertical Slice, `8` Alpha, `2` Full Vision) |
| Systems implemented in Godot | 49 (`#1–28` [incl. `#21a`, `#21b`], `#30–37`, `#39–49`; `#34` Localization, `#39` 93-Way The Way, `#49` Great Projects, & `#10` Cluster Mastery all live; `#38` Audio infra Stories `001–003` Done, awaiting Story `004` OGG drop-in) |
| Systems parked | 1 (`#29` LLM Game Master — parked 2026-11-15; mock-tested code stays dormant) |
| Systems not built | 1 partial (`#38` Audio: infra Stories `001–003` Done, Story `004` Ready for final audio file drop-in; all `#16`/`#18`/`#19`/`#20`/`#11`/`#24`/`#32`/`#34`/`#35`/`#39`/`#49` systems built) |
| Markdown files under `design/gdd/` | **53** top-level `.md` files (`48` system GDDs + `5` non-system files: `npc-traits-catalogue.md`, `game-concept.md`, `systems-index.md`, `gdd-cross-review-2026-11-05.md`, `gdd-cross-review-2026-11-29.md`); 69 `.md` files under `design/gdd/reviews/` |
| System GDDs in `design/gdd/` | **48** system GDDs (+ `npc-traits-catalogue.md` companion = 49 design docs; `47/47` passed `/review-all-gdds` R1+R2 `0` blockers; `#39` The Way R2 `APPROVED` 2026-12-03; `#49` Great Projects `APPROVED` 2026-12-02; `entities.yaml` **`708` entries, `0` errors**) |
| GDD approval / waiver breakdown | **36** individually approved (`#1–5`, `#11`, `#12`, `#14`, `#16`, `#17`, `#18`, `#19`, `#20`, `#21`, `#21a`, `#21b`, `#22` [rules], `#24`, `#26`, `#31`, `#32`, `#33`, `#34`, `#35`, `#36`, `#39`, `#40`, `#41`, `#42` + catalogue, `#43`, `#44`, `#45`, `#46`, `#47`, `#48`, `#49`); **12** cross-review waived (`#6–10`, `#13`, `#15`, `#23`, `#25`, `#27`, `#28`, `#30` — accepted 2026-11-29 in `gate-technical-setup-2026-11-29.md` Risk #1); **0** In Review |
| Built or Alpha systems without a full GDD | **0** (`design/ux/` specs cover `#37` Game UI; `#38` Audio is Full Vision in a separate thread) |
| Architecture & ADRs | **14 / 14** ADRs `Accepted` (`ADR-0001`–`0014`, `0` cycles); `34` registered TRs (`30/32` active = `93.8%`, `100%` critical); `/architecture-review` `CONCERNS` (`0` blockers, `2026-11-29`); `docs/architecture/control-manifest.md` generated (`2026-11-29`) |
| Library & World Depth content (2026-11-28) | 459 arts (409 authored, 50 common), 247 techniques, 661 items (516 unique, 166 sets), 151 traits (71 v1 + 80 v2), 8,051 Đạo Đồ v5 nodes (7,289 Dao marks, 43 keystones, 55 Effects), 50 active + 11 fallen sects (56 depth owners), 1,909 authored people (1,748 living + 161 dead), 965 events, 2,054 ties, 21 beasts, 705 continent provinces |
| Combat engine & parity | Dual-engine: Python reference (`tools/design/combat_sim/engine.py`) + Godot runtime (`src/gameplay/combat/fight/`), verified in exact + chancy parity (`t1_*`–`t35_darkness_erosion_exact`, incl. `t34_curse_reflect_exact`); Darkness (`am`) stacks (`Shadow Veil` / `Shadow Erosion`) landed 2026-11-28 |
| Automated test suites | **187** GdUnit4 test processes (**1,774** test cases across `tests/unit/`, `tests/integration/`, `tests/parity/` post-M0 Track 2C) + Python combat/world/lint/parity suite (331 engine tests, 46 exact parity fixtures, 144 compile cases) + `export_cast_ratings.gd --check` + release-export `[preset.1]` ratings-ON smoke (`exit 0`) |

---

## System Briefs

Recorded 2026-11-06 at the user's request, so the intent is not lost. Combat is now designed in
design/gdd/combat.md, and World Map (#25) is now designed in design/gdd/travel-map.md (historical brief preserved below). **User intent** is binding on the eventual GDD. **Ideas to explore** are starting points,
not decisions: `/design-system` puts each one to the user.

### Combat (#21)

**User intent:** a combat system that is very build-heavy, and complex enough that the player
feels a build makes a difference, much like Path of Exile. With the correct build, scaling can
go very high.

**Ideas to explore:**
- **Scaling layers.** Bonuses add within a layer and multiply across layers, so a build that
  works several layers far outscales one that stacks a single number. Big numbers then come from
  how a build is assembled, not from a stat race.
- **Every system is a build slot.** Root, technique, Đạo Đồ, Daos, artifacts, talismans,
  formations, spirit beasts and pills all feed one rule set through shared tags.
- **Tagged arts.** An art carries tags (element, sword, soul, poison) and a build's modifiers key
  off them. Techniques and Dao nodes change how an art behaves, not only how hard it hits.
- **Conversion and triggers.** Fire converted to Lava by a Dao, or "when X happens, do Y", give
  builds their signature combos.
- **Several kinds of threat.** Body, qi and soul attacks, damage over time, curses and layered
  defences, with enemies that punish one-note builds, so a build must answer more than damage.
- **Spiritual power (linh lực) as the fight's economy.** Long fights drain it, so sustain is a
  build choice too.
- **Preparation counts.** Formations laid, talismans drawn, poison applied and ground chosen
  before a fight, in the spirit of the game's "build with the system" core.
- **Fighting above your realm (vượt cấp)** is the payoff a great build earns, against realm
  suppression.
- **Every hit explains itself** with a Breakdown, so a player can see why a build won or lost.

**Must be solved in the design:**
- The Đạo Đồ and the Way price everything in W, which is additive (1 W = +1 % attack).
  Multiplying layers break that pricing, so the W scale, `dao_premium` and capability tiers need
  a decision.
- NPCs need a cheap abstract form: 5,000 cultivators cannot run full fights each season. The
  player's and the NPCs' power must stay comparable.
- Fights stay deterministic from the seed, and readable in the Debug Terminal.
- Heavenly Tribulation (#22) depends on Combat, so Combat comes first.

### World Map (#25, with World Generation #27)

**User intent:** generate an open world map that players travel across. There are hidden places
that players can find clues for. Distance between places is reflected in the game: NPCs
travelling, sects, kingdoms, culture, economy, environment and more. Each location has stats,
much like a Dwarf Fortress map. Some places are good for planting certain herbs and plants, or
good for other specific things.

**Ideas to explore:**
- **Layered generation.** Seeded elevation, rainfall, temperature and drainage give biomes and
  rivers. A cultivation layer sits on top: spiritual qi density (linh khí), five-element
  affinity, dragon veins (long mạch) and miasma.
- **A location's stat block:** qi density, element affinity, soil, climate, danger, resources,
  population, ruler, culture and trade access.
- **Places that matter to a build.** A Fire root cultivates faster near a volcano, a Water herb
  thrives in a wet valley, some herbs grow in one kind of place only, and where a character sets
  a cave dwelling (động phủ) or field is a real decision. Fighting on Fire-rich ground could
  favour Fire arts.
- **Distance as a cost.** Travel time depends on terrain and route: road, river, flight by realm,
  or teleport arrays (truyền tống trận) that sects control.
- **News and goods travel too.** Rumours reach far towns late. Prices differ by distance from
  the source, so trade routes pay. A sect's reach fades with distance, and geography shapes
  borders and cultures.
- **Hidden places:** secret realms (bí cảnh), ruins and dead cultivators' cave dwellings, placed
  by the world's history, so a famous dead NPC's cave can really be there.
- **Clues narrow the search.** A rumour names a region, a jade slip (ngọc giản) a mountain, a torn
  map a valley. Clues can be bought, found or false, and the player's own map only shows what
  they have seen.
- **The map changes.** Over-harvested veins thin out, wars move borders, great battles scar the
  land, and secret realms open on cycles.

**Must be solved in the design:**
- The living world must stay cheap: a tick for 5,000 cultivators on a large map, and the save
  size that map needs.
- How much simulation is per region and how much per location.
- How a map reads in a text terminal, and later in the Game UI.
- The move from today's region-and-place graph, and what that does to Market, Sects, Spirit
  Fields, Events and the balance bots that rely on it.

### NPC Traits (#42)

Recorded 2026-11-10 at the user's request, to be designed later.

**User intent:** a trait system for NPCs, similar in spirit to the trait systems of grand-strategy character games
(personality, lifestyle and congenital traits). Traits decide how an NPC acts around events (what it chooses, whom it
helps or betrays, what it risks) and somewhat affect its stats. The goal is a world that feels more realistic and
lively. Not urgent: it can come after the world map and sects.

**Ideas to explore (not decisions):**
- Trait kinds: personality (greedy, cautious, ambitious, righteous, ruthless), lifestyle (alchemist, swordsman,
  recluse), congenital or fate-given (heaven-favoured, ill-starred), and traits gained from events (scarred, vengeful).
- Stat effects as plain modifiers through the Modifier System (a trait is one more modifier source on the Character
  Stats sheet); behaviour effects as weights on event choices and Living World Tick actions.
- Opposed traits (cautious vs reckless) and how NPCs regard others with shared or opposed traits (attitude in NPC
  Interaction & Dialogue, sect loyalty).
- Whether the player has traits too, or only NPCs; whether the LLM Game Master reads traits for narration.
- Cost: traits per NPC across 5,000 cultivators must stay cheap in the season tick and the save.

---

### NPC Relationships (#46)

Recorded 2026-11-15 at the user's request, to be designed later.

**User intent:** a relationship system for NPCs.

**Ideas to explore (not decisions):**
- Kinds of tie: master and disciple (sư đồ), sworn siblings (kết nghĩa), Dao companions (đạo lữ), friends, rivals,
  enmity and blood feuds (thù hận), debts of gratitude (ân tình), family and clan.
- How ties form, change and end: shared events, fights (Power Rankings world fights), sect life, rescues and
  betrayals, and death passing a feud on to disciples or kin.
- What ties change: event choices and Living World Tick actions, who helps or takes revenge, sect politics and
  succession, quest offers, and the LLM Game Master's narration.
- **Conflict to settle:** NPC Traits rule 16 computes opinion from traits and stores none for NPC pairs. Options
  include keeping computed opinion and storing only named ties, or storing them only for notable NPCs.
- Cost: across 5,000 cultivators the ties must stay cheap in the season tick and the save (a cap per person, or ties
  only between people who have met).
- The player's side: whether the player's ties use the same model as the stored attitude to the player (Quests,
  Formulas E).

---

## Next Steps

Done (through 2026-11-29): the systems enumeration; 110-level Realms ladder and breakthrough curve (calibrated in v5
loader & Stage 11B, no retune needed); full Combat engine (#21, #21a, #21b, #40, #41) ported to Godot with full Python
parity, combat formation diagrams (#17), Darkness (`am`) stacks (`Shadow Veil` / `Shadow Erosion`), `curse_reflect`
(`A Fair Copy`), `diagram_always`, and real-fight `save_fight_meters` writeback (`3941106f`); Đạo Đồ v5 frozen map,
content fill, loader (`DaoDoTree.load_map()`), and PoE-style `DaoDoScreen` UI; Fixed Continent (`#25`, `#48`, 705
provinces) with painted far/near maps and World Depth Stages 0–11 (`world_history.json`: 56 depth owners, 1,909
people, 965 events, 2,054 ties, 21 beasts, land-roll births & sect admission F20/F21); Sects (`#26` + war-weariness
retune `3941106f`), Regional Economy (`#43`), Trade Goods (`#45`), Cave Abode (`#47`), Spirit Herbs (`#14`), Alchemy
(`#15`); Traits v2 (`#42`, 151 traits), NPC Relationships (`#46`), NPC Interaction & Dialogue (`#30`), Event Engine
(`#23`), Template Quests (`#31`), Heavenly Tribulation (`#22`, default-on New Game toggle `3941106f`), Codex & Karmic
Carryover (`#12`); Power Rankings (`#44`, Track 1 complete in `31cd736e`: post-Đạo-Đồ `POST_DAO_DO_TYPICAL` reference
fighters & `t6` mirrors, `k_max = 256` recalibration with 0 saturation / 0 clipping, offline 1,769-entry
`cast_ratings.json` precompute, `RatingService` digest validation & Rule 16 fallback, `power-rankings.md` &
`docs/data-schemas.md` synced); Godot HUD & illustrated carved-hardwood/brass windows (`#37`); Track 4 GDD sync
(`84bc1692`) & Phase A closeout (`1f0a5fda`); and **core/plumbing reverse-doc + `full` `/design-review` GDDs (`#1–5`,
`#33`, `#36`)** — all 7 `APPROVED` (R3/R4, `0` blocking, 2026-11-28/29).

**Next (2026-11-30 — aligned with `production/todo.md` & `production/plans/phase-c-milestones.md`):**

- [x] **Phase A — User reviews & small calls (COMPLETE 2026-11-28):** Đạo Đồ v5 filled content approved (`design/dao-do/content-decisions.md`
      #1–35, Metal 6/200 kept sparse), 2 non-Darkness unscoped lines resolved (`red-debt-rite`, `lone-branch-sword`),
      and Stage 11 minor advisories closed (`the-pivot-does-not-turn`, moved seats 214/184/193 `levels`, 12 minor seats confirmed in `cc1a2233`).
- [x] **Phase B — Complete GDD coverage & single holistic review gate (COMPLETE 2026-11-29):**
      - All 47/47 system GDDs complete (`#1–5`, `#33`, `#36`, `#16`, `#18`, `#19`, `#20`, `#24`, `#11`, `#32`, `#35`, `#34` independently `APPROVED`; 36 `INTENT UNKNOWN` OQs ratified; Group-2 backfill across 43 GDDs complete).
      - `/review-all-gdds` Round 1 (`44d95183`, `28` blockers fixed) + Round 2 (`c89b0b2b`, `5` ripple blockers + `5` warnings fixed) closed with **0 remaining blockers** (`design/gdd/gdd-cross-review-2026-11-29.md`, `entities.yaml` **674 entries, 0 errors**).
      - `/consistency-check` PASS + `/gate-check` (`production/gate-checks/gate-technical-setup-2026-11-29.md`, `CONCERNS`, `0` blockers; Risks #1–#4 accepted by user 2026-11-29) advanced `project.stage` to **Technical Setup**.
- [ ] **Phase C — Bounded Staging Plan (`production/plans/phase-c-milestones.md`):**
      - **M0 (Technical Setup — closing now):** `14/14` Accepted ADRs + `/architecture-review` + `/create-control-manifest` DONE; Track 2A/2B/2C DONE (`1,774/1,774` GdUnit4, release-export ratings-ON smoke exit `0`); closing Track 2D (`WorldTicker <= 150 ms`, `W5`, `W7`), Locked Ruling A4 calibration, Track 3 hygiene/`W1–W10` owners/M1–M3 plan, and `/test-setup` (`.github/workflows/tests.yml`) ahead of `/gate-check` (`Technical Setup → Pre-Production`) and `/create-epics`.
      - **M1 (Craft & Economy Redesigns + A3 Sinks):** UX specs (`refining-window.md`, `talisman-screen.md`, `beasts-window.md`, `market-window.md`), `#16` Artifact Refining, `#18` Talismans (+ 8 R2–R4 materials), `#19` Spirit Beasts v2 & Spirit Insects, `#20` Two-Tier Market & Auctions (`21st WorldDB table`), Locked Ruling A3 `world_sim.gd` sink calibration (`AC-RE-37`), and `W1`/`W3`/`W4`.
      - **M2 (Progression, NPC Builds, Achievements & Guidance):** UX specs (`birth-creation.md`, `codex-achievements-book.md`, `#35` updates), `#24` NPC Builds B1–B4 + `cast_ratings.json` (`1,769/1,769`), `#11` Progression Edges B1–B3, `#32` Achievements B1–B3 (`40` badges), `#35` Guidance Layer B1–B4, side-tree tab, 4 pending out-of-fight Đạo Đồ Effects, and `W2`/`W6`.
      - **M3 (Localization, Audio & Scoped Alpha `#39` The Way):** `#34` Localization L1–L4 (`W8`/`W9`/`W10`), `#38` Audio integration *(separate audio thread)*, and `TR-dao-001` ADR + scoped Alpha subset (`10–15` flagship Ways) of `#39` The Way (*Đạo*).
- [ ] **Phase D — Art integration, post-Alpha content waves & release polish:** verify/wire remaining 21 Spirit Beast portraits once finished by the parallel art session (80 v2 trait medallions & 63 sect silhouettes already wired in `ea068afd`; do not edit `assets/portraits/` outside the art session), remaining ~79–84 `#39` Ways, post-Alpha `zh_CN`/`zh_TW` copy pass, ~~optional Great Projects (`production/plans/handoff-great-projects.md`)~~ **#49 Great Projects Implemented** (`d1-great-projects` 7/7 Done, 2026-12-02; `production/qa/evidence/great-projects-e2e-verification-2026-12-02.md`), optional integer-keyed combat hot loop (`power-rankings.md` OQ 9), optional multi-fighter combat for the 31 parked records (`design/world/depth/builds/postponed-2026-11-26.json`), and pre-release checklists (`/release-checklist`, `/launch-checklist`).
