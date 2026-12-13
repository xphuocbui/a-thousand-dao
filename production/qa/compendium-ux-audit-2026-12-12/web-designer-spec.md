# *A Thousand Dao* Compendium (`site/`) — UI/UX Upgrade & Mobile-Friendly Redesign Blueprint

**Author:** Senior Web UI/UX Designer (Editorial Web UX + Studio Art Direction)  
**Audit Date:** 2026-12-12  
**Audit Scope:** All 8 Compendium pages (`index.html`, `characters`, `places`, `codex`, `dao`, `dao-do`, `history`, `planner`) + shared shell (`theme.css`, `shell.js`, `entity_tooltip.js`)  
**Empirical Evidence:** 19 real headless-Chrome Playwright captures at `1440×900` (Desktop) and `390×844` (Mobile Touch, 2× DPR), plus automated DOM layout/overflow/tap-target/font-size telemetry at `1440×900`, `390×844`, and `360×800`.  
**Screenshot Archive:** `production/qa/compendium-ux-audit-2026-12-12/shots/`

---

## Executive Summary

The *A Thousand Dao* Compendium has a **strong editorial foundation on desktop**: its *Carved Hardwood & Burnished Brass* palette (`#15110e` → `#221b16` → `#d9a85a`), bundled Vietnamese-complete `SiteLiterata` + `SiteNotoCJK` fonts, custom constellation SVGs, hand-painted place art, and zero console/image errors already feel authored and distinctive.

However, real browser captures at `390×844` and `360×800` exposed **three P0 mobile regressions that break core usability today**, alongside **high-impact desktop polish opportunities** (especially on the flagship Characters page):

1. **P0-1 — Global Mobile Nav Clips Off Navigation (`+160px` to `+190px` overflow on all 8 pages):** `.site-brand` (`250px`) plus 5 unshrinking right-hand control groups push Theme (`☀`), Colourblind (`CB`), Shortcuts (`?`), and the **Mobile Menu button (`☰`) completely off the right edge of the screen**. Mobile users currently have **no top-bar way to navigate between pages**.
2. **P0-2 — `animation: siteFadeIn ... both` Breaks Fixed Mobile Dossiers (`theme.css:282-286`):** Keeping `transform: translateY(0)` active via `animation-fill-mode: both` turns `.workspace` into a `position: fixed` containing block and stacking context below `.page-subbar` (`z-index: 30`) and `.site-nav` (`z-index: 60`). On `mobile_characters_detail.png`, `#dossierPane` expands to `9,358px` height and renders **buried behind the `631px` sticky header**, hiding the Close button, portrait, and character identity. This affects **Characters, Codex, and Places**.
3. **P0-3 — Sticky Filter Walls & Grid Blowouts Crush Mobile Viewports:**
   - **Characters** has a `577px` sticky `.page-subbar` (`68%` of viewport at `390×844`, `72%` at `360×800`), leaving only `128px` of roster cards visible on initial load.
   - **Codex** has a `369px` sticky `.page-subbar` (`44%–46%` of viewport).
   - **Build Planner** overflows horizontally to `762px` (`+372px` at `390px`, `+402px` at `360px`, **303–306 overflowing elements**) because `grid-template-columns: 1fr` (instead of `minmax(0, 1fr)`) expands to fit the non-wrapping 5-button Realm `.segmented` strip.
   - **World History** overflows `+138px / +168px` in `.scrubber-play-group` and stacks 3 rows of floating map toolbars over the map.

This blueprint resolves every P0/P1 issue cleanly while elevating the **Characters page** into a tactile, modern mobile-and-desktop showcase.

---

## 1. Visual & Aesthetic Diagnosis (Real Screenshot Findings)

### 1.1 What Works Well (Preserve & Amplify)
- **Material & Color Identity (`desktop_home.png`, `desktop_dao.png`, `desktop_places.png`):** The warm dark rosewood/hardwood hierarchy (`--bg` `#15110e`, `--bg-elev` `#1d1713`, `--card` `#221b16`), subtle top-edge sheen (`--card-sheen`), burnished brass rules (`--brass` `#d9a85a`), and Okabe-Ito colourblind palette (`[data-cb="red_green"]`) align closely with the studio's xianxia visual identity.
- **Editorial Art Presentation:** Hand-painted 2:3 character portraits (`desktop_characters_list.png`), 16:9 place paintings (`desktop_places.png`), constellation previews (`desktop_dao.png`), and the 8,066-node Đạo Đồ starfield (`desktop_dao_do.png`) carry the site's prestige.
- **Technical Health:** `0` console errors, `0` page errors, and `0` broken visible images across all 8 pages at `1440×900`, `390×844`, and `360×800`.

### 1.2 What Feels Dated, Cluttered, or Broken (Screenshot-Backed)

| Issue | Visual Evidence | Root CSS / HTML Cause | UX Impact |
|---|---|---|---|
| **Mobile Top Nav Clips Off `☰` Menu & Utilities** | `mobile_home.png`, `mobile_characters_list.png`, `mobile_codex.png`, `mobile_places.png`, `mobile_dao.png`, `mobile_dao_do.png`, `mobile_history.png`, `mobile_planner.png` | `theme.css:355-377, 478-483` — `.site-brand` (`250px`, `white-space: nowrap; flex-shrink: 0`) + `.site-nav-controls` (`~280px`, `flex-shrink: 0`) total `550px` inside a `360–390px` viewport. `html { overflow-x: clip }` hides the scrollbar, silently amputating `#siteThemeBtn`, `#siteCbBtn`, `#siteHelpBtn`, and `#siteMenuBtn` (`+160px` at 390px, `+190px` at 360px). | **Critical:** Mobile users cannot open the navigation drawer or switch themes. |
| **Mobile Dossier Buried Under Sticky Header** | `mobile_characters_detail.png`, `mobile_characters_detail_mid.png` | `theme.css:282-286` — `.workspace { animation: siteFadeIn 0.34s ... both; }` leaves `transform: translateY(0)` permanently applied. In CSS, any `transform !== none` makes `.workspace` the containing block for `position: fixed` children (`#dossierPane`, `#dossierBackdrop`), sizing the pane to `.workspace`'s `9,358px` height and trapping its `z-index: 70` underneath `.page-subbar` (`z-index: 30`) and `.site-nav` (`z-index: 60`). | **Critical:** Clicking any character, codex entry, or place on mobile opens an unusable buried pane with no reachable Close button. |
| **Sticky Subbar Bloat (Mobile & Desktop)** | `mobile_characters_list.png` (`577px`), `mobile_codex.png` (`369px`), `desktop_characters_list.png` (`190px`) | `theme.css:851-858` + `characters/index.html:2406-2440` — Title, stats string, view toggle, realm tabs, search input, 6 `<select>` dropdowns, 3 flag pills, and Reset all live inside a single `position: sticky` container. | **Critical:** `631px` (`75%` of screen) is permanently frozen on mobile Characters; `244px` (`27%`) on 1440px desktop. |
| **Badge Fatigue & Clipped Card Overlays** | `desktop_characters_list.png`, `desktop_characters_detail.png` | `characters/index.html:1938-1949, 4693-4696` — `.card-overlay-bot` places `Deity Transformation · Late` (`white-space: nowrap`) beside `Tier A` inside a `174px` card, clipping `"Tier A"` to `"Tie"`. Dossier hero stacks up to 6 competing colored pills + 3 action buttons (`Copy JSON` exposed to public players!). | Cluttered first impression; visually noisy cards; developer debug UI leaks into public view. |
| **Raw Internal Slugs & Micro-Typography** | `desktop_characters_detail.png` (`M · tong_chu`, `9px` `"Altern..."`), `audit_metrics.json` | `characters/index.html:5094` renders raw `c.rank_title` (`tong_chu`) unlocalized. Portrait thumb tag uses `font-size: 9px` (`2198`); heroine/paired badges use `9.5px` (`117`); traits & pills use `10px`–`10.5px`. | Hurts polish and fails minimum legible text standards (`12px` body, `11px` floor for labels). |
| **Sub-44px Tap Targets Across Mobile** | `audit_metrics.json` (`33/33` Characters, `30/30` Codex, `31/31` Đạo, `61/61` History, `128/133` Planner) | `theme.css:2355-2372` only bumps mobile controls to `36px` (`30px` for `.btn-xs`), and subpage controls (`.el-filter-pill` `25px`, `.dd-land-pill` `24px`, `.sect-pill` `21px`, `.segmented button` `29px`, checkboxes `13px`) ignore touch sizing entirely. | High fat-finger error rate on touchscreens. |
| **Hover-Only Tooltips Dead on Touch** | `entity_tooltip.js:2468, 2496` | `onPointerOver` / `onPointerMove` explicitly return early when `ev.pointerType === "touch"`, with no tap-to-inspect fallback. | Rich tooltip data (arts, traits, relics, effects, Đạo ways) is completely inaccessible on phones/tablets. |
| **Planner Grid Blowout & Hidden Right Rail** | `mobile_planner.png`, `audit_metrics.json` (`bodyW=762px`, `303–306` overflow nodes) | `planner/index.html` `@media (max-width: 900px) { .pob-shell { grid-template-columns: 1fr; } }` lets the 5-button Realm `.segmented` bar widen the entire column to `730px`; `.pob-right` (`Active Build Manifest`) is `display: none` under `1280px`; `.pob-left` stacks `~1,200px` of readouts above the build editor tabs. | Unusable horizontal clipping on mobile; editor buried far below fold; Manifest unreachable. |
| **Places / History / Đạo Mobile Chrome Collisions** | `mobile_places.png`, `mobile_history.png`, `mobile_dao.png`, `mobile_dao_do.png` | Places `.view-switcher` clips `"Interactive Map"`; History `.atlas-toolbar` clips `"Sect Seats"` & `"Events"` and `.scrubber-play-group` overflows `+138px`; Đạo hero+KPI+subbar pushes first card to `Y=835px` (off-screen); Đạo Đồ toolbar wraps to 5 rows (`208px`) with dangling divider. | Poor above-the-fold framing and clipped controls across all secondary archives. |

---

## 2. Site-Wide UI/UX Upgrades (`theme.css`, `shell.js`, `entity_tooltip.js`, `index.html`)

### 2.1 Unified Navigation & Mobile Shell (`theme.css` + `shell.js`)

**Desktop (`> 1080px`) Refinements:**
- Keep the single-row `54px` `.site-nav` with the 8 section links, Search trigger, and EN/VI toggle.
- Replace raw `"CB"` text button with a clear accessible icon+tooltip toggle (or move `CB` and `?` into a compact `⚙` **Display & Shortcuts** popover on medium viewports `1080px–1260px` so the nav never crowds).
- Standardize brand title copy: `"A Thousand Dao"` / `"Cultivation Compendium"` with concise desktop labels so links breathe comfortably.

**Mobile & Tablet (`≤ 1080px`, especially `≤ 600px`) Redesign:**
- **Guarantee `0px` horizontal overflow down to `320px` width.**
- **Top Bar Budget (`54px` height, `padding: 0 10px`, `gap: 6px`):**
  - Left: **Hamburger Menu button (`☰`, `44×44px`)** OR place `☰` consistently on the right — **Recommendation:** Place `☰` (`44×44px`) on the **right edge** (matches existing right-hand control rhythm and right-thumb reach per Fitts's Law) while keeping `.site-brand` flexible (`min-width: 0; flex: 1 1 auto; overflow: hidden;`) with a compact mobile brand label (`"Compendium"` / `"Tu Tiên Chí"` at `≤ 440px`, full title above `440px`).
  - Right controls visible on mobile (`≤ 600px`): **ONLY 3 crisp `44×44px` controls** (`max total width ~148px`):
    1. **Search (`🔍`, `44×44px`)** — opens the full-screen/top-anchored Quick Search modal.
    2. **Language Toggle (`EN / VI`, single compact `44×38px` pill showing the active language `EN` or `VI` that toggles on tap — or two `36px` segments on `≥ 400px`)**. *Using a single `EN ⇄ VI` toggle pill on `≤ 480px` saves `34px` and guarantees a `44×40px` tap target!*
    3. **Menu Drawer (`☰`, `44×44px`)** — always pinned to the right edge, never pushed off-screen.
- **Elevated Slide-Over Mobile Drawer (`.site-drawer`):**
  - Slides in smoothly from the right (or left) with `transform` transition (`0.22s ease-out`), `width: min(320px, 88vw)`, `z-index: 120`, and `body.drawer-open { overflow: hidden; }` scroll lock.
  - Contains:
    1. **Header:** Seal + Full Title + `44×44px` Close (`×`) button.
    2. **Primary Navigation:** All 8 Compendium sections with `48px` row height, Hán-Việt seal glyph, active brass left accent bar, and clear active state.
    3. **Display & Accessibility Footer (replaces the cramped header icons!):** Full-width, clearly labeled `44px` toggle rows:
       - **Theme:** `Dark Hardwood` / `Light Parchment` (`☀` / `☾`)
       - **Language:** `English (EN)` / `Tiếng Việt (VI)`
       - **Colourblind Palette:** `Red-Green Safe (Okabe-Ito)` toggle switch (`aria-pressed`)
       - **Keyboard Shortcuts:** only shown on pointer/desktop devices (`@media (hover: hover)`) — hides irrelevant keyboard-shortcut chrome on phones!

### 2.2 Critical CSS Architecture Fix: Stacking Context & Motion (`theme.css`)
- **Fix P0-2 immediately:** Remove `transform` from `siteFadeIn` on layout containers (`.page-container`, `.workspace`) — use opacity-only entrance (`@keyframes siteFadeInOpacity { from { opacity: 0; } to { opacity: 1; } }`) OR apply `transform` only to non-containing-block leaf elements (`.hero-inner`) with `animation-fill-mode: backwards` (NOT `both`, so no residual `transform: translateY(0)` persists after `0.34s`!).
- **Z-Index Scale Contract (Documented & Enforced in `theme.css`):**
  - Sticky subbars / toolbars: `z-index: 30`
  - Top `.site-nav`: `z-index: 60`
  - Floating scroll-to-top FAB: `z-index: 55`
  - Mobile Filter Sheets & Dossier Backdrop/Pane: `z-index: 85` (backdrop) / `z-index: 90` (pane/sheet) — cleanly ABOVE `.site-nav` so mobile dossiers are true full-screen reading experiences!
  - Mobile Nav Drawer: `z-index: 100` / `105`
  - Modals (Search, Shortcuts, Roundtable): `z-index: 115`
  - Entity Tooltip / Touch Bottom Sheet: `z-index: 130` (backdrop `128`)
  - Portrait / Art Lightbox & Toast: `z-index: 140` / `150`

### 2.3 Visual Polish, Typography Floor & Shared Mobile Filter Pattern (`theme.css`)
- **Typography Scale Floor:**
  - Body text: `14px` (mobile & desktop), reading prose (`lore-block`, `event-text`): `14px` with `line-height: 1.6`.
  - Controls & inputs: `13.5px` desktop, **`16px` on `<input>` / `<select>` under `@media (max-width: 768px)`** (prevents iOS Safari auto-zoom on focus!).
  - Badges & micro-labels: **minimum `11px`** everywhere (`11.5px` preferred); retire all `9px`, `9.5px`, and `10px` badges.
- **Tap Target Contract (`@media (pointer: coarse), (max-width: 768px)`):**
  - Every primary interactive control (`.btn`, `.tab-btn`, `.filter-pill`, `.subtab-btn`, `.site-nav` controls, pagination buttons, close buttons, dropdowns) gets `min-height: 44px`.
  - Compact inline chips (`.art-chip`, `.jump-link`, `.cross-link`, `.dossier-trait-chip`) get `min-height: 36px; padding: 6px 10px;` with `gap: 8px` so adjacent chips are never mis-tapped.
- **Shared Reusable Mobile Filter Sheet Component (in `theme.css`):**
  - Define `.filter-sheet-backdrop`, `.filter-sheet` (bottom sheet on `≤ 768px` with rounded top corners `16px 16px 0 0`, drag handle bar, sticky header with `"Filters"` + `"Reset"`, scrollable body, and sticky footer `"Show N Results"` primary brass button), `.filter-trigger-btn` (with live count badge `.filter-count-dot`), and `.active-chips-bar` (horizontal chip strip showing active filters with `×` dismiss buttons).
  - Reuse this exact component across **Characters, Codex, Places, Đạo Catalogue, and Đạo Đồ** for rock-solid visual & interaction consistency.
- **Global Search Modal (`shell.js` + `theme.css`) Mobile Polish:**
  - On `≤ 600px`, dock `.site-search-modal` at `padding: 0` with `.site-search-dialog` taking `height: 100dvh; max-height: 100dvh; border-radius: 0;` so the mobile virtual keyboard never squashes results into a 120px slit; swap `"Esc"` label on the close button for `"✕"` / `"Close"` (`44×44px`); hide keyboard-only footer hint (`↑↓ Navigate · Enter Open`) on touch devices.

### 2.4 Touch-Friendly Entity Tooltips (`entity_tooltip.js` + `theme.css`)
Currently `entity_tooltip.js:2468` skips `pointerType === "touch"` completely, making rich entity previews invisible on phones and tablets.

**Recommended Dual-Mode Architecture:**
1. **Fine Pointer (`mouse` / `pen` — unchanged speed & fidelity):** Keep the instant `110ms` hover floating `.entity-tooltip` and keyboard `focusin` anchored popover.
2. **Coarse / Touch Pointer (`ev.pointerType === "touch"` or `matchMedia("(hover: none)")`):**
   - Intercept `click` on `[data-entity-type][data-entity-id]` (when `EntityTooltip.canResolve(type, id)` is true and element does NOT carry `data-entity-direct="1"`):
     - **Prevent blind navigation on first tap** and open a **Touch Entity Bottom Sheet** (`#siteEntitySheet`, `.entity-sheet` + `.entity-sheet-backdrop`, `z-index: 130`):
       - **Layout:** Fixed bottom sheet (`left: 0; right: 0; bottom: 0; max-height: 68dvh; border-radius: 16px 16px 0 0; overflow-y: auto;`), top brass hairline accent + subtle drag handle pill + `44×44px` close button (`×`).
       - **Content:** Renders the exact rich `EntityTooltip.renderHtml(type, id, { sub, showFooter: false })` body with touch-comfortable padding (`16px 18px`) and larger typography (`13px–15px`).
       - **Action Footer (Sticky Bottom):** If `url(type, id)` is non-empty (or element has `href` / `data-jump`), render a full-width `44px` brass CTA button: **"Open Full Entry in Codex / Characters / Places ↗"** (or **"Jump to Character →"** for in-page `data-jump` ties) + secondary **"Close"** button!
       - **Dismissal:** Tap backdrop, tap `×`, press `Esc`, or swipe down (`deltaY > 64px` at `scrollTop === 0`). Never blocks page scrolling when closed, and locks background scroll cleanly while open.
   - **Rule for Navigation Cards vs. Inline References:** Roster cards, nav links, and primary buttons do NOT carry `data-entity-type` (so they navigate/open immediately in 1 tap). Only inline reference chips (traits, arts, relics, sets, Đạo ways, effects, cross-links) trigger the preview sheet first — giving touch users the *exact* hover-inspect superpower desktop users enjoy!

### 2.5 Home Page (`site/index.html`) Polish
- **Mobile Hero Compression (`≤ 600px`):** Reduce `.hero` padding (`24px 14px 32px`), tighten `.hero-sub` (`14px`, `margin-bottom: 18px`), hide the redundant `"Ctrl+K"` button inside `.hero-search-bar` on touchscreens (replace with a clean `"Search"` icon/clear button).
- **Quick-Jump Pills (`mobile_home.png`):** Currently 9 pills wrap into **5 rows** (`~220px` tall!), pushing `.world-stats` near the bottom edge (`firstContentTop=670px` at 390px, `717px` at 360px). On `≤ 600px`, convert `.hero-pills` into a **single horizontally scrollable pill rail** (`flex-wrap: nowrap; overflow-x: auto; justify-content: flex-start;`) with a subtle right-edge fade mask — reclaiming `~160px` so the 6 World Stats cards sit cleanly above the fold!
- **Footer Tap Targets:** Give `.pf-links a` `padding: 8px 4px; min-height: 40px; display: inline-flex; align-items: center;` so mobile footer links pass touch target checks (currently `19px` tall).

---

## 3. Deep-Dive Redesign: Characters Page (`site/characters/index.html`) — Star Piece

The Characters archive (`2,038` cast & spirit beasts, `2,038` portraits, `395` multi-portrait characters, rich builds, traits, ties, and chronicles) is the emotional centerpiece of the Compendium. Today it suffers from the worst mobile subbar bloat (`577px`), the buried fixed dossier bug, clipped card badges on desktop, and a long pre-tab wall inside the dossier.

### 3.1 Diagnosis Summary (Characters-Specific)
1. **Filter Bar Bloat:** `10` filter/sort controls + `3` flag pills + `Reset` wrap into 2 rows (`190px`) on `1440px` desktop and **9 stacked rows (`577px`, `68%–72%` of viewport)** on mobile — all pinned `position: sticky`!
2. **Card Overlay Collision:** On `desktop_characters_list.png`, `"Deity Transformation · Late"` + `"Tier A"` collide inside `.card-overlay-bot` (`174px` card), clipping `"Tier A"` to `"Tie"`. On cards with `Heroine` + `Paired` + 3 trait pills + `+9`, the bottom of the card feels busy and fragmented.
3. **Dossier Above-the-Tab Wall:** Before the user even reaches the `Build` / `Traits & Lore` / `Ties & History` tabs, `renderDossier()` renders: (a) Portrait + Title + 5–6 badges + 3 buttons (`Copy JSON` exposed!), (b) 4-box Stat Strip, (c) 6–9 row Metadata Grid (with raw `tong_chu` slug!), (d) 12-chip Traits Strip (duplicated again inside the `Traits & Lore` tab!), (e) Spiritual Root progress bars, AND (f) 6 Innate Attribute progress bars. On `mobile_characters_detail.png`, this creates a multi-screen scroll wall before reaching tabs.
4. **Multi-Portrait Switcher Friction:** Thumbnail tags (`Prime`, `Altern...`, `Old`) sit at `9px` font size and truncate `"Alternate"` mid-word.
5. **No Next/Prev Character Navigation in Mobile Dossier:** Inspecting 5 characters on mobile requires opening, closing, scrolling, and tapping 10 times.

### 3.2 Redesigned Characters Roster / Directory View

#### Mobile Roster (`≤ 768px`)
- **Scrollable Page Masthead (Non-Sticky):** Title `"Cast & Spirit Beasts"` + concise single-line summary (`"2,038 Cultivators & Beasts"`) scroll naturally out of view — stop gluing the page header and 7-segment metadata string (`v8584e066640e215c` commit hash!) to the viewport! (Move build hash to footer or `?dev=1`.)
- **Compact Sticky Utility Bar (`position: sticky; top: var(--nav-height); z-index: 30; ~96px` total, down from `577px` — an `83%` reduction!):**
  - **Row 1 (`50px`):**
    - Search input (`flex: 1`, `40px` tall, `16px` font size, clear `×` button)
    - **Filters Trigger Pill** (`⚙ Filters` + brass count badge e.g. `2` when active, `40px` tall)
    - **View Switcher Icon Button** (toggles Grid `⊞` / Compact List `☰`, `40×40px`)
  - **Row 2 (`44px`):**
    - Horizontally scrollable **Realm & Category Pill Strip** (`All`, `Living`, `Deity`, `Nascent`, `Core`, `Foundation`, `Qi`, `Beasts`, `Dead`) with `36px` tall pills (using concise realm labels on narrow screens: `"Deity 3"`, `"Nascent 40"`, `"Core 198"`, `"Foundation 656"`, `"Qi 936"` so 3–4 pills fit cleanly on screen at once!).
  - **Conditional Row 3 (only when filters active):** Dismissible **Active Filter Chips** (`Sect: Thúy Vi Tông ×`, `✦ Heroine ×`, `Sort: Power`, `Clear All`).
- **Slide-Up Filter Bottom Sheet (`.char-filter-sheet`):**
  - Opens from the `⚙ Filters` pill (`z-index: 95`, `max-height: 82dvh`).
  - Cleanly grouped sections with full-width `44px` controls:
    1. **Sort & View:** Sort dropdown (`Rank`, `Realm & Stage`, `Power`, `Elo`, `Name`, `Age`, `Ties`, `Events`) + Page Size (`24 / 48 / 100`).
    2. **Quick Toggles (Segmented Pill Chips):** `✦ Heroine (22)`, `♥ Romanceable (1,795)`, `▣ Multi-Portrait (395)`.
    3. **Attributes:** `Sect`, `Root Element`, `Archetype`, `Tier`, `Trait`.
    4. *(Only when `?dev=1`)* **Developer QA Filters:** `Build Tier`, `Content Lv`, `Build Depth`, `Stature`, `Panel v2 Grade`, `Depth Matrix` toggle.
  - Sticky Footer: `"Reset"` ghost button + full-width brass **"Show 1,833 Characters"** CTA.
- **Mobile Roster Cards (2-Column Portrait Grid, `minmax(158px, 1fr)`, `gap: 10px`):**
  - **Portrait Frame (`aspect-ratio: 2 / 3`):**
    - Top-left: crisp Rank pill (`#8` — gold for Top 10).
    - Top-right: Power pill (`125K`) + subtle `▣ 3` gallery icon pill underneath only if multi-portrait.
    - Bottom gradient scrim: **ONLY the Realm · Stage badge** (`Nascent Soul · Late` — or concise `Deity · Late` on `< 400px` so it NEVER wraps or clips!). Move Tier (`Tier A`) out of the portrait overlay entirely (Tier A is already signaled by rank/dossier; or show a tiny `A` seal only inside the table/dossier).
  - **Card Footer (`padding: 8px 9px 9px`):**
    - Line 1: **Name** (serif bold `13.5px`, 1 line ellipsis) + Hanzi (`11.5px` muted — hidden if name needs space on `< 370px`).
    - Line 2: **Sect / Owner** (`12px` muted, 1 line ellipsis).
    - Line 3 (Calm Metadata — **max 1 compact row, no badge stack!**): Show `✦ Heroine` if heroine, otherwise at most **2 clean trait pills** (`11px`) + `+N` counter (on mobile `< 480px`, hide trait pills on grid cards altogether OR cap at 1 signature calling/talent pill so cards stay airy, scannable, and uniform height!).
  - **Mobile "Table" / Compact List Mode:** Instead of forcing a 12-column desktop leaderboard table onto a `390px` screen, when the user toggles Table/List view on `≤ 640px`, render a sleek **Compact Leaderboard List** (Portrait `40×54` | Name + Sect + Realm badge | Right-aligned `#Rank` + `Power`), while keeping the full sortable 12-column table on `> 640px` (with sticky Rank+Name column for horizontal scroll on tablets).

#### Desktop Roster (`> 960px`) Upgrade
- **Slim 2-Row Sticky Subbar (`~104px`, down from `190px` — saves `86px` vertical space!):**
  - **Row 1:** Title + compact count (`2,038`) on the left, horizontally clean Realm Tabs in the middle/below, and `Grid | Table` toggle on the right.
  - **Row 2:** Search box (`flex: 1`, `max-width: 320px`) + the **4 highest-frequency dropdowns** (`Sect`, `Element`, `Archetype`, `Sort`) + **`Filters (N)` Popover Button** (houses `Tier`, `Trait`, `Page Size`, `Heroine`, `Romanceable`, `Multi-Portrait`, plus `?dev=1` controls) + `Reset` (shown only when any filter is active!).
- **Calmer Portrait Grid (`minmax(168px, 1fr)`):**
  - Fix the `"Deity Transformation · Late" + "Tier A"` clipping bug immediately by keeping only the Realm badge on `.card-overlay-bot` (full width, no collision) and placing a refined `20px` brass/crimson Tier monogram or moving Tier to the card's subtitle/dossier.
  - Balanced Master-Detail Split: Roster grid (`flex: 1`) + Dossier pane (`width: clamp(430px, 34vw, 500px)`), sticky cleanly below the slimmer `54 + 104 = 158px` header.

### 3.3 Redesigned Character Sheet / Dossier View (Mobile Full-Screen Sheet + Desktop Upgrade)

#### Layout Structure (Works Harmoniously on Both Mobile & Desktop)
1. **Mobile Full-Screen Dossier Container (`≤ 960px`):**
   - `position: fixed; inset: 0; z-index: 90; width: 100%; height: 100dvh; overflow-y: auto; -webkit-overflow-scrolling: touch;` (unlocked from `.workspace` once `siteFadeIn` `transform` is removed!).
   - Locks `document.body` scroll while open; supports browser Back button (`history.pushState` hash or `popstate` closes dossier cleanly!).
2. **Sticky Dossier Top Bar (Mobile `52px`, Desktop optional compact stepper):**
   - Left: **`← Roster`** (`44px` tall tap target, returns to exact scroll position in roster).
   - Center: Character Name (fades in gently once the hero title scrolls past the top bar!).
   - Right: **`‹` / `›` Prev/Next Character buttons** (`40×40px` — steps through the currently filtered `FILTERED` array!) + **`🔗` Share Link** icon button (`40×40px`).
3. **Hero Showcase Card (Elevated Presentation):**
   - **Desktop (`> 960px`):** Side-by-side layout with larger `152px` (`2:3`) framed portrait + subtle brass inner ring on left, identity & actions on right.
   - **Mobile (`≤ 960px`):** Editorial **Hero Portrait Stage**:
     - Soft radial blurred portrait aura backdrop (`filter: blur(24px) opacity(0.28)` inside overflow-hidden hero band) framing a centered **`188px × 282px` (`2:3`, `max-height: 40dvh`)** sharp portrait with subtle brass frame and tap-to-zoom icon (`⤢`) in bottom-right corner.
     - **Clean Portrait Phase Switcher (for multi-portrait characters like Ngu Lam Sơn `p0`/`p1`/`p2`):** Below the portrait (both mobile & desktop), render crisp **full-text segmented phase pills** (`Prime` · `Alternate` · `Old` — `12px`, `min-height: 34px`, never truncated `"Altern..."` at `9px`!) alongside mini circular/2:3 thumbnails if desired, plus swipe-left/right gesture support on the portrait box!
   - **Identity Header:**
     - **Name (`22px` serif bold)** + **Hanzi (`16px` brass)**
     - Italicized **Epithet / Gloss** (`13px` muted)
     - **Disciplined Badge Row (Max 3–4 calm pills):**
       - Realm & Stage (`Nascent Soul · Late`)
       - Tier (`Tier A`) — only if authored Tier A/B/C or Beast
       - Special Status: `✦ Heroine` (if heroine) + `♥ Romanceable` / `Paired` / `Historical` (drop redundant `"Living Cast"` pill when a living Realm badge is shown; drop redundant `"▣ 3 Portraits"` pill since the phase switcher already shows `1 / 3`!).
     - **Clean Action Row:**
       - Primary Brass CTA: **`Open in Build Planner ↗`** (`min-height: 40px`, full-width on mobile or flex-grow).
       - Secondary Icon/Compact Button: **`Share Link`** (`min-height: 40px`).
       - **Move `Copy JSON` out of public view:** Render `Copy JSON` ONLY when `?dev=1` is active (or inside a subtle `⋯` overflow menu).
4. **Compact 4-Stat KPI Strip (Always Visible Above Tabs):**
   - 4-column compact bar (on mobile too — `grid-template-columns: repeat(4, 1fr)` with concise `11px` labels `RANK`, `SUB`, `POWER`, `ELO` and `15px` mono values fits cleanly in a single `56px` row instead of a bulky 2×2 grid!).
5. **Sticky 4-Tab Segmented Navigation Bar (`position: sticky; top: 52px` on mobile, `top: 0` inside scrolling desktop `.dossier-pane`):**
   - Replaces the current buried subtabs AND eliminates the 1,000px pre-tab wall!
   - **Tab 1 — `Overview` (`Tổng Quan`):**
     - **Identity & Affiliation Card:** Clean key-value grid (1-col stacked on `≤ 400px`, 2-col on `> 400px`) with localized Rank Title map (`tong_chu` → `Sect Master (Tông Chủ)`, `truong_lao` → `Elder (Trưởng Lão)`, `de_tu` → `Disciple`, etc. — **never render raw snake_case slugs!**), Sect link, Location, Birthplace, Đạo Lữ Status, Master/Owner/Bonded Beasts.
     - **Spiritual Root (`Linh Căn`)** progress bars (single-column on `≤ 420px`, 2-col above) with touch-sheet root tooltips.
     - **Innate Attributes (`Thiên Phú`)** progress bars (2-col compact bars with color tier coding).
     - **Key Traits Snapshot:** Compact wrap of trait pills (`min-height: 32px`, `11.5px`) with a `"View all 12 traits →"` link that switches to Tab 3 (eliminates full-card duplication while keeping instant scanability!).
   - **Tab 2 — `Build` (`Công Pháp`):**
     - Archetype + Canonical / Unlocked Đạo Ways + Facet + Craft Skills + Build Note.
     - **Cultivation Techniques & Combat Arts:** Each technique as a structured card with tier/layer badge and touch-friendly Combat Art chips (`min-height: 36px`, opening the `EntityTooltip` bottom sheet on mobile!).
     - **Equipped Gear & Active Sets:** Active set bonus banners + clean responsive item rows (stack item name over grade pill on `< 380px` so long artifact names never crush the grade badge!).
     - **Đạo Đồ Target Path:** Start sector + target node jump chips.
     - *(When `?dev=1`)* v3.1 Synergy-First Craft Breakdown.
   - **Tab 3 — `Traits & Lore` (`Tiểu Sử`):**
     - **Narrative & Lore FIRST** (Role, Appearance, Wants, Bond, Backstory, spoiler-gated Secret toggle at `44px` height) — readers clicking Lore want the character's story immediately without scrolling past 12 trait rows first!
     - **Full Categorized Traits Breakdown** below Narrative (grouped by Calling, Fate-Given, Talent, Personality, etc., with 24×24 icons, localized meanings, effect tags, filter button, and `36×36px` Codex jump button).
   - **Tab 4 — `Ties & History` (`Quan Hệ`):**
     - **Ties (`Quan Hệ`):** Touch-friendly rows (`min-height: 44px`) showing partner name (`→` jumps straight into their dossier and pushes onto a mini breadcrumb/history stack!), relationship kind badge (localized, not raw `dao_lu` / `su_do`!), and visual strength pips/bar.
     - **Chronicle & Annals (`Biên Niên`):** Clean timeline cards with vertical brass timeline accent line, `Year` pill, tier badge, readable `13.5px` body text, and segmented `Auto / EN / VI / Both` language selector.
   - *(Optional Tab 5 — `QA Audit`, rendered ONLY when `?dev=1`)* Houses the Content 0–10, Build Depth 0–10, and 5-Advisor Panel v2 tabs cleanly separated from the player experience.

---

## 4. Mobile-Friendliness Plan for All Other Compendium Pages

### 4.1 Empirical Viewport Audit Table (`390×844` & `360×800` Measured vs. Target)

| Page | Current `390×844` (Measured) | Current `360×800` (Measured) | Specific Overflow / Layout Offenders | Target State (Post-Redesign) |
|---|---|---|---|---|
| **Home** (`site/index.html`) | `bodyW: 550px` (**+160px**), First content `Y=670px`, Small taps `40/79` | `bodyW: 550px` (**+190px**), First content `Y=717px`, Small taps `40/79` | `.site-nav-controls` clips off `☰` & utilities (`+160/+190px`); 9 hero pills wrap to 5 rows; footer links `19px` tall. | `0px` overflow; `54px` nav with visible `☰`; 1-row scrollable hero pills; World Stats visible above fold (`Y ≤ 490px`); `≥ 44px` taps. |
| **Characters** (`site/characters/index.html`) | `bodyW: 550px` (**+160px**), Sticky subbar **`577px` (68% vh)**, First card `Y=716px`, Dossier `9,358px` buried, Small taps `33/33` | `bodyW: 550px` (**+190px**), Sticky subbar **`577px` (72% vh)**, First card `Y=716px`, Small taps `33/33` | `.site-nav-controls` (`+160/+190px`); `.page-subbar` `577px` sticky; `.workspace` `siteFadeIn` buries `#dossierPane`; card badge clipping; `9px` thumb tags. | `0px` overflow; sticky bar `≤ 96px`; Filter Bottom Sheet; full-screen `100dvh` 4-tab Dossier with `‹ ›` stepper; `≥ 44px` taps; `≥ 11.5px` labels. |
| **Codex** (`site/codex/index.html`) | `bodyW: 550px` (**+160px**), Sticky subbar **`369px` (44% vh)**, First card `Y=479px`, Small taps `30/30` | `bodyW: 550px` (**+190px**), Sticky subbar **`369px` (46% vh)**, First card `Y=479px`, Small taps `30/30` | `.site-nav-controls` (`+160/+190px`); `.page-subbar` `369px` sticky; `.workspace` `siteFadeIn` buries Codex `#dossierPane`; `10.5px` role badges. | `0px` overflow; sticky bar `≤ 96px` (Search + Filters sheet + scrollable category tabs); full-screen mobile Dossier; `≥ 44px` taps. |
| **Places** (`site/places/index.html`) | `bodyW: 550px` (**+160px**), Sticky subbar `210px` (25% vh), First card `Y=671px`, Small taps `83/131` | `bodyW: 550px` (**+190px**), Sticky subbar `247px` (31% vh), First card `Y=752px`, Small taps `83/131` | `.site-nav-controls`; `.view-switcher` clips `"Interactive Map"`; `.atlas-subbar` `210–247px` sticky; `.workspace` buries Place Dossier; `.sect-pill` `21px` tall & duplicates place name. | `0px` overflow; 3 concise view tabs fit `360px` unclipped; compact `≤ 96px` filter bar + Filter Sheet; full-screen Place Dossier + mobile map pin bottom sheet. |
| **Đạo Catalogue** (`site/dao/index.html`) | `bodyW: 550px` (**+160px**), Sticky subbar `206px` (24% vh), First card **`Y=835px`** (off-screen!), Small taps `31/31` | `bodyW: 550px` (**+190px**), Sticky subbar `206px` (26% vh), First card **`Y=888px`** (off-screen!), Small taps `31/31` | `.site-nav-controls`; 5-card KPI grid (orphan 5th card) + `206px` sticky subbar push all Way cards below the fold; `.el-filter-pill` `25px` tall. | `0px` overflow; compact mobile hero + single-row KPI strip; `≤ 96px` sticky bar + Filter Sheet; first Đạo Way card visible above fold (`Y ≤ 460px`). |
| **Đạo Đồ** (`site/dao-do/index.html`) | `bodyW: 550px` (**+160px**), Toolbar `208px` (5 rows, 25% vh), Canvas starts `Y=262px`, Small taps `41/43` | `bodyW: 550px` (**+190px**), Toolbar `208px` (26% vh), Canvas starts `Y=262px`, Small taps `41/43` | `.site-nav-controls`; 5-row toolbar eats `262px` of canvas; dangling `.dd-toolbar-sep`; `20×20px` minimap toggle; floating `344px` node tooltip not docked as bottom sheet. | `0px` overflow; `2`-row compact toolbar (`≤ 88px` total) + Options Drawer; auto-collapsed minimap on mobile; docked Bottom Sheet node inspector + `24px` touch pick radius. |
| **World History** (`site/history/index.html`) | `bodyW: 550px` (**+160px**), Sticky subbar `182px` (22% vh), Scrubber overflow **`+138px`**, Small taps `61/61` | `bodyW: 550px` (**+190px**), Sticky subbar `182px` (23% vh), Scrubber overflow **`+168px`**, Small taps `61/61` | `.site-nav-controls`; `.mode-tabs` stack vertically; `.atlas-toolbar` wraps 3 rows & clips `"Sect Seats"` / `"Events"`; `.scrubber-play-group` overflows `+138/+168px`; `.sov-seg` `16px` tall. | `0px` overflow; 1-row horizontal Mode Switcher (`50px` sticky); map layer toggles collapsed into single `Layers` popover; wrapping mobile timeline scrubber; `≥ 40px` controls. |
| **Build Planner** (`site/planner/index.html`) | `bodyW: 762px` (**+372px**, 303 nodes!), Sticky subbar `138px`, Small taps `128/133` | `bodyW: 762px` (**+402px**, 306 nodes!), Sticky subbar `138px`, Small taps `128/133` | `.pob-shell { grid-template-columns: 1fr }` expands to `730px` for Realm `.segmented` bar; `.planner-identity` clips `Power` badge; `1,200px` summary stacks above editor tabs; `.pob-right` (`Manifest`) hidden `< 1280px`. | `0px` overflow (`minmax(0, 1fr)` + wrapping/scrolling Realm pills); compact sticky KPI bar (`DPS · EHP · Qi · Power` + tap-to-expand sheet); editor tabs immediately visible; Manifest accessible as tab/drawer. |

### 4.2 Concrete Page-by-Page Mobile Fixes

- **Places (`site/places/index.html`):**
  1. **Fix `.view-switcher` clipping (`mobile_places.png`):** Shorten mobile tab labels via concise spans (`Atlas` / `Projects` / `Map`) and use `grid-template-columns: repeat(3, minmax(0, 1fr))` at `≤ 640px` so all 3 views fit 100% visible at `360px`.
  2. **Collapse `.atlas-subbar` (`210px` → `~92px`):** Row 1 = Search + `⚙ Filters (N)` sheet trigger (houses Region dropdown, `★ Special`, `◆ Great Project`, `◇ Array`, Sort, Grid/By Region toggle, Reset); Row 2 = scrollable Kind pills (`36px` tall).
  3. **Calm Place Cards:** Suppress `.sect-pill` when the holding sect's name equals the place's own name (eliminates `"Hàm Nguyệt Trang"` repeated right under `"Hàm Nguyệt Trang"` in `mobile_places.png`!). Move the region name out of the bottom-left image overlay into a clean subtitle line under the place title so the 16:9 painting breathes!
  4. **Mobile Map Mode:** Full-height map viewport (`height: calc(100dvh - 150px); min-height: 440px`), floating `Regions` / `Layers` chip at top-left, zoom controls at bottom-right (`40×40px`), and tapping a pin opens the full-screen Place Dossier (fixed via P0-2!) with a quick preview toast/sheet option.
- **Codex (`site/codex/index.html`):**
  1. **Un-stick Title Block & Collapse `.page-subbar` (`369px` → `~96px`):** Scroll the `"Game Codex"` header + summary naturally; keep only Row 1 (Search + `⚙ Filters` sheet + Cards/Table toggle) and Row 2 (horizontally scrollable Category Tabs at `38px` tall) sticky.
  2. **Dossier Fix & Touch Polish:** Inherits P0-2 full-screen mobile `.dossier-pane` (`z-index: 90`) with sticky `← Back to Codex` bar; bump role/element badges to `11.5px` and `.tab-btn` / pagination buttons to `40–44px`.
- **Đạo Catalogue (`site/dao/index.html`):**
  1. **Compact Mobile Hero (`≤ 600px`):** Replace the 5-card 2+2+1 KPI grid with a compact single-row scrollable/flex stat ribbon (`301 Ways · 270 Open · 31 Secret · 954 Capstones · 269 Masters`) — saves `~260px` so the first Đạo Way constellation card appears **above the fold**!
  2. **Collapse `.dao-subbar` (`206px` → `~92px`):** Row 1 = Search + `⚙ Filters (N)` sheet (`All/Open/Secret`, `Family`, `Has Way Art`, `Has Practitioners`, `Sort`); Row 2 = scrollable Element pills (`36px` tall).
  3. **Way Inspector Modal:** Already full-bleed on `≤ 780px` (`inset: 0`) — ensure `44px` Close button, sticky inspector tab bar, and touch-friendly node tapping inside the constellation graph view.
- **Đạo Đồ (`site/dao-do/index.html`):**
  1. **Reclaim `120px+` of Starfield Canvas on `≤ 768px`:** Collapse the 5-row `208px` `.dd-toolbar` into:
     - **Row 1 (`48px`):** Search input (`flex: 1`) + **`⚙ View` button** (opens slide-up Options drawer holding `Auto/Icons/Dots`, `Colors`, `CB`, `Mastery Mode`, `Side Trees`, `Capabilities`) + **`0 / 216` Points Pill** (opens Planner Drawer).
     - **Row 2 (`40px`):** Horizontally scrollable Land Jump pills (`34px` tall). Hide `.dd-toolbar-sep` on `≤ 768px`.
  2. **Mobile Bottom-Sheet Node Inspector:** Under `@media (max-width: 768px)`, style `.dd-tooltip.pinned` as a fixed bottom sheet (`left: 8px; right: 8px; bottom: 8px; top: auto !important; width: auto; max-width: none; max-height: 52dvh; overflow-y: auto; border-radius: 14px;`) with `44px` **Allocate Path / Refund** and **Close** buttons.
  3. **Touch Ergonomics:** Expand canvas `pickNode()` hit radius on `pointerType === "touch"` to `max(nodeRadius + 14, 24)` CSS px; auto-collapse `#ddMinimapWrap` by default on `≤ 768px` (raising `#ddMinimapToggle` to `36×36px`); keep Zoom controls (`-`, `+`, `Fit`, `Undo`) at `40×40px`.
- **World History (`site/history/index.html`):**
  1. **Fix `.scrubber-play-group` Overflow (`+138px / +168px`):** Add `flex-wrap: wrap; max-width: 100%;` to `.scrubber-play-group` and `.scrubber-play-opts`, stacking Play/Speed controls cleanly above the Stop-On selector on `≤ 680px`.
  2. **1-Row Sticky Mode Switcher (`182px` → `~56px`):** On `≤ 680px`, render the 3 `.mode-tab` buttons in a single horizontal 3-column grid (`Map` / `Sects` / `Timeline`) and fold `Year 1200` into a compact inline chip inside the map HUD instead of a separate wrapped pill row.
  3. **De-Clutter Map Floating Toolbars (`mobile_history.png`):** Replace the 3-row `.atlas-toolbar` overlay (which clips `"Sect Seats"` & `"Events"`) with a single top bar: `[Paper | Relief]` on the left, and a **`Layers ▾`** toggle popover button on the right (`Sect Borders`, `Territory Wash`, `Region Lines`, `Sect Labels`, `Sect Seats`, `Events`); dock `[- 100% + Fit]` compactly at bottom-right.
  4. **Eyebrow & Tap Targets:** Keep `.chron-eyebrow` `white-space: nowrap` (shortening Hanzi prefix on `< 400px` if needed so `年` never orphans onto line 2); raise `.sov-seg` bar height (`28px`) or pair with tappable sect legend pills.
- **Build Planner (`site/planner/index.html`):**
  1. **Fix P0 `762px` Horizontal Blowout (`303–306` nodes):** Change `@media (max-width: 900px) { .pob-shell { grid-template-columns: minmax(0, 1fr); } }` and add `min-width: 0; overflow-x: clip;` on `.pob-card`; make the Realm `.segmented` bar `flex-wrap: wrap` (or horizontally scrollable with `overflow-x: auto; max-width: 100%;`) so it never pushes column width beyond `100%`.
  2. **Fix Sticky Subbar & Clipped Identity (`mobile_planner.png`):** Allow `.planner-identity` to wrap cleanly with `min-width: 0`, move `Pin Compare / Copy Share URL / Import Code / Reset` into a compact **`⋯ Actions`** menu button on `≤ 768px`, keeping only `[Build Name Input]` + `[Load Cast]` + `[⋯]` in a crisp `52px` bar.
  3. **Mobile-First Information Hierarchy (Summary Bar + Editor First!):**
     - On `≤ 900px`, replace the `1,200px`-tall stacked `.pob-left` with a **Sticky Live KPI Summary Ribbon** (`position: sticky; top: calc(var(--nav-height) + 52px); z-index: 35`) showing **4 scannable metrics**: `DPS 938/s` · `EHP 192K` · `Qi -491/s` · `Power 44.1K` + an **`Expand Stats & Benchmark ▾`** button that toggles the full `.pob-left` summary & WASM Benchmark panel!
     - This puts the **Build Editor Tabs (`Overview`, `Arts`, `Equipment`, `Công Pháp`, `Đạo Đồ`, `Manifest`)** immediately at the top of the mobile screen!
  4. **Restore `.pob-right` (Active Build Manifest) on `< 1280px`:** Add `"Manifest"` as a 6th tab in `.pob-tabs` (visible on `≤ 1280px`) or render `.pob-right` inside the expandable Summary drawer so mobile/tablet theorycrafters never lose the build manifest!
  5. **Touch Checkboxes & Sliders:** Wrap `13×13px` native checkboxes in `min-height: 40px` full-row `<label>` hit areas (`padding: 8px 10px`) and enlarge range slider thumbs to `22×22px` on coarse pointers.

---

## 5. Prioritized Implementation Plan (Non-Overlapping Waves)

Designed for clean parallel execution with **zero overlapping file edits per wave**.

### Wave 1 — Core Shell, CSS Design System, P0 Stacking Fix & Touch Tooltip Sheet *(Blocking Foundation)*
- **Owned Files:** `site/assets/theme.css`, `site/assets/shell.js`, `site/assets/entity_tooltip.js`
- **Deliverables:**
  1. Fix `.site-nav` mobile overflow (`0px` overflow at `360px` and `390px`); pin `Search`, `EN/VI` toggle, and `44×44px` `☰` menu visibly; move `Theme`, `CB`, `EN/VI` (full), and `?` (hover devices only) into `.site-drawer` Preferences footer.
  2. Fix P0-2 `siteFadeIn` `transform` containing-block bug (`opacity`-only fade on `.workspace`/`.page-container`) and enforce the documented z-index scale (`site-nav: 60`, `dossier-pane: 90`, `site-drawer: 105`, `entity-sheet: 130`).
  3. Add shared reusable Mobile Filter Sheet styles (`.filter-sheet`, `.filter-trigger-btn`, `.active-chips-bar`), `44px` touch-target tokens under `@media (pointer: coarse), (max-width: 768px)`, `16px` mobile input font floor, and `11px` minimum badge floor.
  4. Upgrade `entity_tooltip.js` with Touch Bottom Sheet (`#siteEntitySheet`) with dismiss backdrop, swipe-down, and primary `"Open Full Entry ↗"` CTA.
  5. Upgrade Global Search modal (`#siteSearchModal`) to full-viewport `100dvh` layout on `≤ 600px`.
- **Acceptance Criteria:**
  - Every page at `360×800` and `390×844` shows the `☰` menu button completely inside the viewport (`right <= vw`).
  - Opening `.site-drawer` switches pages, theme, language, and colourblind mode cleanly.
  - Opening any `.dossier-pane` on mobile covers `100dvh` cleanly ABOVE `.site-nav` and `.page-subbar`.
  - Tapping a `[data-entity-type]` chip on touch opens `.entity-sheet` without overflowing viewport or blocking subsequent scroll.

### Wave 2 — Characters Page Star Redesign *(Flagship Experience)*
- **Owned Files:** `site/characters/index.html`
- **Deliverables:**
  1. Replace the `577px` mobile / `190px` desktop sticky `.page-subbar` with:
     - Desktop (`> 960px`): sleek 2-row `~104px` subbar + `"More Filters (N)"` popover.
     - Mobile (`≤ 768px`): scrollable masthead + `~96px` sticky Search/Filter/Realm bar + Slide-Up Filter Bottom Sheet + dismissible active filter chips.
  2. Redesign Roster Cards: fix `"Deity Transformation · Late"` + `"Tier A"` overlay clipping; calm badge density; add mobile Compact List mode when switching to Table view on `≤ 640px`.
  3. Redesign Character Dossier (Mobile full-screen `100dvh` + Desktop upgrade):
     - Sticky top bar (`← Roster`, dynamic character name, `‹ ›` Prev/Next stepper, Share).
     - Framed Portrait Hero with full-label `12px` life-phase switcher (`Prime` / `Alternate` / `Old`) + swipe gesture + lightbox zoom.
     - Disciplined 3-badge identity header, localized `rank_title` map (fix `tong_chu` etc.), hide `Copy JSON` behind `?dev=1`.
     - Single-row 4-KPI strip + **Sticky 4-Tab Bar (`Overview` / `Build` / `Traits & Lore` / `Ties & History`, plus `QA Audit` under `?dev=1`)** eliminating the pre-tab scroll wall.
     - Browser Back-button support (`popstate`) for closing mobile dossiers cleanly.
- **Acceptance Criteria:**
  - `mobile_characters_list.png` (`390×844` & `360×800`): `0px` horizontal overflow, sticky bar `≤ 100px`, at least 2 full portrait cards clearly visible above the fold (`firstContentTop ≤ 260px`).
  - `mobile_characters_detail.png` (`390×844`): Portrait hero, Name, 4 KPIs, and 4 sticky tabs ALL visible cleanly above the fold with zero overlap from `.site-nav` or `.page-subbar`; switching all 4 tabs and stepping `‹ ›` between characters works smoothly.
  - `desktop_characters_list.png` & `desktop_characters_detail.png` (`1440×900`): zero `"Tie"` badge clipping, sticky subbar `≤ 115px`, zero raw `tong_chu` slugs, `Copy JSON` absent in public mode (`?dev=1` preserves all QA metrics).

### Wave 3 — Parallel Subpage Mobile & Polish Lanes *(4 Non-Overlapping Lanes)*
- **Lane 3A — Home & Codex (`site/index.html`, `site/codex/index.html`):**
  - Home: 1-row scrollable mobile `.hero-pills`, compact hero padding, `40px+` footer link targets, hide `Ctrl+K` badge on touch.
  - Codex: scrollable masthead, `≤ 96px` sticky Search + Filter Bottom Sheet + Category Tab rail, full-screen mobile Dossier header with `← Back` bar, `11.5px+` badges.
- **Lane 3B — Places & World History (`site/places/index.html`, `site/history/index.html`):**
  - Places: unclipped 3-tab `.view-switcher` at `360px`, `≤ 96px` sticky filter bar + Filter Sheet, deduplicate sect pill when identical to place name, move region subtitle below painting, full-screen mobile Place Dossier.
  - History: fix `.scrubber-play-group` overflow (`0px`), 1-row horizontal Mode Switcher (`56px`), collapse 3-row `.atlas-toolbar` into `[Paper|Relief]` + `Layers ▾` popover, fix eyebrow Hanzi wrap.
- **Lane 3C — Đạo Catalogue & Đạo Đồ (`site/dao/index.html`, `site/dao-do/index.html`):**
  - Đạo Catalogue: compact mobile KPI ribbon so first Way card is visible above the fold (`Y ≤ 460px`), `≤ 96px` sticky filter bar + Filter Sheet, `36px+` element pills.
  - Đạo Đồ: 2-row `≤ 88px` mobile toolbar + Options Drawer, docked Bottom-Sheet Node Inspector (`.dd-tooltip.pinned` on `≤ 768px`), `24px` touch pick radius, auto-collapsed minimap on mobile.
- **Lane 3D — Build Planner (`site/planner/index.html`):**
  - Fix `762px` grid blowout (`grid-template-columns: minmax(0, 1fr)` + wrapping/scrollable Realm `.segmented`), fix `.planner-identity` badge clipping, compact `52px` subbar with `⋯` actions menu, Sticky Live KPI Summary Ribbon (`DPS · EHP · Qi · Power` + expand drawer) placing Build Editor Tabs first on mobile, expose Active Build Manifest as mobile tab/drawer, enlarge touch checkbox rows & slider thumbs.

### Wave 4 — Automated Visual & Layout Verification Gate
- Run an automated Playwright verification pass (in-process `ThreadingHTTPServer`, cleanly torn down) across all 8 pages at **`1440×900`**, **`390×844`**, and **`360×800`** (plus **Light Parchment** + **VI** spot checks on Characters & Home):
  - **Hard Gates (must all be 0 failures):**
    - `docScrollWidth <= innerWidth` AND `bodyScrollWidth <= innerWidth` on all 8 pages at `1440`, `390`, and `360`.
    - `#siteMenuBtn` fully inside viewport (`rect.right <= vw`) on `390` and `360`.
    - Characters, Codex, and Places mobile dossiers open at `top: 0`, `height === vh`, `z-index > nav`, with `#btnCloseMobile` clickable.
    - Sticky header + subbar total height `≤ 155px` (`≤ 19% vh`) on mobile across all listing pages.
    - `0` console errors, `0` broken images.
  - **Retained Before/After Screenshot Diffs:** Re-capture the full 19-shot suite + Light/VI verification shots and visually inspect every frame before sign-off.
