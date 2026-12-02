# UX Spec: Abode Screen

> **Status**: **In Review** (Great Projects `#49` Phase-2 own-ground amendment added 2026-12-02; pending independent `/ux-review`; baseline Abode Screen Approved 2026-11-30)
> **Header note (illustrated build)**: Built in the illustrated style (`abode_screen.gd` with `Illustrated`): a dark wood ground (`1440 px` centred column on desktop, two-column body) holding parchment insets, a framed hero place painting with a brass name plate, four icon stat tiles, a section jump bar (`Home · Clamps · Build · Works · Monument`), the text home line (see A1), and the Phase-2 Own-Ground Monument Slot panel (`Monument`).
> **Author**: ux-designer
> **Last Updated**: 2026-12-02
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial (`design/ux/hud.md` Platform Adaptation), touch None
> **Accessibility Tier**: Standard (+ Reduced Motion + AccessKit for menus, panels, and HUD controls; `design/accessibility-requirements.md`)
> **Template**: UX Spec (lean: the headings of `design/ux/person.md`)
> **Related GDDs**: `design/gdd/cave-abode.md` (rules 1–14, F1–F5, UI Requirements, `AC-CA-03`/`04`/`08`/`21`), `design/gdd/great-projects.md` (`#49`, Rules 2–4, 7, 9–10, 12–15, F1–F6, UI Requirements, `AC-GP-19`, `AC-GP-25`), `design/gdd/sects.md` (`#26`, Rule 29 `seat_density = 1.5` & minor sect founding, F2 `free_level`), `design/gdd/spirit-herbs.md` (#14), `design/gdd/guidance-layer.md` (#35), `design/gdd/artifact-refining.md` (#16), `design/gdd/talismans.md` (#18), `design/gdd/spirit-beasts.md` (#19), `design/gdd/localization.md` (#34)
> **Related ADRs**: `ADR-0005` (`TooltipLayer` / `EscRouter`), `ADR-0006` (Frontend pure-peek / `BackgroundCall`), `ADR-0008` (D4 1-season lag / D7 upkeep priority / D8 `free_level`), `ADR-0010` (`Loc` / `LocaleFormat` / `TextNorm` / AccessKit), `ADR-0011` (Save / Load & busy discipline), `ADR-0012` (`great_projects.json` `schema_version: 1`; runtime never reads `design/`), `ADR-0013` (Structured `Breakdown` / `StatSheet`), `ADR-0014` (Sparse S6 Great Projects tick `<= 2.0 ms`)
> **Related UX Specs**: `design/ux/hud.md` (Layout Zones: full screens; element 31 abode bubble; Z2 `A`), `design/ux/interaction-patterns.md`, `design/ux/province-panel.md`, `design/ux/refining-window.md`, `design/ux/talisman-screen.md`, `design/ux/beasts-window.md`
> **Patterns used**: Full screen (`hud.md`), Window sizes (`1440 px` two-column full screen), Wood ground and parchment inset, Hero painting, Icon tile (`Illustrated.grid`, 4-col / 2-col compact), Section jumps, Nested lockable tooltip (`TooltipLayer`), Confirm in place (including multi-warning merge), Inline chooser, Input field (`SpinBox`), Toggle, Button (Primary / Secondary / Destructive / Link), Progress bar, State pill, Inline warning banner, Reply strip, Refusal note, Look-only lock, Breakdown. (`person.md` is superseded by the character sheet; this screen does not link to it — see Entry & Exit.)

---

## Purpose & Player Need

"How good is my home, what is it giving me, and what should I build, raise, or commission next?" The cave abode (*động phủ*) or
residence: its grade, slots used, each work's level and what it gives, fading/unpaid clocks, the clamp lines (where a
cap holds a gain back), the grade upkeep, the next grade's cost and upkeep; deep-links into installed crafting and
companion works (*Địa Hỏa Lò*, *Phù Án*, *Linh Thú Viên*); the work picker: the home works the player can build with
their slot count, gain, cost, upkeep, and the free level at this grade (each level above costs ×2 more); **Layer-1 `Tụ Linh Trận`
yearly upkeep reduction** (`× 1/(1 + 0.20(1+R))`) when the player's home stands at a completed Great Gathering Array (*Tụ Linh Đại Trận*);
and in **Phase 2 (Great Projects `#49`)**, commissioning, funding via the Shared Construction Pool, refining (`+R`), repairing, and
maintaining **1 eligible Great Project (*Đại Công Trình*)** on the player's own Cave Abode ground once Grade `>= 4` + active
stacked density `>= 1.5` (`seat_density`, `sects.md` Rule 29) OR after founding a minor sect seat (`sects.md` Rule 29).
**Dual-surface own-ground contract:** When `holder_kind == "player"`, `AbodeScreen` (`Monument`) is the **single authoritative mutator** for all Phase-2 own-ground actions (`commission_own_great_project`, `pledge_great_project`, `start_great_project_work`), enforcing the `Away` lock (`here == false`), Earth-discounted F2 upkeep, and Grade-Drop Parity banner; `ProvinceWindow` (`P3 Works`) renders `holder_kind == "player"` monuments strictly read-only with an `[Open Abode Monument ›]` link jumping here (`jump_to("monument")`). With no home:
renting a residence here, and how to open or claim an abode.

## Player Context on Arrival

From the abode bubble on the map (element 31), the Abode button (Z2) or `A`, the season summary's upkeep/fading or own-ground
monument line, `BeastsWindow`'s `[Abode ›]` action-bar button, or returning from `RefiningWindow` (`return_to: "abode"`) /
`TalismanScreen` (`return_target: "abode"`). Usually between seasons: after saving stones (to raise grade, build a work, or
pledge into an own-ground monument's Shared Construction Pool), at a breakthrough (a higher grade opens), after reaching Grade 4
+ stacked density `>= 1.5` (or founding a minor sect seat) to commission a personal landmark, when upkeep goes unpaid (abode,
work, or Upkept own-ground monument), when a slot was lost or grade dropped while a monument stands, or when a monument stage
completes or suffers war/beast-tide damage.

## Navigation Position

A **full screen** (`hud.md` Layout Zones, hosted by `FullScreenHost`): it replaces the map and every zone except Z1; the
top bar stays (its boxes tooltip-only); a `← Back to map` button sits top-left under Z1. An event that fires opens over
it as a Z7 modal, placing the screen in Look-only lock.

**`EscRouter.pick()` precedence (`ADR-0005`):**
1. Covering modal (`GameMenu` or Z7 event card) consumes `Esc` first.
2. Focused numeric `SpinBox` / active IME inside the Monument inline pledge stepper cancels IME composition or blurs the field first (`InputGuards.is_text_input_active()`, `ADR-0010`).
3. Top open `TooltipLayer` level closes next (returning focus to its source control).
4. **4a. Disarm armed `Confirm in place`** (Grade raise, Work build/raise, Monument commission/pledge/next-stage/refinement/repair, paid `Tụ Linh Trận` yearly pass toggle, or Rent/Claim move confirmation) without spending stones, returning focus to its triggering button/toggle and leaving any open `Inline chooser` expanded.
   **4b. Collapse open `Inline chooser`** (element chooser, eligible Monument picker, or inline pledge stepper) cleanly, returning focus to its triggering row button.
5. `← Back to map` (emits `back_requested`; while a `BackgroundCall` job is running, `Esc` is consumed and the reply strip announces `"Not while the season resolves."`).

## Entry & Exit Points

| Entry | Opens at |
|---|---|
| Abode bubble (el. 31), Z2 Abode button, or `A` hotkey | Home top (`A1` / first enabled control) |
| Season summary upkeep / fading line | Home top |
| Season summary / Chronicle / News banner / Z1a alert **`great_project_*` link where `holder_kind == "player"`** (`founded`, `stage`, `completed`, `refined`, `setback`, `repaired`, `decayed`) | `Monument` section (`jump_to("monument")`, panning the map on return; if no home, Home top). *(Sect-held and unheld links where `holder_kind != "player"` glide the map camera to `place_id` at `region_zoom_px` and open `ProvinceWindow` scrolled to `P3 Works` focusing `focus_place_id`.)* |
| `ProvinceWindow` `P3 Works` **`[Open Abode Monument ›]`** link (`holder_kind == "player"`) | `Monument` section (`jump_to("monument")`) |
| `BeastsWindow` action bar `[Abode ›]` (`beasts-window.md:101`) | Closes Z6 `BeastsWindow`, opens `FullScreenHost` at Home top (or No-home view if none) |
| Return from `RefiningWindow` (`return_to: "abode"`, `refining-window.md:93`) | Restores `AbodeScreen` refreshed via `GameQuery.abode(s)` + `GameQuery.abode_great_project(s)` |
| Return from `TalismanScreen` (`return_target: "abode"`, `talisman-screen.md:98`) | Restores `AbodeScreen` refreshed via `GameQuery.abode(s)` + `GameQuery.abode_great_project(s)` |

The claim block names no previous owner (the read carries none), so there is no link to the character sheet from this
screen (Open Question 4).

**Exits & sibling handoffs:**
- `← Back to map` / `Esc` (at base layer) / Gamepad `B`: returns to `MapScreen`. The screen has no uncommitted edits (each build/raise/sleep/commission/pledge/work-order is a confirmed action), so it never prompts before leaving.
- `earth_fire_furnace` (*Địa Hỏa Lò*) row → `"Open Workbench ›"` button: swaps `FullScreenHost` to `RefiningWindow` (`{tab: 0, return_to: "abode"}`, `refining-window.md:79,93`).
- `talisman_altar` (*Phù Án*) row → `"Open Talisman Workshop"` button: swaps `FullScreenHost` to `TalismanScreen` (`{initial_tab: "draw", return_target: "abode"}`, `talisman-screen.md:83,98`).
- `beast_pen` (*Linh Thú Viên*) row → `[Manage Companions]` button: exits `FullScreenHost` back to the map and opens Z6 `BeastsWindow` (`beasts-window.md:66,91`).
- Locked `Monument` checklist → `[Raise Grade]` jump link: scrolls smoothly (`motion_fast`, `0 ms` RM) to the `Home` inset and focuses `[Raise to grade n…]` (in-screen jump, zero navigation exit).

## Layout Specification

### ASCII Wireframe (`1920×1080`; centred wood-ground column `1440 px` capped at viewport width − `80 px`, two-column body per `interaction-patterns.md` Window sizes)

```
+---------------------------------------------------------------------------------------------------+
| Z1 top bar (stays; boxes tooltip-only)                                                            |
| [← Back to map]   Abode: Thanh Phong Cốc                                                          |  window title
| Grade 4 · 5 of 5 slots · upkeep 200 Spirit Stones / season                                        |  A1 text home line
| You are here  /  ⚠ Upkeep unpaid for 1 season: falls a grade in 2 seasons if unpaid               |  A1 status / unpaid
| +-----------------------------------------------------------------------------------------------+ |
| |  hero place painting (180 px high, brass frame; decorative for AccessKit)                     | |  A1 hero
| |  [ Thanh Phong Cốc · Cave Abode (Động Phủ) ]  <- brass plate                                  | |
| +-----------------------------------------------------------------------------------------------+ |
| [ Grade 4 ]        [ Slots 5 / 5 ]        [ Upkeep 200 / season ]        [ Density 1.85 ]         |  A1 stat tiles (4-col; 2×2 compact)
| [ Home ]  [ Clamps ]  [ Build ]  [ Works ]  [ Monument ]                                          |  A1b Section jumps bar (HFlow)
|---------------------------------------------------------------------------------------------------|
| LEFT COLUMN (Home · Clamps · Build / Rent / Claim) | RIGHT COLUMN (Works · Monument)              |  A2 two-column body
|                                                    | (stacks into 1 col at <= 1500 px compact)    |
| HOME                                               | WORKS (5)                                    |
|  Next grade 5: 200,000 LT · upkeep 400/season      |  Dưỡng Động Phủ   level 2                    |
|    6 slots · 1 season                              |    density +0.04                  [Raise…]   |
|  [Raise to grade 5…]                               |  Tụ Linh Trận     level 5 / 6 (Trận Pháp)    |
|  Density here 1.85 · land match 0.72 (Breakdown)   |    density +0.35 · yearly upkeep 42 (Breakdown)|
|  [Leave this home] (disabled, reason shown)        |    (at Tụ Linh Đại Trận: ×0.714 cut [Toggle])|
|                                                    |    Auto-pauses with zero debt if you leave,  |
|                                                    |    lack stones, turn hostile, or unpaid/dmg. |
|                                                    |                              [Raise…][Sleep] |
| CLAMPS                                             |  Địa Hỏa Lò       level 2 · instant build    |
|  none: no cap holds a gain back                    |    upkeep 4  [Open Workbench ›]   [Raise…]   |
|  *(On a non-sect residence when over 1.80:         |  Phù Án           level 1 · ⚠ Fading (2 ssn) |
|    "Settled density clamped at 1.80" — formula     |    upkeep 2  [Open Talisman Workshop][Raise…]|
|    ref lives in its TooltipLayer tooltip)*         |  Linh Thú Viên    level 1 · upkeep 2         |
|                                                    |    [Manage Companions]            [Raise…]   |
| BUILD A WORK                                       |  Linh Tuyền       dormant          [Wake…]   |
|  Linh Tuyền · 1 slot · share +2 / level            |                                              |
|    300 LT, 1 material, 1 season · upkeep 2         | MONUMENT (OWN-GROUND GREAT PROJECT)          |
|    free level 6 here; above costs ×2   [Build…]    |  Uses dedicated monument slot — does not     |
|  Địa Hỏa Lò · 1 slot · instant (0 seasons)         |  count against your abode work slots         |
|    400 LT, 1 material · upkeep 4       [Build…]    |  [Great Furnace (Đan Lô)]  [⚙ Upkept]        |
|                                                    |  [✓ Intact] [◆ Funding: Stage 2]  ●○○ (+0)   |
|                                                    |  Active levers (Breakdown) · Perk: Stage 3   |
|                                                    |  Upkeep: 42 LT/ssn (−30% Earth, Breakdown)   |
|                                                    |  Pool: [████░░░░░░] 11,400 / 26,400 LT (43%) |
|                                                    |  Remaining: 15,000 LT · ticks next S6        |
|                                                    |  Pledge: [ 1,000 ▲▼ ] [Min][+1k][+10k][Fill] |
|                                                    |  Burns 1,000 LT (burn_great_project)         |
|                                                    |  [Pledge 1,000 LT…] (Confirm in place)       |
|---------------------------------------------------------------------------------------------------|
| A3 reply strip (polite live region; dismissible)                                                  |  A3
+---------------------------------------------------------------------------------------------------+
```

**Monument Panel — Alternate States (rendered in the same Right-column `MONUMENT` inset):**

```
STATE 1A — LOCKED (Rented / Bought Residence or Starting Room):
  MONUMENT (OWN-GROUND GREAT PROJECT)
   Uses dedicated monument slot — does not count against your abode work slots
   Own-ground Great Projects require a self-built or claimed Cave Abode
   (Grade ≥ 4 & Density ≥ 1.5) or a founded sect seat.

STATE 1B — LOCKED (Pre-Qualifying Self-Built / Claimed Abode):
  MONUMENT (OWN-GROUND GREAT PROJECT)
   Uses dedicated monument slot — does not count against your abode work slots
   ✗ Abode Grade: 3 / 4                       [Raise Grade]
   ✗ Active Stacked Density: 1.20 / 1.50 (Breakdown)
   Or — Founded Minor Sect Seat: No (sects.md Rule 29)

STATE 2 — UNLOCKED, EMPTY SLOT (standing_state == "unbuilt", work_phase == "idle"):
  MONUMENT (OWN-GROUND GREAT PROJECT)
   Uses dedicated monument slot — does not count against your abode work slots
   Eligible Great Projects here (Inline chooser · free level 6):
   • Sanctuary (Tĩnh Thất) · 2 stages · [◆ Permanent]
     Stage 1: 10,000 LT (Breakdown) · 2 seasons · Upkeep: 0 LT/ssn
     Perk (Stage 2): Still-Mind Breakthrough Pavilion (Breakdown)  [Commission Stage 1…]
   *(If 0 kinds match this tile's terrain/features:
     "This terrain supports no Great Project; relocate to a spirit vein,
      hill, peak, or found a sect seat.")*

STATE 3 ADD-ONS (Grade-Drop Parity & Unpaid / Idle Work Orders):
  ⚠ Standing monument remains Active; future stages price at your current
    free level (g + 2). Commissioning a new Stage-1 monument requires
    restoring Grade ≥ 4 and Density ≥ 1.5.                   (Grade-Drop Parity banner)
  ⚠ Monument upkeep unpaid (2/4 seasons): effects paused; loses 1 tier/stage
    at 4 unpaid seasons. Pool & build progress saved.        (Unpaid Upkept banner)
  [Start Next Stage…] / [Start Refinement +1…] / [Open Repair…]  (when work_phase == "idle")
```

No-home view (replaces `Home / Clamps / Build`, `Works`, and `Monument` inside the two-column body, stacking cleanly in compact):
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
| A1 | Here / away | Text | `"You are here"` or `"You are away (at X): changes need you here"` with themed **`LockBadge`** (`GameWindow.lock_badge()`, rosewood `#2A1A12` pill + `#C9A25A` brass rim + bone `#E8D9B5` theme lock glyph / `"Locked"`, zero raw OS lock emoji (U+1F512)) | No |
| A1b | Section jump bar | Wrapping `HFlowContainer` of `Section jumps` buttons (`has_home == true`) | `[Home]` `[Clamps]` `[Build]` `[Works]` `[Monument]` (`>= 32 px` tall, Art Bible §7.11 label scale; hidden on No-home view) | Yes; click / `Enter` / `Space` / `A` scrolls smoothly (`motion_fast`, `0 ms` RM) to heading and focuses its first control; `Home`/`End` and Gamepad `LT`/`RT` step headings |
| A2 Left — Home | Next grade | Text + button | Next grade's cost, **next grade's upkeep (`next.upkeep`)**, slots, build seasons, and `"needs a higher realm"` when the realm cannot hold it; residences: `"A residence's grade is fixed"` | `[Raise to grade n…]` (`Confirm in place`: cost, upkeep delta, seasons) |
| A2 Left — Home | Density | Text | Cultivation density at home (`place_density`), land match, and what home works add | `TooltipLayer` tooltip: structured `Breakdown.to_dict().steps` formatted via `loc.fmt` (`ADR-0005`/`ADR-0013`) |
| A2 Left — Home | Leave this home | Disabled button | `"Not in the game yet: a home is left when you open, claim or rent another (rule 10)"` | No (focusable with tooltip explaining reason; once enabled or via Rent/Claim, triggers Move/Abandon multi-warning merge if a monument stands) |
| A2 Left — Clamps | Clamp lines | Text | Every active density clamp line (e.g., `"Settled density clamped at 1.80"` on a non-sect residence, or lifted `< 2.10` cap when homed at a completed `tu_linh_dai_tran`; cave abodes have no layer-1 density cap since 2026-11-24 and show `"none: no cap holds a gain back"`). GDD formula references live in each line's `TooltipLayer` tooltip, not inline | `TooltipLayer` tooltip per clamp line (formula & rule reference) |
| A2 Left — Build | Catalogue rows | Rows | Each home (layer-1) work not yet built: **slot count (`1 slot` / `2 slots`, `AC-CA-04`)**, gain per level, next cost (stones, materials, seasons — showing `"instant (0 seasons)"` when `seasons_per_level == 0` for craft works), upkeep (showing Earth discount when applicable), free level at this grade and ×2 surcharge above it (standing arrays: Trận Pháp max), `"no free slot"` when full. Spend ledger tag `burn_craft` on craft-work costs | `[Build…]` (`Confirm in place`; `Inline chooser` for element on share works) |
| A2 Left — No home | Rent rows | Rows | Residence grades here with rent, realm minimum, refusal reasons | `[Rent]` / `[Buy]` (`Confirm in place`, Cancel-first; multi-warning merge appends own-ground monument fate if leaving an abode with a standing monument) |
| A2 Left — No home | Claim | Block | Claimable abode here: recorded grade, grade after (`F4`), fee, **works kept** (name and level; upkept ones `"if not faded"`) | `[Claim]` (`Confirm in place`, Cancel-first; multi-warning merge appends own-ground monument fate if leaving an abode with a standing monument) |
| A2 Right — Works | Rule 9 banner | Text | Shown when a work is dormant: `"⚠ A slot is short, so a work sleeps. Choose which one sleeps with Sleep / Wake (the latest built sleeps by default)."` | No |
| A2 Right — Works | Work rows | Rows | Name (via `loc.resolve_data()`), level (plain layer-1 works have **no max level**, `AC-CA-03`; standing arrays show `level / Trận Pháp max`, and `"counts at n"` when over the skill cap), `"dormant"` when sleeping, **per-work fading clock** (`"⚠ Fading: loses a level in m season(s)"` when `fading == true`, `cave-abode.md:262`), effective gain, upkeep. **Layer-1 `Tụ Linh Trận` Great Gathering Array hook:** when the player's home stands at a completed, intact `tu_linh_dai_tran` with valid F5 access (`Free — Own Ground / Member / Patron / Honored` or active outsider yearly pass), displays the reduced yearly upkeep inline (`"yearly upkeep reduced by Tụ Linh Đại Trận"`) and its `TooltipLayer` `Breakdown` shows the exact hyperbolic step **`× 1/(1 + 0.20(1+R))`** (`min 1` LT) and F5 access status. Beneath the outsider yearly pass `Toggle`, always prints the inline zero-debt auto-pause disclosure: **`"Auto-pauses with zero debt if you leave, lack stones, become hostile, or the monument falls Unpaid/Damaged"`** (never hover-only), plus a persistent amber `⚠` `Inline warning banner` when `auto_paused == true`. Craft & companion deep-links: `earth_fire_furnace` → `[Open Workbench ›]`, `talisman_altar` → `[Open Talisman Workshop]`, `beast_pen` → `[Manage Companions]` | `[Raise…]` (`Confirm in place`: cost, materials, seasons; share works keep element; standing array emits `formation_build`; craft works note `0` seasons & `burn_craft`), `[Sleep]` / `[Wake…]` (rule 9 swap while slot short), deep-link buttons, and (for eligible non-free outsiders at a sect-held `tu_linh_dai_tran`) an opt-in yearly access `Toggle` armed with Cancel-first `Confirm in place` when `fee > 0` |
| A2 Right — Monument | Slot header & disclosure | Section heading + subtitle | Heading `MONUMENT` + explicit non-slot subtitle: **`"Uses dedicated monument slot — does not count against your abode work slots"`** (`great-projects.md` Rules 2 & 12) | Focusable `Section jumps` heading stop |
| A2 Right — Monument (State 1: Locked) | Residence lock note OR 2-row Abode checklist | Read-only text block / checklist rows | *Residence / starting room:* `"Own-ground Great Projects require a self-built or claimed Cave Abode (Grade ≥ 4 & Density ≥ 1.5) or a founded sect seat."` *Pre-qualifying Cave Abode:* 2 live rows with `✓`/`✗` marks: (1) `Abode Grade: X / 4` + **`[Raise Grade]`** jump link, (2) `Active Stacked Density: Y.YY / 1.50` (`TooltipLayer` `Breakdown` noting dormant works count `0`) + alternative line `Founded Minor Sect Seat: No` | `[Raise Grade]` scrolls/focuses `Home → [Raise to grade n…]` (disabled with tooltip reason if realm-locked or top grade); checklist rows focusable for `TooltipLayer` |
| A2 Right — Monument (State 2: Unlocked, Empty) | Eligible Project Picker | `Inline chooser` list of candidate rows (or empty-eligibility note) | Lists **only** project kinds eligible for the home place's quantified runtime `WorldDB` terrain/feature predicates or `great_projects.json` `place_overrides` (`ADR-0012`). Each row shows: English + Hán-Việt name (`loc.t` / `loc.resolve_data()`), stage count (`max_stages` `N_k`), `Permanent` (`◆` dark jade) vs `Upkept` (`⚙` dark gilt) `State pill`, F1 Stage-1 cost priced against `free_lvl = g + 2` (pre-sect) or `ceil(I / 2)` (post-sect) with `Breakdown` tooltip, build seasons (`seas0[k]`), F2 Earth-discounted seasonal upkeep (`tho_cut = clamp(Thổ × 0.004, 0, 0.9)`, min `1` LT, or `0` Permanent) with `Breakdown` tooltip, and Signature Landmark Perk preview. If `0` kinds match: `"This terrain supports no Great Project; relocate to a spirit vein, hill, peak, or found a sect seat."` | `[Commission Stage 1…]` per candidate row arms Cancel-first `Confirm in place` (initial focus `[● Cancel]`); disabled with themed **`LockBadge`** (`GameWindow.lock_badge()`, rosewood `#2A1A12` pill + `#C9A25A` brass rim + bone `#E8D9B5` theme lock glyph / `"Locked"`, zero raw OS lock emoji (U+1F512)) + reason under `Look-only lock`, `Away`, `province_project_busy`, or `Busy` |
| A2 Right — Monument (State 3: Active / In-Progress) | Monument Status Card | Parchment card + `State pill`s + stage pips | Monument name (English + Hán-Việt), holder label (`Own Ground (You)` / `Minor Sect Seat (<Sect>)`), `Permanent` vs `Upkept` pill, orthogonal Axis-1 `standing_state` pill (`○ Unbuilt`, `✓ Intact`, `⚠ Unpaid (X/4)`, `⚡ Damaged (eff. s−1)`) and Axis-2 `work_phase × work_mode` pill (`— Idle`, `◆ Funding: Stage s / Refinement +R / Repair`, `⚒ Building: Stage s / Refining +R / Repairing (m ssns)`), stage pips `1..N_k` + printed `+{R}` badge, active passive levers & Signature Landmark Perk status with `Breakdown` tooltips, and Earth-discounted upkeep line (`burn_great_project` pre-sect; cash + in-kind split post-sect) | Focusable `Breakdown` tooltip stops on stage pips, active levers, Signature Perk, and seasonal upkeep (`TooltipLayer.set_tip()`; zero `tooltip_text`) |
| A2 Right — Monument (State 3: Banners) | Grade-Drop Parity & Unpaid Banners | Persistent `Inline warning banner`s | *Grade-Drop Parity (when `stage >= 1` and pre-sect abode `< Grade 4` or `< Density 1.50`):* amber/brass `#6E4600` banner (`⚠`): `"Standing monument remains Active; future stages price at your current free level (g + 2). Commissioning a new Stage-1 monument requires restoring Grade ≥ 4 and Density ≥ 1.5."` *Upkept Unpaid:* `"⚠ Monument upkeep unpaid (X/4 seasons): effects paused; loses 1 refinement tier (or 1 stage) after 4 consecutive unpaid seasons. Pool & build progress saved."` | Focusable for screen-reader & `TooltipLayer` inspection (`free_lvl = g + 2` details) |
| A2 Right — Monument (State 3: Funding) | Shared Construction Pool & Inline Pledge Stepper | Recessed-trough `Progress bar` + `Inline chooser` / `SpinBox` + preset chips + commit button | `pool_lt / target_cost LT (pct%)`, `Remaining: rem_lt LT`, `ADR-0008` D4 note (`"Construction ticks at next season's province step once filled"`), numeric `SpinBox` clamped strictly to `[min(rem_lt, 100), min(rem_lt, player.linh_thach)]`, wrapping `HFlowContainer` preset chips `[Min]` `[+1,000]` `[+10,000]` `[Fill Pool]` (`>= 32×32` px), and live deduction line (`"Burns X LT via burn_great_project; remaining pool: Y LT"` / `"Fills pool — starts Z-season build"`) | `SpinBox` (IME-safe; Gamepad `A` edit / `D-Pad` step / `B` exit), preset chips, and `[Pledge X LT…]` armed with Cancel-first `Confirm in place`; disabled with themed **`LockBadge`** (`GameWindow.lock_badge()`, zero raw OS lock emoji (U+1F512)) under `Look-only lock`, `Away`, `Busy`, or insufficient stones |
| A2 Right — Monument (State 3: Building / Idle) | Build Countdown OR Work-Order Actions | `Progress bar` (building) OR action buttons (idle) | *When `work_phase == "building"`:* countdown bar `"Building <Stage s / Refinement +R / Repair>: m season(s) remaining"` (or `"Paused — upkeep unpaid (m season(s) saved)"`). *When `work_phase == "idle"`:* shows next eligible work button with locked F1/F6 cost (`Breakdown` tooltip) & build seasons: `[Start Next Stage…]` (`stage < N_k`, undamaged), `[Start Refinement +R…]` (`stage == N_k`, intact), or `[Open Repair…]` (`standing_state == "damaged"`) | Action buttons arm Cancel-first `Confirm in place`; disabled with themed **`LockBadge`** (`GameWindow.lock_badge()`, zero raw OS lock emoji (U+1F512)) + reason under `Look-only lock`, `Away`, `province_project_busy`, or `Busy` |
| A3 | Reply strip | Text + button | Last action's result lines or refusal/busy notice (including Monument commission, pledge, work-order, and access toggle outcomes) | `[Dismiss]`; `AccessibilityServer.LIVE_POLITE` live region (`LIVE_ASSERTIVE` on refusal/error) |

### Information Hierarchy

1. Grade, slots, and urgent upkeep/fading warnings (abode grade, works, and Upkept monument `X/4` clocks — what limits or threatens the home).
2. Installed Layer-1 works, their active gains (including `Tụ Linh Trận` yearly upkeep reduction at a completed `tu_linh_dai_tran`), and craft/companion deep-links.
3. Own-Ground Monument Slot status (`Locked` checklist, `Unlocked` terrain-eligible picker, or `Active/Funding/Building` card + Shared Construction Pool + Grade-Drop Parity).
4. Next grade, active clamps, and what Layer-1 work to build or raise next with full cost and slot count.

## States & Variants

| State | What changes |
|---|---|
| At home, cave abode | As wireframe: two-column `1440 px` layout; Clamps shows `"none: no cap holds a gain back"` (no layer-1 density cap); Right column hosts `Works` followed by `Monument` |
| At home, residence | No Raise (fixed grade: `"Rent or buy a better one, or open a cave abode"`); no grade upkeep; Clamps shows `"Settled density clamped at 1.80"` whenever `settled_density_cap` applies (or lifted `< 2.10` cap at a completed `tu_linh_dai_tran`); `Monument` panel enters **Locked (Residence)** read-only state |
| Away | Read-only: every mutating action (including Monument `[Commission Stage 1]`, `[Pledge]`, `[Start Next Stage]`, `[Start Refinement +R]`, `[Open Repair]`) disabled with themed **`LockBadge`** (`GameWindow.lock_badge()`, rosewood `#2A1A12` pill + `#C9A25A` brass rim + bone `#E8D9B5` theme lock glyph / `"Locked"`, zero raw OS lock emoji (U+1F512)) and `"You are away: travel home to change it"`; `ProvinceWindow` renders `holder_kind == "player"` monuments strictly read-only with `[Open Abode Monument ›]` so the `Away` lock cannot be bypassed remotely; craft/companion links reflect away rules (`RefiningWindow` portable furnace / `BeastsWindow` always reachable; `talisman_altar` at-home banner notes away) |
| Upkeep short / Work fading | Unpaid warning in A1 shows `grade_fade_seasons - unpaid` seasons before grade drop; each unpaid upkept work row shows `"⚠ Fading: loses a level in m season(s)"`; after a grade fall the Rule 9 banner appears on next open |
| Rent / Claim confirm (Move / Abandon hook) | `"… It becomes your home; your current home is left."` (`take_residence` / `claim_abode` leaves the old home, `cave-abode.md` Rule 10). **If an own-ground monument stands (`stage >= 1` or `pool_lt > 0`)**: `Confirm in place` applies **`interaction-patterns.md` Multi-warning merge** (Cancel-first) appending: **`"Permanent stages stay with this place; Upkept stages will pause and decay after 4 unpaid seasons."`** (and noting burned `pool_lt` is non-refundable if `pool_lt > 0`) |
| No home | No-home view (`RENT HERE`, `OPEN A CAVE ABODE`, `CLAIM`); `Monument` panel and `[Monument]` jump button are hidden |
| No painting for home place | Hero shows `PlaceholderArt` (magenta stripes, `"PLACEHOLDER"`, place name as label), never a stand-in that looks finished (`design/ux/interaction-patterns.md` Hero painting / `.agents/rules/`). Cause: `home_place.art == -1` or `res://assets/art/places/<art>.webp` missing. Plate and tiles still show |
| Compact (window width `<= ui_windows.json compact_width`, `1500 px`, e.g. `1280×720`) | Two-column body stacks into **one column** (`Home → Clamps → Build / Rent / Claim → Works → Monument`), tile grid switches from 4 columns to **`2×2`**, section jump bar and Monument pledge preset chips wrap cleanly via `HFlowContainer`, hero keeps its `180 px` height |
| Slot short | Latest built work is dormant (`dormant` label + Rule 9 banner); `[Sleep]` / `[Wake…]` swaps appear. Own-ground monument uses its dedicated slot and is **never** forced dormant by abode slot loss |
| Raise pending | `"Raising to grade n: takes effect next season"`; `[Raise to grade…]` disabled |
| **Monument — Locked (Pre-Qualifying Abode)** | Self-built/claimed abode with `(grade < 4 OR active_stacked_density < 1.50)` and not a founded minor sect seat: shows 2-row live checklist (`Abode Grade: X / 4` + `[Raise Grade]` jump; `Active Stacked Density: Y.YY / 1.50` / `Founded Minor Sect Seat: No`); commissioning blocked (`abode_requirements_not_met`) |
| **Monument — Unlocked, Empty Slot (`unbuilt`)** | Shows terrain-eligible `Inline chooser` picker with F1 cost (`free_lvl = g + 2` pre-sect or `ceil(I / 2)` post-sect), F2 Earth-discounted upkeep, build seasons, and Signature Perk preview. If `0` kinds match the home tile's terrain/features, shows explicit empty-eligibility message (`"This terrain supports no Great Project; relocate to a spirit vein, hill, peak, or found a sect seat."`) |
| **Monument — Active / Funding Pool** | Shows orthogonal `standing_state` × `work_phase` × `work_mode` pills, stage pips `1..N_k` + `+{R}`, `Breakdown` tooltips, Shared Construction Pool bar, and clamped inline pledge stepper (`[min(rem_lt, 100), min(rem_lt, player.linh_thach)]`). If `player.linh_thach < min(rem_lt, 100)`, `[Pledge]` disables with explicit stone shortfall reason |
| **Monument — Building / Paused** | Shows `seasons_left` countdown bar (`ADR-0008` D4: ticks at S6). If `standing_state == "unpaid"`, countdown displays `"Paused — upkeep unpaid (<seasons_left> season(s) saved)"` while preserving `pool_lt` and `seasons_left` |
| **Monument — Upkept Unpaid (`X/4`) / Permanent Damaged** | Upkept unpaid shows `⚠ Unpaid (X/4)` pill + persistent warning banner (`effective_stage = 0`, all levers & Signature Perk paused; loses 1 `R` or 1 `stage` at `4` consecutive unpaid seasons). Permanent war/beast-tide setback shows `⚡ Damaged (eff. s−1)` pill + `[Open Repair…]` (`repair_cost = 0.5 × stage_cost`, `repair_seasons = max(1, ceil(build_seasons / 2))`) |
| **Monument — Grade-Drop Parity (`cave-abode.md` Rule 9 & `great-projects.md` Rule 12)** | Pre-sect abode drops below Grade `4` or active density `< 1.50` while a monument stands (`stage >= 1`): renders persistent brass/amber banner (`"Standing monument remains Active; future stages price at your current free level (g + 2). Commissioning a new Stage-1 monument requires restoring Grade ≥ 4 and Density ≥ 1.5."`); standing monument stays `"intact"` with full effects |
| **Monument — Province Project Busy (`province_project_busy`)** | Another Great Project in the same province currently has `work_phase != "idle"`: `[Commission Stage 1]`, `[Start Next Stage]`, `[Start Refinement +R]`, and `[Open Repair]` disable with themed **`LockBadge`** (`GameWindow.lock_badge()`, zero raw OS lock emoji (U+1F512)) and tooltip `"Blocked: another Great Project in this province (<place>) is currently funding or building (max 1 per province)"` |
| **Home at Completed `Tụ Linh Đại Trận`** | `Tụ Linh Trận` row in `Works` displays reduced yearly upkeep and `TooltipLayer` `Breakdown` step `× 1/(1 + 0.20(1+R))` (`min 1` LT) + F5 access status (`Free — Own Ground / Member / Patron / Honored` or outsider yearly pass `Toggle`); beneath the `Toggle`, always prints the inline zero-debt auto-pause disclosure (`"Auto-pauses with zero debt if you leave, lack stones, become hostile, or the monument falls Unpaid/Damaged"`), plus a persistent amber `⚠` `Inline warning banner` if `auto_paused == true` |
| Action refused | Session's reason renders in `A3 Reply strip` (`LIVE_ASSERTIVE`); view re-reads `GameQuery.abode(s)` and `GameQuery.abode_great_project(s)` after every action |
| Event waiting | Look-only lock: all mutating actions (including Monument commission, pledge, work start, and outsider access toggle) disabled with themed **`LockBadge`** (`GameWindow.lock_badge()`, rosewood `#2A1A12` pill + `#C9A25A` brass rim + bone `#E8D9B5` theme lock glyph / `"Locked"`, zero raw OS lock emoji (U+1F512); `"Locked while an event waits"`); Z7 event card opens over the screen as a modal |
| **Busy / Action Running (`BackgroundCall`)** | All mutating buttons and pledge stepper inputs disabled while off-thread job runs; `TooltipLayer.busy: Callable` returns `true` (blocking hover reads against the session); `Esc` is consumed and updates `A3 Reply strip` with `loc.t("err.busy.season_resolving")` (`"Not while the season resolves."`) |
| **Error / Read Failure** | If `GameQuery.abode(s)` returns an error or unavailable home record, A2 renders an inline error banner describing the failure with **`[Retry]`** (re-invokes read) and **`[← Back to map]`** recovery buttons — never a blank frame or crash. If only `GameQuery.abode_great_project(s)` returns `{ok: false, error}`, the `Monument` inset renders an inline error banner with **`[Retry]`** while the rest of `AbodeScreen` stays usable |

## Interaction Map

| Input | Action |
|---|---|
| `A` | Open (from map, suppressed when text input / IME is active or `letter_hotkeys` is off) / back |
| `Esc` | Follows `ADR-0005` `EscRouter.pick()`: covering modal → focused pledge `SpinBox` / IME blur (`InputGuards.is_text_input_active()`) → top `TooltipLayer` level → **4a. disarm armed `Confirm in place`** → **4b. collapse open `Inline chooser`** (element chooser, eligible Monument picker, or pledge stepper) → `← Back to map` (consumed with wait notice while busy) |
| `Q` / `F2` (Gamepad `Y`) | `tooltip_open`: opens `TooltipLayer` tooltip on focused control (Stat tiles, Home line, Density Breakdown, Clamps, `Tụ Linh Trận` upkeep Breakdown, Monument stage pips / levers / Signature Perk / cost & upkeep Breakdowns, Grade-Drop Parity banner, disabled controls) |
| `Tab`, `Shift+Tab`, `Up` / `Down` | Move focus across controls (and step pledge `SpinBox` with `↑/↓` or `←/→` when focused) |
| `Home` / `End`, `LT` / `RT` | Section jumps (`Home`, `Clamps`, `Build / Rent / Claim`, `Works`, `Monument`) |
| `Enter` / `Space` / click | Activate focused control (on Monument pledge `SpinBox`, `Enter` commits clamped value; on `[Raise Grade]`, jumps to `Home`) |
| Gamepad `A` / `B` / `D-Pad` | `D-Pad` navigates controls and preset chips (`[Min]`/`[+1,000]`/`[+10,000]`/`[Fill Pool]`); `A` activates (or enters edit mode on pledge `SpinBox`, where `D-Pad ←/→` steps and `B`/`A` exits edit mode — zero mouse precision needed); `B` backs out (same unwind stack as `Esc`) |

Every key is rebindable (`hud.md` Platform Adaptation). On this full screen the Z1 top bar boxes are tooltip-only.

**Focus order (deterministic 2-column traversal):**
`Z1` (tooltip-only focus stops) → `Z1a` (alert badges) → `← Back to map` (`hud.md:223`) → **4 Stat tiles** (`Grade → Slots → Upkeep/Rent → Density`) → **`A1b` Section jump bar** (`Home → Clamps → Build → Works → Monument`) → **Left column** (`Home`: `[Raise to grade…]`, `Density` tooltip stop, `[Leave this home]` → `Clamps`: clamp tooltip stops → `Build / Rent / Claim` rows left-to-right, top-to-bottom) → **Right column** (`Works`: each work row's buttons left-to-right, top-to-bottom, including `Tụ Linh Trận` Breakdown stop / outsider access toggle, deep-links / `[Raise…]` / `[Sleep]` / `[Wake…]` → **`Monument`**: heading → Grade-Drop Parity / Unpaid banner if present → Locked checklist `[Raise Grade]` OR Unlocked eligible candidate rows & `[Commission Stage 1…]` OR Active status card `Breakdown` stops → Shared Construction Pool `SpinBox` → preset chips `[Min] → [+1,000] → [+10,000] → [Fill Pool]` → `[Pledge X LT…]` OR idle work-order button `[Start Next Stage…]` / `[Start Refinement +R…]` / `[Open Repair…]`) → `A3 Reply strip` (`[Dismiss]`). On entry, focus lands on the first enabled control (`← Back to map` or primary action; or `Monument` heading when entered from a `holder_kind == "player"` Chronicle / Season Summary / news banner / Z1a alert link or from `ProvinceWindow`'s `[Open Abode Monument ›]` link); when `Confirm in place` arms, focus moves strictly to **`[● Cancel]`**; after a confirm or chooser closes, focus returns to its triggering row button.

## Data Requirements

**`ADR-0006` / `ADR-0012` / `ADR-0013` boundary:** Both `GameQuery.abode(s)` and **`GameQuery.abode_great_project(s)`** are **pure-peek** stateless reads returning deep copies (`duplicate(true)`), performing zero writes to `WorldDB` or `session.rng` and leaving `session.to_dict()` identical before/after. `GameQuery.abode(s)` is built from `CaveAbode` and `MapWorks` read-only helpers (`home_rec`, `slots`, `used`, `eff_level`, `can_raise`, `grade_cost`, `grade_upkeep`, `top_grade`, `MapWorks.cost`, `MapWorks.density`). `GameQuery.abode_great_project(s)` reads `db.table("great_projects")`, static definitions & `place_overrides` from `DataRegistry` (`assets/data/great_projects.json`, `schema_version: 1` per `ADR-0012` — runtime NEVER reads `design/` files), `CaveAbode` (`grade`, `free_level`, `tho_cut`), `MapWorks.density` (`seat_density` active stacked density), `Sects` (`is_founded_sect_seat`, `Institutions` `free_lvl`), and `Provinces` (`province_project_busy`). All mutating actions run exclusively off the main thread via `BackgroundCall` behind `TurnController`'s single-job busy guard (`TooltipLayer.busy` wired to that guard so zero session reads occur while a job is in flight). Density, Upkeep, Monument Cost/Upkeep/Perk, and `Tụ Linh Trận` upkeep-reduction tooltips render strictly from structured `Breakdown.to_dict().steps` formatted via dependency-injected `loc.fmt` / `loc.t()` (`ADR-0005` / `ADR-0013` — **never** `Breakdown.lines()`, `Breakdown._fmt()`, or `Breakdown.fmt()`).

`GameQuery.abode(s)` payload shape:
`{ok, error, has_home, here, home_place {id, name, art}, kind ("abode"|"residence"|"starting_room"), grade, slots, used, upkeep, pending, unpaid, grade_fade_seasons, grade_fade_left, next {grade, cost, upkeep, slots, seasons, realm_ok}, works: [{key, id, kind ("work"|"array"), name_key, level, max, eff, dormant, fading, fade_left, gain, upkeep, stat, share, seasons_per_level, deep_link, gp_upkeep_cut: null | {active, multiplier, refinement, access_kind ("own_ground"|"member"|"patron"|"honored"|"outsider_pass"|"refused"), access_fee, toggle_eligible, toggle_enabled, auto_paused_reason_key, breakdown_steps}}], clamps: [{id, text_key, params, rule_ref}], density {total, land_match, breakdown_steps}, upkeep_breakdown_steps, catalogue: [{id, name_key, slots, stat, per_level, next_cost {lt, materials, seasons, ledger_tag}, upkeep, max (0 = none), free_level, surcharge, ok, reason_key, share}], rent: [...], claim: {...}}`.

`GameQuery.abode_great_project(s)` payload shape *(shares one canonical Great Project record projection helper with `GameQuery.province_great_projects(s, province_id)` in `province-panel.md`)*:
`{ok, error, has_home, home_kind ("abode"|"residence"|"starting_room"|""), here, unlocked, lock_reason_key, is_founded_sect_seat, req {grade, grade_min (4), density, density_min (1.5), grade_ok, density_ok, raise_grade_enabled, raise_grade_reason_key}, grade_drop_parity_active, free_lvl, free_lvl_source ("abode_grade"|"sect_institutions"), province_project_busy, busy_place_name, tho_cut, candidate_kinds: [{kind, name_key, name_han, max_stages, maintenance ("permanent"|"upkept"), stage1_cost, cost_breakdown, stage1_seasons, stage1_upkeep, upkeep_breakdown, lever_summary_key, perk_name, perk_desc, perk_breakdown}], record: null | {place_id, continent_id, kind, name_key, name_han, max_stages, maintenance, holder_id, holder_kind ("player"|"sect"), holder_name, holder_label_key, stage, refinement, effective_stage, standing_state ("unbuilt"|"intact"|"unpaid"|"damaged"), work_phase ("idle"|"funding"|"building"), work_mode (""|"stage"|"refinement"|"repair"), damaged_stage, target_cost, pool_lt, rem_lt, min_pledge (100), max_pledge, seasons_left, unpaid_seasons, ruin_seasons (4), upkeep_season, upkeep_breakdown, lever_breakdowns: [{label_key, value_text, breakdown_steps}], perk_unlocked, perk_name, perk_desc, perk_status ("locked"|"active"|"paused_unpaid"|"paused_damaged"), perk_breakdown, next_work: null | {work_mode ("stage"|"refinement"|"repair"), target_step, target_cost, cost_breakdown, seasons, ok, reason_key}}}`.

Actions dispatched via `BackgroundCall` (`GameSession.run()`): `raise_abode()`, `build_work(id, element)` (craft works record `seasons_per_level: 0` instant build and `MoneyLedger` `"burn_craft"` tag where specified), `formation_build(id)` (standing array's next level), `abode_sleep(id, wake)`, `take_residence(grade, buy)`, `claim_abode()`, **`commission_own_great_project(project_kind: String)`** (emitted exclusively from `AbodeScreen` for Phase-2 own-ground Stage-1 founding per `great-projects.md` Rule 15), **`pledge_great_project(place_id: String, amount: int)`**, **`start_great_project_work(place_id: String, work_mode: String, kind: String = "")`** (canonical 3-arg signature matching `province-panel.md`; passes `[place_id, work_mode, record.kind]` or `[place_id, work_mode, ""]` on an existing monument), and **`toggle_great_project_access(place_id: String, enabled: bool)`**.

| Data | Owner | Update Frequency / Trigger | Null Handling |
|---|---|---|---|
| Hero painting (`home_place.art`) | `PortraitPicker` / `WorldDB` (via `GameQuery.abode`) | On screen open, after `take_residence` / `claim_abode`, on locale/save swap | `art == -1` or missing `.webp` → `PlaceholderArt` (`"PLACEHOLDER"` + place name) |
| 4 Stat tiles (`Grade`, `Slots`, `Upkeep/Rent`, `Density`) | `CaveAbode` + `MapWorks.density` (via `GameQuery.abode`) | On screen open, after every completed action, on season rollover / `locale_changed` | No home → tiles hidden (no-home view shown); missing value → `"—"` |
| Home line & Here/Away status | `CaveAbode` + `GameSession` location | On screen open, after action, on season rollover / `locale_changed` | No home → `"You have no home yet."` |
| Unpaid & per-work fading clocks | `CaveAbode` (`unpaid`, `grade_fade_left`, `fading`, `fade_left`) | On screen open, after season rollover / upkeep payment | `unpaid == 0` → A1 warning hidden; `fading == false` → row fading badge hidden |
| Density & Upkeep `Breakdown` steps | `MapWorks.density` / `CaveAbode` (`Breakdown.to_dict().steps`) | Built once on screen open / action refresh (never rebuilt per hover frame) | Empty steps → tooltip shows base total only |
| Next grade (`next.cost`, `next.upkeep`, `next.slots`) | `CaveAbode` F1 / F2 | On screen open, after `raise_abode` / breakthrough / `locale_changed` | Top grade → `"The highest grade."`; residence → `"A residence's grade is fixed."` |
| Works list, M1/M2 deep-links, & `Tụ Linh Trận` `gp_upkeep_cut` | `CaveAbode` + `map_works.json` (layer 1) + `GreatProjects` (F4/F5) | On screen open, after build/raise/sleep/wake/toggle, on season rollover / return from sibling screens | Empty works → `"No works built yet."`; unbuilt craft work hides its deep-link; no completed `tu_linh_dai_tran` at home → `gp_upkeep_cut == null` (row renders standard yearly upkeep) |
| Clamps (`settled_density_cap`, etc.) | `MapWorks.density` + `GreatProjects` (`tu_linh_dai_tran` cap lift) | On screen open, after build/raise/sleep/wake/monument change | No active clamp → `"none: no cap holds a gain back"` |
| Build catalogue (`slots`, `seasons_per_level`, surcharge) | `DataRegistry` / `GameData` (`map_works.json` layer 1) | On screen open, after build/raise/grade change / `locale_changed` | All built → `"Every home work is built."` |
| Rent & Claim blocks | `MapWorks.rent` / `Travel & Map` rule 34 / `CaveAbode` F4 | On screen open (no-home or travel to settled/ruined place) | No residences → `"No residences here."`; no claimable abode → Claim block hidden |
| Own-Ground Monument eligibility, requirements (`req`), & `grade_drop_parity_active` | `GreatProjects` + `CaveAbode` + `MapWorks.density` + `Sects` (via `GameQuery.abode_great_project`) | On screen open, after raise/build/sleep/wake/monument action, on season rollover / `locale_changed` | `has_home == false` → Monument inset hidden; `unlocked == false` → Locked view (residence note or 2-row checklist); `candidate_kinds == []` → explicit empty-eligibility text |
| Eligible Monument candidates (`candidate_kinds[]`, F1 cost, F2 Earth upkeep, `perk_name`/`perk_desc`/`perk_breakdown`) | `DataRegistry` (`assets/data/great_projects.json`, `ADR-0012`) + `GreatProjects` (F1/F2/F4) | On screen open, after abode grade/density/purity change / `locale_changed` | Empty list → `"This terrain supports no Great Project; relocate to a spirit vein, hill, peak, or found a sect seat."` |
| Active Monument record (`record`, orthogonal states, pool, `seasons_left`, `unpaid_seasons`, `next_work`, `Breakdown` steps) | `GreatProjects` / `WorldDB` (`"great_projects"` table, `ADR-0011`) | On screen open, after commission/pledge/work-start, on season rollover / `locale_changed` (cached per refresh; never rebuilt per hover) | `record == null` (or `standing_state == "unbuilt"` & `work_phase == "idle"`) → renders Unlocked Empty Slot picker |
| Province concurrency lock (`province_project_busy`, `busy_place_name`) | `GreatProjects` + `Provinces` (`WorldDB`) | On screen open, after monument action, on season rollover | `false` → no province-concurrency lock; `true` with empty name → `"another place in this province"` |
| Busy / Event lock state | `TurnController` (`BackgroundCall` / `pending_blocker()`) | Live on job start/finish and Z7 event open/close | Idle + no event → normal interactive state |

## Events Fired

- Gameplay actions (routed to `MapScreen` → `TurnController` → off-thread `BackgroundCall` → `GameSession.run()`):
  - `action_requested("raise_abode", [])`
  - `action_requested("build_work", [work_id, element])`
  - `action_requested("formation_build", [array_id])`
  - `action_requested("abode_sleep", [sleep_key, wake_key])`
  - `action_requested("take_residence", [grade, buy])`
  - `action_requested("claim_abode", [])`
  - `action_requested("commission_own_great_project", [project_kind])` (Phase-2 own-ground Stage-1 founding action, emitted exclusively from `AbodeScreen` per `great-projects.md` Rule 15; locks `target_cost` in `work_phase = "funding"` at current `free_lvl`, sets `owner_player_id = player.id`)
  - `action_requested("pledge_great_project", [place_id, amount])` (pledges `min(rem_lt, 100) <= amount <= min(rem_lt, player.linh_thach)` via `MoneyLedger.player_pay(..., "", amount, "burn_great_project")`; transitions `"funding" → "building"` immediately when `rem_lt == 0`)
  - `action_requested("start_great_project_work", [place_id, work_mode, record.kind])` (canonical 3-arg signature `start_great_project_work(place_id: String, work_mode: String, kind: String = "")` matching `province-panel.md`, `work_mode ∈ {"stage", "refinement", "repair"}`; 3rd arg `kind` passes `record.kind` or `""` on an existing monument and opens `"funding"` pool at locked F1/F6 `target_cost`)
  - `action_requested("toggle_great_project_access", [place_id, enabled])` (opt-in yearly outsider pass on `Tụ Linh Trận` when homed at a sect-held completed `tu_linh_dai_tran` with `fee > 0`)
- Navigation signals (UI-only, zero `GameSession` / `WorldDB` writes):
  - `back_requested()`
  - `open_refining_requested({tab: 0, return_to: "abode"})` (from `earth_fire_furnace`)
  - `open_talisman_requested({initial_tab: "draw", return_target: "abode"})` (from `talisman_altar`)
  - `open_beasts_requested()` (from `beast_pen`, exits `FullScreenHost` and opens Z6 `BeastsWindow`)
  - Internal in-screen jump (`jump_to("home")` / `jump_to("monument")`, zero `GameSession` / `WorldDB` writes): from `A1b` section jumps and Locked Monument `[Raise Grade]` link.

## Transitions & Animations

The screen appears at once (`0 ms` slide). The hero painting, stat tiles, Monument stage pips, and `State pill`s are static
(zero looping shimmer or glow). `Section jumps` scrolling, expanding/collapsing the Monument eligible `Inline chooser` /
pledge stepper, Shared Construction Pool `Progress bar` fill updates after a confirmed pledge (never animated on initial
screen open), and the `A3 Reply strip` slide-in run over `motion_fast` (`150 ms`) and become **instant (`0 ms`) under
Reduced Motion** (`interaction-patterns.md:285`, honoring both `PlayerSettings.reduced_motion` and
`DisplayServer.accessibility_should_reduce_animation() == 1`).

## Input Method Completeness Checklist

- [x] Keyboard: every control (including `A1b` section jumps, Locked `[Raise Grade]` jump, Monument eligible picker, IME-safe pledge `SpinBox`, preset chips, Cancel-first `Confirm in place`, and `Tụ Linh Trận` outsider toggle) reachable in deterministic Tab/arrow order; `Q`/`F2` tooltips; `Esc` unwind stack
- [x] Mouse: everything clickable; hover tooltips via `TooltipLayer`
- [x] Gamepad: D-pad focus, `A` activate (plus `A` enter-edit / `D-Pad ←/→` step / `B` exit-edit on pledge `SpinBox` and direct `D-Pad` + `A` on preset chips — zero mouse-like precision required), `B` back/cancel, `Y` tooltip open, `LT`/`RT` section jumps across `Home · Clamps · Build · Works · Monument` (Partial)
- [x] No hover-only information: gains, costs, slot counts, dedicated-slot disclosure, fading/unpaid clocks, pool progress, Grade-Drop Parity, and states appear inline; all `Breakdown` tooltips open via `Q`/`F2` / `Y`

## Accessibility

- **Committed tier**: **Standard** (+ Reduced Motion + AccessKit for menus, panels, and HUD controls; `design/accessibility-requirements.md`).
- **Godot 4.7.1 AccessKit APIs (`ADR-0010`/`ADR-0005`)**:
  - `A3 Reply strip` outcomes, Monument picker/stepper expansion, and live pledge deduction previews set `Control.accessibility_live = AccessibilityServer.LIVE_POLITE` (never deprecated `DisplayServer.AccessibilityLiveMode`); Cancel-first `Confirm in place` arming (including Move/Abandon monument multi-warning), `Unpaid (X/4)` / `Damaged` urgent alerts, and refusal/error banners announce via `AccessibilityServer.LIVE_ASSERTIVE`.
  - OS accessibility queries (`DisplayServer.accessibility_should_reduce_animation()`, `accessibility_should_increase_contrast()`, `accessibility_screen_reader_active()`) are checked strictly via **`== 1`** (tri-state `int`: `-1` unsupported, `0` off, `1` on — never GDScript truthiness).
  - **Decorative Hero**: The Hero painting is explicitly marked decorative for AccessKit (`interaction-patterns.md:556-557`) so screen readers skip it without duplicating the window title, brass plate, and home line.
  - **Stat tiles & Monument controls**: Each of the 4 tiles exposes a clear `accessibility_name` (e.g., `"Upkeep 40 Spirit Stones per season"`, `"Slots 3 of 4"`); the Monument `Progress bar` exposes `PROGRESS_BAR` role with formatted ratio (`"Shared Construction Pool, 11,400 of 26,400 spirit stones, 43 percent"`); the pledge `SpinBox` uses `context_menu_enabled = false`, IME guard `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`, and paired visible label; every tooltip registers exclusively via **`TooltipLayer.set_tip()`** (zero built-in `Control.tooltip_text` anywhere on the screen).
- **Scale, text, hit targets, & contrast**: Follows the committed 2026-12-01 `design/art/art-bible.md` §7.11 recommended type scale (`11 / 12 / 14 / 16 / 18 / 22 / 28 px` — body typically `14–16 px`, secondary/tooltip detail `14 px`, micro-labels/badges `11–13 px`, headings `18–28 px`; **no hard minimum font-size floor** per 2026-12-01 ruling in `design/accessibility-requirements.md`), governed by **`>= 4.5:1`** text contrast, visual legibility review at `1280×720` and `1920×1080`, and **`75%–150%` `UiScale`** + automatic scaling above `1080p`; interactive buttons, tiles, section jumps, and pledge preset chips meet the **`>= 24×24` screen px (`>= 32` layout px)** hit-target floor; contrast **`>= 4.5:1`** for all text (dark ink `#2B2118` and amber `#6E4600` on `#E3D4AE` parchment; bone `#E8D9B5` on dark rosewood/jade/lapis/gilt/cinnabar `State pill`s — never `#C9A25A` brass or `#E0A040` wood-amber text on parchment) and **`>= 3:1`** for controls, stage pips, recessed-trough pool bars, icons, and double focus rings. At `1280×720` compact (`2×2` tiles, 1-column body), tile labels ellipsis-trim cleanly and Monument controls wrap rather than clipping.
- **Red-green colorblind & non-color cues**: Every state (`dormant`, `fading`, `unpaid`, `clamped`, `away`, `locked`, plus Monument `○ Unbuilt`, `✓ Intact`, `⚠ Unpaid X/4`, `⚡ Damaged`, `◆ Funding`, `⚒ Building`, `◆ Permanent`, `⚙ Upkept`, and `✓`/`✗` Grade/Density checklist rows) pairs explicit words and distinct glyphs (`⚠`, themed `LockBadge` via `GameWindow.lock_badge()` — rosewood `#2A1A12` pill + `#C9A25A` brass rim + bone `#E8D9B5` theme lock glyph / `"Locked"`, zero raw OS lock emoji (U+1F512), `✓`, `✗`, `◆`, `⚙`, `⚒`, `⚡`, `○`) alongside color, never relying on hue alone. Locked actions announce `"Locked: <reason>"`; work rows read `"<Work>, level <n>, <gain>, upkeep <u>[, fading in <m> seasons]"`; Monument status reads `"<Monument>, Stage <s> of <N>, refinement plus <R>, <standing_state>, <work_phase>, upkeep <u>"`; confirms announce full cost, `burn_great_project` irreversibility, and seasons with focus on `[Cancel]`.

## Localization Considerations

- **100% dependency-injected `Loc` (`ADR-0010`, `AC-GP-25`)**: Every UI label, Monument name (English + Hán-Việt), stage/perk summary, `Breakdown` step, refusal reason, and formatted number/currency routes through injected `loc.t()`, `loc.tn()`, `loc.resolve_data()`, and `loc.fmt.*` (never bare `tr()`, `tr_n()`, static `Loc.t()`, or an Autoload). Mid-save `vi ↔ en ↔ zh_CN` switching re-renders the entire `AbodeScreen` (including `Monument` and `Tụ Linh Trận` upkeep tooltips) with zero raw key strings or untranslated leftovers.
  - **Shared domain keys** (canonical across `province-panel.md`, `hud.md`, and `abode-screen.md`): `gp.kind.<key>.{name, name_han, stage.<n>, perk_name, perk_desc}`, `gp.state.{unbuilt, intact, unpaid, damaged}`, `gp.work.{idle, funding, building, stage, refinement, repair}`, `gp.maintenance.{permanent, upkept}`, `gp.access.{free_member, free_patron, free_unheld, free_honored, outsider_fee, refused_closed, refused_hostile}`, `gp.refusal.{below_min_pledge, exceeds_remaining, insufficient_stones, hostile_or_war, sect_closed, province_project_busy, look_only_lock, away, ineligible_terrain, grade_or_density_low}`, `history.great_project_{founded, stage, completed, refined, setback, repaired, decayed}`.
  - **Screen-specific chrome copy (`AbodeScreen` only):** `ui.abode.monument.*` (`ui.abode.monument.section_title`, `ui.abode.monument.slot_note`, `ui.abode.monument.locked_residence`, `ui.abode.monument.req_grade`, `ui.abode.monument.req_density`, `ui.abode.monument.req_sect`, `ui.abode.monument.raise_grade_jump`, `ui.abode.monument.empty_terrain`, `ui.abode.monument.grade_drop_banner`, `ui.abode.monument.unpaid_banner`, `ui.abode.monument.move_warning`, `ui.abode.monument.pool_label`, `ui.abode.monument.pledge_burn_note`, `ui.abode.monument.btn_commission`, `ui.abode.monument.btn_pledge`, `ui.abode.monument.btn_next_stage`, `ui.abode.monument.btn_refine`, `ui.abode.monument.btn_repair`, `ui.abode.monument.array_cut_note`, `ui.abode.monument.auto_pause_note`).
- **`+40%` expansion & `en_PSEUDO` budget**: All text containers accommodate **`+40%` expansion** over English source length and must pass `en_PSEUDO` (`««...»»`) layout verification with zero clipping at both `1280×720` (`100%`) and `1920×1080` (`150%` scale cap):

| Element | Max Char Budget (EN / `+40%`) | Overflow / Wrapping Behavior |
|---|---|---|
| A1 Home line | 72 / 100 chars | Word-wrap up to 2 lines inside `1440 px` (or compact width) |
| A1 Hero brass plate | 48 / 68 chars | Single line centered; word-wrap to 2 lines max in compact |
| A1 Stat tile label / value | 16 / 22 label · 20 / 28 value | Label ellipsis-trims at tile edge with full text in `TooltipLayer` tooltip; value wraps or uses compact `loc.fmt` |
| A1b Section jump button | 14 / 20 chars | `HFlowContainer` wraps cleanly to 2 rows in compact or `en_PSEUDO` (min `32 px` height) |
| A2 Work row (name, stats, clocks, `Tụ Linh Trận` cut line) | 64 / 90 chars per line | Multi-line word-wrap; action buttons wrap to a clean sub-row below on narrow/compact widths |
| A2 Build catalogue row | 96 / 135 chars | Word-wrap freely (2–3 lines); `[Build…]` stays right-aligned or wraps cleanly |
| A2 Monument dedicated-slot note & Grade-Drop / Unpaid banners | 150 / 210 chars | Full-width word-wrap (`AUTOWRAP_WORD_SMART`, 2–4 lines); never truncates parity or decay rules |
| A2 Monument candidate row (name, pills, cost, upkeep, perk) | 120 / 168 chars | Multi-line word-wrap; pills wrap in `HFlowContainer`; `[Commission Stage 1…]` wraps to sub-row cleanly |
| A2 Monument `State pill` & stage/refinement badge | 24 / 34 chars | `HFlowContainer` wraps pills across lines; Art Bible §7.11 micro-label/badge scale (`11–13 px`) bone on dark plate at `>= 4.5:1` contrast; never truncates `X/4` or `+R` |
| A2 Monument Shared Pool readout & pledge preset chips | 72 / 100 readout · 14 / 20 chip | Readout wraps freely; preset chips (`[Min]`, `[+1,000]`, `[+10,000]`, `[Fill Pool]`) wrap cleanly in `HFlowContainer` (`>= 32 px` height) |
| Confirm-in-place prompt & buttons (incl. Move/Abandon multi-warning) | 130 / 182 prompt · 16 / 22 button | Prompt dynamically expands and wraps (never clips merged warnings); `[● Cancel]` / `[Confirm]` wrap to next row if needed (min `32 px` height) |
| A3 Reply strip | 140 / 196 chars | Word-wrap up to 3+ lines (`72 px` min height); never truncates refusal reasons |

## Acceptance Criteria

- [ ] `[GdUnit]` `GameQuery.abode(s)` returns deep copies (`duplicate(true)`) including `home_place.art`, grade, slots, used, upkeep, `next {grade, cost, upkeep, slots, realm_ok}`, unpaid/fading clocks (`grade_fade_left`, per-work `fading`/`fade_left`), works (with optional `gp_upkeep_cut`), clamps, structured `Breakdown.to_dict().steps`, and catalogue rows with `slots`; calling it leaves `session.to_dict()` and `session.rng` unchanged.
- [ ] `[GdUnit]` A standing array over its Trận Pháp skill cap shows `"counts at n"` (plain layer-1 works show no max level); a dormant work shows `"dormant"` and gives nothing; an unpaid upkept work shows its remaining seasons before fading.
- [ ] `[GdUnit]` Raise grade, Raise work, and Build arm `Confirm in place` first and only emit on Confirm; share works open the element `Inline chooser`; away from home disables mutating actions with the away reason.
- [ ] `[GdUnit]` M1/M2 work deep-links: `earth_fire_furnace` emits `open_refining_requested({tab: 0, return_to: "abode"})`, `talisman_altar` emits `open_talisman_requested({initial_tab: "draw", return_target: "abode"})`, and `beast_pen` emits `open_beasts_requested()` (exiting `FullScreenHost` to Z6 `BeastsWindow`).
- [ ] `[GdUnit]` `EscRouter` & `TooltipLayer.busy`: `Esc` closes covering modal → blurs focused pledge `SpinBox` / IME → top `TooltipLayer` tooltip → **4a. disarms armed `Confirm in place`** (without collapsing an open chooser) → **4b. collapses open `Inline chooser`** → emits `back_requested`. While a `BackgroundCall` job is busy, all mutating buttons are disabled, `TooltipLayer.busy.call()` returns `true`, and `Esc` is consumed with `"Not while the season resolves."`.
- [ ] `[GdUnit]` Error state: when `GameQuery.abode(s)` returns an error/unavailable payload, A2 renders the inline error banner with working `[Retry]` and `[← Back to map]` buttons without crashing.
- [ ] `[GdUnit]` Hero, tiles & AccessKit: valid `home_place.art` renders the painting; `art == -1` or missing file renders `PlaceholderArt`; Hero is marked decorative for AccessKit; all 4 tiles wire `TooltipLayer.set_tip()` (zero `tooltip_text`), expose accessible names, and switch from 4 columns to `2×2` (with single-column stacked body) under `compact_width` (`1500 px`); `A3 Reply strip` sets `AccessibilityServer.LIVE_POLITE`.
- [ ] `[GdUnit]` Screen builds in `< 50 ms` on headless test hardware and keeps UI frame time `<= 16.7 ms` during actions.
- [ ] `[Screenshot]` Standalone `AC-CA-21` & illustrated evidence in `production/qa/evidence/`: capture (1) two-column `1440 px` grade-3 cave abode with a dormant work and fading warning at `1920×1080`, (2) non-sect residence displaying an active `settled_density_cap` (`1.80`) clamp line, (3) compact `1280×720` (`2×2` tiles + stacked single-column body), (4) starting home at `1920×1080`, and (5) placeholder-art hero (`art == -1`); nothing clips and long rows wrap cleanly.
- [ ] `[Screenshot]` Localization `+40%` / `en_PSEUDO`: verify `AbodeScreen` under `--locale=en_PSEUDO` at `1280×720` (`100%`) and `1920×1080` (`150%` scale cap) — every string carries `««...»»` (zero hardcoded text) and zero `»»` closers clip.
- [ ] `[Manual]` `75%` and `150%` UI scale; contrast `>= 4.5:1` text / `>= 3:1` controls; red-green colorblind verification; NVDA reads locked actions with reasons, tile names, and polite reply-strip announcements while skipping the decorative Hero.

**Great Projects (`#49`) Phase-2 Own-Ground Monument Criteria (`AC-GP-19`, `AC-GP-25`):**

- [ ] **AC-AB-GP-01** `[GdUnit]` Pure-Peek Query & Dedicated Slot Separation (`ADR-0006`, `AC-GP-19`). **GIVEN** a player at home in a Grade-4 self-built Cave Abode with `5/5` full ordinary work slots and active stacked density `1.60` on a peak matching `tinh_that`, **WHEN** `GameQuery.abode_great_project(s)` runs and `AbodeScreen` renders `Monument`, **THEN** `GameQuery.abode_great_project(s)` returns a deep copy (`duplicate(true)`) leaving `session.to_dict()` and `session.rng` identical, the `Monument` panel displays `"Uses dedicated monument slot — does not count against your abode work slots"`, lists only eligible candidates (`tinh_that` priced at `free_lvl = 4 + 2 = 6`, `10,000` LT, `2` seasons, `0` LT Permanent upkeep), and enables `[Commission Stage 1…]` despite `5/5` ordinary work slots being full.
- [ ] **AC-AB-GP-02** `[GdUnit]` Locked States, `[Raise Grade]` Jump, & Zero-Eligibility Empty State (`AC-GP-19`). **GIVEN** (a) a player living in a rented/bought residence, **WHEN** opening `AbodeScreen`, **THEN** `Monument` renders the read-only note (`"Own-ground Great Projects require a self-built or claimed Cave Abode (Grade ≥ 4 & Density ≥ 1.5) or a founded sect seat."`) with zero commission buttons; **GIVEN** (b) a Grade-3 self-built abode at active density `1.20` (not a founded minor sect seat), **THEN** `Monument` renders the 2-row checklist (`✗ Abode Grade: 3 / 4` with working `[Raise Grade]` jump focusing `Home → [Raise to grade 4…]`, and `✗ Active Stacked Density: 1.20 / 1.50` plus `Founded Minor Sect Seat: No`) and refuses commissioning (`abode_requirements_not_met`); **GIVEN** (c) a qualifying Grade-4 abode (`density >= 1.50`) on a tile matching `0` project predicates, **THEN** `Monument` displays `"This terrain supports no Great Project; relocate to a spirit vein, hill, peak, or found a sect seat."`.
- [ ] **AC-AB-GP-03** `[GdUnit]` Commission, Shared Construction Pool Stepper, Cancel-First Confirm, & `EscRouter` (`ADR-0005`, `AC-GP-19`). **GIVEN** an unlocked own-ground slot on an eligible tile, **WHEN** activating `[Commission Stage 1…]`, **THEN** `Confirm in place` arms with initial focus on `[● Cancel]` and emits `action_requested("commission_own_great_project", [project_kind])` only on `[Confirm]`; **GIVEN** an own-ground monument in `work_phase == "funding"` (`rem_lt = 2,500`, `player.linh_thach = 1,200`), **WHEN** interacting with the inline pledge stepper, **THEN** input clamps strictly to `[100, 1,200]` (or exact `rem_lt` when `0 < rem_lt < 100`), preset chips (`[Min]`, `[+1,000]`, `[+10,000]`, `[Fill Pool]`) update the live `burn_great_project` preview without mutating state, `[Pledge X LT…]` arms Cancel-first `Confirm in place` and emits `action_requested("pledge_great_project", [place_id, amount])` on `[Confirm]`, filling `rem_lt == 0` transitions display to `work_phase == "building"` (`seasons_left` countdown), and `Esc` unwinds strictly in order: `SpinBox blur → TooltipLayer → 4a disarm armed Confirm in place → 4b collapse open Inline chooser/stepper → Back to map`.
- [ ] **AC-AB-GP-04** `[GdUnit]` Earth-Discounted Upkeep, Grade-Drop Parity, Canonical 3-Arg `start_great_project_work`, Province Busy, `Away` / `Look-Only Lock` (`LockBadge`), & Move Warning (`AC-GP-19`). **GIVEN** (a) an own-ground Upkept `dan_lo` Stage 3 with player Earth purity `75` (`tho_cut = 0.30`), **THEN** seasonal upkeep displays `338` LT (`Breakdown` showing `C_base = 96,480`, `u_gp = 0.5%`, `tho_cut = 30%`, `burn_great_project`) and unpaid upkeep shows `⚠ Unpaid (X/4)` with the `ruin_seasons = 4` warning banner; **GIVEN** (b) a Grade-4 abode with standing Stage-1 `tinh_that` that drops to Grade `3`, **THEN** `Monument` displays the persistent brass/amber Grade-Drop Parity banner (`"Standing monument remains Active; future stages price at your current free level (g + 2)..."`), keeps `standing_state == "intact"`, prices `[Start Next Stage…]` at `free_lvl = 5` and emits the canonical 3-arg **`action_requested("start_great_project_work", [place_id, "stage", record.kind])`** (and `[place_id, "refinement", record.kind]` / `[place_id, "repair", record.kind]` on completed/damaged fixtures), and blocks new Stage-1 commissions (`gp.refusal.grade_or_density_low`); **GIVEN** (c) `here == false` (`Away`), `province_project_busy == true`, or active `pending_blocker`, **THEN** Monument commission/work-order/pledge buttons disable with themed **`LockBadge`** (`GameWindow.lock_badge()`, rosewood `#2A1A12` pill + `#C9A25A` brass rim + bone `#E8D9B5` theme lock glyph / `"Locked"`, zero raw OS lock emoji (U+1F512)) and explicit reason (`gp.refusal.away`, `gp.refusal.province_project_busy`, `gp.refusal.look_only_lock`); **GIVEN** (d) initiating `take_residence` or `claim_abode` while an own-ground monument stands, **THEN** the Cancel-first `Confirm in place` merges `"Permanent stages stay with this place; Upkept stages will pause and decay after 4 unpaid seasons."`.
- [ ] **AC-AB-GP-05** `[GdUnit]` Layer-1 `Tụ Linh Trận` Yearly Upkeep Reduction Breakdown, Inline Auto-Pause Disclosure, & Monument Error Recovery (`ADR-0005`, `ADR-0013`). **GIVEN** a player whose home stands at a completed intact `tu_linh_dai_tran` (`stage = 5, R = 1`) with valid F5 access (`own_ground` / `member` / `patron` / `honored` / active `outsider_pass`) and an installed `Tụ Linh Trận` work, **WHEN** inspecting `Works` and opening `Tụ Linh Trận`'s `TooltipLayer` `Breakdown`, **THEN** it renders the exact hyperbolic multiplier `× 1/(1 + 0.20(1+1)) = ×0.714` (`min 1` LT) and F5 access status strictly from `Breakdown.to_dict().steps` + `loc.fmt` (zero `Breakdown.lines()` or `Control.tooltip_text`), and for non-free outsiders prints the zero-debt auto-pause disclosure (`"Auto-pauses with zero debt if you leave, lack stones, become hostile, or the monument falls Unpaid/Damaged"`) inline beneath the yearly pass `Toggle` (never hover-only); **GIVEN** `GameQuery.abode_great_project(s)` returning `{ok: false, error: ...}`, **THEN** the `Monument` inset displays an inline error banner with a working `[Retry]` button while the rest of `AbodeScreen` remains interactive.
- [ ] **AC-AB-GP-06** `[GdUnit]` Mid-Save Locale Hot-Switch (`AC-GP-25`, `ADR-0010`) & Performance Budget. **GIVEN** an active life with an own-ground Great Project in `Funding` and `Intact` states, **WHEN** switching locale mid-save (`vi ↔ en ↔ zh_CN`), **THEN** every Monument heading, candidate English + Hán-Việt name, `State pill`, `Breakdown` line, Grade-Drop Parity banner, Move warning, and refusal reason re-renders cleanly via injected `loc.t` / `loc.resolve_data()` with zero raw key strings or untranslated leftovers; `AbodeScreen` with the `Monument` panel builds in `< 50 ms` headless and keeps UI frame time `<= 16.7 ms` during pledge/stepper edits.
- [ ] **AC-AB-GP-07** `[Screenshot]` Phase-2 Monument Visual, Compact, & `+40%` `en_PSEUDO` Evidence (`1920×1080` & `1280×720`). Capture retained screenshots in `production/qa/evidence/` proving: (1) `1920×1080` two-column `AbodeScreen` with `Monument` in Locked (2-row checklist), Unlocked Picker, Active Funding Pool (pledge stepper + Cancel-first confirm), and Grade-Drop Parity + `⚠ Unpaid (2/4)` states; (2) `1280×720` compact single-column fold (`<= 1500 px`, `2×2` tiles, wrapping section jumps and pledge preset chips); (3) `Tụ Linh Trận` `TooltipLayer` `Breakdown` showing `× 1/(1 + 0.20(1+R))`; and (4) `--locale=en_PSEUDO` at `1280×720` (`100%`) and `1920×1080` (`150%` scale cap) with zero clipping, `>= 4.5:1` text / `>= 3:1` control contrast, non-color state legibility under Coblis red-green simulation, and NVDA traversal.

## Open Questions

- Leaving an abode has no session command yet (rule 10 runs on opening, claiming, or renting another home): shown greyed with its explanation until the command lands.
- Opening a cave abode requires a wilderness tile pick on the map (map lens): the no-home view explains how; the lens is not built yet.
- **Spirit Fields (#14 `spirit-herbs.md` / `AC-CA-05`) & Guidance Plant Plan (#35 `guidance-layer.md`)**: when Spirit Fields land as home works inside `AbodeScreen`, integrate `#35` `Advisor.plant_plan(s)` (`B_remaining`, manual-sow downgrade warning, `+1` plot delta, and next `herb_growth_pct` step hint) and the `GameSession.apply_plant_plan()` handoff into the Spirit Fields section.
- Previous owner link on a claimable abode waits until `claim` read data carries an `owner_id` (decided 2026-11-24).
- Both the 4 stat tiles and the text home line are kept (decided 2026-11-24: tiles give at-a-glance figures; home line carries full wording).
