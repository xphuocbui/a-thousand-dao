# Story 004: Treasure Pavilion Desk (*Vạn Bảo Lâu*) — Instant Pawn, Showcase & Regional Vault

> **Epic**: Two-Tier Market, Periodic Auctions & Macro Economy Sinks (`m1-market-economy`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/market.md` (Rules 3, 7, 10 Ch. 2A, Formulas F6, `AC-MK-08c`, `AC-MK-12b`, `AC-MK-14`)
**Requirement**: `TR-sim-001`, `TR-session-001`, `TR-config-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0002: Random Streams`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0011: Save Format & WorldDB Persistence`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`
**ADR Decision Summary**: Implements the two-way *Vạn Bảo Lâu* Pavilion Desk (pool-capped `0.55×` instant Pawn + arbitrage-proof `1.80×` Showcase + FIFO regional vault forwarding) using per-life keyed RNG (`mkt_showcase:%d:%s:%d`), `db.set_owner()` transfers, and `m["pool_start_of_season"]` snapshots strictly after both `WorldBuilder._step_money()` and `WorldEconomy.build()` (plus end of `WorldMoney.season()`).
**ADR Version**: `2026-11-29` (`ADR-0002`, `ADR-0006`, `ADR-0011`, `ADR-0012`)

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Plain `RefCounted` GDScript using `RandomNumberGenerator`, `RngUtils.stable_hash()`, `WorldDB.set_owner()`, and `MoneyLedger`; no post-cutoff APIs.

**Control Manifest Rules (this layer)**:
- Required: Seed yearly Showcase curation with `RngUtils.stable_hash("mkt_showcase:%d:%s:%d" % [game_seed, place_id, year])` (`ADR-0002`); move items strictly via `db.set_owner()` (`ADR-0014`); read `appraisal` and `showcase` weights from frozen `GameData` (`ADR-0012`); expose Pavilion mutations strictly through `GameSession` with `_guard_mutating()` (`ADR-0006`).
- Forbidden: Never auto-spawn `grade >= 3`, unique/named items, or `max_uses` pills on Showcase pedestals; never place outside-territory stolen *chân truyền* manuals on public Showcase pedestals; never mutate commodity `sell_pl`/`S`/`q_sold` on Pawn or Showcase buy.
- Guardrail: Yearly Showcase curation + Pavilion commit `<= 1 ms` per settlement, staying inside `WorldTicker` `S7 <= 8 ms` mean (`ADR-0014`).

---

## Acceptance Criteria

*From GDD `design/gdd/market.md` (Rules 3, 10 Ch. 2A, F6, `AC-MK-08c`, `AC-MK-12b`, `AC-MK-14`), scoped to this story:*

- [x] **AC-1 (Turn-1 `pool_start_of_season`, Seasonal `25%` Pawn Cap, Outside-Territory *Chân Truyền*, & Off-Continent Pawn — `AC-MK-12b`, `AC-MK-08c`):** Every market in a newly built continent world snapshots `m["pool_start_of_season"] > 0` at the end of `WorldEconomy.build()` (strictly after `WorldBuilder._step_money()`) AND at the end of `WorldMoney.season()`. Pawning a non-*Phù Bảo* Tier-2 item (`qty == 1` split, `slip_eff = 1.0`, *Phù Bảo* delegating to F4) caps payout at `min(floor(pool_balance), max(0, pawn_season_cap - m.player.pawn_paid_season), pawn_offer_raw)` where `pawn_season_cap = max(1, floor(0.25 × pool_start_of_season))` (`0` if `< 1.0`), increments `m.player.pawn_paid_season` (resetting to `0` next season), refuses cleanly when remaining cap `< 1`, leaves commodity `sell_pl`/`S`/`q_sold` untouched, and pays `pawn_offer_raw` directly to `c.linh_thach` off-continent. Pawning an outside-territory sect-forbidden `chân truyền` manual pays `max(1, floor(V_appraised × 0.55 × 1.5))` ONLY when `not shelf_origin and not market_bought` (else standard `0.55×`), marks `destroyed_year = year` (never entering Showcase), and arms `sects.md` F16 `-40` standing leak discovery.
- [x] **AC-2 (`1.80×` Appraised Showcase, Keyed Auto-Showcase Curations, & Regional Vault Forwarding — `AC-MK-12b`):** `Market.buy_showcase()` charges `P_showcase = max(1, ceil(V_appraised × 1.80 - 1e-6))` (immune to Tier-1 F1 modifiers), routes `100%` to `"pool:<market_sect>"` via `MoneyLedger` (`gap == 0`), increments `turnover_player`, enforces `AC-TG-45` cargo cap, and stamps `origin_market` (plus `market_bought: true` on `cong_phap`). Player-pawned items (excluding `T2 g <= 1` junk and outside-territory *chân truyền*) transfer via `db.set_owner()` into `"showcase:<place_id>"` if a slot is open (`city`: `0–2`, `great_seat`: `1–4`), or FIFO into `"vault:<dest_place_id>"` (forwarding to the regional primary `great_seat`/`city` from `0`-slot `village`/`town`/`sect_hall`/`minor_seat` or full Showcases), persisting for `showcase_hold_years = 2` years before sweeping to Phase C2 Auctions or marking `destroyed_year = year`. Remaining open Showcase slots populate yearly via `RngUtils.stable_hash("mkt_showcase:%d:%s:%d" % [game_seed, place_id, year])` using `economy.json` `showcase` slot/category weights and spawn `0` `grade >= 3` gear, `0` unique/named items, `0` `max_uses` pills, and `0` `T2 g <= 1` junk across `50` seeds.
- [x] **AC-3 (Village vs. Great-Seat Structural Contrast & Performance Budget — `AC-MK-14`):** Inspecting `GameQuery.market_view` for a Core Formation character on a pinned seed confirms a `village` exposes `<= 4` Tier-1 non-raw items (`max_tier_consumable == 1`, `0` Showcase slots, `0` blueprints/diagrams/patterns/pouches/eggs/broods) while a `great_seat` has `max_tier_consumable == 4`, exposes `>= 1` consumable with `tier >= 2` on the pinned seed (reaching `T4` across `10` seeded refreshes), and exposes `1–4` Showcase Tier-2 curiosities priced at `1.80× V_appraised`. Pavilion curation and commits complete in `<= 1 ms` per settlement, within `S7 <= 8 ms` mean.

---

## Implementation Notes

*Derived from ADR-0002, ADR-0006, ADR-0011, ADR-0012, and `design/gdd/market.md` Rules 10 Ch. 2A & F6:*

- **`pool_start_of_season` Snapshots (`world_economy.gd:114`, `world_money.gd:44`):** Snapshot `m["pool_start_of_season"] = money.balance("pool:" + m.sect_id)` at the end of `WorldEconomy.build()` (after `WorldBuilder._step_money()`) and at the end of `WorldMoney.season()`. Track cumulative seasonal Pawn spend in `m["player"]["pawn_paid_season"]`, which resets automatically when `WorldEconomy` clears `m["player"] = {}` each season.
- **Pavilion Service (`src/gameplay/economy/market_pavilion.gd`):** Implement `pawn_item(gd, db, c, place_id, item_id, year, confirmed_flags)`, `buy_showcase(gd, db, c, place_id, item_id, confirmed)`, `refresh_showcase(gd, db, place_id, year, game_seed)`, and `expire_showcase_and_vault(db, place_id, year)`. Read `pawn_rate = 0.55`, `pawn_season_pool_frac = 0.25`, `showcase_markup = 1.80`, `showcase_hold_years = 2`, slot weights (`city`: `[25, 50, 25]`, `great_seat`: `[15, 35, 35, 15]`), and category weights (`[40, 15, 12, 10, 10, 7, 6]`) from `assets/data/economy.json`.
- **Composite Read-Only View (`src/gameplay/session/game_query.gd`) & Session Actions (`src/gameplay/session/game_session.gd`):** Add `GameSession.pawn_item()` and `GameSession.buy_showcase()` guarded by `_guard_mutating()`. Add `pavilion` block to `GameQuery.market_view(s, place_id)` building `s.sheet()` once per refresh and returning deep copies (`duplicate(true)`) including `Breakdown.to_dict()` payloads.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 005: Direct NPC Barter (`BarterWindow` / `GameQuery.appraise_barter`) and 2-Stage NPC Build-Upgrade Funnel.
- Story 006: Sweeping held vault/showcase items into Phase C2 Periodic Auctions.
- Story 009: `MarketWindow` `Pavilion` tab UI and `Confirm in place` widgets.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/economy/market_pavilion.gd` (new)
- `src/gameplay/economy/world_economy.gd`
- `src/gameplay/economy/world_money.gd`
- `src/gameplay/session/game_session.gd`
- `src/gameplay/session/game_query.gd`
- `assets/data/economy.json`
- `tests/unit/economy/market_pavilion_desk_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: Turn-1 `pool_start_of_season`, `25%` Pawn cap/reset, outside-territory *chân truyền*, and off-continent Pawn
  - Given: A newly built continent world (`WorldBuilder._step_money` + `WorldEconomy.build`), a `great_seat` with `pool_start_of_season = 40,000` (`cap = 10,000`), an unbound Unique `T3 G4` *Phi Kiếm* (`pawn_offer_raw = 25,520`), two outside-territory `sect_owner_id != ""` manuals (one looted, one `shelf_origin: true`), and an off-continent fixture
  - When: Executing `pawn_item` on Turn 1, attempting a second Pawn same season, advancing 1 season, and pawning both forbidden manuals + off-continent item
  - Then: Turn-1 `pool_start_of_season > 0` on every market; first Pawn pays capped `10,000` (`m.player.pawn_paid_season == 10,000`, `0` commodity mutation); second Pawn same season refuses cleanly; after 1 season `pawn_paid_season` resets to `0`; looted outside-territory *chân truyền* pays `0.825×` while `shelf_origin` pays `0.55×`, both set `destroyed_year = year` (absent from Showcase) and arm F16 leak; off-continent pays full `pawn_offer_raw`
  - Edge cases: Stacked `qty = 3` `tay_tuy_dan` splits exactly `qty == 1`; `pool_start_of_season < 1.0` yields `pawn_season_cap == 0` (refused cleanly)

- **AC-2**: `1.80×` Showcase buy, keyed auto-Showcase exclusions, and FIFO regional vault forwarding
  - Given: Pawned Unique `T3 G4` *Phi Kiếm* (`V_appraised = 46,400`), `50` keyed seeds (`mkt_showcase`) at `city` and `great_seat`, a full Showcase, and a `0`-slot `village`
  - When: Running `refresh_showcase`, `pawn_item` at `village` and full `city`, `buy_showcase`, and `expire_showcase_and_vault` after 2 years
  - Then: Pawned *Phi Kiếm* prices at `ceil(1.80 * 46,400) = 83,520`; `buy_showcase` routes `100%` to `"pool:<market_sect>"` (`gap == 0`), increments `turnover_player`, checks cargo cap, and stamps `origin_market` (+ `market_bought` on `cong_phap`); 50 seeded auto-Showcases spawn `0` `grade >= 3`, `0` unique/named, `0` `max_uses` pills, and `0` `T2 g <= 1` junk; `village` Pawn forwards to primary regional `"vault:<dest_id>"`; full Showcase overflows FIFO to `"vault:<place_id>"`; 2-year expiry sets `destroyed_year = year`
  - Edge cases: `T2 g <= 1` pawned junk does not enter Showcase or vault; buying Showcase when cargo full returns `cargo_full` atomically

- **AC-3**: Phase C1 Village vs Great-Seat structural contrast and performance budget
  - Given: Core Formation character on a pinned seed visiting a `village` and a `great_seat` (`0` Auctions enabled)
  - When: Calling `GameQuery.market_view` across both places and 10 yearly refreshes, timing curation and commits
  - Then: `village` has `<= 4` Tier-1 non-raw items, `max_tier_consumable == 1`, `0` Showcase slots, `0` blueprints/diagrams/patterns/pouches/eggs/broods; `great_seat` has `max_tier_consumable == 4`, `>= 1` `tier >= 2` consumable (reaching `T4` across 10 refreshes), and `1–4` Showcase items at `1.80× V_appraised`; curation/commits complete in `<= 1 ms`
  - Edge cases: `GameQuery.market_view` leaves `to_dict()` and `session.rng` bit-identical

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/economy/market_pavilion_desk_test.gd` — must exist and pass

**Status**: [x] Verified PASS (2026-12-01)
- `tests/unit/economy/market_pavilion_desk_test.gd` — 3/3 PASSED, 0 errors, 0 failures, 0 orphans (`reports/report_840/results.xml`)
- `tests/unit/economy/market_tier1_pricing_and_guards_test.gd` — 8/8 PASSED, 0 errors, 0 failures, 0 orphans
- `tests/unit/economy/world_economy_test.gd` — 6/6 PASSED, 0 errors, 0 failures, 0 orphans
- `tests/integration/economy/money_conservation_test.gd` — 1/1 PASSED, 0 errors, 0 failures, 0 orphans
- `tests/integration/economy/market_auctions_save_foundation_test.gd` — 4/4 PASSED, 0 errors, 0 failures, 0 orphans

---

## Dependencies

- Depends on: `production/epics/m1-market-economy/story-003-tier1-pricing-anti-arbitrage-bulk-and-access-guards.md`
- Unlocks: `production/epics/m1-market-economy/story-005-tier2-direct-npc-barter-and-off-thread-appraisal.md`
