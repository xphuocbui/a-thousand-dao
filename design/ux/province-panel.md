# UX Spec: Province Panel

> **Status**: **Approved 2026-11-30** (independent Round 2 /ux-review: 0 blockers; synced to M0/M1/M2 decisions)
> **Author**: Claude (`ux-designer` role)
> **Last Updated**: 2026-11-30
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial (`design/ux/hud.md` Platform Adaptation), touch None
> **Accessibility Tier**: Standard + Reduced Motion + AccessKit menu/panel screen-reader support (`design/accessibility-requirements.md`)
> **Template**: UX Spec (Phase 3A)
> **Related ADRs**: `ADR-0005`, `ADR-0006`, `ADR-0008`, `ADR-0010`, `ADR-0012`, `ADR-0013`
> **GDDs read**: `design/gdd/provinces.md` (Rules 1–14, 2a, 3a, Formulas F1–F6, States, `AC-PV-04..29`), `design/ux/hud.md` (Z4 map modes, Z6 panels, focus return, `EscRouter`), `design/gdd/regional-economy-and-trade.md` (local price & market access)
> **Built**: `src/ui/windows/province_window.gd` (`ProvinceWindow`), static data `assets/data/world_provinces.json`, `assets/data/provinces.json`
> **Patterns used** (`design/ux/interaction-patterns.md`): `Side panel with history` (`ui_windows.json` `widths.provinces = 0.33`), `Window sizes` (`0.33`), `Sticky header and pinned action bar`, `Hero painting`, `Icon tile`, `Section jumps`, `Wood ground and parchment inset`, `Link styles`, `Nested lockable tooltip`, `Breakdown`, `Confirm in place`, `Look-only lock`, `Reply strip`, `Refusal note`, `Map modes`.

---

## Purpose & Player Need

The province is the economy's smallest unit (`705` fixed provinces across the continent: `468` settlement provinces and `237` wilderness provinces). The player arrives wanting to inspect a province's **identity and holder**, **size, development, and land qi**, **production, market access, and local prices**, **standing works and modifiers** — and, when holding sect membership, **fund a sect building or repair here** (`provinces.md` Rules 9 & 14).

### Design Lineage (EU4 & EU5)

| From | Pattern | Adapted Here |
|---|---|---|
| EU4 province view | Header with holder, then development as headline number | Hero banner cartouche with Vietnamese name, Hán-Việt + gloss, seat kind, region, and holder; Development tile in stat strip |
| EU4 | One signature trade good as icon + name | Main good (`provinces.md` F1) in stat strip; secondary goods in Economy |
| EU4 | Building slots (filled and empty) | Works section: grouped `×N` building cards with uncapped level pips (`5` pips + `+N`), building state badges, empty slots (F5), and `"Fund for your sect"` orders |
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
- **Reacting to seasonal shocks or chronicle news**: Inspecting a `Struck` or `War-touched` province after a blight, raid, or beast tide to read exact modifier penalties and remaining seasons.

---

## Navigation Position

```text
Map Screen (HUD Z1–Z5 + Painted Continent Map — right 67% stays live)
  └── WindowHost (HUD Z6 Side Panel with History — widths.provinces = 0.33, history_max = 20)
        ├── ProvinceWindow (kind: "provinces", subject: province_id, width: 0.33)
        │     ├── Known Place Link (Places section) ──► PlacePanel (Z6, pushes 1 history step)
        │     └── Fund Building (Works section) ──► Confirm in place ──► action_requested("fund_building", ...)
        └── TooltipLayer (ADR-0005 — above Z6, Z7, and FullScreenHost; max depth 5; Wiki fallback)
```

A Z6 side panel hosted by `WindowHost` (`src/ui/windows/window_host.gd`) at **`33%` of layout width** (`ui_windows.json` `widths.provinces = 0.33`; `422 px` at `1280×720`, `634 px` at `1920×1080`). The painted continent map stays live and clickable in the right `67%`. Opening a known place link inside **Places** replaces the Z6 panel with `PlacePanel` as a standard `WindowHost` history step (`history_max = 20`).

**`EscRouter` Precedence (when `ProvinceWindow` holds focus)**:
1. If `TooltipLayer` has an open tooltip chain: close top tooltip level (one level per press, returning focus to parent word or source control).
2. If an inline **`Confirm in place`** prompt on a **`Fund`** button in `Works` is armed: disarm it without spending stones, returning focus to the `Fund` button.
3. Otherwise: close `ProvinceWindow` and return focus to the opener / map (`hud.md:850–853`).

---

## Entry & Exit Points

### Entry Table

| Trigger | Source Screen / State | Transition | Data Passed In | Initial Focus |
|---|---|---|---|---|
| Left click on open land (no place / bubble under cursor) | Map Screen (at or past province zoom; resolved via `assets/map/continent_11_province_ids.bin`) | Z6 slide-in (`motion_fast = 150 ms`; `0 ms` Reduced Motion) | `province_id` | First focusable control (`P1` / `P2` first stat tile) |
| Press `V` (keyboard) or `Y` (gamepad) with map focused | Map Screen (pans first with arrows / left stick) | Z6 slide-in (`150 ms`) | `province_id` at map centre | First focusable control |
| `WindowHost` History (`Alt+←/→`, Mouse 4/5, `<` `>`) | Previous / Next Z6 panel (`PlacePanel`, etc.) | Instant in-place swap | Stored `(kind: "provinces", subject: province_id, section)` | Restores recorded section & scroll |

Opening `ProvinceWindow` closes any other open Z6 panel (one Z6 panel at a time).

### Exit Table

| Exit Action | Destination | Transition | Data Returned / Committed | Notes |
|---|---|---|---|---|
| `[×]`, final `Esc`, or Gamepad `B` | Map Screen | Z6 slide-out (`150 ms`; `0 ms` Reduced Motion) | None (any armed `Confirm in place` disarmed) | Focus returns to opener / map (`hud.md:850–853`); `TooltipLayer.close_all()` |
| `<` / `>`, `Alt+←/→`, Mouse 4/5 | Previous / Next Z6 panel | In-place swap | Saves current section & scroll in history | `history_max = 20` |
| Click / Enter on a known place link (`Places`) | `PlacePanel` (`kind: "place", subject: place_id`) | Z6 swap (pushes 1 history step) | None | Back arrow returns to this province |
| Confirm armed `Fund` (`Works`) | Remains in `ProvinceWindow` (refreshed after job) | Off-thread `BackgroundCall` → `P4 Reply strip` update | Commits `fund_building` (takes effect next season per `ADR-0008` D4) | Irreversible once confirmed; yields to Z7/Succession if blocker fires |
| Clicking another open-land province on the live right map | Replaces panel with new `province_id` | Instant swap (pushes 1 history step) | None | Disarms any open `Confirm in place` |

---

## Layout Specification

### ASCII Wireframe (`1920×1080`, Z6 `33%` width)

```text
+--------------------------------------------------+
| < >  Bình Thủy                               [x] |  P1 Frame
| +----------------------------------------------+ |  P2 Sticky Header
| |        [ Hero place painting OR              | |     Hero Banner (142 px;
| |          PlaceholderArt stripes ]            | |     76 px compact)
| | +------------------------------------------+ | |     Overlaid rosewood/brass
| | | 萍水 · Duckweed and Water                | | |     cartouche (no raw text
| | | Minor sect seat · in Cô Vụ Đảo · held by | | |     directly on painting)
| | | Lạc Hà Tông                              | | |
| | +------------------------------------------+ | |
| +----------------------------------------------+ |
| [Pop: 3,400/4,100]  [Development: 7]             |  P2 4 Stat Tiles (2×2 normal;
| [Access: 50% ⚠]     [Main good: Common herbs]    |     4×1 compact)
| [Overview][Places][Economy][Works][Modifiers]    |  P2 Section Jump Bar (5 jumps)
|--------------------------------------------------|
| +----------------------------------------------+ |  P3 Body (scrolls),
| | OVERVIEW                                     | |     dark rosewood ground
| |  Lore · Biome mix · Tiles/height · Water     | |     holding 5 parchment insets
| |  Local lord (vassal/seat) · Land qi summary  | |
| +----------------------------------------------+ |
| | PLACES                                       | |
| |  [Known Place Link] — Kind  [NEW]            | |
| +----------------------------------------------+ |
| | ECONOMY                                      | |
| |  Production/season (+ from wilds)            | |
| |  Secondary goods · Local prices              | |
| |  Market access (Infra vs Usage, old roads)   | |
| +----------------------------------------------+ |
| | WORKS                                        | |
| |  Buildings 6 / 5 [over cap]                  | |
| |  Road ×2 · level 6   ●●●●● +1  [Unpaid]      | |
| |  The ground's own works: +0.25 density       | |
| |  Fund for your sect (takes effect next ssn)  | |
| |   Market hall, level 2 — 400 LT     [Fund]   | |
| |  Road tiles 13 · river tiles 4               | |
| +----------------------------------------------+ |
| | MODIFIERS                                    | |
| |  State: [Under-connected] [Struck]           | |
| |  Blight: Herbs −70% (3 ssns) — Event         | |
| +----------------------------------------------+ |
|--------------------------------------------------|
| Reply strip (result / error after Fund + [x])    |  P4 Reply Strip (when active)
+--------------------------------------------------+
```

### Layout Zones

| Zone | Holds | Scrolls |
|---|---|---|
| **P1 Frame** | Back `<`, Forward `>`, Province name (`"Unnamed land"` fallback), Close `[×]` | No |
| **P2 Sticky Header** | Hero Banner (`Illustrated.framed` with overlaid dark rosewood/brass cartouche showing `name_han · gloss` and `kind · region · holder`), 4 painted `Icon tile` stat tiles (`2×2` desktop, `4×1` compact), and the 5-button **`Section jumps`** bar (`Overview`, `Places`, `Economy`, `Works`, `Modifiers` — jumps scroll `P3` to the section heading; they are **not** separate tabs) | No |
| **P3 Body** | Continuous vertical scroll of 5 parchment insets (`Overview`, `Places`, `Economy`, `Works`, `Modifiers`) over dark rosewood (`Illustrated.ground`). Sections never vanish when empty | Yes |
| **P4 Reply Strip** | Result or error line after a `fund_building` action (up to 3 wrapped lines + `[×]` dismiss). Hidden when empty | No |

### Component Inventory

| Zone | Component | Type | Shows | Interactive |
|---|---|---|---|---|
| **P1** | Back / Forward / Close | Buttons | `WindowHost` history (`history_max = 20`) & close | Click, Enter, `Alt+←/→`, Mouse 4/5, `Esc` |
| **P2** | Hero Banner | `Hero painting` (`Illustrated.framed`) + overlaid cartouche | First available place catalogue painting in `art_order`. **When no place painting exists, renders `PlaceholderArt`** (magenta-and-ink stripes + `"PLACEHOLDER · No painting yet"` tooltip, keeping fixed banner height — never silently hidden and never a map-crop stand-in). Overlaid dark rosewood/brass cartouche holds `name_han · gloss` and `<seat kind / Wilderness> · in <region> · held by <holder>` so no text sits directly on raw art | Decorative image (skipped by screen reader); placeholder shows tooltip |
| **P2** | 4 Stat Tiles | `Icon tile` (focus stops) | (1) **Population**: `"3,400 / 4,100"` mortals (`1 unit = 1,000`, locale-formatted via `loc.fmt`; `"—"` for wilderness); (2) **Development**: integer display index (`built levels + population units`); (3) **Access**: `"50%"` with non-color strain glyph (`⚠` when `< strained_access` `0.70`, `✓` when `>= 0.80`; `"—"` for wilderness); (4) **Main good**: good class name & icon (`"no goods to speak of"` when none) | Hover / `Q` / `F2` / Gamepad `Y` opens structured `Breakdown.to_dict().steps` tooltip (F3 Pop capacity, Dev sum, F6 Access, F1 Potential) via `loc.fmt` |
| **P2** | Section Jump Bar | 5 toggle buttons (`Section jumps`) | `Overview`, `Places`, `Economy`, `Works`, `Modifiers`; active section pressed with `2 px` antique-brass border & accessible name `"Jump to <Section>, selected"` | Click, Enter, `LT` / `RT` (gamepad); scrolls `P3` directly to target heading |
| **P3 Overview** | Lore, Land, Lord & Land Qi | Parchment inset | Province lore; biome mix (`%`); tile count & elevation range (`elev_mean–elev_max m`); river/coast line; **Rule 2a Local Lord** (names holding great sect AND any vassal minor sect seated inside, e.g., `"Local lord: Phần Vũ Đường (vassal under Phượng Minh Cung)"`); **Rule 3a Land Qi summary** (five-element `%` shares + strongest variant tile tags if present, used at Fated births) | Heading is focus stop; Land Qi & Lord carry tooltips |
| **P3 Places** | Place cards | Parchment sub-cards | Every place in the province: name (`name_han`), kind, `NEW` / `proposed sect` badge, gloss/look/lore. Known places render as underlined `LinkButton`s (`Link styles`); unknown wild places render as plain text (or `"No named places recorded in this province."` when 0) | Click / Enter on known place link emits `open_requested("place", place_id, "")` |
| **P3 Economy** | Settlement Production & Local Prices | Parchment sub-cards | **Settlement**: production/season per good class (calling out `"N from the wilds"`), secondary goods (`"Also known for: ..."`), **Local price per good** (shows local price & `%` vs market price once RET Stage 6 populates `local_prices`; until then displays explicit null fallback `"Market price (access 100%)"` or `"Local prices pending economy contract"` when `< 100%`), Market Access block (`Infrastructure N against usage M`, `infra_old` `"of which old roads and porters: K"`, labelled access bar with `%` + `⚠` when `< 70%`). **Wilderness**: own output + `"Passed on to:"` neighbour share bars, OR explicit **`"Ungathered wilderness (beyond wild_hops = 6 — reaches no market)"`** notice when `d[w] > wild_hops` (`AC-PV-14`) | Structured `Breakdown.to_dict().steps` tooltips on Production (F4), Infrastructure/Usage/Access (F6), and Local Price |
| **P3 Works** | Standing Buildings, Ground Works & Fund Orders | Parchment sub-cards + buttons | (1) Header: `Buildings N / slots` + **`over cap`** badge (`>= 14 px` text, tooltip `N / slots (+excess)`) when `buildings > slots`; (2) Grouped building cards (`×N` count badge when identical) with **uncapped level pips** (`5` pips `●`/`○` + `"+(lv-5)"` overflow for `lv > 5`), and non-color **building state badges** (`Planned`, `Under construction` `"building to level N"`, `Active` [no badge], `Unpaid` `"unpaid: counts nothing"`, `Ruined` `"ruined: needs a repair"`); (3) Empty slot cards (`"empty slot"`); (4) **`prebuilt_density`** line (`"The ground's own works: +X.XX density (uses no slot, never ruined)"`, `ADR-0008` D6); (5) **"Fund for your sect"** orders block (shown when player's sect has valid orders here): explicit **`ADR-0008` D4 one-season lag** disclosure (`"Orders take effect at next season's province step"`), order name/level/repair, cost formatted via `loc.fmt.stones()`, and **`[Fund]`** button (disabled `"too costly"` if unaffordable, or `🔒` under `Look-only lock`); (6) Road & river tile summary. Tooltips on Works header/cards explain **`ADR-0008` D7 pooled workforce & upkeep priority** (`production → logistics → society → cultivation → great projects`, lowest id first) | **`[Fund]` MUST arm `Confirm in place`** (`"Fund <Building> level N for <cost>? Takes effect next season. [Confirm] [Cancel]"`, initial focus `[Cancel]`, never times out) before emitting `fund_building` *(code fix flagged in OQ 2)* |
| **P3 Modifiers** | Province States & Modifier Cards | Badge flow + sub-cards | **Province States** badges (`Normal`, `Under-connected`, `Struck`, `War-touched` — each with icon/glyph + word, never colour alone); one card per active modifier (`"<effect> (<N> seasons left) — <source>"`), or `"No modifiers: no works, scars, events or policies touch this province yet."` when empty | Modifier cards carry tooltips explaining source & rule |
| **P4** | Reply strip | Text + `[×]` | Up to 3 wrapped lines after `fund_building` (success or refusal/error) | Dismiss button, next action, or panel close |

### Information Hierarchy

1. **Where & Who (`P1` + `P2` Banner)**: Province identity, region, holder, and visual anchor.
2. **At-a-Glance Health (`P2` 4 Stat Tiles)**: Population, Development, Market Access, Main Good.
3. **Jump Navigation (`P2` Section Jumps)**: Direct jump to any of the 5 data domains without scrolling blindly.
4. **Actionable & Deep Detail (`P3` Insets)**: Overview → Places → Economy (trade/access/prices) → Works (buildings & `Fund`) → Modifiers (shocks/states).

### Compact Layout Adaptation (`< 1500 px` / `1280×720`)

- `P2` Hero Banner reduces from `142 px` to `76 px` height; cartouche stretches full banner width.
- `P2` Stat Strip switches from `2×2` to a `4×1` horizontal row (`Dev.` abbreviation for Development with full `"Development"` in `accessibility_name` and tooltip).
- `P3` parchment insets tighten padding while maintaining **zero horizontal scroll** and strict **`>= 16 px` body / `>= 14 px` secondary & tooltip text floors** (`accessibility-requirements.md`). *(Tracked code follow-up in OQ 2: current shipped `province_window.gd` sets `10–15 px` overrides in compact/cards/badges and must be raised to the `16 / 14 px` floor.)*

### Map Integration Cross-Reference (synced with `hud.md`)

- **Province names**: Drawn in ink capitals at each province's innermost tile; fade in from `8` to `11 px`/tile and out by `24 px` where place labels take over (`province_names_px`, `province_name_font`).
- **Map hover**: At region zoom, hovering open land names the province under the cursor.
- **v2 Place visibility**: Every holding is common knowledge (`v2_holdings_from_px = 8 px`; sect seats visible at all zooms); wild places are discovered by travel (`v2_places_from_px = 14 px`).
- **Province Map Modes (Z4 bar, synced with `AC-PV-26`)**:
  - **Development**: Tints provinces pale-to-deep red with a colourblind-safe legend + numeric/hatch tier cues on hover/legend.
  - **Goods**: Tints by main good (herbs green, ore slate, beast parts brown, specialties violet; wilderness paler) AND displays each province's **main good icon** + non-color legend (`AC-PV-26`: readable without colour alone, including Coblis red-green simulation).

---

## States & Variants

| State / Variant | Trigger | Visual & Behavioral Changes |
|---|---|---|
| **Populated (Settlement)** | `kind == "settlement"` | Full stat strip (mortals, dev, access `%`, main good), production + wild share, infrastructure/usage/old roads, buildings/slots, local prices |
| **Populated (Wilderness — Gathered)** | `kind == "wilderness"` and `d[w] <= wild_hops` (`6`) | Population & Access show `"—"`; Economy shows own output and `"Passed on to:"` share bars per gathering settlement; Works shows `wild_slots = 1` outpost slot |
| **Populated (Wilderness — Ungathered)** | `kind == "wilderness"` and `d[w] > wild_hops` (`AC-PV-14`) | Economy explicitly displays **`"Ungathered wilderness (beyond 6 hops — reaches no market; outpost staff 0)"`**; `"Passed on to"` list is empty |
| **Empty Fields** | No main good, 0 places, 0 population, or 0 modifiers | Main good displays `"no goods to speak of"`; Places displays `"No named places recorded in this province."`; Economy displays `"No recorded output."`; Modifiers displays `"No modifiers: no works, scars, events or policies touch this province yet."`; sections never vanish |
| **Over-Cap Buildings** | `buildings.size() > slots` | Works header shows amber (`#6E4600`) or cinnabar (severe `>= 2×` slots) **`over cap`** badge with tooltip `"N / slots (+excess)"`; new building orders blocked until slots grow |
| **Building States** | Per building (`provinces.md` States) | `Planned`, `Under construction` (`"building to level N"`), `Active` (no badge), `Unpaid` (`"unpaid: counts nothing"`), `Ruined` (`"ruined: needs a repair"` — eligible for repair funding) |
| **Province States** | Per province (`provinces.md:311`) | Zero or more simultaneous badges in Modifiers: `Normal`, `Under-connected` (`acc < 0.70`), `Struck` (blight/raid/tide active), `War-touched`; each carries glyph + word |
| **Fundable Orders vs Unaffordable / Non-Member** | `orders` returned by `GameQuery.province_orders` | Non-member / no eligible orders: `"Fund for your sect"` block hidden. Unaffordable order: button disabled (`"too costly"`) with shortfall tooltip. Affordable order: enabled `[Fund]` button arming `Confirm in place` |
| **Look-Only Lock (`pending_blocker`)** | `GameSession.pending_blocker().kind != "none"` (`life_over → perk_pick → event → mercy → none`, `ADR-0006` D2) | All `[Fund]` buttons show `>= 16 px` `🔒`, disable, and state `"locked while <blocker> waits (look only)"` in tooltip & `accessibility_name`. Reading, section jumps, place links, and tooltips stay live |
| **Loading / Busy (Job Running)** | `BackgroundCall` active (e.g., `fund_building` or End turn resolving) | Zero reads from `GameSession` (`ADR-0006`); panel retains last view with `[Fund]` buttons disabled; shows `"Resolving…"` after `resolve_notice_delay` (`300 ms`); host-owned `TooltipLayer.busy: Callable` returns `true` (`ADR-0005`; `ProvinceWindow` never assigns a `bool` to `TooltipLayer.busy`); live locale switch refused (`loc.t("err.busy.season_resolving")`) |
| **Error / Action Refused** | `fund_building` fails or `BackgroundCall` returns non-`Dictionary` / `{ok: false}` | Zero mutation; `Refusal note` (`2,000 ms`) appears beside the `[Fund]` button and plain-language recovery message prints in `P4 Reply strip` (`AccessibilityServer.LIVE_ASSERTIVE`) |
| **Stale / Invalid Province ID** | `GameQuery.province` returns `{}` | Body displays `"This province record is unavailable."`; `<` / `>` history arrows remain functional; zero error |
| **Missing Art (`PlaceholderArt`)** | No catalogue painting for any place in `art_order` | Hero banner renders `PlaceholderArt` stripes + `"PLACEHOLDER · No painting yet"` tooltip at exact banner height |
| **Compact (`< 1500 px` / `1280×720`)** | Viewport layout width `< 1500 px` | `76 px` banner, `4×1` stat strip, zero horizontal scroll, `>= 16 / 14 px` text floors preserved |
| **Timed Elements Summary** | Cross-screen timed feedback | `tooltip_delay` `300 ms`, `tooltip_lock_delay` `1,000 ms`, `tooltip_close_grace` `300 ms`, `refusal_seconds` `2,000 ms`, `resolve_notice_delay` `300 ms`. Armed `Confirm in place` **never times out** |

---

## Interaction Map

| Input | Action |
|---|---|
| Left click on open land (Map) / `V` / Gamepad `Y` (Map focused) | Open `ProvinceWindow` for that province |
| `Tab` / `Shift+Tab` | Move focus through numbered focus order |
| `F6` / `Shift+F6` | Jump between HUD zones, live Map, and `ProvinceWindow` |
| Click / `Enter` on Section Jump button | Scroll `P3 Body` to that section heading and mark button active |
| `Home` / `End` | Jump to first (`Overview`) / last (`Modifiers`) section heading |
| `Up` / `Down`, Wheel, `PgUp` / `PgDn`, Right Stick | Scroll `P3 Body` |
| `Q` or `F2` (`tooltip_open`) / Hover / Middle-click / Gamepad `Y` | Open focused element's `Nested lockable tooltip` (`Q`/`F2`/`Y` opens locked with focus inside) |
| Click / `Enter` / Gamepad `A` on known Place link | Open `PlacePanel` (`open_requested("place", place_id, "")`) |
| Click / `Enter` / Gamepad `A` on `[Fund]` | First press arms **`Confirm in place`** (initial focus `[Cancel]`); `[Confirm]` emits `fund_building`; `[Cancel]` or `Esc` disarms |
| `Alt+←` / `Alt+→`, Mouse 4 / 5 | `WindowHost` Back / Forward history |
| `Esc` / Gamepad `B` | Runs `EscRouter` 3-step stack (top tooltip → armed `Confirm in place` → close panel) |
| Gamepad `LT` / `RT` | Previous / next Section Jump (`Overview ↔ Modifiers`; `LB` / `RB` remain HUD window buttons) |

**Numbered Focus Order**:
`1. P1 Frame (<, >, ×)` → `2. P2 4 Stat Tiles (Population, Development, Access, Main Good)` → `3. P2 5 Section Jump Buttons (Overview..Modifiers)` → `4. P3 Body (Section headings, known Place links, Fund buttons / armed Confirm & Cancel)` → `5. P4 Reply Strip (dismiss button when visible)`.

**IME Guard (`ADR-0010`)**: Map hotkey `V` and single-letter `Q` are suppressed whenever `InputGuards.is_text_input_active()` is `true` (guarded by `if DisplayServer.has_feature(DisplayServer.FEATURE_IME):`). All keys are rebindable (`hud.md`).

---

## Data Requirements

- **Pure-Peek Boundary (`ADR-0006` & `ADR-0008`)**: Single read via `GameQuery.province(s, province_id)` (plus `GameQuery.province_orders(s, province_id)` merged into `orders`) returning a deep copy (`duplicate(true)`) of the live `WorldDB` `"provinces"` record. Zero `WorldDB` writes, zero `session.rng` draws, and zero `WorldDB` references in `src/ui/`.
- **Frozen `DataRegistry` / `GameData` Single-Reader Rule (`ADR-0012`)**: Static map shape, building catalogue, and display knobs (`world_provinces.json`, `provinces.json`, `ui_hud.json:greybox.mortals_per_unit`) flow exclusively from frozen `DataRegistry` / `GameData` via `GameQuery`. **Zero direct `FileAccess` reads of `assets/data/*.json` in `ProvinceWindow` / `src/ui/`.**
- **Structured `Breakdown.to_dict().steps` (`ADR-0013` & `ADR-0005`)**: Formula tooltips (Population capacity F3, Production F4, Infrastructure/Usage/Access F6, Local Price) render from structured **`Breakdown.to_dict().steps`** metadata (`lo`, `hi`, `bound_kind`, `clamped_side`, `pct`, `step_label`) formatted via `loc.fmt`. **Never call `Breakdown._fmt()`, `Breakdown.fmt()`, or couple to plain-text `Breakdown.lines()` in `src/ui/`.**
- **Update Frequency**: Read on panel open, after every completed `BackgroundCall` job (including `fund_building` and End turn), and on `WindowHost` Back/Forward steps. Never polls; never reads while `BackgroundCall` is active.

| Section / Element | Owning System | Empty / Null Handling |
|---|---|---|
| Name, `name_han`, gloss, biome mix, tiles, elevation, water, `art_order` | Provinces & Travel & Map (`#25`, `world_provinces.json`) | `"Unnamed land"`, `PlaceholderArt` if `art_order` yields no texture |
| Holder, Local Lord (Rule 2a great + vassal minor seat) | Sects & Missions (`#26`) + Provinces (`#25b`) | Unheld: omits `"held by ..."`; no minor lord: omits `"Local lord"` |
| Land Qi summary (Rule 3a) | Travel & Map (`#25`) + Provinces (`#25b`) | Omits variant tags if none; element shares always sum to `100%` |
| Population / Capacity, Development | Provinces (`provinces.md` F3) | Wilderness: `"—"` |
| Main Good, Secondary Goods, Production, Wild Shares | Provinces (`provinces.md` F1, F2, F4) | `"no goods to speak of"`, `"No recorded output."`, or `"Ungathered wilderness"` when `d[w] > wild_hops` |
| Infrastructure, Usage, `infra_old`, Market Access | Provinces (`provinces.md` F6) | Wilderness: `"—"`; `usage == 0` → `100%` |
| Local Price per good | Regional Economy & Trade (`#43`) | Until RET Stage 6 populates `local_prices`: shows `"Market price (access 100%)"` or `"Local prices pending economy contract"` |
| Places list & `place_ids` | Travel & Map (`#25`) | `"No named places recorded in this province."` |
| Buildings, Slots, States, `prebuilt_density`, `orders` | Provinces (`#25b`, `ADR-0008`) + Sects (`#26`) | `0` buildings shows empty slots only; empty `orders` hides `"Fund for your sect"` |
| Province States & Modifiers | Provinces (`#25b`) + Event Engine (`#23`) | `"Normal"` state; `"No modifiers: ..."` text |

---

## Events Fired

| Trigger Control | Event / Action Emitted | Notes |
|---|---|---|
| Known Place `LinkButton` (`Places`) | `open_requested("place", place_id, "")` | Pushes `WindowHost` history step to `PlacePanel` |
| Armed `Confirm in place` `[Confirm]` on `Fund` (`Works`) | `action_requested("fund_building", [Provinces.rid(province_id), kind])` | Runs off-thread `BackgroundCall`; takes effect at next season's province step (`ADR-0008` D4) |
| Section Jump buttons (`Overview..Modifiers`) | `null` (UI-local scroll & active-button update) | Zero `GameSession` / `WorldDB` mutation |
| Stat tile / Breakdown / Modifier tooltip open | `null` (UI-local `TooltipLayer` read of snapshot) | Zero `GameSession` / `WorldDB` mutation |
| Z4 Development / Goods map mode toggles | `null` (UI-local map overlay state) | Zero `GameSession` / `WorldDB` mutation |

---

## Transitions & Animations

- **`WindowHost` panel open / close**: Slides horizontally over `motion_fast` (`150 ms`).
- **`P4 Reply strip`**: Slides up over `motion_fast` (`150 ms`).
- **Z4 Map modes (Development / Goods)**: Cross-fade over `motion_fast` (`150 ms`, `interaction-patterns.md:460`).
- **Reduced Motion (`ADR-0010`)**: All transitions above run in **`0 ms`** (instant) when either the in-game Reduced Motion setting is ON **or** `DisplayServer.accessibility_should_reduce_animation() == 1` (strict `== 1` check, never truthiness).

---

## Input Method Completeness Checklist

- [x] **Keyboard**: `V` opens province at map centre; `Tab`/`Shift+Tab`, `F6`, `Home`/`End`, `Up`/`Down`/`PgUp`/`PgDn`, `Enter`/`Space`, `Q`/`F2`, `Alt+←/→`, `Esc` reach every tile, jump, place link, and `Fund` confirm.
- [x] **Mouse**: Open-land click opens panel; all tiles, jumps, links, and `Fund` buttons clickable; every derived number hoverable; Mouse 4/5 step history.
- [x] **Gamepad (Partial)**: Map `Y` opens province at cursor; `D-pad` focus, `A` activate, `B` `EscRouter`, `Y` locked tooltip, `LT`/`RT` section jumps (`LB`/`RB` untouched for HUD window buttons).
- [x] **No hover-only information**: `Q`, `F2`, and Gamepad `Y` open every formula `Breakdown` tooltip; every state/access cue is visible without hovering.

---

## Accessibility

Committed tier: **Standard + Reduced Motion + AccessKit menu/panel screen-reader support** (`design/accessibility-requirements.md`).

- **Text & Hit-Target Floors**: Body/panel text `>= 16 px` and secondary/tooltip/badge text `>= 14 px` at `1080p` / `100%` `UiScale` (scaling cleanly across `75%–150%`). Interactive hit targets `>= 24×24` screen px at `75%` scale (`32` layout px); lock icons `>= 16 px`. *(Tracked build fix in OQ 2: raise shipped `province_window.gd` `10–15 px` compact/card/badge overrides to the `16 / 14 px` floor.)*
- **Binding Contrast Targets**:
  - Ink-on-parchment (`Illustrated.PAPER` / `PAPER_TILE`) and bone-on-rosewood (banner cartouche, section jumps, dark badges): **`>= 4.5:1`** (WCAG AA).
  - On-parchment amber warnings (`Under-connected`, non-severe `over cap`): strictly **`#6E4600`** (`>= 4.5:1` on parchment; never `#E0A040` on parchment).
  - Non-text graphics (Access gauge, focus rings, icons, level pips, map mode symbols): **`>= 3:1`**.
- **Visible Non-Color Backups (without hovering)**:
  - Access gauge pairs numeric `%` with status glyph (`✓` `>= 80%`, `⚠` `< 70%`) and text (`Under-connected`).
  - Over-Cap (`over cap` badge + `N / slots`), Building States (`building to level N`, `unpaid: counts nothing`, `ruined: needs a repair`), and Province States (`Normal`, `Under-connected`, `Struck`, `War-touched`) always carry explicit words + glyphs.
  - Development & Goods map modes display main-good icons and a pattern/labelled legend (`AC-PV-26`; readable under red-green colourblindness).
- **Godot 4.7.1 AccessKit, Live Regions & Busy Guard (`ADR-0005` / `ADR-0010`)**:
  - Set `Control.accessibility_live` using **`AccessibilityServer.LIVE_POLITE`** (section jump confirmation, `P4 Reply strip` success) and **`AccessibilityServer.LIVE_ASSERTIVE`** (`Refusal note`, armed `Fund` `Confirm in place`, job errors) — **never** deprecated `DisplayServer.AccessibilityLiveMode`.
  - Compare OS queries strictly against `== 1`: `DisplayServer.accessibility_should_reduce_animation() == 1`, `DisplayServer.accessibility_should_increase_contrast() == 1`, `DisplayServer.accessibility_screen_reader_active() == 1`.
  - `TooltipLayer.busy` is a host-owned **`Callable`** wired by `MapScreen` (`ProvinceWindow` never assigns a `bool` to `TooltipLayer.busy`).
  - Hero painting is decorative (skipped by screen reader; cartouche & title carry all text); stat tiles expose `"<Full Label> <Value>"` (never `"Dev."`); section jump buttons expose `"Jump to <Section>, selected"`; `[Fund]` buttons expose full action, cost, and lock/shortfall reason.

---

## Localization Considerations

- **100% Dependency-Injected `Loc` / `LocaleFormat` (`ADR-0010`)**: All strings, plurals, building/good/state names, and numeric readouts route through **`loc.t()`**, **`loc.tn()`**, **`loc.resolve_data()`**, and **`loc.fmt.*`**. **Bare `tr()`, `tr_n()`, `TranslationServer.translate()`, and manual comma formatting in `ProvinceWindow.people()` are forbidden in `src/ui/`** *(tracked build migration in OQ 2)*.
- **Locale-Aware Mortals Formatting**: `mortals_per_unit` (`1,000`) rounds to the nearest hundred and formats through `loc.fmt.integer()` (e.g., `"3,400"` in `en`, `"3.400"` in `vi`, never hardcoded `","`).
- **Vietnamese Double-Diacritic Line Height (`ADR-0010`)**: Enforce `1.35 <= effective_line_height / px <= 1.55` and `rendered_glyph_bbox_h <= effective_line_height` across banner cartouche, stat tiles, badges, and cards.
- **IME Guard**: `InputGuards.is_text_input_active()` (`if DisplayServer.has_feature(DisplayServer.FEATURE_IME):`) prevents `V`/`Q` firing while typing in any search/input elsewhere.
- **`+40%` `en_PSEUDO` (`««...»»`) Layout-Critical Text Budget**:

| Layout-Critical Element | EN Max Chars | VI Max Chars | `+40%` `en_PSEUDO` Budget | Overflow Behavior |
|---|---:|---:|---:|---|
| Banner title (`P1`) & `name_han · gloss` (`P2`) | 32 | 38 | 45 | Wraps up to 2 lines in cartouche |
| Banner subline (`kind · region · holder`) | 52 | 64 | 73 | `AUTOWRAP_WORD_SMART` inside cartouche |
| 4 Stat Tile labels & values | 14 / 16 | 18 / 20 | 20 / 22 | Label wraps; value keeps tabular numbers unclipped |
| 5 Section Jump buttons | 10 | 14 | 14 | `HFlow` wrap to 2 rows if needed at `1280×720` + `+40%` |
| Building name + `×N` + state badge | 26 | 32 | 36 | `HFlow` wraps cleanly inside building card |
| `Fund` / `too costly` button | 12 | 16 | 17 | Expands width cleanly inside order row |
| Province State badges (`Under-connected`, etc.) | 16 | 20 | 22 | `HFlow` wraps cleanly in Modifiers inset |

---

## Acceptance Criteria

- [ ] `[GdUnit]` **Pure-peek & `ADR-0008` / `ADR-0012` compliance**: `GameQuery.province(s, id)` and `GameQuery.province_orders(s, id)` read live `WorldDB` `"provinces"` records and frozen `DataRegistry`/`GameData` without modifying `to_dict()` or `session.rng`; static scan verifies zero `WorldDB` references and zero direct `FileAccess` reads of `assets/data/*.json` in `province_window.gd`.
- [ ] `[GdUnit]` **Settlement, Gathered Wilderness & Ungathered Wilderness**: Settlement view populates mortals (`1 unit = 1,000`), dev, access `%`, main/secondary goods, wild share, `infra_old`, Rule 2a great + vassal minor local lord, and Rule 3a land qi; gathered wilderness (`d <= 6`) shows `"Passed on to:"` shares; ungathered wilderness (`d > 6`, `AC-PV-14`) shows `"Ungathered wilderness"` and `0` outpost staff.
- [ ] `[GdUnit]` **Uncapped buildings, states, over-cap & one-season lag**: Level `> 5` renders `5` pips + `"+(lv-5)"`; identical buildings group with `×N`; `buildings > slots` displays `over cap` badge; `Planned`, `Under construction`, `Unpaid`, and `Ruined` badges render in words; `prebuilt_density` (`"the ground's own works"`) renders without using a slot; Works orders disclose `ADR-0008` D4 one-season lag and D7 upkeep priority in tooltips.
- [ ] `[GdUnit]` **`fund_building` `Confirm in place`, `Look-only lock` & Error handling**: First press on `[Fund]` arms `Confirm in place` (initial focus `[Cancel]`, emits nothing, never times out); `[Confirm]` emits `action_requested("fund_building", [Provinces.rid(id), kind])`; `[Cancel]`/`Esc` disarms cleanly. Under any `pending_blocker().kind != "none"`, `[Fund]` locks with `🔒`; non-`Dictionary` / `{ok: false}` job prints recovery message in `P4 Reply strip` (`LIVE_ASSERTIVE`) with zero mutation.
- [ ] `[GdUnit]` **`ADR-0013` & `ADR-0005` compliance**: Formula tooltips render from structured `Breakdown.to_dict().steps` via `loc.fmt` (zero calls to `Breakdown._fmt()`, `Breakdown.fmt()`, or `Breakdown.lines()`); `ProvinceWindow` never assigns a `bool` to `TooltipLayer.busy` (host-owned `Callable`); live regions use `AccessibilityServer.LIVE_POLITE` / `LIVE_ASSERTIVE` (zero `DisplayServer.AccessibilityLiveMode`); OS reduced-motion checks use `== 1`.
- [ ] `[GdUnit]` **`PlaceholderArt` & Stale ID**: A province with no place catalogue painting builds `PlaceholderArt` in `Banner` (`shows_placeholder() == true`, never hidden or map-crop stand-in); an invalid/empty `{}` view displays `"This province record is unavailable."` with functional `<` / `>` history arrows.
- [ ] `[GdUnit]` **`ADR-0010` Localization**: Static scan & test verify `province_window.gd` routes all text and numbers (incl. `mortals_per_unit`) through dependency-injected `loc.t()` / `loc.tn()` / `loc.resolve_data()` / `loc.fmt.*` with zero bare `tr()`, `TranslationServer.translate()`, or hardcoded comma formatting.
- [ ] `[GdUnit]` **Performance**: Opening `ProvinceWindow` (read + build on heaviest settlement fixture) completes in `< 50 ms`.
- [ ] `[Screenshot]` `1280×720` (compact) and `1920×1080` at `75%`, `100%`, and `150%` UI scale: settlement (with over-cap, `lv > 5`, armed `Fund` confirm, `Under-connected`/`Struck` badges) and wilderness (with `PlaceholderArt`): `33%` width, zero horizontal scroll, zero clipping, `>= 16 / 14 px` text floors, `>= 4.5:1` text contrast (`#6E4600` amber-on-parchment) and `>= 3:1` non-text contrast. Retained in `production/qa/evidence/`.
- [ ] `[Screenshot]` **Map Modes & Colourblind Check (`AC-PV-26`)**: Development and Goods map modes with legend and main-good icons pass red-green (Coblis) readability without colour alone. Retained in `production/qa/evidence/`.
- [ ] `[Screenshot]` **`en_PSEUDO` (`+40%`) & `vi` locale pass**: All 5 sections & compact header show zero clipping and valid Vietnamese double-diacritic line-height (`1.35–1.55`). Retained in `production/qa/evidence/`.
- [ ] `[Manual]` Keyboard-only (`V`, `Tab`, `Home`/`End`, `Q`/`F2`, `Esc`), mouse-only, and Gamepad Partial (`Y`, `D-pad`, `LT`/`RT`, `A`, `B`) reach every control; Reduced Motion (`in-game` & OS `== 1`) runs all transitions at `0 ms`; NVDA reads province region name, full stat tile names, section jump selected states, `LIVE_POLITE` reply strip, and `LIVE_ASSERTIVE` refusal/armed `Fund` confirm.

---

## Open Questions & Tracked Build Follow-Ups

*(Decided 2026-11-24 and promoted into the main spec above: Development is a display-only summary; Population displays as mortals at `1 unit = 1,000` rounded to hundreds; Development and Goods map modes stay as built.)*

1. **Local price per good (`provinces.md` Rule 3 & `AC-PV-04`)**: UI slot and null-handling fallback are defined in `Economy` above; exact local price + market delta values populate automatically once Regional Economy & Trade (`#43`) Stage 6 writes `local_prices` into the province contract.
2. **Tracked code follow-ups in `src/ui/windows/province_window.gd`**:
   - Wire **`Confirm in place`** on `[Fund]` buttons (currently emits `fund_building` on first click at `province_window.gd:707`).
   - Raise compact/card/badge font overrides (`10–15 px`) to meet the committed **`>= 16 px` body / `>= 14 px` secondary** text floor.
   - Migrate `tr()`, `TranslationServer.translate()`, and manual comma formatting in `people()` to dependency-injected `loc.t()` / `loc.fmt.*` (`ADR-0010`), and bind `Breakdown.to_dict().steps` tooltips (`ADR-0013`).
