# UX Spec: In-Game Wiki

> **Status**: **Approved 2026-11-30** (independent Round 2 /ux-review: 0 blockers; synced to M0/M1/M2 decisions)
> **Author**: Claude (ux-designer role)
> **Last Updated**: 2026-11-30
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial (`design/ux/hud.md` Platform Adaptation)
> **Accessibility Tier**: Standard (+ Reduced Motion, AccessKit; committed 2026-11-22 in `design/accessibility-requirements.md`)
> **Template**: UX Spec (lean: the headings of `design/ux/person.md`)
> **Related ADRs**: `ADR-0005` (`TooltipLayer`, `LinkButton` nested links & `EscRouter`), `ADR-0006` (read-only boundary & `BackgroundCall`), `ADR-0010` (`Loc` / `LocaleFormat`, lazy Tier-2 overlays, `TextNorm.fold()`, `FEATURE_IME`), `ADR-0012` (`GameData` single-reader config — zero direct `FileAccess` JSON reads in `src/ui/`)
> **Sources**: `design/ux/hud.md` (element 4 `W`/`F1`; Tooltips: `"Open in wiki"` and highlighted words at last level; central motion helper), `design/accessibility-requirements.md:144` (Tutorial Persistence — every hint and tutorial rereadable in the wiki), `design/gdd/market.md:695` (tooltip-pinning first-use footer hint routed to wiki), `design/gdd/formations.md` (`crafting_diagrams.json`), memory `map-centric-ui` ("traits catalogue in an in-game wiki"), `assets/data/ui_terms.json`, `traits.json`, `cultivation_realms.json`, `character_elements.json`, `ui_windows.json:tie_kinds`, `WikiData.ITEM_GROUPS` (`items_artifacts`, `items_recipes`, `items_herbs`, `items_materials`, `crafting_talismans`, `items_treasures`), `assets/icons/traits/` and `assets/icons/items/`, `design/ux/character-sheet.md`, `design/art-bible.md` (§4 contrast)
> **Patterns used**: Side panel with history (62 % illustrated wide variant), Window sizes (`270 px` pinned left `Contents` side pane via `GameWindow.use_side`, collapsing to 1 pane `< 1500 px`), Searchable list (dim non-matches in place), Link styles (`paper` variant), Section jumps (`GameWindow.section_in()`), Nested lockable tooltip (`TooltipLayer`), Icon tile, Trait icon, Portrait frame, Wood ground and parchment inset (all documented in `design/ux/interaction-patterns.md`).
> **Illustrated two-pane layout (user & weak-point pass 2026-11-24)**: 62 % side panel with a `270 px` pinned left `Contents` pane (`GameWindow.use_side(270, true)`, collapsing to 1 pane at `< 1500 px`), `32 px` trait medallions and item icons beside index links, and a `112 px` framed `EntryArt` icon on entries (`src/ui/windows/wiki_window.gd`, `illustrated.gd`).

---

## Purpose & Player Need

"What does this word mean, what does this trait or formation do, and where can I re-read a hint or control tip I dismissed?" One canonical read-only reference built strictly from frozen game data (`GameData`) so it never drifts: glossary terms highlighted by tooltips, **Hints & Guides** (canonical Tutorial Persistence destination per `accessibility-requirements.md:144`, including `term:tooltip_pinning` per `market.md:695`), all **10 trait groups**, realms, the five elements, tie kinds, all 6 item groups, and **combat formations (`formation:<id>`)**. Every highlighted word (`[[key|words]]`) in an entry opens its own entry, matching the tooltips' last level.

## Player Context on Arrival

From the wiki button in Z1 (element 4), `W`, `F1`, or the Game Menu's Wiki option: opens the Index. From a tooltip's `"Open in wiki"`, a highlighted word at a tooltip's last level, or a dismissible tutorial hint's wiki link (such as the tooltip-pinning footer hint in `market.md:695`): opens that exact entry directly (the tooltip chain closes; an already-open wiki pushes it as a new history step; opens even while a blocking event waits, being strictly read-only). From a trait on `CharacterWindow`: routes through the trait icon's `TooltipLayer` `"Open in wiki"` button (`trait:<id>`).

## Navigation Position

A Z6 window of `WindowHost` (`Side panel with history`, 62 % width): entries and index jumps are history steps (`history_max = 20`; `Alt+←` / `Alt+→`, mouse 4 / 5, frame arrows), so Back returns through what was read (disabled at the first step). Focus lands on `W2` Search on the Index and on the first interactive link on an Entry; closing returns focus to the opener. Search text persists while the window lives.

## Entry & Exit Points

| Entry | Opens at |
|---|---|
| Z1 Wiki button, `W`, `F1`, Game Menu → Wiki | The Index (all categories, `W3a Contents` tracking active section) |
| Tooltip `"Open in wiki"`, last-level highlighted word | That entry (`term:<id>`, `trait:<id>`, `formation:<id>`, etc.), with `W3a Contents` expanded (`▾`) to its category |
| First-use tutorial / tooltip-pinning hint (`accessibility-requirements.md:144`, `market.md:695`) | `Hints & Guides` / `term:tooltip_pinning` entry |

Exits: `×` / `Esc` (`EscRouter.pick()`), history (`Alt+←/→`), or the `← Index` link / other-category `Contents` buttons on any entry.

## Layout Specification

### Layout Zones

| Zone | Holds | Scrolls |
|---|---|---|
| **W1 Frame** | Back, forward, title (`"Wiki"` or `"Wiki: <title> (<name_vi>)"`), close | No |
| **W2 Sticky Header** | **Index**: Search `LineEdit` (`Ctrl+F`) + `"n matches"` polite live count. **Entry**: `112 px` `EntryArt` (omitted with zero gap when artless) + entry summary | No |
| **W3a Contents Side Pane** | `270 px` pinned left pane via `GameWindow.use_side(270, true)` at viewports `>= 1500 px` (**collapses completely to 1 pane at `< 1500 px` / `1280×720`**). Lists every category with its entry count. On Index: clicking jumps to that section and tracks scroll position with active highlight + `▸` + `", selected"`. On Entry: expands (`▾`) the entry's category with indented (`18 px` margin) neighbour links and marks the active article `▸`; other categories return to Index at that section | Yes (independent) |
| **W3b Right Parchment Body** | On Index: one parchment inset per category (`GameWindow.section_in`) with a wrapping flow of `32 px` icon + `LinkButton` entries. On Entry: one parchment inset titled with the entry's category, containing `RichTextLabel` body, focusable `LinkButton` fallbacks (`→ <term>`), fact lines, related links, and `← Index` | Yes (independent) |

### ASCII Wireframe (`>= 1500 px` Two-Pane Layout)

```text
Index view (62 % panel; collapses to W3b only at < 1500 px / 1280x720):
+-------------------------------------------------------------------------+
| < >  Wiki                                                           [x] |  W1 frame
| [Search the wiki… (Ctrl+F)]                                (n matches)  |  W2 sticky header
|-----------------------+-------------------------------------------------|
| CONTENTS (W3a, 270px) | .-- TERMS (11) (W3b right parchment body) ----. |
|  ▸ Terms (11)         | | Spirit stones (linh thạch) · Spiritual qi … | |  text links (no icon)
|    Hints & Guides (1) | '-- HINTS & GUIDES (1) -----------------------' |
|    Personality (37)   | | Tooltip Pinning & Controls …                | |  term:tooltip_pinning
|    Callings (…)       | '-- PERSONALITY TRAITS (37) ------------------' |
|    Upbringing (…)     | | (o) Brave (dũng mãnh) · (o) Cautious …      | |  (o) = 32 px icon
|    Talents · Paths …  | '-- CALLINGS · UPBRINGING · TALENTS · … ------' |  all 10 trait groups
|    Realms · Elements  | '-- REALMS · ELEMENTS · TIES -----------------' |  text links (no icon)
|    Ties · Artifacts … | '-- ARTIFACTS · PILLS · HERBS · MATERIALS … --' |  32 px item icons
|    Formations (50)    | '-- FORMATIONS (trận đồ) (50) ---------------' |  grade + name order
+-----------------------+-------------------------------------------------+

Entry view (with art):
+-------------------------------------------------------------------------+
| < >  Wiki: Brave (dũng mãnh)                                        [x] |  W1 frame
| [ 112 px EntryArt ]  Short authored summary wraps beside the framed art |  W2 sticky header
|-----------------------+-------------------------------------------------|
| CONTENTS (W3a, 270px) | .-- PERSONALITY TRAITS (Article inset) -------. |
|    Terms (11)         | | Body text with [underlined highlighted word]| |  RichTextLabel
|    Hints & Guides (1) | |  → Highlighted word (focusable LinkButton)  | |  ADR-0005 fallback
|  ▾ Personality (37)   | | Boon: +2 % health                           | |  Facts
|      ▸ Brave          | | Cost: −0.8 % evade                          | |
|        Cautious (link)| | Leans: bold, aggressive; less cautious      | |
|        Cowardly (link)| | Opposed: Cowardly (link)                    | |
|    Callings (…)       | | ← Index                                     | |
+-----------------------+-------------------------------------------------+
```

### Component Inventory

| Zone | Component | Type | Shows | Interactive |
|---|---|---|---|---|
| W2 Index | Search | `LineEdit` | Filters titles, Vietnamese names, and summaries via Foundation **`TextNorm.fold()`** (diacritics folded). Matching entries stay `100%` opacity; **non-matches dim in place to `40%` opacity (`modulate.a = 0.4`)** (`Searchable list`, `wiki_window.gd:272`). `"n matches"` (or `"0 matches"`) updates via `AccessibilityServer.LIVE_POLITE` | `Ctrl+F` / Tab; IME-safe (`InputGuards.is_text_input_active()`); gamepad `A` opens OSK |
| W3a | Contents pane | Side `PanelContainer` (`270 px`, `>= 1500 px` only) | Lists all categories with counts: **Terms**, **Hints & Guides**, **10 Trait groups** (`Personality traits`, `Callings`, `Upbringing`, `Talents`, `Paths`, `Lifestyles`, `Health traits`, `Coping`, `Fate traits`, `Gained traits`), **Realms**, **Elements**, **Ties**, **6 Item groups** (`Artifacts`, `Pills`, `Herbs`, `Materials`, `Talismans`, `Treasures`), and **Formations (*trận đồ*)**. Active category shows left cinnabar border + **`▸`** prefix + `", selected"` accessible suffix (never color alone). On Entry: current category expands (`▾`) with `18 px`-indented neighbour `LinkButton`s and `▸ <current title>` | Jumps to section on Index; navigates to neighbour or returns to Index on Entry |
| W3b Index | Category sections | Parchment insets (`GameWindow.section_in`) + `HFlowContainer` | One inset per category with count (`"Formations (trận đồ) (50)"`); wrapping flow (`14 px` h-sep, `6 px` v-sep) of optional `32 px` icon + `LinkButton` (`paper` variant). Empty category shows `"(none)"` | Links open entries; hover / `Q` / `F2` / Gamepad `Y` shows summary tooltip via `TooltipLayer.set_tip()` |
| W3b Index | Entry icon | `32 px` `TextureRect` | Trait medallion or item icon (`Illustrated.tex()`, cached), or `PlaceholderArt` stripes if an expected icon file is missing; omitted with zero gap for artless categories (Terms, Hints & Guides, Realms, Elements, Ties, Formations). Marked **decorative** (skipped by AccessKit) | No (not focusable) |
| W2 Entry | Entry art | `112 px` `TextureRect` (`EntryArt`) | Large entry icon (`PlaceholderArt` if missing); omitted with zero gap when artless. Marked **decorative** (skipped by AccessKit) | No |
| W3b Entry | Article inset & Body | Parchment inset + `RichTextLabel` + `LinkButton` fallbacks | Inset titled with category name; `RichTextLabel` renders `[url=key][u]words[/u][/url]` links; **every `[[key|words]]` highlighted word is also emitted below as a focusable `LinkButton` (`"→ <text>"`)** for keyboard & AccessKit reachability (`ADR-0005`, `control-manifest.md:156`, `wiki_window.gd:247–249`) | Click / `Enter` opens target entry |
| W3b Entry | Facts & Related links | Labels + `LinkButton`s | Trait boons/costs/leanings/opposed link; Realm level bands/lifespan/prev-next links; Element role; Item value/element; Formation grade/nodes/feed links/requirements/teaching sects; **Hints & Guides (`term:tooltip_pinning`)**: documents `"Middle-click or rest to pin; hover highlighted terms"`, keyboard `Q`/`F2`, gamepad `Y`, Settings lock-mode knobs, and `Esc` unwind | Related links + `"← Index"` |
| W3b | Unknown / Error fallback | Parchment inset + text + link | `"No entry for this word yet."` + `"← Index"` | `"← Index"` returns to Index |

## States & Variants

| State | What changes |
|---|---|
| Index (`>= 1500 px`) | Two panes: `270 px` left `Contents` + right parchment category insets |
| Entry (`>= 1500 px`) | Two panes: `Contents` expands (`▾`) the entry's category with indented neighbours & `▸` current marker; right pane shows single Article inset |
| Compact (`viewport < 1500 px`, e.g. `1280×720`) | **1-pane layout**: left `Contents` side pane is hidden; section headings remain jumpable via `Home`/`End` and `LT`/`RT` |
| Entry / row with art | `32 px` icon on Index, `112 px` `EntryArt` in W2 header on Entry |
| Entry / row without art | No icon and no empty gap (Terms, Hints & Guides, Realms, Elements, Ties, Formations carry `icon == ""`) |
| Missing art file | Trait or item whose icon file is absent returns `"placeholder"` and renders **`PlaceholderArt` stripes** (`ui_wiki_test`: `test_an_entry_whose_art_is_missing_asks_for_the_placeholder`) |
| Search active | Matching entries stay at **`100%` opacity**; **non-matches dim in place to `40%` opacity (`modulate.a = 0.4`)**; `"n matches"` live count updates via `AccessibilityServer.LIVE_POLITE` |
| No search matches | `"0 matches"` (`LIVE_POLITE`); every index entry dimmed to `40%` opacity |
| Event waiting / Session resolving (`BackgroundCall` active) | Wiki stays **unlocked and fully browsable** (`hud.md` Rule 2 — strictly read-only, zero session reads); while `BackgroundCall` runs, host-owned **`TooltipLayer.busy: Callable`** returns `true` (`ADR-0005:159`, `tooltip_layer.gd:29`), suppressing new tooltip `Callable` invocations without locking wiki navigation |
| Icon loading / Cache | Index icons (~170+ item icons + trait medallions) are cached once in `Illustrated.tex()` so index build stays **`< 100 ms` cold** and **`<= 16.7 ms` warm** with zero main-thread hitches (`control-manifest.md:169`) |
| Error / Broken reference | Unknown key, broken `[[key|words]]` reference, or missing data file falls back safely to `"No entry for this word yet."` + `"← Index"` (or `"(none)"` for an empty category) — never throws or crashes |

## Interaction Map

| Input | Action |
|---|---|
| `W`, `F1` | Open the Wiki index / close |
| `Ctrl+F` | Focus Search `LineEdit` (on Index) |
| `Tab` / `Shift+Tab`, `Up` / `Down`, Gamepad `D-pad` | **Explicit two-pane focus order**: on **Index**: `W2 Search` → `W3a Contents` category buttons → `W3b Right Pane` section headings & entry links (left-to-right, top-to-bottom reading order); on **Entry**: `W3a Contents` (categories & expanded neighbours) → `W3b Article` `RichTextLabel` → focusable `LinkButton` fallbacks (`→ <term>`) → fact/related links → `← Index` |
| `Enter` / Click / Gamepad `A` | Open focused entry link or `Contents` button (or open OSK when Search is focused on gamepad) |
| `Q` / `F2` / Hover / Gamepad `Y` | Open entry summary tooltip on a focused/hovered index link (`TooltipLayer.ACTION` = `Q`/`F2`; Gamepad `Y` opens a locked tooltip with focus inside it per `hud.md:829`; **`F2` stays active while Search has focus** per `hud.md:809`) |
| `Alt+←` / `Alt+→`, Mouse 4 / 5 | Step backward / forward through `WindowHost` history |
| `Home` / `End`, Gamepad `LT` / `RT` | Section jumps across category headings in `W3b` |
| `Esc` / Gamepad `B` | Exact **`EscRouter.pick()`** precedence (`ADR-0005`, `hud.md:788–801`): **1.** close top level of open `TooltipLayer` chain → **2.** cancel active IME composition or blur focused Search `LineEdit` (`InputGuards.is_text_input_active()`) → **3.** close Wiki (returning focus to opener) |

**IME & Single-Letter Hotkey Guard (`ADR-0010`, `control-manifest.md:152, 163`)**: Single-letter hotkeys (`W`, `Q`, etc.) are suppressed whenever `InputGuards.is_text_input_active()` returns `true` — checking `LineEdit`/`TextEdit` focus AND guarding `DisplayServer.ime_get_text()` / `ime_get_selection()` behind `if DisplayServer.has_feature(DisplayServer.FEATURE_IME):` so Vietnamese IME never triggers hotkeys and headless CI logs zero IME errors. `F2` remains active while Search has focus. Every key is rebindable (`hud.md` Platform Adaptation).

## Data Requirements

The UI **never owns** game data or state. `WikiData.view(gd, key)` (`src/ui/windows/wiki_data.gd`) is a stateless, pure static projection over frozen **`GameData`** registries (`ADR-0006`, `ADR-0012`) — reading **zero session state** (and using `duplicate(true)` if any stateful query is ever joined) and **zero direct `FileAccess` JSON reads** in `src/ui/` *(Code follow-up note: migrate `WikiData._load_trait_index()` at `src/ui/windows/wiki_data.gd:36–37` off direct `FileAccess` reading of `assets/icons/traits/index.json` onto `GameData` / `ResourceLoader.exists()` for `ADR-0012` compliance)*.

| Category / Element | Key Format & Source (`GameData`) | Authoritative Data Owner | Update Trigger | Null / Missing Handling |
|---|---|---|---|---|
| **Terms** | `term:<id>` (bare id resolves to `term:<id>`) from `GameData.file("ui_terms").terms` | Guidance / Localization Data (`#34`/`#35`) | Static per locale (rebuilt on `locale_changed`) | Empty → `"(none)"`; unknown id → `"No entry for this word yet."` |
| **Hints & Guides** (incl. `term:tooltip_pinning`) | `guide:<id>` / `term:tooltip_pinning` from `GameData.file("ui_terms")` (Tutorial Persistence per `accessibility-requirements.md:144` & `market.md:695`) | Guidance / UX Accessibility Data (`#35`) | Static per locale (`locale_changed`) | Always ships at least `term:tooltip_pinning` (mouse middle-click/rest, `Q`/`F2`, Gamepad `Y`, Settings lock-mode knobs, `Esc` unwind) |
| **10 Trait Groups** | `trait:<id>` across `personality`, `callings`, `upbringing`, `talent`, `path`, `lifestyle`, `health`, `coping`, `fate`, `gained` from `GameData.file("traits")` | NPC Traits (`#42`) | Static per locale (`locale_changed`) | Empty group → `"(none)"`; missing icon → `"placeholder"` (`PlaceholderArt`) |
| **Realms** | `realm:<index>` from `GameData.realms()` + `Ladder.band()` | Realms (`#8`) | Static per locale (`locale_changed`) | Invalid/out-of-range index → unknown fallback; `icon == ""` |
| **Elements** | `element:<id>` from `GameData.element_cycle()` / `GameData.element(id)` | Character Stats (`#8`) | Static per locale (`locale_changed`) | Unknown id → unknown fallback; `icon == ""` |
| **Ties** | `tie:<kind>` from `GameData.file("ui_windows").tie_kinds` | NPC Relationships (`#46`) | Static per locale (`locale_changed`) | Skips `_`-prefixed comment keys; `icon == ""` |
| **6 Item Groups** | `item:<kind>_<template>` across `items_artifacts`, `items_recipes`, `items_herbs`, `items_materials`, `crafting_talismans`, `items_treasures` via `GameData.file(...)` | Item Database (`#13`) / Crafting (`#16`/`#18`) | Static per locale (`locale_changed`) | Skips records without `id`; missing icon → `"placeholder"` (`PlaceholderArt`) |
| **Formations (*trận đồ*)** | `formation:<id>` from `Diagrams.cfg(gd).diagrams` (`crafting_diagrams.json`) + `Diagrams.teaching(gd)` + `GameData.file("world_history").sects` | Formations (`#17`) | Static per locale (`locale_changed`) | Sorted grade asc → name asc; empty → `"(none)"`; `icon == ""` |
| **Navigation (`nav`)** | `WikiData.categories(gd)` attached by `WindowHost` on entry views | Projected from `GameData` above | Open; `locale_changed` | Empty `nav` or `compact == true` hides `W3a Contents` |
| **Icon Textures** | `Illustrated.tex(path)` / `ResourceLoader.exists()` (`assets/icons/traits/`, `assets/icons/items/`) | Art Pipeline | Cached once per texture path | Missing expected icon → `PlaceholderArt.texture()` |

## Events Fired

- `open_requested("wiki", key)` — opens an entry (or `""` for Index), pushing one history step.
- `open_requested("wiki", "", category_id)` — clicking another category in `W3a Contents` while on an entry returns to the Index scrolled to `category_id`.
- **UI-local controls emit `null` session events**: Search filtering, `Contents` scroll-tracking, and local section jumps emit zero session actions or jobs.

## Transitions & Animations

- **`WindowHost` enter/exit**: `motion_fast` (`150 ms`), collapsing to **`0 ms` (instant)** under Reduced Motion via `hud.md:870`'s central motion helper.
- Search dimming (`100%` ↔ `40%`) and `Contents` active-category highlight update immediately.

## Input Method Completeness Checklist

- [x] Keyboard: Search (`Ctrl+F`), two-pane focus (`W2` → `W3a` → `W3b`), `LinkButton` fallbacks for inline links, tooltips (`Q`/`F2`), section jumps (`Home`/`End`), history (`Alt+←/→`), `Esc` unwind
- [x] Mouse: everything clickable, independent scroll in `W3a`/`W3b`, hover tooltips, mouse 4/5 history
- [x] Gamepad: Partial — `D-pad` across `Contents` & right-pane links, `A` open / OSK on search, `B` `EscRouter` unwind/back/close, `Y` locked tooltip, `LT`/`RT` section jumps
- [x] No hover-only information: `Q`/`F2`/Gamepad `Y` open index summary tooltips; all entry details live on the entry page

## Accessibility

- **Committed Tier**: **Standard + Reduced Motion + AccessKit** (`design/accessibility-requirements.md`, committed 2026-11-22).
- **Typography & Hit Targets**: **`>= 16 px`** floor for all panel text, links, and `Contents` buttons at `>= 100%` UI scale (`>= 14 px` strictly for secondary lines inside `TooltipLayer` tooltips). All interactive controls (`Contents` buttons, entry links, fallback links, `← Index`) meet **`>= 32×32 layout px`** (`>= 24×24 screen px` at `75%` scale per `hud.md:856`).
- **Contrast (Binding — Art Bible §4)**: **`>= 4.5:1`** contrast for body text and `paper` links on parchment insets; **`>= 3:1`** for focus rings and active-category borders. Links are underlined as well as colored (`Link styles`).
- **Never Color Alone**:
  - Active category in `W3a Contents` pairs left cinnabar highlight with **`▸`** (or **`▾`** when expanded on an entry) AND **`", selected"`** in its accessible name *(code follow-up on `wiki_window.gd:191–201` to add `▸` + `", selected"` alongside cinnabar styling)*.
  - Trait boons and costs carry explicit `"Boon:"` / `"Cost:"` words and `+`/`−` signs.
- **`ADR-0005` & Godot 4.7.1 AccessKit Compliance**:
  - 100% of tooltips use **`TooltipLayer.set_tip()`** (zero built-in `Control.tooltip_text`).
  - Every `[[key|words]]` highlighted term in `RichTextLabel` emits a focusable **`LinkButton`** fallback (`"→ <text>"`) below the paragraph so keyboard and AccessKit users never rely on mouse-only BBCode meta clicks (`control-manifest.md:156`, `wiki_window.gd:247–249`).
  - Search `"n matches"` label sets **`Control.accessibility_live = AccessibilityServer.LIVE_POLITE`** (`control-manifest.md:152`).
  - **Decorative icons**: `32 px` index icons and `112 px` `EntryArt` are explicitly marked decorative and skipped by AccessKit; the link (`"<title>, opens in the wiki"`) and entry heading carry all semantics (closing OQ 5).
- **Valid `UiScale` Test Matrix (`accessibility-requirements.md:96`, `hud.md:769`)**: `1280×720` @ **`75%` / `100%`** (capped at `100%`, 1-pane compact) and `1920×1080` @ **`75%` / `100%` / `150%`** (`150%` at `1920×1080`+ only; `>= 16 px` floor enforced at `>= 100%`).

## Localization Considerations

- **Routing (`ADR-0010`, `control-manifest.md:149, 162`)**: 100% of UI strings route through dependency-injected **`loc.t()`**, **`loc.tn()`**, **`loc.resolve_data()`**, and **`loc.fmt.*`** — **zero bare `tr()`, `tr_n()`, or `TranslationServer.translate()`** in `src/ui/` *(existing `tr()` calls in `wiki_window.gd` migrate during M0/M1 l10n pass)*.
- **Lazy Tier-2 Overlays (`ADR-0010`)**: Bulk wiki copy (glossary terms, Hints & Guides, 10 trait groups, formations, item descriptions) loads lazily from `assets/data/l10n/<locale>/<domain>.json` via `Loc` (never loaded in headless simulation/balance workers) and rebuilds on `locale_changed`.
- **Search Folding**: Diacritic-folded search routes exclusively through Foundation **`TextNorm.fold()`** (`< 0.05 ms`, `src/core/text_norm.gd`).
- **Expansion Budget**: Every label, `Contents` item, index link, and article line accommodates **`+40%` expansion (`en_PSEUDO`)** by word-wrapping; `32 px` and `112 px` icon frames scale with `UiScale`, not text length.

| UI Element | Base (EN/VI) Max Chars | `+40%` (`en_PSEUDO`) Budget | Overflow Behavior |
|---|---:|---:|---|
| Window title (`Wiki: <title> (<vi>)`) | 44 | 62 | Frame title wraps/scales cleanly |
| `W3a Contents` category label (`Title (N)`) | 24 | 34 | Word-wrap inside `270 px` side pane |
| `W3a Contents` neighbour link | 26 | 36 | Word-wrap inside `270 px` pane (`18 px` left margin) |
| Search placeholder & `"n matches"` | 28 / 14 | 39 / 20 | Search expands; count sits right-aligned |
| Category section heading (`Title (N)`) | 28 | 39 | Word-wrap inside inset header |
| Index entry link (`Title (name_vi)`) | 34 | 48 | `HFlowContainer` wraps entries cleanly |
| Entry summary | 140 | 196 | Word-wrap beside `112 px` `EntryArt` |
| Fact line (modifier / node rule / teaching) | 96 | 134 | Word-wrap (`AUTOWRAP_WORD_SMART`) |

## Acceptance Criteria

- [ ] `[GdUnit]` Index lists **every** category matching frozen `GameData` counts: `Terms`, `Hints & Guides` (including `term:tooltip_pinning`), all **10 trait groups**, `Realms`, `Elements`, `Ties`, all **6 Item groups**, and `Formations (trận đồ)` (`formation:<id>`).
- [ ] `[GdUnit]` `Hints & Guides` / `term:tooltip_pinning` entry is present and documents tooltip pinning (`"Middle-click or rest to pin; hover highlighted terms"`, keyboard `Q`/`F2`, gamepad `Y`, Settings lock-mode knobs, and `Esc` unwind per `accessibility-requirements.md:144` & `market.md:695`).
- [ ] `[GdUnit]` Two-pane `Contents` (`270 px` via `GameWindow.use_side`) renders at `>= 1500 px`, marks active category with `▸` + `", selected"`, expands (`▾`) the active category with indented neighbours on an Entry, and collapses to 1 pane at `< 1500 px` (`1280×720`).
- [ ] `[GdUnit]` Search uses Foundation `TextNorm.fold()` (diacritics folded), **dims non-matches in place to `0.4` alpha** while keeping matches at `1.0` alpha, updates `"n matches"` (`AccessibilityServer.LIVE_POLITE`), and emits zero session events.
- [ ] `[GdUnit]` `ADR-0012` compliance: zero direct `FileAccess` JSON reads occur in `WikiData` / `WikiWindow` (all data reads route via frozen `GameData` / `ResourceLoader.exists()`); zero session state is read.
- [ ] `[GdUnit]` `ADR-0010` compliance: 100% of strings route via `loc.t()`/`loc.tn()`/`loc.resolve_data()`/`loc.fmt.*` (zero bare `tr()`); `InputGuards.is_text_input_active()` guards `DisplayServer.ime_get_text()`/`ime_get_selection()` with `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`, suppressing single-letter hotkeys during search while keeping `F2` active.
- [ ] `[GdUnit]` `ADR-0005` compliance: zero built-in `Control.tooltip_text` (`TooltipLayer.set_tip()` exclusively); every `[[key|words]]` term emits a focusable `LinkButton` fallback below `RichTextLabel`; `EscRouter.pick()` unwinds `TooltipLayer` → IME/Search blur → close wiki; while `BackgroundCall` runs, wiki stays browsable and host-owned `TooltipLayer.busy: Callable` returns `true`.
- [ ] `[GdUnit]` Missing trait/item art returns `"placeholder"` and displays `PlaceholderArt` stripes; artless categories (Terms, Hints & Guides, Realms, Elements, Ties, Formations) carry `""` with no gap; unknown/broken keys render `"No entry for this word yet."` + `← Index` without throwing.
- [ ] `[GdUnit]` Opening a highlighted word pushes one history step; Back returns to the previous entry; `Formation` entries show grade, nodes, feed links, requirements, reservation, and teaching sources; `Trait` entries show modifiers, leanings, and opposed links.
- [ ] `[Perf]` Cold index build (with all ~170+ item icons and trait medallions cached via `Illustrated.tex()`) stays **`< 100 ms`** and warm frame time stays **`<= 16.7 ms`** on the target PC.
- [ ] `[Screenshot]` Retained in `production/qa/evidence/ui-windows/`: **`1280×720 @ 75%` and `100%`** (1-pane compact) and **`1920×1080 @ 75%`, `100%`, and `150%`**, covering Index (with & without icons), Trait entry (`112 px` art), Artless entry (no gap), Item entry, and **`+40%` `en_PSEUDO`** — nothing clips, hit targets `>= 32×32 layout px`, `paper` links meet `>= 4.5:1` contrast, focus rings `>= 3:1`.

## Open Questions

1. Authored prose entries exist for 11 glossary terms plus `term:tooltip_pinning`; traits, realms, elements, items, and formations read structured descriptions from their data files (additional lore flavour text can expand via Tier-2 overlays).
2. *(Decided 2026-11-24, UI owner)* Keep the flat wrapping flow of `32 px` icon + `LinkButton` on the Index; no card per entry.
3. *(Closed 2026-11-24)* `WikiData.item_icon` / `trait_icon` return `"placeholder"` when an expected icon file is missing (`PlaceholderArt` stripes); artless categories carry `""` with no icon or gap.
4. **Gamepad search verification**: Two-pane focus order (`W2 Search` → `W3a Contents` → `W3b Right Pane`) and gamepad `A` OSK invocation on Search are specified above and await hands-on pad testing.
5. *(Closed 2026-11-30)* Index and Entry icons are bindingly marked decorative and skipped by AccessKit; the adjacent link / heading carries all semantics.
6. *(Closed 2026-11-24)* `interaction-patterns.md` covers the icon index via Icon tile, Trait icon, Portrait frame, and Wood ground & parchment inset.
7. **Code follow-ups tracked**: (a) migrate `WikiData._load_trait_index()` (`src/ui/windows/wiki_data.gd:36–37`) off direct `FileAccess` onto `GameData` / `ResourceLoader.exists()` (`ADR-0012`); (b) add `▸` + `", selected"` non-color active indicator to `W3a Contents` (`wiki_window.gd:191–201`); (c) measure cold/warm icon-index load time against `< 100 ms` / `<= 16.7 ms`.
8. **Project-wide gap**: `design/player-journey.md` does not exist yet (already tracked in `hud.md:1281`); arrival context was cross-checked against `hud.md`, `character-sheet.md`, and `market-window.md`.
