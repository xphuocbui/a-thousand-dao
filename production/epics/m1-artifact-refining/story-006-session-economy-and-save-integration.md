# Story 006: Session Actions, `GameQuery` Facade, `MoneyLedger` Conservation & `SAVE_VERSION = 3` Persistence

> **Epic**: Artifact Refining (Luyện Chế Pháp Bảo) (`m1-artifact-refining`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/gdd/artifact-refining.md` (`#16`, Rules 2, 5–11, `AC-AR-13b`, `AC-AR-15`, `AC-AR-16`)
**Requirement**: `TR-session-001`, `TR-save-001`, `TR-save-002`, `TR-world-003`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0006: GameSession Facade and Frontend Rule`, `ADR-0011: Save Format and WorldDB Persistence`, `ADR-0014: World Scale, Tick Order, and Simulation Budget`, `ADR-0002: Random Streams`
**ADR Decision Summary**: All refining mutations execute as `GameSession` actions (`## Action.` / `## Job.`) off-thread via `BackgroundCall`, while previews read strictly through pure-peek `GameQuery` deep copies (`duplicate(true)`) memoized on `state_revision`; all fuel/commission/furnace/workshop money flows conserve Formula H `|gap| < 1e-6` through `MoneyLedger`; and `SAVE_VERSION = 3` persists all refining/Natal fields with idempotent legacy `nurtured_id` migration.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `Dictionary.duplicate(true)` / `Array.duplicate(true)` pure-JSON deep copies are empirically verified clean on Godot 4.7.1 (`ADR-0006` Probe #1); `FileAccess.store_string() -> bool` + `.tmp`→`.swap` crash-safe writes and `rng.seed` before signed `int64_t` `rng.state` restore are required (`ADR-0011`); MEDIUM risk applies to `BackgroundCall` single-job thread isolation (`ADR-0006`) and `WorldTicker.tick()` / `WorldMoney.season` step ordering (`ADR-0014`).

**Control Manifest Rules (this layer)**:
- Required: Mark every new `GameSession` method `## Action.`, `## Job.`, or `## Read-only.`; return `duplicate(true)` deep copies from stateless `GameQuery` methods memoized strictly in non-serialized `GameSession._read_cache` keyed by `state_revision`; keep `SAVE_VERSION = 3` with additive idempotent migrations and JSON-normalized deep equality; run NPC workshop fuel burn inside `WorldMoney.season` step 4b immediately after `_baskets` from `"pool:<sect_id>"`.
- Forbidden: Never mutate `WorldDB` or `session.rng` in any `GameQuery` / `## Read-only.` call; never pass `"pool:"` under `"refining_commission"` for unheld off-market seats; never bump `SAVE_VERSION` to `4` for additive fields; never run `StatSheet.build()` inside `WorldTicker.tick()`.
- Guardrail: `GameQuery.refining_view()` + `refining_preview()` complete in `<= 50 ms` headless (`<= 16 ms` preview delta); `WorldMoney.season` step 4b keeps `S7` Economy `<= 8 ms` mean; save/load stays `<= 2.0 s` p95 off the main thread.

---

## Acceptance Criteria

*From GDD `design/gdd/artifact-refining.md` (`AC-AR-13b`, `AC-AR-15`, `AC-AR-16`, Rules 2, 5–11) & `design/ux/refining-window.md` Sections 8–9, scoped to this story:*

- [x] **AC-1 (`GameSession` actions, `Discard / Relinquish`, & `ADR-0006` pure-peek `GameQuery` facade — `AC-AR-16`)**: `GameSession` exposes all 1-season refining actions (`custom_forge`, `named_forge`, `tier_raise`, `commission_tier_raise`, `temper_affixes`, `elevate_grade`, `attune_natal`, each running `_pass_season("")` on execution and refreshing ratings when equipped gear changes), 0-season `learn_blueprint(item_id)` (refused on `event_waiting`, allowed at `< 50%` focus), and `0`-LT `discard_bound_artifact(item_id)` restricted strictly to `kind == "artifact" && bound == true` (refusing non-artifact/quest tokens, active quest targets with `"Required by active quest"`, and `event_waiting`, destroying the item on confirm, resetting Natal bond if attuned, and starting `unique_return_years = 50` if `unique == true`); `GameQuery` exposes stateless `refining_view(session)`, `refining_preview(session, cfg)`, and `refining_autofill(session, cfg)` returning deep copies (`duplicate(true)`) memoized in `session._read_cache` by `state_revision`, leaving `session.to_dict()` and `session.rng` byte-identical before and after every read (`<= 50 ms` headless view, `<= 16 ms` preview).
- [x] **AC-2 (Formula I `origin_market`, `MoneyLedger` Formula H conservation `|gap| < 1e-6`, `CraftEconomy` `v_mat[t]` migration, `WorldMoney.season` step 4b, & `AC-RE-51` calibration — `AC-AR-15`)**: Formula I `origin_market` inherits strictly over `V_struct` (ignoring a higher-value low-rarity catalyst `"mkt_bad"` in favor of structural `"mkt_a"`; tied max-value structural stacks from `"mkt_a"` + `"mkt_b"` crafted in `"mkt_c"` yield `"mkt_c"`, shared `"mkt_a"` yields `"mkt_a"`, no local market yields lexicographical `"mkt_a"`); player refining fuel (on-continent AND off-continent `db.count(WorldEconomy.TABLE) == 0`), `earth_fire_furnace` build/raise/upkeep (`cave-abode.md` Rule 14), and Master Commission `1.0×` base fuel route exclusively via `MoneyLedger.player_pay(db, c, "", amount, "burn_craft")`; Master Commission `0.5×` fee routes via `player_pay(..., payee, fee, "refining_commission")` for held (`"sect:<holder_id>"`) and unheld in-market (`"pool:<sect_id>"`) seats, and explicitly via `MoneyLedger.player_pay(db, c, "", fee, "burn_craft")` for on-continent unheld off-market (`market_sect_of == ""`) or off-continent seats (never `"pool:"` under `"refining_commission"`); `CraftEconomy._build_specs()` reads `v_mat[ti]` and `min_rarity[ti]` from `crafting_refining.json` v2 (bridging `refine_0..4 → artifact2..6`); `WorldMoney.season` runs step 4b immediately after `_baskets` burning `Σ (float(m.crafted[cid].get("out", 0.0)) / max(0.1, ps_m)) * base_fuel_rate` from `"pool:<sect_id>"` clamped to pool balance (`AC-RE-29`); `MoneyLedger.season_check().gap` holds `|gap| < 1e-6` with zero negative pools; and `WorldEconomy._calibrate()` (`AC-RE-51`) passes with `v_mat[t]`, the 8 new R2–R4 materials, and `beast2`.
- [x] **AC-3 (Multi-season Step 9b, `succeed_heir()` lazy-to-ticked handoff, `SAVE_VERSION = 3` round-trip, & legacy `nurtured_id` migration — `AC-AR-13b`, `AC-AR-16`)**: Active Natal Treasure increments `natal_seasons` across every elapsed season of `closed_door`, `cultivate(N)`, and `travel` (and adds `0` during rebirth `_advance_world_only`); `GameSession.succeed_heir(heir_id)` materializes Core Formation+ NPC heir lazy fields before player control begins (`heir.natal_seasons = heir.natal_base_seasons` if `natal_paused` else `natal_seasons_eff(heir, season_index())` — e.g. `base=400, anchor=4800, now=4840 → 440` active or `400` paused — resetting `natal_base_seasons = 0` and `natal_anchor_season = -1` so the next Step 9b ticks `440 → 441` cleanly); saving and reloading under `SAVE_VERSION = 3` restores `known_blueprints`, `bound: true` Tier-Raised artifacts, Level 2 `earth_fire_furnace`, and Natal state identically in **both** `natal_paused = false` (`natal_seasons = 12`) AND `natal_paused = true` (`natal_seasons = 12`); and loading a pre-migration save with `nurtured_id` + `nurture_years = 10` on an owned, equipped item migrates to `natal_item_id = nurtured_id`, `natal_seasons = 40`, `natal_paused = false`, clears legacy keys, clamps corrupted negative `nurture_years = -3` to `0`, and sanitizes orphaned `nurtured_id` or `natal_item_id` (missing, unowned, or unequipped) to `""` / `0` / `false` with `+0` `heart_demon` and a load warning log.

---

## Implementation Notes

*Derived from `ADR-0006`, `ADR-0011`, `ADR-0014`, and `design/gdd/artifact-refining.md` Rules 9 & 11:*

- In `src/gameplay/session/game_query.gd`: add `refining_view(session)`, `refining_preview(session, cfg)`, and `refining_autofill(session, cfg)` matching the exact data shapes in `design/ux/refining-window.md` Section 8 (`is_natal` derived from `item_id == c.natal_item_id`, `cap_3_slot_active` strictly keyed on `c.natal_item_id != ""`, `eligible_variants: Array`, `origin_market`, `p_breakdown` from `Breakdown.to_dict()`, `fuel_burn_craft`, `fuel_commission_fee`, `commission_allowed`, `commission_refusal_key`, `embargo_state`, `advisories`, `confirm_reasons`). Cache static/per-revision workbench view data in `session._read_cache` keyed by `session.state_revision` and return `duplicate(true)`.
- In `src/gameplay/economy/world_money.gd`: add `_workshop_fuel(gd, db, money)` immediately after `_baskets(...)` inside `WorldMoney.season(...)`, reading `float(m.crafted[cid].get("out", 0.0))` (NEVER `.s`) divided by `maxf(0.1, CraftEconomy.ps_at(gd, db, m, "artifact", ps))`, multiplied by `base_fuel_rate`, and burning from `"pool:%s" % str(m.sect_id)` via `money.burn(..., "burn_craft")` (or `burn_many`), letting `MoneyLedger` clamp cleanly at the pool balance (`AC-RE-29`).
- In `src/gameplay/world/map_works.gd` / `cave_abode.gd`: confirm `earth_fire_furnace` build, raise, and seasonal upkeep route through `MoneyLedger.player_pay(db, c, "", cost, "burn_craft")` (matching `cave-abode.md` Rule 14).
- In `src/gameplay/session/game_session.gd`:
  - Update `load_dict()` additive `SAVE_VERSION = 3` migration pass (after fail-closed `w_meta` validation commits) to migrate legacy `nurtured_id` / `nurture_years` and sanitize orphaned `natal_item_id` against owned, equipped `WorldDB` items.
  - Update `succeed_heir(heir_id)` to materialize lazy NPC Natal tenure before handing control to the player.
  - Ensure `Market` (`src/gameplay/economy/market.gd`) refuses `sell`/`pawn`/`barter`/`consign` on `bound: true` items and breaks Natal bond with `+0` `heart_demon` when an unbound Natal item is sold/given.
- Update `src/gameplay/economy/craft_economy.gd` `_build_specs()` to read `v_mat[ti]` and `min_rarity[ti]` from `crafting_refining.json` v2 and re-verify `WorldEconomy._calibrate()` (`AC-RE-51`).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001–005: Refining JSON schemas, F1–F8 math, W4 Commission logic, and Natal/Cap `#3` combat/slot logic.
- Story 007–008: `RefiningWindow` UI scene/script, cross-window UI controls, and retained visual/accessibility screenshots.
- M2 (`m2-npc-builds`): Full NPC lazy Natal tenure initialization and `BuildGenerator.sync_natal_pause()` during S8/S8b/S9 (Story 006 implements only the `succeed_heir()` consumer handoff on any record carrying `natal_base_seasons`/`natal_anchor_season`).

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/session/game_session.gd`
- `src/gameplay/session/game_query.gd`
- `src/gameplay/crafting/refinery.gd`
- `src/gameplay/economy/world_money.gd`
- `src/gameplay/economy/market.gd`
- `src/gameplay/world/cave_abode.gd`
- `src/gameplay/combat/ranking/rating_service.gd`
- `tests/integration/crafting/refining_session_economy_save_test.gd` (new)
- *(Verified already compliant without edits: `src/gameplay/economy/craft_economy.gd`, `src/gameplay/economy/world_economy.gd`, `src/gameplay/economy/money_ledger.gd`, `src/gameplay/world/map_works.gd`)*

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: `GameSession` actions, `discard_bound_artifact`, and `ADR-0006` pure-peek `GameQuery`
  - Given: Active `GameSession` with materials, known/unknown blueprints, an equipped Tier 1 sword, a `bound: true` non-quest artifact, a `bound: true` quest token, and a `bound: true` artifact referenced by an active quest stage
  - When: Calling `GameQuery.refining_view(session)`, `GameQuery.refining_preview(session, cfg)`, and `GameQuery.refining_autofill(session, cfg)`, then mutating the returned dictionaries; and invoking `discard_bound_artifact` on all three bound items plus under `event_waiting`
  - Then: `session.to_dict()` and `session.rng.state` are byte-identical before and after all `GameQuery` reads; mutating returned dictionaries does not affect subsequent calls; `discard_bound_artifact` succeeds ONLY on the non-quest `bound: true` artifact (destroying it at `0` LT, noting `unique_return_years = 50` if unique, resetting Natal if attuned) and refuses the quest token, active-quest artifact, and `event_waiting`
  - Edge cases: `GameQuery.refining_view` + `refining_preview` complete in `<= 50 ms` / `<= 16 ms` on a 200-item inventory

- **AC-2**: Formula I `origin_market`, `MoneyLedger` Formula H conservation, `WorldMoney.season` step 4b, and `AC-RE-51` calibration
  - Given: Continent session with markets, active `CraftEconomy` artifact output, a pool with balance `< workshop_fuel` (testing `AC-RE-29` clamp), an off-continent session (`db.count(WorldEconomy.TABLE) == 0`), and Master Commission seats (held, unheld in-market, and on-continent unheld off-market `market_sect_of == ""`)
  - When: Executing Named Forge with structural `"mkt_a"` (`150`) + catalyst `"mkt_bad"` (`200`), tied structural stacks in `"mkt_c"` / no-market, on/off-continent player forging, all three Commission seat variants, `earth_fire_furnace` build/raise/upkeep, `WorldMoney.season`, and `WorldEconomy._calibrate()`
  - Then: Formula I sets `"mkt_a"` (ignoring catalyst) and breaks ties to `"mkt_c"` / shared / lexicographical; all player fuel, furnace costs, and unheld off-market Commission fees book under `"burn_craft"` (never `"pool:"` under `"refining_commission"`); `WorldMoney.season` step 4b burns from `"pool:<sect_id>"` clamped to pool balance (`>= 0`); `MoneyLedger.season_check().gap` satisfies `|gap| < 1e-6` in every run; and `WorldEconomy._calibrate()` passes with `v_mat[t]` and `beast2`
  - Edge cases: Off-continent player fuel deducts `c.linh_thach` cleanly without attempting continent pool burns

- **AC-3**: Multi-season Step 9b, `succeed_heir()` materialization, `SAVE_VERSION = 3` round-trip, and legacy `nurtured_id` migration
  - Given: Active session with Natal Treasure across `closed_door`, `cultivate(3)`, `travel`, and rebirth `_advance_world_only`; a Continue-mode CF+ heir with `natal_base_seasons=400, natal_anchor_season=4800` at `now_season=4840` (both `natal_paused=false` and `natal_paused=true`); a `SAVE_VERSION = 3` save in both `natal_paused=false` and `natal_paused=true`; and legacy saves with valid `nurtured_id` (`nurture_years=10`), negative `nurture_years=-3`, and orphaned `nurtured_id` / `natal_item_id`
  - When: Advancing multi-season actions, calling `succeed_heir()`, saving/reloading, and loading legacy/orphaned saves
  - Then: Multi-season actions tick Step 9b every elapsed season while `_advance_world_only` adds `0`; `succeed_heir()` materializes `440` (active) / `400` (paused) and clears lazy fields (`0`, `-1`) so the next Step 9b ticks `440 → 441`; `SAVE_VERSION = 3` round-trip restores `known_blueprints`, `bound: true`, `earth_fire_furnace`, and both `natal_paused` states identically; legacy valid save migrates to `natal_seasons=40` and clears legacy keys, negative clamps to `0`, and orphans sanitize to `""`/`0`/`false` with `+0` `heart_demon` and a warning log
  - Edge cases: Loading a migrated save a second time is idempotent (`natal_seasons` stays `40`, not re-multiplied)

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/crafting/refining_session_economy_save_test.gd` — must exist and pass

**Status**: [x] Passed (GdUnit4 headless, Godot 4.7.1, 0 errors, 0 failures, 0 orphans):
- `tests/integration/crafting/refining_session_economy_save_test.gd`: **9/9 PASSED** (`GameQuery.refining_view = 32.06 ms` ≤ 50 ms, `GameQuery.refining_preview = 3.08 ms` ≤ 16 ms on 201-item inventory)
- `tests/unit/crafting/refining_natal_bond_test.gd`: **11/11 PASSED**
- `tests/unit/crafting/refining_data_lint_test.gd`: **6/6 PASSED**
- `tests/unit/crafting/refining_economy_invariants_test.gd`: **3/3 PASSED**
- `tests/unit/crafting/refining_grade_affix_blueprints_test.gd`: **4/4 PASSED**
- `tests/unit/crafting/refining_success_fuel_knapsack_test.gd`: **5/5 PASSED**
- `tests/unit/crafting/refining_upgrade_commission_temper_test.gd`: **3/3 PASSED**
- `tests/unit/economy/money_ledger_test.gd`: **5/5 PASSED**
- `tests/unit/economy/world_economy_test.gd`: **6/6 PASSED**
- `tests/unit/economy/market_shop_test.gd`: **8/8 PASSED**
- `tests/integration/economy/money_conservation_test.gd`: **1/1 PASSED**
- `tests/unit/session/save_load_hardening_test.gd`: **9/9 PASSED**
- `tests/unit/session/session_reads_test.gd`: **23/23 PASSED**
- `tests/unit/ranking/rating_workers_test.gd`: **6/6 PASSED**

---

## Dependencies

- Depends on: `production/epics/m1-artifact-refining/story-001-refining-data-schema-and-furnace-config.md`, `production/epics/m1-artifact-refining/story-002-success-fuel-furnace-and-knapsack.md`, `production/epics/m1-artifact-refining/story-003-custom-grade-affix-and-named-blueprints.md`, `production/epics/m1-artifact-refining/story-004-tier-raising-commissions-and-tempering.md`, `production/epics/m1-artifact-refining/story-005-natal-bond-step9b-and-cap3.md`
- Unlocks: `production/epics/m1-artifact-refining/story-007-refining-window-and-cross-window-ui.md`
