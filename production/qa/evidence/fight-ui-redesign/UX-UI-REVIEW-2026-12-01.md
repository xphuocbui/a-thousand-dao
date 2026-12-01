# Independent UX/UI & Art Direction Review — FightScreen Visual Overhaul

- **Date:** 2026-12-01
- **Reviewers:** Independent Senior UX Designer + Art Director
- **Scope:** FightScreen visual redesign (`fight_slot.gd`, `fight_screen.gd`, `fight_log_view.gd`, `fight_stat_bar.gd`, `formation_board.gd`, plus `fight_chip.gd`, `rosewood_theme.gd`, `ui_hud.json` for theme/config verification)
- **Specs Audited Against:** `design/ux/fight-screen.md`, `design/art/art-bible.md` (§§4 & 7)
- **Screenshots Audited:**
  - **AFTER (Live):** `fight_1080_mid.png`, `fight_1080_end.png`, `fight_1080_result.png`, `fight_720_end.png`
  - **BASELINES:** `pass10-verify/fight_1080.png` (BEFORE), Claude artifact replay reference, `prototypes/ui-mood/out/r5-fight-b2-l.png` (Approved Rosewood B2 mockup)

---

## Overall Verdict: **NEEDS REVISION**

The redesign is a **substantial visual and structural leap forward** over the BEFORE screenshot—the column proportions, full-brightness painted icons, recessed stat bar troughs, and editorial 2-column Fight Log transform the screen from a beige-heavy greybox into something close to the approved Rosewood B2 mockup and the Claude artifact's scannability.

However, pixel-level inspection and exact WCAG 2.1 math surface **4 objective P0 (Blocking) issues** that must be fixed before sign-off:
1. **Z-order bug clipping formation polarity pips** (`+`/`−`/`?`) in half on every occupied node in both standard and colourblind modes.
2. **One explicit Art Bible §4 ban violation** (`#84191B` on dark wood in `CALLOUT_HIT_BORDER`) plus **6 WCAG 2.1 AA text contrast failures** (log timestamps, `"none"` placeholders, dimmed inactive filter chips, colourblind overload text, and un-outlined Health/Ward/Body stat bar text).
3. **Stripped or invisible keyboard focus rings** on `DiagramToggle`, `PhuBaoSafetyLatchBtn`, empty `FormationBoard` nodes, and unselected `FightLogView`.
4. **Hit targets below the `32 × 32 px` floor** on log filter chips (`24 px`), `Summary`/`Full` (`26 px`), `Diagram: On` (`22 px`), fallback `FightChip` pills (`28 px`), and `CompanionOverflow` (`~22 px`).

All 4 P0s are localized, low-risk fixes; no architectural rethink is required.

---

## A. Visual Hierarchy & Proportions (1080p & 720p)

### 1. Before vs. After vs. Baselines

| Metric / Region | BEFORE (`fight_1080.png`) | AFTER (`fight_1080_mid/end.png`) | AFTER (`fight_1080_result.png`) | AFTER (`fight_720_end.png`) | Target Baselines (`r5-fight-b2-l.png` / Claude Artifact) |
|---|---|---|---|---|---|
| **FormationBoard height (L / R)** | ~148 px / 146 px | **429 px / 429 px** (`2.9×` gain) | **397 px / 429 px** (`-32 px` drift!) | **184 px / 184 px** | Dominant central focal area (`r5-fight-b2-l.png`) |
| **Lower tray heights (R1 / R2 / R3)** | L: 153 / 154 / 154 px; R: 164 / 164 / 164 px | **74 / 66 / 66 px** (both sides) | L: 74 / 66 / 66 px (**shifted `-32 px` up**); R: 74 / 66 / 66 px | **50 / 42 / 48 px** (both sides) | Compact trays seated cleanly below board |
| **Left vs. Right Tray ΔY** | `0 / -11 / -21 px` | **`0 / 0 / 0 px`** (exact mirror) | **`-32 / -32 / -32 px`** (broken by `DOWN`) | **`0 / 0 / 0 px`** (exact mirror) | `0 px` symmetry across all states |
| **Fight Log scannability** | Flat wall of coloured prose | 2-col `#EFE9D8` inset, right-aligned time, 2 px accent stripe, bold art names, muted verbs | Framed `#E3D5B7` result callout + 3 px cinnabar stripe | Wraps cleanly; scrollbar crisp; filter chips wrap to 2 rows | Matches Claude artifact editorial hierarchy inside Rosewood chrome |
| **Header free space (720p)** | — | — | `"Knockout: you lost"` = 159 px wide | **393 px** free between `Diagram: On` (`x=691`) and `Foe:` (`x=1084`) | Fits ending text at 720p (~234 px spare) |

**What excels:**
- Compacting `LowerTrays` from ~485 px of empty beige parchment down to `214 px` (1080p) / `148 px` (720p) fixes the single worst visual flaw of the BEFORE build. The eye now reads **Portrait → Bars → FormationBoard → Compact Trays**, matching `design/ux/fight-screen.md` Information Hierarchy.
- The dedicated `CalloutLane` (`fight_screen.gd:2085-2089`, `26 px` / `24 px`) cleanly separates `Hit −151` and `Blocked` from both the Health bar and the roots line.
- The 2-column Fight Log (`fight_log_view.gd:65-104`) successfully brings the Claude artifact's scannable rhythm (time column + vertical side bar + ink/bold/red hierarchy) into the Rosewood parchment palette.

### 2. Column Symmetry & Layout Defects
- **`[P1-1]` `DOWN` Pill Shifts Entire Left Column Trays Up by `-32 px` at Fight End (`fight_1080_result.png`):**
  - **Evidence:** Pixel scan of `fight_1080_result.png`: Left trays sit at `y = 742..959` while Right trays sit at `y = 774..991` (exact **`-32 px`** offset on all three rows), shrinking Left `FormationBoard` from `429 px` to `397 px`.
  - **Root cause:** `down_row` (`fight_screen.gd:2336-2358`) is appended inside `LowerTrays` (`box = rows`) and toggled visible at `fight_screen.gd:1072-1073`. Because `FormationBoard` absorbs height changes via `SIZE_EXPAND_FILL`, showing `DownPill` pushes all three left trays up and breaks mirror symmetry at the exact moment the fight ends.
  - **Fix:** Anchor `DownPill` over the bottom of the portrait medallion (zero layout height cost; also matches `fight-screen.md:184`: *"Portrait greys; 'Down' chip"*) or dock it inside `CalloutLane` / beside the fighter's name.
- **`[P1-2]` `STATUS` Tray Starved at `1280×720` (`fight_720_end.png`):**
  - **Evidence:** Pixel scan of `fight_720_end.png` Row 3 (`y = 605`): `KeyNumbers` occupies 4 cards × `60–62 px` + gaps = **`257 px`** out of the `~398 px` inner column width (`fight_screen.gd:2333`), leaving `STATUS` only **`123 px` total** (`76 px` label + `8 px` separation = **`~30–40 px` for chips**). On the right column of `fight_720_end.png`, a single `32 px` status icon barely fits; a 2nd status chip or any un-iconed `FightChip` fallback pill (`pb_windup`, `64–152 px` wide) will force row wrapping (breaking L/R symmetry) or horizontal overflow.
  - **Fix:** On short screens (`_is_short_screen()`), reduce `KeyNumbers` card `custom_minimum_size.x` from `62` to `50–52 px` (recovers `+40–48 px` for `STATUS`) or stack the `STATUS` title above its chip flow even in compact mode.

### 3. FormationBoard Proportions, Sizing & Feed Labels
- **Node sizing:** At 1080p, rendered nodes measure `~60 px` diameter (`node_px = 30.0`); at 720p, `~42 px` diameter (`node_px = 21.0`, comfortably above the `32 px` floor).
- **`[P2-2]` Config vs. Code Mismatch:** `assets/data/ui_hud.json:396-397` still declares `"formation_node_px": 20` and `"formation_node_px_short": 16`, which `fight_screen.gd:2143` silently overrides via `maxf(30.0, ...)` and `maxf(21.0, ...)`. Sync `ui_hud.json` to `30`/`21` and drop the hardcoded floor clamp so designers can actually tune node size from JSON.
- **`[P2-4]` Sparse Plain-Row Empty Space at 1080p:** On the right column of `fight_1080_mid/end/result.png`, the `629 × 429 px` obsidian board leaves ~165 px of empty void above and below the 3-node Plain Row (~85% empty area). While the vertical room is needed for tall multi-ring formations (e.g., Five Phases), bumping 1080p `node_px` to `34–36 px` (closer to `r5-fight-b2-l.png`) would give sparse boards stronger visual presence.
- **Feed labels:** Collision avoidance (`formation_board.gd:361-405`) works very well. At 1080p, `0.8s`, `0.8s L2`, `0.8s L3` sit cleanly off nodes on `#17110D` micro-plates (`16.07:1` contrast). At 720p (`tight` mode, `formation_board.gd:290`), dropping `L2`/`L3` keeps all three `0.8s` badges collision-free.

### 4. `Diagram: Off` (Classic Box Mode) Code Path Audit
- **Code audited:** `fight_screen.gd:2177-2201` & `2360-2365`.
- **What works:** Displays `FORMATION · <name>` heading, renders an `ARTS` parchment tray (`CombatArtsSection`) with `48 × 48 px` `FightSlot` box icons (`frame = "art"`), rectangular perimeter cooldown sweep (`_draw_rect_progress`), ready dot, step/empowered/Qi-shortfall badges with zero corner collisions, and falls back to an empty dashed slot when `arts` is empty.
- **`[P1-6]` Symmetry Drift in `Diagram: Off` Mode:** `ClassicModeSpacer` (`SIZE_EXPAND_FILL`, `fight_screen.gd:2360-2365`) is appended *after* `LowerTrays`. Consequently, trays pack from the top; whenever Side A and Side B differ in upper height (e.g., one side has a `Ward shield` or `Body shield` bar, or wraps `ARTS` onto 2 rows at 720p), **all three lower tray rows misalign left-to-right**. Moving `ClassicModeSpacer` *between* `CombatArtsSection` and `LowerTrays` pins `LowerTrays` cleanly to the bottom on both sides, matching `Diagram: On`.

---

## B. Art Clarity, Brightness & Readability

1. **Painted Art Brightness (PASS — Major Win):**
   - Verified in both code (`fight_slot.gd:83-84, 146-147`) and 1:1 crops of `fight_1080_mid.png` (charging), `fight_1080_end.png` (Qi-starved), and `fight_720_end.png`: painted art renders at **100% full brightness** with zero muddy dark veil. Quick Draw Cut's golden sword burst and Khâu Phục Linh's three Wood/Wind/Metal arts read crisply at both 1080p and 720p.
2. **`[P0-1]` Occupied Formation Node Clips Polarity `+`/`−`/`?` Pip in Half (CRITICAL VISUAL DEFECT):**
   - **Evidence:** Visible in `fight_1080_mid.png`, `fight_1080_end.png`, `fight_1080_result.png`, and `fight_720_end.png` on Node 2 (Quick Draw Cut). Compare Node 1 (empty, full circular green `+` pip) vs. Node 2 (occupied): the circular `FightSlot` icon, ivory cooldown arc, and blue unaffordable ring **paint directly over the lower-left half of the green `+` disc and slice through the `+` glyph itself**.
   - **Root cause:** `FormationBoard._draw()` (`formation_board.gd:339-349`) draws polarity pips on the parent `CanvasItem` *before* child `FightSlot`s attached via `board.attach()` (`formation_board.gd:80-84`) render. Worse, `FormationCbOverlay` (`fight_screen.gd:2153`) is added *before* the `board.attach()` loop (`fight_screen.gd:2162-2175`), so **colourblind polarity pips and rings are also buried beneath attached `FightSlot`s**!
   - **Fix:** Move polarity pip rendering onto a dedicated top-layer child `Control` inside `FormationBoard` (always kept last via `move_child(..., get_child_count() - 1)` inside `attach()`), and call `board.move_child(cb_overlay, board.get_child_count() - 1)` after attaching slots (or fold colourblind polarity colours directly into `FormationBoard`).
3. **`[P1-4]` Cooldown Sweep Ring Readability Against Bright Art Edges:**
   - In `fight_1080_mid.png` (Node 2, ~15% charged), `COOLDOWN_RING` (`#F4EEDB`) draws at `rad - 1.5` (`fight_slot.gd:149-152`) directly over the outer edge of `art_r = rad - 1.5`. Where the painted art is bright gold/white (Metal, Light, Fire cores), the ivory arc loses edge contrast because `COOLDOWN_TRACK_NODE` is translucent ivory (`alpha 0.18`) rather than dark obsidian.
   - **Fix:** Draw a `4.5 px` `#0B0D10` (90% alpha) track groove beneath the cooldown arc, or inset `art_r` to `rad - 3.0` so the ring rides cleanly inside the obsidian collar channel.
4. **Qi-Shortfall Droplet & Ready Dot:**
   - The bottom-left Qi-shortfall plate (`14 × 14 px`, `#0B0D10`, cool-slate border `#7A98B8`, blue droplet `#5C9CE6` + glint `#D6EBFF`, `fight_slot.gd:213-227`) reads clearly at both 1080p and 720p in `fight_1080_end.png` and `fight_720_end.png`.
   - Ready dot (`3 px` ivory circle + `1 px` obsidian edge at 45°, `fight_slot.gd:153-155, 173-175`) is clean and subtle on affordable ready nodes.
5. **`FightChip`, Talisman Tiles, Empty Recesses & Portrait Medallions:**
   - **Portraits:** `120 px` (1080p) / `72 px` (720p) brass-rimmed round medallions (`fight_screen.gd:2056-2060`) look rich and match `r5-fight-b2-l.png`.
   - **`FightChip`:** Iconed chips (`15`, `16`, `1` in `fight_1080_end.png` and `fight_720_end.png`) have crisp `#0B0D10` count plates, solid green / dashed red halos, and `↑`/`↓` pips.
   - **Talisman grammar (`fight_slot.gd:87-105, 282-347`):** Correctly implements `kim_cuong` (`#BFB39A` chamfered double frame + stacked-bar shield badge), `than_hanh` (`#B08D57` + top-left diamond), *Phù Bảo* interior-only monochrome hanging banner + embossed crest (zero cinnabar, zero border protrusion), and `11 px` tabular corner numerals on `#0B0D10` plates (zero `● ● ○` pips). *Note (`[P2-6]`):* `_draw_node()` does not yet render talisman/Phù Bảo visuals or `corner_numeral` if a talisman is ever placed inside a formation node.
   - **Empty slots (`fight_slot.gd:65-81`):** Recessed `#CDBA8E` square with inner bevel looks tactile on `#ECE5D3` trays, though the dashed gilt border (`#5E4316` at 70% alpha) measures `2.83:1` on `#CDBA8E` (`[P2-5]`; 100% alpha `#5E4316` lifts it to `4.81:1`).

---

## C. Color Harmony & Art Bible §4 / WCAG 2.1 Contrast Audit

All ratios below were computed directly with `python -I` using the exact sRGB relative luminance formula from WCAG 2.1 (with alpha compositing where translucent layers are drawn). Thresholds: **Body/small text ≥ 4.5:1**, **Large text (≥ 18 pt / 24 px, or ≥ 14 pt / 18.67 px bold) & Non-text UI ≥ 3.0:1**.

### Full Measured Contrast Table

| Element & Code Location | Foreground | Background (Effective) | Ratio | Status |
|---|---|---|---|---|
| **Fight Log (`#EFE9D8` inset)** | | | | |
| Log timestamp (`fight_log_view.gd:11`) | `#7A6B58` | `#EFE9D8` | **4.25:1** | **FAIL AA** (`< 4.5:1`) — `[P0-2]` |
| Log expand caret `▸`/`▾` (`fight_screen.gd:1662`) | `#7A6B58` | `#EFE9D8` | **4.25:1** | **FAIL AA** (`< 4.5:1`) — `[P0-2]` |
| Log body ink (`fight_screen.gd:1613`) | `#2B2118` | `#EFE9D8` | **12.99:1** | PASS AAA |
| Log bold art name (`fight_screen.gd:1471`) | `#1E1710` | `#EFE9D8` | **14.61:1** | PASS AAA |
| Log muted verbs (`fight_screen.gd:60, 1480`) | `#5A4E40` | `#EFE9D8` | **6.66:1** | PASS AA |
| Log Side A indigo (`ui_hud.json:671`) | `#284177` | `#EFE9D8` | **8.20:1** | PASS AAA |
| Log Side B sienna (`ui_hud.json:672`) | `#7A300C` | `#EFE9D8` | **7.68:1** | PASS AAA |
| Log Side A CB (`fight_screen.gd:53`) | `#1B5A8C` | `#EFE9D8` | **6.00:1** | PASS AA |
| Log Side B CB (`fight_screen.gd:54`) | `#B34700` | `#EFE9D8` | **4.54:1** | PASS AA |
| Log accent stripe A / B (`fight_screen.gd:62-63`) | `#284177` / `#8C3318` | `#EFE9D8` | **8.20:1 / 6.66:1** | PASS |
| Log damage normal / CB (`fight_screen.gd:1475`) | `#8C2318` / `#A34000` | `#EFE9D8` | **7.31:1 / 5.26:1** | PASS AA |
| Log heal/buff normal / CB (`fight_screen.gd:1475, 1532`) | `#1E6B3A` / `#1B5A8C` | `#EFE9D8` | **5.38:1 / 6.00:1** | PASS AA |
| Log empower `◆` (`fight_screen.gd:1523`) | `#8A5A10` | `#EFE9D8` | **4.88:1** | PASS AA |
| Log step / bank (`fight_screen.gd:1521, 1544`) | `#6E4600` | `#EFE9D8` | **6.82:1** | PASS AA |
| Log feed `−s` / qi drain (`fight_screen.gd:1528, 1512`) | `#245C8C` / `#1F5498` | `#EFE9D8` | **5.80:1 / 6.23:1** | PASS AA |
| Log cull / down (`fight_screen.gd:1546, 1548`) | `#84191B` | `#EFE9D8` | **8.11:1** | PASS AAA |
| Log diamond `◈` (`fight_screen.gd:1504`) | `#7A6240` | `#EFE9D8` | **4.75:1** | PASS AA |
| Log Full-mode pipe `│` (`fight_screen.gd:1599`) | `#9A8B74` | `#EFE9D8` | **2.74:1** | **FAIL UI** (`< 3.0:1`) — `[P2-5]` |
| Log overload CB (`fight_screen.gd:1550, 1636`) | `#D55E00` | `#EFE9D8` | **3.19:1** | **FAIL AA** (`< 4.5:1`) — `[P0-2]` |
| **Result & Blind Callouts** | | | | |
| Result headline (`fight_screen.gd:1488`, `fight_log_view.gd:12`) | `#7A1618` | `#E3D5B7` @ 72% over `#EFE9D8` (solid `#E3D5B7`) | **7.79:1** (`7.40:1`) | PASS AAA |
| Result body tail (`fight_screen.gd:1488`) | `#2B2118` | `#E3D5B7` @ 72% over `#EFE9D8` (solid `#E3D5B7`) | **11.42:1** (`10.85:1`) | PASS AAA |
| Result box border (`fight_log_view.gd:13`) | `#B08D57` @ 45% | `#EFE9D8` | **1.47:1** | Decorative (`[P2-5]`; 3 px `#84191B` left bar carries `8.11:1`) |
| Blind notice (`fight_screen.gd:1634`) | `#5C3B00` | `#E6D7B6` @ 65% over `#EFE9D8` | **7.51:1** | PASS AAA |
| **Filter Chips & Mode Switch** | | | | |
| Active filter chip text (`fight_screen.gd:1824, 1840`) | `#F4EEDB` | `#4A3828` | **9.59:1** | PASS AAA |
| Active Summary/Full mode text (`fight_screen.gd:1840`) | `#F4EEDB` | `#5E4316` | **7.90:1** | PASS AAA |
| Inactive mode button (`Full`) (`fight_screen.gd:1823, 1838`) | `#5C4D3C` | `#E6DEC8` (100% α) | **6.06:1** | PASS AA |
| **Inactive filter chip (toggled OFF)** (`fight_screen.gd:1855`) | `#5C4D3C` @ 72% | `#E6DEC8` @ 72% over `#E3D4AE` | **3.36:1** | **FAIL AA** (`< 4.5:1`) — `[P0-2]` |
| Inactive filter chip border (`fight_screen.gd:1839`) | `rgba(122,97,64,0.38)` | `#E3D4AE` | **1.58:1** | **FAIL UI** (`< 3.0:1`) — `[P0-2]` |
| Active filter chip border (`fight_screen.gd:1825, 1841`) | `#B08D57` | `#4A3828` (vs `#E3D4AE`) | **3.60:1** (`2.10:1`) | PASS internal (`#4A3828` fill vs `#E3D4AE` is `6.37:1`) |
| **Trays & KeyNumbers (`#ECE5D3`)** | | | | |
| Empty tray `"none"` (`fight_screen.gd:61, 2611`) | `#7A6B58` | `#ECE5D3` | **4.11:1** | **FAIL AA** (`< 4.5:1`) — `[P0-2]` |
| Tray `RowLabel` gilt (`rosewood_theme.gd:167`) | `#5E4316` | `#ECE5D3` | **7.30:1** | PASS AAA |
| Tray CB BUFFS / DEBUFFS titles (`fight_screen.gd:2811, 2822`) | `#2B7BBA` / `#D55E00` (-25%) | `#ECE5D3` | **5.61:1 / 4.95:1** | PASS AA |
| KeyNumbers label (`fight_screen.gd:2324`) | `#7A6240` | `#ECE5D3` | **4.58:1** | PASS AA (barely, `+0.08`; 12 px `[P2-3]`) |
| KeyNumbers value (`fight_screen.gd:2329`) | `#231A12` | `#ECE5D3` | **13.61:1** | PASS AAA |
| **Stat Bars (`fight_stat_bar.gd`)** | | | | |
| Health text on fill / top gloss (`fight_stat_bar.gd:53-54, 82`) | `#E8D9B5` | `#C04040` / gloss | **3.71:1 / 2.94:1** | **FAIL AA** without 2 px outline — `[P0-2]` |
| Health text on CB fill (`fight_screen.gd:2791`) | `#E8D9B5` | `#D55E00` | **2.77:1** | **FAIL AA** without 2 px outline — `[P0-2]` |
| Health text on empty trough (`fight_stat_bar.gd:25`) | `#E8D9B5` | `#18110C` | **13.36:1** | PASS AAA |
| Linh lực text on fill / gloss / trough (`fight_screen.gd:55, 2706`) | `#F8F4EC` (+2 px `#140D08`) | `#1F5498` / gloss / `#18110C` | **6.89:1 / 4.90:1 / 17.03:1** | PASS AA/AAA |
| Ward shield text on fill (`fight_screen.gd:2107`) | `#E8D9B5` | `#7AB8D8` | **1.55:1** | **FAIL AA** without 2 px outline — `[P0-2]` |
| Body shield text on fill (`fight_screen.gd:2096`) | `#E8D9B5` | `#B08A5A` | **2.27:1** | **FAIL AA** without 2 px outline — `[P0-2]` |
| **FormationBoard, Callouts & Controls** | | | | |
| Callout Hit border (`fight_screen.gd:46`) — **ART BIBLE §4** | **`#84191B`** | `#2A1A12` wood / `#1A0F0A` bg | **1.70:1 / 1.91:1** | **ART BIBLE §4 BAN VIOLATION** — `[P0-2]` |
| Callout Blocked / Hit text (`fight_screen.gd:44, 1992`) | `#E8D9B5` / `#BFB39A`+18% | `#1A0F0A` | **13.45:1 / 10.50:1** | PASS AAA |
| Polarity `+` / `?` / `−` pip text (`formation_board.gd:30, 349`) | `#FFFAEB` | green / blue / red | **2.16:1 / 2.33:1 / 3.51:1** | **FAIL (`+`, `?` < 3:1)** — `[P0-1]` |
| Feed label text (`formation_board.gd:405`) | `#D6F2FF` | `#17110D` | **16.07:1** | PASS AAA |
| `DOWN` pill normal / CB (`fight_screen.gd:2342, 2828`) | `#E8D9B5` | `#84191B` / `#D55E00`(-15%) | **7.03:1 / 3.65:1** | PASS (Normal AAA; CB large-text only) |
| `Diagram: On` / `Diagram: Off` (`fight_screen.gd:893, 908`) | `#E8D9B5` / `#B8A583` | `#3A2518` / `#1A0F0A` | **10.31:1 / 7.83:1** | PASS AAA |
| Log / Formation focus ring (`ui_hud.json:665`, `fight_slot.gd:162`) | `#84191B` / `#F2E6BF` | `#EFE9D8` / `#140E0B` | **8.11:1 / 15.25:1** | PASS AAA |

### Art Bible §4 Ban Verification
- **No brass `#C9A25A` text on parchment (`#E3D4AE`–`#D8C7A0` / `#ECE5D3` / `#EFE9D8`):** **PASS** (zero instances found; parchment titles use gilt `#5E4316` or `#7A6240`).
- **No dark cinnabar `#84191B` on dark wood (`#2A1A12`–`#40291B`):** **FAIL (1 violation)** — `CALLOUT_HIT_BORDER := Color("#84191B")` at `fight_screen.gd:46` (used at `fight_screen.gd:1994`) draws dark cinnabar directly on dark rosewood (`1.70:1`). Replace with light cinnabar `#E88A78` (`6.64:1` on wood, `art-bible.md:209`). *(Note: `DownPill` uses `#84191B` as a cinnabar seal plaque background with `#E8D9B5` bone text at `7.03:1` and `#C9A25A` brass border, which complies with Art Bible §4 commit/seal plaque rules.)*

---

## D. Accessibility & Interaction Compliance

| Requirement (`fight-screen.md` / WCAG 2.1) | Audit Result | Evidence / Exact Code Citation |
|---|---|---|
| **Colourblind mode (Okabe-Ito swaps)** | **PARTIAL (`[P0-1]`, `[P0-2]`, `[P1-5]`)** | Bars, headers, tray titles, and most log colours swap well. **Gaps:** (1) `FormationCbOverlay` is buried under `FightSlot` (`fight_screen.gd:2153` vs `2171`); (2) `overload` uses `#D55E00` on `#EFE9D8` (`3.19:1`, `fight_screen.gd:1550, 1636`); (3) `"cleanse"` hardcodes green `#1E6B3A` and `"status"`/`"cull"`/`"down"` hardcode red (`fight_screen.gd:1535-1548`); (4) `FightChip` fallback pill paints green/red `↑`/`↓` underneath `_draw_chip_cb_overlay` (`fight_chip.gd:94-99`, `fight_screen.gd:2734`). |
| **Reduced-motion & `<= 3 flashes/s` cap** | **FAIL (`[P1-3]`)** | Companion strip honours both (`fight_screen.gd:1103-1108`), and Blood-Essence float freezes (`fight_screen.gd:1964`). **Missed:** `slot.flash` (`fight_screen.gd:1024`) ignores `_effective_reduced_motion()` AND bypasses `_try_consume_flash_slot()`; damage callout `rise` (`fight_screen.gd:1936`) omits `or _effective_reduced_motion()`; feed link lines (`fight_screen.gd:1972-1984`) ignore reduced motion. |
| **Keyboard focus rings (`>= 3:1`)** | **FAIL (`[P0-3]`)** | `Play`/playback buttons and filter chips keep Rosewood's crisp double focus ring (`crop_720_end_trays.png`). **Broken:** `_diagram_toggle` (`fight_screen.gd:904-905`) and `PhuBaoSafetyLatchBtn` (`fight_screen.gd:731-732`) overwrite `&"focus"` with normal stylebox; `FormationBoard` `Node_N` buttons (`formation_board.gd:109-111`) set `StyleBoxEmpty` for `&"focus"` (zero ring on empty/closed nodes, plus duplicate Tab stop on occupied nodes); `FightLogView` (`fight_log_view.gd:221-227`) shows zero focus ring when `_sel_id == ""`. |
| **Hit targets (`>= 32 × 32 px`)** | **FAIL (`[P0-4]`)** | Playback bar buttons (`~58 px` tall) and Formation nodes (`60 px` / `42 px`) pass. **Fail:** filter chips (`24 px` tall, `fight_screen.gd:1822-1837`), `Summary`/`Full` (`26 px` tall), `Diagram: On` (`22 px` tall, `fight_screen.gd:899-900`), fallback `FightChip` pills (`28 px` tall, `fight_chip.gd:52`), `CompanionOverflow` (`~22 px` tall, `fight_screen.gd:2463-2479`). |
| **NBSP & Wrapping / `+40%` L10n at 720p** | **PARTIAL (`[P1-2]`)** | Clock, pulse, time, formation `%`, Evade/Crit `%` all correctly use `\u00a0` NBSP (`fight_screen.gd:990-995, 2122, 2303`). **Gaps:** `FormationTitle` (`fight_screen.gd:2124, 2549`) lacks `AUTOWRAP_WORD_SMART` (`fight-screen.md:334` HIGH); `row_label_px = 76` (`fight_screen.gd:2595`) and `STATUS` (`123 px` wide at 720p) lack `+40%` expansion headroom. |
| **Typography floor (`16 / 14 px`, `11 px` badge exemption)** | **PARTIAL (`[P0-2]`, `[P2-3]`)** | Log body (`14 px`), names, and corner badges (`11 px`) are compliant. Non-exempt labels drop to `10–12 px` (`"none"` `11 px`, `KeyNumbers` label `12 px`, timestamps `12 px`, companion text `10–11 px`, narrow stat bars `12 px`). |

---

## E. Actionable Prioritized Findings & Concrete Fixes

### P0 — Blocking (Must Fix Before Sign-Off)

1. **`[P0-1]` Fix `FormationBoard` polarity pip Z-order clipping & pip glyph contrast**
   - **Files:** `src/ui/formations/formation_board.gd:80-84, 339-349`, `src/ui/fight/fight_screen.gd:2153, 2171`
   - **Fix:**
     - Render node polarity pips (`+`, `−`, `?`) on a dedicated top-most overlay `Control` inside `FormationBoard` (`mouse_filter = MOUSE_FILTER_IGNORE`), and re-raise it in `attach()` via `move_child(_pip_overlay, get_child_count() - 1)` so attached `FightSlot`s never clip the pip.
     - In `fight_screen.gd`, move `board.move_child(cb_overlay, board.get_child_count() - 1)` after the `for i in Array(info.arts).size():` attachment loop (line 2175) so colourblind rings/pips render above attached slots too.
     - Change polarity pip glyph ink (`formation_board.gd:349`) from `Color(1, 0.98, 0.92, a)` to dark obsidian `Color("#0B0D10", a)` on bright green `+` (`8.62:1`) and blue `?` (`8.02:1`), and keep white/obsidian with `>= 4.5:1` on red `−` (`#0B0D10` gives `5.32:1`).

2. **`[P0-2]` Fix Art Bible §4 violation & 6 WCAG 2.1 AA contrast failures**
   - **Files & Concrete Swaps (all contrast ratios verified with `python -I`):**
     - `src/ui/fight/fight_screen.gd:46`: Change `CALLOUT_HIT_BORDER` from `Color("#84191B")` (`1.70:1`, banned on wood) → **`Color("#E88A78")`** (`6.64:1` on `#2A1A12`, `7.47:1` on `#1A0F0A`).
     - `src/ui/fight/fight_log_view.gd:11` & `src/ui/fight/fight_screen.gd:1662`: Change `TIME_COLOR` / caret colour from `#7A6B58` (`4.25:1`) → **`#6A5C4A`** (`5.34:1` on `#EFE9D8`).
     - `src/ui/fight/fight_screen.gd:61, 2610`: Change `LOG_EMPTY_INK` from `#7A6B58` (`4.11:1`) → **`#685A48`** (`5.32:1` on `#ECE5D3`), and raise `"none"` `font_size` from `11` → **`13` or `14`**.
     - `src/ui/fight/fight_screen.gd:1823, 1839, 1853-1855`: Remove `b.modulate.a = 0.72` in `_dim_off()`; set inactive chip ink to **`#4A3D2F`** (`7.82:1` on `#E6DEC8`) and `off_edge` to **`Color("#7A5C38")`** (`4.19:1` on `#E3D4AE`).
     - `src/ui/fight/fight_screen.gd:1550, 1636`: Change colourblind overload log colour from `CB_DEBUFF` (`#D55E00`, `3.19:1`) → **`Color("#8F3500")`** (`6.47:1` on `#EFE9D8`, matching `RosewoodTheme.SEMANTIC_BAD_PAPER_CB`).
     - `src/ui/fight/fight_stat_bar.gd:81-83` & `src/ui/fight/fight_screen.gd:2116-2117, 2696-2707`: Move `draw_string_outline(..., 2, Color("#140D08"))` + `#F8F4EC` text directly into `FightStatBar._draw()` so Health (`#C04040` / CB `#D55E00`), Ward (`#7AB8D8`), Body (`#B08A5A`), and Linh lực ALL achieve `>= 4.5:1` (`17.55:1` against outline halo), and remove the redundant `_draw_qi_outline` callback.

3. **`[P0-3]` Restore `>= 3:1` keyboard focus rings on all focusable controls**
   - **Files:** `src/ui/fight/fight_screen.gd:731-732, 904-905`, `src/ui/formations/formation_board.gd:109-111`, `src/ui/fight/fight_log_view.gd:221-227`
   - **Fix:**
     - Remove `&"focus"` from the override arrays at `fight_screen.gd:904` (`_diagram_toggle`) and `fight_screen.gd:731` (`PhuBaoSafetyLatchBtn`) so both inherit `RosewoodTheme.focus_ring()`.
     - In `FormationBoard`: (a) when an empty/closed `Node_N` button has focus (`b.has_focus()`), draw a `2 px` `#F2E6BF` focus ring around that node in `_draw()` (connect `b.focus_entered` / `focus_exited` to `queue_redraw`); (b) when `attach(n, slot)` places a focusable `FightSlot` over `Node_N`, set `node_button(n).focus_mode = Control.FOCUS_NONE` to eliminate duplicate Tab stops.
     - In `FightLogView._draw_selection()`: when `has_focus()` and `_sel_id == ""`, auto-select `_ids[0]` on `focus_entered` (or draw a `2 px` `_ring_color` border around the list viewport) so Tab focus is always visible.

4. **`[P0-4]` Meet the `>= 32 × 32 px` hit-target floor on interactive controls**
   - **Files:** `src/ui/fight/fight_screen.gd:892-900, 1826-1837, 2463-2479`, `src/ui/fight/fight_chip.gd:52`
   - **Fix:**
     - Set `custom_minimum_size.y = 32` (or adjust top/bottom `content_margin` to `5–6 px`) on `_diagram_toggle`, `_filter_button` (filter chips & `Summary`/`Full`), and `CompanionOverflow` (`Vector2(32, 32)`).
     - Change `FightChip.fit_size()` (`fight_chip.gd:52`) height floor from `maxf(26.0, float(base_px) - 4.0)` → **`maxf(32.0, float(base_px))`**.

---

### P1 — High-Impact Polish (Strongly Recommended)

1. **`[P1-1]` Eliminate `-32 px` column tray shift when `DOWN` appears (`fight_1080_result.png`)**
   - **File:** `src/ui/fight/fight_screen.gd:1071-1073, 2336-2358`
   - **Fix:** Overlay `DownPill` onto the bottom of the portrait medallion container (or place it inside `CalloutLane` / beside the fighter's name) instead of inside `LowerTrays`, keeping Left/Right trays aligned at `0 px` delta through fight end.
2. **`[P1-2]` Give `STATUS` breathing room at `1280×720` & enable `FormationTitle` wrapping**
   - **File:** `src/ui/fight/fight_screen.gd:2124, 2333, 2549-2556, 2595`
   - **Fix:** Add `l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART` on `FormationTitle` (`fight-screen.md:334`). On `_is_short_screen()`, reduce `KeyNumbers` card `custom_minimum_size.x` from `62` → `52` (or stack `STATUS` title above chips) so `STATUS` can hold 2+ chips or a `pb_windup` pill at 720p without overflowing.
3. **`[P1-3]` Honour Reduced Motion & Screen-Wide `3 flashes/s` Cap on Art Slots and Callouts**
   - **File:** `src/ui/fight/fight_screen.gd:1024, 1936, 1972-1984`
   - **Fix:** Gate `slot.flash` on `_effective_reduced_motion()` (steady rim highlight instead of pulsing flash) and `_try_consume_flash_slot()` for new fire timestamps; add `or _effective_reduced_motion()` to `rise` at line 1936; make feed link lines static (no alpha fade pulse) under reduced motion.
4. **`[P1-4]` Add dark obsidian backing groove behind `FightSlot._draw_node()` cooldown arc**
   - **File:** `src/ui/fight/fight_slot.gd:145-152`
   - **Fix:** Draw `draw_arc(c, rad - 1.5, 0.0, TAU, 48, Color("#0B0D10", 0.88), 4.5, true)` beneath `COOLDOWN_TRACK_NODE` and `COOLDOWN_RING` (or inset `art_r = rad - 2.8`) so partial cooldown sweeps remain crisp against bright yellow/white/gold painted icons.
5. **`[P1-5]` Complete Colourblind Swaps in Log BBCode & `FightChip` Fallback Pills**
   - **Files:** `src/ui/fight/fight_screen.gd:1535-1548, 2711-2735, 2828`, `src/ui/fight/fight_chip.gd:82-99`
   - **Fix:** Use `_colourblind` ternary colours on `"status"` (`#A34000`), `"cleanse"` (`#1B5A8C`), `"cull"`/`"down"` (`#8F3500`), darken CB `DownPill` bg to `CB_DEBUFF.darkened(0.35)` (`5.45:1`), and add a `var colourblind: bool` property on `FightChip` so fallback pills render clean Okabe-Ito `↑`/`↓` glyphs without underlying green/red fringe.
6. **`[P1-6]` Pin `LowerTrays` to bottom in `Diagram: Off` Classic Mode**
   - **File:** `src/ui/fight/fight_screen.gd:2203-2209, 2360-2365`
   - **Fix:** Insert `ClassicModeSpacer` *above* `LowerTrays` (right after `CombatArtsSection`) so lower trays stay symmetrically aligned across Side A and Side B even when upper bars or `ARTS` rows differ in height.

---

### P2 — Minor / Nice-to-Have

1. **`[P2-1]` Show active speed state on `1×` / `2×` / `4×` playback buttons** (`fight_screen.gd:347-349`): Convert speed buttons into a toggled `ButtonGroup` with pressed styling so active playback speed is visible at a glance.
2. **`[P2-2]` Sync `ui_hud.json` formation node sizes** (`assets/data/ui_hud.json:396-397`, `fight_screen.gd:2143`): Update `formation_node_px` / `formation_node_px_short` from `20`/`16` to `30`/`21` and remove hardcoded `maxf` clamps.
3. **`[P2-3]` Lift sub-14 px non-badge text sizes toward the Art Bible §7.11 floor**: `KeyNumbers` labels (`12 → 13–14 px`, `fight_screen.gd:2323`), log timestamps (`12 → 13–14 px`, `fight_log_view.gd:44`), header badges (`12 → 13–14 px`), companion tile text (`10–11 → 12–13 px`).
4. **`[P2-4]` Sparse Plain-Row node scale at 1080p**: Consider bumping 1080p `formation_node_px` to `34–36 px` so 3-node Plain Rows better fill the generous `629 × 429 px` dark board.
5. **`[P2-5]` Non-text hairline crispness**: Strengthen empty-slot dash to solid `#5E4316` (`4.81:1` on `#CDBA8E`, `rosewood_theme.gd:407`) and Full-mode log pipe `│` from `#9A8B74` (`2.74:1`) to `#786A56` (`4.34:1`, `fight_screen.gd:1599`).
6. **`[P2-6]` M1 & keyboard completeness follow-ups**: Add `talisman_kind`/`corner_numeral`/`unarmed`/`exhausted` rendering to `FightSlot._draw_node()`; enable keyboard focus on `FightChip` (`FOCUS_ALL` + focus ring); bind `KEY_L` for `Summary` ↔ `Full` log toggle (`fight-screen.md:210`).
