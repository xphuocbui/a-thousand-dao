# Story 002: Full Realms Plant Plan, Atomic `apply_plant_plan()` (`W2`) & Stepped `retreat_until_ripe()`

> **Epic**: Guidance Layer & Đạo Đồ Polish (Tầng Chỉ Dẫn & Đạo Đồ)
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/guidance-layer.md` (Core Rule 4, Formulas F2, `AC-GL-13`, `AC-GL-14`, Scenario Warning **W2**), `design/gdd/time-and-turn.md` (Rules 2, 3, 8, 9, 14; Formulas I; `AC-TT-27`, `AC-TT-28`), `design/gdd/canh-gioi.md` (Formulas D — `B_remaining`, `seed_rarity_by_realm`, staggered Plant Plan)
**Requirement**: `TR-session-001`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0002: Random Streams`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0014: World Scale, Tick Order & Simulation Budget`
**ADR Decision Summary**: `Advisor.plant_plan()`, `evaluate_manual_sow()`, and `evaluate_manual_layout()` remain 100% read-only pure-peek computations returning deep copies (`ADR-0006`) with zero `session.rng` draws (`ADR-0002`), reusing `#7`'s `k = 10` herb-growth curve and `StatSheet` (`ADR-0013`), while `GameSession.apply_plant_plan()` executes as an atomic pre-validated `## Action.` and `GameSession.retreat_until_ripe()` integrates into the stepped `multi_begin`/`multi_step`/`multi_continue`/`multi_end` protocol preserving Formula I rating budgets (`ADR-0014`).
**ADR Version**: `ADR-0006`: `2026-11-29`; `ADR-0002`: `2026-11-29`; `ADR-0013`: `2026-11-29`; `ADR-0014`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Plain `RefCounted` GDScript math (`exp()`, `log()`, `clampf()`) and `Dictionary.duplicate(true)` are empirically verified LOW-risk on Godot 4.7.1 (`godot-471-api-probes-2026-11-29.md` Probe #1); `ADR-0006`/`ADR-0014` carry `MEDIUM` risk across stepped `BackgroundCall` execution and `_rating_batch` cancellation/replanning on early stop.

**Control Manifest Rules (this layer)**:
- Required: Keep `Advisor.plant_plan()`, `evaluate_manual_sow()`, and `evaluate_manual_layout()` strictly read-only (`0` `WorldDB` writes, `0` `session.rng` draws, deep copies only); register `GameSession.apply_plant_plan()` in `time-and-turn.md` Rules 2 & 3 (`_guard()` modal lock + `state_revision` bump); preserve `_bulk_begin`/`_bulk_end` Formula I rating budgets (`<= 10,000` fights) across stepped `retreat_until_ripe()` and call `_rating_batch.cancel(); _rating_batch.finish()` before early-abort replanning.
- Forbidden: Never mutate plots inside `Advisor.plant_plan()`; never perform partial plot writes when `apply_plant_plan()` pre-validation fails; never divide by zero on `h <= 0.0` or `W_avail <= 0.0` or overflow `exp(u)` for `u > 20.0`; never auto-harvest herbs when `retreat_until_ripe()` finishes.
- Guardrail: `Advisor.plant_plan()` runs deterministically in `< 5 ms`; stepped `retreat_until_ripe()` internal rating batches sum to `<= season_fight_budget` (`10,000`) and keep `WorldTicker.tick()` unaffected (`<= 150 ms` mean).

---

## Acceptance Criteria

*From GDD `design/gdd/guidance-layer.md` (`AC-GL-13`, `AC-GL-14`, `W2`) and `design/gdd/time-and-turn.md` (`AC-TT-28`):*

- [x] **Full Realms `#8` `Advisor.plant_plan()`, `Used(k)` Isolation, Manual Downgrade Scorers & `W2` Gates (`AC-GL-13`, `AC-GL-14a,c`, `W2`)**: `Advisor.plant_plan(s, recipe_id = "")` computes live `B_remaining`, `P_none = (1 - p_brew)^B_remaining`, staggered multi-plot schedule (`K-K-C / K-C-K / C-K-K`), `plus_one_plot_b`, and exact unrolled refill-chain `next_growth_step_pct` inverted through `#7` `k = 10` (`W_avail <= 0.0` and `u > 20.0` return `INF` without divide-by-zero or `exp()` overflow); accounts for per-herb home climate `fit_growth(herb, home_place)` (excluding `fit_growth <= 0.0` or `fit < plant_floor = 0.2` on land-qi ground), `Used(k)` plot isolation (untouched non-plan plots never inflate `C_{k,live}`), `h <= 0.0` / `n_plots == 0` with `B_held >= 1` (`b_remaining == B_held, T_1 == 0.0`), and **`W2`** `seed_rarity_by_realm` + open-home-market gates (checking whether the home place's market is open and sells the seed's realm-eligible rarity before emitting `plant_seed` steps); and exposes both `Advisor.evaluate_manual_sow(s, plot_index, herb_or_item_id)` and `Advisor.evaluate_manual_layout(s, per_plot_queues)` firing downgrade warnings whenever `B_manual < B_remaining`.
- [x] **Read-Only Plan Payload & Atomic `GameSession.apply_plant_plan()` (`AC-GL-14b`, `W2`)**: `Advisor.plant_plan(s)` returns a pure deep-copied `recommended_steps: [{op: "harvest" | "plant_item" | "plant_seed", plot: int, target_id: String, cost_lt: int}]`, `seed_cost_lt`, and `can_apply_now` (`at_home or has_cap14`) leaving `session.to_dict()` and `session.rng.state` bitwise identical; `GameSession.apply_plant_plan(recipe_id = "")` (`## Action.`, gated by `_guard()` per `time-and-turn.md` Rules 2 & 3) performs full atomic pre-validation (blocking modal check, `can_apply_now`, `seed_rarity_by_realm`, open-home-market check for any `plant_seed` step, total `linh_thach >= seed_cost_lt`, plot/item validity) before mutating any plot or deducting stones via `MoneyLedger` — refusing cleanly with zero partial mutation if any step fails pre-validation, and bumping `state_revision` on success.
- [x] **Stepped One-Click `GameSession.retreat_until_ripe(recipe_id = "")` (`AC-TT-28`)**: Integrates `retreat_until_ripe` into `GameSession.multi_begin` / `multi_step` / `multi_continue` / `multi_end` (closed-door mode with Rule 7 Season-1 warm-up, Cap `#7` aging, and zero auto-harvesting) with all 6 zero-season pre-flight refusals (`at_max_realm` only when `recipe_id == ""`, scoped `already_ripe` on the requested recipe's virtual pool, `missing_non_growing_prereq`, `zero_herb_growth`, `unsafe_location`, `insufficient_focus_time` when `season_time_used > 0.50`), combined virtual Formula B + Cap `#12` bag-aging ripeness check, `done_reason = "recipe_ripe"` / `"batch_ripe"` (3-plot/4-herb recipes) / `"cap_reached"` (`K > 200` chunking where `Continue` resumes without re-triggering Season-1 warm-up), suppression of `"already at bottleneck"` stop while retreating, Formula I rating-budget preservation (`<= season_fight_budget`) even if a mid-retreat debuff extends ripening, confirm preview (`projected_seasons_total`, `invocation_seasons`), seclusion digest, and Debug Terminal command support.

---

## Implementation Notes

*Derived from `ADR-0006`, `ADR-0002`, `ADR-0013`, and `ADR-0014` Implementation Guidelines:*

- Implement `Advisor.plant_plan(s, recipe_id = "")` strictly per `guidance-layer.md` F2 Steps 1–6: express every ripening task in base-`h` plot-years `rem_work = max(0.0, target_age - current_age) / fit_growth(herb, home_place)` so dividing by `h` yields exact calendar years across mixed climate fits.
- Verify **W2** explicitly inside both `Advisor.plant_plan()` and `GameSession.apply_plant_plan()`: seed purchases require `int(herb.get("rarity", 99)) <= int(gd.session().field.seed_rarity_by_realm[c.realm_index])` AND an open home market (respecting hostile-sect embargo / closed-market guards) before recommending or executing a `plant_seed` step; pre-validate every step in `recommended_steps` before mutating the first plot or spending any spirit stones.
- For `retreat_until_ripe()`, follow `time-and-turn.md` Rule 8 & `AC-TT-28`: accept `params.lifespan_warn_acknowledged` from `#37`'s `"frontend".once_per_lifespan`, emit `lifespan_warn_triggered` / `lifespan_warn_reset`, stop on `hud.md`'s 9-value `stop_reason` enum, and cancel/finish `_rating_batch` before early-abort replanning.
- Keep `Advisor.brew_plan()` as a backward-compatible thin wrapper over `Advisor.plant_plan()` preserving existing `#33`/`#36` fields (`b`, `years_first`, `p_brew`).

---

## Out of Scope

*Handled by neighbouring stories or later milestones — do not implement here:*

- Story 001: Baseline Phase B1 fixes (`GL-B01..GL-B09`), `have = 0`, and bounded `_read_cache`.
- Story 005: Cave Abode / Spirit Field Plant Plan panel UI, manual-sow warning banner UI, `[Apply Plan]` button, and `retreat_until_ripe` confirm dialog UI.
- Post-Phase-B2 follow-up: Per-field season-start Field Automation Toggle (`interaction-patterns.md:671`, explicitly deferred out of `#35` per `guidance-layer.md:112`).

---

## Files

*Modified and created code and test files:*

- `src/gameplay/session/advisor.gd` — Full Realms `#8` `plant_plan()`, `compute_next_growth_step()`, `evaluate_manual_sow()`, `evaluate_manual_layout()`, `W2` gates, backward-compatible `brew_plan()` wrapper
- `src/gameplay/session/game_session.gd` — Atomic `## Action.` `apply_plant_plan()`, stepped `retreat_until_ripe()` (`multi_begin`/`multi_step`/`multi_continue`/`multi_end`), `is_safe_seclusion_location()`, `preview_retreat_until_ripe()`, Formula I overshoot/early-abort rating-budget preservation, Season-1 warm-up (`cd_warmup`), seclusion digest
- `src/gameplay/session/game_query.gd` — Ephemerally cached deep-copy `plant_plan()`, `retreat_until_ripe_preview()`, `can_do()`, `preview()`
- `src/gameplay/crafting/herb_field.gd` — `is_plot_frozen()`, `is_seed_allowed_at_realm()`, `home_market_access()`, optional `plot_override` on `plant_seed()`/`transplant()`, Frozen-plot skip in `grow()`, `fit_growth` handling in `years_until()`
- `src/debug_terminal/terminal_app.gd` — `plant_plan`, `apply_plan`, and `retreat [preview] [recipe_id]` commands
- `tests/integration/session/plant_plan_and_retreat_until_ripe_test.gd` (new) — 8 integration tests covering AC-1, AC-2, AC-3, W2, and Debug Terminal commands
- `tests/unit/session/session_reads_test.gd` — Read-only purity checks (`to_dict()` & `rng.state` bitwise identical) for all new Plant Plan & Retreat read queries

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Full Realms `#8` `Advisor.plant_plan()`, `Used(k)`, manual downgrade warnings & `W2` gates (`AC-GL-13`, `AC-GL-14a,c`, `W2`)
  - Given: (a) Worked F2 Foundation Establishment fixture (`L_cap = 200, age = 106, W_rem = 93.75, n_plots = 3, h = 1.0, fit_growth = 1.0, p_brew = 0.64`, `2 × Kim Tủy Quả (42y) + 1 × companion (18y)`); (b) wave-2 single-sow fixture (`age = 148, 3K held, plots 0–1 growing K`); (c) untouched `80y` non-plan plot 2 + `fit_growth = 0.5` + `fit_growth = 0.0` fixtures; (d) unrolled Step 6 fixtures (`W_avail = 0`, `C_1 = 90/C_2 = 110`, `C_1 = 90/C_2 = 92`, `W_avail = 0.25/C_1 = 42`); (e) `h == 0.0` / `n_plots == 0` with `B_held == 0` and `B_held == 1`; and (f) `W2` fixture where seed rarity exceeds `seed_rarity_by_realm[realm]` or home market is closed/embargoed
  - When: Calling `Advisor.plant_plan(s)`, `evaluate_manual_sow()`, and `evaluate_manual_layout()`
  - Then: (a) `b_remaining == 2`, `p_none ≈ 0.1296 (±0.001)`, staggered `K-K-C / K-C-K / C-K-K`, `plus_one_plot_b == 3`, `next_growth_step_pct == 15%`; (b) both full-layout and single-sow downgrades return `B_manual < 2` with warning; (c) untouched plot 2 leaves `C_{1,live}` unaffected, `fit_growth = 0.5` doubles `T_1`, `fit_growth <= 0` excludes planting; (d) Step 6 matches `INF`, `1.1733`, `1.0778`, `INF` (zero overflow); (e) `h == 0`/`n_plots == 0` returns `b_remaining == B_held` with zero division; and (f) `W2` gates block ineligible/closed-market `plant_seed` steps.
  - Edge cases: Empty target recipe returns `b_remaining = 0, T_1 = INF, P_none = 1.0`.
- **AC-2**: Read-only plan payload & atomic `GameSession.apply_plant_plan()` (`AC-GL-14b`, `W2`)
  - Given: An at-home cultivator with empty plots and ripe plan herbs (1 valid fixture + 3 failure fixtures: insufficient stones for the 2nd seed, closed home market, and active blocking event)
  - When: Calling `Advisor.plant_plan(s)` first, then calling `GameSession.apply_plant_plan()`
  - Then: `Advisor.plant_plan(s)` leaves `session.to_dict()` and `session.rng.state` bitwise identical; on the valid fixture, `apply_plant_plan()` harvests ripe plan herbs, plants empty plots per `recommended_steps`, deducts exact `seed_cost_lt`, and bumps `state_revision`; on all 3 failure fixtures, `apply_plant_plan()` returns `{ok: false}` with zero plot mutations and zero stone deductions.
  - Edge cases: Away-from-home fails without Cap `#14` and succeeds with Cap `#14` (when no closed-market seed buy is required).
- **AC-3**: Stepped `GameSession.retreat_until_ripe(recipe_id = "")` (`AC-TT-28`)
  - Given: Fixtures covering all 6 pre-flight refusal cases, a Core Formation bottleneck with planted + Cap `#12` bag-aging herbs (`K <= 200`), a 3-plot/4-herb `Hóa Anh Đan` batch fixture, a `K = 240 > 200` fixture, and a mid-retreat growth-debuff fixture
  - When: Driving `retreat_until_ripe` via `multi_begin`/`multi_step`/`multi_continue`/`multi_end`
  - Then: All 6 refusals return `{ok: false}` in `0` seasons (explicit `recipe_id` not blocked by prior held pill); normal bottleneck stops at exact season `K` with `done_reason == "recipe_ripe"` (zero auto-harvest); 3-plot/4-herb stops at `K_batch` with `done_reason == "batch_ripe"`; `K = 240` previews `projected_seasons_total = 240, invocation_seasons = 200`, stops at `200` with `done_reason == "cap_reached"`, and `Continue` completes without Season-1 warm-up re-trigger; internal rating fights stay `<= season_fight_budget`; and seclusion digest emits cleanly.
  - Edge cases: Blocking event or `lifespan_warning` stops at exact season boundary without losing ripeness progress.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/session/plant_plan_and_retreat_until_ripe_test.gd` — **8/8 PASSED** (0 errors, 0 failures, 0 orphans, exit code 0)
- Unit / Regression:
  - `tests/unit/session/guidance_phase_b1_test.gd` — **12/12 PASSED** (0 errors, 0 failures, 0 orphans)
  - `tests/unit/session/session_reads_test.gd` — **23/23 PASSED** (0 errors, 0 failures, 0 orphans)
  - `tests/unit/session/advisor_goals_test.gd` — **12/12 PASSED** (0 errors, 0 failures, 0 orphans)
  - `tests/integration/ui/ui_frontend_rule_test.gd` — **2/2 PASSED** (0 errors, 0 failures, 0 orphans)
- **Total**: 57/57 passed across 5 suites under headless Godot 4.7.1 + GdUnit4 (`--ignoreHeadlessMode`), exit code 0.

**Status**: [x] Passing

---

## Dependencies

- Depends on: `production/epics/m2-guidance-and-dao-do/story-001-phase-b1-baseline-fixes-purity-and-lifespan-thresholds.md`
- Unlocks: `production/epics/m2-guidance-and-dao-do/story-005-guidance-ui-hud-alerts-plant-plan-fight-prep-and-tooltip-gate.md`
