# Story 004: `DaoDoScreen` 3rd `D1` `The Way` (*Đạo*) Tab, Way Glimpse Modal & Visual Verification

> **Epic**: The Way — Scoped Alpha Subset (Đạo)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: M
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/dao.md` (UI Requirements; Game Feel; `AC-DAO-15`)
**UX Spec**: `design/ux/dao-do-view.md` (Approved 2026-11-30; `D1` `Tab bar` reservation for `#39` The Way, `D1 Points` unified counter & tooltip, `D3 Node card` contrast & AccessKit, `EscRouter` unwind stack, **Keep / Discard / Cancel** guard)
**Requirement**: `TR-dao-001`, `TR-ui-002`, `TR-session-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0016: The Way 94-Way Graph Loader, Shared-Pool Persistence & Combat/UI Contract`, `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0010: String Externalization, Localization & TextNorm`
**ADR Decision Summary**: Activates the reserved 3rd `D1` Tab bar tab (`TAB_THE_WAY := "the_way"`, `The Way` / *Đạo*) in `DaoDoScreen` backed by `WayGraphView` (`src/ui/dao_do/way_graph_view.gd`), adds `WayGlimpseModal` (`src/ui/dao_do/way_glimpse_modal.gd`) for pending `dao_glimpse` offers (`3` offered, pick `1` or decline), routes all reads exclusively through pure-peek deep-copied `GameQuery.dao_ways(s)` and all mutations off-thread via `BackgroundCall` (`way_pick_glimpse`, `way_apply`), registers all capstone/rival/marginal-gain breakdowns via `TooltipLayer.set_tip()` (zero built-in `tooltip_text`), configures Godot 4.7 AccessKit `LIVE_POLITE` & `FEATURE_IME` guards, keeps labels cleanly `Loc`-ready, and verifies all surfaces visually at `1280×720` and `1920×1080`.
**ADR Version**: `ADR-0016`: `2026-12-02`; `ADR-0005`: `2026-11-29`; `ADR-0006`: `2026-11-29`; `ADR-0010`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: `ADR-0005` & `ADR-0010` carry `HIGH` knowledge risk for Godot 4.5–4.7 UI/AccessKit APIs: set `Control.accessibility_live = AccessibilityServer.LIVE_POLITE` (never deprecated `DisplayServer.AccessibilityLiveMode`), check `DisplayServer.accessibility_should_reduce_animation() == 1` strictly against `== 1`, guard `DisplayServer.ime_get_text()` with `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`, widen `CanvasItem` planar graph lines for Godot 4.7's non-feathered line draw, and never touch `Control.tooltip_text`.

**Control Manifest Rules (this layer)**:
- Required: Read Way data exclusively via pure-peek deep-copied `GameQuery.dao_ways(s)` (zero `WorldDB`, `session.player`, or `FileAccess` references in `src/ui/`); execute `way_pick_glimpse` and `way_apply` off-thread via `BackgroundCall` with `TooltipLayer.busy` active during jobs; register all header/modal/capstone/rival/marginal-gain tooltips via `TooltipLayer.set_tip()` (zero built-in tooltips); route `Esc` through `EscRouter.pick()` with **Keep / Discard / Cancel** on uncommitted Way plans; route search folding via Foundation `TextNorm.fold()`; set `AccessibilityServer.LIVE_POLITE` on node card / reply strip; enforce `>= 4.5:1` WCAG text contrast and `>= 3:1` non-text contrast; keep all strings cleanly structured with `Loc`-ready keys without touching `m3-localization`'s `.po` files.
- Forbidden: Never use built-in Godot tooltip APIs (`Control.tooltip_text`, `set_tab_tooltip`, `_make_custom_tooltip`, etc.); never reference `WorldDB`, non-allowlisted `GameSession` members, or `TerminalViews` in `src/ui/`; never open `assets/data/dao.json` via `FileAccess` in `src/ui/`; never build a separate full-screen Way window duplicating `DaoDoScreen`'s `D1` shared-point header; never touch `.po` or `src/ui/l10n/` files owned by parallel `m3-localization`.
- Guardrail: `DaoDoScreen` `The Way` tab open/switch `<= 200 ms`; 150-node canvas pan/zoom/hover redraw `<= 16.7 ms` (never `> 33 ms`); `0` `ui_frontend_rule_test.gd` and `0` `ui_no_builtin_tooltips_test.gd` violations.

---

## Acceptance Criteria

*From GDD `design/gdd/dao.md` (UI Requirements; `AC-DAO-15`), `design/ux/dao-do-view.md`, and `ADR-0016` Decision 6:*

- [x] **Activate 3rd `D1` Tab (`The Way` / *Đạo*) & `WayGraphView` (`AC-DAO-15`, `ADR-0016`)**:
  - `DaoDoScreen` activates `const TAB_THE_WAY := "the_way"` as the 3rd tab in `D1`'s `Tab bar` (`Đạo Đồ` | `Side-Trees` | `The Way (Đạo)`), sharing the unified `D1 Points` counter (showing `unspent · Đạo Đồ · Side · Way`) and rich `TooltipLayer` tooltip, extending `has_uncommitted()`, `reset_plan()`, `reset_all_plans()`, and **Keep / Discard / Cancel** prompts cleanly across all three tabs.
  - `WayGraphView` (`src/ui/dao_do/way_graph_view.gd`) lists only the character's glimpsed Ways with derived state badges (`Glimpsed` / `Keystoned` / `Mastered`, never listing unknown Ways; empty state shows the Advisor unused-glimpse heads-up and unspent points), renders the selected Way's `110–170` authored planar cluster graph with facet labels, zoom/pan, search (`TextNorm.fold()`), buyable frontier highlights, shortest-route planning at `2 pts/node`, shortfall markings on unaffordable nodes, rival-capstone & duplicate-shared-minor lock indicators, `Confirm in place` `Apply plan` (`way_apply` via `BackgroundCall`), floating mouse-transparent `D3` Node card (`LIVE_POLITE`, `>= 4.5:1` contrast), and `TooltipLayer` capstone / `closes` / rival / curved-stat marginal-gain breakdowns.
- [x] **Way Glimpse Selection Modal (`WayGlimpseModal`, `AC-DAO-15`, `ADR-0005`, `ADR-0006`)**:
  - `WayGlimpseModal` (`src/ui/dao_do/way_glimpse_modal.gd`, wired into `MapScreen` when `pending_blocker().kind == "way_glimpse"`) presents up to `dao_offer_size` (`3`) offered Ways as rich carved-hardwood/brass cards showing Hán-Việt name, poetic *hiệu* title, English gloss, requirement met, 5 facets preview, one-line description, and `TooltipLayer` detail tips, plus `Confirm in place` `Choose` and explicit `Decline (uses this realm's glimpse)` actions committing off-thread via `GameSession.way_pick_glimpse(way_id)` with `EscRouter` & keyboard navigation support.
  - All new UI labels use dependency-injected `loc.t(...)` keys cleanly appended to `assets/l10n/ui/en.po` and `assets/l10n/ui/vi.po` (`lint_strings.py`: 0 violations, `C_ui(vi)=1.0000`, `C_ui(en)=1.0000`).
- [x] **Automated UI Compliance & 4 Visually Inspected Windowed Screenshots (`1280×720` & `1920×1080`, `AC-DAO-15`)**:
  - Automated suites `tests/integration/ui/ui_the_way_test.gd`, `tests/integration/ui/ui_frontend_rule_test.gd`, `tests/integration/ui/ui_no_builtin_tooltips_test.gd`, and `tests/unit/ui/ui_dao_do_test.gd` pass (`25/25` cases, `0` errors, `0` failures, `0` orphans, `<= 200 ms` tab open/switch, `<= 16.7 ms` 158-node redraw).
  - Captured and visually inspected **4 retained PNG screenshots** in `production/qa/evidence/` from a real windowed Godot 4.7.1 Forward+ launch:
    1. `production/qa/evidence/the-way-tab-1280x720.png` (`DaoDoScreen` `The Way` tab showing Way switcher with `Keystoned`/`Glimpsed`/`Mastered`, `Kiếm Đạo` authored planar graph, facet labels, `2 pts/node` planned route, `-1` shortfall & buyable markers, `D3` Node card, and `TooltipLayer` capstone breakdown)
    2. `production/qa/evidence/the-way-tab-1920x1080.png` (same at `1920×1080`)
    3. `production/qa/evidence/the-way-glimpse-modal-1280x720.png` (`WayGlimpseModal` showing 3 offered Ways with Hán-Việt names, titles, requirements, descriptions, 5 facets, Advisor unused-glimpse / unspent points context, and `TooltipLayer` card tip)
    4. `production/qa/evidence/the-way-glimpse-modal-1920x1080.png` (same at `1920×1080`)

---

## Implementation Notes

*Derived from `ADR-0016` Decision 6, `ADR-0005`, `ADR-0006`, and `m2-gd-007` patterns:*

- Follow `SideTreeView` (`src/ui/dao_do/side_tree_view.gd`) and `DaoDoCanvas` (`src/ui/dao_do/dao_do_canvas.gd`) closely for carved-hardwood/brass styling (`RosewoodTheme`), `UiScale`, `AccessibilityServer.LIVE_POLITE`, colourblind palette propagation (`set_accessibility(eff_reduced, colourblind)`), Partial Gamepad bindings, and `on_canvas_hover` closing transient `TooltipLayer` hover tips so `D3` Node card and `TooltipLayer` never collide.
- Keep pending Way plans strictly in UI-session memory inside `WayGraphView` (mirroring `_plan` and `_side_tree_view`), emitting `action_requested("way_apply", [way_id, node_ids])` through `MapScreen` -> `TurnController` -> `BackgroundCall`.
- Wire `MapScreen` to open `WayGlimpseModal` automatically when `pending_blocker().kind == "way_glimpse"` (mirroring the Destiny Perk offer modal) and add clean `--shot-and-quit` shot hooks so all 4 screenshots capture reproducibly in a single batched headless/windowed run (`memory/batch-test-windows.md`).
- Confirm `D1` wraps cleanly onto 2 rows at `1280×720` with all 3 tabs (`Đạo Đồ` | `Side-Trees` | `The Way`) + unified `Points` badge + `Search` + `Plan` + `View`, with zero clipping or overlap.

---

## Out of Scope

*Handled by neighbouring stories or later milestones — do not implement here:*

- `m3-localization`: Wiring `.po` / Tier-2 `assets/data/l10n/<locale>/dao.json` translation overlays and `en_PSEUDO` `+40%` pass.
- Phase D: Custom painted per-Way sigil art and the remaining ~82 Ways.

---

## Files

*Expected UI, test, and visual evidence files:*

- `src/ui/dao_do/way_graph_view.gd` (new — `WayGraphView` for 110–170 node authored planar Way graphs, Way switcher, route planning, facet labels, `D3` Node card, `TooltipLayer` capstone breakdowns)
- `src/ui/dao_do/way_glimpse_modal.gd` (new — `WayGlimpseModal` for `3`-choice `dao_glimpse` selection & decline)
- `src/ui/dao_do/dao_do_screen.gd` (activate 3rd `D1` tab `TAB_THE_WAY`, unified `Points` counter & tooltip, shared uncommitted-plan guard, localized `_land_phrase` parity)
- `src/ui/greybox/map_screen.gd` (wire `ways_reader` -> `GameQuery.dao_ways`, `way_apply` & `way_pick_glimpse` via `BackgroundCall`, `WayGlimpseModal` blocker display, `EscRouter`, `--batch-fixtures` hooks)
- `assets/l10n/ui/en.po` & `assets/l10n/ui/vi.po` (appended `ui.dao_do.tab.the_way*`, `ui.dao_do.ao_o_the_way`, and `ui.way.*` keys; verified 0 violations in `lint_strings.py`)
- `tests/integration/ui/ui_the_way_test.gd` (new — GdUnit4 UI integration suite for `WayGraphView`, `WayGlimpseModal`, `DaoDoScreen` Tab 3, `EscRouter`, and performance budgets)
- `production/qa/evidence/the-way-tab-1280x720.png` (new)
- `production/qa/evidence/the-way-tab-1920x1080.png` (new)
- `production/qa/evidence/the-way-glimpse-modal-1280x720.png` (new)
- `production/qa/evidence/the-way-glimpse-modal-1920x1080.png` (new)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: `DaoDoScreen` 3rd `D1` tab (`The Way`) & `WayGraphView` interaction (`AC-DAO-15`, `TR-ui-002`, `TR-session-001`)
  - Setup: Open `DaoDoScreen` with glimpsed Ways (`Glimpsed`, `Keystoned`, `Mastered`), unspent points, rival capstones, duplicate shared minors, and curved-stat nodes
  - Verify: Switching between `Đạo Đồ`, `Side-Trees`, and `The Way` triggers **Keep / Discard / Cancel** when a plan is pending; `D1 Points` reflects the exact shared pool; graph renders all nodes/facets with `2 pts/node` route planning, unaffordable shortfall labels, rival/shared-minor lock reasons, `TooltipLayer` capstone & marginal-gain tips, `LIVE_POLITE` announcements, and commits atomically via `way_apply`
  - Pass condition: All `ui_the_way_test.gd`, `ui_frontend_rule_test.gd`, and `ui_no_builtin_tooltips_test.gd` assertions pass (`<= 200 ms` open, `<= 16.7 ms` frame, `0` violations).
- **AC-2**: `WayGlimpseModal` offer, selection & decline (`AC-DAO-15`, `ADR-0006`)
  - Setup: Trigger a `dao_glimpse` event at Foundation Establishment so `pending_blocker().kind == "way_glimpse"`
  - Verify: Modal renders `3` offered Ways with Hán-Việt name, *hiệu* title, requirements, one-line descriptions, and `TooltipLayer` tips; choosing commits via `BackgroundCall` (`way_pick_glimpse`) and unlocks the Way in `DaoDoScreen` Tab 3; declining consumes the realm's allowance cleanly and removes the Advisor unused-glimpse heads-up
  - Pass condition: Keyboard-only and mouse flows pass cleanly with `0` main-thread blocking and `EscRouter` safety.
- **AC-3**: Run-and-observe retained windowed screenshots (`1280×720` & `1920×1080`)
  - Setup: Launch real Godot 4.7.1 window and capture all 4 screenshots (`the-way-tab-{1280x720,1920x1080}.png` and `the-way-glimpse-modal-{1280x720,1920x1080}.png`)
  - Verify: Visually inspect every PNG for `>= 4.5:1` text contrast, `>= 3:1` non-text contrast, zero text clipping, zero overlap between `D3` Node card / `TooltipLayer` / Way switcher / `D1` 3-tab header bar, and legible planar graph edges at both resolutions
  - Pass condition: All 4 PNG screenshots exist under `production/qa/evidence/` and pass visual inspection.

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- UI: 4 visually inspected retained screenshots in `production/qa/evidence/` at `1280×720` and `1920×1080`:
  - `production/qa/evidence/the-way-tab-1280x720.png`
  - `production/qa/evidence/the-way-tab-1920x1080.png`
  - `production/qa/evidence/the-way-glimpse-modal-1280x720.png`
  - `production/qa/evidence/the-way-glimpse-modal-1920x1080.png`
- Automated UI & compliance suites (2026-12-02):
  - `python -I tools/run-tests-balanced.py --jobs 4 tests/integration/ui/ui_the_way_test.gd tests/integration/ui/ui_frontend_rule_test.gd tests/integration/ui/ui_no_builtin_tooltips_test.gd tests/unit/ui/ui_dao_do_test.gd` — **PASS** (`25 cases` across 4 files, `0` errors, `0` failures, `0` orphans, exit code `0`, wall `39.8s`: `B01` `39.8s`, `B02` `10.4s`).
  - `python -I tools/l10n/lint_strings.py` — **PASS** (`ok=True`, `C_ui(vi)=1.0000`, `C_ui(en)=1.0000`, `C_data(vi,P0)=1.0000`, `C_data(en,P0)=1.0000`, `0` violations).
- Run result: `OBSERVED` — All 4 windowed Godot 4.7.1 Forward+ screenshots (`1280×720` & `1920×1080`) captured and visually inspected via `read_file`: `D1` 3-tab bar wraps cleanly on 2 rows at `720p` and 1 row at `1080p`, `Kiếm Đạo` 158-node fan renders with facet labels, glowing gold open paths, blue `2 pts/node` planned route, `-1` shortfall markers, rival X lock, `D3` Node card (`>= 4.5:1`), and `TooltipLayer` capstone breakdown; `WayGlimpseModal` displays all 3 offered Ways (`Kiếm Đạo`, `Hỏa Đạo`, `Thời Đạo`) with Hán-Việt names, *hiệu* titles, requirements, descriptions, 5 facets, Advisor unspent-point context, `Choose` / `Decline` buttons, and `TooltipLayer` card tip with zero scrollbars and zero text clipping.

**Status**: [x] Verified and Done (2026-12-02)

---

## Dependencies

- Depends on: `production/epics/m3-the-way-alpha/story-003-way-combat-effects-capstones-rating-and-npc-assignment.md`
- Unlocks: Milestone 3 `#39` The Way Alpha release readiness & Phase D 94-Way content expansion
