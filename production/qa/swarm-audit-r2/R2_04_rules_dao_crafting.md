# R2-04 — Rules core, Đạo Đồ, 301 Ways, side-trees, traits, allocator, crafting

**Round 2 adversarial audit.** Auditor: R2-04 (Claude Opus 5.6). Date: 2026-12-24.
**Target:** `v2/` working tree on `57d19570b` (Wave 8 `F3` fixes, uncommitted). **Oracle:** `my-game-oracle/src/` (v1, read-only).
**Method: static only.** Code was read side by side with v1 and the live JSON in `assets/data/`. No cargo build, test or game run was made, so nothing here is a reproduced failure. Items that were not traced to the end are in section 8, with no severity.

Path short forms: `S/` = `v2/crates/sim-session/src/`, `R/` = `v2/crates/sim-rules/src/`, `W/` = `v2/crates/sim-world/src/`, `V1/` = `my-game-oracle/src/gameplay/`.

## 1. Verdict

The **rule functions** are mostly right now. `cong_phap.rs`, `rules.rs`, `ladder.rs`, `edges.rs`, `mastery.rs`, `tree.rs`, `tree_ops.rs`, `side_tree.rs` and the herb and talisman formulas match v1. The problem moved one layer up: **the actions and the ticker often do not call them.**

- `alchemy::plan_craft` / `plan_craft_gd`, `herbs::plan_plant_seed_gd`, `talismans::plan_draw` and `formations::plan_build` have **no production caller**. The live actions still use separate, invented logic, so a "fixed in rules" item is not fixed in the game.
- The player's seasonal cultivation still uses `CongPhapConfig::default()` and a stat sheet with no Đạo Đồ, Way, mastery, side-tree or item context.
- **The answer to "do the craft window's odds match the action 100%?" is no**: alchemy and refining both differ, and talismans show no odds (section 5).

| Severity | Count |
|---|---|
| P0 | 9 |
| P1 | 24 |
| P2 | 22 |

## 2. Fix-status matrix

| ID | Status | Evidence |
|---|---|---|
| H03-P0-01, C02 H1/H2 mastery | **FIXED**, 2 P2 left | `S/actions/dao.rs:243-353`, `R/dao/mastery.rs` |
| H03-P0-02 `road_grants`, `road_purity_reversals` | Both now saved for the player, but variants are not: **PARTIAL** → P1-01, P1-02 | `S/actions/dao.rs:122-142, 211-222`, `S/views/dao.rs:700-732` |
| H03-P0-03 side-tree spend, `__free_spent__` | **FIXED** (free points spent first and recorded); refund on loss missing → P1-06 | `S/actions/dao.rs:449-461`, `R/dao/side_tree.rs:21, 262-526` |
| H03-P0-04, C02 H4 avatar Way | **FIXED** | `S/actions/dao.rs:544-601`, `R/dao/way.rs:452-460, 576-584` |
| H03-P0-05 Capabilities #2, #13, #17 | **FIXED** on the sheet and in slots: #2 slots, #13 `talisman_keep_pct` 30, #17 `bonus_slots` −1 and `share_mult`. #17's companion limit is a lead (section 8) | `R/character/stat_sheet_phases.rs:284-334`, `R/items/slots.rs:385-393`, `S/views/fight_companions.rs:36-48` |
| H03-P0-06 `CongPhapConfig` | **PARTIAL, still P0** → P0-01 | `R/cultivation/cong_phap.rs:56-135` right; `S/ticker/helpers.rs:86` wrong |
| H03-P0-07, C02 F2 `EquipConfig` | **FIXED**, 2 P2 left | `R/items/slots.rs:39-118` |
| H03-P0-08, C02 B1/B2 breakthrough chance | **FIXED** | `R/cultivation/rules.rs` |
| H03-P0-09 ladder | **FIXED** | `R/cultivation/ladder.rs:141-152, 242-266` |
| H03-P0-10 alchemy and refining | **PARTIAL** | P0-04 to P0-07, P1-13 to P1-17 |
| H03-P0-11 talismans and formations | Formation build and talisman draw **NOT FIXED**; slotting **PARTIAL** | P0-08, P1-18, P1-19 |
| H03-P0-12, C02 C1 breakthrough inputs | **PARTIAL** → P1-07 | `S/actions/turn_cult_items.rs:29-119` |
| H03-P1-01, C02 H3 choose_start | **FIXED** (fails open, P2) | `S/actions/dao.rs:31-68` |
| H03-P1-02 Way view | **FIXED** | `S/views/dao.rs:196-260, 424-485` |
| H03-P1-03 companions | Beasts **FIXED**; insects **NOT FIXED** → P1-11 | `S/views/fight_companions.rs` |
| H03-P1-04 refinery odds and fuel | **PARTIAL** → P1-17 | `R/crafting/refinery.rs` |
| H03-P1-05 pill tier from price | **NOT FIXED** → P1-13 | `R/crafting/alchemy.rs:427-446` |
| H03-P1-06 herb value, seed gate | Formula B **FIXED**; seed gate **NOT FIXED** → P1-20 | `R/crafting/herbs.rs:202-306` |
| H03-P1-07 talisman ink and odds | **FIXED in rules, never called** → P1-18 | `R/crafting/talismans.rs:157-186` |
| H03-P1-08 formation max level | **Finding's premise is wrong** (see note) | `R/crafting/formations.rs:266-281` |
| H03-P1-09 beast loyalty, caps, mounts | **PARTIAL** → P1-10 | `R/character/beasts.rs` |
| H03-P1-10 `average_purity`, area scale | **FIXED** | `R/character/linh_can.rs:172-184, 378-409` |
| H03-P1-11 side-tree view | **FIXED** | `S/views/dao.rs:595-696` |
| H03-P1-12 | **FIXED** | `S/actions/refining_talisman.rs:284-298` |
| H03-P1-13 edges and perks | **FIXED** | `R/cultivation/edges.rs:107-110, 165-181` |
| H03-P1-14 herb plots | **PARTIAL** → P1-20, P1-21 | `S/views/craft_abode.rs:57-83` |
| C02 H5 glimpse options | **NOT FIXED** → P1-05 | `S/actions/dao.rs:472-505` |
| C02 H6 pending-event guard | **NOT FIXED** (P2) | `S/actions/dao.rs` |
| C02 I1 custom forge cannot fail | **FIXED** (it can fail), but skill is always 0 → P0-04 | `S/actions/refining.rs:426-449` |
| C02 I2 forge needs nothing | **PARTIAL**: exact units are now used, but one unit is enough and no season is spent → P0-07 | `S/actions/refining.rs:414-425` |
| C02 I3 empty artifacts | **NOT FIXED** → P0-05 | `S/actions/refining.rs:453-477` |
| C02 I4 named artifacts | **PARTIAL**: material, skill and failure added; cost still flat → P0-07 | `S/actions/refining.rs:561-600` |
| C02 I5 pills without ingredients | **PARTIAL**: ingredients and level required; quality, XP and season missing → P0-06, P1-14, P1-22 | `S/actions/economy_craft.rs:28-196` |
| C02 I6 slotting unowned talismans | **PARTIAL**: ownership fixed → P1-19 | `S/actions/economy_craft.rs:219-240` |
| C02 I7 upgrades always work | **PARTIAL**: own upgrades can fail; commission cannot, and the second path remains → P0-07, P1-16 | `S/actions/refining_talisman.rs:88`, `economy_craft.rs:257-347` |
| C02 I8 `nurture` | **FIXED** as an alias of `attune_natal`; yearly natal growth not verified | `S/actions/refining.rs:132` |
| C02 I9 other refining gaps | **PARTIAL**: attune costs a season and `seal_phu_bao` gives an item; free reattune and unused scrolls remain | `S/actions/refining_talisman.rs:140-253, 489-507` |
| C02 I10 `draw_talisman` gates | **NOT FIXED** → P1-18 | `S/ticker/turn_verbs.rs:349-428` |
| C02 I11 view/action odds | **NOT FIXED** → P1-15 | section 5 |

> **Note on H03-P1-08.** It asked for a clamp to `max_level` 5. `V1/crafting/formations.gd:74-81` says standing arrays have **no** max level (user decision, 2026-11-24). The fix added the clamp. Remove it when `plan_build` is wired in.

## 3. P0 findings

### P0-01 — Player's seasonal cultivation uses the wrong technique config and a bare stat sheet
- **Proof:** `S/ticker/helpers.rs:86` `let cp_cfg = CongPhapConfig::default();` with `tech_norm` 1.0 (live: 2), `layer_speed_floor` 0.4 (live: 0.7), a shifted `tier_max_realm` and a wrong `count_gain`. `S/ticker/helpers.rs:70` builds `build_stat_sheet(data, &person, &[])`: no Đạo Đồ, mastery, Way, side-tree, trait or item modifiers.
- **Effect:** the core loop runs at the wrong speed, and no tree, Way or item bonus to cultivation reaches the player. Breakthrough, fights and NPCs use the right config, so the player is out of step with all of them.
- **Fix:** `CongPhapConfig::from_game_data(data)`; replace line 70 with the shared player-sheet builder (P1-07). Do the same at `:463`. Delete the `Default` values at `cong_phap.rs:138-162` or make them equal the live file.

### P0-02 — Failed breakthrough uses invented, much lighter penalties and never kills
- **Proof:** `S/actions/turn_cult.rs:654-657`: tâm ma +8, vitality −0.15, tu vi ×0.85. Live `cultivation_realms.json`: `failure_tam_ma_gain` **15**, `failure_khi_huyet_loss_frac` **0.4**, `failure_tu_vi_loss_pct` **0.3**, `backlash_death_tam_ma_threshold` 90, `tam_ma_backlash_divisor` 2. `V1/cultivation/cultivation_rules.gd:593-707` also applies overflow scaling, protector shielding, `safe_failure` and a qi-deviation roll that can kill. No v2 Rust code reads these keys.
- **Fix:** port `resolve_attempt` into `R/cultivation/rules.rs`, returning the losses, backlash and death. Apply that result here.

### P0-03 — A breakthrough attempt does not cost a season
- **Proof:** `S/actions/turn_cult.rs:433-674` returns after changing the person; there is no season pass, `season_time_used` charge or per-season limit. The host adds none: `dispatch_domain_command` (`S/host_commands.rs:121-166`) only rehashes, and seasons advance only through `PassSeason` and `RunTurnVerb` (`:34-42`). v1 ends every attempt with `_pass_season("")` (`V1/session/game_session.gd:8710-8721`). The UI only sends the command (`v2/apps/web/src/ui/windows/tribulation/route.tsx:95-116, 339-350`).
- **Effect:** the player can repeat attempts within one season. With P0-02, a realm is a matter of clicking.
- **Fix:** run the attempt as a turn verb that advances the season, as v1 does.

### P0-04 — Refining reads a skill that does not exist
- **Proof:** `S/actions/refining.rs:336` reads `skills["khi_dao"]`. Live `crafting_refining.json` has `"skill": "luyen_khi"`, and the view reads `luyen_khi` (`S/views/craft_abode.rs:291`). The level is therefore always 0. The gate at `refining.rs:407-413` then needs `req − 1 ≤ 0`, which only tier 1 meets.
- **Also:** `:362` reads `min_skill_by_tier`, which is not in the live file. The live keys are `min_level` [0,2,4,6,8] and `blueprint_min_level` [0,1,3,5].
- **Fix:** take the id from `crafting_refining.config["skill"]`; use `max(min_level[tier], blueprint_min_level[grade])` for named items (`V1/crafting/refinery.gd:770-777`).

### P0-05 — Forged items are empty and cannot be equipped in a base slot
- **Proof:** the `ItemRecord`s at `S/actions/refining.rs:462-477` and `:618-634` leave `base`, `element`, `attack`, `defense`, `affixes` and `modifiers` unset (`..ItemRecord::default()`). Rolled lines go to `extras["modifiers"]` (`:456`, `:611`), which `R/items/stats.rs:43-78` never reads. With `base: None`, `can_equip_in_slot` (`R/items/slots.rs:195-228`) finds no role.
- **Fix:** set every typed field from the `items_artifacts` base definition and scale attack/defense by tier and grade. Write rolls to typed `affixes`/`modifiers`. Roll the grade (`refinery.gd:1709-1737`) instead of the fixed 0 at `:471`.

### P0-06 — None of the four breakthrough pills can be crafted
- **Proof:** `S/actions/economy_craft.rs:71` reads `it.extras.get("age")` with default 1.0. `age` is a typed field on `ItemRecord`, and no harvest sets it in either place (`economy_craft.rs:499-509`, `S/actions/abode_beasts.rs:790-799`, `S/ticker/turn_verbs.rs:274-283`). Only worldgen starter herbs carry `extras["age"]` (`S/worldgen_player.rs:201`), and the oldest is 8. `truc_co_dan`, `ngung_nguyen_dan`, `hoa_anh_dan` and `hoa_than_dan` need main herbs with `min_age` 40, 42, 60 and 100 (`items_recipes.json`).
- **Fix:** set typed `age` **in years** (plot ages are in seasons, so divide by 4) and Formula B `value` on every herb created. Read `it.age` in the craft action. Remove the growth cap in P1-21: `hoang_tinh_sam` matures at 10 years, so the cap stops it at 14, below the 40 that Trúc Cơ Đan needs.

### P0-07 — Forge and upgrade costs are flat, and one unit of any material is enough
- **Proof:** `validate_materials(ctx, pid, material_ids, 1)` at `S/actions/refining.rs:414, 561` and `S/actions/refining_talisman.rs:44`. Fuel is `40*tier` (`refining.rs:420`), `60*tier*grade` (`:571`) or `100|160*tier` (`refining_talisman.rs:49-53`). v1 needs value `V_req` 30/120/450/1200/2400, `min_rarity` [1,2,3,4,4] and a catalyst, with fuel from `compute_fuel`.
- **Upgrades** (`refining_talisman.rs:17-138`): no skill gate; `commission` skips the realm check (`:35`) and **always succeeds** (`:88`; v1 rolls `commission_success_chance`, `refinery.gd:2405`); a tier raise changes only `tier` and `value`, not attack or defense (`:99-102`); `temper` multiplies dead `extras["modifiers"]`.
- **Fix:** build one `refinery::plan_*` per operation with the v1 checks and use it for quote and action.

### P0-08 — Formation building is still the pre-fix version and gives unlimited qi density
- **Proof:** `S/actions/abode_beasts.rs:562-604` charges a flat `cost_lt` and pushes the id to `extras["abode_formations"]` with no dedupe, level, materials, skill or home check. The stat sheet reads `person.formations` (`R/character/stat_sheet_phases.rs:235`), so most formations do nothing. `S/ticker/helpers.rs:242-253` adds `per_level` for **every duplicate**.
- **Effect:** repeated `tu_linh` builds add density each time at the same price, with no upkeep.
- **Fix:** call `formations::plan_build`, write `person.formations[fid] = level`, apply `cost_growth` 2.5, charge `formations::upkeep`, and make the ticker read levels.

### P0-09 — Technique layers never rise
- **Proof (by absence):** a search of all `v2/crates` for `layer_cost`, `add_mastery`, `mastery_gain`, `mastery_base`, `trio_cost` and `layer +=` finds nothing. The only v2 write of a technique `layer` during play is `Some(1)` on learning (`S/actions/turn_cult.rs:347`); the only others are worldgen and cast data. v1 raises layers each season through `CongPhap.season_tick` → `add_mastery` (`V1/cultivation/cong_phap.gd:687-710`).
- **Effect:** the player's techniques stay at layer 1 for the whole life, so speed and power stay at the floor and layer 3/6 side-tree points are out of reach.
- **Fix:** port `layer_cost`, `gated`, `mastery_gain`, `add_mastery` and `season_tick` into `cong_phap.rs`; call them from the season ticker for the player and NPCs.

## 4. P1 findings

### Đạo Đồ, Ways, side-trees

- **P1-01 — Variant purity is recomputed, then thrown away.** `S/views/dao.rs:717-731` calls `root.recompute_derived(meta)` but writes back only `"road"`. Readers use the stored `variants` as is (`S/views/mod.rs:489-516`, `R/character/linh_can.rs:62-109`). v1 stores them (`V1/character/linh_can.gd:389-391`). So buying or refunding roads never changes Băng, Lôi, Phong and similar. **Fix:** also insert `variants` from `root.variants` into `obj`.
- **P1-02 — NPC tree growth drops road purity and capabilities.** `W/build_gen/generator.rs:200-210 apply_plan_to_person` saves only `tree_nodes` and `power`. The plan's `road_final` and `new_caps` are never written to the person, on either stage-up or breakthrough (`W/demographics/mod.rs:283, 301`). v1 writes `road_final` back (`V1/dao_do/native_dao_do_allocator.gd:449-453`). The sheet at `:103` also uses the pre-plan root. **Fix:** write `plan.road_final`, recomputed variants and `plan.new_caps`; build the sheet from the updated person.
- **P1-03 — Variant roots are never rolled.** The world builder, intake and player creation all write `"variants": {}` (`W/builder/mod.rs:313`, `W/demographics/s2_intake.rs:166`, `S/worldgen_player.rs:320`). No roll exists under any v1 name (`roll_innate`, `roll_newly_eligible`, `variant_chance`, `awakening`) in `v2/crates`. v1 rolls innate and derived variants at birth and when newly eligible (`linh_can.gd:199-203, 319-332`). Only authored cast builds and root treasures give one. Eight Ways need a variant (`bang`, `cuong_phong`, `hon_don`, `loi`, `luyen_nguc`, `phong`, `suong`, `van_cloud`), so most characters can never be offered them. **Fix:** port `_roll_innate` and `roll_newly_eligible`; call at birth and after purity changes.
- **P1-04 — `single_artifact` strips the wearer to one piece.** `R/items/slots.rs:294-306` keeps only the first equipped item, labels it `"weapon"` and unslots the rest. v1 `controlled` (`V1/combat/combat_power.gd:390-411`) keeps every base-slot piece and allows one extra piece. In v2 the wearer loses armour, rings and necklace. **Fix:** run the normal slot assignment, then keep only the first extra piece.
- **P1-05 — Glimpse has no reroll, focus or decline, and picking a Way forces a purchase.** `S/actions/dao.rs:487` passes reroll `0` and focus `""`. A Way is unlocked only inside `way_apply`, which also needs a 2-point node (`:547-550`). v1 has `glimpse_dao_way(focus)`, one `way_reroll_glimpse`, and `way_pick_glimpse` with decline (`game_session.gd:10126-10260`). **Fix:** add reroll and pick/decline commands; make the pick free.
- **P1-06 — Points in an item's side-tree are lost with the item.** `refund_item_tree` and `reconcile_orphaned_item_trees` (`R/dao/side_tree.rs:532-603`) are called only by tests. Selling, gifting or destroying the item strands shared Đạo Đồ points. **Fix:** call reconcile after every ownership change and on season tick and load.
- **P1-07 — Player sheets are built in several different ways.** `build_player_sheet` (`S/actions/turn_cult_items.rs:104-116`) omits side-tree modifiers, sect halls and beasts. `S/views/character.rs:78-82` passes only items, so the character sheet and lifespan shown to the player ignore Đạo Đồ, Ways, mastery and traits. `S/views/craft_abode.rs:295` and `S/ticker/helpers.rs:70, 463` pass nothing. Only `S/views/fight_compile.rs:226-254` is near complete. **Fix:** one shared `player_sheet(person, db, gd, graphs)` based on `fight_compile.rs`, used everywhere.

### Cultivation, equipment, companions

- **P1-08 — Breakthrough entry conditions do not hold.** `S/actions/turn_cult_trib.rs:492-506`: `density_min` reads `extras["local_density"]`, which nothing writes, and defaults to the required value, so Kết Đan's 1.4 density always passes. `"insight"` (Hóa Thần) falls to `_ => Ok(())`; `has_insight` is set by events but not checked here. An unmet tâm ma condition refuses outright, where v1 allows a confirmed bare attempt. **Fix:** compute density with the same code as the ticker; check `person.has_insight`; add the confirmed bare path.
- **P1-09 — Equipping can overwrite gear, and most multi-slot gear is impossible.** `S/actions/turn_cult.rs:80-85` stores one id per slot key. Live data gives two ring slots and several extra slots, but a second ring or extra piece silently replaces the first. If `equipped` is a JSON array (the v1 form, which `equipped_slot_map` accepts), `as_object_mut` is `None` and the action **reports success without equipping**. Unequipping a natal item (`:89-113`) does not break the bond. **Fix:** store v1's ordered `equipped` list plus `equip_slots` pins, and use `slots::controlled` for limits.
- **P1-10 — Mounts and beast limits are dead.** `mount_mod` runs only from `ctx.beasts` (`R/character/stat_sheet_phases.rs:507`), and no `SheetContext` sets `beasts`, so mount travel speed never applies. `slot_cap` and `colony_slot_cap` (`R/character/beasts.rs:152-162`) have no production caller and ignore `than_hon_per_extra_beast`, `colony_slots_per_skill_levels` and Capability #16. **Fix:** fill `beasts` in the shared sheet; complete both caps and enforce them.
- **P1-11 — Insect swarm power is invented.** `S/views/fight_companions.rs:221-249` reads `swarm_base_share` and `swarm_pop_ref`, which do not exist, and uses `u × 0.25 × sqrt(pop/40)` with a 0.05 floor. v1 uses `c_swarm_base` 0.45, `n_ref` [50,120,300,750,1800], `s_n_exp` 0.35, a split across colonies, Capability #17, a swarm cooldown and overload trim (`V1/character/insect_colony_keeper.gd:1490-1595`). It also uses the whole population rather than `deploy_count`. **Fix:** port `compute_swarm_metrics` and `evaluate_overload_trim`.
- **P1-12 — Technique slotting skips v1's checks.** `S/actions/turn_cult.rs:359-431` ignores `tech_kind` and the aux index, clears **all** aux slots on `None`, and gives no warning when lifespan would fall below age. v1: `cong_phap.gd:213-242`, `game_session.gd:7656-7680`. `meditate_heart_demon` (`:681-711`) has the same kind of gap: raw đạo tâm, no abode bonus and no season cost. **Fix:** port `CongPhap.set_slot` and the confirm step; run meditation as a turn verb.

### Crafting

- **P1-13 — Pill tier is one too low above 20 LT.** `R/crafting/alchemy.rs:439-444` sets `tier = i + 1` for each edge reached. v1 starts at 1 and adds 1 per edge passed, with strict `edge < value` (`V1/economy/craft_economy.gd:53-58`). Price 2,140 gives 3 instead of 4, so the fuel share is 0.10 instead of 0.15. **Fix:** `1 + edges.iter().filter(|e| **e < price).count()`, range 1..=6; add the sixth entry to the default `fuel_frac_by_tier` (`:45`).
- **P1-14 — Crafting awards no skill XP (by absence).** Across all `v2/crates`, `.xp` is changed in one place only. That is a treasure (`S/actions/turn_cult_treasures.rs:427-438`). Every recipe above the starting level is locked. **Fix:** award v1 XP on success and failure in alchemy, refining, talismans and formations.
- **P1-15 — Craft window odds differ from the action's odds.** See section 5. **Fix:** one `craft_inputs(person, sheet)` helper used by both.
- **P1-16 — A second, cheaper tier raise is still live.** `S/actions/economy_craft.rs:257-347` (`craft_action_cmd "tier_raise"`): flat `100×tier`, any material, skill 0, value ×1.4. **Fix:** delete it and route to the refining action.
- **P1-17 — Remaining refinery formula errors.** `R/crafting/refinery.rs`: `:366-373` gives the material bonus `k*(rho-1)` to every operation (v1: `min(15, 8·ln(rho))`, only for named, tier raise, commission and temper-B). `:362-365` adds furnace levels as flat points (v1: inside the failure divider). `:341-342` temper-B difficulty is `+5` (v1: `5*(grade+1)`). Reattune relief (−10) and half materials are missing (v1 `refinery.gd:174-201, 211-252`). `:474-491` custom fuel omits the pre-crit expectation and wrongly applies `gp_fuel_mult`. **Fix:** port those lines as written in v1.
- **P1-18 — Talisman drawing ignores the rules.** `S/ticker/turn_verbs.rs:349-428`: invented odds `0.55 + (than_hon − diff)*0.008`; no `min_level`, pattern, material or `phu_luc` check; no ink discount, crit or XP; `tier = realm`. `pha_canh` (live min level 4, tier 2, 300 LT) can be drawn by anyone. **Fix:** complete `talismans::plan_draw` (yield, `ink_pct`) and call it here.
- **P1-19 — Talisman slots and Phù Bảo sealing are open-ended.** `S/actions/economy_craft.rs:200-255` checks ownership only: no slot limit, kind, or reserved/consigned check. `seal_phu_bao` (`S/actions/refining_talisman.rs:375-519`) checks only realm 2+ and that the player owns any talisman: no ink, material, skill level or odds. **Fix:** port the v1 gates.
- **P1-20 — Seed gate is two rarities too strict.** `S/actions/economy_craft.rs:392` hardcodes `[1,2,3,4,5]`; live `session_actions.json field.seed_rarity_by_realm` is `[3,4,5,6,6]`. The "fixed" `R/crafting/herbs.rs:290-297` looks in `cave_abode.json`, where the key does not exist, and falls back to `[2,3,4,5,6]`. **Fix:** read it from `session_actions` in both places.
- **P1-21 — Plot counts and herb growth are wrong.**
  - v1 plots are `base_plots` (3) + Thổ purity × k + the `field_plots` stat (`V1/character/character_rules.gd:61-73`). The action allows `grade*2` (`economy_craft.rs:381`). The view reads `cave_abode.config.grades`, a missing key, and falls back to `grade` (`S/views/craft_abode.rs:57-63`). `character::rules::field_plots` is used by neither.
  - `S/views/craft_abode.rs:75` multiplies `seasons_left` by 4 although ages are already in seasons.
  - `S/ticker/helpers.rs:127-138` uses an invented growth bonus and caps age at `mature + 16` seasons; v1 has no cap (`V1/crafting/herb_field.gd:205-229`). Climate fit and Capability #12 are also missing.
  - Units clash: starter herb ages are in years in the data but are stored next to a `mature_age` in seasons (`S/worldgen_player.rs:190-193`), so the clan heir's 8-year `hoang_tinh_sam` starts at 8 of 40 seasons instead of 8 of 10 years.
  - **Fix:** keep ages in one unit; use `character::rules::{field_plots, herb_growth}` in action, view and ticker; drop the `*4` and the cap.
- **P1-22 — Alchemy spends and yields differently from v1.** `S/actions/economy_craft.rs:102-191`: ingredients count by `it.value` instead of Formula B; any item whose template is a herb qualifies, including one still planted. Starter herbs exist **both** as plot entries and as items (`S/worldgen_player.rs:191-216`), so they can be brewed and then harvested. No quality grade, crit, yield bonus, Capability #11 or kiln fee. `season_time_used` is clamped to 1.0 but never checked here, so crafts per season are unlimited. **Fix:** complete `alchemy::plan_craft` and call it.
- **P1-23 — The forge list shows things that cannot be forged.** `S/views/craft_abode.rs:337-372` lists combat formation **diagrams** as `"forge"` recipes with a default value of 100. `op_custom_forge` needs artifact bases and `op_named_forge` needs `named_items`. `:331-332` also reads 4 grades where the data has 5. **Fix:** list artifact bases and known named blueprints, quoted by the action's own planner.

### Data reload

- **P1-24 — Reloading data in a running process leaves the economy on the old data.** `Command::LoadGameDataFiles` calls `attach_game_data` (`S/host_commands.rs:308-316`, `S/host.rs:158-180`), which rebuilds the Đạo Đồ graph, mastery index and Way catalogue. The economy config and craft fuel rates are process-wide `OnceLock`s filled with `let _ = CACHE.set(...)` (`W/economy/mod.rs:285-286, 331-337`), so every later `set` is ignored. The same type of static holds the configs in `W/provinces/{buildings.rs:51, cave_abode.rs:53-55, great_projects.rs:51-52, map_production.rs:43, mod.rs:51, provinces_season.rs:79, 768}`; `OnceLock` statics cannot be replaced once set. **Fix:** use `RwLock<Option<Arc<_>>>` as `sim-story/src/data_cache.rs:53` does, and reset it in `attach_game_data`; or keep the configs on the host.

## 5. Craft window vs craft action

| Input | Alchemy view | Alchemy action | Refining view | Refining action |
|---|---|---|---|---|
| Skill id | `dan_dao` | `dan_dao` | `luyen_khi` | **`khi_dao`** (always 0) |
| Root purity | `lc.purity()`, with roads | **raw `elements`** | `lc.purity()`, with roads | **raw `elements`** |
| Success stat | sheet with empty context | **0.0** | sheet with empty context | not passed |
| "Known" gate | level **or** `known_recipes` | level only | known diagram/blueprint | skill and realm |
| Fuel | `recipe_fuel_gd` | `fuel_cost` × qty | `compute_fuel` | **flat per tier** |
| Item list | recipes | recipes | **formation diagrams** | artifact bases, named items |

Lines: view `S/views/craft_abode.rs:283-372`; actions `S/actions/economy_craft.rs:31-44, 128-160`, `S/actions/refining.rs:330-350, 405-440`. For alchemy the two agree only when the player has no road purity and no `alchemy_success` line. For refining they do not describe the same items. The talisman view (`craft_abode.rs:392-480`) shows no odds or ink cost and reads `"tier"`, which does not exist (live: `fixed_tier` / `tier_mode`).

## 6. P2 findings

1. `S/actions/dao.rs:268`: mastery bonus points fixed at 0; v1 adds `bonus_mastery_points` (`dao_do_mastery.gd:603-612`).
2. No pill payment for unallocating a mastery (`dao_do_mastery.gd:976-1037`).
3. `choose_start` accepts any node when the graph or data is missing, or the allowed list is empty (`S/actions/dao.rs:31-68`).
4. Đạo actions have no pending-event guard (C02 H6).
5. `R/items/slots.rs:106-107` reads `"extra_slots"`; the live key is `"slots"`. The fallback currently gives the same value.
6. Shared minor Way effects can be bought twice. v1 refuses or suppresses this (`V1/dao/dao_way.gd:2676+`); `R/dao/way.rs:476-536` does not. Only 2 of 3,007 minor effects are shared in live data: *Stand Fast* (`nghich`, `tho`) and *Water Takes the Shape* (`thoi`, `thuy`). The rival check in `S/actions/dao.rs:554-572` is sufficient today: all 524 declared rivals are symmetric `way:node` references.
7. `equipped` order: v2 reads a map in slot order, v1 uses equip order, so which extra piece loses control differs.
8. Stale fallbacks: `ladder.rs:10-12` (260000/88000, live 276000/65821), `slots.rs:121-172`, `cong_phap.rs:138-162`, `refinery.rs:615, 627`.
9. `R/character/beasts.rs:176-180` reads `dormancy_grace_seasons`; the live key is `dormant_grace_seasons` (both 8 today).
10. `R/dao/allocator.rs:64-88` hardcodes `kind_scores`, focus, jitter and op cap instead of reading `world_generation.json npc_builds` (equal today).
11. `R/crafting/formations.rs:266-281` clamps standing arrays to level 5 (see the note in section 2). P1 once `plan_build` is wired.
12. `R/crafting/formations.rs:82-118`: upkeep lacks the `tu_linh_dai_tran` cut.
13. `R/crafting/talismans.rs:307`: `plan_draw` uses yield 1, ink bonus 0, output qty 1.
14. `R/crafting/refinery.rs:243-253` rounds up twice; grade arrays have 4 entries, live data has 5.
15. `S/ticker/helpers.rs:88` passes `land_match` 1.0; `:97` invents a ×1.15 talisman; `:120-122` invents đan độc, tâm ma and vitality recovery (C02 C2, C3 not fixed).
16. `op_reattune_masterwork_art` (`refining_talisman.rs:140-174`) is free and writes a field nothing reads.
17. `op_learn_scroll` (`refining_talisman.rs:212-253`) does not consume the scroll or refuse duplicates.
18. `op_harvest_and_replant` legacy branch (`abode_beasts.rs:744-782`) replants for free.
19. `op_apply_plant_plan` (`abode_beasts.rs:606-625`) validates against `combat_items`, not recipes, then stores the id only; v1 executes the advisor's steps (`game_session.gd:7136-7159`).
20. `is_phu_bao` still falls back to `key.contains("phu_bao")` in the talisman view.
21. Craft rolls use `<=` / `>` on `randf()*100` where v1 uses strict `<`.
22. Two caches are keyed on collection **lengths**, so a data swap that changes only values keeps serving old constants: `COMBAT_ENV_CACHE` (`S/views/fight_compile.rs:63-79`) and `BUILD_GEN_CACHE` (`W/build_gen/generator.rs:18-43`, allocator config and trait effects). Use a content hash, or clear both in `attach_game_data`.

## 7. Cache safety

| Cache | Verdict |
|---|---|
| `CachedAllocMeta` (`R/dao/allocator.rs:212-231`) | **Safe.** The `OnceLock` sits inside each `DaoDoGraph` and is built from that graph. A reload builds a new graph with an empty cell; clones share the same graph's `Arc`. |
| Host graph, mastery index, Way catalogue (`S/host.rs:158-171`) | Rebuilt or cleared on attach. One gap: if `from_map` fails, the old graph stays with the new data (`:160-164`). |
| `BUILD_GEN_CACHE` (allocator config, traits) | **Not safe** for value-only swaps: P2 item 22. |
| `COMBAT_ENV_CACHE` | **Not safe** for value-only swaps: P2 item 22. |
| `sim-world` config `OnceLock`s | **Not safe** for any swap: P1-24. |

## 8. Leads not traced to the end (no severity)

- `breakthrough_talisman_bonus` (`R/cultivation/rules.rs:240-253`) reads `crafting_talismans.config["talismans"]`, which looks absent; the 0.05 fallback equals today's live value.
- Capability #17's `max_combat_companions: 1` was not found enforced; its `bonus_slots` −1 is applied (`stat_sheet_phases.rs:326-332`).
- Capabilities #22/#23 and the great-project pavilion bonus were not found in the breakthrough path.
- `S/ticker/helpers.rs:123`: closed-door ageing ×0.85 was not compared with v1.
- `elevate_grade` stops at 3; v1 uses `grade_cap(tier, skill, rarity, chance)` (`refinery.gd:2670-2675`).
- Glimpse source labels are assigned by index (`S/views/dao.rs:491-496`).
- `CaveAbode.eff_level` clamp not checked.

## 9. Read and found clean

`R/cultivation/{cong_phap (from_game_data), rules, ladder, edges}.rs`; `R/character/{linh_can, traits}.rs`; `R/dao/{mastery, tree, tree_ops, side_tree}.rs`; `R/crafting/herbs.rs` Formula B; `R/crafting/talismans.rs` odds and ink formulas; beast loyalty and shares in `fight_companions.rs`.

## 10. Suggested fix order

1. Shared player sheet (P1-07), then P0-01 and P1-15, which both depend on it.
2. Breakthrough: P0-02, P0-03, P1-08.
3. Technique layers (P0-09) and variants (P1-01 to P1-03).
4. Crafting: complete the `plan_*` functions, then make actions **and** views call them (P0-04 to P0-08, P1-13 to P1-23).
5. Add tests that go through the **action**, not the rule function. Most of these gaps pass today's rule-level tests.
