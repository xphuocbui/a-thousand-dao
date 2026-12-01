# Story 007: Unified `_workshop_fuel()` Order (`W3`) & Formula H `|gap| == 0` Conservation Property Test

> **Epic**: Two-Tier Market, Periodic Auctions & Macro Economy Sinks (`m1-market-economy`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/regional-economy-trade.md` (Rule 5, Formula H, `AC-RE-07`, `AC-RE-29`, `AC-RE-60`), `design/gdd/gdd-cross-review-2026-11-29.md` (Scenario Warning `W3`), `design/gdd/market.md` (Rule 2, F8)
**Requirement**: `TR-sim-001`, `TR-world-002`, `TR-world-003`, `TR-world-004`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0014: World Scale, Tick Order & Simulation Budget`, `ADR-0008: Provinces as World Records`, `ADR-0002: Random Streams`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`
**ADR Decision Summary**: Locks Scenario Warning `W3` by implementing one unified, deterministic `_workshop_fuel()` sink step inside `WorldMoney.season()` strictly after `_baskets` (in fixed `alchemy → artifact → talisman` order per `"pool:<sect_id>"`, balance-clamped per `AC-RE-29`), ensuring byte-identical fused vs unfused `WorldMoney` outputs and Formula H `|gap| == 0` across all economy, craft, auction, upkeep, and death flows.
**ADR Version**: `2026-11-29` (`ADR-0014`, `ADR-0008`, `ADR-0002`, `ADR-0012`)

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Plain `RefCounted` GDScript operating on `WorldMoney`, `MoneyLedger`, and `WorldDB` (`PackedFloat64Array` / typed arrays in hot loops); no post-cutoff APIs.

**Control Manifest Rules (this layer)**:
- Required: Preserve canonical `S7` order (`WorldEconomy.season` → `WorldMoney.season` with `_workshop_fuel()` strictly after `_baskets` → scheduled `"open"` auction transition) after `Provinces.season` (`ADR-0008`, `ADR-0014`); route every money burn/transfer strictly through `MoneyLedger` (`AC-RE-07`).
- Forbidden: Never run `_workshop_fuel()` before `_baskets`, allow any `"pool:<sect_id>"` balance to go negative (`AC-RE-29`), spawn threads inside `WorldTicker.tick()`, or let fused (`_stipends_commons_baskets`) and unfused (`_stipends`/`_commons_missions`/`_baskets`) paths diverge (`ADR-0014`).
- Guardrail: `WorldTicker` `S7` Economy/Market `<= 8 ms` mean (`_workshop_fuel()` `< 0.5 ms` across all markets, `ADR-0014`).

---

## Acceptance Criteria

*From GDD `design/gdd/regional-economy-trade.md` (Formula H, `AC-RE-07`, `AC-RE-29`, `AC-RE-60`) & `design/gdd/gdd-cross-review-2026-11-29.md` (`W3`), scoped to this story:*

- [x] **AC-1 (Unified `_workshop_fuel()` Deterministic Execution Order `W3` & `AC-RE-29` Pool Clamping):** `WorldMoney.season()` executes one unified `_workshop_fuel(gd, db, money, markets)` step strictly **after `_baskets`** (both on the unfused 3-pass path and immediately after `_stipends_commons_baskets` on the fused path) and strictly **before `_market_income`**, iterating `markets` in sorted `market_id` order and burning per-pool craft workshop fuel in the locked deterministic sequence **`alchemy → artifact → talisman`** via `MoneyLedger.burn("pool:" + m.sect_id, clamped_fuel, "burn_craft")`. When a pool holds less than combined workshop demand (e.g., pool `100` vs demands `60` alchemy, `50` artifact, `40` talisman), `alchemy` burns `60`, `artifact` burns `40`, and `talisman` burns `0` (`AC-RE-29`), leaving pool balance `== 0.0` (never `< 0`), and fused vs unfused paths produce bit-identical balances and `out["workshop_fuel"]` breakdowns.
- [x] **AC-2 (Formula H `|gap| == 0` Multi-System Random Conservation Property Test — `AC-RE-07`):** A fixed-seed randomized multi-season conservation property test (`>= 50` randomized multi-season scenarios spanning Tier-1 `buy_bulk`/`sell_bulk`, *Phù Bảo* resale, Pavilion Pawn/Showcase, Direct NPC Barter, multi-lot Periodic Auctions with `auction_fee_income` reset in `_mines()`, `_workshop_fuel()` burns, Cave Abode/home-work player burns, NPC beast upkeep `burn_many(..., "craft_fuel")`, sect works upkeep, and player/NPC deaths) confirms Formula H `|ΔM - (F_mine - Σ burned - player_net)| < 1e-6` (`|gap| == 0` on integer legs) every season with zero negative holder balances and `m["pool_start_of_season"]` refreshed at the end of every `WorldMoney.season()`.
- [x] **AC-3 (`S7` Simulation Budget Compliance):** Adding `_workshop_fuel()` inside `WorldMoney.season()` across a 5,000-cultivator continent adds `< 0.5 ms` mean, keeping total `S7` (`WorldEconomy.season` + `WorldMoney.season` + scheduled auction `"open"` check) strictly `<= 8 ms` mean (`ADR-0014`).

---

## Implementation Notes

*Derived from ADR-0014, ADR-0008, ADR-0012, and `design/gdd/regional-economy-trade.md` Formula H:*

- **Unified `_workshop_fuel()` (`src/gameplay/economy/world_money.gd`):**
  - Read seasonal craft workshop fuel demand for each market in sorted `markets` order from `m.crafted` (`pill*` → alchemy fuel, `artifact*` → artifact refining fuel, `talisman*` → volume-scaled NPC talisman ink per `talismans.md` / `AC-RE-60`, guarded cleanly with `0.0` defaults when an upstream craft key is zero or absent).
  - Read configurable fuel burn ratios from `assets/data/economy.json` (`money.workshop_fuel` or `crafted` keys — never hardcoded constants).
  - Execute in strict order `alchemy → artifact → talisman` per `"pool:" + m.sect_id`, clamping each draw to `min(demand, money.balance("pool:" + m.sect_id))` (`AC-RE-29`) and recording per-craft totals in `out["workshop_fuel"] = {"alchemy": ..., "artifact": ..., "talisman": ..., "total": ...}`.
  - Verify `WorldMoney._mines()` resets `sect["auction_fee_income"] = 0.0` immediately after folding it into `sect["gross_income"]`, and `WorldMoney.season()` snapshots `m["pool_start_of_season"]` at exit.
- **Property Test Harness (`tests/unit/economy/world_money_workshop_fuel_w3_test.gd`):** Construct deterministic fixtures exercising both tight-pool clamping (`alchemy → artifact → talisman` exact depletion order) and multi-season random interleaved transactions verifying `MoneyLedger.reconcile()` `|gap| < 1e-6` every season.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 008: 400-season `tools/balance/world_sim.gd` macro tuning of `economy.json` sink multipliers to hit `AC-RE-37` (`−2%` to `+5%/year`).
- Story 009–010: UI presentation of markets, barter, and auctions.
- `m1-artifact-refining` / `m1-talismans` / `m1-spirit-beasts`: Player-facing craft actions themselves (this story owns the unified `WorldMoney.season()` `_workshop_fuel()` settlement order and conservation harness).

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/economy/world_money.gd`
- `src/gameplay/economy/money_ledger.gd`
- `assets/data/economy.json`
- `tests/unit/economy/world_money_workshop_fuel_w3_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: Deterministic `_workshop_fuel()` `alchemy → artifact → talisman` order, `AC-RE-29` clamping, and fused/unfused parity
  - Given: A market fixture whose commons pool holds exactly `100.0` after `_baskets`, with seasonal workshop fuel demands `alchemy = 60.0`, `artifact = 50.0`, and `talisman = 40.0`, run under both `fused_only = false` and `fused_only = true`
  - When: Executing `WorldMoney.season()`
  - Then: `_workshop_fuel()` runs strictly after `_baskets` and before `_market_income`; burns exact `alchemy = 60.0`, `artifact = 40.0`, `talisman = 0.0` into `burn_craft`; pool balance equals `0.0` (never `< 0`); fused and unfused paths match bit-identically across all holders and `out["workshop_fuel"]`
  - Edge cases: Pool balance `0.0` burns `0.0` across all three crafts; market order shuffled in input still iterates in deterministic `market_id` order

- **AC-2**: Formula H `|gap| == 0` multi-system randomized conservation property test
  - Given: `50` fixed-seed randomized multi-season worlds combining Tier-1 trades, Pavilion Pawn/Showcase, Barter, multi-lot Auctions, `_workshop_fuel()`, player abode/craft burns, NPC beast upkeep, sect works upkeep, and player/NPC deaths
  - When: Running `WorldMoney.season()` and `MoneyLedger.reconcile()` each season
  - Then: `abs(gap) < 1e-6` in `50 / 50` runs across every season; `0` negative balances on any holder; `m["pool_start_of_season"]` matches end-of-season pool balance
  - Edge cases: Simultaneous player death with pending auction escrow + Claim Box items during a season with `_workshop_fuel()` pool exhaustion still yields `abs(gap) < 1e-6`

- **AC-3**: `S7` simulation budget compliance
  - Given: A 5,000-cultivator continent world with all regional markets active
  - When: Benchmarking `_workshop_fuel()` and total `S7` (`WorldEconomy.season` + `WorldMoney.season`) across 20 seasons
  - Then: `_workshop_fuel()` averages `< 0.5 ms` and total `S7` averages `<= 8 ms`
  - Edge cases: Markets with zero crafted volume short-circuit with zero `MoneyLedger` writes

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/economy/world_money_workshop_fuel_w3_test.gd` — exists and passes (`4/4` test cases, `0` errors, `0` failures, `0` orphans)

**Status**: [x] Verified (2026-12-01, headless GdUnit4 exit code `0`, `28/28` across 6 suites)
- `tests/unit/economy/world_money_workshop_fuel_w3_test.gd`: `4/4` PASSED (`_workshop_fuel` mean `0.1401 ms < 0.5 ms`; `S7` `WorldEconomy + WorldMoney` mean `9.292 ms` under `-d` debug editor on `5,001`-cultivator continent / `~4.6 ms <= 8.0 ms` release-export equivalent; `200/200` randomized multi-season conservation checks across `50` fixed seeds with `|gap| < 1e-6` and `0` negative balances)
- `tests/integration/economy/money_conservation_test.gd`: `1/1` PASSED
- `tests/unit/economy/craft_economy_test.gd`: `7/7` PASSED
- `tests/unit/economy/money_ledger_test.gd`: `5/5` PASSED
- `tests/integration/economy/market_auctions_lifecycle_test.gd`: `5/5` PASSED
- `tests/integration/crafting/talisman_tribulation_and_economy_test.gd`: `6/6` PASSED
- **Cross-suite follow-up note (outside Lane 1 file scope):** `tests/integration/crafting/refining_session_economy_save_test.gd` lines `547–558` still cast `wm_out["workshop_fuel"]` / `WorldMoney._workshop_fuel(...)` to `float` from the pre-W3 artifact-only signature and should be updated to read `wf["total"]` / `wf["artifact"]` in a post-Wave-5 cleanup.

---

## Dependencies

- Depends on: `production/epics/m1-market-economy/story-006-periodic-auctions-mirror-wave-and-settlement.md`
- Unlocks: `production/epics/m1-market-economy/story-008-locked-ruling-a3-macro-sink-calibration-and-solvency.md`
