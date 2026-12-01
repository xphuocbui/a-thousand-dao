# Story 005: Heavenly Tribulation Multi-Wave (`W1` `run_pb_charges`) & Regional Economy / Collector Resale

> **Epic**: Talismans (Phù Lục / Phù Đạo)
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/talismans.md` (`#18`, Core Rules 5a, 5b, 5d, 6, 9; Formulas F2, F4, F5; Edge Cases; `AC-TL-13` collector resale, `AC-TL-15`, `AC-TL-16`) + Owned Scenario Warning **W1** (`EPIC.md`)
**Requirement**: `TR-sim-001`, `TR-world-003`, `TR-save-001`, `TR-combat-001`, `TR-items-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0002: Random Streams`, `ADR-0014: World Scale, Tick Order & Simulation Budget`, `ADR-0011: Save Format & WorldDB Persistence`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`
**ADR Decision Summary**: Post-run Heavenly Tribulation talisman keep rolls draw exclusively from an isolated keyed RNG stream `(tribulation_id, "talisman_keep")` without touching outer `session.rng` (`ADR-0002`); seasonal NPC workshop ink burns execute deterministically inside `WorldMoney.season()` immediately after `_baskets` from `pool:<m.sect_id>` within `S7`'s `<= 8 ms` budget (`ADR-0014`), and multi-wave `run_pb_charges` commit before `_end_life()` / `db.items_on_death` (`ADR-0011`).
**ADR Version**: 2026-11-29 (`ADR-0002`: 2026-11-29; `ADR-0011`: 2026-11-29; `ADR-0012`: 2026-11-29; `ADR-0014`: 2026-11-29)

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `ADR-0002` (LOW risk): seed a local `RandomNumberGenerator` with `RngUtils.stable_hash("talisman_keep:%s:%s" % [game_seed, tribulation_id])` (never `stable_hash % N`). `ADR-0014` (MEDIUM risk): preserve canonical `S1–S11` single-threaded `WorldTicker.tick()` order (`S7` `WorldEconomy` -> `WorldMoney` after `_baskets`, before `_market_income`), zero threads/mutexes inside `tick()`, and indexed `WorldDB` access.

**Control Manifest Rules (this layer)**:
- Required: Seed Tribulation keep rolls via local `RandomNumberGenerator` keyed by `RngUtils.stable_hash(...)`; run NPC talisman ink burns inside `WorldMoney.season()` immediately after `_baskets` in `WorldEconomy._sorted_markets(db)` and sorted `cid` (`talisman1..4`) order strictly from `pool:<m.sect_id>` (`ADR-0002`, `ADR-0014`).
- Forbidden: Never charge NPC workshop ink to sect treasuries (`AC-RE-60`); never mutate `(talisman, 4)` `sell_pl`, `S`, or `q_sold` on bespoke *Phù Bảo* collector sales (`AC-TG-33`); never touch outer `session.rng` during Tribulation post-run keep rolls (`AC-TK-20`) (`ADR-0002`, `ADR-0014`).
- Guardrail: `S7` Economy/Market (`WorldEconomy` + `WorldMoney`, including `talisman1..4` NPC ink burn pass) stays **`<= 8 ms` mean** within `WorldTicker.tick()` `<= 150 ms` mean (`ADR-0014`).

---

## Acceptance Criteria

*From GDD `design/gdd/talismans.md` and `EPIC.md` W1, scoped to this story:*

- [x] **AC-1 (Heavenly Tribulation Multi-Wave Carry-Over, `W1` `run_pb_charges` Pre-Death Deduction, & Isolated Keep Stream — `AC-TL-15`, `EPIC.md` W1)**: Before Wave 1 of a multi-wave Heavenly Tribulation, `TribulationRunner` initializes `run_remaining[slot] = max(0, owned_qty)` (aggregating non-reserved stacks of that `(template, tier)`) and `run_pb_charges = slotted_phu_bao.charges` (if slotted). Each wave `k` caps normal talisman uses at `min(run_remaining[slot], fight_stock_cap)` and subtracts `fired_k` clamped at `0` (`AC-TK-31`), applies armed Offense/Defense Prep across all waves, carries the Foreseen Safety Latch (`SAFE` default; `ARMED` if toggled) across all waves (`<= 1` charge/wave while `run_pb_charges > 0`), and silently skips exhausted talismans/*Phù Bảo* (marking their Formation nodes `"empty"`). On **both Survival AND Death (`AC-TK-53`)**, and strictly **BEFORE `GameSession._end_life()` / `db.items_on_death`** on failure/death (**W1**), `TribulationRunner` commits spent `run_pb_charges` (decrementing `charges` or burning the *Phù Bảo* to ash at `0` so spent charges never falsely persist into estate inheritance) and executes post-run `p_keep` rolls ONCE from a dedicated local `RandomNumberGenerator` seeded from `(tribulation_id, "talisman_keep")` in strict order `(1) Offense Prep -> (2) Defense Prep -> (3) Slotted Combat ascending slot then firing index`, deducting unkept units in universal multi-stack order while leaving outer `session.rng` state byte-identical (`AC-TK-20`).
- [x] **AC-2 (Trade Goods Formula E `talisman1..4`, Formula I `crafted_origin` Tie-Break, & `WorldEconomy._calibrate()` — `AC-TL-16`)**: Normal talismans map to Trade Goods crafted classes strictly by tier: `crafted_class = (talisman, min(4, tier + 1))` (`T0 -> talisman1`, `T1 -> talisman2`, `T2 -> talisman3`, `T3` & `T4 -> talisman4`, fixed-tier utilities `min(4, fixed_tier + 1)`), so Tier 4 Fight-Start Prep (`V_q0 = 9,600`) maps cleanly to `(talisman, 4)` (never undefined `talisman5`). `a[c, g]` for `talisman1..4` draws `100%` from `"any material of rarity >= min_rarity[tier]"` (`[1, 2, 3, 4]`, excluding `linh_thach_khoang`) with `μ_c = [2.40, 2.62, 2.80, 3.00]`, and `WorldEconomy._calibrate()` (`AC-RE-51` / `AC-TG-29`) runs cleanly with `talisman1..4` wired. Formula I `crafted_origin` resolves exact `V_i * q_i` (as held, herb potency included) ties verbatim: shared origin wins; differing origins or untagged inputs inherit the crafter's current market (`"mk:s1"`); only in a marketless region does lexicographically smallest `origin_market` (`"mkt_east"` vs `"mkt_west"`) win.
- [x] **AC-3 (`WorldMoney.season()` `pool:<m.sect_id>` NPC Workshop Ink Burn & Treasury Rule — `AC-TL-16`)**: Inside `WorldMoney.season()` immediately after `_baskets` (and before `_market_income`), one deterministic pass iterates markets in `WorldEconomy._sorted_markets(db)` order and crafted classes in sorted `cid` order (`talisman1`, `talisman2`, `talisman3`, `talisman4`), computing `ink_npc_raw[m, c] = ink_frac * (out[m, c] / max(0.05, ps_at[m, c]))` (e.g., `out = 320, ps_at = 0.80 -> 250` LT) and clamping per market to `ink_npc_paid[m] = min(money.balance("pool:%s" % m.sect_id), sum_raw)`. All NPC workshop ink burns strictly from `pool:<m.sect_id>` via `money.burn_many(..., "burn_craft")` (`pool:s1` `500 -> 250`; when `pool:s1 == 200`, clamps cleanly to `200` leaving `0`), leaving sect treasury `sect:s1` completely untouched (`AC-RE-60`, Formula H `gap == 0`) while keeping `S7` mean time `<= 8 ms`.
- [x] **AC-4 (Bespoke *Phù Bảo* 3-Branch Collector Resale & Crafted-Class `Dp` — `AC-TL-13`, `AC-TL-16`)**: Selling a full or partially spent *Phù Bảo* assesses `value_of = round_half_up(V_q0 * charges / max(1, max_charges))` (`4,200` LT for `2/3` of `6,300` T2 *Phù Bảo*) and settles under the exact 3-branch collector contract (`sr_fin = 0.60, mg_sell = 1.0, charm = 0, standing = 0, tar_in = 0`, zero mutation to `(talisman, 4)` `sell_pl`, `S`, or `q_sold` per `AC-TG-33`): (1) off-continent (`db.count(WorldEconomy.TABLE) == 0`) pays `max(1, floor(value_of * 0.60))` (`2,520` LT) via `MoneyLedger.player_take`; (2) on-continent marketless (`sect_id == ""`) refuses cleanly (`0` LT, item kept); (3) on-continent market (`sect_id != ""`) computes crafted-class `Dp = max(1.0, max(m.crafted["talisman4"].d, m.crafted["talisman4"].d_min) * w_p / max(1.0, sum_w))` in `Market._place_demand` (fallback `slip_eff = 1.0` if `m.crafted` lacks `"talisman4"`), refuses if `floor(money.balance("pool:%s" % sect_id)) < 1` (item kept), else pays `min(floor(pool_balance), max(1, floor(value_of * 0.60 * slip_eff)))` from `pool:<m.sect_id>` and exposes the `AC-TG-26` capped-offer preview flag whenever pool-capped. Selling a `Slotted` *Phù Bảo* or emptying a `Slotted` stack via sale auto-unslots it cleanly into terminal `Sold`.

---

## Implementation Notes

*Derived from `ADR-0002`, `ADR-0011`, & `ADR-0014` Implementation Guidelines:*

1. **Heavenly Tribulation Multi-Wave & W1 (`src/gameplay/tribulation/tribulation_runner.gd`, `src/gameplay/session/game_session.gd`):**
   - Track `run_remaining: Dictionary` (keyed by slot/template+tier) and `run_pb_charges: int` on the active tribulation run state; expose both for `GameQuery.talisman_pouch()` / Fight Screen readouts.
   - Pass wave-bounded stock and `run_pb_charges > 0` (capped to `1` per wave) into each wave's `FighterCompiler` / `FightRequest`.
   - On tribulation end (survival OR death), invoke `_settle_tribulation_talismans(tribulation_id, ...)` **strictly before** `_end_life()` and `db.items_on_death`: commit spent `run_pb_charges` (`charges -= total_pb_fired`, removing & unslotting at `0`), seed local `var keep_rng := RandomNumberGenerator.new(); keep_rng.seed = RngUtils.stable_hash("talisman_keep:%s:%s" % [str(game_seed), tribulation_id])`, roll `p_keep` in canonical order, and deduct unkept units using universal multi-stack order.
2. **Trade Goods & NPC Ink Burn (`src/gameplay/economy/trade_goods.gd`, `src/gameplay/economy/craft_economy.gd`, `src/gameplay/economy/world_economy.gd`, `src/gameplay/economy/world_money.gd`, `assets/data/economy.json`):**
   - Update `TradeGoods` crafted-class mapper for `kind == "talisman"` to `min(4, tier + 1)` and wire `talisman1..4` `a[c, g]` and `μ_c` (`[2.40, 2.62, 2.80, 3.00]`).
   - Add `_burn_talisman_npc_ink(gd, db, money, markets)` in `WorldMoney.season()` immediately after `_baskets` / `_stipends_commons_baskets` and before `_market_income`, iterating `WorldEconomy._sorted_markets(db)` and `["talisman1", "talisman2", "talisman3", "talisman4"]`, burning strictly from `"pool:%s" % str(m.sect_id)` via `money.burn_many(..., "burn_craft")`.
   - Verify `WorldEconomy._calibrate()` passes cleanly with `talisman1..4` wired.
3. **Crafted-Class `Dp` & Bespoke *Phù Bảo* 3-Branch Sale (`src/gameplay/economy/market.gd`):**
   - Update `Market._place_demand(ctx)` (`market.gd:292–300`) so crafted classes read `m.crafted[cid]` (`d`, `d_min`) weighted by settlement share `w_p / max(1.0, sum_w)` instead of defaulting to `Dp = 1.0`.
   - Add bespoke *Phù Bảo* branch in `Market.sell()` and `Market.quote_sell()` implementing all 3 branches, `slip_read_only(q_sold, 0.0, Dp)` without mutating `sell_pl`/`S`/`q_sold`, `AC-TG-26` `capped_offer: bool` preview metadata, and clean auto-unslot on `Slotted` sale.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- `production/epics/m1-talismans/story-006-travel-breakthrough-and-event-utilities.md`: Travel departure toggles (`suc_dia`, `an_than`), Breakthrough `pha_canh`, and Event Card flee/hide checks.
- `production/epics/m1-talismans/story-008-cross-screen-talisman-touchpoints-ui.md`: Rendering `run_pb_charges` / `run_remaining` on Fight Screen and `AC-TG-26` capped-offer badges in `InventoryWindow`.
- **M2 (`m2-npc-builds`)**: NPC `phu_luc`/`talisman_maker` real-fight talisman pouches (`#24` Phase B4).

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/tribulation/tribulation_runner.gd`
- `src/gameplay/tribulation/tribulation_rules.gd`
- `src/gameplay/session/game_session.gd`
- `src/gameplay/economy/trade_goods.gd`
- `src/gameplay/economy/craft_economy.gd`
- `src/gameplay/economy/world_money.gd`
- `src/gameplay/economy/market.gd`
- `assets/data/economy.json`
- `tests/unit/economy/craft_economy_test.gd`
- `tests/integration/crafting/talisman_tribulation_and_economy_test.gd` (new)

---

## QA Test Cases

*Written by `qa-lead` at story creation (`review_mode: full`). Implement in `tests/integration/crafting/talisman_tribulation_and_economy_test.gd`.*

- **AC-1**: Heavenly Tribulation 3-wave carry-over, `W1` `run_pb_charges` pre-death deduction, & isolated keep RNG
  - Given: Cultivator entering a 3-wave Heavenly Tribulation with `owned_qty = 2` `hoa_cau`, `1` armed Offense Prep, `1` slotted `2/3`-charge *Phù Bảo* (`Safety Latch = ARMED`), tested at `talisman_keep_pct = 0` (both Survival and Wave-3 Death paths) and `talisman_keep_pct = 50`.
  - When: Wave 1 fires `2` `hoa_cau` (`run_remaining: 2 -> 0`) + `1` *Phù Bảo* charge (`run_pb_charges: 2 -> 1`), Wave 2 fires `1` *Phù Bảo* charge (`1 -> 0`), and Wave 3 runs with `0` stock and `0` charges.
  - Then: Waves 2–3 skip exhausted `hoa_cau`, Wave 3 skips exhausted *Phù Bảo*, Prep applies on all 3 waves; on BOTH Survival and Death, `2` `hoa_cau` and `1` Prep deduct and the *Phù Bảo* burns to ash strictly BEFORE `_end_life()` / `db.items_on_death` (estate heir receives `0` *Phù Bảo* charges); at `talisman_keep_pct = 50`, outer `session.rng.state` is byte-identical before and after post-run keep rolls.
  - Edge cases: `Safety Latch = SAFE` fires `0` *Phù Bảo* charges across all 3 waves and preserves full `2/3` charges.

- **AC-2**: Trade Goods Formula E `talisman1..4`, Formula I `crafted_origin`, & `_calibrate()`
  - Given: Tier 4 Fight-Start Prep (`V_q0 = 9,600`), tied-value inputs at market `"mk:s1"` vs marketless region, and a fresh `WorldEconomy._calibrate()` pass.
  - When: Resolving Formula E class, Formula I origin ties (same origin, differing `"mkt_east"`/`"mkt_west"`, untagged), and running `_calibrate()`.
  - Then: Tier 4 Prep maps to `("talisman", 4)`; shared-origin tie returns shared origin, differing/untagged tie at `"mk:s1"` returns `"mk:s1"`, differing tie in marketless region returns `"mkt_east"`; `_calibrate()` succeeds with `talisman1..4` non-empty `Γ` (`linh_thach_khoang` excluded) and `μ_c = [2.40, 2.62, 2.80, 3.00]`.
  - Edge cases: Fixed-tier utility `suc_dia` (`fixed_tier = 2`) maps to `("talisman", 3)`.

- **AC-3**: `WorldMoney.season()` `pool:<m.sect_id>` NPC ink burn & `AC-RE-60` Treasury Rule
  - Given: Market `m` (`m.id = "mk:s1"`, `m.sect_id = "s1"`) with `out[m, "talisman1"] = 320`, `ps_at = 0.80` (`ink_npc_raw = 250` LT), tested with `pool:s1 = 500` and `pool:s1 = 200`, and `sect:s1 = 10,000`.
  - When: Executing `WorldMoney.season(...)`.
  - Then: At `pool:s1 = 500`, `250` LT burns from `pool:s1` into `burn_craft` (`pool:s1 == 250`, `sect:s1 == 10,000`, `gap == 0`); at `pool:s1 = 200`, clamps to `200` LT (`pool:s1 == 0`, `sect:s1 == 10,000`, `gap == 0`); full S7 pass completes in `<= 8 ms`.
  - Edge cases: `ps_at == 0.0` floors cleanly at `max(0.05, ps_at)` with zero division by zero.

- **AC-4**: Bespoke *Phù Bảo* 3-branch collector resale & crafted-class `Dp`
  - Given: `2/3`-charge T2 *Phù Bảo* (`V_q0 = 6,300`, `value_of = 4,200`) across (1) off-continent (`WorldEconomy.TABLE` empty), (2) on-continent marketless (`sect_id == ""`), and (3) on-continent market with `m.crafted["talisman4"]` (`d = 4,000, d_min = 200, w_p/sum_w = 0.25 -> Dp = 1,000.0`, `q_sold = 1,000`) at `pool:s1 = 10,000`, `pool:s1 = 500` (pool-capped), and `pool:s1 = 0`.
  - When: Calling `Market.quote_sell()` and `Market.sell()`.
  - Then: Branch 1 pays `2,520` LT; Branch 2 refuses cleanly (`0` LT, item kept); Branch 3 evaluates `slip_read_only(1000, 0, 1000.0)` (fallback `1.0` when `"talisman4"` missing), refuses at `pool:s1 = 0` (item kept), caps payout at `500` with `capped_offer == true` at `pool:s1 = 500`, leaves `(talisman, 4)` `sell_pl`, `S`, and `q_sold` identical before/after, and unslots a `Slotted` *Phù Bảo* cleanly.
  - Edge cases: Selling a `reserved: true` sealing item is still refused (`0` LT, item kept).

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/crafting/talisman_tribulation_and_economy_test.gd` — must exist and pass under gdUnit4.

**Status**: [x] Verified under Godot 4.7.1 GdUnit4 (2026-12-01) — **55/55 test cases PASSED, 0 errors, 0 failures, 0 flaky, 0 skipped, 0 orphans**:
- `tests/integration/crafting/talisman_tribulation_and_economy_test.gd`: **6/6 PASSED** (0 errors, 0 failures, 0 orphans)
- `tests/unit/economy/craft_economy_test.gd`: **7/7 PASSED** (v2 `talisman1..4` spec alignment verified)
- `tests/unit/economy/trade_goods_test.gd`: **6/6 PASSED**
- `tests/unit/economy/world_economy_test.gd`: **6/6 PASSED**
- `tests/integration/economy/money_conservation_test.gd`: **1/1 PASSED**
- `tests/unit/economy/market_tier1_pricing_and_guards_test.gd`: **8/8 PASSED** (`m1-mk-003` collector resale & guards preserved)
- Tribulation regression suites (`tribulation_carryover_test.gd` 4/4, `tribulation_runner_test.gd` 4/4, `tribulation_draw_test.gd` 6/6, `tribulation_run_test.gd` 7/7): **21/21 PASSED**

---

## Dependencies

- Depends on: `production/epics/m1-talismans/story-003-phu-bao-sealing-escrow-and-save.md`, `production/epics/m1-talismans/story-004-combat-pouch-and-dual-engine-parity.md`
- Unlocks: `production/epics/m1-talismans/story-007-talisman-screen-workshop-ui.md`
