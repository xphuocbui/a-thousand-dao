# UX Spec: Relationships Page

> **Status**: **Approved 2026-11-30** (independent Round 2 /ux-review: 0 blockers; synced to M0/M1/M2 decisions)
> **Author**: Claude (ux-designer role)
> **Last Updated**: 2026-11-30
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial (`design/ux/hud.md` Platform Adaptation)
> **Accessibility Tier**: Standard (+ Reduced Motion, AccessKit; committed 2026-11-22 in `design/accessibility-requirements.md`)
> **Template**: UX Spec (lean: the headings of `design/ux/person.md`)
> **Related ADRs**: `ADR-0005` (`TooltipLayer` & `EscRouter`), `ADR-0006` (`GameSession` read-only boundary & `BackgroundCall`), `ADR-0010` (`Loc` / `LocaleFormat`, `TextNorm.fold()`, `FEATURE_IME`), `ADR-0012` (`GameData` single-reader config), `ADR-0014` (sparse `ties` caps & indexed reads)
> **GDDs & Specs read**: `design/gdd/npc-relationships.md` (UI Requirements; rules 1, 1b, 3, 5, 6, 7, 15c; Visual/Audio: glyphs and bands; `faded` history hook at line 91), `design/ux/character-sheet.md` (the sheet opens this page from its Interact tab; `design/ux/person.md` is superseded by the sheet, its tie kind names in Vietnamese and English still apply), `design/ux/hud.md` (Z2 button, area bubbles, hotkey & gamepad rules, central motion helper), `design/ux/market-window.md` (M1 Direct NPC Barter routing via `CharacterWindow`), `design/art-bible.md` (§4 contrast rules)
> **Patterns used**: Side panel with history (62 % illustrated wide variant), Sticky header and pinned action bar, Section jumps (`GameWindow.section_in()`), Searchable list (sort and filter chips), Link styles, Nested lockable tooltip (`TooltipLayer`), Person card, Portrait frame and round medallion, Wood ground and parchment inset, Tie badge (all documented in `design/ux/interaction-patterns.md`).
> **Illustrated (user 2026-11-24: "the character list, show the character and some info of the char")**: each person is a card on the dark wood ground (see Layout Specification for what a card holds). Width 62 % of the screen. Evidence `production/qa/evidence/ui-windows/32-relationships-illustrated-1920x1080.png` (the `--relationships-fixture` shot: real people, sample ties). Additional resolution/scale shots are tracked in Acceptance Criteria.

---

## Purpose & Player Need

"Who am I bound to, who owes whom, who wants me dead, and what happens if I make one more friend?" Every tie the player holds, with its kind, strength band, direction and cause, the cap and who would be pushed out next; then the people the player has met but holds no tie with, with their attitude. The page is strictly **read-only**: ties change through verbs, events and fights, never here.

## Player Context on Arrival

From the Relationships button (Z2) or `R`; from the "Relations" button on the character sheet's Interact tab (the sheet shows any person, so this works for everyone); or from a multi-person Map area bubble (`hud.md:1201`). Usually after an event that formed or broke a tie, before a fight to see who might help, or when checking contacts at a settlement.

## Navigation Position

A Z6 window of `WindowHost` (`Side panel with history`, 62 % width). A partner's name opens the shared `CharacterWindow` (`design/ux/character-sheet.md`) with that person as its subject (the player's own name opens the player's own sheet); the host's history arrows (`Alt+←` / `Alt+→`, mouse 4 / 5) return here.

- **M1 Trading & Verbs Routing (`market-window.md`)**: Because `RelationshipsPage` is strictly read-only, trading or executing social verbs with a contact routes via **`Name link → CharacterWindow (Interact tab) → Trade → BarterWindow`** (or via `V` / `Shift+F10` / right-click / Gamepad `X` on a focused card to jump straight to that person's Interact tab).

## Entry & Exit Points

| Entry | Opens at |
|---|---|
| Relationships button (Z2), `R` | The top, sort and group chips as last left |
| Character sheet, Interact tab, "Relations" button (about another person) | The top, every group chip back on (All), the search filled with that person's name; the search then stays until cleared |
| Map area bubble — multi-person (`hud.md:1201`) | The top, every group chip back on (All), filtered to that place (search preset to the place name so known living people at that settlement stay at full strength) |

Exits: `×` / `Esc` (`EscRouter.pick()`), history (`Alt+←/→`), a partner's name (`CharacterWindow` for that person, where Interact → Trade opens `BarterWindow`), or the action bar's `"Character"` button (the player's own `CharacterWindow`).

## Layout Specification

### ASCII Wireframe

```text
+-------------------------------------------------------------------+
| < >  Relationships                                            [x] |  R1 frame
| Ties 5 / 16 (+1 outside the cap) · Soft slots 3 / 12              |  R2 sticky header
| Room for 9 more soft ties or debts.                               |
| [Search people… (Ctrl+F)]  (n of m match)  [Sort: kind ▾]         |
| (Pinned) (Feuds) (Soft ties and debts) (Met, no tie)              |
|-------------------------------------------------------------------|
| PINNED (2)                                                        |  R3 body: parchment inset per group
|  +---------------------------+ +---------------------------+      |
|  | (o) Trần Vân              | | (o) Mai Linh              |      |  two cards/row; (o) = portrait medallion
|  |     Trúc Cơ · Thanh Vân   | |     Luyện Khí · loose     |      |
|  |     Tông · at Thanh Vân   | |     cultivator · at …     |      |
|  |     warm +18              | |     friendly +40          |      |
|  |     [[ic] Sư đồ (master)] | |     [[ic] Đạo lữ (Dao …)] |      |  [ic] = painted tie_<kind>.png icon
|  +---------------------------+ +---------------------------+      |
| FEUDS (1)                                                         |
|  +---------------------------+                                    |
|  | (o) Hắc Sát               |                                    |
|  |     … · hostile −60       |                                    |
|  |     [[ic] Huyết thù (blood feud) · toward you · does not fade  |
|  |      · inherited: your master was slain]                       |
|  |     [[ic] Thù hận (enmity) · firm ●●○ · toward them]           |
|  |     [[ic] Thù hận (enmity) · deep ●●● · toward you]            |
|  +---------------------------+                                    |
| SOFT TIES AND DEBTS (2)  …                                        |
| MET, NO TIE (12)  (cards without badges, 52 px medallion)         |
|-------------------------------------------------------------------|
| [Character]                                                       |  R4 action bar
+-------------------------------------------------------------------+
```

In the compact layout (`viewport < 1500 px`, e.g. `1280×720`) cards lay out one per row.

### Layout Zones

| Zone | Holds | Scrolls |
|---|---|---|
| R1 Frame | Back, forward, title, close | No |
| R2 Sticky header | Cap line (`Ties` + `Soft slots`), next-eviction / room line, search (`Ctrl+F`) + live match count, sort dropdown, group filter chips | No |
| R3 Body | Four groups, each a parchment inset (`GameWindow.section_in`) on the dark wood ground: Pinned; Feuds; Soft ties and debts; Met, no tie. Each group is a 2-column card grid (1-column when compact) sorted by the active sort; an empty group shows `"none"` | Yes |
| R4 Action bar | Character (`open_requested("character")`) | No |

**Card grid and compact layout**: Two cards per row; one per row when the host's `compact` flag is true (viewport narrower than `compact_width = 1500 px` in `GameData.file("ui_windows")`: `1280×720` is compact, `1920×1080` is not). The window is 62 % of the screen wide. Text in a card wraps and never truncates; badges flow onto further lines, and any badge wider than `280 px` (such as a feud with an inherited cause) wraps at `280 px` so crowded pages keep window width (`--relationships-fixture --crowded`: 24 ties, 12 met). Per-direction bands and favour info live in the badges, so the compact layout loses no information.

### Component Inventory

| Zone | Component | Type | Shows | Interactive |
|---|---|---|---|---|
| R2 | Cap line | Text (`RowLabel`) | `"Ties 5 / 16"` (`Ties.cap`: `16` notable/player, `6` ordinary per `ADR-0014`), `"+n outside the cap"` (overflow pinned, mourner enmity), and **`"Soft slots n / limit"`** (rule 15c: soft-only records used out of `Ties.soft_limit`, reflecting `soft_reserve = 4` notable / `2` ordinary) | `TooltipLayer.set_tip()`: rule 5 (pinned never evicted; soft ties and debts compete) |
| R2 | Next eviction | Text (`RowLabel`) | **Only when soft slots are full**: `"Next to go if a new tie forms: <partner> (<kind>, <band>)"`, naming the exact record rule 7 would evict next (weakest soft tie or debt, then oldest, then lower id); otherwise `"Room for n more soft ties or debts."` | `TooltipLayer.set_tip()`: rule 7 tie-break order |
| R2 | Search | `LineEdit` | Filters by partner name and place using Foundation **`TextNorm.fold()`** (diacritics folded); matching cards stay at `100%` opacity, non-matches dim in place to `45%` opacity; `"n of m match"` is a polite AccessKit live region (`AccessibilityServer.LIVE_POLITE`) | `Ctrl+F`; IME-safe (`InputGuards.is_text_input_active()`) |
| R2 | Sort | `OptionButton` | `Kind` (default: feuds toward player first, then kind/name), `Strength`, `Name` (`TextNorm.fold()`), `Realm` | Yes; UI-local, persists for the screen |
| R2 | Group chips | Toggle `Button`s | `Pinned`, `Feuds`, `Soft ties and debts`, `Met, no tie` | Yes; UI-local, persist; a filtered-off group keeps its heading with `"hidden by the filter"` (sections never vanish) |
| R3 | Group inset | Container (`GameWindow.section_in`) | Parchment-toned inset (`Wood ground and parchment inset`) with group heading and count (`"Feuds (1)"`); registered as a section jump target; stays visible when filtered off | Section jump target (`Home`/`End`, `LT`/`RT`) |
| R3 | Person card | Panel (`Person card`) | One person: portrait medallion on the left; on the right the name link, subtitle `"realm · sect (or loose cultivator) · at place"` (missing parts omitted), attitude line (`"warm +18"`, band word + signed number, plus `"· died"` for the dead), then tie badges. Tie cards use a `64 px` medallion; met cards use `52 px` | Focus stop; carries the card `TooltipLayer` tooltip; `V`/`Shift+F10`/right-click/Gamepad `X` opens person verbs |
| R3 | Portrait medallion | Image (`Portrait frame and round medallion`) | Painted portrait (`PortraitPicker` from `portrait`) inside a round brass ring, desaturated/faded for the dead; missing portrait shows `PlaceholderArt` stripes inside the ring with tooltip `"PLACEHOLDER · No portrait yet"` (never a finished-looking stand-in). Marked **decorative** for AccessKit | Tooltip on placeholder only; skipped by screen readers |
| R3 | Name link | `LinkButton` | Partner's name (`" †"` when dead), tinted friend / hostile / neutral by attitude (`+30` / `−30`, backup cue only); accessible name `"Open <name>"`. Disabled with `"(record gone)"` if the partner record is missing | `Enter` / click / Gamepad `A`: opens `CharacterWindow` (`open_requested("person", partner_id)`) |
| R3 | Tie badge | Pill (`Tie badge`) | One per tie kind on the person (matching `relationships_window.gd:67–82`): painted **`assets/icons/ui/tie_<kind>.png`** icon (`RelationshipsWindow.kind_icon()`, falling back to `PlaceholderArt` stripes if missing — never Unicode emojis or color alone), kind label in `"Vietnamese (English)"` from `GameData.file("ui_windows").tie_kinds`, **band** word (`faint` 1–33 / `firm` 34–66 / `deep` 67–100) with **band pips** (`●○○` / `●●○` / `●●●` via `RelationshipsWindow.band_pips()`) for soft ties and debts, and **direction** in words (`toward you` / `toward them`; `you owe` / `they owe`). **An enmity held both ways renders one badge per direction, each with its own band.** A blood feud shows `"does not fade"` (pinned kinds have no strength); `"inherited: <cause>"` when passed down (rule 1b). Badge tints (brass pinned, cinnabar blood feud, dark red enmity, amber debt/favour, teal soft ties) are backup cues only and must meet `>= 4.5:1` contrast with bone text. Wraps at `280 px` max width | None of its own; the card tooltip carries the full detail |
| R3 | Favour badge | Pill + tooltip | `"favour owed: <caller>"` on a sworn sibling's card (amber tint + icon). Card tooltip carries the full rule 15c favour block (`npc-relationships.md:428–434, 896`): (1) **state** — one of three: **`awaiting call-in`** (presented by latest season `join + favour_call_seasons`, or first season reachable), **`presented`** (forced accept-or-refuse choice showing task type, size, and deadline if accepted), or **`accepted`** (active Quests deadline running, noting abandoning counts as a slight); (2) **exact refuse-cost branch** that applies — either friend tie band before → after (`friend − refuse_delta`), OR `"no friend tie: enmity forms"` with its resulting band (`enmity + refuse_delta`); (3) optional **`favour_cost`** in linh thạch that clears it. *(Implementation note: until Event Engine writes `presented`/`accepted` onto the tie record, records storing only the caller display `awaiting call-in` and state that `presented`/`accepted` populate once Event Engine writes state.)* | `TooltipLayer.set_tip()` on card |
| R3 | Card tooltip | `TooltipLayer` | Title = partner name, fact = realm, then one line per tie kind (badge words, `"strength n"`, cause when not inherited) plus the full rule 15c favour block when owed. Registered exclusively via `TooltipLayer.set_tip()` (zero built-in `tooltip_text`). Tie cards only; met cards have no tie tooltip | Hover / `Q` / `F2` / Gamepad `Y` |
| R3 | Met card | Panel (`Person card`) | A met person with no tie: same card layout without badges, `52 px` medallion | Name link opens `CharacterWindow`; `V`/`Shift+F10`/`X` opens verbs |
| R3 | Empty group | Text | `"none"` inside the group's parchment inset | No |

### Information Hierarchy

1. Danger and duty: blood feuds toward the player first among feuds, favours owed (with state and refuse-cost branch).
2. Pinned bonds (they carry build hooks and never evict).
3. Soft ties and debts with their bands, pips, and the cap / next-eviction line.
4. The met list (contacts who could become ties or trading partners via `CharacterWindow → BarterWindow`).

## States & Variants

| State | What changes |
|---|---|
| Normal | As the wireframe (2 cards/row at `>= 1500 px`) |
| Compact layout (`viewport < 1500 px`, e.g. `1280×720`) | 1 card/row; summary header wraps cleanly without horizontal scroll |
| No ties | `"You hold no ties yet."` above the four group insets |
| Soft slots full | The eviction line names `"Next to go if a new tie forms: <partner> (<kind>, <band>)"` instead of `"Room for n more soft ties or debts."` |
| Partner dead | Card keeps the tie (inherited ties live on the heir); name gets `" †"`, attitude line appends `"· died"`, portrait medallion desaturates to grey |
| Partner record gone | When a compacted/deleted partner record is missing from `WorldDB`: renders `PlaceholderArt` medallion, displays `partner_id` and `"(record gone)"` in place of name/subtitle, and disables the name link with a `TooltipLayer` tooltip (`"This person's record is no longer in the world."`) — never crashes |
| Portrait or tie icon missing | `PlaceholderArt` magenta-and-ink stripes inside the medallion ring (`"PLACEHOLDER · No portrait yet"`) or tie icon slot; never a finished-looking stand-in |
| No sect | Subtitle displays `"loose cultivator"` |
| Search active | Matching cards stay `100%` opacity; non-matches dim in place to `45%` opacity; `"n of m match"` updates via `AccessibilityServer.LIVE_POLITE` |
| Group filtered off | Group inset heading stays visible with `"hidden by the filter"` |
| Relationships off in this build | Single notice line: `"Relationships are switched off in this build (npc_relationships.json is not loaded)."` |
| Event waiting (`Look-only`) | Nothing to lock (page is strictly read-only); browsing and opening `CharacterWindow` remain available (`CharacterWindow` itself applies `Look-only` to verbs) |
| Session job busy (`BackgroundCall` active) | Keeps displaying the last committed snapshot; suppresses all `GameQuery` re-reads (`ADR-0006`); host-owned **`TooltipLayer.busy: Callable`** returns `true` so `TooltipLayer` calls no tip `Callable`s and opens no new tooltips until `BackgroundCall` completes (`ADR-0005:159`, `tooltip_layer.gd:29`) |
| Error / Data unavailable | If `GameQuery.relationships(s)` fails or returns malformed/empty data unexpectedly, renders a safe parchment fallback banner (`"Unable to load relationships data."`) with `[Retry]` and `[Close]` buttons — never crashes or leaves an empty frame |
| Recently faded (`npc-relationships.md:91`) | **Explicitly deferred to post-M2**: `npc-relationships.md:91` reserves a player-only fades list on this page (`reason == "faded"`). Deferred post-M2 because live `GameQuery.relationships(s)` projects active ties only (`past_ties` fade-history projection is not yet in `GameQuery`); when added, it will render as a collapsible bottom `"Recently faded"` inset below `Met, no tie` so it never displaces active ties |

## Interaction Map

| Input | Action |
|---|---|
| `R` | Open / close Relationships page |
| `Ctrl+F` | Focus the Search `LineEdit` |
| `Tab` / `Shift+Tab` | Move focus through Search, Sort, Group chips, section headings, then each card (focus stop) and its name link in row-major order, then the R4 action bar |
| Gamepad `D-pad` | Row-major navigation across the 2-column card grid (1-column in compact), R2 header controls, and R4 action bar |
| `Enter` / Click / Gamepad `A` | On a name link: open that person's `CharacterWindow`; on a chip/sort/action bar button: toggle or activate |
| `Q` / `F2` / Hover / Gamepad `Y` | Open the tie tooltip on the focused/hovered tie card (`TooltipLayer.ACTION` = `Q`/`F2`, rebindable; Gamepad `Y` opens a locked tooltip with focus inside it per `hud.md:829`; **`F2` stays active while Search has focus** per `hud.md:809`) |
| `V` / `Shift+F10` / Right-click / Gamepad `X` | Open the focused person's verbs (`CharacterWindow` scrolled to Interact tab, where `Trade` routes to `BarterWindow`; on a dead person, opens their sheet at the death banner per `hud.md:804, 834`; **`Shift+F10` stays active while Search has focus**) |
| `Home` / `End`, Gamepad `LT` / `RT` | Section jumps across the four group headings (`Pinned`, `Feuds`, `Soft ties and debts`, `Met, no tie`) via `GameWindow.section_in()` (`relationships_window.gd:158`) |
| `Alt+←` / `Alt+→`, Mouse 4 / 5 | Step backward / forward through `WindowHost` history |
| `Esc` / Gamepad `B` | Exact **`EscRouter.pick()`** precedence (`ADR-0005`, `hud.md:788–801`): **1.** close top level of open `TooltipLayer` chain → **2.** cancel active IME composition or blur focused Search `LineEdit` (`InputGuards.is_text_input_active()`) → **3.** close the panel (returning focus to the opener) |

**IME & Single-Letter Hotkey Guard (`ADR-0010`, `control-manifest.md:152, 163`)**: All single-letter hotkeys (`R`, `Q`, `V`, etc.) are suppressed whenever `InputGuards.is_text_input_active()` returns `true` — checking `LineEdit`/`TextEdit` focus AND guarding `DisplayServer.ime_get_text()` and `DisplayServer.ime_get_selection()` behind `if DisplayServer.has_feature(DisplayServer.FEATURE_IME):` so Vietnamese IME never triggers window hotkeys and headless CI never logs unguarded IME errors. Non-letter `F2` (tooltip) and `Shift+F10` (verbs) remain active while Search is focused.

Every key is rebindable (`design/ux/hud.md` Platform Adaptation).

## Data Requirements

All screen data comes from one pure read-only snapshot, **`GameQuery.relationships(s)`**, plus static UI presentation metadata from **`GameData.file("ui_windows")`** (zero direct `FileAccess` JSON reads in `src/ui/` per `ADR-0012`).

- **`ADR-0006` Pure-Peek & Concurrency Contract**: `GameQuery.relationships(s)` uses `Ties` pure read helpers (`ties_of`, `cap`, `soft_only`, `room`, `soft_s`, `debt_s`) over `WorldDB`'s indexed `_tie_ix` / `_tie_pair` lookups (`ADR-0014`), returns **`duplicate(true)` deep copies**, leaves `to_dict()` and `session.rng` identical before and after, and is **never called while `BackgroundCall` runs**.
- **`ADR-0014` Sparse Ties & On-Demand Opinions**: Sparse pair records obey `cap_ordinary = 6`, `cap_notable = 16` (player uses `16`), `soft_reserve = 4` (notable) / `2` (ordinary), and `met_notable_max = 500`. Opinions/attitudes are computed strictly on demand via `NPC Traits` F3 (zero stored opinion matrix).

| Element | Source / `GameQuery` Path | Owner System | Update Trigger | Null / Missing Handling |
|---|---|---|---|---|
| Feature flag (`off`) | `GameQuery.relationships(s).off` | NPC Relationships (`#46`) | Open; after committed job; End turn | `true` → single `"Relationships are switched off…"` notice |
| Cap & soft-slot counts | `cap`, `held`, `outside_cap`, `soft_used`, `soft_limit`, `room` | NPC Relationships (`#46`, `ADR-0014` `6`/`16` caps, `2`/`4` soft reserve) | Open; after committed job; End turn | Defaults to `0`; `outside_cap == 0` omits `(+n outside the cap)` |
| Next eviction preview | `next_evict: {partner, kind, band}` | NPC Relationships (`#46` Rule 7: weakest → oldest → lower id) | Open; after committed job; End turn | `{}` when `room > 0` → shows `"Room for n more soft ties or debts."` |
| Tie cards list | `ties: [{partner_id, partner, alive, record_gone, realm, place, sect, attitude, band_word, portrait, group, kinds: [{kind, band, strength, direction, inherited, cause, set_season}], favour, favour_info}]` | NPC Relationships (`#46`) + NPC Traits (`#42` F3 on-demand opinion) + Character/Travel | Open; after committed job; End turn | Empty `ties` → `"You hold no ties yet."`; `sect == ""` → `"loose cultivator"`; missing `realm` or `place` omits that segment; `record_gone == true` or missing partner record → `PlaceholderArt` medallion + `partner_id` + `"(record gone)"` + disabled link; `portrait == {}` → `PlaceholderArt` |
| Favour block | `ties[].favour_info: {caller, state, deadline_season, task_type?, task_size?, task_deadline?, refuse_branch, refuse_before?, refuse_after?, favour_cost?}` | NPC Relationships (`#46` Rule 15c) + Event Engine (`#23`) | Open; after committed job; End turn | Absent/empty when no favour owed; missing Event Engine state falls back to `"awaiting call-in"` with explicit note |
| Met (no tie) list | `met: [{id, name, realm, place, sect, attitude, band_word, portrait}]` | World Database / Interaction (`#30`, `met_notable_max = 500`) + NPC Traits (`#42` F3) | Open; after committed job; End turn | Empty → `"none"` in Met inset; `sect == ""` → `"loose cultivator"`; missing `portrait` → `PlaceholderArt` |
| Tie kind metadata & icons | `GameData.file("ui_windows").tie_kinds` + `assets/icons/ui/tie_<kind>.png` | Data Registry (`ADR-0012`) + Art Pipeline | Static per locale (rebuilt on `locale_changed`) | Unknown kind falls back to raw key; missing icon PNG renders `PlaceholderArt` stripes |

## Events Fired

- `open_requested("person", partner_id)` — opens `CharacterWindow` about that partner (or the player's own sheet); from there, Interact → `Trade` routes to `BarterWindow` (`market-window.md`). *(The kind name `"person"` is retained from the legacy person window; see OQ 6.)*
- `open_requested("character")` — R4 action bar button: opens the player's own `CharacterWindow`.
- **UI-local controls emit `null` session events**: `Search`, `Sort`, and `Group chips` mutate local presentation state only and emit zero session actions or jobs.

## Transitions & Animations

- **`WindowHost` enter/exit**: `motion_fast` (`150 ms`), collapsing to **`0 ms` (instant)** under Reduced Motion via `hud.md:870`'s central motion helper.
- Search dimming (`100%` ↔ `45%`) and group chip toggles apply immediately with no custom per-card animation.

## Input Method Completeness Checklist

- [x] Keyboard: Search (`Ctrl+F`), Sort, Group chips, section jumps (`Home`/`End`), cards, name links, tooltips (`Q`/`F2`), person verbs (`V`/`Shift+F10`), history (`Alt+←/→`), and `Esc` unwind
- [x] Mouse: everything clickable, hover tooltips, right-click person verbs, mouse 4/5 history
- [x] Gamepad: Partial — `D-pad` row-major card/header navigation, `A` open/activate, `B` `EscRouter` back/close, `Y` locked tooltip, `X` person verbs, `LT`/`RT` section jumps
- [x] No hover-only information: `Q`/`F2`/Gamepad `Y` open the card tooltip; bands, pips, and directions are printed in badge text

## Accessibility

- **Committed Tier**: **Standard + Reduced Motion + AccessKit** (`design/accessibility-requirements.md`, committed 2026-11-22).
- **Typography & Hit Targets**: **`>= 16 px`** floor for all panel text, headers, cards, and badges at `>= 100%` UI scale (`>= 14 px` strictly for secondary lines inside `TooltipLayer` tooltips). Every interactive control (chips, sort dropdown, name links, action bar buttons) meets **`>= 32×32 layout px`** (`>= 24×24 screen px` at `75%` scale per `hud.md:856`).
- **Contrast (Binding — Art Bible §4)**: **`>= 4.5:1`** contrast for all text on parchment insets, person cards, and every tie badge tint (brass, cinnabar, dark red, amber, teal) with bone text; strictly forbid `#C9A25A` gilt text on parchment and `#84191B` on dark wood. **`>= 3:1`** contrast for icons, band pips, and focus rings.
- **Never Color Alone**: Tie kinds use painted `tie_<kind>.png` icons + `"Vietnamese (English)"` words; bands use words (`faint` / `firm` / `deep`) + pips (`●○○` / `●●○` / `●●●`); directions use explicit words; attitudes show band word beside signed number (`"warm +18"`); dead partners show `" †"` and `"· died"` in addition to faded portraits.
- **Screen Reader (AccessKit, Godot 4.7.1)**:
  - **Decorative portraits**: `PortraitPicker` / `PlaceholderArt` medallions are marked decorative and skipped by AccessKit; the card focus stop and adjacent `Name link` (`"Open <name>"`) carry all semantics.
  - A tie card's accessible name reads each badge's kind words, band, and direction separated by semicolons, then the partner's name (e.g. `"Huyết thù (blood feud), toward you, does not fade, inherited: your master was slain; Hắc Sát"`); two-way enmity reads both directions with their bands.
  - A met card reads `"<name>, <realm>"`; the name link reads `"Open <name>"`; cap and eviction lines read as text.
  - Search match count (`"n of m match"`) sets **`Control.accessibility_live = AccessibilityServer.LIVE_POLITE`** (`control-manifest.md:152`).
- **Tooltip Compliance (`ADR-0005`)**: 100% of tooltips use `TooltipLayer.set_tip()` (zero built-in `Control.tooltip_text`).
- **Valid `UiScale` Test Matrix (`accessibility-requirements.md:96`, `hud.md:769`)**:
  - `1280×720` @ **`75%`** and **`100%`** (capped at `100%` so layout area never drops below `1280×720`; compact 1-column).
  - `1920×1080` @ **`75%`**, **`100%`**, and **`150%`** (`150%` applies at `1920×1080`+ only; text floors enforced at `>= 100%`).

## Localization Considerations

- **Routing (`ADR-0010`, `control-manifest.md:149, 162`)**: 100% of player-facing strings route through dependency-injected **`loc.t()`**, **`loc.tn()`**, **`loc.resolve_data()`**, and **`loc.fmt.*`** — **zero bare `tr()`, `tr_n()`, or `TranslationServer.translate()`** in `src/ui/` *(existing `tr()` calls in `relationships_window.gd` migrate during the M0/M1 `Loc` pass)*.
- **Search Folding**: Diacritic-folded search and Name sort route exclusively through Foundation **`TextNorm.fold()`** (`src/core/text_norm.gd`).
- **Expansion Budget**: All labels, headers, cards, and badges accommodate **`+40%` string expansion (`en_PSEUDO`)** by word-wrapping (badges wrap at `280 px` max width and flow onto additional lines; never clip or ellipsis-truncate). Numbers follow `loc.fmt`.

| UI Element | Base (EN/VI) Max Chars | `+40%` (`en_PSEUDO`) Budget | Overflow Behavior |
|---|---:|---:|---|
| Header cap & soft-slots line | 56 | 78 | Word-wrap onto 2nd line |
| Next eviction / room line | 68 | 95 | Word-wrap (`AUTOWRAP_WORD_SMART`) |
| Group heading (`Title (N)`) | 26 | 36 | Word-wrap inside inset header |
| Filter chip label | 22 | 31 | `HFlowContainer` wraps chips to next row |
| Sort option label (`Sort: …`) | 20 | 28 | Popup `max_size = 360×320`; button expands |
| Card title (partner name + `" †"`) | 28 | 39 | Word-wrap; never truncate |
| Card subtitle (`realm · sect · at place`) | 60 | 84 | Word-wrap onto 2–3 lines |
| Attitude line (`band ±N · died`) | 28 | 39 | Word-wrap |
| Tie badge (kind + band + dir + cause) | 64 | 90 | Internal wrap at `280 px` max width; flow wraps badges |
| Favour badge & tooltip block | 36 (pill) / 220 (tip) | 50 / 308 | Pill wraps at `280 px`; tooltip grows vertically |

## Acceptance Criteria

- [ ] `[GdUnit]` `GameQuery.relationships(s)` returns `duplicate(true)` deep copies matching `Ties` (`cap_ordinary = 6`, `cap_notable = 16`, `soft_reserve = 4`/`2`, `held`, `outside_cap`, `soft_used`, `soft_limit`, `room`), computes opinions on demand with zero stored opinion matrix, and leaves `to_dict()` and `session.rng` unchanged.
- [ ] `[GdUnit]` When soft slots are full, the next-eviction line names the exact record evicted by the tie-break **`weakest soft tie or debt → oldest → lower id`**; when `room > 0`, it displays `"Room for n more soft ties or debts."`.
- [ ] `[GdUnit]` Every tie and met entry carries `sect` (`""` renders as `"loose cultivator"`) and `portrait`; `tie_kinds` reads strictly via `GameData.file("ui_windows")` (zero direct `FileAccess` JSON reads per `ADR-0012`).
- [ ] `[GdUnit]` Groups appear in exact order `Pinned`, `Feuds`, `Soft ties and debts`, `Met, no tie`; toggling a group chip hides its cards while keeping its heading with `"hidden by the filter"` and emits zero session events.
- [ ] `[GdUnit]` Sorting by Strength orders soft cards strongest first; sorting by Name uses `TextNorm.fold()`.
- [ ] `[GdUnit]` Clicking / pressing `Enter` on a partner's name emits `open_requested("person", partner_id)`; `V`/`Shift+F10`/Gamepad `X` targets the partner's Interact verbs; R4 `"Character"` emits `open_requested("character")`.
- [ ] `[GdUnit]` Tie badges render painted `assets/icons/ui/tie_<kind>.png` icons (or `PlaceholderArt` stripes if missing — never Unicode emojis), `"Vietnamese (English)"`, band word + pips (`●○○`/`●●○`/`●●●`), and direction in words; two-way enmity renders one badge per direction; blood feud shows `"does not fade"`.
- [ ] `[GdUnit]` A sworn sibling's favour badge and `TooltipLayer` card tooltip display the full rule 15c block inline: state (`awaiting call-in` / `presented` / `accepted`), call-in timing (`join + favour_call_seasons`), exact refuse-cost branch (`friend − refuse_delta` band before/after OR `"no friend tie: enmity forms"`), and optional `favour_cost`.
- [ ] `[GdUnit]` A compacted/deleted partner (`record_gone`) displays the `PlaceholderArt` medallion, `partner_id`, and `"(record gone)"` with the name link disabled and carrying an explanatory tooltip; an unexpected query failure renders the safe Error fallback banner with `[Retry]`/`[Close]`.
- [ ] `[GdUnit]` `Relations` entry (from `CharacterWindow`) and multi-person Map area bubble entry (`hud.md:1201`) both re-enable all group chips and pre-fill search with the target person or place name.
- [ ] `[GdUnit]` Search filters via Foundation `TextNorm.fold()` (diacritics folded), dims non-matches to `45%` opacity, and updates `"n of m match"` with `Control.accessibility_live = AccessibilityServer.LIVE_POLITE`.
- [ ] `[GdUnit]` `InputGuards.is_text_input_active()` guards `DisplayServer.ime_get_text()`/`ime_get_selection()` behind `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`, suppresses single-letter hotkeys (`R`, `Q`, `V`) while Search has focus, and keeps `F2` and `Shift+F10` active.
- [ ] `[GdUnit]` `EscRouter.pick()` unwinds in exact order: `TooltipLayer` top level → IME/Search `LineEdit` blur → close panel; `Home`/`End` and Gamepad `LT`/`RT` jump across all 4 group headings via `GameWindow.section_in()`.
- [ ] `[GdUnit]` Zero built-in `Control.tooltip_text` is set anywhere on the page (`TooltipLayer.set_tip()` exclusively); while `BackgroundCall` runs, host-owned `TooltipLayer.busy: Callable` returns `true` and zero session re-reads occur.
- [ ] `[GdUnit]` 100% of strings route via `loc.t()`/`loc.tn()`/`loc.resolve_data()`/`loc.fmt.*` (zero bare `tr()`); every tie card's accessible name includes badge kind, band, direction, and partner name; name links read `"Open <name>"`; portrait medallions are skipped as decorative by AccessKit.
- [ ] `[GdUnit]` Total read + build (including cached portraits for 16 ties and 200 met people) completes in **`< 50 ms`**, and steady-state frame time stays **`<= 16.7 ms`**.
- [ ] `[Screenshot]` Retained in `production/qa/evidence/ui-windows/`: **`1280×720 @ 75%` and `100%`** (compact 1-column), **`1920×1080 @ 75%`, `100%`, and `150%`** (2-column; `32-relationships-illustrated-1920x1080.png` exists for `100%`), plus **`+40%` `en_PSEUDO`** crowded pass — nothing clips, hit targets `>= 32×32 layout px`, contrast `>= 4.5:1` text / `>= 3:1` controls verified.

## Open Questions

1. **Painted tie icons**: `assets/icons/ui/tie_<kind>.png` icons replace earlier text glyphs (`relationships_window.gd:75`); any kind missing its PNG renders `PlaceholderArt` stripes until painted under the art budget.
2. **Event Engine favour states**: `presented` and `accepted` states are specified in full above; until the Event Engine call-in writes those states onto the tie record, live records store only the caller and show `"awaiting call-in"`.
3. *(Resolved 2026-11-24)* The player's relationships section is this window, opened from `CharacterWindow`'s Interact tab (`"Relations"`), the Z2 Relationships button / `R`, and multi-person Map area bubbles.
4. *(Decided 2026-11-24, UI owner)* Focus order across the 2-column grid is row-major; both the card and its name link stay focus stops.
5. *(Closed 2026-11-30)* Section jumps (`Home`/`End`, `LT`/`RT`) are active via `GameWindow.section_in()` (`relationships_window.gd:158`).
6. *(Decided 2026-11-24, UI owner)* The event kind stays `"person"`; `MapScreen` routes it to `CharacterWindow`.
7. *(Closed 2026-11-24)* Tie and favour badges meet the `16 px` floor (`relationships_window.gd`).
8. *(Closed 2026-11-30)* Portrait medallions are bindingly specified as decorative (skipped by AccessKit) in Accessibility; code follow-up ensures AccessKit node flags match.
9. *(Closed 2026-11-30)* Open-time budget is set to `< 50 ms` total read + build (cached portraits) and `<= 16.7 ms` steady-state frame time (see Acceptance Criteria).
10. *(Closed 2026-11-30)* Partner record-gone fallback (`PlaceholderArt` medallion + `partner_id` + `"(record gone)"`, disabled link with tooltip) is specified in States & Variants and Acceptance Criteria; code follow-up builds the rendering branch.
11. *(Closed 2026-11-30)* `>= 4.5:1` text contrast on badge tints and parchment surfaces (Art Bible §4) is a binding Accessibility requirement verified by the screenshot AC.
12. *(Closed 2026-11-24)* `interaction-patterns.md` includes Person card, Portrait frame & round medallion, Wood ground & parchment inset, and the wide illustrated side-panel note.
13. **Project-wide gap**: `design/player-journey.md` does not exist yet (already tracked in `hud.md:1281`); arrival context was cross-checked against `hud.md`, `character-sheet.md`, and `market-window.md`.
14. **Post-M2 deferral (`npc-relationships.md:91`)**: Player's `"Recently faded"` collapsible bottom inset is explicitly deferred post-M2 pending `past_ties` projection in `GameQuery.relationships(s)`.
