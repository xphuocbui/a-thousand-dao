# NPC Build Generation (Tạo Dựng Nhân Vật NPC)

> **Reverse-documented & Targeted Redesign** — reverse-documented from `src/gameplay/build/build_generator.gd`, `src/gameplay/world/cast_builds.gd`, `src/gameplay/world/world_builder.gd`, `src/gameplay/world/world_ticker.gd`, `src/gameplay/dao_do/dao_do_tree.gd`, `src/gameplay/combat/fight/fighter_compiler.gd`, `src/gameplay/combat/ranking/rating_service.gd`, and `assets/data/world_generation.json` on `2026-11-29` at commit `d154b047`, extended with user-ratified redesign rulings (**Q1–Q4**) and **12 bundled contract alignments** closing provisional `#24` contracts across `#10` Đạo Đồ, `#13` Item Database (`OQ #26`, `OQ #30`, `AC-ID-102`), `#16` Artifact Refining (`OQ #5`), `#17` Formations (`OQ #6`), `#18` Talismans, `#19` Spirit Beasts & Spirit Insects (`OQ #1`), `#20` Market & Spirit Stone Economy (`Rule 11`), `#26` Sects & Missions (`Rule 20b`), `#41` Effects (`AC-EF-34`), and `#44` Power Rankings (`Rule 11`, `Rule 16a`).
> **Status**: Designed (Hybrid Reverse-Doc + Targeted Redesign — ready for `/design-review`)
> **Creative Director Review (CD-GDD-ALIGN)**: APPROVED (Self-Check) 2026-11-29 — verified on disk across all 8 sections against `game-concept.md` Pillars 1–5 & Anti-Pillars: every Player Fantasy moment is backed by concrete Part B rules (one ruleset for everyone, Tier-C `thien_phu` fidelity, dynamic progression & QR→FE set growth, zero-write lazy Natal tenure honoring abstract seasonal tick, uncapped Rule 11 runtime slots honoring `scale-without-caps.md`, sole `#44` rating authority, flag-gated `#17` `<= 25%` diversity & bounded `#19` companions)
> **Author**: user + agents (game-designer, systems-designer, lead-programmer, qa-lead, creative-director)
> **Last Updated**: 2026-11-29
> **Last Verified**: 2026-11-29
> **Implements Pillar**: Pillar 1 (Your Dao, Your Name), Pillar 2 (Every Number Is Bounded and Visible), Pillar 3 (Power Is Built, Not Given), Pillar 4 (Every Season Counts), Pillar 5 (A World That Remembers)

## Summary

NPC Build Generation (*Tạo Dựng Nhân Vật NPC*, `#24`) enforces Ten Thousand Daos' foundational systemic contract — **"one ruleset for everyone"** (`game-concept.md`): every procedural cultivator, every one of the `1,748` living authored cast members (`1,909` total in `world_history.json`), and every Spirit Beast (*Linh Thú*) is instantiated as a real `Character` record with real `WorldDB` items, Cultivation Techniques (*công pháp*), Đạo Đồ (the skill tree) allocations, Craft Mastery (*đạo nghệ*) ranks, and Combat compilation outputs under the exact same mechanics the player builds inside. This Hybrid GDD pairs the **Part A Live Baseline (`d154b047`)** — `BuildGenerator`, `CastBuilds`, `WorldBuilder` cast/random-fill/unique-item placement, `WorldTicker`, `FighterCompiler`, and `RatingService` — with a **Part B Targeted Redesign (Phases B1–B4)** incorporating all four user-ratified rulings (**Q1–Q4**) and **12 bundled contract alignments**: **(Q1)** dynamic NPC build progression on stage-up and realm breakthrough (`level_peak` + incremental Đạo Đồ allocation, technique layer growth, `#13` OQ `#30` held-gear set-completion equip pass closing `AC-ID-102`, 2nd auxiliary slot unlock at `LK → TC`, `+2` craft skill advancement, deterministic sect-lineage/realm baseline refresh when Market `#20` has not already filled the new realm tier, and keeping `1/2/3` strictly as worldgen starting budget while uncapping runtime equip slots to player Rule 11 `EquipSlots` capacity under `scale-without-caps.md`, closing `#13` OQ `#26`); **(Q2)** fixing the critical `1,312` Tier-C empty-`thien_phu` defect via isolated person-keyed deterministic rolls (`cast_tp:<key>`, zero `game_seed` drift), keeping cast `perks` authored-only while deterministically deriving `background = "rich_family"` from authored noble upbringing traits (`clan_heir`/`mortal_noble`) and rolling peak-stage `fate_start_share` on an isolated `game_seed`-mixed stream (`<seed>:cast_fate:<key>`), and formally designating `#44` `RatingService` as the sole combat power metric when `combat_rankings.enabled == true` (routing `world_ticker.gd:129, 134` `defeated_by_lesser` and `duel_kill_p` through ratings while keeping `BuildGenerator.power_of` strictly as the `--ratings off` / headless fallback); **(Q3)** zero-write lazy Natal Treasure nourishment (`natal_attuned_season`, `tenure_frac = 0.50`, `2×` with Capability `#3`, quantized `build_sig` bucket) for Core Formation+ (`realm >= 2`) NPCs closing `#16` OQ `#5`, plus expanding `_train_skills()` across **all 6 craft skills** (`dan_dao`, `linh_thuc`, `tran_phap`, `luyen_khi`, `phu_luc`, `ngu_thu`) from both archetype and rolled `NpcTraits` callings and backfilling `ngu_thu >= 1 + r` on all `16/16` authored cast beast owners (unblocking `#20` Stage-2B auctions); and **(Q4)** Phase B4 combat loadouts for `#17` Combat Formation Diagrams (pre-selected `person.diagram` filtered by `sects_teaching.json` + `tran_phap` + `realm_min`, gated on `npc_use = false` until Phase C census confirms `<= 25%` `diagram_share_max`), `#18` `phu_luc`/`talisman_maker` real-fight talisman pouches (excluded from `#44`, zero random *Phù Bảo*), and `#19` bounded procedural `ngu_thu`/`beast_tamer` beasts/colonies (`npc_generated_beasts_max = 80`, `npc_generated_colonies_max = 40`, conserved `BeastKeeper.npc_season` upkeep, closing `#19` OQ `#1`) alongside all 12 pipeline, allocator, sect-lineage, Market `#20` surplus-swap, beast-profile, config-externalization, and `cast_ratings.json` regeneration alignments.

> **Quick reference** — Layer: `Feature` · Priority: `MVP` · Key deps: `Data-Driven Config (#1), Deterministic Simulation Core (#2), World Database (#3), Save/Load (#5), Spiritual Roots (#6), Character Stats (#7), Realms & Bottlenecks (#8), Cultivation Techniques (#9), Đạo Đồ (#10), Progression Edges (#11), Item Database (#13), Artifact Refining (#16), Formations (#17), Talismans (#18), Spirit Beasts & Spirit Insects (#19), Market & Spirit Stone Economy (#20), Combat (#21), Sects & Missions (#26), World Generation & History (#27), Living World Tick (#28), NPC Interaction & Dialogue (#30), Balance Simulation Harness (#33), Modifier System (#40), Effects System (#41), NPC Traits (#42), Power Rankings (#44), NPC Relationships (#46), Provinces (#48)`

## Overview

In Ten Thousand Daos, the continent holds at least `5,000` simulated cultivators (`1,748` living authored cast members across `50` active sects and outside groups plus `~3,252+` procedurally generated cultivators, alongside `21` authored living Spirit Beasts). **NPC Build Generation (`#24`)** is the build-assembly and lifecycle-evolution engine that turns a bare identity (realm, stage, Spiritual Root [*linh căn*], sect, archetype, and authored spec or procedural roll) into a fully legal, combat-compilable character inside `WorldDB`.

Rather than assigning opaque NPC stat multipliers, System `#24` constructs every NPC through the exact same building blocks the player uses: Innate Talents (*thiên phú*), main and auxiliary Cultivation Techniques (*công pháp*), Đạo Đồ (the skill tree) passive allocations and Capabilities (*thần thông*), Magic Treasures (*pháp bảo*) placed in `EquipSlots`, Craft Mastery (*đạo nghệ*) levels, Natal Treasure (*bản mệnh pháp bảo*) nourishment, Combat Formation Diagrams (*trận đồ*), real-fight Talisman (*phù lục*) pouches, and Spirit Beast (*linh thú*) / Spirit Insect (*linh trùng*) companions.

This GDD uses a **Hybrid Reverse-Document + Targeted Redesign** structure:
- **Part A — Live Baseline (`d154b047`):** Documents the exact shipped behavior across `BuildGenerator` (`build_generator.gd`), `CastBuilds` (`cast_builds.gd`), `WorldBuilder` (`world_builder.gd`), `WorldTicker` (`world_ticker.gd`), `DaoDoTree` (`dao_do_tree.gd`), `FighterCompiler` (`fighter_compiler.gd`), `RatingService` (`rating_service.gd`), and `world_generation.json`, cataloging `15` verified baseline defects (`NB-D01..NB-D15`).
- **Part B — Targeted Redesign (Phases B1–B4):** Closes every live defect and cross-system provisional contract across four staged, testable implementation phases:
  - **Phase B1 (Core Build Fidelity & Dynamic Progression):** `_allocate_tree` before `_equip_build`, Tier-C `thien_phu` backfill, cast upbringing/fate alignment, dynamic `on_stage_up` / `on_breakthrough` progression (including `#13` OQ `#30` held-gear set-equip and uncapped Rule 11 runtime slots closing `#13` OQ `#26`), allocator fixes (Chaos focus, `purity_mult`, safety cap, `npc: false`, Cap `#16/#17` exclusivity), `RatingService` world-duel authority, legacy `c.traits` retirement, and externalizing all `5` hardcoded `build_generator.gd` constants.
  - **Phase B2 (High-Realm Natal, 6-Skill Mastery, & Sect/Worldgen Wiring):** Lazy `natal_attuned_season` on Core Formation+ NPCs (closing `#16` OQ `#5`), full 6-skill `_train_skills()` + `16/16` authored beast-owner `ngu_thu` backfill, `scripture_pavilion` worldgen/intake ordering fix, `sects.md` Rule 20b `lineage` & `tree_route` hooks, and QR 2-piece set 1-worn/2nd-held enforcement (`#13` Rule 22e).
  - **Phase B3 (Unified Market Swap & Beast Creature Compilation):** Unified NPC equip/surplus-swap contract with `#20` Rule 11 (`g_eval > 0 && fit_raw >= 0`, Natal/unique/set protection, `#30` Rule 9 & Rule 18 `shelf_protected` ban) and dedicated `c.is_beast` creature compilation (`beast.power_mult = 1.1`) in `FighterCompiler`.
  - **Phase B4 (New-System Combat Loadouts — Flag-Gated Census Rollout):** Pre-selected `#17` Combat Formation Diagrams (`npc_use` gated on `#17` OQ `#6` `<= 25%` diversity census), `#18` `phu_luc`/`talisman_maker` real-fight talisman pouches (excluded from `#44`, zero random *Phù Bảo*), and `#19` bounded procedural `ngu_thu`/`beast_tamer` beasts/colonies (`npc_companions_enabled` gated on census, closing `#19` OQ `#1`).

## Player Fantasy

When you inspect a Core Formation (*Kết Đan*) Elder of *Băng Tâm Cung* or challenge a wandering Sword Cultivator (*Kiếm Tu*) on the road, you are not fighting an abstract number scaled to your level — you open their character sheet and see a living build constructed under the exact same laws you play by: their Spiritual Root (*linh căn*) purity scaling their Đạo Đồ paths, their sect's lineage Cultivation Technique (*công pháp*) slotted beside secret arts, a decades-nourished Natal sword humming at their side, a sect-taught combat formation diagram (*trận đồ*), or a loyal Spirit Beast (*linh thú*) grown beside them (Pillar 1, Pillar 3). When a Qi Refining (*Luyện Khí*) rival holding one half of a two-piece heirloom set survives to break through to Foundation Establishment (*Trúc Cơ*) ten years later, they actually spend their newly earned Đạo Đồ points, equip the second heirloom piece to awaken their set bonus, and climb the Power Rankings on merit (Pillar 4, Pillar 5). Every modifier, slot limit, nourishment year, and rating term opens into a readable `Breakdown` with zero secret NPC stat cheats and zero rubber-banding (Pillar 2).

## Detailed Design

### Core Rules

1. **Scope, Layer Boundary, & "One Ruleset for Everyone."**
   - This GDD owns: procedural NPC build assembly (`BuildGenerator`), authored cast build instantiation (`CastBuilds`), dynamic NPC build progression on stage-up and realm breakthrough (`BuildGenerator.on_stage_up`, `BuildGenerator.on_breakthrough`), high-realm NPC Natal Treasure attunement & lazy nourishment evaluation, 6-skill Craft Mastery (*đạo nghệ*) initialization & growth, NPC combat loadout assignment (`#17` Diagrams, `#18` Talisman pouches, `#19` bounded procedural companions), the unified NPC equip/surplus-swap contract shared with Market (`#20` Rule 11), `FighterCompiler`'s dedicated Spirit Beast compilation branch, and the `cast_ratings.json` / `build_sig(p)` regeneration gate for Phase C build-affecting changes.
   - This GDD does **not** own: province land qi rolls (`linh-can.md` `#6`), innate stat curves or `StatSheet` aggregation (`character-stats.md` `#7`), realm ladder math (`canh-gioi.md` `#8`), Đạo Đồ graph topology or purity scaling (`dao-do.md` `#10`), item generation formulas or equip-slot definitions (`item-database.md` `#13`), sect admission F20/F21 or continent placement (`sects.md` `#26`, `world-generation.md` `#27`), seasonal cultivation/breakthrough probabilities or death settlement (`living-world-tick.md` `#28`), market pricing/auctions (`market.md` `#20`), or Elo panel search/matchmaking (`power-rankings.md` `#44`).

2. **Canonical Build Assembly Pipeline & `scripture_pavilion` Ordering (Bundled Alignments `#1` & `#6`).**
   - **Mandatory Assembly Order (`_allocate_tree` BEFORE `_equip_build`, Bundled `#1`):** Both `BuildGenerator.create_person` (`build_generator.gd:112–115`) and `CastBuilds.make` (`cast_builds.gd:53–95`) MUST assemble non-beast cultivators in the following strict order:
     1. *Identity, Root, Innate Talents, Traits, & Edges:* `realm_index`, `stage`, `level = level_peak = stage_first_level`, `age`, `linh_can`, `thien_phu` (rolled or authored + Tier-C backfill), `archetype` (`_fit_archetype` for procedural), `npc_traits` (`NpcTraits.roll` or `NpcTraits.from_authored` + `grant_authored`), `background`/`perks`, and mature `bt_fate` (if starting at peak stage).
     2. *Cultivation Techniques (*Công Pháp*):* Learn and slot `main_tech` and `aux_tech` (with realm-capped layers), honoring sect `lineage` once exported (Rule 5e) and `scripture_pavilion` `lib` bonus.
     3. *Đạo Đồ (the skill tree) Allocation:* Open start node, authored `targets` (for cast) or sect `lineage.tree_route` notables (once exported), then greedy `allocate()` on remaining `tree_points`. Running Đạo Đồ **before** gear equipping guarantees that all tree `than_thuc_pct`, `artifact_slots`, and Capabilities `#2` (*Divided Divine Sense*) / `#3` (*Treasure Nurtured Within*) are live when `StatSheet.build` and `EquipSlots.slot_for` run!
     4. *Gear Generation & Equipping:* Build fresh `StatSheet.build(c, gd, db, tree)` (now including Đạo Đồ), generate/instantiate worldgen gear within starting budget `n_start(r)` (Rule 4d), and place each piece via `EquipSlots.slot_for` (storing excess QR 2-piece set pieces unequipped in inventory per Rule 4d).
     5. *Craft Mastery (*Đạo Nghệ*) Training:* Populate all `6` craft skills from archetype, `npc_traits.calling`, authored `skills`, and beast-owner `ngu_thu` backfill (Rule 8).
     6. *Natal Attunement & New-System Loadouts:* Attune Natal Treasure if `realm_index >= 2` (Rule 7); pre-select combat formation diagram when `npc_use == true` (Rule 9a); equip talisman pouch for `phu_luc >= 1` / `talisman_maker` (Rule 9b); spawn bounded companion for `ngu_thu >= 1` / `beast_tamer` when `npc_companions_enabled == true` (Rule 9c).
     7. *Persistence & Power Cache:* Commit `db.put("people", fresh)`, link `Ties.set_master` if `master_id != ""`, and cache fallback `power = power_of(c)`.
   - **Fixing `scripture_pavilion` Worldgen & Intake Ordering (Bundled `#6`):** Live `build_generator.gd:198` computes `lib = 0.15 × ProvinceBuildings.sect_hall(_db, c.sect_id, "scripture_pavilion")` (`province_buildings.json:354`), but currently evaluates to `0.0` in two primary paths:
     - *Worldgen (`world_builder.gd:102–114`):* `_step_random_fill(rng)` runs at line `102`, BEFORE `Provinces.build()` (`:108`), `ProvinceBuildings.place_start()` (`:111`), and `ProvinceBuildings.tally_halls()` (`:114`). Phase B2 moves `Provinces.build()`, `ProvinceBuildings.place_start()`, `ProvinceBuildings.project()`, and `ProvinceBuildings.tally_halls()` strictly **before** `_step_random_fill(rng)` (keeping `MapProduction.season()` and `WorldEconomy.build()` after `_step_money()` as before, since `ProvinceBuildings.place_start()` reads only places, sects, and `provinces` — never random cultivators!).
     - *Seasonal Intake (`world_ticker.gd:286–367`):* Random newcomers are created at line `294` with `sect_id: ""` BEFORE `SectAdmission.fill_claims()` assigns `rec["sect_id"] = sid` at line `341`. Phase B2 either runs `SectAdmission.fill_claims()` over pre-rolled `(birthplace, linh_can, thien_phu)` candidate stubs before invoking `_builds.create_person(rng, opts)` with `sect_id`/`sect_rank`/`master_id` already populated, OR re-equips the admitted newcomer's main/aux techniques with live `sect_id` and `scripture_pavilion` `lib` immediately upon admission (preferred: pre-stub admission so traits, master lean, `scripture_pavilion`, and sect lineage all apply cleanly in one `create_person` pass!).

3. **Procedural NPC Assembly, Legacy `c.traits` Retirement, & Config Externalization (Bundled Alignments `#9` & `#11`).**
   - **Archetype Fitting (`build_generator.gd:157–166`):** An archetype never mutates a Spiritual Root (`linh-can.md` Rule 15). If an NPC's rolled/passed `linh_can` lacks any element listed in `archetype.elements`, the NPC keeps the archetype with probability `archetype_keep_chance = 0.20` and otherwise re-picks weighted from archetypes whose elements are all owned by `linh_can`.
   - **Background Edges & Peak-Stage Fate (`build_generator.gd:82, 86–89`):** Procedural non-beast NPCs receive `ProgressionEdges.assign_npc_edges(c, gd, rng)` (`rich_family` `15%`, random birth `blessing` perk `5%` from `character_edges.json:34–35`). Any non-beast NPC starting at peak stage (`stage == stage_count(r) - 1`) rolls `bt_fate = {"realm": r, "ok": roll < fate_start_share[r]}` (`[0.005, 0.002, 0.0, 0.0]`) so mature-world bottlenecks do not surge on Turn 1.
   - **Retire Legacy `c.traits` Write (Bundled `#9`):** Live `build_generator.gd:80–81` still writes `2` legacy flavor IDs into `c.traits` (`people.traits_per_person = 2`, `world_generation.json:300`) alongside `NpcTraits.roll(...)` into `c.npc_traits` (`:111`). Phase B1 stops writing `c.traits` in `BuildGenerator` (leaving `c.traits = []` on new records for backward Save/Load compatibility), marks `people.traits_per_person` retired in `world_generation.json`, and migrates the sole remaining legacy consumer (`src/gameplay/events/event_context.gd:94`) to read `npc_traits`.
   - **Externalize All 5 Hardcoded `build_generator.gd` Constants (Bundled `#11`):** Every gameplay constant currently hardcoded in `src/gameplay/build/build_generator.gd` moves into `assets/data/world_generation.json` under `npc_builds`:
     1. `tech_layers_per_realm: 3` (replaces hardcoded `3 * (c.realm_index + 1)` at `:207, :231`);
     2. `cong_phap_tier_max: 3` (replaces hardcoded `clampi(..., 0, 3)` at `:199, :214`);
     3. `artifact_grade_cap_base: 1` and `artifact_grade_cap_max: 4` (replaces hardcoded `mini(1 + c.realm_index, 4)` at `:238`);
     4. `tree_score_jitter: 0.5` (replaces hardcoded `rng.randf() * 0.5` at `:298`);
     5. `skill_level_jitter_max: 1`, `skill_level_min: 1`, `skill_level_max: 9` (replaces hardcoded `rng.randi_range(0, 1)` and `clampi(..., 1, 9)` at `:322`);
     *(plus algorithmic dedup cap `aux_retry_attempts: 3` at `:219`).*

4. **Authored Cast Instantiation, Tier-C `thien_phu` Fix, Upbringing Mapping, & Starting Budget vs. Runtime Slots (Q1, Q2, Bundled `#3` & `#8`).**
   - **Fixing the Critical `1,312` Tier-C Empty `thien_phu` Defect (Q2):** In live `assets/data/world_history.json`, all `1,748` living cast members have `cast_builds` entries, of which `436` (Tier-A/B) specify `thien_phu` and **`1,312` (Tier-C) have `thien_phu: {}`**. Live `CastBuilds.make` (`cast_builds.gd:40–41`) copies only present keys, leaving `1,312` living cast members with empty `thien_phu = {}` (causing `Character.base_stat` / `StatSheet` fallbacks to collapse their talent variance). Phase B1 fixes this deterministically:
     - Initialize a dedicated isolated RNG stream **`tp_rng`** seeded by **`RngUtils.stable_hash("cast_tp:%s" % str(p.key))`** (zero `game_seed` mixing — identical across every playthrough, and completely isolated from `cast_build:<key>` so existing affix and tree rolls do not shift!).
     - Call `var rolled_tp: Dictionary = CharacterFactory.roll_thien_phu(gd, tp_rng)`.
     - For every innate talent key `def.id` in `gd.thien_phu_defs()`: copy `int(b.thien_phu[k])` if authored and present in `b.get("thien_phu", {})`, else fill `int(rolled_tp[def.id])`. Authored Tier-A/B talents remain 100% verbatim; partial records fill only missing keys; all `1,312` Tier-C cast receive full, realistic, deterministic `thien_phu` distributions (`N(50, 15)` clamped `[1, 100]`).
   - **Authored Cast Perks, Upbringing-Derived `rich_family`, & Mature Peak-Stage Fate (Q2):**
     - *Perks:* Authored cast `perks` remain strictly authored-only (`b.get("perks", [])` when present; NEVER randomly rolled via `ProgressionEdges.assign_npc_edges`).
     - *Background:* If `b` authors an explicit `background`, keep it; otherwise derive `c.background = "rich_family"` deterministically whenever the cast member's authored `p.traits.upbringing` (normalized via `NpcTraits.from_authored`) is in `world_generation.json:npc_builds.rich_family_upbringings` (default `["clan_heir", "mortal_noble"]` — matching live `traits.json` upbringing IDs, where `77` living cast are `clan_heir` [*thế gia tử*] and `16` are `mortal_noble` [*quý tộc phàm trần*]; `93` total). *(Schema note: live `traits.json` defines `clan_heir` and `mortal_noble` rather than `"noble_house"`; configuring `rich_family_upbringings` in `world_generation.json` makes the mapping data-driven.)*
     - *Peak-Stage `bt_fate`:* Currently `0` of `1,748` living cast start at stage `3` (`stage` counts: `{0: 547, 1: 617, 2: 584}`). To guard any future authored cast entry starting at `c.stage == gd.stage_count(c.realm_index) - 1`, roll `c.bt_fate = {"realm": r, "ok": fate_rng.randf() < fate_start_share[r]}` on an isolated **`game_seed`-mixed keyed stream** `RngUtils.stable_hash("%s:cast_fate:%s" % [game_seed, str(p.key)])` (`bt_fate` is excluded from `build_sig(p)`, so `cast_ratings.json` remains 100% game-seed-independent!).
   - **Cast Tree Leftover Focus (Bundled `#3`):** In `CastBuilds.make` (`cast_builds.gd:92–93`), after opening the shortest route to each authored `tb.targets` (and sect `lineage.tree_route` targets once exported, Rule 5e), spend any leftover `c.tree_points` via `builds.allocate(c, rng, focus)` where `focus` is the ordered deduplicated array **`[start_id] + archetype.tree_focus`** (falling back to `[c.linh_can.strongest_element()]` if `start_id == ""`), replacing bare `[start_id]` so Tier-C cast whose `targets` are short or empty still build cohesively around their archetype.
   - **Worldgen Starting Gear Budget (`1/2/3`) vs. Uncapped Runtime Equip Slots (Q1, Bundled `#8`, closing `#13` OQ `#26` & enforcing `#13` Rule 22e):**
     - *Worldgen Starting Budget:* `artifacts_base = 1`, `artifacts_per_realm = 1`, `artifacts_max = 3` (`world_generation.json:310–312`) defines strictly the **starting gear count at worldgen/creation**: `n_start(r) = min(1 + r, 3)` (`1` at Qi Refining, `2` at Foundation Establishment, `3` at Core Formation / Nascent Soul / Deity Transformation).
     - *QR 2-Piece Set 1-Worn / 2nd-Held Rule (Bundled `#8`, `item-database.md` Rule 22e / `AC-ID-102`):* During `CastBuilds.make`, at most `n_start(c.realm_index)` gear entries are equipped at world start (`1` for Qi Refining cast); any additional entries in `b.gear` beyond `n_start(r)` (or any entries listed in an explicit `b.held_gear` array once exported by `export_world.py`, covering the `3` Tier-A Qi Refining 2-piece set holders `to_mo_van`, `du_chuc_nhi`, and `nhieu_ha_loi` per `item-database.md:403`) are instantiated into `WorldDB` with `owner_id = c.id` and left **unequipped (`Held`)** in inventory until their Foundation Establishment breakthrough equips them (Rule 6b).
     - *Uncapped Runtime Equip Capacity (Q1, closing `#13` OQ `#26` under `scale-without-caps.md`):* Once the world starts, `artifacts_max = 3` **NEVER** caps NPC equipped gear. At runtime (breakthrough equip passes, unique-item placement, looting, inheritance, and Market `#20` Barter/Auction acquisitions), every NPC's equippable capacity is the exact player **Rule 11 `EquipSlots` capacity** (`equip_slots.gd:82–167`): `5` base slots (`weapon: 1, armour: 1, ring: 2, necklace: 1`) `+ extra_slots_by_realm[r]` (`2/3/4/5/6`) `+ floor(slot_than_thuc / (1.75 × ds_ref[r]))` `+ artifact_slots` `+ Cap #2 (+1)` `+ Cap #3 (+1)`, honoring `single_artifact` (`CombatPower.controlled`). High-realm NPCs can therefore grow organically beyond `3` equipped artifacts and complete `4–5` piece sets under identical player rules.

5. **Đạo Đồ Greedy Allocator Alignment, Safety Budget, `npc: false` / Cap `#16/#17` Guards, & Sect Lineage (Bundled Alignments `#2`, `#4`, `#5`, `#6`).**
   - **Chaos-Area Focus Fix (Bundled `#2`):** In `DaoDoTree._read()` (`dao_do_tree.gd:80–84`), Chaos-land nodes have `area = "chaos"`, which sets `area_kind = AREA_CHAOS (4)` and `area_ids = []`. Live `build_generator.gd:293–297` tests `ids.has(f)`, so `"hon_don"` in `focus` **never matches** any Chaos-land node! Phase B1 fixes focus matching in `allocate()`: a node matches `focus` if **`(int(nd.get("area_kind", 0)) == DaoDoTree.AREA_CHAOS and focus.has(DaoDoTree.CHAOS))`** OR any `f in focus` appears in `nd.area_ids` or `nd.grants.keys()`.
   - **`purity_mult` Frontier Scoring (Bundled `#5`, `dao-do.md:726`):** Live `build_generator.gd:292–298` omits the purity multiplier specified by `dao-do.md:726`. Phase B1 multiplies each newly seen node's score by **`_tree.node_scale(nb, c.linh_can, _gd)`** (Formulas F3: `1.0` for `AREA_EXACT` starts/roads/keystones/hub, owned/unowned purity multiplier for element/variant/border/Chaos lands), using a per-call area scale cache keyed by `"%d|%s" % [area_kind, str(area_ids)]` (matching `dao_do_tree.gd:488–497`) so scoring remains `O(1)` per seen node while preventing NPCs from wasting points in `0.25×` off-root lands.
   - **Per-NPC Wall-Clock Safety Cap & Debug Counter (Bundled `#5`, `dao-do.md:781`):** Guard the `while c.tree_points > 0 and not ranked.is_empty()` loop in `allocate()` with both:
     1. A wall-clock budget check (`Time.get_ticks_usec() - start_usec >= int(cfg.tree_alloc_budget_ms * 1000.0)`, default `tree_alloc_budget_ms = 50.0` ms per call, `dao-do.md:728, 781`; `<= 0.0` disables wall-clock cutoff in deterministic CI/headless replay modes so hardware jitter never breaks `ADR-0002` determinism); and
     2. A deterministic hard step ceiling (`pops >= int(cfg.tree_alloc_max_pops)`, default `2000` pops, strictly above the `566`-point maximum life budget).
     If either guard trips, `allocate()` stops immediately, preserves all already-opened nodes, leaves remaining `c.tree_points` unspent, sets `stats["budget_exceeded"] = true`, and increments `BuildGenerator.alloc_timeout_count` (inspectable via debug/harness telemetry).
   - **Effects `npc: false` Filter & Cap `#16/#17` Mutual Exclusivity (Bundled `#4`, `effects.md` `AC-EF-34`, `spirit-beasts.md` `AC-SB-13`):**
     1. *`npc: false` Guard (`AC-EF-34`):* Before pushing any Đạo Đồ node into `ranked` (or opening via `CastBuilds` targets / equipping items), check `var ef_name: String = str(nd.get("effect", ""))`; if `ef_name != ""` and the Effect's record in `combat_effects.json` declares `"npc": false` (e.g., *Seal of Full Payment / Túc Phó Ấn*, `effects.md:731`), skip the node permanently (and filter `npc: false` named items/techniques out of procedural NPC rolls).
     2. *Cap `#16/#17` Rival-Keystone Mutual Exclusivity (`AC-EF-32`, `AC-SB-13`, `dao-do.md:768`):* Before pushing or opening any node with `int(nd.get("cap", 0)) > 0`, check symmetric incompatibility: if `cap == 16` and `c.has_capability(17)` (or `cap == 17` and `c.has_capability(16)`, generalized over `gd.capability(cap).get("incompatible", [])`), skip the node cleanly (and re-check on pop in case the rival capability was opened while the second node sat in `ranked`!).
   - **Sect Lineage Technique & `tree_route` Early Priority (Bundled `#6`, `sects.md` Rule 20b):** Once `world_history.json` exports `sects[].lineage` (`outer`, `inner`, `main`, `secret`, `body`, `elements`, `tree_route`):
     1. For any non-exception sect member (`sect_id != ""`, excluding `khach_khanh` guest elders, `tap_dich` servants, and hired-craft exceptions per `sects.md:245–246, 270–273`), `_equip_build` selects the highest-rank lineage main method unlocked at `c.sect_rank` (`main` if rank meets teaching rank, else `inner` if present and rank meets it, else `outer`), and fills `aux_tech` from rank-eligible `lineage.body` (for `aux_body_archetypes`) or `lineage.secret` entries before falling back to rolled `_items.cong_phap`. When `sect.get("lineage", {})` is absent (pre-export compatibility), fall back cleanly to the existing rolled technique path.
     2. Before greedy `allocate()` runs, if `sect.get("lineage", {}).get("tree_route", [])` is non-empty, open `tree.path_to(c, gd, target)` in order for each notable ID in `tree_route` (`2–4` notables) while `c.tree_points > 0` (respecting `cap_realm_min`, Chaos gate, `npc: false`, and Cap `#16/#17` exclusivity), then spend remaining points greedily.

6. **Dynamic NPC Build Progression on Stage-Up & Realm Breakthrough (Q1, Phase B1, closing `#13` OQ `#30` & `AC-ID-102`).**
   - Live `world_ticker.gd:95–97, 107–111` updates `stage`/`realm_index`/`level` and refreshes `power`, leaving every surviving NPC frozen with their worldgen Đạo Đồ nodes, technique layers, gear, auxiliary slots, and skills. Phase B1 wires two deterministic progression hooks called directly from `WorldTicker.tick()` on non-beast, non-player NPCs:
   - **6a. Stage-Up Hook — `BuildGenerator.on_stage_up(person_id: String, game_seed: String)` (`stage → stage + 1` within same realm):**
     1. Load `c = Character.from_dict(rec)`. Compute `new_level = Ladder.stage_first_level(gd, c.realm_index, c.stage)`.
     2. If `new_level > c.level_peak`: compute `Δpts = max(0, Ladder.points_total(gd, new_level) - Ladder.points_total(gd, c.level_peak))`, set `c.tree_points += Δpts` and `c.level_peak = new_level`. (If `new_level <= c.level_peak` after an earlier stage loss, `Δpts = 0` — never double-paying points per `dao-do.md:738`.)
     3. Spend `c.tree_points` incrementally via `allocate(c, step_rng, focus_of(c))` using keyed stream `RngUtils.stable_hash("%s:npc_grow:%s:%d:%d" % [game_seed, person_id, c.realm_index, c.stage])` (preserving all existing opened nodes!).
     4. Advance each slotted technique (`main_tech`, `second_tech`, `aux_tech`) by `+1` layer up to realm cap `min(tech_layers_per_realm × (c.realm_index + 1), int(entry.def.layers))` (scaling smoothly across stages `0→3` instead of jumping all at once, while never exceeding `def.layers`).
     5. Write `c.to_dict()` back to `WorldDB`, preserving non-`Character` metadata fields (`created_by`, `cast_key`, `born_year`, `birthplace`, `joined_year`, `role`, `secret`, `secrets`, `wants`, `build_source`, `parent_id`, `tie_rows`, `prov`, `stone_boost`, `natal_attuned_season`), and update cached `power` (when ratings off); `#44` `RatingService.refresh_person()` detects the `build_sig` change automatically and marks `Rated → Stale`.
   - **6b. Realm Breakthrough Hook — `BuildGenerator.on_breakthrough(person_id: String, game_seed: String, now_season: int)` (`realm_index → r' = realm_index + 1, stage = 0`):**
     1. Run steps (1)–(4) of `on_stage_up` at `(r', 0)` on keyed stream `"%s:npc_grow:%s:%d:0"`. Note: entering `r' == 2` (Core Formation) newly unlocks `cap_realm_min = 2` capability notables on the frontier during this allocation!
     2. **Held-Gear Equip Pass (closing `#13` OQ `#30` & `AC-ID-102`):** Gather all unequipped `kind == "artifact"` items owned by `person_id` (`tier <= r'`, `not reserved`, `not consigned`). Sort deterministically by:
        - Priority 1: `completes_or_advances_worn_set` (`ItemSets.set_of(gd, named)` matches a set of which `c` already wears `>= 1` piece — preferring pieces that immediately activate a `2`-piece or full-set threshold first!);
        - Priority 2: `unique == true` desc, then `named != ""` desc;
        - Priority 3: `tier` desc, `grade` desc, `ItemFactory.value_of` desc, `item_id` asc.
        Rebuild fresh `StatSheet.build(c, gd, db, tree)` (with new realm + new Đạo Đồ points) and equip each eligible candidate via `EquipSlots.slot_for` into free Rule-11 slots. If a Priority-1 set-completing piece finds no free slot, invoke Rule 10's surplus-swap (displacing the lowest-`V_appraised` compatible non-Natal, non-unique, non-set piece to unequipped surplus). For Qi Refining cast members holding Piece 2 of a 2-piece set (`AC-ID-102`), this equips Piece 2 and immediately activates both 2-piece Modifiers and full-set Effect!
     3. **Unlock 2nd Auxiliary Slot (`LK → TC` and any future slot increase):** While `filled_aux_count < min(aux_techniques_by_realm[r'], c.aux_tech.size())`, roll/assign an additional auxiliary technique (preferring sect `lineage.body` / `lineage.secret` if sect member & exported, else `_items.cong_phap` at `(r', lib)` on the breakthrough stream) at layer `min(tech_layers_per_realm × (r' + 1), layers)`.
     4. **Craft Skill Advancement (`+2`, cap `9`):** For every craft skill in `c.skills` with `level >= 1` (plus any skill implied by archetype or `npc_traits.calling` if missing), raise `level = min(skill_level_max, level + skill_level_per_realm)`.
     5. **Deterministic Sect-Lineage / Realm Baseline Refresh (Market-Aware):**
        - *Technique refresh:* If `c`'s sect has exported a higher rank-eligible `lineage` main method (`target_tier > main.tier`) OR if `c.main_tech`'s tier is below baseline `max(0, r' - 1)` (i.e., neither lineage nor Market `#20` upgraded it), grant and learn the lineage/baseline method at `tier = max(0, r' - 1)` (or sect lineage tier) and set its layer to `min(tech_layers_per_realm × (r' + 1), layers)` (never downgrading an already-acquired higher-tier Market/loot technique!).
        - *Gear baseline refresh:* Check `max_worn_tier = max(item.tier for item in c.equipped)`. If `max_worn_tier < r'` (no Market `#20` Auction/Barter win or held heirloom already fills tier `r'`), roll **1** deterministic baseline artifact (`tier = r'`, `grade = roll_grade(bt_rng, min(artifact_grade_cap_base + r', artifact_grade_cap_max))`, archetype base, root element at `0.6` chance) and equip it into a free Rule-11 slot or via Rule 10 surplus-swap (moving the displaced lower-tier piece into unequipped surplus, naturally feeding `#20` Barter & Auction supply!).
     6. **Core Formation First Natal Attunement (`r' == 2`):** If `c.natal_item_id == ""`, attune `c`'s highest-priority equipped non-`0/0` artifact per Rule 7 with `natal_attuned_season = now_season` (`0` initial seasons, growing naturally from this season onward).
     7. **New-System Loadout Refresh:** If `crafting_diagrams.json:npc_use == true`, re-evaluate `c.diagram` (Rule 9a); if `c.skill_level("phu_luc") >= 1` or `talisman_maker`, replenish/upgrade the real-fight talisman pouch for realm `r'` (Rule 9b).

7. **High-Realm NPC Natal Treasure Attunement & Lazy Timestamp Storage (Q3, Phase B2, closing `#16` OQ `#5`).**
   - **Eligibility:** Every living non-beast NPC at **Core Formation or above (`realm_index >= 2`)** — covering all `202` living CF/NS/DT authored cast (`173` CF, `27` NS, `2` DT) plus every procedural CF+ NPC — attunes **1** active equipped combat-statted (`attack > 0 or defense > 0`, strictly excluding `0/0` jewellery `nhan`/`ngoc_boi` per `artifact-refining.md` Rule 9) artifact as their Natal Treasure (`c.natal_item_id`, migrating/replacing legacy `nurtured_id`).
   - **Deterministic Target Priority:** Partition `c.equipped` active non-`0/0` pieces into `weapons` (`roles.has("weapon")`) first, then other combat pieces (`ward_gear`/`body_gear`/`utility`). Within the first non-empty group, select in strict order:
     1. `unique == true` (highest `tier`, then `grade`, then `c.equipped` index asc);
     2. `named != ""` (highest `tier`, then `grade`, then `c.equipped` index asc);
     3. Highest `(tier, grade, attack + defense)` rolled piece (tie-break `c.equipped` index asc).
     If `c` wears zero eligible non-`0/0` artifacts, `c.natal_item_id = ""` and `natal_attuned_season = -1`.
   - **Zero-Write Lazy Timestamp Storage (`natal_attuned_season`):** To avoid ticking `natal_seasons` per season across `5,000` NPCs (`0` per-season `WorldTicker` writes!), store a single persisted integer `natal_attuned_season` on the NPC record (Formulas F5):
     - At worldgen/creation (`realm_index >= 2`): `natal_attuned_season = now_season - floor(natal_tenure_frac × max(0.0, c.age - age_min_by_realm[2]) × seasons_per_year)` with `natal_tenure_frac = 0.50` default (`age_min_by_realm[2] = 80`, `seasons_per_year = 4`).
     - At live breakthrough (`r: 1 → 2`): `natal_attuned_season = now_season`.
     - At read time (`CombatPower.artifact_numbers`, `FighterCompiler`, `GameQuery`, `RatingService`): `natal_seasons_eff = max(0, now_season - natal_attuned_season) × (2 if c.has_capability(3) else 1)` (returning `0` when `natal_item_id == ""` or `natal_paused == true` or `extra_limit == 0` while in extra slot), feeding `artifact-refining.md` F7 verbatim (`natal_mult = 1.0 + 0.05 × sqrt(natal_seasons_eff / 4.0)`).
     - *Pause & Break Parity:* Losing or swapping out `natal_item_id` (theft/destruction/death) resets `natal_item_id = ""` and `natal_attuned_season = -1`; temporary `extra_limit == 0` sets `natal_paused = true` and freezes `natal_seasons_frozen` without wiping tenure (matching `artifact-refining.md` Rule 9).

8. **Full 6-Skill Craft Mastery Assignment & Authored Beast-Owner `ngu_thu` Backfill (Q3, Phase B2, unblocking `#20` Stage-2B).**
   - **Dual-Source 6-Skill `_train_skills()` (`build_generator.gd:317–323`):** Live `world_generation.json:326–330` maps only `3` archetypes (`dan_su → dan_dao`, `linh_thuc_su → linh_thuc`, `tran_su → tran_phap`), leaving `luyen_khi`, `phu_luc`, and `ngu_thu` at `0` on `100%` of procedural NPCs. Phase B2 adds `calling_skills` in `world_generation.json:npc_builds` covering **all 6 craft skills** from both `archetype_skills` AND `npc_traits.calling`:
     | Skill Key | Mastery Name (English + Hán-Việt) | Archetype Trigger (`archetype_skills`) | Trait Calling Trigger (`calling_skills` in `traits.json:callings`) |
     |---|---|---|---|
     | `dan_dao` | Way of Alchemy (*Đan Đạo*) | `dan_su` | `alchemist` (*đan sư*) |
     | `linh_thuc` | Spirit Farming (*Linh Thực*) | `linh_thuc_su` | `herbalist` (*linh thực sư*) |
     | `tran_phap` | Way of Formations (*Trận Đạo*) | `tran_su` | `formation_master` (*trận sư*) |
     | `luyen_khi` | Way of Artifacts (*Khí Đạo*) | — | `refiner` (*luyện khí sư*) |
     | `phu_luc` | Way of Talismans (*Phù Đạo*) | — | `talisman_maker` (*phù sư*) |
     | `ngu_thu` | Beast Taming (*Ngự Thú*) | — | `beast_tamer` (*ngự thú sư*) |
   - **Level Calculation (Formulas F4):** Each triggered skill starts at `clamp(skill_level_base + r × skill_level_per_realm + jitter + synergy_bonus, skill_level_min, skill_level_max)` (`jitter ∈ [0, skill_level_jitter_max]`; `synergy_bonus = 1` when both archetype and calling map to the same skill, else `0`; when distinct, both skills are granted).
   - **Authored Cast `ngu_thu` Backfill:** In live `world_history.json`, all `16` unique living cast owners of the `21` authored Spirit Beasts have `0` `ngu_thu` in `cast_builds[k].skills` (and `0` of `90` living cast with `"Beast tamer"` calling have `ngu_thu`). Phase B2 ensures in `WorldBuilder._step_beasts()` (and `CastBuilds.make` / `export_world.py`):
     1. Every authored cast member owning `>= 1` beast in `world_history.beasts` has `c.skills["ngu_thu"].level >= clamp(1 + c.realm_index, 1, 9)` (never lowering a higher authored level);
     2. Every authored cast member with `NpcTraits.held(rec).has("beast_tamer")` (or any of the 6 craft callings whose skill is absent from `b.skills`) receives at least `clamp(1 + c.realm_index, 1, 9)` in that calling's skill — immediately unblocking `#20` Market Stage-2B `beast_egg`/`insect_brood` bidding (`market.md:205`) and `#16/#18` blueprint/pattern buyers!

9. **New-System Combat Loadouts: Formations (`#17`), Talismans (`#18`), & Spirit Beasts/Insects (`#19`) (Q4, Phase B4).**
   - **9a. Combat Formation Diagrams (`#17`, Flag-Gated on `crafting_diagrams.json:npc_use`):**
     - *Pre-Selection & `O(1)` Compile:* When `crafting_diagrams.json:npc_use == true`, `BuildGenerator` (at creation and breakthrough) and `CastBuilds` (unless `b.diagram` is hand-authored) pre-select and persist `c.diagram = {"id": d.id, "level": 1, "placement": pick.placement, "lay": true}` on the person record (replacing on-the-fly catalogue scanning in `Diagrams.compile_for_info:367–372`, so `FighterCompiler` and `RatingService` compile diagrams in `O(1)` via `Diagrams.panel_payload()`!).
     - *Source & Eligibility Filter (`formations.md` Rule 12):* Candidate diagrams `d` in `crafting_diagrams.json:diagrams` must pass:
       1. `d.realm_min <= c.realm_index` AND `d.skill_min <= c.skill_level("tran_phap")`;
       2. `Diagrams.open_count(d, 1) <= slots_by_realm[c.realm_index] + int(sheet.total("bonus_slots"))`;
       3. `d.id` is NOT in `sects_teaching.json:special` (`con_bang`, `thai_cuc_vo_cuc`, `hon_don`, `luan_hoi`, `chu_thien`);
       4. *Source gate:* If `c.sect_id != ""`, `d.id` is taught by `sect.key` in `sects_teaching.json:sects` at a rank `Diagrams.rank_reaches(c.sect_rank, entry.rank)` OR `d.id == starter ("truong_xa")`; if loose (`c.sect_id == ""`), `d.grade <= 1` (`not special`, not `manual_only` above grade `1`).
     - Pick best fit via `Diagrams.choose(gd, allowed, compiled_arts)` (`formations.md` F4; default line `{}` if `best.fit <= fit_min`).
     - *Phase C Rollout & OQ `#6` Diversity Gate:* `crafting_diagrams.json:npc_use` remains **`false`** by default until Phase C Balance Harness (`#33`) verifies that across a full `5,000`-cultivator world no single non-default diagram exceeds **`diagram_share_max = 0.25` (`25%`)** at any realm `r ∈ [0..4]`, followed by `cast_ratings.json` regeneration (Rule 12).
   - **9b. Combat & Prep Talisman Pouch & Strict *Phù Bảo* Rarity (`#18`):**
     - *Scoped Pouch:* Only NPCs with **`c.skill_level("phu_luc") >= 1` OR `NpcTraits.held(c).has("talisman_maker")`** generate a deterministic realm-tiered talisman pouch at creation (and replenish on breakthrough) on keyed stream `"%s:npc_talisman:%s:%d"`: `1` template at `r <= 1` or `2` templates at `r >= 2` (`qty ∈ [1, 3]`, `tier <= r`, drawn from non-`pha_canh`, non-`requires_pattern` combat/prep talismans in `crafting_talismans.json` matching `c`'s elements or elementless), stored as real `WorldDB` items (`owner_id = c.id`) and slotted in `c.talisman_pouch`.
     - *Real-Fight Only — Excluded from `#44` Power Rankings (`talismans.md:142`):* `CombatService` compiles `c.talisman_pouch` ONLY for live player/event fights (respecting stock & `p_keep` rules). `RatingService` panels, matchmaking, and `build_sig(p)` **strictly exclude** all finite talismans and *Phù Bảo* so expendable consumables never inflate permanent Elo ratings.
     - *Strict *Phù Bảo* Rarity Invariant:* `BuildGenerator` **NEVER** rolls `is_phu_bao == true` items on generic procedural NPCs. An NPC holds a *Phù Bảo* strictly via (a) hand-authored `world_history.json` / `cast_builds.json`, (b) a rare Event Engine (`#23`) outcome, (c) a designated Sect Elder/Head treasure, or (d) winning/bartering one via Market `#20` Auctions/Barter.
   - **9c. Spirit Beasts & Spirit Insect Colonies (`#19`, closing `#19` OQ `#1`):**
     - *Authored Baseline:* All `21` authored living Spirit Beasts (`world_history.json:beasts`) are instantiated by `WorldBuilder._step_beasts()` with full v2 `family_id`, `tags`, `stage`, `linh_can`, `combat`, and `bond` (`spirit-beasts.md` Appendix A).
     - *Bounded Procedural Share (Flag-Gated):* Behind `world_generation.json:npc_builds.npc_companions_enabled` (default `false` until Phase C census + `cast_ratings.json` recalibration), procedural NPCs with `c.skill_level("ngu_thu") >= 1` or `NpcTraits.held(c).has("beast_tamer")` may spawn with `1` generated Spirit Beast (`beast.realm_index <= c.realm_index`, `p = 0.25`, subject to hard world cap `npc_generated_beasts_max = 80`) or `1` starter Spirit Insect Colony (`tier <= min(1, c.realm_index)`, `p = 0.10`, subject to hard world cap `npc_generated_colonies_max = 40`, keyed stream `"%s:npc_comp:%s"`), keeping WorldDB size and `#44` panel load bounded.
     - *Conserved Upkeep & Organic Adoption:* All NPC beasts and colonies pay seasonal upkeep strictly via `BeastKeeper.npc_season()` (`MoneyLedger.burn_many(..., "craft_fuel")`, respecting `reserve_by_realm`, Formula H `|gap| == 0`). At runtime, any `ngu_thu >= 1` NPC can adopt new beasts/colonies organically through `#20` Market Stage-2B Auctions/Barter (`beast_egg` / `insect_brood`) or `#23` taming events, respecting `spirit-beasts.md` Rule 5 slot caps, `+1` realm limit, and the 1-per-`species_id` colony ban.

10. **Unified NPC Equip / Surplus-Swap Contract & Market `#20` / `#30` Guards (Bundled Alignment `#7`).**
    - Centralizes post-worldgen NPC equipping (`BuildGenerator.try_equip_acquired(pid, item_id, eval_ctx)`) shared across breakthrough refresh (Rule 6b), Market `#20` Barter/Auction wins (`market.md` Rule 11), inheritance, and Event Engine loot:
      1. *Market Gate (`market.md` Rule 11):* For Market Barter/Auction acquisitions, equip **if and only if `g_eval > 0.0` AND `fit_raw >= 0.0`**; otherwise leave unequipped in surplus.
      2. *Protected Piece Rule:* First try a free Rule-11 slot via `EquipSlots.slot_for` (honoring `single_artifact`). If all compatible slots are full, find the lowest-`V_appraised` compatible equipped artifact that is **non-Natal (`id != c.natal_item_id`), non-unique (`not unique`), and non-set-completing** (removing it does not drop an active set below `2` or full-set pieces). Only displace a protected piece if the incoming piece has strictly higher `tier` OR `unique == true` (and never auto-break a Natal bond for a non-unique rolled piece).
      3. *Surplus Routing & Hard Bans:* Any displaced piece is removed from `c.equipped`/`c.equip_slots` and stays owned by `pid` as **unequipped surplus** (eligible for `#20` Barter and Auction consignment). Equipped items are **NEVER** offered in Barter or consigned to Auctions (`#30` Rule 9). NPCs are **strictly banned** from acquiring, bartering, looting, or auctioning `shelf_protected: true` Rule 18 par manuals (`#20` Rule 5).

11. **Single Combat Power Authority (`#44`) & Dedicated Spirit Beast Profile in `FighterCompiler` (Q2, Bundled Alignment `#10`).**
    - **Sole Combat Power Metric (Q2):** Whenever `combat_rankings.json:enabled == true` (`ratings != null and ratings.enabled()`), `#44` **`RatingService`** is the **sole combat power metric** across the entire simulation. Specifically:
      - `world_ticker.gd:129` (`defeated_by_lesser` `"humbled"` trait grant) evaluates `ratings.rating_of(str(winner.id)) < ratings.rating_of(str(loser.id))` (never `winner.power < loser.power`);
      - `world_ticker.gd:134` (`duel_kill_p` kill probability) computes the Elo-equivalent power ratio `pow(10.0, clampf((R_win - R_lose) / elo_kill_scale, -2.0, 2.0))` (`elo_kill_scale = 800.0`, Formulas F7) instead of `winner.power / max(loser.power, 1.0)`.
      - `BuildGenerator.power_of(c)` (`CombatPower.compute` + `chien_luc_mult`) is retained strictly as the **`--ratings off` / headless balance-sim fallback** when `ratings == null or not ratings.enabled()`.
    - **Dedicated Spirit Beast Creature Profile (`fighter_compiler.gd:102–247`, Bundled `#10`):** In live `d154b047`, `FighterCompiler.character_build_file()` has zero `c.is_beast` handling — compiling a Spirit Beast as a naked human falling back to `typical[r]` arts/wards and silently ignoring `combat_rules.json:37` `beast.power_mult = 1.1`. Phase B3 adds an explicit `if c.is_beast:` branch in `FighterCompiler.character_build_file()`:
      1. Resolves the beast's `family_id` (and authored `combat.strikes` + `beast_tags` for the `21` authored beasts) from `creatures_linh_thu.json` v2;
      2. Builds beast-native `arts` (creature strikes + family innate on-hit Effect, NEVER human `typical[r]` weapon/spell arts), beast-native `n_body`/`n_qi` pools, and natural hide/scale defence (`ward`/`body` from creature profile instead of empty human gear `a_w = 0`);
      3. Applies `combat_rules.json:beast.power_mult` (`1.1`) as a creature-native offensive/defensive scaling factor (Formulas F8) so beast duels and `#44` beast ratings align with `CombatPower.compute` (`combat_power.gd:58–59`).

12. **`cast_ratings.json` & `build_sig(p)` Regeneration Gate (Bundled Alignment `#12`).**
    - Live `RatingService._apply_precomputed_cast()` (`rating_service.gd:469–521`) validates all `1,769` precomputed entries (`1,748` living cast + `21` authored beasts) against `data_version`, `world_data_version`, `world_history_version`, `cast_asset_digest(gd)` (`CAST_ASSET_FILES`), and per-entry `(realm, build_sig(p))`.
    - **Mandatory Phase C Gate:** Every Phase C slice that modifies authored cast or beast combat state (Tier-C `thien_phu` backfill, `_allocate_tree → _equip_build` reordering, `purity_mult` / Chaos-focus allocator change, CF+ Natal attunement, `ngu_thu` backfill, dedicated beast compilation, or flipping `npc_use`/`npc_companions_enabled`) MUST:
      1. Register every newly read build config file in `RatingService.CAST_ASSET_FILES` (`world_generation`, `creatures_linh_thu`, `creatures_linh_trung`, plus `crafting_diagrams` & `sects_teaching` once `npc_use == true`);
      2. Update `RatingService.build_sig(p)` (`rating_service.gd:145–170`) to hash `natal_item_id` + quantized Natal bucket `floor(sqrt(natal_seasons_eff / 4.0) / 0.5)` (replacing legacy `nurtured_id` without causing per-season staleness churn!) alongside companion state (`AC-SB-23`), while keeping finite talismans and `bt_fate` excluded;
      3. Re-run `tools/design/ranking/export_cast_ratings.gd` (and recalibrate `combat_rankings.json` if any realm's median shifts by `> 100` Elo) before closing the slice, asserting `precomputed_cast == 1,769` and `0` fallback misses (`AC-PR-58`).

---

### Part A — Live Baseline Inventory & Audit Defects (`d154b047`)

Verified directly against live source and data files at commit `d154b047`:

| ID | File & Line Citation | Observed Part A Live Behavior | Defect / Gap | Resolved By |
|---|---|---|---|---|
| **NB-D01** | `world_ticker.gd:95–97, 107–111` | Stage-up/breakthrough updates `stage`/`realm_index`/`level` and `refresh_power` only | `level_peak`, `tree_points`, technique layers, aux slots, craft skills, and gear never progress; `#13` OQ `#30` / `AC-ID-102` blocked | **Phase B1** (Rule 6, F4) |
| **NB-D02** | `build_generator.gd:233`, `world_generation.json:310–312` | `artifacts_max = 3` caps starting gear; no runtime equip growth | Leaves `#13` OQ `#26` open against `scale-without-caps.md`; NPCs cannot equip 4+ runtime pieces | **Phase B1** (Rule 4d, F1) |
| **NB-D03** | `cast_builds.gd:40–41`, `world_history.json` | Copies only authored keys of `b.thien_phu` | **CRITICAL:** `1,312` of `1,748` living cast (Tier-C) have `thien_phu: {}` (empty!) | **Phase B1** (Rule 4a) |
| **NB-D04** | `cast_builds.gd:23–100` | Never sets `background` or peak-stage `bt_fate` | Cast noble upbringings (`77` `clan_heir` + `16` `mortal_noble`) get no `rich_family` edge; peak-stage cast lack `fate_start_share` | **Phase B1** (Rule 4b) |
| **NB-D05** | `world_ticker.gd:129, 134` | `defeated_by_lesser` and `duel_kill_p` read `rec.get("power")` even when `ratings.enabled()` | Split power authority: Elo decides duel winner (`:124`) while legacy `power` decides `humbled` & kill chance | **Phase B1** (Rule 11a, F7) |
| **NB-D06** | `build_generator.gd:113–114`, `cast_builds.gd:62–93` | `_equip_build` runs BEFORE `_allocate_tree` | `EquipSlots.slot_for` misses tree `than_thuc_pct`, `artifact_slots`, and Capabilities `#2`/`#3` | **Phase B1** (Rule 2a) |
| **NB-D07** | `build_generator.gd:293–297`, `dao_do_tree.gd:80–84` | `allocate()` checks `ids.has(f)` while Chaos nodes have `area_kind == AREA_CHAOS`, `area_ids == []` | `"hon_don"` in `focus` NEVER matches Chaos-land nodes | **Phase B1** (Rule 5a, F3) |
| **NB-D08** | `cast_builds.gd:92–93` | Leftover cast tree points call `allocate(c, rng, [start_id])` | Ignores `archetype.tree_focus` (and future `lineage.tree_route`) on Tier-C cast | **Phase B1** (Rule 4c) |
| **NB-D09** | `build_generator.gd:284–314` | `allocate()` ignores `purity_mult`, has no wall-clock/step cap, no `npc: false` check, and no Cap `#16/#17` exclusivity | Violates `dao-do.md:726, 781`, `effects.md` `AC-EF-34`, and `spirit-beasts.md` `AC-SB-13` | **Phase B1** (Rule 5b–d, F3) |
| **NB-D10** | `build_generator.gd:80–81, 199, 207, 214, 219, 231, 238, 298, 322` | Writes legacy `c.traits` (`traits_per_person = 2`) and hardcodes `5` numeric tuning constants | Dual legacy trait schema; hardcoded constants violate System `#1` data-driven rule | **Phase B1** (Rule 3c–d) |
| **NB-D11** | `build_generator.gd:317–323`, `world_generation.json:326–330`, `world_history.json` | `_train_skills()` covers only `3` archetypes (`dan_dao`, `linh_thuc`, `tran_phap`); `16/16` cast beast owners lack `ngu_thu` | Zero procedural `luyen_khi`, `phu_luc`, `ngu_thu`; blocks `#20` Stage-2B `beast_egg`/`insect_brood` auctions | **Phase B2** (Rule 8, F4) |
| **NB-D12** | `build_generator.gd`, `cast_builds.gd` | Zero Natal attunement on CF+ (`realm >= 2`) NPCs | Leaves `#16` OQ `#5` open; high-realm NPCs lack decade-nourished Natal weapons | **Phase B2** (Rule 7, F5) |
| **NB-D13** | `world_builder.gd:102–114`, `world_ticker.gd:286–344`, `build_generator.gd:198` | `_step_random_fill` runs before `ProvinceBuildings.tally_halls`; `_intake` runs `create_person` before `SectAdmission`; `sects[].lineage` not wired | `scripture_pavilion` `0.15 × level` bonus is dead (`0.0`) on worldgen & seasonal intake; `sects.md` Rule 20b unwired | **Phase B2** (Rule 2b, 5e) |
| **NB-D14** | `fighter_compiler.gd:102–247`, `combat_rules.json:37` | No `c.is_beast` branch in `character_build_file()` | Beasts compile as bare humans using `typical[r]` arts and ignore `beast.power_mult = 1.1` | **Phase B3** (Rule 11b, F8) |
| **NB-D15** | `diagrams.gd:367–372`, `build_generator.gd` | `npc_use = false` (per-compile scan if toggled), no NPC talisman pouch, no bounded procedural beasts/colonies, no unified Market `#20` swap | Leaves `#17` OQ `#6`, `#18` NPC pouches, `#19` OQ `#1`, and `#20` Rule 11 equip swap unspecified | **Phase B3–B4** (Rules 9, 10) |

---

### Part B — Targeted Redesign Implementation Phases (B1–B4)

| Phase | Scope & Deliverables | Dependencies / Gates |
|---|---|---|
| **Phase B1 — Core Build Fidelity & Dynamic Progression** | Reorder `_allocate_tree → _equip_build` (`BuildGenerator` & `CastBuilds`); fix `1,312` Tier-C empty `thien_phu` via `cast_tp:<key>`; add `rich_family_upbringings` & `<seed>:cast_fate:<key>`; pass `[start_id] + archetype.tree_focus` in `CastBuilds`; fix Chaos `AREA_CHAOS` focus, `purity_mult`, wall-clock/step cap + `alloc_timeout_count`, `npc: false` (`AC-EF-34`), and Cap `#16/#17` exclusivity; implement `on_stage_up` & `on_breakthrough` (incl. `#13` OQ `#30` held-gear set equip closing `AC-ID-102`, 2nd aux slot, `+2` skills, baseline refresh, uncapped Rule 11 runtime slots closing `#13` OQ `#26`); route `world_ticker.gd:129, 134` through `#44` `RatingService`; retire `c.traits` write; externalize `5` hardcoded constants into `world_generation.json`. | Regenerate `cast_ratings.json` (`1,769 / 1,769` hits) + verify `AC-NB-05..14` |
| **Phase B2 — High-Realm Natal, 6-Skill Mastery, & Sect/Worldgen Wiring** | Add lazy `natal_attuned_season` (`tenure_frac = 0.50`, `2×` Cap `#3`) + quantized `build_sig` bucket for CF+ NPCs (closing `#16` OQ `#5`); expand `_train_skills()` to all `6` craft skills (archetype + calling) + backfill `ngu_thu >= 1 + r` on `16/16` cast beast owners & craft-calling cast; fix `scripture_pavilion` ordering in `WorldBuilder.generate()` & `WorldTicker._intake()`; wire `sects.md` Rule 20b `lineage` main/aux techniques & `tree_route` (gracefully guarded until `export_world.py` exports `lineage`); enforce QR 2-piece set 1-worn / 2nd-held in `CastBuilds` (`#13` Rule 22e). | Requires `#16` `natal_item_id` migration; regenerate `cast_ratings.json` + verify `AC-NB-15..18` |
| **Phase B3 — Unified Market Swap & Dedicated Beast Compilation** | Implement `BuildGenerator.try_equip_acquired` unifying `#20` Rule 11 equip (`g_eval > 0 && fit_raw >= 0`), Natal/unique/set displacement protection, unequipped surplus routing, `#30` Rule 9 equipped-item ban, and `#20` Rule 18 `shelf_protected` NPC ban; implement dedicated `c.is_beast` creature compilation + `beast.power_mult = 1.1` in `FighterCompiler.character_build_file()`. | Requires `#19` `creatures_linh_thu.json` v2 & `#20` Stage-2 hooks; regenerate `cast_ratings.json` + verify `AC-NB-19..20` |
| **Phase B4 — New-System Combat Loadouts (Flag-Gated Census Rollout)** | Pre-select & persist `person.diagram` (`#17`, filtered by `sects_teaching.json` + `tran_phap` + `realm_min` + `slots_by_realm`) behind `npc_use = false` until `#33` census confirms `<= 25%` `diagram_share_max` (`#17` OQ `#6`); add `#18` `phu_luc`/`talisman_maker` real-fight talisman pouches (excluded from `#44`, zero random *Phù Bảo*); add `#19` bounded procedural `ngu_thu`/`beast_tamer` beasts/colonies (`max 80 / 40`, conserved `BeastKeeper.npc_season` upkeep, closing `#19` OQ `#1`) behind `npc_companions_enabled = false` until Phase C census. | Requires `#18`/`#19` data + `#33` census pass + final `#44` recalibration & `cast_ratings.json` regeneration (`AC-NB-21..24`) |

---

### States and Transitions

| NPC Build Lifecycle State | Entry Condition | Active Behavior / Invariants | Valid Transitions |
|---|---|---|---|
| **Pending (Stub)** | Reserved ID in `WorldDB` (`pending: true` during `WorldBuilder._step_history` / `_step_beasts`, or candidate stub in `_intake`) | Holds reserved `id` and minimal identity so historical events & ties can link before full assembly | → **Assembled** (`CastBuilds.make` or `BuildGenerator.create_person`) |
| **Assembled (Worldgen / Cast / Intake)** | Pipeline steps 1–7 complete (`_allocate_tree` before `_equip_build`, `6`-skill mastery, CF+ `natal_attuned_season`, optional loadouts) | All equipped gear fits Rule 11 `EquipSlots`; `level == level_peak`; `pending` erased; `cast` loads `Rated` via `cast_ratings.json` (`0` load fights), procedural starts `Stale`/`Provisional` | → **Active (Living)** |
| **Active (Living)** | Living non-player `people` record (`alive == true`) in `WorldDB` | Participates in `WorldTicker`, `#20` Barter/Auctions, `#23` Events, `#30` Interactions, and `#44` Panels/Matchmaking; Natal seasons evaluated lazily (`0` per-season writes) | → **Progressing** (stage-up or realm breakthrough); → **Swapping** (item win/loot); → **Dead (Settled)** |
| **Progressing (Stage-Up / Breakthrough)** | `WorldTicker` advances `stage` or `realm_index` | `on_stage_up` / `on_breakthrough` spends `Δpts` on keyed `npc_grow` stream, raises technique layers, runs `#13` OQ `#30` held-gear set equip pass, unlocks 2nd aux slot, raises skills `+2`, refreshes baseline gear/tech if needed, attunes Natal at `r == 2`; `#44` transitions `Rated → Stale` (or `Provisional` on realm change) | → **Active (Living)** (same tick) |
| **Swapping (Market / Loot Equip)** | NPC wins/barters an artifact (`g_eval > 0 && fit_raw >= 0`) or acquires loot | `try_equip_acquired` places into free Rule-11 slot or swaps out weakest unprotected piece to unequipped surplus; `#44` transitions `Rated → Stale` | → **Active (Living)** (same tick) |
| **Dead (Settled)** | `WorldTicker.npc_death` / `old_age_death` (`alive = false`) | Estate/items settled via `Inheritance`/`WorldMoney`/`db.items_on_death`; beasts released to wilds (`AC-SB-23`); Natal bond cleared cleanly; `#44` rating becomes `Gone` | — *(terminal)* |

## Formulas

*(Every formula below uses deterministic float/integer math shared across GDScript and headless balance tests. Wherever `floor`/`ceil`/`clamp` appears, boundaries are explicitly checked at `0`, minimum, and maximum inputs. Constants owned by upstream GDDs — `points_total`, `extra_slots_by_realm`, `ds_ref`, `natal_mult`, `fit(d)` — are referenced by canonical formula name without redefining upstream math.)*

### F1. Starting Gear Budget vs. Uncapped Runtime Equip Slot Capacity (`#13` OQ `#26`, Rule 4d)

- **Worldgen Starting Gear Budget:**
  `n_start(r) = min(artifacts_base + r × artifacts_per_realm, artifacts_max)`
- **Uncapped Runtime Equip Slot Capacity (`EquipSlots`, `item-database.md` Rule 11):**
  `extra_limit(c) = max(0, extra_slots_by_realm[r] + floor(slot_than_thuc(c) / (artifact_slot_sense_step × ds_ref[r]) + 1e-9) + artifact_slots_total + cap2_slots + cap3_slots)`
  `slots_runtime(c) = 5 + extra_limit(c)` *(5 base slots: 1 weapon, 1 armour, 2 rings, 1 necklace; under `single_artifact`, base slots count normally and only `extra[0]` counts)*

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `r` | int | `0..4` | `c.realm_index` | Cultivator realm index (`0` QR .. `4` DT) |
| `artifacts_base`, `artifacts_per_realm`, `artifacts_max` | int | `1`, `1`, `3` | data file (`world_generation.json:npc_builds`) | Worldgen starting gear budget parameters (NEVER runtime caps) |
| `extra_slots_by_realm[r]` | int | `[2, 3, 4, 5, 6]` | upstream (`items_artifacts.json:equip`, `#13`) | Base extra slots by realm before Divine Sense (*thần thức*) |
| `slot_than_thuc(c)` | float | `>= 0.0` | calculated (`equip_slots.gd:70`) | Effective Divine Sense excluding extra-slot item `than_thuc_pct` |
| `artifact_slot_sense_step`, `ds_ref[r]` | float | `1.75`; `[45, 135, 450, 1350, 4500]` | upstream (`items_artifacts.json`, `#13` / `#21a`) | Divine Sense required per additional extra slot (`step > 0` always) |
| `artifact_slots_total` | int | unbounded int | calculated (`StatSheet` + base-slot items) | Sum of `artifact_slots` from Đạo Đồ, techniques, and base-slot gear |
| `cap2_slots`, `cap3_slots` | int | `{0, 1}` each | upstream (`dao_do_capabilities.json` `#2`, `#3`) | `+1` extra slot from Capability `#2` / `#3` when held |

**Output Range:** `n_start(r) ∈ {1, 2, 3, 3, 3}` for `r = 0..4`; `slots_runtime(c) >= 5` (uncapped above per `scale-without-caps.md`).
**Boundary Check:** At `r = 0, slot_than_thuc = 0, artifact_slots_total = 0`: `n_start = 1`, `slots_runtime = 5 + 2 = 7` (no div-by-zero because `ds_ref[0] = 45 > 0`). With negative `artifact_slots_total = -10`: `extra_limit` clamps cleanly at `0`, leaving `5` base slots intact.
**Example:** A Core Formation (`r = 2`) NPC with `slot_than_thuc = 1,600` (`step = 1.75 × 450 = 787.5` → `floor(1600 / 787.5) = 2`), `+1` Đạo Đồ `artifact_slots`, and Capability `#2` (`+1`) starts worldgen with `n_start(2) = 3` artifacts, and has `slots_runtime = 5 + (4 + 2 + 1 + 1) = 13` runtime slots (`5` base + `8` extra) — freely equipping a 4th or 5th won/set piece at runtime.

---

### F2. Technique Tier Roll, Layer Cap, & `scripture_pavilion` Bonus (Rule 2b, 3d)

- **Sect Library Bonus:**
  `lib = tier_per_level × sect_hall(db, c.sect_id, "scripture_pavilion")` *(returns `0.0` if `c.sect_id == ""` or hall level `0`)*
- **Procedural Technique Tier Roll:**
  `tier_roll = clamp(floor(r × cong_phap_tier_per_realm + u + lib), 0, cong_phap_tier_max)`
- **Realm Layer Cap:**
  `layer_cap(r, L_max) = min(tech_layers_per_realm × (r + 1), L_max)`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `r` | int | `0..4` | `c.realm_index` | Cultivator realm index |
| `cong_phap_tier_per_realm` | float | `0.75` (`0.50–1.00`) | data file (`world_generation.json:npc_builds`) | Technique tier scaling per realm |
| `cong_phap_tier_max` | int | `3` (`2–3`) | data file (`world_generation.json:npc_builds`, externalized) | Max procedurally rolled technique tier (`0` Yellow .. `3` Heaven) |
| `u` | float | `[0.0, 1.0)` | seeded `rng.randf()` | Uniform tier jitter |
| `tier_per_level` | float | `0.15` | upstream (`province_buildings.json:354`, `#48`) | Tier roll boost per active `scripture_pavilion` level at sect seat |
| `tech_layers_per_realm` | int | `3` (`2–4`) | data file (`world_generation.json:npc_builds`, externalized) | Slotted technique layers unlocked per realm (`3/6/9/12/15`) |
| `L_max` | int | `1..15` | `cp.layers` (`items_cong_phap.json`) | Technique's own maximum layer count |

**Output Range:** `tier_roll ∈ {0, 1, 2, 3}`; `layer_cap ∈ [1, L_max]`.
**Boundary Check:** At `r = 0, lib = 0, u = 0`: `tier_roll = 0` (Yellow), `layer_cap = min(3, L_max)`. At `r = 4, lib = 0.60, u = 0.99`: `floor(4.59) = 4` clamps cleanly to `cong_phap_tier_max = 3` (Heaven).
**Example:** A Foundation Establishment (`r = 1`) member of a sect with a Level-2 `scripture_pavilion` (`lib = 0.30`) rolling `u = 0.70` gets `floor(0.75 + 0.70 + 0.30) = floor(1.75) = 1` (Profound; rolling `u = 0.96` reaches `floor(2.01) = 2` Earth), slotted at layer `min(3 × 2, 9) = 6`.

---

### F3. Đạo Đồ Frontier Node Score (`allocate()`, Rule 5a–c)

For each newly discovered reachable neighbor `nd` in `BuildGenerator.allocate()` (skipping `c.realm_index < cap_realm_min` capability nodes, `npc: false` Effects, and rival-incompatible Capabilities `#16/#17`):

- **Focus Match Predicate (Chaos Fix):**
  `focus_match(nd, focus) = (int(nd.area_kind) == AREA_CHAOS and "hon_don" in focus) OR (∃ f ∈ focus : f ∈ (nd.area_ids ∪ keys(nd.grants)))`
- **Node Score:**
  `score(nd) = kind_score(nd.kind) × (tree_focus_weight if focus_match else 1.0) × node_scale(nd, c.linh_can, gd) + u × tree_score_jitter`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `kind_score(kind)` | float | `start: 1, road: 1, small: 1, notable: 4, keystone: 1.5` (fallback `1.0`) | data file (`world_generation.json:npc_builds.tree_kind_scores`) | Base priority score by Đạo Đồ node kind |
| `tree_focus_weight` | float | `2.0` (`1.2–4.0`) | data file (`world_generation.json:npc_builds`) | Multiplier for nodes matching the NPC's focus land(s) |
| `node_scale(nd, lc, gd)` | float | `>= 0.25` (`1.0` for `AREA_EXACT`; owned `0.5 + p/100`; unowned `0.25 + p/100`) | upstream (`dao_do_tree.gd:437`, `#10` Rule 4) | Live Rule-4 purity multiplier (cached per area key per `allocate()` call) |
| `u` | float | `[0.0, 1.0)` | seeded `rng.randf()` | Single tie-breaking random draw per seen node |
| `tree_score_jitter` | float | `0.5` (`0.0–1.5`) | data file (`world_generation.json:npc_builds`, externalized) | Amplitude of random tie-break term |
| `tree_alloc_budget_ms`, `tree_alloc_max_pops` | float, int | `50.0` ms, `2000` | data file (`world_generation.json:npc_builds`, new) | Safety wall-clock cap (`0` disables in deterministic replay) & hard pop ceiling |

**Output Range:** `score(nd) ∈ [0.25, ~25.0]` (strictly positive, finite; `0` pops if `tree_points == 0` or frontier empty).
**Boundary Check:** For `AREA_EXACT` starts/roads/keystones, `node_scale = 1.0`; for an off-root unowned land at purity `0`, `node_scale = 0.25` (suppressing off-root drift by `4×` vs a `1.0` owned land); for a `hon_don` Chaos cultivator (`purity = 80`, `focus = ["hon_don"]`), a Chaos notable (`area_kind == AREA_CHAOS`, `area_ids == []`) scores `4.0 × 2.0 × (0.5 + 0.80) + u × 0.5 = 10.4 + [0, 0.5)` instead of Part A's broken `4.0 + [0, 0.5)`.
**Example:** A Metal Sword Cultivator (`kim` purity `70`, `focus = ["kim"]`, `hoa` unowned purity `0`) evaluates two adjacent notables: a Metal notable scores `4 × 2.0 × 1.20 = 9.60` (`+ [0, 0.5)`), while a Fire notable scores `4 × 1.0 × 0.25 = 1.00` (`+ [0, 0.5)`), decisively prioritizing on-root growth.

---

### F4. Dynamic Progression Deltas & 6-Skill Craft Mastery Growth (Rules 6, 8)

- **Incremental Đạo Đồ Points Delta (No Double-Pay on Stage Loss):**
  `Δpts = max(0, Ladder.points_total(gd, new_level) - Ladder.points_total(gd, c.level_peak))`
  `c.level_peak' = max(c.level_peak, new_level)`
- **Initial Craft Skill Level (`_train_skills`, All 6 Skills):**
  `L_init(r) = clamp(skill_level_base + r × skill_level_per_realm + jitter + synergy_bonus, skill_level_min, skill_level_max)`
  where `jitter ∈ {0 .. skill_level_jitter_max}`, and `synergy_bonus = 1` iff both `archetype_skills[arch]` and `calling_skills[calling]` map to the same skill (else `0`).
- **Breakthrough Craft Skill Advancement:**
  `L_bt(L_old) = min(skill_level_max, L_old + skill_level_per_realm)`
- **Authored Cast Beast-Owner / Craft-Calling Backfill Floor:**
  `L_backfill(r) = clamp(skill_level_base + r, skill_level_min, skill_level_max)` *(applied as `max(existing_level, L_backfill(r))` so authored higher ranks are never lowered)*

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `new_level`, `c.level_peak` | int | `1..110` | `Ladder.stage_first_level` / `Character` | Target stage's first level and lifetime peak level |
| `skill_level_base`, `skill_level_per_realm` | int | `1`, `2` | data file (`world_generation.json:npc_builds`) | Starting craft level and per-realm growth step |
| `skill_level_jitter_max` | int | `1` (`0–2`) | data file (`world_generation.json:npc_builds`, externalized) | Random `0..jitter` variation at creation |
| `skill_level_min`, `skill_level_max` | int | `1`, `9` | data file (`world_generation.json:npc_builds`, externalized) | Valid trained mastery grade bounds (`First`–`Ninth Grade`) |

**Output Range:** `Δpts ∈ [0, 101]` per step (`16/16/17` in QR; `31` on `QR→FE`; `13/13/12` in FE; `41` on `FE→CF`; `62` on `CF→NS`; `101` on `NS→DT`); `L_init, L_bt, L_backfill ∈ [1, 9]`.
**Boundary Check:** If an NPC loses a stage (`level 7 → 4`, `level_peak = 7`) and later regains stage 2 (`new_level = 7`), `Δpts = max(0, 34 - 34) = 0`. At `L_old = 8` on breakthrough, `min(9, 8 + 2) = 9` (never exceeds `9`).
**Example:** A Qi Refining Great Perfection (`r = 0, stage = 3, level_peak = 10, points_total = 51`) cast member breaks through to Foundation Establishment Early (`r' = 1, stage = 0, new_level = 11, points_total = 82`): `Δpts = 82 - 51 = 31` points allocated incrementally on their Đạo Đồ; their `luyen_khi` skill rises `2 → 4`.

---

### F5. High-Realm Lazy Natal Nourishment & Quantized Rating Signature (`#16` OQ `#5`, Rules 7, 12)

- **Worldgen / Creation Attunement Timestamp (`r >= 2` and eligible non-`0/0` equipped artifact):**
  `tenure_seasons = floor(natal_tenure_frac × max(0.0, c.age - age_min_by_realm[2]) × seasons_per_year)`
  `natal_attuned_season = now_season - tenure_seasons`
- **Live Breakthrough to Core Formation (`r: 1 → 2`):**
  `natal_attuned_season = now_season`
- **Lazy Effective Nourishment Seasons (Zero Per-Season Writes):**
  `cap3_mult = 2 if c.has_capability(3) else 1`
  `natal_seasons_eff = 0` if (`c.natal_item_id == ""` or `c.natal_paused`) else `max(0, now_season - natal_attuned_season) × cap3_mult`
- **Natal Power Multiplier (Verbatim Sync with `artifact-refining.md` F7):**
  `natal_mult = 1.0 + 0.05 × sqrt(natal_seasons_eff / float(seasons_per_year))`
- **Quantized `build_sig(p)` Bucket (Prevents Per-Season Panel Churn):**
  `natal_sig_bucket = floor(sqrt(natal_seasons_eff / float(seasons_per_year)) / natal_sig_step)` *(with `natal_sig_step = 0.5`, i.e., one bucket per `+2.5%` step of `natal_mult`)*

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `natal_tenure_frac` | float | `0.50` (`0.25–0.75`) | data file (`world_generation.json:npc_builds`, new) | Fraction of post-CF lifespan (`age - 80`) credited as Natal tenure at worldgen |
| `age_min_by_realm[2]` | float | `80.0` | data file (`world_generation.json:people`) | Minimum Core Formation age (`80` years) |
| `seasons_per_year` | int | `4` | upstream (`cultivation_realms.json:209`, `#4`) | Seasons per year (`> 0`) |
| `now_season` | int | `>= 0` (`year * 4 + season`) | `Ties.now(db)` / `Time & Turn` (`#4`) | Current absolute season index |
| `natal_attuned_season` | int | `<= now_season` (or `-1` unbound) | NPC `people` record (persisted) | Absolute season when current Natal bond began |
| `natal_sig_step` | float | `0.50` (`0.25–1.00`) | data file (`world_generation.json:npc_builds`, new) | `sqrt(years)` quantization step for `RatingService.build_sig(p)` (`0.5` = `+2.5%` per bucket) |

**Output Range:** `natal_seasons_eff >= 0` (uncapped per `scale-without-caps.md`); `natal_mult >= 1.000`; `natal_sig_bucket >= 0`.
**Boundary Check:** If a Core Formation prodigy has `age = 75 < 80`: `max(0.0, 75 - 80) = 0.0` → `tenure_seasons = 0`, `natal_mult = 1.000` (no negative `sqrt`). If `natal_item_id == ""`: `natal_seasons_eff = 0, natal_mult = 1.000`. If `now_season < natal_attuned_season` (corrupted clock): `max(0, ...)` clamps cleanly at `0`.
**Example:** A `280`-year-old Core Formation Elder at world start (`now_season = 4800`, no Cap `#3`) has `tenure_seasons = floor(0.50 × (280 - 80) × 4) = 400` seasons (`100` yrs) → `natal_attuned_season = 4400`, `natal_mult = 1.0 + 0.05 × sqrt(100) = 1.500` (`+50.0%`), `natal_sig_bucket = floor(10.0 / 0.5) = 20`. With Capability `#3`, `natal_seasons_eff = 800` → `natal_mult = 1.0 + 0.05 × sqrt(200) = 1.707` (`+70.7%`), `natal_sig_bucket = 28`. Ten years (`40` seasons) later (`440` raw seasons = `110` yrs, `sqrt(110) = 10.488`), `natal_sig_bucket` stays `20`, avoiding spurious seasonal `#44` re-panels until `110.25` yrs (`sqrt = 10.5`, bucket `21`)!

---

### F6. Combat Formation Diagram Diversity Bound (`#17` OQ `#6`) & Talisman Pouch Sizing (`#18`, Rule 9a–b)

- **Formation Diagram Selection & Realm Diversity Gate (`npc_use == true`):**
  `pick = Diagrams.choose(gd, allowed_diagrams(c), compiled_arts(c))` *(reads `formations.md` F4)*
  *Phase C Census Gate (for every realm `r ∈ [0..4]` and every catalogue diagram `d ≠ default`):*
  `share(r, d) = count_r(d) / max(1, N_r) <= diagram_share_max` *(default `0.25`)*
- **NPC Talisman Pouch Sizing (Real Fights Only, `phu_luc >= 1` or `talisman_maker`):**
  `n_templates = 1 if r <= 1 else 2`
  `pouch_tier = clamp(r - (1 if u < talisman_lower_tier_chance and r > 0 else 0), 0, r)`
  `pouch_qty = clamp(1 + floor(c.skill_level("phu_luc") / 3), 1, 3)`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `diagram_share_max` | float | `0.25` (`0.15–0.35`) | data file (`crafting_diagrams.json` / `world_generation.json`) | Max share of NPCs at any realm setting the same non-default diagram (`#17` OQ `#6`) |
| `N_r`, `count_r(d)` | int | `>= 0` | Balance Harness (`#33`) census | Living cultivators in realm `r`; count with `diagram.id == d` |
| `talisman_lower_tier_chance` | float | `0.35` (`0.0–0.5`) | data file (`world_generation.json:npc_builds`, new) | Chance a pouch slot holds a `(r - 1)` utility/workhorse talisman rather than top realm tier |
| `pouch_qty` | int | `1..3` | calculated from `c.skill_level("phu_luc")` | Slips per slotted normal talisman template (never `> base_stock = 3`, never *Phù Bảo*) |

**Output Range:** `share(r, d) ∈ [0.0, 1.0]` (must pass `<= 0.25` before flipping `npc_use = true`); `n_templates ∈ {1, 2}`, `pouch_tier ∈ [0, r]`, `pouch_qty ∈ {1, 2, 3}`.
**Boundary Check:** If `r == 0`, `pouch_tier = 0` regardless of `u`; if `phu_luc == 0` on a `talisman_maker` (before backfill), `pouch_qty = clamp(1 + 0, 1, 3) = 1`; if `phu_luc == 9`, `clamp(1 + 3, 1, 3) = 3`.
**Example:** A Core Formation (`r = 2`) `talisman_maker` with `phu_luc = 5` carries `2` normal talisman templates (`qty = clamp(1 + floor(5/3), 1, 3) = 2` slips each, tiers `2` and `1` or `2` and `2`), `0` *Phù Bảo*, active only in real fights (`0` impact on `#44` rating).

---

### F7. Rating-Backed World Duel Semantics (`world_ticker.gd:129, 134`, Q2, Rule 11a)

When `ratings != null and ratings.enabled()`:
- **Underdog Victory Check (`defeated_by_lesser` → `"humbled"` trait):**
  `is_lesser_winner = ratings.rating_of(winner.id) < ratings.rating_of(loser.id)`
- **Elo-Equivalent Power Ratio & Duel Kill Probability (`world_ticker.gd:134`):**
  `ΔR = ratings.rating_of(winner.id) - ratings.rating_of(loser.id)`
  `ratio_eff = pow(10.0, clamp(ΔR / elo_kill_scale, -2.0, 2.0))`
  `kp = min(duel_kill_p × ratio_eff, duel_kill_p_max)`

*(Algebraic justification: Under `CombatPower.duel` with `ratio_exponent = 2.0`, a `10:1` win-odds ratio corresponds to `(P_a / P_b)^2 = 10`, i.e., `P_a / P_b = sqrt(10) = 3.162`. Under Elo's `400`-point logistic scale, `+400` Elo is likewise `10:1` odds, so `pow(10.0, ΔR / 800.0) = 10^(0.5) = 3.162` matches the legacy `power_a / power_b` kill ratio algebraically across all realms!)*

When `ratings == null or not ratings.enabled()` (`--ratings off`): falls back verbatim to `winner.power < loser.power` and `min(duel_kill_p × winner.power / max(loser.power, 1.0), duel_kill_p_max)`.

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `R_win`, `R_lose` | float | Elo rating (typically `0..15,000+`) | `RatingService.rating_of(id)` (`#44`) | Live `base + offset` rating of duel winner and loser |
| `elo_kill_scale` | float | `800.0` (`600–1000`) | data file (`world_generation.json:tick`, new) | Elo gap per `10×` kill-ratio multiplier (`2 × 400` logistic scale) |
| `duel_kill_p`, `duel_kill_p_max` | float | `0.05`, `0.25` | data file (`world_generation.json:578–579`, `#28`) | Baseline equal-strength kill probability and ceiling |

**Output Range:** `ratio_eff ∈ [0.01, 100.0]`; `kp ∈ [0.0005, 0.25]` (when `duel_kill_p = 0.05`; `0.0` when `duel_kill_p = 0.0`).
**Boundary Check:** Equal ratings (`ΔR = 0`): `ratio_eff = 1.0 → kp = 0.05`. Huge favorite (`ΔR = +1,000`): `ratio_eff = 17.78 → kp` clamps at `0.25`. Huge upset (`ΔR = -1,000`): `is_lesser_winner = true` (loser gains `"humbled"`), `ratio_eff = 0.0562 → kp = 0.0028` (no div-by-zero even if `R_lose == 0.0`).
**Example:** A Nascent Soul elder (`R = 9,200`) beats a Core Formation challenger (`R = 7,600`, `ΔR = +1,600`): `ratio_eff = 10^2.0 = 100.0 → kp = min(5.0, 0.25) = 0.25` (25% kill chance). If the challenger wins (`ΔR = -1,600`): `is_lesser_winner = true` (`"humbled"` granted to the elder) and `kp = 0.05 × 0.01 = 0.0005`.

---

### F8. Bounded Procedural Companions (`#19` OQ `#1`) & Beast Creature Scaling (Rules 9c, 11b)

- **Worldgen Procedural Companion Cap (`npc_companions_enabled == true`):**
  For each procedural non-cast, non-beast cultivator with `c.skill_level("ngu_thu") >= 1` or `NpcTraits.held(c).has("beast_tamer")` (iterated in deterministic creation order on stream `"%s:npc_comp:%s"`):
  - Spawn `1` generated Spirit Beast (`beast.realm_index = clamp(r - (1 if u_r < 0.4 and r > 0 else 0), 0, r)`) iff `u_b < npc_beast_tamer_spawn_chance` AND `spawned_beasts < npc_generated_beasts_max`.
  - Spawn `1` starter Spirit Insect Colony (`tier = clamp(min(1, r), 0, 1)`) iff `u_i < npc_insect_tamer_spawn_chance` AND `spawned_colonies < npc_generated_colonies_max`.
- **Beast Creature Compilation Multiplier (`FighterCompiler`, Bundled `#10`):**
  `beast_combat_mult = combat_rules.json:beast.power_mult` (`1.1`, applied to `is_beast` creature strike base and natural hide/ward strength so beasts compile as creatures at `1.1×`, matching `CombatPower.compute` at `combat_power.gd:58–59`).

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `npc_companions_enabled` | bool | `false` (default until Phase C census) | data file (`world_generation.json:npc_builds`, new) | Feature gate for procedural worldgen NPC beasts & colonies |
| `npc_beast_tamer_spawn_chance`, `npc_insect_tamer_spawn_chance` | float | `0.25`, `0.10` (`0.05–0.50`) | data file (`world_generation.json:npc_builds`, new) | Spawn rates among eligible `ngu_thu` / `beast_tamer` procedural NPCs |
| `npc_generated_beasts_max`, `npc_generated_colonies_max` | int | `80`, `40` (`0–200`) | data file (`world_generation.json:npc_builds`, new) | Hard WorldDB worldgen cap protecting `WorldTicker` & `#44` budgets |
| `beast.power_mult` | float | `1.1` | upstream (`combat_rules.json:37`, `#21`) | Creature-native multiplier applied in `FighterCompiler` for `is_beast == true` |

**Output Range:** Total worldgen NPC beasts `∈ [21, 21 + 80] = [21, 101]`; total worldgen NPC colonies `∈ [0, 40]`; `beast_combat_mult = 1.1`.
**Boundary Check:** When `npc_companions_enabled == false`, `0` procedural beasts/colonies spawn (strictly the `21` authored beasts). When caps are `0`, `0` spawn. No generated beast ever exceeds its owner's realm (`<= r`).
**Example:** Across `~3,252` procedural cultivators with `~6%` (`~195`) holding `ngu_thu >= 1` or `beast_tamer`, `0.25 × 195 ≈ 49` beasts (`< 80` cap) and `0.10 × 195 ≈ 20` colonies (`< 40` cap) spawn at worldgen, each paying conserved seasonal upkeep via `BeastKeeper.npc_season()`.

---

### ADR-0002 Keyed RNG Stream Registry (System `#24`)

Every Part B random draw uses an isolated keyed `RandomNumberGenerator` seeded via `RngUtils.stable_hash(...)` so System `#24` **never** perturbs `session.rng` and never causes cross-NPC draw drift:

| Stream Key Template | Scope / Determinism | Consumer | Purpose |
|---|---|---|---|
| `"cast_build:%s" % [p.key]` | Fixed-world (seedless, identical every game) | `CastBuilds.make` (`cast_builds.gd:26`) | Cast rolled-gear affixes and leftover Đạo Đồ allocator jitter |
| `"cast_tp:%s" % [p.key]` | Fixed-world (seedless, identical every game) | `CastBuilds.make` (Phase B1, Rule 4a) | Deterministic `CharacterFactory.roll_thien_phu` backfill for `1,312` Tier-C cast |
| `"%s:cast_fate:%s" % [game_seed, p.key]` | Per-life (`game_seed`-mixed) | `CastBuilds.make` (Phase B1, Rule 4b) | Mature `fate_start_share` roll if any cast member starts at peak stage |
| `"cast:%s" % [p.key]` | Fixed-world (seedless) | `WorldBuilder._step_cast` (`:331`) | Stand-in build fallback if any future living cast lacks a `cast_builds` entry |
| `"beast:%s" % [b.key]` | Fixed-world (seedless) | `WorldBuilder._step_beasts` (`:373`) | Authored Spirit Beast instantiation |
| `"%s:%s" % [trait_seed, pid]` | Per-life (`w_meta.seed`-salted) | `BuildGenerator.trait_key` (`:37–40`) | `NpcTraits.roll` (`#42` F4/F4b/F5) |
| `"%s:npc_grow:%s:%d:%d" % [game_seed, pid, r, stage]` | Per-life (`game_seed`-mixed) | `BuildGenerator.on_stage_up` / `on_breakthrough` (Phase B1) | Incremental Đạo Đồ allocation, 2nd aux technique, and realm-baseline gear/tech refresh |
| `"%s:npc_talisman:%s:%d" % [game_seed, pid, r]` | Per-life (`game_seed`-mixed) | `BuildGenerator._equip_talisman_pouch` (Phase B4) | `phu_luc` / `talisman_maker` real-fight talisman pouch generation & breakthrough refill |
| `"%s:npc_comp:%s" % [game_seed, pid]` | Per-life (`game_seed`-mixed) | `BuildGenerator._spawn_procedural_companion` (Phase B4) | Bounded procedural `ngu_thu` / `beast_tamer` beast & colony rolls |

## Edge Cases

- **If a Tier-C cast member has `thien_phu: {}` (or partial `thien_phu`)**: `CastBuilds.make` fills only missing innate talent keys from `CharacterFactory.roll_thien_phu(gd, cast_tp_rng)` on `"cast_tp:<key>"`, never overwriting any authored key and never touching `cast_build:<key>` draws.
- **If an authored cast member names an unknown `tech_id` in `main` or `aux`**: `CastBuilds._learn` appends `tech_id` to `CastBuilds.unknown_ids`, emits `push_warning`, and leaves that slot empty (`ADR-0009` Decision 8; never silently substitutes).
- **If an authored cast member starts at peak stage (`stage == stage_count(r) - 1`)**: `bt_fate` rolls from `fate_start_share[r]` on `"<seed>:cast_fate:<key>"`; non-peak cast leave `bt_fate = {}`.
- **If a Qi Refining cast member holding Piece 2 of a 2-piece set loses Piece 2 (stolen/destroyed) before breaking through to Foundation Establishment (`AC-ID-102`)**: `on_breakthrough`'s held-gear pass finds no held Piece 2, equips any other held eligible gear (or rolls 1 baseline FE piece if `max_worn_tier < 1`), and does not activate the missing set's bonus.
- **If an NPC loses a stage (`level < level_peak`) and later climbs back**: zero Đạo Đồ nodes close, zero points refund, and regaining the lost stage computes `Δpts = max(0, points_total(new_level) - points_total(level_peak)) = 0` (`dao-do.md:738`).
- **If an NPC's Đạo Đồ allocation hits `tree_alloc_budget_ms` or `tree_alloc_max_pops` (`dao-do.md:781`)**: `allocate()` stops immediately, retains all opened nodes, leaves remaining `tree_points` unspent, sets `stats["budget_exceeded"] = true`, and increments `BuildGenerator.alloc_timeout_count`.
- **If `allocate()` sees an `npc: false` Effect node (`AC-EF-34`) or a capability incompatible with an already-held rival keystone (Cap `#16` vs `#17`, `AC-SB-13`)**: the node is skipped on `see()` (and re-checked on pop in case its rival opened first), spending `0` points and never opening illegal Effects/pairs on NPCs.
- **If a five-element NPC opens a road that unlocks the Chaos gate mid-allocation**: all `parked` Chaos-land nodes immediately enter `ranked`, and any `"hon_don"` focus matches them via `int(nd.area_kind) == DaoDoTree.AREA_CHAOS`.
- **If a Core Formation+ NPC wears only `0/0` jewellery (`nhan`/`ngoc_boi`) or `0` artifacts**: Rule 7 leaves `natal_item_id = ""`, `natal_attuned_season = -1`, and `natal_seasons_eff = 0` cleanly (no crash, no illegal jewellery attunement).
- **If an NPC's Natal Treasure sits in an extra slot and `extra_limit` drops to `0`**: `natal_paused = true` freezes `natal_seasons_frozen` without wiping tenure; if the Natal Treasure is stolen, destroyed, or the NPC dies, `natal_item_id = ""` and `natal_attuned_season = -1` clear cleanly.
- **If a Core Formation NPC has `age < age_min_by_realm[2]` (`80`)**: `max(0.0, age - 80.0) = 0.0`, setting `natal_attuned_season = now_season` (`0` initial seasons, `natal_mult = 1.000`).
- **If a sect has no `scripture_pavilion` (level `0`), no exported `lineage` yet, or the NPC is loose (`sect_id == ""`)**: `lib = 0.0`, technique selection falls back cleanly to rolled `_items.cong_phap`, and tree focus falls back to `[start_id] + archetype.tree_focus` (or `[strongest_element]`).
- **If a sect member is `khach_khanh` (guest elder), `tap_dich` (servant), or hired-craft exception (`sects.md:245–246`)**: skips sect `lineage` main method and `tree_route`, rolling an outside method matching their own root/archetype.
- **If `crafting_diagrams.json:npc_use == false` or no allowed diagram beats `fit_min` or fits `slots_by_realm`**: `c.diagram` stays `{}` (default plain art line); if an NPC cannot afford F2 lay fuel in a foreseen fight, it carries at `carried_ground_share = 0.70` (`formations.md` Rule 12).
- **If a `talisman_maker` NPC enters a `#44` rating panel vs a real player fight**: `talisman_pouch` is ignored by `RatingService` and `build_sig(p)` (`talismans.md:142`) and compiled only by `CombatService` for live fights; generic NPCs never spawn with *Phù Bảo*.
- **If `npc_generated_beasts_max` (`80`) or `npc_generated_colonies_max` (`40`) is reached during worldgen**: remaining `ngu_thu`/`beast_tamer` procedural NPCs spawn cleanly with `0` starting companions (they may still acquire eggs/broods dynamically via `#20` Auctions/Barter).
- **If an NPC wins an off-build artifact at Auction (`g_eval <= 0` or `fit_raw < 0`)**: `try_equip_acquired` refuses to equip it and leaves it in unequipped surplus (`market.md` Rule 11); an NPC never offers equipped gear in Barter (`#30` Rule 9) and never touches `shelf_protected: true` Rule 18 par manuals.
- **If `combat_rankings.enabled == false` (`--ratings off`)**: `world_ticker.gd:129, 134` falls back cleanly to `BuildGenerator.power_of` / `rec["power"]`.
- **If `cast_ratings.json` is stale after a Phase C build edit**: `RatingService._apply_precomputed_cast()` rejects mismatched `asset_digest` or per-entry `build_sig(p)` and falls back to Rule 16 without applying stale ratings (`AC-PR-58`).

## Dependencies

### Bidirectional Dependency Contract Matrix

| System | Direction | Coupling | Interface / Data Exchanged | Status / Alignment |
|---|---|---|---|---|
| **Data-Driven Config (`#1`) & Sim Core (`#2`)** | Upstream | Hard | `world_generation.json` (`npc_builds`, `archetypes`, `people`, `tick`), `ADR-0002` keyed `RngUtils.stable_hash` streams, `Breakdown` | Approved (`#1`, `#2`) |
| **World Database (`#3`) & Save/Load (`#5`)** | Upstream | Hard | `people` & `items` tables, `db.set_owner`, persists `natal_attuned_season`, `natal_item_id`, `natal_paused`, `diagram`, `talisman_pouch`, `beasts`, `insect_colonies`; preserves legacy `c.traits` read compatibility | Approved (`#3`, `#5`) |
| **Spiritual Roots (`#6`), Character Stats (`#7`), Realms (`#8`)** | Upstream | Hard | `LinhCan` (`roll`, `purity`, `strongest_element`, Rule 15 no-root-mutation), `CharacterFactory.roll_thien_phu`, `StatSheet`, `Ladder` (`stage_first_level`, `points_total`, `stage_mult`), `6` craft mastery keys (`0–9`) | In Review (`#6`, `#7`, `#8`) |
| **Cultivation Techniques (`#9`)** | Upstream | Hard | `CongPhap.learn`, `usable`, `items_cong_phap.json` (`templates`, `commons_tiers`), `aux_techniques_by_realm` (`AC-CP-42`), `layer <= 3 × (r + 1)` (Rule 19) | In Review (`cong-phap.md`) |
| **Đạo Đồ (`#10`)** | Bidirectional | Hard | `DaoDoTree` (`npc_start`, `path_to`, `open_node`, `gate_open`, `node_scale`, `AREA_CHAOS`), `dao_do_capabilities.json` (`cap_realm_min`, `#2`, `#3`, `#16`/`#17` exclusivity), `purity_mult` (`:726`), wall-clock cap + debug counter (`:781`), `AC-KMD-55` | In Review (`dao-do.md`) |
| **Progression Edges (`#11`)** | Upstream | Hard | `ProgressionEdges.assign_npc_edges` (`rich_family`, `blessing`), `fate_start_share` (`character_edges.json`), cast `rich_family_upbringings = ["clan_heir", "mortal_noble"]` (`93` living cast, `progression-edges.md` Q4) | Designed (`progression-edges.md`) |
| **Item Database (`#13`)** | Bidirectional | Hard | `ItemFactory` (`artifact`, `named_artifact`, `cong_phap`, `manual_from_template`), `EquipSlots` Rule 11 runtime capacity (closes **OQ `#26`**), `ItemSets.set_of`, breakthrough held-gear set equip pass (closes **OQ `#30`** & **`AC-ID-102`**), QR 2-piece set 1-worn/2nd-held (**Rule 22e**) | In Review (`item-database.md`) |
| **Artifact Refining (`#16`)** | Bidirectional | Soft | `natal_item_id`, `natal_paused`, `luyen_khi` calling mastery, lazy `natal_attuned_season` for CF+ NPCs (closes **`#16` OQ `#5`**), Cap `#3` `2×` tenure rate | Approved (`artifact-refining.md`) |
| **Formations (`#17`)** | Bidirectional | Soft | `crafting_diagrams.json` (`npc_use: false` gate), `sects_teaching.json`, `Diagrams.choose` / `panel_payload`, pre-selected `person.diagram`, Phase C diversity check `<= 25%` (`#17` **OQ `#6`**) | Approved (`formations.md`) |
| **Talismans (`#18`)** | Bidirectional | Soft | `crafting_talismans.json`, `phu_luc` calling mastery, real-fight talisman pouch (`1–2` templates, `1–3` qty), excluded from `#44` (`talismans.md:142`), strict ban on random *Phù Bảo* | Approved (`talismans.md`) |
| **Spirit Beasts & Spirit Insects (`#19`)** | Bidirectional | Soft | `creatures_linh_thu.json` v2, `creatures_linh_trung.json`, `21` authored beasts + bounded procedural `ngu_thu`/`beast_tamer` beasts/colonies (`max 80/40`, closes **`#19` OQ `#1`**), `16/16` cast beast-owner `ngu_thu` backfill, conserved `BeastKeeper.npc_season()` upkeep | Approved (`spirit-beasts.md`) |
| **Market (`#20`) & NPC Interaction (`#30`)** | Bidirectional | Hard | Unified `try_equip_acquired` (`g_eval > 0 && fit_raw >= 0`), surplus displacement, `#30` Rule 9 equipped-item ban, `#20` Rule 18 `shelf_protected` NPC ban, `ngu_thu` backfill unblocking `#20` Stage-2B | Approved (`#20`) / Designed (`#30`) |
| **Combat (`#21`) & Power Rankings (`#44`)** | Bidirectional | Hard | `FighterCompiler` (`character_build_file`, dedicated `is_beast` branch + `beast.power_mult = 1.1`), `CombatPower.controlled`, `RatingService` sole combat power authority (`world_ticker.gd:129, 134`), `build_sig(p)` quantized Natal bucket, `CAST_ASSET_FILES` & `cast_ratings.json` regeneration gate (`AC-PR-58`) | Approved (`#21`, `#44`) |
| **Sects (`#26`), World Gen (`#27`), Living World Tick (`#28`), Provinces (`#48`)** | Bidirectional | Hard | `sects.md` Rule 20b `lineage` & `tree_route`; `world_builder.gd` `ProvinceBuildings.tally_halls` before `_step_random_fill` & `_step_cast`/`_step_beasts`; `world_ticker.gd` `on_stage_up`/`on_breakthrough`, `_intake` ordering, rating-backed duel semantics | Approved (`#26`, `#48`) / Designed (`#27`, `#28`) |
| **Effects (`#41`), NPC Traits (`#42`), Relationships (`#46`), Balance Harness (`#33`)** | Bidirectional | Hard | `effects.md` `AC-EF-34` (`npc: false` filter) & `AC-EF-32`; `NpcTraits.roll`/`from_authored` (6 craft callings, `clan_heir`/`mortal_noble`, retiring `c.traits`); `Ties.set_master`; `#33` Phase C censuses (`diagram_share_max`, companion/power distributions) | Approved (`#33`, `#41`, `#42`, `#46`) |

### Closed Cross-System Open Questions

| Upstream GDD | Closed OQ / AC | Resolution Ratified in This GDD |
|---|---|---|
| `item-database.md` (`#13`) | **OQ `#26`** (`artifacts_max = 3` vs `scale-without-caps.md`) | `1/2/3` (`artifacts_base=1, per_realm=1, max=3`) kept strictly as worldgen starting gear budget; runtime equip capacity uncapped to player Rule 11 `EquipSlots` (Rule 4d, F1). |
| `item-database.md` (`#13`) | **OQ `#30`** & **`AC-ID-102`** (held set piece equip on breakthrough) | `BuildGenerator.on_breakthrough` runs prioritized held-gear equip pass (worn-set pieces first), equipping Piece 2 on QR→FE breakthrough (Rule 6b). |
| `artifact-refining.md` (`#16`) | **OQ `#5`** (high-realm NPC Natal nourishment) | Core Formation+ (`r >= 2`) NPCs attune highest-priority equipped non-`0/0` artifact with lazy `natal_attuned_season` (`tenure_frac = 0.50`, `2×` Cap `#3`, `0` per-season writes; Rule 7, F5). |
| `spirit-beasts.md` (`#19`) | **OQ `#1`** (NPC beasts & insect swarms in `#24`) | Keep `21` authored beasts baseline + flag-gated bounded procedural `ngu_thu`/`beast_tamer` beasts (`max 80`) & colonies (`max 40`) + dynamic `#20` Auctions/Barter adoption with conserved upkeep (Rule 9c, F8). |

### Group-2 Cross-GDD Back-Links Owed (Queued for Continuity / Holistic Sync Pass)

1. **`item-database.md` (`#13`):** Mark OQ `#26` and OQ `#30` Closed by `npc-builds.md` Rules 4d & 6b; note `AC-ID-102` unblocked; update `#24` row in Dependencies from `Built, no GDD` to `Designed (npc-builds.md)`.
2. **`artifact-refining.md` (`#16`):** Mark OQ `#5` Closed by `npc-builds.md` Rule 7 & F5 (`natal_attuned_season` lazy NPC storage); add `#24` row in Dependencies.
3. **`spirit-beasts.md` (`#19`):** Mark OQ `#1` Closed by `npc-builds.md` Rule 9c & F8 (`max 80` beasts / `max 40` colonies + `16/16` cast `ngu_thu` backfill); update `#24` status in Dependencies.
4. **`market.md` (`#20`):** Update `#24` row (`:626`) from `Not Started` to `Designed (npc-builds.md)` citing unified Rule 10 `try_equip_acquired` and `16/16` cast `ngu_thu` backfill unblocking Stage-2B.
5. **`formations.md` (`#17`):** Cross-link `npc-builds.md` Rule 9a & F6 (`person.diagram` pre-selection, `sects_teaching.json` rank filter, and OQ `#6` `diagram_share_max <= 25%` census gate).
6. **`talismans.md` (`#18`):** Cross-link `npc-builds.md` Rule 9b & F6 (real-fight talisman pouch for `phu_luc`/`talisman_maker`, `#44` exclusion, zero random *Phù Bảo*).
7. **`dao-do.md` (`#10`):** Cross-link `npc-builds.md` Rule 5 & F3 (Chaos `AREA_CHAOS` fix, `purity_mult`, `tree_alloc_budget_ms`/`alloc_timeout_count`, `npc: false`, Cap `#16/#17` exclusivity).
8. **`sects.md` (`#26`), `world-generation.md` (`#27`), `living-world-tick.md` (`#28`):** Cross-link `npc-builds.md` Rules 2b, 4, 5e, 6, 11a (`scripture_pavilion` ordering, Rule 20b `lineage`/`tree_route`, Tier-C `thien_phu`, dynamic `on_stage_up`/`on_breakthrough`, rating-backed `world_ticker.gd:129, 134`).
9. **`power-rankings.md` (`#44`) & `combat.md` (`#21`):** Cross-link `npc-builds.md` Rules 11–12 (dedicated `is_beast` compilation + `beast.power_mult = 1.1`, quantized `natal_sig_bucket` in `build_sig(p)`, `CAST_ASSET_FILES` additions, `cast_ratings.json` regeneration gate).
10. **`npc-traits.md` (`#42`) & `effects.md` (`#41`):** Cross-link `npc-builds.md` Rules 3c, 4b, 5d, 8 (retiring legacy `c.traits`/`traits_per_person`, `rich_family_upbringings`, 6-skill `calling_skills`, `AC-EF-34` enforcement).

## Tuning Knobs

*(All knobs owned by upstream GDDs — `extra_slots_by_realm`, `artifact_slot_sense_step`, `cap_realm_min`, `tier_per_level`, `beast.power_mult`, `duel_kill_p`, `fate_start_share`, `aux_techniques_by_realm`, `age_min_by_realm` — are referenced from their owning GDDs without duplication.)*

| Knob | Category | File | Default | Safe Range | Too High Breaks | Too Low Breaks | Interacts With |
|---|---|---|---|---|---|---|---|
| `artifacts_base`, `artifacts_per_realm`, `artifacts_max` | Budget | `world_generation.json` (`npc_builds`) | `1`, `1`, `3` | `1`, `1`, `2–4` | Bloats worldgen `WorldDB` item count and `#20` surplus supply | Leaves high-realm worldgen NPCs under-geared vs reference rungs | `EquipSlots` runtime slots (F1), `ItemSets` Rule 22e |
| `cong_phap_tier_per_realm`, `cong_phap_tier_max` | Curve | `world_generation.json` (`npc_builds`) | `0.75`, `3` | `0.55–0.90`, `3` | Floods Qi Refining / FE NPCs with Earth/Heaven manuals | Starves CF+ NPCs of viable techniques; lowers `L_qi` | `scripture_pavilion` `tier_per_level` (F2) |
| `tech_layers_per_realm` | Curve | `world_generation.json` (`npc_builds`) | `3` | `2–4` | Unlocks late signature arts too early at QR/FE | Leaves CF/NS NPCs missing signature arts | `items_cong_phap.json` `unlock_layer` (F2) |
| `artifact_grade_cap_base`, `artifact_grade_cap_max` | Curve | `world_generation.json` (`npc_builds`) | `1`, `4` | `1–2`, `4` | Floods early worldgen with `Thượng`/`Cực` gear | Compresses CF+ gear differentiation | `ItemFactory.roll_grade`, `#20` Tier-2 supply |
| `artifact_root_element_chance` | Feel | `world_generation.json` (`npc_builds`) | `0.60` | `0.40–0.80` | Removes elementless gear variety | Weakens NPC `element_match_bonus_pct` coherence | `archetypes`, `CombatPower.artifact_numbers` |
| `archetype_keep_chance` | Feel | `world_generation.json` (`npc_builds`) | `0.20` | `0.05–0.35` | Many off-root builds with mismatched techniques/gear | Eliminates quirky off-type cultivators | `LinhCan` Rule 15, `archetypes` |
| `tree_focus_weight`, `tree_kind_scores`, `tree_score_jitter` | Curve | `world_generation.json` (`npc_builds`) | `2.0`, `{1,1,1,4,1.5}`, `0.5` | `1.5–3.5`, `notable 3–6`, `0.2–1.0` | Over-focus traps NPCs on dead-end clusters; high jitter makes paths random | Flat weights waste points on low-value small marks | `node_scale` (`purity_mult`, F3), `lineage.tree_route` |
| `tree_alloc_budget_ms`, `tree_alloc_max_pops` | Perf | `world_generation.json` (`npc_builds`) | `50.0` ms, `2000` | `20–100` ms (`0` in CI), `800–4000` | Long worst-case stalls on modded/pathological graphs | Truncates valid DT (`566`-pt) allocations early | `dao-do.md:728, 781`, `AC-KMD-54` |
| `skill_level_base`, `skill_level_per_realm`, `skill_level_jitter_max`, `skill_level_max` | Curve | `world_generation.json` (`npc_builds`) | `1`, `2`, `1`, `9` | `1`, `1–2`, `0–2`, `9` | Caps craft skills at `9` by Core Formation | Leaves CF/NS artisans unable to use Tier-2/3 diagrams, blueprints, or patterns | `calling_skills`, `#20` Stage-2B, `#17` `skill_min` |
| `rich_family_upbringings` | Balance | `world_generation.json` (`npc_builds`) | `["clan_heir", "mortal_noble"]` | subset of `traits.json:upbringing` | Inflates cast breakthrough edge score (`+0.3`) too broadly | Strips noble-born cast of `rich_family` edge | `ProgressionEdges.npc_edge_score` |
| `natal_tenure_frac`, `natal_sig_step` | Curve | `world_generation.json` (`npc_builds`) | `0.50`, `0.50` | `0.25–0.75`, `0.25–1.00` | `> 0.75` pushes ancient elders to `> 2.0×` gear scaling; low `sig_step` churns `#44` panels | `< 0.25` makes CF+ Natal bonuses invisible; high `sig_step` hides growth | `#16` F7, Cap `#3` `2×`, `#44` `build_sig` |
| `elo_kill_scale` | Curve | `world_generation.json` (`tick`) | `800.0` | `600–1000` | Flattens kill-rate gap between mismatched realms | Makes small Elo edges hit `duel_kill_p_max = 0.25` instantly | `duel_kill_p`, `duel_kill_p_max`, `#44` Elo scale |
| `diagram_share_max` | Gate | `crafting_diagrams.json` | `0.25` | `0.15–0.35` | Allows one dominant diagram to homogenize builds (Pillar 1) | Over-constrains small-pool Qi Refining diagram choices | `#17` `npc_use`, `sects_teaching.json` |
| `talisman_lower_tier_chance` | Feel | `world_generation.json` (`npc_builds`) | `0.35` | `0.00–0.50` | Weakens high-realm talisman casters' pouches | Removes lower-tier workhorse variety | `#18` `crafting_talismans.json` |
| `npc_companions_enabled`, `npc_beast_tamer_spawn_chance`, `npc_insect_tamer_spawn_chance`, `npc_generated_beasts_max`, `npc_generated_colonies_max` | Perf / Balance | `world_generation.json` (`npc_builds`) | `false`, `0.25`, `0.10`, `80`, `40` | `bool`, `0.1–0.4`, `0.05–0.25`, `40–150`, `20–80` | Inflates `WorldDB` `people` count, `WorldTicker` & `#44` panel load | Starves wild/NPC beast-tamer identity beyond the `21` authored beasts | `#19` `BeastKeeper.npc_season`, `#44` `worldgen` |

## Acceptance Criteria

*(Split cleanly into verified **Part A Live Baseline ACs** observed on `d154b047` and phase-tagged **Part B Targeted Redesign ACs** covering every Core Rule `1–12`, Formula `F1–F8`, Q1–Q4 ruling, and all `12` bundled contract alignments.)*

### Part A — Live Baseline ACs (Observed on `d154b047`)

- **AC-NB-01** `[Logic]` Baseline Procedural Equip, Auxiliary Slots, & Đạo Đồ Budget *(verified passing in `tests/unit/build/build_generator_equip_test.gd:11–62`)*. **GIVEN** `BuildGenerator.create_person` run across realms `0..4` (`kiem_tu`, `dan_su`, `the_tu`), **THEN** `>= 7/10` NPCs per realm `0..3` equip a realm-tier artifact, `tree_nodes.size() - 1 + tree_points == tree_points_for(r, stage)`, `aux_tech` holds exact `aux_techniques_by_realm[r]` (`1 / 2 / 2 / 2 / 2`) distinct usable techniques (`body` for `the_tu`, `secret` otherwise), and Core Formation Early exceeds Foundation Establishment Great Perfection power by `> 2.5×`.
- **AC-NB-02** `[Logic]` Baseline Age Spread & Peak-Stage Fate Roll *(verified passing in `tests/unit/build/build_generator_equip_test.gd:65–99`)*. **GIVEN** `80` Qi Refining NPCs generated by `BuildGenerator.create_person`, **THEN** `0` ages fall outside `[age_min_by_realm[0], lifespan]` and `>= 3` start in the top tenth of lifespan; **AND GIVEN** `60` peak-stage (`stage = 3`) vs `stage = 1` QR NPCs, **THEN** `60/60` peak-stage NPCs carry `bt_fate.realm == 0` (`<= 2` fated at `0.005`) while `stage = 1` carries empty `bt_fate`.
- **AC-NB-03** `[Logic]` Baseline Authored Cast Determinism *(verified passing in `tests/unit/world/cast_builds_test.gd:28–49`)*. **GIVEN** an authored cast build instantiated twice via `CastBuilds.make` into fresh `WorldDB`s, **THEN** root, authored talents, archetype, age, main technique layer, equipped gear, opened Đạo Đồ targets, craft skill, and `created_by == "cast"` match verbatim and produce identical `tree_nodes` and `linh_can` across runs.
- **AC-NB-04** `[Config/Data]` Baseline `world_history.json` Audit Counts *(observed on `d154b047`)*. **GIVEN** `assets/data/world_history.json`, **THEN** `1,909` total people (`1,748` living, `161` dead), `1,748` `cast_builds` entries (`436` with authored `thien_phu`, `1,312` Tier-C currently empty), `202` living Core Formation+ cast (`173` CF, `27` NS, `2` DT), and `21` authored living Spirit Beasts (`16` unique owners) are present and load without errors.

### Part B — Targeted Redesign ACs (Phases B1–B4)

- **AC-NB-05** `[Logic · BLOCKING · Phase B1]` Rule 2a (Tree-Before-Equip Ordering). **GIVEN** a Core Formation NPC (both procedural via `BuildGenerator.create_person` and cast via `CastBuilds.make`) whose Đạo Đồ opens `+1` `artifact_slots` or Capability `#2` (*Divided Divine Sense*) and whose gear list fills `base + extra_slots_by_realm[2] + 1` pieces, **WHEN** instantiation finishes, **THEN** `_allocate_tree` ran before `_equip_build` and the extra piece slots into `EquipSlots` cleanly (`unslotted.is_empty()`).
- **AC-NB-06** `[Logic · BLOCKING · Phase B1]` Rule 4a (Tier-C Empty `thien_phu` Deterministic Backfill). **GIVEN** all `1,748` living cast members instantiated across two different `game_seed` values (`101` and `999`), **WHEN** `CastBuilds.make` finishes, **THEN** `0` living cast members have empty or incomplete `thien_phu` (all `6` talent keys in `[1, 100]`), all `436` authored Tier-A/B talents match `world_history.json` verbatim, all `1,312` Tier-C cast receive identical `thien_phu` across both `game_seed` values (`cast_tp:<key>`), and partial-`thien_phu` fixtures preserve authored keys while filling only missing ones.
- **AC-NB-07** `[Logic · Phase B1]` Rule 4b (Cast Perks, `rich_family_upbringings`, & Peak-Stage `cast_fate`). **GIVEN** living authored cast instantiated across `2` `game_seed` values, **THEN** `0` un-authored perks are rolled on cast members, every cast member with `traits.upbringing in ["clan_heir", "mortal_noble"]` (`93` living cast) receives `background == "rich_family"` while `village_born`/`servant_born` keep `background == ""`, AND a synthetic peak-stage (`stage = 3`) cast fixture rolls `bt_fate.realm == r` on `"<seed>:cast_fate:<key>"` without mutating `build_sig(p)` across seeds.
- **AC-NB-08** `[Logic · BLOCKING · Phase B1]` Rule 4c, 5a–c, F3 (Chaos Focus Fix, `purity_mult`, & Cast Leftover Focus). **GIVEN** a Primordial Chaos (`hon_don`, purity `80`) cultivator with `focus = ["hon_don"]` adjacent to a Chaos notable (`area_kind == AREA_CHAOS`, `area_ids == []`) and a non-focus notable, **THEN** `allocate()` applies `tree_focus_weight = 2.0` AND `node_scale = 1.30` to the Chaos notable; **GIVEN** a Metal cultivator (`kim = 70`, `hoa = 0`) adjacent to equal-kind Metal and Fire notables, **THEN** `purity_mult` scores Metal `9.6` vs Fire `1.0`; **AND GIVEN** a Tier-C cast member with leftover `tree_points > 0` after `targets`, **THEN** `CastBuilds.make` passes `[start_id] + archetype.tree_focus` (deduplicated) to `allocate()`.
- **AC-NB-09** `[Logic · BLOCKING · Phase B1]` Rule 5c–d (`npc: false` Filter `AC-EF-34`, Cap `#16/#17` Mutual Exclusivity, & Allocator Safety Cap `dao-do.md:781`). **GIVEN** a Đạo Đồ fixture containing an `npc: false` Effect node (`combat_effects.json`), Cap `#16` (`#6580`), and Cap `#17` (`#6542`), **WHEN** `BuildGenerator.allocate()` runs on an NPC with `500` points at `r = 2`, **THEN** `0` `npc: false` Effect nodes are opened (`AC-EF-34`), and the NPC holds at most one of `{16, 17}` (never both, `AC-SB-13`); **AND WHEN** `tree_alloc_max_pops` is set to `5` (or `tree_alloc_budget_ms` expires) with `20` `tree_points`, **THEN** `allocate()` stops cleanly after `5` pops, keeps the `5` opened nodes, leaves `15` `tree_points` unspent, sets `stats["budget_exceeded"] == true`, and increments `BuildGenerator.alloc_timeout_count` by `1`.
- **AC-NB-10** `[Integration · BLOCKING · Phase B1]` Rule 6a, F4 (`on_stage_up` Incremental Progression & Stage-Loss Non-Double-Pay). **GIVEN** a Qi Refining stage-0 NPC (`level = level_peak = 1`, `points_total = 2`) advancing to stage 1 (`level = 4`, `points_total = 18`) in `WorldTicker`, **WHEN** `on_stage_up` runs, **THEN** `level_peak == 4`, `16` delta Đạo Đồ points are allocated incrementally (preserving all prior `tree_nodes` and leaving `session.rng` untouched), slotted techniques gain `+1` layer (`<= 3`), and `#44` marks `Rated → Stale`; **AND GIVEN** the NPC loses a stage (`level = 1`, `level_peak = 4`) and climbs back to stage 1, **THEN** `Δpts == 0` (no double points).
- **AC-NB-11** `[Integration · BLOCKING · Phase B1]` Rule 6b, 4d, F1, F4 (`on_breakthrough`, `#13` OQ `#30` / `AC-ID-102` Held-Gear Set Equip, 2nd Aux Unlock, `+2` Skills, & Uncapped Runtime Slots `#13` OQ `#26`). **GIVEN** a Qi Refining stage-3 cast member (`level_peak = 10`) wearing Piece A of 2-piece set `S2`, holding Piece B of `S2` unequipped in inventory, holding `1` auxiliary technique and `luyen_khi = 2`, **WHEN** `on_breakthrough` advances them to Foundation Establishment (`r' = 1, stage = 0`), **THEN** (1) `level_peak == 11` and `31` delta Đạo Đồ points allocate; (2) Piece B equips automatically and activates `set:S2` Modifiers and Effect (`AC-ID-102`; if Piece B was removed beforehand, `set:S2` does not activate); (3) a 2nd usable auxiliary technique unlocks (`aux_tech` filled `2/2`); (4) `luyen_khi` advances `2 → 4` (and `8 → 9` capped at `9`); (5) if no `tier >= 1` artifact is worn, `1` deterministic FE baseline artifact is equipped (skipped if the NPC already wears a Market `#20` `tier >= 1` piece!); and (6) a Core Formation NPC with `slots_runtime = 11` who acquires a 4th and 5th artifact equips all `5` without being blocked by `artifacts_max = 3` (closing `#13` OQ `#26`).
- **AC-NB-12** `[Logic · BLOCKING · Phase B1]` Rule 11a, F7 (`RatingService` Sole Power Authority in `WorldTicker`). **GIVEN** two NPCs `A` (`rating = 7,000`, legacy `power = 500`) and `B` (`rating = 6,200`, legacy `power = 900`) dueling in `WorldTicker` with `ratings.enabled() == true`, **WHEN** `B` upsets `A`, **THEN** `A` receives `"humbled"` (because `R_B < R_A`, ignoring inverted legacy `power`) and `kp == min(0.05 × pow(10.0, -800.0 / 800.0), 0.25) == 0.005` (`±1e-6`); **WHEN** `A` defeats `B` (`ΔR = +800`), **THEN** `A` does NOT trigger `humbled` and `kp == min(0.05 × 10.0, 0.25) == 0.25`; **AND WHEN** `ratings.enabled() == false`, **THEN** `world_ticker.gd:129, 134` falls back cleanly to legacy `power`.
- **AC-NB-13** `[Config/Data · Phase B1]` Rule 3c–d (Retire Legacy `c.traits` & Externalize 5 Constants). **GIVEN** `assets/data/world_generation.json` and `BuildGenerator.create_person`, **THEN** `npc_builds` defines `tech_layers_per_realm`, `cong_phap_tier_max`, `artifact_grade_cap_base`, `artifact_grade_cap_max`, `tree_score_jitter`, `skill_level_jitter_max`, `skill_level_min`, `skill_level_max`, and `aux_retry_attempts` (modifying any knob visibly changes generated output with zero hardcoded overrides in `build_generator.gd`), AND newly generated NPCs leave legacy `c.traits == []` while populating `c.npc_traits` (`event_context.gd` reads `npc_traits`).
- **AC-NB-14** `[Performance · Phase B1]` Rule 5c (`dao-do.md` `AC-KMD-54` Budget). **GIVEN** full world generation of `5,000` cultivators with `purity_mult`, Chaos focus fix, `npc: false`, and Cap `#16/#17` guards enabled, **THEN** per-NPC allocation stays `<= 50 ms` at `566` points and `<= 5 ms` at `120` points, total `5,000`-NPC worldgen completes within `<= 30 s`, and `BuildGenerator.alloc_timeout_count == 0` under normal data.
- **AC-NB-15** `[Logic · BLOCKING · Phase B2]` Rule 7, F5 (High-Realm Lazy Natal Attunement, Cap `#3` `2×`, Quantized `build_sig`, & Zero Per-Season Writes). **GIVEN** a `280`-year-old Core Formation (`r = 2`) NPC at `now_season = 4,800` wearing a `0/0` ring, a rolled `Phi Kiếm`, and a `unique` named sword, **WHEN** instantiated, **THEN** the `unique` sword is attuned (`natal_item_id`), `natal_attuned_season == 4,400`, `natal_seasons_eff == 400`, `natal_mult == 1.500` (`±1e-4`), and `natal_sig_bucket == 20`; with Capability `#3`, `natal_seasons_eff == 800` and `natal_mult == 1.707` (`±1e-3`); advancing `1` season performs **`0` writes** to `natal_attuned_season` and keeps `natal_sig_bucket == 20` (zero per-season `Stale` churn); a Foundation Establishment (`r = 1`) NPC or a CF NPC wearing only `0/0` jewellery starts with `natal_item_id == ""`; and an NPC breaking through `1 → 2` at season `S` sets `natal_attuned_season == S` (`natal_mult == 1.000`).
- **AC-NB-16** `[Logic · BLOCKING · Phase B2]` Rule 8, F4 (All 6 Craft Skills + `16/16` Authored Beast-Owner `ngu_thu` Backfill). **GIVEN** `200` procedural NPCs spanning all `14` `traits.json` callings and `7` archetypes, **THEN** all `6` craft skills (`dan_dao`, `linh_thuc`, `tran_phap`, `luyen_khi`, `phu_luc`, `ngu_thu`) appear across the cohort with `level ∈ [1, 9]` (synergy `+1` when archetype and calling coincide; both trained when distinct); **AND GIVEN** full continent worldgen of `world_history.json`, **THEN** `16/16` living authored beast owners (and all `90` `beast_tamer` cast) hold `c.skills["ngu_thu"].level >= clamp(1 + r, 1, 9)`, passing `#20` Market Stage-2B `ngu_thu > 0` gates.
- **AC-NB-17** `[Integration · BLOCKING · Phase B2]` Rule 2b, 5e (`scripture_pavilion` Ordering & `sects.md` Rule 20b Lineage/Route). **GIVEN** a sect whose seat has a Level-3 `scripture_pavilion` (`lib = 0.45`), **WHEN** `WorldBuilder.generate()` runs `_step_random_fill` AND `WorldTicker._intake()` admits a newcomer to that sect, **THEN** `ProvinceBuildings.sect_hall(db, sect_id, "scripture_pavilion") == 3` is live during `_equip_build` in BOTH paths (producing measurably higher average technique tier than a Level-0 sect); **AND GIVEN** a sect fixture carrying `lineage: {outer, main, secret, tree_route: [n1, n2]}`, **THEN** non-exception members learn their rank-appropriate lineage method and open `n1, n2` before greedy allocation, while `khach_khanh` guest elders skip lineage and roll outside methods.
- **AC-NB-18** `[Logic · Phase B2]` Rule 4d (`#13` Rule 22e QR 2-Piece Set 1-Worn / 2nd-Held). **GIVEN** a Qi Refining (`r = 0`) authored cast fixture carrying `2` pieces of a 2-piece set (via `gear` length `2` or `held_gear`), **WHEN** `CastBuilds.make` runs, **THEN** strictly `1` piece is in `c.equipped`, the 2nd piece is owned (`owner_id == c.id`) and unequipped (`Held`), and `0` `set:*` bonuses are active until breakthrough (`AC-ID-102`).
- **AC-NB-19** `[Integration · BLOCKING · Phase B3]` Rule 10 (Unified Market `#20` Rule 11 Swap & `#30` Rule 9 / Rule 18 Bans). **GIVEN** an NPC wearing a Natal unique weapon and a rolled Tier-1 armour in full slots, **WHEN** `try_equip_acquired` receives (a) a Tier-2 armour with `g_eval = +0.25, fit_raw = +0.40`, **THEN** it equips the Tier-2 armour and moves the Tier-1 armour to unequipped surplus without touching the Natal unique weapon; (b) an off-element Tier-2 weapon with `g_eval = -0.10` or `fit_raw = -0.20`, **THEN** it leaves it unequipped in surplus; (c) Barter/Auction consignment lists are queried, **THEN** `0` equipped items appear (`#30` Rule 9); and (d) any NPC action targets a `shelf_protected: true` Rule 18 par manual, **THEN** it is refused.
- **AC-NB-20** `[Integration · BLOCKING · Phase B3]` Rule 11b, F8 (Dedicated Spirit Beast Compilation in `FighterCompiler`). **GIVEN** any of the `21` authored Spirit Beasts (e.g., `ngoc_dieu` Ice `sable_marten` Core Formation) compiled via `FighterCompiler.character_build_file()`, **THEN** it compiles from its `creatures_linh_thu.json` v2 family strikes & innate hook (ZERO fallback to human `typical[r]` arts, `report` does NOT contain `"fights with the typical kit"`), applies `combat_rules.json:beast.power_mult` (`1.1`), and compiles cleanly in both GDScript and Python fight engines.
- **AC-NB-21** `[Integration · Phase B4]` Rule 9a, F6 (`#17` Pre-Selected `person.diagram` & OQ `#6` Diversity Gate). **GIVEN** `crafting_diagrams.json:npc_use == false`, **THEN** all NPCs compile on the default art line (`c.diagram == {}`); **WHEN** `npc_use == true`, **THEN** `BuildGenerator` / `CastBuilds` pre-select and persist `c.diagram` respecting `sects_teaching.json` rank, `realm_min`, `tran_phap` `skill_min`, `slots_by_realm`, and `special` exclusion, `Diagrams.panel_payload()` applies it in `O(1)` without scanning the catalogue at compile time, AND a `5,000`-NPC Balance Harness census confirms `max_{d ≠ default} count_r(d) / N_r <= 0.25` at every realm `r ∈ [0..4]` (`#17` OQ `#6`).
- **AC-NB-22** `[Integration · Phase B4]` Rule 9b, F6 (`#18` Talisman Pouch, `#44` Exclusion, & Zero Random *Phù Bảo*). **GIVEN** `200` procedural NPCs including `talisman_maker` / `phu_luc >= 1` and non-talisman NPCs, **THEN** only `phu_luc >= 1` / `talisman_maker` NPCs carry `talisman_pouch` (`1–2` templates, `1–3` qty, `tier <= r`, zero `pha_canh`), `0 / 200` procedural NPCs spawn with `is_phu_bao == true`, talismans fire in real `CombatService` fights, AND mutating `talisman_pouch` leaves `RatingService.build_sig(p)` and `#44` rating panel results bit-identical (`talismans.md:142`).
- **AC-NB-23** `[Integration · Phase B4]` Rule 9c, F8 (`#19` Bounded Procedural Companions & Conserved Upkeep). **GIVEN** a `5,000`-NPC continent generated with `npc_companions_enabled == true`, **THEN** all `21` authored beasts exist verbatim, procedural generated beasts `<= 80` and colonies `<= 40` (all owned by `ngu_thu >= 1` / `beast_tamer`, `beast.realm_index <= owner.realm_index`, `colony.tier <= min(1, r)`), AND running `WorldTicker.tick()` with `BeastKeeper.npc_season()` yields Formula H `|MoneyLedger.season_check().gap| < 1e-6`.
- **AC-NB-24** `[Integration · BLOCKING · Phase B1–B4]` Rule 12 (`cast_ratings.json` Regeneration & `AC-PR-58` Gate). **GIVEN** any Phase B1–B4 implementation slice merged into live code and `tools/design/ranking/export_cast_ratings.gd` re-run, **WHEN** `RatingService.worldgen()` runs on a new continent, **THEN** `CAST_ASSET_FILES` hashes every consulted build file, `out.precomputed_cast == 1,769` (`1,748` living cast + `21` authored beasts, `0` fallback misses), `0` load-time fights run for authored cast/beasts, and tampering with any cast member's `thien_phu`, `natal_sig_bucket`, or `diagram` cleanly transitions `Rated → Stale` (or triggers Rule 16 fallback on load).

## Open Questions & Follow-Up Work

| # | Item | Owner | Target Resolution |
|---|---|---|---|
| 1 | **`export_world.py` Data Exports (`sects[].lineage` & 3 QR 2-Piece Set Held Items):** Export each sect's authored `lineage` (`outer`, `inner`, `main`, `secret`, `body`, `tree_route`) from `design/world/depth/sects/*.techniques.json` into `world_history.json`, and export the 2nd held set piece (`held_gear` or 2nd `gear` entry) for the `3` Tier-A Qi Refining cast (`to_mo_van`, `du_chuc_nhi`, `nhieu_ha_loi`) so `AC-ID-102` fires on real continent data as well as unit fixtures. | `tools-programmer`, `world-builder` | Phase B2 data export |
| 2 | **Phase C Census Gates (`npc_use` Diagrams & `npc_companions_enabled`):** Run Balance Harness (`#33`) `5,000`-NPC world census to verify `#17` OQ `#6` (`diagram_share_max <= 0.25` per realm) before flipping `crafting_diagrams.json:npc_use = true`, and measure panel/tick cost + Elo median shift before flipping `npc_companions_enabled = true`. | `systems-designer`, Balance Harness (`#33`) | Phase B4 rollout |
| 3 | **Legacy `c.traits` Reader Migration (`event_context.gd:94`):** Migrate `src/gameplay/events/event_context.gd:94` from `gd.names().traits` / `c.traits` to `NpcTraits` v2 before removing legacy `traits` keys from `names.json`. | `gameplay-programmer` | Phase B1 cleanup |
| 4 | **Group-2 Cross-GDD Back-Link Sweep:** Apply the `10` back-link updates listed under *Dependencies → Group-2 Cross-GDD Back-Links Owed* (closing `#13` OQ `#26`/`#30`, `#16` OQ `#5`, `#19` OQ `#1`, and updating `#24` status across `#10`, `#17`, `#18`, `#20`, `#21`, `#26`, `#27`, `#28`, `#41`, `#42`, `#44`). | `game-designer` | Continuity / holistic `/review-all-gdds` pass |
| 5 | **Closed 2026-11-29 — Authored Cast `rich_family_upbringings` Refinement:** Resolved in `progression-edges.md` Q4 (Rule 9b, F5): confirmed `rich_family_upbringings = ["clan_heir", "mortal_noble"]` (`77 + 16 = 93` living cast receive `rich_family` `+0.30` edge score). | user, `systems-designer` | Closed 2026-11-29 (`progression-edges.md` Q4) |
