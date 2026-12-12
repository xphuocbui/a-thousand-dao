# Clean-Room UI / Visual / Art / Accessibility Polish Audit — *Ten Thousand Daos*

- **Auditor:** `@ui-visual-auditor`
- **Scope:** Live UI code (`src/ui/`), theme & symbol registries (`assets/ui/`, `assets/data/ui_*.json`), art/portrait/icon assets (`assets/portraits/`, `assets/art/`, `assets/icons/`, `assets/map/`, `assets/illustrations/`), Compendium site (`site/`, `tools/site/`), and visual inspection of screenshots (`production/qa/evidence/`).
- **Method:** Zero-bias clean-room audit from first principles on current `HEAD` (no prior polish backlog/audit docs consulted).

---

## Executive Diagnosis

*Ten Thousand Daos* already achieves a remarkably cohesive, commercial-grade visual identity: the **Carved Rosewood & Brass** campaign-table theme (`RosewoodTheme`), painted near-zoom diorama continent (`map_view.gd`), xianxia portrait direction, `SideTreeView`, and `TribulationScreen` all read with genuine craft, and core asset integrity is very high (`0` missing named-cast base portraits across `1,994` historical characters, `0` missing place paintings across `1,494` places, and `0` broken `ui_symbols.json` / `kit.json` links). However, a small cluster of **high-ROI `$0` UI/UX defects** and **targeted accessibility/art gaps** visibly undercut polish in everyday play: (1) **colourblind mode (`red_green`) is systematically bypassed** in `LinkStyle` plus 11 major windows/HUD widgets (`Province`, `Economy`, `Sect`, `Relationships`, `Outliner`, `Abode`, `CentreWindow`, `Beasts`, `Refining`, `WayGraph`, `Tribulation`), (2) several flagship screens suffer from **layout/sizing rough edges**—most notably the Đạo Đồ node hover card inflating to viewport height with ~65% empty void, the Market `Buy` detail pane omitting item stats/effects (~45% blank parchment), Event Card story prose clipping mid-line inside a 3-line scroll box, and far-zoom map letterbox margins + `THIÊN XU TÔNG` realm/seat label collision—and (3) **four staff combat arts lack icon files** while **77% of generic `type` portrait buckets (102/132) have only 1 variant**, creating visible clone faces across a 5,000-cultivator world. Fixing the `$0` UI/accessibility items and a tiny `[API]` icon/portrait pass will bring visual cohesion across every screen up to the bar already set by the near-zoom map and `SideTreeView`.

---

## Ranked Findings

### UV-01 — Systematic Colourblind Mode (`red_green`) Bypasses Across `LinkStyle`, 11 Core Windows/HUDs, and Compendium Site
- **Proposed Severity:** `P1`
- **Player Impact:** Players who enable `Settings → Colourblind mode: red_green` still encounter raw red-vs-green polarity cues everywhere in core gameplay loops: every tooltipable person/item link (`friend` green vs `hostile` red), Market/Economy cheap-vs-expensive scarcity indicators, Sect standing gauges, Relationships affinity bars, Province/Abode status badges, Outliner readiness pills, Beasts overload/loyalty bars, and Compendium web pages—breaking accessibility parity with `RosewoodTheme` and `UiSymbols`.
- **Exact Verified Evidence:**
  - `src/ui/hud/link_style.gd:35-49` + `assets/data/ui_hud.json:77-120`: `LinkStyle.style_of()` reads hardcoded green/red hexes for `person` (`friend: #5BD66B`/`#1F6B3A`, `hostile: #E5384F`/`#8E1B2A`) and `item` rarity (`2` green vs `6` red) with zero `UiSymbols.is_colourblind()` check.
  - `src/ui/windows/province_window.gd`: `0` colourblind references; 18 hardcoded red/green hexes (`L1784 #14523B`, `L1798 #B52B2B`, `L2885 #1F6E4A`, `L3106 #14523B`, `L2699/2704/2794 #84191B`).
  - `src/ui/windows/economy_window.gd:43-44,1926`: `0` colourblind references; hardcodes `CHEAP_GREEN := Color("#1E5E36")`, `EXPENSIVE_RED := Color("#84191B")`, and scarcity bar `Color("#4EBF6D")` vs `Color("#D9534F")` (visually verified in `production/qa/evidence/ui-ux-overnight/round2_final/18_economy.png`).
  - `src/ui/windows/sect_window.gd:14,561,621,955,1223-1226,1269`: `0` colourblind references; hardcodes `JADE_INK := Color("#1F6B3A")` and standing gauges `#8E1B2A` vs `#1F6B3A`.
  - `src/ui/windows/relationships_window.gd:342-345,389`: `0` colourblind references; hardcodes `#36A864` (positive affinity) vs `#D94A4E` (negative affinity) on the affinity meter.
  - `src/ui/hud/outliner_panel.gd:269,407,569`: `0` colourblind references; hardcodes `#8FD49E` vs `#E06D4A`.
  - Partial CB bypasses in windows that otherwise track `colourblind`: `src/ui/windows/abode_screen.gd:1795,2633,2682,2879,2918,3007` (`#1E5E3A`/`#1F6E4A`/`#14523B` vs `CINNABAR`), `src/ui/windows/centre_window.gd:1095,1783,1789` (`#2E6F4E`/`#6CA876` vs `#B83B35`), `src/ui/windows/beasts_window.gd:37-38,970,1490,2646-2648` (`PILL_CINNABAR` vs `PILL_JADE`), `src/ui/windows/tribulation_screen.gd:1894` (`#2C6E49` vs `CINNABAR`), `src/ui/windows/refining_window.gd:83-84,1385,2972` (local `GRADE_COLORS_PAPER`/`GRADE_BAR_COLORS` copies and `#DB686A`), `src/ui/dao_do/way_graph_view.gd:56-66` (`AFFINITY_COLOUR #7EC8A4` vs `RIVAL_COLOUR #E05A47`), `src/ui/windows/places_panel.gd:118`, `src/ui/windows/inventory_window.gd:1555`.
  - `site/assets/theme.css`: `0` colourblind CSS theme tokens or toggle support.
- **Concrete Fix Proposal:**
  1. Add `cb_paper` / `cb_wood` overrides inside `LinkStyle.style_of()` keyed off `UiSymbols.is_colourblind()`.
  2. Replace all hardcoded red/green polarity & rarity colors in the 11 windows above with centralized `RosewoodTheme` (`SEMANTIC_GOOD_PAPER`/`_CB`, `SEMANTIC_BAD_PAPER`/`_CB`, `rarity_color_paper(idx, cb)`, `rarity_bar_color(idx, cb)`) and `UiSymbols.good_hex/bad_hex` helpers.
  3. Add a simple Okabe-Ito `data-cb="red-green"` attribute toggle in `site/assets/shell.js` + `site/assets/theme.css`.
- **Effort:** `M`
- **Cost:** `$0 in-repo`

---

### UV-02 — Đạo Đồ Floating Node Hover Card Over-Expands to Viewport Height (~65% Empty Void & Bottom Clipping)
- **Proposed Severity:** `P1`
- **Player Impact:** Every time a player hovers a node on the main 8,066-node Đạo Đồ canvas, the floating node card balloons to ~800px tall for just 5 lines of text—creating a giant empty dark slab that obscures a third of the skill tree and clips against the bottom viewport edge. This feels especially jarring right next to `SideTreeView`, whose bottom inspector strip is clean and crisp.
- **Exact Verified Evidence:**
  - Visual inspection of `production/qa/evidence/ui-ux-overnight/round2_final/21_dao_do_map.png`: `Small mark (đạo văn)` card spans from `y ≈ 275` past `y = 1080` (~65% empty dark box below `"Click to plan: 1 point after the plan"`). Compare `22_dao_do_side_trees.png` (compact, polished bottom inspector).
  - `src/ui/dao_do/dao_do_screen.gd:2343-2381` & `2690-2692`: `_card_label()` creates autowrapped `Label`s via `_W.wlbl(..., expand_h=true)`. `_present_card()` measures `_card_box.get_combined_minimum_size().y` synchronously before Godot propagates `inner_w` down to wrapped `Label` children (so wrapped labels report narrow/multi-line inflated heights, clamping `card_h` to `max_h`), then sets `_card_scroll.custom_minimum_size.y = card_h - 24.0` (`L2358`). In `_reposition_card.call_deferred(at)` (`L2366-2381`), `_card_scroll.custom_minimum_size.y` and `_card.custom_minimum_size.y` are never reset to `0.0` before re-measuring, locking the inflated height in place.
- **Concrete Fix Proposal:** Set `l.custom_minimum_size.x = inner_w` (matching `card_w - 24.0`) inside `_card_label()`, and in `_reposition_card()` reset `_card_scroll.vertical_scroll_mode = SCROLL_MODE_DISABLED`, `_card_scroll.custom_minimum_size = Vector2(inner_w, 0.0)`, and `_card.custom_minimum_size = Vector2(card_w, 0.0)` before re-measuring `content_h` (mirroring the proven pattern in `src/ui/tooltip/tooltip_layer.gd:1102-1146`). Re-enable `SCROLL_MODE_AUTO` only when `content_h + 24.0 > max_h`.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### UV-03 — Market `Buy` Selected Panel Omits Item Stats, Effects, Granted Arts & Lore (~45% Blank Dead Space)
- **Proposed Severity:** `P1`
- **Player Impact:** When shopping in a market, selecting an artifact, công pháp manual, pill, or blueprint shows only its name, stock, weight, price breakdown, and a `Buy` button—leaving the bottom ~45% of the right-hand `SELECTED` column blank parchment. Players must awkwardly re-hover rows and wait for tooltips just to learn what an item actually grants or does before spending spirit stones.
- **Exact Verified Evidence:**
  - Visual inspection of `production/qa/evidence/ui-ux-overnight/round2_final/17_market.png`: `SELECTED` pane for `Huyền Thủy Kiên Đạo Bào` stops at `"Need 7 more"`, leaving nearly half the column completely empty. Contrast `15_inventory.png`, which renders a full embedded `ItemCardView` dossier in the exact same right-hand slot.
  - `src/ui/windows/market_window.gd:1330-1423` (`_build_buy_detail`): renders `_add_selected_item_header`, `_add_breakdown_row`, optional bulk stepper, total/after lines, `BuyCommitBtn`, and `_add_inline_refusal_note`, then returns—never rendering `ItemCardView` stats, granted arts, modifiers, or lore in the detail pane (those are built only for hover tooltips at `L2685-2711`).
- **Concrete Fix Proposal:** Below the `Buy` action/refusal row in `_build_buy_detail()` (and `_build_sell_detail()` / Pavilion detail where applicable), embed a compact scrollable `ItemCardView` body showing elements, stats/modifiers, granted arts, and item lore—reusing the existing `ItemCardView` component from `InventoryWindow`.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### UV-04 — Event Card (`CentreWindow`) Story Prose Clips Mid-Line Inside a 3-Line Scroll Box
- **Proposed Severity:** `P1`
- **Player Impact:** Narrative story events are the emotional heartbeat of *Ten Thousand Daos*, yet even a short 4-line opening paragraph gets sliced horizontally right through line 4's ascenders inside a cramped ~3-line scroll box—creating a clipped, unfinished look on every multi-sentence event card.
- **Exact Verified Evidence:**
  - Visual inspection of `production/qa/evidence/ui-ux-overnight/round2_final/01_event_card.png`: line 4 of the story body (`"bến Ngư Ca..."`) is cut vertically in half at the bottom of `BodyScroll`, even though the modal has vertical margin available at 1920×1080.
  - `src/ui/windows/centre_window.gd:607-646` (`fit_height`): `_buttons_scroll` reserves up to `BUTTONS_MAX_VIEWPORT_FRACTION_WIDE` first, squeezing `max_h` for `_scroll` (`L618`), and the overflow guard (`L634-640`) trims `BodyScroll` down toward `BODY_MIN_HEIGHT` before trimming `ButtonsScroll`. Furthermore, `target_h` is not snapped to whole line multiples and has no soft bottom scroll-fade indicator.
- **Concrete Fix Proposal:** Give `BodyScroll` enough baseline headroom on ≥900p viewports to comfortably display 5 full lines before scrolling (balancing `BUTTONS_MAX_VIEWPORT_FRACTION_WIDE` slightly so both prose and 4–5 choices breathe), snap `target_h` to whole line heights (`+ padding`) when scrollable, and add a subtle parchment bottom fade gradient when `BodyScroll` overflows (matching `SuccessionScreen`).
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### UV-05 — Missing Icon Art for 4 Combat Staff Arts (Silently Masked) & 8 Named Legendary Beasts Without Dedicated Cast Portraits
- **Proposed Severity:** `P1`
- **Player Impact:**
  1. Four playable staff combat arts (`staff-sweep-arc`, `staff-ridge-parry`, `staff-earth-pin`, `staff-sky-breaker`) have no icon files in `assets/icons/arts/`. Instead of flagging missing art, `character_window.gd` silently falls back to a generic element/attack icon, making staff loadouts look visually incomplete next to the other 664 bespoke painted art icons.
  2. Eight named historical spirit beasts in `world_history.json` have no individual portrait in `assets/portraits/cast/` and reuse generic family paintings (`assets/portraits/beasts/family_*.webp`, which are also absent from `portraits.json`).
- **Exact Verified Evidence:**
  - Asset audit of `assets/data/combat_library.json` (`668` arts) vs `assets/icons/arts/` (`664` PNGs): exact 4 missing IDs are `staff-sweep-arc`, `staff-ridge-parry`, `staff-earth-pin`, `staff-sky-breaker`.
  - `src/ui/windows/character_window.gd:5257-5289` (`_resolve_art_icon_path`): silently falls back to `elem:<element>` or `sym_atk` when `art:<slug>` is missing.
  - Asset audit of `assets/data/world_history.json` (`44` named beasts) vs `assets/portraits/portraits.json` (`cast`): 8 named legendary beasts (`bach_ho_vuong`, `han_suong_lang`, `thanh_phong_bang`, `xich_diem_loan`, `huyen_bang_quy`, `thuong_hai_giao`, `loi_van_ky`, `bich_lam_dieu`) lack cast portraits; `assets/portraits/beasts/` holds 8 `family_*.webp` files (`family_cattle_turtle`, `family_crane_raptor`, `family_lynx_tiger`, `family_sable_marten`, `family_seal_aquatic`, `family_spirit_bird`, `family_spirit_steed`, `family_wolf_hound`) that are unindexed in `portraits.json`.
- **Concrete Fix Proposal:**
  1. Generate and install the 4 missing staff art icons (`assets/icons/arts/art_staff_*.png`) at `low` quality (`~$0.03` API).
  2. Either generate bespoke portraits for the 8 named historical beasts (`~$0.05` API at `low` quality) so all 44 `world_history` beasts have unique cast art, or explicitly index `beasts` in `portraits.json` if family reuse is intended for those 8.
- **Effort:** `XS`
- **Cost:** `[API ~$0.03–$0.08 at low quality]`

---

### UV-06 — Campaign Map Far-Zoom Craft: Dark Letterbox Void Framing the Ocean, Great Sect Realm vs. Seat Label Overlap, & Forest Province Name Contrast
- **Proposed Severity:** `P2`
- **Player Impact:** At continent-fit zoom (the player's default strategic view), the otherwise gorgeous paper campaign map terminates in a hard rectangular edge surrounded by wide flat dark margins (leaving the bottom-left player portrait floating in dark void), `THIÊN XU TÔNG` collides directly over the `Thiên Xu Tông` place nameplate, and at near zoom several province names (`MẠCH HƯƠNG`, `THỦY XÃ`, `TUYẾT CỐC`) fade into dense green forest canopy.
- **Exact Verified Evidence:**
  - Visual inspection of `production/qa/evidence/ui-ux-overnight/round2_final/10_map_hud.png` (1080p) and `26_720p_hud.png` (720p): sharp rectangular ocean boundary with ~120–380px flat dark margins left/right; `THIÊN XU TÔNG` uppercase realm title directly overlaps `Thiên Xu Tông` nameplate.
  - `src/ui/map/map_view.gd:123-124,321-322,1093-1095`: draws flat `_backdrop_far` (`#141A24`) across `Rect2(Vector2.ZERO, size)` outside `map_rect`.
  - `src/ui/map/map_view.gd:2225-2265` (`_ensure_realm_world_layout`): reserves Great Sect citadel *icons* (`_great_seat_world_rect`) and GP emblems, but does not reserve far-zoom place *nameplates* or suppress identically-named `great_seat` nameplates while the Great Sect realm title is visible.
  - Visual inspection of `production/qa/evidence/ui-polish-overnight/pass-final/map_1080-near_here.png` + `src/ui/map/map_view.gd:2722-2743` (`_draw_province_names`): light-haloed dark ink province watermarks blend into mottled painted forest texture.
- **Concrete Fix Proposal:**
  1. Tile/extend a seamless paper-sea backdrop (matching the far paper map's ocean palette & grain, with a gentle dark-rosewood edge vignette) behind `map_rect` so the continent sits inside an unbroken nautical chart at every aspect ratio (`16:9`, `16:10`, `21:9`).
  2. Suppress a `great_seat`'s far-zoom nameplate when its name matches its Great Sect realm title (or feed `_ensure_realm_world_layout` rects into `_plan_place_labels`'s `taken` set).
  3. Strengthen near-zoom province label legibility over dense canopy (wider soft parchment halo or subtle warm-parchment pill/shadow behind the calligraphic letters).
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### UV-07 — Low Contrast on Metal (`Kim`) Spirit Root Bar (`1.25:1` on Parchment) & Compendium Site WCAG AA / Element Palette Drift
- **Proposed Severity:** `P2`
- **Player Impact:**
  1. On the Character Overview sheet, any cultivator with a Metal (`Kim`) spiritual root sees a pale off-white progress bar on cream parchment that is almost invisible without squinting.
  2. On the web Compendium (`site/`), dimmed captions and crimson accents drop below WCAG AA 4.5:1 contrast on cards, and the CSS Metal element color (`#d6b85a` gold) contradicts the in-game Art Bible §7.5 palette (`#FFFFFF` white).
- **Exact Verified Evidence:**
  - Visual inspection of `11_character_overview.png` and `27_720p_character.png` + `src/ui/windows/character_window.gd:3000-3007`: Metal (`kim`) purity bar uses `Color("#EAE8E2")` fill on `#E3D4AE` parchment (**1.25:1** contrast ratio; `#FFFFFF` is **1.46:1**).
  - `site/assets/theme.css`:
    - `--text-dim (#8f7f6b)` on `--card (#221b16)` = **4.38:1**; on `--card-hover (#2b221c)` = **4.02:1** (fails WCAG AA 4.5:1).
    - `--crimson (#c75d4d)` on `--card (#221b16)` = **4.13:1**; on `--card-hover (#2b221c)` = **3.78:1** (fails WCAG AA 4.5:1).
    - `--el-kim: #d6b85a` (gold) diverges from `RosewoodTheme.ELEMENT_HUES["kim"]` (`#FFFFFF`), and variant element tokens (`bang`, `quang`, `am`, `hon_don`) are missing from `:root`.
- **Concrete Fix Proposal:**
  1. In `character_window.gd:3000-3007`, render Metal (`kim`) root bars with a dark slate-iron fill (`#5B6573` or silver-grey with crisp `#2B2118` border inside the dark trough) so purity % reads effortlessly on parchment.
  2. In `site/assets/theme.css`, raise `--text-dim` to `#A3937D` (≥5.6:1 on `--card`, ≥5.1:1 on hover) and `--crimson` to `#E07A6A` (≥5.7:1 on `--card`), align `--el-kim` to white-silver on dark backing, and add the remaining 4 Art Bible §7.5 element tokens.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### UV-08 — Generic `type` Portrait Clone-Face Repetition (102/132 Buckets Have Only 1 Variant) & Cast Aging Gaps
- **Proposed Severity:** `P2`
- **Player Impact:** In a world of 5,000+ cultivators, whenever the player opens a Sect roster, Rankings list, Market, or Auction House, every ordinary NPC sharing a `(sex, look, dress, tier)` bucket displays the exact same portrait face—breaking immersion in social/sect screens. Additionally, 33 of 246 `featured_cast` characters lack an elder (`__p2`) portrait stage, and ~11 of 16 heroine `P2` portraits reuse a very similar "open-palm cloud aura" pose.
- **Exact Verified Evidence:**
  - `assets/portraits/portraits.json`: `type` has `168` images across `132` buckets (zero missing combos), distributed as **102 buckets with 1 variant**, 24 buckets with 2 variants, and only 6 buckets with 3 variants.
  - `assets/portraits/portraits.json` vs `assets/data/cast_life_events.json` (`featured_cast`, 246 entries) & `assets/data/world_history.json` (`1,833` living people): `0` missing base portraits, `213/246` featured cast have `__p2` (`33` missing), `86/246` have `__p1`; among non-featured living cast, `1,380` lack `__p2`.
  - Visual inspection of `production/qa/evidence/portraits-s4-2026-12-11/qc_01_heroines_16.png`: portrait craft is high and cohesive, but `P2` variants for #01, #03, #05, #06, #07, #08, #12, #13, #14, #15, #16 share a noticeably templated palm-up cloud pose.
- **Concrete Fix Proposal:** Run a focused `[API low]` portrait expansion batch:
  1. Expand the highest-frequency `type` buckets (`loose`, `minor_*`, and the 7 Great Sects' `youth`/`prime` `low` tier) from 1 → 3 variants (~140–200 portraits, `~$0.90–$1.20` at `low` quality).
  2. Paint the 33 remaining `featured_cast` `__p2` elder portraits (`~$0.20` at `low` quality), varying pose/framing cues in the `P2` prompt template to avoid repetitive open-palm hands.
- **Effort:** `M`
- **Cost:** `[API ~$1.10–$1.50 at low quality]`

---

### UV-09 — Fight Screen Floating Damage Numbers Overlap Portrait Top Frame & Asymmetric Formation Header Wrapping
- **Proposed Severity:** `P2`
- **Player Impact:** During active combat and at KO freeze-frame, floating damage callouts stack right over the top border of the fighter's portrait frame, visually muddying the portrait bezel; meanwhile, longer formation names wrap onto 2 lines on one side while the opposing side stays 1 line, creating subtle vertical imbalance across the two formation panes.
- **Exact Verified Evidence:**
  - Visual inspection of `production/qa/evidence/ui-ux-overnight/round2_final/23_fight_live.png`: `-241`, `-29`, and `-90` sit directly across the top crimson/brass border of `Vô Danh`'s portrait; right-side `FORMATION · Three Flowers at the Crown · laid 100 %` wraps onto 2 lines while left-side `Long Serpent Line` fits on 1 line.
  - `src/ui/fight/fight_screen.gd:7458-7479` (`float_number_origin_y`): computes `top_ref_y - lift_px` (`24px`), then clamps it downward to `min_y = duel_top_local + font_height + 6.0`, forcing the text baseline directly over the portrait top border when the portrait sits near the top of `DuelScrollPanel`.
- **Concrete Fix Proposal:** Offset floating combat numbers inward toward the arena side of the portrait (e.g. `portrait_inner_edge ± 18px` inside the duel backdrop rather than directly above the portrait top bezel) so numbers float cleanly against the darkened duel scroll without colliding with the portrait frame; lock both formation title headers to a single clipped line (with full-name tooltip) or uniform 2-line min-height.
- **Effort:** `XS`
- **Cost:** `$0 in-repo`

---

### UV-10 — Search, `Ctrl+F`, and Sort Ergonomics Gaps in Long-List Windows
- **Proposed Severity:** `P2`
- **Player Impact:** While `Inventory`, `Market`, `Economy`, `Places`, and `Relationships` offer crisp search + `Ctrl+F` + filter + sort controls, several equally list-heavy windows drop these affordances—most acutely `Sect` (finding a specific elder or rival among 50–150+ members in a Great Sect), `Quests`, `Barter`, `Auction`, and `Beasts`.
- **Exact Verified Evidence:**
  - Static ergonomics matrix across all 17 list windows (`src/ui/windows/*.gd`):
    - `sect_window.gd`: **no search `LineEdit`**, **no `Ctrl+F`**, **no sort**.
    - `quests_window.gd`: **no search**, **no `Ctrl+F`**, **no sort**.
    - `barter_window.gd`, `auction_house.gd`, `beasts_window.gd`: have search `LineEdit`, but **no `Ctrl+F` focus shortcut** and **no sort selector**.
    - `news_window.gd`, `rankings_window.gd`: have search + `Ctrl+F`, no sort toggle.
- **Concrete Fix Proposal:** Add a lightweight `Ctrl+F` handler to `barter_window.gd`, `auction_house.gd`, and `beasts_window.gd`; add a compact name/rank search bar + sort (`Realm`, `Rank`, `Attitude`) to `sect_window.gd`'s roster tab; add a sort dropdown (`Expiry`, `Reward`, `Realm`) to `quests_window.gd`.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### UV-11 — Unclear Interactive Affordances & Semantic Color Mismatches (`Abode`, `Succession`, `Codex`, `Tribulation`)
- **Proposed Severity:** `P2`
- **Player Impact:** Small chrome inconsistencies create momentary hesitation: players cannot tell which Abode tab/section is active, `SuccessionScreen`'s unselected radio options (`Female`, `Self-made`) look like static non-clickable text next to bright cinnabar buttons, `Codex` paints the positive `Known` state in warning-red cinnabar, and `TribulationScreen`'s boss pool cuts cards in half at the bottom edge with no scroll-fade cue.
- **Exact Verified Evidence:**
  - `src/ui/windows/abode_screen.gd:789-805` + `20_abode.png`: the `Home | Caps | Build a work | Works (0) | Monument` jump bar styles all 5 buttons identically with no active-section cue while `Monument` and `Build a work` are simultaneously visible on screen.
  - `src/ui/windows/succession_screen.gd:864-891` + `06_succession.png`: unselected gender/birth-mode toggles use `&"TextButton"` (borderless plain text) next to `&"CommitButton"` (`Male`, `Fated`), unlike `src/ui/windows/game_menu.gd:1059-1060`, which uses bordered wood-plaque `&""` buttons for unselected toggles.
  - `src/ui/windows/codex_window.gd:404` + `05_codex.png`: renders the positive `Known` status label in `Illustrated.CINNABAR` (`#84191B`, elsewhere used for warnings/refusals).
  - `production/qa/evidence/ui-ux-overnight/round2_final/02_tribulation.png`: bottom row of 3 boss pool cards clips sharply below `Weight 1.0 (11.1%)` with no fade cue (unlike `06_succession.png`).
- **Concrete Fix Proposal:** Switch `SuccessionScreen`'s unselected radio toggles from `&"TextButton"` to standard `&""` buttons (matching `game_menu.gd`); tint `CodexWindow`'s `Known` badge with `RosewoodTheme.semantic_good_paper(colourblind)` (or gilt seal); add an active/current-section brass underline or highlight to `AbodeScreen`'s section-jump bar; add the same soft bottom scroll-fade strip used by `SuccessionScreen` to `TribulationScreen`'s boss pool.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### UV-12 — Sub-Minimum `10–11px` Font Overrides & Character Overview `THIÊN PHÚ` Bottom Row Slicing
- **Proposed Severity:** `P3`
- **Player Impact:** A handful of micro-labels drop down to `10–11px` (below the theme's `small: 14px` standard), hurting crispness on `1280×720` laptop displays; additionally, on the Character Overview sheet, the bottom two innate talent cards (`Đạo tâm`, `Mị lực`) are sliced below the fold even at `1920×1080`, requiring a scroll just to see the last 2 of 6 core attributes.
- **Exact Verified Evidence:**
  - Static scan found 23 `font_size <= 11` overrides: `src/ui/windows/character_window.gd:3143,3291` (`10px`), `2815,3164,3304,3319` (`11px`); `src/ui/fight/fight_screen.gd:5569,7986,8030,8246,8593,8654,8681,9505,9507` (`11px`); `src/ui/windows/map_context_menu.gd:164,441,457,467` (`11px`); `src/ui/audio/music_player_widget.gd:282,333,377` (`11px`); `src/ui/windows/game_menu.gd:1756` (`11px`).
  - Visual inspection of `11_character_overview.png` (1080p) and `27_720p_character.png` (720p): `THIÊN PHÚ` shows 4 of 6 cards (`Ngộ tính`, `Căn cốt`, `Thần hồn`, `Khí vận`) while `Đạo tâm` and `Mị lực` are clipped at the bottom edge.
- **Concrete Fix Proposal:** Raise `10–11px` overrides to a `12px` hard floor (`13px` for headers/context menu rows); reduce portrait height by ~16px or tighten `THIÊN PHÚ` tile vertical padding in `character_window.gd` so all 6 innate stats fit unclipped at 1080p.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### UV-13 — HiDPI (`2560×1440` / `4K`) Nine-Slice Theme Chrome Upscales `_1x` Textures Despite Shipped `2x` Masters
- **Proposed Severity:** `P3`
- **Player Impact:** On `2560×1440` (`UiScale.factor` = `1.333×–2.0×`) and `3840×2160` (`2.0×–3.0×`) monitors, fonts and vectors stay razor-sharp, but carved rosewood window frames, brass plaques, tooltip borders, and top-bar strips slightly soften because the theme always binds `_1x` textures even though 2× PNG masters already sit in `assets/ui/`.
- **Exact Verified Evidence:**
  - `src/ui/hud/ui_scale.gd:21-42` computes `factor = 1.333` (`1440p @ 100%`), `2.0` (`1440p @ 150%` & `4K @ 100%`), `3.0` (`4K @ 150%`).
  - `src/ui/theme/rosewood_theme.gd:3-5,671-678` hardcodes `_one_x()` (`*_1x.png`) for all 12 `kit.json` pieces; `assets/data/ui_hud.json:19-22` hardcodes `topbar_*_1x.png`. All 12 `2x` source PNGs already exist on disk in `assets/ui/`.
- **Concrete Fix Proposal:** When `UiScale.factor(...) >= 1.5`, load crisp 2× textures (with `texture_margin` / `draw_center` adjusted for 2× scale) or enable mipmapped 2× textures scaled via a HiDPI theme variant.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### UV-14 — Uncompiled Đạo Đồ Icon Source Directory (`assets/icons/dao_do/_src/`, 25.0 MB / 1,868 Files) Resides Inside `assets/`
- **Proposed Severity:** `P3`
- **Player Impact:** No direct in-game visual defect, but shipping 1,868 redundant raw `.webp` icon sources alongside the compiled 4-sheet WebP atlas (`assets/icons/dao_do/game/di-sheet-0..3.webp`, 8.5 MB) bloats repository/import overhead and—if not excluded in export presets—adds 25 MB of dead weight to builds (cross-flagging for `@tech-release-auditor` `.pck` verification).
- **Exact Verified Evidence:**
  - `assets/icons/dao_do/game/` contains `di-sheet-0..3.webp` (`8.56 MB`) + `icons.json` (`8,066` node mappings across `1,693` atlas icons, `0` missing).
  - `assets/icons/dao_do/_src/` contains `1,868` files totaling `25.02 MB` directly inside `res://assets/`.
- **Concrete Fix Proposal:** Verify `export_presets.cfg` excludes `assets/icons/dao_do/_src/*`, or move `_src/` out of `assets/` into `tools/asset-pipeline/` (matching other art build pipelines).
- **Effort:** `XS`
- **Cost:** `$0 in-repo`

---

## Verified Visually Strong Areas

The following areas were thoroughly inspected in live code, assets, and screenshots and verified as **genuinely strong** (no polish work needed beyond targeted items above):

1. **Carved Rosewood & Brass Visual Identity (`RosewoodTheme`, `assets/ui/kit.json`, `ui_hud.json`):** Remarkably cohesive across HUD, side windows, event modals, combat, and full-screen views. `12/12` kit pieces, `206/206` `ui_symbols.json` entries, `26/26` CB symbol variants, and `6/6` ornaments resolve with `0` missing files. Primary text contrast exceeds WCAG AAA (`ink` on `parchment` `10.72:1`; `bone` on `rosewood` `11.97:1`; `gilt` on `parchment` `6.24:1`; `brass` on `rosewood` `7.01:1`).
2. **Painted Near-Zoom Diorama Continent & Place Art (`map_1080-near_here.png`):** Genuine showcase visual quality. `1,494/1,494` continent places have painted banners (`assets/art/places/*.webp`), `113/113` v2 tagged biome tile cards (`assets/art/tiles/*.webp`) have `0` missing files, `55` Great Project stage illustrations exist in `assets/illustrations/great_projects/`, and bold Style-G settlement silhouettes read crisply at a glance.
3. **Portrait Art Quality & Named Cast Completeness (`qc_01_heroines_16.png`, `qc_04_type_high_24.png`):** Cohesive, evocative xianxia painterly style; `1,994/1,994` historical cast people + `16/16` timed arrivals + `30/30` Heavenly Tribulation boss phase portraits (`15` bosses × 2 phases) are installed with `0` missing base portraits (no unintended `PlaceholderArt` anywhere in the named cast).
4. **Core Icon Library Completeness:** `731/731` named items, `32/32` artifact bases, `28/28` herbs, `25/25` materials, `34/34` pills, `14/14` treasures, `12/12` talismans, `151/151` traits, `21/21` province buildings, `8/8` spirit insects, and `8,066/8,066` Đạo Đồ nodes (`game/icons.json`) all resolve cleanly.
5. **Responsive `UiScale` & `1280×720` Compact HUD Adaptation (`26_720p_hud.png`, `src/ui/hud/ui_scale.gd`):** Cleanly enforces the never-smaller-text rule across `1280×720`, `1600×900`, `1920×1080`, `2560×1440`, ultrawide `3440×1440`, and `4K`; compact 2-column right icon rail and icon-only `MusicPlayerWidget` at `720p` are crisp, with zero oversized fixed `custom_minimum_size` traps (`>= 800w / 650h`).
6. **Reduced Motion Coverage & Full-Screen Craft (`SideTreeView`, `TribulationScreen`, `FormationBoard`):** `36` UI scripts plus every time-animated shader (`dao_do_sky`, `duel_scroll_backdrop`, `vfx_*`, `canvas_map_terrain`, `map_essence_weave`) and Compendium `theme.css` (`prefers-reduced-motion`) honor `reduced_motion` (only audio volume fade tweens in `audio_cue_router.gd` / `music_director.gd` omit it, which are non-visual). `SideTreeView` (`22_dao_do_side_trees.png`) and `TribulationScreen` (`02_tribulation.png`) exhibit standout layout polish.
7. **Nested Tooltips (`TooltipLayer`) & Compendium Site Static Integrity:** `TooltipLayer` cleanly supports lock modes, viewport/cascade clamping, and scrollable body height-fitting (`_fit_view_height`); all 8 Compendium HTML pages include `viewport`, `lang`, `focus-visible`, `prefers-reduced-motion`, and `0` broken static asset references.
