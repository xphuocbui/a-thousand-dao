# UX Spec: Rankings

> **Status**: **Approved 2026-11-30** (independent Round 2 /ux-review: 0 blockers; synced to M0/M1/M2 decisions)
> **Author**: Claude (`ux-designer` role)
> **Last Updated**: 2026-12-14 (synced Observer Mode stride-4 `Rank Δ` [`ui.rankings.col_change_observer`] change-column relabel & `snapshot_prev()` guard)
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial (`design/ux/hud.md` Platform Adaptation), touch None
> **Accessibility Tier**: Standard + Reduced Motion + AccessKit menu/panel screen-reader support (`design/accessibility-requirements.md`)
> **Template**: UX Spec (Phase 3A)
> **Related ADRs**: `ADR-0003`, `ADR-0005`, `ADR-0006`, `ADR-0010`, `ADR-0012`, `ADR-0013`, `ADR-0017`
> **GDDs read**: `design/gdd/power-rankings.md` (Rule 1 exclusions, Rule 9 ordering & Vấn Đỉnh Bảng, Rule 13 one-season lag & Formula J Observer stride-4 cadence, Rule 16a `cast_ratings.json`, Formulas E power number, Locked Ruling A4 Option B Hóa Thần scaling, UI Requirements incl. `Change` column), `design/gdd/observer-god-mode.md` (`#50` Rule 4 stride-4 ratings), `design/ux/hud.md` (element 33 rating box), `design/ux/observer-and-chronicle.md`
> **Built**: `src/ui/windows/rankings_window.gd` (`RankingsWindow`), `src/ui/windows/illustrated.gd`
> **Patterns used** (`design/ux/interaction-patterns.md`): `Side panel with history` (`ui_windows.json` `widths.rankings = 0.62`), `Sticky header and pinned action bar`, `Tab bar`, `Podium`, `Wood ground and parchment inset`, `Portrait frame and round medallion`, `Searchable list` (filtered-rows deviation below), `Link styles`, `Nested lockable tooltip`, `Breakdown`.
> **New pattern flagged for `interaction-patterns.md`**: **`Gap row`** (a focusable button row representing collapsed rank spans `"… ranks a–b: n people (show)"`; Enter or click expands them in place).

---

## Purpose & Player Need

*"Where do I stand, who is above me, and who is just within reach?"* Displays each realm's ranking by fight-based rating (`power-rankings.md` Rule 9), the player's highlighted place and rank movement (`Change` — per-season in Mortal Play, or stride-4 full-batch delta **`Rank Δ`** [`ui.rankings.col_change_observer`] in Observer Mode), and the **Vấn Đỉnh Bảng** (Summit-Asking List: Nguyên Anh and Hóa Thần combined). Strictly read-only: ratings move only via rated fights and update one season late (`Rule 13`, `ADR-0003`, `ADR-0017`).

---

## Player Context on Arrival

- **From Z1 Rating box (`hud.md` el. 33), Rankings button (Z2), or `K`**: Checking standing after a season whose fights shifted ratings, or scouting rivals before issuing a challenge.
- **From `CharacterWindow` C5 `[Rankings]`**: Comparing the cultivator's build rating against realm peers and the Vấn Đỉnh Bảng.
- **From `WindowHost` History (`Alt+←/→`)**: Returning to the rankings list after inspecting a ranked cultivator's `CharacterWindow`.

---

## Navigation Position

```text
Map Screen (HUD Z1–Z5 + Painted Continent Map — right 38% stays live)
  └── WindowHost (HUD Z6 Side Panel with History — widths.rankings = 0.62, history_max = 20)
        ├── RankingsWindow (kind: "rankings", subject: realm_or_top, width: 0.62)
        │     ├── Person Name Link (Podium or Table) ──► CharacterWindow (Z6, pushes 1 history step)
        │     └── C5 [Character] ──► CharacterWindow (player, Z6, pushes 1 history step)
        └── TooltipLayer (ADR-0005 — above Z6, Z7, and FullScreenHost; max depth 5; Wiki fallback)
```

A Z6 side panel hosted by `WindowHost` (`src/ui/windows/window_host.gd`) at **`62%` of layout width** (`ui_windows.json` `widths.rankings = 0.62`; `794 px` at `1280×720`, `1,190 px` at `1920×1080`). Opening any person's name link (from Podium or Table) or C5 `[Character]` replaces the Z6 panel and pushes **one standard `WindowHost` history step** (`history_max = 20`, so `Alt+←` / `<` returns cleanly to the exact tab and scroll position).

**`EscRouter` Precedence (when `RankingsWindow` holds focus)**:
1. If the `Ctrl+F` Search `LineEdit` holds focus or has active Vietnamese IME composition (`InputGuards.is_text_input_active()`): cancel IME composition / blur search (and clear active query if already blurred on a repeat action; `[Clear search]` button also clears immediately).
2. If `TooltipLayer` has an open tooltip chain: close top tooltip level (one level per press, returning focus to parent or source row).
3. Otherwise: close `RankingsWindow` and return focus to opener (`hud.md:850–853`).

---

## Entry & Exit Points

### Entry Table

| Trigger | Source | Opens At & Initial Focus |
|---|---|---|
| Z1 Rating box (`hud.md` el. 33), Z2 Rankings button, or `K` | Map Screen | Player's own realm tab, scrolled to player's row (`RankYou` focused) |
| `CharacterWindow` C5 `[Rankings]` | `CharacterWindow` (Z6) | Player's own realm tab, scrolled to player's row (pushes `WindowHost` history step) |
| `WindowHost` History (`Alt+←/→`, Mouse 4/5, `<` `>`) | Previous / Next Z6 panel | Restores stored tab, expanded gaps, and scroll position |

### Exit Table

| Exit Action | Destination | Notes |
|---|---|---|
| `[×]`, final `Esc`, Gamepad `B`, or `K` toggle | Map Screen | Focus returns to opener; `TooltipLayer.close_all()` |
| `<` / `>`, `Alt+←/→`, Mouse 4/5 | Previous / Next Z6 panel | Saves current tab/scroll into `WindowHost` history (`history_max = 20`) |
| Click / Enter on any NPC name link (Podium or Table) | `CharacterWindow` (`open_requested("person", id, "")`) | Pushes 1 `WindowHost` history step; opens on NPC's `Interact` tab |
| Click / Enter on C5 `[Character]` | `CharacterWindow` (`open_requested("character", "", "")`) | Pushes 1 `WindowHost` history step; opens on player's `Overview` tab |

---

## Layout Specification

### ASCII Wireframe (`1920×1080`, Z6 `62%` width)

```text
+----------------------------------------------------------------------+
| < >  Rankings                                                    [x] |  K1 Frame
| You: 120th of 835 Trúc Cơ · power ~1,510                             |  K2 Sticky Header
| Shown one season late. Last season: 40 of 52 panels, 310 fights      |
| [Luyện Khí][Trúc Cơ][Kết Đan][Nguyên Anh][Hóa Thần][Vấn Đỉnh Bảng]   |  K2 Realm Tabs
| [search… (Ctrl+F)]                                    [Jump to me]   |  K2 Filter Bar
|----------------------------------------------------------------------|
|      (o) 2nd            (O) 1st            (o) 3rd                   |  K3 Podium (top 3
|     Lý Mộc             Trần Vân          Tô Thanh                    |     on dark rosewood;
|   Băng Tâm·Hậu kỳ   Thanh Vân·Đỉnh    Lạc Hà·Hậu kỳ                  |     hidden in compact,
|    power 9,120       power 9,820       power 8,740                   |     search, or <3 rows)
| +------------------------------------------------------------------+ |  K3 Parchment Table
| |  #   (o) Name        Sect      Stage    Power      Change Fights | |     Inset (scrolls)
| |  1   (o) Trần Vân    Thanh Vân Đỉnh     9,820      ▲2     24     | |
| |  2   (o) Lý Mộc      Băng Tâm  Hậu kỳ   9,120      =      19     | |
| |  …    ranks 51–114: 64 people (show)                             | |  Gap row
| | 119  (o) Lý Hàn      —         Sơ kỳ    1,560      ▼1      6     | |
| |[120 ▶(o) Lâm Phong   —         Sơ kỳ   ~1,510      new     0    ]| |  Your row (framed)
| | 121  (o) ...                                                     | |
| |  …    ranks 126–835: 710 people (show)                           | |
| +------------------------------------------------------------------+ |
| [Character]                                                          |  K5 Pinned Action Bar
+----------------------------------------------------------------------+
```

*(Note on Power scale: Under **M0 Track 3 Locked Ruling A4 Option B** `×7.0` Hóa Thần scaling [`power-rankings.md:322–340`], Hóa Thần and Vấn Đỉnh Bảng power numbers reach **multi-million 3-SF values**, e.g., `1,000,000` to `~6,650,000+` [`"6,650,000 (stale)"`, `"~1,000,000"`]. Both Podium power labels and the Table `Power` column are sized to hold up to `18` characters without truncation.)*

### Layout Zones

| Zone | Holds | Scrolls |
|---|---|---|
| **K1 Frame** | Back `<`, Forward `>`, Title (`"Rankings"`), Close `[×]` | No |
| **K2 Sticky Header** | `"You:"` standing line (hoverable), `"Last season:"` batch summary, 6 Realm toggle tabs (replaced by `"Which ranking"` `OptionButton` dropdown in compact `< 1500 px`), `Ctrl+F` Search `LineEdit` + match counter, and `[Jump to me]` button | No |
| **K3 Body** | Dark rosewood ground (`Illustrated.ground`) holding the **Podium** (ranks 2, 1, 3; hidden when compact, searching, or `< 3` rows) above the **Parchment Table Inset** (column header, rank rows, framed `"you"` row, collapsible `Gap rows`, or empty/off/0-match state) | Yes |
| **K5 Action Bar** | Single pinned button `[Character]` (`open_requested("character", "", "")`) | No |

### Component Inventory

| Zone | Component | Type | Shows | Interactive |
|---|---|---|---|---|
| **K1** | Back / Forward / Close | Buttons | `WindowHost` history (`history_max = 20`) & close | Click, Enter, `Alt+←/→`, Mouse 4/5, `Esc` |
| **K2** | Your standing | Text (`AccessibilityServer.LIVE_POLITE` on End turn refresh) | `"You: 120th of 835 Trúc Cơ · power ~1,510"` (`"~"` provisional, `"(stale)"` stale), plus `"· N still provisional"` when applicable; `"You are not in this list (you are in …)"` on another tab; off-notice when ratings are off | Tooltip (`hover`/`Q`/`F2`): structured `Breakdown.to_dict().steps` explaining power number (Formulas E), base + offset, one-season lag (`Rule 13`), `~` and `(stale)` |
| **K2** | Last batch | Text | `"Shown one season late. Last season: a of b panels, c fights"` (from last applied batch), or omitted before first season; in Observer Mode (`observer_mode == true`), displays `"Ratings as of Y<year> <season> (full batch every 4 seasons)"` freshness | No |
| **K2** | Realm tabs | `Tab bar` toggle buttons (desktop `>= 1500 px`) | 5 realms (`Luyện Khí`, `Trúc Cơ`, `Kết Đan`, `Nguyên Anh`, `Hóa Thần`) + **`Vấn Đỉnh Bảng`**; no per-tab counts. Selected tab carries `2 px` antique-brass border & accessible name `"<Realm>, selected"` | Click, Tab/Enter; `Ctrl+Tab` / `Ctrl+Shift+Tab` and Gamepad `LT` / `RT` *(wiring tracked in OQ 2)* |
| **K2** | Which ranking | `OptionButton` (compact `< 1500 px` only) | Same 6 ranking lists; replaces Realm tabs | Click, Enter, Up/Down |
| **K2** | Search & Match Counter | `LineEdit` + count label (`LIVE_POLITE`) | Filters across **all rows** (including collapsed gaps) using Foundation **`TextNorm.fold()`** (`ADR-0010`, diacritic-folded); shows `"N matches"` / `"0 matches"` + `[Clear search]` when empty | `Ctrl+F` focuses; Vietnamese IME guarded (`InputGuards.is_text_input_active()`) |
| **K2** | Jump to me | Button | Scrolls directly to `RankYou` and focuses it; disabled with reason (`"you are in Trúc Cơ"`) on other tabs | Click, Enter |
| **K3** | Podium | 3 parchment cards (`2nd`, `1st` raised/larger, `3rd`) | Medallion (`96 px` for 1st, `76 px` for 2nd/3rd), ordinal plaque (`loc.fmt` locale ordinal), name link (`"(you)"` non-link for player), `"sect (or loose cultivator) · stage"` (+ **`· realm`** on **Vấn Đỉnh Bảng**), and `"power ~6,650,000 (stale)"` (budgeted for A4 Option B multi-million 3-SF numbers + `~` + `(stale)`). **`focus_mode = FOCUS_NONE`** on card container (name link is the focus stop) | Name link opens that person's `CharacterWindow`; hidden when compact, searching, or `< 3` rows |
| **K3** | Table Inset & Column Header | Parchment panel + header row | Columns: **`#`**, **`(portrait)`**, **`Name`**, **`Sect`** *(dropped in compact `< 1500 px`; stays in row tooltip)*, **`Realm`** *(Vấn Đỉnh Bảng only)*, **`Stage`**, **`Power`** *(right-aligned; budgeted for multi-million 3-SF + `~`/`(stale)`)*, **`Change`** *(right-aligned; **stays visible in compact**; in Observer Mode `observer_mode == true`, relabels to **`Rank Δ`** [localized `ui.rankings.col_change_observer`] because `RatingService.apply_batch()` invokes `snapshot_prev()` only on full stride batches where `not b.panels.is_empty() or not b.pairs.is_empty()`)*, **`Fights`** *(right-aligned)* | `Change` header carries tooltip explaining `▲N`, `▼N`, `=`, `new`, `—` (in Observer Mode: **`"Change since last full rating batch (4 seasons)"`**) |
| **K3** | Portrait medallion | Round image (`36 px` desktop, `30 px` compact; `76/96 px` podium) | `PortraitPicker.texture_for(row.portrait)`; missing authored-cast portrait renders **`PlaceholderArt`** stripes inside the brass ring (never a finished stand-in). Decorative for screen readers | No |
| **K3** | Rank rows | Focusable `HBoxContainer` rows | Rank, medallion, name link, sect (`"—"` if loose), realm (Vấn Đỉnh Bảng only), stage, power number (3-SF via `loc.fmt`, whole below 100, `~` provisional, `(stale)`), **`Change`** (`▲N` climbed, `▼N` fell, `=` held, `new` entered from another realm, `—` before any full batch; measures movement since last full 4-season stride batch in Observer Mode), rated-fight count `n`. **Provisional fighters are mixed in by estimated rating** (`power-rankings.md` Rule 9). When mixed with Rated rows, Provisional rows use an ink-muted tone verified **`>= 4.5:1`** against `#E3D4AE` parchment; when all rows are Provisional, full ink strength | Name link opens `CharacterWindow`; Row focus + `Q`/`F2`/`Y`/hover opens structured `Breakdown.to_dict().steps` tooltip (rating = base + offset, state note) |
| **K3** | Your row (`RankYou`) | Framed parchment row | Marked `"▶"` beside rank + `"(you)"` beside name, framed with `2 px` antique-brass border (`>= 3:1` against parchment) + warm highlight tint | Focused on open; same tooltip as rank rows |
| **K3** | Gap rows | Focusable flat button (`Gap row`) | `"… ranks a–b: n people (show)"` collapsing rows between top `rankings.top_rows` (`50`), `rankings.around` (`5`) either side of player, and tail | Click or Enter expands that span in place (`LIVE_POLITE` announcement) |
| **K3** | Off / Empty / 0-Match / Error notice | Text (+ `[Clear search]` for 0-match) | `"Power Rankings is off in this run."`, `"Nobody is ranked here yet."`, `"No cultivators match '<query>'."`, or error recovery notice | `[Clear search]` clears query & restores full table |
| **K5** | `[Character]` | Button | Opens player's `CharacterWindow` | Click, Enter (`open_requested("character", "", "")`) |

**Search deviation (`Searchable list`)**: Search renders only matching rows (keeping their true rank numbers and hiding the Podium) rather than dimming non-matches, because most ranks sit inside collapsed `Gap rows`.

### Information Hierarchy

1. **Player Standing (`K2` + Framed `RankYou`)**: Exact rank, power, provisional/stale state, and season `Change`.
2. **Summit Leaders (`K3` Podium / Top 50)**: Who leads the realm or Vấn Đỉnh Bảng.
3. **Immediate Neighbours (`K3` Around-Player Window)**: Who is within reach above and below, plus expandable `Gap rows`.

---

## States & Variants

| State / Variant | Trigger | Visual & Behavioral Changes |
|---|---|---|
| **Populated / Normal** | Ratings ON, `>= 3` rows, desktop `>= 1500 px` | Podium + Parchment Table Inset with top 50, Gap rows, around-player rows, and `Change` column |
| **Observer Mode (Stride-4 Batches)** | `observer_mode == true` (`player == null`) | **`Change` column header relabels to `Rank Δ`** (localized `ui.rankings.col_change_observer`) with tooltip **`"Change since last full rating batch (4 seasons)"`** (matching `RatingService.apply_batch()` running `snapshot_prev()` strictly on full stride batches where `not b.panels.is_empty() or not b.pairs.is_empty()`, so non-stride `T-2` auction mirror-only batches never wipe rank deltas); `K2` omits `"You:"`, hides `[Jump to me]` and `K5` `[Character]`, and displays `"Ratings as of Y<year> <season> (full batch every 4 seasons)"`; opens on `Vấn Đỉnh Bảng` by default |
| **Compact (`< 1500 px` / `1280×720`)** | Viewport layout width `< 1500 px` | Realm tabs become `"Which ranking"` `OptionButton`; Podium hidden; **`Sect` column dropped** (remains in row tooltip); **`Change` column stays visible** (`54 px` compact / `64 px` normal); `Power` column remains unclipped for multi-million 3-SF numbers; `>= 16 / 14 px` text floors preserved |
| **Podium Hidden** | Compact layout, Search active, or `< 3` rows | Podium absent; Parchment Table Inset starts immediately below `K2` |
| **Provisional (Mixed vs All-Provisional)** | Fighter has `state == "provisional"` | **Mixed in by estimated rating** (never listed after rated fighters) with `"~"` prefix. When other rows in the list are Rated, Provisional rows use an ink-muted colour/opacity verified **`>= 4.5:1`** against `#E3D4AE` parchment; in a new world where all rows are Provisional, the table stays full ink strength and `K2` notes `"N still provisional"` |
| **Stale** | Rated fighter's build changed since last panel, OR combat data version changed (`power-rankings.md:536–538`) | `"(stale)"` rendered beside power on **both Table rows and Podium cards**; fighter keeps stored rating until next panel |
| **Search Active & Search 0-Matches** | Non-empty `Ctrl+F` query (`TextNorm.fold()`) | Lists every matching row across the whole realm with true ranks; Podium hidden; counter announces `"N matches"` (`LIVE_POLITE`). On **`0` matches**: counter reads `"0 matches"`, body shows `"No cultivators match '<query>'."` + focused **`[Clear search]`** button |
| **Gap Expanded** | Click / Enter on a `Gap row` | Replaces button with the hidden rows for that rank span and announces `"Showing ranks a to b"` (`LIVE_POLITE`) |
| **Player Not Listed / Another Realm** | Viewing another realm or Vấn Đỉnh Bảng while below Nguyên Anh | `K2` states `"You are not in this list (you are in <Realm>)"`; no `RankYou` row; `[Jump to me]` disabled with reason |
| **Ratings Off** | `--ratings off` run | Displays `"Power Rankings is off in this run."`; tabs, search, `[Jump to me]`, and podium hidden |
| **Empty Realm** | `0` living cultivators in selected realm | Displays `"Nobody is ranked here yet."` (no podium) |
| **Event Waiting (`Look-only`)** | `GameSession.pending_blocker().kind != "none"` | Rankings is **100% read-only**: all tabs, search, gap rows, tooltips, and person links remain fully interactive with zero lock icons |
| **Season Resolving (Busy)** | Off-thread `BackgroundCall` active (End turn) or `ADR-0003` D13a off-process rating worker pool running | Host does not read `GameSession` while a job runs (`ADR-0006`); window keeps last view; shows `"Resolving…"` after `resolve_notice_delay` (`300 ms`); host-owned `TooltipLayer.busy: Callable` returns `true` (`ADR-0005`; `RankingsWindow` never assigns a `bool` to `TooltipLayer.busy`); live locale switch refused (`loc.t("err.busy.season_resolving")`). Seasonal batches apply **one season late** (`_rating_prev`) so background worker processes never freeze UI |
| **Error / Data-Version Change / Worker Fallback** | Empty `{}` read / missing player, data-version mismatch, or worker-process launch failure | Empty `{}` read shows `"Rankings data is unavailable right now."` (`LIVE_ASSERTIVE`) with `<` / `>` history intact. Data-version change marks Rated fighters `Stale` cleanly without crashing. Worker-process failures fall back transparently (`RatingWorkerPool` → `WorkerThreadPool` → main-thread slice `<= 16.7 ms` per `ADR-0003` D13a) |
| **Missing Portrait (`PlaceholderArt`)** | Authored cast member without installed portrait texture | `Illustrated.medallion` draws `PlaceholderArt` stripes inside the `36 / 76 / 96 px` brass ring (ordinary NPC type portraits are the design, not missing) |
| **Timed Elements Summary** | Cross-screen timed feedback | `tooltip_delay` `300 ms`, `tooltip_lock_delay` `1,000 ms`, `tooltip_close_grace` `300 ms`, `resolve_notice_delay` `300 ms`. No timed inputs |

---

## Interaction Map

| Input | Action |
|---|---|
| `K` | Open `RankingsWindow` (player's realm, player row focused) / toggle close |
| `Tab` / `Shift+Tab` | Move focus through numbered focus order |
| `F6` / `Shift+F6` | Jump between HUD zones and `RankingsWindow` |
| Click / `Enter` on Realm tab (or `OptionButton` in compact) | Switch active ranking list |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` | Next / previous ranking tab (wraps) *(wiring tracked in OQ 2)* |
| `Ctrl+F` | Focus Search `LineEdit` (IME-safe) |
| `Up` / `Down`, Wheel, `PgUp` / `PgDn`, `Home` / `End`, Right Stick | Scroll table / step rows & gap rows (`Home`/`End` jump to first/last visible row when table focused) |
| Click / `Enter` / Gamepad `A` on Person Name Link | Open that person's `CharacterWindow` (`open_requested("person", id, "")`, 1 history step) |
| Click / `Enter` / Gamepad `A` on `Gap row` | Expand hidden ranks in place |
| Click / `Enter` on `[Jump to me]` | Scroll to and focus `RankYou` |
| `Q` or `F2` (`tooltip_open`) / Hover / Middle-click / Gamepad `Y` | Open focused row or standing line's `Nested lockable tooltip` (`Q`/`F2`/`Y` opens locked with focus inside) |
| `Alt+←` / `Alt+→`, Mouse 4 / 5 | `WindowHost` Back / Forward history |
| `Esc` / Gamepad `B` | Runs `EscRouter` 3-step stack (search/IME blur → top tooltip → close panel) |
| Gamepad `D-pad` / `A` / `B` / `Y` / `LT` / `RT` | `D-pad` moves focus; `A` activates link/gap/button; `B` runs `EscRouter`; `Y` opens locked tooltip; **`LT` / `RT` triggers step ranking tabs** (`LB` / `RB` remain exclusively HUD window buttons per `hud.md:823` & `interaction-patterns.md:524`; wiring tracked in OQ 2) |

**Numbered Focus Order**:
`1. K1 Frame (<, >, ×)` → `2. K2 Sticky Header (Your standing tooltip stop, Realm tabs / compact dropdown, Search LineEdit, Clear search when visible, Jump to me)` → `3. K3 Podium name links (when shown; podium cards themselves are focus_mode = FOCUS_NONE)` → `4. K3 Table rows & Gap rows (top-to-bottom; initial focus lands on RankYou when present)` → `5. K5 Action Bar ([Character])`.

**IME Guard (`ADR-0010`)**: Single-letter hotkeys (`K`, `Q`) are suppressed whenever `InputGuards.is_text_input_active()` returns `true` (checking `Search` `LineEdit` focus and `if DisplayServer.has_feature(DisplayServer.FEATURE_IME):` for active Vietnamese IME composition). `F2`, `Ctrl+F`, and `Esc` stay active. All keys are rebindable (`hud.md`).

---

## Data Requirements

- **Pure-Peek Schema (`ADR-0006`)**: One read, `GameQuery.rankings(s, realm)` (`realm` `0..gd.realms().size()-1` or `"top"` for Vấn Đỉnh Bảng), returns a deep copy (`duplicate(true)`):
  ```text
  {
    on: bool,
    which: String | int,            # realm index or "top"
    realm: int,
    realms: Array[String],          # localized realm names
    player_realm: int,
    title: String,
    total: int,
    player_rank: int,               # 0 when not listed
    rows: [{
      rank, id, name, sect, stage, realm, portrait,
      power, rating, base, offset, state, n, age, you,
      prev, prev_realm, has_prev, new, move   # Change column (RatingService.snapshot_prev)
    }],
    last_batch: {panels, queued, panel_fights, pair_fights}
  }
  ```
- **Rule 9 Ordering & Pure-Peek Guarantee**: Orders living non-beast cultivators descending by `rating` with **Provisional fighters mixed in by estimated rating** (`power-rankings.md` Rule 9; ties break by rated fights `n` desc → `age` desc → `id` asc; Gone & spirit beasts excluded; Vấn Đỉnh Bảng = Nguyên Anh + Hóa Thần). Uses `RatingService.peek_person` — **never mutates `WorldDB` or `session.rng`, runs no panel, and marks nobody Stale**. `src/ui/` holds zero references to `WorldDB`.
- **`ADR-0003` & `ADR-0017` Alignment (D13a, One-Season Lag, Stride-4 Observer Batches, Rule 16a, A4 Option B)**: Desktop seasonal batches run in off-process headless worker processes via user-arg dispatch (`["--headless", "--", "--rating-worker", ...]`, recursion guard `TTD_RATING_WORKER=1`, fallback `WorkerThreadPool` → main-thread slice `<= 16.7 ms`) and apply **one season late** (`_rating_prev`), storing `prev` & `prev_realm` (`RatingService.snapshot_prev`) right before application for the `Change` column **only when `not b.panels.is_empty() or not b.pairs.is_empty()`** (so in Observer Mode's stride-4 cadence, non-stride `T-2` auction mirror-only batches never overwrite `prev`/`prev_realm`, and the `Change` column cleanly relabels to **`Rank Δ`** [localized `ui.rankings.col_change_observer`] with tooltip `"Change since last full rating batch (4 seasons)"`). Authored cast pre-rated via `assets/data/cast_ratings.json` (`Rule 16a`), calibrated against M0 Track 3 A4 Option B anchors (`data_version = "a66febe64e386d70"`, `×7.0` Hóa Thần scaling). Player's row reads `RatingService.rating_of`, guaranteeing exact parity with Z1 Rating box (`hud.md` el. 33).
- **Frozen `DataRegistry` / `GameData` (`ADR-0012`)**: Window display limits (`rankings.top_rows = 50`, `rankings.around = 5` in `ui_windows.json`), realm names (`cultivation_realms.json`), and ranking constants (`combat_rankings.json`) flow solely through frozen `DataRegistry` / `GameData`. Zero direct `FileAccess` reads in `src/ui/`.
- **Structured `Breakdown.to_dict().steps` (`ADR-0013` & `ADR-0005`)**: Rating/power explanation tooltips (`Your standing` and row tooltips) render from structured `Breakdown.to_dict().steps` formatted via `loc.fmt` — **never** `Breakdown._fmt()`, `Breakdown.fmt()`, or plain-text `Breakdown.lines()`.
- **Search Folding (`ADR-0010`)**: Diacritic-folded search routes through pure Foundation **`TextNorm.fold()`** (`< 0.05 ms` per query).

| Element | Owning System | Update Frequency | Empty / Null Handling |
|---|---|---|---|
| `rows` (`rank`, `power`, `rating`, `base`, `offset`, `state`, `n`) | Power Rankings (`RatingService` / `GameQuery.rankings`) | On open, after every End turn / job, on tab/history switch (never polls; never reads while busy) | Empty realm → `"Nobody is ranked here yet."`; `on == false` → off notice |
| `Change` / `Rank Δ` (`ui.rankings.col_change_observer`) (`prev`, `prev_realm`, `has_prev`, `new`, `move`) | Power Rankings (`RatingService.snapshot_prev`) | Same as `rows` (captured just before each full rating batch where `not b.panels.is_empty() or not b.pairs.is_empty()`; every season in Mortal Play, every `4` seasons in Observer Mode) | Before first applied full batch (`has_prev == false`) → `"—"` |
| `last_batch` (`panels`, `queued`, `panel_fights`, `pair_fights`) | Power Rankings (`SeasonBatch`) | Same as `rows` | Before first season → line omitted |
| `portrait` descriptor | Character / World Depth (`GameQuery.portrait_of`) | Same as `rows` | Null texture (missing authored portrait) → `PlaceholderArt` in medallion |
| `realms`, `top_rows`, `around` | Realms (`cultivation_realms.json`) + UI Config (`ui_windows.json`) via frozen `GameData` | Read once from frozen `GameData` on window setup | Fallback `"?"` if index out of bounds |

---

## Events Fired

| Trigger Control | Event / Action Emitted | Notes |
|---|---|---|
| NPC Name Link (Podium card or Table row) | `open_requested("person", id, "")` | Pushes 1 `WindowHost` history step to `CharacterWindow` (`Interact` tab) |
| C5 `[Character]` button | `open_requested("character", "", "")` | Pushes 1 `WindowHost` history step to player's `CharacterWindow` |
| Realm tab / compact `OptionButton` switch | `null` (UI-local query refresh & view rebuild) | Zero `GameSession` / `WorldDB` mutation |
| `Ctrl+F` Search input / `[Clear search]` | `null` (UI-local `TextNorm.fold()` filter rebuild) | Zero `GameSession` / `WorldDB` mutation |
| `[Jump to me]` button | `null` (UI-local scroll + focus `RankYou`) | Zero `GameSession` / `WorldDB` mutation |
| `Gap row` expand (`Enter` / click) | `null` (UI-local `_expanded_gaps` toggle & rebuild) | Zero `GameSession` / `WorldDB` mutation |
| Row / Standing / `Change` header tooltip open | `null` (UI-local `TooltipLayer` read of snapshot) | Zero `GameSession` / `WorldDB` mutation |

---

## Transitions & Animations

- **`WindowHost` panel open / close**: Slides over `motion_fast` (`150 ms`).
- **Reduced Motion (`ADR-0010`)**: Instant (`0 ms`) when either the in-game Reduced Motion setting is ON **or** `DisplayServer.accessibility_should_reduce_animation() == 1` (strict `== 1` check, never truthiness). No other motion.

---

## Input Method Completeness Checklist

- [x] **Keyboard (built)**: Search (`Ctrl+F`), rows (`Up`/`Down`/`Home`/`End`), gap rows (`Enter`), person links (`Enter`), `[Jump to me]`, tooltips (`Q`/`F2`), history (`Alt+←/→`), close (`Esc`/`K`), compact dropdown.
- [ ] **Keyboard (`Ctrl+Tab` / `Ctrl+Shift+Tab` tabs)** *(open build item: OQ 2)*: Specced here; needs binding in `rankings_window.gd` (tabs are currently reachable via `Tab` + `Enter`).
- [x] **Mouse**: Every tab, dropdown, search box, gap row, name link, and button clickable; every row and standing line hoverable; Mouse 4/5 step history.
- [ ] **Gamepad (Partial)** *(open build item: OQ 2)*: `D-pad` focus, `A` activate, `B` `EscRouter`, `Y` locked tooltip; **`LT` / `RT` triggers for tab switching** (`LB` / `RB` untouched for HUD window buttons) is specced here and awaiting binding in `rankings_window.gd`.
- [x] **No hover-only information**: Rank, power, provisional `~`, `(stale)`, `Change`, and fight count are all visible in text; `Q`/`F2`/`Y` open tooltips.

---

## Accessibility

Committed tier: **Standard + Reduced Motion + AccessKit menu/panel screen-reader support** (`design/accessibility-requirements.md`).

- **Text & Hit-Target Floors**: Body/row text `>= 16 px`, secondary/tooltip detail `>= 14 px` at `1080p` / `100%` `UiScale` (verified at `75%` and `150%` scale); interactive targets `>= 24×24` screen px at `75%` scale (`32` layout px).
- **Binding Contrast Targets**:
  - Table row text on parchment (`#E3D4AE`) and Podium text on parchment/brass plaques: **`>= 4.5:1`** (WCAG AA).
  - **Provisional row dimming**: Dimming Provisional rows when mixed with Rated rows **must use an ink-muted colour/opacity verified `>= 4.5:1` against `#E3D4AE` parchment** (raw `0.68` alpha on `#2A1E16` ink must be measured/darkened so contrast never drops below `4.5:1`).
  - Non-text graphics (`RankYou` `2 px` brass frame, `Change` arrows `▲`/`▼`, focus rings, tab active borders): **`>= 3:1`** against their immediate background.
- **Never Colour Alone**: Player's row carries `"▶"`, `"(you)"`, AND brass frame; Provisional carries `"~"`; Stale carries `"(stale)"`; `Change` carries directional glyph (`▲`/`▼`/`=`/`new`/`—`) + number.
- **Godot 4.7.1 AccessKit, Live Regions & Busy Guard (`ADR-0005` / `ADR-0010`)**:
  - Set `Control.accessibility_live` using **`AccessibilityServer.LIVE_POLITE`** (standing line refresh after End turn, search match count `"N matches"` / `"0 matches"`, and gap-row expansion) and **`AccessibilityServer.LIVE_ASSERTIVE`** (error state notice) — **never** deprecated `DisplayServer.AccessibilityLiveMode`.
  - Compare OS accessibility queries strictly against `== 1`: `DisplayServer.accessibility_should_reduce_animation() == 1`, `DisplayServer.accessibility_should_increase_contrast() == 1`, `DisplayServer.accessibility_screen_reader_active() == 1`.
  - `TooltipLayer.busy` is a host-owned **`Callable`** wired by `MapScreen` (`RankingsWindow` never assigns a `bool` to `TooltipLayer.busy`).
- **Screen-Reader Row & Control Announcements**:
  - Each row exposes rank, name, sect, realm (on Vấn Đỉnh Bảng), stage, power (with `"about"` for provisional and `"stale"` when stale), rated fights, `"you"` if player, and **`Change`** in words: in Mortal Play, **`"since last season up N"`** (`▲N`), **`"since last season down N"`** (`▼N`), **`"since last season no change"`** (`=`), **`"since last season new in this list"`** (`new`), or **`"since last season no results yet"`** (`—`); in Observer Mode (`observer_mode == true`), announces **`"since last full rating batch up N"`** / **`"down N"`** / **`"no change"`** / **`"new in this list"`** / **`"no results yet"`**.
  - Podium cards have `focus_mode = FOCUS_NONE` (name link is the focus stop); medallions are decorative. Tabs expose `"<Realm>, selected"`.

---

## Localization Considerations

- **100% Dependency-Injected `Loc` / `LocaleFormat` (`ADR-0010`)**: All strings, column headers, plurals, grouped power numbers, and **locale-aware ordinals** (`"12th"` in `en`, `"hạng 12"` in `vi`) route through **`loc.t()`**, **`loc.tn()`**, **`loc.resolve_data()`**, and **`loc.fmt.*`**. **Bare `tr()`, `tr_n()`, `TranslationServer.translate()`, and English-only ordinal suffix concatenation (`rankings_window.gd:269`) are forbidden in `src/ui/`.**
- **Diacritic Search & IME**: Search folds strings via Foundation **`TextNorm.fold()`** (`< 0.05 ms`); Vietnamese IME composition is guarded by **`InputGuards.is_text_input_active()`** (`if DisplayServer.has_feature(DisplayServer.FEATURE_IME):`).
- **Vietnamese Double-Diacritic Line Height (`ADR-0010`)**: Enforce `1.35 <= effective_line_height / px <= 1.55` and `rendered_glyph_bbox_h <= effective_line_height` across tabs, podium plaques, and table cells.
- **`+40%` `en_PSEUDO` (`««...»»`) Layout-Critical Text Budget**: Every fixed column, tab, card, and button accommodates **`+40%` expansion** over English without clipping:

| Layout-Critical Element | EN Max Chars | VI Max Chars | `+40%` `en_PSEUDO` Budget | Overflow Behavior |
|---|---:|---:|---:|---|
| 6 Realm tabs (longest: `Vấn Đỉnh Bảng`) | 16 | 18 | 23 | `HFlow` wrap / grow height if needed; compact uses dropdown |
| Compact `"Which ranking"` dropdown item | 18 | 22 | 26 | Expands dropdown popup width to fit longest item |
| Standing line & Last-batch line (`K2`) | 68 | 82 | 96 | `AUTOWRAP_WORD_SMART` inside sticky header |
| Podium card (`name`, `sect·stage·realm`, `power`) | 24 | 30 | 34 | Wraps to 2 lines; `power` fits `"~6,650,000 (stale)"` unclipped |
| 8 Table column headers (`#`, `Name`, `Sect`, `Realm`, `Stage`, `Power`, `Change`, `Fights`) | 10 | 14 | 14 | Fixed min widths sized for `+40%`; `Name` expands fill; cell text wraps inside column |
| `Gap row` label (`"… ranks a–b: n people (show)"`) | 36 | 44 | 51 | Full-width button wraps cleanly if needed |
| `[Jump to me]` & `[Character]` buttons | 12 | 16 | 17 | Expands button width cleanly; never clips |

---

## Acceptance Criteria

- [ ] `[GdUnit]` **Rule 9 ordering & pure-peek (`ADR-0006`)**: `GameQuery.rankings` orders living non-beast cultivators descending by rating with **Provisional fighters mixed in by estimated rating** (tie-breaks: rated fights `n` desc → `age` desc → `id` asc; Gone and spirit beasts excluded; Vấn Đỉnh Bảng = Nguyên Anh + Hóa Thần combined); leaves `to_dict()` and `session.rng` unchanged and creates no rating record.
- [ ] `[GdUnit]` **`Change` column, Observer `Rank Δ` relabel & `snapshot_prev`**: Rows populate `prev`, `prev_realm`, `has_prev`, `new`, and `move`; UI renders `▲N`, `▼N`, `=`, `new`, and `—` (before any applied full batch), stays visible in compact mode, and exposes `"since last season …"` in `accessibility_name` in Mortal Play. In Observer Mode (`observer_mode == true`), the column header relabels to **`Rank Δ`** (localized `ui.rankings.col_change_observer`) with tooltip **`"Change since last full rating batch (4 seasons)"`**, announces `"since last full rating batch …"` in `accessibility_name`, and preserves deltas across non-stride `T-2` auction mirror-only batches because `snapshot_prev()` runs only when `not b.panels.is_empty() or not b.pairs.is_empty()`.
- [ ] `[GdUnit]` **Layout, Gaps, Compact & Off state**: Window shows top `50` rows, `Gap rows`, and `5` rows around the player (framed `"▶ (you)"`); `Gap row` expands on `Enter`/click; Compact (`< 1500 px`) switches tabs to `"Which ranking"` dropdown, hides Podium, drops `Sect` column, and keeps `Change`; ratings-off shows off notice.
- [ ] `[GdUnit]` **Search (`TextNorm.fold()`) & 0-matches**: Diacritic-folded search returns every matching row across collapsed gaps with true ranks, hides Podium, updates `LIVE_POLITE` match counter, and displays `"No cultivators match '<query>'."` + `[Clear search]` on `0` matches; `InputGuards.is_text_input_active()` suppresses single-letter hotkeys while focused/composing IME.
- [ ] `[GdUnit]` **M0 Track 3 A4 Option B Power Scale & Parity**: Player's row power matches Z1 Rating box (`GameQuery.resources`); multi-million Hóa Thần / Vấn Đỉnh Bảng power strings (`"6,650,000 (stale)"`, `"~1,000,000"`) fit Podium cards and Table `Power` column without truncation.
- [ ] `[GdUnit]` **ADR-0005 / 0010 / 0012 / 0013 compliance**: Static scan & unit test verify zero `WorldDB` refs and zero direct `FileAccess` reads of `assets/data/*.json` in `rankings_window.gd`; structured `Breakdown.to_dict().steps` rendered via `loc.fmt` (zero `Breakdown._fmt()`/`lines()`); dependency-injected `loc.t()`/`loc.fmt.*` with locale-aware ordinals (zero bare `tr()` or hardcoded `"st"/"nd"/"rd"/"th"`); host-owned `TooltipLayer.busy: Callable` (never `bool`); `AccessibilityServer.LIVE_POLITE` / `LIVE_ASSERTIVE` (zero `DisplayServer.AccessibilityLiveMode`); OS reduced-motion checks use `== 1`.
- [ ] `[GdUnit]` **Navigation, Missing Portrait & Performance**: Name link emits `open_requested("person", id, "")` and `[Character]` emits `open_requested("character", "", "")` (both pushing `WindowHost` history); missing authored portrait renders `PlaceholderArt` in medallion; `GameQuery.rankings` on a 900-person realm takes `< 100 ms` and full open (read + build) takes `< 150 ms`.
- [ ] `[Screenshot]` `1280×720` (compact: dropdown, no podium, no Sect, `Change` visible) and `1920×1080` (podium with realm & `(stale)`, medallions, parchment inset, framed `"you"` row, Hóa Thần multi-million power numbers) at `75%`, `100%`, and `150%` UI scale; zero clipping, `>= 16 / 14 px` text floors. Retained in `production/qa/evidence/`.
- [ ] `[Screenshot]` **`en_PSEUDO` (`+40%`) & `vi` locale pass**: Both desktop and compact layouts wrap long Vietnamese names and `+40%` pseudo strings without clipping, with clean double-diacritic line-height (`1.35–1.55`). Retained in `production/qa/evidence/`.
- [ ] `[Manual]` **Contrast, Gamepad, Reduced Motion & Screen Reader**: Podium paper-on-brass text, standard row text, AND **Provisional dimmed rows** (when mixed with Rated rows) measure **`>= 4.5:1`** against `#E3D4AE` parchment; `RankYou` frame, focus rings, and `Change` arrows measure `>= 3:1`; Gamepad `LT`/`RT` step tabs (`LB`/`RB` stay on HUD window buttons); Reduced Motion (`in-game` & OS `== 1`) snaps open/close in `0 ms`; NVDA announces `LIVE_POLITE` standing updates, search match counts, gap expansions, and full row text including `Change`.

---

## Open Questions & Tracked Build Follow-Ups

1. **Deferred GDD detail (`power-rankings.md` UI Requirements)**: `"Last fights that moved the offset"` are not yet persisted per person; tooltips display structured `base + offset` Breakdown until fight-history deltas are stored.
2. **Tab shortcuts wiring in `src/ui/windows/rankings_window.gd`**: Bind `Ctrl+Tab` / `Ctrl+Shift+Tab` (keyboard) and **`LT` / `RT`** (gamepad; keeping `LB`/`RB` on HUD window buttons) to step ranking tabs cleanly.
3. **Podium screen-reader duplication**: Podium cards are already `focus_mode = FOCUS_NONE` (name link is the stop) and already display `(stale)` and Vấn Đỉnh Bảng realm; ranks 1–3 remain reachable in both Podium and Table for screen readers — confirm whether to keep this accepted duplication or mark podium name links redundant when the table is present.
