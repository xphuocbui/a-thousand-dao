# Story 006: Great Projects `ProvinceWindow` (`P3 Works`/`P3 Places`) & `AbodeScreen` (`Monument`) UI

> **Epic**: Great Projects (Đại Công Trình — System #49)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: L
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/great-projects.md` (Core Rules 2, 7, 9, 12, 15; UI Requirements; `AC-GP-24`, `AC-GP-25`)
**UX Spec**: `design/ux/province-panel.md` (`Great Project Card Specification`, `Active Signature Landmark Perk Banner`, `AC-PP-GP-01..08`), `design/ux/abode-screen.md` (`A1b` `Monument` tab, Phase-2 Own-Ground Monument panel, `Tụ Linh Trận` upkeep hook, `AC-AB-GP-01..07`), `design/ux/reviews/great-projects-ux-review-log.md` (`B1`, `B2`, `B3`, `B6`, `R2`, `R5`, `R6`, `R7`, `A3`)
**Requirement**: `TR-ui-001`, `TR-ui-002`, `TR-session-001`, `TR-l10n-001`, `TR-modifiers-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade and Frontend Rule`, `ADR-0010: String Externalization, Localization, and TextNorm`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: Implements the dedicated Great Project Card(s), inline Shared Construction Pool Pledge Stepper, Commission/Start Work inline chooser, and Active Signature Landmark Perk Banner inside `src/ui/windows/province_window.gd` (`P3 Works` above ordinary slots, Option A read-only `[Open Abode Monument ›]` when `holder_kind == "player"`), implements the `A1b` `Monument` tab, Phase-2 Own-Ground Monument panel, `Away` lock, Grade-Drop Parity banner, Move/Abandon multi-warning merge, and Layer-1 `Tụ Linh Trận` yearly upkeep cut inside `src/ui/windows/abode_screen.gd`, upgrades `GameWindow.lock_badge()` to themed bone-on-rosewood with zero raw OS emoji `🔒` (`UX B6`), enforces Cancel-first `Confirm in place` + `EscRouter` unwind, and captures dual-resolution screenshots (`1280×720` & `1920×1080`).
**ADR Version**: `ADR-0005`: `2026-11-29`; `ADR-0006`: `2026-11-29`; `ADR-0010`: `2026-11-29`; `ADR-0013`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: Enforce Godot 4.7.1 AccessKit `AccessibilityServer.LIVE_POLITE` / `LIVE_ASSERTIVE`, tri-state `== 1` OS queries, `DisplayServer.has_feature(DisplayServer.FEATURE_IME)` inside `InputGuards.is_text_input_active()` on pledge `SpinBox`es (`context_menu_enabled = false`), host-owned `Callable` `TooltipLayer.busy` (never assign a `bool`), and zero built-in `Control.tooltip_text`. Format all F1–F6 `Breakdown` tooltips strictly from `Breakdown.to_dict().steps` via `loc.fmt` (`ADR-0013`).

**Control Manifest Rules (this layer)**:
- Required: Enforce UX B1 canonical action signatures (`pledge_great_project(place_id, amount)`, 3-arg `start_great_project_work(place_id, work_mode, kind)`, `commission_own_great_project(project_kind)` exclusively on `AbodeScreen`, `toggle_great_project_access(place_id, enabled)`) dispatched strictly off-thread via `BackgroundCall`; enforce UX B2 Option A Single Authoritative Mutator (`ProvinceWindow` renders `holder_kind == "player"` read-only with `[Open Abode Monument ›]`, hiding `[Patron]`/`Patron in`/CP/St & mutating buttons; `AbodeScreen` owns all Phase-2 mutations & `Away` lock); enforce UX B6 themed `GameWindow.lock_badge()` (rosewood `#2A1A12` + brass `#C9A25A` + bone `#E8D9B5`, zero raw OS emoji `🔒`); enforce Cancel-first `Confirm in place` (initial focus strictly on `[● Cancel]`, zero timeout); enforce `EscRouter` 5-step (`ProvinceWindow`) and `4a`/`4b` (`AbodeScreen`) unwind; print zero-debt auto-pause disclosure inline beneath every continuous pass toggle (`UX R7`); follow Art Bible §7.11 type scale + `>= 4.5:1` contrast (`#6E4600` amber-on-parchment) + `>= 32×32` layout-px hit targets.
- Forbidden: Never render raw OS emoji `🔒` (U+1F512) inside built controls; never allow remote Phase-2 own-ground mutations from `ProvinceWindow`; never call `Breakdown.lines()`, `Breakdown.fmt()`, `WorldDB`, `FileAccess`, bare `tr()`, or `Control.tooltip_text` in `src/ui/`; never assign a `bool` to `TooltipLayer.busy`; never put initial keyboard/gamepad focus on `[Confirm]` instead of `[Cancel]`.
- Guardrail: Both `ProvinceWindow` and `AbodeScreen` open/build in `< 50 ms` headless on heaviest fixtures; live pledge stepper preview updates in `<= 16 ms` with zero `WorldDB` writes; zero horizontal scroll or text clipping at `1280×720` (compact), `1920×1080`, and `--locale=en_PSEUDO` (`+40%`).

---

## Acceptance Criteria

*From GDD `design/gdd/great-projects.md` (`AC-GP-24`, `25`) and UX specs `design/ux/province-panel.md` (`AC-PP-GP-01..08`) & `design/ux/abode-screen.md` (`AC-AB-GP-01..07`):*

- [x] **`ProvinceWindow` `P3 Works` Great Project Card(s), Dedicated Slot & Orthogonal States (`AC-GP-24`, `AC-PP-GP-01`, `02`, `05`)**: Renders Great Project card(s) strictly **above** ordinary building slots with `"Uses dedicated monument slot — does not count against building slots"` (omitted at `0 px` when `GameQuery.province_great_projects` returns `[]`); displays EN + Hán-Việt title, clickable Place link + `[⌖]` map-focus button, `Upkept`/`Permanent` pill, cinnabar `Patron` seal (sect-held Patrons only), `2–5` variable stage pips (`●`/`◈`/`◌`/`○`) + `+{R}` badge, orthogonal `standing_state` (`○ Unbuilt`, `✓ Intact`, `⚠ Unpaid (X/4)`, `✗ Damaged`) & `work_phase × work_mode` pills (preserving visible `pool_lt`/`seasons_left` when simultaneously `unpaid`), structured `Breakdown.to_dict().steps` `TooltipLayer` tooltips on every derived number, `ADR-0008` D7 upkeep priority & D4 1-season lag notes, and opens in `< 50 ms`.
- [x] **`ProvinceWindow` Inline Pledge Stepper, Commission Picker, Read-Only Own-Ground & `EscRouter` (`AC-GP-24`, `AC-PP-GP-03`, `04`)**: `[Pledge]` expands inline stepper with IME-safe `SpinBox` (`context_menu_enabled = false`, clamped to `[min(rem_lt, 100), min(rem_lt, player.linh_thach)]`, exact `rem_lt` when `0 < rem_lt < 100`), wrapping preset chips (`[Min]`, `[Patron]`, `[25%]`, `[50%]`, `[Finish Stage]`), live `<= 16 ms` preview (member `+0.5` CP vs `0 — non-member`, persisted `gp_st_raw_used / 10`, `"Grants Patron Status ✓"`), and Cancel-first `Confirm in place` firing `pledge_great_project(place_id, amount)` + `sfx_gp_pledge`; Elder+/unheld `[Commission]`/`[Start Work]` emits canonical 3-arg `start_great_project_work(place_id, work_mode, kind)`; when `holder_kind == "player"`, card renders strictly **read-only** hiding sect-patronage UI & mutating buttons and showing `[Open Abode Monument ›]` (`open_abode_monument_requested()`); `pending_blocker` disables mutations with themed `GameWindow.lock_badge()` (zero raw emoji `🔒`); `Esc` unwinds 5 steps (`SpinBox` blur → tooltip → armed confirm → collapsed drawer → close panel).
- [x] **`ProvinceWindow` `P3 Places` Active Signature Landmark Perk Banner & Access Gates (`AC-PP-GP-06`)**: Completed intact landmarks display their Active Signature Landmark Perk Banner (or passive `"Free for All"` pill) via `GameQuery.great_project_access(s, place_id)` across all 7 F5 access states, arming Cancel-first `Confirm in place` before enabling a paid (`fee > 0`) continuous pass (`toggle_great_project_access(place_id, enabled)`), always printing the inline zero-debt auto-pause disclosure beneath the toggle (plus amber `⚠` banner when `auto_paused == true`), and surfacing per-use perk `Breakdown` & fee previews inside Craft/Breakthrough actions.
- [x] **`AbodeScreen` `A1b` `Monument` Tab, Phase-2 Own-Ground Lifecycle, `Away`/Grade-Drop/Move Hooks & `Tụ Linh Trận` Cut (`AC-AB-GP-01..05`)**: Adds `[Monument]` to `A1b` section jump bar and `MONUMENT` panel in right column (stacking cleanly to 1 column at `<= 1500 px` compact): State 1A/1B Locked (residence note OR 2-row Grade/Density checklist + `[Raise Grade]` jump), State 2 Unlocked terrain-filtered `Inline chooser` (or empty-terrain note) emitting `commission_own_great_project(project_kind)` with Cancel-first confirm, State 3 Active card & clamped inline pledge stepper + canonical 3-arg `start_great_project_work(place_id, work_mode, record.kind)` + Earth-discounted F2 upkeep `Breakdown`, persistent amber Grade-Drop Parity banner (`stage >= 1` while Grade `< 4` or density `< 1.5`), themed `GameWindow.lock_badge()` (zero raw emoji `🔒`) under `Away` (`here == false`), `province_project_busy`, or `Look-only lock`, Move/Abandon multi-warning merge on `take_residence`/`claim_abode`, inline zero-debt auto-pause disclosure & `× 1/(1 + 0.20(1+R))` `Breakdown` on `Tụ Linh Trận` yearly upkeep in `Works`, inline `[Retry]` error banner on `{ok: false}` query failure, and `EscRouter` `4a`/`4b` unwind (`disarm confirm` before `collapse chooser`).
- [x] **Mid-Save Locale Hot-Switch (`en <-> vi` + `en_PSEUDO`), Frontend Gates & Dual-Resolution Screenshots (`AC-GP-25`, `AC-PP-GP-07`, `08`, `AC-AB-GP-06`, `07`)**: Both screens re-render 100% cleanly on mid-save locale switch with zero raw keys or `tr()` calls; `ui_frontend_rule_test.gd` and `ui_no_builtin_tooltips_test.gd` pass with `0` violations; retained windowed Vulkan screenshots at `1280×720` (compact) and `1920×1080` (including `en_PSEUDO` `+40%`) confirm zero horizontal scroll, zero clipping, `>= 4.5:1` text / `>= 3:1` control contrast, and themed `LockBadge` rendering.

---

## Implementation Notes

*Measured baseline files (`src/ui/windows/province_window.gd`: `1,000` nb / `209` br; `src/ui/windows/abode_screen.gd`: `875` nb / `154` br; `src/ui/windows/game_window.gd`: `404` nb / `58` br; `src/ui/greybox/map_screen.gd`: `8,801` nb / `1,453` br):*

- **Exact File Path (`abode_screen.gd`):** Note `AbodeScreen` lives at **`src/ui/windows/abode_screen.gd`** (not `src/ui/screens/`).
- **Themed `GameWindow.lock_badge()` (`game_window.gd:393`, `UX B6`):** Audit `GameWindow.lock_badge()` to guarantee zero raw OS emoji `🔒` (U+1F512) — render a carved rosewood (`#2A1A12`) pill with `#C9A25A` brass rim and `#E8D9B5` bone theme lock glyph / `loc.t("ui.common.locked")` text at `>= 16 px` icon / `>= 4.5:1` contrast, reusing it uniformly across `ProvinceWindow` and `AbodeScreen`.
- **`ProvinceWindow` Tracked Hygiene (`province-panel.md` OQ #2):** While editing `province_window.gd`, also ensure `[Fund]` ordinary building orders arm Cancel-first `Confirm in place`, all new Great Project labels/numbers use injected `loc.t()` / `loc.fmt.*`, and `scroll_to_works(focus_place_id)` focuses the target Great Project card heading when opened from a far-map emblem or Chronicle link.
- **Host Wiring in `map_screen.gd`:** Connect `ProvinceWindow`'s `open_abode_monument_requested()` to open `AbodeScreen` at `jump_to("monument")`, connect `great_project_camera_jump(place_id)` to pan `MapView` (`motion_fast` / `0 ms` RM), and ensure `action_requested` dispatches `pledge_great_project`, `start_great_project_work`, `commission_own_great_project`, and `toggle_great_project_access` through `TurnController` + `BackgroundCall` (triggering `sfx_gp_pledge` on confirmed pledge success).
- **Windowed Vulkan Run-and-Observe Procedure:** Batch all screenshot captures into a single `--shots` run (`ratings=off`) covering `1280×720` and `1920×1080` across `ProvinceWindow` (`P3 Works` expanded Pledge Stepper + Cancel-first confirm + `P3 Places` Active Perk Banner), `AbodeScreen` (`Monument` Locked / Unlocked / Active Funding + Grade-Drop Parity + `Tụ Linh Trận` `Breakdown`), and `--locale=en_PSEUDO`, then inspect every retained PNG before closing.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 005: Map canvas rendering (`MapView` Elements 36–37), Chronicle/Z1a alert banners, and `PlacesPanel` parity.
- Story 007: 400-season multi-seed `world_sim` balance & performance regression gate.

---

## Files

*Expected code, test, and visual evidence files:*

- `src/ui/windows/province_window.gd` (modify — `P3 Works` Great Project cards above ordinary slots, inline Pledge Stepper + presets + live preview + Cancel-first `Confirm in place`, Commission/Start Work `Inline chooser`, read-only `[Open Abode Monument ›]` when `holder_kind == "player"`, `P3 Places` Active Signature Landmark Perk Banner + continuous pass toggle, `EscRouter` 5-step unwind)
- `src/ui/windows/abode_screen.gd` (modify — `A1b` `[Monument]` section jump, Phase-2 `Monument` panel States 1–3, `Away` lock, Grade-Drop Parity banner, Move/Abandon multi-warning merge, `Tụ Linh Trận` yearly upkeep `Breakdown` & inline auto-pause toggle, `EscRouter` `4a`/`4b` unwind)
- `src/ui/windows/game_window.gd` (modify — ensure `lock_badge()` uses themed bone-on-rosewood with zero raw OS emoji `🔒`)
- `src/ui/greybox/map_screen.gd` (modify — wire `open_abode_monument_requested`, `great_project_camera_jump`, `action_requested` GP dispatch, and `sfx_gp_pledge`)
- `tests/integration/ui/ui_great_projects_windows_test.gd` (new — comprehensive GdUnit4 UI integration suite covering `AC-GP-24`, `AC-PP-GP-01..08`, `AC-AB-GP-01..07`)
- `production/qa/evidence/great-projects-province-1280x720.png` (new — retained windowed screenshot)
- `production/qa/evidence/great-projects-province-1920x1080.png` (new — retained windowed screenshot)
- `production/qa/evidence/great-projects-abode-1280x720.png` (new — retained windowed screenshot)
- `production/qa/evidence/great-projects-abode-1920x1080.png` (new — retained windowed screenshot)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: `ProvinceWindow` Great Project card anatomy, Pledge Stepper clamping, Cancel-first confirm & `EscRouter` (`AC-GP-24`, `AC-PP-GP-01..05`)
  - Setup: Open `ProvinceWindow` on `continent_id 39` (*Tử Điện Thành*), a `6/6`-slot province, a `0`-eligible province, a `holder_kind == "player"` Phase-2 monument (both at home and `Away`), an `"unpaid"` + `"funding"` fixture, and a `"damaged"` fixture.
  - Verify: Dedicated slot note renders above ordinary slots (`0 px` on non-eligible); Pledge Stepper clamps `[min(rem_lt, 100), min(rem_lt, player.linh_thach)]` and exact `50` when `rem_lt = 50`; member vs non-member CP preview accurate; `[● Cancel]` receives initial focus on armed confirm; `holder_kind == "player"` renders strictly read-only with `[Open Abode Monument ›]` (zero remote `Away` bypass); `start_great_project_work` emits canonical 3-arg `[place_id, work_mode, kind]`; `Esc` unwinds all 5 steps cleanly; opens `< 50 ms`.
  - Pass condition: All `AC-PP-GP-01..05` assertions pass with `0` built-in tooltips.
- **AC-2**: `ProvinceWindow` `P3 Places` Active Signature Landmark Perk Banner & all 7 F5 access states (`AC-PP-GP-06`)
  - Setup: Query completed intact landmarks across all 7 access statuses (`free_member`, `free_patron` at `O = 0`, `free_unheld`, `free_honored`, `outsider_fee` at `O = 2 St = 0` & `St = 50`, `refused_closed`, `refused_hostile` overriding Patron).
  - Verify: Exact pill and F5 `Breakdown` render without colour alone; paid toggle (`fee > 0`) arms Cancel-first `Confirm in place` before emitting `toggle_great_project_access(place_id, true)`; inline zero-debt auto-pause disclosure always visible (+ amber banner on `auto_paused`).
  - Pass condition: All 7 access states and toggle confirmations pass.
- **AC-3**: `AbodeScreen` Phase-2 `Monument` states, `Away` / Grade-Drop / Move hooks, `Tụ Linh Trận` cut & `EscRouter` `4a`/`4b` (`AC-AB-GP-01..05`)
  - Setup: Test Residence (Locked 1A), Grade-3 abode (Locked 1B + `[Raise Grade]` jump), Grade-4 `5/5`-slot abode on eligible peak (Unlocked 2 + `commission_own_great_project`) and non-eligible tile, Active Funding stepper, Grade-4 → Grade-3 Grade-Drop Parity, `Away` lock, `take_residence` Move multi-warning merge, `Tụ Linh Trận` yearly upkeep `×0.714` `Breakdown`, and `{ok: false}` `[Retry]` recovery.
  - Verify: Zero raw OS emoji `🔒` anywhere in built controls (`LockBadge` themed); `Esc` disarms `4a` confirm without collapsing `4b` chooser; builds `< 50 ms`.
  - Pass condition: All `AC-AB-GP-01..05` assertions pass.
- **AC-4**: Mid-save locale switch, `en_PSEUDO`, static frontend/tooltip gates & dual-resolution screenshots (`AC-GP-25`, `AC-PP-GP-07`, `08`, `AC-AB-GP-06`, `07`)
  - Setup: Hot-switch `en <-> vi`, run `ui_frontend_rule_test.gd` & `ui_no_builtin_tooltips_test.gd`, and capture windowed Vulkan PNGs at `1280×720` and `1920×1080` (plus `en_PSEUDO`).
  - Verify: Zero raw loc keys, zero `WorldDB`/`Control.tooltip_text`/`Breakdown.lines()` violations, zero horizontal scroll or clipping across all retained PNGs.
  - Pass condition: All automated suites and visual inspections pass with `0` orphans.

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- Automated GdUnit4 UI suite: `python -I tools/run-tests-balanced.py tests/integration/ui/ui_great_projects_windows_test.gd tests/unit/ui/ui_abode_screen_test.gd tests/integration/ui/ui_frontend_rule_test.gd tests/integration/ui/ui_no_builtin_tooltips_test.gd --jobs 4` — **PASS** (`19` cases across `4` units, `0` errors, `0` failures, `0` orphans, exit code `0`); compatibility check `tests/unit/ui/ui_window_host_test.gd tests/unit/ui/spirit_stone_format_test.gd` — **PASS** (`18` cases, `0` failures, `0` orphans)
- L10n CI gate: `python -I tools/l10n/run_l10n_ci.py --skip-godot` — **PASS** (`C_ui(vi/en)=1.0000/1.0000`, `violations=0`, exit code `0`)
- Retained windowed Vulkan screenshots (`Godot 4.7.1`, Forward+ `AMD Radeon RX 9070 XT`) visually inspected:
  - `production/qa/evidence/great-projects-province-1280x720.png`
  - `production/qa/evidence/great-projects-province-1920x1080.png`
  - `production/qa/evidence/great-projects-abode-1280x720.png`
  - `production/qa/evidence/great-projects-abode-1920x1080.png`
- `Run result: OBSERVED — ProvinceWindow P3 Works/Places (dedicated Great Project card, expanded Pledge Stepper, Cancel-first confirm, Active Landmark Perk Banner, themed LockBadge) and AbodeScreen Monument (Grade-Drop Parity, Unpaid 2/4, Earth-discounted upkeep, Tu Linh Tran ×0.714 cut + auto-pause disclosure, Away LockBadge) render cleanly at 1280×720 compact and 1920×1080 with zero horizontal scroll, zero clipping, >= 4.5:1 text contrast, and zero raw OS emoji 🔒 — production/qa/evidence/great-projects-{province,abode}-{1280x720,1920x1080}.png.`

**Status**: [x] Verified

---

## Dependencies

- Depends on: `production/epics/d1-great-projects/story-004-great-projects-gamequery-l10n-and-audio-cues.md`
- Unlocks: `production/epics/d1-great-projects/story-007-great-projects-e2e-balance-perf-and-regression-gate.md`
