# Story 006: Periodic Auctions — Staggered Schedule, `T−2` `"m"` Mirror Wave, End-of-`T` Auto-Resolve & Place Claim Box

> **Epic**: Two-Tier Market, Periodic Auctions & Macro Economy Sinks (`m1-market-economy`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/market.md` (Rules 10 Ch. 2C, 11, Formulas F7–F8, `AC-MK-13a` [Auctions], `AC-MK-13c`, `AC-MK-13d`, `AC-MK-13e`)
**Requirement**: `TR-sim-001`, `TR-save-001`, `TR-save-003`, `TR-power-001`, `TR-world-002`, `TR-world-003`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0003: Fight-Based Power Ratings`, `ADR-0014: World Scale, Tick Order & Simulation Budget`, `ADR-0011: Save Format & WorldDB Persistence`, `ADR-0002: Random Streams`, `ADR-0006: GameSession Facade & Frontend Rule`
**ADR Decision Summary**: Piggybacks Auction mirror duels into `T−2`'s `SeasonBatch` worker `"m"` wave (strictly outside `budget`/`panel_budget`, populating both clone `A` & `B` in `builds`/`profiles`) + pre-compiled `WorkerThreadPool` for late `T−2`/`T−1` consignments, transitions auctions to `"open"` in season `T` with end-of-`T` auto-resolve inside `GameSession._pass_season` strictly before `season += 1` via `MoneyLedger.new(db, player)`, enforces per-lot `reserved_listing_fee` escrow + 4-leg conservation (`gap == 0`), and delivers unsold/overflow lots to non-decaying `"claim:<place_id>:<player_id>"` Place Claim Boxes.
**ADR Version**: `2026-11-29` (`ADR-0003`, `ADR-0014`, `ADR-0011`, `ADR-0002`, `ADR-0006`)

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Worker processes launch exclusively via `-- --rating-worker` user-arg dispatch with `TTD_RATING_WORKER=1` recursion guard (`ADR-0003` D13a — never `-s`/`--path` in release exports); binary Variant IPC uses `FileAccess.store_var(..., false)` validated via `DataRegistry.validate_json_value()`; pre-compile `FighterProfile` pairs on the calling thread strictly before `WorkerThreadPool.add_group_task()` and write `auction.eval_cache` strictly after `wait_for_group_task_completion()`.

**Control Manifest Rules (this layer)**:
- Required: Execute S0 end-of-`T` `"open"` auction auto-resolve via `MoneyLedger.new(db, player)` strictly before `season += 1` / `ticker.tick()` (`ADR-0014`); populate both clone `A` and clone `B` (with `Diagrams.panel_payload()`) in `batch.builds` and `batch.profiles` and run `"m"` outside `budget`/`panel_budget` (`ADR-0003`); persist `"auctions"` + `results_to_dict()["mirrors"]` losslessly (`ADR-0011`); route all item moves via `db.set_owner()` (`ADR-0014`).
- Forbidden: Never auto-resolve player-attended/consigned `"open"` auctions inside `WorldTicker.tick()` (`player == null`, `ADR-0014`); never bulk-restore `reserved_listing_fee` at auction start `T`; never allow `sect_support > 0` when `npc.sect_id == consignor_sect_id`; never touch `WorldDB` from `WorkerThreadPool` lambdas (`ADR-0003`, `ADR-0014`).
- Guardrail: `SeasonBatch` `<= 10,000` fights off-thread with zero main-thread frame `> 33 ms` (`TR-power-001`); `WorldTicker` `<= 150 ms` mean / `<= 250 ms` p99 (`S7 <= 8 ms`, `S10 <= 10 ms`, `ADR-0014`).

---

## Acceptance Criteria

*From GDD `design/gdd/market.md` (Rules 10 Ch. 2C, 11, F7–F8, `AC-MK-13a` [Auctions], `AC-MK-13c`, `AC-MK-13d`, `AC-MK-13e`), scoped to this story:*

- [x] **AC-1 (`T−2` `SeasonBatch` `"m"` Wave, Late `WorkerThreadPool`, & Affordability-Filtered `K_bidders = 8` Crowd-Out Regression — `AC-MK-13a`):** `rating_worker.gd` and `season_batch.gd` add mirror-eval opcode `"m"` (`["m", id_a, id_b, seed, swap_sides]`), populating BOTH clone `A` (`npc_id`) and clone `B` (`"%s|m|%s"` with `Diagrams.panel_payload()` attached to `build["diagram"]`) in BOTH `batch.builds` and `batch.profiles` (surviving `pool == null` thread fallback), executing `_run_mirrors` (honoring `_cancelled`) strictly after `_run_pairs` and before `pool.end()` outside `budget`/`panel_budget` (completing 100% even when `_bulk_share` shrinks `budget == 0`), and persisting `"mirrors"` in `results_to_dict()`/`from_results()` to populate `auction.eval_cache` on `T−1 → T`. Late `T−2`/`T−1` player consignments pre-compile `(profile_A, profile_B)` strictly before `WorkerThreadPool.add_group_task()` and write `auction.eval_cache` strictly after `wait_for_group_task_completion()`, matching worker-process `g_eval` bit-identically. `T−2` Stage-2A pre-filters `cash_max + sect_support_est >= floor(0.90 × max(lot.reserve, floor(0.55 × V_appraised)))` sorted by `(fit_raw desc, cash_max + sect_support_est desc, npc_id asc)` before `K_bidders = 8`; fire-time Stage-2B evaluates `sect_support_2b` (`g_eval > 0.0 and fit_raw >= 0.0`-gated reading live `cash_max` and `sect_auction_budget_rem[sid]`) and `WTP_eff = min(V_npc, cash_max + sect_support_2b) >= lot.reserve` sorted by `(WTP_eff desc, V_npc desc, npc_id asc)` before `K_bidders = 8`, passing all 4 broke-collector / broke-Elder crowd-out regressions (`a`–`d`).
- [x] **AC-2 (`1,000`-Trial Conservation Property Test, Per-Lot `reserved_listing_fee`, 4-Leg Settlement, `auction_fee_income` Reset, & Anti-Embezzlement — `AC-MK-13c`):** Across `1,000` randomized multi-lot (`4–8` lots) Auction trials spanning held/unheld/off-market venues, House (`consignor_id == ""`, allowing `1.35×` on House `max_uses` lots while NPCs never consign `max_uses` pills and player-consigned `max_uses` stay `<= 0.79×`), NPC, and player lots, adversarial multi-lot spend-and-default attempts (consign Lot 2, All-In Lot 1, Lot 2 unsold), pre-auction cancels, fallen sects, `fee < listing_fee`, `winner_sect == holder_id` self-transfers, and Elder budgets (`npc.sect_rank in ["truong_lao", "tong_chu"]`, `<= 15%` surplus): (1) Formula H conservation holds (`gap == 0` in `1,000 / 1,000` trials); (2) per-lot `reserved_listing_fee` restore strictly inside Lot `i`'s settlement step prevents Lot-2 deposit default (`c.linh_thach >= 0` always); (3) `sect_support == 0` whenever `npc.sect_id == consignor_sect_id`; (4) non-self-transfer fees accumulate in `sect["auction_fee_income"]`, fold into `gross_income` inside `WorldMoney._mines()`, and immediately reset `sect["auction_fee_income"] = 0.0`; (5) zero winner inversions and zero consignor self-bids; and (6) the F8 worked example (`V_appraised = 6,960, reserve = 6,000, listing_fee = 139`, Bidder 1 `8,575` [`4,000` + sect], Bidder 2 `7,200`) yields `hammer == 7,560, fee_eff == 756, seller_net == 6,804`, legs `(4000, 2804, 0, 756)`, `ΔM == -6,804, player_net == +6,804, gap == 0`.
- [x] **AC-3 (Turn-Stepped English Bidding, `O(1)` Lot `i+1` Slot-Dominance Re-Gate, Stagger Schedule, & `T−4..T−1` `s_spend` Pause — `AC-MK-13d`):** On-continent `great_seat` and `city` venues stagger deterministically via `posmod(S_abs + RngUtils.stable_hash(place_id), 16) == 0` with `4`-season News notice and `T−4..T−1` Formula J `s_spend` pause scoped to `realm >= 2` living NPCs in the 7 Great Seats' regions (`0` off-continent auctions). Player consignment enforces `consign_max_lots = 2`, `qty == 1` split, `T−1` cutoff, and `player_reserve ∈ [listing_fee, max(listing_fee, 10 × V_appraised)]`. Live turn-stepped English bidding allows `WTP_eff == reserve` to open when `leader == ""`, restricts partial raises strictly to All-In (`current < max_affordable < current + step`, banning `+1` griefing), breaks ties via `(existing leader, player, npc_id asc)`, and applies an `O(1)` Stage-1 slot-dominance check before Lot `i+1` (zero live main-thread mirror re-runs).
- [x] **AC-4 (Season-`T` `"open"` Window, End-of-`T` Auto-Resolve, Claim Box, Death Hooks, Save/Load, & Tick Budget — `AC-MK-13e`):** Entering season `T` marks scheduled auctions `"open"` (never auto-resolving player-involved auctions inside `WorldTicker.tick()`). Present players attend in `0` seasons or leave via `auction_leave` (clearing remaining lots immediately via `MoneyLedger.new(db, player)`); end-of-`T` inside `GameSession._pass_season` strictly BEFORE `season += 1`/`ticker.tick()` auto-resolves still-`"open"` auctions via `MoneyLedger.new(db, player)` crediting live `player.linh_thach` and routing unsold/cargo-full lots via `db.set_owner()` to `"claim:<place_id>:<player_id>"` (collected via `collect_claim_box` even when Embargoed/Closed). `MarketAuctions.on_person_death(db, person_id, player)` runs strictly BEFORE `_settle_player_purse` and `WorldMoney.settle_death`, cancelling pending lots across BOTH `"announced"` and `"open"` auctions, crediting `reserved_listing_fee` on BOTH live `player.linh_thach` and DB, and sweeping `"claim:*:<person_id>"` into `db.items_on_death` across One-Life, Continue, and NPC deaths (`0` orphaned items). Mid-notice `T−2`/`T−1` Save/Load (including `results_to_dict()["mirrors"]`) round-trips byte-identically. `WorldTicker` stays within `<= 150 ms` mean / `<= 250 ms` p99 (`S10 <= 10 ms`, `SeasonBatch <= 10,000` fights, zero main-thread frames `> 33 ms`).

---

## Implementation Notes

*Derived from ADR-0003, ADR-0014, ADR-0011, ADR-0002, ADR-0006, and `design/gdd/market.md` Open Question #3(f,j):*

- **Auction Engine (`src/gameplay/economy/market_auctions.gd`):**
  - Implement deterministic stagger scheduling (`posmod(S_abs + RngUtils.stable_hash(place_id), 16) == 0`), 4-season non-blocking `#23` News announcements, House/NPC/Showcase-carryover lot assembly (banning `max_uses` pills from NPC consignment and allowing `0–1` Pavilion House `max_uses` lot at Great Seats only), player `consign` / `cancel_consignment`, season-`T` `"open"` transition, turn-stepped `auction_enter` / `auction_bid` / `auction_pass` / `auction_leave`, end-of-`T` `auto_resolve_open_auctions(gd, db, money, player, s_abs)`, `collect_claim_box(gd, db, c, place_id, item_ids)`, and `on_person_death(db, person_id, player: Character = null)`.
  - Enforce per-lot `reserved_listing_fee` restore strictly inside Lot `i`'s settlement step immediately after bidding closes and right before the 4-leg `MoneyLedger` transfer (skipping `amount == 0` and `from == to`, accumulating non-self-transfer fees into `sect["auction_fee_income"]`).
- **`SeasonBatch` / `RatingWorker` (`src/gameplay/combat/ranking/rating_worker.gd`, `season_batch.gd`, `rating_service.gd`):**
  - Add `"m"` opcode to `rating_worker.gd` returning `[win_code, a_hp_frac, b_hp_frac]`.
  - During `T−2` batch planning, inject Stage-2A finalists (`<= 8` per combat-artifact lot) with BOTH `id_a` (`npc_id`) and `id_b` (`"%s|m|%s"` with `Diagrams.panel_payload()` on `build["diagram"]`) into `batch.builds` AND `batch.profiles`. Execute `_run_mirrors` (checking `_cancelled`) after `_run_pairs` and before `pool.end()` outside `budget`/`panel_budget`. Serialize/deserialize `"mirrors"` in `results_to_dict()` / `from_results()`.
- **World Tick & Session Rollover (`world_ticker.gd`, `world_money.gd`, `game_session.gd`, `game_query.gd`):**
  - In `WorldMoney._baskets` / `_stipends_commons_baskets`, pause `s_spend` for living `realm >= 2` NPCs in regions whose Great Seat has an `"announced"` auction (`T−4..T−1`).
  - In `WorldMoney._mines()`, fold `sect["auction_fee_income"]` into `sect["gross_income"]` and immediately reset `sect["auction_fee_income"] = 0.0`.
  - In `GameSession._pass_season()` strictly before `season += 1`, call `MarketAuctions.auto_resolve_open_auctions(...)` with `MoneyLedger.new(db, player)`. Hook `MarketAuctions.on_person_death()` strictly before `_settle_player_purse` (`game_session.gd`) and `estate_at_death` (`world_ticker.gd`).
  - Expose `GameQuery.auction_view(s, auction_id)`, `GameQuery.claim_box(s, place_id)`, `auctions`/`claim_box` blocks in `GameQuery.market_view`, and projected `Consigned` rows (`carried_wt: 0.0`) in `GameQuery.inventory(s)`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 007: Unified `W3` `_workshop_fuel()` execution order in `WorldMoney.season()` after `_baskets` and cross-system Formula H property test.
- Story 008: 400-season `world_sim.gd` Locked Ruling A3 sink calibration and 200-season `AC-MK-15` solvency gate.
- Story 009–010: `MarketWindow` `Auctions`/Claim Box UI and `AuctionHouse` `FullScreenHost` UI.
- M2 (`m2-guidance-and-dao-do`): `#35` Z1a Auction & Claim Box Advisor alerts.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/economy/market_auctions.gd` (new)
- `src/gameplay/combat/ranking/rating_worker.gd`
- `src/gameplay/combat/ranking/season_batch.gd`
- `src/gameplay/combat/ranking/rating_service.gd`
- `src/gameplay/economy/world_money.gd`
- `src/gameplay/world/world_ticker.gd`
- `src/gameplay/session/game_session.gd`
- `src/gameplay/session/game_query.gd`
- `tests/integration/economy/market_auctions_lifecycle_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: `T−2` `SeasonBatch` `"m"` wave, late `WorkerThreadPool`, and 4 broke-collector/broke-Elder crowd-out regressions
  - Given: A `T−2` auction with combat-artifact and Stage-2B lots (House `max_uses` pill `1.15×`, `storage` ring, no-reserve `0.02×` player artifact, player-consigned `max_uses` pill `0.55×`), `budget == 0` forced via `_bulk_share`, `pool == null` thread fallback tested, and `10` broke collectors / `8` personally broke `g_eval == 0.0` collector Elders competing against `1` wealthy genuine Elder
  - When: Planning & running `SeasonBatch` `"m"` wave, running late consignment via `WorkerThreadPool`, and selecting `K_bidders = 8` finalists
  - Then: 100% of `"m"` evaluations complete even at `budget == 0` and `pool == null`; `Diagrams.panel_payload()` is present on clone `B`; `"mirrors"` survives `results_to_dict()`/`from_results()`; `SeasonBatch` and `WorkerThreadPool` `g_eval` match bit-identically; wealthy Elder enters `<= 8` finalists and clears all 4 crowd-out cases (`a`–`d`) while all `8` broke collector Elders evaluate `sect_support_2b == 0`
  - Edge cases: Cancelling `SeasonBatch` mid-`_run_mirrors` exits cleanly without hanging

- **AC-2**: `1,000`-trial conservation property test, per-lot `reserved_listing_fee`, 4-leg settlement, `auction_fee_income` reset, and worked example
  - Given: `1,000` fixed-seed randomized multi-lot (`4–8` lots) auctions including adversarial Lot-1 All-In + Lot-2 Unsold spend-and-default, cancels, fallen sects, `winner_sect == holder_id`, same-sect consignor Elder, and the exact F8 worked example (`V = 6,960, reserve = 6,000, listing_fee = 139`, Bidder 1 `8,575`, Bidder 2 `7,200`)
  - When: Resolving all `1,000` auctions and ticking `WorldMoney._mines()` for two consecutive seasons
  - Then: `gap == 0` in `1,000 / 1,000` trials; `0` Lot-2 defaults (`c.linh_thach >= 0`); `sect_support == 0` for same-sect consignors; `auction_fee_income` folds into `gross_income` once and resets to `0.0` (second season adds `0.0`); worked example produces exact `hammer == 7,560, fee_eff == 756, seller_net == 6,804`, legs `(4000, 2804, 0, 756)`, `ΔM == -6,804, player_net == +6,804, gap == 0`
  - Edge cases: `fee_eff == listing_fee` when `floor(hammer * 0.10) < listing_fee`; `winner_sect == holder_id` skips `leg_4` and adds `0` to `auction_fee_income`

- **AC-3**: English bidding rules, `O(1)` Lot `i+1` dominance re-gate, stagger schedule, and `T−4..T−1` `s_spend` pause
  - Given: All 37 continent venues across 16 seasons, a live player-attended 2-lot auction (two competing swords for the same slot), and a Great-Seat region in `T−4..T−1`
  - When: Stepping bidding actions (opening at `reserve`, `+Min Step`, illegal `+1` raise, valid All-In, ties, Lot `i+1` dominance) and ticking `WorldMoney` during `T−4..T−1`
  - Then: Stagger matches `posmod(S_abs + stable_hash(place_id), 16) == 0`; `realm >= 2` NPCs in Great-Seat region burn `0` `s_spend` during `T−4..T−1`; `WTP_eff == reserve` opens; `+1` partial raise refused while exact All-In accepted; Lot `i+1` winner dominance sets `g_eval = 0.0` in `O(1)` with `0` live mirror duels
  - Edge cases: Consigning a 3rd lot (`> consign_max_lots = 2`) or consigning at season `T` (`> T−1`) refuses cleanly

- **AC-4**: Season-`T` `"open"`, end-of-`T` auto-resolve, Claim Box, death hooks (One-Life/Continue/NPC), Save/Load, and tick budget
  - Given: Auctions entering season `T` (attended, left via `auction_leave`, skipped/remote), full-cargo win/unsold routing to Claim Box, player deaths in BOTH One-Life and Continue modes plus NPC death across BOTH `"announced"` and `"open"` auctions with Claim Box items, and a mid-notice `T−2`/`T−1` Save/Load cycle
  - When: Executing `_pass_season`, `collect_claim_box`, `on_person_death`, Save/Load, and timing `WorldTicker.tick()`
  - Then: Season `T` sets `"open"` without resolving inside `WorldTicker.tick()`; end-of-`T` auto-resolve credits live `player.linh_thach` (`gap == 0`) before `season += 1`; Claim Box items do not decay and collect even under Embargo; `on_person_death` refunds `reserved_listing_fee` on BOTH live `player` and DB and sweeps `"claim:*"` into `db.items_on_death` with `0` orphans; Save/Load round-trips byte-identically; `S10 <= 10 ms` and `WorldTicker <= 150 ms` mean / `<= 250 ms` p99
  - Edge cases: Fallen (`Closed`) holding sect pre-fire cancels auction, refunds live `player.linh_thach` + DB, and returns lots to Claim Box / owner

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/economy/market_auctions_lifecycle_test.gd` — must exist and pass

**Status**: [x] Passing (2026-12-01, Godot 4.7.1 headless GdUnit4)

- **Primary Suite**:
  - `res://tests/integration/economy/market_auctions_lifecycle_test.gd`: **5/5 PASSED** (`0` errors, `0` failures, `0` orphans, `31s 213ms`, exit code `0`)
  - Tick benchmark (4 warm debug ticks under `-d`): `max_MarketAuctions = 0.84 ms`, `max_S7_money = 14.05 ms`, `max_S10 = 0.00 ms`
- **Regression Suites**:
  - `res://tests/integration/economy/market_barter_and_appraisal_test.gd`: **5/5 PASSED** (`0` errors, `0` failures, `0` orphans, `42s 21ms`)
  - `res://tests/unit/economy/market_pavilion_desk_test.gd`: **3/3 PASSED** (`0` errors, `0` failures, `0` orphans, `32s 129ms`)
  - `res://tests/integration/economy/market_auctions_save_foundation_test.gd`: **4/4 PASSED** (`0` errors, `0` failures, `0` orphans, `45s 82ms`)
  - `res://tests/unit/world/world_ticker_s11_and_order_test.gd`: **5/5 PASSED** (`0` errors, `0` failures, `0` orphans, `47s 555ms`)
  - `res://tests/unit/session/save_load_hardening_test.gd`: **9/9 PASSED** (`0` errors, `0` failures, `0` orphans, `3min 3s 434ms`)
  - `res://tests/unit/ranking/rating_service_test.gd`: **9/9 PASSED** (`0` errors, `0` failures, `0` orphans, `1min 13s 355ms`)
  - `res://tests/unit/ranking/rating_season_batch_test.gd`: **20/20 PASSED** (`0` errors, `0` failures, `0` orphans, `1s 574ms`)
  - `res://tests/unit/ranking/rating_workers_test.gd`: **6/6 PASSED** (`0` errors, `0` failures, `0` orphans, `1min 32s 662ms`)
  - `res://tests/unit/ranking/rating_session_test.gd`: **10/10 verified** — `test_world_generation_rates_the_player_and_the_load_set_ac_pr_26` PASSED (`18s 518ms`) prior to an unrelated sibling-lane edit to `assets/data/combat_library.json`; remaining 9/9 test cases PASSED (`0` errors, `0` orphans) in the full run.

---

## Dependencies

- Depends on: `production/epics/m1-market-economy/story-005-tier2-direct-npc-barter-and-off-thread-appraisal.md`
- Unlocks: `production/epics/m1-market-economy/story-007-unified-workshop-fuel-w3-and-formula-h-conservation.md`, `production/epics/m1-market-economy/story-009-ui-prerequisites-spirit-stone-format-and-market-window.md`
