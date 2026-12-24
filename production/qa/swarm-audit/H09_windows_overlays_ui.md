# H09 Regression Audit — Windows, Overlays, Shared Components & Rosewood Kit

**Scope (read-only):**
- Screenshots inspected directly: `production/qa/evidence/v1-vs-v2/{character,sect,market,wiki}_v1_vs_v2.png` (`2592×810` side-by-side composites; left = v1 Godot 4.7.1, right = v2 built `dist/` at `1280×720`).
- Codebase audited: **129 files** across `v2/apps/web/src/ui/{windows,overlays,components,tooltip,shell}/**` (all **24 window folders**: 4 flagship + 18 secondary + 2 full-screen `dao_do`/`fight`, and all **10 overlay `.tsx` files** = 9 overlays + `HudOverlaysMount.tsx`) + `v2/apps/web/src/theme/{rosewood,kit_ornaments}.css`, cross-checked against `v2/crates/sim-api/src/command.rs`, `v2/crates/sim-session/src/`, and read-only v1 `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\ui\`.

---

## Executive Summary & Clean Passes

| Check | Result | Notes |
| --- | --- | --- |
| `<PlaceholderArt>` renders | **0 active usages** | Only legacy definition + export remain (`PlaceholderArt.tsx:10`, `components/index.ts:8`, legacy prop `FocusComparison.tsx:35,130`). |
| Raw `#hex` outside `src/theme/` | **0** | All styling uses `--ttd-*` CSS custom properties. |
| Raw `rgb()/rgba()/hsl()` outside `src/theme/` | **0 active** | Only unused `PlaceholderArt.tsx:36` (`hsl(300 100% 50% / 0.42)` + `magenta`). |
| Missing static `/assets/` literals & manifest sets | **0** | `ITEM_FILE_SET` 153/153, `TRADE_GOOD_SET` 62/62, `INSECT_SET` 8/8, `BANNER_SET` 24/24, `BEAST_PORTRAIT_SET` 16/16, `BUILDING_SET` 21/21, `TIE_SET` 11/11, `places/1..1494.webp` 1494/1494, `market TRADE_GOOD_ICON_SET` 53/53, `seal_jade.png` & `frame_portrait_realm_0..4.png` all present. (Dynamic `artIconUrl` gap flagged below.) |
| `< 10px` fonts | **5 violations** | `rosewood.css:573`, `FightBottomTrays.tsx:399,405`, `FormationBoard.tsx:292,302`. |
| Unstyled dark boxes in parchment panels | **0** | All `var(--ttd-lacquer-*)` hits inside panel windows are intentional header ribbons, image-overlay pills, icon sockets, or progress tracks with gold/parchment text. |
| TS ↔ Rust `Command` struct field parity | **0 field mismatches** | All literal `op`/`action`/`verb` strings match Rust handlers. However, **11 Rust `Command` variants are never wired** anywhere in `v2/apps/web/src/`. |
| Invalid `navigateToWindow()` targets / empty `onClick` / `TODO`/`FIXME` | **0** | All 24 window folders are mounted in `WindowIconRail.tsx`. |

**Severity Totals:** **1 P0** · **18 P1** · **11 P2**

---

## 1. Visual & Layout Regressions (`v1-vs-v2` Screenshots)

> **Pixel verification note on `OnboardingHintBanner`:** On first glance at `1280×720` thumbnails the Hint banner looks like it covers the bottom of open drawers. Sampling `character_v1_vs_v2.png` directly shows `y=628` parchment `(217,201,163)`, `y=632` dark rosewood bottom border `(35,19,12)`, `y=636` 4px map gap `(68,83,91)`, and `y=640` hint brass top border `(114,93,50)`. So `zIndex: 40` (drawer) vs `zIndex: 22` (hint) is **not** a z-index overlap — it is a **tight 4px visual crowding** caused by `bottom: 142` (`y=578`) + cramped scroll height inside the narrower drawer.

### P0-01 — Wiki Backend Truncation (`500` of `15,779`) + Substring Misclassification Drops Terms (`89 → 50`) and Hides Entries
- **Screenshot proof:** `wiki_v1_vs_v2.png` — v1 shows `Wiki · Entries (479)`, `TERMS: 89` (starting with `Spirit Stones`, `Spiritual Qi`, `Cave Abode`, `Cultivation Base`...); v2 shows `Wiki · Entries (15779)` (no thousands separator) and `TERMS: 50` (starting with `Đạo Đồ`, `The Way`, `Thiên Nguyên Calendar`, `Tại hạ`, `Đồng môn` with CJK mixing).
- **Code proof:**
  - `v2/crates/sim-session/src/views/story.rs:447-450` pushes all glossary/realm/trait/art/effect/dao_node/item/named_item/sect (`15,779` total), then runs `entries.truncate(500)` whenever `query` and `category` are both `None`.
  - `v2/apps/web/src/ui/windows/wiki/route.tsx:73-77` always fetches `{ kind: "wiki_index", query: foldedQuery || null, category: null }`, so client-side tab bucketing silently loses ~15,279 entries (`effect`, `dao_node`, `item`, `named_item`, `sect`, and most `art`s) whenever the search box is empty.
  - `v2/apps/web/src/ui/windows/wiki/wiki_helpers.ts:212-254` (`classifyWikiEntry`) matches naive English/Vietnamese substrings across `body_markup` (`"seal"`, `"tie"`, `"fire"`, `"water"`, `"metal"`, `"pill"`, `"herb"`, `"ward"`), pushing ~39 glossary terms out of `TERMS` into other tabs.
  - `v2/apps/web/src/ui/windows/wiki/route.tsx:103` silently returns **all** entries (`data?.entries ?? []`) if a category bucket is empty instead of showing an empty state.
  - `v2/apps/web/src/ui/windows/wiki/route.tsx:142` renders raw unformatted `(${data.total})`.
- **Fix:**
  1. Pass the active tab's canonical backend `category` (or server-side paginated query + per-category counts `counts_by_category`) in `wiki_index` instead of fetching `category: null` and truncating at `500`.
  2. Classify glossary/realm/trait/item/art entries strictly by `entry.category` (and explicit ID prefixes/manifest tags), never by free-text substring search inside `body_markup`.
  3. Remove the `bucket.length > 0 ? bucket : (data?.entries ?? [])` fallback at `wiki/route.tsx:103`.
  4. Format `data.total` with `formatNum(data.total, 0)` and reconcile whether `effect`/`dao_node` belong in dedicated sub-chapters or behind search (matching v1's curated 479-entry Codex or clearly labeling the split).

### P1-01 — Flagship Drawer Width Regression (`571px` vs v1 `794px`, **`-223px`** at `1280×720`)
- **Screenshot proof:** ALL 4 screenshots (`character`, `sect`, `market`, `wiki`) are ~28% narrower in v2 than v1. Effects observed:
  - `character_v1_vs_v2.png`: 3-column Overview squishes labels (`Health / 400 / 400`, `Linh / lực / 56`, `Thần / thức / 68`, `Toxicity / 0 / 0% / penalty`, `Heart / demon / 0 / backlash`), clips bottom of `LINH CĂN` (`"Purity from innate root..."`) and pushes the entire quick-links footer bar below the fold.
  - `sect_v1_vs_v2.png`: `MEMBER ROSTER` is pushed to the bottom edge; `Character ›` / `Places ›` footer is scrolled out of view.
  - `market_v1_vs_v2.png`: item titles truncate heavily (`Singing Luan Bell Canon (Minh Lo...`); bulk goods list clips at row 2 (`Cửu U Hoàng Thạch`).
  - `wiki_v1_vs_v2.png`: 8 category tabs wrap onto 2 lines (`Formations`, `Guides` orphaned), reducing grid viewport height; row 5 clips; footer hint scrolls out of view.
- **Code proof:** `v2/apps/web/src/ui/shell/ui_windows_config.ts:46-47` applies `compactShare = Math.min(0.48, Math.max(UI_PANEL_SHARE, share * 0.72))` whenever `viewportWidth < 1500`. At `1280px`, a `0.62` override shrinks to `0.446` (`571px`), vs v1's `794px`. `inventory` (`0.60`) shrinks `768px → 560px` (`-208px`); `news` (`0.58`) shrinks `742px → 560px` (`-182px`).
- **Fix:** Align compact-mode share in `ui_windows_config.ts:46-47` with v1 `assets/data/ui_windows.json` (e.g. `Math.min(0.62, share)` capped only to leave room for the right rail & minimum map strip, e.g. `viewportWidth - 110`, yielding `~760–794px` for flagship panels at `1280×720`) and make panel footers sticky (`flexShrink: 0` outside the scrollable body in `ShellWindowHosts.tsx` or flex-column height fill).

### P1-02 — Character Overview: Mixed EN/VI Labels, Hardcoded Vietnamese in EN Slot & Raw ID Leak
- **Screenshot proof:** `character_v1_vs_v2.png` — top strip mixes `Luyện Khí · Early` and leaks raw `p5267`; cultivation box says `Luyện Khí · Early · Layer 2` (while top bar says `Qi Refining · Early 43%`); Vitals mixes `Health`, `Linh lực`, `Thần thức`, `Vitality`, `Toxicity`, `Heart demon`.
- **Code proof:**
  - `v2/apps/web/src/ui/windows/character/CharacterOverviewTab.tsx:183`: `label: uiText(lang, "Linh lực", "Linh lực")` (should be `"Spiritual Power"` in EN).
  - `v2/apps/web/src/ui/windows/character/CharacterOverviewTab.tsx:190`: `label: uiText(lang, "Thần thức", "Thần thức")` (should be `"Divine Sense"` in EN).
  - `v2/apps/web/src/ui/windows/character/route.tsx:121`: renders raw `{data.person_id}` (`p5267`) directly in the header status strip.
  - `v2/apps/web/src/ui/windows/character/character_helpers.ts:36-41`: `TALENT_SPECS` sets `enLabel` identical to Vietnamese (`"Ngộ tính"`, `"Căn cốt"`, etc. — matches v1 style, though confirm consistency if EN mode should gloss them).
  - `v2/apps/web/src/ui/windows/character/route.tsx:107` & `CharacterTabs.tsx:103,163`: screenshot displays **`-12,509`** for `combat_rating` (verify ratings computation in `sim-world`/`sim-session` — `view_character.rs:142` allows negative `f64`).
- **Fix:** Replace EN strings at `CharacterOverviewTab.tsx:183,190` with `"Spiritual Power"` and `"Divine Sense"`; hide raw `data.person_id` (move to `title` tooltip or `?dev=1`); ensure `realm_name` follows active locale (`formatRealm(data.realm_index, lang)`); audit why `combat_rating` returned `-12,509` in live Y200 data.

### P1-03 — Character Overview: Client-Side Fabricated Cultivation/Vital Formulas
- **Code proof:** `v2/apps/web/src/ui/windows/character/CharacterOverviewTab.tsx:140-154` fabricates `baseRate = 6.0 * (1 + cultSpeedBonus / 100)`, `layerReq = 39 * 1.45^(level - 1)`, `estMaxHp = 400 * ...`, `estLinhLuc = 56 * ...`, `estThanThuc = 68 * ...` in React instead of reading authoritative values from `CharacterView`.
- **Fix:** Expose exact `tu_vi_req`, `tu_vi_rate_season`, `hp_cur`/`hp_max`, `linh_luc_max`, `than_thuc_max`, and root multiplier (`×0.5` shown in v1 `LINH CĂN: 3-ROOT ×0.5`) on `CharacterView` and render them directly with zero duplicated formulas.

### P1-04 — Character Window: Wrong Action on `Ascend to Observer View` + Own-Sheet `Interact` Tab Position
- **Code proof:**
  - `v2/apps/web/src/ui/windows/character/route.tsx:193-224` (button click at `:203`): `"Ascend to Observer View"` calls `navigateToWindow("world_legends", data.person_id)` instead of invoking observer mode (`set_observer_mode` / opening `observer_journal`).
  - `v2/apps/web/src/ui/windows/character/character_helpers.ts:21-27`: `CHARACTER_TABS` puts `interact` at index `0` (6 tabs total, contradicting the comment `"5 v1 tabs"` at `character/route.tsx:148`) even when viewing `data.is_player === true` (where it renders only a redirect stub).
  - `v2/apps/web/src/ui/windows/character/CharacterInteractTab.tsx:117`: `Challenge Duel` passes hardcoded `seed: "20261224"` to `run_practice_fight`.
- **Fix:** Wire `Ascend to Observer View` to `set_observer_mode` (or confirmation prompt matching v1) + open observer HUD; hide or disable `Interact` tab when `data.is_player === true` (or move after `Fate & life` for NPCs); derive duel seed deterministically from live world year/season + fighter IDs (or backend-assigned seed).

### P1-05 — Market Window: Missing Header Metadata, Price Rounding Mismatch & Incomplete Tabs vs v1
- **Screenshot proof:** `market_v1_vs_v2.png` — v1 header reads `Tùng Hạ Thị · Market Town (T0–T3) · Open` with carry weight `3/30 wt ›`. v2 header says generic `Market`; sub-bar omits tier range `(T0–T3)`, Open/Closed status, and carry weight. Button displays `Buy (13)` while `Total:` reads `13.3 (+0.5 wt)`.
- **Code proof:**
  - `v2/apps/web/src/ui/windows/market/route.tsx:221`: omits tier range, open/closed status pill, and carry-weight pill.
  - `v2/apps/web/src/ui/windows/market/MarketDetailPane.tsx:183` formats `totalCost` with 1 decimal (`13.3`), while `:199` formats button label with `formatNum(totalCost, 0)` (`Buy (13)`).
  - `v2/apps/web/src/ui/windows/market/route.tsx:332-442`: `Sell` tab sells fixed `qty: 1` with no Selected Detail pane/breakdown; `Pavilion` tab is only a market-switcher grid (missing v1 `_build_pavilion_tab` curated Pavilion stock & detail pane); `Auctions` tab lacks v1 `_build_claim_box_panel` and `_build_consign_pane`; missing `_build_disruption_banners`.
- **Fix:** Include market tier range, status badge, and carry weight in the header/status bar; use matching rounding (`Math.ceil(totalCost)` or consistent precision) between `Total` and `Buy (...)`; restore Sell qty/detail pane, Pavilion curated lots, Claim Box, consignment, and disruption banners.

### P1-06 — Sect Window: Hardcoded `GREAT_SECTS_CATALOG` Instead of Live Sim Data + Unwired Tabs/Actions
- **Screenshot proof:** `sect_v1_vs_v2.png` — v1 shows `Rogue cultivator (tán tu)`, `Sect here: none · Other sects here: none`, large sunlit mountain banners, and footer buttons; v2 shows `#1` raw rank prefix, smaller/darker banner thumbnails, `844 members` only on the active sect (missing member counts on `Tùng Đào Cung` and other 5 Great Sects), and `Join Sect` enabled with no seat-location check shown.
- **Code proof:**
  - `v2/apps/web/src/ui/windows/sect/sect_helpers.ts:32-115`: `GREAT_SECTS_CATALOG` hardcodes all 7 sects' names, hanzi, alignment, specialty, seat label, and banner URLs. `SectGreatList.tsx:157` renders member count only when `isCurrent`.
  - `v2/apps/web/src/ui/windows/sect/route.tsx:266`: `Join Sect` button is enabled without displaying whether the player is currently at the sect's seat.
  - Missing v1 tabs/panels vs `sect_window.gd`: Teaching/Scripture Pavilion (`_build_teaching_manuals`), Sect Shop/Pavilion (`_build_pavilion_and_treasury`), Diplomacy action buttons (read-only list only), Challenge Sect Head / Claim Succession / Atone Expulsion / Dispatch Disciple Errand, Seat Facilities, Beast/Talisman/Enforcement Halls, Sect Wonders, Sovereign Steering.
- **Fix:** Replace `GREAT_SECTS_CATALOG` with a live `ViewReq` field returning all surviving/Great Sects with live member counts, alignments, seats, and specialties; gate/explain `Join Sect` with seat-presence status; wire the missing sect `Command` variants (see Section 3).

---

## 2. Secondary Windows, Full-Screen Screens, Overlays, Shared Kit & Theme Findings

### P1-07 — Inventory Hardcodes Pawn Market `"mk:s1"`
- **Code proof:** `v2/apps/web/src/ui/windows/inventory/route.tsx:113`: `dispatchWindowCommand({ kind: "pawn_item", market_id: "mk:s1", item_id: item.id })`.
- **Fix:** Resolve the player's current local market ID from world/inventory view (`data.local_market_id ?? null`) and disable/explain Pawn when no local market is present.

### P1-08 — Rankings `Wealth`, `Renown`, and `Beasts` Tabs Are Fake Sorts of Combat `matches`
- **Code proof:** `v2/apps/web/src/ui/windows/rankings/route.tsx:107-111`:
  ```ts
  if (ladderTab === "wealth" || ladderTab === "renown" || ladderTab === "beasts") {
    return [...base].sort((a, b) => b.matches - a.matches || b.rating - a.rating);
  }
  ```
  `sects` tab (`:114-125`) also aggregates only from the top 500 combat rows rather than live sect hegemony data.
- **Fix:** Add backend `category`/`sort_by` on `ViewReq::Rankings` returning authoritative Wealth (LT), Renown, Beast Power, and Sect Hegemony rankings.

### P1-09 — Economy Trends Chart Uses Fabricated `Math.sin` / `Math.cos` Curves & Hardcoded Years/Eras
- **Code proof:** `v2/apps/web/src/ui/windows/economy/economy_helpers.ts:74-100` (`buildEconomyTrendSeries`) fabricates 12 years (`190..201`), hardcoded era bands (`"Quiet Era"`, `"Trade Surge"`), and sinusoidal curves (`Math.sin(i * 0.72) * 0.04`, `Math.cos(i * 0.61) * 0.07`, `Math.sin(i * 0.85) * 0.09`). Also v1 tabs `arbitrage`, `auctions`, `wonders` are not distinct tabs in v2 (`overview`, `goods`, `sects`, `markets`, `trends`), and `TRADE_GOODS_CATALOG` (`economy_helpers.ts:41`) is a static 28-item subset.
- **Fix:** Feed `HistoricalChartCanvas` from real recorded seasonal history on `EconomyDetailView` (or display an honest `"History recording starts on Y{current}"` empty state until history exists). Restore `Arbitrage`, `Auctions`, and `Wonders` tabs.

### P1-10 — World Legends Hardcodes 6 Relics & Fabricates Chart Time Series
- **Code proof:**
  - `v2/apps/web/src/ui/windows/world_legends/world_legends_helpers.ts:60-72`: `LEGENDARY_RELICS` is a static 6-entry array with hardcoded era notes (`"Founding Age"`, `"Storm Era"`, etc.), rendered by `WorldLegendsTabs.tsx:155-190`.
  - `v2/apps/web/src/ui/windows/world_legends/world_legends_helpers.ts:75-120`: `buildLegendsChartData` fabricates `active_sects`, `fallen_sects`, `hegemon_peak`, `avg_roster` using `Math.sin(i * 0.9) * 0.06` and `Math.cos(i * 0.7) * 0.1`.
  - Missing v1 tabs vs `world_legends_window.gd`: `dynasties`, `arcs`, `ledger` (v2 only has `eras`, `wars`, `relics`, `immortals`).
- **Fix:** Pull live legendary relics and recorded era snapshots from `WorldLegendsView`; add `dynasties`, `arcs`, and `ledger` tabs.

### P1-11 — Character Finder Drops Unloaded Pages on Sort/Watched Filter & Never Hydrates Watch State
- **Code proof:**
  - `v2/apps/web/src/ui/windows/character_finder/route.tsx:148`: `watchedIds` is initialized to empty `new Set()` in local React state — reopening Finder forgets every watched NPC.
  - `v2/apps/web/src/ui/windows/character_finder/route.tsx:161-177`: when `watchedOnly || sortMode !== "rating"`, it only filters/sorts `rowsRef.current.values()` (loaded 500-row pages), silently hiding the remaining ~5,500+ NPCs.
- **Fix:** Hydrate `watchedIds` from `observer_dashboard` / backend watch list, and push `sort_mode` and `watched_only` parameters into `ViewReq::CharacterFinder` so pagination stays accurate across all NPCs.

### P1-12 — `MapContextMenu` Passes Wrong Entity ID Types to `market` and `sect`
- **Code proof:**
  - `v2/apps/web/src/ui/overlays/MapContextMenu.tsx:194-200`: `navigateToWindow("market", placeId || provinceId)` passes a place ID (`l*`) or province ID (`v*`) instead of a market ID (`mk:*`).
  - `v2/apps/web/src/ui/overlays/MapContextMenu.tsx:201-206`: `navigateToWindow("sect", sectId || provinceId)` passes a province ID (`v*`) as `sect_id` when `sectId` is empty.
- **Fix:** Pass `market_id` only when known (or open `market` with `""` so it defaults to local market); disable or hide `"Open Sect"` when `sectId` is absent (or resolve via `province_detail.owner_sect_id`).

### P1-13 — `GodModeDrawer` Opens Item Picker for NPC/Place/Sect Secondary Targets & Hardcodes `flag: true`
- **Code proof:**
  - `v2/apps/web/src/ui/overlays/GodModeDrawer.tsx:208`: Secondary ID `"Pick"` button always calls `openPickerFor("secondary", "item")`, even for `edit_tie`, `force_duel` (needs NPC), `relocate_npc` (needs place), and `edit_sect_politics` (needs sect).
  - `v2/apps/web/src/ui/overlays/GodModeDrawer.tsx:128`: sends `flag: true` unconditionally for every `god_mode_op`.
- **Fix:** Add `secondaryPickerMode` per op in `god_mode_catalog.ts` (including place/sect picker modes) and expose explicit toggle state when an op consumes `flag`.

### P1-14 — `TitleNewGameModal` Never Closes on New Game & Silently Coerces Invalid Seeds
- **Code proof:**
  - `v2/apps/web/src/ui/overlays/TitleNewGameModal.tsx:148-156`: after `new_game` returns `world_summary`, `bumpRevision()` runs and a banner displays, **but `onClose()` is never called**, leaving the player stuck on the title modal.
  - `v2/apps/web/src/ui/overlays/TitleNewGameModal.tsx:145`: non-numeric seeds silently fall back to `data?.current_seed ?? "7"` with zero validation warning.
  - `v2/apps/web/src/ui/overlays/TitleNewGameModal.tsx:281`: defaults new protagonist name to `data.active_player_name ?? ""`.
- **Fix:** Call `onClose()` after successful `new_game` (plus clear stale window/full-screen stacks), validate seed inline with an error notice, and start with blank/placeholder name.

### P1-15 — `GameMenuOverlay` Writes Wrong Year/Season Metadata to Newly Saved Slots
- **Code proof:** `v2/apps/web/src/ui/overlays/GameMenuOverlay.tsx:157-158`: sets `year: query.data?.slots[0]?.year ?? 0, season: query.data?.slots[0]?.season ?? 0` — copying **slot 0's** date instead of the live simulation's current year/season!
- **Fix:** Read active `year`/`season` from `SimSessionContext` / `world_summary` (or return metadata inside `save_snapshot` reply).

### P1-16 — `FightBottomTrays`, `FormationBoard`, and `rosewood.css` Violate the `10px` Minimum Font Floor
- **Code proof (5 exact lines):**
  - `v2/apps/web/src/ui/windows/fight/FightBottomTrays.tsx:399`: SVG `<text fontSize={7.5}>No Qi</text>`
  - `v2/apps/web/src/ui/windows/fight/FightBottomTrays.tsx:405`: SVG `<text fontSize={8}>` (polarity glyph)
  - `v2/apps/web/src/ui/windows/fight/FormationBoard.tsx:292`: SVG `<text fontSize={9}>` (slot art name)
  - `v2/apps/web/src/ui/windows/fight/FormationBoard.tsx:302`: SVG `<text fontSize={8.5}>` (slot condition)
  - `v2/apps/web/src/theme/rosewood.css:573`: `.ttd-rail-hotkey { font-size: 9px; }`
- **Fix:** Raise all 5 values to `>= 10` (`var(--ttd-text-xs)` / `10px`), widening SVG badge rects slightly (e.g., `No Qi` pill `width={42} height={14}`, polarity circle `r={7.5}`, slot plate `height={28}`) so text fits cleanly without clipping.

### P1-17 — `fight_dashboard_data.ts` Builds Unverified `/assets/icons/arts/art_${snake}.png` URLs (404 Risk)
- **Code proof:** `v2/apps/web/src/ui/windows/fight/fight_dashboard_data.ts:145`: returns `` `/assets/icons/arts/art_${snake}.png` `` unconditionally without checking a disk-verified `Set` first (unlike `asset_resolvers.ts`!). Any combat art whose ID doesn't match an exact filename triggers an HTTP 404 console error before `onError` swaps to `SYM_FORMATION_ICON`.
- **Fix:** Guard `artIconUrl()` with a disk-verified `ART_ICON_SET` (generated or mirrored from `assets/icons/arts/*.png`), falling back to `SYM_FORMATION_ICON` before setting `<image href>` / `<img src>`.

### P1-18 — `WindowIconRail` Lacks Scroll Overflow When Height Drops Below `~620px` (or in Dev Mode)
- **Code proof:** `v2/apps/web/src/ui/shell/WindowIconRail.tsx:95-96` sets `maxHeight: "calc(100vh - 180px)"` (`540px` at `720p`) with **no `overflowY: "auto"`**. The 24 tiles = 12 rows × 36px + 11 × 4px = `476px`; with `top: 62` → `y=538` (`devMode` `topOffsetPx: 90` → `y=566`, only `~34px` above `TurnControls` at `y~600`). At shorter viewports (`< 660px`), bottom rail buttons (`refining`, `talismans`, `tribulation`, `succession`) overflow behind `TurnControls`.
- **Fix:** Add `overflowY: "auto"` + `scrollbarWidth: "thin"` to `RAIL_STYLE` in `WindowIconRail.tsx:86-98`.

---

## 3. Unwired Rust `Command` Variants & Missing v1 Parity Controls

The following **11 Rust `Command` variants** in `v2/crates/sim-api/src/command.rs` have **zero references** anywhere in `v2/apps/web/src/`:

| Command | Expected Window | Priority | Fix |
| --- | --- | --- | --- |
| `set_cong_phap_slot` | `character` (Equipment tab) | **P1** | Add v1 `_build_chooser` slot selector to equip/swap/clear Cong Phap slots in `CharacterTabs.tsx`. |
| `meditate_heart_demon` | `character` (Overview / Fate) | **P2** | Add `"Meditate (Tâm Ma)"` action button when `data.tam_ma > 0`. |
| `set_retreat_wake_prefs` | `abode` (Retreat section) | **P2** | Wire closed-door retreat auto-wake toggles & season cap. |
| `sect_buy_item` | `sect` (Treasury & Works) | **P1** | Restore v1 `_build_pavilion_and_treasury` shop purchase controls. |
| `sect_learn_manual` | `sect` (Teaching / Pavilion) | **P1** | Restore v1 `_build_teaching_manuals` learn buttons. |
| `sect_diplomacy` | `sect` (Diplomacy tab) | **P1** | Add `ally`/`truce`/`war`/`denounce` buttons on `sect/route.tsx:318-353`. |
| `challenge_sect_head` | `sect` (Overview / Roster) | **P2** | Add leadership challenge button for eligible members. |
| `claim_sect_succession` | `sect` (Overview) | **P2** | Add succession claim button when sect head seat is vacant/eligible. |
| `atone_sect_expulsion` | `sect` (Overview) | **P2** | Add penance/atone action for expelled cultivators. |
| `dispatch_disciple_errand` | `sect` / `relationships` | **P2** | Add disciple errand dispatch dropdown & button. |
| `possess_npc` | `character` / `observer_journal` | **P2** | Add `"Possess"` button in Observer mode character sheets. |

### Major Secondary Window Section Gaps vs v1 (P2 Parity Backlog)
- **`character`** (`2,090` vs v1 `10,288` LOC): missing tribulation bottleneck/buff badges, talisman pouch subrow/guard inspector, combat sustain telemetry, Dao Do & crafts summaries, destiny perk cards, and Biography v2 sections (Life Trajectory, Ambition strip, Memories timeline, Fallen Epitaph banner, Chapters).
- **`abode`** (`1,119` vs v1 `4,472` LOC): missing alchemy cauldron quick-view, `tinh_tam` card, scavenge ruins, rent/no-home onboarding states, `tu_linh` GP cut.
- **`beasts`** (`713` vs v1 `4,698` LOC): missing swarm budget bar, cull chooser, inline confirm, dead beast notice, B5 bar.
- **`barter`** (`522` vs v1 `3,189` LOC): missing dedicated Tier-1 vs Tier-2 tab split & Tier-2 selected inspector.
- **`refining`** (`1,004` vs v1 `5,486` LOC): missing commission toggle, inline tiebreak/variant radios, grade odds bar, upgrade diff/locks, masterwork re-attune card.
- **`talismans`** (`1,005` vs v1 `3,926` LOC): missing pouch snapshot card, sourcing hints drawer, confirm-seal modal.
- **`tribulation`** (`590` vs v1 `3,495` LOC): missing wave-seal tracker, preflight omens, ascension ritual panel, odds/setup insets, survival vs failure outcome views.
- **`succession`** (`621` vs v1 `3,115` LOC): missing epitaph & karma breakdown, custom birth panel, heir legacy estate detail, perk extra section (`HEIRLOOM_LEGACY_ITEMS` at `succession_helpers.ts:19-28` is a static 4-item preview).
- **`quests`** (`528` vs v1 `2,252` LOC): missing rumor leads & stories tabs.
- **`provinces`** (`759` vs v1 `5,027` LOC): missing incoming travelers section, class production / trade-good economy tab.

---

## 4. P2 Hygiene, Raw ID Leaks & Localization Issues

1. **Raw internal IDs displayed in UI:**
   - `v2/apps/web/src/ui/windows/barter/route.tsx:153,203-209` — `<EntityLink label={activePartnerId} />` and `<select>` `<option>` list raw `p*` IDs instead of NPC names.
   - `v2/apps/web/src/ui/windows/news/route.tsx:148` — `<EntityLink key=... entityKey={eid} label={eid} />` renders raw entity IDs (`p*`, `s*`, `v*`).
   - `v2/apps/web/src/ui/windows/relationships/route.tsx:104` — header pill displays raw `{data.person_id}`.
   - `v2/apps/web/src/ui/overlays/PlacesPanelOverlay.tsx:223,372` — header subtitle shows raw `resolvedPlaceId`; Great Project badge shows raw `data.great_project_id`.
   - `v2/apps/web/src/ui/overlays/CompanionMaterialPicker.tsx:277` — renders raw `{row.person_id}` pill badge.
   - `v2/apps/web/src/ui/overlays/ObserverJournalOverlay.tsx:238-246` — Watch ID & Replay ID inputs require typing raw IDs (`p1 / s1 / l1`, `preview_0`) instead of pickers.
   - `v2/apps/web/src/ui/windows/sect/route.tsx:167` — renders `#1` without tooltip/label (`Hegemony #1`).
   - `v2/apps/web/src/ui/windows/character/route.tsx:121` (already counted in P1-02).
2. **`PlacesPanelOverlay` province cap:** `v2/apps/web/src/ui/overlays/PlacesPanelOverlay.tsx:91` fetches `{ kind: "province_list", offset: 0, limit: 40 }` with no pagination or total check — worlds with `>40` provinces silently truncate the Atlas selector.
3. **`CompanionMaterialPicker` item/cultivator caps:** `v2/apps/web/src/ui/overlays/CompanionMaterialPicker.tsx:130,145` fetches single pages (`limit: 120` items, `limit: 80` cultivators) with no paging when searching larger inventories/rosters.
4. **`PerkPickerOverlay` English-only hints & misleading element icon:**
   - `v2/apps/web/src/ui/overlays/PerkPickerOverlay.tsx:41-50` — `PERK_MECHANIC_HINTS` is hardcoded English-only (never switches for `vi`).
   - `v2/apps/web/src/ui/overlays/PerkPickerOverlay.tsx:212` — calls `resolveElementIcon(offer.perk_id)` on non-element perk IDs (`dao_cot`, `dan_tam`, etc.), which silently falls back to `elem_kim.png` (`asset_resolvers.ts:359-361`).
5. **Unused legacy `PlaceholderArt` module & prop:**
   - `v2/apps/web/src/ui/components/PlaceholderArt.tsx:1-74` (uses raw `magenta` + `hsl(300 100% 50% / 0.42)`) is still exported in `v2/apps/web/src/ui/components/index.ts:8` despite 0 usages.
   - `v2/apps/web/src/ui/components/FocusComparison.tsx:35,130` retains misleading `showPlaceholderArt?: boolean` prop (actually renders painted `resolveItemIcon`).
   - *Fix:* Remove `PlaceholderArt.tsx` export (or mark deprecated/dev-only) and rename `showPlaceholderArt` → `showIcon`.
6. **`market_helpers.ts` duplicated icon logic & `wiki_helpers.ts` hash-random icons:**
   - `v2/apps/web/src/ui/windows/wiki/wiki_helpers.ts:197-209,352` assigns unrelated icons via `stableAssetHash(entry.slug)` across `TERM_FALLBACK_POOL` (e.g., generic terms displaying `pill_truc_co_dan.png` or `season_spring.png`).
   - `v2/apps/web/src/ui/windows/market/market_helpers.ts:35-51` duplicates a smaller `TRADE_GOOD_ICON_SET` (53 items vs `asset_resolvers.ts`'s 62-item `TRADE_GOOD_SET`) and reimplements `resolveItemIconUrl` instead of reusing `resolveItemIcon`.
7. **Character portrait dock name truncation:** In all 4 v2 screenshots, `PlayerPortraitDock` clips `CensusMortal_11` to `CensusMor...` (`96px` wide plaque); minor polish item if longer names are allowed.
8. **Missing hotkeys on 3 rail items:** `WindowIconRail.tsx:43,48-49` leaves `fight`, `tribulation`, and `succession` without shortcut badges (acceptable for crisis/arena screens if intentional; document or assign).
9. **Mixed-language `en` strings:** `codex/route.tsx:86` (`"Opening Thiên Thư codex..."`), `market/MarketShadowDeskTab.tsx:145` (`"Thiên Xu Watch"`), `sect/route.tsx:188` (`"(tán tu)"`), `character/CharacterOverviewTab.tsx:337` (`"(tán tu)"`), `character/CharacterTabs.tsx:85` (`"(tán tu)"`) — acceptable lore glosses, though align with v1 consistency.
10. **Isolated WASM sessions for `dao_do` / `fight`:** `DaoDoScreen.tsx` (`bootstrapDaoSession`) and `FightScreen.tsx` (`bootstrapFightSession`) bootstrap dedicated session handles rather than reusing the shell's live `SimSessionContext` (verify state sync back to main world after allocating Dao nodes / running duels).
11. **Small `wiki/route.tsx` polish:** `wiki/route.tsx:142` & `:155` both show total count (`Entries (15779)` and jade pill `15779`), duplicating the unformatted number on the same row.

---

## 5. Priority Fix Order

1. **P0-01** — Fix `build_wiki_index` pagination/category filtering (`story.rs:447-450`), `wiki/route.tsx:73-77,103,142`, and `wiki_helpers.ts:212-254`.
2. **P1-01** — Restore v1 flagship drawer widths in `ui_windows_config.ts:46-47` (`571px → ~760–794px` at `1280×720`) + sticky footer bars.
3. **P1-02 / P1-03 / P1-04** — Fix `CharacterOverviewTab.tsx:183,190` (`Spiritual Power` / `Divine Sense`), replace client-fabricated formulas with `CharacterView` fields, fix `Ascend to Observer View` target, hide raw `person_id`, hide own-sheet `Interact` tab, investigate `-12,509` rating.
4. **P1-07 / P1-12 / P1-13 / P1-14 / P1-15** — Fix functional bugs: hardcoded `"mk:s1"` pawn market, `MapContextMenu` ID mismatch, `GodModeDrawer` secondary picker mode, `TitleNewGameModal` not closing on `new_game`, `GameMenuOverlay` saving slot 0's date.
5. **P1-08 / P1-09 / P1-10 / P1-11** — Replace fake `matches` sorts (`rankings`), synthetic `Math.sin`/`Math.cos` trend curves (`economy`, `world_legends`), hardcoded `LEGENDARY_RELICS`, and partial-page sort/watch bug (`character_finder`).
6. **P1-05 / P1-06 + Section 3** — Complete `market` (`Buy (13)` vs `13.3`, header metadata, Sell/Pavilion/Claim Box), replace static `GREAT_SECTS_CATALOG`, and wire the 11 unreferenced Rust `Command` variants.
7. **P1-16 / P1-17 / P1-18** — Fix the 5 `< 10px` fonts, guard `artIconUrl()` with a verified `Set`, and add `overflowY: "auto"` to `WindowIconRail`.
