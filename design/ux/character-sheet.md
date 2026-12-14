# UX Spec: Character Sheet

> **Status**: **Approved 2026-11-30** (independent Round 2 /ux-review: 0 blockers; synced to M0/M1/M2 decisions)
> **Author**: Claude (`ux-designer` role)
> **Last Updated**: 2026-12-14 (synced with `design/ux/observer-and-chronicle.md` Surfaces 5.3 & 6: paginated `Biography` & Lineage tab, mortal `Friendly >= 30` / `knowledge.rumour_seen` Ambition visibility gate, contextual Observer/Sandbox `C5` actions, `< 1600 px` Drawer arbitration)
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial (`design/ux/hud.md` Platform Adaptation), touch None
> **Accessibility Tier**: Standard + Reduced Motion + AccessKit menu/panel screen-reader support (`design/accessibility-requirements.md`)
> **Template**: UX Spec (Phase 3A; supersedes `design/ux/person.md`)
> **Related ADRs**: `ADR-0005`, `ADR-0006`, `ADR-0010`, `ADR-0012`, `ADR-0013`, `ADR-0017`
> **GDDs read**: `design/gdd/canh-gioi.md` (UI Requirements: bottleneck panel), `character-stats.md`, `cong-phap.md` (slots, harmony, realm cap), `power-rankings.md` (power number), `dao-do.md` (Capability `#6`), `formations.md`, `talismans.md` (`CombatTab` `C1–C5`), `artifact-refining.md` (`Khí Đạo` & Natal Treasure), `spirit-beasts.md` (`[Companions]`), `market.md` & `npc-interaction-dialogue.md` (`Trade` → `BarterWindow`), `observer-god-mode.md` (`#50`), `npc-agency-and-arcs.md` (`#51`), `localization.md` (Rule C1)
> **Built**: `src/ui/windows/character_window.gd` (`CharacterWindow`), `src/ui/windows/illustrated.gd`
> **Patterns used** (`design/ux/interaction-patterns.md`): `Side panel with history` (`ui_windows.json` `widths.character = 0.62`), `Sticky header and pinned action bar`, `Tab bar`, `Section jumps` (per tab), `Wood ground and parchment inset`, `Portrait frame and round medallion`, `Icon tile`, `Slot card`, `Trait icon`, `Formation diagram`, `Breakdown`, `Link styles`, `Nested lockable tooltip`, `Confirm in place`, `Inline chooser`, `Look-only lock`, `Will / won't badge`, `Reply strip`, `Refusal note`. *(M1 `Text Status Pill` from `refining-window.md` is reused for the Natal Treasure micro-state badge in Gear.)*
> **Illustrated layout (approved 2026-11-24, `prototypes/ui-mood/out/r3-character-l.png`)**: On a dark rosewood ground, a framed portrait (`PortraitPicker`: painted type set, or personal portrait for authored cast; missing art uses `PlaceholderArt`) with a name plaque and the Thiên phú tiles in the left column; the Cultivation inset (realm, gauge, bottleneck), Traits medallions inset, Linh căn element gauges, Vitals tiles, and Công pháp slot cards in the right column; the remaining tabs (`Combat`, `Equipment`, `Fate & life`, and `Interact` for NPCs) use parchment insets two-by-two (one column when compact `< 1500 px`). Section reading order: `talents`, `cultivation`, `traits`, `roots`, `vitals`, `cong_phap`, `formation`, `combat`, `dao_do`, `gear`, `crafts`, `fate`, `lifespan` (with `Interact` prepending `who`, `ties`, `history`, `verbs` for another person).

---

## Purpose & Player Need

One window, two subjects.

**The player's own sheet** (`subject == ""`): *"What am I made of, how fast am I growing, and what can I change right now?"* Everything here is the player's own state, so nothing is withheld and every derived number explains itself via a structured `Breakdown`. Decisions about the self live here: which công pháp sit in which slot, combat formation & combat talisman loadout (`CombatTab`), clicking into Artifact Refining (`Khí Đạo`), opening Companions (`BeastsWindow`), and when to attempt the great breakthrough.

**Another person's sheet** (`subject == person_id`): *"Who is this, what do they think of me, and what can I do with them right now?"* It renders the same sheet in strict look-only mode (no slot changes, no formation/talisman edits, no breakthrough, plain read-only `Khí Đạo` text), preceded by an **Interact** tab: attitude, location, ties, recent history, social/trade verbs (`Greet`, `Trade` → `BarterWindow`, and future verb groups), and action bar (`Pin`, `Relations`, `Practice fight`, `Travel there`). The player always sees the full sheet (nothing is withheld for distance or acquaintance).

---

## Player Context on Arrival

- **From Portrait (Z3), Character button (Z2), or `C`**: Inspecting the full self between turns.
- **From a Z1 top-bar box (`hud.md` elements 8, 10, 34)**: Answering a cultivation, lifespan, or renown question; the sheet opens at that section's tab, scrolled to it.
- **From the Bottleneck alert (`hud.md` Z1a Group 4)**: At great perfection, deciding whether to attempt a pill or bare breakthrough (and whether to consume a Realm-Breaking Talisman).
- **From `TalismanScreen` (`"Manage Combat Pouch →"`)**: Immediately slotting newly drawn combat talismans or a *Phù Bảo*, tuning guard conditions, or toggling Blind-Fight Auto-Arm on the **Combat** tab.
- **From `RankingsWindow` (`[Character]` or any ranked person's name link)**: Comparing the player's own sheet or inspecting a rival's build and opening `Interact`.
- **From `BeastsWindow` (`[Character ›]`)**: Returning to the cultivator's own stats/loadout from companion management.
- **From `BarterWindow` (`Alt+←` / Back arrow)**: Returning directly to the NPC's `Interact` tab after finishing or inspecting a trade.
- **From a person's name, portrait, or tie link in any window, the Outliner, or the Map (`kind == "person"`)**: Deciding what to do with that NPC; opens on their **Interact** tab with the first live verb focused.

---

## Navigation Position

```text
Map Screen (HUD Z1–Z5 + Painted Continent Map)
  └── WindowHost (HUD Z6 Side Panel with History — width 0.62, history_max = 20)
        ├── CharacterWindow (kind: "character" / "person", width: 0.62; clamps <= 540 px or tab-swaps `< 1600 px` when God Drawer opens)
        │     ├── [NPC Mortal only] Tab: Interact (Who, Ties, Recent history preview + "Full Biography →", Verbs)
        │     │     └── [Trade] ──► BarterWindow (Z6, width 0.62, pushes 1 history step)
        │     ├── Tab: Overview (Thiên phú, Cultivation + Bottleneck, Traits, Linh căn, Vitals, Công pháp)
        │     ├── Tab: Biography (Unrestricted paginated Biography & Lineage, Realm/Rank Chapters, Fallen Epitaph, 2-Gen Lineage Tree, Ambition/Route strip, "Why?" causal breadcrumbs — default first tab in detached Observer Mode; see `design/ux/observer-and-chronicle.md` Surface 6)
        │     ├── Tab: Combat (Formation Editor C1–C5 + Dedicated Talisman Slots + Grouped Combat Stats)
        │     ├── Tab: Equipment (Đạo Đồ summary, Gear + Natal Badge, Crafts + player-only Khí Đạo link)
        │     │     └── [Player Khí Đạo row] ──► FullScreenHost: RefiningWindow (tab 0, return_to: "map")
        │     ├── Tab: Fate & life (Fate, Lifespan Breakdown)
        │     └── C5 Action Bar ──► Inventory / Đạo Đồ / Rankings / Companions (plus contextual wood/brass [★ Watch] / [✦ Intervene] / [⚡ Possess] strictly in Observer/Sandbox mode)
        └── TooltipLayer (ADR-0005 — above Z6, Z7, and FullScreenHost; max depth 5; Wiki fallback)
```

A Z6 side panel hosted by `WindowHost` (`src/ui/windows/window_host.gd`) at `62%` of layout width (`ui_windows.json` `widths.character = 0.62`; `794 px` at `1280×720`, `1,190 px` at `1920×1080`). The painted continent map stays live in the remaining `38%` strip for glancing, not working. Opening any linked entity (Inventory, Đạo Đồ, Rankings, Companions, another person's tie, or `BarterWindow` via `Trade`) replaces the Z6 panel and pushes one standard `WindowHost` history step (`history_max = 20`). Opening `RefiningWindow` from the player's `Khí Đạo` row closes/suspends Z6 and opens `FullScreenHost` (`{tab: 0, return_to: "map"}`).

**`EscRouter` Precedence (when `CharacterWindow` holds focus)**:
1. If a text control or IME composition is active (e.g., custom guard input on `CombatTab`, `InputGuards.is_text_input_active()`): cancel IME composition / blur input.
2. If `TooltipLayer` has an open tooltip chain: close the top tooltip level (one level per press, returning focus to parent word or source control).
3. If an `Inline chooser` (Công pháp slot picker, Talisman/Formation picker) is open or `Confirm in place` (Breakthrough) is armed: collapse/disarm it without mutating state, returning focus to its trigger button.
4. Otherwise: close `CharacterWindow` and return focus to the opener control (or Z5 End Turn / Z2 Character button if the opener is gone, `hud.md:850–853`).

---

## Entry & Exit Points

**Authoritative Section Order (`CharacterWindow.SECTIONS`)**:
`talents` (Thiên phú), `cultivation` (Cultivation), `traits` (Traits), `roots` (Linh căn), `vitals` (Vitals), `cong_phap` (Công pháp), `formation` (Formation & Combat Pouch), `combat` (Combat Stats), `dao_do` (Đạo Đồ), `gear` (Gear), `crafts` (Crafts), `fate` (Fate), `lifespan` (Lifespan). For another person, the **Interact** tab precedes these with `who` (Who they are), `ties` (Ties), `history` (Recent history), `verbs` (Verbs).

**Tabs, in order**:
- **Interact** *(another person in Mortal Play / `POSSESSED_SANDBOX` only; omitted for player and omitted in detached Observer Mode where `player == null`)*: Who they are, Ties, Recent history preview (`"Full Biography →"` jump link), Verbs
- **Overview**: Thiên phú, Cultivation (incl. Bottleneck), Traits, Linh căn, Vitals, Công pháp
- **Biography** *(default first tab on NPC sheets in detached Observer Mode; `design/ux/observer-and-chronicle.md` Surface 6)*: Fallen Epitaph (when dead), Current Ambition & Route strip (**omniscient in Observer Mode; in Mortal Play revealed strictly when `Friendly >= 30` per `assets/data/ui_hud.json` OR fresh stored `knowledge.rumour_seen[pid]` — mortal Outliner pins stay presentation-only and never unlock hidden ambitions**), unrestricted Ties & expandable 2-Gen Lineage Tree, paginated Life Biography (`25/page` via `GameQuery.biography`) with Realm/Rank Chapters, category filter pills, inline `[Spectate]` replay links, `✦ caused by your hand` ripple badges, `[Why?]` causal breadcrumbs, and Pinned Reading Position during fast-forward
- **Combat**: Formation & Combat Pouch (`formation`), Combat Stats (`combat`)
- **Equipment**: Đạo Đồ, Gear, Crafts
- **Fate & life**: Fate, Lifespan

### Entry Table

| Entry Trigger | Subject | Opens At & Initial Focus |
|---|---|---|
| Portrait click / Enter (Z3), Character button (Z2), or `C` | Player (`""`) | Overview (or last tab for same subject), top; first control focused |
| Z1 Cultivation box (`hud.md` el. 8) | Player | Overview, `cultivation` scrolled into view & focused |
| Z1 Lifespan box (`hud.md` el. 10) | Player | Fate & life, `lifespan` scrolled into view & focused |
| Z1 Renown box (`hud.md` el. 34) | Player | Fate & life, `fate` scrolled into view & focused |
| Z1a Bottleneck alert (`hud.md` Group 4) | Player | Overview, `cultivation`, Bottleneck block focused |
| `TalismanScreen` `"Manage Combat Pouch →"` | Player | Combat tab, `formation` / Dedicated Talisman Slots focused |
| `RankingsWindow` C5 `[Character]` or `BeastsWindow` `[Character ›]` | Player | Overview (or remembered tab), top; pushes `WindowHost` history step |
| Person link (any window, Outliner, Watchlist, Map, Rankings, Tie) | That person (`npc_id`) | Mortal Play / `POSSESSED_SANDBOX`: `Interact` tab, top; first live verb focused. **Detached Observer Mode (`player == null`)**: `Biography` tab (default first tab; `Interact` omitted), top focused |
| `V`, `Shift+F10`, or Gamepad `X` while a person's sheet is open | That person | Interact tab, `verbs` scrolled into view; first live verb focused |
| `BarterWindow` Back (`Alt+←` / `<`) or `WindowHost` History (`Alt+←/→`, Mouse 4/5) | Stored `(kind, subject, section)` | Restores recorded subject, tab, and section (shows gone notice if subject removed; dead people show as `(died)`) |

Default tab is **Overview** for the player, **Interact** for another person in Mortal Play / `POSSESSED_SANDBOX`, and **Biography** for another person in detached Observer Mode (`player == null`, where `Interact` is omitted — matching `design/ux/person.md:470` and `design/ux/observer-and-chronicle.md` Surface 6.1). The active tab resets to the default only when `subject` changes; reopening the same subject preserves the last tab and scroll offset. On full screens (Z6 hidden), Z1 resource boxes degrade to tooltip-only (`hud.md`).

### Exit Table

| Exit Action | Destination | Notes |
|---|---|---|
| `×`, final `Esc`, Gamepad `B`, or `C` toggle (player sheet) | Map Screen | Focus returns to opener; `TooltipLayer.close_all()`; zero unsaved mutation |
| `<` / `>`, `Alt+←/→`, Mouse 4/5 | Previous / Next `WindowHost` entry | Saves current tab/scroll into history (`history_max = 20`) |
| Player C5 `[Inventory]` / `[Đạo Đồ]` / `[Rankings]` / `[Companions]` | Target Z6 window or `FullScreenHost` (`Đạo Đồ`) | Pushes `WindowHost` history step (or closes Z6 for `FullScreenHost`) |
| Player `C3 Crafts` **Khí Đạo** row click / Enter | `FullScreenHost`: `RefiningWindow` (`{tab: 0, return_to: "map"}`) | Strictly player-only; disabled/plain text on NPC sheets |
| NPC `Interact` **`Trade`** verb | Z6 `BarterWindow` (`kind: "barter", subject: npc_id, width: 0.62`) | Pushes `WindowHost` history step; defaults to `Tier-2 Barter Tray` if `att >= 10` & either side holds Tier-2 items, else `Tier-1 Spare Goods` |
| NPC C5 `[Relations]` / `[Practice fight]` / `[Travel there]` | Relationships window / Preview Fight (`FullScreenHost`) / Focus Comparison (Travel) | Standard host transitions |
| Body entity link (equipped item → Inventory, tie → person) | Target Z6 panel | Replaces Z6 panel and pushes one `WindowHost` history step |

---

## Layout Specification

### ASCII Wireframes

#### Player's Own Sheet — Overview Tab (Z6, `62%` width at `1920×1080`)

```text
+-------------------------------------------------------------------+
| < >  Character                                                [x] |  C1 Frame
| Lâm Phong                                                         |  C2 Sticky Header
| Age 42 / 136 (94 y left)                          Rating 1,512    |
| [Overview] [Biography] [Combat] [Equipment] [Fate & life]           |  C2 Tab Bar
|-------------------------------------------------------------------|
| +----------+  CULTIVATION  Trúc Cơ · L3                           |  C3 Body (scrolls),
| | portrait |   Thanh Vân Tông, Inner Disciple · age 42 / 136      |  dark rosewood ground
| |  (framed)|   [=========-------] brass gauge                     |
| +----------+   Tu vi 1,240 / 2,000 (62%) · +38/season · 20s next  |
| [ Lâm Phong ]  (BOTTLENECK block when at great perfection)        |  Name plaque
| THIÊN PHÚ     TRAITS  (medallions, or "none yet")                 |
| [tile][tile]  LINH CĂN · tier · ×1.4   VITALS                     |
| [tile][tile]   火 Hỏa [#####--] 62     [tile][tile]               |
| [tile][tile]   木 Mộc [##-----] 31     [tile][tile]               |
|               CÔNG PHÁP  speed factor ×1.12                       |
|               [Main] [Second/#6] [Art 1] [Art 2]                  |
|               [Change][Change]  [Change] [Change]                 |
|-------------------------------------------------------------------|
| Reply strip (after an action, up to 3 wrapped lines + [×])        |  C4 Reply Strip
| [Inventory] [Đạo Đồ] [Rankings] [Companions]                      |  C5 Pinned Action Bar
+-------------------------------------------------------------------+
```

#### Player's Own Sheet — Combat Tab (Z6, `62%` width)

```text
+-------------------------------------------------------------------+
| FORMATION EDITOR (C1–C5, per diagram-editor.md; C2 Board ~52%)    |
|  [Diagram selector / Active Formation Graph]  [C3 Arts & Slips]   |
|  Plain Slots: [Art][Art]  |  Outside Formation: [Tal 1][Tal 2][PB]|
|  [▾ Guard & Phù Bảo Inspector]                                    |
|    Owned / Per-Fight Cap: 4 / 3 · Guard: [Emergency HP ≤ 50% ▾]   |
|    Phù Bảo: ● ● ○ (2/3) · Windup 1.5s · Qi 120 · Blood-Essence: 0 |
|    [✓] Blind-Fight Auto-Arm                                       |
|        "Applies to Blind fights only; Foreseen & Ambush fights    |
|         always start SAFE on Fight Preparation."                  |
|    ⚠ Phù Bảo guard is unset/trivial — assign a real condition     |
|-------------------------------------------------------------------|
| COMBAT STATS (full-width grouped parchment insets)                |
|  DEFENCE: Ward pts | Ward layer | Body shield % | Block | Evade % |
|           Soul resist                                             |
|  OFFENCE: Crit chance % | Crit mult   SUSTAIN: Health regen       |
|  RESISTANCES: Physical | Fire | Water | Wood | Metal | Earth      |
+-------------------------------------------------------------------+
```

#### Another Person's Sheet — Interact Tab (Z6, `62%` width)

```text
+-------------------------------------------------------------------+
| < >  Hạ Thanh Vân                                             [x] |
| Hạ Thanh Vân            Age 61 / 140                Rating ~1,420 |
| [Interact][Overview][Biography][Combat][Equipment][Fate & life]     |
|-------------------------------------------------------------------|
| +--------+  WHO THEY ARE   Kết Đan · L2                           |
| |portrait|   sect, rank, archetype · age                          |
| +--------+   Attitude: friendly +12 · Where: Thanh Vân (here)     |
|              Home: ... · trait medallions                         |
| TIES (medallion, kinds, partner link)   RECENT HISTORY (last 5)   |
| VERBS  Social / Favours / Conflict / Bonds                        |
|   [Greet (Hàn huyên)    ✓ will accept]                            |
|   [Trade (Giao dịch)    ✓ will accept — opens BarterWindow]       |
|   [Spar (Luận bàn)      — not in the game yet ...]                |
|-------------------------------------------------------------------|
| [Pin] [Relations] [Practice fight] [Travel there]                   |  C5 NPC Action Bar
| (Observer/Sandbox adds: [★ Watch] [✦ Intervene] [⚡ Possess])       |  (wood/brass only)
+-------------------------------------------------------------------+
```

### Layout Zones

| Zone | Holds | Scrolls |
|---|---|---|
| **C1 Frame** | Back `<`, Forward `>`, Title (`"Character"` for player; person's name for another, appending `" (died)"` when dead), Close `[×]` (`hud.md` el. 20) | No |
| **C2 Sticky Header** | Subject name, age / lifespan, rating, and the **Tab bar**. Standing (realm, sect, rank) sits inside the Cultivation inset and the name tooltip. In compact mode (`< 1500 px`, `1280×720`), the name joins the numbers on line 1 so C2 is strictly 2 lines (numbers + tab bar) | No |
| **C3 Body** | The active tab's sections in `CharacterWindow.SECTIONS` order on a dark rosewood ground (`Illustrated.ground`). **Overview**: two columns (left: portrait, name plaque, Thiên phú tiles; right: Cultivation, Traits, Linh căn + Vitals side-by-side, Công pháp slot cards). **Combat**: Formation Editor + Dedicated Talisman Slots + Guard & *Phù Bảo* Inspector, followed by full-width grouped Combat Stat tiles. **Equipment** & **Fate & life** & **Interact**: parchment insets two-by-two (one column when compact `< 1500 px`) | Yes |
| **C4 Reply Strip** | Result lines of the last action (slot change, breakthrough, formation/talisman edit, Greet), up to 3 wrapped lines + `[×]` dismiss (`Reply strip` pattern). Hidden when empty | No |
| **C5 Action Bar** | **Player (`4` buttons, `<= 4` cap)**: `[Inventory]`, `[Đạo Đồ]`, `[Rankings]`, `[Companions]` (`BeastsWindow`). **Another person (`<= 4` mortal buttons)**: `[Pin / Unpin]`, `[Relations]`, `[Practice fight]` (living non-beasts only), `[Travel there]` (elsewhere and alive only). **Contextual Observer / Sandbox Group (`design/ux/observer-and-chronicle.md` §5.3 — zero nodes in `MORTAL_PLAY`)**: adds wood-and-brass `[★ Watch / Unwatch]` (read-only safe), `[✦ Intervene]` (opens God Drawer Tab 1), and `[⚡ Possess]` (opens Drawer Tab 4 Host Comparison; disabled when dead/beast/archived/already embodied; cinnabar appears only on final irreversible confirmation) | No |

### Component Inventory

| Zone | Component | Type | Shows | Interactive |
|---|---|---|---|---|
| **C1** | Back / Forward / Close | Buttons | `WindowHost` history (`history_max = 20`) | Click, Enter, `Alt+←/→`, Mouse 4/5, `Esc` |
| **C2** | Name | Text (`HeadingLabel`) | Subject's name | Tooltip: standing (realm, level, sect & rank, or `"loose cultivator (tán tu)"`) |
| **C2** | Age & lifespan | Text | `"Age 42 / 136 (94 y left)"`; amber with `⌛` under `lifespan_warn_share` (`#E0A040` on rosewood) | Tooltip: structured Lifespan `Breakdown.to_dict().steps` via `loc.fmt` |
| **C2** | Rating | Number | Power number (Formulas E, 3-SF grouped via `loc.fmt`), `"~"` provisional, `"(stale)"` stale, `"—"` unrated | Tooltip: structured Rating/Power explanation (`base`, `offset`, one-season lag) |
| **C2** | Tab bar | Toggle buttons (`Tab bar`) | `Interact` (Mortal NPC only), `Overview`, `Biography` (default first in detached Observer Mode), `Combat`, `Equipment`, `Fate & life`; pressed state + accessible name `"<Tab>, selected"` | Click, Enter, `Ctrl+Tab` / `Ctrl+Shift+Tab`, Gamepad `LT` / `RT` *(see OQ 1)* |
| **C3 Overview** | Portrait | Framed picture (`Illustrated.framed`) | `PortraitPicker`: painted type set or personal portrait for authored cast; missing art renders **`PlaceholderArt`** (magenta-and-ink stripes, `"PLACEHOLDER · No portrait yet"`), never a finished stand-in | Decorative (skipped by screen reader); tooltip only when placeholder |
| **C3 Overview** | Name plaque | Text (`Illustrated.plaque`) | Subject's name on brass-bordered dark wood plaque | No |
| **C3 Thiên phú** | Talent tiles | `Icon tile` (focus stop) | Icon, talent name, value, grade word, signed gear/tree bonus; 2 per row | Tooltip: structured talent `Breakdown.to_dict().steps` via `loc.fmt` |
| **C3 Traits** | Trait chips | `Trait icon` medallion (focus stop, `40 px`) | One painted icon per trait (77 icons); `"none yet: deeds and fate give traits as your life goes on"` when empty; **missing trait icon renders `PlaceholderArt`** (never blank chip); accessible name `"<title> (<vi>), <group>"` | Tooltip (`hover` / `Q` / `F2`): name, group, stat lines, behavioural leanings, wiki link |
| **C3 Cultivation** | Progress | Brass `Stat bar` + single summary line | Single line under bar: `"Tu vi 1,240 / 2,000 (62%) · +38/season here · next level in 20 seasons"` (all numbers via `loc.fmt`) | Tooltip: structured cultivation-rate `Breakdown.to_dict().steps` via `loc.fmt` |
| **C3 Cultivation** | Bottleneck block | Rows + toggle + button | Shown **only at great perfection**: (1) bar full status; (2) realm condition met/unmet with current vs target value (`"qi density 1.2 / 1.4"`, `"heart demon 26 / 20"`); (3) matching pill held & quality; (4) talismans held + **`"talisman: available"` / `"talisman: used this breakthrough"`** step-lock badge + **`"Use talisman on this attempt"`** checkbox (`pha_canh`, ON by default on step's first pill attempt, pill-only `+5 pp`, disabled under `Look-only lock`); (5) **attempts made & failure insight** (`+0.00 / +0.02 / +0.04`); (6) **bare attempts used / `bare_attempt_cap`**; (7) **pill-vs-bare attempt preview** (with explicit confirmation whenever attempting bare while a matching pill is held) + **main-method realm-cap warning** (`cong-phap.md:1027–1030`: `"At <NextRealm> your <Method> runs at ×0.25. Next-tier <Element> method: <source>"` when main method's max realm `< next realm`); (8) qi deviation risk on failure; (9) **`Attempt breakthrough`** button | `Confirm in place`: arms `"Attempt the breakthrough (pill/bare)? 62% success; 8% qi deviation if it fails"` with `[Confirm]` and `[Cancel]` (initial focus `[Cancel]`, never times out); tooltip: structured chance `Breakdown.to_dict().steps` via `loc.fmt` (incl. failure insight & `q_extras_ceiling_pp` clamp) |
| **C3 Linh căn** | Element rows | Hán mark + bar + number + grade word | Element Hán mark (`火 木 水 金 土`, shape never colour alone), purity (`"—"` when absent), tier word, speed multiplier vs single root; derived variants with lines; colourblind swap palette supported | Tooltip per element: role & variant derivation |
| **C3 Vitals** | Stat tiles | `Icon tile` (focus stop) | Health (`cur / max`), Spiritual Power (*linh lực*), Soul Strength (*thần thức*), Vitality `%`, Pill Toxicity (*đan độc*, pills `−n%`), Heart Demon (*tâm ma*, backlash `%`) | Tooltip: structured `Breakdown.to_dict().steps` via `loc.fmt` per vital |
| **C3 Công pháp** | Slot cards | `Slot card` (focus stop) + `[Change]` button | **Main**, **Second (`#6` slot when Capability `#6` is held)**, **Art 1**, **Art 2**: painted icon, technique name, tier, kind, named element purity, layer `k / layers`, **`[beyond its realm]`** badge when above max realm, **auxiliary harmony badge** relative to Main (`generated ×1.15`, `neutral ×1.00`, `overcoming ×0.60`); card tooltip shows mastery to next layer, realm gate (`"layer 7 needs Core Formation"`), and structured `Breakdown` terms (`κ, g, edge, match, L, beyond`); speed factor line; known unslotted techniques with missing-root `"unusable"` markers | `[Change]` opens `Inline chooser` of fitting known techniques (unusable / already slotted greyed with reason) showing **pre-slot speed/bonus delta & seasons to match current ramp**, plus `"Empty the slot"` and `[Cancel]`. Applies immediately (no slot change ends life). Disabled under `Look-only lock` and on NPC sheets |
| **C3 Combat (`formation`)** | Formation Editor & Combat Pouch | `Formation diagram` (`C1–C5`) + Talisman sub-row + Collapsible Inspector | **(1) Formation Editor** (`diagram-editor.md` mock-up A), keeping `C2` Board (`~52%`) uncrushed at `1280×720`; **(2) Dedicated Talisman Slots (`free_slots[talisman]`)** horizontal sub-row under Plain Slots labelled **`"Outside Formation"`**; `C3` click-to-assign cards for arts, slotted combat talismans (unique template, `tier <= realm_index`, `0` spiritual power), and at most **`1` *Phù Bảo*** (never drag-only); **(3) Collapsible Guard & *Phù Bảo* Inspector**: `Owned / Per-Fight Cap` (`3 + talisman_stock`), 6 guard presets (*Emergency — Own Health ≤ 50%*, *Desperate — Own Health ≤ 30%*, *Low Power — Own Spiritual Power ≤ 50%*, *Ward — Own Health ≤ 60%*, *Finisher — Foe Health ≤ 35%*, *Opener — Fight Time ≥ 0 s*) + custom guard editor, *Phù Bảo* **`● ● ○` + `2/3`** charge pips, `gap >= 1` **`pb_windup`**, **`qi_cost`**, and **blood-essence HP cost/risk** (`50%` shortfall, full-affordability gate), persistent **Blind-Fight Auto-Arm** toggle (default `ON`) with exact 1-line helper **`"Applies to Blind fights only; Foreseen & Ambush fights always start SAFE on Fight Preparation."`**, and amber `⚠` warning banner (`#6E4600` on parchment / `#E0A040` on rosewood) if *Phù Bảo* has no guard or an always-true/trivial guard (`Fight Time ≥ 0 s`, `Own Health ≤ 100%`, `Foe Health ≤ 100%`) | Full keyboard/mouse assignment (never drag-only); locked under `Look-only lock` (`🔒`) and read-only on NPC sheets |
| **C3 Combat (`combat`)** | Grouped Combat Stat Tiles | Full-width grouped `Icon tile` insets | Compiled fighter sheet in 4 groups: **Defence** (ward points, ward layer, block, body shield, evade, soul resistance), **Offence** (crit chance, crit multiplier), **Sustain** (health regeneration), **Resistances** (typed: Physical, Fire, Water, Wood, Metal, Earth). **Units**: shares (`evade`, `crit chance`, `body shield`) as `%`; `block`, `wards`, `resistances` as points | Focus stops; tooltip explains each stat's combat role |
| **C3 Equipment (`dao_do`)** | Đạo Đồ summary | Row + button | Dao marks open, points unspent, next points milestone | `[Open Đạo Đồ]` button (player only) |
| **C3 Equipment (`gear`)** | Equipped Gear + Natal Badge | Rows + `Text Status Pill` | Equipped items by slot; attuned **Natal Treasure (*Bản Mệnh Pháp Bảo*)** displays micro-state badge **`Active +X.X%`** (when slotted) vs **`Paused — unslotted`** (when unslotted/exceeding cap) | Item tooltip (`Item tooltip` pattern); Natal badge tooltip details `natal_seasons` (`X years, Y seasons`) and Step 9b auto-resume rule; item link opens `InventoryWindow` (player only) |
| **C3 Equipment (`crafts`)** | Crafting Skills & **Khí Đạo** Row | Rows / Clickable Row | Lists each *đạo nghệ* and level (`"none yet"` if empty). **Way of Artifacts (*Khí Đạo*)** row shows `L/9`, XP progress, `refining_success`, and `refine_grade_chance` | **Player sheet**: clicking/Enter on `Khí Đạo` opens `RefiningWindow` (`FullScreenHost`, `{tab: 0, return_to: "map"}`). **NPC sheet**: strictly **plain read-only text**, never interactive and never opens `RefiningWindow` |
| **C3 Fate & life (`fate`)** | Fate rows | Text | Origin, background, birth mode (`Thiên Định` / `Tự Định`), *thiên mệnh* perks with text, renown (`"not tracked yet"`) | Tooltips on perks & origin |
| **C3 Fate & life (`lifespan`)** | Lifespan Breakdown | Structured lines | Full Lifespan `Breakdown.to_dict().steps` (base, curved bonus `raw → curved`, `lifespan_pct`, cap, age, years left) formatted via `loc.fmt` | Read-only (linked terms inside steps open tooltips) |
| **C3 Interact (`who`)** | Who they are | Inset: portrait, realm, rows | Realm, sect, rank, archetype, age; Attitude (`"not met"` or band + signed number); Where (place + `"(here)"`); Home; trait chips | Rows & chips are focus stops with tooltips |
| **C3 Interact (`ties`)** | Ties | Inset | Partner portrait medallion (`40 px`), tie kinds (`master`, `feud`, `debt`, …), partner link; `"none"` when empty; player's ties first, then up to 3 others | Partner link opens their sheet (`WindowHost` history step) |
| **C3 Interact (`history`)** | Recent history | Inset | Compact 3–5 line chronicle preview (`"none"` when empty) + **`"Full Biography →"`** button jumping to the unrestricted paginated **`Biography`** tab (`design/ux/observer-and-chronicle.md` Surface 6) | Click / `Enter` on `"Full Biography →"` switches to `Biography` tab |
| **C3 Interact (`verbs`)** | Verbs | Button rows in 4 groups: Social (5), Favours (3), Conflict (3), Bonds (4) | `Will / won't badge`: `"✓ will accept"` when live, or `"— <reason>"` (`"not here: [place]"`, `"locked while an event waits (look only)"`, `"cannot trade while dead"`, or `"not in the game yet"`). Reason is included in `accessibility_name`. **`Greet`** and **`Trade`** are live (`Trade` gated by `Will / won't badge` and attitude bands `neutral`/`warm`/`friendly`) | Click / Enter on `Greet` emits `person_verb`; Click / Enter on **`Trade`** emits `open_requested("barter", npc_id, "")` launching Z6 `BarterWindow` (defaulting to `Tier-2 Barter Tray` if `att >= 10` & either side holds Tier-2 items, else `Tier-1 Spare Goods`) |
| **C4** | Reply strip | Text + `[×]` dismiss | Up to 3 wrapped result/error lines of last action | Dismiss button, next action, or panel close |
| **C5** | Player Action Bar | 4 Buttons | `[Inventory]`, `[Đạo Đồ]`, `[Rankings]`, **`[Companions]`** (`BeastsWindow`) | Click, Enter (`open_requested`) |
| **C5** | NPC Action Bar | Up to 4 mortal buttons + contextual Observer/Sandbox group | Mortal: `[Pin / Unpin]`, `[Relations]`, `[Practice fight]` (living non-beasts only), `[Travel there]` (elsewhere & alive only). **Strictly when `observer_mode == true` or `sandbox_mode == true` (zero nodes in `MORTAL_PLAY`, matching C5 Action Bar (`L197`) & `design/ux/observer-and-chronicle.md` §5.3)**: appends contextual wood-and-brass `[★ Watch / Unwatch]`, `[✦ Intervene]`, and `[⚡ Possess]` (disabled on dead/beast/archived/already-embodied; cinnabar strictly on final irreversible confirmation inside Drawer/modal) | Click, Enter (`person_*` / Observer & Sandbox actions) |

Sections never vanish: an empty section displays `"none"` (or `"none yet"`). The Combat stats section reads the compiled fighter (identical to a real/practice fight).

### Information Hierarchy

1. **Identity & Navigation (C2)**: Who, age/lifespan, power rating, and Tab bar always pinned at top.
2. **NPC Actionability first (Interact tab)**: For another person, attitude, location, ties, and live verbs (`Greet`, `Trade`) come first.
3. **Growth (Cultivation & Bottleneck)**: The primary per-season decision on the player's Overview tab.
4. **Build Foundation (Thiên phú, Traits, Linh căn, Vitals, Công pháp, Formation/Combat Pouch)**: Why every derived number is what it is.
5. **Progression & Record (Combat Stats, Đạo Đồ, Gear/Natal, Crafts/Khí Đạo, Fate, Lifespan)**.

---

## States & Variants

| State / Variant | Trigger | What Changes Visually & Behaviorally |
|---|---|---|
| **Populated / Normal** | Standard open with active player or living NPC | As wireframes; all tooltips, tabs, and permitted actions live |
| **Empty (New Character)** | Fresh game start before deeds, gear, crafts, or rating batch | Traits shows `"none yet: deeds and fate give traits as your life goes on"`; Crafts shows `"none yet (practice raises them)"`; Gear shows `"none"`; secondary Công pháp slots show `"Empty"`; Rating shows `"—"` (unrated); no section vanishes |
| **At Great Perfection** | Player reaches realm stage great perfection | Bottleneck block appears in Cultivation (bar status, condition, pill, `use_talisman` toggle & step-lock badge, failure insight, bare attempts / cap, realm-cap warning, `Attempt breakthrough`) |
| **Realm Cap / Last Realm** | Subject is at `gd.realms().size() - 1` | Cultivation displays `"the highest realm"` with no next-level line and no Bottleneck block |
| **Action Refused** | Session refuses slot change, breakthrough, or combat loadout edit | Reason prints in `C4 Reply strip` and in a `Refusal note` beside the control (`2,000 ms`, `AccessibilityServer.LIVE_ASSERTIVE`); view refreshes from session after job |
| **Error (Failed Job / Unexpected Return)** | `BackgroundCall.finish()` returns non-`Dictionary` or `{ok: false}` (`ADR-0006`) | Zero game-state mutation; `C4 Reply strip` shows plain-language recovery line (`"Could not complete action: <reason>. Nothing was spent."`) announced via `AccessibilityServer.LIVE_ASSERTIVE`; controls unlock and view refreshes |
| **Look-Only Lock (`pending_blocker`)** | `GameSession.pending_blocker().kind != "none"` following strict `ADR-0006` D2 precedence (`life_over → perk_pick → event → mercy → none`) | Mutating controls (`Change`, `Attempt breakthrough`, `use_talisman` toggle, `CombatTab` formation/talisman/guard/Auto-Arm edits, NPC `Interact` verbs including `Greet`/`Trade`) show `>= 16 px` `🔒` badge, disable, and state `"locked while <blocker> waits (look only)"` in tooltip & `accessibility_name`. Reading, tab switching, scrolling, `Pin`, `Relations`, and tooltips stay live |
| **Loading / Busy (Job Running)** | `BackgroundCall` active (End turn or action resolving) | Host does not read `GameSession` (`ADR-0006`); window keeps its last view; all mutating buttons disabled; after `resolve_notice_delay` (`300 ms`) shows subtle `"Resolving…"` indicator; host-owned `TooltipLayer.busy: Callable` returns `true` (`ADR-0005`; `CharacterWindow` never assigns a `bool` to `TooltipLayer.busy`); live locale switch refused with `loc.t("err.busy.season_resolving")` (`ADR-0010`) |
| **Dead (Life Ended)** | `alive == false` (player post-death or deceased NPC) | Sheet stays readable as at death; C1 title appends `" (died)"`; strict look-only; on NPC Interact tab every verb (including `Trade`) is greyed with `"cannot interact while dead"`; `Practice fight` and `Travel there` hidden (`Pin` & `Relations` stay) |
| **Another Person (Look-Only)** | `subject != ""` and `subject != player_id` | Interact tab first and open; Công pháp `[Change]`, Bottleneck, `CombatTab` edits disabled; `Khí Đạo` row rendered as plain read-only text (never opens `RefiningWindow`); C5 swaps to NPC action bar |
| **Person Not Met / Elsewhere / Gone** | Unmet NPC, NPC at another place, or stale history entry (`{gone: true}`) | **Not met**: Attitude reads `"not met"`, nothing hidden. **Elsewhere**: Where omits `"(here)"`, all verbs including `Trade` greyed `"not here: [place]"`, `[Travel there]` shown. **Gone**: body shows `"This window's subject is gone."`, `<` / `>` history arrows stay working, zero error |
| **Missing Art (`PlaceholderArt`)** | Missing portrait texture or missing trait icon file | Portrait frame and trait chip render `PlaceholderArt` (magenta-and-ink stripes, `"PLACEHOLDER"` tooltip), keeping exact layout geometry; never an empty box or finished-looking stand-in |
| **Compact (`< 1500 px` / `1280×720`)** | Layout width `< 1500 px` (`compact_width`) | C2 collapses to 2 lines (name + numbers on line 1, Tab bar on line 2); non-Overview tabs stack parchment insets into 1 column; `CombatTab` keeps `C2` Board (`~52%`) uncrushed; zero horizontal scroll; Art Bible §7.11 type scale (`hud.md:826`) preserved |
| **Timed Elements Summary** | Cross-screen timed feedback | `tooltip_delay` `300 ms` (adjustable), `tooltip_lock_delay` `1,000 ms` (adjustable), `tooltip_close_grace` `300 ms` (adjustable), `refusal_seconds` `2,000 ms`, `resolve_notice_delay` `300 ms`. Armed `Confirm in place` and `Inline chooser` **never time out** |

---

## Interaction Map

| Input | Action |
|---|---|
| `C` | Open player sheet (top) / toggle close when player sheet is open |
| `Tab` / `Shift+Tab` | Next / previous control in numbered focus order |
| `F6` / `Shift+F6` | Jump between HUD zones and `CharacterWindow` (`hud.md:818`) |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` | Next / previous tab (wraps; skips `Interact` on player sheet) |
| Click / `Enter` on Tab button | Switch to that tab; collapses open chooser & disarms armed confirm |
| `Home` / `End` | First / last section heading of the open tab |
| `Up` / `Down`, Wheel, `PgUp` / `PgDn`, Right Stick | Scroll `C3 Body` (or step options inside an open `Inline chooser`) |
| `Q` or `F2` (`tooltip_open`) / Hover / Middle-click | Open focused control's `Nested lockable tooltip` (`Q`/`F2` opens locked with focus inside; `F2` works even while text input is focused) |
| `V` / `Shift+F10` / Gamepad `X` (on NPC sheet) | Open `Interact` tab and focus the first live verb (`Shift+F10` works even when letter hotkeys are off) |
| Click / `Enter` on Công pháp `[Change]` | Open `Inline chooser`; `Up`/`Down` pick, `Enter` applies, `Esc` cancels |
| Click / `Enter` on `Attempt breakthrough` | Arms `Confirm in place` (initial focus `[Cancel]`); `[Confirm]` dispatches `breakthrough`; `[Cancel]` or `Esc` disarms |
| Click / `Enter` on `CombatTab` card / slot / toggle | Assigns combat talisman or *Phù Bảo* by click/keyboard (never drag-only); toggles Blind-Fight Auto-Arm; edits guard preset/condition |
| Click / `Enter` on Player `Khí Đạo` row | Opens `RefiningWindow` (`FullScreenHost`, `{tab: 0, return_to: "map"}`); no-op plain text on NPC sheets |
| Click / `Enter` on Interact `Greet` / `Trade` | `Greet` emits `person_verb`; `Trade` emits `open_requested("barter", npc_id, "")` launching Z6 `BarterWindow` |
| `Alt+←` / `Alt+→`, Mouse 4 / 5 | `WindowHost` Back / Forward history |
| `Esc` / Gamepad `B` | Runs `EscRouter` 4-step stack (IME/text blur → top tooltip → chooser/confirm → close panel) |
| Gamepad `D-pad` / `A` / `B` / `Y` / `X` / `LT` / `RT` | `D-pad` moves focus; `A` activates; `B` runs `EscRouter`; `Y` opens locked tooltip; `X` jumps to NPC `Interact` verbs; **`LT` / `RT` step tabs** (aligned with OQ 1 & `interaction-patterns.md:524`; `LB` / `RB` remain HUD window buttons) |

**Numbered Focus Order**:
`1. C1 Frame (<, >, ×)` → `2. C2 Sticky Header (Name, Age/Lifespan, Rating, Tab bar)` → `3. C3 Body (active tab top-to-bottom: section headings, tiles, trait chips, bottleneck controls, slot cards & Change buttons, formation/talisman slots & Guard Inspector, gear/Khí Đạo links, or Interact ties & verbs)` → `4. C4 Reply Strip (dismiss button when visible)` → `5. C5 Action Bar (4 buttons left-to-right)`.

**IME & Text-Input Guard (`ADR-0010`)**: Single-letter hotkeys (`C`, `V`, `Q`) are suppressed whenever `InputGuards.is_text_input_active()` is `true` (checking `LineEdit`/`TextEdit` focus and `if DisplayServer.has_feature(DisplayServer.FEATURE_IME):` for active Vietnamese IME composition). Non-letter shortcuts (`F2`, `Shift+F10`, `Ctrl+Tab`, `Esc`) remain active. All keys are rebindable (`hud.md`).

---

## Data Requirements

- **Pure-Peek Boundary (`ADR-0006` / `ADR-0017`)**: Core sheet fields read through `GameQuery.character(s, person_id)` (`""` or player id for player), and paginated Biography, Lineage, Ambition/Travel, and causal breadcrumbs read through **`GameQuery.biography(s, pid, opts)`** (`25/page`, `< 33 ms`, keyed by `(state_revision, mode, subject, filter, page, page_size, locale)`). Both return deep copies (`duplicate(true)`) without mutating `WorldDB`, `to_dict()`, or `session.rng`, and without creating a rating record or marking an unmet NPC met. `src/ui/` holds zero references to `WorldDB` or non-allowlisted `GameSession` internals.
- **Frozen `DataRegistry` / `GameData` Single-Reader Rule (`ADR-0012`)**: All static content (`traits.json`, `cultivation_realms.json`, `ui_windows.json`, techniques, items, talismans, refining tables) is read exclusively from frozen `DataRegistry` / `GameData` inside `GameQuery.character` / `GameQuery.traits_view`. **Direct `FileAccess` reads of `res://assets/data/traits.json` or any `assets/data/*.json` inside `CharacterWindow` or `src/ui/` are forbidden.** Ephemeral `StatSheet` is built once per refresh inside `GameQuery`, never per hover frame (`ADR-0013`).
- **Structured `Breakdown.to_dict().steps` (`ADR-0013` & `ADR-0005`)**: Every derived-number Breakdown returned by `GameQuery.character` (Lifespan, Cultivation Rate, Breakthrough Chance, 6 Talents, Vitals, Technique Speed) is passed as structured **`Breakdown.to_dict()`** (`{total, steps: [{label, step_label, op, value, pct, lo, hi, bound_kind, clamped_side, ...}]}`), rendered in `CharacterWindow` and `TooltipLayer` via dependency-injected `LocaleFormat` (`loc.fmt`). **Calling `Breakdown._fmt()`, `Breakdown.fmt()`, or coupling to plain-text `Breakdown.lines()` in `CharacterWindow` / `src/ui/` is forbidden.**
- **Update Frequency**: Read on window open, after every completed `BackgroundCall` job (action or End turn), and on `WindowHost` Back/Forward steps. Never polls; never reads while `BackgroundCall` is active (`TooltipLayer.busy.call() == true`).
- **History Staleness**: History entries store `(kind, subject_id, section)`. On Back/Forward: dead people show as `(died)` (record persists); removed records (`{gone: true}` or `{}`) show `"This window's subject is gone."` without skipping the history entry; the player's own entry never goes stale.

| Section / Element | Owning System | Empty / Unknown Handling |
|---|---|---|
| Header rating | Power Rankings (`power-rankings.md`) | `"—"` unrated, `"~1,512"` provisional, `"(stale)"` stale |
| Cultivation, Bottleneck, `pha_canh` toggle | Realms (`canh-gioi.md`) + Talismans (`talismans.md`) | `"the highest realm"` at cap; Bottleneck absent below great perfection; `"talisman: none held"` / `"used this breakthrough"` |
| Linh căn | Character Stats (`linh-can.md`) | `"—"` for absent elements |
| Thiên phú, Vitals, Lifespan | Character Stats (`character-stats.md`) | Never empty; structured `Breakdown.to_dict().steps` |
| Formation & Combat Pouch | Formations (`formations.md`) + Talismans (`talismans.md`) | `"Default line"` if no diagram; `"Empty"` talisman slots; `"No Phù Bảo slotted"` |
| Combat Stats | Combat (`combat.md`, fighter compiler) | `"—"` when fighter cannot compile |
| Công pháp | Công Pháp (`cong-phap.md`) + Đạo Đồ (`#6`) | `"Empty"` slot; `#6` slot omitted unless Capability `#6` held; `"none"` known |
| Đạo Đồ summary | Đạo Đồ (`dao-do.md`) | `"0 open"` |
| Gear & Natal Treasure badge | Item Database (`item-database.md`) + Artifact Refining (`#16`, `artifact-refining.md`) | `"none"` gear; Natal badge omitted when `natal_item_id == ""` |
| Crafts & **Khí Đạo** row | Crafting / Artifact Refining (`#16`, `artifact-refining.md`) | `"none yet (practice raises them)"`; `Khí Đạo` L0 when untrained |
| Fate | Origins, Progression Edges | Renown `"not tracked yet"` |
| Traits | NPC Traits (`GameQuery.traits_view` via frozen `GameData`) | `"none yet: deeds and fate give traits as your life goes on"` |
| Interact: who, ties, history | NPC Relationships (`GameQuery.person`) | `"not met"`, `"none"` |
| Interact: verbs (`Greet`, `Trade`) | NPC Interaction (`npc-interaction-dialogue.md`) + Market (`#20`, `market.md`) | Greyed with explicit reason (`not here`, `locked`, `dead`, `not built`) |
| Biography / Ambition & Travel | Observer & God Mode (`#50`, `observer-god-mode.md`) + NPC Agency & Arcs (`#51`, `npc-agency-and-arcs.md`) via `GameQuery.biography(s, pid, opts)` | Veiled below `Friendly >= 30` unless fresh `knowledge.rumour_seen[pid]` in Mortal Play (omniscient in Observer Mode); `"Life record archived"` for compacted Tier-2 stubs; `"Origin lost to history"` when `cause_ref` absent |

---

## Events Fired

| Trigger Control | Event / Action Emitted | Notes |
|---|---|---|
| Công pháp `Inline chooser` pick | `action_requested("set_slot", [slot, index, key, confirm])` | Off-thread `BackgroundCall`; refreshes sheet on return |
| Bottleneck armed `[Confirm]` | `action_requested("breakthrough", [confirm_bare, use_talisman])` | Passes live `use_talisman` boolean from toggle (never hardcoded `true`); breakthrough result also triggers HUD banner/summary |
| `CombatTab` formation / talisman / guard / Blind Auto-Arm edits | `action_requested("set_formation", [...])`, `action_requested("set_talisman_slot", [...])`, `action_requested("set_talisman_guard", [...])`, `action_requested("set_blind_auto_arm", [enabled])` | Locked under `Look-only lock` & on NPC sheets |
| Player C5 `[Inventory]` / `[Đạo Đồ]` / `[Rankings]` / `[Companions]` | `open_requested("inventory", "", "")`, `open_requested("dao_do", "", "")`, `open_requested("rankings", "", "")`, **`open_requested("beasts", "", "")`** | Pushes `WindowHost` history (or opens `FullScreenHost` for `Đạo Đồ`) |
| Player `C3 Crafts` **Khí Đạo** row | `open_requested("refining", "", "")` (`FullScreenHost`, `{tab: 0, return_to: "map"}`) | Player sheet only; never emitted on NPC sheets |
| NPC `Interact` **`Trade`** verb | **`open_requested("barter", npc_id, "")`** | Launches Z6 `BarterWindow` (`width: 0.62`, 1 history step) |
| NPC `Interact` `Greet` / C5 buttons | `person_verb [id, verb]`, `person_pin [id, pin_on]`, `person_relations [name]`, `person_fight [id]`, `person_travel [place_id]` | Handled by `MapScreen` |
| Contextual Observer / Sandbox `C5` (`[★ Watch / ★★]`, `[✦ Intervene]`, `[⚡ Possess]`) | `observer_watch_toggled(pid, watched, star_level)` (`GameSession.observer_set_watch`), `observer_intervene_requested(pid)` (opens God Drawer Tab 1), `observer_possess_requested(pid)` (opens Drawer Tab 4 Host Comparison) | Strictly injected when `observer_mode == true` or `sandbox_mode == true` (zero nodes in `MORTAL_PLAY`); Watch/Star disabled while `TurnController.resolving == true` (`ADR-0006`); wood/brass launchers only (`design/ux/observer-and-chronicle.md` §5.3) |
| Body entity links (tie → person, gear → inventory) | `open_requested("person", partner_id, "")`, `open_requested("inventory", item_id, "")` | Standard `WindowHost` history push |
| Tab switches, section jumps, tooltip opens, Inspector collapse | `null` (UI-local state only) | Zero `GameSession` / `WorldDB` mutation |

---

## Transitions & Animations

- **Panel open / close (`WindowHost`)**: Slides over `motion_fast` (`150 ms`).
- **Reply strip (`C4`)**: Slides up over `motion_fast` (`150 ms`).
- **Cultivation bar & tiles**: Do not animate on open/refresh.
- **Reduced Motion (`ADR-0010`)**: All transitions snap in **`0 ms`** when either the in-game Reduced Motion setting is enabled **or** `DisplayServer.accessibility_should_reduce_animation() == 1` (strict `== 1` comparison, never GDScript truthiness).

---

## Input Method Completeness Checklist

- [x] **Keyboard**: Every control reachable via `Tab`/`Shift+Tab`, `F6`, `Home`/`End`, `Ctrl+Tab`/`Ctrl+Shift+Tab`, `Enter`/`Space`, `Esc`, `V`/`Shift+F10`, `Alt+←/→`; no drag-only actions (`CombatTab` talismans and Công pháp slots are click/keyboard assignable).
- [x] **Mouse**: Every tab, tile, card, chip, slot, link, and C5 button clickable; every derived number hoverable; Mouse 4/5 step history.
- [ ] **Gamepad (Partial)** *(open build item: OQ 1)*: `D-pad` focus, `A` activate, `B` `EscRouter`, `Y` locked tooltip, `X` NPC Interact verbs; **`LT` / `RT` tab switching** (`LB` / `RB` untouched for HUD window buttons) is decided and specced here, awaiting gamepad pass wiring in `character_window.gd`.
- [x] **No hover-only information**: `Q` and `F2` (`tooltip_open`) and Gamepad `Y` open every tooltip locked with keyboard/gamepad focus inside.

---

## Accessibility

Committed tier: **Standard + Reduced Motion + AccessKit menu/panel screen-reader support** (`design/accessibility-requirements.md`).

- **Type Scale & Hit-Target Floors (Art Bible §7.11, `hud.md:826`)**: Follows the Art Bible §7.11 recommended type scale (`11–28 px` at `100%` scale — body typically `14–16 px`, secondary/tooltip detail `14 px`, micro-labels/badges `11–13 px`, retiring the old hard `14/16 px` minimum font-size floor per 2026-12-01 ruling), governed by `>= 4.5:1` contrast, visual legibility review at `1280×720` and `1920×1080`, and `75%–150%` `UiScale` + automatic scaling above `1080p`; interactive hit targets `>= 24×24` screen px at `75%` scale (`32` layout px); lock badges (`badge_lock_brass.png`) `>= 16 px`.
- **Binding Contrast Targets**:
  - Text on parchment (`#E3D4AE` / `Illustrated.PAPER`) AND bone text on dark rosewood (`Illustrated.GROUND`, plaque, tab buttons): **`>= 4.5:1`** (WCAG AA).
  - Amber warnings on parchment (e.g., *Phù Bảo* missing/trivial guard, realm-cap warning): strictly **`#6E4600`** (`>= 4.5:1` on parchment; never wood-only `#E0A040` on parchment; `#E0A040` is reserved for dark rosewood headers like C2 lifespan warning `⌛`).
  - Non-text graphics (bars, focus rings, Hán marks, badges, lock icons): **`>= 3:1`** against their immediate background (parchment OR dark wood).
- **Never Colour Alone & Colourblind Coverage**: Element gauges always show Hán mark (`火 木 水 金 土`), numeric purity, and grade word, and respect the red-green colourblind swap palette (`accessibility-requirements.md`). Armed breakthrough changes button text (`[Confirm]` / `[Cancel]`), Natal badge shows text (`Active +X.X%` / `Paused — unslotted`), and verbs show `✓` / `—` plus text reason.
- **Godot 4.7.1 AccessKit & Live Regions (`ADR-0005` / `ADR-0010`)**:
  - Set `Control.accessibility_live` using **`AccessibilityServer.LIVE_POLITE`** (for `C4 Reply strip` results and tab-switch announcements) and **`AccessibilityServer.LIVE_ASSERTIVE`** (for `Refusal note`, armed breakthrough confirmation, job errors, and death banner) — **never** deprecated `DisplayServer.AccessibilityLiveMode`.
  - Query OS accessibility preferences via strict tri-state `== 1` checks: `DisplayServer.accessibility_should_reduce_animation() == 1`, `DisplayServer.accessibility_should_increase_contrast() == 1`, `DisplayServer.accessibility_screen_reader_active() == 1` (never truthiness, as `-1` is truthy in GDScript).
  - **Busy Guard (`ADR-0005`)**: `TooltipLayer.busy` is a host-owned **`Callable`** wired by `MapScreen` to its `BackgroundCall` guard (`CharacterWindow` never assigns a `bool` to `TooltipLayer.busy`).
- **Screen-Reader Semantics**:
  - Panel opens as a named region (`"Character sheet, Lâm Phong"` or `"Character sheet, Hạ Thanh Vân"`), moving focus to its first control (or first live verb on NPC Interact).
  - Section headings expose the heading role and are focus stops.
  - Buttons carry action-specific names (`"Back"`, `"Forward"`, `"Close character sheet"`, `"Change main technique"`, `"Attempt breakthrough"`, `"Open Artifact Refining — Khí Đạo L3"`, `"Open Companions"`).
  - Bars expose full text values (`"Hỏa purity 62, Trung phẩm"`, `"Cultivation 62 percent, 1,240 of 2,000"`).
  - Tiles, slot cards, and trait chips expose descriptive accessible names (`"Căn cốt 54, …"`, `"Main: [technique], L3/9"`, `"[trait] ([vi]), [group]"`). Verbs include their availability reason (`"Trade (Giao dịch): will accept"`, `"Spar (Luận bàn): not here: Thanh Vân"`).
  - **Portraits are decorative** (`accessibility-requirements.md:253`, `interaction-patterns.md:573–574`): skipped by screen readers because the title, plaque, and standing rows convey all identity facts. Missing portraits and missing trait icons render **`PlaceholderArt`**.
  - Tab buttons currently expose `"<Tab>, selected"` in their accessible name; full `tablist` / `tab` / `tabpanel` roles are tracked in OQ 1.

---

## Localization Considerations

- **Dependency-Injected `Loc` / `LocaleFormat` (`ADR-0010`)**: 100% of UI strings, plurals, data labels, and formatted numbers in `CharacterWindow` route through dependency-injected **`loc.t()`**, **`loc.tn()`**, **`loc.resolve_data()`**, and **`loc.fmt.*`** (`LocaleFormat`). **Bare `tr()`, `tr_n()`, `TranslationServer.translate()`, and legacy `HudReadouts` static formatting are forbidden in `src/ui/`.**
- **Terminology Rule C1 (`localization.md`)**: Always write **Way of Artifacts (*Khí Đạo*)** and **Artifact Refining (*Luyện Bảo* / *Luyện Chế*)** — **never** bare `"Luyện Khí"` for refining (which denotes Qi Refining).
- **Typography & Vietnamese Diacritics (`ADR-0010`)**: Enforce `1.35 <= effective_line_height / px <= 1.55` and `rendered_glyph_bbox_h <= effective_line_height` across all labels, plaques, and buttons so stacked Vietnamese uppercase diacritics (e.g., *Luyện Khí*, *Đạo Đồ*, *Phù Bảo*) never clip vertically.
- **IME Guard**: `InputGuards.is_text_input_active()` (guarded by `if DisplayServer.has_feature(DisplayServer.FEATURE_IME):`) suppresses single-letter shortcuts during Vietnamese typing in any text field (e.g., custom CombatTab guard inputs).
- **`+40%` `en_PSEUDO` (`««...»»`) Expansion & Layout-Critical Text Budget**: Every fixed-size container must accommodate `+40%` expansion over English without clipping or horizontal scroll (wrapping or growing cleanly):

| Layout-Critical Element | EN Max Chars | VI Max Chars | `+40%` `en_PSEUDO` Budget | Overflow Behavior |
|---|---:|---:|---:|---|
| Tab bar labels (`Interact`, `Overview`, `Biography`, `Combat`, `Equipment`, `Fate & life`) | 12 | 16 | 17 | `HFlow` wrap / grow height if needed; never clip |
| Name plaque (`C3 Overview`) | 24 | 30 | 34 | Wraps to 2 lines cleanly (`AUTOWRAP_WORD_SMART`) |
| Thiên phú & Vitals tile labels | 14 | 18 | 20 | Wraps inside tile header; value line never truncates numbers |
| Trait tooltip title (`name (Hán-Việt)`) | 32 | 38 | 45 | Wraps inside `TooltipLayer` panel |
| Công pháp slot card title | 26 | 32 | 36 | Wraps up to 2 lines under `72 px` icon frame |
| Interact verb name + gloss | 28 | 34 | 40 | Wraps inside left column; `Will / won't` column stays fixed |
| C5 Action Bar buttons (4 buttons) | 14 | 18 | 20 | Wraps label or shrinks padding; zero horizontal overflow at `1280×720` |
| CombatTab Blind-Fight Auto-Arm helper | 96 | 115 | 135 | Wraps freely full-width inside Inspector inset |

---

## Acceptance Criteria

- [ ] `[GdUnit]` `GameQuery.character` returns name, standing, age, lifespan, rating, cultivation progress/rate, five element purities, six talents, vitals, formation/combat pouch state, grouped combat stats, four/five Công pháp slots (incl. `#6` when held), known techniques, gear + Natal Treasure status, crafts + `Khí Đạo`, Đạo Đồ counts, fate, traits, and structured `Breakdown.to_dict().steps` for rate, lifespan, breakthrough chance, vitals, and each talent.
- [ ] `[GdUnit]` Calling `GameQuery.character(s, id)` leaves `to_dict()` and `session.rng` unchanged, creates no rating record for an unrated player, runs no rating panel, and does not add an unmet NPC to the met list; dead NPC returns `alive == false`; missing id returns `{gone: true}`.
- [ ] `[GdUnit]` **ADR-0012 & ADR-0013 compliance**: Static scan & unit test verify `character_window.gd` contains zero `FileAccess` reads of `assets/data/*.json` (all traits/static data flow from frozen `GameData` via `GameQuery`), zero calls to `Breakdown._fmt()`, `Breakdown.fmt()`, or `Breakdown.lines()`, and renders all tooltips & Lifespan Breakdown from structured `Breakdown.to_dict().steps` via `loc.fmt`.
- [ ] `[GdUnit]` **ADR-0010 compliance**: Static scan & unit test verify `character_window.gd` uses dependency-injected `loc.t()` / `loc.tn()` / `loc.resolve_data()` / `loc.fmt.*` with zero bare `tr()`, `tr_n()`, or `TranslationServer.translate()`, and uses `Khí Đạo` / `Luyện Bảo` (never bare `"Luyện Khí"` for refining).
- [ ] `[GdUnit]` **ADR-0005 compliance**: `CharacterWindow` never assigns a `bool` to `TooltipLayer.busy` (reads host-owned `Callable`); `C4 Reply strip` uses `AccessibilityServer.LIVE_POLITE`, and `Refusal note` / armed breakthrough / error use `AccessibilityServer.LIVE_ASSERTIVE` (zero references to deprecated `DisplayServer.AccessibilityLiveMode`); OS reduced-motion checks use strict `== 1`.
- [ ] `[GdUnit]` **Player, Mortal NPC & Detached Observer tabs & sections**: Player view builds 5 tabs (`Overview`, `Biography`, `Combat`, `Equipment`, `Fate & life`, no `Interact`, default `Overview`); Mortal Play / `POSSESSED_SANDBOX` NPC view builds 6 tabs (`Interact`, `Overview`, `Biography`, `Combat`, `Equipment`, `Fate & life`, default `Interact`); detached Observer Mode (`player == null`) NPC view builds 5 tabs (`Overview`, `Biography`, `Combat`, `Equipment`, `Fate & life`, `Interact` omitted, **`Biography` default first tab**), with `CharacterWindow.tab_of(section)` mapping `"formation"` and `"combat"` to `Combat` and all sections matching `SECTIONS` order; `Ctrl+Tab` / `Ctrl+Shift+Tab` step and wrap cleanly.
- [ ] `[GdUnit]` **M1 `BeastsWindow` `[Companions]`**: Player C5 action bar displays exactly 4 buttons (`Inventory`, `Đạo Đồ`, `Rankings`, `Companions`), and activating `[Companions]` emits `open_requested("beasts", "", "")`.
- [ ] `[GdUnit]` **M1 `RefiningWindow` `Khí Đạo` & Natal Badge**: Player `C3 Crafts` `Khí Đạo` row shows `L/9`, XP, `refining_success`, `refine_grade_chance` and emits `open_requested("refining", "", "")`; on any NPC sheet the `Khí Đạo` row is non-interactive plain text and emits nothing. `C3 Gear` shows `Active +X.X%` vs `Paused — unslotted` for the attuned Natal Treasure.
- [ ] `[GdUnit]` **M1 `TalismanScreen` `CombatTab` `C1–C5`**: Combat tab renders Formation Editor, Dedicated Talisman Slots (`"Outside Formation"`), click-to-assign combat talismans & max `1` *Phù Bảo*, collapsible Guard & *Phù Bảo* Inspector (`Owned / Cap`, 6 presets + custom guard, `● ● ○` + `2/3` pips, `gap >= 1` `pb_windup`/`qi_cost`/blood-essence cost, Blind-Fight Auto-Arm default `ON` with exact helper text, `#6E4600` amber `⚠` on missing/trivial *Phù Bảo* guard), and grouped Defence/Offence/Sustain/Resistances tiles with `%` vs points units.
- [ ] `[GdUnit]` **M1 `BarterWindow` `Trade` & NPC `Interact`**: On an NPC's `Interact` tab (co-located, living, no blocker), both `Greet` and `Trade` are enabled with `"✓ will accept"` (when attitude permits); activating `Trade` emits `open_requested("barter", npc_id, "")`; when elsewhere, dead, or under `pending_blocker().kind != "none"`, `Trade` and `Greet` disable with exact reason in text and `accessibility_name`.
- [ ] `[GdUnit]` **Bottleneck & Công pháp rules**: Bottleneck appears only at great perfection, shows `use_talisman` toggle (ON by default on first pill attempt, step-lock badge), attempts/failure insight, bare cap, main-method realm-cap warning, and emits `action_requested("breakthrough", [confirm_bare, use_talisman])` only on `[Confirm]` (initial focus `[Cancel]`). Công pháp renders `#6` slot when held, auxiliary harmony (`×1.15/×1.00/×0.60`), `[beyond its realm]`, and pre-slot speed/ramp preview.
- [ ] `[GdUnit]` **Look-only, Refusal, Error, History & Missing Art**: Under any non-`"none"` `pending_blocker().kind`, all mutating controls lock with `🔒`; failed/non-`Dictionary` job writes recovery text to `Reply strip` with zero mutation; dead/gone history entries remain navigable via `<` / `>`; missing portrait or missing trait icon builds `PlaceholderArt` (never blank or generic stand-in).
- [ ] `[GdUnit]` **Performance**: Opening (read + build) for player Overview and heaviest NPC Interact fixture takes `< 50 ms`; tab switching takes `< 50 ms`.
- [ ] `[Screenshot]` `1280×720` (compact: 2-line C2 header, 1-column non-Overview insets, uncrushed `CombatTab` `C2` board) and `1920×1080` at `75%`, `100%`, and `150%` UI scale across `Overview`, `Biography`, `Combat`, `Equipment`, `Fate & life`, and `Interact`: `62%` width, zero clipping, Art Bible §7.11 type scale (`hud.md:826`), `>= 4.5:1` text contrast (both parchment and dark wood) and `>= 3:1` non-text contrast, `#6E4600` amber warnings on parchment. Retained in `production/qa/evidence/`.
- [ ] `[Screenshot]` **`en_PSEUDO` (`+40%`) & `vi` locale pass**: All 6 mortal / 5 detached Observer tabs at `1280×720` and `1920×1080` show zero clipping, zero horizontal scroll, and clean Vietnamese double-diacritic line-height (`1.35–1.55`). Retained in `production/qa/evidence/`.
- [ ] `[Manual]` Keyboard-only, mouse-only, and Gamepad Partial traversal reaches every control; `Q`/`F2`/Gamepad `Y` opens locked tooltips on tiles, cards, and trait chips; Reduced Motion (`in-game` and OS `== 1`) opens panel instantaneously (`0 ms`); NVDA announces region name (`"Character sheet, <Name>"`), section headings, selected tab state, polite `C4 Reply strip` / tab switches (`AccessibilityServer.LIVE_POLITE`), and assertive `Refusal note` / armed breakthrough confirm (`AccessibilityServer.LIVE_ASSERTIVE`).

---

## Open Questions & Tracked Build Follow-Ups

1. **Tabs for gamepad and screen reader (`character_window.gd` build follow-up):** Decided `LT` / `RT` step tabs on the character sheet (`LB` / `RB` remain HUD window buttons); needs wiring in the gamepad pass. Full `tablist` / `tab` / `tabpanel` AccessKit roles stay open for the accessibility pass (currently buttons expose `"<Tab>, selected"`).
2. **Interact verbs beyond `Greet` and `Trade`:** Per-verb `"won't accept"` score breakdowns, cost/time lines, second-press confirm for costed verbs, `"seasons away"` in the elsewhere reason, and `[Travel there]` preselecting Focus Comparison depend on the full verb system (`npc-interaction-dialogue.md`).
3. **Tracked verification & build items (pass criteria locked in Accessibility & ACs):**
   - Verify `Q` / `F2` opening tooltips on tiles, slot cards, and trait chips in the manual accessibility test.
   - Verify dark-wood contrast (`>= 4.5:1` bone-on-wood text; `>= 3:1` focus rings) and colourblind red-green swap palette on Linh căn element gauges in screenshot QA.
   - Fix `Illustrated.trait_chip` so missing trait icon files render `PlaceholderArt` instead of an empty chip.
4. **Renown:** Shown as `"not tracked yet"` in Fate until renown sources land (`hud.md`).
