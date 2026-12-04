# UX Spec: Fight Screen

> **Status**: **Approved 2026-11-30** *(independent Round 2 `/ux-review`: 0 blockers; synced to M0/M1/M2 decisions; updated 2026-12-04 for 16 backgroundless element buff/debuff icons, borderless/arrow-free `FightChip`, `1280×720` chip trays, mechanical tooltips & `practice_fight` talisman wiring)*
> **Author**: user + ux-designer
> **Last Updated**: 2026-12-04
> **Journey Phase(s)**: Combat Resolution (aligned to HUD turn loop; no standalone `design/player-journey.md` yet)
> **Platform Target**: PC (Steam / Epic); keyboard and mouse, gamepad Partial (basic pad support, user 2026-11-22)
> **Visual direction**: Rosewood Campaign Table (`design/art/art-bible.md` §§2, 4, 7: dark rosewood board `#2A1A12`, lamp-warm parchment `#E3D4AE`–`#D8C7A0` log/columns)
> **Template**: UX Spec
> **Sources**: `design/gdd/combat.md`, `combat-defence.md`, `combat-damage-types.md`, `effects.md`, `formations.md`, `no-spatial-fight.md`, `talismans.md`, `spirit-beasts.md`, `thien-kiep.md`, `design/art/art-bible.md`, `design/accessibility-requirements.md`, `design/ux/interaction-patterns.md`, `design/ux/talisman-screen.md`, `design/ux/beasts-window.md`, `docs/architecture/ADR-0001`, `ADR-0005`, `ADR-0006`, `ADR-0010`, `ADR-0013`.
> The fight's events come from the pure `RefCounted` GDScript Combat Engine (`src/gameplay/combat/fight/`, immutable `FighterProfile`, `FightLogRow` allocated only when `log_enabled == true`, dual-engine parity with `tools/design/combat_sim/engine.py` per `ADR-0001`).

---

## Purpose & Player Need

The player arrives wanting to **see their build work, and understand why the fight went the way it did**. Fights are
auto-resolved (`combat.md`: the choices that decide a fight are made before it) and strictly **one side vs. one side with
no spatial positions or ranges** (`no-spatial-fight.md`; multi-fighter fights postponed), so the screen is for watching
and reading, not acting. It must make the build's engine visible: which art, talisman, or companion fired, which ward
stopped what, which stack or curse grew, and when a step, feed, or empower went off. Without it a loss is only a number,
and the concept's promise ("you can explain exactly why it works") fails.

---

## Player Context on Arrival

The game sends the player here after Fight Preparation (Foreseen or Ambush) or directly on a Blind encounter (sect duel,
ambush, hunt, Heavenly Tribulation). In Foreseen and Ambush fights they have just set their arts, wards, prep talismans,
*Phù Bảo* Safety Latch, and per-fight companion toggles and are eager to see the plan hold. Fights are frequent from
mid-game, so the screen must be quick to read and quick to skip.

---

## Navigation Position

- **Foreseen / Ambush**: World / event → Fight Preparation → **Fight screen** → Result screen → back to the caller (event, map, sect).
- **Blind**: World / event → **Fight screen** (skips Fight Preparation) → Result screen → back to the caller.
Context-only: never opened from a menu. A **replay** of a past fight may reopen it from the Result screen or a fight
history (see Open Questions).

---

## Entry & Exit Points

| Entry source | Trigger | Context carried |
|---|---|---|
| Fight Preparation (`Foreseen`) | `"Begin"` | Both sides' loadouts, laid/carried formation (`100%` laid or `70%` carried), Offense/Defense prep toggles, *Phù Bảo* Safety Latch (`SAFE` / `ARMED`), per-fight companion overrides, and fight request (situation, shares, seed) |
| Fight Preparation (`Ambush`) | `"Begin"` | Both sides' loadouts with carried formations (`70%`), prep toggles, *Phù Bảo* Safety Latch (starts `SAFE` on Prep), per-fight companion overrides; foe's diagram shape shows with `"?"` nodes until each fires |
| Direct encounter (`Blind`) | Event starts a Blind fight (skips Fight Preparation) | Current saved loadout as it stands; both formations carried at `50%`; Prep OFF; *Phù Bảo* governed by persistent `blind_auto_arm`; header displays `<= 24`-char badge `"Blind · Prep OFF"` and Combat Log opening line prints the full Blind notice |
| Heavenly Tribulation (`#22`) | Wave trigger | Multi-wave fight request carrying live `run_remaining[slot]` and `run_pb_charges` (`1`/wave max while `ARMED`) |
| Result screen / fight history | `"Watch again"` | The recorded fight (`FightResult`, `FightLogRow` list, `side_info`, seed, record version) |

| Exit destination | Trigger | Notes |
|---|---|---|
| Result screen | The fight ends, or the player skips | The outcome is fixed before playback; skipping changes nothing; Post-Fight `Talismans Used` summary is available on the Ended bar and Result screen |
| (none mid-fight) | — | No flee or quit button here: escape is a combat rule (blocked by the **Bound** curse, *Phược Thân*), not a UI button |

---

## Layout Specification

### Visual Direction & Art Bible §4 Contrast Guardrails

Built in the **Rosewood Campaign Table** palette (`design/art/art-bible.md` §§2, 4, 7): dark rosewood board (`#2A1A12`)
framing the header, controls, and column chrome; lamp-warm parchment (`#E3D4AE`–`#D8C7A0`) for the centre Combat Log and
readable column cards; `#1E2227` dark frames and `#0B0D10` dark icon/badge plates.

- **Art Bible §4 contrast bans (mandatory)**:
  - **No brass `#C9A25A` text on parchment** (`#E3D4AE`–`#D8C7A0`).
  - **No dark cinnabar `#84191B` on dark wood** (`#2A1A12`–`#40291B`; measures `1.9:1`).
  - **Dark icon chips (`#0B0D10`) behind all §7.5 icons** (`dtype`, element, companion) rendered on parchment Fight Log lines beside `#2B2118` ink text.

### ASCII Wireframe (B2 Campaign Table Layout)

Fights are strictly **1 side vs. 1 side** with no spatial arena (`no-spatial-fight.md`). The two fighter columns mirror
each other across the centre parchment Fight Log (`prototypes/ui-mood/out/r5-fight-b2-l.png` B2 layout, folded with M1
Talisman and Companion strips):

```
┌──────────────────────────────────────────────────────────────────────────────────────────────────┐
│ Kết Đan · Ambush  [Blind · Prep OFF]   ⏱ 23.4 s · pulse 23   Wave 2/3 (PB 2/3)                  │ ← Header (rosewood)
├─────────────────────────────────┬────────────────────────────────┬───────────────────────────────┤
│ ╭──────╮ Vô Danh (You) [Blocked]│ FIGHT LOG  [All][Dmg][Comp]... │[Blocked]  Doãn Ngọc Hành╭────╮│
│ │120px │ ▓▓▓▓▓▓▓▓▓░░ Health 72% │ [Summary▾]  [Filter chips]     │ Health 41% ░░░░▓▓▓▓▓▓▓ │120px││
│ │(92px │ ▒▒▒ Body │ ▔▔▔▔ Ward   │  0.0  ⚠ Swarm Overload: ...    │ ▔▔▔▔ Ward │ ▒▒▒ Body   │(92px││
│ │@720p)│ ██████░░▒ Linh lực     │ 23.0  You ◈ Twin Flame Echo    │ Linh lực  ░░░░████████ │@720p)│
│ ╰──────╯   (reclaimed ~100 px)  │       step 2 · [🔥] 1,240 fire │                        ╰────╯│
│ FORMATION · Ngũ Hành · laid 100%│       ↳ ward stopped 410       │ FORMATION · carried 70%       │
│ ┌─ FormationBoard ────────────┐ │ 22.8  [Beast] Thanh Loan [⚡]  │ ┌─ FormationBoard ──────────┐ │
│ │       (+◈1)                 │ │       460 lightning            │ │  (mirrored curved links   │ │
│ │      ↗     ↘   (round       │ │ 22.5  You PB windup (1.5 s)    │ │   & round FightSlot nodes)│ │
│ │ (?◈4)—(+◈0)—(−◈2) FightSlot)│ │ 22.0  [Swarm] Hỏa Tàm ×18 [🔥] │ │                           │ │
│ │      ↖     ↙                │ │       310 fire                 │ │                           │ │
│ │       (+◈3)                 │ │ 21.0  pulse: You regen +38     │ │                           │ │
│ │ plain [◈5][◈6]              │ │ …                              │ │            [◈5] plain     │ │
│ └─────────────────────────────┘ │                                │ └───────────────────────────┘ │
│ WARDS [⛨][⛨]    ITEMS [⚱][⚱]    │                                │ ITEMS [⚱][⚱]   WARDS [⛨][⛨]   │
│ BUFFS 🔥×6 🌿×3  DEBUFFS ❄×2    │                                │ DEBUFFS 🔥×12   BUFFS ⚙×4     │
│ STATUS ●●○Twin  KEY STATS       │                                │ KEY STATS    STATUS [Bound]   │
│  [Composed]     Ward  Block     │                                │ Ward  Block  [Pressing]       │
│  [PB ▓▓░ 1.2s]  Evade Crit      │                                │ Evade Crit   [Escape ▓▓░]     │
│  [Escape ▓▓░]                   │                                │                               │
│ COMPANIONS [🐾][🐞][🐾][🐾] [+2] │                                │ [+1] [🐾][🐞]      COMPANIONS │ ← 0 px when 0 comps
├─────────────────────────────────┴────────────────────────────────┴───────────────────────────────┤
│   ⏮ step   ▶/⏸   1× 2× 4×   ⏭ skip to result            ───●──────────── timeline scrubber      │ ← Controls (rosewood)
└──────────────────────────────────────────────────────────────────────────────────────────────────┘
  Side-by-side Unit Frame places Name + CalloutLane (Blocked / "-N Blood-Essence"), Health (with warm-gold
  damage-lag trail), side-by-side Body & Ward Shields (collapsing to 0 px when absent), and Linh lực directly
  beside the portrait, reclaiming ~95-105 px of vertical height for FormationBoard. Floating numbers rise
  cleanly above the struck Health bar; round FightSlot icons sweep a clockwise gold cooldown arc, flash when
  firing (within screen-wide <= 3/s cap), and pulse along feed arrows.
```

`+`, `−` and `?` are the node polarity marks (positive, negative, conditioned); curved arrows are feed links with
seconds, plain lines are adjacency links; closed gated nodes draw dashed `"L<n>"`; a carried diagram renders dimmer.
**Size rule:** `FormationBoard` holds up to 8 nodes at `1280 × 720` with `32 × 32 px` targets; a larger diagram scales
its nodes down to the `32 px` floor, then scrolls within the board area. A side with no formation shows the Plain Row
on the same board as a straight row of plain nodes.

### Layout Zones

| Zone | Position | Holds |
|---|---|---|
| Header | Top strip (rosewood) | Realm and situation (sect duel, ambush, blind, tribulation), optional `<= 24`-char Blind badge (`"Blind · Prep OFF"`), Heavenly Tribulation multi-wave counter & live `run_pb_charges` (`Wave X/Y`), fight clock & pulse count (no `Foe: <Realm>` in header — each fighter's realm lives inside their Portrait Hover Dossier Card); once the fight ends, its ending prints in the middle (`"Knockout: you lost (12.0 s)"`) so the ending costs no extra height at `1280 × 720` |
| Your column | Left third | **Symmetric Unit Frame Header**: painted round portrait medallion on left (`120 × 120 px` at `1080p`, `92 × 92 px` at `720p` / `h < 900`, `PortraitPicker`, overlaid `DownPill` at bottom) beside a vertically centered `UnitInfoVBox` holding (1) Fighter Name (`Vô Danh (You)`, hover/focus trigger for `FighterCardView`, no inline Realm/Linh Căn subtitle) + right-aligned `CalloutLane` (`Blocked`, `"-N Blood-Essence"`), (2) full-width **Health** bar (`24 px` / `22 px` with warm-gold damage-lag trail & rising floating numbers), (3) side-by-side **Body Shield & Ward Shield** row (`ShieldBarsRow`, `18 px` / `16 px`, hidden completely when neither shield exists, single shield expands full width), and (4) full-width **Linh lực** bar (`22 px` / `20 px`, `#1F5498` azure with reserved hatch); followed by the expanded `FormationBoard` + plain slots row, **Wards beside Items** (on `1280×720` short screens `700 <= h < 900`, slot trays place `76 px` labels beside slots), **Buffs beside Debuffs**, **Status beside 4 Key Numbers (ward, block, evade, crit)** (chip trays `BUFFS`/`DEBUFFS`/`STATUS` always keep their `11 px` title above the flow on `1280×720` with `26 px` `chip_px_short` + `16 px` count band so short screens never lose `~84 px` of chip width), and bottom **Companions Strip** (collapses to `0 px` height when `0` companions) |
| Fight log | Centre third (parchment) | Filter chips (`All`, actor, kind including independent `Companions`), `Summary` / `Full` mode toggle, newest-at-top event log with `#0B0D10` dark icon chips, expandable folded repeats, finished-fight result + top 3 reasons summary, and Breakdown overlay |
| Foe column | Right third | Exact mirror of Your column: **Symmetric Unit Frame Header** with `UnitInfoVBox` on left (left-aligned `CalloutLane` + right-aligned Fighter Name, mirrored Health, side-by-side Ward/Body Shields, and Linh lực bars filling from right) beside the `120 px` (`92 px` at `720p`) portrait medallion on right, mirrored `FormationBoard`, Wards/Items, Buffs/Debuffs, Status/Key Numbers, and bottom **Companions Strip** (`<= 4` tiles + `+N` overflow badge, collapsing to `0 px` when `0` companions) |
| Controls | Bottom strip (rosewood) | Step, play/pause, `1× / 2× / 4×` speed, skip to result, timeline scrubber; on Ended, `"See result"` & `"Talismans Used"` summary toggle |

The two columns mirror each other so the eye compares like with like across the log, and mounting the Companions Strip
strictly at the bottom guarantees Health, Linh lực, and Formation positions never shift when companions are absent.

### Component Inventory

| Component | Zone | Shows | Interactive | Pattern |
|---|---|---|---|---|
| Portrait medallion & Unit Frame header | Columns | Side-by-side Unit Frame (`FighterHeaderRow`): painted round portrait medallion (`120 × 120 px` at `1080p`, `92 × 92 px` at `720p` / `h < 900`, `PortraitPicker`; `ui_hud.json:fight_screen.portrait_px = 120`, `PlaceholderArt` if missing; overlaid bottom `DownPill`) alongside `UnitInfoVBox` (`NameCalloutRow` with fighter name + `CalloutLane` for `Blocked` / `"-N Blood-Essence"` pills, stacked above Health, collapsible side-by-side `ShieldBarsRow`, and Linh lực); no inline Realm or Linh Căn subtitle line so both columns stay symmetrically aligned (~120 px at 1080p / ~92 px at 720p) | Hover / focus (`FOCUS_ALL` with double focus ring and subtle brass hover highlight) / `Q` / `F2` / gamepad `R3` Inspect on portrait or name: opens **Fighter Dossier Hover Card (`FighterCardView`)** via `TooltipLayer` (`ADR-0005`), lockable via timer, middle-click, or click | Portrait frame and round medallion · Fighter Dossier Hover Card (`FighterCardView`) · Tooltip layer (`ADR-0005`) |
| Health bar | Unit Frame (Row 2) | Full-width Health bar (`24 px` at `1080p`, `22 px` at `720p`) with warm-gold trailing damage-lag bar and `17 px` bold floating damage/heal numbers rising smoothly (`−34 px` ease-out) above the bar | Hover / `Q` / `F2`: exact numbers | Stat bar |
| Body & Ward shield bars (`ShieldBarsRow`) | Unit Frame (Row 3) | Side-by-side `HBoxContainer` (`18 px` at `1080p`, `16 px` at `720p`, `SIZE_EXPAND_FILL` each): Body shield (`combat-defence.md`) and hatched Ward shield bar; **collapses completely (`visible = false`, `0 px`)** when neither shield exists, and a single active shield fills full width | Hover / `Q` / `F2`: each shield | Stat bar |
| Linh lực bar | Unit Frame (Row 4) | Full-width Linh lực bar (`22 px` at `1080p`, `20 px` at `720p`, `#1F5498` azure); reserved share drawn as a hatched locked segment covering both wards' **and the formation's** reservation (`formations.md` rule 9a) | Hover / `Q` / `F2`: each reservation's share | Stat bar |
| **FormationBoard & `FightSlot` nodes** | Columns | Titled `"FORMATION · <name> · laid 100%"`, `"carried 70%"`, or `"carried 50%"` (carried dimmer). Round `FightSlot` (`frame: "node"`) with art/talisman icon inside in Đạo Đồ node grammar (`art-bible.md` §7.9): clockwise gold cooldown sweep arc, bright firing ring, polarity shape in ring (`+`, `−`, condition glyph) backed by colour, curved feed arrows with seconds, plain adjacency lines, dashed `"L<n>"` closed gated nodes, badges (next step, ⚡ empowered, `11 px` tabular corner numeral on `#0B0D10` plate for charges/stock — NO `● ● ○` pips on small tiles). **Combat Tile Grammar (`talismans.md`):** whole-tile element hue (`#1E2227` frame); `kim_cuong` bone-grey `#BFB39A` inside chamfered double-line Ward frame + stacked-bar shield badge; `than_hanh` antique bronze `#B08D57` + top-left diamond utility mark; *Phù Bảo* strictly interior-only monochrome hanging imperial-seal banner + embossed crest (zero border protrusion, `0`-alpha border, NO cinnabar second colour); unarmed (`SAFE` / `blind_auto_arm == false`) or exhausted talisman/*Phù Bảo* nodes dim to `"empty"`. Plain slots sit in a row beneath; no formation draws Plain Row on the same board | Hover / `Q` / `F2` node: art/talisman tooltip + node rule & running tally (damage, feed seconds given/received, gate time open, `run_remaining[slot]`/`run_pb_charges` in Tribulation). Hover link: kind & feed seconds. Click/Enter heading: **diagram Breakdown** | Formation diagram |
| **Feed pulse** | Along feed arrow | Pulse runs along the arrow with seconds reduced (`"−2.0 s"`) | No | Link line *(flagged for `interaction-patterns.md`)* |
| **Gate state** | On gated node | Dashed `"L<n>"` while shut; brief ring on open | Hover / `Q` / `F2`: gate condition | Formation diagram |
| Ward icon | WARDS (beside ITEMS) | Waiting, up, down, broken, expired, off; duration ring for cast wards; recharge fill for shields; `kim_cuong` chamfered double-line Ward frame + `#BFB39A` bone-grey + stacked-bar shield badge; default ward when active | Hover / `Q` / `F2`: ward tooltip (payloads, payment, drain paid so far) | Loadout icon |
| Item / Talisman icon | ITEMS (beside WARDS) | Item abilities & combat talismans outside formation (resolved from `slotted_combat` / `slotted_phu_bao` via `_side_talismans` / `_side_phu_bao`, with icon fallback `items/talisman_<id>.png` → `items/item_talisman_<id>.png` → `items/artifact_phu.png`): clockwise cooldown sweep, `11 px` corner numeral badge for remaining stock / `run_remaining[slot]` / `run_pb_charges` (NO `● ● ○` pips), flash on fire, dims to `"empty"` when unarmed or exhausted | Hover / `Q` / `F2`: item/talisman tooltip | Loadout icon |
| Buff / debuff chip | BUFFS beside DEBUFFS | **16 new/regenerated backgroundless `128×128` RGBA element icons** (`assets/icons/status/buff_*.png` & `debuff_*.png`, incl. `buff_dark.png` & `debuff_dark.png`, completing 18 element buff/debuff files across all 9 elements while archiving 34 cutout status icons under `tools/asset-pipeline/icons/archive/status_cutout/`). Rendered via borderless, arrow-free **`FightChip`** (`32 px` desktop / `26 px` `chip_px_short` at `1280×720`): unobstructed top icon with soft `1 px` 4-way dark silhouette shadow (`Color(0.06, 0.04, 0.02, 0.42)`) for pale-icon contrast on parchment (no circular ring, no `↑`/`↓` pip over icon), and stack count centered **below** (`COUNT_BAND_H = 16 px` at `y = base_px + 1`) on a `#0B0D10` (90%) plate with `#1E2227` `1 px` border, `2 px` top polarity bar (`#5BD66B`/`#E5384F` or Okabe-Ito `#2B7BBA`/`#D55E00` in colourblind mode), `#F4F1E8` `12 px` tabular numerals, and `↑`/`↓` prefix inside the count plate in colourblind mode (`fit_size()` widens cleanly for 3-digit & colourblind counts). Un-iconed chips fall back to compact horizontal pills (`null`-font safe) | Hover / `Q` / `F2`: mechanical rule tooltip from `combat_engine.json` (`_stack_rule_summary` per-stack effect + `"Current total (×N): ..."` via `_stack_rule_parts`) and time left | Status chip |
| **Status chip & 4 Key Numbers** | STATUS beside KEY STATS | Icon (`FightChip` borderless top tile + below-icon plate when iconed, or compact horizontal pill when un-iconed) + number for statuses, curses (`n/3`), build counters (Twin flames, Tide, Temper), **rhythm stances `Composed` (*Định Tâm*, `composed_time`) and `Pressing` (*Áp Công*)**, **Bound** curse (*Phược Thân*, blocks escape channeling), **Spent** marks on once-per-fight Effects, counted-chance meters; beside the **4 key numbers (`ward`, `block`, `evade`, `crit`)** | Hover / `Q` / `F2`: mechanical `STATUS` rule tooltip (`_status_rule_summary` & `_status_rule_lines`: tick dtype/U, resistance, art block, duration, cap, lockout) or Effects tooltip (`effects.md`); key numbers open structured `Breakdown` tooltips | Status chip · Breakdown |
| **`pb_windup` progress bar** | STATUS row | Appears while a *Phù Bảo* channels windup (`gap >= 1`): progress bar + remaining seconds | Hover / `Q` / `F2`: `qi_paid`, `hp_blood` (explicitly noting neither refunds on interrupt), and `pb_ready_cd` reset on interrupt | Status chip · Stat bar |
| **Escape channel chip** | STATUS row | Channel bar + remaining seconds while a side channels escape; blocked and marked when **Bound** (*Phược Thân*) is active | Hover / `Q` / `F2`: escape art, what interrupts it, and Bound curse block state | Status chip |
| **Companions Strip** | Bottom of **both** columns | Mirrored identically on Side A and Side B: `<= 4` companion tiles (`32 × 32 px` min target, `FightSlot` clockwise cooldown arc, `11 px` tabular corner numeral on `#0B0D10` plate for swarm `N_eff`) + **`+N` overflow badge** when `> 4` companions. **Collapses to `0 px` height** when a fighter has `0` companions | Hover / `Q` / `F2` tile: companion combat tooltip (name/species, `dtype`, cooldown, damage tally keyed by `comp_id`). Hover / click `+N` overflow badge: `TooltipLayer` summary list of overflow companions | Loadout icon · Tooltip layer (`ADR-0005`) |
| Link line | Over columns | Brief line from source icon/chip to target it feeds (counter gain, step unlock, echo re-fire, ward stop); formation feeds use Feed pulse | No | Link line *(flagged for `interaction-patterns.md`)* |
| Floating number | Over struck bars | Damage split by part and coloured by final type + element tag; heals in heal colour; `"evaded"`, `"blocked"`; labelled **`"-N Blood-Essence"`** over the health bar on *Phù Bảo* blood-essence payment | No | Floating number *(flagged for `interaction-patterns.md`)* |
| Fight log | Centre (parchment) | `Log list` v2 (`interaction-patterns.md:387–391, 747`): actor & kind filter chips including independent **`Companions`** filter (`FightLog.FILTER_GROUPS`), expandable folded repeats, finished-fight result + top 3 reasons summary, `Summary` / `Full` toggle. Prints Blind opening notice in Blind fights; UI-only `t = 0 ms` Swarm Overload header synthesized from `side_info.overload_notes` (outside `Fight.log_rows`, visible under `All` and `Companions`); `[Beast] <Name>` & `[Swarm] <Species> ×<N_eff>` lines with §7.5 `dtype` icons on `#0B0D10` dark chips beside `#2B2118` text; *Phù Bảo* channel start (`qi_paid`, `hp_blood`) and mid-channel interrupt (`qi_paid`/`hp_blood` unrefunded, `pb_ready_cd` reset); feed lines & gate openings | Click / `Enter` hit: pause & open Breakdown; click / `Enter` feed or gate line: open node Breakdown line; toggle Summary / Full; filter chips; expand folded repeats | Log list |
| Breakdown panel | Over the log | Rendered strictly from structured **`Breakdown.to_dict().steps`** formatted via dependency-injected `loc.fmt` / `loc.t()` (`ADR-0013` / `ADR-0005` — never `Breakdown._fmt()`, `Breakdown.fmt()`, or `Breakdown.lines()`). Hit path: evade → resistance (all + type, in points) → block → each ward shield → body shield → health, drain/fee paid, each Effect applied/fired/clipped and why; each damage part shows final type & conversion history (`"Lightning ← Fire ← Physical"`, `AC-DT-23`). Variants: Soul hit (soul steps only), tick (no evade/block), heal (amount, healer healing, receiver healing taken, linh lực refunded), and Diagram Breakdown (every node/link contribution, lay fuel, share, reservation) | Close (`Esc` / `×` / `B`) | Breakdown |
| Playback controls | Bottom strip | Step one event (`Shift` = one pulse), play/pause, `1× / 2× / 4×`, skip to result, timeline scrubber | Yes | Playback bar |

### Fighter Dossier Hover Card (FighterCardView)

Opened from either side's portrait medallion or fighter name (`FOCUS_ALL` with double focus ring and subtle brass hover highlight) via `TooltipLayer` (`ADR-0005`; lockable via timer, middle-click, or click; keyboard `Q` / `F2`; gamepad `R3` Inspect). Width `~400 px`, `TooltipPanel` parchment card matching `ItemCardView` visual grammar:

1. **Dark Rosewood Hero Banner** (`#1E140D`, subtle side-color wash indigo `#284177` / cinnabar `#84191B` or Okabe-Ito colourblind-safe equivalent, `#C9A25A` antique-brass rim): `64 × 64 px` circular portrait medallion, Name (Cormorant Garamond gold/bone), side tag (`You` / `Foe`), Realm & Stage, Sect / Affiliation (when present), Power Rating pill (`#120B07` inset), and `[Locked]` pill.
2. **Linh Căn Strip** (`#EFE9D8`): root tier heading (e.g., `LINH CĂN · Triple Root`) + canonical Art Bible §7.5 `#0B0D10` element chips (`RosewoodTheme.make_element_chip`, colourblind-safe) showing element icon, Hán-Việt label, and exact purity (plus innate/variant root badges).
3. **Live Combat Vitals Grid** (2-column tabular readouts at current playback time): Health (`cur / max`), Linh lực (`cur / max + reserved %`), Ward (`pts · layer · drain`), Body Shield (`value` or `—`).
4. **4-Up Secondary Stat Strip** (`#E6DEC8` recess): Block, Evade, Crit (`×mult`), Thần thức.
5. **Resistances & Soul Strip**: typed resistance `#0B0D10` chips + points (`None by type` when empty) and Soul resistance.
6. **Công pháp (Techniques) Row** (shown when fighter cultivates active techniques): compact list of active technique names.
7. **Formation Footer Strip** (`#E4D8BE`): active formation name + laid/carried share + quiet lock/close hint.

### Information Hierarchy

1. **Health of both sides**, with Body shield and Ward shields as their own bars (and `"-N Blood-Essence"` floats): who is winning.
2. **Linh lực**: most builds lose by running dry; reserved share (wards + formation) shows as a locked segment.
3. **Formation working, wards/talismans firing, and companions acting**: `FightSlot` nodes sweeping cooldowns, feed pulses, gate openings, `pb_windup` progress, and mirrored Companions Strip (when present).
4. **Buffs, debuffs, STATUS & 4 Key Numbers**: statuses, `Composed`/`Pressing` stances, `Bound`, build counters, Spent marks, and `ward`/`block`/`evade`/`crit`.
5. **Fight log**, Summary by default with filter chips (including independent `Companions`); hit/node Breakdown on click.
6. **Hover details**: discovered via `TooltipLayer`, never needed to follow the fight.

---

## States & Variants

All fights are **1 side vs. 1 side with no spatial positions or ranges** (`no-spatial-fight.md`).

| State | When | What changes |
|---|---|---|
| Intro | First second | Both columns fill in; bars rise to starting values (injured sides start lower); a **laid** diagram shows stones burnt (`"laid: 120 linh thạch"`), a carried one dims with its share (`70%` or `50%`); Blind opening notice and `t = 0 ms` UI-only `overload_notes` rows appear at top of log when present |
| Playing | Default | Clock runs at chosen speed; events animate within screen-wide `<= 3 flashes/s` cap |
| Paused | `Space`, clicking a log line, or controller disconnect | Playback freezes; hover (`TooltipLayer`), filtering, and Breakdown remain live |
| Stepping | `.` / `,` (or `→` / `←` with controls focused) | Steps to **next or previous event** (art, talisman, companion hit, status, feed, `pb_windup`, pulse); with `Shift`, a whole pulse; pauses after stepping; scrub state is rebuilt deterministically from the event list |
| Scrubbing | Dragging timeline | Jumps to any millisecond timestamp; state is rebuilt from the recorded fight |
| Fatigue (`60 s+`) | Fight passes `fatigue_start` | Header shows `"Fatigue"`; both health bars take flat fatigue loss each pulse, labelled as such |
| Down / Last act | A side reaches `0` with a refusal or last act left | Portrait greys; `"Down"` chip shows remaining refusals or last act |
| Ended | Fight concludes | Header middle displays `combat.md` result: **Knockout**, **Draw**, or **Flight** (escape succeeded). Log appends finished-fight result + top 3 reasons summary (`Log list` v2). Controls stay live for review; `"See result"` appears alongside the Post-Fight **`Talismans Used`** summary contract: slips fired, preserved by `p_keep`, *Phù Bảo* charges (`3/3 → 2/3`), `Blood-Essence paid: N HP` (when `> 0`), burn-to-ash alert at `0/3`, and all **8 exact non-fire reasons**: (1) `Safety Latch SAFE`, (2) `Blind Auto-Arm OFF`, (3) `Readiness timer not elapsed`, (4) `Guard not met`, (5) `Blocked by Curse (Silence / Charmed / Sleep)`, (6) `Insufficient Spiritual Power / Health for Blood-Essence`, (7) `Interrupted during windup`, (8) `Stock exhausted` |
| Replay error | Fight record missing, corrupt, or unsupported version | `"This fight can't be replayed (<reason>)"` with `"Back to result"`; never crashes |
| Empty rows | Side has no formation, wards, items, statuses, or companions | Wards/Items/Buffs/Debuffs/Status stay with `"none"`; no formation draws Plain Row on `FormationBoard`; **Companions Strip collapses to `0 px` height** when a fighter has `0` companions so upper rows never shift |
| Replay | From Result screen or fight history | Same screen, starting paused at `0.0 s`, with `"Back to result"` exit |
| Loading / Busy | None on open (record already in memory); if a host `BackgroundCall` runs on transition | Zero `GameSession` reads (`ADR-0006`); host-owned `TooltipLayer.busy: Callable` returns `true` (`ADR-0005` — screen never assigns a `bool` to `TooltipLayer.busy`) |

| Variant | Difference |
|---|---|
| **Foreseen** | Fight Preparation ran beforehand; formation `100%` laid (or `70%` carried if not laid); Offense/Defense prep toggles and *Phù Bảo* Safety Latch (`SAFE` default, player may flip to `ARMED`) active; full foe preview |
| **Ambush** | Fight Preparation ran beforehand; both formations **carried at `70%`**; prep toggles and *Phù Bảo* Safety Latch (starts `SAFE`) active; foe's diagram shape shows with `"?"` nodes until each fires (Open Question 3) |
| **Blind** | **Skips Fight Preparation completely**; current saved loadout as it stands; both formations **carried at `50%`**; header shows `<= 24`-char badge **`"Blind · Prep OFF"`**; Combat Log opening line prints the full Blind notice; *Phù Bảo* governed by persistent `blind_auto_arm` (unarmed nodes dim to `"empty"` and report `Blind Auto-Arm OFF` in Post-Fight summary); foe nodes show `"?"` until fired |
| **Heavenly Tribulation (`#22`) / Boss** | Foe column shows larger pools; multi-wave Tribulation header & loadout tiles display live **`run_remaining[slot]`** and **`run_pb_charges`** (`1`/wave max while `ARMED`, deducted strictly before `_end_life()` / `items_on_death` on death so spent charges never falsely persist); boss phases not modelled yet (Open Question 4) |

---

## Interaction Map

**Focus:** The screen opens with focus on the playback controls. **`F6`** jumps between zones (`Header → Your column → Fight log → Foe column → Controls`) and **`Tab`** moves within a zone. Inside a zone, arrow keys move focus spatially between `FormationBoard` nodes, along chip/companion rows (one `Tab` stop per row), and **`Up / Down`** through log lines. Every focusable control shows a `>= 3:1` focus ring and hover highlight, and every hit target is `>= 32 × 32 px`. A controller disconnecting pauses playback and fires a toast (`toast_seconds`, default `3,000 ms`, player-adjustable `2–6 s`, `design/ux/hud.md`).

| Input | Action |
|---|---|
| `Space` | Play / pause |
| `.` / `,` (always), or `→` / `←` when controls focused | Next / previous event; with `Shift`, a whole pulse |
| `1` / `2` / `3` | Speed `1×` / `2×` / `4×` |
| `S` | Skip to result (`Enter` activates only the focused control, never accidentally skips) |
| `L` | Log mode: `Summary` ↔ `Full` |
| Hover, or `Q` / `F2` (`tooltip_open`) on focused element | Open `TooltipLayer` (`ADR-0005`): portrait, bar, node, link, ward, item/talisman, `pb_windup`, chip, key number, companion tile, `+N` overflow badge |
| Click or `Enter` on log line | Pause and open hit Breakdown (or feed/gate node Breakdown line); expand/collapse folded repeat |
| Click or `Enter` on node, icon, companion tile, or chip | Pin tooltip and filter log to its events; activate again to clear |
| Click or `Enter` on formation heading | Open diagram Breakdown |
| Timeline scrubber: drag, or focused `←` / `→` (event; `Shift` pulse), `PageUp` / `PageDown` (`±10 s`), `Home` / `End` | Scrub playback clock |
| `Esc` (via `EscRouter.pick()`) | Close Breakdown or top pinned tooltip; otherwise settings only (never leaves mid-fight) |
| **Gamepad (Partial)** | `A` play/pause, `LB` / `RB` slower/faster, `Y` skip to result, `D-Pad ← / →` step by event, `D-Pad ↑ / ↓` navigate log & filters, `X` open selected line's Breakdown, `B` close Breakdown/tooltip. **Right stick click (`R3`) toggles Inspect**: pauses playback, `D-Pad` moves focus ring across nodes, links, chips, bars, portrait, and companion tiles showing each tooltip (`A` pins & filters log); `R3` again returns to playback |

---

## Data Requirements

The screen strictly **reads** deep copies returned by `GameQuery` (`ADR-0006`) and never computes combat or touches
`GameSession` while a `BackgroundCall` job is active. The host (`MapScreen`) wires `TooltipLayer.busy: Callable` to the
active-job predicate (`ADR-0005`; `FightScreen` never assigns a `bool` to `TooltipLayer.busy`). Built-in Godot tooltip
APIs (`Control.tooltip_text`, `RichTextLabel.push_meta` tooltip arg, `_make_custom_tooltip`) are **strictly forbidden**.
All Breakdown tooltips render strictly from structured `Breakdown.to_dict().steps` via dependency-injected `loc.fmt` /
`loc.t()` (`ADR-0013` / `ADR-0005` — never `Breakdown._fmt()`, `Breakdown.fmt()`, or `Breakdown.lines()`).

| Data | Source (owner) | Update trigger | When missing (null handling) | Notes |
|---|---|---|---|---|
| Fight record & `FightLogRow`s | Pure `RefCounted` GDScript Combat Engine (`src/gameplay/combat/fight/`, dual-engine parity with `engine.py`, `ADR-0001`), read via `GameQuery` deep copy (`ADR-0006`) | Read once on screen open | Replay error state (`"This fight can't be replayed (<reason>)"`) | Immutable `FighterProfile`s, seed, record version, `FightLogRow` list (allocated only when `log_enabled == true`), timed events (`art`, `talisman`, `companion`, `step`, `empower`, `hit`, `crit`, `evade`, `ward`, `tick`, `heal`, `shield_broken`, `status`, `cleanse`, `feed_fired`, `gate_opened`/`closed`, `escape`, `pb_windup`, `down`, `ending`) |
| Bars, stacks, stances, statuses & counters | `FightPlayback.from_fight()` / `state_at()` derived from snapshots + events | Nearest snapshot `<=` playback clock + subsequent events | Last known value, `"—"` in tooltip | Health, body shield, ward shields, linh lực + reserved share, stacks, `Composed`/`Pressing` stance, `Bound` curse, statuses, counters, 4 key numbers (`ward`, `block`, `evade`, `crit`) |
| Each side's diagram (`a.diagram` / `b.diagram`) | Formations (`diagram_view` compiled into `side_info` via `GameQuery`) | Read once on screen open | Plain Row (plain slots only on `FormationBoard`) | Nodes (polarity, rule, slot index, art/talisman), curved links (kind, feed seconds), laid/carried (`100%`/`70%`/`50%`), lay fuel burnt, `reserve_share`, portrait id |
| Talisman playback, multi-wave & Post-Fight data | Talismans (`#18`) & Heavenly Tribulation (`#22`) via `GameQuery.practice_fight` `side_info` + `FightResult` | On open & per event | Omitted if no talismans equipped (or when `exclude_consumables`/`for_ranking` is set); empty summary lists `"none"` | `side_info.slotted_combat` (skips unknown templates, normalizes `element` via `scope_el`, exposes `uses`/`remaining`/`category`) & `side_info.slotted_phu_bao` (omits `0`-charge/non-*Phù Bảo*, normalizes `sealed_element`, sets `armed`/`safety_latch_armed` from `blind_auto_arm` in `blind` vs `phu_bao_armed` in foreseen/ambush); `encounter_mode`, `pb_windup` start/progress/interrupt (`qi_paid`, `hp_blood`, `pb_ready_cd`), floating `"-N Blood-Essence"`, live `run_remaining[slot]` & `run_pb_charges`, Post-Fight `Talismans Used` |
| Companion / Swarm combat & log plumbing | Spirit Beasts (`#19`) via `side_info` + `FightLog` + `FightPlayback` (`spirit-beasts.md:661–668`) | On open & per event | Empty `companions` collapses Companions Strip to `0 px`; empty `overload_notes` emits no `t = 0 ms` header | `side_info.companions` (`[{id, name, kind, dtype, cd, count, tags}]`), `side_info.overload_notes` (`Array[String]`, UI-only `t = 0 ms` log header outside `Fight.log_rows`, visible under `All` and `Companions`); `FightLogRow.art_id = comp_id` so distinct beasts/swarms never merge in `Summary`; `FightLog.type_label(r, arts_of, comps_of)` resolves exact `dtype`; independent `"companions"` in `FightLog.FILTER_GROUPS`; `FightPlayback` cooldowns, fire timestamps (`p.fires[side][comp_id]`), and damage tallies keyed by `comp_id` |
| Structured `Breakdown` payloads | Combat engine / `GameQuery` (`Breakdown.to_dict().steps`, `ADR-0013`) | When Breakdown or stat tooltip opens | `"No Breakdown recorded for this hit"` | Formatted exclusively via `loc.fmt` / `loc.t()`; includes damage type conversion history (`AC-DT-23`), heal Breakdown, and diagram Breakdown |
| Tooltip text & Fighter Dossier (`FighterCardView`) | Art, Ward, Item, Talisman, Companion, Effect, and Character sheet records via `GameQuery` (`GameQuery.practice_fight` `side_info`: structured `roots_list`, `roots_grade`, `sect_name`, `techniques`, plus live playback vitals) | When tooltip opens (cached per fight, never rebuilt per frame; vitals read at current playback time) | `"—"` for missing field; graceful fallback to `roots` string when structured `roots_list` / `roots_grade` are absent; fallback to localized record name | Registered via `TooltipLayer.set_tip()` (`ADR-0005`); zero built-in tooltips |
| Per-node & per-companion tally | Derived sum from recorded events at playback clock | At playback clock (recomputed on scrub) | `0` when no events | Pure summation over `FightLogRow`s, never re-running combat |

---

## Events Fired

| Event | When | Payload |
|---|---|---|
| `fight_viewed` | Screen opens | `fight_id`, live or replay |
| `fight_skipped` | Skip to result | fight time reached, speed used |
| `breakdown_opened` | Hit or node Breakdown opens | `event_id` |
| `result_reached` | Playback ends or is skipped | `fight_id` |

These four are reserved telemetry names (no telemetry backend yet). Play, pause, step, speed, scrub, log mode, filter
chips, pin, tooltips, and diagram Breakdown **fire nothing by design**. The screen mutates zero game state.

---

## Transitions & Animations

No spectacle yet: icons, bars, arcs, and numbers only. All combat feedback timings are **data-driven from
`assets/data/ui_hud.json:fight_screen`** (never hardcoded in GDScript).

| Element | Animation | Data-driven Time (`ui_hud.json:fight_screen`) |
|---|---|---|
| Screen enter / exit | Cross-fade in from Preparation (or event), out to Result screen | `motion_fast` (`150 ms`) |
| `FightSlot` (node, ward, item, talisman, companion tile) | Clockwise gold cooldown sweep arc; bright firing ring/flash within the shared screen-wide flash cap | `flash_ms: 350` |
| Recent-fire highlight | Subtle rim persistence showing recently triggered slots | `recent_ms: 900` |
| Feed pulse & Link line | Pulse runs along feed arrow (`"−2.0 s"`) or draws source → target link, then fades | `link_ms: 700` |
| Gate opening | Brief ring on gated node when condition opens | `<= flash_ms` (`350 ms`) |
| Floating number (damage, heal, `"-N Blood-Essence"`) | Rises and fades over struck bar; grouped within `float_group_ms` | `float_group_ms: 1000` |
| Bars | Ease to new value with trailing loss segment | `120 ms` (data-driven) |
| **Shared Screen-Wide Flash Cap** | **At most `3 flashes/s` across the entire screen** (`accessibility-requirements.md`), shared across **all** art, ward, talisman, and companion tiles on **both** Side A and Side B. Simultaneous flashes in one instant merge into one; **`4+` simultaneous flashes downgrade to steady rim highlights** matching Reduced Motion. At `4×` speed every flash is a steady rim highlight | — |
| `4×` speed | Numbers merge per side per pulse (`<= 1` floating number per side per pulse) | — |
| Reduced motion (`DisplayServer.accessibility_should_reduce_animation() == 1` or player toggle) | Flashes, link lines, feed pulses, and gate rings become steady `1 s` rim-colour highlights; bars snap; cooldown arcs step cleanly; floating numbers appear in place without rising; screen transitions are `0 ms` instant | `0 ms` transitions |

---

## Input Method Completeness Checklist

Touch is not targeted (PC). Every checked item is defined in the Interaction Map above.

**Keyboard**
- [x] All interactive elements reachable with `F6` (zones), `Tab` (within a zone), and arrow keys (diagram nodes, chip/companion rows, log lines)
- [x] Focus order follows layout: `Header → Your column → Fight log → Foe column → Controls`
- [x] Every mouse action has a keyboard equivalent (`Q` / `F2` tooltip, `Enter` activate/filter/Breakdown, focused timeline scrub keys)
- [x] Visible focus ring (`>= 3:1` contrast) on every focusable element
- [x] Focus stays trapped inside the full-screen Fight Screen (`F6` cycles zones)
- [x] `Esc` closes Breakdown / pinned tooltip via `EscRouter.pick()`, never leaves mid-fight

**Gamepad (Partial)**
- [x] All interactive elements reachable: playback & log directly; nodes, links, chips, bars, portrait, and companion tiles via `R3` Inspect mode
- [x] Button mapping documented: `A` play/pause, `LB`/`RB` speed, `Y` skip, `D-Pad` step/log/Inspect, `X` Breakdown, `B` close, `R3` Inspect
- [x] No action requires analog precision
- [x] Shoulder shortcuts documented (`LB`/`RB` speed; HUD bar hidden on full screen)
- [x] Controller disconnect pauses playback with a toast (`toast_seconds`)

**Mouse**
- [x] Hover highlights on every interactive element
- [x] Hit targets `>= 32 × 32 px` (nodes, chips, companion tiles, `+N` overflow badge, controls)
- [x] Right-click does nothing mid-fight (no verbs)
- [x] Wheel scrolls the Fight log (or `FormationBoard` when `> 8` nodes overflow)

---

## Accessibility

Tier: **Standard**, plus reduced motion and screen-reader support for menus and panels (`design/accessibility-requirements.md`,
committed 2026-11-22; that document wins where the two differ).

- **Typography (`art-bible.md` §7.11 recommended scale, no hard floor):**
  - Follows the §7.11 recommended type scale (11 / 12 / 14 / 16 / 18 / 22 / 28 px: typically `14–16 px` for labels, names, key stats, Fight Log lines, tooltip detail, Breakdown lines, and status chips; `11–13 px` at `1×` for micro-labels/timestamps/badges; **no hard minimum font-size floor**), verified visually at `1280 × 720` and `1920 × 1080` across `75%–150%` `UiScale` (plus automatic scaling above `1080p`; capped so layout area never drops below `1280 × 720`; at `1280 × 720` each column is `~427 px` and `FormationBoard` fits `~200 × 140 px`) with `>= 4.5:1` contrast.
  - **Art Bible §7.6 tile badges:** in-fight corner numeral badges on small combat/companion tiles (talisman stock, *Phù Bảo* charges `2/3`, swarm `N_eff`) use **~11 px at `1×` Literata tabular numerals** (scaled by `UiScale`) on a `#0B0D10` dark plate occupying **`<= 30%` of tile area** (NO `● ● ○` pips on small combat tiles; pips appear only in larger inspector panes).
- **Contrast (`art-bible.md` §4):**
  - Body text `>= 4.5:1` (`>= 3:1` large text); icons, bars, nodes, and focus rings `>= 3:1`.
  - **Strict bans:** no brass `#C9A25A` text on `#E3D4AE`–`#D8C7A0` parchment; no dark cinnabar `#84191B` on `#2A1A12`–`#40291B` dark wood; all §7.5 `dtype`/element/companion icons on parchment log lines sit inside **`#0B0D10` dark icon chips** beside `#2B2118` text. Floating numbers (including `"-N Blood-Essence"`) sit on a dark plate or outline.
- **Never colour alone:** damage types carry §7.5 icons/labels; health and linh lực differ by label and bar position; **BUFFS**, **DEBUFFS**, and **STATUS** sit in separate labelled trays with `FightChip`'s below-icon count plate (and in red-green colourblind mode, `↑`/`↓` prefixes inside the count plate plus Okabe-Ito `#2B7BBA`/`#D55E00` top accent bars — while keeping the icon tile itself borderless & arrow-free with a `1 px` 4-way dark silhouette shadow for pale-icon contrast); node polarity uses ring glyphs (`+`, `−`, condition glyph); feeds use arrows vs. plain adjacency lines; `kim_cuong` uses chamfered double-line Ward frame + shield badge, `than_hanh` uses top-left diamond mark, *Phù Bảo* uses monochrome interior-only hanging imperial-seal banner + crest; `Blind · Prep OFF`, `Composed`/`Pressing`, `Bound`, `pb_windup`, and endings are printed words. Red-green colourblind mode recolours damage types, element hues, and polarity plates/rings.
- **Godot 4.7.1 AccessKit & UI API Compliance (`ADR-0005`, `ADR-0010`):**
  - Playback itself is a Known Intentional Limitation; screen-reader navigation uses the **Fight log** and **Breakdown** built from real `Control` nodes (nodes, chips, companion tiles, and `+N` overflow badge are individual `Control`s with accessible names such as `"Node 1, positive, Twin Flame Echo, ready"` or `"Companion, Thanh Loan, lightning, ready"`; only link lines/pulses are drawn).
  - Live announcements set `Control.accessibility_live` using **`AccessibilityServer.AccessibilityLiveMode`** (`AccessibilityServer.LIVE_OFF` during active playback; `AccessibilityServer.LIVE_POLITE` or `AccessibilityServer.LIVE_ASSERTIVE` once on fight ending `"Knockout: you won at 41.2 s"` — **never** removed `DisplayServer.AccessibilityLiveMode`).
  - OS accessibility queries compare strictly against `== 1` (`DisplayServer.accessibility_should_reduce_animation() == 1`, `accessibility_should_increase_contrast() == 1`, `accessibility_screen_reader_active() == 1` — never GDScript truthiness, since `-1` is truthy).
  - Any inline log icon embedded in `RichTextLabel` uses Godot 4.7.1 **`RichTextLabel.ImageUnit`** (`width_unit` / `height_unit` and `ImageUpdateMask.UPDATE_WIDTH_UNIT` — **never** removed `*_in_percent` booleans).
- **Photosensitivity:** shared screen-wide `<= 3 flashes/s` cap across both columns (including companion tiles) + first-launch notice.
- **Motor & Sound:** no timed input; pause and speed controls always available; all keys rebindable; every audio cue has an on-screen visual/log equivalent.

---

## Localization Considerations

- **100% Dependency-Injected `Loc` / `LocaleFormat` (`ADR-0010`):** Every visible string, log template, Breakdown step, tooltip, and status label resolves strictly through dependency-injected **`loc.t()`**, **`loc.tn()`**, **`loc.resolve_data()`**, and **`loc.fmt.*`** (`LocaleFormat` driven by `assets/data/l10n_config.json:locale_profiles`, formatting `23,4 s` / `1.240` in `vi` and `23.4 s` / `1,240` in `en`). Zero bare `tr()`, zero static `Loc.t()`, and zero hardcoded locale branches.
- **Vietnamese Double-Diacritic Line-Height Invariant (`ADR-0010`):** All headers, log lines, badges, and tooltips maintain **`1.35 <= effective_line_height / px <= 1.55`** (`rendered_glyph_bbox_h <= effective_line_height`) so stacked uppercase Vietnamese diacritics (e.g., `ĐỊNH TÂM`, `PHÙ BẢO`, `TRÙNG NOÃN`) never clip.
- **`+40%` Expansion Check (`en_PSEUDO` & `vi`):**

| Element | Layout Rule | Max length at `1280 × 720` (§7.11 type scale) | Priority |
|---|---|---|---|
| Formation heading | Wraps to 2 lines, never truncates | 2 lines × 28 chars | **HIGH** |
| Log lines & Breakdown lines | Named-slot templates (never string concatenation); wrap cleanly | 3 lines × 48 chars | **HIGH** |
| Header Blind badge (`"Blind · Prep OFF"`) | Single-line pill in header; full Blind notice goes to Combat Log line 1 | **`<= 24` chars** | **HIGH** |
| `[Beast]` / `[Swarm]` log prefix | Paired with `#0B0D10` §7.5 `dtype` chip before companion/species name | `<= 14` chars prefix + wrapping name | **HIGH** |
| `pb_windup` STATUS chip | Progress bar + short localized label + `loc.fmt` seconds | `<= 20` chars | **HIGH** |
| `"-N Blood-Essence"` float | Labelled float over health bar on dark plate | `<= 26` chars | **HIGH** |
| Post-Fight `Talismans Used` 8 non-fire reasons | Wrapping bulleted list inside Post-Fight summary panel | `<= 64` chars per reason (wraps to 2 lines) | **HIGH** |
| Chip tooltip title | Status / Effect / Stance name (`Composed` / `Pressing` / `Bound`) | `<= 32` chars | Medium |
| Header situation & wave label | Wraps cleanly within header strip | `<= 40` chars | Medium |
| Playback controls | Icons with `TooltipLayer` labels | Tooltip text only | Low |
| Ending words (`Knockout`, `Draw`, `Flight`) | Short glossary terms | `<= 12` chars | Low |

---

## Acceptance Criteria

1. `[GdUnit]` Playback at any speed ends with the exact health, linh lực, and result recorded by the pure `RefCounted` GDScript Combat Engine (`ADR-0001`), with `FightLogRow` allocated only when `log_enabled == true`.
2. `[GdUnit]` Skipping shows the same Result screen as playing to the end; scrubbing to `20.0 s` matches playing to `20.0 s`.
3. `[GdUnit]` Every node, link, ward, item/talisman, `pb_windup` chip, key stat, companion tile, `+N` overflow badge, bar, and portrait registers a `TooltipLayer` tip reachable by mouse, keyboard (`Q`/`F2`), and gamepad `R3` Inspect (zero `Control.tooltip_text` usage; host-owned `TooltipLayer.busy: Callable` never overwritten with a `bool`).
4. `[GdUnit]` Every hit Breakdown, heal Breakdown, and diagram Breakdown renders strictly from structured `Breakdown.to_dict().steps` formatted via `loc.fmt` (`ADR-0013` — zero calls to `Breakdown._fmt()`, `Breakdown.fmt()`, or `Breakdown.lines()`); damage parts sum to displayed damage and show type conversion history (`"Lightning ← Fire ← Physical"`).
5. `[GdUnit]` Each `FormationBoard` renders `120 px` round medallions, round `FightSlot` nodes with clockwise gold cooldown sweeps, polarity marks, curved feed arrows, adjacency lines, dashed `"L<n>"` closed gates, laid burn notice at Intro, and dimmer carried share (`70%` Ambush, `50%` Blind); node tallies sum to fight totals.
6. `[GdUnit]` Every feed fires a pulse along its arrow and a log line; `Log list` v2 supports actor/kind filter chips, expandable folded repeats, and finished-fight result + top 3 reasons summary.
7. `[GdUnit]` **No-Spatial & Stances (`no-spatial-fight.md`)**: layout is strictly 1 side vs. 1 side with zero spatial positions; `STATUS` displays **`Composed`** (*Định Tâm*) and **`Pressing`** (*Áp Công*) (never legacy Still/Moving), and **`Bound`** (*Phược Thân*) visibly blocks escape channeling; successful escape ends labelled `Flight`.
8. `[GdUnit]` **M1 Talismans (`#18`) & Heavenly Tribulation (`#22`)**:
   - Ambush (`70%`, with Prep) and Blind (`50%`, skipping Prep) are split cleanly; Blind shows header badge `"Blind · Prep OFF"` (`<= 24` chars) and full opening log notice.
   - `STATUS` renders `pb_windup` progress bar + remaining seconds + cost/interrupt tooltip (`qi_paid`, `hp_blood` unrefunded, `pb_ready_cd` reset); Fight Log records channel start & mid-channel interrupt; health bar displays labelled floating `"-N Blood-Essence"`.
   - Combat Tile Grammar renders `kim_cuong` (`#BFB39A`, chamfered double-line Ward frame, shield badge), `than_hanh` (`#B08D57`, top-left diamond), *Phù Bảo* monochrome interior-only hanging imperial-seal banner + crest (zero border protrusion, no cinnabar second colour), unarmed/exhausted `"empty"` dimming, and `11 px` tabular corner numeral badges on `#0B0D10` plates (`<= 30%` tile area, zero `● ● ○` pips).
   - Heavenly Tribulation waves display live `run_remaining[slot]` and `run_pb_charges` (`1`/wave max while `ARMED`, deducted before `_end_life()` / `items_on_death`).
   - Post-Fight `Talismans Used` prints slips fired, `p_keep` preserved, *Phù Bảo* charges (`3/3 → 2/3`), `Blood-Essence paid: N HP`, burn-to-ash alert at `0/3`, and all 8 exact non-fire reasons.
9. `[GdUnit]` **M1 Companions / Swarms (`#19`)**:
   - Companions Strip sits at the bottom of both Side A and Side B, collapses to `0 px` height when a fighter has `0` companions (zero shift of HP/Qi/Formation), and mirrors `<= 4` tiles + `+N` overflow badge (opening `TooltipLayer` summary list).
   - Fight Log formats `[Beast] <Name>` and `[Swarm] <Species> ×<N_eff>` with §7.5 `dtype` icons on `#0B0D10` dark chips, renders UI-only `t = 0 ms` Swarm Overload header from `side_info.overload_notes` (outside `Fight.log_rows`), separates `Companions` into an independent `FightLog.FILTER_GROUPS` toggle, keys `FightLogRow.art_id = comp_id` so distinct beasts/swarms never merge in `Summary`, and keys `FightPlayback` cooldowns/damage by `comp_id`.
10. `[GdUnit]` Missing, corrupt, or unsupported fight records display the replay error state with `"Back to result"`; empty Wards/Items/Buffs/Debuffs/Status show `"none"`; `.` steps by event and `Shift+.` by pulse; past `fatigue_start` header shows `"Fatigue"` and fatigue ticks are labelled.
11. `[GdUnit]` **Performance:** Screen opens within **`<= 100 ms`** (`<= 6` frames at 60 FPS) and maintains **`<= 16.7 ms`** main-thread frame time during playback and scrubbing; `GameQuery` returns deep copies with zero session reads during `BackgroundCall` (`ADR-0006`); at `4×` speed `<= 1` floating number appears per side per pulse.
12. `[Screenshot]` At `1280 × 720` (`75%–100%` `UiScale`) and `1920 × 1080` (`75%–150%` `UiScale`), Rosewood Campaign Table surfaces show zero clipping, follow the `art-bible.md` §7.11 recommended type scale with `>= 4.5:1` contrast and visually legible text (no hard font-size floor), contain zero brass `#C9A25A` on parchment and zero cinnabar `#84191B` on dark wood, and mount all §7.5 log icons on `#0B0D10` chips.
13. `[Screenshot]` In greyscale and Coblis red-green simulation, node polarity, feed vs. adjacency, buff vs. debuff, talisman/*Phù Bảo* tile grammar, and damage types remain distinguishable.
14. `[Manual]` At `4×` with multiple arts, talismans, and companions firing on both sides, **no more than `3 flashes/s` appear across the whole screen** (`4+` simultaneous flashes downgrade to steady rim highlights); with Reduced Motion (`DisplayServer.accessibility_should_reduce_animation() == 1` or toggle), transitions are `0 ms` instant and nothing flashes or moves on its own.
15. `[Manual + GdUnit]` Every action works via keyboard alone (`F6`/`Tab`/arrows/`Q`/`F2`/`Enter`/`Esc`), mouse alone, and Partial gamepad (`A`/`B`/`X`/`Y`/`LB`/`RB`/`D-Pad`/`R3` Inspect); NVDA reads Fight Log lines and Breakdowns, sets `Control.accessibility_live` strictly via `AccessibilityServer.LIVE_OFF` / `LIVE_POLITE` / `LIVE_ASSERTIVE` (never `DisplayServer.AccessibilityLiveMode`), and announces the ending once.
16. `[Screenshot + GdUnit]` All strings resolve via dependency-injected `loc.t()`/`loc.tn()`/`loc.fmt` (zero bare `tr()`); under `en_PSEUDO` (`+40%`) and longest `vi` strings (formation name, `"Blind · Prep OFF"` `<= 24` chars, `[Beast]`/`[Swarm]`, `pb_windup`, `"-N Blood-Essence"`, Post-Fight 8 reasons), nothing clips and Vietnamese uppercase headers satisfy `1.35 <= effective_line_height / px <= 1.55`.
17. `[GdUnit + Screenshot]` **Backgroundless Element Icons, `FightChip`, `1280×720` Trays, Mechanical Tooltips & `practice_fight` Talisman Wiring (`2026-12-04`, `combat_status_icons_test.gd`):** All 18 element `buff_*.png`/`debuff_*.png` icons (incl. `buff_dark`/`debuff_dark`, 16 regenerated in `8a88f059a`) render via borderless, arrow-free `FightChip` with `1 px` 4-way silhouette shadow, centered below-icon `#0B0D10` count plate (`COUNT_BAND_H = 16 px`, widening cleanly for 3-digit counts & `↑`/`↓` colourblind prefix), and `null`-font-safe fallback pill; `1280×720` short screens (`_is_short_screen()`) keep `BUFFS`/`DEBUFFS`/`STATUS` titles above `26 px` chip flows while stacking `WARDS`/`ITEMS` beside `76 px` labels; buff/debuff/status chips show exact `combat_engine.json` mechanical rule summaries & live totals; and `GameQuery.practice_fight` populates normalized `slotted_combat` & `slotted_phu_bao` (honoring `blind_auto_arm`, `phu_bao_armed`, and `exclude_consumables`/`for_ranking`).

---

## Open Questions

1. ~~No art bible look yet.~~ **Closed 2026-11-30:** Rosewood Campaign Table (`design/art/art-bible.md` §§2, 4, 7) is now active and applied across this spec; accessibility tier is committed (Standard + reduced motion + menu/panel screen-reader support). Only the standalone `design/player-journey.md` remains to be authored.
2. Does a fight history exist for replays, and how many past fights does it retain?
3. How much does an Ambush or Blind fight reveal of the foe's loadout (Combat Open Question 4)? This spec shows the diagram's shape with `"?"` nodes until each fires.
4. **Boss phases** are not modelled by the combat engine yet *(narrowed 2026-11-30: companion targeting removed — fights are strictly 1v1 per `no-spatial-fight.md`, and companions act as pool-less `KIND_COMPANION` strike payloads per `spirit-beasts.md`)*.
5. Should a text version exist in the Debug Terminal first? *(Core combat text log exists in Debug Terminal; verify M1 Talisman/Companion parity lines during M1 stories.)*
6. ~~Port combat engine to GDScript.~~ **Narrowed 2026-11-30:** The pure `RefCounted` GDScript Combat Engine is ported (`src/gameplay/combat/fight/`, `ADR-0001`). Remaining engine work tracked here is strictly the M1 Talisman (`pb_windup`, `run_remaining`, `run_pb_charges`, 8 non-fire reasons) and Companion (`side_info.companions`, `overload_notes`, `FightLogRow.art_id = comp_id`) event/record fields.
7. ~~The diagram editor needs its own UX spec.~~ **Updated 2026-11-30:** `design/ux/diagram-editor.md` now exists; `fight-preparation.md` and the Result screen UX spec remain to be completed/linked.
8. ~~Large diagrams.~~ **Decided 2026-11-22:** `FormationBoard` holds up to 8 nodes at `1280 × 720` with `32 px` targets; larger diagrams scale down to the `32 px` floor then scroll within the board.
9. **Pattern library sync:** Existing library patterns (`Stat bar`, `Formation diagram`, `Status chip`, `Log list` v2, `Breakdown`, `Playback bar`, `Toast`, `Inspect mode`) are aligned; **`Link line`** and **`Floating number`** remain flagged for addition to `design/ux/interaction-patterns.md`.
10. ~~Gamepad tooltip access.~~ **Decided 2026-11-22:** Pad Inspect mode (`R3` right stick click), documented in Interaction Map.
