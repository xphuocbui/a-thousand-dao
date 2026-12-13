# *A Thousand Dao* Compendium — Wave 3 Visual, Interactive & Regression Verification Report

**Date:** 2026-12-12  
**Gate:** Wave 3 — Full Cross-Site Visual, Interactive & Regression Verification Gate  
**Scope:** All 8 Compendium pages (`index.html`, `characters/`, `codex/`, `places/`, `dao/`, `dao-do/`, `history/`, `planner/`), shared shell (`theme.css`, `shell.js`, `entity_tooltip.js`), data bundles (`site/data/`), and `tools/site/verify_site.py`  
**Screenshots:** [`shots_after/`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/compendium-ux-audit-2026-12-12/shots_after) (22 PNG captures: 8 desktop `1440×900`, 14 mobile `390×844` touch @ 2× DPR)

---

## 1. Overall Verdict

### **`PASS WITH MINOR FINDINGS`**

- **Static & Data Verification (`verify_site.py`):** **33 / 33 PASS** (`0` failures).
- **Hard Browser Gates (8 pages × 3 viewports = 24 runs):** **24 / 24 PASS** (`0` console errors, `0` uncaught exceptions, `0` broken visible images, `0px` horizontal overflow everywhere, `#siteMenuBtn` `44×44px` inside viewport on all 8 pages at `390px` and `360px`).
- **Mobile Touch Interactive Flows (`390×844`, `(hover: none)`, `(pointer: coarse)`):** **7 / 7 PASS** (Nav Drawer theme/lang/CB cycle, Lazy `site_meta.js` Global Search, Characters Filters/Dossier/4 Tabs/Entity Sheet/Next Stepper/Light+VI, Codex Mobile Dossier, Places Mobile Dossier, Planner Load Cast/Stats & Sim/16-Duel WASM Sim/Manifest, Đạo Đồ Colourblind Sync).
- **Visual Inspection (22 screenshots):** **0 P0**, **0 P1**, **9 minor P2 cosmetic polish nits** (e.g., clipped search placeholders on narrow mobile, desktop character card trait pill hard-clipping without ellipsis, desktop Planner 5th tab right-edge clipping, 2-column Places card footer wrapping on mobile). None block release or usability.

---

## 2. Static & Data Verification (`tools/site/verify_site.py`)

Command: `python -I tools/site/verify_site.py` (exit code `0`, 29s)

```text
VERIFICATION PASSED: 33/33 checks passed (0 failures).
```

Key verified invariants:
- **All 8 exporters (`--check` & `--selftest`) + `build_site.py --check`:** PASS.
- **Payload & Normalized Data Contract (schema v3):**
  - `characters.data.js` = `6,306,730 bytes` (~6.01 MB, `< 8 MB` budget; down from 16.98 MB, **-64.6%**), `0` dev keys, `11,110` trait refs, `2,038` realm refs, no dev-only bundles (`build_reviews_v2.data.js` removed).
  - `site_meta.js` = `1,061,835 bytes` (1036.9 KB `< 1.5 MB`), `6,478` search entries across 22 kinds, all 7 sections live; eager `<script>` only on `site/index.html` (`1` eager tag), lazy loader present in `shell.js`.
  - History relics `23/34` pre-linked to Codex via `codex_id`.
  - Dist dry-run: `29` site files (`25.65 MB`, down from `46.7 MB`) + `6,383` media files (`1,394.38 MB`) all verified on disk.
- **JS Syntax, Fonts & Cross-Links:** All 16 external JS files + 8 inline scripts pass `node --check`; `0` Georgia font fallbacks; `0` external CDNs; `100%` of `6,478` search deep-links and cross-page entity refs resolve cleanly.
- **Planner Engine & WASM:** `7/7` JS calculation assertions pass; `fight_core.wasm` (`483.2 KiB`), `0` `SharedArrayBuffer` refs, Node WASM 1-fight smoke test passed in `9.97ms`.
- **EntityTooltip Node VM Check:** `15/15` entity resolutions pass across `en`/`vi` with `0` `undefined`/`NaN`.

---

## 3. Full 8-Page × 3-Viewport Telemetry (Before vs. After)

Measured via headless Chrome CDP served over in-process local HTTP (`127.0.0.1`, COOP/COEP headers) with real mobile emulation (`deviceScaleFactor: 2`, `mobile: true`, touch enabled; verified `matchMedia("(hover: none)") === true` and `matchMedia("(pointer: coarse)") === true` on `390×844` and `360×800`).

### 3.1 Mobile `390×844` (2× DPR, Touch) — Before vs. After

| Page | Overflow (Before → After) | `#siteMenuBtn` `☰` (`390px`) | Sticky Subbar Height\* (Before → After) | First Content `Y` (Before → After) | Console / Img Errors | Gate |
|---|---:|---|---:|---:|---:|---|
| **Home** (`index.html`) | `+160px` → **`0px`** (`390/390`) | `44×44` (`336..380`) IN | `—` → **`—`** | `670px` → **`~430px`** *(stats)* / `813px` *(dest)* | `0` / `0` | **PASS** |
| **Characters** (`characters/`) | `+160px` → **`0px`** (`390/390`) | `44×44` (`336..380`) IN | `577px` → **`93px`** (-83.9%) | `716px` → **`312px`** | `0` / `0` | **PASS** |
| **Codex** (`codex/`) | `+160px` → **`0px`** (`390/390`) | `44×44` (`336..380`) IN | `369px` → **`95px`**† (-74.3%) | `479px` → **`308px`** | `0` / `0` | **PASS** |
| **Places** (`places/`) | `+160px` → **`0px`** (`390/390`) | `44×44` (`336..380`) IN | `210px` → **`95px`** (-54.8%) | `671px` → **`506px`** | `0` / `0` | **PASS** |
| **Đạo Catalogue** (`dao/`) | `+160px` → **`0px`** (`390/390`) | `44×44` (`336..380`) IN | `206px` → **`94px`** (-54.4%) | `835px` → **`284px`** | `0` / `0` | **PASS** |
| **Đạo Đồ** (`dao-do/`) | `+160px` → **`0px`** (`390/390`) | `44×44` (`336..380`) IN | `208px` → **`88px`** (-57.7%) | `262px` → **`142px`** *(canvas)* | `0` / `0` | **PASS** |
| **World History** (`history/`) | `+160px` (+138 scrubber) → **`0px`** | `44×44` (`336..380`) IN | `182px` → **`57px`** (-68.7%) | `—` → **`530px`** *(map)* | `0` / `0` | **PASS** |
| **Build Planner** (`planner/`) | `+372px` (303 nodes) → **`0px`** | `44×44` (`336..380`) IN | `138px` (+1200 rail) → **`57px` + `57px` KPI** | `~1390px` → **`178px`** *(editor tabs)* | `0` / `0` | **PASS** |

*\*Measured while scrolled (`scrollY = 500`) to capture true visible sticky subbar height below the `54px` `.site-nav`.*  
*†Codex `#codexSubbar` has box height `184px` with `top: -35px` on mobile scroll so its `.header-top` (`89px`) slides behind `.site-nav` (`54px`), leaving `95px` visible (`54 + 95 = 149px` total sticky chrome).*

### 3.2 Small Mobile `360×800` (2× DPR, Touch) — Before vs. After

| Page | Overflow (Before → After) | `#siteMenuBtn` `☰` (`360px`) | Sticky Subbar Height\* (Before → After) | First Content `Y` | Console / Img Errors | Gate |
|---|---:|---|---:|---:|---:|---|
| **Home** | `+190px` → **`0px`** (`360/360`) | `44×44` (`306..350`) IN | `—` | `~440px` *(stats)* | `0` / `0` | **PASS** |
| **Characters** | `+190px` → **`0px`** (`360/360`) | `44×44` (`306..350`) IN | `577px` → **`93px`** | `312px` | `0` / `0` | **PASS** |
| **Codex** | `+190px` → **`0px`** (`360/360`) | `44×44` (`306..350`) IN | `369px` → **`95px`**† | `308px` | `0` / `0` | **PASS** |
| **Places** | `+190px` → **`0px`** (`360/360`) | `44×44` (`306..350`) IN | `247px` → **`95px`** | `506px` | `0` / `0` | **PASS** |
| **Đạo Catalogue** | `+190px` → **`0px`** (`360/360`) | `44×44` (`306..350`) IN | `206px` → **`94px`** | `284px` | `0` / `0` | **PASS** |
| **Đạo Đồ** | `+190px` → **`0px`** (`360/360`) | `44×44` (`306..350`) IN | `208px` → **`88px`** | `142px` | `0` / `0` | **PASS** |
| **World History** | `+190px` (+168 scrubber) → **`0px`** | `44×44` (`306..350`) IN | `182px` → **`57px`** | `551px` | `0` / `0` | **PASS** |
| **Build Planner** | `+402px` (306 nodes) → **`0px`** | `44×44` (`306..350`) IN | `138px` → **`57px` + `57px` KPI** | `178px` | `0` / `0` | **PASS** |

### 3.3 Desktop `1440×900` (1× DPR, Mouse) — After Telemetry

| Page | `docSW / bodySW` | Overflow | Nav Height | Sticky Subbar Height | Visible Imgs / Broken | Console Errors | Gate |
|---|---:|---:|---:|---:|---:|---:|---|
| **Home** | `1430 / 1430` | **`0px`** | `54px` | `—` | `30 / 0` | `0` | **PASS** |
| **Characters** | `1430 / 1430` | **`0px`** | `54px` | **`92px`** *(was `190px`)* | `61 / 0` | `0` | **PASS** |
| **Codex** | `1430 / 1430` | **`0px`** | `54px` | **`159px`** | `48 / 0` | `0` | **PASS** |
| **Places** | `1430 / 1430` | **`0px`** | `54px` | **`96px`** | `49 / 0` | `0` | **PASS** |
| **Đạo Catalogue** | `1430 / 1430` | **`0px`** | `54px` | **`82px`** | `227 / 0` | `0` | **PASS** |
| **Đạo Đồ** | `1440 / 1440` | **`0px`** | `54px` | **`81px`** *(toolbar)* | `0 / 0` *(canvas)* | `0` | **PASS** |
| **World History** | `1430 / 1430` | **`0px`** | `54px` | **`50px`** | `0 / 0` *(canvas)* | `0` | **PASS** |
| **Build Planner** | `1430 / 1430` | **`0px`** | `54px` | **`52px`** | `48 / 0` | `0` | **PASS** |

---

## 4. Interactive Touch & Cross-Page Flow Results (`390×844` Touch)

All interactions dispatched real touch events (`Input.dispatchTouchEvent` `touchStart` → `touchEnd`) with `(hover: none)` and `(pointer: coarse)` active.

| # | Flow | Result | Empirical Verification Evidence |
|---|---|---|---|
| **1** | **Mobile Nav Drawer** (`index.html`) | **PASS** | Tap `#siteMenuBtn` → `#siteDrawer.open` (`left: 70, right: 390, 320×844`), `body.drawer-open: true`. `#siteDrawerThemeBtn` → `data-theme="light"`; `#siteDrawerLangVi` → `lang="vi"`; `#siteDrawerCbBtn` → `data-cb="red_green"`. All 3 restored cleanly (`dark`/`en`/`none`) and `#siteDrawerClose` closed drawer. `0` errors. |
| **2** | **Lazy `site_meta.js` Global Search** (`characters/`) | **PASS** | Fresh load confirmed `typeof window.SITE_META === "undefined"`. Tap `#siteSearchTrigger`, enter `"Ngu Lam"` → `window.SITE_META` lazy-loaded (`6,478` entries), returned **32 results** starting with `Ngu Lam Sơn 虞嵐山 · Thúy Vi Tông · Nascent Soul`. `0` errors. |
| **3A** | **Characters Filter Sheet** (`characters/`) | **PASS** | Tap `#btnOpenFilterSheet` → `#filterSheet.open` (`390×709`, `top: 135..844`). Toggled `#sheetHeroine` → CTA updated `"Show 2,038 Characters"` → `"Show 22 Characters"`. Tap `#btnSheetApply` → sheet closed, `1` active chip, `22` cards rendered, `0px` overflow. Reset restored full roster. |
| **3B** | **Characters Mobile Dossier + 4 Tabs** (`characters/`) | **PASS** | Tap `.char-card[data-id="ngu_lam_son"]` → `#dossierPane.open` at `top: 0`, `height: 844`, `z-index: 90 > nav (60)`, `#btnCloseMobile` (`72×44` at `top: 4, left: 12`) clickable, not intercepted by entity sheet. Switched all 4 tabs (`Overview`, `Build`, `Traits & Lore 10`, `Ties & History 12`): **`0`** `undefined`/`NaN`/`[object Object]`, **`0`** raw slugs (`tong_chu`, `dao_lu`, `su_do`, `truong_lao`, `de_tu`), `0px` overflow on all 4 tabs. |
| **3C** | **Characters Touch Entity Sheet + Stepper + Light/VI** | **PASS** | Touch-tapped `[data-entity-type="dao"][data-entity-id="sinh_tu"]` inside Build tab → `#siteEntitySheet.open` at `z-index: 130 > dossier (90)` (`top: 588..844`), displayed rich `Sinh Tử Đạo` description and `"Open Full Entry ↗"` CTA; closed cleanly. Tapped `#btnNextEntry` (`›`) → advanced from `Ngu Lam Sơn` to `Hứa Thanh Đào`. Switched to Light Parchment + VI (`0px` overflow in both dossier and roster), closed via `#btnCloseMobile`. `0` errors. |
| **4** | **Codex Mobile Dossier** (`codex/`) | **PASS** | Touch-tapped `.cx-card[data-select-id]` → `#dossierPane.open` at `top: 0`, `height: 844`, `z-index: 90 > nav (60)`, `#btnCloseMobile` clickable, `interceptedByEntitySheet: false`, `0px` overflow, `0` errors. |
| **5** | **Places Mobile Dossier** (`places/`) | **PASS** | Touch-tapped `.place-card` → `#dossierPane.open` at `top: 0`, `height: 844`, `z-index: 90 > nav (60)`, `#dossierCloseMobile` clickable, `interceptedByEntitySheet: false`, `0px` overflow, `0` errors. |
| **6** | **Planner Mobile Flows** (`planner/`) | **PASS** | Tapped `#btnLoadCast` (`60` visible cast rows) → touch-tapped first row (`Mạc Quy Khư`) → loaded cast & closed modal (`interceptedByEntitySheet: false`, `0px` overflow). Toggled `#btnStatsDrawer` (`Stats & Sim ▾` → `▴`, `#pobLeft` height `1387px`, `0px` overflow). Tapped `#btnSimulateDuels` → WASM completed (`SIMULATED · 16 DUELS`, `100.0% 16W–0L`, `Power 7.04M`, `271.4K/s DPS`). Switched to `.pob-tab.tab-manifest` → `#tabManifestHost` rendered full manifest (`Active Build Manifest · Mạc Quy Khư`, `0px` overflow throughout). `0` errors. |
| **7** | **Đạo Đồ Colourblind Sync** (`dao-do/`) | **PASS** | Duplicate `#cbToggleBtn` confirmed absent (`false`). `SiteShell.setCb("red_green")` synced `#daodoApp[data-colorblind="1"]` and `html[data-cb="red_green"]`; `SiteShell.setCb("none")` restored `data-colorblind="0"`. `0` errors. |

---

## 5. Visual Screenshot Inspection Notes ("Judge by the Screenshot")

All 22 PNGs in [`shots_after/`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/compendium-ux-audit-2026-12-12/shots_after) were visually inspected via `read_file`.

### Highlights (What Shines)
- **Mobile Characters (`mobile_characters_list.png`, `mobile_characters_filters.png`, `mobile_characters_detail_overview.png`, `mobile_characters_detail_build.png`, `mobile_characters_entity_sheet.png`, `mobile_characters_light_vi.png`):** Flagship-quality transformation. Full-screen dossier aura portrait stage, full-text phase switcher (`Prime | Alternate Prime | Old`), single-row 4-KPI strip, sticky 4-tab bar, localized `Male · Sect Master`, crisp blurred-backdrop Touch Entity Bottom Sheet (`Sinh Tử Đạo`), and warm high-contrast Light Parchment + Vietnamese localization (`Tu Tiên Chí`).
- **Mobile Navigation & Home (`mobile_home.png`, `mobile_nav_drawer.png`, `desktop_home.png`):** Clean 3-control mobile header, museum-grade slide-over drawer with `Display & Accessibility` preferences footer, all 6 World Stats + `"Explore the Compendium"` visible above the fold on mobile, zero stale counts or dev jargon.
- **Mobile Build Planner (`mobile_planner.png`):** Eliminated the 303-element horizontal blowout completely; sticky KPI ribbon (`DPS · EHP · QI/S · POWER · Stats & Sim ▾`) puts Build Editor Tabs at `Y = 178px`, wrapping 5-Realm grid, generous touch sliders/checkboxes.
- **Đạo Catalogue, Đạo Đồ, World History & Places (`mobile_dao.png`, `mobile_dao_do.png`, `mobile_history.png`, `mobile_places.png`, plus all desktop counterparts):** Đạo Catalogue brings the first full constellation card (`Ám Đạo`) into the initial viewport (`Y = 284px`, down from `835px`); Đạo Đồ collapses its 5-row toolbar to `88px` with auto-collapsed minimap; World History's single-row 3-column switcher + `[Paper|Relief] + Layers ▾` removes all map overlay collisions; Places unclips its 3 view tabs and removes duplicate sect pills.

### Minor Visual Blemishes Found (0 P0, 0 P1, 9 P2 Polish Items)

| Sev | Page & Screenshot | File & Element | Observation & Suggested Polish |
|---|---|---|---|
| **P2** | **Characters (Desktop)** — [`desktop_characters_detail.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/compendium-ux-audit-2026-12-12/shots_after/desktop_characters_detail.png) | `site/characters/index.html` `.char-card` trait pills | On the 5-column desktop grid (`~172px` cards), the 2 bottom trait pills hard-clip their trailing characters without ellipsis (`Wandere`, `Teache`, `Stewar`, `Mercha`, `Formation m`). Add `text-overflow: ellipsis` on `.card-trait-pill` (or show 1 trait pill + `+N` below `185px` card width). |
| **P2** | **Characters (Desktop)** — [`desktop_characters_detail.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/compendium-ux-audit-2026-12-12/shots_after/desktop_characters_detail.png) | `site/characters/index.html` `#pageSubbar` `.tabs-bar` | The final realm tab (`Historical 161`) clips to `Histc` right beside the `Grid | Table` toggle at `1440px`. Add a subtle right-edge fade mask or use concise label `History 161` / tighter tab gap so all 9 tabs fit without clipping at `1440px`. |
| **P2** | **Characters (Mobile)** — [`mobile_characters_list.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/compendium-ux-audit-2026-12-12/shots_after/mobile_characters_list.png), [`mobile_characters_light_vi.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/compendium-ux-audit-2026-12-12/shots_after/mobile_characters_light_vi.png) | `site/characters/index.html` `#searchInput`, `.char-card-name` | (a) Search placeholder clips mid-character at the right edge (`sect, ł` / `tông môi`); shorter mobile placeholder (`"Search characters..."` / `"Tìm nhân vật..."`) reads cleaner. (b) On card `#2`, 3-glyph Hanzi causes `"Thôi Khinh Hồng"` to ellipsize by 1 letter (`Thôi Khinh Hồ...`). |
| **P2** | **Characters Dossier (Mobile)** — [`mobile_characters_detail_overview.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/compendium-ux-audit-2026-12-12/shots_after/mobile_characters_detail_overview.png), [`mobile_characters_detail_build.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/compendium-ux-audit-2026-12-12/shots_after/mobile_characters_detail_build.png) | `site/characters/index.html` `.dossier-hero-actions`, `.tech-head a` | (a) `Share Link` appears both as `🔗` in `.dossier-mobile-bar` and as a text button next to `Open in Build Planner ↗` (mild mobile redundancy). (b) On `Main: Emerald Haze True Canon (Thúy Vi Chân Kinh) ↗`, the trailing `↗` wraps alone onto a new line — bind with `&nbsp;↗`. |
| **P2** | **Places (Mobile)** — [`mobile_places.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/compendium-ux-audit-2026-12-12/shots_after/mobile_places.png) | `site/places/index.html` `.place-card-foot` | Inside the 2-column mobile Place cards (`~172px` wide), the 4-metric footer (`Qi 1.28 · Dng 1 · 👤 12 · 📜 1`) wraps awkwardly across 2 lines, detaching the `1` from `📜`. Group each metric pair with `white-space: nowrap` (2×2 flex wrap) for crisp alignment. |
| **P2** | **Build Planner (Desktop)** — [`desktop_planner.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/compendium-ux-audit-2026-12-12/shots_after/desktop_planner.png) | `site/planner/index.html` `.pob-tabs`, `.root-han` | (a) At `1440px`, the 5th center tab (`Đạo Đồ & Đạo Way`) clips at the right edge to `Đạo Đồ & Đạ`. Slightly tighter tab padding or concise labels (`Overview`, `Arts`, `Gear & Sets`, `Công Pháp`, `Đạo Đồ`) lets all 5 fit unclipped. (b) In the Spiritual Root grid, `"混沌"` wraps vertically (`混` over `沌`); add `white-space: nowrap` on `.root-han`. |
| **P2** | **Codex & Đạo Catalogue (Desktop)** — [`desktop_codex.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/compendium-ux-audit-2026-12-12/shots_after/desktop_codex.png), [`desktop_dao.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/compendium-ux-audit-2026-12-12/shots_after/desktop_dao.png) | `site/codex/index.html` `#codexTabs`; `site/dao/index.html` `.el-pills` | A visible native horizontal scrollbar track sits underneath the category/element pill strips on desktop Windows Chrome (`~10px` height). Applying `scrollbar-width: thin` or subtle fade styling would slim the desktop subbars cleanly. |
| **P2** | **Đạo Catalogue & Đạo Đồ (Mobile)** — [`mobile_dao.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/compendium-ux-audit-2026-12-12/shots_after/mobile_dao.png), [`mobile_dao_do.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/compendium-ux-audit-2026-12-12/shots_after/mobile_dao_do.png) | `site/dao/index.html` `#daoSearch`; `site/dao-do/index.html` `#ddSearch` | Search placeholders clip mid-word at `390px` (`gloss, face`, `stats, keys`). Slightly shorter mobile placeholder strings improve polish. |
| **P2** | **Đạo Đồ (Desktop)** — [`desktop_dao_do.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/compendium-ux-audit-2026-12-12/shots_after/desktop_dao_do.png) | `site/dao-do/index.html` `.dd-planner` `REALM BUDGET` `<select>` | `"Core Formation (216 pts)"` clips to `"Core Formation (216 p"` inside the narrow 2-column selector row. Stacking the two selects or abbreviating `(216)` avoids truncation. |

---

## 6. Captured Artifact Index (`shots_after/` — 22 PNGs)

- **Desktop (`1440×900`):** `desktop_home.png`, `desktop_characters_detail.png`, `desktop_codex.png`, `desktop_places.png`, `desktop_dao.png`, `desktop_dao_do.png`, `desktop_history.png`, `desktop_planner.png`
- **Mobile (`390×844` touch, 2× DPR):** `mobile_home.png`, `mobile_nav_drawer.png`, `mobile_characters_list.png`, `mobile_characters_filters.png`, `mobile_characters_detail_overview.png`, `mobile_characters_detail_build.png`, `mobile_characters_entity_sheet.png`, `mobile_characters_light_vi.png`, `mobile_codex.png`, `mobile_places.png`, `mobile_dao.png`, `mobile_dao_do.png`, `mobile_history.png`, `mobile_planner.png`
