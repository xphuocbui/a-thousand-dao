# Wave 1B Shell, CSS Design System & Entity Tooltip Contract

**Status:** Implemented in Wave 1B (`site/assets/theme.css`, `site/assets/shell.js`, `site/assets/entity_tooltip.js`)  
**Audience:** All Wave 2 Compendium page lanes (`index.html`, `characters`, `codex`, `places`, `history`, `dao`, `dao-do`, `planner`)

---

## 1. Z-Index Layer Scale & Scroll-Lock Contract (`theme.css`)

All shared overlays and page-local sticky/fixed elements MUST use these `:root` CSS custom properties instead of magic numbers:

| Token | Value | Layer / Owner |
|---|---|---|
| `--z-subbar` | `30` | Sticky `.page-subbar` / filter toolbars |
| `--z-fab` | `55` | Floating scroll-to-top button (`.site-scroll-top`) |
| `--z-nav` | `60` | Global sticky top navbar (`.site-nav`) |
| `--z-sheet-backdrop` | `85` | `.dossier-backdrop`, `.filter-sheet-backdrop` |
| `--z-dossier` | `90` | Mobile full-screen `.dossier-pane` (`≤ 960px`, above `.site-nav`!) |
| `--z-filter-sheet` | `95` | `.filter-sheet`, `.filter-popover` |
| `--z-drawer-backdrop` | `100` | `.site-drawer-backdrop` |
| `--z-drawer` | `105` | Mobile navigation drawer (`.site-drawer`) |
| `--z-modal` | `115` | `.modal-backdrop`, `.site-search-modal`, `.site-shortcuts-modal` |
| `--z-entity-backdrop` | `128` | `.entity-sheet-backdrop` |
| `--z-entity-sheet` | `130` | `.entity-sheet` (touch bottom sheet) & `.entity-tooltip` (desktop hover) |
| `--z-lightbox` | `140` | `.lightbox` (portrait / art zoom) |
| `--z-toast` | `150` | `.site-toast` |

### Body Scroll Lock Classes
Toggle on `document.body` whenever a full-screen overlay is open (`overflow: hidden` is defined in `theme.css`):
- `body.drawer-open` — managed by `SiteShell` (`.site-drawer`)
- `body.modal-open` — managed by `SiteShell` (`.site-search-modal`, `.site-shortcuts-modal`)
- `body.sheet-open` — managed by `EntityTooltip` (`.entity-sheet`) and available for page `.filter-sheet` overlays
- `body.dossier-open` — for page lanes opening a mobile full-screen `.dossier-pane` (`≤ 960px`)

### Stacking-Context Safety Rule (P0-2 Fix)
- `.page-container` and `.workspace` now use opacity-only `@keyframes siteFadeInOpacity` (zero `transform`).
- **Rule for Wave 2 pages:** NEVER apply `transform`, `filter`, `perspective`, or `will-change: transform` to `.workspace`, `.page-container`, or any ancestor of a `position: fixed` element (`.dossier-pane`, `.filter-sheet`, `.lightbox`).

---

## 2. Shared Shell Runtime (`window.SiteShell` in `shell.js`)

### Subpage `<script>` Load Order
All 7 subpages (`characters`, `places`, `history`, `dao`, `dao-do`, `codex`, `planner`) can safely **remove** `<script src="../data/site_meta.js"></script>` from their HTML! Keep `site_meta.js` eager only on `site/index.html`.

```html
<link rel="stylesheet" href="../assets/theme.css">
<script src="../assets/config.js"></script>
<script src="../assets/shell.js"></script>
<script src="../assets/entity_tooltip.js"></script>
<script src="../data/<page>.data.js"></script>
```

### New / Key `SiteShell` APIs
- **`SiteShell.ensureSiteMeta()`** → `Promise<Object|null>`
  - Resolves immediately with `window.SITE_META` if already present; otherwise dynamically injects `<script src="<root>/data/site_meta.js" async>` once (deduplicating concurrent calls).
  - `SiteShell.openSearch()` automatically calls `ensureSiteMeta()` and displays a localized `"Loading index…"` / `"Đang tải mục lục…"` indicator until ready.
- **Colourblind Palette (Single Source of Truth):**
  - `SiteShell.cb()` → `"none" | "red_green"`
  - `SiteShell.setCb(mode)` → persists to `localStorage`, toggles `data-cb="red_green"` on `<html>`, syncs both desktop `#siteCbBtn` and mobile drawer `#siteDrawerCbBtn`, and fires `site:cbchange`.
  - `SiteShell.onCbChange(fn)` → subscribes `fn(cbMode)` and returns an unsubscribe function. *(Đạo Đồ should bind `state.colorblind = (SiteShell.cb() === "red_green")` here and remove its duplicate `#cbToggleBtn`!)*
- **Theme & Language Sync:**
  - `SiteShell.setTheme(mode)` and `SiteShell.setLang(lang)` automatically synchronize desktop controls, mobile compact `#siteLangCompact`, and all `.site-drawer-prefs` controls bidirectionally.

### Top Nav & Mobile Drawer Layout
- **Desktop (`> 1080px`):** Brand (`道 Cultivation Compendium` → `index.html`) + 7 archive links (`Home` dropped from top nav) + Search (`Ctrl+K`) + `EN | VI` + Theme + `CB` + `?` (hidden on touch/coarse pointers). At `1081px–1260px`, `.site-search-label` and `.site-kbd` hide automatically so the bar never overflows.
- **Tablet (`601px–1080px`):** Brand + Search icon + `EN | VI` + Theme + `CB` + `?` (hover only) + `☰` Menu drawer trigger.
- **Mobile (`≤ 600px`):** Flexible `.site-brand` (switches to `.site-brand-short` `"Compendium"` / `"Tu Tiên Chí"` at `≤ 440px`) + **exactly 3 controls** (`Search 44×44`, compact `EN/VI 44×40`, `☰ 44×44`). `#siteThemeBtn`, `#siteCbBtn`, `#siteHelpBtn` move into `.site-drawer` Preferences footer (all `44px` rows). Guaranteed `0px` overflow down to `320px`.
- **Mobile Search Modal (`≤ 600px`):** Full-viewport `100dvh` dialog, `16px` input font size, `44×44px` `✕` close button, keyboard footer hint hidden on coarse pointers.

---

## 3. Shared Reusable UI Components (`theme.css`)

### 3.1 Filter Trigger Button + Active Count Dot
```html
<button type="button" class="filter-trigger-btn has-active" id="btnOpenFilters" aria-haspopup="dialog" aria-expanded="false">
  <span aria-hidden="true">&#9881;</span>
  <span>Filters</span>
  <span class="filter-count-dot" id="filterCountDot">2</span>
</button>
```
- Omit text inside `.filter-count-dot` (or add `hidden`) when `0` filters are active — `:empty` hides it automatically.
- Toggle `.has-active` (or `.active`) on `.filter-trigger-btn` when count `> 0`.

### 3.2 Dismissible Active Filter Chips Bar
```html
<div class="active-chips-bar" id="activeChipsBar" aria-label="Active filters">
  <span class="active-chip">
    <span>Sect: Thúy Vi Tông</span>
    <button type="button" class="active-chip-x" data-clear="sect" aria-label="Remove filter">&times;</button>
  </span>
  <button type="button" class="active-chips-clear" id="btnClearChips">Clear All</button>
</div>
```
- When empty (`innerHTML = ""`) or `hidden`, `.active-chips-bar` automatically collapses to `display: none`.

### 3.3 Slide-Up Mobile Filter Sheet (`.filter-sheet`)
Renders as a bottom sheet (`max-height: 84dvh`, `border-radius: 16px 16px 0 0`) at `≤ 768px`, and as a clean top-right floating panel at `> 768px`.

```html
<div class="filter-sheet-backdrop" id="filterSheetBackdrop"></div>
<aside class="filter-sheet" id="filterSheet" role="dialog" aria-modal="true" aria-label="Filters">
  <div class="filter-sheet-handle" aria-hidden="true"></div>
  <div class="filter-sheet-head">
    <h2 class="filter-sheet-title">Filters</h2>
    <div class="filter-sheet-actions">
      <button type="button" class="btn btn-ghost btn-sm" id="btnSheetReset">Reset</button>
      <button type="button" class="filter-sheet-close" id="btnSheetClose" aria-label="Close">&times;</button>
    </div>
  </div>
  <div class="filter-sheet-body">
    <section class="filter-sheet-group">
      <h3 class="filter-sheet-group-title">Attributes</h3>
      <div class="filter-sheet-grid">
        <div class="filter-sheet-field">
          <label for="fSect">Sect</label>
          <select id="fSect" class="filter-select">...</select>
        </div>
      </div>
    </section>
  </div>
  <div class="filter-sheet-foot">
    <button type="button" class="btn btn-brass filter-sheet-apply" id="btnSheetApply">Show 1,833 Results</button>
  </div>
</aside>
```
- Toggle `.open` on both `.filter-sheet-backdrop` and `.filter-sheet`, and toggle `body.sheet-open` while open.

### 3.4 Desktop Anchored Filter Popover (`.filter-popover`)
For desktop `"More Filters"` dropdowns inside a slim 2-row subbar:
```html
<div class="filter-popover-wrap">
  <button type="button" class="filter-trigger-btn" id="btnMoreFilters">
    <span>More Filters</span>
    <span class="filter-count-dot" id="moreFilterCount"></span>
  </button>
  <div class="filter-popover" id="moreFiltersPopover" role="dialog" aria-label="More filters">
    <!-- .filter-sheet-group / .filter-sheet-grid blocks work directly inside -->
  </div>
</div>
```
- Toggle `.open` on `.filter-popover`.

### 3.5 Mobile Full-Screen Dossier + Sticky Top Bar (`.dossier-mobile-bar`)
Under `@media (max-width: 960px)`, `.dossier-pane` automatically becomes `position: fixed; inset: 0; width: 100%; height: 100dvh; z-index: var(--z-dossier);`. Place `.dossier-mobile-bar` as the first child of `.dossier-pane` (add `.has-mobile-bar` on `.dossier-pane` as an optional fallback; `:has(> .dossier-mobile-bar)` is also handled automatically):

```html
<aside id="dossierPane" class="dossier-pane has-mobile-bar" aria-label="Character dossier">
  <div class="dossier-mobile-bar">
    <button type="button" class="dossier-back-btn" id="btnCloseMobile">&larr; Roster</button>
    <div class="dossier-mobile-title is-hidden" id="dossierMobileTitle">Ngu Lam Sơn</div>
    <div class="dossier-mobile-actions">
      <button type="button" class="dossier-step-btn" id="btnPrevEntry" aria-label="Previous">&#8249;</button>
      <button type="button" class="dossier-step-btn" id="btnNextEntry" aria-label="Next">&#8250;</button>
      <button type="button" class="dossier-step-btn" id="btnShareMobile" aria-label="Share">&#128279;</button>
    </div>
  </div>
  <!-- dossier content -->
</aside>
```
- Remove `.is-hidden` on `.dossier-mobile-title` when the hero title scrolls out of view.
- Toggle `.open` on `.dossier-pane` + `.dossier-backdrop` and `body.dossier-open` while open on mobile.

### 3.6 Brass Badge Alias
- Prefer `.badge-brass` for new brass badges (`.status-soon` remains aliased to the identical brass style for backward compatibility).

---

## 4. Per-Type Lazy Tooltips & Touch Entity Bottom Sheet (`entity_tooltip.js`)

### Per-Type Lazy Bundle Loading (Drop Blocking Cross-Page `<script>` Tags!)
`entity_tooltip.js` automatically loads **only the single `.data.js` bundle** required for a hovered or tapped `data-entity-type` if the entity cannot be resolved from already-loaded bundles, displaying a subtle loading indicator until ready and caching the Promise per bundle:

| `data-entity-type` (and aliases) | Lazy-Loaded Bundle | Global |
|---|---|---|
| `art`, `item`, `base`, `treasure`, `set`, `cong_phap` (`tech`), `diagram` (`formation`), `talisman`, `trait`, `root`, `perk`, `mastery`, `beast`, `insect`, `glossary`, `tribulation`, `recipe` (`pill`), `material` (`herb`), `realm` | `data/codex.data.js` | `CODEX_DATA` |
| `dao` (`way`, `facet`), `effect` | `data/dao.data.js` | `DAO_DATA` |
| `place`, `region`, `project`, `great_project` | `data/places.data.js` | `PLACES_DATA` |
| `sect`, `event`, `era`, `history` | `data/history.data.js` | `HISTORY_DATA` |
| `char` (`character`, `npc`) | `data/characters.data.js` | `CHARACTERS_DATA` |
| `dao_node` (`node`, `keystone`, `capability`) | `data/dao_do.data.js` | `DAO_DO_DATA` |

**Action for Wave 2 subpages:**
- Remove blocking cross-page tooltip `<script>` tags (`codex` drops `dao.data.js` & `history.data.js`; `dao` drops `codex.data.js`; `history` drops `codex.data.js` once `codex_id` is precomputed; `characters` removes its eager 11.4 MB `ensureCrossRefBundles()` loader!).

### Touch Entity Bottom Sheet (`#siteEntitySheet`)
- On touch / `(hover: none)` devices, tapping an inline element with `[data-entity-type][data-entity-id]` opens `#siteEntitySheet` (`z-index: 130`, `max-height: 68dvh`) with the rich tooltip body, a sticky brass `44px` **"Open Full Entry ↗"** CTA (or **"Open Full Entry →"** for in-page `data-jump` buttons), and a **"Close"** button.
- Dismissible via backdrop tap, `×`, `Esc`, or downward swipe (`deltaY > 64px` at `scrollTop === 0`).
- **Direct-Click Opt-Out (`data-entity-direct="1"`):**
  - Add `data-entity-direct="1"` to any element that carries `data-entity-type`/`data-entity-id` for desktop hover preview but MUST navigate/act immediately on first touch tap.
  - Also supported via `EntityTooltip.attrs(type, id, { direct: true })` and `EntityTooltip.linkHtml(type, id, label, { direct: true })`.
  - Elements matching `.char-card`, `.card`, or inside `.site-nav` / `.site-drawer` / `.entity-sheet` are never intercepted by the touch sheet.
- **Public API additions:**
  - `EntityTooltip.ensureBundleForType(type)` → `Promise<boolean>`
  - `EntityTooltip.openSheet(type, id, opts?)`
  - `EntityTooltip.closeSheet()`

---

## 5. Typography Floor & Touch Target Defaults (`theme.css`)

- **Form inputs on mobile (`≤ 768px`):** `input, select, textarea { font-size: 16px; }` (prevents iOS Safari auto-zoom).
- **Primary controls on `@media (pointer: coarse), (max-width: 768px)`:** `.btn`, `.tab-btn`, `.filter-pill`, `.subtab-btn`, `.filter-trigger-btn`, `.filter-select`, `.segmented button`, `.pager .btn`, `.site-search-trigger`, `.site-menu-btn` default to `min-height: 44px`.
- **Compact inline chips on touch:** `.jump-link`, `.cross-link`, `.active-chip` default to `min-height: 36px; padding: 6px 10px;`; `.entity-info-btn` defaults to `min-width: 36px; min-height: 36px;`.
- **Micro-label floor:** All shared badges, pills, and tooltip labels in `theme.css` are `≥ 11px` (`11.5px` for `.badge`, `.pill`, `.el-pill`). Page-local CSS in Wave 2 should follow the same `≥ 11px` floor.

---

## 6. Removed Dead CSS / Shell Scaffolding (Do Not Reference)

Removed from `theme.css` and `shell.js`:
- `.site-nav-link.is-coming`, `.site-nav-soon`, `"Coming Soon · Wave 4"` strings
- `LEGACY_THEME` (`characters_viewer_theme`)
- `.card-grid`, `.modal-dialog`, `.page-title`, `.page-subtitle`, `.editorial-frame`, `.engraved-header`, `.tooltip-wrap`
- *(Kept: `.sr-only` for accessibility and `.status-soon` aliased alongside `.badge-brass`.)*
