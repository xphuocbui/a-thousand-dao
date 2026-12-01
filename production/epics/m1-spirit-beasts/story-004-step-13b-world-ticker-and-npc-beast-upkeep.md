# Story 004: Step 13b Companion Tick, WorldTicker Pre-L67 Skip & Conserved NPC Upkeep

> **Epic**: Spirit Beasts & Spirit Insects (Linh Thú & Linh Trùng)
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/spirit-beasts.md` (Rules 2, 5, 6; Formulas F3–F4; Appendix A.2; `AC-SB-03`, `AC-SB-09`, `AC-SB-14a`, `AC-SB-14c`, `AC-SB-23`)
**Requirement**: `TR-world-002`, `TR-world-003`, `TR-world-004`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0014: World Scale, Tick Order & Simulation Budget`, `ADR-0002: Random Streams`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`
**ADR Decision Summary**: `GameSession._pass_season()` runs Step 13b strictly after `WorldTicker.tick()` (`MoneyLedger.open_season()`), `WorldTicker` hoists `player_id` above `:64` to skip player beasts pre-L67 and executes conserved `BeastKeeper.npc_season()` in `S6` strictly after `S2` `old_age_death`, preserving the `<= 150 ms` mean / `<= 250 ms` p99 world-tick and `S6 <= 20 ms` mean / `<= 50 ms` p95 budgets (`ADR-0014`).
**ADR Version**: `ADR-0014`: `2026-11-29`; `ADR-0002`: `2026-11-29`; `ADR-0006`: `2026-11-29`; `ADR-0012`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `WorldTicker`, `WorldBuilder`, `GameSession`, and `BeastKeeper` are pure `RefCounted` GDScript (`LOW` risk); `ADR-0014` carries `MEDIUM` risk for maintaining `WorldTicker` scaling (`>= 5,000` cultivators, `~200k` items, `S6 <= 20 ms` mean / `<= 50 ms` p95) and strict single-threaded worker execution under `BackgroundCall` (`ADR-0006`).

**Control Manifest Rules (this layer)**:
- Required: Execute `WorldTicker.tick()` serially in exact `S1–S11` order (`S2` `living()` loop hoists `player_id` pre-L67; `S6` runs `MapProduction` → `Provinces.season` → `CaveAbode` → `BeastKeeper.npc_season` → `MapChange`); run player Step 13b after `WorldTicker.tick()`; append personal notices to `GameSession._notices` and milestone `"events"` IDs to `out.news`; batch NPC upkeep via `money.burn_many(takes, "craft_fuel")` (Formula H `|gap| == 0`).
- Forbidden: Never leave legacy `_yearly()` `beasts.feed(player)` active, never inject raw notice strings into `out.news`, never instantiate `Character`/`StatSheet.build()` inside `WorldTicker.tick()`'s per-NPC loop, never spawn threads inside `WorldTicker.tick()`, and never scan `all("people")` instead of `living()`.
- Guardrail: `WorldTicker.tick()` `<= 150 ms` mean / `<= 250 ms` p99 at `>= 5,000` cultivators; `S6_TOTAL <= 20 ms` mean / `<= 50 ms` p95.

---

## Acceptance Criteria

*From GDD `design/gdd/spirit-beasts.md` (`AC-SB-03`, `AC-SB-09`, `AC-SB-14a`, `AC-SB-14c`, `AC-SB-23`):*

- [x] **Step 13b Post-`WorldTicker` Ordering, Legacy `_yearly()` Removal & Same-Turn Flag Guards (`AC-SB-03`, `AC-SB-09`)**: Legacy `beasts.feed(player)` is removed from `GameSession._yearly()`; Step 13b runs strictly after `WorldTicker.tick()` in payment priority order (`1. Natal Beast → 2. remaining beasts in acquisition order → 3. insect colonies in player priority order`), pre-checking `c.linh_thach >= cost` before `MoneyLedger.player_pay(db, c, "", cost, "craft_fuel")` (booking into Formula H `burn_craft` `|gap| < 1e-6` on-continent and deducting `c.linh_thach` directly off-continent when `db.count(WorldEconomy.TABLE) == 0`); fed beasts gain `+2` loyalty (even `+1` beasts at `loyalty = 55 → 57`), decrement `injured_seasons` (skipped when `injured_this_season == true`), gain `tu_vi` and promote stages (`0..3`, `100.0` per stage), age `+0.25` years against `beast_lifespan`, and increment Natal `bond_years += 0.25`; unfed beasts deduct `0` stones on short purse, lose `max(1, floor(8 * V_mit + 0.5))` loyalty (+`5` Cross-Realm Unrest if `+1` realm, floored at `50` Natal / `30` Cap `#16` / `0` otherwise, returning to wilds at `0`); asymptotic `feed_cut < 0.45` with QR/FE half-up rounding (`2 * 0.70 → 1` LT); personal notices append to `_notices` while world-notable milestones create `"events"` records appended to `out.news`; and Step 13b skips billing/aging on `hatched_this_season == true`, skips colony upkeep on `evolved_this_season == true`, skips injury decrement on `injured_this_season == true`, and clears all three flags at Step 13b end.
- [x] **Rising-Edge `closed_door` Auto-Stops & Turn/Modal Guards (`AC-SB-14a`)**: `closed_door` seclusion auto-stops strictly on rising-edge transitions during Step 13b (unpaid beast/colony upkeep, `prev_stage < 3 and curr_stage >= 3`, `prev_count < evolve_min_count[t] and curr_count >= evolve_min_count[t]`, or `breed_target > 0 and prev_count < breed_target and curr_count >= breed_target`) and NEVER aborts on season 1 when entering seclusion already owning a stage-3 beast or evolution-ready colony; blocking modal events refuse all 0-season and 1-season companion actions outside Fight Prep with `{ok: false, reason: "event_waiting"}`; and `focus_yield_share < 0.50` refuses all 1-season companion actions in `0` seasons with `{ok: false, reason: "focus_low"}`.
- [x] **Unified S1–S11 `WorldTicker`, `WorldBuilder._step_beasts()` & Conserved `BeastKeeper.npc_season()` (`AC-SB-14c`, `AC-SB-23`)**: `WorldBuilder._step_beasts()` writes canonical `tags` (not `beast_tags`) and preserves authored `stage`, `linh_can`, `combat`, `bond`, `species`, and inferred `family_id` for all 21 authored beasts in `world_history.json`; `WorldTicker.tick()` hoists `player_id` above `:64` and skips player-owned beasts before line 67 (zero double-aging/double-growth), ages wild/NPC beasts against `creatures_linh_thu.beast_lifespan[realm_index]`, caps NPC beasts at `min(4, owner.realm_index + 1)`, hooks S2 `npc_death()`/`old_age_death()` to both release a dead NPC's surviving beasts (`owner_id = ""`, `is_natal = false`) AND erase a dead owned beast's ID from its owner's `beasts` array, and runs `BeastKeeper.npc_season()` in **S6** right after `CaveAbode.npc_season()` (strictly after S2 deaths, guarded `if money != null:`, taking strictly from disposable surplus above `reserve_by_realm[owner_r]`, settling in one batched `money.burn_many(takes, "craft_fuel")` with Formula H `|gap| == 0`).
- [x] **S6 & WorldTicker Performance Budget (`TR-world-002`, `TR-world-004`)**: At `>= 5,000` living cultivators (`~200k` items), `BeastKeeper.npc_season()` operates strictly over living NPC beast owners without instantiating `Character` or `StatSheet.build()`, keeping `S6_TOTAL <= 20 ms` mean / `<= 50 ms` p95 and `WorldTicker.tick()` `<= 150 ms` mean / `<= 250 ms` p99.

---

## Implementation Notes

*Derived from `ADR-0014`, `ADR-0006`, and `ADR-0002` Implementation Guidelines:*

- In `src/gameplay/world/world_ticker.gd`, hoist `var player_id: String = ...` once before `for p in _db.living():` and short-circuit `if p.get("is_beast", false) and str(p.get("owner_id", "")) == player_id: continue` **before** `p["age"] += season_years` (pre-L67).
- In `BeastKeeper.npc_season()`, iterate `db.living()` (or an owner index of living beasts) using plain `Dictionary` field reads (`owner.get("linh_thach", 0.0)`, `owner.get("realm_index", 0)`) — NEVER construct `Character` or `StatSheet` per NPC inside S6. Collect `{owner_id: take}` and call `money.burn_many(takes, "craft_fuel")` once per season.
- In `src/gameplay/session/game_session.gd`, delete `beasts.feed(player)` inside `_yearly()` and invoke `beasts.player_season(...)` in `_pass_season()` immediately after `WorldTicker.tick()` returns, keeping `out.news` strictly an array of `"events"` record IDs while routine upkeep/loyalty/hunger/backlash lines append to `_notices`.
- Preserve `WorldDB` secondary index invariants: whenever `npc_death()` or Step 13b updates a beast's `owner_id` or `alive`, mutate through `db.put("people", rec)` cleanly.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 003: Beast taming, hatching, advancement, Natal binding, and mount speed formulas.
- Story 005: Spirit Insect colony breeding, `diet_credit`, `prepaid_feed_lt`, and Devouring Evolution mechanics invoked inside Step 13b.
- Story 007: Continue-mode player death `"succession"` holding window and `succeed_heir(heir_id)` transfers.
- M2 (`m2-npc-builds`): Bounded procedural NPC companions (`80` beasts / `40` colonies, `npc_companions_enabled`).

---

## Files

*Implemented code and test files:*

- `src/gameplay/session/game_session.gd`
- `src/gameplay/world/world_ticker.gd`
- `src/gameplay/world/world_builder.gd`
- `src/gameplay/character/beast_keeper.gd`
- `tests/integration/beasts/step13b_and_world_ticker_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Step 13b ordering, `_yearly()` removal, priority, off-continent & same-turn flags (`AC-SB-03`, `AC-SB-09`)
  - Given: Owned QR beast (`feed = 2`, `tu_vi = 95.0`, `stage = 0`, `loyalty = 80`) and `+1` CF Natal beast (`loyalty = 55`), plus newly hatched (`hatched_this_season = true`) and newly injured (`injured_this_season = true`, `injured_seasons = 2`) beasts
  - When: Stepping `_pass_season` across Spring rollover on-continent, off-continent (`db.count(WorldEconomy.TABLE) == 0`), and with `c.linh_thach = 1`
  - Then: On-continent bills `2` LT strictly once via `craft_fuel` (`|gap| < 1e-6`), promotes `stage: 0 → 1` (`tu_vi == 5.0 ± 1e-4`), raises loyalty `80 → 82`, ages exactly `+0.25` years (zero double-age), and writes personal notices to `_notices` (never raw strings in `out.news`); `+1` Natal beast recovers `55 → 57` when fed and drops `55 → 50` (floored) when unfed; short purse (`1` LT) deducts `0` stones and drops loyalty by `8`; off-continent deducts `2` LT directly with `0` errors; newly hatched skips billing/aging and newly injured stays `injured_seasons == 2`, with all flags cleared after Step 13b.
  - Edge cases: `Moc = 10000, pen_eff_here = 100` keeps `feed_cut < 0.45` and `beast_feed_season >= 1`; `feed_cut = 0.30` gives QR beast `1` LT via half-up rounding.
- **AC-2**: Rising-edge `closed_door` auto-stops & action guards (`AC-SB-14a`)
  - Given: Player entering `closed_door` seclusion already owning a `stage == 3` beast and a `count >= evolve_min_count` colony, alongside a `stage == 2, tu_vi == 95` beast
  - When: Advancing season 1 of seclusion, then attempting companion actions under a blocking modal event and under `focus_yield_share = 0.25`
  - Then: Season 1 does NOT abort for already-ready companions, but DOES abort on the season `stage` crosses `2 → 3` (or `breed_target` / `evolve_min_count` crosses, or upkeep goes unpaid); blocking event returns `{ok: false, reason: "event_waiting"}`; low focus returns `{ok: false, reason: "focus_low"}` for 1-season actions in `0` seasons.
  - Edge cases: Entering seclusion with `0` stones and an unpaid beast triggers auto-stop on the unpaid tick.
- **AC-3**: `WorldBuilder._step_beasts()`, `WorldTicker` S2/S6 & conserved `BeastKeeper.npc_season()` (`AC-SB-14c`, `AC-SB-23`)
  - Given: World built from `world_history.json` (21 authored beasts) with NPC beast owners above and below `reserve_by_realm`
  - When: Running `WorldBuilder._step_beasts()` and `WorldTicker.tick()` including an S2 NPC owner death and an S2 owned beast old-age death (`age >= beast_lifespan[r]`)
  - Then: All 21 authored beasts retain exact `tags`, `stage`, `linh_can`, `combat`, `bond`, `species`, and `family_id`; dead NPC's surviving beasts release (`owner_id == ""`, `is_natal == false`); dead owned beast's ID is erased from owner's `beasts` array; `BeastKeeper.npc_season()` runs in S6 strictly after S2, skips dead NPCs, burns surplus above `reserve_by_realm` via `money.burn_many(..., "craft_fuel")` (`|gap| == 0`), and skips below-reserve NPCs gracefully without abandonment.
  - Edge cases: `money == null` guard skips cleanly with zero runtime errors.
- **AC-4**: S6 & `WorldTicker` performance budget check
  - Given: A 5,000-cultivator world fixture with 21 authored + NPC beasts
  - When: Measuring `BeastKeeper.npc_season()` and S6 duration over 8 consecutive ticks
  - Then: `BeastKeeper.npc_season()` adds `< 1 ms` per tick and `S6_TOTAL` remains `<= 20 ms` mean / `<= 50 ms` p95.
  - Edge cases: Zero `Character` or `StatSheet` allocations occur inside `npc_season()`.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/beasts/step13b_and_world_ticker_test.gd` — 8/8 PASSED (0 errors, 0 failures, 0 orphans; Godot 4.7.1 GdUnit4)
- Regression suites verified (22/22 PASSED, 0 errors, 0 failures, 0 orphans):
  - `tests/unit/beasts/spirit_beast_lifecycle_test.gd` (8/8 PASSED)
  - `tests/unit/beasts/spirit_insect_colonies_test.gd` (8/8 PASSED)
  - `tests/unit/world/world_ticker_s11_and_order_test.gd` (5/5 PASSED)
  - `tests/integration/economy/money_conservation_test.gd` (1/1 PASSED)
- S6 Performance Benchmark (`5,000+` living NPCs, `80+` NPC-owned beasts, 8 consecutive ticks):
  - `S6_beasts` (`BeastKeeper.npc_season()`): `0.337 ms` mean / `0.402 ms` p95 (`< 1.0 ms`)
  - `S6_TOTAL`: `14.99 ms` mean (`<= 20 ms`) / `19.97 ms` p95 (`<= 50 ms`)

**Status**: [x] Verified and passing under GdUnit4 (2026-12-01)

---

## Dependencies

- Depends on: `production/epics/m1-spirit-beasts/story-001-companion-data-v2-and-supply-pipeline.md`, `production/epics/m1-spirit-beasts/story-002-continent-supply-market-and-abode-beast-pen.md`, `production/epics/m1-spirit-beasts/story-003-spirit-beast-lifecycle-contract-and-advancement.md`
- Unlocks: `production/epics/m1-spirit-beasts/story-005-spirit-insect-colonies-care-and-devouring-evolution.md`, `production/epics/m1-spirit-beasts/story-007-succession-holding-death-release-and-save-roundtrip.md`, `production/epics/m1-spirit-beasts/story-008-game-session-actions-and-game-query-beasts.md`
