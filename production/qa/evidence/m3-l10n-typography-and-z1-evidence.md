# M3 Localization Story 003 — Typography Fallbacks, Zero-Tofu Symbols & Compact Z1 Visual Evidence

> **Story**: `production/epics/m3-localization/story-003-typography-fallbacks-icon-replacement-and-font-check.md`
> **Date**: 2026-12-02
> **Engine**: Godot 4.7.1 (`4.7.1.stable.official.a13da4feb`, Vulkan Forward+)
> **Run result**: `OBSERVED — Zero tofu across CJK marks (落霞宗, 青雲峰, 金 木 水 火 土, 宗, 圖, 苗) and all UI geometric chrome marks (✓ ✗ ▸ ▾ ● ○ ◈ ✦ ↗ │ ❖); crisp true italics (literata_italic_vf.ttf); clean dark-tile tie medallions (assets/icons/ties/*.png) and zoom_fit icon; zero Cormorant Garamond diacritic clipping; worst-case VI compact graded "9,9Th" and "999C" fit cleanly beside ▲ inside the 112 px compact ResourceBox at both 1280×720 (100%) and 1920×1080 (150%).`

---

## 1. Bundled OFL Font Subsets & Budget Compliance

| Asset | Source & License | Codepoints | Size (Bytes) | Budget | Status |
|---|---|---:|---:|---:|---|
| `assets/fonts/cjk/noto_serif_cjk_subset.otf` | `NotoSerifCJKtc-Regular.otf` (`OFL.txt` shipped) | 1,606 (5,785 `name_han` + live CJK UI + ZH profiles + CJK punct + `↗ │ ρ`) | **1,444,288** (`1.377 MiB`) | `<= 4,194,304` (`4.0 MiB`) | PASS |
| `assets/fonts/symbols/noto_symbols2_subset.ttf` | `NotoSansSymbols2-Regular.ttf` (`OFL.txt` shipped) | 15 (`✓ ✗ ▸ ▾ ● ○ ◈ ✦ ❖ ▲ ▼ ▶ ◀ ◆ ◇`) | **7,764** (`7.58 KiB`) | `< 51,200` (`50 KiB`) | PASS |

- Reproducible build script: `tools/asset-pipeline/ui/build_font_subsets.py` (normalizes fallback `hhea`/`OS/2` vertical metrics to `920 / -240` UPM around measured glyph bounds `[-206, 880]` so attaching `[cjk_fallback, symbol_fallback]` to `FontVariation.fallbacks` introduces `0 px` line-height inflation on Literata and Cormorant Garamond).
- `RosewoodTheme.build()` binds `[cjk_fallback, symbol_fallback]` onto all 5 faces (`body`, `strong`, `italics`, `bold_italics`, `heading`), wires `literata_italic_vf.ttf` (`400` / `600`, `tnum=1`) onto `RichTextLabel` `italics_font` and `bold_italics_font` (plus `LinkStyle`), and applies Cormorant `spacing_top = 3` + explicit `line_spacing` overrides (`HeadingLabel = 2`, `WoodHeading = 2`, `TitleLabel = 3`, `Label = 0`, `RowLabel = -1`).

---

## 2. Headless `font_check.gd` Observations

Command:
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . -s res://tools/asset-pipeline/ui/font_check.gd
```

- `THEME_BUILD`: `errors=0`, `resource_box_width_compact=112`, `cjk_bytes=1444288`, `symbol_bytes=7764`
- `VI_LETTERS`: `146/146` (`missing=0`) on `literata_upright`, `literata_italic`, and `cormorant_heading`
- `TNUM`: `tnum_max_delta_px = 0.0000` (`<= 0.05 px`) across `body`, `strong`, `italics`, `bold_italics` at `16 px` (`10.0 px` all digits) and `32 px` (`19.0 px` all digits)
- `CJK_COVERAGE`: `name_han_entries=5785`, `distinct_cjk=1492`, `missing=0`
- `UI_COVERAGE`: `distinct_non_ascii=166` (all `src/ui/**/*.gd` + `ui_windows.json:tie_kinds`), `missing=0`
- `G_tofu`: **`0`**

| Face | Size (`px`) | `font_h` | `line_spacing` | `effective_line_height` | `H_diacritic_ratio` (`[1.35, 1.55]`) | `rendered_glyph_bbox_h` (`Ầ..Ự`) | `ascent` / `max_top` |
|---|---:|---:|---:|---:|---:|---:|---:|
| `body` | 14 | 22.0 | -1 | 21.0 | **1.5000** | 18.0 (`<= 21.0`) | 17.0 / 17.0 |
| `body` | 16 | 24.0 | 0 | 24.0 | **1.5000** | 21.0 (`<= 24.0`) | 19.0 / 20.0 |
| `body` | 22 | 33.0 | 0 | 33.0 | **1.5000** | 29.0 (`<= 33.0`) | 26.0 / 28.0 |
| `body` | 28 | 42.0 | 0 | 42.0 | **1.5000** | 36.0 (`<= 42.0`) | 33.0 / 35.0 |
| `italics` | 14 | 22.0 | -1 | 21.0 | **1.5000** | 18.0 (`<= 21.0`) | 17.0 / 17.0 |
| `italics` | 16 | 24.0 | 0 | 24.0 | **1.5000** | 21.0 (`<= 24.0`) | 19.0 / 19.0 |
| `italics` | 22 | 33.0 | 0 | 33.0 | **1.5000** | 29.0 (`<= 33.0`) | 26.0 / 28.0 |
| `italics` | 28 | 42.0 | 0 | 42.0 | **1.5000** | 36.0 (`<= 42.0`) | 33.0 / 35.0 |
| `heading` | 14 | 21.0 | 0 | 21.0 | **1.5000** | 18.0 (`<= 21.0`) | 16.0 / 16.0 |
| `heading` | 16 | 23.0 | 0 | 23.0 | **1.4375** | 18.0 (`<= 23.0`) | 18.0 / 16.0 |
| `heading` | 22 | 31.0 | 2 | 33.0 | **1.5000** | 26.0 (`<= 33.0`) | 24.0 / 22.0 |
| `heading` | 28 | 38.0 | 3 | 41.0 | **1.4643** | 31.0 (`<= 41.0`) | 29.0 / 27.0 |

---

## 3. Windowed Screenshot Inspection (`1280×720 @ 100%` & `1920×1080 @ 150%`)

| Screenshot | Resolution & Scale | Visual Inspection Findings |
|---|---|---|
| `production/qa/evidence/m3-l10n-typo-map-720p.png` | `1280×720` (`100%`) | `9,9Th ▲` fits cleanly in `112 px` compact `ResourceBox` with `>= 10 px` clear; alert row renders CJK `圖`, `苗` with zero tofu; locked tooltip renders `Lạc Hà Tông (落霞宗) · Ầ Ấ Ẩ Ẫ Ậ Ự`, bold-italic sect link, true italic `Thanh Vân Phong (青雲峰)`, `金 木 水 火 土 · 宗`, and `✓ ✗ ▸ ▾ ● ○ ◈ ✦ ↗ │ ❖` with `0` tofu; Z4 `zoom_fit.png` button crisp. |
| `production/qa/evidence/m3-l10n-typo-char-720p.png` | `1280×720` (`100%`) | `999C ▲` fits cleanly in `112 px` compact `ResourceBox`; `CharacterWindow` displays `木 Mộc`, `火 Hỏa`, `土 Thổ`, `金 Kim`, `水 Thủy` with crisp CJK serif marks; Cormorant `Character` heading unclipped. |
| `production/qa/evidence/m3-l10n-typo-rel-720p.png` | `1280×720` (`100%`) | `RelationshipsWindow` displays painted dark-tile brass medallions (`assets/icons/ties/ket_nghia.png`, `master.png`) inside tie pills with zero emoji/placeholder tofu; Cormorant `Relationships` heading unclipped. |
| `production/qa/evidence/m3-l10n-typo-map-1080p-150.png` | `1920×1080` (`150%`) | Crisp high-DPI scaling; `9,9Th ▲` inside `112 px` compact box, CJK glyphs, true italics, geometric marks, and `zoom_fit.png` all razor-sharp with zero clipping or tofu. |
| `production/qa/evidence/m3-l10n-typo-char-1080p-150.png` | `1920×1080` (`150%`) | `999C ▲` fits cleanly beside `▲`; `木 火 土 金 水` roots and Cormorant `Character` heading sharp and unclipped at `150%`. |
| `production/qa/evidence/m3-l10n-typo-rel-1080p-150.png` | `1920×1080` (`150%`) | Dark-tile tie medallions crisp at `150%`; zero raw placeholder glyphs or clipping. |

---

## 4. Automated Test Verification

- `python -I tools/run-tests-balanced.py --jobs 4 tests/unit/l10n/font_stack_and_symbols_test.gd tests/integration/ui/ui_no_builtin_tooltips_test.gd tests/integration/ui/ui_frontend_rule_test.gd tests/unit/ui/ui_character_window_test.gd`: **PASS (49 cases, 0 errors, 0 failures, 0 orphans, exit 0)**.
- Additional regression suites (`ui_relationships_window_test.gd`, `ui_text_panel_test.gd`, `spirit_stone_format_test.gd`, `ui_fight_log_test.gd`, `ui_talisman_touchpoints_test.gd`, `beasts_window_ui_test.gd`): **PASS (75 additional cases, 0 errors, 0 failures, 0 orphans)**.
