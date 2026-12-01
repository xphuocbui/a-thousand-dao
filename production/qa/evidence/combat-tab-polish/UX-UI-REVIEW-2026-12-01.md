# UX/UI Review — Character Sheet: Combat Tab (Formation Editor)

- **Date:** 2026-12-01
- **Scope:** Read-only independent review of the polished Combat Tab (`CharacterWindow` + `FormationBoard`)
- **Verdict:** **NEEDS FIXES (2 P0, 6 P1, 4 P2)**
- **Evidence Reviewed:**
  - `production/qa/evidence/combat-tab-polish/combat_tab_1080_before.png` (1920×1080)
  - `production/qa/evidence/combat-tab-polish/combat_tab_1080_after.png` (1920×1080)
  - `production/qa/evidence/combat-tab-polish/combat_tab_1080_node_selected.png` (1920×1080)
  - `production/qa/evidence/combat-tab-polish/combat_tab_720_after.png` (1280×720)
  - Approved North Star: `prototypes/ui-mood/out/r5-tab-a-l.png`
- **Specs & Code Audited:**
  - `design/ux/diagram-editor.md`, `design/art/art-bible.md` (§4, §7.11–§7.12), `design/accessibility-requirements.md`
  - `src/ui/windows/character_window.gd` (L1403–1420, L1845–1866, L2258–3365)
  - `src/ui/formations/formation_board.gd` (L1–792)
  - `src/ui/windows/illustrated.gd`, `src/ui/theme/rosewood_theme.gd`

---

## Executive Summary

### What Improved (Keep)
- **1080p Horizontal Fit Fixed:** Compared to `combat_tab_1080_before.png` (where `YOUR ARTS`, `TalismanPouchRow`, `GuardInspectorToggle`, and `LayToggle` overflowed past the right window edge), `combat_tab_1080_after.png` cleanly fits the entire 3-column `FormationStage`, `GuardInspectorToggle`, and 4-column `Prices` row inside the 1190 px drawer with zero horizontal clipping.
- **Text Contrast (WCAG AA):** Every audited text/background pair passes `>= 4.5:1` (`4.88:1` minimum on disabled formation subtitles; `6.68:1`–`16.15:1` across Xuan tiles, stage headers, feed pills, and polarity pips).
- **Art Bible §4 Banned Text Pairs:** **Zero** brass `#C9A25A` text on parchment and **zero** dark cinnabar `#84191B` on dark wood.
- **Button Hit Targets:** All standard buttons on the Combat Tab enforce `>= 32 px` height (`32–72 px`).

### Top Blockers Before Sign-Off
1. **P0-1:** Five Phases inner star feed pills (`1.0s L4`) collide at 1080p (`"1.0s L4"` clips adjacent pill into `"0s L4"`) and stack into an unreadable pileup — overlapping Node 3's icon — at 720p.
2. **P0-2:** At 720p (`combat_tab_720_after.png`), the vertical stacking of 6 formation cards pushes `FormationBoard` down to `y=430..662`, where the scroll viewport ends at `y=622`, slicing ~40 px (~25%) off the bottom two nodes above the fold.
3. **P1-1:** All 9 Combat Tab button `"focus"` overrides use opaque single-ring `Illustrated.box`/`recess` instead of `RosewoodTheme.focus_ring(...)`, failing WCAG SC 1.4.11 (`1.05:1`–`1.15:1` on parchment) and Art Bible §7.12.

---

## Findings

### P0 — Ship-Blocking Visual & Layout Defects

#### P0-1: Five Phases inner star feed pills (`1.0s L4`) collide at 1080p and pile up over nodes at 720p
- **Locations:** `src/ui/formations/formation_board.gd:308-319`, `src/ui/formations/formation_board.gd:413-458`
- **Observed:**
  - In `combat_tab_1080_after.png`, the two center `1.0s L4` pills directly overlap so the left pill clips the `"1."` off the right pill (reading `"0s L4"`), and the lower pair sits ~2 px apart.
  - In `combat_tab_720_after.png`, four `1.0s L4` pills stack directly on top of each other in the center of the pentagram, the fifth `1.0s L4` pill is pushed onto the upper-left quadrant of Node 3 (`Ash Feather Gale`), and the bottom `1.6s` pill is pushed upward into the inner star.
  - Compare with North Star `prototypes/ui-mood/out/r5-tab-a-l.png`, which keeps the pentagram unobstructed.
- **Root Cause:**
  1. Line 317 (`var tight: bool = cut_len < 48.0 or _r < 24.0`) evaluates `false` for Five Phases inner chords at both 1080p (`_r=34`) and 720p (`_r=26`), emitting wide `"1.0s L4"` strings (~58 px wide) for all 5 intersecting chords whose midpoints cluster in the center.
  2. `_draw_feed_labels()` (L428–445) only searches `dist in [14, 22, 30, 38]` and `shift in [0, -10, 10]` around each chord's midpoint with a flat `+800.0` overlap penalty regardless of intersection area, and has no suppression fallback when all candidates collide.
- **Fix Recommendations:**
  1. **Reduce closed-link clutter:** For closed links (`not open`), show a compact `"L4"` tag only (or suppress closed-link pills when `pending.size() > 5`, surfacing full timing in hover tooltips + the level caption), and widen `tight` to `cut_len < 64.0 or _r < 28.0 or pending.size() > 6`.
  2. **Improve placement search (`formation_board.gd:413-458`):** Sample along the link curve (`t in [0.5, 0.32, 0.68, 0.24, 0.76]`) so intersecting star chords place pills away from the pentagram center; bias outer-ring labels radially outward from the formation centroid; penalize label-label overlap proportionally to intersection area (`800.0 + area * 10.0`); and if `best_cost >= 800.0` (unavoidable overlap with a node or label), suppress the lowest-priority label (closed links first) rather than drawing overlapping text.

#### P0-2: Bottom two FormationBoard nodes are clipped at the fold in 720p compact layout
- **Locations:** `src/ui/windows/character_window.gd:2326-2352`, `src/ui/windows/character_window.gd:2392`, `src/ui/windows/character_window.gd:3169`
- **Observed:**
  - In `combat_tab_720_after.png` (1280×720, 794 px drawer), `BoardFrame` starts at `y=430` and extends to `y=662` (`custom_minimum_size.y = 230`), while the `ScrollContainer` viewport ends at `y=622`. The bottom 40 px of the board — cutting across ~25% of Node 3 (`Ash Feather Gale`) and Node 4 (`Black Frost Seal`) — are sliced off above the footer.
  - Because `compact` switches `cols` from `HBoxContainer` to `VBoxContainer` (L2326), all 6 formations render as a 2-row `HFlowContainer` of `200×62` cards (~170 px total with heading & margins) *above* the board, consuming ~30% of the vertical viewport and pushing the hero board off-screen.
- **Violates:** `design/ux/diagram-editor.md:99` (*"1920x1080 and 1280x720: the board, the collection and the arts fit without overlap"*).
- **Fix Recommendations:**
  1. In `compact` mode, place the **Formation Collection** and **Formation Board** side-by-side in a top `HBoxContainer` (e.g., narrow ~185 px left collection rail with 48 px compact cards + ~515 px board on the right) and put `YOUR ARTS` below as an `HFlowContainer` strip — **or**, if keeping vertical stacking, place the Board *first* (or shrink compact formation cards to compact single-line chips `~38–42 px` tall and reduce `Board` height to `210 px` with `node_px = 23.0`) so all 5 nodes sit completely above `y=622` at 720p.

---

### P1 — High-Priority UX, Contrast & Accessibility Issues

#### P1-1: Single-ring opaque focus overrides fail WCAG SC 1.4.11 on parchment (`1.05:1`–`1.15:1`) and violate Art Bible §7.12
- **Locations:**
  - `src/ui/windows/character_window.gd:2290` (`_style_combat_button` — affects `RaiseFormation`, `EmptyNode`, `GuardInspectorToggle`, talisman/Phù Bảo assign buttons, `InspectorSelect_*`, `BlindAutoArmToggle`, `GuardPreset_*`, `CustomGuardCombinator`, `CustomGuardSecondToggle`)
  - `src/ui/windows/character_window.gd:2567` (`LayToggle`)
  - `src/ui/windows/character_window.gd:2630` (`SlottedTalisman_*`), `:2674` (`SlottedPhuBao`)
  - `src/ui/windows/character_window.gd:3126` (`ApplyCustomGuardBtn`)
  - `src/ui/windows/character_window.gd:3182, 3189` (`_formation_card`)
  - `src/ui/windows/character_window.gd:3256, 3262` (`_art_card`)
- **Observed / Measured:**
  - Every other window in `src/ui/windows/` (and `character_window.gd:1395`) uses `RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER)` (a `draw_center = false` 9-slice **double ring**: `#E8D9B5` bone outside + `#1C120C` ink inside, per Art Bible §7.12).
  - The Combat Tab instead assigns opaque `Illustrated.box` / `Illustrated.recess` styleboxes with a single `#E8D9B5` border:
    - `_art_card` focus border `#E8D9B5` on `#EFE9D8` card fill = **`1.15:1`** (FAIL `< 3:1`).
    - `LayToggle` & `GuardInspectorToggle` focus border `#E8D9B5` on `#E3D4AE` parchment inset = **`1.05:1`** (FAIL `< 3:1`).
    - All `GuardInspectorPanel` buttons (`InspectorSelect_*`, `BlindAutoArmToggle`, `GuardPreset_*`, `CustomGuard*`, `ApplyCustomGuardBtn`) focus border `#E8D9B5` on `#EFE9D8` panel = **`1.15:1`** (FAIL `< 3:1`).
    - Because the focus `StyleBoxFlat` has an opaque `bg_color`, focusing a pressed/toggled button (`LayToggle`, `InspectorSelect_*`, `_formation_card`, `ApplyCustomGuardBtn`) overwrites its active/hover background.
- **Fix Recommendation:** Replace all 9 `"focus"` overrides with `RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER)` (which guarantees `>= 3:1` on both dark rosewood and light parchment without obscuring button fill or active state).

#### P1-2: Node selection halo is barely perceptible at 1080p, collides with focus ring, and art cards lack `"place here"` affordance
- **Locations:** `src/ui/formations/formation_board.gd:334-335` vs `:390`; `src/ui/windows/character_window.gd:3252-3298`
- **Observed:**
  - In `combat_tab_1080_node_selected.png`, Node 1's selection cue is a thin `2.8 px` gold arc at `_r + collar + 2.5` that merges directly into the existing `#9A7A42` bronze bezel and bright Answering Palm art — difficult to spot at full screen.
  - The keyboard focus ring (`formation_board.gd:390`) draws at the **exact same radius** (`_r + collar + 2.5`) on `_pip_overlay`, completely covering the gold selection arc whenever a node is selected via click or `Enter`.
  - In `YOUR ARTS`, selecting Node 1 only changes the card border from 1 px `#A58A5D` to 2 px `#C9A25A` on `#EFE9D8` (**`1.97:1`** contrast — FAIL `< 3:1`). Art subtitles still read `"in node 2"` / `"plain slot"` rather than showing `"place here"` as required by `design/ux/diagram-editor.md:73` (*"Its ring glows; the arts' cards show 'place here'"*).
- **Fix Recommendations:**
  1. Render a distinct multi-layer selection halo in `formation_board.gd:334-335`: soft outer bloom (`draw_arc(c, _r + collar + 4.5, ..., Color("#FFD978", 0.36 * a), 8.0, true)`), crisp luminous ring (`_r + collar + 3.0`, `Color("#FFF0B8", a)`, `3.0 px`), plus 4 short cardinal selection ticks (N/S/E/W) as a non-colour shape cue. Offset the keyboard focus ring (`:390-391`) outward to `_r + collar + 6.5` so selection and focus never occlude each other.
  2. In `_art_card` (`character_window.gd:3252-3298`) when `can_place` is true, use `#5E4316` gilt border (**`7.52:1`** against `#EFE9D8`) instead of `#C9A25A` (`1.97:1`), and append `" · Place in node %d"` (or a compact gilt `"Place"` badge) on the card.

#### P1-3: Closed formation nodes remain selectable as art-placement targets
- **Locations:** `src/ui/formations/formation_board.gd:130`, `src/ui/windows/character_window.gd:3158-3162`
- **Observed:** `FormationBoard.show_view()` connects `b.pressed` to `node_pressed.emit(n)` for every node regardless of `bool(nd.open)`, and `_on_formation_node()` sets `_sel_node = n` without verifying the node is open. Clicking a locked `L3` node selects it and displays `"Node N selected: click an art to place it."`
- **Violates:** `design/ux/diagram-editor.md:58, 97` (*"Click a closed node | Its tooltip: 'Opens at level 3'; nothing is placed"*).
- **Fix Recommendation:** Guard `node_pressed` in `formation_board.gd:130` (`if bool(nd.open): node_pressed.emit(n)`) while keeping the button focusable/hoverable for its `"opens at level N"` tooltip, and also guard `_on_formation_node()` in `character_window.gd:3158` against non-open nodes.

#### P1-4: Keyboard navigation gaps (`Esc`, `Delete`, focus loss on rebuild, invisible focus on stat/price tiles)
- **Locations:**
  - `src/ui/windows/character_window.gd:1845-1866` (`cancel_inline`)
  - `src/ui/windows/character_window.gd:1403-1420` (`_unhandled_input`)
  - `src/ui/windows/character_window.gd:3158-3162` (`_on_formation_node`), `:274`, `:3067`, `:3080`
  - `src/ui/windows/illustrated.gd:219` (`Illustrated.tile`)
- **Observed:**
  1. **`Esc` does not clear `_sel_node`:** `cancel_inline()` handles choosers/verbs/breakthrough/tribulation pool, but omits `if _sel_node > 0:`, so pressing `Esc` closes the entire Character Window instead of deselecting the node (`design/ux/diagram-editor.md:63`).
  2. **`Delete` does not empty selected node:** `_unhandled_input()` has no `KEY_DELETE` handler (`design/ux/diagram-editor.md:63`: *"Delete empties the selected node"*).
  3. **Focus lost on rebuild:** Selecting a node calls `show_view(view, "formation", _event_locked)` (L3162), destroying the board's buttons and jumping focus back to the section heading (and resetting scroll). Toggling `GuardInspectorToggle`, `CustomGuardCombinator`, or `CustomGuardSecondToggle` calls `_rebuild_keep("formation")` without restoring focus to the activated control.
  4. **Invisible focus on `Prices` & `Combat numbers` tiles:** `Illustrated.tile()` sets `focus_mode = Control.FOCUS_ALL` on a `PanelContainer` (for `Q` tooltip access), but `PanelContainer` never draws a `"focus"` stylebox in Godot 4 — leaving ~18 Tab stops with zero visible focus indicator.
- **Fix Recommendations:**
  1. Add `if _sel_node > 0:` (and optionally `if _guard_inspector_open:`) to `cancel_inline()`.
  2. Handle `KEY_DELETE` in `_unhandled_input()` when `_tab == "combat"` and `_sel_node > 0` and not locked, emitting `place_diagram_art([_sel_node, ""])`.
  3. Preserve scroll and restore focus by node name (e.g., `"Node_%d"` or first art card after node selection; `"GuardInspectorToggle"` / `"CustomGuardCombinator"` after inspector rebuilds) via `focus_later(...)`.
  4. Attach a lightweight focus-ring overlay (or `focus_entered`/`focus_exited` border swap using `RosewoodTheme.focus_ring`) to `Illustrated.tile()` so every focusable tile shows a visible ring.

#### P1-5: `LayToggle` visual imbalance vs neighboring `Prices` tiles and weak toggle affordance
- **Location:** `src/ui/windows/character_window.gd:2539-2571`
- **Observed:** In `combat_tab_1080_after.png`, columns 1–3 of `Prices` are warm Xuan parchment cards (`#EFE9D8`) with a 34×34 medallion icon on the left and a 3-line hierarchy (`label` / `value` / `note`), whereas column 4 (`LayToggle`) is a heavy dark-brown rectangle (`#342215`) with a single centered line `"Lay when foreseen: On"` — no icon, no switch/status pill, and no effect summary (`100 % · burns fuel` vs `70 % · free`). Compare with North Star `prototypes/ui-mood/out/r5-tab-a-l.png`, where all 4 tiles share a cohesive medallion-left card rhythm.
- **Fix Recommendation:** Keep the interactive carved-wood plaque (preserving Art Bible §3's wood=pressable vs parchment=readable distinction), but align its internal anatomy with its 3 neighbors: add a 34×34 left medallion icon, left-aligned two-line layout (`Lay when foreseen` caption + `ON · 100% strength` / `OFF · carried 70%`), and a right-aligned On/Off switch indicator or pill badge (matching `RosewoodTheme`'s `CheckButton` pill) plus `RosewoodTheme.focus_ring(...)`.

#### P1-6: Raw OS emoji glyphs (`🔒`, `⚠`) in Combat Tab UI strings
- **Locations:** `src/ui/windows/character_window.gd:2700` (`"🔒 Look-only lock..."`), `src/ui/windows/character_window.gd:2944` (`"⚠ Always-true guard..."`)
- **Observed:** Raw Unicode emojis bypass the Literata/Cormorant Garamond font set and violate the project's zero-raw-OS-emoji standard (`src/ui/windows/game_window.gd:356`).
- **Fix Recommendation:** Replace `🔒` with `lock_badge(...)` (matching L2765, L2817, L2965) or plain text `"Locked:"`, and replace `⚠` with a crisp styled `"WARNING"` pill or ASCII/Literata-safe marker `"!"` inside a framed badge.

---

### P2 — Polish, Consistency & Edge-Case Findings

#### P2-1: `Illustrated.tile` renders mechanical numbers in `HeadingLabel` (Cormorant Garamond) below 20 px without tabular figures
- **Location:** `src/ui/windows/illustrated.gd:246-254` (used by all `Prices` and `Combat numbers` tiles)
- **Observed:** `TileValue` uses `theme_type_variation = &"HeadingLabel"` (Cormorant Garamond SemiBold, `tnum` off) and overrides its size to `16 px` / `18 px` for values `>= 9–12` chars (visible thin hairlines on `"14 of 30 linh thạch"` and `"laid 100 %"` in `combat_tab_1080_after.png`).
- **Violates:** `design/art/art-bible.md` §7.11 (*"Cormorant Garamond SemiBold: 20 px and above only (its hairlines break up smaller)"; "Numbers: Literata, tabular lining figures"*).
- **Fix Recommendation:** Use Literata Semibold with `tnum` (`strong` font) at 16–18 px for `TileValue` so numbers stay crisp, aligned, and compliant with §7.11.

#### P2-2: Non-text border contrast below `3:1` on Xuan tiles, closed node bezels, and closed feed plates
- **Locations & Measured Ratios:**
  - `character_window.gd:2296, 3257-3263`: Xuan tile / `_art_card` border `#A58A5D` on `#E3D4AE` inset = **`2.24:1`**, on `#EFE9D8` tile fill = **`2.71:1`** (`#EFE9D8` vs `#E3D4AE` fill itself is `1.20:1`).
  - `formation_board.gd:27, 330`: Closed node outer bezel `BEZEL_CLOSED #5C534A` on `#140E0B` = **`2.54:1`** (inner dashed arc is `6.11:1` and `"L<n>"` text is `13.48:1`, partially mitigating impact).
  - `formation_board.gd:452`: Closed feed plate border `Color(FEED, 0.34)` on `#140E0B` = **`2.22:1`** (text inside is `10.01:1`).
- **Fix Recommendation:** Darken Xuan tile border from `#A58A5D` to `Illustrated.SEPIA #7A5C38` (`4.43:1` on `#EFE9D8`, `3.66:1` on `#E3D4AE`); lift `BEZEL_CLOSED` to `#73685D` (`3.55:1` on `#140E0B`); lift closed feed plate border alpha from `0.34` to `0.50` (`3.51:1`).

#### P2-3: `FormationBoard` hit targets can shrink below 32 px on dense 9-node formations, and `POL` colors ignore red-green CB mode
- **Locations:** `src/ui/formations/formation_board.gd:34`, `src/ui/formations/formation_board.gd:201, 228-229`
- **Observed:**
  - `_fit()` clamps `_r` down to `11.0`, making the node `Button` `22×22 px` (`< 32 px` hit target minimum) on dense/9-node diagrams in compact mode.
  - `POL` (`+` green `(0.43, 0.75, 0.41)` / `−` red `(0.86, 0.37, 0.33)`) does not swap when red-green colourblind mode is enabled (mitigated by `+`/`−`/`?` glyphs, which pass `5.32:1`–`8.63:1`).
- **Fix Recommendation:** Clamp `Button` size in `_layout()` to `Vector2(maxf(_r * 2.0, 32.0), maxf(_r * 2.0, 32.0))` centered on `c` while keeping visual `_r`, and route `POL` through a colourblind-aware helper (`+` blue `#4AA3DF`, `−` vermilion `#E66100` in CB mode).

#### P2-4: `TalismanPouchRow`, `GuardInspector`, and Custom Guard polish & functional edge cases
- **Locations:** `src/ui/windows/character_window.gd:2511-2512, 2627, 2645, 2671, 2689, 2837-2847, 3026-3126`
- **Observed:**
  1. **Tight slot button padding (`:2627, :2671`):** `SlottedTalisman_*` and `SlottedPhuBao` use `6 px` horizontal margin vs `10 px` in `_style_combat_button`, making long names like `"Thanh Long Kiếm Phù Bảo · 2/3"` feel cramped.
  2. **Empty slot visual grammar (`:2645, :2689`):** `EmptyTalismanSlot_*` and `EmptyPhuBaoSlot` use solid borders (`#7A6342`) rather than Art Bible §7.12's dashed brass line, and have no hover tooltip explaining how to slot a talisman.
  3. **Hollow `GuardInspectorToggle` bar (`:2837-2847`):** Spans ~1100 px at 1080p with left-aligned text and ~900 px of blank dark wood. Adding a right-aligned summary (e.g., `"1 talisman · 1 Phù Bảo"`) improves balance and scannability.
  4. **Right-column vertical bloat (`:2511-2512`):** `_build_pouch_assign_cards()` appends owned combat talisman & Phù Bảo cards beneath `YOUR ARTS` inside `FormationStage`. Once a player owns 2–4 combat talismans, the right column grows +200–300 px taller than `Collection` and `Board`, creating a large dark void under the left/center columns. Consider moving pouch assignment cards into the collapsible `Guard & Phù Bảo Inspector` or giving `YOUR ARTS` a bounded scroll/flow section.
  5. **Custom Guard editor accessibility & range bug (`:3026-3119`):** `CustomGuardPred{1,2}{Read,Op,Val}` lack `accessibility_name`, and `SpinBox` (`v1`, `v2`) hardcodes `0..100, step 5` even for `own.cleansable` (`1..10, step 1`) and `fight.time` (`0..60, step 2`), with no `item_selected` handler to update `SpinBox` min/max/step/suffix (`%` vs `s`) when the player changes the read dropdown.
  6. **Minor §4 note (`:3124`):** `ApplyCustomGuardBtn` uses `CommitButton` (cinnabar), whereas Art Bible §4 reserves cinnabar buttons for *End turn* and *event choices*; switching to an accented wood/brass button (`_style_combat_button(..., true)`) keeps §4 strictly uniform.

---

## WCAG 2.1 Contrast Audit Summary (Verified Programmatically)

| Surface / Pair | Hex / RGB | Ratio | Threshold | Status |
|---|---|---:|---:|---|
| Button normal text / bg | `#E8DFC8` / `#231710` | 13.17:1 | >= 4.5:1 | PASS |
| Button accent text / bg | `#F4E5C0` / `#342215` | 12.14:1 | >= 4.5:1 | PASS |
| Button disabled text / bg | `#A89A82` / `#1C130D` | 6.63:1 | >= 4.5:1 | PASS |
| Xuan tile `TileLabel` / `ArtWhere` | `#5A4E3E` / `#EFE9D8` | 6.68:1 | >= 4.5:1 | PASS |
| Xuan tile `TileValue` / `ArtName` | `#1E1812` / `#EFE9D8` | 14.50:1 | >= 4.5:1 | PASS |
| Xuan tile `TileNote` | `#4E4234` / `#EFE9D8` | 8.04:1 | >= 4.5:1 | PASS |
| Lay fuel short warning | `#6E4600` / `#EFE9D8` | 6.82:1 | >= 4.5:1 | PASS |
| `PhuBaoGuardWarning` | `#6E4600` / `#F2E4C4` | 6.57:1 | >= 4.5:1 | PASS |
| `PhuBaoRiskDisclosure` | `#4A2F00` / `#F2E4C4` | 9.82:1 | >= 4.5:1 | PASS |
| Combat group `RowLabel` | `#5E4316` / `#E3D4AE` | 6.24:1 | >= 4.5:1 | PASS |
| FormationCard disabled sub | `#8E816C` / `#1A110C` | 4.88:1 | >= 4.5:1 | PASS |
| Board feed pill open / closed (0.78a) | `(0.84,0.95,1.0)` / `#17110D` | 16.04:1 / 10.01:1 | >= 4.5:1 | PASS |
| Board polarity pips `+` / `−` / `?` / closed | `#0B0D10` on pip fill | 8.63 / 5.32 / 8.11 / 6.34:1 | >= 4.5:1 | PASS |
| Board lock label `L<n>` | `(0.9,0.84,0.66)` / `#0B0D10` | 13.48:1 | >= 4.5:1 | PASS |
| **Focus ring on parchment inset** (`LayToggle`, `GuardInspectorToggle`) | `#E8D9B5` / `#E3D4AE` | **1.05:1** | >= 3.0:1 | **FAIL (P1-1)** |
| **Focus ring on Xuan card/panel** (`_art_card`, `GuardInspectorPanel`) | `#E8D9B5` / `#EFE9D8` | **1.15:1** | >= 3.0:1 | **FAIL (P1-1)** |
| **`_art_card` `can_place` border** | `#C9A25A` / `#EFE9D8` | **1.97:1** | >= 3.0:1 | **FAIL (P1-2)** |
| **Xuan tile border** | `#A58A5D` / `#E3D4AE` & `#EFE9D8` | **2.24:1 / 2.71:1** | >= 3.0:1 | **FAIL (P2-2)** |
| **Closed node outer bezel** | `#5C534A` / `#140E0B` | **2.54:1** | >= 3.0:1 | **FAIL (P2-2)** |
| **Closed feed plate border** | `FEED @ 0.34a` / `#140E0B` | **2.22:1** | >= 3.0:1 | **FAIL (P2-2)** |

---

## Recommended Fix Order

1. **Fix `FormationBoard` feed label layout & closed-link crowding (P0-1)** + **prevent closed node selection (P1-3)** + **upgrade selection halo & offset focus ring (P1-2)** + **clamp 32 px hit targets (P2-3)** in `src/ui/formations/formation_board.gd`.
2. **Fix 720p compact layout clipping (P0-2)** so the entire board fits above `y=622` at 1280×720.
3. **Replace all 9 opaque focus overrides with `RosewoodTheme.focus_ring(...)` (P1-1)**, add tile focus rings + `Esc`/`Delete` + focus restoration (P1-4), upgrade `_art_card` `"place here"` state (P1-2), remove raw emojis `🔒`/`⚠` (P1-6), and polish `LayToggle` (P1-5) in `src/ui/windows/character_window.gd` and `src/ui/windows/illustrated.gd`.
4. **Polish pass (P2-1..P2-4):** Tabular Literata on `TileValue`, darker Xuan borders (`#7A5C38`), Custom Guard `SpinBox` dynamic bounds & `accessibility_name`, and `TalismanPouchRow` / `GuardInspectorToggle` refinements.
5. **Re-capture verification screenshots** at 1920×1080 (default, node selected, focused control, Guard Inspector open) and 1280×720 (unscrolled) plus a 9-node formation check.
