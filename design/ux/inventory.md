# UX Spec: Inventory

> **Status**: **Approved 2026-11-30** (independent Round 2 /ux-review: 0 blockers; synced to M0/M1/M2 decisions)
> **Author**: Claude + ux-designer
> **Last Updated**: 2026-11-30
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial (`design/ux/hud.md` Platform Adaptation)
> **Template**: UX Spec (lean: the headings of `design/ux/person.md`)
> **GDDs & ADRs read**: `design/gdd/item-database.md` (kinds, rarity ladder rule 7, equipping rule 11, life-ending removal rule 12, named items rule 20, item arts rule 21, worn set bonuses rule 22b, UI Requirements `:1104`), `cong-phap.md` (learning rule 4, root fit `:1025–1026`), `artifact-refining.md` (`refining-window.md:250–256`), `talismans.md` (`talisman-screen.md:357, 653`), `spirit-beasts.md` (`:632–635`), `market.md` (`market-window.md:425, 761–770`), `design/ux/hud.md`, `design/art/art-bible.md` §§4 & 7, `docs/architecture/ADR-0005`, `ADR-0006`, `ADR-0010`, `ADR-0013`.
> **Patterns used**: Side panel with history, Sticky header and pinned action bar, Window sizes (`0.50` share, `380 px` side pane), Wood ground and parchment inset, Section jumps, Searchable list, Rarity-framed item tile *(flagged for `interaction-patterns.md:648` tile-dimension sync to `116×132` / `64 px` icon)*, Item tooltip, Inline chooser, Confirm in place, Reply strip, Look-only lock (partitioned), Link styles (`"paper"` vs. `"wood"`), **Text Status Pill** *(flagged for `interaction-patterns.md`, matching `market-window.md:794`)*.

---

## Purpose & Player Need

"What do I carry, how much cargo room do I have, what is it worth to my build, and what can I do with it right now?"
One unified bag of everything the player owns (plus read-only `Consigned` auction lots at `0 wt`), grouped in a fixed
kind order, searchable with diacritic folding, with comparison-first item tooltips and the player's inventory verbs:
equip/unequip, attune Natal / jump to Artifact Refining, discard bound artifacts, read manuals/formations, learn
blueprints and talisman patterns, eat pills, use treasures, hatch beast eggs and insect broods, and open the Talisman
Workshop. Trading belongs to `MarketWindow` / `BarterWindow` (`design/ux/market-window.md`); crafting belongs to the
crafting windows (`RefiningWindow`, `TalismanScreen`, Alchemy).

## Player Context on Arrival

Opened from the Z1 `Linh thạch` box (`hud.md` element 2), the Z2 Inventory button, hotkey `I`, the `CharacterWindow`
action bar, `MarketWindow`'s `M2` Cargo link (`Cargo: X / Y wt ›`) or `Cargo full` `[Inventory ›]` refusal link,
`TalismanScreen`'s `[Open Inventory ›]` link, or `BeastsWindow`'s `[Inventory ›]` link. Usually opened between seasons,
after loot or a trade, when freeing cargo weight, or while tuning a build.

## Navigation Position

A Z6 window hosted by `WindowHost` (history stack, focus return; `width` share `0.50`, pinned side pane `use_side(380)`).
Items do not have standalone windows: inspection and verbs live in `I6` Selected and the lockable `Item tooltip`.

## Entry & Exit Points

| Entry source | Trigger | Opens at |
|---|---|---|
| Z1 `Linh thạch` box, Z2 Inventory button, hotkey `I` | Click / key | Top of bag, search empty, saved kind-chip filter restored |
| `CharacterWindow` action bar | `"Inventory ›"` | Top of bag (`WindowHost` history push) |
| `MarketWindow` (`market-window.md:109, 424`) | `M2` `Cargo: X / Y wt ›` link or inline `Cargo full` `[Inventory ›]` refusal link | Top of bag (`WindowHost` history push so `Alt+←` returns to Market; `I2` Cargo readout immediately visible to inspect weight & equip storage rings) |
| `TalismanScreen` (`talisman-screen.md:373`) | `"[Open Inventory ›]"` (e.g., Tab 2 empty state) | Top of bag (`WindowHost` history push) |
| `BeastsWindow` (`beasts-window.md`) | `"[Inventory ›]"` | Top of bag (`WindowHost` history push) |

**Exits:** `×` / final `Esc` / gamepad `B` (peeling armed confirm → chooser → deselect → window), `WindowHost` history
(`Alt+←`/`→`, `<` / `>`), action bar (`Character ›`), outbound deep-links to **`RefiningWindow`** (Tab 3 `"Upgrade / Temper…"`
or Tab 4 `"Attune Natal… (1 season)"` pre-selecting the artifact) and **`TalismanScreen`** (Tab 1 `"Open Workshop"` or
Tab 2 from a `talisman_pattern`), and **confirming `Hatch`** (which executes the 1-season turn and **closes
`InventoryWindow`** to yield cleanly to `hud.md:740`'s Z7 post-turn queue).

## Layout Specification

### ASCII Wireframe

Standardized on the **`116 × 132 px` item tile grid (`64 px` painted icon)** + pinned **`I6` Selected / Equipped side
pane** (`GameWindow.use_side(380)` at width `>= 1500 px`; compact `< 1500 px` / `1280 × 720` folds `Selected` above the
bag and `Equipped` below, with **zero horizontal scroll** via `SCROLL_MODE_SHOW_NEVER`):

```
+----------------------------------------------------------------------+
| < >  Inventory                                                   [x] |  I1 frame
| Linh thạch 1,240 (Plain/Graded) · Cargo 142/400 wt · Gear 2/5 + 1/2  |  I2 sticky header
| [search…                                      ] Ctrl+F  (n of m)     |
| (All)(Pháp bảo)(Công pháp)(Trận đồ)(Đồ phổ)(Đan dược)(Bảo vật)       |
| (Phù lục)(Trứng Linh Thú)(Trùng Noãn)(Linh thảo)(Tài liệu)           |
|------------------------------------------+---------------------------|
| wood ground (I3 body, vertical scroll)   | I6 side pane (380 px,     |
| +--------------------------------------+ | pinned, scrolls on own)   |
| | PHÁP BẢO (5)                         | | +-----------------------+ |
| | [tile][tile][tile][tile]             | | | SELECTED              | |
| | [tile]                               | | | [96px] Name (paper)   | |
| +--------------------------------------+ | | kind · rarity · wt    | |
| | CÔNG PHÁP (1)    [tile]              | | | root fit / role pill  | |
| +--------------------------------------+ | | ● ● ○ 2/3 (Phù Bảo)   | |
| | TRẬN ĐỒ (1)      [tile]              | | | facts, text, ▲/▼      | |
| +--------------------------------------+ | | [Unequip][Upgrade…]   | |
| | ĐỒ PHỔ (1)       [tile]              | | | [Attune Natal… (1s)]  | |
| +--------------------------------------+ | | [Discard (bound)]     | |
| | PHÙ LỤC (4)        [Open Workshop]   | | | (inline chooser /     | |
| | [tile][tile 2/3][tile 🔒][tile]      | | |  Confirm in place)    | |
| +--------------------------------------+ | +-----------------------+ |
| | TRỨNG LINH THÚ (1) [tile]            | | | EQUIPPED & SETS       | |
| +--------------------------------------+ | | Weapon [■]            | |
| | TRÙNG NOÃN (1)     [tile]            | | | Ring   [■][ ]         | |
| +--------------------------------------+ | | Extra  [■][ ]         | |
|                                    ▾   | | | Set: Cửu Dương (2/3)  | |
|------------------------------------------+---------------------------|
| reply strip (3 lines, polite live region, dismiss)                   |  I4
| Character ›                                                          |  I5 action bar
+----------------------------------------------------------------------+
tile = 116×132 px: 64 px painted icon on #1B120C dark ground, 2-line name (…),
       rarity frame via LinkStyle("item", r, "wood"), gold edge when equipped,
       top-left 11 px Active/Paused Bản Mệnh badge (<= 30% area),
       bottom-right 16 px ×N / ⚠ / 2/3 numeral (never ● ● ○ pips on tile).
```

### Layout Zones

| Zone | Holds | Scrolls |
|---|---|---|
| `I1` Frame | Back (`<`), forward (`>`), title (`Inventory`), close (`×`) | No |
| `I2` Sticky header | `Linh thạch` (`Plain / Graded`), **Cargo weight (`Cargo: X / Y wt`)**, Gear slots (`base` & `extra` + `⚠ unslotted`), search field (`Ctrl+F`) + match count, kind filter chips | No |
| `I3` Body | Rosewood ground holding one parchment inset per kind in the canonical **11-entry `inventory.kind_order`**: (1) `Pháp bảo`, (2) `Công pháp`, (3) `Trận đồ`, (4) `Đồ phổ`, (5) `Đan dược`, (6) `Bảo vật`, (7) `Phù lục` (includes `talisman_pattern` + header `[Open Workshop]` button), (8) `Trứng Linh Thú`, (9) `Trùng Noãn`, (10) `Linh thảo`, (11) `Tài liệu`. Each inset renders a `116 × 132 px` item tile grid sorted equipped first, then rarity high to low, then name; `▾` fade shows while more lies below; horizontal scroll disabled (`SCROLL_MODE_SHOW_NEVER`) | Vertical only |
| `I6` Side pane | Pinned beside `I3` via `GameWindow.use_side(380)` (`>= 1500 px`). **Selected** (`96 px` icon, rarity-coloured name via `LinkStyle("item", r, "paper")`, kind · rarity · weight · `Plain / Graded` value, root-fit / `Text Status Pill` role/lock badges, *Phù Bảo* `● ● ○` + `2/3`, facts, text, comparison, **verbs, inline slot/element chooser, and `Confirm in place`**) above **Equipped & Sets** (recessed `48 px` gear sockets + **worn Set Bonuses** per `item-database.md:1104` rule 22b). Compact (`< 1500 px` / `1280 × 720`): folds `Selected` above `I3` and `Equipped & Sets` below, zero horizontal scroll | On its own (vertical) |
| `I4` Reply strip | Outcome of the last action or failed-job recovery message (`3` lines max, dismiss `×`) | No |
| `I5` Action bar | `Character ›` (`TextButton` link tier) | No |

Focus: activating a tile opens it in `I6` Selected and moves focus to its first usable verb; pressing `Esc` peels
confirm → chooser → deselect (returning focus directly to that tile) → close window.

### Component Inventory

| Zone | Component | Type | Shows | Interactive |
|---|---|---|---|---|
| `I2` | `Linh thạch` | Number | Held spirit stones formatted via **`Plain / Graded`** (`player_settings.value("spirit_stone_format")`, lossless `100×` tiers; `0` renders `"0 Hạ"` / `"0 Lower"`, never `""`) | Hover / `Q` / `F2`: exact integer + 4-tier breakdown |
| `I2` | **Cargo weight** | Underlined readout | `"Cargo: X / Y wt"` (excludes `Consigned` `0 wt` lots) | Hover / `Q` / `F2`: structured **Carry Breakdown** (`Breakdown.to_dict().steps` via `loc.fmt`) listing base carry + storage rings + realm bonus |
| `I2` | Gear slots | Text | `"Gear 3 of 5 base, 1 of 2 extra"` (plus `"⚠ 1 unslotted"` when over extra count) | Hover / `Q` / `F2`: slot rule (`item-database.md` rule 11: 1 weapon, 1 armour, 2 rings, 1 necklace; extra slots by realm + `artifact_slots`; **exact thần thức needed for the next extra slot** per `item-database.md:1104`; unslotted pieces stay equipped but add nothing) |
| `I2` | Search | `LineEdit` | Matches names and kind words via pure Foundation **`TextNorm.fold()`** (`ADR-0010`, never `WorldDB.fold`); matching tiles outlined, others dimmed (`>= 4.5:1` text contrast) | `Ctrl+F` focuses; IME-safe (`InputGuards.is_text_input_active()`) |
| `I2` | Kind chips | Toggle buttons (`HFlowContainer`) | `All`, then one chip per present kind in the 11-entry `kind_order`; off chips dimmed/unpressed | Toggle filter (persists across opens); fixed order is the sort |
| `I3` | Section heading | Gilt caps + count (+ action) | Localized kind name + count; **Talismans (*Phù Lục*)** heading includes **`[Open Workshop]`** button (`TalismanScreen` Tab 1) | Focus stop (`Section jumps`); button opens `TalismanScreen` |
| `I3` | Item tile | `Button`, **`116 × 132 px`** | Fixed **`64 px` painted icon** (`PlaceholderArt` stripes when missing) on `#1B120C` dark ground inside a **`LinkStyle.style_of("item", r, "wood")`** rarity frame (`>= 3.0:1`), thicker gold edge when equipped, light gold when selected; 2-line name (`…`). **Corner overlays:** bottom-right **`16 px`** bone-with-outline `×N` / `⚠` unslotted, or **`2/3` numeral only** on *Phù Bảo* tiles (NO `● ● ○` pips on tiles); top-left **`Active` / `Paused` *Bản Mệnh* badge** on Natal Treasures (`#0B0D10` 85% plate, `1 px` `#1E2227` border, `#F4F1E8` text, `>= 11 px` per Art Bible §7.6, `<= 30%` tile area — never colliding with bottom-right glyphs); `🔒 Reserved (Sealing)` / `Consigned` (`0 wt`) pills. Accessible name carries name, kind, **rarity word** (*Phàm, Hạ, Trung, Thượng, Cực, Thánh*), key fact, and status marks | Hover / `Q` / `F2`: `Item tooltip`; Click / `Enter`: select in `I6` & focus first usable verb; `Ctrl+C`: copy item text |
| `I3` | Empty kind | Text | `"none"` when a filtered kind has 0 items | No |
| `I6` | **Selected** | Parchment panel | `96 px` icon, name in **`LinkStyle.style_of("item", r, "paper")`** (`>= 4.5:1`), kind · rarity word · weight (`0 wt` if `Consigned`) · `Plain / Graded` value, **manual root-fit readout** (`cong-phap.md:1025–1026`), *Phù Bảo* **`● ● ○` + `2/3`** charge pips, `16 px` **`Text Status Pill`** badges (exact talisman role, `Bound`, `🔒 Reserved (Sealing)`, `Consigned to auction at <place>`), facts, full text, comparison deltas (`▲ / ▼`), **item verbs**, inline choosers, and `Confirm in place` | Focuses first usable verb; `Esc` peels confirm → chooser → deselect (returns focus to tile) |
| `I6` | **Item verbs** | Buttons | Verbs granted by this item's kind/state (table below); disabled with exact reason + `16 px` `🔒` under applicable lock | Click / `Enter` |
| `I6` | **Slot chooser** | Inline chooser | For `Equip…`: fitting slots (`weapon`, `armour`, `ring ×2`, `necklace`, `extra`), each showing `"free"` or displaced piece; free slot equips immediately; occupied slot arms `Confirm in place` (`"Replace <piece>?"`, appending Natal-break or rule 12 life-ending warning if triggered) | Click / `Enter`; `Esc` closes chooser |
| `I6` | **Element chooser** | Inline chooser | For treasures requiring an element (`needs_element`, e.g., *Linh Căn Quả*): session options + preview lines | Click / `Enter`; `Esc` closes chooser |
| `I6` | **Equipped & Sets** | Panel of sockets + set list | Each gear slot (`GameQuery.inventory().slots`) as `48 px` rarity-framed sockets (empty recessed socket: `"Empty: equip a piece that fits it."`), followed by **Worn Set Bonuses** (`item-database.md:1104` rule 22b: for every set with `>= 1` piece worn, prints set name, `worn / size`, active bonus, and next-piece bonus) | Click / `Enter` a socketed piece: select in `I6` Selected |
| Tooltip | Item tooltip | `TooltipLayer` (`ADR-0005`) | Header with name in `LinkStyle("item", r, "paper")` + rarity word; **comparison first** for unequipped artifacts (`▲ / ▼` deltas vs. equipped piece in fitting slot); kind, weight, `Plain / Graded` value, **manual root fit** (`cong-phap.md:1025–1026`), structured `Breakdown.to_dict().steps` (`ADR-0013`) where applicable, full item text (affixes included). **Deviations:** no `Alt` roll-range view (not in item records yet); zero built-in `Control.tooltip_text` | Lockable (`Nested lockable tooltip`); `Ctrl+C` on focused tile copies text |
| `I5` | Character | `TextButton` | Opens `CharacterWindow` (`open_requested("character")`) | Click / `Enter` |

The inventory belongs solely to the player (`GameQuery.inventory(s)` never opens for another person).

### Verbs & Badges by Kind (Canonical 11-Entry `kind_order`)

| # | Kind (`kind_order`) | Verbs & Rules | Lock & Confirmation Policy |
|---|---|---|---|
| 1 | **`Pháp bảo`** (`artifact`) | **`Equip…`** (slot chooser), **`Unequip`**, **`Attune Natal… (1 season)`** (replaces legacy `"Nurture"`; deep-links to `RefiningWindow` Tab 4 pre-selecting the equipped artifact), **`Upgrade / Temper…`** (quick-link to `RefiningWindow` Tab 3), and **`Discard / Relinquish` (`0 LT`)** strictly when `kind == "artifact" && bound == true` (NEVER on non-artifacts or quest-authored `bound: true` tokens; refused `"Required by active quest"` if referenced by an active quest stage) | • `Equip…` / `Unequip` / `Discard`: `0` seasons (locked on `pending_blocker` ONLY; enabled at `< 50%` focus).<br>• `Attune Natal… (1 season)`: `1` season (locked on BOTH `pending_blocker` AND `< 50%` focus).<br>• **Uniform Natal `Confirm in place`** (initial focus `[Cancel]`, zero timeout) on **BOTH `Unequip` AND `Equip… → Replace`** whenever targeting `c.natal_item_id`, printing exact `natal_seasons` (`X years, Y seasons`) and `+Z.Z%` bonus lost.<br>• **Rule 12 life-ending `Confirm in place`** (`item-database.md:1104`) whenever removing/replacing a `lifespan_years` artifact would drop lifespan below current age.<br>• **`Discard` `Confirm in place`** (initial focus `[Cancel]`): prints `"Permanently destroys bound artifact (0 LT)"`, plus Natal-reset warning if attuned and `unique_return_years = 50` notice if `unique: true`. |
| 2 | **`Công pháp`** (`manual`) | **`Read`** (`0` seasons, learn; greyed `"you already know it"` when known). Displays **root fit** in `I6` Selected & Item tooltip (`cong-phap.md:1025–1026`) | Locked on `pending_blocker` only |
| 3 | **`Trận đồ`** (`diagram_manual`) | **`Read`** (`0` seasons, teaches formation; fact gives grade & node count; greyed `"you already know it"` when known) | Locked on `pending_blocker` only |
| 4 | **`Đồ phổ`** (`artifact_blueprint`) | **`Learn Blueprint`** (`0` seasons; disabled `"Already known"` on duplicates while keeping duplicates tradable/giftable) | Locked on `pending_blocker` only (remains enabled at `< 50%` focus) |
| 5 | **`Đan dược`** (`pill`) | **`Eat`** (`Confirm in place`, initial focus `[Cancel]`: `"Eat 1 <name>? +toxicity"`) | Locked on `pending_blocker` only |
| 6 | **`Bảo vật`** (`treasure`) | **`Use`** (`Confirm in place`; opens Element chooser on `needs_element`) | Locked on `pending_blocker` only |
| 7 | **`Phù lục`** (`talisman` & `talisman_pattern`) | **Never** `"used automatically"`. Displays exact `16 px` `Text Status Pill` role badge: `Slotted in Combat`, `Unslotted — Slot in Combat Tab`, `Slotted in Combat (Safety Latch)`, `Fight Prep (Opt-In)`, `Breakthrough (Toggle in Preview)`, or `World Utility (Opt-In)`. **`Open Workshop`** button in section header & `I6` Selected (opens `TalismanScreen` Tab 1, or Tab 2 from a `talisman_pattern`). **`talisman_pattern`** exposes `0`-season **`Learn Pattern`** (`"Known"` greyed badge if learned). Reserved sealing items display **`🔒 Reserved (Sealing)`** (refusing use/discard/sell) | `Learn Pattern` locked on `pending_blocker` only; `Open Workshop` stays navigable |
| 8 | **`Trứng Linh Thú`** (`beast_egg`) | **`Hatch`** (`1` season) in `I6` Selected | Locked on BOTH `pending_blocker` AND `< 50%` focus, plus Beast Slots full / `realm_index > owner.realm_index` gates. **`Confirm in place`** (initial focus `[Cancel]`) prints **`"Spends 1 season"`**, dynamic `loyalty = 85`, and Cap `#17` auto-bench notice if another companion is active. Confirming executes the 1-season turn and **closes `InventoryWindow`** to yield cleanly to `hud.md:740`'s Z7 post-turn queue |
| 9 | **`Trùng Noãn`** (`insect_brood`) | **`Hatch`** (`1` season) in `I6` Selected | Locked on BOTH `pending_blocker` AND `< 50%` focus, plus Colony Slots full / `tier > owner.realm_index` / duplicate `species_id` gates. **`Confirm in place`** (initial focus `[Cancel]`) prints **`"Spends 1 season"`**, dynamic `count = <brood.start_count>, mode = breed`, and Cap `#17` auto-bench notice if active. Confirming executes the 1-season turn and **closes `InventoryWindow`** to yield to Z7 |
| 10–11 | **`Linh thảo`**, **`Tài liệu`** | Read-only here; note names the crafting/companion windows that consume them (Alchemy, Refining, Talismans, Beasts) | `🔒 Reserved (Sealing)` badge shown if reserved by an active sealing job |
| *(Any)* | **`Consigned`** *(projected auction lot)* | Read-only projection in its kind inset carrying **`0 wt`** carried weight (never double-counted in Cargo); `Consigned` pill; all mutating verbs disabled with `"Consigned to auction at <place>"` | Read-only until auction settles or consignment is cancelled in `MarketWindow` |

### Information Hierarchy

1. **Money, Cargo weight, and Gear slot headroom** (`I2` sticky header).
2. **Equipped gear, Natal *Bản Mệnh* state, and Worn Set Bonuses** (equipped tiles first + `I6` Equipped & Sets).
3. **Selected item facts, root fit / role badges, comparison deltas, and verbs** (`I6` Selected & Item tooltip).
4. **Consumables, manuals, blueprints, patterns, eggs/broods, and crafting materials**.

---

## States & Variants

| State | Trigger | What changes |
|---|---|---|
| Normal | Default open | `116 × 132 px` tile grids in `I3` + pinned `I6` (`>= 1500 px`) or stacked compact (`< 1500 px`) |
| **Loading / Busy (`BackgroundCall`)** | Any `GameSession` action/job running off-thread (`ADR-0006`) | Zero reads from `GameSession`; all mutating verbs disabled; `"Resolving…"` appears after `300 ms` `resolve_notice_delay`; host-owned `TooltipLayer.busy: Callable` returns `true` (`ADR-0005` — window never assigns a `bool` to `TooltipLayer.busy`); live locale switches refused (`loc.t("err.busy.season_resolving")`) |
| **Failed Job / Unexpected Error** | `BackgroundCall.finish()` returns non-`Dictionary` or `{ok: false}` | Plain-language recovery message written to `I4` Reply strip (`"Could not complete action: <reason>. Nothing was spent."`); zero mutation; view remains usable |
| Search active | Non-empty `I2` query (`TextNorm.fold()`) | Matches outlined, non-matches dimmed (`>= 4.5:1` text contrast); `"n of m match"` announced politely |
| **Search `0` Matches** | Query matches `0` items | `I3` displays `"No matches for '<query>'."` + focusable **`[Clear search]`** button; `"0 matches"` announced politely |
| Item selected | Click / `Enter` on tile or Equipped socket | Tile edged in light gold; `I6` Selected populates and focuses first usable verb (only one selected at a time) |
| Chooser / Confirm armed | `Equip…`, `Use` (`needs_element`), `Eat`, `Discard`, `Hatch`, Natal `Unequip`/`Replace`, or rule 12 life-ending removal | Opens inline in `I6` Selected under verbs; initial focus on **`[Cancel]`**, zero timeout; `Esc` peels confirm then chooser |
| Unslotted piece | Equipped extra piece past `extra_limit` | Bottom-right `16 px` `⚠` on tile; accessible name & tooltip read `"unslotted (adds nothing)"`; `I2` & `I6` Equipped show count |
| **Partitioned Lock — `pending_blocker`** | `GameSession.pending_blocker().kind != "none"` (`life_over → perk_pick → event → mercy`) | **ALL** mutating verbs (`0`-season and `1`-season) disabled with `16 px` `🔒` badge and `"locked while <blocker> waits"`; browsing, search, chips, and tooltips stay live |
| **Partitioned Lock — `< 50%` Focus** | `focus_yield_share < 0.50` (with `pending_blocker == "none"`) | Disables **ONLY** `1`-season actions (`Attune Natal… (1 season)`, `Hatch`) with `"Requires >= 50% season remaining"`; **`0`-season verbs** (`Equip`, `Unequip`, `Read`, `Learn Blueprint`, `Learn Pattern`, `Discard / Relinquish`, `Eat`, `Use`) remain enabled |
| Reserved / Consigned | Item reserved by active `seal_phu_bao` or consigned to auction | Shows `🔒 Reserved (Sealing)` or `Consigned` (`0 wt`) badge; mutating verbs disabled with exact reason |
| Action refused | Session returns `{ok: false, reason}` | Reason prints in `I4` Reply strip (assertive live announcement); view re-reads cleanly |
| Empty inventory | Player owns `0` items (and `0` consigned lots) | `"You carry nothing yet."` plus `I2` `Linh thạch` / Cargo / Gear header |
| Missing icon | Texture absent for an item | `64 px` icon slot inside the `116 × 132 px` tile renders `PlaceholderArt` (magenta-and-ink stripes) inside its `LinkStyle("item", r, "wood")` frame; tooltip notes `"PLACEHOLDER: No icon painted for this item yet."` |
| Compact (`< 1500 px` / `1280 × 720`) | Layout width `< 1500 px` | `I6` side pane folds: `Selected` above `I3` bag and `Equipped & Sets` below; zero horizontal scroll (`SCROLL_MODE_SHOW_NEVER`) |

---

## Interaction Map

Every shortcut is rebindable (`hud.md` Platform Adaptation). Single-letter hotkeys are suppressed while the `I2` search
`LineEdit` has focus or Vietnamese IME composition is active (`InputGuards.is_text_input_active()` guarded by
`DisplayServer.has_feature(DisplayServer.FEATURE_IME)`).

| Input | Platform | Action |
|---|---|---|
| `I` | Keyboard | Open / close `InventoryWindow` |
| `Ctrl+F` | Keyboard | Focus `I2` search field |
| `Left` / `Right` / `Up` / `Down` | Keyboard & Gamepad `D-Pad` | Navigate 2D `116 × 132` tile grid in `I3`, kind chips in `I2`, and verbs/sockets in `I6` |
| Click / `Enter` / Gamepad `A` on tile or Equipped socket | All | Select item in `I6` Selected and move focus to its first usable verb |
| `Q` / `F2` (`tooltip_open`) / Gamepad `Y` / Hover | All | Open lockable `Item tooltip` (or `I2` Cargo / Gear / `Linh thạch` Breakdown tooltip) via `TooltipLayer` (`ADR-0005`) |
| `Ctrl+C` | Keyboard | Copy focused/selected item text to clipboard |
| `Home` / `End` (Keyboard), `LT` / `RT` (Gamepad) | Keyboard / Gamepad | Jump to first/last or previous/next kind section heading (`Section jumps`) |
| `Esc` (Keyboard via `EscRouter.pick()`) / Gamepad `B` | Keyboard / Gamepad | Strict peel order: `1. top locked tooltip → 2. armed Confirm in place → 3. open Slot/Element chooser → 4. deselect item (returning focus to its tile) → 5. close InventoryWindow` |

**Focus order:** `I1` Frame (`<`, `>`, `×`) → `I2` `Linh thạch` / Cargo / Gear stops, Search, Kind chips → `I3` Section
headings & 2D tile grids top to bottom → **`I6` Selected (verbs, choosers, confirms) & Equipped sockets** → `I5` Action
bar (`Character ›`). On open, focus starts on the Search field. Closing a chooser or confirm returns focus to the
item's verb or tile; deselecting returns focus directly to the tile. A controller disconnecting shows a non-blocking
toast (`toast_seconds`, `3,000 ms`) confirming keyboard and mouse remain active.

---

## Data Requirements

One read, **`GameQuery.inventory(s)`** (pure-peek deep copy via `ADR-0006`; zero `GameSession` reads during
`BackgroundCall`; read on open, after each completed job, and on End turn — never on hover). All Breakdown tooltips
(Carry Breakdown, item stat/modifier Breakdowns) render strictly from structured **`Breakdown.to_dict().steps`** via
dependency-injected `loc.fmt` / `loc.t()` (`ADR-0013` / `ADR-0005` — never `Breakdown._fmt()` or `Breakdown.lines()`).

**Schema summary:** `{stones, spirit_stone_format, cargo: {used, max, breakdown}, gear: {base_used, base_total,
extra_used, extra_limit, unslotted, next_extra_than_thuc}, slots: [{slot, size, pieces}], sets: [{id, name, worn, size,
active_bonus, next_bonus}], blocker: {kind, reason}, focus_yield_share, items: [{id, kind, name, rarity, text, fact,
icon, qty, weight, value, equipped, slot, unslotted, known, root_fit, bound, reserved, consigned, consigned_place,
unique, active_quest_required, natal_state, natal_seasons, natal_bonus_pct, charges, max_charges, talisman_role,
lifespan_removal_lethal, fits, displaces, compare, verbs}]}`.

| Data | Owning system | Update trigger | When missing (null handling) |
|---|---|---|---|
| Items, rarity, weight, bound, unique, `describe` text | Item Database (`ItemRarity`, `ItemFactory.describe`) | Open, post-job, End turn | Empty `items` shows `"You carry nothing yet."`; missing `icon` renders `PlaceholderArt`; missing `fact` shows `"—"` |
| Gear slots, `next_extra_than_thuc`, `sets`, `lifespan_removal_lethal` | Item Database rules 11, 12, 22b (`EquipSlots.assign`) | Open, post-job, End turn | Empty `sets` hides Set Bonuses sub-block; missing `next_extra_than_thuc` omits next-slot line |
| Cargo weight & structured Carry `Breakdown` | Item Database / Carry capacity (`Breakdown.to_dict().steps`) | Open, post-job, End turn | Defaults `0 / max wt`; missing Breakdown shows `"—"` |
| Known techniques & manual `root_fit` | Công Pháp (`cong-phap.md:1025–1026`) | Open, post-job, End turn | Unknown `root_fit` omits badge rather than guessing |
| Known blueprints, Natal state (`natal_state`/`natal_seasons`/`natal_bonus_pct`) | Artifact Refining (`#16`, `refining-window.md:250–256`) | Open, post-job, End turn | `natal_state == ""` hides top-left *Bản Mệnh* badge; missing `natal_seasons` defaults `0` |
| Talisman role, *Phù Bảo* `charges`/`max_charges`, `reserved` sealing flag, known patterns | Talismans (`#18`, `talisman-screen.md:357`) | Open, post-job, End turn | Missing `talisman_role` falls back to `"Unslotted — Slot in Combat Tab"` (never `"used automatically"`) |
| `Consigned` auction lots (`0 wt`) & `Plain / Graded` setting | Market (`#20`) & `MapScreen`'s `player_settings` instance | Open, post-job, setting change, End turn | `0` consigned lots shows no Consigned tiles; missing setting defaults `"plain"` |
| `beast_egg` / `insect_brood` hatch eligibility & `brood.start_count` | Spirit Beasts (`#19`, `spirit-beasts.md:632–635`) | Open, post-job, End turn | Ineligible egg/brood disables `[Hatch]` with exact gate reason |
| Blocker (`pending_blocker()`) & `focus_yield_share` | `GameSession` / `TurnController` (`ADR-0006`) | Open, post-job, End turn | Missing defaults fail-closed (`Look-only lock` active) |

## Events Fired

- **Session actions** (dispatched via `MapScreen` `BackgroundCall` off-thread, `ADR-0006`):
  `action_requested("equip" | "unequip" | "use_item" | "learn" | "learn_blueprint" | "learn_talisman_pattern" | "discard_bound_artifact" | "hatch_beast" | "hatch_insect", args)` *(legacy `"nurture"` removed)*.
- **Navigation signals:** `open_requested("character")`, `open_requested("refining", item_id, "upgrade" | "natal")`, `open_requested("talismans", item_id, "draw" | "patterns")`.
- **Null-event UI actions (fire nothing to session by design):** search typing, kind-chip filtering, tile selection, socket selection, tooltip open/lock, `Ctrl+C` copy, and `[Clear search]`.

## Transitions & Animations

Window open/close follows `WindowHost`'s standard `motion_fast` (`150 ms`). Selecting a tile, opening an inline chooser,
arming `Confirm in place`, and updating `I4` Reply strip happen **at once (`0 ms`)**. Under **Reduced Motion**
(`DisplayServer.accessibility_should_reduce_animation() == 1` or player setting), host open/close and reply-strip
transitions are **`0 ms` instant**.

---

## Input Method Completeness Checklist

Touch is not targeted (PC). Every checked item is defined in the Interaction Map above.

**Keyboard**
- [x] Full focus order documented (`I1 → I2 → I3 2D grid → I6 Selected & Equipped → I5`)
- [x] 2D arrow navigation across tiles and chips; `Home`/`End` section jumps; `Ctrl+F` IME-safe search
- [x] Every mouse action has a key: `Enter` select/activate, `Q`/`F2` tooltip (`ADR-0005`), `Ctrl+C` copy
- [x] Visible `>= 3:1` focus ring at all times; deterministic focus return to tile after chooser/confirm/deselect
- [x] Strict 5-step `Esc` peel order (`tooltip → confirm → chooser → deselect → close`)

**Mouse**
- [x] Everything clickable (tiles, sockets, chips, verbs, choosers, confirms, links) with hover highlights
- [x] All interactive hit targets `>= 32 × 32 px`
- [x] Hover & lockable tooltips via `TooltipLayer` (zero hover-only information)

**Gamepad (Partial)**
- [x] `D-Pad` navigates 2D tile grid, chips, and `I6` controls; `LT`/`RT` jump kind sections
- [x] `A` selects/activates, `B` follows the 5-step `Esc` peel order, `Y` opens `TooltipLayer` tooltip
- [x] No analog precision required; controller disconnect displays non-blocking toast (`toast_seconds`)

---

## Accessibility

Tier: **Standard**, plus reduced motion and screen-reader support (`design/accessibility-requirements.md`).

- **Typography & Narrow `11 px` Exemption:** `>= 16 px` body/panel text, `>= 14 px` tooltip detail, **`16 px`** for `×N` / `⚠` tile corner marks, `Text Status Pill` badges, and `🔒` lock badges (`GameWindow.lock_badge()`). **Art Bible §7.6 narrow exemption:** the top-left **`Active` / `Paused` *Bản Mệnh* badge** on Natal Treasure tiles may use **`>= 11 px`** Literata tabular text on `#0B0D10` 85% plate (`1 px` `#1E2227` border, `#F4F1E8` text, `<= 30%` tile area).
- **Mandatory `LinkStyle` `"paper"` vs. `"wood"` Contrast Split (`art-bible.md` §4):**
  - Rarity-coloured item names on `#E3D4AE`–`#D8C7A0` parchment (`I6` Selected, `Item tooltip`) **MUST** use **`LinkStyle.style_of("item", r, "paper")`** (`>= 4.5:1` WCAG AA).
  - Rarity-coloured tile frames on `#1B120C` dark tile ground (`I3` tiles, `I6` Equipped sockets) **MUST** use **`LinkStyle.style_of("item", r, "wood")`** (`>= 3.0:1` WCAG SC 1.4.11). **Never** use dark `"paper"` rarity hexes on `#1B120C` (which measure `1.17:1–2.02:1`).
  - Dimmed non-matching search tiles retain `>= 4.5:1` text contrast; focus rings retain `>= 3:1` contrast; hit targets are `>= 32 × 32 px`.
- **Never colour alone:** rarity is always carried by both colour and rarity word (*Phàm, Hạ, Trung, Thượng, Cực, Thánh*); equipped, unslotted (`⚠`), known, root fit, bound, reserved (`🔒`), consigned, Natal `Active`/`Paused`, and talisman role badges are explicit words; comparisons pair `▲` / `▼` with signed numbers (`"attack up 6"`). Icon tiles are decorative inside the button (the tile button's accessible name carries the complete description).
- **Godot 4.7.1 AccessKit & Live Regions (`ADR-0005`, `ADR-0010`):**
  - Tiles read `"Thanh Phong Kiếm, pháp bảo, Trung, attack 42, equipped as weapon"` (or `"..., unslotted, adds nothing"`, `"..., Bản Mệnh active"`, `"..., consigned at Thanh Vân"`).
  - Live regions set `Control.accessibility_live` strictly via **`AccessibilityServer.AccessibilityLiveMode`** (`AccessibilityServer.LIVE_POLITE` on search match count & `I4` Reply strip successes; `AccessibilityServer.LIVE_ASSERTIVE` on action refusals & failed-job errors — **never** removed `DisplayServer.AccessibilityLiveMode`).
  - OS queries compare strictly against `== 1` (`DisplayServer.accessibility_should_reduce_animation() == 1`, etc.).

---

## Localization Considerations

- **100% Dependency-Injected `Loc` / `LocaleFormat` & `TextNorm.fold()` (`ADR-0010`):** Every string, kind label, verb, refusal, and Breakdown step resolves via dependency-injected **`loc.t()`**, **`loc.tn()`**, **`loc.resolve_data()`**, and **`loc.fmt.*`** (`LocaleFormat`; zero bare `tr()`, zero static `Loc.t()`). Search diacritic folding routes strictly through pure Foundation **`TextNorm.fold()`** (so `"thanh phong"` finds `"Thanh Phong"` — **`WorldDB.fold` is banned in `src/ui/`** per `ADR-0006`/`ADR-0010` `ui_frontend_rule_test.gd`).
- **IME Safety & Diacritic Line-Height (`ADR-0010`):** Search uses `InputGuards.is_text_input_active()` guarded by `DisplayServer.has_feature(DisplayServer.FEATURE_IME)` so Vietnamese Telex/VNI typing never fires single-letter hotkeys. All Vietnamese uppercase headers and badges satisfy **`1.35 <= effective_line_height / px <= 1.55`**.
- **`+40%` Expansion Budget (`en_PSEUDO` & `vi`):**

| Element | Layout Rule | Max length at `1280 × 720` (`16 px` / `14 px`) | Priority |
|---|---|---|---|
| `I3` Tile name (`116 × 132 px`) | 2 lines max with ellipsis; full name in `I6` & tooltip | 2 lines × 14 chars | **HIGH** |
| `I3` Section headings | Wraps cleanly if needed; `[Open Workshop]` aligns right on wrap | `<= 28` chars | **HIGH** |
| `I2` Kind filter chips | Flow-wraps cleanly in `HFlowContainer` (`0` horizontal scroll) | `<= 22` chars per chip | **HIGH** |
| `I6` Selected title & verbs | Title wraps to 2 lines; verb buttons wrap in `HFlowContainer` (`>= 32 px` height) | Title `<= 40` chars; verb `<= 28` chars | **HIGH** |
| `Text Status Pill` badges (`16 px`) | Flow-wraps under `I6` title; never truncates role or lock text | `<= 36` chars | **HIGH** |
| `Confirm in place` prompt | Dynamically expanding multi-line container (Natal + rule 12 + discard notices) | 4 lines × 48 chars | **HIGH** |
| `I4` Reply strip | Wraps up to 3 lines | 3 lines × 64 chars | Medium |

---

## Acceptance Criteria

- [ ] `[GdUnit]` `GameQuery.inventory(s)` returns a pure-peek deep copy (`to_dict()` and `session.rng` unchanged) listing every owned item (except planted herbs) plus read-only `Consigned` auction lots (`0 wt`), `cargo` (`used`, `max`, structured `Breakdown`), `gear` (`next_extra_than_thuc`), `sets`, `blocker`, `focus_yield_share`, and per-item M1 fields (`bound`, `reserved`, `consigned`, `natal_state`/`natal_seasons`/`natal_bonus_pct`, `charges`/`max_charges`, `talisman_role`, `root_fit`, `lifespan_removal_lethal`).
- [ ] `[GdUnit]` Sections appear in the canonical 11-entry `kind_order` (`Pháp bảo`, `Công pháp`, `Trận đồ`, `Đồ phổ`, `Đan dược`, `Bảo vật`, `Phù lục`, `Trứng Linh Thú`, `Trùng Noãn`, `Linh thảo`, `Tài liệu`); equipped items sort first within `Pháp bảo`.
- [ ] `[GdUnit]` Search folds diacritics via **`TextNorm.fold()`** (zero `WorldDB.fold` reference in `src/ui/`), outlines matches, dims non-matches (`>= 4.5:1`), and on `0` matches displays `"No matches for '<query>'."` + `[Clear search]`.
- [ ] `[GdUnit]` **M1 Refining Hooks (`refining-window.md:250–256`)**:
  - `Đồ phổ` (`artifact_blueprint`) exposes `0`-season `Learn Blueprint` (locked on `pending_blocker` only, enabled at `< 50%` focus; `"Already known"` on duplicates).
  - Legacy `"Nurture"` is gone; equipped artifacts expose `Attune Natal… (1 season)` (Tab 4 deep-link, locked on BOTH `pending_blocker` AND `< 50%` focus) and `Upgrade / Temper…` (Tab 3 deep-link).
  - Natal Treasure tiles render the top-left `Active`/`Paused` *Bản Mệnh* badge (`>= 11 px`, `#0B0D10` plate, `<= 30%` tile area, zero collision with bottom-right `×N`/`⚠`).
  - `0`-LT `Discard / Relinquish` appears strictly for `kind == "artifact" && bound == true` (never non-artifact/quest tokens; refused `"Required by active quest"` if quest-referenced; locked on `pending_blocker` only; `Confirm in place` with `[Cancel]` focused, `"Permanently destroys bound artifact (0 LT)"`, Natal & `unique_return_years = 50` warnings).
  - Both `Unequip` AND `Equip… → Replace` arm uniform `Confirm in place` (initial focus `[Cancel]`) whenever targeting `c.natal_item_id`, printing exact `natal_seasons` and `+Z.Z%` lost.
- [ ] `[GdUnit]` **M1 Talisman Hooks (`talisman-screen.md:357`)**: zero `"used automatically"` copy; exact role badges shown (`Text Status Pill`, `16 px`); `[Open Workshop]` opens `TalismanScreen` (Tab 1, or Tab 2 from `talisman_pattern`); `talisman_pattern` exposes `0`-season `Learn Pattern`; *Phù Bảo* shows `2/3` numeral only on `116 × 132` tile and `● ● ○` + `2/3` in `I6` Selected; reserved sealing items display `🔒 Reserved (Sealing)` and refuse use/discard/sell.
- [ ] `[GdUnit]` **M1 Market & Spirit Beasts Hooks**: `I2` formats `Linh thạch` via `Plain / Graded` (`player_settings.value("spirit_stone_format")`, `"0 Hạ"`/`"0 Lower"` for `0`) and displays `Cargo: X / Y wt` with structured Carry Breakdown; `Consigned` lots carry `0 wt` and disable mutating verbs; `Trứng Linh Thú` & `Trùng Noãn` expose `1`-season `[Hatch]` (locked on `pending_blocker` AND `< 50%` focus + slot/realm/duplicate gates; `Confirm in place` prints `"Spends 1 season"`, dynamic `loyalty = 85` / `brood.start_count`, and Cap `#17` notice; confirming closes `InventoryWindow` to yield cleanly to Z7).
- [ ] `[GdUnit]` **GDD UI Requirements (`item-database.md:1104`, `cong-phap.md:1025–1026`)**: `I6` Equipped lists worn Set Bonuses (set name, `worn / size`, active bonus, next-piece bonus); `I2` Gear tooltip displays thần thức needed for the next extra slot; removing/replacing a `lifespan_years` artifact that would drop lifespan below current age arms rule 12 life-ending `Confirm in place`; manuals display root fit in `I6` Selected and Item tooltip.
- [ ] `[GdUnit]` **States & `ADR-0006`/`0005`/`0013`**: `BackgroundCall` busy state performs zero `GameSession` reads, disables mutating verbs, shows `"Resolving…"` after `300 ms`, honors host-owned `TooltipLayer.busy: Callable` (never assigning a `bool`), and refuses locale switches; failed/non-`Dictionary` jobs write plain-language recovery text to `I4` Reply strip with zero mutation; `pending_blocker` locks ALL verbs (`16 px` `🔒`), while `< 50%` focus locks ONLY `1`-season verbs; all Breakdown tooltips render from `Breakdown.to_dict().steps` via `loc.fmt` (zero `Control.tooltip_text`, `Breakdown._fmt()`, or `Breakdown.lines()`).
- [ ] `[GdUnit]` Every `I3` item tile is **`116 × 132 px`** with a **`64 px` painted icon** (`PlaceholderArt` when missing, identical tile dimensions), `16 px` `×N` badge strictly when `qty > 1`, `16 px` `⚠` when unslotted; `Esc` follows the exact 5-step peel order returning focus to the tile; read + build for `200` items completes in `< 50 ms` headless.
- [ ] `[Screenshot]` `1920 × 1080` (`75%–150%` `UiScale`) keeps `I6` side pane (`380 px`) pinned while `I3` scrolls; `1280 × 720` (`75%–100%` `UiScale`) folds `Selected` above bag and `Equipped & Sets` below with zero horizontal scroll (`SCROLL_MODE_SHOW_NEVER`) and zero clipping (including a missing-icon `PlaceholderArt` tile).
- [ ] `[Screenshot]` **Contrast:** rarity frames on `#1B120C` use `LinkStyle.style_of("item", r, "wood")` (`>= 3:1` WCAG SC 1.4.11); rarity text on parchment (`I6` Selected, tooltips) uses `LinkStyle.style_of("item", r, "paper")` (`>= 4.5:1` WCAG AA); `16 px` `×N` / `⚠` / `🔒` / `Text Status Pill` and `11 px` *Bản Mệnh* badges stay legible over bright icons.
- [ ] `[Screenshot + GdUnit]` All strings resolve via dependency-injected `loc.t()`/`loc.tn()`/`loc.fmt` (zero bare `tr()`); `en_PSEUDO` (`+40%`) and `vi` produce zero clipped tiles/chips/verbs and satisfy `1.35 <= effective_line_height / px <= 1.55`; live regions use `AccessibilityServer.LIVE_POLITE` / `LIVE_ASSERTIVE` (never `DisplayServer.AccessibilityLiveMode`); keyboard-only, mouse-only, and Partial gamepad (`D-Pad`/`A`/`B`/`Y`/`LT`/`RT`) flows all pass.

---

## Open Questions

- Rarity words come from `item-database.md` Formulas A (closed Open Question 13); `ui_windows.json:rarity_words` remains the fallback table until item data carries them directly.
- ~~Selling and buying belong to the trade window (market), not designed yet.~~ **Closed 2026-11-30:** `design/ux/market-window.md` now owns trading, consignment, and `Plain / Graded` spirit stone formatting; cross-links are wired above.
1. *(Closed 2026-11-24)* Item icons exist for named items and by kind/template/element.
2. Item tooltip comparison line wording: `"<label> <mine> ▲ +d (vs <equipped piece's name>)"` (`_item_tip`), now localized through `loc.t()` / `loc.fmt`.
3. ~~Icon tile size at 75% and 150% UI scale (`56 px`).~~ **Closed 2026-11-30:** Standardized on `116 × 132 px` tiles (`64 px` icon) scaling via `UiScale` and verified by the `75%–150%` screenshot AC; `design/ux/interaction-patterns.md:648` is flagged to sync `Rarity-framed item tile` dimensions from `56 px` to `116 × 132` (`64 px` icon) and add `Text Status Pill`.
4. *(Closed 2026-11-24, updated 2026-11-30)* Missing item icon renders `PlaceholderArt` inside the `64 px` icon slot of the `116 × 132` tile with the `PLACEHOLDER` tooltip.
5. *(Closed 2026-11-24)* `×N` and `⚠` badges are `16 px` (only the top-left *Bản Mệnh* micro-badge uses the Art Bible §7.6 `11 px` exemption).
6. *(Closed 2026-11-24)* Pattern library tracks `Rarity-framed item tile` and `Icon tile` (tile-size sync flagged in #3).
