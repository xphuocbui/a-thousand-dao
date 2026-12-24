# H02 Regression Audit — `sim-combat`, `person_to_sim_build`, Tribulation, Live Ratings & `use_item`

**Audit Type:** Read-Only Adversarial Regression Hunt (v2 Rust vs v1 Godot Oracle `C:\Users\xphuo\IdeaProjects\my-game-oracle\`)
**Date:** 2026-12-24
**Scope:**
- `v2/crates/sim-combat/**`
- `v2/crates/sim-session/src/views/fight*.rs`, `lifecycle*.rs`, `mod.rs`, `world.rs`
- `v2/crates/sim-session/src/actions/turn_cult*.rs`, `observer.rs`, `refining.rs`, `world_misc.rs`
- `v2/crates/sim-session/src/god_mode/ops_npc.rs`
- `v2/crates/sim-session/src/ticker/mod.rs`, `gd_bridge.rs`
- `v2/crates/sim-session/src/soak_runner_ratings.rs`
- `v2/crates/sim-world/src/rating_bg_compile/**`
- `v2/crates/sim-rules/src/character/{stat_sheet,stat_sheet_phases,traits,rules}.rs`, `items/{sets,slots,stats}.rs`, `cultivation/{ladder,rules}.rs`

**Verdict:** **FAIL — 13 P0, 12 P1, 6 P2** concrete parity/correctness regressions. Pure `sim-combat` engine internals (`defence.rs`, `defence_shields.rs`, `engine/talismans_pb.rs`, `engine/defeat.rs`, `engine/pulse.rs`, `ranking.rs`, `tribulation.rs` wave loop) are solid, but the v2 glue layers (`fight_compile.rs`, `build_compile.rs`/`build_finalize.rs`, `turn_cult.rs`/`turn_cult_items.rs`, `god_mode/ops_npc.rs`, `ticker/gd_bridge.rs`, `rating_bg_compile/season_batch.rs`) contain severe silent-drop, fake-formula, and wrong-ID bugs that invalidate live combat, tribulation, item use, and ratings.

---

## Executive Summary

| Area | P0 | P1 | P2 | Headline Failure |
|---|---:|---:|---:|---|
| `person_to_sim_build` / `fight_compile.rs` | 5 | 4 | 1 | Drops 44/47 `CHARACTER_MODS` stat keys; swaps L3 offense with gear defense; fabricates `n_body`/`n_qi`; zeros companion damage; ignores diagrams/talismans/Phù Bảo/belt pills |
| `sim-combat/src/compiler/**` | 0 | 3 | 1 | Drops `ward_shield_prep_pts`, `prep_choices`, `unscoped_to_scope`, `chosen_tag`; runs `apply_sets` before `tree_effects` (`disable_full_set`); ignores `lib` art overrides & `art_elements` count |
| Tribulation & Breakthrough (`turn_cult.rs`, `tribulation_rules.rs`, `ops_npc.rs`, `lifecycle.rs`) | 4 | 3 | 1 | Tribulation failure never kills player; `god_mode` `trigger_tribulation` is fake + double-grants free `tree_points`; `tk_id:` missing `setup_hash` + `wave_slots`; no `attempt_ascension`; fake `pha_canh` / missing `breakthrough_chance` context |
| Live Ratings (`rating_bg_compile/**`, `ticker/**`, `soak_runner_ratings.rs`) | 2 | 1 | 1 | Lexicographic vs numeric sort zip assigns ratings to wrong `PersonId`s; live batch caps at 2 synthetic empty-art fighters with 1 probe fight every 4 seasons |
| `use_item` (Pills & Treasures, `turn_cult*.rs`) | 2 | 1 | 2 | Ignores `max_uses` on all treasures; silently destroys 4 unimplemented treasure types; wrong JSON keys on `dao_tea`/`soul_longevity`/`cleanse_tolerance`; `tu_vi` pills bypass `add_tu_vi`; `purity` picks first element instead of weakest |
| **Total** | **13** | **12** | **6** | |

---

## P0 — Critical Regressions / Broken Semantics

### P0-01: `fight_compile.rs` filters `StatSheet` & item affixes against `MOD_KEYS` instead of `CHARACTER_MODS`, silently dropping 44 of 47 combat stats
- **v2:** [fight_compile.rs:387-404](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs#L387-L404), [fight_compile.rs:471-482](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs#L471-L482), [ingest_combat.rs:238](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-data/src/ingest_combat.rs#L238)
- **v1:** [fighter_compiler_fast.gd:127-143](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/fighter_compiler_fast.gd#L127-L143), [fighter_compiler.gd:863-895](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/fighter_compiler.gd#L863-L895)
- **Proof:** `gd.combat_engine.mod_keys` is loaded from `combat_engine.json`'s `MOD_KEYS` (114 internal engine keys like `L1`, `dmg_more`, `crit`), NOT `CHARACTER_MODS.passive ∪ CHARACTER_MODS.static` (47 sheet stat keys). Verified directly against `C:\Users\xphuo\IdeaProjects\my-game-oracle\assets\data\combat_engine.json`:
  - Intersection is only **`['stack_grant', 'status_chance_pct', 'x_soul']`**.
  - **All 44 other stats are dropped**: `attack_pct`, `defense_pct`, `khi_huyet_pct`, `linh_luc_pct`, `ward_efficiency_pct`, `body_shield_pct`, `than_thuc_pct`, `crit_chance_pct`, `crit_damage_pct`, `evade_pct`, `accuracy_pct`, `damage_more`, `resist_pct`, `resist_pen_pct`, `pierce_pct`, `soul_res_pct`, `art_speed_pct`, `art_cost_pct`, `block_rating`, `health_regen_pct`, `linh_luc_regen_pct`, `healing_pct`, `healing_taken_pct`, `leech_health_pct`, `leech_linh_luc_pct`, `companion_power_pct`, `companion_speed_pct`, `escape_pct`, `opening_haste_pct`, `stack_effect_pct`, `stack_duration_pct`, `status_duration_pct`, `status_resist_pct`, `timer_resist_pct`, `ward_bill_pct`, `cast_ward_duration_pct`, `curse_effect_pct`, `basic_coef_add`, `basic_speed_pct`, `art_cost_health_pct`, `linh_luc_on_crit_pct`, `linh_luc_on_hit_pct`, `health_regen_inc_pct`, `linh_luc_regen_inc_pct`.
- **Impact:** Virtually every stat bonus from Dao Do, Cluster Masteries, Side-Trees, Dao Ways, Traits, Formations, Tribulation Buffs, Quest Boons, Ties, and non-named Artifact affixes is wiped out before entering `sim-combat`. Also `fight_compile.rs:475` skips `chunk_combat_kv` for item affixes (`art_cost_pct` > 95).
- **Fix:** Build `combat_keys` from `gd.combat_engine.character_mods["passive"]` keys + `gd.combat_engine.character_mods["static"]` (matching `fighter_compiler_fast.gd:127-143`), cache it alongside `COMBAT_ENV_CACHE`, aggregate scoped non-item lines by `(stat, scope)` in deterministic sorted order, and emit item affixes through `chunk_combat_kv`. Remove the bogus pre-population of `ward.we` (see P0-02) and `body.shield` (see P1-03) so `apply_static_lines` in `build_compile.rs` does not double-count `ward_efficiency_pct` / `body_shield_pct` once those keys flow through.

### P0-02: `fight_compile.rs` corrupts offense `L3`, `ward.layers`, `ward.we`, `body.layers`, and `stage_mult`
- **v2:** [fight_compile.rs:344-354](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs#L344-L354), [fight_compile.rs:511-559](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs#L511-L559), [fight_compile.rs:584-594](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs#L584-L594)
- **v1:** [fighter_compiler_fast.gd:336](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/fighter_compiler_fast.gd#L336), [fighter_compiler_fast.gd:539-578](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/fighter_compiler_fast.gd#L539-L578), [build_file_compiler.gd:1410-1450](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/build_file_compiler.gd#L1410-L1450)
- **Proof:** Five simultaneous math bugs against `combat_rules.json` / `fighter_compiler_fast.gd`:
  1. `layers[2]` (offense **L3**) is set to `100.0 * fg("layer_gear_scale", 0.47) * (a_w + a_b)` using **defense** instead of `100.0 * atk / (power_base * sqrt(stage_mult))` (`it.attack` is never read at all!).
  2. `ward.layers` is **never emitted** (`ward.layers[1]` should be `100.0 * layer_gear_scale * a_w`; v2 wrongly wrote that into offense `layers[2]` and let `finalize_profile` use default `[40, 40, 20, 10]`).
  3. `ward.we` is set to `sheet.total("ward_efficiency_pct")` (dropping `ws_base`! In v1, both `ws_base` and `we` start at `100 * ward_gear_scale * a_w`, and `defense_pct`/`ward_efficiency_pct` add via `apply_static_lines`).
  4. `body.layers` puts `100.0 * layer_gear_scale * a_b` at index `0` instead of index `1` (`[0.0, 100.0 * layer_gear_scale * a_b, 0.0, 0.0]`).
  5. `stage_mult_from_gd` computes linear `1.0 + stage * step` (fallback `0.12`) instead of `pow(1.0 + step, stage)` (`stage_power_step = 0.37` in `cultivation_realms.json` -> at stage 3, v1 is `2.571353`, v2 is `2.11`).
- **Fix:** Reuse `sim_rules::cultivation::ladder::stage_mult(gd, person.stage)`. Compute `atk` from controlled artifacts (`CombatPower::artifact_numbers` parity), set `layers[2] = 100.0 * atk / (power_base * sqrt(stage_mult))`, set `ward.layers` from `typ_val.ward.layers` with `ward.layers[1] = 100.0 * layer_gear_scale * a_w`, set `ward.ws_base = ws` and `ward.we = ws` (letting `apply_static_lines` add `defense_pct` and `ward_efficiency_pct`), and set `body.layers = [0.0, 100.0 * layer_gear_scale * a_b, 0.0, 0.0]` with `body.shield = 0.0` (letting `apply_static_lines` add `body_shield_pct`). Also check `typical_ws` fallback: v1 does NOT substitute `typ_ws` when `a_w == 0` (`ws = 0.0` for unarmed characters).

### P0-03: `fight_compile.rs` fabricates `n_body` and `n_qi` pools (off by up to 30× at Realm 4)
- **v2:** [fight_compile.rs:369-386](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs#L369-L386)
- **v1:** [fighter_compiler_fast.gd:516-535](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/fighter_compiler_fast.gd#L516-L535)
- **Proof:**
  - `n_body`: v2 uses `kh_base = khi_huyet_max(...)` (which includes `khi_huyet_pct`!) divided by `ref_kh = ref_talent * 10.0 * stage_mult * (r + 1)`. In `cultivation_realms.json`, `khi_huyet_mult` is `[1, 4, 15, 50, 150]` — NOT `[1, 2, 3, 4, 5]`! And `ref_body` must NOT include `stage_mult`. At Hoa Than (`r=4`), `ref_kh` is off by **30×** (clamped straight to `n_max = 8.0`).
  - `n_qi`: v2 uses `(person.level * 0.05 + 1.0) * ref_tech_pow` — completely ignores `realm.linh_luc_base` (`[100, 800, 6000, 50000, 400000]`), `stage_mult`, `CongPhap.tech_power(c, gd, eff_ngo_tinh)`, and capability #4 HP-to-Qi conversion.
- **Fix:** Port `pool_sizes_from_ck` directly: compute `body = max(1.0, can_cot_eff * khi_huyet_per_can_cot * realm.khi_huyet_mult * stage_m)` (pre-`khi_huyet_pct`) divided by `ref_talent * khi_huyet_per_can_cot * realm.khi_huyet_mult`; compute `qi = realm.linh_luc_base * stage_m * tech_power` (+ cap #4 conversion) divided by `realm.linh_luc_base * ref_tech_power`; pass `n_body * sheet.mult("khi_huyet_pct")` to `flesh_block`.

### P0-04: `fight_compile.rs` compiles every Beast & Insect companion with `c = 0.0` (zero damage) and no hooks
- **v2:** [fight_compile.rs:664-701](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs#L664-L701) vs [build_finalize.rs:416-435](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-combat/src/compiler/build_finalize.rs#L416-L435)
- **v1:** [fighter_compiler.gd:2383-2715](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/fighter_compiler.gd#L2383-L2715)
- **Proof:** `collect_companions_json` emits `{"id", "name", "realm", "n_body"}`. `finalize_profile` reads `cd.get("c").unwrap_or(0.0)`, `cd.get("dtype").unwrap_or("phys")`, `cd.get("cd")`, `cd.get("comp_id").unwrap_or("")`, and `cd.get("tags")`. Every companion deals **0 damage** with no `comp_id`, no `tags`, no loyalty check, no `+1` realm cap, no multi-beast diminishing returns, no swarm overload trimming, no cap #16/#17 logic, and no Beast/Insect inline hooks. Also ignores `person.is_beast` standalone build (`_beast_build_file`).
- **Fix:** Port `compile_companions`, `_compile_beast_hook`, `_compile_insect_hook`, and `_beast_build_file` emitting `{c, dtype, cd, tags, comp_id, comp_name, comp_kind, count}` and companion inline `effects`.

### P0-05: `equipped_slot_map` drops ALL equipped items when `person.equipped` is a JSON Array (v1 format)
- **v2:** [views/mod.rs:582-600](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/mod.rs#L582-L600), consumed by [fight_compile.rs:126-127](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs#L126-L127)
- **v1:** `c.equipped` is an `Array` of item IDs paired with `c.equip_slots: Dictionary` (`slots.rs:321` already handles both `List` and `Map`).
- **Proof:** `equipped_slot_map` starts with `person.equipped.as_ref().and_then(Value::as_object)?` — returning an empty `OrdMap` for every v1-imported or array-shaped `PersonRecord::equipped`.
- **Fix:** Handle `Value::Array(arr)` in `equipped_slot_map` by resolving each item's slot from `person.equip_slots` (falling back to `"extra"` or index slot), matching `slots.rs::extract_equipped_ids`.

### P0-06: Tribulation failure never kills the player (replaces permadeath with `-0.35` vitality clamped to `0.05`)
- **v2:** [turn_cult.rs:495-509](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/turn_cult.rs#L495-L509)
- **v1:** [game_session.gd:9150-9195](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/session/game_session.gd#L9150-L9195)
- **Proof:** On `!tk_res.survived`, v2 subtracts `0.35` vitality clamped to `[0.05, 1.0]`, adds `+12.0` `tam_ma`, increments `failed_pills`, and returns `ack(...)`. v1 logs `player_tribulation_failed` and calls `_end_life("Thiên Kiếp (%s, đợt %d)", "", "tribulation")`.
- **Fix:** End the character's life (`alive = false`, `death_cause = "Thiên Kiếp (...)"`, emit `player_tribulation_failed` DB event, trigger post-death succession state) on `!tk_res.survived`.

### P0-07: `god_mode` `op_trigger_tribulation` is fake — never runs `run_tribulation`, reads nonexistent `"waves_base"`, grants free `tree_points` TWICE
- **v2:** [ops_npc.rs:363-432](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/god_mode/ops_npc.rs#L363-L432) and [turn_cult.rs:641-687](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/turn_cult.rs#L641-L687)
- **Proof:**
  1. Picks boss via `gd.tribulation_bosses.iter().nth(realm_idx)` instead of `step_for_realm` + `bosses_for_step` + `draw_waves_for_step`.
  2. Reads nonexistent config key `"waves_base"` (real key is `"wave_count"` per-step / top-level) and adds `realm_idx`, producing 3..7 waves instead of step's 2/3/4.
  3. Never executes `run_tribulation`. Instead unconditionally adds `p.tree_points += 1` (`ops_npc.rs:420`) and sets `pending_tribulation_reward` to a schema-invalid object with **no `choices` array** (`ops_npc.rs:403-411`).
  4. When the player calls `choose_tribulation_reward("<anything>")`, `turn_cult.rs:668-687` sees empty/missing `choices` and grants **another free `+1 tree_point`** for any arbitrary string!
- **Fix:** Run the real `sim_combat::tribulation::run_tribulation` pipeline using `step_for_realm`/`bosses_for_step`/`draw_waves_for_step`/`compile_tribulation_boss` (or gate behind an explicit test-only flag if intended as a stub, never in live `god_mode`). Remove the unconditional `tree_points += 1` fallback in `choose_tribulation_reward` (`turn_cult.rs:675-687`) and return `err("invalid_reward", ...)` when `choices` is missing or empty.

### P0-08: `compute_tribulation_id` hash prefix/inputs and `wave_slots` draw diverge from v1
- **v2:** [tribulation_rules.rs:124-165](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-combat/src/tribulation_rules.rs#L124-L165)
- **v1:** [tribulation_rules.gd:364-441](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/tribulation/tribulation_rules.gd#L364-L441)
- **Proof:**
  - v1: `stable_hash("tk:%d:%s:%s:%d:%d" % [world_seed, char_id, step_id, abs_season, setup_h])`
  - v2: `stable_hash_32(&format!("tk_id:{world_seed}:{char_id}:{step_id}:{abs_season}"))` — **wrong prefix (`tk_id:` vs `tk:`) and completely missing `setup_h`** (`setup_hash(profile, prep)` is not ported at all!).
  - `draw_waves_for_step` ignores `step.wave_slots` (used by 4-wave `hoa_than_to_ascension` to constrain wave `k` to bosses with `wave_slot == k`).
- **Fix:** Port `TribulationRules.setup_hash`, change prefix to `"tk:{world_seed}:{char_id}:{step_id}:{abs_season}:{setup_h}"`, parse `wave_slots: bool` on `TribulationStepConfig` and `wave_slot: i64` on boss defs, and filter each wave's candidate list to `wave_slot == wave_idx + 1` when `wave_slots == true`.

### P0-09: `attempt_breakthrough` lacks `pha_canh` ownership/consumption, drops Dao/Way/Mastery/Trait/Effect from `breakthrough_chance`, has wrong backlash/bare-attempt rules, and `attempt_ascension` does not exist
- **v2:** [turn_cult.rs:344-598](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/turn_cult.rs#L344-L598), [actions/mod.rs:155-163](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/mod.rs#L155-L163)
- **v1:** [game_session.gd:8470-8740](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/session/game_session.gd#L8470-L8740), [game_session.gd:9258-9400](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/session/game_session.gd#L9258-L9400)
- **Proof:**
  - `use_talisman = true` grants `+0.05` bonus even with zero `pha_canh` talismans owned, even on bare attempts (`pill_rank == -1`), never consumes a talisman, and never rolls `p_keep`.
  - Pill validation (`turn_cult.rs:384-392`) silently accepts any item whose template is absent from `gd.items_recipes.recipes`, skips `kind == "pill"`, `reserved`/`consigned`/`destroyed_year`, and skips `next.entry_requirement.item_tag` matching.
  - `sheet` (`turn_cult.rs:413-421`) passes `SheetContext { items: &owned_items, ..Default::default() }` — **after** deleting the pill — dropping ALL `dao_do_mods`, `mastery_mods`, `way_mods`, `side_tree_*_mods`, `held_effects`, `trait_effects`, `tinh_that_pp` (hardcoded `0.0`), `sect_halls`, and `equipped_ids`.
  - Missing `breakthrough_condition`, `bare_attempts` cap, `Hồi Quang Phản Chiếu` (cap #22), `Thiêu Thọ Phá Cảnh` (cap #23), `Hộ Pháp` protector mitigation, real failure backlash (`tu_vi_lost`, `tẩu hỏa nhập ma`, backlash death roll), and post-breakthrough `_pass_season`.
  - `run_tribulation` call (`turn_cult.rs:473-485`) omits `stock`, `run_remaining`, `pb_armed`, `run_pb_charges`, `ground_tags` (place tags), `diagram_apply_fn`, `settle_talismans`, `end_meters`, companion outcomes, and `sanctuary_prep_mult`. Also appends duplicate `tribulation_buffs` instead of replacing by `step_id`.
  - `Command::AttemptAscension` / `attempt_ascension` is **absent** in `sim-session` even though `build_tribulation_detail` shows `hoa_than_to_ascension` at `cur_realm >= 4`.
- **Fix:** Validate pill & `pha_canh` ownership/eligibility (`entry_requirement.item_tag`), build full `SheetContext` (Dao/Way/Mastery/Side-Tree/Traits/Halls/GreatProject `tinh_that`), wire `Talismans.consume_utility("pha_canh")` + `settle_talismans`, restore bare-attempt cap & backlash/death rules, replace `tribulation_buffs` by `step_id`, and add `Command::AttemptAscension`.

### P0-10: Ratings `roll_ratings_into_db` zips numeric-sorted `last_panel_ids` against lexicographic-sorted `panel_outputs`, assigning ratings to the WRONG NPCs
- **v2:** [ticker/mod.rs:311-312](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/ticker/mod.rs#L311-L312), [ticker/mod.rs:354-367](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/ticker/mod.rs#L354-L367), [season_batch.rs:89](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-world/src/rating_bg_compile/season_batch.rs#L89), [service.rs:124-156](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-world/src/rating_bg_compile/service.rs#L124-L156)
- **Proof:**
  - `ticker/mod.rs:364` sorts `last_panel_ids` via `a.cmp_numeric(*b)` (`p1, p2, ..., p9, p10`).
  - `season_batch.rs:89` sorts `panels` via `x.id.cmp(&y.id)` (lexicographic: `"p1", "p10", "p2"`).
  - `service.rs:128` executes `panel_ids.iter().zip(res.panel_outputs.iter())` with NO ID check! (Right now masked slightly only because `gd_bridge.rs:190` truncates to 2, e.g. `p1` & `p2`; the moment `p10` is in the set or `sample_cap > 2`, every rating after `p1` is scrambled onto the wrong fighter!)
- **Fix:** Store `panel_ids: Vec<String>` (matching the post-sort order of `panels`) inside `SeasonBatchResult` (or `id: String` inside `PanelJobOut`) and parse/look up each result by its own ID in `roll_ratings_into_db`. Never zip across independently sorted slices.

### P0-11: Live `RatingBgService::start_ratings_batch` in `WorldTicker` only rates 2 synthetic, art-less dummy fighters once every 4 seasons
- **v2:** [gd_bridge.rs:183-270](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/ticker/gd_bridge.rs#L183-L270), [ticker/mod.rs:368-376](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/ticker/mod.rs#L368-L376), [soak_runner_ratings.rs:95-118](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/soak_runner_ratings.rs#L95-L118)
- **v1:** [rating_service.gd:1-250](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/ranking/rating_service.gd#L1-L250), `assets/data/combat_rankings.json` (`k_min=-256, k_max=416, rung_div=32`)
- **Proof:** Yes, `RatingBgService::start_ratings_batch` IS called during live ticks at `ticker/mod.rs:374` (only when `cur_abs % 4 == 0`), **but it produces completely non-v1 rankings**:
  1. `gd_bridge.rs:190`: `let sample_cap = panel_ids.len().min(2);` — only 2 people ever get rated in the entire world!
  2. `gd_bridge.rs:197-206`: constructs dummy `Profile { realm, m: 4.0*mult*vit, n_body: 1.5*mult, n_qi: 1.5*mult, ward_pts: 360*mult, .. }` with **zero arts, zero gear, zero Dao Do, zero modifiers** instead of `compile_person_profile_with_env`.
  3. `gd_bridge.rs:226-243`: constructs dummy empty-art `ladder_profs` and linear `-8..=8` ladders (`rung_div: 16`) instead of `combat_reference_fighters.json` (`typical`) and `combat_rankings.json` (`ladders`, `k_min=-256, k_max=416, rung_div=32`).
  4. `gd_bridge.rs:245-256`: runs exactly **1** pair fight `(0, 1)` and never updates Elo offsets (`service.rs:143` hardcodes `offset: Some(0.0)`, `state: Some("ok")`, `prev_realm: realm`).
  5. `gd_bridge.rs:265-272`: uses `probe_fights: 1, coarse_probe_fights: 1, coarse_bracket: 2` (high variance noise).
  6. `soak_runner_ratings.rs:95-118` (`profile_from_person`) & `256-267` (`build_ratings_batch_from_gd`) also fabricate synthetic art-less profiles instead of compiling real fighters.
- **Fix:** Replace `build_live_ratings_batch` (and `soak_runner_ratings.rs`) with `compile_person_profile_with_env` backed by a real profile cache keyed by `build_sig` + `build_ephemeral_key`, load `typical` reference profiles + real `combat_rankings.json` ladders (`-256..=416`, `rung_div=32`), schedule matchmaking pairs + Elo offsets, enforce `state` (`"provisional"`/`"rated"`/`"stale"`/`"gone"`), and run every season using `live_budget` (2,400) rather than `min(2)` every 4 seasons.

### P0-12: `apply_real_treasure_effect` ignores `max_uses`, silently consumes 4 unimplemented treasure types, and reads wrong JSON keys for `dao_tea`, `soul_longevity`, `cleanse_tolerance`, `targeted_purity`, `add_element`, and `dao_glimpse_slip`
- **v2:** [turn_cult_items.rs:230-314](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/turn_cult_items.rs#L230-L314), [turn_cult.rs:146-148](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/turn_cult.rs#L146-L148)
- **v1:** [treasure_effects.gd:55-680](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/items/treasure_effects.gd#L55-L680), `C:\Users\xphuo\IdeaProjects\my-game-oracle\assets\data\items_treasures.json`
- **Proof (verified against every entry in `items_treasures.json`):**
  1. **`max_uses` never checked or incremented** on ANY treasure -> infinite reuse of `ngo_dao_co_tra` (`max_uses: 1`), `bat_tu_thanh_moc_tam` (`max_uses: 1`), `cuu_chuyen_dinh_hon_chau` (`max_uses: 1`), `thai_at_tinh_can_lien` (`max_uses: 1`), etc.
  2. **4 treasure types fall into `_ => Ok(...)` AND consume the item (`consume_one = true`)**:
     - `unseal_item` (`dao_an`) — v1 refuses without consuming (`game_session.gd:7286`).
     - `variant_catalyst` (`han_bang_linh_phach`, `thien_loi_dao_tuy`, `thai_hu_khong_tinh`).
     - `abode_vein_core` (`dia_mach_linh_tam`).
     - `craft_catalyst` (`thien_cong_dao_tinh` — drops +220 `luyen_khi` XP & +25 `refining_success` buff for 8 seasons).
  3. **`dao_tea` (`ngo_dao_co_tra`)**: JSON is `{tree_points: 1, stat: "ngo_tinh", stat_value: 3, tam_ma_delta: -15, tu_vi_frac: 0.15, max_uses: 1}`. v2 reads nonexistent `tu_vi` (default `40.0`) and `tam_ma` (default `-8.0`), completely drops `tree_points`, `stat`/`stat_value`, and `tu_vi_frac * stage_cost`.
  4. **`soul_longevity` (`bat_tu_thanh_moc_tam`, `cuu_chuyen_dinh_hon_chau`)**: JSON uses `stat`, `stat_value`, `lifespan_years` (`45` / `0`), `tam_ma_delta` (`0` / `-35`), `vitality_full: true`. v2 reads nonexistent `years`/`value` (default `20.0`, wrongly granting +20y to `cuu_chuyen_dinh_hon_chau` and +20y instead of +45y to `bat_tu_thanh_moc_tam`) and drops `stat`, `tam_ma_delta`, and `vitality_full`.
  5. **`cleanse_tolerance` (`tay_tran_linh_tuyen`)**: JSON is `{dan_doc_clear: true, tam_ma_delta: -30, reset_pill_uses: 1, max_uses: 1}`. v2 hardcodes `p.dan_doc -= 25.0`, never clears `dan_doc` to `0`, ignores `tam_ma_delta`, ignores `reset_pill_uses`, and never refuses when nothing to cleanse.
  6. **`targeted_purity` / `add_element`**: ignores `cap: -1` (uncapped on `thai_at_tinh_can_lien`, clamps to `100.0`), silently defaults to `"moc"` instead of returning `needs_element`, invents `"moc": 20.0 + raise` when unowned, and for `add_element` (`linh_can_qua`, `raise: 8`) never picks a missing element, never rolls `[20, 35]` purity, never rolls newly eligible variants, and defaults `raise` to `15.0`.
  7. **`dao_glimpse_slip` (`dao_slip`)**: unconditionally grants `+1 tree_point` instead of checking `way_id` / `ways_unlocked` resonance (`dao_slip_res:<way_id>` first vs repeat `repeat_tu_vi_frac` + `repeat_tam_ma_delta`), min realm, way cap, `glimpse_slot_key`, and opening `pending_way_glimpse`.
- **Fix:** Port all 10 `TreasureEffects.use` branches using the exact `items_treasures.json` keys, enforce/increment `p.pill_uses[tpl_id]` for `max_uses > 0`, and refuse (without consuming) on `unseal_item` or unknown/ineligible treasure types.

### P0-13: `apply_real_pill_effect` bypasses `add_tu_vi`, picks wrong element for `purity` pills, omits refusal guards, and allows eating herbs/consumables
- **v2:** [turn_cult_items.rs:12-228](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/turn_cult_items.rs#L12-L228), [turn_cult.rs:119-198](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/turn_cult.rs#L119-L198)
- **v1:** [pill_effects.gd:26-130](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/items/pill_effects.gd#L26-L130), [game_session.gd:7360-7383](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/session/game_session.gd#L7360-L7383)
- **Proof:**
  1. `tu_vi` pills (`turn_cult_items.rs:130`): does raw `p.tu_vi = (p.tu_vi + gain).max(0.0)` instead of `tu_vi_step_plan` / `add_tu_vi` -> **never levels up, never advances stage, never grants `tree_points`, never clamps at bottleneck, never triggers pinnacle**.
  2. `purity` pills (`turn_cult_items.rs:182-186`): picks `lc.elements.keys().next()` (alphabetically first element, e.g. `"hoa"` / `"kim"`) instead of `weakest_element(gd)`!
  3. **Missing pre-consume refusal guards** (consumes pill, adds `dan_doc` and increments `pill_uses` for zero effect): `stat` when `base_stat >= 100`, `purity` when `all_at_max()`, `element_purity` when element unowned or `>= 100`, `dual_cleanse` when `dan_doc <= 0 && tam_ma <= 0`.
  4. `dan_doc_resist_pct` (`turn_cult_items.rs:122`): clamps `(1.0 - resist * 0.01)` to `[0.0, 2.0]` instead of `sim_rules::cultivation::rules::pill_toxicity` (`[resist_factor_min=0.1, resist_factor_max=2.0]`).
  5. `use_item` (`turn_cult.rs:155-198`): invents raw `"herb"` consumption (also bypassing `add_tu_vi`) and `"consumable" | "talisman"` consumption; v1 refuses every non-treasure, non-pill item (`pill_effects.gd:29`). Also omits `destroyed_year` check (`turn_cult.rs:119`).
  6. `apply_real_pill_effect` builds `sheet` (`turn_cult_items.rs:76-84`) without Dao Do/Way/Mastery/Traits/Halls, losing `dan_doc_no_penalty`, `pill_effect_pct`, and `dan_doc_resist_pct` from those sources.
- **Fix:** Route `tu_vi` gains through `tu_vi_step_plan`, pick `weakest_element` for `purity`, call `pill_toxicity`, add all 4 pre-consume guards + `destroyed_year` check, reject non-pill/non-treasure items, and supply full `SheetContext`.

---

## P1 — Major Gameplay & Parity Regressions

### P1-01: `fight_compile.rs` ignores diagrams, real talismans, `Phù Bảo`, combat belt pills, `art_guards`, `plain_order`, `prep_choices`, `alt_arts`, `stored_jade_art`, `si_chosen_tag`, `meters`, `tags`, `life`, `free_slots`, and `npc_power_mult`
- **v2:** [fight_compile.rs:423-560](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs#L423-L560), [observer.rs:270-365](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/observer.rs#L270-L365), [world_misc.rs:310-315](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/world_misc.rs#L310-L315)
- **v1:** [fighter_compiler.gd:960-1060](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/fighter_compiler.gd#L960-L1060), [fighter_compiler.gd:1230-1370](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/fighter_compiler.gd#L1230-L1370), [fighter_compiler.gd:2065-2320](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/fighter_compiler.gd#L2065-L2320)
- **Proof:** Verified by cross-repo search across `v2/crates/sim-session/src`:
  - `slotted_talismans` (`fight_compile.rs:494-501`) tries `push_lib_art(gd, id)` — **verified `hoa_cau` and `kim_cuong` are NOT in `combat_library.json:arts`!** So all slotted talismans are silently dropped (and when present, would lack `is_talisman`, `talisman_stock`, `talisman_ward_s`, `talisman_cleanse_share`, `escape`, `guards`).
  - `diagram` (`fight_compile.rs:425`): ignores `diagram_preset_foreseen`/`ambush`, feeds, conditions, polarity, and `Diagrams.compile_for`.
  - **Zero references in `fight_compile.rs`** to: `slotted_phu_bao`, `talisman_pouch`, `offense_talisman`/`defense_talisman`, `combat_belt_pill`, `_apply_npc_pill_belt`, `guard:{art_id}` / `art_guards`, `plain_order`, `prep_choice_presets`, `second_arts` (`alt_arts`), `stored_jade_art`, `si_chosen_tag`, `fight_meters` (`playing_past_the_break`), `tags`, `life`, `free_slots`, `bonus_slots`, `max_companions`, `cap:16:closes`, `carried_ground`, `DaoWay.npc_power_mult`.
  - Also `fight_compile.rs:194-205` leaves `SheetContext` missing `beasts`, `sect_halls`, `hall_defs`, `at_sect_seat`, `at_home`, `cap2_than_thuc_pct`, `cap13_talisman_keep_pct`, `cap17_bonus_slots`.
  - Also `fight_compile.rs:163` sets `way_state.sect_key = ""`, `avatar_way_id = None` (losing `0.5x` avatar Way scaling!).
- **Fix:** Port the missing `FighterCompiler` sections into `fight_compile.rs` (starting with `Diagrams`, `slotted_talismans`, `slotted_phu_bao`, `combat_belt_pills`, `tags`/`life`/`meters`/`counts`, `avatar_way_id`, and complete `SheetContext`).

### P1-02: `fight_compile.rs` falls through on `named` items (double-counting affixes/arts and adding `common_art`/`common_ward`), and drops technique `usable`/`adapted_copy`/`slots` caps
- **v2:** [fight_compile.rs:406-509](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs#L406-L509)
- **v1:** [fighter_compiler.gd:268-371](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/fighter_compiler.gd#L268-L371), [fighter_compiler.gd:945-985](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/fighter_compiler.gd#L945-L985)
- **Proof:**
  - `fight_compile.rs:458-464` does NOT `continue` after handling `it.named`, so it also applies `it.affixes`, `it.arts`, `bdef.common_art`, and `bdef.common_ward` on top of the named item (v1 `continue`s at `fighter_compiler.gd:292`).
  - `fight_compile.rs:406-423` does NOT check `CongPhap.usable`, does NOT apply `is_adapted_bypass` `0.90x` scaling, does NOT check `unlock_layer` on `def.effects`, omits `lib.tech_effects[tid]` fallback, and does NOT enforce `slots_by_realm[r] + bonus_slots` cap or `free_slots` overflow.
  - `fight_compile.rs:503-509` typical-kit fallback appends ALL `typ_val.arts` without capping to `slots`.
  - `fight_compile.rs:449-456` / `slots.rs::controlled` never filter `reserved`, `consigned`, or `destroyed_year`.
- **Fix:** Add `continue;` after compiling a `named` item (matching v1), filter unusable/destroyed/reserved/consigned items, add `CongPhap.usable` / `adapted_copy` / `unlock_layer` / `lib.tech_effects` / `slots` cap + `free_slots` overflow, and cap typical-kit fallback to `slots`.

### P1-03: `fight_compile.rs` `collect_side_tree_mods` hardcodes `base_than_thuc: 50.0`, `side_tree_template: None`, `destroyed: false`; `owned_mi` skipped if `open_nodes.is_empty()`
- **v2:** [fight_compile.rs:138-152](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs#L138-L152), [fight_compile.rs:269-271](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs#L269-L271), [fight_compile.rs:300-313](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs#L300-L313), [fight_compile.rs:641-658](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs#L641-L658)
- **Proof:** Hardcoded `base_than_thuc: 50.0` with `extra_artifact_slots: 0` / `single_artifact: false` drops extra-slot items from item side-trees for high-realm characters. `side_tree_template: None` and `destroyed: false` are hardcoded. `collect_tree_and_mastery_mods` returns early if `open_nodes.is_empty()` even when `mastery_idx` has entries.
- **Fix:** Build a pre-item `StatSheet` first to get real `than_thuc`, `artifact_slots`, and `single_artifact` for `collect_side_tree_mods`; propagate `side_tree_template` and `destroyed`; don't gate masteries on `!open_nodes.is_empty()`.

### P1-04: `fight_compile.rs` uses `EquipConfig::default()` hardcoded slots instead of `GameData`
- **v2:** [fight_compile.rs:301](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight_compile.rs#L301), [slots.rs:35-84](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/items/slots.rs#L35-L84)
- **Proof:** `EquipConfig::default()` has `base_roles: OrdMap::new()`, hardcoded `extra_slots_by_realm: [0,1,2,3,4]`, and `artifact_slot_sense_step: 100.0` (note: `items_artifacts.json` uses a different structure; `slots.rs::can_equip_in_slot` cannot match base roles at all when `base_roles` is empty!).
- **Fix:** Construct `EquipConfig` from `gd.items_artifacts` / `gd.combat_rules` (populating `base_roles` from `gd.combat_bases` / `gd.items_artifacts.bases`) and pass it via `SheetContext::equip_config`.

### P1-05: `sim-combat/src/compiler/build_compile.rs` drops `ward_shield_prep_pts`, `prep_choices`, `unscoped_to_scope`, `chosen_tag`, and runs `apply_sets` before `tree_effects` (`disable_full_set`)
- **v2:** [build_compile.rs:43](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-combat/src/compiler/build_compile.rs#L43), [build_compile.rs:514-525](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-combat/src/compiler/build_compile.rs#L514-L525), [build_compile.rs:650-653](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-combat/src/compiler/build_compile.rs#L650-L653), [library_load.rs:243](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-combat/src/compiler/library_load.rs#L243)
- **v1:** [build_file_compiler.gd:557-567](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/build_file_compiler.gd#L557-L567), [build_file_compiler.gd:645-649](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/build_file_compiler.gd#L645-L649), [build_file_compiler.gd:704-712](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/build_file_compiler.gd#L704-L712), [build_file_compiler.gd:1411-1445](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/build_file_compiler.gd#L1411-L1445)
- **Proof:**
  1. `st.ward_shield_prep_pts` is parsed into `BuildState` but **never read** in `finalize_profile` (`ws_shield_mult` from `huyen_thuan_phu` is lost).
  2. `lib.prep_choices` / `k.prep_choices` are unpacked into memory, **never applied** in `compile_build_json` (missing `_apply_prep_choices`).
  3. `body.unscoped_to_scope` is parsed in `library_load.rs:243`, **never read** (missing `_apply_unscoped_to_scope` for Si Dao `chosen_tag`).
  4. `body_as_l3` only floors `w_layers[1]` (`build_finalize.rs:321`); v1 floors `layers[2]`, `w_layers[1]`, AND `b_layers[1]`, and suppresses `"Flesh Beats Treasure"` when `worn.is_empty()`.
  5. `apply_sets` runs at `build_compile.rs:514` BEFORE `tree_effects` at line `516`, so a Dao Do effect setting `disable_full_set = true` cannot suppress full-set bonuses!
- **Fix:** Wire `ws_shield_mult` in `finalize_profile`, port `_apply_prep_choices` and `_apply_unscoped_to_scope`, floor `st.base_x[2]` and `b_layers[1]` + suppress `"Flesh Beats Treasure"` on `body_as_l3`, and pre-scan `tree_effects` for `disable_full_set` before calling `apply_sets`.

### P1-06: `build_finalize.rs::apply_lib_art_overrides` silently drops `guards`, `is_talisman`/`talisman_*`, `free_slot_kind`, `c_heal`, `buff`, `debuff`, `statuses`, `escape`, `split`
- **v2:** [build_finalize.rs:103-195](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-combat/src/compiler/build_finalize.rs#L103-L195)
- **v1:** [build_file_compiler.gd:511-520](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/build_file_compiler.gd#L511-L520)
- **Proof:** v1 copies every override key on a `{"lib": aid, ...}` entry onto the cloned art (`for k in a: if k != "lib": x[k] = a[k]`). v2 uses a hardcoded `match` covering only 11 keys, silently dropping `guards`, `free_slot_kind`, `is_talisman`, `talisman_*`, `c_heal`, `buff`, `debuff`, `statuses`, `escape`, and `split`.
- **Fix:** Extend `apply_lib_art_overrides` to handle all `ART_KEYS` overrides (especially `guards`, `free_slot_kind`, `is_talisman`, `talisman_*`, `escape`, `c_heal`, `buff`, `debuff`, `statuses`, `split`, and `adapted_copy`).

### P1-07: `build_finalize.rs::compute_build_counts` omits `art_elements` and `build_compile.rs:505` aborts on unknown `named` item
- **v2:** [build_finalize.rs:251-277](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-combat/src/compiler/build_finalize.rs#L251-L277), [build_compile.rs:504-506](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-combat/src/compiler/build_compile.rs#L504-L506)
- **v1:** [build_file_compiler.gd:1032-1037](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/fight/build_file_compiler.gd#L1032-L1037)
- **Proof:** `compute_build_counts` never computes `"art_elements"` (distinct base elements among slotted arts, used by Utmost Yang / Utmost Yin). Also `build_compile.rs:505` returns hard `Err` on any missing `lib.items` entry, fine for strict validation but note `build_finalize.rs:33` silently drops root-gated arts without recording an unmodelled warning.
- **Fix:** Compute `art_elements` over `["fire","water","earth","metal","wood"]` in `compute_build_counts` (when not already present in `counts`).

### P1-08: `build_tribulation_detail` breaks boss secrecy (leaks drawn `boss_id`/`boss_name`), runs 3 unconfigured simulations, and ignores `sanctuary_prep_mult` / stock / `Phù Bảo`
- **v2:** [views/lifecycle.rs:323-446](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/lifecycle.rs#L323-L446)
- **v1:** [game_session.gd:8750-8835](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/session/game_session.gd#L8750-L8835), [tribulation_rules.gd:445-580](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/tribulation/tribulation_rules.gd#L445-L580)
- **Proof:** v1's `tribulation_preview()` explicitly preserves boss secrecy (never calls `draw_waves`, returns the weighted pool and `omen_checklist` / `inspect_loadout_warnings`). v2 calls `draw_waves_for_step` and returns `lead.id` and `lead.name` (`boss_id`, `boss_name`), AND executes 3 live `run_tribulation` fights with hardcoded `s_off * 7919` (without `stock`, `pb_armed`, `run_pb_charges`, `ground_tags`, or `sanctuary_prep_mult`), returning a quantized `0.0 / 0.333 / 0.667 / 1.0` estimate.
- **Fix:** Align `build_tribulation_detail` with `tribulation_preview()` + `inspect_loadout_warnings` (mask drawn boss IDs/names, expose wave domains / suppressed-heal warnings / escape-art warning).

### P1-09: `materialize_tribulation_reward` creates incomplete shell `ItemRecord`s and `reward_choices_from_bosses` deduplicates on the wrong key
- **v2:** [turn_cult_items.rs:316-388](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/turn_cult_items.rs#L316-L388), [tribulation_rules.rs:248-281](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-combat/src/tribulation_rules.rs#L248-L281)
- **v1:** [game_session.gd:13621-13656](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/session/game_session.gd#L13621-L13656), [tribulation_runner.gd:891-916](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/tribulation/tribulation_runner.gd#L891-L916)
- **Proof:**
  - `materialize_tribulation_reward` never sets `tier`, `base`, `named`, `attack`, `defense`, `affixes`, `quality`, `age`, or `material` lookup (`gd.items_materials` — falls into `_ => gd.named_items`!). Example real boss reward `tk_na_xich_phong_tuy`: `{"kind":"material","template":"tu_kim_sa","qty":6,"rarity":5}` gets resolved against `named_items` with fallback value `400.0`; `tk_na_cuu_viem_hoa` (`pill`, `quality: 0`) loses `quality`.
  - `reward_choices_from_bosses` drops `quality`, `age`, `tier`, and `way_id` from boss reward objects, and deduplicates strictly by `template` instead of `id` or `"{kind}:{template}:{qty}:{rarity}"`.
- **Fix:** Preserve full reward fields (`id`, `kind`, `template`, `qty`, `rarity`, `quality`, `age`, `tier`, `way_id`) in `TribulationRewardChoice` + `pending_tribulation_reward`, dedupe by `id` or `kind:template:qty:rarity`, and materialize each kind (`material`, `treasure`, `talisman`, `pill`, `herb`, `artifact`) with full v1 fields.

### P1-10: `build_ephemeral_key` & `RatingBgService` omit `build_sig`, dead-fighter `"gone"` transitions, and `prev_realm` preservation
- **v2:** [service.rs:124-184](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-world/src/rating_bg_compile/service.rs#L124-L184)
- **v1:** [rating_bg_compile.gd:100-185](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/combat/ranking/rating_bg_compile.gd#L100-L185)
- **Proof:** `snapshot_people_for_compile` is never called by `ticker/mod.rs`. `build_ephemeral_key` ignores `at_seat`, `fight_meters`, `way_nodes_open.has("thoi")` gating, `capabilities` (25/4) gating, and all `build_sig` fields (`equipped`, `techniques`, `tree_nodes`, `traits`, `diagram`, `natal_item_id`, etc.). `roll_ratings_into_db` sets `prev_realm: realm` (overwriting prior realm instead of reading old `db.ratings[id].realm`), hardcodes `offset: 0.0` and `state: "ok"`, and never marks dead fighters `"gone"`.
- **Fix:** Carry prior `db.ratings` record's `realm` into `prev_realm`, implement `"provisional"`/`"rated"`/`"stale"`/`"gone"` lifecycle, and align `build_ephemeral_key` + `build_sig` with `rating_bg_compile.gd`.

### P1-11: `turn_cult.rs::use_item` & `stat_sheet_phases.rs` drop `destroyed_year` check on items and `apply_phase7_items` omits `reserved`/`consigned`/`destroyed_year`
- **v2:** [turn_cult.rs:119](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/actions/turn_cult.rs#L119), [stat_sheet_phases.rs:425-445](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules/src/character/stat_sheet_phases.rs#L425-L445)
- **v1:** [pill_effects.gd:31](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/items/pill_effects.gd#L31), [treasure_effects.gd:49](file:///C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/items/treasure_effects.gd#L49)
- **Proof:** Neither `use_item` nor `apply_phase7_items` nor `slots.rs::controlled` filters out items with `destroyed_year.is_some()` (or `reserved`/`consigned` for equipped combat items).
- **Fix:** Check `item.destroyed_year.is_some()` in `use_item`, `attempt_breakthrough` (pill), and `slots.rs::controlled` / `apply_phase7_items`.

### P1-12: `run_live_practice_fight` & `build_art_pool` drop `guard_mode`, truncate art pool to 64/668, and ignore `fight_prep` / diagrams / cached graphs
- **v2:** [views/fight.rs:124-136](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight.rs#L124-L136), [views/fight.rs:366-383](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/views/fight.rs#L366-L383)
- **Proof:** `run_live_practice_fight` passes `CompileGraphs::default()` (reconstructing Dao/Mastery/Way graphs per fighter per fight) and `Setup::default()` with no diagram/prep wiring. `build_art_pool` takes only `.take(64)` of 668 combat arts and hardcodes `guard_mode: "auto".to_owned()`, ignoring `person.extras["guard:{art_id}"]` written by `set_art_guard` (`observer.rs:279`).
- **Fix:** Reuse cached `DaoDoGraph`/`MasteryIndex`/`DaoWayCatalog`, pass `fight_prep` + diagram compilation into `run_live_practice_fight`, read `guard:{art_id}` in `build_art_pool`, and remove `.take(64)` (or paginate / filter to learned arts).

---

## P2 — Moderate Parity Gaps & Technical Debt

- **P2-01 (`ladder.rs:249-269`)**: `realm_climb_total` and `realm_climb_growth` completely ignore `gd` (`let _ = gd;`) and return hardcoded `DEFAULT_CLIMB_TOTALS` / `DEFAULT_CLIMB_GROWTH`. Load from `gd.realms` / `gd.cultivation_realms_meta`.
- **P2-02 (`lifecycle_codex.rs:126-209, 251`)**: Hardcodes `state: "seen"` for 8 codex books and `"unknown"` for `secrets` without reading real discovery state, and `dao_do` achievement returns `false` whenever `cond.contains_key("keystones")`.
- **P2-03 (`views/fight_compile.rs:116-120`)**: `person_to_sim_build_full` omits `purity` entry handling check when `root` uses non-base keys; also `minimal_sim_build_json` (`fight_compile.rs:568-582`) emits `"crit": 0.05` and `"basic_strike"` only when `gd.combat_arts.is_empty()` (safe fallback when no data loaded, but worth flagging that `fight_compile.rs:107` silently drops `errors` if callers expect strict error reporting).
- **P2-04 (`views/fight.rs:29-31`, `views/fight_compile.rs:62`)**: `COMBAT_ENV_CACHE` key `gd.version:arts:effects:items:sets` omits `combat_engine` / `combat_rules` / `combat_library_meta` hashes (stale cache if tuning knobs change in tests without changing counts).
- **P2-05 (`turn_cult.rs:429`)**: `let advancing_realm = next_stage >= 3;` works only because `at_bottleneck` enforces `stage == 3` (`next_stage == 4`), but should be `next_stage > GREAT_PERFECTION` (or check `person.stage >= GREAT_PERFECTION`) for clarity/safety.
- **P2-06 (`views/lifecycle.rs:40-200`)**: `build_title_state_with_data` falls back to 3 hardcoded English origins/roots/presets when `gd` sections are empty (defensive, though ensure real `gd` always exposes `origins`, `linh_can.tiers`, `observer_mode.presets`).

---

## Verified Clean / Parity-OK Areas

The following modules were audited directly against v1 and showed **no P0/P1 defects**:
- `v2/crates/sim-combat/src/defence.rs` & `defence_shields.rs` — faithful port of `fc::defend`, `extra_wards`, `apply_body_soul_soak`, `apply_wshields`, and `apply_tal_shields`.
- `v2/crates/sim-combat/src/engine/talismans_pb.rs` — faithful port of `talisman_cleanse`, `cleansable_count`, `pb_curse_blocked`, `try_start_pb`, `fire_phu_bao_strike`.
- `v2/crates/sim-combat/src/engine/defeat.rs` — faithful 4-phase `defeat_check` (`culls` -> snapshot `downs` -> `refuse_down`/`last_act_window`/`last_act` -> phase 4 window resolution).
- `v2/crates/sim-combat/src/engine/pulse.rs` — faithful `Option B` DoT grouping, regen, fatigue, expiries, counter decay/upkeep, standing shield recharge.
- `v2/crates/sim-combat/src/engine/init_log.rs` & `engine/act.rs` — faithful `0.45x` opening cooldown, rhythm log, art miss tracking, AI guards, hesitate delay falloff, summons/companions execution.
- `v2/crates/sim-combat/src/engine/hit_defend.rs` — faithful `convert_share` + `convert_least_resisted`, `untaught_variant_extra`, `soul_d` + `body_soul_soak`, `sweep_wards`, `max_hit_hp_share`, and 4-pulse `damage_stagger_pct`.
- `v2/crates/sim-combat/src/ranking.rs` — faithful FNV-1a seed helpers, `solve_base` 60-step bisection, `PanelWalkState`, and thread-order-independent indexed slot scatter + canonical fold.
- `v2/crates/sim-combat/src/tribulation.rs` — faithful `run_tribulation` wave loop (`no_heal: true`, carry-over HP/Qi, `run_remaining`, `fight_stock_cap`, `run_pb_charges`, `meters`) and `settle_talismans` draw order (Phù Bảo unconditional -> `offense_prep` -> `defense_prep` -> `slotted_combat` -> sorted `legacy_stock`).
- `v2/crates/sim-rules/src/character/traits.rs` — faithful 10-category `held_traits` (including 1-based to 0-indexed talent tier conversion), `effects_from_game_data`, `opposed_v2`, and `own_top_element` tie-break order.
- `v2/crates/sim-rules/src/character/stat_sheet.rs` — clean 8-phase `StatSheet` quantization, `Sun That Never Sets` override, `breakthrough_chance` log curve split, and `art_cost_pct` `±95.0` chunking.

---

## Key Remediation Order

1. **Fix `fight_compile.rs` (`P0-01`, `P0-02`, `P0-03`, `P0-04`, `P0-05`)**: Switch `combat_keys` to `CHARACTER_MODS`, fix `L3`/`ward.layers`/`ward.we`/`body.layers`/`stage_mult`/`n_body`/`n_qi`, fix `equipped_slot_map` for arrays, and port `compile_companions` + `named` `continue`.
2. **Fix `RatingBgService` & `ticker` (`P0-10`, `P0-11`, `P1-10`)**: Key `roll_ratings_into_db` by ID (stop numeric-vs-lex zipping), compile real fighters via `compile_person_profile_with_env` + `combat_rankings.json` ladders, remove `min(2)` cap.
3. **Fix `use_item` (`P0-12`, `P0-13`, `P1-11`)**: Fix all 10 `items_treasures.json` handlers + `max_uses`, route `tu_vi` pills through `tu_vi_step_plan`, pick `weakest_element`, add refusal guards + `destroyed_year`, reject raw herbs/consumables.
4. **Fix Tribulation & Breakthrough (`P0-06`, `P0-07`, `P0-08`, `P0-09`, `P1-08`, `P1-09`)**: Make tribulation failure lethal, fix `god_mode` `op_trigger_tribulation` + remove empty-choices free `tree_points`, fix `tk:` + `setup_hash` + `wave_slots`, wire full `attempt_breakthrough` + `attempt_ascension`, preserve boss secrecy in `build_tribulation_detail`, fix `materialize_tribulation_reward`.
5. **Close `sim-combat` compiler & `fight_compile` parity gaps (`P1-01`–`P1-07`, `P1-12`)**: Wire diagrams, talismans, `Phù Bảo`, belt pills, `ward_shield_prep_pts`, `prep_choices`, `unscoped_to_scope`, `body_as_l3`, `disable_full_set` ordering, `art_elements`, and `apply_lib_art_overrides`.
