# UX Spec: Sect Window

> **Status**: **Approved 2026-11-30** (independent Round 2 /ux-review: 0 blockers; synced to M0/M1/M2 decisions)
> **Author**: Claude (ux-designer role)
> **Last Updated**: 2026-11-30
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial (`design/ux/hud.md` Platform Adaptation)
> **Accessibility Tier**: Standard (+ Reduced Motion, AccessKit; committed 2026-11-22 in `design/accessibility-requirements.md`)
> **Template**: UX Spec (lean: the headings of the earlier person spec; `design/ux/person.md` is superseded by `design/ux/character-sheet.md`)
> **Related ADRs**: `ADR-0005` (`TooltipLayer` & `EscRouter`), `ADR-0006` (`GameSession` read-only boundary & `BackgroundCall`), `ADR-0008` (Provinces, uncapped seat buildings & 1-season lag), `ADR-0010` (`Loc` / `LocaleFormat`), `ADR-0012` (`GameData` single-reader config), `ADR-0013` (structured `Breakdown.to_dict().steps` tooltips)
> **GDDs & Specs read**: `design/gdd/sects.md` (rules 19–22, 19b, 20b–20d, F10, F11, F13, F20; line 765 hostile refusal), `design/gdd/provinces.md` (`ADR-0008` uncapped buildings & 1-season `Provinces.season` lag), `design/gdd/market.md` (line 47–48 `Embargoed`/`Closed` vs `Hostile` `W4`), `design/gdd/artifact-refining.md` (Rule C1 terminology, `Luyện khí phòng` commissions), `design/gdd/talismans.md` (*Phù Lục Đường* workshop), `design/gdd/formations.md` (sect formation teaching), `design/gdd/localization.md` (Rule C1), `design/ux/hud.md` (elements 5, 35, sect bubble, central motion helper), `design/ux/talisman-screen.md` (line 84 deep-link), `design/ux/refining-window.md` (lines 35, 77 deep-link), `design/art-bible.md` (§4 contrast)
> **Patterns used**: Side panel with history (62 % illustrated wide variant), Sticky header and pinned action bar, Section jumps (`GameWindow.section_in()`), Confirm in place, Reply strip, Look-only lock, Link styles, Will / won't badge and Refusal note (greyed Promote, Join, Leave, Learn, or workshop buttons explain why and stay focusable), Nested lockable tooltip + structured `Breakdown` (`ADR-0005`/`ADR-0013` for F10/F11 multipliers and seat facility bonuses), Hero painting, Portrait frame and round medallion, Icon tile, Wood ground and parchment inset (all documented in `design/ux/interaction-patterns.md`).
> **Illustrated layout (user 2026-11-24, round-3 mock-up `prototypes/ui-mood/out/r3-sect-l.png`, "Yes, build it")**: seat place-catalogue painting as a hero banner (`assets/art/places/<continent id>.webp`) with name, Hán name and gloss on a dark cartouche; head's portrait beside kind line, Head and Seat links, Access & Standing status pill, and four icon tiles (`Founded`, `Members`, `Treasury`, `Holds`); `Your place` above `Notable members` in member view (`sect_window.gd:126–129`); each section as a parchment inset on the dark wood ground. Width: 62 % of the screen.

---

## Purpose & Player Need

"Where do I stand in my sect, what does the next rank need, what facilities and formations does the sect offer, and am I barred from its territory?" For a member: rank, contribution and standing, the next rank's gate as a checklist, `Promote`; the sect's seat, leader, members, treasury, specialty, territory, seat province facilities (including *Phù Lục Đường* and *Luyện khí phòng* workshops), formations taught, and `Leave` (on good terms or desert). For a loose cultivator (*tán tu*) or outsider: the sect's standing/access status (`Open` / `Embargoed` / `Closed` / `Hostile`), whether it would take the player and why not, `Join`, formations taught, and the Great Sects with `Visit the seat…`.

## Player Context on Arrival

From the sect contribution box (Z1 element 35, when in a sect), the Sect button (Z2) or `S`, the sect bubble on the map (at a sect seat), or a sect name link in another window. Usually after missions (contribution rose), when arriving at a sect's seat to join, learn a formation, or use a seat workshop, or when checking why a market/commission is refused (`Embargoed` / `Hostile`).

## Navigation Position

A Z6 window of `WindowHost` (`Side panel with history`, 62 % width). Subject: a `sect_id`, or `""` for the player's sect (or the sect seated here when loose). Links open `CharacterWindow` (`person`), `PlacesWindow` (`place`), `ProvincePanel` (`province`), another `SectWindow` (`sect`), or M1 full-screen crafting workshops (`TalismanScreen` via `talisman_hall`, `RefiningWindow` via `artifact_forge`).

## Entry & Exit Points

| Entry | Opens at |
|---|---|
| Contribution box (el. 35), Sect button (Z2), `S` | The player's sect; a loose cultivator's view when none |
| Sect bubble at a seat | That sect |
| A sect link (`CharacterWindow`, `PlacesWindow`, `ProvincePanel`, `Other sects`) | That sect |

Exits: `×` / `Esc` (`EscRouter.pick()` — tooltip → armed confirm → close), history (`Alt+←/→`), person/place/sect/province links, M1 workshop deep-links (`Open Talisman Workshop ›`, `Open Artifact Refining ›`), or the action bar (`Character ›`, `Places ›`). A person link (Head or notable member) opens `CharacterWindow` via `open_requested("person", id)`; the hero banner, head portrait, and medallion images are decorative and not links.

## Layout Specification

### ASCII Wireframe (Member View — Reconciled with `sect_window.gd` & M1 Sync)

The window is 62 % of the screen wide. The body sits on the dark wood ground (`Illustrated.ground`). Order as built and synced:

```text
+-----------------------------------------------------------------------+
| < >  Sect: Thanh Vân Tông                                         [x] |  S1 frame
| You: outer disciple · contribution 85 · standing 12   [Access: Open]  |  S2 sticky header
|-----------------------------------------------------------------------|
| +-------------------------------------------------------------------+ |  S3 body, scrolls
| |  hero: seat place painting (220 px; 150 px compact)               | |
| | [Thanh Vân Tông 青雲宗 / gloss]  dark brass-edged cartouche       | |
| +-------------------------------------------------------------------+ |
| +---------+ +-------------------------------------------------------+ |
| | head    | | Great sect · chính đạo · sword arts   [Open / Hostile]| |  Head block inset
| | portrait| | Head: Trần Vân (link) · Nguyên Anh                    | |
| | 160x200 | | Seat: Thanh Vân Sơn (link) · region                   | |
| |(130x165 | | [Founded] [Members] [Treasury] [Holds]                | |  4 tiles (2x2 compact)
| |compact) | +-------------------------------------------------------+ |
| +---------+                                                           |
| YOUR PLACE (inset — above Notable Members so Promote sits high)       |
|  Ladder: [▶ outer] · inner · elder · head                             |
|  Next: inner disciple                                                 |
|   ✗ realm Luyện Khí of Trúc Cơ — not met                              |
|   ✗ contribution 85 of 400 — not met                                  |
|   ✓ standing 12 of 0 — met                                            |
|  [Promote — realm Trúc Cơ needed; …]                                  |
| NOTABLE MEMBERS (inset)                                               |
|  (o) Name (link)                (o) Name (link)                       |  56 px medallions
|      rank · realm                   rank · realm                      |  2 cols (1 compact)
| THE SECT (inset): Levels, Regions held, Liege (link)                  |
| SEAT FACILITIES — PROVINCE BUILDINGS (inset, ADR-0008)                |
|  Seat province: Thanh Vân [View Seat Province ›]                      |
|  Note: New construction & upkeep act next season (Provinces.season).  |
|  · Phù Lục Đường (Talisman Hall) Lv.3 (+9)  [Open Talisman Workshop ›]|
|  · Luyện khí phòng (Artifact Forge) Lv.2 (+6)[Open Artifact Refining ›]|
|  · Gathering Array Lv.4 (+12) · Spirit Fields Lv.3 …                  |
| FORMATIONS TAUGHT (trận đồ) (inset)                                   |
|  [shape] Bát Quái Trận (Bát Quái) · G2 · Inner · 300 contrib [Learn…] |
|  [shape] Trường Xà Trận · G1 · Outer · ✓ Known                        |
| OTHER SECTS (inset)                                                   |
|  Hắc Phong Môn (link)  [====|        ] −40 (hostile)                  |  center-0 meter + word
| SERVICES (inset): not in the game yet                                 |
| LEAVING (inset)                                                       |
|  [Leave on good terms…]  [Desert…]                                    |
|-----------------------------------------------------------------------|
| reply strip (polite live region)                                      |  S4
| [Character ›]  [Places ›]                              [Promote ↓]    |  S5 action bar
+-----------------------------------------------------------------------+
```

- **Loose-cultivator view**: `S2` shows `"Loose cultivator (tán tu)"` and pill `"You belong to no sect (tán tu)."`. With a sect seated here, the hero, head block (including Access & Standing Status pill), `NOTABLE MEMBERS`, **`SECT HERE`** (`can_join` checklist + `[Join]`), `THE SECT`, `SEAT FACILITIES`, `FORMATIONS TAUGHT`, `OTHER SECTS`, and **`GREAT SECTS`** (2-column cards — 1 column in compact — with seat painting, sect link, path, specialty, members, seat & region, and **`Visit the seat…`** emitting `action_requested("travel_place", [seat_id])`, or `"You are at its seat"` when co-located) follow; `S5` pins primary gold **`Join ↓`** on the far right. With no sect seated here there is no hero: a compact status strip reads `"Sect here: none"` (`"No sect has its seat here. Sects recruit only at their seat."`) above `OTHER SECTS` and `GREAT SECTS`.
- **Other-sect view**: `S2` shows a right-aligned pill `"Not of this sect · Standing: N"` plus any `W4` Access/Standing pill (`Embargoed` / `Closed` / `Hostile`). Hero, head block, `NOTABLE MEMBERS`, `JOINING` (when loose and at seat), `THE SECT`, `SEAT FACILITIES`, `FORMATIONS TAUGHT`, and `OTHER SECTS` follow; no `YOUR PLACE` or `LEAVING`.

### Component Inventory

| Zone | Component | Type | Shows | Interactive |
|---|---|---|---|---|
| S2 | You / Outsider status line | Text / Pill | Member: `"You: <rank> · contribution <N> · standing <N> [(hostile)]"`; Loose: `"Loose cultivator (tán tu)"`; Other: `"Not of this sect · Standing: N"` | `TooltipLayer.set_tip()` with structured `Breakdown` (`ADR-0013`) for F11 `price_mult` / `owner_mult` and contribution/standing rules |
| S2 / Head block | Access & Standing Status pill (`W4`) | Icon + Pill (non-color) | Displays sect access & standing state: **`Open`**, **`Embargoed`** (`openness == 0`), or **`Closed`** (`market.md:47`) — explaining outsiders are barred from public stalls, Pavilion, Auctions, and Master Refiner Commissions (members exempt); and **`Hostile (standing <= −30)`** (`sects.md:765`) — explaining internal sect stock, services, formation teaching, and Master Refiner Commissions are refused (while public *phường thị* remains open at worse F11 pricing unless `Embargoed`/`Closed`, `market.md:48`) | Focusable; `TooltipLayer.set_tip()` carries F11 `price_mult` & `owner_mult` `Breakdown.to_dict().steps` |
| S3 Hero | Banner | Framed painting + cartouche | Seat's place painting (`assets/art/places/<continent id>.webp`), `220 px` high (`150 px` compact); dark brass-edged cartouche (`>= 4.5:1` contrast) shows name, Hán name, gloss. Missing painting: `PlaceholderArt` named for the sect | Decorative (not focusable; skipped by AccessKit) |
| S3 Head block | Head portrait | Framed painting | Head's portrait, `160×200` (`130×165` compact); missing portrait: `PlaceholderArt` `"No painting yet"`. Absent when sect has no head | Decorative (not focusable; tooltip via `TooltipLayer.set_tip()` on hover) |
| S3 Head block | Kind line & Links | Heading + Link rows | `"Great / minor sect · alignment · specialty"`; `"Head: <name> · <realm>"` (`open_requested("person", id)`); `"Seat: <place> · <region>"` (`open_requested("place", id)`) | Person link (`"Open <name>"`), Place link |
| S3 Head block | Icon tiles | 4 focusable tiles | `Founded` (year), `Members`, `Treasury` (linh thạch), `Holds` (`N` regions; tooltip lists names or `"no region"`). 4 across (`2×2` in compact). Accessible name: `"<label> <value> <note>"` (`interaction-patterns.md:584`) | Focusable for `TooltipLayer` tooltip; no click action |
| S3 Your place | Ladder & Next rank gate | Flow + Checklist | Rank ladder from `GameData.file("world_generation")` / `sects_members.json` with current rank pill `▶ <rank>`. Checklist for F13 realm, contribution, and standing: `✓` / `✗` + have/need + `"met"` / `"not met"` (never color alone). At head step: shows session reason + `"the head's trial is not in the game yet"`. Notes that sect missions are a season focus on the map | None |
| S3 Your place | Promote | Button + `Confirm in place` | Enabled when gate met and not locked; arming opens `"Promote to <rank>? Spends <N> contribution."` (`[Confirm] [Cancel]`, initial focus `[Cancel]`). Disabled button stays focusable with refusal reason tooltip | `action_requested("promote", [])` on confirm |
| S3 Notable members | Medallions | 2-col grid (1 compact) | Up to `sect.notables` (default 4) living members sorted by sect rank then realm: `56 px` decorative medallion (`PlaceholderArt` if missing), `"Open <name>"` `LinkButton`, `"rank · realm"`. Section omitted when empty | Name link opens `CharacterWindow` |
| S3 The sect | Facts | Key-value rows | Development track levels, regions held (count + names), liege sect link | Liege link (`open_requested("sect", id)`) |
| S3 Seat facilities | Province buildings (`ADR-0008`) | Inset + Rows + Workshop buttons | Unified uncapped buildings on the seat province (`ADR-0008` D4/D6: `free_level = ⌈T / 2⌉`, `track_surcharge = ×2`, pooled workforce upkeep order: production → logistics → society → cultivation → great projects). Each row shows building name, level, and `+3/level` facility bonus `Breakdown` tooltip (`ADR-0013`). Header shows **`"View Seat Province ›"`** (`open_requested("province", seat_province_id)`) and explicit **one-season lag note**: `"New construction and upkeep take effect at next season's Provinces.season step."` **`talisman_hall` (*Phù Lục Đường*)** carries **`"Open Talisman Workshop ›"`** (opens `TalismanScreen` Tab 1, non-stacking with home *Phù Án*, `talisman-screen.md:84`). **`artifact_forge` (*Luyện khí phòng*)** carries **`"Open Artifact Refining ›"`** (opens `RefiningWindow` Tab 1/3, hosting Master Refiner Commissions, `refining-window.md:35, 77`). Both workshop buttons disable with `🔒` / reason tooltip (staying focusable) when not co-located at the seat, under `Look-only`, or refused under `W4` (`Embargoed`/`Closed` for outsiders or `Hostile` `st <= -30`) | `open_requested("province", id)`, `open_requested("talisman", ...)`, `open_requested("refining", ...)`, `Breakdown` tooltips |
| S3 Formations taught | Formation rows (*trận đồ*) | Inset + Rows + Confirm | Shown for members and outsiders alike (`teaching` non-empty): formation shape thumbnail, name + Hán-Việt name, grade, required rank, contribution price; known formations show **`✓ Known`**; otherwise **`Learn…`** arms `Confirm in place` (`"Learn <name> for N contribution?"`). Disabled with reason tooltip (rank, realm, Trận Pháp, contribution, `"Join <sect> to learn it"`, `Hostile` `st <= -30`, or `Look-only`) while staying focusable | `action_requested("learn_formation", [formation_id])` on confirm |
| S3 Other sects | Standing rows + meter | Links + center-0 meter | Every sect with non-zero standing with player: sect link + centered horizontal meter (`−100..+100`) with center `0` tick, red/green bar, **signed number**, and **band word** (`hostile` / `neutral` / `friendly`) — never color alone | Sect links (`open_requested("sect", id)`) |
| S3 Great sects (loose) | Great sect cards | 2-col grid (1 compact) | Seat painting (`PlaceholderArt` if missing), sect name link, path/alignment, craft/specialty, member count, seat & region, and **`Visit the seat…`** button (`"You are at its seat"` when co-located; locked with `🔒` under `Look-only`) | Sect link; `action_requested("travel_place", [seat_id])` |
| S3 Sect here / Joining (loose) | Join checklist + button | Checklist + Confirm | `can_join` reasons as `✗` lines (at seat, realm floor, recruit standing line, not in a sect); `[Join]` arms `Confirm in place` when eligible | `action_requested("join_sect", [sect_id])` |
| S3 Services | Placeholder notice | Read-only text | `"Services bought with contribution (residence, treasure loans, teaching) are not in the game yet."` (rule 19a) | No |
| S3 Leaving | Leave & Desert | 2 buttons + Confirm | `"Leave on good terms…"` (ends membership & rank; standing stays) and `"Desert…"` (applies F10 fall `−40`, capped at `−30`, printing `"standing falls from <now> to <after>"` and `"it will treat you as hostile"` when `<= −30`). Both arm `Confirm in place` | `action_requested("leave_sect", [false \| true])` |
| S4 | Reply strip | Status strip | Result lines of `Promote`, `Join`, `Leave`, `Learn formation`, or `Visit the seat`; `AccessibilityServer.LIVE_POLITE` | Dismiss |
| S5 | Action bar | Pinned bar | Left: `[Character ›]`, `[Places ›]`; spacer; far right: primary gold **`Promote ↓`** (member below top rank; subdued outline + reason tooltip if ineligible/locked) or **`Join ↓`** (outsider at seat; reason tooltip if refused) via `GameWindow.bar_jump()` | Navigation & jump to decision |

### Information Hierarchy

1. **Player standing, access status (`W4`), and immediate decision**: `S2` status line + `Access & Standing` pill (`Embargoed`/`Closed`/`Hostile`), `Your place` (positioned directly above `Notable members` so `Promote` is reachable without deep scrolling), and far-right action-bar jump (`Promote ↓` / `Join ↓`).
2. **Sect identity, people, and facilities**: Hero banner, head block & tiles, notable members, sect facts, `ADR-0008` seat province buildings (with M1 workshop deep-links), and formations taught.
3. **Diplomatic context and exit**: Other sects standing meters, Great Sects cards (loose), services note, leaving/deserting.

## States & Variants

| State | What changes |
|---|---|
| Member | As wireframe; `Your place` sits above `Notable members`; far-right `Promote ↓` jump |
| Loose cultivator | Loose header pill; `Sect here` + `Join ↓` when at a seat (or slim `"Sect here: none"` strip when away); `Great sects` 2-column cards with `Visit the seat…` |
| Viewing another sect | `"Not of this sect · Standing: N"` pill; no `Your place` or `Leaving`; player sees all facts (project see-everything rule); `Joining` appears only if loose and at seat |
| Embargoed / Closed / Hostile (`W4`) | Non-color Access & Standing pill/banner in `S2` / Head block: **`Embargoed`** (`openness == 0`) or **`Closed`** bars outsiders from public stalls, Pavilion, Auctions, and Master Refiner Commissions (members exempt); **`Hostile`** (`st <= −30`) refuses internal sect stock, services, `Learn…` formation teaching, and Master Refiner Commissions (`artifact_forge` / `talisman_hall` workshop buttons disabled with refusal reason tooltip; public *phường thị* remains open at worse F11 pricing unless `Embargoed`/`Closed`) |
| No sect painting / head / notable portrait | `PlaceholderArt` stripes with explicit label/tooltip (`"PLACEHOLDER · No portrait yet"` / `"No painting yet"`), never a finished-looking stand-in; no head omits frame & Head link; empty `notables` omits section |
| Compact (`viewport < 1500 px`, e.g. `1280×720`) | Hero `150 px`, head portrait `130×165`, 4 tiles in `2×2`, Notable members & Great Sects cards in 1 column; **text stays at `>= 16 px` floor at `100%` scale** |
| After leaving | Re-reads into loose view; focus returns to first control; HUD contribution box fades out (instant under Reduced Motion) |
| Gate met / Highest rank | `Promote` enabled + gold `Promote ↓`; at highest rank `"You hold the highest rank"` replaces gate and `Promote ↓` hides |
| Confirm armed | `Confirm in place` row opens under button (initial focus `[Cancel]`, `AccessibilityServer.LIVE_ASSERTIVE`); `Esc` or Cancel disarms with zero mutation |
| Action refused | Session reason shown in `S4` reply strip (`LIVE_ASSERTIVE` for refusals); view re-reads after every committed job |
| Event waiting (`Look-only`) | `Promote`, `Join`, `Leave on good terms…`, `Desert…`, `Learn…` (formation teaching), `Visit the seat…`, and M1 workshop deep-links (`Open Talisman Workshop ›`, `Open Artifact Refining ›`) are all disabled with `🔒` + blocking-event reason in tooltip and accessible name |
| Busy / Action resolving (`BackgroundCall` active) | All mutating buttons disabled (preventing double-submit per `ADR-0006`); zero `GameQuery` reads run; host-owned **`TooltipLayer.busy: Callable`** returns `true` so `TooltipLayer` calls no tip `Callable`s until `BackgroundCall` finishes (`ADR-0005:159`, `tooltip_layer.gd:29`) |
| Fallen sect | `"Fallen"` inset: `"Fell in year N: <cause>"`; no join/promote/learn/workshop actions |
| Error / Missing sect | Stale/missing `sect_id` (e.g. via history) or unexpected job error renders a safe parchment fallback notice (`"This sect record is unavailable."`) with `[Back]` and `[Close]` buttons — never crashes |

## Interaction Map

| Input | Action |
|---|---|
| `S` | Open / close Sect window |
| `Tab` / `Shift+Tab`, `Up` / `Down` | Move through header status pills, 4 icon tiles, Head/Seat links, `Your place` gate & `Promote`, `Notable members` name links, `The sect` / `Seat facilities` workshop buttons, `Formations taught`, `Other sects`, `Great sects`, `Leaving`, and `S5` action bar |
| Gamepad `D-pad` | **Row-major** navigation across the `2×2` / `1×4` tile grid, 2-column `Notable members` medallion grid, 2-column `Great sects` card grid (1-column in compact), and vertical lists |
| `Enter` / Click / Gamepad `A` | Activate button, arm/confirm `Confirm in place`, or follow link / M1 workshop deep-link |
| `Q` / `F2` / Hover / Gamepad `Y` | Open `TooltipLayer` tooltip or structured `Breakdown` (`TooltipLayer.ACTION` = `Q`/`F2`; Gamepad `Y` opens a locked tooltip with focus inside it per `hud.md:829`) |
| `Alt+←` / `Alt+→`, Mouse 4 / 5 | Step backward / forward through `WindowHost` history |
| `Home` / `End`, Gamepad `LT` / `RT` | Section jumps across body headings in order (`Your place`, `Notable members`, `The sect`, `Seat facilities`, `Formations taught`, `Other sects`, `Great sects`, `Services`, `Leaving`); `Home` jumps to first heading, `End` to last |
| `Esc` / Gamepad `B` | Exact **`EscRouter.pick()`** precedence (`ADR-0005`): **1.** close top level of `TooltipLayer` → **2.** disarm armed `Confirm in place` (`cancel_inline()`, returning focus to trigger button) → **3.** close panel (returning focus to opener) |

Decorative images (hero banner, head portrait, medallion pictures) are never focus stops; the adjacent text links and focusable icon tiles carry focus. Z2's Sect button has no badge (`hud.md` element 5). Every key is rebindable (`hud.md` Platform Adaptation).

## Data Requirements

All live state enters via one pure read-only snapshot, **`GameQuery.sect(s, sect_id)`**, returning **`duplicate(true)` deep copies** (`ADR-0006`, leaving `to_dict()` and `session.rng` untouched; never calling `SectMembers.record()`, which mutates; never executing while `BackgroundCall` runs). All static configuration (`sect.notables`, `rank_ladder`, `rank_names`, `promotion`, building metadata) comes strictly through frozen **`GameData.file(...)`** (zero direct `FileAccess` JSON reads per `ADR-0012`). All numeric stat/multiplier/bonus tooltips render from structured **`Breakdown.to_dict().steps`** formatted via `loc.fmt` inside `TooltipLayer.set_tip()` — never built-in `tooltip_text` and never `Breakdown.lines()`/`Breakdown.fmt()` in `src/ui/` (`ADR-0005`, `ADR-0013`).

| Element | Source / `GameQuery.sect(s, sect_id)` Path | Owner System | Update Trigger | Null / Missing Handling |
|---|---|---|---|---|
| View mode | `mode` (`"member"` \| `"loose"` \| `"other"`) | SectMembers (`#26`) | Open; after job; End turn | Defaults to `"loose"` if no sect |
| Sect identity & facts | `sect: {id, name, name_han, gloss, kind, alignment_name, specialty, specialty_name, status, founded_year, fell_year, cause, seat {id, name}, region, seat_art, members, treasury, levels, regions [names], liege {id, name}}` | Sects (`#26`) + Travel & Map (`#25`) + Art Pipeline (`assets/art/places`) | Open; after job; End turn | `sect == {}` → loose overview; `seat_art == -1` or missing art → `PlaceholderArt`; `liege == null` → omit Liege row; `regions == []` → `"no region"` |
| Head of sect (deduplicated) | `sect.head: {id, name, realm_label, portrait}` | Sects (`#26`) + Art Pipeline (`assets/portraits`) | Open; after job; End turn | `head == null` → omit head portrait frame & Head link; missing `portrait` → `PlaceholderArt` `"No painting yet"` |
| Notable members | `sect.notables: [{id, name, rank, realm_label, portrait}]` (living, sorted rank desc → realm desc, capped by `GameData.file("ui_windows").sect.notables`, default 4) | Sects (`#26`) + Art Pipeline | Open; after job; End turn | `notables == []` → omit Notable members inset; missing `portrait` → `PlaceholderArt` stripes |
| Access & standing status (`W4`) | `access: {openness, embargoed, closed, hostile, hostile_threshold, price_mult_breakdown, owner_mult_breakdown}` (`Breakdown.to_dict()` structs for F11) | Sects (`#26`, F10/F11) + Market (`#20`, `market.md:47–48`) | Open; after job; End turn | Defaults to `openness = 2`, `embargoed = false`, `closed = false`, `hostile = false`, `hostile_threshold = -30` |
| Seat province & facilities (`ADR-0008`) | `seat_province: {id, name, co_located, lag_note, buildings: [{id, kind, name, level, free_level, surcharge_mult, bonus_breakdown, workshop_target?, can_open_workshop, workshop_refusal_reason?}]}` | Provinces (`#48`, `ADR-0008`) + Talisman (`#18`) / Refining (`#16`) | Open; after job; End turn (1-season lag via `Provinces.season`) | `seat_province == null` or `buildings == []` → omit or show `"No built seat facilities yet."`; workshop buttons absent if `talisman_hall`/`artifact_forge` not built, disabled with reason tooltip if `!co_located`, `Look-only`, or `W4` refused |
| Player membership & gate | `you: {rank, rank_name, contribution, standing, hostile}`, `ladder: [{rank, name, current}]`, `next: {rank_name, gate: [{label, have, need, met}], reachable, top, missing}` | SectMembers (`#26`, F13) | Open; after job; End turn | Absent in loose/other mode; `next.top == true` → `"You hold the highest rank"` |
| Join & Leave previews | `join: {here, ok, standing?, reasons}`, `leave_preview: {standing_now, desert_standing, desert_hostile, hostile_threshold}` | SectMembers (`#26`, F10) | Open; after job; End turn | `join == {}` when away from seat → slim `"Sect here: none"` strip; `leave_preview` omitted for non-members |
| Formations taught | `teaching: [{id, name, name_vi, grade, rank_req, price, known, can_learn, reasons, shape_icon}]` | Formations (`#17`) + Sects (`#26`) | Open; after job; End turn | `teaching == []` → omit `Formations taught` inset |
| Other sects & Great sects | `others: [{id, name, standing, hostile}]`, `great: [{id, name, seat_id, seat, region, alignment, specialty, members, seat_art, at_seat}]` | Sects (`#26`) + Travel (`#25`) | Open; after job; End turn | `others == []` → `"Other sects: none"` strip; `great == []` → omit in non-loose views |

- **M2 Phased `sects.md` (2026-11-25) Amendments**: Live M1 `can_join` checks seat presence, realm floor, recruit standing line, and non-membership. The 2026-11-25 `sects.md` additions — **Rule 19b** 5 special titles (`thai_thuong`, `chan_truyen`, `chap_su`, `khach_khanh`, `tap_dich`), **Rule 20b** `lineage` (sect methods & Đạo Đồ `tree_route`), **Rule 20c** F20 spiritual-root admission test (outer `>= 30`, outer→inner core `>= 45`, head `>= 50`), and **Rule 20d** `no-lean` talent/kin (`recruit_by`) admission — are explicitly scoped for **M2** and will surface as additional rows inside `Your place` / `Sect here` / `The sect` without altering the M1 contract.

## Events Fired

- **Session actions (via `BackgroundCall`, `ADR-0006`)**:
  - `action_requested("promote", [])`
  - `action_requested("join_sect", [sect_id])`
  - `action_requested("leave_sect", [desert: bool])`
  - `action_requested("travel_place", [seat_id])` (from Great Sects `Visit the seat…`)
  - `action_requested("learn_formation", [formation_id])` (from Formations taught `Learn…`)
- **Window & full-screen navigation**:
  - `open_requested("person", id)` (Head / notable member → `CharacterWindow`)
  - `open_requested("place", id)` (Seat → `PlacesWindow`)
  - `open_requested("sect", id)` (Liege / Other sects / Great sects → `SectWindow`)
  - `open_requested("province", seat_province_id)` (`"View Seat Province ›"` → `ProvincePanel`)
  - `open_requested("talisman", {"initial_tab": "draw", "return_target": "map"})` (`talisman_hall` → `TalismanScreen`)
  - `open_requested("refining", {"tab": 0, "return_to": "map"})` (`artifact_forge` → `RefiningWindow`)
  - `open_requested("character")` / `open_requested("places")` (`S5` action bar)

## Transitions & Animations

- **`WindowHost` enter/exit**: `motion_fast` (`150 ms`), collapsing to **`0 ms` (instant)** under Reduced Motion via `hud.md:870`'s central motion helper.
- `Promote ↓` / `Join ↓` section scrolls and HUD contribution-box fade-out after leaving also obey Reduced Motion (`0 ms`).

## Input Method Completeness Checklist

- [x] Keyboard: every control, tile, link, confirm, workshop deep-link, tooltip (`Q`/`F2`), section jump (`Home`/`End`), history (`Alt+←/→`), and `Esc` unwind
- [x] Mouse: everything clickable, hover tooltips, mouse 4/5 history
- [x] Gamepad: Partial — `D-pad` row-major across tile, medallion, and Great Sects grids, `A` activate/confirm, `B` `EscRouter` unwind/close, `Y` locked tooltip, `LT`/`RT` section jumps
- [x] No hover-only information: gates, access/hostile status, facility levels, 1-season lag note, and standing numbers/words are printed in text

## Accessibility

- **Committed Tier**: **Standard + Reduced Motion + AccessKit** (`design/accessibility-requirements.md`, committed 2026-11-22).
- **Typography Floor (Binding)**: **`>= 16 px`** for ALL panel text, headers, ladder rank pills, checklists, and compact layouts at `>= 100%` UI scale (`>= 14 px` strictly for secondary lines inside `TooltipLayer` tooltips & `Breakdown`s). Compact `< 16 px` font overrides are **strictly forbidden** *(Code follow-up note: remove `font_size = 13` / `15` overrides at `src/ui/windows/sect_window.gd:99, 286, 295, 314` so the `16 px` floor holds at `1280×720 @ 100%`)*.
- **Hit Targets**: **`>= 32×32 layout px`** (`>= 24×24 screen px` at `75%` scale per `hud.md:856`) on all buttons, links, and focusable tiles.
- **Contrast (Binding — Art Bible §4)**: **`>= 4.5:1`** contrast for all text on the hero dark cartouche, parchment insets, status pills, and subdued buttons (strictly forbidding `#C9A25A` gilt on parchment and `#84191B` on dark wood); **`>= 3:1`** contrast for icons, standing meter bars, and focus rings.
- **Never Color Alone**: Promotion/join gates pair `✓` / `✗` with `"met"` / `"not met"`; `W4` access status pairs an icon with `"Embargoed"` / `"Closed"` / `"Hostile"`; Other Sects standing meters pair red/green bars with a **center `0` tick + signed number + band word** (`"hostile"` / `"neutral"` / `"friendly"`).
- **Screen Reader (AccessKit, Godot 4.7.1)**:
  - Decorative hero banner, head portrait, and medallion images are skipped by AccessKit; person links expose **`"Open <name>"`**; icon tiles expose **`"<label> <value> <note>"`** (`interaction-patterns.md:584`); gate rows read `"contribution 85 of 400, not met"`.
  - **`Control.accessibility_live = AccessibilityServer.LIVE_POLITE`** on `S4` Reply strip (`control-manifest.md:152`).
  - **`Control.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE`** on armed `Confirm in place` consequence rows and refusal banners.
- **Valid `UiScale` Test Matrix (`accessibility-requirements.md:96`, `hud.md:769`)**: `1280×720` @ **`75%` / `100%`** (capped at `100%`, compact) and `1920×1080` @ **`75%` / `100%` / `150%`** (`150%` at `1920×1080`+ only; `>= 16 px` floor enforced at `>= 100%`).

## Localization Considerations

- **Routing (`ADR-0010`, `control-manifest.md:149, 162`)**: 100% of strings route through dependency-injected **`loc.t()`**, **`loc.tn()`**, **`loc.resolve_data()`**, and **`loc.fmt.*`** — **zero bare `tr()`, `tr_n()`, or `TranslationServer.translate()`** in `src/ui/` *(existing `tr()` calls in `sect_window.gd` migrate during M0/M1 l10n pass)*.
- **Rule C1 Refining Terminology (`localization.md` Rule C1, `artifact-refining.md:590`)**: Preserve the authored province building proper noun **`"Luyện khí phòng"`** (`province_buildings.json`), while ALL workshop action buttons, headers, and tooltips MUST use **"Artifact Refining"** (*Luyện Bảo* / *Luyện Chế*) and **Way of Artifacts** (*Khí Đạo*) — never bare `"Luyện Khí"` as a refining label.
- **Expansion Budget**: All rows, pills, cards, and confirm copy accommodate **`+40%` expansion (`en_PSEUDO`)** by word-wrapping with zero clipping.

| UI Element | Base (EN/VI) Max Chars | `+40%` (`en_PSEUDO`) Budget | Overflow Behavior |
|---|---:|---:|---|
| S2 `You` / outsider status line | 62 | 87 | Word-wrap; pill wraps to 2nd row if needed |
| Hero cartouche (name + Hán + gloss) | 44 (name+Hán) / 60 (gloss) | 62 / 84 | Cartouche grows vertically; never clips |
| Kind line (`kind · alignment · specialty`) | 48 | 67 | Word-wrap inside head inset |
| 4 Icon tiles (`label` / `value`) | 14 / 16 | 20 / 22 | Tiles expand / `2×2` in compact |
| Ladder rank names | 18 each | 25 | `HFlowContainer` wraps pills |
| Promotion / Join gate row | 54 | 76 | Word-wrap (`AUTOWRAP_WORD_SMART`) |
| Seat facility row + 1-season lag note | 56 (row) / 76 (note) | 78 / 106 | Word-wrap; action button wraps cleanly below if narrow |
| Action bar buttons (`Character ›`, `Promote ↓`) | 16 | 22 | Button grows horizontally; `BarSpacer` absorbs slack |
| Confirm-in-place consequence copy | 110 | 154 | Confirm container grows vertically; never clips |

## Acceptance Criteria

- [ ] `[GdUnit]` `GameQuery.sect(s, sect_id)` returns `duplicate(true)` deep copies containing deduplicated `sect.head`, `mode` (`member`/`loose`/`other`), `access` (`openness`, `embargoed`, `closed`, `hostile`, F11 `price_mult_breakdown`/`owner_mult_breakdown`), `seat_province` (`id`, `buildings`, `lag_note`), `notables` (living only, rank desc → realm desc, capped at `sect.notables`), `ladder`, `next`, `join`, `leave_preview`, `others`, `great`, and `teaching`, leaving `to_dict()` and `session.rng` unchanged (never calling `SectMembers.record()`).
- [ ] `[GdUnit]` Promotion gate lists F13 realm, contribution, and standing with `✓`/`✗` + `"met"`/`"not met"`; `Promote` is enabled strictly when all gate items are met, reachable, and not `Look-only`; at head step displays session reason + `"the head's trial is not in the game yet"`.
- [ ] `[GdUnit]` `Promote`, `Join`, `Leave on good terms…`, `Desert…`, and `Learn…` (formation teaching) all arm `Confirm in place` first (initial focus `[Cancel]`); only Confirm emits `action_requested(...)` with exact arguments.
- [ ] `[GdUnit]` `Desert…` confirm prints exact F10 desertion math inline: standing before, standing after **`−40` fall capped at `−30`**, and `"it will treat you as hostile"` whenever resulting standing is **`<= −30`**.
- [ ] `[GdUnit]` `W4` visibility & refusals: `Embargoed` (`openness == 0`) or `Closed` displays a non-color status pill/banner explaining outsiders are barred from public stalls, Pavilion, Auctions, and Master Refiner Commissions (members exempt); `Hostile` (`st <= −30`) displays a non-color hostile pill/banner and refuses internal stock, services, `Learn…` formation teaching, and Master Refiner Commissions; tooltip renders F11 `price_mult` / `owner_mult` via structured `Breakdown.to_dict().steps`.
- [ ] `[GdUnit]` `ADR-0008` Seat Facilities inset renders uncapped seat province buildings with `+3/level` facility bonus `Breakdown`, displays the explicit 1-season `Provinces.season` lag note, and emits `open_requested("province", seat_province_id)` from `"View Seat Province ›"`.
- [ ] `[GdUnit]` M1 workshop deep-links: `talisman_hall` (*Phù Lục Đường*) shows `"Open Talisman Workshop ›"` (`open_requested("talisman", ...)`) and `artifact_forge` (*Luyện khí phòng*) shows `"Open Artifact Refining ›"` (`open_requested("refining", ...)`, honoring Rule C1 wording); both disable with reason tooltip when not co-located, under `Look-only`, or refused under `W4`.
- [ ] `[GdUnit]` `Formations taught` lists `teaching` entries for members and outsiders alike with shape thumbnail, grade, rank, price, known `✓`, and `Learn…` confirm (disabled with reason tooltip for missing reqs, `Hostile`, or `Look-only`).
- [ ] `[GdUnit]` Loose view renders 2-column `Great sects` cards (1-column compact) with `Visit the seat…` emitting `action_requested("travel_place", [seat_id])` (or `"You are at its seat"` when co-located), and `Other sects` standing meters display center `0` tick + signed number + band word alongside bar color.
- [ ] `[GdUnit]` `Look-only` (`event_waiting`) disables `Promote`, `Join`, `Leave`, `Desert`, `Learn…`, `Visit the seat…`, and M1 workshop deep-links with `🔒` and reason in accessible name and tooltip.
- [ ] `[GdUnit]` Missing painting / head portrait / notable portrait renders `PlaceholderArt` (never a finished-looking stand-in); empty `notables` omits section; stale/missing `sect_id` renders the safe Error fallback notice with `[Back]`/`[Close]`.
- [ ] `[GdUnit]` `EscRouter.pick()` unwinds `TooltipLayer` → `cancel_inline()` (armed confirm) → close panel; zero built-in `Control.tooltip_text` and zero `Breakdown.lines()`/`fmt()` calls in `src/ui/`; while `BackgroundCall` runs, mutating buttons disable and host-owned `TooltipLayer.busy: Callable` returns `true` with zero session re-reads.
- [ ] `[GdUnit]` 100% of strings route via `loc.t()`/`loc.tn()`/`loc.resolve_data()`/`loc.fmt.*` (zero bare `tr()`); `+40%` `en_PSEUDO` wraps without clipping; read + build completes in **`< 50 ms`** headless.
- [ ] `[Screenshot]` Retained in `production/qa/evidence/ui-windows/`: **`1280×720 @ 75%` and `100%`** (compact, verifying `>= 16 px` text floor at `100%`) and **`1920×1080 @ 75%`, `100%`, and `150%`**, covering member, loose, and outsider/embargoed views — nothing clips, hit targets `>= 32×32 layout px`, contrast `>= 4.5:1` text / `>= 3:1` controls verified.

## Open Questions

- Sect services bought with contribution (`sects.md` rule 19a) have no session command yet: listed as `"not in the game yet"`.
- Missions are a season focus on the map, not a button here; `Your place` states so.
1. *(Decided 2026-11-24, UI owner)* The head (*tông chủ*) comes first among notables by rank sort and stays in both the head block and notables list.
2. *(Decided 2026-11-24, UI owner)* Cap of 4 notables (`ui_windows.json:sect.notables`) is kept; no `"see all members"` view.
3. *(Closed 2026-11-30)* `Your place` sits above `Notable members` in both spec and live code (`sect_window.gd:126–129`); Gamepad `D-pad` order on 2-column medallion and Great Sects grids is specified as row-major in Interaction Map.
4. *(Closed 2026-11-30)* Cartouche/parchment `>= 4.5:1` contrast, `>= 16 px` compact floor (code follow-up: remove `font_size = 13`/`15` overrides at `sect_window.gd:99, 286, 295, 314`), `"Open <name>"` link names, `"<label> <value> <note>"` tile names, and `UiScale` matrix checks are now binding requirements in Accessibility and Acceptance Criteria.
5. *(Closed 2026-11-24)* `interaction-patterns.md` includes Hero painting, Portrait frame & round medallion, Icon tile, and Wood ground & parchment inset.
6. **Project-wide gap**: `design/player-journey.md` does not exist yet (already tracked in `hud.md:1281`); arrival context was cross-checked against `hud.md`, `talisman-screen.md`, and `refining-window.md`.
