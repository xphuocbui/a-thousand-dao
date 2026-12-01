# Story 009: BeastsWindow Side Panel, Z7 Material Picker, PlaceholderArt & Companion UI Touchpoints

> **Epic**: Spirit Beasts & Spirit Insects (Linh Thú & Linh Trùng)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: L
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/spirit-beasts.md` (Visual/Audio Requirements, UI Requirements; `AC-SB-15`)
**UX Spec**: `design/ux/beasts-window.md` (Approved 2026-11-30; `AC-BW-01` through `AC-BW-13`)
**Requirement**: `TR-ui-001`, `TR-ui-002`, `TR-session-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: `BeastsWindow` and companion UI touchpoints register all 7 Breakdown tooltips and pre-commit summaries strictly through `TooltipLayer.set_tip()` with `EscRouter` unwind and Godot 4.7 AccessKit live modes (`ADR-0005`), hold zero `GameSession` reference while routing all mutations via `action_requested` and Z7 material-picker peeks via `MapScreen`-mediated `material_picker_requested` (`ADR-0006`), and render structured `Breakdown.to_dict().steps` once per refresh (`ADR-0013`).
**ADR Version**: `ADR-0005`: `2026-11-29`; `ADR-0006`: `2026-11-29`; `ADR-0013`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: `ADR-0005` carries `HIGH` knowledge risk for Godot 4.5–4.7 UI/AccessKit APIs: use `AccessibilityServer.AccessibilityLiveMode` (`LIVE_OFF`, `LIVE_POLITE`, `LIVE_ASSERTIVE`) on `Control.accessibility_live` (never removed `DisplayServer.AccessibilityLiveMode`), compare `DisplayServer.accessibility_should_reduce_animation() == 1` strictly against `== 1`, use `RichTextLabel.ImageUnit` (`width_unit`/`height_unit`) instead of removed `*_in_percent`, and use `ScrollContainer.SCROLL_MODE_SHOW_NEVER` (never `SCROLL_MODE_DISABLED`) on horizontal scroll. Verified empirically on Godot 4.7.1 (`godot-471-api-probes-2026-11-29.md` Probe #4).

**Control Manifest Rules (this layer)**:
- Required: Register every tooltip via `TooltipLayer.set_tip(control, tip)` (zero built-in `Control.tooltip_text`), route `Esc` through `EscRouter.pick()`, wire `TooltipLayer.busy` to `TurnController.resolving`, render structured `Breakdown.to_dict().steps` without per-hover rebuilds, render all unpainted Phase D beast portraits & missing insect silhouettes via `PlaceholderArt` (`src/ui/placeholder_art.gd`), and enforce `>= 4.5:1` text / `>= 3:1` non-text WCAG contrast with dark-tinted `State pill`s on parchment.
- Forbidden: Never hold a `GameSession` reference or touch `WorldDB`/`session.db` inside `BeastsWindow`; never read session while `BackgroundCall` runs; never use `SCROLL_MODE_DISABLED` for horizontal scroll; never paint or modify files under `assets/portraits/` (Phase D); never draw brass `#C9A25A` on parchment, cinnabar `#84191B` on wood, or `#5BD66B`/`#E5384F` directly on `#E3D4AE` parchment.
- Guardrail: `BeastsWindow` tree build `< 50 ms`, panel open `<= 120 ms` (`0 ms` under Reduced Motion), main-thread UI frame time `<= 16.7 ms` (never `> 33 ms`), shared screen-wide fight companion flash budget `<= 3 flashes/s`.

---

## Acceptance Criteria

*From UX Spec `design/ux/beasts-window.md` (`AC-BW-01`–`AC-BW-13`) and GDD `design/gdd/spirit-beasts.md` (`AC-SB-15`):*

- [x] **Z6 `BeastsWindow` Layout, Compact `1280×720` Fold, `ADR-0006` Isolation & `PlaceholderArt` (`AC-BW-01`, `AC-BW-02`, `AC-BW-04`, `AC-BW-05`, `AC-BW-11`)**: `BeastsWindow` (`src/ui/windows/beasts_window.gd` + `.tscn`) mounts in `WindowHost` at `widths.beasts = 0.62` (`794 px` at `1280×720`, `1190 px` at `1920×1080`), builds in `< 50 ms` (`<= 120 ms` open, `0 ms` Reduced Motion, frame `<= 16.7 ms`), uses `GameWindow.use_side(420, true)` (`B3` Roster) + `GameWindow.body` (`B6` Detail with native `GameWindow.jump_to()` Section jumps) above `compact_width = 1500` and deterministically folds into a single vertical column inside `GameWindow.body` at `<= 1500` (`1280×720`), sets `ScrollContainer.SCROLL_MODE_SHOW_NEVER` + `HFlowContainer` + `AUTOWRAP_WORD_SMART` so zero horizontal scrollbars appear at `1280×720` (`75%`/`100%` `UiScale`) and `1920×1080` (`100%`/`150%` `UiScale`) including `+40%` expansion headroom; holds zero `GameSession`/`WorldDB`/`session.db`/`tooltip_text` references, emitting `action_requested` and `material_picker_requested(target_kind, target_id)` (`MapScreen` checks `not TurnController.resolving` before calling `GameQuery.companion_materials(...)`), sets `TooltipLayer.busy = true` and shows `"The world turns…"` after `300 ms` during `BackgroundCall`; renders `PlaceholderArt` (magenta-and-ink stripes + `"PLACEHOLDER"`) for all 21 unpainted Phase D authored beast portraits and missing insect icons (never touching `assets/portraits/`), uses `#1E2227` dark tiles (`1 px` shadow, NO outer glow), dark-tinted WCAG `State pill`s (`#84191B`/`#14523B`/`#1F4580`/`#5E4316`/`#2A1A12` + `16 px` bone `#E8D9B5`), `#0B0D10` dark chips for §7.5 icons on parchment, distinct `⟡` Pack Resonance vs `✦` Natal glyphs, and renders Empty, Refusal (`B4` + `2000 ms` `Refusal note`), `Look-only lock`, `focus_yield_share < 0.50`, Dead-Beast history, and read-only `"succession"`/`"ended"` states cleanly.
- [x] **Tab 1 & Tab 2 Interactive Controls, Z7 Material Picker & Confirmation Gates (`AC-BW-06`, `AC-BW-07`, `AC-BW-08`, `AC-BW-09`)**: Tab 1 renders slots (`Spirit Garden` / over-cap), stage `0..3` `tu_vi`, `beast_lifespan` (`#6E4600` + `⌛` at `<= 10%`), loyalty (`30`/`60` ticks, `50`/`30` floors, non-Natal `0` wild-return warning), Injured (`"Recovery starts next season"` when `injured_this_season`), `hatched_this_season` upkeep-waived pill, `[Tend]` enabled strictly on `injured_seasons > 0 OR loyalty < 70` (`Confirm in place` + `"Spends 1 season"`), non-authored 24-char UTF-8 NFC nickname edit (`context_menu_enabled = false`), Active/Benched toggle (max-1 active `+1` beast + Cap `#17` 1-click radio swap + `3000 ms` `Toast`), Z7 `Bind Natal` & `Peaceful Unbind / Sever & Release` `Decision window`s, and non-Natal `Confirm in place` release; Tab 2 renders `B2b` `B_swarm` load bar + `⚠ OVERLOAD` banner (listing reverse-priority trims & zeroed `k > 0` stumps), drag-free `[↑]`/`[↓]` priority reorder, Care Mode (`Breed`/`Maintain`/`Dormant`, confirmed `[Wake Colony]` burning `maintain_feed` & `prepaid_feed_lt` lock, `dormant_seasons/8` + `"Protected by Beast Pen"` vs `"Decay −5%/season"`, `pen.state == "fading"` warning, named-realm `heirloom_locked`, `hatched_this_season`/`evolved_this_season` waived pill, `breed_target`, `diet_credit`, `Stone Substitute 3.5×`, rare/aged-herb skip warning), Sub-row B Deploy `HSlider` + `SpinBox` + 5 presets (`0`/`Min`/`50%`/`Max Fit`/`All`) + `"Swarm Share: X% → Split ×Y"`, `[Cull]` (`Inline chooser` + `Confirm in place`, disabled at `count == 1`), and `[Disband]` (`Confirm in place`); clicking `[Advance Realm]` or `[Devouring Evolution]` opens the full-viewport centred Z7 `Decision window` Multi-Item Picker (`clamp(int(0.40 * layout_width), min(480, layout_width - 32), 768)`, initial focus `[Cancel]`, `Ctrl+F` `TextNorm.fold()` search, `V_core`/`V_evolve` bar, `ItemRarity.of >= min_rarity`, beast-catalyst checkmark, `herb_credit`, F2 odds `Breakdown`, BOTH `0.20×`/`0.60×` survivor counts + `"Swarm Sovereign: Already Awakened (preserved)"`, cinnabar commit button).
- [x] **7 Pillar-2 Breakdowns, Accessibility, `EscRouter` & Navigation/Sibling Touchpoints (`AC-BW-03`, `AC-BW-10`, `AC-BW-12`, `AC-BW-13`, `AC-SB-15`)**: All 7 Breakdowns + pre-commit hover summaries open via `TooltipLayer` on hover/`Q`/`F2`/`Y`; `BeastsWindow` opens via rebindable `B` (silenced on `InputGuards.is_text_input_active()` / `letter_hotkeys: false`), mandatory 4th C5 `[Companions]` button on player `CharacterWindow` (keeping HUD Z2 `<= 12` buttons), owned authored beast link (wild/NPC → `CharacterWindow`), and `AbodeScreen` `beast_pen` `[Manage Companions]` (leaving full screen to map first); `Esc` unwinds strictly via `EscRouter` (text/IME → tooltip → Z7 modal → inline confirm/chooser → close window returning focus); `Control.accessibility_live` uses `AccessibilityServer.AccessibilityLiveMode` (`LIVE_POLITE` / `LIVE_ASSERTIVE`) and inline icons use `RichTextLabel.ImageUnit`; `InventoryWindow` exposes `beast_egg`/`insect_brood` `[Hatch]` (`Confirm in place` with `"Spends 1 season"`, dynamic `brood.start_count`, Cap `#17` notice, closing & yielding cleanly to `hud.md:740` Z7 queue); `SectWindow` `SERVICES` renders Sect Beast Hall starter purchase (`Confirm in place`); `Outliner` adds `COMPANIONS` section (`"colony:" + id`, 12-pin cap); `event_resolver.gd` mounts Z7 opt-in `try_tame` modal; and `FightScreen` mounts the collapsible bottom Companions Strip (`0 px` at `0` companions, `<= 4` tiles + `+N` overflow in both columns, shared screen-wide `<= 3 flashes/s` budget) alongside `FightLogView` `"Companions"` filter & UI-only `t = 0 ms` Overload header row.
- [x] **Run-and-Observe Retained Visual Evidence (`AC-BW-02`, `AC-BW-05`, `AC-BW-08`, `AC-SB-15`)**: Launch the real game window and capture retained screenshots in `production/qa/evidence/` proving clean layout, zero horizontal scroll, `PlaceholderArt` rendering, and WCAG contrast across `1280×720` Tab 1, `1280×720` Tab 2, `1920×1080` Tab 1, `1920×1080` Tab 2, and `1280×720` Z7 Material Picker modal (`beasts-window-tab1-1280x720.png`, `beasts-window-tab2-1280x720.png`, `beasts-window-tab1-1920x1080.png`, `beasts-window-tab2-1920x1080.png`, `beasts-window-material-picker-1280x720.png`).

---

## Implementation Notes

*Derived from `ADR-0005`, `ADR-0006`, and `ADR-0013` Implementation Guidelines:*

- Build `src/ui/windows/beasts_window.gd` (new) extending `GameWindow` (`src/ui/windows/game_window.gd`), registering `"beasts"` in `WindowHost` (`src/ui/windows/window_host.gd`) and wiring `B` hotkey, `action_requested`, `material_picker_requested`, `pin_requested`, and `open_requested` in `MapScreen` (`src/ui/greybox/map_screen.gd`).
- Build the reusable Z7 Multi-Item `material_selection` Picker (`src/ui/windows/companion_material_picker.gd` (new)) mounted over `MapScreen`'s Z7 modal layer so it always centres over the full dimmed viewport and traps `Tab`/`Shift+Tab`/`F6` focus cleanly with `[Cancel]` focused first.
- Reuse `PlaceholderArt` (`src/ui/placeholder_art.gd`) whenever an authored beast portrait or insect icon texture path is absent on disk; do NOT create or touch any image under `assets/portraits/` (strictly Phase D).
- Set `context_menu_enabled = false` on every `LineEdit` and `SpinBox`, route search folding through `TextNorm.fold()`, keep all transitions routed through the single Reduced Motion helper (`PlayerSettings.reduced_motion or DisplayServer.accessibility_should_reduce_animation() == 1`), and use `AccessibilityServer.AccessibilityLiveMode` (`LIVE_POLITE`/`LIVE_ASSERTIVE`) for screen-reader live regions.

---

## Out of Scope

*Handled by neighbouring stories or later milestones — do not implement here:*

- Story 008: `GameSession` action execution and `GameQuery.beasts`/`companion_materials` snapshot construction.
- Phase D Art Production: Painting the 21 Spirit Beast portraits (`assets/portraits/`) and 8 Spirit Insect species silhouette illustrations (`PlaceholderArt` renders cleanly in M1).
- M2 (`m2-guidance-and-dao-do`): Full `#35` Guidance Layer HUD Group 4 snoozable alert system.
- M3 (`m3-localization`, `m3-audio-integration`): Full `.po` / Tier-2 locale catalog translation pass and `#38` companion audio cues.

---

## Files

*Planned code, scene, and test files:*

- `src/ui/windows/beasts_window.gd` (new)
- `src/ui/windows/beasts_window.tscn` (new)
- `src/ui/windows/companion_material_picker.gd` (new)
- `src/ui/windows/window_host.gd`
- `src/ui/windows/character_window.gd`
- `src/ui/windows/inventory_window.gd`
- `src/ui/windows/sect_window.gd`
- `src/ui/windows/abode_screen.gd`
- `src/ui/hud/outliner_panel.gd`
- `src/ui/hud/outliner_pins.gd`
- `src/ui/fight/fight_screen.gd`
- `src/ui/fight/fight_log_view.gd`
- `src/ui/greybox/map_screen.gd`
- `src/gameplay/events/event_resolver.gd`
- `tests/integration/beasts/beasts_window_ui_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: `BeastsWindow` responsive layout, `ADR-0006` isolation & `PlaceholderArt` (`AC-BW-01`, `AC-BW-02`, `AC-BW-04`, `AC-BW-05`, `AC-BW-11`)
  - Setup: Open `BeastsWindow` with 4 owned Spirit Beasts (incl. unpainted authored beast, Injured, Natal) and 4 Insect Colonies (incl. overloaded deploy, dormant, heirloom_locked) at `1280×720` (`75%`/`100%` `UiScale`) and `1920×1080` (`100%`/`150%` `UiScale`)
  - Verify: `1920×1080` shows `use_side(420, true)` (`B3`) + `body` (`B6`); `1280×720` folds vertically into `body`; zero horizontal scrollbars (`SCROLL_MODE_SHOW_NEVER`); `PlaceholderArt` displays for unpainted portraits; static check confirms zero `GameSession`/`WorldDB`/`tooltip_text` inside `beasts_window.gd`; `BackgroundCall` sets `TooltipLayer.busy = true` and shows `"The world turns…"` after `300 ms`; tree build `< 50 ms` and frame `<= 16.7 ms`
  - Pass condition: All automated assertions in `beasts_window_ui_test.gd` pass and both wide and compact layouts render cleanly with zero clipping or horizontal scroll.
- **AC-2**: Tab 1 & Tab 2 controls, Z7 Material Picker & confirmation gates (`AC-BW-06`, `AC-BW-07`, `AC-BW-08`, `AC-BW-09`)
  - Setup: Exercise Tab 1 (nickname edit, Active/Benched under Cap `#17`, `[Tend]`, `[Bind Natal]`, `[Peaceful Unbind / Sever]`, `[Advance Realm]`) and Tab 2 (`[↑]`/`[↓]` priority, `Wake Colony` confirm, Deploy slider/SpinBox/5 presets, `[Cull]` inline chooser, `[Disband]`, `[Devouring Evolution]`)
  - Verify: Every destructive or 1-season gate prints `"Spends 1 season"` / `0` refund with initial focus on `[Cancel]` and cinnabar action-named commit buttons; Z7 Material Picker centres over full dimmed viewport (`clamp(int(0.40 * w), min(480, w - 32), 768)`), filters via `Ctrl+F` `TextNorm.fold()` (`"tu kim"` → `"Tử Kim Sa"`), displays BOTH `0.20×`/`0.60×` survivor counts and `"Swarm Sovereign: Already Awakened (preserved)"` when applicable; Cap `#17` toggle emits `Toast` `"Auto-benched <name> under Beast Soul Union"`.
  - Pass condition: All modals trap focus cleanly, emit exact `action_requested` / `material_picker_requested` payloads, and never mutate state on cancel or refusal.
- **AC-3**: 7 Breakdowns, `EscRouter`, AccessKit & sibling UI touchpoints (`AC-BW-03`, `AC-BW-10`, `AC-BW-12`, `AC-BW-13`, `AC-SB-15`)
  - Setup: Open all 7 Breakdowns via hover, `Q`/`F2`, and Gamepad `Y`; test `B` hotkey (with/without `LineEdit` focus & `letter_hotkeys: false`), `CharacterWindow` C5 `[Companions]`, `InventoryWindow` `[Hatch]`, `SectWindow` Beast Hall, `AbodeScreen` `[Manage Companions]`, `Outliner` `COMPANIONS` pin, `event_resolver.gd` `try_tame`, `FightScreen` Companions Strip, and `FightLogView` `"Companions"` filter
  - Verify: `Esc` unwinds strictly 1 layer per press (IME/text → tooltip → modal → inline confirm/chooser → close window); `Control.accessibility_live` uses `AccessibilityServer.LIVE_POLITE`/`LIVE_ASSERTIVE`; HUD Z2 stays `<= 12` buttons; `InventoryWindow` `[Hatch]` closes cleanly and yields to Z7 queue; `FightScreen` strip collapses to `0 px` at `0` companions and enforces `<= 4` tiles + `+N` overflow under `<= 3 flashes/s`; Reduced Motion makes all transitions `0 ms`.
  - Pass condition: Keyboard-only, mouse-only, and partial-gamepad flows operate 100% of controls with zero console errors or WCAG contrast violations.
- **AC-4**: Retained run-and-observe screenshots (`AC-BW-02`, `AC-BW-05`, `AC-BW-08`, `AC-SB-15`)
  - Setup: Launch the real Godot 4.7.1 window at `1280×720` and `1920×1080` and capture Tab 1, Tab 2, and Z7 Material Picker
  - Verify: Visually inspect all 5 retained PNGs in `production/qa/evidence/` for readable text (`>= 16 px`/`14 px`/`11 px`), zero horizontal scroll, `State pill` legibility, dark `#1E2227` tiles with no outer glow, and `PlaceholderArt` stripes on unpainted portraits
  - Pass condition: All 5 PNG files exist under `production/qa/evidence/` and pass visual inspection against Art Bible §4 & §7.1–§7.6.

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- UI: Retained screenshots in `production/qa/evidence/` (all visually inspected, 0 clipping/overlap/horizontal scroll):
  - `production/qa/evidence/beasts-window-tab1-1280x720.png`
  - `production/qa/evidence/beasts-window-tab2-1280x720.png`
  - `production/qa/evidence/beasts-window-tab1-1920x1080.png`
  - `production/qa/evidence/beasts-window-tab2-1920x1080.png`
  - `production/qa/evidence/beasts-window-material-picker-1280x720.png`
  - `production/qa/evidence/beasts-window-tab1-1920x1080-scale150.png` (`150%` UiScale check at `1920×1080`)
- Automated UI regression test: `tests/integration/beasts/beasts_window_ui_test.gd` — 12/12 PASSED (`BEASTS_WINDOW_LATENCY wide_build_ms=28.57 < 50 ms`)
- Cross-suite verification (Godot 4.7.1 GdUnit4): 22/22 PASSED, 0 errors, 0 failures, 0 orphans (exit `0`):
  - `tests/integration/beasts/beasts_window_ui_test.gd`: 12/12 PASSED
  - `tests/integration/ui/ui_frontend_rule_test.gd`: 2/2 PASSED
  - `tests/integration/ui/ui_no_builtin_tooltips_test.gd`: 1/1 PASSED
  - `tests/unit/ui/ui_refining_window_test.gd`: 7/7 PASSED

**Status**: [x] Verified and Passing (2026-12-01)

---

## Dependencies

- Depends on: `production/epics/m1-spirit-beasts/story-002-continent-supply-market-and-abode-beast-pen.md`, `production/epics/m1-spirit-beasts/story-006-companion-combat-compilation-and-dual-engine-parity.md`, `production/epics/m1-spirit-beasts/story-007-succession-holding-death-release-and-save-roundtrip.md`, `production/epics/m1-spirit-beasts/story-008-game-session-actions-and-game-query-beasts.md`
- Unlocks: None
