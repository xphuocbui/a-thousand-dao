# UX Spec: Abode Screen

> **Status**: **Approved 2026-11-30** (independent Round 2 /ux-review: 0 blockers; synced to M0/M1/M2 decisions)
> **Header note (illustrated build)**: Built in the illustrated style (`abode_screen.gd` with `Illustrated`): a dark wood ground (`1440 px` centred column on desktop, two-column body) holding parchment insets, a framed hero place painting with a brass name plate, four icon stat tiles, and the text home line (see A1).
> **Author**: ux-designer
> **Last Updated**: 2026-11-30
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial (`design/ux/hud.md` Platform Adaptation), touch None
> **Accessibility Tier**: Standard (+ Reduced Motion + AccessKit for menus, panels, and HUD controls; `design/accessibility-requirements.md`)
> **Template**: UX Spec (lean: the headings of `design/ux/person.md`)
> **Related GDDs**: `design/gdd/cave-abode.md` (rules 1–14, F1–F5, UI Requirements, `AC-CA-03`/`04`/`08`/`21`), `design/gdd/spirit-herbs.md` (#14), `design/gdd/guidance-layer.md` (#35), `design/gdd/artifact-refining.md` (#16), `design/gdd/talismans.md` (#18), `design/gdd/spirit-beasts.md` (#19), `design/gdd/localization.md` (#34)
> **Related ADRs**: `ADR-0005` (`TooltipLayer` / `EscRouter`), `ADR-0006` (Frontend pure-peek / `BackgroundCall`), `ADR-0010` (`Loc` / `LocaleFormat` / `TextNorm` / AccessKit), `ADR-0011` (Save / Load & busy discipline), `ADR-0013` (Structured `Breakdown` / `StatSheet`)
> **Related UX Specs**: `design/ux/hud.md` (Layout Zones: full screens; element 31 abode bubble; Z2 `A`), `design/ux/interaction-patterns.md`, `design/ux/refining-window.md`, `design/ux/talisman-screen.md`, `design/ux/beasts-window.md`
> **Patterns used**: Full screen (`hud.md`), Window sizes (`1440 px` two-column full screen), Wood ground and parchment inset, Hero painting, Icon tile (`Illustrated.grid`, 4-col / 2-col compact), Section jumps, Nested lockable tooltip (`TooltipLayer`), Confirm in place, Inline chooser, Reply strip, Look-only lock, Breakdown. (`person.md` is superseded by the character sheet; this screen does not link to it — see Entry & Exit.)

---

## Purpose & Player Need

"How good is my home, what is it giving me, and what should I build or raise next?" The cave abode (*động phủ*) or
residence: its grade, slots used, each work's level and what it gives, fading/unpaid clocks, the clamp lines (where a
cap holds a gain back), the grade upkeep, the next grade's cost and upkeep; deep-links into installed crafting and
companion works (*Địa Hỏa Lò*, *Phù Án*, *Linh Thú Viên*); and the work picker: the home works the player can build with
their slot count, gain, cost, upkeep, and the free level at this grade (each level above costs ×2 more). With no home:
renting a residence here, and how to open or claim an abode.

## Player Context on Arrival

From the abode bubble on the map (element 31), the Abode button (Z2) or `A`, the season summary's upkeep/fading line,
`BeastsWindow`'s `[Abode ›]` action-bar button, or returning from `RefiningWindow` (`return_to: "abode"`) /
`TalismanScreen` (`return_target: "abode"`). Usually between seasons: after saving stones, at a breakthrough (a higher
grade opens), when upkeep goes unpaid, or when a slot was lost.

## Navigation Position

A **full screen** (`hud.md` Layout Zones, hosted by `FullScreenHost`): it replaces the map and every zone except Z1; the
top bar stays (its boxes tooltip-only); a `← Back to map` button sits top-left under Z1. An event that fires opens over
it as a Z7 modal, placing the screen in Look-only lock.

**`EscRouter.pick()` precedence (`ADR-0005`):**
1. Covering modal (`GameMenu` or Z7 event card) consumes `Esc` first.
2. Top open `TooltipLayer` level closes next (returning focus to its source control).
3. Armed `Confirm in place` or open element `Inline chooser` disarms/collapses (returning focus to its triggering row button).
4. `← Back to map` (emits `back_requested`; while a `BackgroundCall` job is running, `Esc` is consumed and the reply strip announces `"Not while the season resolves."`).

## Entry & Exit Points

| Entry | Opens at |
|---|---|
| Abode bubble (el. 31), Z2 Abode button, or `A` hotkey | Home top (`A1` / first enabled control) |
| Season summary upkeep / fading line | Home top |
| `BeastsWindow` action bar `[Abode ›]` (`beasts-window.md:101`) | Closes Z6 `BeastsWindow`, opens `FullScreenHost` at Home top (or No-home view if none) |
| Return from `RefiningWindow` (`return_to: "abode"`, `refining-window.md:93`) | Restores `AbodeScreen` refreshed via `GameQuery.abode(s)` |
| Return from `TalismanScreen` (`return_target: "abode"`, `talisman-screen.md:98`) | Restores `AbodeScreen` refreshed via `GameQuery.abode(s)` |

The claim block names no previous owner (the read carries none), so there is no link to the character sheet from this
screen (Open Question 4).

**Exits & sibling handoffs:**
- `← Back to map` / `Esc` (at base layer) / Gamepad `B`: returns to `MapScreen`. The screen has no uncommitted edits (each build/raise/sleep is a confirmed action), so it never prompts before leaving.
- `earth_fire_furnace` (*Địa Hỏa Lò*) row → `"Open Workbench ›"` button: swaps `FullScreenHost` to `RefiningWindow` (`{tab: 0, return_to: "abode"}`, `refining-window.md:79,93`).
- `talisman_altar` (*Phù Án*) row → `"Open Talisman Workshop"` button: swaps `FullScreenHost` to `TalismanScreen` (`{initial_tab: "draw", return_target: "abode"}`, `talisman-screen.md:83,98`).
- `beast_pen` (*Linh Thú Viên*) row → `[Manage Companions]` button: exits `FullScreenHost` back to the map and opens Z6 `BeastsWindow` (`beasts-window.md:66,91`).

## Layout Specification

### ASCII Wireframe (`1920×1080`; centred wood-ground column `1440 px` capped at viewport width − `80 px`, two-column body per `interaction-patterns.md` Window sizes)

```
+---------------------------------------------------------------------------------------------------+
| Z1 top bar (stays; boxes tooltip-only)                                                            |
| [← Back to map]   Abode: Thanh Phong Cốc                                                          |  window title
| Grade 2 · 3 of 4 slots · upkeep 40 Spirit Stones / season                                         |  A1 text home line
| You are here  /  ⚠ Upkeep unpaid for 1 season: falls a grade in 2 seasons if unpaid               |  A1 status / unpaid
| +-----------------------------------------------------------------------------------------------+ |
| |  hero place painting (180 px high, brass frame; decorative for AccessKit)                     | |  A1 hero
| |  [ Thanh Phong Cốc · Cave Abode (Động Phủ) ]  <- brass plate                                  | |
| +-----------------------------------------------------------------------------------------------+ |
| [ Grade 2 ]        [ Slots 3 / 4 ]        [ Upkeep 40 / season ]        [ Density 1.85 ]          |  A1 stat tiles (4-col; 2×2 compact)
|---------------------------------------------------------------------------------------------------|
| LEFT COLUMN (Home · Clamps · Build / Rent / Claim) | RIGHT COLUMN (Works)                         |  A2 two-column body
|                                                    | (stacks into 1 col at < 1500 px compact)     |
| HOME                                               | WORKS (5)                                    |
|  Next grade 3: 1,200 LT · upkeep 90/season         |  Dưỡng Động Phủ   level 2                    |
|    6 slots · 1 season                              |    density +0.04                  [Raise…]   |
|  [Raise to grade 3…]                               |  Tụ Nguyên Trận   level 3 / 4 (Trận Pháp)    |
|  Density here 1.85 · land match 0.72 (Breakdown)   |    share +8 Hỏa · upkeep 3  [Raise…][Sleep]  |
|  [Leave this home] (disabled, reason shown)        |  Địa Hỏa Lò       level 2 · instant build    |
|                                                    |    upkeep 4  [Open Workbench ›]   [Raise…]   |
| CLAMPS                                             |  Phù Án           level 1 · ⚠ Fading (2 ssn) |
|  none: no cap holds a gain back                    |    upkeep 2  [Open Talisman Workshop][Raise…]|
|  *(On a non-sect residence when over 1.80:         |  Linh Thú Viên    level 1 · upkeep 2         |
|    "Settled density clamped at 1.80" — formula     |    [Manage Companions]            [Raise…]   |
|    ref lives in its TooltipLayer tooltip)*         |  Linh Tuyền       dormant          [Wake…]   |
|                                                    |                                              |
| BUILD A WORK                                       |                                              |
|  Linh Tuyền · 1 slot · share +2 / level            |                                              |
|    300 LT, 1 material, 1 season · upkeep 2         |                                              |
|    free level 3 here; above costs ×2   [Build…]    |                                              |
|  Địa Hỏa Lò · 1 slot · instant (0 seasons)         |                                              |
|    400 LT, 1 material · upkeep 4       [Build…]    |                                              |
|---------------------------------------------------------------------------------------------------|
| A3 reply strip (polite live region; dismissible)                                                  |  A3
+---------------------------------------------------------------------------------------------------+
```

No-home view (replaces `Home / Clamps / Build` and `Works` inside the two-column body, stacking cleanly in compact):
"You have no home yet." Then **RENT HERE** (on settled ground: each residence grade the place offers, with rent and the
realm minimum, `[Rent]` and `[Buy]`), **OPEN A CAVE ABODE** (how: on a wilderness tile, travel there and pay the opening
fee: "choose the tile on the map; the map lens is not in the screens yet"), and **CLAIM** (a Left or ruined abode here:
its recorded grade, the grade it comes back at, works kept, the fee, `[Claim]`).

### Component Inventory

| Zone | Component | Type | Shows | Interactive |
|---|---|---|---|---|
| A1 | Back to map | Button (`hud.md` el. 26) | `← Back to map` | Yes; `Esc` at base layer |
| A1 | Home line | Text | Place name, kind (cave abode, residence, or starting room), grade, slots used of available, **grade upkeep (abodes) or rent a season (rented residence)**, `"raising to grade n"` when pending | `TooltipLayer` tooltip: rules 3, 6, 8 |
| A1 | Hero | Framed painting (`Illustrated.framed`, `180 px` high) | Home place painting (`PortraitPicker.place_painting(home_place.art)`, `art` = continent id) with brass name plate `"Place · Cave Abode / Residence / Starting Room"`. Missing art: `PlaceholderArt` (magenta stripes, `PLACEHOLDER`) | No (explicitly marked decorative for AccessKit; zero text drawn over painting) |
| A1 | Stat tiles | 4 focusable tiles (`Illustrated.tile` in `Illustrated.grid`) | **Grade** (icon), **Slots** used / available (no icon), **Upkeep** (abodes) or **Rent** (residences) with note `"/ season"` (icon), **Density** at home (icon). Repeat the text home line and Density row; replace neither | Focusable; `TooltipLayer.set_tip()` wired on all 4 tiles (Grade/Slots rule, Upkeep/Rent Breakdown, Density structured Breakdown; zero `tooltip_text`) |
| A1 | Unpaid warning | Text | `"⚠ Upkeep unpaid for n season(s): falls a grade in m season(s) if unpaid."` (`m = grade_fade_seasons - unpaid`; words + `⚠` icon, never color alone) | No |
| A1 | Here / away | Text | `"You are here"` or `"You are away (at X): changes need you here"` with `🔒` | No |
| A2 Left — Home | Next grade | Text + button | Next grade's cost, **next grade's upkeep (`next.upkeep`)**, slots, build seasons, and `"needs a higher realm"` when the realm cannot hold it; residences: `"A residence's grade is fixed"` | `[Raise to grade n…]` (`Confirm in place`: cost, upkeep delta, seasons) |
| A2 Left — Home | Density | Text | Cultivation density at home (`place_density`), land match, and what home works add | `TooltipLayer` tooltip: structured `Breakdown.to_dict().steps` formatted via `loc.fmt` (`ADR-0005`/`ADR-0013`) |
| A2 Left — Home | Leave this home | Disabled button | `"Not in the game yet: a home is left when you open, claim or rent another (rule 10)"` | No (focusable with tooltip explaining reason) |
| A2 Left — Clamps | Clamp lines | Text | Every active density clamp line (e.g., `"Settled density clamped at 1.80"` on a non-sect residence; cave abodes have no layer-1 density cap since 2026-11-24 and show `"none: no cap holds a gain back"`). GDD formula references live in each line's `TooltipLayer` tooltip, not inline | `TooltipLayer` tooltip per clamp line (formula & rule reference) |
| A2 Left — Build | Catalogue rows | Rows | Each home (layer-1) work not yet built: **slot count (`1 slot` / `2 slots`, `AC-CA-04`)**, gain per level, next cost (stones, materials, seasons — showing `"instant (0 seasons)"` when `seasons_per_level == 0` for craft works), upkeep (showing Earth discount when applicable), free level at this grade and ×2 surcharge above it (standing arrays: Trận Pháp max), `"no free slot"` when full. Spend ledger tag `burn_craft` on craft-work costs | `[Build…]` (`Confirm in place`; `Inline chooser` for element on share works) |
| A2 Left — No home | Rent rows | Rows | Residence grades here with rent, realm minimum, refusal reasons | `[Rent]` / `[Buy]` (`Confirm in place`) |
| A2 Left — No home | Claim | Block | Claimable abode here: recorded grade, grade after (`F4`), fee, **works kept** (name and level; upkept ones `"if not faded"`) | `[Claim]` (`Confirm in place`) |
| A2 Right — Works | Rule 9 banner | Text | Shown when a work is dormant: `"⚠ A slot is short, so a work sleeps. Choose which one sleeps with Sleep / Wake (the latest built sleeps by default)."` | No |
| A2 Right — Works | Work rows | Rows | Name (via `loc.resolve_data()`), level (plain layer-1 works have **no max level**, `AC-CA-03`; standing arrays show `level / Trận Pháp max`, and `"counts at n"` when over the skill cap), `"dormant"` when sleeping, **per-work fading clock** (`"⚠ Fading: loses a level in m season(s)"` when `fading == true`, `cave-abode.md:262`), effective gain, upkeep. Craft & companion deep-links: `earth_fire_furnace` → `[Open Workbench ›]`, `talisman_altar` → `[Open Talisman Workshop]`, `beast_pen` → `[Manage Companions]` | `[Raise…]` (`Confirm in place`: cost, materials, seasons; share works keep element; standing array emits `formation_build`; craft works note `0` seasons & `burn_craft`), `[Sleep]` / `[Wake…]` (rule 9 swap while slot short), deep-link buttons |
| A3 | Reply strip | Text + button | Last action's result lines or refusal/busy notice | `[Dismiss]`; `AccessibilityServer.LIVE_POLITE` live region |

### Information Hierarchy

1. Grade, slots, and urgent upkeep/fading warnings (what limits or threatens the home).
2. Installed works, their active gains, and craft/companion deep-links.
3. Next grade, active clamps, and what to build or raise next with full cost and slot count.

## States & Variants

| State | What changes |
|---|---|
| At home, cave abode | As wireframe: two-column `1440 px` layout; Clamps shows `"none: no cap holds a gain back"` (no layer-1 density cap) |
| At home, residence | No Raise (fixed grade: `"Rent or buy a better one, or open a cave abode"`); no grade upkeep; Clamps shows `"Settled density clamped at 1.80"` whenever `settled_density_cap` applies |
| Away | Read-only: every mutating action disabled with `🔒` and `"You are away: travel home to change it"`; craft/companion links reflect away rules (`RefiningWindow` portable furnace / `BeastsWindow` always reachable; `talisman_altar` at-home banner notes away) |
| Upkeep short / Work fading | Unpaid warning in A1 shows `grade_fade_seasons - unpaid` seasons before grade drop; each unpaid upkept work row shows `"⚠ Fading: loses a level in m season(s)"`; after a grade fall the Rule 9 banner appears on next open |
| Rent confirm | `"… It becomes your home; your current home is left."` (`take_residence` leaves the old home, rule 10) |
| No home | No-home view (`RENT HERE`, `OPEN A CAVE ABODE`, `CLAIM`) |
| No painting for home place | Hero shows `PlaceholderArt` (magenta stripes, `"PLACEHOLDER"`, place name as label), never a stand-in that looks finished (`design/ux/interaction-patterns.md` Hero painting / `.agents/rules/`). Cause: `home_place.art == -1` or `res://assets/art/places/<art>.webp` missing. Plate and tiles still show |
| Compact (window width `< ui_windows.json compact_width`, `1500 px`, e.g. `1280×720`) | Two-column body stacks into **one column** (`Home → Clamps → Build / Rent / Claim`, then `Works`), tile grid switches from 4 columns to **`2×2`**, hero keeps its `180 px` height |
| Slot short | Latest built work is dormant (`dormant` label + Rule 9 banner); `[Sleep]` / `[Wake…]` swaps appear |
| Raise pending | `"Raising to grade n: takes effect next season"`; `[Raise to grade…]` disabled |
| Action refused | Session's reason renders in `A3 Reply strip`; view re-reads `GameQuery.abode(s)` after every action |
| Event waiting | Look-only lock: mutating actions disabled with `🔒` (`"Locked while an event waits"`); Z7 event card opens over the screen as a modal |
| **Busy / Action Running (`BackgroundCall`)** | All mutating buttons disabled while off-thread job runs; `TooltipLayer.busy: Callable` returns `true` (blocking hover reads against the session); `Esc` is consumed and updates `A3 Reply strip` with `loc.t("err.busy.season_resolving")` (`"Not while the season resolves."`) |
| **Error / Read Failure** | If `GameQuery.abode(s)` returns an error or unavailable home record, A2 renders an inline error banner describing the failure with **`[Retry]`** (re-invokes read) and **`[← Back to map]`** recovery buttons — never a blank frame or crash |

## Interaction Map

| Input | Action |
|---|---|
| `A` | Open (from map, suppressed when text input / IME is active or `letter_hotkeys` is off) / back |
| `Esc` | Follows `ADR-0005` `EscRouter.pick()`: covering modal → top `TooltipLayer` level → armed `Confirm in place` / open `Inline chooser` → `← Back to map` (consumed with wait notice while busy) |
| `Q` / `F2` (Gamepad `Y`) | `tooltip_open`: opens `TooltipLayer` tooltip on focused control (Stat tiles, Home line, Density Breakdown, Clamps, disabled controls) |
| `Tab`, `Shift+Tab`, `Up` / `Down` | Move focus across controls |
| `Home` / `End`, `LT` / `RT` | Section jumps (`Home`, `Clamps`, `Build / Rent / Claim`, `Works`) |
| `Enter` / `Space` / click | Activate focused control |
| Gamepad `A` / `B` | `A` activates; `B` backs out (same unwind stack as `Esc`) |

Every key is rebindable (`hud.md` Platform Adaptation). On this full screen the Z1 top bar boxes are tooltip-only.

**Focus order (deterministic 2-column traversal):**
`Z1` (tooltip-only focus stops) → `Z1a` (alert badges) → `← Back to map` (`hud.md:223`) → **4 Stat tiles** (`Grade → Slots → Upkeep/Rent → Density`) → **Left column** (`Home`: `[Raise to grade…]`, `Density` tooltip stop, `[Leave this home]` → `Clamps`: clamp tooltip stops → `Build / Rent / Claim` rows left-to-right, top-to-bottom) → **Right column** (`Works`: each work row's buttons left-to-right, top-to-bottom, including deep-link / `[Raise…]` / `[Sleep]` / `[Wake…]`) → `A3 Reply strip` (`[Dismiss]`). On entry, focus lands on the first enabled control (`← Back to map` or primary action); after a confirm or chooser closes, focus returns to its triggering row button.

## Data Requirements

**`ADR-0006` / `ADR-0013` boundary:** `GameQuery.abode(s)` is a **pure-peek** stateless read returning deep copies
(`duplicate(true)`), performing zero writes to `WorldDB` or `session.rng` and leaving `session.to_dict()` identical
before/after. Built from `CaveAbode` and `MapWorks` read-only helpers (`home_rec`, `slots`, `used`, `eff_level`,
`can_raise`, `grade_cost`, `grade_upkeep`, `top_grade`, `MapWorks.cost`, `MapWorks.density`). All mutating actions run
exclusively off the main thread via `BackgroundCall` behind `TurnController`'s single-job busy guard (`TooltipLayer.busy`
wired to that guard so zero session reads occur while a job is in flight). Density and Upkeep tooltips render strictly
from structured `Breakdown.to_dict().steps` formatted via dependency-injected `loc.fmt` / `loc.t()` (`ADR-0005` /
`ADR-0013` — **never** `Breakdown.lines()`, `Breakdown._fmt()`, or `Breakdown.fmt()`).

`GameQuery.abode(s)` payload shape:
`{ok, error, has_home, here, home_place {id, name, art}, kind ("abode"|"residence"|"starting_room"), grade, slots, used, upkeep, pending, unpaid, grade_fade_seasons, grade_fade_left, next {grade, cost, upkeep, slots, seasons, realm_ok}, works: [{key, id, kind ("work"|"array"), name_key, level, max, eff, dormant, fading, fade_left, gain, upkeep, stat, share, seasons_per_level, deep_link}], clamps: [{id, text_key, params, rule_ref}], density {total, land_match, breakdown_steps}, upkeep_breakdown_steps, catalogue: [{id, name_key, slots, stat, per_level, next_cost {lt, materials, seasons, ledger_tag}, upkeep, max (0 = none), free_level, surcharge, ok, reason_key, share}], rent: [...], claim: {...}}`.

Actions dispatched via `BackgroundCall`: `raise_abode()`, `build_work(id, element)` (craft works record `seasons_per_level: 0` instant build and `MoneyLedger` `"burn_craft"` tag where specified), `formation_build(id)` (standing array's next level), `abode_sleep(id, wake)`, `take_residence(grade, buy)`, `claim_abode()`.

| Data | Owner | Update Frequency / Trigger | Null Handling |
|---|---|---|---|
| Hero painting (`home_place.art`) | `PortraitPicker` / `WorldDB` (via `GameQuery.abode`) | On screen open, after `take_residence` / `claim_abode`, on locale/save swap | `art == -1` or missing `.webp` → `PlaceholderArt` (`"PLACEHOLDER"` + place name) |
| 4 Stat tiles (`Grade`, `Slots`, `Upkeep/Rent`, `Density`) | `CaveAbode` + `MapWorks.density` (via `GameQuery.abode`) | On screen open, after every completed action, on season rollover / `locale_changed` | No home → tiles hidden (no-home view shown); missing value → `"—"` |
| Home line & Here/Away status | `CaveAbode` + `GameSession` location | On screen open, after action, on season rollover / `locale_changed` | No home → `"You have no home yet."` |
| Unpaid & per-work fading clocks | `CaveAbode` (`unpaid`, `grade_fade_left`, `fading`, `fade_left`) | On screen open, after season rollover / upkeep payment | `unpaid == 0` → A1 warning hidden; `fading == false` → row fading badge hidden |
| Density & Upkeep `Breakdown` steps | `MapWorks.density` / `CaveAbode` (`Breakdown.to_dict().steps`) | Built once on screen open / action refresh (never rebuilt per hover frame) | Empty steps → tooltip shows base total only |
| Next grade (`next.cost`, `next.upkeep`, `next.slots`) | `CaveAbode` F1 / F2 | On screen open, after `raise_abode` / breakthrough / `locale_changed` | Top grade → `"The highest grade."`; residence → `"A residence's grade is fixed."` |
| Works list & M1/M2 deep-links | `CaveAbode` + `map_works.json` (layer 1) | On screen open, after build/raise/sleep/wake, on return from sibling screens | Empty works → `"No works built yet."`; unbuilt craft work hides its deep-link |
| Clamps (`settled_density_cap`, etc.) | `MapWorks.density` | On screen open, after build/raise/sleep/wake | No active clamp → `"none: no cap holds a gain back"` |
| Build catalogue (`slots`, `seasons_per_level`, surcharge) | `DataRegistry` / `GameData` (`map_works.json` layer 1) | On screen open, after build/raise/grade change / `locale_changed` | All built → `"Every home work is built."` |
| Rent & Claim blocks | `MapWorks.rent` / `Travel & Map` rule 34 / `CaveAbode` F4 | On screen open (no-home or travel to settled/ruined place) | No residences → `"No residences here."`; no claimable abode → Claim block hidden |
| Busy / Event lock state | `TurnController` (`BackgroundCall` / `pending_blocker()`) | Live on job start/finish and Z7 event open/close | Idle + no event → normal interactive state |

## Events Fired

- Gameplay actions (routed to `MapScreen` → `TurnController` → off-thread `BackgroundCall`):
  - `action_requested("raise_abode", [])`
  - `action_requested("build_work", [work_id, element])`
  - `action_requested("formation_build", [array_id])`
  - `action_requested("abode_sleep", [sleep_key, wake_key])`
  - `action_requested("take_residence", [grade, buy])`
  - `action_requested("claim_abode", [])`
- Navigation signals (UI-only, zero `GameSession` / `WorldDB` writes):
  - `back_requested()`
  - `open_refining_requested({tab: 0, return_to: "abode"})` (from `earth_fire_furnace`)
  - `open_talisman_requested({initial_tab: "draw", return_target: "abode"})` (from `talisman_altar`)
  - `open_beasts_requested()` (from `beast_pen`, exits `FullScreenHost` and opens Z6 `BeastsWindow`)

## Transitions & Animations

The screen appears at once (`0 ms` slide). The hero painting and stat tiles are static (no animation). The `A3 Reply strip`
slides in over `motion_fast` and becomes **instant (`0 ms`) under Reduced Motion** (`interaction-patterns.md:285`,
honoring both `PlayerSettings.reduced_motion` and `DisplayServer.accessibility_should_reduce_animation() == 1`).

## Input Method Completeness Checklist

- [x] Keyboard: every control reachable in deterministic Tab/arrow order; `Q`/`F2` tooltips; `Esc` unwind stack
- [x] Mouse: everything clickable; hover tooltips via `TooltipLayer`
- [x] Gamepad: D-pad focus, `A` activate, `B` back/cancel, `Y` tooltip open, `LT`/`RT` section jumps (Partial)
- [x] No hover-only information: gains, costs, slot counts, fading clocks, and states appear inline; tooltips open via `Q`/`F2` / `Y`

## Accessibility

- **Committed tier**: **Standard** (+ Reduced Motion + AccessKit for menus, panels, and HUD controls; `design/accessibility-requirements.md`).
- **Godot 4.7.1 AccessKit APIs (`ADR-0010`/`ADR-0005`)**:
  - `A3 Reply strip` sets `Control.accessibility_live = AccessibilityServer.LIVE_POLITE` (never deprecated `DisplayServer.AccessibilityLiveMode`).
  - OS accessibility queries (`DisplayServer.accessibility_should_reduce_animation()`, `accessibility_should_increase_contrast()`, `accessibility_screen_reader_active()`) are checked strictly via **`== 1`** (tri-state `int`: `-1` unsupported, `0` off, `1` on — never GDScript truthiness).
  - **Decorative Hero**: The Hero painting is explicitly marked decorative for AccessKit (`interaction-patterns.md:556-557`) so screen readers skip it without duplicating the window title, brass plate, and home line.
  - **Stat tiles**: Each of the 4 tiles exposes a clear `accessibility_name` (e.g., `"Upkeep 40 Spirit Stones per season"`, `"Slots 3 of 4"`) and registers its explanation/Breakdown via **`TooltipLayer.set_tip()`** (zero built-in `Control.tooltip_text` anywhere on the screen).
- **Scale, text, hit targets, & contrast**: `16 px` body text floor (`14 px` tooltip detail) at `100%`, verified across **`75%–150%` UI scale**; interactive buttons and tiles meet the **`>= 24×24` screen px (`>= 32` layout px)** hit-target floor; contrast **`>= 4.5:1`** for text and **`>= 3:1`** for controls, icons, and focus rings. At `1280×720` compact (`2×2` tiles, 1-column body), tile labels ellipsis-trim cleanly rather than clipping.
- **Red-green colorblind & non-color cues**: Every state (`dormant`, `fading`, `unpaid`, `clamped`, `away`, `locked`) pairs explicit words and distinct glyphs (`⚠`, `🔒`) alongside color, never relying on hue alone. Locked actions announce `"Locked: <reason>"`; work rows read `"<Work>, level <n>, <gain>, upkeep <u >[, fading in <m> seasons]"`; confirms announce cost and seasons.

## Localization Considerations

- **100% dependency-injected `Loc` (`ADR-0010`)**: Every UI label, tooltip, refusal reason, and formatted number/currency routes through injected `loc.t()`, `loc.tn()`, `loc.resolve_data()`, and `loc.fmt.*` (never bare `tr()`, `tr_n()`, static `Loc.t()`, or an Autoload). Work names resolve via `loc.resolve_data()` for the active locale (never hardcoded Vietnamese-only), and currency follows `loc.fmt` / `spirit_stone_format`.
- **`+40%` expansion & `en_PSEUDO` budget**: All text containers accommodate **`+40%` expansion** over English source length and must pass `en_PSEUDO` (`««...»»`) layout verification with zero clipping at both `1280×720` (`100%`) and `1920×1080` (`150%` scale cap):

| Element | Max Char Budget (EN / `+40%`) | Overflow / Wrapping Behavior |
|---|---|---|
| A1 Home line | 72 / 100 chars | Word-wrap up to 2 lines inside `1440 px` (or compact width) |
| A1 Hero brass plate | 48 / 68 chars | Single line centered; word-wrap to 2 lines max in compact |
| A1 Stat tile label / value | 16 / 22 label · 20 / 28 value | Label ellipsis-trims at tile edge with full text in `TooltipLayer` tooltip; value wraps or uses compact `loc.fmt` |
| A2 Work row (name, stats, clocks) | 64 / 90 chars per line | Multi-line word-wrap; action buttons wrap to a clean sub-row below on narrow/compact widths |
| A2 Build catalogue row | 96 / 135 chars | Word-wrap freely (2–3 lines); `[Build…]` stays right-aligned or wraps cleanly |
| Confirm-in-place prompt & buttons | 60 / 84 prompt · 16 / 22 button | Prompt wraps; `[Confirm]` / `[Cancel]` wrap to next row if needed (min `32 px` height) |
| A3 Reply strip | 140 / 196 chars | Word-wrap up to 3+ lines (`72 px` min height); never truncates refusal reasons |

## Acceptance Criteria

- [ ] `[GdUnit]` `GameQuery.abode(s)` returns deep copies (`duplicate(true)`) including `home_place.art`, grade, slots, used, upkeep, `next {grade, cost, upkeep, slots, realm_ok}`, unpaid/fading clocks (`grade_fade_left`, per-work `fading`/`fade_left`), works, clamps, structured `Breakdown.to_dict().steps`, and catalogue rows with `slots`; calling it leaves `session.to_dict()` and `session.rng` unchanged.
- [ ] `[GdUnit]` A standing array over its Trận Pháp skill cap shows `"counts at n"` (plain layer-1 works show no max level); a dormant work shows `"dormant"` and gives nothing; an unpaid upkept work shows its remaining seasons before fading.
- [ ] `[GdUnit]` Raise grade, Raise work, and Build arm `Confirm in place` first and only emit on Confirm; share works open the element `Inline chooser`; away from home disables mutating actions with the away reason.
- [ ] `[GdUnit]` M1/M2 work deep-links: `earth_fire_furnace` emits `open_refining_requested({tab: 0, return_to: "abode"})`, `talisman_altar` emits `open_talisman_requested({initial_tab: "draw", return_target: "abode"})`, and `beast_pen` emits `open_beasts_requested()` (exiting `FullScreenHost` to Z6 `BeastsWindow`).
- [ ] `[GdUnit]` `EscRouter` & `TooltipLayer.busy`: `Esc` closes covering modal → top `TooltipLayer` tooltip → armed confirm / open chooser → emits `back_requested`. While a `BackgroundCall` job is busy, all mutating buttons are disabled, `TooltipLayer.busy.call()` returns `true`, and `Esc` is consumed with `"Not while the season resolves."`.
- [ ] `[GdUnit]` Error state: when `GameQuery.abode(s)` returns an error/unavailable payload, A2 renders the inline error banner with working `[Retry]` and `[← Back to map]` buttons without crashing.
- [ ] `[GdUnit]` Hero, tiles & AccessKit: valid `home_place.art` renders the painting; `art == -1` or missing file renders `PlaceholderArt`; Hero is marked decorative for AccessKit; all 4 tiles wire `TooltipLayer.set_tip()` (zero `tooltip_text`), expose accessible names, and switch from 4 columns to `2×2` (with single-column stacked body) under `compact_width` (`1500 px`); `A3 Reply strip` sets `AccessibilityServer.LIVE_POLITE`.
- [ ] `[GdUnit]` Screen builds in `< 50 ms` on headless test hardware and keeps UI frame time `<= 16.7 ms` during actions.
- [ ] `[Screenshot]` Standalone `AC-CA-21` & illustrated evidence in `production/qa/evidence/`: capture (1) two-column `1440 px` grade-3 cave abode with a dormant work and fading warning at `1920×1080`, (2) non-sect residence displaying an active `settled_density_cap` (`1.80`) clamp line, (3) compact `1280×720` (`2×2` tiles + stacked single-column body), (4) starting home at `1920×1080`, and (5) placeholder-art hero (`art == -1`); nothing clips and long rows wrap cleanly.
- [ ] `[Screenshot]` Localization `+40%` / `en_PSEUDO`: verify `AbodeScreen` under `--locale=en_PSEUDO` at `1280×720` (`100%`) and `1920×1080` (`150%` scale cap) — every string carries `««...»»` (zero hardcoded text) and zero `»»` closers clip.
- [ ] `[Manual]` `75%` and `150%` UI scale; contrast `>= 4.5:1` text / `>= 3:1` controls; red-green colorblind verification; NVDA reads locked actions with reasons, tile names, and polite reply-strip announcements while skipping the decorative Hero.

## Open Questions

- Leaving an abode has no session command yet (rule 10 runs on opening, claiming, or renting another home): shown greyed with its explanation until the command lands.
- Opening a cave abode requires a wilderness tile pick on the map (map lens): the no-home view explains how; the lens is not built yet.
- **Spirit Fields (#14 `spirit-herbs.md` / `AC-CA-05`) & Guidance Plant Plan (#35 `guidance-layer.md`)**: when Spirit Fields land as home works inside `AbodeScreen`, integrate `#35` `Advisor.plant_plan(s)` (`B_remaining`, manual-sow downgrade warning, `+1` plot delta, and next `herb_growth_pct` step hint) and the `GameSession.apply_plant_plan()` handoff into the Spirit Fields section.
- Previous owner link on a claimable abode waits until `claim` read data carries an `owner_id` (decided 2026-11-24).
- Both the 4 stat tiles and the text home line are kept (decided 2026-11-24: tiles give at-a-glance figures; home line carries full wording).
