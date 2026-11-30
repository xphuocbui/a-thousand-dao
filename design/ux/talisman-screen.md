# UX Spec: Talisman Screen (Talisman Workshop & Cross-Screen Touchpoints)

> **Template**: UX Spec
> **Status**: **Approved 2026-11-30** (independent Round 2 `/ux-review`: 0 blockers, 3 non-blocking advisories; 12/12 Round 1 issues closed)
> **Author**: ux-designer
> **Last Updated**: 2026-11-30
> **Journey Phase(s)**: Between-Season Preparation, Pre-Fight Preparation, Pre-Travel Departure, Pre-Breakthrough Planning *(no standalone `design/player-journey.md` exists yet; aligned to HUD turn loop in `design/ux/hud.md`)*
> **Screen / Flow Name**: `TalismanScreen` (`FullScreenHost`) + Cross-Screen Talisman Touchpoints (`CombatTab`, Fight Preparation, Fight Screen, `InventoryWindow`, Breakthrough Preview, Travel Focus Comparison, Event Cards, Z5 Sealing Progress)
> **Platform Target**: PC (Desktop — Keyboard + Mouse; Gamepad Partial; Touch None)
> **Accessibility Tier**: Standard (committed — [accessibility-requirements.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/accessibility-requirements.md), plus Reduced Motion and AccessKit menu/panel screen-reader support)
> **Source GDD**: [talismans.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/talismans.md) (#18)
> **Related GDDs**: [time-and-turn.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/time-and-turn.md) (#4), [save-load.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/save-load.md) (#5), [item-database.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/item-database.md) (#13), [formations.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/formations.md) (#17), [combat.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/combat.md) (#21 / #21a), [thien-kiep.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/thien-kiep.md) (#22), [travel-map.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/travel-map.md) (#25), [localization.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/localization.md) (#34), [cave-abode.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/cave-abode.md) (#47), [provinces.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/provinces.md) (#48)
> **Related ADRs**: `ADR-0005` (Tooltip Layer), `ADR-0006` (GameSession Facade & Pure Reads), `ADR-0007` (Frontend Block & UI-Owned Focus State), `ADR-0010` (String Externalization, `loc.t()`, `TextNorm`, IME), `ADR-0011` (Save Format & Persisted `sealing_job`), `ADR-0013` (`StatSheet` & Structured `Breakdown`), `ADR-0014` (`WorldDB` & Turn Rollover)
> **Related UX Specs**: [hud.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/ux/hud.md), [interaction-patterns.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/ux/interaction-patterns.md), [inventory.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/ux/inventory.md), [diagram-editor.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/ux/diagram-editor.md), [fight-screen.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/ux/fight-screen.md), [abode-screen.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/ux/abode-screen.md), [art-bible.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/art/art-bible.md)

---

## 1. Purpose & Player Need

**The player arrives wanting to turn spare seasons, structural materials, and spirit ink (*linh mặc*) into reliable zero-spiritual-power combat slips, opt-in tactical preparations, travel/breakthrough utilities, or a finite-charge Talisman Treasure (*Phù Bảo*) — seeing every material cost, success-rate term, combat payload, and risk before committing a single season or spirit stone (*linh thạch*).**

Without a unified Talisman Workshop (`TalismanScreen`) and consistent cross-screen touchpoints, talisman drawing (*chế phù*) under the Way of Talismans (*Phù Đạo*) would force players to guess why a rare elemental herb or high-rarity ore was consumed, lose track of escrowed stones during multi-season sealing, accidentally burn irreplaceable Talisman Treasure charges on trivial encounters, or miss opt-in travel and breakthrough utilities.

- **Player Goal**: Select a talisman (*phù lục*) design or Talisman Treasure sealing plan, inspect and (if desired) manually override the structural substrate and elemental catalyst, verify the exact drawing odds, itemized spirit ink cost, and combat/utility payoff via `Breakdown` tooltips, and either arm a 1-season drawing focus or commit/monitor a multi-season sealing job — while seamlessly reaching their combat pouch loadout and departure toggles.
- **Game Goal**: Communicate Pillar 2 (*Every Number Is Bounded and Visible*) and Pillar 4 (*Every Season Counts*) with zero hidden state: enforce decoupled structural-mass vs. single-catalyst rules, venue non-stacking (Cave Abode [*động phủ*] Spirit-Brush Altar [*Phù Án*] vs. Sect Talisman Hall [*Phù Lục Đường*]), multi-season `seal_phu_bao` escrow transparency (`reserved_ink` and `reserved_items`), and partitioned `Look-only lock` safety without mutating `WorldDB` or `session.rng` during previews (`ADR-0006`).

---

## 2. Player Context on Arrival

| Question | Answer |
|---|---|
| What was the player just doing? | Finishing a market shopping run for R1–R4 materials, building or raising a Spirit-Brush Altar in their Cave Abode, inspecting their Inventory after finding a rare talisman pattern (*phù lục đồ*), reviewing a post-fight report after running out of spiritual power (*linh lực*), preparing for a Core Formation (*Kết Đan*) breakthrough or Heavenly Tribulation (*Thiên Kiếp*), or selecting `Draw Talismans` / `Seal Talisman Treasure` from the Map Z5 Season Focus selector. |
| What is their emotional state? | Deliberate, tactical, and cost-conscious when drawing standard batches; tense and high-stakes when committing `2–4` seasons, `4×` structural materials, and `1.25×` non-discounted ink into a Talisman Treasure seal. |
| What cognitive load are they carrying? | Moderate to high: juggling tier gates (`0..4`), Soul Strength (*thần hồn*) and Water (*Thủy*) ink affinity, structural mass (`V_struct`) vs. single elemental catalyst (`V_cat`), facility bonuses, per-fight stock caps, and (at Core Formation+) `Sealing Exhaustion` (`-30%` cultivation speed) and lifespan cost. |
| What information do they already have? | Current spirit stones, realm/stage, and lifespan in the always-visible Z1 top bar; their own immediate build goal (e.g., needing a Diamond-Body Talisman [*Kim Cương Phù*] cast shield, a Realm-Breaking Talisman [*Phá Cảnh Phù*] for breakthrough, or an Earth-Shrinking Talisman [*Súc Địa Phù*] for a long journey). |
| What are they most likely trying to do? | Either queue a fast 1-season repeat draw using smart-default materials, verify where to source missing R2–R4 materials, learn/inspect a rare pattern, initiate/inspect a multi-season Talisman Treasure seal, or jump directly to their Combat Pouch (`CombatTab`) to slot newly drawn slips. |
| What are they likely afraid of? | (1) Accidentally burning a rare aged spirit herb or high-rarity material as cheap substrate; (2) wasting spirit stones on a low-odds draw without knowing why; (3) losing escrowed `reserved_ink` or materials if a multi-season sealing is interrupted by a blocking event, Save/Load, or death; (4) accidentally firing a finite 3-charge Talisman Treasure on a weak bandit; (5) being locked out of seeing future Core Formation sealing rules before reaching Core Formation. |

**Emotional design target for this screen**: *A quiet, lamp-lit calligrapher's desk where every drop of spirit ink, every slip's payoff, and every cross-realm risk is laid out cleanly before the brush touches paper.*

---

## 3. Navigation Position

### Screen Hierarchy

```text
MapScreen (HUD Z1–Z7; Z2 locked at 10 buttons — NO new Z2 button)
  ├── FullScreenHost (Z1 Top Bar + Z1a Alert Row stay visible; Map & Z2–Z7 hidden)
  │     └── TalismanScreen (3 Tabs: Draw Talismans | Patterns | Seal Talisman Treasure)
  │           ├── Inline Drawers: Manual Material/Catalyst Chooser & 8 R2–R4 Sourcing Hints
  │           ├── Modal Child (Z7 CentreWindow): Decision Window — "Confirm Seal" (multi-season seal_phu_bao)
  │           └── Cross-Screen Links (close TalismanScreen → open target):
  │                 ├── CharacterWindow → CombatTab (WindowHost Z6 — Combat Pouch & Phù Bảo Inspector)
  │                 ├── InventoryWindow (WindowHost Z6 — Talismans inset & Learn Pattern)
  │                 └── Wiki (WindowHost Z6 — Way of Talismans / Effects / Pattern Codex)
  │
  └── Cross-Screen Talisman Touchpoints (owned by sibling screens; rules & contracts defined in §5.5)
        ├── Z5 Turn Block (Map): Season Focus selector + Multi-Season Sealing Progress & Latched Stop
        ├── Z6 WindowHost: CharacterWindow → CombatTab (C1–C5 docking), InventoryWindow, Breakthrough Preview
        ├── Z7 CentreWindow: Focus Comparison (Travel departure suc_dia / an_than toggles), Event Cards (than_hanh / an_than)
        └── FullScreenHost: Fight Preparation (Foreseen/Ambush Prep & Safety Latch), Fight Screen & Post-Fight Summary (incl. Heavenly Tribulation run_pb_charges)
```

### Modal & `EscRouter` Behavior

- **`TalismanScreen` (`FullScreenHost`)**: Full-screen workshop under Z1 (`hud.md:219–229, 664`). Z1 resource boxes remain visible as tooltip-only readouts (`ADR-0005`); Z1a alerts remain visible so any minimised blocking event card can be reopened as a modal overlay over `TalismanScreen`. Map `End turn` is hidden while `TalismanScreen` is open.
- **Z7 Decision Window (`Confirm Seal`)**: True modal (`CentreWindow` over 30% dimmed backdrop) trapping Tab/F6 focus inside until confirmed or cancelled; never auto-dismisses.
- **`EscRouter.pick()` Precedence inside `TalismanScreen`** (`ADR-0005`, `hud.md:788–802`):
  1. Cancel active IME composition / blur focused `LineEdit` search box (`InputGuards.is_text_input_active()`).
  2. Close top level of an open `TooltipLayer` chain (one level per press, returning focus to parent or source).
  3. Close an open modal (`Confirm Seal` Z7 Decision Window, or an overlaid Event Card minimised to Z1a).
  4. Disarm an armed `Confirm in place` (e.g., `Cancel Sealing` `[Confirm] [Keep Sealing]`), returning focus to the unarmed button with zero state mutation.
  5. Collapse an open inline Material/Catalyst Chooser or Sourcing Hints drawer (returning focus to its trigger button).
  6. Return to `return_target` (`MapScreen`, `AbodeScreen`, or `MapScreen` + reopened `InventoryWindow` via `← Back to map` / `← Back to Abode` / `← Back to Inventory`), preserving the last selected tab, template, tier, and manual material picks in ephemeral view state (never discarding committed game state; no unsaved-edits modal is required because `TalismanScreen` writes nothing to `GameSession` until Z7 `"Confirm Seal"`, Tab 2 `"Learn Pattern"`, or `[Cancel Sealing]`, while `"Set Season Focus: Inscribe Talisman"` updates UI-owned `TurnController` only).

### Reachability — All Entry Points

| Entry Point | Host / Location | Triggered By | Notes |
|---|---|---|---|
| Map Z5 Season Focus Selector | HUD Z5 (`hud.md` el. 14 / 29) | Clicking `Draw Talismans` or `Seal Talisman Treasure` in Focus Comparison | Pre-selects Tab 1 (`Draw Talismans`) or Tab 3 (`Seal Talisman Treasure`) |
| Cave Abode Spirit-Brush Altar (*Phù Án*) | `AbodeScreen` (`FullScreenHost`) | `"Open Talisman Workshop"` button on `talisman_altar` work row | Opens at Tab 1 with Cave Abode altar banner active |
| Place / Sect Seat Talisman Hall (*Phù Lục Đường*) | `ProvincePanel` / `SectWindow` (`WindowHost` Z6) | `"Open Talisman Workshop"` button on `talisman_hall` row | Opens at Tab 1 with Sect Talisman Hall banner active |
| Inventory Talismans Inset | `InventoryWindow` (`WindowHost` Z6) | `"Open Workshop"` button in Talismans (*Phù Lục*) section header or `Selected` pane | Opens at Tab 1 (or Tab 2 if opened from a `talisman_pattern` item) |
| Z5 Active Sealing Progress Strip | HUD Z5 (`hud.md` el. 16) | Clicking `"Inspect Sealing…"` on `"Sealing Talisman Treasure: season X of Y"` | Opens at Tab 3 in **Active Sealing Job** read-only inspection state |

---

## 4. Entry & Exit Points

### Entry Table

| Trigger | Source Screen / State | Transition Type | Data Passed In | Notes |
|---|---|---|---|---|
| Select `Draw Talismans` in Focus Comparison | `MapScreen` (Z5 / Z7) | Instant switch (`FullScreenHost`, `0 ms` per `abode-screen.md:181`) | `{initial_tab: "draw", return_target: "map"}` | Restores last template, tier, and manual picks if supplies still hold (`talismans.md:639`) |
| Select `Seal Talisman Treasure` in Focus Comparison | `MapScreen` (Z5 / Z7) | Instant switch (`FullScreenHost`) | `{initial_tab: "seal", return_target: "map"}` | Opens Tab 3 even below Core Formation (locked preview tab) |
| Click `"Open Talisman Workshop"` on Spirit-Brush Altar | `AbodeScreen` (`FullScreenHost`) | Instant switch (`FullScreenHost`) | `{initial_tab: "draw", return_target: "abode"}` | Back returns to `AbodeScreen` (or Map if `return_target` cleared) |
| Click `"Open Talisman Workshop"` on Talisman Hall | `ProvincePanel` / `SectWindow` (Z6) | Instant switch (`FullScreenHost`) | `{initial_tab: "draw", return_target: "map"}` | Panel closes cleanly before `FullScreenHost` opens |
| Click `"Open Workshop"` in Inventory | `InventoryWindow` (Z6) | Instant switch (`FullScreenHost`) | `{initial_tab: "draw" \| "patterns", preselect_template_id, return_target: "inventory"}` | Selecting from a `talisman_pattern` opens Tab 2 focused on that pattern |
| Click `"Inspect Sealing…"` on Z5 Progress Strip | `MapScreen` (Z5 during paused/active `seal_phu_bao`) | Instant switch (`FullScreenHost`) | `{initial_tab: "seal", return_target: "map"}` | Shows active 8-field `sealing_job` status & escrow readout |

### Exit Table

| Exit Action | Destination | Transition Type | Data Returned / Saved | Notes |
|---|---|---|---|---|
| Click `← Back to map` / press `Esc` (or Gamepad `B`) | `return_target` (`MapScreen`, `AbodeScreen`, or `MapScreen` + reopened `InventoryWindow`) | Instant switch (`FullScreenHost` closes; `TooltipLayer.close_all()`) | Ephemeral UI memory only (last tab, template, tier, filters); **zero `WorldDB` writes** | Reversible; never mutates session state |
| Click `"Set Season Focus: Inscribe Talisman"` (wood/brass button) | `MapScreen` (Z5 focus armed with `Draw Talismans`) | Instant switch + polite toast (`"Season focus set: Draw <Template> (T<n>)"`) | Routes through UI-owned `TurnController.choose_draw_talisman(params)` (**zero `GameSession` / `WorldDB` write on click**; **does NOT advance the season**); Map cinnabar `End turn` later dispatches `## Action. draw_talisman(params)` via `BackgroundCall` | Reversible until player clicks cinnabar `End turn` on MapScreen; refused/disabled if `focus_yield_share < 0.50` (`TurnController.can_do("draw_talisman")`) |
| Click `"Seal Talisman Treasure…"` → Z7 Decision Window → `"Confirm Seal"` (cinnabar `#84191B`) | `MapScreen` (Z5 live multi-season stepping `seal_phu_bao`) | Modal fade-out (`150 ms`; `0 ms` Reduced Motion) + `FullScreenHost` closes to Map | **Irreversible start** (cancellable at boundary/Stop): dispatches `## Action. multi_begin("seal_phu_bao", params)` via `BackgroundCall`, splits `reserved_items` (`reserved: true`), escrows `reserved_ink`, steps `2 / 3 / 4` seasons live in Z5 via `## Action. multi_step()` / `multi_continue()` / `multi_end()` | **One-way commitment per elapsed season**; elapsed seasons never rewind on Cancel, though `reserved_ink` restores onto both DB (`p_rec["linh_thach"]`) and live (`player.linh_thach`) purse and `reserved_items` unflag/re-merge cleanly |
| Click `"Cancel Sealing"` (inside Tab 3 Active Sealing Job or Z5 boundary) → `Confirm in place` | Stays on `TalismanScreen` (Tab 3 resets to Idle) or `MapScreen` | Instant state refresh + Reply Strip / Toast | Dispatches `## Action. multi_end({cancel_sealing: true})` via `BackgroundCall` while `_multi_run` is attached — or proposed `## Action. cancel_sealing_job()` strictly for post-reload cancellation when `_multi_run` is detached: restores `reserved_ink` onto both DB (`p_rec["linh_thach"]`) and live (`player.linh_thach`) purse, unflags/re-merges `reserved_items`, sets `sealing_job = null`, `0` `Sealing Exhaustion` | Elapsed seasons stand; ink & materials restored (`ΔM = 0`) |
| Click `"Manage Combat Pouch →"` link | `MapScreen` + `CharacterWindow` (`WindowHost` Z6, `CombatTab`) | Instant switch (`FullScreenHost` closes, `WindowHost` opens `CombatTab`) | None (read-only navigation) | Lets player immediately slot newly drawn slips or adjust guards / Blind Auto-Arm |
| Click `"Open Inventory →"` link | `MapScreen` + `InventoryWindow` (`WindowHost` Z6, filtered to `Talismans`) | Instant switch | `{filter: "talisman"}` | Lets player inspect stacks, sell surplus, or learn patterns |
| Click `"Open in Wiki →"` inside any `TooltipLayer` | `WikiWindow` overlay (`WindowHost` Z6 / Full-screen modal) | Overlay open (`Esc` returns to `TalismanScreen`) | `{wiki_topic_id}` | Read-only reference |

---

## 5. Layout Specification

### 5.1 Information Hierarchy

1. **First — Active Venue & Eligibility Context (Pinned Header `T1`)**: Where the cultivator is drawing (Cave Abode Spirit-Brush Altar effective level vs. Sect Talisman Hall vs. Portable Field Brush, stating home/sect non-stacking), current Way of Talismans (*Phù Đạo*) level `L` + XP bar, Soul Strength / Water affinity quick readouts, and any active global lock (**Active Sealing Job** banner, **`Sealing Exhaustion`** countdown badge, or **Partitioned `Look-only lock`** badge).
2. **Second — What to Craft & Its Real Cost/Odds (Workspace `T3` + `T4`)**: Left column (`T3`) picks the talisman template (grouped by Slotted Combat / Fight Prep / World & Breakthrough) + tier (`T0..realm_index` for scaled, fixed tier badge for utilities), or Pattern, or Talisman Treasure donor art. Right column (`T4`) immediately displays the deterministic pure-peek **Success `%`**, **Itemized Spirit Ink Cost**, **Structural Mass (`V_struct / V_mat`) + Optional Catalyst (`V_cat`)**, **Expected Batch Yield**, and **Exact Combat/Utility Payload** — with amber `⚠` warnings for surplus non-refund or Origin Market stack splits.
3. **Third — Action Commit & Pouch Context (Footer `T5` + Collapsible Sub-Sections)**: Primary workshop action (`"Set Season Focus: Inscribe Talisman"` or `"Seal Talisman Treasure…"` — always wood/brass inside `TalismanScreen`; cinnabar `#84191B` reserved strictly for Map `End turn` and Z7 `"Confirm Seal"`), compact **Combat Pouch & Utility Summary** bar with one-click cross-links to `CombatTab` and `InventoryWindow`, and expandable **8 R2–R4 Material Sourcing Hints** drawer.
4. **On Demand (Nested `TooltipLayer`)**: Full `Breakdown` step-by-step math (F1 success terms, F2 hyperbolic ink discount & penalties, F3 `U_r[tier]` / `W4_tal` / `L4` / `B4` scaling, F4 `p_keep`, F5 `c_pb` / `M_pb` / `pb_windup` / `qi_cost` / blood-essence risk, F6 XP, F7 piecewise travel cutoffs).

### 5.2 ASCII Wireframe

#### Desktop Base Layout — `1920×1080` (`UiScale 100%–150%`, `1440 px` Centred Wood-Ground Column, Two-Column Parchment Insets)

```text
+------------------------------------------------------------------------------------------------------+
| Z1 TOP BAR (stays visible; resource boxes tooltip-only; Z1a Alert Row centred below when open)       |
+------------------------------------------------------------------------------------------------------+
| [← Back to map]   TALISMAN WORKSHOP                         Way of Talismans: L3 (240/400 XP) [==== ]| T1
| Venue: Cave Abode — Spirit-Brush Altar L2 (+8 success · 5.4% ink · 16.7% +1 yield · non-stacking)    |
| Soul Strength 70 · Water 40 · Fire 60 · Calligrapher (+1 yield, 50% fail refund) · [🔒 Look-Only]    |
+------------------------------------------------------------------------------------------------------+
| [● Draw Talismans]             [ Patterns (4/12) ]                   [🔒 Seal Talisman Treasure]     | T2
| Category: (All) (Slotted Combat) (Fight Prep) (World & Breakthrough)   [Search templates…    ] Ctrl+F|
+---------------------------------------------------+--------------------------------------------------+
| T3: TEMPLATES & TIER (scrolls vertically)         | T4: WORKBENCH PREVIEW & INPUTS (scrolls)         |
| +-----------------------------------------------+ | +----------------------------------------------+ |
| | SLOTTED COMBAT                                | | | [56px] Fireball Talisman                     | |
| | > [56px] Fireball Talisman    T1 · Hạ · ×12   | | | Tier Selector: [T0] [● T1] [T2🔒] [T3🔒]     | |
| |   [56px] Diamond-Body Talis.  T1 · Hạ · ×6    | | | Scaled (tier ≤ realm) · Fire · 0 Qi          | |
| |   [56px] Clear-Mind Talisman  T1 · Hạ · ×3    | | +----------------------------------------------+ |
| +-----------------------------------------------+ | +----------------------------------------------+ |
| | FIGHT-START PREP (OPT-IN OFF BY DEFAULT)      | | | MATERIALS & CATALYST  [Smart Default] [Pick…]| |
| |   [56px] Raging Flame Prep    T1 · Hạ · ×3    | | | Structural Mass (min R2): 60 / 55 LT  [OK]   | |
| |   [56px] Dark-Shield Prep     T1 · Hạ · ×0    | | |   [56px] Red Copper (Fire, R2) ×2  (60 LT)   | |
| |   [56px] Iron-Bone Body Prep  T1 · Hạ · ×0    | | | Elemental Catalyst (Fire): Satisfied by sub. | |
| +-----------------------------------------------+ | | ⚠ Surplus 5 LT material value not refunded.  | |
| | WORLD & BREAKTHROUGH (FIXED TIER · NO REALM)  | | | ⚠ Origin split: output inherits East Market. | |
| |   [56px] Swift-Step Talisman  T1 · Hạ · ×3    | | | [▸ Where to source R2–R4 materials (8)]      | |
| |   [56px] Concealment Talisman T1 · Hạ · ×2    | | +----------------------------------------------+ |
| |   [56px] Earth-Shrinking      T2 · 🔒 Pattern | | +----------------------------------------------+ |
| |   [56px] Realm-Breaking       T2 · Trung · ×1 | | | PRE-DRAW PREVIEW (PURE PEEK · BREAKDOWNS)    | |
| +-----------------------------------------------+ | | Success Chance:   80.7% (underline → Breakdown)| |
| | COMBAT POUCH & UTILITY SNAPSHOT               | | | Spirit Ink Cost:  80 LT (base 90, -12.1% cut)  | |
| | Slotted: Fireball ×12 (3/fight) · Ward ×6     | | | Expected Yield:   6 + 1 Calligrapher (+16.7%)| |
| | Phù Bảo: None slotted · Travel: Conceal ×2    | | | Combat Payload:   41.21 Fire · 3.0s · 0 Qi     | |
| | [Manage Combat Pouch ›]  [Open Inventory ›]   | | | Mastery Gain:     +50 XP (+25 XP on fail)      | |
| +-----------------------------------------------+ | +----------------------------------------------+ |
|                                               ▾   |                                              ▾   |
+---------------------------------------------------+--------------------------------------------------+
| [ Reply Strip: e.g. "Season focus updated" / Refusal Note beside button (auto-dismiss 2.0 s) ]       | T5
| Season Cost: 1 Season · Purse: 1,240 → 1,160 LT          [ Set Season Focus: Inscribe Talisman ]     |
+------------------------------------------------------------------------------------------------------+
  ● = Primary focus element on open (active template row or first interactive tab/control).
  Runtime locale rule: tabs, headings, and item labels render ONE active locale at a time via loc.t()
  (e.g., "Draw Talismans" in EN or "Họa Phù" in VI — never combined EN+HV on the same runtime control).
  Fixture math verified against talismans.md F1/F2: L3 + Soul 70 + Water 40 + Fire 60 + Altar L2 (+8)
  on T1 Fireball = 80.7%; Altar L2 standalone ink cut = 5.4% (0.50*0.06/0.56); Water 40 + Altar L2
  combined d_raw 0.16 = -12.1% cut → ceil(90 * 0.8788 - 1e-6) = 80 LT (purse 1,240 → 1,160 LT).
  All buttons inside TalismanScreen use wood (#2A1A12) + brass rim (#C9A25A); cinnabar (#84191B) is
  strictly reserved for Map "End turn" and Z7 Decision Window "Confirm Seal" (art-bible.md §4:182).
```

#### Tab 2 Variant — `Patterns` (*Phù Lục Đồ* — Known, In-Bag, & Codex-Only Rare Patterns)

```text
+---------------------------------------------------+--------------------------------------------------+
| T3: RARE TALISMAN PATTERNS (FILTERABLE LIST)      | T4: PATTERN DETAILS & SOURCING (PURE PEEK)       |
| Filter: (All) (Known) (In Bag) (Codex Only)       | +----------------------------------------------+ |
| +-----------------------------------------------+ | | [56px] Earth-Shrinking Talisman Pattern      | |
| | > [56px] Earth-Shrinking      T2 · R3 [In Bag]| | | Status: In Bag (1× scroll) · World Utility   | |
| |   [56px] Ancient Seal Scroll  T2 · R4 [Known] | | | Tier: Fixed T2 (No Realm Gate) · Earth       | |
| |   [56px] Grand Seal Scroll    T3 · R5 [Codex] | | | Mastery Req: Way of Talismans L4             | |
| |   [56px] Nine-Heavens Ward    T3 · R4 [Known] | | +----------------------------------------------+ |
| +-----------------------------------------------+ | +----------------------------------------------+ |
| | Badges: [Known] (jade/paper) · [In Bag]       | | | PAYLOAD & CRAFTING PREVIEW                   | |
| | (brass/wood or amber) · [Codex Only] (muted)  | | | Payload: +100 travel speed (first 2.0 seasons| |
| |                                               | | |          non-teleport; piecewise cutoff)     | |
| |                                               | | | Inputs:  V_mat 300 LT (min R3) + Earth cat.  | |
| |                                               | | | Sourcing: Sect halls, ruins, auctions, events| |
| +-----------------------------------------------+ | +----------------------------------------------+ |
|                                               ▾   |                                              ▾   |
+---------------------------------------------------+--------------------------------------------------+
| T5 Footer (context-sensitive primary action for selected pattern):                                   |
|  • status == "in_bag":     [ Learn Pattern (0 Seasons) ]  (🔒 disabled under Look-only lock)         |
|  • status == "known":      [ Open in Draw / Seal Tab › ]  (jumps to Tab 1 or Tab 3 preselected)      |
|  • status == "codex_only": [ Locked: Acquire pattern scroll in sect halls, ruins, or events ]        |
+------------------------------------------------------------------------------------------------------+
```

#### Tab 3 Variant — `Seal Talisman Treasure` (*Phong Phù Bảo* — Unlocked Core Formation+ & Active `sealing_job` Overlay)

```text
+---------------------------------------------------+--------------------------------------------------+
| T3: SEALABLE DIRECT-HIT ARTS (WHITELISTED)        | T4: PHÙ BẢO SEALING PREVIEW (NON-MERGING 3/3)    |
| Pattern: Ancient Seal Scroll (T2, Known)          | +----------------------------------------------+ |
| +-----------------------------------------------+ | | [56px] Sealed Art: Crimson Sword Flash (Fire)| |
| | > [48px] Crimson Sword Flash  Fire · c_pb 3.68| | | Tier Selector: [● T2 (2s)] [T3 (3s)] [T4 (4s)]| |
| |   [48px] Azure Gale Pierce    Metal · c_pb 3.3| | | Charges: ● ● ○ (3/3 max · 1/fight · no keep) | |
| |   [48px] Iron Palm Strike     Phys · c_pb 3.15| | | Sealer Mastery Bonus: +18 L4 (live at Drawn) | |
| +-----------------------------------------------+ | | Compressed Coef: c_pb 3.675 · Direct hit only| |
| | EXCLUDED ARTS (EXPANDABLE REASON LIST)        | | | Duration: 2 Seasons · Exhaustion: 4s/2s (-30%)| |
| | [▸ 4 arts ineligible: DoT/Soul/Ward/BodyCost] | | +----------------------------------------------+ |
| +-----------------------------------------------+ | +----------------------------------------------+ |
|                                                   | | MATERIALS & INK TO ESCROW (ink_cut-EXEMPT)   | |
| [ACTIVE SEALING JOB STATE (replaces T3+T4 when    | | [Smart Default]  [Pick Manually…]            | |
|  sealing_job != null):]                           | | Structural (min R3): 1,200 / 1,200 LT [OK]   | |
| +-----------------------------------------------+ | |   [56px] Dark-Yellow Stone (R3) ×20 (1,200)  | |
| | SEALING IN PROGRESS — Season 1 of 2 remaining | | | Elemental Catalyst (Fire): [56px] Red Copper | |
| | Sealed Art: Crimson Sword Flash (T2 · Fire)   | | | Spirit Ink to Escrow: 7,875 LT (1.25×, 0 cut)| |
| | Escrowed Ink: 7,875 LT (restored onto DB &    | | | ⚠ Surplus material value is not refunded.    | |
| |   live purse on Cancel or Death pre-estate)   | | | ⚠ Origin split: output inherits East Market. | |
| | Reserved Items: 20× Dark-Yellow Stone (🔒)    | | | ⚠ Single-city R4 shelves cap at 6,000 LT.    | |
| | Pending Resolution: No (Save/Reload safe)     | | | [▸ Where to source R2–R4 materials (8)]      | |
| | [ Cancel Sealing (Restore Ink & Mats) ]       | | +----------------------------------------------+ |
| +-----------------------------------------------+ | +----------------------------------------------+ |
|                                                   | | CROSS-REALM RISK PREVIEW (gap ≥ 1)           | |
|                                                   | | Same-realm: 0 Qi, 0s windup · Ready CD: 2.5s | |
|                                                   | | Cross-realm: Windup 0.5+0.75×gap · Qi 12%/gap| |
|                                                   | | Blood-Essence: 50% shortfall as HP (full gate)| |
|                                                   | | Default Safety Latch: SAFE (Foreseen/Ambush) | |
|                                                   | +----------------------------------------------+ |
|                                                   | Footer T5: [ Seal Talisman Treasure… ]           |
|                                                   | (disabled: "Sealing Exhaustion — N seasons       |
|                                                   |  remaining" or "Requires at least 50% of the     |
|                                                   |  season remaining (currently X%)")               |
+---------------------------------------------------+--------------------------------------------------+
```

#### Z7 Decision Window Modal — `Confirm Seal` (`hud.md:633–635`, `talismans.md:640`)

```text
                   ╔════════════════════════════════════════════════════════╗
                   ║   SEAL TALISMAN TREASURE — CONFIRM                     ║
                   ╠════════════════════════════════════════════════════════╣
                   ║ REQUIREMENTS                                           ║
                   ║  ✓ Core Formation (T2) · ✓ Way of Talismans L6 (≥ L5)  ║
                   ║  ✓ Pattern Known · ✓ No Sealing Exhaustion             ║
                   ║  ✓ Season Time Remaining: 100% (≥ 50% required)        ║
                   ║                                                        ║
                   ║ COMMITMENT & BEFORE → AFTER                            ║
                   ║  Duration:     2 Seasons (stepped live in Z5)          ║
                   ║  Age/Lifespan: 84 → 84.5 / 240 y (or "ends in year N") ║
                   ║  Spirit Stones: 10,000 → 2,125 LT (7,875 escrowed)     ║
                   ║  Materials:    20× Dark-Yellow Stone split to reserved ║
                   ║                                                        ║
                   ║ EXPECTED OUTCOME (LIVE STATS AT COMPLETION)            ║
                   ║  Draw Odds: 70.1% · Sealer Mastery Bonus: +18 L4       ║
                   ║  On Success: 1× Crimson Sword Seal (T2, R4, 3/3) +150XP║
                   ║  On Fail: Mats lost, 3,938 LT burned (Callig.) · +75 XP║
                   ║                                                        ║
                   ║ WORST RISK BAND & EXHAUSTION                           ║
                   ║  ⚠ Sealing Exhaustion: -30% cultivation speed &        ║
                   ║    sealing locked for 4 seasons (success) / 2 (fail).  ║
                   ║  ⚠ Materials & ink_net lost on failure; Cancel or      ║
                   ║    Death restores reserved_ink onto DB & live purse    ║
                   ║    and unflags/re-merges reserved_items before estate. ║
                   ║                                                        ║
                   ║ WHAT STOPS IT (7 BOUNDARY TRIGGERS)                    ║
                   ║  Blocking event, fight, breakthrough, bottleneck,      ║
                   ║  lifespan warning, death, health < 50%, or Stop (Esc). ║
                   ╠════════════════════════════════════════════════════════╣
                   ║            [ Cancel (Esc) ]    [[ Confirm Seal ]]      ║ ← Cinnabar #84191B
                   ╚════════════════════════════════════════════════════════╝
```

### 5.3 Compact Layout & `UiScale` Rules (`1280×720` Floor)

- **Dynamic Scaling (`hud.md:761–781`, `UiScale`)**: Layout area never drops below `1280×720` layout pixels. `UiScale` supports `75%–150%` (`100%` max at `1280×720`, `150%` max at `1920×1080` and higher). Text floors (**`16 px`** body / **`14 px`** tooltip detail) hold at `100%` and above; a smaller window triggers the compact layout rather than shrinking text.
- **Compact Breakpoint (`layout_width < 1500 px`, e.g., `1280×720` at `100%` or `1920×1080` at `150%`)**:
  - The `1440 px` column fills viewport width minus `2 × 16 px` `edge_margin` (`1248 px` at `1280×720`).
  - `T3` (Templates / Arts) and `T4` (Workbench Preview & Materials) **stack vertically into one scrolling column** (`T4` Preview & Materials pinned immediately below the selected template selector, or collapsible template drawer above `T4` so the active selection + preview remain reachable without horizontal scroll).
  - Horizontal scroll is **never shown** (`interaction-patterns.md:699`).
  - Header `T1` wraps Venue + Mastery onto two compact lines; category chips wrap cleanly into two rows; Tab labels remain full-word within `+40%` expansion budget (icon + text).
  - Minimum hit targets: **`36×36 px` (`40×40 px` preferred)** for every button, chip, tab, and slot picker inside `TalismanScreen` and `WindowHost` panels; **`32×32 px`** for Fight Screen nodes and status chips (`talismans.md:657`, `fight-screen.md:122`).

### 5.4 Layout Zones

| Zone Name | Description | Approximate Size (`1920×1080` / `1280×720`) | Scrollable? | Overflow Behavior |
|---|---|---|---|---|
| `Z1` / `Z1a` (Shared HUD) | Global top bar (tooltip-only on full screens) + centred alert row | `100% × 56 px` (`+ 44 px` Z1a if open) | No | Per `hud.md` compact drop order |
| `T1` Workshop Header & Venue Banner | `← Back to map`, title, Way of Talismans `L` + XP bar, active venue bonuses (Altar vs. Hall vs. Portable, non-stacking note), Soul Strength / Water / Calligrapher chips, lock badges | `1440 px × 104 px` / `100% × 124 px` | No (sticky) | Wraps venue perks cleanly; never clips |
| `T2` Tab Bar & Filter Strip | 3 tabs (`Draw Talismans`, `Patterns`, `Seal Talisman Treasure` [always focusable]), category chips, IME-safe `Ctrl+F` search box | `1440 px × 84 px` / `100% × 104 px` | No (sticky) | Chips wrap to 2nd row on compact; horizontal scroll off |
| `T3` Left Selection Column | Grouped template list (Tab 1), known/Codex pattern grid (Tab 2), or whitelisted direct-hit art list + excluded-arts disclosure (Tab 3), plus Combat Pouch & Utility Snapshot card | `48% × ~620 px` / `100%` stacked | Yes (vertical only, `▾` fade cue) | Vertical scroll; long names wrap to 2 lines then `…` with full tooltip |
| `T4` Right Workbench & Preview Column | Selected item header + Tier selector (`T0..T4`), Material/Catalyst slot picker + inline Chooser + 8 R2–R4 Sourcing Hints drawer, amber `⚠` notices, Pure-Peek `Breakdown` preview card (or Active Sealing Job panel) | `52% × ~620 px` / `100%` stacked | Yes (vertical only, `▾` fade cue) | Vertical scroll; numbers never truncate; labels wrap |
| `T5` Pinned Footer & Reply Strip | Reply Strip (up to 3 wrapped lines), inline Refusal Note, Season & Purse `before → after` readout, primary workshop action button (wood/brass) | `1440 px × 76 px` / `100% × 88 px` | No (pinned) | Footer wraps action summary above button if > 40% locale expansion |
| `Z7` Decision Window (`Confirm Seal`) | Modal confirmation before `multi_begin("seal_phu_bao")` | `min 520 px, max 40% width × fit height` | Body scrolls; buttons pinned | Scrolls inside viewport minus Z1/Z1a/edge margins |

### 5.5 Component Inventory

`TalismanScreen` implements `Window sizes` (`FullScreenHost` `1440 px` centred wood-ground column stacking to `1` column below `1500 px`), `Sticky header and pinned action bar` (`T1`/`T2` sticky header, `T5` pinned footer action bar, scrolling `T3`/`T4` body), and `Section jumps` (`T3`/`T4` section headings as `Tab`/`Home`/`End` jump targets).

| Component Name | Type | Zone | Content / Purpose | Interactive? | Pattern Reference (`interaction-patterns.md`) |
|---|---|---|---|---|---|
| Back to Map Button | Wood/brass button (`hud.md` el. 26) | `T1` | `"← Back to map"` (or `"← Back to Abode"` / `"← Back to Inventory"`) | Yes (Click / `Esc` / Pad `B`) | `Window sizes` (`Full screen`), `Sticky header and pinned action bar` |
| Location Venue Banner | Parchment inset strip | `T1` | Active venue (`Cave Abode: Spirit-Brush Altar L<n>` / `Sect Seat: Talisman Hall L<n>` / `Portable Brush`), exact bonuses, non-stacking rule | Tooltip (`Breakdown` of venue bonus) | `Wood ground and parchment inset`, `Nested lockable tooltip`, `Sticky header and pinned action bar` |
| Mastery & Affinity Strip | `Icon tile` / `Stat bar` row | `T1` | Way of Talismans `L0–L9` + XP progress bar, Soul Strength, Water purity, `Calligrapher` badge (when held), `Sealing Exhaustion` pill (when active) | Focusable; `Q`/`F2`/Hover opens `Breakdown` | `Stat bar`, `Icon tile`, `Status chip`, `Breakdown` |
| Workshop Tab Bar | 3 toggle buttons | `T2` | `Draw Talismans`, `Patterns (n/m)`, `Seal Talisman Treasure` (**always visible, focusable, selectable** — shows `🔒` when below Core Formation) | Yes (Click / `Ctrl+Tab` / Pad `LT`/`RT`) | `Tab bar` + **NEW PROPOSAL: `NP-2` Locked Preview Tab** (§15) |
| Category / Status Filter Chips & Search | Toggle chips + `LineEdit` | `T2` | Tab 1: `All`, `Slotted Combat`, `Fight Prep`, `World & Breakthrough`; Tab 2: `All`, `Known`, `In Bag`, `Codex Only`; diacritic-folded search (`TextNorm.fold()`) with live match count | Yes (`Ctrl+F`, IME-safe) | `Searchable list` |
| Template / Pattern / Art Row Card | Button row with `56 px` tile | `T3` | `56 px` rarity-framed painted icon (`LinkStyle.style_of("item", r, "wood")` frame on `#1B120C`; `PlaceholderArt` if missing), localized name, tier/rarity word, owned count `×N` (`16 px` outlined), Tab 2 status badge (`"Known"` / `"In Bag"` / `"Codex Only"`), or lock badge (`🔒`) if gated | Yes (Click / Enter / `Q` item tooltip) | `Rarity-framed item tile`, `Item tooltip`, `Searchable list`, `Section jumps` |
| Combat Pouch & Utility Snapshot | Parchment inset card | `T3` bottom | Live summary of slotted combat talismans (`Owned / Per-Fight Cap`), slotted *Phù Bảo* (`● ● ○` + `2/3` charges), held Travel/Breakthrough utilities, and `TextButton` links (`Manage Combat Pouch ›`, `Open Inventory ›`) | Yes (Links navigate; tiles open tooltips) | `Wood ground and parchment inset`, `Link styles`, `Section jumps` |
| Tier Selector Bar | Toggle button group | `T4` | `T0`–`T4` buttons for scaled templates (`tier > realm_index` or `L < min_level` disabled with `🔒` + reason tooltip); `T2 (2s)` / `T3 (3s)` / `T4 (4s)` on Tab 3; fixed badge (`Fixed T1` / `Fixed T2 — No Realm Gate`) for utilities | Yes (Click / Arrow / Enter) | `Searchable list` (toggle filter chips) / `Segmented selector` |
| Material & Catalyst Slot Picker | Parchment inset + progress bar | `T4` (Tab 1 & Tab 3) | Shows `V_struct / V_mat` progress (`min_rarity` label), selected substrate stack tiles (`56 px`), single elemental catalyst slot (`V_cat` — Satisfied by Substrate / Material Catalyst / Cheapest Herb Catalyst / Missing; matches `sealed_art.element` on Tab 3), `[Smart Default]` reset button, `[Pick Manually…]` click-to-assign chooser | Yes (Click-to-assign; never drag-only) | `Inline chooser`, `Rarity-framed item tile`, **NEW PROPOSAL: `NP-1` Multi-Material Substrate & Catalyst Slot Picker** (§15) |
| Pattern Details & Sourcing Card | Parchment inset card | `T4` (Tab 2) | Displays selected pattern's status (`"Known"` / `"In Bag"` / `"Codex Only"`), template category, fixed/scaled tier & mastery requirement, combat/utility payload summary, material tier, and discovery/sourcing locations | Tooltip (`Item tooltip` & `Link styles` terms) | `Wood ground and parchment inset`, `Item tooltip`, `Section jumps` |
| 8 R2–R4 Material Sourcing Hints | Collapsible disclosure drawer | `T4` (Tab 1 & Tab 3) | Expandable reference listing all 8 R2–R4 prerequisite materials (`yeu_dan`, `han_ngoc`, `xich_dong`, `linh_moc_tam`, `huyen_hoang_thach`, `dia_hoa_tinh`, `loi_kich_moc`, `tu_kim_sa`), rarity, element, base value, biome/market sourcing hints, `linh_thach_khoang` exclusion, and R4 `6,000` LT single-city shelf-cap notice | Yes (Enter / Click toggles drawer; items tooltipable) | `Wood ground and parchment inset`, `Link styles` |
| Warning Banners (Surplus / Origin Split / Shelf Cap / `< 50%` Season) | Persistent amber alert strips | `T4` / `T5` | `#6E4600` on parchment (`#E0A040` on rosewood) paired with `⚠` triangle glyph for: surplus `V_struct` non-refund, manual Origin Market stack-split change, R4 multi-market sourcing, and `focus_yield_share < 0.50` notice (`"Requires at least 50% of the season remaining (currently X%)"`) | Focusable for screen reader; tooltip explains rule | **NEW PROPOSAL: `NP-5` Inline Warning Banner** (§15) |
| Pure-Peek Preview & `Breakdown` Card | Parchment inset table | `T4` | Underlined bold figures for **Success `%`** (F1), **Spirit Ink Cost** (F2/F5), **Expected Yield** (F2), **Combat/Utility Payload** (F3/F5/F7), **Mastery XP** (F6); for Tab 3 adds **Sealer Mastery Bonus** (`sealed_l4_pts`), **3-charge `● ● ○` readout**, **Sealing Exhaustion**, and **`gap ≥ 1` `pb_windup` / `qi_cost` / Blood-Essence risk** | Hover / `Q` / `F2` / Pad `Y` opens structured `Breakdown` | `Breakdown`, `Nested lockable tooltip`, `Link styles`, `Section jumps` |
| Active Sealing Job Panel | Parchment inset status card | `T3` + `T4` (Tab 3 when `sealing_job != null`) | Persisted 8-field `sealing_job` progress (`Season X of Y`, `pending_resolution` status), **`reserved_ink` escrow chip** (restored onto both DB `p_rec["linh_thach"]` and live `player.linh_thach` purse on Cancel or Death prior to estate settlement), split **`reserved_items`** (`🔒 Reserved — unsellable`, unflagged/re-merged prior to estate settlement), Save/Reload safe badge, `[Cancel Sealing]` (`Confirm in place`) | Yes (`Cancel Sealing` → Confirm/Cancel) | `Stat bar`, `Confirm in place`, **NEW PROPOSAL: `NP-3b` Escrow Chip** (§15) |
| Reply Strip & Refusal Note | Pinned feedback bar | `T5` | Up to 3 wrapped lines of action confirmation or `2.0 s` refusal reason beside disabled/refused button | Dismiss button (`Reply strip`) | `Reply strip`, `Refusal note`, `Sticky header and pinned action bar` |
| Workshop Primary Action Button | Wood/brass button | `T5` | Tab 1: `"Set Season Focus: Inscribe Talisman"` (calls UI-owned `TurnController.choose_draw_talisman(params)` with zero `GameSession` write on click and returns to Map with Z5 armed); Tab 2: `"Learn Pattern (0 Seasons)"` for `"in_bag"` (`🔒` under `Look-only lock`), `"Open in Draw / Seal Tab ›"` for `"known"`, or disabled discovery hint for `"codex_only"`; Tab 3: `"Seal Talisman Treasure…"` (opens Z7 Decision Window). Tab 1 & Tab 3 both disable with `🔒` + exact reason on `Look-only lock` (`pending_blocker().kind != "none"`), shortage, active `sealing_job`, exhaustion (Tab 3), or `focus_yield_share < 0.50` (`time-and-turn.md:200` Rule 9 Group 3) | Yes (Click / Enter / Pad `A`) | `Look-only lock`, `Refusal note`, `Sticky header and pinned action bar` |
| Z7 Decision Window (`Confirm Seal`) | Modal `CentreWindow` | `Z7` | Requirements, `before → after` (stones, `reserved_ink`, `reserved_items`, age/lifespan), expected outcome (incl. success & fail XP), worst risk band (`Sealing Exhaustion`), 7 stop triggers, `[Cancel]` (wood/brass) + **`[[Confirm Seal]]` (cinnabar `#84191B` + bone `#E8D9B5`)** | Yes (Modal focus trap) | `Decision window`, `Centre window`, `Window sizes` |

**Primary focus element on open**:
- Tab 1 (`Draw Talismans`): First interactive template row in `T3` (or the pre-selected template row when deep-linked from `InventoryWindow` / Focus Comparison).
- Tab 2 (`Patterns`): Search field if patterns exist; `"Open in Codex / Wiki"` hint or Back button if empty.
- Tab 3 (`Seal Talisman Treasure`): First whitelisted art row (if unlocked & idle), `"Cancel Sealing"` button (if `sealing_job != null`), or Unlock Requirements summary heading (if locked preview below Core Formation).

### 5.6 8 R2–R4 Prerequisite Materials Sourcing Hints Reference (`assets/data/items_materials.json`)

Displayed in the collapsible `T4` Sourcing Hints drawer and surfaced automatically inside missing-material refusal tooltips (`linh_thach_khoang` is explicitly flagged as **excluded from talisman drawing**):

| Material (English / Hán-Việt) | ID | Rarity | Element | Base Value | Eligible Tiers (Substrate / Catalyst) | Sourcing Hint Shown in UI |
|---|---|---|---|---|---|---|
| Demon Beast Core (*Yêu Đan*) | `yeu_dan` | R2 (*Hạ*) | Neutral | `40 LT` | T0–T1 substrate | Demon-beast hunts & regional markets |
| Cold Jade (*Hàn Ngọc*) | `han_ngoc` | R2 (*Hạ*) | Water (*Thủy*) | `35 LT` | T0–T1 substrate; T2–T4 Water catalyst | Cold springs, northern water markets & mineral mines |
| Red Copper (*Xích Đồng*) | `xich_dong` | R2 (*Hạ*) | Fire (*Hỏa*) | `30 LT` | T0–T1 substrate; T2–T4 Fire catalyst | Fire veins, southern mines & regional markets |
| Spirit-Tree Heartwood (*Linh Mộc Tâm*) | `linh_moc_tam` | R3 (*Trung*) | Wood (*Mộc*) | `50 LT` | T0–T2 substrate; T3–T4 Wood catalyst | Ancient spirit forests & wood-specialty markets |
| Dark-Yellow Formation Stone (*Huyền Hoàng Thạch*) | `huyen_hoang_thach` | R3 (*Trung*) | Earth (*Thổ*) | `60 LT` | T0–T2 substrate; T3–T4 Earth catalyst | Mountain earth veins & earth-region markets |
| Earth-Fire Essence (*Địa Hỏa Tinh*) | `dia_hoa_tinh` | R3 (*Trung*) | Fire (*Hỏa*) | `80 LT` | T0–T2 substrate; T3–T4 Fire catalyst | Lava vents & fire-region trade stalls |
| Lightning-Struck Wood (*Lôi Kích Mộc*) | `loi_kich_moc` | R4 (*Thượng*) | Wood (*Mộc*) | `120 LT` | T0–T4 substrate (T3/T4 & *Phù Bảo* anchor) | Thunder-struck groves, rare R4 city shelves & sect drops *(single-city R4 shelf caps at 6,000 LT)* |
| Purple-Gold Sand (*Tử Kim Sa*) | `tu_kim_sa` | R4 (*Thượng*) | Metal (*Kim*) | `180 LT` | T0–T4 substrate (T3/T4 & *Phù Bảo* anchor) | Salt flats & deserts over ore veins, rare R4 city shelves & sect trade *(single-city R4 shelf caps at 6,000 LT)* |

### 5.7 Cross-Screen Talisman Touchpoints Contract (`talismans.md:642–658`)

Every surface outside `TalismanScreen` that displays or toggles talismans obeys these exact UX rules so the entire talisman loop is unified:

| Surface | Host | Talisman Controls, Tile Grammar & Readouts |
|---|---|---|
| **`CombatTab` (Combat Pouch & Loadout)** | `CharacterWindow` (`WindowHost` Z6, docked onto `diagram-editor.md` `C1–C5`) | Keeps `C2` Board (`~52%`) uncrushed at `1280×720`. Docks a compact horizontal **Dedicated Talisman Slots (`free_slots[talisman]`)** sub-row under Plain Slots marked `"Outside Formation"`. `C3` Arts (`~26%`) lists arts, slotted combat talismans (unique template, `tier ≤ realm_index`, `0` spiritual power), and at most `1` *Phù Bảo* as click-to-assign cards (never drag-only). Collapsible lower **Guard & *Phù Bảo* Inspector** shows: `Owned / Per-Fight Cap` (`3 + talisman_stock`), 6 guard presets (*Emergency — Own Health ≤ 50%*, *Desperate — Own Health ≤ 30%*, *Low Power — Own Spiritual Power ≤ 50%*, *Ward — Own Health ≤ 60%*, *Finisher — Foe Health ≤ 35%*, *Opener — Fight Time ≥ 0 s*) + custom guard editor, *Phù Bảo* **`● ● ○` + `2/3`** charge pips, `gap ≥ 1` **`pb_windup`**, **`qi_cost`**, and **blood-essence HP cost/risk (`50%` shortfall, full-affordability gate)**, persistent **Blind-Fight Auto-Arm** toggle (default `ON`) with 1-line helper `"Applies to Blind fights only; Foreseen & Ambush fights always start SAFE on Fight Preparation."`, and amber `⚠` warning banner (`#6E4600` on parchment / `#E0A040` on rosewood) if *Phù Bảo* has no guard or an always-true/trivial guard (`Fight Time ≥ 0 s`, `Own Health ≤ 100%`, `Foe Health ≤ 100%`). Locked under `Look-only lock` during blocking events. |
| **Fight Preparation** | Pre-fight overlay (`FullScreenHost` — Foreseen & Ambush only; **ALLOWED** during blocking event) | 1 Offense Prep + 1 Defense Prep pickers (**OFF by default**), showing canonical scope tags & `L4` / `W4_shield` / `B4` gain (`huyen_thuan_phu` disabled with reason tooltip when no shield-payload ward such as `kim_cuong` is slotted; `Common Ward` does not qualify). Per-fight ***Phù Bảo* Safety Latch** toggle (**`NP-3a`**, **defaults `SAFE`**, flip to `ARMED` — `"Break Safety Latch"`), explicitly disclosing `pb_windup`, `qi_cost`, and blood-essence HP cost/risk (`50%` shortfall, waits cleanly if unaffordable) whenever `gap ≥ 1`. Skipped completely in Blind fights. |
| **Fight Screen & Post-Fight Summary** | `FullScreenHost` (`fight-screen.md`) | **Combat Tile Grammar**: whole-tile element hue (`#1E2227` frame); elementless `kim_cuong` uses Physical bone-grey `#BFB39A` inside chamfered double-line Ward frame + stacked-bar shield badge; `than_hanh` uses antique bronze `#B08D57` + top-left diamond utility mark; *Phù Bảo* uses strictly **interior-only monochrome** hanging imperial-seal banner + embossed crest (zero border protrusion, `0`-alpha border, NO cinnabar second colour on Combat tiles). In-fight corner numeral badges (`11 px` min Literata tabular on `#0B0D10` plate, `≤ 30%` tile area — NO `● ● ○` pips on small tiles). Formation nodes render inside bronze ring and dim to `"empty"` when unarmed (`SAFE`/`blind_auto_arm == false`) or exhausted. Header Blind badge ≤ 24 chars (`"Blind · Prep OFF"`); Combat Log opening line prints full Blind notice. Live playback shows: (1) **`STATUS`-row `pb_windup` progress bar** + remaining seconds + hover cost/interrupt tooltip; (2) **Combat Log** lines for channel start (`qi_paid`, `hp_blood`) and mid-channel interrupt (`qi_paid`/`hp_blood` unrefunded, `pb_ready_cd` reset); (3) **labelled floating `"-N Blood-Essence"`** over health bar. **Heavenly Tribulation (`#22`) Multi-Wave Tracking**: wave header & loadout tiles display live `run_remaining[slot]` and **`run_pb_charges`** (remaining *Phù Bảo* charges across the multi-wave run; `1`/wave max while `ARMED`; deducted strictly before `_end_life()` / `items_on_death` on death so spent charges never falsely persist). Post-Fight **`Talismans Used`** summary lists slips fired, preserved by `p_keep`, *Phù Bảo* charges (`3/3 → 2/3`), `Blood-Essence paid: N HP` (when `> 0`), burn-to-ash alert at `0/3`, and all 8 exact non-fire reasons: **`Safety Latch SAFE`**, **`Blind Auto-Arm OFF`**, **`Readiness timer not elapsed`**, **`Guard not met`**, **`Blocked by Curse (Silence / Charmed / Sleep)`**, **`Insufficient Spiritual Power / Health for Blood-Essence`**, **`Interrupted during windup`**, and **`Stock exhausted`**. |
| **`InventoryWindow`** | `WindowHost` (Z6, `inventory.md`) | Parchment inset for **Talismans (*Phù Lục*)** with `64 px` rarity-framed tiles on `116×132` cards, `16 px` outlined `×N` badge (and **`2/3` numeral only** on *Phù Bảo* cards — NO `● ● ○` pips on cards; **`● ● ○` + `2/3`** appears in `Selected` side pane only). Empty states match `inventory.md:107, 144` verbatim (`"none"` / `"You carry nothing yet."`). `"Open Workshop"` button in section header & `Selected` pane opens `TalismanScreen`. `talisman_pattern` items live in Talismans inset with 0-season `Learn Pattern` verb (`🔒` during blocking events; `"Known"` greyed badge if already learned). Status badges name exact role (`Slotted in Combat`, `Unslotted — Slot in Combat Tab`, `Slotted in Combat (Safety Latch)`, `Fight Prep (Opt-In)`, `Breakthrough (Toggle in Preview)`, `World Utility (Opt-In)` — **never** `"used automatically"`). Reserved sealing items display `🔒 Reserved (Sealing)` and refuse `Sell`. |
| **Breakthrough Preview** | `WindowHost` (Z6) | Locked Realm-Breaking Talisman (`pha_canh`) toggle **ON by default** on realm step's first pill attempt (player may opt OFF; `+5 pp`, pill-only, `1/step` step-lock badge once used even if kept by `p_keep`). Read-only viewing stays open during blocking events while triggering breakthrough and toggling `pha_canh` lock under `Look-only lock`. |
| **Travel Focus Comparison & Event Cards** | `CentreWindow` (Z7) | Travel Focus Comparison hosts opt-in (**OFF by default**) toggles for Concealment (`an_than`, `0.50×` hazard, first `3` stretches) and Earth-Shrinking (`suc_dia`, `+100` `tsp`, first `2.0` seasons non-teleport only — disabled on Teleport Arrays) with live route time/hazard preview, combined application order note (`suc_dia` first, then `an_than`), and amber `⚠` **cap-truncation warnings** when trip exceeds `2.0` boosted seasons or `3` stretches. **In-context Event Card** toggles (Swift-Step `+20` flee, Concealment `+25` hide/sneak) remain **explicitly ALLOWED** during a blocking event. |
| **Z5 Multi-Season Sealing Progress** | HUD Z5 (`hud.md` el. 16) | While `seal_phu_bao` runs: `"Sealing Talisman Treasure: season X of Y"` + progress bar + focused **latched Stop** button (`Esc` / Pad `B`, never discarded mid-tick) + `"Inspect Sealing…"` link. At any of the 7 boundary triggers, offers **Continue** (resumes remaining seasons, or resolves `pending_resolution == true` directly into `Drawn` in `0` extra seasons) or **Cancel Sealing** (restores `reserved_ink` + unflags/re-merges `reserved_items`, `0` exhaustion). |

---

## 6. States & Variants

| State / Variant | Trigger | What Changes Visually | What Changes Behaviorally | Timed / Auto-Dismiss? |
|---|---|---|---|---|
| **Populated / Default (Draw Tab)** | Normal open with `sealing_job == null`, `focus_yield_share >= 0.50`, and `pending_blocker().kind == "none"` | Full two-column Rosewood/Parchment workspace as wireframe; smart-default substrates/catalyst pre-filled; pure-peek `Breakdown` metrics active | All workshop selectors, tier toggles, manual pickers, and `"Set Season Focus: Inscribe Talisman"` interactive | None |
| **Active Sealing Job (`Sealing` / Paused / Reloaded)** | `sealing_job != null` (including after Save/Load while paused on a blocking event per `time-and-turn.md` Rules 3 & 7) | Tab 1 & Tab 3 display a pinned top banner `"Sealing in progress: <Art> (T<n>) — N seasons remaining"` (or `"Final tick complete — awaiting resolution"` when `pending_resolution == true`); Tab 3 replaces input pickers with the read-only **Active Sealing Job Panel** showing `reserved_ink` escrow chip (disclosing restoration onto both DB `p_rec["linh_thach"]` and live `player.linh_thach` purse on Cancel or Death prior to estate settlement), `reserved_items` (`🔒 Reserved`), and `[Cancel Sealing]` | Starting a new draw or seal is disabled (`"Finish or cancel active sealing first"`); `Cancel Sealing` arms `Confirm in place` and dispatches `multi_end({cancel_sealing: true})` (or post-reload `cancel_sealing_job()` when `_multi_run` is detached) to restore `reserved_ink` onto DB & live purse and unflag/re-merge `reserved_items` with `0` exhaustion; saving/reloading preserves all 8 fields untouched | None |
| **Loading / Busy (Off-Thread `BackgroundCall`)** | Any `GameSession` action/job (`draw_talisman` on Map `End turn`, `multi_begin`, `multi_end({cancel_sealing: true})`, `cancel_sealing_job`, `learn_talisman_pattern`) running off-thread (`ADR-0006`; previews are synchronous `O(1)` pure reads, never async jobs) | Footer primary button switches to muted outline with `"Resolving…"` (appears after `300 ms` `resolve_notice_delay` to avoid flicker on fast calls); `TooltipLayer.busy.call() == true` (wired to the host's `BackgroundCall` guard `Callable`, `ADR-0005:159`) hides/blocks new tooltips | Zero reads from `GameSession` (`ADR-0006`); all mutating controls inert; navigation `Esc` defers until job completes (except Z5 latched Stop during multi-season run) | Label shows after `300 ms` delay; clears immediately on job return |
| **Search Active / 0 Matches** | Non-empty `T2` search query (`TextNorm.fold()`) across Tab 1 templates, Tab 2 patterns, or Tab 3 whitelisted arts | Live match counter beside search box (`"N matches"` / `"0 matches for '<query>'"`); matching rows highlight in place while non-matching rows dim (maintaining **`>= 4.5:1`** contrast floor on dimmed parchment text); when `0` matches, `T3` displays `"No matches for '<query>'."` + `[Clear search]` button | `Up`/`Down` step matches cleanly; `[Clear search]` or `Esc` (Step 1) clears/blurs query and restores full list without mutating committed selections | None |
| **Empty — No Eligible Materials / Shortfall** | Player lacks `rarity ≥ min_rarity[tier]` materials, elemental catalyst, or spirit ink | `V_struct` bar shows `0 / V_mat` in muted ink with `⚠` icon; missing catalyst slot shows `"Missing <Element> catalyst (material or unplanted herb)"`; Sourcing Hints drawer auto-expands | Primary button switches to disabled flat faint outline (`interaction-patterns.md:734`) with exact shortfall in tooltip & accessible name; clicking triggers `Refusal note` (`2.0 s`) | `Refusal note`: `2,000 ms` (stays in tooltip until state changes) |
| **Empty — No Rare Patterns Known (Tab 2)** | `known_talisman_patterns.is_empty()` and zero Codex-discovered patterns | Parchment inset displays `"No rare talisman patterns learned yet. Discover patterns in sect halls, markets, ruins, or events, then learn them from Inventory (0 seasons)."` + `"Open Inventory ›"` link | Search box disabled (`"No patterns to search"`); `"Open Inventory ›"` link remains focusable | None |
| **Empty — No Whitelisted Sealable Arts (Tab 3 Unlocked)** | Cultivator is Core Formation+ with L5+ and known *Phù Bảo* pattern, but owns zero direct-hit whitelisted `source == "art"` abilities | T3 displays `"No eligible direct-hit combat art learned."` + auto-expanded **Excluded Arts** list explaining why current arts (pure `over_time`, `soul`, `ward`, `heal`, `escape`, `body_cost_share > 0`, etc.) cannot be sealed | `"Seal Talisman Treasure…"` disabled with reason tooltip; player can still inspect rules & tooltips | None |
| **Locked Preview — Tab 3 Below Core Formation** | `realm_index < 2` (Qi Refining / Foundation Establishment) | Tab 3 remains **visible, focusable, and selectable** with `🔒` mark; body displays locked parchment card listing all 3 gates with live `✓` / `✗` checkmarks (`Core Formation Realm`, `Way of Talismans L5`, `Learned Phù Bảo Pattern`) plus read-only preview of how Talisman Treasures work | Primary commit button disabled (`"Requires Core Formation"`); every term tooltip and Wiki link stays live | None |
| **Locked — `Sealing Exhaustion` Active** | Player completed a *Phù Bảo* seal within last `4` (success) or `2` (fail) seasons | T1 header displays `Status chip` `"Sealing Exhaustion: N seasons"` (`-30%` cultivation speed); Z1 cultivation-speed Breakdown also lists `−30% Sealing Exhaustion (N seasons left)`; Tab 3 commit button disabled with exact countdown `"Sealing Exhaustion — N seasons remaining"` | Tab 1 normal drawing remains allowed; Tab 3 sealing disabled until countdown hits `0` | Persists across turns until `0` seasons left (no wall-clock auto-dismiss) |
| **Locked — Insufficient Season Time (`draw_talisman` & `seal_phu_bao`)** | `focus_yield_share < 0.50` after timed free actions this season (`time-and-turn.md:200` Rule 9 Group 3) | Persistent amber `⚠` Inline Warning Banner (`NP-5`) in `T4`/`T5` on **both Tab 1 and Tab 3**: `"Requires at least 50% of the season remaining (currently X%)"` | **BOTH** Tab 1 `"Set Season Focus: Inscribe Talisman"` (surfacing `TurnController.can_do("draw_talisman")` refusal for this season) and Tab 3 `"Seal Talisman Treasure…"` are disabled/refused with exact reason tooltip; browsing and previews remain live | None |
| **Locked — Partitioned `Look-only lock`** | Any non-`"none"` `GameSession.pending_blocker().kind` following strict precedence `life_over → perk_pick → event → mercy → none` (explicitly including `pending_perk_offer` / `perk_pick_waiting`, blocking modal events [even minimised to Z1a], and mercy decisions; `ADR-0006` D2, `time-and-turn.md` Rules 2 & 15–16) | T1 banner displays `🔒 Look only — <blocker.reason>` (e.g., `"an event awaits your decision"` / `"choose a Destiny Perk first"`); all mutating buttons (`Set Season Focus`, Tab 2 `Learn Pattern`, `Seal Talisman Treasure…`, `Cancel Sealing`) disabled with `🔒` and `"locked while <blocker.title> waits (look only)"` | Read-only browsing, tier switching, preview calculations, Sourcing Hints, and nested tooltips stay live; in-context Event Card (`than_hanh`/`an_than`) & Fight Prep (Prep/Safety Latch) toggles stay **ALLOWED** on their host overlays | Lifts immediately when `pending_blocker().kind` returns to `"none"` |
| **Error — Invalid Manual Material / Shortage / Failed Job** | Player selects `linh_thach_khoang`, below-`min_rarity` material for `V_struct`, `> 1` catalyst, lacks `c.linh_thach >= ink` (even with `calligrapher`), or `BackgroundCall` returns non-`Dictionary` / `{ok: false}` | Refused slot flashes once (`<= 3 flashes/s`, instant under Reduced Motion); `Refusal note` appears beside control (`2,000 ms`); `{ok: false}` or unexpected job failure writes plain-language recovery message into `Reply strip` (e.g., `"Could not complete action: <reason>. Nothing was spent."`) | Zero `WorldDB` or `rng` mutation; player remains on `TalismanScreen` with prior selection intact | `Refusal note`: `2,000 ms`; `Reply strip`: persists until dismissed or next action |
| **Warning — Surplus Material / Origin Split / R4 Shelf Cap** | Manual or quantized substrates exceed `V_mat`; manual pick shifts inherited `origin_market`; or T4 draw / T3–T4 *Phù Bảo* requires `> 6,000` LT R4 materials | Persistent amber `⚠` Inline Warning Banner (`NP-5`, `#6E4600` on parchment) stating exact surplus LT non-refund, new inherited `origin_market`, or multi-market R4 sourcing note | Non-blocking informational warning; player may still proceed | None (clears when selection changes) |
| **Missing Art (`PlaceholderArt`)** | Icon texture file absent for a template, material, or sealed art | `56 px` tile renders **`PlaceholderArt`** (magenta-and-ink stripes) inside its `LinkStyle.style_of("item", r, "wood")` rarity frame on `#1B120C` with tooltip `"PLACEHOLDER · No icon painted yet"` (`art-bible.md`, `inventory.md:145`) | Identical row height, focusability, and accessible name; never uses a finished-looking stand-in | None |
| **Compact Variant (`1280×720` / `UiScale 150%`)** | Layout width `< 1500 px` | `T3` and `T4` stack vertically in one scroll column; header wraps cleanly; `UiScale` maintains `16 px` / `14 px` text floors | All keyboard/mouse/gamepad flows identical; zero horizontal scroll | None |
| **Timed Notifications Summary** | Cross-screen timed feedback durations | `TooltipLayer` (all 3 timings player-adjustable in settings per `ADR-0005`): `tooltip_delay` `300 ms` (adjustable), `tooltip_lock_delay` `1,000 ms` (adjustable `300–2,000 ms`), `tooltip_close_grace` `300 ms` (adjustable); `Refusal note`: `2,000 ms`; `Toast`: `3,000 ms` (adjustable `2,000–6,000 ms`); `resolve_notice_delay`: `300 ms`; `Breakthrough banner`: `2,500 ms` | Every timed element carries no required choice; all choices (`Decision window`, `Confirm in place`) never time out | Exact durations listed |

---

## 7. Interaction Map

**Target Input Methods Mapped**: PC (Desktop) — **Keyboard (Full)**, **Mouse (Full)**, **Gamepad (Partial)**; **Touch: None** (not supported). Every shortcut is rebindable (`hud.md` Platform Adaptation) and displayed in its control's tooltip.

### 7.1 Navigation Inputs

| Input | Platform | Action | Visual Response | Audio Cue | Notes |
|---|---|---|---|---|---|
| `Tab` / `Shift+Tab` | Keyboard | Move focus forward / backward within active zone (or inside locked tooltip / modal) | Double brass focus ring (`>= 3:1` contrast) moves cleanly | Soft wood click (deferred `#38`) | Follows visual reading order; trapped inside Z7 `Confirm Seal` modal & locked tooltips |
| `F6` / `Shift+F6` | Keyboard | Jump between major zones (`Z1` → `Z1a` → `T1` → `T2` → `T3` → `T4` → `T5`) | Focus ring jumps to zone's first control; zone scrolls into view | Subtle chime | Blocked while modal Z7 `Confirm Seal` is open |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` | Keyboard | Switch workshop tabs (`Draw` → `Patterns` → `Seal Talisman Treasure`, wraps) | Selected tab plaque switches to lit brass rim; body updates instantly | Paper turn | Reaches Tab 3 even when locked below Core Formation |
| `LT` / `RT` | Gamepad (Partial) | Switch workshop tabs (`interaction-patterns.md:524–525`) | Same as `Ctrl+Tab` | Paper turn | Consistent with `CharacterWindow` tabs |
| `Up` / `Down` / `Left` / `Right` | Keyboard & Gamepad D-pad / Left Stick | Navigate template rows, tier buttons, material slots, and chooser entries | Focus ring + subtle highlight tint | Soft tick | No analog precision required; D-pad reaches 100% of controls |
| `Home` / `End` | Keyboard | Jump to first / last section heading in `T3` or `T4` (`Section jumps`) | Scrolls smoothly (`0 ms` Reduced Motion) | None | Works inside long template & sourcing lists |
| `Ctrl+F` | Keyboard | Focus `T2` search `LineEdit` | Caret appears; border highlights | None | IME-safe (`InputGuards.is_text_input_active()` suppresses single-letter hotkeys) |
| `Q` or `F2` / Hover (`300 ms`) / Gamepad `Y` | Keyboard / Mouse / Gamepad | Open `TooltipLayer` (`tooltip_open`, `ADR-0005`); `Q`/`F2`/`Y` opens **locked** with focus inside | Floating parchment tooltip + top lock-timer bar (`1,000 ms` hover / instant locked on key) | None | Middle-click or click on non-button locks on mouse; up to 5 nested levels |
| Right-Stick Click (`R3`) | Gamepad (Partial) | Toggle `Inspect mode` on dense full screens (Fight Screen & `TalismanScreen` preview inspection) | Focus ring visits non-button readouts (`Breakdown` figures) to open tooltips | Soft chime | Per `interaction-patterns.md:407–417`, `fight-screen.md:217` |
| Mouse Wheel / `PgUp` / `PgDn` / Right Stick | Mouse / Keyboard / Gamepad | Scroll `T3` or `T4` vertically | Smooth scroll; bottom `▾` fade disappears at bottom | None | Horizontal scroll disabled |
| `Esc` / Gamepad `B` | Keyboard / Gamepad | Step `EscRouter.pick()` (IME blur → close top tooltip → cancel modal → disarm `Confirm in place` → close inline chooser → exit to `return_target`) | Active overlay closes or disarms; focus returns to opener | Soft close | Never quits game; while `seal_phu_bao` runs on Map Z5, latches Stop |
| Right-Click | Mouse | Explicit no-op inside `TalismanScreen` (no hidden context menu); on `InventoryWindow` / Map alerts follows host spec | None (prevents accidental triggers) | None | Defined explicitly — never undefined |

### 7.2 Action Inputs

| Input | Platform | Focus Context | Action | Immediate Response | Animation | Audio Cue | Notes |
|---|---|---|---|---|---|---|---|
| Click / `Enter` / Pad `A` | Mouse / Keyboard / Gamepad | Template row (`T3` Tab 1), Pattern row (`T3` Tab 2), or Sealable Art row (`T3` Tab 3) | Select template, pattern, or donor art; refresh pure-peek preview (`T4`) | Row gets light-gold selected border; `T4` recomputes smart-default materials, pattern details, & `Breakdown`s | Instant (`0 ms`) | Soft paper tap | Synchronous `O(1)` pure read (`ADR-0006`); zero `WorldDB`/`rng` mutation |
| Click / `Enter` / Pad `A` | Mouse / Keyboard / Gamepad | `"Learn Pattern (0 Seasons)"` (`T5`, Tab 2, when `status == "in_bag"`) | Learn rare pattern scroll (`## Action. learn_talisman_pattern(item_id)` via `BackgroundCall`) | Consumes scroll, updates `status → "known"` + Codex entry, writes confirmation to `Reply strip` | Instant (`0 ms`) | Crisp seal chime | `0` seasons; disabled with `🔒` under `Look-only lock` (`pending_blocker().kind != "none"`) |
| Click / `Enter` / Pad `A` | Mouse / Keyboard / Gamepad | `"Open in Draw / Seal Tab ›"` (`T5`, Tab 2, when `status == "known"`) | Jump directly to Tab 1 (normal pattern) or Tab 3 (*Phù Bảo* pattern) with that template/pattern preselected | Active tab switches and `T3`/`T4` focus the target design | Instant (`0 ms`) | Paper turn | Pure UI navigation; zero state mutation; `"codex_only"` patterns show a disabled discovery hint instead |
| Click / `Enter` / Pad `A` | Mouse / Keyboard / Gamepad | Tier button `T0..T4` (`T4`) | Switch target crafting tier | Active tier plaque lights brass; `V_mat`, `min_rarity`, ink, and combat payload update | Instant | Crisp click | Locked tiers (`tier > realm_index` or `L < min_level`) refuse with `Refusal note` (`2.0 s`) |
| Click / `Enter` / Pad `A` | Mouse / Keyboard / Gamepad | `[Pick Manually…]` button (`T4`, Tab 1 & Tab 3) | Expand click-to-assign Material / Catalyst `Inline chooser` | Lists qualifying `rarity ≥ min_rarity` materials (excluding `linh_thach_khoang`) and valid `1`-unit catalysts (matching below-`min_rarity` material or unplanted herb sorted cheapest-value first) | Expand `150 ms` (`0 ms` RM) | Drawer slide | Click/Enter increments/assigns unit (`+`/`-` steppers); never drag-only (`interaction-patterns.md:599`) |
| Click / `Enter` / Pad `A` | Mouse / Keyboard / Gamepad | `[Smart Default]` button (`T4`, Tab 1 & Tab 3) | Reset substrate & catalyst to deterministic smart-default order (Step 1 rarity-first → Step 2 material → cheapest herb → qualifying-substrate fallback) | Slots update immediately; clears manual override badge | Instant | Soft brush | Guarantees valuable aged herbs (e.g., R6 `hoa_than_qua`) are never auto-picked before cheap herbs (`hoa_linh_chi`) |
| Click / `Enter` / Pad `A` | Mouse / Keyboard / Gamepad | `[▸ Where to source R2–R4 materials (8)]` (`T4`, Tab 1 & Tab 3) | Expand / collapse 8 R2–R4 sourcing reference table | Reveals table of all 8 R2–R4 materials with biome/market hints & `6,000` LT R4 shelf-cap note | Expand `150 ms` (`0 ms` RM) | Soft rustle | Pure read-only help |
| Click / `Enter` / Pad `A` | Mouse / Keyboard / Gamepad | `"Set Season Focus: Inscribe Talisman"` (`T5`, Tab 1) | Arm 1-season focus via UI-owned `TurnController.choose_draw_talisman(params)` (**zero `GameSession` write on click**) | Closes `TalismanScreen` → `MapScreen` with Z5 armed `"End turn: Draw <Template>"` + Toast (`3.0 s`) | Screen swap `0 ms` + Toast fade `150 ms` | Ink brush glide | Does **NOT** advance the season; Map cinnabar `End turn` later dispatches `## Action. draw_talisman(params)` via `BackgroundCall`; disabled when `focus_yield_share < 0.50` (`TurnController.can_do("draw_talisman")`), shortage, active `sealing_job`, or `Look-only lock` |
| Click / `Enter` / Pad `A` | Mouse / Keyboard / Gamepad | `"Seal Talisman Treasure…"` (`T5`, Tab 3) | Open Z7 `Confirm Seal` Decision Window | Dimmed backdrop (`30%`) + Z7 modal fades in with full `before → after`, risk band, and 7 stops; focus moves to `[Cancel]` | Fade-in `150 ms` (`0 ms` RM) | Resonant chime | Disabled if `Sealing Exhaustion > 0`, `focus_yield_share < 0.50` (`time-and-turn.md:200`), shortage, active `sealing_job`, or `Look-only lock` |
| Click / `Enter` / Pad `A` | Mouse / Keyboard / Gamepad | `[[Confirm Seal]]` (Z7 Decision Window, cinnabar `#84191B`) | Start multi-season `seal_phu_bao` run (`## Action. multi_begin("seal_phu_bao", params)` via `BackgroundCall`) | Closes modal + `TalismanScreen` → `MapScreen`; Z5 steps seasons live with focused latched Stop | Fade-out `150 ms` (`0 ms` RM) | Deep bell-seal chime | Irreversible season spend; escrows `reserved_ink` & splits `reserved_items` |
| Click / `Enter` / Pad `A` | Mouse / Keyboard / Gamepad | `[Cancel Sealing]` (Tab 3 Active Job) | Arm `Confirm in place`: `"Cancel sealing? Restores X LT & materials (0 exhaustion). [Confirm] [Keep Sealing]"` | Row transforms in place (`Esc` disarms); second press dispatches `## Action. multi_end({cancel_sealing: true})` (or post-reload `## Action. cancel_sealing_job()` when `_multi_run` is detached) via `BackgroundCall` | Instant | Soft chime | Restores `reserved_ink` onto both DB (`p_rec["linh_thach"]`) and live (`player.linh_thach`) purse and unflags/re-merges `reserved_items` |
| Click / `Enter` / Pad `A` | Mouse / Keyboard / Gamepad | `"Manage Combat Pouch ›"` / `"Open Inventory ›"` (`T3` bottom) | Navigate to `CombatTab` or `InventoryWindow` | Closes `TalismanScreen` and opens target `WindowHost` panel | Instant | Soft click | Zero state mutation |
| Click / `Enter` / Pad `A` | Mouse / Keyboard / Gamepad | Cross-screen Opt-In Toggles (Travel `suc_dia`/`an_than`, Fight Prep `Offense`/`Defense` & *Phù Bảo* `Safety Latch`, Event Card `than_hanh`/`an_than`, Breakthrough `pha_canh`) | Toggle talisman use on host screen | Updates host preview immediately (`suc_dia` Formula D before `an_than` Formula E; Safety Latch `SAFE ↔ ARMED` with `gap ≥ 1` risk readout) | Instant | Crisp toggle | Event Card & Fight Prep toggles explicitly exempt from `Look-only lock` |

### 7.3 Exact Keyboard Tab / Focus Order & Gamepad Flow

1. **Zone Order (`F6` / `Shift+F6`)**: `Z1` Top Bar (tooltip-only) → `Z1a` Alerts (if visible) → `T1` Header (`← Back to map`, Venue Banner, Mastery/Affinity tiles) → `T2` Tab Bar (`Draw Talismans`, `Patterns`, `Seal Talisman Treasure`, Category/Status Chips, `Ctrl+F` Search) → `T3` Left Column (Template/Pattern/Art rows top-to-bottom, Combat Pouch summary tiles & `Manage Combat Pouch ›` / `Open Inventory ›` links) → `T4` Right Column (Tier selector `T0..T4` / `T2..T4`, `[Smart Default]`, `[Pick Manually…]`, Material/Catalyst slot buttons, Sourcing Hints toggle, `Breakdown` underlined numbers) → `T5` Footer (`Reply strip` dismiss if visible, Primary Action Button).
2. **Focus Trap Rules**:
   - When Z7 **`Confirm Seal`** Decision Window opens: focus moves to `[Cancel (Esc)]` (safe default), Tab cycles strictly between scrollable body links → `[Cancel]` → `[[Confirm Seal]]`, and `F6` is trapped inside the modal until dismissed.
   - When **`TooltipLayer`** opens via `Q`/`F2`/`Y`: focus moves into the tooltip's `LinkButton` words and `"Open in Wiki"` button; `Esc`/`B` closes one level and restores focus to parent or source.
   - When **`Inline chooser`** opens: focus moves to the first selectable material/catalyst row; `Esc`/`B` closes the chooser and returns focus to `[Pick Manually…]`.
3. **Gamepad Disconnect**: Handled globally by the HUD/Window manager (`interaction-patterns.md:70`, `fight-screen.md`): displays a polite Toast `"Controller disconnected — keyboard & mouse active"` (`3.0 s`), preserves current focus and unconfirmed selections cleanly with zero data loss, and resumes D-pad focus immediately on reconnect.

### 7.4 State-Specific Input Restrictions

| State | Input Restriction | Reason |
|---|---|---|
| **Loading / Busy (`BackgroundCall`)** | All action buttons, tier/material edits, and `TooltipLayer` opens disabled (`TooltipLayer.busy.call() == true`, wired to the host's `BackgroundCall` guard `Callable`, `ADR-0005:159`) | `ADR-0006` single-job discipline: zero reads or overlapping mutations while worker thread holds `GameSession` |
| **Partitioned `Look-only lock`** | Active whenever `GameSession.pending_blocker().kind != "none"` (`life_over → perk_pick → event → mercy → none`, incl. `pending_perk_offer` / `perk_pick_waiting`): `Set Season Focus`, Tab 2 `Learn Pattern`, `Seal Talisman Treasure…`, `Cancel Sealing`, `CombatTab` edits, `InventoryWindow` `Learn Pattern`, and Breakthrough toggle/trigger disabled (`🔒`); browsing, previews, tooltips, and in-context Event Card / Fight Prep toggles stay enabled | Prevents build-editing or crafting mid-blocker while preserving legitimate in-context survival tools (`talismans.md:39–41`) |
| **Active Sealing Job (`sealing_job != null`)** | Tab 1 `"Set Season Focus"` and Tab 3 new-seal inputs disabled; only `[Cancel Sealing]` and read-only inspection enabled | Prevents concurrent multi-season sealing conflicts or spending escrowed `reserved_ink`/`reserved_items` |
| **IME / Search `LineEdit` Active** | Single-letter hotkeys (`C`, `I`, `Q`, `V`, etc.) suppressed via `InputGuards.is_text_input_active()` (guarded by `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`) | Protects Vietnamese diacritic typing (`ADR-0010`); `F2` and `Esc` remain active |

---

## 8. Data Requirements

All reads strictly traverse the `#35` Guidance read-only boundary (`GameQuery`, `StateSnapshot`, `Advisor`) returning deep-copied `Dictionary` payloads (`duplicate(true)`) synchronously (`O(1)` pure reads) with zero side effects on `WorldDB` or `session.rng` (`ADR-0006`, `ADR-0013`). **The UI never owns gameplay state** and never rebuilds `StatSheet`/`Breakdown` per hover frame (computed once per screen open or state-revision change and cached inside non-serialized `GameSession._read_cache` keyed by `state_revision`).

> **Proposed `ADR-0006` Decision 3 Additions (Unit Tests Required):** The 6 talisman-specific `GameQuery` read methods below (`GameQuery.talismans`, `GameQuery.talisman_preview`, `GameQuery.phu_bao_seal_preview`, `GameQuery.sealing_job`, `GameQuery.talisman_material_hints`, `GameQuery.talisman_pouch`) are proposed `ADR-0006` Decision 3 additions; each requires headless unit tests verifying pure-peek immutability (`to_dict()` + `rng` byte-identical) and deep-copy isolation.

| Data Element | Source System | Owner (NEVER UI) | `GameQuery` / `StateSnapshot` Read Method | Update Trigger | Format / Shape | Null / Missing Handling |
|---|---|---|---|---|---|---|
| Workshop overview (venue, altar state & level, hall bonus, `phu_luc` `L`/XP, Soul Strength, Water purity, Fortune `khi_van`, `calligrapher`, `Sealing Exhaustion`, `focus_yield_share`, pending blocker) | Talismans (`#18`), Cave Abode (`#47`), Provinces (`#48`), Stats (`#7`), Time & Turn (`#4`) | `Talismans` / `StatSheet` / `CaveAbode` / `GameSession` | `GameQuery.talismans(session)` *(proposed ADR-0006 D3)* | On screen open, post-job return, `state_revision` change, End turn | `{venue_kind, venue_name, altar_state: "Active" \| "Fading" \| "Building" \| "Dormant" \| "Left" \| "None", altar_level_eff, hall_bonus, active_success_bonus, phu_luc_level, phu_luc_xp, phu_luc_next_xp, than_hon, thuy_purity, khi_van, has_calligrapher, exhaustion_seasons, focus_yield_share, blocker: {kind, title, reason}}` *(blocker follows `life_over → perk_pick → event → mercy → none`, incl. `pending_perk_offer`)* | `venue_kind = "portable"` (`"Portable Brush — No Facility Bonus"`); `altar_state = "None"` when no altar; `phu_luc_next_xp == null` shows `"MAX (L9)"`; `exhaustion_seasons == 0` hides chip; `blocker.kind == "none"` clears `Look-only lock` |
| Template catalogue & eligibility (12+ templates, categories, fixed/scaled tier gates, owned qty, known status) | Talismans (`#18`), Config (`#1`), Item DB (`#13`) | `GameData` (`crafting_talismans.json`) & `WorldDB` (`items`) | `GameQuery.talismans(session).templates` *(proposed ADR-0006 D3)* | On screen open & `state_revision` change | `Array[{id, name_key, category, use, element, tier_mode, fixed_tier, min_level, requires_pattern, known, owned_by_tier, icon_path, market_shelved}]` | Missing `icon_path` renders `PlaceholderArt`; empty catalogue displays `"No talisman templates available."` |
| Pure-peek draw preview (smart-default & manual inputs, `V_struct`, `V_mat`, catalyst, `ink`, `Breakdown` steps for F1/F2/F3/F4/F6/F7, `p_crit`/`p_altar`, warnings, refusal) | Talismans (`#18`), Stats (`#7`), Item DB (`#13`), Modifiers (`#40`) | `Talismans` (`Breakdown` per `ADR-0013`) | `GameQuery.talisman_preview(session, req)` *(proposed ADR-0006 D3; sync `O(1)`)* | On template, tier, or manual material change (never on hover) | `{ok, refusal_key, refusal_params, selected_substrates, selected_catalyst, v_struct, v_mat, surplus_lt, origin_market, origin_split_warn, success_breakdown, ink_breakdown, yield_preview: {base, calligrapher_bonus, p_altar, p_crit}, payload_summary, xp_success, xp_fail}` | `ok == false` populates `refusal_key` and disables commit button; null `origin_market` displays `"Local Market"` |
| Known, In-Bag, & Codex-discovered rare patterns | Talismans (`#18`), Codex (`#12`), Item DB (`#13`) | `Character.known_talisman_patterns` & `CodexStore` | `GameQuery.talismans(session).patterns` *(proposed ADR-0006 D3)* | On screen open & after `learn_talisman_pattern` | `Array[{id, template_id, rarity, is_phu_bao_pattern, status: "known" \| "in_bag" \| "codex_only", source_hint_key}]` | Empty array renders Tab 2 empty-state guidance text |
| *Phù Bảo* seal eligibility, whitelisted direct-hit arts, excluded-art reasons, & seal preview (F5) | Talismans (`#18`), Combat (`#21`), Realms (`#8`) | `Talismans` & `Combat` | `GameQuery.phu_bao_seal_preview(session, req)` *(proposed ADR-0006 D3; sync `O(1)`)* | On Tab 3 open, tier/art/material change | `{unlocked, gates: [{id, met, label_key}], whitelisted_arts, excluded_arts: [{id, reason_key}], seasons, v_pb, ink_pb, success_breakdown, sealed_l4_pts, c_pb, m_pb, gap_risk_table, xp_success, xp_fail, lifespan_before, lifespan_after, lifespan_ends_year}` | `unlocked == false` renders locked preview checklist; empty `whitelisted_arts` displays empty-state + excluded reasons |
| Persisted 8-field `sealing_job` & escrow readout | Talismans (`#18`), Time & Turn (`#4`), Save/Load (`#5`) | `GameSession` / `Character.sealing_job` | `GameQuery.sealing_job(session)` *(proposed ADR-0006 D3)* | On screen open, season tick, save/load, cancel | `null` OR `{tier, sealed_art_id, sealed_element, pattern_id, seasons_remaining, total_seasons, reserved_ink, reserved_items: [{id, name, qty}], pending_resolution}` *(restored onto both DB `p_rec["linh_thach"]` & live `player.linh_thach` purse and unflagged/re-merged before estate settlement on Cancel or Death)* | `null` shows idle Tab 3 sealing configurator; non-null switches Tab 3 to Active Sealing Job Panel |
| 8 R2–R4 material sourcing reference | Item DB (`#13`), Trade Goods (`#45`) | `GameData` (`items_materials.json`) | `GameQuery.talisman_material_hints(session)` *(proposed ADR-0006 D3)* | On screen open (static data + live owned counts) | `Array[{id, rarity, element, base_value, owned_qty, source_hint_key}]` | Missing owned count defaults to `0` |
| Combat Pouch & Cross-Screen Utility snapshot (slotted slips, `guard_spec`, `blind_auto_arm`, *Phù Bảo* charges, Tribulation `run_pb_charges`, `suc_dia`/`an_than`/`pha_canh` held counts) | Talismans (`#18`), Combat (`#21`), Formations (`#17`), Tribulation (`#22`), Travel (`#25`), Realms (`#8`) | `Character` loadout, `Fight` / `Tribulation` runtime, `WorldDB` | `GameQuery.talisman_pouch(session)` *(proposed ADR-0006 D3)* / `GameQuery.fight_view(...)` / `GameQuery.travel_preview(...)` | On screen open, after slot/guard/toggle action, per Tribulation wave (`run_pb_charges`) | `{slotted_combat: [{slot_id, item_id, template_id, tier, owned_qty, fight_cap, guard_spec}], free_slots_talisman, slotted_phu_bao: {item_id, charges, max_charges, blind_auto_arm, guard_spec, gap_risk} \| null, run_pb_charges, held_prep, held_utilities, breakthrough_used_this_step}` | Empty lists display `"None slotted"` / `"None held"`; `run_pb_charges == null` outside Tribulation falls back to `phu_bao.charges` |

---

## 9. Events Fired & Session Actions

Per `ADR-0006` and `ADR-0007`, `src/ui/` **never connects to `GameSession` signals** and never calls mutating methods on the main thread. Season-focus selection stays strictly UI-owned inside `TurnController` (zero `GameSession` write on click); every state-changing `GameSession` **`## Action.`** (including `multi_begin`, `multi_step`, `multi_continue`, and `multi_end`, which are `## Action.` per `ADR-0006` Decision 2 — never `## Job.`) runs off-thread via `BackgroundCall` (single-job busy guard) and returns structured `result.events` as **`Array[Dictionary]` (`[{kind: "...", ...}]`)**, after which the UI re-queries `GameQuery`.

> **Proposed `ADR-0006` Decision 2 Additions (Unit Tests Required):** The 8 new `GameSession` `## Action.` methods below (`learn_talisman_pattern`, `slot_talisman`, `set_talisman_guard`, `set_phu_bao_blind_auto_arm`, `set_fight_prep_talisman`, `set_phu_bao_safety_latch`, `toggle_utility_talisman`, and post-reload `cancel_sealing_job`) are proposed `ADR-0006` Decision 2 facade additions requiring unit tests verifying `{ok, lines, events: Array[Dictionary]}` contracts, `ok: false` zero-mutation guarantees, and `Look-only lock` enforcement.

| Player Action | UI Signal / Request | `GameSession` Action (`BackgroundCall`, `## Action.`) | Payload / Args | Outcome (`result.events: Array[Dictionary]`) / Persistent State Flag |
|---|---|---|---|---|
| Select template/pattern/art, switch tier, toggle Smart Default, open Manual Picker, expand Sourcing Hints, open Tooltip | `preview_requested` *(local UI only)* | **None (`null`)** — synchronous `O(1)` pure `GameQuery.*_preview()` read | `{template_id, tier, manual_items}` | `null` (pure read-only UI preview; zero `WorldDB` / `rng` writes) |
| Click `← Back to map` or cross-screen link (`Manage Combat Pouch ›`, `Open Inventory ›`, `Open in Draw / Seal Tab ›`, `Open in Wiki ›`) | `back_requested` / `open_requested(target, params)` | **None (`null`)** — host navigation only | `{target, params}` | `null` (pure UI navigation; zero state mutation) |
| Click `"Set Season Focus: Inscribe Talisman"` (`T5`, Tab 1) | `focus_selected("draw_talisman", params)` → UI-owned `TurnController.choose_draw_talisman(params)` | **None on click (`null`)** — zero `GameSession` write on click; Map cinnabar `End turn` later dispatches existing `## Action. draw_talisman(params)` via `BackgroundCall` | `{template_id, tier, material_ids, catalyst_id}` | **UI-OWNED FOCUS (`TurnController`, `ADR-0007`):** closes to Map Z5 + polite Toast (`"Season focus set: Draw <Template>"`); later on Map `End turn`, `draw_talisman` returns `{ok, events: [{kind: "talisman_drawn", template_id, tier, success, yield, ink_net}]}` (`MoneyLedger.player_pay(..., "burn_craft")`) |
| Click `[[Confirm Seal]]` in Z7 Decision Window | `action_requested("multi_begin", params)` | `## Action.` `multi_begin("seal_phu_bao", params)` *(existing stepped protocol; `multi_step()`, `multi_continue()`, `multi_end()` are all `## Action.`, never `## Job.`)* | `{tier, sealed_art_id, pattern_id, material_ids, catalyst_id}` | **PERSISTENT STATE (escrow & 8-field `sealing_job`):** returns `{ok, events: [{kind: "sealing_started", tier, sealed_art_id, seasons}, {kind: "items_reserved", item_ids}, {kind: "ink_escrowed", amount}]}` → closes to Map Z5 stepped execution (`multi_step()` / `multi_continue()` / `multi_end()`) |
| Click `[Cancel Sealing]` → `[Confirm]` | `action_requested("multi_end" \| "cancel_sealing_job", args)` | `## Action.` `multi_end({cancel_sealing: true})` while `_multi_run` is attached; **proposed `ADR-0006` D2** `## Action.` `cancel_sealing_job()` strictly for post-reload cancellation when `_multi_run` is detached | `{cancel_sealing: true}` or `[]` | **PERSISTENT STATE (escrow restored):** returns `{ok, events: [{kind: "sealing_cancelled"}, {kind: "ink_restored", amount}, {kind: "items_unreserved", item_ids}]}` → restores `reserved_ink` onto both DB (`p_rec["linh_thach"]`) and live (`player.linh_thach`) purse, unflags/re-merges `reserved_items`, `0` exhaustion (`ΔM = 0`) → Reply Strip + `GameQuery` refresh |
| Click `"Learn Pattern (0 Seasons)"` (Tab 2 or `InventoryWindow`) | `action_requested("learn_talisman_pattern", [item_id])` | **Proposed `ADR-0006` D2** `## Action.` `learn_talisman_pattern(item_id)` | `{item_id}` | **PERSISTENT STATE (`known_talisman_patterns` & `CodexStore`):** `0` seasons; refused under `Look-only lock`; returns `{ok, events: [{kind: "pattern_learned", pattern_id, template_id}]}` → Reply Strip |
| Slot/unslot talisman, edit guard, toggle `Blind Auto-Arm` (`CombatTab`) | `action_requested("slot_talisman" \| "set_talisman_guard" \| "set_phu_bao_blind_auto_arm", args)` | **Proposed `ADR-0006` D2** `## Action.` `slot_talisman` / `set_talisman_guard` / `set_phu_bao_blind_auto_arm` | `{slot_id, item_id \| guard_spec \| bool}` | **PERSISTENT STATE (Combat loadout):** `0` seasons; refused under `Look-only lock`; returns `{ok, events: [{kind: "talisman_loadout_updated", ...}]}` |
| Toggle Fight-Start Prep or *Phù Bảo* `Safety Latch` (Fight Prep overlay) | `action_requested("set_fight_prep_talisman" \| "set_phu_bao_safety_latch", args)` | **Proposed `ADR-0006` D2** `## Action.` `set_fight_prep_talisman` / `set_phu_bao_safety_latch` (in-context allowed under `Look-only lock`) | `{kind, item_id \| armed_bool}` | **TRANSIENT FIGHT PREP STATE:** persists for that encounter / Tribulation run; returns `{ok, events: [{kind: "fight_prep_updated", ...}]}` |
| Toggle `suc_dia` / `an_than` (Travel Focus Comparison), `than_hanh` / `an_than` (Event Card), or `pha_canh` (Breakthrough Preview) | `action_requested("toggle_utility_talisman", args)` | **Proposed `ADR-0006` D2** `## Action.` `toggle_utility_talisman` | `{context: "travel" \| "event" \| "breakthrough", template_id, on_bool}` | **TRANSIENT / PERSISTENT FOCUS FLAG:** Breakthrough `pha_canh` locked under `Look-only lock`; Event Card toggles allowed in-context; returns `{ok, events: [{kind: "utility_talisman_toggled", context, template_id, on}]}` |

---

## 10. Transitions & Animations

All UI animations route through the project's single central motion helper (`hud.md:868–871`) and check both the player's **Reduced Motion** setting and `DisplayServer.accessibility_should_reduce_animation() == 1` (`ADR-0010`).

| Transition / Animation | Trigger | Direction / Type | Duration (ms) | Easing | Interruptible? | Reduced Motion Fallback |
|---|---|---|---|---|---|---|
| `TalismanScreen` Enter / Exit | Open from entry point / `← Back to map` | Instant cut (`FullScreenHost`, matching `abode-screen.md:181`) | `0 ms` | None | N/A | Already instant (`0 ms`) |
| Tab Switch (`T2`) | Click / `Ctrl+Tab` / `LT`/`RT` | Instant content swap + lit brass rim | `0 ms` | None | Yes | Instant (`0 ms`) |
| Inline Material Chooser / Sourcing Hints Drawer | Click `[Pick Manually…]` or `[▸ Where to source…]` | Vertical expand / collapse | `150 ms` (`motion_fast`) | Ease-Out Cubic | Yes | Instant (`0 ms`) |
| Z7 Decision Window (`Confirm Seal`) Open / Close | Click `"Seal Talisman Treasure…"` / Cancel / Confirm | Backdrop dim `0 → 30%` + panel opacity fade | `150 ms` (`motion_fast`) | Ease-Out Quad | Yes | Instant appear/disappear (`0 ms`) |
| `TooltipLayer` Open Delay & Fade | Hover target (`ADR-0005`) | Wait `300 ms` (`tooltip_delay`), fade in | `120 ms` fade after `300 ms` delay | Linear | Yes | `300 ms` delay kept (setting); fade becomes instant (`0 ms`) |
| `TooltipLayer` Lock Bar Fill | Pointer rests on tooltip | Thin brass progress line fills top edge | `1,000 ms` (`tooltip_lock_delay`) | Linear | Yes | Static `"Pinned"` badge appears cleanly at `1,000 ms` (no fill sweep) |
| `Reply strip` Enter | Action returns result | Slide up from bottom of `T5` | `150 ms` (`motion_fast`) | Ease-Out Cubic | Yes | Instant (`0 ms`) |
| `Refusal note` Show / Dismiss | Click disabled / invalid slot | Appear beside control; hold `2,000 ms`; fade out `150 ms` | `2,000 ms` hold + `150 ms` fade | Linear | Yes (replaces on next click) | Instant appear & clear after `2,000 ms` (`0 ms` fade) |
| `Toast` (Map Return Focus Confirmation) | `"Set Season Focus"` returns to Map | Fade in `150 ms`, hold `3,000 ms` (adjustable `2–6 s`), fade out `150 ms` | `3,000 ms` hold | Ease-Out | Yes (max 3 stacked) | Instant appear/disappear (hold duration preserved) |
| `V_struct` / XP / `pb_windup` Progress Bars | Material added, XP gained, or *Phù Bảo* channeling on Fight Screen | Smooth fill ease (Fight `pb_windup` tracks exact ms remaining) | `120 ms` (`Stat bar`); `pb_windup` = exact channel ms | Ease-Out (`V_struct`/XP); Linear (`pb_windup`) | Yes | `V_struct`/XP snap instantly (`0 ms`); Fight `pb_windup` updates numeric countdown + discrete bar steps without glow/flash |
| Seal Shimmer / Ash-Burn / Refusal Flash | Draw success, `0/3` *Phù Bảo* ash-burn, or slot refusal | Single muted highlight pulse (strictly **`≤ 3 flashes/s`** Harding FPA photosensitivity cap, `art-bible.md §7.15`) | `200 ms` single pulse | Ease-Out | Yes | Static border highlight (`0 ms`, zero flashing) |

---

## 11. Input Method Completeness Checklist

Platform Target: **PC (Desktop — Keyboard + Mouse; Gamepad Partial; Touch None)**. Touch checklist block is omitted because Touch is unsupported (`Touch: None`).

**Keyboard**
- [x] All interactive elements are reachable using `Tab`, `Shift+Tab`, `F6`, `Ctrl+Tab`, and arrow keys alone (§7.1, §7.3)
- [x] Tab order follows visual reading order (left-to-right, top-to-bottom within each zone: `T1 → T2 → T3 → T4 → T5`) (§7.3)
- [x] Every action achievable by mouse is also achievable by keyboard, including click-to-assign material picking (`+`/`-` steppers, zero drag-only controls) and tooltips (`Q`/`F2` `tooltip_open`) (§7.1, §7.2)
- [x] Focus is visible at all times via the Art Bible double brass focus ring (`>= 3:1` contrast) (§7.1, §12)
- [x] Focus does not escape modal overlays (`Z7` `Confirm Seal` Decision Window and locked `TooltipLayer` trap Tab/F6 until dismissed) (§7.3)
- [x] `Esc` follows `EscRouter.pick()` (IME blur → tooltip → modal → disarm `Confirm in place` → inline chooser → back to `return_target`) and never quits the game from within `TalismanScreen` (§3, §7.1)

**Mouse**
- [x] Hover states defined for all interactive elements (lit brass border on plaques, highlight on rows/tiles, `300 ms` `TooltipLayer` hover) (§5.5, §7.1)
- [x] Clickable hit targets are minimum **`36×36 px` (`40×40 px` preferred)** inside `TalismanScreen` / `WindowHost` panels and **`32×32 px`** on Fight Screen nodes/chips (`>= 24×24` screen px at `75%` `UiScale`) (§5.3)
- [x] Right-click behavior explicitly defined (no-op inside `TalismanScreen`, preventing accidental state changes) (§7.1)
- [x] Scroll wheel behavior defined in all scrollable zones (`T3`, `T4`, and `Z7` Decision Window body scroll vertically; horizontal scroll disabled) (§5.4, §7.1)

**Gamepad (Partial)**
- [x] All interactive elements reachable with D-Pad and left stick; `Inspect mode` (Right-stick click `R3`) reaches non-button readouts for tooltips (§7.1, §7.3)
- [x] Face button mapping documented and consistent with platform conventions (`A` confirm/select, `B` back/cancel/latched Stop, `Y` open/lock tooltip) (§7.1, §7.2)
- [x] No action requires analog stick precision that cannot be replicated with D-Pad (click-to-assign steppers, zero drag-only interactions) (§7.1, §7.2)
- [x] Trigger shortcuts documented (`LT`/`RT` switch workshop tabs, matching `CharacterWindow`) (§7.1)
- [x] Controller disconnection while screen is open is handled gracefully (polite Toast, zero data loss, seamless fallback to keyboard/mouse) (§7.3)

---

## 12. Accessibility Requirements

Matches and enforces the project's committed tier in [accessibility-requirements.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/accessibility-requirements.md): **Standard tier, plus Reduced Motion and AccessKit menu/panel screen-reader support**.

### Text & Non-Text Contrast (`art-bible.md §4` & WCAG 2.1 AA)

| Element | Foreground / Background Pair | Required Ratio | Design Value | Pass? |
|---|---|---|---|---|
| Primary body text & numbers on parchment (`T3`, `T4`, tooltips) | Iron-gall ink `#2B2118` on Parchment `#E3D4AE` (darkest texture `#D8C7A0`) | `>= 4.5:1` | `10.0:1` (`9.4:1` worst texture) | Yes |
| Header / button text on rosewood (`T1`, `T2`, `T5`) | Bone `#E8D9B5` on Rosewood `#2A1A12` (lightest texture `#40291B`) | `>= 4.5:1` | `12.0:1` (`9.7:1` worst) | Yes |
| Headings / rims on rosewood | Brass `#C9A25A` on Rosewood `#2A1A12`–`#40291B` | `>= 4.5:1` text / `>= 3:1` rims | `7.0:1` (`5.7:1` worst) | Yes |
| Commit button (`Z7 Confirm Seal`, Map `End turn`) | Bone `#E8D9B5` on Cinnabar `#84191B` | `>= 4.5:1` | `7.0:1` | Yes |
| Amber warning banners (Surplus, Origin Split, Cap Truncation, Unguarded *Phù Bảo*) | `#6E4600` on Parchment `#E3D4AE`; `#E0A040` on Rosewood `#2A1A12` | `>= 4.5:1` | `>= 5.5:1` (paired with `⚠` glyph) | Yes |
| Rarity names on parchment (`T3`, `T4`, tooltips) | `LinkStyle.style_of("item", r, "paper")` (`#2B2118`, `#14523B`, `#1F4580`, `#5E2A84`, `#5E4316`, `#7A1030`) on Parchment `#E3D4AE`–`#D8C7A0` (NEVER used on dark rosewood `#2A1A12` or `#1B120C`; NEVER brass `#C9A25A` on parchment [`1.5:1` banned]) | `>= 4.5:1` | `5.48:1–10.72:1` (PASS across all rarities `1..6`) | Yes |
| Item tile frames on dark tile ground (`T3`, `T4`, `InventoryWindow`) | `LinkStyle.style_of("item", r, "wood")` (`#D8D8D8`, `#5BD66B`, `#4FA3FF`, `#B98CFF`, `#FF9F43`, `#FF5A5A`) on dark tile ground `#1B120C` (dark `"paper"` hexes FORBIDDEN on `#1B120C`, where they measure `1.17:1–2.02:1` and fail) | `>= 3.0:1` (WCAG SC 1.4.11) | `>= 3.0:1` across all rarities `1..6` (PASS) | Yes |
| Focus ring, icons, progress bars | Double brass/bone focus ring & `Stat bar` fills | `>= 3.0:1` (WCAG SC 1.4.11) | `>= 3.0:1` verified at `100%` & `150%` | Yes |

### Colorblind-Safe Non-Color Backups (Red-Green Protanopia / Deuteranopia)

| Visual Signal | Colorblind Risk | Non-Color Redundant Indicator |
|---|---|---|
| 8 Element hues (Fire/Wood, Ice/Wind, Fire/Earth) | Red-green & low-delta confusion | Element icon shape (flame, drop, leaf, ingot, mountain, crystal, bolt, curls) + localized element word + red-green swap palette (`accessibility-requirements.md`) |
| Item Rarity (`Phàm` through `Thánh`) | Jade/amethyst/wine confusion | Rarity word printed in row text, tooltip header, and accessible name (`AC-ID-82`) |
| Tier & Charge Status | Colour-coded tier/pips | Explicit `T0`–`T4` prefix; tabular `2/3` numeral on all cards/tiles (`● ● ○` + `2/3` in detail panes only) |
| Combat Tile Types (`kim_cuong`, `than_hanh`, *Phù Bảo*) | Hue confusion on dark tiles | `kim_cuong`: chamfered double-line Ward frame + stacked-bar shield badge (`#BFB39A`); `than_hanh`: top-left diamond utility mark (`#B08D57`); *Phù Bảo*: interior hanging imperial-seal banner + embossed crest |
| Positive / Negative / Warning deltas | Green/red polarity clash | `▲` / `▼` arrows, explicit `+` / `−` signs, `⚠` warning triangle, `✓` / `✗` requirement marks, `🔒` lock icon + plain words |
| `Safety Latch` (`SAFE` vs `ARMED`) | Red/green toggle ambiguity | Explicit uppercase state label `"SAFE"` vs `"ARMED"` + lock/seal glyph inside toggle |

### AccessKit Screen Reader Specification (Godot 4.7.1)

- Query `DisplayServer.accessibility_screen_reader_active() == 1` (strictly `== 1`, never GDScript truthiness per `ADR-0010`).
- Use `AccessibilityServer.AccessibilityLiveMode` (`LIVE_OFF`, `LIVE_POLITE`, `LIVE_ASSERTIVE`) for `Control.accessibility_live` (never deprecated `DisplayServer.AccessibilityLiveMode`).
- Decorative `56 px` item icon tiles carry no separate accessible name; the enclosing row button carries the full structured accessible name (e.g., `"Fireball Talisman, Tier 1, Lower rarity, Fire, 12 owned, Slotted Combat, has details: Q"`).
- Locked Tab 3 (`Seal Talisman Treasure`) carries accessible name `"Seal Talisman Treasure, tab, locked — requires Core Formation realm, selectable for preview"`.

| State Change | Announcement Text (`loc.t()`) | `accessibility_live` Mode | Timing |
|---|---|---|---|
| Screen opened | `"Talisman Workshop opened, Draw Talismans tab, Venue: <VenueName>."` | `LIVE_POLITE` | On screen ready |
| Tab switched (incl. Locked Tab 3) | `"<TabName> tab selected"` (adds `", locked preview"` if below Core Formation) | `LIVE_POLITE` | Immediately on switch |
| Preview recalculated after selection/material edit | `"Preview updated: <Success> percent chance, <Ink> spirit stones, expected yield <Yield>."` | `LIVE_POLITE` | Debounced (`150 ms`) after user edit |
| Material / action refusal (`Refusal note`) | `"Cannot proceed: <exact shortfall or lock reason>."` | `LIVE_ASSERTIVE` | Immediately on refused activation |
| `Reply strip` / `Sealing` cancel / focus armed | Full Reply Strip text (e.g., `"Sealing cancelled. 7,875 spirit stones and 20 materials restored."`) | `LIVE_POLITE` | Immediately on job completion |
| `Z7 Confirm Seal` opened | `"Confirm Seal Talisman Treasure dialog: <N> seasons, <Ink> spirit stones escrowed, <Exhaustion> seasons exhaustion risk."` | `LIVE_ASSERTIVE` | On modal open |
| `Look-only lock` active | `"Look-only mode active: <blocker.reason>."` *(for any non-`"none"` `pending_blocker().kind`: `life_over → perk_pick → event → mercy`)* | `LIVE_POLITE` | On open while blocker pending |

### Typography, Photosensitivity & Cognitive Load Assessment

- **Text Floors**: Minimum `16 px` for all HUD/panel labels and `16 px` outlined `×N` / `2/3` Inventory card badges; `14 px` minimum for secondary `Breakdown` lines inside tooltips; `11 px` Literata tabular numerals strictly on in-fight `32–50 px` Combat tiles (`art-bible.md §7.6`).
- **Photosensitivity**: Strict `≤ 3 flashes/s` cap across seal shimmer, ash-burn, and Fight Screen *Phù Bảo* impacts; Reduced Motion disables all flashes and animations cleanly.
- **Cognitive Load Mitigation (`7±2` Rule)**: `TalismanScreen` limits active top-level cognitive chunks to **5** at once: (1) Venue Banner, (2) Template & Tier Selection, (3) Material & Catalyst Satisfied/Shortfall Block (smart-defaulted so 90% of draws require zero manual math), (4) 5-line Pure-Peek Preview Summary, and (5) Single Action Commit. Deep formulas (F1–F7 terms, 8 R2–R4 sourcing hints, excluded seal arts) stay tucked behind collapsible drawers and `TooltipLayer` `Breakdown`s.

---

## 13. Localization Considerations (`ADR-0010`)

- **100% `Loc` / `LocaleFormat` Routing**: Every player-facing string in `TalismanScreen` and cross-screen touchpoints routes through dependency-injected `loc.t()`, `loc.tn()`, `loc.resolve_data()`, and `loc.fmt.*` (never bare `tr()`/`tr_n()` or Autoload `Loc`). Numbers follow active locale grouping/decimal rules (`1,240` / `80.7%` in EN; `1.240` / `80,7%` in VI).
- **`+40%` Expansion & `en_PSEUDO` Verification**: Every layout-critical button, tab, badge, and warning banner accommodates **`+40%` text expansion** (tested via `ADR-0010` BBCode-safe `««...»»` `en_PSEUDO` mode and full Vietnamese localization) without truncation or overlap at both `1280×720` and `1920×1080`.
- **Vietnamese Diacritics & Search**: Enforce `1.35 <= effective_line_height / px <= 1.55` so stacked Vietnamese uppercase diacritics (e.g., *PHÙ BẢO*, *HỎA CẦU PHÙ*, *PHÁ CẢNH PHÙ*, *ẨN THÂN PHÙ*) never clip top/bottom. Template and pattern search routes through Foundation `TextNorm.fold()` so `"hoa cau"` matches `"Hỏa Cầu Phù"`.
- **IME Safety**: Search `LineEdit` activates `InputGuards.is_text_input_active()` (guarded by `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`), suppressing single-letter hotkeys during Vietnamese Telex/VNI composition; first `Esc` cancels composition / blurs input.
- **Single-Locale Runtime Controls & Terminology / RTL Note**: At runtime, tabs, headings, buttons, and item names render **one active locale at a time** via `loc.t()` (e.g., `"Draw Talismans"` in `en` or `"Họa Phù"` in `vi` — NEVER combined EN+HV strings on the same tab button; parenthetical Hán-Việt terms in this spec are authoring annotations only). **Đạo Đồ** stays Hán-Việt first; zero text baked into images (`art-bible.md §1`). Supported Alpha locales (`en`, `vi`) are LTR; all layout boxes use Godot Flow/Box containers so future RTL mirroring flips horizontal containers cleanly while keeping numeric signs/units intact.

### String & Character Budget Table

| UI Element | `loc.t()` Key | EN Baseline (chars) | Max Chars (Layout) | `+40%` Budget | Overflow Behavior | Risk |
|---|---|---|---|---|---|---|
| Blind Fight Header Badge (`FightScreen`) | `ui.talisman.fight.blind_badge` | `"Blind · Prep OFF"` (16) | `24` (`<= 40` post-expansion cap `fight-screen.md:338`) | `23` (fits `<= 24`) | Single-line badge; full sentence lives in Combat Log | **HIGH PRIORITY** |
| Tab 1 / 2 / 3 Labels (`T2`, single active locale) | `ui.talisman.tab.draw` / `.patterns` / `.seal` | `"Seal Talisman Treasure"` (22) | `32` | `31` | Wraps to 2 lines max on `1280×720`; full name in tooltip | **HIGH PRIORITY** |
| Primary Focus Button (`T5`) | `ui.talisman.action.set_focus` | `"Set Season Focus: Inscribe Talisman"` (35) | `52` | `49` | Wraps to 2 lines inside pinned footer; min `40 px` height | **HIGH PRIORITY** |
| Z7 Confirm Seal Button | `ui.talisman.action.confirm_seal` | `"Confirm Seal"` (12) | `20` | `17` | Single line; button auto-widens up to `240 px` | **HIGH PRIORITY** |
| `Safety Latch` Toggle (`FightPrep`) | `ui.talisman.latch.safe` / `.armed` | `"SAFE"` (4) / `"ARMED"` (5) | `12` | `8` | Single line inside toggle pill; full explanation in helper line | **HIGH PRIORITY** |
| `T1` Venue Banner | `ui.talisman.venue.*` | `"Cave Abode — Spirit-Brush Altar L2 (+8 success · 5.4% ink · non-stacking)"` (73) | `112` | `103` | Wraps cleanly to 2 lines inside sticky `T1` header | Medium |
| Z5 Sealing Progress Strip | `ui.talisman.z5.sealing_progress` | `"Sealing Talisman Treasure: season 2 of 3"` (40) | `64` | `56` | Single/two-line strip in Z5 beside focused latched Stop | **HIGH PRIORITY** |
| `CombatTab` Blind Auto-Arm Helper | `ui.talisman.combat.blind_auto_arm_help` | `"Applies to Blind fights only; Foreseen & Ambush fights always start SAFE on Fight Preparation."` (94) | `144` | `132` | Wraps 2–3 lines inside collapsible Guard & *Phù Bảo* Inspector | Medium |
| `InventoryWindow` Status Badges | `ui.talisman.status.*` | `"Breakthrough (Toggle in Preview)"` (32) | `48` | `45` | Wraps to 2 lines in `Selected` pane; never on `116×132` card | Medium |
| `Sealing Exhaustion` Countdown | `ui.talisman.exhaustion.countdown` | `"Sealing Exhaustion — 4 seasons remaining"` (40) | `60` (`>= 58`) | `56` | Wraps cleanly in tooltip & header chip | Medium |
| Insufficient Season Time Banner (`< 50%`) | `ui.talisman.warn.insufficient_season` | `"Requires at least 50% of the season remaining (currently 40%)"` (61) | `104` (`>= 100`) | `86` | Multi-line wrapped amber `⚠` banner (`NP-5`, up to 2–3 lines) | Medium |
| Amber `⚠` Warning Banners (Surplus / Split / Cap) | `ui.talisman.warn.surplus` / `.origin_split` / `.cap_trunc` / `.unguarded_pb` | `"Surplus 5 LT material value not refunded."` (41) | `96` | `58` | Multi-line wrapped parchment banner (`NP-5`, up to 3 lines) | Medium |
| Floating Blood-Essence Indicator | `ui.talisman.fight.blood_essence_float` | `"-120 Blood-Essence"` (18) | `28` | `26` | Single-line floating combat label over health bar | **HIGH PRIORITY** |
| Template / Art Row Names (`T3`) | `data.talisman.<id>.name` | `"Diamond-Body Talisman"` (21) | `36` | `30` | Wraps 2 lines, then `…`; full name in `Item tooltip` | Low |
| `Breakdown` Step Labels (`T4`) | `ui.talisman.breakdown.*` | `"Spirit-Brush Altar L2"` (21) | `44` | `30` | Label wraps left column; tabular value pinned right | Low |

---

## 14. Acceptance Criteria

Every criterion below is self-contained and binary-verifiable by a QA tester without consulting another document.

- [ ] **AC-UX-TL-01 `[Performance]` Open & Preview Latency**: Triggering `TalismanScreen` from Map Z5, `AbodeScreen`, `ProvincePanel`, or `InventoryWindow` renders its first visible frame within **`200 ms`** on minimum-spec hardware, builds the `GameQuery.talismans()` + `GameQuery.talisman_preview()` view in **`<= 50 ms`** headless, and maintains **`<= 16.7 ms`** main-thread frame time (`never > 33 ms`) while scrolling `T3`/`T4` or switching templates and tiers.
- [ ] **AC-UX-TL-02 `[Layout / Multi-Resolution]` `1280×720` & `1920×1080` + `UiScale` Floor**: Retained screenshots in `production/qa/evidence/talisman-screen-[res]-[scale].png` verify zero overlapping controls, zero clipped Vietnamese diacritics, and zero horizontal scrollbars across: (a) `1920×1080` at `100%` and `150%` `UiScale`, and (b) `1280×720` at `100%` and `75%` `UiScale`. At `1280×720` (`< 1500 px` compact threshold), `T3` and `T4` stack cleanly into one vertical scroll column; body text stays `>= 16 px` and tooltip detail `>= 14 px` at `100%+`; workshop hit targets measure `>= 36×36 px` and Fight Screen talisman tiles/chips `>= 32×32 px`.
- [ ] **AC-UX-TL-03 `[Architecture / ADR-0006 & ADR-0007]` Pure-Peek Reads, `TurnController` Focus Ownership, & `BackgroundCall` Busy Guard**: Opening `TalismanScreen`, browsing all 3 tabs, changing tiers, invoking smart-default or manual material pickers, inspecting every `Breakdown` tooltip, AND clicking `"Set Season Focus: Inscribe Talisman"` (routing strictly through UI-owned `TurnController.choose_draw_talisman(params)` until Map `End turn` dispatches `## Action. draw_talisman(params)` via `BackgroundCall`) leave `GameSession.to_dict()` and `session.rng` **byte-identical** before and after. All `GameSession` stepped sealing methods (`multi_begin`, `multi_step`, `multi_continue`, `multi_end`) are classified as `## Action.` (never `## Job.`), every action returns `result.events` as `Array[Dictionary]` (`[{kind: "...", ...}]`), and all 8 proposed `ADR-0006` D2 actions (`learn_talisman_pattern`, `slot_talisman`, `set_talisman_guard`, `set_phu_bao_blind_auto_arm`, `set_fight_prep_talisman`, `set_phu_bao_safety_latch`, `toggle_utility_talisman`, `cancel_sealing_job`) and 6 proposed `ADR-0006` D3 `GameQuery` reads have passing unit tests. While any `BackgroundCall` action (`draw_talisman`, `multi_begin`, `multi_end({cancel_sealing: true})`, `cancel_sealing_job`, `learn_talisman_pattern`) is running, `TooltipLayer.busy.call() == true` (wired to the host's `BackgroundCall` guard `Callable`, `ADR-0005:159`), zero `GameSession` reads occur, mutating controls ignore clicks, and `TalismanScreen` has zero signal connections to `GameSession` (consuming `result.events` only).
- [ ] **AC-UX-TL-04 `[Tooltips / ADR-0005]` Custom Nested `TooltipLayer` & `Breakdown` Formatting**: Automated scan confirms zero Godot built-in `tooltip_text` / `set_tab_tooltip` / `set_item_tooltip` calls in `TalismanScreen`. Every derived metric (Success `%`, Spirit Ink Cost, Expected Yield, Combat/Utility Payload, Sealer Mastery Bonus) opens a lockable `TooltipLayer` via hover (`300 ms` delay, `1,000 ms` lock bar), middle-click, keyboard `Q`/`F2`, or Gamepad `Y`, renders from structured `Breakdown.to_dict().steps` (never `Breakdown.lines()`), nests up to `5` levels with breadcrumb from level 3, and discloses `pb_windup`, `qi_cost`, and `50%` blood-essence HP cost/risk directly on **level 1** for any *Phù Bảo* with `gap >= 1`.
- [ ] **AC-UX-TL-05 `[Core Flow]` 1-Season Draw Focus, `< 50%` Season Gate, Smart-Default vs. Manual Picker, & 8 R2–R4 Sourcing Hints**: On Tab 1, selecting a Fire talisman with mixed materials and both a cheap herb (`11 LT`) and a rare herb (`3,000 LT`) auto-selects the cheap herb (never burning the rare herb first); clicking `[Pick Manually…]` assigns substrates and at most `1` catalyst via clicks/keyboard (zero drag required) and displays amber `⚠` warnings for surplus-material non-refund and Origin Market stack splits; submitting `linh_thach_khoang`, below-`min_rarity` padding, `> 1` catalyst, or insufficient spirit ink disables the commit button and shows an exact `2.0 s` `Refusal note` with `0` spend; when `focus_yield_share < 0.50` (`time-and-turn.md:200` Rule 9 Group 3), Tab 1 displays the amber `⚠` notice `"Requires at least 50% of the season remaining (currently X%)"` and disables/refuses `"Set Season Focus: Inscribe Talisman"` (surfacing `TurnController.can_do("draw_talisman")` refusal for this season); expanding `[▸ Where to source R2–R4 materials (8)]` lists all 8 R2–R4 materials with biome/market hints and the `6,000 LT` R4 shelf-cap note; clicking `"Set Season Focus: Inscribe Talisman"` (wood/brass) when eligible routes through `TurnController.choose_draw_talisman(params)` (zero `GameSession` write on click) and returns to MapScreen with Z5 focus armed and `0` seasons elapsed until Map cinnabar `End turn` is pressed.
- [ ] **AC-UX-TL-06 `[Navigation / Locked Preview]` Focusable Tab 3 Below Core Formation & Unlocked Sealing Gates**: Below Core Formation (`realm_index < 2`), the `Seal Talisman Treasure` tab remains visible, keyboard/gamepad-focusable, and selectable, displaying live `✓`/`✗` gate status (`Core Formation`, `Way of Talismans L5`, `Pattern Known`) with its commit button disabled. At Core Formation+, Tab 3 lists only whitelisted direct-hit arts (moving pure `over_time`, `soul`, `ward`, `heal`, `escape`, and `body_cost_share > 0` arts into the expandable Excluded Arts list), disables sealing with exact countdown `"Sealing Exhaustion — N seasons remaining"` when exhausted (also shown in Z1 cultivation-speed Breakdown), and when `focus_yield_share < 0.50` (`time-and-turn.md:200` Rule 9 Group 3) displays the amber `⚠` notice `"Requires at least 50% of the season remaining (currently X%)"` and disables/refuses `"Seal Talisman Treasure…"`.
- [ ] **AC-UX-TL-07 `[Multi-Season / Escrow Restoration]` Z7 Decision Window, Save/Reload Persistence, & Cancel/Death Restoration**: Clicking `"Seal Talisman Treasure…"` opens the modal Z7 Decision Window displaying requirements, `2/3/4`-season duration, `before → after` stones/`reserved_ink`/`reserved_items`/lifespan, live expected outcome (including success and fail XP), `Sealing Exhaustion` worst risk band, and all 7 stop triggers. Pressing cinnabar `[[Confirm Seal]]` dispatches `## Action. multi_begin("seal_phu_bao", params)` and closes `TalismanScreen` back to MapScreen where Z5 displays `"Sealing Talisman Treasure: season X of Y"` with a focused latched Stop (`Esc`/`B`). Reopening Tab 3 shows the Active Sealing Job Panel with `reserved_ink` escrow chip and `🔒 Reserved` items (which `Market.sell` refuses). Saving and reloading while paused on a blocking event preserves all 8 `sealing_job` fields intact so **Continue** finishes `pending_resolution == true` in `0` extra seasons; confirming `[Cancel Sealing]` (via `multi_end({cancel_sealing: true})`, or proposed `cancel_sealing_job()` post-reload when `_multi_run` is detached) OR dying on any path prior to estate settlement (`_settle_player_purse` & `items_on_death`) atomically restores `reserved_ink` onto **both DB (`p_rec["linh_thach"]`) and live (`player.linh_thach`) purse**, unflags and re-merges `reserved_items` by `stack_key`, clears `sealing_job = null`, and applies `0` `Sealing Exhaustion` (`ΔM == 0`).
- [ ] **AC-UX-TL-08 `[Error / Lock State]` Partitioned `Look-only lock` Across Full `pending_blocker()` Precedence**: While `GameSession.pending_blocker().kind != "none"` (enforcing full precedence `life_over → perk_pick → event → mercy → none`, explicitly including `pending_perk_offer` / `perk_pick_waiting`, blocking modal events [even minimised to Z1a], and mercy decisions), `TalismanScreen` displays the `🔒 Look only` banner naming `<blocker.reason>` and disables `Set Season Focus`, Tab 2 `Learn Pattern (0 Seasons)`, `Seal Talisman Treasure…`, and `Cancel Sealing` with reason tooltips while keeping browsing, tier previews, Sourcing Hints, and tooltips live; `CombatTab` slot/guard edits, `InventoryWindow` `Learn Pattern`, and Breakthrough toggling/triggering are likewise locked, whereas in-context Event Card (`than_hanh`/`an_than`) and Foreseen/Ambush Fight Preparation (`Prep` & `Safety Latch`) toggles remain **interactive and functional**.
- [ ] **AC-UX-TL-09 `[Cross-Screen Touchpoints]` Combat Pouch, Fight Prep, Fight Screen (`run_pb_charges`), & Travel Toggles**: (a) `"Manage Combat Pouch ›"` opens `CombatTab` with Dedicated Talisman Slots (`"Outside Formation"`) docked under Plain Slots without crushing `C2` Board at `1280×720`, Guard presets + Blind Auto-Arm helper note + amber `⚠` unguarded/always-true *Phù Bảo* warning; (b) Fight Prep initializes Offense/Defense Prep `OFF` (`huyen_thuan_phu` disabled without a shield-payload ward) and *Phù Bảo* Safety Latch `SAFE` with `gap >= 1` blood-essence risk disclosure; (c) Fight Screen displays `<= 24`-char `"Blind · Prep OFF"` header badge, `STATUS`-row `pb_windup` progress bar, labelled `"-N Blood-Essence"` floating HP loss, live multi-wave Heavenly Tribulation `run_pb_charges` & `run_remaining`, and Post-Fight `Talismans Used` surfacing every applicable non-fire reason from the complete 8-reason set: `Safety Latch SAFE`, `Blind Auto-Arm OFF`, `Readiness timer not elapsed`, `Guard not met`, `Blocked by Curse (Silence / Charmed / Sleep)`, `Insufficient Spiritual Power / Health for Blood-Essence`, `Interrupted during windup`, and `Stock exhausted`; (d) Travel Focus Comparison provides opt-in `suc_dia` (`disabled` on Teleport Arrays) & `an_than` toggles with amber `⚠` cap-truncation warnings for trips `> 2.0` seasons or `> 3` stretches.
- [ ] **AC-UX-TL-10 `[Visual / Art Bible]` Palette Contrast, Distinct Tile Grammars, & `PlaceholderArt`**: Contrast audit on screenshots verifies `>= 4.5:1` body text and `>= 3.0:1` controls/focus rings, specifically: (a) rarity names on Parchment `#E3D4AE`–`#D8C7A0` use `LinkStyle.style_of("item", r, "paper")` (`5.48:1–10.72:1`, PASS `>= 4.5:1`); (b) item tile frames on dark tile ground `#1B120C` use `LinkStyle.style_of("item", r, "wood")` (`>= 3.0:1` WCAG SC 1.4.11, PASS — zero dark `"paper"` rarity hexes on `#1B120C` [which measure `1.17:1–2.02:1`] or directly on rosewood `#2A1A12`); (c) zero brass `#C9A25A` directly on parchment (`1.5:1` banned); (d) cinnabar `#84191B` strictly on Map `End turn` and Z7 `Confirm Seal` only; (e) distinct Inventory (`64 px` rarity tile, `2/3` numeral only on cards, `● ● ○` in `Selected` pane only) vs. Combat (`kim_cuong` `#BFB39A` chamfered ward + stacked-bar badge; `than_hanh` `#B08D57` + diamond mark; interior-only monochrome *Phù Bảo*) vs. Formation (bronze ring) tile grammars; and (f) **`PlaceholderArt`** (magenta stripes + `"PLACEHOLDER"` tooltip) whenever an icon file is missing.
- [ ] **AC-UX-TL-11 `[Input Completeness]` Keyboard-Only, Mouse-Only, & Gamepad Partial Navigation**: A QA tester completes a full draw-focus setup, manual material override, locked Tab 3 inspection, and Z7 `Confirm Seal` cancellation using: (a) Keyboard alone (`Tab`/`F6`/`Ctrl+Tab`/Arrows/`Enter`/`Q`/`Esc`, with IME text input suppressing single-letter hotkeys), (b) Mouse alone (hover, middle-click lock, click-to-assign, scroll wheel, right-click no-op), and (c) Gamepad alone (D-pad, `LT`/`RT` tabs, `A`/`B`/`Y`, `R3` Inspect mode, plus unplug/replug verifying graceful Toast fallback).
- [ ] **AC-UX-TL-12 `[Accessibility]` Standard Tier, AccessKit Announcements, Colorblind Mode, & Reduced Motion**: With NVDA/AccessKit enabled, every tab (including locked Tab 3), template row, material slot, disabled control, `Reply strip`, `Refusal note`, and Z7 modal announces its exact name, role, state, and live-region message (`LIVE_POLITE` / `LIVE_ASSERTIVE`); Coblis Red-Green simulation confirms zero information lost (every element, rarity, tier, charge, polarity, and warning has a non-color backup); Reduced Motion (`setting == on` OR `DisplayServer.accessibility_should_reduce_animation() == 1`) converts every drawer, modal fade, bar ease, and flash to `0 ms` instant state updates with `<= 3 flashes/s` everywhere.
- [ ] **AC-UX-TL-13 `[Localization]` `+40%` `en_PSEUDO` Expansion, Single-Locale Tabs, & Diacritic Folding**: Switching locale to `en_PSEUDO` (`+40%` expanded strings via dependency-injected `loc.t()`) and `vi` (Vietnamese with stacked diacritics) renders one active locale per control (never combined EN+HV tab labels), produces zero `[MISSING:...]` keys, and produces zero overflow/clipping on `T1` Venue Banner, `T2` tabs, `T5` primary buttons, `Safety Latch` toggles, `<= 24`-char Blind Fight header badge, Z5 Sealing Progress Strip, `CombatTab` Blind Auto-Arm helper, `Sealing Exhaustion` countdown, `50%` season-remaining warning, and amber warning banners at `1280×720` and `1920×1080`; typing `"hoa cau"` in `T2` search highlights `"Hỏa Cầu Phù"` via `TextNorm.fold()`.

---

## 15. Open Questions & New Pattern Proposals

### New Pattern Proposals (to add to [interaction-patterns.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/ux/interaction-patterns.md))

| # | Proposed Pattern / Amendment | Nearest Existing Pattern | Why Needed & Reuse Scope | Target Owner |
|---|---|---|---|---|
| **NP-1** | **Multi-Material Substrate & Catalyst Slot Picker** | `Inline chooser` + `Rarity-framed item tile` + `Stat bar` | Decouples qualifying structural mass (`V_struct / V_mat` with `min_rarity` floor) from an optional single-unit catalyst slot (`V_cat`) with deterministic `[Smart Default]`, click-to-assign manual override, amber surplus/origin warnings, and inline R2–R4 sourcing hints. Directly reusable in Alchemy (`#15`) and Artifact Refining (`#16`). | `ux-designer` |
| **NP-2** | **Locked Preview Tab** *(amendment to `Tab bar`)* | `Tab bar` (`interaction-patterns.md:516–529`) | Existing `Tab bar` leaves inapplicable tabs out rather than greying them; progression-gated crafting tabs (like Core Formation *Phù Bảo* Sealing or Natal Artifact Forging) must remain **visible, focusable, and selectable** so keyboard/gamepad/screen-reader players can discover unlock requirements early. | `ux-designer` |
| **NP-3a** | **Safety Latch Toggle** | `Confirm in place` + `Status chip` | High-stakes two-state `SAFE ↔ ARMED` opt-in guard with inline risk disclosure (`pb_windup`/`qi_cost`/blood-essence) and explicit uppercase state text + glyph. Reusable in *Phù Bảo* Fight Prep and future high-risk emergency consumables/triggers. | `ux-designer` |
| **NP-3b** | **Escrow Chip** | `Status chip` + `Stat bar` | Persistent escrowed-resource readout pill (`reserved_ink` / `reserved_items`) stating exact Cancel and Death restoration guarantees (`reserved_ink` restored onto both DB `p_rec["linh_thach"]` and live `player.linh_thach` purse, and `reserved_items` unflagged/re-merged prior to estate settlement). Reusable in multi-season crafting and Market consignments/auctions (`#20`). | `ux-designer` |
| **NP-4** | **Partitioned `Look-only lock`** *(amendment to `Look-only lock`)* | `Look-only lock` (`interaction-patterns.md:232–240`) | Clarifies that while out-of-band workshop/loadout/learn mutations lock whenever `GameSession.pending_blocker().kind != "none"` (`life_over → perk_pick → event → mercy`), **in-context toggles hosted on the active blocking event itself** (Event Card flee/stealth slips and Foreseen/Ambush Fight Prep toggles & Safety Latch) stay explicitly allowed. | `ux-designer` |
| **NP-5** | **Inline Warning Banner** | `Refusal note` (distinct persistent non-blocking counterpart) | Persistent, non-blocking amber `⚠` warning strip (`#6E4600` on parchment / `#E0A040` on rosewood, focusable for screen readers, clearing only when the underlying condition changes — unlike timed `2.0 s` `Refusal note`). Reusable for surplus-material non-refund, Origin Market stack splits, R4 shelf caps, `focus_yield_share < 0.50` notices, travel cap truncation, and unguarded *Phù Bảo* warnings. | `ux-designer` |

### Open Questions

| # | Question | Owner | Target Resolution | Status |
|---|---|---|---|---|
| 1 | **Per-Feature Accessibility Matrix & `11 px` Fight Tile Exemption**: Add a dedicated **Talismans (`#18`)** row to [accessibility-requirements.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/accessibility-requirements.md) §Per-Feature Accessibility Matrix summarizing visual (rarity/element/neutral Combat tiles), motor (click-to-assign material picker, latched Stop), cognitive (5-chunk workshop + smart-default + `Breakdown`), and auditory backups, AND log the **Art Bible §7.6 `11 px` in-fight combat-tile badge exemption** in `accessibility-requirements.md` §Known Intentional Limitations. | `ux-designer` | Pre-Production UX review closeout | Open (back-link owed) |
| 2 | **Sibling UX Spec Back-Links & `hud.md:38` Reconciliation**: Mirror the §5.7 cross-screen touchpoints into [inventory.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/ux/inventory.md) (replacing line 122 `"used automatically"` note with role badges + `"Open Workshop"` + `Learn Pattern`), [diagram-editor.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/ux/diagram-editor.md) (`C1–C5` Dedicated Talisman Slots + Guard/*Phù Bảo* Inspector), [fight-screen.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/ux/fight-screen.md) (`STATUS` `pb_windup`, blood-essence float, `run_pb_charges`, `<= 24`-char Blind badge), and [hud.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/ux/hud.md) (partitioned `Look-only lock` exemptions, `seal_phu_bao` Z5 progress, AND explicitly reconciling **`hud.md:38`** [which allows choosing next season's focus while a blocking event waits] vs. **`talismans.md:40` / `AC-TL-14a`** [which locks `TalismanScreen` draw/seal under `Look-only lock`] during `hud.md` sync). | `ux-designer` | Before UI Epic creation (`/create-epics`) | Open (back-links owed) |
| 3 | **Screen Reader Nested `LinkButton` Navigation Inside `Breakdown`s**: Confirm during Godot 4.7.1 greybox verification whether NVDA announces `HFlowContainer` `LinkButton` words smoothly inside multi-line `Breakdown` tooltips (mirrors `accessibility-requirements.md:283`). | `ui-programmer` | M1 UI Greybox Verification | Open |
| 4 | **Custom Guard Editor Grammar Cap**: Confirm maximum predicate count (recommended: 1–2 AND/OR conditions using Combat's existing guard vocabulary) in the `CombatTab` Guard Inspector so `1280×720` `C3` drawer height remains bounded without vertical crowding. | `ux-designer`, `gameplay-programmer` | M1 Talismans UI Story Readiness | Open |
