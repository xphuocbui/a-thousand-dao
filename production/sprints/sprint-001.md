# Sprint 1 — 2026-12-01 to 2026-12-14

> **Milestone**: M1 — Craft & Economy Redesigns + Locked Ruling A3 Sinks *(no `production/milestones/` directory exists yet — milestones are tracked in `production/epics/index.md`, `production/plans/phase-c-milestones.md`, and `design/gdd/implementation-roadmap.md`)*  
> **Resolved Config**: `workflow: standard` (`rigor: standard`) · `story_granularity: balanced` (`6–10` stories/sprint) · `team.size: individual` (`rigor: standard`) · `review_mode: full` (`project.local.yaml`) · `automation: guided` (`project.yaml`)  
> **Engine**: Godot 4.7.1 / GDScript · **Control Manifest**: `docs/architecture/control-manifest.md` (`Manifest Version: 2026-11-29`)  
> **Previous Sprints**: None — Sprint 1 is the first sprint and establishes the project's velocity baseline.  
> **Risk Register**: No `production/risk-register/` directory exists yet — risks below are assessed directly from Sprint 1 contents and `production/gate-checks/gate-production-2026-11-30.md`.  
> **Producer Feasibility (`PR-SPRINT`)**: `CONCERNS` *(inline assessment in headless child thread — zero dependency gaps, `5.5 / 8.0` Must Have capacity ratio [`68.8%`], `8.0 / 8.0` total planned with intact `20%` buffer; flagged concerns: uncalibrated first-sprint velocity baseline and sequential coordination of shared `item_factory.gd`/`item_rarity.gd`/`market.gd` edits between `m1-ar-003/004/006` and `m1-mk-001`)*.  
> **QA Plan**: QA plan: run `/qa-plan sprint` before implementation begins.

---

## Sprint Goal

Deliver the complete `#16` Artifact Refining core runtime (`crafting_refining.json` v2, F1–F8 forging/upgrading/tempering/Natal nourishment, `W4` embargo/hostile-sect/Cap `#3` gates, `MoneyLedger` Formula H conservation, and `SAVE_VERSION = 3` persistence), backed by the playable `RefiningWindow` workbench UI and the `#20` 21st `WorldDB` `"auctions"` table + Option A appraisal foundation to unlock parallel M1 craft and market development in Sprint 2.

---

## Goal Prerequisites

*Checked against `project.godot`, `src/`, `assets/data/`, and `addons/gdUnit4/` per `/sprint-plan` Phase 2 ("Check the goal's prerequisites"). Zero prerequisites are missing.*

| Needed to show the goal | Status |
|-------------------------|--------|
| `project.godot` `run/main_scene` (`res://src/app/bootstrap.tscn`) | exists (`src/app/bootstrap.tscn`) |
| Core map & HUD host scene (`src/ui/greybox/map_screen.tscn`, `src/ui/windows/full_screen_host.gd`) | exists |
| Cross-window UI hosts (`inventory_window.gd`, `character_window.gd`, `abode_screen.gd`, `places_panel.gd`, `item_card_view.gd`) | exists (`src/ui/windows/`) |
| Custom tooltip & Esc unwind stack (`src/ui/tooltip/tooltip_layer.gd`, `src/ui/hud/esc_router.gd`) | exists |
| Core simulation, DB, economy & refining baseline (`world_db.gd`, `refinery.gd`, `game_session.gd`, `game_query.gd`, `money_ledger.gd`, `world_money.gd`, `world_economy.gd`, `craft_economy.gd`) | exists (`src/gameplay/`) |
| Baseline JSON configs (`crafting_refining.json`, `items_artifacts.json`, `items_named.json`, `map_works.json`, `economy.json`, `world_generation.json`) | exists (`assets/data/`) |
| Automated test runner (`addons/gdUnit4/bin/GdUnitCmdTool.gd`, `tools/run-tests-parallel.sh`) | exists |
| `RefiningWindow` 4-tab workbench UI (`src/ui/windows/refining_window.gd`) | built by `m1-ar-007` |
| 21st `WorldDB` `"auctions": "c"` table & `MarketAppraisal` (`src/gameplay/economy/market_appraisal.gd`, `src/gameplay/items/item_sets.gd`) | built by `m1-mk-001` |

---

## Capacity

- **Sprint Window**: 2 calendar weeks (`2026-12-01` to `2026-12-14`, 10 working days)
- **Team Profile**: `team.size: individual` (resolved via `rigor: standard`; note `production/plans/phase-c-milestones.md` labels the macro staging cadence `small` — Sprint 1 capacity is calibrated realistically to single-developer / AI-assisted single-track execution with no prior sprint velocity data)
- **Total days**: `10.0`
- **Buffer (20%)**: `2.0` days reserved for unplanned work, bug triage, full `JOBS=8` GdUnit4 regression sweeps, and first-sprint velocity calibration
- **Available**: `8.0` days
- **Allocated**: `8.0` days across **8 stories** (strictly within the `6–10` story target for `story_granularity: balanced`)
  - Must Have: `5.5` days (`6` stories — `68.8%` of available capacity)
  - Should Have: `2.5` days (`2` stories — `31.2%` of available capacity)
  - Nice to Have: `0.0` days (`0` stories)

---

## Tasks

### Must Have (Critical Path)

| ID | Task | Agent/Owner | Est. Days | Dependencies | Acceptance Criteria |
|----|------|-------------|-----------|-------------|-------------------|
| `m1-ar-001` | [Refining Data Schema, R2–R4 Materials & Earth-Fire Furnace Config](production/epics/m1-artifact-refining/story-001-refining-data-schema-and-furnace-config.md) (`Config/Data`, `M`) | `gameplay-programmer` (`godot-gdscript-specialist`) | 0.5 | None | `crafting_refining.json` v2 + `earth_fire_furnace` + label fix; 8 R2–R4 materials (`thien_hoa_tinh` ratified `220`) + `beast2` + Continent 11 `S_own > 0`; `refining_data_lint_test.gd` passes (`131` repeatable templates, `< 5 ms` freeze) + smoke report |
| `m1-ar-002` | [Success Odds, Asymptotic Fuel, Furnace Pre-Guards & Knapsack Picker](production/epics/m1-artifact-refining/story-002-success-fuel-furnace-and-knapsack.md) (`Logic`, `M`) | `gameplay-programmer` (`godot-gdscript-specialist`) | 0.75 | `m1-ar-001` | F1 `p_refine` `Breakdown` + `rho_bonus_pp` + clamps; F2 asymptotic fuel cut + 3-guard `CaveAbode.eff_level` + `MapWorks.build` mixed elements; decoupled gates `4a–4g` (zero mutation); two-stage minimal-overshoot knapsack (`< 1 ms` on 200 items) |
| `m1-ar-003` | [Custom Forging Grade Rolls, Affix Bias, `forge_scarred` & Named Blueprints](production/epics/m1-artifact-refining/story-003-custom-grade-affix-and-named-blueprints.md) (`Logic`, `M`) | `gameplay-programmer` (`godot-gdscript-specialist`) | 1.0 | `m1-ar-001`, `m1-ar-002` | F3 `grade_cap`/`forge_scarred`/Khí vận crit/F8 XP + `ADR-0002` draw order; F4 `>= 25%` affix bias + variant convergence; `artifact_blueprint` rarity/0-season `learn_blueprint`/Bind-on-Forge Named Forging; `rarity >= 1` catalyst validator |
| `m1-ar-004` | [Tier Raising, Master Commissions (W4), Affix Tempering & Anti-Arbitrage](production/epics/m1-artifact-refining/story-004-tier-raising-commissions-and-tempering.md) (`Logic`, `M`) | `gameplay-programmer` (`economy-designer` for `W4`) | 1.0 | `m1-ar-002`, `m1-ar-003` | Personal Tier Raise + permanent `bound: true` across death; Option A Master Commission + player-excluded `seat_holder_realm_index` + **`W4`** Closed/Embargoed/Hostile refusal gates; Tempering Modes A & B (crit-disabled proof); telescoping & fine-grid Formula J invariants (`< 2 s`) |
| `m1-ar-005` | [Natal Treasure Attunement, Slot Priority, Step 9b Nourishment & Cap `#3` (W4)](production/epics/m1-artifact-refining/story-005-natal-bond-step9b-and-cap3.md) (`Logic`, `M`) | `gameplay-programmer` (`godot-gdscript-specialist`) | 0.75 | `m1-ar-001`, `m1-ar-002` | 1-season `attune_natal` (0 off-by-one) + uncapped `natal_mult` in `CombatPower`/`FighterCompiler`; dual slot priority (`single_artifact`) + **`W4`** Cap `#3` `+1` slot keyed on `c.natal_item_id != ""`; Step 9b pause/resume + mid-combat immunity + break penalties (`< 0.5 ms`) |
| `m1-ar-006` | [Session Actions, `GameQuery` Facade, `MoneyLedger` Conservation & `SAVE_VERSION = 3` Persistence](production/epics/m1-artifact-refining/story-006-session-economy-and-save-integration.md) (`Integration`, `L`) | `gameplay-programmer` (`lead-programmer` review) | 1.5 | `m1-ar-001`, `m1-ar-002`, `m1-ar-003`, `m1-ar-004`, `m1-ar-005` | All 1-season/0-season `GameSession` actions + `discard_bound_artifact` + pure-peek `GameQuery` (`<= 50 / 16 ms`); Formula I + `MoneyLedger` Formula H `|gap| < 1e-6` + `CraftEconomy` `v_mat[t]` + `WorldMoney.season` step 4b + `AC-RE-51`; multi-season Step 9b + `succeed_heir()` + `SAVE_VERSION = 3` round-trip + legacy `nurtured_id` migration |

### Should Have

| ID | Task | Agent/Owner | Est. Days | Dependencies | Acceptance Criteria |
|----|------|-------------|-----------|-------------|-------------------|
| `m1-ar-007` | [`RefiningWindow` Workbench UI & Cross-Window Touchpoints](production/epics/m1-artifact-refining/story-007-refining-window-and-cross-window-ui.md) (`UI`, `L`) | `ui-programmer` (`godot-specialist`) | 1.5 | `m1-ar-004`, `m1-ar-005`, `m1-ar-006` | 4-tab `RefiningWindow` (`FullScreenHost` `1440 px`) + W4 UI disables + `BackgroundCall` busy discipline + R6 Result Card; two lock regimes + 7-tier precedence + Keyboard/Gamepad/`EscRouter`/AccessKit/`TextNorm.fold()`; `AbodeScreen`/`MapScreen`/`CharacterWindow`/`InventoryWindow` touchpoints + `ui_frontend_rule_test.gd` & `ui_no_builtin_tooltips_test.gd`; retained dual-resolution screenshots (`1280×720`, `1920×1080` `100%/150%`) in `production/qa/evidence/` |
| `m1-mk-001` | [WorldDB `"auctions"` Table, `SAVE_VERSION = 3` Round-Trip & Option A Appraisal Foundation](production/epics/m1-market-economy/story-001-worlddb-auctions-table-and-option-a-appraisal-foundation.md) (`Integration`, `M`) | `gameplay-programmer` (`godot-gdscript-specialist`) | 1.0 | None *(sequence shared `item_factory.gd`/`item_rarity.gd`/`market.gd` edits cleanly with `m1-ar-003/004/006`)* | 21st `WorldDB` table `"auctions": "c"` + additive `SAVE_VERSION = 3` round-trip + non-decay prefixes; Option A `grade.value_mult` (`[1.0, 1.35, 1.9, 2.8, 4.0]`) + `round_half_up()` + `ItemSets.set_of()` + `V_appraised` monotonicity; 8-key `add_or_merge` + Tier-2 `qty == 1` split + 7-kind market enablement; `<= 2.0 s` p95 / `<= 25 MiB` save/load benchmark |

### Nice to Have

| ID | Task | Agent/Owner | Est. Days | Dependencies | Acceptance Criteria |
|----|------|-------------|-----------|-------------|-------------------|
| — | *None — Sprint 1 is intentionally scoped to 8 stories (within the `6–10` `balanced` range) to protect Must Have delivery and the 20% buffer. `m1-artifact-refining/story-008` (`Visual/Feel`, `S`) and the remaining 26 Ready M1 stories (`m1-talismans/story-001..008`, `m1-spirit-beasts/story-001..009`, `m1-market-economy/story-002..010`) remain queued in the M1 backlog for Sprint 2+.* | — | — | — | — |

### Execution Order & Parallelism Notes

1. **Wave 1 (Days 1–2):** `m1-ar-001` (`0.5d`) unlocks `m1-ar-002` (`0.75d`); `m1-mk-001` (`WorldDB` `"auctions"` + `ItemSets`) can be prototyped on non-overlapping files (`world_db.gd`, `item_sets.gd`, `market_appraisal.gd`, `world_generation.json`) or executed cleanly right after `m1-ar-006` to eliminate merge overlap on `item_factory.gd`, `item_rarity.gd`, and `market.gd`.
2. **Wave 2 (Days 2–4):** Once `m1-ar-002` lands, `m1-ar-003` (`1.0d`) → `m1-ar-004` (`1.0d`) and `m1-ar-005` (`0.75d`, Natal bond + Step 9b + Cap `#3`) are independent and can proceed in parallel or tight sequence.
3. **Wave 3 (Days 5–6):** `m1-ar-006` (`1.5d`) integrates all five `#16` stories into `GameSession`, `GameQuery`, `MoneyLedger`, `WorldMoney.season` step 4b, and `SAVE_VERSION = 3` — closing the Must Have critical path.
4. **Wave 4 (Days 7–8):** `m1-ar-007` (`1.5d`) builds `RefiningWindow` + cross-window touchpoints and captures retained run-and-observe screenshots; `m1-mk-001` (`1.0d`) closes the 21st table + Option A appraisal foundation, unlocking Sprint 2 parallelization across `#18` Talismans, `#19` Spirit Beasts, and `#20` Market.

---

## Carryover from Previous Sprint

| Task | Reason | New Estimate |
|------|--------|-------------|
| None | Sprint 1 is the first sprint of the project (no prior sprints exist). | — |

---

## Risks

| Risk | Probability | Impact | Mitigation |
|------|------------|--------|------------|
| **Uncalibrated first-sprint velocity (`team.size: individual`)** — no prior sprint throughput exists, so `L` stories (`m1-ar-006`, `m1-ar-007`) could overrun estimates. | Medium | Medium | Must Have is capped at `5.5 / 8.0` available days (`68.8%`) with a `2.0`-day (20%) buffer intact; if Must Have slips, defer `m1-mk-001` or `m1-ar-007` cleanly to Sprint 2 without jeopardizing `#16` core runtime or `W4` gates. |
| **Shared file overlap between `#16` (`m1-ar-003/004/006`) and `#20` (`m1-mk-001`)** on `item_factory.gd`, `item_rarity.gd`, `market.gd`, and `items_artifacts.json` (`grade.value_mult`). | Medium | Medium | Sequence `m1-mk-001` after `m1-ar-006` (or isolate non-overlapping files first) and run `refining_economy_invariants_test.gd` + `market_auctions_save_foundation_test.gd` together to verify `#16` Formula J and Option A `grade.value_mult` parity. |
| **Godot 4.7.1 HIGH-risk UI/Accessibility APIs (`m1-ar-007`, `ADR-0005` / `ADR-0010`)** — dual focus, `AccessibilityServer.AccessibilityLiveMode`, tri-state `== 1` checks, `FEATURE_IME` guards, and zero built-in tooltips. | Medium | High | Follow `control-manifest.md` Godot 4.7.1 rules verbatim; gate `m1-ar-007` on `ui_frontend_rule_test.gd`, `ui_no_builtin_tooltips_test.gd`, and dual-resolution run-and-observe PNGs (`1280×720` & `1920×1080`). |
| **`WorldTicker` `S7_TOTAL` sub-budget headroom (`+2.02–2.59 ms` over `<= 8 ms`)** when `m1-ar-006` adds `WorldMoney.season` step 4b `_workshop_fuel()` burn. | Medium | Medium | Keep step 4b O(markets) with zero `StatSheet` calls inside `WorldTicker.tick()`; measure `S7_TOTAL` delta during `m1-ar-006` integration verification and flag any regression above baseline (`10.015 ms`). |
| **`SAVE_VERSION = 3` additive migration & `MoneyLedger` conservation regressions** across `m1-ar-006` (`nurtured_id` migration, `burn_craft`/`refining_commission`) and `m1-mk-001` (21st table `"auctions"`). | Low | High | Keep `SAVE_VERSION = 3` strictly additive (never bump to `4`), run JSON-normalized deep-equal round-trip tests on both pre-migration 20-table saves and populated 21-table saves, and enforce Formula H `|gap| < 1e-6`. |
| **Continent 11 `S_own > 0` sourcing for the 8 new R2–R4 materials (`m1-ar-001`)** — missing `resource_kind` or site splits would silently drop materials from `WorldEconomy.class_ids`. | Low | Medium | Enforce explicit `resource_kind` + `unit_value` on all 8 rows in `map_resources.json` and gate `m1-ar-001` on `refining_data_lint_test.gd` verifying `S_own > 0` and `beast2` membership. |
| **QA Plan not yet created** — `production/qa/qa-plan-sprint-001-*.md` does not exist yet. | Low | High | Run `/qa-plan sprint` immediately after Sprint 1 approval and before `/dev-story` starts (`Phase 5` gate below). |

---

## Dependencies on External Factors

- **Pre-implementation `/qa-plan sprint`**: Must be authored before the first `/dev-story` run so every Sprint 1 story implements against formal QA test specifications.
- **Pre-Production → Production Gate Re-Check (`/gate-check production`)**: Re-run once `production/sprints/sprint-001.md` is on disk to clear the sole Pre-Production gate blocker and obtain user sign-off to advance `project.stage` to `Production`.
- **Local Godot 4.7.1 Binaries (`C:/Godot/Godot_v4.7.1-stable_win64*.exe`)**: Required for GdUnit4 headless test execution (`tools/run-tests-parallel.sh`), `--quit-after 5` smoke checks, and windowed dual-resolution run-and-observe screenshot capture (`m1-ar-007`).
- **User Desktop Verification (carried non-blocking concern)**: Manual visible-window `ADR-0005` desktop tooltip & NVDA/Narrator check (`1280×720` & `1920×1080`) and first remote GitHub push verifying `.github/workflows/tests.yml` (non-blocking for Sprint 1 coding).
- **Explicit Non-Dependencies (Isolated from Sprint 1)**: `#38` Audio (`design/audio/`), Phase D beast portrait painting (`assets/portraits/`), M2 `#24` NPC lazy Natal/`cast_ratings.json`, and M3 `#34` `.po` localization / `#39` `TR-dao-001` ADR do not block any Sprint 1 story.

---

## QA Plan

QA plan: run `/qa-plan sprint` before implementation begins.

---

## Definition of Done for this Sprint

- [ ] All Must Have tasks (`m1-ar-001` through `m1-ar-006`) completed and closed via `/story-done`
- [ ] All completed stories pass every Acceptance Criterion and QA Test Case in their story files
- [ ] QA plan exists (`production/qa/qa-plan-sprint-001-[date].md`, from `/qa-plan sprint`) before implementation begins
- [ ] All Logic and Integration stories have passing GdUnit4 automated unit/integration tests (`addons/gdUnit4/bin/GdUnitCmdTool.gd` / `tools/run-tests-parallel.sh`, `0` failures, `0` skipped, `0` orphan leaks / exit `101`), including `W4` unit tests, Formula H `|gap| < 1e-6` conservation, and `SAVE_VERSION = 3` deep-equal round-trips
- [ ] All Config/Data stories (`m1-ar-001`) have passing load-time data lint + smoke evidence (`production/qa/smoke-m1-artifact-refining-data.md`)
- [ ] Every player-observable / UI story (`m1-ar-007`) is launched and observed per `.agents/docs/run-and-observe.md`, passes `ui_frontend_rule_test.gd` and `ui_no_builtin_tooltips_test.gd`, and retains dual-resolution screenshots (`1280×720` & `1920×1080`) in `production/qa/evidence/`
- [ ] Smoke check passed (`/smoke-check sprint`) and full `JOBS=8` GdUnit4 regression suite verified green at sprint close
- [ ] QA sign-off report: `APPROVED` or `APPROVED WITH CONDITIONS` (`/team-qa sprint`)
- [ ] No S1 or S2 bugs open in delivered Sprint 1 features
- [ ] Design documents and `production/sprint-status.yaml` updated for any deviations or status transitions
- [ ] Code reviewed against `docs/architecture/control-manifest.md` (`Manifest Version: 2026-11-29`) and committed on own paths per repo rules
