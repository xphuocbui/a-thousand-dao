# A Thousand Daos — Round 2 Side-by-Side Critique & Wave 5 Execution Plan

> **Status**: Ratified by the Overnight UI/UX Visual Polish Council (`2026-12-13`)
> **Council Seats**: `ux-art-director` (#110) · `ui-systems-architect` (#107) · `game-hud-strategist` (#108) · `player-playtester` (#109) · `ux-rules-scribe` (synthesis)
> **Automated Verification Baseline**: `run_l10n_ci.py --skip-godot` **0 violations** · Targeted GdUnit4 suites **100% PASS** · `tools/qa/crawl_ui.gd` **`657/657 screens | 0 text | 0 layout | 0 runtime | 0 orphan_delta`**
> **Visual Evidence Audited**:
> - `production/qa/evidence/uiux-council-2026-12-13/baseline/01-hud-map.png` – `18-game-menu.png`
> - `production/qa/evidence/uiux-council-2026-12-13/after/01-hud-map.png` – `18-game-menu.png` + `07b-way-glimpse-modal.png`
> - `production/qa/evidence/uiux-council-2026-12-13/after-1080p/{02-sect-window,09-province-window,15-rankings-window,16-abode-screen}.png`

---

## 1. Executive Verdict & Four-Pillar Progress

Waves 1–3 delivered a **massive, unmistakable prestige leap** across all four user pillars (`production/todo.md` §10.2), raising the 18-screen Council average from **`6.59 / 10` → `8.88 / 10`** (**`+2.29` pts**; **`8.91 / 10`** including the new `07b-way-glimpse-modal.png` showcase at **`9.4 / 10`**):

| User Pillar (`todo.md` §10.2) | Before | After W1–3 | Council Verification Summary |
|---|---:|---:|---|
| **I. Banish Cheap / Pixel-Like UI Symbols** | `4.5` | **`9.0`** (`+4.5`) | All 8 visible Wave 2A carved-brass assets (`frame_portrait_hero`, `badge_combat_jian`, `badge_lock_brass`, `badge_star_dao`, `medal_rank_1..3`, `seal_way_glimpsed`) passed 100% art cohesion; `Settings` (`18`), `Event Card` (`17`), `Combat` (`04`), `Beasts` (`13`), `Quests` (`14`), and `Market` (`10`) dropped flat stickers & clip-art. Only 5 legacy icons remain (`zoom_fit`, `sym_than_thuc`, `res_rating`, `status_warn`, `status_shield`). |
| **II. Eye-Candy & Smart Painted Asset Reuse** | `5.5` | **`9.2`** (`+3.7`) | Biggest single-screen jump: `Codex` (`2.4 → 9.2`, painted `Lynx & Tiger` portrait + jade/vermilion seals), `Places` tooltip (`6.0 → 8.9`, CK3-grade vista dossier), `Rankings` (`6.4 → 9.0`, Gold/Silver/Bronze Podium), `Abode` (`6.5 → 9.2`, painted `Ngưng Khí Thảo` herbs + growth bars), `Beasts` (`5.8 → 8.9`, Loyalty/Vitality gauges). |
| **III. Bespoke Dao Way Icons** | `4.0` | **`9.3`** (`+5.3`) | `WayGlimpseModal` (`07b`, **9.4**) is museum-grade; `The Way` (`07`, `5.0 → 9.1`) achieved full visual parity with `Đạo Đồ` via painted medallions on switcher cards, header, and graph Start/Notable/Capstone nodes. |
| **IV. Sect Portrait Alignment, Contrast & Proportions** | `4.5` | **`8.8`** (`+4.3`) | `SectWindow` (`02`, `5.9 → 9.2`) eliminated the portrait void cleanly; P0 ghost-text contrast bugs in `03`, `04`, `12` are **100% dead**; `Inventory` tooltip shrink-wraps cleanly; `Đạo Đồ` tooltip clears zoom bar; `Event Card` fits all 4 choices unclipped. Remaining P1s concentrated in `1080p` Top HUD `ResourceBox`, `Outliner` VI leaks, and `ProvinceWindow` narrow-drawer KPI wrap. |

---

## 2. Full 18-Screen (+ `07b`) Before → After Council Scoreboard

*(Composite Council scores out of `/10`, averaging pixel-verified ratings across `ux-art-director`, `ui-systems-architect`, `game-hud-strategist`, and `player-playtester`.)*

| # | Screen | Before | After W1–3 | Delta | Confirmed Wins & Remaining Nits (for Wave 5A) |
|---|---|---:|---:|---:|---|
| `01` | **HUD / Map** (`720p` / `1080p`) | `9.1` | **`8.8`** | `-0.3` | `720p` stays **`9.2`**; `1080p` (`7.8`) surfaced two P1 defects: top `ResourceBox` clips `14,628 → 14 ▲ +14,598` & `182y ▲ +80 y`, and `Outliner` leaks VI quests (`8 mùa`). |
| `02` | **Sect Window** (`720p` / `1080p`) | `5.9` | **`9.2`** | **`+3.3`** | `frame_portrait_hero` + docked nameplate eliminates portrait void; banner seal, 4 KPIs, Wonder/Hall chips & carved buttons shine. Nits: `720p` 2-char clip `Doãn Ngọc Hà...`; `"Founded / founded yr 120"`; triple checkmarks + `▶` in `1080p` `YOUR PLACE`. |
| `03` | **Character Overview** | `5.1` | **`9.0`** | **`+3.9`** | P0 ghost-text fixed (`Age`/`Rating` crisp ink); `frame_portrait_hero` aligns flush above full-width 10 trait medallions; `TIES` now visible above fold. |
| `04` | **Character Combat** | `4.8` | **`8.8`** | **`+4.0`** | Crisp header ink; 3-col painted `wards/` & `dao_do` medallions + micro-bars pull `DEFENCE` + `OFFENCE` + `SUSTAIN` above fold; zero flat `sym_*` stickers. |
| `05` | **Inventory** | `6.8` | **`8.5`** | **`+1.7`** | Shrink-wrapped `Phủ` tooltip (zero 40% tail!) + single-row EN filter chips! Nits: `widths.inventory = 0.50` squeezes right `SELECTED` pane; `ItemCardView` EN leaks (`Phàm phẩm Pháp khí`, `22 Linh thạch`); neon green border on `Canh Kim Kinh`. |
| `06` | **Đạo Đồ** | `7.9` | **`9.4`** | **`+1.5`** | Tooltip cleanly clears bottom-left zoom bar; unclipped `Search (Ctrl+F)`; `(Fire)` localized; carved brass Mastery badge. Minor: legacy `zoom_fit.png` on `Whole tree`. |
| `07` | **The Way Graph** | `5.0` | **`9.1`** | **`+4.1`** | Painted Way medallions + accent rails + progress bars + wax seals + painted atlas graph nodes + zoom bar inside canvas! Nits: sidebar clips `Kiếm Tâm Thông Minh · 5/...`; header `summary` clips `edge body,...`; `Hỏa Đạo` & `Đan Đạo` share orange-red orb; legacy `zoom_fit.png`. |
| `07b` | **Way Glimpse Modal** *(new)* | — | **`9.4`** | *(new)* | Museum-grade 3-card showcase (`Kiếm Đạo`, `Hỏa Đạo`, `Thời Đạo`). Nits: 5th facet clips off card bottom on all 3 cards at `720p`; raw red `✓` on selected card. |
| `08` | **Places Panel** | `6.0` | **`8.9`** | **`+2.9`** | Carved wood title bar restored; `Thiên Xu Tông` locked tooltip transformed into CK3 vista dossier; bottom `Open Market` unclipped. Nits: row 1 clips `Thiên Xu Tô...` next to `Here`; tooltip slightly touches bottom map-mode bar. |
| `09` | **Province Window** (`720p` / `1080p`) | `7.2` | **`7.8`** | `+0.6` | Painted `Linh Tuyền Thủy` bottle icon & unified tabs, **BUT** narrow drawer (`~440–480 px`) still wraps `Developmen/t` (`720p`) and `Populatio/n` + `Developm/ent` (`1080p`) mid-word. |
| `10` | **Market Window** | `7.6` | **`8.2`** | `+0.6` | Painted insect & scroll art, `1,000` stone pill, unclipped `Not at this settlement — read-only` footer. Nits: initial scroll clips top row; VI headers `TRÙNG NOÃN` / `TÀI LIỆU` & `Phàm · T0` in EN. |
| `11` | **Economy Window** | `8.4` | **`8.8`** | `+0.4` | Fits 4.5 goods rows + full `WORLD OUTPUT`/`WORLD STOCK` cards at `720p`. Nits: row-1 top digits clip `~6 px`; `LOCAL PRICE`/`ARBITRAGE` peek cut at bottom; `YOUR MARKET` clips `Thiên Tuyền Nguy...`. |
| `12` | **Codex Window** | `2.4` | **`9.2`** | **`+6.8`** | **Biggest turnaround!** All 4 P0 ghost-text bugs dead; unified rosewood tabs; jade/vermilion `Known`/`Seen` seals; lush painted `Lynx & Tiger` portrait. Nits: shave `6 px` off search bar to show entry #2 portrait; check `Seen` ink contrast `>= 4.5:1`. |
| `13` | **Beasts / Companions** | `5.8` | **`8.9`** | **`+3.1`** | Cartoon beetle & pink heart gone; `Báo Hổ` card filled with Combat/Upkeep tiles + Loyalty/Vitality bars + unclipped `Pack Resonance`. Nits: `"Ngự Thú"`, raw telemetry `"0.10 · 1000ms"`, `"2/sn"`, square `seal_vermilion` on `Full`. |
| `14` | **Journal / Quests** | `6.5` | **`8.7`** | **`+2.2`** | Unified tabs, EN badges (`Errand`, `Stage 1/2`), stone icon `200`, Quest #2 peeking above fold. Nits: `Travel to ...` looks flatter than heavy dark `Abandon` button; `"8 sn (~2)"` shorthand. |
| `15` | **Rankings Window** (`720p` / `1080p`) | `6.4` | **`9.0`** | **`+2.6`** | Carved Gold/Silver/Bronze Top-3 Podium + `1080p` Sect column & highlighted `Vô Danh (you)` row! Nits: `720p` table duplicates `#1–#3` below Podium; floating Power icon; `14 px` `res_rating` collapses to black `×`; repetitive dark dot in `1080p` Sect column. |
| `16` | **Abode Screen** (`720p` / `1080p`) | `6.5` | **`9.2`** | **`+2.7`** | Single `52 px` 4-col KPI strip + painted `Ngưng Khí Thảo` herbs + emerald growth bars + single clean `🔒 Harvest` lock! Tiny nit: `"2 LT (good)"` in seed dropdown + VI terms in `Build a Work`. |
| `17` | **Event Card** | `9.4` | **`9.8`** | **`+0.4`** | All 4 choices unclipped, EN-clean `Check breakdown:`, Sword Way medallion + carved badges. Last tiny blemish: flat purple-eye `sym_than_thuc.png` sticker + slight warm tint for `82%` pill. |
| `18` | **Game Menu (Settings)** | `7.8` | **`9.5`** | **`+1.7`** | Whisper-clean luxury parchment ledger (`Print over paint`). Nits: add `10 px` gap beside `Reset Seen Hints`; avoid slicing dropdown top under `LANGUAGE & NOTIFICATIONS`. |
| — | **18-Screen Average** *(excl. `07b`)* | **`6.59`** | **`8.88`** | **`+2.29`** | **`8.91 / 10`** including `07b` (`9.4`). Projected **`>= 9.35 / 10`** after Wave 5A! |

---

## 3. Ranked Fix List for Wave 5A (Zero-Defect Polish of `01–18`, `07b` & `1080p` HUD/Outliner)

### Priority 1 — Immediately Visible on Open (MUST Fix)
1. **[P1-1] `1080p` Top HUD `ResourceBox` Value Clipping (`src/ui/hud/resource_box.gd`, `hud_readouts.gd`):** At `1920×1080`, Spirit Stones clips `14,628 → 14 ▲ +14,598` and Lifespan collides `182y ▲ +80 y` despite `~600 px` of spare carved wood. Remove fixed/clamped `clip_text` width on primary value labels, allow `HBox` to expand to `value + delta` with `6 px` separation, and shorten `"182y left"` → `"182y"` when a numeric delta is rendered.
2. **[P1-2] `ProvinceWindow` Narrow-Drawer Mid-Word Wrap (`src/ui/windows/province_window.gd`):** Key `ResponsiveStatGrid` off **container/drawer width** (`< 520 px` → `2×2`, giving `~210 px`/tile) instead of viewport `compact`, eliminating `Developmen/t` (`720p`) and `Populatio/n` + `Developm/ent` + 3-line `Linh Tuyền Thủy` (`1080p`) completely.
3. **[P1-3] `1080p` `Outliner` EN Locale Leaks (`src/ui/hud/outliner_panel.gd`):** Route quest titles through the same `loc.resolve_data()` helper as `QuestsWindow` and replace hardcoded `"mùa"` (`8 mùa`, `12 mùa`) with `loc.tn(...)` (`8 seasons`).
4. **[P1-4] `07b-way-glimpse-modal` 5th Facet Clipping (`src/ui/dao_do/way_glimpse_modal.gd`):** Trim `~12–14 px` vertical card padding so all **5 of 5 Facets** render cleanly above the fold at `1280×720`, and replace raw red Unicode `✓` with `seal_jade.png`.
5. **[P1-5] EN/VI Mixed Copy & Raw Telemetry (`item_card_view.gd`, `market_window.gd`, `abode_screen.gd`, `beasts_window.gd`, `quests_window.gd`):**
   - `ItemCardView`: Localize EN subtitle (`Phàm phẩm Pháp khí`), `"No affixes (Phàm phẩm)"`, and footer (`"22 Linh thạch"` → `"22 Spirit Stones"` / icon).
   - `MarketWindow`: Localize `TRÙNG NOÃN` / `TÀI LIỆU` section headers (`ui.inv.kind.*`) and `Phàm · T0` tier labels.
   - `BeastsWindow`: Localize `Ngự Thú` → EN `Beast Taming`, replace `"0.10 · 1000ms"` raw telemetry with `"10% Synergy · 1.0s CD"`, and expand `"2/sn"` → `"2/season"`.
   - `AbodeScreen`: Replace `"2 LT (good)"` in seed dropdown with stone icon / `"2 Spirit Stones"` and localize EN `BUILD A WORK` descriptions where overlays exist.
   - `QuestsWindow`: Expand `"8 sn (~2)"` → `"8 seasons (~2)"`.

### Priority 2 — Layout, Hierarchy & Visual Rough Edges
6. **[P2-1] `02-sect-window` Nameplate Clip, Copy Dupe & `YOUR PLACE` Icons (`sect_window.gd`):** Widen compact portrait column `116 → 128 px` (or trim nameplate padding/icon) so `Doãn Ngọc Hành` never clips at `720p`; change `"Founded / founded yr 120"` → `"Yr 120"`; replace triple checkmarks (`● ● ✓`) and raw `▶` in `1080p` `YOUR PLACE` with one crisp painted indicator per row.
7. **[P2-2] `07-the-way-graph` Header/Sidebar Truncation & `Đan Đạo` Contrast (`way_graph_view.gd`, `dao_way_icons.gd`):** Place the 3 `theme_stats` pills on a compact sub-row below `summary` so the mechanical pillar never truncates (`edge body,...`); give sidebar node counts (`5/151 · 8 pts`) a dedicated compact line/right badge so `Kiếm Tâm Thông Minh` never clips it; override `dan` (`Đan Đạo`) in `DaoWayIcons` to a jade-glowing cauldron/alchemy medallion to separate it from orange-red `Hỏa Đạo`.
8. **[P2-3] `05-inventory` Squeezed `SELECTED` Pane (`assets/data/ui_windows.json`, `inventory_window.gd`):** Raise `widths.inventory` `0.50 → 0.60` (matching `sect`/`character`/`market`) so `SELECTED` gets `~260 px` unclipped at `720p`.
9. **[P2-4] `15-rankings-window` Non-Duplicate Podium Table & Header Icon (`rankings_window.gd`):** Start the scrollable table at `#4` when the Top-3 Podium is shown (putting `#4`–`#7 (you)` above the fold at `720p`!); dock the Power icon right beside the `Power` header (no 40 px gap); add muted sect subtitles to `720p` podium cards; remove repetitive dark dots before every sect name in `1080p`.
10. **[P2-5] `14-journal-quests` Action Hierarchy (`quests_window.gd`):** Frame `Travel to <Place>` as a proper secondary wood/parchment button and visually demote `Abandon` so players never misclick Abandon.
11. **[P2-6] `10-market-window` & `11-economy-window` Scroll Snap & Dossier Fit (`market_window.gd`, `economy_window.gd`):** Reset initial left-list scroll (`scroll_vertical = 0`) and add `4 px` top list padding so row #1 never clips; give `Economy`'s `YOUR MARKET` tile `stretch_ratio = 1.35` (`Thiên Tuyền Nguyên 106%`); tighten right dossier vertical spacing `~16 px` so `LOCAL PRICE` / `ARBITRAGE` either display cleanly or stay neatly below fold.
12. **[P2-7] `08-places-panel` Row 1 Name & Tooltip Clamp (`places_panel.gd`):** Move `Here` chip to row 2 beside `Great seat` so `Thiên Xu Tông` renders unclipped on row 1; clamp bottom of locked tooltip clear of the bottom map-mode bar.

### Priority 3 — Micro-Polish
13. **[P3-1] `12-codex-window` (`codex_window.gd`):** Shave `6 px` off search input height so entry #2 (`Hàn Tích — Cold Spine`) displays its portrait above the fold; verify dimmed `Seen` ink meets `>= 4.5:1`.
14. **[P3-2] `18-game-menu` (`game_menu.gd`):** Add `10 px` separation between `Reset Seen Hints` and its toggle; adjust scroll padding so `LANGUAGE & NOTIFICATIONS` doesn't slice a dropdown top edge.
15. **[P3-3] `05-inventory` & `17-event-card` Color Harmony:** Tone `Canh Kim Kinh`'s bright green rarity border closer to warm Art Bible jade `#14523B` and lift dark-tile labels `+10%`; warm `17`'s `82% · Divine Sense` pill background `~5%`.

---

## 4. Disjoint Execution Plan — Wave 5A & Wave 5B

> **Strict Disjoint File Ownership**: No two parallel lanes within Wave 5A or Wave 5B touch the same `.gd`, `.json`, or `.png` file.

### Wave 5A — Zero-Defect Polish of Existing Screens + `HUD` / `Outliner` (6 Disjoint Parallel Lanes)

| Lane | Disjoint Owned Files | Exact Deliverables |
|---|---|---|
| **5A-1 (HUD & Outliner)** | `src/ui/hud/resource_box.gd`, `src/ui/hud/hud_readouts.gd`, `src/ui/hud/outliner_panel.gd`, `src/ui/hud/alert_row.gd` | Fix P1-1 `1080p` `ResourceBox` clipping (`14,628`/`182y`); fix P1-3 `Outliner` VI quest & `mùa` leaks; elevate `Outliner` with painted category icons, quest stage pips & `24×24` pinned portraits; group `Z1a` Alert Row (crimson blocking left, advisory right). |
| **5A-2 (Province, Places, Sect)** | `src/ui/windows/province_window.gd`, `src/ui/windows/places_panel.gd`, `src/ui/windows/sect_window.gd` | Fix P1-2 `Province` container-width `2×2` KPIs (`< 520 px`); fix P2-7 `Places` row-1 `Here` chip & tooltip clamp; fix P2-1 `Sect` `720p` nameplate width, `Yr 120`, and single-icon `YOUR PLACE` rows. |
| **5A-3 (Inventory, Market, Economy)** | `assets/data/ui_windows.json`, `src/ui/windows/inventory_window.gd`, `src/ui/windows/item_card_view.gd`, `src/ui/windows/market_window.gd`, `src/ui/windows/economy_window.gd` | Fix P2-3 `widths.inventory = 0.60` & P3-3 rarity border/label lift; fix P1-5 `ItemCardView` EN parity; fix P2-6 & P1-5 `Market` scroll snap + EN section/tier labels; fix P2-6 `Economy` row-1 clip, `YOUR MARKET` `1.35` stretch, and dossier spacing. |
| **5A-4 (The Way & Glimpse)** | `src/ui/dao_do/way_graph_view.gd`, `src/ui/dao_do/way_glimpse_modal.gd`, `src/ui/dao_do/dao_way_icons.gd` | Fix P1-4 `WayGlimpseModal` 5th facet fit & `seal_jade` checkmark; fix P2-2 `WayGraphView` header stat sub-row & sidebar progress line; override `dan` (`Đan Đạo`) to jade alchemy/cauldron medallion in `DaoWayIcons`. |
| **5A-5 (Beasts, Quests, Rankings, Abode)** | `src/ui/windows/beasts_window.gd`, `src/ui/windows/quests_window.gd`, `src/ui/windows/rankings_window.gd`, `src/ui/windows/abode_screen.gd` | Fix P1-5 `Beasts` EN copy & `"10% Synergy · 1.0s CD"` + `status_warn` capacity glyph; fix P2-5 & P1-5 `Quests` `Travel` vs `Abandon` hierarchy & `"8 seasons"`; fix P2-4 `Rankings` table starting at `#4` + docked Power icon + `720p` podium sects + drop `1080p` Sect dots; fix P1-5 `Abode` `"2 Spirit Stones"` & `Build a Work` EN copy. |
| **5A-6 (Codex, Settings, Event)** | `src/ui/windows/codex_window.gd`, `src/ui/windows/game_menu.gd`, `src/ui/windows/centre_window.gd` | Fix P3-1 `Codex` search height & `Seen` `>= 4.5:1` contrast; fix P3-2 `GameMenu` `Reset Seen Hints` `10 px` gap & scroll fold; fix P3-3 `CentreWindow` warm `82%` pill tint. |

### Wave 5B — High-ROI Untouched Screens + Nano Banana Batch 2 (5 Disjoint Parallel Lanes)

*(Zero file overlap with Wave 5A — can run concurrently with or immediately after Wave 5A!)*

| Lane | Disjoint Owned Files | Exact Deliverables |
|---|---|---|
| **5B-Art (Nano Banana Batch 2 — 5 In-Place + 1 Optional)** | `assets/icons/ui/zoom_fit.png`, `assets/icons/symbols/sym_than_thuc.png`, `assets/icons/hud/res_rating.png`, `assets/icons/ui/status_warn.png`, `assets/icons/ui/status_shield.png` *(+ optional `badge_quest_sect.png`)* | 128×128 RGBA carved antique-brass/jade medallions (transparent BG, zero thick black outline): **(1) `zoom_fit.png`** brass viewfinder (upgrades `01`–`18`, `06`, `07`); **(2) `sym_than_thuc.png`** jade-gold third-eye (takes `17-event-card` to **10/10**); **(3) `res_rating.png`** brighter gilt martial crest (fixes 14 px black `×` dot in `03`/`04`/`15`); **(4) `status_warn.png`** brass-cinnabar warning bell/triangle (`13-beasts` `Full` & bottlenecks); **(5) `status_shield.png`** bronze-jade buckler (finishes legacy `status_*` eradication + boosts `FightScreen`). |
| **5B-1 (`RelationshipsWindow`)** | `src/ui/windows/relationships_window.gd` | ROI `9.5/10` — Upgrade to `WindowUiHelpers.tab_strip()`, `Illustrated.icon_entry_card()` / `portrait_banner_row()` (`48–56 px` `frame_portrait_hero` sockets), realm + sect pills, center-0 attitude gauge + bond wax seals (`tie_*.png`, `seal_jade`/`seal_vermilion`), compact quick-verb pills. |
| **5B-2 (`NewsWindow`)** | `src/ui/windows/news_window.gd` | ROI `9.0/10` — Upgrade to `WindowUiHelpers.tab_strip()` filters (`All`, `World`, `Sect`, `Personal`, `Great Projects`), painted domain medallions (`IconEntryCard`), `divider_brass_filigree` season breaks, and inline jump chips (`[View Place ›]`, `[View Person ›]`). |
| **5B-3 (`WikiWindow`)** | `src/ui/windows/wiki_window.gd` | ROI `8.5/10` — Align with `Codex` & `Places`: `WindowUiHelpers.tab_strip()` / `header_meta_bar()`, `IconEntryCard` index rows, and framed `112 px` `EntryArt` headers reusing `traits/`, `arts/`, `trade_goods/`, `items/`, `buildings/`. |
| **5B-4 (`FightScreen` & Fighter Plates)** | `src/ui/fight/fight_screen.gd`, `src/ui/fight/fighter_card_view.gd`, `src/ui/fight/fight_chip.gd` | ROI `8.5/10` — Upgrade fighter plates with `frame_portrait_hero` sockets + realm medallions + `DaoWayBadge` crests + clean dual Vitality/Ward bars, inheriting the new `status_shield.png` and stripping any remaining flat `sym_*` pips. |

*(Deferred Stretch — Wave 5C only if time permits after Wave 5 verification: `src/ui/windows/refining_window.gd`, `src/ui/windows/talisman_screen.gd`, and `src/ui/windows/succession_screen.gd` onto `TabStrip` + `HeaderMetaBar` + `DaoWayBadge` + `35%` chrome ceiling.)*

---

## 5. Wave 5 Final Verification Gate

1. **Automated Suites**:
   - `python -I tools/run_l10n_ci.py --skip-godot` → **0 violations**
   - `python -I tools/run-tests-balanced.py tests/unit/ui/ tests/integration/ --jobs 8` → **100% PASS**
   - `tools/qa/crawl_ui.gd` → **`0 text | 0 layout | 0 runtime | 0 orphan_delta`**
2. **Live Screenshot Verification (`production/qa/evidence/uiux-council-2026-12-13/wave5/` & `wave5-1080p/`)**:
   - Re-capture modified `720p` (`02`, `05`, `07`, `07b`, `08`, `09`, `10`, `11`, `12`, `13`, `14`, `15`, `16`, `17`, `18`) + `1080p` (`01`/`02`/`09`/`15`/`16` proving `ResourceBox` unclipped, `Outliner` EN-clean, `Province` `2×2` zero wrap).
   - Capture first live `after/` shots of the 4 newly upgraded Wave 5B screens: `19-relationships.png`, `20-news-chronicle.png`, `21-wiki.png`, `22-fight-screen.png`.
   - Council Round 3 quick visual sign-off confirming **zero P1s remaining** and **>= 9.3 / 10** average!
