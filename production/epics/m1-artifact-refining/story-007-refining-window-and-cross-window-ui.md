# Story 007: `RefiningWindow` Workbench UI & Cross-Window Touchpoints

> **Epic**: Artifact Refining (Luyện Chế Pháp Bảo) (`m1-artifact-refining`)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: L
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/gdd/artifact-refining.md` (`#16`, UI Requirements, `AC-AR-17`) · **UX Spec**: `design/ux/refining-window.md` (Approved 2026-11-30, Sections 3–14)
**Requirement**: `TR-session-001`, `TR-ui-002`, `TR-ui-001`, `TR-l10n-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade and Frontend Rule`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0010: String Externalization, Localization, and TextNorm`
**ADR Decision Summary**: `RefiningWindow` renders strictly from pure-peek `GameQuery` deep copies and dispatches 1-season commits off-thread via `BackgroundCall` with host `TooltipLayer.close_all()` and `TooltipLayer.busy: Callable`; every tooltip registers via `TooltipLayer.set_tip()` rendering structured `Breakdown.to_dict().steps` with `EscRouter` unwind; search folds diacritics via pure Foundation `TextNorm.fold()` with `AccessibilityServer` live modes and clean semantic string boundaries ready for M3 `.po` extraction.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: HIGH risk on Godot 4.7.1 (`ADR-0005`, `ADR-0010` Probe #4): (1) 4.6/4.7 dual focus separates mouse hover from keyboard/gamepad focus; (2) `Control.accessibility_live` uses 4.7's `AccessibilityServer.AccessibilityLiveMode` (`LIVE_OFF`, `LIVE_POLITE`, `LIVE_ASSERTIVE`, NOT `DisplayServer.AccessibilityLiveMode`); (3) compare `DisplayServer.accessibility_*()` tri-state ints strictly against `== 1` (never truthiness, since `-1` is truthy in GDScript); (4) guard `DisplayServer.ime_get_text()` with `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`; (5) use `Control.offset_transform_*` for container-safe hover transforms and never call `event.device == 0` for mouse/keyboard checks.

**Control Manifest Rules (this layer)**:
- Required: Register 100% of tooltips through `TooltipLayer.set_tip()` rendering `Breakdown.to_dict().steps`; route `Esc` through `EscRouter.pick()` in tooltip-first order; dispatch all mutating session actions via `BackgroundCall` (single-job guard; host `MapScreen` owns `TooltipLayer.busy: Callable`, never overwritten by `RefiningWindow`); consume `result.events` (zero `GameSession` signal connections); fold search text with `TextNorm.fold()`; verify with retained run-and-observe screenshots in `production/qa/evidence/`.
- Forbidden: Never use built-in Godot tooltip APIs (`Control.tooltip_text`, `ItemList`/`TabBar` built-in tooltips, `_make_custom_tooltip` — enforced by `ui_no_builtin_tooltips_test.gd`); never reference `WorldDB`, `FileAccess`, `TerminalViews`, or non-allowlisted `GameSession` members from `src/ui/` (enforced by `ui_frontend_rule_test.gd`); never rebuild `StatSheet`/`Breakdown` per hover frame; never use bare `"Luyện Khí"` as a refining label (only `"Luyện khí phòng"` proper noun exempt).
- Guardrail: Window open `<= 100 ms` (`<= 50 ms` headless query), live preview update on stepper click `<= 16 ms`, main-thread frame time `<= 16.7 ms` (never `> 33 ms`), tooltip tip `Callable` build `<= 1 ms`.

---

## Acceptance Criteria

*From `design/ux/refining-window.md` (Section 14) and `design/gdd/artifact-refining.md` (`AC-AR-17`), scoped to this story:*

- [x] **AC-1 (`RefiningWindow` 4-tab workbench, Pillar 2 previews, W4 UI gates, `BackgroundCall` busy discipline, & `R6` Post-Attempt Result Card — `AC-AR-17`)**: `RefiningWindow` opens inside `FullScreenHost` (`column_width = 1440` layout px, collapsing cleanly to single-column stacked compact `< 1500` layout px) under the persistent Z1 top bar (`56 layout px` / `84 screen px @ 150%`) with sticky R1 Title/Tab Bar, sticky R2 Workshop Context Header (no duplicate `linh thạch`), scrollable R3 Configuration & R4 Preview columns, pinned R5 Commit Bar (cinnabar buttons stamped `"1 season"`, inline non-timing-out `Confirm in place`), and centred R6 Post-Attempt Result Card: (a) Tab 1 implements all 5 Role filter chips (`All/Weapon/Armour/Ward Gear/Jewellery/Utility`), `Unbound Tradeable` default vs. `Personal Soul-Imprint` side-by-side stone-savings toggle, Structural-only (`V_cat = 0`) material list with `−5/−1/+1/+5/+10/Fill/Clear` steppers + `Auto-Fill` (`Gamepad X`) + per-stack & Formula I `origin_market`, persistent inline Element Tie-Break & Multi-Variant Convergence radio groups (not on the `Esc` stack), `0/0` jewellery Tier 3–4 advisory, `Breakdown` `TooltipLayer` links, Grade Odds bar, and F4 `>= 25%` Affix Bias list; (b) Tab 2 (Blueprints) and Tab 3 Tier Raise ONLY split `Structural (V_struct)` vs. `Catalyst (V_cat)` sections (Tab 1 and Tab 3 Modes A/B show Structural-only); (c) Tab 3 displays the always-visible `Self vs. Master Refiner Commission` toggle on Tier Raise (visibly disabled with exact reason away from `artifact_forge`, above `seat_max_tier`, or on W4 `Closed` / `Embargoed` non-member / `Hostile st <= -30` seats while Personal Tier Raise stays enabled), disables `0/0` jewellery on Tier Raise, enables rolled jewellery on Modes A/B, disables Mode A 1-affix lock when `size <= 1` (showing `2.0×` vs. `1.0×` Forge-Scarred free lock), and shows `"Original item safe on failure"`; (d) Tab 4 displays Current Natal Card (`Active`/`Paused`, `natal_seasons`, `+X.X%`, `single_artifact`, W4 Cap `#3` banner keyed on `c.natal_item_id != ""`), candidate list disabling `0/0` jewellery, and `[Cancel]`-focused switch reset `Confirm in place`; (e) all 1-season commits execute off-thread via `BackgroundCall` (host `MapScreen` calls `TooltipLayer.close_all()` and returns `true` from `TooltipLayer.busy`, never overwritten by `RefiningWindow`; handles non-`Dictionary` returns safely) and open `R6` with always-enabled `[Back to Workbench]`, `[Return to Map]`, `[Forge Again]` (Tabs 1–3 only, post-turn state-checked), Tab 4 `Natal Bond Attuned` variant (hiding `p_refine`/fuel/XP/`[Forge Again]`), and `Khí Đạo Level Up` banner when `leveled_up == true`.
- [x] **AC-2 (Two lock regimes, 7-tier precedence, keyboard/gamepad + `EscRouter` unwind, AccessKit, & M3-ready string hygiene — `AC-AR-17`)**: `event_waiting` Look-only locks all Tabs 1–4 commits, `Learn Blueprint`, and `Discard / Relinquish` (`"Resolve pending event first"`) while previews remain browsable; `< 50%` focus (`season_time_used > 0.50`) locks ONLY 1-season commits & `Attune Natal…` (`"Not enough season focus remaining (< 50%)"`) while leaving 0-season `Learn Blueprint` and `Discard / Relinquish` enabled; disabled reasons follow the exact 7-tier precedence (Busy → `event_waiting` → `< 50%` focus → Realm/Level/Forge/W4/Seat Tier → Eligibility → Materials/Catalyst → `linh thạch`); every interactive control (including R3/R4 section jumps and R6 focus trap) is reachable by Keyboard (`Tab`/`F6`/`Ctrl+Tab`/`Ctrl+F`/`Q`/`F2`/arrows) and Gamepad (`D-Pad`/`LB`/`RB`/`LT`/`RT`/`A`/`B`/`X`/`Y`/`R3`); `Esc` unwinds strictly one layer per press via `EscRouter.pick()` (Covering modal → Focused locked tooltip → Search/IME blur → Remaining open tooltip → Disarm `Confirm in place` → Dismiss `R6` → Exit); `Control.accessibility_live` uses `AccessibilityServer.LIVE_POLITE` (debounced `200 ms` on steppers) and `LIVE_ASSERTIVE` (refusals/confirm/outcomes); search uses `TextNorm.fold()` with `FEATURE_IME`-guarded hotkey suppression; zero bare `"Luyện Khí"` refining labels appear anywhere (only `"Luyện khí phòng"` exempt); and all containers tolerate `+40%` Vietnamese text expansion without clipping.
- [x] **AC-3 (Cross-window touchpoints, architectural boundary tests, & performance budgets — `AC-AR-17`)**: (a) `AbodeScreen` adds `"Open Workbench ›"` on the `earth_fire_furnace` work row deep-linking to Tab 1 (`return_to = "abode"`); (b) `MapScreen` / `PlacesPanel` exposes the `"Artifact Refining"` entry point and rebindable hotkey (`ui_open_refining`, default `F`, suppressed during text input/IME); (c) `CharacterWindow` displays the Khí Đạo mastery row (clickable to open `RefiningWindow` on the player's own sheet, strictly read-only on NPC sheets), Natal `Active`/`Paused` badge with tooltip, and NPC Give/Sell `bound: true` disable + Natal-break `Confirm in place`; (d) `InventoryWindow` / `ItemCardView` renders the `"Đồ phổ"` (`artifact_blueprint`) section after `"Trận đồ"`, exposes 0-season `"Learn Blueprint"`, replaces legacy `Nurture` with `"Attune Natal… (1 season)"` (Tab 4 deep-link) + `"Upgrade / Temper…"` (Tab 3 deep-link), exposes `0`-LT `"Discard / Relinquish"` strictly on `kind == "artifact" && bound == true` with active-quest guard & `Confirm in place`, renders top-left *Bản Mệnh* `Active`/`Paused` badge (`<= 30%`, zero overlap with bottom-right `×N`/`⚠`), and arms Natal-reset `Confirm in place` on BOTH `Unequip` and `Equip… → Replace`; (e) shared outbound Natal-break `Confirm in place` and `bound: true` refusal helper is exposed for `MarketWindow` (`Sell`/`Pawn`/`Barter`/`Consign`, integrated when `m1-market-economy` lands); (f) `tests/integration/ui/ui_frontend_rule_test.gd`, `tests/integration/ui/ui_no_builtin_tooltips_test.gd`, and `tests/unit/ui/ui_refining_window_test.gd` pass; and open/preview latencies stay `<= 100 ms` / `<= 16 ms` (`<= 16.7 ms` frame budget).
- [x] **AC-4 (Retained dual-resolution run-and-observe screenshots — `AC-AR-17`)**: Retained run-and-observe screenshots in `production/qa/evidence/` (`refining-window-1280x720-tab1.png` through `tab4`, `refining-window-1920x1080-tab1.png` through `tab4`, `refining-window-1920x1080-150pct.png`, `refining-window-result-card.png`, `refining-window-inventory-character.png`) verify zero text clipping, zero overlap, zero horizontal scrollbars, persistent `56/84 px` Z1 top bar, `>= 16 px` body / `>= 14 px` secondary / `>= 11 px` badge floors at `>= 100%` scale, and clean `PlaceholderArt` display when an icon is missing.

---

## Implementation Notes

*Derived from `ADR-0005`, `ADR-0006`, `ADR-0010`, `ADR-0013`, and `design/ux/refining-window.md`:*

- Build `src/ui/windows/refining_window.gd` (extending `Control`, hosted by `src/ui/windows/full_screen_host.gd` with `column_width = 1440` override) strictly as a stateless view over `GameQuery.refining_view(session)` and `GameQuery.refining_preview(session, cfg)` — keeping only ephemeral selection state (`tab_idx`, `selected_target_id`, `tier`, `forge_mode`, `sub_mode`, `use_commission`, `selected_mats`, `locked_affix_id`, `tie_break_elem`, `variant_elem`, `search_text`, `filter_chips`).
- Wire `RefiningWindow` into `src/ui/greybox/map_screen.gd` via `FullScreenHost`, emitting `action_requested(verb, args)`, `back_requested(return_to)`, and `wiki_requested(term_key)`. `MapScreen` runs the 1-season `GameSession` action via `BackgroundCall`, calls `TooltipLayer.close_all()` at job start, and reflects active-job state through its existing `TooltipLayer.busy: Callable`.
- Note on M3 deferral (`EPIC.md`): full `.po` / Tier-2 overlay localization (`Loc` class) lands in M3 (`m3-localization`). Keep all user-facing strings in `RefiningWindow` cleanly grouped as semantic string constants/formatting helpers (zero concatenated word fragments, zero bare `"Luyện Khí"` refining strings) so M3 can swap them to `loc.t()`/`loc.tn()` mechanically without touching layout code.
- Update `src/ui/windows/inventory_window.gd` and `src/ui/windows/item_card_view.gd` to replace legacy `"nurture"` with `"attune_natal"` Tab 4 deep-link, add `"upgrade_temper"` Tab 3 deep-link, `"learn_blueprint"`, and `"discard_bound"` (`kind == "artifact" && bound == true`), add the top-left *Bản Mệnh* badge plate (`#0B0D10` 85%, `1 px` `#1E2227` border, `#F4F1E8`), and arm `Confirm in place` on `Unequip` and `Equip… → Replace`.
- Update `src/ui/windows/character_window.gd` (Khí Đạo player-clickable vs. NPC read-only row, Natal status badge, NPC trade `bound: true` disable & Natal confirm) and `src/ui/windows/abode_screen.gd` (`earth_fire_furnace` `"Open Workbench ›"`).
- Keep all tooltips strictly on `TooltipLayer.set_tip(...)` rendering `Breakdown.to_dict().steps` (never `Breakdown.lines()` or `Control.tooltip_text`).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001–006: Data schemas, core refining formulas, `W4` backend gates, Natal Step 9b, `MoneyLedger` conservation, and `GameSession`/`GameQuery` backend implementation.
- Story 008: Final Art Bible contrast audit (`#0B0D10` across all 11 §7.5 hues), `colourblind: "red_green"` visual pass, Khí Vận crit motion / Reduced-Motion timing sign-off, and `refining-window-visual-evidence.md`.
- M1 (`m1-market-economy`): Full `MarketWindow` screen itself (this story delivers the reusable Natal-break & `bound: true` guard contract + `CharacterWindow` NPC Sell/Give enforcement).
- M3 (`m3-localization`, `m3-audio-integration`): `.po` / Tier-2 `Loc` overlay files and refining audio SFX.

---

## Files

*The code and test files created or modified by Story 007:*

- `src/ui/windows/refining_window.gd` (new)
- `src/ui/windows/full_screen_host.gd`
- `src/ui/greybox/map_screen.gd`
- `src/ui/windows/places_panel.gd`
- `src/ui/windows/abode_screen.gd`
- `src/ui/windows/character_window.gd`
- `src/ui/windows/inventory_window.gd`
- `src/ui/windows/item_card_view.gd`
- `src/ui/hud/esc_router.gd`
- `tests/unit/ui/ui_refining_window_test.gd` (new)
- `production/qa/evidence/refining-window-1280x720-tab1.png` (new)
- `production/qa/evidence/refining-window-1280x720-tab2.png` (new)
- `production/qa/evidence/refining-window-1280x720-tab3.png` (new)
- `production/qa/evidence/refining-window-1280x720-tab4.png` (new)
- `production/qa/evidence/refining-window-1920x1080-tab1.png` (new)
- `production/qa/evidence/refining-window-1920x1080-tab2.png` (new)
- `production/qa/evidence/refining-window-1920x1080-tab3.png` (new)
- `production/qa/evidence/refining-window-1920x1080-tab4.png` (new)
- `production/qa/evidence/refining-window-1920x1080-150pct.png` (new)
- `production/qa/evidence/refining-window-result-card.png` (new)
- `production/qa/evidence/refining-window-inventory-character.png` (new)
- `production/qa/evidence/refining-window-character-sheet.png` (new)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: `RefiningWindow` 4-tab functionality, Pillar 2 live previews, W4 Commission toggle, `BackgroundCall`, and `R6` Result Card
  - Setup: Launch Godot headless/windowed with a test save holding materials across rarities `1–4` (multiple `origin_market`s), known + unknown blueprints, a rolled ring, a Tier 1 `bt-fisher-sword`, and an equipped Natal Treasure; test at home abode (`earth_fire_furnace` L2) and at `artifact_forge` seats (Open, Closed, Embargoed non-member/member, Hostile `st=-30`)
  - Verify: (1) Tab 1 Role chips filter all 5 roles; Unbound defaults selected; Personal toggle displays exact LT savings; `Auto-Fill` and `−5/−1/+1/+5/+10/Fill/Clear` steppers update `V_struct`/`ρ`, Formula I `origin_market`, Grade Odds, F4 Affix Bias, and Fuel live; tie-break and multi-variant radios render inline; `0/0` jewellery at T3/T4 shows advisory; (2) Tab 2 & Tab 3 Tier Raise split `Structural` + `Catalyst` while Tab 1 & Tab 3 Modes A/B show Structural-only; (3) Tab 3 Commission toggle enforces W4 badges/disables while Personal stays enabled; Mode A/B enforce all guards; (4) Tab 4 displays `Active`/`Paused`, Cap `#3` banner (`c.natal_item_id != ""`), and `[Cancel]`-focused switch confirm; (5) 1-season commit runs via `BackgroundCall` with `TooltipLayer.close_all()` + `busy` active and renders R6 with `[Back to Workbench]`, `[Return to Map]`, `[Forge Again]` (Tabs 1–3 only), Tab 4 `Natal Bond Attuned` variant, and `Khí Đạo Level Up` banner
  - Pass condition: All 4 tabs, previews, W4 disables, off-thread execution, and R6 variants match `design/ux/refining-window.md` with zero errors or session mutations during preview

- **AC-2**: Two lock regimes, 7-tier precedence, Keyboard/Gamepad + `EscRouter` unwind, AccessKit, and terminology hygiene
  - Setup: Open `RefiningWindow` and `InventoryWindow` under (a) `event_waiting = true` and (b) `season_time_used = 0.55` (`< 50%` focus, no event); exercise Keyboard (`Tab`, `F6`, `Ctrl+Tab`, `Ctrl+F`, `Q`/`F2`, `Esc`) and Gamepad (`LB`/`RB`, `LT`/`RT`, `D-Pad`, `A`, `B`, `X`, `Y`, `R3`)
  - Verify: `event_waiting` locks Tabs 1–4 commits, `Learn Blueprint`, and `Discard / Relinquish`; `< 50%` focus locks ONLY 1-season ops while keeping `Learn Blueprint` and `Discard / Relinquish` enabled; `Esc` unwinds strictly one layer per press (tooltip → search blur → confirm disarm → R6 → exit); `TextNorm.fold()` matches `"phi kiem"` to `"Phi Kiếm"` without triggering single-letter hotkeys while search is focused; AccessKit live properties use `AccessibilityServer.LIVE_POLITE`/`LIVE_ASSERTIVE`; zero bare `"Luyện Khí"` refining labels appear
  - Pass condition: Every lock regime, 7-tier precedence string, input flow, and `EscRouter` step behaves deterministically with zero console errors

- **AC-3**: Cross-window deep-links, `InventoryWindow` / `CharacterWindow` / `AbodeScreen` updates, boundary tests, and latency budgets
  - Setup: Open `AbodeScreen`, player & NPC `CharacterWindow`, and `InventoryWindow`; run `ui_frontend_rule_test.gd`, `ui_no_builtin_tooltips_test.gd`, and `ui_refining_window_test.gd`
  - Verify: `AbodeScreen` `"Open Workbench ›"` opens Tab 1 (`return_to="abode"`); player `CharacterWindow` Khí Đạo row opens `RefiningWindow` while NPC sheet stays read-only; `InventoryWindow` shows `"Đồ phổ"` after `"Trận đồ"`, `Learn Blueprint`, `Upgrade / Temper…` (Tab 3), `Attune Natal…` (Tab 4), `Discard / Relinquish` (`kind == "artifact" && bound == true` only, refusing active quest target & non-artifact bound token), top-left *Bản Mệnh* badge without overlapping `×N`/`⚠`, and Natal `Confirm in place` on `Unequip` & `Equip… → Replace`; NPC Give/Sell disables `bound: true` items and arms Natal confirm; automated latency test asserts open `<= 100 ms` and preview update `<= 16 ms`
  - Pass condition: All automated UI tests (including `ui_frontend_rule_test.gd` and `ui_no_builtin_tooltips_test.gd`) exit `0` with zero orphan leaks (not exit `101`)

- **AC-4**: Retained dual-resolution run-and-observe screenshots
  - Setup: Run the game windowed at `1280×720` (`100%` scale) and `1920×1080` (`100%` and `150%` scale), capturing all 4 tabs, R6 Post-Attempt Result Card, and updated `InventoryWindow`/`CharacterWindow`
  - Verify: Inspect every retained PNG in `production/qa/evidence/` for text clipping, element overlap, horizontal scrollbars, persistent `56/84 px` Z1 top bar, absence of duplicate `linh thạch` in R2, `>= 16/14/11 px` text readability, and `PlaceholderArt` when an icon is missing
  - Pass condition: All retained screenshots exist in `production/qa/evidence/` and visually pass every layout and legibility check

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- UI: retained screenshots of every screen/tab touched (`production/qa/evidence/refining-window-1280x720-*.png`, `production/qa/evidence/refining-window-1920x1080-*.png`, `production/qa/evidence/refining-window-result-card.png`, `production/qa/evidence/refining-window-inventory-character.png`) + passing automated UI suite (`tests/unit/ui/ui_refining_window_test.gd`, `tests/integration/ui/ui_frontend_rule_test.gd`, `tests/integration/ui/ui_no_builtin_tooltips_test.gd`)

**Status**: [x] Verified (2026-11-30)
- **Automated GdUnit4 UI Suite (Godot 4.7.1)**: `9/9` suites, `104/104` test cases passed, `0` errors, `0` failures, `0` orphans, exit code `0` (`ui_refining_window_test.gd` 6/6, `ui_frontend_rule_test.gd` 2/2, `ui_no_builtin_tooltips_test.gd` 1/1, `ui_inventory_window_test.gd`, `ui_character_window_test.gd`, `ui_abode_screen_test.gd`, `ui_esc_router_test.gd`, `ui_item_card_test.gd`, `ui_places_panel_test.gd`).
- **Performance Budgets**: `REFINING_LATENCY open_ms=12.91` (`<= 100 ms`), `step_preview_ms=5.42` (`<= 16 ms`) on a 200-item / 131-blueprint bag.
- **Run-and-Observe Screenshots (Windowed Vulkan Forward+, visually inspected)**:
  - `1280×720 @ 100%`: `production/qa/evidence/refining-window-1280x720-tab1.png` .. `tab4.png` — compact stacked layout, persistent Z1 top bar, pinned R5 commit bar with summary pill, zero overlap or horizontal scrollbars.
  - `1920×1080 @ 100%`: `production/qa/evidence/refining-window-1920x1080-tab1.png` .. `tab4.png`, `refining-window-result-card.png`, `refining-window-inventory-character.png`, `refining-window-character-sheet.png` — full two-column `1440 px` workbench, `#0B0D10` element chips, `PlaceholderArt` fallback on missing icons, R6 Result Card with Khí Vận Crit seal + Khí Đạo Level Up banner, top-left *Bản Mệnh* badge & `Đồ phổ` chip in Inventory, clickable Khí Đạo mastery row & `Natal · Active +14.5%` badge in Character Sheet.
  - `1920×1080 @ 150%`: `production/qa/evidence/refining-window-1920x1080-150pct.png` — clean compact scaling at `84 screen px` Z1 top bar, zero clipping or overflow.
  - Visual polish caught & fixed on first screenshot pass: replaced `HFlowContainer` with `HBoxContainer` on R6 Result Card heading (`autowrap` vertical-collapse bug), moved hidden AccessKit live labels into `_workbench_root` and hid unused `GameWindow` separators (reclaiming ~60 px vertical workspace and eliminating R4 bottom clip), and set Tab 1 fixture to Unbound Tradeable default.

---

## Dependencies

- Depends on: `production/epics/m1-artifact-refining/story-004-tier-raising-commissions-and-tempering.md`, `production/epics/m1-artifact-refining/story-005-natal-bond-step9b-and-cap3.md`, `production/epics/m1-artifact-refining/story-006-session-economy-and-save-integration.md`
- Unlocks: `production/epics/m1-artifact-refining/story-008-art-bible-visual-and-accessibility-polish.md`
