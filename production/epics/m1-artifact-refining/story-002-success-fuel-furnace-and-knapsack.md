# Story 002: Success Odds, Asymptotic Fuel, Furnace Pre-Guards & Knapsack Picker

> **Epic**: Artifact Refining (Luyện Chế Pháp Bảo) (`m1-artifact-refining`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/gdd/artifact-refining.md` (`#16`, Rules 2–5, Formulas F1, F2, F8, `AC-AR-01` through `AC-AR-05`)
**Requirement**: `TR-sim-001`, `TR-modifiers-001`, `TR-stats-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0008: Provinces as World Records and the Economy's Unit`, `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`
**ADR Decision Summary**: All derived refining probabilities (`p_refine`) and stat totals route through ephemeral `StatSheet.build()` and presentation-agnostic structured `Breakdown` objects with zero silent multipliers; `artifact_forge` seat bonuses come solely from `StatSheet` without duplication, and `earth_fire_furnace` bonuses read uncapped `CaveAbode.eff_level` strictly after caller pre-guards.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: LOW
**Engine Notes**: Pure `RefCounted` GDScript arithmetic (`clampf`, `clampi`, `floorf`, `ceilf`, `log`, `Dictionary`, `Array`). Verified LOW risk on Godot 4.7.1 (`ADR-0013` Probe #1). Use explicit static types in hot loops, `ceilf((x) - 1e-6)` epsilon rounding on all integer fuel/material formulas, and zero `Node`/scene dependencies.

**Control Manifest Rules (this layer)**:
- Required: Compute `p_refine` through structured `Breakdown` (`ADR-0013`) with unpolluted step labels; read `sheet.total("refining_success")` and `sheet.effective("ngo_tinh", c)` from ephemeral `StatSheet`; keep `src/gameplay/crafting/` strictly free of `src/ui/`, `Node`, or global RNG calls.
- Forbidden: Never cache `StatSheet` on `Character`, never double-count `artifact_forge` seat stats outside `StatSheet`, and never mutate `WorldDB` or `rng` during preview/check calls.
- Guardrail: Single refining preview (`check`, `success_chance`, `fuel_cost`, `pick_materials`) completes in `< 1 ms` (well inside the `<= 16.7 ms` UI preview budget and `StatSheet.build() < 0.5 ms` budget).

---

## Acceptance Criteria

*From GDD `design/gdd/artifact-refining.md` (`AC-AR-01`–`AC-AR-05`, Rules 2–5, F1, F2, F8), scoped to this story:*

- [x] **AC-1 (F1 failure-divider `p_refine` `Breakdown`, `rho_bonus_pp`, & boundary clamps — `AC-AR-01`)**: `Refinery.success_chance(...)` computes `p_base_pp = 100 - diff_eff + 6.0*L + 0.1*comprehension + 0.25*Kim + 0.08*Hoa + rho_bonus_pp` and `p_refine = clamp(1 - (1 - p_base_pp/100) / (1 + max(0, refining_success_total)/100), 0.05, 0.95)` returning a structured `Breakdown` with separate lines for difficulty, Khí Đạo level, Metal purity, Fire purity, comprehension, `rho_bonus_pp` (when applicable), and `refining_success_total` failure-divider; Foundation Establishment fixture (`L=3, Kim=60, Hoa=40, comprehension=50, rs_total=12, diff_eff=60`) returns `83.2%` (`±0.1%`) with `rho_bonus_pp == 0` on Custom Forging/Mode A even at `ρ=2.0`; Named/Tier Raise/Mode B return `rho_bonus_pp == +5.55 pp` (`±0.05`) at `ρ=2.0` and cap at `+15.0 pp` at `ρ=10.0`; live minimum (`L=0, Kim=0, Hoa=0, comprehension=1, rs=-50`) yields `10.1%` (`0.101`) at `diff_eff=90` (synthetic `comprehension=0` yields `10.0%`), clamps cleanly to `5.0%` (`0.05`) at `diff_eff=100`, and high-skill (`L=9, Kim=100, Hoa=50, comprehension=50, diff_eff=40`) clamps cleanly to `95.0%` (`0.95`) with zero NaN/division errors.
- [x] **AC-2 (F2 asymptotic Fire + furnace fuel cut, Unbound vs. Personal fuel, & Rule 4 `earth_fire_furnace` pre-guards / `MapWorks.build` — `AC-AR-02`, `AC-AR-03`)**: `fuel_cut = 0.40 * (fuel_cut_raw / (fuel_cut_raw + 0.30))` with `fuel_cut_raw = max(0, Hoa)*0.003 + max(0, furnace_level_eff)*0.03` stays strictly `< 0.40` (Refiner A `Kim=80, Hoa=0` gets `+20.0 pp` success / `0.00%` cut vs. Refiner B `Kim=0, Hoa=80` gets `+6.4 pp` / `17.78% ±0.05%` cut); for Tier 2 *Phi Kiếm* (`base_value=20, L=6, avg_r=3.0, ρ=2.0, Hoa=60`, home furnace L2 → `fuel_cut=17.78%`, `rgc=0`, not `forge_scarred`), Unbound Tradeable (`bound: false`) fuel equals `4,635` LT while Personal Soul-Imprint (`bound: true`) fuel equals `1,666` LT; `Refinery` resolves `furnace_level_eff` via three caller pre-guards (`c.home_id != ""` and `c.location_id == c.home_id`, `not entry.get("left", false)`, `level > 0`) strictly BEFORE calling uncapped `CaveAbode.eff_level(gd, qi, c.id, "w:earth_fire_furnace", level, 0)`, returning full uncapped level at home (`2` → `+8 rs / +0.16 s / +0.06 cut`; `10` on Grade-1 abode → `+40 / +0.80 / +0.30`) and `0` whenever away from home (even with Capability `#14`), `left == true` (including empty `home_rec`), `level == 0`, or Dormant; `MapWorks.build` accepts mixed `["hoa", "kim"]` materials (`rarity >= 2`) for `earth_fire_furnace` and refuses other elements (`thuy`); and a seat `artifact_forge` L2 adds `+6` once via `sheet.total("refining_success")` with no duplicate bonus.
- [x] **AC-3 (Decoupled single-gate pre-flight refusals with zero mutation — `AC-AR-04`)**: Every pre-flight gate refuses independently with an explicit reason while leaving `WorldDB`, `c.linh_thach`, inventory, season counter, and `rng` byte-identical: `(4a)` `tier > c.realm_index` or `tier` outside `0..4`; `(4b)` Khí Đạo `L < max(0, min_level[tier] - 1)`; `(4c)` `V_struct < V_req` (including when `V_struct + V_cat >= V_req` via catalysts on Named/Tier Raise) AND any low-rarity material (`1 <= rarity < min_rarity[tier]`) submitted in Custom Forging or Affix Tempering (`V_cat = 0`); `(4d)` `linh_thach_khoang` submitted; `(4e)` `event_waiting` / pending mercy decision OR `season_time_used > 0.50` (`0.51` refused in `0` seasons while `0.50` is accepted under Group 3); `(4f)` `qty_take <= 0`, `qty_take > stack.qty`, or duplicate `item_id` summing above `stack.qty`; `(4g)` `c.linh_thach < fuel`.
- [x] **AC-4 (Two-stage minimal-overshoot knapsack auto-fill, pinned stack split, & `< 1 ms` performance budget — `AC-AR-05`)**: `Refinery.pick_materials(...)` solves two-stage minimal-overshoot selection over qualifying (`rarity >= min_rarity[tier]`, excluding `linh_thach_khoang`) stacks — Stage 1 minimizes max rarity tier drawn first, then minimizes overshoot `V_struct - V_req >= 0` (breaking template ties by `(rarity, base_value, template_id)`); Stage 2 allocates units across matching stacks in ascending `(rarity, base_value, template_id, origin_market, item_id)` exhausting earlier stacks first — so on the pinned fixture (`1 × tinh_thiet` `"mat_a"` `mkt_a`, `4 × tinh_thiet` `"mat_b"` `mkt_b`, `1 × han_ngoc`, `1 × tu_kim_sa` for Tier 0 `V_req=30`), it selects `1` from `"mat_a"` + `1` from `"mat_b"`, removes `"mat_a"` completely from `WorldDB` on commit, deducts `"mat_b"` to `qty == 3`, and leaves `han_ngoc` and `tu_kim_sa` untouched; preview + knapsack execution completes in `< 1 ms` on a 200-item inventory.

---

## Implementation Notes

*Derived from `ADR-0013`, `ADR-0008`, `ADR-0012`, and `design/gdd/artifact-refining.md` Rules 2–5 & F1–F2:*

- Replace the early stub methods in `src/gameplay/crafting/refinery.gd` (`fuel_cost`, `success_chance`, `pick_materials`, `check`) with data-driven F1/F2 evaluators reading exclusively from `gd.file("crafting_refining")`, `gd.artifacts_file()`, and `gd.material(...)`.
- For `CaveAbode.eff_level`: replicate `src/gameplay/world/map_works.gd:72-74`'s pre-guards in a dedicated pure helper `Refinery.furnace_level_eff(gd, db, c) -> int`: verify `c.home_id != ""`, `c.location_id == c.home_id`, fetch `place.qi.layer1[c.id]["earth_fire_furnace"]`, verify `not bool(entry.get("left", false))` and `int(entry.get("level", 0)) > 0`, and only then call `CaveAbode.eff_level(gd, place.qi, c.id, "w:earth_fire_furnace", level, 0)`. Never inspect Capability `#14` (`Portable Cave Abode`), as `earth_fire_furnace` does not travel.
- Extend `MapWorks.build` (`src/gameplay/world/map_works.gd`) to support `material_elements: Array` on a work definition (accepting any mix of materials whose `element` is in `material_elements` and `rarity >= rarity_min` totaling `materials_per_level * level`, refusing disallowed elements like `"thuy"`).
- All `ceil` operations in fuel and `V_req` calculations MUST use `maxi(1, int(ceilf((x) - 1e-6)))` to prevent IEEE-754 floating-point off-by-one roundups on exact integers.
- Keep `Refinery.check(...)` and `Refinery.pick_materials(...)` 100% pure (zero `WorldDB` writes, zero `rng` calls).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001: JSON data schema updates (`crafting_refining.json`, `map_works.json`, 8 R2–R4 materials).
- Story 003: F3 grade roll & `forge_scarred` / crit execution, F4 affix weight biasing & variant convergence, `artifact_blueprint` rarity/learning, and Named-Item Forging.
- Story 004: Tier Raising, Master Refiner Commissions (`W4`), and Affix Tempering Modes A & B.
- Story 005: Natal Treasure attunement, Step 9b tick, and `W4` Cap `#3` slot gating.
- Story 006: `MoneyLedger.player_pay(..., "burn_craft")` settlement, `GameSession` / `GameQuery` facade wiring, and save/load persistence.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/crafting/refinery.gd`
- `src/gameplay/world/map_works.gd`
- `tests/unit/crafting/refining_success_fuel_knapsack_test.gd` (new)
- `tests/unit/crafting/refinery_formations_test.gd` (updated legacy 2-arg `fuel_cost` call site on line 34 to pass `s.player, s.sheet()` for F2 Fire/furnace fuel parity)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: F1 failure-divider `p_refine` `Breakdown`, `rho_bonus_pp`, and boundary clamps
  - Given: Characters configured for Foundation Establishment (`L=3, Kim=60, Hoa=40, comprehension=50, rs_total=12`), live minimum (`L=0, Kim=0, Hoa=0, comprehension=1, rs=-50`), synthetic minimum (`comprehension=0`), and high-skill (`L=9, Kim=100, Hoa=50, comprehension=50`)
  - When: Computing `Refinery.success_chance(...)` across Custom Forging (`diff_eff=60, 90, 40`, `ρ=1.0` and `ρ=2.0`) and Named/Tier Raise/Mode B (`diff_eff=100`, `ρ=2.0` and `ρ=10.0`)
  - Then: Foundation fixture returns `83.2% ± 0.1%` with itemized `Breakdown.to_dict().steps` and `rho_bonus_pp == 0` on Custom Forging; Named/Tier Raise/Mode B yield `rho_bonus_pp == +5.55 ± 0.05` at `ρ=2.0` and `+15.0` at `ρ=10.0`; live minimum yields `10.1%` at `diff_eff=90` and `5.0%` at `diff_eff=100`; high-skill clamps to `95.0%`
  - Edge cases: Negative `refining_success_total` (`-50`) floors divisor at `1.0` (never divides by `<= 0` or produces `NaN`)

- **AC-2**: Asymptotic `fuel_cut`, Unbound vs. Personal fuel, `earth_fire_furnace` two-step pre-guards, and `MapWorks.build` mixed elements
  - Given: Refiner A (`Kim=80, Hoa=0`), Refiner B (`Kim=0, Hoa=80`), a Tier 2 *Phi Kiếm* fixture (`base_value=20, L=6, avg_r=3.0, ρ=2.0, Hoa=60`, home furnace L2), a Grade-1 abode with L10 furnace, and a sect seat with L2 `artifact_forge`
  - When: Evaluating fuel cuts, Unbound vs. Personal fuel, `furnace_level_eff` across at-home/away/Cap-`#14`/left/faded/dormant states, and `MapWorks.build` with mixed `xich_dong` (`hoa`) + `huyen_thiet` (`kim`) vs. `han_ngoc` (`thuy`)
  - Then: Refiner B gets `17.78% ± 0.05%` cut (strictly `< 40%` even at `Hoa=1000, furnace=100`); Tier 2 *Phi Kiếm* fuel equals `4,635` LT Unbound and `1,666` LT Personal; at-home L2 and L10 return full uncapped `2` and `10`; away-from-home (including with Cap `#14`), `left == true` (including empty `home_rec`), `level == 0`, and Dormant all return `0`; `MapWorks.build` accepts mixed `hoa+kim` and refuses `thuy`; L2 seat `artifact_forge` contributes `+6` exactly once via `StatSheet`
  - Edge cases: `home_id == ""` returns `0` cleanly without indexing missing place records

- **AC-3**: Decoupled single-gate pre-flight refusals `(4a)`–`(4g)` leave world state byte-identical
  - Given: Seven independent valid crafting setups where each test case violates strictly one gate (`4a`..`4g`)
  - When: Invoking `check(...)` and attempting commit on each case, comparing `WorldDB` snapshot, `c.linh_thach`, inventory, season counter, and `rng.state` before and after
  - Then: Every sub-case returns `ok == false` with its specific refusal reason and zero state mutation; `season_time_used = 0.51` refuses while `season_time_used = 0.50` passes gate `(4e)`
  - Edge cases: Duplicate `item_id` entries (`[{id: "x", qty: 3}, {id: "x", qty: 3}]` on a `qty=5` stack) refuse cleanly; `V_struct + V_cat >= V_req` with `V_struct < V_req` refuses cleanly

- **AC-4**: Two-stage minimal-overshoot knapsack auto-fill and stack deduction
  - Given: Inventory with `1 × tinh_thiet` (`"mat_a"`, `mkt_a`), `4 × tinh_thiet` (`"mat_b"`, `mkt_b`), `1 × han_ngoc` (R2), and `1 × tu_kim_sa` (R4), plus a 200-item stress inventory
  - When: Running `pick_materials` for Tier 0 (`V_req=30, min_rarity=1`) and committing stack deductions
  - Then: Selects `1` from `"mat_a"` + `1` from `"mat_b"` (`V_struct=30`, `0` overshoot), removes `"mat_a"` from `WorldDB`, decrements `"mat_b"` to `qty == 3`, leaves `han_ngoc`/`tu_kim_sa` untouched, and executes in `< 1 ms` on the 200-item inventory
  - Edge cases: When two templates tie in overshoot at the same max rarity, lexicographical `(rarity, base_value, template_id)` breaks the tie deterministically

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/crafting/refining_success_fuel_knapsack_test.gd` — must exist and pass

**Status**: [x] Verified 2026-11-30 — `tests/unit/crafting/refining_success_fuel_knapsack_test.gd` 5/5 PASS (0 errors, 0 failures, 0 orphans); full Story 002 regression run (`res://tests/unit/crafting`, `map_works_test.gd`, `works_uncapped_test.gd`, `cave_abode_home_test.gd`) 12/12 suites / 94/94 test cases PASS (0 errors, 0 failures, 0 flaky, 0 skipped, 0 orphans)

---

## Dependencies

- Depends on: `production/epics/m1-artifact-refining/story-001-refining-data-schema-and-furnace-config.md`
- Unlocks: `production/epics/m1-artifact-refining/story-003-custom-grade-affix-and-named-blueprints.md`, `production/epics/m1-artifact-refining/story-004-tier-raising-commissions-and-tempering.md`, `production/epics/m1-artifact-refining/story-006-session-economy-and-save-integration.md`
