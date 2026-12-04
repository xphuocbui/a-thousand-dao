# Story 009: UI Localization, Tooltip Caching, Structured Breakdowns & AccessKit Hardening

> **Epic**: Code Review Remediation (`code-review-remediation`)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: L (1.0 / 1.5 / 2.5 d)
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-04

## Context

**GDD**: `design/gdd/localization.md`, `design/gdd/save-load.md`, `design/gdd/guidance-layer.md`, `design/ux/hud.md`, `design/ux/accessibility.md`
**Requirement**: `TR-ui-001`, `TR-ui-002`, `TR-l10n-001`, `TR-config-001`, `TR-session-001`, `TR-save-004`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade and Frontend Rule`, `ADR-0007: The Frontend's Own Block in Save Files`, `ADR-0010: String Externalization, Localization, and TextNorm`, `ADR-0011: Save Format and WorldDB Persistence`, `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: Closes all five blocking Presentation-layer violations — removing direct `FileAccess` `l10n_config.json` reads and ambient `Loc` singleton state in `HudReadouts`, eliminating cross-thread `Loc.t()` races in `MapScreen.build_save_rows()`, eliminating 60 FPS `StatSheet` hover rebuilds and rendering structured `Breakdown.to_dict().steps` via `LocaleFormat` across UI windows and `TooltipLayer`, fixing `FightScreen`'s tri-state AccessKit `>= 0` misuse and 5 `visible = false` live regions, and adding `OutlinerPins.from_save()` Array validation — alongside `TooltipLayer` hot-path caching, focus guards, locale refresh, tree-ownership cleanup, shutdown hygiene, bounded `MapBubble` caching, `MarketWindow` session reset, and `TurnController.end_turn()` focus arms.
**ADR Version**: `ADR-0005`: `2026-11-29`; `ADR-0006`: `2026-11-29`; `ADR-0007`: `2026-11-29`; `ADR-0010`: `2026-11-29`; `ADR-0011`: `2026-11-29`; `ADR-0012`: `2026-11-29`; `ADR-0013`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Godot 4.7.1 `DisplayServer.accessibility_should_*()` returns tri-state `int` (`1` enabled, `0` disabled, `-1` unsupported) — compare strictly against `== 1` (`godot-471-api-probes-2026-11-29.md` Probe #4). `Control.accessibility_live` uses `AccessibilityServer.LIVE_OFF` / `LIVE_POLITE` / `LIVE_ASSERTIVE`, and live-region nodes must remain `visible = true` with `modulate.a = 0.0` (never `visible = false`) so AccessKit preserves them in the accessibility tree. Guard `Control.grab_focus()` with `is_instance_valid(ctrl) and ctrl.is_inside_tree() and ctrl.is_visible_in_tree()`.

**Control Manifest Rules (this layer)**:
- Required: Dependency-inject `Loc` / `LocaleFormat` constructed from `DataRegistry`/`GameData` `l10n_config` (`ADR-0010`, `ADR-0012`); return l10n keys/params from `BackgroundCall` workers and resolve strings on the main thread (`ADR-0006`, `ADR-0010`, `ADR-0011`); render all UI breakdowns from structured `Breakdown.to_dict().steps` via `LocaleFormat` with zero per-hover-frame `StatSheet` rebuilds (`ADR-0005`, `ADR-0006`, `ADR-0013`); keep AccessKit live regions `visible = true` + `modulate.a = 0.0` (`ADR-0010`); validate `"outliner_pins"` as `is Array` inside `OutlinerPins.from_save()` (`ADR-0007`); retain dual-resolution Vulkan screenshots (`1280x720`, `1920x1080`) in `production/qa/evidence/` (`AGENTS.md`).
- Forbidden: Never read `res://assets/data/l10n_config.json` via `FileAccess` outside `DataRegistry` or hold a hidden ambient `Loc` singleton (`ADR-0012`, `ADR-0010`); never call `Loc.t()` on `BackgroundCall` worker threads; never rebuild `StatSheet` / `GameQuery.breakdown()` per hover frame or format UI decimals with raw `"%.1f"`/`Breakdown.lines()` (`ADR-0005`, `ADR-0006`, `ADR-0013`); never test `DisplayServer.accessibility_*() >= 0` or hide AccessKit live regions with `visible = false` (`ADR-0010`); never keep cross-session UX flags in `static var` or mutate parent/ancestor nodes by anchor/name heuristics.
- Guardrail: Tooltip hover Callables complete in `<= 1 ms` with zero per-frame `find_children()` allocations; live locale switches stay `< 50 ms` (`AC-L10N-12`); Game Menu save rows stay `< 200 ms`; main-thread frame time stays `<= 16.7 ms`.

---

## Acceptance Criteria

*From full-codebase code review (`lane6.md`, `engine.md`) mapped to `ADR-0005`, `ADR-0006`, `ADR-0007`, `ADR-0010`, `ADR-0011`, `ADR-0012`, and `ADR-0013`:*

- [x] **AC-1: `DataRegistry` + DI `Loc` & Worker-Thread L10n Race Removal (`TR-config-001`, `TR-l10n-001`, `TR-session-001`)**: `HudReadouts.default_loc()` (`src/ui/hud/hud_readouts.gd:8-35`) removes direct `FileAccess` reads of `assets/data/l10n_config.json` and hidden ambient singleton fallback state, routing `Loc` strictly via dependency injection from `DataRegistry`/`GameData`; and `MapScreen.build_save_rows()` (`src/ui/greybox/map_screen.gd:5850-5941`, called from worker jobs at `L1720, 1756, 6196, 6230, 6428-6431`) performs zero `Loc.t()` calls on worker threads, returning pure l10n keys + params that are resolved on the main thread.
- [x] **AC-2: Cached Hover Tooltips, Structured `Breakdown` Rendering via `LocaleFormat` & `TooltipLayer` Optimization (`TR-ui-002`, `TR-l10n-001`)**: `MapScreen._tip_*` (`map_screen.gd:6962-7010`) eliminates 60 FPS `StatSheet` / `GameQuery.breakdown()` rebuilds by reading refresh-cached / `state_revision`-cached structured breakdowns; `TooltipLayer._build_view()` (`tooltip_layer.gd:505-594`) implements structured `content.breakdown` rendering via `LocaleFormat`, unified across `GameWindow.breakdown_tip()`, `RefiningWindow.format_breakdown_steps()`, `TalismanScreen.format_breakdown_steps()` (rendered as `title` + `lines`, never a single title `Label`), and `CharacterWindow.breakthrough_breakdown_tip()`; `TooltipLayer` caches per-view `LinkButton` lists (`L279,335-343,861`) and throttles stationary `_hit()` / `_place_all()` (`L320,844`); and focus restoration in `TooltipLayer` (`L419-422`) and `WindowHost` (`window_host.gd:312-313`) guards `is_instance_valid() and is_inside_tree() and is_visible_in_tree()`.
- [x] **AC-3: AccessKit Compliance & `OutlinerPins.from_save()` Defensive Guard (`TR-ui-001`, `TR-l10n-001`, `TR-save-004`)**: `FightScreen` (`fight_screen.gd:857-867`) removes the invalid `DisplayServer.accessibility_should_increase_contrast() >= 0` check and configures live announcements via `Control.accessibility_live = AccessibilityServer.LIVE_POLITE`; all 5 `visible = false` AccessKit live regions (`TooltipLayer._live_region`, `AlertRow._live_assertive`/`_live_polite`, `AuctionHouse._announce`, `BarterWindow._announce`, `MarketWindow._announce`) are converted to `visible = true` + `modulate.a = 0.0` + `MOUSE_FILTER_IGNORE` + off-layout `1x1` sizing; and `OutlinerPins.from_save()` (`outliner_pins.gd:75-83`) validates `block.get("outliner_pins") is Array`, returning `false` and preserving existing pins on malformed inputs.
- [x] **AC-4: UI State Sync, Locale Refresh, Ownership/Shutdown Hygiene & Bounded State (`TR-ui-001`, `TR-session-001`)**: `GameMenu` (`game_menu.gd:1082,1235-1240`) reverts `OptionButton`/toggle UI state when `PlayerSettings.set_value()` returns `false`; `ToastStack.refresh_locale()` (`toast_stack.gd:306-325`) updates achievement titles (`params["name"]`) alongside descriptions; `MapScreen._on_locale_changed()` (`map_screen.gd:5642-5698`) refreshes open `_perk_picker` and `_mat_picker`; `FullScreenHost` (`full_screen_host.gd:218-255`) & `GameMenu` (`game_menu.gd:203-216`) eliminate brittle parent/ancestor heuristic mutations and disconnect `size_changed` signals in `_exit_tree()` (plus null-guard `get_window()` in `MapScreen._apply_scale()`); `MapScreen` (`map_screen.gd:7040-7050`) prevents double `session.shutdown()` and cancels running rating batches before `_job.finish()` on close; `MapBubble._circle_cache` (`map_bubble.gd:80-112`) enforces a bounded cap / freed-texture eviction; `MarketWindow._first_use_hints_remaining` (`market_window.gd:66`) resets cleanly per session; `TurnController.end_turn()` (`turn_controller.gd:376-386`) handles `FOCUS_CLOSED_DOOR` and `FOCUS_RETREAT_UNTIL_RIPE` explicitly; and dual-resolution Vulkan screenshots (`1280x720`, `1920x1080`) confirm clean HUD/tooltip/menu rendering across locales.

---

## Implementation Notes

*Derived from `lane6.md` and `engine.md` (consumes Story 007's cached structured `GameQuery.breakdown()`):*

- **`HudReadouts` & Worker-Thread L10n (`hud_readouts.gd`, `map_screen.gd`):**
  - `hud_readouts.gd:8-35`: delete `FileAccess.get_file_as_string("res://assets/data/l10n_config.json")` and the hidden `_fallback_loc` singleton. Require callers to pass `loc: Loc` (or construct a test `Loc` from `GameData.file("l10n_config")` via `DataRegistry`). Audit callers of `HudReadouts.default_loc()` across `src/ui/` and migrate them to injected `_loc`.
  - `map_screen.gd:5850-5941` (`build_save_rows`): replace `HudReadouts.default_loc().t(...)` calls (`L5857, 5923, 5926, 5929, 5932, 5935, 5938`) with structured fields (`detail_key`, `detail_params`, `status_key`, etc.) populated on the worker thread, and add a main-thread post-pass (`localize_save_rows(rows, _loc)`) run after `BackgroundCall.finish()` before binding `GameMenu`.
- **Hover Tooltips & Structured Breakdown Unification (`map_screen.gd`, `tooltip_layer.gd`, `game_window.gd`, `refining_window.gd`, `talisman_screen.gd`, `character_window.gd`):**
  - `map_screen.gd:6962-7010` (`_tip_cultivation`, `_tip_lifespan`, `_tip_power`, `_tip_sect`): stop calling `StateSnapshot.take(session)` and raw `Array(rate.lines)` inside hover Callables. Read cached HUD snapshot + Story 007's `state_revision`-cached `GameQuery.breakdown(session, ...)` returning structured `steps`, and pass `{"title": ..., "breakdown": bd, "wiki": ...}` into `TooltipLayer`.
  - `tooltip_layer.gd:505-594` (`_build_view()`): add support for `content.get("breakdown")` (a structured `Breakdown.to_dict()` dict) formatted via injected `loc.fmt` (`LocaleFormat`) — rendering `lo`/`hi`/`bound_kind`/`clamped_side`/`pct`, honoring custom `step_label`, and formatting localized decimal/thousand separators (`vi` `,` vs `en` `.`).
  - Extract a single shared helper (e.g., on `LocaleFormat` or `GameWindow`) and route `GameWindow.breakdown_tip()` (`game_window.gd:520-528`), `RefiningWindow.format_breakdown_steps()` (`refining_window.gd:633-674`), `TalismanScreen.format_breakdown_steps()` (`talisman_screen.gd:2230-2261` — returning a structured `Dictionary` with `title` + `lines`/`breakdown`, never a multi-line `String` that `tooltip_layer.gd:369` collapses into one 16px title `Label`), and `CharacterWindow.breakthrough_breakdown_tip()` (`character_window.gd:4183-4225`) through it.
  - `tooltip_layer.gd:279-283, 320-353, 844-866`: cache `_view_links[i]` (`Array[LinkButton]`) inside `_build_view()` so `words(i)` is `O(1)` with zero `find_children()` calls; in `_process(delta)`, cache `(last_mouse_pos, last_hovered_ctrl, last_chain_ver)` to skip redundant `_hit()` Callable re-evaluation when stationary (unless keyboard/chain/size/scroll changed), and run `_place_all()` only when dirty (chain version, viewport size, or anchor rect changed).
  - Focus guards: in `tooltip_layer.gd:419-422` and `window_host.gd:312-313`, check `focus_back != null and is_instance_valid(focus_back) and focus_back.is_inside_tree() and focus_back.is_visible_in_tree()` before `grab_focus()`.
- **AccessKit & `OutlinerPins` (`fight_screen.gd`, 5 live regions, `outliner_pins.gd`):**
  - `fight_screen.gd:857-867`: remove `if DisplayServer.accessibility_should_increase_contrast() >= 0:` and configure `Control.accessibility_live = AccessibilityServer.LIVE_POLITE` on the screen's live-region label directly (keeping any true high-contrast visual checks strictly `== 1`).
  - Live regions (`tooltip_layer.gd:191-195`, `alert_row.gd:149-157`, `auction_house.gd:63-66`, `barter_window.gd:90-93`, `market_window.gd:125-128`): replace `.visible = false` with `.visible = true`, `.modulate.a = 0.0`, `.mouse_filter = Control.MOUSE_FILTER_IGNORE`, `.custom_minimum_size = Vector2(1, 1)`, and off-layout/non-expanding positioning matching `map_screen.gd:5550-5557`, `refining_window.gd:195-208`, and `talisman_screen.gd:134-148`.
  - `outliner_pins.gd:75-83`: add `var raw_pins: Variant = (block as Dictionary).get("outliner_pins"); if not (raw_pins is Array): return false` before iterating so malformed payloads (`123`, `null`, `"bad"`, `{}`) return `false` without throwing or mutating live pins.
- **UI State Sync, Locale Refresh, Tree Ownership & Cleanup:**
  - `game_menu.gd:1082, 1235-1240`: check `var ok: bool = settings.set_value(key, opts[i])`; on `not ok`, re-sync `OptionButton.select(...)` to `settings.get_value(key)`; in `_on_toggle()`, revert `t.set_pressed_no_signal(...)` and `t.text` when `set_value()` returns `false`.
  - `toast_stack.gd:306-325`: in `refresh_locale()`, re-resolve `params["name"]` (from `meta_achievements` overlay when an achievement `id` is stored on the toast) alongside `desc` before re-formatting.
  - `map_screen.gd:5642-5698`: in `_on_locale_changed()`, also refresh `_perk_picker` and `_mat_picker` when visible/open.
  - `full_screen_host.gd:218-255` & `game_menu.gd:203-216`: inject explicit backdrop-parent / top-bar anchor (or host `_backdrop` inside a dedicated container configured by `MapScreen`) and inject `menu_dim: ColorRect` into `GameMenu` instead of scanning parent children by anchor floats or walking `get_parent()` for `"MenuDim"`. Disconnect `get_viewport().size_changed` in `GameMenu._exit_tree()` and `get_window().size_changed` in `MapScreen._exit_tree()` (guarding `var win := get_window(); if win == null: return` in `_apply_scale()`).
  - `map_screen.gd:7040-7050`: on `NOTIFICATION_WM_CLOSE_REQUEST`, cancel any running rating batch before joining `_job.finish()`, run `session.shutdown()`, and clear a `_session_shut_down = true` guard (or null `session`) so `NOTIFICATION_PREDELETE` never calls `session.shutdown()` a second time.
  - `map_bubble.gd:80-112`: cap `_circle_cache` (e.g., `MAX_CIRCLE_CACHE = 256`), key unpathed textures cleanly with `is_instance_id_valid()` eviction, and provide a `clear_cache()` helper.
  - `market_window.gd:66`: change `_first_use_hints_remaining` from `static var` to an instance `var` (reset in `reset_session()` to `3`) so hint state never leaks across new games or parallel tests.
  - `turn_controller.gd:376-386`: add explicit match arms for `FOCUS_CLOSED_DOOR` and `FOCUS_RETREAT_UNTIL_RIPE` in `end_turn()` so calling `end_turn()` directly never silently falls through to `cultivate(1)`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Stories 001–007: Core/feature simulation, `GameSession`, `GameQuery` backend caching/structured breakdown emission (Story 007), `RatingService`, Debug Terminal, and `LlmClient`.
- Story 008: Terrain shader, `TerrainView`/`MapView`, `BackgroundCall`, and audio fixes.
- Story 010: Full native rebuilds and end-to-end parity/fuzz/crawl regression gate.

---

## Files

*Expected code and test files:*

- `src/ui/hud/hud_readouts.gd` (modify — remove `FileAccess` `l10n_config.json` read & ambient `Loc` singleton)
- `src/ui/greybox/map_screen.gd` (modify — main-thread save-row localization, cached structured `_tip_*`, `_on_locale_changed` pickers, single `session.shutdown()` + cancel before `_job.finish()`, disconnect `size_changed` + `get_window()` guard)
- `src/ui/tooltip/tooltip_layer.gd` (modify — structured `content.breakdown` via `LocaleFormat`, cached `LinkButton` lists, throttled stationary `_hit()`/`_place_all()`, focus guard, `visible = true` + `modulate.a = 0.0` live region)
- `src/ui/windows/game_window.gd` (modify — structured `breakdown.steps` via `LocaleFormat` in `breakdown_tip()`)
- `src/ui/windows/refining_window.gd` (modify — route `format_breakdown_steps()` through shared `LocaleFormat` formatter)
- `src/ui/windows/talisman_screen.gd` (modify — return structured breakdown tooltip dict formatted via `LocaleFormat` instead of joined multi-line string)
- `src/ui/windows/character_window.gd` (modify — route `breakthrough_breakdown_tip()` through shared `LocaleFormat` formatter)
- `src/ui/windows/window_host.gd` (modify — guard `_opener.grab_focus()` with `is_inside_tree() and is_visible_in_tree()`)
- `src/ui/fight/fight_screen.gd` (modify — remove `accessibility_should_increase_contrast() >= 0` misuse, use `Control.accessibility_live`)
- `src/ui/hud/alert_row.gd` (modify — convert `_live_assertive`/`_live_polite` to `visible = true` + `modulate.a = 0.0`)
- `src/ui/windows/auction_house.gd` (modify — convert `_announce` to `visible = true` + `modulate.a = 0.0`)
- `src/ui/windows/barter_window.gd` (modify — convert `_announce` to `visible = true` + `modulate.a = 0.0`)
- `src/ui/windows/market_window.gd` (modify — convert `_announce` to `visible = true` + `modulate.a = 0.0`, reset `_first_use_hints_remaining` per session)
- `src/ui/hud/outliner_pins.gd` (modify — guard `block.get("outliner_pins") is Array` in `from_save()`)
- `src/ui/windows/game_menu.gd` (modify — revert controls on rejected `set_value()`, inject `MenuDim` ref, disconnect `size_changed`)
- `src/ui/hud/toast_stack.gd` (modify — re-resolve achievement title in `refresh_locale()`)
- `src/ui/windows/full_screen_host.gd` (modify — remove parent/sibling anchor heuristic mutation via explicit host container)
- `src/ui/map/map_bubble.gd` (modify — cap `_circle_cache` and evict invalid unpathed textures)
- `src/ui/turn/turn_controller.gd` (modify — explicit `FOCUS_CLOSED_DOOR` and `FOCUS_RETREAT_UNTIL_RIPE` arms in `end_turn()`)
- `tests/unit/ui/ui_l10n_tooltip_accesskit_remediation_test.gd` (new — GdUnit4 suite covering AC-1 through AC-4)
- `production/qa/evidence/code-review-remediation/story-009-hud-tooltips-1280x720.png` (new — retained Vulkan screenshot)
- `production/qa/evidence/code-review-remediation/story-009-hud-tooltips-1920x1080.png` (new — retained Vulkan screenshot)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: `HudReadouts` `DataRegistry`/DI `Loc` & thread-safe `build_save_rows()` (`TR-config-001`, `TR-l10n-001`)
  - Setup: Run static scan + unit tests verifying `src/ui/hud/hud_readouts.gd` has zero `FileAccess` calls and zero ambient singleton state; invoke `MapScreen.build_save_rows()` on a background thread with an instrumented `Loc` that asserts main-thread-only access.
  - Verify: Worker returns structured save-row keys/params with zero `Loc.t()` calls off-thread; main-thread localization produces identical localized save row labels across `en` and `vi`.
  - Pass condition: Zero off-thread `Loc` touches, zero `FileAccess` `l10n_config.json` reads outside `DataRegistry`, and `ui_frontend_rule_test.gd` passes.
- **AC-2**: Stationary hover caching, structured `LocaleFormat` breakdowns & focus guards (`TR-ui-002`, `TR-l10n-001`)
  - Setup: Hover HUD cultivation/lifespan/power/sect boxes across 10 `_process()` frames with stationary cursor in both `en` and `vi` locales; open breakdown tooltips in `CharacterWindow`, `RefiningWindow`, and `TalismanScreen`; close a tooltip/window whose opener control was hidden or removed from the tree.
  - Verify: `StatSheet` / `GameQuery.breakdown()` builds at most once per `state_revision` (0 rebuilds on stationary frames); `TooltipLayer.words(i)` executes zero `find_children()` calls per frame; Vietnamese breakdowns format decimals with `,` and Talisman tooltips render distinct `title` + `lines` rows; focus restoration logs zero Godot errors when the opener is detached/hidden.
  - Pass condition: All automated assertions pass and retained Vulkan screenshots (`1280x720`, `1920x1080`) show clean multi-line breakdown tooltips without clipping.
- **AC-3**: AccessKit live regions, `FightScreen` contrast check & `OutlinerPins.from_save()` validation (`TR-ui-001`, `TR-save-004`)
  - Setup: Inspect `TooltipLayer`, `AlertRow`, `AuctionHouse`, `BarterWindow`, `MarketWindow`, and `FightScreen` in GdUnit4 tests (`ime_and_accesskit_guards_test.gd` + new suite); pass `{"outliner_pins": 123}`, `{"outliner_pins": null}`, and `{"outliner_pins": "bad"}` directly to `OutlinerPins.from_save()`.
  - Verify: All 5 live-region labels have `visible == true`, `modulate.a == 0.0`, and `accessibility_live` set to `AccessibilityServer.LIVE_POLITE`/`LIVE_ASSERTIVE`; `FightScreen` has zero `accessibility_should_increase_contrast() >= 0` checks; `OutlinerPins.from_save()` returns `false` on every malformed input without altering existing pins.
  - Pass condition: 100% of AccessKit and `OutlinerPins` tests pass with `0` errors.
- **AC-4**: `GameMenu` rejection rollback, `ToastStack` locale title refresh, shutdown/signal hygiene & `TurnController` arms (`TR-ui-001`, `TR-session-001`)
  - Setup: Reject `PlayerSettings.set_value()` (simulating busy session) while changing locale/toggle in `GameMenu`; switch locale with an active achievement toast and open pickers; trigger `NOTIFICATION_WM_CLOSE_REQUEST` followed by `NOTIFICATION_PREDELETE` on `MapScreen`; fill `MapBubble._circle_cache` past cap with unpathed textures; call `MarketWindow.reset_session()`; call `TurnController.end_turn()` for `FOCUS_CLOSED_DOOR` and `FOCUS_RETREAT_UNTIL_RIPE`.
  - Verify: `GameMenu` controls revert immediately on rejected `set_value()`; achievement toast title and description both update to the new locale; open `_perk_picker`/`_mat_picker` refresh; `session.shutdown()` executes exactly once; `size_changed` signals disconnect cleanly on `_exit_tree()`; `MapBubble._circle_cache.size()` stays bounded; `_first_use_hints_remaining` resets cleanly; and `TurnController.end_turn()` never falls through to `cultivate(1)` for retreat/closed-door focuses.
  - Pass condition: All automated tests pass with `0` orphans, and `1280x720` / `1920x1080` Vulkan screenshots confirm clean HUD, tooltip, and menu rendering.

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- Automated GdUnit4 suite: `python -I tools/run-tests-balanced.py tests/unit/ui/ui_l10n_tooltip_accesskit_remediation_test.gd tests/integration/ui/ui_frontend_rule_test.gd tests/integration/ui/ui_no_builtin_tooltips_test.gd tests/integration/l10n/ime_and_accesskit_guards_test.gd tests/unit/ui/ui_outliner_test.gd tests/unit/ui/ui_l10n_coverage_bugfixes_test.gd` (exit code `0`, `0` failures, `0` orphans)
- Parse check on all modified `.gd` files
- Retained dual-resolution Vulkan screenshots (run-and-observe, non-waivable):
  - `production/qa/evidence/code-review-remediation/story-009-hud-tooltips-1280x720.png`
  - `production/qa/evidence/code-review-remediation/story-009-hud-tooltips-1920x1080.png`

**Status**: [x] Verified on `fix/code-review-remediation` (2026-12-04):
- Automated GdUnit4 suite (16 units, 139 cases): exit code `0`, `0` errors, `0` failures, `0` orphans
- `python -I tools/l10n/lint_strings.py --json`: `ok: true`, `C_ui_en: 1.0`, `C_ui_vi: 1.0`, `violations: []`
- Retained Vulkan Forward+ screenshots verified visually with `SCRIPT_ERROR_COUNT: 0`:
  - `production/qa/evidence/code-review-remediation/story-009-hud-tooltips-1280x720.png`
  - `production/qa/evidence/code-review-remediation/story-009-hud-tooltips-1920x1080.png`

---

## Dependencies

- Depends on: `production/epics/code-review-remediation/story-007-session-guidance-rating-and-terminal-fixes.md` (requires cached structured `GameQuery.breakdown()` `steps`)
- Unlocks: `production/epics/code-review-remediation/story-010-remediation-e2e-parity-and-regression-gate.md`
