# Story 006: Birth & Succession Destiny Perk Picker UI, Character Sheet *Fate & life* Tab & Breakthrough Breakdown Polish

> **Epic**: Progression Edges (Thiên Mệnh & Cơ Duyên) (`m2-progression-edges`)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/progression-edges.md` (`#11`, Rules 4f, 8c–d, `PE-B01`, `PE-B02`, `PE-B03`, `AC-PE-08`, `AC-PE-10a`, `AC-PE-10b`) · **UX Spec**: `design/ux/birth-creation.md` *(authored & approved via `/ux-design` + `/ux-review` prior to UI implementation)* and `design/ux/character-sheet.md` (*Fate & life* tab)
**Requirement**: `TR-session-001`, `TR-ui-002`, `TR-ui-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade and Frontend Rule`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: Renders the interactive Birth/Succession Destiny Perk picker (`3` Fated / `8` Self-made / `3 + perk_extra` Continue cards + reload-safe resume banner), Character Sheet *Fate & life* protagonist insets, and itemized `KIND_PERK` Breakthrough Preview tooltips strictly from pure-peek `GameQuery` deep copies and `Breakdown.to_dict().steps` via `TooltipLayer.set_tip()`, dispatching `commit_perk()` off the main thread through `BackgroundCall` with `EscRouter` unwind and AccessKit announcements.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: HIGH risk on Godot 4.7.1 (`ADR-0005` Probe #4): (1) 4.6/4.7 dual focus separates mouse hover from keyboard/gamepad focus; (2) `Control.accessibility_live` uses 4.7's `AccessibilityServer.AccessibilityLiveMode` (`AccessibilityServer.LIVE_OFF`, `LIVE_POLITE`, `LIVE_ASSERTIVE`, NOT `DisplayServer.AccessibilityLiveMode`); (3) compare `DisplayServer.accessibility_*()` tri-state `int` returns strictly against `== 1` (never GDScript truthiness, because `-1` is truthy); (4) guard `DisplayServer.ime_get_text()` with `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`; (5) use `Control.offset_transform_*` for container-safe hover transforms and never check `event.device == 0` for mouse/keyboard detection.

**Control Manifest Rules (this layer)**:
- Required: Register 100% of perk-card, *Fate & life*, and Breakthrough Preview tooltips through `TooltipLayer.set_tip()` rendering structured `Breakdown.to_dict().steps` (never `Breakdown.lines()`); route all `src/ui/` reads strictly through allowlisted `GameSession` / `GameQuery` deep copies (`ADR-0006`); dispatch `new_game`, `succeed_heir`, `succeed_rebirth`, and `commit_perk` off-thread via `BackgroundCall` with `TooltipLayer.close_all()` and host `TooltipLayer.busy: Callable`; route `Esc` strictly through `EscRouter.pick()`; verify with retained run-and-observe screenshots in `production/qa/evidence/`.
- Forbidden: Never use built-in Godot tooltip APIs (`Control.tooltip_text`, `ItemList`/`TabBar` built-in tooltips, `_make_custom_tooltip` — enforced by `ui_no_builtin_tooltips_test.gd`); never reference `WorldDB`, `FileAccess`, `TerminalViews`, or non-allowlisted `GameSession` members from `src/ui/` (`ui_frontend_rule_test.gd`); never rebuild `StatSheet`/`Breakdown` per hover frame; never run `commit_perk()` synchronously on the main UI thread.
- Guardrail: Main-thread frame time stays `<= 16.7 ms` (never `> 33 ms`); tooltip tip `Callable` builds in `<= 1 ms` (`ADR-0005`, `ADR-0006`).

---

## Acceptance Criteria

*From GDD `design/gdd/progression-edges.md` (Rules 4f, 8c–d, `PE-B01..PE-B03`, `AC-PE-08`, `AC-PE-10a`, `AC-PE-10b`) and `design/ux/birth-creation.md`, scoped to this story:*

- [x] **AC-1 (Character Sheet *Fate & life* tab Pillar 2 visibility & itemized Breakthrough Preview `KIND_PERK` tooltips — `AC-PE-10a`)**: In `CharacterWindow` (`src/ui/windows/character_window.gd`) on the *Fate & life* tab: (a) for a protagonist (`fate.edge_on == true`) at realms `r ∈ {0..3}`, the Fate inset visibly displays their Destiny Perk(s), active protagonist gate bonus (`+18 pp` at QR, `+9 pp` at FE, `+2 pp` at CF, `+4 pp` at NS), and remaining fortuitous encounters (`co_duyen_left / co_duyen_limit`, e.g., `3 / 3`); (b) at `r = 4` (Deity Transformation), `co_duyen_left` is hidden/omitted and gate bonus is hidden/`0`; (c) on any NPC sheet or `edge == false` run, all protagonist lines are hidden; and (d) Breakthrough Preview tooltips render itemized per-source `KIND_PERK` lines (`"Thiên mệnh: <perk name>"` and `"Thiên mệnh: nhân vật chính"`) cleanly from `Breakdown.to_dict().steps` via `TooltipLayer.set_tip()`.
- [x] **AC-2 (Interactive Destiny Perk picker for Birth, Continue Succession, `SuccessionScreen` `unheld_perks` clamping, & reload-safe resume — `PE-B01`, `PE-B02`, `PE-B03`, `AC-PE-08`, `AC-PE-10b`)**: Following the approved `design/ux/birth-creation.md` spec: (a) `GameMenu` New Game passes `defer_perk_pick: true` and presents the interactive Destiny Perk picker showing `3` cards in Fated (*Thiên Định*) mode and `8` cards in Self-made (*Tự Định*) mode; (b) `SuccessionScreen.current_unheld_perks()` reads the emitted per-heir `unheld_perks` / `total_perks` (returning `7` for an heir holding `1` perk and clamping `max_perk_extra` accurately against `unheld - 3`), passes `defer_perk_pick: true` on `succeed_heir` / `succeed_rebirth`, and presents the post-Succession `3 + perk_extra` unheld perk picker (skipping cleanly when `unheld == 0`); (c) `MapScreen._on_load_done()` inspects `session.pending_blocker().kind == "perk_pick"` and immediately reopens the Destiny Perk picker with the reload-safe resume banner restoring the exact persisted `pending_perk_offer` (never deadlocking `TurnController`, which displays `"Choose Destiny Perk"` and gates End Turn); and (d) confirming a perk dispatches `commit_perk(perk_id)` off-thread via `BackgroundCall` (`TooltipLayer.close_all()`, single-job busy guard) and unlocks normal play cleanly.
- [x] **AC-3 (Accessibility, keyboard/gamepad + `EscRouter`, architectural boundary tests, & dual-resolution run-and-observe screenshots — `AC-PE-10a`, `AC-PE-10b`)**: Every perk card and action control is reachable by keyboard (`Tab`/arrows/`Enter`/`Q`/`F2`) and gamepad with `EscRouter.pick()` unwind, `Control.accessibility_live` using `AccessibilityServer.LIVE_POLITE` / `LIVE_ASSERTIVE`, `FEATURE_IME`-guarded text input checks, and `== 1` comparisons on any `DisplayServer.accessibility_*()` query; `tests/integration/ui/ui_frontend_rule_test.gd`, `tests/integration/ui/ui_no_builtin_tooltips_test.gd`, and `tests/unit/ui/ui_perk_picker_and_fate_test.gd` pass; and retained run-and-observe screenshots in `production/qa/evidence/` (`birth-perk-picker-1280x720.png`, `birth-perk-picker-1920x1080.png`, `succession-perk-picker-1280x720.png`, `character-sheet-fate-tab-1280x720.png`) confirm zero text clipping, zero overlap, zero horizontal scrollbars, and clean layout across resolutions.

---

## Implementation Notes

*Derived from `ADR-0005`, `ADR-0006`, `ADR-0013`, `design/gdd/progression-edges.md` Rules 4f & 8c–d, and `design/ux/birth-creation.md`:*

- **UX Spec Prerequisite Gate:** Author and obtain `APPROVED` `/ux-review` on `design/ux/birth-creation.md` (and apply the `design/ux/character-sheet.md` *Fate & life* row delta) before writing the picker UI code so layout geometry, card density, keyboard/gamepad focus order, and reload-resume banner copy follow the approved spec.
- **M3 Localization Boundary (Clean Non-Leaky Hygiene):** Full `.po` / Tier-2 `Loc` overlay integration belongs strictly to M3 (`m3-localization`). Do NOT introduce `Loc` or `.po`/`en_PSEUDO` dependencies here; keep user-facing strings in clean, non-concatenated semantic blocks matching existing M1 UI conventions.
- **`src/ui/windows/perk_picker_overlay.gd` (or dedicated picker component wired into `MapScreen` / `GameMenu` / `SuccessionScreen`):** Render cards strictly from `pending_perk_offer` IDs + perk metadata returned via `GameQuery` (never reading `character_edges.json` via `FileAccess` or mutating `WorldDB`). Attach structured perk effect tooltips via `TooltipLayer.set_tip()`. Include the reload-safe resume banner when opened via `MapScreen._on_load_done()`.
- **`src/ui/windows/game_menu.gd`:** Include `"defer_perk_pick": true` in New Game `spec` payload when launching interactive GUI play.
- **`src/ui/windows/succession_screen.gd`:** Update `current_unheld_perks()` to read `heir.get("unheld_perks", view.get("unheld_perks", total_perks))` so `max_perk_extra` clamps accurately for blessed heirs (`PE-B03`); include `"defer_perk_pick": true` in `succeed_heir` / `succeed_rebirth` options.
- **`src/ui/greybox/map_screen.gd`:** After `new_game`, `succeed_heir`, `succeed_rebirth`, and `_on_load_done()` finish, check `session.pending_blocker().kind == "perk_pick"` and open the Destiny Perk picker; wire its confirm signal to run `session.commit_perk(perk_id)` off-thread via `BackgroundCall`, closing tooltips via `TooltipLayer.close_all()` and refreshing HUD/`TurnController`/achievement toasts from `result.newly_earned_achievements` on completion.
- **`src/ui/windows/character_window.gd`:** In `_build_fate(v, parent)`, render the protagonist gate bonus (`+18/+9/+2/+4 pp`) and `co_duyen_left / co_duyen_limit` rows strictly when `bool(f.get("edge_on", false))` is `true` and `int(f.get("co_duyen_limit", 0)) > 0` / `float(f.get("gate_bonus_pp", 0.0)) > 0.0` (automatically hidden at `r = 4`, on `edge == false`, and on NPC sheets). Register tooltips via `TooltipLayer.set_tip()`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001–003: Backend data schemas, `StatSheet.build()` unification, itemized `KIND_PERK` Breakdown generation, `defer_perk_pick`, `commit_perk()`, `_guard()` lock, `KarmicRules` / `GameQuery` data emission.
- Story 004–005: Offline *cơ duyên* runtime mechanics, Q1 three-channel `co_duyen_pct`, NPC `p.fates`, NPC `tho_nguyen` lifespan, and Balance Harness macro check.
- M3 (`m3-localization`, `m3-audio-integration`): `.po` / Tier-2 `Loc` overlay localization, `en_PSEUDO` testing, and UI SFX cues.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `design/ux/birth-creation.md` (new)
- `src/ui/windows/perk_picker_overlay.gd` (new)
- `src/ui/windows/game_menu.gd`
- `src/ui/windows/succession_screen.gd`
- `src/ui/windows/character_window.gd`
- `src/ui/greybox/map_screen.gd`
- `tests/unit/ui/ui_perk_picker_and_fate_test.gd` (new)
- `production/qa/evidence/birth-perk-picker-1280x720.png` (new)
- `production/qa/evidence/birth-perk-picker-1920x1080.png` (new)
- `production/qa/evidence/succession-perk-picker-1280x720.png` (new)
- `production/qa/evidence/character-sheet-fate-tab-1280x720.png` (new)
- `production/epics/m2-progression-edges/story-006-birth-succession-perk-picker-and-fate-sheet-ui.md`

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: Character Sheet *Fate & life* tab visibility and Breakthrough Preview itemized `KIND_PERK` tooltips
  - Setup: Launch GUI (`1280x720` and `1920x1080`) with (a) QR (`r = 0`) protagonist holding `dao_cot`, (b) DT (`r = 4`) protagonist, (c) an NPC sheet, and (d) Breakthrough Preview open with pill + *Phá Cảnh Phù*
  - Verify: Open Character Sheet -> *Fate & life* tab across (a)–(c), and hover Breakthrough Preview odds in (d)
  - Pass condition: (a) shows `Đạo Cốt Thiên Sinh`, `+18 pp` protagonist gate bonus, and `3 / 3` *cơ duyên* remaining; (b) hides `co_duyen_left` and gate bonus; (c) hides all protagonist lines; (d) `TooltipLayer` displays separate `"Thiên mệnh: Đạo Cốt Thiên Sinh"` and `"Thiên mệnh: nhân vật chính"` rows from `Breakdown.to_dict().steps`

- **AC-2**: Interactive Birth/Succession Destiny Perk picker, `SuccessionScreen` clamping, and reload-safe resume
  - Setup: Start New Game in Fated mode and Self-made mode via `GameMenu`; trigger Continue-mode succession with an heir holding `1` perk (`dao_cot`) and `5` Karma; save during Pending Pick and reload
  - Verify: Inspect card counts (`3` Fated, `8` Self-made, `3 + perk_extra` Continue), `SuccessionScreen` `max_perk_extra` clamp against `unheld = 7`, `TurnController` label (`"Choose Destiny Perk"`), reload-resume reopening via `MapScreen._on_load_done()`, and post-`commit_perk()` unlock
  - Pass condition: Exact persisted `pending_perk_offer` reopens on reload with resume banner (zero reroll, zero `TurnController` deadlock); selecting card `2` commits that exact perk off-thread via `BackgroundCall`, applies its effects, and unlocks End Turn

- **AC-3**: Accessibility, keyboard/gamepad + `EscRouter`, boundary tests, and retained screenshots
  - Setup: Run `ui_frontend_rule_test.gd`, `ui_no_builtin_tooltips_test.gd`, `ui_perk_picker_and_fate_test.gd`, and run-and-observe screenshot capture at `1280x720` and `1920x1080`
  - Verify: Navigate perk picker via keyboard (`Tab`/arrows/`Enter`/`Esc`/`Q`), inspect `Control.accessibility_live` (`AccessibilityServer.LIVE_*`), and visually inspect all retained PNGs in `production/qa/evidence/`
  - Pass condition: All 3 test suites pass (`0` errors, `0` orphans); zero built-in tooltips or banned frontend imports; zero clipping, overlap, or horizontal scrollbars in retained screenshots

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- UI: `tests/unit/ui/ui_perk_picker_and_fate_test.gd` — must exist and pass, plus retained run-and-observe screenshots in `production/qa/evidence/` (`birth-perk-picker-1280x720.png`, `birth-perk-picker-1920x1080.png`, `succession-perk-picker-1280x720.png`, `character-sheet-fate-tab-1280x720.png`) and passing `ui_frontend_rule_test.gd` / `ui_no_builtin_tooltips_test.gd`

**Status**: [x] Passing (`74/74` test cases across `6` headless GdUnit4 suites, `0` errors, `0` failures, `0` orphans, exit code `0` on `2026-12-01`)
- `tests/unit/ui/ui_perk_picker_and_fate_test.gd`: `5/5` PASS (`0` errors, `0` failures, `0` orphans)
- `tests/unit/ui/ui_character_window_test.gd`: `37/37` PASS (`0` errors, `0` failures, `0` orphans)
- `tests/unit/ui/ui_game_menu_test.gd`: `20/20` PASS (`0` errors, `0` failures, `0` orphans)
- `tests/unit/codex/codex_ui_test.gd`: `9/9` PASS (`0` errors, `0` failures, `0` orphans)
- `tests/integration/ui/ui_frontend_rule_test.gd`: `2/2` PASS (`0` errors, `0` failures, `0` orphans)
- `tests/integration/ui/ui_no_builtin_tooltips_test.gd`: `1/1` PASS (`0` errors, `0` failures, `0` orphans)
- **Run result: OBSERVED** — All 4 windowed screenshots inspected via `read_file` with zero text clipping, zero overlap with Z1–Z5, zero horizontal scrollbars, and clean contrast:
  - `production/qa/evidence/birth-perk-picker-1280x720.png` (`1280×720`, 3 Fated Birth cards unclipped, cinnabar selection highlight & confirm CTA)
  - `production/qa/evidence/birth-perk-picker-1920x1080.png` (`1920×1080`, 3 Fated Birth cards centered cleanly with HUD & Outliner clear)
  - `production/qa/evidence/succession-perk-picker-1280x720.png` (`1280×720`, 5 Continue Heir cards `3 + 2` excluding held `Đạo Cốt Thiên Sinh`, held-perk note + reload-safe resume banner, all 5 cards unclipped with zero scroll)
  - `production/qa/evidence/character-sheet-fate-tab-1280x720.png` (`1280×720`, Character Sheet *Fate & life* tab showing `Đạo Cốt Thiên Sinh`, `+18 pp` protagonist bonus, `3 / 3` *cơ duyên* remaining, and Lifespan Breakdown cleanly below)

---

## Dependencies

- Depends on: `production/epics/m2-progression-edges/story-002-stat-sheet-unification-perk-curves-and-talisman-cleanup.md`, `production/epics/m2-progression-edges/story-003-two-step-perk-offer-commit-and-succession-views.md`
- Unlocks: None
