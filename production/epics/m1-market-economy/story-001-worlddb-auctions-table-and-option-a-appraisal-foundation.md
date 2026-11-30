# Story 001: WorldDB `"auctions"` Table, `SAVE_VERSION = 3` Round-Trip & Option A Appraisal Foundation

> **Epic**: Two-Tier Market, Periodic Auctions & Macro Economy Sinks (`m1-market-economy`)
> **Status**: Done
> **Layer**: Foundation
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/gdd/market.md` (Rules 9–10, Formulas F6, `AC-MK-08d`, `AC-MK-12a`, Open Questions #2–#3)
**Requirement**: `TR-save-001`, `TR-save-002`, `TR-save-003`, `TR-save-004`, `TR-config-001`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0011: Save Format & WorldDB Persistence`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`, `ADR-0002: Random Streams`, `ADR-0008: Provinces as World Records`
**ADR Decision Summary**: Adds the 21st `WorldDB` table (`"auctions": "c"`) under hybrid `SAVE_VERSION = 3` with additive default migrations and JSON-normalized deep-equal round-trips, while compressing `#13` `grade.value_mult` (`Option A`) through frozen `DataRegistry`/`GameData` so `ItemFactory.value_of` and `V_appraised` share one single source of truth across all 10 Tier-2 kinds.
**ADR Version**: `2026-11-29` (`ADR-0011`, `ADR-0012`, `ADR-0002`, `ADR-0008`)

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `FileAccess.store_string()` / `store_var()` return `bool` in Godot 4.4+ (check alongside `flush()` and `get_error() == OK`); `Dictionary.duplicate(true)` is verified clean for pure-JSON trees on Godot 4.7.1; `make_read_only()` is shallow so `DataRegistry.freeze()` walks post-order; cast JSON-loaded integer keys/fields (`fire_season`, `reserve`, `reserved_listing_fee`, `hammer`) back to `int` after `JSON.parse()`.

**Control Manifest Rules (this layer)**:
- Required: Persist all 20 baseline tables plus Phase C2 21st table `"auctions": "c"` and `_next_id` under `SAVE_VERSION = 3` with additive idempotent defaults (`ADR-0011`); route all reads of `assets/data/*.json` through frozen `DataRegistry`/`GameData` (`ADR-0012`); route owner moves strictly through `db.set_owner()` (`ADR-0014`).
- Forbidden: Never bump to `SAVE_VERSION = 4` for additive fields (`ADR-0011`); never mutate `owner_id` in place on a live `WorldDB` `Dictionary` before `put()` (`ADR-0014`); never open `res://assets/data/*.json` via `FileAccess` outside `data_registry.gd` (`ADR-0012`); never use Godot `roundf()`-vs-Python banker's rounding ambiguously (use `int(floor(x + 0.5))` `round_half_up`).
- Guardrail: Off-main-thread Save/Load `<= 2.0 s` p95 with uncompressed JSON snapshot `<= 25 MiB` (`ADR-0011`); `DataRegistry.freeze()` `< 5 ms` (`ADR-0012`).

---

## Acceptance Criteria

*From GDD `design/gdd/market.md` (Rules 9–10, F6, `AC-MK-08d`, `AC-MK-12a`), scoped to this story:*

- [x] **AC-1 (21st `WorldDB` Table `"auctions": "c"` & `SAVE_VERSION = 3` Additive Round-Trip):** `WorldDB.TABLES` adds `"auctions": "c"` (21st table, avoiding collision with `"event_stories": "a"`). Loading an existing `SAVE_VERSION = 3` save without `"auctions"` initializes an empty `"auctions"` table and `"c"` counter via additive migration without bumping `SAVE_VERSION`; saving and reloading a world containing `"auctions"` records (with `String` keys, integer fields `fire_season`, `reserve`, `reserved_listing_fee`, `hammer`, and persisted `eval_cache`), `w_meta["par_manual_ids"]`, and items owned by `"showcase:<place_id>"`, `"vault:<place_id>"`, and `"claim:<place_id>:<player_id>"` round-trips deep-equal under JSON-normalized numeric equivalence, and `ItemRarity.decay_lost` never decays items whose `owner_id` begins with `"claim:"`, `"showcase:"`, `"vault:"`, or `"auction:"`.
- [x] **AC-2 (Option A `grade.value_mult`, `round_half_up()`, `ItemSets.set_of()`, & `V_appraised` Monotonicity — `AC-MK-12a`):** `assets/data/items_artifacts.json` compresses `grade.value_mult` to `[1.0, 1.35, 1.9, 2.8, 4.0]`, `ItemFactory` uses `round_half_up(x) = int(floor(x + 0.5))` on rolled/named artifact valuation, `ItemSets.set_of(gd, named_id)` reverse-indexes `assets/data/items_sets.json`, `ItemFactory.diagram_manual` stamps `diagram_manual_base_value[grade]` (`[40, 200, 1200, 6000, 30000]`), `ItemFactory.talisman(id, qty, tier)` supports scaled/fixed tiers, and `V_appraised` returns valid positive integers across all 10 Tier-2 kinds (`tier2_class_mult = [1.00, 1.20, 1.45]`). At `p_loc = 1.0, sf = 1.0`: (1) across all 22 bases × `T0–T1`, `G3` Pawn (`0.55×`) `>=` max-mod `G2` Sell (`0.792×`), `G3` Showcase (`1.80×`) `>` standard `G2` Buy (`1.50×`), and `V_appraised(b, T_i, G4) < V_appraised(b, T_{i+1}, G0)` for `i = 0..3`; (2) across all 25 `(tier × grade)` rolled artifacts under pinned `#16` parameters (`rho = 1.0, fc <= 0.24, p_crit = 0.225`), Unbound Custom Forging satisfies `E[Pawn EV] < attempt cost`, and `1.80×` Showcase strictly exceeds single-attempt `fc = 0` Bound Named Forging cost on all auto-spawnable `T2–T3` `G2` templates; and (3) Unique `T3 G4` *Phi Kiếm* (`base = 20`) evaluates to `V_appraised == 46,400` without set and `53,360` with set (handling `affixes == []` cleanly).
- [x] **AC-3 (8-Key `add_or_merge`, Tier-2 `qty == 1` Splitting, & 7-Kind Market Enablement — `AC-MK-08d`):** `Market.add_or_merge` merges stackable items (`pill`, `material`, normal `talisman` with `is_phu_bao != true`, `artifact_blueprint`) only when all 8 keys `(kind, template, quality, tier, grade, bound, reserved, origin_market)` match, and never merges `is_phu_bao`, `artifact`, `herb`, `cong_phap`, `diagram_manual`, `talisman_pattern`, `storage`, `beast_egg`, `insect_brood`, or `treasure`. A shared Tier-2 split helper atomically splits exactly `qty == 1` unit (decrementing source stack by `1` and inserting a clean `qty = 1` record via `db.add("items", ...)`) when a stacked Tier-2 item (`max_uses` `pill` or `grade >= 2` `artifact_blueprint` with `qty = 3`) enters any Tier-2 channel, leaving `qty = 2` untouched. `assets/data/world_generation.json` enables `"market": true` for all 7 market settlement kinds (`village`, `town`, `sect_hall`, `minor_seat`, `market`, `city`, `great_seat`).
- [x] **AC-4 (Performance & Persistence Budget):** Saving and reloading a 5,000-cultivator world snapshot with `"auctions"` populated completes within `<= 2.0 s` p95 off the main thread with uncompressed JSON size `<= 25 MiB` (`TR-save-004`), and `ItemSets.set_of()` lookup runs in `O(1)` (`< 0.05 ms` after reverse-index build).

---

## Implementation Notes

*Derived from ADR-0011, ADR-0012, ADR-0002, and `design/gdd/market.md` Open Questions #2–#3:*

- **21st Table (`src/gameplay/world/world_db.gd`):** Add `"auctions": "c"` to `WorldDB.TABLES` (`world_db.gd:31–34`). In `WorldDB.from_dict()`, default missing `"auctions"` table / `_next_id["auctions"]` to `{}` / `1` so existing `SAVE_VERSION = 3` saves load cleanly with zero version bump (`ADR-0011`). Cast auction record integer fields (`fire_season`, `reserve`, `reserved_listing_fee`, `hammer`) via `int(...)` on read/deserialization.
- **Claim/Escrow Non-Decay (`src/gameplay/items/item_rarity.gd`):** Verify `ItemRarity.decay_lost` strictly matches bare `"<place_id>"` owners and never sweeps `"claim:"`, `"showcase:"`, `"vault:"`, or `"auction:"` prefixed owners.
- **Option A Valuation & Reverse Set Index:** Update `assets/data/items_artifacts.json` `grade.value_mult` to `[1.0, 1.35, 1.9, 2.8, 4.0]`. In `src/gameplay/items/item_factory.gd` (`:147, :173`), replace `int(...)` truncation with `int(floor(x + 0.5))` (`round_half_up`), stamp `"value": diagram_manual_base_value[grade]` (`[40, 200, 1200, 6000, 30000]`) in `ItemFactory.diagram_manual()`, add optional `tier` parameter to `ItemFactory.talisman(id, qty, tier)` (reading `tier_mode`/`fixed_tier`/`requires_pattern`/`market_shelved` via defensive `.get()` defaults), and support `storage` (`rarity 1–6`) and `beast_egg`/`insect_brood` in `ItemFactory.value_of()`. Create pure `RefCounted` `src/gameplay/items/item_sets.gd` (`ItemSets.set_of(gd, named_id)`) caching a reverse map over `assets/data/items_sets.json` keyed by `gd.get_instance_id()` without mutating frozen `gd`.
- **Reference Appraisal (`V_appraised`) & Non-Fungible Predicate:** Expose `MarketAppraisal.is_non_fungible(gd, item)` and `MarketAppraisal.v_appraised(gd, item)` (or static helpers on `src/gameplay/economy/market_appraisal.gd`) implementing F6 across all 10 Tier-2 kinds, plus `MarketAppraisal.split_single_unit(db, item)` for `qty == 1` Tier-2 splitting. Add `appraisal` and `auction` config sections to `assets/data/economy.json` and enable `"market": true` for all 7 kinds in `assets/data/world_generation.json`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 002: Tier-1 `restock_raw` hub floor, yearly settlement-tiered `ensure_stock`, trigger points, and Rule 18 par-manual spawning/relocation.
- Story 003: Tier-1 F1 pricing, anti-arbitrage bounds, `buy_bulk`/`sell_bulk`, *Phù Bảo* collector resale, and access/Look-only guards.
- Story 004–006: Pavilion Desk Pawn/Showcase, Direct NPC Barter, and Periodic Auction scheduling/bidding/settlement.
- Story 008: Re-running full 400-season `world_sim.gd` macro sink calibration under Option A.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/world/world_db.gd`
- `src/gameplay/items/item_factory.gd`
- `src/gameplay/items/item_rarity.gd`
- `src/gameplay/items/item_sets.gd` (new)
- `src/gameplay/economy/market_appraisal.gd` (new)
- `src/gameplay/economy/market.gd`
- `assets/data/items_artifacts.json`
- `assets/data/economy.json`
- `assets/data/world_generation.json`
- `tests/integration/economy/market_auctions_save_foundation_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: 21st `WorldDB` table `"auctions": "c"`, `SAVE_VERSION = 3` additive round-trip, and non-decay prefixes
  - Given: A populated `WorldDB` containing `"auctions"` records (with `fire_season`, `reserve`, `reserved_listing_fee`, `hammer`, `eval_cache`), `w_meta["par_manual_ids"]`, and items owned by `"claim:lac_ha:p1"`, `"showcase:lac_ha"`, `"vault:lac_ha"`, and `"auction:c1"`, plus a legacy 20-table `SAVE_VERSION = 3` save dict lacking `"auctions"`
  - When: Serializing via `JSON.stringify(..., "", false, true)`, reloading via `SaveStore` / `WorldDB.from_dict()`, and running `ItemRarity.decay_lost` across 20 seasons
  - Then: Legacy 20-table v3 loads cleanly with empty `"auctions"` table (`SAVE_VERSION == 3`); full 21-table save round-trips deep-equal under JSON-normalized equality with integer fields normalized back to `int`; zero `"claim:"`/`"showcase:"`/`"vault:"`/`"auction:"` items decay
  - Edge cases: Empty `eval_cache`, `reserved_listing_fee == 0`, stringified 64-bit `game_seed`, and retired `SAVE_VERSION = 2` still refused

- **AC-2**: Option A `grade.value_mult`, `round_half_up()`, `ItemSets.set_of()`, and `V_appraised` monotonicity & `#16` parity
  - Given: Loaded `GameData` with Option A `grade.value_mult = [1.0, 1.35, 1.9, 2.8, 4.0]`, all 22 artifact bases, `items_sets.json`, and all 10 Tier-2 item kinds (including Unique `T3 G4` *Phi Kiếm* with `affixes == []`, `storage` `r = 3`, `artifact_blueprint` `g = 2`, `diagram_manual` `g = 2`, `max_uses` pill)
  - When: Evaluating `ItemFactory.value_of()`, `MarketAppraisal.v_appraised()`, and `#16` Unbound/Bound forging cost comparisons at `p_loc = 1.0, sf = 1.0`
  - Then: Zero `T0–T1` `G2 → G3` Pawn/Sell or Showcase/Buy inversions across all 22 bases; `V_appraised(b, T_i, G4) < V_appraised(b, T_{i+1}, G0)` for all `i = 0..3`; `E[Pawn EV] < attempt_cost` across all 25 `(tier × grade)` under `rho = 1.0, fc <= 0.24, p_crit = 0.225`; `1.80×` Showcase `>` `fc = 0` Bound Named Forging cost on all auto-spawnable `T2–T3 G2` templates; Unique `T3 G4` *Phi Kiếm* equals `46,400` (no set) and `53,360` (set); all 10 Tier-2 kinds return `>= 1`
  - Edge cases: Named artifact with `affixes == []`; unknown `named_id` returns `""` from `ItemSets.set_of()`; `diagram_manual` grade 0 returns `40` (never `1`)

- **AC-3**: 8-key `add_or_merge`, Tier-2 `qty == 1` splitting, and 7-kind market enablement
  - Given: Pairs of stackable items differing on each of the 8 keys `(kind, template, quality, tier, grade, bound, reserved, origin_market)`, pairs of non-stackables (`is_phu_bao`, `talisman_pattern`, `storage`, `beast_egg`, `insect_brood`, `artifact`, `herb`, `cong_phap`, `diagram_manual`, `treasure`), and stacks of `qty = 3` `tay_tuy_dan` (`max_uses` pill) and `qty = 3` `grade = 2` `artifact_blueprint`
  - When: Running `Market.add_or_merge` and `MarketAppraisal.split_single_unit(db, item)`, and inspecting `world_generation.json`
  - Then: Only matching 8-key stackables merge; differing-key or non-stackable pairs stay separate; `split_single_unit` returns a new `qty == 1` DB record while leaving `qty == 2` on the original stack; all 7 settlement kinds have `"market": true` in `world_generation.json`
  - Edge cases: `split_single_unit` on `qty == 1` item returns the existing item without creating a duplicate; missing `template` key defaults safely to `""`

- **AC-4**: Persistence size and latency budget
  - Given: A generated 5,000-cultivator world containing 10 populated `"auctions"` records
  - When: Running `GameSession.to_dict()` / `SaveStore.write()` / `SaveStore.read()` / `GameSession.load_dict()` off-thread and benchmarking `ItemSets.set_of()` over 1,000 lookups
  - Then: Save and load each complete within `<= 2.0 s` p95, JSON snapshot size is `<= 25 MiB`, and `ItemSets.set_of()` averages `< 0.05 ms`
  - Edge cases: Re-running `ItemSets.set_of()` after `gd.freeze()` produces zero read-only mutation errors

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/economy/market_auctions_save_foundation_test.gd` — **4/4 PASSED**, 0 errors, 0 failures, 0 orphans (`living = 5,022`, JSON `23.80 MiB <= 25 MiB`, off-thread save `1.284 s <= 2.0 s`, off-thread load `1.370 s <= 2.0 s`, `ItemSets.set_of()` avg `0.00197 ms < 0.05 ms` on frozen `GameData`)
- Regression suites verified on Godot 4.7.1 GdUnit4 (0 errors, 0 failures, 0 orphans across all required suites):
  - `tests/unit/crafting/refining_data_lint_test.gd` (6/6), `refining_success_fuel_knapsack_test.gd` (5/5), `refining_economy_invariants_test.gd` (3/3), `refining_grade_affix_blueprints_test.gd` (4/4), `refining_upgrade_commission_temper_test.gd` (3/3), `talisman_data_catalogue_test.gd` (5/5)
  - `tests/unit/items/` — all 7 suites (50/50)
  - `tests/unit/core/save_store_test.gd` (10/10), `tests/unit/session/save_load_hardening_test.gd` (9/9)
  - `tests/unit/world/world_db_hardening_test.gd` (11/11), `world_db_index_test.gd` (3/3)
  - `tests/unit/economy/` — `economy_rules_test.gd` (15/15), `market_shop_test.gd` (8/8), `market_stock_test.gd` (5/5), `money_ledger_test.gd` (5/5), `trade_goods_test.gd` (6/6), `world_economy_test.gd` (6/6)

**Status**: [x] Verified (2026-11-30)

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/m1-market-economy/story-002-tier1-shelves-restock-raw-and-rule18-par-manuals.md`
