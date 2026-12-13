# Interaction Pattern Library

> **Status**: **Approved 2026-11-30** (independent Round 2 /ux-review: 0 blockers; synced to M0/M1/M2 decisions)
> **Author**: ux-designer (Claude), consolidated from HUD, Character/Person, Fight, Game Menu, Wiki, and M1 Approved UX specs (`refining-window.md`, `talisman-screen.md`, `beasts-window.md`, `market-window.md`), plus `design/research/ui-patterns-paradox-poe-2026-11-22.md`
> **Last Updated**: 2026-11-30 (Phase 3C `/ux-review` pass: standard controls, 14 M1 game-specific patterns + 3 amendments, 4 earlier-spec patterns, Animation & Sound Standards, full per-pattern sub-parts, conflict resolution, and `ADR-0005`/`0006`/`0010`/`0013` alignment)
> **Template**: Interaction Pattern Library
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial, touch None (`design/ux/hud.md`, `design/accessibility-requirements.md`)
> **Accessibility Tier**: Standard + Reduced Motion + Menu/Panel Screen-Reader (AccessKit) + Tooltip Timing (`design/accessibility-requirements.md`)
> **Sources**: `design/ux/hud.md`, `design/ux/character-sheet.md`, `design/ux/person.md`, `design/ux/fight-screen.md`, `design/ux/game-menu.md`, `design/ux/wiki.md`, `design/ux/refining-window.md`, `design/ux/talisman-screen.md`, `design/ux/beasts-window.md`, `design/ux/market-window.md`, `design/art/art-bible.md`, `design/accessibility-requirements.md`, `docs/architecture/adr-0005-tooltip-layer.md`, `docs/architecture/adr-0006-game-session-facade.md`, `docs/architecture/adr-0010-localization-architecture.md`, `docs/architecture/adr-0013-stat-sheet-and-breakdown.md`

---

## Overview

The reusable UI patterns every screen of *Ten Thousand Daos* shares, so a window built next month behaves like the HUD built today. A screen spec names the patterns it uses instead of re-specifying them; any spec needing a new interaction registers it here first. Visual styling (rosewood `#2A1A12`, parchment `#E3D4AE`–`#D8C7A0`, antique brass `#C9A25A`, cinnabar `#84191B`, typography) belongs to `design/art/art-bible.md`; this library owns **behaviour, states, input, feedback, accessibility, and Godot 4.7.1 implementation contracts**.

Rules that hold for **every** pattern:
- **Keyboard, mouse, and gamepad**: all interactive controls are reachable by mouse alone, keyboard alone (`Tab`/`Shift+Tab` within a zone, `F6` between zones, `Esc` via `EscRouter.pick()`), and gamepad (Partial: every map-screen action, plus dense full screens via `Inspect mode`).
  - **Unified Gamepad `LT / RT` rule**: `LB / RB` always belong to the HUD's window buttons. On **tabbed windows** (`CharacterWindow`, `RefiningWindow`, `TalismanScreen`, `MarketWindow`, `BeastsWindow`), **`LT / RT` step tabs (wrapping)** while `D-Pad`, `Home / End`, and pinned jump buttons move across section headings. On **non-tabbed long panels**, **`LT / RT` jump between section headings**.
- **Colour is never the only cue**: every colour signal has a word, mark, glyph, or shape backup (`design/accessibility-requirements.md`).
- **Surface-aware badge & contrast rules** (`design/art/art-bible.md` §4 & §7.4–7.6):
  - Text contrast `>= 4.5:1` (body) and `>= 3.0:1` (large text `>= 18 px` / `14 px` bold, icons, bars, borders, focus rings).
  - Text floors: **`16 px`** panel/HUD body and **`14 px`** secondary/tooltip detail at `UiScale >= 100%` (capped so layout never drops below `1280 × 720`). **Exempt glyph-like tile badge plates** (Art Bible §7.6): **`>= 11 px`** on `#0B0D10` at 85% opacity (`<= 30%` tile area, value always repeated in tooltip/AccessKit name).
  - **Parchment vs. dark-tile separation**: `#5BD66B` / `#E5384F` halos are strictly for dark `#0B0D10` / `#1E2227` tiles (never directly on `#E3D4AE` parchment). Word-bearing badges on parchment use dark-tinted `16 px` [State pills](#state-pill) (`#84191B`, `#14523B`, `#1F4580`, `#5E4316`, `#2A1A12` with bone `#E8D9B5` text). §7.5 element chips on parchment always sit on `#0B0D10` dark backing. Banned pairs: brass `#C9A25A` on parchment (`1.5:1`; use gilt `#5E4316`), cinnabar `#84191B` text on wood (`1.9:1`; use `#E88A78`), wood amber `#E0A040` on parchment (use `#6E4600`).
- **Compact layout SSOT**: `compact_width = 1500` layout px (`<= 1500` folds secondary columns and side panes into a single column, covering `1280 × 720` at `100%` and `1920 × 1080` at `150%`).
- **Reduced motion & Godot 4.7.1 AccessKit contracts** (`ADR-0005`, `ADR-0010`):
  - Check OS accessibility queries strictly with `== 1` (`DisplayServer.accessibility_should_reduce_animation() == 1`, `accessibility_should_increase_contrast() == 1`, `accessibility_screen_reader_active() == 1`) — never GDScript truthiness, because headless/unsupported returns `-1`.
  - Set `Control.accessibility_live` using **`AccessibilityServer.AccessibilityLiveMode`** (`AccessibilityServer.LIVE_OFF`, `AccessibilityServer.LIVE_POLITE`, `AccessibilityServer.LIVE_ASSERTIVE`) — never the removed `DisplayServer.AccessibilityLiveMode`.
  - Under reduced motion, every animation runs in `0 ms` through the central motion helper; nothing depends on an animation completing.
- **Reads, never writes (`ADR-0006`)**: patterns read deep copies through `GameQuery` / `StateSnapshot` / `Advisor` and mutate state exclusively by emitting action requests to the host (`GameSession.run` off-thread via `BackgroundCall`). Zero `WorldDB`, `session.db`, or direct `FileAccess` JSON reads inside `src/ui/`.
- **Compute once, show everywhere**: a verdict, odds, or total is computed once per refresh and cached in non-serialized `GameSession._read_cache`; every surface (row, tooltip, `Breakdown`) renders that single result and never recomputes per hover frame.
- **Localization, `+40%` expansion & IME safety (`ADR-0010`)**:
  - 100% of player-facing strings in `src/ui/` resolve through **dependency-injected** `loc.t()`, `loc.tn()`, `loc.resolve_data()`, and `loc.fmt.*` (never static `Loc.t()`, Autoload `Loc`, bare `tr()`, or `TranslationServer.translate()`).
  - Layouts must absorb **`+40%` text expansion** (`en_PSEUDO` `««...»»`) with zero clipping or horizontal overflow, and enforce **`1.35–1.55×`** line height on uppercase/diacritic Vietnamese headings (`Cormorant Garamond` / `Literata` + bundled OFL CJK subset + `< 50 KB` symbol fallback).
  - Text filtering uses Foundation **`TextNorm.fold()`** (diacritic-insensitive, zero `WorldDB` dependency).
  - `InputGuards.is_text_input_active()` guards `DisplayServer.ime_get_text()` and `ime_get_selection()` with `if DisplayServer.has_feature(DisplayServer.FEATURE_IME):` so active Vietnamese IME suppresses single-letter hotkeys and first `Esc` cancels composition / blurs the field.
- **Information never looks like an action**: buttons carry a wood/cinnabar frame and hover light; readouts and icons carry neither. Vital actions are never tiny (`>= 32 × 32` layout px hit targets).
- **At most two levels deep**: windows may have tabs or sections, never a window inside a window inside a window; `WindowHost` history links and inline insets replace deep nesting.
- **Teach where it is used**: power features (tooltip locking, `Alt` detail, search, `Inspect mode`) display a one-line hint on first use and document their rebindable shortcut in their tooltip.
- **Panels remember**: scroll position, active tab, and filter chips persist per panel kind across reopens.
- **Turn-based translation**: where real-time strategy games pause, this game blocks `End turn` instead.

**Lineage** (`design/research/ui-patterns-paradox-poe-2026-11-22.md`): tooltips and concepts from CK3 and Victoria 3; number breakdowns, lists, outliner and notification settings from Victoria 3; alert muting, automation and map-mode breadth from EU5; item tooltips, comparison, tree search and path preview from Path of Exile and Path of Building — genre conventions only, never any game's art, icons, or frames.

### Visual Craft, Proportion & Density Standards (Ratified 2026-12-13)

Added after the 18-screen baseline audit (`production/qa/uiux-council-2026-12-13/UIUX-NEW-RULESET.md`) to lock grand-strategy visual polish across every Z6 window and full-screen canvas:

- **The `35%` Top-Chrome Ceiling (`1280×720`)**: Non-scrolling top chrome (title bar + sticky status strip + KPI strip + tab bar + search) MUST occupy `<= 35%` of panel height at `1280×720`, guaranteeing `>= 4–6` list rows or `1` full primary decision block plus a preview of the next above the fold. Never stack a tall `2×2` KPI block when a single `48–52 px` horizontal brass strip fits without dropping below `115 px`/tile.
- **Strict Surface-Matched Contrast & Active-Tab Clarity**: Parchment (`#E3D4AE`–`#D8C7A0`) exclusively uses dark ink (`#2B2118` / `#4A3424`, `>= 4.5:1`); bone (`#E8D9B5`) is restricted to dark rosewood or cinnabar fills (`luminance < 0.20`). All tab bars share one SSOT (`WindowUiHelpers.tab_strip()`): **Active tab** = burnished rosewood `#4D301C` + `2 px` illuminated `#E8C166` brass bar + bold `#FFF4D8` text; **Inactive tab** = recessed rosewood `#24160F` + `#7A5E36` rim + `#C9B896` text. Cinnabar (`#84191B`) stays exclusive to `<= 1` commit CTA per window/modal.
- **Zero Unanchored Data Surfaces**: Every entity card, Codex entry, Quest, Way card, Companion row, or Ranking row MUST lead with a `24–48 px` painted domain anchor (portrait, beast/item/herb/art/building icon, realm crest, or Way medallion) paired with formatted values and semantic `State pills` — never bare text rows, raw ASCII brackets (`[Glimpsed]`), raw element tokens (`[hoa]`), or shorthand (`200 LT`).
- **Proportional Split-Row Height Lock**: Whenever a portrait or hero thumbnail sits beside a metadata column (`SectWindow`, `CharacterWindow`, `BeastsWindow`), both columns MUST terminate within `<= 24 layout px` of each other (`Illustrated.portrait_banner_row()`), docking a `28 px` dark-wood nameplate beneath the portrait and moving variable-length lore, holdings, and trait strips **full-width underneath**.
- **Intrinsic Overlay Sizing & Safe-Zone Clamping**: Hover tooltips (`Inventory`, `Places`) and canvas node cards (`Đạo Đồ`, `The Way`) MUST shrink-wrap to content height (`<= 24 px` empty bottom tail), structure rich place tooltips into scannable bands (**Vista Banner → Stat Pill Strip → Facilities/Wonders → Lore**) instead of flat prose walls, and clamp strictly outside fixed corner canvas controls (zoom bar & minimap).
- **Single-Source State Signaling (Anti-Redundancy Lock Rule)**: Global modal/location locks (*"Away from Abode"*, *"Read-only Market"*, *"Look-only event waiting"*) are announced **once** in the sticky status strip (`S2`); individual rows show one compact disabled action button with a brass lock glyph and hover reason — never repeating full-sentence lock warnings beside a second `[Locked]` chip on every row.
- **Utility Form Restraint**: Settings and configuration pages (`GameMenu` Settings) omit decorative 14 px left-column row icons, using clean two-column typography and `divider_brass_filigree.png` section rules instead.

#### New / Standardized Composite Patterns

| Pattern | Category | Status | Used in | Contract Summary |
|---|---|---|---|---|
| **Portrait banner row** | Layout | Stable | `SectWindow`, `CharacterWindow` (self & NPC), `BeastsWindow` | `116–130 px` framed portrait + docked `28 px` dark-wood nameplate locked within `<= 24 px` of right-side identity + `Responsive stat strip`; multi-line lore/holdings/traits span full-width beneath. |
| **Icon entry card** | Data display | Stable | `CodexWindow`, `QuestsWindow`, `WayGraphView` switcher, `BeastsWindow`, `AbodeScreen` plots | Framed `36–44 px` dark-wood brass icon socket + title + right-aligned semantic `State pill` + concise body + brass meta footer; `<= 40%` empty horizontal dead space. |
| **Responsive stat strip** | Data display | Stable | `ProvinceWindow`, `SectWindow`, `CharacterWindow` Combat, `AbodeScreen`, `EconomyWindow`, `BeastsWindow` | Compact brass-rimmed metric tiles (`44–52 px` tall, `min_tile_w >= 115 px` compact / `140 px` wide); auto-folds `4×1` → `2×2` below `480 px` to eliminate `...` truncation. |
| **Dao Way badge & card** | Data display | Stable | `WayGlimpseModal`, `WayGraphView` switcher & header, `DaoDoScreen`, Event Card Way tags | Unique circular painted medallion (`DaoWayIcons`) inside a bronze ring rim-tinted with `way.accent`, paired in 3-tier hierarchy: **Identity + Category/State Seal → Italic `Đạo Ngôn` → Mechanical Pillar (`dao.summary` + `theme_stats`) + Capstone Progress**. |

---

## Pattern Catalog

Ordered identically to `## Patterns` below. `Status`: **Stable** (implemented or ratified across approved specs), **Draft** (specced for M1/M2 implementation), **Deprecated** (none currently).

| Pattern | Category | Status | Used in | Learned from |
|---|---|---|---|---|
| [Button (Primary / Secondary / Destructive / Link)](#button-primary--secondary--destructive--link) | Standard Control | Stable | Every window, HUD, modal | Rosewood theme, weak-point pass |
| [Toggle](#toggle) | Standard Control | Draft | `GameMenu` Settings, HUD `Borders`, `Plain / Graded`, `RefiningWindow` | Standard UI |
| [Slider](#slider) | Standard Control | Draft | `GameMenu` Settings (UI scale, audio buses, brightness, tooltip timing), `BeastsWindow` | Standard UI |
| [Dropdown / Select](#dropdown--select) | Standard Control | Draft | `GameMenu` Settings (locale, tooltip lock mode), compact category filters | Standard UI, `ADR-0005` |
| [Input field](#input-field) | Standard Control | Stable | `Searchable list`, `GameMenu` Save name, `MarketWindow` / `BarterWindow` / `AuctionHouse` amounts, `BeastsWindow` nickname | Standard UI, `ADR-0010` |
| [Scroll container](#scroll-container) | Standard Control | Stable | Every `GameWindow` (`scroll` and `_side_scroll`), `FullScreenHost` columns | `GameWindow` |
| [List item](#list-item) | Standard Control | Stable | `PlacesWindow`, `InventoryWindow`, `MarketWindow`, `TalismanScreen`, `RefiningWindow`, `BeastsWindow` | Victoria 3 |
| [Grid item](#grid-item) | Standard Control | Stable | `CharacterWindow` tiles/cards, `RelationshipsWindow`, `InventoryWindow`, `SectWindow` | CK3, PoE |
| [Progress bar](#progress-bar) | Standard Control | Stable | `CharacterWindow` cultivation/roots, `BeastsWindow` load/loyalty, `RefiningWindow` material mass | Standard UI |
| [Escape / Cancel](#escape--cancel) | Navigation | Stable | Every screen (`EscRouter.pick()`) | `ADR-0005`, `hud.md` |
| [Nested lockable tooltip](#nested-lockable-tooltip) | Overlay | Stable | Every screen (`ADR-0005`) | CK3, Victoria 3 |
| [Link styles](#link-styles) | Data display | Stable | Every screen with tooltips | CK3 concepts, PoE keywords |
| [Breakdown](#breakdown) | Data display | Stable | Tooltips, `FightScreen`, `CharacterWindow` (self & NPC), `RefiningWindow`, `TalismanScreen`, `BeastsWindow`, `MarketWindow` | Victoria 3, `ADR-0013` |
| [Side panel with history](#side-panel-with-history) | Navigation | Stable | HUD Z6: `CharacterWindow` (self & NPC), `SectWindow`, `RelationshipsWindow`, `RankingsWindow`, `InventoryWindow`, `WikiWindow`, `MarketWindow`, `BarterWindow`, `BeastsWindow`, `PlacesWindow` | CK3, Victoria 3 |
| [Sticky header and pinned action bar](#sticky-header-and-pinned-action-bar) | Layout | Stable | `CharacterWindow` (self & NPC), `MarketWindow`, `BeastsWindow`, `RefiningWindow`, `TalismanScreen` | — |
| [Section jumps](#section-jumps) | Navigation | Stable | `CharacterWindow` (self & NPC), `FightScreen`, `RefiningWindow`, `BeastsWindow`, `WikiWindow` | — |
| [Centre window](#centre-window) | Modal | Stable | Event card, season summary, focus comparison, `GameMenu`, `Craft outcome card` | CK3 events |
| [Focus comparison](#focus-comparison) | Input | Stable | HUD (element 29), `TalismanScreen` travel toggles, `CharacterWindow` NPC `Travel there` | Civ end turn, Victoria 3 predictions |
| [End turn gate and blocker](#end-turn-gate-and-blocker) | Input | Stable | HUD (element 15), `TurnController` | Civ |
| [Look-only lock](#look-only-lock) | Feedback | Stable | HUD bubbles, `CharacterWindow` (self & NPC), `RefiningWindow`, `TalismanScreen` (`NP-4`), `BeastsWindow`, `MarketWindow` | — |
| [Will / won't badge](#will--wont-badge) | Feedback | Stable | `CharacterWindow` NPC `Interact` verbs, `BarterWindow` | CK3, Victoria 3 |
| [Confirm in place](#confirm-in-place) | Input | Stable | `CharacterWindow` (breakthrough & NPC verbs), `GameMenu` (3-button quit), `RefiningWindow`, `TalismanScreen`, `BeastsWindow`, `MarketWindow` (multi-warning merge) | — |
| [Inline chooser](#inline-chooser) | Input | Stable | `CharacterWindow` (công pháp slots & NPC gift/lesson/loan verbs), `BeastsWindow` (`Cull`) | — |
| [Reply strip](#reply-strip) | Feedback | Stable | `CharacterWindow` (self & NPC), `GameMenu`, `BeastsWindow`, `TalismanScreen`, `MarketWindow` | — |
| [Toast](#toast) | Feedback | Stable | HUD (free-action results), `FightScreen` / `CharacterWindow` / `BeastsWindow` (controller disconnect, auto-bench) | Victoria 3 feed |
| [Refusal note](#refusal-note) | Feedback | Stable | HUD (End turn, focus), `CharacterWindow`, `RefiningWindow`, `TalismanScreen`, `BeastsWindow`, `MarketWindow` | — |
| [Alert row](#alert-row) | Feedback | Stable | HUD Z1a | CK3, EU5 1.1, Victoria 3 #74 |
| [Map bubble](#map-bubble) | Navigation | Stable | HUD map (elements 30–32) | CK3 |
| [Status chip](#status-chip) | Data display | Stable | `FightScreen` dark-tile buff/debuff pips | PoE buff bar |
| [Stat bar](#stat-bar) | Data display | Stable | `FightScreen`, HUD cultivation bar | — |
| [Loadout icon](#loadout-icon) | Data display | Stable | `FightScreen` (nodes, wards, items, talismans) | Auto-battler loadouts |
| [Formation diagram](#formation-diagram) | Data display | Stable | `FightScreen`, `CharacterWindow` Combat tab (`DiagramEditor`) | PoE 2 gem linking |
| [Log list](#log-list) | Data display | Stable | `FightScreen` log, future news and journal | — |
| [Playback bar](#playback-bar) | Input | Stable | `FightScreen` | — |
| [Inspect mode](#inspect-mode) | Input (gamepad) | Draft | `FightScreen`, `RefiningWindow`, `TalismanScreen`, `AuctionHouse`, any dense full screen | — |
| [Decision window](#decision-window) | Modal | Stable | Sect join/leave, breakthrough, bonds, `TalismanScreen` *Phù Bảo* sealing, `BeastsWindow` Natal/Evolution | CK3 decisions |
| [Notification settings](#notification-settings) | Settings | Draft | `GameMenu` Settings | Victoria 3 #74, EU5 1.1 |
| [Outliner](#outliner) | Navigation | Stable | HUD Z2 (`ADR-0007`) | Victoria 3, CK3 |
| [Map modes](#map-modes) | Navigation | Stable | HUD Z4 | EU5, Victoria 3 lenses |
| [Top bar resource](#top-bar-resource) | Data display | Stable | HUD Z1 (`ResourceBox`) | CK3, Victoria 3 |
| [Searchable list](#searchable-list) | Data display | Stable | `PlacesWindow`, `InventoryWindow`, `WikiWindow`, `MarketWindow`, `RefiningWindow`, `TalismanScreen`, `BeastsWindow` | Victoria 3, PoE stash |
| [Item tooltip](#item-tooltip) | Overlay | Stable | `InventoryWindow`, `MarketWindow`, `BarterWindow`, `RefiningWindow`, `TalismanScreen`, `CharacterWindow` gear | Path of Exile |
| [Tree view](#tree-view) | Data display | Stable | `DaoDoScreen`, `DiagramEditor` | Path of Exile, Path of Building |
| [Tab bar](#tab-bar) | Navigation | Stable | `CharacterWindow` (self & NPC), `RefiningWindow`, `TalismanScreen` (`NP-2`), `BeastsWindow`, `MarketWindow`, `BarterWindow` | — |
| [Wood ground and parchment inset](#wood-ground-and-parchment-inset) | Layout | Stable | Every illustrated window (`Illustrated.ground`, `Illustrated.inset`, `GameWindow.section_in`) | Rosewood theme |
| [Hero painting](#hero-painting) | Data display | Stable | `SectWindow`, `AbodeScreen`, `GameMenu` | — |
| [Portrait frame and round medallion](#portrait-frame-and-round-medallion) | Data display | Stable | `CharacterWindow` (self & NPC), `SectWindow`, `RelationshipsWindow`, `RankingsWindow`, `BeastsWindow`, `AuctionHouse` | — |
| [Icon tile](#icon-tile) | Data display | Stable | `CharacterWindow`, `SectWindow`, `AbodeScreen`, `WikiWindow` | — |
| [Slot card](#slot-card) | Data display | Stable | `CharacterWindow` công pháp slots | — |
| [Trait icon](#trait-icon) | Data display | Stable | `CharacterWindow` (self & NPC), `WikiWindow` | CK3 trait row |
| [Person card](#person-card) | Data display | Stable | `RelationshipsWindow` | CK3 |
| [Podium](#podium) | Data display | Stable | `RankingsWindow` | — |
| [Rarity-framed item tile](#rarity-framed-item-tile) | Data display | Stable | `InventoryWindow`, `MarketWindow`, `BarterWindow`, `RefiningWindow`, `TalismanScreen`, `BeastsWindow` | Path of Exile |
| [Node card](#node-card) | Overlay | Stable | `DaoDoScreen` hover card | Path of Exile |
| [Automation toggle](#automation-toggle) | Input | Draft | Herb fields, abode upkeep, sect chores | EU5 |
| [Window sizes](#window-sizes) | Layout | Stable | Every window and full screen (`ui_windows.json`) | CK3, EU5 |
| [Bulk quantity stepper](#bulk-quantity-stepper) | Input | Draft | `RefiningWindow` (full-row), `MarketWindow` & `BarterWindow` (compact cluster) | PoE bench, Victoria 3 |
| [Segmented odds bar](#segmented-odds-bar) | Data display | Draft | `RefiningWindow`, future Brewing & Talisman grade odds | — |
| [Craft outcome card](#craft-outcome-card) | Modal / Feedback | Draft | `RefiningWindow`, future Brewing & Talisman crafting | — |
| [Multi-material substrate and catalyst slot picker](#multi-material-substrate-and-catalyst-slot-picker) | Input | Draft | `TalismanScreen` (`NP-1`), `RefiningWindow`, future Alchemy | — |
| [Safety latch toggle](#safety-latch-toggle) | Input | Draft | `TalismanScreen` (`NP-3a`) Fight Prep *Phù Bảo* latch | — |
| [Escrow chip](#escrow-chip) | Data display | Draft | `TalismanScreen` (`NP-3b`) sealing job, `MarketWindow` / `AuctionHouse` escrow | — |
| [Inline warning banner](#inline-warning-banner) | Feedback | Draft | `TalismanScreen` (`NP-5`), `RefiningWindow`, `MarketWindow`, `BeastsWindow` | — |
| [Multi-item value picker](#multi-item-value-picker) | Modal / Input | Draft | `BeastsWindow` (`Advance Realm` / `Devouring Evolution`), reusable in Alchemy & Refining | — |
| [Budget-coupled quantity slider](#budget-coupled-quantity-slider) | Input | Draft | `BeastsWindow` Tab 2 swarm deployment (`B_swarm`) | — |
| [Priority-ordered roster row](#priority-ordered-roster-row) | Input | Draft | `BeastsWindow` Tab 2 colony priority, slot order editors | WCAG drag alternative |
| [State pill](#state-pill) | Data display | Draft | `BeastsWindow`, `MarketWindow`, `BarterWindow`, `InventoryWindow`, `RelationshipsWindow`, `CharacterWindow` | `Person card` badges |
| [Two-sided barter tray and live fairness meter](#two-sided-barter-tray-and-live-fairness-meter) | Input / Data display | Draft | `BarterWindow` (`market-window.md`) | Grand-strategy trade |
| [Turn-stepped English auction floor](#turn-stepped-english-auction-floor) | Layout / Input | Draft | `AuctionHouse` (`market-window.md`) | — |
| [Inline claim pill and non-decaying claim box inset](#inline-claim-pill-and-non-decaying-claim-box-inset) | Feedback / Container | Draft | `MarketWindow` (`M2` + `M2c`) | — |
| [Paged modal](#paged-modal) | Modal / Navigation | Stable | `GameMenu` (Menu / Save / Load / Settings) | Standard UI |
| [Save row](#save-row) | Data display / Input | Stable | `GameMenu` Save & Load pages (`ADR-0011`) | Standard UI |
| [Setting row](#setting-row) | Settings | Stable | `GameMenu` Settings page | Standard UI |
| [Illustrated index and entry header](#illustrated-index-and-entry-header) | Layout | Stable | `WikiWindow` (`W2` + `W3a` Contents) | CK3 encyclopedia |
| [Portrait banner row](#portrait-banner-row) | Layout | Stable | `SectWindow`, `CharacterWindow` (self & NPC), `BeastsWindow` | Grand-strategy character headers |
| [Icon entry card](#icon-entry-card) | Data display | Stable | `CodexWindow`, `QuestsWindow`, `WayGraphView` switcher, `BeastsWindow`, `AbodeScreen` plots | Victoria 3, CK3 |
| [Responsive stat strip](#responsive-stat-strip) | Data display | Stable | `ProvinceWindow`, `SectWindow`, `CharacterWindow` Combat, `AbodeScreen`, `EconomyWindow`, `BeastsWindow` | Victoria 3 KPI bars |
| [Dao Way badge & card](#dao-way-badge--card) | Data display | Stable | `WayGlimpseModal`, `WayGraphView` switcher & header, `DaoDoScreen`, Event Card Way tags | Path of Exile keystone medallions |

---

## Patterns

### Standard Control Patterns

#### Button (Primary / Secondary / Destructive / Link)
**Category**: Standard Control · **Status**: Stable · **Used in**: every window, HUD, modal

**Description**: Four explicit button tiers so visual weight always signals consequence and never confuses information with actions (folds in the 2026-11-24 weak-point pass #13).

**Specification**:
- **Primary (`CommitButton`)**: gold or cinnabar `#84191B` plaque with bone `#E8D9B5` text (`7.0:1`). At most **one per window or modal** — the single main decision (`End turn`, `Forge Artifact`, `Confirm Seal`, `Attempt breakthrough`). Cinnabar `#84191B` is reserved strictly for main commits on dark wood/modals, never as text on wood.
- **Secondary**: carved rosewood plaque (`#2A1A12`) with `#C9A25A` antique-brass rim and bone `#E8D9B5` text (`12.0:1`). Standard actions (`Pin`, `Relations`, `Auto-Fill`, `Cancel`, toolbar actions).
- **Destructive**: secondary plaque on first press that **always** routes through [Confirm in place](#confirm-in-place) (Cancel-first focus) or a [Decision window](#decision-window) before committing (`Sever & Release`, `Discard / Relinquish`, `Delete Save`, `Declare enmity`).
- **Link (`TextButton`)**: inline underlined/chevron text (`Label ›`), styled per [Link styles](#link-styles) (`paper` or `wood` variant); opens another window or wiki entry with zero button plaque chrome.
- Minimum hit target **`>= 32 × 32` layout px** (text rows padded to `32 px`); body text `>= 16 px`; absorbs `+40%` `en_PSEUDO` expansion by wrapping or growing horizontally within `HFlowContainer`.

**States**:
| State | Visual | Interaction |
|---|---|---|
| **Default** | Tier plaque (`CommitButton`, wood+brass, or underlined `TextButton`) | Click, `Enter`/`Space`, Gamepad `A` |
| **Hover** | Brass rim lightens over `80 ms` (`0 ms` RM); `TextButton` underlines | Shows tooltip via `TooltipLayer` if registered |
| **Focused** | Double focus ring (`>= 3.0:1` on both wood and parchment) | Receives keyboard `Enter`/`Space` and Gamepad `A` |
| **Pressed** | `1 px` recessed offset via `Control.offset_transform_*` (container-safe, Godot 4.7) | Fires action on release |
| **Disabled** | Flat faint outline with muted readable ink/bone text (`>= 4.5:1` where readable reason appears), **never** a dimmed live plaque; shows reason in tooltip & accessible name | Focusable (`focus_mode = FOCUS_ALL` when disabled reason must be read via keyboard/SR); activation does nothing or shows `Refusal note` |

**Accessibility**: `Button` role exposed automatically via AccessKit; `accessibility_name` states action verb + target (and `": <reason>"` when disabled); `16 px` floor; keyboard `Enter`/`Space` and Gamepad `A`.

**Implementation notes**: Styled by `RosewoodTheme` (`src/ui/theme/rosewood_theme.gd`) and `GameWindow.action_button()` (`src/ui/windows/game_window.gd`). All labels resolved via dependency-injected `loc.t()`. Register tooltips exclusively via `TooltipLayer.set_tip(btn, tip)`; never set `btn.tooltip_text`.

**When to use**: any clickable command or navigation link. **When NOT to use**: static readouts or non-interactive badges (information never looks like a button).

---

#### Toggle
**Category**: Standard Control · **Status**: Draft · **Used in**: `GameMenu` Settings, HUD `Borders`, `Plain / Graded`, `RefiningWindow` (`Unbound / Personal`)

**Description**: Standard binary on/off or two-option state switch for preferences and mode flags.

**Specification**:
- Uses `CheckButton` (boolean switch with explicit visible state word `"On"` / `"Off"` beside the track) or paired mutually exclusive toggle `Button`s (`toggle_mode = true`, `button_pressed`) for two-value mode switches (`Plain / Graded`, `Unbound Tradeable / Personal Soul-Imprint`).
- Hit target `>= 32 × 32` layout px; state is **never** colour-only (track thumb position + checkmark/pip + visible `"On"`/`"Off"` or active label).
- Changes apply immediately for view/settings toggles (saving to `PlayerSettings` on Settings close/apply) or recompute read-only previews immediately without mutating `GameSession`.

**States**:
| State | Visual | Interaction |
|---|---|---|
| **Off (Default)** | Dark recessed track, left thumb, muted brass rim, `"Off"` label | Click, `Space`/`Enter`, Gamepad `A` toggles On |
| **On (Checked)** | Jade/brass lit track (`>= 3.0:1`), right thumb + `✓` mark, `"On"` label | Click, `Space`/`Enter`, Gamepad `A` toggles Off |
| **Hover** | Rim highlights (`80 ms`, `0 ms` RM) | Tooltip via `TooltipLayer` |
| **Focused** | Double focus ring (`>= 3.0:1`) | Keyboard / D-pad operable |
| **Disabled** | Flat faint outline, thumb locked, tooltip names reason | Non-interactive; remains focusable when explaining a lock |

**Accessibility**: AccessKit exposes toggle/checkbox state (`checked` / `unchecked`) plus `accessibility_name` (`"<Label>, On"` / `"<Label>, Off"`). Changes affecting a panel preview announce via `AccessibilityServer.LIVE_POLITE`.

**Implementation notes**: Godot `CheckButton` or `Button` (`toggle_mode = true`) styled by `RosewoodTheme`. Never use `Toggled` to mutate `WorldDB` directly; route gameplay mode changes through preview state or `GameSession` actions. Labels via `loc.t()`.

**When to use**: binary settings, view filters, and reversible mode flags. **When NOT to use**: high-risk opt-in combat guards (use [Safety latch toggle](#safety-latch-toggle)) or multi-season delegation (use [Automation toggle](#automation-toggle)).

---

#### Slider
**Category**: Standard Control · **Status**: Draft · **Used in**: `GameMenu` Settings (UI scale `75–150%`, 4 audio buses `0–100%`, brightness, tooltip timing `0–3 s`), `BeastsWindow`

**Description**: Continuous or stepped bounded numeric control (`HSlider`) always paired with a live printed value.

**Specification**:
- Horizontal brass-rimmed track over recessed `#1B120C` trough with a `>= 24 × 32` layout px grabber hit target and a live numeric readout beside it (`loc.fmt.*` formatted with units: `"100%"`, `"0.3 s"`, `"80%"`).
- Keyboard: `← / →` step by `step` (fine), `Shift + ← / →` or `PageUp / PageDown` step by `10 × step` (coarse), `Home / End` jump to `min_value` / `max_value`.
- Gamepad: standardized **enter-edit** flow — focus slider with `D-Pad`, press `A` to enter edit mode (lit rim), `D-Pad ← / →` to step, `B` or `A` to exit edit mode so `D-Pad` resumes spatial navigation.

**States**:
| State | Visual | Interaction |
|---|---|---|
| **Default** | Recessed trough, filled track, brass grabber, printed value | Click track, drag grabber, keyboard/gamepad step |
| **Hover** | Grabber brightens (`80 ms`, `0 ms` RM) | Tooltip shows range & default |
| **Focused** | Double focus ring around track + grabber | `←/→`, `Home/End`, Gamepad `A` to edit |
| **Dragging / Editing** | Grabber enlarged / active rim, value updates live | Immediate preview (audio test blip throttled `>= 150 ms`) |
| **Disabled** | Flat dimmed track and grabber; tooltip explains why | Non-interactive |

**Accessibility**: AccessKit `SLIDER` role with `min`, `max`, `step`, and formatted current value (`"UI Scale, 100 percent"`). Never relies on bar fill without printed number.

**Implementation notes**: Godot `HSlider` paired with a `Label` (or `SpinBox` for exact entry). Disable mouse-wheel scroll capture when inside a scrolling `ScrollContainer` (`scrollable = false`) unless explicitly focused, preventing accidental setting drift while scrolling Settings.

**When to use**: bounded numeric preferences and continuous allocations. **When NOT to use**: 2–5 discrete named options (use [Dropdown / Select](#dropdown--select) or radio toggles) or multi-preset pool budgets (use [Budget-coupled quantity slider](#budget-coupled-quantity-slider)).

---

#### Dropdown / Select
**Category**: Standard Control · **Status**: Draft · **Used in**: `GameMenu` Settings (locale selector, tooltip lock mode, End turn input mode), compact category/sort filters

**Description**: Compact single-selection menu (`OptionButton` / `PopupMenu`) for choosing one option from 3+ mutually exclusive values.

**Specification**:
- Closed button (`>= 32 px` tall, `>= 16 px` text) displays the current option and a `▾` chevron; clicking or pressing `Enter`/`Space`/Gamepad `A` opens the option list.
- Keyboard inside open popup: `↑ / ↓` step options, `Home / End` jump ends, `Enter` selects and closes, `Esc` closes without changing and returns focus to the button.
- **`ADR-0005` high-`CanvasLayer` popup contract**: embedded engine popups (`OptionButton`, `PopupMenu`, embedded `Window`) draw on the viewport popup layer above normal Controls; any screen hosting an `OptionButton` must ensure `TooltipLayer` sits on a higher `CanvasLayer` (or suppresses/closes active tooltips via `TooltipLayer.close_all()` on popup open) so tooltips never render behind a popup and built-in `PopupMenu.set_item_tooltip()` is never used.
- For locale selection, options are populated strictly from the single `enabled_locales` SSOT (`assets/data/l10n_config.json`, `ADR-0010`), never duplicated in `ui_windows.json`.

**States**:
| State | Visual | Interaction |
|---|---|---|
| **Closed (Default)** | Wood plaque + current value + `▾` | Click / `Enter` / `A` opens popup |
| **Hover / Focused** | Brass hover light / double focus ring | `TooltipLayer` shows option summary |
| **Open (Expanded)** | Framed parchment/wood popup list; current item marked `✓`; `▴` chevron | `↑/↓`, click, `Enter` selects; `Esc`/click-outside cancels |
| **Disabled** | Flat faint outline + muted text; tooltip names reason (e.g., `"Not while the season resolves."` during `BackgroundCall`) | Non-interactive |

**Accessibility**: AccessKit announces `COMBO_BOX` / `MENU_ITEM` roles, current selection, and expanded/collapsed state; each option fits `+40%` `en_PSEUDO` text without clipping.

**Implementation notes**: Godot `OptionButton` (`get_popup()` styled by `RosewoodTheme`). Never call `PopupMenu.set_item_tooltip()` (`ui_no_builtin_tooltips_test.gd` bans it per `ADR-0005`). Guard live locale switches against active `BackgroundCall` (`loc.t("err.busy.season_resolving")`).

**When to use**: 3–12 mutually exclusive choices where space does not allow inline chips. **When NOT to use**: 2 choices (use [Toggle](#toggle)), long searchable lists (use [Searchable list](#searchable-list)), or primary screen pages (use [Tab bar](#tab-bar)).

---

#### Input field
**Category**: Standard Control · **Status**: Stable · **Used in**: `Searchable list`, `GameMenu` Save slot name, `MarketWindow` / `BarterWindow` / `AuctionHouse` amounts, `BeastsWindow` nickname

**Description**: Single-line text (`LineEdit`) and numeric (`SpinBox`) entry fields safe for Vietnamese IME composition and hotkey suppression (`ADR-0010`).

**Specification**:
- Minimum height `>= 32` layout px, `>= 16 px` text, recessed `#1B120C` or parchment-bordered field with high-contrast ink/bone text (`>= 4.5:1`) and visible placeholder (`>= 4.5:1` or labelled above the field).
- **Vietnamese IME & Hotkey Guard (`ADR-0010`)**: `InputGuards.is_text_input_active()` checks `LineEdit`/`TextEdit` focus **and** guards `DisplayServer.ime_get_text()` / `DisplayServer.ime_get_selection()` behind `if DisplayServer.has_feature(DisplayServer.FEATURE_IME):` (preventing headless CI engine errors). While active, **all** single-letter window hotkeys (`C`, `I`, `V`, `Q`, `B`, `F`, etc.) are silenced.
- **First-`Esc` blur/cancel**: pressing `Esc` while editing cancels active IME composition or blurs the field first without closing the hosting window (`EscRouter` layer).
- **Text normalization (`ADR-0010`)**: save slot names normalize via `TextNorm.safe_slot_stem(text, 64)` (NFC + diacritic fold + Windows DOS device defense); search queries fold via `TextNorm.fold()`; player nicknames normalize via `TextNorm.to_nfc()` capped at field character limit.
- **`SpinBox` numeric rules**: displays stepped `−` / `+` buttons (`>= 32 × 32` px), enforces `[min, max]` clamping on commit/blur, uses `context_menu_enabled = false` (matching right-click no-op rule), and supports Gamepad `A` enter-edit / `D-Pad` step / `B` exit-edit.

**States**:
| State | Visual | Interaction |
|---|---|---|
| **Empty (Placeholder)** | Recessed input box with muted placeholder or external label | Click, `Tab`, or `Ctrl+F` focuses |
| **Focused / Editing** | Lit brass border + double focus ring + caret; IME preedit underline when composing | Typing, paste, `Enter` submits, first `Esc` cancels IME / blurs |
| **Valid / Filled** | Text/number shown; optional clear `×` button (`>= 32 × 32` px) on search fields | Live filter or value update |
| **Invalid / Clamped** | Cinnabar/amber border + inline error message below (`LIVE_ASSERTIVE`) | Prevents invalid commit; explains rule |
| **Disabled / Read-only** | Flat muted border, non-editable text | Focusable for screen-reader reading; no mutation |

**Accessibility**: Explicit `accessibility_name` (and paired visible label — never placeholder-only); `LineEdit.context_menu_enabled = false`; invalid feedback announced via `AccessibilityServer.LIVE_ASSERTIVE`.

**Implementation notes**: Godot `LineEdit` / `SpinBox` (`get_line_edit().context_menu_enabled = false`). Always check `DisplayServer.has_feature(DisplayServer.FEATURE_IME)` before calling `ime_get_text()` / `ime_get_selection()`. Never call `WorldDB` for folding — use Foundation `TextNorm`.

**When to use**: search filtering, naming saves/beasts, and exact custom numbers (bids, boot, quantities). **When NOT to use**: choosing from a small closed set (use [Dropdown / Select](#dropdown--select) or [Inline chooser](#inline-chooser)).

---

#### Scroll container
**Category**: Standard Control · **Status**: Stable · **Used in**: every `GameWindow` (`scroll` and `_side_scroll`), `FullScreenHost` columns

**Description**: Vertical-only scrollable body that never expands a window past its width share and signals overflow via a styled antique-brass scrollbar (superseding the retired 2026-11-24 `ScrollCue` dark fade + `▾` overlay per `game_window.gd:74-79`).

**Specification**:
- **Zero horizontal scrollbars**: both main `scroll` and pinned `_side_scroll` MUST set `horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER` — **never** `SCROLL_MODE_DISABLED` (which propagates child minimum widths upward and widens the window over the map). *(Implementation drift flagged: `src/ui/windows/game_window.gd:67` currently sets `_side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED` and must be upgraded to `SCROLL_MODE_SHOW_NEVER`.)*
- **Overflow indicator**: uses the Rosewood theme's styled **antique-brass vertical scrollbar** (`vertical_scroll_mode = SCROLL_MODE_AUTO`). The older `ScrollCue` bottom dark fade + `▾` chevron is **retired** because dimming bottom lines reduced legibility (`game_window.gd:74-79`).
- **Content wrapping**: children use `SIZE_EXPAND_FILL`, `HFlowContainer`, and `TextServer.AUTOWRAP_WORD_SMART` so `+40%` `en_PSEUDO` text wraps vertically rather than clipping horizontally.
- **Input**: mouse wheel, scrollbar drag, `↑ / ↓`, `PgUp / PgDn`, `Home / End`, and Gamepad Right Stick; `follow_focus = true` keeps keyboard/D-pad focused rows scrolled into view.

**States**:
| State | Visual | Interaction |
|---|---|---|
| **Fits (no overflow)** | Vertical scrollbar hidden; full width available | Static |
| **Overflowing** | Styled antique-brass vertical scrollbar visible (`>= 12 px` grabber) | Wheel, drag, keys, Right Stick, `follow_focus` |
| **At top / bottom** | Grabber flush at track end; no bounce or overscroll rubber-banding | Stops cleanly |
| **Scrolling (Hover / Drag)** | Grabber brightens (`80 ms`, `0 ms` RM) | Smooth scroll (`0 ms` instant under reduced motion) |

**Accessibility**: `follow_focus = true` ensures keyboard/D-pad focus is never hidden off-screen; scrollbar never covers interactive hit targets (pad content right margin when scrollbar is present).

**Implementation notes**: Built into `GameWindow` (`src/ui/windows/game_window.gd:52-82`). Remember scroll `scroll_vertical` per window kind in `WindowHost` when reopening.

**When to use**: every panel body or side pane whose content can exceed `1280 × 720` height or `+40%` localized length. **When NOT to use**: sticky headers, pinned action bars, or fixed HUD strips.

---

#### List item
**Category**: Standard Control · **Status**: Stable · **Used in**: `PlacesWindow`, `InventoryWindow`, `MarketWindow`, `TalismanScreen`, `RefiningWindow`, `BeastsWindow`, `CharacterWindow` Interact verbs

**Description**: Standard full-width interactive row inside a vertical list or table.

**Specification**:
- Minimum height **`>= 32` layout px** (`40–64 px` when hosting an icon tile or two-line wrapped detail).
- Text wraps (`AUTOWRAP_WORD_SMART`) or elides names only — **numbers, prices, and refusal reasons never truncate**.
- Contains at most one primary click/select action on the row itself; secondary inline controls (e.g., `[↑]/[↓]`, steppers) remain separate focusable buttons inside the row (`Tab` / `D-Pad` reachable).

**States**:
| State | Visual | Interaction |
|---|---|---|
| **Default** | Parchment/wood row ground, subtle divider | Click / `Enter` / `A` selects or activates |
| **Hover** | Subtle warm tint + lit left/frame accent (`80 ms`, `0 ms` RM) | Tooltip via `TooltipLayer` |
| **Focused** | Double focus ring (`>= 3.0:1`) | `↑/↓` move between rows; `Q`/`F2`/`Y` opens tooltip |
| **Selected** | Lit brass border + `▸` / active indicator (never hue alone) | Populates paired detail/side pane |
| **Dimmed (Search non-match)** | Reduced contrast/opacity (`Searchable list` highlight-in-place) | Still focusable/readable |
| **Disabled / Locked** | Muted text + inline reason + `LockBadge` (`16 px`) when event-locked | Focusable so keyboard/SR reads why; activation no-op |

**Accessibility**: Complete accessible name concatenating item/subject name, key value, selected state, and disabled reason (`"Hỏa Cầu Phù, Common, owned 3, selected"`).

**Implementation notes**: Prefer custom `PanelContainer` + `Button`/`HBoxContainer` rows over `ItemList` when rows hold badges or steppers; when `ItemList` is used, disable built-in tooltips via `set_item_tooltip_enabled(i, false)` and attach a `Callable(local_pos)` tip via `TooltipLayer.set_tip()` (`ADR-0005`).

**When to use**: scannable collections of items, people, places, recipes, or verbs. **When NOT to use**: 2D visual card grids (use [Grid item](#grid-item)).

---

#### Grid item
**Category**: Standard Control · **Status**: Stable · **Used in**: `CharacterWindow` (Thiên phú/Vitals tiles, Công pháp cards), `RelationshipsWindow` (`Person card`), `SectWindow`, `InventoryWindow`

**Description**: Compact card or tile arranged in a 2D `GridContainer` or `HFlowContainer` with predictable row-major keyboard and D-pad navigation.

**Specification**:
- Fixed column count above `compact_width` (`1500` layout px) folding cleanly to fewer columns (or 1 column) below `1500` px without horizontal scroll.
- Hit target `>= 40 × 40` px for icon tiles and `>= 120 × 72` px for slot/person cards.
- Arrow keys and Gamepad `D-Pad` navigate spatially in 2D (`↑/↓/←/→`), while `Tab`/`Shift+Tab` traverses in row-major visual reading order.

**States**:
| State | Visual | Interaction |
|---|---|---|
| **Default** | Recessed parchment or dark tile frame | Click / `Enter` / `A` activates or selects |
| **Hover** | Lit brass rim (`80 ms`, `0 ms` RM) | Opens `TooltipLayer` |
| **Focused** | Double focus ring (`>= 3.0:1`) | `Q`/`F2`/`Y` opens tooltip; arrows move spatially |
| **Selected / Active** | Lit gilt/brass frame + corner check/marker | Indicates active selection |
| **Empty / Disabled** | Recessed empty frame (`"Empty"` / `"none"`) or flat muted outline | Focusable with explanatory accessible name |

**Accessibility**: Row-major `Tab` order; explicit `accessibility_name` combining label, value, and status; never relies on hover alone.

**Implementation notes**: Use Godot `GridContainer` (updating `columns` on compact fold) or `HFlowContainer`. Wire explicit `focus_neighbor_*` if irregular spans exist so D-pad navigation never dead-ends.

**When to use**: 3–12+ comparable cards, talent tiles, loadout slots, or item icon grids. **When NOT to use**: dense multi-column numeric comparisons (use [List item](#list-item) / [Searchable list](#searchable-list)).

---

#### Progress bar
**Category**: Standard Control · **Status**: Stable · **Used in**: `CharacterWindow` (cultivation, linh căn purity), `BeastsWindow` (loyalty, lifespan, `B_swarm` load), `RefiningWindow` (material mass `V_struct`), `TalismanScreen`

**Description**: Bounded fill bar showing progress toward a threshold, capacity, or target value — always paired with printed numbers/words (extends and generalizes [Stat bar](#stat-bar) beyond combat pools).

**Specification**:
- Recessed dark trough (`#1B120C` / `#2A1A12`) so the fill always meets `>= 3.0:1` non-text contrast on both wood and parchment surfaces.
- Always accompanied by a visible label and printed value (`"1,240 / 2,000 (62%)"`, `"Full"`, `"38 / 40"`), formatted via `loc.fmt.*`.
- Supports optional **threshold ticks** (e.g., loyalty `30`/`60`, `min_mass`), **locked/reserved segment** (hatched), **clamped/capped marker** (`"Full"` / `"Overload"`), and **indeterminate/busy** subtle static shimmer (replaced by static `"Appraising…"` / `"Resolving…"` text under reduced motion).

**States**:
| State | Visual | Interaction |
|---|---|---|
| **Empty (`0%`)** | Recessed trough + `"0 / Max (0%)"` | Tooltip shows `Breakdown` |
| **Partial (`1–99%`)** | Proportional fill + printed value + optional threshold ticks | Eases over `120 ms` (fight) / `500 ms` (cultivation) or `0 ms` on window open & reduced motion |
| **Full / Clamped (`100%`)** | Full fill + `"Full"` / cap badge | Tooltip explains cap / next step (e.g., Bottleneck) |
| **Warning / Overload** | Amber `#6E4600` (parchment) / `#E0A040` (wood) or cinnabar fill + `⚠` / `⌛` glyph | Announces threshold crossing when relevant |
| **Indeterminate (Busy)** | Animated subtle sweep (`0 ms` static label under reduced motion) | Non-interactive while job runs |

**Accessibility**: Exposes `PROGRESS_BAR` role and formatted text value (`"Cultivation 62 percent, 1,240 of 2,000"`); threshold states always include text/glyph backups.

**Implementation notes**: Godot `ProgressBar` or custom recessed `PanelContainer` fill bar; never animate bars on initial window open in dense info panels (`character-sheet.md:289`, `person.md`).

**When to use**: cultivation progress, material targets, capacity meters, loyalty/lifespan gauges. **When NOT to use**: multi-tier probability splits (use [Segmented odds bar](#segmented-odds-bar)) or plain integer counts without a target.

---

#### Escape / Cancel
**Category**: Navigation · **Status**: Stable · **Used in**: every screen (`src/ui/hud/esc_router.gd`, `ADR-0005`)

**Description**: Single deterministic `Esc` (and Gamepad `B`) unwind contract so every press peels back **exactly one layer**, is consumed, and never accidentally quits the game.

**Specification**:
- Routed centrally through pure `EscRouter.pick(state)` (`src/ui/hud/esc_router.gd:17-46`), which resolves **focused surface first**, then the **ranked unwind stack**:
  1. **Active fight (`in_fight`)**: opens Fight Settings only (never exits mid-fight).
  2. **Covering modal (`modal_open`)**: closes/cancels the topmost covering modal (rebind capture, `Decision window`, `GameMenu`, Focus Comparison, keep/discard prompt — **except** while a save/load `BackgroundCall` job is busy, where `Esc` is consumed with `loc.t("err.busy.season_resolving")`).
  3. **Active IME / focused text field (`InputGuards.is_text_input_active()`)**: cancels IME composition or blurs the `LineEdit`/`SpinBox` on the first press.
  4. **Focused tooltip (`focus == "tooltip"`)**: closes the topmost locked tooltip level and returns focus to the previous level or source control (tooltip-first before closing its host panel).
  5. **Host-panel internal transient state** (when `focus` is inside a panel/screen): closes any remaining open tooltip (`tooltip_open`) → collapses open `Inline chooser` / `Claim Box` inset / disarms `Confirm in place` → dismisses non-blocking `Craft outcome card` → closes the focused Z6 panel (`panel` / `places`) or Z7 window (`z7` / minimizes blocking `card`) and returns focus to its opener.
  6. **Ranked fallback (focus on map / Z1–Z5 / none)**: dismiss breakthrough `banner` → disarm End Turn `confirm` → close open `tooltip_open` → `stop` a running multi-season command → minimize/close `z7_open` → close `panel_open` → close `places_open` → open `GameMenu` (`menu`).
- Persistent inline controls (e.g., radio groups that are part of the form body) are **never** on the `Esc` stack.

**States**:
- **Single-step consume**: every `Esc` / Gamepad `B` press performs exactly one action and calls `get_viewport().set_input_as_handled()`.
- **Busy lock**: while a blocking save/load or season job resolves (`BackgroundCall`), `Esc` does not close or cancel the job (only latches Stop for multi-season runs).

**Accessibility**: Predictable single-layer back-out; always restores keyboard focus to the exact opener (or `TooltipLayer.fallback_focus` if the opener was destroyed).

**Implementation notes**: Keep `EscRouter` pure `RefCounted` (`src/ui/hud/esc_router.gd`) so every branch is unit-tested headless without a scene tree. Gamepad `B` maps to the same router (with multi-season `stop` priority while running).

**When to use**: every screen, panel, modal, tooltip, and inline sub-flow. **When NOT to use**: never bind `Esc` to quit-to-desktop or skip confirmation dialogs.

---

### Core Overlay, Data & Navigation Patterns

#### Nested lockable tooltip
**Category**: Overlay · **Status**: Stable · **Used in**: every screen (`ADR-0005`)

**Description**: The game's own tooltip layer (`TooltipLayer` + pure `TooltipChain`). Hovering a source opens a tooltip; a highlighted word inside it opens the next level; the chain locks so the player can read and traverse nested concepts.

**Specification**:
- Opens after `tooltip_delay` (`0.3 s`, setting `0–2 s`); closes after `tooltip_close_grace` (`0.3 s`, setting `0.3–2 s`) off the source and chain; locks after `tooltip_lock_delay` (`1.0 s`, setting `0.5–3 s`) of rest, on middle click, or on click inside (lock modes configurable in Settings).
- One chain at a time; at most `tooltip_depth_max` (`5`) levels; a word at level 5 opens the wiki. From level 3, a **breadcrumb** at the top of the newest level names the chain (`"Spirit stones › Spiritual qi › Cultivation base"`), and clicking a crumb closes levels above it.
- **Forgiving corridor** (CK3 Mouse Tendency, Victoria 3 #74): while the pointer moves from a source toward its open tooltip, nothing crossed en route opens a competing tooltip.
- **Visible lock timer**: a thin bar along the tooltip's top edge fills during `tooltip_lock_delay`, then shows the lock mark; first-use tooltips show the footer hint `"Middle-click or rest to pin"` (teach where it is used; rereadable in Wiki `term:tooltip_pinning`).
- **Keyboard & Gamepad**: InputMap action `tooltip_open` (default `Q` / `F2`, rebindable) opens the focused element's tooltip locked with focus inside; `Tab` wraps through highlighted `LinkButton`s; `Enter` opens a word; `Esc` closes one level via `EscRouter.pick()` (`focus == "tooltip"` first, `tooltip_open` in ranked list) and returns focus. Gamepad: `Y` opens, `A` opens a word, `B` closes one level.
- **Content**: title (`16 px`), key fact, one-line summary, then [Breakdown](#breakdown) (`14 px` detail). Highlighted words follow [Link styles](#link-styles).
- **Lifecycle & busy guard**: a season change or covering window calls `TooltipLayer.close_all()`; clicking outside a locked chain closes it and consumes the click. **`TooltipLayer.busy` is a host-owned `Callable` (`func() -> bool`)** wired by `MapScreen` to the active `BackgroundCall` guard — while it returns `true`, `TooltipLayer` calls zero tip `Callable`s (screens **never** assign a `bool` to `TooltipLayer.busy`).
- **High-`CanvasLayer` popup rule (`ADR-0005`)**: when embedded engine popups (`OptionButton`, `PopupMenu`, embedded `Window`) exist, `TooltipLayer` runs on a high `CanvasLayer` (or closes on popup open) so tooltips never hide behind engine popups.

**States**:
- **Closed**: hidden, `0` views active.
- **Hovering (Unlocked)**: `fade in 60 ms` (`0 ms` RM); lock progress bar filling; closes after `tooltip_close_grace`.
- **Locked**: lock icon shown; interactive `LinkButton`s + `"Open in wiki"` focusable; persists until outside click, `Esc`, season change, or covering modal.
- **Cascading (Levels 2–5)**: chained right/left clamped to viewport (`TOP_BAR_SAFE_Y = 74.0`, cascading below `1450 px` viewport width); breadcrumb visible from level 3.
- **Busy (Suppressed)**: host `TooltipLayer.busy.call() == true` — open chain closed, new opens blocked.

**Accessibility**: Highlighted words are focusable `LinkButton`s inside `HFlowContainer` (never `RichTextLabel` meta links); every tooltip exposes `"Open in wiki"`; `16 px` title / `14 px` detail; keyboard `Q`/`F2` reaches every tooltip with zero hover-only info.

**Implementation notes**: Register every tooltip with `TooltipLayer.set_tip(control, tip)` (`src/ui/tooltip/tooltip_layer.gd`). For `ItemList`, call `set_item_tooltip_enabled(i, false)` and pass a `Callable(local_pos)` tip (handling `Vector2.INF` for keyboard opens). Keep all chain state in pure `RefCounted` `TooltipChain` driven by `dt`. Built-in Godot tooltip APIs (`Control.tooltip_text`, `set_item_tooltip`, `set_tab_tooltip`, `_make_custom_tooltip`) are banned and enforced by `ui_no_builtin_tooltips_test.gd`. Tip `Callable`s must run in `<= 1 ms` using cached view data.

**When to use**: any number, term, person, place, trait, or item needing explanation. **When NOT to use**: never Godot's built-in `tooltip_text`; never for actions (use a [Button](#button-primary--secondary--destructive--link)).

---

#### Link styles
**Category**: Data display · **Status**: Stable · **Used in**: every screen with tooltips

**Description**: Visual grammar distinguishing tooltipable/clickable text by entity kind (`design/ux/hud.md`, Tooltips: Link styles).

**Specification**: Always underlined, then styled by kind: **terms** in term colour (`#84191B` on paper / `#E88A78` on wood); **numbers with a Breakdown** bold; **people** bold in their relation colour; **places** italic; **items** regular weight in their rarity colour (`LinkStyle.style_of("item", rarity, surface)`); **sects** bold italic in the sect's colour. In a readout only the tooltipable span is styled. Buttons, bubbles, and icons keep their own chrome. Colours come from data (`ui_hud.json` `link_styles`) and Art Bible §4 (`>= 4.5:1` on both parchment `#E3D4AE`–`#D8C7A0` and wood `#2A1A12`–`#40291B`).

**States**:
- **Default**: underlined + kind weight/style/colour.
- **Hover / Focused**: full underline + subtle brightness shift (`80 ms`, `0 ms` RM) + double focus ring when focused.
- **Pressed**: activates tooltip word or opens linked window/wiki entry.

**Accessibility**: Underline + typographic weight/italic differentiation ensures links never rely on colour alone; `LinkButton` exposes link role and `accessibility_name`.

**Implementation notes**: Resolved via `LinkStyle` (`paper` vs `wood` surface variants — never use dark `paper` rarity hexes on dark `#1B120C` tiles or light `wood` hexes on parchment). All strings localized via `loc.t()`.

**When to use**: every tooltipable or navigable text span or number. **When NOT to use**: plaque buttons and icons.

---

#### Breakdown
**Category**: Data display · **Status**: Stable · **Used in**: tooltips, `FightScreen`, `CharacterWindow` (self & NPC), `RefiningWindow`, `TalismanScreen`, `BeastsWindow`, `MarketWindow`

**Description**: Every derived number explains itself as an ordered list of calculation steps (Architecture Principle 2, `ADR-0013`).

**Specification** (Victoria 3 breakdowns):
- **Total first** (`16 px`), then **base**, then contributions **sorted by magnitude**, each with its sign and words — never an icon alone (`"+30% Mộc purity"`, `"× 0.75 season left"`), each source a [Link style](#link-styles).
- Tiny contributions fold into `"Other (n)"` (expandable on click); where mathematical order matters (multipliers after additions, curves, clamps), steps keep rule order and sort within each additive/multiplicative group.
- Before an action, a **prediction line** shows the delta (`"After this: 12 → 15"`). Values changing by season may include an 8-season sparkline. Secondary lines use `14 px`.
- Combat hits list `evade → resistance → block → each ward shield → body shield → health` with damage-type history; heals show healing and healing taken.
- **Structured `ADR-0013` / `ADR-0005` contract**: UI renders strictly from structured **`Breakdown.to_dict().steps`** metadata (`op`, `label`, `value`, `after`, `lo`, `hi`, `bound_kind`, `clamped_side`, `pct`, honoring custom `step_label` over generic `"clamp"`), formatted through dependency-injected **`loc.fmt`** / `LocaleFormat` and `loc.t()`. Calling `Breakdown._fmt()`, `Breakdown.fmt()`, or plain-text `Breakdown.lines()` in `src/ui/` is **banned** (reserved for Debug Terminal `#36` and logs).
- **Per-refresh caching (`ADR-0006`)**: `StatSheet` and `Breakdown` dicts are built once per refresh (cached in non-serialized `GameSession._read_cache` keyed by `state_revision`), **never** rebuilt per hover frame.

**States**:
- **Default**: total + base + steps formatted for active locale.
- **Folded ("Other (n)")**: click / `Enter` expands minor contributors in place.
- **Clamped**: renders explicit clamp step (`lo`/`hi`, `bound_kind`, `clamped_side`) with localized cap reason.
- **With Prediction**: appends `"After this: <before> → <after>"` delta line.

**Accessibility**: `16 px` total / `14 px` step lines; `>= 4.5:1` contrast; signs (`+`/`−`/`×`) and words always accompany colours; screen reader traverses steps in logical order via focusable `LinkButton`s.

**Implementation notes**: Source class `src/core/math/breakdown.gd` (`ADR-0013`). `GameQuery` returns `Breakdown.to_dict()` copies inside the screen's read payload; `src/ui/` formats `steps` via `loc.fmt`.

**When to use**: any derived number the player might ask `"why?"` about. **When NOT to use**: plain raw counts with no rule behind them.

---

#### Side panel with history
**Category**: Navigation · **Status**: Stable · **Used in**: HUD Z6 (`CharacterWindow` self & NPC, `SectWindow`, `RelationshipsWindow`, `RankingsWindow`, `InventoryWindow`, `WikiWindow`, `MarketWindow`, `BarterWindow`, `BeastsWindow`, `PlacesWindow`)

**Description**: One panel at a time anchored left of the map while the map remains live on the right, with browser-like back/forward navigation.

**Specification**:
- Opens over `120 ms` fade + `2 px` settle (`motion_fast`, `0 ms` RM); closes in `80 ms` (`0 ms` RM).
- Opening a linked entity replaces the panel and pushes a history entry (`history_max = 20`; `Alt+← / Alt+→`, mouse `4 / 5`, frame `<` / `>` buttons). Opening a new entity after stepping Back drops forward entries.
- Each history entry stores `(kind, subject_id, section)`; on Back/Forward the host re-reads current state. A gone subject renders a clean read-only notice (`"This window's subject is gone."`) without skipping the entry or raising an error.
- Opening moves focus to the panel's primary focus target; closing returns focus to the opener (or Z5 End turn / Z2 button fallback). Each panel kind remembers its scroll position, active tab, and filter chips when reopened for the same subject.
- Width comes from `ui_windows.json` `widths` (`0.62`, `0.50`, or default `0.33` `panel_share`; see [Window sizes](#window-sizes)). Never nests a panel inside a panel (max 2 levels deep).

**States**:
- **Closed**: hidden, map full-width.
- **Open (Active)**: live data, history arrows enabled per stack index.
- **Replaced / History Step**: content cross-fades (`motion_fast`, `0 ms` RM); frame stays put.
- **Stale / Gone Subject**: read-only notice banner; mutating controls disabled; `<` / `>` arrows stay working.
- **Busy (Season Resolving)**: dimmed/inert; zero session reads while `BackgroundCall` runs; refreshes after job completes.

**Accessibility**: Announced as a named region (`"Character sheet, Lâm Phong"`); `F6` moves focus between the panel and map zones; `Esc` unwinds via `EscRouter.pick()`.

**Implementation notes**: Hosted by `WindowHost` (`src/ui/windows/window_host.gd`) and base `GameWindow` (`src/ui/windows/game_window.gd`).

**When to use**: inspecting or acting on one subject (person, market, sect, inventory, beasts, wiki) alongside the map. **When NOT to use**: blocking turn decisions requiring an answer (use [Centre window](#centre-window) / [Decision window](#decision-window)).

---

#### Sticky header and pinned action bar
**Category**: Layout · **Status**: Stable · **Used in**: `CharacterWindow` (self & NPC), `MarketWindow`, `BeastsWindow`, `RefiningWindow`, `TalismanScreen`

**Description**: Three-band vertical layout for panels taller than their viewport: identity stays pinned at top, key actions stay pinned at bottom, and the body scrolls between them.

**Specification**:
- **Sticky header**: never scrolls; holds identity, key summary figures, and (when tabbed) the [Tab bar](#tab-bar). Below `compact_width` (`1500` layout px), collapses name and key numbers onto one tighter row so body height is preserved.
- **Scrollable body**: uses [Scroll container](#scroll-container) (`SCROLL_MODE_SHOW_NEVER` horizontal). Empty sections always stay visible (`"none"`) so the layout never shifts unpredictably.
- **Pinned action bar**: never scrolls; holds at most **4** buttons (`>= 32 × 32` layout px each). Under **`+40%` `en_PSEUDO` text expansion** (`ADR-0010`), buttons wrap via `HFlowContainer` or switch to icon + short label without clipping or horizontal overflow.

**States**:
- **Desktop (`> 1500` layout px)**: full two-line header + single-row action bar.
- **Compact (`<= 1500` layout px)**: single-line merged header numbers + wrapping `HFlowContainer` action bar.
- **With Reply Strip**: [Reply strip](#reply-strip) pins directly above the action bar, shrinking body viewport without moving header or action bar.

**Accessibility**: Visual & `Tab` reading order is strictly `Header → Body → Reply strip → Action bar`; header and action bar are always reachable via `F6` or `Home / End` without scrolling back.

**Implementation notes**: `GameWindow.header`, `GameWindow.body` (inside `scroll`), `GameWindow._reply`, and `GameWindow.footer` (`src/ui/windows/game_window.gd`).

**When to use**: any panel whose content can exceed one viewport height. **When NOT to use**: short single-screen modals where nothing scrolls.

---

#### Section jumps
**Category**: Navigation · **Status**: Stable · **Used in**: `CharacterWindow` (self & NPC), `FightScreen`, `RefiningWindow`, `BeastsWindow`, `WikiWindow`

**Description**: Section headings act as focusable jump targets so long bodies are fast to traverse by keyboard and gamepad.

**Specification**:
- Section headings are focus stops (`Tab` lands on them); `Home / End` jump to the first and last section heading of the active page; pinned jump buttons or hotkeys (e.g., `V` → `Verbs` on NPC `CharacterWindow`) scroll directly to a named section and focus its first live control.
- **Unified Gamepad `LT / RT` rule**: on **non-tabbed long panels**, `LT / RT` step between section headings (wrapping). On **tabbed windows**, `LT / RT` step the [Tab bar](#tab-bar) instead, and section headings are reached via `D-Pad`, `Home / End`, or pinned jump buttons. (`LB / RB` always remain on HUD window buttons.)
- Sections never collapse/accordion silently — everything stays visible in stable reading order.

**States**:
- **Default**: uppercase brass-ruled heading (`1.35–1.55×` line height for Vietnamese diacritics).
- **Focused**: double focus ring (`>= 3.0:1`); scroll container brings heading into view (`motion_fast` or `0 ms` RM).
- **Target Jump**: smooth scroll (`150 ms`, `0 ms` RM) lands heading at top of body viewport.

**Accessibility**: Headings carry heading semantics/accessible names (`"Verbs section"`); never hidden when empty.

**Implementation notes**: Registered via `GameWindow.section_in(key, title)` and jumped via `GameWindow.jump_to(key)` (`src/ui/windows/game_window.gd`). On tabbed windows, `jump_to(key)` switches to the section's tab first (`CharacterWindow.tab_of(section)`).

**When to use**: scrollable bodies with 3 or more distinct sections. **When NOT to use**: single-section panels or top-level pages of equal weight (use [Tab bar](#tab-bar)).

---

#### Centre window
**Category**: Modal · **Status**: Stable · **Used in**: event card, season summary, focus comparison, `GameMenu`, `Craft outcome card`

**Description**: A framed window centred over a dimmed backdrop for choices, outcomes, or summaries that interrupt browsing.

**Specification**:
- **Positioning & width math (resolved conflict)**:
  - **Non-blocking map-side Z7 windows** (e.g., non-blocking summary or Focus Comparison opened beside a `0.33` province panel) centre in the open map space right of the panel **only when remaining map width is `>= 520 px`**.
  - **Blocking modals** ([Decision window](#decision-window), `GameMenu`, blocking Event Cards) and **any Z7 window opened over a `>= 0.50` side panel** (e.g., `0.62` `CharacterWindow`/`BeastsWindow`/`MarketWindow`, where remaining map space at `1280 × 720` is only `486 px < 520 px`) centre over the **full dimmed viewport** with width `clamp(int(0.40 * layout_width), min(480, layout_width - 32), 768)` (minimum `520 px` for `GameMenu` / full-backdrop cards when viewport allows; height bounded by `GameMenu.fit_height` / vertical `ScrollContainer`).
- Focus moves into the window on open; closing returns focus to the opener.
- Blocking event cards trap `Tab`/`F6` inside until answered or minimized to Z1a; non-blocking centre windows close via `Esc` (`EscRouter.pick()`) or `Enter` on their default button.

**States**:
- **Opening / Closing**: `120 ms` fade + `2 px` settle open, `80 ms` close (`0 ms` RM).
- **Active (Blocking)**: dimmed scrim blocks background clicks; focus trapped inside.
- **Active (Non-blocking)**: closes on `Esc` or default confirm; map-side positioning when room `>= 520 px`.
- **Minimized (Blocking Event only)**: collapses to Z1a alert icon; world stays under [Look-only lock](#look-only-lock).

**Accessibility**: Dialog role with modal title announced on open; focus trapped on blocking variants and cleanly restored on close; `>= 4.5:1` contrast over parchment/wood inside the frame.

**Implementation notes**: Base host `CentreWindow` (`src/ui/windows/centre_window.gd`). Calls `TooltipLayer.close_all()` when opening over an existing tooltip chain (`ADR-0005`).

**When to use**: events, season summaries, focus comparison, craft results, and irreversible confirmations. **When NOT to use**: ongoing entity browsing (use [Side panel with history](#side-panel-with-history)).

---

#### Focus comparison
**Category**: Input · **Status**: Stable · **Used in**: HUD (element 29), `TalismanScreen` travel toggles, `CharacterWindow` NPC `Travel there`

**Description**: Side-by-side comparison of every season focus the player can take, with deterministic previews so each turn is chosen knowingly.

**Specification**:
- Lists every available focus (`Cultivate`, `Travel to X`, `Explore`, `Mission`, `Draw Talismans`, etc.) with projected gain, seasons, lifespan cost, risk band, and stone/material cost; unavailable focuses stay greyed with their reason.
- Preselected by whatever opened it (e.g., `Travel there` preselects Travel to that person's place); confirming sets the focus and does **not** end the turn.
- Preview is deterministic and cached until state changes; timed free actions taken this season scale the preview by remaining `focus_yield_share` (`1 − season_time_used`). Travel focus is never refused for partial remaining time — it covers the remaining share.

**States**:
- **Default**: rows with preselected focus highlighted; preview columns populated.
- **Scaled (`season_time_used > 0`)**: displays remaining focus share banner (e.g., `"75% of season remaining"`) and scaled yields.
- **Unavailable Row**: disabled with explicit inline reason (`"Requires sect membership"`, `"< 50% season remaining"`).
- **Opt-in Travel Modifiers**: optional talisman toggles (`suc_dia` disabled on Teleport Arrays; `an_than`) with amber `⚠` cap-truncation [Inline warning banner](#inline-warning-banner).

**Accessibility**: `Centre window` modal focus trap; every row exposes full focus name, yield, duration, risk, and disabled reason to AccessKit; `Q`/`F2` opens yield `Breakdown`.

**Implementation notes**: Reads previews purely through `GameQuery` / `Advisor` (`ADR-0006`); confirming emits `set_focus` action; `Esc` cancels without changing focus.

**When to use**: selecting what the next season is spent on. **When NOT to use**: instant 0-season or timed free actions (they run immediately).

---

#### End turn gate and blocker
**Category**: Input · **Status**: Stable · **Used in**: HUD (element 15), `TurnController`

**Description**: Single authoritative gate deciding whether `End turn` can execute and naming the exact blocker when it cannot.

**Specification**:
- Primary cinnabar `CommitButton` displaying either the active focus (`"End turn: Cultivate"`) or the top inhibitor from `GameSession.pending_blocker()` (`life_over → perk_pick → event → mercy`): `"Life ended"`, `"Perk waiting"`, `"Event waiting: <title>"`, `"Check focus: <reason>"`, or `"The world turns…"` while `BackgroundCall` resolves.
- Clicking a blocked button jumps straight to / re-opens the blocker instead of failing silently.
- Enforces post-turn cooldown and ignores key repeat so holding a key never skips two seasons. During resolution, `TurnController.resolving == true` renders the HUD inert and `TooltipLayer.busy` returns `true`.
- Input mode setting: single press (KB/M default), press-then-confirm (gamepad default, untimed), or optional gamepad hold (`end_turn_hold`, `0.3–1.5 s`).

**States**:
- **Ready**: cinnabar plaque, `"End turn: <focus>"`.
- **Armed (Press-then-confirm)**: `"Confirm End turn? [Cancel] [Confirm]"` (Cancel-first focus, zero timeout).
- **Blocked**: brass/amber badge with blocker label; click opens blocker.
- **Resolving**: disabled `"The world turns…"`; zero session reads until `BackgroundCall` finishes.
- **Multi-season Running**: switches to latched `[Stop]` (`Esc` / Gamepad `B`) with progress (`"Sealing Talisman Treasure: season 1 of 3"`).

**Accessibility**: Accessible name always mirrors exact state/blocker; state transition to blocked or resolving announced via `AccessibilityServer.LIVE_ASSERTIVE`.

**Implementation notes**: Logic lives in `TurnController.gate()` and `TurnController.button_label()` (`ADR-0006`: checks `if resolving:` first; queries `is_life_over()` / `pending_blocker()`). Reset `focus_yield_pct = 100` in `after_turn()` only when `ok == true`.

**When to use**: advancing the season turn only. **When NOT to use**: ordinary action refusals (use [Refusal note](#refusal-note)).

---

#### Look-only lock
**Category**: Feedback · **Status**: Stable · **Used in**: HUD bubbles, `CharacterWindow` (self & NPC), `RefiningWindow`, `TalismanScreen` (`NP-4`), `BeastsWindow`, `MarketWindow`

**Description**: While a blocking decision waits, windows remain readable for inspection while mutating actions lock with an explicit themed badge and reason. Includes **`NP-4` Partitioned Look-only lock** (`talisman-screen.md:645`).

**Specification**:
- **Trigger (`ADR-0006` full precedence)**: activates whenever `GameSession.pending_blocker().kind != "none"`, enforcing exact precedence **`life_over → perk_pick → event → mercy → none`** (covering ended lives, pending perk picks, blocking events — even when minimized to Z1a — and post-combat mercy choices).
- **Visual badge (`GameWindow.lock_badge()`)**: carved rosewood `#2A1A12` pill with `#C9A25A` brass border and **`16 px` bone `#E8D9B5` text** (`"Locked"`, zero raw OS emoji `🔒` in built controls; icon/glyph only from theme/symbol fallback) paired with `"locked while an event waits (look only)"` (or `<blocker.reason>`) in the section heading, tooltip, and accessible name. *(Implementation drift flagged: `src/ui/windows/game_window.gd:361-362` currently uses `TranslationServer.translate("Locked")` at `12 px` and must be upgraded to `loc.t(...)` at **`16 px`**.)*
- **`NP-4` Partitioned exemptions**: while all out-of-band panel/workshop/loadout/learn/verb/trade mutations lock, **in-context toggles hosted directly on the active blocking event or Foreseen/Ambush Fight Preparation card itself** (e.g., flee/stealth talisman slips, Fight Prep toggles, *Phù Bảo* Safety Latch) remain **interactive and functional**.
- Reading, scrolling, tabs, tooltips, and `WindowHost` navigation stay 100% live; the lock lifts immediately once the blocker resolves.

**States**:
- **Unlocked**: controls follow normal eligibility rules.
- **Look-only Locked**: `LockBadge` (`16 px` bone on `#2A1A12`/brass) + disabled mutating controls + explanatory tooltip & accessible name; read-only browsing live.
- **Partitioned In-Context Active**: out-of-band panels show Look-only Locked while the active event/fight-prep modal's own opt-in toggles remain interactive.

**Accessibility**: Disabled locked controls stay focusable so keyboard/SR users hear `"<Action>: locked while an event waits (look only)"`; entering a locked panel announces the lock banner via `AccessibilityServer.LIVE_ASSERTIVE`.

**Implementation notes**: `GameWindow.lock_badge()` and `GameWindow.action_button()` (`src/ui/windows/game_window.gd:345-380`). Driven by `GameSession.pending_blocker().kind != "none"`, never ad-hoc boolean flags.

**When to use**: every out-of-band mutating action while any `pending_blocker()` is active. **When NOT to use**: read-only inspection, wiki lookups, or in-context toggles on the blocking event card itself.

---

#### Will / won't badge
**Category**: Feedback · **Status**: Stable · **Used in**: `CharacterWindow` NPC `Interact` verbs, `BarterWindow`

**Description**: Before any score-decided NPC action, displays the exact acceptance verdict, score reasons, actionable levers, and decline consequences — eliminating surprise refusals.

**Specification**:
- Fixed short column showing **`✓ will accept`** or **`✗ won't accept`** (mark + word, never colour alone) beside the wrapped reason in plain words (`"score −12: attitude −8, realm gap −4"`).
- **Deterministic single computation**: the verdict is computed once per refresh by the rules (`GameQuery.person_verbs` / `BarterWindow` appraisal) and shared across row, tooltip, and `Breakdown` — same state always produces the same verdict.
- **Levers** (Victoria 3 #74): a refused row states what concrete player action would flip the verdict when feasible now (`"a gift worth 40 stones would make them accept"`).
- **Decline consequences** (CK3): the row's tooltip explicitly states what happens if refused or pushed (`"refusing costs nothing"` vs. `"they remember it: attitude −5"`).

**States**:
- **Will Accept**: `✓` mark + `"will accept"` + score breakdown in tooltip.
- **Won't Accept**: `✗` mark + `"won't accept"` + wrapped score parts + lever hint (when applicable) + decline consequence in tooltip.
- **Requirement Unmet / Locked**: `—` mark + plain-word requirement (`"needs a close bond"`, `"not here: Thanh Vân"`).

**Accessibility**: Accessible name reads complete sentence: `"Ask for help, won't accept, score minus 12: attitude minus 8, realm gap minus 4"`. `16 px` verdict, `14 px` detail; never truncates under `+40%` expansion.

**Implementation notes**: Backed by structured `Breakdown.to_dict().steps` (`ADR-0013`) in the row's `TooltipLayer` tip. On `BarterWindow`, pairs with the recessed-trough fairness meter.

**When to use**: deterministic score-gated NPC accept/refuse actions. **When NOT to use**: probabilistic outcomes (use [Segmented odds bar](#segmented-odds-bar) / printed `%` odds).

---

#### Confirm in place
**Category**: Input · **Status**: Stable · **Used in**: `CharacterWindow` (breakthrough & NPC verbs), `GameMenu` (3-button quit), `RefiningWindow`, `TalismanScreen`, `BeastsWindow`, `MarketWindow`

**Description**: Costly, destructive, or irreversible actions ask for a second press in the exact same slot rather than spawning a modal popup.

**Specification**:
- First press arms the row/button in place (zero layout jump) into `"Confirm: <cost / consequence>? [● Cancel] [Confirm]"` with **zero timeout** (no timed input).
- **Mandatory Cancel-first default focus**: on arming, keyboard/gamepad focus **always** lands on **`[● Cancel]` (left)**, with `[Confirm]` (right) requiring an intentional step and press (`market-window.md:434`, `character-sheet.md:234`).
- **Multi-warning merge** (`market-window.md:796`): whenever **`>= 2` simultaneous lossy triggers** apply to one action (e.g., selling/gifting an unbound Natal Treasure that also triggers a provenance loss or soul-imprint bind), all warnings **merge into a single dynamically expanding Cancel-focused prompt** listing every consequence rather than chaining sequential confirmations.
- **3-button variant** (`game-menu.md:17`): quit-with-unsaved-state arms `[Save and quit]` `[Quit]` `[● Cancel]` (Cancel still focused by default).
- Pressing `Esc`, `[Cancel]`, switching tabs, or clicking away disarms with zero state change.

**States**:
- **Disarmed (Default)**: normal action button/row.
- **Armed (Single or Multi-Warning)**: inline prompt + `[● Cancel]` (focused) + `[Confirm]` (or 3-button quit set); zero timeout.
- **Committed**: emits single action to host and disarms.

**Accessibility**: Arming announces full prompt and consequences via `AccessibilityServer.LIVE_ASSERTIVE` and moves focus immediately to `[Cancel]`. Prompt wraps cleanly at `+40%` expansion.

**Implementation notes**: Disarming sits ahead of closing the window in `EscRouter.pick()`. Confirm text built via `loc.t()` + `loc.fmt.*`.

**When to use**: actions spending significant resources, creating debt, resetting Natal progress, binding items, or deleting/forfeiting records. **When NOT to use**: free reversible actions (run immediately) or monumental campaign decisions needing full requirements/consequences tables (use [Decision window](#decision-window)).

---

#### Inline chooser
**Category**: Input · **Status**: Stable · **Used in**: `CharacterWindow` (công pháp slots & NPC gift/lesson/loan verbs), `BeastsWindow` (`Cull`)

**Description**: An action requiring one small parameter expands directly inside its row into a choice list or stepper before confirming.

**Specification**:
- Activating the parent row/button expands an inline sub-list (items to gift, lessons on offer, known công pháp for a slot) or numeric stepper (loan amount, cull count) directly beneath the row.
- Unusable/ineligible items (e.g., `bound: true`, `reserved: true`, `consigned: true`, equipped gear, spent *Phù Bảo*, living beasts/colonies) stay visibly disabled with their refusal reason.
- Selecting a choice either applies immediately (reversible slot swap) or transitions into [Confirm in place](#confirm-in-place) (costed/irreversible action). `Esc` collapses the chooser without closing the parent window.

**States**:
- **Collapsed**: standard row/button.
- **Expanded**: inline parchment drawer with focus moved to first valid option (`↑/↓` or `D-Pad`, `Enter`/`A` picks, `Esc`/`B` collapses).
- **Empty Choices**: shows `"No eligible items"` + `[Cancel]` button.

**Accessibility**: Expanding announces `"<Action> options expanded, N choices"` (`LIVE_POLITE`) and focuses first item; collapsing restores focus to the parent trigger button.

**Implementation notes**: Built from the same `GameQuery` snapshot (zero extra session reads on expand). Collapsing sits ahead of window close in `EscRouter`.

**When to use**: actions needing one small parameter (1 item, 1 technique, 1 count). **When NOT to use**: multi-item weighted selection or multi-parameter crafting (use [Multi-item value picker](#multi-item-value-picker) or a dedicated panel).

---

#### Reply strip
**Category**: Feedback · **Status**: Stable · **Used in**: `CharacterWindow` (self & NPC), `GameMenu` (`M4`), `BeastsWindow` (`B4`), `TalismanScreen`, `MarketWindow`

**Description**: Pinned feedback banner directly above a panel's action bar reporting the outcome or error of the last action inside that panel.

**Specification**:
- Pinned directly above the action bar; holds up to **3 wrapped lines** (dialogue/result line + effect lines such as `"Attitude +3: gift"`, or action refusal/error message) with an explicit `×` dismiss button (`>= 32 × 32` px).
- Slides up over `motion_fast` (`150 ms`, `0 ms` RM). Does **not** auto-dismiss for errors; clears on dismiss button, next action in the panel, or closing the panel. Does not intercept `Esc` (which follows `EscRouter.pick()`).

**States**:
- **Hidden**: collapses to `0 px` height before any action runs in the current visit.
- **Info / Success**: parchment/wood strip with outcome lines + `×` dismiss (`LIVE_POLITE`).
- **Error / Refusal**: amber/cinnabar left bar + `⚠` glyph + localized refusal/error reason (`LIVE_ASSERTIVE`); persists until dismissed or replaced.

**Accessibility**: `Control.accessibility_live = AccessibilityServer.LIVE_POLITE` for normal outcomes, `AccessibilityServer.LIVE_ASSERTIVE` for refusals/errors; `×` button has `accessibility_name = loc.t("ui.dismiss_reply")`.

**Implementation notes**: Standard member `_reply` on `GameWindow` (`src/ui/windows/game_window.gd:84-95`). All text resolved via `loc.t()`.

**When to use**: results and errors of actions executed inside a panel. **When NOT to use**: map-level free-action confirmations or hardware notices (use [Toast](#toast)).

---

#### Toast
**Category**: Feedback · **Status**: Stable · **Used in**: HUD (free-action results), `FightScreen` / `CharacterWindow` / `BeastsWindow` (controller disconnect, auto-bench notices)

**Description**: Short non-blocking notification stacked at bottom-centre above Z4.

**Specification**:
- Positioned bottom-centre above Z4; at most **3** stacked (newest on top); lasts `toast_seconds` (`3.0 s` default, player setting `2–6 s`).
- Never the sole record of any important state change (season summary or event log always keeps a persistent copy).
- Mouse-transparent or click-to-dismiss; never steals keyboard focus.

**States**:
- **Entering**: `120 ms` fade (`0 ms` RM).
- **Visible**: persists for `toast_seconds` (`2–6 s`).
- **Exiting**: `80 ms` fade (`0 ms` RM); remaining toasts settle cleanly.

**Accessibility**: Announced via `AccessibilityServer.LIVE_POLITE` (never interrupts active focus); `>= 16 px` bone text on `#2A1A12` wood plate with brass rim (`12.0:1`).

**Implementation notes**: Managed by HUD toast queue; durations read from `PlayerSettings.toast_seconds`.

**When to use**: low-stakes confirmations (`"Bought 3 herbs"`, `"Auto-benched <name>"`, `"Controller disconnected — keyboard & mouse active"`). **When NOT to use**: errors requiring user correction or choices needing an answer.

---

#### Refusal note
**Category**: Feedback · **Status**: Stable · **Used in**: HUD (End turn, focus), `CharacterWindow`, `RefiningWindow`, `TalismanScreen`, `BeastsWindow`, `MarketWindow`

**Description**: Brief inline explanation beside a control when an attempted action is refused.

**Specification**:
- One wrapped line in plain words appearing beside the offending control for `refusal_seconds` (`2.0 s`), and retained in the control's tooltip until game state changes.
- Paired with an amber/cinnabar mark (`⚠` / `✗`) and soft refusal audio cue (never colour or sound alone); never spawns a modal.

**States**:
- **Visible (`2.0 s`)**: appears beside control (`0 ms` pop under RM) + updates control tooltip.
- **Expired**: fades out (`80 ms`, `0 ms` RM); reason stays readable in tooltip until state changes.

**Accessibility**: Announced immediately via `AccessibilityServer.LIVE_ASSERTIVE`; `>= 16 px` text meeting `>= 4.5:1` contrast (`#6E4600` / `#84191B` on parchment; `#E88A78` / `#E0A040` on wood).

**Implementation notes**: Triggered when `GameSession` returns `ok == false` or a pre-check fails on click. Distinct from persistent [Inline warning banner](#inline-warning-banner), which never auto-dismisses.

**When to use**: unexpected or just-attempted action refusals. **When NOT to use**: predictable standing warnings (use [Inline warning banner](#inline-warning-banner)) or pre-disabled controls (disable with inline/tooltip reason up front).

---

#### Alert row
**Category**: Feedback · **Status**: Stable · **Used in**: HUD Z1a

**Description**: Standing conditions demanding attention, shown as grouped icons below the top bar.

**Specification**:
- Up to `alerts_shown_max` (`8`) icons (`40 px` row height, `6 px` gap below Z1), split into two visual groups: **Warnings** (left) and **Opportunities** (right) (CK3).
- Critical alerts are slightly larger and pulse once on arrival (`0 ms` static rim under RM; within `<= 3 flashes/s`).
- Hover opens `TooltipLayer` detail; click/`Enter` opens the relevant window/blocker.
- Right-click, `Delete`, or Gamepad `X` snoozes a non-blocking alert until next season, with a `"Mute this kind"` option restorable in [Notification settings](#notification-settings). Blocking alerts (waiting events, perk pick, mercy) **cannot** be snoozed or muted.

**States**:
- **Normal (Warning / Opportunity)**: distinct shape + icon + count badge (`>= 11 px` exempt badge plate on `#0B0D10`).
- **Critical (Blocking / Urgent)**: larger frame + single arrival pulse (`0 ms` RM) + non-snoozable lock mark.
- **Hover / Focused**: brass rim light + double focus ring + detailed tooltip.
- **Snoozed / Muted**: hidden until next season (snoozed) or restored in Settings (muted).

**Accessibility**: Part of Z1a `F6` focus ring; each icon has full accessible name (`"Warning: Event waiting, 1, blocking"`). Arrival of new critical/blocking alerts announces via `AccessibilityServer.LIVE_ASSERTIVE`.

**Implementation notes**: Driven by `Advisor` alerts (`ADR-0006`); snooze/mute preferences live in `PlayerSettings` / `"frontend"` save block (`ADR-0007`).

**When to use**: standing world/character conditions (waiting event, low lifespan, bottleneck ready, open auction). **When NOT to use**: one-off action confirmations (use [Toast](#toast)).

---

#### Map bubble
**Category**: Navigation · **Status**: Stable · **Used in**: HUD map (elements 30–32)

**Description**: Round brass-rimmed map markers surfacing what can be done directly at a place.

**Specification**:
- Player bubble and Cave Abode bubble show at every zoom; area bubbles show at region zoom within one season of travel (capped at `12`): Market, Sect/Quests, People you know (live location), Explore/Search, Workshop.
- Free actions at the player's current place open their window directly; actions elsewhere or season-long open [Focus comparison](#focus-comparison) preselected.
- Never rendered beneath HUD zones or an open Z6/Z7 window; clipped cleanly around HUD margins.

**States**:
- **Default**: dark `#0B0D10`/`#2A1A12` disc with brass rim, crisp glyph, optional count badge (`>= 11 px` exempt plate).
- **Hover / Focused**: lit brass rim (`80 ms`, `0 ms` RM) + `TooltipLayer` summary.
- **Look-only Locked**: shows lock badge on mutating bubbles while browsing bubbles stay open.

**Accessibility**: Keyboard/gamepad reachable via map focus cycle; every bubble exposes full accessible name (`"People at Thanh Vân, 3 known"`); click/Enter/A activates.

**Implementation notes**: Reads live places/people strictly from `GameQuery` (`ADR-0006`). Positioned in map-screen UI overlay layer below Z6 panels.

**When to use**: map-level spatial shortcuts. **When NOT to use**: inside windows.

---

#### Status chip
**Category**: Data display · **Status**: Stable · **Used in**: `FightScreen` dark-tile buff/debuff pips

**Description**: Compact icon-and-stack pip strictly for dark `#0B0D10`/`#1E2227` combat surfaces.

**Specification**:
- Displays icon + stack number only (`>= 32 × 32` layout px) on dark `#0B0D10`/`#1E2227` ground; **buffs** use a soft round `#5BD66B` halo with `↑` pip, **debuffs** use a jagged `#E5384F` halo with `↓` pip (shape + pip + separate BUFFS/DEBUFFS rows — never colour alone).
- **Surface guard**: `#5BD66B` and `#E5384F` halos are strictly for dark tiles and **never** rendered directly on `#E3D4AE` parchment; word-bearing badges on parchment use [State pill](#state-pill) instead.
- Stack numeral uses Art Bible §7.6 `>= 11 px` exempt badge plate (`#0B0D10` 85%, `#F4F1E8` text, `<= 30%` tile area), repeated in tooltip.
- Hover / `Q` opens the Effects tooltip (name, kind, `closes`, rule, limits); click / `Enter` pins tooltip and filters the fight log.

**States**:
- **Active (Buff / Debuff)**: soft round + `↑` vs. jagged + `↓` on dark tile.
- **Hover / Focused**: double focus ring + Effects tooltip.
- **Log-Filter Active**: pinned highlight rim indicating fight log is filtered to this status.

**Accessibility**: `Control` focus stop with accessible name (`"Burn, debuff, 4 stacks"`); colourblind red-green mode swaps halo hues while shape + `↑`/`↓` + row separation preserve 100% distinction.

**Implementation notes**: Used on `FightScreen` (`design/ux/fight-screen.md`). Never reuse for text badges on parchment windows.

**When to use**: many simultaneous compact combat statuses on a dark board. **When NOT to use**: word-bearing states on parchment panels (use [State pill](#state-pill)).

---

#### Stat bar
**Category**: Data display · **Status**: Stable · **Used in**: `FightScreen` (health, linh lực, wards), HUD Z1 cultivation bar

**Description**: Live combat or resource pool rendered as a bar with explicit numbers, reserved shares, and trailing loss cue (specialized combat/pool subtype of [Progress bar](#progress-bar)).

**Specification**:
- Always displays a label and exact numbers beside or cleanly backed over the bar (`"1,840 / 2,000"`, never the bar alone).
- Shows a hatched **locked/reserved segment** for reserved shares (e.g., formation linh lực reservation) and a **trailing damage segment** that eases over `120 ms` (`0 ms` RM) when a chunk is lost.
- Ward bars use `#7AB8D8` hatched fill with chamfered end cap to stay distinct from linh lực blue (`art-bible.md` §4).
- Hover / `Q` opens exact values and [Breakdown](#breakdown).

**States**:
- **Steady**: full/partial fill + printed numbers.
- **Delta (Loss / Gain)**: trailing loss bar eases over `120 ms` (fight) or `500 ms` (`motion_slow`, cultivation); `0 ms` instant under reduced motion.
- **Reserved**: hatched right-hand segment locked off.
- **Critical Low**: warning icon/text (`⌛` / `"Low"`) alongside fill.

**Accessibility**: Exposes `PROGRESS_BAR` role and full text value; hatching + end-cap shape + printed label pass colourblind checks.

**Implementation notes**: Driven by `FightScreen` playback state or `GameQuery` HUD readouts; never reads `WorldDB`.

**When to use**: pools that rise, fall, or reserve capacity dynamically. **When NOT to use**: static counts (use a number or [Icon tile](#icon-tile)).

---

#### Loadout icon
**Category**: Data display · **Status**: Stable · **Used in**: `FightScreen` (arts, wards, items, combat talismans)

**Description**: A slotted combat piece that charges and fires on the millisecond fight timeline.

**Specification**:
- Dark `#1E2227` tile (`>= 40 × 40` px) with charging ivory rim fill (Art Bible §7.7), full-strength glow + corner tick when ready, and `120 ms` brighten + `180 ms` ease-out flash on fire (merged per instant, capped at **`<= 3 flashes/s`**; `1000 ms` static rim colour shift under reduced motion).
- Fixed corner badge plates (`>= 11 px` exempt Art Bible §7.6 floor, `#0B0D10` 85%, `<= 30%` tile area): top-right `⚡` empowered, bottom-right charges, bottom-left step/pips, top-left state (low linh lực, `?` ambush unknown).
- Unaffordable/disabled state: desaturated, dimmed frame, plus `#8A8478` diagonal hairline so it never mimics a charging tile.

**States**:
- **Charging**: dim glow (25–35%) + ivory rim ring filling.
- **Ready**: full glow + closed rim + corner tick.
- **Firing**: `120 + 180 ms` flash (`<= 3 flashes/s`; `1000 ms` static rim shift under RM).
- **Disabled / Unaffordable**: desaturated + `#8A8478` diagonal hairline.
- **Hover / Focused (Inspect mode)**: double focus ring + `TooltipLayer` tally & `Breakdown`.

**Accessibility**: Real `Control` node with full accessible name (`"Node 1, positive, Twin Flame Echo, ready, 2 charges"`); every corner badge value repeated in tooltip.

**Implementation notes**: `FightScreen` timeline control; distinct tile grammars for Combat Talismans (`kim_cuong` chamfered ward, `than_hanh` diamond mark, monochrome *Phù Bảo*, `talisman-screen.md:628`).

**When to use**: timed/triggered pieces on the fight board. **When NOT to use**: passive stats or static inventory items.

---

#### Formation diagram
**Category**: Data display · **Status**: Stable · **Used in**: `FightScreen`, `CharacterWindow` Combat tab (`DiagramEditor`)

**Description**: A cultivator's combat art loadout rendered as a small directed graph (`design/gdd/formations.md`).

**Specification**:
- Round nodes with art icons inside (Đạo Đồ node grammar); polarity marked in the ring (`+`, `−`, or condition glyph — never colour alone); feed links drawn as arrows, adjacency as plain lines.
- Heading names the diagram and its active share (`laid 100%`, `carried 70%` or `50%`, dimmed when carried); plain slots (and Dedicated Talisman Slots `"Outside Formation"` on `CombatTab`) follow as a row.
- Up to `8` nodes fit cleanly at `1280 × 720`; larger diagrams scale to a `32 px` node floor then scroll.
- Feed triggers animate a pulse along the feed arrow (`0 ms` static highlight under RM); hovering a node shows its tally; clicking/focusing the heading opens the diagram's [Breakdown](#breakdown).

**States**:
- **Laid (`100%`)**: full contrast frames and arrows.
- **Carried (`70%` / `50%`)**: dimmed ground + explicit percentage word in heading.
- **Editing (`DiagramEditor`)**: click-to-assign art → node (drag-free keyboard/mouse/pad path), highlighting compatible polarity slots.
- **Feed Pulse (Playback)**: brief pulse along arrow (`0 ms` under RM).

**Accessibility**: Every node and plain slot is a focusable `Control` (`"Node 2, positive, Twin Flame Echo, feeds Node 3"`); click-then-click editing provides a 100% drag-free path (`accessibility-requirements.md:128`).

**Implementation notes**: Shared diagram component between `FightScreen` (read-only) and `CharacterWindow` Combat tab (`design/ux/diagram-editor.md`).

**When to use**: viewing or editing a combat formation diagram. **When NOT to use**: unformed plain lists of skills.

---

#### Log list
**Category**: Data display · **Status**: Stable · **Used in**: `FightScreen` fight log, future news and journal

**Description**: Chronological list of openable event entries with repeat folding and top-level outcome summary.

**Specification**:
- Newest at top; **Summary** and **Full** modes; consecutive **repeats fold** (`"Burn ×12, 96 total"`) and expand on click/`Enter`.
- Filter chips by actor and event kind.
- For finished sequences (fights), the **result and its top 3 reasons sit pinned at the top** (`"Lost: out of linh lực at 18 s; 60% of damage taken was Earth"`) so players never have to parse raw rows to understand the verdict.
- `↑ / ↓` move between lines; `Enter` or click opens the row's [Breakdown](#breakdown) and pauses playback. Lines use named-slot localized templates (`loc.t()`) and wrap cleanly (never truncate).

**States**:
- **Summary / Full**: toggles detail granularity while preserving scroll/focus.
- **Folded Group**: shows `×N` count + expand chevron; click/`Enter` expands individual rows.
- **Filtered**: shows active filter chip count + `"Clear filters"`.
- **Row Selected / Expanded**: highlights row and opens `Breakdown` detail.

**Accessibility**: Read on keyboard focus (`↑/↓`), **never** announced live line-by-line (avoids flooding screen readers during playback); the top result summary announces once via `LIVE_POLITE` when a sequence ends.

**Implementation notes**: Scrollable `VBoxContainer` inside [Scroll container](#scroll-container); virtualize or cap visible rows if a fight exceeds 500 events.

**When to use**: fight logs, chronicle histories, and event digests. **When NOT to use**: selectable option menus (use [Searchable list](#searchable-list)).

---

#### Playback bar
**Category**: Input · **Status**: Stable · **Used in**: `FightScreen`

**Description**: Deterministic transport bar for watching a pre-resolved recorded sequence.

**Specification**:
- Controls: **Play / Pause** (`Space`, Gamepad `A`), **Step by event** (`.` / `,` or `← / →`, Gamepad `D-Pad`; `Shift` steps by pulse), **Speed** `1× / 2× / 4×` (`1 / 2 / 3`, Gamepad `LB / RB`), **Skip to end** (`S`, Gamepad `Y`; `Enter` activates only the focused control), and a **timeline scrubber** (drag; when focused: `← / →` by event, `PgUp / PgDn` `±10 s`, `Home / End`).
- Outcome is fixed before playback starts (`ADR-0001`), so scrubbing, stepping, or skipping never alters combat math.

**States**:
- **Playing (`1× / 2× / 4×`)**: Pause button active; scrubber advances smoothly (`0 ms` discrete jumps optional under RM).
- **Paused**: Play button active; stepping/scrubbing highlights exact millisecond state.
- **Ended**: shows `"Replay"` and `"Continue"`; scrubber pinned at end.

**Accessibility**: Every transport button (`>= 32 × 32` px) exposes its label + shortcut (`"Pause, Space"`), speed toggle announces active rate, and scrubber exposes `SLIDER` role with `mm:ss` timestamp.

**Implementation notes**: Drives `FightScreen` replay cursor over `FightResult.log` (`ADR-0001`).

**When to use**: watching recorded fights or multi-step replays. **When NOT to use**: live interactive real-time gameplay.

---

#### Inspect mode
**Category**: Input (gamepad) · **Status**: Draft · **Used in**: `FightScreen`, `RefiningWindow`, `TalismanScreen`, `AuctionHouse`, any dense full screen

**Description**: Gamepad-accessible inspection cursor that pauses playback and visits every readable tile/number to open its tooltip.

**Specification**:
- Right-stick click (`R3`) toggles Inspect mode on/off; active playback pauses automatically on entry.
- `D-Pad` moves a high-contrast double focus ring spatially across every inspectable readout, tile, status chip, and diagram node; the focused element shows its `TooltipLayer` tooltip immediately.
- `A` pins/locks the tooltip to traverse nested words; `B` closes one tooltip level or exits Inspect mode; `R3` exits and restores previous focus.
- Shows a persistent subtle corner pill `"Inspect mode (R3 to exit)"` while active (teach where it is used).

**States**:
- **Off**: standard gamepad navigation (tabs, primary buttons, playback bar).
- **Active**: playback paused; corner pill visible; `D-Pad` visits all inspectable readouts; tooltips open on focus.
- **Tooltip Locked Inside Inspect**: `D-Pad`/`Tab` traverses `LinkButton`s inside the locked tooltip; `B` returns to spatial ring.

**Accessibility**: Guarantees `"every number explains itself"` holds under Partial gamepad support with zero analog-stick precision required (`accessibility-requirements.md`).

**Implementation notes**: Uses spatial focus neighbor traversal over Controls carrying `TooltipLayer.META`; calls `TooltipLayer.open_for_control()` on focus change.

**When to use**: dense full-screen views (`FightScreen`, `AuctionHouse`, crafting workbenches) under gamepad input. **When NOT to use**: map screen or simple lists already natively D-pad navigable.

---

#### Decision window
**Category**: Modal · **Status**: Stable · **Used in**: joining/leaving a sect, breakthrough, bonds, `TalismanScreen` *Phù Bảo* sealing, `BeastsWindow` Natal bind/release & Evolution

**Description** (CK3 decisions): Full-viewport modal presenting requirements, exact before/after costs, and irreversible consequences before a major campaign decision.

**Specification**:
- Specialization of [Centre window](#centre-window), **always centred over the full dimmed viewport** with width `clamp(int(0.40 * layout_width), min(480, layout_width - 32), 768)` (never squeezed beside a `>= 0.50` panel).
- Three structured parchment insets on wood ground: (1) **Requirements** (each met `✓` or unmet `✗` with plain words), (2) **Costs** (exact `before → after` prediction lines for stones, items, seasons, lifespan), and (3) **Consequences** (what changes permanently, stop triggers, risk bands).
- Footer pairs **`[● Cancel]` (left, initial focus)** with a cinnabar primary `CommitButton` naming the exact action (`"Join Thiên Xu Tông"`, `"Confirm Seal"`, `"Bind Natal Beast"` — disabled when any requirement is unmet); `Esc` cancels cleanly with zero timeout.

**States**:
- **Ready**: all requirements `✓`; commit button enabled; initial focus on `[Cancel]`.
- **Blocked (Unmet Requirement)**: unmet rows marked `✗` in plain words; commit button disabled with tooltip listing unmet items.
- **Resolving**: modal closes or disables while `BackgroundCall` executes.

**Accessibility**: Modal focus trap (`Tab` wraps inside); opens with `LIVE_ASSERTIVE` title announcement and focus on `[Cancel]`; zero hover-only risk disclosures.

**Implementation notes**: Subclass/mode of `CentreWindow`; emits a single action request on commit. Routine or cheap actions must **never** use a `Decision window` (prevents dialog fatigue).

**When to use**: major, multi-season, or permanent campaign decisions. **When NOT to use**: routine spending or single-line confirmations (use [Confirm in place](#confirm-in-place)).

---

#### Notification settings
**Category**: Settings · **Status**: Draft · **Used in**: `GameMenu` Settings

**Description** (Victoria 3 #74, EU5 1.1): Per-notice-kind control letting the player choose how each notification interrupts play.

**Specification**:
- One [Setting row](#setting-row) per notice kind with 3 mutually exclusive choices: **Alert row** (surfaces in Z1a; optional End-turn block where supported), **Season report only**, or **Silent**.
- Defaults surface only high-signal notices in Z1a and leave minor chatter in Season Report or Silent; a `"Hidden / Muted alerts"` section restores any alert muted from the [Alert row](#alert-row).
- Blocking events (`life_over`, `perk_pick`, blocking events, `mercy`) are listed as read-only `"Always blocks End turn"` rows so the player understands why they cannot be silenced.

**States**:
- **Editable Row**: 3-way segmented toggle or dropdown (`Alert / Report / Silent`).
- **Locked Blocking Row**: disabled `"Always blocks"` badge + tooltip explanation.
- **Restorable Muted Row**: shows `[Restore]` button returning it to default tier.

**Accessibility**: Keyboard/gamepad navigable list; each row exposes notice category, current tier, and `"Reset defaults"` button with `Confirm in place`.

**Implementation notes**: Persists in `PlayerSettings` (`user://settings.cfg`, outside save slots per `ADR-0011`).

**When to use**: configuring standing world/system notice routing. **When NOT to use**: blocking story events.

---

#### Outliner
**Category**: Navigation · **Status**: Stable · **Used in**: HUD Z2 (`ADR-0007`)

**Description** (Victoria 3, CK3): Collapsible right-hand tracking column showing live numbers for entities the player pins or follows across seasons.

**Specification**:
- Tabs (`Pinned`, `People`, `Sect`, `Places`, `Ongoing` + one player-defined tab); a `Pin / Unpin` toggle on every person, place, item, and plan.
- Each row shows entity name (truncated with ellipsis if needed) + **one live number that never truncates** (attitude, travel seasons, quest seasons left).
- Groups sort and collapse; entire outliner collapses under the HUD drop order at narrow widths.

**States**:
- **Expanded**: tabs + grouped rows + live readouts.
- **Collapsed**: narrow toggle tab on right edge (`"Outliner (N)"`) preserving map space.
- **Empty Group**: `"No pinned entries"` guidance line.
- **Pinned Entity Gone/Dead**: shows `†` / stale marker; click still opens its record or dead snapshot cleanly.

**Accessibility**: Dedicated Z2 `F6` focus stop; `↑/↓` move rows, `Enter`/`A` opens entity panel, `Q`/`F2`/`Y` previews tooltip; every row exposes `"<Name>, <live value>"`.

**Implementation notes**: Persistence follows **`ADR-0007`**: live crash-resilient mirror in `user://outliner_pins.cfg` + `"frontend".outliner_pins` inside save slots via pre-job main-thread snapshot.

**When to use**: entities the player monitors across multiple seasons. **When NOT to use**: one-off actions.

---

#### Map modes
**Category**: Navigation · **Status**: Stable · **Used in**: HUD Z4

**Description** (EU5, Victoria 3 lenses): Grouped map overlays colouring the continent by geography, power, people, or economy, each paired with a colourblind-safe legend.

**Specification**:
- Grouped mode bar (`Geography`, `Power`, `People`, `Economy`) with rebindable number shortcuts; active mode has pressed state + lit brass rim.
- Every mode displays a **legend** combining hues and non-colour patterns (hatching for danger, element glyphs for qi); hovering the map shows the exact numeric value under the pointer.
- Switching modes fades overlay over `motion_fast` (`150 ms`, `0 ms` RM). A mode may expose related actions as a **lens** (pick action, then click map target), but every lens action remains reachable from its standard panel.

**States**:
- **Inactive**: standard wood button.
- **Active**: pressed + lit brass rim + legend card visible.
- **Lens Armed**: cursor + banner prompt `"Choose target on map (Esc to cancel)"`.

**Accessibility**: Legend uses patterns + icons + words (never hue alone); all mode buttons reachable via Z4 `F6` zone; lens actions have full panel-based keyboard/screen-reader equivalents (`accessibility-requirements.md`).

**Implementation notes**: Map overlays drawn in engine over the painted far/near map layers (`art-bible.md` §7.14).

**When to use**: continent-wide spatial comparisons. **When NOT to use**: single-place detail (use its side panel).

---

#### Top bar resource
**Category**: Data display · **Status**: Stable · **Used in**: HUD Z1 (`ResourceBox`)

**Description** (CK3, Victoria 3): Compact top-bar readout for per-turn resources that matter every season.

**Specification**:
- Shows painted icon (`32 × 32` px), current value (`loc.fmt.*` formatted; supports `Plain / Graded` stone display), signed delta since last season (`+` / `−`), and hover/`Q` [Breakdown](#breakdown) of income and expenses.
- Clicking opens the owning window (`CharacterWindow` Cultivation/Lifespan/Fate, `InventoryWindow`, `SectWindow`); on full screens where Z6 is hidden, boxes remain **tooltip-only** and clicking is a no-op.
- Contextual resources (e.g., sect contribution) stay hidden until relevant. Low-lifespan warning pairs amber hue with hourglass `⌛` icon below `lifespan_warn_share` (`0.10`).

**States**:
- **Normal**: icon + value + signed delta.
- **Warning (Low Lifespan / Deficit)**: amber `#E0A040` on dark wood + `⌛` / `⚠` icon.
- **Compact (`<= 1500` px)**: narrows to `resource_box_width_compact` (`112 px`, `cultivation × 2.25`) without clipping formatted numbers.
- **Full-Screen Mode**: hover/focus tooltip stays active; click disabled.

**Accessibility**: Part of Z1 `F6` zone; `accessibility_name` reads `"Linh thạch, 1,420, plus 35 last season"`; `>= 16 px` figures on `#2A1A12` wood (`12.0:1`).

**Implementation notes**: `ResourceBox` in HUD Z1; width knobs in `assets/data/ui_hud.json`.

**When to use**: core per-turn resources needed every season. **When NOT to use**: rare or subsystem-specific stats (keep them inside their panel).

---

#### Searchable list
**Category**: Data display · **Status**: Stable · **Used in**: `PlacesWindow`, `InventoryWindow`, `WikiWindow`, `MarketWindow`, `RefiningWindow`, `TalismanScreen`, `BeastsWindow`

**Description** (Victoria 3 lists, PoE stash search): Long list with diacritic-insensitive search, highlight-in-place matching, sorting, grouping, and persistent filter chips.

**Specification**:
- Hosts an [Input field](#input-field) search box (`Ctrl+F` focuses it; IME-safe via `DisplayServer.has_feature(DisplayServer.FEATURE_IME)` inside `InputGuards.is_text_input_active()`; first `Esc` cancels IME or blurs).
- **Diacritic-insensitive matching (`ADR-0010`)**: folds both query and candidates through pure Foundation **`TextNorm.fold()`** (e.g., typing `"hoa cau"` matches `"Hỏa Cầu Phù"`; zero `WorldDB` calls in `src/ui/`).
- **Highlight in place** (default on dense/grid views like Wiki & Inventory): matching rows receive a bright brass outline while non-matches dim, preserving spatial memory; tabular lists may optionally filter to matches with a live `"N matches"` count.
- Sortable column headers (with `▲`/`▼` direction glyph), group-by selector, and wrapping **filter chips** (`HFlowContainer`, persisting per screen). `↑ / ↓` and `Enter` navigate rows.

**States**:
- **Unfiltered**: all rows shown in active sort/group order.
- **Searching / Filtered**: live `"N matches"` count (`LIVE_POLITE`), matching rows highlighted or filtered, `[Clear]` button visible.
- **Zero Matches**: shows `"No items match '<query>'"` + `[Clear search / filters]` button.

**Accessibility**: `Ctrl+F` focuses search; match count updates announce politely (`AccessibilityServer.LIVE_POLITE`) debounced (`>= 300 ms`); every filter chip is a toggle button exposing selected state.

**Implementation notes**: Filter state persisted per window kind in `WindowHost` / panel state (not saved to save slots). Always use `TextNorm.fold()` and `loc.t()`.

**When to use**: any list or catalogue taller than one screen. **When NOT to use**: fixed short lists (`<= 6` rows).

---

#### Item tooltip
**Category**: Overlay · **Status**: Stable · **Used in**: `InventoryWindow`, `MarketWindow`, `BarterWindow`, `RefiningWindow`, `TalismanScreen`, `CharacterWindow` gear

**Description** (Path of Exile): Structured, comparable item card rendered inside [Nested lockable tooltip](#nested-lockable-tooltip).

**Specification**:
- Header displays item name in its **rarity colour (`LinkStyle.style_of("item", rarity, surface)`) plus the printed rarity word** (`Phàm`..`Thánh` / `Common`..`Saint`), regular weight (bold reserved for people).
- Sections separated by thin brass rules: kind & base properties (tier, weight, `origin_market`, provenance/pill cap badges `0.55×`/`0.79×`/`0.80×`), requirements, implicit lines, crafted affixes (one per line), special Effects, then muted flavour text. Stats modified by the item's own affixes are tinted.
- **Comparison first**: hovering an equippable item displays the currently equipped item in that slot beside it with per-stat deltas (`▲` / `▼` + signed number) above full text.
- **`Alt` advanced view**: reveals each affix's tier, roll range, and prefix/suffix slot; **`Ctrl+C`** copies formatted plain text to clipboard. Keyword explanations use [Link styles](#link-styles), never inline prose walls.

**States**:
- **Standard**: single structured tooltip card.
- **Compared**: side-by-side cards (hovered item + `"Currently equipped"` with `▲`/`▼` deltas).
- **Advanced (`Alt` held)**: expands affix tier/range lines (`0 ms`).
- **Locked (`ADR-0005`)**: allows clicking keyword links inside Effects/implicits.

**Accessibility**: Rarity word + `▲`/`▼` + `+`/`−` signs ensure zero colour-only info; `16 px` title / `14 px` affix lines; reachable via `Q`/`F2` and Gamepad `Y`.

**Implementation notes**: Formatted through `loc.t()` and `loc.fmt.*` from cached `GameQuery` item dicts (`ADR-0006`/`0010`); never reads raw `items_*.json` via `FileAccess` (`ADR-0012`).

**When to use**: every item readout across all windows. **When NOT to use**: non-item terms, stats, or people (use standard [Nested lockable tooltip](#nested-lockable-tooltip)).

---

#### Tree view
**Category**: Data display · **Status**: Stable · **Used in**: `DaoDoScreen`, `DiagramEditor`

**Description** (Path of Exile, Path of Building): Large interactive node graph with zoom, pan, search pulsing, shortest-path preview, and transactional Apply/Reset allocation.

**Specification**:
- Zoom (mouse wheel, `+ / −`) and pan (drag, arrow keys, gamepad left stick).
- **Search**: diacritic-folded (`TextNorm.fold()`) search pulses matching nodes at every zoom level (`0 ms` static high-contrast ring under RM); `Enter` cycles matches and centres each.
- **Shortest-path preview**: hovering or selecting an unallocated node previews the shortest path, point cost, and net stat delta of the whole path.
- **Pending allocations**: edits accumulate with a running point counter until `[Apply]` (or `[Reset]` to undo all); leaf-first refund rules show exact stone/point price.
- Node classes (small, notable ruyi ring, keystone dragon disc) differ by **size and frame shape** as well as colour; scope/set indicators carry an icon/mark.

**States**:
- **Allocated / Available / Locked / Pending Add / Pending Refund**: distinct rim geometry + status word in [Node card](#node-card).
- **Search Active**: matches highlighted; non-matches dimmed.
- **Look-only Locked**: browsing/previewing stays live; `[Apply]` and `[Refund]` disabled with `LockBadge`.

**Accessibility**: Custom-drawn graph is a Known Intentional Limitation for screen readers (`accessibility-requirements.md:246`), mitigated by a keyboard/screen-reader-accessible searchable node list panel alongside the canvas.

**Implementation notes**: Renders frozen `dao_do_map.json` v5 (`ADR-0004`); commits allocations in a single `GameSession` action (`ADR-0006`).

**When to use**: large allocatable progression graphs. **When NOT to use**: fixed 4–8 slot loadouts (use [Slot card](#slot-card) or [Formation diagram](#formation-diagram)).

---

#### Tab bar
**Category**: Navigation · **Status**: Stable · **Used in**: `CharacterWindow` (self & NPC), `RefiningWindow`, `TalismanScreen` (`NP-2`), `BeastsWindow`, `MarketWindow`, `BarterWindow`

**Description**: Row of toggle buttons in a window's sticky header switching between peer pages while keeping identity and key figures visible. Includes **`NP-2` Locked preview tab** (`talisman-screen.md:642`).

**Specification**:
- One toggle button per tab (`>= 32 px` tall, `>= 16 px` single-locale label, never combined EN+HV labels); active tab is pressed with lit brass rim and accessible name `"<Tab>, selected"`.
- Keyboard: `Ctrl+Tab` / `Ctrl+Shift+Tab` step tabs and wrap; `Tab` visits tab buttons; `Enter`/`Space` opens.
- **Unified Gamepad `LT / RT` rule (resolved conflict)**: on **all tabbed windows**, **`LT / RT` step tabs (wrapping)** (matching `talisman-screen.md:398`, `market-window.md:427`, and `character-sheet.md` Open Question 2 decision); `LB / RB` stay on HUD window buttons; `D-Pad` also visits tab buttons directly.
- **Inapplicable vs. Progression-gated tabs (`NP-2` Locked preview tab)**:
  - **Structurally inapplicable tabs** (e.g., `Interact` on the player's own `CharacterWindow`) are **omitted** so the player never sees irrelevant chrome.
  - **Progression-gated tabs** (e.g., Core Formation *Phù Bảo* Sealing on `TalismanScreen`, Natal Forging on `RefiningWindow`, or locked `Auctions` / `Barter` tiers) remain **visible, focusable, and selectable** with a subtle lock/requirement mark (`"Sealing (Core Formation)"`), opening a read-only preview page stating exact unlock requirements so keyboard, gamepad, and screen-reader players can discover late-game progression early.
- Window remembers its active tab per subject (`Side panel with history`); switching tabs drops any armed `Confirm in place` or open `Inline chooser`.

**States**:
| State | Visual | Interaction |
|---|---|---|
| **Unselected** | Wood plaque, muted brass rim | Click, `Enter`/`Space`, `Ctrl+Tab`, `LT/RT` selects |
| **Selected** | Lit brass/parchment top-connected tab (`button_pressed = true`) | Active page displayed |
| **Locked Preview (`NP-2`)** | Distinct lock/tier glyph + readable label (NOT disabled) | Selectable — opens read-only unlock preview page |
| **Hover / Focused** | Brass hover light (`80 ms`) / double focus ring | `TooltipLayer` shows page or unlock summary |

**Accessibility**: Accessible name appends `", selected"` on active tab and `", locked preview, requires <realm>"` on `NP-2` tabs; switching tabs announces `"<Tab> tab"` via `AccessibilityServer.LIVE_POLITE` (full `TAB_LIST`/`TAB`/`TAB_PANEL` ARIA roles tracked for accessibility pass).

**Implementation notes**: `CharacterWindow._build_tabs()` and sibling tabbed windows. Wrap long tab rows via `HFlowContainer` under `+40%` `en_PSEUDO` if needed at `1280 × 720`.

**When to use**: 2–5 peer pages inside one window. **When NOT to use**: sections of a single scrolling page (use [Section jumps](#section-jumps)) or sub-tabs inside tabs (violates 2-level nesting cap).

---

#### Wood ground and parchment inset
**Category**: Layout · **Status**: Stable · **Used in**: every illustrated window (`Illustrated.ground`, `Illustrated.inset`, `GameWindow.section_in`)

**Description**: Signature Rosewood layout pattern: dark carved wood ground (`#2A1A12`) hosting brass-rimmed parchment insets (`#E3D4AE`–`#D8C7A0`), each led by an uppercase brass-ruled heading.

**Specification**:
- `Illustrated.ground` provides the wood column; each logical group sits in `Illustrated.inset` (parchment `#E3D4AE` with brass frame and thin brass divider under an uppercase heading at `1.35–1.55×` line height).
- `GameWindow.section_in` registers each inset heading as a [Section jumps](#section-jumps) focus stop.
- Text on parchment uses dark ink (`#2B2118`, `10.0:1`); text on wood uses bone (`#E8D9B5`, `12.0:1`). Colours come exclusively from `Illustrated` and `RosewoodTheme`, never hardcoded per window.

**States**:
- **Desktop (`> 1500` layout px)**: supports 2-column inset grids on wide (`0.62`) panels and `1440 px` full screens.
- **Compact (`<= 1500` layout px)**: collapses cleanly into 1 column of insets.

**Accessibility**: Plain `Control` hierarchy preserves native focus, tooltips, and AccessKit heading order; strictly respects Art Bible §4 contrast table (no brass text on parchment, no cinnabar text on wood).

**Implementation notes**: `src/ui/windows/illustrated.gd` (`Illustrated.ground`, `Illustrated.inset`) and `GameWindow.section_in`.

**When to use**: every illustrated side panel, modal, and full-screen workbench. **When NOT to use**: HUD corner strips and map overlays (use carved wood plates).

---

#### Hero painting
**Category**: Data display · **Status**: Stable · **Used in**: `SectWindow`, `AbodeScreen`, `GameMenu` (`Illustrated.framed` + `Illustrated.plaque`)

**Description**: Wide brass-framed place painting across the top of a place/sect/menu window with its title on a separate plaque.

**Specification**:
- `Illustrated.framed(texture, size, fallback)` crops texture to cover a brass frame; title sits on a separate `Illustrated.plaque` over/under the frame — **never** bare text drawn directly on the painting (protects contrast).
- Missing art renders **`PlaceholderArt`** (magenta-and-ink diagonal stripes + `"PLACEHOLDER"` label + tooltip `"PLACEHOLDER · No painting yet"`), never a finished-looking stand-in.

**States**:
- **Loaded**: framed place art + title plaque.
- **Missing Art**: `PlaceholderArt` at identical dimensions (zero layout shift).

**Accessibility**: Strictly decorative (skipped by screen readers because window title and plaque carry the full text); plaque text meets `>= 4.5:1` contrast.

**Implementation notes**: `Illustrated.framed()` + `Illustrated.plaque()` (`src/ui/windows/illustrated.gd`).

**When to use**: windows representing a place, sect, abode, or top-level menu. **When NOT to use**: individual people (use [Portrait frame and round medallion](#portrait-frame-and-round-medallion)).

---

#### Portrait frame and round medallion
**Category**: Data display · **Status**: Stable · **Used in**: `CharacterWindow` (self & NPC), `SectWindow`, `RelationshipsWindow`, `RankingsWindow`, `BeastsWindow`, `AuctionHouse`

**Description**: A person's or authored beast's face: tall brass-framed portrait on subject views, round brass-ringed medallion (`36–96 px`) in lists and cards.

**Specification**:
- `PortraitPicker.texture_for` resolves authored fixed-cast portraits or intentional archetype/realm/sect type portraits (type portraits for ordinary NPCs are by design, not missing).
- Round medallions crop to head-and-shoulders inside a brass ring (`36–96 px`; shrinks to `48 px` in compact layouts where appropriate).
- Dead subjects desaturate/fade the medallion and always show `"†"` + `"died"` in adjacent text (never faded art alone).
- Missing portrait/illustration files render **`PlaceholderArt`** inside the exact frame/ring with tooltip `"PLACEHOLDER · No portrait yet"` (`MEMORY.md:89`).

**States**:
- **Living**: full-colour portrait inside brass frame/ring.
- **Dead**: faded/desaturated + adjacent `"†"` / `"died"` text.
- **Missing Art**: `PlaceholderArt` magenta stripes + `"PLACEHOLDER"` tooltip.

**Accessibility**: Decorative (`focus_mode = NONE` unless wrapped inside an interactive person link); name/status text carries all meaning (`accessibility-requirements.md` Known Intentional Limitations).

**Implementation notes**: `Illustrated.framed`, `Illustrated.medallion`, `PortraitPicker`, and `PlaceholderArt`.

**When to use**: any person or authored spirit beast displayed alongside their name. **When NOT to use**: places (use [Hero painting](#hero-painting)) or items (use [Rarity-framed item tile](#rarity-framed-item-tile)).

---

#### Icon tile
**Category**: Data display · **Status**: Stable · **Used in**: `CharacterWindow` (Thiên phú, Vitals, Combat stats), `SectWindow`, `AbodeScreen`, `WikiWindow`

**Description**: Compact parchment readout tile displaying an optional icon, small label, large figure, and optional short sub-note.

**Specification**:
- Parchment tile inside `Illustrated.grid`; heading-face figure elides rather than wrapping awkwardly; never the sole home of a long explanation (full detail lives in its `TooltipLayer` [Breakdown](#breakdown)).
- Hit/focus target `>= 40 × 40` px; label `>= 14 px`, main value `>= 16 px`.

**States**:
- **Default**: parchment tile + ink value.
- **Hover / Focused**: subtle rim highlight + double focus ring; opens `Breakdown` tooltip (`Q`/`F2`/`Y`).

**Accessibility**: Focus stop with `accessibility_name = "<label> <value> <note>"`; keyboard `Q`/`F2` opens tooltip.

**Implementation notes**: `Illustrated.tile()` inside `Illustrated.grid()` (`src/ui/windows/illustrated.gd`). All labels/numbers formatted via `loc.t()` / `loc.fmt.*`.

**When to use**: 3–6 at-a-glance summary metrics. **When NOT to use**: multi-line explanations or interactive actions.

---

#### Slot card
**Category**: Data display · **Status**: Stable · **Used in**: `CharacterWindow` công pháp slots (`Illustrated.card`)

**Description**: Fixed loadout slot displaying a `72 px` recessed icon frame, slot kind label, wrapped occupant name, and optional sub-line (e.g., layer `L3 / 9`).

**Specification**:
- Parchment card with `72 px` recessed dark frame (empty slot shows bare recessed frame + `"Empty"` text).
- Changing an occupant uses an explicit `[Change]` button opening an [Inline chooser](#inline-chooser) — never drag-only. On NPC / look-only sheets, `[Change]` is disabled or omitted.

**States**:
- **Occupied**: painted icon (or `PlaceholderArt` if file missing) + name + layer sub-line.
- **Empty**: bare recessed frame + `"Empty"`.
- **Hover / Focused**: double focus ring + technique/slot tooltip (`Q`/`F2`/`Y`).
- **Look-only / NPC**: read-only focus stop; `[Change]` locked/disabled.

**Accessibility**: Focus stop with `accessibility_name = "<kind>: <title>, <sub>"`; wraps cleanly at `+40%` expansion.

**Implementation notes**: `Illustrated.card()` (`src/ui/windows/illustrated.gd`).

**When to use**: small fixed loadout sets (4 công pháp slots). **When NOT to use**: variable-length inventories (use [Searchable list](#searchable-list)).

---

#### Trait icon
**Category**: Data display · **Status**: Stable · **Used in**: `CharacterWindow` (self & NPC), `WikiWindow` (`Illustrated.trait_chip`)

**Description** (CK3 trait row): Compact `40 px` painted trait medallion keeping trait rows single-line while full stats and leanings live in its tooltip.

**Specification**:
- `40 × 40` px focusable medallion in a wrapping `HFlowContainer`; no text printed beside the icon so rows remain compact.
- Hover or `Q`/`F2`/`Y` opens `TooltipLayer` showing localized name (+ Hán-Việt), trait group, stat lines, behavioural leanings, opposed trait, and `"Open in wiki"` (`trait:<id>`).
- Missing trait icon file must render **`PlaceholderArt`** (flagging current `Illustrated.trait_chip` null-texture fallback for upgrade).

**States**:
- **Default**: `40 px` painted medallion.
- **Hover / Focused**: lit rim + double focus ring + trait tooltip.
- **Missing Icon**: `PlaceholderArt` at `40 × 40` px with `"PLACEHOLDER"` tooltip.

**Accessibility**: Focus stop (`>= 40 × 40` px) with `accessibility_name = "<name> (<name_vi>), <group>"`; keyboard `Q`/`F2` opens complete trait details.

**Implementation notes**: `Illustrated.trait_chip()` (`src/ui/windows/illustrated.gd`), populated from data-driven `traits.json` via `GameQuery.traits_view`.

**When to use**: rows of character traits. **When NOT to use**: critical stats that must be read without hovering.

---

#### Person card
**Category**: Data display · **Status**: Stable · **Used in**: `RelationshipsWindow` (`RelationshipsWindow._card`)

**Description**: Compact two-column parchment card summarizing one known person: medallion, name link, standing, attitude, and tie badges.

**Specification**:
- Left: `64 px` [round medallion](#portrait-frame-and-round-medallion). Right: bold relation-coloured name link (`"Open <name>"`), `"realm · sect · at place"` line, attitude word + signed number, and a wrapping `HFlowContainer` of [State pills](#state-pill) (`16 px` bone `#E8D9B5` on tie-family dark plates: pinned brass-dark, feud cinnabar `#84191B`, enmity dark red, soft ties jade `#14523B`, debt dark gilt `#5E4316`).
- Dead subjects carry `"†"` and `"died"` in text alongside the faded medallion.

**States**:
- **Living / Dead**: faded medallion + `"† died"` text when dead.
- **Hover / Focused**: double focus ring on card and name link; `Enter`/`A` opens `CharacterWindow` (`Interact` tab).

**Accessibility**: Row-major `Tab` order; accessible name summarizes name, standing, attitude, and ties; all badges meet `>= 4.5:1` text and `>= 3.0:1` plate contrast on parchment.

**Implementation notes**: `RelationshipsWindow._card()`; tie caps respect `ADR-0014` (`6` ordinary / `16` notable).

**When to use**: browsing people with multi-badge relationship states. **When NOT to use**: dense single-line rosters (use [Searchable list](#searchable-list)).

---

#### Podium
**Category**: Data display · **Status**: Stable · **Used in**: `RankingsWindow` (`RankingsWindow._podium`)

**Description**: Three featured cards (`2nd`, `1st`, `3rd`) highlighting the top three entries above a ranked table.

**Specification**:
- Three parchment cards ordered `2nd`, `1st` (`96 px` medallion, larger), `3rd` (`76 px` medallion); each shows medallion, ordinal plaque, clickable name link, `"sect · stage"`, and power rating (`"~"` when provisional/stale, `"—"` when unrated per `ADR-0003`).
- Automatically hidden when layout width `<= compact_width` (`1500` px), while search is active, or when fewer than 3 entries exist.

**States**:
- **Shown (`> 1500` px, `>= 3` rows, no search)**: 3 cards above table.
- **Hidden (`<= 1500` px / searching / `< 3` rows)**: table starts immediately at top.

**Accessibility**: Outer cards use `focus_mode = NONE` so only the name links take focus; ranks 1–3 also appear in the table (accepted duplication for linear scanning).

**Implementation notes**: `RankingsWindow._podium()`; reads pure-peek `RatingService` results via `GameQuery` (`ADR-0003`/`0006`).

**When to use**: ranked leaderboards where top contenders merit visual celebration. **When NOT to use**: lookup lists where the player scans alphabetically.

---

#### Rarity-framed item tile
**Category**: Data display · **Status**: Stable · **Used in**: `InventoryWindow`, `MarketWindow`, `BarterWindow`, `RefiningWindow`, `TalismanScreen`, `BeastsWindow`

**Description** (Path of Exile): Item icon (`56–64 px`) centred on near-black `#1B120C` / `#1E2227` ground inside a rarity-coloured frame with corner stack/state badges.

**Specification**:
- Frame colour uses `LinkStyle.style_of("item", rarity, "wood")` (`>= 3.0:1` non-text contrast against `#1B120C` — never dark `paper` rarity hexes on dark tile ground, and zero outer glow).
- Bottom-right stack count (`"×N"` for `N > 1`, hidden for `1`) or charge numeral (`"2/3"`); top-left corner reserved for state badges (e.g., *Bản Mệnh* `Active`/`Paused` plate `<= 30%` tile area, `>= 11 px` exempt Art Bible §7.6 floor on `#0B0D10` 85% or `16 px` outlined label — zero overlap with bottom-right badge).
- Rarity colour is **never** the sole carrier: adjacent row text and accessible name always print the rarity word (`Phàm..Thánh`).
- Missing icon renders **`PlaceholderArt`** with tooltip `"PLACEHOLDER"`.

**States**:
- **Single / Stacked**: clean tile vs. bottom-right `×N` badge.
- **Natal / Restricted**: top-left corner badge (`Active`/`Paused`) + adjacent [State pills](#state-pill) (`Bound`, `Reserved`, `Consigned`).
- **Missing Art**: `PlaceholderArt` at identical dimensions.

**Accessibility**: Decorative inside a labelled item row (row text & accessible name carry item name, rarity word, count, and badges); hovering opens [Item tooltip](#item-tooltip).

**Implementation notes**: Shared tile helper (`InventoryWindow._item_row` / `Illustrated`); used across all M1 item pickers and trays.

**When to use**: every item row or slot across inventory, crafting, beasts, and markets. **When NOT to use**: non-item metrics (use [Icon tile](#icon-tile)).

---

#### Node card
**Category**: Overlay · **Status**: Stable · **Used in**: `DaoDoScreen` hover card

**Description** (Path of Exile node tooltip): Mouse-transparent floating detail card tracking the hovered or keyboard-selected node on a dense graph canvas.

**Specification**:
- `mouse_filter = MOUSE_FILTER_IGNORE` (never steals canvas clicks); displays node painting, class-coloured title, class & land words, stats, Effects/capabilities, point/refund price, and status line — every line `>= 16 px`.
- Follows pointer (`+22 px` right, `+18 px` below) or anchors beside the keyboard-selected node; flips left/up at viewport edges and clamps inside canvas bounds (`TOP_BAR_SAFE_Y = 74.0`).

**States**:
- **Hidden**: no node hovered/selected.
- **Tracking Pointer / Keyboard Selection**: clamped beside active node; updates in `0 ms` on node change.

**Accessibility**: Accessible name carries node title; full node details also live in the accessible node list panel (since custom-drawn graphs are out of screen-reader scope per `accessibility-requirements.md`).

**Implementation notes**: `DaoDoScreen` overlay node; renders localized strings via `loc.t()` and structured `Breakdown` deltas.

**When to use**: dense graph canvases where hover inspection must never block clicking nodes. **When NOT to use**: ordinary panels or lists (use [Nested lockable tooltip](#nested-lockable-tooltip)).

---

#### Automation toggle
**Category**: Input · **Status**: Draft · **Used in**: herb fields, abode upkeep, sect chores (future)

**Description** (EU5): Optional per-area delegation switch letting the game run repetitive upkeep within explicit player-set limits.

**Specification**:
- Pairs a [Toggle](#toggle) with a plain-word summary of what automation will do, optional limit/share controls (e.g., max stone spend), and a rule that **every automated action logs into the season report**.
- Area remains 100% inspectable and manually overridable at any turn; automation **never** executes irreversible or build-defining decisions (no bonds, no breakthroughs, no spending past configured limits).

**States**:
- **Manual (Off)**: player manages area directly.
- **Automated (On)**: displays `"Auto: <rule summary>"` badge + limit controls; reports actions each season.
- **Paused (Limit Reached / Look-only)**: amber `⚠` status noting why automation skipped this turn.

**Accessibility**: Built from standard [Toggle](#toggle) and [Input field](#input-field) controls; active rule summary included in accessible description.

**Implementation notes**: Persists in save game data; executes deterministically via `GameSession` during season resolution (`ADR-0002`).

**When to use**: repetitive seasonal chores with predictable rules. **When NOT to use**: build-defining or irreversible choices.

---

#### Window sizes
**Category**: Layout · **Status**: Stable · **Used in**: every window and full screen (`assets/data/ui_windows.json`)

**Description** (CK3, EU5): Standardized window modes and width shares so window footprint matches player task and preserves map visibility whenever spatial context matters.

**Specification**: Three window kinds, driven by data (`assets/data/ui_windows.json` `widths`):

| Kind | Host | Size | For | Windows |
|---|---|---|---|---|
| **Side panel** | `WindowHost`, left of map (map stays live on right) | `ui_windows.json` `widths` share of layout width, else `panel_share` (`0.33`) | Inspecting or acting on one subject alongside the map | `0.62`: `CharacterWindow` (self & NPC), `SectWindow`, `RelationshipsWindow`, `RankingsWindow`, `WikiWindow`, `MarketWindow`, `BarterWindow`, `BeastsWindow`; `0.50`: `InventoryWindow`; `0.33`: `PlacesWindow` / province |
| **Full screen** | `FullScreenHost` under persistent Z1 top bar (`56 layout px`; map hidden) | Parchment column `GameWindow.column_width()` (`900` default, `1440 px` two-column workbenches) capped at `layout_width - 80`, or `full_width()` | Dedicated canvas or multi-column workbench/floor | `DaoDoScreen` (full width), `AbodeScreen` (`1440 px`), `RefiningWindow` (`1440 px`), `TalismanScreen` (`1440 px`), `AuctionHouse` (`1440 px`) |
| **Centre window** | `CentreWindow` over dimmed backdrop | Non-blocking beside `0.33` panel (when right space `>= 520 px`): centred right of panel. Blocking modals & any Z7 over `>= 0.50` panel: centred over **full dimmed viewport**, width `clamp(int(0.40 * layout_width), min(480, layout_width - 32), 768)` (`>= 520 px` for `GameMenu` / cards where viewport allows) | Decisions, outcomes, and summaries interrupting the turn | Event card, season summary, focus comparison, `GameMenu` (`GameMenu.fit_height`), `Decision window`, `Craft outcome card` |

- **Strict width clamp**: no window ever grows past its share; both `scroll` and `_side_scroll` MUST use **`ScrollContainer.SCROLL_MODE_SHOW_NEVER`** (flagging `src/ui/windows/game_window.gd:67`'s `_side_scroll = SCROLL_MODE_DISABLED` for fix).
- **Pinned side pane** (`GameWindow.use_side(width, left_side)`): keeps secondary context visible inside the window's share (`InventoryWindow` `380 px`, `WikiWindow` `270 px`, `BeastsWindow` `420 px`, `MarketWindow` Selected pane).
- **Compact layout SSOT (`compact_width = 1500` layout px)**: at `<= 1500` px (including `1280 × 720` @ `100%` and `1920 × 1080` @ `150%`), side panel width shares stay intact while pinned side panes move into the body and two-column layouts fold into a single vertical column.

**States**:
- **Standard (`> 1500` layout px)**: multi-column bodies and pinned side panes active.
- **Compact (`<= 1500` layout px)**: single-column fold; zero horizontal scroll; text floors (`16 px` / `14 px`) preserved.

**Accessibility**: Scaling rule (`UiScale` `75–150%`) clamps layout area to `>= 1280 × 720` so text never shrinks below floors at `>= 100%` scale.

**Implementation notes**: Adding a new window registers its share in `assets/data/ui_windows.json` `widths` (loaded through `GameData`, `ADR-0012`) — never hardcode pixel widths in GDScript.

**When to use**: every new window or full screen. **When NOT to use**: tooltips (`TooltipLayer`) and `FightScreen` (custom board layout).

---

### M1 Game-Specific Patterns

#### Bulk quantity stepper
**Category**: Input · **Status**: Draft · **Used in**: `RefiningWindow` (full-row variant), `MarketWindow` & `BarterWindow` (compact cluster variant), future Brewing / Talismans

**Description**: Drag-free discrete quantity selector pairing an item row or selected-item pane with coarse/fine step buttons and instant fill/clear controls (unifies `refining-window.md:556` and `market-window.md:790`).

**Specification**:
- **Full-row workbench variant** (`RefiningWindow`): pairs a [Rarity-framed item tile](#rarity-framed-item-tile) (`owned / selected`, stack `origin_market`, Structural/Catalyst tag) with `>= 32 × 32` layout px buttons **`−5 / −1 / +1 / +5 / +10 / Fill / Clear`**, plus a list-level header offering deterministic **`[Auto-Fill]`** (Gamepad `X`, lowest qualifying rarity with minimal overshoot) and **`[Clear All]`**.
- **Compact inline cluster variant** (`MarketWindow` `M6` Selected pane, `BarterWindow` `B6t1`): mounts inside `GameWindow.use_side()` as a wrapping `HFlowContainer` of `>= 32 × 32` px buttons **`−10 / −1 / +1 / +10 / Max`** coupled live to iterative slippage/price totals; **auto-hides** cleanly when item stack `qty == 1`.
- Buttons clamp at `[0, max_affordable_or_owned]` and disable cleanly at bounds (never wrapping negative or overflowing cargo/budget).

**States**:
| State | Visual | Interaction |
|---|---|---|
| **Zero (`0`)** | `−` / `Clear` disabled; `+` / `Fill` / `Max` active | Click / `Enter` / `A` increments |
| **Partial (`1..max-1`)** | Selected count highlighted; all applicable steppers active | Updates live mass/slippage preview (`<= 16 ms`) |
| **At Max / Full** | `+` / `Fill` / `Max` disabled; target/cap badge shown | `−` / `Clear` reduces |
| **Single Unit (`qty == 1`, compact)** | Stepper cluster hidden (zero clutter) | Direct buy/sell/add button only |
| **Look-only / Busy** | All steppers disabled with `LockBadge` / busy state | Zero mutation |

**Accessibility**: Every stepper button `>= 32 × 32` px with explicit `accessibility_name` (`"Add 5 Iron Ore, currently 10 of 24"`); updated selected count & total preview announce via `AccessibilityServer.LIVE_POLITE`.

**Implementation notes**: Pure preview math runs on cached `GameQuery` view data (`ADR-0006`); zero `WorldDB` writes until final commit.

**When to use**: selecting quantities across stacked crafting materials, bulk market goods, or barter lots. **When NOT to use**: single-unit unique gear or continuous percentages (use [Slider](#slider)).

---

#### Segmented odds bar
**Category**: Data display · **Status**: Draft · **Used in**: `RefiningWindow`, future Brewing quality odds and Talisman grade odds

**Description**: Horizontal multi-segment probability bar showing tiered crafting/refining outcomes with explicit cap and floor markers (`refining-window.md:557`).

**Specification**:
- Horizontal bar over a recessed `#1B120C` trough divided proportionally into rarity/grade segments (`Phàm`..`Thánh` / `Fail`..`Crit`), always paired with a **printed rarity-word legend and exact percentages** formatted via `loc.fmt.*` (never bar colours alone).
- Renders a vertical **`grade_cap` cutoff marker** (e.g., Mode B `grade_cap <= min(4, tier + 2)` with `"Khí Vận crit disabled"` note when capped) and an explicit **trait floor-clamp marker** (e.g., `forge_scarred` shifting `Phàm → Hạ`).
- Hover / `Q` / `F2` / `Y` opens the full F2 odds [Breakdown](#breakdown) (`Breakdown.to_dict().steps`).

**States**:
- **Normal**: proportional segments + printed `%` legend.
- **Capped (`grade_cap`)**: vertical cutoff line + shaded unreachable tiers + cap word.
- **Floor-Clamped**: floor marker + `"Floored at <grade> (<trait>)"` note.
- **Deterministic (`100%` / `0%`)**: single full segment + printed `"100%"` / `"0%"`.

**Accessibility**: Printed rarity words + percentages + distinct hatching/dividers preserve 100% clarity in greyscale and Coblis red-green mode; focusable summary control reads `"Outcome odds: Common 15 percent, Uncommon 55 percent, Rare 30 percent"`.

**Implementation notes**: Computes segments strictly from the cached preview `Breakdown` dict (`ADR-0006`/`0013`); updates in `<= 16 ms` as materials change.

**When to use**: multi-tier probability previews (refining, alchemy, talismans). **When NOT to use**: deterministic yes/no verdicts (use [Will / won't badge](#will--wont-badge)) or progress bars (use [Progress bar](#progress-bar)).

---

#### Craft outcome card
**Category**: Modal / Feedback · **Status**: Draft · **Used in**: `RefiningWindow` (`R6`), future Brewing & Talisman crafting

**Description**: Post-attempt [Centre window](#centre-window) summarizing crafting results, transparent roll details, mastery progress, and safe repeat/exit paths (`refining-window.md:558`).

**Specification**:
- Displays prominent outcome verdict banner: **`Success`**, **`Khí Vận Crit`** (gilt `#5E4316` seal on parchment; `120 + 180 ms` flash / `1000 ms` static rim shift under RM), **`Safe Failure — Original Treasure Unharmed`** (explicit preservation summary), **`Cracked Billet`**, or non-RNG **`Natal Bond Attuned`** (`0` RNG draws, `0` fuel, `0` XP — hiding roll/fuel/XP/`[Repeat]` blocks).
- Shows optional **`Khí Đạo Level Up`** (or craft mastery level-up) banner when `leveled_up == true`, transparent roll summary (when applicable), resulting [Rarity-framed item tile](#rarity-framed-item-tile) + before/after stat diff, consumed resources, and mastery XP delta.
- Footer buttons: always-enabled **`[Back to Workbench]`**, post-turn state-checked **`[Repeat / Forge Again]`** (hidden on non-repeatable outcomes like Natal attunement; re-reads live state and disables with reason if an event opened, focus `< 50%`, or materials/stones ran out), and **`[Return to Map]`**.

**States**:
- **Success / Khí Vận Crit**: resulting item + stat diff + optional Level Up banner + all 3 footer buttons.
- **Safe Failure**: explicit unharmed confirmation + preserved tier/grade/equip/Natal state + `[Back to Workbench]`, state-checked `[Repeat]`, `[Return to Map]`.
- **Non-RNG Attunement**: hides odds/fuel/XP/`[Repeat]`; shows `[Back to Workbench]` and `[Return to Map]`.

**Accessibility**: Modal focus moves to `[Back to Workbench]` on open; outcome verdict and any Level Up banner announce immediately via `AccessibilityServer.LIVE_ASSERTIVE`; `Esc` dismisses to workbench (`EscRouter`).

**Implementation notes**: Subclass/mode of `CentreWindow` populated strictly from `GameSession` action `result` + refreshed `GameQuery` state (`ADR-0006`).

**When to use**: summarizing any 1-season or multi-season crafting resolution. **When NOT to use**: 0-season instant actions like learning a blueprint (use [Reply strip](#reply-strip) or [Toast](#toast)).

---

#### Multi-material substrate and catalyst slot picker
**Category**: Input · **Status**: Draft · **Used in**: `TalismanScreen` (`NP-1`), `RefiningWindow` (Tab 2 Blueprints & Tab 3 Tier Raise), future Alchemy

**Description**: Dual-section material selector cleanly separating qualifying structural mass (`V_struct` / `V_mat`) from an optional single-unit catalyst slot (`V_cat`) (`talisman-screen.md:641`).

**Specification**:
- **Structural section (`V_struct` / `V_mat`)**: enforces `min_rarity[tier]` floor (excluding `linh_thach_khoang`, `bound`, `reserved`, `consigned`), displays a live [Progress bar](#progress-bar) toward required mass, and supports deterministic **`[Smart Default]` / `[Auto-Fill]`** plus click-to-assign manual overrides.
- **Catalyst section (`V_cat`, optional)**: single-unit slot (`rarity >= 1`) clearly decoupled from structural mass so catalysts never inflate structural value or alter `origin_market` (Formula I).
- Surfaces non-blocking [Inline warning banners](#inline-warning-banner) for surplus non-refund overshoot, `origin_market` stack splits, and inline R2–R4 sourcing hints when stock is short.

**States**:
- **Insufficient Mass**: mass bar `< 100%`; commit disabled with exact shortfall; sourcing hint displayed.
- **Met (Optimal)**: `100%` structural mass met; optional catalyst slot empty or filled.
- **Overshoot / Mixed Origin**: displays amber `⚠` [Inline warning banner](#inline-warning-banner) (and arms `Confirm in place` when overshoot crosses threshold `ρ >= 2.0` or uses `> min_rarity`).
- **Look-only / Busy**: click-to-assign and `[Smart Default]` disabled.

**Accessibility**: 100% click/keyboard/gamepad operable (zero drag required); every slot and candidate row exposes rarity word, unit value, `origin_market`, and assigned count; live mass updates announce via `LIVE_POLITE`.

**Implementation notes**: Reads eligible stacks from `GameQuery`; preserves `V_struct` vs `V_cat` separation in submitted `material_selection` payload.

**When to use**: crafting recipes with separate structural mass and optional catalyst bonuses. **When NOT to use**: structural-only forging (`RefiningWindow` Tab 1 hides the catalyst section).

---

#### Safety latch toggle
**Category**: Input · **Status**: Draft · **Used in**: `TalismanScreen` (`NP-3a`) Foreseen/Ambush Fight Preparation (*Phù Bảo* latch)

**Description**: High-stakes two-state `SAFE ↔ ARMED` opt-in guard preventing accidental discharge of costly or risky emergency items (`talisman-screen.md:643`).

**Specification**:
- Always initializes to **`SAFE`** on every encounter (never remembered as `ARMED` across fights).
- Displays explicit uppercase state word + distinct glyph (`🛡 SAFE` in dark jade/wood vs. `⚠ ARMED` in cinnabar/amber) alongside inline risk disclosure (`pb_windup`, `qi_cost`, and `gap >= 1` Blood-Essence HP cost).
- Click, `Enter`/`Space`, or Gamepad `A` flips between `SAFE` and `ARMED` with immediate visual and accessible-name change. Stays **interactive** on Foreseen/Ambush Fight Prep even under `NP-4` partitioned [Look-only lock](#look-only-lock).

**States**:
- **SAFE (Default)**: recessed/wood guard plate + `SAFE` + shield glyph; item will not auto-fire in combat.
- **ARMED**: lit cinnabar/amber warning plate + `ARMED` + `⚠` glyph + inline Blood-Essence/windup disclosure.
- **Disabled (No Eligible Item / `0` Charges)**: flat muted outline + reason (`"No charged Phù Bảo equipped"`).

**Accessibility**: Explicit toggle state + full risk text in `accessibility_name`; flipping to `ARMED` announces risk summary via `AccessibilityServer.LIVE_ASSERTIVE`.

**Implementation notes**: Bound to Fight Preparation opt-in payload (`talisman-screen.md:627`); zero mutation to `WorldDB` until fight starts.

**When to use**: opt-in emergency combat triggers that burn scarce charges or player health. **When NOT to use**: ordinary preferences (use [Toggle](#toggle)).

---

#### Escrow chip
**Category**: Data display · **Status**: Draft · **Used in**: `TalismanScreen` (`NP-3b` active sealing job), `MarketWindow` / `AuctionHouse` (`A5` locked escrow)

**Description**: Persistent status pill reporting currency or items temporarily held in escrow during multi-season jobs or live auctions, with explicit restoration guarantees (`talisman-screen.md:644`).

**Specification**:
- Renders a dark-backed pill (`#2A1A12` with brass rim, `16 px` bone `#E8D9B5` text) displaying escrowed totals (e.g., `"Escrow: 400 stones · 2 items"` or `"Spendable 1,200 · Locked Escrow 400"`).
- Hover / `Q` / `F2` / `Y` opens `TooltipLayer` detailing every escrowed stack (`reserved: true`), remaining job/auction duration, and exact **Cancel & Death restoration guarantees** (e.g., `reserved_ink` restored to both DB `p_rec["linh_thach"]` and live `player.linh_thach` purse, `reserved_items` unflagged and re-merged by `stack_key` with `0` `Sealing Exhaustion`).

**States**:
- **Active Escrow**: visible pill with amounts + lock/seal glyph + detailed tooltip.
- **Zero Escrow**: hidden (or shows `"Escrow: 0"` inside Auction purse summary).

**Accessibility**: Focusable control with full accessible name (`"Locked escrow, 400 spirit stones, 2 reserved items; restored on cancel or death"`); `>= 16 px` bone on `#2A1A12` (`12.0:1`).

**Implementation notes**: Reads strictly from `GameQuery` (`sealing_job` / `auction` state, `ADR-0006`). Never confuses escrowed stones with spendable balance.

**When to use**: any active multi-season reservation, consignment deposit, or auction bid hold. **When NOT to use**: permanently spent resources.

---

#### Inline warning banner
**Category**: Feedback · **Status**: Draft · **Used in**: `TalismanScreen` (`NP-5`), `RefiningWindow`, `MarketWindow`, `BeastsWindow`

**Description**: Persistent, non-blocking amber `⚠` advisory strip alerting the player to a standing risk, cap, or side effect without blocking interaction (`talisman-screen.md:646`).

**Specification**:
- Full-width wrapped banner inside its section using **Art Bible §4 amber** (`#6E4600` ink/border on `#E3D4AE` parchment; `#E0A040` on `#2A1A12` wood — never `#E0A040` on parchment) prefixed with `⚠`.
- **Persistent until resolved**: unlike timed `2.0 s` [Refusal notes](#refusal-note), an `Inline warning banner` stays visible as long as the underlying condition holds (e.g., `focus_yield_share < 0.50`, surplus non-refund, `player_reserve > effective_npc_cap`, `B_swarm` overload, `pen.state == "fading"`, travel cap truncation, unguarded *Phù Bảo*).
- Never blocks reading or non-conflicting actions.

**States**:
- **Hidden**: condition absent (`0 px` height).
- **Visible (Advisory)**: amber `⚠` strip (`16 px` wrapped text, `>= 4.5:1` contrast).
- **Critical Overload**: cinnabar `#84191B` border + `⚠` + exact impact summary (e.g., reverse-priority trim count).

**Accessibility**: Focusable for screen-reader inspection; transitions from hidden to visible announce via `AccessibilityServer.LIVE_POLITE` (or `LIVE_ASSERTIVE` for overload/loss warnings).

**Implementation notes**: Rendered reactively from `GameQuery` preview flags; wraps cleanly at `+40%` `en_PSEUDO` without clipping.

**When to use**: standing non-blocking warnings about caps, waste, overload, or sub-optimal setup. **When NOT to use**: transient post-click failures (use [Refusal note](#refusal-note)).

---

#### Multi-item value picker
**Category**: Modal / Input · **Status**: Draft · **Used in**: `BeastsWindow` (`Advance Realm` / `Devouring Evolution`), reusable in Alchemy and Artifact Refining

**Description**: Full-viewport [Decision window](#decision-window) modal variant for assembling a multi-item material contribution toward a numeric value threshold (`beasts-window.md:603`).

**Specification**:
- Centred over full dimmed viewport (`clamp(int(0.40 * layout_width), min(480, layout_width - 32), 768)`).
- Top summary: `"Spends 1 season"` + stone fuel cost, target value [Progress bar](#progress-bar) (`V_core` / `V_evolve`), `min_rarity[target]` floor badge, and required-catalyst checkmark (`✓`/`✗`, e.g., `>= 1` `resource_kind == "beast"`).
- Body: `Ctrl+F` diacritic-folded (`TextNorm.fold()`) [Searchable list](#searchable-list) of eligible stacks (excluding `linh_thach_khoang`, `bound`, `reserved`, planted herbs, breakthrough main herbs), each showing [Rarity-framed item tile](#rarity-framed-item-tile), discounted credit value (e.g., `herb_credit`), and a `SpinBox` quantity input (`>= 32 px`).
- Bottom preview: running overshoot warning, live F2 odds [Breakdown](#breakdown), and dual **success / failure outcome lines** (e.g., `0.20×` vs `0.60×` survivor counts and `"Swarm Sovereign: Already Awakened"` preservation branch).
- Footer: `[● Cancel]` (left, initial focus) + cinnabar primary commit button (disabled until value & catalyst checks pass).

**States**:
- **Under Target / Missing Catalyst**: commit disabled with exact shortfall; unmet check marked `✗`.
- **Target Met**: commit enabled; shows live odds and dual outcome preview.
- **Overshoot**: displays amber `⚠` [Inline warning banner](#inline-warning-banner) with wasted value.
- **No Eligible Stock**: empty-state guidance + `[Cancel]`.

**Accessibility**: Modal focus trap; `Ctrl+F` IME-safe search; `SpinBox` supports Gamepad `A` edit / `D-Pad` step / `B` exit; `Esc` unwinds search → tooltip → modal cancel.

**Implementation notes**: Opened by host (`MapScreen`) via `GameQuery.companion_materials(...)` strictly when `not TurnController.resolving` (`ADR-0006`); submits `material_selection: Array[{id: String, qty: int}]`.

**When to use**: selecting weighted combinations of heterogeneous items to hit a value threshold with failure/odds stakes. **When NOT to use**: single-item picks (use [Inline chooser](#inline-chooser)).

---

#### Budget-coupled quantity slider
**Category**: Input · **Status**: Draft · **Used in**: `BeastsWindow` Tab 2 swarm deployment (`B_swarm` load budget)

**Description**: Two-line composite numeric control coupling an `HSlider`, `SpinBox`, and 5 quick-preset chips live to a shared capacity meter (`beasts-window.md:604`).

**Specification**:
- **Line 1**: [Slider](#slider) (`HSlider`) + paired numeric [Input field](#input-field) (`SpinBox`) + live load contribution readout (`"Load 14 / 40 · Share 35%"`).
- **Line 2**: wrapping `HFlowContainer` of `>= 32 × 32` px quick preset chips **`[0]` `[Min]` `[50%]` `[Max Fit]` `[All]`** (`Max Fit` computes largest count staying within remaining shared `B_swarm` budget).
- Updates the parent pool's [Progress bar](#progress-bar) and threshold warnings (e.g., `N_deploy_min` payload suppression or `⚠ OVERLOAD` reverse-priority trim) in `<= 16 ms` on every adjustment.
- Gamepad: `A` enters edit mode on `HSlider`/`SpinBox`, `D-Pad ←/→` steps, `B` exits edit mode; preset chips are direct `D-Pad` + `A` buttons.

**States**:
- **Within Budget**: normal fill + live share readout.
- **Below Minimum (`0 < N < N_deploy_min`)**: amber `⚠` inline payload-suppression warning.
- **Over Shared Budget**: triggers parent `⚠ OVERLOAD` banner showing trimmed `N_eff`.
- **Locked / Dormant / Heirloom-Locked**: all controls disabled with reason tooltip.

**Accessibility**: `HSlider`, `SpinBox`, and each preset chip have clear `accessibility_name`s (`"Set Gold-Back Beetles deployment to Max Fit, 180"`); crossing threshold or overload announces via `LIVE_ASSERTIVE`.

**Implementation notes**: Pure preview computation until commit/save; zero direct `WorldDB` writes (`ADR-0006`).

**When to use**: allocating numeric shares across multiple entries competing for one shared budget. **When NOT to use**: independent preference sliders (use [Slider](#slider)).

---

#### Priority-ordered roster row
**Category**: Input · **Status**: Draft · **Used in**: `BeastsWindow` Tab 2 insect colony priority, slot order editors

**Description**: Drag-free priority list row pairing deterministic `#1..#k` rank badges with explicit `[↑]` and `[↓]` reorder buttons (`beasts-window.md:605`, `accessibility-requirements.md:128`).

**Specification**:
- Each row leads with a visible rank badge (`#1`, `#2`, …) and two `>= 32 × 32` layout px buttons **`[↑]` (Move Up)** and **`[↓]` (Move Down)**.
- `[↑]` is disabled on `#1`; `[↓]` is disabled on `#k`. Activating `[↑]`/`[↓]` swaps priority immediately, recalculates downstream priority-dependent previews (such as `B_swarm` reverse-priority trim), and **keeps keyboard/gamepad focus on the same button of the moved row** so multi-step moves require zero re-navigating.

**States**:
- **First (`#1`)**: `[↑]` disabled, `[↓]` enabled.
- **Middle (`#2..#k-1`)**: both `[↑]` and `[↓]` enabled.
- **Last (`#k`)**: `[↑]` enabled, `[↓]` disabled.
- **Single Row (`k == 1`) / Look-only Locked**: both buttons disabled with reason tooltip.

**Accessibility**: Accessible names include target rank (`"Move Gold-Back Beetles up to priority 1"`). Moving announces `"Gold-Back Beetles moved to priority 1 of 3"` via `AccessibilityServer.LIVE_POLITE`. Satisfies WCAG drag-alternative commitment natively.

**Implementation notes**: Emits deterministic priority array/swap action; zero mouse-drag requirement.

**When to use**: ordered rosters or slot sequences where priority drives gameplay rules. **When NOT to use**: alphabetical or stat-sorted tables (use [Searchable list](#searchable-list) column sort).

---

#### State pill
**Category**: Data display · **Status**: Draft · **Used in**: `BeastsWindow`, `MarketWindow`, `BarterWindow`, `InventoryWindow`, `RelationshipsWindow`, `CharacterWindow`

**Description**: Generalized dark-tinted, word-bearing status/restriction badge designed specifically for `#E3D4AE`–`#D8C7A0` parchment surfaces (unifies `beasts-window.md:606`, `market-window.md:794` `Text status pill`, and `Person card` tie badges).

**Specification**:
- Compact rounded plate inside a wrapping `HFlowContainer` using **`16 px` bone `#E8D9B5` text** (plus optional leading glyph) on one of five high-contrast dark plates:
  - **Cinnabar `#84191B`**: danger, feud, injured, `Rule 18`, embargoed/closed, overload.
  - **Dark Jade `#14523B`**: active, friendly, soft tie, Natal active, protected.
  - **Lapis `#1F4580`**: role tags, consigned, reserved, auction provenance (`0.80×`).
  - **Dark Gilt `#5E4316`**: debt, warning, paused, provenance/elixir caps (`0.55× Shelf`, `0.79× Elixir`, `Pool Low`).
  - **Rosewood `#2A1A12`** (with `#C9A25A` brass rim): neutral metadata (`Bound`, `Equipped`, `Planted`, `Locked`, `Pinned`).
- Achieves **`>= 6.5:1` text contrast** (bone on dark plate) and **`>= 5.5:1` plate-to-parchment non-text contrast** (WCAG SC 1.4.11) on `#E3D4AE`–`#D8C7A0`.
- Replaces [Status chip](#status-chip) for **all** word-bearing tags on parchment (reserving `#5BD66B`/`#E5384F` strictly for dark combat tiles).

**States**:
- **Static Pill**: read-only badge; optional hover/`Q` tooltip explaining the rule (e.g., `"0.55× Shelf — market-bought items resell at most 55%"`).
- **Interactive Pill** (e.g., `Claim (N)`): adds brass hover light and double focus ring (see [Inline claim pill](#inline-claim-pill-and-non-decaying-claim-box-inset)).

**Accessibility**: Never relies on plate colour alone — always prints the status word (and optional glyph); `>= 16 px` text; included in parent row's accessible name or focusable when carrying its own tooltip.

**Implementation notes**: Standard factory helper on `Illustrated` (aligned with `GameWindow.lock_badge()` upgraded to `16 px` bone on `#2A1A12`/brass). All labels via `loc.t()`.

**When to use**: any word-bearing tag, restriction, provenance cap, or tie family badge on parchment. **When NOT to use**: dark-board combat icon pips (use [Status chip](#status-chip)).

---

#### Two-sided barter tray and live fairness meter
**Category**: Input / Data display · **Status**: Draft · **Used in**: `BarterWindow` (`market-window.md:791`)

**Description**: Paired two-sided item exchange trays with bidirectional Spirit Stone boot, async off-thread NPC appraisal, and a colourblind-safe fairness meter.

**Specification**:
- **Dual trays**: Left = `"Your Offer"` (player's eligible items; excludes `bound`, `reserved`, `consigned`, equipped, spent *Phù Bảo*, living beasts/colonies; arms Natal-reset multi-warning confirm on unbound `c.natal_item_id`); Right = `"Their Offer"` (NPC's attitude-gated surplus: `warm >= 10` Tier-2 non-unique, `friendly >= 30` named/unique; explicit Rule 9 note `"Equipped items are never offered"`).
- **Bidirectional Spirit Stone Boot**: `You add` / `They add` numeric [Input fields](#input-field) + **`[Match Balance]`** helper button (clamped to NPC's `cash_max` / `30%` boot cap; displays `"NPC has 0 spare stones"` when `cash_max == 0`).
- **Async appraisal & stale split (`ADR-0006`)**: clicking **`[Propose / Appraise Barter]`** dispatches one off-thread `BackgroundCall` Stage-2 mirror appraisal (`"Appraising…"` busy state; static icon under RM). Changing **either item tray** marks the cached appraisal **`Stale`** (requiring re-appraisal before commit); adjusting **only Spirit Stone Boot** recomputes live fairness immediately without invalidating the cached appraisal.
- **Recessed-trough Fairness Meter**: fills render strictly inside a dark recessed trough (`#1B120C` / `#2A1A12`, `>= 3.0:1` non-text contrast — never light green `#5BD66B` directly on `#E3D4AE` parchment) paired with a [Will / won't badge](#will--wont-badge) (`"✓ Will accept"` vs. `"✗ Short by <X> stones"`) and hover/`Q` F7 valuation [Breakdown](#breakdown).
- Commit uses Cancel-first [Confirm in place](#confirm-in-place) (with multi-warning merge if unbound Natal Treasure is included).

**States**:
- **Unappraised / Empty**: fairness meter neutral (`"Select items and Appraise"`); commit disabled.
- **Appraising (Busy)**: `"Appraising…"` (`TooltipLayer.busy` true); tray edits & commit disabled.
- **Appraised — Fair (`✓ Will accept`)**: recessed meter filled past threshold + commit enabled.
- **Appraised — Short (`✗ Short by <X>`)**: recessed meter short + `[Match Balance]` hint + commit disabled.
- **Stale (Trays Modified)**: amber `⚠` [Inline warning banner](#inline-warning-banner) `"Offer changed — Appraise again"`; commit disabled.
- **Look-only / Stale NPC (Moved/Dead)**: read-only banner; all edits and buttons disabled.

**Accessibility**: `LIVE_POLITE` announces appraisal completion and boot-adjusted balance; `LIVE_ASSERTIVE` announces refusal/stale-NPC errors; recessed trough + `✓`/`✗` + shortfall text pass greyscale and Coblis red-green audits.

**Implementation notes**: Z6 `BarterWindow` (`width: 0.62`, max 2-level nesting from `CharacterWindow` → `Trade`). Appraisal runs via single-job `BackgroundCall` (`ADR-0006`).

**When to use**: asymmetric two-sided NPC item-and-currency negotiations. **When NOT to use**: fixed-price Tier-1 market buys/sells (use [Bulk quantity stepper](#bulk-quantity-stepper)).

---

#### Turn-stepped English auction floor
**Category**: Layout / Input · **Status**: Draft · **Used in**: `AuctionHouse` (`FullScreenHost` `A1–A6`, `market-window.md:792`)

**Description**: Zero-timer turn-stepped sequential lot bidding screen with spendable-vs-escrow purse accounting, mutually exclusive bid controls, and explicit lot/final settlements.

**Specification**:
- Hosted in `FullScreenHost` (`1440 px` column under persistent Z1 top bar); **zero real-time timers** — every bidding round advances solely on player bid/pass.
- **Purse & Escrow strip (`A5`)**: displays spendable stones beside a focusable [Escrow chip](#escrow-chip) (`"Spendable X · Locked Escrow Y"`) with `Breakdown` tooltip.
- **Lot card & Rival bidders**: displays [Rarity-framed item tile](#rarity-framed-item-tile), provenance/manual cap notice (`"Market-bought manual (max 0.55× resale)"`), current leader, and rival bidder names (clicking or pressing `Q`/`F2` opens nested `TooltipLayer` — never navigates away to Z6 mid-auction).
- **Mutually exclusive bid controls**:
  - **`[Opening Bid]`** (shown when no leader exists) OR **`[+Min Step]`** (when leader exists).
  - **`[Custom Bid]`** ([Input field](#input-field) `SpinBox` `>= min_next_bid`).
  - **`[All-In Bid]`** (enabled strictly when `current_bid < spendable < current_bid + step`).
  - **`[Pass Lot]`** (skips remaining rounds for this lot).
  - **`Consignor Spectator` mode**: on the player's own consigned lot, all bid buttons disable with `"Your consigned lot (spectating)"` while `[Advance Round]` / `[Resolve Lot]` steps NPC bidding.
- **Interstitials & Exit Guard**:
  - **Lot Settled**: shows hammer price, `fee_eff`, `seller_net` / payout, escrow release/credit/forfeit, Claim Box overflow notice if cargo full, and `[Next Lot]` / `[View Final Summary]`.
  - **Auction Concluded (Final Settlement Summary)**: per-lot outcome table, net totals, Claim Box notice, and `[Finish Auction]` (exits immediately without leave confirmation).
  - Mid-auction `← Back to map` or `Esc` triggers `ask_leave()` confirmation (Cancel-first) before leaving.

**States**:
- **Bidding Active**: bid controls enabled per mutual-exclusivity rules; outbids raise a non-auto-dismissing assertive banner.
- **Consignor Spectator**: bid buttons disabled; watch NPCs bid on own lot.
- **Lot Settled**: settlement card with `[Next Lot]` / `[View Final Summary]`.
- **Auction Concluded**: final summary with `[Finish Auction]`.
- **Look-only Locked**: all bid/advance controls disabled with `LockBadge`.

**Accessibility**: `R3` [Inspect mode](#inspect-mode) on gamepad; outbid banner and lot settlement announce via `AccessibilityServer.LIVE_ASSERTIVE`; every lot card, rival, and purse figure is keyboard-reachable.

**Implementation notes**: Reads the 21st `WorldDB` table `"auctions"` strictly through `GameQuery` (`ADR-0006`/`0011`); entering emits `action_requested("auction_enter", [auction_id])` guarded by `BackgroundCall`.

**When to use**: live turn-stepped regional auctions (`#20`). **When NOT to use**: standard fixed-price shops or 1-on-1 barter.

---

#### Inline claim pill and non-decaying claim box inset
**Category**: Feedback / Container · **Status**: Draft · **Used in**: `MarketWindow` (`M2` + `M2c`, `market-window.md:793`)

**Description**: Zero-extra-height status-bar pill (`Claim (N)`) expanding an in-panel pickup drawer for waiting overflow or post-auction deliveries without spawning a 3rd nested window.

**Specification**:
- **Pill (`M2`)**: appears in the settlement window's status row strictly when `N >= 1` held lots exist in `"claim:<place_id>:<player_id>"` (hidden when `N == 0`). Styled as an interactive [State pill](#state-pill) (`#5E4316` gilt or `#1F4580` lapis with `16 px` bone text and brass hover rim).
- **Claim Box inset (`M2c`)**: toggling the pill expands an in-panel parchment drawer (`<= 136 px` compact height above the list, or swapping the main body `M5` below `compact_width = 1500` px) — strictly honoring the **2-level nesting cap**.
- Lists every held lot with its **non-decay guarantee** (`"Held safely — never decays"`), item weight, current cargo headroom, and **`[Collect]`** button.
- `[Collect]` transfers fitting items immediately **even under `Embargoed` or `Closed` market status**; if over carry capacity, refuses atomically with `"Cargo full — free <X> wt first"` + inline `[Inventory ›]` link. Pill disappears automatically when `N == 0`.

**States**:
- **Hidden (`N == 0`)**: pill omitted (`0 px` overhead).
- **Waiting (`N >= 1`, Collapsed)**: `Claim (N)` pill visible in status bar.
- **Expanded**: Claim Box inset visible with per-lot `[Collect]` buttons; `Esc` collapses inset before closing `MarketWindow`.
- **Cargo Full Refusal**: inline refusal note + `[Inventory ›]` link; lot stays safely held.
- **Look-only Locked**: inset remains readable; `[Collect]` disabled with `LockBadge`.

**Accessibility**: Pill exposes `"Claim box, N items waiting, collapsed/expanded"` toggle state; expanding moves focus to first `[Collect]` button and announces via `LIVE_POLITE`; collapsing returns focus to the pill.

**Implementation notes**: Reads `"claim:<place_id>:<player_id>"` via `GameQuery`; `[Collect]` emits a single atomic action (`ADR-0006`).

**When to use**: surfacing place-bound overflow or post-auction pickups inside an existing settlement window. **When NOT to use**: global map-wide alerts (use [Alert row](#alert-row)).

---

### Menu, Save & Reference Patterns

#### Paged modal
**Category**: Modal / Navigation · **Status**: Stable · **Used in**: `GameMenu` (Menu / Save / Load / Settings, `game-menu.md:17`)

**Description**: Single-frame modal hosting sub-pages with an explicit `[← Back]` header action rather than stacked popups or `WindowHost` history.

**Specification**:
- Hosted in [Centre window](#centre-window) (`>= 520 px` wide, height fitted by `GameMenu.fit_height`).
- Navigating to a sub-page swaps content inside the same frame (`motion_fast`, `0 ms` RM) and focuses the sub-page's first control; `[← Back]` or `Esc` returns to the root Menu page (and `Esc` on root closes the modal).
- Supports restricted variants (`Settings only` mid-fight; read-only `"ended"` mode when `playthrough_status == "ended"`).

**States**:
- **Root Page**: primary menu actions + `Hero painting` banner + world seed copy row.
- **Sub-Page**: `[← Back]` button + scrollable page body (`SCROLL_MODE_SHOW_NEVER`) + persistent `M4` status strip.
- **Busy (Saving / Loading)**: `Esc` and page switches consumed with `loc.t("err.busy.season_resolving")`.

**Accessibility**: Sub-page transition announces new page heading via `LIVE_POLITE` and moves focus to first interactive element.

**Implementation notes**: `GameMenu` (`src/ui/windows/game_menu.gd`).

**When to use**: utility modals with 2–4 shallow sub-pages (Game Menu). **When NOT to use**: gameplay entity browsing (use [Side panel with history](#side-panel-with-history)) or peer workspace views (use [Tab bar](#tab-bar)).

---

#### Save row
**Category**: Data display / Input · **Status**: Stable · **Used in**: `GameMenu` Save & Load pages (`game-menu.md:17`, `ADR-0011`)

**Description**: Structured save-slot card showing sidecar metadata, mode/status pills, and safe overwrite/load/delete actions.

**Specification**:
- Displays slot name, character name, realm/stage, year/season, world seed, timestamp, and [State pills](#state-pill) for playthrough mode (`One Life` / `Continue`), `Autosave` (`autosave_1..K`), `Ended` (opens read-only), or `Incompatible / Corrupt` (disabled Load, Delete allowed).
- Primary action (`[Load]` or `[Overwrite]`) + destructive `[Delete]` button (always routes through Cancel-first [Confirm in place](#confirm-in-place) deleting both `<slot>.json` and sidecar `meta/<slot>.json`).
- Overwrite collision detection is **case-insensitive** on Windows and routes slot names through `TextNorm.safe_slot_stem(text, 64)` (`ADR-0010`/`0011`).

**States**:
- **Valid Slot**: Load/Overwrite and Delete enabled.
- **Autosave Slot**: marked `Autosave`; Load enabled; manual overwrite warned or routed to new manual name.
- **Ended Slot**: marked `Ended (Read-only)`; Load opens chronicle/world inspection.
- **Incompatible / Corrupt**: Load disabled with exact reason (`"Incompatible save version"` / `"Corrupt save file"`); Delete enabled.

**Accessibility**: Row exposes full summary (`"Slot autumn_12, Lâm Phong, Trúc Cơ L3, Year 1204 Autumn, One Life"`); overwrite/delete confirmations announce via `LIVE_ASSERTIVE`.

**Implementation notes**: Populated by `GameMenu._save_rows()` from `meta/<slot>.json` sidecars with `save_mtime`/`save_size` staleness guards (`< 200 ms`, `ADR-0011`).

**When to use**: Save and Load slot lists. **When NOT to use**: general item lists.

---

#### Setting row
**Category**: Settings · **Status**: Stable · **Used in**: `GameMenu` Settings (`game-menu.md:17`)

**Description**: Consistent two-column setting row pairing a clear label (and optional sub-hint) on the left with one standard control on the right.

**Specification**:
- Left (`~45–55%`): `16 px` setting name + optional `14 px` helper note (`AUTOWRAP_WORD_SMART`, `+40%` expansion safe).
- Right (`~45–55%`): one [Toggle](#toggle), [Slider](#slider), [Dropdown / Select](#dropdown--select), or key-rebind capture button (`>= 32 px` tall).
- Key-rebind capture rows listen for next key/button, warn inline on binding conflicts (`LIVE_ASSERTIVE`), and cancel capture on `Esc` without closing Settings.

**States**:
- **Default**: label + live control.
- **Modified / Conflict Warning**: inline amber `⚠` conflict note showing colliding action + `[Swap]` / `[Cancel]`.
- **Locked (Busy)**: e.g., Locale dropdown disabled during `BackgroundCall` with `"Not while the season resolves."`.

**Accessibility**: Label explicitly linked to control's `accessibility_name`; `Tab` visits controls cleanly top-to-bottom.

**Implementation notes**: Writes to `PlayerSettings` (`user://settings.cfg`); `enabled_locales` injected before `_clamp()` (`ADR-0010`).

**When to use**: every preference in Settings. **When NOT to use**: gameplay actions.

---

#### Illustrated index and entry header
**Category**: Layout · **Status**: Stable · **Used in**: `WikiWindow` (`W2` + `W3a` Contents, `wiki.md:11-45`)

**Description**: Two-pane reference layout pairing a `270 px` pinned left `Contents` outline with a searchable category index or an illustrated `112 px` `EntryArt` header.

**Specification**:
- Above `compact_width` (`1500` px), `GameWindow.use_side(270, true)` pins the expandable `Contents` tree on the left while the right body displays either the searchable Index (`32 px` medallions/icons beside links) or the selected Entry. Below `1500` px, `Contents` folds cleanly into the body.
- Entry sticky header shows a `112 px` framed `EntryArt` icon (omitted with `0 px` gap when artless; `PlaceholderArt` if asset path is broken) beside the localized title (`"<Title> (<name_vi>)"`), summary, and `← Index` link.
- Cross-links (`[[key|words]]`) navigate within the wiki as `WindowHost` history steps.

**States**:
- **Index View**: sticky `Ctrl+F` search + `"N matches"` live count + categorized links.
- **Entry View**: `112 px` `EntryArt` (when present) + structured sections + clickable `[[key|words]]` links.
- **Compact (`<= 1500` px)**: single-column fold; `SCROLL_MODE_SHOW_NEVER` horizontal.

**Accessibility**: Focus lands on `W2` Search on Index and first interactive link on Entry; `Contents` categories expose expanded/collapsed state.

**Implementation notes**: `WikiWindow` (`src/ui/windows/wiki_window.gd`); reads strictly from frozen `GameData` (`ADR-0012`) and `Loc` (`ADR-0010`).

**When to use**: in-game encyclopedia, glossary, and tutorial persistence pages. **When NOT to use**: live entity inspection (use [Side panel with history](#side-panel-with-history)).

---

### Composite Visual Craft Patterns (Ratified 2026-12-13)

#### Portrait banner row
**Category**: Layout · **Status**: Stable · **Used in**: `SectWindow`, `CharacterWindow` (self & NPC), `BeastsWindow`

**Description**: Proportion-locked two-column hero header pairing a framed portrait + docked dark-wood nameplate on the left with an identity column and [Responsive stat strip](#responsive-stat-strip) on the right, keeping both columns balanced without floating parchment void (`R-5`).

**Specification**:
- Left column: `116–130 px` brass-framed portrait inside a dark rosewood socket (`#22150E`, `1–2 px` `#C9A25A` rim, optional `frame_portrait_hero.png`) + docked `28 px` dark-wood nameplate footer (`~168 px` total height).
- Right column: localized name/title/rank metadata + compact [Responsive stat strip](#responsive-stat-strip). Both columns MUST terminate within `<= 24 layout px` at `1280×720` and `1920×1080`.
- Multi-line lore, holdings, and trait rows MUST flow full-width beneath the split row rather than stretching the right column.

**States**:
- **Default**: balanced portrait + identity + stat strip at `<= 24 px` height delta.
- **Dead / Missing Art**: desaturated portrait with `"†"` / `"died"` text (`Portrait frame and round medallion`), or `PlaceholderArt` if expected art is broken on disk.

**Accessibility**: Portrait decorative (`focus_mode = NONE`); nameplate and right-side metadata expose full localized summary via `loc.t()`.

**Implementation notes**: `Illustrated.portrait_banner_row()` (`src/ui/windows/illustrated.gd`).

**When to use**: any window header pairing a character, sect head, or beast portrait with structured metadata. **When NOT to use**: pure prose banners without a right-hand metadata strip (use [Hero painting](#hero-painting)).

---

#### Icon entry card
**Category**: Data display · **Status**: Stable · **Used in**: `CodexWindow`, `QuestsWindow`, `WayGraphView` switcher, `BeastsWindow`, `AbodeScreen` plots

**Description**: Painted-asset-anchored entity card combining a framed domain icon socket with structured title, semantic status pill, concise body, and brass meta footer (`R-4`).

**Specification**:
- Leading anchor: `36–44 px` dark-wood brass icon socket resolved from existing disk assets (`portraits/`, `art/places/`, `icons/items/`, `icons/trade_goods/`, `icons/arts/`, `icons/techniques/`, `icons/wards/`, `icons/buildings/`, `icons/dao_do/game/`, `icons/traits/`, `ui/ornaments/`) — never a bare text row when matching disk art exists, and never `sym_*` stickers or `status_*` squares.
- Header row: localized title (`loc.t()` / `loc.resolve_data()`) + right-aligned semantic [State pill](#state-pill).
- Body & footer: concise wrapped description (`AUTOWRAP_WORD_SMART`, `+40%` `en_PSEUDO` safe) + brass meta footer; wide cards MUST NOT leave `> 40%` empty horizontal dead space.

**States**:
- **Default / Interactive**: parchment inset (`#E3D4AE`–`#D8C7A0`) with dark-ink text (`>= 4.5:1`), or focusable card with double focus ring and brass rim highlight on hover.
- **Locked / Missing Art**: single compact disabled CTA with brass lock glyph + tooltip reason (`R-10`); broken expected file paths render `PlaceholderArt`.

**Accessibility**: Interactive cards expose full localized summary in `accessibility_name`; status meaning is carried by pill text, never colour alone.

**Implementation notes**: `Illustrated.icon_entry_card()` (`src/ui/windows/illustrated.gd`).

**When to use**: repeating entity cards across Codex, Quests, Places, Companions, Rankings, Abode plots, and Sect halls. **When NOT to use**: dense settings rows (`Setting row`) or bare stat tiles (`Responsive stat strip`).

---

#### Responsive stat strip
**Category**: Data display · **Status**: Stable · **Used in**: `ProvinceWindow`, `SectWindow`, `CharacterWindow` Combat, `AbodeScreen`, `EconomyWindow`, `BeastsWindow`

**Description**: Brass-rimmed KPI / stat grid with a hard minimum tile floor (`>= 115 px` compact / `140 px` wide) that auto-folds cleanly before labels or numbers can clip mid-token (`R-6`).

**Specification**:
- Tiles are `44–52 px` tall on compact headers with dark-ink text on parchment (`>= 4.5:1`) or bone text on explicit dark rosewood (`luminance < 0.20`).
- `min_tile_w >= 115 px` compact / `140 px` wide; 4-across strips auto-fold `4×1` → `2×2` when column width drops below `480 px` so labels and values never truncate mid-word (`Populati...`, `Main go...`).
- Never stack a tall `2×2` KPI block if a single `48–52 px` horizontal brass strip fits within the `35%` top-chrome ceiling at `1280×720` (`R-7`).

**States**:
- **Wide (`> 480 px` column)**: single horizontal `4×1` strip.
- **Compact (`<= 480 px` column)**: `2×2` fold preserving `>= 115 px` tile width and `<= 24 px` portrait delta when paired inside `Portrait banner row`.

**Accessibility**: Each tile exposes `"<label> <value>"` via `accessibility_name`; optional detail routes through `TooltipLayer` [Breakdown](#breakdown).

**Implementation notes**: `Illustrated.responsive_stat_grid()` (`src/ui/windows/illustrated.gd`).

**When to use**: compact 2–4 metric summary strips in window headers and sub-panes. **When NOT to use**: large narrative cards (`Icon entry card`).

---

#### Dao Way badge & card
**Category**: Data display · **Status**: Stable · **Used in**: `WayGlimpseModal`, `WayGraphView` switcher & header, `DaoDoScreen`, Event Card Way tags

**Description**: Iconic circular Dao Way medallion (`DaoWayIcons` 4-tier cascade) paired with a structured 3-tier Way card replacing `sym_*` stickers and raw `[Glimpsed]` brackets (`R-8`, `R-12`).

**Specification**:
- **Medallion (`DaoWayIcons` / `Illustrated.dao_way_badge()`)**: circular painted icon inside an aged-bronze ring (`frame_keystone` / `crest_socket_realm`) rim-tinted with `way.accent` from `assets/data/dao.json`, resolved deterministically: (1) curated hero override (`way_id -> asset`) → (2) `start_<elem>_start` → (3) deterministic Đạo Đồ / Combat Art / Technique / Trait pool (`zero` duplicate icons among simultaneously offered Ways in `WayGlimpseModal`) → (4) 10 category medallions (`dd_keystone` / `dd_idea`).
- **3-tier card hierarchy**: **Identity + localized Category/State Seal** (`Glimpsed` / `Keystoned` / `Mastered` via `loc.t()`) → **Italic `Đạo Ngôn`** → **Mechanical Pillar (`dao.summary` + `theme_stats`) + Capstone Progress**.

**States**:
- **Glimpsed / Active / Keystoned / Mastered**: communicated via localized `State pill` / seal + `way.accent` rim tint (`never` raw `[Glimpsed]` ASCII brackets).
- **Compact Badge (Event Card / Switcher)**: medallion + localized Way name (`>= 14 px` / `16 px` surface-matched ink).

**Accessibility**: Full localized `"<Way name>, <category>, <state>"` summary in `accessibility_name`; zero `sym_*` fallbacks or untranslated tokens.

**Implementation notes**: `DaoWayIcons` and `Illustrated.dao_way_badge()` (`src/ui/windows/illustrated.gd`); reads `assets/data/dao.json` and `assets/icons/dao_do/game/icons.json` strictly through `GameData` / read-only view dicts (`ADR-0006`).

**When to use**: every Dao Way surface across modals, Way graph, Đạo Đồ, and Event Cards. **When NOT to use**: generic combat buffs (`Status chip`) or items (`Rarity-framed item tile`).

---

## Animation Standards

Aligned with `design/art/art-bible.md` §7.15 (*"The furniture is heavy: nothing bounces, springs or slides across the map"*), `design/ux/hud.md` Tuning Knobs, and `design/accessibility-requirements.md`.

- **Central motion helper & Godot 4.7.1 Reduced Motion check**: every UI tween routes through one central motion helper that checks `PlayerSettings.reduced_motion OR (DisplayServer.accessibility_should_reduce_animation() == 1)` (strict `== 1` tri-state `int` comparison — never GDScript truthiness, because `-1` is truthy). When active, every duration becomes `0 ms` and state updates are instant.
- **Flash cap (photosensitivity)**: no UI or combat element may exceed **`<= 3 flashes/s`** above the luminance threshold (Harding FPA); simultaneous combat fire flashes merge per instant and switch to steady highlight at `4×` speed.
- **Skippable**: any key press or click during a panel open/close completes it immediately.

| Animation Type | Duration (ms) / Knob | Easing | Reduced Motion Fallback | Notes |
|---|---|---|---|---|
| **Panel / Modal open** | `120 ms` fade + `2 px` settle (Art Bible §7.15; `motion_fast` `150 ms` ceiling) | Ease-out (`TRANS_QUAD`, `EASE_OUT`) | `0 ms` instant appear | Heavy furniture — zero bounce, spring, or full-width slide |
| **Panel / Modal close** | `80 ms` (faster than open, Art Bible §7.15) | Ease-in (`TRANS_QUAD`, `EASE_IN`) | `0 ms` instant hide | Closing always feels crisper than opening |
| **Panel replace / Tab switch / History step** | `120 ms` (`motion_fast` `150 ms` ceiling) cross-fade | Ease-out (`TRANS_SINE`) | `0 ms` instant swap | Frame stays stationary while body swaps |
| **Brass hover light / Focus highlight** | `80 ms` (Art Bible §7.15) | Linear / Ease-out | `0 ms` instant rim change | Applied to buttons, tabs, interactive rows, map bubbles |
| **Tooltip fade in / out** | `60 ms` fade; `tooltip_delay` `300 ms` (`0–2000 ms` setting); `tooltip_lock_delay` `1000 ms` (`500–3000 ms`); `tooltip_close_grace` `300 ms` (`300–2000 ms`) | Ease-out | `0 ms` instant fade (timing delays remain player-controlled settings) | Lock progress bar fills smoothly during `tooltip_lock_delay` |
| **Stat / Progress bar fill** | `120 ms` (fight HP/ward/trailing loss); `motion_slow` `500 ms` (cultivation / attitude chip) | Ease-out (`TRANS_CUBIC`) | `0 ms` instant value jump; floating `+3` attitude chip omitted | Dense info panels (`CharacterWindow` / `Person`) do **not** animate bars on open |
| **Section jump / Smooth scroll / Reply strip** | `150 ms` (`motion_fast`) | Ease-out (`TRANS_QUAD`) | `0 ms` instant jump / appear | Reply strip never auto-dismisses on errors |
| **Toast duration** | `toast_seconds` `3000 ms` (`2000–6000 ms` player setting); `120 ms` in / `80 ms` out | Ease-out / Ease-in | `0 ms` fade; display duration unchanged | Max 3 stacked; never sole record of important state |
| **Refusal note** | `refusal_seconds` `2000 ms` display; `80 ms` fade out | Ease-in | `0 ms` instant appear/hide | Reason retained in control tooltip until state changes |
| **Breakthrough banner** | `banner_seconds` `2500 ms` display | Ease-out | `0 ms` static appear/hide | Also logged in season summary; `Esc` dismisses |
| **`Khí Vận` crit / Combat art fire flash** | `120 ms` brighten + `180 ms` ease-out (`300 ms` total; Art Bible §7.7) | Ease-out | `1000 ms` static rim colour shift (no brightness flash) | Strict **`<= 3 flashes/s`** global cap; once per trigger, never loops |
| **Async Busy indicator (`Appraising…` / `Resolving…`)** | Appears after `300 ms` grace; gentle `1200 ms` pulse | Sine | Static label + static glyph (`0 ms` motion) | Prevents flicker on fast `< 300 ms` jobs |

---

## Sound Standards

Owned by **Audio (`#38`, `audio-director` / `sound-designer`)** on the independent **UI** and **SFX** volume buses (`0–100%`, default `80%`, `design/accessibility-requirements.md:162`). **Core rule**: the game has no voice and **no cue ever carries information by sound alone** — every interaction sound has an explicit visual backup.

| Interaction Event | Sound Category | Visual Backup | Notes |
|---|---|---|---|
| **Hover / Keyboard focus move** | UI — Subtle wood/brass tick (very soft, throttled `>= 60 ms`) | Brass hover light (`80 ms`) / double focus ring | Never plays repeatedly on fast mouse sweeps |
| **Primary commit (`CommitButton`)** | UI — Crisp seal stamp / warm bronze chime | Button press offset + state transition / summary | Distinct weight from secondary clicks |
| **Secondary button / Selection / Tab turn** | UI — Soft parchment turn / carved wood click | Pressed state / active tab rim / selected row border | Tab switch uses light paper-turn timbre |
| **Destructive / Confirm arming** | UI — Low resonant wood knock | Inline `[● Cancel] [Confirm]` prompt + `LIVE_ASSERTIVE` | Distinct from commit so arming never sounds finalized |
| **Cancel / Back / Dismiss (`Esc`)** | UI — Soft descending wood tap | Panel/modal closes, confirm disarms, or reply hides | Matches `EscRouter` single-step unwind |
| **Toggle on / off** | UI — Two-pitch latch click (higher On, lower Off) | Track thumb position + `✓` + `"On"` / `"Off"` text | Safety latch `ARMED` adds distinct metallic click |
| **Slider / Stepper tick** | UI — Quiet notched click (throttled `>= 100 ms`) | Moving grabber + live formatted number | Audio-bus sliders play a gentle bus preview tone on release |
| **Dropdown expand / select** | UI — Light parchment unfold / selection tap | Expanded popup list + `✓` selected mark | — |
| **Panel / Modal open & close** | UI — Heavy rosewood slide-settle (open) / soft shut (close) | `120 ms` fade + `2 px` settle / `80 ms` close | Subtle, never loud during rapid history stepping |
| **Event arrival chime** | SFX — Clear bronze bell chime (`accessibility-requirements.md:170`) | Blocking Event Card, Z1a alert, blocked End turn | Gameplay-critical SFX audit item |
| **Breakthrough sound** | SFX — Ascending harmonic chime (`accessibility-requirements.md:171`) | Breakthrough banner (`2.5 s`) + season summary | Gameplay-critical SFX audit item |
| **Combat hit & ward sounds** | SFX — Typed impact / ward shatter (`accessibility-requirements.md:172`) | Floating typed numbers, bars, fight log | Scales down / throttles cleanly at `4×` replay speed |
| **End turn resolved** | UI/SFX — Season chime (`accessibility-requirements.md:173`) | Season summary opens + calendar advances | Gameplay-critical SFX audit item |
| **Refusal buzz / Action error** | UI — Low dull wooden thud (`accessibility-requirements.md:174`) | `2.0 s` `Refusal note` / `Reply strip` error + `LIVE_ASSERTIVE` | Gameplay-critical SFX audit item |
| **Craft outcome (Success / Crit / Safe Fail)** | SFX — Forge resonance (Success), gilt bell (`Khí Vận Crit`), muted quench (Safe Failure) | `Craft outcome card` verdict banner, gilt seal, unharmed badge | Distinct timbres; visually unambiguous without audio |
| **Social bond / Feud / Attitude shift** | UI/SFX — Warm ink-brush stroke (bond/gift), low distant drum (feud/enmity) | `Reply strip`, attitude band word/number, tie `State pill` | Subtle framing; tone stays in authored words (`npc-interaction-dialogue.md:514`) |

---

## Gaps & Patterns Needed

Resolved items from v2 (`Settings controls` → [Toggle](#toggle), [Slider](#slider), [Dropdown / Select](#dropdown--select), [Setting row](#setting-row); `Wiki page` → [Illustrated index and entry header](#illustrated-index-and-entry-header); all M1 patterns from `refining-window.md`, `talisman-screen.md`, `beasts-window.md`, and `market-window.md`) have been folded into `## Patterns` above. Remaining deferred patterns:

| Pattern | Needed For | Owner | Target Deadline |
|---|---|---|---|
| **Radial menu** | HUD gamepad radial for map modes and window buttons (currently specified in `hud.md` by intent only) | `ux-designer`, `ui-programmer` | Gamepad polish pass |
| **Drag-and-drop (with click/keyboard equivalent)** | Optional mouse drag in `DiagramEditor` and `InventoryWindow` (mandatory click/keyboard/D-pad paths already defined via `Inline chooser`, `Slot card`, and `Priority-ordered roster row`) | `ux-designer`, `ui-programmer` | M2 UI polish pass |
| **Full history charts (graphs over time)** | Future Ledger / Chronicle analytics screen (8-season sparklines already covered inside `Breakdown`) | `ux-designer` | Post-M1 Ledger spec |

---

## Not to Copy

Research findings (`design/research/ui-patterns-paradox-poe-2026-11-22.md`): unlimited or unpredictable tooltip depth; icon-only rows; information icons that look like buttons, or tiny vital buttons; sub-sub-screens (`> 2` levels); alert floods and dismissals that return; two calculations for one verdict; undiscoverable power features; text-wall tooltips; `"ship now, fix the UI later"`; real-time pause rules (here they become `End turn` gates); any other game's art, icons, or frames.

---

## Open Questions

| # | Question | Owner | Deadline | Resolution |
|---|---|---|---|---|
| 1 | **Toast vs. Reply strip convergence**: Decide after M1 playtesting whether panel-local `Reply strip` and map-level `Toast` should remain two distinct feedback channels or share one unified feedback presenter. | `ux-designer` | Post-M1 Vertical Slice | Open — keeping them distinct for now (in-panel outcomes stay beside the controls that caused them; map-level notices sit above Z4). |
| 2 | **Live verification of Paradox / PoE deep-edge behaviours**: Spot-check EU5 alert-muting UX, CK3 acceptance lever copy, and PoE stash/bench edge cases before M2 polish stories lock final micro-interactions. | `ux-designer` | Before M2 UI polish | Open — baseline conventions already verified in M1 specs. |
| 3 | **Pending engine/code alignments flagged by this library**: (a) upgrade `GameWindow._side_scroll` (`src/ui/windows/game_window.gd:67`) from `SCROLL_MODE_DISABLED` to `SCROLL_MODE_SHOW_NEVER`; (b) upgrade `GameWindow.lock_badge()` (`src/ui/windows/game_window.gd:361-362`) from `12 px` + `TranslationServer.translate()` to `16 px` + `loc.t()`; (c) upgrade `Illustrated.trait_chip` missing-icon fallback to `PlaceholderArt`; (d) implement `TooltipLayer` breadcrumb/corridor/lock-bar (`ADR-0005`), Fight Log repeat-folding/actor-filters, and HUD Z1a warning/opportunity groups. | `ui-programmer` | M1 UI Implementation Epics | Open — tracked here so every story picks up the exact target contract. |
