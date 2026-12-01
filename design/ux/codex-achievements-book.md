# UX Spec: Codex Achievements Book (Thiên Thư · 11th Scroll), HUD Unlock Toasts & Startup Quarantine Banner

> **Status**: **Implemented & Visually Verified** (M2 Achievements Story 005 — closes `#32` Achievements 5/5)
> **Author**: ux-designer / ui-programmer
> **Last Updated**: 2026-12-01
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial (`design/ux/hud.md` Platform Adaptation)
> **Accessibility Tier**: Standard (+ Reduced Motion, AccessKit live regions, Vietnamese IME guard)
> **Related ADRs**: `ADR-0005` (`TooltipLayer`, `EscRouter`), `ADR-0006` (read-only `GameQuery` facade & `BackgroundCall` action payloads), `ADR-0010` (`TextNorm.fold()`, `FEATURE_IME`, AccessKit `AccessibilityServer.AccessibilityLiveMode`, zero uncovered tofu), `ADR-0011` (`<dst>.swap` atomic profile stores & `<dst>.corrupt.<ts>.bak` quarantine notice)
> **Sources**: `design/gdd/achievements.md` (Rule 10, `AC-AC-20`, `AC-B01`, `AC-SL-25b`), `design/ux/hud.md` (`:263`, `:731`, `:747`), `design/ux/wiki.md`, `design/art-bible.md` (§4 contrast, §7.5 `#0B0D10` dark tile backing)

---

## 1. Purpose & Player Need

"Which cross-life cultivation feats have I earned, why is a prestige or Tribulation badge eligible or blocked in my current life, and how do I notice an unlock without interrupting combat or losing notifications?"

Achievements (*Thành Tựu*, `#32`) are **strictly commemorative and badge-only** — awarding zero combat stats, zero starting items, zero Đạo Đồ points, and zero Karma (`counts_for_karma: false`). They surface through three coordinated Presentation surfaces driven solely from `GameQuery.codex_view(s)` / `GameQuery.achievements_view(s)` and `ADR-0006` `BackgroundCall` `newly_earned_achievements` payloads:

1. **Synthetic 11th Scroll inside `CodexWindow` (`X`)**: *Achievements (Thành Tựu)* appended by `GameQuery.codex_view(s)` without touching `meta_codex.json` or `CodexStore`.
2. **Bottom-Centre HUD `ToastStack` (above Z4) + Season Summary `"This season"` Echo**: Immediate unobtrusive feedback on unlock with fight/tribulation/menu deferral and full season recap when `> 3` badges pop simultaneously or during multi-season seclusion.
3. **Startup Quarantine Notice Banner (`ProfileNoticeAlert`)**: Persistent, non-auto-dismissing startup alert drained once from `_codex_store.take_notice()` and `_achievement_store.take_notice()` before the first worker job (`AC-SL-25b`).

---

## 2. CodexWindow Synthetic 11th Scroll (`src/ui/windows/codex_window.gd`)

### Entry, Navigation & Isolation
- Opened via `X`, the Z2 Codex button, or `CodexWindow.select_book("achievements")`.
- Left nav rail (`>= 1500 px`, `270 px` width) heading updates to **Thiên Thư · Eleven Scrolls (Thập Nhất Quyển)**; at `< 1500 px` (`1280×720` compact layout), the side pane collapses and all 11 books render as a wrapping compact tab strip (`CompactBookTabs`) in the sticky header.
- The 11th `"achievements"` rail button formats `earned / total` (e.g. `Achievements (Thành Tựu)  [7/40]`, compact `Achievements (7/40)`), never `seen / known`.
- Zero mutations to `CodexStore`, `AchievementStore`, or `GameSession`; all data flows strictly from `view["achievements"]`.

### Layout Zones (Desktop `1920×1080` & Compact `1280×720`)

```text
+-----------------------------------------------------------------------------+
| < >  Codex (Thiên Thư): Achievements (Thành Tựu)                        [x] | W1 Frame
| Codex (Thiên Thư) · 38 knowledge entries · 2 lives · 7/40 achievements      | W2 Sticky Header
| [Search this book…  (Ctrl+F)]                                   (n matches) |    (Compact: 11-tab HFlow)
|---------------------------+-------------------------------------------------|
| THIÊN THƯ · ELEVEN SCROLLS| .-- ACHIEVEMENTS (THÀNH TỰU) -----------------. | W3b Right Body
|   Recipes         [4/6]   | | 7 / 40 earned · 17.5%  [======------------] | |  Completion + brass gauge
|   Variant Roots   [1/3]   | | Strictly commemorative · zero stats / Karma | |
|   ...                     | '-- ACTIVE LIFE ELIGIBILITY ------------------' |  Status pills + warnings
| ▸ Achievements    [7/40]  | | [Fated] [One Life Reloaded] [Tribulation OFF]| |  Text + colour (never
|                           | | • One Life reloaded: [One Life] blocked     | |  colour alone)
|                           | '-- REALMS & ROOTS (3 / 11) ------------------' |  6 Category Insets
|                           | | [TILE] Trúc Cơ Thành Công        [Earned]   | |  Full ink (alpha 1.0)
|                           | |        Earned by Lâm · Year 1218 · Age 34   | |
|                           | |   ·    Ngũ Phẩm Hóa Thần         [Locked]   | |  Faint ink (alpha 0.65)
|                           | |        [1] [2] [3] [4] [5]  2 / 5 tiers     | |  5 visual tier pips
+---------------------------+-------------------------------------------------+
| Thiên Thư · Profile memory shared across playthroughs (badge/knowledge only)| Pinned Footer
+-----------------------------------------------------------------------------+
```

### Component & Visual Rules
- **Profile Completion Header (`AchievementsHeader`)**: Displays `X / 40 earned · Y%` (integer `%` when whole, one decimal otherwise), an `Illustrated.gauge()` brass bar, and the strictly badge-only note. Tooltip registered via `TooltipLayer.set_tip()`.
- **Active-Life Eligibility Banner (`AchievementsEligibilityBanner`)**: Focusable inset displaying explicit status pills and wrapped warning lines for every active restriction:
  - Birth mode: Fated (*Thiên Định*) vs. Self-made (*Tự Định* — disabled) vs. No active life.
  - Cheat taint: `cheated == true` (`debug` / `buildgen` / `--set` overrides — all achievements disabled).
  - Playthrough mode: One Life intact vs. `death_reloaded` (`[One Life]` blocked) vs. Continue mode (`[One Life]` unavailable).
  - Tribulation gate: `tribulation_enabled == false` (`[Tribulation]` and `one_life_hoa_than` blocked).
- **Six Category Sections (`AchCategory_<id>`)**: `realms_roots`, `crafts_abode`, `combat_rankings`, `world_ties`, `dao_do_builds`, `one_life_prestige`, each rendered via `GameWindow.section_in()` with `Name (earned / total)`.
- **Badge Rows (`Achievement_<id>`)**:
  - **Earned (full ink, `modulate.a = 1.0`)**: Parchment card with antique-brass border (`2 px`), **`20×20` dark-tile badge icon** (`#0B0D10` tile backing + `#C9A25A` rim) rendering `res://assets/icons/ui/achievement_earned.png` if present else `PlaceholderArt.texture()` stripes (**zero literal `★` glyphs or OS emoji**), badge title, condition description, `[One Life]` / `[Tribulation]` ribbons where flagged, and `Earned by <life> · Year <year> · Age <age>`.
  - **Locked (faint ink, `modulate.a = 0.65`)**: Recessed parchment tile with dim brass border (`1 px`), middle-dot `·` marker, badge title, condition description, `[One Life]` / `[Tribulation]` ribbons (tinted cinnabar when currently blocked by eligibility), and for `ngu_can_hoa_than` **5 visual tier pips (`1..5`)** with filled/hollow state plus `X / 5 tiers` readout.
- **Tooltips & Search**:
  - 100% of tooltips registered via `TooltipLayer.set_tip()` (zero built-in Godot tooltips; enforced by `ui_no_builtin_tooltips_test.gd`).
  - `Ctrl+F` focuses the search box; filtering runs through Foundation `TextNorm.fold()` across badge names, descriptions, categories, earned life names, and gate tags (e.g. `"truc co"` matches `"Trúc Cơ Thành Công"`). Non-matches dim in place (`base_alpha * 0.35`); match count updates via `AccessibilityServer.LIVE_POLITE`.
  - Vietnamese IME composition is guarded with `DisplayServer.has_feature(DisplayServer.FEATURE_IME)` + `DisplayServer.ime_get_text() != ""` so single-key hotkeys and section jumps never fire mid-composition.

---

## 3. Bottom-Centre HUD `ToastStack` & Season Summary Echo (`src/ui/hud/toast_stack.gd`)

Per `design/ux/hud.md` (`:263`, `:731`, `:747`):
- **Placement & Pass-Through**: Anchored bottom-centre above Z4 (and above the Z4 map-mode legend micro-pill when visible), clamped clear of Z3 (left) and Z5 (right) at both `1280×720` and `1920×1080`. Container and cards set `mouse_filter = Control.MOUSE_FILTER_IGNORE` so map clicks pass through unobstructed.
- **Stacking & Timing**:
  - `MAX_TOASTS = 3`, newest on top (`index 0`); a 4th incoming toast immediately evicts the oldest (`pop_back()`).
  - `TOAST_SECONDS = 3.0` s auto-fade (`0.18 s` fade-in, `0.25 s` fade-out).
  - Reduced Motion: compares `DisplayServer.accessibility_should_reduce_animation() == 1` (strictly `== 1`, never truthiness) OR player Reduced Motion setting -> instant appear and instant cut on expiry (no alpha ramp).
  - Deterministic `tick(dt: float)` drives lifecycle in both `_process(delta)` and headless unit tests without wall-clock sleeps.
- **Visual & Accessibility**:
  - Carved dark rosewood card (`#22150E`, `96%` opacity) with `2 px` antique-brass border (`#C9A25A`), `24×24` `#0B0D10` dark-tile badge icon (`assets/icons/ui/achievement_earned.png` or `PlaceholderArt.texture()`, **zero literal `★`**), gilt eyebrow (`Achievement Earned`), high-contrast bone badge title (`#F4EAD0`), and 1-2 line parchment description (`#D8C6A0`).
  - Message labels announce via `AccessibilityServer.LIVE_POLITE`.
- **Fight / Tribulation / Menu Deferral (`hud.md:747`)**:
  - Stored as structured `{key, params, badge}` records (`key: "toast.achievement.unlocked"`) ready for M3 `Loc` live re-rendering.
  - `set_deferred_mode(true)` holds incoming toasts in a FIFO queue while `FightScreen`, `TribulationScreen`, or `GameMenu` is visible, and flushes them in order when closed.
- **Season Summary `"This season"` Echo (`hud.md:733`)**:
  - `MapScreen` retires main-thread `_check_achievements()` polling and consumes `out.get("newly_earned_achievements", [])` exclusively from `BackgroundCall` action and lifecycle payloads (injecting `_achievement_store` into every `GameSession.new(gd, llm, null, _codex_store, _achievement_store)`).
  - Every newly earned badge in the turn is appended to the Season Summary `"This season"` list so unlocks are never lost when `> 3` pop at once or during multi-season seclusion.

---

## 4. Startup Quarantine Notice Banner (`ProfileNoticeAlert`, `AC-SL-25b`)

- `MapScreen._drain_profile_notices()` drains both `_codex_store.take_notice()` and `_achievement_store.take_notice()` once at startup **strictly before** starting the initial `BackgroundCall` worker job.
- Non-empty notices open `ProfileNoticeAlert`: a high-contrast dark rosewood & brass top-centre banner (`z_index = 60`) displaying the full quarantine message and backup path.
- **Never auto-dismisses**: remains visible until the player clicks `Dismiss` (`DismissProfileNotice`) or presses `Esc` (routed through `EscRouter.pick()` as a modal unwind).
- Announces immediately via `AccessibilityServer.LIVE_ASSERTIVE` on `ProfileNoticeBody`.

---

## 5. M3 Localization Readiness & Visual QA Gates

- All new UI labels, eligibility warnings, toast titles, and quarantine headings are grouped in semantic key constant tables (`UI_STRINGS`) with structured `{key, params}` payloads so M3 (`m3-localization`) swaps in `Loc.t()` / Tier-2 `meta_achievements` overlays without changing layout code.
- **Retained Dual-Resolution Visual Verification (`production/qa/evidence/`)**:
  - `achievements-codex-tab-1280x720.png` & `achievements-codex-tab-1920x1080.png`
  - `achievements-hud-toast-1280x720.png` & `achievements-hud-toast-1920x1080.png`
  - `achievements-quarantine-banner.png`
  - Checked for: zero literal `★` tofu, zero text clipping, zero overlap, zero horizontal scrollbars, and clear icon / `PlaceholderArt` rendering at both `1280×720` (`100%`) and `1920×1080` (`100%`).
