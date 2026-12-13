# A Thousand Daos — Authoritative UI/UX Visual Craft, Eye-Candy, Iconography, Contrast & Proportion Ruleset

> **Status**: Ratified by the Overnight UI/UX Visual Polish Council (`2026-12-13`)
> **Council Seats**: `ux-art-director` (#104) · `ui-systems-architect` (#103) · `game-hud-strategist` (#101) · `player-playtester` (#100) · `ux-rules-scribe` (synthesis)
> **Pixel Evidence**: All 18 live baseline screenshots at `1280×720` (`production/qa/evidence/uiux-council-2026-12-13/baseline/01-hud-map.png` through `18-game-menu.png`)
> **Benchmarks**: `01-hud-map.png`, `06-dao-do.png`, `17-event-card.png`, and `11-economy-window.png`
> **Four User Pillars Tracked (`production/todo.md` §10.2)**:
> 1. **Pillar I — Banish Cheap / Pixel-Like UI Symbols** (`sym_*` stickers, `status_*` rounded-black squares, raw Unicode chrome glyphs)
> 2. **Pillar II — Rich Eye-Candy & Smart Painted Asset Reuse** (portraits, place vistas, beast/item/herb/building art, brass ornaments & seals)
> 3. **Pillar III — Bespoke Dao Way Iconic Medallions** (`DaoWayIcons` across `WayGlimpseModal`, `WayGraphView`, `DaoDoScreen`, Event Cards)
> 4. **Pillar IV — Portrait Alignment, Surface-Locked Contrast & Zero-Clipping Proportions** (`SectWindow` head block, `Codex`/`Character` contrast, `Province`/`Inventory`/`DaoDo`/`Market`/`Economy` layout hygiene)

---

## 1. Master Numbered Ruleset (R-1 through R-12)

Every rule below reconciles all four specialist critiques against `design/art/art-bible.md`, `design/ux/interaction-patterns.md`, `ADR-0005`, `ADR-0006`, `ADR-0010`, and `crawl_ui`.

| ID | Rule Name | Pillar | Target Docs | Enforcement / Verification |
|---|---|---|---|---|
| **R-1** | **Surface-Locked Typography (Zero Ghost Text)** | IV | `ui-code.md`, `interaction-patterns.md`, `art-bible.md` | `WindowUiHelpers.header_meta_bar()`; `>= 4.5:1` WCAG AA; `crawl_ui` 0 findings |
| **R-2** | **Zero Cheap Pixel-Sticker, 1-Bit Badge, or Unicode Chrome Ban** | I | `ui-code.md`, `art-bible.md` | `assets/data/ui_symbols.json` audit + visual screenshot review |
| **R-3** | **Single Tab-Bar SSOT & Cinnabar Commit Reservation** | IV | `ui-code.md`, `interaction-patterns.md`, `art-bible.md` | `WindowUiHelpers.tab_strip()` + `style_active_tab()`; zero cinnabar tabs |
| **R-4** | **Painted Asset Reuse Hierarchy (Zero Unanchored Entity Cards)** | II | `ui-code.md`, `interaction-patterns.md`, `art-bible.md` | `Illustrated.icon_entry_card()`; disk-art check before bare text |
| **R-5** | **Portrait-to-Column Vertical Proportion Lock (`<= 24 px` Void Budget)** | IV | `ui-code.md`, `interaction-patterns.md`, `art-bible.md` | `Illustrated.portrait_banner_row()`; verified at `1280×720` & `1920×1080` |
| **R-6** | **Stat-Grid Minimum Tile Floor (`>= 115 px`) & Zero Mid-Token Truncation** | IV | `ui-code.md`, `interaction-patterns.md` | `Illustrated.responsive_stat_grid()`; search `min_w >= 148 px`; `+40% en_PSEUDO` |
| **R-7** | **The `35%` Top-Chrome Ceiling at `1280×720`** | II, IV | `interaction-patterns.md` | Single-strip KPI bars; `>= 4–6` rows or 1 full decision + preview above fold |
| **R-8** | **Dao Way Iconic Medallion Standard (`DaoWayIcons` 4-Tier Cascade)** | III | `ui-code.md`, `interaction-patterns.md`, `art-bible.md` | `DaoWayIcons` + `Illustrated.dao_way_badge()`; zero `sym_*` Way fallbacks |
| **R-9** | **Intrinsic Shrink-Wrapped Tooltips & Overlay Safe-Rect Clamping** | IV | `ui-code.md`, `interaction-patterns.md` | `<= 24 px` empty tooltip tail; clamp outside zoom bars & minimaps |
| **R-10** | **Single-Source State Signaling (Anti-Redundancy Lock Rule)** | IV | `interaction-patterns.md` | Global lock once in sticky header; compact disabled row CTA + tooltip |
| **R-11** | **Ornamental Framing & Utility Form Restraint** | I, II | `art-bible.md`, `interaction-patterns.md` | `assets/ui/ornaments/` on prestige screens; zero decorative row icons in Settings |
| **R-12** | **Strict Locale Purity & Zero Raw Internal Tokens in UI** | II, IV | `ui-code.md`, `interaction-patterns.md` | Zero `[hoa]`/`[Glimpsed]`/`200 LT` or leaked VI strings in EN mode (`ADR-0010`) |

### Key Council Reconciliations Locked Above
- **Active Tabs (`#100` vs `#103` & Art Bible §4):** Cinnabar `#84191B` (`CommitButton`) stays strictly reserved for `<= 1` primary commit action per window/modal (banned on tabs). To guarantee unmistakable glanceable affordance (`#100`), **active tabs** in `WindowUiHelpers.tab_strip()` use a visibly lifted burnished-wood fill (`#4D301C`), bright `#E8C166` `2 px` gilt-brass top/bottom accent bar, and bold `#FFF4D8` ivory text against **inactive** deep recessed rosewood (`#24160F`) with `#7A5E36` rim and `#C9B896` bone text. Frameless parchment `TextButton` tabs are banned.
- **Sect Window Stat Grid (`#101` vs `#103`):** Pair the `130×140` framed Sect Head portrait + docked `28 px` dark-wood nameplate (`~168 px` total) with a right column using `Illustrated.responsive_stat_grid(min_tile_w := 115.0)` — folding to a crisp **`2×2`** compact grid beside the portrait at `1280×720` (`<= 480 px` column width) and expanding to **`4×1`** at `1920×1080`, with `Holds` and multi-line chronicle lore spanning **full width** underneath. Zero dead portrait void (`delta <= 24 px`) AND zero `...` ellipsis clipping.
- **Settings Forms (`#100` & `#104`):** Utility forms (`GameMenu` Settings) strip all repetitive 14 px left-column pixel stamps (`sym_time`, `status_lock`, `zoom_fit`) and rely on crisp Literata typography, brass section headers, and `divider_brass_filigree.png` (*Print over paint*).

---

## 2. Append-Ready Block for `.agents/rules/ui-code.md` & `.claude/rules/ui-code.md`

> Copy the exact block below to the end of **both** `.agents/rules/ui-code.md` and `.claude/rules/ui-code.md` (keeping the two studio layers in 1:1 parity per `GEMINI.md`).

```markdown
- **Surface-locked typography (R-1 — zero ghost text)**: Every label, tab, count, and footer sitting on parchment (`GameWindow` `header`, `body`, `side`, `bar`; `#E3D4AE`–`#D8C7A0`) MUST use dark-ink tokens (`Illustrated.INK`, `Illustrated.GILT`, `RosewoodTheme.semantic_*_paper()`, `>= 4.5:1`). `WoodLabel` / `Illustrated.BONE` (`#E8D9B5`) is strictly forbidden outside an explicit dark rosewood or cinnabar fill (`luminance < 0.20`). Build header metadata strips through `WindowUiHelpers.header_meta_bar(parent, &"paper" | &"wood")`.
- **Ban cheap pixel stickers, 1-bit badges, and raw Unicode chrome (R-2)**: Never place flat black-outlined stickers (`assets/icons/symbols/sym_*`), rounded-black-square clip-art (`assets/icons/ui/status_*`), or raw Unicode glyphs (`◆ ◈ ✦ ● ◇ ★ ▸`) in headers, tabs, KPI tiles, entity cards, or choice pills. Use painterly domain art or carved-brass UI medallions (`assets/icons/ui/badge_*`, `seal_*`, `medal_*`, `assets/ui/ornaments/`). `assets/icons/symbols/elem_*` and `dmg_*` are permitted only as `<= 16 px` semantic micro-pips inline with prose or tooltips (Art Bible §4). Utility/settings forms (`GameMenu` Settings) must omit per-row decorative left icons.
- **Single tab-bar SSOT & cinnabar commit reservation (R-3)**: All window tab bars MUST use `WindowUiHelpers.tab_strip()` / `style_active_tab()` (burnished-wood active fill `#4D301C` + `#E8C166` `2 px` gilt highlight + bold `#FFF4D8` text vs. recessed rosewood `#24160F` inactive). Cinnabar (`CommitButton`, `#84191B`) is strictly reserved for `<= 1` primary commit CTA per window/modal and is banned on tabs; frameless parchment `TextButton` tabs are banned.
- **Painted asset reuse on entity cards (R-4)**: Repeating entity cards (Codex, Quests, Places, Companions, Rankings, Abode plots, Sect halls) MUST anchor to a painted domain texture (`>= 32×32` framed socket via `Illustrated.icon_entry_card()`) resolved from existing disk assets (`portraits/`, `art/places/`, `icons/items/`, `icons/trade_goods/`, `icons/arts/`, `icons/techniques/`, `icons/wards/`, `icons/buildings/`, `icons/dao_do/game/`, `icons/traits/`, `ui/ornaments/`). Text-only entity cards when matching disk art exists are a defect; wide cards must not leave `> 40%` empty horizontal dead space.
- **Portrait-to-column vertical proportion lock (R-5)**: Any `HBoxContainer` pairing a framed portrait with an info column (`SectWindow`, `CharacterWindow`, `BeastsWindow`) MUST use `Illustrated.portrait_banner_row()` so both columns match height within `<= 24 layout px` at `1280×720` and `1920×1080` (docking a dark-wood nameplate beneath the portrait when needed). Multi-line lore, holdings, and trait rows MUST flow full-width beneath the portrait row.
- **Stat-grid floor, search width & zero mid-token clipping (R-6)**: Stat/KPI grids MUST use `Illustrated.responsive_stat_grid()` with `min_tile_w >= 115 px` compact / `140 px` wide (auto-folding 4-across strips to `2×2` below `480 px` column width) so labels and values never mid-word clip (`Populati...`, `Main go...`). Search inputs MUST keep `min_w >= 148 px` (`+40%` `en_PSEUDO` safe, `ADR-0010`), and bottom action bars must never clip at `1280×720`.
- **Dao Way iconic medallions (R-8)**: Every Dao Way surface (`WayGlimpseModal`, `WayGraphView`, `DaoDoScreen`, Event Card Way tags) MUST resolve Way art through `DaoWayIcons` / `Illustrated.dao_way_badge()` (curated hero override → element start → Đạo Đồ atlas keystone/idea/stat or combat art → category medallion, rim-tinted with `way.accent`), never `sym_*` stickers or raw `[Glimpsed]` brackets.
- **Shrink-wrapped tooltips & overlay safe-rect clamping (R-9)**: Floating tooltips and canvas node cards MUST shrink-wrap to intrinsic content height (`<= 24 px` trailing dead space) and clamp strictly outside fixed corner HUD/canvas overlays (zoom bars, minimaps, action bars), preserving `ADR-0006` read-only view dicts, zero per-frame allocations, and `crawl_ui` **0 findings**.
- **Zero raw internal tokens or mixed-locale leaks (R-12)**: Never surface raw internal tokens (`[hoa]`, `[Glimpsed]`, `200 LT`) or untranslated strings in player UI; every badge, tag, and currency label MUST resolve through dependency-injected `loc.t()` / `loc.resolve_data()` (`ADR-0010`).
```

---

## 3. Append-Ready Block for `design/ux/interaction-patterns.md`

> Insert the following subsection under `## Overview` (immediately after the existing `Rules that hold for every pattern:` bullet list) and register the four new/upgraded layout patterns (`Portrait banner row`, `Icon entry card`, `Responsive stat strip`, `Dao Way badge & card`) in `## Pattern Catalog` and `## Patterns`.

```markdown
### Visual Craft, Proportion & Density Standards (Ratified 2026-12-13)

Added after the 18-screen baseline audit (`production/qa/uiux-council-2026-12-13/UIUX-NEW-RULESET.md`) to lock grand-strategy visual polish across every Z6 window and full-screen canvas:

- **The `35%` Top-Chrome Ceiling (`1280×720`)**: Non-scrolling top chrome (title bar + sticky status strip + KPI strip + tab bar + search) MUST occupy `<= 35%` of panel height at `1280×720`, guaranteeing `>= 4–6` list rows or `1` full primary decision block plus a preview of the next above the fold. Never stack a tall `2×2` KPI block when a single `48–52 px` horizontal brass strip fits without dropping below `115 px`/tile.
- **Strict Surface-Matched Contrast & Active-Tab Clarity**: Parchment (`#E3D4AE`–`#D8C7A0`) exclusively uses dark ink (`#2B2118` / `#4A3424`, `>= 4.5:1`); bone (`#E8D9B5`) is restricted to dark rosewood or cinnabar fills (`luminance < 0.20`). All tab bars share one SSOT (`WindowUiHelpers.tab_strip()`): **Active tab** = burnished rosewood `#4D301C` + `2 px` illuminated `#E8C166` brass bar + bold `#FFF4D8` text; **Inactive tab** = recessed rosewood `#24160F` + `#7A5E36` rim + `#C9B896` text. Cinnabar (`#84191B`) stays exclusive to `<= 1` commit CTA per window/modal.
- **Zero Unanchored Data Surfaces**: Every entity card, Codex entry, Quest, Way card, Companion row, or Ranking row MUST lead with a `24–48 px` painted domain anchor (portrait, beast/item/herb/art/building icon, realm crest, or Way medallion) paired with formatted values and semantic `State pills` — never bare text rows, raw ASCII brackets (`[Glimpsed]`), raw element tokens (`[hoa]`), or shorthand (`200 LT`).
- **Proportional Split-Row Height Lock**: Whenever a portrait or hero thumbnail sits beside a metadata column (`SectWindow`, `CharacterWindow`, `BeastsWindow`), both columns MUST terminate within `<= 24 layout px` of each other (`Illustrated.portrait_banner_row()`), docking a `28 px` dark-wood nameplate beneath the portrait and moving variable-length lore, holdings, and trait strips **full-width underneath**.
- **Intrinsic Overlay Sizing & Safe-Zone Clamping**: Hover tooltips (`Inventory`, `Places`) and canvas node cards (`Đạo Đồ`, `The Way`) MUST shrink-wrap to content height (`<= 24 px` empty bottom tail), structure rich place tooltips into scannable bands (**Vista Banner → Stat Pill Strip → Facilities/Wonders → Lore**) instead of flat prose walls, and clamp strictly outside fixed corner canvas controls (zoom bar & minimap).
- **Single-Source State Signaling (Anti-Redundancy Lock Rule)**: Global modal/location locks (*"Away from Abode"*, *"Read-only Market"*, *"Look-only event waiting"*) are announced **once** in the sticky status strip (`S2`); individual rows show one compact disabled action button with a brass lock glyph and hover reason — never repeating full-sentence lock warnings beside a second `[Locked]` chip on every row.
- **Utility Form Restraint**: Settings and configuration pages (`GameMenu` Settings) omit decorative 14 px left-column row icons, using clean two-column typography and `divider_brass_filigree.png` section rules instead.

#### New / Standardized Composite Patterns

| Pattern | Category | Status | Used in | Contract Summary |
|---|---|---|---|---|
| **Portrait banner row** | Layout | Stable | `SectWindow`, `CharacterWindow` (self & NPC), `BeastsWindow` | `116–130 px` framed portrait + docked `28 px` dark-wood nameplate locked within `<= 24 px` of right-side identity + `Responsive stat strip`; multi-line lore/holdings/traits span full-width beneath. |
| **Icon entry card** | Data display | Stable | `CodexWindow`, `QuestsWindow`, `WayGraphView` switcher, `BeastsWindow`, `AbodeScreen` plots | Framed `36–44 px` dark-wood brass icon socket + title + right-aligned semantic `State pill` + concise body + brass meta footer; `<= 40%` empty horizontal dead space. |
| **Responsive stat strip** | Data display | Stable | `ProvinceWindow`, `SectWindow`, `CharacterWindow` Combat, `AbodeScreen`, `EconomyWindow`, `BeastsWindow` | Compact brass-rimmed metric tiles (`44–52 px` tall, `min_tile_w >= 115 px` compact / `140 px` wide); auto-folds `4×1` → `2×2` below `480 px` to eliminate `...` truncation. |
| **Dao Way badge & card** | Data display | Stable | `WayGlimpseModal`, `WayGraphView` switcher & header, `DaoDoScreen`, Event Card Way tags | Unique circular painted medallion (`DaoWayIcons`) inside a bronze ring rim-tinted with `way.accent`, paired in 3-tier hierarchy: **Identity + Category/State Seal → Italic `Đạo Ngôn` → Mechanical Pillar (`dao.summary` + `theme_stats`) + Capstone Progress**. |
```

---

## 4. Append-Ready Block for `design/art/art-bible.md`

> Append as **Sections 7.17 through 7.20** (immediately after `### 7.16 UX view` and before `## 8. Asset Standards`), and add the new bespoke UI medallion standard to `### 8.7 UI furniture assets`.

```markdown
### 7.17 Icon craft & anti-cheap-pixel-symbol standard (ratified 2026-12-13)

The Rosewood Campaign Table visual identity (*semi-realistic xianxia brushwork set into carved rosewood and antique brass*) breaks whenever flat, thick-black-outlined vector stickers or glossy 1-bit mobile badges appear beside painted art.

- **Banned in chrome, headers, tabs, KPI tiles, and entity cards:**
  - Flat black-outlined sticker symbols (`assets/icons/symbols/sym_*.png`) — visually read as discordant 16-bit sprites at `12–16 px` on parchment.
  - Rounded-black-square clip-art badges (`assets/icons/ui/status_*.png`, `zoom_fit.png`) — collapse into muddy 1-bit blobs below `20 px`.
  - Raw Unicode geometric/dingbat glyphs (`◆`, `◈`, `✦`, `●`, `◇`, `★`, `▸`) in UI chrome.
- **Permitted scope for `assets/icons/symbols/`:** Element (`elem_*`) and damage-type (`dmg_*`) pips ONLY as `<= 16 px` colourblind-safe inline marks beside prose numbers and tooltips (Section 4), plus realm crests (`realm_*`) in stage/rank columns.
- **Required replacement craft:** All UI chrome icons (`badge_*`, `seal_*`, `medal_*`) MUST be painted at `128×128` RGBA (no thick black sticker outline, transparent edge pixels, crisp silhouette at `24–32 px`) in **carved antique brass, aged bronze, lacquered dark wood, imperial jade, or vermilion wax** matching `assets/icons/hud/` medallions and `assets/ui/ornaments/`.
- **Utility restraint (*Print over paint*, §1):** Settings and dense configuration forms (`GameMenu` Settings) omit decorative left-column row icons entirely, relying on Literata typography and `divider_brass_filigree.png` section rules.

### 7.18 Painted asset reuse hierarchy (ratified 2026-12-13)

Before rendering a text-only entity row or requesting new art, bind existing painted assets on disk in strict priority order:

1. **Direct entity painting**: `assets/portraits/beasts/` (8 wild beast families), `assets/portraits/cast/` & `assets/portraits/` (named NPCs & cultivators), `assets/art/places/` (settlement & sect vistas), `assets/illustrations/great_projects/` (wonders & seat works), `assets/icons/items/`, `assets/icons/trade_goods/` (herbs, ores, specialties), `assets/icons/arts/`, `assets/icons/techniques/`, `assets/icons/wards/`, `assets/icons/buildings/`, `assets/icons/insects/`.
2. **Painted atlas & trait medallions**: `assets/icons/dao_do/game/di-sheet-0..3.webp` (`1,693` packed medallions: starts, keystones, ideas, capabilities, effects, bronze `stat_*` medallions) and `assets/icons/traits/`.
3. **Carved UI ornaments & seals (`assets/ui/ornaments/`)**: `divider_brass_filigree.png`, `corner_flourish_brass.png`, `crest_socket_realm.png`, `header_ribbon_wood.png`, `seal_jade.png`, `seal_vermilion.png`, `tooltip_pin_brass.png`, and `watermark_bagua.png` (strictly `<= 6%` alpha behind prestige headers/active cards).

Text-only entity cards (Codex entries, Quest headers, Place tooltips, Abode herb plots, Sect facilities, Companion cards) where Tier 1–2 painted art already exists on disk are a visual craft defect.

### 7.19 Dao Way iconic medallion sourcing (ratified 2026-12-13)

Every Dao Way surface (`WayGlimpseModal`, `WayGraphView` switcher/header/canvas, `DaoDoScreen`, Event Card Way tags) renders a unique painted circular medallion inside an aged-bronze ring (`frame_keystone` / `crest_socket_realm`) rim-tinted with the Way's `accent` hex from `assets/data/dao.json` — never a flat `sym_*` symbol. Resolution uses a deterministic 4-tier cascade (`DaoWayIcons`):

1. **Tier 1 — Curated hero override (`way_id -> asset`)**: Flagship Ways map explicitly to signature painted art (e.g., `kiem` → `keystone_ten_thousand_swords_return_keystone` / signature sword art; `hoa` → `start_hoa_start`; `dan` → `keystone_alchemists_heart_keystone`).
2. **Tier 2 — Element start medallion**: Ways bound to one of the 11 elemental roots pull `start_<elem>_start` from `assets/icons/dao_do/game/icons.json`.
3. **Tier 3 — Signature Đạo Đồ / Combat Art / Technique medallion**: Deterministically map `way.id`, `theme_stats[0]`, and `facets[0]` into the Way's domain pool across `dao_do/game/` (`keystone_*`, `idea_*`, `cap_*`, `effect_*`, `stat_*`), `assets/icons/arts/`, `assets/icons/techniques/`, and `assets/icons/traits/`, guaranteeing zero duplicate icons among simultaneously offered Ways in `WayGlimpseModal`.
4. **Tier 4 — Category medallion fallback**: The 10 `dao.json` categories (`arms`, `arts`, `companion`, `craft`, `defense`, `element`, `heaven`, `life`, `rules`, `soul`) map to 10 distinct painted `dd_keystone`/`dd_idea` medallions.

On `WayGraphView`, the Start node, major Notables, and outer Capstones render packed painted medallions from `di-sheet-0..3.webp` inside `frame_start`, `frame_notable`, and `frame_keystone` rings, achieving full visual parity with `Đạo Đồ` (§7.9) at near-zero extra VRAM.

### 7.20 Socketed portrait & vista framing (ratified 2026-12-13)

- **Portraits** (`SectWindow`, `CharacterWindow`, `BeastsWindow`, `RankingsWindow`, `Event Card`): Every portrait sits inside a dark rosewood socket (`#22150E`) with a `1–2 px` antique-brass rim (`#C9A25A`) and optional `corner_flourish_brass.png` / `frame_portrait_hero.png` bezel, preserving aspect ratio without cropping crowns or faces. Hero portraits (`SectWindow`, `CharacterWindow`) dock a `28 px` dark-wood nameplate footer directly beneath the frame so the portrait column balances flush (`delta <= 24 px`) with its adjacent metadata column — never floating above an empty parchment void.
- **Place vistas** (`SectWindow`, `ProvinceWindow`, `AbodeScreen`, `PlacesPanel` tooltips): Every named place vista uses a brass-framed landscape crop from `assets/art/places/<id>.webp` with bottom-left dark rosewood title cartouche and (for Sects) a bottom-right heraldry seal + tier ribbon (`seal_vermilion.png` / `seal_jade.png`), keeping roofs and focal silhouettes unclipped.
```

---

## 5. Exact Alignment Check Against Existing Engine & Architecture Constraints

- **`ADR-0005` (Tooltip Layer)**: Shrink-wrapped tooltips (`R-9`), safe-rect clamping on `DaoDoScreen` / `WayGraphView`, and zero `Control.tooltip_text` usage remain 100% compliant.
- **`ADR-0006` (GameSession Facade / Read-Only UI)**: `DaoWayIcons` and all `Illustrated` / `WindowUiHelpers` primitives take pure view dicts / static registries only — zero `WorldDB` or `session.db` access in `src/ui/`, and zero unkeyed mutable static caches.
- **`ADR-0010` (Localization & `+40%` Expansion)**: All newly added badge labels (`Glimpsed`, `Keystoned`, `Mastered`, `Neutral`, `Formation Arts`, `Linh Thạch`, `Check breakdown:`) route strictly through dependency-injected `loc.t()` / `loc.resolve_data()`, tested under `en`, `vi`, and `en_PSEUDO`.
- **`Missing Art` Rule (AGENTS.md / `ui-code.md`)**: Tiered icon resolution (`DaoWayIcons`, Codex, Abode plots) distinguishes *authored domain art* from *broken file paths*: a broken/missing expected file still triggers `PlaceholderArt` (`src/ui/placeholder_art.gd`), never a silent blank box.
