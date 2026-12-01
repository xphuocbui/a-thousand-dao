# Visual & Accessibility Evidence: `RefiningWindow` (Story `m1-ar-008`)

> **Story**: `production/epics/m1-artifact-refining/story-008-art-bible-visual-and-accessibility-polish.md`
> **GDD / UX Authority**: `design/gdd/artifact-refining.md` (`#16`, `AC-AR-19`), `design/ux/refining-window.md` (Sections 10, 12, 14), `design/art/art-bible.md` (§4, §7.5–7.7, §7.11–7.12, §7.15)
> **ADRs**: `ADR-0005` (`TooltipLayer`), `ADR-0010` (`AccessibilityServer` / tri-state `DisplayServer.accessibility_* == 1`)
> **Engine & Renderer**: Godot `4.7.1.stable.official.a13da4feb` · Vulkan `1.4.359` Forward+ (AMD Radeon RX 9070 XT) · Windowed `1920×1080`
> **Captured & Inspected**: `2026-12-01`

---

## 1. Retained Windowed Screenshots (8 / 8 Inspected & Passed)

Every screenshot below was rendered in windowed Vulkan Forward+ at `1920×1080` (`0` console errors, `0` warnings) and visually inspected pixel-by-pixel for clipping, overlap, contrast, typography floors (`>= 16 px` body, `>= 14 px` secondary, `>= 11 px` badge), and Art Bible compliance:

| # | Evidence Screenshot | Surface / State Verified | Visual Inspection Verdict |
|---|---|---|---|
| 1 | [refining-window-elements-0b0d10.png](refining-window-elements-0b0d10.png) | Art Bible palette (`#E3D4AE` parchment, `#2A1A12` rosewood, `#C9A25A` brass, `#84191B` / `#E8D9B5` commit button), `56 px` Z1 top bar, ALL 11 §7.5 element chips on `#0B0D10` backing + near-white `#F4F1E8` geometric emblem cores, ALL 6 §4 regular-weight rarity words, Grade Odds bar, F4 Affix Bias | **PASS** — all 11 chips crisp with distinct shapes & `#0B0D10` backing; zero banned pairs; zero clipping or horizontal scrollbars |
| 2 | [refining-window-colourblind-red-green.png](refining-window-colourblind-red-green.png) | `PlayerSettings.colourblind = "red_green"` across Tab 1, ALL 11 element chips (Okabe-Ito swap palette + distinct geometric icons + ink words), Grade Odds bar (`Hạ` swapped to sky-blue `#2B7BBA` / `#1B5A8C`), Focus `✓` (`#1B5A8C`), Success Chance bar, and F4 `↑↑` Affix Bias | **PASS** — zero red-green ambiguity between `Hỏa`/`Mộc`/`Thổ` or `Hạ`/`Cực`/`Thánh`; 100% shape/word/glyph redundancy |
| 3 | [refining-window-crit-normal.png](refining-window-crit-normal.png) | Normal Motion (`reduced_motion = false`) R6 Khí Vận Crit card mid-`120 ms` white-core brighten highlight + `180 ms` ease-out pulse (`<= 1` flash, `<= 3/s`), gilt `#5E4316` `KHÍ VẬN CRIT` seal on `#E3D4AE` parchment, `Khí Đạo Level Up` banner, `ItemCardView` header, `[Back to Workbench]` / `[Forge Again]` / `[Return to Map]` | **PASS** — visible warm highlight peak without strobe; crisp gilt seal (`6.24:1`); all buttons & text unclipped |
| 4 | [refining-window-crit-reduced-motion.png](refining-window-crit-reduced-motion.png) | Reduced Motion (`reduced_motion = true` / OS `accessibility_should_reduce_animation() == 1`) R6 Khí Vận Crit card: `0 ms` instant appear, static `1,000 ms` `4 px` gilt `#5E4316` rim shift + instant seal stamp (`modulate == (1,1,1,1)`, zero flash, zero tick) | **PASS** — unmistakable static `4 px` gilt rim shift with zero brightness flash; seal & card immediately legible |
| 5 | [refining-window-safe-fail.png](refining-window-safe-fail.png) | Tab 3 (`Tier Raise`) R6 `Safe Failure — Original Treasure Unharmed` result card: dark `SAFE FAILURE` pill, high-contrast `[Safe] Original Treasure Unharmed` banner (`6.66:1`), untouched `ItemCardView` (`NATAL · ACTIVE`, `BOUND`, `14 Natal seasons intact`), enabled `[Back to Workbench]`, disabled `[Forge Again]` with exact blocker | **PASS** — high contrast (`>= 6.6:1`); preservation guarantee unmistakable; zero layout overlap |
| 6 | [refining-window-cracked-billet.png](refining-window-cracked-billet.png) | Tab 1 R6 `Cracked Billet — Refining Failed` result card: dark `CRACKED BILLET` pill, high-contrast `[×] Cracked Billet` banner (`10.67:1` ink on `#E8D2AA`, cinnabar `2 px` border), burned fuel & partial `+70 XP` ledger, `[Back to Workbench]` / `[Forge Again]` / `[Return to Map]` | **PASS** — high contrast (`10.67:1`); material/fuel consumption and partial XP clearly communicated |
| 7 | [refining-window-natal-paused-badge.png](refining-window-natal-paused-badge.png) | Top-left *Bản Mệnh* `Paused` badge (`BM·P`, `#0B0D10` 85%, `1 px` `#1E2227` border, `#F4F1E8`, `11 px`) simultaneously verified in `InventoryWindow` (same `142×120` tile as top-right `[!]` unslotted badge + adjacent `×24` stack badge) and `RefiningWindow` Tab 4 (`96×96` Natal tile + `Paused — unslotted` + `Cap #3` active while Paused) | **PASS** — `35×19 px` (`24.6%` width, `3.9%` area `<= 30%`), `70.0 px` horizontal gap to `[!]`, zero overlap with `×24` or `[!]` |
| 8 | [refining-window-placeholder-art.png](refining-window-placeholder-art.png) | Missing icon fallback across R3 material rows (`44×44` `IconFrame`) and R6 `ItemCardView` header (`56×56` `ItemCardIconFrame`) rendering magenta `#FF00FF` & ink `#1A1018` diagonal-stripe `PlaceholderArt` | **PASS** — obvious placeholder stripes with identical tile geometry (`44×44` & `56×56`) and tooltip notice |

---

## 2. Measured WCAG 2.1 AA Contrast Audit

All contrast ratios below were computed directly from the active `RosewoodTheme` / `RefiningWindow` / `ItemCardView` sRGB colours using WCAG 2.1 relative luminance (`RosewoodTheme.contrast_ratio()`).

### 2.1 All 11 Art Bible §7.5 Element Hues on `#0B0D10` Backing (WCAG SC 1.4.11 `>= 3.0:1`, Spec Floor `>= 3.08:1`)

| Element | Shape Motif (Near-White `#F4F1E8` Core) | Standard Hex (§7.5) | Standard Ratio on `#0B0D10` | `colourblind: "red_green"` Hex | Colourblind Ratio on `#0B0D10` | Status |
|---|---|---|---|---|---|---|
| **Kim** (Metal) | Ingot | `#FFFFFF` | **19.46 : 1** | `#FFFFFF` | **19.46 : 1** | PASS |
| **Mộc** (Wood) | Leaf & stem | `#22B07A` | **7.00 : 1** | `#00B4D8` | **7.89 : 1** | PASS |
| **Thủy** (Water) | Teardrop | `#2A50E0` | **3.08 : 1** | `#3B6EF5` | **4.39 : 1** | PASS (`>= 3.08:1`) |
| **Hỏa** (Fire) | Twin-lick flame | `#FF7A1A` | **7.46 : 1** | `#FF8C00` | **8.34 : 1** | PASS |
| **Thổ** (Earth) | 3-peak mountain | `#B47A40` | **5.37 : 1** | `#D4A359` | **8.51 : 1** | PASS |
| **Băng** (Ice) | 6-point crystal | `#C8F8FF` | **16.98 : 1** | `#D6F8FF` | **17.35 : 1** | PASS |
| **Lôi** (Lightning) | Zig-zag bolt | `#B060FF` | **5.53 : 1** | `#F0E442` | **14.71 : 1** | PASS |
| **Phong** (Wind) | 3 wind curls | `#B5F5E0` | **15.85 : 1** | `#9AD0EC` | **11.68 : 1** | PASS |
| **Quang** (Light) | Sun + 4 rays | `#FFFBE0` | **18.65 : 1** | `#FFFBE0` | **18.65 : 1** | PASS |
| **Ám** (Darkness) | Crescent moon | `#8A3AB8` | **3.13 : 1** | `#9B59D0` | **4.39 : 1** | PASS (`>= 3.13:1`) |
| **Hỗn Độn** (Chaos) | Vortex spiral | `#C02CA8` | **3.86 : 1** | `#E056B8` | **5.74 : 1** | PASS |
| **Emblem Core** | `#F4F1E8` on `#0B0D10` | `#F4F1E8` | **17.23 : 1** | `#F4F1E8` | **17.23 : 1** | PASS |

**Banned Colour Pairs Confirmed Absent (Verified Failing Below Threshold & Strictly Forbidden in Code)**:
- Water `#2A50E0` on Rosewood `#2A1A12` (`2.65:1` < `3.0:1`) and Tile `#1B120C` (`2.92:1` < `3.0:1`) — **0 occurrences** (centralized `RosewoodTheme.make_element_chip` forces `#0B0D10`).
- Darkness `#8A3AB8` on Rosewood `#2A1A12` (`2.69:1` < `3.0:1`) and Tile `#1B120C` (`2.97:1` < `3.0:1`) — **0 occurrences**.
- Brass `#C9A25A` on Parchment `#E3D4AE` (`1.62:1`) — **0 occurrences** (gilt `#5E4316` used exclusively on parchment).
- Cinnabar `#84191B` on Rosewood `#2A1A12` (`1.70:1`) — **0 occurrences**.

### 2.2 UI Chrome, Typography, Rarity Words & Semantic Pairs (WCAG AA `>= 4.5:1` Text, `>= 3.0:1` Non-Text)

| UI Surface / Element | Foreground / Background | Measured Ratio | Required | Status |
|---|---|---|---|---|
| Primary body ink on parchment | `#2B2118` / `#E3D4AE` | **10.72 : 1** | `>= 4.5:1` | PASS |
| Primary body ink on worst parchment texture | `#2B2118` / `#D8C7A0` | **9.45 : 1** | `>= 4.5:1` | PASS |
| Bone text on rosewood | `#E8D9B5` / `#2A1A12` | **11.97 : 1** | `>= 4.5:1` | PASS |
| Bone text on worst wood highlight | `#E8D9B5` / `#40291B` | **9.69 : 1** | `>= 4.5:1` | PASS |
| Cinnabar Commit Button (`Ignite Furnace`, etc.) | `#E8D9B5` / `#84191B` | **7.03 : 1** | `>= 4.5:1` | PASS |
| Gilt Khí Vận Crit seal & headings on parchment | `#5E4316` / `#E3D4AE` | **6.24 : 1** | `>= 4.5:1` | PASS |
| Top-left *Bản Mệnh* micro-badge (`BM` / `BM·P`) | `#F4F1E8` / `#0B0D10` (85%) | **17.23 : 1** | `>= 4.5:1` | PASS |
| Disabled buttons & refusal labels | `#594A3C` / `#CFC09A` | **4.72 : 1** | `>= 4.5:1` | PASS |
| Safe Failure / Affix Bias (Standard) | `#14523B` / `#D1E0D4` | **6.66 : 1** | `>= 4.5:1` | PASS |
| Safe Failure / Affix Bias (`colourblind: red_green`) | `#1B5A8C` / `#D2E2EF` | **5.49 : 1** | `>= 4.5:1` | PASS |
| Refusal / Bad Delta (Standard) | `#84191B` / `#E8D2AA` | **6.66 : 1** | `>= 4.5:1` | PASS |
| Refusal / Bad Delta (`colourblind: red_green`) | `#8F3500` / `#E8D2AA` | **5.32 : 1** | `>= 4.5:1` | PASS |
| Cracked Billet outcome banner text | `#2B2118` / `#E8D2AA` | **10.67 : 1** | `>= 4.5:1` | PASS |
| Double Focus Ring (Outer Bone / Inner Ink) | `#E8D9B5` on wood / `#1C120C` on paper | **11.97 : 1 / 12.53 : 1** | `>= 3.0:1` | PASS |
| §4 Rarity Words on Parchment (Standard) | `Phàm` 10.72 · `Hạ` 6.22 · `Trung` 6.44 · `Thượng` 6.68 · `Cực` 6.24 · `Thánh` 7.35 | **6.22–10.72 : 1** | `>= 4.5:1` | PASS |
| §4 Rarity Words on Parchment (`red_green`) | `Phàm` 10.72 · `Hạ` 4.95 · `Trung` 6.90 · `Thượng` 6.08 · `Cực` 5.63 · `Thánh` 5.85 | **4.95–10.72 : 1** | `>= 4.5:1` | PASS |

*Audit finding resolved during implementation*: Initial colourblind bad-polarity ink (`#B34700`) measured `3.73:1` on `#E8D2AA` warn banner; darkened to `#8F3500` (`5.32:1` on `#E8D2AA`, `5.85:1` on `#E3D4AE`), achieving zero contrast violations.

### 2.3 Top-Left *Bản Mệnh* Badge Geometry & Collision Measurements

Measured directly from rendered `Rect2` bounds in `InventoryWindow` on a `Paused` unslotted Natal Treasure (`Mirror-Trace Flying Sword`, `slot: "unslotted"`, `natal_paused: true`):
- **Tile size**: `142.0 × 120.0 px`
- **`NatalBadgePlate` (`BM·P`, 11 px Literata, `1 px #1E2227` border, `#0B0D10` 85% bg, `#F4F1E8` fg)**: `35.0 × 19.0 px`
- **Tile coverage**: `24.6%` of tile width (`<= 30%` PASS), `3.9%` of tile area (`<= 30%` PASS)
- **Collision with top-right `[!]` `UnslottedPill`**: `overlaps_unslotted = false`, clear horizontal gap **`70.0 px`**
- **Collision with `×24` stack badge**: zero overlap (separate corners/tiles; `×N` top-right vs `BM`/`BM·P` top-left)

### 2.4 Godot 4.7 Non-Feathered 1 px Line Compensation & Typography Floors

- Widened `HSeparator.thickness` (`1 -> 2 px` in `RosewoodTheme`), `RefiningWindow` section dividers (`1 -> 2 px`), primary card/banner borders (`1 -> 2 px`), high-rarity icon rims (`rarity >= 4 -> 3 px`), and `ItemCardView` `SectionDivider` / `HeroStatsRule` (`1 -> 2 px`) and double-trim outer rims (`2 -> 3 px`). Preserved `1 px` `#1E2227` strictly on the Art Bible §7.6 micro-badge plate.
- Enforced `>= 11 px` text floor across `ItemCardView` compact details/pills (eliminated all `10 px` overrides) alongside `RefiningWindow`'s `16 px` body / `14 px` secondary / `11 px` badge floors.

---

## 3. Animation Timing, Reduced Motion & Frame-Time Telemetry

All `RefiningWindow` motion routes through `is_reduced_motion()` (`reduced_motion or DisplayServer.accessibility_should_reduce_animation() == 1`) and `motion_duration()`.

### 3.1 OS Tri-State Accessibility Query Verification (Godot 4.7.1 `ADR-0010` Probe #4)
- `accessibility_should_reduce_animation() == -1` (unsupported/headless) → `is_reduced_motion() == false` (strict `== 1`, never truthy!)
- `accessibility_should_reduce_animation() == 0` (OS off) → `is_reduced_motion() == false`
- `accessibility_should_reduce_animation() == 1` (OS on) → `is_reduced_motion() == true`

### 3.2 Transition Timing Table (`normal` vs. `reduced_motion`, Recorded from Live Windowed Run)

| Transition | Spec Target | Normal Applied (`ms`) | Reduced Motion Applied (`ms`) | Flash Rate (`<= 3/s`) | Status |
|---|---|---|---|---|---|
| Screen Enter (fade + `2 px` `offset_transform_position`) | `120 ms` / `0 ms` | `120 ms` | `0 ms` | `0.0 / s` | PASS |
| Screen Exit (fade out) | `80 ms` / `0 ms` | `80 ms` | `0 ms` | `0.0 / s` | PASS |
| Brass Hover Light (linear rim brighten) | `80 ms` / `0 ms` | `80 ms` | `0 ms` | `0.0 / s` | PASS |
| Confirm in Place Arm (fade + `2 px` settle) | `100 ms` / `0 ms` | `100 ms` | `0 ms` | `0.0 / s` | PASS |
| Grade Odds & `p_refine` Bar Update (ease-out) | `120 ms` / `0 ms` | `120 ms` | `0 ms` | `0.0 / s` | PASS |
| Post-Attempt Result Card Open (backdrop + card fade) | `120 ms` / `0 ms` | `120 ms` | `0 ms` | `0.0 / s` | PASS |
| Khí Vận Crit Highlight | `120 + 180 ms` (`300 ms`) / `1,000 ms` static gilt rim | `300 ms` (single non-looping pulse) | `1,000 ms` static `4 px` `#5E4316` rim (`0` flash) | `1.0 / s` (`0.0 / s` RM) | PASS |
| Refusal Note & Toast fades | `80 ms` in / `120 ms` out (`2 s`/`3 s` hold) | `80 ms` / `120 ms` | `0 ms` (hold preserved) | `0.0 / s` | PASS |

### 3.3 Main-Thread Frame Times (Windowed Vulkan Forward+, `<= 16.7 ms` Budget)

| Measurement Window | Samples | Mean (`ms`) | p95 (`ms`) | Max (`ms`) | Budget (`<= 16.7 ms`) |
|---|---|---|---|---|---|
| Normal workbench transitions (enter + stepper bar ease + hover + confirm) | 19 | `6.91 ms` | `7.22 ms` | `7.22 ms` | **PASS** |
| Khí Vận Crit highlight pulse (`normal`) | 7 | `4.40 ms` | `7.14 ms` | `7.14 ms` | **PASS** |
| Khí Vận Crit static gilt rim (`reduced_motion`) | 5 | `2.46 ms` | `7.10 ms` | `7.10 ms` | **PASS** |

*Zero shader stalls, zero per-frame texture allocations (all 11 procedural element emblems cached once per `(elem_id, colourblind)` in `RosewoodTheme`).*

---

## 4. Lead Sign-Off

- **Art Direction / Visual Polish Sign-Off (`art-director`)**: **APPROVED** — All 11 §7.5 element hues strictly sit on near-black `#0B0D10` backing with near-white `#F4F1E8` geometric emblem cores (`>= 3.08:1` standard, `>= 4.39:1` colourblind), zero banned colour pairs exist, Godot 4.7 non-feathered borders/dividers are cleanly compensated, `PlaceholderArt` preserves exact tile geometry, and *Bản Mệnh* `BM`/`BM·P` corner plates match Art Bible §7.6 with zero badge collisions.
- **UX & Accessibility Sign-Off (`ux-designer` / `accessibility-specialist`)**: **APPROVED** — WCAG 2.1 AA contrast passes across 100% of text (`>= 4.72:1`) and non-text (`>= 3.08:1`) pairs; `colourblind: "red_green"` mode preserves 100% legibility through shape, rarity word, directional glyph (`↑↑`/`▲`/`▼`), and Okabe-Ito swap palette redundancy; all Section 10 transitions honor Reduced Motion (`settings.reduced_motion` and strict OS `accessibility_should_reduce_animation() == 1`) with `<= 1` flash (`<= 3/s`) and `<= 7.22 ms` max frame times (`<= 16.7 ms` budget).
- **Date**: `2026-12-01`
