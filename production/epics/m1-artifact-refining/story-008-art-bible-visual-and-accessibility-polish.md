# Story 008: Art Bible Visual Polish, `#0B0D10` Element Chips, Colourblind & Reduced-Motion Verification

> **Epic**: Artifact Refining (Luyện Chế Pháp Bảo) (`m1-artifact-refining`)
> **Status**: Done
> **Layer**: Presentation
> **Type**: Visual/Feel
> **Estimate**: S
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/artifact-refining.md` (`#16`, Visual/Audio Requirements, `AC-AR-19`) · **UX Spec**: `design/ux/refining-window.md` (Approved 2026-11-30, Sections 10, 12, 14)
**Requirement**: `TR-ui-001`, `TR-ui-002`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0005: Tooltip Layer`, `ADR-0010: String Externalization, Localization, and TextNorm`
**ADR Decision Summary**: Visual presentation, contrast, colourblind palette swaps, and reduced-motion fallbacks honor the Art Bible (*Rosewood Campaign Table*) and Godot 4.7.1 `AccessibilityServer` / `DisplayServer.accessibility_should_reduce_animation() == 1` queries while maintaining `<= 16.7 ms` UI frames and zero built-in Godot tooltips.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: HIGH risk on Godot 4.7.1 (`ADR-0005`, `ADR-0010` Probe #4, Control Manifest Cross-Cutting Constraints): (1) `DisplayServer.accessibility_should_reduce_animation()` and `accessibility_should_increase_contrast()` return tri-state `int` (`-1` unsupported is truthy in GDScript) — MUST compare strictly against `== 1`; (2) Godot 4.7 `CanvasItem` lines draw without an antialiasing feather (appearing thinner than 4.6 — widen rarity rims and divider strokes accordingly); (3) use `Control.offset_transform_*` for container-safe visual hover/pulse effects.

**Control Manifest Rules (this layer)**:
- Required: Compare `DisplayServer.accessibility_should_reduce_animation()` and `accessibility_should_increase_contrast()` strictly against `== 1`; enforce Art Bible §4/§7.5/§7.6/§7.11/§7.12 contrast ratios (`>= 4.5:1` text, `>= 3.0:1` non-text including `>= 3.08:1` across all 11 §7.5 hues on `#0B0D10`); retain screenshots + lead sign-off in `production/qa/evidence/refining-window-visual-evidence.md`.
- Forbidden: Never place brass `#C9A25A` on parchment `#E3D4AE`, cinnabar `#84191B` on wood `#2A1A12`, or Water `#2A50E0` / Darkness `#8A3AB8` directly on `#2A1A12` rosewood or `#1B120C` tile ground without `#0B0D10` backing + near-white emblem core; never exceed `3 flashes/second` on crit animations.
- Guardrail: Khí Vận crit pulse and bar transitions stay within the `<= 16.7 ms` main-thread frame budget (`0` shader stalls, `0` per-frame texture allocations).

---

## Acceptance Criteria

*From `design/gdd/artifact-refining.md` (`AC-AR-19`, Visual/Audio Requirements) and `design/ux/refining-window.md` (Sections 10, 12, 14), scoped to this story:*

- [x] **AC-1 (Art Bible palette, `#0B0D10` backing for ALL 11 §7.5 hues, top-left *Bản Mệnh* badge, & `PlaceholderArt` — `AC-AR-19`)**: Retained screenshots and contrast verification logged in `production/qa/evidence/refining-window-visual-evidence.md` confirm: (a) `#E3D4AE` parchment insets inside `#2A1A12` rosewood / `#C9A25A` brass frames, Cormorant Garamond headings + Literata tabular numerals (`>= 16 px` body, `>= 14 px` secondary, `>= 11 px` badge floor), and `56/84 px` Z1 top bar; (b) canonical Art Bible §4 rarity rims and printed regular-weight rarity words (`Phàm` `#2B2118`, `Hạ` `#14523B`, `Trung` `#1F4580`, `Thượng` `#5E2A84`, `Cực` `#5E4316`, `Thánh` `#7A1030`), cinnabar `#84191B` / `#E8D9B5` commit buttons (`7.0:1`), and gilt `#5E4316` *Khí Vận* seal on `#E3D4AE` parchment (zero banned brass-on-parchment or cinnabar-on-wood pairs); (c) **ALL 11 §7.5 element hues** (`Kim`, `Hỏa`, `Mộc`, `Thủy`, `Thổ`, `Băng`, `Lôi`, `Phong`, `Quang`, `Ám`, `Hỗn Độn`) sit strictly inside near-black **`#0B0D10`** backing + near-white emblem core with `#2B2118` ink labels (`>= 3.08:1` WCAG SC 1.4.11, forbidding `#2A1A12`/`#1B120C` standalone backing for Water `#2A50E0` and Darkness `#8A3AB8`); (d) top-left *Bản Mệnh* badge (`#0B0D10` 85%, `1 px` `#1E2227` border, `#F4F1E8`, `<= 30%` tile, `>= 11 px`) shows `Active`/`Paused` cleanly across `RefiningWindow`, `CharacterWindow`, and `InventoryWindow` with zero collision against bottom-right `×N` or unslotted `⚠` glyphs; and (e) missing icons render magenta-and-ink `PlaceholderArt` with identical tile geometry.
- [x] **AC-2 (`colourblind: "red_green"` mode, Khí Vận crit motion vs. Reduced-Motion fallback, & lead sign-off — `AC-AR-19`)**: Retained screenshots, animation-timing logs, and lead sign-off in `production/qa/evidence/refining-window-visual-evidence.md` confirm: (a) under `colourblind: "red_green"` (`PlayerSettings`), all 11 element chips, grade odds bars, `↑↑`/`▲`/`▼` indicators, and lock/safe-failure/Natal status states preserve 100% legibility through distinct icon shapes, rarity words, directional glyphs, and swap palette colors; (b) in normal motion, Khí Vận crit plays a single non-looping `120 ms` white-core brighten + `180 ms` ease-out frame-highlight pulse (`<= 3 flashes/s`) and failed attempts render high-contrast (`>= 4.5:1`) Cracked Billet or `"Safe Failure — Original Treasure Unharmed"` result cards; (c) under Reduced Motion (`PlayerSettings.reduced_motion == true` OR `DisplayServer.accessibility_should_reduce_animation() == 1`), all `60–180 ms` fades/bar eases become instant (`0 ms`) and the Khí Vận crit flash switches to a static `1,000 ms` gilt rim shift + instant seal stamp (no flash, no number tick); and (d) frame time remains `<= 16.7 ms` throughout transitions.

---

## Implementation Notes

*Derived from `ADR-0005`, `ADR-0010`, `design/art/art-bible.md` §4/§7.5–7.7/§7.11–7.12/§7.15, and `design/ux/refining-window.md` Sections 10 & 12:*

- Centralize the 11 §7.5 element chip visual styles (near-black `#0B0D10` plate + near-white emblem core + distinct element icon glyph + `colourblind: "red_green"` palette swap) in `src/ui/theme/rosewood_theme.gd` (or a dedicated theme helper consumed by `refining_window.gd` and `item_card_view.gd`) so Water `#2A50E0` (`3.08:1`) and Darkness `#8A3AB8` (`3.13:1`) can never regress onto `#2A1A12` rosewood or `#1B120C` tile ground.
- Route all `RefiningWindow` transitions (`Screen Enter 120 ms`, `Exit 80 ms`, `Brass Hover 80 ms`, `Confirm in place 100 ms`, `Grade Odds bar 120 ms`, `Khí Vận Crit 120 ms + 180 ms` → `1,000 ms` static rim) through the central reduced-motion check (`settings.reduced_motion or DisplayServer.accessibility_should_reduce_animation() == 1`).
- Widen 1 px `CanvasItem` borders/dividers where needed to compensate for Godot 4.7's non-feathered line rendering (`Control Manifest` Cross-Cutting Constraints).
- Capture all required evidence PNGs and log contrast ratios + animation timing measurements + art/UX lead sign-off in `production/qa/evidence/refining-window-visual-evidence.md`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 007: Core `RefiningWindow` layout, 4-tab interaction logic, cross-window functional touchpoints, and `GameQuery`/`BackgroundCall` integration.
- M3 (`m3-audio-integration`): Furnace ignition, forge chime, crack, shield, and Natal resonance audio SFX.
- M3 (`m3-localization`): Full `vi.po` / `zh_CN.po` translations and `en_PSEUDO` pipeline wiring.

---

## Files

*The code, test, and evidence files created or modified by Story 008:*

- `src/ui/theme/rosewood_theme.gd` (centralized all 11 §7.5 `#0B0D10` element chips + cached procedural near-white-core geometric emblems + `colourblind: "red_green"` swap palette + §4 rarity/semantic helpers + WCAG `contrast_ratio()` + Godot 4.7 `HSeparator` width compensation)
- `src/ui/windows/refining_window.gd` (`colourblind: "red_green"` support across Tabs 1–4/R2/R4/R5/R6, centralized Section 10 transitions + Reduced Motion `0 ms` snap & `1,000 ms` static gilt crit rim + strict `== 1` OS probe, high-contrast Safe Failure / Cracked Billet R6 cards, Godot 4.7 non-feathered border/divider widening)
- `src/ui/windows/item_card_view.gd` (`>= 11 px` text floor enforcement, Godot 4.7 `2 px` dividers / `3 px` double-trim outer rim, Art Bible §7.6 `1 px #1E2227` `BM`/`BM·P` Natal tile badge `<= 30%`, colourblind-aware `build_compare`, `placeholder` meta on missing icons)
- `src/ui/placeholder_art.gd` (verified unchanged — renders identical-geometry magenta-and-ink diagonal stripes on missing icons)
- `tests/unit/ui/ui_refining_window_test.gd` (added Story 008 automated verification for all 11 §7.5 hues on `#0B0D10`, colourblind swap, OS tri-state `== 1` Reduced Motion, crit pulse vs static rim timings, Safe Failure / Cracked Billet banners, and Natal badge)
- `production/qa/evidence/refining-window-visual-evidence.md` (new — sampled WCAG AA contrast audit, animation timings, Vulkan Forward+ frame times, screenshot table, and art/UX lead sign-off)
- `production/qa/evidence/refining-window-elements-0b0d10.png` (new)
- `production/qa/evidence/refining-window-colourblind-red-green.png` (new)
- `production/qa/evidence/refining-window-crit-normal.png` (new)
- `production/qa/evidence/refining-window-crit-reduced-motion.png` (new)
- `production/qa/evidence/refining-window-safe-fail.png` (new)
- `production/qa/evidence/refining-window-cracked-billet.png` (new)
- `production/qa/evidence/refining-window-natal-paused-badge.png` (new)
- `production/qa/evidence/refining-window-placeholder-art.png` (new)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: Art Bible palette, `#0B0D10` backing across all 11 §7.5 hues, top-left *Bản Mệnh* badge, and `PlaceholderArt`
  - Setup: Open `RefiningWindow`, `InventoryWindow`, and `CharacterWindow` using a test fixture showcasing all 11 elements (5 base + 6 variant), all 5/6 rarities, a `Paused` unslotted Natal Treasure with `⚠`, a stacked material with `×N`, and a deliberately missing icon path
  - Verify: Capture retained PNGs and sample foreground/background hex pairs against WCAG AA (`>= 4.5:1` text, `>= 3.0:1` non-text), verifying `#0B0D10` backing on all 11 element chips (`Thủy >= 3.08:1`, `Ám >= 3.13:1`), gilt `#5E4316` seal on parchment, cinnabar `#84191B` / `#E8D9B5` commit button, top-left *Bản Mệnh* badge (`<= 30%`, zero overlap with `×N`/`⚠`), `16/14/≥11 px` text floors, and `PlaceholderArt` stripes on the missing icon
  - Pass condition: Zero contrast violations, zero banned colour pairs, zero badge collisions, and all screenshots documented in `production/qa/evidence/refining-window-visual-evidence.md`

- **AC-2**: `colourblind: "red_green"` mode, Khí Vận crit motion vs. Reduced-Motion fallback, and lead sign-off
  - Setup: Toggle `PlayerSettings.colourblind = "red_green"`, capture Tabs 1–4 + Grade Odds Bar + Affix Bias; then trigger a seeded Khí Vận crit, Safe Failure, and Cracked Billet under both `reduced_motion = false` and `reduced_motion = true` (plus OS `accessibility_should_reduce_animation() == 1` mock)
  - Verify: Inspect colourblind screenshots for shape/word/glyph redundancy; inspect animation timing logs confirming `120 ms` brighten + `180 ms` pulse (`<= 3 flashes/s`) in normal motion vs. `0 ms` instant fades/bars + `1,000 ms` static gilt rim shift in Reduced Motion; confirm frame times `<= 16.7 ms`
  - Pass condition: All screenshots, timing logs, and explicit lead sign-off are recorded in `production/qa/evidence/refining-window-visual-evidence.md`

---

## Test Evidence

**Story Type**: Visual/Feel
**Required evidence**:
- Visual/Feel: retained screenshots in `production/qa/evidence/` (`refining-window-elements-0b0d10.png`, `refining-window-colourblind-red-green.png`, `refining-window-crit-normal.png`, `refining-window-crit-reduced-motion.png`, `refining-window-safe-fail.png`, `refining-window-cracked-billet.png`, `refining-window-natal-paused-badge.png`, `refining-window-placeholder-art.png`) + sign-off in `production/qa/evidence/refining-window-visual-evidence.md`

**Status**: [x] Verified (2026-12-01)
- **Automated GdUnit4 UI Suite (Godot 4.7.1)**: `5/5` suites, `26/26` test cases passed, `0` errors, `0` failures, `0` orphans, exit code `0`:
  - `res://tests/unit/ui/ui_refining_window_test.gd`: `7/7` PASS (`REFINING_LATENCY open_ms=20.33 step_preview_ms=7.92`)
  - `res://tests/unit/ui/ui_rosewood_theme_test.gd`: `8/8` PASS
  - `res://tests/unit/ui/ui_item_card_test.gd`: `8/8` PASS
  - `res://tests/integration/ui/ui_frontend_rule_test.gd`: `2/2` PASS
  - `res://tests/integration/ui/ui_no_builtin_tooltips_test.gd`: `1/1` PASS
- **Windowed Run-and-Observe (Vulkan Forward+ `1920×1080`, `0` console errors)**: All 8 retained screenshots captured, visually inspected, and signed off in `production/qa/evidence/refining-window-visual-evidence.md`.
- **Contrast & Timing Highlights**: All 11 §7.5 hues on `#0B0D10` pass `>= 3.08:1` (`Thủy` `3.08:1`, `Ám` `3.13:1`, `Hỗn Độn` `3.86:1`, remaining 8 `5.37–19.46:1`; colourblind swap `4.39–19.46:1`); all UI text/chrome pairs `>= 4.72:1` (cinnabar button `7.03:1`, gilt seal `6.24:1`, ink on parchment `10.72:1`); Natal `BM·P` badge `35×19 px` (`24.6%` width, `3.9%` area, `70.0 px` clear gap to `[!]`); normal crit `120+180 ms` (`<= 1` flash) vs Reduced Motion `0 ms` instant fades/bars + `1,000 ms` static gilt rim; frame times `2.46–6.91 ms` avg, `<= 7.22 ms` max (`<= 16.7 ms` budget).
- **Run result**: `OBSERVED` — All 8 retained `1920×1080` Vulkan Forward+ screenshots pass Art Bible §4/§7.5/§7.6/§7.7/§7.11/§7.15, WCAG 2.1 AA, `colourblind: "red_green"`, and Reduced Motion inspection (`production/qa/evidence/refining-window-visual-evidence.md`).

---

## Dependencies

- Depends on: `production/epics/m1-artifact-refining/story-007-refining-window-and-cross-window-ui.md`
- Unlocks: None
