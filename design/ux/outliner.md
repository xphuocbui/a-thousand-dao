# UX Spec: Outliner

> **Status**: **Approved 2026-11-30** (independent Round 2 /ux-review: 0 blockers; synced to M0/M1/M2 decisions)
> **Note**: The illustrated rebuild (portraits, parchment insets, icon tiles) covers major Z6 windows. The outliner is
> deliberately compact and readable: flat buttons and labels directly on the Z2 Rosewood wood plate (`#2A1A12`–`#40291B`),
> no portraits or large icons.
> **Author**: Claude + ux-designer
> **Last Updated**: 2026-12-14 (synced 8-key `"frontend"` save block per `ADR-0007` 2026-12-14 amendment; mortal `outliner_pins` cap stays `12`)
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial (`design/ux/hud.md` Platform Adaptation)
> **Template**: UX Spec (lean: the headings of `design/ux/person.md`)
> **Sources**: `design/ux/hud.md` (Z2; element 6; States `"Nothing to show"`; Visual Budget auto-collapse; Tuning Knobs), `design/ux/character-sheet.md` (Pin / Unpin on NPC Interact tab), `design/ux/beasts-window.md` & `design/gdd/spirit-beasts.md:657` (`COMPANIONS` group, `"colony:"` namespacing), `design/ux/market-window.md:97–98, 772` (Z1a Auction/Claim boundary), `design/ux/interaction-patterns.md:443–452` (Outliner, Toast), `design/art/art-bible.md` §4 (`:196–209` wood-plate contrast), `design/accessibility-requirements.md`, `docs/architecture/ADR-0005`, `ADR-0006`, `ADR-0007` (2026-11-29 & 2026-12-14 amendments), `ADR-0010`, `ADR-0011`.
> **Patterns used**: Outliner (**variant flagged for `interaction-patterns.md:443–452`**: single scrollable list grouped `Ongoing / Quests / Stories / People / Places / Companions` instead of tabs; pins preserve pin order with no sorting; names wrap in the `144 px` column; live value is the band word, stage/seasons, companion status, or travel time with exact numbers in tooltip), Link styles, Nested lockable tooltip (`ADR-0005`), **Toast** (`toast_seconds`).

---

## Purpose & Player Need

"What needs my attention right now, and where are the people, places, quests, stories, and companions I follow?"
A compact, always-available column tucked under the Z2 window buttons: **Ongoing** blockers (waiting event, mercy
decision), active **Quests** and **Stories**, pinned **People** (location & attitude), automatic **Places** (Home and
Sect Seat travel times), and pinned **Companions** (Spirit/Natal Beasts and Spirit Insect Colonies). One click opens the
owning window directly.

**Boundary with Market / Auctions / Claim Box (`market-window.md:97–98, 772`):** Open Periodic Auctions and waiting Place
Claim Box lots live exclusively in the **HUD Z1a Alert Row** and `MarketWindow`'s inline `Claim (N)` pill — they are
**not** duplicated as Outliner sections.

## Player Context on Arrival

Always docked on the Map Screen in HUD Z2 (below the window buttons on a `144 px` Rosewood plate), unless collapsed by
the player setting `outliner_open` or compact `1280 × 720` default auto-collapse. Rows refresh on every End turn
(`hud.md` element 6) and immediately after any action or pin toggle.

## Navigation Position

Part of the persistent Map Screen HUD (Z2), not a Z6 window. Clicking a row opens the owning Z6 window (`CharacterWindow`
Interact tab, `PlacePanel`, `QuestsWindow` Quests/Stories tab, `BeastsWindow` focused on that companion), opens
`AbodeScreen`, or opens the waiting Z7 Event / Mercy modal.

## Entry & Exit Points

| Entry / Trigger | Source | Effect |
|---|---|---|
| `[Pin]` / `[Unpin]` button | `CharacterWindow` (NPC `Interact` tab action bar) | Adds/removes that person in `PEOPLE`. Past `outliner_pins_max = 12` (shared across People + Companions), does nothing and fires toast **`"Outliner full (12 pins max)"`** |
| **`[Pin ★]` / `[Unpin]` toggle** | `BeastsWindow` (Tab 1 Spirit Beast card / Tab 2 Spirit Insect Colony pane) | Adds/removes that beast (`beast_id`) or colony (**`"colony:" + colony_id`**) in `COMPANIONS`. Shares `outliner_pins_max = 12` with People; past 12 fires toast **`"Outliner full (12 pins max)"`** |
| `×` button / `Delete` / Gamepad `X` | Outliner `PEOPLE` or `COMPANIONS` row | Unpins that entry and recovers focus deterministically (next sibling row → previous row → Header toggle) |
| Header toggle (`Outliner ▾` / `Outliner ▸`) | Outliner Header | Collapses/expands rows and saves `outliner_open` via `toggled(open: bool)` |

---

## Layout Specification

### ASCII Wireframe (Z2, `144 px` wide Rosewood plate, under Z2 window buttons)

```
┌─────────────────────────┐
│ Outliner ▾              │  Header toggle (brass on rosewood)
├─────────────────────────┤
│ ONGOING                 │
│  ! Event waiting: …     │
│  ! Mercy: Duel          │
│ ─────────────────────── │
│ QUESTS                  │
│  ⚠ Clear Ash Wolf       │
│    2/3 Hunt · 1s        │
│ ─────────────────────── │
│ STORIES                 │
│  ✦ Jade Flute Debt      │
│    Act II               │
│ ─────────────────────── │
│ PEOPLE                  │
│  Trần Vân             × │
│    Thanh Vân · warm     │
│  Hắc Sát † died       × │
│ ─────────────────────── │
│ PLACES                  │
│  Home: Tùng Hạ   here   │  ← place & distance share ONE row (right-aligned)
│  Seat: Thanh Vân 2.0 s  │
│ ─────────────────────── │
│ COMPANIONS              │
│  Thanh Loan           × │
│    S2 · Loy 85          │
│  Hỏa Tàm              × │
│    18/25 · Breed        │
│ ─────────────────────── │
│ Nothing pinned yet      │  ← shown only when no Ongoing/Quests/Stories/People/Companions
└─────────────────────────┘
```

### Layout Zones

| Zone | Position & Geometry | Holds | Behavior |
|---|---|---|---|
| **Header Toggle** | Top of Outliner inside Z2 (`144 px` wide Rosewood plate) | `"Outliner ▾"` / `"Outliner ▸"` button (`>= 32 px` height) | Expands/collapses the Sections column; emits `toggled(open: bool)` and persists `outliner_open` |
| **Scrollable / Collapsible Sections Column** | Directly beneath Header (`144 px` wide, Rosewood `#2A1A12`–`#40291B` plate) | Vertical stack of active groups in fixed order: `ONGOING` → `QUESTS` → `STORIES` → `PEOPLE` → `PLACES` → `COMPANIONS`, separated by thin brass dividers | Hidden when collapsed; scrolls vertically if taller than remaining Z2 height (zero horizontal scroll); names wrap cleanly |
| **Empty Row** | Beneath `PLACES` inside Sections Column | One-line label **`"Nothing pinned yet"`** (explicitly updated from `hud.md:673`'s `"Pin people, places or quests here"`) with how-to-pin tooltip via `TooltipLayer` | Shown when `Ongoing`, `Quests`, `Stories`, `People`, and `Companions` are all empty (`Home`/`Seat` are automatic and do not hide it) |
| **Compact Auto-Collapse (`1280 × 720`)** | Z2 layout width `< compact_below` (`1600 × 900`) | Header Toggle only (`Outliner ▸`) | Auto-collapses first per `hud.md` Visual Budget step 1 **only** while player has never explicitly changed `outliner_open`; player choice always wins |

### Component Inventory

| Section / Zone | Component | Type | Shows | Interactive |
|---|---|---|---|---|
| Header | Toggle | `Button` (`>= 32 px` h) | `"Outliner ▾"` / `"Outliner ▸"` | Click / `Enter` / `A`: collapse/expand; stores `outliner_open` |
| `ONGOING` | Event & Mercy rows | `Button` (`>= 32 px` h) | `"! Event waiting: <title>"` and `"! Mercy: <title>"` (`outliner_panel.gd:67–80`) | Click / `Enter` / `A`: `event_requested`; `TooltipLayer` summary |
| `QUESTS` | Active quest rows | `Button` + sub-label | Optional `⚠` tight-deadline mark + quest name; sub-line shows stage (`stage_txt`) + seasons left (`loc.tn()` — never hardcoded `"mùa"`/`"gấp hạn"`). Tight-deadline warning text uses light cinnabar `#E88A78` on wood (`6.7:1 / 5.4:1`) + `⚠` | Click / `Enter` / `A`: `quest_requested(id)`; `TooltipLayer` deadline/stage summary |
| `STORIES` | Active story rows | `Button` + sub-label | `"✦ <name>"` + stage label (`stage_label`) | Click / `Enter` / `A`: `story_requested(id)`; `TooltipLayer` stage & remaining budget summary |
| `PEOPLE` | Pinned person rows | Link `Button` + `×` `Button` + sub-label | Person name (link style), location (`"travelling"`, `"unknown"`, or `"† died"` in `#E88A78`), attitude band word (`hostile..close`) | Click / `Enter` / `A`: `person_requested(id)` (`CharacterWindow` Interact tab); `×` / `Delete` / `X`: `unpin_requested(id)`; `Q` / `F2` / `Y` / hover: `TooltipLayer` (realm, place, exact attitude) |
| `PLACES` | Home & Sect Seat rows | Single-row `Button` | `"Home: <place>"` and `"Seat: <place>"` with distance right-aligned on the **same row**: `"here"`, `"N.N seasons"` (one decimal via `loc.fmt`), or `"no route"` | Click / `Enter` / `A`: centres map & emits `abode_requested` (Home) or `place_requested(id)` (Seat). **Hover / `Q` / `F2` / `Y`:** lightweight `TooltipLayer.set_tip()` summary (place name, region, exact travel time / abode status — honoring `hud.md` Philosophy rule 4 `"Hover anything for information"`) |
| **`COMPANIONS`** | Pinned Beast / Colony rows | Link `Button` + `×` `Button` + sub-label | **Spirit / Natal Beast:** name + stage (or injury / `"† died"` / `"released"`) + loyalty (`Loy N`). **Spirit Insect Colony:** species + `N / evolve_min_count` + care mode (`Breed`/`Maintain`/`Dormant` or `"disbanded"`) | Click / `Enter` / `A`: `companion_requested(id)` (opens `BeastsWindow` focused on that beast/colony); `×` / `Delete` / `X`: `unpin_requested(pin_id)` (using `"colony:" + colony_id` for colonies); `Q` / `F2` / `Y` / hover: `TooltipLayer` summary (realm/tier, loyalty/count, active/benched, feed status) |
| Empty | Empty label | `Label` | **`"Nothing pinned yet"`** | Hover / `Q` / `F2`: `TooltipLayer` how-to-pin hint (Character Sheet & Beasts Window) |

**Shared Pin Limit:** `outliner_pins_max = 12` shared across pinned **People** and **Companions** combined. Attempting a
13th pin leaves pins unchanged and displays toast **`"Outliner full (12 pins max)"`** (`toast_seconds`, `3,000 ms`,
player-adjustable `2–6 s`).

---

## States & Variants

| State | Trigger | What changes |
|---|---|---|
| Expanded | Default (`outliner_open == true` or player expanded) | All populated sections render as wireframe |
| Collapsed | `outliner_open == false`, or compact `1280 × 720` default when setting was never touched | Header Toggle only (`"Outliner ▸"`) |
| **Loading / Busy (`BackgroundCall`)** | A season turn, action, or save/load runs off-thread (`ADR-0006`) | No initial loading spinner; rows retain last snapshot with **zero `GameSession` reads** during `BackgroundCall` and re-read on job completion; host-owned `TooltipLayer.busy: Callable` returns `true` (`ADR-0005` — panel never assigns a `bool` to `TooltipLayer.busy`) |
| **Malformed `"frontend"` Save Error** | Loaded save has missing, non-`Dictionary` `"frontend"` block, or mistyped `outliner_pins` (e.g., `123`) | `ADR-0007` per-field typed guards (`block is Dictionary`, `block.get("outliner_pins") is Array`) leave live pins untouched cleanly with **zero crash** and **zero `_menu.set_busy(false)` deadlock** |
| **Pin Limit Reached (`12`)** | Pinning a 13th person or companion | Pin rejected; toast **`"Outliner full (12 pins max)"`** fires (`toast_seconds` `3,000 ms`, adjustable `2–6 s`, polite live announcement) |
| Pinned person died | Person `alive == false` | `"† died"` (in `#E88A78` light cinnabar + word) stays until unpinned |
| **Pinned companion died / released / disbanded** | Beast died/released or colony disbanded | Shows `"† died"`, `"released"`, or `"disbanded"` (in `#E88A78` + word) until unpinned |
| No sect / No event / No mercy | Optional record absent | Omitted cleanly (no empty heading) |
| Person's place unknown | Location unknown | Shows localized `"unknown"` |
| Pin store unreadable | `user://outliner_pins.cfg` missing or corrupt | Starts empty; never crashes or blocks HUD |

---

## Interaction Map (Target Contract)

**Focus order inside Z2 Outliner:** `Header Toggle → ONGOING → QUESTS → STORIES → PEOPLE → PLACES → COMPANIONS`.
`F6` jumps into HUD Z2; every interactive row and `×` button has `>= 32 × 32 px` hit targets, hover highlights, and a
visible `>= 3:1` focus ring.

| Input | Platform | Action |
|---|---|---|
| `Tab` / `Shift+Tab`, `Up` / `Down` | Keyboard & Gamepad `D-Pad` | Navigate rows & `×` buttons in strict section order inside Z2 |
| Click / `Enter` / Gamepad `A` | All | Activate focused Header toggle or open the row's target window/event |
| `×` (click / `Enter` / `A`) | All | Unpin that person or companion |
| **`Delete`** | Keyboard | Unpin when pressed on **any focused control of a pinnable row** (name button or `×`) |
| **Gamepad `X`** | Gamepad (Partial) | Unpin focused person or companion row (`hud.md` Partial gamepad contract) |
| **Hover / `Q` / `F2` (`tooltip_open`) / Gamepad `Y`** | All | Open lockable `TooltipLayer` tooltip (`ADR-0005`, `hud.md:327`) on any row (Ongoing, Quest, Story, Person, Place, Companion, Empty) |
| `Esc` (via `EscRouter.pick()`) | Keyboard / Gamepad `B` | Close top locked tooltip if open; otherwise leave Z2 focus zone |

**Deterministic Focus Recovery After Unpin:** When a pinned `PEOPLE` or `COMPANIONS` row is unpinned via `×`, `Delete`,
or Gamepad `X`, `show_view()` preserves focus by focusing the **next sibling row** in that section, else the **previous
row**, else the **Header Toggle** (never dropping focus to `null`).

> **Implementation note (current code debt in `src/ui/hud/outliner_panel.gd`):** As of 2026-11-29, `outliner_panel.gd`
> currently restricts `Delete` to the name button only, rebuilds rows without focus recovery across `show_view()`, omits
> Gamepad `X`-to-unpin, uses `10–12 px` font overrides instead of `16 px`, omits Place tooltips and the `COMPANIONS`
> group, and contains bare `tr()` + hardcoded `"mùa"` / `"gấp hạn"` strings (`L323–353`). All items above are the
> binding target contract to implement in the M0/M1 UI stories.

---

## Data Requirements

One read, **`GameQuery.outliner(s, pins)`** (pure-peek deep copy via `ADR-0006`; zero `GameSession` reads during
`BackgroundCall`). All tooltips register exclusively via `TooltipLayer.set_tip()` with host-owned
`TooltipLayer.busy: Callable` (`ADR-0005`; zero built-in `Control.tooltip_text`).

| Data | Owning system | Update trigger | When missing (null handling) |
|---|---|---|---|
| `people` (`[{id, name, place, travelling, alive, band, realm, attitude}]`) | `WorldDB` / `Character` / `TieTick` via `GameQuery.outliner(s, pins)` | Open, post-action, pin change, End turn | Empty array hides `PEOPLE` heading; unknown place displays `"unknown"`; dead person displays `"† died"` |
| `home` (`{id, name, region, here, seasons}`) | `CaveAbode` / Travel routing | Open, post-action, End turn | Empty dict omits `Home` row; unreachable displays `"no route"` |
| `seat` (`{id, name, region, here, seasons}`) | Sects / Travel routing | Open, post-action, End turn | Empty dict (no sect) omits `Seat` row; unreachable displays `"no route"` |
| `event` (`{title}`) & `mercy` (`{title}`) | Event Engine / Combat Mercy (`GameSession.pending_blocker()`) | Open, post-action, End turn | Empty dict hides corresponding row; both empty hides `ONGOING` heading |
| `quests` (`[{id, name, stage_txt, stage_n, stage_cnt, current_kind, place_nm, left, warn}]`) | Quests (`#31`) | Open, post-action, End turn | Empty array hides `QUESTS` heading; missing `stage_txt` synthesizes localized fallback from `stage_n`/`stage_cnt`/`current_kind` |
| `stories` (`[{id, name, stage_label, budget_left}]`) | Story Chains (`#31`) | Open, post-action, End turn | Empty array hides `STORIES` heading; missing `stage_label` falls back to `stage` or `"—"` |
| **`companions`** (`[{pin_id, id, kind, name, stage, loyalty, injured, alive, released, count, evolve_min_count, care_mode, active}]`) | Spirit Beasts (`#19`) via `GameQuery.outliner(s, pins)` | Open, post-action, pin change, End turn | Empty array hides `COMPANIONS` heading; dead/released/disbanded renders `"† died"` / `"released"` / `"disbanded"` until unpinned |

### Pin Persistence & `ADR-0007` (2026-11-29 & 2026-12-14 Amendments) / `ADR-0011` Contract

1. **Colony ID Namespacing (`spirit-beasts.md:657`):** Pinned Spirit Insect colonies are stored in `outliner_pins` with
   the explicit prefix **`"colony:" + colony_id`** (whereas people and beasts store raw `WorldDB` IDs), guaranteeing zero
   ID collisions across `WorldDB` tables.
2. **Live Crash-Resilient Store:** Active pins persist during play in **`user://outliner_pins.cfg`**, keyed by world
   seed + player id (`MapScreen._is_test_run()` keeps them strictly in memory on `--demo`, `--shot-and-quit`, and
   `--windowed-run` test runs).
3. **Pre-Job `"frontend"` Save Snapshot (`ADR-0006` D6, `ADR-0007`, `ADR-0011` D6.4):** Before launching the off-thread
   `BackgroundCall` save job, `MapScreen` / `MapSaveCoordinator` snapshots a **deep copy on the main thread** of the 8-key `"frontend"` block
   (4 mortal + 4 observer keys; `ADR-0007` 2026-12-14 amendment; mortal `outliner_pins` cap stays `12` — mortal keys `outliner_pins`, `focus_baselines`, `once_per_bottleneck`, `once_per_lifespan` plus observer keys `observer_last_run_speed`, `observer_auto_pause`, `observer_drawer_open`, `map_traveler_filter`). The worker attaches `out["frontend"]`
   and runs `JSON.stringify(data, "", false, true)` + `SaveStore.write()` off-thread (`<= 16.7 ms` main-thread budget).
4. **Per-Field Typed Load Guards (`ADR-0007`):** On load completion, `_on_load_done` validates `block is Dictionary` and
   `block.get("outliner_pins") is Array` independently (filtering to strings, deduplicating, and capping at
   `outliner_pins_max = 12`). A missing, older-save, or mistyped `"frontend"` / `outliner_pins` (e.g., integer `123`)
   leaves live pins untouched cleanly with zero exception and zero `_menu.set_busy(false)` deadlock.

---

## Events Fired

- `person_requested(id: String)` — opens `CharacterWindow` on person's `Interact` tab
- `place_requested(id: String)` — centres map & opens `PlacePanel`
- `abode_requested` — centres map & opens `AbodeScreen`
- `event_requested` — opens waiting Z7 Event Card or Mercy decision
- `quest_requested(id: String)` — opens `QuestsWindow` focused on quest `id`
- `story_requested(id: String)` — opens `QuestsWindow` Stories tab focused on story `id`
- **`companion_requested(id: String)`** — opens `BeastsWindow` focused on beast `id` or colony `id`
- `unpin_requested(pin_id: String)` — removes person `id`, beast `id`, or `"colony:" + colony_id` from `outliner_pins`
- `toggled(open: bool)` — emitted when Header toggle flips; `MapScreen` persists `outliner_open`

---

## Transitions & Animations

- **Collapse / Expand:** **`0 ms` instant** toggle (compliant with Reduced Motion by default; zero animation hitch).
- **Full-Limit Toast (`"Outliner full (12 pins max)"`):** stays visible for `toast_seconds` (**`3,000 ms`** default,
  player-adjustable `2–6 s`, instant appear/dismiss under Reduced Motion).

---

## Input Method Completeness Checklist

Touch is not targeted (PC). Every checked item reflects the binding target specification in the Interaction Map above
(see the implementation-debt note in Interaction Map for current `outliner_panel.gd` gaps to close in M0/M1 stories).

**Keyboard**
- [x] `F6` reaches Z2; `Tab`/`Shift+Tab` and `Up`/`Down` traverse all sections in strict layout order
- [x] `Enter` activates Header or opens row target; `×` and `Delete` (on any focused control of a pinnable row) unpin
- [x] Deterministic focus recovery after unpin (next sibling → previous row → Header toggle)
- [x] `Q`/`F2` opens `TooltipLayer` on every row; `Esc` peels tooltip or exits Z2 focus zone
- [x] Visible `>= 3:1` focus ring on every focusable control

**Mouse**
- [x] Every Header, row, and `×` button clickable with hover highlights and `>= 32 × 32 px` hit targets
- [x] Hover opens lockable `TooltipLayer` tooltips (including Home/Seat Place rows); zero hover-only required info

**Gamepad (Partial)**
- [x] `D-Pad` navigates inside Z2; `A` opens/toggles; `B` closes tooltip / leaves zone
- [x] **`X` unpins** focused person or companion row (`hud.md` Partial gamepad contract)
- [x] **`Y` opens tooltip** (`hud.md:327`)
- [x] No analog precision required

---

## Accessibility

Tier: **Standard**, plus reduced motion and screen-reader support (`design/accessibility-requirements.md`).

- **Typography (`16 px` HUD Floor):** Every label and button on the Outliner enforces the **`16 px` HUD text floor**
  (`accessibility-requirements.md:89`) at `UiScale >= 100%` (wrapping cleanly inside `144 px`; current `outliner_panel.gd`
  `10–12 px` font overrides are logged implementation debt to raise to `16 px`). Tooltip detail uses `>= 14 px`.
- **Verified Wood-Plate Contrast Ratios (`design/art/art-bible.md` §4, `:196–209`):**
  - Body text **Bone `#E8D9B5`** on Rosewood `#2A1A12`–`#40291B`: **`12.0:1 / 9.7:1`** (`>= 4.5:1` WCAG AA).
  - Section headings **Brass `#C9A25A`** on Rosewood `#2A1A12`–`#40291B`: **`7.0:1 / 5.7:1`** (`>= 4.5:1` WCAG AA).
  - Alert / tight-deadline / dead text **Light Cinnabar `#E88A78`** on Rosewood `#2A1A12`–`#40291B`: **`6.7:1 / 5.4:1`**
    (`>= 4.5:1` WCAG AA). **Dark cinnabar `#84191B` on wood (`1.9:1`) is strictly banned.**
  - Focus ring and `×` control borders: **`>= 3.0:1`** WCAG SC 1.4.11.
- **Never colour alone:** attitude bands print words (`hostile..close`) alongside colour; tight-deadline quests pair `⚠` +
  localized `"tight deadline"` text; dead/released/disbanded entries print `"† died"` / `"released"` / `"disbanded"`;
  event/mercy rows print `"! Event waiting"` / `"! Mercy"`; stories print `"✦"`.
- **Godot 4.7.1 AccessKit & Live Regions (`ADR-0005`, `ADR-0010`):**
  - Accessible names: Header reads `"Outliner, expanded"` / `"Outliner, collapsed"`; People read `"Trần Vân, at Thanh Vân, warm"`;
    Places read `"Home: Tùng Hạ Thị, here"`; Companions read `"Thanh Loan, Stage 2, loyalty 85"` or `"Hỏa Tàm, 18 of 25, breed"`;
    `×` buttons read `"Unpin <name>"`.
  - Live regions set `Control.accessibility_live` strictly via **`AccessibilityServer.AccessibilityLiveMode`**:
    **`AccessibilityServer.LIVE_POLITE`** on the `"Outliner full (12 pins max)"` toast and **`AccessibilityServer.LIVE_OFF`**
    on routine outliner refreshes (deaths and alerts reach the player via HUD Z1a / Season Summary — **never** removed
    `DisplayServer.AccessibilityLiveMode`).
  - OS accessibility queries compare strictly against `== 1` (`DisplayServer.accessibility_*() == 1`).

---

## Localization Considerations

- **100% Dependency-Injected `Loc` / `LocaleFormat` (`ADR-0010`):** Every visible string, heading, distance pill, quest
  countdown (`loc.tn()`), toast, and accessible name resolves through dependency-injected **`loc.t()`**, **`loc.tn()`**,
  **`loc.resolve_data()`**, and **`loc.fmt.*`** (`LocaleFormat`; zero bare `tr()`, zero static `Loc.t()`, and zero
  hardcoded Vietnamese strings such as `"mùa"` / `"gấp hạn"` currently in `outliner_panel.gd:323–353`).
- **Vietnamese Double-Diacritic Line-Height Invariant (`ADR-0010`):** All Outliner headings and wrapped rows maintain
  **`1.35 <= effective_line_height / px <= 1.55`** (`rendered_glyph_bbox_h <= effective_line_height`).
- **`+40%` Expansion Budget (`144 px` column at `16 px`, `en_PSEUDO` & `vi`):**

| Element | Layout Rule | Max length (`144 px` column at `16 px`) | Priority |
|---|---|---|---|
| Header toggle (`"Outliner ▾"`) | Single line with chevron | `<= 16` chars | **HIGH** |
| Section headings (`ONGOING`, `QUESTS`, `STORIES`, `PEOPLE`, `PLACES`, `COMPANIONS`) | Single line uppercase | `<= 16` chars | **HIGH** |
| Person / Companion / Quest / Story row names | Wrap up to 2 lines (never truncate, `0` horizontal scroll); `×` pinned right on pinnable rows | 2 lines × 14 chars | **HIGH** |
| Place row + right-aligned distance pill (`"here"`, `"N.N seasons"`, `"no route"`) | Place name wraps left if needed; distance pill stays right-aligned on same row | Name `<= 18` chars; distance `<= 12` chars | **HIGH** |
| Empty state (`"Nothing pinned yet"`) | Wraps up to 2 lines | `<= 28` chars | Medium |
| Full-limit toast (`"Outliner full (12 pins max)"`) | Rendered in HUD toast banner (not constrained to `144 px`) | `<= 42` chars | Medium |

---

## Acceptance Criteria

- [ ] `[GdUnit]` A pinned person's row updates location when they move and displays `"† died"` (`#E88A78` + word) when dead until unpinned.
- [ ] `[GdUnit]` With no Ongoing items, Quests, Stories, pinned People, or pinned Companions, the empty line displays **`"Nothing pinned yet"`** (with how-to-pin tooltip) beneath automatic `Home`/`Seat` rows.
- [ ] `[GdUnit]` **`Ongoing` (Event & Mercy), `Quests`, & `Stories`:** Waiting events and Mercy decisions render under `ONGOING` emitting `event_requested`; active quests render under `QUESTS` (`⚠` + `#E88A78` on tight deadline, emitting `quest_requested(id)`); active stories render under `STORIES` (`✦ <name>`, emitting `story_requested(id)`).
- [ ] `[GdUnit]` **`COMPANIONS` & `"colony:"` Namespacing (`spirit-beasts.md:657`):** Pinning a Spirit/Natal Beast or Spirit Insect Colony populates `COMPANIONS`, stores colonies as `"colony:" + colony_id` in `outliner_pins` (zero ID collision with `WorldDB` records), emits `companion_requested(id)` on activate, displays `"† died"` / `"released"` / `"disbanded"` if lost, and shares `outliner_pins_max = 12` with `PEOPLE` (refusing the 13th pin with toast **`"Outliner full (12 pins max)"`**).
- [ ] `[GdUnit]` **Persistence & `ADR-0007` (2026-11-29 & 2026-12-14 Amendments):** Live pins persist per world + player in `user://outliner_pins.cfg` (in-memory during `MapScreen._is_test_run()`). Saving snapshots a deep copy of the 8-key `"frontend"` block (4 mortal + 4 observer keys; `ADR-0007` 2026-12-14 amendment; mortal `outliner_pins` cap stays `12`) on the main thread **before** launching `BackgroundCall` and writes off-thread. Loading restores saved pins; an older save without `"frontend"` or a malformed payload (`"frontend": "bad"` or `"outliner_pins": 123`) leaves live pins untouched with zero crash and zero `_menu.set_busy(false)` deadlock.
- [ ] `[GdUnit]` Collapsing hides rows at `0 ms`, emits `toggled(false)`, and stores `outliner_open`; compact `1280 × 720` collapses automatically only when `outliner_open` was never explicitly set.
- [ ] `[GdUnit]` **Input & Focus Recovery:** `×`, `Delete` (on any focused control of a pinnable row), and Gamepad `X` unpin cleanly and move focus deterministically to the next sibling row, else previous row, else Header toggle; `Q`/`F2`/Gamepad `Y`/hover open `TooltipLayer` tooltips on every row (including Home/Seat Place rows; zero `Control.tooltip_text`; host-owned `TooltipLayer.busy: Callable` never overwritten with a `bool`).
- [ ] `[GdUnit]` **Performance:** `GameQuery.outliner(s, pins)` + UI rebuild for `12` pins (People + Companions) + `Ongoing` + `Quests` + `Stories` + `Places` completes in **`<= 16.7 ms` (target `<= 5 ms`)** on the main thread with zero frame hitch and zero `GameSession` reads during `BackgroundCall` (`ADR-0006`).
- [ ] `[Screenshot]` `1920 × 1080` (`75%–150%` `UiScale`) with populated sections (including `COMPANIONS` and single-row Place + right-aligned distance) and `1280 × 720` (collapsed): zero clipping, **`16 px` HUD text floor** enforced, verified Art Bible §4 wood-plate contrast (`#E8D9B5` `>= 9.7:1`, `#C9A25A` `>= 5.7:1`, `#E88A78` `>= 5.4:1`, zero `#84191B` on wood, focus ring `>= 3:1`).
- [ ] `[Screenshot + GdUnit]` **Localization & AccessKit (`ADR-0010`):** 100% strings routed through dependency-injected `loc.t()`/`loc.tn()`/`loc.fmt` (zero bare `tr()`, zero hardcoded `"mùa"`/`"gấp hạn"`); `en_PSEUDO` (`+40%`) wraps cleanly with `1.35 <= effective_line_height / px <= 1.55` and zero clipping; `Control.accessibility_live` uses `AccessibilityServer.LIVE_POLITE` (toast) and `AccessibilityServer.LIVE_OFF` (refreshes) — never `DisplayServer.AccessibilityLiveMode`.

---

## Open Questions

- *(Closed 2026-11-24, amended 2026-11-29 `ADR-0007`)* Pins persist live in `user://outliner_pins.cfg` and save via pre-job main-thread snapshot into the save's `"frontend"` block with per-field typed load guards; shared pin cap is `12` (`People + Companions`).
1. ~~Places and quests pins: quests wait for `#31`.~~ **Updated 2026-11-30:** `QUESTS` and `STORIES` are built and documented above (`Ongoing` Mercy included). Only user-pinned **Places** (beyond automatic Home/Seat) remain deferred until `PlacePanel` exposes a `[Pin]` button.
2. Should automatic `Home` and `Seat` rows count as content to hide `"Nothing pinned yet"`? Decision stands (`No` — automatic rows stay visible while `"Nothing pinned yet"` explains what pinning is for; user may overrule).
3. *(Target decided 2026-11-30; code debt in `outliner_panel.gd`)* `Delete` works on any focused control of a pinnable row (name button or `×`).
4. *(Target decided 2026-11-30; code debt in `outliner_panel.gd`)* Focus recovers deterministically after unpin (next sibling → previous row → Header toggle).
5. *(Target decided 2026-11-30; code debt in `outliner_panel.gd`)* Gamepad `X` unpins and `Y` opens tooltip per `hud.md` Partial gamepad support.
6. ~~Standard-tier wood-plate contrast ratios and rebuild timing criterion missing.~~ **Closed 2026-11-30:** Art Bible §4 wood-plate contrast ratios (`12.0:1`/`9.7:1` Bone, `7.0:1`/`5.7:1` Brass, `6.7:1`/`5.4:1` Light Cinnabar, `#84191B` banned) and the `<= 16.7 ms` (target `<= 5 ms`) worst-case rebuild AC are now specified.
7. **Pattern library sync:** `Toast` added to Patterns Used; Outliner variant delta remains flagged for `design/ux/interaction-patterns.md:443–452`.
