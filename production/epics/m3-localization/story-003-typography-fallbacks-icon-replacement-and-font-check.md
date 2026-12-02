# Story 003: Typography Fallbacks, Zero-Tofu Icon Replacement, Compact Z1 Sync & `font_check.gd`

> **Epic**: Localization & Hán-Việt Glossary (Bản Địa Hóa & Từ Điển Hán-Việt) (`m3-localization`)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: M
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/localization.md` (`#34`, Phases L1–L2 — Rules 2, 11, 12; Formulas F3, F6; `AC-L10N-02`, `AC-L10N-03`, `AC-L10N-09`, `AC-L10N-18`; `L10N-B03`, `L10N-B04`, `L10N-B09`)
**Requirement**: `TR-l10n-001`, `TR-ui-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0010: String Externalization, Localization, and TextNorm`, `ADR-0005: Tooltip Layer`
**ADR Decision Summary**: Bundles an OFL CJK serif subset (`<= 4.0 MB`) and optional `< 50 KB` OFL geometric symbol fallback into `RosewoodTheme`'s `FontVariation.fallbacks`, wires `literata_italic_vf.ttf` (`italics_font`/`bold_italics_font`) and a Cormorant Garamond heading `line_spacing` override (`1.35 <= H_diacritic_ratio <= 1.55`), replaces uncovered `ui_windows.json:tie_kinds` and `24` `src/ui/` symbols/emojis with dark-tile icon textures or covered glyphs (`G_tofu == 0`), syncs `ui_hud.json:resource_box_width_compact` (`100 → 112`), and extends `font_check.gd`.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: HIGH risk on Godot 4.7.1 (`ADR-0010`, `VERSION.md`, `control-manifest.md`): (1) `FontVariation.fallbacks` accepts `Array[Font]` and inherits cleanly onto `RichTextLabel` `italics_font`/`bold_italics_font` when attached to each `FontVariation`; (2) `cormorant_garamond_vf.ttf` has native `hhea = 1.211×` (`winAsc + winDesc = 1.380×`), so Cormorant headings (`HeadingLabel`, `TitleLabel`, `WoodHeading`) require an explicit `line_spacing` override to satisfy the two-sided `[1.35×, 1.55×]` diacritic floor without clipping stacked Vietnamese uppercase (`Ậ Ặ Ể Ỗ Ợ Ử`), while `literata_vf.ttf`/`literata_italic_vf.ttf` sit at native `1.485×` (`<= 1.55×`); (3) `[preset.1]` `include_filter` already carries `*.otf, *.ttf, *.png, *.webp` so bundled fonts and dark-tile icons package cleanly into `.pck`; (4) verify visually via run-and-observe screenshots at `1280×720` (`100%`) and `1920×1080` (`150%`).

**Control Manifest Rules (this layer)**:
- Required: Wire `literata_italic_vf.ttf`, bundled OFL CJK serif subset (`<= 4.0 MB`), and optional symbol fallback (`< 50 KB`) into `RosewoodTheme.build()` `FontVariation.fallbacks` and `RichTextLabel` italic/bold-italic fonts; enforce `1.35 <= effective_line_height / px <= 1.55` and `rendered_glyph_bbox_h <= effective_line_height` for double-diacritic Vietnamese uppercase; keep `font_check.gd` observations-only (never verdicts inside helper scripts).
- Forbidden: Never leave uncovered OS-dependent emojis or status pictograms (`🔒 🔓 🚫 💰 📍 ❗ ⚠ ⚔ ⧖ ☯ ★` + `U+FE0F`) or raw placeholder `tie_kinds` characters (`家 ✎ 🍶 ⚭ 🚶 ☺ ⚔ ✋ ☁ 🗡`) in shipped UI; never ship a CJK font subset exceeding `4.0 MB` or symbol subset `>= 50 KB`; never use built-in Godot tooltip APIs when replacing iconized buttons/labels.
- Guardrail: CJK serif subset `<= 4.0 MB`; geometric symbol subset `< 50 KB`; compact Z1 `ResourceBox` text budget strictly `52 px` (`112 - 60 px` chrome) holding worst-case VI `"9,9Th"`/`"999C"` (`<= 42 px`) and EN `"9.9H"`/`"999S"` (`<= 36 px`) with `>= 10 px` clear.

---

## Acceptance Criteria

*From GDD `design/gdd/localization.md` (Rules 2, 11, 12; Formulas F3, F6; `AC-L10N-02`, `AC-L10N-03`, `AC-L10N-09`, `AC-L10N-18`), scoped to this story:*

- [x] **AC-1 (Bundled OFL CJK serif subset `<= 4.0 MB`, `literata_italic_vf.ttf` wiring & Cormorant `line_spacing` override — `AC-L10N-02`)**: Bundle an OFL-licensed CJK serif subset (`assets/fonts/cjk/noto_serif_cjk_subset.otf` or `.ttf`, strictly `<= 4.0 MB`, with OFL license file and deterministic subset build manifest/script covering live UI marks `宗 金 木 水 火 土`, all `5,785` non-empty `name_han` codepoints across `assets/data/*.json`, and CJK punctuation); update `assets/data/ui_hud.json:theme.fonts` and `src/ui/theme/rosewood_theme.gd` (`RosewoodTheme.build()`) to load `body_italic` (`literata_italic_vf.ttf`), `cjk_fallback`, and optional `symbol_fallback`, attach `[cjk_fallback, symbol_fallback]` to `FontVariation.fallbacks` across `body`, `strong`, `italics`, `bold_italics`, and `heading`, wire `RichTextLabel` `italics_font` (`400`, `tnum`) and `bold_italics_font` (`600`, `tnum`), and add an explicit Cormorant Garamond heading `line_spacing` override on `HeadingLabel`/`TitleLabel`/`WoodHeading` so all faces satisfy `rendered_glyph_bbox_h <= effective_line_height` and `1.35 <= H_diacritic_ratio <= 1.55`.
- [x] **AC-2 (Retire uncovered `ui_windows.json:tie_kinds` & `24` `src/ui/` non-CJK symbols/emojis — `AC-L10N-03`, `L10N-B04`)**: Replace all `10` uncovered Unicode/emoji placeholders in `assets/data/ui_windows.json:tie_kinds` (`家 ✎ 🍶 ⚭ 🚶 ☺ ⚔ ✋ ☁ 🗡`) and all `11` OS-dependent `src/ui/` emojis/status pictograms (`🔒 🔓 🚫 💰 📍 ❗ ⚠ ⚔ ⧖ ☯ ★` + `U+FE0F`, including M2 `achievements.md` earned badges and unlock toasts) with painted/composited dark-tile icon textures (`assets/icons/ties/<kind>.png`, dark-tile status icons) or verified covered glyphs; replace the `12` UI geometric chrome marks (`✓ ✗ ▸ ▾ ● ○ ◈ ✦ ↗ │ ❖ ⤢`) with icon/StyleBox assets or bundle an OFL `< 50 KB` geometric symbol fallback (`assets/fonts/symbols/noto_symbols2_subset.ttf`, with OFL license) appended after `cjk_fallback` in `RosewoodTheme` so `G_tofu == 0` across 100% of `src/ui/` string literals.
- [x] **AC-3 (Extended `font_check.gd` headless probe & `ui_hud.json` `100 → 112` compact sync — `AC-L10N-02`, `AC-L10N-09`)**: Sync `assets/data/ui_hud.json` `resource_box_width_compact` from `100` to `112` (matching `hud.md:277, 915`, yielding exact `52 px` text budget for worst-case VI `"9,9Th"`/`"999C"` and EN `"9.9H"`/`"999S"` with `▲` visible); extend `tools/asset-pipeline/ui/font_check.gd` (retaining its observations-only helper contract) to report: (a) `146/146` Vietnamese letters across Literata upright, Literata italic, and Cormorant Garamond; (b) every distinct `name_han` codepoint in `assets/data/*.json`, live CJK UI marks, and every non-ASCII codepoint in `src/ui/`, `.po`, and `assets/data/l10n/` against the composite theme font stack (`G_tofu == 0`); (c) `tnum` `0–9` width equality (`±0.05 px` at `16 px` and `32 px`); and (d) stacked double-diacritic uppercase (`Ầ..Ự`) bounding-box height and `H_diacritic_ratio` at `14/16/22/28 px`.
- [x] **AC-4 (Run-and-observe zero-tofu, italic & compact Z1 visual evidence — `AC-L10N-18`)**: Launch the game UI and retain verified screenshots in `production/qa/evidence/` for `MapScreen`, `CharacterWindow`, and `RelationshipsWindow` at `1280×720` (`100%` scale) and `1920×1080` (`150%` scale) confirming `0` tofu on `宗`, `金 木 水 火 土`, `name_han` headers, and UI chrome, crisp `literata_italic_vf.ttf` italics in tooltips/place names, clean `tie_kinds` icons in `RelationshipsWindow`, zero ascender clipping on Cormorant Garamond headings, and worst-case Z1 Compact Graded `"9,9Th"`/`"999C"` fitting cleanly inside the `112 px` compact `ResourceBox` with `▲` visible.

---

## Implementation Notes

*Derived from `ADR-0010` Decision 2 and `design/gdd/localization.md` Rule 2, Rule 12, Formula F3, & Formula F6:*

- **Subset font generation:** Use `fonttools` (`pyftsubset`) or equivalent repeatable script under `tools/asset-pipeline/ui/` to subset OFL Noto Serif CJK / Source Han Serif strictly to the union of live UI CJK marks (`宗 金 木 水 火 土 冰 雷 風 光 暗 混`), all `5,785` non-empty `name_han` characters in `assets/data/*.json`, ZH locale profile characters (`万 萬 亿 億 下 中 上 极 極 春 夏 秋 冬 第 名`), and common CJK punctuation (`、 。 ， ： ； ！ ？ （ ） 「 」 《 》 · —`). Assert resulting file size `<= 4,194,304` bytes (`<= 4.0 MB`). If bundling `Noto Sans Symbols 2` subset for the `12` UI chrome marks (`✓ ✗ ▸ ▾ ● ○ ◈ ✦ ↗ │ ❖ ⤢`), assert file size `< 51,200` bytes (`< 50 KB`). Ship `OFL.txt` alongside each font folder.
- **Cormorant Garamond `line_spacing`:** Native `cormorant_garamond_vf.ttf` `hhea` ratio is `1.211×`, whereas `winAsc + winDesc` is `1.380×`. Setting `line_spacing` override on `HeadingLabel`, `TitleLabel`, and `WoodHeading` (targeting `~1.42×`, e.g., `ceil(px * 0.21)` extra spacing or `FontVariation.spacing_top`/`spacing_bottom` verified via `font_check.gd`) lifts `H_diacritic_ratio` cleanly into `[1.35, 1.55]` without affecting Literata's native `1.485×`.
- **Dark-tile icon replacement (`L10N-B04`):** Audit all `src/ui/` occurrences of the `11` emojis/status pictograms (`🔒 🔓 🚫 💰 📍 ❗ ⚠ ⚔ ⧖ ☯ ★` and `U+FE0F`) plus `ui_windows.json:tie_kinds` (`11` kinds) and wire clean `TextureRect` / `Button.icon` / dark-tile `24×24`/`32×32` icons (updating `RelationshipsWindow` to read icon paths instead of raw emoji glyphs). Remember `PlaceholderArt` rules do not apply to finished UI icons; match the Art Bible carved hardwood & brass palette.
- **Keep `font_check.gd` observations-only:** Output structured TSV/JSON metrics (`missing_vi`, `missing_cjk`, `missing_ui`, `tnum_max_delta_px`, `diacritic_rows`) so both GdUnit4 (`font_stack_test.gd`) and Phase L4 CI scripts can assert `G_tofu == 0` and `[1.35, 1.55]` cleanly without putting verdicts inside the helper script.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001: `l10n_config.json`, `glossary.json`, `TextNorm` W9, `lint_glossary.py`, `#33`/`#36` decoupling.
- Story 002: `Loc`, `LocaleFormat`, and `en_PSEUDO` runtime engine.
- Story 004: Tier-1 `.po` catalogs, 100% `Loc.t()`/`Loc.tn()` `src/ui/` migration, live locale switching, `W8`, AccessKit live region, and Vietnamese IME guards.
- Story 005: Tier-2 P0 overlays, `DialogueVoice` 12-row register, frozen quest metadata, and `W10`.
- Story 006: Full `en_PSEUDO` `+40%` visual layout sweep across all M1+M2 screens, P1 deep lore, zero-refactor `zh_TW` smoke, Windows NVDA/IME QA, and `.pck` release export boot.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `assets/fonts/cjk/noto_serif_cjk_subset.otf` (`1,444,288` bytes, `1.377 MiB`)
- `assets/fonts/cjk/OFL.txt`
- `assets/fonts/cjk/subset_manifest.json`
- `assets/fonts/symbols/noto_symbols2_subset.ttf` (`7,764` bytes, `7.58 KiB`)
- `assets/fonts/symbols/OFL.txt`
- `assets/fonts/symbols/subset_manifest.json`
- `assets/icons/ties/` (`11` dark-tile tie icons: `kin`, `master`, `disciple`, `ket_nghia`, `dao_lu`, `companion`, `friend`, `rival`, `debt`, `enmity`, `feud`)
- `assets/icons/ui/` (`zoom_fit.png`, `status_lock.png`, `status_warn.png`, `status_combat.png`, `status_shield.png`, `status_star.png`)
- `assets/data/ui_hud.json`
- `assets/data/ui_windows.json`
- `src/ui/theme/rosewood_theme.gd`
- `src/ui/hud/link_style.gd`
- `src/ui/hud/alert_row.gd`
- `src/ui/hud/hud_readouts.gd`
- `src/ui/hud/outliner_panel.gd`
- `src/ui/greybox/map_screen.gd`
- `src/ui/fight/fight_screen.gd`
- `src/ui/windows/auction_house.gd`
- `src/ui/windows/barter_window.gd`
- `src/ui/windows/beasts_window.gd`
- `src/ui/windows/centre_window.gd`
- `src/ui/windows/character_window.gd`
- `src/ui/windows/focus_comparison.gd`
- `src/ui/windows/inventory_window.gd`
- `src/ui/windows/quests_window.gd`
- `src/ui/windows/relationships_window.gd`
- `src/ui/windows/talisman_screen.gd`
- `src/ui/windows/text_panel.gd`
- `src/ui/windows/tribulation_screen.gd`
- `src/ui/windows/wiki_data.gd`
- `tools/asset-pipeline/ui/build_font_subsets.py`
- `tools/asset-pipeline/ui/font_check.gd`
- `tests/unit/l10n/font_stack_and_symbols_test.gd`
- `production/qa/evidence/m3-l10n-typography-and-z1-evidence.md`
- `production/qa/evidence/m3-l10n-typo-map-720p.png`
- `production/qa/evidence/m3-l10n-typo-char-720p.png`
- `production/qa/evidence/m3-l10n-typo-rel-720p.png`
- `production/qa/evidence/m3-l10n-typo-map-1080p-150.png`
- `production/qa/evidence/m3-l10n-typo-char-1080p-150.png`
- `production/qa/evidence/m3-l10n-typo-rel-1080p-150.png`

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: `RosewoodTheme` CJK/symbol fallback stack, italic VF wiring, and Cormorant heading line-height
  - Setup: Build `RosewoodTheme.build(gd.file("ui_hud").theme)` headlessly and inspect font asset sizes on disk
  - Verify: `noto_serif_cjk_subset.*` `<= 4.0 MB`, `noto_symbols2_subset.ttf` `< 50 KB` (if bundled), `RichTextLabel` `italics_font` and `bold_italics_font` bind `literata_italic_vf.ttf` (`400`/`600`, `tnum`), all `5` faces append `[cjk_fallback, symbol_fallback]` to `FontVariation.fallbacks`, and Cormorant heading variations apply the explicit `line_spacing` override
  - Pass condition: `built.errors.is_empty()` and every font metric satisfies `1.35 <= H_diacritic_ratio <= 1.55` with `rendered_glyph_bbox_h <= effective_line_height`

- **AC-2**: Zero uncovered `tie_kinds` placeholders and `24` `src/ui/` non-CJK symbols/emojis
  - Setup: Scan `assets/data/ui_windows.json:tie_kinds` and all `src/ui/**/*.gd` string literals against the composite `RosewoodTheme` font stack
  - Verify: Zero raw placeholder glyphs (`家 ✎ 🍶 ⚭ 🚶 ☺ ⚔ ✋ ☁ 🗡`) remain in `tie_kinds`, zero OS-dependent emojis/pictograms (`🔒 🔓 🚫 💰 📍 ❗ ⚠ ⚔ ⧖ ☯ ★` + `U+FE0F`) remain as raw unbacked text glyphs in `src/ui/`, and all surviving UI chrome marks resolve with `0` missing glyphs
  - Pass condition: `G_tofu == 0` across 100% of `ui_windows.json:tie_kinds` and `src/ui/` literals

- **AC-3**: Extended `font_check.gd` probe and `ui_hud.json` `100 → 112` compact `ResourceBox` sync
  - Setup: Run headless `tools/asset-pipeline/ui/font_check.gd` and inspect `assets/data/ui_hud.json:resource_box_width_compact`
  - Verify: `146/146` Vietnamese letters pass on Literata upright, Literata italic, and Cormorant Garamond; all `5,785` `name_han` entries and live CJK UI marks have `0` missing glyphs; `tnum` `0–9` widths match within `±0.05 px` at `16 px` and `32 px`; stacked uppercase `Ầ..Ự` passes `[1.35×, 1.55×]` at `14/16/22/28 px`; `resource_box_width_compact == 112`
  - Pass condition: `font_check.gd` reports `0` missing glyphs across all checked sets, `0` clipping failures, and `resource_box_width_compact == 112`

- **AC-4**: Run-and-observe screenshots for CJK marks, italics, `tie_kinds` icons, headings, and Z1 Compact Graded
  - Setup: Launch `MapScreen`, `CharacterWindow`, and `RelationshipsWindow` at `1280×720` (`100%`) and `1920×1080` (`150%`) with worst-case compact graded spirit stones (`99,999 → "9,9Th"`, `999,999,999 → "999C"`)
  - Verify: Inspect retained screenshots in `production/qa/evidence/` for `宗`, `金 木 水 火 土`, `name_han` headers, italic `[i]...[/i]` place/sect names, `tie_kinds` dark-tile icons, Cormorant Vietnamese uppercase headings, and Z1 compact `ResourceBox`
  - Pass condition: Zero tofu (`□`), crisp true italics, clean dark-tile tie icons, zero heading diacritic clipping, and `"9,9Th"`/`"999C"` fits cleanly beside `▲` with `>= 10 px` clearance in both `720p` and `1080p @ 150%`

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- UI: Retained screenshots of `MapScreen`, `CharacterWindow`, and `RelationshipsWindow` at `1280×720` (`100%`) and `1920×1080` (`150%`) in `production/qa/evidence/` + `tests/unit/l10n/font_stack_and_symbols_test.gd` & headless `font_check.gd` pass

**Status**: [x] Verified & retained (`production/qa/evidence/m3-l10n-typography-and-z1-evidence.md`, 6 screenshots at `1280×720` `100%` and `1920×1080` `150%`, headless `font_check.gd` `G_tofu == 0`, GdUnit4 `49/49` required cases + `75/75` regression cases pass, `0` errors/failures/orphans).

---

## Dependencies

- Depends on: `production/epics/m3-localization/story-001-l10n-config-glossary-ssot-and-text-norm-w9.md`, `production/epics/m3-localization/story-002-loc-runtime-locale-format-and-pseudo-loc.md`
- Unlocks: `production/epics/m3-localization/story-006-phase-l4-p1-lore-pseudo-loc-sweep-and-release-qa.md`
