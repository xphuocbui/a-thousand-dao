# UX Spec: Province Panel

> **Status**: **In Review (Great Projects #49 amendment added 2026-12-02; Trade Goods & World Economy sync 2026-12-04; pending independent `/ux-review`)** *(base Province Panel approved 2026-11-30, independent Round 2 `/ux-review`: 0 blockers; synced to M0/M1/M2 decisions)*
> **Author**: Claude (`ux-designer` role); amended 2026-12-02 for System `#49` Great Projects; updated 2026-12-04 for `trade-goods.md` (`#45`) named trade-good icons, Economy breakdown, `EconomyWindow` deep-linking & Goods Map Mode
> **Last Updated**: 2026-12-04
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial (`design/ux/hud.md` Platform Adaptation), touch None
> **Accessibility Tier**: Standard + Reduced Motion + AccessKit menu/panel screen-reader support (`design/accessibility-requirements.md`)
> **Template**: UX Spec (Phase 3A)
> **Related ADRs**: `ADR-0005`, `ADR-0006`, `ADR-0008`, `ADR-0010`, `ADR-0011`, `ADR-0012`, `ADR-0013`, `ADR-0014`
> **GDDs read**: `design/gdd/provinces.md` (Rules 1–14, 2a, 3a, Formulas F1–F6, States, `AC-PV-04..29`), `design/gdd/great-projects.md` (`#49`, Rules 1–15, States & Transitions, F1–F6, UI Requirements, Visual/Audio Requirements, `AC-GP-01..28`, `AC-GP-24`/`25`), `design/ux/hud.md` (Z4 map modes, Z6 panels, focus return, `EscRouter`), `design/gdd/regional-economy-trade.md` (local price, market access, `MoneyLedger` Formula H conservation)
> **Built**: `src/ui/windows/province_window.gd` (`ProvinceWindow`), static data `assets/data/world_provinces.json`, `assets/data/provinces.json`; Great Projects data contract `assets/data/great_projects.json` (`schema_version: 1`) & `assets/map/places/stages/manifest.json`
> **Patterns used** (`design/ux/interaction-patterns.md`): `Side panel with history` (`ui_windows.json` `widths.provinces = 0.33`), `Window sizes` (`0.33`), `Sticky header and pinned action bar`, `Hero painting`, `Icon tile`, `Section jumps`, `Wood ground and parchment inset`, `Link styles`, `Nested lockable tooltip`, `Breakdown`, `Confirm in place`, `Look-only lock`, `Reply strip`, `Refusal note`, `Map modes`, `Progress bar`, `State pill`, `Inline chooser`, `Input field`, `Toggle`, `Inline warning banner`, `Button (Primary / Secondary / Destructive / Link)`. *(Zero new patterns invented — Great Projects' inline Pledge Stepper and Commission picker compose existing `Inline chooser`, `Input field`, `Progress bar`, `State pill`, and `Confirm in place` patterns.)*

---

## Purpose & Player Need

The province is the economy's smallest unit (`705` fixed provinces across the continent: `468` settlement provinces and `237` wilderness provinces). The player arrives wanting to inspect a province's **identity and holder**, **size, development, and land qi**, **production, market access, and local prices**, **standing works, Great Projects (*Đại Công Trình*), and modifiers** — and to take direct civic or patronage action: **fund an ordinary sect building or repair** (`provinces.md` Rules 9 & 14), **inspect and co-fund a Great Project's Shared Construction Pool (*quỹ công trình*)** during `Funding` or `Repairing`, **track Patron (*Thí Chủ / Công Đức Chủ*) status**, **commission / refine / repair a monument** when holding authority, or **check and toggle Standing+Openness outsider access for an active Signature Landmark Perk** (`great-projects.md` Rules 2–12).

### Design Lineage (EU4 & EU5)

| From | Pattern | Adapted Here |
|---|---|---|
| EU4 province view | Header with holder, then development as headline number | Carved rosewood-and-brass Province Title Header Strip (`name_han · gloss`, seat kind, region, holder) positioned cleanly **above** the `100%` unobstructed framed province landscape painting; Development tile in stat strip |
| EU4 | One signature trade good as icon + name | Main good (`provinces.md` F1) in stat strip; secondary goods in Economy |
| EU4 | Building slots (filled and empty) | **EU4 Side-by-Side Slide-Out Works Wing** (toggled via an **exterior right-edge antique-brass drawer pull-tab** `WorksWingToggle` `▶` / `◀` protruding outside `WindowHost`'s outer carved rosewood border so zero horizontal space is stolen from main content, or via the `Works` header jump): 4-column illustrated slot grid (`128×128` painted icons for all 21 building kinds, grouped `×N` multiplier badge, `Lv N` badge, status borders + non-colour glyphs, open `+` slots opening an inline Visual Build Picker, locked future slots with themed `status_lock.png`, and inline selected-building action strip with Cancel-first `Confirm in place`) + bottom 2×3 **Province Values** strip |
| EU4 | Monument / Great Project card separate from buildings | Dedicated **3-Band Illustrated Great Project Banner** positioned cleanly at the top of the **Works Wing** (Top carved rosewood header bar ABOVE art with EN + Hán-Việt title, `< 1/N >` cycling, Place link, `Upkept`/`Permanent` pill & `Patron` seal; Middle `100%` unobstructed `~136–144 px` tall stage-reactive panoramic artwork `res://assets/illustrations/great_projects/<kind>_s<display_stage>.png` with `<kind>.png` fallback and ZERO overlaid text/boxes/medallions/buttons; Bottom carved control bar DIRECTLY BELOW art with circular tier medallions `1..N_k` + golden `+{R}` seal on the left and compact action buttons `[Pledge]` / `[Start Work]` / `[◈]` on the right, wrapping cleanly on narrow widths, followed by the concise status/progress strip & expandable Pledge Stepper / Commission picker) |
| EU4 | Modifiers with explicit sources | Modifiers section: province state badges + one card per modifier with source and remaining duration (Rule 12, Pillar 2) |
| EU5 location panel | Fast jump navigation between overview, places, economy, works, modifiers | Sticky `Section jumps` bar (`Overview`, `Places`, `Economy`, `Works`, `Modifiers`) over one continuous scrolling wood-ground body |
| EU5 | Population / capacity as the first number | Population / capacity (displayed in mortals, `1 unit = 1,000` mortals) first in the 4-tile stat strip (F3) |
| EU5 | Market access as named ratio with parts | Access `%` in stat strip; Economy details infrastructure vs usage, `infra_old` old roads & porters line (F6), and local price |

*Deliberately omitted*: estates/pop strata (mortals are one aggregate number; cultivators are individual records) and direct mana development buttons (only buildings and population growth raise Development).

---

## Player Context on Arrival

- **Zooming past `province_full_fit` and clicking open land**: Scouting a province's terrain, local lord, places, and resources while exploring the continent.
- **Toggling Development or Goods map modes (Z4)**: Clicking a highlighted low-access or high-specialty province to read exact infrastructure vs usage, production from wilds, and local price gaps for trade arbitrage (`AC-PV-27`).
- **Managing sect territory / missions**: Checking standing works, over-cap slots, ruined/unpaid buildings, or funding a building/repair for the player's sect.
- **Inspecting or co-funding a Great Project (far-map emblem / near-map miniature)**: Clicking a completed far-map inked landmark emblem or a rising near-map staged miniature (e.g., *Tử Điện Thành*'s Stage `4/5` *Tụ Linh Đại Trận* or *Đào Thanh Thành*'s Stage `3/4` *Thiên Thê*) to inspect stage levers, Signature Landmark Perks, seasonal upkeep health, or Shared Construction Pool progress, and pledging spirit stones (*linh thạch*) to speed completion or latch lifetime Patron privileges.
- **Following a `great_project_*` Chronicle news link**: Clicking a Chronicle entry (`great_project_founded`, `great_project_stage`, `great_project_completed`, `great_project_refined`, `great_project_setback`, `great_project_repaired`, `great_project_decayed`), Season Summary line, news banner, or Z1a alert inspects `holder_kind`: for all sect-held and unheld landmarks (`holder_kind != "player"`), it glides the map camera to `place_id` (`region_zoom_px`) and opens `ProvinceWindow` scrolled to `P3 Works` focusing `focus_place_id` (to see the completed wonder, check war/tide damage, or co-fund a repair); when `holder_kind == "player"` (Phase-2 own-ground monument), it opens `AbodeScreen` scrolled to `Monument` (`jump_to("monument")`).
- **Checking outsider access before crafting, studying, trading, or breaking through**: Reviewing a completed monument's Standing + Openness access status in `P3 Places` (or `PlacePanel`) and toggling a per-season outsider pass (`tu_linh_dai_tran`, `linh_dien`, `thuong_hoi_quan`, `tang_kinh_cac`) or inspecting per-use fees (`dan_lo`, `tinh_that`) before committing a season.
- **Reacting to seasonal shocks or chronicle news**: Inspecting a `Struck` or `War-touched` province after a blight, raid, or beast tide to read exact modifier penalties, remaining seasons, and any monument setbacks.

---

## Navigation Position

```text
Map Screen (HUD Z1–Z5 + Painted Continent Map — live right side stays clickable)
  └── WindowHost (HUD Z6 Side Panel with History — dynamic desired_width_px: ~392–408 px closed; ~746–780 px with Works Wing open)
        ├── ProvinceWindow (kind: "provinces", subject: province_id)
        │     ├── Left Column (100% of closed inner width): Hero Banner · 4 Stat Tiles · Section Jumps · Overview / Places / Economy / Modifiers
        │     │     ├── Known Place Link (Places) ──► PlacePanel (Z6, pushes 1 history step)
        │     │     └── Active Signature Perk Banner (Places) ──► Season Pass Toggle ──► Confirm in place (if fee > 0) ──► action_requested("toggle_great_project_access", ...)
        │     ├── Exterior Right-Edge Pull-Tab (`WorksWingToggle`, `▶` / `◀`, mounted in unclipped exterior overlay outside `WindowHost`'s outer right border — moves to the expanded right edge when open; hides when closed, switched, or `< 900 px`) ──► toggles Works Wing & emits `preferred_width_changed`
        │     └── Right Wing (~332–348 px min — EU4 Buildings & Great Projects Wing; stacks inside body on viewports < 900 px)
        │           ├── Section A (Top): Great Projects Illustrated Banner (omitted at 0 px if 0 eligible; `< 1/N >` cycle if > 1)
        │           │     ├── Stage-reactive panoramic art + circular stage medallions (`1..N_k`, `+{R}`) + right-edge vertical action stack
        │           │     ├── [Open Abode Monument ›] (when holder_kind == "player"; read-only) ──► AbodeScreen (FullScreenHost, jump_to("monument"))
        │           │     ├── [Pledge] (holder_kind != "player") ──► Inline Pledge Stepper ──► Confirm in place (Cancel-first) ──► action_requested("pledge_great_project", [place_id, amount])
        │           │     └── [Commission / Start Stage / Refine / Repair] (holder_kind != "player") ──► Inline Kind Picker (if Unbuilt) ──► Confirm in place ──► action_requested("start_great_project_work", [place_id, work_mode, kind])
        │           ├── Section B (Middle): 4-Column Illustrated Buildings Slot Grid (`res://assets/icons/buildings/<kind>.png`)
        │           │     ├── Built tile click ──► Inline Selected Building Action Strip (`[Fund]` / `[Upgrade]` / `[Repair]` / `[Open Talisman Workshop]`)
        │           │     ├── Open `+` slot click ──► Inline Visual Build Picker ──► Confirm in place (Cancel-first) ──► action_requested("fund_building", ...)
        │           │     └── Locked future slots (themed `status_lock.png`, Dev threshold label)
        │           └── Section C (Bottom): 2×3 Compact Province Values Stat Grid (Slots, Upkeep, Infrastructure / Market Access, Spirit-Qi, Development)
        └── TooltipLayer (ADR-0005 — above Z6, Z7, and FullScreenHost; max depth 5; Wiki fallback)
```

A Z6 side panel hosted by `WindowHost` (`src/ui/windows/window_host.gd`). When the EU4 Works Wing is closed, `ProvinceWindow` occupies **`~392–408 px`** (`desired_width_px`) with `ProvinceMainColumn` filling 100% of the inner width and the exterior right-edge pull-tab (`WorksWingToggle`) protruding outside the outer carved rosewood border; when the wing slides open, `WindowHost` dynamically expands via `preferred_width_changed` to **`746 px`** at `1280×720` (leaving `~518 px` of live clickable map) and **`780 px`** at `1920×1080`, moving the pull-tab to the expanded outer right edge. On viewports narrower than `900 px`, the Works Wing stacks cleanly inside the single-column scrolling body (hiding the exterior pull-tab) so zero horizontal overflow occurs even under `en_PSEUDO` `+40%`. Opening a known place link inside **Places** or on a **Great Project Banner** replaces the Z6 panel with `PlacePanel` as a standard `WindowHost` history step (`history_max = 20`), maintaining the strict 2-level nesting cap.

**`EscRouter` Precedence (when `ProvinceWindow` holds focus)**:
1. If `InputGuards.is_text_input_active()` is `true` inside the inline Pledge Stepper's numeric `SpinBox`: cancel active IME composition or blur the `SpinBox` (without collapsing the stepper or closing the wing).
2. If `TooltipLayer` has an open tooltip chain: close top tooltip level (one level per press, returning focus to parent word or source control).
3. If an inline **`Confirm in place`** prompt is armed (on `[Fund]`, Pledge `[Confirm Pledge]`, Commission/Start Work, or paid Season Pass toggle): disarm it without spending stones, returning focus to its parent trigger button/toggle.
4. If an inline **`Inline chooser`** drawer or building selection is expanded (the inline **`[Pledge]` Stepper**, **Commission Stage-1 Kind Picker**, **Visual Build Picker**, or **Selected Building Action Strip**): collapse the drawer cleanly without closing the Works Wing, returning focus to its trigger.
5. If the **EU4 Works Wing** is open: close the Works Wing (`set_works_wing_open(false)`), shrinking `WindowHost` back to the left column and returning focus to the hinged brass toggle tab.
6. Otherwise: close `ProvinceWindow` and return focus to the opener / map (`hud.md:850–853`).

---

## Entry & Exit Points

### Entry Table

| Trigger | Source Screen / State | Transition | Data Passed In | Initial Focus |
|---|---|---|---|---|
| Left click on open land (no place / bubble under cursor) | Map Screen (at or past province zoom; resolved via `assets/map/continent_11_province_ids.bin`) | Z6 open (`120 ms` fade + `2 px` settle / `motion_fast <= 150 ms`; `0 ms` Reduced Motion) | `province_id` | First focusable control (`P1` / `P2` first stat tile) |
| Press `V` (keyboard) or `Y` (gamepad) with map focused **on open land** (no focused person, bubble, place, or far-map Great Project emblem) | Map Screen (pans first with arrows / left stick; `V` on a focused person keeps person-verbs per `hud.md:856`, and Gamepad `Y` on any focused person, bubble, place, or far-map Great Project emblem opens its `TooltipLayer` card per `hud.md:888`) | Z6 open (`motion_fast`; `0 ms` RM) | `province_id` at map centre | First focusable control |
| Click a **far-map inked landmark emblem** or **near-map staged monument** inspect link | Map Screen (far campaign map or near relief map; or `"View in Province Works"` link from `PlacePanel`) | Z6 open (`motion_fast`; `0 ms` RM) + smooth `P3` scroll to `Works` | `(province_id, section: "works", focus_place_id)` | Target Great Project card heading in `P3 Works` |
| Click a **`great_project_*` Chronicle news link, Season Summary line, news banner, or Z1a alert** (`holder_kind != "player"`) | Chronicle / News Feed / Season Summary / Z1a alert (`great_project_founded`, `_stage`, `_completed`, `_refined`, `_setback`, `_repaired`, `_decayed`; **note:** when `holder_kind == "player"`, routes to `AbodeScreen` scrolled to `Monument` via `jump_to("monument")` instead) | Glides map camera to `place_id` at `region_zoom_px` (`motion_fast`; `0 ms` RM) + Z6 open scrolled directly to `P3 Works` | `(province_id, section: "works", focus_place_id)` | Target Great Project card heading in `P3 Works` |
| `WindowHost` History (`Alt+←/→`, Mouse 4/5, `<` `>`) | Previous / Next Z6 panel (`PlacePanel`, etc.) | Instant / `motion_fast` in-place swap | Stored `(kind: "provinces", subject: province_id, section)` | Restores recorded section & scroll |

Opening `ProvinceWindow` closes any other open Z6 panel (one Z6 panel at a time).

### Exit Table

| Exit Action | Destination | Transition | Data Returned / Committed | Notes |
|---|---|---|---|---|
| `[×]`, final `Esc`, or Gamepad `B` | Map Screen | Z6 close (`80 ms`; `0 ms` Reduced Motion) | None (any open inline stepper collapsed & any armed `Confirm in place` disarmed) | Focus returns to opener / map (`hud.md:850–853`); `TooltipLayer.close_all()` |
| `<` / `>`, `Alt+←/→`, Mouse 4/5 | Previous / Next Z6 panel | In-place swap | Saves current section & scroll in history | `history_max = 20` |
| Click / `Enter` on a known place link (`P3 Places` or Great Project card) | `PlacePanel` (`kind: "place", subject: place_id`) | Z6 swap (pushes 1 history step) | None | Back arrow returns to this province |
| Click / `Enter` on **`[Open Abode Monument ›]`** (Great Project card when `holder_kind == "player"`) | `AbodeScreen` (`FullScreenHost`, scrolled to `Monument` via `jump_to("monument")`) | Opens `FullScreenHost` (`0 ms` slide) | None (`open_abode_monument_requested()`) | Single authoritative mutator for Phase-2 own-ground monuments; enforces `Away` lock & Grade-Drop Parity |
| Confirm armed **Great Project Pledge / Start Work / Season Pass Toggle** | Remains in `ProvinceWindow` (refreshed after job) | Off-thread `BackgroundCall` → `P4 Reply strip` update | Commits `pledge_great_project`, `start_great_project_work`, or `toggle_great_project_access` | Pledge burn (`burn_great_project`) is irreversible; yields to Z7/Succession if blocker fires |
| Confirm armed `Fund` (`P3 Works` ordinary buildings) | Remains in `ProvinceWindow` (refreshed after job) | Off-thread `BackgroundCall` → `P4 Reply strip` update | Commits `fund_building` (takes effect next season per `ADR-0008` D4) | Irreversible once confirmed; yields to Z7/Succession if blocker fires |
| Clicking another open-land province on the live right map | Replaces panel with new `province_id` | Instant swap (pushes 1 history step) | None | Collapses open inline stepper & disarms any open `Confirm in place` |

---

## Layout Specification

### ASCII Wireframe (`1920×1080`, Side-by-Side EU4 Works Wing Open — `796 px` total; `756 px` at `1280×720`)

```text
+------------------------------------------+--+--------------------------------------+
| < >  Tử Điện                                                                   [x] |  P1 Frame (WindowHost)
+------------------------------------------+--+--------------------------------------+
| +--------------------------------------+ |  | BUILDINGS & WORKS                [◂] |  P3 Works Wing (~360 px)
| | 紫電 · Purple Lightning              | |  | ------------------------------------ |  (slides out via hinged
| | City · in Tĩnh Lưu · Lạc Hà Tông     | |  | GREAT PROJECTS (0 px if empty)       |   brass tab or Works tab)
| +--------------------------------------+ |  | Uses dedicated monument slot...      |
| | [ 100% Unobstructed Hero Place       | |  | +----------------------------------+ |  Section A (Top):
| |   Landscape Painting / Placeholder ] | |  | | Great Gathering Array    < 1/2 > | |  3-Band Monument Frame
| +--------------------------------------+ |  | | [Tử Điện Thành ›][Upkept][✓]     | |  1) Header Bar ABOVE art
| [Pop: 14,200/18,000] [Development: 19]   |  | +----------------------------------+ |  2) 100% Unobstructed
| [Access: 92% ✓]      [Main good: Herbs]  |  | |   [ 100% Unobstructed Panoramic  | |     Pure Artwork (~144px)
| [Overview][Places][Economy][Works◂][Mod] |▸/| |     Monument Illustration Art ]  | |     (zero overlays!)
|------------------------------------------|◂ | +----------------------------------+ |  3) Control Bar BELOW art
| +--------------------------------------+ |  | | (1)(2)(3)(4)(5) [+1] [◈][Pledge▾]| |     Medallions + Actions
| | OVERVIEW                             | |  | +----------------------------------+ |
| |  Lore · Biome mix · Tiles/height     | |  | [✓ Intact][◆ Funding Stage 5]        |  Compact Progress Strip
| |  Lore · Biome mix · Tiles/height     | |  | Stage 4/5 ●●●●○ · [████░░] 420k/703k |
| |  Local lord · Land qi summary        | |  | (Expandable Pledge/Commission drawer)|
| +--------------------------------------+ |  | ------------------------------------ |
| | PLACES                               | |  | BUILDINGS  6 / 5 [over cap]          |  Section B (Middle):
| |  [Tử Điện Thành] — City              | |  | +------+ +------+ +------+ +------+  |  4-Column Illustrated
| |   +--------------------------------+ | |  | |×2    | |      | |   1s | |   ✗  |  |  Building Slot Grid
| |   | ★ Qi Spiral Convergence        | | |  | | Road | |MktHl | |Granry| |Forge |  |  (21 painted icons,
| |   | [Outsider Fee: 675 LT]         | | |  | |  Lv3 | |  Lv2 | |  Lv2 | |  Lv1 |  |   empty '+' slots ->
| |   | [Enable Yearly Pass — 675 LT]  | | |  | +------+ +------+ +------+ +------+  |   Visual Build Picker,
| |   +--------------------------------+ | |  | +------+ +------+ +------+ +------+  |   locked future slots
| +--------------------------------------+ |  | |  +   | | [🔒] | | [🔒] | | [🔒] |  |   with status_lock)
| | ECONOMY                              | |  | | Open | |Dev 25| |Dev 30| |Dev 35|  |
| |  Production/season (+ from wilds)    | |  | +------+ +------+ +------+ +------+  |
| |  Market access (Infra vs Usage)      | |  | (Selected Action Strip / Fund Orders)|
| +--------------------------------------+ |  | ------------------------------------ |
| | MODIFIERS                            | |  | PROVINCE VALUES                      |  Section C (Bottom):
| |  State: [Under-connected] [Struck]   | |  | [Slots 6/5] [Upkeep 1,402] [Inf 880] |  2×3 Compact Stat Grid
| |  Blight: Herbs −70% (3 ssns) — Event | |  | [Access 92%] [Qi Mộc 27%]  [Dev 19]  |
| +--------------------------------------+ |  |                                      |
+------------------------------------------+--+--------------------------------------+
| Reply strip (result / error after action + [x])                                    |  P4 Reply Strip
+------------------------------------------------------------------------------------+
```

### Layout Zones

| Zone | Holds | Scrolls |
|---|---|---|
| **P1 Frame** | Back `<`, Forward `>`, Province name (`"Unnamed land"` fallback), Close `[×]` | No |
| **P2 Sticky Header (Left Column)** | Carved rosewood-and-brass **Province Title Header Strip** (`name_han · gloss` and `kind · region · holder`) positioned cleanly **above** the `100%` unobstructed `Hero painting` (`Illustrated.framed`), 4 painted `Icon tile` stat tiles (`2×2` desktop, `4×1` compact), and the 5-button **`Section jumps`** bar (`Overview`, `Places`, `Economy`, `Works ▸/◂`, `Modifiers`) | No |
| **P3 Main Body (Left Column)** | Continuous vertical scroll of 4 parchment insets (`Overview`, `Places`, `Economy`, `Modifiers`) over carved rosewood (`Illustrated.ground`). Inside `P3 Places`, completed intact monuments with an Active Signature Landmark Perk display the **Active Signature Landmark Perk Banner** directly inside their place sub-card | Yes (`SCROLL_MODE_SHOW_NEVER` horizontal) |
| **P3 Works Wing (Right Slide-Out Wing)** | Toggled via the exterior right-edge antique-brass drawer pull-tab (`WorksWingToggle`, `▶`/`◀`, protruding outside `WindowHost`'s outer right border so zero inner width is stolen) or `Works` tab / `scroll_to_works(focus_place_id)`. Independently scrolling column with 3 stacked sections: (A) **Great Projects** 3-band carved frame (Top Header Bar above art -> `100%` unobstructed stage-reactive panoramic painting -> Bottom Control Bar below art with circular stage medallions left & compact action buttons right) + compact progress strip & expandable inline Pledge/Commission drawers (omitted at `0 px` when empty); (B) **Buildings** 4-column illustrated slot grid (`128×128` icons, status borders + non-colour glyphs, open `+` Visual Build Picker, themed `status_lock.png` locked future slots, selected building inline action strip & Fund orders); (C) **Province Values** 2×3 compact stat grid (Slots, Upkeep, Infrastructure, Market Access, Spirit-Qi, Development). Stacks cleanly inside `P3 Main Body` (hiding the exterior pull-tab) on narrow viewports `< 900 px` | Yes (`SCROLL_MODE_SHOW_NEVER` horizontal) |
| **P4 Reply Strip** | Result or error line after a `pledge_great_project`, `start_great_project_work`, `toggle_great_project_access`, or `fund_building` action (up to 3 wrapped lines + `[×]` dismiss). Hidden when empty | No |

### Component Inventory

| Zone | Component | Type | Shows | Interactive |
|---|---|---|---|---|
| **P1** | Back / Forward / Close | Buttons | `WindowHost` history (`history_max = 20`) & close | Click, `Enter`, `Alt+←/→`, Mouse 4/5, `Esc` |
| **P2** | Hero Banner | Carved Title Header Strip + `100%` Unobstructed `Hero painting` (`Illustrated.framed`) | Carved dark rosewood/brass Province Title Header Strip (`name_han · gloss` and `<seat kind / Wilderness> · in <region> · held by <holder>`) mounted cleanly **above** the first available place catalogue painting in `art_order` so `100%` of the landscape art is unobstructed (zero overlaid text or plaques). **When no place painting exists, renders `PlaceholderArt`** (magenta-and-ink stripes + `"PLACEHOLDER · No painting yet"` tooltip, keeping fixed banner height — never silently hidden and never a map-crop stand-in) | Decorative image (skipped by screen reader); placeholder shows tooltip |
| **P2** | 4 Stat Tiles | `Icon tile` (focus stops) | (1) **Population** (`Stat_population`): `"3,400 / 4,100"` mortals (`1 unit = 1,000`, locale-formatted via `loc.fmt`; `"—"` for wilderness); (2) **Development** (`Stat_development`): integer display index (`built levels + population units`); (3) **Access** (`Stat_access`): `"50%"` with non-color strain glyph (`⚠` when `< strained_access` `0.70`, `✓` when `>= 0.80`; `"—"` for wilderness); (4) **Main good** (`Stat_main_good`): resolves named `main_good_item` (strictly within the province's `main_good` class via `_top_good_id`, deterministic id-asc tie-break) + `main_good_icon` (`res://assets/icons/trade_goods/<id>.png` via `trade_good_icon_texture()`, falling back to `class_<main_good>.png`), displaying `main_good_item_name` (or class name / `"no goods to speak of"` when none) | Hover / `Q` / `F2` / Gamepad `Y` opens structured tooltip (`_main_good_tooltip` on `Stat_main_good`: class line, rarity & element, `✦ Regional specialty`, seasonal output in `LocaleFormat` + `LT` and `≈ units`; `Breakdown.to_dict().steps` for F3 Pop capacity, Dev sum, F6 Access) via `loc.fmt` |
| **P2** | Section Jump Bar | 5 toggle buttons (`Section jumps`) | `Overview`, `Places`, `Economy`, `Works`, `Modifiers`; active section pressed with `2 px` antique-brass border & accessible name `"Jump to <Section>, selected"` | Click, `Enter`, `LT` / `RT` (gamepad); scrolls `P3` directly to target heading |
| **P3 Overview** | Lore, Land, Lord & Land Qi | Parchment inset | Province lore; biome mix (`%`); tile count & elevation range (`elev_mean–elev_max m`); river/coast line; **Rule 2a Local Lord** (names holding great sect AND any vassal minor sect seated inside, e.g., `"Local lord: Phần Vũ Đường (vassal under Phượng Minh Cung)"`); **Rule 3a Land Qi summary** (five-element `%` shares + strongest variant tile tags if present, used at Fated births) | Heading is focus stop; Land Qi & Lord carry tooltips |
| **P3 Places** | Place cards & **Active Signature Landmark Perk Banner** | Parchment sub-cards + `State pill` + `Toggle` + `Confirm in place` | Every place in the province: name (`name_han`), kind, `NEW` / `proposed sect` badge, gloss/look/lore. Known places render as underlined `LinkButton`s (`Link styles`); unknown wild places render as plain text (or `"No named places recorded in this province."` when `0`). **When a place hosts a completed (`stage == N_k`), `standing_state == "intact"` Great Project with an Active Signature Landmark Perk** (`tu_linh_dai_tran`, `linh_dien`, `thuong_hoi_quan`, `tang_kinh_cac`, `dan_lo`, `tinh_that`), renders the **Active Signature Landmark Perk Banner** (detailed below; identical banner component mounts in `PlacePanel`'s place-detail header and surfaces inline inside Craft / Breakthrough / Study / Trade previews) | Click / `Enter` on known place link emits `open_requested("place", place_id, "")`; opt-in Season Pass toggle arms `Confirm in place` when `fee > 0` before emitting `toggle_great_project_access` |
| **P3 Economy** | Settlement Production, Named Trade Goods, Secondary Chips & World Economy Link | Parchment sub-cards + `HFlowContainer` chips + compact brass header link | **Header (`EconomyHeaderRow`):** section heading beside compact brass **`OpenWorldEconomyBtn`** (`"World Economy ›"`, `>= 32 px` height, emitting `open_requested("economy", market_id, main_item_id)`). **Class Production Cards (`ClassProdCard_<class_id>`, sorted descending):** backgroundless `28×28` (`24×24` compact) `class_<id>.png` icon, class name, total `LocaleFormat + LT`, proportional share gauge, optional `"N from the wilds"` line, and per-good rows (`TradeGoodItem_<gid>` wrapping `TradeGoodRow_<gid>` `Button` `>= 32 px` tall with `RosewoodTheme.focus_ring`): backgroundless `22×22` trade-good icon, good name, `SpecialtyBadge` (`"✦ Specialty"`) when `is_specialty`, and `LT (≈units)` output. **Secondary Goods (`SecondaryGoodsSection` / `SecondaryGoodsChips`):** `"Also known for:"` `HFlowContainer` of up to `3` `SecondaryGoodChip_<sid>` / `SecondaryGoodBtn_<sid>` chips (`18×18` icon, `✦` cinnabar label if specialty, excluding `main_good_item`), falling back to `SecondaryClassChip_<sc>` when item rows are absent. **Market Access** (Settlement): `Infrastructure N against usage M`, `infra_old`, access gauge (`%` + `⚠` `< 70%`). **Wilderness**: `own_output` class cards sorted descending + `"Passed on to:"` neighbour share bars, or `"Ungathered wilderness (beyond wild_hops = 6 — reaches no market)"` (`AC-PV-14`) | `OpenWorldEconomyBtn` jumps to `EconomyWindow`; every `TradeGoodRow_<gid>` and `SecondaryGoodBtn_<sid>` owns its `TooltipLayer` tip (`_trade_good_tooltip`: unit value, rarity/element, own vs wilds output, specialty note) strictly on the interactive `Button` (never duplicated on wrapper `PanelContainer`) and emits `open_requested("economy", "good:" + gid, "")` on click/`Enter` |
| **P3 Works (Top)** | **Great Project Card(s)** (`#49`) | Parchment sub-cards + `State pill` + `Progress bar` + `Inline chooser` + `Input field` + `Confirm in place` | Positioned cleanly **ABOVE** ordinary building slots (hidden at `0 px` if `0` eligible/founded places in province), led by explicit note **`"Uses dedicated monument slot — does not count against building slots"`**. Each card displays engine-drawn type on plain parchment (Art Bible §1 Principle 1): EN + Hán-Việt project name, Place link (`continent_id` tooltip) + map-focus button, Maintenance pill (`Upkept` vs `Permanent`), Patron cinnabar seal (`Patron` when `is_patron && holder_kind != "player"`), variable `1..N_k` (`2–5`) stage pips + `+{R}` refinement badge, orthogonal `standing_state` & `work_phase`/`work_mode` pills, `Breakdown` lines (per-stage levers, Signature Perk locked/live preview, seasonal upkeep + D7 last-priority note, D4 1-season lag note), `Progress bar` Shared Construction Pool (during `funding`), expandable **Inline Pledge Stepper**, and **Commission / Start Stage / Start Refinement / Open Repair** action (detailed below). **Phase-2 Own-Ground (`holder_kind == "player"`):** renders strictly **read-only**, hides sect-patronage UI (`[Patron]`, `"Patron in"`, CP/Standing) and all mutating actions, and displays a single **`[Open Abode Monument ›]`** link button opening `AbodeScreen` at `Monument` | Focusable cards, tooltips (`Q`/`F2`/`Y`), Place link, Camera jump, `[Open Abode Monument ›]` (when `holder_kind == "player"`), or `[Pledge]` inline stepper & `[Commission / Start Work]` with Cancel-first `Confirm in place` (when `holder_kind != "player"`); locks with themed `LockBadge` under `Look-only lock` |
| **P3 Works (Below)** | Standing Buildings, Ground Works & Fund Orders | Parchment sub-cards + buttons | (1) Header: `Buildings N / slots` + **`over cap`** badge (tooltip `N / slots (+excess)`) when `buildings > slots`; (2) Grouped building cards (`×N` count badge when identical) with **uncapped level pips** (`5` pips `●`/`○` + `"+(lv-5)"` overflow for `lv > 5`), and non-color **building state badges** (`Planned`, `Under construction` `"building to level N"`, `Active` [no badge], `Unpaid` `"unpaid: counts nothing"`, `Ruined` `"ruined: needs a repair"`); (3) Empty slot cards (`"empty slot"`); (4) **`prebuilt_density`** line (`"The ground's own works: +X.XX density (uses no slot, never ruined)"`, `ADR-0008` D6); (5) **"Fund for your sect"** orders block (shown when player's sect has valid orders here): explicit **`ADR-0008` D4 one-season lag** disclosure (`"Orders take effect at next season's province step"`), order name/level/repair, cost formatted via `loc.fmt.stones()`, and **`[Fund]`** button (disabled `"too costly"` if unaffordable, or themed `LockBadge` under `Look-only lock`); (6) Road & river tile summary. Tooltips on Works header/cards explain **`ADR-0008` D7 pooled workforce & upkeep priority** (`production → logistics → society → cultivation → great projects`, lowest id first) | **`[Fund]` MUST arm `Confirm in place`** (`"Fund <Building> level N for <cost>? Takes effect next season. [● Cancel] [Confirm]"`, initial focus `[Cancel]`, never times out) before emitting `fund_building` *(code fix flagged in OQ 2)* |
| **P3 Modifiers** | Province States & Modifier Cards | Badge flow + sub-cards | **Province States** badges (`Normal`, `Under-connected`, `Struck`, `War-touched` — each with icon/glyph + word, never colour alone); one card per active modifier (`"<effect> (<N> seasons left) — <source>"`), or `"No modifiers: no works, scars, events or policies touch this province yet."` when empty | Modifier cards carry tooltips explaining source & rule |
| **P4** | Reply strip | Text + `[×]` | Up to 3 wrapped lines after `pledge_great_project`, `start_great_project_work`, `toggle_great_project_access`, or `fund_building` (success or refusal/error) | Dismiss button, next action, or panel close |

---

### Great Project Card Specification (`P3 Works`, System `#49`)

Positioned inside `P3 Works` strictly **above** the `"Buildings N / slots"` divider, one parchment sub-card per founded or eligible place in the province (ordered deterministically by ascending numeric `continent_id`, fallback lexicographical `place_id`). When `GameQuery.province_great_projects(s, province_id)` returns `[]`, the entire `GREAT PROJECTS` block is omitted (`0 px` height).

All typography, numerals, stage counts, bars, and pills are **engine-drawn on plain parchment** (`design/art/art-bible.md` §1 Principle 1; tabular numerals via `tnum` font variation; zero digits baked into painted art).

#### 1. Card Header, Stage Pips & Orthogonal State Badges
- **Slot-separation line (sub-section header):** `"Uses dedicated monument slot — does not count against building slots"` (`great-projects.md` Rule 2).
- **Title & Place Row:**
  - Project title in **English + Hán-Việt** via `loc.t()` (e.g., `Great Gathering Array (Tụ Linh Đại Trận)`), or `"Eligible Monument Site (Unbuilt)"` when `standing_state == "unbuilt"` and `kind == ""`.
  - Underlined italic **Place link** (`Link styles`, opens `PlacePanel` for `place_id`; tooltip shows place kind, `continent_id`, and holder `gp_holder`) + compact `>= 32 × 32` layout px **Map Focus `[⌖]`** button (`great_project_camera_jump`, pans the live right map to this place).
  - **Maintenance `State pill`** (icon + text, never colour alone):
    - `Upkept` (dark gilt `#5E4316` plate, bone `#E8D9B5` text + flame/coin glyph; tooltip: `"Pays 0.5% seasonal upkeep (last priority in works_due); 4 consecutive unpaid seasons drop 1 tier/stage"`).
    - `Permanent` (dark jade `#14523B` plate, bone `#E8D9B5` text + stone-pillar glyph; tooltip: `"0 seasonal upkeep — never decays from unpaid bills"`).
  - **Patron Cinnabar Seal `State pill`** (shown strictly when `is_patron == true` and `holder_kind != "player"` — own-ground owners are not sect patrons): saturated cinnabar `#84191B` plate with bone `#E8D9B5` text + seal glyph reading **`Patron`** (Art Bible §1 Principle 3 reserves saturated cinnabar for player state/commits; tooltip: `"Permanent Patron for this life — free active landmark perk access even if holder Openness is Closed; suspended only while Hostile (St ≤ −30) or at war"`).
- **Stage Progress Pips & Refinement Badge:**
  - Renders `N_k` pips (`2–5` variable per `kind`, data-driven from `len(stages)`): `●` intact active stage (`1..effective_stage`), `◈` cracked `damaged_stage` (Permanent setback), `◌` paused stage while `standing_state == "unpaid"`, `○` unbuilt stage (`> stage`), paired with printed `"Stage S / N_k"`.
  - **Refinement Badge:** rosewood `#2A1A12` + brass rim `State pill` printing **`+{R}`** whenever `refinement >= 1` (omitted when `R == 0`).
  - Focusable stop; hover / `Q` / `F2` / Gamepad `Y` lists each named stage `1..N_k` and current `effective_stage`.
- **Orthogonal State Badges (`HFlowContainer` of `State pill`s — icon + text, never colour alone):**
  - **Axis 1 — `standing_state`:**
    - `○ Unbuilt` (rosewood `#2A1A12`)
    - `✓ Intact` (dark jade `#14523B`)
    - `⚠ Unpaid (X/4)` (dark gilt `#5E4316` for `1–2/4`; cinnabar `#84191B` for `3/4` imminent decay — tooltip discloses `effective_stage = 0`, paused NPC allocation/countdown, preserved `pool_lt`, and decay at `4/4`)
    - `✗ Damaged (Stage S cracked)` (cinnabar `#84191B` — tooltip discloses `effective_stage = S − 1`, Signature Perk paused if `< N_k`, `50%` F6 repair cost, and permanent stage drop on second setback)
  - **Axis 2 — `work_phase` + `work_mode` (shown whenever `work_phase != "idle"`):**
    - `Funding Stage S` (lapis `#1F4580` + coin/ledger glyph)
    - `Funding Refinement +R` (lapis `#1F4580` + star/hammer glyph)
    - `Funding Repair` (dark gilt `#5E4316` + chisel/hammer glyph)
    - `Building (X ssns left)` (dark jade `#14523B` + hourglass glyph; prints `⚠ Building (Paused — Unpaid, X ssns left)` in dark gilt `#5E4316` when simultaneously `standing_state == "unpaid"`)

#### 2. `Breakdown` Lines, Upkeep & Lag Disclosures
All numbers bind structured **`Breakdown.to_dict().steps`** tooltips via `TooltipLayer` (`ADR-0005` / `ADR-0013`), formatted through `loc.fmt.*`:
- **Active Per-Stage Lever(s):** printed summary of every Rule 3 per-stage lever scaled at `s + ln(1 + R)` (or `"Paused — Unpaid (effective stage 0)"` / `"Reduced — Damaged (effective stage S−1)"`); tooltip opens F4 `Breakdown` + multi-project aggregation rule (`max` region/sect, `min` mitigation multiplier, `sum` province flows per Rule 2).
- **Signature Landmark Perk Line:**
  - When `effective_stage < N_k`: renders a **locked preview** (`"Locked until Stage N_k — <Perk Name>: <Stage-N_k summary>"` with themed lock glyph + explicit text, hoverable for full Stage-`N_k` preview `Breakdown`).
  - When `stage == N_k` and `standing_state == "intact"`: renders live scaling values at `N_k + R` with F4 `A_cap` / `H_red` / `D_miss` `Breakdown` tooltip (including external cap/floor clamps such as `q_extras_ceiling_pp = 10 pp` on `tinh_that`, `0.84` universal buy floor on `thuong_hoi_quan`, `< 0.40` Unbound `fuel_cut` on `dan_lo`, and `growth_skip_kinds: ["linh_thach"]` on `linh_mach_cu`).
- **Seasonal Upkeep Line:**
  - For **Upkept** kinds (`tu_linh_dai_tran`, `thuong_hoi_quan`, `ho_thanh_dai_tran`, `dan_lo`): `"Upkeep: <upkeep_season> LT/s (<upkeep_cash> cash + <upkeep_kind> in-kind)"` (or Phase-2 player ground `"Upkeep: <upkeep_pg> LT/s (Earth −X%)"`) with F2 `Breakdown` tooltip AND explicit **`ADR-0008` D7 last-priority disclosure** (`"Billed last in works_due: production → logistics → society → cultivation → great projects"`).
  - For **Permanent** kinds (`linh_mach_cu`, `linh_dien`, `thien_the`, `hai_de`, `tang_kinh_cac`, `tinh_that`): `"Upkeep: 0 LT/s (Permanent)"`.
- **`ADR-0008` D4 One-Season Lag Disclosure:** persistent secondary line on active/upkept cards: **`"NPC funding and construction ticks apply at next season's province step"`** (player pledges immediately update `pool_lt` and flip `"funding" → "building"` on fill, with countdown ticking next S6).

#### 3. Shared Construction Pool Progress Bar (`work_phase == "funding"`)
- **`Progress bar` (`#1B120C` recessed trough, `>= 3:1` fill contrast):** prints **`<pool_lt> / <target_cost> LT (<pct>%)`** formatted via `loc.fmt.stones()`, with a crisp vertical threshold notch at the **Patron** threshold (`min(10,000, ceil(0.25 × target_cost))`) when `is_patron == false` and `holder_kind == "sect"`.
- **NPC Seasonal Allocation Pace (omitted when `holder_kind == "player"`):** `"Holder pace: +<npc_alloc> LT/s (~<est_seasons> ssns left)"` (tooltip opens F3 `Breakdown` showing `gp_invest_share = 0.25` of `funded_track`), OR explicit paused line `"Holder pace: 0 LT/s (<Unpaid / Strained / War / Unheld>)"` when `npc_alloc == 0`.
- **Player Contribution & Patron Status Line:**
  - `"Your pledges: <player_pledged_total> LT total (<player_pledged_stage> LT this stage)"`.
  - **Patron tracker (shown strictly when `holder_kind == "sect"`; hidden when `holder_kind == "player"` or `"unheld"`):** prints **`"Patron in: <patron_needed_lt> LT"`** where `patron_needed_lt = min(max(0, 10_000 − player_pledged_total), max(0, ceil(0.25 × target_cost) − player_pledged_stage))` (tooltip explains both thresholds: `10,000` LT cumulative OR `25%` of current stage/repair `target_cost`), OR **`"Patron Earned ✓"`** when `is_patron == true`.
  - When `player_pledged_stage > 0`, displays a compact reassurance sub-line: `"Co-funded pool survives conquest & setbacks"` (`great-projects.md` Rules 10 & 11).

#### 4. Inline Pledge Stepper (`[Pledge]` button — `Inline chooser` + `Input field` + `Confirm in place`; hidden when `holder_kind == "player"`)
- Clicking **`[Pledge]`** (`>= 32 px` tall secondary plaque; **hidden when `holder_kind == "player"`**, where all Phase-2 own-ground pledging is routed through `AbodeScreen` via `[Open Abode Monument ›]`) expands the **Inline Pledge Stepper** directly inside the card (zero modal popup; collapsing via `[Pledge ▴]`, `[Cancel]`, or `Esc` returns focus to `[Pledge]`).
- **Numeric Stepper & Quick Preset Buttons:**
  - **`SpinBox` (`Input field`)** with explicit `>= 32 × 32` layout px `−` / `+` buttons (`step = 100` LT, `Shift` / coarse `10× = 1,000` LT), `context_menu_enabled = false`, strictly clamped to **`[min(rem_lt, 100), min(rem_lt, player.linh_thach)]`** (when `0 < rem_lt < 100`, minimum and maximum clamp cleanly to exact `rem_lt` so the player can close the pool).
  - Wrapping `HFlowContainer` of **`>= 32 × 32` layout px quick preset buttons**:
    - **`[Min]`**: sets `min(rem_lt, 100)`.
    - **`[Patron]`**: sets exact `patron_needed_lt` (clamped if needed; disabled with `"Patron Earned"` when `is_patron == true`, `"Need <X> LT"` when `patron_needed_lt > player.linh_thach`, or `"Exceeds pool"` when `patron_needed_lt > rem_lt`).
    - **`[25%]`**: sets `clamp(ceil(0.25 × rem_lt), min_allowed, max_allowed)`.
    - **`[50%]`**: sets `clamp(ceil(0.50 × rem_lt), min_allowed, max_allowed)`.
    - **`[Finish Stage]`**: sets exact `rem_lt` (disabled with `"Short by <X> LT"` when `player.linh_thach < rem_lt`).
- **Live Calculated Preview (updates in `<= 16 ms` from cached `GameQuery` DTO; zero `WorldDB` writes):**
  - **Cost line:** `"−<amount> LT (burned via burn_great_project — non-refundable)"`.
  - **Sect Contribution line (`cp_gain`):** `"+<floor(amount × 0.5)> sect contribution"` when `player.sect_id == holder_id`, OR explicitly **`"0 — non-member"`** when `player.sect_id != holder_id` or `holder_id == ""` (`great-projects.md` Rule 7 & F3).
  - **Sect Standing line (`st_gain`):** `"+<st_gain> standing with <Holder> (seasonal cap: <gp_st_raw_used> / 10 raw pts used)"` (amber `⚠` `Inline warning banner` if `amount` exceeds remaining seasonal raw standing cap; prints `"Standing: N/A (unheld site)"` when `holder_id == ""`).
  - **Patron Callout:** when `is_patron == false` and `(player_pledged_total + amount >= 10_000) OR (player_pledged_stage + amount >= ceil(0.25 × target_cost))`, displays a cinnabar/gilt callout pill **`"Grants Patron Status ✓"`** (`LIVE_POLITE` on crossing).
  - **Pool Fill Notice:** when `amount == rem_lt`, prints `"Completes funding pool — construction begins next season (<seasons> ssns)"`.
- **Armed `Confirm in place` (Cancel-First Safety):**
  - Clicking **`[Pledge <amount> LT]`** arms **`Confirm in place`** inside the drawer (zero timeout):
    - Prompt: `"Burn <amount> LT into <Project> (<Work Mode>)? Non-refundable."`
    - Buttons: secondary **`[● Cancel]` (left — ALWAYS initial keyboard/gamepad focus to prevent accidental large stone burns)** and cinnabar primary **`[Confirm Pledge]` (right)**.
    - Announces full prompt via `AccessibilityServer.LIVE_ASSERTIVE`.
- **Disabled / Lock / Refusal States:**
  - **`Look-only lock` (`pending_blocker().kind != "none"`):** `[Pledge]` disables and displays themed **`LockBadge`** (`GameWindow.lock_badge()` — rosewood `#2A1A12` + brass rim + theme lock glyph / `"Locked"`, never raw OS emoji `🔒` in built controls) with tooltip & accessible name `"locked while <blocker> waits (look only)"`.
  - **Explicit `Refusal note` (`2,000 ms`, `LIVE_ASSERTIVE`) / pre-disabled reason:**
    - `hostile_or_war`: `"Hostile (St ≤ −30) or at war with holder — pledging refused"`
    - `province_project_busy`: `"Another Great Project in this province is active"`
    - `below_min_pledge`: `"Minimum pledge is 100 LT (or exact remaining pool)"`
    - `exceeds_remaining`: `"Exceeds remaining pool (<rem_lt> LT)"`
    - `insufficient_stones`: `"Insufficient spirit stones (need at least <min_allowed> LT)"`

#### 5. Commission Stage 1 / Start Refinement / Open Repair Action (`work_phase == "idle"`) & Phase-2 Own-Ground Read-Only Contract
- **Phase-2 Own-Ground Dual-Surface Contract (`holder_kind == "player"`, Single Authoritative Mutator):** When `holder_kind == "player"` (Phase-2 pre-sect own-ground monument), `ProvinceWindow` renders the Great Project card strictly **read-only** (showing stage pips, orthogonal state pills, active levers/perks, pool progress bar, and Earth-discounted upkeep breakdown), **hides** all sect-patronage UI (`[Patron]` chip, `"Patron in: X LT"`, CP gain, Standing gain) and all mutating buttons (`[Pledge]`, `[Commission Stage 1]`, `[Start Stage]`, `[Start Refinement]`, `[Open Repair]`), and displays a single **`[Open Abode Monument ›]`** link button (`open_abode_monument_requested()`) opening `AbodeScreen` scrolled to `Monument` (`jump_to("monument")`). `AbodeScreen` is the single authoritative mutator for all Phase-2 own-ground actions (`commission_own_great_project`, `pledge_great_project`, `start_great_project_work`), enforcing the `Away` lock (`here == false`), Earth-discounted F2 upkeep, and Grade-Drop Parity banner with zero remote bypass.
- **Authorized Sect / Unheld Work Orders (`holder_kind != "player"`):** Shown on an idle Great Project card whenever the player has founding/work authority — **rank `>= Elder` of `holder_id`** OR at an **eligible unheld wild Sanctuary** (`holder_kind == "unheld"`, `tinh_that`):
  - **Concurrency gate:** if another Great Project in the same province currently has `work_phase != "idle"`, the action button disables with tooltip & inline note `"Another Great Project in this province is active (1 active order per province)"` (`province_project_busy`).
  - **Commission Stage 1 (`standing_state == "unbuilt"`):** button **`[Commission Stage 1]`** expands an inline **`Inline chooser`** listing the place's `1–2` eligible `candidate_kinds` (Rule 3/4), each displaying EN + Hán-Việt name, `max_stages` (`N_k`), `Upkept`/`Permanent` pill, F1 `target_cost` + `build_seasons` + `free_lvl` surcharge `Breakdown`, and perk summary. Choosing a kind arms Cancel-first **`Confirm in place`** (`"Open Stage 1 Funding for <Kind> (Target: <target_cost> LT, <seas> ssns)? [● Cancel] [Confirm]"`).
  - **Start Next Stage (`1 ≤ stage < N_k`, `standing_state == "intact"`):** **`[Start Stage S+1]`** previews locked F1 `target_cost` + `build_seasons` and arms Cancel-first **`Confirm in place`**.
  - **Start Refinement (`stage == N_k`, `standing_state == "intact"`):** **`[Start Refinement +{R+1}]`** previews locked F1 `target_cost` (`2.5^(R+1)` growth, noting `cost_int_guard` clamp if reached), `build_seasons`, and incremental F4 lever/perk delta, arming Cancel-first **`Confirm in place`**.
  - **Open Repair (`standing_state == "damaged"`):** **`[Open Repair (Stage S)]`** previews locked F6 `repair_cost` (`50%` of F1 stage cost) + `repair_seasons` and arms Cancel-first **`Confirm in place`**.
  - All four emit the canonical 3-arg signature **`action_requested("start_great_project_work", [place_id, work_mode, kind])`** (`start_great_project_work(place_id: String, work_mode: String, kind: String = "")`, where `work_mode ∈ {"stage", "refinement", "repair"}`; 3rd arg `kind` is required when `work_mode == "stage"` on an unbuilt site, and optional/`""` or `record.kind` when advancing stage/refinement/repair on an existing monument), opening the `work_phase = "funding"` Shared Construction Pool immediately with zero stone spend until stones are pledged. *(Phase-2 own-ground Stage-1 founding emits `commission_own_great_project(project_kind)` exclusively from `AbodeScreen`.)*

---

### Active Signature Landmark Perk Banner (`P3 Places`, `PlacePanel` Header & Action Previews)

Displayed inside a place's sub-card in **`P3 Places`** (and mirrored identically inside `PlacePanel`'s place-detail header) whenever the place holds a completed (`stage == N_k`), `standing_state == "intact"` Great Project.
- **Passive-only landmarks (`linh_mach_cu`, `thien_the`, `hai_de`, `ho_thanh_dai_tran`):** render a single read-only `State pill` **`✓ Passive Landmark — Free for All`** + perk summary line with F4 `Breakdown` tooltip (no fee or toggle controls).
- **Active Signature Landmark Perks (`tu_linh_dai_tran`, `linh_dien`, `thuong_hoi_quan`, `tang_kinh_cac`, `dan_lo`, `tinh_that`):**
  1. **Perk Title & Access Status `State pill`** (icon + text, never colour alone; computed once per refresh via F5 `GameQuery.great_project_access(place_id)`):
     - `✓ Free — Member` (dark jade `#14523B`)
     - `★ Free — Patron` (cinnabar `#84191B`; tooltip notes `"Bypasses Closed Openness"`)
     - `✓ Free — Unheld` (dark jade `#14523B`; e.g., `Place 181` *Phụ Tinh Phong*)
     - `✓ Free — Honored` (dark jade `#14523B`; `O ≥ 1` & `St ≥ 75`)
     - `◈ Outsider Fee: <X> LT (Openness O, St Y)` (dark gilt `#5E4316`; appends `· 50% Friendly` when `40 ≤ St < 75`; hover/`Q` opens full F5 `Breakdown` showing `fee_base × realm_fee_scale × openness_fee_mult[O] × standing_mult` and `"Conserved transfer to <Holder> treasury — not burned"`)
     - `✗ Refused — Closed` (cinnabar `#84191B`; `O == 0` non-member non-Patron, with actionable lever note `"Earn Patron status via construction pledges or join holder sect"`)
     - `✗ Refused — Hostile / War` (cinnabar `#84191B`; `St ≤ −30` or at war — explicitly notes `"Suspends Patron access until hostility or war ends"`)
  2. **Continuous Per-Season / Yearly Perks (`tu_linh_dai_tran` yearly Layer-1 `Tụ Linh Trận` upkeep cut, `linh_dien` private Spirit Field `Δage` aging boost, `thuong_hoi_quan` VIP Broker & slippage pass — 1 fee/season for unlimited trades, `tang_kinh_cac` Study Hall):**
     - Displays opt-in **`Toggle` / action button**: **`[Enable Season Pass — X LT/s]`** (or **`[Enable Yearly Pass — X LT/yr]`** for `tu_linh_dai_tran`; **`[Enable Pass — Free]`** when `fee == 0`; **`[Pass Active ✓ — Disable]`** when `pass_enabled == true`).
     - Enabling when `access_fee > 0` arms Cancel-first **`Confirm in place`** (`"Enable <Perk> pass for <X> LT/<cadence> (paid to <Holder>)? [● Cancel] [Confirm]"`). Disabling or enabling when `access_fee == 0` runs immediately without confirmation friction.
     - Disabled with themed `LockBadge` under `Look-only lock` (`pending_blocker`), or disabled with refusal tooltip under `Refused — Closed` / `Refused — Hostile / War` / `player.linh_thach < access_fee`.
     - **Explicit auto-pause disclosure (always printed inline beneath the toggle):** **`"Auto-pauses with zero debt if you leave, lack stones, become hostile, or the monument falls Unpaid/Damaged"`**.
     - If `auto_paused == true`, displays a persistent amber `⚠` `Inline warning banner` naming the exact pause cause (`"Pass auto-paused (<reason>) — 0 debt incurred"`).
  3. **Per-Use Perks (`dan_lo` Earth-Vein Master Kiln, `tinh_that` Still-Mind Breakthrough Pavilion):**
     - Banner displays cadence tag (`"Per use — applied inside Craft / Breakthrough preview"`), access status pill, live F4 perk `Breakdown`, and outsider fee (`0` or `X` LT).
     - When the player opens an **Alchemy**, **Artifact Refining**, or **Breakthrough** action at this place, the target screen's action preview surfaces the exact F4 perk `Breakdown` line (e.g., `fuel_mult_gp`, `grade_heat`, `ρ`, or `+q_extras` inside `10 pp` ceiling & backlash divider) and outsider `access_fee` (when `fee > 0`) inline before commit.

---

### Information Hierarchy

1. **Where & Who (`P1` + `P2` Banner)**: Province identity, region, holder, and visual anchor.
2. **At-a-Glance Health (`P2` 4 Stat Tiles)**: Population, Development, Market Access, Main Good.
3. **Jump Navigation (`P2` Section Jumps)**: Direct jump to any of the 5 data domains without scrolling blindly.
4. **Actionable & Deep Detail (`P3` Insets)**: Overview → Places (including Active Signature Landmark Perk Banners) → Economy (trade/access/prices) → Works (Great Project Cards & Pledge Stepper cleanly above ordinary buildings & `Fund`) → Modifiers (shocks/states).

### Compact Layout Adaptation (`<= 1500 px` / `1280×720`)

- `P2` Hero Banner uses true `16:9` proportions matching native `1536×864` place paintings: `210 px` desktop (`1920×1080`, ~`386×210`) and `155 px` compact (`1280×720`, ~`356×155`), keeping almost `100%` of the landscape painting uncut beneath the carved title strip.
- `P2` Stat Strip switches from `2×2` to a `4×1` horizontal row (`Dev.` abbreviation for Development with full `"Development"` in `accessibility_name` and tooltip).
- `P3` parchment insets — including Great Project cards, `HFlowContainer` state pills, preset pledge chips (`[Min] [Patron] [25%] [50%] [Finish Stage]`), and Active Landmark Perk Banners — tighten padding and wrap vertically cleanly while maintaining **zero horizontal scroll** (`SCROLL_MODE_SHOW_NEVER`) and crisp legibility under the `design/art/art-bible.md` §7.11 recommended type scale + `>= 4.5:1` contrast + `75%–150%` `UiScale`.

### Map Integration Cross-Reference (synced with `hud.md` & `great-projects.md`)

- **Province names**: Drawn in ink capitals at each province's innermost tile; fade in from `8` to `11 px`/tile and out by `24 px` where place labels take over (`province_names_px`, `province_name_font`).
- **Map hover**: At region zoom, hovering open land names the province under the cursor.
- **v2 Place visibility**: Every holding is common knowledge (`v2_holdings_from_px = 8 px`; sect seats visible at all zooms); wild places are discovered by travel (`v2_places_from_px = 14 px`).
- **Great Projects Map Visuals (`great-projects.md` Visual/Audio Requirements, `AC-GP-22`/`23`)**:
  - **Near Map**: Renders the unified borderless Style-G cream-and-sepia woodblock silhouette (`res://assets/map/symbols/gp_<kind>.png`, matching `great_seat.png`/`city.png`/`town.png`; zero dark circular stage photos and zero floating pills) whenever `stage >= 1` — full grand size (`58–66 px`, warm ivory) when completed & intact, `~82%` muted ivory when partial/rising, cool weathered stone when `unpaid`, and `~80%` weathered sepia when `damaged` (reverting to base settlement symbol at Stage `0`/unbuilt). Clicking opens `PlacePanel` / `ProvinceWindow` (`P3 Works`).
  - **Far Map**: Draws one monochrome inked landmark emblem beside the place name strictly when `stage == N_k` and `standing_state == "intact"` (using printed ink seal glyph or `PlaceholderArt` fallback until all 10 silhouettes ship; disappears if `unpaid` or knocked below `N_k`). Clicking opens `ProvinceWindow` scrolled directly to `P3 Works` (`focus_place_id`).
- **Province Map Modes (Z4 bar, synced with `AC-PV-26`, updated 2026-12-04)**:
  - **Development**: Tints provinces pale-to-deep red with a Rosewood & Brass Z4 legend micro-pill (`DevGradientBar`) + numeric/hatch tier cues on hover/legend.
  - **Goods (`MapView.MODE_GOODS`)**:
    - Tints provinces by main good category (`MapView.goods_palette(colourblind)` — standard `GOODS_COLOURS` or Okabe-Ito `GOODS_COLOURS_CB` in colourblind mode; settlements at `0.85` alpha, wilderness at `0.45` alpha).
    - **Backgroundless Trade-Good Cutout Icons & Cached Draw Plan (`set_province_goods` / `goods_icon_draw_plan`):** Pre-resolves flat parallel arrays (`_pg_*`) and builds a screen-space spatial-hash decluttered draw plan cached by `(rev, tile_scale, origin, viewport_size)` so stationary redraws perform zero allocations. Prioritizes settlement hubs -> regional specialties -> larger provinces (`_prov_goods_order`), skips tiny wilderness provinces at far zoom, scales icons `16..36 px` (`1.06×` for settlements), and stamps each cutout with a subtle dark drop-shadow (`Color(0.06, 0.04, 0.02, 0.55)`).
    - **Specialty Diamond Pip (`is_specialty == true`):** Draws a crisp antique-gold/ivory 4-layer diamond pip (`#E8C87A` / `#FFF7DC` over dark sepia outline) at the top-right corner of the cutout icon so regional specialties read immediately without colour alone.
    - **Z4 Legend Micro-Pill (`_update_mode_legend`):** Displays colour swatch + `16×16` `LegendClassIcon` (`class_herb1`, `class_ore1`, `class_beast1`, `class_special1`) + localized category label + `TooltipLayer` summary (`AC-PV-26`, Coblis-safe).
    - **Far- & Near-Zoom Hover Tooltip (`goods_hover_tooltip(prov)`):** Hovering any province in `MODE_GOODS` (even at far zoom where `near_weight() < 0.5`) registers a structured `TooltipLayer` tip (`id: "prov_goods_<prov>"`) showing province name, main good name (`+ · Specialty` badge when `is_specialty`), class + region summary, localized seasonal output (`LT`), and click-to-open hint.

---

## States & Variants

| State / Variant | Trigger | Visual & Behavioral Changes |
|---|---|---|
| **Populated (Settlement)** | `kind == "settlement"` | Full stat strip (mortals, dev, access `%`, main good), production + wild share, infrastructure/usage/old roads, buildings/slots, local prices |
| **Populated (Wilderness — Gathered)** | `kind == "wilderness"` and `d[w] <= wild_hops` (`6`) | Population & Access show `"—"`; Economy shows own output and `"Passed on to:"` share bars per gathering settlement; Works shows `wild_slots = 1` outpost slot |
| **Populated (Wilderness — Ungathered)** | `kind == "wilderness"` and `d[w] > wild_hops` (`AC-PV-14`) | Economy explicitly displays **`"Ungathered wilderness (beyond 6 hops — reaches no market; outpost staff 0)"`**; `"Passed on to"` list is empty |
| **Empty Fields** | No main good, 0 places, 0 population, or 0 modifiers | Main good displays `"no goods to speak of"`; Places displays `"No named places recorded in this province."`; Economy displays `"No recorded output."`; Modifiers displays `"No modifiers: no works, scars, events or policies touch this province yet."`; top-level sections never vanish |
| **Great Project: Non-Eligible Province** | `GameQuery.province_great_projects` returns `[]` (`0` eligible/founded places) | `GREAT PROJECTS` sub-section inside `P3 Works` is hidden cleanly (`0 px` overhead); ordinary province buildings start immediately at top of `P3 Works` |
| **Great Project: Unbuilt / Eligible** | `standing_state == "unbuilt"`, `work_phase == "idle"`, `holder_kind != "player"` | Shows `"Eligible Monument Site (Unbuilt)"`, dedicated slot note, `○ Unbuilt` pill, and candidate kind(s) summary. Shows `[Commission Stage 1]` (expanding inline kind picker) if player is Elder+ of `holder_id` or at an unheld wild Sanctuary (else read-only) |
| **Great Project: Phase-2 Own-Ground (`holder_kind == "player"`)** | `holder_kind == "player"` (Phase-2 pre-sect personal Cave Abode monument) | Renders card strictly **read-only** (stage pips, orthogonal state pills, active levers/perks, pool progress bar, Earth-discounted upkeep breakdown); hides sect-patronage UI (`[Patron]` chip, `"Patron in: X LT"`, CP gain, Standing gain) and all mutating actions (`[Pledge]`, `[Commission]`, `[Start Work]`); displays single **`[Open Abode Monument ›]`** link jumping to `AbodeScreen` (`jump_to("monument")`) so `AbodeScreen` stays the single authoritative mutator enforcing the `Away` lock (`here == false`) |
| **Great Project: Funding (`Stage` / `Refinement` / `Repair`)** | `work_phase == "funding"` (`work_mode ∈ {"stage", "refinement", "repair"}`) | Displays `Funding Stage S` / `Funding Refinement +R` / `Funding Repair` pill, Shared Construction Pool `Progress bar` (`pool_lt / target_cost`), NPC pace (`npc_alloc` LT/s + est. seasons), player pledges & Patron tracker (`Patron in X LT` or `Patron Earned ✓`), D4 lag note, and `[Pledge]` button expanding the inline Pledge Stepper |
| **Great Project: Building** | `work_phase == "building"` | Displays `Building (X ssns left)` pill (or `⚠ Building (Paused — Unpaid, X ssns left)` if also `unpaid`) + D4 next-season tick note; `[Pledge]` hidden (pool full); existing standing stages stay `100%` active unless `unpaid` |
| **Great Project: Intact (Partial vs Completed + Refined)** | `standing_state == "intact"` | **Partial (`1 ≤ stage < N_k`):** active per-stage levers, locked preview of Signature Landmark Perk, `[Start Stage S+1]` when idle & authorized. **Completed (`stage == N_k`) & Refined (`R >= 1`):** live Signature Landmark Perk, `+{R}` badge when `R >= 1`, far-map emblem active note, Active Landmark Perk Banner in `P3 Places`, `[Start Refinement +{R+1}]` when idle & authorized |
| **Great Project: Unpaid (`+ Funding / Building` Simultaneous Preservation)** | Upkept kind, `standing_state == "unpaid"` (`1 ≤ unpaid_seasons < 4`) | `⚠ Unpaid (X/4)` pill (amber `#5E4316` at `1–2/4`, cinnabar `#84191B` at `3/4`); standing levers & Signature Perk display `"Paused — Unpaid (effective stage 0)"`; NPC allocation shows `0 LT/s (Paused — Unpaid)`; `"building"` countdown shows `"Paused — Unpaid"`; existing `pool_lt` and `seasons_left` remain **visibly preserved** with explicit `"Decays 1 tier/stage at 4/4 unpaid"` warning. Player pledges remain open while `work_phase == "funding"` and non-hostile |
| **Great Project: Damaged** | Permanent kind, `standing_state == "damaged"` (`damaged_stage == stage`) | `✗ Damaged (Stage S cracked)` cinnabar pill; cracked pip `◈` on Stage `S`; effective levers drop to `stage − 1` (Signature Perk paused if `stage − 1 < N_k`); shows F6 `repair_cost` (`50%`) & `repair_seasons`; displays `[Open Repair]` when idle & authorized (or `Funding Repair` pool once opened) |
| **Great Project: Wilderness Unheld Landmark (`Place 181` *Phụ Tinh Phong*)** | `gp_holder == ""`, `province.kind == "wilderness"` | Displays `"Unheld Ancient Landmark"`, `Permanent` (`0` upkeep), `✓ Free — Unheld` Active Perk pill in `P3 Places`, omits sect contribution/standing lines in pledge preview, and uses dedicated monument slot cleanly alongside any `wild_slots = 1` wilderness outpost |
| **Great Project: Hostile / War Refused** | `holder_id != ""` AND (`St <= -30` OR player sect at war with `holder_id`) | `[Pledge]`, `[Start Work]`, and Active Perk Pass toggle disable with `✗ Refused — Hostile / War` pill/reason (`hostile_or_war`), explicitly noting that Gate 2 overrides latched Patron status until hostility/war ends |
| **Great Project: Closed Openness (Outsider vs Patron Bypass)** | `holder_openness == 0` (`Closed`) on completed Active Perk landmark | Non-member non-Patron sees `✗ Refused — Closed` (`sect_closed`) with Patron/membership lever hint and disabled toggle; latched **Patron** (`is_patron == true`) sees `★ Free — Patron (Bypasses Closed Openness)` and full active perk access |
| **Over-Cap Buildings** | `buildings.size() > slots` | Works header shows amber (`#6E4600`) or cinnabar (severe `>= 2×` slots) **`over cap`** badge with tooltip `"N / slots (+excess)"`; new ordinary building orders blocked until slots grow (never blocks dedicated Great Project slot) |
| **Building States** | Per ordinary building (`provinces.md` States) | `Planned`, `Under construction` (`"building to level N"`), `Active` (no badge), `Unpaid` (`"unpaid: counts nothing"`), `Ruined` (`"ruined: needs a repair"` — eligible for repair funding) |
| **Province States** | Per province (`provinces.md:311`) | Zero or more simultaneous badges in Modifiers: `Normal`, `Under-connected` (`acc < 0.70`), `Struck` (blight/raid/tide active), `War-touched`; each carries glyph + word |
| **Fundable Orders vs Unaffordable / Non-Member** | `orders` returned by `GameQuery.province_orders` | Non-member / no eligible orders: `"Fund for your sect"` block hidden. Unaffordable order: button disabled (`"too costly"`) with shortfall tooltip. Affordable order: enabled `[Fund]` button arming `Confirm in place` |
| **Look-Only Lock (`pending_blocker`)** | `GameSession.pending_blocker().kind != "none"` (`life_over → perk_pick → event → mercy → none`, `ADR-0006` D2) | All mutating controls (`[Fund]`, `[Pledge]`, `[Commission / Start Work]`, `[Enable Season Pass]`) show themed **`LockBadge`** (`GameWindow.lock_badge()`, rosewood `#2A1A12` + brass rim + theme lock glyph / `"Locked"`, never raw OS emoji `🔒`), disable, and state `"locked while <blocker> waits (look only)"` in tooltip & `accessibility_name`. Reading, section jumps, place links, pool progress, and tooltips stay live |
| **Loading / Busy (Job Running)** | `BackgroundCall` active (`pledge_great_project`, `start_great_project_work`, `toggle_great_project_access`, `fund_building`, or End turn resolving) | Zero reads from `GameSession` (`ADR-0006`); panel retains last view with mutating buttons disabled; shows `"Resolving…"` after `resolve_notice_delay` (`300 ms`); host-owned `TooltipLayer.busy: Callable` returns `true` (`ADR-0005`; `ProvinceWindow` never assigns a `bool` to `TooltipLayer.busy`); live locale switch refused (`loc.t("err.busy.season_resolving")`) |
| **Error / Action Refused** | Any Great Project or `fund_building` action fails or `BackgroundCall` returns non-`Dictionary` / `{ok: false}` | Zero mutation; `Refusal note` (`2,000 ms`) appears beside the triggering control and plain-language recovery message prints in `P4 Reply strip` (`AccessibilityServer.LIVE_ASSERTIVE`) |
| **Stale / Invalid Province ID** | `GameQuery.province` returns `{}` | Body displays `"This province record is unavailable."`; `<` / `>` history arrows remain functional; zero error |
| **Missing Art (`PlaceholderArt`)** | No catalogue painting for any place in `art_order` (or missing far-map emblem asset) | Hero banner renders `PlaceholderArt` stripes + `"PLACEHOLDER · No painting yet"` tooltip at exact banner height; unauthored near-map stage uses base sprite + printed stage pill (`AC-GP-23`) |
| **Compact (`<= 1500 px` / `1280×720`)** | Viewport layout width `<= 1500 px` | `155 px` true-`16:9` banner (`210 px` desktop), `4×1` stat strip, wrapping `HFlowContainer` pills & pledge presets, zero horizontal scroll (`SCROLL_MODE_SHOW_NEVER`) |
| **Timed Elements Summary** | Cross-screen timed feedback | `tooltip_delay` `300 ms`, `tooltip_lock_delay` `1,000 ms`, `tooltip_close_grace` `300 ms`, `refusal_seconds` `2,000 ms`, `resolve_notice_delay` `300 ms`. Armed `Confirm in place` and open inline Pledge Stepper / Commission Picker **never time out** |

---

## Interaction Map

| Input | Action |
|---|---|
| Left click on open land (Map) / `V` / Gamepad `Y` (Map focused **strictly on open land** — no focused person, bubble, place, or far-map Great Project emblem) | Open `ProvinceWindow` for that province (`V` on a focused person keeps person-verbs per `hud.md:856`; Gamepad `Y` on any focused person, bubble, place, or far-map Great Project emblem opens its `TooltipLayer` card per `hud.md:888`) |
| Click far-map inked landmark emblem or sect-held/unheld `great_project_*` Chronicle link / Z1a alert (`holder_kind != "player"`) | Glides map camera (`region_zoom_px`) and opens `ProvinceWindow` scrolled directly to `P3 Works`, focusing target Great Project card *(links with `holder_kind == "player"` open `AbodeScreen` at `Monument` via `jump_to("monument")`)* |
| `Tab` / `Shift+Tab` | Move focus through numbered focus order (including Great Project card controls, inline Pledge Stepper, and Cancel-first `Confirm in place`) |
| `F6` / `Shift+F6` | Jump between HUD zones, live Map, and `ProvinceWindow` |
| Click / `Enter` on Section Jump button | Scroll `P3 Body` to that section heading and mark button active |
| `Home` / `End` | Jump to first (`Overview`) / last (`Modifiers`) section heading (or min / max pledge when Pledge `SpinBox` holds focus) |
| `Up` / `Down`, Wheel, `PgUp` / `PgDn`, Right Stick | Scroll `P3 Body` (when Pledge `SpinBox` is focused: `PgUp`/`PgDn` step `±1,000` LT `10×` coarse) |
| `Q` or `F2` (`tooltip_open`) / Hover / Middle-click / Gamepad `Y` (on any focused panel control, or on a focused person, bubble, place, or far-map Great Project emblem on the map) | Open focused element's `Nested lockable tooltip` (`Q`/`F2`/`Y` opens locked with focus inside) |
| Click / `Enter` / Gamepad `A` on known Place link | Open `PlacePanel` (`open_requested("place", place_id, "")`) |
| Click / `Enter` / Gamepad `A` on **`[Open Abode Monument ›]`** (`holder_kind == "player"`) | Open `AbodeScreen` (`FullScreenHost`) scrolled to `Monument` (`open_abode_monument_requested()`) |
| Click / `Enter` / Gamepad `A` on Great Project `[⌖]` Map Focus | Pan live right map smoothly to that monument's place tile (`great_project_camera_jump`) |
| Click / `Enter` / Gamepad `A` on **`[Pledge]`** | Expand / collapse inline **Pledge Stepper** inside the card (focus moves to `SpinBox`) |
| Inside Pledge Stepper `SpinBox`: `←` / `→` (or Gamepad `A` edit → `D-Pad ←/→`) | Step pledge amount by `±100` LT (`±min_pledge`), clamped to `[min(rem_lt, 100), min(rem_lt, player.linh_thach)]` |
| Inside Pledge Stepper `SpinBox`: `Shift + ←/→` (or `PgUp`/`PgDn`; Gamepad `D-Pad ↑/↓` while in `A` edit mode) | `10×` coarse step (`±1,000` LT, matching `gp_st_lt_unit`), clamped cleanly; Gamepad `A`/`B` exits edit mode |
| Click / `Enter` / Gamepad `A` on preset chips (`[Min]`, `[Patron]`, `[25%]`, `[50%]`, `[Finish Stage]`) | Set exact clamped pledge amount and refresh live preview in `<= 16 ms` |
| Click / `Enter` / Gamepad `A` on **`[Pledge <amount> LT]`**, **`[Commission / Start Work]`**, paid **`[Enable Season Pass]`**, or **`[Fund]`** | First press arms **`Confirm in place`** with **initial keyboard/gamepad focus strictly on `[● Cancel]`** (left); `Tab` / `→` / `D-Pad →` steps to **`[Confirm]`** (right); `[Confirm]` emits the action; `[Cancel]` or `Esc`/`B` disarms cleanly |
| `Alt+←` / `Alt+→`, Mouse 4 / 5 | `WindowHost` Back / Forward history |
| `Esc` / Gamepad `B` | Runs `EscRouter` 5-step stack (blur/cancel `SpinBox` IME → close top tooltip → disarm `Confirm in place` → collapse inline Pledge Stepper / Commission Picker → close panel) |
| Gamepad `LT` / `RT` | Previous / next Section Jump (`Overview ↔ Modifiers`; `LB` / `RB` remain HUD window buttons) |

**Numbered Focus Order**:
1. `P1 Frame (<, >, ×)`
2. `P2 4 Stat Tiles (Population, Development, Access, Main Good)`
3. `P2 5 Section Jump Buttons (Overview..Modifiers)`
4. `P3 Overview` (heading, Local Lord & Land Qi tooltip stops)
5. `P3 Places` (heading → per place: Known Place link → Active Signature Landmark Perk Banner access pill & Season Pass toggle / armed `[Cancel]` then `[Confirm]`)
6. `P3 Economy` (heading, Production / Local Price / Market Access `Breakdown` stops)
7. `P3 Works` (heading → **Great Projects sub-section**: per card in `continent_id` order: card header → Place link → `[⌖]` camera jump → stage pips & lever/perk/upkeep `Breakdown` stops → pool progress bar → when `holder_kind == "player"`: `[Open Abode Monument ›]` link only; when `holder_kind != "player"`: `[Pledge]` → when expanded: `SpinBox` → `[Min]` → `[Patron]` → `[25%]` → `[50%]` → `[Finish Stage]` → `[Pledge <amount> LT]` → armed `[● Cancel]` then `[Confirm Pledge]` → `[Commission / Start Stage / Start Refinement / Open Repair]` → when expanded: inline kind picker choices → armed `[● Cancel]` then `[Confirm]` → **Ordinary Buildings**: building cards → `[Fund]` buttons / armed `[● Cancel]` then `[Confirm]`)
8. `P3 Modifiers` (heading, province state badges, modifier cards)
9. `P4 Reply Strip` (`[×]` dismiss button when visible).

**IME Guard (`ADR-0010`)**: Map hotkey `V` and single-letter `Q` are suppressed whenever `InputGuards.is_text_input_active()` is `true` (guarded by `if DisplayServer.has_feature(DisplayServer.FEATURE_IME):`), including while typing custom numbers inside the inline Pledge Stepper `SpinBox`. All keys are rebindable (`hud.md`).

---

## Data Requirements

- **Pure-Peek Boundary (`ADR-0006` & `ADR-0008`)**: All province and Great Project reads go strictly through pure-peek `GameQuery` methods returning deep copies (`duplicate(true)`) with zero `WorldDB` writes, zero `session.rng` draws, and **zero `WorldDB` references in `src/ui/`**:
  - `GameQuery.province(s, province_id)` + `GameQuery.province_orders(s, province_id)` (province base record & ordinary sect orders).
  - **`GameQuery.province_great_projects(s, province_id) -> Array[Dictionary]`** (ordered by ascending numeric `continent_id`, fallback `place_id`; returns `[]` when `0` eligible/founded places exist; shares one canonical record projection helper with `GameQuery.abode_great_project(s).record` in `abode-screen.md`). Required DTO fields per entry:
    - *Identity & Slot:* `place_id`, `continent_id`, `place_name_key`, `province_id`, `kind` (`""` if unbuilt), `name_key`, `name_han`, `maintenance` (`"upkept" | "permanent"`), `candidate_kinds: Array[Dictionary]` (each with `kind`, `name_key`, `name_han`, `max_stages`, `maintenance`, `stage1_cost`, `stage1_seasons`, `cost_breakdown`, `stage1_upkeep`, `upkeep_breakdown`, `lever_summary_key`, `perk_name`, `perk_desc`, `perk_breakdown`), `holder_id` (`""`, `"player:<id>"`, or `sect_id`), `holder_name`, `holder_kind` (`"unheld" | "player" | "sect"`), `is_own_sect_holder: bool`, `province_project_busy: bool`.
    - *Orthogonal State Axes:* `stage: int`, `max_stages: int` (`N_k`), `refinement: int` (`R`), `effective_stage: int`, `standing_state` (`"unbuilt" | "intact" | "unpaid" | "damaged"`), `unpaid_seasons: int`, `ruin_seasons: int` (`4`), `damaged_stage: int`, `work_phase` (`"idle" | "funding" | "building"`), `work_mode` (`"" | "stage" | "refinement" | "repair"`), `seasons_left: int`, `work_paused_unpaid: bool`.
    - *Shared Construction Pool & Patronage:* `target_cost: int`, `pool_lt: int`, `rem_lt: int`, `npc_alloc: int`, `est_seasons_left: int`, `player_pledged_total: int`, `player_pledged_stage: int`, `is_patron: bool`, `patron_needed_lt: int`, `patron_lt_abs: int` (`10000`), `patron_threshold_frac: float` (`0.25`), `min_pledge: int` (`100`), `player_linh_thach: int`, `player_st: float`, `gp_cp_per_lt: float` (`0.5`), `gp_st_lt_unit: int` (`1000`), `gp_st_cap_season: int` (`10`), `gp_st_raw_used: int`, `can_pledge: bool` (`false` when `holder_kind == "player"` in `ProvinceWindow`), `pledge_refusal_reason: String`, `can_start_work: bool` (`false` when `holder_kind == "player"` in `ProvinceWindow`), `start_work_modes: Array[Dictionary]` (`work_mode`, `target_cost`, `seasons`, `cost_breakdown`), `start_work_refusal_reason: String`.
    - *Levers, Perks, Upkeep & Visuals:* `lever_breakdowns: Array[Dictionary]`, `perk_unlocked: bool`, `perk_name: String` (`gp.kind.<key>.perk_name`), `perk_desc: String` (`gp.kind.<key>.perk_desc`), `perk_access_class` (`"passive" | "active"`), `perk_breakdown: Dictionary`, `upkeep_season: int`, `upkeep_cash: int`, `upkeep_kind: int`, `upkeep_breakdown: Dictionary`, `setback_breakdown: Dictionary`, `stage_sprite_key: String`, `has_custom_stage_art: bool`, `far_map_emblem_active: bool`.
  - **`GameQuery.great_project_access(s, place_id) -> Dictionary`** (for completed landmarks in `P3 Places`, `PlacePanel`, and target Craft/Breakthrough/Study/Trade previews). Required DTO fields:
    - `has_active_perk: bool`, `place_id`, `kind`, `perk_name: String` (`gp.kind.<key>.perk_name`), `perk_desc: String` (`gp.kind.<key>.perk_desc`), `perk_cadence` (`"per_use" | "per_season" | "yearly_array"`), `standing_state`, `perk_active: bool`, `access_status` (`"free_member" | "free_patron" | "free_unheld" | "free_honored" | "outsider_fee" | "refused_closed" | "refused_hostile"`), `access_fee: int`, `holder_id`, `holder_name`, `holder_openness: int` (`0..4`), `player_st: float`, `is_patron: bool`, `fee_breakdown: Dictionary`, `perk_breakdown: Dictionary`, `pass_enabled: bool`, `auto_paused: bool`, `auto_pause_reason: String`, `can_toggle: bool`, `toggle_refusal_reason: String`.
- **Frozen `DataRegistry` / `GameData` Single-Reader Rule (`ADR-0012`)**: Static map shape, building catalogue, Great Projects catalogue (`assets/data/great_projects.json`), stage manifest (`assets/map/places/stages/manifest.json`), and display knobs (`world_provinces.json`, `provinces.json`, `ui_hud.json:greybox.mortals_per_unit`) flow exclusively from frozen `DataRegistry` / `GameData` via `GameQuery`. **Zero direct `FileAccess` reads of `assets/data/*.json` or `manifest.json` in `ProvinceWindow` / `src/ui/`.**
- **Structured `Breakdown.to_dict().steps` (`ADR-0013` & `ADR-0005`)**: All formula tooltips (Population capacity F3, Production F4, Infrastructure/Usage/Access F6, Local Price, and Great Projects F1 Cost, F2 Upkeep, F3 Pool/Pace, F4 Levers/Perks, F5 Outsider Fee, F6 Setback/Repair) render strictly from structured **`Breakdown.to_dict().steps`** metadata (`lo`, `hi`, `bound_kind`, `clamped_side`, `pct`, `step_label`) formatted via `loc.fmt`. **Never call `Breakdown._fmt()`, `Breakdown.fmt()`, or couple to plain-text `Breakdown.lines()` in `src/ui/`.**
- **Persistence & Tick Budget (`ADR-0011` & `ADR-0014`)**: `WorldDB.TABLES["great_projects"]` and player seasonal standing-cap state (`gp_st_season`, `gp_st_raw_used`) persist in save snapshots (`ADR-0011`); `GameQuery.province_great_projects` reads only the province's sparse records (no full-world scans, respecting `ADR-0014`).
- **Update Frequency**: Read once on panel open, after every completed `BackgroundCall` job (`pledge_great_project`, `start_great_project_work`, `toggle_great_project_access`, `fund_building`, or End turn), and on `WindowHost` Back/Forward steps. Live Pledge Stepper previews compute purely from the already-fetched DTO (`<= 16 ms`). Never polls; never reads while `BackgroundCall` is active.

| Section / Element | Owning System | Empty / Null Handling |
|---|---|---|
| Name, `name_han`, gloss, biome mix, tiles, elevation, water, `art_order` | Provinces & Travel & Map (`#25`, `world_provinces.json`) | `"Unnamed land"`, `PlaceholderArt` if `art_order` yields no texture |
| Holder, Local Lord (Rule 2a great + vassal minor seat) | Sects & Missions (`#26`) + Provinces (`#25b`/`#48`) | Unheld: omits `"held by ..."`; no minor lord: omits `"Local lord"` |
| Land Qi summary (Rule 3a) | Travel & Map (`#25`) + Provinces (`#25b`/`#48`) | Omits variant tags if none; element shares always sum to `100%` |
| Population / Capacity, Development | Provinces (`provinces.md` F3) | Wilderness: `"—"` |
| Main Good, Secondary Goods, Production, Wild Shares | Provinces (`provinces.md` F1, F2, F4) & Trade Goods (`#45`) | `GameQuery.provinces()`/`province()` enrich `stats` with `main_good_item` (scoped strictly to `main_good` class), `main_good_item_name`, `main_good_icon`, `main_good_is_specialty`, `main_good_output`, `production_goods[]`, `own_goods[]`, `goods_by_class{}`, and `secondary_good_items[]` (top `<= 3` excluding `main_good_item`), caching `world_specialties` in `s._read_cache` by `state_revision`; fallback: `"no goods to speak of"`, `"No recorded output."`, or `"Ungathered wilderness"` when `d[w] > wild_hops` |
| Infrastructure, Usage, `infra_old`, Market Access | Provinces (`provinces.md` F6) | Wilderness: `"—"`; `usage == 0` → `100%` |
| Local Price per good | Regional Economy & Trade (`#43`) | Until RET Stage 6 populates `local_prices`: shows `"Market price (access 100%)"` or `"Local prices pending economy contract"` |
| Places list & `place_ids` | Travel & Map (`#25`) | `"No named places recorded in this province."` |
| **Great Project cards, stages, refinement, orthogonal states, Shared Construction Pool, Patron registry** | **Great Projects (`#49`, `WorldDB.TABLES["great_projects"]`)** + Sects (`#26`) + Regional Economy (`#43`) | `[]` (`0` eligible/founded places): hides `GREAT PROJECTS` sub-section (`0 px`); unbuilt eligible place shows candidate kinds & `○ Unbuilt`; `npc_alloc == 0` prints explicit pause/unheld cause |
| **Active Signature Landmark Perk Banner (access gate, F5 fee, per-season pass toggle, auto-pause state)** | **Great Projects (`#49`)** + Sects (`#26`, `St`/`O`/war) + Cave Abode (`#47`, Phase-2 home) | `has_active_perk == false` or `effective_stage < N_k`: banner omitted from `P3 Places` (passive landmarks show compact `"Passive Landmark — Free for All"` pill; uncompleted monuments show locked perk preview inside `P3 Works`) |
| Buildings, Slots, States, `prebuilt_density`, `orders` | Provinces (`#25b`/`#48`, `ADR-0008`) + Sects (`#26`) | `0` buildings shows empty slots only; empty `orders` hides `"Fund for your sect"` |
| Province States & Modifiers | Provinces (`#25b`/`#48`) + Event Engine (`#23`) | `"Normal"` state; `"No modifiers: ..."` text |

---

## Events Fired

All mutating actions route exclusively through `GameSession.run()` off-thread via `BackgroundCall` (`ADR-0006`):

| Trigger Control | Event / Action Emitted | Notes |
|---|---|---|
| Armed `Confirm in place` `[Confirm Pledge]` (`P3 Works` Great Project card; `holder_kind != "player"`) | `action_requested("pledge_great_project", [place_id, amount])` | Runs off-thread `BackgroundCall`; burns `amount` via `MoneyLedger.player_pay(..., "", amount, "burn_great_project")`, updates `pool_lt`, awards member-only `cp_gain` & capped `st_gain`, latches `patron_ids` if threshold met, flips `"funding" → "building"` if `rem_lt == 0`; refreshes panel + `P4 Reply strip` + `sfx_gp_pledge` |
| Armed `Confirm in place` `[Confirm]` on `[Commission Stage 1]` / `[Start Stage]` / `[Start Refinement]` / `[Open Repair]` (`P3 Works`; `holder_kind != "player"`) | `action_requested("start_great_project_work", [place_id, work_mode, kind])` | Runs off-thread `BackgroundCall` using canonical 3-arg signature `start_great_project_work(place_id: String, work_mode: String, kind: String = "")` (`work_mode ∈ {"stage", "refinement", "repair"}`; 3rd arg `kind` required when `work_mode == "stage"` on an unbuilt site, optional/`""` or `record.kind` on an existing monument); opens `work_phase = "funding"` with locked F1/F6 `target_cost` (`0` stones burned on open). *(Phase-2 own-ground Stage-1 founding uses `commission_own_great_project(project_kind)` exclusively from `AbodeScreen`.)* |
| `[Open Abode Monument ›]` link (`P3 Works` Great Project card when `holder_kind == "player"`) | `open_abode_monument_requested()` *(UI-only navigation signal — `null` `GameSession` mutation)* | Opens `AbodeScreen` (`FullScreenHost`) scrolled to `Monument` (`jump_to("monument")`), keeping `AbodeScreen` the single authoritative mutator for Phase-2 own-ground monuments |
| Opt-in Season / Yearly Pass toggle (`P3 Places` Active Landmark Perk Banner; armed with `Confirm in place` when `enabled == true` and `fee > 0`) | `action_requested("toggle_great_project_access", [place_id, enabled])` | Runs off-thread `BackgroundCall`; toggles continuous outsider pass (`tu_linh_dai_tran`, `linh_dien`, `thuong_hoi_quan`, `tang_kinh_cac`), routing paid fees via conserved transfer `MoneyLedger.player_pay(..., "sect:" + holder_id, fee, "great_project_fee")`; auto-pauses with zero debt on departure/shortfall/hostility/unpaid |
| Great Project card receives focus / selection (`P3 Works`) | `great_project_card_focused(place_id)` *(UI-local signal — `null` `GameSession` mutation)* | Highlights the monument's place marker on the live right map; zero `WorldDB` mutation |
| Great Project `[⌖]` Map Focus button (`P3 Works`) | `great_project_camera_jump(place_id)` *(UI-local map camera signal — `null` `GameSession` mutation)* | Pans the live right map (`motion_fast = 150 ms`; `0 ms` RM) to centre the monument's place tile; zero `WorldDB` mutation |
| Known Place `LinkButton` (`P3 Places` or Great Project card) | `open_requested("place", place_id, "")` | Pushes `WindowHost` history step to `PlacePanel` |
| `OpenWorldEconomyBtn`, `TradeGoodRow_<gid>`, or `SecondaryGoodBtn_<sid>` (`P3 Economy`) | `open_requested("economy", market_id, main_item_id)` or `open_requested("economy", "good:" + gid, "")` | Pushes `WindowHost` history step to `EconomyWindow` focused on the target good or regional market; zero `WorldDB` mutation |
| Armed `Confirm in place` `[Confirm]` on `Fund` (`P3 Works` ordinary buildings) | `action_requested("fund_building", [Provinces.rid(province_id), kind])` | Runs off-thread `BackgroundCall`; takes effect at next season's province step (`ADR-0008` D4) |
| Section Jump buttons (`Overview..Modifiers`) | `null` (UI-local scroll & active-button update) | Zero `GameSession` / `WorldDB` mutation |
| Stat tile / Breakdown / Modifier tooltip open | `null` (UI-local `TooltipLayer` read of snapshot) | Zero `GameSession` / `WorldDB` mutation |
| Z4 Development / Goods map mode toggles | `null` (UI-local map overlay state) | Zero `GameSession` / `WorldDB` mutation |

---

## Transitions & Animations

- **`WindowHost` panel open / close**: Heavy rosewood settle (`120 ms` fade + `2 px` settle open; `80 ms` close; `motion_fast <= 150 ms` ceiling, `interaction-patterns.md` Animation Standards).
- **`P4 Reply strip`**: Slides up over `motion_fast` (`150 ms`).
- **Inline Pledge Stepper & Commission Kind Picker expand / collapse**: Expands cleanly in place over `motion_fast` (`150 ms`; zero layout jump outside `P3 Works`).
- **Shared Construction Pool `Progress bar` fill update**: Eases over `120 ms` after a confirmed pledge (instant `0 ms` on initial panel open so dense info panels never animate on open).
- **Patron cinnabar seal stamp arrival**: Single `120 ms` settle when Patron status first latches (zero looping glow/pulse; strictly `<= 3 flashes/s`).
- **`great_project_camera_jump` map pan**: Smooth `motion_fast` (`150 ms`) ease to target place tile.
- **Z4 Map modes (Development / Goods)**: Cross-fade over `motion_fast` (`150 ms`).
- **Audio Cue Hooks (`great-projects.md` Visual/Audio Requirements, Audio `#38` — never audio-only)**:
  - `sfx_gp_pledge`: spirit-stone chime + brush seal stamp on confirmed pledge (visual backup: `P4 Reply strip`, pool bar fill, Patron seal).
  - `sfx_gp_stage_complete`: stone-and-bell chord on stage finish / guqin + bronze bell on Stage `N_k` completion (visual backup: near-map sprite swap, far-map emblem, Chronicle news).
  - `sfx_gp_setback`: low drum + cracking stone on war/tide setback or unpaid decay (visual backup: `Damaged` / `Unpaid` state pills + Chronicle news).
- **Reduced Motion (`ADR-0010`)**: All transitions, eases, map pans, and seal settles above run in **`0 ms`** (instant, static) when either the in-game Reduced Motion setting is ON **or** `DisplayServer.accessibility_should_reduce_animation() == 1` (strict `== 1` check, never GDScript truthiness).

---

## Input Method Completeness Checklist

- [x] **Keyboard**: `V` opens province at map centre **only when map focus is on open land** (no focused person, bubble, place, or far-map Great Project emblem; `V` on a focused person keeps person-verbs); `Tab`/`Shift+Tab`, `F6`, `Home`/`End`, `Up`/`Down`/`PgUp`/`PgDn`, `Enter`/`Space`, `Q`/`F2`, `Alt+←/→`, `Esc` reach every stat tile, section jump, place link, Active Landmark Perk toggle, Great Project card (`[Open Abode Monument ›]` when `holder_kind == "player"`), inline Pledge Stepper (`←/→` `±100` LT, `Shift+←/→` `10×` `±1,000` LT, preset chips, Cancel-first `Confirm in place`, `Esc` 5-step unwind), Commission picker, and ordinary `[Fund]` confirm.
- [x] **Mouse**: Open-land click, far-map emblem click, and sect-held/unheld Chronicle news link open the panel; all tiles, jumps, links, `[⌖]` camera jump, `[Open Abode Monument ›]`, `[Pledge]` stepper/presets, `[Commission/Start Work]`, Season Pass toggle, and `[Fund]` buttons clickable; every derived number hoverable; Mouse 4/5 step history.
- [x] **Gamepad (Partial)**: Map `Y` opens province at cursor **only when map focus is on open land** (no focused person, bubble, place, or far-map Great Project emblem; `Y` on any focused entity/emblem/control opens its locked `TooltipLayer` card); `D-pad` focus across every card, preset chip, and button; `A` activates controls and enters/exits Pledge `SpinBox` edit mode (`D-pad ←/→` fine `±100` LT, `D-pad ↑/↓` `10×` `±1,000` LT); `B` runs the 5-step `EscRouter` unwind; `Y` opens locked `Breakdown` tooltips; `LT`/`RT` step Section Jumps (`LB`/`RB` untouched for HUD window buttons). Zero analog-stick precision required.
- [x] **No hover-only information**: `Q`, `F2`, and Gamepad `Y` open every formula `Breakdown` tooltip (F1–F6); every orthogonal standing/work state, Patron status, access gate, auto-pause disclosure, and `ADR-0008` D4/D7 note is visible without hovering.

---

## Accessibility

Committed tier: **Standard + Reduced Motion + AccessKit menu/panel screen-reader support** (`design/accessibility-requirements.md`).

- **Typography & Hit-Target Sizing**: Follows the committed `design/art/art-bible.md` §7.11 recommended type scale (`11 / 12 / 14 / 16 / 18 / 22 / 28 px` — body typically `14–16 px`, secondary/tooltip detail `14 px`, micro-labels/badges `11–14 px`, headings `18–28 px`; **no hard minimum font-size floor** per 2026-12-01 user decision in `design/accessibility-requirements.md`, governed by `>= 4.5:1` text contrast, visual review at `1280×720` and `1920×1080`, and `75%–150%` `UiScale` + automatic scaling above `1080p`). Interactive hit targets remain **`>= 32 × 32` layout px** (`>= 24 × 24` screen px at `75%` scale), including every Pledge Stepper `−`/`+` button, preset chip, `[⌖]` jump button, and toggle; lock icons `>= 16 px`.
- **Binding Contrast Targets**:
  - Ink-on-parchment (`#2B2118` on `Illustrated.PAPER` `#E3D4AE`–`#D8C7A0`) and bone-on-rosewood / dark `State pill` plates (`#E8D9B5` on `#2A1A12`, `#84191B`, `#14523B`, `#1F4580`, `#5E4316`): **`>= 4.5:1`** (WCAG AA; dark `State pill`s achieve `>= 6.5:1`).
  - On-parchment amber warnings (`Under-connected`, non-severe `over cap`, standing cap warning, auto-pause `Inline warning banner`): strictly **`#6E4600`** (`>= 4.5:1` on parchment; never `#E0A040` or `#C9A25A` on parchment).
  - Non-text graphics (Access gauge, recessed `#1B120C` Shared Construction Pool trough & fill, Patron threshold notch, stage pips `●`/`◈`/`◌`/`○`, double focus rings, map mode symbols): **`>= 3:1`** (WCAG SC 1.4.11).
- **Visible Non-Color Backups (without hovering)**:
  - Access gauge pairs numeric `%` with status glyph (`✓` `>= 80%`, `⚠` `< 70%`) and text (`Under-connected`).
  - Great Project orthogonal states always pair distinct icons/shapes + explicit words: `○ Unbuilt`, `✓ Intact`, `⚠ Unpaid (X/4)`, `✗ Damaged (Stage S cracked)`, `Funding Stage S / Refinement +R / Repair`, `Building (X ssns left)`, `Upkept` vs `Permanent`, `★ Patron`, and stage pips `●`/`◈`/`◌`/`○` + `"Stage S / N_k"`.
  - Active Signature Landmark Perk access status always pairs glyph + explicit text (`✓ Free — Member`, `★ Free — Patron`, `✓ Free — Unheld`, `✓ Free — Honored`, `◈ Outsider Fee: X LT`, `✗ Refused — Closed`, `✗ Refused — Hostile / War`).
  - Over-Cap (`over cap` badge + `N / slots`), Building States, Province States, and Development/Goods map modes (`AC-PV-26`) remain 100% readable under Coblis red-green simulation without colour alone.
- **Godot 4.7.1 AccessKit, Live Regions & Busy Guard (`ADR-0005` / `ADR-0010`)**:
  - Set `Control.accessibility_live` strictly using **`AccessibilityServer.LIVE_POLITE`** (section jump confirmation, inline Pledge Stepper expanded/collapsed, pledge confirmed `"Pledged <amount> LT to <Project>; pool now <pool> of <target>"`, **Patron status earned** `"Patron status earned for <Project> at <Place> — free active perk access unlocked"`, Season Pass enabled/disabled, `P4 Reply strip` success) and **`AccessibilityServer.LIVE_ASSERTIVE`** (`Refusal note`, armed Cancel-first `Confirm in place`, `Look-only lock` notices, auto-paused Season Pass warning, job errors) — **never** removed `DisplayServer.AccessibilityLiveMode`.
  - Compare OS queries strictly against `== 1`: `DisplayServer.accessibility_should_reduce_animation() == 1`, `DisplayServer.accessibility_should_increase_contrast() == 1`, `DisplayServer.accessibility_screen_reader_active() == 1`.
  - `TooltipLayer.busy` is a host-owned **`Callable`** wired by `MapScreen` (`ProvinceWindow` never assigns a `bool` to `TooltipLayer.busy`).
  - **Accessible Names:** Hero painting is decorative (skipped by screen reader; cartouche & title carry all text); stat tiles expose `"<Full Label> <Value>"` (never `"Dev."`); section jump buttons expose `"Jump to <Section>, selected"`; Great Project stage strip exposes `"Great Gathering Array, Stage 4 of 5, Intact, Funding Stage 5"`; pool bar exposes `PROGRESS_BAR` role `"Shared Construction Pool, 420,000 of 702,768 spirit stones, 60 percent"`; preset chips expose `"Set pledge to Patron threshold, 6,000 spirit stones"`; disabled/locked controls stay focusable (`FOCUS_ALL`) so screen readers announce their exact lock or refusal reason.

---

## Localization Considerations

- **100% Dependency-Injected `Loc` / `LocaleFormat` (`ADR-0010`)**: All strings, plurals, building/good/state names, Great Project names (EN + Hán-Việt), stage titles, perk descriptions, refusal reasons, Chronicle news templates (`history.great_project_*` with typed `text_params`), and numeric readouts route through **`loc.t()`**, **`loc.tn()`**, **`loc.resolve_data()`**, and **`loc.fmt.*`**. **Bare `tr()`, `tr_n()`, `TranslationServer.translate()`, and manual comma formatting in `ProvinceWindow.people()` are forbidden in `src/ui/`** *(tracked build migration in OQ 2)*. Mid-save locale switching (`vi ↔ en ↔ zh_CN`, `AC-GP-25`) re-renders every Great Project label, refusal, and Chronicle entry with zero raw keys.
- **Great Projects `loc.t` Key Namespaces (`ADR-0010`)**:
  - **Shared domain keys** (canonical across `province-panel.md`, `hud.md`, and `abode-screen.md`): `gp.kind.<key>.{name, name_han, stage.<n>, perk_name, perk_desc}`, `gp.state.{unbuilt, intact, unpaid, damaged}`, `gp.work.{idle, funding, building, stage, refinement, repair}`, `gp.maintenance.{permanent, upkept}`, `gp.access.{free_member, free_patron, free_unheld, free_honored, outsider_fee, refused_closed, refused_hostile}`, `gp.refusal.{below_min_pledge, exceeds_remaining, insufficient_stones, hostile_or_war, sect_closed, province_project_busy, look_only_lock, away, ineligible_terrain, grade_or_density_low}`, `history.great_project_{founded, stage, completed, refined, setback, repaired, decayed}`.
  - **Screen-specific chrome copy (`ProvinceWindow` only)**: `ui.province.gp.*` (slot disclosure `ui.province.gp.slot_note`, Patron tracker/callout `ui.province.gp.patron.*`, inline Pledge Stepper chrome `ui.province.gp.pledge.*`, work-order chrome `ui.province.gp.work_start.*`, Phase-2 own-ground link `ui.province.gp.open_abode_monument`, auto-pause disclosure/banner `ui.province.gp.access.auto_pause_*`, D4 lag & D7 priority notes `ui.province.gp.lag_note` / `ui.province.gp.upkeep_priority_note`).
- **Locale-Aware Number Formatting**: `mortals_per_unit` (`1,000`), spirit-stone pool amounts (`pool_lt`, `target_cost`, `npc_alloc`, `upkeep_season`, `access_fee`), and standing deltas format exclusively through `loc.fmt.integer()`, `loc.fmt.stones()`, and `loc.fmt.decimal()` (e.g., `"702,768"` in `en`, `"702.768"` in `vi`, never hardcoded `","`).
- **Vietnamese Double-Diacritic & CJK Line Height (`ADR-0010`)**: Enforce `1.35 <= effective_line_height / px <= 1.55` and `rendered_glyph_bbox_h <= effective_line_height` across banner cartouche, stat tiles, Great Project cards, `State pill`s, and Active Landmark Perk Banners (using `Cormorant Garamond` / `Literata` + bundled OFL CJK subset for `zh_CN`).
- **IME Guard**: `InputGuards.is_text_input_active()` (`if DisplayServer.has_feature(DisplayServer.FEATURE_IME):`) prevents `V`/`Q` firing while typing in the Pledge Stepper `SpinBox` or any search/input elsewhere.
- **`+40%` `en_PSEUDO` (`««...»»`) Layout-Critical Text Budget**:

| Layout-Critical Element | EN Max Chars | VI Max Chars | `zh_CN` Max Chars | `+40%` `en_PSEUDO` Budget | Overflow Behavior |
|---|---:|---:|---:|---:|---|
| Banner title (`P1`) & `name_han · gloss` (`P2`) | 32 | 38 | 18 | 45 | Wraps up to 2 lines in cartouche |
| Banner subline (`kind · region · holder`) | 52 | 64 | 28 | 73 | `AUTOWRAP_WORD_SMART` inside cartouche |
| 4 Stat Tile labels & values | 14 / 16 | 18 / 20 | 8 / 12 | 20 / 22 | Label wraps; value keeps tabular numbers unclipped |
| 5 Section Jump buttons | 10 | 14 | 6 | 14 | `HFlow` wrap to 2 rows if needed at `1280×720` + `+40%` |
| **Great Project card title (EN + Hán-Việt)** | 44 | 48 | 22 | 62 | `AUTOWRAP_WORD_SMART` up to 2 lines; never truncates Hán-Việt |
| **Dedicated monument slot disclosure** | 68 | 82 | 34 | 95 | Full-width `AUTOWRAP_WORD_SMART` inside `P3 Works` |
| **Maintenance / Patron / Orthogonal `State pill`s** | 24 | 30 | 14 | 34 | `HFlowContainer` wraps pills cleanly onto next row |
| **Pool Progress Bar & Patron tracker lines** | 46 | 56 | 24 | 64 | Tabular numerals (`pool_lt / target_cost`) stay unclipped; label wraps |
| **Inline Pledge Preset chips (`Min`, `Patron`, `25%`, `50%`, `Finish Stage`)** | 14 | 18 | 8 | 20 | `HFlowContainer` wraps chips onto 2 rows at `1280×720` + `+40%` |
| **Pledge Live Preview & `Confirm in place` prompt** | 72 | 88 | 36 | 101 | Multi-line `AUTOWRAP_WORD_SMART`; `[● Cancel]` & `[Confirm Pledge]` wrap cleanly if needed |
| **Active Landmark Perk access pill & Season Pass toggle** | 38 | 46 | 20 | 53 | Pill wraps in `HFlowContainer`; toggle button grows/wraps cleanly |
| **Auto-pause disclosure & `ADR-0008` D4 lag line** | 96 | 116 | 48 | 134 | Full-width `AUTOWRAP_WORD_SMART` inside card/banner |
| Building name + `×N` + state badge | 26 | 32 | 16 | 36 | `HFlow` wraps cleanly inside building card |
| `Fund` / `too costly` button | 12 | 16 | 8 | 17 | Expands width cleanly inside order row |
| Province State badges (`Under-connected`, etc.) | 16 | 20 | 10 | 22 | `HFlow` wraps cleanly in Modifiers inset |

---

## Acceptance Criteria

### Base Province Panel Criteria
- [ ] `[GdUnit]` **Pure-peek & `ADR-0008` / `ADR-0012` compliance**: `GameQuery.province(s, id)` and `GameQuery.province_orders(s, id)` read live `WorldDB` `"provinces"` records and frozen `DataRegistry`/`GameData` without modifying `to_dict()` or `session.rng`; static scan verifies zero `WorldDB` references and zero direct `FileAccess` reads of `assets/data/*.json` in `province_window.gd`.
- [ ] `[GdUnit]` **Settlement, Gathered Wilderness & Ungathered Wilderness**: Settlement view populates mortals (`1 unit = 1,000`), dev, access `%`, main/secondary goods, wild share, `infra_old`, Rule 2a great + vassal minor local lord, and Rule 3a land qi; gathered wilderness (`d <= 6`) shows `"Passed on to:"` shares; ungathered wilderness (`d > 6`, `AC-PV-14`) shows `"Ungathered wilderness"` and `0` outpost staff.
- [ ] `[GdUnit]` **Uncapped buildings, states, over-cap & one-season lag**: Level `> 5` renders `5` pips + `"+(lv-5)"`; identical buildings group with `×N`; `buildings > slots` displays `over cap` badge; `Planned`, `Under construction`, `Unpaid`, and `Ruined` badges render in words; `prebuilt_density` (`"the ground's own works"`) renders without using a slot; Works orders disclose `ADR-0008` D4 one-season lag and D7 upkeep priority in tooltips.
- [ ] `[GdUnit]` **`fund_building` `Confirm in place`, `Look-only lock` & Error handling**: First press on `[Fund]` arms `Confirm in place` (initial focus `[Cancel]`, emits nothing, never times out); `[Confirm]` emits `action_requested("fund_building", [Provinces.rid(id), kind])`; `[Cancel]`/`Esc` disarms cleanly. Under any `pending_blocker().kind != "none"`, `[Fund]` locks with themed `LockBadge`; non-`Dictionary` / `{ok: false}` job prints recovery message in `P4 Reply strip` (`LIVE_ASSERTIVE`) with zero mutation.
- [ ] `[GdUnit]` **`ADR-0013` & `ADR-0005` compliance**: Formula tooltips render from structured `Breakdown.to_dict().steps` via `loc.fmt` (zero calls to `Breakdown._fmt()`, `Breakdown.fmt()`, or `Breakdown.lines()`); `ProvinceWindow` never assigns a `bool` to `TooltipLayer.busy` (host-owned `Callable`); live regions use `AccessibilityServer.LIVE_POLITE` / `LIVE_ASSERTIVE` (zero `DisplayServer.AccessibilityLiveMode`); OS reduced-motion checks use `== 1`.
- [ ] `[GdUnit]` **`PlaceholderArt` & Stale ID**: A province with no place catalogue painting builds `PlaceholderArt` in `Banner` (`shows_placeholder() == true`, never hidden or map-crop stand-in); an invalid/empty `{}` view displays `"This province record is unavailable."` with functional `<` / `>` history arrows.
- [ ] `[GdUnit]` **`ADR-0010` Localization**: Static scan & test verify `province_window.gd` routes all text and numbers (incl. `mortals_per_unit`) through dependency-injected `loc.t()` / `loc.tn()` / `loc.resolve_data()` / `loc.fmt.*` with zero bare `tr()`, `TranslationServer.translate()`, or hardcoded comma formatting.
- [ ] `[GdUnit]` **Performance**: Opening `ProvinceWindow` (read + build on heaviest settlement fixture including active Great Project card and Active Landmark Perk Banner) completes in `< 50 ms`.

### Great Projects (`#49`) Amendment Criteria (`AC-PP-GP-01`..`AC-PP-GP-08`, synced to `AC-GP-24`/`25`)
- [ ] **AC-PP-GP-01** `[GdUnit]` **Pure-peek DTO boundary, dedicated slot separation & non-eligible hiding**: **GIVEN** a settlement province at `6 / 6` full ordinary building slots hosting an eligible Great Project AND a second province with `0` eligible Great Project places, **WHEN** `ProvinceWindow` opens on each via `GameQuery.province_great_projects(s, province_id)` and `GameQuery.great_project_access(s, place_id)`, **THEN** the first renders its Great Project card strictly **above** ordinary building slots with the explicit text `"Uses dedicated monument slot — does not count against building slots"`, the second hides the `GREAT PROJECTS` sub-section at `0 px`, `WorldDB` snapshot and `session.rng` remain byte-identical before/after open, and static scans confirm zero `WorldDB`, `FileAccess`, or `Breakdown.lines()` calls in `src/ui/`.
- [ ] **AC-PP-GP-02** `[GdUnit]` **Year-0 landmark card anatomy, orthogonal badges & `Breakdown` tooltips (`AC-GP-24`)**: **GIVEN** `ProvinceWindow` opened on `continent_id 39` (*Tử Điện Thành*, Year-0 `tu_linh_dai_tran` Stage `4/5`, `standing_state = "intact"`, `work_phase = "funding"` Stage `5`, plus a refined `R = 2` test fixture), **WHEN** inspecting `P3 Works`, **THEN** the card renders engine-drawn EN + Hán-Việt title, clickable Place link + `[⌖]` jump button, `Upkept` pill, `4/5` stage pips (and `+2` refinement pill on the `R = 2` fixture), orthogonal `Intact` and `Funding Stage 5` pills, locked Stage-5 Signature Perk preview (live scaling on `Stage 5/5 +2`), seasonal upkeep with `ADR-0008` D7 last-priority tooltip, `ADR-0008` D4 1-season lag note, and `TooltipLayer` `Breakdown.to_dict().steps` tooltips on every derived number, opening in `< 50 ms`.
- [ ] **AC-PP-GP-03** `[GdUnit]` **Inline Pledge Stepper clamping, presets, live preview & Cancel-first `Confirm in place` (`AC-GP-24`)**: **GIVEN** an active `Funding` pool (`target_cost = 72,600`, `pool_lt = 0`, `rem_lt = 72,600`) and a player with `15,000` LT (`St = 20`, `gp_st_raw_used = 0`), **WHEN** the player opens `[Pledge]` inside the card, tests `[Min]` (`100`), `[Patron]` (`10,000`), `[25%]` (`15,000` clamped to purse), `[Finish Stage]` (disabled with shortfall), and arms `[Pledge 10,000 LT]`, **THEN** the live preview displays `−10,000 LT` (`burn_great_project`), `+5,000` CP for a member vs **`0 — non-member`** for a non-member, `+8.0` standing with `"0 / 10 raw pts used"`, and `"Grants Patron Status ✓"`; arming `Confirm in place` places initial focus strictly on **`[● Cancel]`** (never `[Confirm Pledge]`), emits zero actions until `[Confirm Pledge]` is pressed, then emits `action_requested("pledge_great_project", [place_id, 10000])`; pressing `Esc` unwinds `SpinBox` blur → tooltip → armed confirm → collapsed stepper before closing `ProvinceWindow`. When `rem_lt = 50 < 100`, stepper clamps cleanly to `[50, 50]` and accepts exact `50` LT.
- [ ] **AC-PP-GP-04** `[GdUnit]` **Refusals, `Look-only lock`, Commission / Start Work & Phase-2 Own-Ground Read-Only Contract (`AC-GP-24`)**: **GIVEN** a `ProvinceWindow` under (a) `pending_blocker().kind != "none"`, (b) `St = -30` or war (`hostile_or_war`), (c) a second idle eligible place in a province where another Great Project has `work_phase != "idle"` (`province_project_busy`), (d) an Elder+ player on an idle unbuilt eligible sect site (`holder_kind == "sect"`), and (e) a Phase-2 own-ground monument (`holder_kind == "player"`, both at home and while `Away`), **WHEN** inspecting and interacting with `P3 Works`, **THEN** (a) disables `[Pledge]`, `[Commission]`, and Season Pass toggles with themed `LockBadge` (`GameWindow.lock_badge()`, zero raw OS emoji `🔒`) while keeping reading/tooltips live; (b)–(c) surface exact refusal messages (`gp.refusal.hostile_or_war`, `gp.refusal.province_project_busy`) with zero mutation; (d) opens the inline candidate kind picker with locked F1 cost/duration preview, arms Cancel-first `Confirm in place`, and emits the canonical 3-arg `action_requested("start_great_project_work", [place_id, "stage", kind])` (and `[place_id, "refinement", record.kind]` / `[place_id, "repair", record.kind]` or `""` on completed / damaged fixtures); and (e) renders the Phase-2 own-ground card strictly **read-only** (hiding `[Patron]`, `"Patron in"`, CP/Standing, `[Pledge]`, `[Commission]`, `[Start Work]`) and shows **`[Open Abode Monument ›]`** emitting `open_abode_monument_requested()` to `AbodeScreen` (`jump_to("monument")`), ensuring zero remote `Away`-lock bypass.
- [ ] **AC-PP-GP-05** `[GdUnit]` **Orthogonal edge states & deep-link arrival**: **GIVEN** (a) an Upkept monument in `standing_state = "unpaid"` (`2/4`) with an active `work_phase = "funding"` (`pool_lt = 25,000`) or `"building"` (`seasons_left = 3`), (b) a Permanent monument in `standing_state = "damaged"` (`damaged_stage = 3`), (c) wilderness unheld `Place 181` (*Phụ Tinh Phong*, `v600`) with a `1/1` outpost, and (d) clicking a `great_project_completed` Chronicle link, Season Summary line, news banner, or Z1a alert (both for a sect-held/unheld landmark `holder_kind != "player"` and for a Phase-2 own-ground monument `holder_kind == "player"`), **THEN** (a) renders `⚠ Unpaid (2/4)`, pauses standing levers & NPC pace while visibly preserving `pool_lt = 25,000` / `seasons_left = 3`; (b) renders `✗ Damaged (Stage 3 cracked)` with cracked pip `◈`, effective stage `2`, and `50%` F6 repair preview; (c) renders `"Unheld Ancient Landmark"`, `Permanent`, and `✓ Free — Unheld` without colliding with `wild_slots = 1`; and (d) for `holder_kind != "player"`, glides the map camera to `place_id` (`region_zoom_px`) and opens `ProvinceWindow` scrolled directly to `P3 Works` focusing the named card, whereas for `holder_kind == "player"`, opens `AbodeScreen` scrolled directly to `Monument` (`jump_to("monument")`).
- [ ] **AC-PP-GP-06** `[GdUnit]` **Active Signature Landmark Perk Banner & Standing+Openness access gates**: **GIVEN** completed intact landmarks queried via `GameQuery.great_project_access(s, place_id)` across all 7 access states (`Free — Member`, `Free — Patron` bypassing `O == 0`, `Free — Unheld`, `Free — Honored`, `Outsider Fee: X LT` at `O = 2, St = 0` & `50%` Friendly at `St = 50`, `Refused — Closed` at `O = 0` for non-Patron, and `Refused — Hostile / War` overriding Patron at `St = -30`), **WHEN** viewing `P3 Places` (and toggling a continuous Season Pass on `thuong_hoi_quan` / `tang_kinh_cac` / `linh_dien` / `tu_linh_dai_tran` or checking per-use `dan_lo` / `tinh_that`), **THEN** the exact access pill and F5 `Breakdown` render without colour alone, enabling a paid (`fee > 0`) Season Pass arms Cancel-first `Confirm in place` before emitting `toggle_great_project_access(place_id, true)`, the auto-pause zero-debt disclosure is always visible (with amber `⚠` banner when `auto_paused == true`), and per-use landmarks surface their perk `Breakdown` and fee inline inside Craft/Breakthrough previews.
- [ ] **AC-PP-GP-07** `[GdUnit]` **Mid-save locale switching (`vi ↔ en ↔ zh_CN`, `AC-GP-25`) & `+40%` `en_PSEUDO`**: **GIVEN** an active life with funding, completed, unpaid, and damaged Great Projects plus logged `great_project_*` Chronicle entries, **WHEN** switching locale mid-save across `vi`, `en`, `zh_CN`, and `en_PSEUDO` (`+40%`), **THEN** every Great Project card title (EN + Hán-Việt), state pill, pool number, refusal message, Active Perk Banner, and Chronicle entry re-renders via dependency-injected `loc.t()` / `loc.fmt.*` with zero raw key strings, zero `tr()`/`TranslationServer.translate()`, and zero clipped text or horizontal scroll.
- [ ] **AC-PP-GP-08** `[Screenshot + Manual]` **Resolutions, `UiScale`, Accessibility, Coblis & Input Completeness**: **GIVEN** screenshots captured at `1280×720` (compact) and `1920×1080` across `75%`, `100%`, and `150%` `UiScale` (retained in `production/qa/evidence/`) showing (i) settlement with Great Project card (expanded Pledge Stepper + armed Cancel-first `Confirm in place`), over-cap ordinary buildings, and Active Landmark Perk Banner, (ii) `Unpaid (3/4)` + `Damaged` pills, (iii) wilderness `Place 181` with `PlaceholderArt` banner, and (iv) `en_PSEUDO` (`+40%`) & `vi` locales + Z4 Map Modes (`AC-PV-26`), **THEN** all views hold `33%` panel width with zero horizontal scroll, zero clipping, `>= 4.5:1` text contrast (`#6E4600` amber-on-parchment) and `>= 3:1` non-text contrast, Vietnamese `1.35–1.55×` line height, full Coblis red-green readability without colour alone, `0 ms` Reduced Motion (`in-game` & OS `== 1`), complete keyboard-only / mouse-only / Gamepad Partial traversal (`D-pad` + `A` stepper edit + `B` 5-step unwind + `LT`/`RT` section jumps), and NVDA AccessKit verification of `LIVE_POLITE` (pledge confirmed, Patron earned, pass toggled) and `LIVE_ASSERTIVE` (armed confirm, refusals, auto-pause, `Look-only lock`).

### Trade Goods & Goods Map Mode Sync (`2026-12-04`)
- [ ] **AC-PP-TG-01** `[GdUnit]` **Class-scoped `main_good_item`, Economy production rows & World Economy deep-links (`economy_query_test.gd`, `ui_trade_goods_views_test.gd`)**: `Stat_main_good` resolves `main_good_item` strictly within `main_good` class (`B1`), displays backgroundless trade-good icon + `_main_good_tooltip`; `P3 Economy` renders descending-sorted `ClassProdCard_<cid>` cards (with `class_<id>.png` icon, `LocaleFormat + LT`), `>= 32 px` clickable `TradeGoodRow_<gid>` rows & `SecondaryGoodBtn_<sid>` chips (owning `TooltipLayer` metadata solely on interactive `Button`s, `RosewoodTheme.focus_ring`, emitting `open_requested("economy", "good:" + gid, "")`), and `OpenWorldEconomyBtn` (`>= 32 px`, emitting `open_requested("economy", market_id, main_item_id)`).
- [ ] **AC-PP-TG-02** `[GdUnit + Screenshot]` **Goods Map Mode cached draw plan, specialty pip & far-zoom hover tooltip (`ui_trade_goods_views_test.gd`)**: `MapView.MODE_GOODS` caches `goods_icon_draw_plan()` with zero rebuilds on stationary redraws (`goods_plan_rebuild_count()` invariant until pan/zoom/data change), stamps backgroundless cutouts + antique-gold/ivory specialty diamond pip, populates Z4 `LegendClassIcon` legend, and surfaces `goods_hover_tooltip(prov)` at both far and near zoom.

---

## Open Questions & Tracked Build Follow-Ups

*(Decided 2026-11-24 and promoted into the main spec above: Development is a display-only summary; Population displays as mortals at `1 unit = 1,000` rounded to hundreds; Development and Goods map modes stay as built. Decided 2026-12-01 in `design/art/art-bible.md` §7.11 and `design/accessibility-requirements.md`: retired the hard 14/16 px font-size floor in favour of the §7.11 recommended type scale + `>= 4.5:1` contrast + `75%–150%` `UiScale`.)*

1. **Local price per good (`provinces.md` Rule 3 & `AC-PV-04`)**: UI slot and null-handling fallback are defined in `Economy` above; exact local price + market delta values populate automatically once Regional Economy & Trade (`#43`) Stage 6 writes `local_prices` into the province contract.
2. **Tracked code follow-ups in `src/ui/windows/province_window.gd`**:
   - Wire **`Confirm in place`** on `[Fund]` buttons (currently emits `fund_building` on first click at `province_window.gd:707`) and implement the `P3 Works` Great Project Card, Inline Pledge Stepper, Commission picker, and `P3 Places` Active Signature Landmark Perk Banner per this spec.
   - Align compact/card/badge typography with `design/art/art-bible.md` §7.11 recommended type scale (`14–16 px` body, `11–14 px` micro-labels/badges, `>= 4.5:1` contrast, `>= 32 × 32` layout px hit targets) and upgrade `GameWindow.lock_badge()` to themed `loc.t()` bone-on-rosewood (zero raw OS emoji `🔒`).
   - Migrate `tr()`, `TranslationServer.translate()`, and manual comma formatting in `people()` to dependency-injected `loc.t()` / `loc.fmt.*` (`ADR-0010`), and bind structured `Breakdown.to_dict().steps` tooltips (`ADR-0013`).
3. **Companion UX Specs for System `#49` (amended & synced 2026-12-02 per `great-projects.md` Open Question 3; pending Round 2 `/ux-review`)**:
   - `design/ux/hud.md`: amended with far-map monochrome inked landmark emblem layering & hover priority (element 36), near-map staged miniature swap & fallback stage pill (element 37), and `holder_kind`-aware Chronicle/Season Summary/Z1a alert jump routing.
   - `design/ux/abode-screen.md`: amended with Phase-2 player own-ground monument slot (single authoritative mutator for `holder_kind == "player"`, Grade `>= 4` & `seat_density >= 1.5` or founded minor sect seat, Rule 12 grade-drop parity, Earth-discounted upkeep, and `Tụ Linh Trận` Layer-1 yearly upkeep reduction).
