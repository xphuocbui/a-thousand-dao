# UX Spec: Đạo Đồ View

> **Status**: **Approved 2026-11-30** (independent Round 2 /ux-review: 0 blockers; synced to M0/M1/M2 decisions)
> **Look & Interaction**: PoE-style full-screen skill tree on a dark ground (`src/ui/dao_do/dao_do_screen.gd`,
> `dao_do_canvas.gd`, `dao_do_minimap.gd`): frozen v5 map palette and stat-family colours, framed painted icon on every
> node (icon polish waits for the release pass), dim unallocated and bright allocated marks with gold paths. There is
> **no side inspector panel**: the floating mouse-transparent **`Node card` (D3)** follows the pointer or keyboard
> selection (`Shift+arrows`, D-pad, Search `Enter`, `P`/`Enter`). **A click on a mark selects (white ring) and plans
> its shortest route in one action; clicking a planned mark removes it and everything planned after it from the plan.**
> **Author**: ux-designer
> **Last Updated**: 2026-11-30
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial (`design/ux/hud.md` Platform Adaptation), touch None
> **Accessibility Tier**: Standard (+ Reduced Motion + AccessKit for menus, panels, and HUD controls; `design/accessibility-requirements.md`)
> **Template**: UX Spec (lean: the headings of `design/ux/person.md`)
> **Related GDDs**: `design/gdd/dao-do.md` (rules 1–5, 16, 19–21; v5 frozen map `TR-dao-002`; UI Requirements), `design/gdd/dao.md` (M2 The Way side-tree tab & shared point pool), `design/gdd/localization.md` (#34), `design/gdd/save-load.md` (#5 v5 migration)
> **Related ADRs**: `ADR-0004` (Frozen v5 Đạo Đồ map), `ADR-0005` (`TooltipLayer` / `EscRouter`), `ADR-0006` (Frontend pure-peek / `BackgroundCall`), `ADR-0010` (`Loc` / `TextNorm` / IME / AccessKit), `ADR-0011` (`tree_baseline: "v5"` migration), `ADR-0012` (`DataRegistry` / `GameData`), `ADR-0013` (`StatSheet` / `bt_tree` curves)
> **Related UX Specs**: `design/ux/hud.md` (full screens; element 5 `D`; Z5 End turn unspent-points pip; M2 Way tab), `design/ux/interaction-patterns.md` (Tree view, Node card, Window sizes, Tab bar), `design/ux/character-sheet.md` (full sheet `bt_tree` & capability totals)
> **Patterns used**: Full screen (`hud.md`), Window sizes (full-width full screen), Tree view, Node card (`interaction-patterns.md:655-669`), Searchable list (search pulses), Nested lockable tooltip (`TooltipLayer`), Confirm in place, Reply strip, Look-only lock, Tab bar (reserved in `D1` for M2 Side-Tree / The Way).

---

## Purpose & Player Need

"Where can my points take me, and what do I get on the way?" The whole frozen v5 Đạo Đồ (**`8,051` nodes total /
`7,289` Dao marks**: `11` starts, `751` road nodes, `5,487` small marks, `1,759` notables, `43` keystones across `906`
clusters, `assets/data/dao_do_map.json`, `ADR-0004` / `TR-dao-002`) on one zoomable canvas: what is open, what is
reachable now, the shortest route to any node with its point cost and aggregated net stat gain, a multi-route pending
plan held until confirmed `Apply`, a corner minimap, and diacritic-folded search. With no start yet, the start chooser
with 9-point neighbourhood previews.

## Player Context on Arrival

From the Đạo Đồ button (Z2) or `D`, the character sheet's Đạo Đồ link, or Z5 End turn's unspent-points reminder pip.
Usually after a level or breakthrough grants points, after a v5 migration refund, or while planning a build.

## Navigation Position

A **full screen** (`hud.md` Layout Zones, hosted by `FullScreenHost`, full width under Z1): it replaces the map and
every zone except Z1 (`← Back to map` top-left). It holds uncommitted UI-session edits (a pending plan), so leaving
with a pending plan asks: **Keep** (plan stays in UI memory for next open), **Discard**, or **Cancel** (`hud.md`).

**M2 Side-Tree / The Way (*Đạo*) Tab Reservation (`dao.md:782-794`, `dao-do.md:942`, `hud.md:151`):** `D1` reserves a
top-level `Tab bar` slot hosting `Đạo Đồ` alongside future `The Way (Đạo)` (~110–170 node authored graphs at `2`
points/node) and cultivation-technique/item side-trees. All tabs share the same **Points** counter and unspent point
pool.

**`EscRouter.pick()` precedence (`ADR-0005` / `ADR-0010`):**
1. Covering modal (`GameMenu` or Z7 event card) consumes `Esc` first.
2. Active IME composition or focused Search `LineEdit` blurs/cancels on the **first `Esc`** (`InputGuards.is_text_input_active()`, guarding `DisplayServer.ime_get_text()` and `ime_get_selection()` with `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`).
3. Top open `TooltipLayer` level closes (returning focus to its source `D1` / `Z1` control).
4. Armed `Confirm in place` (`Apply plan` or `Start chooser`) disarms (returning focus to its trigger button).
5. Clear selected node & hide `D3 Node card` (if a keyboard/click selection is active).
6. `← Back to map` (triggers **Keep / Discard / Cancel** modal if a plan is pending, else emits `back_requested`; while `tree_apply` runs, `Esc` is consumed with `"Not while the season resolves."`).

## Entry & Exit Points

| Entry | Opens at |
|---|---|
| Z2 Đạo Đồ button, `D` hotkey, or Character Sheet Đạo Đồ link | Centred on the player's open nodes at mid zoom |
| Z5 End turn unspent-points reminder pip (`hud.md`) | Centred on the player's open nodes at mid zoom |
| No start chosen yet | Start chooser row expanded at top of `D1` over the canvas showing eligible starts |
| First open after pre-v5 save migration (`tree_baseline: "v5"`) | Centred on open nodes with one-line refund notice in `D4 Reply strip` |

**Exits:** `← Back to map`, `D` (when search/IME is inactive), Gamepad `B`, or `Esc` at base layer — prompts
**Keep / Discard / Cancel** when a plan is pending. Nested `TooltipLayer` terms may emit `open_wiki_requested(term_id)`
to open the Wiki.

## Layout Specification

### ASCII Wireframe (full width under Z1; grouped `D1` header bar + `D2` canvas + `D3` floating node card + `DaoDoMinimap`)

```
+---------------------------------------------------------------------------------------------------+
| Z1 top bar (stays; boxes tooltip-only)                                                            |
| [← Back to map]  [ Đạo Đồ | (M2: The Way) ]                                                       |  D1 nav & M2 tab slot
| [Points: 5 unspent · 41 open · plan 5 (−5) ⓘ]  [Search… (Ctrl+F)   3 matches]                    |  D1 grouped bar
| [Plan: [Apply plan (5)] [Reset plan]]          [View: [−] [+] [Whole tree] [My marks]]            |  (groups wrap whole)
| *(No-start only: Start (until first mark): [✓ Kim (9-pt preview ⓘ)] [Mộc ⓘ] … [Confirm: Kim])*    |  Start chooser row
|---------------------------------------------------------------------------------------------------|
|      ·  ·  ○──○──◎   (D2 canvas: frozen v5 map — 8,051 nodes / 7,289 Dao marks)                   |
|         ·  │       ★ ┌────────────────────────────────┐  D3 Node card (mouse-transparent;         |
|      ●──●──●  (open) │ [full-size painted icon]       │  follows pointer or keyboard selection;   |
|           ╲ (planned)│ Sword Heart (Kiếm Tâm)         │  flips left / clamps up at canvas edges)  |
|                      │ Notable · Metal (Kim) land     │                                           |
|                      │ +12% sword damage              │                                           |
|                      │ Route gain (4 pts):            │                                           |
|                      │   +12% sword dmg · +6% atk     │                                           |
|                      │   Kim purity 34 → 36           │                                           |
|                      │ Click to plan: 4 pts           │               +------------------------+  |
|                      └────────────────────────────────┘               | DaoDoMinimap (220 px)  |  |
|                                                                       | · faint · gold · blue  |  |
|                                                                       | [brass viewport frame] |  |
|                                                                       +------------------------+  |
|---------------------------------------------------------------------------------------------------|
| D4 reply strip (Apply results / refused node / v5 migration refund notice; polite live region)    |  D4
+---------------------------------------------------------------------------------------------------+
```

### Component Inventory

| Zone | Component | Type | Shows | Interactive |
|---|---|---|---|---|
| D1 | Back to map & Tab slot | Button + reserved `Tab bar` | `← Back to map`; reserved M2 tab slot (`Đạo Đồ` active; future `The Way (Đạo)` & side-trees sharing the point pool) | Yes; `Esc` at base layer |
| D1 | **Points** group | Focusable counter badge + `TooltipLayer` | Unspent points, open marks count, pending plan cost (`plan: N (−N)` or shortfall warning). Its **`TooltipLayer` tooltip** shows: (1) **next point sources** (`"Next: level +1, small breakthrough +…, great breakthrough +13"`, `dao-do.md:918`), (2) **aggregated pending-plan net stat summary** across all planned marks (`dao-do.md:925`), (3) **breakthrough curve (`bt_tree`)**: summed tree `breakthrough_chance` → curved `bt_tree` (`dao-do.md:927`, cross-referencing `character-sheet.md` for full sheet totals), and (4) **held / suppressed capabilities** list with reasons (`dao-do.md:928-929`) | Focusable tooltip stop (`Q`/`F2` / hover / `Y`); zero `tooltip_text` |
| D1 | **Search** group | `LineEdit` + match count | Matches node names, stat words, and capabilities (`>= 2` chars, folded via Foundation `TextNorm.fold()`); matches pulse on canvas at every zoom; shows `"n matches"` or `"0 matches"` | `Ctrl+F` focuses; `Enter` cycles matches (centres, selects, shows `D3 Node card` + live announcement) |
| D1 | **Plan** group | Gold primary `CommitButton` (`Apply plan`) + wood secondary (`Reset plan`) | `Apply plan (N)` is the sole primary gold button, enabled only when points cover the whole plan (rule 3 all-or-nothing; disabled keeps dark-wood style with `TooltipLayer` reason e.g. `"Plan costs 6 points; you have 5"`). `Confirm in place`: `"Open N marks for N points? Permanent: the Đạo Đồ is never refunded."` Hover/focus tooltip summarizes pending-plan net stat deltas. `Reset plan` clears pending plan | Yes (`Confirm in place` on Apply; immediate on Reset) |
| D1 | **View** group | 4 wood buttons | `[−]`, `[+]`, `[Whole tree]`, `[My marks]` (groups wrap whole on narrow viewports) | Yes (`−`/`+`/`0`/`Home`) |
| D1 | Start chooser (no-start only) | Row of buttons + `TooltipLayer` | `"Start (until your first mark):"` + one button per root-eligible start (`tree_starts`), current ticked. Each start button names its land and provides a **`TooltipLayer` tooltip (and concise subline) showing "what lies within 9 points"** (nearby clusters, key notables, stat families, `dao-do.md:920-921`). Choosing arms `"Confirm: start at X"` | Yes (`Confirm in place`; permanent after first mark) |
| D2 | Canvas (`DaoDoCanvas`) | Custom draw (PoE-style, frozen v5 palette) | Near-black ground; framed painted icon per node (size & frame shape by class); dark bronze unallocated links, bright gold glowing allocated marks/links, lit reachable frontier, pale blue planned & hovered route paths, pulsing search matches, white selection ring | Wheel zooms about pointer; `+`/`−` zoom centre; drag/arrows pan; hover previews `D3 Node card` + route; click selects & plans route (or removes planned node & tail); `P`/`Enter`/`A` plans/unplans selection |
| D2 | **Minimap (`DaoDoMinimap`)** | Corner overlay (`ui_windows.json` `dao_do.minimap_px = 220`) | Bottom-right corner of canvas: faint dots for all `8,051` nodes, gold for open marks, blue for pending plan, brass viewport rectangle (`>= 3:1` contrast). Scales down (`160 px`) or collapses to a toggle chip in compact (`1280×720`) so it never overlaps `D3 Node card` | Click or drag inside minimap to pan viewport (mouse aid; keyboard has `Whole tree` and `My marks`) |
| D3 | **Node card** (`Node card` pattern) | Floating mouse-transparent card (`interaction-patterns.md:655-669`) | Full-size node painting; name in class color (`20 px` notable/keystone/start, `17 px` other); `"Class · Land"` in words (`16 px`); scaled stats one per line (`16 px`, `>= 4.5:1` contrast); `"×0.80 from your root's purity in this land"` when scaled; capability (`name`, `effects.md` rule text, and suppressed status/reason if inactive or blocked by rival keystone e.g. `#16`/`#17`) or Effect; closing node price; **hovered route aggregated net stat summary** (`"Route gain (N pts): +…"` + each road's purity grant `"Kim 34 → 36"`, `dao-do.md:925`); one status line: `"Allocated"`, `"In the plan: click to take it out"`, `"✗ <reason>"` (Chaos gate, realm needed, rival keystone, no route), or `"Click to plan: N point(s)"` | Mouse-transparent (never intercepts clicks). Positioned `22 px` right and `18 px` below pointer (or beside keyboard-selected node), flipping left / clamping up at canvas edges and avoiding `DaoDoMinimap`. Polite AccessKit live region (`AccessibilityServer.LIVE_POLITE`) |
| D4 | Reply strip | Text + `[Dismiss]` | Apply results, mid-plan refusal reason + remaining unapplied count, busy wait notice, or one-line v5 migration refund notice (`tree_baseline: "v5"`) | `[Dismiss]`; `AccessibilityServer.LIVE_POLITE` live region |

**`Node card` vs. `TooltipLayer` coexistence (`ADR-0005`):** The floating mouse-transparent `D3 Node card` exclusively
handles canvas nodes (`D2`), while `TooltipLayer` (never built-in `Control.tooltip_text`) exclusively handles `D1`
header and `Z1` top-bar tooltips (Points next-source / `bt_tree` / plan summary, Start chooser 9-point preview,
disabled Apply reason). Hovering the canvas closes any transient `TooltipLayer` hover tip (leaving locked tips behind
`Esc`), guaranteeing two overlays never collide over a node.

### Information Hierarchy

1. Unspent points, open frontier, and pending plan cost (`D1 Points` + `D2 Canvas`).
2. Focused/hovered node details, route point cost, and aggregated route net gain (`D3 Node card`).
3. Pending plan commitment (`Apply plan` / `Reset plan`) and spatial navigation (`Search`, `View`, `DaoDoMinimap`).

## States & Variants

| State | What changes |
|---|---|
| **Loading** | Initial `dao_do_map.json` + icon atlas setup renders a centred loading indicator (`"Loading Đạo Đồ…"`) with `D1` actions disabled until ready (cached re-open `<= 200 ms`) |
| **Error** | If `dao_do_map.json` fails to load, `D2` shows an inline error banner with `[Retry]` and `[← Back to map]`. If `tree_apply` refuses a mark mid-plan, execution stops at that node; already-applied marks stay open, and `D4 Reply strip` names the refused node, its reason, and how many planned marks remain unapplied |
| No start | Start chooser row expanded in `D1` with 9-point preview tooltips; canvas highlights root-eligible starts |
| No points | `Apply plan` disabled (`"No unspent points"`); planning still allowed so players can theorycraft (excess cost shown in `Points` counter) |
| Plan pending | Planned nodes show pale blue dashed paths; `Apply plan (N)` arms `Confirm in place`; leaving via Back / `Esc` prompts **Keep / Discard / Cancel** |
| **Empty search** | Query (`>= 2` chars via `TextNorm.fold()`) finds no matches: Search displays `"0 matches"` and no nodes pulse |
| Gated / realm-locked / rival-suppressed node | `D3 Node card` displays `"✗ <reason>"` (Chaos gate, required realm for rule-16 capability notable, or mutually exclusive rival keystone e.g. `#16`/`#17`), excluding the node from plannable routes |
| **Compact (`< 1500 px`, `1280×720`)** | `D1` header groups wrap whole cleanly onto 2 rows; `DaoDoMinimap` scales to `160 px` or collapses to a toggleable corner chip so it **never overlaps** `D3 Node card` or obscures the selected node |
| **Migrated save (`tree_baseline: "v5"`)** | Displays a dismissible one-line refund notice in `D4 Reply strip` (`"Đạo Đồ updated to v5: N points refunded."`, `dao-do.md:930`, `ADR-0004`/`ADR-0011`) |
| Event waiting | Look-only lock: `Apply plan` and `Start chooser` disabled with `🔒` (`"Locked while an event waits"`); panning, zooming, hovering, and searching stay live |
| **Applying (`BackgroundCall`)** | All mutating buttons disabled while the single `tree_apply` `BackgroundCall` job runs off-thread (`ADR-0006`); `TooltipLayer.busy: Callable` returns `true` (blocking hover/session reads); `Esc` is consumed with `loc.t("err.busy.season_resolving")` (`"Not while the season resolves."`); canvas and counters refresh on job completion |

## Interaction Map

| Input | Action |
|---|---|
| `D` | Open / back (suppressed whenever Search `LineEdit` is focused or OS/TSF IME composition is active via `InputGuards.is_text_input_active()`) |
| Mouse wheel, `+` / `−` | Zoom about pointer / canvas centre |
| Drag canvas, Arrow keys | Pan canvas |
| Click / drag `DaoDoMinimap` | Jump or pan viewport directly to clicked/dragged region |
| `0` / `Home` | `Whole tree` (fit) / `My marks` (centre on player's open nodes) — `0` suppressed during text/IME input |
| Hover a node | Shows `D3 Node card` + pale blue route preview + aggregated route net stat summary |
| Click a node | Selects (white ring) and plans its shortest route; on a planned node, removes it and all later planned marks |
| `P` / `Enter` (on canvas selection) | Same as click: plans/unplans the selected node (`P` suppressed during text/IME input) |
| `Shift+arrows` | Moves selection to neighbouring node in that direction, centres it, shows `D3 Node card`, and triggers polite AccessKit announcement |
| `Ctrl+F`, `Enter` in Search | Focus Search `LineEdit`; `Enter` cycles matches (centres, selects, shows `D3 Node card` + live announcement) |
| `Q` / `F2` (Gamepad `Y`) | `tooltip_open`: opens `TooltipLayer` tooltip on focused `D1` control (Points summary, Start 9-pt preview, disabled Apply reason) |
| `Esc` | Follows `ADR-0005`/`ADR-0010` `EscRouter.pick()`: covering modal → IME/Search blur → top `TooltipLayer` level → armed confirm → clear selected node → Back (with Keep/Discard/Cancel if plan pending) |
| **Gamepad (Partial, canonical)** | Left stick: pan · `LT`/`RT`: zoom out/in · D-pad (canvas inspect mode): spatial step to neighbour (= `Shift+arrows`, `interaction-patterns.md:407-417`) · `A`: plan/unplan selected node or activate focused header/start control · `Y`: open `TooltipLayer` tooltip on focused header control · `B`: back/cancel (same unwind stack as `Esc`) |

Every key is rebindable (`hud.md` Platform Adaptation). Single-letter hotkeys (`D`, `P`, `0`) are strictly suppressed
whenever `InputGuards.is_text_input_active()` is `true` (Search `LineEdit` focused or IME active behind
`DisplayServer.has_feature(DisplayServer.FEATURE_IME)`).

**Focus order (deterministic):**
`Z1` (tooltip-only stops) → `Z1a` (alert badges) → `← Back to map` → `[D1 Tab bar when M2 active]` → `Points` counter
(tooltip focus stop) → `Search` `LineEdit` → `Apply plan` → `Reset plan` → `View` (`−`, `+`, `Whole tree`, `My marks`) →
`Start chooser` buttons (when visible) → `D2 Canvas` (accepts `Shift+arrows` / D-pad spatial step & `P`/`Enter`/`A`) →
`D4 Reply strip` (`[Dismiss]`).

## Data Requirements

**`ADR-0006` / `ADR-0010` / `ADR-0012` boundary:**
- Static v5 map (`assets/data/dao_do_map.json`, `8,051` nodes / `7,289` Dao marks) is loaded once through
  `DataRegistry` / `GameData` via `DaoDoTree.load_map(gd)` (`ADR-0012`, zero direct `FileAccess` reads in `src/ui/`).
- `GameQuery.dao_do(s)` and `GameQuery.dao_do_node(s, id, pending)` are **pure-peek** stateless reads returning deep
  copies (`duplicate(true)`), performing zero writes to `WorldDB` or `session.rng` and leaving `session.to_dict()`
  identical before/after.
- Search diacritic folding routes strictly through Foundation **`TextNorm.fold()`** (`src/core/text_norm.gd`, `ADR-0010` —
  **never** `WorldDB.fold()`).
- Mutating actions (`tree_apply`, `tree_choose_start`) run exclusively off the main thread via `BackgroundCall` behind
  `TurnController`'s busy guard (`TooltipLayer.busy` wired to that guard).
- **Pending plan is strictly UI-session state (non-gameplay)**: preserved in UI memory when leaving via `"Keep"`, never
  persisted to save files or `WorldDB`.

`GameQuery.dao_do(s)` shape: `{has_start, starts [{key, name, land, node, preview_9pt}], open [ids], points, next_sources [...], bt_tree_summary {raw_sum, curved_bt_tree}, capabilities [{id, name, rule_text, suppressed, reason}], gate_open, realm, migration_refund_pts}`.
`GameQuery.dao_do_node(s, id, pending)` shape: `{name, kind, area, stats, scale, cap, cap_name, cap_suppressed, cap_reason, effect, closes, route [ids], cost, route_net_stats [...], gains, purity_now, open, planned, ok, reason}`.

| Data | Owner | Update Frequency / Trigger | Null Handling |
|---|---|---|---|
| Static v5 map (`8,051` nodes / `7,289` marks) | `DataRegistry` / `GameData` (`DaoDoTree.load_map(gd)`) | Loaded once at boot/cache; immutable (`gd.freeze()`) | Load failure → Error state banner with `[Retry]` / `[← Back to map]` |
| Points, next point sources, `bt_tree`, & held capabilities | `GameSession` / `StatSheet` (via `GameQuery.dao_do`) | On screen open, after `tree_apply` / `tree_choose_start`, on season rollover / `locale_changed` | `points == 0` → Apply disabled; no capabilities → `"None held yet"` |
| Open set & Start choices (`9`-pt preview) | `Character` / `DaoDoTree` (via `GameQuery.dao_do`) | On screen open, after `tree_apply` / `tree_choose_start` | `has_start == false` → Start chooser shown |
| Node Card, hovered route preview, & net stat summary | `GameQuery.dao_do_node(s, id, pending)` (`DaoDoTree.path_to` on copy) | On hover/selection change or pending-plan edit (cached per `(node_id, plan_hash)`) | No hovered/selected node → `D3 Node card` hidden |
| Pending plan (`Array[int]` node ids) | `DaoDoScreen` UI-session state (**non-gameplay**) | On node click / `P` / `Enter` / `Reset` / `Apply` / `Discard` | Empty array → `Apply`/`Reset` disabled; Back exits without modal |
| `DaoDoMinimap` viewport & dots | `DaoDoMinimap` (UI-local) | On pan/zoom, open-set refresh, or pending-plan edit | Hidden or collapsed to toggle chip in Error/Loading or tight compact |
| Search query & folded matches | `DaoDoScreen` (via `TextNorm.fold()`) | Live on Search `LineEdit` text change (`>= 2` chars) | `< 2` chars → cleared; `0` matches → `"0 matches"` |
| `D4 Reply strip` & v5 migration notice | `DaoDoScreen` / `TurnController` + `tree_baseline: "v5"` flag | After `tree_apply`, refusal, busy `Esc`, or first open after v5 migration | Empty → strip hidden |

## Events Fired

- Gameplay actions (routed to `MapScreen` → `TurnController` → off-thread `BackgroundCall`):
  - `action_requested("tree_apply", [ids])` — once per confirmed Apply with the full ordered plan
  - `action_requested("tree_choose_start", [key])` — once per confirmed Start pick
- Navigation / UI-only signals (zero `GameSession` / `WorldDB` writes):
  - `leave_decided(go)` — emitted after the pending-plan **Keep / Discard / Cancel** modal
  - `open_wiki_requested(term_id)` — emitted when activating a nested term link inside a `D1` `TooltipLayer` tooltip
  - `back_requested()` — returns to `MapScreen`
- **Null-event UI-only actions** (emit **no** gameplay actions and perform **zero** `WorldDB`/`session.rng` writes): canvas `pan`, `zoom`, `DaoDoMinimap` click/drag, `Search`, `plan`/`unplan` node clicks, and `Reset plan`.

## Transitions & Animations

Search matches pulse on a `1.0 s` alpha cycle; under Reduced Motion (`PlayerSettings.reduced_motion` or
`DisplayServer.accessibility_should_reduce_animation() == 1`), matches display a static high-contrast ring with zero
pulsing. Zoom and pan are immediate (no momentum). `D4 Reply strip` slides over `motion_fast` and becomes instant under
Reduced Motion.

## Input Method Completeness Checklist

- [x] Keyboard: full deterministic Tab focus order, pan, zoom, `Ctrl+F` search (`Enter` cycles), `Shift+arrows` spatial selection, `P`/`Enter` plan/unplan, `Q`/`F2` header tooltips, `Esc` unwind stack
- [x] Mouse: everything clickable, pointer hover card, `DaoDoMinimap` click/drag
- [x] Gamepad: canonical Partial mapping specified (Left stick pan, `LT`/`RT` zoom, D-pad spatial step, `A` plan/activate, `Y` tooltip, `B` back; implementation tracked in Open Questions)
- [x] No hover-only information: `D3 Node card` appears on keyboard/gamepad selection and Search `Enter`; `D1` tooltips open via `Q`/`F2` / `Y`
- [x] Screen reader contract specified: `AccessibilityServer.LIVE_POLITE` announcements on `D3 Node card` and `D4 Reply strip` + Search/accessible node-list fallback (`design/accessibility-requirements.md:201,246`; implementation tracked in Open Questions)

## Accessibility

- **Committed tier**: **Standard** (+ Reduced Motion + AccessKit for menus, panels, and HUD controls; `design/accessibility-requirements.md`).
- **Godot 4.7.1 AccessKit live announcements (`ADR-0010`/`ADR-0005`)**:
  - `D3 Node card` and `D4 Reply strip` configure `Control.accessibility_live = AccessibilityServer.LIVE_POLITE` (never deprecated `DisplayServer.AccessibilityLiveMode`). Every keyboard/gamepad selection (`Shift+arrows`, D-pad step, Search `Enter`) updates the polite live region announcing node title, class, land, scaled stats, capability/Effect rule text, and route cost + net gain (or `"✗ <reason>"`).
  - OS accessibility queries (`DisplayServer.accessibility_should_reduce_animation()`, `accessibility_should_increase_contrast()`, `accessibility_screen_reader_active()`) are compared strictly against **`== 1`** (tri-state `int`, never GDScript truthiness).
  - **Accessible fallback for blind/low-vision users (`design/accessibility-requirements.md:201,246`)**: Because the custom-drawn 8,051-node canvas is a documented Known Intentional Limitation for direct spatial screen-reader traversal, `Ctrl+F` Search cycling (`Enter` announcing each match via the polite live region) and the planned accessible node-list / character-sheet capability views provide non-visual access to node stats and builds.
- **WCAG AA contrast, scale, & hit targets**:
  - **Text contrast `>= 4.5:1`** on `D3 Node card`'s dark plate (`alpha 0.94`) and all `D1` dark-wood controls: stats blue (`#8f9cff`) and note text (`#a79f8f`) must be verified and tuned to pass **`>= 4.5:1`** against the card plate.
  - **Non-text contrast `>= 3:1`** for icons, links, `DaoDoMinimap` brass viewport frame, selection ring, and keyboard focus rings.
  - **Text size & UI scale**: every line on `D3 Node card` (`16 px` body/stats/notes/status, `17–20 px` title) and `D1` controls meets the `16 px` floor (`14 px` tooltip detail) at `100%`, verified across **`75%–150%` UI scale**.
  - **Hit targets**: all `D1` header buttons, zoom buttons, and Start chooser buttons meet **`>= 24×24` screen px (`>= 32` layout px)**.
- **Red-green colorblind backup**: Node classes differ by size and frame geometry, open/reachable/planned states differ by fill/ring/line style, and `D3 Node card` always states class and land in words. When **red-green colorblind mode** is enabled, Wood (green) vs. Fire (red) land hues and link colors swap to a colorblind-safe high-distinction palette.

## Localization Considerations

- **100% dependency-injected `Loc` (`ADR-0010`)**: All header labels, tooltips, node modifiers, capability rules, refusal reasons, modals, and numbers route through injected `loc.t()`, `loc.tn()`, `loc.resolve_data()`, and `loc.fmt.*` (never bare `tr()`, `tr_n()`, static `Loc.t()`, or an Autoload). Search folding routes strictly through `TextNorm.fold()`. Node names resolve per locale (retaining authored Hán-Việt / localized naming per `localization.md`).
- **`+40%` expansion & `en_PSEUDO` budget** (closes Open Question 7): All containers accommodate **`+40%` expansion** over English source length and must pass `--locale=en_PSEUDO` (`««...»»`) verification with zero clipping at `1280×720` (`100%`) and `1920×1080` (`150%` scale cap):

| Element | Max Char Budget (EN / `+40%`) | Overflow / Wrapping Behavior |
|---|---|---|
| D1 Points counter badge | 44 / 62 chars | Single line inside its header group; group wraps whole onto next header row |
| D1 Plan / View buttons | 18 / 25 chars | Single line (`>= 32 px` tall); groups wrap whole without clipping |
| D1 Start chooser button | 24 / 34 chars | Single line with 9-pt preview in `TooltipLayer` tooltip; row wraps cleanly |
| D3 Node card title | 40 / 56 chars | Min `280 px` card width; word-wrap up to 2 lines (card grows taller, never clips) |
| D3 Node card class · land & stat lines | 48 / 68 chars per line | Word-wrap cleanly; card height grows and clamps inside canvas |
| D3 Node card Effect / capability & route summary | 160 / 224 chars | Word-wrap freely; vertical scroll only if taller than canvas minus margin |
| D3 Node card status line (`✗ <reason>`) | 64 / 90 chars | Word-wrap; never truncates refusal reasons |
| Leave-with-pending-plan modal | 80 / 112 prompt · 16 / 22 btn | Prompt wraps; `[Keep]` `[Discard]` `[Cancel]` wrap cleanly on narrow widths |
| D4 Reply strip | 140 / 196 chars | Word-wrap up to 3+ lines (`72 px` min height) |

## Acceptance Criteria

- [ ] `[GdUnit]` Frozen v5 map & pure-peek reads: `DaoDoTree.load_map(gd)` loads `8,051` nodes (`7,289` Dao marks: `11` starts, `751` road, `5,487` small, `1,759` notables, `43` keystones; `906` clusters) via `DataRegistry`/`GameData`; `GameQuery.dao_do(s)` and `GameQuery.dao_do_node(s, id, pending)` return deep copies (`duplicate(true)`) leaving `session.to_dict()` and `session.rng` unchanged.
- [ ] `[GdUnit]` Route preview & planning: route preview matches `DaoDoTree.path_to` starting from `open + pending`; `D3 Node card` displays aggregated route net stat gains + road purity grants, and `D1 Points` tooltip displays next point source, pending-plan net stats, `bt_tree`, and held/suppressed capabilities; Start chooser buttons expose 9-point previews; v5 migrated saves show the one-line refund notice in `D4`.
- [ ] `[GdUnit]` Plan lifecycle & leave guard: clicking an unallocated node plans its route in order; clicking a planned mark removes it and all later planned marks; `Reset` clears the plan; `Apply` confirms in place and emits one `tree_apply` with the full ordered plan; leaving with a pending plan opens the **Keep / Discard / Cancel** modal and emits `leave_decided(go)`.
- [ ] `[GdUnit]` Gated, realm-locked, & rival-suppressed nodes show `"✗ <reason>"` on `D3 Node card` and cannot be planned; mid-plan `tree_apply` refusal preserves applied marks and reports the refused node + remaining unapplied marks in `D4`.
- [ ] `[GdUnit]` `EscRouter`, IME safety, & `TooltipLayer.busy`: `Esc` follows covering modal → Search/IME blur (`InputGuards.is_text_input_active()`, guarded by `FEATURE_IME`) → top `TooltipLayer` level → armed confirm → clear selection → Back; single-letter hotkeys (`D`, `P`, `0`) are suppressed while Search is focused or IME is active; while `tree_apply` runs off-thread via `BackgroundCall`, buttons are disabled, `TooltipLayer.busy.call()` returns `true`, and `Esc` is consumed with wait notice.
- [ ] `[GdUnit]` Search & keyboard-only play: `Ctrl+F` search folds diacritics via `TextNorm.fold()`, shows `"0 matches"` on misses, and `Enter` cycles matches; `Shift+arrows` steps selection, shows `D3 Node card`, and updates its `AccessibilityServer.LIVE_POLITE` live region; `P`/`Enter` plans/unplans without a mouse.
- [ ] `[GdUnit]` Performance & culling (`control-manifest.md:169,189`): screen opens with cached 8,051-node icon atlas in **`<= 200 ms`**; canvas culls off-screen nodes and redraws only on change; pan, zoom, `DaoDoMinimap` drag, and hover redraws stay within **`<= 16.7 ms` frame budget** (never `> 33 ms`).
- [ ] `[Screenshot]` `1920×1080` and `1280×720` (compact): grouped `D1` header wraps whole; `D3 Node card` flips left / clamps up near right and bottom edges without clipping or overlapping `DaoDoMinimap`; `DaoDoMinimap` click/drag pans viewport accurately.
- [ ] `[Screenshot]` Localization `+40%` / `en_PSEUDO`: verify `DaoDoScreen` (header, Start chooser, `D3 Node card`, Leave modal, `D4 Reply strip`) under `--locale=en_PSEUDO` at `1280×720` (`100%`) and `1920×1080` (`150%` scale cap) with zero missing `««...»»` markers and zero clipping.
- [ ] `[Manual]` WCAG contrast (`>= 4.5:1` text on `D3 Node card` including `#8f9cff`/`#a79f8f` tuned if needed; `>= 3:1` links, icons, `DaoDoMinimap` frame, focus rings); red-green colorblind palette check (Wood vs. Fire); `75%` and `150%` UI scale; NVDA announces `D3 Node card` via `AccessibilityServer.LIVE_POLITE` on `Shift+arrows` / Search `Enter`.

## Cluster Mastery Sigil & Picker Popover *(Added 2026-12-03)*

Extends the frozen v5 Đạo Đồ canvas and `D1` toolbar with PoE-style **Cluster Mastery (*Tinh Thông Đạo Cụm*)** controls (`design/gdd/dao-do.md` rule 22, `assets/data/dao_do_masteries.json`, `GameQuery.dao_do` / `GameQuery.dao_do_cluster_mastery`, `GameSession.tree_mastery_apply`):

- **`D1` Toolbar Mastery Badge:** Compact brass badge (`Mastery: X / Y`) beside the `Points` group showing unspent/total Mastery Points derived from `level_peak`. Its `TooltipLayer` tooltip lists the realm earning curve (`0 / 1 / 2 / 4 / 8` across Luyện Khí → Hóa Thần) and all currently active Cluster Masteries.
- **`D2` Canvas Sigils (`DaoDoCanvas`):**
  - **Collision-free anchors:** Precomputed once at `setup(tree)` for all `863` non-keystone clusters (the `43` keystone clusters render no sigil). Starts at cluster centroid; when any cluster node lies within `< 0.72` map units, deterministically picks the lowest-angle compass offset (`r = 0.85, 1.15, 1.45`) achieving `>= 0.72` units clearance.
  - **Visual states & accessibility:** Drawn above medium/close zoom (`_scale >= icons_from * 0.75`, subtle pip further out). **Locked** clusters show a faint etched brass ring (`alpha 0.28`); **Unlocked & unallocated** (with unspent Mastery Points) draw a glowing gold octagonal sigil (static high-contrast ring under Reduced Motion); **Allocated / Planned** sigils fill with the group accent colour and a gold (`#E3B860`) or planned-cyan (`#9FD3FF`) ring, using distinct geometry + words so status never relies on colour alone.
  - **Hit priority:** `node_at(p)` always takes precedence over `mastery_at(p)` so node clicking is never blocked. Clicking a locked sigil surfaces an inline `D3` hint naming the cluster's Mastery group and notable unlock rule.
- **Anchored Mastery Picker Popover (`DaoDoScreen`):**
  - Clicking an unlocked (or pending-notable-unlocked) cluster sigil opens a carved-hardwood & brass popover anchored beside the sigil (clamped inside the viewport and avoiding `DaoDoMinimap`), populated via pure-peek `GameQuery.dao_do_cluster_mastery(s, cluster_id, pending_nodes, pending_masteries, loc)` with VI/EN Tier-2 overlays (`assets/data/l10n/{vi,en}/dao_do_masteries.json`).
  - **Header:** Localized group name, accent bar, notable status, and remaining Mastery Points (accounting for staged picks).
  - **5 Option Rows (`>= 44 px` hit height, `>= 4.5:1` contrast):** Localized option name, concise stat/`cluster_amp_pct` summary, and explicit status badge: `Active` (committed), `Planned` (staged), `Taken in another cluster` (disabled by global uniqueness), or `Select` (stages into the pending plan).
  - **Plan → Apply & `Esc` unwind:** Staged Mastery picks commit atomically alongside pending Đạo Đồ nodes (opening pending notables first, then invoking `tree_mastery_apply` via `BackgroundCall`), with `Clear Planned` / `Cancel` in the popover footer. `Esc` closes the open Mastery Picker popover before clearing node selection or exiting the screen.

### Cluster Mastery Acceptance Criteria

- [ ] `[GdUnit]` Pure-peek & L10n: `GameQuery.dao_do(s)` exposes `mastery_budget`, `mastery_spent`, `mastery_remaining`, `masteries`, `unlocked_mastery_clusters`, and `mastery_budget_by_realm`; `GameQuery.dao_do_cluster_mastery(...)` resolves VI and EN overlays, flags `taken_elsewhere` across clusters of the same group, previews pending notable unlocks, and leaves `session.to_dict()` and `session.rng` bit-identical.
- [ ] `[GdUnit]` Canvas sigils & popover lifecycle: all `863` non-keystone sigil anchors maintain `>= 0.72` units clearance from cluster nodes; clicking an unlocked sigil opens the 5-option popover, staging updates pending mastery count, taken-elsewhere rows are disabled, `Esc`/Cancel dismisses cleanly, and `Apply` commits via `tree_mastery_apply`.
- [ ] `[Screenshot]` `1920×1080` and `1280×720`: toolbar `Mastery: X / Y` badge, canvas cluster sigils, and anchored Mastery Picker popover render without clipping or overlapping `DaoDoMinimap`.

## Open Questions

1. Node art: painted framed icons are wired; icon art polish waits for the release pass.
2. Refunds: rule 3, the Đạo Đồ is never refunded; not offered.
3. Land names drawn on the canvas at low zoom (an additional non-colour orientation aid) wait for the art pass.
4. Implementation tracking (spec contracts defined above; code follow-up tracked in stories):
   - Wire `AccessibilityServer.LIVE_POLITE` live announcements on `D3 Node card` and verify/tune `#8f9cff` / `#a79f8f` contrast to `>= 4.5:1` plus red-green colorblind Wood/Fire swap palette.
   - Implement canonical Partial Gamepad bindings (Left stick pan, `LT`/`RT` zoom, D-pad spatial step, `A` plan, `Y` tooltip, `B` back) and deterministic Tab/D-pad focus order.
   - Populate Start chooser 9-point neighbourhood previews (`preview_9pt`) and `D1 Points` tooltip (`bt_tree` + aggregated pending-plan net stats + held/suppressed capabilities) in `GameQuery.dao_do` / `dao_do_node`.
   - Expose `"root lacks N base elements"` check in `can_allocate` when wired in engine.
5. (Decided 2026-11-24, UI owner: single-click plans as in Path of Exile; no separate select step or side inspector.)
