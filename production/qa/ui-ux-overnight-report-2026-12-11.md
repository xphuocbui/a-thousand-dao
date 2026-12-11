# Overnight UI/UX & Paradox Eye-Candy Overhaul — Executive Morning Report

- **Date:** 2026-12-11
- **Branch:** `feat/ui-ux-windows-symbols-eyecandy`
- **HEAD Commit:** `fa16a785b` (5 commits landed over base `f771a2ff6`)
- **Engine:** Godot 4.7.1 (`docs/engine-reference/godot/VERSION.md`)
- **Worktree:** `C:\Users\xphuo\.t3\worktrees\my-game\feat-ui-ux-windows-symb-c16644a8b8961277`

---

## 1. Executive Summary & Final Swarm Verdict

| Metric | Outcome |
|---|---|
| **Swarm Verdict** | **9.8 / 10 — APPROVED / SHIP IT** (Unanimous across Round 3 Sign-Off) |
| **`@uiux-director`** | **9.8 / 10** |
| **`@playtester-rpg`** | **9.8 / 10** |
| **`@playtester-gse`** | **9.7 / 10** |
| **P0 Blockers / Regressions** | **0 P0 blockers · 0 regressions** across all **29** final screenshots (`1600×900` & `1280×720`) |
| **Total Assets Added / Upgraded** | **120** game art PNGs + **2** QC contact sheets (`122` PNGs in branch diff) |
| **Total OpenAI API Spend** | **~$0.28 USD** (`$0.279` across **27** `gpt-image-2.6-sunburst` `quality="low"` calls) |
| **Codebase Scope (`f771a2ff6..fa16a785b`)** | **55** scripts touched under `src/` (`+17,468 / -3,497` lines across 29 window/panel screens, Fight, DaoDo, HUD, Tooltips, Theme, Chrome) |

The entire UI layer has been elevated from mixed parchment prototypes and plain text walls to a cohesive **Victoria 3 / Europa Universalis V** caliber **Rosewood Campaign Table** interface (`design/art/art-bible.md`): inline painted symbols woven into prose, stats, costs, and nested tooltips; painted realm crests, event banners, duel arena backdrops, and carved brass/lacquer chrome; zero layout clipping, raw developer IDs, kanji alert glyphs, modal overlap, or missing-texture magenta stripes across desktop (`1600×900`+) and compact (`1280×720`) viewports.

---

## 2. Commits Landed on `feat/ui-ux-windows-symbols-eyecandy`

1. **`f29fae73d`** — `feat(ui): add UiSymbols inline engine, 104 symbols/crests/ornaments & UI helpers` *(222 files changed, +9,895 / -21)*
   - Generated Track 1 (`$0` 4× SSAA PIL/NumPy inline symbols + HD `ui/status_*` & `zoom_fit` upgrades) and Track 2 (`gpt-image-2.6-sunburst` `quality="low"` Realm Crests, missing window/achievement medallions, and 6 carved ornaments + `_1x` pairs).
   - Created `UiSymbols` (`src/ui/theme/ui_symbols.gd` + `assets/data/ui_symbols.json`), upgraded `RosewoodTheme`, and added crawl-safe `WindowUiHelpers` (`rtxt`, `sym_rtxt`, `icon_pill`, `warn_banner`, `filigree_rule`).
   - Fixed live missing-asset bug (`achievement_earned.png`) and completed Z2 right-dock medallions (`win_quests`, `win_news`, `win_codex`, plus `win_beasts`, `win_economy`, `win_wiki`).

2. **`67969f6b9`** — `feat(ui): Wave 0B/1 Paradox chrome, nested tooltips, HUD & S-tier windows` *(24 files changed, +5,687 / -1,211)*
   - Overhauled shared multiplier chrome (`WindowHost`, `FullScreenHost`, `GameWindow`, `Illustrated`, `ItemCardView`, `FighterCardView`) and `TooltipLayer` (dark rosewood header plaque, concept icon, brass lock pin, inline `[[term]]` icons, auto-decorated jade/cinnabar breakdowns).
   - Overhauled HUD (`AlertRow` painted pennants replacing raw kanji + modal/window occlusion fix, `OutlinerPanel` medallions & 720p overflow fix, `ToastStack`, `OnboardingHintBanner`, Z3 Realm Crest, Z4/Z5 icons).
   - Shipped S-tier windows: `CentreWindow` (Events & Mercy + choice clipping fix), `FocusComparison`, `CharacterWindow` (all 6 tabs), `InventoryWindow` (left-pane clipping fix + etched sockets), `QuestsWindow`, `TribulationScreen`, and `TalismanScreen` (removed duplicate back button).

3. **`909822fac`** — `feat(ui): Wave 2 Paradox iconography & UX overhaul across all remaining 23 windows` *(27 files changed, +5,453 / -1,267)*
   - Upgraded all remaining trade/economy (`MarketWindow`, `BarterWindow`, `EconomyWindow`, `AuctionHouse`), social/ranks (`SectWindow`, `RelationshipsWindow`, `RankingsWindow`, `BeastsWindow`, `CompanionMaterialPicker`), world/crafting (`ProvinceWindow`, `AbodeScreen`, `RefiningWindow`, `BuildPreflightStrip`, `PlacesPanel`, `TextPanel`, `MapContextMenu`, `GameMenu`), and narrative/meta (`NewsWindow`, `WikiWindow`, `CodexWindow`, `SuccessionScreen`, `PerkPickerOverlay`) surfaces.
   - Added shared safeguards in `Illustrated.inset` heading auto-wrap and `CodexWindow` Side clipping.

4. **`5634cf4b6`** — `feat(ui): Increment Round 1 — Swarm consensus HUD, windows, Fight, DaoDo & eye candy` *(59 files changed, +5,618 / -934)*
   - Added 8 painted Event Card header banners (`event_*.png`), 1 Heavenly Tribulation storm banner (`tribulation_storm.png`), and 3 `$0` procedural ornaments (`seal_vermilion.png`, `seal_jade.png`, `watermark_bagua.png`).
   - Refined HUD (3-cluster desktop sidebar + symmetrical 7×2 720p grid, collapsible `MusicPlayerWidget` pill, Top Bar empty-slot collapse + `104y left`, map-table framing, End-Turn lacquer CTA, slim `FullScreenHost` header, `OnboardingHintBanner` suppression in fights/modals/auctions).
   - Unified `FightScreen` with dark-lacquer smoked-bronze plates, defeated `DEFEATED` stamp, element emblems, and `FightLogView` inline icons; upgraded `DaoDoScreen` floating zoom pill + `SideTreeView` Bagua watermark & node glyphs; polished Economy, Barter, Auction, Abode, Province, Events, Quests, Tribulation, Perk, Succession, Beasts, Picker, and News.

5. **`fa16a785b`** — `feat(ui): Increment Round 2 — Swarm 9->10/10 polish, Arena backdrops, TopBar music dock & 720p perfection` *(33 files changed, +3,812 / -697)*
   - Added 3 painted Duel Arena backdrops (`arena_pine_ridge.png`, `arena_sect_courtyard.png`, `arena_tribulation_sky.png`), upgraded gleaming gold-rimmed `seal_vermilion.png`, and added faceted `sym_rarity_gem.png`.
   - Docked `MusicPlayerWidget` into empty Z1 Top-Bar fretwork (`268×28` desktop / compact `[♪ ⏸ ⏭ 🔊 ▾]` at 720p), added 2px gilt inner map-table frame, Z3 Portrait Name ribbon, Z5 TurnNote banner above End-Turn, centered End-Turn seasonal blossom, vivid 2px gold Z4 active map-mode underline, shared `style_active_tab`, and automatic bottom `add_scroll_fade` across `GameWindow`s.
   - Closed all Round 2 Swarm items across Fight (single bottom `DEFEATED` seal, 3 Arena backdrops), DaoDo/SideTree (anchored tooltip, lifted Bagua, Capstone gold halo), Character/Inventory/Focus, Abode/Economy/Market/Settings, and Events/Quests/Tribulation/Codex/Succession/Beasts/News.

---

## 3. New Visual Art & Iconography Inventory

**Totals:** **120** game art PNGs added/upgraded (+ **2** QC sheets committed) with total OpenAI spend **~$0.28 USD** (`$0.279` across **27** `gpt-image-2.6-sunburst` `quality="low"` calls logged in `build/ui-eyecandy-raw/`).

| Batch / Track | Count | Method & Cost | Destination & Contents |
|---|---:|---:|---|
| **Inline Symbols & HD UI Upgrades** | **81** | `$0.00` (4× SSAA PIL + NumPy) | **75** PNGs in `assets/icons/symbols/` (`11` standard + `11` colourblind element emblems, `2` variant elements `elem_huyet`/`elem_hu_khong`, `3` damage-type badges `dmg_*`, `48` `sym_*` combat/cultivation/craft/world/semantic symbols including `sym_positive_up_cb`/`sym_negative_down_cb`) + **6** `64×64` HD upgrades in `assets/icons/ui/` (`status_combat`, `status_lock`, `status_shield`, `status_star`, `status_warn`, `zoom_fit`) |
| **Painted Realm Crests** | **5** | `~$0.045` (5 × `1024×1024` `low`) | `assets/icons/symbols/realm_{luyen_khi,truc_co,ket_dan,nguyen_anh,hoa_than}.png` (`128×128` RGBA cutouts) |
| **Missing UI & Window Medallions** | **7** | `~$0.063` (7 × `1024×1024` `low`) | `assets/icons/ui/`: `achievement_earned.png` (fixes live missing-asset bug), `win_quests.png`, `win_news.png`, `win_codex.png`, `win_beasts.png`, `win_economy.png`, `win_wiki.png` |
| **Carved UI Ornaments (`2×` + `_1x`)** | **12** (6 sets) | `~$0.039` (3 sheets `low`) | `assets/ui/ornaments/` + `assets/ui/kit.json`: `divider_brass_filigree`, `header_ribbon_wood`, `corner_flourish_brass`, `crest_socket_realm`, `rarity_ribbon_mask`, `tooltip_pin_brass` |
| **Event & Tribulation Banners** | **9** | `~$0.099` (9 × `1536×1024` `low`) | `assets/art/ui_banners/`: `event_{alchemy,ambush,hermitage,market,road,ruin,sect,spirit_vein}.png` (`960×260`) + `tribulation_storm.png` (`960×220`) |
| **Painted Duel Arena Backdrops** | **3** | `~$0.033` (3 × `1536×1024` `low`) | `assets/art/ui_banners/`: `arena_pine_ridge.png`, `arena_sect_courtyard.png`, `arena_tribulation_sky.png` (`1280×440` RGB) |
| **Procedural Ornaments & Gem** | **4** | `$0.00` (4× SSAA PIL + NumPy) | `assets/ui/ornaments/`: `seal_vermilion.png` (upgraded gold-rimmed), `seal_jade.png`, `watermark_bagua.png`; plus `assets/icons/symbols/sym_rarity_gem.png` (faceted rarity pip) |

---

## 4. Core Engine & Shared Chrome Upgrades

- **`UiSymbols` (`src/ui/theme/ui_symbols.gd` + `assets/data/ui_symbols.json`):** Pure `RefCounted` presentation registry (zero simulation/session imports per ADR-0006) with lazy texture caching, `ResourceLoader.exists()` path validation, automatic `red_green` colourblind `_cb` swapping, dynamic prefix routing (`elem:`, `realm:`, `trait:`, `building:`, `status:`, `buff:`, `debuff:`, `stance:`, `counter:`, `effect:`, `ward:`, `insect:`, `trade_good:`, `item:`, `art:`, `tech:`, `place:`), `[[term]]` glossary iconization, BBCode escaping, and `auto_decorate_line()`.
- **`RosewoodTheme` (`src/ui/theme/rosewood_theme.gd`):** Loads crisp `64×64` element/damage PNG emblems in `element_icon_texture()`, configures `PaperRichText` and `WoodRichText` `RichTextLabel` defaults, and adds rarity/ribbon helpers.
- **`WindowUiHelpers` (`src/ui/windows/window_ui_helpers.gd`):** Adds crawl-safe `rtxt()`, `sym_rtxt()`, `icon_pill()`, `warn_banner()` (using `status_warn.png`), `filigree_rule()`, `style_active_tab()`, and `add_scroll_fade()` / `sync_scroll_fade()` bottom gradient overlays.
- **`Illustrated` (`src/ui/windows/illustrated.gd`):** Replaces `1px` `ColorRect` rules with `divider_brass_filigree_1x.png`, adds dark bottom-scrim framing on `framed()`, adds `realm_badge()`, `rarity_ribbon()`, `corner_flourishes()`, `icon_tile_compact()`, heading auto-wrap inside `inset()`, and non-magenta fallback guards in `tex()`.
- **`GameWindow` (`src/ui/windows/game_window.gd`):** Supports optional icon headers + filigree rules in `section()`/`section_in()`, `rich_row()`, `status_lock.png` in `lock_badge()`, centered `32×32` `_dismiss_btn` on reply strips, and automatic bottom scroll fade on window scroll containers.
- **`WindowHost` & `FullScreenHost` (`src/ui/windows/window_host.gd`, `full_screen_host.gd`):** Carved dark-rosewood title plaques with `28×28` `win_<kind>.png` emblems, brass-trimmed `<`/`>`/`×` chrome with back-target tooltips, textured rosewood backdrops, slim top bar, and live read-only Spirit Stones & Season header pill.
- **`TooltipLayer` (`src/ui/tooltip/tooltip_layer.gd`):** Paradox nested tooltips featuring dark carved-rosewood header banners + `28×28` concept icons, compact `tooltip_pin_brass_1x.png` lock pin, per-depth drop-shadows, self-link guard, `16×16` inline icons on `[[term]]` links (preserving O(1) `_view_links`), and `UiSymbols`-decorated jade/cinnabar breakdown rows.

---

## 5. Overall HUD & Full-Screen Workshops

- **Main Map HUD (`src/ui/greybox/map_screen.gd`, `src/ui/hud/*`, `src/ui/audio/music_player_widget.gd`):**
  - **Z1 Top Bar:** Empty-slot collapse, `104y left` lifespan formatting, `HudReadouts` inline breakdown tooltips, and docked `MusicPlayerWidget` pill inside the Top-Bar fretwork (`268×28` desktop / compact `116×28` `[♪ ⏸ ⏭ 🔊 ▾]` strip at `1280×720`).
  - **Map Frame & Z3 Portrait:** 2px gilt inner map-table frame with drop shadow, Z3 Portrait Name ribbon + corner Realm Crest emblem.
  - **Z2 Right Dock & Outliner:** 13/13 painted `win_*.png` medallions, 3-cluster desktop sidebar, symmetrical `7×2` `1280×720` dock grid (fixing `Outlin...` truncation and orphan slot), Outliner circular person medallions, companion icons, and `status_warn.png` deadlines.
  - **AlertRow & Banners:** Replaced all raw CJK kanji with painted `UiSymbols` icons inside semantic lacquer/brass pennants (`alert_row.gd`), suppressed overlap when windows/menus/modals/panels are open, and suppressed `OnboardingHintBanner` in fights, modals, and auctions.
  - **Z4 Toolbar & Z5 End Turn:** Brass toolbar divider + vivid 2px bright-gold active map-mode underline; centered End-Turn seasonal blossom CTA, active Focus icon + inline yield preview, and above-frame `TurnNote` banner.
- **Combat (`src/ui/fight/fight_screen.gd`, `fighter_card_view.gd`, `fight_log_view.gd`, `fight_slot.gd`, `fight_stat_bar.gd`, `fight_hud_telegraphs.gd`):**
  - Unified dark-lacquer smoked-bronze combat plates, wired the **3 painted Duel Arena backdrops** (`arena_pine_ridge`, `arena_sect_courtyard`, `arena_tribulation_sky`), added clean top telemetry, distinct foe portrait fallback, dimmed em-dash empty trays, single bottom `DEFEATED` seal (zero damage-number collision), element emblems on roots/resistances, and inline `FightLogView` icons.
- **Dao Do (`src/ui/dao_do/dao_do_screen.gd`, `side_tree_view.gd`):**
  - Floating zoom pill + anchored/deduped Points tooltip below pill; `SideTreeView` mythic lifted Bagua astrolabe watermark (`watermark_bagua.png`), crisp node glyphs, inline stat icons, clean rail names, and radiant gold Capstone halo.

---

## 6. All Overhauled Windows & Panels (29 `src/ui/windows/` Surfaces + Fight & DaoDo)

| Group | Surfaces Overhauled | Key Upgrades Delivered |
|---|---|---|
| **Core Loop & Events** | `CentreWindow` (Events & Mercy), `FocusComparison`, `PlacesPanel`, `TextPanel`, `MapContextMenu` | 8 painted Event banners + dark scrim + 56px NPC medallions + right-aligned choice pills + semantic odds; Focus `Tu vi`/Travel/Retreat icon pills; Places `48×32` thumbs + `bubble_*` `HereActions`; TextPanel tie badges + price icons; clean Context Menu icons. |
| **Character, Inventory & Progression** | `CharacterWindow` (6 tabs), `InventoryWindow`, `QuestsWindow`, `SuccessionScreen`, `PerkPickerOverlay` | All 6 `tp_*.png` stats + `realm_*` crest + 720p Vitals fit + Fuel bar + Destiny card + Lifespan Meridian bar; Inventory responsive grid (zero clip) + 2-col 720p Equipped grid + etched sockets + `sym_rarity_gem.png` pip + inline `Open Workshop`; Quests 40px offerer medallions + Reward/Duration pills; Succession Memorial Plaque + Karma pills + `tie_*`; Perk 44px medallions + gold halos. |
| **Crafting & Abode** | `AbodeScreen`, `RefiningWindow`, `TalismanScreen`, `BuildPreflightStrip` | Abode Slots icon, `HeroHereBadge`, herb names & formula purge, `Caps` tab, inline yields; Refining fixed `missing_icon_placeholder.png`, painted R1/R2 strip + stat diffs; Talisman single unified back button, painted T1 chips, `status_lock.png` Seal tab, grade odds bar + `talisman_*` preview; Preflight iconized chips. |
| **Economy, Trade & Sect** | `MarketWindow`, `EconomyWindow`, `BarterWindow`, `AuctionHouse`, `SectWindow`, `RelationshipsWindow`, `BeastsWindow`, `CompanionMaterialPicker` | Market auto-select, crimson affordability tint, blueprint dedup, Vic3 price-deviation badges; Economy `LT -> Spirit Stone` icons, supply/demand mini-bars, tightened Dossier; Barter clean copy (`V_npc`/`Rule 9` purged) + fairness scale bar + checkboxes; Auction venue banner + 32px rival medallions; Sect Path/Craft icons + gate checklists; Relationships `"favour_owed"` icon + bipolar attitude bars; Beasts unclipped warning + capitalized tags + gold Natal frame; clean Material Picker. |
| **High-Stakes, World & Meta** | `TribulationScreen`, `ProvinceWindow`, `CodexWindow`, `NewsWindow`, `RankingsWindow`, `WikiWindow`, `GameMenu` | Tribulation storm banner + 3-Wave Seal Tracker + gold-rimmed `seal_vermilion.png` + framed Pill/Talisman/Art/Boss cards + diacritics/Boss Pool peek fix; Province 5-tab fit + inline `UiSymbols`; Codex fixed `achievement_earned.png` + Past Lives medallions + single-lang chrome; News season/category seals + resolved names + clickable links; Rankings `res_rating.png` + podium/medal seals; Wiki inline `[img]` glossary; GameMenu aligned `New player hints` toggle, symmetric padding, Save/Load portrait cards. |

---

## 7. Verification Gates Passed

| Gate | Scope & Result | Status |
|---|---|---|
| **UI Unit & ADR-0006 Boundary Suites**<br>`python -I tools/run-tests-balanced.py tests/unit/ui tests/integration/ui/ui_frontend_rule_test.gd --jobs 6` | **69 / 69 UI suites PASS** (`0` errors, `0` failures, `0` orphans) — recorded on `fa16a785b` | **PASS** |
| **Automated Full UI Crawl**<br>`tools/qa/crawl_ui.gd` | **`screens=632` · `text_findings=0` · `layout_findings=0` · `runtime_findings=0` · `orphan_delta=0`** — recorded on `fa16a785b` | **PASS** |
| **L10N Integrity Lint**<br>`python -I tools/l10n/lint_strings.py` | **`ok=True` · `C_ui(vi)=1.0000` · `C_ui(en)=1.0000` · `C_data(vi,P0)=1.0000` · `C_data(en,P0)=1.0000` · `violations=0`** (`required_keys=3854`, `required_p0=13375`, `catalogs(en=4902, vi=4902)`) — re-verified directly in workspace | **PASS** |

---

## 8. Screenshot Evidence Folders (Morning Review)

- `production/qa/evidence/ui-ux-overnight/baseline/` — **30 PNGs** (pre-overhaul baseline captures)
- `production/qa/evidence/ui-ux-overnight/qc_track1_inline_symbols.png` — Track 1 dual-surface inline symbol QC contact sheet
- `production/qa/evidence/ui-ux-overnight/qc_track2_hero_art.png` — Track 2 painted realm crests, medallions & ornaments QC contact sheet
- `production/qa/evidence/ui-ux-overnight/qc_round1_eyecandy.png` — Round 1 event banners, tribulation storm & procedural seals/Bagua QC sheet
- `production/qa/evidence/ui-ux-overnight/qc_round2_eyecandy.png` — Round 2 duel arena backdrops, gold-rimmed vermilion seal & rarity gem QC sheet
- `production/qa/evidence/ui-ux-overnight/round2_final/` — **29 final PNGs** (`1600×900` desktop & `1280×720` compact verification screenshots; Swarm Round 3 sign-off)

*(Intermediate wave captures are also retained under `wave0b_1a/`, `wave1/`, `wave2/`, `wave2_extra/`, and `round1_after/`.)*

---

## 9. Minor Non-Blocking Cosmetic Nits Logged for Future Backlog

1. **`100 %` / `125 %` UI Scale dropdown spacing (`GameMenu`):** Space before `%` in `Option_ui_scale` is asserted by `tests/unit/ui/ui_game_menu_test.gd:427` (`"125 %"`), so tightening it requires updating the unit test contract in tandem.
2. **`51 %` Access spacing (`ProvinceWindow`):** Minor space before `%` on Province Market Access readout.
3. **4th-line scroll peek (`01_event_card`):** Slight 4th-line bottom peek inside the `CentreWindow` narrative scroll area on tall events.
4. **`(Đồ phổ)` suffix (`17_market`):** Minor parenthetical `(Đồ phổ)` blueprint suffix in `MarketWindow` item title.
