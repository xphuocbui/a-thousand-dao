# Story 002: Great Projects Simulation Core, Shared Pool, Economy Conservation & S6 Tick

> **Epic**: Great Projects (Đại Công Trình — System #49)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: L
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/great-projects.md` (Core Rules 2, 6–14; States & Transitions; Formulas F1, F2, F3, F5, F6; Boundary Audit; Edge Cases; `AC-GP-04..08`, `AC-GP-13..18`, `AC-GP-19`, `AC-GP-26`, `AC-GP-27`) & `design/gdd/reviews/great-projects-review-log.md` (R2 non-blocking implementation note #3)
**UX Spec**: `design/ux/province-panel.md` (`Events Fired`, canonical 3-arg `start_great_project_work`), `design/ux/abode-screen.md` (`commission_own_great_project`, Grade-Drop Parity, `Away` lock)
**Requirement**: `TR-sim-001`, `TR-sim-002`, `TR-world-003`, `TR-world-004`, `TR-session-001`, `TR-save-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0008: Provinces as World Records and the Economy's Unit`, `ADR-0002: Random Streams`, `ADR-0006: GameSession Facade and Frontend Rule`, `ADR-0014: World Scale, Tick Order, and Simulation Budget`, `ADR-0011: Save Format and WorldDB Persistence`
**ADR Decision Summary**: Implements the complete Great Projects simulation kernel (`gp_holder()`, float64 pre-clamped F1/F2 costs/upkeep, F3 Shared Construction Pool & latched Patron registry, F5 4-gate Standing+Openness access & auto-pause, F6 keyed deterministic war/beast-tide setbacks & repair, orthogonal `standing_state × work_phase × work_mode`, conquest survival, and Phase-2 player own-ground rules), integrates exact single-burn cash/in-kind splits into `WorldMoney._treasury_rule` and `SectWorks.upkeep` (lowest priority index `4`, R2 note #3) preserving `MoneyLedger` Formula H (`|gap| == 0`), wires sparse S6 progression with `ProvinceBuildings` dirty-cache invalidation inside `Provinces.season`, and exposes the 4 canonical `GameSession` facade actions (`pledge_great_project`, `start_great_project_work`, `commission_own_great_project`, `toggle_great_project_access`).
**ADR Version**: `ADR-0008`: `2026-11-29`; `ADR-0002`: `2026-11-29`; `ADR-0006`: `2026-11-29`; `ADR-0014`: `2026-12-02`; `ADR-0011`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: GDScript `int` is signed 64-bit (`INT64_MAX = 9.223e18`); F1 `stage_cost`, F2 `upkeep_season` / `upkeep_player_ground`, and F6 `repair_cost` MUST check `is_nan(raw) or is_inf(raw) or raw >= float(cost_int_guard)` (`10^15`) in IEEE-754 float64 **strictly before** calling `round_half_up()` / `int()`. Never call `RngUtils.stable_hash(s) % N` or global RNG (`ADR-0002`); always seed a local `RandomNumberGenerator` from `RngUtils.stable_hash(...)` and honor `RngUtils.chance()` zero-draw short-circuiting (`TR-sim-002`).

**Control Manifest Rules (this layer)**:
- Required: Split `WorldMoney._treasury_rule`'s already-clamped `burned` single cash leg into `book_burned("burn_great_project", gp_cash)` and `book_burned("works", burned - gp_cash)` (zero double-burn, zero unbacked `pool_lt`, exact integer `cash_amt + kind_amt == amt`); bill Great Project upkeep in `SectWorks.upkeep` at lowest priority index `4` after `ProvinceBuildings.PRIORITY` indices `0..3` (`ADR-0008` D7, R2 note #3), splitting `"burn_great_project"` from `"works_upkeep"`; iterate **sparsely** over `db.table("great_projects")` sorted by ascending numeric `continent_id` inside `Provinces.season` step 1 (S6) and invoke `ProvinceBuildings.on_province_buildings_changed` / `invalidate_proj` / `invalidate_bills` on every state transition (`ADR-0014`); mark all 4 `GameSession` facade methods `## Action.` (`ADR-0006`).
- Forbidden: Never add a second `MoneyLedger.burn()` on top of `_treasury_rule`; never credit unbacked `pool_lt` when `tr_after < burn_want`; never scan all `1,494` places or `705` provinces in S6; never award `cp_gain` to non-members (`player.sect_id != holder_id`); never wipe latched `patron_ids[player.id]` when clearing `player_pledged_stage = 0`; never return `region.holder` on unheld wild landmarks (`Place 181` in `v600`); never refund burned pool stones on cancellation, decay, setback, or conquest.
- Guardrail: Sparse S6 Great Projects step `<= 2.0 ms` mean; `MoneyLedger` Formula H `|gap| == 0` across 200-season randomized property test.

---

## Acceptance Criteria

*From GDD `design/gdd/great-projects.md` (Core Rules 7–13; States & Transitions; Formulas F1–F3, F5–F6; `AC-GP-04..08`, `13..19`, `26`, `27`):*

- [x] **Exact F1/F2/F6 Arithmetic & Float64 Pre-Clamp (`AC-GP-04`, `AC-GP-05`, `AC-GP-17`)**: `GreatProjects.stage_cost()`, `build_seasons()`, `upkeep_season()`, `upkeep_player_ground()`, `setback_prob()`, `repair_cost()`, and `repair_seasons()` match every GDD worked example (`tu_linh_dai_tran` `I = 8`: `15,000 / 33,000 / 72,600 / 159,720 / 702,768 / 3,513,840`, seasons `2..7`; upkeep `3,159` [`1,580` cash + `1,579` kind]; `dan_lo` Stage 3 `482` sect / `338` player-ground at Thổ purity `75`; conquest setback `0.1905`, `tang_kinh_cac` Stage 3 repair `36,300` LT / `2` seasons); extreme `e = 25` (`R = 20`), `e = 1000`, and `R = 30` pre-clamp safely in float64 to `cost_int_guard = 10^15` with zero `int64` overflow; all 6 Permanent kinds bill `0` upkeep.
- [x] **`gp_holder`, Shared Construction Pool, Patron Latch & Persisted Standing Cap (`AC-GP-06`, `AC-GP-07`, `AC-GP-08`, `AC-GP-14`)**: `gp_holder(db, place, province)` returns `"player:" + owner_player_id` on pre-sect Phase-2 own ground, `""` on wilderness unheld landmarks (`Place 181` *Phụ Tinh Phong* in `v600`, NOT `"thien_xu"`), and `ProvinceBuildings.payer(db, province)` otherwise; `WorldMoney._treasury_rule` allocates `npc_alloc` strictly bounded by `gp_cash / (1 - goods_frac)` (splitting its single `burned` leg into `"burn_great_project"` + `"works"`, passing `t.track - npc_alloc` to `SectWorks.build_best` / `SectEconomy.invest`, zero unbacked `pool_lt` when `tr_after < burn_want`); player pledges (`min(rem_lt, 100) <= amt <= rem_lt`) award member-only `cp_gain = floor(amt * 0.5)` (`0` for non-members), capped `st_gain` backed by persisted `gp_st_season` / `gp_st_raw_used[sect_id]` on `"people"`, and permanently latch `patron_ids[player.id] = true` on `25%` stage share OR `10,000` cumulative LT (surviving `player_pledged_stage = 0` after completion).
- [x] **F5 Four-Gate Standing+Openness Access, Auto-Pause & Conserved Transfer (`AC-GP-13`, `AC-GP-14`)**: `GreatProjects.access_check()` enforces Gate 1 (unheld `""` → free), Gate 2 (`St <= -30` or at war → refused `hostile_or_war`, overriding Patron), Gate 3 (member/overlord or latched `patron_ids` → free, bypassing `O == 0`), Gate 4 (`O == 0` → refused `sect_closed`; `St >= 75` → free; `40 <= St < 75` → `50%`; `-30 < St < 75` → exact F5 float formula yielding `8` LT min at QR Friendly `O = 4` `tu_linh_dai_tran` and `47,655` LT at DT `tinh_that` `O = 1` `St = -29.5`, `<= 47,700`); paid fees route via `MoneyLedger.player_pay(db, player, "sect:" + holder_id, fee, "great_project_fee")`; continuous per-season/yearly toggles auto-pause cleanly with zero debt on departure, shortfall, hostility, `O == 0`, or `"unpaid"`/`"damaged"` below `N_k`.
- [x] **Orthogonal State Machine, Last-Priority Upkeep, Setbacks, Conquest & Phase-2 Own Ground (`AC-GP-16`, `AC-GP-17`, `AC-GP-18`, `AC-GP-19`, `AC-GP-26`, `AC-GP-27`)**: `SectWorks.upkeep` bills Great Projects at priority index `4` (after `0..3`), pausing `"unpaid"` Upkept monuments (`effective_stage = 0`, preserving `pool_lt`/`seasons_left`, decaying 1 `R` or `stage` after `4` consecutive unpaid seasons with player-pledged retargeting vs pure-NPC cancel); keyed deterministic F6 setbacks handle single/double setbacks on `"damaged"` Permanent monuments (collapsing Stage 1 to `"unbuilt"`) and preserve/retarget `player_pledged_stage > 0` work across setbacks and war conquests (`player_pledged_stage == 0` cancels with zero refund); Phase-2 own-ground commissioning enforces Grade `>= 4` + `seat_density >= 1.5` (or founded minor sect seat), `free_lvl = g + 2`, Earth-discounted `tho_cut` upkeep, and Rule 12 Grade-Drop Parity; sparse S6 tick inside `Provinces.season` invokes `ProvinceBuildings.on_province_buildings_changed`, `invalidate_proj`, and `invalidate_bills` on transitions and emits localized `great_project_*` chronicle events (`text_key` + `text_params`).
- [x] **`MoneyLedger` Formula H Conservation & 4 Canonical `GameSession` Actions (`TR-session-001`, `AC-GP-15`)**: `GameSession` exposes `pledge_great_project(place_id, amount)`, `start_great_project_work(place_id, work_mode, kind = "")` (exact 3-arg signature per UX B1), `commission_own_great_project(project_kind)`, and `toggle_great_project_access(place_id, enabled)`, blocking mutations during `pending_blocker` (`Look-only lock`) and `Away` (for Phase-2 own ground); a 200-season randomized property test combining player pledges, NPC `_treasury_rule` allocations, `SectWorks.upkeep` bills, outsider `great_project_fee` transfers, and conquest forfeitures proves Formula H `|gap| == 0` every season.

---

## Implementation Notes

*Measured baseline files (`world_money.gd`: `2,112` nb / `457` br; `sect_works.gd`: `851` nb / `222` br; `provinces.gd`: `2,771` nb / `669` br; `province_buildings.gd`: `903` nb / `239` br; `money_ledger.gd`: `490` nb / `128` br; `game_session.gd`: `10,457` nb / `2,125` br):*

- **R2 Review Note #3 (`SectWorks.upkeep` Priority Index `4`):** `ProvinceBuildings.PRIORITY` (`province_buildings.gd:22`) is 0-indexed `["production", "logistics", "society", "cultivation"]` (`0..3`). Assign Great Projects upkeep priority index **`4`** (strictly last, sorted by ascending numeric `continent_id`), preserve `s["works_due"]`, `s["cash_costs"] += paid`, and `s["kind_due"] += due_kind`, and split cash burns between `money.book_burned("burn_great_project", tot_gp_upkeep_burned)` and `money.book_burned("works_upkeep", tot_pb_upkeep_burned)` using exact integer `cash_amt = round_half_up(amt * (1.0 - goods_frac))`, `kind_amt = amt - cash_amt`.
- **`WorldMoney._treasury_rule` (`world_money.gd:1952–2164`) Single-Burn Split:** Both the SoA fast path and fallback path MUST compute `funded_track = minf(float(t.track), burned / maxf(1.0 - goods_frac, 1e-9))`, `npc_alloc_raw = mini(rem_lt, int(floor(gp_invest_share * funded_track)))`, `gp_cash = mini(int(floor(burned)), round_half_up(float(npc_alloc_raw) * (1.0 - goods_frac)))`, `npc_alloc = mini(npc_alloc_raw, int(floor(float(gp_cash) / maxf(1.0 - goods_frac, 1e-9))))`, `gp_kind = npc_alloc - gp_cash`. Queue `npc_alloc` for next S6 tick (1-season lag `ADR-0008` D4), book `gp_cash` to `"burn_great_project"` and `burned - gp_cash` to `"works"`, and pass `float(t.track) - float(npc_alloc)` to `SectWorks.build_best` and `SectEconomy.invest`.
- **Canonical Action Signature (`UX B1` & `B2`):** `GameSession.start_great_project_work(place_id: String, work_mode: String, kind: String = "")` accepts `work_mode ∈ {"stage", "refinement", "repair"}`; `kind` is required only when founding Stage 1 on an unbuilt site (optional/`""` or `record.kind` otherwise). `GameSession.commission_own_great_project(project_kind: String)` handles Phase-2 own-ground Stage-1 founding (checking `here == true`, abode Grade `>= 4` & active stacked `seat_density >= 1.5` OR founded minor sect seat, returning `abode_requirements_not_met` when unmet).
- **Chronicle Events (`Rule 15`, `ADR-0010`):** Emit all 7 `history.great_project_{founded, stage, completed, refined, setback, repaired, decayed}` events with `text_key`, typed `text_params` (including `place_id`, `province_id`, `continent_id`, `kind`, `holder_kind`, `stage`, `max_stages`, `refinement`, `is_patron`), and `news: true` on major completions/setbacks/founding so Story 005's Chronicle/Z1a jump routing reads `holder_kind` cleanly.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 003: F4 lever formulas (`L_eff`, `H_red`, `A_cap`, `D_miss`) and wiring the 10 projects' passive/active effects into host gameplay systems.
- Story 004: `GameQuery` DTO projections, `.po` localization strings, and `audio_config.json` cues.
- Stories 005–006: Map overlays, `ProvinceWindow`, and `AbodeScreen` UI.

---

## Files

*Expected code and test files:*

- `src/gameplay/world/great_projects.gd` (modify — full simulation kernel: `gp_holder`, F1–F3/F5–F6, orthogonal state machine, NPC project picker, sparse S6 tick, conquest/setback/decay/repair handlers, Phase-2 own-ground rules)
- `src/gameplay/economy/world_money.gd` (modify — `_treasury_rule` single-burn `"burn_great_project"` + `"works"` split and queued `npc_alloc`)
- `src/gameplay/sects/sect_works.gd` (modify — `upkeep` priority index `4` billing and `"burn_great_project"` / `"works_upkeep"` split)
- `src/gameplay/world/provinces.gd` (modify — sparse S6 Great Projects step inside `Provinces.season` step 1 + shock setback hooks)
- `src/gameplay/world/province_buildings.gd` (modify — wire dirty-cache invalidation / bill-total inclusion for Great Projects)
- `src/gameplay/economy/money_ledger.gd` (modify if needed — ensure `"burn_great_project"` and `"great_project_fee"` causes are accepted & conserved in Formula H)
- `src/gameplay/session/game_session.gd` (modify — 4 canonical `## Action.` facade methods + conquest/move-home/death hooks + additive player `gp_st_season`/`gp_st_raw_used` defaults)
- `tests/unit/world/great_projects_sim_and_economy_test.gd` (new — comprehensive logic & 200-season Formula H property test covering `AC-GP-04..08`, `13..19`, `26`, `27`)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: F1/F2/F6 exact worked arithmetic & float64 overflow pre-clamp (`AC-GP-04`, `05`, `17`)
  - Setup: Call F1/F2/F6 functions across `e = 1..6`, `e = 25` (`R = 20`), `e = 1000`, `R = 30`, Thổ purity `75`, all 6 Permanent kinds, and `p_setback` (`p_base = 0.40`, `wall_lvl = 2`, `ho_thanh_dai_tran` `R = 0`).
  - Verify: Every exact GDD worked number matches (`15,000..3,513,840`, `3,159`, `482`, `338`, `0.1905`, `36,300` / `2s`), and `e = 25`/`1000` + `R = 30` pre-clamp to exact `10^15` with zero overflow.
  - Pass condition: 100% numeric exactness across all cases.
- **AC-2**: `gp_holder`, Shared Pool, Patron latch survival & persisted standing cap (`AC-GP-06`, `07`, `08`, `14`)
  - Setup: Test `Place 181` in `v600` (`gp_holder == ""`), full-cash vs cash-pinched (`tr_after = 1,000`) `_treasury_rule`, member vs non-member `10,000` LT pledge, save/reload mid-season standing cap check, `25%` (`2,000` LT) Stage-1 Patron latch + `< 100` LT `rem_lt = 50` close + post-completion latch persistence.
  - Verify: Exact `npc_alloc`, `gp_cash`, zero unbacked `pool_lt`, `cp_gain = 5,000` vs `0`, persisted `gp_st_raw_used = 10`, and `patron_ids[player.id] == true` after Stage 1 finishes.
  - Pass condition: Every pool, standing, contribution, and Patron invariant passes.
- **AC-3**: F5 access gates, auto-pause, orthogonal state machine, conquest & Phase-2 Grade-Drop Parity (`AC-GP-13`, `16`, `18`, `19`, `26`, `27`)
  - Setup: Exercise all 4 F5 gates (including float `St = -29.5` → `47,655` LT and QR Friendly → `8` LT), auto-pause triggers, priority-4 `SectWorks.upkeep` unpaid/4-season decay while `"funding"`/`"building"`, single & double setbacks on `"damaged"` Permanent monuments, conquest with `player_pledged_stage > 0` vs `== 0`, and Grade-4 → Grade-3 abode fade.
  - Verify: Exact state transitions, pool preservation/retargeting vs NPC cancellation, zero-debt auto-pause, and Phase-2 Grade-Drop Parity (`standing_state == "intact"`, `free_lvl = 5`, new Stage-1 blocked).
  - Pass condition: All state-machine and access assertions pass.
- **AC-4**: 200-season randomized `MoneyLedger` Formula H property test (`AC-GP-15`, `TR-sim-002`)
  - Setup: Run a fixed-seed 200-season property test randomly triggering player pledges, NPC `_treasury_rule` allocations (both full and cash-pinched), `SectWorks.upkeep` payments/misses, outsider `great_project_fee` transfers, and conquest pool forfeitures.
  - Verify: `|gap| == 0` on every single season (`200/200`), zero double-burns, and `cash_amt + kind_amt == amt` on every sect bill/allocation.
  - Pass condition: `200/200` seasons hold `|gap| == 0` with `0` orphans.

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Automated GdUnit4 unit & property suite: `python -I tools/run-tests-balanced.py tests/unit/world/great_projects_sim_and_economy_test.gd tests/unit/sects/sect_works_test.gd tests/integration/economy/money_conservation_test.gd` (exit code `0`, `0` failures, `0` orphans)
- Parse check on all modified GDScript files

**Status**: [x] Verified (2026-12-02: 123/123 cases across 19 GdUnit4 suites passed including 9/9 in `great_projects_sim_and_economy_test.gd` with 200/200-season Formula H `|gap| == 0` property test; 10/10 GDScript files `--check-only` clean, `0` errors, `0` failures, `0` orphans)

---

## Dependencies

- Depends on: `production/epics/d1-great-projects/story-001-great-projects-schema-worlddb-and-year0-landmarks.md`
- Unlocks: `production/epics/d1-great-projects/story-003-great-projects-levers-and-signature-perks.md`
