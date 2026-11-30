# Story 004: Tier Raising, Master Commissions (W4), Affix Tempering & Anti-Arbitrage

> **Epic**: Artifact Refining (Luyện Chế Pháp Bảo) (`m1-artifact-refining`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/gdd/artifact-refining.md` (`#16`, Rules 7, 8, 10, Formulas F5, F6, `AC-AR-10`, `AC-AR-11`, `AC-AR-12`, Scenario Warning `W4`)
**Requirement**: `TR-sim-001`, `TR-modifiers-001`, `TR-stats-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0002: Random Streams`, `ADR-0008: Provinces as World Records and the Economy's Unit`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: Tier Raising, Master Commissions, and Tempering consume `session.rng` strictly in `ADR-0002` draw order (`1` draw on Tier Raise/Commission; `roll_success` + unlocked affix draws on Mode A/B); Master Commissions read province/seat `artifact_forge` building levels and enforce `W4` embargo/closed/hostile-sect refusal gates without mutating province state.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: LOW
**Engine Notes**: Pure `RefCounted` GDScript operating on `WorldDB` `Dictionary` records, `StatSheet`, and explicit `RandomNumberGenerator` (`ADR-0002`, `ADR-0008`, `ADR-0013` — LOW risk, zero post-cutoff APIs). Fixed seed lists and control-verified crit seeds are required for Mode B `khi_van` crit-disabled verification.

**Control Manifest Rules (this layer)**:
- Required: Enforce exact `ADR-0002` draw counts (`1` draw for Tier Raise/Commission; `roll_success` + sorted-pool affix draws for Mode A/B with zero `roll_crit`); read seat `artifact_forge` levels from `WorldDB` province/place records (`ADR-0008`); preserve `origin_market`, `maker_id`, and `natal_seasons` across all upgrades/tempers.
- Forbidden: Never destroy, downgrade, unequip, or bind an item on failed Tier Raise, Commission, or Tempering; never allow `is_player == true` to bootstrap `seat_holder_realm_index`; never allow `khi_van` crit to fire on Mode B.
- Guardrail: Each Tier Raise / Commission / Tempering check or execution completes in `< 1 ms`; the exhaustive Formula J fine-grid unit test completes in `< 2 s` under headless gdUnit4.

---

## Acceptance Criteria

*From GDD `design/gdd/artifact-refining.md` (`AC-AR-10`, `AC-AR-11`, `AC-AR-12`, Rules 7–8, F5–F6) & Scenario Warning `W4`, scoped to this story:*

- [x] **AC-1 (Personal Tier Raising, permanent `bound: true` across death, safe failure, & refusals — `AC-AR-10`)**: Personal `tier_raise` on equipped Tier 1 unique sword `bt-fisher-sword` (`base="phi_kiem"`, `base_value=20`, `grade=2`, `power_mult=1.7`, `element="thuy"`, `origin_market="mkt_west"`, `natal_seasons=40`) by a Core Formation refiner (`L=4, Hoa=60`, home furnace L2 → `fuel_cut=17.78%`, `V_struct=675` → `ρ=1.5`, `rho_bonus_pp=+3.24 pp`, `rho_fuel_k=0.0`, plus Water catalyst) computes `fuel_raise = 1,963` LT, awards `140` Khí Đạo XP (`70` on failure), sets `tier = 2` and permanent `bound: true` on success, recomputes `attack`/`defense`/`value` at Tier 2, and preserves `origin_market="mkt_west"`, `maker_id`, `unique`, all modifiers/Effects/arts/set membership, equip slot, and `natal_seasons` (untouched on failure and remaining unbound); refuses `0/0` jewellery (`nhan`/`ngoc_boi`), Tier 4 items, and `base == null` items; and on owner death a `bound: true` artifact stays permanently `bound: true` as Lost at place of death (`ItemRarity.can_decay == false`) and remains lootable/wieldable by a future finder while selling/giving remain refused.
- [x] **AC-2 (Option A Master Refiner Commission, player-excluded `seat_holder_realm_index`, & `W4` Closed/Embargoed/Hostile-Sect refusal gates — `AC-AR-10` + `W4`)**: `commission_tier_raise` at a seat with active `artifact_forge` (`level >= 1`) evaluates Option A Master stats (`L_master = clamp(min_level[t+1] - 2 + forge_level, 0, 9)`, giving `T1→T2` L2 `L_master=4` and `T3→T4` L1..3 `L_master=7/8/9`, `Kim=30, Hoa=20, comp=40, rs=3*forge_level`, player's `rho_bonus_pp`), charges `1.50 × fuel_raise_base` (`3,581` LT on `bt-fisher-sword`: `2,387` base + `1,194` artisan fee), grants `0` Khí Đạo XP, sets `bound: true` on success, and keeps identical safe failure; `seat_max_tier = min(4, max(seat_holder_realm_index, forge_level))` strictly excludes `is_player == true` in Clauses (1)–(2) and requires `location_id == place.id` in Clause (2) (so an `L=0` Hóa Thần player at an unheld/low-realm L1 forge seat with no resident NPC above `realm_index=1` is capped at `seat_max_tier=1`, resolving `2` with a resident R2 NPC at `place.id`, or `0` on an empty unheld seat); AND **`W4` Commission refusal gates** enforce: (1) `Closed` seat refuses **all** players; (2) `Embargoed` (`openness == 0`) refuses **non-members** while allowing **controlling-sect members** (`market.md:47, 220`); (3) `Hostile` (`st <= -30`) refuses the player **regardless of sect membership** (`sects.md:765`); while Personal Tier Raising remains unaffected by seat embargo/hostility.
- [x] **AC-3 (Affix Tempering Modes A & B, rolled jewellery support, Tier-0 `grade_cap` refusal, & non-vacuous `khi_van` crit-disabled proof — `AC-AR-12`)**: Both modes refuse named/unique/signature artifacts (`named != ""`) and require qualifying structural materials only (`V_cat = 0`); Mode A refuses 0-affix items and refuses locking an affix when `affixes.size() <= 1`; on a rolled Tier 2 *Trung* ring (`nhan`, 2 affixes) with 1 affix locked, Mode A preserves the locked affix ID/value verbatim, excludes the locked ID and `exclude_roles` (`liet`/`kien`) from the re-roll pool, preserves `origin_market` and `bound` (`Δvalue == 0`), charges `2.0×` fuel (`1.0×` with `craft:refining`), and leaves the ring intact on failure; Mode B refuses Tier 0 `grade == 2` even at `L=9, avg_r=4.0, rgc=20` (`grade_cap == min(4, 0+2) == 2`); on the Tier 2 ring (`grade=2, grade_cap >= 3`) with live-capped `eff(khi_van) = 150` (`p_crit = 0.225`) and a control-verified `roll_crit < 0.225` seed (proven to crit in an equivalent Custom Forge control run), Mode B elevates strictly to `grade == 3` (never `4`), preserves existing 2 affixes, appends 1 distinct 3rd affix (or 0 without error if a custom pool is exhausted), sets permanent `bound: true`, applies `rho_bonus_pp` with `rho_fuel_k = 0.0`, and preserves `grade == 2` unbound on failure.
- [x] **AC-4 (Anti-arbitrage, telescoping parity, DT affordability, Personal Forge fixtures, & fine-grid Formula J ceiling — `AC-AR-11`)**: Automated property test verifies: (a) Personal Custom Forge, Named Forge, Tier Raise, and Mode B all set `bound: true` (`resale == 0`), and Mode A holds `Δvalue == 0`; (b) Grade-3 *Phi Kiếm* (`base=20`) and `base=25` at `fc=0` hold exact telescoping (`3,564 + 20,196 + 154,440 == 178,200` LT and `4,455 + 25,245 + 193,050 == 222,750` LT), Direct T3 G3 Named (`23,760` / `29,700`) `< 40,000` NA cap, and T3→T4 `Cực` Tier Raise (`210,600` / `263,250`) `< 300,000` DT cap; (c) Direct T4 Personal Custom Forge is strictly cheaper than `T2 Personal + T2→T4 Cực` across all three physically consistent fixtures (`107,180 < 240,284`; `100,657 < 208,402`; `88,268 < 182,753`); and (d) exhaustive fine-grid scan over all reachable Unbound Custom Forging states across Tiers `0..4` holds expected margin `<= 1.50` at `sr_fin = 0.60` (peak `<= 1.48`) and `<= 2.00` at `0.792` (peak `<= 1.96`, `< 2.5` everywhere), completing in `< 2 s`.

---

## Implementation Notes

*Derived from `ADR-0002`, `ADR-0008`, `ADR-0013`, `design/gdd/artifact-refining.md` Rules 7–8, and `W4`:*

- Implement `Refinery.seat_commission_status(c, place_id) -> Dictionary` returning `{allowed, refusal_reason, forge_level, seat_max_tier, seat_holder_realm_index, embargo_state, is_member, standing}` so both `commission_tier_raise` and `GameQuery.refining_view` share a single authoritative W4 gate evaluator.
- Check the three W4 predicates in deterministic order once `forge_level >= 1` is confirmed:
  1. Seat/market closed (`closed == true` / closed state per `market.md:47`) → refuse ALL players (`"seat_closed"`).
  2. Holding sect hostility (`standing <= -30` per `sects.md:765`) → refuse player REGARDLESS of membership (`"sect_hostile"`).
  3. Seat embargoed (`openness == 0` per `market.md:47, 220`) → refuse if `not is_controlling_sect_member` (`"seat_embargoed"`), allow if member.
- Compute `seat_holder_realm_index` via `WorldDB.living()` / indexed place queries (never scanning dead records): (1) if seat held by active sect (`holder`), max `p.realm_index` over living non-player members (`alive == true`, `is_player == false`, `sect_id == holder_id`); (2) else max `p.realm_index` over living non-player, non-beast residents at `place.id` (`location_id == place.id`); (3) else `0`.
- When Tier Raising or elevating grade via Mode B, recompute `attack`, `defense`, and `value` via `ItemFactory` / `ItemStats` Formulas D while leaving `origin_market`, `maker_id`, `named`, `unique`, `effects`, `arts`, `mods`, `set_id`, and `natal_seasons` untouched.
- Ensure owner-death item-drop handling preserves `bound: true` on dropped Lost artifacts (matching `ItemRarity.can_decay == false`).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 003: Custom Forging grade/affix rolls, `artifact_blueprint` learning, and Named Forging.
- Story 005: Natal Treasure attunement, Step 9b `40 → 41` seasonal tick mechanics, and `W4` Cap `#3` slot gating.
- Story 006: `MoneyLedger.player_pay(..., "burn_craft")` / `"refining_commission"` ledger booking, `GameSession` seasonal wrapper (`_pass_season("")`), and `SAVE_VERSION = 3` persistence.
- Story 007: `RefiningWindow` Tab 3 UI controls and W4 refusal badge rendering.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/crafting/refinery.gd`
- `src/gameplay/items/item_factory.gd`
- `src/gameplay/economy/market.gd`
- `src/gameplay/interaction/interaction_service.gd`
- `src/gameplay/interaction/interaction_rules.gd`
- `tests/unit/crafting/refining_upgrade_commission_temper_test.gd` (new)
- `tests/unit/crafting/refining_economy_invariants_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: Personal Tier Raising (`bt-fisher-sword`), permanent `bound: true` across death, safe failure, and refusals
  - Given: Core Formation refiner (`L=4, Hoa=60`, home furnace L2) holding equipped Tier 1 `bt-fisher-sword` (`origin_market="mkt_west"`, `natal_seasons=40`), Tier 2 structural mass `V_struct=675` + Water catalyst, plus a `0/0` `nhan`, a Tier 4 sword, and a `base == null` item
  - When: Executing `tier_raise` on a success seed, on a failure seed, on each ineligible item, and triggering owner death on the `bound: true` raised sword
  - Then: Success charges `1,963` LT, awards `140` XP, sets `tier=2` and `bound=true`, and preserves `origin_market="mkt_west"`, `maker_id`, `unique`, Effects/arts, and `natal_seasons`; failure consumes mats/fuel, grants `70` XP, and leaves the Tier 1 sword unbound and intact; `0/0` jewellery, Tier 4, and `base == null` refuse with zero mutation; after owner death the sword becomes Lost with `bound == true` and `ItemRarity.can_decay == false`, lootable/wieldable by a finder with selling/giving refused
  - Edge cases: `rho_fuel_k == 0.0` ensures `ρ=1.5` adds `+3.24 pp` success with `0` extra stone fuel surcharge

- **AC-2**: Option A Master Refiner Commission, player-excluded `seat_holder_realm_index`, and `W4` Closed/Embargoed/Hostile gates
  - Given: `L=0` Core Formation cultivator with `bt-fisher-sword` at a Level 2 `artifact_forge` seat, an `L=0` Hóa Thần (`realm_index=4`) player at a Level 1 `artifact_forge` seat with only a `realm_index=1` resident NPC (plus a `realm_index=3` NPC at a different place), and seats configured as `Closed`, `Embargoed (openness == 0)` (tested as non-member AND as controlling-sect member), and `Hostile (st = -30)` (tested as non-member AND as controlling-sect member)
  - When: Evaluating `seat_commission_status` and invoking `commission_tier_raise`
  - Then: Valid L2 seat computes `L_master=4`, charges `3,581` LT (`2,387` base + `1,194` fee), grants `0` XP, sets `tier=2` + `bound=true` on success (`T3→T4` L1..3 verified at `L_master=7/8/9`); Hóa Thần player is refused for Tier 2+ (`seat_max_tier == 1`, resolving `2` when an R2 NPC resides at `place.id` and `0` when empty); `Closed` refuses all; `Embargoed` refuses non-member and allows controlling-sect member; `Hostile (st <= -30)` refuses both non-member and member; Personal Tier Raising stays allowed on embargoed/hostile seats
  - Edge cases: Standing `st = -29` is not hostile (allowed unless closed/embargoed); `st = -30` is hostile (refused)

- **AC-3**: Affix Tempering Modes A & B on rolled weapons/jewellery, Tier-0 `grade_cap`, and non-vacuous crit-disabled check
  - Given: Rolled Tier 2 *Trung* ring (`nhan`, 2 affixes), named artifact (`named != ""`), 0-affix artifact, 1-affix artifact, Tier 0 `grade=2` rolled artifact (`L=9, avg_r=4.0, rgc=20`), and a control-verified `roll_crit < 0.225` seed at `eff(khi_van) = 150`
  - When: Executing Mode A (unlocked, locked without/with `forge_scarred`, fail seed, ineligible targets) and Mode B (Tier 0 `2→3`, Tier 2 ring `2→3` on crit seed and fail seed)
  - Then: Named refuses A & B; 0-affix refuses A; 1-affix refuses lock; Mode A preserves locked affix, never rolls locked ID or `liet`/`kien`, keeps `Δvalue == 0` and unbound, charges `2.0×` (`1.0×` with `forge_scarred`), safe-fails cleanly; Tier 0 Mode B refuses (`grade_cap == 2`); Tier 2 ring Mode B elevates strictly to `grade == 3` (never `4` on the crit-proven seed), keeps 2 affixes + adds 1 distinct 3rd affix, sets `bound=true`, and safe-fails at `grade == 2` unbound
  - Edge cases: Custom modded exhausted affix pool elevates grade with `bound=true` and `0` duplicate affixes without crashing

- **AC-4**: Anti-arbitrage, telescoping parity, affordability caps, Personal Forge dominance, and fine-grid Formula J ceiling
  - Given: `Refinery` formula evaluators over Tiers `0..4`, `base_value 12..25`, continuous `avg_rarity`, `refine_grade_chance 0..20`, `ρ 1.0..4.0`, furnace `L0..L20`, `Hoa=100`, `forge_scarred` off/on, `p_crit=0.50`, `p_succ=0.95`
  - When: Running `tests/unit/crafting/refining_economy_invariants_test.gd`
  - Then: All bound ops set `bound == true`; `T2 Named + T2→T3 + T3→T4 == Direct T4 Named` (`178,200` and `222,750` LT); T3 G3 Named `< 40,000` and T3→T4 `Cực` `< 300,000`; Direct T4 Personal beats `T2 Personal + T2→T4 Cực` on all 3 fixtures (`107,180 < 240,284`, `100,657 < 208,402`, `88,268 < 182,753`); fine-grid Formula J peak stays `<= 1.50` at `0.60` and `<= 2.00` at `0.792` (`< 2.5` everywhere)
  - Edge cases: Interior cap-cliff points (`avg_rarity = min_r + 0.4999`, `rgc = 9.9999 / 19.9999`) are explicitly sampled in the grid

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/crafting/refining_upgrade_commission_temper_test.gd` and `tests/unit/crafting/refining_economy_invariants_test.gd` — must exist and pass

**Status**: [x] Verified (2026-11-30)
- Targeted GdUnit4 (`res://tests/unit/crafting` + `res://tests/unit/items`): **19/19 suites, 130/130 test cases PASSED** (`0 errors, 0 failures, 0 flaky, 0 skipped, 0 orphans`).
- Focused 5-suite refining verification (`refining_upgrade_commission_temper_test.gd` 3/3 PASSED in 1.56s; `refining_economy_invariants_test.gd` 3/3 PASSED in 1.38s with Formula J fine-grid scan in 366ms; plus `refining_grade_affix_blueprints_test.gd` 4/4, `refining_success_fuel_knapsack_test.gd` 5/5, `refining_data_lint_test.gd` 6/6): **5/5 suites, 21/21 test cases PASSED** (`0 errors, 0 failures, 0 orphans`).

---

## Dependencies

- Depends on: `production/epics/m1-artifact-refining/story-002-success-fuel-furnace-and-knapsack.md`, `production/epics/m1-artifact-refining/story-003-custom-grade-affix-and-named-blueprints.md`
- Unlocks: `production/epics/m1-artifact-refining/story-006-session-economy-and-save-integration.md`, `production/epics/m1-artifact-refining/story-007-refining-window-and-cross-window-ui.md`
