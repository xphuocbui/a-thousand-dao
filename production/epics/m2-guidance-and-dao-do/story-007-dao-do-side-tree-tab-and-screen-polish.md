# Story 007: `#10` Đạo Đồ Dedicated Side-Tree Tab (Cultivation Technique & Item Mini-Trees) & `DaoDoScreen` Polish

> **Epic**: Guidance Layer & Đạo Đồ Polish (Tầng Chỉ Dẫn & Đạo Đồ)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: M
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/dao-do.md` (Core Rules 1, 2, 6, 16; UI Requirements; Known gaps in the build — Side-tree tab; `AC-KMD-56`, `AC-KMD-57`), `design/research/side-trees-thoughts.md`
**UX Spec**: `design/ux/dao-do-view.md` (Approved 2026-11-30; `D1` `Tab bar` reservation, `D1 Points` tooltip, Start chooser 9-point previews, `D3 Node card` AccessKit & WCAG contrast, Open Question 4 implementation follow-ups)
**Requirement**: `TR-dao-002`, `TR-ui-002`, `TR-session-001`, `TR-save-004`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0004: Đạo Đồ from the Drawn Map`, `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0011: Save Format & WorldDB Persistence`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: Keeps the frozen v5 Đạo Đồ map (`assets/data/dao_do_map.json`, 8,051 nodes / 7,289 Dao marks) untouched while placing cultivation-technique and item mini-trees in their own `D1` Side-Tree tab sharing the single Đạo Đồ point pool (`ADR-0004`), persists side-tree ranks additively under `SAVE_VERSION = 3` (`ADR-0011`), routes all mutations off-thread via `GameSession` and all screen reads via pure-peek deep-copied `GameQuery` (`ADR-0006`), feeds side-tree modifiers cleanly into `StatSheet` (`ADR-0013`), and registers all `D1` header tooltips via `TooltipLayer` + `EscRouter` + Godot 4.7 AccessKit live modes (`ADR-0005`).
**ADR Version**: `ADR-0004`: `2026-11-19`; `ADR-0005`: `2026-11-29`; `ADR-0006`: `2026-11-29`; `ADR-0011`: `2026-11-29`; `ADR-0013`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: `ADR-0005` carries `HIGH` knowledge risk for Godot 4.5–4.7 UI/AccessKit APIs: set `Control.accessibility_live = AccessibilityServer.LIVE_POLITE` on `D3 Node card` and `D4 Reply strip` (never deprecated `DisplayServer.AccessibilityLiveMode`), check `DisplayServer.accessibility_should_reduce_animation() == 1` strictly against `== 1`, guard `DisplayServer.ime_get_text()` with `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`, and widen `CanvasItem` links for Godot 4.7's non-feathered line draw if needed.

**Control Manifest Rules (this layer)**:
- Required: Load side-tree definitions strictly through `DataRegistry`/`GameData` (never direct `FileAccess` in `src/ui/`); keep `GameQuery.dao_do()` / `GameQuery.side_trees()` pure-peek deep copies (`duplicate(true)`) leaving `session.to_dict()` and `session.rng` bitwise identical; register all `D1` tooltips via `TooltipLayer.set_tip()` (zero built-in `Control.tooltip_text`); route `Esc` through `EscRouter.pick()` (closing pending plans with **Keep / Discard / Cancel**); route search folding via `TextNorm.fold()` (never `WorldDB.fold()`); enforce `>= 4.5:1` text contrast on `D3 Node card` and `>= 3:1` non-text contrast.
- Forbidden: Never attach cultivation-technique or item mini-trees onto the frozen v5 Đạo Đồ map (`assets/data/dao_do_map.json`); never add a separate point pool (Side-Trees spend the same shared Đạo Đồ unspent points); never bump `SAVE_VERSION` to `4` for additive side-tree rank storage; never pull M3 `#39` The Way live graphs or M3 `.po`/`Loc`/`en_PSEUDO` work into M2.
- Guardrail: `DaoDoScreen` cached re-open `<= 200 ms`; canvas/side-tree pan, zoom, and hover redraws stay `<= 16.7 ms` (never `> 33 ms`); `StatSheet.build()` `< 0.5 ms`.

---

## Acceptance Criteria

*From GDD `design/gdd/dao-do.md` (Rules 1, 2, 6; UI Requirements; `AC-KMD-56`, `AC-KMD-57`) and UX Spec `design/ux/dao-do-view.md`:*

- [x] **Shared-Pool Side-Tree Data Contract, `GameSession` Actions, `StatSheet` Integration & Save Persistence (`TR-dao-002`, `TR-save-004`, `TR-session-001`)**: Cultivation-technique and tree-bearing item mini-trees load read-only via `DataRegistry`/`GameData` (`assets/data/dao_do_side_trees.json`, `schema_version: 1`, small templated 10–30 node trees with ranked nodes) without modifying `assets/data/dao_do_map.json`; spending a point in a side tree deducts from the exact shared Đạo Đồ unspent point pool (`points_total - open_dao_marks - side_tree_points_spent - way_points_spent`, no refunds/respec), enforces parent adjacency and rank caps, routes active side-tree modifiers/effects cleanly into `StatSheet.build()` (with source `"Side-Tree: <tree> — <node> R<rank>"`), persists `Character.side_tree_ranks` additively under `SAVE_VERSION = 3` (clean save/load round-trip), and exposes `GameSession.side_tree_apply(tree_id, allocations)` (`## Action.`, `_guard()`-protected) and pure-peek deep-copied `GameQuery.side_trees(s)` leaving `session.to_dict()` and `session.rng.state` bitwise identical.
- [x] **`D1` Dedicated Side-Tree Tab & `DaoDoScreen` UX Polish (`dao-do-view.md`, `AC-KMD-56`, `AC-KMD-57`)**: `DaoDoScreen` activates the `D1` `Tab bar` hosting `Đạo Đồ` and `Side-Trees` (sharing one unified `Points` counter; `#39` The Way tab remains cleanly hidden/deferred until M3) with a side-tree switcher listing every cultivated technique and tree-bearing item the character holds, ranked node preview/planning, `Confirm in place` `Apply plan`, `Reset plan`, and **Keep / Discard / Cancel** guard on tab switch or Back with an uncommitted plan; populates `GameQuery.dao_do(s)` with **Start chooser 9-point neighbourhood previews (`preview_9pt`)** and **`D1 Points` `TooltipLayer` tooltip** (next point sources, aggregated pending-plan net stat summary, `bt_tree` curve summary, and held/suppressed capabilities list with reasons, including *Sun That Never Sets* suppressing Cap `#20` and rival keystones `#16`/`#17`); wires `AccessibilityServer.LIVE_POLITE` announcements on `D3 Node card` and `D4 Reply strip`; tunes `D3 Node card` stat/note colors to `>= 4.5:1` WCAG contrast; and adds the red-green colorblind Wood/Fire land swap palette + canonical Partial Gamepad bindings (`Left stick` pan, `LT`/`RT` zoom, `D-pad` spatial step, `A` plan, `Y` tooltip, `B` back).
- [x] **Run-and-Observe Retained Visual Evidence (`1280×720` & `1920×1080`)**: Automated integration tests (`dao_do_side_trees_test.gd` + `ui_frontend_rule_test.gd` + `ui_no_builtin_tooltips_test.gd`) pass with `0` violations and `<= 200 ms` re-open / `<= 16.7 ms` frame times; and retained screenshots in `production/qa/evidence/` visually verify the `Đạo Đồ` tab (`D1` tab bar, `D1 Points` tooltip, `D3 Node card` contrast, compact `1280×720` minimap non-overlap) and the `Side-Trees` tab (tree switcher, ranked node planning, shared point budget) at both `1280×720` and `1920×1080`.

---

## Implementation Notes

*Derived from `ADR-0004`, `ADR-0005`, `ADR-0006`, `ADR-0011`, and `ADR-0013` Implementation Guidelines:*

- Create `assets/data/dao_do_side_trees.json` (`schema_version: 1`) with clean templated mini-tree layouts for cultivated techniques and tree-bearing items, validated via `DataRegistry` at boot (`ADR-0012`) and never altering `assets/data/dao_do_map.json` (`8,051` nodes / `7,289` Dao marks remain intact).
- Keep all pending side-tree plans strictly in UI-session memory inside `DaoDoScreen` (identical to the main Đạo Đồ pending plan per `dao-do-view.md:182`), emitting `action_requested("side_tree_apply", [tree_id, allocations])` through `MapScreen` -> `TurnController` -> `BackgroundCall` on confirmed Apply.
- Ensure `D3 Node card` and `TooltipLayer` coexistence obeys `dao-do-view.md:114–118` (hovering the canvas closes transient `TooltipLayer` hover tips so two overlays never collide).
- Keep all labels cleanly keyed/structured for future M3 localization without importing M3 `.po` files or `Loc` in M2.

---

## Out of Scope

*Handled by neighbouring stories or later milestones — do not implement here:*

- Story 006: The 4 pending out-of-fight Đạo Đồ Effects (*Alchemist's Heart*, *Earth Vein Tap*, *Spirit Garden*, *Sun That Never Sets*) and *Burning Lifespan* `life_costs` hook.
- M3 (`m3-the-way-alpha`, `m3-localization`): `#39` The Way (`dao.json`) tab activation, `.po` catalogs, `Loc`/`LocaleFormat` wiring, `en_PSEUDO` `+40%` verification, and NVDA screen-reader live QA pass.
- Phase D: Final painted icon art polish for Đạo Đồ nodes and low-zoom canvas land-name lettering.

---

## Files

*Implemented code, data, test, and visual evidence files:*

- `assets/data/dao_do_side_trees.json` (new, `schema_version: 1`, 10 templates: 7 technique + 3 item)
- `src/gameplay/dao_do/side_tree.gd` (new, `SideTree`)
- `src/gameplay/dao_do/dao_do_tree.gd`
- `src/gameplay/character/character.gd`
- `src/gameplay/character/stat_sheet.gd`
- `src/gameplay/session/game_session.gd`
- `src/gameplay/session/game_query.gd`
- `src/ui/dao_do/side_tree_view.gd` (new, `SideTreeView`)
- `src/ui/dao_do/dao_do_canvas.gd`
- `src/ui/dao_do/dao_do_screen.gd`
- `src/ui/greybox/map_screen.gd`
- `tests/integration/dao_do/dao_do_side_trees_test.gd` (new)
- `production/qa/evidence/dao-do-side-tree-tab-1280x720.png` (new)
- `production/qa/evidence/dao-do-side-tree-tab-1920x1080.png` (new)
- `production/qa/evidence/dao-do-polish-points-tooltip-1280x720.png` (new)
- `production/qa/evidence/dao-do-polish-points-tooltip-1920x1080.png` (new)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Shared-pool Side-Tree data contract, `GameSession.side_tree_apply()`, `StatSheet` & `SAVE_VERSION = 3` persistence
  - Setup: Load a cultivator with unspent Đạo Đồ points, a cultivated technique with a side tree, and a tree-bearing item
  - Verify: `DataRegistry` loads `assets/data/dao_do_side_trees.json` cleanly while `dao_do_map.json` stays `8,051` nodes / `7,289` Dao marks; `GameQuery.side_trees(s)` returns deep copies leaving `session.to_dict()`/`rng.state` bitwise identical; `side_tree_apply()` enforces adjacency, rank cap, and shared point pool (all-or-nothing refusal when points are short or blocking modal active); `StatSheet.build()` includes active side-tree modifiers; and save/load round-trips `Character.side_tree_ranks` identically under `SAVE_VERSION = 3`
  - Pass condition: All automated logic and persistence assertions in `dao_do_side_trees_test.gd` pass with zero errors or orphan leaks.
- **AC-2**: `D1` Side-Tree tab & `DaoDoScreen` UX polish (`dao-do-view.md`, `AC-KMD-56`, `AC-KMD-57`)
  - Setup: Open `DaoDoScreen` at `1280×720` and `1920×1080` across no-start, unspent-points, held/suppressed capability, colorblind-mode, and Side-Trees tab states
  - Verify: `D1` `Tab bar` switches cleanly between `Đạo Đồ` and `Side-Trees` (triggering **Keep / Discard / Cancel** when a plan is pending); Start chooser exposes `9`-point neighbourhood previews via `TooltipLayer`; `D1 Points` tooltip shows next point sources, pending-plan net stats, `bt_tree`, and held/suppressed capabilities; `D3 Node card` and `D4 Reply strip` configure `AccessibilityServer.LIVE_POLITE`; colorblind mode swaps Wood/Fire palette; and `EscRouter` unwinds cleanly with `TooltipLayer.busy` active during `BackgroundCall`
  - Pass condition: Keyboard-only, mouse, and Partial Gamepad flows operate cleanly with `0` built-in tooltip / frontend-rule violations and re-open `<= 200 ms` / frame `<= 16.7 ms`.
- **AC-3**: Run-and-observe retained screenshots (`1280×720` & `1920×1080`)
  - Setup: Launch the real Godot 4.7.1 window and capture `DaoDoScreen` on both the `Đạo Đồ` tab (showing `D1` tab bar, `D1 Points` tooltip, and `D3 Node card`) and the `Side-Trees` tab at `1280×720` and `1920×1080`
  - Verify: Visually inspect all 4 retained PNGs in `production/qa/evidence/` for `>= 4.5:1` text contrast on `D3 Node card`, `>= 3:1` non-text contrast, zero overlap between `D3 Node card` and `DaoDoMinimap`, clean `D1` wrapping at `1280×720`, and clear shared-point budget display
  - Pass condition: All 4 PNG screenshots exist under `production/qa/evidence/` and pass visual inspection (`dao-do-side-tree-tab-1280x720.png`, `dao-do-side-tree-tab-1920x1080.png`, `dao-do-polish-points-tooltip-1280x720.png`, `dao-do-polish-points-tooltip-1920x1080.png`).

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- UI: Retained screenshots in `production/qa/evidence/` (all visually inspected at `1280×720` and `1920×1080`, zero clipping/overlap):
  - `production/qa/evidence/dao-do-side-tree-tab-1280x720.png`
  - `production/qa/evidence/dao-do-side-tree-tab-1920x1080.png`
  - `production/qa/evidence/dao-do-polish-points-tooltip-1280x720.png`
  - `production/qa/evidence/dao-do-polish-points-tooltip-1920x1080.png`
- Automated UI & integration test: `tests/integration/dao_do/dao_do_side_trees_test.gd` — must exist and pass under GdUnit4 (alongside `ui_frontend_rule_test.gd` and `ui_no_builtin_tooltips_test.gd`)

**Status**: [x] Complete & verified (2026-12-01)
- **Automated GdUnit4 (`python -I tools/run-tests-balanced.py --jobs 4`, exit code 0, 42/42 cases, 0 errors, 0 failures, 0 orphans)**:
  - `tests/integration/dao_do/dao_do_side_trees_test.gd` (4/4 PASS — `reopen_ms=6.72 ms <= 200 ms`, `frame_ms=0.61 ms <= 16.7 ms`)
  - `tests/unit/dao_do/dao_do_out_of_fight_effects_test.gd` (PASS)
  - `tests/unit/session/save_load_hardening_test.gd` (9/9 PASS)
  - `tests/integration/ui/ui_frontend_rule_test.gd` (PASS, 0 violations)
  - `tests/integration/ui/ui_no_builtin_tooltips_test.gd` (PASS, 0 violations)
  - `tests/unit/ui/ui_dao_do_test.gd` (PASS)
- **Run result: OBSERVED** — All 4 windowed Godot 4.7.1 PNG screenshots visually inspected (`dao-do-side-tree-tab-1280x720.png`, `dao-do-side-tree-tab-1920x1080.png`, `dao-do-polish-points-tooltip-1280x720.png`, `dao-do-polish-points-tooltip-1920x1080.png`): `D1` Tab bar (`Đạo Đồ` + `Side-Trees`, `#39` The Way hidden), unified shared `Points` badge & rich `TooltipLayer` tooltip (shared pool breakdown, next point sources, pending-plan net stats, `bt_tree` curve, held/suppressed Cap `#20`), `SideTreeView` switcher + ranked graph + `LIVE_POLITE` inspector, `D3 Node card` `>= 4.5:1` contrast, and compact `160 px` minimap all render cleanly with zero clipping or overlap at both `1280×720` and `1920×1080`.

---

## Dependencies

- Depends on: `production/epics/m2-guidance-and-dao-do/story-006-dao-do-out-of-fight-tree-effects.md`
- Unlocks: None
