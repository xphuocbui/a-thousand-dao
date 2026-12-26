RAW_INPUT: P0=49 P1=112 P2=78 P3=43
ROOT_CAUSES: P0=25 P1=40 P2=20 P3=11 FALSE_POSITIVES=3 DUPLICATES_MERGED=183

# RC5_05 — Round 5 Root-Cause Consolidation (`sim-session`, excl. `save_sparse*.rs` & `save_world.rs`)

> **Scope:** `v2/crates/sim-session/src/**` and `v2/crates/sim-session/tests/**`, strictly excluding `src/save_sparse*.rs` and `src/save_world.rs`.
> **Inputs Interrogated (14 reports):**
> - **Primary (6):** `R5_N11.md` (32), `R5_H11.md` (39), `R5_N12.md` (24), `R5_H12.md` (32), `R5_N13.md` (31), `R5_H13.md` (21 in-scope; 2 cross-crate handoffs excluded: `R5_H13 P0-3` [`sim-rules`], `R5_H13 P1-1` [`apps/web`]).
> - **Cross-Cutting `sim-session` Items (8):** `R5_X02.md` (26), `R5_X03.md` (21; excludes `P2-06` `save_world.rs`), `R5_X04.md` (8), `R5_N01.md` (3), `R5_N02.md` (4), `R5_N03.md` (16), `R5_N19.md` (18), `R5_N20.md` (7).
> **Accounting Check:** `RAW_INPUT = 49 + 112 + 78 + 43 = 282` = `ROOT_CAUSES (25 + 40 + 20 + 11 = 96)` + `FALSE_POSITIVES (3)` + `DUPLICATES_MERGED (183)`.
> **Verification Method:** Every finding was read directly against live `v2/crates/sim-session/**`, downstream crates (`sim-combat`, `sim-rules`, `sim-data`, `sim-world`, `sim-story`), live `assets/data/*.json`, and v1 oracle (`C:\Users\xphuo\IdeaProjects\my-game-oracle\src\`). Read-only audit; zero `cargo`/`npm`/git mutations.

---

## Wave 12 Strictly Disjoint Sub-Lane Execution Plan (`5A` / `5B` / `5C`)

| Sub-Lane | Exclusive Writable Paths | P0 | P1 | P2 | P3 | Total RCs |
|---|---|---:|---:|---:|---:|---:|
| **`5A`** | `src/host.rs`, `src/host_commands.rs`, `src/host_frontend.rs`, `src/actions/**` (+ new split files `src/host_hash.rs`, `src/host_io.rs`, `src/host_tests.rs`) | 14 | 15 | 5 | 4 | **38** |
| **`5B`** | `src/worldgen*.rs`, `src/ticker/**`, `src/lifecycle.rs`, `src/god_mode/**`, `src/soak_runner*.rs`, `tests/**` | 6 | 11 | 7 | 2 | **26** |
| **`5C`** | `src/host_dispatch.rs`, `src/host_views.rs`, `src/views/**` (+ new split files under `src/views/`) | 5 | 14 | 8 | 5 | **32** |
| **Total** | **Zero overlapping files across `5A`, `5B`, `5C`** | **25** | **40** | **20** | **11** | **96** |

### Cross-Sub-Lane Interface Contracts (Lock Before Parallel Execution)
1. **`5B` -> `5A` (`ticker/turn_verbs.rs::start_travel_turn_verb`):** Return `Result<u32, (&'static str, String)>` (`Err(("insufficient_stones", ...))` on underfunded flight) so `5A` (`host_commands.rs:483`) surfaces the error cleanly instead of burning a free season.
2. **`5B` -> `5C` (`lifecycle.rs::list_memory_slots_for_host`):** Already implemented at `lifecycle.rs:32`; `5C` switches `host_dispatch.rs:425` & `views/lifecycle.rs:271` to call `build_save_slots_for_host(self.host_uid, self.year, self.season, self.seed)` (preserving `build_save_slots` wrapper if tests call it).
3. **`5A` <-> `5B` (`normalize_storyteller_preset`):** Keep canonical implementation in `5B` (`ticker/helpers_cycles.rs:11`, exported as `pub(crate)`), and have `5A` (`actions/observer.rs:20`) re-export/call it instead of duplicating it.
4. **`5A` <-> `5C` (Typed `PersonRecord` fields):** Both `5A` writers (`actions/turn_cult.rs`, `actions/dao_helpers.rs`, `actions/world_misc*.rs`) and `5C` readers (`views/lifecycle_codex.rs`, `views/dao_helpers.rs`, `views/fight_companions.rs`, `views/fight_compile_beast.rs`, `views/character_sheet.rs`, `views/craft_abode.rs`) migrate to typed fields (`hoa_than_root_tier`, `avatar_way_id`, `bonus_mastery_points`, `family_id`, `origin`, `gp_access_toggles`, `si_chosen_tag`, `prep_choice_presets`, `bare_attempts`) with legacy read fallback to `extras` on v1 imports.
5. **`5A` -> `5C` (Tribulation boss & replay visibility):** `5A` (`actions/turn_cult_trib.rs` / `host_commands.rs`) records `boss_id` and stores the last tribulation wave `FightPlaybackView` under a deterministic ID (`"trib_<year>_<season>"`) in `host.practice_fights` + `p.extras["last_tribulation_result"]`; `5C` (`views/lifecycle.rs:425,463`) reveals `boss_id` and `replay_fight_id` ONLY when a tribulation has resolved (`pending == true` or matching `last_tribulation_result`), preserving pre-tribulation boss secrecy.
6. **`5A` -> `5C` (Map lenses & Observer flag):** `5A` (`host_frontend.rs:199`) allows all 10 canonical v1 lenses (`sect_realms`, `qi_density`, `population`, `tax_base`, `wars`, `trade`, `danger`, `sects`, `biomes`, `calamity` — matching `apps/web` + v1 oracle); `5C` (`host_views.rs:34,195,355`) bundles parameters into `MapSnapshotParams<'a>` (removing the banned `#[allow]`), accepts `observer_mode: bool`, and computes real `metric_norm` for every lens.
7. **`5A` -> `5B` (`ticker/runtime.rs::share_host_graphs`):** `5B` removes `#[allow(dead_code)]` at `ticker/runtime.rs:167`; `5A` calls `self.ticker.share_host_graphs(...)` inside `SimHost::attach_game_data` so `DaoDoGraph`/`MasteryIndex` are built once per `SimHost`.

---

## Files Near 780 LOC Requiring Split

`v2/tools/v2_check.py` enforces a hard **780 non-blank/total LOC** ceiling (`gate_sizes`). Every file below `<= 25` lines of headroom **MUST** be split before or during Wave 12 fixes:

| File | Current LOC | Headroom | Sub-Lane | Mandatory Split Plan |
|---|---:|---:|---|---|
| `src/host.rs` | **779** | **1** | `5A` | **MUST SPLIT IMMEDIATELY:** Extract `recompute_sim_hash` -> `src/host_hash.rs` (~140 LOC) AND inline `#[cfg(test)]` -> `src/host_tests.rs` (~165 LOC; also eliminates `host.rs:619` Clippy deny). Drops `host.rs` to ~475 LOC. |
| `src/views/fight_compile.rs` | **771** | **9** | `5C` | **MUST SPLIT IMMEDIATELY:** Extract `COMBAT_ENV_CACHE` + `CompileGraphs` + `build_full_sheet` (sheet-only path!) -> `src/views/fight_compile_sheet.rs` (~230 LOC). Drops `fight_compile.rs` to ~540 LOC. |
| `src/host_commands.rs` | **769** | **11** | `5A` | **MUST SPLIT IMMEDIATELY:** Extract save/load/import/TTD2/hash helpers (`import_godot_json_bytes`, `load_ttd2_bytes`, `save_ttd2_bytes`, `hash_json_value`) -> `src/host_io.rs` (~220 LOC). Drops `host_commands.rs` to ~550 LOC. |
| `src/views/mod.rs` | **763** | **17** | `5C` | **MUST SPLIT BEFORE EDITS:** Extract portrait catalog/resolution (`PORTRAITS_JSON`, `resolve_portrait_path*`, `portrait_cast_base_stage`, `portrait_age_stage`) -> `src/views/portraits.rs` (~240 LOC). Drops `views/mod.rs` to ~520 LOC. |
| `tests/wave7a1_combat_trib_dao.rs` | **759** | **21** | `5B` | **WATCH / SPLIT IF ADDING TESTS:** Split tribulation vs Dao Do assertions into `tests/wave7a1_dao_do.rs` if adding regressions. |
| `src/views/character.rs` | **758** | **22** | `5C` | **MUST SPLIT IF ADDING FIELDS:** Extract `build_inventory` (~190 LOC) -> `src/views/character_inventory.rs`. Drops `views/character.rs` to ~565 LOC. |
| *Watch List (715–735 LOC)* | | | | `src/worldgen_topo.rs` (733, `5B`), `src/god_mode/ops_npc.rs` (733, `5B`), `src/god_mode/ops_world_sects.rs` (724, `5B`), `src/actions/world_misc_ops.rs` (723, `5A`), `src/ticker/turn_verbs.rs` (722, `5B`), `src/worldgen_history.rs` (722, `5B`), `src/actions/dao.rs` (720, `5A`), `src/actions/refining.rs` (717, `5A`). Split any file that would cross 760 LOC during Wave 12 edits. |

---

## Unapproved `#[allow(...)]` & Lint Violations Audit

| File:Line | Attribute / Violation | Gate Status | Sub-Lane | Required Action |
|---|---|---|---|---|
| `src/host_views.rs:34` | `#[allow(clippy::too_many_arguments)]` on `build_map_snapshot_with_watched` | **UNAPPROVED — FAILS `v2_check.py banned`** | `5C` | Refactor to take `MapSnapshotParams<'a>` struct; delete `#[allow]` (`RC505-P0-21`). |
| `src/views/fight_compile_loadout.rs:229` & `:577` | `#[allow(clippy::too_many_arguments)]` on duplicate `finalize_build_json_extras` | **UNAPPROVED — FAILS `v2_check.py banned` + `E0428`** | `5C` | Delete duplicate block at `:575-633`, refactor `:230` to take `BuildExtras` struct; delete both `#[allow]` (`RC505-P0-21`). |
| `src/views/observer_god.rs:291` | `build_observer_dashboard` has **8 arguments** (exceeds Clippy default limit of 7) | **FAILS `cargo clippy -D warnings`** | `5C` | Refactor to take `ObserverDashboardParams<'a>` struct (`RC505-P1-39`). |
| `src/ticker/helpers_cycles.rs:281` | `uniq.sort_unstable()` | **DENY (`clippy::disallowed_methods`, `v2/clippy.toml:46`)** | `5B` | Replace with `uniq.sort()` (`RC505-P0-15`). |
| `src/host.rs:619` | `std::fs::read_to_string(&path)` inside `#[cfg(test)]` | **DENY (`clippy::disallowed_methods`; no test exemption in `clippy.toml`, `#[allow]` banned by `v2_check.py`)** | `5A` | Use `std::fs::File::open` + `std::io::Read::read_to_string` (matching `tests/lifecycle_saves.rs:20`) and extract tests to `src/host_tests.rs` (`RC505-P0-01`). |
| `src/ticker/runtime.rs:167` | `#[allow(dead_code)]` on `share_host_graphs` | Rustc lint suppression masking duplicate 8,066-node graph rebuilds | `5B` (+`5A` call) | Wire `share_host_graphs` from `SimHost::attach_game_data` and remove `#[allow(dead_code)]` (`RC505-P3-06`). |
| `tests/perf_ratchet.rs:9` & `tests/soak_35_checks.rs:3` | `#![allow(clippy::disallowed_types, clippy::disallowed_methods)]` | **APPROVED** in `v2/tools/v2_check.py:85-98` (`APPROVED_CLIPPY_ALLOWS`) | `5B` | Compliant as-is (optional P3 cleanup: narrow from crate-wide to function-level if desired, updating `v2_check.py` only if needed). |

---

## P0 Root Causes (25 Verified — Compile/Lint Blockers, Exploits, Data Corruption, & 100% Broken Core Systems)

### RC505-P0-01 `[5A]` — Hard Compile Errors (`E0061`, `E0432`) & Clippy-Deny (`disallowed_methods`) in `5A`
- **Locations:** `src/actions/abode_formations.rs:83`, `src/actions/observer.rs:494`, `src/actions/refining_talisman_ops.rs:10`, `src/host.rs:619`.
- **Merged Sources:** `R5_X02 P0-04` (primary), `R5_N03 P0-03`, `R5_X03 P0-09` (talisman part), `R5_N11 P1-14`.
- **True Root Cause:**
  1. `sim_rules::dao::capability_param_f64` requires 4 arguments `(gd, cap_id, key, default)`, but `abode_formations.rs:83` and `observer.rs:494` pass only 3 (`E0061`).
  2. `refining_talisman_ops.rs` is a submodule of `refining_talisman` (`refining_talisman.rs:11`), which is a submodule of `refining` (`refining.rs:18`); line 10 writes `use super::VALID_UTILITY_CONTEXTS;` instead of `use super::super::VALID_UTILITY_CONTEXTS;` (`E0432`).
  3. `host.rs:619` calls `std::fs::read_to_string(&path)` inside `#[cfg(test)]`; `v2/clippy.toml` has no test exemption for `disallowed-methods` and `v2_check.py` forbids adding an unapproved `#[allow]`.
- **Fix Spec:** Pass `2.0` as the 4th argument at `abode_formations.rs:83` and `observer.rs:494`; change `refining_talisman_ops.rs:10` to `use super::super::VALID_UTILITY_CONTEXTS;`; replace `std::fs::read_to_string` in `host.rs:619` with `std::fs::File::open` + `std::io::Read::read_to_string` when moving inline tests to `src/host_tests.rs`.

### RC505-P0-02 `[5A]` — `PassSeason` Bypasses Modal, Death, and Observer Guards in Non-Detached Observer Mode
- **Location:** `src/host_commands.rs:35-55`.
- **Merged Sources:** `R5_N11 P0-01` (primary), `R5_H11 P1-1`.
- **True Root Cause:** When `self.observer_mode == true && !self.session.player_id.is_empty()`, sending `Command::PassSeason { observer_only: false }` computes `embodied = false` (skipping `pending_blocker_reply()` and `life_over` checks) AND `eff_observer = false` (advancing the embodied player character as a normal mortal turn!).
- **Fix Spec:** Set `let eff_observer = observer_only || self.observer_mode || self.session.player_id.is_empty();`. When `!eff_observer`, enforce `pending_blocker_reply()` and `life_over` unconditionally; when `self.observer_mode && !observer_only`, either force `eff_observer = true` or reject with `"observer_mode_active"` matching v1 `game_session.gd`.

### RC505-P0-03 `[5A]` — `UseItem` Applies Pill/Treasure Effects Before Validating `qty > 0.0 && qty.is_finite()` (Infinite Free Consumption Exploit)
- **Location:** `src/actions/turn_cult.rs:124-165`.
- **Merged Sources:** `R5_N11 P0-05` (primary), `R5_H11 P0-6`, `R5_X03 P1-10` (use_item part).
- **True Root Cause:** `handle_use_item` invokes `apply_real_pill_effect` / `apply_real_treasure_effect` BEFORE checking `qty.is_finite() && qty > 0.0` and before removing/decrementing the item, allowing infinite free effects from 0-qty or NaN-qty items and leaving mutated player state on error.
- **Fix Spec:** Validate item ownership, `!is_destroyed`, `!reserved`, `!consigned`, and `let qty = it.qty.unwrap_or(1.0); if !qty.is_finite() || qty <= 0.0 { return Err(("empty_item", ...)); }` strictly BEFORE `match kind`, and only mutate player state + decrement/delete atomically after validation succeeds.

### RC505-P0-04 `[5A]` — `dao_glimpse_slip` Ignores Item's Bound `way_id` (Arbitrary 301-Way Exploit), Consumes Realm Glimpse Slot, and Omits First-Time Dao Resonance
- **Location:** `src/actions/turn_cult_treasures.rs:14, 475-549`.
- **Merged Sources:** `R5_N11 P0-04` (primary), `R5_H11 P1-10`, `R5_N03 P1-09`, `R5_N03 P3-03` (slip part).
- **True Root Cause:** `apply_real_treasure_effect` binds `_item` unused and reads arbitrary caller-supplied `target_id` instead of `item.extras["way_id"]` (letting any player unlock any of 301 Ways with any slip and breaking attuned slips); gates on & consumes the natural realm glimpse slot via `glimpse_slot_key` instead of `"slot_key": "slip"`; hardcodes a 1-card offer instead of rolling normal offers with Card #1 pinned to `way_id`; omits first-time Dao Resonance (`+1 tree_points` tracked by `dao_slip_res:<way_id>`); calls dead `way_rival_conflict(..., wg.start_id)`.
- **Fix Spec:** Read `bound_way = item.extras.get("way_id").and_then(Value::as_str)` (rejecting unbound/mismatched `target_id` unless item is unattuned and validated); if `bound_way` is already unlocked, award first-time Resonance (`+1 tree_points`, mark `dao_slip_res:<way_id>`) or repeat `repeat_tu_vi_frac` / `repeat_tam_ma_delta` from `items_treasures.json`; otherwise open `pending_way_glimpse` with `"slot_key": "slip"` and Card #1 pinned to `bound_way` without consuming the realm glimpse slot; remove dead `rival_conflict(..., wg.start_id)`.

### RC505-P0-05 `[5A]` — `resolve_event_choice_cmd` Silently Drops `root_lethal`, `pending_ascension`, `pending_unseal`, and `p.extras["pending_dao_glimpse"]`
- **Location:** `src/actions/story.rs:111-178`.
- **Merged Sources:** `R5_N11 P0-06` (primary), `R5_H11 P1-6`, `R5_X03 P1-06`.
- **True Root Cause:** After `resolve_event_choice` returns `ResolveOutcome`, `resolve_event_choice_cmd` handles `mercy_offer` and `pending_story`, completely ignoring `out.root_lethal` (player survives lethal event outcomes!), `out.pending_ascension` (ascension victory silently dropped!), `out.pending_unseal`, and `p.extras["pending_dao_glimpse"]` (event-granted Dao Glimpses never surface as `session.pending_way_glimpse`).
- **Fix Spec:** Handle all 4 signals right after `resolve_event_choice`: (1) if `out.root_lethal`, invoke `end_player_life(pid, cause, ctx)`; (2) if `out.pending_ascension`, record ascension victory, credit Ascension Karma, and set `life_over = true` / `playthrough_status = "ended"` (or succession if Continue mode); (3) consume `p.extras.shift_remove("pending_dao_glimpse")` and open `session.pending_way_glimpse`; (4) handle or explicitly log/clear `out.pending_unseal` per v1 retired-rule-6 semantics.

### RC505-P0-06 `[5A]` — Herb Plot Forgery Exploit, Free Wild-Only Replant, Seed Destruction on `plot_occupied`, and Broken Item-Backed Herb Harvest/Plant
- **Locations:** `src/actions/abode_herbs.rs:173-233`, `src/actions/economy_craft.rs:480, 544-644`.
- **Merged Sources:** `R5_N11 P0-07` (primary), `R5_H11 P0-3`, `R5_H11 P0-4`, `R5_H11 P1-13`, `R5_X03 P1-10` (herb part), `R5_X04 P0-06`, `R5_N19 P0-3`, `R5_N19 P1-13`, `R5_N19 P1-11` (economy_craft part).
- **True Root Cause:**
  1. `op_harvest_and_replant` (`abode_herbs.rs:212-227`) creates the harvested `old_herb` item using `replant_herb`'s `hdef.name` and `hdef.base_value` (cheap herb -> 20,000 LT rare herb forgery!).
  2. Skips `missing_seed` when `owned_seed_iid.is_none() && seed_cost <= 0.0` (free wild-only herb replanting!).
  3. `migrate_or_insert_herb_plot` blindly overwrites `herb_plots[idx]`; checks hardcoded realm cap `&[3,4,5,6,6]` before owned seed; aborts harvest on replant failure; burns LT instead of paying local market pool; skips `home_market_access`/`HerbFit`; `find_usable_seed` accepts harvested `"herb"` items.
  4. `handle_plant_herb` (`economy_craft.rs:480,544-595`) rejects rented residences (`abode_grade == None` while `extras["residence_grade"] > 0`), consumes `seed_iid` BEFORE checking `plot_occupied` (destroying the seed!), and ignores item-backed `db.items` plots.
  5. `handle_harvest_herb` (`economy_craft.rs:598-644`) ONLY reads `p.extras["herb_plots"]`, returning `invalid_plot` on 100% of v1/Y200 item-backed planted herbs (`ItemRecord { kind: "herb", plot: Some(idx) }`), and skips `plot.is_null()`.
- **Fix Spec:** Unify herb plots on canonical item-backed `ItemRecord` storage (migrating legacy `extras["herb_plots"]` read-through once). In `handle_plant_herb`, accept rented `extras["residence_grade"] >= 1`, validate `plot_index` occupancy across BOTH `db.items` (`plot == Some(idx)`) and `herb_plots` BEFORE consuming any seed/LT. In `handle_harvest_herb`, resolve item-backed plots first (clearing `it.plot = None`, setting `qty = Some(1.0)`), then legacy `herb_plots`. In `op_harvest_and_replant`, look up `old_hdef` for harvested item name/value, enforce `missing_seed` whenever `owned_seed_iid.is_none() && (seed_cost <= 0.0 || !has_market_access)`, complete harvest before attempting replant, transfer seed cost to local market pool (`Holder::Pool`), and exclude harvested `"herb"` items from `find_usable_seed` unless explicitly transplanting.

### RC505-P0-07 `[5A]` — `op_fund_building` Drains Sect Treasury (Not Player Purse) for Unlimited Free Standing, Contribution, and Uncapped Instant Buildings
- **Location:** `src/actions/abode_formations.rs:248-395`.
- **Merged Sources:** `R5_N11 P0-08` (primary), `R5_H11 P2-2`.
- **True Root Cause:** `op_fund_building` transfers LT out of `Holder::Sect(sid)` instead of `Holder::Player` while awarding personal standing and uncapped `contrib_gain = (cost / 20.0).max(5.0).round()`, applies zero `max_level` ceiling, costs 0 seasons, completes instantly, and skips track surcharge, slot cap, prerequisite, and `ruined` checks.
- **Fix Spec:** Debit `Holder::Player` (unless player is sect head explicitly spending sect treasury without personal contribution farming, matching v1 `province_buildings.gd`); enforce `max_level`, province slot cap, prerequisites, `ruined` repair rules, track-surcharge pricing from `province_buildings.json`, seasonal budget / construction queue, and cap contribution gains per v1 rules.

### RC505-P0-08 `[5A]` — `sects_shop` Makes Scripture Pavilion Công Pháp Learning & All Non-Diagram Treasury Items 100% Unreachable
- **Location:** `src/actions/sects_shop.rs:41-125, 269`.
- **Merged Sources:** `R5_N11 P0-09` (primary), `R5_H11 P0-2`, `R5_X04 P0-08`, `R5_X04 P1-10` (sects_shop tier part).
- **True Root Cause:** `sects_shop.rs` gates BOTH `learn_manual_cmd` and `buy_item_cmd` exclusively on `gd.sects_teaching.sects`, which contains 170/170 combat diagrams and 0 Công Pháp/pills/herbs/talismans — completely ignoring `gd.sects_teaching.cong_phap` (50 sects' manuals, already loaded in `sim-data/src/defs_meta.rs:36`!) and sect treasury inventory items! It also stores 1-based `tier` (`:97,115`), omits per-season dedup & expelled/hostile guards, and double-charges LT + contribution.
- **Fix Spec:** In `learn_manual_cmd`, resolve Công Pháp entries from `gd.sects_teaching.cong_phap[sect.key]` (respecting rank gate and contribution cost from `sects_teaching.json`) alongside diagrams from `gd.sects_teaching.sects[sect.key]`. In `buy_item_cmd`, resolve treasury shop items (pills, herbs, talismans, materials, manuals) from `db.items_by_owner(&format!("sect:{sid}"))` / sect treasury catalog, enforce hostile/expelled & per-season purchase gates, charge single canonical price (contribution OR LT per item type), and store 0-based `tier` matching `sim-rules`/`sim-combat`.

### RC505-P0-09 `[5A]` — `handle_craft` Uses `herbs::equivalents_at` Instead of `herbs::value_at` (10x–500x Herb Over-Consumption) & Alchemy Formula Drift
- **Location:** `src/actions/economy_craft.rs:40-48, 138, 207-272`.
- **Merged Sources:** `R5_X02 P0-07` (primary), `R5_X02 P1-13` (alchemy part), `R5_H11 P2-5`, `R5_X03 P2-04`, `R5_H11 P2-7` (economy_craft part).
- **True Root Cause:** `handle_craft` sums herb contribution using `herbs::equivalents_at` (which divides by `base_value`, shrinking herb credit 10x–500x) instead of `herbs::value_at` (as `items_recipes.json` Formula B requires); uses raw `hoa`/`ngo_tinh` instead of `LinhCan`/`StatSheet` effective values; has off-by-one `skill_lv + 1 < recipe.min_level`; hardcodes `gp_bonus = 8.0` and reads nonexistent `"seat_craft_divider_pts"`; applies the single luckiest roll `best_quality` to the entire stacked batch instead of per-brew quality buckets.
- **Fix Spec:** Replace `equivalents_at` with `value_at` at `economy_craft.rs:138`; feed full `StatSheet` effective `ngo_tinh`/`hoa_purity`/`alchemy_success`/`alchemy_yield` and real `KilnTerms` from `gd.great_projects`; fix skill check to `skill_lv < recipe.min_level`; bucket batch output items by each brew's rolled quality instead of promoting the whole batch to `best_quality`.

### RC505-P0-10 `[5A]` — `op_named_forge` & `op_buy_shadow_lot` Write `"stat"` Instead of `"key"` in `ItemRecord.modifiers` (100% Modifier Drop) & Serialize `arts`/`wards` as Objects
- **Locations:** `src/actions/refining.rs:588-615`, `src/actions/world_misc_auction.rs:321-360`.
- **Merged Sources:** `R5_X02 P0-08` (primary), `R5_X04 P1-10` (world_misc_auction tier part).
- **True Root Cause:** Both `op_named_forge` and `op_buy_shadow_lot` emit `json!({"stat": md.key, "value": md.value})` into `ItemRecord.modifiers`, whereas `sim_rules::items::all_lines` and `fight_compile_gear.rs:277` read `"key"`, silently dropping 100% of named-artifact modifiers! Both also serialize `arts`/`wards` as JSON objects instead of ID strings, and `op_buy_shadow_lot` omits `attack`/`defense` and sets 1-based `tier: grade.clamp(1, 5)`.
- **Fix Spec:** Emit canonical `{"key": md.key, "value": md.value, "scope": md.scope}` in `modifiers`, extract string IDs for `arts`/`reserve_arts`/`wards`, populate `attack`/`defense` from `combat_bases`/`items_artifacts` scaled by tier & grade, and store 0-based `tier` (`0..=4`).

### RC505-P0-11 `[5A]` — `refining_sealing` (`seal_phu_bao`) Destroys Escrowed LT on Error, Prints LT on Failed Burn, ~3,600x Underpriced, Skips Odds/Exhaustion, & Creates Ghost Jobs
- **Location:** `src/actions/refining_sealing.rs:50-380`.
- **Merged Sources:** `R5_H11 P0-5` (primary), `R5_X02 P0-09`, `R5_N11 P1-08`, `R5_H11 P2-8`, `R5_X03 P1-09` (sealing part).
- **True Root Cause:**
  1. `op_multi_begin` charges flat `75 LT` (~3,600x below v1 `phu_bao_ink_frac * V_mat * mat_mult`), picks `seasons.first()` for all tiers, auto-picks the first talisman without art/materials, and swallows a failed `ledger.burn` while still writing `reserved_ink` (cancelling then mints/refunds free LT!).
  2. `op_multi_step` clears `p.sealing_job` BEFORE validating `target_iid_s`, destroying all escrowed LT on failure; succeeds 100% deterministically with no odds roll, no XP, no `sealing_exhaustion_seasons`, no season advance, and `bound = false`.
  3. `op_multi_continue` never checks `is_non_empty_obj` or `paused == true` (mutating `{}` into an active ghost job); `op_multi_end` cancels active sealing jobs; `cancel_sealing_job_inner` clears `it.reserved = Some(false)` without verifying `it.owner_id == Some(pid)`.
- **Fix Spec:** Compute real Phù Bảo sealing ink/material/season costs from `crafting_talismans.json["phu_bao"]` via `sim_rules::crafting::talismans`; propagate `ledger.burn` errors before writing `sealing_job`/`reserved_ink`; validate all items before mutating/clearing `sealing_job` in `op_multi_step`; roll real sealing odds, award `phu_luc` XP (`phu_bao_xp_mult`), apply `sealing_exhaustion_seasons` (`exhaustion_seasons: [4, 2]`), consume season time, and set `bound = true`; require non-empty `paused == true` job in `op_multi_continue`; verify item ownership in `cancel_sealing_job_inner`; block `op_multi_end` from silently aborting active `sealing_job`.

### RC505-P0-12 `[5A]` — `turn_cult_trib.rs` Inverted `sanctuary_prep_mult <= 1.0` Kills Sanctuary Attenuation, Drops Bonus Rest Pulses, & Zeroes `talisman_keep_pct` / Prep
- **Location:** `src/actions/turn_cult_trib.rs:151-318`.
- **Merged Sources:** `R5_X02 P0-06` (primary), `R5_X02 P1-14` (turn_cult_trib part), `R5_X03 P2-05` (talisman deduction part), `R5_N19 P2-10`.
- **True Root Cause:**
  1. Computes `sanctuary_prep_mult = (1.0 - ho_son_lv * 0.03).clamp(0.7, 1.0)` — strictly `<= 1.0`, so `m_eff` sanctuary attenuation (which requires `> 1.0` divisor per `tribulation_rules`) is 100% dead AND reads wrong GP (`ho_son` instead of `tinh_that`!).
  2. Reads nonexistent `tribulation_bonus_rest_pulses` instead of `sanctuary_bonus_rest_pulses`, and omits `wave_raw_m_eff` / `sanctuary_m_eff_floor`.
  3. Hardcodes `talisman_keep_pct = 0.0`, `offense_prep = None`, `defense_prep = None`, `setup_h = 0`; auto-arms the first `is_phu_bao` ignoring `slotted_phu_bao`, safety latch, `blind_auto_arm`, and `reserved`; deducts talismans ignoring `ded.tier`, `reserved`, and `consigned`.
- **Fix Spec:** Source sanctuary prep mult (`> 1.0`) and `sanctuary_bonus_rest_pulses` from `tinh_that` GP + `abode` formation rules; pass `sanctuary_m_eff_floor` & `wave_raw_m_eff`; wire `sheet.total("talisman_keep_pct")`, `offense_prep`/`defense_prep`, and `setup_h` from player's fight prep; arm Phù Bảo strictly from validated `person.slotted_phu_bao` respecting `phu_bao_safety_latch`/`reserved`/`consigned`; match `ded.tier` and skip `reserved`/`consigned` when deducting talismans.

### RC505-P0-13 `[5A]` — `succeed_life_cmd` Infinite Discovery Karma Exploit, Broken Mode/Status Gates, & `by_clan`/Beast Orphan Ordering
- **Location:** `src/actions/story_life.rs:172-326`.
- **Merged Sources:** `R5_N11 P0-03` (primary), `R5_H11 P1-5`, `R5_X03 P1-03` (sim-session side), `R5_X03 P2-09` (story_life origin part).
- **True Root Cause:**
  1. Never resets `k_new_this_life`, `recognition_used`, `co_duyen_used`, or `season_time_used` on succession (same codex discoveries credit Karma infinitely across generations!).
  2. Checks `matches!(playthrough_mode, "continue" | "sandbox")` (rejecting corrupted `"mortal"`, wrongly allowing `"sandbox"`, and skipping `playthrough_status == "succession"` required by v1 `session_succession.gd:770`).
  3. Clears `pending_perk_offer` instead of rolling successor perks, reads `p.extras.get("origin")` instead of typed `p.origin`, and calls `settle_heir_estate` before `switch_player` (which corrupts `db.by_clan` and orphans inherited beasts' `owner_id` — paired with `sim-story` handoff).
- **Fix Spec:** Enforce `playthrough_mode == "continue" && playthrough_status == "succession"`; reset `k_new_this_life = 0`, `recognition_used = 0`, `co_duyen_used = 0`, `season_time_used = 0.0`, and `playthrough_status = "active"`; read typed `p.origin`; update inherited beasts' `owner_id` to `new_pid` and invoke `ctx.db.switch_player(Some(next_pid))` cleanly without premature `is_player` mutation; roll successor perk offer per v1 `session_succession.gd:832`.

### RC505-P0-14 `[5A]` — Post-Death Detach Softlock, `"one_life"` -> `"mortal"` Corruption, & Second-Step Detach Bypass in `SetObserverMode`
- **Locations:** `src/actions/observer.rs:31-104`, `src/actions/mod.rs:420`.
- **Merged Sources:** `R5_N20 P0-02` (primary), `R5_N11 P1-03`, `R5_H11 P2-4`, `R5_X04 P1-11`.
- **True Root Cause:**
  1. When `session.life_over == true`, `set_observer_mode(enabled=true, detach=true)` still runs blocker checks (`observer.rs:41-72`), rejecting detach if any stale mortal modal or `sealing_job` existed at death -> 100% softlock when player has no heirs/Karma or is in `one_life`.
  2. When leaving observer mode (`enabled=false`), line `94` writes `session.playthrough_mode = "mortal"` — overwriting `"one_life"` or `"continue"` (which breaks `succeed_life_cmd` with `continue_not_enabled` and breaks `one_life` achievement rules!).
  3. Second-step `set_observer_mode(enabled=true, detach=true)` while already `observer_mode == true` skips blocker checks & leaks `sealing_job` without calling `cancel_sealing_job_inner`, and detaching omits auto-watching `prev` on `watched_targets`.
- **Fix Spec:** Preserve original `playthrough_mode` (`"one_life"` / `"continue"` / `"sandbox"`) instead of mutating to `"mortal"` (use `observer_mode: bool` + detached `player_id.is_empty()` for observer state). When `session.life_over && detach`, clear stale mortal modals and cancel `sealing_job` instead of rejecting detach. When `!life_over && detach` (including second-step detach), enforce blocker checks, run `cancel_sealing_job_inner`, and auto-watch `prev`.

### RC505-P0-15 `[5B]` — Compile Error (`E0583` Missing `#[path = "helpers_player.rs"]`) & Clippy-Deny (`uniq.sort_unstable()`) in `ticker/`
- **Locations:** `src/ticker/helpers.rs:27`, `src/ticker/helpers_cycles.rs:281`.
- **Merged Sources:** `R5_N12 P0-1` (primary), `R5_H12 P0-2`, `R5_X03 P0-08`.
- **True Root Cause:** `ticker/helpers.rs:27` declares `mod helpers_player;` without `#[path = "helpers_player.rs"]` (rustc searches `ticker/helpers/helpers_player.rs`, failing `E0583`); `ticker/helpers_cycles.rs:281` calls `uniq.sort_unstable()`, which is denied by `v2/clippy.toml:46`.
- **Fix Spec:** Add `#[path = "helpers_player.rs"]` above `mod helpers_player;` at `ticker/helpers.rs:27`; replace `uniq.sort_unstable()` with `uniq.sort()` at `ticker/helpers_cycles.rs:281`.

### RC505-P0-16 `[5B]` — `mortal_pre_tick` Ignores `season_time_used` (Free Full Cultivation After Full-Season Actions)
- **Location:** `src/ticker/helpers.rs:157-166`.
- **Merged Sources:** `R5_H11 P0-1` (primary).
- **True Root Cause:** `mortal_pre_tick` always awards a full season of cultivation `tu_vi` regardless of `p.season_time_used` (e.g., crafting/forging/exploring consuming `1.0` season still grants 100% cultivation on `PassSeason`).
- **Fix Spec:** Scale passive seasonal cultivation in `mortal_pre_tick` by `let rem = (1.0 - p.season_time_used.unwrap_or(0.0)).clamp(0.0, 1.0);` (skipping cultivation when `rem <= 1e-6`), and reset `p.season_time_used = Some(0.0)` (mirrored to `session.season_time_used`) cleanly at season boundary.

### RC505-P0-17 `[5B]` — `exec_draw_talisman_turn_verb` Rejects All Starter (`requires_pattern: false`) Talismans with `unknown_pattern`
- **Location:** `src/ticker/turn_verbs.rs:489-499`.
- **Merged Sources:** `R5_N19 P0-2` (primary).
- **True Root Cause:** Checks `p.known_talisman_patterns.iter().any(...)` unconditionally without consulting `tdef.fields.get("requires_pattern").and_then(DataVal::as_bool).unwrap_or(false)`, blocking 11 of 12 talisman templates (every starter talisman!) until an unobtainable pattern is learned.
- **Fix Spec:** Look up `tdef = gd.crafting_talismans.talismans.get_by_key(pattern_id)` first; only require `known_talisman_patterns` membership when `requires_pattern == true` (matching `views/craft_abode_workshop.rs:271-279`).

### RC505-P0-18 `[5B]` — Authored Cast Gear, Legendary Relics, & God Mode Named Items Omit `attack`/`defense` (0.0 Stats), Serialize `arts`/`wards` as Objects, & Mis-Key Legendary `named`
- **Locations:** `src/worldgen_cast_builds.rs:159-239`, `src/worldgen_relics.rs:154-215, 386`, `src/god_mode/ops_npc.rs:195-248`.
- **Merged Sources:** `R5_N12 P0-2` (primary), `R5_N12 P1-1`, `R5_H12 P1-5` (named item fields part), `R5_H12 P2-6`.
- **True Root Cause:**
  1. All 3 named-item builders omit `attack` and `defense` completely -> all 2,864 authored cast gear items, 34 legendary relics, and God Mode spawned named items contribute `0.0` combat offense/defense!
  2. All 3 serialize `arts`/`reserve_arts`/`wards` as raw JSON objects instead of ID strings (dropped by `fight_compile.rs`).
  3. `worldgen_relics.rs:386` sets `named = Some(leg.key)` instead of `ndef.id` on 21 legendary relics (`0/34` `leg.key` exist in `gd.combat_items` -> skipped in combat compile and duplicable via `ops_npc::spawn_item`!).
  4. `ops_npc.rs:189-231` also drops `effects` and `reserve_arts`.
- **Fix Spec:** Extract one shared `build_named_item_record(gd, ndef, tier, owner_id)` helper in `5B` (used by `worldgen_cast_builds.rs`, `worldgen_relics.rs`, and `god_mode/ops_npc.rs`) that computes scaled `attack`/`defense` from `items_artifacts.bases` + `tier`/`grade` multipliers, sets `named = Some(ndef.id.clone())`, stores string IDs in `arts`/`reserve_arts`/`wards`, and populates `effects`/`rarity`/`value`/`v_q0`.

### RC505-P0-19 `[5B]` — `god_mode` `op_shatter_sect` Orphans Members/Territories, Destroys Last Active Market, Burns Treasuries Before Cancelling Auctions, & Corrupts Wars/Relations
- **Location:** `src/god_mode/ops_world_sects.rs:535-685`.
- **Merged Sources:** `R5_N12 P0-3` (primary), `R5_N12 P0-4`, `R5_H12 P0-1`, `R5_X03 P2-02` (shatter_sect part).
- **True Root Cause:**
  1. Never disperses surviving members (`s.members` & `db.by_sect(sid)` stay attached to fallen sect; `hq_place.sect_id` & `s.regions` never cleared).
  2. Lacks `last_active_market` guard (can destroy the continent's last active market while minor sects exist).
  3. Burns `Holder::Sect`/`Pool`/`Stash` and deletes `mk:sX` BEFORE calling `cancel_auction`, and only cancels auctions at `hq_id` (missing auctions at other places in the sect's regions!).
  4. Removes `"war"` entries instead of flipping to `"peace"`, drops wars without calling `record_war`, and strands regions unowned without migrating them to a surviving market sect.
- **Fix Spec:** Before any mutation, enforce the `last_active_market` guard. Cancel ALL open/announced auctions across every place belonging to the sect's regions/market BEFORE draining `Pool`/`Stash`/`Sect`. Disperse every living member (`db.set_person_sect(pid, None)`, clear `sect_rank`, set `last_sect_id`/`last_sect_rank`), clear `s.members`/`s.regions`/`hq_place.sect_id`, conclude/record active wars cleanly (setting relation `"peace"` and calling `record_war`), migrate orphaned regions to surviving market sects, and only then burn/transfer remaining treasury funds while maintaining `ledger_gap() == 0`.

### RC505-P0-20 `[5B]` — `lifecycle.rs`: `handle_end_playthrough(true)` Grants Illegal `+25` Ascension Karma & Leaves Retiree Alive; `handle_possess_npc` Leaves Stale `playthrough_status`
- **Locations:** `src/lifecycle.rs:189-249, 273-325`.
- **Merged Sources:** `R5_N11 P0-02` (primary), `R5_X03 P1-08`, `R5_H12 P0-3`, `R5_H11 P1-4`, `R5_N12 P1-7`, `R5_H12 P3-5`.
- **True Root Cause:**
  1. `handle_end_playthrough(retire_peacefully = true)` calls death-karma accounting with `ascended = true` (granting illegal `+25` Ascension Karma on peaceful retirement!), leaves retired player `alive = true` as an NPC (enabling infinite sandbox Karma farming via `PossessNpc -> EndPlaythrough(true)`), omits `cancel_sealing_job_inner`, overwrites `playthrough_mode = "continue"` -> `"observer"`, and contains dead branch `(retire_peacefully || !host.session.life_over)` at `:238`.
  2. `handle_possess_npc` (`:273-325`) NEVER resets `host.session.playthrough_status = "active"`, leaving `"ended"`/`"observer"` so reload via `host.rs:192` flips the player back to observer mode!
- **Fix Spec:** Pass `ascended = false` for `retire_peacefully`; mark retiring player as retired/ended without enabling repeat retirement Karma (record life once and enforce `!retired_once` / non-sandbox karma gate); preserve `playthrough_mode` (`"continue"`/`"one_life"`/`"sandbox"`), clear `sealing_job`, and remove dead branch at `:238`. In `handle_possess_npc`, set `host.session.playthrough_status = "active".to_owned()`, `host.session.life_over = false`, and `host.observer_mode = false`.

### RC505-P0-21 `[5C]` — Hard Compile Errors (`E0428` Dup Functions & 6 `E0432` Imports) + Unapproved `#[allow(clippy::too_many_arguments)]` in `5C`
- **Locations:** `src/views/fight_compile_gear.rs:14, 333/556, 339/562`, `src/views/fight_compile_loadout.rs:14-16, 229-280, 577-633`, `src/views/fight_companions.rs:12`, `src/views/fight_compile_beast.rs:10`, `src/host_views.rs:34`.
- **Merged Sources:** `R5_N13 P0-1` (primary), `R5_N13 P0-2`, `R5_N13 P0-3`, `R5_H13 P0-1`, `R5_H13 P0-2`, `R5_X02 P0-02`, `R5_X02 P0-03`, `R5_X03 P0-09` (views part), `R5_N03 P0-04`, `R5_N03 P0-05`, `R5_X04 P1-01` (3 `sim-session` banned allows).
- **True Root Cause:**
  1. `E0428`: Duplicate `cfg_f` (`:333`, `:556`) & `cfg_f_vec` (`:339`, `:562`) in `fight_compile_gear.rs`; duplicate `finalize_build_json_extras` (`:230`, `:578`) & `minimal_sim_build_json` (`:269`, `:617`) in `fight_compile_loadout.rs`.
  2. `E0432`: 6 unresolved `use super::super::*` imports (`fight_companions.rs:12`, `fight_compile_beast.rs:10`, `fight_compile_gear.rs:14`, `fight_compile_loadout.rs:14-16`) because `views::fight::fight_compile::*` is 3 levels below `views` (`crate::views::*` or `super::super::super::*`).
  3. Unapproved `#[allow(clippy::too_many_arguments)]` at `host_views.rs:34` and `fight_compile_loadout.rs:229,577` fails `v2_check.py banned`.
- **Fix Spec:** Delete duplicate definitions (`fight_compile_gear.rs:556-568`, `fight_compile_loadout.rs:575-633`); rewrite all 4 `fight_*` submodules (and `fight_compile_extra.rs:15`) to import from `crate::views::*` (removing unused `extract_root_state` from `fight_compile_gear.rs`); wrap parameters of `build_map_snapshot_with_watched` (`MapSnapshotParams`) and `finalize_build_json_extras` (`BuildExtras`) into structs and remove all 3 unapproved `#[allow]` attributes.

### RC505-P0-22 `[5C]` — Fatal Combat Compile Crash: `fight_companions.rs` Puts Beast `effects` Inside `companions[]`, Omits `u_ratio` Hook Scaling, & `append_insect_swarms` Omits Insect Hooks
- **Locations:** `src/views/fight_companions.rs:244-264`, `src/views/fight_compile_gear.rs:189-203`, `src/views/fight_compile.rs:627-632`.
- **Merged Sources:** `R5_N13 P0-4` (primary), `R5_N13 P1-7`.
- **True Root Cause:** `fight_companions.rs:260-262` writes `entry["effects"] = Value::Array(hooks)` inside each `companions[]` object, which `sim-combat/src/compiler/build_finalize.rs:453-468` **hard-rejects** (`Err("companions: unknown companion field effects")`) — crashing combat compilation for every fighter with a hooked Spirit Beast! It also passes only `inj_mult` to `compile_beast_hooks` instead of v1's `(if r_b > r_o { sqrt(u_ratio) } else { u_ratio }) * inj_mult` (`fighter_compiler.gd:2516-2518`), and `append_insect_swarms` (`fight_compile_gear.rs:189-203`) omits compiling `sdef["hooks"]` (`fighter_compiler.gd:2652-2658`).
- **Fix Spec:** Return `(Vec<Value>, Vec<Value>)` (`(companions, companion_inline_effects)`) from `collect_companions_json` and append `companion_inline_effects` onto top-level `inline_effects` (`out["effects"]`) in `fight_compile.rs`, NEVER placing `"effects"` inside `companions[]`. Apply v1 `hook_scale = (if r_b > r_o { gmath::sqrt(u_ratio) } else { u_ratio }) * inj_mult`, and compile insect `sdef["hooks"]` into `companion_inline_effects`.

### RC505-P0-23 `[5C]` — 100% Dead Combat Feature: `append_slotted_talismans` Searches Non-Existent `art_id`/`combat_art` Instead of `art_spec` & Omits `reserved`/`consigned`/Power Scaling
- **Location:** `src/views/fight_compile_loadout.rs:423-513`.
- **Merged Sources:** `R5_N13 P0-5` (primary), `R5_H13 P1-4` (talisman part).
- **True Root Cause:** `append_slotted_talismans` queries `tdef.fields.get("art_id").or_else(|| tdef.fields.get("combat_art"))` and emits `{"lib": aid}`, but `assets/data/crafting_talismans.json` defines `art_spec` (0/12 entries have `art_id` or `combat_art`!). Consequently, 100% of slotted combat talismans are silently dropped. It also omits `reserved`/`consigned`/`destroyed_year` guards, `talisman_power_pct` scaling, `default_guard` parsing, `free_slots["talisman"]` overflow, and NPC `talisman_pouch` / `fight_prep` offense/defense compilation (`fighter_compiler.gd:2045-2180`).
- **Fix Spec:** Compile each slotted combat talisman directly from `tdef.fields.get("art_spec")` into an inline `sim-combat` art object matching `sim-combat/src/compiler/raw_art.rs:410-465` (`is_talisman`, `talisman_tier`, `talisman_stock`, `talisman_ward_s`/`dur`, `talisman_cleanse_share`/`curses`, `talisman_template`, `talisman_free_slot`, `talisman_power_pct` scaling, and `default_guard`/user guards); skip `consigned`/`destroyed_year` items (while allowing legitimately slotted talismans once `RC505-P1-07` separates slot state from auction/sealing `reserved`); wire `fight_prep` offense/defense & NPC `talisman_pouch`.

### RC505-P0-24 `[5C]` — 100% Dead Combat Feature: `append_combat_belt_pills` Gates on `eff_json.is_object()`, Dropping 100% of String-Enum `combat_belt` Pills
- **Location:** `src/views/fight_compile_loadout.rs:516-573`.
- **Merged Sources:** `R5_N13 P0-6` (primary), `R5_H13 P1-4` (belt pill part).
- **True Root Cause:** Every `combat_belt` spec in `assets/data/items_recipes.json` stores `"effect"` as a string enum (`"heal_hp_pct"`, `"gain_qi_pct"`, `"cleanse_debuffs"`, `"soul_shield_pct"`) paired with `"trigger"` (`"hp_below"`, `"qi_below"`, `"debuffs_gte"`), `"threshold"`, and `"value"`, yet `append_combat_belt_pills:559` checks `if eff_json.is_object()`, dropping 100% of combat belt pills! It also skips `reserved`/`consigned`/`destroyed_year` checks and quality/potency scaling.
- **Fix Spec:** Port v1 `fighter_compiler.gd:580-638`: filter out `reserved`/`consigned`/`destroyed_year` pills, scale `value` by pill quality & `pill_effect_pct`, map `trigger` to `own.hp_share`/`own.qi_share`/`own.cleansable` conditions (with shared `belt_pill_cd` for multi-slot belts), and emit canonical inline `{id, on: "pulse", limit: {per_fight: 1}, if: conds, do: actions}` effects onto `inline_effects`.

### RC505-P0-25 `[5C]` — `build_quests_state_for` Filters `status != "active"`, Making 100% of `"accepted"`, `"offered"`, `"completed"`, `"failed"`, `"expired"`, & `"abandoned"` Quests Invisible
- **Location:** `src/views/story.rs:89-105`.
- **Merged Sources:** `R5_N20 P0-01` (primary).
- **True Root Cause:** `sim-story/src/quests/service.rs:70,173,294` persists accepted quests with `"status": "accepted"` and `Ask for Work` offers with `"status": "offered"` (never `"active"`), yet `build_quests_state_for:95` discards every record where `status != "active"`. Accepted quests vanish immediately (silently consuming the 3-quest cap), `Ask for Work` offers never appear, and Completed/Failed tabs stay permanently empty.
- **Fix Spec:** Include `"active" | "accepted" | "open" | "orphaned" | "completed" | "failed" | "expired" | "abandoned"` in `active_quests` (preserving real `status`, sorted active/accepted first), and surface player-owned `"offered"` quests into `board_offers` so `Ask for Work` offers can be accepted from the UI.

---

## P1 Root Causes (40 Verified — Major Parity, Conservation, Guard, Attribution & View Defects)

### RC505-P1-01 `[5A]` — Divergent `retire_peacefully` / `end_playthrough` in `actions/world_misc.rs` & Random-NPC Fallback
- **Location:** `src/actions/world_misc.rs:45-120`.
- **Merged Sources:** `R5_H11 P1-3` (primary). *(Also addresses `world_misc.rs` side of `R5_N11 P0-02`.)*
- **True Root Cause:** `actions/world_misc.rs` implements a parallel `retire_peacefully` path that hardcodes `playthrough_status = "ended"`, leaves `player_id` attached and `observer_mode = false`, skips Karma/cleanup, and `handle_world_misc_op` uses `resolve_person_id(None)` (falling back to a random living NPC when detached!).
- **Fix Spec:** Require `session.player_id` strictly (no random-NPC fallback in mutation ops) and route `world_misc` retirement/end-playthrough straight through `crate::lifecycle::handle_end_playthrough` so one authoritative code path owns lifecycle transitions.

### RC505-P1-02 `[5A]` — Breakthrough Skips Season & 120 Hooks on Tribulation Win, Zeroes Sanctuary/Protector Inputs, & Splits `hoa_than_root_tier`/`bare_attempts` in `extras`
- **Locations:** `src/host_commands.rs:129-160`, `src/actions/turn_cult.rs:353-462`, `src/actions/turn_cult_trib.rs:35-81, 356-365, 473-525`.
- **Merged Sources:** `R5_N11 P1-13` (primary), `R5_H11 P2-3`, `R5_X03 P1-05`, `R5_N03 P1-08`, `R5_N03 P2-07`, `R5_X03 P1-13` (turn_cult part), `R5_X02 P3-03`. *(Also addresses `turn_cult` parts of `R5_X02 P1-05`, `R5_X02 P1-14`, `R5_X03 P2-05`.)*
- **True Root Cause:**
  1. When tribulation wins open `pending_tribulation_reward`, `host_commands.rs:144` sees `modal_open == true` and skips both `step_with_observer(false, "", None)` and `on_breakthrough`/`on_realm_enter` (silencing 120 authored hooks/stories); `ChooseTribulationReward` never runs them afterward.
  2. `attempt_breakthrough` (`turn_cult.rs:353,378-391`) hardcodes `tinh_that_pp = 0.0`, `pavilion_backlash_mult = 1.0`, `protector = None`; lines `416-462` only record `hoa_than_root_tier` and reset `bare_attempts`/`talisman_used` inside `if out.deferred` (skipped when `!out.deferred`), write `p.extras["hoa_than_root_tier"]` instead of typed `p.hoa_than_root_tier`, and remove `extras["bare_attempts"]` instead of resetting typed `p.bare_attempts = 0`.
  3. `end_player_life` (`turn_cult_trib.rs:35-81`) omits `cancel_sealing_job_inner`, `cleanup_for_detach`, and `playthrough_status = "succession"` (in Continue mode).
- **Fix Spec:** Record `pending_breakthrough_followup` when `modal_open` defers post-breakthrough processing and execute the idle season + `on_breakthrough`/`on_realm_enter` immediately upon `ChooseTribulationReward` resolution (or advance before modal per v1); compute real `tinh_that_pp`, `pavilion_backlash_mult`, and `protector` in `attempt_breakthrough`; move `hoa_than_root_tier` & `bare_attempts`/`talisman_used` resets outside `if out.deferred` using typed `PersonRecord` fields; have `end_player_life` cancel active `sealing_job`, clean up auctions/modals, and set `playthrough_status = "succession"` in Continue mode.

### RC505-P1-03 `[5A]` — `host_commands.rs` Burns Season on Underfunded Travel, Desyncs `session.seed` on Load, & `reset_transient_host_state` Leaks Save Slots
- **Locations:** `src/host_commands.rs:483, 686`, `src/host.rs:171`.
- **Merged Sources:** `R5_H11 P1-2` (primary). *(Also addresses travel part of `R5_N11 P1-13`.)*
- **True Root Cause:** `host_commands.rs:483` computes `max_steps = max_steps.max(0.min(12))` (clamping `0` up to `>= 1` when `start_travel_turn_verb` returns `0` on insufficient stones -> burns a season without traveling or returning error); `load_ttd2_bytes` (`host_commands.rs:686`) restores `self.seed = loaded.seed` without updating `self.session.seed`; `reset_transient_host_state()` (`host.rs:171`) never calls `clear_slots_for_host(self.host_uid)`.
- **Fix Spec:** Match `Result<u32, _>` from `start_travel_turn_verb` (`RC505-P1-19`) and return `Reply::Error` immediately on `Err` without stepping; sync `self.session.seed = loaded.seed as i64` in `load_ttd2_bytes`; call `crate::lifecycle::clear_slots_for_host(self.host_uid)` inside `reset_transient_host_state`.

### RC505-P1-04 `[5A]` — Global Dialogue-Overlay Singleton Clobber on Empty Maps & `release_template_library_duplicates()` Fallback Hazard
- **Locations:** `src/host.rs:154-164`, `src/host_commands.rs:587-605`, `src/actions/story.rs:86-87`.
- **Merged Sources:** `R5_N11 P1-02` (primary), `R5_H11 P1-12`, `R5_N02 P1-4`.
- **True Root Cause:** `install_dialogue_overlays` unconditionally overwrites the process-global `OnceLock<RwLock<...>>` even when called with empty maps (breaking Web/WASM where `SHARED_CORE_DATA_FILES` omits `l10n/{en,zh_CN}/npc_dialogue_lines.json` and clobbering sibling hosts); `attach_game_data` calls `release_template_library_duplicates()` while `actions/story.rs:86-87` can still fall back to `TemplateLibrary::from_game_data(gd)` after stripping.
- **Fix Spec:** Guard `install_dialogue_overlays` to merge/ignore empty overlays (or scope overlays per-`SimHost`), and ensure `actions/story.rs` always uses the cached `TemplateLibrary` captured before `release_template_library_duplicates()` (never rebuilding from stripped `gd`). *(Web asset list fix routed to `apps/web` handoff.)*

### RC505-P1-05 `[5A]` — `host_frontend.rs` Silently Clobbers 5/9 Web & 9/10 v1 Observer Map Lenses and Resets `"2x"` Speed to `"1x"`
- **Location:** `src/host_frontend.rs:190-203`.
- **Merged Sources:** `R5_N11 P1-12` (primary), `R5_H11 P1-11`, `R5_N01 P1-1`, `R5_N01 P2-2`.
- **True Root Cause:** `frontend_block_to_state` allowlists only 4 map lenses (`sect_realms|qi_density|population|tax_base`), silently rewriting the other 5 web / 9 v1 lenses back to `"sect_realms"` (trapping lens cycling!), and allowlists only `"1x"|"4x"|"10x"`, resetting `"2x"` to `"1x"`.
- **Fix Spec:** Expand the map lens allowlist to all canonical v1/web lenses (`sect_realms`, `qi_density`, `population`, `tax_base`, `wars`, `trade`, `danger`, `sects`, `biomes`, `calamity`) and add `"2x"` to the observer speed allowlist (`"1x" | "2x" | "4x" | "10x"`).

### RC505-P1-06 `[5A]` — `actions/story.rs`: `on_defeat_npc` Mis-Gating/Double-Fire, Missing Murder Enforcement, & `advance_stages` Bypassing Stage/Scope/Dao Lu Guards
- **Location:** `src/actions/story.rs:174-177, 201-237, 297-348`.
- **Merged Sources:** `R5_N11 P1-04` (primary), `R5_N11 P1-05`, `R5_H11 P1-7`, `R5_X03 P2-08`. *(Also fixes `_fight_id` from `R5_H11 P3-5`.)*
- **True Root Cause:**
  1. `resolve_event_choice_cmd` gates `on_defeat_npc` on `out.mercy_offer.is_some()` (missing lethal/non-mercy/beast combat wins, falsely firing on non-combat `offer_mercy`, and double-firing on mercy because `choose_mercy_cmd:343` calls `on_defeat_npc` again!).
  2. `choose_mercy_cmd` ignores `_fight_id` and skips witnessed sect-murder standing/enforcement on `"execute"`.
  3. `advance_stages` bypasses `wait_seasons`, `stg.conditions`, `story.scopes["other"]`, `gates.npc` binding, `required_living_scopes`, `anchor_ck`, Dao Lu eligibility, and pacing/firing marks.
- **Fix Spec:** Fire `on_defeat_npc` strictly from real combat victory outcomes (once per defeat, not gated on `mercy_offer`, and without double-firing in `choose_mercy_cmd`); validate `fight_id` and apply witnessed sect-murder penalties on `"execute"` in `choose_mercy_cmd`; enforce all v1 stage gates (`wait_seasons`, `stg.conditions`, `required_living_scopes`, `gates.npc`, `anchor_ck`, Dao Lu) in `advance_stages`.

### RC505-P1-07 `[5A]` — Talisman Guard/Slot/Phù Bảo/Utility Contract Breaks (`refining_talisman_ops`, `economy_craft`, `observer`)
- **Locations:** `src/actions/refining_talisman_ops.rs:1-220`, `src/actions/economy_craft.rs:300-379`, `src/actions/observer.rs:647`.
- **Merged Sources:** `R5_N11 P1-06` (primary), `R5_N11 P1-07`, `R5_N19 P1-5`, `R5_N19 P1-6`, `R5_H11 P3-8`. *(Also fixes talisman slotting part of `R5_X02 P1-13`.)*
- **True Root Cause:**
  1. `handle_slot_talisman` (`economy_craft.rs:344-379`) calls `fight_stock_cap(None, gd)`, filters `k.contains("talisman")` (rejecting `phu_bao`), marks slotted items `reserved = true`, and has NO unslot verb.
  2. `op_set_talisman_guard` rejects all items with `reserved == true` (so 100% of slotted talismans fail `not_owned`!) and rejects `phu_bao`, never updating `slotted_phu_bao["guard_spec"]`.
  3. `op_set_phu_bao_flag` never syncs `slotted_phu_bao["blind_auto_arm"]` and accepts unslotted, 0-charge, reserved, or destroyed Phù Bảo.
  4. `op_toggle_utility_talisman` reads nonexistent `fields["use_kind"|"context"]` instead of `fields["use"]` (`"evade"|"conceal"|"travel"|"breakthrough"`), inverts the `"travel"` guard, and `utility_talisman:*` is never read in travel/event/breakthrough logic.
  5. `set_fight_prep` (`observer.rs:647`) rejects `phu_bao` via `k.contains("talisman")`.
- **Fix Spec:** Stop setting `it.reserved = Some(true)` solely for combat slotting (keep `reserved` for auction/sealing escrow only) and support unslotting (`item_id = None`/empty); pass real `Some(&sheet)` to `fight_stock_cap`; allow `is_phu_bao == Some(true)` across `handle_slot_talisman`, `set_fight_prep`, and `op_set_talisman_guard` (updating `slotted_phu_bao["guard_spec"]`); validate and sync `slotted_phu_bao["blind_auto_arm"]` in `op_set_phu_bao_flag`; read `tdef.fields["use"]` in `op_toggle_utility_talisman`, fix the inverted `"travel"` guard, and wire active `utility_talisman:*` into breakthrough/travel/event bonuses.

### RC505-P1-08 `[5A]` — `actions/refining*.rs`: Kiln Fee on 0-Fuel Recipes, Bypassed `compute_fuel`/`OP_COMMISSION` Exemption, Dropped Odds Inputs, Grade 3->4 Clamp, & Off-by-One Skill Gates
- **Locations:** `src/actions/refining.rs:206, 347, 364, 529, 549, 680-716`, `src/actions/refining_talisman.rs:134, 165-170, 244-249, 295-375`.
- **Merged Sources:** `R5_X02 P1-11` (primary), `R5_X02 P1-12`, `R5_H11 P2-7`.
- **True Root Cause:**
  1. `active_kiln_quote` charges 1 LT fuel + 50 LT fee even on 0-fuel recipes (e.g., breakthrough pills) and reads `gp.extras["use_fee"|"fuel_mult"]` instead of `gd.great_projects` config.
  2. Refining ops bypass `refinery::compute_fuel`, violate the `OP_COMMISSION` kiln exemption, drop `furnace_level_eff`/`refining_success`/`rho`/`gp_craft_divider_pts`, and clamp elevation index to `grade.min(3)` (Grade 3 -> Grade 4 Cực Phẩm yields `1.05x` instead of `1.364x`!).
  3. Off-by-one skill gates (`skill_lv < (req_lv - 1).max(0)`) contradict error messages, and `op_reattune_masterwork_art` omits `require_season_budget`/`season_time_used` and overwrites `it.arts` with `json!([art_id])`.
- **Fix Spec:** Short-circuit kiln fee to 0 when base fuel is 0 and read kiln rules from `gd.great_projects` (fallback `extras` for tests); route all refining ops through `refinery::compute_fuel` & `refine_chance` with full `StatSheet` furnace/refining/rho/divider inputs and `OP_COMMISSION` exemption; allow full `grade` up to `4` in elevation multiplier indexing; fix skill gate to `skill_lv < req_lv`; add season budget consumption and preserve other art entries in `op_reattune_masterwork_art`.

### RC505-P1-09 `[5A]` — `actions/abode_beasts.rs`: `cull_colony` Zombie `0`-Pop / No-Op Clamp, Missing `"maintain"`, `op_open_abode` Wrong-Tile Density, 0-LT Dormant Wake, & Unchecked `op_build_work` Slots
- **Location:** `src/actions/abode_beasts.rs:34, 123-238, 342-375, 578-652`.
- **Merged Sources:** `R5_N11 P1-09` (primary), `R5_N11 P1-10`, `R5_H11 P1-8`, `R5_H11 P2-1`, `R5_H11 P2-9`.
- **True Root Cause:**
  1. `cull_colony` clamps `keep <= 0` to a zombie 0-pop colony and accepts `keep >= pop` as an `ActionAck` no-op instead of strictly enforcing `1 <= keep < pop`.
  2. `VALID_COLONY_MODES` omits v1 `"maintain"`; `set_colony_deploy` and `set_colony_mode` wake dormant colonies for `0 LT` (v1 charges prepaid wake fee & locks re-hibernation for the season).
  3. `op_open_abode` checks terrain & clones `land_density` from current `location_id` instead of target `(tx, ty)`.
  4. `op_build_work` skips `abode_slots_full`, allowing all 12 works in a 2-slot Grade-1 abode.
- **Fix Spec:** Enforce strict `1 <= keep < cur_pop` in `cull_colony`; add `"maintain"` to `VALID_COLONY_MODES`; charge dormant wake fee via `MoneyLedger` & lock re-hibernation in `set_colony_deploy`/`set_colony_mode`; resolve terrain and `land_density` at target `(tx, ty)` in `op_open_abode`; enforce `abode_slots_full` in `op_build_work`.

### RC505-P1-10 `[5A]` — `actions/abode_formations.rs` `op_formation_build` Skips Slot Cap at `abode_grade == 0`, Requires `1.0` Season Budget, & Desyncs `place.qi["abode"]`
- **Location:** `src/actions/abode_formations.rs:58, 95-136`.
- **Merged Sources:** `R5_N11 P1-11` (primary), `R5_H11 P3-7`.
- **True Root Cause:** `op_formation_build` skips `abode_slots_full` and `CaveAbode.can_raise` whenever `p.abode_grade == 0` (e.g., rented residences), reads `p.abode_grade` instead of `home.qi.abode.grade`, demands a full `1.0` season budget, and never syncs raised formation state into `place.qi["abode"]`.
- **Fix Spec:** Resolve authoritative abode grade from `home.qi.abode.grade` (falling back to `p.abode_grade` / `extras["residence_grade"]`), enforce slot caps & `CaveAbode.can_raise` even for grade 0/rented residences, apply v1 fractional season cost, and sync raised formation levels into `place.qi["abode"]`.

### RC505-P1-11 `[5A]` — `actions/dao.rs`, `dao_helpers.rs`, `turn_cult_manuals.rs`: Cap #6 Respec Leak, `WayApply` Modal/Adjacency Bugs, Typed-Field Splits, & Missing `refund_item_tree`
- **Locations:** `src/actions/dao.rs:240-276, 548-638`, `src/actions/dao_helpers.rs:133-135`, `src/actions/turn_cult_manuals.rs:59-85`.
- **Merged Sources:** `R5_N03 P1-04` (primary), `R5_H11 P1-9`, `R5_N11 P2-01`, `R5_N03 P1-03`, `R5_N03 P1-07`, `R5_N03 P3-03`, `R5_X02 P1-07`, `R5_X02 P2-11`. *(Also addresses `dao`/`dao_helpers`/`turn_cult_manuals` parts of `R5_X02 P1-05`, `R5_X03 P1-13`, `R5_N02 P1-2`.)*
- **True Root Cause:**
  1. `respec_subtree` removing Cap #6 leaves `person.second_tech` active and permanently unremovable.
  2. `apply_mastery` (`dao.rs:272-276`) reads `person.extras.get("bonus_mastery_points")` ignoring typed `person.bonus_mastery_points`; `dao_helpers.rs:133-135` writes `p.extras["avatar_way_id"]` instead of typed `p.avatar_way_id`.
  3. `way_apply` (`dao.rs:548-638`) bypasses `glimpse_waiting` modal on already-unlocked Ways, fails `way_can_open` with `not_adjacent` when unlocking a glimpsed Way with `node_id != start_id`, omits `tech_kinds` at `:607`, and calls dead `way_rival_conflict(..., wg.start_id)` at `:612`.
  4. `discard_bound_artifact` (`turn_cult_manuals.rs:59-85`) ignores typed `snap.unique == Some(true)` (hard-deleting unique relics instead of tombstoning `destroyed_year`) and never calls `sim_rules::dao::side_tree::refund_item_tree` (permanently leaking `tree_points`!).
- **Fix Spec:** Unslot `second_tech` whenever Cap #6 is removed in `respec_subtree`; read/write typed `bonus_mastery_points` and `avatar_way_id` (with `extras` fallback on read); enforce `glimpse_waiting` blocker in `way_apply`, auto-open `wg.start_id` when unlocking a newly glimpsed Way on any valid node, pass `tech_kinds`, and drop dead `way_rival_conflict(..., wg.start_id)`; check `snap.unique == Some(true)` and invoke `refund_item_tree` in `discard_bound_artifact` (and any permanent item loss site in `5A`).

### RC505-P1-12 `[5A]` — Black-Market Arbitrage, Swallowed `+ 1e-9` Ledger Errors, & Claim-Box/Watch/Barter/Diplomacy/Petition Bugs
- **Locations:** `src/actions/world_misc_auction.rs:170-260, 435, 527`, `src/actions/abode_beasts.rs:256-265`, `src/actions/world_misc_ops.rs`, `src/actions/world_misc_sect.rs:277`, `src/actions/world_misc.rs:87-96, 174`, `src/actions/sects.rs:230-335`, `src/actions/economy.rs:175, 326-340`.
- **Merged Sources:** `R5_X03 P1-07` (primary), `R5_X03 P1-09`, `R5_X03 P2-03`, `R5_X04 P0-07`, `R5_X04 P1-06`, `R5_N20 P1-08`, `R5_N20 P1-10`.
- **True Root Cause:**
  1. `op_fence_shadow_item` lacks `validate_outbound_item` (allows planted herbs!), `fence_pool_cap_frac`, slippage, market access, and heat; `pay_from_local_market_pool:527` falls back to arbitrary remote market pools with `+ 1e-9` slack; `op_sell_phu_bao:435` double-applies `charge_ratio` on `v_appraised` and inflates via `.max(50)`.
  2. Swallowed `ledger.burn`/`ledger.transfer` errors after `+ 1e-9` balance checks across `abode_beasts.rs:256-265`, `world_misc_ops.rs` (`op_teleport`, `op_commission_gp`, `op_enter_tournament`), `world_misc_sect.rs`, and `sects.rs:230-335` (where `diplomacy_cmd` mutates war/truce BEFORE swallowed `ledger.transfer` and bypasses `diplomacy_action_gated`).
  3. `world_misc.rs:87-96` (`watch_auction`) only inserts into `watched_targets` (never removes, ignores `lot_id`); `world_misc.rs:174` forwards `aux_id` ignoring `target_id` to `op_petition_thien_xu`, which burns 50 LT + 30 CP with zero gameplay effect!
  4. `economy.rs:326-340` (`collect_claim_box_cmd(None)`) collects ONLY at `player.location_id` while `claim_box_count` counts globally; `economy.rs:175` (`barter_commit_cmd`) hardcodes `0, 0` boot (awaiting `sim-api` boot fields).
- **Fix Spec:** Enforce `validate_outbound_item`, `fence_pool_cap_frac`, slippage, and local-only pool payout in `world_misc_auction.rs`; compute Phù Bảo sale price without double `charge_ratio` or `.max(50)` floor; remove all `+ 1e-9` balance slacks and propagate every `ledger.burn`/`transfer` error BEFORE any world mutation; route `sects.rs:diplomacy_cmd` through `diplomacy_action_gated`; implement real Thiên Xu mediation/truce pressure in `op_petition_thien_xu` accepting `aux_id.or(target_id)`; make `watch_auction` toggle and accept `lot_id`; allow `collect_claim_box_cmd(None)` to collect across all player claim boxes (or explicit `auction_id` place); wire barter boot once `sim-api` handoff adds boot fields.

### RC505-P1-13 `[5A]` — `actions/observer.rs`: Formation Board `knows_diagram` Rejects Starter Diagram (`truong_xa`) & `place_diagram_art` Preset Mismatch
- **Location:** `src/actions/observer.rs:218-222, 357-396`.
- **Merged Sources:** `R5_N19 P1-3` (primary).
- **True Root Cause:** `knows_diagram` omits the starter diagram (`starter_diagram_id(gd)`, `"truong_xa"`) when not explicitly listed in `known_diagrams`, and `place_diagram_art` does not seed empty `diagram_preset_foreseen`/`diagram_preset_ambush` from `person.diagram` — contradicting `views/fight.rs:71-112` and rejecting placements shown as valid on the board.
- **Fix Spec:** Allow `diagram_id == starter_diagram_id(gd)` in `knows_diagram`, and clone `person.diagram` into `diagram_preset_foreseen`/`diagram_preset_ambush` when placing an art into an uninitialized preset slot.

### RC505-P1-14 `[5A]` — `actions/turn_cult_treasures.rs`: Missing `recompute_derived`, Missing `already_max`/Cap Checks, & `craft_catalyst` Free Level 1
- **Location:** `src/actions/turn_cult_treasures.rs:210, 235-275, 307-335, 373, 417, 444`.
- **Merged Sources:** `R5_X02 P1-15` (primary), `R5_N11 P2-02`, `R5_H11 P2-6`, `R5_H11 P3-3`.
- **True Root Cause:** `targeted_purity` and `add_element` (new element) mutate `linh_can` without calling `root.recompute_derived(&meta)`; `add_element` (all-5 owned) and `variant_catalyst` lack `already_max` (`>= 100.0`) guards; `abode_vein_core` lacks cap/duplicate/grade checks; `craft_catalyst:444` initializes new skills at `level: 1` (free +1 level); `cleanse_tolerance:210` reports `reset_keys.len()` instead of `reset_keys.len().min(reset_n as usize)`.
- **Fix Spec:** Call `root.recompute_derived(&VariantMeta::from_game_data(gd))` and persist updated `variants` after every `linh_can` mutation; enforce `already_max` (`< 100.0`) on `add_element` & `variant_catalyst`; enforce abode presence/grade/cap on `abode_vein_core`; initialize new skills at `level: 0` before applying catalyst XP/gain; clamp reported cleanse count to `.min(reset_n)`.

### RC505-P1-15 `[5A]` — `actions/world_misc*.rs`: Typed `PersonRecord` Fields Shadowed in `extras` (`si_chosen_tag`, `prep_choice_presets`, `gp_access_toggles`)
- **Locations:** `src/actions/world_misc.rs:167, 357`, `src/actions/world_misc_ops.rs:312`.
- **Merged Sources:** `R5_N02 P1-2` (primary), `R5_X03 P2-09`.
- **True Root Cause:** Wave 11 promoted `si_chosen_tag`, `prep_choice_presets`, and `gp_access_toggles` to typed `PersonRecord` fields (`sim-data/src/records_entities.rs:363,372,378`), but `world_misc.rs` and `world_misc_ops.rs` still read/write them in `p.extras`, causing split-brain on v1 imports and downstream readers.
- **Fix Spec:** Read and write the typed `PersonRecord` fields directly (falling back to `extras` on read only for legacy saves, and removing the duplicate `extras` key on write).

### RC505-P1-16 `[5B]` — `worldgen_history.rs` & `worldgen_player.rs`: Drops 94 `coping` Traits, Writes `clan_id`/`role`/`origin` to `extras`, Drops 120 Dead-Master Ties, Stamps Feuds at `season = 0`, & Skips `allow_taboo`
- **Locations:** `src/worldgen_history.rs:133-209, 554-657`, `src/worldgen_player.rs:206-210`.
- **Merged Sources:** `R5_N12 P1-3` (primary), `R5_N12 P1-4`, `R5_H12 P1-2`, `R5_H12 P1-3`, `R5_N02 P1-5`.
- **True Root Cause:**
  1. `worldgen_history.rs:133-209` drops all 94 authored `coping` traits and writes `role` and `clan_id` ONLY into `extras`, leaving typed `rec.role`/`rec.clan_id = None` (breaking `WorldDb::by_clan` indexing!).
  2. `wire_master_disciple_tie:554-570` skips dead masters and dead disciples, dropping 120 of 1,414 authored `master_id` links.
  3. `hydrate_history_ties:597-603,657` constructs temporary `w_clock = {"season": abs_s}` without `"year"` -> `set_feud` computes `0 * 4 + 0 = 0`, stamping every historical feud at `season = 0`! It also calls `add_pinned` (`allow_taboo = false`) instead of `add_pinned_opts(..., true)`.
  4. `worldgen_player.rs:206-210` writes `extras["origin_id"]` instead of typed `p.origin`.
- **Fix Spec:** Hydrate `coping` into `NpcTraitsRecord.coping`; set typed `rec.role`, `rec.clan_id` (via `db.set_person_clan`), and `p.origin`; wire `master_id` links regardless of `alive` status; populate both `"year": abs_s / 4` and `"season": abs_s % 4` (plus `"season_i"`) in temporary `w_clock` before calling `set_feud`; call `add_pinned_opts(..., true)` for authored history ties.

### RC505-P1-17 `[5B]` — `worldgen_relics.rs` & `worldgen_cast_builds.rs`: Misses 27 Implicit Uniques, Omits `npc_allowed == Some(false)`, Drops 8 Hidden-Slot Relic `slot`s, Wrong Distance/Wild Pool, & Skips `legend_held_chance`
- **Locations:** `src/worldgen_relics.rs:26-100, 216, 285-294, 342-425`, `src/worldgen_cast_builds.rs:140`, `src/god_mode/ops_npc.rs:128`.
- **Merged Sources:** `R5_N12 P1-2` (primary), `R5_H12 P1-4`, `R5_N12 P2-1`, `R5_H12 P2-7`.
- **True Root Cause:**
  1. Unique checks test only `ndef.unique == true`, missing 27 implicitly unique grade-4+ items where `grade + rarity_offset >= unique_rarity_min`.
  2. `worldgen_relics.rs` lacks `ndef.npc_allowed == Some(false)` guard on held legends; `resolve_living_holder` accepts active sects (v1 allows living non-beast people only); `try_equip_relic` ignores sense/slot caps; non-legendary unheld uniques skip `legend_held_chance` & `unique_return_years`.
  3. `resolve_lost_relic_place` omits step 0 (`extra.get("slot")` on 8 hidden-slot relics), uses Manhattan distance over all `db.places` instead of squared Euclidean over `wild_pool`, and `wild_pool` omits 8 of 12 `wild_kinds`.
- **Fix Spec:** Unify unique detection (`is_unique_named(gd, ndef)`) across `worldgen_cast_builds`, `worldgen_relics`, and `ops_npc`; enforce `npc_allowed != Some(false)`, living-person-only `resolve_living_holder`, `legend_held_chance`, and slot/sense caps in `try_equip_relic`; honor `leg.slot` first in `resolve_lost_relic_place`, expand `wild_pool` to all 12 `wild_kinds`, and use squared Euclidean distance.

### RC505-P1-18 `[5B]` — `worldgen_cast_builds.rs` & `worldgen_history.rs`: Hardcoded `0.25` NPC Dao Split, Weak Equip Ordering, Missing `refresh_power`, & Unwired `allocate_npc_masteries_scored`
- **Locations:** `src/worldgen_cast_builds.rs:569, 644-671`, `src/worldgen_history.rs:344, 372`.
- **Merged Sources:** `R5_X02 P1-09` (primary), `R5_H12 P1-5`, `R5_N12 P2-2`, `R5_N03 P2-03`.
- **True Root Cause:** `apply_cast_build:569` hardcodes `0.25` NPC Dao point split without the `c_dao` cap and deducts points even when `way_nodes_open` is already populated; `:644-671` checks `extra_cap` before trying multi-role `eq_cfg.base_slots`, doesn't seed `used_base` from existing `equip_slots`, ignores `EquipSlots::slot_for`, and uses only `bd.roles.first()`; `worldgen_history.rs:344,372` never refreshes `rec.power` after `apply_cast_build`; Wave 11's `allocate_npc_masteries_scored` is never called during worldgen (0 NPCs get Cluster Masteries).
- **Fix Spec:** Read `gd.dao_constants.npc_dao_share` with `c_dao` cap and skip deduction when `way_nodes_open` is non-empty; seed `used_base` from existing `equip_slots`, check all roles via `can_equip_in_slot` before falling back to `"extra"`; call `refresh_power` and `allocate_npc_masteries_scored` after `apply_cast_build`.

### RC505-P1-19 `[5B]` — `ticker/turn_verbs.rs`: `start_travel_turn_verb` Returns `0` on Insufficient Flight Stones Without Returning Error
- **Location:** `src/ticker/turn_verbs.rs:94-99`.
- **Merged Sources:** `R5_N12 P1-8` (primary), `R5_H12 P1-8`.
- **True Root Cause:** When flight stone cost exceeds player purse, `start_travel_turn_verb` returns `0` (indistinguishable from 0-step arrival), causing `host_commands.rs:483` (`RC505-P1-03`) to burn an entire season with zero travel and zero error.
- **Fix Spec:** Change `start_travel_turn_verb` to return `Result<u32, (&'static str, String)>` returning `Err(("insufficient_stones", ...))` on underfunded flight (coordinated with `5A` `RC505-P1-03`).

### RC505-P1-20 `[5B]` — `ticker/mod.rs` & `ticker/helpers.rs` & `turn_verbs.rs`: Missing `DynamicAges` Multipliers, Coupled `qi_mult`, Dropped `war_mult`, Wrong `divine_qi_mult` Key, & Bypassed `dan_doc_decay`/`herb_growth`
- **Locations:** `src/ticker/mod.rs:394, 425-485`, `src/ticker/helpers.rs:157-221`, `src/ticker/turn_verbs.rs:560-585`.
- **Merged Sources:** `R5_N12 P1-9` (primary), `R5_H12 P2-9`, `R5_N03 P2-04`.
- **True Root Cause:**
  1. `ticker/mod.rs:425-485`: `S2_people` omits `DynamicAges` `cult_mult`/`bt_mult` and folds `qi_mult` into `s2_cfg.cult_mult` (and `mortal_pre_tick` multiplies `rate *= st_qi` outside `stacked_density`/cap); `S3_sects` ignores Storyteller `war_mult`; `auction_mult` falls back to `crisis_freq_mult`.
  2. `ticker/helpers.rs:157-221`: `mortal_pre_tick` reads `pl.qi["divine_qi_mult"]` instead of canonical `place["qi_mult_divine"]`, bypasses `sim_rules::character::rules::{dan_doc_decay, herb_growth}`, and only ages `p.extras["herb_plots"]` (ignoring item-backed planted herbs!); `turn_verbs.rs:560-585` `player_has_ripe_herb` also ignores item-backed planted herbs.
- **Fix Spec:** Pass `DynamicAges` `cult_mult`/`bt_mult` into `S2_people` and Storyteller `war_mult`/dials into `S3_sects`/`S8`/`S10b`; feed `qi_mult` into density rather than `cult_mult` and separate `auction_mult` default (`1.0`); read `place["qi_mult_divine"]` (fallback `qi["divine_qi_mult"]`), delegate decay & growth to `character::rules::{dan_doc_decay, herb_growth}`, and age/inspect item-backed `ItemRecord { kind: "herb", plot: Some(_) }` alongside legacy `herb_plots`.

### RC505-P1-21 `[5B]` — `ticker/helpers.rs` (`reconcile_post_tick` & `detect_blocker`): Player Old-Age Death Leaves Stale Modals, Skips `TieTick` Flush, Member Removal, `settle_death`, & Beast Release
- **Location:** `src/ticker/helpers.rs:396-455, 621-670`.
- **Merged Sources:** `R5_H12 P1-9` (primary), `R5_N12 P2-5`, `R5_H12 P2-1`.
- **True Root Cause:** On player old-age death in `reconcile_post_tick`, only `pending_event` is cleared (leaving `pending_mercy`/`pending_perk_offer`/`pending_way_glimpse`/`pending_tribulation_reward` open!), `"death"` tie op is queued after `S8b_ties` without flushing `run_s8b_ties`, and `sect.members` removal, `settle_death`, and beast release are omitted. `detect_blocker:621-670` also omits `session.life_over`.
- **Fix Spec:** Unify player death finalization: clear all mortal modals and `sealing_job`, remove player from `sect.members` (`db.set_person_sect(pid, None)`), flush `run_s8b_ties`, release/hold beasts per v1 succession rules, run `settle_death` (or hold estate for Continue succession), set `playthrough_status = "succession"` (Continue) or `"ended"` (One Life), and add `session.life_over` to `detect_blocker`.

### RC505-P1-22 `[5B]` — `lifecycle.rs` & `worldgen.rs`: `NewGame` Enables `"sandbox"` Preset (`bypass_caps`) Without Latching Sandbox/Cheated, Silently Coerces Unknown Presets, & `generate_minimal_fallback` Drops Preset
- **Locations:** `src/lifecycle.rs:78-103`, `src/worldgen.rs`.
- **Merged Sources:** `R5_N12 P1-6` (primary), `R5_H12 P1-6`.
- **True Root Cause:** Selecting `storyteller_preset = "sandbox"` enables `bypass_caps = true` in `NewGame` without latching `session.playthrough_mode = "sandbox"` and `session.cheated = true` (free cheated achievement unlock!); unknown non-empty presets silently coerce to `"standard"` instead of returning an error; `handle_new_game` invokes `reset_transient_host_state` twice and computes `sim_hash` before assigning `storyteller_preset`/`session`; `generate_minimal_fallback` ignores `opts.storyteller_preset`.
- **Fix Spec:** Latch `playthrough_mode = "sandbox"` and `cheated = true` whenever `"sandbox"` preset is selected; reject unrecognized non-empty preset IDs with `Err("unknown_storyteller_preset", ...)`; deduplicate `reset_transient_host_state` and run `recompute_sim_hash` strictly after all session/preset fields are installed; propagate `opts.storyteller_preset` inside `generate_minimal_fallback`.

### RC505-P1-23 `[5B]` — `god_mode/ops_npc.rs` & `seeds.rs`: `op_trigger_tribulation` Realm-4 Mis-Route, Unslotted Waves, Missing Death Cleanup, & `heavenly_tribulation_storm` Invalid Realm-1 Targets
- **Locations:** `src/god_mode/ops_npc.rs:473-715`, `src/god_mode/seeds.rs:295-304`.
- **Merged Sources:** `R5_N12 P1-5` (primary). *(Also addresses tribulation parts of `R5_H12 P1-7`, `R5_H12 P2-12`, `R5_X02 P1-14`.)*
- **True Root Cause:** `op_trigger_tribulation` falls back to `step_for_realm(realm - 1)` (mis-routing realm-4 or unsupported realms to lower-tier steps!), uses `draw_waves_for_step` instead of `draw_waves_slotted`, omits immediate `run_s8b_ties` flush and non-leader `sect.members` removal on death, omits `refresh_power` on survival and `tribulation_death` event, and clones `Constants` per wave. `heavenly_tribulation_storm` (`seeds.rs:295-304`) filters `realm_index >= 1`, selecting invalid realm-1 NPCs that fail `no_tribulation_step` and roll back the seed.
- **Fix Spec:** Remove `step_for_realm(realm - 1)` fallback (require exact `step_for_realm(gd, realm_idx)`); switch to `draw_waves_slotted`; on death, flush `run_s8b_ties`, remove dead NPC from `sect.members`, and log `tribulation_death`; on survival, call `refresh_power`; filter `heavenly_tribulation_storm` candidates strictly to `step_for_realm(gd, p.realm_index).is_some()` (realms `>= 2`).

### RC505-P1-24 `[5B]` — `god_mode/ops_world.rs`: `op_shift_land_qi` Writes Non-Canonical `qi["divine_qi_mult"]`, & `op_edit_tie` Feud Cap / Pre-Validation Checkpoint / `season = 0` Bugs
- **Location:** `src/god_mode/ops_world.rs:235-300, 450-458`.
- **Merged Sources:** `R5_H12 P1-1` (primary), `R5_H12 P2-5`. *(Also addresses `ops_world` part of `R5_N12 P1-3`.)*
- **True Root Cause:** `op_shift_land_qi` writes `place.qi["divine_qi_mult"]` instead of canonical top-level `place["qi_mult_divine"]` read by `sim-world`/`sim-rules` (making divine qi shifts invisible cross-crate!); `op_edit_tie` enforces `cap` on `"feud"` (v1 rule 7: pinned ties always form), captures divine checkpoint BEFORE fallible `add_pinned`, and sets temporary `w_clock` without `"year"` (stamping `season = 0` on `set_feud`).
- **Fix Spec:** Write canonical `place["qi_mult_divine"]` (clearing/mirroring cleanly on reset); bypass `cap` for `"feud"` in `op_edit_tie`, validate tie preconditions BEFORE capturing checkpoint, and populate `"year"` + `"season"` in `w_clock` before `set_feud`.

### RC505-P1-25 `[5B]` — `god_mode/ops_world_sects.rs` & `god_mode/mod.rs`: `op_found_sect` Post-Mutation Validation, `force_succession` Pre-Validation Checkpoint, & Missing `pending_blocker()` Guard
- **Locations:** `src/god_mode/ops_world_sects.rs:116-127, 475-516`, `src/god_mode/mod.rs:245-279`.
- **Merged Sources:** `R5_H12 P1-7` (primary), `R5_N12 P2-4`. *(Also addresses `found_sect` part of `R5_X03 P2-02`.)*
- **True Root Cause:** `op_found_sect` mutates `db.sects`/`db.people`/`map_change::transfer` BEFORE validating `start_raw.is_finite()`; `force_succession` overwrites the active divine checkpoint BEFORE validating succession eligibility; `god_mode/mod.rs` omits `host.pending_blocker_kind().is_some()` refusal in `POSSESSED_SANDBOX` mode.
- **Fix Spec:** Validate `start_raw.is_finite() && start_raw >= 0.0` at the top of `op_found_sect` before any DB mutation; validate eligibility before capturing divine checkpoint in `force_succession` (and all other fallible god ops); enforce `pending_blocker()` refusal in `POSSESSED_SANDBOX` mode.

### RC505-P1-26 `[5B]` — Bare Trait Lookups (`gd.traits.get_by_key`), Dead `"veteran"` Trait Check, & Missing `init_sect_economy_from_gd`
- **Locations:** `src/ticker/gd_bridge.rs:297, 312`, `src/worldgen_history.rs:116`, `src/god_mode/ops_npc.rs:422`, `src/ticker/runtime.rs:111-112`, `src/worldgen.rs`.
- **Merged Sources:** `R5_H12 P3-1` (primary), `R5_N02 P1-1`, `R5_X03 P2-07`.
- **True Root Cause:** `gd.traits` interns traits under `"{cat}:{id}"`, so bare-ID `gd.traits.get_by_key(tid)` misses in `gd_bridge.rs`, `worldgen_history.rs`, and `ops_npc.rs`; `gd_bridge.rs:312` checks nonexistent `"veteran"` instead of `"battle_hardened"`; neither `worldgen.rs` nor `ticker/runtime.rs` calls `init_sect_economy_from_gd(gd)`, pinning `S7a_money` upkeep/tribute/investment to hardcoded defaults.
- **Fix Spec:** Use `"{cat}:{id}"` or `find_trait_by_id` helper (paired with `sim-data` bare-alias handoff), replace `"veteran"` with `"battle_hardened"` in `gd_bridge.rs:312`, and call `init_sect_economy_from_gd(gd)` in both `worldgen` and `WorldTickerRuntime::attach_game_data`.

### RC505-P1-27 `[5C]` — `views/character_sheet.rs`, `fight_compile.rs`, & `fight_companions.rs`: Phase 6 `sect_halls` Dead, `way_held_effects` Misrouted & `Nirvana` Double-Applied, `beast_injured_seasons` Omitted, & Non-Linear Side-Tree Control
- **Locations:** `src/views/character_sheet.rs:95-185`, `src/views/fight_compile.rs:230-310`, `src/views/fight_companions.rs:555-600`.
- **Merged Sources:** `R5_N13 P1-1` (primary), `R5_N13 P1-2`, `R5_N13 P1-3`, `R5_H13 P1-2`, `R5_H13 P2-2`, `R5_H13 P3-5`, `R5_X02 P1-01`, `R5_X02 P1-02`, `R5_X02 P1-03`, `R5_X02 P1-04`, `R5_N03 P1-02`, `R5_N03 P1-05`, `R5_N03 P2-02`.
- **True Root Cause:**
  1. Neither `character_sheet.rs` nor `fight_compile.rs` populates `SheetContext.sect_halls` / `hall_defs` (100% dead Phase 6 Sect Hall bonuses!).
  2. Both merge `way_held_effects` into `ctx.held_effects` instead of `ctx.way_held_effects` (attributing Way effects to `ModKind::Tree` and routing Way `breakthrough_chance` through the `tree_bt_k` curve!), and `character_sheet.rs` uses raw `held.extend(...)` instead of base-name `merge_effects` (double-applying `Nirvana`!).
  3. `fight_compile.rs::build_full_bundle` omits `beast_injured_seasons` from `SheetContext` (diverging from `character_sheet.rs`).
  4. `fight_companions.rs:563` (`collect_side_tree_mods`) evaluates `controlled_items` (non-linear) on `pre_sheet` (which lacks `side_tree_tech_mods`), diverging from Phase 7 `controlled_linear` (`sim-rules/src/character/stat_sheet_phases.rs:437-462`).
- **Fix Spec:** Unify sheet construction into one shared builder in `views/fight_compile_sheet.rs` (called by both `character_sheet` and `fight_compile`): populate `sect_halls` & `hall_defs` from `db.sects`/`gd.province_buildings`, pass `way_held_effects` separately in `ctx.way_held_effects` with base-name dedup, pass `beast_injured_seasons`, and build `side_tree_tech_mods` BEFORE computing `controlled_linear` for `side_tree_item_mods`.

### RC505-P1-28 `[5C]` — `views/fight_compile_loadout.rs`: `collect_phu_bao_json` Hardcodes Wrong `c_pb`/`M_pb`, Omits Cross-Realm Penalties/Guard, & Conflates `safety_latch` with `blind_auto_arm`
- **Location:** `src/views/fight_compile_loadout.rs:343-415`.
- **Merged Sources:** `R5_N13 P1-4` (primary).
- **True Root Cause:** Hardcodes `c_pb = 3.0 + tier * 0.6`, `M_pb = 25.0 + tier * 15.0`, `uses_per_fight = 1`, `ready_cd = 2.5` instead of reading `assets/data/crafting_talismans.json["phu_bao"]` (`base_M: [45.0, 62.0, 80.0]`, `c_pb_base: 2.8`, `c_pb_slope: 0.25`, `c_pb_min/max`, sealer L4 bonus); omits cross-realm gap `windup_ms` / `qi_share` / mitigation penalties and default guard; conflates `phu_bao_safety_latch` with `blind_auto_arm`.
- **Fix Spec:** Port v1 `Talismans.compile_phu_bao_spec` (`fighter_compiler.gd:2318`), reading all coefficients from `gd.crafting_talismans.config["phu_bao"]`, computing cross-realm `windup_ms`/`qi_share` penalties and default guard, and separating `safety_latch` (foreseen guard) from `blind_auto_arm` (blind encounter auto-arm).

### RC505-P1-29 `[5C]` — `views/fight_compile.rs`: `npc_power_mult` (`m_way`) Applied Before `n_body_eff` and `unit`, Distorting NPC Gear L3, Ward, & Body Defence
- **Location:** `src/views/fight_compile.rs:363-370, 577-609`.
- **Merged Sources:** `R5_N13 P1-5` (primary).
- **True Root Cause:** Multiplies `stage_m *= m_way` and `n_body *= m_way` BEFORE computing `n_body_eff = n_body * sheet.mult("khi_huyet_pct")` and `unit = power_base * sqrt(stage_m)`, distorting `a_w`, `a_b`, `layers[2]`, `ward_block`, and `body.block` vs v1 `fighter_compiler.gd:832-847`.
- **Fix Spec:** Compute `n_body_eff`, `unit`, `a_w`, `a_b`, `layers[2]`, `ws`, `w_layers`, `ward_block`, and `body` using unscaled `stage_m` and `n_body`, and ONLY AFTERWARD multiply `stage_m *= m_way` and `n_body *= m_way` for the output JSON fields.

### RC505-P1-30 `[5C]` — `views/fight_compile_extra.rs`: `diagram_share` Drops `"blind"` Share (`0.5`) and Forces `laid = true` When `diagram_always && !diag.lay`
- **Location:** `src/views/fight_compile_extra.rs:421-433, 543`.
- **Merged Sources:** `R5_N13 P1-10` (primary), `R5_H13 P2-3`.
- **True Root Cause:** `diagram_share(gd, laid)` lacks an `is_blind` parameter and never returns `share.blind` (`0.5`) on blind fights; line `543` computes `laid = diagram_always || (diag.lay && !is_blind)`, forcing `laid = true` even when the player explicitly set `diag.lay = false`.
- **Fix Spec:** Change signature to `diagram_share(gd, laid, is_blind)` returning `share.laid` when `laid`, `share.blind` (`0.5`) when `is_blind && !laid`, else `share.carried` (`0.7`); compute `let laid = diag.lay && (diagram_always || !is_blind);` matching v1 `diagrams.gd:197-201`.

### RC505-P1-31 `[5C]` — `views/mod.rs`: `is_truce_active` Compares Countdown `1..20` Against `abs_season >= 4800` (Always False) & `canonical_sect_rank_slug` Privilege Aliases
- **Location:** `src/views/mod.rs:96-103, 115-127`.
- **Merged Sources:** `R5_X03 P1-11` (primary), `R5_H13 P2-6`.
- **True Root Cause:**
  1. `sim-world/src/sects/politics_war_ai.rs:7-55` stores `sect.truce[other]` as remaining countdown seasons (`1..=20`), whereas `views/mod.rs:118` tests `exp > abs_season` (`>= 4800`), returning `false` 100% of the time in `SectDetailView` and `compute_player_at_war`!
  2. `canonical_sect_rank_slug` maps historical/retired tokens `"founder" | "last_head"` -> `"tong_chu"` and `"former_officer" | "war_marshal"` -> `"truong_lao"`, granting active Head/Elder UI actions to retired/historical roles.
- **Fix Spec:** In `is_truce_active`, return `n.as_i64().is_some_and(|rem| rem > 0)` for numeric countdown values (preserving `expires_season`/`until_season > abs_season` for object records). Remove `"founder"`, `"last_head"`, and `"former_officer"` from active `"tong_chu"`/`"truong_lao"` aliases in `canonical_sect_rank_slug` (keep distinct non-privileged slugs).

### RC505-P1-32 `[5C]` — `host_dispatch.rs` & `views/lifecycle.rs`: `ViewReq::SaveSlots` Leaks Slots Across Hosts (`list_memory_slots_for_host` Dead Code)
- **Locations:** `src/host_dispatch.rs:425`, `src/views/lifecycle.rs:271`.
- **Merged Sources:** `R5_N11 P1-01` (primary), `R5_X03 P3-01`. *(Also addresses SaveSlots view part of `R5_H11 P1-2`.)*
- **True Root Cause:** `host_dispatch.rs:425` calls `v_life::build_save_slots(self.year, self.season, self.seed)` -> `lifecycle::list_memory_slots(seed)` instead of `lifecycle::list_memory_slots_for_host(self.host_uid)` (leaking memory slots between cloned/sibling `SimHost` instances sharing a seed).
- **Fix Spec:** Add `build_save_slots_for_host(host_uid: u64, year: i32, season: u32, seed: u64)` calling `crate::lifecycle::list_memory_slots_for_host(host_uid)` and dispatch `ViewReq::SaveSlots` to it in `host_dispatch.rs:425`.

### RC505-P1-33 `[5C]` — `host_views.rs`: `TravelerFilter` Mortal/Observer Mismatch, Missing `TravelerScope` Travel/FoW/Player/Cap Guards, Raw `"tong_chu"`, & Incomplete Map Lenses
- **Location:** `src/host_views.rs:195-202, 355-465`.
- **Merged Sources:** `R5_H13 P1-3` (primary), `R5_N01 P1-2`, `R5_N13 P3-4`.
- **True Root Cause:**
  1. `build_traveler_clusters` picks observer vs mortal filter via `session.playthrough_mode == "observer"`, disagreeing with `apps/web` during detached `"continue"`/`"sandbox"` or non-detached observer sessions (needs `host.observer_mode || session.player_id.is_empty()`).
  2. `TravelerScope` omits `agent.travel` in-transit coordinates, Mortal Fog-of-War (`session.knowledge`), player exclusion, and v1 cluster caps; line `429` checks raw `sect_rank == Some("tong_chu")` without `canonical_sect_rank_slug`.
  3. `build_province_cells` only computes `metric_norm` for 4 lenses (`sect_realms|qi_density|population|tax_base`), collapsing all other canonical v1/web lenses to `color_slot`.
- **Fix Spec:** Pass `observer_mode: bool` inside `MapSnapshotParams` from `host_dispatch.rs`; select observer traveler scope when `observer_mode || session.player_id.is_empty()`; exclude the player, enforce Mortal FoW when not observer, include `agent.travel` positions & v1 caps, use `canonical_sect_rank_slug`, and compute real `metric_norm` for all 10 canonical lenses (`wars`, `trade`, `danger`, `sects`, `biomes`, `calamity`, etc.).

### RC505-P1-34 `[5C]` — `views/story.rs`: `build_relationships_with_data` Emits `"master"`/`"su_do"` for Both Master & Disciple (Kills `Errand` Button) & Zeroes Favour `debt["s"]`
- **Location:** `src/views/story.rs:412-446, 475-481`.
- **Merged Sources:** `R5_N20 P1-11` (primary).
- **True Root Cause:** `ties_pin.rs:321-334` stores the master's ID in `tie.pin["su_do"]`, yet `views/story.rs:412-446` emits `label = "su_do"` and `category = "master"` for BOTH master and disciple (disabling `Errand` and enabling `Adopt Disciple` on existing master/disciples!). Line `475-481` reads only `tie.debt["amount_lt"|"lt"]`, ignoring canonical `tie.debt["s"]` (`sim_world::ties::debt_s`), zeroing all favour debts.
- **Fix Spec:** When `active_pin == Some("su_do")`, compare `tie.pin["su_do"].as_str()` against `self_id`: emit `category = "disciple", label = "disciple"` when `self_id` is master and `category = "master", label = "master"` when `other_id` is master. Populate `debt_lt` (or fallback when `amount_lt`/`lt` absent) from `(sim_world::ties::debt_s(&tcfg, tie, abs_season) as f64) / 100.0` (paired with `sim-api` `co_residing` / `debt_strength` DTO handoff).

### RC505-P1-35 `[5C]` — `views/lifecycle_codex.rs` & `views/lifecycle.rs`: Achievement & Origin-Unlock Drift (`origin_is_unlocked` ID-vs-Name Mismatch, Hardcoded `unlocked: true`, `hoa_than_root_tier`, `min_elements`/`max_age`/`van_dinh`)
- **Locations:** `src/views/lifecycle_codex.rs:138-155, 455-685`, `src/views/lifecycle.rs:82`.
- **Merged Sources:** `R5_N13 P1-8` (primary), `R5_H13 P1-5`, `R5_H13 P2-7`. *(Also addresses `lifecycle_codex` `hoa_than_root_tier` part of `R5_X02 P1-05` & `R5_X03 P1-13`.)*
- **True Root Cause:**
  1. `origin_is_unlocked` (`lifecycle_codex.rs:138-155`) compares `req_ach` (achievement ID slug) against `achievements` strings formatted as `"<Display Name> [unlocked]"` (always fails for locked origins!), while `views/lifecycle.rs:82` hardcodes `unlocked: true` unconditionally!
  2. `min_elements` counts zero-purity entries in `root.elements`; `max_age` falls back to `p.age` even on `session.is_heir_life == true` (v1 returns `INF`); `van_dinh` falls back to `rec.prev` instead of `base + offset`; `root_tier_mastery` reads only `p.extras["hoa_than_root_tier"]` (ignoring typed `p.hoa_than_root_tier`) and accepts `single_tier` instead of requiring all tiers in `hoa_than_root_tiers`; `beasts` uses `owned.max(p.beasts.len())` (counting dead beasts).
- **Fix Spec:** Track unlocked achievement IDs in an `OrdMap<&str, ()>` inside `build_codex_state` and pass that to `origin_is_unlocked` (and share `origin_is_unlocked` with `views/lifecycle.rs:82`); filter `root.elements` by `*v > 0.0`; return `f64::INFINITY` for unrecorded `max_age` on heir lives; remove `.or(rec.prev)` fallback in `van_dinh`; require all requested tiers in `hoa_than_root_tiers` (reading typed `p.hoa_than_root_tier` where single tier applies); count living owned beasts only.

### RC505-P1-36 `[5C]` — `views/lifecycle.rs`: `build_tribulation_detail` Fakes Waves on Realms 0–1, Hardcodes `boss_id`/`replay_fight_id: None` Post-Tribulation, Uses Raw `dao_tam`, & `PendingModal` Omits `pending_tribulation_reward`
- **Location:** `src/views/lifecycle.rs:365-374, 425, 439, 463, 475-596`.
- **Merged Sources:** `R5_N19 P1-15` (primary), `R5_N19 P1-16`, `R5_N13 P3-5`, `R5_X04 P2-06`.
- **True Root Cause:**
  1. Lines `366-373` fall back to `step_by_id(d, "ket_dan_to_nguyen_anh")` when `step_for_realm(d, cur_realm)` is `None` (Realms 0 & 1), displaying fake Golden Core tribulation waves on minor breakthroughs.
  2. Lines `425, 463` hardcode `boss_id: None` and `replay_fight_id: None` even AFTER a tribulation completes (`pending == true` or `last_tribulation_result` exists), hiding all 30 boss portraits, Phase 2 Wrath preview, and `"View Strike Playback"`.
  3. Line `439` reads raw innate `p.thien_phu.dao_tam` instead of effective `StatSheet` `dao_tam`.
  4. `build_pending_modal_with_data` (`:475-596`) never checks `session.pending_tribulation_reward`, leaving the reward modal un-surfaced by `ViewReq::PendingModal`.
- **Fix Spec:** Remove the `ket_dan_to_nguyen_anh` fallback for Realms 0–1 (`step_opt = None` -> `strike_waves: 0, survival_estimate: 1.0, rewards: []`); preserve boss secrecy BEFORE a tribulation, but populate `boss_id` and `replay_fight_id` from `last_tribulation_result` once resolved; read `effective_talent(data, p, &sheet, "dao_tam")`; surface `pending_tribulation_reward` in `build_pending_modal_with_data` (or align with `sim-api` `PendingModalPayload` variant if needed).

### RC505-P1-37 `[5C]` — `views/character.rs` & `views/world.rs`: `tu_vi_rate_season` Wrong Location/Density/Bonuses, Bare Trait Lookup, `"gone"` Rating Leak, & Missing Ranking Tie-Breakers
- **Locations:** `src/views/character.rs:107-121, 150, 577`, `src/views/world.rs:426`.
- **Merged Sources:** `R5_N13 P1-9` (primary), `R5_N13 P2-9`. *(Also addresses `views/character.rs` site of `R5_N02 P1-1`.)*
- **True Root Cause:**
  1. `views/character.rs:107-121` computes `local_density` from `person.home_id.or(person.location_id)` (reading home density even when away!) and passes `false, 1.0` to `cultivation_rate` (omitting `at_home` abode bonus and `place["qi_mult_divine"]`).
  2. Line `150` reads `db.ratings.get(&person.id)` without skipping `state == Some("gone")`; `world.rs:426` (`build_rankings`) sorts by `(rating, pid)` omitting `matches` (`rec.n`) and `age` tie-breakers (diverging from `lifecycle_codex.rs:629` and v1 `rankings.gd`).
  3. Line `577` looks up `gd.traits.get_by_key(tid)` with bare IDs (`"{cat}:{id}"` interner keys always miss).
- **Fix Spec:** Resolve `local_density` and `qi_mult_divine` from `person.location_id` (falling back to `home_id`), pass real `at_home` and `divine_qi_mult` to `cultivation_rate`; skip `state == Some("gone")` on `combat_rating`; sort `build_rankings` by `(rating DESC, matches DESC, age DESC, pid ASC)`; resolve traits by `format!("{cat}:{tid}")` (with fallback scan / `sim-data` alias).

### RC505-P1-38 `[5C]` — `views/craft_abode.rs` & `craft_abode_workshop.rs`: `feed_item_ids` Starves Beast Cores, Unknown Blueprints Skipped, Rented Residence Ignored, `price_mult` Omitted, & Workshop Preview/Default Drift
- **Locations:** `src/views/craft_abode.rs:42, 277, 541, 598-624`, `src/views/craft_abode_workshop.rs:49, 112, 163, 180, 210, 225, 233, 281, 362`.
- **Merged Sources:** `R5_N19 P1-8` (primary), `R5_N19 P1-10`, `R5_N19 P1-11`, `R5_N19 P1-12`, `R5_N19 P2-6`, `R5_N19 P2-8`, `R5_N13 P2-8`, `R5_H13 P2-4`. *(Also addresses workshop tier part of `R5_X04 P1-10`.)*
- **True Root Cause:**
  1. `craft_abode.rs:598-624`: `feed_item_ids` mixes materials/pills/herbs/cores and truncates `.take(30)`, starving `beast_core` items and disabling `"Feed Core"`.
  2. `craft_abode.rs:42, 277, 541`: Ignores `extras["residence_grade"]` (showing rented residences as `"Unclaimed"`); omits `price_mult` on formation costs; ignores typed `b.family_id` (only `b.species`).
  3. `craft_abode_workshop.rs:180`: Skips unknown craftable named blueprints (`if !known { continue; }`), making `"Learn"` unreachable! Also defaults missing `it.tier` to `1` (`:49`, displaying T2 for T0!), omits active `KilnTerms` in alchemy/forge previews (`:112,163,210`), sets `tier = ni.grade.max(1)` (`:225`), ignores `p.sealing_job` (`:233`), checks nonexistent `category == "phu_bao"` (`:281`, 0/12 matches), and defaults `phu_bao_blind_auto_arm` to `false` (`:362`, contradicting `true` in `fight_compile_loadout.rs:384`).
- **Fix Spec:** Prioritize `beast_core` items first (and raise cap / include all cores) in `feed_item_ids`; honor `extras["residence_grade"]`, `price_mult`, and typed `b.family_id` in `craft_abode.rs`; emit craftable unknown blueprints with `known: false` in `craft_abode_workshop.rs`, default missing `tier` to `0`, pass real local `KilnTerms` into previews, use 0-based `tier` (`blueprint_min_tier`), read `p.sealing_job` for active multi-job state, synthesize/expose Phù Bảo pattern from `crafting_talismans.config["phu_bao"]`, and default `phu_bao_blind_auto_arm` to `true`.

### RC505-P1-39 `[5C]` — `views/observer_god.rs`: `CharacterFinder` Substring `id_str.contains` Drops Low-ID Watched NPCs (`p1`..`p999`), Exposes `"gone"` Ratings, & 8-Arg `build_observer_dashboard`
- **Location:** `src/views/observer_god.rs:46-58, 291`.
- **Merged Sources:** `R5_N20 P1-12` (primary), `R5_N13 P3-2`.
- **True Root Cause:** `build_character_finder` matches query `"p1"` via `id_str.contains(&folded_query)` sorted by rating DESC, returning 1,500+ `p1xxx` NPCs ahead of `p1` so `limit: 5` drops low-ID watched NPCs; line `55` exposes `"gone"` ratings; `build_observer_dashboard` (`:291`) takes 8 arguments (violates `clippy::too_many_arguments` limit of 7).
- **Fix Spec:** Sort exact `id_str == folded_query` matches first in `build_character_finder` (paired with optional `person_ids`/`location_filter` `sim-api` handoff), skip `r.state.as_deref() == Some("gone")`, and wrap `build_observer_dashboard` arguments in an `ObserverDashboardParams<'a>` struct.

### RC505-P1-40 `[5C]` — `views/`: Typed `PersonRecord` Reads Shadowed by `extras` (`avatar_way_id`, `family_id`)
- **Locations:** `src/views/dao_helpers.rs:127-131`, `src/views/fight_compile_beast.rs:212`, `src/views/fight_companions.rs:186`, `src/views/character_sheet.rs:49`.
- **Merged Sources:** `R5_X02 P1-05` (primary). *(Also addresses `views/dao_helpers.rs` & `character_sheet.rs` parts of `R5_N02 P1-2` & `R5_N19 P2-6`.)*
- **True Root Cause:** All 4 view/compiler sites read `person.extras.get("avatar_way_id")` or `person.extras.get("family_id")` without checking typed `person.avatar_way_id` (`records_entities.rs:369`) and `person.family_id` (`records_entities.rs:103`), causing hatched beasts (`op_hatch_egg` sets typed `family_id`) and Avatar Way characters to lose family hooks, mount bonuses, and Avatar Way bonuses.
- **Fix Spec:** Read `person.avatar_way_id.as_deref().or_else(|| person.extras.get("avatar_way_id").and_then(Value::as_str))` in `views/dao_helpers.rs:127`, and `person.family_id.as_deref().or_else(|| person.extras.get("family_id").and_then(Value::as_str))` in `fight_compile_beast.rs:212`, `fight_companions.rs:186`, and `character_sheet.rs:49`.

---

## P2 Root Causes (20 Verified — Moderate Parity, Performance/RSS, Validation & Test Coverage Gaps)

### RC505-P2-01 `[5A]` — `host.rs` `recompute_sim_hash` Omits Authoritative State & `host_commands.rs` Hashes JSON Ints via `as_f64().to_bits()`
- **Locations:** `src/host.rs:488-597`, `src/host_commands.rs:744-751`.
- **Merged Sources:** `R5_H11 P2-10` (primary), `R5_H11 P3-5`.
- **True Root Cause:** `recompute_sim_hash` omits `w_world_ledgers`, `quests`, `great_projects`, `auctions`, `standing`, `event_store`, `past_ties`, `heir_baselines`, `retreat_wake_prefs`, `knowledge`, `watched_targets`, `storyteller_preset`, `p.insect_colonies`, `p.beasts`, `p.formations`, `p.known_diagrams`, `p.techniques`, `p.dao_do_masteries`, `p.tree_nodes`, `p.ways_unlocked`, `p.way_nodes_open`, `p.side_tree_ranks`, and `p.season_time_used`; `hash_json_value` hashes JSON integers via `n.as_f64().to_bits()`, losing precision above `2^53`.
- **Fix Spec:** Extract hashing to `src/host_hash.rs`, include all authoritative `WorldDb` / `SessionState` / `PersonRecord` fields in deterministic sorted order, and hash `i64`/`u64` JSON numbers distinctly via `n.as_i64()` / `n.as_u64()` before falling back to `as_f64()`.

### RC505-P2-02 `[5A]` — `host_frontend.rs`: One-Way Sticky `first_steps_*` Flags, Missing `OUTLINER_PINS_MAX` (`12`) Cap, & Missing `focus_baselines`/Quiet-Preset Validation
- **Location:** `src/host_frontend.rs:240-310`.
- **Merged Sources:** `R5_N11 P2-03` (primary), `R5_H11 P2-11`.
- **True Root Cause:** `merge_frontend_block` makes `first_steps_dismissed = true` and non-empty `first_steps_done` irreversible; `frontend_block_to_state` never caps `outliner_pins` to `OUTLINER_PINS_MAX` (`12`), never validates `focus_baselines` risk bands, and lacks `"quiet"` preset auto-pause normalization.
- **Fix Spec:** Allow explicit reset/patch of `first_steps_*` flags when requested, enforce `.truncate(OUTLINER_PINS_MAX)` on `outliner_pins`, validate `focus_baselines` risk-band tokens, and normalize `"quiet"` preset auto-pause rules.

### RC505-P2-03 `[5A]` — `actions/story.rs`: `commit_perk_cmd` Gaps, `build_live_event` v1 Re-Materialization, Fallback `interact_npc` Locale, & `session.season_time_used` Drift
- **Location:** `src/actions/story.rs:251-277, 428-478, 517-520`.
- **Merged Sources:** `R5_N11 P2-06` (primary), `R5_H11 P3-2`, `R5_X03 P3-03`. *(Also addresses `commit_perk_cmd` part of `R5_N11 P2-02`.)*
- **True Root Cause:** `commit_perk_cmd` mutates `linh_can` without `recompute_derived`, clears `pending_perk_context` unconditionally even when more offers remain, and handles only 3 birth keys (`purity_all`, `tree_points`, `stones`); `build_live_event` re-materializes a new event if v1 pending-event JSON fails strict `LiveEvent` deserialization; fallback `interact_npc:517-520` reads unwired `w_locale` instead of `ctx.locale`; action handlers update `p.season_time_used` without syncing `ctx.session.season_time_used`.
- **Fix Spec:** Call `recompute_derived` on `linh_can` perk mutations, only clear `pending_perk_context` when `pending_perk_offer.is_empty()`, handle remaining birth perk keys (`thien_phu`, `starting_items`, `variant`, `herb`); preserve v1 pending event text/choices on fallback deserialize; pass `ctx.locale` to `interact_npc`; mirror `p.season_time_used` onto `ctx.session.season_time_used` in a single helper.

### RC505-P2-04 `[5A]` — `actions/refining_talisman_ops.rs` `validate_materials` Checks Non-Existent `forbidden_forge` Extra & Rejects Multi-Unit Draws from One Stack
- **Location:** `src/actions/refining_talisman_ops.rs:220-285`.
- **Merged Sources:** `R5_N11 P2-04` (primary).
- **True Root Cause:** Checks nonexistent `extras["forbidden_forge"]` instead of blocking `template_id == "linh_thach_khoang"` / `id == "linh_thach_khoang"`, and rejects duplicate item IDs in `material_ids` even when a single stack holds `qty >= requested_count`.
- **Fix Spec:** Reject `linh_thach_khoang` explicitly and track per-item requested draw count against `floor(it.qty)` so multi-unit draws from one stack succeed cleanly.

### RC505-P2-05 `[5A]` — `op_apply_plant_plan` Stub, `atone_cmd`/`challenge_head_cmd` Cooldown Bugs, `op_scavenge_ruin` Cargo/`delve_ruin` Bypass, & Dead `owned_items` Clone
- **Locations:** `src/actions/abode_herbs.rs:320-370`, `src/actions/sects.rs:196, 430-447`, `src/actions/world_misc_ops.rs:190-260`, `src/actions/turn_cult_items.rs:233-240`.
- **Merged Sources:** `R5_N11 P2-05` (primary), `R5_H11 P2-12`, `R5_H11 P3-6`, `R5_X03 P3-02`, `R5_X02 P2-06`.
- **True Root Cause:** `op_apply_plant_plan` is a passive stub; `atone_cmd:196` discards `cd_seasons` (`let _ = cd_seasons;`) skipping `expelled_at_season + cd_seasons` fallback; `challenge_head_cmd:430-447` stamps `last_head_challenge_season` BEFORE calling fallible `challenge_sect_head` (burning cooldown on error!); `op_scavenge_ruin` ignores cargo capacity and never calls `dynamic_ages_ruins::delve_ruin`; `turn_cult_items.rs:233-240` clones all owned items into an ignored `_owned_items` parameter.
- **Fix Spec:** Implement real harvest/plant execution in `op_apply_plant_plan` (mirroring v1 `game_session.gd:7250-7275`); check `expelled_at_season + cd_seasons` in `atone_cmd`; stamp `last_head_challenge_season` only after `challenge_sect_head` succeeds; delegate `op_scavenge_ruin` to `dynamic_ages_ruins::delve_ruin` with cargo cap checks; delete the dead `owned_items` clone in `turn_cult_items.rs`.

### RC505-P2-06 `[5B]` — `worldgen_history.rs`: Omits `romance_open` (26 Cast), `visual_age_band`, `late_spouse`, `late_dao_lu`, Dead Historical `aged_old`, & `retired_fates`
- **Location:** `src/worldgen_history.rs:169-215`.
- **Merged Sources:** `R5_N12 P2-3` (primary), `R5_H12 P3-7`.
- **True Root Cause:** Authored cast hydration skips `romance_open` (26 cast), `visual_age_band`, `late_spouse`, `late_dao_lu`, dead historical `aged_old`, and keeps unknown `fate_given` strings verbatim instead of resolving `gd.traits_meta.retired_fates`.
- **Fix Spec:** Hydrate all 5 typed fields from `world_history.people` onto `PersonRecord` and map any retired fate token through `gd.traits_meta.retired_fates`.

### RC505-P2-07 `[5B]` — `worldgen_topo.rs` & `worldgen_links.rs`: Omits `temp_c`/`rain_mm`/`herb_grounds`/`local` Hydration & Wrong `mk:<sid>` Keying
- **Locations:** `src/worldgen_topo.rs`, `src/worldgen_links.rs:249`.
- **Merged Sources:** `R5_H12 P2-8` (primary).
- **True Root Cause:** `worldgen_topo.rs` omits `temp_c`/`rain_mm`, `herb_grounds`, and `local` settlement output compared to v1 `world_builder.gd:67-69`; `worldgen_links.rs:249` keys `mk:<sid>` market creation off `regions_by_sect` instead of resolved `sect.regions`.
- **Fix Spec:** Hydrate `temp_c`, `rain_mm`, `herb_grounds`, and `local` onto generated places in `worldgen_topo.rs`, and drive `mk:<sid>` creation from resolved `sect.regions` in `worldgen_links.rs:249`.

### RC505-P2-08 `[5B]` — `ticker/turn_verbs.rs`: `exec_explore_turn_verb` Matches Unpicked Hidden-Slot `candidates`/`regions` Instead of Rolled `tile`/`place_id`
- **Location:** `src/ticker/turn_verbs.rs:195-242`.
- **Merged Sources:** `R5_N12 P2-6` (primary), `R5_H12 P3-8`.
- **True Root Cause:** Matches hidden slots against all unpicked `candidates` (Manhattan distance `<= 16`) and `regions` instead of the actual rolled `tile`/`place_id`, and rolls a flat `0.15` chance instead of `MapKnowledge::detect(DS, H)`.
- **Fix Spec:** Match exclusively against the rolled hidden-slot `tile`/`place_id` and compute detection probability via `MapKnowledge::detect(DS, H)` using `StatSheet` divine sense (`than_thuc`).

### RC505-P2-09 `[5B]` — `ticker/`: Unsettled Forced `sect_tournament`, Hardcoded First-Herb / Mismatched-Sect Errand Payout, & Hardcoded `known_per_karma: 6`
- **Locations:** `src/ticker/helpers_cycles.rs:84-96`, `src/ticker/helpers.rs:332-343, 670`, `src/ticker/helpers_player.rs:147-185`.
- **Merged Sources:** `R5_H12 P2-3` (primary), `R5_H12 P2-2`, `R5_H12 P2-4`.
- **True Root Cause:** Forced `sect_tournament` toggles `w_world_ledgers["open_tournament"]` without registering/settling a tournament inside `w_evergreen_cycles`; `resolve_disciple_errands` unconditionally awards the first herb in `gd.items_herbs` and routes payout from local market pool when disciple & master belong to different sects; `credit_player_death_karma:670` hardcodes `known_per_karma: 6` instead of reading `gd.meta_codex`.
- **Fix Spec:** Register & settle forced `sect_tournament` inside `w_evergreen_cycles`; pick region/tier-matched herbs and pay disciple errands from the master's sect treasury when applicable; read `known_per_karma` from `gd.meta_codex` (fallback `6`).

### RC505-P2-10 `[5B]` — `god_mode/ops_world_sects.rs` & `seeds.rs`: `op_set_storyteller_rules` Wipes Overrides / Lacks Custom Dials & `story_seed_catalog` Ignores `locale`
- **Locations:** `src/god_mode/ops_world_sects.rs:249-277`, `src/god_mode/seeds.rs:14-63`.
- **Merged Sources:** `R5_H12 P2-12` (primary), `R5_N12 P3-3`, `R5_N20 P2-08`.
- **True Root Cause:** `op_set_storyteller_rules` unconditionally clears `storyteller_overrides` and provides no custom-dial (`dial_key:value`) or `bypass_caps` path; `story_seed_catalog` hardcodes English-only titles and summaries regardless of `locale`.
- **Fix Spec:** Support `dial:<key>=<val>` / `bypass_caps` overrides in `op_set_storyteller_rules` (latching sandbox/cheated if `bypass_caps == true`) while clearing overrides only on preset switch; add `story_seed_catalog_localized(locale: &str)` supporting `"en"`, `"vi"`, `"zh_CN"` (called by `views/observer_god.rs`).

### RC505-P2-11 `[5B]` — `soak_runner*.rs`: Spirit Beasts in HT Turnover, Incomplete Relationship Violation Checks, `lz4_flex` vs Gzip, `"annulled"` False Positive, & Load-Timing Bugs
- **Locations:** `src/soak_runner_metrics.rs:76, 124, 349, 552-594`, `src/soak_runner_eval.rs:11-16, 64-65`, `src/soak_runner.rs:261-274`, `src/soak_runner_ratings.rs:344-349`.
- **Merged Sources:** `R5_N12 P2-7` (primary), `R5_H12 P2-10`, `R5_N12 P3-2`, `R5_H12 P3-6`.
- **True Root Cause:**
  1. `living_realm_ids` includes realm-4 Spirit Beasts (`!p.is_beast` missing!), corrupting HT turnover & auto-pause checks.
  2. `count_relationship_violations` checks only `dao_lu` vs `su_do|ket_nghia|kin` (missing `su_do + ket_nghia`, bigamy `>1 dao_lu`, self-ties `a == b`, and dangling endpoints).
  3. `line_clean:349` uses `!s.contains("null")`, false-positiving on English words like `"annulled"`; `measure_annual_series_bytes:124` uses `lz4_flex` instead of gzip and swallows errors.
  4. `apply_checkpoint_load_timing:11-16` accepts negative/`-inf` `load_s` as `<= 2.0`; `run_soak` never measures/applies checkpoint load time (structurally failing `pass_load_le_2s`); `pass_per_50y_band_12_28` and `pass_target_band` duplicate the same boolean; `soak_runner_ratings.rs:344` has unreachable `if i == j`.
- **Fix Spec:** Filter `!p.is_beast` in `living_realm_ids`; check all taboo combinations, bigamy, self-ties, and dangling endpoints in `count_relationship_violations`; match whole-token `"null"`/`"undefined"` instead of substring; require `load_s.is_finite() && load_s >= 0.0 && load_s <= 2.0` and populate load timing inside `run_soak`; separate `pass_per_50y_band_12_28` vs `pass_target_band` semantics and remove dead `if i == j`.

### RC505-P2-12 `[5B]` — `tests/**` Coverage Blind Spots (`lifecycle_saves.rs`, `action_vectors_oracle.rs`, `god_mode_rollback.rs`)
- **Locations:** `tests/lifecycle_saves.rs:124-128, 186-210`, `tests/action_vectors_oracle.rs:258-262, 300-303`, `tests/god_mode_rollback.rs:297`.
- **Merged Sources:** `R5_H12 P2-11` (primary), `R5_N12 P3-4`.
- **True Root Cause:** `lifecycle_saves.rs` passes non-canonical `origin_id: "wandering_scholar"` and never asserts `session.playthrough_status == "active"` after `PossessNpc`; `action_vectors_oracle.rs` bypasses `Command::GodModeOp` for `set_storyteller_rules` and checks only `got_ok == vec_entry.ok` without asserting `error_or_reason`; `god_mode_rollback.rs` never asserts member dispersal or `last_active_market` on `shatter_sect`.
- **Fix Spec:** Update `lifecycle_saves.rs` to canonical `"tan_tu"` and assert `playthrough_status == "active"` + reload roundtrip after `PossessNpc`; route `set_storyteller_rules` through `GodModeOp` and assert `error_or_reason` in `action_vectors_oracle.rs`; add member dispersal, auction-cancellation-before-burn, and `last_active_market` assertions to `god_mode_rollback.rs`.

### RC505-P2-13 `[5C]` — Hot-Path Perf/RSS Regressions: `build_full_sheet` Discards Full Combat JSON, Uncached 8,066-Node Graph Rebuilds, & Weak `COMBAT_ENV_CACHE` Signature
- **Locations:** `src/views/fight_compile.rs:82-92, 113-118, 162-167`, `src/views/character_sheet.rs:95-145`, `src/views/dao.rs:205, 288`, `src/host_dispatch.rs:256-277, 422-438`, `src/views/fight.rs:8`.
- **Merged Sources:** `R5_X02 P2-02` (primary), `R5_X02 P2-03`, `R5_X02 P3-02`, `R5_N13 P1-6`, `R5_N13 P2-7`, `R5_H13 P2-8`, `R5_H13 P2-9`.
- **True Root Cause:**
  1. `fight_compile::build_full_sheet` runs `build_full_bundle`, constructing and discarding the entire combat build JSON (companions, swarms, artifacts, diagrams) on every tick/action!
  2. `character_sheet.rs` rebuilds the 8,066-node `DaoDoGraph`, `MasteryIndex`, 301-Way `DaoWayCatalog`, `TraitEffects`, `EquipConfig`, and `CongPhapConfig` on every view call and scans `db.living()` twice (`collect_sheet_env_beasts` + `collect_beast_injured_seasons`).
  3. `host_dispatch.rs` omits cached graphs on `CharacterDetail`, `Inventory`, `AbodeDetail`, and `RefiningDetail`; `views/dao.rs:205,288` discards the caller's cached graphs when calling `build_full_character_sheet`!
  4. `COMBAT_ENV_CACHE` keys only on `gd.version` + 7 `.len()` counts (collision risk on mutated `GameData`), `get_or_compile_combat_env` deep-clones both `Constants` and `LibraryData`, and `views/fight.rs:8` re-exports it unused.
- **Fix Spec:** Split sheet-only construction (`build_full_sheet_only`) into `src/views/fight_compile_sheet.rs` so `build_full_sheet` NEVER builds combat JSON; merge `collect_sheet_env_beasts` + `collect_beast_injured_seasons` into one `db.living()` pass; forward `CompileGraphs` from `host_dispatch.rs` into `CharacterDetail`, `Inventory`, `AbodeDetail`, `RefiningDetail`, and `views/dao.rs`; key `COMBAT_ENV_CACHE` on `Arc::as_ptr(gd)` / content digest; deprecate/remove deep-cloning `get_or_compile_combat_env` in favor of `get_or_compile_combat_env_arc`.

### RC505-P2-14 `[5C]` — Combat Compiler Parity Gaps: Substring Sword Check, Missing Beast `"life"`, `parse_guard_mode_conds` `<=`/Drops `"manual"`, `is_combat_worn_gear` Coverage, & `free_slots` Overflow
- **Locations:** `src/views/fight_compile_gear.rs:366, 490-518`, `src/views/fight_compile_beast.rs:378-424`, `src/views/fight_compile_loadout.rs:310-322`, `src/views/fight_companions.rs:642`.
- **Merged Sources:** `R5_N13 P2-5` (primary), `R5_N13 P2-6`, `R5_N13 P2-10`.
- **True Root Cause:**
  1. `fight_compile_gear.rs:366` checks `bk.contains("kiem") || bk.contains("sword")` instead of `gd.dao_do_tree.sword_bases` (`fighter_compiler_fast.gd:136-139`).
  2. `fight_compile_beast.rs:378-424` omits `"life"` on standalone beasts (needed by age/status effects).
  3. `parse_guard_mode_conds` (`fight_compile_gear.rs:490-518`) maps `"hp_lt_50"`/`"hp_lt_25"` to `"<="` instead of `"<"` and returns `None` for `"manual"` (causing manual-only arts to auto-fire!).
  4. `is_combat_worn_gear` (`fight_compile_loadout.rs:310-322`) checks only `weapon | body_gear`, omitting `ward_gear`/`ring`/`necklace`/`utility` artifacts for `Flesh Beats Treasure`.
  5. `push_lib_art` (`fight_companions.rs:642`) drops any art once `arts.len() >= cap` instead of overflowing eligible arts into `free_slots` (`artifact_active`, `escape`, `pill`, `feint`, `palm`).
- **Fix Spec:** Check `gd.dao_do_tree.sword_bases`; emit `"life"` on standalone beasts; emit `"<"` for `hp_lt_*` and an impossible/manual guard for `"manual"`; expand `is_combat_worn_gear` to all combat artifact roles per v1; allow `push_lib_art` to stamp `free_slot_kind` and overflow up to `free_slots[kind]` when ordinary slots are full.

### RC505-P2-15 `[5C]` — `views/mod.rs`: `portrait_cast_base_stage` Ignores `_gd`, `born_year`, and Elderly Cast Flags
- **Location:** `src/views/mod.rs:411-419`.
- **Merged Sources:** `R5_N13 P2-1` (primary).
- **True Root Cause:** `portrait_cast_base_stage` ignores `_gd` and reads only `extras["base_stage"|"portrait_base_stage"]`, ignoring `gd.world_history.people[cast_key]` `born_year` / `base_stage` / elderly metadata -> authored elder cast portraits select wrong `__p1`/`__p2` variants.
- **Fix Spec:** Look up `gd.and_then(|d| d.world_history.people.get_by_key(cast_key))` to resolve authored `base_stage` / initial aging phase matching v1 `portrait_picker.gd:24-85`.

### RC505-P2-16 `[5C]` — `views/tooltips.rs`: Raw Nested `[[r3|r3]]`/`[[s1|s1]]`/`[[thien_xu|thien_xu]]` Links, Missing `dao_do` Interpolation, Missing Prefixes, & `w.title` vs `way.name`
- **Location:** `src/views/tooltips.rs:66-175`.
- **Merged Sources:** `R5_N13 P2-2` (primary), `R5_H13 P3-4`.
- **True Root Cause:** Province, person, and sect tooltips emit raw unresolvable link markup (`[[r3|r3]]`, `[[s1|s1]]`, `[[thien_xu|thien_xu]]`) instead of resolved display names; glossary `"dao_do"` omits `8,066`/`8,933` count interpolation (unlike `story_wiki.rs:146-152`); `resolve_static_tooltip:138` misses prefixes `dao_node:`, `item:`, `trait:`, `formation:`; line `171` shows `w.title` while `story_wiki.rs:230` shows `way.name`.
- **Fix Spec:** Resolve region/sect display names inside `[[target|Display Name]]` links, share `dao_do` node/edge interpolation with `story_wiki.rs`, handle `dao_node:`, `item:`, `trait:`, and `formation:` prefixes, and align Way title/name display with `story_wiki.rs`.

### RC505-P2-17 `[5C]` — `views/lifecycle_codex.rs`: Omits 4 v1 Codex Catalogues (`hidden_slots`, Non-Alchemy Recipes, `legendary_items`/`treasures`, & `beast_families`/`insect` Species)
- **Location:** `src/views/lifecycle_codex.rs:203-330`.
- **Merged Sources:** `R5_N13 P2-3` (primary).
- **True Root Cause:** `push_codex_entries` omits `hidden_slots` (under `"secrets"`), non-alchemy crafting recipes (diagrams/talisman patterns/blueprints under `"recipes"`), `legendary_items` & `items_treasures` (under `"items"`), and `beast_families` & `creatures_linh_trung` species (under `"beasts"`).
- **Fix Spec:** Emit all 4 missing catalogues into their canonical Codex books with matching `known`/`seen`/`unknown` masking rules from `assets/data/meta_codex.json`.

### RC505-P2-18 `[5C]` — `views/story_wiki.rs`: Omits 4 v1 Item Groups, Variant Elements, `zh_CN` Non-Glossary Localization, & `dao_node` Slug Mismatch
- **Location:** `src/views/story_wiki.rs:140-340`.
- **Merged Sources:** `R5_N13 P2-4` (primary), `R5_H13 P2-5`.
- **True Root Cause:** `build_wiki_index_paged` omits pills/recipes, talismans, treasures, and artifact bases from `"item"` entries; hardcodes only 5 base elements (omitting variant elements from `character_elements.variants`); switches only `is_vi` vs English (ignoring `zh_CN` on non-glossary entries); emits `dao_node/{id}` while `apps/web/src/ui/windows/dao_do/dao_filters.ts:235` links `dao_do/node_{id}`.
- **Fix Spec:** Index pills, talismans, treasures, artifact bases, and variant elements (updating `wiki_category_counts` to match); add `zh_CN` labels/templates alongside `vi`/`en`; normalize `dao_node` slug resolution (accepting/aliasing `dao_do/node_{id}` and coordinating with `apps/web` handoff).

### RC505-P2-19 `[5C]` — `views/dao.rs`: `build_dao_way_graph` Ignores NPC `person_id` Subject & Preview `glimpse_offers` Hashes `session.seed` Instead of `host.seed`
- **Locations:** `src/views/dao.rs:411-425, 615`, `src/host_dispatch.rs:300-316`.
- **Merged Sources:** `R5_N19 P2-3` (primary), `R5_N19 P3-3`.
- **True Root Cause:** `build_dao_way_graph` always resolves `resolve_person_id(None, ...)` (player), so inspecting an NPC's Way shows the player's open nodes (paired with `sim-api` optional `person_id` on `ViewReq::DaoWayGraph`); `build_glimpse_offers:615` hashes `session.seed` instead of `host.seed` (which can diverge from `session.seed` on loaded saves until `RC505-P1-03` syncs them!).
- **Fix Spec:** Accept `requested_person_id: Option<&str>` in `build_dao_way_graph` (wired once `sim-api` adds optional `person_id` to `ViewReq::DaoWayGraph`) and pass authoritative `host.seed` into `build_glimpse_offers`.

### RC505-P2-20 `[5C]` — 6 Unused Imports Across `host_views.rs`, `views/mod.rs`, and `views/fight_compile_gear.rs`
- **Locations:** `src/host_views.rs:8` (`Breakdown`), `src/views/mod.rs:16` (`IdKey`), `src/views/fight_compile_gear.rs:10, 13, 14, 18` (`ladder`, `extract_root_state`, `SCOPE_TO_ENGINE`, `is_combat_element`).
- **Merged Sources:** `R5_H13 P2-1` (primary), `R5_N13 P3-1`.
- **True Root Cause:** Leftover imports after Wave 11 file splits (`tooltips.rs`, `fight_compile_beast.rs`).
- **Fix Spec:** Delete all 6 unused imports cleanly.

---

## P3 Root Causes (11 Verified — Hygiene, LOC Headroom, Micro-Allocations & Minor Polish)

### RC505-P3-01 `[5A]` — LOC Ceiling Headroom: `host.rs` (779/780) & `host_commands.rs` (769/780) Must Split Before Wave 12 Edits
- **Locations:** `src/host.rs:1-779`, `src/host_commands.rs:1-769`.
- **Merged Sources:** `R5_N11 P3-01` (primary), `R5_H11 P3-1`.
- **Fix Spec:** Split `host.rs` into `host.rs` (~475 LOC) + `host_hash.rs` (~140 LOC) + `host_tests.rs` (~165 LOC), and split `host_commands.rs` into `host_commands.rs` (~550 LOC) + `host_io.rs` (~220 LOC).

### RC505-P3-02 `[5A]` — `host_commands.rs`: `PassSeason` Default `"cultivate"` Verb & Misleading `RunTurnVerb` Observer Error Message
- **Location:** `src/host_commands.rs:50, 394`.
- **Merged Sources:** `R5_N11 P3-02` (primary).
- **Fix Spec:** Clarify `PassSeason` verb handoff with `mortal_pre_tick` (`RC505-P0-16`) and replace copy-paste `"Detach disabled while in observer mode."` at `host_commands.rs:394` with `"Turn verbs are disabled while in observer mode."`.

### RC505-P3-03 `[5A]` — Minor Parity Messages/Unwired Extras: `dao_an` Retired Message & `op_abode_sleep` Never Toggles `dormant_works`
- **Locations:** `src/actions/turn_cult_treasures.rs:43-48`, `src/actions/abode_beasts.rs:568`.
- **Merged Sources:** `R5_N11 P3-03` (primary).
- **Fix Spec:** Align `unseal_item` (`dao_an`) error message to v1 `game_session.gd:7285` (`"The seal finds nothing to open: the Đạo Đồ has no hidden clusters (rule 6, retired)."`), and toggle `dormant_works` in `op_abode_sleep` when sleeping/waking an abode.

### RC505-P3-04 `[5A]` — `actions/dao.rs:522-523`: `way_glimpse` Silently Falls Back to `offers.first()` on Out-of-Bounds `slot_index`
- **Location:** `src/actions/dao.rs:522-523`.
- **Merged Sources:** `R5_H11 P3-4` (primary).
- **Fix Spec:** Return `Err(("invalid_slot_index", ...))` when `slot_index >= offers.len()` instead of silently falling back to `offers.first()`; note `way_reroll_glimpse` command addition under `sim-api` handoff if needed.

### RC505-P3-05 `[5B]` — `ticker/helpers_cycles.rs`: Duplicate `normalize_storyteller_preset`, Non-Deduped Keystones Count, Dead Beasts in `beasts`, & Zero-Purity `bien_di`
- **Location:** `src/ticker/helpers_cycles.rs:11, 289, 341, 354`.
- **Merged Sources:** `R5_N12 P3-1` (primary), `R5_H12 P3-2`, `R5_H12 P3-4`. *(Also covers duplicate normalizer from `R5_N12 P3-3`.)*
- **Fix Spec:** Export `pub(crate) fn normalize_storyteller_preset` from `helpers_cycles.rs` (removing duplicate in `actions/observer.rs`); iterate deduplicated `uniq` for `keystones` count; count living owned beasts only (remove `.max(person.beasts.len())`); count only `bien_di` variants with purity `> 0.0`.

### RC505-P3-06 `[5B]` — `ticker/runtime.rs:167` `#[allow(dead_code)]` on `share_host_graphs` & Broad Test `#![allow]` Attributes
- **Locations:** `src/ticker/runtime.rs:167`, `tests/perf_ratchet.rs:9`, `tests/soak_35_checks.rs:3`.
- **Merged Sources:** `R5_H12 P3-3` (primary).
- **Fix Spec:** Remove `#[allow(dead_code)]` on `share_host_graphs` and wire it from `SimHost::attach_game_data` (eliminating duplicate `DaoDoGraph`/`MasteryIndex` builds); optionally narrow `#![allow]` in `perf_ratchet.rs` and `soak_35_checks.rs` (currently approved in `v2_check.py`).

### RC505-P3-07 `[5C]` — LOC Ceiling Headroom: `views/fight_compile.rs` (771), `views/mod.rs` (763), & `views/character.rs` (758) Must Split Before Wave 12 Edits
- **Locations:** `src/views/fight_compile.rs`, `src/views/mod.rs`, `src/views/character.rs`.
- **Merged Sources:** `R5_H13 P3-2` (primary).
- **Fix Spec:** Split `fight_compile.rs` -> `fight_compile_sheet.rs`, `views/mod.rs` -> `views/portraits.rs`, and `views/character.rs` -> `views/character_inventory.rs`.

### RC505-P3-08 `[5C]` — `active_in_combat` Default Inconsistency (`false` vs `true`) Across Beast Views & Combat Compiler
- **Locations:** `src/views/craft_abode.rs:547`, `src/views/character_sheet.rs:56`, `src/views/fight_companions.rs:64`.
- **Merged Sources:** `R5_N13 P3-3` (primary).
- **Fix Spec:** Align `craft_abode.rs:547` and `character_sheet.rs:56` to `b.active_in_combat.unwrap_or(true)` matching `fight_companions.rs:64` and v1 default for hatched beasts.

### RC505-P3-09 `[5C]` — `TechEntryView::side_tree_template` Hardcoded to `None` in Side-Tree View Builders
- **Locations:** `src/views/fight_companions.rs:366`, `src/views/dao_helpers.rs:67`.
- **Merged Sources:** `R5_N03 P3-06` (primary).
- **Fix Spec:** Populate `side_tree_template` from `entry.extras["side_tree_template"]` or template metadata when present instead of hardcoding `None`.

### RC505-P3-10 `[5C]` — `views/world_market.rs`: `lookup_good_meta` Ignores `locale` for Non-Talisman Goods & Fragile Tier Digit Parse
- **Location:** `src/views/world_market.rs:495, 514-548`.
- **Merged Sources:** `R5_H13 P3-3` (primary).
- **Fix Spec:** Respect `locale` in `lookup_good_meta` where localized names exist, and parse trailing tier digits safely (`rsplit_once` / `chars().rev().take_while(is_ascii_digit)`) in `market_class_base_value`.

### RC505-P3-11 `[5C]` — Unnecessary `.get(&key.to_owned())` `String` Allocations on `OrdMap<String, _>`
- **Locations:** `src/views/fight_compile_gear.rs:297,334,340,425`, `src/views/mod.rs`, `src/views/character.rs`, `src/views/dao.rs`, `src/host_views.rs`, etc.
- **Merged Sources:** `R5_X02 P3-01` (primary).
- **Fix Spec:** Call `map.get(key)` directly using `Borrow<str>` instead of allocating `&key.to_owned()` on hot view/compile paths.

---

## False Positives Rejected (3)

1. **`R5_N19 P1-14` — Claim: "`dao_an` (`unseal_item`) treasure is unimplemented and unconditionally returns `unseal_requires_target`; implement relic unsealing."**
   - **Line-Level Oracle Proof:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\session\game_session.gd:7284-7285`:
     ```gdscript
     if t.has("unseal_item"):
         return _fail("The seal finds nothing to open: the Đạo Đồ has no hidden clusters (rule 6, retired).")
     ```
   - **Verdict:** **REJECTED.** `dao_an` was deliberately retired in v1 Rule 6 because Đạo Đồ has no hidden clusters; implementing relic unsealing would violate v1 parity. (Only the v2 error text wording differs from v1, which is retained as `RC505-P3-03` from `R5_N11 P3-03`.)

2. **`R5_H13 P3-1` — Claim: "EOL check (`CRLF` vs `.gitattributes`)."**
   - **Line-Level Proof:** All `sim-session` `.rs` files are 100% LF (`CRLF=0`, `BareCR=0`), which strictly complies with root `.gitattributes` (`v2/** text eol=lf`).
   - **Verdict:** **REJECTED.** Informational confirmation, zero defect.

3. **`R5_H13 P3-6` — Claim: "`fight_compile.rs:470-476` `base_counts` includes reserved/consigned/destroyed equipped IDs."**
   - **Line-Level Proof:** `src/views/fight_compile.rs:192` filters `owned_items` via `.filter(|it| it.extras.get("destroyed_year").is_none_or(Value::is_null))` BEFORE `base_counts` is built at `:439-447`, so destroyed items are ALREADY excluded; iterating `equipped_ids` for Cap #1 dual-weapon count matches v1 `combat_power.gd:472-477` (`for eq_id in c.equipped`).
   - **Verdict:** **REJECTED.** Destroyed claim is factually false; remaining behavior is exact v1 parity.

---

## Cross-Crate Handoffs

All non-`sim-session` findings encountered across the 14 reports (plus `save_world.rs` outside RC5_05 scope and `sim-api` DTO additions required by `5C` views) are routed below:

### 1. `sim-api` (DTO & Wire Additions Required by `5C` Views & `apps/web`)
- **`DaoDoView` (`R5_N19 P0-1`, `R5_X04 P1-07`):** Add `pub has_pending_glimpse: bool` (so `DaoDoScreen` can unlock `glimpse_waiting` modals instead of softlocking!) and `DaoSideTreeDto::{free_remaining, free_available}` (`R5_N19 P2-4`).
- **`ViewReq::DaoWayGraph` (`R5_N19 P2-3`):** Add optional `person_id: Option<String>` so inspecting NPCs shows their open Way nodes (`RC505-P2-19`).
- **`Command::BarterCommit` (`R5_X04 P1-06`):** Add `player_boot_lt: f64` / `partner_boot_lt: f64` fields so `actions/economy.rs:175` stops hardcoding `0, 0`.
- **`CharacterView` & `TieRowDto` (`R5_N19 P1-17`, `R5_N20 P1-11`, `R5_X04 P1-05`, `R5_N20 P2-10`):** Add `co_residing: bool` to `CharacterView` and `TieRowDto`, `debt_strength: f64` (or clarify `debt_lt`) and `target_age: f64` to `TieRowDto`, `age`/`realm_index`/`alive`/`sex` to `CharacterTieSummaryDto` (`R5_N19 P2-11`).
- **`AbodeWorkDto`, `TalismanItemDto`, `InsectColonyDto`, `RefiningItemDto` (`R5_N19 P1-12, P2-5, P2-7, P2-8`):** Add `level`/`max_level` on `AbodeWorkDto`; `template_id` & `active_contexts: Vec<String>` on `TalismanItemDto`; `breed_target` & `realm_index` on `InsectColonyDto`; `template_id` on `RefiningItemDto`.
- **`QuestSummaryDto`, `MarketView`, `ItemCardDto`, `AuctionDetailView`/`AuctionLotDto`, `GreatProjectSummaryDto`, `SuccessionDetailView`, `WorldLegendsView`, `RankingRowDto`, `ViewReq::CharacterFinder`, `PendingModalPayload` (`R5_N20 P1-04, P1-07, P1-08, P1-09, P1-12, P1-13, P2-06, P2-07, P2-10`, `R5_X04 P1-07, P2-04, P2-06`):** Add `target_place_id`/`target_province_id`/`progress_pct` on `QuestSummaryDto`; `shadow_lots`/`has_shadow_desk`/`shadow_fence_mult`/`claim_box_count` on `MarketView` and lock flags on `ItemCardDto`; `player_entered` & `leader_name` on Auction DTOs; `public_access: bool` on `GreatProjectSummaryDto`; Karma balance/cost/heirloom-lock fields on `SuccessionDetailView`; `wars`/`relics`/`legends_total`/`fallen_legends_total` on `WorldLegendsView`; `age` on `RankingRowDto`/`LegendPersonDto`; exact `person_ids` & `location_filter` on `ViewReq::CharacterFinder`; `TribulationReward` variant on `PendingModalPayload`.
- **`sim-api` Unit Test & Settings (`R5_N01 P0-1, P2-1, P2-3, P3-2`):** Fix panic in `world_summary_defaults_music_flags_when_absent`, regenerate stale `bridge-types/{src,dist}`, fix `.js` ESM relative extensions, enforce `tooltip_close_grace >= 0.3`.

### 2. `sim-session` Save Lane (`save_world.rs` — Excluded from RC5_05)
- **`R5_X03 P2-06`:** `decode_world_ttd2` (`src/save_world.rs`) omits `session.player_id` parity check, escrow-payer existence check, and non-finite `f64` checks on `RestOwned`.

### 3. `sim-rules`
- **`R5_X02 P0-01` / `R5_N03 P0-01` / `R5_H13 P0-3`:** `E0425` undefined `key` in `StatSheet::total`.
- **`R5_N03 P0-02`:** Missing re-export `character::add_dan_doc` (`E0425`).
- **`R5_X02 P0-05` / `R5_N03 P1-01`:** `character::rules::linh_luc` double-applies `comp_strength`.
- **`R5_X02 P1-01` / `R5_N03 P1-02`:** `merge_way_held_effects` overwrites Dao Do ownership / `Nirvana` dedup in `stat_sheet.rs`.
- **`R5_X02 P1-06` / `R5_N03 P1-06`:** `build_gen::unspent_tree_points` adds `__free_spent__` as spent & reads nonexistent `extras["way_points_spent"]`.
- **`R5_X02 P1-08`:** `generate_for_person` & `refresh_power_impl` omit `held_effects`.
- **`R5_X02 P1-10`:** `plan_craft`/`plan_refine`/`recipe_quote_gd` award kiln bonus when purse falls back to non-kiln.
- **`R5_X02 P2-04, P2-05, P2-08, P2-09, P2-10` & `R5_N03 P2-01, P2-05, P2-06, P2-08, P3-01, P3-02, P3-04, P3-05`:** `StatSheet::new` clones, `BUILD_GEN_CACHE`, `sync_natal_pause`, `only_tag` aliases, `total_except_kinds`, `abode_eff_level` unread in Phase 3, `way_glimpse` `tech_kinds`, `cong_phap::technique_entry`, `side_tree::trees_for` sort, `rival_cap_conflict_gd` symmetry, `text/bilingual.rs:199` banned `#[allow]` (`R5_X04 P1-01`).

### 4. `sim-combat`
- **`R5_X02 P2-01`:** 44 compiler functions take `&mut Constants` despite immutable `intern_tag(&self)` (forcing `Constants::clone()` per compile/wave/fight).
- **`R5_X02 P2-07`:** `compile_sim_build_json` omits `p.shrink_to_fit()`.

### 5. `sim-data`
- **`R5_N02 P1-1, P1-4, P2-1..P2-4, P3-1..P3-4`:** Add bare-ID aliases in `ingest_traits_full` (fixes all 6 downstream lookup sites including `sim-session`), guard `release_template_library_duplicates()` against cache poison, fix `check_cast_ratings_digest`, `check_social_and_ages_configs`, `load_sharded_stem`, default coercions, `base_slots` order, `made_by` nulls, `parse_dao_do_map`, and symlink check.

### 6. `sim-state`
- **`R5_X03 P0-01`:** `E0425` undefined `on_settled` in `MoneyLedger::pay_out_npcs`.

### 7. `sim-world`
- **`R5_X03 P0-02, P0-03` / `R5_N02 P0-1, P0-2`:** `E0432`/`E0412` unexported `sim_data` imports (`NpcTraitsRecord`, `HerbGroundEntry`) & `E0255` duplicate `war_defense_mult`.
- **`R5_X03 P1-01, P1-02, P1-03 (npc_death), P1-04, P1-12, P1-13 (pruning), P2-01, P2-02 (dissolved minor sects)`:** `"mk:s*"` `MarketKey` mismatch, auction `reconcile_player_refunds` black hole, `npc_death` frozen predecessor purse & `by_clan`, direct `by_place`/`by_province` index bypasses, AI `"vassal"` war `RegionId` bug, `S11_prune` reading `world.extras` instead of typed fields, barter resale lock/cap, plus 7 banned `#[allow(clippy::too_many_arguments)]` (`R5_X04 P1-01`).

### 8. `sim-story`
- **`R5_X03 P0-04, P0-05, P0-06, P0-07` / `R5_N02 P0-3, P0-4`:** `E0583` `arcs_climax.rs`, `E0609` `db.world.year/season`, `E0515` `CachedStoryData` ref, `E0308`/`E0599` `t.def`, `E0063` `GainedTraitRecord.target`, `E0560` `EventFollowupRecord`.
- **`R5_X03 P1-01, P1-03 (succession.rs), P1-11 (scenario_effects.rs), P1-13 (dynamic_ages/evergreen/interaction), P3-04`:** `"mk:s*"` `MarketKey`, `settle_heir_estate` premature `is_player = true` & orphaned beast `owner_id`, `scenario_effects` orphan wars/truces, `w_storyteller_rules` & `it.extras` typed-field splits, `truce_until` naming.

### 9. `apps/web`, `apps/desktop`, & `v2/tools`
- **`apps/web`:** `R5_H13 P1-1` / `R5_X04 P1-03` / `R5_N20 P1-01, P1-02` (`TitleNewGameModal` & `ObserverJournalOverlay` storyteller preset regression); `R5_N11 P1-02` (`SHARED_CORE_DATA_FILES` missing `l10n/{en,zh_CN}/npc_dialogue_lines.json`); `R5_N19` web UI findings (`P1-1, P1-2, P1-4, P1-7, P1-9, P2-1, P2-2, P2-9, P2-12, P3-1, P3-2`); `R5_N20` web UI findings (`P0-02` Reincarnate/End button, `P1-03, P1-05, P1-06, P1-14, P1-15, P1-16, P2-01..P2-09, P3-01..P3-04`); `R5_X04 P0-08` (wire `sect_learn_manual` / `set_cong_phap_slot`), `P1-04, P1-08, P1-09, P1-12, P1-13, P2-01, P2-03, P2-06, P3-02`; `R5_H13 P2-5, P2-6` (`dao_filters.ts` slug & `sect_helpers.ts` rank labels); `R5_N01 P3-1`.
- **`apps/desktop` & `v2/tools`:** `R5_X04 P0-01..P0-05, P1-01 (locks/v2_check_scanners/bridge-types-dist), P1-02, P2-02, P2-05, P3-01`.

---

## Complete 282-Item Traceability Matrix (100% Auditable Accounting)

| Report | Raw ID | Raw Sev | Disposition | Target RC / Reason |
|---|---|---|---|---|
| `R5_N11` | `P0-01` | P0 | `PRIMARY` | `RC505-P0-02` |
| `R5_N11` | `P0-02` | P0 | `PRIMARY` | `RC505-P0-20` (world_misc side -> `RC505-P1-01`) |
| `R5_N11` | `P0-03` | P0 | `PRIMARY` | `RC505-P0-13` |
| `R5_N11` | `P0-04` | P0 | `PRIMARY` | `RC505-P0-04` |
| `R5_N11` | `P0-05` | P0 | `PRIMARY` | `RC505-P0-03` |
| `R5_N11` | `P0-06` | P0 | `PRIMARY` | `RC505-P0-05` |
| `R5_N11` | `P0-07` | P0 | `PRIMARY` | `RC505-P0-06` |
| `R5_N11` | `P0-08` | P0 | `PRIMARY` | `RC505-P0-07` |
| `R5_N11` | `P0-09` | P0 | `PRIMARY` | `RC505-P0-08` |
| `R5_N11` | `P1-01` | P1 | `PRIMARY` | `RC505-P1-32` |
| `R5_N11` | `P1-02` | P1 | `PRIMARY` | `RC505-P1-04` |
| `R5_N11` | `P1-03` | P1 | `MERGED` | `RC505-P0-14` |
| `R5_N11` | `P1-04` | P1 | `PRIMARY` | `RC505-P1-06` |
| `R5_N11` | `P1-05` | P1 | `MERGED` | `RC505-P1-06` |
| `R5_N11` | `P1-06` | P1 | `PRIMARY` | `RC505-P1-07` |
| `R5_N11` | `P1-07` | P1 | `MERGED` | `RC505-P1-07` |
| `R5_N11` | `P1-08` | P1 | `MERGED` | `RC505-P0-11` |
| `R5_N11` | `P1-09` | P1 | `PRIMARY` | `RC505-P1-09` |
| `R5_N11` | `P1-10` | P1 | `MERGED` | `RC505-P1-09` |
| `R5_N11` | `P1-11` | P1 | `PRIMARY` | `RC505-P1-10` |
| `R5_N11` | `P1-12` | P1 | `PRIMARY` | `RC505-P1-05` |
| `R5_N11` | `P1-13` | P1 | `PRIMARY` | `RC505-P1-02` (travel side -> `RC505-P1-03`) |
| `R5_N11` | `P1-14` | P1 | `MERGED` | `RC505-P0-01` |
| `R5_N11` | `P2-01` | P2 | `MERGED` | `RC505-P1-11` |
| `R5_N11` | `P2-02` | P2 | `MERGED` | `RC505-P1-14` (perk side -> `RC505-P2-03`) |
| `R5_N11` | `P2-03` | P2 | `PRIMARY` | `RC505-P2-02` |
| `R5_N11` | `P2-04` | P2 | `PRIMARY` | `RC505-P2-04` |
| `R5_N11` | `P2-05` | P2 | `PRIMARY` | `RC505-P2-05` |
| `R5_N11` | `P2-06` | P2 | `PRIMARY` | `RC505-P2-03` |
| `R5_N11` | `P3-01` | P3 | `PRIMARY` | `RC505-P3-01` |
| `R5_N11` | `P3-02` | P3 | `PRIMARY` | `RC505-P3-02` |
| `R5_N11` | `P3-03` | P3 | `PRIMARY` | `RC505-P3-03` |
| `R5_H11` | `P0-1` | P0 | `PRIMARY` | `RC505-P0-16` |
| `R5_H11` | `P0-2` | P0 | `MERGED` | `RC505-P0-08` |
| `R5_H11` | `P0-3` | P0 | `MERGED` | `RC505-P0-06` |
| `R5_H11` | `P0-4` | P0 | `MERGED` | `RC505-P0-06` |
| `R5_H11` | `P0-5` | P0 | `PRIMARY` | `RC505-P0-11` |
| `R5_H11` | `P0-6` | P0 | `MERGED` | `RC505-P0-03` |
| `R5_H11` | `P1-1` | P1 | `MERGED` | `RC505-P0-02` |
| `R5_H11` | `P1-2` | P1 | `PRIMARY` | `RC505-P1-03` (SaveSlots side -> `RC505-P1-32`) |
| `R5_H11` | `P1-3` | P1 | `PRIMARY` | `RC505-P1-01` |
| `R5_H11` | `P1-4` | P1 | `MERGED` | `RC505-P0-20` |
| `R5_H11` | `P1-5` | P1 | `MERGED` | `RC505-P0-13` |
| `R5_H11` | `P1-6` | P1 | `MERGED` | `RC505-P0-05` |
| `R5_H11` | `P1-7` | P1 | `MERGED` | `RC505-P1-06` |
| `R5_H11` | `P1-8` | P1 | `MERGED` | `RC505-P1-09` |
| `R5_H11` | `P1-9` | P1 | `MERGED` | `RC505-P1-11` |
| `R5_H11` | `P1-10` | P1 | `MERGED` | `RC505-P0-04` |
| `R5_H11` | `P1-11` | P1 | `MERGED` | `RC505-P1-05` |
| `R5_H11` | `P1-12` | P1 | `MERGED` | `RC505-P1-04` |
| `R5_H11` | `P1-13` | P1 | `MERGED` | `RC505-P0-06` |
| `R5_H11` | `P2-1` | P2 | `MERGED` | `RC505-P1-09` |
| `R5_H11` | `P2-2` | P2 | `MERGED` | `RC505-P0-07` |
| `R5_H11` | `P2-3` | P2 | `MERGED` | `RC505-P1-02` |
| `R5_H11` | `P2-4` | P2 | `MERGED` | `RC505-P0-14` |
| `R5_H11` | `P2-5` | P2 | `MERGED` | `RC505-P0-09` |
| `R5_H11` | `P2-6` | P2 | `MERGED` | `RC505-P1-14` |
| `R5_H11` | `P2-7` | P2 | `MERGED` | `RC505-P1-08` (economy_craft part -> `RC505-P0-09`) |
| `R5_H11` | `P2-8` | P2 | `MERGED` | `RC505-P0-11` |
| `R5_H11` | `P2-9` | P2 | `MERGED` | `RC505-P1-09` |
| `R5_H11` | `P2-10` | P2 | `PRIMARY` | `RC505-P2-01` |
| `R5_H11` | `P2-11` | P2 | `MERGED` | `RC505-P2-02` |
| `R5_H11` | `P2-12` | P2 | `MERGED` | `RC505-P2-05` |
| `R5_H11` | `P3-1` | P3 | `MERGED` | `RC505-P3-01` |
| `R5_H11` | `P3-2` | P3 | `MERGED` | `RC505-P2-03` |
| `R5_H11` | `P3-3` | P3 | `MERGED` | `RC505-P1-14` |
| `R5_H11` | `P3-4` | P3 | `PRIMARY` | `RC505-P3-04` |
| `R5_H11` | `P3-5` | P3 | `MERGED` | `RC505-P2-01` (`_fight_id` -> `RC505-P1-06`) |
| `R5_H11` | `P3-6` | P3 | `MERGED` | `RC505-P2-05` |
| `R5_H11` | `P3-7` | P3 | `MERGED` | `RC505-P1-10` |
| `R5_H11` | `P3-8` | P3 | `MERGED` | `RC505-P1-07` |
| `R5_N12` | `P0-1` | P0 | `PRIMARY` | `RC505-P0-15` |
| `R5_N12` | `P0-2` | P0 | `PRIMARY` | `RC505-P0-18` |
| `R5_N12` | `P0-3` | P0 | `PRIMARY` | `RC505-P0-19` |
| `R5_N12` | `P0-4` | P0 | `MERGED` | `RC505-P0-19` |
| `R5_N12` | `P1-1` | P1 | `MERGED` | `RC505-P0-18` |
| `R5_N12` | `P1-2` | P1 | `PRIMARY` | `RC505-P1-17` |
| `R5_N12` | `P1-3` | P1 | `PRIMARY` | `RC505-P1-16` (ops_world side -> `RC505-P1-24`) |
| `R5_N12` | `P1-4` | P1 | `MERGED` | `RC505-P1-16` |
| `R5_N12` | `P1-5` | P1 | `PRIMARY` | `RC505-P1-23` |
| `R5_N12` | `P1-6` | P1 | `PRIMARY` | `RC505-P1-22` |
| `R5_N12` | `P1-7` | P1 | `MERGED` | `RC505-P0-20` |
| `R5_N12` | `P1-8` | P1 | `PRIMARY` | `RC505-P1-19` |
| `R5_N12` | `P1-9` | P1 | `PRIMARY` | `RC505-P1-20` |
| `R5_N12` | `P2-1` | P2 | `MERGED` | `RC505-P1-17` |
| `R5_N12` | `P2-2` | P2 | `MERGED` | `RC505-P1-18` |
| `R5_N12` | `P2-3` | P2 | `PRIMARY` | `RC505-P2-06` |
| `R5_N12` | `P2-4` | P2 | `MERGED` | `RC505-P1-25` |
| `R5_N12` | `P2-5` | P2 | `MERGED` | `RC505-P1-21` |
| `R5_N12` | `P2-6` | P2 | `PRIMARY` | `RC505-P2-08` |
| `R5_N12` | `P2-7` | P2 | `PRIMARY` | `RC505-P2-11` |
| `R5_N12` | `P3-1` | P3 | `PRIMARY` | `RC505-P3-05` |
| `R5_N12` | `P3-2` | P3 | `MERGED` | `RC505-P2-11` |
| `R5_N12` | `P3-3` | P3 | `MERGED` | `RC505-P2-10` (dup normalizer -> `RC505-P3-05`) |
| `R5_N12` | `P3-4` | P3 | `MERGED` | `RC505-P2-12` |
| `R5_H12` | `P0-1` | P0 | `MERGED` | `RC505-P0-19` |
| `R5_H12` | `P0-2` | P0 | `MERGED` | `RC505-P0-15` |
| `R5_H12` | `P0-3` | P0 | `MERGED` | `RC505-P0-20` |
| `R5_H12` | `P1-1` | P1 | `PRIMARY` | `RC505-P1-24` |
| `R5_H12` | `P1-2` | P1 | `MERGED` | `RC505-P1-16` |
| `R5_H12` | `P1-3` | P1 | `MERGED` | `RC505-P1-16` |
| `R5_H12` | `P1-4` | P1 | `MERGED` | `RC505-P1-17` |
| `R5_H12` | `P1-5` | P1 | `MERGED` | `RC505-P1-18` (named items -> `RC505-P0-18`) |
| `R5_H12` | `P1-6` | P1 | `MERGED` | `RC505-P1-22` |
| `R5_H12` | `P1-7` | P1 | `PRIMARY` | `RC505-P1-25` (tribulation -> `RC505-P1-23`) |
| `R5_H12` | `P1-8` | P1 | `MERGED` | `RC505-P1-19` |
| `R5_H12` | `P1-9` | P1 | `PRIMARY` | `RC505-P1-21` |
| `R5_H12` | `P2-1` | P2 | `MERGED` | `RC505-P1-21` |
| `R5_H12` | `P2-2` | P2 | `MERGED` | `RC505-P2-09` |
| `R5_H12` | `P2-3` | P2 | `PRIMARY` | `RC505-P2-09` |
| `R5_H12` | `P2-4` | P2 | `MERGED` | `RC505-P2-09` |
| `R5_H12` | `P2-5` | P2 | `MERGED` | `RC505-P1-24` |
| `R5_H12` | `P2-6` | P2 | `MERGED` | `RC505-P0-18` |
| `R5_H12` | `P2-7` | P2 | `MERGED` | `RC505-P1-17` |
| `R5_H12` | `P2-8` | P2 | `PRIMARY` | `RC505-P2-07` |
| `R5_H12` | `P2-9` | P2 | `MERGED` | `RC505-P1-20` |
| `R5_H12` | `P2-10` | P2 | `MERGED` | `RC505-P2-11` |
| `R5_H12` | `P2-11` | P2 | `PRIMARY` | `RC505-P2-12` |
| `R5_H12` | `P2-12` | P2 | `PRIMARY` | `RC505-P2-10` (tribulation -> `RC505-P1-23`) |
| `R5_H12` | `P3-1` | P3 | `PRIMARY` | `RC505-P1-26` |
| `R5_H12` | `P3-2` | P3 | `MERGED` | `RC505-P3-05` |
| `R5_H12` | `P3-3` | P3 | `PRIMARY` | `RC505-P3-06` |
| `R5_H12` | `P3-4` | P3 | `MERGED` | `RC505-P3-05` |
| `R5_H12` | `P3-5` | P3 | `MERGED` | `RC505-P0-20` |
| `R5_H12` | `P3-6` | P3 | `MERGED` | `RC505-P2-11` |
| `R5_H12` | `P3-7` | P3 | `MERGED` | `RC505-P2-06` |
| `R5_H12` | `P3-8` | P3 | `MERGED` | `RC505-P2-08` |
| `R5_N13` | `P0-1` | P0 | `PRIMARY` | `RC505-P0-21` |
| `R5_N13` | `P0-2` | P0 | `MERGED` | `RC505-P0-21` |
| `R5_N13` | `P0-3` | P0 | `MERGED` | `RC505-P0-21` |
| `R5_N13` | `P0-4` | P0 | `PRIMARY` | `RC505-P0-22` |
| `R5_N13` | `P0-5` | P0 | `PRIMARY` | `RC505-P0-23` |
| `R5_N13` | `P0-6` | P0 | `PRIMARY` | `RC505-P0-24` |
| `R5_N13` | `P1-1` | P1 | `PRIMARY` | `RC505-P1-27` |
| `R5_N13` | `P1-2` | P1 | `MERGED` | `RC505-P1-27` |
| `R5_N13` | `P1-3` | P1 | `MERGED` | `RC505-P1-27` |
| `R5_N13` | `P1-4` | P1 | `PRIMARY` | `RC505-P1-28` |
| `R5_N13` | `P1-5` | P1 | `PRIMARY` | `RC505-P1-29` |
| `R5_N13` | `P1-6` | P1 | `MERGED` | `RC505-P2-13` |
| `R5_N13` | `P1-7` | P1 | `MERGED` | `RC505-P0-22` |
| `R5_N13` | `P1-8` | P1 | `PRIMARY` | `RC505-P1-35` |
| `R5_N13` | `P1-9` | P1 | `PRIMARY` | `RC505-P1-37` |
| `R5_N13` | `P1-10` | P1 | `PRIMARY` | `RC505-P1-30` |
| `R5_N13` | `P2-1` | P2 | `PRIMARY` | `RC505-P2-15` |
| `R5_N13` | `P2-2` | P2 | `PRIMARY` | `RC505-P2-16` |
| `R5_N13` | `P2-3` | P2 | `PRIMARY` | `RC505-P2-17` |
| `R5_N13` | `P2-4` | P2 | `PRIMARY` | `RC505-P2-18` |
| `R5_N13` | `P2-5` | P2 | `PRIMARY` | `RC505-P2-14` |
| `R5_N13` | `P2-6` | P2 | `MERGED` | `RC505-P2-14` |
| `R5_N13` | `P2-7` | P2 | `MERGED` | `RC505-P2-13` |
| `R5_N13` | `P2-8` | P2 | `MERGED` | `RC505-P1-38` |
| `R5_N13` | `P2-9` | P2 | `MERGED` | `RC505-P1-37` |
| `R5_N13` | `P2-10` | P2 | `MERGED` | `RC505-P2-14` |
| `R5_N13` | `P3-1` | P3 | `MERGED` | `RC505-P2-20` |
| `R5_N13` | `P3-2` | P3 | `MERGED` | `RC505-P1-39` |
| `R5_N13` | `P3-3` | P3 | `PRIMARY` | `RC505-P3-08` |
| `R5_N13` | `P3-4` | P3 | `MERGED` | `RC505-P1-33` |
| `R5_N13` | `P3-5` | P3 | `MERGED` | `RC505-P1-36` |
| `R5_H13` | `P0-1` | P0 | `MERGED` | `RC505-P0-21` |
| `R5_H13` | `P0-2` | P0 | `MERGED` | `RC505-P0-21` |
| `R5_H13` | `P1-2` | P1 | `MERGED` | `RC505-P1-27` |
| `R5_H13` | `P1-3` | P1 | `PRIMARY` | `RC505-P1-33` |
| `R5_H13` | `P1-4` | P1 | `MERGED` | `RC505-P0-23` (belt pills -> `RC505-P0-24`) |
| `R5_H13` | `P1-5` | P1 | `MERGED` | `RC505-P1-35` |
| `R5_H13` | `P2-1` | P2 | `PRIMARY` | `RC505-P2-20` |
| `R5_H13` | `P2-2` | P2 | `MERGED` | `RC505-P1-27` |
| `R5_H13` | `P2-3` | P2 | `MERGED` | `RC505-P1-30` |
| `R5_H13` | `P2-4` | P2 | `MERGED` | `RC505-P1-38` |
| `R5_H13` | `P2-5` | P2 | `MERGED` | `RC505-P2-18` |
| `R5_H13` | `P2-6` | P2 | `MERGED` | `RC505-P1-31` |
| `R5_H13` | `P2-7` | P2 | `MERGED` | `RC505-P1-35` |
| `R5_H13` | `P2-8` | P2 | `MERGED` | `RC505-P2-13` |
| `R5_H13` | `P2-9` | P2 | `MERGED` | `RC505-P2-13` |
| `R5_H13` | `P3-1` | P3 | `FALSE_POSITIVE` | 0 CRLF; `.gitattributes` enforces `eol=lf` |
| `R5_H13` | `P3-2` | P3 | `PRIMARY` | `RC505-P3-07` |
| `R5_H13` | `P3-3` | P3 | `PRIMARY` | `RC505-P3-10` |
| `R5_H13` | `P3-4` | P3 | `MERGED` | `RC505-P2-16` |
| `R5_H13` | `P3-5` | P3 | `MERGED` | `RC505-P1-27` |
| `R5_H13` | `P3-6` | P3 | `FALSE_POSITIVE` | `destroyed_year` already filtered at `fight_compile.rs:192`; v1 parity |
| `R5_X02` | `P0-02` | P0 | `MERGED` | `RC505-P0-21` |
| `R5_X02` | `P0-03` | P0 | `MERGED` | `RC505-P0-21` |
| `R5_X02` | `P0-04` | P0 | `PRIMARY` | `RC505-P0-01` |
| `R5_X02` | `P0-06` | P0 | `PRIMARY` | `RC505-P0-12` |
| `R5_X02` | `P0-07` | P0 | `PRIMARY` | `RC505-P0-09` |
| `R5_X02` | `P0-08` | P0 | `PRIMARY` | `RC505-P0-10` |
| `R5_X02` | `P0-09` | P0 | `MERGED` | `RC505-P0-11` |
| `R5_X02` | `P1-01` | P1 | `MERGED` | `RC505-P1-27` |
| `R5_X02` | `P1-02` | P1 | `MERGED` | `RC505-P1-27` |
| `R5_X02` | `P1-03` | P1 | `MERGED` | `RC505-P1-27` |
| `R5_X02` | `P1-04` | P1 | `MERGED` | `RC505-P1-27` |
| `R5_X02` | `P1-05` | P1 | `PRIMARY` | `RC505-P1-40` (also `P1-02`, `P1-11`, `P1-35`) |
| `R5_X02` | `P1-07` | P1 | `MERGED` | `RC505-P1-11` |
| `R5_X02` | `P1-09` | P1 | `PRIMARY` | `RC505-P1-18` |
| `R5_X02` | `P1-11` | P1 | `PRIMARY` | `RC505-P1-08` |
| `R5_X02` | `P1-12` | P1 | `MERGED` | `RC505-P1-08` |
| `R5_X02` | `P1-13` | P1 | `MERGED` | `RC505-P0-09` (talisman slotting -> `RC505-P1-07`) |
| `R5_X02` | `P1-14` | P1 | `MERGED` | `RC505-P0-12` (also `P1-02`, `P1-23`) |
| `R5_X02` | `P1-15` | P1 | `PRIMARY` | `RC505-P1-14` |
| `R5_X02` | `P2-02` | P2 | `PRIMARY` | `RC505-P2-13` |
| `R5_X02` | `P2-03` | P2 | `MERGED` | `RC505-P2-13` |
| `R5_X02` | `P2-06` | P2 | `MERGED` | `RC505-P2-05` |
| `R5_X02` | `P2-11` | P2 | `MERGED` | `RC505-P1-11` |
| `R5_X02` | `P3-01` | P3 | `PRIMARY` | `RC505-P3-11` |
| `R5_X02` | `P3-02` | P3 | `MERGED` | `RC505-P2-13` |
| `R5_X02` | `P3-03` | P3 | `MERGED` | `RC505-P1-02` |
| `R5_X03` | `P0-08` | P0 | `MERGED` | `RC505-P0-15` |
| `R5_X03` | `P0-09` | P0 | `MERGED` | `RC505-P0-01` (4 views files -> `RC505-P0-21`) |
| `R5_X03` | `P1-03` | P1 | `MERGED` | `RC505-P0-13` |
| `R5_X03` | `P1-05` | P1 | `MERGED` | `RC505-P1-02` |
| `R5_X03` | `P1-06` | P1 | `MERGED` | `RC505-P0-05` |
| `R5_X03` | `P1-07` | P1 | `PRIMARY` | `RC505-P1-12` |
| `R5_X03` | `P1-08` | P1 | `MERGED` | `RC505-P0-20` |
| `R5_X03` | `P1-09` | P1 | `MERGED` | `RC505-P1-12` (sealing -> `P0-11`, travel -> `P1-19`) |
| `R5_X03` | `P1-10` | P1 | `MERGED` | `RC505-P0-03` (herbs -> `RC505-P0-06`) |
| `R5_X03` | `P1-11` | P1 | `PRIMARY` | `RC505-P1-31` |
| `R5_X03` | `P1-13` | P1 | `MERGED` | `RC505-P1-02` (also `P1-11`, `P1-35`) |
| `R5_X03` | `P2-02` | P2 | `MERGED` | `RC505-P0-19` (found_sect -> `RC505-P1-25`) |
| `R5_X03` | `P2-03` | P2 | `MERGED` | `RC505-P1-12` |
| `R5_X03` | `P2-04` | P2 | `MERGED` | `RC505-P0-09` |
| `R5_X03` | `P2-05` | P2 | `MERGED` | `RC505-P0-12` (end_player_life -> `RC505-P1-02`) |
| `R5_X03` | `P2-07` | P2 | `MERGED` | `RC505-P1-26` |
| `R5_X03` | `P2-08` | P2 | `MERGED` | `RC505-P1-06` |
| `R5_X03` | `P2-09` | P2 | `MERGED` | `RC505-P1-15` (also `P1-16`, `P0-13`) |
| `R5_X03` | `P3-01` | P3 | `MERGED` | `RC505-P1-32` |
| `R5_X03` | `P3-02` | P3 | `MERGED` | `RC505-P2-05` |
| `R5_X03` | `P3-03` | P3 | `MERGED` | `RC505-P2-03` |
| `R5_X04` | `P0-06` | P0 | `MERGED` | `RC505-P0-06` |
| `R5_X04` | `P0-07` | P0 | `MERGED` | `RC505-P1-12` |
| `R5_X04` | `P0-08` | P0 | `MERGED` | `RC505-P0-08` |
| `R5_X04` | `P1-01` | P1 | `MERGED` | `RC505-P0-21` (3 `sim-session` banned allows) |
| `R5_X04` | `P1-06` | P1 | `MERGED` | `RC505-P1-12` |
| `R5_X04` | `P1-10` | P1 | `MERGED` | `RC505-P0-08` (also `P0-10`, `P1-38`) |
| `R5_X04` | `P1-11` | P1 | `MERGED` | `RC505-P0-14` |
| `R5_X04` | `P2-06` | P2 | `MERGED` | `RC505-P1-36` (pending tribulation reward modal) |
| `R5_N01` | `P1-1` | P1 | `MERGED` | `RC505-P1-05` |
| `R5_N01` | `P1-2` | P1 | `MERGED` | `RC505-P1-33` |
| `R5_N01` | `P2-2` | P2 | `MERGED` | `RC505-P1-05` |
| `R5_N02` | `P1-1` | P1 | `MERGED` | `RC505-P1-26` (character.rs site -> `RC505-P1-37`) |
| `R5_N02` | `P1-2` | P1 | `PRIMARY` | `RC505-P1-15` (also `P1-11`, `P1-40`) |
| `R5_N02` | `P1-4` | P1 | `MERGED` | `RC505-P1-04` |
| `R5_N02` | `P1-5` | P1 | `MERGED` | `RC505-P1-16` |
| `R5_N03` | `P0-03` | P0 | `MERGED` | `RC505-P0-01` |
| `R5_N03` | `P0-04` | P0 | `MERGED` | `RC505-P0-21` |
| `R5_N03` | `P0-05` | P0 | `MERGED` | `RC505-P0-21` |
| `R5_N03` | `P1-02` | P1 | `MERGED` | `RC505-P1-27` |
| `R5_N03` | `P1-03` | P1 | `MERGED` | `RC505-P1-11` |
| `R5_N03` | `P1-04` | P1 | `PRIMARY` | `RC505-P1-11` |
| `R5_N03` | `P1-05` | P1 | `MERGED` | `RC505-P1-27` |
| `R5_N03` | `P1-07` | P1 | `MERGED` | `RC505-P1-11` |
| `R5_N03` | `P1-08` | P1 | `MERGED` | `RC505-P1-02` |
| `R5_N03` | `P1-09` | P1 | `MERGED` | `RC505-P0-04` |
| `R5_N03` | `P2-02` | P2 | `MERGED` | `RC505-P1-27` |
| `R5_N03` | `P2-03` | P2 | `MERGED` | `RC505-P1-18` |
| `R5_N03` | `P2-04` | P2 | `MERGED` | `RC505-P1-20` |
| `R5_N03` | `P2-07` | P2 | `MERGED` | `RC505-P1-02` |
| `R5_N03` | `P3-03` | P3 | `MERGED` | `RC505-P1-11` (slip -> `RC505-P0-04`) |
| `R5_N03` | `P3-06` | P3 | `PRIMARY` | `RC505-P3-09` |
| `R5_N19` | `P0-2` | P0 | `PRIMARY` | `RC505-P0-17` |
| `R5_N19` | `P0-3` | P0 | `MERGED` | `RC505-P0-06` |
| `R5_N19` | `P1-3` | P1 | `PRIMARY` | `RC505-P1-13` |
| `R5_N19` | `P1-5` | P1 | `MERGED` | `RC505-P1-07` |
| `R5_N19` | `P1-6` | P1 | `MERGED` | `RC505-P1-07` |
| `R5_N19` | `P1-8` | P1 | `PRIMARY` | `RC505-P1-38` |
| `R5_N19` | `P1-10` | P1 | `MERGED` | `RC505-P1-38` |
| `R5_N19` | `P1-11` | P1 | `MERGED` | `RC505-P1-38` (economy_craft -> `RC505-P0-06`) |
| `R5_N19` | `P1-12` | P1 | `MERGED` | `RC505-P1-38` (DTO part -> `sim-api` handoff) |
| `R5_N19` | `P1-13` | P1 | `MERGED` | `RC505-P0-06` |
| `R5_N19` | `P1-14` | P1 | `FALSE_POSITIVE` | v1 `game_session.gd:7284-7285` explicitly retires `dao_an` (rule 6) |
| `R5_N19` | `P1-15` | P1 | `PRIMARY` | `RC505-P1-36` |
| `R5_N19` | `P1-16` | P1 | `MERGED` | `RC505-P1-36` |
| `R5_N19` | `P2-3` | P2 | `PRIMARY` | `RC505-P2-19` |
| `R5_N19` | `P2-6` | P2 | `MERGED` | `RC505-P1-38` (character_sheet -> `RC505-P1-40`) |
| `R5_N19` | `P2-8` | P2 | `MERGED` | `RC505-P1-38` |
| `R5_N19` | `P2-10` | P2 | `MERGED` | `RC505-P0-12` |
| `R5_N19` | `P3-3` | P3 | `MERGED` | `RC505-P2-19` |
| `R5_N20` | `P0-01` | P0 | `PRIMARY` | `RC505-P0-25` |
| `R5_N20` | `P0-02` | P0 | `PRIMARY` | `RC505-P0-14` |
| `R5_N20` | `P1-08` | P1 | `MERGED` | `RC505-P1-12` |
| `R5_N20` | `P1-10` | P1 | `MERGED` | `RC505-P1-12` |
| `R5_N20` | `P1-11` | P1 | `PRIMARY` | `RC505-P1-34` |
| `R5_N20` | `P1-12` | P1 | `PRIMARY` | `RC505-P1-39` |
| `R5_N20` | `P2-08` | P2 | `MERGED` | `RC505-P2-10` |
