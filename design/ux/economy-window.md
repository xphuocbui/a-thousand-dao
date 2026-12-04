# UX Spec: World & Regional Economy Ledger (`EconomyWindow`)

> **Template**: UX Spec
> **Status**: **Synced to Shipped Build 2026-12-04** (`src/ui/windows/economy_window.gd`, commit `8a88f059a` + R1/R2 review & polish pass)
> **Author**: ux-designer
> **Last Updated**: 2026-12-04
> **Journey Phase(s)**: Mid-Season Free Actions — Continent Trade-Good Surveying, Regional Arbitrage Discovery, Market & Trade-Link Inspection
> **Screen / Flow Name**: `EconomyWindow` (`kind: "economy"`, HUD Z6 Side Panel with History via `WindowHost`)
> **Platform Target**: PC (Desktop — Keyboard + Mouse primary; Gamepad Partial; Touch None)
> **Accessibility Tier**: Standard + Reduced Motion + AccessKit menu/panel screen-reader support (`design/accessibility-requirements.md`)
> **Source GDDs**: `design/gdd/trade-goods.md` (`#45`, Formula C regional specialties), `design/gdd/regional-economy-trade.md` (`#43`, market tiers, `mk_links` flows, scarcity & class pricing), `design/gdd/provinces.md` (`#25b`)
> **Related ADRs**: `ADR-0005`, `ADR-0006`, `ADR-0010`, `ADR-0012`, `ADR-0013`, `ADR-0014`
> **Related UX Specs**: `design/ux/hud.md`, `design/ux/province-panel.md`, `design/ux/market-window.md`, `design/ux/interaction-patterns.md`, `design/accessibility-requirements.md`
> **Visual Direction**: Rosewood Campaign Table (`design/art/art-bible.md` §§1–4, 7.11–7.12) — carved rosewood (`#2A1A12` / `#462B1B`), antique brass (`#C9A25A`), Xuan parchment (`#E3D4AE` / `#EFE9D8`), ink (`#2B2118`), and backgroundless `128×128` RGBA trade-good cutouts.

---

## 1. Overview (Purpose & Player Need)

The continent contains `36` catalogued raw trade goods (`11` Spirit Herbs + `25` Materials across `9` classes: `herb1..3`, `ore1..2`, `beast1..2`, `special1..2`) distributed across `705` provinces and regional markets (`mk:*`). Before `EconomyWindow`, spotting supply hubs, comparing regional price multipliers (`min_market` vs `max_market`), or checking where a regional specialty is produced required clicking provinces one by one.

> **The player arrives wanting to** survey all `36` raw trade goods and all regional markets in one EU5 / Victoria 3-style ledger — filtering by category or regional specialty, searching in English or Vietnamese (with or without diacritics), comparing regional price spreads for trade arbitrage, and jumping straight to top-producing provinces or inspected markets in `0` seasons with zero state mutation.

**Design invariants:**
- Strictly **read-only (`ADR-0006`)**: built from `GameQuery.economy_view(s)` deep copies; mutates zero `WorldDB`, `session.rng`, or turn state.
- **Zero opaque icon boxes**: every trade-good and class icon renders backgroundless directly on parchment/rosewood via `EconomyWindow.load_icon_texture()` (`ResourceLoader` + unimported-PNG `Image.load_from_file` fallback).
- **100% localized & locale-formatted (`ADR-0010`)**: all UI copy, numbers, multipliers, percentages, and weights route through `loc.t()` and `loc.fmt`.

---

## 2. Information Hierarchy

1. **Macro World Context (`SummaryStrip`, sticky header)**: 4 metrics — `World Output` (+ active/total goods count & world stock tooltip), `Markets & Links` (market count & active links), `Specialties` (count of Formula C regional specialties), and `Your Market` (player's attached region & average price index, or `"Unattached"` when outside a market).
2. **Domain Switch (`TabBar`, sticky header)**: Two top-level ledger views — **`Trade Goods (36)`** (`"goods"`) and **`Regional Markets (N)`** (`"markets"`).
3. **Ledger Filtering & Search (`GoodsToolbar`, sticky header on `Trade Goods` tab)**: Category filter pills (`All`, `Herbs`, `Ore`, `Beast`, `Special`), `Specialties Only` toggle, diacritic-tolerant `Search` input (`Ctrl+F`), `Sort` dropdown (`Output`, `Local Price %`, `Rarity`, `Name`), and live match counter (`"X / 36"`, `LIVE_POLITE`).
4. **Master-Detail Trade Goods Ledger (`Trade Goods` tab)**:
   - Left (`body`): Scrollable **`GoodsListBox`** of `36` (filtered) rows with backgroundless `32×32` icon, good name, `Specialty` badge (when `is_specialty`), `Kind · Rarity · Element`, world output (`LT`), local price multiplier (colour-coded + numeric), and local stock. Selected row carries a `4 px` left **cinnabar seal bar (`SelectedSealBar`)** + gilt border.
   - Right (`side`, `410 px` at `1080p+` / `320 px` compact): **`GoodDossier`** showing `64×64` backgroundless hero icon, title, badges (class, rarity, element, `Regional Specialty` + named qualifying regions), base unit value & weight, `2×2` metrics grid (`World Output`, `World Stock`, `Local Price`, `Arbitrage` spread), clickable **`Top Producing Provinces`** (up to `6`, jumping to `ProvinceWindow`), clickable **`Regional Market Prices`** table (highlighting player's market with `✦` + `SelectedSealBar`, jumping to `Regional Markets`), and **`Crafting Uses`** chips.
5. **Regional Markets Directory (`Regional Markets` tab)**: Full-width stack of **`MarketCard_<id>`** cards (highlighting player's current market / focused market with gilt border and `You Are Here` badge), showing province count, average access `%`, total output, average price index, clickable **`Top Produced`** good chips (`24×24`), clickable **`✦ Specialties`** chips (`22×22`), **`Class Price Indices`** pills (`herb1..special2`, `20×20` class icons + localized tooltip), and clickable **`Active Trade Links`** buttons (`Other Region · Export/Import/Balanced <flow> LT`, or `Idle (Turn 0)` at season `0` when flow is `0`).

---

## 3. Navigation Position & Host Behavior

- **Host:** `WindowHost` (`src/ui/windows/window_host.gd`), HUD Z6 side panel with `history_max = 20`.
- **Width (`desired_width_px(viewport_w)`):**
  - Desktop (`>= 1500 px` layout width): **`880 px`** (`fallback_share = 0.68` in `WindowHost` when `ui_windows.json` omits `"economy"`).
  - Compact (`480..1499 px` or `compact == true`, e.g., `1280×720`): **`clampf(viewport_w * 0.72, 660.0, 820.0)`** (`~820 px` at `1280×720` scaled viewport, or `clampf(viewport_w - 32.0, 340.0, 740.0)` for `480..1099 px`).
- **Bottom Bar:** `hide_empty_bar() -> true` (reclaims vertical space since `EconomyWindow` has no mutating footer actions).
- **Side Pane (`use_side`):** `410 px` desktop (`>= 1500 px`), `320 px` compact (`1280×720`) on the `Trade Goods` tab; disabled (`0 px`) on `Regional Markets`.

---

## 4. Wireframe / Layout at `1080p` & `1280×720` Compact

### 4.1 `1920×1080` Desktop Layout (`880 px` wide, `Trade Goods` Tab)

```text
┌─────────────────────────────────────────────────────────────────────────────────────────────────┐
│ [<] [>]  World Economy · Trade Goods · Year 12                                              [×] │ ← P1 Frame
├─────────────────────────────────────────────────────────────────────────────────────────────────┤
│ ┌─ SummaryStrip (4-col GridContainer, Illustrated.tile 120 px min) ───────────────────────────┐ │
│ │ [World Output: 14,820 LT] [Markets & Links: 9 / 14] [Specialties: 6] [Your Market: Trung Châu]│ │
│ └─────────────────────────────────────────────────────────────────────────────────────────────┘ │
│ [Tab: Trade Goods (36)]  [Tab: Regional Markets (9)]                                            │ ← TabBar
│ (All) (Herbs) (Ore) (Beast) (Special) [✦ Specialties Only]                                      │ ← KindFilterRow
│ [Search goods by name, class, or element… (Ctrl+F)     ] [Sort: Output ▾]          36 / 36     │ ← SearchSortRow
├───────────────────────────────────────────────────┬─────────────────────────────────────────────┤
│ GOODS LEDGER (36) (body scroll)                   │ TRADE GOOD DOSSIER (side: 410 px)           │
│ ┌───────────────────────────────────────────────┐ │ ┌──[64×64]──┐ Thiên Hỏa Tinh                │
│ │▌[32px] Xích Đồng                   420 LT     │ │ │ cutout    │ [Special] [Cực (5)] [El: Hỏa] │
│ │▌       Ore · Phàm (1) · Kim     0.88× · 280   │ │ └───────────┘ [Regional Specialty]          │
│ │ [32px] Ngưng Khí Thảo              390 LT     │ │ Base value: 420 LT · Weight: 1.5            │
│ │        Herb · Phàm (1) · Mộc    1.02× · 195   │ │ Specialty in: Bắc Minh                      │
│ │ [32px] Thiên Hỏa Tinh  [Specialty] 140 LT     │ │ ┌─────────────────┬───────────────────────┐ │
│ │        Special · Cực (5) · Hỏa  1.46× · 22    │ │ │ World Output    │ World Stock           │ │
│ └───────────────────────────────────────────────┘ │ │ 140 LT (1 reg)  │ 180 LT (Avg 1.38×)    │ │
│   (▌ = 4 px left cinnabar SelectedSealBar)        │ ├─────────────────┼───────────────────────┤ │
│                                                   │ │ Local Price     │ Arbitrage Spread      │ │
│                                                   │ │ 1.46× (613 LT)  │ +30% (Bắc Minh→Nam)   │ │
│                                                   │ └─────────────────┴───────────────────────┘ │
│                                                   │ TOP PRODUCING PROVINCES                     │
│                                                   │  [Xích Đồng Lĩnh [Main]           185 LT ›] │
│                                                   │ REGIONAL MARKET PRICES                      │
│                                                   │  Market         Idx    Unit   Stock  Supply │
│                                                   │  [Trung Châu ✦ 0.88×  13.2   280    240 ] │
│                                                   │ CRAFTING USES  [Artifacts] [Talismans]      │
└───────────────────────────────────────────────────┴─────────────────────────────────────────────┘
```

### 4.2 `1280×720` Compact Layout Adaptation (`compact == true` / `< 1500 px`)

- **`SummaryStrip`**: Switches from tall `Illustrated.tile` grid to a sleek **`38 px` single-row `HBoxContainer`** of `_make_compact_summary_pill` cards (`20×20` icon + `10 px` label + `13 px` value, full details preserved in `TooltipLayer` and `accessibility_name`) so sticky header chrome never crowds the `720p` ledger.
- **`GoodsToolbar`**: `header` tightens vertical separation (`4 px` vs `6 px`); `KindFilterRow` `HFlowContainer` wraps filter pills cleanly at `32 px` height without horizontal scroll.
- **`GoodDossier` (`side`)**: Narrows to **`320 px`** (`side_w = 320`), tightens `MarketPricesTable` column widths (`col_idx = 46`, `col_unit = 52`, `col_stk = 48`), and **hides `ColSupplyHeader` & the `Supply` column** (`if not compact`) so market rows never clip or scroll horizontally.

---

## 5. Interaction Flows & Keyboard / IME Shortcuts

| Input | Context | Behavior |
|---|---|---|
| `E` (rebindable `ui_open_economy`) or HUD Z2 `EconomyButton` | Map / HUD | Toggles `EconomyWindow` via `MapScreen._toggle_window("economy", econ_btn)`. |
| `Ctrl+F` | Anywhere inside `EconomyWindow` (when `tab == "goods"`) | Focuses `EconomySearch` (`_search`) and selects existing text. |
| Typing in `EconomySearch` | `Trade Goods` tab | `_on_search_changed` uses `TextNorm.fold()` for **diacritic-insensitive matching** against good `name`, `id`, `element` (code + `ELEMENT_LABELS` + localized), and `good_class` (code + `ProvinceWindow.good_name()`). Rebuilds **only** `body`/`side` via `_rebuild_goods_content()`, keeping `_search` mounted in `header` so **Vietnamese Telex / VNI IME composition is never dropped**. |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` or Gamepad `LT` / `RT` | `EconomyWindow` owns focus | Toggles between `"goods"` and `"markets"` tabs and emits `tab_selected(_tab)`. |
| `Esc` (`cancel_inline()`) | `EconomySearch` focused | 1) If `DisplayServer.has_feature(DisplayServer.FEATURE_IME)` and `DisplayServer.ime_get_text() != ""`: consumes `Esc` to let IME cancel composition without clearing search. 2) Else clears `_search_text`, releases focus, and moves focus to active tab button. 3) If search text is non-empty while unfocused on `goods` tab: clears search first. 4) Next `Esc` closes `EconomyWindow` via `WindowHost`. |
| Click / `Enter` on `GoodRow_<gid>` | `GoodsListBox` | Calls `select_good(gid)` and scrolls row into view (`_scroll_focused_into_view.call_deferred()`). |
| Click / `Enter` on `ProvJump_<pid>` | `GoodDossier` → `TopProvincesList` | Emits `open_requested("provinces", str(pid_i), "")` to open `ProvinceWindow` on that province (pushing `WindowHost` history). |
| Click / `Enter` on `MarketPriceRow_<mid>` or `TradeLink_<m1>_<m2>` | `GoodDossier` / `MarketCard` | Calls `select_focus(mid)` -> switches to `Regional Markets` tab, highlights `MarketCard_<mid>`, and scrolls it into view. |
| Click / `Enter` on `MarketGood_*` or `MarketSpec_*` chip | `MarketCard` | Calls `select_focus("good:" + gid)` -> switches to `Trade Goods` tab on `gid` (auto-clearing any conflicting filters). |
| Hover / `Q` / `F2` / Gamepad `Y` | Any summary pill, tab, filter, sort, good row, province jump, market row, chip, class price pill, or trade link | Opens structured `TooltipLayer` card (`ADR-0005`). |

---

## 6. Deep-Linking Contracts

`EconomyWindow` accepts deep-link targets via `WindowHost` (`set_pending_focus(target, sub)` before `show_view(v, section, is_locked)`) or in-place via `select_focus(target, sub)`:

| Caller | Call / Signal Emitted | `EconomyWindow` Resolution (`_apply_focus_state`) |
|---|---|---|
| **HUD Z2 / `E` Hotkey** | `open_window("economy", "", "")` | Opens on active tab (`"goods"` default) with default sort `"output"`. |
| **`ProvinceWindow` (`OpenWorldEconomyBtn`)** | `open_requested("economy", market_id, main_item_id)` | Passes `target = market_id`, `sub = main_item_id`: if `sub` is non-empty and matches a known good (e.g., `"xich_dong"` or `"good:xich_dong"`), opens **`Trade Goods`** tab directly on `main_item_id` (and records `_focused_market_id = market_id`); if `sub == ""` (e.g., empty province good), opens **`Regional Markets`** tab focused on `market_id` (or falls back to `"goods"` if `market_id == ""` for unattached/empty provinces). |
| **`ProvinceWindow` (`TradeGoodRow_<gid>` / `SecondaryGoodBtn_<sid>`)** | `open_requested("economy", "good:" + gid, "")` | Opens **`Trade Goods`** tab with `_selected_good_id = gid`, clears conflicting kind/specialty/search filters (`_ensure_good_not_filtered_out`), and scrolls row into view. |
| **`MarketWindow` (`MarketWorldEconomyBtn`)** | `open_requested("economy", market_id, "")` | Opens **`Regional Markets`** tab focused on `MarketCard_<market_id>` and scrolls it into view. |
| **In-window Cross-Links** | `select_focus("good:" + gid)` / `select_focus(other_market_id)` / `open_requested("provinces", pid, "")` | Jumps seamlessly between Dossier ↔ Markets ↔ `ProvinceWindow` inside `WindowHost` history (`history_max = 20`). |

---

## 7. Data Requirements (`ADR-0006` Pure-Peek)

- **Single Query Source:** `GameQuery.economy_view(s: GameSession) -> Dictionary` returns a deep copy with zero `WorldDB` or `session.rng` mutations:
  - Top-level: `season`, `year`, `player_market_id`, `player_region_id`, `player_region_name`, `summary`, `goods` (`36`), `markets`, `classes` (`9`).
  - `goods[]`: `id`, `name`, `kind`, `good_class`, `element`, `rarity`, `unit_value`, `weight`, `icon`, `class_icon`, `is_specialty`, `producing_regions`, **`qualifying_regions`** & **`specialty_region_names`** (exact `TradeGoods` Formula C qualification, B3), `world_output`, `world_stock`, `avg_price_mult`, `local_price_mult`, `local_scarcity`, `local_stock`, `local_unit_price`, `price_breakdown` (`base_value`, `class_price_mult`, `scarcity_factor`, `local_unit_price`), `min_market`, `max_market`, `top_provinces` (up to `6`, sorted descending), `market_prices` (sorted ascending by `unit_price`), `used_in_crafts`.
  - `markets[]`: `market_id`, `region_id`, `region_name`, `holder_name`, `is_player_here`, `avg_price_mult`, `total_output`, `total_stock`, `province_count`, `avg_access`, `specialties`, `top_goods` (up to `5`), `class_prices`, `links[]` (`other_market_id`, `other_region_name`, `flow_lt`, `direction`, `is_array` — read directly from persisted `flow_ab`/`flow_ba` on `mk_links`, B2).
  - **Caching (`ADR-0014`):** `GameQuery` caches `world_specialties` in `s._read_cache` keyed by `s.state_revision` so opening `EconomyWindow` or `provinces()` never recomputes world specialty maps redundantly within the same state revision.
  - **Null / Empty / Stale Handling:** Null or uninitialized `WorldDB` still lists all `36` catalogued goods and `9` classes with `0` active output; `{}` or `{"gone": true}` displays localized `ui.economy.no_data` inside a parchment inset without crashing.

---

## 8. Accessibility & Art Bible §4 Compliance

- **Palette & Contrast (`>= 4.5:1` text, `>= 3:1` graphics):**
  - Rosewood controls (`#2A1A12`, hover `#3B251A`, active `#462B1B`, `#FFF4DB`/`#E8D9B5` bone text, brass border `#C9A25A`).
  - Xuan parchment body/cards (`#E3D4AE`, `#EFE9D8`, row `#E8DBB9`, selected `#DFCCA0` + `4 px` left `#84191B` `SelectedSealBar` + `#C9A25A` gilt border), `#2B2118` ink text, `#6E4600` amber-on-parchment (never `#E0A040`/`#C9A25A` text on parchment), `#1E5E36` cheap green (`< 0.92×`), `#84191B` expensive red (`> 1.35×`).
- **Never Colour Alone:** Price multipliers pair colour with numeric `0.88×` / `1.46×` and formatted `unit_price`; specialties pair badge text + `✦` glyph; `You Are Here` and `Main Good` carry explicit pills; season-0 zero-flow links display `Idle (Turn 0)`.
- **Hit Targets & Focus (`Art Bible §7.12`):** Every button, filter pill, sort dropdown, good row (`>= 48 px` tall), province jump (`>= 36 px`), market price row (`>= 32 px`), good chip (`>= 32 px`), and trade link (`>= 32 px`) meets the `>= 32 × 32` layout px floor and uses `RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER)`.
- **AccessKit & Locale:** `_count_label` uses `AccessibilityServer.LIVE_POLITE`; every interactive control sets explicit `accessibility_name`; all strings/numbers/elements use `loc.t()` / `loc.fmt`; Vietnamese double-diacritics respect `1.35..1.55` line height.

---

## 9. Acceptance Criteria

- [ ] `[GdUnit]` **Pure-peek & `economy_view()` contract (`economy_query_test.gd`)**: `GameQuery.economy_view(s)` returns all `36` catalogued trade goods, `9` classes, consistent `world_output_lt` / `world_stock_lt` totals, Formula C `qualifying_regions` / `specialty_region_names` (B3), persisted `mk_links` `flow_ab` / `flow_ba` (B2), and `world_specialties` `s._read_cache` caching; mutating the returned snapshot leaves `WorldDB` and `session.rng` bit-identical; null / empty sessions handled safely.
- [ ] `[GdUnit]` **Ledger filtering, IME-safe search & sorting (`economy_window_test.gd`)**: Kind filters (`all`, `herb`, `ore`, `beast`, `special`), `SpecialtiesToggle`, `TextNorm.fold()` diacritic-insensitive search (`"huyen hoang"` matches `"Huyền Hoàng Thạch"`), in-place `_rebuild_goods_content()` keeping `_search` mounted for Vietnamese IME, and sorting (`output`, `local_price`, `rarity`, `name`) work deterministically.
- [ ] `[GdUnit]` **Deep-linking & Esc unwind (`economy_window_test.gd`)**: `show_view(v, "good:<id>")`, `select_focus("good:<id>")`, `select_focus("mk:<id>")`, and `select_focus("", "xich_dong")` route to the exact tab/row (auto-clearing conflicting filters); `ProvJump_<pid>` emits `open_requested("provinces", str(pid), "")`; `cancel_inline()` respects IME text -> search clear/blur -> window close.
- [ ] `[GdUnit]` **1280×720 Compact & VI/EN L10n (`economy_window_test.gd`)**: `desired_width_px(1280)` adapts cleanly; compact mode renders `38 px` single-row `_make_compact_summary_pill` strip, `320 px` dossier pane without `ColSupplyHeader`, `>= 32 px` hit targets, backgroundless trade-good icons, zero built-in `Control.tooltip_text`, and full `vi` / `en` `LocaleFormat` formatting (`C_ui = 1.0000`, `G_tofu = 0`).
- [ ] `[Screenshot]` Visually verified at `1280×720` and `1600×900`/`1920×1080` across both `Trade Goods` and `Regional Markets` tabs with crisp backgroundless icons and zero clipping.
