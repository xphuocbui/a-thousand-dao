# UX Spec: Beasts & Spirit Insects Window (`BeastsWindow`)

> **Template**: UX Spec
> **Status**: **Approved 2026-11-30** (independent Round 2 `/ux-review`: 0 blockers, 3 non-blocking advisories; 12/12 Round 1 issues closed)
> **Author**: ux-designer
> **Last Updated**: 2026-11-30
> **Screen / Flow Name**: `BeastsWindow` (Z6 Side Panel — Spirit Beasts & Spirit Insects)
> **Journey Phase(s)**: Between-Season Management, Pre-Combat Preparation, Post-Combat Recovery, Realm Progression, Continue-Mode Succession
> **Platform Target**: PC (Desktop — Keyboard + Mouse; Gamepad Partial; Touch None)
> **Accessibility Tier**: Standard (committed — `design/accessibility-requirements.md`, plus reduced motion and menu/panel screen-reader support via AccessKit)
> **Source GDD**: `design/gdd/spirit-beasts.md` (#19)
> **Related ADRs**: ADR-0005, ADR-0006, ADR-0010, ADR-0011, ADR-0013, ADR-0014
> **Related UX Specs**: `design/ux/hud.md`, `design/ux/interaction-patterns.md`, `design/ux/character-sheet.md`, `design/ux/inventory.md`, `design/ux/abode-screen.md`, `design/ux/sect-window.md`, `design/ux/outliner.md`, `design/ux/fight-screen.md`, `design/ux/fight-preparation.md`, `design/accessibility-requirements.md`
> **Patterns Used** (`design/ux/interaction-patterns.md`): Side panel with history (at 62% width, `ui_windows.json` `"widths": {"beasts": 0.62}`), Window sizes, Sticky header and pinned action bar, Tab bar, Wood ground and parchment inset, Section jumps, Portrait frame and round medallion, Icon tile, Stat bar, Breakdown, Link styles, Nested lockable tooltip, Decision window, Confirm in place, Inline chooser, Reply strip, Refusal note, Look-only lock, Toast
> **New Patterns Flagged** (for `design/ux/interaction-patterns.md`): Multi-item value picker (`Decision window` variant), Budget-coupled quantity slider (`Slider + SpinBox + Preset Chips`), Priority-ordered roster row (`↑`/`↓` drag-free reorder), State pill (dark-tinted word-bearing badge on parchment)

---

## 1. Purpose & Player Need

**The player arrives at this screen wanting to** inspect, feed, grow, evolve, and configure their **Spirit Beasts (Linh Thú)** and **Spirit Insect (Linh Trùng)** colonies under **Beast Taming (Ngự Thú)** mastery so they know exactly what combat power, build hooks, mount speed, and seasonal upkeep their companions bring before committing their next season or entering a fight.

Without a dedicated companion management window, Beast Taming builds would force players to hunt across inventory, character stats, and combat logs to understand why a beast refused to fight, whether a colony's seasonal diet will trigger Hunger Shock or Swarm Backlash, or how a multi-colony deployment splits its **Divine Sense (Thần Thức)** budget. `BeastsWindow` gathers both companion engines into one readable Rosewood Campaign Table side panel where every slot cap, load share, upkeep bill, lifespan (thọ nguyên) countdown, and advancement or evolution trade-off is printed before commitment (Pillar 2: *Every Number Is Bounded and Visible*; Pillar 3: *Power Is Built, Not Given*).

- **Player goal**: Review all owned Spirit Beasts and Spirit Insect colonies at a glance, adjust combat deployment and seasonal care modes safely, and commit weighty progression actions (**Beast Advancement (Thú Đột Phá)**, **Blood-Soul Contract (Huyết Khế)**, **Devouring Evolution (Thôn Phệ Tiến Hóa)**, tending, culling, or dismissal) with complete pre-commit math.
- **Game goal**: Surface all companion capacities, upkeep risks, cross-realm (`+1` realm) constraints, Đạo Đồ Capability `#16`/`#17` rules, and `Step 13b` seasonal transitions without hiding penalties or allowing invalid loadouts to brick a `Blind` combat encounter.

---

## 2. Player Context on Arrival

| Question | Answer |
|---|---|
| **What was the player just doing?** | Usually between seasons on the map after: (a) taming a defeated wild Spirit Beast (`try_tame`), (b) hatching a `beast_egg` or `insect_brood` in `InventoryWindow`, (c) reading a Season Summary / HUD Group 4 alert (Swarm Overload, Beast Injured, Unfed / Cross-Realm Unrest, Ready to Advance, Ready to Evolve), (d) returning home to their Cave Abode (động phủ) **Spirit Beast Pen & Insect Garden (Linh Thú Viên)**, (e) breaking through to a new realm (unlocking `+1` advancement or a dormant heirloom colony), or (f) stepping into a Continue-mode heir after succession. |
| **What is their emotional state?** | Ranges from calm long-term planning (checking breeding pace and material budgets) to urgent concern after a narrow fight or unpaid tick (treating an injured Natal beast, preventing Swarm Backlash, or fixing a Swarm Overload trim). |
| **What cognitive load are they carrying?** | Moderate to high: tracking two distinct companion pools (individual WorldDB beasts vs. lightweight swarm colonies), a shared Divine Sense **Swarm Control Budget (`B_swarm`)**, seasonal spirit stone (linh thạch) + elemental diet logistics, rare/aged-herb auto-feed exclusions, and mutually exclusive Đạo Đồ Capability `#16`/`#17` constraints. |
| **What information do they already have?** | Current spirit stones, realm, and alerts from the HUD top bar (Z1/Z1a); possibly a specific companion alert or Season Summary line that triggered the visit. |
| **What are they most likely trying to do?** | Toggle Active/Benched beasts, tune `N_deploy` within `B_swarm`, switch colony care mode (`Breed` / `Maintain` / `Dormant`), check next-season diet coverage, tend an injured beast, or launch a 1-season Beast Advancement / Devouring Evolution / Natal binding. |
| **What are they likely afraid of?** | Accidentally triggering Violent Natal Severance (`+15` Heart Demon (Tâm Ma), `-10%` current bar cultivation progress (tu vi)) instead of Peaceful Unbinding; culls or 80% Devouring Evolution shrinking their swarm unexpectedly; auto-feed burning century-aged herbs or rare cores; waking a dormant colony without seeing the immediate upfront fee and re-hibernation lock; or getting caught in a `Blind` ambush with an invalid Capability `#17` loadout. |

**Emotional design target**: Deliberate, forensic command — warm, weighty stewardship over named lifelong companions on Tab 1 and crisp, legible control over volatile swarm numbers on Tab 2, with zero silent traps.

---

## 3. Navigation Position

**Screen hierarchy**:

```text
Map Screen (HUD — live behind Z6)
  └── Z6 WindowHost (left side panel, 62% layout width; history_max = 20)
        └── BeastsWindow  [widths.beasts = 0.62]
              ├── Tab 1: Spirit Beasts (Linh Thú)
              │     ├── Z7 Decision window: Bind Natal Beast
              │     ├── Z7 Decision window: Peaceful Unbind vs. Sever & Release (Natal)
              │     └── Z7 Decision window: Beast Advancement (multi-item material_selection)
              └── Tab 2: Spirit Insects (Linh Trùng)
                    ├── Inline chooser: Cull Colony (keep_count)
                    └── Z7 Decision window: Devouring Evolution (multi-item material_selection)
```

- **Host & Modal Behavior**: `BeastsWindow` is a **non-modal Z6 side panel** hosted by `WindowHost` (`src/ui/windows/window_host.gd`), occupying `62%` of the layout width (`ui_windows.json` `"widths": {"beasts": 0.62}` — `1190 px` at `1920×1080`, `794 px` at `1280×720`), matching `CharacterWindow`, `SectWindow`, `RankingsWindow`, and `CodexWindow`. The map remains visible and live in the remaining `38%` on the right. It is **never** a `FullScreenHost` screen. Opening an entity link inside `BeastsWindow` (such as `[Character ›]`, `[Inventory ›]`, or `[Codex: Beasts ›]`) replaces the panel as a `WindowHost` history step; opening `[Abode ›]` transitions to `FullScreenHost` (`AbodeScreen`). Heavy irreversible choices mount as **modal Z7 `Decision window`s** that always centre **over the full dimmed viewport** (never squeezed right of Z6), sized by `clamp(int(0.40 * layout_width), min(480, layout_width - 32), 768)` (`512 px` at `1280×720`, `768 px` at `1920×1080`, guaranteeing `min <= max` across all viewports) with focus trapped inside until answered or cancelled.
- **Boundary with Sibling Screens (External Touchpoints Owned Elsewhere)**:
  - `InventoryWindow` (`design/ux/inventory.md`): owns `beast_egg` (*Trứng Linh Thú*) and `insect_brood` (*Trùng Noãn*) `[Hatch]` actions (`Confirm in place` printing `"Spends 1 season"` + dynamic `brood.start_count` + Cap `#17` notice; closes `InventoryWindow` and yields cleanly to `hud.md:740`'s Z7 post-turn queue rather than forcing `BeastsWindow` open over Z7).
  - `SectWindow` (`design/ux/sect-window.md`): owns the `SERVICES` **Sect Beast Hall (Ngự Thú Đường)** 1-per-life starter egg/brood purchase.
  - `AbodeScreen` (`design/ux/abode-screen.md`): owns building, raising, and Rule-9 slot-short `Sleep`/`Wake` on the `beast_pen` home work; clicking `[Manage Companions]` on the `beast_pen` card leaves `FullScreenHost` back to the map and opens Z6 `BeastsWindow`.
  - `event_resolver.gd` (Z7 modal): owns the post-fight opt-in `try_tame` `Decision window` after defeating an eligible wild beast.
  - `Fight Preparation` (`design/ux/fight-preparation.md`) & `FightScreen`/`FightLog` (`design/ux/fight-screen.md`): own per-fight-only temporary companion overrides (`Foreseen`/`Ambush`; locked in `Blind`), the collapsible bottom Companions Strip (`<= 4` tiles + `+N` overflow, screen-wide `<= 3 flashes/s`), and the `"Companions"` log filter.
  - `Outliner` (`design/ux/outliner.md`): owns the Z2 `COMPANIONS` section sharing `outliner_pins_max = 12` (using `"colony:" + colony_id` namespacing for colonies).
- **`EscRouter` Precedence (when `BeastsWindow` or its children hold focus)**:
  1. If a text control (`LineEdit` custom nickname or `SpinBox` edit) has focus or active IME composition (`InputGuards.is_text_input_active()`): cancel IME composition / blur and revert unsaved edit.
  2. If `TooltipLayer` has an open tooltip chain: close top tooltip level (returning focus to its source).
  3. If a Z7 `Decision window` modal (`bind_natal_beast`, Natal unbind/release, `advance_beast`, `evolve_swarm`) is open: cancel and close modal (returning focus to its launching button).
  4. If an inline `Confirm in place` or `Inline chooser` (`cull_colony`, `wake_colony`, `tend_beast`, non-Natal `release_beast`, `disband_colony`) is open/armed: disarm/collapse it (returning focus to the row action button).
  5. Otherwise: close `BeastsWindow` (returning focus to the opener control; never minimises a waiting event card or opens the Game Menu on the same press).

---

## 4. Entry & Exit Points

### Entry Table

| Entry Source | Trigger | Transition Type | Data / Context Passed In | Initial Tab & Focus |
|---|---|---|---|---|
| **Map Screen (Hotkey)** | Press `B` (rebindable; suppressed during text/IME input or `letter_hotkeys: false`) | Z6 fade + `2 px` settle (`120 ms`) | None (player context) | Restores remembered tab & scroll (default: Tab 1); focuses first enabled roster/tab control |
| **`CharacterWindow` C5 Action Bar** | Click / Enter on mandatory 4th C5 button **`[Companions]`** (`Inventory`, `Đạo Đồ`, `Rankings`, `Companions` — preserves Z2 `<= 12` button cap; guarantees mouse-only, gamepad, and `letter_hotkeys: false` access) | Z6 panel swap (adds `WindowHost` history step) | None (player context) | Restores remembered tab (default: Tab 1); focuses tab bar / first companion row |
| **Authored Beast Link** (Chronicle, Codex, Map, Season Summary) | Click / Enter on a **player-owned** authored Spirit Beast name link *(wild/NPC authored beasts route to `CharacterWindow` instead)* | Z6 panel open / swap | `subject_id = beast_id` | Tab 1 selected & scrolled to `beast_id`; focuses Selected Beast Detail Pane heading |
| **Outliner `COMPANIONS` Row** | Click / Enter on pinned beast (`beast_id`) or colony (`"colony:" + colony_id`) | Z6 panel open / swap | `subject_id` (beast or colony) | Tab 1 (beast) or Tab 2 (colony), selected on that companion |
| **HUD Z1a Group 4 Alerts** | Click / Enter on Warning (Swarm Overload, Beast Injured, Unfed / Cross-Realm Unrest) or Opportunity (Beast Ready to Advance, Colony Ready to Evolve) | Z6 panel open / swap | `tab` + `subject_id` of first matching companion | Matching tab selected on alerted companion (or Overload banner on Tab 2) |
| **Season Summary / Seclusion Digest** | Click `[Open BeastsWindow]` link on hatch, feed, injury, aging, or evolution summary line (after Z7 clears) | Z6 panel open | `tab` + `subject_id` | Matching tab selected on the affected companion |
| **`AbodeScreen` `beast_pen` Card** | Click `[Manage Companions]` | Leaves `FullScreenHost` to Map, then opens Z6 `BeastsWindow` | None | Restores remembered tab (default: Tab 1) |
| **`WindowHost` History** | `Alt+←` / `Alt+→`, Mouse 4 / 5, or `B1` `<` `>` frame arrows | Z6 panel swap | Stored `(kind: "beasts", subject_id, tab, scroll)` | Restores recorded tab, selection, and scroll (or Dead/Gone notice if beast died) |

### Exit Table

| Exit Action | Destination | Transition Type | Data Returned / Committed | Notes |
|---|---|---|---|---|
| **`[×]` button / `Esc` (top level) / `B` toggle** | Map Screen | Z6 fade out (`90 ms`) | None (unsaved nickname draft reverted; all prior actions already committed) | Focus returns to opener; `TooltipLayer.close_all()` |
| **`WindowHost` `<` / `>` / `Alt+←` / `Alt+→`** | Previous / Next Z6 panel in history | Z6 panel swap | Saves current `(tab, subject_id, scroll)` in history | History cap `history_max = 20` |
| **Action Bar `[Character ›]` / `[Inventory ›]` / `[Codex: Beasts ›]`** | Target Z6 window | Z6 panel swap (pushes history step) | None | Opens `Codex` directly to `BOOK_BEASTS` when clicking `[Codex: Beasts ›]` |
| **Action Bar `[Abode ›]`** | `AbodeScreen` (`FullScreenHost`) | Closes Z6, opens `FullScreenHost` | None | Unavailable / tooltip-explained if player has no home yet (opens no-home abode view) |
| **Confirm 1-Season Action** (`advance_beast`, `bind_natal_beast`, `unbind_natal_beast`, `tend_beast`, `evolve_swarm`) | Runs off-thread `BackgroundCall` turn gate → yields to `hud.md:740` Z7 queue | `Decision window` / `Confirm in place` closes; `TooltipLayer.close_all()` clears open tooltips; `BeastsWindow` enters Busy state then refreshes (or stays behind Z7 Summary/Event Card) | Commits 1-season state + `MoneyLedger` `"craft_fuel"` spend | **One-way / irreversible** (gated by mandatory confirmation printing `"Spends 1 season"`); `TooltipLayer.close_all()` prevents stale tooltips over Z7 turn results |
| **Confirm Destructive 0-Season Action** (`release_beast`, `cull_colony`, `disband_colony`, wake `dormant` colony) | Remains in `BeastsWindow` (refreshed via `GameQuery.beasts`) | Inline confirm / modal closes; `B4` Reply strip updates | Commits release/cull/disband or upfront `maintain_feed` wake fee | **One-way / irreversible** (`0` stone/material refund on cull/disband; Natal violent severance inflicts `+15` Heart Demon & `-10%` bar `tu_vi`) |
| **Combat / Tribulation / Succession Trigger** | `FightScreen` / `Tribulation` / `Succession` (`FullScreenHost`) | Z6 closes immediately; `TooltipLayer.close_all()` | None | On player death in Continue mode, surviving companions are held intact across `"succession"` |

---

## 5. Layout Specification

### 5.1 Information Hierarchy

Ranked from highest priority (seen immediately on arrival) to lowest (discovered via selection, scroll, or tooltip):

1. **Global Companion Budgets & Mode Constraints (`B2` Sticky Header)** — Beast Slots (`used / beast_slots_total`), Colony Slots (`used / colony_slots_total`), Swarm Control Budget (`Σ load_i / B_swarm Load` + Overload alert badge), Beast Taming (*Ngự Thú*) rank `L`, active Mount travel bonus, Beast Pen (*Linh Thú Viên*) status (`At Home Lv N` / `Active Away` / `Fading` / `Dormant` / `None`), and active Đạo Đồ keystone banners (Capability `#16` *Ten Thousand Beasts, One Heart*, Capability `#17` *Beast Soul Union*, or Wood keystone *Spirit Garden*).
2. **Urgent Risks & Blockers (Top Banners + Row `State pill`s)** — Swarm Overload trim warning, Beast Injured (`+ Recovery starts next season` when `injured_this_season`), Disobedient / Unfed / Cross-Realm Unrest (`+1` realm `< 60` loyalty; non-Natal `loyalty == 0` wild-return warning), Beast Pen `Fading` warning, Lifespan warning (`<= 10%` remaining with `⌛`), Rare/Aged-herb auto-feed skip warning, `heirloom_locked` realm requirement, `Look-only lock`, and `focus_yield_share < 0.50` 1-season lock.
3. **Roster & Combat Deployment (`B3` Roster List + `B6` Deploy Controls)** — Active vs. Benched beasts (enforcing max-1 active `+1` Spirit Beast & Cap `#17` 1-click radio swap), Colony priority order (`↑`/`↓`), `N` count, Care Mode (`Breed`/`Maintain`/`Dormant`), and `N_deploy` vs. `B_swarm` & `N_deploy_min[t]`.
4. **Growth, Bond, & Progression (`B6` Selected Detail Pane)** — Beast realm/stage (`0..3`) cultivation (`tu_vi`) gauge, `beast_lifespan` age bar, Loyalty gauge with `30`/`60` thresholds and Natal (`50`) / Cap `#16` (`30`) floors, Natal Blood-Soul Contract (`bond_years`, `5 × sqrt(years)`), Pack Resonance, Swarm Sovereign (*Trùng Vương*) badge, and Advancement / Devouring Evolution readiness.
5. **Deep Mechanics & Maintenance (`B6` Secondary Controls + 7 `Breakdown` Tooltips)** — Full combat contribution (`c_comp_base`, `c_comp_eff`, `cd_eff_ms`, `beast_hook_scale`, `payload_scale`, share-weighted `colony_split_mult`), seasonal feed/diet math (`feed_cut`, `diet_credit`, `prepaid_feed_lt`, `3.5×` substitute), custom nickname edit, `breed_target`, Outliner pin, Tend, Cull, Release/Unbind, and Disband.

---

### 5.2 ASCII Wireframes

#### Wireframe A — Tab 1: Spirit Beasts (*Linh Thú*) (`1920×1080`, Z6 62% width = `1190 px`)

```text
┌──────────────────────────────────────────────────────────────────────────────────────────┐
│ [<] [>]  Companions — Spirit Beasts & Spirit Insects                                 [×] │ B1 Frame
├──────────────────────────────────────────────────────────────────────────────────────────┤
│ Ngự Thú Lv 4  ·  Beast Pen: At Home Lv 3 (Active)  ·  Mount: +35% (Hàn Vũ)              │ B2 Sticky
│ [Beasts 2 / 4] [Colonies 2 / 4] [Swarm Load 255 / 459] [Vitality +20%]                  │   Header
│ ([Spirit Beasts (2/4)])  [Spirit Insects (2/4)]                                          │   Tab Bar
├────────────────────────────────────────┬─────────────────────────────────────────────────┤
│ B3 ROSTER LIST (use_side(420, true))   │ B6 SELECTED BEAST DETAIL (GameWindow.body ~65%) │
│ Rosewood ground · Parchment cards      │ ┌──────────┐  Hàn Vũ (Cold Feather) [Natal ✦]   │
│ ┌────────────────────────────────────┐ │ │          │  [Edit Name] (hidden on authored)  │
│ │● [48px] Hàn Vũ  [Natal ✦] [Mount] │ │ │ 112x140  │  Crane & Raptor (Hạc Ưng) · Wind   │
│ │  Portrait/  Kết Đan (+1) · Mid     │ │ │ Portrait │  Tags: crane, bird, mount          │
│ │  PLACEHOLD  Loyalty 82 · 116 LT/sn │ │ │  (or     │  Core Formation (Kết Đan) · +1 ⚠   │
│ │  ● Active   [Toggle]  [Pin ★]      │ │ │ PLACEHLD)│  Stage: Mid (1/3) · Tu vi 64 / 100 │
│ └────────────────────────────────────┘ │ └──────────┘  [===========-------] +14.8 / sn   │
│ ┌────────────────────────────────────┐ │                                                 │
│ │  [48px] Bất Phệ                    │ │  AGE & LIFESPAN (THỌ NGUYÊN)                    │
│ │  Portrait/  Luyện Khí · Peak (3/3) │ │  Age 598 / 650 y (52 y left) ⌛ Near end!       │
│ │  PLACEHOLD  ⚠ Injured (2 sn)       │ │  LOYALTY & CONTROL                              │
│ │  ○ Benched  [Toggle]  [Pin ☆]      │ │  [================----] 82 / 100                │
│ └────────────────────────────────────┘ │  Min deploy: 60 (+1 realm) · Natal floor: 50    │
│                                        │  BLOOD-SOUL CONTRACT (HUYẾT KHẾ)                │
│                                        │  Bond: 16.0 y · +20.0% Power & Speed (Breakdown)│
│                                        │  COMBAT & SYNERGY                               │
│                                        │  Share: 0.95 → 1.09 eff · Cadence: 758 ms       │
│                                        │  Hook (×1.58): Own +1.58 Wind / Foe +1.58 Wind  │
│                                        │  Pack Resonance ⟡: Active (with Thiết Khải)     │
│                                        │  SEASONAL UPKEEP                                │
│                                        │  116 linh thạch / season (+1 realm ×2, −23%)    │
│                                        │  ─────────────────────────────────────────────  │
│                                        │  [Advance Realm…] (disabled: needs Stage 3)     │
│                                        │  [Peaceful Unbind / Release…]                   │
│                                        │  [Tend (58 LT)…] (disabled: healthy & loyal)    │
│                                    ▾   │  [Active in Combat ✓] [Pin to Outliner ★]       │
├────────────────────────────────────────┴─────────────────────────────────────────────────┤
│ B4 Reply strip: "Tended Bất Phệ: −5 linh thạch, Injury cleared, Loyalty 55 → 70."   [×] │
├──────────────────────────────────────────────────────────────────────────────────────────┤
│ B5 Action bar:  Character ›   Inventory ›   Abode ›   Codex: Beasts ›                    │
└──────────────────────────────────────────────────────────────────────────────────────────┘
```

#### Wireframe B — Tab 2: Spirit Insects (*Linh Trùng*) (`1920×1080`, Z6 62% width = `1190 px`)

```text
┌──────────────────────────────────────────────────────────────────────────────────────────┐
│ [<] [>]  Companions — Spirit Beasts & Spirit Insects                                 [×] │ B1 Frame
├──────────────────────────────────────────────────────────────────────────────────────────┤
│ Ngự Thú Lv 4  ·  Beast Pen: At Home Lv 3 (Active)  ·  Mount: +35% (Hàn Vũ)              │ B2 Sticky
│ [Beasts 2 / 4] [Colonies 2 / 4] [Swarm Load 255 / 459] [Vitality +20%]                  │   Header
│ [Spirit Beasts (2/4)]  ([Spirit Insects (2/4)])                                          │   Tab Bar
├──────────────────────────────────────────────────────────────────────────────────────────┤
│ SWARM CONTROL BUDGET  [============----------]  255 / 459 Load (56%)  (Breakdown)        │ B2b Budget
│ (When overloaded: ⚠ OVERLOAD 520 / 459 Load — Colony #2 trimmed 200 → 0 [below Min 30])  │   Strip
├────────────────────────────────────────┬─────────────────────────────────────────────────┤
│ B3 COLONY LIST (use_side(420, true))   │ B6 SELECTED COLONY DETAIL (GameWindow.body ~65%)│
│ ┌────────────────────────────────────┐ │ [48px #1E2227 Tile] Iron-Shell Beetle           │
│ │● #1 [40px] Iron-Shell Beetle · T2  │ │ (Thiết Khải Giáp Trùng) · Tier 2 (+1 Realm)     │
│ │  [Sovereign ♛] [Pack Res ⟡]        │ │ Metal (Kim) · [Sovereign ♛] [Pack Resonance ⟡]  │
│ │  Count: 100  ·  Mode: Breed        │ │ Count: 100  ·  Next Evolve: 100 / 600           │
│ │  Deploy: 100 (Load 255)  [↑] [↓]   │ │                                                 │
│ └────────────────────────────────────┘ │ SUB-ROW A — CARE & UPKEEP (HFlowContainer wrap) │
│ ┌────────────────────────────────────┐ │ Mode: ([Breed]) [Maintain] [Dormant]            │
│ │  #2 [40px] Frost-Silk Worm · T1    │ │ Dormant: 0 / 8 sn · Protected by Beast Pen      │
│ │  [Heirloom 🔒]                     │ │ Breed Target: [ 250 ] (0 = none)                │
│ │  Count: 180  ·  Mode: Dormant      │ │ Diet Credit: 14 / 98 · [☐ Stone Sub (3.5×)]     │
│ │  Deploy: 0 (Load 0)      [↑] [↓]   │ │ Next Season: 57 LT + 84 Diet — ✓ Covered        │
│ └────────────────────────────────────┘ │ ⚠ Skipped 2 rare/aged item(s) (guard active)    │
│                                        │                                                 │
│                                        │ SUB-ROW B — SWARM DEPLOYMENT                    │
│                                        │ Deploy: [=======|---] [ 100 ] / 100             │
│                                        │ Presets: [0] [Min 30] [50%] [Max Fit] [All]     │
│                                        │ Load: 255 / 459 (204 free) · Share: 100% → ×1.00│
│                                        │ Combat: c 0.88→0.97 · 770 ms · Payload ×1.97    │
│                                        │ Effects: Metal debuff + Qi Burn (2.0 s cd)      │
│                                        │                                                 │
│                                        │ SUB-ROW C — ACTIONS                             │
│                                        │ [Devouring Evolution…] [Cull…] [Disband…] [Pin] │
├────────────────────────────────────────┴─────────────────────────────────────────────────┤
│ B4 Reply strip (collapsed when empty)                                                    │
├──────────────────────────────────────────────────────────────────────────────────────────┤
│ B5 Action bar:  Character ›   Inventory ›   Abode ›   Codex: Beasts ›                    │
└──────────────────────────────────────────────────────────────────────────────────────────┘
```

#### Wireframe C — Modal Z7 `Decision window`: Multi-Item `material_selection` Picker (`advance_beast` / `evolve_swarm`)

```text
╔══════════════════════════════════════════════════════════════════════╗
║  Devouring Evolution (Thôn Phệ Tiến Hóa) — Iron-Shell Beetle (T1→T2) ║
║  Spends 1 season  ·  Fuel: 1,540 linh thạch (craft_fuel, −23%)       ║
╠══════════════════════════════════════════════════════════════════════╣
║  REQUIREMENTS                                                        ║
║  ✓ Colony awake (Maintain)    ✓ Count 250 / 250    ✓ Purse ≥ 1,540   ║
║  ✓ Min Rarity: ItemRarity ≥ 3 (Trung+)  [Beast Catalyst: N/A / ✓]    ║
║  Material Value: [==================--] 360 / 320  (+40 overshoot)   ║
║                                                                      ║
║  ELIGIBLE INVENTORY  [Search materials… (Ctrl+F)   ] (folded NFC)    ║
║  (Excludes linh_thach_khoang, bound, reserved, planted, breakthrough)║
║  [✓] Tử Kim Sa (R4 · ItemRarity 5 · Val 180)   Qty: [ 2 ] / 3  = 360 ║
║  [ ] Tinh Thiết (R1 · ItemRarity 2) — Below min rarity (needs ≥ 3)   ║
║  [ ] Xích Huyết Đằng (10 yr · Herb Credit 22) — Element mismatch     ║
║                                                                      ║
║  ODDS & OUTCOME PREVIEW                                              ║
║  Success Chance: 68.4% (Breakdown)  ·  Pity Insight: +0 pp (max 30)  ║
║  • On Success (0.20×): Tier 1 → 2 · Survivors: 250 → 50 insects      ║
║    Swarm Sovereign Awakening Roll: 25.0% (permanent if awakened)     ║
║    Or if sovereign: "Swarm Sovereign: Already Awakened (preserved)"  ║
║  • On Failure (0.60×): Tier stays 1 · Survivors: 250 → 150 insects   ║
║    Materials & fuel spent · +10 pp Pity Insight (no Step 13b shock)  ║
║                                                                      ║
║                            ● [Cancel]    [Devouring Evolution] (cinn)║
╚══════════════════════════════════════════════════════════════════════╝
```

*(For `advance_beast`, the same picker displays the beast-catalyst checkmark `✓ ≥ 1 beast material (resource_kind == "beast")`, `V_core` target `[—, 80, 240, 800, 2800]`, safe-failure outcome `Alive · Injured 2 seasons · +15 pp Insight (max 45 pp)`, and cinnabar commit button **`[Advance Realm]`**.)*

---

### 5.3 Compact `1280×720` Layout & `UiScale` Adaptation Notes

- **Window width & scaling floor (`hud.md:767–771`)**: `ui_windows.json` sets `"widths": {"beasts": 0.62}` (`794 px` at `1280×720`; `1190 px` at `1920×1080`). `UiScale` applies `effective_scale = min(saved_scale, cap)` with automatic factor `max(1, min(w/1920, h/1080))` so the layout area never drops below `1280×720` (`75%–100%` `UiScale` at `1280×720`; `75%–150%` at `1920×1080`+). Text floors (`16 px` body, `14 px` secondary/tooltip, `11 px` tile badge) hold at `>= 100%` `UiScale`.
- **Deterministic Split & Compact Folding (`compact_width = 1500` in `ui_windows.json:7`)**:
  - **Header (`B2`)**: The 4 summary `Icon tile`s fold from a 4-column row into a 2×2 compact grid; the sub-header line (`Ngự Thú` / `Beast Pen` / `Mount`) wraps cleanly across 2 lines via `HFlowContainer`.
  - **Wide Layout (`layout_width > 1500`, e.g., `1920×1080` = `1190 px` panel)**: Mount **`B3` Roster List** on the **left** via **`GameWindow.use_side(420, true)`** (`420 px`, `~35%` of `1190 px`) and **`B6` Selected Detail Pane** in **`GameWindow.body`** (`~760 px`, `~65%`). Mounting `B6` in `GameWindow.body` enables native `GameWindow.jump_to()` *Section jumps* (`Home`/`End`, `LT`/`RT`) on every `B6` section heading while keeping `B3` pinned and independently scrollable on the left.
  - **Compact Layout (`layout_width <= 1500`, e.g., `1280×720` = `794 px` panel)**: Deterministically fold into a **single vertical column inside `GameWindow.body`** (`B3` Roster List stacked above `B6` Selected Detail Pane; `side` hidden), matching *Window sizes* (`interaction-patterns.md:704–705`) and `InventoryWindow` `I6` with full `+40%` localization expansion headroom.
  - **Zero Horizontal Scroll (`ScrollContainer.SCROLL_MODE_SHOW_NEVER`)**: Per `game_window.gd:53–56`, *Window sizes* (`interaction-patterns.md:699–701`), and `InventoryWindow` `I6`, horizontal scrollbars are **strictly forbidden**: both `scroll` (`B6` body) and `_side_scroll` (`B3` side) use **`ScrollContainer.SCROLL_MODE_SHOW_NEVER`** (never `SCROLL_MODE_DISABLED`, which passes child minimum widths upward and breaks the `0.62` share), relying on `HFlowContainer` and `TextServer.AUTOWRAP_WORD_SMART` so the window strictly obeys its `0.62` width. Tab 2 Sub-row A wraps cleanly across 2–3 lines inside an `HFlowContainer`; Sub-row B places the Slider + `SpinBox` on line 1 and the 5 preset chips (`0` / `Min` / `50%` / `Max Fit` / `All`) wrapped on line 2 beneath it; Sub-row C buttons wrap cleanly via `HFlowContainer`.
  - **Portrait Scaling**: Framed beast portrait in `B6` scales from `112×140 px` (wide) to `88×110 px` (compact); roster thumbnails remain `48×48 px` (Tab 1) / `40×40 px` (Tab 2).

---

### 5.4 Layout Zones

| Zone | Description | Size (1920×1080 / 1280×720) | Scrollable? | Overflow Behavior |
|---|---|---|---|---|
| **B1 Frame** | WindowHost title bar: Back (`<`), Forward (`>`), Title, Close (`[×]`) | `100%` width × `40 px` | No | Title truncates with `…` only if extreme |
| **B2 Sticky Header** | Mastery/Pen/Mount summary line, 4 `Icon tile`s (Beast Slots, Colony Slots, Swarm Load, Companion Vitality), `Tab bar`, optional Cap `#16`/`#17`/`Spirit Garden` mode banner, and (Tab 2 only) `B2b` Swarm Control Budget bar + Overload banner | `100%` width × `~148–210 px` | No | `HFlowContainer` wraps cleanly; tiles collapse 4→2 columns when compact |
| **B3 Roster List** | Left pinned pane via `GameWindow.use_side(420, true)` when `> 1500`; deterministically stacked top inside `GameWindow.body` when `<= 1500` (`1280×720`): Rosewood ground holding parchment companion cards/rows | `420 px` (`~35%` wide) / `100%` (compact fold) × flex height | Yes (vertical only, `SCROLL_MODE_SHOW_NEVER`) | Styled antique-brass vertical scrollbar; zero horizontal scroll |
| **B6 Selected Detail Pane** | Primary column inside `GameWindow.body` (`~65%` wide, hosting native `GameWindow.jump_to()` Section jumps on `B6` headings); deterministically stacked below `B3` inside `GameWindow.body` when `<= 1500` (`1280×720`) | `~760 px` (`~65%` wide) / `100%` (compact fold) × flex height | Yes (vertical only, `SCROLL_MODE_SHOW_NEVER`) | `HFlowContainer` + `AUTOWRAP_WORD_SMART` wrap sub-rows & `State pill`s; zero horizontal scroll |
| **B4 Reply Strip** | Pinned result banner above action bar after any action or refusal | `100%` width × `0 px` (hidden) to `72 px` (max 3 wrapped lines) | No | Wraps up to 3 lines; dismiss `[×]` button |
| **B5 Pinned Action Bar** | Cross-window navigation links (`Character ›`, `Inventory ›`, `Abode ›`, `Codex: Beasts ›`) | `100%` width × `40 px` | No | Wraps or shrinks labels gracefully within `<= 4` buttons |
| **Z7 Modal Overlay** | `Decision window` modals (`Bind Natal`, `Unbind/Sever`, `Advance Realm`, `Devouring Evolution`) — **always centred over the full dimmed viewport** (never right of Z6) | Width `clamp(int(0.40 * layout_width), min(480, layout_width - 32), 768)` (`512 px` at `1280×720`, `768 px` at `1920×1080`; `min <= max` always holds, `>= 480 px` at `1280×720` and `<= 768 px` at `1920×1080`) × content height | Body scrolls (`SCROLL_MODE_SHOW_NEVER`); commit/cancel footer pinned | Focus trapped inside modal; full viewport backdrop dimmed 30% |

---

### 5.5 Component Inventory

| Zone | Component | Type | Content Displayed | Interactive | Pattern Reference | Visual / Art Bible Notes |
|---|---|---|---|---|---|---|
| **B1** | History & Close | Buttons (`<`, `>`, `[×]`) | WindowHost history (`history_max = 20`) & close | Yes | *Side panel with history* | Wood plaque, brass rim; `>= 32×32` layout px |
| **B2** | Summary Strip | `HFlowContainer` of text + links | `Ngự Thú Lv L (XP/100)`, `Beast Pen` status link (`At Home Lv N` / `Active Away` / `⚠ Fading` / `Dormant` / `None`), active `Mount` name & `+X%` (or fallback / `"None"`) | Hover Breakdown; Pen link → Abode | *Link styles*, *Breakdown*, **NEW: State pill** | Bone `#E8D9B5` on rosewood `#2A1A12`; underlined light cinnabar `#E88A78` links on wood; `Fading` shows cinnabar `State pill` warning before losing `+1` colony slot & dormancy protection |
| **B2** | 4 Companion `Icon tile`s | `Illustrated.tile` grid (4 cols / 2 compact) | (1) Beast Slots `used / total`, (2) Colony Slots `used / total`, (3) Swarm Load `Σ load / B_swarm`, (4) **Companion Vitality / Endurance** (`companion_health_pct`) | Focus stop + hover/`Q` → **Breakdowns #1, #2, #6** | *Icon tile*, *Breakdown* | Parchment inset `#E3D4AE`, ink `#2B2118`, `tnum` tabular figures; gilt `#5E4316` heading (never brass on parchment) |
| **B2** | Mode Constraint Banner | Contextual inset banner | Shown when Cap `#16`, Cap `#17`, or `Spirit Garden` active (e.g., Cap `#17`: `"Beast Soul Union: 1 combat companion max · ×2 share (+20% cap17_natal_bonus when Natal; sole swarm doubles c_swarm_base only, payload_scale 1×) · −1 art slot"`) | Hover/`Q` → capability tooltip | *Wood ground and parchment inset* | High-contrast ink on parchment + icon; `AUTOWRAP_WORD_SMART` |
| **B2** | Tab Bar | 2 Toggle buttons | `Spirit Beasts (used/total)` and `Spirit Insects (used/total)` | Click, Enter, `Ctrl+Tab` / `Ctrl+Shift+Tab` | *Tab bar* | Wood plaque; active tab lit brass rim + notch; accessible name adds `", selected"` |
| **B2b** | Swarm Control Budget Bar (Tab 2) | `Stat bar` + Overload banner | `Σ load_i / B_swarm Load (%)`; when overloaded, cinnabar `⚠ OVERLOAD` banner listing exact reverse-priority `N_deploy → N_eff` trims & zeroed `k > 0` stumps | Hover/`Q` → **Breakdown #2 (`B_swarm` & `load_i`)** | *Stat bar*, *Breakdown* | Recessed brass trough; numbers printed in ink; `⚠` glyph + words (never color alone) |
| **B3 (T1)** | Spirit Beast Roster Card | Selectable parchment card | `48×48` portrait medallion (`PlaceholderArt` if unpainted), name + `[Natal ✦]` / `[Mount]` / `[+1]` / `[⚠ Injured]` / `[⚠ Disobedient]` / `[⌛]` `State pill`s, Realm & Stage (`0..3`), Loyalty number, Feed LT/sn (or `"Waived"` if `hatched_this_season`), quick `[Active/Benched]` toggle, `[Pin ★/☆]` | Select card; toggle Active/Benched; pin; hover/`Q` quick summary | *Portrait frame and round medallion*, **NEW: State pill** | Dark-tinted `State pill`s with `16 px` bone `#E8D9B5` text (`>= 4.5:1` text, `>= 3:1` plate-to-parchment); missing portrait shows `PlaceholderArt` (magenta-and-ink stripes + `PLACEHOLDER`, tooltip `"PLACEHOLDER · No portrait yet"`) |
| **B6 (T1)** | Beast Portrait & Identity Block | Framed portrait (`112×140` / `88×110`) + header | Portrait (`PlaceholderArt` for all 21 unpainted Phase D authored beasts; §7.1–§7.5 dark `#1E2227` silhouette tile with `1 px` warm-ink shadow & NO outer glow for generic beasts if painted, else `PlaceholderArt`), Name + optional **Nickname `LineEdit`** (non-authored beasts only, 24-char UTF-8 Vietnamese IME-safe), Family (*Hán-Việt*), Element chip on `#0B0D10` dark backing, Tags | `[Edit Name]` button reveals IME-safe `LineEdit` + `[Save]`/`[Cancel]` | *Portrait frame and round medallion*, *Nested lockable tooltip* | Art Bible §7.1–§7.6: glow never leaves tile; near-white core silhouette + internal §7.5 element rim only |
| **B6 (T1)** | Stage Cultivation Bar | `Stat bar` | Realm (`Qi Refining`..`Deity Transformation`), Stage (`0..3`: *Sơ kỳ..Đại viên mãn*), `tu_vi / 100`, `+gain / season` (or `"Ready to Advance"` at Stage 3) | Hover/`Q` → growth `Breakdown` (incl. Wood, `pen_eff_here`, Vitality) | *Stat bar*, *Breakdown* | Recessed trough + printed tabular figures |
| **B6 (T1)** | Lifespan & Loyalty Block | Readout + `Stat bar` | Age `X / beast_lifespan[r]` (`Y y left`; amber `#6E4600` + `⌛` at `<= 10%`); Loyalty `0..100` bar with visible tick marks for `loyalty_min` (`30` / `60`) and floors (`50` Natal / `30` Cap `#16`) + non-Natal `0` wild-return note | Hover/`Q` → Lifespan & Loyalty/Unrest `Breakdown` | *Stat bar*, *Breakdown* | Threshold ticks labeled in text; never color-only |
| **B6 (T1)** | Blood-Soul Contract & Combat Block | Parchment sub-inset | Natal badge (`bond_years`, `natal_bond_pct = 5 × sqrt(years)`), compiled `c_comp_base` → runtime `c_comp_eff`, `cd_eff_ms`, dampened `beast_hook_scale`, innate Family on-hit Effect summary, symmetric Pack Resonance (`⟡`) indicator, Mount travel speed (`+15..+55%` or `"Disabled: Injured/Disobedient"`), Seasonal Feed Bill (`beast_feed_season` LT, or `"Upkeep waived this season (newly hatched)"` when `hatched_this_season`) | Hover/`Q` → **Breakdowns #4 (Combat), #5 (Feed), #7 (Mount)** | *Breakdown*, **NEW: State pill**, *Link styles* | §7.5 element/dtype icons mounted on `#0B0D10` dark chips (`1 px #1E2227` border) beside `#2B2118` ink text |
| **B6 (T1)** | Beast Action Strip | `HFlowContainer` of action buttons | `[Advance Realm…]`, `[Bind Natal Beast…]` or `[Peaceful Unbind / Release…]`, `[Tend (X LT)…]`, `[Release…]` (non-Natal), `[Active in Combat]` toggle, `[Pin to Outliner]` | Click/Enter; **enabled** `[Advance Realm…]` & `[Tend (X LT)…]` show pre-commit hover/`Q`/`F2`/`Y` summary tooltips (`"Spends 1 season"`, fuel/tend cost, core requirement/effect); disabled buttons stay focusable with explicit refusal reason (`DT` max realm, non-Natal equal-realm cap, existing `+1` beast cap, injured, or healthy & loyal `injured_seasons == 0 AND loyalty >= 70`) | *Decision window*, *Confirm in place*, *Look-only lock* | Wood plaque + brass rim; primary commit buttons live inside confirmation/modal in cinnabar `#84191B` + bone `#E8D9B5` |
| **B3 (T2)** | Insect Colony Roster Row | Selectable priority row | `#k` priority badge, `40×40` §7.5 silhouette tile (`#1E2227` frame, `1 px` shadow, NO outer glow; `PlaceholderArt` if missing), Species Name + Tier `0..4`, `[Sovereign ♛]` / `[Pack Res ⟡]` / `[Heirloom 🔒]` `State pill`s, `Count N`, Care Mode pill (`Breed`/`Maintain`/`Dormant`), `Deploy: N_deploy` badge, **`[↑]` `[↓]` Priority Reorder buttons** | Select row; `[↑]`/`[↓]` reorder priority; hover/`Q` quick summary | **NEW: Priority-ordered roster row**, **NEW: State pill** | Drag-free reorder (`accessibility-requirements.md:128`); `↑` disabled on `#1`, `↓` disabled on last; Pack Resonance uses distinct `⟡` (never Natal's `✦`) |
| **B6 (T2)** | Colony Header | Identity block | `48×48` §7.5 silhouette tile (`PlaceholderArt` if missing), Species Name (*Hán-Việt*), Tier `0..4` (`+1 Realm ⚠` if `t > r_owner`), Primary Element on `#0B0D10` chip, `[Sovereign ♛]` (`+15%` strike/payload, `-15%` load), `[Pack Resonance ⟡]` (`-10%` load, `+10%` payload with matching Beast), `Count N` & `Next Evolve: N / evolve_min_count[t]` (or `"Max Tier (T4)"`) | Hover/`Q` → species diet & rules tooltip | **NEW: State pill**, *Link styles* | Glow strictly inside `#1E2227` tile; `16 px` bone text on dark-tinted `State pill`s |
| **B6 (T2)** | Sub-row A: Care & Upkeep | Multi-line `HFlowContainer` (wraps 2–3 lines) | Care Mode segmented buttons (`Breed` / `Maintain` / `Dormant` + `prepaid_feed_lt` lock badge), Dormancy countdown (`"Dormant: X / 8 seasons"` + `"Protected by Beast Pen"` or `"Decay -5%/sn"`, OR named-realm `heirloom_locked` badge), `breed_target` `SpinBox` (`0` = off), `diet_credit` readout (`cur / 2×V_diet`), `Stone Substitute (3.5×)` checkbox, Next-season diet coverage badge (`Covered` / `Shortfall` / `3.5× Sub`, or `"Upkeep waived this season (newly hatched / evolved)"` when `hatched_this_season` or `evolved_this_season`), and **Rare/Aged-herb skip warning** (`"Skipped N rare/aged item(s)"`) | Mode buttons (hovering enabled `Breed`/`Maintain` while `Dormant` shows pre-commit `Wake` summary tooltip with upfront `maintain_feed` & re-hibernation lock; clicking arms `Confirm in place` `[Wake Colony]`); `SpinBox`; checkbox; hover/`Q` → **Breakdown #5** | *Confirm in place*, *Breakdown*, *Look-only lock*, **NEW: State pill** | Zero horizontal overflow at `794 px` + `+40%` expansion |
| **B6 (T2)** | Sub-row B: Budget-Coupled Deploy Control | Slider + `SpinBox` (line 1) + 5 Preset chips (line 2) + Combat summary | Horizontal `HSlider` + numeric `SpinBox` (`0..count`), Preset chips `[0]` `[Min <N_deploy_min>]` `[50%]` `[Max Fit]` `[All]`, live `load_i / remaining B_swarm Load`, share-weighted split readout (`"Swarm Share: X% → Split ×Y"`), payload suppression warning when `0 < N_deploy < N_deploy_min[t]`, Cap `#17` radio-swap prompt if another companion active, combat preview (`c_comp_base/eff`, `cd_eff_ms`, `payload_scale`, inline Effects summary) | Slider/SpinBox/chips update `deploy_count`; hover/`Q` → **Breakdowns #2 & #4** | **NEW: Budget-coupled quantity slider**, *Breakdown* | Step buttons on `SpinBox` allow exact keyboard/gamepad entry without analog precision |
| **B6 (T2)** | Sub-row C: Colony Actions | `HFlowContainer` of buttons | `[Devouring Evolution…]`, `[Cull…]` (`Inline chooser`: `SpinBox` + presets `25%`/`50%`/`Keep Min` → `Confirm in place`; **disabled when `count == 1`** with `"Cannot cull a colony below 1 insect (use Disband to remove)"`), `[Disband…]` (`Confirm in place`), `[Pin to Outliner]` | Click/Enter; **enabled** `[Devouring Evolution…]` shows pre-commit hover/`Q`/`F2`/`Y` summary tooltip (`"Spends 1 season"`, fuel, `V_evolve`, `0.20×`/`0.60×` survivor counts); disabled buttons show explicit refusal reason (`T4` max tier, realm cap, dormant, count below `evolve_min_count`, or `count == 1`) | *Decision window*, *Inline chooser*, *Confirm in place* | Disabled controls show refusal tooltip & accessible name |
| **Z7** | Multi-Item `material_selection` Picker | Modal `Decision window` | `"Spends 1 season"`, fuel bill (`craft_fuel`), `V_core`/`V_evolve` progress bar, `ItemRarity.of >= min_rarity[target]` filter badge, beast-catalyst checkmark (`advance_beast`), diacritic-folded search box (`Ctrl+F`), eligible material/herb rows with `SpinBox` qty & `herb_credit` (`max(1, floor(base_value × min(1.0, E(age))))`), running overshoot, **Breakdown #3 (F2 odds)**, success/failure preview (incl. BOTH `0.20×` & `0.60×` counts for `evolve_swarm` and `"Swarm Sovereign: Already Awakened (preserved)"` when `sovereign == true`), `[Cancel]` (initial focus) & cinnabar commit button (`[Advance Realm]` / `[Devouring Evolution]`) | Toggle/increment items; search (`Ctrl+F`); commit/cancel | **NEW: Multi-item value picker**, *Decision window*, *Breakdown* | Centred over full dimmed viewport; initial focus on `[Cancel]`; zero timeout; commit button cinnabar `#84191B` with bone `#E8D9B5` (`7.0:1`) |
| **B4 / B5** | Reply Strip & Action Bar | Strip + Link buttons | Up to 3 wrapped result lines + `[×]`; links `Character ›`, `Inventory ›`, `Abode ›`, `Codex: Beasts ›` | Dismiss; navigate | *Reply strip*, *Sticky header and pinned action bar* | Polite AccessKit live region on `B4` |

#### 7 Mandatory Pillar-2 `Breakdown` Tooltips (all via `TooltipLayer`, with underlined cinnabar Wiki/Codex links)
1. **Capacity Breakdown**: `beast_slots_total` (`base 1 + floor(eff(than_hon)/40) + beast_slots + Cap #16` + `Spirit Garden` cap) & `colony_slots_total` (`1 + floor(L/3) + has_active_pen + Cap #16`).
2. **Swarm Control Budget (`B_swarm`) & Load Breakdown**: `than_thuc` (`eff(than_hon) × M_ts × stage_mult × than_thuc_pct`), `L` mastery (`+12%/lv`), `swarm_control_pct` (+50% Cap `#16`), per-colony `unit_load[t]`, `+1` realm `×3.0`, Sovereign `×0.85`, and symmetric realm-gated Pack Resonance (`⟡`) `×0.90`.
3. **F2 Odds Breakdown**: Tame (`try_tame`), Beast Advancement (`advance_beast`), or Devouring Evolution (`evolve_swarm`) showing base odds, `L`, `eff(than_hon)` / `Elem_match`, `insight_pp`, `has_craft_beasts` (`+5 pp`), `-15 pp` cross-realm penalty, `taming_chance` failure-divider, and `pen_eff_here` (`+4/lv`).
4. **F3 / F5 Combat Contribution Breakdown**: separates compile-time `c_comp_base` (including Cap `#17` `×2` share, **`cap17_natal_bonus = +20%`** when the sole companion is ALSO the owner's Natal Spirit Beast while holding the realm ceiling strictly at `+1`, and explicit note that a sole swarm under Cap `#17` doubles `c_swarm_base` ONLY while **`payload_scale` stays `1×`**), share-weighted `colony_split_mult_i` / `payload_split_mult_i` (`"Swarm Share: X% → Split ×Y"`), and dampened `beast_hook_scale` (`sqrt(U[r_b]/U[r_owner])` on `+1` beasts) from single-sourced runtime multiplicative `companion_power_pct` and `companion_speed_pct`, plus `cd_eff_ms`, `payload_scale`, and innate Effects.
5. **F4 / F5 Seasonal Feed & Diet Breakdown**: **total seasonal companion stone upkeep (`Σ feed` across all owned beasts and active colonies)**, **Step 13b payment order (`1. Natal Spirit Beast → 2. remaining Spirit Beasts in acquisition order → 3. Spirit Insect Colonies in player priority order`)**, base stones, `+1` realm `×2.0`, asymptotic `feed_cut` (Wood, `pen_eff_here`, `craft:beasts`, `< 45%` ceiling), `prepaid_feed_lt` offset, `V_diet_season`, `diet_credit` carry-over (max `2× V_diet`), `min(1.0, E(age))` herb credit, rare/aged-herb guard skips, `3.5×` `stone_substitute`, and same-turn `hatched_this_season` / `evolved_this_season` upkeep waivers.
6. **Companion Vitality / Endurance (`companion_health_pct`) Breakdown**: total modifier, `V_mit = 1 / max(0.25, 1 + pct/100)`, F6 post-fight injury/attrition rates by outcome (`narrow_win`, `draw_time`, `flee`, `loss`), unfed loyalty loss mitigation, and beast growth (`+0.5%/pt`) / insect breeding (`+0.4%/pt`) bonuses.
7. **Mount Travel Bonus Breakdown**: active best loyal uninjured `"mount"` beast (`+15/+25/+35/+45/+55%` by realm, non-stacking), plus fallback eligible mount if the primary is injured or disobedient.

### 5.6 Primary Focus Element on Open
- **Default open (`B` or `[Companions]`)**: Active tab button in `B2` (or first companion card in `B3` if reopening same tab via deep-link).
- **Deep-link open (Alert, Outliner, Authored Beast link, Season Summary)**: Heading/first control of `B6` Pinned Selected Detail Pane for the targeted companion.
- **Empty state**: Primary quick-link button (`[Open Inventory ›]`) inside the empty-state parchment inset.

---

## 6. States & Variants

| State / Variant | Trigger | What Changes Visually | What Changes Behaviorally | Duration / Notes |
|---|---|---|---|---|
| **Populated (Normal)** | Player owns `>= 1` Spirit Beast or `>= 1` Insect Colony | Renders Wireframes A & B with live data | All eligible 0-season and 1-season actions enabled | Persistent |
| **Empty — No Spirit Beasts (Tab 1)** | `owned_beasts.is_empty()` | `B3`/`B6` shows centered parchment inset: *"You have no Spirit Beasts yet. Tame a defeated wild beast, hatch a Spirit Beast Egg (Trứng Linh Thú) from your Inventory, or acquire a starter egg at a Sect Beast Hall (Ngự Thú Đường)."* + `[Open Inventory ›]` & `[Codex: Beasts ›]`; `B2` still shows `0 / beast_slots_total` | Only navigation links and header tooltips active | Persistent |
| **Empty — No Spirit Insects (Tab 2)** | `insect_colonies.is_empty()` | `B2b` still shows `0 / B_swarm Load` (so Divine Sense capacity is visible before hatching); body shows parchment inset: *"You tend no Spirit Insect colonies yet. Hatch an Insect Brood (Trùng Noãn) from your Inventory or a Sect Beast Hall."* + `[Open Inventory ›]` & `[Codex: Beasts ›]` | Only navigation links and header/budget tooltips active | Persistent |
| **Loading / Busy (`BackgroundCall` Running)** | Any 1-season action, End turn, Save, or off-thread `GameSession` job is active (`ADR-0006`) | Window keeps last snapshot rendered; subtle header badge `"The world turns…"` appears after **`300 ms`** (`resolve_notice_delay`); all mutating controls show disabled state | **Zero** `GameSession`/`GameQuery` reads while busy; `TooltipLayer.busy = true`; clicks/inputs on mutating controls ignored until `BackgroundCall.finish()` returns and view refreshes | Auto-clears on job completion |
| **Error — Action Refused** | `GameSession` returns `{ok: false, reason}` (e.g., `insufficient_stones`, `slots_full`, `realm_too_high`, `duplicate_species`, `cross_realm_beast_cap_reached`, `beast_injured`, `beast_healthy_and_loyal`, `loyalty_too_low`, `natal_slot_occupied`, `colony_dormant`, `prepaid_rehibernate_locked`, `heirloom_locked`, `invalid_cull_count`, `focus_low`, `event_waiting`) | `B4 Reply strip` shows localized error (up to 3 wrapped lines); `Refusal note` appears beside the clicked control | View re-reads cleanly from `GameQuery.beasts`; no partial state mutated | `Refusal note`: **`2000 ms`** (`refusal_seconds`), reappears on hover/focus/`Q`; `B4`: until dismissed or next action |
| **Starvation / Unfed & Cross-Realm Unrest (Tab 1)** | Beast `loyalty < 30` (or `< 60` for `+1` realm), OR player purse `< beast_feed_season` (while `hatched_this_season == false`) | Cinnabar `State pill` `⚠ Disobedient` (`"Refuses combat & mount"`) + upkeep alert on card & detail; Loyalty bar shows `30`/`60` threshold ticks and Natal (`50`) / Cap `#16` (`30`) floor; prints expected unfed drop (`-8 × V_mit`, plus `-5` Cross-Realm Unrest if `+1`). **Non-Natal `loyalty == 0` Warning**: whenever a non-Natal beast has floor `0` (no Cap `#16`), displays explicit warning `"At Loyalty 0, a non-Natal Spirit Beast breaks bond and permanently returns to the wilds"` (escalated to cinnabar alert if projected unfed drop reaches `0`) | Active toggle shows warning (`"Compiled as 0 until loyalty ≥ 30/60"`); Mount speed drops to next eligible mount | Until fed or tended (`tend_beast`) |
| **Lifespan / Mortality Warning (`beast_lifespan`)** | Beast remaining lifespan `<= 10%` of `beast_lifespan[r]` (`[150, 260, 650, 1400, 3000]`) | Age text switches to parchment amber `#6E4600` + hourglass icon `⌛` + `"Near end of lifespan"` `State pill`; if Natal, adds Lethal Severance reminder (`+15` Heart Demon, `-10%` bar `tu_vi`) | Informational warning; prompts player to advance beast realm or peacefully unbind | Until realm advanced or beast dies |
| **Injured Spirit Beast** | `injured_seasons > 0` (post-fight F6 or failed `advance_beast`) | Cinnabar `State pill` `⚠ Injured (N season(s))`; Combat block shows `−30%` strike & `beast_hook_scale`; Mount shows `"Disabled while injured"`; when **`injured_this_season == true`**, appends `"Recovery starts next season"` | `[Advance Realm]` disabled (`"Treat the beast's injury before attempting advancement"`); `[Tend (X LT)]` enabled | Clears on `tend_beast` or fed seasons reaching `0` |
| **Same-Turn Step 13b Protection (`hatched_this_season` / `evolved_this_season` / `injured_this_season`)** | Beast or Colony hatched this season (`hatched_this_season == true`), Colony attempted Devouring Evolution this season (`evolved_this_season == true`), or Beast was injured this season (`injured_this_season == true`) | For `hatched_this_season` / `evolved_this_season`: upkeep line shows a dark-jade `State pill` **`"Upkeep waived this season (newly hatched / evolved)"`** instead of an Unfed or Shortfall/Hunger Shock/Swarm Backlash warning. For `injured_this_season`: Injured readout appends **`"Recovery starts next season"`** | Mirrors Step 13b skipping billing/aging on hatched/evolved companions and skipping injury decrement on same-turn injuries | Clears automatically after Step 13b |
| **Dead Beast / Stale History Entry** | Beast died of old age / lethal event (`alive = false`) and player navigates back to its history entry | Body shows parchment notice: *"This Spirit Beast has passed away — its memory remains in the Codex."* + `[Codex: Beasts ›]` | History `<` `>` arrows remain active; no mutating actions | Persistent for stale history step |
| **Swarm Overload (`Σ load_i > B_swarm`)** | Configured `Σ load_i > B_swarm` (e.g., Divine Sense dropped or `N_deploy` raised) | `B2b` bar fills cinnabar with `⚠ OVERLOAD` banner showing exact excess load, reverse-priority `N_deploy → N_eff` preview, and `"Zeroed (below Min N_deploy_min)"` tag on any trimmed secondary (`k > 0`) colony (while noting primary `k == 0` keeps direct strikes) | Saved `deploy_count` is never overwritten automatically; `[Max Fit]` preset computes exact safe count for the selected colony | Until `Σ load_i <= B_swarm` |
| **Colony Unpaid Risk & Rare/Aged-Herb Skip Warning** | `mode == "breed"|"maintain"` with insufficient stones/materials (while `hatched_this_season == false AND evolved_this_season == false`), OR inventory holds skipped rare/aged items | Sub-row A shows cinnabar `State pill` `⚠ Shortfall — Hunger Shock (−10% count, forced Dormant)` (or `Swarm Backlash (−15% count, +5 Heart Demon, forced Dormant)` if `+1` realm), OR `3.5× Substitute (X LT)`; displays `"⚠ Skipped N rare/aged item(s) (held_value > max(60, 3×V_diet) or herb > 2×credit)"` when guard skips items. *(Suppressed in favor of `"Upkeep waived this season (newly hatched / evolved)"` whenever `hatched_this_season` or `evolved_this_season` is true.)* | Clicking `Stone Substitute (3.5×)` or switching to `Maintain`/`Dormant` updates coverage immediately | Updates on every state change |
| **Dormant / `prepaid_feed_lt` Lock / `heirloom_locked`** | `mode == "dormant"`, OR recently woken (`prepaid_feed_lt > 0`), OR inherited colony `tier > owner.realm + 1` | Dormant shows `"Dormant: X / 8 seasons"` + `"Protected by Beast Pen"` (`has_active_pen`) or `"Decay −5%/season after 8 seasons"`; `prepaid_feed_lt > 0` shows `🔒` on `Dormant` mode button; `heirloom_locked` shows `"🔒 Heirloom Dormant — requires <Realm Name> or higher; exempt from decay (counter paused)"` | Dormant disables Deploy (`0` compiled) & `[Devouring Evolution]`; waking arms `Confirm in place` (`[Wake Colony]`, burning `maintain_feed`); `prepaid_feed_lt > 0` blocks returning to `Dormant` until Step 13b; `heirloom_locked` locks Wake, Deploy, and Evolution | Until woken / Step 13b / realm reached |
| **Beast Pen Fading (`pen.state == "fading"`)** | Cave Abode `beast_pen` upkeep lapsed and entered `"fading"` before going dormant | `B2` Summary Strip shows cinnabar `State pill` `⚠ Beast Pen: Fading` with warning tooltip `"Renew Beast Pen upkeep in Abode before losing +1 colony slot & dormancy protection"` + direct `[Abode ›]` link | `has_active_pen` remains active only until fading expires; prompts player to renew before losing slot/protection | Until renewed in Abode or turns dormant |
| **Slot Cap Reached / Over-Cap** | `used >= total` (e.g., `Spirit Garden` active, `has_active_pen` lost, or `than_hon` dropped) | Header slot tile shows `⚠ Full` (or `⚠ Over Cap (N/M)`) with icon + words | Existing companions stay owned and usable; hatching/taming new companions refused with explicit tooltip | Until slot freed or capacity raised |
| **Cap `#17` (*Beast Soul Union*) Active** | Owner unlocked Đạo Đồ Capability `#17` | Persistent `B2` banner `"Beast Soul Union: 1 combat companion max · ×2 share (+20% cap17_natal_bonus when Natal; sole swarm doubles c_swarm_base only, payload_scale 1×) · −1 art slot"` | Toggling a Benched beast Active or raising a Colony's `deploy_count > 0` performs a **1-click radio swap** (benching the previous companion) and emits a **`Toast` (`3000 ms`)**: `"Auto-benched <name> under Beast Soul Union"` | Persistent while `#17` active |
| **Continue-Mode `"succession"` / Ended Life (Read-Only)** | `playthrough_status == "succession"` (if inspected via read-only chronicle) or `"ended"` | Header banner `"Companions held for succession (read only)"` or `"Life ended — read only"`; former Natal beast shows `is_natal = false` | Every mutating control disabled (`🔒`); reading, tooltips, and Codex links remain live | Until succession resolves |
| **Look-Only Lock & Low Focus (`< 0.50`)** | Blocking modal event waiting (`hud.md` Rule 2) OR `focus_yield_share < 0.50` | Blocking event: ALL 0-season & 1-season actions show `🔒` + `"Locked while an event waits (look only)"`. Low focus: 1-season actions disabled with `"Requires ≥ 50% season focus remaining"` (0-season actions stay live) | Reading, tab switching, scrolling, Outliner pinning, and `TooltipLayer` remain live | Clears when event answered / next season |
| **Missing Art (`PlaceholderArt`)** | Any of the 21 Phase D authored beasts lacks a painted portrait, OR a generic beast / insect species lacks an illustration texture | Renders `PlaceholderArt` (magenta-and-ink diagonal stripes + `"PLACEHOLDER"` label) inside the portrait frame or tile; tooltip reads `"PLACEHOLDER · No portrait/illustration yet"` — **never** a finished-looking stand-in | Zero layout shift; identical frame height/width | Until art asset ships |
| **Compact Variant (`<= 1500 px` width)** | Layout width `<= compact_width` (`1280×720` = `794 px` panel) | 2×2 header tiles; deterministic **single-column vertical fold inside `GameWindow.body`** (`B3` Roster stacked above `B6` Detail; `side` hidden); Sub-row A multi-line `HFlowContainer`; `88×110` portrait; `+40%` expansion headroom | Identical behavior; `ScrollContainer.SCROLL_MODE_SHOW_NEVER` guarantees zero horizontal scrolling | Dynamic on viewport/UiScale resize |

#### Timed & Auto-Dismiss Elements Summary

| Element | Duration | Adjustable? | Reduced Motion Behavior | Notes |
|---|---|---|---|---|
| Tooltip hover open (`tooltip_delay`) | `300 ms` | Yes (`0–2000 ms`) | Delay kept; fade `60 ms → 0 ms` | Bypassed instantly via `Q`/`F2` or Gamepad `Y` |
| Tooltip auto-lock (`tooltip_lock_delay`) | `1000 ms` | Yes (`500–3000 ms`) | Top progress bar steps cleanly | Also locks on middle-click or click |
| Tooltip close grace (`tooltip_close_grace`) | `300 ms` | Yes (`300–2000 ms`) | Unchanged | Forgiving mouse corridor active |
| `Refusal note` | `2000 ms` (`refusal_seconds`) | No | Instant show/hide | Reappears on hover, focus, or `Q`/`F2`; mirrored in `B4` |
| `Toast` (e.g., Cap `#17` auto-bench, Outliner full) | `3000 ms` (`toast_seconds`) | Yes (`2000–6000 ms`) | Instant show/hide | Max 3 stacked; also logged in Season Summary |
| Busy label (`resolve_notice_delay`) | `300 ms` delay before showing `"The world turns…"` | No | Static text (no spinner) | Clears immediately when `BackgroundCall` finishes |
| `Confirm in place`, `Inline chooser`, `Decision window` | **No timeout (infinite)** | N/A | Instant reveal | Zero timed decisions (`accessibility-requirements.md`) |

---

## 7. Interaction Map

**Input Methods Covered**: **PC Desktop — Keyboard + Mouse (Primary); Gamepad Partial; Touch None** (`project.yaml` / `design/ux/hud.md` Platform Adaptation). All default keybindings are rebindable via Settings.

### 7.1 Navigation Inputs

| Input | Platform | Action | Visual Response | Audio Cue | Notes |
|---|---|---|---|---|---|
| `B` | Keyboard | Toggle `BeastsWindow` open/closed | `120 ms` fade + `2 px` settle (`90 ms` close) | Soft panel open/close (deferred `#38`) | Suppressed when `InputGuards.is_text_input_active()` or `letter_hotkeys: false` |
| `Tab` / `Shift+Tab` | Keyboard | Next / previous focusable control inside window | Double focus ring (bone outside, ink inside, `>= 3:1`) | Subtle tick | Follows strict reading order (§7.3) |
| `F6` / `Shift+F6` | Keyboard | Jump to next / previous HUD zone (or trapped inside `Decision window` modal) | Moves focus ring across HUD zones | None | Standard HUD zone jump (`hud.md:848`) |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` | Keyboard | Switch between Tab 1 (*Spirit Beasts*) and Tab 2 (*Spirit Insects*), wrapping | Active tab rim lights; body swaps immediately (`0 ms`); drops open inline chooser/confirm | Tab click | Does not fire while modal `Decision window` is open |
| `Up` / `Down` / `PgUp` / `PgDn` / Mouse Wheel / Right Stick | Keyboard / Mouse / Gamepad | Move roster selection or scroll `B3` / `B6` vertically | Scroll bar moves | None | Independent vertical scroll for `B3` (`side`) and `B6` (`body`) above `1500 px`; unified `body` scroll when folded compact (`<= 1500 px`) |
| `Home` / `End` | Keyboard | Jump to first / last `B6` section heading in `GameWindow.body` | Focus ring jumps to heading via native `GameWindow.jump_to()` | None | *Section jumps* pattern (works identically in wide mode and compact folded mode) |
| `Ctrl+F` | Keyboard | Focus the diacritic-folded Material Picker search `LineEdit` (when Z7 picker modal is open) | Search box receives focus; single-letter hotkeys suppressed while focused | None | Matches *Searchable list* (`interaction-patterns.md:482`) |
| `Alt+←` / `Alt+→` / Mouse 4 / 5 | Keyboard / Mouse | Step Back / Forward through `WindowHost` history | Panel swaps to history entry | Soft page turn | Preserves tab, selection, and scroll |
| `Q` or `F2` / Hover / Gamepad `Y` | Keyboard / Mouse / Gamepad | Open locked tooltip (`tooltip_open`) for focused/hovered control or Breakdown | `TooltipLayer` card fades in (`60 ms`) with lock bar & breadcrumb | None | `Q` suppressed in text input; **`F2` always works** |
| `Esc` / Gamepad `B` | Keyboard / Gamepad | Layered unwind via `EscRouter` (§3) | Cancels IME/input → closes top tooltip → cancels modal → disarms confirm/chooser → closes window | Soft cancel | Consumes exactly one step per press |
| `D-Pad` / Left Stick | Gamepad (Partial) | Spatial focus movement within `BeastsWindow` and modals | Double focus ring | Subtle tick | Every control reachable; no virtual cursor needed |
| `LT` / `RT` | Gamepad (Partial) | Jump previous / next `B6` section heading in `GameWindow.body` via native `GameWindow.jump_to()` | Focus ring jumps to section heading | None | Mirrors `character-sheet.md` (shoulders stay on HUD window buttons) |
| `Right-Click` | Mouse | No-op inside `BeastsWindow` (does NOT silently toggle/release/disband); closes unlocked tooltip if outside | None | None | Explicitly defined to prevent accidental clicks; sets `context_menu_enabled = false` on all `LineEdit` and `SpinBox` controls inside `BeastsWindow` and its modals |

### 7.2 Action Inputs

| Control / Context | Mouse | Keyboard | Gamepad (Partial) | Immediate Feedback & Outcome |
|---|---|---|---|---|
| **Roster Card / Colony Row** | Left-click | `Enter` / `Space` | `A` | Selects companion; populates `B6` Detail Pane immediately (`0 ms`) |
| **Active / Benched Toggle (Tab 1)** | Left-click | `Enter` / `Space` | `A` | 0-season `toggle_beast_active`; updates `State pill`; under Cap `#17`, radio-swaps and fires `Toast` (`3000 ms`) `"Auto-benched <name> under Beast Soul Union"` |
| **Edit Custom Nickname (Tab 1, non-authored only)** | Click `[Edit Name]`, type, click `[Save]` | `Enter` to open `LineEdit`, type, `Enter` to save, `Esc` to cancel | `A` opens focus (keyboard input) | Normalizes via `TextNorm.to_nfc()`, trims to `<= 24` UTF-8 chars; **submitting an empty or whitespace-only string clears `nickname = ""` and resets display to the species default name**; `context_menu_enabled = false`; `InputGuards.is_text_input_active()` disables single-letter hotkeys while active |
| **Priority Reorder `[↑]` / `[↓]` (Tab 2)** | Left-click | `Enter` / `Space` | `A` | 0-season `reorder_colony(id, -1|+1)`; shifts row immediately, recalculates Overload trim preview, keeps focus on moved row's button |
| **Care Mode (`Breed` / `Maintain` / `Dormant`) (Tab 2)** | Left-click | `Enter` / `Space` | `A` | Switching `Breed ↔ Maintain` or `→ Dormant` runs immediately (`0` seasons). While `Dormant`, hovering/focusing (`Q`/`F2`/`Y`) enabled `Breed`/`Maintain` shows a pre-commit `Wake` summary tooltip (`maintain_feed` cost + re-hibernation lock); clicking **`Dormant → Breed|Maintain`** arms `Confirm in place` (`"Wake colony? Burns <maintain_feed> linh thạch now (craft_fuel). Re-hibernation locked until next season. [Wake Colony] [Cancel]"`) |
| **`breed_target` `SpinBox` (Tab 2)** | Click arrows or type | `Up`/`Down` step (`±10`; `Shift` `±50`), type digits, `Enter` | `A` enters edit, `D-Pad` steps, `B` exits edit | 0-season `set_colony_breed_target`; `0` disables auto-stop; `context_menu_enabled = false` |
| **`Stone Substitute (3.5×)` Checkbox (Tab 2)** | Left-click | `Space` / `Enter` | `A` | 0-season `set_colony_stone_substitute`; recalculates next-season coverage & stone bill immediately |
| **Deploy `HSlider` + `SpinBox` + Preset Chips (Tab 2)** | Drag slider, click arrows, type, or click preset (`0`/`Min`/`50%`/`Max Fit`/`All`) | `Left`/`Right` step slider/SpinBox; `Enter` on preset chip | `A` enters edit on slider/`SpinBox`, `D-Pad Left/Right` steps, `B` exits edit; `A` on preset chip | 0-season `set_colony_deploy`; updates `B2b` load bar, Overload trim preview, `"Swarm Share: X% → Split ×Y"`, and `N_deploy_min` warning; under Cap `#17`, raising from `0` radio-swaps & toasts |
| **`[Tend (X LT)…]` (Tab 1)** | Left-click | `Enter` / `Space` | `A` | **Enable gate: `injured_seasons > 0 OR loyalty < 70`** (disabled with tooltip `"Beast is already healthy and loyal"` when `injured_seasons == 0 AND loyalty >= 70`). When enabled, hover/`Q`/`F2`/`Y` shows pre-commit summary (`"Spends 1 season"`, `tend_cost`, `"Clears Injury & restores +15 Loyalty"`). Clicking arms `Confirm in place` (`"Tend <name>? Spends 1 season and <tend_cost> linh thạch (craft_fuel). Clears Injury and restores +15 Loyalty. [Tend Beast] [Cancel]"`, focus on `[Cancel]`) |
| **`[Bind Natal Beast…]` (Tab 1)** | Left-click | `Enter` / `Space` | `A` | Opens Z7 `Decision window` printing `"Spends 1 season"`, lifelong 1-slot commitment, `+1` realm unlock, `5 × sqrt(years)` curve, and Severance terms; initial focus `[Cancel]`, cinnabar `[Bind Natal Beast]` |
| **`[Peaceful Unbind / Release…]` (Tab 1, Natal)** | Left-click | `Enter` / `Space` | `A` | Opens Z7 `Decision window` presenting BOTH options side-by-side: (1) **`[Peaceful Unbind]`** (`"Spends 1 season · +5 Heart Demon · 0 tu_vi loss · Keeps beast owned; +1 cap still applies"`, greyed if `focus_yield_share < 0.50`) vs. (2) **`[Sever & Release]`** (`"0 seasons · +15 Heart Demon · −10% current bar tu_vi · Beast returns to wilds"`), initial focus `[Cancel]` |
| **`[Release…]` (Tab 1, non-Natal)** | Left-click | `Enter` / `Space` | `A` | Arms `Confirm in place` (`"Release <name> to the wilds? Irreversible. 0 Heart Demon, 0 refund. [Release Beast] [Cancel]"`, focus on `[Cancel]`) |
| **`[Advance Realm…]` (Tab 1) & `[Devouring Evolution…]` (Tab 2)** | Left-click | `Enter` / `Space` (`Ctrl+F` focuses modal search) | `A` activates; in modal, `A` enters edit on item `Qty` `SpinBox`, `D-Pad` steps, `B` exits edit | **Disabled reasons**: max realm/tier (`DT`: `"Already at maximum realm (Deity Transformation)"` / `T4`: `"Already at maximum tier (Tier 4)"`), non-Natal equal-realm (`"Bind as Natal Beast (or unlock Beast Soul Union) or advance your own realm to exceed your current realm"`), existing living `+1` beast cap, colony realm cap (`"Advance your own realm before evolving this colony further"`), stage `< 3`, injured, dormant, or count `< evolve_min_count`. **Enabled pre-commit hover/`Q`/`F2`/`Y`**: prints `"Spends 1 season"`, fuel cost, `V_core`/`V_evolve`, and outcome summary. Clicking emits `material_picker_requested(target_kind, target_id)` → `MapScreen` opens Z7 `Decision window` Multi-Item Picker (Wireframe C); initial focus `[Cancel]`, cinnabar `[Advance Realm]` / `[Devouring Evolution]` |
| **`[Cull…]` (Tab 2)** | Left-click | `Enter` / `Space` | `A` opens chooser; `A` enters edit on `keep_count` `SpinBox`, `D-Pad` steps, `B` exits edit | **Disabled when `count == 1`** (`"Cannot cull a colony below 1 insect (use Disband to remove)"`). Otherwise expands `Inline chooser` with `keep_count` `SpinBox` (`1..count-1`, `context_menu_enabled = false`) + presets (`25%` / `50%` / `Keep Min`) → `[Next]` arms `Confirm in place` (`"Cull <name> from <N> to <keep_count>? 0 stones & 0 materials refunded. [Cull Colony] [Cancel]"`) |
| **`[Disband…]` (Tab 2)** | Left-click | `Enter` / `Space` | `A` | Arms `Confirm in place` (`"Disband <name> (<N> insects)? Irreversible. 0 stones & 0 materials refunded. [Disband Colony] [Cancel]"`, focus on `[Cancel]`) |
| **`[Pin to Outliner]` (Tab 1 & Tab 2)** | Left-click | `Enter` / `Space` | `A` | Toggles Outliner pin (UI store `OutlinerPins`, `ADR-0007`); if already at `12` pins, leaves pins unchanged and fires `Toast` (`3000 ms`) `"Outliner full (12 pins max)"` |

### 7.3 Exact Focus Order & State-Specific Restrictions

- **Tab 1 Focus Order**: `B1` (`<`, `>`, `[×]`) → `B2` (Pen link, 4 summary `Icon tile`s, Tab 1 button, Tab 2 button) → `B3` (each Beast Card: Select → Active Toggle → Pin, top to bottom) → `B6` (Nickname Edit → Stage Bar → Age/Lifespan → Loyalty Bar → Natal/Combat/Upkeep Breakdown stops → `[Advance Realm]` → `[Bind Natal]`/`[Peaceful Unbind/Release]` → `[Tend]` → `[Release]` → `[Active Toggle]` → `[Pin]`) → `B4` (Dismiss `[×]`, when visible) → `B5` (`Character ›`, `Inventory ›`, `Abode ›`, `Codex: Beasts ›`).
- **Tab 2 Focus Order**: `B1` → `B2` (Pen link, 4 tiles, Tabs) → `B2b` (Swarm Control Budget bar Breakdown stop) → `B3` (each Colony Row: Select → `[↑]` → `[↓]`, top to bottom) → `B6` (Colony Header → Sub-row A: `Breed` / `Maintain` / `Dormant` → `breed_target` `SpinBox` → `Stone Substitute` checkbox → Diet Coverage Breakdown stop → Sub-row B: Deploy `HSlider` → Deploy `SpinBox` → Presets `0` / `Min` / `50%` / `Max Fit` / `All` → Combat Breakdown stop → Sub-row C: `[Devouring Evolution]` → `[Cull]` → `[Disband]` → `[Pin]`) → `B4` → `B5`.
- **Modal `Decision window` Focus Trap**: Focus moves immediately to **`[Cancel]`** on open; `Tab`/`Shift+Tab` wraps strictly inside the modal (Requirements/Search → Eligible Material Rows → Odds Breakdown stop → `[Cancel]` → Commit button); `F6` is trapped inside the modal; closing returns focus to the exact button that opened it.

| State | Input Restriction | Reason |
|---|---|---|
| **Blocking Event Waiting (`Look-only lock`)** | All 0-season & 1-season mutating controls disabled (`🔒`) | Prevents modifying build/companions after seeing a pending event (`hud.md` Rule 2) |
| **`focus_yield_share < 0.50`** | 1-season actions (`Advance`, `Bind Natal`, `Peaceful Unbind`, `Tend`, `Evolve`) disabled | Time & Turn Rule 9 Group 3 requires `>= 50%` season focus |
| **`BackgroundCall` Job Running** | All mutating controls disabled; `TooltipLayer.busy = true` | `ADR-0006` single-job thread safety & zero mid-job reads |
| **Text / IME Input Active** | Single-letter hotkeys (`B`, `Q`, `V`, `+`, `-`) suppressed | `ADR-0010` Vietnamese IME composition protection (`F2` remains active) |
| **`prepaid_feed_lt > 0`** | `Dormant` care mode button disabled (`🔒`) | Prevents 0-stone wake/re-hibernate exploit before Step 13b |
| **`heirloom_locked == true`** | Wake, Care Mode switches, Deploy, and Evolution disabled (`🔒`) | Heir realm too low (`tier > owner.realm_index + 1`); exempt from decay until unlocked |
| **Succession / Ended Life** | All mutating controls disabled (`🔒`) | Companions held intact for Succession or frozen as read-only chronicle |

---

## 8. Data Requirements

**Architectural Rule (`ADR-0006`, `ADR-0013`)**: `BeastsWindow` **NEVER owns game state**, **NEVER holds a `GameSession` reference**, never writes directly to `WorldDB` or `Character`, and never references `WorldDB`, `session.db`, or non-allowlisted `GameSession` internals. All reads arrive exclusively via two `MapScreen`-mediated pure-peek snapshot calls (stateless `static func`s returning deep copies via `duplicate(true)`, with ephemeral memoization strictly inside non-serialized `GameSession._read_cache` keyed by `state_revision` and pre-computed structured `Breakdown.to_dict()` payloads so hover frames perform `0` `StatSheet`/`Breakdown` rebuilds): (1) **`GameQuery.beasts(session)`** on window open, refresh, and history step, and (2) **`MapScreen`-mediated `GameQuery.companion_materials(session, target_kind, target_id)`** strictly when `not TurnController.resolving` upon receiving `BeastsWindow.material_picker_requested(target_kind, target_id)` to open the Z7 material picker modal.

| Data Element | Source System | Owner (NEVER UI) | Read Method | Update Trigger | Format | Null / Fallback Handling |
|---|---|---|---|---|---|---|
| **Beast Slots & Colony Slots** (`used`, `total`, `Spirit Garden`, `has_active_pen`, Cap `#16`) | Beast Taming (`#19`), Character Stats (`#7`), Cave Abode (`#47`), Đạo Đồ (`#10`) | `BeastKeeper` / `StatSheet` / `CaveAbode` | `GameQuery.beasts(s).capacity` + `breakdowns.capacity` | Window open; after any `BackgroundCall` action or End turn; on history step | `{beast_used: int, beast_total: int, colony_used: int, colony_total: int, over_beast_cap: bool, over_colony_cap: bool, has_spirit_garden: bool, has_cap16: bool, has_cap17: bool}` | Defaults to `0 / 1`; `"—"` if player absent |
| **Swarm Control Budget (`B_swarm`), Loads, & Overload Trim Preview** | Beast Taming (`#19`), Character Stats (`#7`), Combat (`#21`) | `BeastKeeper` / `CharacterRules` / `FighterCompiler` | `GameQuery.beasts(s).swarm_budget` + `breakdowns.swarm_budget` | Window open; after deploy/mode/priority/cap action or End turn | `{budget: int, total_load: int, overloaded: bool, trims: [{colony_id, n_deploy, n_eff, zeroed_stump: bool}]}` | `0 / 1 Load` if `than_thuc` floor; empty `trims: []` |
| **Beast Taming Mastery (`ngu_thu`) & Vitality (`companion_health_pct`)** | Character Stats (`#7`), Modifiers (`#40`) | `Character` / `StatSheet` | `GameQuery.beasts(s).mastery`, `.vitality` + `breakdowns.vitality` | Window open; after action or End turn | `{level: int, xp: float, xp_req: float}`, `{pct: float, v_mit: float}` | `Lv 0 (0 / 100)`, `+0% (1.00×)` |
| **Beast Pen Status (`pen_eff_here`, `has_active_pen`)** | Cave Abode (`#47`) | `CaveAbode` | `GameQuery.beasts(s).pen` | Window open; after move, abode change, or End turn | `{state: "home"|"away_active"|"fading"|"dormant"|"none", level: int, pen_eff_here: int, has_active_pen: bool}` *(when `"fading"`, displays warning before losing `+1` colony slot & dormancy protection)* | `"None (build in Cave Abode)"` |
| **Mount Travel Bonus (Active + Fallback)** | Beast Taming (`#19`), Travel & Map (`#25`) | `BeastKeeper` / `StatSheet` | `GameQuery.beasts(s).mount` + `breakdowns.mount` | Window open; after injury/loyalty/tame/release or End turn | `{active_name: String, bonus_pct: int, fallback_name: String, fallback_pct: int}` | `"None (+0%)"` when no eligible loyal uninjured mount |
| **Spirit Beasts Roster & Detail** (`id`, `key`, `is_authored`, `name`, `nickname`, `family_id`, `species`, `element`, `tags`, `realm_index`, `stage`, `tu_vi`, `tu_vi_gain`, `age`, `beast_lifespan`, `lifespan_warn`, `loyalty`, `loyalty_min`, `loyalty_floor`, `is_natal`, `bond_years`, `natal_bond_pct`, `injured_seasons`, `injured_this_season`, `hatched_this_season`, `active_in_combat`, `is_cross_realm`, `cross_realm_active_capped`, `pack_resonance_with`, `feed_bill`, `tend_cost`, `advance_ready`, `advance_blocked_reason`, `advance_insight_pp`, `combat_preview`, `innate_hook`, `portrait_path`) | Beast Taming (`#19`), World DB (`#3`), Combat (`#21`), Economy (`#43`) | `WorldDB` (`"people"`, `is_beast: true`) / `BeastKeeper` / `FighterCompiler` | `GameQuery.beasts(s).beasts[]` + per-beast `breakdowns` (`combat`, `feed`, `growth`, `lifespan`) | Window open; after action or End turn; on history step | Array of deep-copied Dictionaries | Empty array → Tab 1 Empty state; missing `portrait_path` or file → `PlaceholderArt`; missing `combat_preview` → `"—"` |
| **Spirit Insect Colonies Roster & Detail** (`id`, `species_id`, `name`, `element`, `tier`, `count`, `mode`, `deploy_count`, `n_eff`, `load`, `n_ref`, `n_deploy_min`, `colony_split_mult`, `payload_split_mult`, `payload_scale`, `combat_preview`, `effects_summary`, `breed_target`, `diet_credit`, `diet_credit_cap`, `stone_substitute`, `sovereign`, `pack_resonance_with`, `evolve_insight_pp`, `dormant_seasons`, `prepaid_feed_lt`, `hatched_this_season`, `evolved_this_season`, `heirloom_locked`, `heirloom_req_realm`, `feed_bill`, `maintain_feed`, `v_diet_season`, `coverage_state`, `rare_aged_skipped_count`, `evolve_ready`, `evolve_blocked_reason`, `evolve_min_count`, `v_evolve`, `evolve_fuel`, `icon_path`) | Beast Taming (`#19`), Character (`#7`), Combat (`#21`), Economy (`#43`) | `Character.insect_colonies` / `BeastKeeper` / `FighterCompiler` | `GameQuery.beasts(s).colonies[]` + per-colony `breakdowns` (`combat`, `feed`, `load`) | Window open; after action or End turn; on history step | Array in exact player priority order | Empty array → Tab 2 Empty state; missing `icon_path` → `PlaceholderArt`; `0` count clamped to `>= 1` by rules |
| **Eligible Advancement / Evolution Material Picker Pool** | Item Database (`#15`), Beast Taming (`#19`) | `Character.inventory` / `ItemFactory` / `ItemRarity` | `MapScreen` calls `GameQuery.companion_materials(s, target_kind, target_id)` strictly when `not TurnController.resolving` | Upon `BeastsWindow` emitting `material_picker_requested(target_kind, target_id)` to open `Advance Realm` or `Devouring Evolution` Z7 `Decision window` | `{target_value: int, min_rarity: int, needs_beast_catalyst: bool, fuel_lt: int, odds_breakdown: Dict, items: [{id, name, kind, element, resource_kind, rarity, item_rarity, credit_value, held_value, qty, eligible, ineligible_reason}], preview_success_count: int, preview_fail_count: int, p_sovereign: float, already_sovereign: bool}` | Empty eligible list → `"No eligible materials of ItemRarity ≥ N in inventory"`, commit button disabled |
| **Turn Guard, Look-Only Lock, Succession/Dead Flags, & Busy State** | Time & Turn (`#4`), Event Engine (`#23`), Save/Load (`#5`) | `GameSession` / `TurnController` | `StateSnapshot.of(s)` (`look_only`, `focus_yield_share`, `playthrough_status`, `life_over`) + `TurnController.resolving` | Every HUD refresh & `BackgroundCall` start/finish | `{look_only: bool, focus_yield_share: float, playthrough_status: String, life_over: bool, busy: bool}` | Fail-closed: if `null`/busy, treat as locked |
| **Outliner Pin Status** | UI Presentation Preference (`ADR-0007`) | `OutlinerPins` (`user://outliner_pins.cfg` + save `"frontend".outliner_pins`) | `OutlinerPins.is_pinned(id)` (`beast_id` or `"colony:" + colony_id`) | On open & pin toggle | `bool` | Defaults to `false` if store unreadable |

---

## 9. Events Fired & Session Actions

All state-changing commands execute off the main thread via `BackgroundCall` (`ADR-0006`, one job at a time), returning `{ok: bool, reason: String, events: Array}`. `BeastsWindow` **never** holds `GameSession` or connects to `GameSession` signals; `MapScreen` handles `action_requested` (running the job, consuming `result.events`, and refreshing `BeastsWindow` from `GameQuery.beasts(session)`) and handles `material_picker_requested(target_kind: String, target_id: String)` strictly when `not TurnController.resolving` (calling `GameQuery.companion_materials(session, target_kind, target_id)` and mounting the Z7 modal).

| Player Action | UI Signal Emitted | `GameSession` Command & Class | Payload | `result.events` / Feedback | Modifies Persistent Save State? | Confirmation Gate |
|---|---|---|---|---|---|---|
| Toggle Beast Active / Benched | `action_requested` | `toggle_beast_active` (`## Action.`, 0-season) | `[beast_id: String, active: bool]` | `companion_toggled` (plus `companion_auto_benched` → `Toast` under Cap `#17`) | **Yes** (`WorldDB` beast `active_in_combat`) | None (reversible) |
| Save Non-Authored Beast Nickname | `action_requested` | `rename_beast` (`## Action.`, 0-season) | `[beast_id: String, nickname_nfc: String]` *(empty/whitespace resets `nickname = ""` to species default name)* | `beast_renamed` → `B4` Reply strip | **Yes** (`WorldDB` beast `nickname`) | None (reversible) |
| Open Advance Realm / Devouring Evolution Material Picker | `material_picker_requested(target_kind: String, target_id: String)` | **None (`null` session event — read-only peek)** | `[target_kind: "beast"|"colony", target_id: String]` | `MapScreen` checks `not TurnController.resolving`, calls `GameQuery.companion_materials(session, target_kind, target_id)`, and mounts the Z7 `Decision window` (`BeastsWindow` never holds `GameSession`) | No | Opens Z7 modal (commit later emits `action_requested`) |
| Advance Beast Realm | `action_requested` | `advance_beast` (`## Job.`, 1-season) | `[beast_id: String, material_selection: Array[{id: String, qty: int}]]` | `beast_advanced` or `beast_advance_failed` + `season_passed` → Z7 queue (`out.news` milestone on success) | **Yes** (`WorldDB`, `inventory`, `MoneyLedger` `"craft_fuel"`, `ngu_thu` XP, season) | `Decision window` (Multi-item picker, `"Spends 1 season"`) |
| Bind Natal Spirit Beast | `action_requested` | `bind_natal_beast` (`## Job.`, 1-season) | `[beast_id: String]` | `natal_beast_bound` + `season_passed` → Z7 queue | **Yes** (`WorldDB` `is_natal`, season) | `Decision window` (`"Spends 1 season"`) |
| Peaceful Natal Unbinding | `action_requested` | `unbind_natal_beast` (`## Job.`, 1-season) | `[beast_id: String]` | `natal_beast_unbound` (`+5` Heart Demon) + `season_passed` → Z7 queue | **Yes** (`WorldDB` `is_natal`, `Character.tam_ma`, season) | `Decision window` (`"Spends 1 season"`) |
| Tend Injured / Low-Loyalty Beast | `action_requested` | `tend_beast` (`## Job.`, 1-season) | `[beast_id: String]` | `beast_tended` + `season_passed` → Z7 queue | **Yes** (`WorldDB`, `MoneyLedger` `"craft_fuel"`, season) | `Confirm in place` (`"Spends 1 season"`, `tend_cost`) |
| Release Beast (Non-Natal or Natal Violent Severance) | `action_requested` | `release_beast` (`## Action.`, 0-season) | `[beast_id: String, confirm_violent: bool]` | `beast_released` (and `natal_severed` if Natal) → `B4` Reply strip | **Yes** (`WorldDB` `owner_id = ""`, `c.beasts`, optional `tam_ma`/`tu_vi`) | `Confirm in place` (non-Natal) / `Decision window` (Natal Violent Severance) |
| Change Colony Care Mode (incl. Wake from Dormant) | `action_requested` | `set_colony_mode` (`## Action.`, 0-season) | `[colony_id: String, mode: String, confirm_wake: bool]` | `colony_mode_changed` (and `colony_woken` burning `prepaid_feed_lt`) → `B4` Reply strip | **Yes** (`Character.insect_colonies`, `MoneyLedger` `"craft_fuel"` on wake) | None (`Breed↔Maintain`, `→Dormant`) / `Confirm in place` (`Dormant → Breed|Maintain`) |
| Reorder Colony Priority (`↑` / `↓`) | `action_requested` | `reorder_colony` (`## Action.`, 0-season) | `[colony_id: String, delta: int]` (`-1` or `+1`) | `colony_reordered` → instant list refresh | **Yes** (`Character.insect_colonies` array order) | None (reversible) |
| Adjust Colony `deploy_count` | `action_requested` | `set_colony_deploy` (`## Action.`, 0-season) | `[colony_id: String, deploy_count: int]` | `colony_deploy_changed` (plus `companion_auto_benched` → `Toast` under Cap `#17`) | **Yes** (`Character.insect_colonies.deploy_count`) | None (reversible) |
| Set Colony `breed_target` | `action_requested` | `set_colony_breed_target` (`## Action.`, 0-season) | `[colony_id: String, target: int]` | `colony_breed_target_changed` | **Yes** (`Character.insect_colonies.breed_target`) | None (reversible) |
| Toggle `stone_substitute (3.5×)` | `action_requested` | `set_colony_stone_substitute` (`## Action.`, 0-season) | `[colony_id: String, enabled: bool]` | `colony_substitute_changed` | **Yes** (`Character.insect_colonies.stone_substitute`) | None (reversible) |
| Cull Surplus Insects | `action_requested` | `cull_colony` (`## Action.`, 0-season) | `[colony_id: String, keep_count: int]` | `colony_culled` → `B4` Reply strip | **Yes** (`Character.insect_colonies.count` & `deploy_count`) | `Inline chooser` + `Confirm in place` (`0` refund) |
| Devouring Evolution | `action_requested` | `evolve_swarm` (`## Job.`, 1-season) | `[colony_id: String, material_selection: Array[{id: String, qty: int}]]` | `swarm_evolved` (incl. optional `sovereign_awakened` `out.news` milestone) or `swarm_evolve_failed` + `season_passed` → Z7 queue | **Yes** (`Character.insect_colonies`, `inventory`, `MoneyLedger` `"craft_fuel"`, `ngu_thu` XP, season) | `Decision window` (Multi-item picker, `"Spends 1 season"`, `0.20×`/`0.60×` counts) |
| Disband Colony | `action_requested` | `disband_colony` (`## Action.`, 0-season) | `[colony_id: String]` | `colony_disbanded` → `B4` Reply strip | **Yes** (`Character.insect_colonies` removal) | `Confirm in place` (`0` refund) |
| Pin / Unpin Companion to Outliner | `pin_requested` | **None (`null` session event)** | `[pin_id: String, pin_on: bool]` (`beast_id` or `"colony:" + id`) | UI-only `OutlinerPins` write (`ADR-0007`); `Toast` if full (`12` max) | UI `"frontend"` block only (not simulation state) | None |
| Switch Tab, Select Companion, Hover/Open Tooltip, Navigate Links, History `<`/`>`, Close | `open_requested` / internal UI | **None (`null` session event)** | `[kind, subject, section]` or none | Pure UI navigation / `TooltipLayer` display; deliberate `null` session event | No | None |

---

## 10. Transitions & Animations

Follows Art Bible §7.15 (*"The furniture is heavy: nothing bounces, springs or slides across the map"*) routed through the single central Reduced Motion helper (`PlayerSettings.reduced_motion` or `DisplayServer.accessibility_should_reduce_animation() == 1`).

| Transition | Trigger | Type / Direction | Duration (ms) | Easing | Interruptible? | Reduced Motion Fallback |
|---|---|---|---|---|---|---|
| **Window Enter** | Open via `B`, `[Companions]`, alert, or link | Fade in + `2 px` vertical settle | `120 ms` | Ease-out | Yes | Instant (`0 ms`, no settle) |
| **Window Exit** | `[×]`, `Esc`, `B` toggle | Fade out (faster than enter) | `90 ms` | Ease-in | Yes | Instant (`0 ms`) |
| **Tab Switch / Selection Swap** | Switch Tab 1↔2 or click roster row | Instant cut | `0 ms` | None | Yes | Instant (`0 ms`) |
| **Button Hover Rim Light** | Pointer enter / keyboard focus | Brass rim brightness ease | `80 ms` | Linear | Yes | Instant (`0 ms`) |
| **Tooltip Open (`TooltipLayer`)** | After `tooltip_delay` (`300 ms`) or immediate `Q`/`F2`/`Y` | Fade in | `60 ms` | Ease-out | Yes | Instant (`0 ms`) |
| **Stat Bar Fill** (`tu_vi`, `loyalty`, `B_swarm` load) | Value change after refresh or deploy slider change | Linear fill ease | `120 ms` | Ease-out | Yes | Instant (`0 ms` jump) |
| **`B4` Reply Strip Reveal** | Action result or refusal | Slide/fade up (`motion_fast`) | `120 ms` | Ease-out | Yes | Instant (`0 ms` appear) |
| **Z7 `Decision window` Modal** | Open Bind/Unbind/Advance/Evolve modal | Backdrop `30%` dim + card fade in | `120 ms` | Ease-out | No (closes cleanly on Cancel) | Instant (`0 ms`) |
| **Overload / Loss Warning Cue** | `Σ load_i > B_swarm` transition or stone deduction | Single brief border/value highlight (strictly `<= 1/s` per element, `<= 3 flashes/s` screen-wide) | `180 ms` | Ease-out | Yes | Steady rim color + `⚠` icon (zero flash) |

---

## 11. Input Method Completeness Checklist

Platform Target: **PC (Desktop — Keyboard + Mouse; Gamepad Partial; Touch None)**.

**Keyboard**
- [x] All interactive elements are reachable using `Tab`/`Shift+Tab`, arrow keys, and `Ctrl+Tab` alone (Section 7.1, 7.3)
- [x] Tab order follows visual reading order (left-to-right, top-to-bottom within each zone: `B1 → B2 → B2b → B3 → B6 → B4 → B5`)
- [x] Every action achievable by mouse is also achievable by keyboard (including colony priority `↑`/`↓`, deploy `SpinBox`/presets, material picker toggles, and `Q`/`F2` Breakdown tooltips)
- [x] Focus is visible at all times via double bone-and-ink focus ring (`>= 3:1` on both wood and parchment)
- [x] Focus does not escape modal `Decision window`s while open (focus trap + initial focus on `[Cancel]`); non-modal Z6 panel participates in HUD `F6` zone order
- [x] `Esc` follows `EscRouter` unwind order (IME/text blur → tooltip → modal → inline confirm/chooser → close panel) and never quits the game from within the window

**Mouse**
- [x] Hover states defined for all interactive elements (`80 ms` brass rim light; `TooltipLayer` hover on all numbers/terms/badges)
- [x] Clickable hit targets meet project floor (`>= 32×32` layout px / `>= 24×24` screen px at `75%` `UiScale`; primary commit buttons `>= 44 px` tall)
- [x] Right-click behavior explicitly defined as safe no-op inside `BeastsWindow` (prevents accidental toggles/dismissals)
- [x] Scroll wheel behavior defined independently for `B3` Roster List, `B6` Pinned Selected Detail Pane, and modal eligible-material list

**Gamepad (Partial)**
- [x] All interactive elements inside `BeastsWindow` and its modals reachable with D-Pad / left stick (no mouse-like precision or virtual cursor required)
- [x] Face button mapping documented consistently (`A` activate, `B` back/cancel via `EscRouter`, `Y` open locked tooltip)
- [x] No action requires analog stick precision (slider backed by stepped `SpinBox` and preset chips; priority reorder uses `↑`/`↓` buttons)
- [x] Trigger shortcuts documented (`LT`/`RT` jump section headings; shoulders remain with HUD window buttons; tab buttons reachable via D-Pad + `A` — see Open Question 2)
- [x] Controller disconnection handled gracefully by shared HUD disconnect `Toast` (`interaction-patterns.md` *Toast*), with seamless instant fallback to keyboard/mouse (`accessibility-requirements.md:125`)

**Touch**
- *N/A — dropped (Platform Target is Touch None; PC desktop only).*

---

## 12. Accessibility Requirements

Meets and extends the project's committed **Standard** tier (`design/accessibility-requirements.md`), including **Reduced Motion** and **AccessKit Menu & Panel Screen-Reader Support**.

### Contrast & Typography (Art Bible §4 & §7.11)

| Element | Foreground / Background | Required Ratio | Target Ratio (Art Bible §4) | Rule / Enforcement |
|---|---|---|---|---|
| Body & detail text on parchment (`B3`, `B6`, `Z7`) | Iron-gall ink `#2B2118` on parchment `#E3D4AE`–`#D8C7A0` | `>= 4.5:1` | `9.4–10.0:1` | `>= 16 px` Literata (`tnum` tabular figures for all numbers) |
| Secondary / Breakdown tooltip detail | Iron-gall ink `#2B2118` on parchment `#E3D4AE` | `>= 4.5:1` | `10.0:1` | `>= 14 px` Literata |
| Header & button labels on wood (`B1`, `B2`, plaques) | Bone `#E8D9B5` on rosewood `#2A1A12`–`#40291B` | `>= 4.5:1` | `9.7–12.0:1` | `>= 16 px` (titles `>= 20 px` Cormorant Garamond SemiBold) |
| Underlined concept links on wood / parchment | Light cinnabar `#E88A78` on wood / Cinnabar `#84191B` on parchment | `>= 4.5:1` | `5.4–6.7:1` / `5.8–6.3:1` | **BANNED**: cinnabar `#84191B` on wood (`1.9:1`); **BANNED**: brass `#C9A25A` on parchment (`1.5:1` — use gilt `#5E4316`, `5.5–6.0:1`) |
| Commit buttons (`[Advance Realm]`, `[Devouring Evolution]`, `[Bind Natal Beast]`, etc.) | Bone `#E8D9B5` on cinnabar `#84191B` | `>= 4.5:1` | `7.0:1` | Action-named; never generic `"OK"` |
| `State pill` companion badges on parchment (`Natal`, `Mount`, `Sovereign`, `Pack Res`, `Injured`, `Disobedient`, `Heirloom`, `Waived`, `Fading`) | Bone `#E8D9B5` (`16 px` Literata) on dark-tinted plates matching `Person card` (`interaction-patterns.md:623–624`): cinnabar `#84191B` (warning/risk), dark jade `#14523B` (active/covered/waived/Pack Res), lapis `#1F4580` (Natal/Sovereign), dark gilt `#5E4316` (Mount/Breed/ready), rosewood `#2A1A12` (Benched/Dormant/Heirloom/Locked) | `>= 4.5:1` text; `>= 3:1` plate-to-parchment (WCAG SC 1.4.11) | Text `6.5–12.0:1`; plate-to-parchment `5.5–11.4:1` on `#E3D4AE`–`#D8C7A0` | Replaces `Status chip` for all word-bearing companion badges on parchment; always pairs glyph + explicit word. **BANNED on parchment**: `#5BD66B` and `#E5384F` are reserved **strictly** for status halos wrapping dark `#0B0D10` / `#1E2227` icon tiles, NEVER drawn directly on `#E3D4AE` parchment |
| §7.5 Element / `dtype` icons on parchment | §7.5 icon inside `#0B0D10` dark icon chip (`1 px #1E2227` border) beside `#2B2118` text | `>= 3:1` | `>= 7:1` core on `#0B0D10` | Never draw bright §7.5 element hexes directly on `#E3D4AE` parchment |
| Focus ring, bars, disabled outlines | Double ring (bone outside, ink inside); recessed brass bar troughs | `>= 3:1` | `>= 3:1` | Disabled buttons use flat faint outline + muted readable text (never dimmed live plaque) + refusal reason tooltip |
| Tile corner badges (`×N`, tier, `+1`) | `#F4F1E8` on `#0B0D10` (`85%`, `1 px #1E2227` border) | `>= 4.5:1` | `> 14:1` | `>= 11 px` Literata `tnum` (Art Bible §7.6 exemption; value repeated in text/tooltip) |

### Colorblind-Safe Non-Color Backups (Protanopia / Deuteranopia Mode + Greyscale)

| Color Signal | Meaning | Non-Color Backup (Always Active) |
|---|---|---|
| §7.5 Element hues (Fire/Wood/Water/Metal/Earth/Ice/Thunder/Wind/Light/Dark) | Beast/Insect primary element & combat `dtype` | Distinct element icon silhouette on `#0B0D10` chip + printed element/type word |
| Lifespan amber `#6E4600` | `<= 10%` `beast_lifespan` remaining | Hourglass glyph `⌛` + `"Near end of lifespan"` text |
| `State pill` badges (dark jade `#14523B` / cinnabar `#84191B` / lapis `#1F4580` / dark gilt `#5E4316` / rosewood `#2A1A12` + `16 px` bone text) & dark-tile-only halos (`#5BD66B` good / `#E5384F` bad on `#0B0D10`/`#1E2227` tiles) | Healthy/Active/Waived vs. Injured/Disobedient/Overload/Shortfall/Fading | Explicit state words (`Active`, `Waived`, `Injured`, `Disobedient`, `Overload`, `Shortfall`, `Fading`) + glyphs (`✓`/`▲` vs. `⚠`/`▼`); dark-tile-only halos use round (good) vs. jagged (bad) halo geometry and never sit directly on `#E3D4AE` parchment |
| Loyalty bar regions | Deploy threshold (`30`/`60`) & Natal (`50`)/Cap `#16` (`30`) floors | Labeled vertical tick marks + explicit `"Min deploy: 60 · Floor: 50"` text |
| Material picker rarity frames | `ItemRarity.of` rank (`1..6`) | Printed rarity word (`Phàm`, `Hạ`, `Trung`, `Thượng`, `Cực`, `Thánh`) + numeric rank |
| Natal / Sovereign / Pack Resonance / Heirloom badges | Special companion status | Distinct non-colliding glyphs (`✦` Natal, `⟡` Pack Resonance, `♛` Sovereign, `🔒` Heirloom) + printed words |
| Missing art (`PlaceholderArt`) | Unpainted portrait or icon | Diagonal magenta-and-ink stripes + `"PLACEHOLDER"` word + tooltip |

- **Symbol Fallback / Painted Icon Gate (`ADR-0010`)**: Before shipping, verify every decorative/status glyph (`♛`, `✦`, `⟡`, `★`/`☆`, `⌛`, `🔒`, `⚠`) renders cleanly with zero tofu boxes via the `< 50 KB` symbol fallback font (`ADR-0010`), or swap any unbundled glyph for a painted dark-tile icon during the Art Bible pass.

### Screen Reader (AccessKit) & Godot 4.7.1 API Compliance
- **Live Regions (`ADR-0010`, Godot 4.7.1)**: Use **`AccessibilityServer.AccessibilityLiveMode`** on `Control.accessibility_live` (NEVER removed `DisplayServer.AccessibilityLiveMode`):
  - `B4` Reply strip & `Toast`: `AccessibilityServer.LIVE_POLITE`
  - Refusal errors & Swarm Overload warning banner transitions: `AccessibilityServer.LIVE_ASSERTIVE`
  - Static stat readouts & roster cards: `AccessibilityServer.LIVE_OFF`
- **Tri-State System Queries**: Compare `DisplayServer.accessibility_should_reduce_animation() == 1` and `DisplayServer.accessibility_screen_reader_active() == 1` strictly against `== 1` (never GDScript truthiness, because `-1` is truthy).
- **Inline RichText Icons**: Use Godot 4.7's **`RichTextLabel.ImageUnit`** (`width_unit`, `height_unit`, `ImageUpdateMask.UPDATE_WIDTH_UNIT`), never removed `width_in_percent`/`height_in_percent`.
- **Semantic Accessible Names**:
  - Tab buttons: `"Spirit Beasts, 2 of 4, selected"` / `"Spirit Insects, 2 of 4"`.
  - Beast card: `"Hàn Vũ, Natal Spirit Beast, Core Formation plus 1 realm, Mid stage, Loyalty 82, Active in combat, Mount plus 35 percent"`.
  - Colony row: `"Priority 1, Iron-Shell Beetle, Tier 2, Swarm Sovereign, 100 insects, Breed mode, deploying 100, load 255"`.
  - Locked controls: `"Advance Realm, locked: Treat the beast's injury before attempting advancement"` / `"Locked while an event waits, look only"`.
  - Portraits & decorative silhouette tiles carry no redundant accessible name (skipped by screen reader because adjacent text states every fact).

---

## 13. Localization Considerations

100% of player-facing strings route through dependency-injected `loc.t()`, `loc.tn()`, `loc.resolve_data()`, and `loc.fmt.*` (`ADR-0010` — never bare `tr()` or Autoload `Loc`). Numbers use the locale-aware formatter (`1,240` / `1.5` in EN; `1.240` / `1,5` in VI) with Literata `tnum` tabular figures. All fonts enforce the Vietnamese double-diacritic line-height invariant `1.35 <= effective_line_height / px <= 1.55`.

| Key (`ui.beasts.*`) | English Source (Hán-Việt on first use) | Max Chars (1-line fit at `794 px`) | `+40%` `en_PSEUDO` Behavior | Priority |
|---|---|---|---|---|
| `ui.beasts.title` | `Companions — Spirit Beasts & Spirit Insects` | `48` | Wraps or shortens to `Companions` in compact `B1` | **HIGH PRIORITY** |
| `ui.beasts.tab.beasts` | `Spirit Beasts ({used}/{total})` | `26` | Must stay 1 line; button min-width reserves `+40%` headroom | **HIGH PRIORITY** |
| `ui.beasts.tab.insects` | `Spirit Insects ({used}/{total})` | `26` | Must stay 1 line; button min-width reserves `+40%` headroom | **HIGH PRIORITY** |
| `ui.beasts.tile.vitality` | `Companion Vitality / Endurance` | `32` | Wraps to 2 lines cleanly inside `Icon tile` header | **HIGH PRIORITY** |
| `ui.beasts.banner.cap16` / `cap17` / `spirit_garden` | `Beast Soul Union: 1 combat companion max · ×2 share (+20% Natal; sole swarm payload 1×) · −1 art slot` | Unlimited (wraps) | Multi-line `AUTOWRAP_WORD_SMART` wrap inside `B2` Mode Constraint Banner (never clips or pushes width past `0.62`) | **HIGH PRIORITY** |
| `ui.beasts.pill.*` (`natal`, `mount`, `sovereign`, `pack_res`, `injured`, `disobedient`, `heirloom`, `waived`, `fading`) | `Natal` / `Mount` / `Sovereign` / `Pack Res` / `Injured` / `Disobedient` / `Heirloom` / `Waived` / `Fading` | `16` each | Dark-tinted `State pill`s live inside `HFlowContainer` (wrap to next line at `+40%`, never clip or force horizontal scroll) | **HIGH PRIORITY** |
| `ui.beasts.mode.breed` / `maintain` / `dormant` | `Breed` / `Maintain` / `Dormant` | `14` each | `HFlowContainer` wraps mode strip if 3 pills exceed row width | **HIGH PRIORITY** |
| `ui.beasts.preset.min` / `max_fit` | `Min {n}` / `Max Fit` | `12` each | Wraps cleanly onto Sub-row B line 2 (`HFlowContainer`) | **HIGH PRIORITY** |
| `ui.beasts.btn.advance` / `evolve` | `Advance Realm` / `Devouring Evolution` | `26` | Action bar uses `HFlowContainer` (wraps to 2nd row, never clips) | **HIGH PRIORITY** |
| `ui.beasts.btn.bind_natal` / `unbind` / `sever` | `Bind Natal Beast` / `Peaceful Unbind` / `Sever & Release` | `24` | Wraps inside `B6` / modal footer; never truncates verb meaning | **HIGH PRIORITY** |
| `ui.beasts.bar.character` / `inventory` / `abode` / `codex_beasts` | `Character ›` / `Inventory ›` / `Abode ›` / `Codex: Beasts ›` | `18` each | `B5` pinned action bar fits `<= 4` buttons on 1 row at `794 px` with `+40%` headroom (or wraps cleanly via `HFlowContainer` without overflow) | **HIGH PRIORITY** |
| `ui.beasts.warn.overload` | `OVERLOAD {load} / {budget} Load — {summary}` | Unlimited (wraps) | Multi-line wrap inside `B2b` banner | Medium |
| `ui.beasts.warn.rare_skip` | `Skipped {n} rare/aged item(s) (auto-feed guard)` | Unlimited (wraps) | Multi-line wrap inside Sub-row A `HFlowContainer` | Medium |
| `ui.beasts.badge.heirloom` | `Heirloom Dormant — requires {realm} or higher; exempt from decay` | Unlimited (wraps) | Multi-line wrap inside Sub-row A | Medium |
| `ui.beasts.toast.cap17_bench` | `Auto-benched {name} under Beast Soul Union` | `64` | Wraps to 2 lines in `Toast` | Medium |
| `ui.beasts.confirm.spends_season` | `Spends 1 season` | `24` | Dedicated bold line in every 1-season confirmation | **HIGH PRIORITY** |

- **Diacritic Folding, IME, & Symbol Coverage**: The `material_selection` picker search box (`Ctrl+F`) folds queries via Foundation `TextNorm.fold()` (so `"tu kim"` matches `"Tử Kim Sa"`). Non-authored beast custom nicknames (`<= 24` UTF-8 chars; empty/whitespace resets to species default name) normalize via `TextNorm.to_nfc()`, while authored beasts preserve their canonical localized names. `InputGuards.is_text_input_active()` guards `DisplayServer.ime_get_text()` / `ime_get_selection()` with `if DisplayServer.has_feature(DisplayServer.FEATURE_IME):` (`ADR-0010`). Status glyphs (`♛`, `✦`, `⟡`, `★`, `⌛`, `🔒`) must be covered by the `ADR-0010` `< 50 KB` symbol fallback font or rendered as painted dark-tile icons.

---

## 14. Acceptance Criteria

Every criterion below is self-contained and directly verifiable by QA without consulting another design document:

- [ ] **AC-BW-01 `[Performance / GdUnit]`** `GameQuery.beasts(session)` and `BeastsWindow` tree construction complete in **`< 50 ms`** on a headless test machine (with 4 owned Spirit Beasts and 4 Insect Colonies), and opening `BeastsWindow` from `B` or `[Companions]` completes visually within **`<= 120 ms`** (`0 ms` under Reduced Motion) with no main-thread frame exceeding `16.7 ms`.
- [ ] **AC-BW-02 `[Resolution & Scaling / Screenshot]`** With `ui_windows.json` `"widths": {"beasts": 0.62}`, retain screenshots in `production/qa/evidence/` of both Tab 1 and Tab 2 populated at **`1280×720` (`75%` and `100%` `UiScale`, `794 px` panel width)** and **`1920×1080` (`100%` and `150%` `UiScale`, `1190 px` panel width)**: above `compact_width = 1500`, `B3` mounts on the left via `GameWindow.use_side(420, true)` (`~35%`) and `B6` mounts in `GameWindow.body` (`~65%`, supporting native `GameWindow.jump_to()` Section jumps on `B6` headings); at `<= 1500` (`1280×720`), layout deterministically folds into a single vertical column inside `GameWindow.body` with `+40%` expansion headroom; both `scroll` and `_side_scroll` use `ScrollContainer.SCROLL_MODE_SHOW_NEVER` with `HFlowContainer` and `AUTOWRAP_WORD_SMART` so **zero horizontal scrollbars appear** and width strictly obeys `0.62`; Z7 `Decision window` modals always centre over the full dimmed viewport with width `clamp(int(0.40 * layout_width), min(480, layout_width - 32), 768)` (`>= 480 px` at `1280×720`, `<= 768 px` at `1920×1080`); and body/detail/badge text floors (`16 px` / `14 px` / `11 px`) hold at `>= 100%` `UiScale`.
- [ ] **AC-BW-03 `[Navigation & Entry / GdUnit]`** `BeastsWindow` opens via (a) rebindable hotkey `B` (silenced when a `LineEdit` has focus, IME is active, or `letter_hotkeys: false`), (b) the 4th C5 `[Companions]` button on player `CharacterWindow` (while HUD Z2 stays `<= 12` buttons), (c) clicking a player-owned authored beast link (opening Tab 1 selected on that beast, while wild/NPC authored beasts open `CharacterWindow`), and (d) clicking `[Manage Companions]` on the `AbodeScreen` `beast_pen` card (leaving full-screen back to map before opening Z6); pressing `Esc` unwinds strictly in order: text/IME blur → top tooltip → open `Decision window` → open inline chooser/confirm → close `BeastsWindow` with focus returned to the opener.
- [ ] **AC-BW-04 `[ADR-0006 Purity & Busy Guard / GdUnit]`** Calling `GameQuery.beasts(session)` and `GameQuery.companion_materials(...)` leaves `session.to_dict()` and `session.rng` byte-identical; static scan verifies `BeastsWindow` holds zero `GameSession` reference and contains zero `WorldDB`, `session.db`, or built-in `tooltip_text` references; opening the material picker emits `material_picker_requested(target_kind, target_id)` to `MapScreen`, which calls `GameQuery.companion_materials(session, target_kind, target_id)` strictly when `not TurnController.resolving` and mounts the Z7 modal; while an off-thread `BackgroundCall` job runs, `BeastsWindow` performs `0` session reads, sets `TooltipLayer.busy = true`, disables all mutating controls, and shows `"The world turns…"` after `300 ms`.
- [ ] **AC-BW-05 `[PlaceholderArt & Art Bible / Screenshot + GdUnit]`** Any of the 21 authored Spirit Beasts without a painted portrait file and any generic beast or insect species missing an illustration texture renders **`PlaceholderArt`** (magenta-and-ink diagonal stripes + `"PLACEHOLDER"` label + tooltip `"PLACEHOLDER · No portrait/illustration yet"`), never a finished-looking stand-in; painted/silhouette tiles use `#1E2227` dark frames with `1 px` warm-ink shadow and **zero outer glow**; word-bearing companion badges on parchment render as dark-tinted `State pill`s (`#84191B` / `#14523B` / `#1F4580` / `#5E4316` / `#2A1A12`) with `16 px` bone `#E8D9B5` text (`>= 4.5:1` text and `>= 3:1` plate-to-parchment WCAG SC 1.4.11 contrast); `#5BD66B`/`#E5384F` appear strictly as halos on dark `#0B0D10`/`#1E2227` tiles, NEVER directly on `#E3D4AE` parchment; Pack Resonance uses distinct glyph `⟡` (never Natal's `✦`); §7.5 element/damage-type icons on `#E3D4AE` parchment sit on `#0B0D10` dark chips beside `#2B2118` text; zero brass-on-parchment or cinnabar-on-wood pairs exist.
- [ ] **AC-BW-06 `[Tab 1 Spirit Beasts Core / GdUnit]`** Tab 1 displays `used / beast_slots_total` (reflecting `Spirit Garden` 1-beast ceiling and over-cap retention without deleting beasts), realm & normalized stage `0..3` `tu_vi` bar, `beast_lifespan` age bar with parchment-amber `#6E4600` + `⌛` warning at `<= 10%` remaining, loyalty bar marking `30`/`60` deploy thresholds, Natal (`50`) / Cap `#16` (`30`) floors, and non-Natal `loyalty == 0` permanent wild-return warning; Injured badge (`-30%` combat share, appending `"Recovery starts next season"` when `injured_this_season == true`, disabling `[Advance Realm]`); `hatched_this_season == true` shows `"Upkeep waived this season (newly hatched)"` instead of an Unfed warning; `[Tend]` is enabled strictly when **`injured_seasons > 0 OR loyalty < 70`** (disabled with `"Beast is already healthy and loyal"` otherwise) and opens `"Spends 1 season"` + `tend_cost` `Confirm in place`; `[Advance Realm]` shows explicit disabled reasons at max realm (`DT`) and non-Natal equal-realm cap; non-authored 24-char UTF-8 NFC nickname editing resets to species default name on empty/whitespace input; Active/Benched toggling enforces max `1` active `+1` realm Spirit Beast and Cap `#17` 1-click radio swap with `3000 ms` `Toast` `"Auto-benched <name> under Beast Soul Union"`.
- [ ] **AC-BW-07 `[Natal Contract & Severance Gates / GdUnit]`** Clicking `[Bind Natal Beast]` (enabled only when `loyalty >= 70` and no Natal beast exists) opens a Z7 `Decision window` printing `"Spends 1 season"`, `bond_years` scaling, `+1` realm eligibility, and Severance terms, with initial focus on `[Cancel]`, zero timeout, and cinnabar commit button `[Bind Natal Beast]`; clicking Natal release opens a Z7 `Decision window` contrasting 1-season **`[Peaceful Unbind]`** (`+5` Heart Demon, `0` `tu_vi`, disabled with tooltip when `focus_yield_share < 0.50`) against immediate **`[Sever & Release]`** (`+15` Heart Demon, `-10%` current bar `tu_vi`), while non-Natal release uses `Confirm in place` (`0` Heart Demon).
- [ ] **AC-BW-08 `[Multi-Item Material Picker / GdUnit + Screenshot]`** Clicking `[Advance Realm]` (Tab 1, `stage == 3`, uninjured) or `[Devouring Evolution]` (Tab 2, awake, `count >= evolve_min_count[t]`) opens the Z7 `Decision window` picker printing `"Spends 1 season"`, `craft_fuel` stones, `V_core`/`V_evolve` progress bar, `ItemRarity.of >= min_rarity[target]` filter, beast-catalyst checkmark (`>= 1` `resource_kind == "beast"` for `advance_beast`), excluding `linh_thach_khoang`, `bound`, `reserved`, planted herbs, and breakthrough main herbs, crediting herbs strictly at `max(1, floor(base_value × min(1.0, E(age))))`, showing F2 odds `Breakdown`, and (for `evolve_swarm`) displaying **both** `0.20×` success AND `0.60×` failure survivor counts plus the `"Swarm Sovereign: Already Awakened (preserved)"` branch when `sovereign == true`, before submitting `material_selection: Array[{id: String, qty: int}]` via cinnabar `[Advance Realm]` / `[Devouring Evolution]`.
- [ ] **AC-BW-09 `[Tab 2 Spirit Insects Core / GdUnit]`** Tab 2 displays `B_swarm` load bar; when `Σ load_i > B_swarm`, renders the `⚠ OVERLOAD` banner showing reverse-priority `N_deploy → N_eff` trims and marking any trimmed secondary (`k > 0`) sub-`N_deploy_min` colony as zeroed while preserving primary `k == 0`; `[↑]`/`[↓]` buttons reorder colony priority without drag; waking a `dormant` colony arms `Confirm in place` (`[Wake Colony]`, printing upfront `maintain_feed` and re-hibernation lock) and locks `Dormant` while `prepaid_feed_lt > 0`; `dormant_seasons / 8` shows `"Protected by Beast Pen"` when `has_active_pen` is true vs. `"Decay −5%/season"` when false (and `pen.state == "fading"` displays an explicit warning before losing `+1` colony slot & dormancy protection); `heirloom_locked` displays the required realm name and disables Wake/Deploy/Evolution; `hatched_this_season` / `evolved_this_season` colonies (and `hatched_this_season` beasts) show `"Upkeep waived this season (newly hatched / evolved)"` instead of a Shortfall/Unfed warning, while `injured_this_season` beasts show `"Recovery starts next season"`; Sub-row A shows `breed_target`, `diet_credit`, `Stone Substitute (3.5×)`, next-season coverage, and rare/aged-herb skip warnings; Sub-row B's Slider + `SpinBox` + 5 presets (`0`/`Min`/`50%`/`Max Fit`/`All`) update live load, `"Swarm Share: X% → Split ×Y"`, and `N_deploy_min` payload suppression warning; `[Cull]` is disabled when `count == 1` and otherwise uses `Inline chooser` + `Confirm in place` (`0` refund); `[Disband]` uses `Confirm in place` (`0` refund); `[Devouring Evolution]` shows explicit disabled reason at max tier (`T4`).
- [ ] **AC-BW-10 `[7 Pillar-2 Breakdowns / GdUnit]`** All 7 mandatory `Breakdown` tooltips (Capacity, `B_swarm`/Load incl. Pack Resonance `⟡`, F2 Odds, F3/F5 Combat Contribution incl. `cap17_natal_bonus`, sole-swarm `payload_scale 1×`, share-weighted split & dampened `beast_hook_scale`, F4/F5 Feed & Diet incl. total `Σ feed` & Step 13b payment order `Natal → other beasts → colonies`, `"Companion Vitality / Endurance"` [`companion_health_pct`], and Mount Travel Bonus) plus pre-commit hover summaries on enabled `[Advance Realm…]`, `[Devouring Evolution…]`, `[Tend…]`, and `Wake` buttons open via `TooltipLayer` on hover, keyboard `Q`/`F2`, and gamepad `Y`, render structured `Breakdown.to_dict().steps` via `LocaleFormat`, and contain zero hardcoded `Control.tooltip_text`.
- [ ] **AC-BW-11 `[Empty, Error, Lock, & Succession States / GdUnit]`** Empty Tab 1 and Empty Tab 2 show actionable guidance and `[Open Inventory ›]`/`[Codex: Beasts ›]`; refused actions display localized errors in `B4` Reply strip and `2000 ms` `Refusal note` without mutating state; blocking event `Look-only lock` disables all 0-season and 1-season mutating actions with `🔒` while keeping reading/tabs/tooltips live; `focus_yield_share < 0.50` disables only 1-season actions; a stale history entry for a dead beast shows the passed-away Codex notice with working `<`/`>` arrows; Continue-mode `"succession"` / ended-life inspection opens strictly read-only.
- [ ] **AC-BW-12 `[Accessibility & Reduced Motion / Manual + GdUnit]`** Every control is reachable and operable via keyboard-only (`Tab`, arrows, `Ctrl+Tab`, `Ctrl+F`, `Q`/`F2`, `Esc`), mouse-only (with `context_menu_enabled = false` on `LineEdit`/`SpinBox`), and Partial gamepad (`D-Pad`, `A`/`B`/`Y`, `LT`/`RT`, with standardized `A` enter-edit / `D-Pad` step / `B` exit-edit on all `HSlider`/`SpinBox` controls); `Control.accessibility_live` uses `AccessibilityServer.AccessibilityLiveMode` (`LIVE_POLITE` on `B4`/toasts, `LIVE_ASSERTIVE` on refusals/overload); NVDA announces every roster card, colony row, tile, slider, and locked reason; greyscale and Coblis red-green screenshots lose zero state/element/rarity information; enabling Reduced Motion makes all transitions `0 ms` instant and removes warning flashes.
- [ ] **AC-BW-13 `[Localization & +40% Expansion / Screenshot + GdUnit]`** All UI strings resolve via dependency-injected `loc.t()`/`LocaleFormat` (verifying `1,240`/`1.5` in EN and `1.240`/`1,5` in VI; zero Autoload `Loc` calls); running `en_PSEUDO` (`+40%` expansion) at `1280×720` (`794 px` panel) produces zero clipped labels, zero overlapping buttons, and zero horizontal scrollbars across `B2` Mode Constraint Banners, `B5` action buttons, and `State pill` badges; Vietnamese double-diacritic uppercase headers satisfy `1.35 <= effective_line_height / px <= 1.55`; status glyphs (`♛`/`✦`/`⟡`/`★`/`⌛`/`🔒`) render cleanly via the `ADR-0010` `< 50 KB` symbol fallback font or painted dark-tile icons; typing `"tu kim"` in the material picker search (`Ctrl+F`) finds `"Tử Kim Sa"` via `TextNorm.fold()`.

---

## 15. Open Questions & New Pattern Proposals

### New Patterns Flagged for `design/ux/interaction-patterns.md`
1. **Multi-Item Value Picker (`Decision window` variant)** — *Nearest existing: `Decision window` + `Searchable list`*. A modal multi-item selector centred over the full dimmed viewport with a target value bar (`V_core`/`V_evolve`), rarity-floor badge, required-catalyst checkmark, `Ctrl+F` diacritic-folded search, per-item `SpinBox` quantity + discounted credit display (`herb_credit`), running overshoot preview, F2 odds `Breakdown`, and dual success/failure outcome lines. Reusable by Artifact Refining (`#16`) and Alchemy (`#13`).
2. **Budget-Coupled Quantity Slider (`Slider + SpinBox + Preset Chips`)** — *Nearest existing: `Stat bar` + `Inline chooser`*. Pairs an `HSlider` and stepped numeric `SpinBox` on line 1 (gamepad `A` enter-edit / `D-Pad` step / `B` exit-edit) with quick preset chips (`0` / `Min` / `50%` / `Max Fit` / `All`) on line 2, coupled live to a shared pool meter (`B_swarm`) with threshold warning (`N_deploy_min`).
3. **Priority-Ordered Roster Row (`↑`/`↓` Drag-Free Reorder)** — *Nearest existing: `Searchable list`*. Explicit keyboard/mouse/gamepad `[↑]`/`[↓]` priority-shift controls on list rows with deterministic index badges (`#1..#k`), satisfying `accessibility-requirements.md:128` (drag alternatives) without requiring drag-and-drop.
4. **State Pill (Dark-Tinted Word-Bearing Badge on Parchment)** — *Nearest existing: `Person card` tie badges (`interaction-patterns.md:623–624`)*. Compact dark-tinted pill (`#84191B` cinnabar, `#14523B` dark jade, `#1F4580` lapis, `#5E4316` dark gilt, `#2A1A12` rosewood) with `16 px` bone `#E8D9B5` text and an optional status glyph (`>= 6.5:1` text contrast and `>= 5.5:1` plate-to-parchment WCAG SC 1.4.11 contrast on `#E3D4AE`–`#D8C7A0`), replacing parchment `Status chip`s for all word-bearing companion status/role badges while reserving `#5BD66B`/`#E5384F` strictly for dark-tile halos.

### Open Implementation Questions

| # | Question | Owner | Target Resolution |
|---|---|---|---|
| 1 | **Data config & sibling UX spec sync**: register `"widths": {"beasts": 0.62}` and `inventory.kind_order` (`beast_egg`, `insect_brood`) in `assets/data/ui_windows.json`, and apply the 10 sibling UX spec updates listed in `design/gdd/spirit-beasts.md:671` (`character-sheet.md` C5 `[Companions]` button, `inventory.md`, `sect-window.md`, `abode-screen.md`, `outliner.md`, `hud.md`, `fight-screen.md`, `fight-preparation.md`, `interaction-patterns.md`, `accessibility-requirements.md`). | `ux-designer` / `ui-programmer` | Before Phase 4 Epics |
| 2 | **Gamepad tab switching (`LT`/`RT` vs. D-Pad)**: `BeastsWindow` matches `character-sheet.md` Open Question 2 (D-Pad focuses tab buttons + `A` switches; `LT`/`RT` jump section headings; shoulders stay on HUD window buttons). Confirm whether a unified gamepad tab-cycle chord should be added across multi-tab Z6 windows during the gamepad pass. | `ux-designer` / `ui-programmer` | Gamepad polish pass |
| 3 | **Phase D authored beast portraits & insect silhouette tiles**: all 21 authored Spirit Beasts (`world_history.json`) and 8 Spirit Insect species ship behind `PlaceholderArt` until `/asset-spec system:spirit-beasts` briefs their art assets after Art Bible §5 is authored. Confirm whether generic wild/hatched beasts share 8 family silhouette tiles. | `art-director` | Phase D Art Production |
| 4 | **Dead beast history retention after S11 compaction (`ADR-0014`)**: player-owned beasts that die are marked durable milestones (`#32`) or retained in `Codex.BOOK_BEASTS`; verify `GameQuery.beasts(s)` returns `{dead: true, name, codex_key}` cleanly even if a dead beast's `WorldDB` person record is later compacted after `retain_full_years = 10`. | `lead-programmer` | Story implementation (`GameQuery.beasts`) |
