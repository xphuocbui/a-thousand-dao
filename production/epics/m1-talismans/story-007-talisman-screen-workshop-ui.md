# Story 007: TalismanScreen Workshop UI, `GameQuery` Pure Reads & `TurnController` Focus

> **Epic**: Talismans (Phù Lục / Phù Đạo)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: L
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/talismans.md` (`#18`, Visual/Audio, UI Requirements, `AC-TL-19`) + Approved UX Spec `design/ux/talisman-screen.md` (`§3–§14`, `AC-UX-TL-01`..`08`, `10`..`13`)
**Requirement**: `TR-session-001`, `TR-ui-002`, `TR-ui-001`, `TR-save-004`, `TR-l10n-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0007: Frontend's Own Block in Save Files`, `ADR-0010: String Externalization, Localization, and TextNorm`
**ADR Decision Summary**: All workshop reads traverse synchronous `O(1)` pure-peek `GameQuery` deep copies with zero `GameSession` signal connections and UI-owned `TurnController.choose_draw_talisman()` focus selection (`ADR-0006`, `ADR-0007`); all tooltips and `Breakdown` readouts route through `TooltipLayer.set_tip()` with `EscRouter`, AccessKit `AccessibilityServer.LIVE_*`, and `TextNorm.fold()` IME-safe search (`ADR-0005`, `ADR-0010`).
**ADR Version**: 2026-11-29 (`ADR-0005`: 2026-11-29; `ADR-0006`: 2026-11-29; `ADR-0007`: 2026-11-29; `ADR-0010`: 2026-11-29)

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: `ADR-0005` & `ADR-0010` (HIGH risk — 4.5–4.7 post-cutoff): use `AccessibilityServer.AccessibilityLiveMode` (`LIVE_OFF`, `LIVE_POLITE`, `LIVE_ASSERTIVE`) for `Control.accessibility_live` (not deprecated `DisplayServer.AccessibilityLiveMode`), compare `DisplayServer.accessibility_*()` strictly against `== 1` (never truthiness), guard `DisplayServer.ime_get_text()` with `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`, and respect 4.6 dual focus (`hover` separate from keyboard focus). `ADR-0006` (MEDIUM risk): pure-JSON `duplicate(true)` copies are verified clean on 4.7.1; `BackgroundCall` single-job guard drives `TooltipLayer.busy`.

**Control Manifest Rules (this layer)**:
- Required: Register every tooltip via `TooltipLayer.set_tip()` (zero built-in `tooltip_text`), format `Breakdown.to_dict().steps` (never `Breakdown.lines()`/`_fmt()`), route `Esc` through `EscRouter.pick()`, keep 100% of UI strings in clean semantic string constants/formatting helpers (zero concatenated fragments, single-language labels per control, ready for mechanical M3 `loc.t()`/`loc.tn()` swap) and search through Foundation `TextNorm.fold()`, run all `GameSession` `## Action.` calls off-thread via `BackgroundCall` with `TooltipLayer.busy` wired, and use `LinkStyle.style_of("item", r, "wood")` on `#1B120C` dark tile ground and `"paper"` on `#E3D4AE` parchment (`ADR-0005`, `ADR-0006`, `ADR-0010`).
- Forbidden: Never use Godot built-in tooltip APIs (`Control.tooltip_text`, `set_tab_tooltip`, `set_item_tooltip`), never reference `WorldDB` or non-allowlisted `GameSession` fields in `src/ui/`, never connect `src/ui/` to `GameSession` signals, never call bare `tr()`/`tr_n()`, never place dark `"paper"` rarity hexes on dark tile ground `#1B120C`/rosewood `#2A1A12` or brass `#C9A25A` on parchment, and never use cinnabar `#84191B` on workshop buttons outside Z7 `Confirm Seal` and Map `End turn` (`ADR-0005`, `ADR-0006`, `ADR-0010`).
- Guardrail: `TalismanScreen` first visible frame `< 200 ms`; `GameQuery.talismans()` + `talisman_preview()` `<= 50 ms` headless; main-thread frame time `<= 16.7 ms` (never `> 33 ms`); tooltip Callable `<= 1 ms`; `Breakdown` built once per state revision, never per hover frame (`ADR-0005`, `ADR-0006`).

---

## Acceptance Criteria

*From GDD `design/gdd/talismans.md` (`AC-TL-19`) and UX Spec `design/ux/talisman-screen.md` (`AC-UX-TL-01`..`08`, `10`..`13`), scoped to this story:*

- [x] **AC-1 (6 `GameQuery` Pure Reads, 8 `GameSession` `## Action.` Facade Hooks, & UI-Owned `TurnController.choose_draw_talisman` — `AC-UX-TL-03`, `ADR-0006`, `ADR-0007`)**: Implement and unit-test all 6 `GameQuery` pure-peek methods (`talismans`, `talisman_preview`, `phu_bao_seal_preview`, `sealing_job`, `talisman_material_hints`, `talisman_pouch`) and all 8 `GameSession` `## Action.` methods (`learn_talisman_pattern`, `slot_talisman`, `set_talisman_guard`, `set_phu_bao_blind_auto_arm`, `set_fight_prep_talisman`, `set_phu_bao_safety_latch`, `toggle_utility_talisman`, `cancel_sealing_job`) returning `{ok, lines, events: Array[Dictionary]}` with `ok: false` zero-mutation guarantees and `Look-only lock` enforcement (`pending_blocker().kind != "none"` following `life_over -> perk_pick -> event -> mercy -> none`). Add UI-owned `TurnController.choose_draw_talisman(params)` and `TurnController.can_do("draw_talisman")` (refusing when `focus_yield_share < 0.50`): browsing `TalismanScreen`, picking materials, inspecting tooltips, and clicking `"Set Season Focus: Inscribe Talisman"` leave `GameSession.to_dict()` and `session.rng` byte-identical until Map cinnabar `End turn` dispatches `draw_talisman(params)` via `BackgroundCall`. `ui_frontend_rule_test.gd` and `ui_no_builtin_tooltips_test.gd` pass with zero violations.
- [x] **AC-2 (`TalismanScreen` 3-Tab Workshop, Smart-Default / Manual Picker, 8 R2–R4 Sourcing Hints, Locked Tab 3, Z7 `Confirm Seal`, & Z5 Sealing Progress — `AC-UX-TL-05`, `AC-UX-TL-06`, `AC-UX-TL-07`, `AC-UX-TL-08`)**: `TalismanScreen` (`FullScreenHost`, reachable from Map Z5 Focus Comparison, `AbodeScreen` `talisman_altar`, `ProvinceWindow`/`SectWindow` `talisman_hall`, `InventoryWindow` `"Open Workshop"`, and Z5 `"Inspect Sealing…"` with zero new Z2 button) renders `T1` sticky Venue/Mastery/Lock header, `T2` 3 tabs (`Draw Talismans`, `Patterns`, always-visible keyboard/gamepad-focusable `Seal Talisman Treasure` locked preview below Core Formation) + IME-safe `TextNorm.fold()` search, `T3` grouped templates / patterns (`Known`/`In Bag`/`Codex Only`) / whitelisted direct-hit arts + expandable Excluded Arts + Combat Pouch snapshot, `T4` tier selector, smart-default + click-to-assign `[Pick Manually…]` substrate/catalyst picker (zero drag-only), collapsible `[▸ Where to source R2–R4 materials (8)]` drawer (with `linh_thach_khoang` exclusion & `6,000 LT` R4 shelf-cap note), persistent amber `⚠` Inline Warning Banners (surplus, Origin split, R4 shelf cap, `< 50%` season remaining), pure-peek `Breakdown` preview card (or Active Sealing Job panel with `reserved_ink` Escrow Chip & `[Cancel Sealing]` Confirm-in-place), and `T5` pinned wood/brass action footer. Tab 3 opens modal Z7 `Confirm Seal` (`before -> after`, worst risk band, 7 stop triggers, cinnabar `#84191B` `Confirm Seal`) returning to Map Z5 stepped sealing progress + focused latched Stop (`Esc`/`B`). Active `Sealing Exhaustion` displays exact countdown on disabled commit button and Z1 cultivation-speed Breakdown. Partitioned `Look-only lock` disables workshop mutations while keeping browsing/previews/tooltips live.
- [x] **AC-3 (`TooltipLayer`, `EscRouter`, Multi-Resolution `1280×720` & `1920×1080` + `UiScale` Floor, & Art Bible Contrast — `AC-UX-TL-01`, `AC-UX-TL-02`, `AC-UX-TL-04`, `AC-UX-TL-10`, `AC-TL-19`)**: Every derived metric opens lockable `TooltipLayer` (`300 ms` delay, `1,000 ms` lock bar, middle-click/`Q`/`F2`/Gamepad `Y`, nesting depth `5`, structured `Breakdown.to_dict().steps`, level-1 `gap >= 1` *Phù Bảo* `pb_windup`/`qi_cost`/blood-essence risk disclosure). `EscRouter.pick()` follows exact 6-step precedence (IME blur -> top tooltip -> modal -> disarm `Confirm in place` -> inline drawer -> exit to `return_target`). Retained screenshots in `production/qa/evidence/talisman-screen-1280x720.png` and `production/qa/evidence/talisman-screen-1920x1080.png` (plus `UiScale 75%/100%/150%` checks) verify: `< 1500 px` compact vertical stacking with zero horizontal scroll, `>= 16 px` body / `>= 14 px` tooltip floors, `>= 36×36 px` workshop hit targets, `LinkStyle.style_of("item", r, "wood")` on `#1B120C` tile frames (`>= 3.0:1`), `"paper"` on `#E3D4AE` parchment text (`>= 4.5:1`), zero dark rarity hexes on rosewood, zero brass on parchment, cinnabar `#84191B` strictly on Z7 `Confirm Seal` / Map `End turn`, and `PlaceholderArt` on missing icons. Open latency `< 200 ms`, preview `<= 50 ms`, frame time `<= 16.7 ms`.
- [x] **AC-4 (Keyboard/Mouse/Gamepad Completeness, AccessKit, Reduced Motion, Colorblind, & M3-Ready String Hygiene / `+40%` Overflow — `AC-UX-TL-11`, `AC-UX-TL-12`, `AC-UX-TL-13`)**: Full keyboard (`Tab`/`F6`/`Ctrl+Tab`/Arrows/`Enter`/`Q`/`Esc`, focus trap in Z7 modal), mouse (click-to-assign, scroll, right-click no-op), and Gamepad Partial (`D-pad`, `LT`/`RT` tabs, `A`/`B`/`Y`, `R3` Inspect mode) flows work end-to-end. AccessKit sets accessible names/roles/states (including locked Tab 3) and announces via `AccessibilityServer.LIVE_POLITE` / `LIVE_ASSERTIVE` (`DisplayServer.accessibility_should_reduce_animation() == 1` collapses animations/flashes to `0 ms`, `<= 3 flashes/s` everywhere; zero color-only cues). All UI text uses clean semantic string constants/formatting helpers (zero concatenated fragments, single-language labels per control, ready for mechanical M3 `loc.t()`/`loc.tn()` swap), synthetic `+40%` string-length expansion and Vietnamese stacked diacritics (`1.35 <= line_height/px <= 1.55`) fit without clipping (deferring `Loc`/`loc.t()`/`[MISSING:...]`/`en_PSEUDO` runtime verification to `m3-localization`), and typing `"hoa cau"` matches `"Hỏa Cầu Phù"` via `TextNorm.fold()`.

---

## Implementation Notes

*Derived from `ADR-0005`, `ADR-0006`, `ADR-0007`, & `ADR-0010` Implementation Guidelines:*

1. **`GameQuery` & `GameSession` Facade (`src/gameplay/session/game_query.gd`, `src/gameplay/session/game_session.gd`):**
   - Add the 6 static pure-peek `GameQuery` methods returning `duplicate(true)` deep copies (memoized only in non-serialized `session._read_cache` keyed by `state_revision`, never static vars).
   - Add/register the 8 `## Action.` methods on `GameSession` and update `ui_frontend_rule_test.gd` allowlist if needed.
2. **`TurnController` Focus Hook (`src/ui/turn/turn_controller.gd`):**
   - Add `choose_draw_talisman(params: Dictionary)` mirroring `choose_cultivate()` / `choose_travel()` with zero `GameSession` writes on click; enforce `can_do("draw_talisman")` checking `focus_yield_share >= 0.50` and `pending_blocker().kind == "none"`.
3. **`TalismanScreen` (`src/ui/windows/talisman_screen.gd (new)` — programmatic `FullScreenHost` matching `src/ui/windows/abode_screen.gd`):**
   - Build all 5 layout zones (`T1`–`T5`), 3 tabs, inline click-to-assign Material/Catalyst chooser, 8 R2–R4 Sourcing Hints drawer, Active Sealing Job panel, and Z7 `Confirm Seal` `CentreWindow` modal.
   - Wire entry points from `MapScreen` / `FocusComparison` (Z5), `AbodeScreen` (`talisman_altar`), `ProvinceWindow`/`SectWindow` (`talisman_hall`), `InventoryWindow` (`"Open Workshop"`), and Z5 Active Sealing Progress strip (`"Inspect Sealing…"` + focused latched Stop).
   - Wire `TooltipLayer.busy` to the host `BackgroundCall` guard, use `LinkStyle.style_of("item", r, "wood")` / `"paper"` strictly per WCAG table in `talisman-screen.md §12`, and group all user-facing strings in clean semantic string constants/formatting helpers (zero concatenated fragments, single-language labels per control, ready for mechanical M3 `loc.t()`/`loc.tn()` swap; `TextNorm.fold()` for search, `InputGuards.is_text_input_active()` for IME; full `Loc`/`.po`/`en_PSEUDO` runtime lands in `m3-localization`).
4. **Run-and-Observe Verification (`.agents/docs/run-and-observe.md`):** Launch the Godot app via `commands.run` / `--shots` at `1280×720` and `1920×1080` and retain screenshots under `production/qa/evidence/talisman-screen-*.png`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- `production/epics/m1-talismans/story-008-cross-screen-talisman-touchpoints-ui.md`: Sibling cross-screen touchpoints (`CombatTab` `C1–C5` pouch/inspector, Fight Preparation overlay, Fight Screen `pb_windup` / `"-N Blood-Essence"` / `run_pb_charges` / Post-Fight summary, `InventoryWindow` full talisman card/badge overhaul, Breakthrough Preview toggle, Travel Focus Comparison departure toggles, Event Card in-context toggles).
- **M3 (`m3-localization`, `m3-audio-integration`)**: Full `.po` / Tier-2 `Loc` overlay runtime (`loc.t()`/`loc.tn()`, `[MISSING:...]`, `en_PSEUDO`) and audio SFX playback (this story uses clean semantic string constants/formatting helpers ready for mechanical M3 swap and silent audio hooks).

---

## Files

*The code and test files created or changed by this story:*

- `src/gameplay/session/game_query.gd`
- `src/gameplay/session/game_session.gd`
- `src/ui/turn/turn_controller.gd`
- `src/ui/windows/talisman_screen.gd` (new)
- `src/ui/windows/abode_screen.gd`
- `src/ui/windows/province_window.gd`
- `src/ui/windows/sect_window.gd`
- `src/ui/greybox/map_screen.gd`
- `tests/unit/crafting/talisman_query_and_actions_test.gd` (new)
- `production/qa/evidence/talisman-screen-1280x720.png` (new — retained screenshot)
- `production/qa/evidence/talisman-screen-1920x1080.png` (new — retained screenshot)
- `production/qa/evidence/talisman-screen-tab3-1280x720.png` (new — retained screenshot)
- `production/qa/evidence/talisman-screen-tab3-1920x1080.png` (new — retained screenshot)
- `production/qa/evidence/talisman-screen-confirm-seal-1280x720.png` (new — retained screenshot)
- `production/qa/evidence/talisman-screen-confirm-seal-1920x1080.png` (new — retained screenshot)

---

## QA Test Cases

*Written by `qa-lead` at story creation (`review_mode: full`). Automated boundary/facade tests go in `tests/unit/crafting/talisman_query_and_actions_test.gd`; UI checks execute via run-and-observe with retained screenshots.*

- **AC-1**: `GameQuery` pure-peek immutability, 8 `GameSession` actions, & `TurnController.choose_draw_talisman`
  - Setup: Headless `GameSession` + `TurnController` unit test harness (`talisman_query_and_actions_test.gd`) plus `ui_frontend_rule_test.gd` and `ui_no_builtin_tooltips_test.gd`.
  - Verify: Call all 6 `GameQuery` methods and `TurnController.choose_draw_talisman(params)` across idle, active sealing, and blocker states; call all 8 `GameSession` `## Action.` methods with valid and refused payloads; run static UI rule suites.
  - Pass condition: `to_dict()` and `rng.state` are byte-identical after every `GameQuery` call and `choose_draw_talisman` call; all 8 actions return `{ok, lines, events: Array[Dictionary]}` with zero mutation on `ok == false` and enforce `Look-only lock`; `ui_frontend_rule_test.gd` and `ui_no_builtin_tooltips_test.gd` pass with `0` violations.

- **AC-2**: `TalismanScreen` 3-tab flows, smart-default vs manual picker, locked Tab 3, Z7 `Confirm Seal`, & Z5 Sealing Progress
  - Setup: Launch game at Qi Refining (below Core Formation) and at Core Formation+ (with `sealing_job == null`, active `sealing_job`, `Sealing Exhaustion`, `focus_yield_share = 0.40`, and `pending_event` active).
  - Verify: Open `TalismanScreen` from all 5 entry points; inspect Tab 1 smart-default (cheap herb over rare herb), `[Pick Manually…]` amber `⚠` surplus/origin banners, 8 R2–R4 Sourcing Hints drawer, `< 50%` warning banner; visit Tab 2 Patterns; select locked Tab 3 below Core Formation; open Z7 `Confirm Seal` at Core Formation+, confirm to Map Z5 progress + focused latched Stop, and cancel via `Confirm in place`.
  - Pass condition: All 5 entry points open the right tab and return to `return_target`; zero Z2 button added; locked Tab 3 is focusable/selectable; Z7 modal shows `before -> after`, worst risk band, 7 stops, and cinnabar `Confirm Seal`; Z5 shows `"Sealing Talisman Treasure: season X of Y"` with latched Stop; `Look-only lock` disables all workshop mutations while keeping previews/tooltips live.

- **AC-3**: Multi-resolution `1280×720` & `1920×1080` + `UiScale` floor, `TooltipLayer`, `EscRouter`, & Art Bible contrast
  - Setup: Capture retained screenshots at `1280×720` (`UiScale 100%` and `75%`) and `1920×1080` (`UiScale 100%` and `150%`); open `Breakdown` tooltips (including `gap >= 1` *Phù Bảo* level-1 risk) and step `Esc` through all 6 `EscRouter` layers.
  - Verify: Check retained PNGs (`production/qa/evidence/talisman-screen-1280x720.png`, `talisman-screen-1920x1080.png`) for compact `< 1500 px` vertical stacking, zero horizontal scroll, hit target sizes (`>= 36×36 px`), `16 px`/`14 px` text floors, `"wood"`/`"paper"` WCAG contrast tokens, `PlaceholderArt` on missing icon, and frame timing (`<= 16.7 ms`).
  - Pass condition: Zero overlapping controls, zero clipped glyphs, zero dark rarity hexes on `#1B120C`/`#2A1A12`, zero brass on parchment, cinnabar strictly on Z7 `Confirm Seal` / Map `End turn`, all 6 `EscRouter` layers unwind cleanly, open `< 200 ms` and preview `<= 50 ms`.

- **AC-4**: Keyboard/Mouse/Gamepad completeness, AccessKit, Reduced Motion, & M3-ready string hygiene / `+40%` overflow
  - Setup: Run full draw-focus + manual pick + locked Tab 3 + Z7 cancel flow under keyboard-only, mouse-only, and Gamepad Partial; toggle Reduced Motion (`setting` / `accessibility_should_reduce_animation() == 1`); verify active M1 UI strings plus synthetic `+40%` label-length expansion and Vietnamese stacked-diacritic strings (`1.35 <= line_height/px <= 1.55`).
  - Verify: Check `Tab`/`F6`/`Ctrl+Tab`/`Q`/`F2`/`Esc`, `LT`/`RT`/`A`/`B`/`Y`/`R3`, AccessKit `accessibility_name`/`accessibility_live` (`AccessibilityServer.LIVE_*`), `0 ms` instant Reduced Motion transitions, clean semantic string constants/formatting helpers (zero concatenated fragments, single-language labels per control, ready for mechanical M3 `loc.t()`/`loc.tn()` swap), and `TextNorm.fold()` `"hoa cau"` -> `"Hỏa Cầu Phù"` search match.
  - Pass condition: 100% of controls reachable without mouse or drag; zero clipped labels under synthetic `+40%` expansion or stacked Vietnamese uppercase diacritics; zero color-only cues (`Loc`/`loc.t()`/`[MISSING:...]`/`en_PSEUDO` runtime verification deferred to `m3-localization`).

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- **Automated GdUnit4 Suites (Exit code `0`, `31/31` passed, `0` errors, `0` failures, `0` orphans)**:
  - `tests/unit/crafting/talisman_query_and_actions_test.gd` (`4/4` passed — AC-1..AC-4, open latency `< 200 ms`, preview latency `<= 50 ms`)
  - `tests/integration/ui/ui_frontend_rule_test.gd` (`2/2` passed — ADR-0006 zero violations)
  - `tests/integration/ui/ui_no_builtin_tooltips_test.gd` (`1/1` passed — ADR-0005 zero built-in tooltips)
  - `tests/unit/ui/ui_refining_window_test.gd` (`7/7` passed)
  - `tests/unit/ui/turn_controller_hardening_test.gd` (`5/5` passed)
  - `tests/integration/crafting/phu_bao_sealing_and_save_test.gd` (`4/4` passed)
  - `tests/integration/crafting/talisman_utilities_integration_test.gd` (`8/8` passed)
- **Windowed Retained Screenshots (Godot 4.7.1 Vulkan, visually inspected via `read_file`)**:
  - `production/qa/evidence/talisman-screen-1280x720.png` (Tab 1 compact `< 1500 px` single-column stack, zero horizontal scroll, `PlaceholderArt` `56x56` tiles, `#2A1A12`/`#E8D9B5` rosewood header/footer, wood/brass primary action)
  - `production/qa/evidence/talisman-screen-1920x1080.png` (Tab 1 2-column 1440 px layout, amber `⚠` surplus & mixed-origin banners, lockable Breakdown links, Smart Default vs `[Pick Manually…]`, collapsible 8 R2–R4 Sourcing Hints drawer, Combat Pouch snapshot)
  - `production/qa/evidence/talisman-screen-tab3-1280x720.png` & `production/qa/evidence/talisman-screen-tab3-1920x1080.png` (Tab 3 Sealable Direct-Hit Arts, Excluded Arts disclosure, Cross-Realm Wielding Risk `Gap 0..2`, Sealing Exhaustion amber warning)
  - `production/qa/evidence/talisman-screen-confirm-seal-1280x720.png` & `production/qa/evidence/talisman-screen-confirm-seal-1920x1080.png` (Z7 `Confirm Seal` modal with `Before → After`, Worst Risk Band, 7 Stop Triggers, pinned `[Cancel (Esc)]` + sole cinnabar `#84191B` `[Confirm Seal]`)

**Status**: [x] Verified and Passing (2026-12-01)

---

## Dependencies

- Depends on: `production/epics/m1-talismans/story-003-phu-bao-sealing-escrow-and-save.md`, `production/epics/m1-talismans/story-005-tribulation-multiwave-and-economy.md`, `production/epics/m1-talismans/story-006-travel-breakthrough-and-event-utilities.md`
- Unlocks: `production/epics/m1-talismans/story-008-cross-screen-talisman-touchpoints-ui.md`
