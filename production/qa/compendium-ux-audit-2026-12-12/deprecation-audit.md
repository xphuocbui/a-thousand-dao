# Cultivation World Compendium — Deprecation, Dead-Code & Payload Audit

**Date:** 2026-12-12  
**Scope:** `site/` (8 HTML pages, shared runtime/CSS, planner/WASM, 11 data bundles) and `tools/site/` (`build_site.py`, `verify_site.py`, `export_*.py`)  
**Purpose:** Pre-redesign inventory of deprecated, dead, dev-only, redundant, and bloated code/data/UI ahead of the UI/UX & mobile redesign.

---

## 1. Executive Summary

The Compendium currently ships **46.7 MB of raw JSON/JS data bundles** under `site/data/` plus **~1.4 MB of inline HTML/CSS/JS** across 8 pages. Nearly half of the total data footprint and over half of `site/characters/index.html` consist of **internal developer QA tooling** (5-Advisor LLM build reviews, 0–10 authoring checklists, v3.1 craft/stature lints), **leftover dead code from commit `8d3ff84da`**, and **blocking cross-page scripts loaded solely for desktop hover tooltips**.

### Top 8 Highest-Impact Cleanups & Payload Savings

| # | Cleanup Item | Impact / Savings | Risk / Coupling |
|---|---|---|---|
| **1** | **Strip dev-only QA & 5-Advisor Panel data from player bundles** (`build_audit`, `content_audit`, `panel_review` in `characters.data.js` + entire `build_reviews_v2.data.js`) | **-18.89 MB** total (**`characters.data.js` drops 16.98 MB → 7.34 MB, -56.7%**; removes **9.25 MB** `build_reviews_v2.data.js` from `--dist`) | Coupled to `export_characters.py` & `verify_site.py` L72–73, L388–849 |
| **2** | **Remove ~3,560 lines of dead & `?dev=1`-only code/CSS in `site/characters/index.html`** (post-`8d3ff84da` dead DOM wiring, v1/v2 panel CSS, Roundtable modal, dual checklists) | **-135 KB (-57%)** of `characters/index.html` (6,285 → ~2,720 lines); removes 7 dead `getElementById()` targets & 30 unused CSS rules | Update `ALLOWED_HASH_PARAMS` in `verify_site.py` L76 |
| **3** | **Stop synchronously loading secondary `.data.js` bundles solely for desktop hover tooltips** (`codex` loads 4.58 MB of `dao`+`history`; `dao` loads 3.22 MB of `codex`; `history` loads 3.22 MB of `codex` just to map 34 item keys; `characters` eager-loads 11.43 MB on first `.dossier-pane` pointerover/focusin) | **-3.22 to -11.43 MB per page load** (critical for mobile/touch users who never hover!) | Precompute 34 `codex_id`s in `export_history.py`; gate tooltip lazy-load on hover-capable pointer `(hover: hover)` |
| **4** | **Lazy-load `site_meta.js` (1.01 MB) on subpages** (only load on `Ctrl+K` / Search click; keep eager only on `site/index.html`) | **-1.01 MB** blocking JS on all 7 subpages | Zero breaking changes if `SiteShell.openSearch()` awaits lazy script |
| **5** | **Normalize duplicated per-character `traits` & `realm` objects in `characters.data.js`** (11,110 repeated `{id,name,name_vi,tier}` + 2,038 10-key `realm` objects) | **-1.45 MB** more off `characters.data.js` (**7.34 MB → ~5.89 MB**, total **-65.3%** from 16.98 MB) | Update `export_characters.py` & `characters/index.html` & `verify_site.py` |
| **6** | **Strip English prose & dev metadata from `site/data/wasm_lib.json`** (`.rule`, `.source`, `.host_dao`, `.hosts`, `.approx`, `.not_run` unused by C++17 `fight_core.wasm`) | **-830 KB (-25%)** off `wasm_lib.json` (3.35 MB → ~2.52 MB) | Update `_strip_doc()` in `export_planner.py` L102–108, L878–883 |
| **7** | **Remove stale/broken UI & dev jargon across pages**: duplicate desynced `CB` button on `dao-do`, dead `Painted (1,494) / All (1,494)` toggle on `places`, 1-of-301 `Has Way Art` filter on `dao`, `Copy JSON` debug button on `characters`, 20+ stale hardcoded counts (`1,930`, `1,748`, `965`, `8,051`, `4,695`, `2,188`) | Cleaner mobile/desktop UX, fixes broken Đạo Đồ CB sync bug, removes dev terms (`Formula E`, `PoB-style`, `PoEDB`, `WASM`, `C++17`, `Continent 11`, `Wave 4`) | Pure frontend HTML/JS cleanup |
| **8** | **Consolidate redundant UI on `site/index.html`, `site/characters/index.html`, `site/planner/index.html`, and top navigation** | Trims landing page from 8 vertical bands to focused portal; cuts Characters filter bar from 13 controls; merges dual Planner benchmark cards; declutters mobile header | Confirm cuts in Category B with user before redesign |

---

## 2. Category A — Clearly Deprecated / Dead / Dev-Only (Safe to Remove)

### A1. Internal Dev QA & 5-Advisor LLM Panel System (`characters` + `build_reviews_v2`)

Previously gated behind `?dev=1` (`IS_DEV_MODE`) in FP-56 and partially decluttered in commit `8d3ff84da`, this entire internal authoring QA pipeline (0–10 Content/Build Depth rubrics, v3.1 Synergy/Stature/Pre-Flight Lint engine, and 502-build 5-Advisor LLM Panel v2 + 10,200 internal design wishlist pitches) still ships in production bundles and accounts for **18.89 MB of data + ~3,560 lines of HTML/CSS/JS**.

* **`site/data/build_reviews_v2.data.js`** (9,703,417 bytes / **9.25 MB**):
  * Only ever dynamically loaded when `?dev=1` (`site/characters/index.html:2529-2542`).
  * Currently copied verbatim into `--dist` by `tools/site/build_site.py:1298-1301, 1373-1377` (`SITE_DIR.rglob("*")`).
  * **Exporter coupling:** `tools/site/export_characters.py:406-409, 510-805, 1093-1097, 2968-3041`.
  * **Verifier coupling:** `tools/site/verify_site.py:73, 629-849` (checks 502 builds, 5 advisors, 10,200 wishlist pitches, `< 15 MB`).
* **`site/data/characters.data.js` internal dev fields** (**9.63 MB / 56.7% of the 16.98 MB bundle**):
  * `characters[].build_audit` (**4,833.2 KB**), `characters[].content_audit` (**4,146.4 KB**), `characters[].panel_review` (**1,340.4 KB**), `characters[].content_level` (2.0 KB), `characters[].build_level` (2.0 KB).
  * Dev-only `lookups.*` keys (~37.3 KB): `content_levels`, `build_levels`, `content_gates`, `build_gates`, `mimic_ratings`, `panel_advisors`, `stature_badges`, `build_scoring`, `dev_badges`, `panel_grades`, `panel_summary`, `content_axes`, `build_axes`, `role_tags`.
  * Dev-only `counts.*` keys: `unauthored_procedural`, `by_content_level`, `by_build_level`, `by_mimic_rating`, `by_stature`, `by_role`, `preflight_warnings`, `panel_reviewed`, `panel_wishlist_pitches`, `panel_waves`, `by_panel_grade`.
  * **Exporter coupling:** `tools/site/export_characters.py:2001-2005, 2117-2121, 2170-2320, 2447-2960`.
  * **Verifier coupling:** `tools/site/verify_site.py:72, 388-769` (depth checklists, Pass 3 / v3.1 sentinels, compact `panel_review` schema).
  * *Note:* If internal QA still wants a local-only viewer, move these fields to an opt-in `--with-dev-qa` flag or separate gitignored/non-dist tool rather than shipping 18.89 MB in `site/data/`.
* **Dead DOM/JS/CSS in `site/characters/index.html` left behind after commit `8d3ff84da`**:
  * **7 dead `getElementById()` targets** whose HTML elements were removed in `8d3ff84da` (`filterContentLevel`, `filterBuildLevel`, `filterStature`, `filterPanelGrade`, `togglePanelReviewed`, `toggleDepthOverview`, `depthOverviewStrip`), still referenced across lines `3540-3583`, `3660-3770`, `3840-3976` (`renderDepthOverview()` — 137 completely unreachable lines!), `4018-4185`, `4203`, `4305`, `4817-4855`.
  * **Dead Panel v1 & dead filter CSS** (`site/characters/index.html`):
    * L293 (`.tbl-craft-sub`), L440–464 (`.is-bridge`, `.is-cross`, `.is-loop`, `.is-chain`), L709–729 (`.filter-pill-depth`, `.filter-pill-panel`), L807–917 (`.depth-overview-strip`, `.depth-chip-mimic-*`), L928 (`.audit-syn-head`), L992 (`.audit-syn-warn-title`), L1141–1255 (v1 Panel leftovers: `.panel-syn-box`, `.panel-syn-text`, `.panel-actions-box`, `.panel-actions-list`, `.panel-adv-exec`, `.panel-adv-ul`), L1280 (`.tbl-panel-sub`), L2288 (`.entity-ref-link`), L2302–2311 (duplicate `.tcat-*` rules already in `theme.css`).
  * **Remaining `?dev=1`-only CSS, HTML & JS** in `site/characters/index.html`:
    * CSS L168–662 (~495 lines) + L730–2008 (~1,279 lines) = **~1,774 lines of dev-only CSS**.
    * HTML L2427 (`<select id="filterMimic">`, always hidden unless `?dev=1`) and L2472 (`<div id="roundtableModal" hidden>`).
    * JS L2483–2493 (`IS_DEV_MODE`), L2528–2542 (`ensureBuildReviewsV2`), L2762–3246 (~485 lines of rubric/mimic/stature/panel helpers), L3370–3410 (indexing dev scores into `SEARCH_INDEX`), L4259–4360 & L4414–4565 (panel/audit handlers & sort branches), L4673–4676 / L4723 / L4755 / L5044–5049 / L5217 / L6021 (`IS_DEV_MODE` rendering branches), L5262–5969 (~708 lines: `renderV3CraftBreakdown`, `renderBuildSynergyProfile`, `renderRoundtableModal`, `openRoundtableModal`, `closeRoundtableModal`, `renderPanelReviewTab`, `renderDossierAudit`).
  * **Verifier coupling:** `tools/site/verify_site.py:76` lists `"cl", "bl", "mimic", "stature", "panel"` in `ALLOWED_HASH_PARAMS["characters/index.html"]` — remove those 5 params when removing the dev UI.
* **Developer `"Copy JSON"` button exposed to all players**:
  * `site/characters/index.html:5209, 5246-5248` (`#btnCopyJson`): copies the raw internal JSON object of the character (including 10 KB of audit/panel JSON!) directly from the public Character Dossier hero bar. Pure dev/debug utility — remove from player UI.

### A2. Obsolete "Coming Soon · Wave 4" Scaffolding (All 7 Sections Are Now Live)

All 7 sections (`characters`, `places`, `history`, `dao`, `dao-do`, `codex`, `planner`) are live and verified as `status: "live"` by `verify_site.py:184-193`, yet legacy pre-launch Wave scaffolding remains:

* **`site/assets/shell.js:669-671, 1193-1197`**: `.is-coming`, `.site-nav-soon` dot, and `"Coming Soon · Wave 4"` / `"Sắp ra mắt · Giai đoạn 4"` tooltips. Also stale doc comment `API CONTRACT (for all Wave 1 & Wave 2 pages)` at L5.
* **`site/assets/theme.css:7, 462-476`**: `.site-nav-link.is-coming`, `.site-nav-soon` (never rendered), and stale `Wave 2 / Page Author Contract` header comment. *(Note: `.status-soon` at L1360 IS actively reused as a brass pill style by `entity_tooltip.js:1208,1326,1807,1847`, `dao/index.html:2574`, and `places/index.html:2776,3216` — rename to `.badge-brass` or keep the class while removing the "Coming Soon" meaning!)*
* **`site/index.html:451, 1511-1524`**: `.dest-card.upcoming` CSS and `isReady ? "Live" : "Coming Soon"` ternary — every single card now displays an unnecessary green `"Live"` badge (`L1516`) because all 7 sections are live!
* **`site/assets/shell.js:92, 1418`**: `LEGACY_THEME = "characters_viewer_theme"` migration fallback from the pre-Compendium single-file characters viewer. Safe to drop in a clean v1.0+ redesign.

### A3. Dead / Broken Controls & Duplicate Work on Subpages

* **`site/places/index.html:1673-1676, 2202-2211, 2508-2509, 4003-4014` — Dead `Painted (1,494) / All (1,494)` toggle (`#atlasScopeGroup`)**:
  * All 1,494 / 1,494 places are now painted (`allPainted === true`), so L2203 immediately hides `#atlasScopeGroup` with `style.display = "none"`. The HTML, two buttons (`#scopeIllustrated`, `#scopeAll`), click handlers, `state.scope` Atlas filtering, and the `else` branch in L2167–2168 / L2223 are dead legacy code from partial-art days.
  * Also in `site/places/index.html:1893-1910`: `wireFadeImages()` duplicates `SiteShell.enhanceImages()` (`shell.js:1072-1143`, which already runs via a global `MutationObserver` on all `<img>` elements).
* **`site/dao-do/index.html:1509, 4976-4983, 5101-5111` — Duplicate & DESYNCED Colourblind (`CB`) Button (`#cbToggleBtn`)**:
  * `shell.js:1221` already renders a global `CB` toggle (`#siteCbBtn`) in the top navbar on every page.
  * `dao-do/index.html:1509` renders a **second** `CB` button right underneath it in the Đạo Đồ toolbar, backed by an independent unpersisted local `state.colorblind` boolean (L2058). Worse, `S.onCbChange` at L5101–5111 redraws the canvas **without ever updating `state.colorblind = (S.cb() === "red_green")`** — so the global navbar `CB` button has zero effect on the Đạo Đồ tree! Remove `#cbToggleBtn` and bind `state.colorblind` directly to `S.cb() === "red_green"`.
* **`site/dao-do/index.html:1820-1837` — Redundant `S.registerSearchItems()` loop**:
  * Loops over all 8,066 nodes on boot to register Keystones & Capabilities under `k: "dao"`, even though `build_site.py:846-877` ALREADY indexes all 58 Keystones (`k: "keystone"`) and 25 Capabilities (`k: "capability"`) in `SITE_META.searchIndex` — and `shell.js:795-798` immediately deduplicates and discards every single item registered by this loop!
* **`site/dao/index.html:1201-1204, 1392, 1733, 1752, 1790, 1888, 3076-3077` — Near-empty `"★ Has Way Art"` Filter Chip**:
  * `DAO_DATA.counts.arts === 1` — literally **1 out of 301 Đạo Ways** (`cam` / Cầm Đạo → `song-of-heavens-pipes`) has a Way Art. Dedicating a top-level filter toggle in the sticky filter bar for a 1/301 edge case is obsolete/misleading; the Art can simply appear as a section inside Cầm Đạo's overview instead of a global filter chip (and the Way Arts tab `#tabPaneArts` at L1290 should only render when a Way actually has arts, or fold into the Overview tab).

### A4. Stale Hardcoded Counts (Out of Sync with Live Data)

Multiple pages hardcode pre-v1.0 numbers instead of reading `SITE_META.counts` / bundle counts:

| File & Lines | Hardcoded Text | Actual Live Value |
|---|---|---|
| `site/index.html:1047` | `Search 4,695 characters...` | **6,478** search entries |
| `site/index.html:1087, 1254-1256, 1421, 1561` | `1,930` / `1,930 Portraits` | **2,038** cast & beasts / portraits |
| `site/index.html:1288-1292` | `239 Landmarks` / `965` events | **250** landmarks / **1,011** events |
| `site/index.html:1318-1322, 1425, 1478-1479` | `8,051 Nodes` / `43 Keystones` | **8,066** nodes / **58** keystones |
| `site/index.html:1334-1336, 1426, 1464-1465` | `634 Arts` (`619`), `666 Relics` (`661`), `166` Sets, `82` Glossary | **668** arts, **743** named items, **173** sets, **80** glossary |
| `site/index.html:1354-1358` | `1,748 Cast Presets` | **1,833** living cast presets |
| `site/index.html:1768` | `matches across all 6 archives` | Inconsistent with L1685 (`7 live sections`) |
| `site/history/index.html:1671-1673, 1908-1910, 4444` | `965 regional annals` / `Search all 965...` / `All Tiers (965)` | **1,011** chronicle events |
| `site/dao-do/index.html:1570` | `8,051 nodes` | **8,066** nodes |
| `site/planner/index.html:967, 1452` | `Load from Cast (1,748)` | **1,833** cast presets (`catalog.castList.length`) |
| `site/planner/index.html:1757, 1764-1765` | `All 2,188 Effects & formations active` | **6,051** combat effects in `wasm_lib.json` |

### A5. Unused CSS Rules Across `site/`

* **`site/assets/theme.css`**: `.card-grid` (L29, L1150), `.modal-dialog` (L37, L1607), `.sr-only` (L317), `.site-nav-link.is-coming` / `.site-nav-soon` (L462–476), `.page-title` (L877), `.page-subtitle` (L885), `.editorial-frame` (L1141–1149), `.engraved-header` (L1566–1578), `.tooltip-wrap` (L1646).
* **`site/characters/index.html`**: 30 unused classes listed in A1 above (plus ~1,774 lines of `?dev=1`-only CSS).
* **`site/codex/index.html`**: `.frame-1` (L101), `.trib-kind-body` / `.trib-kind-qi` / `.trib-kind-soul` (L784–786).
* **`site/history/index.html`**: `.legend-diamond` (L589), `.align-chinh` / `.align-trung` / `.align-ma` / `.align-fallen` (L1305–1308), `.region-pills-grid` (L1530).
* **`site/places/index.html`**: `.dragging` (L1386).
* **`site/planner/index.html`**: `.right-collapsed` (L89), `.three-col` (L360, L920), `.calc-source-list` / `.calc-source-row` (L741–755).

---

## 3. Category B — Clutter / Redundant Player-Facing UI (Recommend Cut or Collapse, Confirm with User)

### B1. Global Navigation & Chrome (`site/assets/shell.js` & `site/assets/theme.css`)

* **Overcrowded top nav bar (`shell.js:1203-1226`)**: 8 nav links (`Home`, `Characters`, `Places`, `World History`, `Đạo Catalogue`, `Đạo Đồ`, `Codex`, `Build Planner`) PLUS 6 utility controls (`Quick Search Ctrl+K`, `EN/VI`, `Theme`, `CB`, `?`, `☰`) in a single bar.
  * **Recommendation:**
    1. Drop the redundant **`Home`** nav link (the brand logo `道 Cultivation Compendium` already links to `index.html`).
    2. Move **`CB` (Colourblind)** and **`?` (Keyboard Shortcuts)** out of the primary top bar into a compact Display/Settings menu (or inside the mobile drawer / desktop footer). `?` is completely irrelevant on mobile touchscreens.
    3. Remove `Ctrl+K` `<kbd>` badge on mobile/narrow viewports and simplify the Search trigger to a clean search icon/field.

### B2. Landing Portal (`site/index.html`)

* **Extreme vertical bloat & section duplication (8 full sections!)**:
  1. Hero + Inline Omnibox Search (`#heroSearchInput`) + **9 Quick-Jump Pills** (`HERO_QUICK_PILLS`, L1168–1178)
  2. **6 Clickable World Stat Cards** (`#worldStatsGrid`, L1420–1433) — link to the exact same sections as the pills above and cards below
  3. **3-Step "New Player Guide" Strip** (`#guideSection`, L1059–1068, L1442–1502) — links to the exact same 6 sections AGAIN!
  4. **7 Large Showcase Destination Cards** (`#destGrid`, L1070–1079, L1244–1361) — links to all 7 sections a **4th time**, AND each card prints `d.stat(c)` **twice** (once on `.dest-media-stat` at L1529 and identically in `.dest-foot` at L1547!), plus an obsolete `"Live"` badge on every single card (L1516)!
  5. Featured Apex Cultivators (`#featuredSection`, 8 cards)
  6. Featured Great Projects (`#projectsSection`, 6 cards)
  7. Featured Flagship Đạo Ways (`#daoSection`, 6 cards)
  8. Featured Heavenly Tribulation Bosses (`#tribulationSection`, 6 cards)
  9. **Footer** (`L1126–1144`) — repeats **all 7 nav links** a 5th time AND repeats **4 utility buttons** (`Ctrl+K`, `Shortcuts ?`, `EN/VI`, `Dark/Light`) already pinned in the sticky header! Also displays raw internal git/build hash `World 8584e066 · Data v1` (`L1688–1690`).
* **Developer / third-party jargon in player-facing copy**:
  * `"PoB-style analytical Build Planner"` / `"Path-of-Building style"` (`L1076, L1354-1355, L1507`)
  * `"PoEDB-style reference"` (`L1332`)
  * `"Formula E power rankings"` (`L1252`)
  * `"L1–L5 breakdowns"` (`L1354-1355`; also `codex/index.html:4312`)
  * `"Continent 11"` (internal world-gen seed name! Appears in `index.html:1041,1065,1407,1438,1450`, `places/index.html:1633,1779,2152,2242,2736,3892`, `history/index.html:1671-1673,1792,1843-1845,4188,4581`, `world_map.js:1975-1976` — consider replacing with the canonical in-world continent name!)
  * `"canonical game data"` / `"offline-first bilingual encyclopedia"` / `"bilingual offline archive"` (`L1041, L1076, L1130, L1407, L1507, L1672`)
* **Recommendation:** Cut or merge the redundant **New Player Guide** + **Hero Quick Pills** + **duplicate footer buttons**, remove duplicate `.dest-foot` stat text & `"Live"` badges on destination cards, and rewrite dev jargon into clean player-facing xianxia prose.

### B3. Characters Page (`site/characters/index.html`)

Even after commit `8d3ff84da` and FP-56 (`IS_DEV_MODE`), significant player-facing clutter remains:

* **Filter bar overload (`L2420-2439`)**: Still has **12 visible controls** (Search, Sect, Tier, Element, Archetype, Trait, Sort, Page Size, 3 Flag Pills `Heroine`/`Romanceable`/`Multi-Portrait`, Reset) + hidden `#filterMimic`. On mobile, this stacks into 4–5 rows above the portrait grid!
  * **Recommendation:** Collapse secondary filters (`Tier`, `Element`, `Archetype`, `Trait`, `Page Size`, flag pills) into a clean collapsible **"Filters (N)"** drawer/sheet on mobile (and a compact 2nd row or popover on desktop).
* **Authoring `Tier A / Tier B / Tier C` exposed as a primary badge & filter (`L2426, L3651-3654, L4664-4666, L4722, L5040-5042`)**:
  * "Tier A / B / C" is an *internal narrative/authoring importance tier*, NOT a combat power tier — players routinely confuse "Tier A" with combat strength (especially next to Realm & Power Rank!).
  * **Recommendation:** Confirm with user — either cut the Tier badge from portrait cards & rename the filter to `"Role / Prominence"` (`Key Figure` / `Notable` / `Supporting`), or hide Tier entirely from player-facing cards.
* **Raw `Elo` & fight count (`Elo (32)`) in Dossier Stat Strip & Leaderboard Table (`L4726, L4758, L5063`)**:
  * Every ranked character shows **4 numbers**: `Global #`, `Sub-Rank #`, `Power`, AND `Elo (N)` (plus `Sort: Elo` at L3818). Since `Power` is strictly derived from the ladder rating, raw Elo + simulation fight count is redundant telemetry.
  * **Recommendation:** Keep `Global #`, `Realm Rank #`, and `Power`; drop or tuck `Elo` into a tooltip/secondary line.
* **Portrait Card badge density (`L4653-4708`)**:
  * Each card can stack up to **8 overlays/badges**: top-left `#Rank`, top-right `Power` + `▣ N` portraits, bottom-left `Realm`, bottom-right `Tier`, plus `Heroine`, `Paired`/`Romanceable`, and **3 Trait pills** below the subtitle.
  * **Recommendation:** Keep cards crisp on mobile/desktop: Portrait + `#Rank` + `Name` + `Sect` + `Realm` (+ subtle `✦` heroine indicator). Move `Tier`, `▣ N`, `Paired`, and the 3 trait chips into the Dossier.
* **Redundant Traits display in Dossier (`L5137-5157` vs `L5220`)**:
  * Traits appear **both** as a full `Traits (N)` section card above the subtabs (with desktop-only hint `"Hover for details · Click for Codex"`) **AND** again inside the `"Traits (N) & Lore"` subtab!
  * **Recommendation:** Show Traits once (either compact chips in overview OR full detail in the Traits & Lore tab, not both) and omit the `"Hover for details"` hint on touch devices.

### B4. Build Planner (`site/planner/index.html`)

* **Dual stacked Benchmark cards in Left Rail (`L949-950, L1572-1597, L1705-1822`)**:
  * Left rail stacks **`#leftWasmHost` ("Real Engine Benchmark (WASM)")** directly above **`#leftBenchmarkHost` ("Benchmark Gauge")** — with **two separate target dropdowns** (`#wasmTargetKindSel` vs `#cfgTargetKind`), two win-rate readouts, two DPS readouts, and two Power readouts!
  * Furthermore, `#leftWasmHost` exposes developer implementation details to players: `"Real Engine Benchmark (WASM)"`, `"C++17"` badge (`L1775`), `"Running 16 C++ Fights…"`, `"Formula E"`, latency pill (`15 ms`), and `"python -I tools/site/serve.py --open"` error text (`wasm_benchmark.js:37`).
  * **Recommendation:** Unify into a single **"Combat Simulation"** card sharing the target selector from `Target & Conditions`, using player-facing copy (`"Simulate 16 Duels"` instead of `"Benchmark (WASM)"` / `"C++17"` / `"Formula E"`), and collapse advanced condition checkboxes (`Target Burning`, `Sundered`, etc.) into a collapsible accordion on mobile.
* **Right rail completely hidden below `1280px` (`L913-916`)**:
  * `.pob-right { display: none; }` hides Snapshot A/B Compare and Build Manifest entirely on tablets & mobile (no tab or drawer fallback!). Needs to become a tab or sheet in the mobile redesign.

### B5. Other Pages (Minor Clutter)

* **Codex (`site/codex/index.html:1064-1076`)**: **11 horizontal tabs** in the subbar (`Combat Arts`, `Artifacts & Gear`, `Item Sets`, `Công Pháp`, `Formations & Talismans`, `Alchemy & Materials`, `Beasts & Insects`, `Traits & Roots`, `Realms & Progression`, `Tribulation Bosses`, `Hán-Việt Glossary`) wrap heavily on mobile; consider grouping or using a scrollable pill rail / category selector on mobile. Also remove `L1007` dev footer `"All numbers exported directly from live game data."`.
* **Places (`site/places/index.html:1724-1732`) & History (`site/history/index.html:1715-1722`)**: Map views expose **6 separate layer toggle buttons** in the top toolbar (`Sect Borders`, `Territory Wash`, `Region Lines`, `Sect Labels`, `Map Symbols`/`Sect Seats`, `Region Names`/`Events`). Collapse into a single **"Layers ▾"** popover on mobile!
* **Đạo Đồ (`site/dao-do/index.html:1501-1533`)**: Top toolbar crams Search + 3-way `Auto/Icons/Dots` render toggle + Color Mode + duplicate `CB` + Mastery Mode + Side Trees + Capabilities + Points pill, plus a full 13-land pill bar underneath, eating vertical canvas space on mobile. Collapse `Auto/Icons/Dots` & Color Mode into a Canvas Options popover.

---

## 4. Category C — Data & Asset Payload Bloat

### C1. Current Data Bundle Inventory (`site/data/`)

| File | Size on Disk | Primary Consumer | Bloat / Unused / Optimization Opportunity |
|---|---:|---|---|
| `characters.data.js` | **16.98 MB** | `characters` | **9.63 MB (56.7%)** is `?dev=1`-only QA/Panel data (`build_audit` 4.72 MB, `content_audit` 4.05 MB, `panel_review` 1.31 MB, dev lookups 37 KB). Another **~1.45 MB** is denormalized `traits` (1.19 MB) + `realm` (477 KB) + `rating.sig` (21.5 KB, **completely unused**!) + `location.region_id` (3.2 KB, unused). **Target size: ~5.9 MB (-65%)**. |
| `build_reviews_v2.data.js` | **9.25 MB** | `characters` (`?dev=1` only) | **100% dev-only** internal 5-Advisor LLM essays & 10,200 wishlist pitches. Shipped into `--dist` unnecessarily. **Target: 0 MB (remove from site/dist)**. |
| `dao.data.js` | **3.69 MB** | `dao`, `planner`, *(blocking tooltip load on `codex`!)* | `ways[].themeStats` (**52.2 KB**) and `ways[].reqElements` (**0.8 KB**) are **never read anywhere in `site/`**. `baseline: "m3-alpha-1"` is an obsolete milestone tag. Also loaded synchronously by `codex/index.html` ONLY for hover tooltips! |
| `places.data.js` | **3.63 MB** | `places`, *(lazy tooltip load on `characters`)* | `history` (915 KB) + `lore` (852 KB) + `look` (590 KB) = 2.36 MB of prose across 1,494 places. Minor unused fields: `regions[].centre_tile/landmass/special_count/seat_count`, `great_projects[].stage_costs/maintenance/host_region_id` (~0.7 KB). |
| `wasm_lib.json` | **3.35 MB** | `planner` (lazy on click) | **~830 KB (-25%)** of prose/provenance fields unused by C++17 `fight_core.wasm`: `combat_effects.effects[].rule` (480.8 KB), `arts[].rule` (132.0 KB), `source` (67.2 KB), `host_dao` (59.7 KB), `approx` (46.9 KB), `hosts`/`host` (44.3 KB), `not_run`/`lines`/`engine_choice` (4.7 KB). |
| `codex.data.js` | **3.22 MB** | `codex`, `planner`, *(blocking load on `dao` & `history`!)* | Minor unused fields: `arts[].has_ward/has_empower/has_stance/soul_part` (~0.9 KB), `traits[].opens/likes/dislikes/direction` (~3.6 KB). Main problem is **synchronous loading on `dao` and `history`** (see C2). |
| `planner.data.js` | **1.71 MB** | `planner` | Lean; note `effects` (871 KB) overlaps with `dao.data.js`'s `effects` (1,344 KB), both of which are loaded simultaneously on `planner/index.html`! |
| `site_meta.js` | **1.01 MB** | `index.html` + global `Ctrl+K` | Loaded **synchronously on all 7 subpages** solely for the `Ctrl+K` modal. Should be lazy-loaded on first Search open on subpages (**-1.01 MB** per subpage initial load). |
| `history.data.js` | **0.89 MB** | `history`, *(blocking tooltip load on `codex`!)* | Minor unused fields: `sects[].leader_id/treasury`, `events[].famous` (~1.0 KB). Adding 34 precomputed `codex_id` strings (~1.5 KB) lets `history/index.html` drop its **3.22 MB** `codex.data.js` `<script>` tag! |
| `dao_do.data.js` | **0.81 MB** | `dao-do`, `planner` | Well-packed (array-encoded nodes/edges). |
| `map_geo.data.js` | **0.08 MB** | `places`, `history` | Well-packed. |

### C2. Unnecessary Synchronous & Eager Script Loads (Mobile Load-Time Killer)

| Page | Currently Loads Synchronously (Initial Paint) | Unnecessary Load | Immediate Savings |
|---|---|---|---|
| **`site/characters/index.html`** | `site_meta.js` (1.01 MB) + `characters.data.js` (16.98 MB) = **18.0 MB**; PLUS first tap/hover inside `.dossier-pane` triggers `ensureCrossRefBundles()` (`L6262-6270`) loading **11.43 MB** (`codex`+`dao`+`history`+`places`)! | 9.63 MB dev QA in `characters.data.js` + 1.01 MB `site_meta.js` + 11.43 MB eager cross-ref load on touch devices | **-10.64 MB initial** (to ~7.3 MB, or **~5.9 MB** with trait/realm normalization) + **-11.43 MB avoided on mobile** |
| **`site/codex/index.html`** | `site_meta.js` (1.01 MB) + `codex.data.js` (3.22 MB) + **`dao.data.js` (3.69 MB)** + **`history.data.js` (0.89 MB)** = **8.81 MB** | `codex/index.html` has **0 direct references** to `DAO_DATA` or `HISTORY_DATA`! Loaded only for hover tooltips (`L1016-1017`). | **-5.59 MB (-63%)** initial load (to 3.22 MB) |
| **`site/dao/index.html`** | `site_meta.js` (1.01 MB) + `dao.data.js` (3.69 MB) + **`codex.data.js` (3.22 MB)** = **7.92 MB** | `dao/index.html` has **0 direct references** to `CODEX_DATA`! Loaded only for hover tooltips (`L1309`). | **-4.23 MB (-53%)** initial load (to 3.69 MB) |
| **`site/history/index.html`** | `site_meta.js` (1.01 MB) + `map_geo.data.js` (0.08 MB) + `history.data.js` (0.89 MB) + **`codex.data.js` (3.22 MB)** = **5.20 MB** | `codex.data.js` (`L1947`) is only read at `L1965-1998` to match 34 `legendary_items` keys to Codex IDs! | **-4.23 MB (-81%)** initial load (to 0.97 MB) |
| **`site/places/index.html`** | `site_meta.js` (1.01 MB) + `map_geo.data.js` (0.08 MB) + `places.data.js` (3.63 MB) = **4.72 MB** | `site_meta.js` only needed on `Ctrl+K` | **-1.01 MB (-21%)** initial load |
| **`site/dao-do/index.html`** | `site_meta.js` (1.01 MB) + `dao_do.data.js` (0.81 MB) = **1.82 MB** | `site_meta.js` only needed on `Ctrl+K` | **-1.01 MB (-55%)** initial load |
| **`site/planner/index.html`** | `site_meta.js` (1.01 MB) + `planner.data.js` (1.71 MB) + `codex.data.js` (3.22 MB) + `dao.data.js` (3.69 MB) + `dao_do.data.js` (0.81 MB) = **10.44 MB** | `site_meta.js` (1.01 MB) only needed on `Ctrl+K`; `dao.data.js` `effects` (1.34 MB) duplicates `planner.data.js` `effects` (0.87 MB) | **-1.01 MB** immediate (+ ~1.34 MB if deduplicated) |

> **Touch/Mobile Tooltip Strategy:** `entity_tooltip.js` is primarily a desktop hover feature (`pointerover`). Gating cross-reference tooltip bundle lazy-loading behind `window.matchMedia("(hover: hover) and (pointer: fine)").matches` — and loading only the *specific* bundle needed for the hovered `data-entity-type` instead of all 4 bundles at once — prevents mobile users from ever downloading 3–11 MB of unneeded cross-page data.

### C3. Duplicated Runtime Lookup Tables

* `STAT_LABELS` is independently hardcoded in `site/codex/index.html:1079-1166`, `site/planner/index.html:1158-1219`, `planner.data.js` (`stat_labels`), `dao.data.js` (`stats`), and `dao_do.data.js` (`stats`).
* `TRAIT_GROUP_LABELS` / `TRAIT_CAT_LABELS` is duplicated in `site/characters/index.html:2585-2596` and `site/planner/index.html:1104-1117` (and already exported in `codex.data.js` `tabs.traits.categories`).
* `FALLBACK_SECT_COLORS` / `FALLEN_HISTORICAL_COLORS` in `places/index.html:1843-1851` and `history/index.html:2012-2024` belong in `export_places.py` / `export_history.py`.

---

## 5. Exact Cleanup Checklist (File-by-File Action Items)

### `tools/site/export_characters.py`
- [ ] Stop writing `site/data/build_reviews_v2.data.js` (remove `_load_v2_panel_reviews`, `BUILD_REVIEWS_V2_*`, and v2 selftest blocks at L406–805, L1093–1097, L2968–3041) — or gate behind an opt-in `--with-dev-qa` CLI flag not used by default/dist.
- [ ] Strip `build_audit`, `content_audit`, `panel_review`, `content_level`, `build_level`, and dev-only `lookups.*` / `counts.*` from `characters.data.js` (L2001–2005, L2117–2121, L2170–2320, L2447–2960).
- [ ] Remove unused `rating.sig` (21.5 KB) and `location.region_id` (3.2 KB).
- [ ] *(Optional Phase 2 payload pass)* Normalize `characters[].traits` to ID/tier refs referencing `lookups.traits` (-1.0 MB) and `characters[].realm` to `[realmIdx, stageIdx]` (-450 KB).
- [ ] Delete stale `site/data/build_reviews_v2.data.js` from disk once decoupled.

### `tools/site/export_history.py`
- [ ] Precompute `codex_id` directly on each of the 34 `legendary_items` entries at export time (~1.5 KB) so `site/history/index.html` no longer needs `../data/codex.data.js` (3.22 MB).
- [ ] Drop unused `sects[].leader_id`, `sects[].treasury`, `events[].famous`.

### `tools/site/export_planner.py`
- [ ] Extend `_strip_doc()` (L102–108) or add `_strip_wasm_nonruntime()` in `build_wasm_lib()` (L878–935) to drop prose/provenance keys unused by `fight_core.wasm` (`rule`, `source`, `host_dao`, `hosts`, `host`, `approx`, `not_run`, `lines`, `engine_choice`) — saving ~830 KB.

### `tools/site/export_dao.py` & `tools/site/export_codex.py` & `tools/site/export_places.py`
- [ ] `export_dao.py:586`: drop unused `ways[].themeStats` (52.2 KB), `ways[].reqElements` (0.8 KB), and legacy `baseline: "m3-alpha-1"`.
- [ ] `export_codex.py`: drop unused `arts[].has_ward/has_empower/has_stance/soul_part` and `traits[].opens/likes/dislikes/direction`.
- [ ] `export_places.py`: drop unused `regions[].centre_tile/landmass/special_count/seat_count` and `great_projects[].stage_costs/maintenance/host_region_id`.

### `tools/site/build_site.py`
- [ ] If any local-only dev `.data.js` remains in `site/data/`, explicitly exclude it from `package_dist()` (`L1298-1301`) so dev bundles never ship in `--dist`.
- [ ] Remove `"status": "coming"` dead branch once all sections are permanently live (or keep minimal readiness check without "Wave 4" UI).

### `tools/site/verify_site.py`
- [ ] Remove `BUILD_REVIEWS_V2_MAX_BYTES` (L73) and tighten `CHARACTERS_DATA_MAX_BYTES` (L72) from `20_000_000` down to `8_500_000` (or `7_000_000` after trait/realm normalization).
- [ ] Remove `"cl", "bl", "mimic", "stature", "panel"` from `ALLOWED_HASH_PARAMS["characters/index.html"]` (L76).
- [ ] Remove/relocate the dev-QA verification blocks in `check_media_paths()` (L388–849: 0–10 depth checklists, Pass 3 / v3.1 synergy sentinels, 502-build v2 5-Advisor panel checks) — move build-scoring integrity checks into a standalone `tools/verify_build_qa.py` if still wanted for authoring QA.
- [ ] Update `check_html_js_offline()` / `check_entity_tooltip_runtime()` if `site_meta.js` or tooltip bundles become lazy-loaded.

### `site/assets/shell.js` & `site/assets/theme.css`
- [ ] `shell.js:669-671, 1193-1197`: remove `is-coming`, `.site-nav-soon`, `"Coming Soon · Wave 4"`, and `LEGACY_THEME` (`L92, L1418`).
- [ ] `shell.js`: add lazy-loading of `site_meta.js` inside `openSearch()` so the 7 subpages can drop `<script src="../data/site_meta.js">` from initial load.
- [ ] `shell.js:1203-1226`: declutter top navbar per Category B1 (drop redundant `Home` link, relocate `CB` and `?` off the primary mobile/desktop bar).
- [ ] `theme.css`: remove unused rules (`.site-nav-link.is-coming`, `.site-nav-soon`, `.card-grid`, `.modal-dialog`, `.sr-only`, `.page-title`, `.page-subtitle`, `.editorial-frame`, `.engraved-header`, `.tooltip-wrap`); rename `.status-soon` or alias it cleanly without "soon" semantics.

### `site/assets/entity_tooltip.js`
- [ ] Support on-demand, per-entity-type lazy bundle loading gated on `(hover: hover) and (pointer: fine)` so subpages don't block initial paint on 3–11 MB of tooltip bundles and mobile devices never download them.

### `site/characters/index.html`
- [ ] Remove all ~1,815 lines of dev-only / dead CSS (`L168-662`, `L709-2008`, `L2288-2311`).
- [ ] Remove `<select id="filterMimic">` (`L2427`), `<div id="roundtableModal">` (`L2472`), and `#btnCopyJson` (`L5209, L5246-5248`).
- [ ] Remove all ~1,750 lines of dead & `IS_DEV_MODE` JS (`IS_DEV_MODE`, `ensureBuildReviewsV2`, `L2762-3246`, `L3540-3583`, `L3660-3770`, `renderDepthOverview` `L3840-3976`, dead listeners `L4018-4565`, `L4814-4865`, `L5262-5969`).
- [ ] Replace unconditional `ensureCrossRefBundles()` (`L6262-6270`) with hover-only, per-type tooltip loading.
- [ ] Drop `<script src="../data/site_meta.js">` (`L2477`) once `shell.js` lazy-loads it.
- [ ] *(Confirm with user)* Simplify filter bar, remove/rename `Tier A/B/C`, drop `Elo` stat box/column, slim portrait card badges, and deduplicate Dossier Traits section.

### `site/index.html`
- [ ] Replace all hardcoded stale counts (`4,695`, `1,930`, `239`, `965`, `8,051`, `43`, `634`, `666`, `166`, `1,748`, `"6 archives"`) with live `META.counts` / `META.searchIndex.length`.
- [ ] Remove `.dest-card.upcoming` (`L451`), `"Live"`/`"Coming Soon"` badges (`L1515-1524`), and duplicate `d.stat(c)` readout in `.dest-foot` (`L1547`).
- [ ] Rewrite developer jargon (`PoB-style`, `PoEDB-style`, `Formula E`, `L1–L5`, `Continent 11`, `canonical game data`, `offline archive`, raw `World 8584e066 · Data v1` hash).
- [ ] *(Confirm with user)* Trim/merge redundant Hero Quick Pills, New Player Guide, and duplicate footer controls.

### `site/codex/index.html`
- [ ] Remove blocking `<script src="../data/dao.data.js">` (`L1016`, 3.69 MB), `<script src="../data/history.data.js">` (`L1017`, 0.89 MB), and `<script src="../data/site_meta.js">` (`L1014`, 1.01 MB).
- [ ] Remove unused CSS (`.frame-1` L101, `.trib-kind-*` L784–786) and dev jargon (`L1–L5` at L4312, footer at L1007).

### `site/dao/index.html`
- [ ] Remove blocking `<script src="../data/codex.data.js">` (`L1309`, 3.22 MB) and `<script src="../data/site_meta.js">` (`L1307`, 1.01 MB).
- [ ] Remove the 1-of-301 `#toggleArt` (`"★ Has Way Art"`) filter button (`L1201-1204, L1392, L1733, L1752, L1790, L1888, L3076-3077`) and dynamically compute `"Open (N)"` / `"Secret (N)"` labels (`L1195-1196`) from `DATA.counts`.

### `site/dao-do/index.html`
- [ ] Remove duplicate & desynced `#cbToggleBtn` (`L1509, L4976-4983`) and wire `state.colorblind` directly to `S.cb() === "red_green"` on boot and inside `S.onCbChange()` (`L5101-5111`).
- [ ] Remove redundant `S.registerSearchItems(extraGlobalSearch)` loop (`L1820-1837`).
- [ ] Replace stale hardcoded `"8,051 nodes"` (`L1570`) with live `N`.
- [ ] Drop blocking `<script src="../data/site_meta.js">` (`L1646`, 1.01 MB).

### `site/history/index.html`
- [ ] Remove blocking `<script src="../data/codex.data.js">` (`L1947`, 3.22 MB) and `L1965-1998` runtime matcher once `export_history.py` emits `codex_id` on `legendary_items`.
- [ ] Drop blocking `<script src="../data/site_meta.js">` (`L1943`, 1.01 MB).
- [ ] Replace all 4 hardcoded `"965"` strings (`L1671-1673, L1908-1910, L4444`) with live `D.events.length`.
- [ ] Remove unused CSS (`.legend-diamond` L589, `.align-*` L1305–1308, `.region-pills-grid` L1530) and `"Continent 11"` dev copy.

### `site/places/index.html`
- [ ] Remove dead `#atlasScopeGroup` (`Painted (1,494)` / `All (1,494)`) HTML, labels, listeners, and Atlas `state.scope` branch (`L1673-1676, L2202-2211, L2508-2509, L4003-4014`).
- [ ] Remove duplicate `wireFadeImages()` (`L1893-1910`) in favor of `SiteShell.enhanceImages()`, unused `.dragging` CSS (`L1386`), `"Continent 11"` copy, and blocking `<script src="../data/site_meta.js">` (`L1787`).

### `site/planner/index.html` & `site/planner/wasm_benchmark.js`
- [ ] Fix stale hardcoded counts: `"Load from Cast (1,748)"` (`L1452` → `catalog.castList.length`) and `"All 2,188 Effects"` (`L1757, L1764-1765` → live effect count).
- [ ] Remove unused CSS (`.right-collapsed` L89, `.three-col` L360/L920, `.calc-source-list`/`.calc-source-row` L741–755).
- [ ] Drop blocking `<script src="../data/site_meta.js">` (`L1005`, 1.01 MB).
- [ ] Replace dev jargon (`WASM`, `C++17`, `Formula E`, `16 C++ Fights`, `python -I tools/site/serve.py --open`) with player-facing Duel Simulation copy.
- [ ] *(Confirm with user)* Merge `#leftWasmHost` and `#leftBenchmarkHost` into a single Combat Simulation card with one shared target selector, and expose Snapshot Compare / Manifest on `<1280px` viewports.
