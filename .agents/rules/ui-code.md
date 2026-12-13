---
trigger: glob
globs: "**/src/ui/**, **/Assets/**/UI/**/*.cs, **/Assets/**/Ui/**/*.cs, **/Assets/**/ui/**/*.cs, **/Source/**/UI/**/*.h, **/Source/**/UI/**/*.cpp, **/Source/**/Ui/**/*.h, **/Source/**/Ui/**/*.cpp, **/Source/**/ui/**/*.h, **/Source/**/ui/**/*.cpp"
---

# UI Code Rules

- UI must NEVER own or directly modify game state — display only, use commands/events to request changes
- All UI text must go through the localization system — no hardcoded user-facing strings
- Support both keyboard/mouse AND gamepad input for all interactive elements
- All animations must be skippable and respect user motion/accessibility preferences
- UI sounds trigger through the audio event system, not directly
- UI must never block the game thread
- Scalable text and colorblind modes are mandatory, not optional
- Test all screens at minimum and maximum supported resolutions
- **Missing art shows an obvious placeholder** (user, 2026-11-24): when a painting, portrait or picture that should
  exist is missing (a cast member's portrait, a place painting, a province's picture, item or icon art), show
  `PlaceholderArt` (`src/ui/placeholder_art.gd`: magenta-and-ink stripes with the word PLACEHOLDER), never a silent
  stand-in that looks finished (a generic face for a named character, a map crop, another place's art, only a name in
  a frame). Generic art that is the design (type portraits for ordinary NPCs) is not missing.
- **Surface-locked typography (R-1 — zero ghost text)**: Every label, tab, count, and footer sitting on parchment (`GameWindow` `header`, `body`, `side`, `bar`; `#E3D4AE`–`#D8C7A0`) MUST use dark-ink tokens (`Illustrated.INK`, `Illustrated.GILT`, `RosewoodTheme.semantic_*_paper()`, `>= 4.5:1`). `WoodLabel` / `Illustrated.BONE` (`#E8D9B5`) is strictly forbidden outside an explicit dark rosewood or cinnabar fill (`luminance < 0.20`). Build header metadata strips through `WindowUiHelpers.header_meta_bar(parent, &"paper" | &"wood")`.
- **Ban cheap pixel stickers, 1-bit badges, and raw Unicode chrome (R-2)**: Never place flat black-outlined stickers (`assets/icons/symbols/sym_*`), rounded-black-square clip-art (`assets/icons/ui/status_*`), or raw Unicode glyphs (`◆ ◈ ✦ ● ◇ ★ ▸`) in headers, tabs, KPI tiles, entity cards, or choice pills. Use painterly domain art or carved-brass UI medallions (`assets/icons/ui/badge_*`, `seal_*`, `medal_*`, `assets/ui/ornaments/`). `assets/icons/symbols/elem_*` and `dmg_*` are permitted only as `<= 16 px` semantic micro-pips inline with prose or tooltips (Art Bible §4). Utility/settings forms (`GameMenu` Settings) must omit per-row decorative left icons.
- **Single tab-bar SSOT & cinnabar commit reservation (R-3)**: All window tab bars MUST use `WindowUiHelpers.tab_strip()` / `style_active_tab()` (burnished-wood active fill `#4D301C` + `#E8C166` `2 px` gilt highlight + bold `#FFF4D8` text vs. recessed rosewood `#24160F` inactive). Cinnabar (`CommitButton`, `#84191B`) is strictly reserved for `<= 1` primary commit CTA per window/modal and is banned on tabs; frameless parchment `TextButton` tabs are banned.
- **Painted asset reuse on entity cards (R-4)**: Repeating entity cards (Codex, Quests, Places, Companions, Rankings, Abode plots, Sect halls) MUST anchor to a painted domain texture (`>= 32×32` framed socket via `Illustrated.icon_entry_card()`) resolved from existing disk assets (`portraits/`, `art/places/`, `icons/items/`, `icons/trade_goods/`, `icons/arts/`, `icons/techniques/`, `icons/wards/`, `icons/buildings/`, `icons/dao_do/game/`, `icons/traits/`, `ui/ornaments/`). Text-only entity cards when matching disk art exists are a defect; wide cards must not leave `> 40%` empty horizontal dead space.
- **Portrait-to-column vertical proportion lock (R-5)**: Any `HBoxContainer` pairing a framed portrait with an info column (`SectWindow`, `CharacterWindow`, `BeastsWindow`) MUST use `Illustrated.portrait_banner_row()` so both columns match height within `<= 24 layout px` at `1280×720` and `1920×1080` (docking a dark-wood nameplate beneath the portrait when needed). Multi-line lore, holdings, and trait rows MUST flow full-width beneath the portrait row.
- **Stat-grid floor, search width & zero mid-token clipping (R-6)**: Stat/KPI grids MUST use `Illustrated.responsive_stat_grid()` with `min_tile_w >= 115 px` compact / `140 px` wide (auto-folding 4-across strips to `2×2` below `480 px` column width) so labels and values never mid-word clip (`Populati...`, `Main go...`). Search inputs MUST keep `min_w >= 148 px` (`+40%` `en_PSEUDO` safe, `ADR-0010`), and bottom action bars must never clip at `1280×720`.
- **Dao Way iconic medallions (R-8)**: Every Dao Way surface (`WayGlimpseModal`, `WayGraphView`, `DaoDoScreen`, Event Card Way tags) MUST resolve Way art through `DaoWayIcons` / `Illustrated.dao_way_badge()` (curated hero override → element start → Đạo Đồ atlas keystone/idea/stat or combat art → category medallion, rim-tinted with `way.accent`), never `sym_*` stickers or raw `[Glimpsed]` brackets.
- **Shrink-wrapped tooltips & overlay safe-rect clamping (R-9)**: Floating tooltips and canvas node cards MUST shrink-wrap to intrinsic content height (`<= 24 px` trailing dead space) and clamp strictly outside fixed corner HUD/canvas overlays (zoom bars, minimaps, action bars), preserving `ADR-0006` read-only view dicts, zero per-frame allocations, and `crawl_ui` **0 findings**.
- **Zero raw internal tokens or mixed-locale leaks (R-12)**: Never surface raw internal tokens (`[hoa]`, `[Glimpsed]`, `200 LT`) or untranslated strings in player UI; every badge, tag, and currency label MUST resolve through dependency-injected `loc.t()` / `loc.resolve_data()` (`ADR-0010`).
