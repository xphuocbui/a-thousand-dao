# A Thousand Daos — Final Debate & Review Council Report (`REVIEW-UIUX-SWARM`)

> **Target Audited**: Shipped UI/UX Polish (`67d696da5`: Waves 1–6 + 5-Tier Dota-Style Realm Portrait Frames + Bigger Portraits + Realm-Framed `RankingsWindow`) & QA Galleries (`b8afb5d89`)
> **Council Seats**: `ux-art-director` (#119, #123) · `game-hud-strategist` (#121, #124) · `ui-systems-architect` (#122, #126) · `player-playtester` (#120, #125) · `ux-rules-scribe` (synthesis)
> **Evidence Inspected**:
> - `assets/ui/ornaments/frame_portrait_realm_{0..4}.png` (5 raw `320×426` frames)
> - `production/qa/evidence/uiux-council-2026-12-13/realm-frames/01..07*.png` (7 live `1280×720` Vulkan shots)
> - `production/qa/evidence/uiux-council-2026-12-13/wave6/23..27*.png` (5 live `1280×720` Wave 6 prestige shots)
> - Source audit: `illustrated.gd`, `map_screen.gd`, `character_window.gd`, `sect_window.gd`, `rankings_window.gd`, `window_host.gd`, `game_query.gd`, and Wave 6 windows (`refining_window.gd`, `talisman_screen.gd`, `succession_screen.gd`, `auction_house.gd`, `barter_window.gd`)

---

## 1. Executive Verdict & Consensus Scorecard

**Council Verdict: `PASS WITH SURGICAL FIXES` (1 `P0` · 7 `P1` · 6 `P2` · 4 `P3`)**

The **5-tier Realm Portrait Frames** (`Luyện Khí` bronze → `Trúc Cơ` jade pagoda → `Kết Đan` crimson-gold dragon/orb → `Nguyên Anh` sapphire phoenix wings → `Hóa Thần` imperial crown & clouds) achieve genuine *Lão Quái* xianxia awe at hero scale (`Sect Head 04: 9.6/10`, `Rankings Podium 06: 9.0/10`), **`GameQuery.player().realm_index` save/load parity passes cleanly**, and Wave 6's **`Succession` (`25: 9.4/10`)** and **`Auction House` (`26: 9.2/10`)** land at prestige quality.

However, the multi-perspective council caught **1 severe `P0` layout collapse** (`07-rankings-top-mixed.png` `Vấn Đỉnh Bảng` overflowing straight past `y = 720` over `_z3`/`_z4`) and **7 concrete `P1` visual/ergonomic/engineering regressions** (`136×96` horizontal pancake distortion of `3:4` frames, `HintBanner` blocking fullscreen workbench footers & slicing line 2, `05` `VITALS` right-edge clipping, `27-barter` generic sword fallback on all 4 items, `0 px` `_z3`/Z6 gap, `attach_realm_portrait_frame` / `_set_hud_portrait` mutation & allocation churn, and `23`/`24` raw `LT` leaks) that must be resolved before calling the UI ship-perfect.

| Audited Surface / Gallery | Consensus Score (`/10`) | Council Summary |
|---|---:|---|
| **5-Tier Realm Frame Artwork (`frame_portrait_realm_0..4`)** | **`9.5`** | Museum-grade silhouette ladder (`9.5/10` colorblind-safe); R4 ivory clouds need `1.5–2 px` dark outer contour on parchment. |
| **`04` Sect Head (`Nguyên Anh` frame, `~116×140`)** | **`9.6`** | **Gold standard** aspect match (`0.83` vs `0.751`); regal framing and balance. |
| **`25` Succession Screen (Wave 6)** | **`9.4`** | Emotional showstopper; swap 1-bit `☯` title icon (`P2`) and align EN/VI realm wording (`P3`). |
| **`26` Auction House (Wave 6)** | **`9.2`** | Tactile CK3/Vic3 bidding floor; fix confusing `Spendable Purse & Escrow: 139` header (`P2`) & cryptic `Plain` toggle (`P3`). |
| **`01`–`03`, `05` Character Overview (`136×96` + `Vitals`)** | **`7.6`** | Hero awe undercut by `1.89×` pancake frame stretch (`P1`), `05` `VITALS` right-edge clip (`P1`), and `Thiên Phú` fold push (`P2`). |
| **`06` Rankings Single-Realm (`Hóa Thần`)** | **`8.4`** | Sharp `44×54` Podium frames; `30×38` table rows suffer noisy filigree + 6× node bloat (`P1`/`P2`). |
| **`07` Rankings Mixed (`Vấn Đỉnh Bảng`, `720p`)** | **`5.2`** | **`P0` spatial collapse**: blows past `y = 720` eating `_z3`/`_z4`/footer, halves Podium, wraps `Nguyên / Anh`, drops `Change`/`Fights`. |
| **`24` Talisman Desk (Wave 6)** | **`8.2`** | Lush talisman art; `HintBanner` blocks `Success 55.9%` (`P1`), raw `LT` (`P1`), flat `sym_talisman` (`P2`), 75% right void (`P2`). |
| **`23` Refining Workbench (Wave 6)** | **`8.0`** | Solid tabs & rows; `HintBanner` blocks refusal footer (`P1`), raw `LT` (`P1`), flat grey anvil (`P2`), confusing Soul-Imprint tip (`P3`). |
| **`27` Barter Window (Wave 6)** | **`7.5`** | Clean split layout, but **`P1` `R-2` regression**: all 4 items show generic `badge_combat_jian` swords instead of real painted art! |
| **Overall Audited Cohort (`realm-frames` + `wave6`)** | **`8.1 / 10`** | Projected **`9.3+ / 10`** across every single screen once the `P0` + 7 `P1`s land! |

---

## 2. Live Cross-Debates, Resolutions & Recorded Minority Views

Seven real architectural and UX trade-offs were contested across Beat 1 (`#119`–`#122`) and Beat 2 (`#123`–`#126`):

### Debate 1 — `CharacterWindow` Portrait Aspect & Target Dimensions (`136×96` → ?)
- **Consensus**: Eliminate `136×96` (`aspect = 1.42`, **`1.89×`** horizontal distortion of `320×426` `0.751` frames) and enforce an engineering aspect guard of **`0.70–0.88`** (`±17%` of native `3:4`) in a new pure 3-node `Illustrated.realm_portrait_frame()` factory (`#123`, `#126` conceded tightening from `<= 1.0`).
- **Contested sizing**: `@game-hud-strategist` (`#124`) favored **`84×104`** (`0.81`) to maximize `720p` headroom for all 6 `THIÊN PHÚ` talents; `@ux-art-director` (`#123`) & `@ui-systems-architect` (`#126`) converged on **`86×112`** (`0.77`); `@player-playtester` (`#125`) pushed back that `86–88 px` wide feels smaller than HUD `_z3` and urged **`104×132` (`0.79`)**.
- **Council Resolution**: Because Debate 2 shrinks HUD `_z3` to **`72×90`**, sizing compact `CharacterWindow` to **`88×112`–`92×116`** (`aspect = 0.79`) keeps the character sheet hero **visibly larger than `_z3`** while fitting all **6 `THIÊN PHÚ` tiles above the `720p` fold** once paired with 1-line compact grades (`Thiên ↑`, `Cực phẩm ↑`).
- **Recorded Minority View (`@player-playtester`)**: Prefers `104×132` (`0.79`, closer to `04-sect`'s `116×140`) if compact header/talent padding can donate an extra `~16 px` vertically without pushing `Đạo tâm`/`Mị lực` off-screen.

### Debate 2 — Bottom-Left HUD `_z3` Portrait Size vs `Z6` `0 px` Clearance
- **Contested math**: `@ux-art-director` (`#123`) proposed resizing `_z3` portrait to `80×102` expecting `122 px` total height, but `@ui-systems-architect` (`#126`) proved `_z3` has **`32 px` fixed chrome** (`map_screen.gd:1436-1486`: `8 px` pad + `4 px` border + `2 px` sep + `18 px` nameplate), so `80×102` becomes `134 px` and would overlap `Z6` (`offset_bottom = -132`) by `8 px`!
- **Council Resolution**: Set `_z3` portrait to **`72×90`** (`aspect = 0.80`, dead center of `0.70–0.88` → `_z3` height = `122 px`, `offset_top = -128`) and lift `Z6` to `offset_bottom = -136` → **true `8 px` breathing gutter AND zero R4 crown squash!**

### Debate 3 — `Rankings` `30×38` Table Rows: Ornate Frames vs Circular Realm Medallions
- **Unanimous Resolution (`4–0`)**: Reserve ornate 3-node `frame_portrait_realm_0..4` for **Hero / Podium / Sect / HUD / Fight (`width >= 44 px`)**. For dense `< 40 px` table rows (`rankings_window.gd:785-815`), render **`Illustrated.medallion(tex, 32.0)` with 5 cached shared realm-ring `ShaderMaterial`s** (zero per-row allocation, **6× fewer nodes** `360–600 → ~60`, readable faces).
- **Colorblind Safeguard (`#123` + `#124` + `#126`)**: Pair the 5 luminance-stepped ring tints (`#7A6345` bronze → `#3DA87A` jade → `#E6A832` gold → `#5DA3F5` sapphire → `#C9A4FF` violet) with the **`16 px` painted `realm_0..4` shape crest directly inside the `Stage` column** (`[Crest] Hóa Thần Trung kỳ`) so realm tier is never color-only even after dropping the redundant `Realm` text column.

### Debate 4 — `Vấn Đỉnh Bảng` (`07`) Stale Power Formatting (`11.9M*` vs Muted Italic)
- **Consensus**: Drop the redundant `Realm` column (folding the `16 px` crest onto `Stage`), deduplicate `_podium` (`L656-661`), format late-game power compactly (`15.3M`, `11.9M`) with full value in `TooltipLayer`, remove `AUTOWRAP_WORD_SMART` + enable `clip_text = true` / `OVERRUN_TRIM_ELLIPSIS` on table cells (`L846-856`), and enforce `ScrollContainer` absorption + `WindowHost._holder.clip_contents = true` (`window_host.gd:132`).
- **Contested stale cue**: `@game-hud-strategist` & `@ui-systems-architect` suggested `11.9M*`; `@player-playtester` (`#125`) argued an unexplained `*` confuses first-timers.
- **Council Resolution**: Render compact stale power (`11.9M`) in **italic muted umber ink** (`#5B4B3A`, `>= 5.5:1` on parchment — italic supplies a non-color cue!) with full `"11,900,000 (Stale — last rated fight Yr …)"` in `TooltipLayer`. *(Minority view: `11.9M*` with a 1-line legend remains an acceptable fallback if italic is too subtle.)*

### Debate 5 — `05-realm4-hoa-than-char.png` `VITALS` Right-Edge Clip (`Side-by-Side` vs `Stacked`)
- **Resolution (`3–1`, accepted by `#124`)**: Keep `LINH CĂN` and `VITALS` **side-by-side** so HP / Spiritual Power / Divine Sense stay above the `720p` fold. Fix horizontal overflow by tightening compact Root bar width (`76–84 px`) + concise purity tags (`94 Peak` / `78 High` or `94 Cực`) + balanced `stretch_ratio` (`character_window.gd:1029-1031`).

### Debate 6 — `HintBanner` Over Full-Screen Workbenches (`_full`)
- **Resolution (`4–0`)**: **Auto-suppress `HintBanner` completely whenever `_full.visible`** (`Refining`, `Talisman`, `Abode`, `Đạo Đồ`, `Auction`, `Succession` — `map_screen.gd:6319-6324`), rather than moving it into the top sky. On the world map view, remove fixed height clipping (`fit_content`, growing upward from `_z4.top - 8 px`) so line 2 never slices off.

### Debate 7 — `24-talisman-screen` 75% Empty Right Cream (`2-Col Grid` vs `2-Zone Horizontal Row`)
- **Contested layout**: `@ux-art-director` & `@player-playtester` proposed a 2-column grid; `@ui-systems-architect` (`#126`) flagged `ADR-0010` `+40%` `en_PSEUDO` wrapping risk on `~410 px` half-width cards with long lock strings (`Locked: Requires Way of Talismans L1.`).
- **Council Resolution**: Adopt **structured 2-zone horizontal rows** (`[Painted Talisman | Name + Element + Lock/Effect | Right-aligned Tier/Stock + Inline Draw CTA]`, matching `13-beasts`'s proven `9.4/10` pattern) — kills the 75% right void AND stays 100% `+40%` `en_PSEUDO` safe. *(Minority view: 2-column grid remains viable at `1920×1080` wide mode.)*

---

## 3. Severity-Ranked Findings Register (`P0` → `P3`)

### `P0` — Blocking Layout Collapse (1)
| ID | File : Line | Screenshot(s) | Exact Issue & Verified Fix |
|---|---|---|---|
| **P0-1** | `src/ui/windows/rankings_window.gd:656-661, 712-755, 830-860`; `src/ui/windows/window_host.gd:83, 85, 132` | `realm-frames/07-rankings-top-mixed.png` | **`Vấn Đỉnh Bảng` overflows past `y = 720`**, swallowing HUD `_z3`, map bar `_z4`, and its own bottom frame/`Character ›` bar while slicing Podium faces in half, double-wrapping `Nguyên / Anh` & `Nguyên Anh Đại viên / mãn`, duplicating `"Hóa Thần · Hóa Thần Trung kỳ"`, and pushing `Change`/`Fights` off-screen. **Fix:** Drop redundant `Realm` column (embed `16 px` realm crest inside `Stage`), deduplicate `_podium`, format compact power (`15.3M` / italic `#5B4B3A` `11.9M` + full tooltip), set `clip_text = true` + `OVERRUN_TRIM_ELLIPSIS` (no `AUTOWRAP_WORD_SMART` on cells), ensure `ScrollContainer` absorbs vertical overflow, and clamp `WindowHost._holder` (`clip_contents = true`) to viewport height. |

### `P1` — High-Impact Visual, Engineering & Usability Regressions (7)
| ID | File : Line | Screenshot(s) | Exact Issue & Verified Fix |
|---|---|---|---|
| **P1-1** | `src/ui/windows/illustrated.gd:369-470`; `src/ui/windows/character_window.gd:156, 1003` | `realm-frames/01, 02, 03, 05` | **`136×96` (`1.89×`) horizontal pancake stretch + fragile frame mutation:** `attach_realm_portrait_frame()` stretches `320×426` (`3:4`) frames nearly 2:1 sideways (squashing R2's core orb & R4's imperial crown), irreversibly clobbers `host`'s panel with `StyleBoxEmpty.new()`, and reparents children by `"badge"`/`"crest"` substring. **Fix:** Replace with pure 3-node factory `Illustrated.realm_portrait_frame()` enforcing `0.70–0.88` aspect; change compact `CharacterWindow` portrait to **`88×112`–`92×116`** paired with 1-line `THIÊN PHÚ` grades (`Thiên ↑`). |
| **P1-2** | `src/ui/greybox/map_screen.gd:6319-6324` | `realm-frames/05, 06`; `wave6/23, 24, 27` | **`HintBanner` slices its own 2nd line AND occludes fullscreen workbench footers:** At `h_bottom = -10.0` vs `_full.offset_bottom = -16` (`L2027`), `[Hint]` physically blocks `Success 55.9%` (`24`) and `Needs 120 more structural value` (`23`), and cuts off line 2 on `05`/`06`/`27`. **Fix:** Auto-suppress `HintBanner` whenever `_full.visible`; on map view, remove fixed height clip (`fit_content`, anchored `8 px` above `_z4`). |
| **P1-3** | `src/ui/windows/character_window.gd:1029-1031, 3470-3500` | `realm-frames/05-realm4-hoa-than-char.png`, `02`, `03` | **`VITALS` right-edge clip + `THIÊN PHÚ` fold overflow:** 5-element `Hóa Thần` roots widen the left half, clipping `Spiritual [Power]` and `Heart dem[on]` into the scrollbar; multi-line talent strings (`Thiên (base Cực phẩm, Vast-souled)`) push `Đạo tâm`/`Mị lực` off-screen. **Fix:** Keep `Roots` + `Vitals` side-by-side with `76–84 px` compact Root bars + concise purity tags (`94 Peak` / `78 High`), and show 1-line `Thiên ↑` grade pills (full base breakdown already in `breakdown_tip` at `L3497`). |
| **P1-4** | `src/ui/windows/barter_window.gd` | `wave6/27-barter-window.png` | **`R-2` Painted Asset Regression:** All 4 items (`Returning Wake Verse`, `Canh Kim Kinh`, `Phủ`, `Lạc Thiết`) render generic `badge_combat_jian.png` crossed swords instead of their real painted textures already on disk (proven working in `05-inventory.png`). **Fix:** Wire `BarterWindow` item rows to the same painted item/technique icon resolver used by `InventoryWindow`. |
| **P1-5** | `src/ui/greybox/map_screen.gd:1181, 1436-1486, 3133-3240` | `realm-frames/01..06` | **HUD `_z3` `0 px` Z6 collision + per-refresh StyleBox allocation churn:** `_anchor_z6` (`offset_bottom = -132`) physically touches `_z3.offset_top = -132`; `_set_hud_portrait()` calls `_ensure_hud_portrait_aperture` twice per refresh and allocates 3 new `StyleBoxFlat`s (`L3200-3202`) on every turn/map tick without a `realm_index` guard. **Fix:** Resize `_z3` portrait to **`72×90`** (`0.80` aspect, `offset_top = -128`) + `Z6` `offset_bottom = -136` (`8 px` gutter); cache `_hud_portrait_realm_index` (reset on `reset_session()`) and the 3 transparent button `StyleBoxFlat`s once at `_ready()`. |
| **P1-6** | `src/ui/windows/rankings_window.gd:785-815` | `realm-frames/06, 07` | **Per-row scene-tree bloat (`360–600+` nodes) & cramped `30×38` faces:** Each leaderboard row instantiates 6 nested Controls + 1 `AtlasTexture` + 2 `StyleBox`es (1 discarded) while filigree crushes faces to `~20×26 px`. **Fix:** Switch `< 40 px` rows to 1-node `Illustrated.medallion(tex, 32.0)` with 5 cached shared realm-ring `ShaderMaterial`s + `16 px` realm crest in `Stage` (**6× fewer nodes**, zero throwaway allocations, crisp faces). |
| **P1-7** | `src/ui/windows/refining_window.gd`, `src/ui/windows/talisman_screen.gd` | `wave6/23, 24` | **`R-5`/`R-12` Raw `"LT"` shorthand in EN mode:** `135 LT`, `155 LT` (`23`) and `386 LT`, `15 LT` (`24`) regress raw Vietnamese shorthand into English screens. **Fix:** Replace with Spirit Stone icon + localized number (`loc.t()`). |

### `P2` — Visual Craft, Icon Cohesion & UX Clarity (6)
| ID | File / Asset | Screenshot(s) | Exact Issue & Verified Fix |
|---|---|---|---|
| **P2-1** | `assets/ui/ornaments/frame_portrait_realm_4.png` | `realm-frames/05, 06, 07` | **R4 edge contrast on parchment:** Pale ivory clouds & tassels (`#EFE6CE`) blend softly into `#E3D4AE` parchment. **Fix:** Add a crisp `1.5–2 px` dark rosewood/indigo outer contour shadow around R4's outer silhouette. |
| **P2-2** | `src/ui/windows/refining_window.gd`, `talisman_screen.gd`, `succession_screen.gd`, `barter_window.gd` | `wave6/23, 24, 25, 27` | **`R-1` Legacy flat/1-bit icon & raw `✓` leftovers:** `23` uses a flat 16-bit grey anvil (swap to painted `assets/icons/buildings/artifact_forge.png`) + raw `✓`; `24` uses flat orange `sym_talisman.png`; `25` uses 1-bit `☯` title icon (swap to painted `dao_do`/`win_character` medallion); `27` prints raw `✓` beside `seal_jade`. |
| **P2-3** | `src/ui/windows/auction_house.gd` | `wave6/26-auction-house.png` | **Misleading top-bar label:** `"Your Purse: 12,261 · Spendable Purse & Escrow: 139"` reads as if only `139` is spendable (when `12,261` is spendable and `139` is locked escrow). **Fix:** Change top readout to `"Spendable: 12,261 · Locked Escrow: 139"`. |
| **P2-4** | `src/ui/windows/talisman_screen.gd` | `wave6/24-talisman-screen.png` | **`R-3` 75% right-side empty cream void:** Full-width talisman rows leave ~75% blank cream on the right. **Fix:** Structured 2-zone horizontal row (`[Art | Name + Element + Effect/Lock | Right-aligned Tier/Stock + Inline Draw CTA]`, `+40%` `en_PSEUDO` safe). |
| **P2-5** | `src/ui/windows/refining_window.gd` | `wave6/23-refining-window.png` | **Tight 2-row base list at `720p`:** `TARGET & MODE` shows only ~2 forged base rows (`Phi Kiếm`, `Ấn`). **Fix:** Tighten top strip padding `~12 px` so `>= 3–4` bases scan comfortably without scrolling. |
| **P2-6** | `src/ui/windows/sect_window.gd` | `realm-frames/04-realm3-nguyen-anh-sect.png` | **Carry-over copy nit:** `Founded` tile still prints redundant `"founded yr 120"` beneath `"Founded"` (trim to `"Yr 120"`). |

### `P3` — Minor Copy & Polish Nits (4)
| ID | File | Screenshot(s) | Exact Issue & Verified Fix |
|---|---|---|---|
| **P3-1** | `auction_house.gd`, `barter_window.gd` | `wave6/26, 27` | Cryptic `"Plain"` format button (align to Market's `"1,000"` pill) + mixed VI rarity tags (`Cực`, `Hạ`, `Phàm`) in EN mode. |
| **P3-2** | `refining_window.gd` | `wave6/23-refining-window.png` | Soul-Imprint helper says *"saves ~50–65% spirit stones on grade-elevated forges"* directly under a `155 LT` button that costs *more* than `135 LT` Unbound at T1 — clarify in 4 words (*"saves at T2+ grade-up"*). |
| **P3-3** | `succession_screen.gd` | `wave6/25-succession-screen.png` | Minor EN/VI mix: `Nascent Soul` in Epitaph vs `Luyện Khí Tầng 7` on Heir card (align consistently per `han-viet-terminology.md`). |
| **P3-4** | `talisman_screen.gd` | `wave6/24-talisman-screen.png` | Add subtle `1 px` antique-brass rim to plain dark-brown talisman name plaques (`Hỏa Cầu Phù`, `Kim Cương Phù`) to match Rosewood furniture craft. |

---

## 4. Recommended Surgical Fix Batch (3 Strictly Disjoint Lanes)

If landing these fixes as a quick clean-up commit before final sign-off:
1. **Lane F1 (`illustrated.gd`, `map_screen.gd`, `window_host.gd`, `frame_portrait_realm_4.png`)**: Pure 3-node `Illustrated.realm_portrait_frame()` (`0.70–0.88` aspect) + 5 cached medallion ring `ShaderMaterial`s; `_z3` `72×90` (`offset_top = -128`) + `Z6` `-136` + `_hud_portrait_realm_index` cache; `HintBanner` auto-suppress on `_full` & `fit_content` above `_z4`; `WindowHost._holder` viewport clamp + `clip_contents = true`; `1.5–2 px` dark contour on `frame_portrait_realm_4.png`.
2. **Lane F2 (`rankings_window.gd`, `character_window.gd`, `sect_window.gd`)**: `Vấn Đỉnh Bảng` P0 collapse fix (drop `Realm` column, embed `16 px` crest in `Stage`, dedupe `_podium`, compact `15.3M` / italic `#5B4B3A` `11.9M`, cell `clip_text` + no-wrap, `32×32` circular realm medallions for table rows); `CharacterWindow` `88×112`–`92×116` vertical portrait + 1-line `THIÊN PHÚ` grades + compact `76–84 px` Root bars fixing `05` `VITALS` right-clip; `SectWindow` `"Yr 120"`.
3. **Lane F3 (`barter_window.gd`, `refining_window.gd`, `talisman_screen.gd`, `auction_house.gd`, `succession_screen.gd`)**: Fix `27-barter` painted item art (`R-2`), `23`/`24` raw `"LT"` + flat anvil/`sym_talisman` + 2-zone Talisman rows, `25-succession` `☯` title icon, and `26-auction` `"Spendable: 12,261 · Locked Escrow: 139"` + `"Plain"` toggle parity.
