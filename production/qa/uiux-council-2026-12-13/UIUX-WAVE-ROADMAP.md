# A Thousand Daos — Phased UI/UX Visual Polish Roadmap (Waves 1 → 4)

> **Status**: Ratified by the Overnight UI/UX Visual Polish Council (`2026-12-13`)
> **Governing Ruleset**: `production/qa/uiux-council-2026-12-13/UIUX-NEW-RULESET.md` (Rules `R-1`–`R-12`)
> **Strict Parallelism Contract**: Within every wave, **parallel lanes own 100% disjoint file sets** (zero overlapping `.gd` or `.json` writes). Shared primitives (`Wave 1`) land and pass tests *before* downstream screen lanes (`Waves 2–3`) consume them.
> **Baseline Evidence**: `production/qa/evidence/uiux-council-2026-12-13/baseline/01-hud-map.png` – `18-game-menu.png`

---

## Pillar Coverage Map (`production/todo.md` §10.2)

| User Pillar | Primary Waves | Target Screens / Deliverables |
|---|---|---|
| **1. Banish Cheap / Pixel-Like UI Symbols** | **Wave 1** (docs + `ui_symbols.json` + Settings cleanup), **Wave 2A** (bespoke art gen), **Wave 2–3** (screen adoption) | `ui_symbols.json`, `game_menu.gd`, `centre_window.gd`, `character_window.gd`, `beasts_window.gd`, `quests_window.gd`, `abode_screen.gd`, `economy_window.gd`, `market_window.gd` |
| **2. Rich Eye-Candy & Smart Painted Asset Reuse** | **Wave 1** (`IconEntryCard`, `ornaments` registration), **Wave 2** (`Codex`, `Sect`, `Character`), **Wave 3** (`Places`, `Rankings`, `Quests`, `Beasts`, `Abode`) | `codex_window.gd`, `sect_window.gd`, `character_window.gd`, `places_panel.gd`, `rankings_window.gd`, `quests_window.gd`, `beasts_window.gd`, `abode_screen.gd` |
| **3. Bespoke Dao Way Icons** | **Wave 1** (`DaoWayIcons` helper), **Wave 2** (`WayGraphView`, `WayGlimpseModal`, `DaoDoScreen`, Event Card Way tags) | `src/ui/dao_do/dao_way_icons.gd` *(new)*, `way_graph_view.gd`, `way_glimpse_modal.gd`, `dao_do_screen.gd`, `centre_window.gd` |
| **4. Sect Portrait Alignment + Contrast & Proportion Cleanup** | **Wave 1** (`PortraitBannerRow`, `HeaderMetaBar`, `TabStrip`, `ResponsiveStatGrid`), **Wave 2** (`Sect`, `Character`, `Codex`, `DaoDo`), **Wave 3** (`Province`, `Inventory`, `Places`, `Market`, `Economy`, `Abode`) | `sect_window.gd`, `character_window.gd`, `codex_window.gd`, `province_window.gd`, `inventory_window.gd`, `item_card_view.gd`, `tooltip_layer.gd`, `market_window.gd`, `economy_window.gd`, `abode_screen.gd` |

---

## Wave 1 — Foundation Primitives, Ruleset Sync & P0 Contrast/Asset Registry (Serial + 3 Disjoint Lanes)

**Goal**: Ratify the rules into repo docs, register already-on-disk ornaments (`seal_jade`, `seal_vermilion`, `watermark_bagua`), build the 7 reusable UI primitives + `DaoWayIcons` resolver, and fix global tooltip shrink-wrap/safe-rect clamping so Waves 2–3 can fan out across 15+ screens with zero conflicts.

### Lane 1A — Rules & Art/UX Doc Sync (Docs Only)
- **Owned Files (disjoint)**:
  - `.agents/rules/ui-code.md`
  - `.claude/rules/ui-code.md`
  - `design/ux/interaction-patterns.md`
  - `design/art/art-bible.md`
- **Deliverables**: Append exact ratified blocks from `UIUX-NEW-RULESET.md` §2–§4, keeping `.agents/rules/ui-code.md` and `.claude/rules/ui-code.md` byte-identical.

### Lane 1B — Shared UI Primitives & `UiSymbols` Registry (Theme + Helpers)
- **Owned Files (disjoint)**:
  - `assets/data/ui_symbols.json`
  - `src/ui/theme/ui_symbols.gd`
  - `src/ui/windows/illustrated.gd`
  - `src/ui/windows/window_ui_helpers.gd`
- **Deliverables**:
  1. Register already-on-disk `assets/ui/ornaments/seal_jade.png`, `seal_vermilion.png`, and `watermark_bagua.png` inside `assets/data/ui_symbols.json` `"ornaments"` (and expose helpers in `ui_symbols.gd`).
  2. Add `WindowUiHelpers.header_meta_bar(parent, surface := &"paper")` (`R-1`: surface-locked ink/bone tokens).
  3. Upgrade `WindowUiHelpers.tab_strip()` + `style_active_tab()` (`R-3`: burnished-wood active `#4D301C` + `#E8C166` `2 px` gilt highlight + bold `#FFF4D8` text vs. recessed `#24160F` rosewood inactive; zero cinnabar tabs, zero frameless parchment tabs).
  4. Add `Illustrated.portrait_banner_row()` (`R-5`: framed portrait + `28 px` dark-wood nameplate matched within `<= 24 px` of right column, full-width footer slot beneath).
  5. Add `Illustrated.icon_entry_card()` (`R-4`: `36–44 px` dark-wood brass socket + title + right `StatePill` + body + meta line) and `Illustrated.brass_section_header()` (compact `36 px` header with trailing count/status pill).
  6. Add `Illustrated.responsive_stat_grid(parent, items, compact_cols := 2, wide_cols := 4, min_tile_w := 115.0)` (`R-6`).
  7. Add `Illustrated.dao_way_badge(way_dict, px := 40.0, cb := false)` (`R-8`: bronze ring + `way.accent` rim tint around `DaoWayIcons` texture).

### Lane 1C — `DaoWayIcons` Resolver & Tooltip Shrink-Wrap / Safe-Rect Engine
- **Owned Files (disjoint)**:
  - `src/ui/dao_do/dao_way_icons.gd` *(new pure read-only helper)*
  - `src/ui/tooltip/tooltip_layer.gd`
  - `src/ui/windows/item_card_view.gd`
- **Deliverables**:
  1. Build `DaoWayIcons` implementing the 4-tier painted cascade (`R-8` / Art Bible §7.19) over `assets/icons/dao_do/game/icons.json` + `di-sheet-0..3.webp`, `assets/icons/arts/`, `assets/icons/techniques/`, and `assets/icons/traits/` — zero `sym_*` fallbacks, deterministic per `way.id`, zero duplicate icons among simultaneously offered Ways.
  2. Fix `tooltip_layer.gd` & `item_card_view.gd` vertical min-size / shrink-wrap calculation (`R-9`) to eliminate the `~35–40%` empty bottom parchment void seen on `05-inventory.png` (`Phủ`) and enforce `<= 24 px` empty trailing tail.
  3. Add optional `avoid_rects: Array[Rect2]` clamping support for floating cards/tooltips so canvas overlays (`DaoDoScreen`, `WayGraphView`) never collide with bottom-left zoom bars or minimaps.

### Wave 1 Gate
- Run `python -I tools/run-tests-balanced.py tests/unit/ui/ui_symbols_test.gd tests/unit/ui/ --jobs 8` (all green before Wave 2 starts).

---

## Wave 2 — High-Impact Core Pillars & Bespoke Art Generation (6 Strictly Disjoint Parallel Lanes)

**Goal**: Eliminate every P0 contrast catastrophe (`Codex`, `Character`), fix `SectWindow` portrait alignment, deliver the full **Dao Way** glow-up (`The Way` + `Đạo Đồ` + `WayGlimpseModal`), and generate the 10 high-impact bespoke carved-brass UI medallions in parallel.

### Lane 2A — Bespoke Carved-Brass UI Medallion Generation (Nano Banana / `gpt-image-2`)
- **Owned Files (disjoint)**: New PNGs under `assets/icons/ui/` & `assets/ui/ornaments/` (plus prompt/provenance log under `tools/asset-pipeline/ui/uiux-council-2026-12-13/`)
- **10 High-Impact Bespoke Assets (128×128 RGBA, transparent background, NO thick black sticker outline, Rosewood Campaign Table antique-brass / lacquer / jade craft)**:
  1. `assets/icons/ui/badge_lock_brass.png` — Antique Chinese brass palace padlock (replaces 1-bit `status_lock.png` in Abode, Event Card, Way locks, Market).
  2. `assets/icons/ui/badge_star_dao.png` — Painted gilt 4-point celestial compass star (replaces `status_star.png` and raw `✦`/`◆`/`◈` in Event Card, Economy, Quests, Đạo Đồ).
  3. `assets/icons/ui/badge_combat_jian.png` — Painted crossed bronze-and-jade *jiàn* on lacquered medallion (replaces `status_combat.png` in Event Card, Character Combat, Practice Fight).
  4. `assets/icons/ui/medal_rank_1_gold.png` — Carved imperial gilt dragon/cloud crest (#1 Rankings podium).
  5. `assets/icons/ui/medal_rank_2_silver.png` — Carved celadon-silver crane/cloud crest (#2 Rankings podium).
  6. `assets/icons/ui/medal_rank_3_bronze.png` — Carved antique-bronze mountain crest (#3 Rankings podium).
  7. `assets/icons/ui/seal_way_glimpsed.png` — Dimmed ink-bronze Dao wax seal (Glimpsed Way badge).
  8. `assets/icons/ui/seal_way_keystoned.png` — Luminous gilt-brass Dao seal (Keystoned Way badge).
  9. `assets/icons/ui/seal_way_mastered.png` — Imperial jade-and-gold Dao seal (Mastered Way badge).
  10. `assets/ui/ornaments/frame_portrait_hero.png` — Carved rosewood + antique-brass corner 9-slice portrait frame with bottom nameplate seam (`Sect`, `Character`, `Companion`).
  - *(Optional #11–#12 if art-gen budget allows: `assets/icons/ui/badge_quest_sect.png` silk-and-wax mission seal for Quests; `assets/icons/ui/badge_blueprint_scroll.png` painted scroll replacing flat red-ribbon blueprint in Market.)*
- **Wiring Handoff**: After visual QA approves the generated PNGs, a quick serial pass updates `assets/data/ui_symbols.json` pointers (`status_lock` → `badge_lock_brass`, `status_star` → `badge_star_dao`, `status_combat` → `badge_combat_jian`, plus new `medal_rank_1..3` & `seal_way_*` keys) so every screen inherits them immediately!

### Lane 2B — `SectWindow` Hero Alignment & Heraldry Overhaul (`02-sect-window.png`)
- **Owned Files (disjoint)**: `src/ui/windows/sect_window.gd`
- **Painted Assets Reused on Disk**: `assets/art/places/<seat_id>.webp`, `assets/portraits/` (Sect Head), `assets/ui/ornaments/seal_vermilion.png` & `seal_jade.png`, `assets/ui/ornaments/corner_flourish_brass.png`, `assets/icons/buildings/*.png` (21 painted halls), `assets/illustrations/great_projects/<id>_sN.png`, `assets/ui/plaques/plaque_wood.png` & `plaque_cinnabar.png`.
- **Changes**:
  - Add bottom-right **Sect Heraldry Seal + Tier/Path Ribbon** onto the Hero Banner (eliminating orphaned `"Great sect"` text).
  - Rebuild Head Block (`L728-846`) with `Illustrated.portrait_banner_row()`: `130×140` framed portrait + `28 px` docked dark-wood nameplate (`Doãn Ngọc Hành` + realm crest) beside `Seat` + localized `Path`/`Craft` pills + `Illustrated.responsive_stat_grid()` (`2×2` at `720p` / `4×1` at `1080p`: `Founded`, `Members`, `Treasury`, `Holds`) + `Seat Wonders & Facilities` clickable chip row (`Warding Wall IV`, halls with `icons/buildings/`).
  - Move `Holds` list + multi-line sect chronicle lore **full-width** underneath inside the same inset (`delta <= 24 px`, zero dead portrait void!).
  - Replace bare bottom links (`Character ›`, `Places ›`) and pale `Promote ↓` with carved rosewood/cinnabar plaques; localize leaked VI strings (`Trung lập`, `Trận sư`) via `loc.resolve_data()`.

### Lane 2C — `CharacterWindow` Contrast Fix, NPC Portrait Balance & Combat Density (`03`, `04`)
- **Owned Files (disjoint)**: `src/ui/windows/character_window.gd`
- **Painted Assets Reused on Disk**: `assets/icons/traits/*.png`, `assets/icons/wards/*.png` (17 painted wards for Ward Points / Ward Layer / Body Shield), `assets/icons/dao_do/game/` bronze `stat_*` medallions for Combat stats, `assets/ui/ornaments/corner_flourish_brass.png`.
- **Changes**:
  - **P0 Contrast Fix (`L2221-2290`)**: Replace `WoodLabel` + `Illustrated.BONE` on `HeaderMeta` (`Age`, `Rating`, lifespan warning) with `WindowUiHelpers.header_meta_bar(parent, &"paper")` (`INK`/`GILT` + `semantic_bad_paper()`).
  - Switch tab bar to `WindowUiHelpers.tab_strip()` (`R-3` unmistakable active tab).
  - **NPC Overview (`03`)**: Rebuild portrait + identity block via `Illustrated.portrait_banner_row()` so the 10-medallion trait strip spans **full-width underneath**, eliminating the `~70 px` dead void under `Ngũ Trấn Bắc`'s portrait.
  - **Combat Tab (`04`)**: Replace the 6 giant `300×62 px` empty beige boxes and flat `sym_*` stickers with a compact 3-column (or `44 px` horizontal) painted icon + right-aligned tabular number + micro-gauge strip using `assets/icons/wards/` & `dao_do` bronze `stat_*` medallions, bringing `Offence` above the fold at `1280×720`.

### Lane 2D — `CodexWindow` P0 Contrast Fix & Illustrated Entry Cards (`12-codex-window.png`)
- **Owned Files (disjoint)**: `src/ui/windows/codex_window.gd`
- **Painted Assets Reused on Disk**: `assets/portraits/beasts/family_*.webp` (8 Spirit Beast families), `assets/portraits/cast/` (Cast), `assets/icons/items/` & `assets/icons/trade_goods/` (Items, Herbs, Recipes), `assets/icons/techniques/` (Techniques), `assets/icons/ui/achievement_earned.png`, `assets/ui/ornaments/seal_jade.png` & `seal_vermilion.png`.
- **Changes**:
  - **P0 4× Contrast Fix (`L183, 188, 234-235, 299-300, 336-343`)**: Switch `CodexSummary`, `_count`, `CodexFooter` to `WindowUiHelpers.header_meta_bar(..., &"paper")` dark ink (`>= 4.5:1`), and replace both the cinnabar active tab and all 10 invisible bone-on-parchment inactive tabs with `WindowUiHelpers.tab_strip()` (`R-3`).
  - Collapse the bloated `~115 px` `BookHeader` into a single `36 px` `Illustrated.brass_section_header()` showing `Known · Seen · Total` pills on the right.
  - Upgrade every `Entry_*` row (`L411-509`) to `Illustrated.icon_entry_card()` binding real `44×44` painted art (`family_lynx_tiger.webp`, cast portraits, herbs, items, manuals, achievements) + `seal_jade` / `seal_vermilion` discovery badges so `>= 4` rich illustrated entries fit cleanly above the fold!

### Lane 2E — `The Way` & `Đạo Đồ` Visual Parity + Overlap/Search Fixes (`06`, `07`)
- **Owned Files (disjoint)**:
  - `src/ui/dao_do/dao_do_screen.gd`
  - `src/ui/dao_do/way_graph_view.gd`
  - `src/ui/dao_do/way_glimpse_modal.gd`
- **Painted Assets Reused on Disk**: `assets/icons/dao_do/game/di-sheet-0..3.webp` + `icons.json` (`frame_start`, `frame_notable`, `frame_keystone`), `assets/icons/arts/`, `assets/icons/techniques/`, `assets/ui/ornaments/watermark_bagua.png` (5% alpha).
- **Changes**:
  - **`WayGraphView` (`07`)**:
    - Left `WaySwitcher` (`L1090-1140`): Remove duplicate `"Glimpsed Ways"` header; render compact `68 px` `IconEntryCard` / `DaoWayBadge` (`36×36` painted Way medallion + `3 px` `way.accent` left stripe + painted state seal instead of `[Glimpsed]` + `3 px` progress bar with 20-pt capstone tick).
    - `WayHeader` (`L162-212`, `<= 104 px`): Left `56×56` `DaoWayBadge` + 3-line stack (**Identity + Category pill + Gloss** → **Italic `Đạo Ngôn`** → **Mechanical Pillar `dao.summary` + top 3 `theme_stats` pills**) + right Capstone progress pill + subtle `watermark_bagua.png` at 5% alpha; replace raw `◈` on `Capstones` button.
    - **Graph Canvas**: Reuse `DaoDoCanvas`'s packed `di-sheet-0..3.webp` atlas loader to stamp painted icons inside Start, Notable, and Capstone nodes (`frame_start` / `frame_notable` / `frame_keystone`), and dock `[-][+][Whole Way][My nodes]` strictly inside the canvas bottom-left without crossing the sidebar divider!
  - **`WayGlimpseModal`**: Replace `CATEGORY_SYMBOLS` (`L728-743`) with `64×64` `DaoWayBadge` medallions (`DaoWayIcons`, zero duplicates across the 5 offered cards) + 3-tier hierarchy (Crest → Name/Title → `Đạo Ngôn` → Framed `summary` + 5 Facet chips + Affinity).
  - **`DaoDoScreen` (`06`)**: Widen `_search.custom_minimum_size.x` (`L1210`) from `128 px` → `156 px` so `"Search (Ctrl+F)"` never truncates; pass bottom-left zoom bar & minimap `Rect2`s into node-card clamping (`R-9`) so `Fire Start` never collides with `Whole tree / My marks`; resolve raw `[hoa]` element token via `loc.resolve_data()` (`R-12`) and replace raw `◆` on Mastery badge.

### Lane 2F — `Event Card` & `GameMenu` Settings Polish (`17`, `18`)
- **Owned Files (disjoint)**:
  - `src/ui/windows/centre_window.gd`
  - `src/ui/windows/game_menu.gd`
- **Painted Assets Reused on Disk**: `DaoWayIcons` (`18 px` Way medallions for Event Card Way choice tags), `assets/ui/ornaments/divider_brass_filigree.png`.
- **Changes**:
  - **`centre_window.gd` (`17-event-card.png`)**: Fix leaked Vietnamese `"Chi tiết kiểm tra:"` in EN locale (`loc.t()`, `R-12`); swap `status_star`/`status_combat` Way/Branch tags to `DaoWayIcons` / carved badges (`R-2`/`R-8`); trim hero banner height `~16 px` in compact `1280×720` so Choice `4)` renders cleanly without mid-line clipping.
  - **`game_menu.gd` (`18-game-menu.png`)**: Remove all repetitive 14 px left-column pixel/clip-art row icons on Settings (`R-2`/`R-11`), keep crisp Literata labels + `divider_brass_filigree.png` section rules, add `8 px` separation between `Reset Seen Hints` and its toggle, and ensure `LANGUAGE & NOTIFICATIONS` header doesn't clip at the scroll edge.

### Wave 2 Gate
- Wire approved Wave 2A bespoke PNGs into `assets/data/ui_symbols.json` (serial 1-file commit).
- Run `python -I tools/run-tests-balanced.py tests/unit/ui/ --jobs 8`.
- **Mid-Campaign Live Capture + Round 2 Council Re-Critique**: Re-capture `02`, `03`, `04`, `06`, `07`, `12`, `17`, `18` and verify zero regressions before Wave 3!

---

## Wave 3 — Remaining 9 Windows Proportion, Eye-Candy & Density Sweep (6 Strictly Disjoint Parallel Lanes)

**Goal**: Bring every remaining screen (`Province`, `Inventory`, `Places`, `Market`, `Economy`, `Beasts`, `Quests`, `Rankings`, `Abode`) up to the `01`/`06`/`17` prestige standard with zero truncation, zero clipping, and `<= 35%` top chrome.

### Lane 3A — `ProvinceWindow` Responsive Stat Grid (`09-province-window.png`)
- **Owned Files (disjoint)**: `src/ui/windows/province_window.gd`
- **Changes**:
  - Replace narrow 4-across stat bar with `Illustrated.responsive_stat_grid(compact_cols := 2, wide_cols := 4, min_tile_w := 115.0)` — completely eliminates `Populati...`, `Main go...`, and `Linh Tuyến Th...` mid-word truncation at `1280×720`!
  - Bind the actual painted `assets/icons/trade_goods/<good>.png` icon for `Main good` instead of a flat 14 px glyph.
  - Switch the 5 tabs (`Overview`, `Places`, `Economy`, `Works`, `Modifiers`) to `WindowUiHelpers.tab_strip()` and replace raw `▸` on `Works`.

### Lane 3B — `InventoryWindow` Filter Row & Compact Split-Pane (`05-inventory.png`)
- **Owned Files (disjoint)**: `src/ui/windows/inventory_window.gd`
- **Changes**:
  - Consolidate category filter chips onto a single crisp horizontal row (no orphaned `Tài liệu` on row 2) with full locale parity (`R-12`: localize `Pháp bảo` / `Công pháp` / `Trận đồ` / `Đan dược` / `Tài liệu` in EN mode or show clean localized labels).
  - Brighten item tile icon presentation inside `rarity-framed` sockets (scale painted art up cleanly inside dark socket, keep rarity border crisp, prevent bottom-row clipping of `Canh Kim Kinh`).
  - Collapse or cleanly proportion the right `Selected` pane at `<= 640 px` compact width so `Lạc Thiết` doesn't clip behind locked tooltips.

### Lane 3C — `PlacesPanel` Carved Title Bar, Illustrated Tooltips & Action Bar (`08-places-panel.png`)
- **Owned Files (disjoint)**: `src/ui/windows/places_panel.gd`
- **Painted Assets Reused on Disk**: `assets/art/places/<id>.webp` (72 px vista header in tooltip), `assets/illustrations/great_projects/<id>_sN.png`, `assets/ui/ornaments/divider_brass_filigree.png`.
- **Changes**:
  - Ensure `PlacesPanel` renders the standard carved rosewood title bar matching all other Z6 windows (`R-3`/`R-11`).
  - Restructure the 650 px plain-text Place tooltip (`Thiên Xu Tông`) into **4 scannable visual bands**: **(1) 72 px Painted Place Vista Header** → **(2) Compact Stat Pill Strip** (`Great Seat · Danger 1 · Qi ×1.18 · 767 Known`) → **(3) Facilities & Wonders Row** (painted icon + stage pips) → **(4) Trimmed Spirit Vein / Direct Route Lore Inset** separated by `divider_brass_filigree.png` (`R-4`/`R-9`).
  - Fix bottom action bar (`Travel here`, `Details`, `Open Market`) overflow at `422 px` width and keep the `Here` badge inline (no orphan wrap).

### Lane 3D — `MarketWindow` & `EconomyWindow` Chrome Trim & Clipping Fix (`10`, `11`)
- **Owned Files (disjoint)**:
  - `src/ui/windows/market_window.gd`
  - `src/ui/windows/economy_window.gd`
- **Changes**:
  - **`market_window.gd` (`10`)**: Tighten top chrome padding (`<= 35%` height, `R-7`), unify tabs on `WindowUiHelpers.tab_strip()`, replace flat `sym_insect` / `sym_scroll` / `status_combat` stickers (`R-2`), clarify `"Plain"` button label (`loc.t()`), and tighten right-pane spacing by `~20 px` so the disabled read-only note below `Buy (94)` never clips.
  - **`economy_window.gd` (`11`)**: Tighten top chrome + right dossier spacing by `~24 px` so `WORLD OUTPUT` / `WORLD STOCK` cards render unclipped at `720p` and the first goods row (`Thái Dương Quả`) doesn't clip at the top scroll edge; replace flat green up-arrow / pink dossier pencil / raw `✦` with carved brass/painted badges (`R-2`).

### Lane 3E — `BeastsWindow` & `QuestsWindow` Rich Illustrated Cards (`13`, `14`)
- **Owned Files (disjoint)**:
  - `src/ui/windows/beasts_window.gd`
  - `src/ui/windows/quests_window.gd`
- **Painted Assets Reused on Disk**: `assets/portraits/beasts/`, `assets/icons/insects/`, `assets/art/places/<dest_id>.webp`, `assets/icons/hud/res_linh_thach.png`, `assets/ui/ornaments/watermark_bagua.png` (6% alpha).
- **Changes**:
  - **`beasts_window.gd` (`13`)**: Eliminate the 65% empty horizontal void on `Báo Hổ` cards by placing framed companion stats + loyalty/vitality progress bars on the right half (or 2-column roster grid); fix `"Pack Res"` truncation; replace flat cartoon beetle, pink heart, and raw `●`/`◇` dots with painted icons/badges (`R-2`/`R-4`); unify tabs on `WindowUiHelpers.tab_strip()`.
  - **`quests_window.gd` (`14`)**: Unify tabs on `WindowUiHelpers.tab_strip()` (removing cinnabar active tab + frameless inactive tabs, `R-3`); tighten active quest card height (`~220 px` so 2 quests scan cleanly); anchor each quest card to a `36×36` framed destination vista (`assets/art/places/`) + `res_linh_thach.png` reward pill + subtle 6% `watermark_bagua.png`; localize leaked VI (`Tạp vụ`, `SỰ KIỆN`, `Giao nộp`) and replace raw `"200 LT"` (`R-12`).

### Lane 3F — `RankingsWindow` Podium & `AbodeScreen` Compact Strip / Anti-Redundancy (`15`, `16`)
- **Owned Files (disjoint)**:
  - `src/ui/windows/rankings_window.gd`
  - `src/ui/windows/abode_screen.gd`
- **Painted Assets Reused on Disk**: `assets/icons/ui/medal_rank_1_gold.png` / `2_silver` / `3_bronze` (from Wave 2A), `assets/ui/ornaments/crest_socket_realm.png`, `assets/icons/symbols/realm_*.png`, `assets/icons/trade_goods/` & `assets/icons/items/` (actual planted herbs), `assets/icons/buildings/gathering_array.png` & `alchemy_hall.png`, `assets/ui/ornaments/seal_jade.png`.
- **Changes**:
  - **`rankings_window.gd` (`15`)**: Move `Realm` dropdown inline beside `Search names...` + `Jump to me` (+2 visible rows, `R-7`); add compact **Top-3 Podium Banner** (gold/silver/bronze `medal_rank_*` crests + `36 px` `crest_socket_realm` portraits) + crisp pinned `"Your Rank"` pill; remove repetitive 12 px `×` Power dot on every row (keep single column header icon) and replace raw `★` (`R-2`).
  - **`abode_screen.gd` (`16`)**: Collapse the 4 oversized `2×2` KPI boxes (`Grade I`, `Slots 0/2`, `Rent`, `Density`) into one sleek `52 px` 4-column brass KPI strip (`R-7`, saving `~100 px` vertical space!); switch tabs to `WindowUiHelpers.tab_strip()` using `icons/buildings/` art; render each Spirit Field plot with the **actual planted herb's painted icon** (`assets/icons/trade_goods/` / `items/`) + growth progress bar + `seal_jade` Ripe badge; enforce `R-10` Single-Source Lock (top away banner once + compact disabled `[🔒 Harvest]` button per plot — eliminating triple-redundant lock text!).

### Wave 3 Gate
- Run full UI & localization test suite: `python -I tools/run-tests-balanced.py tests/unit/ui/ tests/integration/ --jobs 8`.
- Run `crawl_ui` automated audit (strictly **0 findings** across `1280×720` and `1920×1080`, `en` and `vi`).

---

## Wave 4 — Live 18-Screen Verification, Council Re-Critique & Polish Closeout

**Goal**: Capture fresh live screenshots of ALL 18 baseline views under `production/qa/evidence/uiux-council-2026-12-13/after/`, run the 4-seat Council Round 2 side-by-side visual sign-off, fix any remaining P1/P2 nits, and archive final evidence.

### Before / After 18-Screen Verification Checklist

| # | Screenshot | Baseline Defect(s) Verified | Must Pass in `after/` Capture (`1280×720`) |
|---|---|---|---|
| `01` | `01-hud-map.png` | Benchmark (`9.0/10`); check zero regressions + map-mode pill icon cleanliness | Crisp carved top bar, medallions, cinnabar End Turn, clean alert grouping |
| `02` | `02-sect-window.png` | Portrait void (`~100 px`), narrow KPI boxes, missing heraldry seal, bare footer links, VI leak | `PortraitBannerRow` flush (`delta <= 24 px`), banner seal/ribbon, `2×2` KPIs + Wonders row, full-width lore, carved footer buttons, EN-clean |
| `03` | `03-character-overview.png` | **P0 ghost `Age`/`Rating`**, faint active tab, NPC portrait void | `>= 4.5:1` dark-ink `Age`/`Rating`, unmistakable gold-lit active tab, full-width trait medallions below portrait (zero void) |
| `04` | `04-character-combat.png` | **P0 ghost `Age`/`Rating`**, 6 giant sparse boxes, flat `sym_*` stickers | Compact painted ward/stat rows using `icons/wards/` & `dao_do` medallions; `Offence` visible above the fold |
| `05` | `05-inventory.png` | ~40% blank tooltip tail, orphan `Tài liệu` tab row, mixed VI/EN filters, squeezed side pane | Shrink-wrapped tooltip (`<= 24 px` tail), single-row localized filter strip, crisp rarity tiles, zero clipping |
| `06` | `06-dao-do.png` | Tooltip collides with zoom bar, `"Search (Ctrl+"` clipped, raw `[hoa]` & `◆` | Tooltip cleanly clamped above zoom bar, full `"Search (Ctrl+F)"`, localized element tag, painted mastery badge |
| `07` | `07-the-way-graph.png` | Bare text Way switcher, `[Glimpsed]` brackets, hollow graph circles, missing `summary`, zoom bar crosses divider | Painted `DaoWayBadge` medallions in switcher & header, italic `Đạo Ngôn` + `dao.summary`, painted atlas medallions on graph Start/Notables/Capstones, zoom bar inside canvas |
| `08` | `08-places-panel.png` | 650 px plain-text tooltip wall, missing carved title bar, clipped `Open Market` | Carved title bar, illustrated Place tooltip (72 px vista + stat strip + Wonders + trimmed lore), unclipped bottom bar |
| `09` | `09-province-window.png` | `Populati...`, `Main go...`, `Linh Tuyến Th...` truncation, raw `▸` | `2×2` responsive stat grid with **zero `...` truncation**, painted `trade_goods` icon, unified tab strip |
| `10` | `10-market-window.png` | Clipped read-only line at bottom, flat beetle/scroll stickers, cryptic `Plain` button | Unclipped refusal note, painted icons, unified tab strip, clear localized toggle, `<= 35%` top chrome |
| `11` | `11-economy-window.png` | Top row & bottom `WORLD OUTPUT`/`STOCK` clipped, flat arrow/pencil/`✦` | Both top list row and bottom dossier KPI cards unclipped, painted badges, zero raw `✦` |
| `12` | `12-codex-window.png` | **P0 4× ghost text**, cinnabar active tab, `115 px` header, bare text `Lynx & Tiger` | `>= 4.5:1` dark-ink header/tabs/footer, unified rosewood tabs, `36 px` section header, `44×44` painted `family_lynx_tiger.webp` + discovery seals (`>= 4` cards visible) |
| `13` | `13-beasts-companions.png` | 65% empty card width, `"Pack Res"` clipped, flat beetle/heart + `●`/`◇` | Balanced companion card with stats/loyalty bar, full label, painted icons, unified tabs |
| `14` | `14-journal-quests.png` | Cinnabar/frameless tabs, giant 320 px card, VI leaks, raw `200 LT`, flat badges | Unified rosewood tabs, compact illustrated quest cards (destination vista + `res_linh_thach`), EN-clean |
| `15` | `15-rankings-window.png` | Lonely dropdown row, missing Podium, raw `★`, repetitive 12 px `×` dots | Inline Realm+Search bar (+2 rows), Top-3 gold/silver/bronze Podium banner with `crest_socket_realm`, clean Power column |
| `16` | `16-abode-screen.png` | 150 px `2×2` KPI bloat, triple-redundant `Locked` noise, generic plot icons | Single `52 px` 4-col KPI strip, unified tabs, actual planted herb art + growth bar + `seal_jade` Ripe, single away banner + compact disabled `[🔒 Harvest]` |
| `17` | `17-event-card.png` | Leaked `"Chi tiết kiểm tra:"`, 1-bit `status_*` stamps, choice `4)` half-clipped | EN-clean breakdown label, painted `DaoWayIcons` / carved badges, all 4 choices cleanly framed |
| `18` | `18-game-menu.png` | 16+ repetitive 14 px pixel stamps, cramped `Reset Seen Hints`, bottom divider clip | Clean typographic two-column Settings (`R-11` zero row icon spam), `divider_brass_filigree` headers, clean spacing & scroll |

### Additional Automated & Multi-Resolution Gates (Wave 4)
- Re-verify `02`, `03`, `06`, `07`, `09`, `12` at **`1920×1080` (`100%` and `150%` `UiScale`)** to confirm `ResponsiveStatGrid` expands `2×2` → `4×1` cleanly and `PortraitBannerRow` stays within `<= 24 px`.
- Run `en_PSEUDO` (`+40%` expansion) and `vi` locale spot-check (`ADR-0010`).
- Run `python -I tools/run-tests-balanced.py --all --jobs 8` (100% green, zero skipped tests).
- Council Round 2 side-by-side critique by all 4 specialist seats (`@ux-art-director`, `@ui-systems-architect`, `@game-hud-strategist`, `@player-playtester`) → final sign-off report under `production/qa/uiux-council-2026-12-13/`.
