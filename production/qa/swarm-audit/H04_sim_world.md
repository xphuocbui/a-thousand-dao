# H04 Adversarial Regression Audit — `v2/crates/sim-world/**` vs v1 Oracle

**Scope:** Read-only comparison of `v2/crates/sim-world/**` (plus direct call-site/schema checks in `sim-session`, `sim-rules`, `sim-state`, `sim-data`, and `assets/data/*.json`) against v1 (`C:\Users\xphuo\IdeaProjects\my-game-oracle\src\`, READ-ONLY).
**Verdict:** **FAIL (5 P0, 8 P1, 4 P2)** — multiple core economic, auction, estate-settlement, great-project, sect, beast/colony, and build-gen subsystems remain shallow stubs, contain silent schema mismatches against `assets/data/*.json`, or leave critical hooks uncalled.

> **Verified non-bugs (do NOT misreport):**
> - `equip_slots` is `item_id -> slot` in v1 (`items/equip_slots.gd:337`, `world/world_ticker_pruning.gd:1019`), matching `pruning/items_clutter.rs:231` and `sim-rules/src/items/slots.rs:348`.
> - `prune_old_auctions` protects `claim_places` in v1 (`world/world_ticker_pruning.gd:1374-1412`), matching `pruning/events_auctions.rs:189-215`.
> - `kd_fated_bt_mult` window `4800..4980` matches v1 (`world/world_ticker_s2.gd:113`), matching `demographics/s2_people.rs:155-182`.
> - `combat_rules.beast.{name_prefixes,name_bases}` exist in `assets/data/combat_rules.json` (read by `demographics/beasts.rs:249-277`).
> - All top-level `EconomyConfig` struct fields exist in `assets/data/economy.json` (no serde deserialization failure on current `economy.json`, though many JSON fields are dropped — see F16).

---

## Summary Table

| ID | Sev | Area | Finding |
|----|-----|------|---------|
| F01 | **P0** | `demographics/`, `economy/` | `settle_death` has zero callers; dead NPC/player purses freeze forever; killer steals victim estate; player death skips `cleanup_for_detach` before `migrate_player` |
| F02 | **P0** | `auctions/bidding.rs` | `auction_bid` & `auction_proxy_bid` are single-shot stubs (zero NPC counter-bids, charges full `max_bid`), empty `sect_budgets_rem`, stale lot-0 finalists on lots `1..N` |
| F03 | **P0** | `auctions/{pool,clearing_settle,mod}.rs`, `economy/{pavilion,barter}.rs` | `refund_person_deposit` drops NPC refunds & mints player refunds; `hold_fee`/`transfer` run before `split_single_unit`; `BurnCraft` misuse; ignored ledger errors; `Holder::Player` fallback |
| F04 | **P0** | `economy/{world_economy,world_money,world_money_late}.rs`, `provinces/provinces_season.rs` | `reg_val_by_class` keyed by `kind` not class ID (2x-3x supply & `goods_sold` double-counting); `markets["crafted"]` never written (dead Stage 4b `burn_craft`, starving crafted prices) |
| F05 | **P0** | `provinces/great_projects.rs`, `economy/world_money_late.rs` | Stage-6 `BurnGreatProject` burns cash into the void (`pool_lt` never credited); `contribute_project` breaks stage cap/cost/completion; `on_holder_changed` overwrites founder; no `season_step`; perk helpers uncalled |
| F06 | **P1** | `sects/{members,economy,works}.rs` | `sects_members.json` mismatches (`realm` vs `realm_min`, invented `chan_truyen` cheaper than `noi_mon`, dead `disciple_errand` keys, `SectEconomyConfig::default()` 10x off `c0` & 2x `upkeep_rate`); `sects::{economy,works}` season hooks uncalled |
| F07 | **P1** | `demographics/beasts.rs`, `sim-rules/character/beasts.rs`, `sim-session/actions/abode_beasts.rs` | `insect_colonies` schema mismatch (`count`/`species`/`mode`/`deployed` dropped in `sim-rules`); 3 wrong JSON keys in `sim-rules`; `S6_beasts` flat `+5` tu_vi & dormancy-only stub; `abode_beasts` `population: 10` & wrong `species` key |
| F08 | **P1** | `auctions/bidding.rs` | `create_announced_auction` emits only synthetic `"House Treasure"` artifacts (`v_app = 200..999`); no vault carryover, NPC surplus, category weights, grand venues, sealed screen, feud spite, or `N_mirror` |
| F09 | **P1** | `economy/{world_economy,pavilion,market_ops}.rs` | Linear alphabetical inter-market links (no `mk_links`); `curate_showcase_yearly` uncalled & expire-only; `pawn_item_desk` misroutes forbidden manuals & ignores floor/showcase; `bulk_buy`/`bulk_sell` ignore items/floor/war; shallow `tick_manual_leaks` |
| F10 | **P1** | `build_gen/*` | 5/7 public `build_gen` entry points have zero external callers; `refresh_power` omits `dao_do_mods`; `sync_natal_pause` checks `"waning_years"` which `s2_people` never stamps |
| F11 | **P1** | `provinces/cave_abode.rs` | `grade_cost`, `grade_upkeep`, `claim_fee` hardcode `REALM_LT_BUDGET_FALLBACK` (1.25x-3.33x above `events_budgets.json` used by `npc_season`); ruin placement / `ruin_cap` / `array_fade_seasons` unported |
| F12 | **P1** | `sects/{politics,wars}.rs`, `economy/world_money_late.rs` | `run_compact_dues` hardcodes `0.03` vs JSON `0.025` (+20%); `maybe_declare_ai_war` hardcodes all thresholds & bypasses `sects_members.json:politics`; `conclude_war` ignores `target_region`/`goal`; no compact-keeper/shatter/schism/vassal sim |
| F13 | **P1** | `ties/{tie_tick,ties_ops}.rs` | `parse_tie_op` silently drops `End`/`Pinned` ops without `payload.{a,b}`; `write_soft` overwrites & wipes directional `enmity` on `friend`/`rival` writes |
| F14 | **P1** | `rating_bg_compile/{service,season_batch}.rs`, `sim-session/ticker/gd_bridge.rs` | `roll_ratings_into_db` zips numerically-sorted `panel_ids` against lexicographically-sorted `panel_outputs` (`"p10" < "p2"` corruption); `build_live_ratings_batch` caps at 2 synthetic realm profiles |
| F15 | **P2** | `provinces/provinces_season.rs` | `reg_cover` ignores `Object`-shaped `markets.regions` (disables famine on imported saves); brittle `classify_good_class` substrings; `beast_tide.ruin_chance` unused |
| F16 | **P2** | `economy/mod.rs`, `economy/market_eval.rs`, `economy/market_ops.rs` | Silent fallback in `economy_config_from_gd`; major `economy.json` sections dropped (`grand_auctions`, `black_markets`, `crafted`, `showcase`, `links.*`, `appraisal.*`); hardcoded `item_weight_unit`; war omitted in `market_access_check` |
| F17 | **P2** | `pruning/mod.rs`, `demographics/{duels,s2_people}.rs` | `s11_prune` always passes empty `protected_ids`; `run_s5_duels` never passes compiled `Profile`s or `use_elo = true`; hardcoded replacement floor/cap (`4_200` / `18`) & `apply_s2_build_growth` cap (`2`/season) |

---

## P0 Findings — Critical Correctness / Economy / State Integrity

### F01 — Dead NPC/player estates permanently frozen (`settle_death` uncalled + `npc_death` bugs)
- **v2 Proofs:**
  - `v2/crates/sim-world/src/economy/world_money_late.rs:380-467` — `settle_death` is defined and re-exported at `v2/crates/sim-world/src/economy/mod.rs:43`, with **zero callers across all `v2/crates/`**.
  - `v2/crates/sim-world/src/demographics/mod.rs:102-141` — `npc_death`:
    - Line `102`: `let chosen_heir = req.killer.or(req.heir);` — killer steals 100% of a slain NPC's purse, overriding `req.heir`.
    - Lines `106-114`: on `was_player`, calls `db.ledger.migrate_player(Some(pid), target_player)` **without** calling `auctions::cleanup_for_detach(db, pid)` first (violating the explicit contract at `v2/crates/sim-world/src/auctions/mod.rs:483`), stranding player escrow holds, pending lots, and Claim Boxes.
    - Lines `122-140`: only transfers `estate` when `chosen_heir` is `Some(alive)`; when `chosen_heir` is `None` (every `old_age_death` call from `v2/crates/sim-world/src/demographics/s2_people.rs:553`), the dead NPC's purse stays permanently locked on `Holder::Npc(pid)` forever.
  - `v2/crates/sim-world/src/demographics/mod.rs:55-68` — `kill_npc` skips estate transfer, `release_npc_beasts`, `apply_widow_transition`, and `enqueue_tie_op("death", ...)`.
- **Impact:** Multi-century deflationary black hole as dead NPC balances accumulate outside circulation (never returning to active sects, burning `lost_frac`, or entering market `Stash`); orphaned player auction escrow on player death; inverted killer inheritance.
- **Exact Fix:**
  1. In `demographics/mod.rs::npc_death`, call `crate::auctions::cleanup_for_detach(db, pid)` strictly **before** `db.ledger.migrate_player(Some(pid), target_player)` whenever `was_player` is true.
  2. Stop defaulting `chosen_heir` to `req.killer`; pass `req.heir` (or resolved heir from `Inheritance`) to `economy::settle_death(db, economy_config(), pid, req.heir, true)` for non-beast deaths instead of only transferring when `chosen_heir` is `Some`.
  3. Have `kill_npc` either delegate to `npc_death` or clearly document/route estate & cleanup duties through `settle_death` + `cleanup_for_detach` when called by `sim-story`.

### F02 — English bidding & proxy bidding are single-shot stubs with stale finalists & empty sect budgets
- **v2 Proofs:**
  - `v2/crates/sim-world/src/auctions/bidding.rs:344-418` (`auction_bid`) — immediately calls `clearing::settle_lot` (line `400`) and `advance_live_lot` (line `413`) on the player's **first** bid with **zero** NPC counter-bidding, and passes an empty `let mut budgets = OrdMap::new();` (line `399`) instead of `live_state["sect_budgets_rem"]`.
  - `v2/crates/sim-world/src/auctions/bidding.rs:458-468` (`auction_proxy_bid`) — directly calls `auction_bid(db, player_id, auction_id, max_bid, s_abs)`, immediately charging the player's **full `max_bid`** with zero step competition!
  - `v2/crates/sim-world/src/auctions/bidding.rs:471-521` (`auction_pass`) — also passes empty `budgets = OrdMap::new()` (line `503`) and resolves against `live_state["bidders"]`.
  - `v2/crates/sim-world/src/auctions/bidding.rs:545-561` (`advance_live_lot`) — never recomputes `live_state["bidders"]` for the next lot; lots `1..N` inherit lot 0's finalists, lot 0's consignor exclusion, and lot 0's WTP cap (computed once in `auction_enter` lines `302-322`).
- **v1 Oracle:** `market_auctions_clearing.gd:648-779` (`_step_one_npc_response` turn-stepped bidding, sealed-screen `"Silk Screen #N"` masking, bid log, spite bids) and `823-911` (`auction_proxy_bid` iterative min-raise loop).
- **Exact Fix:**
  1. Port `_step_one_npc_response` into `bidding.rs::auction_bid`; only call `settle_lot` + `advance_live_lot` when no NPC finalist can raise above the player's bid (or after `auction_pass`).
  2. Persist and read `sect_budgets_rem` from `live_state` in `auction_bid` and `auction_pass`, writing updated remaining budgets back after each lot settles.
  3. Implement iterative min-raise stepping in `auction_proxy_bid` mirroring `market_auctions_clearing.gd:868-909`.
  4. In `advance_live_lot`, invoke `select_lot_finalists` for `lots[next_idx]` (passing persisted `sect_budgets_rem`) and update `live_state["bidders"]` (and support sealed-screen bidder masking).

### F03 — Broken auction refunds, pre-split escrow/payout ordering, wrong `MoneyCause::BurnCraft`, and swallowed ledger errors
- **v2 Proofs:**
  - `v2/crates/sim-world/src/auctions/pool.rs:424-456` (`refund_person_deposit`):
    - Lines `440-445`: non-active-player refunds transfer from a nonexistent zero-balance stash `Holder::Stash(MarketKey("__auction_refund_src"))`, discard the `Result` (`let _ = ...`), and still return `amount` — refunding **0 stones** while reporting success!
    - Lines `431-436` (and `v2/crates/sim-world/src/auctions/mod.rs:417-421`, `reconcile_player_refunds`): mints refunds via `db.ledger.mint(&Holder::Player, ..., &MoneyCause::Custom("auction_refund"...))` instead of transferring/releasing held funds.
  - `v2/crates/sim-world/src/auctions/mod.rs:161-165` (`consign_auction_item`) — calls `db.ledger.hold_fee` **before** `split_single_unit(db, item_id)`; on `split_failed`, returns without `release_fee`, permanently locking the consignor's escrow. Same ordering hazard in `v2/crates/sim-world/src/economy/pavilion.rs:105-115` (`pawn_item_desk` transfers payout before `split_single_unit`) and `v2/crates/sim-world/src/economy/barter.rs:212-238` (`barter_commit` transfers boot before splitting items).
  - `v2/crates/sim-world/src/auctions/clearing_settle.rs:151-156` — `w_holder` falls back to `Holder::Player` when `w_pid` fails to parse!
  - `v2/crates/sim-world/src/auctions/clearing_settle.rs:369` (`pay_holder_to`) — burns fallen-venue fees / unsold listing fees under `MoneyCause::BurnCraft` (contaminating crafting fuel books).
  - `v2/crates/sim-world/src/auctions/clearing_settle.rs:110,256-308` — ignores `release_fee` error and discards `pay_holder_to` actual moved amounts, still recording full `seller_net`/`legs` and marking the lot `"sold"`.
- **v1 Oracle:** `market_auctions_pool.gd:1426-1445`, `market_auctions_clearing.gd:1539-1595`.
- **Exact Fix:**
  1. Remove the phantom `"__auction_refund_src"` stash; route refunds via `MoneyLedger::release_fee` (when held) or from the fee recipient holder (`Holder::Sect(holder_id)` / `Holder::Pool(...)`) with explicit error handling, and return the actual moved amount. Only mint when reconciling legacy pre-escrow saves flagged explicitly.
  2. Always run `split_single_unit` (or validate splittability) **before** `hold_fee` / `transfer` (or roll back the ledger operation on failure) in `consign_auction_item`, `pawn_item_desk`, and `barter_commit`.
  3. In `clearing_settle.rs`, fail/skip settlement instead of defaulting unparseable `w_pid` to `Holder::Player`; replace `MoneyCause::BurnCraft` at line `369` with `MoneyCause::Custom("auction_fee_lost".to_owned())`; capture actual transferred amounts per leg and propagate/abort on `release_fee` or transfer failure.

### F04 — `reg_val_by_class` kind-vs-class double-counting & missing `markets["crafted"]` (dead Stage 4b `burn_craft`)
- **v2 Proofs:**
  - `v2/crates/sim-world/src/provinces/provinces_season.rs:437-447` — builds `reg_val_by_class` keyed by **`kind`** (`"herb"`, `"ore"`, `"beast"`, `"special"`) via substring heuristic `classify_good_class` (`692-706`), NOT by class ID (`"herb1"`, `"herb2"`, `"herb3"`).
  - `v2/crates/sim-world/src/economy/world_economy.rs:280-285` — inside the per-class loop (`cid` = `"herb1"`, `"herb2"`, ...), looks up `m.get(&kind)` without dividing by class band or weighting by region access.
  - `v2/crates/sim-world/src/economy/world_money_late.rs:99-115` (`run_market_income`) — same bug: sums `pc.reg_val_by_class.get(rid)?.get(&kind)` for **every** `cid` of that kind, paying sects `goods_sold` from `pool:<sect_id>` for **200%-300%** of actual regional production in Godot-imported saves with multiple rarity bands per kind.
  - `v2/crates/sim-world/src/economy/world_money.rs:687-735` (`run_workshop_fuel`) — reads `m.fields.get("crafted")`, which has **zero writers anywhere in `v2/crates/`**. Stage 4b `BurnCraft` is permanently `0.0` in fresh v2 worlds!
  - `v2/crates/sim-session/src/worldgen.rs:39-47,789-805` — `MARKET_CLASSES` only seeds 1 class per kind (`herb1..artifact1`, omitting rarity bands 2-3), never seeds `"crafted"`, and `s7_economy` (`world_economy.rs:300-345`) treats `pill1`/`talisman1`/`artifact1` as raw classes with `supply = 0.0` every season — pinning them at `p_max` and inflating NPC baskets (`bmix["pill"] = 0.1`).
- **v1 Oracle:** `economy/world_money_fast.gd:1258,1314-1327` (keys `reg_val_by_class` by `WorldEconomy.class_of(gd, good_id)` and multiplies by region access `_mi_rvc_accs[ri_m]`).
- **Exact Fix:**
  1. Key `ProvEconCache::reg_val_by_class` by exact class ID using `gd.items_herbs` / `gd.map_resources.resource_kind` + rarity band (`class_of`), and apply each region's `access` multiplier in `run_market_income` and `s7_economy`.
  2. Port the crafted-goods macro loop (`economy.json:crafted`) into `s7_economy` (populating `m.fields["crafted"]` with `out`, `ps_at`, `kind` and supplying `pill*`/`talisman*`/`artifact*` classes) so Stage 4b `run_workshop_fuel` executes and crafted prices track output instead of pinning at `p_max`.
  3. Expand `worldgen.rs` `MARKET_CLASSES` to match v1's rarity-band classes (`herb1-3`, `ore1-2`, `beast1-2`, `special1-2`, crafted classes).

### F05 — Great Projects Stage-6 burns cash into the void; broken `contribute_project`; unported `season_step` & unused 2–5 stage perks
- **v2 Proofs:**
  - `v2/crates/sim-world/src/economy/world_money_late.rs:344-365` — calls `great_projects::plan_sect_allocation(...)` and burns `gp_plan.gp_cash` via `MoneyCause::BurnGreatProject`, **never** crediting `rec.pool_lt` or advancing any project record! `rec.pool_lt` stays `0.0` permanently, burning sect treasuries every season into the void.
  - `v2/crates/sim-world/src/provinces/great_projects.rs:341-368` (`plan_sect_allocation`) — pure read-only planner; reads `sect_alloc_cap_frac` (default `0.50`, whereas `assets/data/great_projects.json:constants` uses `gp_invest_share: 0.25` — **2x cap!**).
  - `v2/crates/sim-world/src/provinces/great_projects.rs:400-433` (`contribute_project`) — lines `425-431` execute `rec.stage += 1; rec.pool_lt -= rec.target_cost;` **without** checking `max_stages_for_kind`, updating `rec.target_cost` for the next stage, setting `rec.work_phase = "completed"` when maxed, or clearing `rec.damaged_stage`.
  - `v2/crates/sim-world/src/provinces/great_projects.rs:371-394` (`on_holder_changed`) — overwrites `rec.founder_sect_id` with `new_holder` instead of clearing unpledged work orders and enqueueing conquest shocks (`great_projects_sim.gd:1845-1865`).
  - `v2/crates/sim-world/src/provinces/great_projects.rs:145-182` — `project_per_stage_bonus`, `project_perk_value`, and `stage_description` (2–5 stage perk APIs) have **zero callers across `v2/crates/`**.
- **v1 Oracle:** `economy/world_money.gd:1870-1890`, `world/great_projects_sim.gd:1818-2060` (`season_step`, upkeep decay at `ruin_seasons`, `_complete_work`), `world/great_projects_perks.gd:25-600`.
- **Exact Fix:**
  1. Replace `sect_alloc_cap_frac` (`0.50`) with `gd.great_projects.constants["gp_invest_share"]` (`0.25`), and have `run_treasury_rule` actually credit allocated funds into the target project(s)' `pool_lt` and transition `work_phase` (do NOT burn without recording progress).
  2. Fix `contribute_project` to guard against `stage >= max_stages_for_kind`, recompute `target_cost = stage_upgrade_cost(gd, &rec.kind, rec.stage + 1)`, mark `work_phase = "completed"` at max stage, and clear/repair `damaged_stage` cleanly.
  3. Port `great_projects_sim.gd::season_step` (refinement, upkeep decay at `ruin_seasons = 4`, work-order completion, shock processing), fix `on_holder_changed` to preserve `founder_sect_id`, and wire `project_perk_value` / `project_per_stage_bonus` into economy/province/abode/cultivation consumers.

---

## P1 Findings — Major Parity, Schema, & Shallow-Port Regressions

### F06 — `sects_members.json` schema mismatches & dead `sects::{economy,works}` season hooks
- **v2 Proofs:**
  - `v2/crates/sim-world/src/sects/members.rs:393-430` (`promotion_step_from_gd`):
    - Line `413` reads `"realm_min"` / `"min_realm"`, but `assets/data/sects_members.json:promotion` uses **`"realm"`** (`{"noi_mon": {"realm": 1, "contribution": 400, "standing": 0}, "truong_lao": {"realm": 2, "contribution": 3000, "standing": 40}}`), so `noi_mon` silently falls back to `min_realm = 0`!
    - Invents `ngoai_mon` (`(0, 10.0, 0.0)`) and `chan_truyen` (`(1, 50.0, 25.0)`) — making `chan_truyen` **8x cheaper** than `noi_mon` (`400`)!
    - Omits `SectAdmission.admits_core` root check (`sect_members.gd:811-814`).
  - `v2/crates/sim-world/src/sects/members.rs:481-505` (`disciple_errand_params`) — reads `"base_stones"`/`"lt_base"`, `"base_contrib"`/`"contribution"`, `"seasons"`; **none exist** in `sects_members.json:disciple_errand` (actual keys: `errand_cooldown_seasons`, `errand_herb_chance`, `errand_herb_age_min`, `errand_herb_age_max`, `errand_tu_vi_budget_mult`), silently returning hardcoded `(15.0, 8.0, 2)` always.
  - `v2/crates/sim-world/src/sects/economy.rs:28-38` (`SectEconomyConfig::default()`) — no `from_gd` loader, and defaults contradict `sects_members.json:economy`:
    - `c0`: `[200, 180, 220, 160]` vs JSON **`[2000, 2500, 2000, 1500]`** (10x too low!)
    - `growth_g`: `1.45` vs JSON **`1.4`**
    - `upkeep_rate`: `0.02` vs JSON **`0.01`** (2x too high!)
    - `mix_military_base/step/max`: `0.25 / 0.08 / 0.55` vs JSON **`0.3 / 0.1 / 0.5`**
  - Uncalled hooks across all `v2/crates/`: `sects::economy::{seed_investment, invest_track, season_upkeep_and_tribute}`, `sects::works::{build_best, upkeep_works}`, and `sects::members::{sect_teaching_entries, sect_cong_phap_pool}`.
- **v1 Oracle:** `sects/sect_members.gd:779-840`, `sects/sect_economy.gd:315-420`, `economy/world_money.gd:1882-1895`.
- **Exact Fix:** Read `"realm"` in `promotion_step_from_gd`, map `chan_truyen` -> `noi_mon` via `canonical_ladder_rank` and enforce `admits_core`; align `disciple_errand_params` with real JSON keys; add `SectEconomyConfig::from_game_data` reading `sects_members.json:economy`; wire `seed_investment` in `worldgen.rs` and `invest_track` / `build_best` / track upkeep & level-drop / tribute in `run_treasury_rule` and `S7a_money` (avoiding double-charging upkeep with `world_money_late::run_works_upkeep`).

### F07 — `beasts` & `insect_colonies` schema mismatches & shallow `S6_beasts` lifecycle
- **v2 Proofs:**
  - `v2/crates/sim-rules/src/character/beasts.rs:248-280` (`parse_one_colony`) — only reads `"population"`, `"species_id"`, `"active"`, `"dormant"`; omits v1 keys `"count"`, `"species"`, `"mode"`, `"deployed"` (even though `sim-world/src/demographics/beasts.rs:389-434` handles them!). Godot-imported v1 colonies silently become `population: 0, active: false, dormant: false` in `sim-rules`.
  - `v2/crates/sim-rules/src/character/beasts.rs:137,144,286` — reads 3 nonexistent JSON keys:
    - Line `137`: `"base_slots"` (real key in `creatures_linh_thu.json`: `"max_beasts_base"`).
    - Line `144`: `"base_colony_slots"` (real key in `creatures_linh_trung.json`: `"colony_slots_base"`).
    - Line `286`: `"mount_travel_speed_pct_by_realm"` (real key: `"mount_travel_speed_pct"` = `[15, 25, 35, 45, 55]`, vs fallback `[10, 20, 35, 50, 70]`).
  - `v2/crates/sim-session/src/actions/abode_beasts.rs:665-682` — hatches colonies with `"population": 10` (vs v1 `hatch_start_count: 20`) and reads nonexistent `creatures_linh_thu.config.get("species")` (real key: `"beast_families"`).
  - `v2/crates/sim-world/src/demographics/beasts.rs:321-386` (`run_s6_beasts`):
    - Beasts: grants hardcoded `advance_tu_vi(gd, &view, 5.0)` to **every** living owned beast (even unhatched eggs, unfed, disloyal beasts) with no feed cost, loyalty drift, cross-realm unrest, or realm breakthrough.
    - Colonies: only increments `dormant_seasons` and decays `population / 20` (hardcoded `5%`, ignoring `dormant_decay_frac`, `heirloom_locked`, `hatched_this_season`/`evolved_this_season`, and `deploy_count` clamping); **completely omits** `"breed"`, `"maintain"`, `"deploy"` feeding, breeding growth, unpaid culling, and `tam_ma` backlash.
  - `v2/crates/sim-world/src/demographics/beasts.rs:148-167` (`run_s4b_beasts_with_data`) — spawns wild beasts with `loyalty: Some(0.0)`, `power: None`, `linh_can: None`.
- **v1 Oracle:** `character/insect_colony_keeper.gd:863-940`, `world/world_ticker_demographics.gd:754-825`.
- **Exact Fix:** Unify colony parsing (`count`/`population`, `species`/`species_id`, `mode`, `deployed`, `heirloom_locked`) in `sim-rules::character::beasts`; fix the 3 JSON key names in `sim-rules` and `"beast_families"` + `hatch_start_count` in `abode_beasts.rs`; port full `tick_colony` modes (`breed`/`maintain`/`deploy`/`dormant`, skips, feed bills, unpaid cull + `tam_ma`) and beast feed/loyalty/growth formulas into `run_s6_beasts`.

### F08 — Shallow `create_announced_auction` & `select_lot_finalists`
- **v2 Proofs:**
  - `v2/crates/sim-world/src/auctions/bidding.rs:206-226` — generates only synthetic `"House Treasure #{seq}"` tier-2 grade-2 artifacts with uniform `v_app = 200 + (next_u32() % 800)`. Zero vault carryover (returning unsold lots), zero NPC surplus lots, zero `house_category_weights` (`storage`, `diagram_manual`, `phu_bao`, `artifact_blueprint`, `insect_brood`, `talisman_pattern`, `treasure`, `beast_egg`).
  - `v2/crates/sim-world/src/auctions/bidding.rs:259-261` — hardcodes `grand_venue_id: -1`, `sealed_screen: false`, `specialty_categories: Vec::new()`.
  - `v2/crates/sim-world/src/auctions/bidding.rs:94-156` (`select_lot_finalists`) — omits great-seat continental visitor pools, `feud_spite_bid_cap` spite bidding (`economy/mod.rs:225` parsed, unused), `returning_lot_reserve_mult` (`economy/mod.rs:223` parsed, unused), and `N_mirror` evaluation duels.
- **v1 Oracle:** `economy/market_auctions_bidding.gd:24-120,357-875,1685-1765`.
- **Exact Fix:** Port vault FIFO carryover (with `returning_lot_reserve_mult`), `house_category_weights` item generation, NPC surplus lot recruitment, `grand_auctions` venue lookup (`sealed_screen`, `specialty_categories`), great-seat visitor pools, and feud-spite WTP overrides into `bidding.rs`.

### F09 — Shallow `world_economy.rs` inter-market links, `pavilion.rs` showcase/pawn/leaks, & `market_ops.rs` bulk trades
- **v2 Proofs:**
  - `v2/crates/sim-world/src/economy/world_economy.rs:412-462` (`apply_intermarket_flows`) — connects markets purely in adjacent alphabetical key order (`market_keys[idx] <-> market_keys[idx + 1]`) with hardcoded `cfg.links.tariff.get(2)`. Ignores `mk_links` adjacency/distance/array links (`world_economy.gd:459-500`), crafted flows, chronic shortage tracking, and black-market heat decay.
  - `v2/crates/sim-world/src/economy/pavilion.rs:211-238` (`curate_showcase_yearly`) — **zero callers across `v2/crates/`**, hardcodes `hold_years = 2` (ignoring `economy.json:appraisal.showcase_hold_years`), ignores `_game_seed`, and only expires items without replenishing Showcase pedestals from `economy.showcase`.
  - `v2/crates/sim-world/src/economy/pavilion.rs:120-141` (`pawn_item_desk`) — sends forbidden manuals to `vault:<place_id>` instead of destroying/routing to `black_market` (`market_pavilion.gd:591-598`), never places pawned non-forbidden items onto Showcase slots first (`601-614`), ignores `pool_reserve_floor` (`transfer_above_floor`), and omits `phu_bao` collector & natal-bond clearing.
  - `v2/crates/sim-world/src/economy/pavilion.rs:287-325` (`tick_manual_leaks`) — ignores `military_step`, `d_reach`, and distance to sect HQ; never applies `-40` sect standing / enforcement on discovery; silently drops discovered entries.
  - `v2/crates/sim-world/src/economy/market_ops.rs:76-216` (`bulk_buy`/`bulk_sell`) — moves money and updates `turnover_player` / `player.{buy,sell}`, without creating/removing items, updating market stock `s`, or honoring `pool_reserve_floor` on `bulk_sell`.
- **v1 Oracle:** `economy/world_economy.gd:459-500,2033-2195`, `economy/market_pavilion.gd:580-615,1010-1240`.
- **Exact Fix:** Build & consume real `mk_links` in `worldgen.rs` and `world_economy.rs`; call `curate_showcase_yearly` annually (and implement pedestal replenishment from `economy.showcase`); align `pawn_item_desk` destination routing, floor guard, and `phu_bao` branch with v1; wire leak discovery distance formula and `-40` standing penalty; update stock/items and use `transfer_above_floor` in `bulk_buy`/`bulk_sell`.

### F10 — Uncalled `build_gen` hooks & missing `dao_do_mods` in `refresh_power`
- **v2 Proofs:**
  - Zero external callers across `v2/crates/` for 5 of 7 public `build_gen` functions:
    - `build_gen/mod.rs:28` (`allocate_npc_build` — documented as `sim-story` seam)
    - `build_gen/cast_builds.rs:36` (`apply_cast_build_to_person`)
    - `build_gen/generator.rs:120` (`refresh_power`)
    - `build_gen/generator.rs:181` (`sync_natal_pause`)
    - `build_gen/preflight.rs:138` (`preflight::analyze`)
  - `v2/crates/sim-world/src/build_gen/generator.rs:120-137` (`refresh_power`) — constructs `SheetContext` with default `dao_do_mods: &[]`, ignoring all unlocked `person.tree_nodes`.
  - `v2/crates/sim-world/src/build_gen/generator.rs:191` (`sync_natal_pause`) — tests `nt.health.iter().any(|s| s == "waning_years")`, which `s2_people.rs:522` never stamps (only sets `p.aged_old = true`).
- **Exact Fix:** Pass `collect_dao_mods_for_person(...)` into `refresh_power`'s `SheetContext`; stamp `"waning_years"` in `s2_people.rs` when `is_waning` holds (or check `is_waning` directly) and call `sync_natal_pause` in `S2_people` / natal sync; wire `apply_cast_build_to_person` in `worldgen.rs` and `preflight::analyze` in UI/compile paths (or remove stale seam docs).

### F11 — `cave_abode.rs` hardcoded `REALM_LT_BUDGET_FALLBACK` (1.25x–3.33x player vs NPC mismatch) & unported ruin spawning
- **v2 Proofs:**
  - `v2/crates/sim-world/src/provinces/cave_abode.rs:150,219,232,274` — `grade_cost`, `grade_upkeep`, and `claim_fee` hardcode `[100, 1_000, 10_000, 100_000, 1_000_000]`.
  - `v2/crates/sim-world/src/provinces/cave_abode.rs:496` — `npc_season` calls `realm_budget_max(Some(gd), &realms, realm_idx)`, reading `assets/data/events_budgets.json:per_realm` (`[80, 600, 5_000, 40_000, 300_000]`). Player abode costs/upkeep are **1.25x (LK) to 3.33x (HT)** higher than NPCs and v1!
  - `v2/crates/sim-world/src/provinces/cave_abode.rs:413-563` — `tracked_map` is never capped at `cfg.ruin_cap` (`40`), and `ruin_search_radius` (`6`) / `array_fade_seasons` (`4`) are unused; no ruined abodes are placed on `place.qi["abode"]` when tracked hermits die or downgrade.
- **Exact Fix:** Accept `gd: &GameData` (or cache `realm_lt_max` during `init_cave_abode_from_gd`) and use it inside `grade_cost`, `grade_upkeep`, and `claim_fee`; enforce `cfg.ruin_cap` and port ruin placement / array fade into `npc_season`.

### F12 — Shallow `sects/politics.rs` & `sects/wars.rs` & hardcoded `compact_dues` rate
- **v2 Proofs:**
  - `v2/crates/sim-world/src/economy/world_money_late.rs:238-255` (`run_compact_dues`) — hardcodes `let rate = 0.03;` vs `sects_members.json:politics.compact_keeper.compact_dues_rate: 0.025` (+20%), and subtracts `stip` instead of applying `compact_dues_reserve_mult: 1.0`.
  - `v2/crates/sim-world/src/sects/politics.rs:462-537` (`maybe_declare_ai_war`) — hardcodes `active_ids.len() >= 10 && year >= 1250`, `active_wars >= 1`, `cooldown < 9`, `0.08`, `-18.0`, `35`, bypassing `sects_members.json:politics`. Missing: `compact_keeper` war bans/enforcement, organic shatter/schism, vassal seeking/rebellion, sect founding, war weariness/truce timers, and hegemony rank updates.
  - `v2/crates/sim-world/src/sects/wars.rs:191-202` (`conclude_war`) — ignores `war.target_region` and `war.goal`, always transferring the first region matching `holder == loser`.
- **Exact Fix:** Load `politics.compact_keeper` from `gd.sects_members` for `run_compact_dues` (rate `0.025`, reserve multiplier); make `conclude_war` honor `goal` (`site`, `vassal`, `region`, `compact_enforce`) and `target_region`; drive `S3_sects` war/diplomacy/shatter/schism/hegemony thresholds from `gd.sects_members.config["politics"]`.

### F13 — `ties/tie_tick.rs::parse_tie_op` drops `End`/`Pinned` ops; `write_soft` wipes `enmity`
- **v2 Proofs:**
  - `v2/crates/sim-world/src/ties/tie_tick.rs:665-668,694-696` — `TieOp::End` and `TieOp::Pinned` only call `parse_pid(payload, "a")` / `parse_pid(payload, "b")` without `.or_else(|| parse_pid(obj, "a"))` (unlike `Death`, `Betrayal`, `Repay`, `Notability`, `Soft`, `Debt`). Calls like `enqueue_tie_op(db, "end", a, b, json!({"reason": "parted"}))` or `enqueue_tie_op(db, "pinned", a, b, json!({"pk": "dao_lu"}))` are **silently dropped**!
  - `v2/crates/sim-world/src/ties/ties_ops.rs:614-625` (`write_soft`) — writing `"friend"` or `"rival"` unconditionally overwrites `rec.soft`, silently erasing active directional `"enmity"` state.
- **Exact Fix:** Add `.or_else(|| parse_pid(obj, "a"))` and `.or_else(|| parse_pid(obj, "b"))` to `TieOp::End` and `TieOp::Pinned` in `parse_tie_op`; guard `write_soft` so lower-priority `"friend"`/`"rival"` writes do not erase active directional `"enmity"` (matching v1 `ties.gd` soft-kind precedence).

### F14 — `rating_bg_compile::roll_ratings_into_db` ID-order mismatch corrupts assigned ratings
- **v2 Proofs:**
  - `v2/crates/sim-session/src/ticker/mod.rs:358` sorts `panel_ids` **numerically** (`a.cmp_numeric(*b)`: `p2 < p10`).
  - `v2/crates/sim-world/src/rating_bg_compile/season_batch.rs:88` re-sorts `panels` **lexicographically** by string ID (`x.id.cmp(&y.id)`: `"p10" < "p2"`).
  - `v2/crates/sim-world/src/rating_bg_compile/service.rs:133-163` (`roll_ratings_into_db`) zips `panel_ids.iter().zip(res.panel_outputs.iter())` positionally — writing ratings onto the **wrong** `PersonId` whenever string order diverges from numeric order (e.g. `p1`, `p2`, `p10`).
  - `v2/crates/sim-session/src/ticker/gd_bridge.rs:189-245` caps live compilation at `sample_cap = panel_ids.len().min(2)` using synthetic realm-only `Profile`s (`m = 4.0 * (r + 1)`) and `probe_fights: 1`.
- **Exact Fix:** Include `person_id` / `id` inside `PanelJobOut` (or sort `panel_ids` with the exact same comparator before zipping, or return an `OrdMap<String, PanelJobOut>`), and compile full real fighter profiles up to `live_budget` rather than capping at 2 synthetic stubs.

---

## P2 Findings — Minor Divergences, Hardcoded Knobs, & Hygiene

### F15 — `provinces/provinces_season.rs` famine cover bug, substring classifier, & unused `ruin_chance`
- **v2 Proofs:**
  - `v2/crates/sim-world/src/provinces/provinces_season.rs:240-265` — `reg_cover` only checks `Value::Array` on `mkt.fields["regions"]`, ignoring `Value::Object` maps (unlike `world_economy.rs:49-53`), silently disabling famine checks (`cover = 1.0`) on imported saves.
  - `v2/crates/sim-world/src/provinces/provinces_season.rs:692-706` — `classify_good_class` uses hardcoded Vietnamese substring checks instead of `gd.items_herbs` / `gd.map_resources.resource_kind`.
  - `v2/crates/sim-world/src/provinces/provinces_season.rs:368-420` — `beast_tide` ignores `ecfg.ruin_chance` (`0.5` in `assets/data/provinces.json`).
- **Exact Fix:** Handle both `Value::Object` and `Value::Array` when reading `markets.regions`; classify goods from `GameData`; apply building ruin rolls for `beast_tide`.

### F16 — Silent fallback & dropped sections in `EconomyConfig`; hardcoded `item_weight_unit` & war access check
- **v2 Proofs:**
  - `v2/crates/sim-world/src/economy/mod.rs:259-265` — `economy_config_from_gd` swallows deserialization errors silently with `.unwrap_or_else(|_| fallback_economy_config().clone())`.
  - Dropped/ignored `assets/data/economy.json` keys: `grand_auctions`, `black_markets`, `links.{tau0, tau_tile, tau_array, crafted_enabled}`, `crafted.{v_lo..shortage_plan_step_min}`, `showcase.{slots, category_weights, artifact_tier_weights}`, `auction.{house_category_weights, grand_venue_specialty_bias, feud_spite_bid_cap, returning_lot_reserve_mult}`, `appraisal.{showcase_hold_years, barter_bid_cap, provenance_resale_cap, auction_resale_lock_seasons, N_mirror}`, `money.f_burn`.
  - `v2/crates/sim-world/src/economy/market_eval.rs:192-198` — `item_weight_unit` hardcodes weights instead of reading data.
  - `v2/crates/sim-world/src/economy/market_ops.rs:34-70` — `market_access_check` omits active war checks between visitor sect and holder sect.
- **Exact Fix:** Log/assert on `economy_config_from_gd` parse errors; wire dropped sections as their subsystems are ported; add active-war check in `market_access_check`.

### F17 — Empty `protected_ids` in `S11_prune`; `S5_duels` never uses `run_fight` or Elo; hardcoded `s2_people` caps
- **v2 Proofs:**
  - `v2/crates/sim-world/src/pruning/mod.rs:79-85` — `let protected: OrdMap<PersonId, ()> = OrdMap::new();` is always empty when calling `compact_dead_strangers`, leaving dead consignors/quest targets unprotected.
  - `v2/crates/sim-world/src/demographics/duels.rs:212-215` — `run_s5_duels` always passes `(None, None, None)` into `resolve_duel_combat` and `use_elo = false` into `duel_kill_chance`, so world duels always fall back to power-ratio coin flips.
  - `v2/crates/sim-world/src/demographics/s2_people.rs:16-19` — `REPLACEMENT_LIVING_FLOOR = 4_200` and `MAX_REPLACEMENTS_PER_SEASON = 18` hardcoded; `sim-session/src/ticker/mod.rs:444` caps `apply_s2_build_growth` at `2` NPCs/season.
- **Exact Fix:** Populate `protected_ids` from active auctions, quests, and Claim Boxes in `s11_prune`; wire compiled `Profile`s + `db.ratings` Elo into `run_s5_duels`; move replacement floor/cap into `S2Config` / `world_generation.json`.
