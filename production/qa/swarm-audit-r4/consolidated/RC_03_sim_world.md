# RC_03: Consolidated Root-Cause Plan — sim-world
RAW_INPUT: P0=14 P1=64 P2=51 P3=23
ROOT_CAUSES: P0=10 P1=35 P2=17 P3=10 FALSE_POSITIVES=1 DUPLICATES_MERGED=79

## Audit Accounting & Scope

- **Crate / Lane:** `v2/crates/sim-world` (Economy, Auctions, Provinces, Sects, Ties, Demographics, Pruning, Build-Gen, Ratings, Bilingual utilities, and `tests/world_econ_prune.rs`).
- **Oracle:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\` + live `assets/data/*.json`.
- **Raw Sources Interrogation (152 findings total):**
  - `R4_N07.md`: `P0=7 P1=18 P2=4 P3=2` (31)
  - `R4_H07.md`: `P0=4 P1=17 P2=15 P3=4` (40)
  - `R4_N08.md`: `P0=2 P1=14 P2=16 P3=5` (37)
  - `R4_H08.md`: `P0=0 P1=12 P2=14 P3=6` (32)
  - `R4_C03.md` (`sim-world` items): `P0=0 P1=3 P2=2 P3=6` (11 — `P1-5`, `P1-6`, `P1-7`, `P2-4`, `P2-19`, `P3-1`, `P3-2`, `P3-4`, `P3-5`, `P3-7`, `P3-10`; cross-crate pointers `P0-3`, `P1-12`, `P2-18` logged under `## Cross-Crate Handoffs`)
  - `R4_H03.md` (`build_gen` items): `P0=1 P1=0 P2=0 P3=0` (1 — `P0-02`)
- **Accounting Invariant:** `72` Root Causes (`P0=10, P1=35, P2=17, P3=10`) + `1` False Positive (`H07:P1-10`) + `79` Merged Duplicates = **`152` == `RAW_INPUT`**.
- **Global Guardrails for ALL Fixes (`v2/clippy.toml` + `AGENTS.md`):**
  - Keep every source and test file **`<= 780` LOC** (see **LOC Split Plan** below).
  - Zero `HashMap`/`HashSet`/`RefCell`/`Instant`/`SystemTime`/`std::fs`/`std::env`/`std::thread`/`println!`/`dbg!`, zero non-test `unwrap`/`expect`/`panic!`, zero `sort_unstable*`/`swap_remove`/`IndexMap::remove` (use `OrdMap::shift_remove` and `sim_core::gsort`), zero platform transcendental floats or `f64::hypot`/`mul_add` (use `sim_core::gmath`), zero unused imports/variables (`cargo clippy --all-targets -- -D warnings`), and LF line endings only.

### Mandatory LOC Budget & Submodule Split Plan (`<= 780` LOC Cap)

| File | Current LOC | Headroom | Planned Split / Action Before or During Fixes |
|---|---:|---:|---|
| `tests/world_econ_prune.rs` | **817** | **-37 (FAIL)** | Split into `tests/world_econ_prune.rs` (~420 LOC) + `tests/world_econ_auction_gp.rs` (~400 LOC) (`RC03-P3-08`). |
| `economy/world_money.rs` | 763 | 17 | Keep desertion cleanup (`RC03-P1-26`) <= 10 LOC net, or move insolvency/desertion block (~110 LOC) to `economy/world_money_late.rs`. |
| `auctions/bidding.rs` | 749 | 31 | `RC03-P1-11` is 1 LOC net; move grand-venue/specialty lookup (`RC03-P1-13`) into `auctions/pool.rs` or new `auctions/bidding_eval.rs`. |
| `provinces/cave_abode.rs` | 745 | 35 | Extract `npc_season` + ruin placement/recycling (`RC03-P1-18`) into `provinces/cave_abode_npc.rs` (~240 LOC) -> `cave_abode.rs` ~550 LOC. |
| `ties/ties_ops.rs` | 743 | 37 | Extract `write_debt` + `set_feud` + helpers (`RC03-P1-29`) into `ties/ties_ops_debt_feud.rs` (~210 LOC) -> `ties_ops.rs` ~590 LOC. |
| `economy/pavilion.rs` | 742 | 38 | Extract `curate_showcase_yearly` + `tick_manual_leaks` (`RC03-P1-04`, `RC03-P2-01`) into `economy/pavilion_curate.rs` (~280 LOC) -> `pavilion.rs` ~530 LOC. |
| `provinces/great_projects_sim.rs` | 716 | 64 | Extract `roll_setback` + `pay_project_upkeep` + `season_step` (`RC03-P0-08`) into `provinces/great_projects_tick.rs` (~270 LOC) -> `great_projects_sim.rs` ~540 LOC. |
| `sects/wars.rs` | 706 | 74 | Extract `resolve_wars` + `war_defense_mult` (`RC03-P1-20`, `RC03-P1-21`) into `sects/wars_resolve.rs` (~260 LOC) -> `wars.rs` ~560 LOC. |
| `demographics/s2_people.rs` | 701 | 79 | Move thermostat/gate helpers (`ht_floor_gate_mult`, etc.) into `demographics/s2_people_helpers.rs` (~110 LOC) before wiring `bt_fate` + intake counts (`RC03-P2-13`). |
| `provinces/provinces_season.rs` | 699 | 81 | Extract modifier/event ticking + Spring pop/region sync (`RC03-P1-16`) into `provinces/provinces_events.rs` (~240 LOC) -> `provinces_season.rs` ~540 LOC. |
| `economy/world_economy.rs` | 688 | 92 | Extract `apply_intermarket_flows` + `market_openness_tariff` (`RC03-P1-08`) into `economy/world_economy_flows.rs` (~240 LOC) -> `world_economy.rs` ~580 LOC. |
| `auctions/bidding_lots.rs` | 679 | 101 | Extract template-backed house lot generator (`RC03-P1-04`, `RC03-P1-13`) into `auctions/house_lots.rs` (~220 LOC) -> `bidding_lots.rs` ~550 LOC. |

---

## P0 Root Causes

### RC03-P0-01: Build Break (`E0603`) — `showcase_buy_price` privately imported in `pavilion.rs`
- **Raw Findings (1):** `N07:P0-1`
- **v2 Locations:** `v2/crates/sim-world/src/economy/pavilion.rs:10-12`; consumer `v2/crates/sim-session/src/views/world_market.rs:10`.
- **Verification & Proof:** `pavilion.rs:10-12` imports `showcase_buy_price` privately via `use super::market_eval::{..., showcase_buy_price, ...};`, while `sim-session/src/views/world_market.rs:10` imports `sim_world::economy::pavilion::{showcase_buy_price, showcase_owner}`. Workspace compilation fails with `E0603`.
- **Root-Cause Fix Spec:**
  1. In `v2/crates/sim-world/src/economy/pavilion.rs`, add `pub use super::market_eval::showcase_buy_price;` (keeping the `pavilion` public facade intact for `sim-session` and any external callers).
  2. Net LOC delta: `+1` (within split budget for `pavilion.rs`).

### RC03-P0-02: Build & Clippy Break (`E0425` + `-D warnings`) — `sects/wars.rs` omits `remove_sect_war` & leaves unused `serde_json::Map`
- **Raw Findings (2):** `N08:P0-1`, `N08:P1-1` (1 duplicate/coupled build break merged)
- **v2 Locations:** `v2/crates/sim-world/src/sects/wars.rs:14-18, 531` (definition at `v2/crates/sim-world/src/sects/wars_state.rs:56`).
- **Verification & Proof:** Wave 10 extracted `pub(super) fn remove_sect_war` to `wars_state.rs:56` and map helpers to `wars_state.rs`/`wars_log.rs`, omitting `remove_sect_war` from `wars.rs:14-16` (causing `E0425` at line 531 inside `check_fall`) and leaving `Map` unused at line 18 (breaking `cargo clippy --all-targets -- -D warnings`).
- **Root-Cause Fix Spec:**
  1. Add `remove_sect_war` to `use self::wars_state::{...};` at `sects/wars.rs:14-16`.
  2. Change `use serde_json::{Map, Value, json};` at `sects/wars.rs:18` to `use serde_json::{Value, json};`.
  3. Net LOC delta: `0`.

### RC03-P0-03: Bulk Market Spirit-Stone Printing Exploits — `bulk_sell` `1e-9` Floor-Boundary Item Dupe & `.max(1)` Micro-Sale Arbitrage
- **Raw Findings (2):** `N07:P0-2`, `C03:P1-7` (1 merged; cross-linked with `RC03-P1-02` per-unit `bulk_buy` ceil)
- **v2 Locations:** `v2/crates/sim-world/src/economy/market_ops.rs:193-194, 263-280, 297, 343`; `sim-state/src/ledger/batch.rs:19-24`; `sim-state/src/ledger/mod.rs:283-286`.
- **v1 Oracle Proof:** `v1:economy/market.gd:1857` (per-unit buy `max(1, ceili(unit - 1e-6)) * qty`), `v1:economy/market.gd:2010-2051` (floor sell payout, no partial transfer on refusal).
- **Verification & Proof:**
  1. **Floor-boundary dupe (`market_ops.rs:268-279`):** Pre-check tests `pool_bal - floor + 1e-9 < payout as f64`, then calls `transfer_above_floor`, which calls `MoneyLedger::transfer` (floors `Holder::Player` inflows to integer). When `pool_bal - floor ∈ [payout - 1e-9, payout)`, `transfer_above_floor` transfers `payout - 1` real stones to `Holder::Player`, then line `279` rejects `Ok((payout - 1) as f64) < payout` and returns `pool_shortfall` **without consuming the seller's items** — infinitely draining the pool while keeping all items.
  2. **Micro-sale arbitrage (`market_ops.rs:194, 263, 297, 343`):** `bulk_buy` charges aggregate `ceili(qty * unit - 1e-6).max(1)` while `bulk_sell` pays `floori(quote + 1e-6).max(1)`. Any good with `unit < 1.0` can be bought in bulk for `< qty` LT and sold `qty = 1` repeatedly for `1 LT` each, draining every pool.
- **Root-Cause Fix Spec:**
  1. In `bulk_sell` (`market_ops.rs:265-282`), remove `+ 1e-9` slack completely. Compute exact deliverable capacity:
     - For `Holder::Player`: `let avail = gmath::floori((pool_bal - floor).max(0.0)); if avail < payout { return MarketTradeOutcome::fail("pool_shortfall"); }`
     - For NPC sellers: `if (pool_bal - floor) < (payout as f64) { return MarketTradeOutcome::fail("pool_shortfall"); }`
     - Then execute an exact `db.ledger.transfer(&pool_holder, &seller, payout as f64, &MoneyCause::Moved("market_sell".to_owned()))` (zero partial transfers on failure).
  2. In `bulk_buy` (`market_ops.rs:194`), align to v1 per-unit ceil: `let unit_cost = gmath::ceili(unit - 1e-6).max(1); let cost = unit_cost.saturating_mul(qty);`.
  3. In `bulk_sell` / `market_sell_quote` (`market_ops.rs:263, 297, 343`), remove `.max(1)` inflation on sub-1 LT quotes: compute `let payout = gmath::floori(quote + 1e-6);` and return `MarketTradeOutcome::fail("below_min_payout")` (or `payout = 0` quote refusal) whenever `payout <= 0`, ensuring `sell_payout(qty=1) <= buy_cost(qty=1)` universally.
  4. Add unit tests covering `pool_bal - floor = payout - 5e-10` (must fail with `0` stones moved and items intact) and `unit = 0.25` bulk-buy/micro-sell round-trip (must be strictly non-profitable).
  5. Net LOC delta: `+12` (`market_ops.rs` 533 -> ~545 LOC, well under 780).

### RC03-P0-04: Permanent (`max_uses`) & Breakthrough Pills Misclassified as Tier-1 Bulk Shelf Goods
- **Raw Findings (3):** `N07:P0-3`, `H07:P1-4`, `H07:P1-5` (2 duplicates merged)
- **v2 Locations:** `v2/crates/sim-world/src/economy/goods.rs:118-151`; `v2/crates/sim-world/src/economy/market_eval.rs:41-47`.
- **v1 Oracle & Live Data Proof:** `v1:economy/market.gd:68` (`if str(eff.get("type","")) == "breakthrough" or eff.has("max_uses"): continue`); `v1:economy/market_appraisal.gd:26-32, 78` (looks up `gd.recipe(template).effect.max_uses > 0`). Live `assets/data/items_recipes.json` contains **4** breakthrough recipes (`truc_co_dan`, `ngung_nguyen_dan`, `hoa_anh_dan`, `hoa_than_dan`) and **13** permanent `max_uses > 0` pills (`huyet_khi_dan`, `tay_tuy_dan`, `dien_tho_dan`, `khai_ngo_dan`, `duong_hon_dan`, `kien_tam_dan`, `tu_van_dan`, `canh_kim_tinh_can_dan`, `thanh_moc_tinh_can_dan`, `huyen_thuy_tinh_can_dan`, `xich_diem_tinh_can_dan`, `hau_tho_tinh_can_dan`, `thien_nguyen_tho_dan`). Repo-wide scan confirms zero writers of `ItemRecord.extras["max_uses"]`.
- **Root-Cause Fix Spec:**
  1. In `economy/goods.rs` (`GoodsCatalogue`): add `non_fungible_pill_ids: OrdMap<String, bool>` (or `BTreeSet<String>`) populated in `from_game_data(gd)` for every recipe where `effect.max_uses > 0` or `effect.type == "breakthrough"`.
  2. In `GoodsCatalogue::from_game_data` (`goods.rs:118-151`), skip inserting recipes with `effect.type == "breakthrough"` or `effect.max_uses > 0` into the Tier-1 bulk shelf list (while preserving their `pill_ids` metadata in `non_fungible_pill_ids` and price lookup if needed by appraisal).
  3. Expose `pub fn is_permanent_or_breakthrough_pill(template_id: &str) -> bool` on `GoodsCatalogue` (and via active catalogue accessor) and check it inside `market_eval::is_non_fungible` (`market_eval.rs:41-47`) alongside `item.extras.get("max_uses")` (using `item.template_id` / `item.recipe_id` / `item.name` fallback matching v1).
  4. Ensure `is_non_fungible` returns `true` for all 13 `max_uses > 0` pills (and breakthrough pills are excluded from bulk shelves), and add regression tests over live `items_recipes.json`.
  5. Net LOC delta: `+25` (`goods.rs` 426 -> ~451, `market_eval.rs` 249 -> ~260).

### RC03-P0-05: Money Conservation (`ledger_gap`) Violation on Player Inheriting Fractional NPC Purse
- **Raw Findings (1):** `N07:P0-4`
- **v2 Locations:** `v2/crates/sim-world/src/economy/world_money_late.rs:527-542`.
- **v1 Oracle Proof:** `v1:economy/world_money.gd:1931-1934` (`if money.balance(who) <= 1e-6: return` after heir transfer so fractional remainder falls through to sect treasury or heirless burn+stash).
- **Verification & Proof:** `MoneyLedger::transfer` floors transfers into `Holder::Player` to integer stones. When a dead NPC with `purse = 10.75` leaves wealth to the player, `world_money_late.rs:540` returns `moved` (`10.0`) immediately without inspecting `db.ledger.balance(&who)`. The `0.75` remainder stays stranded on `Holder::Npc(dead_id)` and causes permanent `ledger_gap` drift when `S11_prune` drops dead strangers.
- **Root-Cause Fix Spec:**
  1. In `world_money_late.rs:527-545` (`settle_death`), accumulate `let mut moved_total = 0.0;`:
     - Attempt heir transfer; if `Ok(m)`, add `moved_total += m;`.
     - Return `moved_total` early ONLY when `db.ledger.balance(&who) <= 1e-6`.
     - Otherwise refresh `let rem = db.ledger.balance(&who);` and let `rem` fall through cleanly into the sect-treasury / heirless burn+stash branch, adding its moved/burned amount to `moved_total`.
  2. Add unit test: NPC with `10.75` LT dies with `Holder::Player` heir -> Player gets `10.0`, dead NPC ends at `0.0`, `ledger_gap().abs() < 1e-9`.
  3. Net LOC delta: `+8` (`world_money_late.rs` 607 -> ~615).

### RC03-P0-06: Auction `live_state` Destruction — `resolve_auction_npc_only` Wipes Active Player Lead & `cleanup_for_detach` Orphans Active Sessions
- **Raw Findings (4):** `N07:P0-5`, `H07:P1-9`, `N07:P0-6`, `H07:P1-13` (3 duplicates merged)
- **v2 Locations:** `v2/crates/sim-world/src/auctions/clearing.rs:269-357`; `v2/crates/sim-world/src/auctions/mod.rs:553-614`.
- **v1 Oracle Proof:** `v1:economy/market_auctions_clearing.gd:1032-1055` (preserves active lot `live_state.leader_id` / `current_bid` when auto-resolving open auctions); `v1:economy/market_auctions_clearing.gd:1267-1325` (leaves/resolves any open auction the detaching player entered regardless of whether the player consigned a lot).
- **Verification & Proof:**
  1. `clearing.rs:269-357` ignores `auc.live_state` (`active`, `lot_idx`, `leader_id`, `current_bid`, `bidders`, `sect_budgets_rem`) and unconditionally runs `clear_npc_only(&finalists, reserve)` for every pending lot, erasing a player's active high bid on season turnover.
  2. `auctions/mod.rs:582-614` gates `live_state` cleanup behind `if changed` (true ONLY if the detaching player consigned a lot) AND `leader_id == pid_str`, never invoking `auction_leave` and leaving `live_state.active = true` / stale `leader_id` / `current_bid` / `player_passed` / `proxy` fields when a non-consigning or non-leading player dies/reincarnates/detaches.
- **Root-Cause Fix Spec:**
  1. In `auctions/clearing.rs::resolve_auction_npc_only`, read `auc.live_state` before looping pending lots. For the active `lot_idx` (when `active == true`), if `leader_id` is non-empty and `current_bid >= reserve`, finish bidding from `(leader_id, current_bid)` against remaining NPC finalists' `max_bid` (or award to `leader_id` at `current_bid` if no NPC exceeds the minimum next increment, honoring `player_present` if player detached — see note under Rejected False Positives `H07:P1-10`). Clear `auc.live_state = None` once resolved.
  2. In `auctions/mod.rs::cleanup_for_detach`, inspect EVERY `"open"` auction independently of `changed`: if `live_state.active == true`, call `auction_leave` (or resolve the open auction with `player_present = false`, clearing `active`, `leader_id`, `current_bid`, `player_passed`, `proxy_cap`, and `bidders`) BEFORE cancelling the detaching player's pending consignments (matching v1 `market_auctions_clearing.gd:1267-1325`).
  3. Add unit tests for (a) season auto-resolve preserving a player's leading live bid, and (b) `cleanup_for_detach` closing an open auction where the player bid without consigning.
  4. Net LOC delta: `+35` in `clearing.rs` (379 -> ~414), `+20` in `auctions/mod.rs` (640 -> ~660).

### RC03-P0-07: Auction `release_fee` Failure Fallthrough Double-Charges Consignor
- **Raw Findings (1):** `H07:P0-3`
- **v2 Locations:** `v2/crates/sim-world/src/auctions/clearing_settle.rs:128-150, 241-252, 315-335`.
- **Verification & Proof:** When `escrow_held == true` and `db.ledger.release_fee(&fk)` returns `Err`, Step 1 logs `"release_fee_failed"` and leaves `escrow_held` / `reserved_listing_fee` intact (`131-149`), then falls through to Step 2 (unsold path, `241-252`), which unconditionally debits `listing_fee` a second time from `Holder::Player` via `pay_holder_to` and credits `credit_sect_fee`. On the sold path, `eff_listing` is charged while original escrow remains stranded.
- **Root-Cause Fix Spec:**
  1. In `clearing_settle.rs:128-152`, track `let mut fee_released_to_player = false;`. If `escrow_held == true`:
     - On `Ok(m)`: set `fee_released_to_player = true`, zero `reserved_listing_fee` and `escrow_held = false`.
     - On `Err`: query `db.ledger.fee_escrow_balance(&fk)`. If escrow still holds `>= listing_fee`, fail settlement cleanly (return `Err` / abort lot settlement with invariant note without mutating item ownership or double-charging) OR settle `listing_fee` directly out of escrow if the ledger supports it; NEVER fall through to debit `Holder::Player` while `escrow_held == true`.
  2. Guard Step 2 (`241-252`): only debit `Holder::Player` for `listing_fee` if `!escrow_still_held` (i.e., either `!was_escrow_held` or `fee_released_to_player`).
  3. Add unit test injecting a missing/mismatched `FeeLotKey` escrow to confirm zero double-charge and `ledger_gap == 0.0`.
  4. Net LOC delta: `+18` (`clearing_settle.rs` 630 -> ~648).

### RC03-P0-08: Great Projects Lifecycle Corruption — `damaged_stage` Semantics Inversion, Conquest Repair Bypass, `"building"` Empty-`work_mode` Deadlock, & Upkeep/Setback Decay Gaps
- **Raw Findings (7):** `N07:P0-7`, `H07:P0-1`, `H07:P0-2`, `H07:P1-15`, `H07:P1-16`, `N07:P1-17`, `H07:P2-15` (6 duplicates/coupled defects merged)
- **v2 Locations:** `v2/crates/sim-world/src/provinces/great_projects.rs:473-479`; `great_projects_ops.rs:44-53`; `great_projects_sim.rs:150-185, 247-252, 418-434, 483-521, 530-607`.
- **v1 Oracle Proof:** `v1:world/great_projects_catalog.gd:1068-1075` (`effective_stage`); `v1:world/great_projects_sim.gd:1673-1691, 1744-1798` (`damaged_stage` stores stage number, `roll_setback` refinement-first + wall/ward softening, conquest retargets work to `MODE_REPAIR`, repair priced at `damaged_stage`, non-sect upkeep/decay, `free_level_for`, `eligible`).
- **Verification & Proof:**
  1. **Inverted `damaged_stage` (`great_projects.rs:473-479`, `great_projects_ops.rs:47-50`, `great_projects_sim.rs:179-182`):** v2 treats `damaged_stage` as a count (`(stage - damaged_stage).max(0)`, `(damaged_stage + 1).min(stage)`) and omits `STANDING_UNBUILT`. In v1, `damaged_stage` holds the **stage index** (`rec.stage`), so any imported v1 damaged stage-N project computes `N - N == 0`, wiping all monument effects, and repair always prices at `rec.stage` instead of `rec.damaged_stage`.
  2. **Conquest repair bypass (`great_projects_ops.rs:44-53`, `great_projects_sim.rs:150-185`):** `on_holder_changed` leaves stale `work_mode = MODE_STAGE` and `target_cost > 0`. `ensure_stage_order` returns early (`170-173`) keeping `MODE_STAGE`; `finish_stage` (`150-161`) then advances `stage` AND zeroes `damaged_stage` without ever paying repair cost. Also skips `roll_setback` (refinement-first, wall/ward softening, `setback_prob`).
  3. **Permanent sect deadlock (`great_projects_sim.rs:247-252, 550-574`):** `open_sect_project` blocks new projects whenever `work_phase ∈ {"funding", "building"}`, while `season_step` skips any record with `work_mode.is_empty()` or `funding_need(rec) > 0.0` — deadlocking the sect forever.
  4. **Unpaid decay & non-sect stall (`great_projects_sim.rs:483-521, 530-607`):** `pay_project_upkeep` skips records where `paying_sect == None`, stalling `STANDING_UNPAID` on wild/player-owned monuments permanently; `season_step` passes constant `wild_free_level` instead of `free_level_for(db, rec)` to `decay` and omits seasonal war/beast-tide `roll_setback`.
  5. **Stale `target_cost` & `eligible` (`great_projects_sim.rs:158-160, 418-434`):** `finish_stage` writes unsurcharged `step_cost(..., i64::MAX)` into `target_cost` while `idle`; `eligible` treats absent/empty `place_kinds` as `false` and rejects tile-map requirements unconditionally.
- **Root-Cause Fix Spec (with Mandatory Split):**
  1. **Split:** Extract `roll_setback`, `pay_project_upkeep`, and `season_step` from `great_projects_sim.rs` (716 LOC) into `v2/crates/sim-world/src/provinces/great_projects_tick.rs` (~270 LOC), keeping both files `<= 580` LOC.
  2. **`great_projects.rs::effective_stage`:** Match v1 verbatim:
     ```rust
     if rec.standing_state == STANDING_UNBUILT || rec.standing_state == STANDING_UNPAID || rec.stage <= 0 {
         0
     } else if rec.standing_state == STANDING_DAMAGED {
         (rec.stage - 1).max(0)
     } else {
         rec.stage
     }
     ```
  3. **`roll_setback` (shared by `on_holder_changed` and `season_step`):** Port v1 `great_projects_sim.gd:1744-1798` — check `setback_prob` softened by `warding_wall` / `ho_thanh_dai_tran`; if `refinement > 0`, decrement `refinement` first; else if `stage > 0`, set `standing_state = STANDING_DAMAGED`, `damaged_stage = rec.stage`, and clear/retarget active work (`work_mode = ""`, `target_cost = 0.0`; if `pledged > 0`, retarget to `MODE_REPAIR` priced at `damaged_stage` via `repair_frac`, else `work_phase = "idle"`).
  4. **Deadlock prevention:** In `open_sect_project`, only treat a project as open if `work_phase ∈ {"funding", "building"} && !work_mode.is_empty()`; in `season_step`, normalize any corrupted `work_phase ∈ {"funding", "building"} && work_mode.is_empty()` back to `work_phase = "idle"` (or recover `MODE_REPAIR` if `STANDING_DAMAGED` with `pledged > 0`).
  5. **Upkeep & seasonal tick:** In `pay_project_upkeep`, handle `paying_sect == None` (charge `owner_player_id` if personal abode project; else mark unpaid so `unpaid_seasons` increments and decays). Precompute `free = free_level_for(db, rec)` before `decay(rec, free)`. Evaluate seasonal war and `beast_tide` setbacks via `roll_setback`.
  6. **Cleanup:** Clear `rec.target_cost = 0.0` when `finish_stage` returns to `"idle"`; in `eligible`, treat empty `place_kinds` as unrestricted (`true`) and resolve tile-map terrain clauses from `PlaceRecord` metadata where available.

### RC03-P0-09: Inverted `PersonRecord.tree_points` Semantics in `build_gen/generator.rs`
- **Raw Findings (2):** `N08:P0-2`, `H03:P0-02` (1 duplicate merged; cross-linked with `RC03-P3-05`)
- **v2 Locations:** `v2/crates/sim-world/src/build_gen/generator.rs:199-238, 302`.
- **v1 Oracle / v2 Contract Proof:** `v1:gameplay/world/cast_builds.gd:157`, `sim-rules/src/dao/mod.rs:65`, `sim-rules/src/cultivation/attempt.rs:296`, `sim-session/src/actions/dao.rs:94, 146, 384, 400` ALL define `PersonRecord.tree_points` as **remaining unspent points**.
- **Verification & Proof:** `on_stage_up` (`207-211`) and `on_breakthrough` (`230-234`) compute `(total - spent)` treating `p.tree_points` as *already spent*, and `apply_plan_to_person` (`302`) overwrites `p.tree_points = Some(points_total(gd, p.level))`. Result: NPCs with `tree_points == Some(0)` (already fully allocated) get up to `64`/`128` duplicate free points; NPCs after `apply_plan_to_person` have fake full `total` unspent points on display and compute `total - total == 0` on all future stage-ups/breakthroughs, permanently stalling allocation.
- **Root-Cause Fix Spec:**
  1. Add a helper `unspent_tree_points(gd: &GameData, p: &PersonRecord) -> i64`: if `let Some(unspent) = p.tree_points`, return `unspent.max(0)`; if `None`, derive `points_total(gd, p.level) - spent_points(p)` (counting non-start `tree_nodes` + `side_tree_ranks` shared spend + way spend), clamped `>= 0`.
  2. In `on_stage_up` / `on_breakthrough`, spend `let pts = unspent_tree_points(gd, p).clamp(0, cap) as u32;` directly (do NOT subtract from `total`; callers in `attempt.rs` / `s2_people.rs` already credit the level delta into `p.tree_points`, or when `p.tree_points.is_none()` the derived formula catches up cleanly).
  3. In `apply_plan_to_person` (`generator.rs:302`), subtract actual opened node cost from unspent points: `let rem = (starting_unspent - opened_cost).max(0); p.tree_points = Some(rem);` (so `op_cap` early truncation also preserves leftover unspent points, resolving the `H08:P3-05` `tree_points` clause too).
  4. Add unit tests verifying round-trip conservation (`spent_nodes + tree_points == points_total(level)`) across `generate_npc_build` -> `on_stage_up` -> `on_breakthrough` and `op_cap` truncation.
  5. Net LOC delta: `+18` (`generator.rs` 361 -> ~379).

### RC03-P0-10: Unmigrated v1 Save Schemas Swap `markets.classes[*].{s, stock}` & Drop/Overwrite `provinces.buildings` Array
- **Raw Findings (1):** `H07:P0-4` (also logged under `## Cross-Crate Handoffs` for `sim-state`)
- **v2 Locations:** `v2/crates/sim-state/src/import_tables.rs:263, 397-410`; `v2/crates/sim-data/src/records_world.rs:160`; `v2/crates/sim-world/src/economy/world_economy.rs:401, 418-422`; `v2/crates/sim-world/src/provinces/buildings.rs:293-299`; `provinces/provinces_season.rs:374, 419, 470, 571`; `economy/world_money_late.rs:183`.
- **v1 Oracle Proof:** `v1:economy/world_economy.gd:282-285, 1066-1081, 2643` (v1 stores inventory in `"stock"` and seasonal supply in `"s"`); `v1:world/province_buildings.gd:176, 343, 613, 635, 1079` (v1 stores `provinces.buildings` as `Array` of building dicts `{kind, level, unpaid, ...}`).
- **Verification & Proof:** Importing any v1 save preserves `markets.classes[*].{stock, s}` and `provinces.buildings: Array` verbatim. In `sim-world`, `world_economy.rs` reads inventory from `"s"` (getting last season's supply instead of stock!) and writes supply to `"supply_last"`; every province building consumer calls `.as_object()` (ignoring the imported Array) and `buildings.rs:296-298` calls `.unwrap_or_default()`, silently wiping all imported buildings on first construction/upgrade.
- **Root-Cause Fix Spec:**
  1. **Cross-Crate (`sim-state/src/import_tables.rs`, handoff to `sim-state` lane):** On v1 import, remap each `markets.classes[*]` entry (`stock -> s`, `s -> supply_last`, preserving `p`, `d_last`, `pool`, `tariff_in`) and normalize `provinces.buildings` from `Array` of `{kind, level, ...}` into canonical keyed `Object` (`{kind: {level, unpaid, ...}}` or indexed key when duplicates exist).
  2. **`sim-world` Defensive Normalization:** Add a shared helper `provinces::buildings::normalize_buildings_map(val: &mut Option<Value>) -> &mut serde_json::Map<String, Value>` (plus read-only iterator `iter_buildings(val: Option<&Value>)`) that seamlessly handles both `Value::Object` and legacy `Value::Array` (converting `Array` -> `Object` in-place rather than `.unwrap_or_default()` wiping it), and route `buildings.rs`, `provinces_season.rs`, and `world_money_late.rs` through it. In `world_economy.rs`, fall back to `"stock"` when reading legacy v1 class entries that have `"stock"` and no `"supply_last"`.
  3. Net LOC delta: `+35` in `buildings.rs` (313 -> ~348), `-15` across `provinces_season.rs` / `world_money_late.rs`.

---

## P1 Root Causes

### RC03-P1-01: Pavilion 25% Pawn Cap Bypass, Phù Bảo Collector/Slippage Skip, & `turnover_player` / Bogus Class Pollution
- **Raw Findings (4):** `H07:P1-1`, `N07:P1-4`, `H07:P1-2`, `H07:P1-3` (3 duplicates merged)
- **v2 Locations:** `v2/crates/sim-world/src/economy/pavilion.rs:88-135, 169-255, 396`; `v2/crates/sim-world/src/economy/market_ops.rs:286`.
- **v1 Oracle & Data Proof:** `v1:economy/market_pavilion.gd:256-258` (`season_cap = 0` when `pool_start < 1.0`), `317-330, 503-504, 526-531, 1270` (Phù Bảo sells to F4 private collector with `talisman4` slippage, `phu_bao_collector_ratio = 0.6`, exempt from `pawn_paid_season`, cause `"phu_bao_sell"`, destroyed/absorbed rather than Showcase/Vault; zero commodity/turnover mutation on pawn); `v1:economy/market.gd:1778` (`turnover_player` counts player buys only).
- **Root-Cause Fix Spec:**
  1. **25% Pawn Cap (`pavilion.rs:109-130`):** Remove `.filter(|&v| v > 0.0).unwrap_or(pool_bal)`. Read `pool_start_of_season` directly (defaulting to `0.0` if explicitly `0.0`, and only falling back to `pool_bal` when the field is absent/uninitialized `None`); when `pool_start < 1.0`, `season_cap = 0.0`.
  2. **Phù Bảo Collector Branch (`pavilion.rs:88-101, 169-254`):** Detect `is_phu_bao(it)` up front: apply F4 read-only `talisman4` slippage on `phu_bao_collector_ratio`, bypass `pawn_paid_season` cap tracking, transfer with `MoneyCause::Moved("phu_bao_sell")`, and absorb/destroy the item (`owner_id = None`, `destroyed_year = Some(cur_y)`) instead of shelving in Showcase/Vault.
  3. **Remove Bogus Trade Pollution:** Delete `record_player_trade(..., "pawn", ...)` at `pavilion.rs:255`; in `pavilion.rs:396` (Showcase buy), only increment `m.turnover_player += price as f64` without inserting a bogus `"showcase"` key into `market.player.{buy,sell}`; in `market_ops.rs:286` (`bulk_sell`), pass `0.0` (not `moved`) to `turnover_player` so turnover tracks buys only.
  4. Net LOC delta: `+20` in `pavilion.rs` (after `pavilion_curate.rs` split -> ~530 LOC).

### RC03-P1-02: Bulk Market Pricing Parity — Formula G/L1/Presence/VIP Modifiers, `wt > 0` Storage-Ring Guard, & Regional `place_demand`
- **Raw Findings (2):** `N07:P1-2`, `H07:P2-5` (1 duplicate merged; `bulk_buy` per-unit ceil fixed in `RC03-P0-03`)
- **v2 Locations:** `v2/crates/sim-world/src/economy/market_ops.rs:190, 193, 262, 353-387`; `market_ops_quote.rs:38-115`; `pavilion.rs:354`.
- **v1 Oracle Proof:** `v1:economy/market.gd:1479, 1744-1770, 1842`; `v1:economy/market_pavilion.gd:655`.
- **Root-Cause Fix Spec:**
  1. **0-Weight Storage Ring Guard (`market_ops.rs:190`, `pavilion.rs:354`):** Gate encumbrance check on `if weight > 0 && cargo_weight(...) + weight > cargo_capacity(...)` so over-encumbered players can purchase 0-weight storage rings.
  2. **Formula G/L1/Presence/VIP Modifiers (`market_ops_quote.rs:38-82`, `market_ops.rs:193, 353-387`):** Thread `local_price(db, region_id, class_id)` (`p_loc`), `scarcity_factor(db, &mkey, class_id)` (`sf`), player Presence (`mi_luc`), sect standing modifier, `buy_price_pct`/`sell_price_pct`, `f_buy_floor`/`f_sell_ceil` clamps, and Great Project VIP Broker (`thuong_hoi_quan`) bonus into `market_unit_price`, `bulk_buy`, and `bulk_sell`.
  3. **Regional `place_demand` (`market_ops_quote.rs:87-115`):** For raw classes, compute place demand from `region.d_r[class_id]` divided by active market settlements in that region (not market-wide `d_last` across all regions of `mkey`).
  4. Net LOC delta: `+45` (`market_ops_quote.rs` 356 -> ~401, `market_ops.rs` ~560).

### RC03-P1-03: Off-by-One Pill Band Boundary (`<=` vs v1 `<`) in `goods.rs`
- **Raw Findings (1):** `N07:P1-3`
- **v2 Locations:** `v2/crates/sim-world/src/economy/goods.rs:64-66`.
- **v1 Oracle & Data Proof:** `v1:economy/craft_economy.gd:54` (`if float(e) < value`). Against live `pill_band_edges = [20, 150, 1500, 8000, 60000]`, `<=` pushes `thanh_doc_dan` (20), `xich_diem_dan` (20), and `tinh_tam_dan` (150) one tier too high.
- **Root-Cause Fix Spec:** Change `f64::from(e) <= value` to `f64::from(e) < value` at `goods.rs:65` and add a boundary test for `value ∈ {20, 21, 150, 151}`. Net LOC delta: `0`.

### RC03-P1-04: Showcase Curation & House Auction Lots Mint Template-Less Placeholder Items, Lack Idempotency, & Count Destroyed Showcase Items
- **Raw Findings (3):** `N07:P1-5`, `H07:P2-2`, `H07:P2-1` (2 merged)
- **v2 Locations:** `v2/crates/sim-world/src/economy/pavilion.rs:224, 413-559`; `v2/crates/sim-world/src/auctions/bidding_lots.rs:80-243`.
- **v1 Oracle & Data Proof:** `v1:economy/market_pavilion.gd:134-141, 780`; `assets/data/economy.json:showcase.{slots,category_weights}` & `auction.house_category_weights`.
- **Root-Cause Fix Spec (with Mandatory Split):**
  1. **Splits:** Extract `curate_showcase_yearly` + `tick_manual_leaks` into `economy/pavilion_curate.rs`; extract `populate_auction_lots` into `auctions/house_lots.rs`.
  2. **Shared Template-Backed Item Generator:** Add a deterministic helper `economy::goods::generate_curated_item(gd, db, category, tier, rng)` (or in `pavilion_curate.rs`, reused by `auctions/house_lots.rs`) that selects real `GameData` artifacts, storage rings (with `capacity`), diagram manuals (with `diagram_id`), Phù Bảo (with `is_phu_bao: true, charges, max_charges`), talisman patterns, blueprints, insect broods, or spirit beast eggs (with `species`, `hatched: false`), populating bilingual names, `template_id`, `base`, `stats`, and setting `grade` ONLY on graded kinds (`artifact`, `storage`, `diagram_manual`, etc.).
  3. **Idempotency & Config Weights:** Guard `curate_showcase_yearly` with `if place.showcase_year == Some(year) { continue; }` (stamping `Some(year)` after curation), read `showcase.slots` and `showcase.category_weights` / `auction.house_category_weights` from `EconomyConfig`, and filter `!is_destroyed(it)` in `pavilion.rs:224` `sc_count`.

### RC03-P1-05: Barter Post-Trade Storage-Ring Capacity, 2-Stage `MarketEval`, & Territory-Based Manual Leak Guard
- **Raw Findings (4):** `N07:P1-6`, `H07:P2-8`, `H07:P2-7`, `H07:P2-9` (3 duplicates/coupled barter defects merged)
- **v2 Locations:** `v2/crates/sim-world/src/economy/barter.rs:163, 212-228, 327-355`.
- **v1 Oracle Proof:** `v1:economy/market_barter.gd:188, 204, 212-214, 645-672`.
- **Root-Cause Fix Spec:**
  1. **Post-Barter Capacity (`barter.rs:212-228`):** Compute `post_cap` over `(current_owned \ player_items) ∪ npc_items` using the exact top-storage-ring rule in `market_eval::cargo_capacity`; reject if `post_wt > post_cap` (unless `incoming_wt == 0 && post_cap >= current_cap`).
  2. **2-Stage Appraisal (`barter.rs:163`):** Evaluate barter items via 2-stage `MarketEval` (accounting for NPC build/need fit and tier-2 appraisal rules) rather than raw `v_appraised`.
  3. **Territory Leak Rule (`barter.rs:327-355`):** Replace `buyer_sect != owner` with `!is_forbidden_manual_here(db, it, place_id)` (matching `v1:market_barter.gd:188, 213` and `clearing_settle.rs:559`).
  4. Net LOC delta: `+35` (`barter.rs` 381 -> ~416).

### RC03-P1-06: Artifact `v_appraised` Misses Template-Unique Named Artifacts, Reads Dead `set_id`, & Double-Multiplies `item.value`
- **Raw Findings (2):** `N07:P1-7`, `H07:P2-4` (1 duplicate merged)
- **v2 Locations:** `v2/crates/sim-world/src/economy/market_eval.rs:78-101`; `v2/crates/sim-world/src/economy/barter.rs:76-77`.
- **v1 Oracle Proof:** `v1:economy/market_appraisal.gd:85-115, 188` (`_is_named_unique(gd, named_id)`, `grade + rarity_offset >= unique_rarity_min`, canonical `base_value * tier_scale * grade_mult * class_mult * set_mult`).
- **Root-Cause Fix Spec:**
  1. Cache named-item `unique` and set-membership tables from `GameData` (alongside `GoodsCatalogue` / `EconomyConfig`).
  2. In `market_eval::v_appraised` and `barter.rs:76-77`, resolve uniqueness from `item.unique == Some(true) || is_named_unique(item.named) || (grade + rarity_offset >= unique_rarity_min)` and resolve set bonus from template/named set membership (removing dead `extras.get("set_id")` sole dependency).
  3. Compute artifact appraisal strictly from canonical `base_value * tier_scale * grade_mult * class_mult * set_mult` (falling back to `item.value` ONLY when no template `base_value` exists, never multiplying `class_mult`/`set_mult` on top of an already-scaled `item.value`).
  4. Net LOC delta: `+30` (`market_eval.rs` ~290).

### RC03-P1-07: Outbound Item Guard & Reference-Cleanup Gaps (`place.sect_id`, Player `talisman_pouch`, `slotted_phu_bao`, Beasts, `auction:`, `shelf_protected`)
- **Raw Findings (2):** `N07:P1-8`, `H07:P1-6` (1 coupled defect merged)
- **v2 Locations:** `v2/crates/sim-world/src/economy/outbound.rs:42-67, 88-95, 119-135, 173-191`.
- **v1 Oracle Proof:** `v1:economy/market.gd:1303` (`place.sect_id == owner`), `v1:economy/market.gd` outbound ownership/companion/pouch/slotted cleanup.
- **Root-Cause Fix Spec:**
  1. Add `place.sect_id.as_deref() == Some(owner)` to `is_forbidden_manual_here` (`outbound.rs:42-67`).
  2. Remove the `if !p.is_player` guard exemption on `talisman_pouch` (`outbound.rs:88-95`) so slotted player talismans cannot be accidentally sold/pawned/consigned while equipped.
  3. In `validate_outbound_item` (`outbound.rs:119-135`), additionally reject `kind == Some("beast")`, `extras.get("is_beast") == Some(&Value::Bool(true))`, `owner_id` starting with `"auction:"`, and `shelf_protected == Some(true)` (when seller is NPC / per channel rule).
  4. In `release_outbound_refs` (`outbound.rs:173-191`), also strip `item_id` references from `p.slotted_phu_bao` and `p.talisman_pouch` (and `slotted_talismans`).
  5. Net LOC delta: `+25` (`outbound.rs` 191 -> ~216).

### RC03-P1-08: `s7_economy` Stock-Delta Undo, Broken Per-Class Regional `local_price`, Embargo (`openness == 0`) Clamp, Ledger-Free Inter-Market Flows, Formula E, & Dead `scarcity_factor` Pool
- **Raw Findings (5):** `N07:P1-9`, `H07:P1-7`, `H07:P1-8`, `H07:P2-10`, `N07:P2-2` (4 duplicates/coupled defects merged)
- **v2 Locations:** `v2/crates/sim-world/src/economy/world_economy.rs:116-185, 385-645`; `world_economy_cal.rs:220-236`; `market_ops_quote.rs:15-34`.
- **v1 Oracle & Data Proof:** `v1:economy/world_economy.gd:2385-2850`; `assets/data/economy.json` (`links.tariff = [null, 0.2, 0.12, 0.08, 0.05]`, `goods.sigma = 0.12`, `goods.wsh_min = 0.005`).
- **Root-Cause Fix Spec (with Mandatory Split):**
  1. **Split:** Extract `apply_intermarket_flows` and `market_openness_tariff` from `world_economy.rs` (688 LOC) into `economy/world_economy_flows.rs` (~240 LOC) so `world_economy.rs` stays `<= 600` LOC.
  2. **Stock Conservation (`world_economy.rs:385-404`):** Stop adding `p_buy - p_sell` back into `pre_trade_stock` only to discard excess via `p_eff`. Preserve live stock mutations directly; apply `±player_cap * d_pre` clamping ONLY to price-pressure `p_eff` (matching v1). Reset `tariff_in` on both `classes` AND `crafted`.
  3. **Formula E + `p_maxeff` & `classes[*].pool` (`world_economy.rs:148-185, 411-422`):** Replace linear price blend with geometric Formula E + `p_maxeff` clamp using `sim_core::gmath::pow`/`exp`. Populate/update `classes[cid].pool` each season and read `sigma` (`0.12`), `eta`, `wsh_min` (`0.005`), and share normalization from `EconomyConfig` so `scarcity_factor` is live and data-driven.
  4. **Per-Class Regional `local_price` (`world_economy.rs:450-521`):** Write per-class L1 prices (`herb1`..`talisman4`) alongside base-kind summaries into `region.price_index` so `local_price(db, rid, "herb1")` resolves real local bands instead of `1.0`.
  5. **Embargo & Ledger-Backed Inter-Market Flows (`market_ops_quote.rs:15-34`, `world_economy_flows.rs`):** Return `Option<f64>` (`None` when `openness == 0` / embargoed; never clamp `0 -> 1`). Block inter-market flows on embargo (`None`), active war between market sects, or `trade_level < 1`; enforce link-wide capacity; apply `tau0 + tau_tile` transport cost separately from tariff; and settle pool-to-pool payment + importing-sect tariff strictly via `MoneyLedger::transfer` (`ledger_gap == 0.0`).

### RC03-P1-09: `run_works_upkeep` Ignores Treasury Shortfalls (Never Increments `unpaid` or Ruins Buildings)
- **Raw Findings (1):** `H07:P1-17`
- **v2 Locations:** `v2/crates/sim-world/src/economy/world_money_late.rs:180-217`.
- **v1 Oracle Proof:** `v1:world/province_buildings.gd:settle_rows` + `v1:economy/world_money.gd` works upkeep shortfall settlement.
- **Root-Cause Fix Spec:**
  1. In `world_money_late.rs::run_works_upkeep`, iterate province buildings deterministically (via `RC03-P0-10`'s normalized buildings helper) in priority order: when treasury covers a building's cash share `(1.0 - goods_frac) * upkeep`, burn cash, add goods share to `kind_due` and cash to `cash_costs`, and reset `unpaid = 0`.
  2. On shortfall, do NOT silently clamp and succeed: increment `b["unpaid"] += 1` (and mark ruined when `unpaid >= cfg.ruin_seasons`), mirroring `ProvinceBuildings::settle_rows`.
  3. Net LOC delta: `+30` (`world_money_late.rs` ~645).

### RC03-P1-10: Auction Non-Escrow Refund Theft (`find_funded_refund_source`), `1e-9` Player Refund Loss, & Dropped Unfunded NPC Refunds
- **Raw Findings (3):** `N07:P1-11`, `H07:P1-11`, `C03:P1-5` (2 duplicates merged)
- **v2 Locations:** `v2/crates/sim-world/src/auctions/pool.rs:507-598`.
- **v1 Oracle Proof:** `v1:economy/market_auctions_pool.gd` (no cross-holder refund raiding; unfunded NPC refunds record `PENDING_REFUND_KEY`).
- **Root-Cause Fix Spec:**
  1. Remove arbitrary cross-holder fallback raiding (unrelated market pools / active sects / player's own sect) from `find_funded_refund_source` (`pool.rs:542-580`).
  2. Scope refunds strictly to the lot's own `FeeLotKey` escrow (and for legacy non-escrow imported lots, ONLY the auction's own market pool / holding sect).
  3. Remove `+ 1e-9` slack on balance checks before `Holder::Player` `transfer`: require exact `avail >= want` (whole stones) BEFORE zeroing `reserved_listing_fee`, and if an NPC non-escrow refund cannot be funded immediately, record `PENDING_REFUND_KEY` instead of returning `0` and dropping it.
  4. Net LOC delta: `-15` (`pool.rs` 623 -> ~608).

### RC03-P1-11: Auction Unauthorized Sect Support (`Finalist.sect_id` Retained When `sect_support == 0`) & Self-Subsidy `m4` Fee-Income Inflation
- **Raw Findings (3):** `C03:P1-6`, `N07:P1-10`, `H07:P1-14` (2 duplicates/coupled defects merged)
- **v2 Locations:** `v2/crates/sim-world/src/auctions/bidding.rs:148-165`; `v2/crates/sim-world/src/auctions/clearing_settle.rs:344-369, 447-455`.
- **v1 Oracle Proof:** `v1:economy/market_auctions_pool.gd:66, 231`; `v1:economy/market_auctions_clearing.gd:1703-1704`.
- **Root-Cause Fix Spec:**
  1. In `auctions/bidding.rs:160`, set `sect_id: if sect_support > 0 { sect_id.to_owned() } else { String::new() }` so non-elders and same-sect consignors can NEVER trigger a `s_part` treasury draw in `clearing_settle.rs`.
  2. In `auctions/clearing_settle.rs:344-369`, when `winner_sect_holder == fee_target` (self-subsidy), record `moved_4 = 0.0` (actual ledger movement) and pass `m3 + moved_4` (`m3`) into `credit_sect_fee`, stopping phantom `auction_fee_income` -> `gross_income` -> Compact Dues inflation.
  3. Net LOC delta: `+2` (`bidding.rs` 749 -> 750; `clearing_settle.rs` ~650).

### RC03-P1-12: Auction `is_venue_closed` / `is_venue_closed_fast` Inverted Wild/Fallen Venue Logic
- **Raw Findings (1):** `H07:P1-12`
- **v2 Locations:** `v2/crates/sim-world/src/auctions/pool.rs:157-160, 368-387` (compare `market_ops.rs:72-106`).
- **v1 Oracle Proof:** `v1:economy/market_auctions.gd:411-440` (`_is_venue_closed_tables`): checks `place.holder`, then `place.sect_id` -> if non-empty, closed iff sect missing or `status != "active"`; else checks regional `market_sect_id` -> if non-empty, closed iff sect missing or `status != "active"`; else returns `false` (open).
- **Root-Cause Fix Spec:**
  1. Rewrite both `is_venue_closed` and `is_venue_closed_fast` in `auctions/pool.rs` to match `v1:market_auctions.gd:411-440` identically (plus honoring `place.closed == Some(true)` / `place.destroyed == Some(true)` / `place.destroyed_year.is_some()` consistent with `market_ops.rs:72-106`), eliminating the broken `h.is_empty() && m.is_empty()` check.
  2. Net LOC delta: `+12` (`pool.rs` ~620).

### RC03-P1-13: Auction Venue Filter (`"market"`), Vault FIFO Carryover, Live-Lot Feud Rivals / `sect_budgets_rem` / Grand Venue, Consignor `cash_max` Refresh, & `9x` Reserve Mult
- **Raw Findings (4):** `N07:P1-12`, `H07:P2-12`, `H07:P2-13`, `H07:P2-14` (3 duplicates/coupled defects merged)
- **v2 Locations:** `v2/crates/sim-world/src/auctions/clearing.rs:118-126, 342-360`; `auctions/bidding_lots.rs:28-45, 509-524`; `auctions/bidding.rs:244-247`; `auctions/pool.rs:184`.
- **v1 Oracle Proof:** `v1:economy/market_auctions_pool.gd:204-226, 395`; `v1:economy/market_auctions_clearing.gd:1095-1097`; `v1:economy/market_auctions_bidding.gd:1699-1720`.
- **Root-Cause Fix Spec:**
  1. Remove `Some("market")` from `venue_places` (`clearing.rs:124`), restricting auctions to `Some("great_seat") | Some("city")`.
  2. In `bidding_lots.rs:28-45`, filter `!is_destroyed(it)` and sort vault carryover items ascending by `(vault_seq, it.id)` before `.take(2)`.
  3. In `bidding_lots.rs:509-524` (`advance_live_lot`), run feud-rival injection outside top-K cash pool and preserve `sect_budgets_rem` across all lots including the final lot.
  4. In `clearing.rs:342-360`, refresh an NPC consignor's `cash_max` in `region_pool` after crediting `seller_net`.
  5. In `auctions/pool.rs:184` (`init_sect_auction_budgets`), replace `(1.0 + cfg.money.reserve_mult)` (`9x`) with `cfg.money.reserve_mult` (`8x`).
  6. Populate `grand_venue_id` and `specialty_categories` from world/venue config (moving lookup helper into `auctions/pool.rs` so `bidding.rs` stays `<= 755` LOC).

### RC03-P1-14: `item_rarity_of` & `decay_lost_items` Destroy Rare Lost Phù Bảo, Miss `market:` / `:` Custody Prefixes, & Miscompute Pill/Manual/Material Rarity
- **Raw Findings (1):** `N07:P1-1`
- **v2 Locations:** `v2/crates/sim-world/src/provinces/mod.rs:116-152, 258-267`.
- **v1 Oracle Proof:** `v1:gameplay/items/item_rarity.gd:12, 19-61, 74-96`.
- **Root-Cause Fix Spec:**
  1. Align `item_rarity_of` (`provinces/mod.rs:116-152`) to `ItemRarity.of`:
     - `pill`: start at `rank = 1` with strict `v > edge` (not `band = 0` with `v >= edge`).
     - `talisman`: check `is_phu_bao == Some(true)` -> use `item.tier` + `kind_offset` (so Tier-4 Phù Bảo computes rarity `>= 4` and is immune to lost decay).
     - Fix `diagram_manual` (`grade + 1`), `insect_brood` (`item.tier`), `talisman_pattern` (`is_phu_bao_pattern` / `tier_hint`), and apply `kind_offset` even when `item.rarity` is present (e.g., `material` `+1`).
  2. In `decay_lost_items` (`provinces/mod.rs:258-267`), protect any item whose `owner_id` contains `':'` (covers `claim:`, `auction:`, `vault:`, `showcase:`, `market:`, `stash:`), and write `item.lost_since = Some(cur_y)` back onto lost items missing `lost_since` so their decay clock starts.
  3. Net LOC delta: `+25` (`provinces/mod.rs` 514 -> ~539).

### RC03-P1-15: `provinces_season.rs` Wrong Access/Infra Formula, Unpaid Buildings in `bld_infra`, & `prov.states` Object-vs-Array Schema
- **Raw Findings (1):** `N07:P1-13`
- **v2 Locations:** `v2/crates/sim-world/src/provinces/provinces_season.rs:462-475, 515-552`.
- **v1 Oracle Proof:** `v1:world/provinces_season.gd:155-182, 1278-1315`.
- **Root-Cause Fix Spec:**
  1. Port v1's exact access formula: `usage = sum |v_kind - d_loc_kind * pop|` (fallback `v_tot`), `infra_old = (start_access_min * v_tot - (land + built_infra)).max(0.0)`, `infra = (land + built_infra + infra_old) * mult_of(v, "infra", "")`, `access = if usage <= infra { 1.0 } else { (infra / usage).clamp(0.1, 1.0) }`.
  2. Exclude unpaid upkept buildings (`unpaid > 0` when upkeep > 0) from `bld_infra` and `bld_cap` (`462-475`).
  3. Serialize `prov.states` as a JSON **Array** of state slugs (`["normal"]` or non-empty subset of `["under_connected", "struck", "war_touched"]`) matching v1 `provinces_season.gd:155-182`.

### RC03-P1-16: `provinces_season.rs` Modifier Schema (`seasons_left`/`kind` vs v1 `seasons`/`event`), Missing `s.wars` Check, & Stale `place.local.pop` / `region.pop_units`
- **Raw Findings (1):** `N07:P1-14`
- **v2 Locations:** `v2/crates/sim-world/src/provinces/provinces_season.rs:277-284, 348-455, 555-607`.
- **v1 Oracle Proof:** `v1:world/provinces_events.gd:63, 95-110, 206, 265-272`; `v1:world/provinces_season.gd:173`.
- **Root-Cause Fix Spec (with Mandatory Split):**
  1. **Split:** Extract modifier ticking, `reg_at_war`, and Spring `place.local.pop` / `region.pop_units` scaling into `provinces/provinces_events.rs` (~240 LOC) so `provinces_season.rs` drops from 699 -> ~540 LOC.
  2. Write `"seasons"` and `"event"` on `prov.modifiers` entries (reading `"seasons"` with `"seasons_left"` fallback, and `"event"` with `"kind"` fallback for v2-save compatibility).
  3. Update `reg_at_war` to check BOTH `s.wars` non-empty AND `s.relation == "war"` (matching `great_projects_sim::sect_at_war`).
  4. In Spring population update, scale settlement `place.local.pop` by `P / P0` and recompute `region.pop_units` from its provinces' populations.

### RC03-P1-17: `buildings.rs` Site Upkeep Omits `* level` & `def.sites` Filtering; `construct_or_upgrade` Burns 100% Cash & Skips Holder/`needs` Checks
- **Raw Findings (1):** `N07:P1-15`
- **v2 Locations:** `v2/crates/sim-world/src/provinces/buildings.rs:135-145, 269-292`.
- **v1 Oracle & Data Proof:** `v1:world/province_buildings.gd:364-370`; `assets/data/province_buildings.json`.
- **Root-Cause Fix Spec:**
  1. In `building_upkeep_with_site` (`buildings.rs:135-145`), compute `site_part = def.upkeep_site_frac * matching_sites_value.max(0.0) * (level as f64)` summing ONLY sites whose kind is listed in `def.sites`.
  2. In `construct_or_upgrade` (`buildings.rs:269-292`), verify `payer_sect` holds `province_id` and that `def.needs` (e.g., `"water"` for `landing`) is satisfied on the province; charge `(1.0 - goods_frac) * cost` cash burn and record `goods_frac * cost` into `kind_due` (matching v1).
  3. Net LOC delta: `+25` (`buildings.rs` ~373 after `RC03-P0-10`).

### RC03-P1-18: `cave_abode.rs` Non-Abode Immediate Raise, Unchecked `claim_abode`, Colliding Unregistered NPC Ruins, & Simultaneous Upgrade + Unpaid
- **Raw Findings (2):** `N07:P1-16`, `C03:P3-7` (1 coupled defect merged)
- **v2 Locations:** `v2/crates/sim-world/src/provinces/cave_abode.rs:345-422, 448-511, 575-613, 672-696`.
- **v1 Oracle Proof:** `v1:world/cave_abode.gd:235-260, 488-505, 943-1025`.
- **Root-Cause Fix Spec (with Mandatory Split):**
  1. **Split:** Move `npc_season` and ruin placement/recycling helpers out of `cave_abode.rs` (745 LOC) into `provinces/cave_abode_npc.rs` (~240 LOC) -> `cave_abode.rs` ~550 LOC.
  2. **`raise_abode` (`448-511`):** Reject `!is_cave_abode` with `"not_cave_abode"` and queue `pending = Some(next_g)` for next season instead of writing `grade = next_g` immediately.
  3. **`claim_abode` (`345-422`):** Require `person.location_id == Some(place_id)` and migrate existing layer-1 works / clear `arrays_left` per v1 `cave_abode.gd:488-505`.
  4. **`npc_season` (`cave_abode_npc.rs`):** Place newly formed ruins on a free passable tile within `ruin_search_radius`, register the new ruin ID in `region.places`, set `abode.owner = dead_npc_id` + populate `ruin_cache`, recycle the oldest ruin when `existing_ruins >= cfg.ruin_cap`, and require `purse >= raise_cost + up` (`672-696`) before raising NPC abode grade so grade-up and `abode_unpaid` increment never fire simultaneously.

### RC03-P1-19: `map_production.rs` Includes Hidden Places in `settle_pts`, Drops `herb_split`/`kind_split`, & Leaves Stale `own_value` / `production_value` on Zero Output
- **Raw Findings (1):** `N07:P1-18`
- **v2 Locations:** `v2/crates/sim-world/src/provinces/map_production.rs:246-256, 436-482`.
- **v1 Oracle Proof:** `v1:world/map_production.gd:433`.
- **Root-Cause Fix Spec:**
  1. Skip `pl.hidden == Some(true)` when building `settle_pts` (`246-256`).
  2. Distribute herb site outputs across `grounds` via `herb_split` and multi-kind resource sites via `kind_split` (`436-446`).
  3. Iterate ALL provinces and regions when writing outputs (`450-482`), clearing `prov.own_value` / `reg.production_value` to empty `{}` whenever `map_opt` is `None`.
  4. Net LOC delta: `+25` (`map_production.rs` 503 -> ~528).

### RC03-P1-20: `sects/wars.rs` `resolve_wars` Resurrects `compact_enforce`-Truced Wars & `conclude_war` Corrupts War Goals / Calls `check_fall` Unconditionally
- **Raw Findings (3):** `N08:P1-2`, `H08:P1-01`, `H08:P1-02` (2 duplicates merged)
- **v2 Locations:** `v2/crates/sim-world/src/sects/wars.rs:186-277, 289-330, 365-486, 569-583`.
- **v1 Oracle Proof:** `v1:sects/sect_politics.gd:3227-3274, 3348-3385`.
- **Root-Cause Fix Spec (with Mandatory Split):**
  1. **Split:** Extract `resolve_wars` + `war_defense_mult` into `sects/wars_resolve.rs` (~260 LOC) so `wars.rs` stays `<= 560` LOC.
  2. **Forced-Truce Integrity (`wars_resolve.rs`):** Inside the war loop, skip any entry where `!has_active_war(db, a, d)` (catching wars forcibly truced by an earlier `compact_enforce` conclusion in the same tick). Before writing `survivors` back into `w_wars["wars"]`, retain ONLY wars where `a_ok && d_ok && has_active_war(db, a, d)`.
  3. **War-Goal & Victor-Direction Semantics (`wars.rs::conclude_war`):**
     - Verify victor direction (`victor == wa` vs defender victory — if defender wins an offensive war, route through `conclude_war_failed` / defensive peace instead of letting defender execute attacker's conquest goal).
     - `"rebellion"`: assign victor to `w.backer` (or highest-attitude active great sect, else independent) at `new_lord_loyalty` (`50.0`, `"restless"`).
     - `"vassal"`: transfer the targeted minor vassal `w.goal.id` from `loser` to `victor` (do NOT vassalize `loser` itself).
     - `"site"`: transfer ONLY the targeted site (`w.goal.id`), never falling through to full-region annexation.
     - Call `check_fall(db, loser, victor, year, season)` **ONLY** in the `"region"` branch (`v1:sect_politics.gd:3357`).
  4. **`check_fall` Guards (`wars.rs:475-486, 569-583`):** Early-return `Ok(false)` if `d.status.as_deref() != Some("active")`, and set `d.wars = Some(Value::Array(Vec::new()))` on fall.

### RC03-P1-21: `resolve_wars` Omits F9 Fortune, Casualties, `war_cost`, `military_drop_every`, & Weariness Truce; `war_defense_mult` Double-Counts Military
- **Raw Findings (3):** `H08:P1-03`, `N08:P2-3`, `H08:P2-02` (2 duplicates merged; `politics.rs` attitude/relation half of `N08:P2-3` covered in `RC03-P2-06`)
- **v2 Locations:** `v2/crates/sim-world/src/sects/wars.rs:61-78, 195-250` (moving to `sects/wars_resolve.rs`).
- **v1 Oracle & Data Proof:** `v1:sects/sect_politics.gd:2934-3084`; `assets/data/sects_members.json` (`politics.fortune: [0.85, 1.15]`, `loss_k: 0.013`, `war_cost: 0.5`, `military_drop_every: 4`, `weariness_limit: 40`, `cold_peace_attitude_drift: 8.0`, `def_seat: 1.2`).
- **Root-Cause Fix Spec:**
  1. In `wars_resolve.rs::war_defense_mult`, remove the double-counted `mil_lv * 0.03` term (already folded into `strengths()`), and apply `def_seat` (`1.2`) when defending seat region plus `ho_thanh_dai_tran` Great Project defense bonus (`v1:sect_politics.gd:3077-3084`).
  2. In `wars_resolve.rs::resolve_wars`, apply deterministic F9 `fortune` roll (`[0.85, 1.15]`), deduct seasonal `war_cost` from belligerent treasuries (via `MoneyLedger::burn`), apply `loss_k` casualties (tracking `war_deaths: u64` in `S3Outputs` for `sim-session` handoff `C03:P2-18`), drop `military` every `military_drop_every` seasons, and trigger weariness truce at `weariness_limit` with `cold_peace_attitude_drift`.

### RC03-P1-22: `maybe_declare_ai_war` Allows Lord-Vassal Self-Wars, Non-Keeper `compact_enforce`, Positive-Attitude Fallback Wars, & Wrong Target Region
- **Raw Findings (2):** `N08:P1-3`, `H08:P2-01` (1 duplicate merged)
- **v2 Locations:** `v2/crates/sim-world/src/sects/politics_war_ai.rs:110-191`.
- **v1 Oracle Proof:** `v1:sects/sect_politics.gd` (`_declare_wars`).
- **Root-Cause Fix Spec:**
  1. Exclude pairs where `sa.lord_id == Some(b)` or `sb.lord_id == Some(a)`, and skip vassal attackers (`sa.lord_id.is_some()`) for non-rebellion AI wars.
  2. Restrict `goal = "compact_enforce"` strictly to attackers with `doctrine == "compact_keeper"`.
  3. Require hostile attitude (`score <= min_att`, never positive `<= 10.0`) for fallback war declarations, and resolve `target_region` from `db.regions` where `reg.holder == Some(defender_s)` (not `defender.regions.first()`).
  4. Net LOC delta: `+15` (`politics_war_ai.rs` 242 -> ~257).

### RC03-P1-23: Infinite `sect_succession` News Spam Loop on Vacant Active Sects With No Eligible NPC
- **Raw Findings (1):** `N08:P1-4`
- **v2 Locations:** `v2/crates/sim-world/src/sects/politics.rs:524-548`; `v2/crates/sim-world/src/sects/succession.rs:138-184`.
- **v1 Oracle Proof:** `v1:sects/sect_politics.gd:1803-1848` (enters `regency = true` or dissolves 0-member landless minor sects).
- **Root-Cause Fix Spec:**
  1. In `succession.rs::force_succession`, when `chosen.is_none()` and `old_leader.is_none()`: if `sect.regency == Some(true)` already, return without emitting another news event. Otherwise set `sect.regency = Some(true)` (and dissolve 0-member landless minor sects per v1) and log the regency/dissolution event once.
  2. Clear `sect.regency = Some(false)` as soon as a valid leader is installed.
  3. Net LOC delta: `+15` (`succession.rs` 365 -> ~380).

### RC03-P1-24: Fallen Sect Loyalist Drift Constants Diverge from v1
- **Raw Findings (2):** `H08:P1-04`, `N08:P2-1` (1 duplicate merged)
- **v2 Locations:** `v2/crates/sim-world/src/sects/politics.rs:20-30`.
- **v1 Oracle Proof:** `v1:sects/sect_politics.gd:43-48, 3510-3522` (`BASE=0.12`, `MAX=0.45`, `LEADER_MULT=0.65`, `ELDER_MULT=0.80`).
- **Root-Cause Fix Spec:** Update constants at `politics.rs:20-30` from `0.08 / 0.55 / 0.45 / 0.70` to `0.12 / 0.45 / 0.65 / 0.80` (or read from `sects_members.json` with those exact defaults). Net LOC delta: `0`.

### RC03-P1-25: F19 `invest_track` Greedy Military Preemption, Missing Tie-Breaks, & Hardcoded `mix_rest`
- **Raw Findings (2):** `N08:P1-8`, `H08:P1-05` (1 duplicate merged)
- **v2 Locations:** `v2/crates/sim-world/src/sects/economy.rs:341-385`.
- **v1 Oracle & Data Proof:** `v1:sects/sect_economy.gd:221-287`; `assets/data/sects_members.json:economy.mix_rest`.
- **Root-Cause Fix Spec:**
  1. Load `economy.mix_rest` into `SectEconomyConfig` (paired with `RC03-P2-08`).
  2. In `invest_track`, compute `deficit = target_share - (invested_of(sect, track) / total)` simultaneously across all 4 tracks (`military` at `mil_target`, others at `(1.0 - mil_target) * w / rest_sum`), selecting max deficit with `1e-9` tolerance, `first_track` tie-break, and lowest next-level marginal cost tie-break per v1 `sect_economy.gd:235-287`.
  3. Net LOC delta: `+18` (`sects/economy.rs` 543 -> ~561).

### RC03-P1-26: Sect Membership, Atonement, Promotion, Manual Learning, & Rule 28 Succession Missing Core Gates & Roster Sync
- **Raw Findings (8):** `H08:P1-06`, `N08:P2-4`, `N08:P2-5`, `C03:P2-4`, `C03:P2-19`, `H08:P2-08`, `C03:P3-5`, `H08:P3-01` (7 duplicates/coupled defects merged)
- **v2 Locations:** `v2/crates/sim-world/src/sects/members.rs:15-28, 117-169, 242-336, 375-425, 573-610`; `sects/succession.rs:12-65, 188-314`; `economy/world_money.rs:413-418`.
- **v1 Oracle & Data Proof:** `v1:sects/sect_members.gd:580-615, 760-835, 1009-1120`; `assets/data/sects_members.json` (`enforcement`, `succession`, `admission`, `disciple_errand`).
- **Root-Cause Fix Spec:**
  1. **`join_sect` (`members.rs:117-169`):** Enforce `recruit_line` (`20 - 10 * recruitment_dial`), `SectAdmission::admits_outer`, and seat-location check (when player-initiated); if departing `old_s.leader_id == Some(pid)`, invoke `force_succession(db, old_sid, Some(pid), "leader_left", year, season)`.
  2. **Desertion roster sync (`world_money.rs:413-418`):** When detaching a deserted NPC via `db.set_person_sect(pid, None)`, also `retain` `pid_s` out of `sect.members`.
  3. **`promote_member` & `rank_order` (`members.rs:15-28, 242-280`):** Return `Option<u8>` from `rank_order` (rejecting unknown ranks); enforce `SectAdmission::admits_core` for `noi_mon`+, and disallow skipping directly into `tong_chu` via `promote_member`.
  4. **`atone_sect_expulsion` (`members.rs:300-336`):** Enforce `atonement_unlock_season` cooldown (`8` seasons), clear `enforcement_warning` and `expulsion_reason`, and clamp standing to `rec.standing.max(-20.0).max(recruit_line).max(0.0)`.
  5. **`learn_sect_manual` (`members.rs:375-410`), `apply_sect_lever` (`413`), `disciple_errand_params` (`573-610`), `change_standing`:** Validate `required_rank`, `required_standing`, non-expelled status, `realm_min`/`linh_can`, and populate `PersonTechRecord.def: Some(...)` from `GameData`; validate `dial` against `allowed_dials`; parse actual `assets/data/sects_members.json:disciple_errand` keys; emit `enforcement_warning` at `-25.0` standing.
  6. **Rule 28 Succession (`succession.rs:12-65, 188-314`):** Enforce `min_rank == truong_lao`, `min_realm_great: 3` / `min_realm_minor: 2`, `min_standing: 60.0`, `min_contribution: 1500` (and debit fee), `SectAdmission::admits_head`, and `head_trial_cd_until` inside `challenge_sect_head` and `claim_sect_succession`; apply loss penalties (`-50%` contrib, `-10` standing, 6-season cooldown) on failed challenge; clear `pending_head_succession` on claim; align `pick_successor` to v1 (`truong_lao`/`tong_chu` bucket -> `(realm_index, stage, id)` + `hereditary_clan` kin bonus).
  7. **LOC Budget:** `members.rs` (616 -> ~725 LOC, or extract `disciple_errand_params` + `learn_sect_manual` to `sects/members_ops.rs` if `>730`); `succession.rs` (365 -> ~440 LOC).

### RC03-P1-27: `pin_dao_lu` Checks `p.traits` Instead of `SectRecord.marriage_policy` & Misses v1 String `past_spouses`
- **Raw Findings (2):** `N08:P1-5`, `H08:P1-09` (1 duplicate merged)
- **v2 Locations:** `v2/crates/sim-world/src/ties/ties_pin.rs:14-27, 77-81`.
- **v1 Oracle Proof:** `v1:relationships/ties.gd:322-345, 445-456, 506, 633-722`.
- **Root-Cause Fix Spec:**
  1. Pass `db: &WorldDb` into `has_celibacy_or_widow_vow(db, p)`: look up `p.parsed_sect_id().and_then(|sid| db.sects.get(sid))` and check `marriage_policy`: `"celibate_strict"` blocks all members; `"celibate_elders"` blocks senior/elder ranks (`tong_chu`, `truong_lao`, `thai_thuong`, `pho_tong`, `pho_tong_chu`, `retired_head`, `khach_khanh`); honor `romance_open` exemption.
  2. Match BOTH object (`{"id": "p5"}`) and v1 string (`"p5"`) entries in `past_spouses`.
  3. Add missing v1 guards in `pin_dao_lu`: `past_su_do`, `past_ket_nghia`, `notable`, `unclosed_marriage_partner`, `mourning_cooldown`, and unpaired `marital_status == "married"`.
  4. Net LOC delta: `+35` (`ties_pin.rs` 372 -> ~407).

### RC03-P1-28: Widow Transition Hardcodes `age < 60.0` (vs `0.70 * realm_lifespan`), `clear_spouse_field` Overwrites `"widowed_open"`, & `late_spouse` Schema
- **Raw Findings (2):** `N08:P1-6`, `H08:P2-10` (1 duplicate merged)
- **v2 Locations:** `v2/crates/sim-world/src/ties/families.rs:20, 127-141`; `v2/crates/sim-world/src/ties/ties_pin.rs:324-328`.
- **v1 Oracle Proof:** `v1:relationships/families.gd:519-540, 669-674`; `v1:relationships/ties.gd:440-446`.
- **Root-Cause Fix Spec:**
  1. In `families.rs::apply_widow_transition`, replace `sp.age < 60.0` with v1's lifespan-relative check (`sp.age < 0.70 * realm_lifespan(sp.realm_index)` and `!has_trait(sp, "elderly") && !has_trait(sp, "aged_old")`).
  2. In `ties_pin.rs:325`, include `"widowed_open"` in `!matches!(p.marital_status.as_deref(), Some("widowed" | "widowed_open" | "vowed_widow"))` (and compute `"widowed_open"` vs `"vowed_widow"` consistently if `apply_widow_transition` has not run yet).
  3. Store `late_spouse` / `late_dao_lu` consistently with v1 string contract (or confirm/read both string and object) and enforce `parent_age_gap` on `co_parent` in `Families::link`.
  4. Net LOC delta: `+20` (`families.rs` 258 -> ~278).

### RC03-P1-29: Ties Write Pipeline Corruption — `TieOp::Soft` Strips `deed`/`floor`/`outside_cap`, `write_soft` `deed` Cap Bypass & Premature `end_part("replaced")`, `write_debt` Missing Cap/`floor`, & `TieId(1)` Fallback
- **Raw Findings (6):** `N08:P1-7`, `H08:P1-07`, `H08:P1-08`, `H08:P1-10`, `N08:P2-7`, `H08:P2-09` (5 duplicates/coupled defects merged)
- **v2 Locations:** `v2/crates/sim-world/src/ties/tie_parse.rs:99-125`; `ties/tie_tick.rs:45-53, 198-211, 627-642`; `ties/ties_ops.rs:393, 489-550, 604-606, 614-707`; `ties/tie_inherit.rs:265-274`.
- **v1 Oracle Proof:** `v1:relationships/ties.gd:261, 931-995, 1049-1088`; `v1:relationships/tie_tick.gd:200-235, 655-663, 698-705`.
- **Root-Cause Fix Spec (with Mandatory Split):**
  1. **Split:** Extract `write_debt`, `set_feud`, and `ensure_tie_record` from `ties/ties_ops.rs` (743 LOC) into `ties/ties_ops_debt_feud.rs` (~210 LOC) -> `ties_ops.rs` ~590 LOC.
  2. **`TieOp::Soft` (`tie_parse.rs`, `tie_tick.rs`):** Add `deed: bool`, `floor: bool`, and `outside_cap: bool` to `TieOp::Soft`, parse them from queued JSON payloads, and forward all three to `SoftWrite` in `apply_soft_or_debt`.
  3. **`write_soft` (`ties_ops.rs`):**
     - Remove `&& !req.deed` from the new-record cap check (`502`): `deed` bypasses ONLY the existing-record stronger-soft replacement guard, never `cap_ordinary`/`cap_notable`. When at cap, admit only if strictly stronger than weakest (`delta_h > weakest_s`) and evict weakest (or protect newly admitted record in Pass 5 `evict_to_limit` so it is never self-evicted).
     - Move the `norm_kind == "enmity" && rec.feud.contains_key(&holder_s)` early return **BEFORE** calling `ties_pin::end_part(..., "replaced", ...)`.
     - Support negative `delta_units` to weaken/remove an existing soft tie (`492`).
     - Clear BOTH `holder_s` and `other_s` from `outside_cap` when overwriting non-`outside_cap` symmetric soft ties (`605`).
  4. **`write_debt` & `set_feud` (`ties_ops_debt_feud.rs`, `tie_inherit.rs:265`):**
     - Add `floor: bool` and new-record cap check to `write_debt` (`tie_inherit.rs:265` passes `floor: true` -> `max(prev, inherited)` instead of additive stacking); clear only `other_s` from `outside_cap`.
     - In `set_feud`, accept explicit `season: i64` parameter (removing implicit `w_clock["season"]` fallback) and call `ties_pin::end_part(..., "replaced", season)` when clearing replaced `enmity`/`friend`/`rival`.
     - In `ensure_tie_record`, return `Option<TieId>` (or `SimResult`) instead of falling back to `TieId(1)` on `alloc_id == 0`.

### RC03-P1-30: Event Pruning Schema Mismatches — Dead Tie-Cause & Active-Arc Extractors + Missing v1 Protected Event Types & Retention Windows
- **Raw Findings (3):** `N08:P1-9`, `H08:P1-11`, `H08:P2-13` (2 duplicates merged; note `H08:P2-13` event-state & item-clutter sub-clauses cross-linked in `RC03-P1-32` & `RC03-P2-16`)
- **v2 Locations:** `v2/crates/sim-world/src/pruning/events_auctions.rs:64-155`.
- **v1 Oracle & v2 Schema Proof:** `v1:world/world_ticker_pruning.gd:1892-1960, 2080-2100, 2195-2235`; v2 arc storage in `v2/crates/sim-story/src/agency/arcs.rs:35, 645` (`w_npc_arcs["arcs"]`) vs v1 `w_npc_arcs["active"]`.
- **Root-Cause Fix Spec:**
  1. **Tie-Cause Protection (`103-114`):** Extract event IDs from nested tie structures: `tie.feud[holder].cause.event`, `tie.feud[holder].death.event`, `tie.soft.dir[holder].cause.event`, `tie.soft.cause.event`, `tie.debt.cause.event`, `tie.pin[kind].cause.event`, and `tie.history[*].event`.
  2. **Arc Event Protection (`116-126`):** Scan BOTH v2 `w_npc_arcs["arcs"]` AND v1 `w_npc_arcs["active"]` arrays for `event_ids`, `events`, `stage_events`, `seed_event_id`, `climax_event_id`, `cause_ref`, and `last_event_id`.
  3. **Protected Event Types & Retention Windows (`64-86, 150`):** Add all 18 v1 `_PROTECTED_EVENT_TYPES`, `era_` prefix, `dao_lu` `tie_end` immortality, `data.{milestone, milestone_id, fact}`, per-type retention windows (`npc_event` 20y, `milestone_intent` 1y, routine `coloc_duel` 2y), and `archived_events` snapshot support.
  4. Net LOC delta: `+55` (`events_auctions.rs` 333 -> ~388).

### RC03-P1-31: Dead-Person Pruning Omits Chronicle/Ledger/Observer/Active-Arc Blockers & Closed-Quest Variants
- **Raw Findings (2):** `N08:P1-10`, `H08:P1-12` (1 duplicate merged)
- **v2 Locations:** `v2/crates/sim-world/src/pruning/mod.rs:79-139`; `v2/crates/sim-world/src/pruning/dead_strangers.rs:38-78, 161-175, 227`.
- **v1 Oracle Proof:** `v1:world/world_ticker_pruning.gd:185, 711, 746-751, 1106-1127, 1318-1324`.
- **Root-Cause Fix Spec:**
  1. In `pruning/mod.rs::s11_prune`, build a single shared protected/blocked person set incorporating:
     - Observer-watched person IDs (`w_meta["watch_ids"]` / observer watch list).
     - Active NPC arc participants from BOTH `w_npc_arcs["arcs"]` (`roles`, `actor_ids`, `target_id`) and `w_npc_arcs["active"]` / `w_npc_arcs["actor_claims"]`.
     - Open quests excluding all `_CLOSED_QUEST_STATUSES` (`"done" | "failed" | "expired" | "completed" | "abandoned" | "cancelled"`), scanning all 5 keys `["giver_id", "target_id", "npc_id", "offerer_id", "root_id"]`.
     - `world_ledgers` referenced person IDs and protected event participants (`data.{authored, secret, biography, divine, tier, id}` + protected chronicle/biography/divine types).
  2. Enforce this shared blocker set in BOTH Spring `compact_dead_strangers` and Winter `compact_dead_cast_records_protected`.
  3. Net LOC delta: `+45` (`pruning/mod.rs` 244 -> ~289, `dead_strangers.rs` 300 -> ~315).

### RC03-P1-32: Summer `prune_expired_event_state` Wipes `prior_player`/`prior_life`/`divine_touched` History & Omits `event_meta.pacing` Cleanup
- **Raw Findings (1):** `N08:P1-11` (cross-linked with `H08:P2-13` event-state clause)
- **v2 Locations:** `v2/crates/sim-world/src/pruning/events_auctions.rs:188-265`.
- **v1 Oracle Proof:** `v1:world/world_ticker_pruning.gd:2137-2266`.
- **Root-Cause Fix Spec:**
  1. Across all three cleanup loops (`event_flags`, `event_followups`, `standing`), exempt any person with `is_player || prior_player || prior_life || was_player || divine_touched` (checking typed fields / `extras`).
  2. Prune expired entries in `event_meta["pacing"]` beyond their cooldown horizon.
  3. Net LOC delta: `+25` (`events_auctions.rs` ~413).

### RC03-P1-33: `sync_natal_pause` Corrupts Bond Progress, Checks `waning_years` Only, & Fails to Clear Missing/Unequipped Natal Items
- **Raw Findings (1):** `N08:P1-14`
- **v2 Locations:** `v2/crates/sim-world/src/build_gen/generator.rs:246-263`.
- **v1 Oracle Proof:** `v1:build/build_generator.gd:3463-3505`.
- **Root-Cause Fix Spec:**
  1. Check whether `p.natal_item_id` still exists in `db.items`, is owned by `pid`, and is currently equipped; if not, clear `natal_item_id`, `natal_paused`, `natal_anchor_season`, and `natal_base_seasons`.
  2. Compute pause predicate from actual artifact-slot deficit (equipped artifacts > available artifact slots after realm/waning modifiers) rather than `waning_years` alone.
  3. On transition `unpaused -> paused`, bank elapsed seasons: `if anchor >= 0 { base += (abs_season - anchor).max(0); }` and set `natal_anchor_season = Some(-1)`; on transition `paused -> unpaused`, set `natal_anchor_season = Some(abs_season)`.
  4. Net LOC delta: `+25` (`generator.rs` ~404).

### RC03-P1-34: `RatingBgService::roll_ratings_into_db` Discards All `pair_scores`, Omits `offset_keep` Decay, & Drops `offset` from `active_ratings`
- **Raw Findings (2):** `N08:P1-12`, `H08:P2-14` (1 duplicate merged; ephemeral-key half of `H08:P2-14` covered in `RC03-P2-17`)
- **v2 Locations:** `v2/crates/sim-world/src/rating_bg_compile/service.rs:58-63, 145-232`; `rating_bg_compile/season_batch.rs:60-76`.
- **v1 Oracle Proof:** `v1:combat/ranking/rating_service.gd:2680-2720`.
- **Root-Cause Fix Spec:**
  1. Carry `(lo_id, hi_id)` fighter IDs alongside each score in `SeasonBatchResult.pair_scores`.
  2. In `roll_ratings_into_db`:
     - When refreshing a panel's `base`, scale `prior_offset *= offset_keep` and `prior_n = (prior_n as f64 * offset_keep).round() as u32 + panel.fights`, incrementing `panels`, `sig`, and `version` per `rating_service.gd:2685-2690`.
     - Apply Elo updates from `res.pair_scores` into both fighters' `offset` (and `n`) in `db.ratings`.
     - Store `base + offset` in `self.active_ratings` (matching `hydrate_from_db` at `service.rs:58-63` so pre-reload and post-reload ratings match identically).
  3. Net LOC delta: `+40` (`service.rs` 400 -> ~440, `season_batch.rs` 365 -> ~375).

### RC03-P1-35: `run_season_batch` Applies `live_budget` Separately to Pairs & Panels as Job Counts (~20x Fight Budget Blowup)
- **Raw Findings (1):** `N08:P1-13`
- **v2 Locations:** `v2/crates/sim-world/src/rating_bg_compile/season_batch.rs:89-112`.
- **v1 Oracle Proof:** `v1:combat/ranking/season_batch.gd` (`panel_fights + pair_fights <= budget`).
- **Root-Cause Fix Spec:**
  1. Replace separate `pairs.truncate(max_jobs)` and `panels.truncate(max_jobs)` with a single combined fight counter `used_fights`: run panel walks while `used_fights < budget` (charging actual `panel.fights` per panel), then run pair fights only with the remaining budget `budget.saturating_sub(used_fights)`.
  2. Net LOC delta: `+12` (`season_batch.rs` ~387).

---

## P2 Root Causes

### RC03-P2-01: `tick_manual_leaks` Platform `f64::hypot`, Silent `-40` Penalty, Dropped History, & Missing `leak_id`
- **Raw Findings (2):** `N07:P2-1`, `H07:P2-3` (1 duplicate merged)
- **v2 Locations:** `v2/crates/sim-world/src/economy/pavilion.rs:610-733` (moving to `economy/pavilion_curate.rs`).
- **v1 Oracle & Data Proof:** `v1:economy/market_pavilion.gd:943-967`; `assets/data/sects_members.json:standing_events.leak_discovered = -40`.
- **Root-Cause Fix Spec:** Replace `f64::hypot(dx, dy)` with `sim_core::gmath::sqrt(dx * dx + dy * dy)`; read `-40.0` from config (`standing_events.leak_discovered`); log a bilingual discovery chronicle event via `crate::bilingual::log_bilingual`; assign a monotonic `leak_id` per leak into the RNG seed; and retain discovered leaks (`discovered: true`, skipped on future rolls).

### RC03-P2-02: `world_money_late.rs` Omits `SectPolitics::pulls_of`, Weights `v_own_shares` by Place Kind, & Hardcodes `compact_dues` Config
- **Raw Findings (3):** `N07:P2-3`, `H07:P2-11`, `C03:P3-10` (2 duplicates merged)
- **v2 Locations:** `v2/crates/sim-world/src/economy/world_money_late.rs:221-263, 274-309, 320-347, 405-437`.
- **v1 Oracle & Data Proof:** `v1:economy/world_money.gd:1421, 1685`; `v1:economy/world_money_fast.gd:1122, 1360, 1387`; `assets/data/sects_members.json:politics.compact_keeper.{compact_dues_rate, compact_dues_reserve_mult}`.
- **Root-Cause Fix Spec:** Apply `SectPolitics::pulls_of.{draw_mult, invest_share}` in `run_heads_draw` and `run_treasury_rule`; weight `v_own_shares` by regional site + herb-site output values instead of `place.kind` constants; read `compact_dues_rate` (`0.025`) and `compact_dues_reserve_mult` (`1.0`) from `GameData` / config instead of hardcoding. Net LOC delta: `+25` (`world_money_late.rs` ~670).

### RC03-P2-03: English-Only / Missing `EventRecord.text_params` Bilingual Logging & Hardcoded `scar_c = 0.40`
- **Raw Findings (1):** `N07:P2-4`
- **v2 Locations:** `v2/crates/sim-world/src/auctions/pool.rs:601-623`; `provinces/mod.rs:197-227`; `provinces/map_change.rs:208-235, 319-340, 360, 415-445`.
- **Root-Cause Fix Spec:** Route `log_auction_news`, `s2_spring` item decay, and `map_change` chronicle writes through `crate::bilingual::log_bilingual` populating both `text_params["en"]` and `text_params["vi"]`; replace hardcoded `0.40` at `map_change.rs:360` with `great_project_config().constants.scar_c`. Net LOC delta: `+15` (`map_change.rs` 446 -> ~461).

### RC03-P2-04: Market Closed Reason String Mismatch (`"venue_closed"` vs v1 `"market_closed"`)
- **Raw Findings (1):** `H07:P2-6`
- **v2 Locations:** `v2/crates/sim-world/src/economy/market_ops.rs:79, 104`.
- **v1 Oracle Proof:** `v1:economy/market.gd:846-867, 2205` emits `"market_closed"`.
- **Root-Cause Fix Spec:** Change `"venue_closed"` to `"market_closed"` at `market_ops.rs:79, 104` (after verifying UI/client locale keys in `sim-session` / web frontend accept `"market_closed"`). Net LOC delta: `0`.

### RC03-P2-05: `tick_expired_truces` Leaves Timerless `"truce"` Relations Permanently Stuck
- **Raw Findings (1):** `N08:P2-2`
- **v2 Locations:** `v2/crates/sim-world/src/sects/politics_war_ai.rs:36-41`.
- **v1 Oracle Proof:** `v1:sects/sect_politics.gd:1367` (missing timer defaults to `0`, restoring `"peace"`).
- **Root-Cause Fix Spec:** Replace `let Some(cur) = ta.into_iter().chain(tb).max() else { continue; };` with `let cur = ta.into_iter().chain(tb).max().unwrap_or(0);`. Net LOC delta: `0`.

### RC03-P2-06: Sect Politics, Diplomacy, & Fall Sweep Parity (`attitude_target`/`step`, `peace<->pact<->feud`, Grudge Fade, Vassal Loyalty/Rebellion, `diplomacy_action` Gates, `check_fall` Stash Sweep)
- **Raw Findings (3):** `H08:P2-03`, `H08:P2-04`, `H08:P2-05` (2 merged; also covers `politics.rs` attitude/relation half of `N08:P2-3`)
- **v2 Locations:** `v2/crates/sim-world/src/sects/politics.rs:163-179, 488-558`; `sects/wars.rs:151-170, 590-605`; `sects/wars_log.rs:308-320`.
- **v1 Oracle & Data Proof:** `v1:sects/sect_politics.gd:3640-3669`, `_attitudes`, `_maybe_rebel`; `assets/data/sects_members.json:politics.player_diplomacy`.
- **Root-Cause Fix Spec:**
  1. In `politics.rs`: port `peace <-> pact <-> feud` thresholds and grudge fade into `run_s3_sects`; compute `attitude_target` with border count `b_k * bord`, `p_k`, grudge, `pulls_of`, balance of power, and site `friction`; step with rounded `[1.0, 5.0]` (`k_a = 0.15`); default vassal loyalty to `60.0` with `k_prot`/`pulls_of`/`-k_refuse`/lord-switch/`_maybe_rebel`; remove arbitrary `active_ids.len() >= 10` AI war gate.
  2. In `wars.rs`: enforce `player_diplomacy` costs/cooldowns/rank/standing/willingness in `diplomacy_action`; unify attitude rounding between `wars_log::shift_attitude` and `politics::attitude_step`; align `check_fall` treasury distribution to v1 ruin sweep / `stash:vid` transfer fallback instead of unconditional 50% burn.
  3. Net LOC delta: `+70` across `politics.rs` (594 -> ~664) and `wars.rs` (~580 after `wars_resolve.rs` split).

### RC03-P2-07: `sects/works.rs` `build_best` Burns Directly Into Track & `upkeep_works` Diverges from `world_money_late.rs`
- **Raw Findings (2):** `N08:P2-6`, `H08:P2-06` (1 duplicate merged)
- **v2 Locations:** `v2/crates/sim-world/src/sects/works.rs:43-140`.
- **v1 Oracle Proof:** `v1:sects/sect_works.gd:837-1063`.
- **Root-Cause Fix Spec:** Delegate `upkeep_works` directly to canonical `economy/world_money_late.rs::run_works_upkeep` (after `RC03-P1-09`), eliminating the divergent duplicate; update `build_best` to select province buildings / apply `track_surcharge` above `free_level` / accumulate `works_saving` per v1 `sect_works.gd` instead of burning directly into `invested[track]` with `old.max(...)`. Net LOC delta: `+25` (`works.rs` 145 -> ~170).

### RC03-P2-08: `sects/economy.rs` `OnceLock` Pinning, Unparsed JSON Config Keys, & Hardcoded `collapse_seasons` / `mil_window`
- **Raw Findings (2):** `H08:P2-07`, `N08:P3-4` (1 merged)
- **v2 Locations:** `v2/crates/sim-world/src/sects/economy.rs:58, 124, 395, 491-498`.
- **v1 Oracle & Data Proof:** `assets/data/sects_members.json` (`economy.{pay_by_state, mix_rest, cap_base, i, intake_target, rec_k, desert_share}`, `politics.collapse_seasons: 4`, `demand.mil_window: 4`).
- **Root-Cause Fix Spec:** Replace `OnceLock` with a keyed cache (keyed by config hash / `GameData` pointer+length, or pass `&SectEconomyConfig` from caller) so tests and hot-reloaded data don't pin stale config; parse `pay_by_state`, `mix_rest`, `cap_base`, `i`, `intake_target`, `rec_k`, `desert_share`, `collapse_seasons`, and `mil_window` from `sects_members.json`; replace hardcoded `4` (`395`) and `hist.truncate(3)` (`497`) with `cfg.collapse_seasons` and `cfg.mil_window.saturating_sub(1)`. Net LOC delta: `+35` (`sects/economy.rs` ~596).

### RC03-P2-09: `tie_inherit::inherit_on_death` Omits `mourners2` on Inherited Feuds & Miscomputes Death `end_reason`
- **Raw Findings (2):** `N08:P2-8`, `H08:P2-11` (1 duplicate merged)
- **v2 Locations:** `v2/crates/sim-world/src/ties/tie_inherit.rs:206-254, 280-310`; `ties/ties_pin.rs:307-328`.
- **v1 Oracle Proof:** `v1:relationships/tie_tick.gd:630-644, 675-693`.
- **Root-Cause Fix Spec:**
  1. When propagating `did`'s existing feuds (`206-254`), also collect `mourners2` (`dao_lu`, `ket_nghia`, `master`, `parents`) receiving inherited enmity per v1.
  2. In death `end_reason` (`280-310`), check BOTH `other_feud` and soft `enmity` plus `_hates(killer, did)`; only emit `"slain"` for hostile/feud kills, and deduplicate `past_spouses` + trigger widow transition identically for `"partner_died"` and `"slain"` in `ties_pin::clear_spouse_field`.
  3. Net LOC delta: `+30` (`tie_inherit.rs` 368 -> ~398).

### RC03-P2-10: `tie_tick::hook_pass` Skips Stale `tie_rows` on 0-Tie Living NPCs in `full` Mode & Omits `co_residing_with`
- **Raw Findings (1):** `N08:P2-9`
- **v2 Locations:** `v2/crates/sim-world/src/ties/tie_tick.rs:340-347, 387-450`.
- **v1 Oracle Proof:** `v1:relationships/tie_tick.gd:832-852`.
- **Root-Cause Fix Spec:** In `full` mode (`342-347`), also include living persons whose `tie_rows` is non-empty or whose `hook` bonus is non-zero even when `ties_by_person(pid)` is empty; sync `co_residing_with` / `dao_lu` co-residence relocation inside `recompute_person_hook`. Net LOC delta: `+25` (`tie_tick.rs` 657 -> ~682).

### RC03-P2-11: `demographics/mod.rs` Death-Flow Gaps (`kill_npc` Season Key, `wild_beasts_dirty`, & Step 5 `sect_successor` Heir)
- **Raw Findings (1):** `N08:P2-10`
- **v2 Locations:** `v2/crates/sim-world/src/demographics/mod.rs:56-63, 200-217, 391-476`.
- **v1 Oracle Proof:** `v1:world/world_ticker_demographics.gd:263`; `v1:world/inheritance.gd:74-90`.
- **Root-Cause Fix Spec:** Read `db.world.w_clock["season_i"]` (instead of absent `w_meta["season"]`) in `kill_npc`; set `db.world.w_meta["wild_beasts_dirty"] = Value::Bool(true)` on beast death (`200-217`); add Step 5 (`sect_successor`) to `default_heir_of` (`391-476`). Net LOC delta: `+20` (`demographics/mod.rs` 545 -> ~565).

### RC03-P2-12: `demographics/admission.rs` `is_home` Checks `hq_place_id` Only, `is_kin` Checks Parents Only, & `refusal_reason` Lists Extraneous Elements
- **Raw Findings (1):** `N08:P2-11` (also covers the `admission.rs` clause of `H08:P3-04`)
- **v2 Locations:** `v2/crates/sim-world/src/demographics/admission.rs:233-264, 385-395`.
- **v1 Oracle Proof:** `v1:world/world_ticker_demographics.gd:1645-1670`; `v1:sects/sect_admission.gd`.
- **Root-Cause Fix Spec:** Pass place->region/holder map into `allocate_claims` so `is_home` checks whether `home_id`/`location_id` lies in `srec`'s territory or held regions; expand `is_kin` to check `kin` pinned ties (siblings/grandparents/children, not just `parent_id`/`co_parent_id`); filter `refusal_reason` elements to `(b1, v1)` on core/head ranks. Net LOC delta: `+25` (`admission.rs` 442 -> ~467).

### RC03-P2-13: `s2_people.rs` & `s2_intake.rs` — Omitted Intake Counts, Uniform `50.0` Clones, `AdmissionConfig::default()`, `co_parent` Age/Cap Parity, Compound Surnames, `ht_floor_gate_mult` + `bt_fate`, & Realm Snapshot
- **Raw Findings (3):** `N08:P2-12`, `H08:P2-12`, `H08:P3-04` (2 duplicates/coupled defects merged; `admission.rs`/`duels.rs` clauses of `H08:P3-04` cross-linked in `RC03-P2-12` & `RC03-P2-14`)
- **v2 Locations:** `v2/crates/sim-world/src/demographics/s2_people.rs:194, 518, 530-698`; `demographics/s2_intake.rs:62, 76-82, 122-124, 157-159, 240, 258-266`.
- **v1 Oracle Proof:** `v1:world/world_ticker_s2.gd:101, 262, 514-515`; `v1:world/world_ticker_demographics.gd:551-562`; `v1:relationships/families.gd:209-214, 320-322, 742, 770`.
- **Important Contradiction Resolved (`N08:P2-12` vs `H08:P2-12` on `co_parent_id`):** Oracle `families.gd:320-322, 742, 770` explicitly specifies that `co_parent_id` does **NOT** alter primary `children_max` counts. Therefore `H08:P2-12` is correct and `N08:P2-12` sub-claim #3 is inverted: **REMOVE** `s2_intake.rs:76-82` (counting `co_parent_id` in initial `child_counts`) rather than adding a `co_parent` increment at line 260.
- **Root-Cause Fix Spec:**
  1. Move thermostat helpers out of `s2_people.rs` (701 LOC) into `s2_people_helpers.rs` (110 LOC) to keep `s2_people.rs <= 680` LOC.
  2. Update `out.cultivators`, `sect_counts_dense`, `reg_pop`, `prov_pop`, and `out.loose_people` for every cultivator spawned by `spawn_intake_cultivators`.
  3. In `s2_intake.rs`: pass `AdmissionConfig::from_game_data(gd)` (not `::default()`); require `co_parent.age >= child_age + parent_age_gap` (`>= 34.0`, not `>= 18.0`); remove lines `76-82` so `child_counts` tracks primary `parent_id` only; preserve compound Hán-Việt surnames via `COMPOUND_SURNAMES` table; roll varied `linh_can` elements/purity via `sim_rules::character::linh_can` and stamp `created_by: Some("intake")` / `Some("birth")`.
  4. In `s2_people.rs`: snapshot `living_tc/kd/na/ht` before the main loop (instead of mutating mid-loop); wire `ht_floor_gate_mult` and per-NPC `bt_fate` into breakthrough rolls.

### RC03-P2-14: `run_s5_duels` Raw Power vs Elo, Missing `"humbled"`/`"renowned"` & `tick_duel`, Replay Ring Pollution, & No Retry on Local Miss
- **Raw Findings (1):** `N08:P2-13` (also covers the `duels.rs:226` clause of `H08:P3-04`)
- **v2 Locations:** `v2/crates/sim-world/src/demographics/duels.rs:226, 288-347`.
- **v1 Oracle Proof:** `v1:world/world_ticker.gd:1287-1320`.
- **Root-Cause Fix Spec:** Pass `rated_elo` (fallback power) to `duel_is_underdog` and rival-ratio checks; grant `"humbled"` (loser) and `"renowned"` (winner) traits + emit `tick_duel` event on upset; gate `capture_spectator_replay` on observer-watched / player-adjacent fighters so un-watched world duels do not evict watched replays; retry fighter selection (bounded attempts) when `a` has no local `±1` realm opponent (`fighters.len() >= 20`). Net LOC delta: `+35` (`duels.rs` 365 -> ~400).

### RC03-P2-15: `demographics/beasts.rs` Increments `bond_years` on Unhatched/Disloyal Beasts, Never Hatches Eggs, & Ignores `WILD_PLACE_PREFERRED`
- **Raw Findings (1):** `N08:P2-14`
- **v2 Locations:** `v2/crates/sim-world/src/demographics/beasts.rs:375-380` (and S4b wild spawn selection).
- **v1 Oracle Proof:** `v1:character/beast_keeper.gd:1617-1618` (`bond_years` advances only for hatched, loyal `is_natal` beasts); `v1:world/world_ticker_demographics.gd` (`WILD_PLACE_PREFERRED`).
- **Root-Cause Fix Spec:** Stop incrementing `bond_years` inside `if !hatched || loyalty < 20.0` (advance only for hatched, loyal natal beasts); add egg incubation/hatching progression; apply `WILD_PLACE_PREFERRED` habitat weights to S4b wild-beast placement. Net LOC delta: `+35` (`beasts.rs` 421 -> ~456).

### RC03-P2-16: `compact_living_npc_item_clutter` Missing Open-Quest, Active-Arc, World-Ledger, & Player-Provenance Protections
- **Raw Findings (1):** `N08:P2-15` (also covers the `items_clutter.rs` clause of `H08:P2-13`)
- **v2 Locations:** `v2/crates/sim-world/src/pruning/items_clutter.rs:100-263`.
- **v1 Oracle Proof:** `v1:world/world_ticker_pruning.gd:187-190, 817-902`.
- **Root-Cause Fix Spec:** Pre-collect protected `ItemId`s from open `db.quests`, active `w_npc_arcs` (`"arcs"` and `"active"`), open `db.auctions` lots, and `world_ledgers` artifacts; also protect items carrying player provenance keys (`maker_id`, `creator_id`, `crafter_id`, `forger_id`, `origin_holder_id`, `prev_owner_id`, `last_player_owner_id`). Net LOC delta: `+40` (`items_clutter.rs` 297 -> ~337).

### RC03-P2-17: `RatingBgService::build_ephemeral_key` Omits Combat-Affecting Build Fields
- **Raw Findings (1):** `N08:P2-16` (also covers the `build_ephemeral_key` clause of `H08:P2-14`)
- **v2 Locations:** `v2/crates/sim-world/src/rating_bg_compile/service.rs:242-343`.
- **v1 Oracle Proof:** `v1:combat/ranking/rating_bg_compile.gd` (`compile_ephemeral_parts_full`).
- **Root-Cause Fix Spec:** Hash `stage`, technique `(id, level, layer, mastery)`, `linh_can`, `perks`, `skills`, `diagram`, `npc_traits`, `dao_do_masteries`, `side_tree_ranks`, `natal_item_id`/`natal_paused`/`natal_base_seasons`, `slotted_talismans`/`slotted_phu_bao`, equipped item stats/affixes/grade, and sect combat halls into `build_buf`. Net LOC delta: `+45` (`service.rs` ~485).

---

## P3 Root Causes

### RC03-P3-01: Compiler Warnings & Visibility Hygiene (`barter.rs`, `market_ops.rs`, `provinces/mod.rs`, `cave_abode.rs`, `s2_people_helpers.rs`)
- **Raw Findings (4):** `N07:P3-1`, `H07:P3-1`, `H07:P3-3`, `N08:P3-5` (3 merged)
- **v2 Locations:** `economy/barter.rs:125`; `economy/market_ops.rs:23, 28, 30`; `provinces/mod.rs:18`; `provinces/cave_abode.rs:607`; `demographics/s2_people_helpers.rs:8, 21`.
- **Root-Cause Fix Spec:** Delete unused shadowed `let mut v_npc_received = 0i64;` (`barter.rs:125`); remove unused imports (`is_raw_class`, `is_destroyed`, `is_planted_herb`, `kind_of_class` in `market_ops.rs` unless consumed by `RC03-P1-02`; `IdKey` in `provinces/mod.rs:18`); delete stray `let _ = &mut rec;` (`cave_abode.rs:607`); narrow `fmt_u64_buf` and `fmt_i64_buf` (`s2_people_helpers.rs:8, 21`) to private `fn`. Net LOC delta: `-6`.

### RC03-P3-02: `bilingual::split_label` Greedy `find('(')` / `rfind(')')` Mis-Splits Parenthetical English Labels
- **Raw Findings (2):** `N07:P3-2`, `H07:P3-4` (1 duplicate merged)
- **v2 Locations:** `v2/crates/sim-world/src/bilingual.rs:44-57`.
- **Root-Cause Fix Spec:** Require `s.ends_with(')')` and match only the trailing balanced `(...)` group via `rfind('(')` (verifying no inner `'('` before the closing `')'`), preserving earlier parenthetical English text like `"Spirit Vein (High) (Linh mạch cao)"`. Add unit test. Net LOC delta: `+5` (`bilingual.rs` 106 -> ~111).

### RC03-P3-03: `make_bought_item` Sets `market_bought: Some(true)` Unconditionally (v1 Stamps `cong_phap` Only)
- **Raw Findings (1):** `H07:P3-2`
- **v2 Locations:** `v2/crates/sim-world/src/economy/market_ops_quote.rs:223`.
- **v1 Oracle Proof:** `v1:economy/market.gd:1806-1810`.
- **Root-Cause Fix Spec:** Set `market_bought: if t.kind == "cong_phap" { Some(true) } else { None }`. Net LOC delta: `0`.

### RC03-P3-04: `build_gen/preflight.rs` Phantom Companion Check Omits `has_summon_art` & `expand_aliased_tags` Omits `heavy <-> slow`
- **Raw Findings (2):** `N08:P3-1`, `H08:P3-06` (1 duplicate merged)
- **v2 Locations:** `v2/crates/sim-world/src/build_gen/preflight.rs:269-278, 427-435`.
- **v1 Oracle Proof:** `v1:combat/fight/build_preflight_analyzer.gd:136-139, 398`.
- **Root-Cause Fix Spec:** Add `has_summon_art: bool` to `PreflightInput` to suppress false phantom-companion warnings on summon-art builds, and add `heavy <-> slow` tag aliasing (for `cooldown >= 5.0`) in `expand_aliased_tags`. Net LOC delta: `+12` (`preflight.rs` 545 -> ~557).

### RC03-P3-05: `build_gen/generator.rs` `game_data_cache_key` Omits Allocator Config & `focus` Ignores `archetype.tree_focus`
- **Raw Findings (2):** `N08:P3-2`, `H08:P3-05` (1 duplicate merged; `tree_points` clause of `H08:P3-05` resolved in `RC03-P0-09`)
- **v2 Locations:** `v2/crates/sim-world/src/build_gen/generator.rs:29-50, 99`.
- **v1 Oracle Proof:** `v1:build/build_generator.gd:258, 3523-3538` (`_focus_of` uses start node land + `archetype.tree_focus`, fallback `strongest_element`).
- **Root-Cause Fix Spec:** Hash `world_generation.npc_builds` and `dao_do_capabilities` allocator config fields into `game_data_cache_key`; build `focus` from `start_id` + `archetype.tree_focus` (falling back to strongest root element) instead of raw `root` keys. Net LOC delta: `+20` (`generator.rs` ~424).

### RC03-P3-06: `ties/ties_pin.rs` `add_pinned` Missing Alive/Non-Beast & `past_*`/`allow_taboo` Guards; `pin_dao_lu` Dual Full `db.people` Scan
- **Raw Findings (2):** `N08:P3-3`, `H08:P3-02` (1 duplicate merged)
- **v2 Locations:** `v2/crates/sim-world/src/ties/ties_pin.rs:62, 147-184`.
- **v1 Oracle Proof:** `v1:relationships/ties.gd` (`add_pinned` & `pin_dao_lu`).
- **Root-Cause Fix Spec:** Reject missing persons on all pinned kinds and reject `!p.alive || p.is_beast` on `"su_do"` and `"ket_nghia"`; enforce `past_spouses`, `past_su_do`, `past_ket_nghia`, `notable`, and `allow_taboo` on `"su_do"`/`"ket_nghia"`; avoid dual full `db.people` scans in `pin_dao_lu` by querying `db`'s indexed ties/children or single-pass helper. Net LOC delta: `+22` (`ties_pin.rs` ~429).

### RC03-P3-07: `tie_tick.rs::apply_repay` Omits `tie_end` (`"debt_repaid"`) Event
- **Raw Findings (1):** `H08:P3-03`
- **v2 Locations:** `v2/crates/sim-world/src/ties/tie_tick.rs:532`.
- **Root-Cause Fix Spec:** Emit a `tie_end` event (`news: "debt_repaid"`) when `apply_repay` zeroes/clears an active debt. Net LOC delta: `+12` (`tie_tick.rs` ~694).

### RC03-P3-08: LOC Cap Violation — `v2/crates/sim-world/tests/world_econ_prune.rs` Is 817 LOC (`> 780`)
- **Raw Findings (1):** `C03:P3-1` (`sim-world` half; `sim-story/tests/story_engine.rs` [860 LOC] is in `sim-story` lane)
- **v2 Locations:** `v2/crates/sim-world/tests/world_econ_prune.rs` (817 LOC).
- **Root-Cause Fix Spec:** Split into `v2/crates/sim-world/tests/world_econ_prune.rs` (~420 LOC: economy + pruning tests) and `v2/crates/sim-world/tests/world_econ_auction_gp.rs` (~400 LOC: auction + great-project tests), keeping both `<= 780` LOC.

### RC03-P3-09: Auction `fire_season == s_abs` Skip-Season Fragility
- **Raw Findings (1):** `C03:P3-2`
- **v2 Locations:** `v2/crates/sim-world/src/auctions/clearing.rs:171` (compare `clearing.rs:252` using `<=`, v1 `market_auctions_clearing.gd:203` using `==`).
- **Root-Cause Fix Spec:** Change `a.fire_season == s_abs` to `a.fire_season <= s_abs` (matching `auto_resolve_open_auctions` at line 252) so skipped/jumped seasons cannot trap consigned items and fee escrow permanently. Net LOC delta: `0`.

### RC03-P3-10: `split_single_unit` Decrements `orig.qty` Before Validating `ItemId::from_u32`
- **Raw Findings (1):** `C03:P3-4` (`sim-world` slice; sibling sites in `sim-story`/`sim-session` are in their respective lanes)
- **v2 Locations:** `v2/crates/sim-world/src/economy/market_eval.rs:184-199`.
- **Root-Cause Fix Spec:** Allocate and validate `let new_id = ItemId::from_u32(db.alloc_id("items"))?;` BEFORE decrementing `orig.qty` so allocation failure never mutates or destroys stock. Net LOC delta: `0`.

---

## Cross-Crate Handoffs

Items touching `sim-world` contracts where the primary defect or required companion fix lives in another crate (NOT counted as `sim-world` bugs unless they also had a direct `sim-world` defect):

1. **`sim-state` — v1 Save Import Remapping (`H07:P0-4` / companion to `RC03-P0-10`):**
   - `v2/crates/sim-state/src/import_tables.rs:263, 397-410` must migrate v1 `markets.classes[*].{stock -> s, s -> supply_last}` and v1 `provinces.buildings` (`Array` -> canonical `Object`) on import so `sim-world` receives canonical v2 records without data loss.
2. **`sim-session` — Worldgen Historical Tie Schemas (`C03:P0-3`):**
   - `v2/crates/sim-session/src/worldgen_history.rs:586-599` writes flat `feud`, `"to"`/unscaled `debt`, and flat `enmity` (`* 70`) incompatible with `sim-world::ties::ties_ops`. Route worldgen history creation through `sim_world::ties::ties_ops::{set_feud, write_debt, write_soft}` (after `RC03-P1-29`).
3. **`sim-session` — God Mode `op_edit_sect_politics` (`C03:P1-12`):**
   - `v2/crates/sim-session/src/god_mode/ops_world_sects.rs:76-82, 138-147` sends `DiplomacyAction::SendPactEnvoy` on `"feud"` and opens rebellion wars with `goal: "independence"`, whereas `sim-world/src/sects/wars.rs:324, 679` cleanly expects `"rebellion"`. Fix belongs purely in `sim-session`.
4. **`sim-session` — Ticker `war_deaths = 0` & `rt.auction_mult` (`C03:P2-18`):**
   - `v2/crates/sim-session/src/ticker/mod.rs:467, 521` hardcodes `war_deaths = 0` and never refreshes `rt.auction_mult` from `w_storyteller_rules`. Once `RC03-P1-21` exposes `war_deaths: u64` on `S3Outputs`, wire it in `sim-session/src/ticker/mod.rs`.
5. **`sim-session` — Sect Head Challenge / Succession Action Layer (`C03:P3-5` / companion to `RC03-P1-26`):**
   - `v2/crates/sim-session/src/actions/sects.rs:299-415` should delegate eligibility checks to the hardened `sim-world/src/sects/succession.rs` APIs and wire combat duel + cooldown handling on `challenge_head_cmd`.
6. **`sim-session` — `views/world_market.rs:10` (`N07:P0-1` / resolved by `RC03-P0-01`):**
   - Re-exporting `pub use super::market_eval::showcase_buy_price;` in `sim-world/src/economy/pavilion.rs` fixes `sim-session` compilation with zero edits required in `sim-session`.
7. **`sim-story` — Active Arc Schema Alignment (`H08:P1-11` / companion to `RC03-P1-30` & `RC03-P1-31`):**
   - `v2/crates/sim-story/src/agency/arcs.rs:35, 645` stores active arcs under `w_npc_arcs["arcs"]` (vs v1 `w_npc_arcs["active"]`). `sim-world` pruning (`RC03-P1-30`, `RC03-P1-31`, `RC03-P2-16`) will scan BOTH keys so both v2-native and v1-imported saves are protected.
8. **`sim-story` — Test File LOC Split (`C03:P3-1` sibling):**
   - `v2/crates/sim-story/tests/story_engine.rs` (860 LOC) belongs to the `sim-story` lane (`RC03-P3-08` owns `sim-world/tests/world_econ_prune.rs`).

---

## Rejected False Positives

### FP-01: `H07:P1-10` — "`handle_sold_item` hardcodes `player_present = true` (vs v1 `market_auctions_clearing.gd:1609`)"
- **Verdict:** **FALSE POSITIVE** against v1 oracle parity.
- **Disproof:**
  - `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\economy\market_auctions_clearing.gd:1609` is inside the **unsold** lot consignor-return branch (`_deliver_to_player(gd, db, player, place_id, item, true, player_present)`), where v2 `clearing_settle.rs:256, 513` **already** passes `ctx.player_present`.
  - On the **sold** player-winner branch, `v1:market_auctions_clearing.gd:1710` itself hardcodes `true`:
    ```gdscript
    if is_player_winner:
        delivery_s = _deliver_to_player(gd, db, player, place_id, item, false, true)
    ```
    matching `v2:clearing_settle.rs:577` (`deliver_to_player(db, pid, ctx.place_id, iid, true)`) verbatim.
- **Advisory Note (Non-Blocking):** When `RC03-P0-06` makes `auto_resolve_open_auctions` / `cleanup_for_detach` honor an active player lead after the player leaves/detaches, passing `ctx.player_present` on sold delivery is a safe optional enhancement so an absent player's winning item routes to Claim Box instead of direct inventory.

### Documented Sub-Claim Corrections Within Valid Findings (Not Counted as Separate FPs)
- **`N08:P2-12` sub-claim #3 (`co_parent_id` in `s2_intake.rs:258-266`):** `N08` claimed `s2_intake.rs` forgot to increment `child_counts` for `co_parent`, whereas v1 `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\relationships\families.gd:320-322, 742, 770` explicitly excludes `co_parent_id` from primary `children_max` counts (`H08:P2-12` was right; fix removes `s2_intake.rs:76-82`). `N08:P2-12` remains valid via its other 3 confirmed bugs (`RC03-P2-13`).
- **`H08:P1-11` sub-claim #2 (`w_npc_arcs["active"]`):** v1 uses `w_npc_arcs["active"]`, while v2 `sim-story/src/agency/arcs.rs:35, 645` writes `w_npc_arcs["arcs"]`. `RC03-P1-30` fixes `events_auctions.rs` to scan **both** keys.

---

## Complete Raw-to-Root-Cause Traceability Matrix (152 / 152)

| Source | Raw ID | Disposition | Target RC / FP |
|---|---|---|---|
| `R4_N07` | `P0-1` | Primary | `RC03-P0-01` |
| `R4_N07` | `P0-2` | Primary | `RC03-P0-03` |
| `R4_N07` | `P0-3` | Primary | `RC03-P0-04` |
| `R4_N07` | `P0-4` | Primary | `RC03-P0-05` |
| `R4_N07` | `P0-5` | Primary | `RC03-P0-06` |
| `R4_N07` | `P0-6` | Merged | `RC03-P0-06` |
| `R4_N07` | `P0-7` | Primary | `RC03-P0-08` |
| `R4_N07` | `P1-1` | Primary | `RC03-P1-14` |
| `R4_N07` | `P1-2` | Primary | `RC03-P1-02` |
| `R4_N07` | `P1-3` | Primary | `RC03-P1-03` |
| `R4_N07` | `P1-4` | Merged | `RC03-P1-01` |
| `R4_N07` | `P1-5` | Primary | `RC03-P1-04` |
| `R4_N07` | `P1-6` | Primary | `RC03-P1-05` |
| `R4_N07` | `P1-7` | Primary | `RC03-P1-06` |
| `R4_N07` | `P1-8` | Primary | `RC03-P1-07` |
| `R4_N07` | `P1-9` | Primary | `RC03-P1-08` |
| `R4_N07` | `P1-10` | Merged | `RC03-P1-11` |
| `R4_N07` | `P1-11` | Primary | `RC03-P1-10` |
| `R4_N07` | `P1-12` | Primary | `RC03-P1-13` |
| `R4_N07` | `P1-13` | Primary | `RC03-P1-15` |
| `R4_N07` | `P1-14` | Primary | `RC03-P1-16` |
| `R4_N07` | `P1-15` | Primary | `RC03-P1-17` |
| `R4_N07` | `P1-16` | Primary | `RC03-P1-18` |
| `R4_N07` | `P1-17` | Merged | `RC03-P0-08` |
| `R4_N07` | `P1-18` | Primary | `RC03-P1-19` |
| `R4_N07` | `P2-1` | Primary | `RC03-P2-01` |
| `R4_N07` | `P2-2` | Merged | `RC03-P1-08` |
| `R4_N07` | `P2-3` | Primary | `RC03-P2-02` |
| `R4_N07` | `P2-4` | Primary | `RC03-P2-03` |
| `R4_N07` | `P3-1` | Primary | `RC03-P3-01` |
| `R4_N07` | `P3-2` | Primary | `RC03-P3-02` |
| `R4_H07` | `P0-1` | Merged | `RC03-P0-08` |
| `R4_H07` | `P0-2` | Merged | `RC03-P0-08` |
| `R4_H07` | `P0-3` | Primary | `RC03-P0-07` |
| `R4_H07` | `P0-4` | Primary | `RC03-P0-10` |
| `R4_H07` | `P1-1` | Primary | `RC03-P1-01` |
| `R4_H07` | `P1-2` | Merged | `RC03-P1-01` |
| `R4_H07` | `P1-3` | Merged | `RC03-P1-01` |
| `R4_H07` | `P1-4` | Merged | `RC03-P0-04` |
| `R4_H07` | `P1-5` | Merged | `RC03-P0-04` |
| `R4_H07` | `P1-6` | Merged | `RC03-P1-07` |
| `R4_H07` | `P1-7` | Merged | `RC03-P1-08` |
| `R4_H07` | `P1-8` | Merged | `RC03-P1-08` |
| `R4_H07` | `P1-9` | Merged | `RC03-P0-06` |
| `R4_H07` | `P1-10` | **Rejected FP** | `FP-01` |
| `R4_H07` | `P1-11` | Merged | `RC03-P1-10` |
| `R4_H07` | `P1-12` | Primary | `RC03-P1-12` |
| `R4_H07` | `P1-13` | Merged | `RC03-P0-06` |
| `R4_H07` | `P1-14` | Merged | `RC03-P1-11` |
| `R4_H07` | `P1-15` | Merged | `RC03-P0-08` |
| `R4_H07` | `P1-16` | Merged | `RC03-P0-08` |
| `R4_H07` | `P1-17` | Primary | `RC03-P1-09` |
| `R4_H07` | `P2-1` | Merged | `RC03-P1-04` |
| `R4_H07` | `P2-2` | Merged | `RC03-P1-04` |
| `R4_H07` | `P2-3` | Merged | `RC03-P2-01` |
| `R4_H07` | `P2-4` | Merged | `RC03-P1-06` |
| `R4_H07` | `P2-5` | Merged | `RC03-P1-02` |
| `R4_H07` | `P2-6` | Primary | `RC03-P2-04` |
| `R4_H07` | `P2-7` | Merged | `RC03-P1-05` |
| `R4_H07` | `P2-8` | Merged | `RC03-P1-05` |
| `R4_H07` | `P2-9` | Merged | `RC03-P1-05` |
| `R4_H07` | `P2-10` | Merged | `RC03-P1-08` |
| `R4_H07` | `P2-11` | Merged | `RC03-P2-02` |
| `R4_H07` | `P2-12` | Merged | `RC03-P1-13` |
| `R4_H07` | `P2-13` | Merged | `RC03-P1-13` |
| `R4_H07` | `P2-14` | Merged | `RC03-P1-13` |
| `R4_H07` | `P2-15` | Merged | `RC03-P0-08` |
| `R4_H07` | `P3-1` | Merged | `RC03-P3-01` |
| `R4_H07` | `P3-2` | Primary | `RC03-P3-03` |
| `R4_H07` | `P3-3` | Merged | `RC03-P3-01` |
| `R4_H07` | `P3-4` | Merged | `RC03-P3-02` |
| `R4_N08` | `P0-1` | Primary | `RC03-P0-02` |
| `R4_N08` | `P0-2` | Primary | `RC03-P0-09` |
| `R4_N08` | `P1-1` | Merged | `RC03-P0-02` |
| `R4_N08` | `P1-2` | Primary | `RC03-P1-20` |
| `R4_N08` | `P1-3` | Primary | `RC03-P1-22` |
| `R4_N08` | `P1-4` | Primary | `RC03-P1-23` |
| `R4_N08` | `P1-5` | Primary | `RC03-P1-27` |
| `R4_N08` | `P1-6` | Primary | `RC03-P1-28` |
| `R4_N08` | `P1-7` | Primary | `RC03-P1-29` |
| `R4_N08` | `P1-8` | Primary | `RC03-P1-25` |
| `R4_N08` | `P1-9` | Primary | `RC03-P1-30` |
| `R4_N08` | `P1-10` | Primary | `RC03-P1-31` |
| `R4_N08` | `P1-11` | Primary | `RC03-P1-32` |
| `R4_N08` | `P1-12` | Primary | `RC03-P1-34` |
| `R4_N08` | `P1-13` | Primary | `RC03-P1-35` |
| `R4_N08` | `P1-14` | Primary | `RC03-P1-33` |
| `R4_N08` | `P2-1` | Merged | `RC03-P1-24` |
| `R4_N08` | `P2-2` | Primary | `RC03-P2-05` |
| `R4_N08` | `P2-3` | Merged | `RC03-P1-21` |
| `R4_N08` | `P2-4` | Merged | `RC03-P1-26` |
| `R4_N08` | `P2-5` | Merged | `RC03-P1-26` |
| `R4_N08` | `P2-6` | Primary | `RC03-P2-07` |
| `R4_N08` | `P2-7` | Merged | `RC03-P1-29` |
| `R4_N08` | `P2-8` | Primary | `RC03-P2-09` |
| `R4_N08` | `P2-9` | Primary | `RC03-P2-10` |
| `R4_N08` | `P2-10` | Primary | `RC03-P2-11` |
| `R4_N08` | `P2-11` | Primary | `RC03-P2-12` |
| `R4_N08` | `P2-12` | Primary | `RC03-P2-13` |
| `R4_N08` | `P2-13` | Primary | `RC03-P2-14` |
| `R4_N08` | `P2-14` | Primary | `RC03-P2-15` |
| `R4_N08` | `P2-15` | Primary | `RC03-P2-16` |
| `R4_N08` | `P2-16` | Primary | `RC03-P2-17` |
| `R4_N08` | `P3-1` | Primary | `RC03-P3-04` |
| `R4_N08` | `P3-2` | Primary | `RC03-P3-05` |
| `R4_N08` | `P3-3` | Primary | `RC03-P3-06` |
| `R4_N08` | `P3-4` | Merged | `RC03-P2-08` |
| `R4_N08` | `P3-5` | Merged | `RC03-P3-01` |
| `R4_H08` | `P1-01` | Merged | `RC03-P1-20` |
| `R4_H08` | `P1-02` | Merged | `RC03-P1-20` |
| `R4_H08` | `P1-03` | Primary | `RC03-P1-21` |
| `R4_H08` | `P1-04` | Primary | `RC03-P1-24` |
| `R4_H08` | `P1-05` | Merged | `RC03-P1-25` |
| `R4_H08` | `P1-06` | Primary | `RC03-P1-26` |
| `R4_H08` | `P1-07` | Merged | `RC03-P1-29` |
| `R4_H08` | `P1-08` | Merged | `RC03-P1-29` |
| `R4_H08` | `P1-09` | Merged | `RC03-P1-27` |
| `R4_H08` | `P1-10` | Merged | `RC03-P1-29` |
| `R4_H08` | `P1-11` | Merged | `RC03-P1-30` |
| `R4_H08` | `P1-12` | Merged | `RC03-P1-31` |
| `R4_H08` | `P2-01` | Merged | `RC03-P1-22` |
| `R4_H08` | `P2-02` | Merged | `RC03-P1-21` |
| `R4_H08` | `P2-03` | Primary | `RC03-P2-06` |
| `R4_H08` | `P2-04` | Merged | `RC03-P2-06` |
| `R4_H08` | `P2-05` | Merged | `RC03-P2-06` |
| `R4_H08` | `P2-06` | Merged | `RC03-P2-07` |
| `R4_H08` | `P2-07` | Primary | `RC03-P2-08` |
| `R4_H08` | `P2-08` | Merged | `RC03-P1-26` |
| `R4_H08` | `P2-09` | Merged | `RC03-P1-29` |
| `R4_H08` | `P2-10` | Merged | `RC03-P1-28` |
| `R4_H08` | `P2-11` | Merged | `RC03-P2-09` |
| `R4_H08` | `P2-12` | Merged | `RC03-P2-13` |
| `R4_H08` | `P2-13` | Merged | `RC03-P1-30` |
| `R4_H08` | `P2-14` | Merged | `RC03-P1-34` |
| `R4_H08` | `P3-01` | Merged | `RC03-P1-26` |
| `R4_H08` | `P3-02` | Merged | `RC03-P3-06` |
| `R4_H08` | `P3-03` | Primary | `RC03-P3-07` |
| `R4_H08` | `P3-04` | Merged | `RC03-P2-13` |
| `R4_H08` | `P3-05` | Merged | `RC03-P3-05` |
| `R4_H08` | `P3-06` | Merged | `RC03-P3-04` |
| `R4_C03` | `P1-5` | Merged | `RC03-P1-10` |
| `R4_C03` | `P1-6` | Primary | `RC03-P1-11` |
| `R4_C03` | `P1-7` | Merged | `RC03-P0-03` |
| `R4_C03` | `P2-4` | Merged | `RC03-P1-26` |
| `R4_C03` | `P2-19` | Merged | `RC03-P1-26` |
| `R4_C03` | `P3-1` | Primary | `RC03-P3-08` |
| `R4_C03` | `P3-2` | Primary | `RC03-P3-09` |
| `R4_C03` | `P3-4` | Primary | `RC03-P3-10` |
| `R4_C03` | `P3-5` | Merged | `RC03-P1-26` |
| `R4_C03` | `P3-7` | Merged | `RC03-P1-18` |
| `R4_C03` | `P3-10` | Merged | `RC03-P2-02` |
| `R4_H03` | `P0-02` | Merged | `RC03-P0-09` |
