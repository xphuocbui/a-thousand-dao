# UX Spec: World & Regional Economy Ledger (`EconomyWindow`)

> **Template**: UX Spec
> **Status**: **Approved 2026-12-04** (Independent Round 2 `/ux-review`: `0` blocking; review log `design/ux/reviews/economy-window-review-log.md`; synced to shipped `src/ui/windows/economy_window.gd` + `src/gameplay/session/query_economy.gd`)
> **Author**: ux-designer
> **Last Updated**: 2026-12-04
> **Journey Phase(s)**: Mid-Season Free Actions — Continent Trade-Good Surveying, Regional Arbitrage Discovery, Market & Trade-Link Inspection
> **Screen / Flow Name**: `EconomyWindow` (`kind: "economy"`, HUD Z6 Side Panel with History via `WindowHost`)
> **Platform Target**: PC (Steam / Epic — Keyboard + Mouse primary; Gamepad Partial; Touch None)
> **Accessibility Tier**: Standard + Reduced Motion + AccessKit menu/panel screen-reader support + Tooltip Timing (`design/accessibility-requirements.md`, committed 2026-11-22; 2026-12-01 Art Bible §7.11 type-scale ruling applied)
> **Source GDDs**: `design/gdd/trade-goods.md` (`#45`, Formula C regional specialties, raw goods & scarcity), `design/gdd/regional-economy-trade.md` (`#43`, regional markets, `mk_links` directional flows, class pricing & market access), `design/gdd/provinces.md` (`#48`, 705 fixed provinces, settlement production & main goods)
> **Related ADRs**: `ADR-0005` (TooltipLayer), `ADR-0006` (GameSession Facade / Pure-Peek), `ADR-0010` (String Externalization, `LocaleFormat` & `TextNorm`), `ADR-0012` (Data-Driven Config), `ADR-0013` (StatSheet & Breakdown), `ADR-0014` (World Scale & `_read_cache`)
> **Related UX Specs**: `design/ux/hud.md`, `design/ux/province-panel.md`, `design/ux/market-window.md`, `design/ux/interaction-patterns.md`, `design/accessibility-requirements.md`
> **Patterns used** (`design/ux/interaction-patterns.md`): `Side panel with history`, `Window sizes`, `Sticky header and pinned action bar`, `Tab bar`, `Wood ground and parchment inset`, `Icon tile`, `Grid item`, `Button (Primary / Secondary / Destructive / Link)`, `Toggle`, `Dropdown / Select`, `Input field`, `Searchable list`, `List item`, `Scroll container`, `State pill`, `Nested lockable tooltip`, `Escape / Cancel`, `Look-only lock` (read-only immunity)
> **Visual Direction**: Rosewood Campaign Table (`design/art/art-bible.md` §§1–4, 7.10–7.12, 7.15) — carved rosewood (`#2A1A12` / `#462B1B`), antique brass (`#C9A25A` on wood only), gilt (`#5E4316` on parchment), Xuan parchment (`#E3D4AE` / `#EFE9D8`), iron-gall ink (`#2B2118`), cinnabar seal bar (`#84191B`), and backgroundless `128×128` RGBA trade-good cutouts.

---

## 1. Purpose & Player Need

The continent contains `36` catalogued raw trade goods (`11` Spirit Herbs + `25` Materials across `9` raw rarity-band classes: `herb1..3`, `ore1..2`, `beast1..2`, `special1..2`) distributed across `705` fixed provinces (`468` settlement + `237` wilderness) and all active regional markets (`mk:*`). Before `EconomyWindow`, spotting major supply hubs, comparing regional price multipliers (`min_market` vs `max_market`) for trade arbitrage, or checking which regions qualify for a Formula C regional specialty required opening provinces one by one.

> **The player arrives wanting to** survey all `36` raw trade goods and all regional markets in one grand-strategy ledger — filtering by kind or regional specialty, searching in English or Vietnamese (with or without diacritics), comparing regional price spreads and trade-corridor flows, and jumping straight to top-producing provinces or inspected markets in `0` seasons with zero state mutation.

**Design invariants:**
- **Strictly read-only (`ADR-0006`):** Built exclusively from `GameQuery.economy_view(s)` deep copies; emits zero `action_requested` mutations and leaves `WorldDB`, `session.rng`, and turn state bit-identical.
- **Zero opaque icon boxes:** Every trade-good and class icon renders backgroundless directly on parchment/rosewood via `EconomyWindow.load_icon_texture()` (`ResourceLoader` + unimported-PNG `Image.load_from_file` mipmapped fallback cache).
- **100% localized & locale-formatted (`ADR-0010`):** All UI chrome, headings, badges, tooltips, numbers, multipliers, percentages, and weights route through dependency-injected `loc.t()` and `loc.fmt` (`LocaleFormat`); zero static `Loc.t()`, bare `tr()`, or built-in `Control.tooltip_text`.

---

## 2. Player Context on Arrival

Players open `EconomyWindow` during **Mid-Season Free Actions** (or while planning a multi-season travel/trade route before pressing `End turn`):

1. **Trade-route & arbitrage planning (from Map / HUD Z2 `EconomyButton` or `E`):** The player wants to spend `0` seasons checking which raw goods carry the highest regional price spread (`min_market` → `max_market`), which regions are cheap vs scarce, and where active trade corridors (`Export ↑` / `Import ↓` / `Balanced ←→`) flow before committing seasons to travel.
2. **Crafting-input sourcing (from `ProvinceWindow` `P3 Economy`):** While inspecting a province's `TradeGoodRow_<gid>`, `SecondaryGoodBtn_<sid>`, or `OpenWorldEconomyBtn`, the player wants to see where else that specific herb, ore, beast part, or special catalyst is produced across the continent and whether it is a regional specialty.
3. **Market comparison (from `MarketWindow` `MarketWorldEconomyBtn`):** While browsing local shop prices in `MarketWindow`, the player wants to compare their current regional market's class price indices, top produced goods, specialties, and open trade links against neighboring markets.
4. **History return (from `WindowHost` Back/Forward or season-end refresh):** After jumping from `GoodDossier` → `ProvinceWindow` (to inspect a top-producing province's access/buildings) and pressing `<` (`Alt+←`), the player expects to land back on their ledger without losing context, and expects season-end `WindowHost.refresh()` to preserve their active tab, selected good, filters, and scroll position.

---

## 3. Navigation Position

### 3.1 Screen Hierarchy

```text
MapScreen (HUD Z1–Z5 + Painted Continent Map)
 └── WindowHost (HUD Z6 Side Panel with History, history_max = 20)
      ├── EconomyWindow (kind: "economy")
      │    ├── Sticky Header: SummaryStrip + TabBar (+ GoodsToolbar on "goods" tab)
      │    ├── Tab 1: "goods" (Trade Goods Ledger)
      │    │    ├── Body Scroll: GoodsListBox (36 filtered rows)
      │    │    └── Side Scroll: GoodDossier (Hero, 2×2 Metrics, Top Provinces, Market Prices, Crafting Uses)
      │    │         ├── Click ProvJump_<pid> ──► WindowHost.open("provinces", pid, "") [ProvinceWindow]
      │    │         └── Click MarketPriceRow_<mid> ──► In-place switch to Tab 2 focused on MarketCard_<mid>
      │    └── Tab 2: "markets" (Regional Markets Directory)
      │         └── Body Scroll: RegionalMarketsList (MarketCard_<mid> stack)
      │              ├── Click MarketGood_* / MarketSpec_* ──► In-place switch to Tab 1 focused on good_id
      │              └── Click TradeLink_<m1>_<m2> ──► In-place focus & scroll to MarketCard_<other_id>
      ├── ProvinceWindow (kind: "provinces") ──► deep-links into EconomyWindow ("good:<id>" or market_id + main_item_id)
      └── MarketWindow (kind: "market") ──────► deep-links into EconomyWindow (market_id)
```

### 3.2 Host Sizing, Z-Order & `EscRouter` Integration

- **Host:** `WindowHost` (`src/ui/windows/window_host.gd`), HUD Z6 left-anchored side panel (`history_max = 20`; live map remains visible on the right).
- **Width (`EconomyWindow.desired_width_px(viewport_w)`):**
  - Narrow (`480 <= viewport_w < 1100`): **`clampf(viewport_w - 32.0, 340.0, 740.0)`**
  - Compact (`compact == true` or `1100 <= viewport_w < 1500`, including `1280×720` @ `100%` and `1920×1080` @ `150%`): **`clampf(viewport_w * 0.72, 660.0, 820.0)`** (`820 px` at `1280×720`)
  - Desktop (`>= 1500` layout px, `compact == false`, e.g., `1920×1080` @ `100%`): **`880 px`** (`WindowHost` fallback share `0.68`).
- **Pinned Side Pane (`use_side`):** `410 px` desktop (`>= 1500 px`), `320 px` compact (`< 1500 px`) on `"goods"` tab; disabled (`0 px`, hidden) on `"markets"` tab.
- **Bottom Action Bar:** `hide_empty_bar() -> true` (reclaims `~16 px` vertical space since `EconomyWindow` has zero mutating actions).
- **Z-Order & `Esc` Unwind:** Sits at HUD Z6 below Z7 covering modals and `TooltipLayer` (topmost `CanvasLayer`). `Esc` routes through `EscRouter.pick()` → closes active tooltip level first → calls `EconomyWindow.cancel_inline()` (respecting IME composition, then search clear/blur) → closes `WindowHost` and returns focus to `_opener`.
- **Look-Only Lock (`locked == true`):** When a blocking event awaits an answer, `WindowHost` passes `is_locked = true`. Because `EconomyWindow` has **zero mutating actions**, every read-only tab switch, filter, search, sort, tooltip, and cross-link stays fully operable with no `LockBadge` needed.

---

## 4. Entry & Exit Points

### 4.1 Entry Table

| Entry Source | Trigger | Parameters Passed | Resulting Initial State |
|---|---|---|---|
| **Map HUD Z2 `EconomyButton`** | Click / `Enter` / `Space` / Gamepad `A` | `open("economy", "", "")` | Toggles `EconomyWindow` on active tab (`"goods"` default, sort `"output"`), focus on `EconomySearch` (`"goods"`) or first chip (`"markets"`). |
| **Keyboard Hotkey `E`** | Rebindable `ui_open_economy` (when text input inactive) | `_toggle_window("economy", econ_btn)` | Same as `EconomyButton`; pressing `E` again while `EconomyWindow` is active closes it and restores focus. |
| **`ProvinceWindow` (`OpenWorldEconomyBtn`)** | Click / `Enter` on `P3 Economy` header button | `open_requested("economy", market_id, main_item_id)` | If `main_item_id` is non-empty and matches a known good, opens `"goods"` on `main_item_id` and records `_focused_market_id = market_id`; if `main_item_id == ""` and `market_id != ""`, opens `"markets"` focused on `MarketCard_<market_id>`; if both empty (unattached/empty province), opens `"goods"` default. |
| **`ProvinceWindow` (`TradeGoodRow_<gid>` / `SecondaryGoodBtn_<sid>`)** | Click / `Enter` on named good row or secondary chip | `open_requested("economy", "good:" + gid, "")` | Opens `"goods"` tab on `gid`, auto-clears any conflicting kind/specialty/search filter (`_ensure_good_not_filtered_out`), and scrolls `GoodRow_<gid>` into view. |
| **`MarketWindow` (`MarketWorldEconomyBtn`)** | Click / `Enter` on `"World Economy ›"` button | `open_requested("economy", market_id, "")` | Opens `"markets"` tab focused on `MarketCard_<market_id>` and scrolls card heading into view. |
| **`WindowHost` History (`<` / `>`)** | Click `[<]` / `[>]` or `Alt+←` / `Alt+→` | Restores `{kind: "economy", subject, section}` | Re-opens `EconomyWindow` from `WindowHost` history stack (up to `20` steps). |

### 4.2 Exit Table

| Exit Trigger | Behavior | Focus Destination |
|---|---|---|
| **`[×]` Close Button** (frame header) | Closes `WindowHost` immediately (`visible = false`), clears active tooltips. | Restores focus to `_opener` (`EconomyButton` or last map/HUD opener; fallback `End turn`). |
| **`Esc` / Gamepad `B`** (when search empty & unfocused, no open tooltip) | `cancel_inline()` returns `false` → `WindowHost.close_panel()`. | Restores focus to `_opener`. |
| **`E` Hotkey** (while `EconomyWindow` visible & text input unfocused) | `MapScreen._toggle_window("economy")` closes `WindowHost`. | Restores focus to `_opener`. |
| **Click `ProvJump_<pid>`** (in `GoodDossier`) | Emits `open_requested("provinces", str(pid_i), "")` → `WindowHost` pushes `ProvinceWindow` onto history stack. | `ProvinceWindow.first_focus()`. |
| **Click `[<]` History Back** | Steps backward in `WindowHost` history (e.g., back to `ProvinceWindow` or `MarketWindow`). | Previous window's `first_focus()`. |
| **Open another Z2 window (`C`, `I`, `R`, `S`, `V`, `J`, `K`, `N`, `P`, `D`, `A`, `X`)** | `WindowHost` switches active panel (pushing history) or `FullScreenHost` covers Z6. | Newly opened window's `first_focus()`. |

### 4.3 Deep-Linking Resolution Contract (`_apply_focus_state`)

`WindowHost` calls `set_pending_focus(target, sub)` before `show_view(v, section, is_locked)`; in-window cross-links call `select_focus(target, sub)`:
1. If `target == ""` and `sub != ""`, promotes `sub` into `target` (handling unattached provinces where `market_id == ""` and `main_item_id != ""`).
2. `target.begins_with("good:")` → switches to `"goods"`, sets `_selected_good_id = gid`, auto-clears conflicting kind/specialty/search filters.
3. `target == "goods"` → switches to `"goods"` (optionally focusing `sub` if it matches a known good).
4. `target == "markets"` → switches to `"markets"` (optionally recording `_focused_market_id = sub`).
5. `target` is a known `market_id` or starts with `"mk:"` → sets `_focused_market_id = target`; if `sub` names a known good (`sub` or `"good:" + gid`), opens `"goods"` on that good while preserving `_focused_market_id`; otherwise opens `"markets"` scrolled to `MarketCard_<target>`.
6. Bare known `good_id` in `target` → opens `"goods"` on `target`, clearing conflicting filters.

---

## 5. Layout Specification

### 5.1 ASCII Wireframe — `1920×1080` Desktop (`880 px` wide, `Trade Goods` Tab)

*(Consistent with `EconomyWindow.sample_view()` with `Thiên Hỏa Tinh` selected.)*

```text
┌─────────────────────────────────────────────────────────────────────────────────────────────────┐
│ [<] [>]  World Economy · Trade Goods · Year 1001                                            [×] │ ← E1 Frame
├─────────────────────────────────────────────────────────────────────────────────────────────────┤
│ ┌─ E2 SummaryStrip (4-col GridContainer, Illustrated.tile 120 px min) ────────────────────────┐ │
│ │ [WORLD OUTPUT]        [MARKETS & LINKS]     [SPECIALTIES]         [YOUR MARKET]             │ │
│ │ 1,360 LT              2 Markets             1 Active              Trung Châu                │ │
│ │ 4 / 4 goods active    1 active trade links  Regional signature    104% avg index            │ │
│ └─────────────────────────────────────────────────────────────────────────────────────────────┘ │
│ [■ Trade Goods (36)]  [ Regional Markets (9) ]                                                  │ ← E3 TabBar
│ (All) ([ic] Herbs) ([ic] Ore) ([ic] Beast) ([ic] Special)  [✦ Specialties Only]                 │ ← E4 KindFilterRow
│ [Search goods by name, id, element...                  ] [Sort: Output ▾]          36 / 36      │ ← E4 SearchSortRow
├───────────────────────────────────────────────────┬─────────────────────────────────────────────┤
│ GOODS LEDGER (36) (E5 body scroll)                │ GOOD DETAIL DOSSIER (E6 side: 410 px)       │
│ ┌───────────────────────────────────────────────┐ │ ┌──[64×64]──┐ Thiên Hỏa Tinh                │
│ │ [32px] Ngưng Khí Thảo              510 LT     │ │ │ cutout    │ [Special 2] [Cực (5)]         │
│ │        Herb · Phàm (1) · Mộc    0.95× · 310   │ │ └───────────┘ [Element: Hỏa]                │
│ │ [32px] Xích Đồng                   420 LT     │ │               [✦ Regional Specialty]        │
│ │        Ore · Phàm (1) · Kim     0.88× · 280   │ │ Base value: 420 LT · Weight: 1.5            │
│ │ [32px] Yêu Đan                     290 LT     │ │ Specialty regions: Bắc Minh                 │
│ │        Beast · Hạ (2) · Hỏa     1.24× · 85    │ │ ┌─────────────────┬───────────────────────┐ │
│ │▌[32px] Thiên Hỏa Tinh [✦ Spec.]    140 LT     │ │ │ WORLD OUTPUT    │ WORLD STOCK           │ │
│ │▌       Special · Cực (5) · Hỏa  1.46× · 22    │ │ │ 140 LT          │ 180 LT                │ │
│ └───────────────────────────────────────────────┘ │ │ 1 producing reg │ Avg index 1.38×       │ │
│  (▌ = 4 px left #84191B SelectedSealBar           │ ├─────────────────┼───────────────────────┤ │
│       + #5E4316 gilt border on #DFCCA0)           │ │ LOCAL PRICE     │ ARBITRAGE             │ │
│                                                   │ │ 1.46× (613.2 LT)│ +30% spread           │ │
│                                                   │ │ Scarcity 1.32×  │ Bắc Minh (1.12×) →    │ │
│                                                   │ │ · Stock 22 LT   │ Trung Châu (1.46×)    │ │
│                                                   │ └─────────────────┴───────────────────────┘ │
│                                                   │ TOP PRODUCING PROVINCES                     │
│                                                   │  [Xích Viêm Khẩu [Main Good]      140 LT ›] │
│                                                   │   Bắc Minh · Băng Tâm Các                   │
│                                                   │ REGIONAL MARKET PRICES                      │
│                                                   │  Market        Index  Unit   Stock  Supply  │
│                                                   │  [Bắc Minh     1.12×  470.4  110    140   ] │
│                                                   │  ▌Trung Châu ✦ 1.46×  613.2   22      0   ] │
│                                                   │ CRAFTING USES                               │
│                                                   │  [High-Tier Catalysts] [Artifacts (T1–T5)]  │
└───────────────────────────────────────────────────┴─────────────────────────────────────────────┘
```

### 5.2 ASCII Wireframe — `1920×1080` Desktop (`880 px` wide, `Regional Markets` Tab)

*(Side pane hidden; full body scroll of `MarketCard_<mid>` cards.)*

```text
┌─────────────────────────────────────────────────────────────────────────────────────────────────┐
│ [<] [>]  World Economy · Regional Markets · Year 1001                                       [×] │ ← E1 Frame
├─────────────────────────────────────────────────────────────────────────────────────────────────┤
│ [E2 SummaryStrip — 4 tiles sticky above tabs]                                                   │
│ [ Trade Goods (36) ]  [■ Regional Markets (9)]                                                  │ ← E3 TabBar
├─────────────────────────────────────────────────────────────────────────────────────────────────┤
│ E7 RegionalMarketsList (full-width body scroll; side pane disabled)                             │
│ ┌─────────────────────────────────────────────────────────────────────────────────────────────┐ │
│ │ Trung Châu  [You are here]                                       (2 px #5E4316 gilt border) │ │
│ │ Held by Thanh Vân Tông                                                                      │ │
│ │ [18 provinces] [91% access] [760 LT output] [104% price index]                              │ │
│ │ TOP PRODUCED GOODS                                                                          │ │
│ │  [[24px] Ngưng Khí Thảo  290 LT]  [[24px] Xích Đồng  240 LT]                                │ │
│ │ CLASS PRICE INDICES                                                                         │ │
│ │  [[20px] 0.95×] [[20px] 1.02×] [[20px] 1.15×] [[20px] 0.92×] … (9 classes herb1..special2)  │ │
│ │ ACTIVE TRADE LINKS (1)                                                                      │ │
│ │  [Bắc Minh · Export ↑ 195 LT]                                                               │ │
│ └─────────────────────────────────────────────────────────────────────────────────────────────┘ │
│ ┌─────────────────────────────────────────────────────────────────────────────────────────────┐ │
│ │ Bắc Minh                                                                                    │ │
│ │ Held by Băng Tâm Các                                                                        │ │
│ │ [14 provinces] [84% access] [600 LT output] [111% price index]                              │ │
│ │ TOP PRODUCED GOODS                                                                          │ │
│ │  [[24px] Yêu Đan  160 LT]  [[24px] Thiên Hỏa Tinh  140 LT]                                  │ │
│ │ REGIONAL SPECIALTIES                                                                        │ │
│ │  [[22px] ✦ Thiên Hỏa Tinh]                                                                  │ │
│ │ CLASS PRICE INDICES   [[20px] 1.12×] [[20px] 1.08×] …                                       │ │
│ │ ACTIVE TRADE LINKS (1)                                                                      │ │
│ │  [Trung Châu · Import ↓ 195 LT]        (Season 0 flow 0 displays: [Trung Châu · Idle (Turn 0)])│
│ └─────────────────────────────────────────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────────────────────────────────────────┘
```

### 5.3 Compact Layout Adaptation (`compact == true` / `<= 1500 px`, incl. `1280×720`)

- **Window Width:** `desired_width_px(1280) = 820 px`; narrow (`< 1100 px`) clamps to `clampf(viewport_w - 32.0, 340.0, 740.0)`.
- **Sticky Header (`E2 SummaryStrip`):** Switches from `4`-column `Illustrated.tile` grid to a single-row **`38 px` `HBoxContainer`** of `_make_compact_summary_pill` cards (`20×20` icon + label + value, with full secondary note preserved in `TooltipLayer` and `accessibility_name`) so header chrome never crowds the `720p` ledger. Header vertical spacing tightens from `6 px` to `4 px`.
- **Toolbar (`E4 GoodsToolbar`):** `KindFilterRow` (`HFlowContainer`) wraps category pills and `SpecialtiesToggle` cleanly at `>= 32 px` height without horizontal scroll.
- **Dossier (`E6 GoodDossier`):** `side` pane narrows from `410 px` to **`320 px`**; `MarketPricesTable` tightens column widths (`Index: 46 px`, `Unit: 52 px`, `Stock: 48 px` vs desktop `54 / 58 / 56 px`) and **hides `ColSupplyHeader` & the `Supply` column** (`if not compact`) so market rows never clip or scroll horizontally (`Supply` remains readable inside each row's `TooltipLayer` card).

### 5.4 Layout Zones

| Zone | Node / Area | Position | Sticky / Scroll | Purpose |
|---|---|---|---|---|
| **E1** | `WindowHost` Frame (`[<] [>] Title [×]`) | Top bar | Sticky | History navigation, dynamic localized title (`World Economy · <Tab> · Year <N>`), close control. |
| **E2** | `SummaryStrip` (`header`) | Below E1 | Sticky | 4 macro metrics (`World Output`, `Markets & Links`, `Specialties`, `Your Market`); collapses to `38 px` pill strip in compact mode. |
| **E3** | `TabBar` (`header`) | Below E2 | Sticky | Top-level domain switch: `Trade Goods (36)` and `Regional Markets (N)`. |
| **E4** | `GoodsToolbar` (`header`, `"goods"` tab only) | Below E3 | Sticky | `KindFilterRow` (`5` kind pills + `SpecialtiesToggle`) and `SearchSortRow` (`EconomySearch`, `EconomySort`, `EconomyMatchCount`). |
| **E5** | `GoodsListBox` (`body` in `scroll`, `"goods"` tab) | Left column | Vertical scroll (`SCROLL_MODE_SHOW_NEVER` horizontal) | Filterable, sortable list of all `36` raw trade goods (`GoodRow_<gid>`). |
| **E6** | `GoodDossier` (`side` in `_side_scroll`, `"goods"` tab) | Right pane (`410` / `320 px`) | Independent vertical scroll | Selected good hero (`64×64`), badges, `2×2` metrics, `TopProvincesList`, `MarketPricesTable`, `CraftingUsesChips`. |
| **E7** | `RegionalMarketsList` (`body` in `scroll`, `"markets"` tab) | Full body width | Vertical scroll | Vertical stack of `MarketCard_<mid>` cards with stats, top goods, specialties, class indices, and trade links. |

### 5.5 Component Inventory

| Component | Control / Node Name | Zone | Interactive | Pattern Library Reference (`interaction-patterns.md`) |
|---|---|---|---|---|
| Host back / forward / close | `_back`, `_fwd`, `_close` | E1 | Yes | `Side panel with history`, `Button (Secondary)` |
| Summary metric tiles / compact pills | `SummaryWorldOutput`, `SummaryMarkets`, `SummarySpecialties`, `SummaryPlayerMarket` | E2 | Focusable + Tooltip | `Icon tile`, `Grid item`, `Nested lockable tooltip` |
| Domain tab buttons | `Tab_goods`, `Tab_markets` | E3 | Yes | `Tab bar`, `Button (Secondary)`, `Nested lockable tooltip` |
| Kind filter pills | `Filter_all`, `Filter_herb`, `Filter_ore`, `Filter_beast`, `Filter_special` | E4 | Yes | `Toggle`, `Searchable list`, `Nested lockable tooltip` |
| Specialties filter toggle | `SpecialtiesToggle` | E4 | Yes | `Toggle`, `Searchable list`, `Nested lockable tooltip` |
| Diacritic-insensitive search field | `EconomySearch` (`LineEdit`) | E4 | Yes | `Input field`, `Searchable list`, `Escape / Cancel`, `Nested lockable tooltip` |
| Sort selector | `EconomySort` (`OptionButton`) | E4 | Yes | `Dropdown / Select`, `Nested lockable tooltip` |
| Live match counter | `EconomyMatchCount` (`Label`, `LIVE_POLITE`) | E4 | Read-only (AccessKit live) | `Searchable list` |
| Trade good row | `GoodRow_<gid>` (`Button`, `>= 48 px` tall) | E5 | Yes | `List item`, `State pill` (`SpecialtyBadge`), `Nested lockable tooltip` |
| Dossier hero & badges | `DossierHeroIcon` (`64×64`), `DossierTitle`, `SpecialtyRegionsLabel` | E6 | Read-only | `Wood ground and parchment inset`, `State pill` |
| Dossier `2×2` metric wells | `DossierMetrics` (`GridContainer`) | E6 | Read-only | `Grid item`, `Wood ground and parchment inset` |
| Top producing province jump | `ProvJump_<pid>` (`Button`, `>= 36 px` tall) | E6 | Yes | `List item`, `State pill` (`Main Good`), `Nested lockable tooltip` |
| Regional market price row | `MarketPriceRow_<mid>` (`Button`, `>= 32 px` tall) | E6 | Yes | `List item`, `Nested lockable tooltip` |
| Crafting uses chips | `CraftingUsesChips` (`HFlowContainer`) | E6 | Read-only | `State pill` |
| Regional market card | `MarketCard_<mid>` (`PanelContainer`) | E7 | Container | `Wood ground and parchment inset`, `State pill` (`YouAreHereBadge`, stats badges) |
| Top produced & specialty good chips | `MarketGood_<mid>_<gid>`, `MarketSpec_<mid>_<gid>` (`Button`, `>= 32 px` tall) | E7 | Yes | `Button (Secondary)`, `Nested lockable tooltip` |
| Class price index pills | `ClassPrice_<cid>` (`PanelContainer`, `FOCUS_ALL`) | E7 | Focusable + Tooltip | `State pill`, `Nested lockable tooltip` |
| Active trade link buttons | `TradeLink_<mid>_<other_id>` (`Button`, `>= 32 px` tall) | E7 | Yes | `Button (Secondary)`, `Nested lockable tooltip` |

### 5.6 Information Hierarchy

1. **Primary (immediate scan):** Active tab (`Trade Goods` vs `Regional Markets`), selected good's name / `64×64` cutout / `Local Price` / `Arbitrage` spread, or each market's name / `You are here` badge / `price index`.
2. **Secondary (comparison):** `SummaryStrip` macro totals, per-good `World Output` / `Local Price ×` / `Stock`, `Top Producing Provinces`, `Regional Market Prices` table, `Top Produced Goods`, `Regional Specialties`, and `Active Trade Links`.
3. **Tertiary (on-demand detail):** `Class Price Indices` (`herb1..special2`), `Crafting Uses` tags, compact-hidden `Supply` column, and structured `TooltipLayer` details (`World Stock`, `scarcity` multiplier, `pool stock / seasonal supply`, and human-readable class explanations).

---

## 6. States & Variants

| State / Variant | Trigger Condition | Visual & Interactive Behavior |
|---|---|---|
| **Populated — Trade Goods (`"goods"`)** | Valid `economy_view()` snapshot with `>= 1` filtered good | Renders `SummaryStrip`, `TabBar`, `GoodsToolbar`, `GoodsListBox` (`36` rows unfiltered), and `GoodDossier` for `_selected_good_id` (defaults to `filtered[0]` if unset or filtered out). Selected row displays `#DFCCA0` fill, `4 px` left `#84191B` `SelectedSealBar`, and `1 px` `#5E4316` gilt border. |
| **Populated — Regional Markets (`"markets"`)** | `_tab == "markets"` with `markets.size() >= 1` | Hides `GoodsToolbar` and `side` pane; renders full-width `RegionalMarketsList` sorted by `total_output` descending. Player's market (`is_player_here`) and/or `_focused_market_id` receives `2 px` `#5E4316` gilt border and `#DFCCA0` fill; `is_player_here` shows `YouAreHereBadge`. |
| **Filtered — Zero Matches** | Active kind / specialty / search filters exclude all `36` goods | `EconomyMatchCount` updates to `"0 / 36"` (`LIVE_POLITE`); `GoodsListBox` renders localized `ui.economy.no_matches` in `#6E4600` amber-on-parchment; `GoodDossier` renders localized `ui.economy.dossier.empty`. Pressing `Esc` clears search; clicking `Filter_all` / untoggling `SpecialtiesToggle` restores all goods. |
| **Empty Sub-States** | Valid snapshot where specific sub-lists are empty | • No player market: `SummaryPlayerMarket` shows `"Unattached"` (`ui.economy.summary.unattached`) and `"—"` index.<br>• No active markets (`markets == []`): `Regional Markets` tab renders parchment inset with `ui.economy.markets.empty`.<br>• No producing provinces: `GoodDossier` shows `ui.economy.dossier.no_provinces`.<br>• No tracking markets: `GoodDossier` shows `ui.economy.dossier.no_markets` and Arbitrage `"—"` / `ui.economy.dossier.no_spread`.<br>• No crafting uses: `GoodDossier` shows `ui.economy.dossier.general_commodity`.<br>• No trade links on a market: card shows `ui.economy.markets.no_links`.<br>• Season `0` zero-flow link (`season == 0` and `flow_lt <= 0`): link label displays `ui.economy.link_idle_turn0` (`"Idle (Turn 0)"`) instead of `"Balanced ←→ 0 LT"`. |
| **Loading / `BackgroundCall` Busy** | Season tick or save job running on worker thread (`WindowHost.is_busy() == true`) | `WindowHost` blocks history steps from overwriting cached views with empty/stale snapshots; `TooltipLayer.busy` suppresses new tip Callables; already-rendered read-only snapshot stays visible until the job finishes and `WindowHost.refresh()` updates the view in place. |
| **Error / Stale / Gone** | `view.is_empty()` or `view.get("gone", false) == true` (e.g., null session or torn-down state) | Title falls back to `ui.economy.title_ledger` (`"Economy Ledger"`); hides `SummaryStrip`, `TabBar`, `GoodsToolbar`, and `side`; renders a single parchment inset displaying localized `ui.economy.no_data` (`"No live economic data is available right now."`) with zero crash or null dereference. |
| **Look-Only Lock (`locked == true`)** | Blocking event card awaits resolution | Because `EconomyWindow` exposes **zero mutating actions**, all read-only browsing, filtering, searching, sorting, tooltips, and deep-links remain enabled without `LockBadge`. |
| **Season-End In-Place Refresh** | `WindowHost.refresh()` called after a season resolves while `EconomyWindow` is open | Updates numbers/prices/flows in place while preserving `_tab`, `_selected_good_id`, `_focused_market_id`, active filters, sort order, and scroll position (never snaps back to initial open deep-link). |
| **Session Reset (`reset_session()`)** | New game or loaded save switches `GameSession` | Resets `_tab = "goods"`, `_kind_filter = "all"`, `_specialties_only = false`, `_sort_by = "output"`, clears `_search_text` / `_search.text`, `_selected_good_id`, `_focused_market_id`, and pending focus targets safely without freeing mounted keeper controls. |
| **Compact (`<= 1500 px`) vs Desktop (`> 1500 px`)** | Viewport resize or `UiScale` change crossing `compact_width = 1500` | Switches `SummaryStrip` (`38 px` pill row vs `4`-col `Illustrated.tile` grid), narrows `side` (`320 px` vs `410 px`), and hides/restores `ColSupplyHeader` & `Supply` cells. |

---

## 7. Interaction Map

### 7.1 Navigation Inputs

| Action | Mouse | Keyboard | Gamepad (Partial) |
|---|---|---|---|
| Toggle `EconomyWindow` | Click HUD Z2 `EconomyButton` | `E` (rebindable `ui_open_economy`) | `LB / RB` to `EconomyButton`, press `A` |
| Switch tabs (`Trade Goods` ↔ `Regional Markets`) | Click `Tab_goods` / `Tab_markets` | `Ctrl+Tab` / `Ctrl+Shift+Tab`, or `Tab` to tab button + `Enter`/`Space` | **`LT` / `RT`** (wraps between tabs when `EconomyWindow` owns focus), or `D-Pad` + `A` |
| Move focus between controls | Click control | `Tab` / `Shift+Tab` (within window); `F6` / `Shift+F6` (between HUD zones) | `D-Pad ↑/↓/←/→` |
| Scroll ledger / dossier / markets | Mouse wheel or drag brass scrollbar | `↑/↓`, `PgUp`/`PgDn`, `Home`/`End` (plus `scroll.ensure_control_visible` on focus) | `Right Stick` (scroll focused container) |
| Step WindowHost history Back / Forward | Click `[<]` / `[>]` in E1 frame | `Alt+←` / `Alt+→` (or focus `[<]`/`[>]` + `Enter`) | `D-Pad` to `[<]`/`[>]` + `A` |
| Inspect tooltip (`ADR-0005`) | Hover control (lock via timer / middle-click / click per settings) | `Q` / `F2` (`tooltip_open`, locked & focus-trapped) | **`Y`** (`tooltip_open`) |
| Unwind / Close | Click `[×]` in E1 frame | `Esc` (1 layer per press via `EscRouter` + `cancel_inline()`) | **`B`** (same 1-layer unwind as `Esc`) |

### 7.2 Action & Filter Inputs (All Read-Only, Zero `GameSession` Mutations)

| Action | Mouse | Keyboard | Gamepad (Partial) | Result |
|---|---|---|---|---|
| Focus search bar (`"goods"` tab) | Click `EconomySearch` | **`Ctrl+F`** (focuses & selects all) | `D-Pad` to `EconomySearch` + `A` | Focuses `_search`; suppresses all single-letter HUD hotkeys while active (`InputGuards.is_control_text_input`). |
| Type search query | N/A | Type Latin or Vietnamese (Telex/VNI IME safe) | On-screen keyboard / D-pad filter fallback | `_on_search_changed` folds query via `TextNorm.fold()` against good `name`, `id`, `element` (code + `ELEMENT_LABELS` + localized), and `good_class` (code + `ProvinceWindow.good_name()`). Rebuilds **only** `body`/`side` via `_rebuild_goods_content()`, keeping `_search` mounted so IME preedit is never dropped. |
| Filter by kind | Click `Filter_all`..`Filter_special` | `Tab` to pill + `Enter`/`Space` | `D-Pad` + `A` | Sets `_kind_filter`, updates pill pressed states, rebuilds list & dossier. |
| Toggle `✦ Specialties Only` | Click `SpecialtiesToggle` | `Tab` to toggle + `Enter`/`Space` | `D-Pad` + `A` | Toggles `_specialties_only` (`is_accent` rosewood active fill `#4F3316`), rebuilds list & dossier. |
| Change sort order | Click `EconomySort` → pick item | `Tab` to `EconomySort` + `Enter`/`Space`, `↑/↓`, `Enter` (`Esc` cancels) | `D-Pad` to `EconomySort` + `A`, `D-Pad ↑/↓` + `A` (`B` cancels) | Sets `_sort_by` (`output`, `local_price`, `rarity`, `name`) and rebuilds `body`/`side` in place. |
| Select trade good | Click `GoodRow_<gid>` | `Tab`/`D-Pad` to row + `Enter`/`Space` | `D-Pad` + `A` | Calls `select_good(gid)`, updates `SelectedSealBar` & `GoodDossier`, scrolls row into view. |
| Jump to producing province | Click `ProvJump_<pid>` | `Tab` to row + `Enter`/`Space` | `D-Pad` + `A` | Emits `open_requested("provinces", str(pid_i), "")` (pushes `WindowHost` history). |
| Jump to regional market (from Dossier or Trade Link) | Click `MarketPriceRow_<mid>` or `TradeLink_<m1>_<m2>` | `Tab` to row/button + `Enter`/`Space` | `D-Pad` + `A` | Calls `select_focus(mid)` → switches to `"markets"` tab, highlights `MarketCard_<mid>`, scrolls card top into view. |
| Jump to trade good (from Market Card) | Click `MarketGood_*` or `MarketSpec_*` chip | `Tab` to chip + `Enter`/`Space` | `D-Pad` + `A` | Calls `select_focus("good:" + gid)` → switches to `"goods"` tab on `gid` (auto-clearing conflicting filters) and scrolls row into view. |

### 7.3 IME & `Esc` Unwind Contract (`cancel_inline()`)

1. If an open `TooltipLayer` card exists, `EscRouter` closes the topmost tooltip level before calling `cancel_inline()`.
2. If `EconomySearch` holds keyboard focus:
   - If `InputGuards.is_ime_composing()` is `true` (which guards `DisplayServer.ime_get_text() != ""` behind `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`), `cancel_inline()` returns `true` to let the OS IME cancel composition **without** clearing search or closing the window.
   - Otherwise, clears `_search_text` (if non-empty), releases focus from `_search`, moves focus to the active tab button (`Tab_goods`), and returns `true`.
3. Else if `_tab == "goods"` and `_search_text != ""`, clears `_search_text` and returns `true`.
4. Otherwise returns `false`, allowing `WindowHost` to close `EconomyWindow` and restore focus to `_opener`.

### 7.4 Focus Order (Exact Tab Sequence)

- **E1 Frame:** `[<]` (`_back`) → `[>]` (`_fwd`) → `[×]` (`_close`).
- **E2 Sticky Summary:** `SummaryWorldOutput` → `SummaryMarkets` → `SummarySpecialties` → `SummaryPlayerMarket` (each `FOCUS_ALL` for `Q`/`F2`/`Y` tooltip inspection).
- **E3 Tab Bar:** `Tab_goods` → `Tab_markets`.
- **On `"goods"` Tab:**
  1. `Filter_all` → `Filter_herb` → `Filter_ore` → `Filter_beast` → `Filter_special` → `SpecialtiesToggle`.
  2. `EconomySearch` (`first_focus()` on open) → `EconomySort`.
  3. `GoodsListBox`: `GoodRow_<gid>` in active sort order (`0..N-1`).
  4. `GoodDossier`: `ProvJump_<pid>` (`0..5`) → `MarketPriceRow_<mid>` (`0..M-1`).
- **On `"markets"` Tab:**
  1. For each `MarketCard_<mid>` in `total_output` descending order: `MarketGood_*` chips (`first_focus()` on open) → `MarketSpec_*` chips → `ClassPrice_<cid>` (`herb1..special2`, `FOCUS_ALL`) → `TradeLink_<mid>_<other_id>` buttons.

---

## 8. Data Requirements (`ADR-0006` Pure-Peek)

Single query boundary: **`GameQuery.economy_view(s: GameSession) -> Dictionary`** (`src/gameplay/session/game_query.gd` → `src/gameplay/session/query_economy.gd`), returning a deep copy with **zero** `WorldDB`, `session.rng`, or turn-state mutations. **Zero displayed elements are owned by UI.**

| Displayed Element | `economy_view()` Path | Source System & Owner | Update Frequency / Trigger | Null / Fallback Handling |
|---|---|---|---|---|
| Window title year & season-0 check | `year`, `season` | Time & Turn (`#4`) / `GameSession` | Window open & season tick (`WindowHost.refresh()`) | `year <= 0`: omits year suffix (`"World Economy · <Tab>"`); `season == 0`: enables `Idle (Turn 0)` zero-flow link label. |
| Player attached market & region | `player_market_id`, `player_region_id`, `player_region_name` | Travel & Map (`#25`), Regional Economy (`#43`) / `WorldDB` | Window open, travel, & season tick | Empty string → `SummaryPlayerMarket` shows `ui.economy.summary.unattached` (`"Unattached"`) and `"—"` index; `local_price_mult = 1.0`, `local_stock = 0.0`. |
| Macro world totals | `summary.{total_goods, active_goods, specialty_count, market_count, active_links, world_output_lt, world_stock_lt}` | Regional Economy (`#43`), Trade Goods (`#45`), Provinces (`#48`) / `WorldDB` | Window open & season tick (`state_revision`) | Missing `summary` or null `WorldDB`: `total_goods = 36` (from `GameData`), numeric totals default to `0` / `0.0`. |
| Good catalog identity & icons | `goods[].{id, name, kind, good_class, element, rarity, unit_value, weight, icon, class_icon}` | Item DB (`#13`), Trade Goods (`#45`) / `GameData` (`ADR-0012`) | Static per `GameData` load; displayed on open / locale change | Missing good icon falls back to `class_icon` (`load_icon_texture`); missing `element` omits element badge/token; unknown rarity falls back to `ui.economy.rarity_fallback`. |
| Formula C regional specialties | `goods[].{is_specialty, producing_regions, qualifying_regions, specialty_region_names}` | Trade Goods (`#45`, Formula C) / `WorldEconomy` + `TradeGoods` | Season tick (`state_revision`); cached in `s._read_cache["world_specialties"]` (`ADR-0014`) | `is_specialty == false` hides `SpecialtyBadge`, `Regional Specialty` chip, and `SpecialtyRegionsLabel`; empty `specialty_region_names` hides region list line. |
| Global & local output, stock, pricing | `goods[].{world_output, world_stock, avg_price_mult, local_price_mult, local_scarcity, local_stock, local_unit_price, price_breakdown}` | Regional Economy (`#43`), Trade Goods (`#45`), Provinces (`#48`) / `WorldDB` | Window open & season tick (`state_revision`) | Missing numeric keys default to `0.0` (output/stock) or `1.0` (multipliers) / `unit_value` (`local_unit_price`). |
| Arbitrage spread endpoints | `goods[].{min_market, max_market}` (`{market_id, region_name, price_mult, unit_price}`) | Regional Economy (`#43`) / `WorldDB` | Window open & season tick | Empty `region_name` on either endpoint displays `"—"` and `ui.economy.dossier.no_spread`; spread % clamps at `>= 0`. |
| Top producing provinces (`<= 6`) | `goods[].top_provinces[]` (`province_id, name, region_name, holder_name, value, is_main_good`) | Provinces (`#48`), Sects (`#26`) / `WorldDB` (settlement provinces only — prevents wilderness double-count) | Window open & season tick | Empty array shows `ui.economy.dossier.no_provinces`; empty `name` falls back to `ui.economy.dossier.province_fallback` (`"Province #{id}"`); empty `holder_name` omits holder separator. |
| Regional market price rows | `goods[].market_prices[]` (`market_id, region_id, region_name, holder_name, price_mult, scarcity, unit_price, stock, supply`) | Regional Economy (`#43`), Trade Goods (`#45`) / `WorldDB` (sorted ascending by `unit_price`) | Window open & season tick | Empty array shows `ui.economy.dossier.no_markets`; empty `region_name` falls back to `market_id`. |
| Crafting uses chips | `goods[].used_in_crafts[]` | Alchemy (`#15`), Refining (`#16`), Talismans (`#18`), Beasts (`#19`) / `GameData` | Static per `GameData` load | Empty array renders `ui.economy.dossier.general_commodity` (`"General trade commodity."`). |
| Regional market cards & stats | `markets[].{market_id, region_id, region_name, holder_name, is_player_here, avg_price_mult, total_output, total_stock, province_count, avg_access, specialties, top_goods, class_prices}` | Regional Economy (`#43`), Sects (`#26`), Provinces (`#48`), Trade Goods (`#45`) / `WorldDB` (sorted by `total_output` descending) | Window open & season tick | Empty `markets` shows `ui.economy.markets.empty`; empty `holder_name` omits holder line; empty `top_goods` / `specialties` / `class_prices` omits that sub-section cleanly. |
| Active trade links & directional flow | `markets[].links[]` (`other_market_id, other_region_name, flow_lt, direction, is_array`) | Regional Economy (`#43`) / `WorldDB` (`mk_links` persisted `flow_ab`/`flow_ba`) | Season tick (`WorldEconomy._flows()`) | Empty `links` shows `ui.economy.markets.no_links`; `season == 0` with `flow_lt <= 0` displays `ui.economy.link_idle_turn0`; unknown direction defaults to `"balanced"`. |
| Raw class aggregates (`9` classes) | `classes[]` (`id, kind, rarity_band, icon, world_output, world_stock, avg_price_mult, local_price_mult`) | Regional Economy (`#43`), Trade Goods (`#45`) / `WorldDB` + `GameData` | Window open & season tick | Null `WorldDB` still returns all `9` classes with `0.0` output/stock and `1.0` multipliers. |

**Caching & Pure-Peek Rules:**
- `GameQuery` caches `world_specialties` in non-serialized `s._read_cache` keyed by monotonic `s.state_revision` (`ADR-0014`), avoiding redundant world specialty sweeps across `provinces()` and `economy_view()` within the same state revision.
- Filtering, searching, sorting, and selecting a good operate purely on the cached `view` `Dictionary` in memory — **zero** `GameQuery` re-invocation on keystrokes or clicks.

---

## 9. Events Fired & Read-Only Contract

### 9.1 Signals Emitted by `EconomyWindow`

| Signal | Payload | Trigger | Consumer (`WindowHost` / `MapScreen`) | State Mutation? |
|---|---|---|---|---|
| `tab_selected(tab_id: String)` | `"goods"` or `"markets"` | `set_tab()`, `select_focus()`, `select_good()` (when switching tabs) | `WindowHost.sync_title()` updates E1 title bar | **None** (presentation only) |
| `open_requested(kind, subject, section)` | `("provinces", str(pid_i), "")` | Click / `Enter` on `ProvJump_<pid>` | `WindowHost.open()` pushes `ProvinceWindow` onto history stack | **None** (navigation only) |
| `preferred_width_changed()` | *(none)* | Declared width-change notification hook | `WindowHost._apply_window_width(w)` recalculates panel width | **None** (layout only) |
| `action_requested(action, args)` | **NEVER EMITTED** | N/A — `EconomyWindow` has zero gameplay actions | N/A | **None** (`ADR-0006` strict read-only ledger) |

### 9.2 Local-Only Presentation Actions (Null-Event Explanation)

`set_kind_filter()`, `set_specialties_only()`, `set_sort_by()`, `set_search_text()`, `select_good()` (same-tab), `cancel_inline()`, `refresh_locale()`, and `reset_session()` update only local UI presentation state on `EconomyWindow` and rebuild in-place controls without emitting `action_requested` or mutating `GameSession` / `WorldDB`.

---

## 10. Transitions & Animations

| Transition / Animation | Standard Mode (`Art Bible §7.15`) | Reduced Motion (`DisplayServer.accessibility_should_reduce_animation() == 1`) | Notes |
|---|---|---|---|
| **Window Open / Close (`WindowHost`)** | Fade in `~120 ms` + `2 px` vertical settle; close faster (`~80 ms`) | **`0 ms` instant** show / hide | Never slides across the map; heavy campaign-table furniture feel. |
| **Button / Row Hover Light** | Brass/gilt rim highlight `~80 ms` | **`0 ms` instant** | Applies to tabs, filter pills, good rows, province jumps, market price rows, good chips, and trade links. |
| **Tooltip Open (`TooltipLayer`)** | `~60 ms` fade after player `tooltip_delay` (`0.0–2.0 s`, default `0.3 s`) | **`0 ms` instant** | Follows `ADR-0005` lock timer / middle-click / click settings. |
| **Tab Switch / Filter / Search / Sort** | Instant in-place rebuild (`< 16.7 ms`) | **`0 ms` instant** | Zero layout bounce; `_rebuild_goods_content()` leaves `header` and `_search` mounted to protect Vietnamese IME. |
| **Deep-Link & Selection Scroll** | `_scroll_focused_into_view()` awaits 2 process frames for inset layout settle, then snaps target row (`ensure_control_visible`) or market card top (`rel_y - 4`) into view | Same deterministic snap (`0 ms` tween) | Guarded by monotonic `_scroll_token` so rapid clicks cancel stale deferred scrolls cleanly. |

**Godot 4.7.1 Tri-State Rule:** Always test OS reduced-motion and accessibility queries strictly with **`== 1`** (`DisplayServer.accessibility_should_reduce_animation() == 1`), **never** GDScript truthiness (headless/unsupported platforms return `-1`, which is truthy).

---

## 11. Input Method Completeness Checklist

### Mouse (Primary)
- [x] Every tab, filter pill, specialty toggle, search box, sort dropdown, good row, province jump, market price row, market good/specialty chip, trade link, and frame chrome button (`<`, `>`, `×`) is clickable with `>= 32 × 32` layout px hit targets (except E1 `WindowHost` `30×30` shared host chrome).
- [x] Every summary metric, control, row, pill, and link registers a `TooltipLayer` hover card (`ADR-0005`, zero `Control.tooltip_text`).
- [x] Mouse wheel and antique-brass vertical scrollbar scroll `GoodsListBox`, `GoodDossier`, and `RegionalMarketsList` independently; zero horizontal scrolling required.
- [x] Entire window is operable one-handed with mouse alone (`accessibility-requirements.md`).

### Keyboard (Primary)
- [x] Reachable without mouse via rebindable `E` (`ui_open_economy`) or `F6` → HUD Z2 `EconomyButton`.
- [x] Full `Tab` / `Shift+Tab` traversal in documented Focus Order (§7.4) with high-contrast `RosewoodTheme.focus_ring` on every focusable control.
- [x] Shortcuts: `Ctrl+F` focuses search (`"goods"` tab); `Ctrl+Tab` / `Ctrl+Shift+Tab` cycles tabs; `Q` / `F2` opens locked tooltip on any focused control; `Alt+←` / `Alt+→` steps WindowHost history; `Esc` unwinds strictly 1 layer at a time (`Tooltip` → `IME composition` → `Search clear/blur` → `Close window`).
- [x] Single-letter HUD hotkeys are suppressed while `EconomySearch` is focused or Vietnamese IME is composing (`InputGuards`).

### Gamepad (Partial — Authoritative Platform Target)
- [x] Zero interactions require mouse-like cursor precision or analog pointing.
- [x] `D-Pad` traverses tabs, filter pills, sort dropdown, good rows, dossier jumps, market chips, class pills, and trade links cleanly.
- [x] **`LT` / `RT`** toggles between `"goods"` and `"markets"` tabs when `EconomyWindow` owns focus (`LB / RB` stay on HUD Z2 window buttons per `interaction-patterns.md`).
- [x] `A` activates buttons / toggles / opens `EconomySort` dropdown; `B` unwinds 1 layer identically to `Esc`; `Y` opens `TooltipLayer` on focused control; `Right Stick` scrolls active container.

### Touch
- [x] **N/A** — Platform target is PC desktop (`Touch Support: None`).

---

## 12. Accessibility Requirements

Matches committed tier: **Standard + Reduced Motion + AccessKit menu/panel screen-reader support + Tooltip Timing** (`design/accessibility-requirements.md`).

### 12.1 Typography (`Art Bible §7.11`) & Verified WCAG 2.1 Contrast Table

Per the **2026-12-01 Art Bible §7.11 ruling**, typography follows the recommended type scale (`11 / 12 / 14 / 16 / 18 / 22 / 28 px`, **no hard minimum font-size floor**), governed by `>= 4.5:1` body text contrast (`>= 3.0:1` graphics/borders/focus rings), visual legibility review at `1280×720` and `1920×1080`, and runtime `75–150%` `UiScale` + automatic scaling above `1080p`. All numeric readouts use Literata tabular lining figures (`tnum`) so columns never jitter.

| Surface / Role | Foreground Hex | Background Hex | Measured WCAG 2.1 Ratio | Standard (`>= 4.5:1` / `>= 3.0:1`) |
|---|---|---|---|---|
| Primary parchment text (`INK`) | `#2B2118` | `#EFE9D8` / `#E8DBB9` / `#E3D4AE` / `#DFCCA0` / `#D9C9A3` | `12.99` / `11.45` / `10.72` / `9.96` / `9.62:1` | **PASS** (`>= 4.5:1`) |
| Secondary parchment metadata | `#5A4329` / `#4D3922` | `#EFE9D8` / `#E8DBB9` / `#E3D4AE` / `#DFCCA0` | `5.85` – `7.93:1` | **PASS** (`>= 4.5:1`) |
| Amber-on-parchment (`AMBER_PAPER`) | `#6E4600` | `#EFE9D8` / `#E8DBB9` / `#DFCCA0` | `6.82` / `6.01` / `5.23:1` | **PASS** (`>= 4.5:1`) |
| Compact pill label (`Illustrated.GILT`) | `#5E4316` | `#D9C9A3` (`PAPER_TILE`) | `5.60:1` | **PASS** (`>= 4.5:1`) |
| Cheap price multiplier (`CHEAP_GREEN`, `< 0.92×`) | `#1E5E36` | `#EFE9D8` / `#E8DBB9` / `#DFCCA0` | `6.39` / `5.63` / `4.90:1` | **PASS** (`>= 4.5:1`) |
| Expensive price multiplier (`EXPENSIVE_RED`, `> 1.35×`) | `#84191B` | `#E8DBB9` / `#DFCCA0` | `7.15` / `6.22:1` | **PASS** (`>= 4.5:1`) |
| Rosewood tabs & filter pills (`BONE` / active `#FFF4DB`) | `#E8D9B5` / `#FFF4DB` | `#2A1A12` / `#462B1B` / `#4F3316` | `11.97` / `11.85` / `10.57:1` | **PASS** (`>= 4.5:1`) |
| Selected row border (`Illustrated.GILT`) & `SelectedSealBar` (`CINNABAR`) | `#5E4316` / `#84191B` | `#DFCCA0` (`ROW_PAPER_SEL`) | `5.80` / `6.22:1` | **PASS** (`>= 3.0:1`, never banned `#C9A25A` brass on parchment!) |
| Rosewood brass borders (`Illustrated.BRASS`) | `#C9A25A` | `#2A1A12` (`ROSEWOOD_BG`) | `7.01:1` | **PASS** (`>= 3.0:1`) |

**Explicitly banned pairs (never used):** Brass `#C9A25A` text or borders on parchment (`1.5:1`), wood amber `#E0A040` on parchment, and cinnabar `#84191B` text on dark rosewood (`1.9:1`).

### 12.2 Colorblind-Safe Non-Color Backups (Protanopia + Deuteranopia Audit)

| Color Signal | Meaning | Mandatory Non-Color Backup |
|---|---|---|
| `#1E5E36` (`CHEAP_GREEN`) vs `#84191B` (`EXPENSIVE_RED`) vs `#6E4600` (`AMBER_PAPER`) vs `#2B2118` (`INK`) | Cheap (`< 0.92×`), expensive (`> 1.35×`), elevated (`> 1.12×`), normal price multiplier | Always printed with exact numeric multiplier (`0.88×`, `1.46×`) and formatted unit price (`13.2 LT`, `613.2 LT`) + percentage in `ClassPrice_*` tooltips. |
| `#DFCCA0` fill + `#5E4316` border on selected good row / player market row | Selected good / player's own market | **`4 px` left `SelectedSealBar` (`#84191B`)** + `button_pressed = true` state; player market row also appends **`✦`** and `"(Your market)"` in tooltip; market card adds **`You are here`** badge (`YouAreHereBadge`). |
| `#4F3316` rosewood accent on `SpecialtiesToggle` & `SpecialtyBadge` | Formula C regional specialty | Explicit text label (**`"✦ Specialties Only"`**, **`"✦ Specialty"`**, **`"✦ Regional Specialty"`**) + `✦` star glyph + named `Specialty regions:` list. |
| Trade link direction | Export vs Import vs Balanced vs Season-0 Idle | Explicit localized directional words + arrow glyphs: **`Export ↑`**, **`Import ↓`**, **`Balanced ←→`**, or **`Idle (Turn 0)`**. |
| Main province good | Primary province export | Explicit **`Main Good`** rosewood badge beside province name in `TopProvincesList`. |

### 12.3 Hit Targets, Focus Rings & Zero Raw OS Emoji

- **Hit targets (`Art Bible §7.12`):** Every button, tab (`140×34`), filter pill (`>= 64×32`), specialty toggle (`>= 128×32`), search box (`>= 150×32`), sort dropdown (`>= 146×32`), good row (`>= 48 px` tall), province jump (`>= 36 px` tall), market price row (`>= 32 px` tall), good/specialty chip (`>= 32 px` tall), and trade link (`>= 32 px` tall) meets **`>= 32 × 32` layout px**.
- **Focus rings:** Every interactive control uses `RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER)` (`>= 3.0:1` on both wood and parchment).
- **Zero raw OS emoji:** Uses only bundled Literata/symbol-fallback glyphs (`✦`, `›`, `×`, `↑`, `↓`, `←→`, `—`, `·`, `G_tofu == 0`) and painted backgroundless `128×128` RGBA trade-good PNGs — zero raw OS emoji (e.g., U+1F512 lock emoji).

### 12.4 AccessKit Screen Reader Announcements (Godot 4.7.1)

- `_count_label` (`EconomyMatchCount`) sets `accessibility_live = AccessibilityServer.LIVE_POLITE` (using Godot 4.7's **`AccessibilityServer.AccessibilityLiveMode`**, never the removed `DisplayServer.AccessibilityLiveMode`).
- Every interactive control and focusable summary/class pill sets a complete localized `accessibility_name` via `ui.economy.*.a11y` keys (including good name, kind, world output, and price multiplier on every `GoodRow_<gid>`, and region, multiplier, unit price, and stock on every `MarketPriceRow_<mid>`).
- Decorative icons (`GoodIcon`, `DossierHeroIcon`, `TileIcon`) are non-focusable (`MOUSE_FILTER_IGNORE`) so screen readers do not double-announce icon and label.

---

## 13. Localization Considerations (`ADR-0010`)

### 13.1 Localization Rules

- **Key Namespace:** All `132` UI strings live under **`ui.economy.*`** in `assets/l10n/ui/{en,vi}.po` (`ui.economy.title_*`, `ui.economy.summary.*`, `ui.economy.tab.*`, `ui.economy.filter.*`, `ui.economy.sort.*`, `ui.economy.row.*`, `ui.economy.dossier.*`, `ui.economy.markets.*`, `ui.economy.tooltip.*`, `ui.economy.kind.*`, `ui.economy.rarity_*`, `ui.economy.link_idle_turn0`, `ui.economy.major_regions_total`).
- **Dependency-Injected `Loc` & `LocaleFormat`:** Every string and number resolves via injected `loc.t()` and `loc.fmt` (`format_int`, `format_decimal`, `format_pct`, `element_display(el, "tight_hud")`), producing locale-accurate separators (`en`: `1,420` / `13.2` / `1.46×`; `vi`: `1.420` / `13,2` / `1,46×`).
- **Live Locale Swap (`refresh_locale()` / `refresh_chrome_locale()`):** Re-translates keeper controls (`_search`, `_sort_option`) and rebuilds the view in place while preserving scroll position (`WindowHost.refresh_locale()`).
- **Vietnamese Typography & Search:** Cormorant Garamond headings and Literata labels honor `1.35–1.55×` line height for stacked uppercase Vietnamese diacritics; search folds via Foundation `TextNorm.fold()` (`"huyen hoang"` matches `"Huyền Hoàng Thạch"`); `InputGuards.is_ime_composing()` guards `DisplayServer.ime_get_text()` with `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`.

### 13.2 Layout-Critical Text Budget Table (`+40%` `en_PSEUDO` Expansion Audit)

| UI Element | Sample Key (`en.po`) | EN Baseline (chars) | Max Budget (`+40%` / `en_PSEUDO`) | Overflow / Wrapping Behavior |
|---|---|---|---|---|
| E1 Window Title | `ui.economy.title_year` | 36 | `52` | `clip_text = true` in `WindowHost._title`; `accessibility_name` carries full string. |
| E2 Summary Tile Label / Value | `ui.economy.summary.world_output` | 12 / 10 | `18` / `16` | Desktop `Illustrated.tile` wraps; compact `38 px` pill uses `OVERRUN_TRIM_ELLIPSIS` with full label/value/note in `TooltipLayer` & `accessibility_name`. |
| E3 Tab Label | `ui.economy.tab.markets_count` | 20 | `30` | Expands horizontally (`custom_minimum_size.x = 140`); `880` / `820 px` header accommodates both tabs at `+40%` without clipping. |
| E4 Filter Pill & Specialty Toggle | `ui.economy.filter.specialties_only` | 18 | `28` | Hosted in `HFlowContainer` (`KindFilterRow`) — wraps cleanly to a second row at `1280×720` or `+40%` expansion. |
| E4 Search Placeholder & Sort Prefix | `ui.economy.search_placeholder` / `sort.prefix` | 38 / 19 | `54` / `28` | `_search` uses `SIZE_EXPAND_FILL` (scrolls horizontally internally if longer); `_sort_option` expands (`min 146 px`). |
| E5 Good Row Name / Sub-line | Good `name` / `kind · rarity · el` | 22 / 24 | `34` / `36` | `OVERRUN_TRIM_ELLIPSIS` on left name/sub labels; right-aligned output (`LT`), multiplier (`×`), and stock **never truncate**. |
| E6 Dossier Title & Specialty Regions | `DossierTitle` / `specialty_regions` | 22 / 34 | `36` / `64` | `AUTOWRAP_WORD_SMART` across full dossier column width (`410` / `320 px`). |
| E6 `MarketPricesTable` Headers & Region | `col_market`..`col_supply` / `region_name` | 6–7 / 14 | `10` / `22` | Numeric columns fixed (`46–58 px`, `tnum` figures never truncate); `region_name` uses `SIZE_EXPAND_FILL` + `OVERRUN_TRIM_ELLIPSIS`; compact hides `Supply` column (`Supply` kept in tooltip). |
| E7 Market Card Badges, Chips & Links | `markets.provinces_badge` / `markets.link_flow` | 12–28 | `20–42` | Every strip (`stats_row`, `tg_flow`, `sp_flow`, `cp_flow`, `lk_flow`) uses `HFlowContainer`, wrapping cleanly at `+40%` and `1280×720`. |

---

## 14. GDD Alignment Matrix (`#45`, `#43`, `#48`)

| Source GDD Requirement | Coverage Status | Surface & Details |
|---|---|---|
| **`trade-goods.md` (`#45` L790) — Raw-good Scarcity (`× sf`) in price breakdown** | **Aligned** | `EconomyWindow` exposes `local_price_mult`, `local_scarcity`, `local_unit_price`, and `price_breakdown` in `GoodDossier` & tooltips; retail buy/sell breakdown & commons-pool cap live in `MarketWindow` (`market-window.md`). |
| **`trade-goods.md` (`#45` L792) — Good info panel (class, element, rarity, weight, specialty, origin land, market state)** | **Aligned** | Fully rendered in `GoodDossier` (`cls_disp`, `element`, `rarity`, `unit_value`, `weight`, `✦ Regional Specialty` + `specialty_region_names`, `TopProvincesList`, `MarketPricesTable` stock/supply, `CraftingUsesChips`). Per-carried-item `origin_market` lives on item tooltips in `InventoryWindow` / `MarketWindow`. *(Note: live catalog has grown from MVP `23` goods / `8` classes to `36` raw goods / `9` classes including `#19` `beast2` and M1 materials.)* |
| **`trade-goods.md` (`#45` L794) — Specialty map** | **Aligned (cross-surface)** | `MapView` `MODE_GOODS` renders antique-gold/ivory specialty diamond pips (`hud.md` / `province-panel.md`); `EconomyWindow` provides the companion `Specialties Only` filter and per-market `REGIONAL SPECIALTIES` strip. |
| **`trade-goods.md` (`#45` L796) — Market ledger (class composition & crafted classes)** | **Partial — Scoped** | `EconomyWindow` covers all `36` raw goods, per-market `Top Produced Goods`, `Specialties`, and `9` raw `Class Price Indices`. Crafted-class workshop plan/output/price & exact per-class composition % are tracked as a Phase D2 enhancement (§16 OQ #2; currently inspectable in `MarketWindow` / Debug Terminal). |
| **`regional-economy-trade.md` (`#43` L967) — Shop price breakdown (rule 17)** | **Delegated to `MarketWindow`** | Full retail buy/sell breakdown (tariff, place margin, standing, Mị lực) lives in `MarketWindow` (`market-window.md`); `EconomyWindow` displays wholesale regional `price_mult` and `unit_price`. |
| **`regional-economy-trade.md` (`#43` L969) — Market ledger (supply, stock, prices, active link flows)** | **Partial — Scoped** | `EconomyWindow` `Regional Markets` covers `province_count`, `avg_access`, `total_output`, `avg_price_mult`, `top_goods`, `specialties`, `class_prices`, and persisted directional `links` (`Export ↑`/`Import ↓`/`Balanced ←→` + `flow_lt` + Season-0 `Idle (Turn 0)`). Last-season price delta (`▲`/`▼`), market state badge (`Open`/`Strained`/`Embargoed`/`Closed`), tariff paid, and missing-link reasons (`war`/`Openness 0`/`Trade 0`) are tracked for Phase D2 (§16 OQ #2). |
| **`regional-economy-trade.md` (`#43` L972–976) — Origin tag, Prices elsewhere, Money ledger (debug only)** | **Aligned** | Carried-item `origin_market` lives in `InventoryWindow` / `MarketWindow`; global ledger assumes Known-world visibility (Discover fog tracked in §16 OQ #3); Money ledger (`Formula H`) is intentionally excluded from player UI (Debug Terminal `#36` / Harness `#33` only). |
| **`provinces.md` (`#48` Rules 1, 6, 11) — 705 provinces, settlement production, market access, main goods** | **Aligned** | `economy_view()` aggregates settlement provinces only (preventing wilderness double-counting), computes per-market `province_count` & `avg_access`, marks `Main Good` in `TopProvincesList`, and provides bidirectional deep-links with `ProvinceWindow` `P3 Economy`. |

---

## 15. Acceptance Criteria

- [ ] **`AC-EC-01` `[GdUnit]` Performance & Pure-Peek Contract (`economy_query_test.gd`, `economy_window_test.gd`):** Calling `GameQuery.economy_view(s)` on a full 705-province live session returns all `36` catalogued raw trade goods, `9` raw classes (`herb1..3`, `ore1..2`, `beast1..2`, `special1..2`), consistent `world_output_lt` / `world_stock_lt` totals, Formula C `qualifying_regions` & `specialty_region_names` (regions producing at or above `max(unit_value / 16, theta_s * top_region_output)` with `<= 3` qualifying regions), persisted directional `mk_links` flows (`flow_ab` / `flow_ba`), and `s._read_cache["world_specialties"]` keyed by `s.state_revision`. Mutating the returned dictionary leaves `GameSession.to_dict()` and `s.rng.state` bit-identical. Opening and rendering `EconomyWindow` from a cached snapshot completes within **`< 50 ms`**, and in-place filter/search/sort rebuilds complete within **`< 16.7 ms`** (`<= 1` frame at 60 FPS).
- [ ] **`AC-EC-02` `[GdUnit]` Ledger Filtering, Diacritic-Insensitive IME-Safe Search & Sorting (`economy_window_test.gd`):** Kind filters (`all`, `herb`, `ore`, `beast`, `special`), `SpecialtiesToggle`, `TextNorm.fold()` diacritic-insensitive search (`"huyen hoang"` matches `"Huyền Hoàng Thạch"`, `"xich dong"` matches `"Xích Đồng"`), and all 4 sort modes (`output`, `local_price`, `rarity`, `name` with deterministic id tie-break) return exact expected `visible_good_ids()`. Emitting `text_changed` on `EconomySearch` fires **`0`** `tree_exited` events and preserves `_search`'s exact parent node so active Vietnamese Telex/VNI IME composition is never dropped.
- [ ] **`AC-EC-03` `[GdUnit]` Deep-Linking, History Preservation & `Esc` Unwind (`economy_window_test.gd`):** `show_view(v, "good:<id>")`, `select_focus("good:<id>")`, `select_focus("mk:<id>")`, `select_focus("mk:<id>", "<good_id>")`, and `select_focus("", "<good_id>")` route to the exact target tab and row/card, auto-clearing any conflicting kind/specialty/search filter. Clicking `ProvJump_<pid>` emits `open_requested("provinces", str(pid), "")`; clicking `MarketPriceRow_<mid>` or `TradeLink_*` focuses `MarketCard_<mid>`; clicking `MarketGood_*` / `MarketSpec_*` focuses `GoodRow_<gid>`. `WindowHost.refresh()` preserves `_tab`, `_selected_good_id`, and `_focused_market_id`. `cancel_inline()` unwinds strictly in order: active IME composition → clear/blur search → close window.
- [ ] **`AC-EC-04` `[GdUnit]` Empty, Gone, Season-0 Idle & Look-Only States (`economy_window_test.gd`):** Passing `{}` or `{"gone": true}` renders a parchment inset with localized `ui.economy.no_data` and zero errors. Unattached player markets display `"Unattached"` / `"—"`. Zero filter matches display `"0 / 36"` (`LIVE_POLITE`), `ui.economy.no_matches`, and `ui.economy.dossier.empty`. Season `0` links with `flow_lt == 0` display `"Idle (Turn 0)"` (`ui.economy.link_idle_turn0`) rather than `"0 LT"`. Setting `locked = true` keeps all read-only browsing operable and emits `0` `action_requested` signals.
- [ ] **`AC-EC-05` `[GdUnit]` Resolution Adaptation (`1280×720` Compact & `1920×1080` Desktop, `75–150%` `UiScale`):** `desired_width_px(1920)` returns `880 px` (desktop `4`-col `SummaryStrip`, `410 px` dossier with `ColSupplyHeader`), `desired_width_px(1280)` returns `820 px` (`compact == true` switches `SummaryStrip` to a single-row `38 px` `HBoxContainer` pill strip, narrows `GoodDossier` to `320 px`, and hides `ColSupplyHeader`), and `desired_width_px(800)` clamps to `<= 740 px` with zero horizontal scrollbars or clipping across `75–150%` `UiScale`.
- [ ] **`AC-EC-06` `[GdUnit]` `ADR-0005` Tooltips, Backgroundless Icons & Art Bible §4 Contrast (`economy_window_test.gd`):** Zero `Control` descendants set built-in `Control.tooltip_text` (all tooltips use `TooltipLayer.set_tip()`). All `36` live goods and `9` classes resolve non-null transparent-corner (`alpha < 0.1` at `(0,0)`) textures via `load_icon_texture()`. Selected rows render `4 px` `#84191B` `SelectedSealBar`, `#DFCCA0` fill, and **`#5E4316` gilt border** (zero banned `#C9A25A` brass on parchment). Every text/background pair meets `>= 4.5:1` WCAG AA contrast and zero raw OS emoji appear.
- [ ] **`AC-EC-07` `[GdUnit]` Localization (`en`, `vi`, `en_PSEUDO` `+40%`) & Zero Tofu (`economy_window_test.gd`, L10n CI):** All `132` `ui.economy.*` keys exist in both `en.po` and `vi.po` (`100%` key coverage, `0` missing-key sentinels, `0` tofu glyphs). `LocaleFormat` renders EN (`1,420`, `13.2`, `1.46×`) and VI (`1.420`, `13,2`, `1,46×`) separators accurately; `refresh_locale()` updates all labels and keeper search/sort controls in place without losing scroll position. Under `+40%` `en_PSEUDO` expansion at `1280×720` and `1920×1080`, zero text clips or overflows window width.
- [ ] **`AC-EC-08` `[GdUnit]` / `[Manual]` Keyboard-Only & Gamepad Partial Navigation:** Starting from the map with mouse unplugged, a tester can open `EconomyWindow` via `E`, filter by kind/specialty, search via `Ctrl+F`, sort via `EconomySort`, switch tabs via `Ctrl+Tab` (Keyboard) or `LT`/`RT` (Gamepad), inspect tooltips via `Q`/`F2` or Gamepad `Y`, jump to `ProvinceWindow` and step Back via `Alt+←`, and unwind cleanly via `Esc` / Gamepad `B` with zero dead-end focus traps or analog cursor precision.
- [ ] **`AC-EC-09` `[Manual]` Accessibility — AccessKit, Colorblind & Reduced Motion:** With NVDA / Narrator active, every interactive control and focusable pill announces a meaningful `accessibility_name`, and `EconomyMatchCount` announces filter updates politely (`AccessibilityServer.LIVE_POLITE`). Under Protanopia/Deuteranopia simulation (Coblis), every price multiplier (`0.88×`/`1.46×`), selection (`SelectedSealBar` + `✦`), specialty (`✦ Specialty`), and trade direction (`Export ↑`/`Import ↓`/`Balanced ←→`) remains unambiguous without color. With Reduced Motion enabled (`DisplayServer.accessibility_should_reduce_animation() == 1`), open/close, hover, and tooltip transitions complete in `0 ms`.
- [ ] **`AC-EC-10` `[Screenshot]` Retained Visual QA Evidence (`production/qa/evidence/`):** Retained screenshots at both `1280×720` (compact) and `1920×1080` (desktop) across both `Trade Goods` and `Regional Markets` tabs confirm crisp backgroundless icons, `>= 32 px` hit targets, clear `SelectedSealBar` & `YouAreHereBadge` hierarchy, and zero text overlap or clipping.

---

## 16. Open Questions & Tracked Code Follow-Ups

| # | Item | Owner | Priority | Status / Tracking Note |
|---|---|---|---|---|
| **1** | **Data-drive `economy` in `assets/data/ui_windows.json`:** Move `"economy": 0.68` into `ui_windows.json:widths` and `"economy"` into `window_buttons.list` (`ADR-0012` / `interaction-patterns.md` `Window sizes`) instead of fallback injection in `map_screen.gd:3000,3082`. | `ui-programmer` | Advisory | Tracked code follow-up (currently works cleanly via `map_screen.gd` fallback). |
| **2** | **Extended `#43`/`#45` Market Ledger Fields (Phase D2):** Optionally add last-season price delta (`▲`/`▼`), market state badge (`Open`/`Strained`/`Embargoed`/`Closed`), missing-link reasons (`war`/`Openness 0`/`Trade 0`), and a crafted-class workshop plan view when `#43`/`#45` Phase D2 telemetry expands. | `ux-designer` + `economy-designer` | Advisory | Scoped out of M2/D1 MVP ledger; `MarketWindow` and Debug Terminal carry retail/debug detail today. |
| **3** | **Discover-Mode Fog of War (`#43` "Prices elsewhere" / `#45` "rumoured/former" specialties):** Decide whether `EconomyWindow` gates unvisited regional market prices and unvisited specialties under Discover world settings or remains a global Known-world ledger. | `game-designer` + `ux-designer` | Advisory | Known-world visibility is active by default; Discover gating deferred until Discover world-setting pass. |
| **4** | **Minor `economy_window.gd` UX/A11y Polish:** (a) Call `TooltipLayer.close_all()` when `_sort_option` opens (`ADR-0005` `Dropdown / Select`); (b) set `_search.context_menu_enabled = false` (`Input field`); (c) append localized `", selected"` on active `Tab_goods`/`Tab_markets` `accessibility_name` & announce tab switches via `LIVE_POLITE`; (d) add an inline `[Clear filters]` button in `GoodsListBox`'s zero-matches state; (e) expose `price_breakdown` (`class_price_mult × scarcity_factor`) explicitly inside `_build_good_tooltip()`; (f) bump `_make_compact_summary_pill` `TileLabel` from `10 px` to `11 px` (Art Bible §7.11 micro-label band). | `ui-programmer` | Advisory | Non-blocking polish items; zero blockers against current shipped tests or WCAG AA contrast (`>= 4.90:1`). |
