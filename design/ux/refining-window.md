# UX Spec: Artifact Refining (`RefiningWindow`)

> **Template**: UX Spec
> **Status**: **Approved 2026-11-30** (independent Round 2 `/ux-review`: 0 blockers, 0 advisories; 12/12 Round 1 issues closed)
> **Author**: ux-designer
> **Last Updated**: 2026-11-30
> **Journey Phase(s)**: Mid-to-Late Cultivation Loop (Qi Refining through Deity Transformation; no `design/player-journey.md` exists yet — tracked in Open Questions)
> **Screen / Flow Name**: `RefiningWindow` (`FullScreenHost` workbench, plus cross-window integration contracts for `InventoryWindow`, `CharacterWindow`, `MarketWindow`, and `AbodeScreen`)
> **Platform Target**: PC (Desktop — Keyboard + Mouse; Gamepad Partial; Touch None) *(matches `design/ux/hud.md` Platform Adaptation and `design/accessibility-requirements.md`)*
> **Accessibility Tier**: Standard (committed — `design/accessibility-requirements.md`, plus reduced motion and menu/panel AccessKit screen-reader support)
> **Source GDD**: `design/gdd/artifact-refining.md` (#16 — Approved Round 4, 2026-11-29)
> **Related GDDs**: `design/gdd/item-database.md` (#13), `design/gdd/market.md` (#20, `:47, :220` closed/embargoed guard), `design/gdd/sects.md` (#26, `:765` hostile `st <= -30` refusal), `design/gdd/cave-abode.md` (#47), `design/gdd/provinces.md` (#48), `design/gdd/dao-do.md` (#10, Cap `#3` & `#14`), `design/gdd/time-and-turn.md` (#4, Rule 2, Rule 9 Group 3, Step 9b), `design/gdd/localization.md` (#34, Rule 12 & Rule C1)
> **Related ADRs**: `ADR-0005` (`TooltipLayer`, `TooltipChain`, `EscRouter`, `UiScale`, AccessKit), `ADR-0006` (`GameQuery`/`StateSnapshot`/`Advisor` pure-peek read boundary, `TurnController` busy guard, `BackgroundCall` off-thread jobs, zero UI-owned state), `ADR-0010` (`+40%` expansion budget, dependency-injected `loc.t()`/`loc.tn()`/`loc.resolve_data()`/`loc.fmt.*`, `TextNorm.fold()`, IME, busy locale-switch guard), `ADR-0011` (Save/Load persistence & legacy `nurtured_id` migration), `ADR-0013` (structured `Breakdown` tooltips & ephemeral `StatSheet`), `ADR-0014` (`S0` Step 9b Natal tick & indexed `WorldDB` reads)
> **Related UX Specs**: `design/ux/hud.md`, `design/ux/interaction-patterns.md`, `design/ux/inventory.md`, `design/ux/abode-screen.md`, `design/ux/character-sheet.md`, `design/accessibility-requirements.md`

---

## 1. Purpose & Player Need

**The player arrives at this screen wanting to** forge, upgrade, temper, or soul-attune a magic treasure (*pháp bảo*) tailored to their build while inspecting every exact probability, material requirement, affix bias, fuel line, and binding consequence before committing a full season.

Artifact refining (*luyện chế pháp bảo*, mastery Way of Artifacts [*Khí Đạo*]) is a deliberate, high-stakes investment of seasons, rare ores/beast cores, and conserved spirit stones (*linh thạch*). Without a dedicated two-column workbench that exposes every mathematical lever live before ignition, players would either hesitate to spend rare materials for fear of opaque RNG losses, accidentally overpay on Unbound Tradeable forging when crafting personal gear, waste seasons upgrading zero-stat jewellery, or lose decades of Natal Treasure (*Bản Mệnh Pháp Bảo*) nourishment through ambiguous confirmation flows.

- **The player goal**: Configure one of the five refining operations — Custom Forging (*Luyện Chế*), Repeatable Named-Item Blueprint Forging (*Đồ Phổ*), Tier Raising (*Thăng Giai*, personal or via Sect/Market Master Refiner Commission), Affix Tempering (*Tôi Luyện*, Mode A Re-temper / Mode B Elevate Grade), or Natal Treasure Attunement (*Bản Mệnh*) — tune materials and options with instant transparent previews, and deliberately commit a 1-season action (or back out at zero cost).
- **The game goal**: Enforce all `artifact-refining.md` (#16) rules, `market.md:47` embargo/hostile-sect commission refusals, `time-and-turn.md` Rule 2 (`event_waiting`) and Rule 9 Group 3 (`>= 50%` focus) locks, `ADR-0006` pure-peek and off-thread `BackgroundCall` boundaries, and `MoneyLedger` (`burn_craft` / `refining_commission`) transparency without ever mutating simulation state during configuration.

> **Terminology Rule (`localization.md` Rule C1 & `artifact-refining.md:590`)**: Because *Luyện Khí* denotes the Qi Refining realm, **all** refining titles, tabs, buttons, stat labels, and tooltips MUST use **Artifact Refining** (*Luyện Bảo* / *Luyện Chế*) and **Way of Artifacts** (*Khí Đạo*) — never bare `"Luyện Khí"` as a refining label. Only the authored province building proper noun `"Luyện khí phòng"` (`province_buildings.json`) is exempt. **Đạo Đồ** stays Hán-Việt first in all locales.

---

## 2. Player Context on Arrival

| Question | Answer |
|----------|--------|
| **What was the player just doing?** | Returning from a market run or exploration with fresh spirit ores/beast cores, returning home to their cave abode (*động phủ*) Earth-Fire Furnace (*Địa Hỏa Lò*), standing at a sect/province seat with an active `Luyện khí phòng` (`artifact_forge`), breaking through to a new realm (unlocking a higher artifact tier), learning a repeatable blueprint (*đồ phổ*), or inspecting an equipped magic treasure in `InventoryWindow` / `CharacterWindow`. |
| **What is their emotional state?** | Deliberate, analytical, and slightly cautious. Every refining commit spends a full season (`1 season`), consumes rare materials and substantial spirit stones (`linh thạch`), and may permanently soul-bind (`bound: true`) an heirloom or reset decades of Natal nourishment. |
| **What cognitive load are they carrying?** | **High** — tracking structural material value (`V_struct`) vs. catalyst element (`V_cat`), surplus ratio (`ρ`), rarity floors (`min_rarity`), grade caps (`grade_cap`), F4 affix-bias `>= 25%` thresholds, Unbound vs. Personal stone savings, safe-failure vs. billet-crack risk, and facility bonuses (home furnace vs. seat forge). |
| **What information do they already have?** | Their current realm, general spirit-stone balance (visible in the persistent Z1 top bar), which materials or heirlooms they recently acquired, and whether they are at home or at a sect seat. They do **not** have exact `p_refine` math, `E_mult`/`E_power` fuel calculations, or `V_struct` totals memorized. |
| **What are they most likely trying to do?** | (1) Forge a root-matched weapon/armour/ward at their new realm tier (often choosing Personal Soul-Imprint to save 50–65% stones); (2) craft a newly learned sect blueprint; (3) safely Tier-Raise a beloved unique/named weapon personally or via a Master Refiner Commission; (4) re-temper or elevate a rolled treasure's affixes/grade; or (5) attune/monitor their Natal Treasure (*Bản Mệnh Pháp Bảo*). |
| **What are they likely afraid of?** | Accidentally burning rare R3/R4 materials when R1/R2 would suffice; destroying an irreplaceable unique/named heirloom on a failed upgrade; accidentally binding a treasure meant for sale or a `deliver` quest; overpaying Unbound fuel for own-use gear; or wiping decades of Natal nourishment. |

**Emotional design target for this screen**: Unhurried, tactile certainty — like laying ingots and blueprints onto a lamp-lit rosewood workbench where every ounce of risk, cost, and reward is printed in crisp ink before the bellows are pumped.

---

## 3. Navigation Position

This screen lives at: **Map Screen → `FullScreenHost` (under persistent Z1 top bar & Z1a alert row) → `RefiningWindow` (4 tabs + Post-Attempt Result Card).**

```text
Map Screen (Z1–Z7)
  ├── Z1 Top Bar (persistent on FullScreenHost; resource boxes tooltip-only)
  ├── Z1a Alert Row (centred on viewport; blocking event cards open as Z7 overlay)
  └── FullScreenHost (replaces map & Z2–Z7; column_width = 1440 layout px)
        └── RefiningWindow (4 tabs: Forge | Blueprints | Upgrade & Temper | Natal Bond)
              ├── Persistent Inline R4 Radio Controls (Element Tie-Break / Multi-Variant Convergence)
              ├── Confirm in Place (Rare materials / ρ >= 2.0 / Bind-on-Forge / Bind-on-Reforge / Natal Switch)
              ├── Post-Attempt Result Card (Centre overlay over dimmed RefiningWindow after seasonal commit)
              └── TooltipLayer (ADR-0005 nested lockable tooltips & structured Breakdowns)
```

- **Host & Modal Behavior (`hud.md` Full Screens & `interaction-patterns.md` Window sizes)**: Non-modal full screen hosted in `FullScreenHost` under Z1 (`56 layout px` at `1280×720`, `84 screen px` at `1920×1080 @ 150%`). While open, the map and Z2–Z7 are hidden, End Turn is refused (`TurnController.gate()`), and Z1 resource boxes become tooltip-only (clicks do not open Z6 panels). If a blocking modal event fires after a seasonal refining commit, the Z7 event card opens over `RefiningWindow` as a modal overlay while `RefiningWindow` retains its tab and enters `Look-only` lock.
- **`EscRouter` Layering (`ADR-0005`, `esc_router.gd:22-24`, & `hud.md:788-801`)**: Every `Esc` (or Gamepad `B`) press consumes **exactly one** topmost layer in exact tooltip-first order:
  1. Covering modal (`GameMenu` / Settings / Z7 blocking event card minimize via `EscRouter.pick()`);
  2. Top locked tooltip in `TooltipLayer` whenever focus is inside a tooltip (`focus == "tooltip"`, closing one level at a time and returning focus to parent/source);
  3. Active IME composition / focused search `LineEdit` blur (`InputGuards.is_text_input_active()`);
  4. Any remaining open tooltip (`tooltip_open`);
  5. Armed `Confirm in place` disarm (returns focus to commit button);
  6. Open `R6` Post-Attempt Result Card dismiss (returns to workbench on the same tab, re-reading refreshed `GameQuery` state);
  7. Exit `RefiningWindow` (returns to previous screen/map via `back_requested` — no "uncommitted edits" prompt is needed because configuring previews mutates zero game state).
  *(Note: Element Tie-Break and Variant Convergence are persistent inline R4 radio controls — never a collapsible `Inline chooser` — so they do not sit on the `Esc` unwind stack.)*

**Reachability — all entry points**:

| Entry Point | Triggered By | Notes |
|-------------|-------------|-------|
| **Map Screen — Current Place Panel / Area Bubble / Z2 Workshop Action** | Click / `Enter` on `"Artifact Refining"` (`Luyện Bảo`) button in current place panel, current-place forge/workshop area bubble (at `artifact_forge` seats or home abode), or Z2 / hotkey | Always reachable (portable furnace works anywhere); opens at last-used tab (default Tab 1: Forge). |
| **Keyboard Shortcut (`ui_open_refining`)** | Rebindable hotkey (proposed default `F`; see Open Questions #1) | Ignored while any text input / IME is active (`InputGuards.is_text_input_active()`) or single-letter window hotkeys are toggled off. |
| **Cave Abode Screen (`AbodeScreen`)** | Click / `Enter` on `"Open Workbench ›"` button on the `earth_fire_furnace` (*Địa Hỏa Lò*) work row | Deep-links into `RefiningWindow` Tab 1 with home furnace status visible in the sticky header. |
| **Character Sheet (`CharacterWindow`)** | Click / `Enter` on the player's own **Khí Đạo** mastery row | **NPC Look-Only Guard**: strictly clickable on the player's own sheet only; on any NPC's `CharacterWindow`, the Khí Đạo row is plain read-only text and never opens `RefiningWindow`. |
| **Inventory (`InventoryWindow`) — Upgrade / Temper** | Click / `Enter` on `"Upgrade / Temper…"` verb on any owned artifact in the Selected pane | Deep-links directly into `RefiningWindow` **Tab 3 (Upgrade & Temper)** with that `item_id` pre-selected (sub-mode auto-defaults to `Tier Raise` if non-`0/0` & `tier < 4`, else `Temper Affixes (Mode A)` for rolled jewellery/T4 rolled items). |
| **Inventory (`InventoryWindow`) — Attune Natal** | Click / `Enter` on `"Attune Natal… (1 season)"` verb on any equipped artifact in the Selected pane (replaces legacy 0-season `Nurture`) | Deep-links directly into `RefiningWindow` **Tab 4 (Natal Bond)** with that `item_id` pre-selected. Disabled in `InventoryWindow` under both `event_waiting` AND `< 50%` focus. |

---

## 4. Entry & Exit Points

### Entry Table

| Trigger | Source Screen / State | Transition Type | Data Passed In | Notes |
|---------|----------------------|-----------------|----------------|-------|
| Workshop button / area bubble / hotkey | Map Screen / Place Panel | Instant open (`FullScreenHost`, `0 ms` slide; `120 ms` fade per Art Bible §7.15) | `{tab: last_tab_or_0, preselect_item_id: ""}` | Remembers last active tab & Blueprints filter chips (`interaction-patterns.md`). |
| `earth_fire_furnace` `"Open Workbench ›"` | `AbodeScreen` (`FullScreenHost`) | Full-screen swap (records `return_to = "abode"`) | `{tab: 0, return_to: "abode"}` | Exiting returns directly to `AbodeScreen`. |
| Player `CharacterWindow` Khí Đạo row | `CharacterWindow` (Z6 panel) | Full-screen open over map (closes/suspends Z6) | `{tab: 0, return_to: "map"}` | Never triggered from NPC `CharacterWindow`. |
| `InventoryWindow` `"Upgrade / Temper…"` | `InventoryWindow` (Z6 panel) | Full-screen open | `{tab: 2, preselect_item_id: item.id, return_to: "map"}` | Pre-selects artifact in Tab 3; chooses valid initial sub-mode automatically. |
| `InventoryWindow` `"Attune Natal… (1 season)"` | `InventoryWindow` (Z6 panel) | Full-screen open | `{tab: 3, preselect_item_id: item.id, return_to: "map"}` | Pre-selects equipped artifact in Tab 4 for 1-season confirmation. |

### Exit Table

| Exit Action | Destination | Transition Type | Data Returned / Saved | Notes |
|-------------|------------|-----------------|----------------------|-------|
| `"← Back to map"` button / `Esc` (at base layer) / Gamepad `B` | Map Screen (or `AbodeScreen` if `return_to == "abode"`) | Fast fade out (`80 ms`; instant under Reduced Motion) | Saves UI-local `last_tab` and Blueprints filter chips in memory only; **zero** game-state mutation | Safe, reversible exit. Focus returns to opener control if still present; when returning to Map Screen after a Z6 panel deep-link (`InventoryWindow` / `CharacterWindow`, which closed on open), focus falls back to **Z5 End Turn** or the corresponding **Z2 window button** (`hud.md:853`). |
| Post-Attempt Result Card → `"[Back to Workbench]"` *(always enabled)* | `RefiningWindow` (same tab, refreshed state) | Card dismiss (`80 ms`; instant under Reduced Motion) | Re-reads `GameQuery.refining_view()` after `_pass_season("")` | Always enabled across **all 4 tabs** (identical to `Esc` at layer 6), preventing any mouse-only dead end when `[Forge Again]` is disabled (Tabs 1–3) or hidden (Tab 4 `Natal Bond Attuned`). |
| Post-Attempt Result Card → `"[Forge Again]"` *(Tabs 1–3 repeat shortcut only; hidden on Tab 4)* | `RefiningWindow` (same tab, refreshed state) | Card dismiss (`80 ms`) | Re-reads `GameQuery.refining_view()` after `_pass_season("")` | **Post-turn safety**: disables with top-precedence reason if `event_waiting`, `< 50%` focus, or materials/stones depleted; hidden on Tab 4 (`Natal Bond Attuned`); yields if character died. |
| Post-Attempt Result Card → `"[Return to Map]"` | Map Screen (or `AbodeScreen` if `return_to == "abode"`) | Fast fade out (`80 ms`) | Seasonal refining outcome already committed via `GameSession` job | If a blocking event or death occurred during `_pass_season("")`, yields directly to Z7 Event Card or Succession screen; otherwise applies the same Z5 End Turn / Z2 fallback focus (`hud.md:853`) if the opener Z6 panel is gone. |
| Blocking Event / Death fired during `_pass_season("")` | Z7 Event Card overlay (on `RefiningWindow`) or `SuccessionScreen` | Modal overlay / full-screen cut | Committed season state | On blocking event, `RefiningWindow` stays open behind overlay in `Look-only` lock. On death, exits one-way to Succession. |
| `"Open in wiki"` inside any nested tooltip | Wiki panel (returns to map or opens wiki overlay per `hud.md`) | Standard tooltip-to-wiki handoff | `{wiki_key: term_id}` | Closes tooltip chain before opening wiki. |

---

## 5. Layout Specification

### 5.1 ASCII Wireframe

#### Desktop Base Layout (`1920×1080` at `100%` UI Scale — Two-Column `1440 px` Centered Column)

```text
+====================================================================================================+
| Z1 TOP BAR (56 layout px, persistent — resource boxes tooltip-only; Linh thạch shown here)         |
|  [◆ 42,850] [⧖ 184y] [☯ Core Form 2 48%] [⚔ 6,410] [★ —] [宗 320]      [✿ Xuân, y1204] [W] [≡]   |
|                           ( Z1a Alert Row — centred below bar if alerts open )                     |
+====================================================================================================+
|  +==============================================================================================+  |
|  | R1 TITLE & TAB BAR (Sticky — Rosewood frame, 8 px side border, brass fittings)               |  |
|  |  [← Back to map]   ARTIFACT REFINING (LUYỆN BẢO)                                             |  |
|  |  ●[ 1. Forge (Luyện Chế) ]  [ 2. Blueprints (Đồ Phổ) ]  [ 3. Upgrade & Temper ]  [ 4. Natal ]|  |
|  +----------------------------------------------------------------------------------------------+  |
|  | R2 STICKY WORKSHOP CONTEXT HEADER (Parchment inset — never scrolls; no duplicate Linh thạch) |  |
|  |  Place: Thanh Vân Cốc (Home)  │  Furnace: Địa Hỏa Lò Lv.2 (+8% div, +0.16 heat, +0.06 cut)   |  |
|  |  Seat Forge: None (Portable)  │  Khí Đạo: Lv.6/9 [███████░░░ 420/700]  │  Kim 60  Hỏa 60     |  |
|  |  Season Focus Remaining: 100% (Group 3 gate: ≥ 50% ✓)                                        |  |
|  +-------------------------------------------+--------------------------------------------------+  |
|  | R3 LEFT COLUMN (~45% = 636 px, scrolls)   | R4 RIGHT COLUMN (~55% = 772 px, scrolls + pin)   |  |
|  |                                           |                                                  |  |
|  | [ TARGET & MODE ]                         | [ PILLAR 2 LIVE PREVIEW ]                        |  |
|  |  Role: (All)(Weapon)(Armour)(Ward)        |  Flying Sword (Phi Kiếm) · Tier 2 (Linh Bảo)     |  |
|  |        (Jewel)(Utility)                   |  Origin Market (Formula I): Bắc Thành            |  |
|  |  Base: { [64px] Phi Kiếm (Sword)      ● } |  Mode: Personal Soul-Imprint (Binds Permanently) |  |
|  |        { [64px] Giáp (Armour)           } |  Element: [■ Kim] Metal (100% V_struct)          |  |
|  |  Tier: (T0) (T1) ●(T2) (T3 🔒) (T4 🔒)     |   ↳ Variant: (●) Base Kim  ( ) Phong (Wind)      |  |
|  |                                           |                                                  |  |
|  |  Forge Mode (Unbound vs. Personal):       |  SUCCESS CHANCE:  87.3%  (hover / Q: Breakdown)  |  |
|  |  ( ) Unbound Tradeable (def): 4,832 LT    |   [█████████████████░░░]  Fail burns mats & fuel |  |
|  |  (●) Personal Imprint       : 1,730 LT    |                                                  |  |
|  |      Saves 3,102 LT · Binds permanently   |  GRADE ODDS (Cap: Cực phẩm · Forge-Scarred ✓):   |  |
|  |                                           |   Phàm 0.0%│Hạ 45.6%│Trung 24.2%│Thượng 19.6%    |  |
|  | [ STRUCTURAL MATERIALS (Rarity ≥ 3) ]     |   Cực 10.6% │ Khí Vận Crit (+1 rank): 7.5%       |  |
|  |  V_struct: 910 / 450  (ρ = 2.02×)         |                                                  |  |
|  |  [Auto-Fill (Min Overshoot)]  [Clear All] | [ AFFIX WEIGHT BIAS (active at ≥ 25% V_struct) ] |  |
|  |  +-------------------------------------+  |   ↑↑ Fierce (liet): ×3.0  ↑↑ Iron Wall: ×3.0     |  |
|  |  | [56px] Hàn Thiết (R3 · ■ Kim · V65) |  |   ↑↑ Element Affinity (nguyen_to): ×3.0          |  |
|  |  |  Origin: Bắc Thành                  |  |                                                  |  |
|  |  |  Owned: 18 · Selected: 14 (V=910)   |  | [ ITEMIZED FUEL (Burned via burn_craft) ]        |  |
|  |  |  [-5][-1][+1][+5][+10] [Fill][Clr]  |  |   Base E_power (1.753×): 2,104 LT                |  |
|  |  +-------------------------------------+  |   Hỏa + Furnace Cut (−17.8%): −374 LT            |  |
|  |  | [56px] Yêu Vương Cốt (R3 · Beast)   |  |   Total Fuel: 1,730 LT  (After: 41,120 LT ✓)     |  |
|  |  |  Origin: Nam Lĩnh · V70             |  |   XP Gain: +140 XP (Fail: +70 XP)                |  |
|  |  |  Owned: 6 · Selected: 0             |  |                                                  |  |
|  |  |  [-5][-1][+1][+5][+10] [Fill][Clr]  |  |  ⚠ Advisories: ρ ≥ 2.0 · Personal Bind-on-Forge  |  |
|  |  +-------------------------------------+  |--------------------------------------------------|  |
|  |                                       ▾   | R5 PINNED COMMIT BAR (never scrolls)             |  |
|  |                                           |  [Refusal / Confirm in place strip if armed]     |  |
|  |                                           |  [[ IGNITE FURNACE · 1 SEASON · 1,730 LT ]]      |  |
|  +-------------------------------------------+--------------------------------------------------+  |
|  +==============================================================================================+  |
+====================================================================================================+
```
*(Wireframe math fixture — single self-consistent Tier 2 `Linh Bảo` example: `phi_kiem` `base_value = 20`, `value_scale = 60`, `diff_eff = 75`, `V_mat[2] = 450`, `L = 6`, `Kim = 60`, `Hỏa = 60`, `comprehension = 50`, `khi_van = 50`, `forge_scarred` `+4` + home `earth_fire_furnace` Lv.2 `+8` → `rs_total = 12`, `p_base_pp = 85.8`, `p_refine = 87.3%`; `14 × Hàn Thiết` [`R3 · Kim · V65`] → `V_struct = 910 / 450`, `ρ = 2.02×`, `s = 1.6177`, `P_pre_crit = [0.0%, 45.6%, 24.2%, 19.6%, 10.6%]`, `E_mult = 5.7613`, `E_power = 1.7533`, `fuel_cut = 17.78%` → Unbound `4,832 LT` vs. Personal `1,730 LT`, saving `3,102 LT`; `Phong` qualifies on any structural materials so the persistent inline Variant radio stays legally valid at `100% Kim`.)*

#### Compact Layout (`1280×720` at `100%` UI Scale OR `1920×1080` at `150%` UI Scale — Layout Width `< 1500 px`)

```text
+======================================================================+
| Z1 TOP BAR (56 layout px; 84 screen px @ 150% — compact ResourceBox) |
+======================================================================+
| [← Back]  ARTIFACT REFINING (LUYỆN BẢO)                              | R1 Sticky
| ●[Forge] [Blueprints] [Upgrade & Temper] [Natal Bond]                |
+----------------------------------------------------------------------+
| Thanh Vân Cốc · Furnace Lv.2 (+8% div) · Khí Đạo Lv.6/9 · Focus 100% | R2 Compact
| Kim 60 · Hỏa 60 · Seat Forge: None (Q/hover for full facility card)  | Sticky
+----------------------------------------------------------------------+
| SINGLE-COLUMN SCROLLABLE BODY (Section jumps: Target → Mats → Prev)  |
|  [ TARGET & MODE ]    (Role chips, Base list, Tier, Unbound/Personal)| R3 Stacked
|  [ MATERIALS ]        (V_struct / V_cat split on T2 & T3 Raise only) |
|  [ PILLAR 2 PREVIEW ] (Odds Breakdown, Grade Bar, Affix Bias, Fuel)  | R4 Stacked
|                                                                  ▾   |
+----------------------------------------------------------------------+
| R5 PINNED COMMIT BAR (Sticky bottom — always visible while scrolling)|
|  Odds: 87.3% │ Fuel: 1,730 LT (✓) │ [ IGNITE FURNACE · 1 SEASON ]    |
+======================================================================+
```

**Tab 1–4 Structural Notes & Variations (within the same R3/R4 two-column and compact grids)**:
- **Tab 1 — Forge (*Luyện Chế*)**: R3 filters the 22 bases across all 5 roles (`All` / `Weapon` / `Armour` / `Ward Gear` / `Jewellery` / `Utility`), defaults Forge Mode to **`Unbound Tradeable` (`bound: false`)**, shows each qualifying structural material stack's **`origin_market`**, and forbids low-rarity catalysts (`V_cat = 0`). R4 displays the computed **Formula I `origin_market`** (strictly over `V_struct`), persistent inline radio groups for Element Tie-Break (when `>= 2` base elements tie) and Multi-Variant Convergence (`Base Element (<elem>)` + one radio per qualifying owned variant root from `eligible_variants`), and a **pre-commit `0/0` jewellery `tier > 2` advisory** whenever `nhan` or `ngoc_boi` is configured at Tier 3 or Tier 4 (warning that base ATK/DEF remains `0`, Tier 2 already unlocks `grade_cap = 4` *Cực phẩm*, and jewellery cannot be Tier-Raised or Natal-attuned).
- **Tab 2 — Blueprints (*Đồ Phổ*)**: R3 holds Search box (`Ctrl+F`, `TextNorm.fold()`), filter chips (Role / Element / Grade `1–3` / `Known` / `Unknown Codex`), Blueprint list (unknown entries render as muted Codex silhouettes with sect/lineage source hints, never showing unique/non-`"craft"` items), Tier selector (`>= blueprint_min_tier[grade]`), and **two explicitly separated material sub-sections** (each row displaying its stack `origin_market`): `Structural Materials (V_struct / V_req, Rarity >= min_rarity)` and `Element Catalyst (V_cat, Rarity >= 1, element only — never pads V_struct or origin_market)`. R4 displays fixed authored modifiers/Effects/arts, computed **Formula I `origin_market`** (strictly over `V_struct`), `rho_bonus_pp` (`0` extra stone surcharge), `"Khí Vận crit disabled on named blueprints"`, `0/0` jewellery advisory if `tier > blueprint_min_tier[grade]`, Bind-on-Forge warning, and `Forge Blueprint · 1 season`.
- **Tab 3 — Upgrade & Temper (*Thăng Giai & Tôi Luyện*)**: R3 starts with a **3-way Sub-Mode Bar** (`Tier Raise` | `Temper Affixes (Mode A)` | `Elevate Grade (Mode B)`), followed by the Owned Artifact Selector (filtering/disabling ineligible items with explicit inline reason labels: `0/0` jewellery disabled on Tier Raise, named/unique/signature disabled on Modes A & B, 0-affix disabled on Mode A, `grade >= grade_cap` disabled on Mode B). On **Tier Raise ONLY**, R3 displays the **always-visible `Self vs. Master Refiner Commission` toggle** (disabled with exact reason when away from `artifact_forge`, when the seat is `Closed` [refuses all players], `Embargoed (openness == 0)` [refuses non-members, allows controlling-sect members per `market.md:47, 220`], or `Hostile (st <= -30)` [refuses player regardless of membership per `sects.md:765`], or when `tier + 1 > seat_max_tier`) AND splits materials into `Structural (V_struct)` + `Element Catalyst (V_cat)` (each material row displaying its `origin_market`). On **Modes A & B**, materials are strictly `Structural (V_struct, V_cat = 0)`, and Mode A adds a 1-Affix Lock radio group (disabled when `affixes.size() <= 1`, showing `2.0× fuel` or `Free Lock — Forge-Scarred`). R4 shows side-by-side **Before → After** `attack`/`defense`/`value` diff, explicit **`"Original treasure safe on failure"`** shield banner, Bind-on-Reforge warning (Tier Raise & Mode B only; Mode A shows `"Does not soul-bind"`), Master Commission cost split (`1.0× burn_craft + 0.5× fee`, `0 XP`), and the sub-mode cinnabar commit button.
- **Tab 4 — Natal Bond (*Bản Mệnh*)**: R3 lists all currently equipped artifacts with their slot tag (`Weapon`, `Armour`, `Extra #1`, etc.), disabling pure `0/0` jewellery, unslotted/inactive items, and the already-attuned treasure. R4 renders the **Current Natal Treasure Card** (large `96 px` icon with top-left *Bản Mệnh* `Active` / `Paused` plate, `natal_seasons` as `X years, Y seasons`, live `+X.X%` multiplier, `× 2.5` `single_artifact` combined preview if held, **Đạo Đồ Capability `#3` banner** showing `+1 extra artifact slot` keyed strictly on `c.natal_item_id != ""` [W4] and `2×` active nourishment rate, and Step 9b pause/resume rule summary) above the selected candidate preview and `Attune Natal · 1 season` cinnabar button (with switch-reset `Confirm in place` warning).

### 5.2 Layout Zones

| Zone Name | Description | Approximate Size (`1920×1080` / `1280×720`) | Scrollable? | Overflow Behavior |
|-----------|-------------|--------------------------------------------|-------------|-------------------|
| **Z1 / Z1a (Host Top Bar)** | Persistent HUD top bar (`Linh thạch`, lifespan, cultivation, rating, renown, sect contribution, season date, Wiki, Menu) + centred Z1a alert row | `100% × 56 layout px` (`84 screen px @ 150%`) | No | Fixed `hud.md` Visual Budget; boxes tooltip-only here. |
| **R1 Title & Tab Bar** | `← Back to map` button, screen heading (*Artifact Refining / Luyện Bảo*), and 4 primary tabs (`Tab bar` pattern) | `100% of 1440 px × 92 px` (`100% × 88 px` compact) | No | Tab labels tolerate `+40%` expansion; never clip or scroll horizontally. |
| **R2 Sticky Workshop Context Header** | Current place, home `earth_fire_furnace` status, seat `artifact_forge` & W4 Closed/Embargoed/Hostile status, Khí Đạo `L/9` + XP bar, `Kim`/`Hỏa` purities, remaining season focus `%` | `100% of 1440 px × 84 px` (`100% × 72 px` compact) | No | Compact folds verbose furnace sub-bonuses into hover/`Q` tooltip; keeps `>= 16 px` primary readouts. |
| **R3 Configuration Column (Left)** | Target picker (bases / blueprints / owned artifacts / equipped artifacts), tier & sub-mode selectors, Forge Mode or Self/Commission toggle, material picker with bulk steppers and per-stack `origin_market` | `45% width × remaining height` (`100%` stacked in compact) | Yes (vertical only; `▾` fade cue) | Vertical scroll only; horizontal scroll never shown (`Window sizes` pattern); long names wrap or elide with full name in tooltip. |
| **R4 Preview Column (Right)** | Live Pillar 2 preview: selected target card, computed Formula I `origin_market` (Tabs 1–2), element & persistent inline tie-break/variant radios, `p_refine` + `Breakdown` link, Grade Odds Bar or Before/After Diff, F4 Affix Bias list, Itemized Fuel (`burn_craft` / `refining_commission`), Advisories | `55% width × remaining height minus R5` (`100%` stacked in compact) | Yes (vertical only; `▾` fade cue) | Vertical scroll only; cards wrap cleanly within `+40%` expansion budget. |
| **R5 Pinned Commit Action Bar** | Inline `Confirm in place` banner (when armed), `Refusal note` strip, summary odds/fuel pill (in compact), and primary Cinnabar Commit Button stamped `"1 season"` | `55% width × 84 px` (`100% × 80 px` pinned bottom in compact) | No | Expands vertically up to `136 px` when `Confirm in place` arms so the confirm prompt never overlaps R4. |
| **R6 Post-Attempt Result Card** | Centred modal-like overlay over dimmed `RefiningWindow` showing commit outcome (including Tab 4 `Natal Bond Attuned` variant and `Khí Đạo Level Up` banner when `leveled_up`), forged/updated/attuned item card, resources burned, XP delta, always-enabled `[Back to Workbench]`, `[Forge Again]` (Tabs 1–3 only), and `[Return to Map]` | `<= 40%` viewport width (`min 520 px`, `max 680 px`) × content height | Yes (internal body if long affixes; buttons pinned) | Follows `Centre window` pattern; never exceeds viewport height minus Z1/Z1a. |

### 5.3 Component Inventory

| Component Name | Type | Zone | Purpose | Required? | Reuses Existing Component? |
|----------------|------|------|---------|-----------|---------------------------|
| **Back to Map Button** | Wood plaque button | R1 | Exit `RefiningWindow` to map or `AbodeScreen` | Yes | Yes — `hud.md` element 26 (`Back to map`) |
| **Workbench Tab Bar** | 4-button toggle bar | R1 | Switch between Forge, Blueprints, Upgrade & Temper, Natal Bond | Yes | Yes — `Tab bar` (`interaction-patterns.md`) |
| **Workshop Context Strip** | Parchment inset bar | R2 | Show place, home `earth_fire_furnace` status, seat `artifact_forge` / W4 Closed-Embargoed-Hostile badge plate, Khí Đạo `L/9` XP `Stat bar`, `Kim`/`Hỏa` `#0B0D10`-backed labeled `Icon tile` readouts, focus `%` | Yes | Yes — `Sticky header and pinned action bar`, `Wood ground and parchment inset`, `Stat bar`, Art Bible §7.6 labeled badge plate & `Icon tile` |
| **Base / Blueprint / Artifact Picker** | Searchable list + role/element/grade filter chips | R3 | Select target base (22, Tab 1 role filter chips covering all 5 roles: `All` / `Weapon` / `Armour` / `Ward Gear` / `Jewellery` / `Utility`), blueprint (131), owned artifact, or equipped artifact; unknown blueprints show Codex silhouettes | Yes | Yes — `Searchable list`, `Rarity-framed item tile` (`PlaceholderArt` fallback when icon missing) |
| **Tier & Sub-Mode Selector** | Wood toggle pill group | R3 | Pick target tier (`0..4`) or Tab 3 sub-mode (`Tier Raise` / `Mode A` / `Mode B`); locked options show disabled outline + reason tooltip | Yes | Yes — `Tab bar` / button tiers (`interaction-patterns.md` weak-point pass) |
| **Forge Mode Side-by-Side Toggle** | 2-card radio plaque | R3 (Tab 1) | Compare **Unbound Tradeable (`bound: false`, default)** vs. Personal Soul-Imprint (`bound: true`) with live stone savings & quest/trade restriction notice | Yes | Yes — `Wood ground and parchment inset` + `Confirm in place` warning |
| **Self vs. Commission Toggle** | 2-option radio plaque (always visible on Tier Raise) | R3 (Tab 3) | Toggle Personal Tier Raise vs. Master Refiner Commission; visibly disabled with exact reason away from forge, on W4 Closed / Embargoed (non-members) / Hostile (`st <= -30`, all players) seat, or above `seat_max_tier` | Yes | Yes — button tiers + `Look-only lock` / disabled reason tooltip |
| **Material Allocation List & Bulk Steppers** | Scrollable list of stepper rows + `Auto-Fill` / `Clear` | R3 (Tabs 1–3) | Allocate qualifying `Structural (V_struct)` stacks (and separate `Catalyst (V_cat)` section on Tab 2 & Tab 3 Tier Raise ONLY) via `−5 / −1 / +1 / +5 / +10 / Fill / Clear`; every material row displays its stack **`origin_market`** | Yes | **No — New Pattern Proposed**: `Bulk quantity stepper` (reuses `Rarity-framed item tile` inside row; see Section 15) |
| **Element Tie-Break & Variant Convergence Radios** | Persistent inline radio groups | R4 (Tab 1) | Resolve exact base-element `V_struct` ties (default `kim→moc→thuy→hoa→tho`) and select variant convergence via radio group (`Base Element (<elem>)` + one radio per qualifying owned variant root from `eligible_variants`: `loi`, `bang`, `quang`, `am`, `hon_don`, `phong`; never a collapsible chooser) | Yes | Yes — persistent inline radio plaques (`Wood ground and parchment inset`, not in `Esc` stack) |
| **Success Odds & `Breakdown` Readout** | Bold underlined number + bar | R4 (Tabs 1–3) | Display `p_refine` (`5.0%–95.0%`) with nested hover/`Q` structured `Breakdown` (`ADR-0013`), `rho_bonus_pp` line, and computed **Formula I `origin_market`** (Tabs 1–2) | Yes | Yes — `Stat bar`, `Link styles`, `Breakdown`, `Nested lockable tooltip` |
| **Grade Odds Distribution Bar** | Segmented horizontal bar | R4 (Tab 1) | Display `Phàm`–`Cực` probabilities, `grade_cap` cutoff, `forge_scarred` clamp-upward indicator, and `khi_van` crit chance | Yes | **No — New Pattern Proposed**: `Segmented odds bar` (see Section 15) |
| **F4 Affix Bias List** | Compact two-column list | R4 (Tab 1 & Tab 3 Modes A/B) | Show eligible affixes with `↑↑ ×N.N` weight multipliers when element/`resource_kind` share `>= 25%`, plus role/elementless exclusions | Yes | Yes — `Link styles`, `Nested lockable tooltip` |
| **Before/After Stat Diff & Lock Radio** | Comparison card + 1-affix radio | R4 (Tab 3) | Show `▲ / ▼` attack/defense/value deltas, Mode A 1-affix lock radio (`size >= 2` guard + `forge_scarred` `"Free Lock"` labeled badge plate), Mode B `grade_cap`, and `"Original item safe on failure"` inline text banner | Yes | Yes — `Item tooltip` comparison grammar + Art Bible §7.6 labeled badge plate / inline text banner |
| **Itemized Fuel & XP Ledger** | Tabular readout block | R4 (Tabs 1–3) | Show `E_mult`/`E_power` or `grade.power_mult`, asymptotic `Hỏa` + furnace `fuel_cut`, lock/commission surcharge (`burn_craft` vs. `refining_commission`), post-forge stone balance delta, and XP gain | Yes | Yes — `Breakdown` (`ADR-0013`), `Link styles` |
| **Natal Bond Status & Cap `#3` Card** | Illustrated item card + stat strip | R4 (Tab 4) | Show attuned artifact (`96 px` icon + top-left *Bản Mệnh* `Active`/`Paused` Art Bible §7.6 badge plate), `natal_seasons`, live `+X.X%` multiplier, `single_artifact` synergy, and W4 Cap `#3` banner | Yes | Yes — `Rarity-framed item tile`, Art Bible §7.6 top-left badge plate & inline status banner, `Breakdown` |
| **Cinnabar Commit Button & Confirm-in-Place** | Primary CommitButton (`#84191B` / `#E8D9B5`) + inline confirm strip | R5 | Arm `Confirm in place` when required (rare mats, `ρ >= 2.0`, Bind-on-Forge/Reforge, Natal switch) and execute 1-season `BackgroundCall` job; stamped `"1 season"` | Yes | Yes — `Confirm in place`, `Look-only lock`, `Refusal note` |
| **Post-Attempt Result Card** | Centred outcome overlay | R6 | Present Success / Khí Vận Crit (gilt `#5E4316` seal) / Cracked Billet / Safe Failure / Tab 4 `Natal Bond Attuned` (`0` RNG, `0` fuel, `0` XP — hiding `p_refine`/fuel/XP/`[Forge Again]`) result, `Khí Đạo Level Up` banner when `leveled_up`, item card, burned costs, XP, always-enabled `[Back to Workbench]`, `[Forge Again]` (Tabs 1–3 only), and `[Return to Map]` | Yes | **No — New Pattern Proposed**: `Craft outcome card` (reuses `Centre window`, `Rarity-framed item tile`, `Item tooltip`; see Section 15) |

**Primary focus element on open**:
- Default open (Tab 1): first enabled Base entry in R3's Base Picker (or Tab 1 button if list is filtered empty).
- Deep-link from `AbodeScreen`: Tab 1 Base Picker (with R2 Context Header announced as screen title context).
- Deep-link from `InventoryWindow` `"Upgrade / Temper…"`: Tab 3 Sub-Mode Selector (with target `item_id` already highlighted in the artifact list).
- Deep-link from `InventoryWindow` `"Attune Natal… (1 season)"`: Tab 4 Cinnabar `"Attune Natal · 1 season"` button (or the candidate's disabled-reason focus stop if ineligible).
- Empty state (e.g., Tab 2 with `0` known blueprints): the `"Show Unknown Codex"` filter toggle chip in R3 so the player immediately sees where to discover blueprints.

### 5.4 Information Hierarchy

1. **First — What am I making/upgrading, and can I legally commit right now?** (R1 active tab + R2 facility/focus context + R5 commit button state/lock reason). Prevents configuring a full recipe only to discover an `event_waiting`, `< 50%` focus, or embargo block at the end.
2. **Second — What are the exact odds, outcome range, and spirit-stone/material cost?** (R4 `p_refine` with `Breakdown`, Grade Odds Bar or Before/After Diff, Unbound vs. Personal savings, and Itemized Fuel). Satisfies Pillar 2 (*Every Number Is Bounded and Visible*).
3. **Third — How do my chosen materials shape the result?** (R3 `V_struct`/`V_cat`/`ρ` steppers + R4 Element/Convergence + F4 `>= 25%` Affix Bias). Lets builders actively optimize elements and affixes.
4. **Fourth — Risk, binding, and edge advisories** (Safe-failure shield vs. billet-crack warning, Bind-on-Forge/Reforge `deliver`/gift/sell restriction, `0/0` jewellery warning, Natal switch reset). Printed explicitly before confirmation, never buried in a nested tooltip.

### 5.5 Cross-Window Reconciliation Contracts (`artifact-refining.md:606–615`)

To keep the refining loop cohesive across sibling screens without duplicating specs, implementation of `RefiningWindow` ships with these exact targeted updates to existing specs:
- **`InventoryWindow` (`design/ux/inventory.md`)**:
  1. Add `["artifact_blueprint", "Đồ phổ"]` to `assets/data/ui_windows.json:inventory.kind_order` immediately after `["diagram_manual", "Trận đồ"]`.
  2. Expose **`"Learn Blueprint"` (`0 seasons`)** on `kind == "artifact_blueprint"` (locked on `event_waiting` ONLY; remains enabled at `< 50%` focus; disabled `"Already known"` on duplicates, keeping them tradable/giftable).
  3. Replace legacy 0-season `"Nurture"` with **`"Attune Natal… (1 season)"`** (locked on BOTH `event_waiting` AND `< 50%` focus; deep-links to `RefiningWindow` Tab 4 pre-selecting the equipped artifact) and add **`"Upgrade / Temper…"`** quick-link (deep-links to Tab 3).
  4. Render the Natal Treasure's **`Active` / `Paused`** *Bản Mệnh* micro-state badge in the **top-left corner** of the item tile (`#0B0D10` 85% plate, `1 px` `#1E2227` border, `#F4F1E8` text, `>= 11 px`, occupying `<= 30%` of tile) so it NEVER collides with bottom-right `×N` or `⚠` unslotted glyphs.
  5. Expose **`0`-LT `"Discard / Relinquish"`** restricted strictly to `kind == "artifact" && bound == true` (NEVER on non-artifact or quest-authored `bound: true` tokens), refused if referenced by an active quest stage (`"Required by active quest"`), locked on `event_waiting` ONLY (not `< 50%` focus), armed with `Confirm in place` (`"Permanently destroys bound artifact (0 LT)"`, adding Natal-reset warning if attuned and `unique_return_years = 50` notice if `unique: true`).
  6. Arm uniform `Confirm in place` on **BOTH `Unequip` AND `Equip… → Replace`** whenever unequipping or displacing `c.natal_item_id`, printing exact `natal_seasons` (`X years, Y seasons`) and `+Z.Z%` bonus to be lost.
- **`CharacterWindow` (`design/ux/character-sheet.md`)**:
  1. Display **Khí Đạo** mastery row (`L / 9`, XP progress, `refining_success`, `refine_grade_chance`): clickable to open `RefiningWindow` on the player sheet, strictly read-only on NPC sheets.
  2. Display the attuned Natal Treasure's `Active +X.X%` vs. `Paused — unslotted` micro-state badge with tooltip detailing `natal_seasons` and Step 9b auto-resume rule.
- **`MarketWindow` (`market.md`) & NPC `Give`**:
  1. Share the exact same `Confirm in place` Natal-break guard (initial focus `[Cancel]`, zero timeout) across all four `MarketWindow` outbound channels (**`Sell`**, **`Pawn`**, **`Barter`**, and **`Consign`**) alongside NPC **`Give`** whenever targeting an unbound artifact matching the authoritative predicate **`item_id == c.natal_item_id`**.
  2. Visibly disable **`Sell`**, **`Pawn`**, **`Barter`**, **`Consign`**, and **`Give`** on `bound: true` items with `"Bound — cannot be sold, pawned, bartered, consigned, or gifted; use Discard in Inventory to remove"`.

---

## 6. States & Variants

| State / Variant | Trigger | What Changes Visually | What Changes Behaviorally | Timing / Auto-Dismiss |
|-----------------|---------|----------------------|--------------------------|-----------------------|
| **Populated / Default** | Open with valid materials/items and no active blockers | Two-column workbench (or stacked compact `< 1500` layout px); live Pillar 2 preview populated; Cinnabar Commit Button enabled when all gates pass | All selectors, steppers, toggles, tooltips, and commit actions live | Persistent |
| **Loading / Busy (Off-Thread `BackgroundCall`)** | Player confirms a 1-season refining commit (or `GameSession` is resolving a job) | Cinnabar Commit Button switches to `"Forging…"` / `"Attuning…"` with subtle static/animated ember progress strip; host (`MapScreen`) calls `TooltipLayer.close_all()` on job start; R3/R4 controls dim (`40%` frame dim, non-interactive) | `ADR-0006` / `ADR-0005` (`tooltip_layer.gd:29`) single-job guard: **zero** reads from `GameSession`; host (`MapScreen`) exposes active-job state via its wired `TooltipLayer.busy: Callable` predicate returning `true` while `BackgroundCall` runs (`RefiningWindow` never overwrites `TooltipLayer.busy`); all mutating clicks/keys discarded; live locale switches refused with `loc.t("err.busy.season_resolving")` (`ADR-0010`). Main thread stays `<= 16.7 ms` | Duration of off-thread job; shows `"Resolving season…"` if `> 300 ms` (`resolve_notice_delay`) |
| **Empty — No Qualifying Materials** | Player owns `0` materials with `rarity >= min_rarity[tier]` on Tabs 1–3 | R3 material list shows parchment empty card: `"No qualifying materials (need rarity ≥ N). Visit a market or explore resource sites."`; `Auto-Fill` disabled | Preview still shows base stats, `V_req`, and `p_refine` (at `ρ = 1.0`) so player knows what to gather; Commit disabled with material shortfall reason | Persistent |
| **Empty — No Known Blueprints** | `c.known_blueprints` is empty on Tab 2 | Blueprint list displays `"No blueprints learned yet. Earn sect blueprints or browse Unknown Codex entries below."` with `[Show Unknown Codex]` toggle focused | Player can toggle Codex silhouettes to inspect where to obtain blueprints across the 50 sects; Commit disabled | Persistent |
| **Empty — No Eligible Artifacts / No Natal Bond** | No owned artifacts for Tab 3 sub-mode, or `natal_item_id == ""` on Tab 4 | Tab 3 shows `"No eligible artifacts for <sub-mode>"` (listing ineligible items greyed below with exact reasons); Tab 4 Current Natal card shows recessed dashed slot `"No Natal Treasure attuned"` | Tab 4 lists eligible equipped non-`0/0` artifacts to attune; Commit disabled until valid target selected | Persistent |
| **Locked — Look-Only (`event_waiting`)** | Blocking modal event or pending mercy decision active (`time-and-turn.md` Rule 2) | Banner in R5 + lock icon on Commit Button (`"Resolve pending event first"`); matches `Look-only lock` pattern | All 1-season commits disabled (also locks `Learn Blueprint` & `Discard / Relinquish` in `InventoryWindow`); all tabs, material previews, and tooltips stay 100% browsable | Persists until pending event/mercy is resolved |
| **Locked — Insufficient Season Focus (`< 50%`)** | `season_time_used > 0.50` (`focus_yield_share < 0.50`, Rule 9 Group 3) | R2 focus indicator highlights with warning glyph (`⚠ Focus 40% — needs ≥ 50%`); Commit Button disabled with `"Not enough season focus remaining (< 50%)"` | Blocks **only** 1-season timed operations (Tabs 1–4 commits & `Attune Natal…`); NEVER locks 0-season `Learn Blueprint` or `Discard / Relinquish` in `InventoryWindow` | Persists until next season |
| **Error / Refusal — W4 Closed, Embargoed, or Hostile Seat (Commission)** | At an `artifact_forge` seat where any of the 3 exact W4 predicates applies: **(1) `Closed`**: refuses **all** players; **(2) `Embargoed` (`openness == 0`)**: refuses **non-members**, allows controlling-sect members (`market.md:47, 220`); **(3) `Hostile` (`st <= -30`)**: refuses the player **regardless of membership** (`sects.md:765`) | R2 displays a dark-framed badge plate (`"Seat Closed"`, `"Seat Embargoed"`, or `"Sect Hostile (st ≤ -30)"`); Tab 3 `Master Refiner Commission` toggle is visibly disabled with flat faint outline and the exact predicate's refusal line | Commission cannot be selected or committed when refused by the active predicate (controlling-sect members stay allowed under `Embargoed` if not `Closed` or `Hostile`); **Personal Tier Raising** always remains selectable and usable on the same tab (using player's own stats/portable furnace) | Persists while standing at the affected seat |
| **Error / Refusal — Gate, Eligibility, Material, Catalyst, or Stone Shortage** | Any gate fails (7-tier precedence order: **(1)** Busy → **(2)** `event_waiting` → **(3)** `< 50%` focus → **(4)** Realm / Khí Đạo level / `artifact_forge` / W4 Closed-Embargoed-Hostile / `seat_max_tier` → **(5)** Eligibility [`not known` Unknown Codex blueprint, `tier < blueprint_min_tier[grade]`, `0/0` jewellery, `grade_cap`, `tier == 4`, unique/named, 0-affix, `size <= 1` lock] → **(6)** Materials [`V_struct < V_req`, low-rarity in Custom/Temper, `linh_thach_khoang`, missing catalyst on Named/Tier Raise, `qty_take > stack.qty`] → **(7)** Insufficient `linh thạch`) | Commit Button renders as disabled flat faint outline with muted readable text (`>= 4.5:1`) naming the exact top-precedence shortfall (e.g., `"Needs 120 more structural value (rarity ≥ 3)"` or `"Needs 450 more linh thạch"`); clicking a disabled or refused control shows `Refusal note` | Zero mutation, zero season spent; `Refusal note` repeats exact shortfall in AccessKit `LIVE_ASSERTIVE` | Disabled state persistent; transient `Refusal note` lasts `2,000 ms` (`refusal_seconds = 2 s`) and reappears on hover/focus |
| **Armed — `Confirm in place`** | First press on Commit Button when any safety guard applies: materials `> min_rarity[tier]`, `ρ >= 2.0`, Personal Soul-Imprint (`bound: true`), Named Bind-on-Forge, Tier Raise / Mode B Bind-on-Reforge, or switching an active/paused Natal Treasure | R5 expands inline without opening a popup: `"Confirm: <explicit cost, binding, or Natal seasons lost>? [Confirm] [Cancel]"` with initial focus on **`[Cancel]`** for destructive Natal reset and **`[Confirm]`** for standard crafting | Second press executes `BackgroundCall`; `Esc`, `B`, `[Cancel]`, or switching tabs/inputs disarms cleanly with zero cost | **Never times out** (no timed input per `accessibility-requirements.md`) |
| **Advisory — `0/0` Jewellery Above Tier 2 (Tab 1) / Above `blueprint_min_tier` (Tab 2)** | Tab 1 selects `nhan` or `ngoc_boi` (`base.attack == 0 && base.defense == 0`) with `tier > 2` (Tier 3 or Tier 4), OR Tab 2 selects a `0/0` named jewellery blueprint with `tier > blueprint_min_tier[grade]` | R4 Advisories strip displays non-blocking pre-commit warning banner (`"⚠ Jewellery has 0 base ATK/DEF — higher tiers add +0 combat stats, Tier 2 already unlocks Cực phẩm, and jewellery cannot be Tier-Raised or Natal-attuned"`) | Advisory only (does **not** disable Commit); alerts player before spending T3/T4 materials and fuel | Persistent while condition holds |
| **Variant — Element Tie-Break / Multi-Variant Convergence** | Tab 1: `>= 2` base elements tie for max `V_struct` share, OR `eligible_variants` is non-empty (refiner holds one or more qualifying owned variant roots for the submitted constituent shares) | Persistent inline radio groups render directly inside R4 (never a collapsible chooser and not on the `Esc` stack): **(a)** tied base-element radios pre-selecting `kim→moc→thuy→hoa→tho` cycle winner, and/or **(b)** Variant Convergence radio group (`Base Element (<elem>)` default + one radio per entry in `eligible_variants`, with `phong` `1.0×` `nguyen_to` note if Wind is selected) | Updates `tie_break_elem` / `variant_elem: String`, live `#0B0D10`-backed element chip, `nguyen_to` F4 bias row, and preview immediately with zero mutation | Persistent while condition holds |
| **Variant — Natal Bond `Paused` (Step 9b Indirect Overflow)** | `c.natal_paused == true` (negative `artifact_slots` modifier drove `extra_limit == 0` at Step 9b while `natal_item_id` sat in extra pool) | Tab 4 & item tiles show top-left `Paused` Art Bible §7.6 badge plate + `"Nourishment paused (extra slots full) — X years, Y seasons preserved; bonus inactive until an extra slot re-opens"` | `natal_seasons` stays frozen (NOT reset); Cap `#3` `+1` extra slot remains keyed strictly on `c.natal_item_id != ""` (W4) | Persists until extra slot re-opens at Step 9b |
| **Post-Attempt Result Card — Success / Khí Vận Crit / Safe Failure / Cracked Billet / Natal Bond Attuned** | `BackgroundCall` finishes a 1-season refining or Natal attunement job | Centred overlay (`R6`) displays outcome banner (`Success`, `Khí Vận Crit` with gilt `#5E4316` seal on `#E3D4AE` parchment, `Safe Failure — Original Treasure Unharmed`, `Cracked Billet` in `>= 4.5:1` ink `#2B2118`, or Tab 4 **`Natal Bond Attuned`**); displays **`Khí Đạo Level Up (Lv. X → Lv. Y)`** banner whenever `leveled_up == true` (`artifact-refining.md:605`); Tabs 1–3 show roll summary (`p_refine`), item card, burned costs, XP, **`[Back to Workbench]`** (always enabled), **`[Forge Again]`**, and **`[Return to Map]`**; Tab 4 **`Natal Bond Attuned`** (`0` RNG draws, `0` fuel, `0` XP) hides `p_refine`/fuel/XP/`[Forge Again]` and shows the attuned item card (`Active`, `0` seasons, Step 9b first-tick-next-season & Cap `#3` summary) plus **`[Back to Workbench]`** (always enabled) and **`[Return to Map]`** | `[Back to Workbench]` always dismisses `R6` back to the same tab with refreshed `GameQuery` state (preventing mouse-only dead ends); `[Forge Again]` (Tabs 1–3 only) re-reads live `GameQuery` and disables with top-precedence reason if `event_waiting`, `< 50%` focus, or depleted; yields to Z7 Event Card / Succession if triggered | Card persists until player dismisses; Khí Vận crit flash `120 ms` brighten + `180 ms` ease-out (`1,000 ms` static rim under Reduced Motion); optional toast `3,000 ms` (`toast_seconds`, player-adjustable `2–6 s`) |
| **Variant — Missing Art (`PlaceholderArt`)** | Any base, named artifact, material, or furnace icon file is absent | Tile displays `PlaceholderArt` (magenta-and-ink stripes) inside its canonical rarity frame with tooltip `"PLACEHOLDER: No icon painted for this item yet."` | Identical layout dimensions and focus/click behavior; never falls back to a finished-looking stand-in | Persistent |
| **Variant — Compact (`< 1500` layout px)** | `1280×720` at `100%` scale, or `1920×1080` at `150%` scale (`layout width = 1280`) | Two columns stack vertically (`R3` above `R4`); `R2` folds secondary furnace lines into tooltip; `R5` stays pinned across bottom width with compact odds + fuel summary | All controls stay `>= 32×32` layout px (`>= 24×24` screen px at `75%` scale) with zero horizontal scroll or clipping | Persistent while layout width `< 1500 px` |
| **Variant — Controller Disconnected** | Active gamepad disconnects while `RefiningWindow` is open | Shows bottom-centre `Toast` (`"Controller disconnected — keyboard and mouse remain active"`) | Keyboard and mouse immediately take over with zero lost configuration state; focus ring stays visible on current element | `Toast` auto-dismisses after `3,000 ms` (`toast_seconds`) |

---

## 7. Interaction Map

Mapping interactions for: **PC Desktop — Keyboard + Mouse (Primary), Gamepad (Partial), Touch (None)**. Every keyboard and gamepad binding below is a default and is rebindable in Settings (`hud.md` Platform Adaptation).

### 7.1 Navigation Inputs

| Input | Platform | Action | Visual Response | Audio Cue (deferred to `#38`) | Notes |
|-------|----------|--------|-----------------|-------------------------------|-------|
| `Tab` / `Shift+Tab` | Keyboard | Move focus to next / previous interactive control within the active zone | Art Bible §7.12 double focus ring (bone outside, ink inside, `>= 3:1`) | Subtle wood click | Follows exact numbered order in Section 12. |
| `F6` / `Shift+F6` | Keyboard | Jump focus between major zones: `Z1 → Z1a → R1 → R2 → R3 → R4 → R5` (or inside `R6` while Result Card open) | Focus ring moves to zone's first focusable control | Subtle page turn | Traps inside `R6` Result Card or Z7 blocking event card when open. |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` | Keyboard | Cycle forward / backward through the 4 workbench tabs (wraps) | Active tab plaque gets lit brass rim + notch; R3/R4 refresh | Tab plaque click | Also available via `1–4` when focus is not in a text input (disabled if single-letter hotkeys off). |
| `Ctrl+F` | Keyboard | Focus Search `LineEdit` (Tab 1 bases, Tab 2 blueprints, Tab 3 artifacts) | Caret + focus ring in Search box | None | Enables IME-safe text input (`InputGuards.is_text_input_active()` suppresses single-letter hotkeys). |
| `Up` / `Down` / `Home` / `End` | Keyboard | Step through rows in lists, material steppers, or section jumps (`Home`/`End`) | Focused row highlights with darker parchment band + double focus ring | Soft tick | Scrolls parent `ScrollContainer` to keep focused row fully clear of `▾` fade. |
| `Q` / `F2` | Keyboard | Open `TooltipLayer` locked on focused element and move focus inside (`tooltip_open`, `ADR-0005`) | Parchment tooltip card opens with lock pin; `Tab` cycles `LinkButton` words inside | Soft paper rustle | `F2` works even when search `LineEdit` is focused (`Q` types `"q"` in text inputs for Vietnamese IME safety). |
| `Esc` | Keyboard | Layered cancel via `EscRouter.pick()` (Covering modal / Z7 card minimize → Focused locked tooltip [`focus == "tooltip"`] → Search/IME blur → Remaining open tooltip [`tooltip_open`] → Disarm `Confirm in place` → Dismiss `R6` Result Card → Exit `RefiningWindow`) | Topmost layer closes cleanly; focus returns to opener | Soft wood latch | Never quits game; never cancels more than one layer per press. |
| Mouse Move / Wheel | Mouse | Hover interactive controls/underlined links for `TooltipLayer` (`0.3 s` delay); scroll R3 or R4 independently under pointer | Brass rim brightens (`80 ms`); vertical scroll smoothly moves column under cursor | None | Right-click is an explicit **no-op** on workbench rows (consumes no action, never triggers unexpected menu; middle-click locks hovered tooltip per `ADR-0005`). |
| `LB` / `RB` | Gamepad (Partial) | Cycle previous / next workbench tab (`Forge ↔ Blueprints ↔ Upgrade & Temper ↔ Natal Bond`) | Active tab updates with lit brass rim | Tab plaque click | Consistent with `artifact-refining.md:616`. |
| `LT` / `RT` | Gamepad (Partial) | Jump between section headings inside R3/R4 (`Section jumps` pattern) | Scroll container centers section heading with focus ring | Soft tick | Avoids long D-pad scrolling across many material stacks. |
| `D-Pad` / Left Stick | Gamepad (Partial) | Move focus across controls, lists, and stepper buttons; Left/Right on a focused material row steps `-1` / `+1` directly | Double focus ring follows selection; zero analog precision required | Soft tick | Right Stick scrolls R4 Preview column smoothly. |
| `Right Stick Click (R3)` | Gamepad (Partial) | Toggle `Inspect mode` (`interaction-patterns.md`) to visit read-only numbers, grade bars, and affix rows for tooltips | Focus ring steps spatially across all readouts; hovered readout shows tooltip | Soft paper rustle | Guarantees Pillar 2 Breakdown reachability on gamepad. |

### 7.2 Action Inputs

| Input | Platform | Context (What must be focused) | Action | Response | Animation | Audio Cue (`#38`) | Notes |
|-------|----------|-------------------------------|--------|----------|-----------|-------------------|-------|
| `Click` / `Enter` / `Space` / Gamepad `A` | Mouse / KB / Pad | Any target row (base, blueprint, artifact) | Select target | Updates R4 Pillar 2 preview via `GameQuery.refining_view()` | Instant (`0 ms`) | Soft wood tap | Pure peek; zero mutation. |
| `Click` / `Enter` / Gamepad `A` | Mouse / KB / Pad | Material stepper (`-5`, `-1`, `+1`, `+5`, `+10`, `Fill`, `Clear`) | Adjust `qty_take` clamped to `[0, stack.qty]` | Recalculates `V_struct`/`V_cat`/`ρ`, element tie/convergence, F4 affix bias, grade odds, and fuel | Instant number update | Metal clink | `Shift+Click` on `+1`/`-1` acts as `+5`/`-5` convenience shortcut (optional; explicit buttons remain primary). |
| `Click` / `Enter` / Gamepad `X` | Mouse / KB / Pad | `Auto-Fill` button (or Gamepad `X` anywhere in R3) | Run deterministic two-stage minimal-overshoot knapsack fill | Populates lowest qualifying rarity stacks with minimal overshoot (`V_struct >= V_req`) | Instant highlight of allocated rows | Anvil chime | `Gamepad X` shortcut works anywhere inside R3 (`artifact-refining.md:616`). |
| `Click` / `Enter` / Gamepad `A` | Mouse / KB / Pad | Forge Mode toggle (`Unbound` / `Personal`), Tab 3 `Self` / `Commission` toggle, Mode A 1-affix lock radio, persistent inline Tie-Break / Multi-Variant Convergence radios | Change configuration parameter | Immediately updates preview, stone-savings readout, and binding advisories | `80 ms` brass rim highlight | Toggle click | Disabled options announce refusal reason on focus/click; never mutate state. |
| `Click` / `Enter` / Gamepad `A` | Mouse / KB / Pad | Cinnabar Commit Button (when enabled & safety guard applies) | Arm `Confirm in place` in R5 | Expands inline confirmation naming exact cost, permanent binding, or Natal seasons reset; moves focus to `[Cancel]` (Natal reset) or `[Confirm]` (crafting) | `100 ms` slide-open (`0 ms` Reduced Motion) | Subtle ember swell | Never opens a popup dialog; never times out. |
| `Click` / `Enter` / Gamepad `A` | Mouse / KB / Pad | Armed `[Confirm]` button (or unguarded Cinnabar Commit Button) | Dispatch 1-season `GameSession` job via `BackgroundCall` | Enters Loading/Busy state (host `MapScreen` calls `TooltipLayer.close_all()` on job start and its wired `TooltipLayer.busy: Callable` predicate returns `true` while `BackgroundCall` runs; `RefiningWindow` never overwrites `TooltipLayer.busy`); on finish opens R6 Post-Attempt Result Card | Crit: `120 ms` white core + `180 ms` pulse (`1,000 ms` static rim in Reduced Motion) | Furnace ignition + success/crit/safe-fail/crack cue | Burns materials & `burn_craft` fuel (`+ refining_commission` fee if Commission; `0` fuel/mats/RNG on Tab 4 Natal attunement), passes `1` season. |
| `Y` (Gamepad) / `Q` or `F2` (KB) / Middle-Click (Mouse) | Pad / KB / Mouse | Any element with tooltip/Breakdown | Open / lock nested `TooltipLayer` | Displays structured `Breakdown` (`ADR-0013`) or `Item tooltip` | `60 ms` fade (`0 ms` Reduced Motion) | Paper rustle | `A` / `Enter` opens highlighted concept link inside tooltip. |
| `Ctrl+C` | Keyboard | Focused artifact or blueprint card/row | Copy item text summary to clipboard | Copies localized item summary + shows `Toast` (`"Copied item summary"`) | `Toast` fade (`3,000 ms`) | None | Matches `Item tooltip` pattern (`interaction-patterns.md:498`). |

### 7.3 State-Specific Behaviors

| State | Input Restriction | Reason |
|-------|------------------|--------|
| **Loading / Busy (`BackgroundCall` active)** | All mutating commits, tab switches, stepper changes, and tooltip reads disabled; live locale switches refused with `loc.t("err.busy.season_resolving")` (`ADR-0010`); `Esc` does not close window mid-job | `ADR-0006` / `ADR-0010`: strictly zero reads/writes on `GameSession` and zero mid-job locale races while off-thread job runs. |
| **Look-Only (`event_waiting`)** | All Tabs 1–4 Commit Buttons disabled (plus `Learn Blueprint` & `Discard / Relinquish` in `InventoryWindow`) | `time-and-turn.md` Rule 2 & `hud.md` Philosophy Rule 2: player may inspect previews but cannot mutate state while a blocking event waits. |
| **`< 50%` Season Focus (`season_time_used > 0.50`)** | All Tabs 1–4 1-season Commit Buttons disabled (plus `Attune Natal…` in `InventoryWindow`) | `time-and-turn.md` Rule 9 Group 3: discrete 1-season operations require `focus_yield_share >= 0.50` (`0`-season `Learn Blueprint` & `Discard` remain unlocked). |
| **Search `LineEdit` / IME Active** | All single-letter hotkeys (`F`, `Q`, `1–4`, `I`, `C`, etc.) suppressed; `Esc` blurs search input once any covering modal or focused tooltip (`focus == "tooltip"`) has been handled | `ADR-0010` / `hud.md:806`: protects Vietnamese Telex/VNI/Unikey/EVKey composition; `F2` and `Ctrl+Tab` still function. |
| **Post-Attempt Result Card (`R6`) Open** | Background R1–R5 controls inert; `Tab`/`F6` trapped inside `R6` (`[Back to Workbench]`, `[Forge Again]` on Tabs 1–3 only, `[Return to Map]`, item tooltip link) | Prevents accidental double-commits before reviewing seasonal outcome and any newly arrived events; `[Back to Workbench]` stays always enabled so mouse-only players never hit a dead end. |

---

## 8. Data Requirements

> **Architectural Rule (`ADR-0006`)**: `RefiningWindow` owns **zero** gameplay state. All gameplay numbers, previews, probabilities, material eligibility, and refusal reasons are computed once in the simulation layer and returned as deep copies (`duplicate(true)`) via `GameQuery.refining_view(session, request_cfg)` (ephemerally memoized inside non-serialized `GameSession._read_cache` keyed by `state_revision`, never recomputed per hover frame, never mutating `WorldDB` or `session.rng`). `RefiningWindow` holds only ephemeral UI selection state (`tab_idx`, `selected_target_id`, `tier`, `forge_mode`, `sub_mode`, `use_commission`, `selected_mats: Dictionary`, `locked_affix_id`, `tie_break_elem`, `variant_elem: String`, `search_text`, `filter_chips`).

| Data Element | Source System | Read Method (`ADR-0006`) | Update Trigger | Who Owns It (NEVER UI) | Format | Null / Missing Handling |
|--------------|--------------|--------------------------|----------------|------------------------|--------|------------------------|
| **Current place & active `earth_fire_furnace` bonuses** | Cave Abode (`#47`) + Travel & Map (`#25`) | `GameQuery.refining_view()` (`CaveAbode.eff_level` after Rule 4 pre-guards) | Screen open, post-commit job, locale switch | Cave Abode (`#47`) | `{place_id, place_name, at_home, furnace_level_eff, furnace_state, bonuses: {rs, heat, cut_raw}}` | Shows `"Portable Furnace — no home Earth-Fire Furnace active"` (or `"Away from home / Dormant — furnace inactive"` if owned but inactive). |
| **Seat `artifact_forge` level, `seat_max_tier`, & W4 Closed/Embargoed/Hostile status** | Provinces (`#48`) + Sects (`#26`) + Market (`#20`) | `GameQuery.refining_view()` | Screen open, post-commit job, season tick | Provinces (`#48`) / Sects (`#26`) | `{forge_level, seat_max_tier, commission_allowed, commission_refusal_key, embargo_state, is_member, standing}` | Shows `"Seat Forge: None"` and disables Commission toggle with `"Requires a seat with an active Luyện khí phòng"`. |
| **Khí Đạo mastery (`L / 9`, XP), `Kim`/`Hỏa` purities, `refining_success`, `refine_grade_chance`, `forge_scarred`** | Character Stats (`#7`) + Spiritual Roots (`#6`) + NPC Traits (`#42`) | `GameQuery.refining_view()` (reads ephemeral `StatSheet`) | Screen open, post-commit job | Character Stats (`#7`) | `{level, max_level, xp, xp_next, kim, hoa, rs_total, rgc, has_forge_scarred}` | Defaults to `L = 0, xp = 0/100, kim = 0, hoa = 0`; never shows NaN or blank. |
| **Lock status (`event_waiting`, `focus_yield_share`, `busy`)** | Time & Turn (`#4`) + `TurnController` | `GameQuery.refining_view()` + `TurnController.busy()` | Screen open, post-commit job, event modal close, job start/end | Time & Turn (`#4`) / `GameSession` | `{event_waiting, focus_yield_share, top_blocker_key, top_blocker_params}` | If missing, fails closed (disables commit button with `"err.refining.unavailable"`). |
| **22 Artifact Bases & 131 Repeatable Blueprints (+ Codex known/unknown)** | Item Database (`#13`) + Codex (`#12`) + Artifact Refining (`#16`) | `GameQuery.refining_view()` | Screen open, post-commit job, locale switch | Item Database (`#13`) / Artifact Refining (`#16`) | `Array[{id, name, role, icon_path, base_value, attack, defense, grade, min_tier, min_level, known, source_hint_key, is_zero_stat}]` | Missing icon path renders `PlaceholderArt`; removed blueprint template degrades to `"Unavailable legacy blueprint"`. |
| **Owned Materials & Owned/Equipped Artifacts** | WorldDB (`#3`) + Item Database (`#13`) | `GameQuery.refining_view()` | Screen open, post-commit job | WorldDB (`#3`) / Item Database (`#13`) | `Array[{item_id, template_id, name, kind, rarity, element, resource_kind, base_value, qty, origin_market, tier, grade, bound, named, affixes, equipped, active_slot, is_natal (GameQuery-derived from item_id == c.natal_item_id), icon_path, eligible, refusal_key}]` | Empty list renders explicit Empty State card (Section 6); missing icon renders `PlaceholderArt`; each material row displays its stack `origin_market`. |
| **Live Preview (`p_refine` `Breakdown`, `V_struct`/`V_cat`/`ρ`, `eligible_variants`, Formula I `origin_market`, Grade Odds, F4 Affix Bias, Before/After Diff, Fuel & Ledger Split)** | Artifact Refining (`#16`) + Regional Economy (`#43`) | `GameQuery.refining_preview(session, cfg)` (pure peek, `0` RNG draws) | Any R3/R4 configuration change (target, tier, mode, stepper, tie-break, variant radio, lock radio) | Artifact Refining (`#16`) | `{ok, refusal_key, refusal_params, p_refine, p_breakdown, v_struct, v_cat, v_req, rho, rho_bonus_pp, base_elem, tied_elems, eligible_variants: Array, origin_market, grade_cap, grade_probs[5], p_crit, affix_weights, diff, fuel_total, fuel_burn_craft, fuel_commission_fee, fuel_payee_label, fuel_breakdown, unbound_fuel, personal_fuel, xp_success, xp_fail, advisories, confirm_reasons}` | When configuration is incomplete (e.g., `V_struct == 0`), still returns `v_req`, baseline `p_refine`, `eligible_variants: []`, and `ok = false` with shortfall reason; never divides by zero or shows `NaN`. |
| **Natal Treasure Status & Đạo Đồ Cap `#3`** | Artifact Refining (`#16`) + Đạo Đồ (`#10`) + Combat (`#21`) | `GameQuery.refining_view()` | Screen open, post-commit job, Step 9b rollover | Artifact Refining (`#16`) / Character record | `{natal_item_id, natal_item_card, natal_seasons, natal_paused, natal_bonus_pct, natal_mult, has_single_artifact, has_cap_3, cap_3_slot_active}` (`cap_3_slot_active` keyed strictly on `natal_item_id != ""` per W4) | When `natal_item_id == ""`, shows recessed empty Natal card `"No Natal Treasure attuned"` and `cap_3_slot_active = false`. |
| **Post-Attempt Outcome Payload** | Artifact Refining (`#16`) via `GameSession` Job | `BackgroundCall` return `Dictionary` (`result.events`) | On 1-season job completion | `GameSession` / Artifact Refining (`#16`) | `{ok, outcome_kind /* success|crit|safe_fail|cracked_billet|natal_attuned */, crit, p_refine, item_card, diff, burned_mats, fuel_burned, commission_fee, xp_gained, leveled_up, old_level, new_level, natal_tick_delta, previous_natal_reset, post_turn_events, can_forge_again, forge_again_blocker_key}` | Non-`Dictionary` `BackgroundCall` return treated as failed action (`ADR-0006`), displaying safe error banner `"Action failed to resolve — no state assumed"` and refreshing `GameQuery`. |

---

## 9. Events Fired & Session Actions

`RefiningWindow` **never** connects to `GameSession` signals (`ADR-0006`) and **never** mutates simulation records directly. Mutating actions emit UI-to-Host requests executed via `BackgroundCall` (`GameSession` `## Job.` / `## Action.`), and the window refreshes exclusively from the returned `result` (`result.events`) and a subsequent pure `GameQuery` read.

| Player Action | Event / Session Command | Payload | Receiver System | State-Mutation & `result.events` Notes |
|---------------|-------------------------|---------|-----------------|----------------------------------------|
| Switch tab, filter list, type search, adjust material steppers, toggle Unbound/Personal, toggle Self/Commission, pick Element Tie-Break or Variant Convergence radio (`variant_elem`), select Mode A affix lock | **None** *(UI-local config change + pure peek `GameQuery.refining_preview`)* | Local `cfg: Dictionary` | Local `RefiningWindow` (pure peek only) | Deliberately fires **no** session event and performs **zero** persistent writes or RNG draws (`ADR-0002`, `ADR-0006`). |
| Click `Auto-Fill` (`Gamepad X`) | **None** *(calls pure helper `GameQuery.refining_autofill(session, cfg)`)* | `{op, tier, v_req, min_rarity, required_element}` | Local `RefiningWindow` (pure peek only) | Deterministic two-stage minimal-overshoot knapsack selection; populates UI steppers with zero mutation. |
| Confirm **Ignite Furnace** (Tab 1) | `action_requested("custom_forge", args)` → `GameSession.custom_forge(...)` (`BackgroundCall`) | `{base_id, tier, bound_mode, mats: [{item_id, qty}], tie_break_elem, variant_elem}` | Artifact Refining (`#16`), WorldDB (`#3`), MoneyLedger (`#43`, `burn_craft`), Time & Turn (`#4`) | **Mutates persistent save state** (`1` season, burns mats & `burn_craft` fuel, creates artifact, awards XP, runs Step 9b). Consumes `result.events` to open R6 Result Card & trigger Z7 events if any. |
| Confirm **Forge Blueprint** (Tab 2) | `action_requested("named_forge", args)` → `GameSession.named_forge(...)` (`BackgroundCall`) | `{named_id, tier, mats: [{item_id, qty}]}` | Artifact Refining (`#16`), WorldDB (`#3`), MoneyLedger (`#43`, `burn_craft`), Time & Turn (`#4`) | **Mutates persistent save state** (`1` season, spawns `bound: true` named artifact on success, Formula I `origin_market` over `V_struct` only). |
| Confirm **Raise Tier** (Tab 3 — Personal) | `action_requested("tier_raise", args)` → `GameSession.tier_raise(...)` (`BackgroundCall`) | `{item_id, mats: [{item_id, qty}]}` | Artifact Refining (`#16`), WorldDB (`#3`), MoneyLedger (`#43`, `burn_craft`), Time & Turn (`#4`) | **Mutates persistent save state** (`1` season, sets `tier+1` & permanent `bound: true` on success; safe failure preserves item & `natal_seasons`). |
| Confirm **Commission Master** (Tab 3 — Commission) | `action_requested("commission_tier_raise", args)` → `GameSession.commission_tier_raise(...)` (`BackgroundCall`) | `{item_id, mats: [{item_id, qty}]}` | Artifact Refining (`#16`), Provinces (`#48`), MoneyLedger (`#43`: `1.0× burn_craft` + `0.5× refining_commission` or off-market `burn_craft`), Time & Turn (`#4`) | **Mutates persistent save state** (`1` season, `0` XP, W4 embargo/hostile-sect & `seat_max_tier` checked authoritatively server-side in session, safe failure). |
| Confirm **Re-temper Affixes** (Tab 3 — Mode A) | `action_requested("temper_affixes", args)` → `GameSession.temper_affixes(...)` (`BackgroundCall`) | `{item_id, mats: [{item_id, qty}], lock_affix_id}` | Artifact Refining (`#16`), WorldDB (`#3`), MoneyLedger (`#43`, `burn_craft`), Time & Turn (`#4`) | **Mutates persistent save state** (`1` season, preserves `bound` state since `Δvalue == 0`, safe failure). |
| Confirm **Elevate Grade** (Tab 3 — Mode B) | `action_requested("elevate_grade", args)` → `GameSession.elevate_grade(...)` (`BackgroundCall`) | `{item_id, mats: [{item_id, qty}]}` | Artifact Refining (`#16`), WorldDB (`#3`), MoneyLedger (`#43`, `burn_craft`), Time & Turn (`#4`) | **Mutates persistent save state** (`1` season, `grade+1`, `khi_van` crit disabled, permanent `bound: true` on success, safe failure). |
| Confirm **Attune Natal** (Tab 4) | `action_requested("attune_natal", args)` → `GameSession.attune_natal(...)` (`BackgroundCall`) | `{item_id}` | Artifact Refining (`#16`), Character record, Time & Turn (`#4`) | **Mutates persistent save state** (`1` season, sets `natal_item_id`, `natal_seasons = 0`, `natal_paused = false`, `natal_attuned_this_season = true` so Step 9b skips first tick; `0` RNG draws). |
| Click `← Back to map` / Result Card `"Return to Map"` | `back_requested(return_to)` | `{return_to: "map" \| "abode"}` | `FullScreenHost` / `MapScreen` | Pure navigation; zero game-state mutation. |
| Click `"Open in wiki"` in tooltip | `wiki_requested(term_key)` | `{term_key: String}` | `WikiWindow` / `MapScreen` | Pure navigation; closes `TooltipLayer` first. |

---

## 10. Transitions & Animations

All motion runs through the central motion helper (`hud.md` Reduced Motion & Art Bible §7.15) and obeys the `<= 3 flashes/second` Harding FPA ceiling (`accessibility-requirements.md`).

| Transition | Trigger | Direction / Type | Duration (ms) | Easing | Interruptible? | Skipped by Reduced Motion? |
|------------|---------|-----------------|--------------|--------|----------------|---------------------------|
| **Screen Enter** | Opening `RefiningWindow` in `FullScreenHost` | Fade in + `2 px` vertical settle | `120 ms` | Ease-out | Yes (instant snap on input) | **Yes** — instant appear (`0 ms`, no settle) |
| **Screen Exit** | Back button / `Esc` / `"Return to Map"` | Fade out | `80 ms` | Ease-in | Yes | **Yes** — instant hide (`0 ms`) |
| **Brass Hover Light** | Pointer hover / keyboard focus on wood/cinnabar plaque | Rim brighten | `80 ms` | Linear | Yes | **Yes** — instant rim change (`0 ms`) |
| **Tooltip Open / Close** | Hover after `tooltip_delay` or `Q`/`F2` | Opacity fade (`ADR-0005`) | `60 ms` | Ease-out | Yes | **Yes** — instant show/hide (`0 ms`) |
| **`Confirm in place` Arm / Disarm** | First click on guarded Commit Button / Cancel | Inline R5 height expand/collapse | `100 ms` | Ease-out | Yes | **Yes** — instant expand/collapse (`0 ms`) |
| **Grade Odds & `p_refine` Bar Update** | Material stepper or mode toggle change | Smooth bar segment width ease | `120 ms` | Ease-out | Yes (retargets cleanly) | **Yes** — instant bar width snap (`0 ms`) |
| **Post-Attempt Result Card Open** | `BackgroundCall` job resolves | Backdrop dim (`30%`) + card fade in | `120 ms` | Ease-out | No (short; focus moves on complete) | **Yes** — instant dim + card appear (`0 ms`) |
| **Khí Vận Crit Highlight (Art Bible §7.7)** | Custom Forging succeeds with `khi_van` crit | Single non-looping brighten to white core (`120 ms`) + frame-highlight ease-out pulse (`180 ms`) + gilt `#5E4316` seal stamp | `300 ms` total (`120 + 180`) | Ease-out | Yes (dismiss cancels) | **Yes** — replaced by static `1,000 ms` gilt rim colour shift + instant seal stamp (no flash, no number tick) |
| **Refusal Note & Toast** | Refusal click or Clipboard/Disconnect notice | Fade in (`80 ms`), hold (`2,000 ms` refusal / `3,000 ms` toast), fade out (`120 ms`) | `2,000 ms` / `3,000 ms` hold | Linear | Yes | **Yes** — instant appear/disappear; hold duration preserved (`2,000 ms` / `3,000 ms`) |

---

## 11. Input Method Completeness Checklist

Platform Target: **PC (Desktop — Keyboard + Mouse; Gamepad Partial; Touch None)**.

**Keyboard**
- [x] All interactive elements are reachable using `Tab`, `Shift+Tab`, `F6`, `Ctrl+Tab`, and arrow keys alone (Section 7.1, Section 12).
- [x] Tab order follows visual reading order (left-to-right, top-to-bottom within each zone: `Z1 → Z1a → R1 → R2 → R3 → R4 → R5`).
- [x] Every action achievable by mouse is also achievable by keyboard (all steppers, `Auto-Fill`, `Clear`, toggles, tie-breakers, `Q`/`F2` locked tooltips, `Ctrl+C`, `Confirm in place`).
- [x] Focus is visible at all times via Art Bible §7.12 double focus ring (bone outside, ink inside, `>= 3:1` on both wood and parchment).
- [x] Focus does not escape `R6` Post-Attempt Result Card or Z7 blocking event overlays while open (modal focus trap).
- [x] `Esc` follows `EscRouter` tooltip-first layered cancel (covering modal / Z7 card minimize → focused locked tooltip [`focus == "tooltip"`] → search/IME blur → remaining open tooltip [`tooltip_open`] → disarm `Confirm in place` → dismiss `R6` result card → exit screen) and never quits the game.

**Gamepad (Partial)**
- [x] All interactive elements reachable with `D-Pad` and Left Stick (plus `LB`/`RB` tabs, `LT`/`RT` section jumps, `R3` `Inspect mode` for read-only Breakdowns).
- [x] Face button mapping documented and consistent with platform conventions (`A` activate/select, `B` back/cancel, `X` quick `Auto-Fill`, `Y` open locked tooltip).
- [x] No action requires analog stick precision that cannot be replicated with `D-Pad` (no drag-and-drop; all material allocations use discrete stepper buttons).
- [x] Trigger and bumper shortcuts documented (`LB`/`RB` tabs, `LT`/`RT` section jumps, `R3` `Inspect mode`).
- [x] Controller disconnection while screen is open is handled gracefully (shows `Toast`, preserves all configuration state, seamless keyboard/mouse takeover — Section 6).

**Mouse**
- [x] Hover states defined for all interactive elements (`80 ms` brass rim brighten; flat faint outline + refusal tooltip on disabled controls).
- [x] Clickable hit targets are at least `32×32` layout px (`>= 24×24` screen px at `75%` UI scale; `44×44` layout px for primary commit and tab buttons).
- [x] Right-click behavior explicitly defined (no-op on workbench rows; middle-click locks hovered tooltip per `ADR-0005`).
- [x] Scroll wheel behavior defined in all scrollable zones (independent vertical scrolling in R3 and R4 under pointer; never horizontal scrolling).

**Touch**
- *Not applicable* — Platform Target is PC Desktop (`Touch None`, matching `hud.md` and `accessibility-requirements.md`).

---

## 12. Accessibility

Committed project tier: **Standard**, plus **Reduced Motion** and **AccessKit Menu/Panel Screen-Reader Support** (`design/accessibility-requirements.md`, `ADR-0005`, `ADR-0010`).

### Text & Non-Text Contrast Requirements (Art Bible §4 & §7.5)

All body text uses **Literata** (`tnum` tabular figures) at **`>= 16 px`**, secondary/tooltip detail at **`>= 14 px`**, headings in **Cormorant Garamond SemiBold** at **`>= 20 px`**, and exempt tile corner badges at **`>= 11 px`** (`#0B0D10` 85% plate, `1 px` `#1E2227` border, `#F4F1E8` text) at `100%` UI scale and above.

| Element | Foreground / Background Pair | Required Ratio (WCAG AA) | Target Ratio | Pass? |
|---------|------------------------------|--------------------------|--------------|-------|
| Primary body & tabular numbers on parchment | Iron-gall ink `#2B2118` on Parchment `#E3D4AE` (`#D8C7A0` worst texture) | `>= 4.5:1` | `10.0:1` (`9.4:1` worst) | [x] |
| Labels & tab titles on carved wood | Bone `#E8D9B5` on Rosewood `#2A1A12` (`#40291B` worst texture) | `>= 4.5:1` | `12.0:1` (`9.7:1` worst) | [x] |
| Cinnabar seasonal commit button text | Bone `#E8D9B5` on Cinnabar `#84191B` | `>= 4.5:1` | `7.0:1` | [x] |
| Khí Vận crit seal, gilt accents, *Cực* rarity text on parchment | Gilt `#5E4316` on Parchment `#E3D4AE` (**Brass `#C9A25A` BANNED on parchment**) | `>= 4.5:1` | `5.8:1` (`5.5:1` worst) | [x] |
| Rarity names on parchment (`Phàm`/`Hạ`/`Trung`/`Thượng`/`Cực`/`Thánh`) | `#2B2118` / `#14523B` / `#1F4580` / `#5E2A84` / `#5E4316` / `#7A1030` on `#E3D4AE` | `>= 4.5:1` | `>= 5.5:1` | [x] |
| **ALL §7.5 Element Hues on parchment** (`Kim` `#FFFFFF`, `Hỏa` `#FF7A1A`, `Mộc` `#22B07A`, `Thủy` `#2A50E0`, `Thổ` `#B47A40`, `Băng` `#C8F8FF`, `Lôi` `#B060FF`, `Phong` `#B5F5E0`, `Quang` `#FFFBE0`, `Ám` `#8A3AB8`, `Hỗn Độn` `#C02CA8`) | **Strictly near-black `#0B0D10` backing plus Art Bible §7.5's near-white emblem core** whenever displayed on `#E3D4AE` parchment (**`#2A1A12` rosewood and `#1B120C` tile ground are FORBIDDEN as standalone backing for Water `#2A50E0` [`2.65:1`] and Darkness `#8A3AB8` [`2.69:1`] element chips**); accompanying text labels printed in ink `#2B2118` | `>= 3.0:1` (WCAG SC 1.4.11 non-text icon/chip) & `>= 4.5:1` (text) | `>= 3.08:1` on `#0B0D10` (`Thủy` `3.08:1`, `Ám` `3.13:1`, `Hỗn Độn` `3.86:1`, all other 8 hues `>= 5.37:1`); `10.0:1` ink label | [x] |
| Tile top-left *Bản Mệnh* badge plate (`Active`/`Paused`) | `#F4F1E8` on `#0B0D10` (85% alpha, `1 px` `#1E2227` border) | `>= 4.5:1` | `> 14:1` | [x] |
| Double Focus Ring (keyboard & gamepad) | Bone `#E8D9B5` outer + Ink `#2B2118` inner on both wood & parchment | `>= 3.0:1` (SC 1.4.11) | `>= 9.4:1` | [x] |
| Disabled buttons & flat outlines | Muted ink `#594A3C` on `#E3D4AE` (flat outline, never dimmed live plaque) | `>= 4.5:1` | `>= 5.2:1` | [x] |

*Note*: Brass `#C9A25A` on parchment (`1.5:1`), Cinnabar `#84191B` on wood (`1.9:1`), and `#2A1A12` / `#1B120C` as standalone element-chip backing for Water (`#2A50E0`, `2.65:1`) or Darkness (`#8A3AB8`, `2.69:1`) are strictly forbidden everywhere in `RefiningWindow`.

### Colorblind-Unsafe Elements & Mitigations (`colourblind: "red_green"`)

| Element | Colorblind Risk | Non-Color Redundant Indicator & Swap Palette |
|---------|----------------|----------------------------------------------|
| Five Elements & Variant Elements (`Hỏa` vs `Mộc`, `Băng` vs `Phong`, `Lôi` vs `Ám`) | Red-green (Protanopia / Deuteranopia) & pale-hue proximity | Every element chip uses a distinct **element icon shape** (flame, drop, leaf/vine, ingot, 3-layer mountain, crystal, bolt, 3 curls, sun, crescent, spiral) with Art Bible §7.5's near-white emblem core inside near-black **`#0B0D10`** backing + **printed element word** in `#2B2118` ink + honors the committed `colourblind: "red_green"` swap palette. |
| Grade Odds Distribution Bar (`Phàm`–`Cực`) & Item Rarity Rims | Jade (`Hạ`) vs. Gilt (`Cực`) / Wine (`Thánh`) confusion | Every segment and item tile prints the **regular-weight rarity word** (`Phàm`, `Hạ`, `Trung`, `Thượng`, `Cực`, `Thánh`) and exact percentage; `grade_cap` displays a solid vertical divider bar + `"Cap"` text; `forge_scarred` displays a `0%` struck-out `Phàm` label + `"↑ Hạ floor"` arrow. |
| Affix Bias Boost (`↑↑ ×3.0`) & Before/After Stat Deltas (`▲` / `▼`) | Green gain vs. red loss | Directional glyphs (`↑↑`, `▲`, `▼`) + explicit `+` / `−` signs + numeric values (`+18 ATK`, `×3.0`) always accompany polarity tints; numbers stay printed in ink `#2B2118`. |
| Lock / Embargo / Safe-Failure / Natal `Active` vs. `Paused` States | Status tint alone | Distinct icons + explicit words (`🔒 Resolve pending event`, `⚠ Embargoed`, `🛡 Original item safe on failure`, `Active` vs. `Paused — unslotted`). |

### Focus Order (Numbered Keyboard Tab & Gamepad Sequence)

1. **Z1 Top Bar** (`F6` stop 1): Resource boxes (left-to-right, tooltip-only), Date cartouche, Wiki, Menu.
2. **Z1a Alert Row** (`F6` stop 2, when alerts present): Blocking alerts first, then non-blocking alerts.
3. **R1 Title & Tab Bar** (`F6` stop 3): `1. ← Back to map` → `2. Tab 1 (Forge)` → `3. Tab 2 (Blueprints)` → `4. Tab 3 (Upgrade & Temper)` → `5. Tab 4 (Natal Bond)`.
4. **R2 Sticky Workshop Context Header** (`F6` stop 4): `6. Facility / Furnace status readout` (tooltip stop) → `7. Seat Forge / W4 Closed-Embargoed-Hostile badge plate` (tooltip stop) → `8. Khí Đạo XP bar` → `9. Kim/Hỏa purity tiles` → `10. Season focus readout`.
5. **R3 Configuration Column** (`F6` stop 5, top-to-bottom; `LT`/`RT` `Section jumps` step directly across the bracketed section-heading focus stops): `11. [TARGET & MODE] section heading` → `12. Search input` (when present) → `13. Filter chips / Sub-mode selector` → `14. Target list rows` (arrow keys inside list) → `15. Tier selector buttons` → `16. Forge Mode / Self vs. Commission toggle` → `17. [STRUCTURAL MATERIALS] section heading` → `18. Auto-Fill & Clear buttons` → `19. Structural material rows` (each row: `[-5] [-1] [+1] [+5] [+10] [Fill] [Clear]`) → `20. [ELEMENT CATALYST] section heading` & `21. Catalyst material rows` (Tab 2 & Tab 3 Tier Raise ONLY).
6. **R4 Preview Column** (`F6` stop 6, top-to-bottom; `LT`/`RT` `Section jumps` step directly across the bracketed section-heading focus stops): `22. [PILLAR 2 LIVE PREVIEW] section heading` → `23. Persistent inline Element Tie-Break / Multi-Variant Convergence radios` (when visible) → `24. Success Odds Breakdown link` → `25. Grade Odds Bar / Before-After Diff card` → `26. Mode A Affix Lock radios` (Tab 3 Mode A) → `27. [AFFIX WEIGHT BIAS] section heading` → `28. F4 Affix Bias rows` → `29. [ITEMIZED FUEL] section heading` → `30. Itemized Fuel Breakdown link`.
7. **R5 Pinned Commit Bar** (`F6` stop 7): `31. Cinnabar Commit Button` (when armed, focus moves inside R5 to `31a. [Confirm]` and `31b. [Cancel]`; wraps back to `R1` on next `Tab`).
8. **R6 Post-Attempt Result Card** (when open, traps `Tab` and `F6`): `1. Outcome heading` → `2. Khí Đạo Level Up banner` (when `leveled_up == true`, Tabs 1–3) → `3. Forged/Updated/Attuned item card (Q for Item tooltip)` → `4. [Back to Workbench]` *(always enabled)* → `5. [Forge Again]` *(Tabs 1–3 only; omitted on Tab 4)* → `6. [Return to Map]`.

### Screen Reader & AccessKit Announcements (Godot 4.7.1 `AccessibilityServer`)

All `Control.accessibility_live` settings use Godot 4.7.1's `AccessibilityServer.AccessibilityLiveMode` (`LIVE_OFF`, `LIVE_POLITE`, `LIVE_ASSERTIVE`), and OS accessibility queries compare strictly against `== 1` (`DisplayServer.accessibility_should_reduce_animation() == 1`, `accessibility_screen_reader_active() == 1` per `ADR-0010`).

| State Change | Announcement Text (Localized via dependency-injected `loc.t()` / `loc.tn()` / `loc.resolve_data()` / `loc.fmt.*`) | Live Mode (`AccessibilityServer`) | Timing |
|--------------|--------------------------------------------------------------------------------------------------------------------|-----------------------------------|--------|
| Screen opens | `"Artifact Refining workbench, <Tab Name>. <Place Name>. <Furnace/Forge Summary>. Season focus <N>%."` | `LIVE_POLITE` | On open complete |
| Tab or Tab 3 sub-mode switched | `"<Tab / Sub-mode Name>, selected."` | `LIVE_POLITE` | Immediately on switch |
| Material allocation or Forge Mode changes odds/fuel | `"Success <P>%, fuel <F> spirit stones, <V_struct> of <V_req> structural value (<rho>x). <Active bias summary>."` | `LIVE_POLITE` | Debounced `200 ms` after stepper click so rapid `+1` taps do not spam |
| Disabled reason changes on Commit Button | `"Commit unavailable: <Exact top-precedence reason>."` | `LIVE_POLITE` | Whenever commit button transitions enabled ↔ disabled or reason changes |
| Refused click (`Refusal note`) | `"Cannot proceed: <Exact refusal reason>."` | `LIVE_ASSERTIVE` | Immediately on refused activation |
| `Confirm in place` armed | `"Confirmation required: <Cost, permanent bind, or Natal seasons reset warning>. Confirm or Cancel."` | `LIVE_ASSERTIVE` | Immediately when armed |
| `BackgroundCall` job starts / resolves | Start: `"Refining in progress, 1 season."` / Finish (Tabs 1–3): `"<Outcome: Success / Khí Vận Crit / Safe Failure — original treasure unharmed / Cracked Billet>. <Item Name, Rarity Word>. <Fuel burned>, <XP gained>. <Khí Đạo Level Up to Lv. Y if leveled_up>."` / Finish (Tab 4): `"Natal Bond Attuned. <Item Name>, Active, 0 seasons; first nourishment tick next season."` | `LIVE_POLITE` (Start) / `LIVE_ASSERTIVE` (Outcome) | On job dispatch and on R6 Result Card open |
| Natal state badge inspected (Tab 4 / `InventoryWindow` / `CharacterWindow`) | `"<Item Name>, Natal Treasure, <Active / Paused — unslotted>, <X> years <Y> seasons, plus <Z.Z>% attack and defense."` | Focus read (`LIVE_OFF`) | On control focus |

### Cognitive Load Assessment

The player tracks **6 concurrent streams** at peak complexity (Custom Forging): (1) Target & Tier, (2) Structural Mass `V_struct` / `ρ`, (3) Element & Affix Bias, (4) Success Odds `p_refine`, (5) Grade Odds Distribution, and (6) Spirit-Stone Fuel & Binding. This sits inside the `7 ± 2` working-memory bound, actively mitigated by:
- **Two-stage `Auto-Fill` knapsack** (1 click solves valid lowest-rarity `V_struct` automatically so novices never do manual arithmetic);
- **Side-by-side Unbound vs. Personal savings line** (prevents mental calculation of `E_mult` vs. `E_power`);
- **Explicit visual split of `Structural` vs. `Catalyst`** strictly on the two operations that allow catalysts (Tab 2 & Tab 3 Tier Raise) and hiding catalyst controls completely on Tab 1 & Tab 3 Modes A/B;
- **Progressive detail in nested `Breakdown` tooltips** (totals printed on the workbench; formula steps one hover/`Q` away).

---

## 13. Localization Considerations (`ADR-0010` & `localization.md`)

- **100% dependency-injected `loc.t()` / `loc.tn()` / `loc.resolve_data()` / `loc.fmt.*` routing**: `MapScreen` injects the root `RefCounted` `Loc` instance into `RefiningWindow` (zero Autoload singleton, zero hardcoded display text, and zero bare `tr()` calls per `ADR-0010`). All numbers (`1,730` EN / `1.730` VI), percentages (`87.3%` EN / `87,3%` VI), spirit-stone graded tiers (`spirit_stone_format` Plain/Graded toggle per `market.md:40`), data record labels (`loc.resolve_data()`), and pluralized counts (`"1 season"` vs. `"4 seasons"`) route through `loc.t()`, `loc.tn()`, `loc.resolve_data()`, and `loc.fmt.*`.
- **Busy locale-switch guard (`ADR-0010` & `ADR-0006`)**: Live locale switches are refused while any `BackgroundCall` refining/attunement job is active with `loc.t("err.busy.season_resolving")`; once idle, `loc.locale_changed` re-renders `RefiningWindow` and locked tooltips in place (`< 50 ms`, zero game-state mutation).
- **Unified `+40%` expansion budget & `en_PSEUDO` test**: Every layout container is sized for **`+40%` expansion** from the English baseline and verified under BBCode-safe `««...»»` `en_PSEUDO` pseudo-localization (`localization.md` Rule 12, F3) with zero clipping or horizontal overflow.
- **Vietnamese diacritics & IME**: Enforces the `1.35×–1.55×` line-height invariant for stacked double-diacritic uppercase Vietnamese (`Ầ`, `Ế`, `Ổ`, `Ứ`, etc.). Search inputs fold diacritics via pure Foundation `TextNorm.fold()` (e.g., `"phi kiem"` matches `"Phi Kiếm"`), and `InputGuards.is_text_input_active()` (guarding `DisplayServer.ime_get_text()` behind `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`) suppresses single-letter hotkeys during Telex/VNI/Unikey/EVKey input.
- **Collision Rule C1 (`localization.md:85`)**: All refining keys use `Luyện Bảo` / `Luyện Chế` / `Khí Đạo` in `vi.po` — never bare `"Luyện Khí"` (except proper noun `"Luyện khí phòng"` for `province_buildings.json`).
- **CJK & RTL notes**: Post-launch `zh_CN` / `zh_TW` (`~20–30%` shorter) center cleanly inside fixed-min-width plaques using the bundled OFL CJK serif fallback (`0` tofu on `金 木 水 火 土` and `name_han`). RTL languages are not a launch target; if added later, R3/R4 columns and `← Back` arrow mirror while tabular math signs stay LTR-isolated.

| Text Element (`loc.t()` Key) | EN Baseline (Chars) | Max Chars (`+40%` Budget) | Layout Critical? | Overflow Behavior | Risk |
|------------------------------|---------------------|---------------------------|------------------|-------------------|------|
| Screen Title (`ui.refining.title`) | `"Artifact Refining"` (17) | `28` | Medium | Cormorant `22–28 px`; single line inside R1 | Low |
| Tab Labels (`ui.refining.tab.forge` / `.blueprints` / `.upgrade` / `.natal`) | `"Upgrade & Temper"` (16) | `24` | **HIGH PRIORITY** | Single line; flexible pill width inside `1440` / `1280` R1; compact (`< 1500` layout px) shortens to `"Upgrade"` (`"Thăng Giai"`) if needed to keep all 4 tabs on one line | **High** |
| R2 Context Header (`ui.refining.header.*`) | `"Furnace: Earth-Fire Lv.2 (+8% div, +0.16 heat, +0.06 cut)"` (57) | `80` | **HIGH PRIORITY** | Single line per slot at `1920×1080`; compact (`< 1500` layout px) folds furnace sub-bonuses and seat-forge details into hover/`Q` tooltip while keeping `>= 16 px` primary readouts | **High** |
| Tab 3 Sub-Mode Buttons (`ui.refining.sub.raise` / `.temper_a` / `.elevate_b`) | `"Temper Affixes"` (14) | `22` | **HIGH PRIORITY** | Single line inside R3 (`~636 px` / 3 = `200 px` each); wraps cleanly to 2 lines in `en_PSEUDO` | **High** |
| Bulk Stepper Labels (`-5`, `-1`, `+1`, `+5`, `+10`, `ui.refining.btn.fill`, `.clear`) | `"Fill"` (4) / `"Clear"` (5) | `10` | **HIGH PRIORITY** | Fixed min-width `36–64 px` buttons; stepper bar wraps onto second sub-row before ever clipping | **High** |
| Unbound vs. Personal Savings Line (`ui.refining.mode.savings`) | `"Saves 3,102 LT · Binds permanently"` (34) | `56` | Medium | Wraps cleanly up to 2 lines inside toggle card | Medium |
| Cinnabar Commit Button (`ui.refining.commit.forge` / `.blueprint` / `.raise` / `.commission` / `.temper_a` / `.elevate_b` / `.natal`) | `"Commission Master · 1 season"` (28) | `44` | **HIGH PRIORITY** | Single line at `1920×1080`; wraps to 2 lines (`44–56 px` height) in `1280×720` compact or `en_PSEUDO` | **High** |
| Grade Odds Labels (`ui.rarity.0..4` + `%`) | `"Thượng 19.6%"` (12) | `18` | **HIGH PRIORITY** | Legend prints below bar in flowing wrap row when narrow segments `< 12%` cannot fit text inside bar | **High** |
| R4 F4 Affix Bias Rows (`ui.refining.bias.row`) | `"↑↑ Element Affinity (nguyen_to): ×3.0"` (37) | `52` | Medium | Two-column flow in desktop R4, collapsing to single-column wrapped row in compact (`< 1500` layout px) or `en_PSEUDO` without clipping | Medium |
| Tile Top-Left *Bản Mệnh* Badge (`ui.natal.badge.active` / `.paused`) | `"Natal"` / `"Paused"` (6) | `10` | **HIGH PRIORITY** | Fixed `<= 30%` tile width, `>= 11 px` Literata; elides only above 10 chars with full phrase in tooltip & AccessKit name | **High** |
| R6 Result Card Headers (`ui.refining.result.*`) | `"Safe Failure — Original Treasure Unharmed"` (41) | `58` | **HIGH PRIORITY** | Cormorant `20–24 px` inside `520–680 px` R6 header; wraps cleanly up to 2 lines (also covers `"Natal Bond Attuned"` [18 / 26] and `"Khí Đạo Level Up"` [16 / 23]) | **High** |
| Disabled / Embargo Refusal Lines (`err.refining.*`) | `"Master Refiner refuses: seat is Embargoed"` (41) | `72` | Medium | Wraps up to 2 lines in R5 strip; full text in tooltip | Low |
| Confirm-in-Place Warning (`ui.refining.confirm.*`) | `"Binds permanently — cannot sell, gift, or deliver for quests"` (60) | `100` | Medium | R5 expands vertically up to 3 wrapped lines | Low |

---

## 14. Acceptance Criteria

Each criterion below is self-contained and binary pass/fail for QA verification without needing to read any other design document.

**Performance & Architecture (`ADR-0006`, `ADR-0013`)**
- [ ] `[GdUnit]` **Open & preview latency**: Opening `RefiningWindow` (first frame visible and fully populated from `GameQuery.refining_view` with `200` inventory items and `131` blueprints) completes in **`<= 100 ms`** (`<= 50 ms` headless query + build), and updating the live Pillar 2 preview after a material stepper click completes in **`<= 16 ms`** with zero main-thread frame drops (`<= 16.7 ms` frame budget).
- [ ] `[GdUnit]` **Pure-peek & zero UI-owned state (`ADR-0006`)**: Opening all 4 tabs, toggling Unbound/Personal and Self/Commission, running `Auto-Fill`, stepping materials, and hovering every `Breakdown` tooltip leaves `GameSession.to_dict()` and `session.rng` state byte-identical before and after; static scan confirms zero `WorldDB`, `FileAccess`, or direct `GameSession` state-mutation references in `RefiningWindow` and zero built-in Godot `tooltip_text` usage (`ADR-0005`).
- [ ] `[GdUnit]` **Off-thread `BackgroundCall`, `TooltipLayer.busy` `Callable` & busy locale-switch guard**: Confirming any 1-season refining or Natal attunement action runs off the main thread via `BackgroundCall`; host (`MapScreen`) calls `TooltipLayer.close_all()` on job start and exposes active-job state via its wired `TooltipLayer.busy: Callable` predicate returning `true` while `BackgroundCall` runs (`ADR-0005` / `tooltip_layer.gd:29`; `RefiningWindow` never overwrites `TooltipLayer.busy`); all mutating controls disable while resolving (showing `"Resolving season…"` if `> 300 ms`), concurrent clicks/keypresses are discarded, live locale switches are refused with `loc.t("err.busy.season_resolving")` (`ADR-0010`), and any non-`Dictionary` job return is handled as a safe failure without crashing.

**Layout, Resolution & Visual Standards**
- [ ] `[Screenshot]` **Dual-resolution & `UiScale` fit**: Retained screenshots in `production/qa/evidence/` across all 4 tabs and the Post-Attempt Result Card at **`1920×1080` (`100%` scale, two-column `1440 px`)**, **`1920×1080` (`150%` scale, compact stacked)**, **`1280×720` (`100%` scale, compact stacked)**, and **`1280×720` (`75%` scale)** confirm zero text clipping, zero overlap, zero horizontal scrollbars, persistent Z1 top bar (`56 layout px` / `84 screen px @ 150%`), no duplicate `linh thạch` readout in R2, and `>= 16 px` body / `>= 14 px` secondary / `>= 11 px` badge text floors at `>= 100%` scale.
- [ ] `[Screenshot]` **Art Bible palette, `#0B0D10` §7.5 element-chip backing & `PlaceholderArt`**: Retained screenshots verify `#E3D4AE` parchment insets inside `#2A1A12` rosewood / `#C9A25A` brass frames, cinnabar `#84191B` / `#E8D9B5` commit buttons, gilt `#5E4316` *Khí Vận* crit seal on parchment, **all 11 §7.5 element hues** displayed strictly inside near-black **`#0B0D10`** backing plus Art Bible §7.5's near-white emblem core with `#2B2118` ink labels (forbidding `#2A1A12` rosewood and `#1B120C` tile ground as standalone backing for Water `#2A50E0` [`2.65:1`] and Darkness `#8A3AB8` [`2.69:1`], meeting WCAG SC 1.4.11 empirically at `>= 3.08:1`: `Thủy` `3.08:1`, `Ám` `3.13:1`, `Hỗn Độn` `3.86:1`, and all other 8 hues `>= 5.37:1`), zero banned brass-on-parchment or cinnabar-on-wood pairs, and magenta-striped `PlaceholderArt` (identical tile height) whenever an artifact or material icon is missing.

**Core Gameplay Flows & GDD Alignment**
- [ ] `[GdUnit]` **Tab 1 Custom Forging — 5 Role Filters, Structural-only, Knapsack `Auto-Fill`, Unbound Default vs. Personal, Multi-Variant Radio, & `origin_market`**: Tab 1 Role filter chips cover all 5 roles (`Weapon / Armour / Ward Gear / Jewellery / Utility`); Forge Mode defaults to `Unbound Tradeable (bound: false)`; each R3 material row displays its stack `origin_market` and R4 preview displays the computed Formula I `origin_market`; `Auto-Fill` deterministically picks lowest qualifying rarity (`rarity >= min_rarity[tier]`) with minimal overshoot (`V_cat = 0`, rejecting low-rarity materials and `linh_thach_khoang`); toggling Unbound Tradeable vs. Personal Soul-Imprint updates side-by-side stone savings and arms `Confirm in place` on Personal bind, `ρ >= 2.0`, or materials `> min_rarity[tier]`; an exact base-element tie displays persistent inline Element Tie-Break radio buttons (defaulting to `kim→moc→thuy→hoa→tho`); qualifying owned variant roots (`eligible_variants: Array`) render a persistent inline radio group (`Base Element (<elem>)` + one radio per qualifying variant root, stored in `variant_elem: String`); crafting `0/0` jewellery above Tier 2 displays a pre-commit advisory.
- [ ] `[GdUnit]` **Tab 2 Blueprints & Tab 3 Tier Raise — Structural vs. Catalyst Split, `origin_market`, & W4 Closed/Embargoed/Hostile Commission Gates**: Tab 2 and Tab 3 Tier Raise ONLY display separate `Structural (V_struct)` and `Catalyst (V_cat, rarity >= 1)` sections (Tab 1 and Tab 3 Modes A/B show Structural-only); every R3 material row displays its stack `origin_market` and Tab 2 R4 preview displays computed Formula I `origin_market` over `V_struct` only; Tab 3 displays the `Self vs. Master Refiner Commission` toggle at all times — disabled with `"Requires a seat with an active Luyện khí phòng"` away from a forge, enforcing all three exact W4 refusal predicates (`Closed`: refuses **all** players; `Embargoed (openness == 0)`: refuses **non-members**, allows controlling-sect members per `market.md:47, 220`; `Hostile (st <= -30)`: refuses the player **regardless of membership** per `sects.md:765`) while Personal Tier Raise stays enabled, and disabled when `tier + 1 > seat_max_tier` where **`seat_max_tier = min(4, max(seat_holder_realm_index, forge_level))`** (`seat_holder_realm_index` = max `realm_index` among living non-player holding-sect members, else max living non-player non-beast resident at `place.id`, else `0` — strictly excluding `is_player == true`).
- [ ] `[GdUnit]` **Tab 3 Modes A/B, Safe Failure, & `0/0` Jewellery Guards**: Tier Raise disables `0/0` jewellery (`"no base attack or defense to scale"`), Tier 4, and `base == null` items; Modes A & B enable rolled jewellery and disable named/unique/signature items; Mode A disables 0-affix items and disables the 1-affix lock radio when `affixes.size() <= 1` (showing `2.0×` fuel or `"Free lock (Forge-Scarred)"` `1.0×` when `craft:refining` is held); Mode B displays `grade_cap <= min(4, tier + 2)` and `"Khí Vận crit disabled"`; failed Tier Raise / Commission / Temper displays `"Safe Failure — Original Treasure Unharmed"` and preserves item tier, grade, equip state, `bound` state, and `natal_seasons`.
- [ ] `[GdUnit]` **Tab 4 Natal Bond, Step 9b `Paused` State, & W4 Cap `#3` Gate**: Tab 4 displays `Active` vs. `Paused — unslotted` state, `natal_seasons` (`X years, Y seasons`), live `+X.X%` multiplier (`× 2.5` with `single_artifact`), and the **Đạo Đồ Cap `#3` banner** showing `+1 extra artifact slot` keyed strictly on `c.natal_item_id != ""` (remaining active even when `natal_paused == true`, never circularly keyed on `not natal_paused`) and `2×` nourishment rate while active; `0/0` jewellery is disabled for attunement; switching Natal Treasure arms `Confirm in place` with initial focus on `[Cancel]` naming exact seasons and `%` bonus to be reset.
- [ ] `[GdUnit]` **Two Lock Regimes, 7-Tier Precedence, & `R6` Result Card (`[Back to Workbench]`, Tab 4 Natal Outcome, `Khí Đạo Level Up`, & `[Forge Again]`)**: With `event_waiting` active, all Tabs 1–4 commits, `Learn Blueprint`, and `Discard / Relinquish` lock with `"Resolve pending event first"` while previews stay readable; with `season_time_used = 0.55` (`< 50%` focus) and no event waiting, Tabs 1–4 commits and `Attune Natal…` lock with `"Not enough season focus remaining (< 50%)"` while 0-season `Learn Blueprint` and `Discard / Relinquish` stay enabled; disabled reasons follow the exact 7-tier precedence (including Tier 5 Eligibility `not known` Unknown Codex blueprint and `tier < blueprint_min_tier[grade]`); `R6` always renders an enabled **`[Back to Workbench]`** button alongside `[Return to Map]` (and `[Forge Again]` on Tabs 1–3 only, which re-reads live state and disables cleanly if an event opened, focus `< 50%`, or materials/stones were depleted); Tab 4 commits render the **`Natal Bond Attuned`** `R6` variant (`0` RNG draws, `0` fuel, `0` XP — hiding `p_refine`/fuel/XP/`[Forge Again]`); and any Tabs 1–3 commit with `leveled_up == true` renders the **`Khí Đạo Level Up`** banner on `R6` (`artifact-refining.md:605`).

**Navigation, Input, Accessibility & Localization**
- [ ] `[GdUnit]` **Keyboard, Gamepad, `EscRouter` Tooltip-First Order, & Entry/Exit Paths**: Every control across all 4 tabs (including R3/R4 `Section jumps` headings) and R6 Result Card is reachable via `Tab`/`F6`/`Ctrl+Tab`/arrows and via Gamepad `D-Pad`/`LB`/`RB`/`LT`/`RT`/`A`/`B`/`X`/`Y`/`R3` with visible double focus ring; `Q`/`F2` opens locked `TooltipLayer` Breakdowns; `Esc` unwinds strictly one layer per press in `ADR-0005`/`esc_router.gd:22-24`/`hud.md:788-801` order (Covering modal / Z7 card minimize → Focused locked tooltip [`focus == "tooltip"`] → Search/IME blur → Remaining open tooltip [`tooltip_open`] → Disarm `Confirm in place` → Dismiss `R6` → Exit screen; persistent inline R4 Tie-Break / Variant radios are NOT on the `Esc` stack); deep-links from `AbodeScreen`, player `CharacterWindow` (strictly disabled on NPC `CharacterWindow`), and `InventoryWindow` (`"Upgrade / Temper…"` → Tab 3, `"Attune Natal…"` → Tab 4) land on the right tab and exit cleanly (returning focus to Z5 End Turn or the corresponding Z2 button per `hud.md:853` when the opener Z6 panel is closed).
- [ ] `[Manual / Screenshot]` **Contrast, Colourblind, Reduced Motion, & AccessKit**: Automated contrast audit passes `>= 4.5:1` text and `>= 3.0:1` non-text (including `>= 3.08:1` across all 11 §7.5 hues on `#0B0D10`) on final screenshots; Coblis red-green simulation under `colourblind: "red_green"` preserves 100% readability via element shapes, rarity words, directional arrows (`↑↑`/`▲`/`▼`), and status words; Reduced Motion turns all `60–180 ms` fades/bars instant and replaces the `120+180 ms` Khí Vận crit flash with a `1,000 ms` static rim shift; NVDA/AccessKit reads every control's name/role, announces `LIVE_POLITE` odds changes and `LIVE_ASSERTIVE` refusals/confirmations/outcomes (including `Natal Bond Attuned` and `Khí Đạo Level Up`), and reports `Active`/`Paused` Natal state.
- [ ] `[GdUnit / Screenshot]` **Localization `+40%` `en_PSEUDO`, DI `loc.t()`, Rule C1, & Vietnamese IME**: Running `en_PSEUDO` (`+40%` `««...»»` expansion) at `1280×720` and `1920×1080` causes zero clipping or horizontal overflow across all R1–R6 surfaces (including R2 Context Header, R4 F4 Affix Bias rows, and R6 58-char `"Safe Failure — Original Treasure Unharmed"` header); `tools/l10n/lint_strings.py` confirms 100% dependency-injected `loc.t()`/`loc.tn()`/`loc.resolve_data()`/`loc.fmt.*` routing (zero static `Loc.t()` or Autoload singleton), zero bare `"Luyện Khí"` refining labels (only `"Luyện khí phòng"` exempt), diacritic-insensitive `TextNorm.fold()` search, and zero hotkey misfires while typing Vietnamese with Telex/Unikey/EVKey in the search box.
- [ ] `[GdUnit / Screenshot]` **Cross-Window Handoff Verification (`InventoryWindow`, `CharacterWindow`, `MarketWindow`)**: `InventoryWindow` lists `"Đồ phổ"` after `"Trận đồ"`, exposes `0`-LT `"Discard / Relinquish"` strictly on `kind == "artifact" && bound == true` (excluding quest tokens and active quest targets), renders top-left *Bản Mệnh* `Active`/`Paused` badge (`<= 30%`, zero overlap with bottom-right `×N`/`⚠`), and arms Natal-reset `Confirm in place` on both `Unequip` and `Equip… → Replace`; `MarketWindow` arms the identical Natal-reset confirm (keyed on authoritative `item_id == c.natal_item_id`) across all four outbound channels (**`Sell`**, **`Pawn`**, **`Barter`**, **`Consign`**) alongside NPC **`Give`** and visibly disables all of them on `bound: true` items.

---

## 15. Open Questions & New Pattern Proposals

### Open Questions

| # | Question | Owner | Deadline | Resolution / Guidance |
|---|----------|-------|----------|-----------------------|
| 1 | **Default rebindable hotkey for `RefiningWindow` (`ui_open_refining`)**: `hud.md:784` assigns `C, I, R, S, J, K, N, P, D, A, F1, M, Q, V`. Propose **`F`** (*Forge*) as default hotkey (confirm no conflict with future Brewing `B` / Talismans `T` / Formation Editor `G`), plus confirm exact Z2 button vs. Place Panel / Area Bubble placement so Z2 stays within `hud.md` Visual Budget at `1280×720`. | `ux-designer`, user | Before UI Epic creation | Unresolved — proposed default: `F` key + current-place workshop bubble + Place Panel action button (no extra Z2 button required, keeping Z2 at 10 buttons). |
| 2 | **Compact *Bản Mệnh* tile corner badge token string & font size**: Reconcile Art Bible §7.6's `>= 11 px` badge plate (`<= 30%` tile area) with `inventory_window.gd:382`'s `16 px` corner label (`×N` / `⚠`), and pick the exact short EN/VI badge token (`"Natal"` / `"Bản"` vs. `"BM"` + `Paused` glyph `⏸` / `"Pause"`). | `ux-designer`, `art-director` | Before `InventoryWindow` / `RefiningWindow` visual pass | Unresolved — recommend `11–12 px` `#0B0D10` top-left plate with `"BM"` (VI) / `"NT"` (EN) + distinct lotus/seal icon when Active and `"BM ⚠"` / `"NT ⚠"` when Paused, always backed by full `"Natal Treasure (Active / Paused)"` text in tooltip & AccessKit name. |
| 3 | **Player Journey map (`design/player-journey.md`) absence**: No `design/player-journey.md` exists yet in the repository; `Journey Phase(s)` and arrival context were derived directly from `artifact-refining.md` and `hud.md`. | `ux-designer`, `game-designer` | Before Vertical Slice gate | Tracked across all UX specs (`person.md:69`, `hud.md:1281`). |

### New Pattern Proposals (to add to `design/ux/interaction-patterns.md`)

1. **`Bulk quantity stepper`** *(Category: Input · Reusable in `RefiningWindow`, Brewing, Talismans, Bulk Market)*: A `Rarity-framed item tile` row paired with owned/selected counts, per-stack `origin_market`, structural/catalyst tag, discrete `−5 / −1 / +1 / +5 / +10 / Fill / Clear` buttons (all `>= 32×32` layout px, keyboard & D-pad navigable, zero drag required), and a list-level deterministic `Auto-Fill` (`Gamepad X`) + `Clear All` header.
2. **`Segmented odds bar`** *(Category: Data display · Reusable in `RefiningWindow`, Brewing quality odds, Talisman grade odds)*: A horizontal multi-segment probability bar backed by a printed rarity-word legend, vertical `grade_cap` cutoff indicator, trait floor-clamp marker (e.g., `forge_scarred` `Phàm → Hạ`), and colourblind-safe printed percentages.
3. **`Craft outcome card`** *(Category: Modal / Feedback · Reusable in `RefiningWindow`, Brewing, Talismans)*: A `Centre window` post-attempt summary card unifying outcome verdict (`Success` / `Khí Vận Crit` gilt seal / `Safe Failure` / `Cracked Billet` / non-RNG `Natal Bond Attuned`), `Khí Đạo Level Up` banner when leveled, transparent roll summary (when applicable), resulting item tile + diff, burned resources, mastery XP delta, always-enabled `"[Back to Workbench]"`, post-turn state-checked `"[Repeat / Forge Again]"` (hidden on non-repeatable outcomes like Natal attunement), and `"[Return to Map]"`.
