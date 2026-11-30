# Story 002: Tier-1 Shelves, `restock_raw` Hub Floor & Rule 18 `shelf_protected` Par Manuals

> **Epic**: Two-Tier Market, Periodic Auctions & Macro Economy Sinks (`m1-market-economy`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/gdd/market.md` (Rules 3–5, Formulas F3, `AC-MK-01`, `AC-MK-02`, `AC-MK-05a`, `AC-MK-05b`, `AC-MK-05c`, `AC-MK-06`)
**Requirement**: `TR-sim-001`, `TR-world-003`, `TR-config-001`, `TR-session-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0002: Random Streams`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`, `ADR-0014: World Scale, Tick Order & Simulation Budget`
**ADR Decision Summary**: Stocking draws strictly from per-life keyed RNG (`mkt_stock:%d:%s:%d` with `game_seed`, zero `session.rng` draws, never inside `GameQuery`), runs at deterministic session/rollover trigger points after `_check_secret_realm_transitions()`, and tracks Rule 18 `shelf_protected: true` par manuals in `w_meta["par_manual_ids"]` with `O(1)` seasonal checks.
**ADR Version**: `2026-11-29` (`ADR-0002`, `ADR-0006`, `ADR-0012`, `ADR-0014`)

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Plain `RefCounted` GDScript using `RandomNumberGenerator`, `RngUtils.stable_hash()`, and `WorldDB` secondary indexes (`db.items_of()`, `db.set_owner()`). No post-cutoff APIs; keep hot loops typed (`Array[Dictionary]`/`int`/`float`) and never call Godot global `rand*()` or `Array.pick_random()`.

**Control Manifest Rules (this layer)**:
- Required: Seed order-free per-life shelf rolls with `RngUtils.stable_hash("mkt_stock:%d:%s:%d" % [game_seed, place_id, year])` (`ADR-0002`); keep `GameQuery` reads strictly side-effect-free (`ADR-0006`); read `by_place_kind` and shelf knobs from frozen `GameData` (`ADR-0012`); move items strictly via `db.set_owner()` (`ADR-0014`).
- Forbidden: Never call `randi()`/`randf()`/`Array.shuffle()`/`Array.pick_random()` or `RngUtils.stable_hash(s) % N` (`ADR-0002`); never run `ensure_stock` inside `GameQuery` (`ADR-0006`); never scan `all("items")` across ~200k items per season to check Rule 18 manuals (`ADR-0014`); never tag Rule 18 manuals `reserved: true` (collides with `sealing_job == null` orphan sanitizer).
- Guardrail: `WorldTicker` `S7` Economy/Market `<= 8 ms` mean (`ADR-0014`).

---

## Acceptance Criteria

*From GDD `design/gdd/market.md` (Rules 3–5, F3, `AC-MK-01`, `AC-MK-02`, `AC-MK-05a`, `AC-MK-05b`, `AC-MK-05c`, `AC-MK-06`), scoped to this story:*

- [x] **AC-1 (`restock_raw` Breakthrough Filter, `m.primary_market_place_id` Visibility Floor, & `w_place` Normalization — `AC-MK-01`, `AC-MK-05b`):** On-continent `Market.restock_raw()` clears only non-`shelf_protected` non-`reserved` `herb`/`material` views when `place.shelf_season != m.season`, filters `breakthrough_main_herbs(gd)` (`hoang_tinh_sam`, `kim_tuy_qua`, `anh_tam_lien`, `hoa_than_qua`) **strictly BEFORE** applying the `m.primary_market_place_id` primary-hub visibility floor (`units = maxi(1, units)` when `float(pool[g]) >= unit_value` and `place_id == m.primary_market_place_id`, resolved deterministically in `WorldEconomy._sync_regions()` as `m.hub_place_id` if `hub.market == true` else highest-`w_place` `place.market == true` settlement in `m.id` tie-broken by Euclidean distance to `m.hub_tile` then `place_id` asc, with lazy fallback in `restock_raw()`), uses `w_place["market"] = 3`, normalizes unknown `place.kind` weight to `1.0` in BOTH `restock_raw` and `_place_demand`, caps mature herbs at `herb_max = 6` and materials at `material_max = 20`, omits unshelved goods (`pool[g] < unit_value`), and never mutates `pool[g]`.
- [x] **AC-2 (Settlement-Tiered Yearly Tier-1 Shelves, Exclusions, & Keyed RNG — `AC-MK-02`, `AC-MK-05a`):** `Market.ensure_stock()` uses `assets/data/session_actions.json` `market.by_place_kind` across all 7 settlement kinds (`village` `T0–T1`, `town`/`sect_hall`/`minor_seat` `T0–T2`, `market`/`city` `T0–T3`, `great_seat` `T0–T4`, retiring legacy `realm_index` scaling, `stock_breakthrough_pill_chance`, and dead `stock_seed_types`), maps pill tiers via `CraftEconomy.tier_of(gd, float(r.price)) - 1` with downward empty-tier fallback, spawns both `tier_mode == "scaled"` (at rolled tier `t`) and `tier_mode == "fixed"` (`fixed_tier == t`) talismans, caps ordinary-stall rolled gear strictly at `T0–T1, grade <= 2`, excludes `diagram_manual` `"truong_xa"`, spawns `0` Tier-2 gear/named/unique/breakthrough pills/permanent `max_uses` pills/`pha_canh`/`suc_dia`/*Phù Bảo*/`r >= 3` storage rings/herb seeds/Grade 2–3 blueprints/living beasts on ordinary stalls, skips unpopulated optional sub-pools cleanly, and draws exclusively from `RngUtils.stable_hash("mkt_stock:%d:%s:%d" % [game_seed, place_id, year])` (distinct across `game_seed`, bit-identical for same `(game_seed, place_id, year)`, `0` `session.rng` draws).
- [x] **AC-3 (Deterministic Trigger Points, Post-Secret-Realm Ordering, & Off-Continent Fallback — `AC-MK-05c`):** `ensure_stock` triggers on `new_game`, `rebirth`, `succeed_heir()`, `travel()`, `teleport()` (after `player.location_id = dest_id`), `blink()` (after `player.location_id = dest_id`), and inside `GameSession._pass_season()` strictly **after `_check_secret_realm_transitions()`** (so raw views see new `m.season` and secret-realm ejections to a market gate are stocked immediately). `GameQuery.market_view` never invokes `ensure_stock` or mutates `WorldDB`. Off-continent (`db.count(WorldEconomy.TABLE) == 0`) spawns `6` herbs (`rarity <= 4`, `0` breakthrough main herbs) and `4` materials (`rarity <= 2`, `qty ∈ [1, 3]`).
- [x] **AC-4 (Rule 18 `shelf_protected: true` Par Manuals & `S7` Performance Budget — `AC-MK-06`):** `stock_guaranteed` places all 15 single-element par manuals (`CF/NS/DT × 5 elements`) at matching-element `great_seat`s (lexicographic Open fallback) with `shelf_protected: true` and `reserved == false`, tracked in `w_meta["par_manual_ids"]`. Unbought copies purchase at Tier-1 F1 `P_buy` (clearing `shelf_protected` and stamping `shelf_origin: true` + `market_bought: true`), survive Save/Load's `sealing_job == null` sanitizer and yearly `ensure_stock`, cannot be bought/bartered/looted by NPCs, do not duplicate while non-destroyed in `WorldDB` (including Lost after heirless death), respawn once if `destroyed_year` is set, and relocate seasonally via `db.set_owner` (logging a non-blocking News chronicle line naming the destination Open market) if their seat is destroyed, `Closed`, or `Embargoed` to the player. Per-season Rule 18 `w_meta["par_manual_ids"]` check + `restock_raw` stays inside `WorldTicker` `S7 <= 8 ms` mean (`< 0.5 ms` per market place).

---

## Implementation Notes

*Derived from ADR-0002, ADR-0006, ADR-0012, ADR-0014, and `design/gdd/market.md` Open Question #3(a,b,h):*

- **`WorldEconomy._sync_regions()` (`src/gameplay/economy/world_economy.gd`):** Compute and persist `m["primary_market_place_id"]` deterministically on every market record (`m.hub_place_id` if `hub.market == true`, else highest-`w_place` `place.market == true` settlement in `m.id`, tie-broken by shortest Euclidean distance to `m.hub_tile` then `place_id` asc); add lazy fallback computation in `Market.restock_raw()` when reading older saves.
- **`Market.restock_raw()` & `_place_demand()` (`src/gameplay/economy/market.gd`):** Filter `breakthrough_main_herbs(gd)` **strictly before** applying `if float(pool[g]) >= v and place_id == primary_id: units = maxi(1, units)`. Normalize unknown `place.kind` fallback weight to `1.0` in both `restock_raw` and `_place_demand`, and ensure `w_place["market"] = 3` from `economy.json`.
- **`Market.ensure_stock()` & `assets/data/session_actions.json`:** Replace flat `stock_*` + `realm_index` scaling with `market.by_place_kind` (`village`, `town`/`sect_hall`/`minor_seat`, `market`/`city`, `great_seat`), `common_gear_max_tier: 1`, `common_gear_max_grade: 2`, and `stock_talisman_qty_max: 3`; remove `stock_breakthrough_pill_chance` and `stock_seed_types`. Seed local `RandomNumberGenerator` via `RngUtils.stable_hash("mkt_stock:%d:%s:%d" % [game_seed, place_id, year])` (never `session.rng`). Use defensive `.get()` defaults when reading talisman `tier_mode`/`fixed_tier`/`requires_pattern`/`market_shelved` and skip empty optional sub-pools cleanly.
- **`Market.stock_guaranteed()` & Seasonal Relocation:** Run fixed-world seedless placement at worldgen (`world_builder.gd`), saving the 15 item IDs in `w_meta["par_manual_ids"]`. At season start (`GameSession._pass_season` after `_check_secret_realm_transitions()`), inspect only those 15 IDs via `db.get_record("items", id)` (`O(15)`), checking `destroyed_year` and seat Open/Embargo/Closed status, relocating via `db.set_owner()` and appending a non-blocking News chronicle line.
- **Session Trigger Wiring (`src/gameplay/session/game_session.gd`):** Call `Market.ensure_stock()` at `new_game`, `rebirth`, `succeed_heir()`, `travel()`, `teleport()` (after `player.location_id = dest_id`), `blink()` (after `player.location_id = dest_id`), and `_pass_season()` after `_check_secret_realm_transitions()`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 003: Tier-1 pricing formulas (F1), `buy_bulk`/`sell_bulk`, *Phù Bảo* collector resale, and Embargo/Cargo/Look-only refusal guards.
- Story 004: Tier-2 Pavilion Desk Showcase auto-generation (`mkt_showcase`) and Pawn liquidity caps.
- Story 009: `MarketWindow` UI rendering of `Rule 18` badges and shelf rows.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/economy/market.gd`
- `src/gameplay/economy/world_economy.gd`
- `src/gameplay/world/world_builder.gd`
- `src/gameplay/session/game_session.gd`
- `assets/data/session_actions.json`
- `tests/unit/economy/market_tier1_stock_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: Non-vacuous `restock_raw` breakthrough herb filter, `primary_market_place_id` visibility floor, and unknown-kind `1.0` fallback
  - Given: Sub-case (a) seeding all 4 `breakthrough_main_herbs` plus positive-control `ngung_khi_thao` at `pool[g] >= max(250, ceil(tot_w) + 1) * unit_value` across `m.primary_market_place_id`, `market` (`w=3`), `city` (`w=8`), and synthetic `kind = "outpost"`; Sub-case (b) seeding `yeu_hon_tinh` (`v = 180`) and `hoang_tinh_sam` at `pool[g] == unit_value` (with `share * pool[g] < v`) in a large market (`lac_ha`, `share = 3.36%`)
  - When: Running `Market.restock_raw()` and `Market._place_demand()`
  - Then: Zero breakthrough main herbs spawn on ANY shelf in either sub-case (including `primary_market_place_id`); `yeu_hon_tinh` spawns `1` unit at `primary_market_place_id` and `0` at non-hub settlements in Sub-case (b); `ngung_khi_thao` spawns `>= 1` on `"outpost"` in Sub-case (a); `"market"` uses weight `3`, `"outpost"` uses weight `1.0` in both functions; `pool[g]` is unchanged
  - Edge cases: `pool[g] == unit_value - 0.01` omits the good even at `primary_market_place_id`; older save lacking `m.primary_market_place_id` resolves lazily without error

- **AC-2**: Settlement-tiered yearly shelves across all 7 kinds, exclusions, and `ADR-0002` keyed RNG
  - Given: 50 deterministic `game_seed` values across all 7 settlement kinds (with injected `T2–T4` repeatable pill fixture recipes if `#15` recipes are not yet merged)
  - When: Running `Market.ensure_stock()` and recording `session.rng.state` before and after
  - Then: Consumable max tiers match `1/2/3/4`; `CraftEconomy.tier_of - 1` yields `T0` pills; both scaled and fixed talismans appear; rolled gear is strictly `T0–T1, grade <= 2`; `village` has `0` manuals/blueprints/diagrams/patterns/pouches/eggs/broods; no `"truong_xa"`, breakthrough pills, `max_uses` pills, `pha_canh`, `suc_dia`, *Phù Bảo*, `r >= 3` rings, seeds, or Tier-2 gear ever spawn; `session.rng.state` is untouched; distinct `game_seed` produces distinct shelves while repeat `(game_seed, place_id, year)` is bit-identical
  - Edge cases: Empty optional sub-pool (`beast_egg`/`talisman_pattern`) skips cleanly with `0` spawns and zero error

- **AC-3**: Trigger points (`new_game`/`rebirth`/`succeed_heir`/`travel`/`teleport`/`blink`/`_pass_season`) and off-continent fallback
  - Given: A live `GameSession` exercising each movement/rollover path including a closing secret realm ejecting the player to a market gate, plus an off-continent DB (`db.count(WorldEconomy.TABLE) == 0`)
  - When: Executing each trigger and reading `GameQuery.market_view`
  - Then: Target market is stocked immediately after every trigger; `_pass_season` refreshes raw pool views on the new `m.season`; `GameQuery.market_view` leaves `to_dict()` and `session.rng` bit-identical; off-continent spawns `6` herbs (`rarity <= 4`, `0` breakthrough main herbs) and `4` materials (`rarity <= 2`, `qty ∈ [1, 3]`)
  - Edge cases: `teleport()` / `blink()` into a non-market place (`place.market == false`) skips stocking cleanly

- **AC-4**: Rule 18 `shelf_protected: true` 15 par manuals, sanitizer immunity, NPC ban, and seasonal relocation
  - Given: 5 newly generated worlds checked across a Save/Load cycle (`sealing_job == null`), yearly `ensure_stock`, NPC trade/loot attempts, heirless player death (leaving manual Lost), `destroyed_year` marking, and seat Embargo/Closed transitions
  - When: Advancing seasons and verifying `w_meta["par_manual_ids"]`
  - Then: All 15 manuals spawn with `shelf_protected: true, reserved: false`; unbought purchase uses Tier-1 F1 `P_buy`, clears `shelf_protected`, and sets `shelf_origin: true, market_bought: true`; survive sanitizer and yearly clears; NPCs cannot acquire them; Lost non-destroyed copy does not duplicate; `destroyed_year` spawns 1 replacement; Embargoed/Closed seat relocates via `db.set_owner` next season with a News chronicle line; total step runs in `< 0.5 ms` per place
  - Edge cases: All seats in starting province Embargoed falls back cleanly to nearest continental Open market

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/economy/market_tier1_stock_test.gd` — must exist and pass

**Status**: [x] Passed — Godot 4.7.1 GdUnit4 (`2026-11-30`, report `reports/report_763/`):
- `tests/unit/economy/market_tier1_stock_test.gd`: **4/4 PASSED** (0 errors, 0 failures, 0 orphans; AC-4 benchmark: `0.471 ms/place` < `0.5 ms` budget over 7 primary hubs × 10 iterations)
- `tests/unit/economy/market_stock_test.gd`: **5/5 PASSED** (0 errors, 0 failures, 0 orphans)
- `tests/unit/economy/market_shop_test.gd`: **8/8 PASSED** (0 errors, 0 failures, 0 orphans)
- `tests/unit/economy/world_economy_test.gd`: **6/6 PASSED** (0 errors, 0 failures, 0 orphans)
- `tests/integration/beasts/supply_market_and_beast_pen_test.gd`: **4/4 PASSED** (0 errors, 0 failures, 0 orphans)
- **Total**: **27/27 PASSED** across all 5 suites.

---

## Dependencies

- Depends on: `production/epics/m1-market-economy/story-001-worlddb-auctions-table-and-option-a-appraisal-foundation.md`
- Unlocks: `production/epics/m1-market-economy/story-003-tier1-pricing-anti-arbitrage-bulk-and-access-guards.md`
