# Story 005: Guidance Layer UI Surfaces (HUD Z1a Alerts, Z5 Escalation, Plant Plan, Fight Prep `W6`, Onboarding Hints) & Desktop Tooltip Gate (`ADR-0005`)

> **Epic**: Guidance Layer & Đạo Đồ Polish (Tầng Chỉ Dẫn & Đạo Đồ)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/guidance-layer.md` (Core Rules 1, 3, 4, 5, 6, 7, 9, 10; `AC-GL-25`, `AC-GL-26`, `AC-GL-27`, `AC-GL-28`; Scenario Warning **W6**), `design/gdd/time-and-turn.md` (`AC-TT-30`)
**UX Spec**: `design/ux/hud.md` (Group 4 Z1a Alert Row, Z5 `Check focus`, Focus Comparison Z7), `design/ux/abode-screen.md`, `design/ux/fight-screen.md`, `design/ux/diagram-editor.md`, `design/ux/game-menu.md`, `design/ux/interaction-patterns.md`
**Requirement**: `TR-ui-002`, `TR-session-001`, `TR-sim-001`, `TR-save-004`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0007: Frontend's Own Block in Save Files`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: All Guidance tooltips register exclusively via `TooltipLayer.set_tip()` with `TooltipChain` (delay, lock, close grace, depth 5, `EscRouter.pick()`, Godot 4.7 AccessKit live regions) and pass the visible-window release-export tooltip demo at `1280×720` and `1920×1080` (`ADR-0005`); all UI screens stay decoupled from `WorldDB`/`GameSession` internals, execute mutations and Foreseen override previews off-thread via `BackgroundCall` with `TooltipLayer.busy` wired to `TurnController.resolving` (`ADR-0006`), persist focus baselines and once-per-bottleneck/lifespan stop flags in `"frontend"` (`ADR-0007`), and render pre-computed structured `Breakdown.to_dict().steps` (`ADR-0013`).
**ADR Version**: `ADR-0005`: `2026-11-29`; `ADR-0006`: `2026-11-29`; `ADR-0007`: `2026-11-29`; `ADR-0013`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: `ADR-0005` carries `HIGH` knowledge risk for Godot 4.5–4.7 UI/AccessKit APIs: use `AccessibilityServer.AccessibilityLiveMode` (`LIVE_OFF`, `LIVE_POLITE`, `LIVE_ASSERTIVE`) on `Control.accessibility_live` (never deprecated `DisplayServer.AccessibilityLiveMode`), compare `DisplayServer.accessibility_*()` tri-state `int` returns strictly against `== 1` (never GDScript truthiness), guard `DisplayServer.ime_get_text()` with `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`, use `RichTextLabel.ImageUnit` instead of removed `*_in_percent`, and verify visible-window release-export tooltip behavior on Windows (`build/windows/TenThousandDaos.exe`).

**Control Manifest Rules (this layer)**:
- Required: Register 100% of tooltips through `TooltipLayer.set_tip()` (zero built-in `Control.tooltip_text`); route `Esc` strictly through `EscRouter.pick()`; wire `TooltipLayer.busy` to `TurnController.resolving`; snapshot a deep copy of the 4-key `"frontend"` block on the main thread before off-thread saves; enforce `>= 4.5:1` text and `>= 3:1` non-text WCAG contrast with non-colour-only cues on every warning/chip; route UI string display through clean structured key/fallback boundaries ready for M3.
- Forbidden: Never use built-in Godot tooltip APIs (`Control.tooltip_text`, `set_item_tooltip`, `_make_custom_tooltip`); never touch `WorldDB` or non-allowlisted `GameSession` members inside `src/ui/`; never read session while `BackgroundCall` runs; never render `%` win odds on Ambush/Blind cards; never pull M3 `.po` translation catalogs into M2.
- Guardrail: Main-thread UI frame time `<= 16.7 ms` (never `> 33 ms`); `TooltipLayer` tip Callable builds in `<= 1 ms` with max `5` panels in memory; Z1 + Z1a total chrome share stays within `hud.md` `chrome_share_max` (`<= 15%`) at both `1280×720` and `1920×1080`.

---

## Acceptance Criteria

*From GDD `design/gdd/guidance-layer.md` (`AC-GL-25`, `AC-GL-26`, `AC-GL-27`, `AC-GL-28`, `W6`), `design/gdd/time-and-turn.md` (`AC-TT-30`), and `ADR-0005`:*

- [x] **HUD Group 4 Z1a Alerts, Z5 `Check focus` Escalation, Free-Action Toasts & Contextual Onboarding Footer (`AC-GL-27`, `AC-TT-30`)**: Map screen HUD Z1a (`src/ui/hud/` + `map_screen.gd`) renders active `Advisor.alerts(s)` in deterministic F1 order (`blocking -> warning -> opportunity`) capped at `alerts_shown_max` (`8` wide / `4` compact `1280×720`) and Z1a width with separate `"+N !"` blocking and `"+N"` non-blocking overflow chips, click-to-window routing (`target_window`/`target_subject`), per-season snooze for non-blocking alerts (right-click / `Delete` / gamepad `X`), and Notification Settings mute-by-kind toggles in `GameMenu`; HUD Z1 Lifespan Box uses unified `0.10` amber hourglass / `0.03` or `<= 5y` urgent state; Z5 End Turn shows non-blocking reminder pip, escalates cost-growing alerts ignored `>= 2` seasons to `"Check focus: <reason>"` (opening Focus Comparison Z7 `focus_comparison.gd` with highlighted reason, `retreat_until_ripe` confirm preview, and `"frontend"` baseline ack), and renders stepped multi-season progress + Stop bar + seclusion digest; 0-season free actions route `StateSnapshot.diff(..., "action")` to the Toast stack while keeping Z1 seasonal arrows frozen; and Life-1 contextual onboarding hints render as a 1-line inline footer with `[Wiki (F1)]` and `[Got it]` plus `New Player Hints` toggle and `[Reset Seen Hints]` in `GameMenu`.
- [x] **Spirit Field Plant Plan UI, Foreseen vs. Ambush/Blind Event Card (`W6` Caution Chip) & Dual Diagram Preset Editor (`AC-GL-25`, `AC-GL-26`, `W6`)**: Cave Abode / Spirit Field (`abode_screen.gd`) displays the `Advisor.plant_plan(s)` summary (`B_remaining`, `P_none`, staggered plot queue preview, `+1` plot delta, next `herb_growth_pct` step hint), a one-click `[Apply Plan]` button wired to `GameSession.apply_plant_plan()` (`Confirm in place` / disabled reason tooltip when unavailable), and a legible non-colour-only manual-sow downgrade warning whenever `evaluate_manual_sow()` returns `B_manual < B_remaining`; Event Cards & Fight Preparation (`map_screen.gd` / `fight_screen.gd`) show Foreseen `round(p_hat * 100)%` + `CI_95` / Wilson floor tooltip (re-dispatched off-thread via `BackgroundCall` when temporary prep overrides change `preset_hash`, showing busy state without stalling frames) vs. Ambush/Blind qualitative rating band badge ONLY (zero `%` text) paired with a non-spoiler qualitative **`W6` caution chip** when `enemy_talisman_caution == true` (enemy carries a known *Phù Bảo* or `talisman_pouch`), plus Alarm Array step-up badge when `alarm_stepped == true`; and the Formation Diagram editor (`formation_board.gd` / `character_window.gd`) provides separate Foreseen vs. Ambush/Blind preset selectors displaying unset/invalid/fuel-short notices.
- [x] **UI-vs-Headless Determinism Parity (`AC-GL-28`), `ADR-0005` Desktop Visible-Window Release-Export Tooltip Gate & Retained Visual Evidence (`AC-GL-25`, `AC-GL-26`, `AC-GL-27`)**: An automated integration test (`AC-GL-28`) replays an identical world seed and action sequence once via Game UI (`GameQuery`, `Advisor`, `StateSnapshot`, Foreseen/Ambush previews) and once headlessly via `GameSession`, asserting byte-identical final `session.to_dict()`; `ui_no_builtin_tooltips_test.gd` and `ui_frontend_rule_test.gd` pass with `0` violations; the visible-window release-export tooltip demo (`ADR-0005`: delay, lock, close grace, depth 5, `Q`/`F2` keyboard open, `Tab` wrap, `Esc` unwind, `AccessibilityServer.LIVE_POLITE`/`LIVE_ASSERTIVE`) is verified at both `1280×720` and `1920×1080`; and retained, visually inspected screenshots exist in `production/qa/evidence/` proving clean layout, WCAG contrast, and zero clipping/overlap at `1280×720` and `1920×1080` across HUD Z1a + onboarding hint, Plant Plan + downgrade warning, Foreseen vs. Ambush/Blind (`W6` caution chip), Diagram preset switcher, and release-export tooltip demo.

---

## Implementation Notes

*Derived from `ADR-0005`, `ADR-0006`, `ADR-0007`, and `ADR-0013` Implementation Guidelines:*

- Keep `AlertRow` (`src/ui/hud/alert_row.gd`, new) and `OnboardingHintBanner` (`src/ui/hud/onboarding_hint_banner.gd`, new) pure Presentation controls fed solely by deep-copied `Advisor` / `GameQuery` payloads and `PlayerSettings`; wire every alert icon and overflow chip to `TooltipLayer.set_tip()` with unique `id` per icon.
- Wire `TooltipLayer.busy` to `TurnController.resolving` across all newly touched windows (`abode_screen.gd`, `focus_comparison.gd`, `formation_board.gd`, `game_menu.gd`, `map_screen.gd`) so zero session reads occur while `BackgroundCall` runs.
- Use `AccessibilityServer.LIVE_ASSERTIVE` for refusals, blocking alerts, `"Check focus"`, and death announcements, and `AccessibilityServer.LIVE_POLITE` for toasts, non-blocking reminders, and onboarding hints (`ADR-0005`, `hud.md:1303`).
- Use `PlayerSettings.reduced_motion or DisplayServer.accessibility_should_reduce_animation() == 1` for all alert/toast/banner transitions (`0 ms` instant under Reduced Motion).
- Launch the visible Windows release export (`build/windows/TenThousandDaos.exe`) to capture and inspect the `ADR-0005` tooltip demo screenshots at `1280×720` and `1920×1080`, closing the longstanding M0/M2 desktop tooltip gate cleanly.

---

## Out of Scope

*Handled by neighbouring stories or later milestones — do not implement here:*

- Story 001–004: Headless `Advisor`, `StateSnapshot`, `GameQuery`, `EventResolver`, `Diagrams`, and `PlayerSettings` logic.
- Story 006–007: `#10` Đạo Đồ 4 out-of-fight tree Effects and Side-Tree tab UI.
- M3 (`m3-localization`): Full `.po` translation catalogs, `Loc`/`LocaleFormat` integration, `en_PSEUDO` `+40%` pass, and full NVDA/Narrator + Vietnamese IME desktop QA pass.

---

## Files

*Planned code, scene, and test files:*

- `src/ui/hud/alert_row.gd` (new)
- `src/ui/hud/onboarding_hint_banner.gd` (new)
- `src/ui/hud/hud_readouts.gd`
- `src/ui/hud/esc_router.gd`
- `src/ui/greybox/map_screen.gd`
- `src/ui/windows/abode_screen.gd`
- `src/ui/windows/focus_comparison.gd`
- `src/ui/windows/game_menu.gd`
- `src/ui/windows/character_window.gd`
- `src/ui/formations/formation_board.gd`
- `src/ui/fight/fight_screen.gd`
- `src/ui/turn/turn_controller.gd`
- `src/ui/tooltip/tooltip_layer.gd`
- `tests/integration/ui/guidance_ui_and_determinism_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: HUD Z1a grouped alerts, Z5 `Check focus` escalation, free-action toasts & onboarding hint footer (`AC-GL-27`, `AC-TT-30`)
  - Setup: Launch `MapScreen` on Life 1 (`1280×720` compact and `1920×1080` wide) with blocking + warning + opportunity alerts, low lifespan (`<= 10%` and `<= 3%`), an alert ignored for `2` consecutive seasons, a 0-season free action, and a triggered contextual onboarding hint
  - Verify: Z1a sorts blocking first, folds overflow into `"+N !"` / `"+N"` within `4` compact / `8` wide cap, routes clicks to target windows, snoozes non-blocking alerts via right-click/`Delete`/gamepad `X` until next season, and respects `GameMenu` mute-by-kind; Z5 shows `"Check focus: <reason>"` opening Focus Comparison (`focus_comparison.gd`) with `retreat_until_ripe` preview; free action emits Toast without mutating Z1 arrows; and 1-line hint footer shows `[Wiki (F1)]` (opening valid Wiki article) and `[Got it]` (retiring hint)
  - Pass condition: All automated assertions in `guidance_ui_and_determinism_test.gd` pass, `EscRouter` unwinds cleanly, and screenshots at `1280×720` and `1920×1080` show zero clipping or Z1/Z1a overlap.
- **AC-2**: Plant Plan UI, Foreseen vs. Ambush/Blind (`W6` caution chip) & Dual Diagram Preset Editor (`AC-GL-25`, `AC-GL-26`, `W6`)
  - Setup: Open Cave Abode Spirit Field at Foundation Establishment with empty plots (and attempt a sub-optimal manual sow), open a Foreseen combat event card (toggling prep overrides), open an Ambush combat event card against an enemy carrying a known *Phù Bảo* / `talisman_pouch`, and open the Formation Diagram editor
  - Verify: Abode displays `B_remaining`, staggered schedule, `+1` plot / growth-step hint, `[Apply Plan]` executing atomically, and a non-colour-only manual-sow downgrade warning; Foreseen card shows `%` + `CI_95` tooltip updating off-thread via `BackgroundCall`; Ambush card shows qualitative band badge + **`W6` caution chip** with zero `%` text; and Diagram editor displays separate Foreseen vs. Ambush/Blind presets with fuel/slot/reserve notices
  - Pass condition: All UI flows match underlying `Advisor`/`GameQuery` payloads with zero console errors or main-thread stalls (`<= 16.7 ms` frame budget).
- **AC-3**: UI-vs-headless determinism parity (`AC-GL-28`), `ADR-0005` visible-window release-export tooltip gate & retained screenshots
  - Setup: Run `guidance_ui_and_determinism_test.gd` parity replay, run `ui_no_builtin_tooltips_test.gd` & `ui_frontend_rule_test.gd`, and run the Windows release export (`build/windows/TenThousandDaos.exe`) visible-window tooltip demo at `1280×720` and `1920×1080`
  - Verify: Final `session.to_dict()` matches headlessly byte-for-byte (`AC-GL-28`); `0` built-in tooltip / frontend-rule violations; release-export tooltip demo validates delay, lock, close grace, depth 5, `Q`/`F2`, `Tab` wrap, and `Esc` unwind at both resolutions; and all retained screenshots in `production/qa/evidence/` pass visual inspection for WCAG contrast (`>= 4.5:1` text / `>= 3:1` non-text), zero clipping, and legibility
  - Pass condition: Parity test and static UI tests exit `0`, and all retained PNG screenshots exist under `production/qa/evidence/` (`guidance-hud-z1a-hints-1280x720.png`, `guidance-hud-z1a-hints-1920x1080.png`, `guidance-plant-plan-1280x720.png`, `guidance-fight-prep-foreseen-vs-ambush-w6-1280x720.png`, `guidance-diagram-presets-1280x720.png`, `tooltip-demo-release-1280x720.png`, `tooltip-demo-release-1920x1080.png`).

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- UI: Retained screenshots in `production/qa/evidence/` (all visually inspected at `1280×720` and `1920×1080`, zero clipping/overlap):
  - `production/qa/evidence/guidance-hud-z1a-hints-1280x720.png`
  - `production/qa/evidence/guidance-hud-z1a-hints-1920x1080.png`
  - `production/qa/evidence/guidance-plant-plan-1280x720.png`
  - `production/qa/evidence/guidance-fight-prep-foreseen-vs-ambush-w6-1280x720.png`
  - `production/qa/evidence/guidance-diagram-presets-1280x720.png`
  - `production/qa/evidence/tooltip-demo-release-1280x720.png`
  - `production/qa/evidence/tooltip-demo-release-1920x1080.png`
- Automated UI & determinism regression test: `tests/integration/ui/guidance_ui_and_determinism_test.gd` — must exist and pass under GdUnit4 (alongside `ui_frontend_rule_test.gd` and `ui_no_builtin_tooltips_test.gd`)

**Status**: [x] Complete & verified (2026-12-01)
- Automated GdUnit4 (`python -I tools/run-tests-balanced.py ...`): **83/83 cases PASS** across 7 suites (`0` errors, `0` failures, `0` orphans):
  - `tests/integration/ui/guidance_ui_and_determinism_test.gd` (8 cases — includes `AC-GL-28` byte-identical UI-vs-headless parity)
  - `tests/integration/ui/ui_frontend_rule_test.gd` (`0` violations)
  - `tests/integration/ui/ui_no_builtin_tooltips_test.gd` (`0` violations)
  - `tests/unit/ui/ui_character_window_test.gd` (40 cases)
  - `tests/unit/ui/ui_focus_comparison_test.gd`
  - `tests/unit/ui/ui_game_menu_test.gd` (20 cases)
  - `tests/unit/ui/turn_controller_hardening_test.gd`
- Windowed Vulkan Forward+ screenshots (7 PNGs in `production/qa/evidence/`, all visually inspected via `read_file` with zero clipping, contrast defects, or overlap at `1280×720` and `1920×1080`).

---

## Dependencies

- Depends on: `production/epics/m2-guidance-and-dao-do/story-002-plant-plan-apply-action-w2-and-retreat-until-ripe.md`, `production/epics/m2-guidance-and-dao-do/story-003-q4-combat-odds-w6-and-dual-diagram-presets.md`, `production/epics/m2-guidance-and-dao-do/story-004-structured-alerts-modern-migrations-focus-and-onboarding.md`
- Unlocks: None
