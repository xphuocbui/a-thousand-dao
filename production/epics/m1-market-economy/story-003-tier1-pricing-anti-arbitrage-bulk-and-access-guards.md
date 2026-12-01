# Story 003: Tier-1 Pricing, Anti-Arbitrage Bounds, Bulk Slippage, *Phù Bảo* Resale & Access Guards

> **Epic**: Two-Tier Market, Periodic Auctions & Macro Economy Sinks (`m1-market-economy`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/market.md` (Rules 3, 6–8, Formulas F1–F2, F4, `AC-MK-03`, `AC-MK-04`, `AC-MK-07a`, `AC-MK-07b`, `AC-MK-08a`, `AC-MK-08b`, `AC-MK-08c`, `AC-MK-09a`, `AC-MK-09b`, `AC-MK-10b`)
**Requirement**: `TR-sim-001`, `TR-session-001`, `TR-modifiers-001`, `TR-stats-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0002: Random Streams`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`
**ADR Decision Summary**: Reads `#40` `buy_price_pct`/`sell_price_pct` and `mi_luc` through ephemeral `StatSheet.build()`, enforces universal by-construction Tier-1 anti-arbitrage bounds across stalls and `#30` `_exec_trade` haggling, exposes structured `Breakdown` steps for every price, and guards all mutating 0-season market actions behind `_guard_mutating()`.
**ADR Version**: `2026-11-29` (`ADR-0013`, `ADR-0006`, `ADR-0002`, `ADR-0012`)

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Pure `RefCounted` GDScript using `Breakdown`, `StatSheet`, `MoneyLedger`, and `GameSession`; no post-cutoff APIs. Ensure explicit `return` on any typed-return overrides (Godot 4.7) and verify `StatSheet` is built fresh per transaction/refresh (never cached across turns).

**Control Manifest Rules (this layer)**:
- Required: Read `buy_price_pct`/`sell_price_pct`/`mi_luc` exclusively via ephemeral `StatSheet.build()` and return structured `Breakdown` with zero silent multipliers (`ADR-0013`); keep `GameSession` mutations off-thread behind `_guard_mutating()` (`ADR-0006`); read F1 bounds and slippage elasticities from frozen `GameData` (`ADR-0012`).
- Forbidden: Never cache a mutable `StatSheet` on `Character` (`ADR-0013`); never read another system's records outside `StatSheet` for modifier totals (`ADR-0013`); never bypass Look-only lock with `_guard(false)` on mutating market commits (`ADR-0006`).
- Guardrail: `StatSheet.build()` `< 0.5 ms` (`ADR-0013`); single `buy_bulk` / `sell_bulk` / collector commit `<= 1 ms` with zero per-frame allocations.

---

## Acceptance Criteria

*From GDD `design/gdd/market.md` (Rules 3, 6–8, F1–F2, F4, `AC-MK-03`, `AC-MK-04`, `AC-MK-07a/b`, `AC-MK-08a/b/c`, `AC-MK-09a/b`, `AC-MK-10b`), scoped to this story:*

- [x] **AC-1 (F1 Universal Anti-Arbitrage Bounds, Live `st`, & `#30` `_exec_trade` Haggle Clamp — `AC-MK-07a`, `AC-MK-07b`):** `EconomyRules.buy_price_raw()`/`sell_price_raw()` and `Market` apply asymptotic `m_buy`/`m_sell` (`buy_price_pct`, `sell_price_pct`), clamped `ch ∈ [-0.20, +0.20]` (both on- and off-continent), and live sect standing `st` from `WorldDB` `"standing"` (`place.holder` if active sect else `m.sect_id`; public markets do NOT refuse `st <= -30`), clamped universally to `f_buy_mod >= 0.56` (`min_buy = 0.84`) and `f_sell_mod <= 1.32` (`max_sell = 0.792`, printing `"Capped at 0.792× max retail ratio"` in `Breakdown` when saturated) before one single `ceil`/`floor`. Across a `100,000`-case seeded random property test spanning independent buy/sell states, all 7 settlement kinds, and `V ∈ [1..50,000]`, `P_sell <= P_buy` holds in `100,000 / 100,000` cases (`P_sell < P_buy` whenever `P_buy >= 2`), raising `b_pct > 0` never raises `P_sell`, raw goods remain immune to charm/standing/F1, and `linh_thach_khoang` stays fixed `9` buy / `7` sell everywhere (`AC-TG-01b`). In `InteractionService._exec_trade` with `haggled == true`, on-continent raw goods and `linh_thach_khoang` skip `haggle_prices`, while Tier-1 finished goods clamp strictly inside `[0.84×, 0.792×]` across `10,000` random states, enforcing `AC-TG-45` cargo cap and preserving `origin_market`.
- [x] **AC-2 (`buy_bulk`, Iterative `sell_bulk`, Crafted Slippage, `"artifact1"` Guard, & `AC-TG-26` Cap — `AC-MK-03`, `AC-MK-09a`, `AC-MK-09b`):** `Market.buy_bulk(item_id, qty)` settles `qty × P_buy` in one `MoneyLedger` transfer (`gap == 0`, pre-validating `to` before debiting `from` in `MoneyLedger.transfer`), updates `turnover_player` and `m.player.bought_g[cid][good]`, tags `origin_market` (plus `shelf_origin: true` on Tier-1 manuals/blueprints/diagrams/patterns and `market_bought: true` on `cong_phap`), merges via 8-key `add_or_merge`, and passes the post-merge `bought_id` to `GameSession._codex_note_item()`. `Market.sell_bulk(item_id, qty)` computes exact iterative Formula G slippage (`unit_price == 1` early exit) for both raw (`d_r`) and crafted (`max(d, d_min) * share`, `AC-TG-46`) classes with a missing-key guard (`not m.crafted.has(ctx.k)` → `slip = 1.0`, fixing `"artifact1"`), matches `k` sequential single sells identically (`5× tinh_thiet → 60 LT`; `3× hoang_long_dan → 133 LT`), refuses `k < 1` or `k > stack.qty`, refuses raw and `qty > 1` bulk sales atomically on pool shortfall, and on `qty == 1` ordinary crafted sales (`pool_balance = 3,000 < 5,000`) pays capped `3,000` after `Confirm in place` while booking full `V` to `P_eff` and `sold_at`.
- [x] **AC-3 (3-Branch *Phù Bảo* Collector Resale & Uniform Outbound / Natal Guards — `AC-MK-04`, `AC-MK-08a`, `AC-MK-08b`):** `Market.sell_phu_bao_collector()` implements exact verbatim `talismans.md` F5 3-branch payouts (Branch 1 off-continent `2,520`; Branch 2 on-continent marketless refused; Branch 3 on-continent market `min(floor(pool_balance), max(1, floor(value_of * 0.60 * slip_read_only(q_sold, 0, Dp_talisman4))))` with `slip_eff = 1.0` fallback if `"talisman4"` absent, `Confirm in place` on shortfall, and `0` mutation to `(talisman, 4)` `sell_pl`/`S`/`q_sold`). Across ALL outbound channels (`sell`, `sell_bulk`, `sell_phu_bao_collector`, `pawn`, `barter`, `consign`, `_exec_trade`), items flagged `bound`, `reserved`, `consigned`, `equipped`, `planted`, `charges == 0` *Phù Bảo*, living beasts/colonies, or public trades at `place.market == false` refuse atomically with `0` stones paid; selling/pawning/bartering/consigning an unbound Natal Treasure (`item_id == c.natal_item_id`, fallback `c.nurtured_id`) clears `natal_item_id = ""`, `natal_seasons = 0`, `natal_paused = false` on confirmation with `0` heart-demon penalty.
- [x] **AC-4 (Upstream Access Guards, Uniform Look-Only `_guard_mutating()`, & Performance Budget — `AC-MK-08c`, `AC-MK-10b`):** (1) At an `Embargoed` (`openness == 0`) or `Closed` market, non-member public trades refuse cleanly (`market_embargoed` / `market_closed`) leaving `origin_market` untouched, whereas controlling-sect members still trade under `Embargoed` (`openness == 0`) and private `#30` Barter / Claim Box pickup stay open; (2) Tier-1/Showcase/Barter buys exceeding carry capacity (`AC-TG-45`) refuse atomically (`cargo_full`); (3) multi-settlement raw buys exceeding `m.player.bought_g[cid][good] + qty × V_unit > v_g` (`AC-TG-51b`) refuse atomically (`pool_exhausted`); (4) sect-forbidden `chân truyền` manuals (`sect_owner_id != ""`) are refused inside owner territory; and (5) `GameSession._guard_mutating()` checks `has_pending_event()` and `has_pending_mercy()` on ALL mutating Tier-1/Tier-2 actions and mutating `interact` Trade commits, returning `{ok: false, reason: "event_waiting"}` in `0` seasons with `0` mutation. `StatSheet.build()` completes `< 0.5 ms` and single bulk trade commits complete in `<= 1 ms`.

---

## Implementation Notes

*Derived from ADR-0013, ADR-0006, ADR-0012, and `design/gdd/market.md` Open Question #3(c,d,f,g,i):*

- **`EconomyRules` (`src/gameplay/economy/economy_rules.gd`) & `assets/data/economy.json`:** Add `buy_discount_asym: 0.30`, `buy_discount_half: 0.30`, `sell_bonus_asym: 0.35`, `sell_bonus_half: 0.35`, `f_buy_floor: 0.56`, `f_sell_ceil: 1.32` under `economy.json:shop`. Add `buy_price_raw()` / `sell_price_raw()` returning unrounded float Formula G inputs so `Market` applies F1 modifiers before one final `ceil`/`floor` (`-1e-6` / `+1e-6`). Accept `float` `st` in `[-100, 100]`.
- **`Market` (`src/gameplay/economy/market.gd`):**
  - Read live `st` from `WorldDB` `"standing"` (`place.holder` if active sect else `m.sect_id`; `0.0` off-continent). Clamp off-continent `_charm` to `[-0.20, +0.20]`.
  - Compute structured `Breakdown` steps for every Tier-1 Buy, Sell, and *Phù Bảo* Collector price (`ADR-0013`), appending `"Capped at 0.792× max retail ratio"` when `f_sell_ceil` binds.
  - Fix crafted-class slippage (`Dp_crafted = max(m.crafted[ctx.k].d, m.crafted[ctx.k].d_min) * w_p / max(1.0, sum_w)`) with explicit `if not ctx.raw and not m.crafted.has(ctx.k): slip = 1.0`.
  - Implement `buy_bulk`, `sell_bulk` (with `unit == 1` early exit), `sell_phu_bao_collector` (exact 3-branch F4), cargo capacity check (`30 / 150 / 400 / 1,000 / 2,500 / 6,000 / 15,000` wt from highest owned rarity `1–6` `storage`), raw pre-draw check (`m.player.bought_g[cid][good]`), Embargo/Closed check, and uniform outbound refusal + Natal `c.natal_item_id` (fallback `c.nurtured_id`) clear helper.
- **`InteractionRules` / `InteractionService` (`src/gameplay/interaction/interaction_rules.gd`, `interaction_service.gd`):** Exempt on-continent raw goods (`ctx.raw == true`) and `linh_thach_khoang` from `haggle_prices`, clamp Tier-1 finished haggled prices strictly inside F1 universal bounds `[0.84×, 0.792×]`, enforce `AC-TG-45` cargo cap, Rule 7 refusal guards, and preserve `origin_market`.
- **`MoneyLedger` (`src/gameplay/economy/money_ledger.gd`) & `GameSession` (`src/gameplay/session/game_session.gd`):** Validate `to` holder exists before debiting `from` in `MoneyLedger.transfer()`. Add `_guard_mutating()` checking `has_pending_event()` / `has_pending_mercy()` and route all mutating market/barter/auction/claim-box actions through it. Pass post-merge `bought_id` to `_codex_note_item()`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 004: Tier-2 Pavilion Desk Pawn liquidity cap (`25%`), Showcase (`1.80×`), and regional vault forwarding.
- Story 005: Tier-2 Direct NPC Barter valuation (`V_npc`), mirror duels, and `BarterWindow` appraisal.
- Story 006: Periodic Auctions and Place Claim Box delivery/collection.
- Story 009–010: UI rendering of `Breakdown`, `Confirm in place`, and `🔒` badges.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/economy/economy_rules.gd`
- `src/gameplay/economy/market.gd`
- `src/gameplay/economy/money_ledger.gd`
- `src/gameplay/interaction/interaction_rules.gd`
- `src/gameplay/interaction/interaction_service.gd`
- `src/gameplay/session/game_session.gd`
- `assets/data/economy.json`
- `tests/unit/economy/market_tier1_pricing_and_guards_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: F1 `100,000`-case anti-arbitrage property test, `#30` haggle clamp, raw/`khoang` immunity, and live `st`
  - Given: Fixed-seed PRNG generating `100,000` independent buy/sell states (`mi_luc ∈ [0..300]`, `st ∈ [-100..100]`, `b_pct ∈ [-1000..500]`, `s_pct ∈ [-500..1000]`, all 7 settlement kinds, `p_loc ∈ [0.5..4.0]`, `sf ∈ [0.5..1.5]`, `V ∈ [1..50,000]`, on- and off-continent), plus `10,000` `#30` `haggle_prices` states and an Open market with `st = -50` vs `st = +50`
  - When: Computing Tier-1 buy/sell prices and `_exec_trade` haggled prices
  - Then: `0 / 100,000` breaches of `f_buy_mod >= 0.56`, `f_sell_mod <= 1.32`, or `P_sell <= P_buy` (`P_sell < P_buy` when `P_buy >= 2`); `0 / 10,000` `#30` haggle bound breaches; on-continent raw goods and `linh_thach_khoang` (`9 / 7`) are untouched by charm/standing/F1/haggle; `st = -50` succeeds at public market with higher buy and lower sell than `st = +50`
  - Edge cases: `V = 1..10` single-rounding drift `== 0`; `b_pct = +500` self-debuff does not raise `P_sell`; off-continent `mi_luc = 300` clamps `ch = +0.20`

- **AC-2**: `buy_bulk`, exact iterative `sell_bulk`, crafted slippage, `"artifact1"` guard, and `AC-TG-26` cap
  - Given: On-continent `city` fixture (`p_loc = 1.0, sf = 1.0, mi_luc = 50, st = 0, b_pct = s_pct = 0`) with `tinh_thiet` (`V = 15, Dp = 200`), `hoang_long_dan` (`V = 90, Dp_crafted = 600`), a `T0` artifact mapped to missing `"artifact1"`, and a `5,000` LT crafted item at `pool_balance = 3,000`
  - When: Calling `buy_bulk`, `sell_bulk`, and single-unit confirmed shortfall sale
  - Then: `buy_bulk(5)` settles in one `MoneyLedger` call (`gap == 0`), updates `turnover_player` and `m.player.bought_g`, merges via 8-key `add_or_merge`, and logs post-merge `bought_id` to `_codex_note_item`; `sell_bulk(5)` `tinh_thiet` pays exact `60` LT; `sell_bulk(3)` `hoang_long_dan` pays exact `133` LT; `"artifact1"` uses `slip = 1.0` with no error; `qty == 1` crafted pays `3,000` (booking full `5,000` to `P_eff`/`sold_at`), whereas `qty == 2` refuses atomically
  - Edge cases: `k = 0` or `k = stack.qty + 1` refuses cleanly; large `q_sold` hits `unit_price == 1` early exit matching exact sum; invalid `to` in `MoneyLedger.transfer` leaves `from` unchanged

- **AC-3**: 3-branch *Phù Bảo* collector resale and uniform outbound refusal / Natal confirm guards
  - Given: Unbound `2/3`-charge *Phù Bảo* (`value_of = 4,200, Dp_talisman4 = 2,000`) tested across Branch 1/2/3 (`q_sold = 0` with `pool = 2,000` and `q_sold = 1,000` with `pool = 5,000`), plus items in all 8 refused states and an unbound Natal Treasure (`c.natal_item_id`)
  - When: Calling `sell_phu_bao_collector`, `sell`, `sell_bulk`, and `_exec_trade`
  - Then: Branch 1 pays `2,520`; Branch 2 refuses (`0`); Branch 3 caps at `2,000` (`q_sold = 0`) and pays `1,897` (`q_sold = 1,000`) with `0` mutation to `(talisman, 4)` `sell_pl`/`S`/`q_sold`; all refused states return `{ok: false}` with `0` mutation; confirmed Natal sale clears `natal_item_id = ""`, `natal_seasons = 0`, `natal_paused = false`, `0` heart-demon penalty
  - Edge cases: `charges == 0` *Phù Bảo* refused; missing `"talisman4"` key falls back to `slip_eff = 1.0`; `floor(pool_balance) < 1` refuses cleanly

- **AC-4**: Embargo/Closed + member positive control, Cargo cap, Raw pre-draw cap, forbidden manual, and `_guard_mutating()` Look-only lock
  - Given: Embargoed (`openness == 0`) & Closed markets (non-member vs controlling-sect member), near-full cargo, two settlements sharing one market's raw pool `v_g`, an owner-sect `chân truyền` manual, and a `GameSession` with pending blocking event / mercy decision
  - When: Executing trades across all mutating Tier-1/Tier-2 action entry points
  - Then: Non-member Embargo/Closed public trades refuse preserving `origin_market`; controlling-sect member succeeds under `Embargoed`; over-cargo buy returns `cargo_full`; over-`v_g` multi-settlement raw buy returns `pool_exhausted`; owner-sect forbidden manual refuses inside owner territory; every mutating action under pending event/mercy returns `{ok: false, reason: "event_waiting"}` in `0` seasons with `0` mutation; `StatSheet.build() < 0.5 ms` and bulk commit `<= 1 ms`
  - Edge cases: Switching to a higher-rarity `storage` item raises carry cap immediately without equipping; removing it does not delete already-carried items but blocks further buys

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/economy/market_tier1_pricing_and_guards_test.gd` — **8 / 8 PASSED** (includes `100,000`-case F1 anti-arbitrage property test [0 breaches] and `10,000`-case `#30` haggle clamp property test [0 breaches])
- Targeted economy regression suites (GdUnit4 headless, Godot 4.7.1, 2026-12-01):
  - `tests/unit/economy/market_tier1_pricing_and_guards_test.gd`: **8 / 8 PASSED** (0 errors, 0 failures, 0 orphans)
  - `tests/unit/economy/economy_rules_test.gd`: **15 / 15 PASSED**
  - `tests/unit/economy/market_shop_test.gd`: **8 / 8 PASSED**
  - `tests/unit/economy/market_stock_test.gd`: **5 / 5 PASSED**
  - `tests/unit/economy/market_tier1_stock_test.gd`: **4 / 4 PASSED** (`0.453 ms/place < 0.5 ms` budget)
  - `tests/unit/economy/money_ledger_test.gd`: **5 / 5 PASSED**
  - `tests/unit/economy/trade_goods_test.gd`: **6 / 6 PASSED**
  - Combined economy run: **51 / 51 PASSED (7/7 suites), 0 errors, 0 failures, 0 orphans**
- Interaction regression suites (GdUnit4 headless, Godot 4.7.1, 2026-12-01):
  - `tests/unit/interaction/interaction_rules_test.gd`: **11 / 11 PASSED**
  - `tests/unit/interaction/interaction_session_test.gd`: **17 / 17 PASSED**
  - Combined interaction run: **28 / 28 PASSED (2/2 suites), 0 errors, 0 failures, 0 orphans**

**Status**: [x] Passing (79 / 79 total across 9 suites; 0 errors, 0 failures, 0 orphans)

---

## Dependencies

- Depends on: `production/epics/m1-market-economy/story-002-tier1-shelves-restock-raw-and-rule18-par-manuals.md`
- Unlocks: `production/epics/m1-market-economy/story-004-treasure-pavilion-desk-pawn-showcase-and-vault.md`
