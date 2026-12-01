# Story 005: `CodexWindow` Synthetic 11th Tab, HUD Unlock Toast Stack & Startup Quarantine Banner UI

> **Epic**: Achievements (Thành Tựu) (`m2-achievements`)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/achievements.md` (`#32`, Rule 10, `AC-AC-20`, `AC-B01`, `AC-SL-25b`) · **UX Refs**: `design/ux/hud.md` (`:263, :731, :747`) and `design/ux/codex-achievements-book.md` *(authored via `/ux-design` + `/ux-review` alongside Phase B3)*
**Requirement**: `TR-ui-001`, `TR-ui-002`, `TR-session-001`, `TR-ach-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0010: String Externalization, Localization & TextNorm`, `ADR-0011: Save Format & WorldDB Persistence`
**ADR Decision Summary**: Surfaces Achievements inside `CodexWindow` (hotkey `X`) as the synthetic 11th book rendered strictly from `GameQuery.codex_view(s)`, builds the bottom-centre HUD Toast stack above Z4 (`hud.md:263, 731, 747`) + Season Summary echo driven exclusively by `newly_earned_achievements` in `ADR-0006` `BackgroundCall` action/lifecycle payloads (retiring main-thread `MapScreen._check_achievements()`), uses covered dark-tile badge icon art (zero literal `★` tofu), routes all tooltips through `TooltipLayer.set_tip()`, and verifies the non-auto-dismissing startup quarantine banner and dual-resolution layouts via run-and-observe screenshots.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: HIGH risk on Godot 4.7.1 (`ADR-0005`, `ADR-0010` Probe #4): (1) 4.6/4.7 dual focus separates mouse hover from keyboard/gamepad focus; (2) `Control.accessibility_live` uses 4.7's `AccessibilityServer.AccessibilityLiveMode` (`LIVE_OFF`, `LIVE_POLITE`, `LIVE_ASSERTIVE`, NOT `DisplayServer.AccessibilityLiveMode`); (3) compare `DisplayServer.accessibility_should_reduce_animation()` and other `accessibility_*()` tri-state ints strictly against `== 1` (never GDScript truthiness, because `-1` is truthy); (4) guard `DisplayServer.ime_get_text()` with `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`; (5) never use `event.device == 0` to detect mouse/keyboard events.

**Control Manifest Rules (this layer)**:
- Required: Read strictly from `GameQuery.codex_view(s)` / `GameQuery.achievements_view(s)` and `out["newly_earned_achievements"]` from `BackgroundCall` jobs (zero direct `AchievementStore` mutations or `Achievements.check()` calls in `src/ui/` during gameplay); register 100% of tooltips through `TooltipLayer.set_tip()`; route `Esc` through `EscRouter.pick()`; fold `Ctrl+F` search text with Foundation `TextNorm.fold()`; use `AccessibilityServer.LIVE_POLITE` (toasts/filter count) and `LIVE_ASSERTIVE` (quarantine banner); drain `_codex_store.take_notice()` and `_achievement_store.take_notice()` once at startup before the first worker job; verify with retained dual-resolution run-and-observe screenshots in `production/qa/evidence/`.
- Forbidden: Never use built-in Godot tooltip APIs (`Control.tooltip_text`, `ItemList`/`TabBar` tooltips, `_make_custom_tooltip` — enforced by `ui_no_builtin_tooltips_test.gd`); never reference `WorldDB`, `FileAccess`, `TerminalViews`, or non-allowlisted `GameSession` members from `src/ui/` (enforced by `ui_frontend_rule_test.gd`); never render literal uncovered `★` glyphs (`G_tofu == 0`) or emoji in UI labels; never connect `src/ui/` to `GameSession` signals; never call `Achievements.check()` on the main UI thread inside `MapScreen`.
- Guardrail: `CodexWindow` open and 11th-tab switch stay `<= 50 ms`, main-thread frame time `<= 16.7 ms` (never `> 33 ms`), tooltip tip `Callable` build `<= 1 ms`.

---

## Acceptance Criteria

*From GDD `design/gdd/achievements.md` (Rule 10, `AC-AC-20`, `AC-B01`, `AC-SL-25b`) & `design/ux/hud.md` (`:263, :731, :747`), scoped to this story:*

- [x] **AC-1 (`CodexWindow` synthetic 11th *Achievements (Thành Tựu)* tab — `AC-AC-20`)**: `CodexWindow` (hotkey `X`) updates the left nav-rail heading from *Ten Books (Thập Quyển)* to *Thiên Thư · Eleven Scrolls (Thập Nhất Quyển)* (and compact tab strip at `1280×720`), renders `earned / total` on the 11th `"achievements"` rail button, and dispatches `_selected_book == "achievements"` to `_build_achievements_view(ground, v.get("achievements", {}))` rendering: (a) profile completion header (`X / 40 earned · Y%`), (b) active-life eligibility banner (showing Fated vs. Self-made, `cheated` warning, One Life intact / `death_reloaded` / Continue status, and `tribulation_enabled == false` warning), (c) all `6` grouped category sections with full-ink earned badges displaying a covered dark-tile badge icon (`assets/icons/ui/achievement_earned.png`, falling back cleanly to `PlaceholderArt` if missing — **zero literal `★` glyphs**), cultivator name, calendar year, and age, and faint-ink locked badges (`·`, condition description, `[One Life]` / `[Tribulation]` ribbons, and `X / 5` tier pips on `ngu_can_hoa_than`), (d) condition & eligibility tooltips registered exclusively via `TooltipLayer.set_tip()`, and (e) `Ctrl+F` search filtering via `TextNorm.fold()` across badge names, descriptions, and categories with `FEATURE_IME`-guarded hotkey suppression.
- [x] **AC-2 (Bottom-centre HUD Toast stack widget & Season Summary echo — `AC-AC-20`, `hud.md:263, 731, 747`)**: Builds `src/ui/hud/toast_stack.gd` anchored bottom-centre above Z4 (`max_visible = 3` newest on top, `toast_seconds = 3.0 s` auto-fade honoring `DisplayServer.accessibility_should_reduce_animation() == 1`, 4th toast pushing out the oldest, `AccessibilityServer.LIVE_POLITE`, covered dark-tile badge icon with **zero literal `★` glyphs**); wires `MapScreen` to inject `_achievement_store` into every `GameSession.new(gd, llm, null, _codex_store, _achievement_store)` (new game and load) and removes main-thread `MapScreen._check_achievements()` polling in favor of consuming `out["newly_earned_achievements"]` from `BackgroundCall` action and lifecycle returns; stores queued/deferred toasts as structured `{key, params, badge}` records so unlocks during a fight or Heavenly Tribulation defer cleanly until the fight/tribulation screen closes (`hud.md:747`); and appends **every** newly earned badge to the current turn's Season Summary `"This season"` list (preserving all unlocks when `> 3` badges pop simultaneously or during multi-season seclusion).
- [x] **AC-3 (Startup quarantine notice banner, M3-ready string boundaries & UI boundary tests — `AC-AC-20`, `AC-SL-25b`)**: Verifies `MapScreen._drain_profile_notices()` drains both `_codex_store.take_notice()` and `_achievement_store.take_notice()` once at startup before the first worker job into the persistent, non-auto-dismissing `ProfileNoticeAlert` banner (explicit `Dismiss` button, `AccessibilityServer.LIVE_ASSERTIVE`, `EscRouter` unwind); keeps all new UI strings cleanly grouped as semantic key/constant structures ready for future M3 localization without introducing M3 dependencies; and passes `tests/unit/ui/ui_achievements_test.gd`, `tests/integration/ui/ui_frontend_rule_test.gd`, and `tests/integration/ui/ui_no_builtin_tooltips_test.gd` with `0` errors and `0` orphan leaks (not exit `101`).
- [x] **AC-4 (Extended `--codex-fixture` & retained dual-resolution run-and-observe screenshots — `AC-AC-20`)**: Extends `MapScreen` `--codex-fixture` (and deterministic toast / quarantine-banner launch fixtures) so the 11th *Achievements* tab (earned + locked badges, eligibility warning, `ngu_can_hoa_than` tier pips), bottom-centre HUD Toast stack (`1` toast and `3`-capped stack), and startup quarantine banner are reproducibly capturable; retains visually inspected windowed run-and-observe screenshots in `production/qa/evidence/` at both `1280×720` (`100%`) and `1920×1080` (`100%`) (`achievements-codex-tab-1280x720.png`, `achievements-codex-tab-1920x1080.png`, `achievements-hud-toast-1280x720.png`, `achievements-hud-toast-1920x1080.png`, `achievements-quarantine-banner.png`) verifying zero literal `★` tofu, zero text clipping, zero overlap, zero horizontal scrollbars, and clean compact/desktop legibility.

---

## Implementation Notes

*Derived from `ADR-0005`, `ADR-0006`, `ADR-0010`, `ADR-0011`, `design/gdd/achievements.md` Rule 10, and `design/ux/hud.md` (`:263, :731, :747`):*

- In `src/ui/windows/codex_window.gd`:
  - Update `_build_book_nav()` heading to `Thiên Thư · Eleven Scrolls (Thập Nhất Quyển)` and ensure `_make_book_button()` formats `"achievements"` with `earned / total` counts (instead of `seen / known`).
  - Dispatch `_selected_book == "achievements"` inside `_build()` to `_build_achievements_view(ground, Dictionary(v.get("achievements", {})))`.
  - Render earned rows at full ink (`KNOWN_INK_ALPHA`) with a `20×20` dark-tile badge texture loaded from `res://assets/icons/ui/achievement_earned.png` (using `PlaceholderArt` if absent — never literal `"★"`), plus life name, calendar year, and age; render locked rows at `SEEN_INK_ALPHA` with `"·"`, condition description, `[One Life]` / `[Tribulation]` pill badges, and 5 visual tier pips (`1..5`) for `ngu_can_hoa_than`.
  - Register every badge/eligibility/header tooltip strictly via `TooltipLayer.set_tip()` and register each badge row in `_entry_rows` with `TextNorm.fold(...)` text so existing `Ctrl+F` search filters smoothly across all 6 categories.
- Create `src/ui/hud/toast_stack.gd` (`class_name ToastStack extends VBoxContainer` or `Control`):
  - Anchored bottom-centre above Z4 (`hud.md:263, 731`), `mouse_filter = MOUSE_FILTER_IGNORE` on container so map clicks pass through.
  - Exposes `push_toast(record: Dictionary)`, `set_deferred_mode(paused: bool)` (holding incoming toasts during fight/tribulation/game menu and flushing FIFO when cleared per `hud.md:747`), and `tick(dt: float)` (so unit tests can advance timers deterministically without wall-clock sleeps).
  - Enforces `MAX_TOASTS = 3` (newest on top, 4th evicts oldest), `TOAST_SECONDS = 3.0`, reduced-motion instant cut when `DisplayServer.accessibility_should_reduce_animation() == 1`, and `AccessibilityServer.LIVE_POLITE`.
- In `src/ui/greybox/map_screen.gd`:
  - Pass `_achievement_store` into every `GameSession.new(gd, llm, null, _codex_store, _achievement_store)` call (new game and `_load_game()`), and remove main-thread `_check_achievements()` / `_achievements.check(session)` calls (`ADR-0006` worker-thread ownership invariant).
  - Consume `out.get("newly_earned_achievements", [])` after every completed `BackgroundCall` action and lifecycle job, pushing structured `{key, params, badge}` records to `ToastStack` and appending entries to the Season Summary `"This season"` list.
  - Keep existing `_drain_profile_notices()` and `_show_profile_notice_alert()` non-auto-dismissing (`AC-SL-25b`), ensuring `Esc` / `Dismiss` works cleanly and is capturable in `--shot-and-quit`.
  - Extend `_codex_fixture()` to include the synthetic 11th `"achievements"` book and realistic `achievements` payload (`earned` + `locked` across categories, eligibility warning, `ngu_can_hoa_than` tiers `[1, 3]`), supporting `--codex-fixture=achievements` (or opening directly on `"achievements"`) for deterministic screenshot capture.
- Note on M3 deferral (`EPIC.md`): full `.po` / Tier-2 `meta_achievements` overlays and `Loc.t()` / `Loc.locale_changed` wiring belong to M3 (`m3-localization`). Group all UI string constants and `{key, params}` toast/reason structures cleanly so M3 swaps them mechanically without touching layout code.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001–004: Catalogue JSON, `AchievementStore`, `Achievements` rule evaluators, `GameSession` wiring, milestone writers, Debug Terminal parity, and `GameQuery` facade.
- M3 (`m3-localization`): `Loc` class, `.po`/`.mo` catalogues, Tier-2 `assets/data/l10n/<locale>/meta_achievements.json` overlays, `Loc.locale_changed` live switching, and `en_PSEUDO` verification.
- M3 (`m3-audio-integration`): Achievement unlock toast SFX cues.

---

## Files

*Files created or modified by Story 005 (`m2-ach-005`):*

- `design/ux/codex-achievements-book.md` (new UX spec)
- `src/ui/windows/codex_window.gd`
- `src/ui/hud/toast_stack.gd` (new; uses `res://assets/icons/ui/achievement_earned.png` if present else `PlaceholderArt` fallback)
- `src/ui/greybox/map_screen.gd`
- `tests/unit/ui/ui_achievements_test.gd` (new)
- `tests/unit/codex/codex_ui_test.gd` (updated with 11th synthetic Achievements scroll test)
- `production/qa/evidence/achievements-codex-tab-1280x720.png` (new)
- `production/qa/evidence/achievements-codex-tab-1920x1080.png` (new)
- `production/qa/evidence/achievements-hud-toast-1280x720.png` (new)
- `production/qa/evidence/achievements-hud-toast-1920x1080.png` (new)
- `production/qa/evidence/achievements-quarantine-banner.png` (new)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: `CodexWindow` synthetic 11th *Achievements (Thành Tựu)* tab, search, tooltips, and zero literal `★` tofu
  - Setup: Open `CodexWindow` (hotkey `X`, or `--codex-fixture`) at both `1280×720` and `1920×1080` with earned and locked badges across all `6` categories, an active eligibility warning (`tribulation_enabled == false` / `death_reloaded == true`), and `hoa_than_root_tiers = [1, 3]`
  - Verify: Nav rail (desktop) and compact tabs (`1280×720`) display the 11th `"achievements"` tab with `earned / 40`; clicking it renders the `X / 40 earned · Y%` header, eligibility banner, `6` category groups, full-ink earned rows (dark-tile icon + life/year/age) and faint-ink locked rows (`[One Life]`/`[Tribulation]` ribbons + `2 / 5` tier pips on `ngu_can_hoa_than`), zero literal `★` characters in any `Label`/`RichTextLabel`, `TooltipLayer.set_tip()` tooltips on hover/`Q`, and `Ctrl+F` `TextNorm.fold()` filtering (e.g., `"truc co"` matches `"Trúc Cơ"`)
  - Pass condition: All controls render cleanly, search filters accurately without triggering hotkeys, and zero errors or built-in tooltips occur

- **AC-2**: Bottom-centre HUD Toast stack (`max 3`, deferral, Season Summary echo) and `ADR-0006` payload wiring
  - Setup: Trigger `1` unlock, then `4` simultaneous unlocks from `GameSession.run()`, plus `1` unlock while fight/tribulation deferral mode is active (`ToastStack.set_deferred_mode(true)` → `false`)
  - Verify: Bottom-centre Toast stack above Z4 displays newest on top, caps visible toasts at `3` (4th evicts oldest), uses `AccessibilityServer.LIVE_POLITE`, renders the dark-tile icon (zero literal `★`), holds toasts during fight/tribulation and flushes them on close, auto-dismisses after `3.0 s` (`tick(dt)` deterministic test), and Season Summary `"This season"` lists all `4` simultaneous unlocks; `MapScreen` executes zero direct `Achievements.check()` calls on the main thread
  - Pass condition: All toast cap, deferral, timer, Season Summary echo, and `ADR-0006` payload assertions pass deterministically

- **AC-3**: Startup quarantine banner (`AC-SL-25b`) and UI architectural boundary tests
  - Setup: Launch `MapScreen` with a corrupt temp `--achievements-file` (and separately with both corrupt `--codex-file` and `--achievements-file`); run `ui_achievements_test.gd`, `ui_frontend_rule_test.gd`, and `ui_no_builtin_tooltips_test.gd`
  - Verify: `ProfileNoticeAlert` appears at startup showing the quarantine notice and backup path, does NOT auto-dismiss after `>= 5 s`, uses `AccessibilityServer.LIVE_ASSERTIVE`, and closes only on explicit `Dismiss` click / `Esc`; all automated UI suites exit `0` with `0` orphan leaks (not exit `101`)
  - Pass condition: Banner stays visible until explicitly dismissed and all three automated UI test suites pass with exit code `0`

- **AC-4**: Retained dual-resolution run-and-observe screenshots
  - Setup: Run windowed Godot at `1280×720` (`100%`) and `1920×1080` (`100%`) capturing the 11th *Achievements* tab, bottom-centre HUD Toast stack, and startup quarantine banner
  - Verify: Visually inspect every retained PNG in `production/qa/evidence/` (`achievements-codex-tab-1280x720.png`, `achievements-codex-tab-1920x1080.png`, `achievements-hud-toast-1280x720.png`, `achievements-hud-toast-1920x1080.png`, `achievements-quarantine-banner.png`) for zero literal `★` tofu, zero text clipping, zero overlapping elements, zero horizontal scrollbars, and clear icon/placeholder rendering
  - Pass condition: All `5` retained screenshots exist in `production/qa/evidence/` and visually pass every layout and legibility check

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- UI: retained dual-resolution screenshots (`production/qa/evidence/achievements-codex-tab-1280x720.png`, `achievements-codex-tab-1920x1080.png`, `achievements-hud-toast-1280x720.png`, `achievements-hud-toast-1920x1080.png`, `achievements-quarantine-banner.png`) + passing automated UI suite (`tests/unit/ui/ui_achievements_test.gd`, `tests/unit/codex/codex_ui_test.gd`, `tests/integration/ui/ui_frontend_rule_test.gd`, `tests/integration/ui/ui_no_builtin_tooltips_test.gd`)

**Status**: [x] Verified & Passing (2026-12-01)
- **Automated GdUnit4 Suites** (exit code `0`, `0` errors, `0` failures, `0` orphans):
  - `tests/unit/ui/ui_achievements_test.gd`: `5/5` PASSED
  - `tests/unit/codex/codex_ui_test.gd`: `9/9` PASSED
  - `tests/integration/ui/ui_frontend_rule_test.gd`: `2/2` PASSED
  - `tests/integration/ui/ui_no_builtin_tooltips_test.gd`: `1/1` PASSED
  - Total: `17/17` test cases PASSED (`0` errors, `0` failures, `0` orphans)
- **Run result: OBSERVED** — All 5 windowed Vulkan Forward+ screenshots captured and visually inspected via `read_file`:
  - `production/qa/evidence/achievements-codex-tab-1280x720.png`: Compact 2-row 11-tab strip (`Achievements (7/40)`), completion header (`7 / 40 earned · 17.5%`) + brass gauge, eligibility banner with `Fated (Thiên Định)`, `One Life Reloaded (death_reloaded)`, `Tribulation OFF · Restricted` pills & warning lines above the fold, zero `★` tofu, zero clipping, zero overlap, zero horizontal scrollbar.
  - `production/qa/evidence/achievements-codex-tab-1920x1080.png`: Desktop 2-pane layout (`THIÊN THƯ · ELEVEN SCROLLS (THẬP NHẤT QUYỂN)`), 11th tab `[7/40]`, completion header + brass gauge, eligibility banner, and `REALMS & ROOTS (3 / 11)` showing full-ink earned cards with dark-tile `PlaceholderArt` stripes (zero `★` tofu) + life/year/age metadata and faint-ink locked cards below.
  - `production/qa/evidence/achievements-hud-toast-1280x720.png` & `production/qa/evidence/achievements-hud-toast-1920x1080.png`: Bottom-centre 3-capped Rosewood & Brass `ToastStack` anchored cleanly above Z4 with newest on top (`Ngũ Hành Viên Mãn` -> `Tán Tu Thành Đan` -> `Thiếu Niên Trúc Cơ`), dark-tile `PlaceholderArt` icon (zero `★` tofu), zero overlap with Z3/Z4/Z5.
  - `production/qa/evidence/achievements-quarantine-banner.png`: End-to-end corrupt `--achievements-file` launch rendering persistent top-centre `ProfileNoticeAlert` (`Profile data notice`) with quarantined `.corrupt.<ts>.bak` backup path and explicit `Dismiss` button, high contrast, zero overlap.

---

## Dependencies

- Depends on: `production/epics/m2-achievements/story-003-session-wiring-milestones-and-terminal-parity.md`, `production/epics/m2-achievements/story-004-game-query-achievements-and-synthetic-codex-book.md`
- Unlocks: None
