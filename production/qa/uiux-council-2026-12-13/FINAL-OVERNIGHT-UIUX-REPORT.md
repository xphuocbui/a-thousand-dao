# A Thousand Daos — Final Overnight UI/UX Visual Polish Report

> **Final Council Verdict**: **`APPROVED — PRESTIGE READY`** *(with **1 surgical P1 follow-up** on `720p` `22-fight-screen` companion chips + 4 tiny P3 nits)*
> **Date**: `2026-12-13`
> **Council Seats**: `ux-art-director` (#116) · `ui-systems-architect` (#114) · `game-hud-strategist` (#115) · `player-playtester` (#113) · `ux-rules-scribe` (synthesis)
> **Deliverables Written Under `production/qa/uiux-council-2026-12-13/`**:
> - `UIUX-NEW-RULESET.md` — Authoritative 12-rule standard (`R-1`–`R-12`), ratified into `.agents/rules/ui-code.md`, `.claude/rules/ui-code.md`, `design/ux/interaction-patterns.md`, and `design/art/art-bible.md` (§7.17–§7.20)
> - `UIUX-WAVE-ROADMAP.md` — Waves 1–4 execution architecture
> - `ROUND2-CRITIQUE-AND-WAVE5-PLAN.md` — Mid-campaign side-by-side audit & Wave 5A/5B plan
> - `FINAL-OVERNIGHT-UIUX-REPORT.md` — This executive closeout

---

## 1. Executive Summary & Headline Metrics

Across **five coordinated implementation waves** (`Wave 1` foundation primitives & rules sync, `Wave 2` core pillars + Nano Banana Batch 1, `Wave 3` remaining 9 windows, `Wave 5A` 6-lane zero-defect polish, and `Wave 5B` 4 newly upgraded screens + Nano Banana Batch 2), *A Thousand Daos* progressed from an uneven mid-development interface (**`6.59 / 10`** baseline) to a cohesive, carved-rosewood-and-painted-xianxia prestige grand-strategy RPG (**`9.43 / 10`** across all 18 baseline views; **`9.41 / 10`** across all **23** captured `720p` + `1080p` views):

| Metric | Baseline (`baseline/`) | After Waves 1–3 (`after/`) | After Wave 5 (`wave5/`) | Total Gain |
|---|---:|---:|---:|---:|
| **18-Screen Core Average (`01`–`18`)** | `6.59 / 10` | `8.88 / 10` | **`9.43 / 10`** | **`+2.84 pts`** |
| **All 23 Captured Views (`01`–`22` + `07b`)** | — | `8.91 / 10` *(19 views)* | **`9.41 / 10`** *(23 views)* | **`>= 9.46`** post-1 P1 fix |
| **Screens Scoring `>= 9.0 / 10`** | `2 / 18` (`01`, `17`) | `11 / 19` | **`22 / 23`** *(only `22` `720p` below `9.0`)* | **`+20` prestige views** |
| **P0 Contrast / Ghost-Text Failures** | `5` (`03`, `04`, `12`×4) | `0` | **`0`** | **100% eliminated** |
| **Wave 5A P1/P2/P3 Checklist Verified** | — | `15` queued | **`15 / 15` landed cleanly** | **100% pass** |
| **Bespoke Carved-Brass Assets Deployed** | `0` | `10` (Batch 1) | **`15` (Batch 1 + Batch 2)** | **100% palette cohesion** |

### Four User Pillars (`production/todo.md` §10.2) — Final Status

| User Pillar | Baseline | Final | Proof in Live Vulkan Screenshots |
|---|---:|---:|---|
| **I. Banish Cheap / Pixel-Like UI Symbols** | `4.5` | **`9.6`** | All 15 bespoke carved-brass medallions deployed; legacy `status_*` rounded-black squares, `zoom_fit` clip-art, `sym_than_thuc` cartoon eye, muddy 14 px `res_rating` dots, and Settings margin stamps eradicated. **`17-event-card` hit `10.0 / 10`**. |
| **II. Rich Eye-Candy & Smart Painted Asset Reuse** | `5.5` | **`9.5`** | `Codex` (`2.4 → 9.5`, painted tiger & wolf portraits + jade/vermilion seals), `Places` tooltip (`6.0 → 9.4`, CK3 vista dossier), `Rankings` (`6.4 → 9.4`, Gold/Silver/Bronze Podium), `Abode` (`6.5 → 9.6`, painted herbs + growth bars), `Wiki` (`9.5`), `Relationships` (`9.4`), `News` (`9.2`), `Fight` `1080p` (`9.6`). |
| **III. Bespoke Dao Way Icons** | `4.0` | **`9.7`** | `DaoWayIcons` 4-tier cascade live across `WayGraphView` (`5.0 → 9.7`), `WayGlimpseModal` (`9.8`, all 5/5 Facets + distinct jade-cauldron `Đan Đạo`), `DaoDoScreen` (`9.5`), and `Event Card` (`10.0`). |
| **IV. Sect Portrait Alignment, Contrast & Proportions** | `4.5` | **`9.5`** | `SectWindow` (`5.9 → 9.5`) portrait locked flush via `frame_portrait_hero` with unclipped `Doãn Ngọc Hành` at `720p` + single-seal `YOUR PLACE` at `1080p`; `1080p` HUD `45,000` & `184y left` unclipped; `Province` (`7.2 → 9.4`) zero mid-word KPI wrap at both `720p` & `1080p`. |

---

## 2. Complete 23-View Scoreboard (`Baseline → Wave 1–3 → Wave 5`)

*(Composite Council scores out of `/10` reconciling `ux-art-director`, `ui-systems-architect`, `game-hud-strategist`, and `player-playtester`.)*

| # | Screen | Baseline | Wave 1–3 | **Wave 5** | Total Δ | Final Pixel-Verified Verdict (`wave5/` & `wave5-1080p/`) |
|---|---|---:|---:|---:|---:|---|
| `01` | **HUD / Map & Outliner** (`720p`/`1080p`) | `9.1` | `8.8` | **`9.3`** | `+0.2` | `1080p` `ResourceBox` (`45,000`, `184y left`) 100% unclipped; grouped `Z1a` Alert Row; new brass `zoom_fit` compass. *(P3 nit: Turn-0 event title in `1080p` Outliner.)* |
| `02` | **Sect Window** (`720p`/`1080p`) | `5.9` | `9.2` | **`9.5`** | **`+3.6`** | `frame_portrait_hero` + full unclipped `Doãn Ngọc Hành` at `720p`; banner vermilion seal; Wonder/Hall chips; single-seal `YOUR PLACE` at `1080p`. *(P3 nit: `founded yr 120` → `Yr 120`.)* |
| `03` | **Character Overview** | `5.1` | `9.0` | **`9.1`** | **`+4.0`** | Ghost-text `Age`/`Rating` dead; `frame_portrait_hero` + docked nameplate flush above full-width 10 trait medallions; brighter `res_rating`. |
| `04` | **Character Combat** | `4.8` | `8.8` | **`9.0`** | **`+4.2`** | Compact 3-col painted `wards/` & `dao_do` medallions + micro-bars pull `DEFENCE`, `OFFENCE`, and `SUSTAIN` above fold; zero flat stickers. |
| `05` | **Inventory** | `6.8` | `8.5` | **`9.3`** | **`+2.5`** | `widths.inventory = 0.60` unclips `SELECTED`; shrink-wrapped `ItemCardView` 100% EN (`Mortal Grade Spirit Tool`, `22 Spirit Stones`); 1-row filters; warm jade border. |
| `06` | **Đạo Đồ** | `7.9` | `9.4` | **`9.5`** | **`+1.6`** | Tooltip clears bottom-left zoom bar cleanly; unclipped `Search (Ctrl+F)`; `(Fire)` localized; carved brass Mastery & `zoom_fit` compass. |
| `07` | **The Way Graph** | `5.0` | `9.1` | **`9.7`** | **`+4.7`** | Distinct jade-cauldron `Đan Đạo`; full unclipped summary + 3-chip stat sub-row; unclipped sidebar `5/151 · 8 pts`; painted atlas graph nodes; brass `zoom_fit`. |
| `07b` | **Way Glimpse Modal** *(new)* | — | `9.4` | **`9.8`** | *(new)* | **Showstopper.** All **5/5 Facets** unclipped at `720p` across `Kiếm Đạo`, `Hỏa Đạo`, and jade-cauldron `Đan Đạo` + italic `Đạo Ngôn`. |
| `08` | **Places Panel** | `6.0` | `8.9` | **`9.4`** | **`+3.4`** | Carved wood title bar; full unclipped `Thiên Xu Tông` on row 1 (`Here` on row 2); CK3 vista dossier tooltip clearing map bar cleanly. |
| `09` | **Province Window** (`720p`/`1080p`) | `7.2` | `7.8` | **`9.4`** | **`+2.2`** | **Zero mid-word wrap** at BOTH `720p` and `1080p` (`Population`, `Development`, `Access`, `Main good: Linh Tuyền Thủy`); rich `Overview` + `Land`. |
| `10` | **Market Window** | `7.6` | `8.2` | **`9.2`** | **`+1.6`** | Clean top scroll snap; EN `GEAR`/`ARTS`/`Rare · Blueprints`; painted insect/scroll art; legible read-only footer. |
| `11` | **Economy Window** | `8.4` | `8.8` | **`9.5`** | **`+1.1`** | Victoria-3-grade dossier: `Thiên Tuyền Nguyên 106%` unclipped, row-1 unclipped, **all 4 dossier cards** (`WORLD OUTPUT`, `WORLD STOCK`, `LOCAL PRICE`, `ARBITRAGE`) readable! |
| `12` | **Codex Window** | `2.4` | `9.2` | **`9.5`** | **`+7.1`** | **Biggest campaign leap!** All 4 P0 ghost-text bugs dead; Entry #1 (`Lynx & Tiger`) AND Entry #2 (`Hàn Tích` wolf portrait) both visible above fold. |
| `13` | **Beasts / Companions** | `5.8` | `8.9` | **`9.4`** | **`+3.6`** | `Beast Taming Lv 1`, human-readable `10% Synergy · 1.0s CD`, `2 / season`, carved brass `status_warn` bell on `Full`, Loyalty/Vitality gauges. |
| `14` | **Journal / Quests** | `6.5` | `8.7` | **`9.4`** | **`+2.9`** | Clear CTA hierarchy (`Begin` crimson > `Travel` carved wood > `Abandon` muted parchment), `8 seasons`, stone icon `200`, Quest #2 visible. |
| `15` | **Rankings Window** (`720p`/`1080p`) | `6.4` | `9.0` | **`9.4`** | **`+3.0`** | Gold/Silver/Bronze Podium + sect subtitles; crisp gilt `res_rating` docked beside `Power`; `#4`–`#5` above fold at `720p`; clean `1080p` Sect column. |
| `16` | **Abode Screen** (`720p`/`1080p`) | `6.5` | `9.2` | **`9.6`** | **`+3.1`** | Single `52 px` 4-col KPI strip, painted `Ngưng Khí Thảo` herbs + emerald growth bars, single away lock, `2 Spirit Stones (good)`. |
| `17` | **Event Card** | `9.4` | `9.8` | **`10.0`** | **`+0.6`** | **Unanimous `10.0 / 10` gold standard.** Luminous jade-gold `sym_than_thuc` eye erased the very last flat sticker; all 4 choices unclipped. |
| `18` | **Game Menu (Settings)** | `7.8` | `9.5` | **`9.6`** | **`+1.8`** | Calm parchment ledger (`Print over paint`), zero pixel-stamp clutter, generous `Reset Seen Hints` spacing, clean bottom scroll fold. |
| `19` | **Relationships** *(Wave 5B)* | — | — | **`9.4`** | *(new)* | Unified 5-tab strip, `frame_portrait_hero` sockets (`Ngũ Trấn Bắc`, `Tống Tĩnh Lan`), sect/location pills, bond seals, center-0 attitude bar. |
| `20` | **News & Chronicles** *(Wave 5B)* | — | — | **`9.2`** | *(new)* | Unified 6-tab bar, brass filigree count headers, painted compass medallion, `NEW`/`Newsworthy`/`Cast` pills. *(P3 nit: collapse empty `Uncovered Chronicles (0)`.)* |
| `21` | **Wiki** *(Wave 5B)* | — | — | **`9.5`** | *(new)* | **Showstopper.** Dark rosewood hero header + glowing lotus medallion + emerald `Talents` badge + tiered cards + cinnabar `Opposed` link. |
| `22` | **Fight Screen** *(Wave 5B, `720p`/`1080p`)* | — | — | **`8.7`** *(`9.6` 1080p / `7.8` 720p)* | *(new)* | **`1080p` is breathtaking** (`frame_portrait_hero` duelists, glowing ward arc, formation diagrams, carved combat icons); `720p` has **1 P1 follow-up** below. |
| — | **18-Screen Core Average (`01`–`18`)** | **`6.59`** | **`8.88`** | **`9.43`** | **`+2.84`** | **All 18 original screens now score `9.0–10.0 / 10`!** |
| — | **Full 23-View Average (`01`–`22` + `07b`)** | — | `8.91` | **`9.41`** | — | **Projected `9.46 / 10`** after the single `22-fight-screen` `720p` companion-chip fix! |

---

## 3. All 15 Bespoke Carved-Brass Nano Banana Assets Deployed (100% Verified In Situ)

Every asset was painted in the **Rosewood Campaign Table** antique-brass / carved-wood / imperial-jade / lacquer style (`128×128` RGBA, transparent background, zero thick black sticker outlines) and passed live visual review:

| Batch | Asset Path | Live Role & Verified Impact |
|---|---|---|
| **Batch 1 (Wave 2A)** | `assets/ui/ornaments/frame_portrait_hero.png` | Standout MVP — carved meander/brass portrait frame deployed in `Sect` (`02`), `Character` (`03`), `Relationships` (`19`), and `FightScreen` (`22`). |
| **Batch 1 (Wave 2A)** | `assets/icons/ui/badge_lock_brass.png` | Antique brass palace padlock replacing 1-bit `status_lock.png` in `Abode` (`16`), `Event Card` (`17`), `Way` locks, and `Market`. |
| **Batch 1 (Wave 2A)** | `assets/icons/ui/badge_star_dao.png` | Painted gilt 4-point celestial star replacing `status_star.png` & raw `✦`/`◆`/`◈` across `Đạo Đồ` (`06`), `The Way` (`07`), `Event Card` (`17`), `Settings` (`18`). |
| **Batch 1 (Wave 2A)** | `assets/icons/ui/badge_combat_jian.png` | Crossed bronze-and-jade *jiàn* on lacquer medallion replacing `status_combat.png` in `Character Combat` (`04`), `Event Card` (`17`), and `FightScreen` (`22`). |
| **Batch 1 (Wave 2A)** | `assets/icons/ui/medal_rank_1_gold.png` | Carved imperial gilt dragon/cloud crest for #1 Rankings Podium & table (`15`). |
| **Batch 1 (Wave 2A)** | `assets/icons/ui/medal_rank_2_silver.png` | Carved celadon-silver crane/cloud crest for #2 Rankings Podium & table (`15`). |
| **Batch 1 (Wave 2A)** | `assets/icons/ui/medal_rank_3_bronze.png` | Carved antique-bronze mountain crest for #3 Rankings Podium & table (`15`). |
| **Batch 1 (Wave 2A)** | `assets/icons/ui/seal_way_glimpsed.png` | Dimmed ink-bronze Dao wax seal for Glimpsed Ways (`07`). |
| **Batch 1 (Wave 2A)** | `assets/icons/ui/seal_way_keystoned.png` | Luminous gilt-brass Dao wax seal for Keystoned Ways (`07`). |
| **Batch 1 (Wave 2A)** | `assets/icons/ui/seal_way_mastered.png` | Imperial jade-and-gold Dao wax seal for Mastered Ways (`07`). |
| **Batch 2 (Wave 5B)** | `assets/icons/ui/zoom_fit.png` *(in-place)* | Carved antique-brass compass viewfinder replacing legacy black-square clip-art across the map bar (`01`–`21`), `Đạo Đồ` (`06`), and `The Way` (`07`). |
| **Batch 2 (Wave 5B)** | `assets/icons/symbols/sym_than_thuc.png` *(in-place)* | Luminous jade-and-gold celestial third-eye medallion erasing the final flat sticker on `Event Card` (`17` → **`10.0 / 10`**!). |
| **Batch 2 (Wave 5B)** | `assets/icons/hud/res_rating.png` *(in-place)* | Bright sculpted gilt martial crest staying razor-sharp at 14 px in `Rankings` (`15`), `Character` (`03`/`04`), eliminating black `×` dot collapse. |
| **Batch 2 (Wave 5B)** | `assets/icons/ui/status_warn.png` *(in-place)* | Carved brass-and-cinnabar warning bell replacing ambiguous square wax seal on `Beasts` (`13` `Full`) and warning states. |
| **Batch 2 (Wave 5B)** | `assets/icons/ui/status_shield.png` *(in-place)* | Carved bronze-and-jade guardian buckler finishing legacy `status_*` eradication and integrating cleanly into `FightScreen` (`22`). |

---

## 4. Ratified Ruleset (`R-1`–`R-12`) & Automated QA Receipts

### Permanent Ruleset Synced to Repo Standards
All 12 council rules (`production/qa/uiux-council-2026-12-13/UIUX-NEW-RULESET.md`) are permanently enshrined across:
- **`.agents/rules/ui-code.md` & `.claude/rules/ui-code.md`**: Surface-locked typography (`R-1`), anti-cheap-pixel-symbol/Unicode ban (`R-2`), single tab-bar SSOT + cinnabar commit reservation (`R-3`), painted asset reuse (`R-4`), portrait-to-column vertical lock `<= 24 px` (`R-5`), stat-grid `>= 115 px` floor & search `>= 148 px` (`R-6`), `DaoWayIcons` medallions (`R-8`), shrink-wrapped tooltips & overlay clamping (`R-9`), and zero raw internal tokens / locale leaks (`R-12`).
- **`design/ux/interaction-patterns.md`**: `35%` top-chrome ceiling (`R-7`), single-source lock signaling (`R-10`), utility form restraint (`R-11`), plus four standardized composite patterns (`Portrait banner row`, `Icon entry card`, `Responsive stat strip`, `Dao Way badge & card`).
- **`design/art/art-bible.md`**: Sections **7.17** (Icon craft & anti-cheap-pixel-symbol standard), **7.18** (3-tier painted asset reuse hierarchy), **7.19** (4-tier `DaoWayIcons` cascade), and **7.20** (Socketed portrait & vista framing).

### Automated QA Gate Receipts (Post-Wave 5)
- **Localization CI (`python -I tools/run_l10n_ci.py --skip-godot`)**: **`PASS | violations=0 | K_collision=0 | C_ui=1.0000/1.0000 (4,214 keys)`**
- **Targeted Wave 5A+5B GdUnit4 Suites**: **`26/26 PASS (100%)`**
- **Automated Full-UI Crawler (`tools/qa/crawl_ui.gd`)**: **`657/657 screens | 0 text | 0 layout | 0 runtime | 0 orphan_delta`**

---

## 5. Surgical Follow-Up Queue (1 P1 Ship-Fix + 4 Tiny P3 Nits)

Only **one** real visual defect remains across all 23 live views, plus four tiny polish nits:

1. **[P1 — MUST FIX BEFORE MORNING REVEAL] `22-fight-screen` (`720p`) Companion/Swarm `PlaceholderArt` Chips (`src/ui/fight/fight_screen.gd`, `fighter_card_view.gd`):**
   - Deployed Beast (`Báo Hổ`) and Insect Swarm (`×20`) chips render hot-magenta `PLACEHOLDER · Bá` / `PLACEHOLDER · Th` boxes beneath `Vô Danh`'s arena portrait and inside the bottom-left `Báo Hổ` strip (working as designed per the Missing Art rule to catch unbound lookups!).
   - **Surgical fix**: Bind deployed companion/swarm icons to `assets/portraits/beasts/` (e.g. `family_lynx_tiger.webp`) and `assets/icons/insects/` inside compact `36×36`–`44×44` brass-rimmed dark-rosewood sockets; anchor both duelist portraits to a fixed top offset (`SIZE_SHRINK_BEGIN`) so companion chips never push `Vô Danh` higher than his opponent; keep companion chips in the arena header so `FighterCardView` stays scrollbar-free at `720p`; swap the light grey-square `Block` icon in the tactical strip to painted `status_shield.png` / `assets/icons/wards/`; abbreviate `FORMATION · Long Serpent Line · 100%` (drop `"laid"`). *(Also check `Linh lực 399 / 399` EN label parity.)*
2. **[P3] `20-news-chronicle` (`720p`, `src/ui/windows/news_window.gd`):** Collapse `UNCOVERED CHRONICLES (0)` into a single slim status line when empty (`0`) so 2 full World News cards appear above the fold at `720p`.
3. **[P3] `02-sect-window` (`src/ui/windows/sect_window.gd`):** Trim lowercase `"founded yr 120"` → `"Yr 120"` beneath the `Founded` tile label.
4. **[P3] `1080p` `Outliner` (`src/ui/hud/outliner_panel.gd`):** Route Turn-0 `Event waiting: Lễ nhập môn t...` through `loc.resolve_data()` so EN sessions display the localized event title.
5. *(Optional future Wave 5C)* Extend `TabStrip` + `HeaderMetaBar` + `DaoWayBadge` + `35%` chrome ceiling to remaining crafting/lifecycle screens (`refining_window.gd`, `talisman_screen.gd`, `succession_screen.gd`).

---

## Wave 5C, Wave 6 & Final Cast Portrait Addendum (2026-12-13)

- **Wave 5C Surgical Follow-Ups Cleared:**
  - `FightScreen` (`720p`, `src/ui/fight/fight_screen.gd`, `fighter_card_view.gd`): Replaced companion/swarm `PlaceholderArt` chips with painted `assets/portraits/beasts/` and `assets/icons/insects/` icons inside compact brass-rimmed sockets, anchored duelist portraits to a fixed top offset, swapped the `Block` tactical icon to painted `status_shield.png`, and abbreviated the Formation label.
  - `NewsWindow` (`src/ui/windows/news_window.gd`): Collapsed empty `Uncovered Chronicles (0)` so World News cards surface cleanly above the fold.
  - `OutlinerPanel` (`src/ui/hud/outliner_panel.gd`): Routed Turn-0 event titles through `loc.resolve_data()` for clean EN/VI localization.
- **Wave 6 Five-Screen Overhaul & Retained Evidence:**
  - Overhauled **`RefiningWindow`**, **`TalismanScreen`**, **`SuccessionScreen`**, **`AuctionHouse`**, and **`BarterWindow`** to `R-1`–`R-12` standards (`TabStrip`, `HeaderMetaBar`, `DaoWayBadge`, `35%` chrome ceiling), bringing total overhauled UI screens/HUD panels across Waves 1–6 to **27+**.
  - Retained **5 `1280×720` screenshots** in `production/qa/evidence/uiux-council-2026-12-13/wave6/`.
- **Final Cast Portrait Coverage (`2,014 / 2,014`) & Font/Data Sync:**
  - Installed **20 new Nano Banana cast portraits** (`1024×1536` `.webp` in `assets/portraits/cast/`, `portraits.json` `2,542` entries), completing **`2,014 / 2,014`** fixed-cast coverage (`0` missing).
  - Rebuilt CJK font subset (`noto_serif_cjk_subset.otf`, `4,738` codepoints, `6,105` `name_han` entries, `0` missing CJK glyphs) and refreshed `assets/data/cast_ratings.json` (`1,895` entries, `asset_digest=b263268d5006ca93`).
- **Final Post-Wave 6 Automated QA Verification:**
  - **`tools/qa/crawl_ui.gd`**: **`657/657` screens | `0` text | `0` layout | `0` runtime | `0` orphan_delta**
  - **`run_l10n_ci.py --skip-godot`**: **PASS** (`C_ui=1.0000/1.0000` `4,215` keys, `C_data_P0=13,576`, `C_data_P1=7,091`, `K_collision=0`, `violations=0`)
  - **`export_cast_ratings.gd --check`**: **PASS** (`1,895` entries, `asset_digest=b263268d5006ca93`)
  - **GdUnit4**: **25/25** targeted regression suites + `step13b_and_world_ticker_test.gd` (isolated) **100% PASS** (zero campaign regressions).
