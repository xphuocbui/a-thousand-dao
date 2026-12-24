# H03 Read-Only Regression Audit — `sim-rules` Core, Dao Do v5, 301-Way, Side-Trees, Traits & Crafting

**Auditor:** Regression Hunter H03 (read-only)  
**Scope:** `v2/crates/sim-rules/**`, `v2/crates/sim-session/src/actions/{dao,refining,economy,abode_beasts,turn_cult}.rs`, `v2/crates/sim-session/src/views/{dao,craft_abode,fight_compile}.rs`  
**Oracle:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\` (read-only) + live `assets/data/*.json`  
**Summary:** **12 P0**, **14 P1**, **6 P2** verified regressions & wiring gaps (zero edits made to codebase or oracle).

---

## P0 — Critical Regressions & Bypasses

### H03-P0-01 — `apply_mastery` / `unallocate_mastery` bypass all `MasteryIndex` validation and fees
- **Severity:** P0
- **Location:** [dao.rs:197-247](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/dao.rs:197)
- **Oracle:** [dao_do_mastery.gd:665-720](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/dao_do/dao_do_mastery.gd:665), [dao_do_mastery.gd:976](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/dao_do/dao_do_mastery.gd:976)
- **Proof:** `apply_mastery` only checks `!mastery_id.trim().is_empty()` and `mi.options_by_id.contains_key(...)`. It never calls `MasteryIndex::can_allocate` or `plan_allocate_batch` (even though both are implemented in [mastery.rs](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/dao/mastery.rs)). Players can allocate unlimited masteries past `budget_by_realm`, pick locked or keystone clusters, mismatch groups, duplicate the same `mastery_id` globally, and overwrite/reallocate for `0 LT`. `unallocate_mastery` never calls `MasteryIndex::can_unallocate`, ignoring `allow_reallocate` and `reallocate_cost_lt_by_realm`.
- **Fix:** Route `apply_mastery` through `MasteryIndex::plan_allocate_batch` using `mastery::points_total(peak_realm, bonus, gd)`, burn `reallocate_fee_lt` via `ctx.db.ledger.burn` before mutation, and route `unallocate_mastery` through `MasteryIndex::can_unallocate`, burning the returned LT fee (or consuming `tay_mach_dan` if pill respec is added).

### H03-P0-02 — Dao Do `road_grants` and `road_purity_reversals` are computed and discarded
- **Severity:** P0
- **Location:** [dao.rs:101-106](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/dao.rs:101), [dao.rs:162-183](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/dao.rs:162)
- **Oracle:** [dao_do_tree.gd:1203-1219](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/dao_do/dao_do_tree.gd:1203)
- **Proof:** Workspace-wide search confirms `plan.road_grants` and `plan.road_purity_reversals` (produced by [tree_ops.rs:123-134](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/dao/tree_ops.rs:123) and [tree_ops.rs:256-323](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/dao/tree_ops.rs:256)) are never read anywhere in `sim-session`. Allocating any of the 751 road-purity grant nodes grants `0` purity; respecing never subtracts road purity or calls `recompute_derived`.
- **Fix:** In `allocate_plan`, accumulate `plan.road_grants` into `person.linh_can["road"]` (updating `root` inside the loop so subsequent Chaos-gate checks see live purity) and call `RootState::recompute_derived`. In `respec_subtree`, subtract `plan.road_purity_reversals`, erase keys `< 1e-6`, and call `recompute_derived`.

### H03-P0-03 — `side_tree_unallocate` never decrements `__free_spent__` (leaks free Technique Mastery points)
- **Severity:** P0
- **Location:** [dao.rs:297-349](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/dao.rs:297)
- **Oracle:** [side_tree.gd:746-761](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/dao_do/side_tree.gd:746)
- **Proof:** When `plan.refunds_shared == false`, `side_tree_unallocate` decrements or removes `plan.node_id` in `all_ranks` but leaves `META_FREE_SPENT` (`"__free_spent__"`) untouched, permanently stranding the free Technique Mastery allowance. It also never removes empty `tree_id` maps from `side_tree_ranks`.
- **Fix:** When `!plan.refunds_shared`, decrement `META_FREE_SPENT` by `1` (erasing the key if it drops to `0`), and if no non-`__` node keys remain with rank `> 0`, `shift_remove(&plan.tree_id)` from `all_ranks`.

### H03-P0-04 — `avatar_way_id` hardcoded to `None`; `way_apply` skips `max_ways` / glimpse guards
- **Severity:** P0
- **Location:** [dao.rs:387-473](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/dao.rs:387), [dao.rs:691](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/dao.rs:691), [fight_compile.rs:177](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs:177)
- **Oracle:** [dao_way.gd:1415-1435](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/dao/dao_way.gd:1415)
- **Proof:** `avatar_way_id` is hardcoded to `None` in both `actions/dao.rs` and `views/fight_compile.rs` (and never persisted on unlock). Thus *The Avatar Walks* 5th Way never receives `AVATAR_STAT_SCALE` (`0.5`), the `avatar` glimpse slot check never detects a bound 5th Way, and `way_preview_respec`'s `avatar_fifth_way_bound` check misses `avatar_way_id`. `way_apply` also appends `way_id` to `ways_unlocked` without re-checking `state.ways_unlocked.len() < max_ways(cat, &state)` or `slot_key` validity.
- **Fix:** Persist `avatar_way_id` on `person.extras` (or a dedicated field on `PersonRecord`) when consuming the `"avatar"` glimpse slot in `way_apply`, load it in both `way_state_from_person` and `fight_compile.rs`, and reject `way_apply` unlocks when `ways_unlocked.len() >= max_ways(cat, &state)`.

### H03-P0-05 — Capabilities #2, #13, and #17 are 100% dead in live `StatSheet` builds
- **Severity:** P0
- **Location:** [stat_sheet_phases.rs:266-305](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/character/stat_sheet_phases.rs:266), [stat_sheet.rs:162-166](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/character/stat_sheet.rs:162)
- **Oracle:** [stat_sheet.gd:1132-1155](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/character/stat_sheet.gd:1132); [dao_do_capabilities.json](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/dao_do_capabilities.json) (`#2 than_thuc_pct: 20`, `#13 talisman_keep_pct: 30`, `#17 bonus_slots: -1`)
- **Proof:** `apply_phase6_social_and_halls` gates Caps #2, #13, and #17 on `ctx.cap2_than_thuc_pct != 0.0`, `ctx.cap13_talisman_keep_pct != 0.0`, and `ctx.cap17_bonus_slots != 0.0`. Workspace-wide search shows zero call sites ever assign any of those fields, so all three remain `0.0` everywhere.
- **Fix:** When the corresponding `ctx.cap*` override is `0.0`, fall back to `crate::dao::capability_param_f64(gd, cap_id, key, default)` (`2 -> "than_thuc_pct" / 20.0`, `13 -> "talisman_keep_pct" / 30.0`, `17 -> "bonus_slots" / -1.0`), matching v1.

### H03-P0-06 — `CongPhapConfig` has no `GameData` loader and uses stale defaults (2x slower cultivation)
- **Severity:** P0
- **Location:** [cong_phap.rs:53-77](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/cultivation/cong_phap.rs:53), [stat_sheet_phases.rs:160](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/character/stat_sheet_phases.rs:160), [helpers.rs:83](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/ticker/helpers.rs:83)
- **Oracle:** [cong_phap.gd:324-439](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/cultivation/cong_phap.gd:324); [items_cong_phap.json](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/items_cong_phap.json)
- **Proof:** Every caller uses `CongPhapConfig::default()`, which diverges from live `items_cong_phap.json` on **15 fields**:
  - `tech_norm`: `1.0` vs live `2` (**2x slower cultivation speed globally**)
  - `strength_comp_mean`: `50.0` vs `45`; `strength_comp_divisor`: `100.0` vs `200` (2x too steep)
  - `bonus_layer_floor`: `0.5` vs `0.3`; `body_factor_cap`: `2.0` vs `1.5`; `power_layer_floor`: `0.5` vs `0.6`
  - `second_main_mult`: `0.3` vs `0.5`; `harmony_overcoming`: `0.8` vs `0.6`
  - `tier_power_mult`: `[1,1.25,1.6,2,2.5]` vs `[1,1.3,1.7,2.2]` (4 tiers)
  - `tier_speed_mult`: `[1,1.25,1.5,1.85,2.25]` vs `[1,1.15,1.3,1.45]`
  - `tier_max_realm`: `[0,1,2,3,4]` vs `[1,2,3,4]` (**shifted by 1 realm**)
  - `layer_speed_penalty`: `0.08` vs `0.06`; `layer_speed_floor`: `0.4` vs `0.7`; `beyond_realm_mult`: `0.5` vs `0.25` (2x too fast)
  - `count_gain`: `[1,1.2,1.4,1.6,1.8]` vs `[1,1.22,1.33,1.41,1.46]`; `count_gain_qr_5`: `1.0` vs `1.27`
- **Fix:** Implement `CongPhapConfig::from_game_data(gd: &GameData)` reading `gd.items_cong_phap` (tiers + config) and call it in `stat_sheet_phases.rs:160`, `ticker/helpers.rs:83`, and all `cultivation_rate` callers when `ctx.cong_phap_config` is `None`.

### H03-P0-07 — `EquipConfig` has no `GameData` loader; defaults break extra slots by -2 and 57x sense step
- **Severity:** P0
- **Location:** [slots.rs:36-85](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/items/slots.rs:36), [stat_sheet_phases.rs:398](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/character/stat_sheet_phases.rs:398), [fight_compile.rs:293](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs:293)
- **Oracle:** [items_artifacts.json](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/items_artifacts.json) (`equip`)
- **Proof:** `EquipConfig::default()` is used everywhere and mismatches live `items_artifacts.json['equip']`:
  - `extra_slots_by_realm`: `[0,1,2,3,4]` vs live `[2,3,4,5,6]` (**-2 extra slots at every realm**)
  - `artifact_slot_sense_step`: `100.0` vs live `1.75` (**57x too large**, blocking sense-granted slots)
  - `slot_roles["armour"]`: `["defense","armour","guard"]` vs live `["body_gear"]`
  - `base_roles`: empty `OrdMap::new()` vs live `items_artifacts.bases[].roles`
- **Fix:** Implement `EquipConfig::from_game_data(gd)` reading `gd.items_artifacts` (`equip` + `bases[].roles` + `sense_ref_talent` / `ds_ref_by_realm`) and use it whenever `ctx.equip_config` is `None` and in `fight_compile.rs:293`.

### H03-P0-08 — Hardcoded breakthrough odds diverge up to >2x from live JSON, and perks are wrongly soft-kneed
- **Severity:** P0
- **Location:** [rules.rs:17-19](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/cultivation/rules.rs:17), [rules.rs:157-164](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/cultivation/rules.rs:157), [rules.rs:206-210](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/cultivation/rules.rs:206), [rules.rs:246-265](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/cultivation/rules.rs:246)
- **Oracle:** [cultivation_rules.gd:219-227](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/cultivation/cultivation_rules.gd:219), [cultivation_rules.gd:399-435](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/cultivation/cultivation_rules.gd:399); [cultivation_realms.json](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/cultivation_realms.json)
- **Proof:**
  1. Hardcoded arrays ignore `gd` completely:
     - `DEFAULT_PILL_CHANCES`: `[0.04, 0.032, 0.026, 0.0225]` vs live `[0.04, 0.045, 0.02, 0.0225]`
     - `DEFAULT_GATE_FACTORS`: `[1.0, 0.7, 0.4, 0.2]` vs live `[1.0, 1.0, 0.32, 0.2]`
     - `DEFAULT_BASE_CHANCES`: `[0.004, 0.0037, 0.0033, 0.003]` vs live `[0.004, 0.0037, 0.0037, 0.003]`
     - Net pill base odds: **Trúc Cơ→Kết Đan** `0.032*0.7 = 2.24%` vs live `0.045*1.0 = 4.5%` (**−50.2%**); **Kết Đan→Nguyên Anh** `0.026*0.4 = 1.04%` vs live `0.02*0.32 = 0.64%` (**+62.5%**).
  2. `breakthrough_extras_breakdown` folds `sheet.perk_breakthrough()` into `other_pp` (`rules.rs:206`), pushing destiny perks and the protagonist bonus through `soft_knee_extras_pp` instead of adding `perk_breakthrough()` uncurved after the soft knee (`cultivation_rules.gd:423-428`).
- **Fix:** Expose `climb_total`, `climb_growth`, `bottleneck_bar`, and `entry_requirement.{base_chance,pill_chance,gate_factor}` on `sim_data::RealmDef` (or read from `cultivation_realms_meta`) and consume them in `rules.rs`. Remove `sheet.perk_breakthrough()` from `other_pp` and add `sheet.perk_breakthrough() / 100.0` directly in `breakthrough_chance` after the `q_extras_soft_knee` step (before `heavenly_suppression` & clamp).

### H03-P0-09 — `ladder.rs` hardcodes `climb_total` and reads nonexistent `raw_realms_meta` for `bar_cost` (+33.7%)
- **Severity:** P0
- **Location:** [ladder.rs:10-12](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/cultivation/ladder.rs:10), [ladder.rs:146-157](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/cultivation/ladder.rs:146), [ladder.rs:248-266](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/cultivation/ladder.rs:248)
- **Oracle:** [ladder.gd:85-106](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/cultivation/ladder.gd:85); [cultivation_realms.json](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/cultivation_realms.json)
- **Proof:** `raw_realms_meta` appears nowhere else in `v2/crates/` (verified by search; [ingest_domain.rs:154-163](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-data/src/ingest_domain.rs:154) drops the `"realms"` key when building `cultivation_realms_meta`). Thus `bar_cost` always returns `DEFAULT_BAR_COSTS[3] = 88,000` vs live `65,821` (**+33.7%**), and `realm_climb_total` always returns `260,000` vs live `276,000` for Nguyên Anh (`realm_idx == 3`).
- **Fix:** Store `climb_total`, `climb_growth`, `bottleneck_bar`, `than_thuc_mult`, `khi_huyet_mult`, and `entry_requirement` on `RealmDef` in `sim-data` and read them in `ladder.rs` (keeping `DEFAULT_*` strictly as empty-`GameData` fallbacks).

### H03-P0-10 — `actions/refining.rs` bypasses `refinery.rs` and guarantees 100% `custom_forge` success
- **Severity:** P0
- **Location:** [refining.rs:232-392](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/refining.rs:232), [refining.rs:395-415](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/refining.rs:395), [refining.rs:461-515](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/refining.rs:461)
- **Oracle:** [refinery.gd:365-585](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/crafting/refinery.gd:365); [crafting_refining.json](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/crafting_refining.json) (`min_success: 5.0`, `max_success: 95.0`, `difficulty: [40,60,75,85,90]`)
- **Proof:** Only `quote_gp_kiln_strict` is imported from `sim_rules::crafting::refinery`. In `op_custom_forge`:
  - `min_success` (`5.0`) and `max_success` (`95.0`) are percentage points, yet `odds` is on a `0..1` scale: `.clamp(5.0, 95.0)` yields `odds >= 5.0`, so `ctx.rng.randf() > odds` is **always false (100% forge success)**.
  - `rc.get("difficulty").and_then(as_f64)` always returns `None` (it is a JSON array), silently falling back to `45.0`.
  - `fuel_base = 40 * tier` ignores `base_value`, `tier_value_scales`, purity/furnace `fuel_cut`, and `V_req` / material potency `rho`; `consume_owned_materials` destroys any owned item ID regardless of kind/bound/reserved status.
  - `op_named_forge` and `op_artifact_upgrade` have no success roll, no skill/blueprint/material checks, hardcoded `60*tier` / `100*tier` / `160*tier` costs, `roll_artifact_affixes` rolls only 1 affix ignoring grade/roles/weights, and `temper_affixes` scales values by `1.12` instead of rerolling.
- **Fix:** Replace ad-hoc math in `actions/refining.rs` with `sim_rules::crafting::refinery::{plan_refine, compute_fuel, success_chance, required_v_struct, roll_affixes_gd, tier_value_scales_from_gd, grade_power_mults_from_gd}` (after fixing `refinery.rs` per H03-P1-04), validate material kind/bound/reserved/`V_req`, and compare `rng.randf() * 100.0 < chance_bd.total`.

### H03-P0-11 — `economy.rs` and `abode_beasts.rs` completely bypass `alchemy`, `talismans`, `formations`, and `herbs`
- **Severity:** P0
- **Location:** [economy.rs:344-462](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/economy.rs:344), [economy.rs:514-656](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/economy.rs:514), [abode_beasts.rs:480-522](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/abode_beasts.rs:480), [abode_beasts.rs:545-619](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/abode_beasts.rs:545)
- **Oracle:** [alchemy.gd](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/crafting/alchemy.gd), [talismans.gd](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/crafting/talismans.gd), [formations.gd](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/crafting/formations.gd), [herb_field.gd](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/crafting/herb_field.gd)
- **Proof:** Workspace search confirms `sim_rules::crafting::talismans` and `formations` have **zero** callers outside `sim-rules`; `alchemy` is only called in read-only `views/craft_abode.rs`; `herbs` only calls `value_at` in `turn_cult.rs:17`. Concrete exploits:
  - `handle_craft`: crafts pills/talismans/formations with **zero ingredients required** (only consumes if `ing.usual` happens to match!), ignores skill level, Fire/Water purity, failure divider, kiln fees, breakthrough 0-fuel rule, pill quality, `khi_van` crit, XP, and Cap #11; charges flat `25 * qty` for all non-pills.
  - `handle_tier_raise`: flat `100.0 LT`, 100% success, no materials, no tier cap.
  - `handle_plant_herb` / `op_harvest_and_replant`: `0 LT` seed cost, no plot cap (`field_plots`), no `seed_rarity_by_realm` gate, no climate fit check; `op_harvest_and_replant` silently overwrites immature plots without validating `herb_id`; `handle_harvest_herb` grants `base_value` instead of Formula B `value_at(age)`.
  - `op_formation_build`: burns flat `cost_lt` (no `cost_growth`, materials, `max_level`, `at_home`/Cap #14, or `price_mult`) and pushes strings into `extras["abode_formations"]` array instead of updating `person.formations` level map.
- **Fix:** Route `craft` to `alchemy::plan_craft_gd` / `talismans::plan_draw` / `refinery::plan_refine` (consuming validated ingredients and charging exact `fuel + fee`); route `tier_raise` to `refinery::plan_refine`; route `plant`/`harvest`/`harvest_and_replant` to `herbs::plan_plant_seed_gd` + `field_plots` + `herb_value_gd`; route `formation_build` to `formations::plan_build` writing `person.formations[fid] = target_level`.

### H03-P0-12 — `attempt_breakthrough` drops all Dao/Mastery/Way/Side-Tree mods and never consumes *Phá Cảnh Phù*
- **Severity:** P0
- **Location:** [turn_cult.rs:424-435](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/turn_cult.rs:424)
- **Oracle:** [cultivation_rules.gd:399-435](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/cultivation/cultivation_rules.gd:399)
- **Proof:** `build_with_context` receives `&SheetContext { items: &owned_items, ..SheetContext::default() }`, leaving `dao_do_mods`, `mastery_mods`, `side_tree_tech_mods`, `side_tree_item_mods`, `way_mods`, `held_effects`, `sect_halls`, `beasts`, and `trait_effects` empty/default. In addition, `use_talisman: bool` is passed straight to `breakthrough_chance` (+5pp) without checking ownership or consuming a *Phá Cảnh Phù* item (free unlimited +5pp).
- **Fix:** Populate full `SheetContext` (using the same Dao/Mastery/Side-Tree/Way/hall collector as `fight_compile.rs`, or extract a shared helper), and when `use_talisman` is true, require and consume 1 unreserved `pha_canh` talisman (or enforce `talisman_used` per realm step).

---

## P1 — Major Bugs, Wrong Formulas & Broken Views

### H03-P1-01 — `choose_start` injects a free second start node when `open.len() > 1`
- **Location:** [dao.rs:25-49](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/dao.rs:25)
- **Proof:** When `person.tree_nodes` already has `>= 2` entries, `open.insert(0, start_id)` adds another open node with `0` points spent (and creates two start nodes, breaking `open_dao_marks` accounting in [views/dao.rs:236-240](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/dao.rs:236)). It also never verifies `start_id` is in `g.starts_for(&root, &meta)`.
- **Fix:** Refuse `choose_start` when `open.len() > 1` (require respec first), and validate `g.starts_for(&root, &meta).contains(&start_id)`. Update the test at [dao.rs:765](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/dao.rs:765).

### H03-P1-02 — `views/dao.rs` breaks `DaoPointBudget` conservation, side-tree lookup, glimpse offers, and build deltas
- **Location:** [dao.rs:186-235](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/dao.rs:186), [dao.rs:385-434](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/dao.rs:385)
- **Proof:** (a) `way_spent` counts `1` per non-start node instead of multiplying by `gd.dao_constants.dao_node_cost` (`2`); (b) `side_trees` looks up `gd.dao_do_side_trees.templates.get(tpl_id)` using `tree_id.split(':').nth(1)` (the item/tech instance ID, never the template ID!), so `tpl` is always `None` and `nodes` is empty; (c) `build_glimpse_offers` returns the first 3 unlocked ways in catalog order instead of calling `way_glimpse_offers` (and mislabels slot 0 `"sect_signature"`); (d) `compute_build_deltas` sums raw `m.value` ignoring `area_scales`.
- **Fix:** Multiply `non_start` by `sim_rules::dao::way::node_cost(gd)`, resolve templates via `side_tree::resolve_{tech,item}_template_id`, call `way_glimpse_offers` (or display `session.pending_way_glimpse`), and use `g.collect_mods(&open_nodes, &root, gd)` in `compute_build_deltas`.

### H03-P1-03 — `fight_compile.rs` drops Mastery `cluster_amp_pct` and hardcodes `base_than_thuc: 50.0` for side-trees
- **Location:** [fight_compile.rs:238-272](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs:238), [fight_compile.rs:282-305](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs:282)
- **Oracle:** [dao_do_mastery.gd:1146-1193](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/dao_do/dao_do_mastery.gd:1146)
- **Proof:** `collect_tree_and_mastery_mods` manually iterates `opt.mods` instead of calling `mi.collect_mods(...)`, silently dropping all `cluster_amp_pct` bonuses on cluster nodes. `collect_side_tree_mods` runs `controlled_items` with hardcoded `base_than_thuc: 50.0, extra_artifact_slots: 0, single_artifact: false` and `EquipConfig::default()`, misclassifying extra-slot item side-trees as active/dormant.
- **Fix:** Delegate to `mi.collect_mods(g, open_nodes, &active_masteries, root, gd)`, and compute `controlled_items` from a pre-item `StatSheet` (with real `than_thuc`, `artifact_slots`, `single_artifact`, and `EquipConfig::from_game_data(gd)`).

### H03-P1-04 — `crafting/refinery.rs` wrong tier/grade scales, missing `base_fuel_rate_by_tier`, wrong `OP_TEMPER_B` & `OP_CUSTOM`
- **Location:** [refinery.rs:109-110](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/crafting/refinery.rs:109), [refinery.rs:428-464](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/crafting/refinery.rs:428)
- **Oracle:** [refinery.gd:370-585](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/crafting/refinery.gd:370); [items_artifacts.json](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/items_artifacts.json), [crafting_refining.json](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/crafting_refining.json)
- **Proof:**
  - `RefineRequest::default()` hardcodes `tier_value_scales: [1.0, 4.0, 15.0, 60.0, 240.0]` vs live **`[1.0, 8.0, 60.0, 400.0, 3000.0]`** (up to **12.5x** off) and `grade_power_mults: [1.0, 1.3, 1.7, 2.3]` vs live **`[1.0, 1.3, 1.7, 2.2, 3.0]`** (drops grade 4 `cuc`, wrong grade 3).
  - Unbound `OP_CUSTOM` uses scalar `base_fuel_rate = 0.85` ignoring `base_fuel_rate_by_tier = [0.58, 0.58, 0.58, 0.85, 0.85]` (**+46.5%** overcharge T0–T2) and omits `e_mult_pre_crit` / `gp_unbound_raw_bonus`; bound `OP_CUSTOM` omits `e_power_pre_crit`.
  - `OP_TEMPER_B` multiplies by `grade_power_mults[grade]` instead of `grade_power_mults[grade + 1] - grade_power_mults[grade]` (**3.33x** overcharge G0→G1, **2.83x** G2→G3).
  - `OP_TEMPER_A` applies `lock_fuel_mult` even when `req.forge_scarred` is `true` (v1 sets `lock_mult = 1.0`).
  - `OP_REATTUNE_ART` (`reattune_art_*` keys in `crafting_refining.json`) is unimplemented.
- **Fix:** Update defaults to match live JSON (and support 5 grades `[f64; 5]`), read `base_fuel_rate_by_tier[tier]`, compute `delta_pow = g_mult[grade+1] - g_mult[grade]` in `OP_TEMPER_B`, guard `lock_fuel_mult` with `!req.forge_scarred`, add `e_power_pre_crit`/`e_mult_pre_crit`, and add `OP_REATTUNE_ART`.

### H03-P1-05 — `crafting/alchemy.rs` miscomputes recipe tier on 15/35 recipes and leaves `plan_craft` incomplete
- **Location:** [alchemy.rs:294-388](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/crafting/alchemy.rs:294), [alchemy.rs:460](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/crafting/alchemy.rs:460)
- **Oracle:** [alchemy.gd:235](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/crafting/alchemy.gd:235), [alchemy.gd:391-415](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/crafting/alchemy.gd:391), [craft_economy.gd:53-58](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/economy/craft_economy.gd:53)
- **Proof:** `convert_recipe_def` computes `tier = (r.min_level + 1) / 2` instead of `CraftEconomy.tier_of(gd, price)` against `items_rarity.pill_band_edges = [20, 150, 1500, 8000, 60000]`. **15 of 35** recipes get wrong tier and fuel fraction (e.g., `dien_tho_dan` `2140`: v1 T4/`0.15` vs v2 T3/`0.10`; `tuyet_lien_giai_doc_dan` `660`: v1 T3/`0.10` vs v2 T2/`0.05`; `tay_mach_dan` `450`: v1 T3/`0.10` vs v2 T2/`0.05`). Additionally `plan_craft` returns empty `consumed_items` without matching/validating herbs, and omits potency quality grading (`quality_grade_thresholds`), `khi_van` crit extra yield, skill XP, and Cap #11 `mutated_pill`.
- **Fix:** Add `tier_from_price(gd, r.price)` reading `gd.items_rarity` `pill_band_edges` in `convert_recipe_def`, and add pure ingredient selection + potency/quality/crit/Cap #11 resolution helpers mirroring `alchemy.gd:155-415`.

### H03-P1-06 — `crafting/herbs.rs` drops multi-element herb tags, disabling seed rarity gating for all 23 multi-element herbs
- **Location:** [herbs.rs:56-58](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/crafting/herbs.rs:56), [herbs.rs:202-246](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/crafting/herbs.rs:202), [defs_items.rs:133](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-data/src/defs_items.rs:133)
- **Oracle:** [herb_field.gd:55-68](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/crafting/herb_field.gd:55); [items_herbs.json](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/items_herbs.json) (23 multi-element herbs)
- **Proof:** `sim_data::HerbDef` only stores single `element: String`, so `herb_defs_from_gd` and `herb_def_from_gd` build `elements` with `len <= 1`. Consequently `is_basic_herb(herb)` (`herb.elements.len() <= 1`) is **always `true`**, bypassing `seed_rarity_by_realm` inside `is_seed_allowed_at_realm` for all 23 multi-element herbs.
- **Fix:** Add `elements: Vec<String>` to `sim_data::HerbDef` parsed from `items_herbs.json` (`elements`, falling back to `[element]`), and copy the full `Vec` in `herb_defs_from_gd` / `herb_def_from_gd`.

### H03-P1-07 — `crafting/talismans.rs::ink_cost` uses linear capped discount instead of asymptotic curve and ignores `yield_base`
- **Location:** [talismans.rs:157-177](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/crafting/talismans.rs:157)
- **Oracle:** [talismans.gd:416-435](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/crafting/talismans.gd:416)
- **Proof:** v2 computes `cut = (thuy * k1 + altar * k2).min(max_ink_cut)` (e.g., at `d_raw = 0.40`, discount = `40%`) instead of v1's asymptotic `max_cut * d_raw / (d_raw + max_cut)` (`22.2%`, nearly **2x over-discount**). It also omits `* yield_base` and `talisman_ink_pct` (negative inside `d_raw`, positive as `penalty_mult`).
- **Fix:** Change `ink_cost` signature to accept `yield_base` and `talisman_ink_pct`, compute `d_raw`, `discount = max_cut * d_raw / (d_raw + max_cut)`, `penalty_mult = 1.0 + max(0.0, talisman_ink_pct / 100.0)`, and `ceil_pos(unit_value * yield_base * frac * (1.0 - discount) * penalty_mult)`.

### H03-P1-08 — Formation `max_level`, `cap_lv` clamping, and Great Project upkeep cut missing
- **Location:** [formations.rs:82-117](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/crafting/formations.rs:82), [formations.rs:205](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/crafting/formations.rs:205), [stat_sheet_phases.rs:224-255](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/character/stat_sheet_phases.rs:224)
- **Oracle:** [formations.gd:149-168](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/crafting/formations.gd:149), [formations.gd:265](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/crafting/formations.gd:265)
- **Proof:** `plan_build` calls `max_level(...)` instead of `formation_max_level_gd(...)` (ignoring `f.max_level: 5`); `upkeep` lacks `tu_linh_dai_tran` Layer-1 `tu_linh` upkeep multiplier; `apply_phase3_formations` does not clamp `lv` to `tran_phap_skill + 1 + cap15_extra_levels` or `CaveAbode.eff_level`.
- **Fix:** Use `formation_max_level_gd` in `plan_build` (unless standing arrays intentionally ignore `max_level`, in which case remove the misleading helper), add optional GP upkeep mult to `upkeep`, and clamp `lv` by `cap_lv` (with Cap #15 `extra_levels`) in `apply_phase3_formations`.

### H03-P1-09 — `character/beasts.rs` reads wrong JSON keys and uses wrong loyalty / mount / slot formulas
- **Location:** [beasts.rs:71-76](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/character/beasts.rs:71), [beasts.rs:138-149](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/character/beasts.rs:138), [beasts.rs:293-305](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/character/beasts.rs:293)
- **Oracle:** [companion_rules.gd:185-190](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/character/companion_rules.gd:185), [beast_keeper.gd:1338](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/character/beast_keeper.gd:1338); [creatures_linh_thu.json](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/creatures_linh_thu.json), [creatures_linh_trung.json](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/creatures_linh_trung.json)
- **Proof:**
  - `loyalty_min_for` reads nonexistent `"loyalty_min_base"` / `"loyalty_min_per_gap"` (`30 + 15*gap`) instead of nested `loyalty.min_deploy` (`30`) and flat `loyalty.min_deploy_cross_realm` (`60` for any `beast.realm_index > owner_realm`).
  - `mount_bonus_by_realm` reads nonexistent `"mount_travel_speed_pct_by_realm"` and falls back to `[10, 20, 35, 50, 70]` vs live `mount_travel_speed_pct: [15, 25, 35, 45, 55]` (4 of 5 realms wrong!).
  - `slot_cap` reads `"base_slots"` (live: `"max_beasts_base"`) and ignores `than_hon_per_extra_beast: 40` and Cap #16 `extra_beasts: 2`; `colony_slot_cap` reads `"base_colony_slots"` (live: `"colony_slots_base"`) and ignores `colony_slots_per_skill_levels: 3` and Cap #16 `extra_colony_slots: 1`.
- **Fix:** Fix all JSON key paths and nested lookups, switch `loyalty_min_for` to flat cross-realm `min_deploy_cross_realm`, update mount fallback to `[15,25,35,45,55]`, and wire `than_hon`, `ngu_thu` skill level, and Cap #16 params into slot caps.

### H03-P1-10 — `character/linh_can.rs` diverges on `average_purity` and inverts `element_area_scale` inheritance
- **Location:** [linh_can.rs:172-179](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/character/linh_can.rs:172), [linh_can.rs:372-395](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/character/linh_can.rs:372)
- **Oracle:** [linh_can.gd:455-463](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/character/linh_can.gd:455), [dao_do_tree.gd:483-510](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/dao_do/dao_do_tree.gd:483)
- **Proof:** (a) `average_purity` sums `lc.purity(id)` for unowned IDs instead of returning `0.0` when `!self.has(id)`. (b) `element_area_scale` checks `variant_parents(gd, el)` (parent inheritance: gives `var:bang` owned scale if `thuy` is owned), which is the opposite of v1 `dao_do_tree.gd:483-510` and `dao/tree.rs:675-690` (where base `el:<e>` inherits from owned child variants, and `var:<v>` requires owning `v` itself).
- **Fix:** Return `0.0` in `average_purity` if any `id` is `!self.has(id)`, and unify `linh_can::area_scales` with `dao::tree::element_scale` (base element inherits from child variants via `VariantMeta::element_children`; variant area checks `lc.variants.contains_key` only).

### H03-P1-11 — `build_signals_from_person` strips 301-Way dynamic glimpse affinity down to roots only
- **Location:** [dao.rs:697-704](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/dao.rs:697)
- **Oracle:** [dao_way.gd](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/dao/dao_way.gd) + [way_tables.rs:102-270](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/dao/way_tables.rs:102)
- **Proof:** `build_signals_from_person` only populates `sig.elems` from `root.elements` / `root.variants`. The tables `item_base_signal`, `mastery_group_signal`, and `art_tag_category` in `way_tables.rs` are never fed into `BuildSignals`.
- **Fix:** Populate `sig.stats`, `sig.scopes`, `sig.categories`, and `sig.tags` from equipped items (`item_base_signal`), active Cluster Masteries (`mastery_group_signal`), and slotted arts/techniques (`art_tag_category`).

### H03-P1-12 — `op_set_talisman_guard` does not check item ownership
- **Location:** [refining.rs:692-718](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/refining.rs:692)
- **Proof:** `ctx.db.items.get_mut(iid)` updates `default_guard` without verifying `it.owner_id.as_deref() == Some(pid_str)`.
- **Fix:** Require ownership via `require_owned_item(ctx, pid, item_opt, false)` (or check `owner_id == p_str`) before mutating `default_guard`.

### H03-P1-13 — `cultivation/edges.rs::npc_edge_score` includes road purity and counts unknown perk IDs
- **Location:** [edges.rs:109](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/cultivation/edges.rs:109), [edges.rs:159-169](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/cultivation/edges.rs:159)
- **Oracle:** [progression_edges.gd:104-124](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/cultivation/progression_edges.gd:104)
- **Proof:** Line 109 sums `lc.purity(el)` (includes Dao Do road purity) instead of innate `elements[el]`. Line 165 adds `blessing_w` for any JSON string in `person.perks` without verifying the perk exists in `character_edges.perks`.
- **Fix:** Use `lc.elements.values().copied().sum::<f64>()` and filter `person.perks` to IDs present in `perks_list`.

### H03-P1-14 — `views/craft_abode.rs` preview formulas use wrong defaults and plot count
- **Location:** [craft_abode.rs:57](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/craft_abode.rs:57), [craft_abode.rs:320-328](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/craft_abode.rs:320), [craft_abode.rs:402](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/craft_abode.rs:402)
- **Proof:** `plot_count = (grade.max(0) as usize).min(8)` ignores `character::rules::field_plots` (and imposes a removed cap of 8); `build_refining_detail` passes `RefineRequest::default()` (wrong `base_value: 100.0`, wrong `tier_value_scales`, wrong `grade_power_mults`) to `compute_fuel`; `build_talisman_detail` checks `key.contains("phu_bao")` instead of category/flag.
- **Fix:** Compute `plot_count` via `character::rules::field_plots`, populate `RefineRequest` from `gd.items_artifacts` (`tier_value_scales_from_gd`, `grade_power_mults_from_gd`, actual diagram base value/grade), and match `phu_bao` via template category/use field.

---

## P2 — Minor Divergences & Hardcoded Defaults

- **H03-P2-01** — [rules.rs:206-218](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/character/rules.rs:206): `realm_mult` ignores `gd` (`let _ = gd;`). Hardcoded `[1,3,10,30,100]` / `[1,4,15,50,150]` currently match live JSON, but break data overrides. Read from `RealmDef`.
- **H03-P2-02** — [rules.rs:265](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/cultivation/rules.rs:265): `talisman_bonus` hardcoded `0.05` instead of reading `pha_canh.utility_spec.tau` from `crafting_talismans.json` (currently `0.05`).
- **H03-P2-03** — [stat_sheet_phases.rs:206-222](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/character/stat_sheet_phases.rs:206), [stat_sheet_phases.rs:497-516](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/character/stat_sheet_phases.rs:497): `ctx.held_effects` flattens Dao Do, Mastery, and Way effects together and tags all emitted lines/sheet_from lines `ModKind::Tree` (v1 preserves `KIND_WAY` for Way effects). Matters if any Way effect grants `breakthrough_chance`.
- **H03-P2-04** — [allocator.rs:84-90](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/dao/allocator.rs:84): `op_cap`, `kind_scores`, `focus_weight`, `score_jitter` hardcoded to live `world_generation.json:npc_builds` values (`2000`, `[1,1,1,4,1.5]`, `2.0`, `0.5`) instead of loading from `gd`.
- **H03-P2-05** — [alchemy.rs:212-235](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/crafting/alchemy.rs:212): `quote_attempt` refuses when `kiln.active && gp_fee > 0 && purse < fuel + gp_fee`, whereas v1 [alchemy.gd:268](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/crafting/alchemy.gd:268) falls back to regular non-kiln fuel. Confirm whether strict refusal is intentional for alchemy (matching refinery commit `64b8fa496`).
- **H03-P2-06** — [refinery.rs:197](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/crafting/refinery.rs:197): `required_v_struct` returns `base_v as i64` for `OP_CUSTOM` while other ops use `ceil_pos`. Also [stat_sheet.rs:287-334](/C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/character/stat_sheet.rs:287) numeric mode skips the `breakthrough_chance` split (matches v1, noted as a footgun if called outside combat).

---

## Verified Clean / Matches v1
- `character/rules.rs:142-155` — `dan_doc_decay` `Alchemist's Heart` `0.5` mult matches [character_rules.gd:88-95](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/character/character_rules.gd:88).
- `character/traits.rs` — 1-based -> 0-based `talent.tier` conversion and `own_top_element` tie-break order (`BASE_ELEMENT_ORDER`) match [npc_traits.gd:13](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/character/npc_traits.gd:13) and `npc_traits.gd:2189,2386`.
- `dao/tree.rs` — v5 anchor constants (`8066/8933/70/25/751`, SHA-256), `element_scale` variant-child inheritance, `Sun That Never Sets` Cap #20 suppression, and `16 <-> 17` conflict match v1.
- `dao/tree_ops.rs` — concave respec LT curve, `subtree_respec_pill_cost`, and `pay_with_pill` waiving `mastery_cost_lt` match [dao_do_tree.gd:948-979](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/dao_do/dao_do_tree.gd:948) and [dao_do_tree.gd:1148-1166](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/dao_do/dao_do_tree.gd:1148).
- `dao/mastery.rs` — `cluster_amp_pct` math (`m.value * area_scale * amp_factor`) matches [dao_do_mastery.gd:1146-1193](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/dao_do/dao_do_mastery.gd:1146).
- `dao/side_tree.rs` — `__free_spent__` accounting, `shared_points_spent_in`, and idempotent `refund_item_tree` (including escrow preservation) match [side_tree.gd](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/dao_do/side_tree.gd).
- `dao/way.rs` — `way_respec_mult = 2`, `avatar_fifth_way_bound` guard, `dao_node_cost`, and connectivity BFS match [dao_way.gd](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/dao/dao_way.gd).
- `items/sets.rs` & `items/stats.rs` — `set_bonus_min_pieces` activation and `ARTIFACT_LOCAL_STATS` filtering match [stat_sheet.gd:1009](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/character/stat_sheet.gd:1009).
- `interaction_rules/mod.rs` — `haggle_prices` exempt handling and strict `buy > sell` no-arbitrage clamp match v1.
- `crafting/talismans.rs:28-59` — `fight_stock_cap`, `p_keep`, and 0-draw `roll_keep` match [talismans.gd:2669-2678](/C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/crafting/talismans.gd:2669).
- `crafting/herbs.rs:64-78` — Formula B `equivalents_at` (`x_k`, `K_y`, `d`, `D_y`) matches live `items_herbs.json`.
