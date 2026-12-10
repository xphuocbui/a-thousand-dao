# UI/UX Strategy & Overnight Execution Plan — Vic3/EU5 Inline Symbols, Eye Candy & Window Polish

**Date:** 2026-12-11  
**Branch / Worktree:** `feat/ui-ux-windows-symbols-eyecandy` (`C:\Users\xphuo\.t3\worktrees\my-game\feat-ui-ux-windows-symb-c16644a8b8961277`)  
**Engine:** Godot 4.7.1 (pinned `docs/engine-reference/godot/VERSION.md`)  
**Inputs:**  
- [Phase 1 UI/UX Codebase Audit](file:///C:/Users/xphuo/.t3/worktrees/my-game/feat-ui-ux-windows-symb-c16644a8b8961277/production/qa/ui-ux-overnight-review-2026-12-11.md) (49 UI surfaces + Godot 4.7.1 engineering spec)  
- [Phase 1 Art & Asset Pipeline Audit](file:///C:/Users/xphuo/.t3/worktrees/my-game/feat-ui-ux-windows-symb-c16644a8b8961277/production/qa/ui-ux-overnight-assets-2026-12-11.md) (Art Bible compliance, pixel/alpha audit, Tier A/B taxonomy, Track 1/2 budget)  
- 30 baseline screenshots in `production/qa/evidence/ui-ux-overnight/baseline/`

**Target Bar:** Paradox grand-strategy caliber (**Victoria 3 / Europa Universalis V**) within the **Rosewood Campaign Table** Art Bible (`design/art/art-bible.md`):
- Inline painted symbols woven into prose, stats, costs, deltas, and nested `[[term]]` tooltips across every high-touch surface.
- Lush painted chrome, realm crests, portraits, seals, and event vignettes replacing flat parchment/text walls.
- Zero layout clipping, raw developer IDs, kanji alert glyphs, modal overlap, or magenta `PlaceholderArt` textures across `1600×900`, `1920×1080`, and `1280×720` in `en`, `vi`, and `zh_CN`.

---

## 1. Critical Baseline Defects (Fix First in Wave 0 / Wave 1)

Direct inspection of the 30 baseline screenshots uncovered 9 live defects that must be explicitly fixed and verified with before/after screenshots:

1. **`AlertRow` Raw Kanji + Window/Modal Overlap** (`src/ui/hud/alert_row.gd`, `src/ui/greybox/map_screen.gd:8963-8998`)  
   - **Observed:** `02_hud_alerts_toasts.png` renders raw CJK kanji (`壽`, `圖`, `苗`, `血`, `毒`, `魔`, `鼎`, `獸`, `陣`, `雷`, `宗`, `卷`) on flat rectangles; `17_market.png`, `18_barter.png`, `26_menu_settings.png`, `28_sect.png`, `29_relationships.png`, `30_character_overview.png` show `_alert_row` (`z_index = 35`) overlapping open windows and the Settings modal (`_position_alert_row()` only checks `_full.visible or _dim.visible`, ignoring `_menu`, `_panel`, `_places`, and leaving `_alert_row` visible over `_win`).  
   - **Fix:** Replace all kanji with painted `UiSymbols` icons inside carved-brass/lacquer pennants; hide `_alert_row` whenever `game_menu`, modal overlays, `_full`, `_panel`, or `_places` is open, or whenever `_win` intersects the alert band; invoke `_position_alert_row()` on every window/modal open and close.

2. **`InventoryWindow` Left-Pane Horizontal Clipping** (`src/ui/windows/inventory_window.gd:249-261`, `08_inventory.png`)  
   - **Observed:** Item cards in the left pane are cut in half horizontally by the `Selected` right pane (`use_side(236 if compact else 360)` leaves less width than the grid's minimum columns while `scroll.horizontal_scroll_mode = SCROLL_MODE_SHOW_NEVER`).  
   - **Fix:** Compute responsive column count and card `custom_minimum_size.x` dynamically from actual left-pane width on layout/resize (via `HFlowContainer` or dynamic `GridContainer.columns`) with `clip_contents` and safe margins so zero item cards clip at `1600×900`, `1920×1080`, or `1280×720`.

3. **Missing `achievement_earned.png` Causing Magenta Stripes** (`src/ui/hud/toast_stack.gd:23`, `src/ui/windows/codex_window.gd:16`, `15_codex_achievements.png`)  
   - **Observed:** `res://assets/icons/ui/achievement_earned.png` is missing on disk, triggering magenta `PlaceholderArt` stripes in Codex Achievements and ToastStack.  
   - **Fix:** Paint `assets/icons/ui/achievement_earned.png` in Track 2B (golden laurel & cinnabar-tasseled jade seal) and route via `UiSymbols` with `ResourceLoader.exists()` validation.

4. **Missing Barter Icon + Raw Developer Text Across Fixtures & Live UI**  
   - **Observed:**  
     - `18_barter.png`: magenta `PlaceholderArt` stripes on a Barter fixture item (`missing_icon_placeholder.png` also referenced in `refining_window.gd:4495,4577`), plus raw dev text `V_npc`, `V_app`, `V_appraised`, and `(#30 Rule 9)` (`barter_window.gd:43,1317,1324,2123`).  
     - `24_auction.png`: raw `V_appraised` text (`auction_house.gd:582,616,645`).  
     - `25_tribulation.png`: raw IDs `ngu_hanh_tran`, `iron-spark`, `loi_phu` rendered in Setup summary.  
     - `13_news_chronicle.png`: raw node ID `N-lang_dao-03` in Chronicle text.  
   - **Fix:** Replace all missing/placeholder icon paths with valid `res://assets/icons/items/...` paths; replace `V_npc`, `V_app`, `V_appraised`, and `(#30 Rule 9)` in GDScript/`en.po`/`vi.po` with clean player-facing copy (`Appraised Value`, `Offer Value`, `Equipped gear cannot be offered`); resolve every formation/art/talisman/place ID through localized display-name helpers.

5. **3 Missing Z2 Right Dock Medallions** (`assets/data/ui_windows.json`, `src/ui/greybox/map_screen.gd`, `01_map_hud.png`)  
   - **Observed:** `quests` (`J`), `news` (`N`), and `codex` (`X`) lack `win_*.png` medallions, rendering glaring blank buttons beside the 9 painted medallions.  
   - **Fix:** Paint `win_quests.png`, `win_news.png`, and `win_codex.png` (Track 2B) in `gen_ui_icons.py` brass-enamel style and wire all 13/13 Z2 dock buttons via `ui_windows.json` + `ui_symbols.json`.

6. **`CentreWindow` (Events) Zero Art + Top-Clipped Choices + Plain Text** (`src/ui/windows/centre_window.gd`, `03_event_card.png`)  
   - **Observed:** Zero art, choice buttons clipped at the top scroll boundary, monochrome always-costs/outcomes, and hardcoded `Loc.lang() ==` EN/VI branches.  
   - **Fix:** Add a `140px` framed event illustration header (`PortraitPicker.place_painting` + dark gradient scrim + category seal + `56px` NPC portrait medallion on Mercy/NPC events); fix `ScrollContainer` margins/anchoring so choices never clip; render prose & choice cost/reward pills with `UiSymbols` (`_UI.rtxt`) + `Loc.t()`.

7. **`TalismanScreen` Duplicate Back Button + Raw `[!]`/`[i]` + Text Preview** (`src/ui/windows/talisman_screen.gd:919`, `23_talismans.png`)  
   - **Observed:** Renders both `FullScreenHost`'s `"← Back to map"` and `T1Header`'s `"← Return to Map"` (`BackBtn`), raw `[!]`/`[i]`, and a plain-text Draw Preview.  
   - **Fix:** Remove duplicate `BackBtn` inside `T1Header` (delegate return navigation to `FullScreenHost`); replace `[!]`/`[i]` with `status_warn.png` / `UiSymbols`; add painted icons to T1 chips and Seal tab (`status_lock.png`); rebuild Draw Preview with `talisman_*.png` artwork, visual grade/success bar, and `UiSymbols` cost/ink pills.

8. **`GameWindow` Reply Strip `×` Button Vertical Stretch** (`src/ui/windows/game_window.gd:126-135`, `09_person_window.png`)  
   - **Observed:** `_dismiss_btn` inside `rrow` (`HBoxContainer`) stretches vertically across the entire multi-line reply strip.  
   - **Fix:** Set `_dismiss_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER` (`32×32`) so it stays a crisp centered square button.

9. **`TooltipLayer` Nested Tooltips Lack Paradox Visual Hierarchy** (`src/ui/tooltip/tooltip_layer.gd`, `27_nested_tooltips.png`)  
   - **Observed:** Plain ink-on-parchment header with no concept icon, no dark rosewood plaque, no brass lock pin, monochrome breakdowns, and plain underlined `[[term]]` links.  
   - **Fix:** Upgrade `TooltipLayer` with optional dark rosewood header banner + `28×28` icon, `tooltip_pin_brass_1x.png` lock pin, `16×16` inline icons on `[[term]]` links (preserving O(1) `_view_links` and `words(i)`), and `UiSymbols` + jade/cinnabar breakdown coloring.

---

## 2. Pillar 1 — `UiSymbols`, `_UI.rtxt()`, Godot 4.7.1 & L10N Safety

### 2.1 `UiSymbols` Registry (`src/ui/theme/ui_symbols.gd` + `assets/data/ui_symbols.json`)
Pure `RefCounted` presentation module (`class_name UiSymbols`) with **zero** `GameSession`, `WorldDB`, or `Terminal*` imports (compliant with ADR-0006 `ui_frontend_rule_test.gd`):

- **Public API:**
  - `UiSymbols.tex(id: String, cb: bool = false) -> Texture2D` — cached once, zero per-frame alloc, auto-swaps `_cb` when `colourblind == "red_green"`.
  - `UiSymbols.path(id: String, cb: bool = false) -> String` — validates `ResourceLoader.exists(p)`; never returns broken paths or triggers `PlaceholderArt`.
  - `UiSymbols.bb(id: String, px: int = 18, cb: bool = false) -> String` — returns `[img width=<px> height=<px> valign=center]res://...[/img]`, or `""` if missing.
  - `UiSymbols.inline_chip(id: String, text: String, px: int = 18, cb: bool = false) -> HBoxContainer` — lightweight icon+label pair for headers/buttons.
  - `UiSymbols.populate_rtl(rtl: RichTextLabel, spec_text: String, font_size: int, on_paper: bool, cb: bool)` — expands `{sym:id}` / `{sym_id}` tokens using `rtl.add_image(...)`.
  - `UiSymbols.auto_decorate_line(line: String, on_paper: bool, cb: bool) -> String` — highlights positive/negative deltas in Art Bible semantic colors (`#14523B` / `#84191B` on paper; `#5BD66B` / `#E5384F` on wood; CB `#1B5A8C` / `#8F3500`) and prefixes recognized stat/currency icons.
  - `UiSymbols.escape_bbcode(s: String) -> String` — `s.replace("[", "[lb]")` before interpolating any localized/entity string.
  - `UiSymbols.term_icon_id(term_key: String) -> String` — maps `ui_terms.json` keys (`linh_thach`, `linh_khi`, `dong_phu`, `tu_vi`, `dot_pha`, `binh_canh`, `canh_gioi`, `luyen_khi`, `tho_nguyen`, `mua`, `linh_can`) to symbol IDs for automatic `[[term]]` iconization.
- **Tier A Immediate Wiring (`$0` on disk) + Dynamic Prefixes:**
  - **HUD & Seasons (`assets/icons/hud/`):** `lt`, `lifespan`, `cultivation`, `rating`, `renown`, `sect`, `season_{spring,summer,autumn,winter}`.
  - **Talents (`assets/icons/ui/tp_*.png`):** `tp_{can_cot,ngo_tinh,than_hon,dao_tam,khi_van,mi_luc}`.
  - **Ties (`assets/icons/ui/tie_*.png`, `128×128` — fix `ui_windows.json` away from 64px `ties/`):** `tie_{kin,master,disciple,ket_nghia,dao_lu,companion,friend,rival,debt,enmity,feud}`.
  - **Province / Sect / Bubbles / Windows (`assets/icons/ui/`):** `prov_{pop,dev,access}`, `sect_{founded,members}`, `bubble_{abode,explore,market,people,sect,work}`, `win_*`.
  - **Dynamic Prefixes (2,300+ assets):** `elem:`, `realm:`, `trait:`, `building:`, `status:`, `buff:`, `debuff:`, `stance:`, `counter:`, `effect:`, `ward:`, `insect:`, `trade_good:`, `item:`, `art:`, `tech:`, `place:`.

### 2.2 Godot 4.7.1 `RichTextLabel`, `crawl_ui.gd`, `UiScale` & L10N Rules
- **Godot 4.7.1 `add_image`:** Pass `float` width/height (`rtl.add_image(tex, float(px), float(px), Color.WHITE, INLINE_ALIGNMENT_CENTER)`). Never use removed `UPDATE_WIDTH_IN_PERCENT`.
- **`_UI.rtxt()` (`src/ui/windows/window_ui_helpers.gd`) + `RosewoodTheme` (`PaperRichText` / `WoodRichText`):**
  - **Wrapped paragraph (`VBoxContainer`):** `bbcode_enabled = true`, `fit_content = true`, `scroll_active = false`, `autowrap_mode = TextServer.AUTOWRAP_WORD_SMART`, `size_flags_horizontal = Control.SIZE_EXPAND_FILL`.
  - **Single-line chip/cell (`HBoxContainer` / `HFlowContainer`):** `autowrap_mode = TextServer.AUTOWRAP_OFF`, `size_flags_horizontal = Control.SIZE_SHRINK_BEGIN` so intrinsic `get_content_width()` never collapses to `zero_size` in `crawl_ui.gd`.
  - **Never** set `rtl.tooltip_text` or pass a tooltip arg to `push_meta()` (triggers `builtin_tooltip_text` in `crawl_ui.gd`); always use `TooltipLayer.set_tip()`. Set `accessibility_name` to full spoken text on icon+number chips.
- **`UiScale` (`75%–150%` & 4K):** Compute `px = clampi(roundi(font_size * 1.15), 14, 28)` — never multiply by `UiScale.factor()`. Enforce `TEXTURE_FILTER_LINEAR_WITH_MIPMAPS`.
- **L10N Safety (`en`, `vi`, `zh_CN`, `en_PSEUDO`):** Never put `res://` paths or `[img=...]` inside `.po` or `assets/data/l10n/*.json`. Compose icons in GDScript or via `{sym_*}` underscore tokens (preserved intact by `Loc._pseudo_re`). Add new translation keys strictly to `en.po` and `vi.po` only — never hand-edit `zh_CN` (`.agents/rules/l10n-zh-sync.md`).

---

## 3. Pillar 2 — Hybrid Asset Expansion (Art Bible §4/§7 Compliant)

All new assets strictly obey `design/art/art-bible.md`:
- **Palette & Hard Bans:** Rosewood `#2A1A12` (max `#40291B` under bone `#E8D9B5`); Parchment `#E3D4AE` (min `#D8C7A0` under ink `#2B2118`); Brass `#C9A25A` **banned on parchment** (use Gilt `#5E4316`) and **never a bar fill**; Cinnabar `#84191B` **commit buttons & underlined links only**; Element symbols strictly on `#0B0D10` + `#1E2227` dark backing; `kim` strictly silver-white `#FFFFFF` (no gold); Lifespan warnings paired with hourglass; Ward shields hatched/chamfered.
- **Format:** `PNG`, sRGB, 8-bit `RGBA`, straight alpha, no ICC profile, lowercase `snake_case`, `border_alpha == 0` with `~10%` margin.

| Track | Script & Method | Cost | Deliverables & Output Paths |
|---|---|---:|---|
| **Track 1: Deterministic PIL+NumPy** | `tools/asset-pipeline/icons/gen_inline_symbols.py` (`256×256` 4× SSAA -> `64×64` RGBA + QC sheet `production/qa/evidence/ui-symbols-inline-qc.png`) | **$0.00** | **22** Element Emblems (`assets/icons/symbols/elem_<id>[_cb].png` — 11 canonical §7.5 + 11 Okabe-Ito CB) + **3** Damage-Type badges (`dmg_physical`, `dmg_force`, `dmg_soul`) + optional `elem_huyet`/`elem_hu_khong`; **45** Stat/RPG inline symbols (`assets/icons/symbols/sym_<id>.png`: vitals, cultivation, craft, world, item kinds, semantic); **6** `64×64` HD upgrades (`assets/icons/ui/{status_combat,status_lock,status_shield,status_star,status_warn,zoom_fit}.png`). Upgrade `RosewoodTheme.element_icon_texture()` to load crisp `64×64` PNGs. |
| **Track 2A: Realm Crests** | `tools/asset-pipeline/icons/gen_ui_eyecandy_openai.py` (`gpt-image-2.6-sunburst`, `quality="low"`, `1024×1024`, chroma-key cutout -> `128×128` RGBA) | ~$0.05 | **5** Realm Crests in `assets/icons/symbols/`: `realm_luyen_khi`, `realm_truc_co`, `realm_ket_dan`, `realm_nguyen_anh`, `realm_hoa_than`. |
| **Track 2B: UI Medallions** | Same (`gen_ui_icons.py` brass-rim dark-enamel circle mask -> `128×128` RGBA) | ~$0.06 | **4** Mandatory (`achievement_earned.png`, `win_quests.png`, `win_news.png`, `win_codex.png`) + **3** Polish (`win_beasts.png`, `win_economy.png`, `win_wiki.png`) in `assets/icons/ui/`. |
| **Track 2C: Ornate 9-Slice Chrome** | `gen_ui_eyecandy_openai.py` (`1536×1024`, `quality="low"`) + `tools/asset-pipeline/ui/cut_ornaments.py` (chroma-key `#00FF00`, `2×` + `_1x`, updates `assets/ui/kit.json`) | ~$0.04–$0.09 | **6** Chrome pieces in `assets/ui/ornaments/`: `divider_brass_filigree`, `header_ribbon_wood`, `corner_flourish_brass`, `crest_socket_realm`, `rarity_ribbon_mask`, `tooltip_pin_brass` (includes ~25% reroll buffer). |

---

## 4. Pillar 3 — Shared Multiplier Chrome (Instant Lift Across 32+ Windows)

1. **`WindowHost` (`src/ui/windows/window_host.gd`):**  
   - Replace flat parchment header with a carved dark-rosewood title banner (`#24150E` + `tex_rosewood.png` + bottom brass hairline).  
   - Display a `28×28` brass-rimmed `win_<kind>.png` window emblem beside the title.  
   - Upgrade `<`, `>`, `×` buttons to carved brass-trimmed icon buttons with dynamic `"Back to <prev title>"` tooltips and subtle corner flourishes inside `frame_window`.
2. **`FullScreenHost` (`src/ui/windows/full_screen_host.gd`):**  
   - Texture the `#1A0F0A` backdrop with subtle tiled `tex_rosewood.png` + dark vignette.  
   - Add screen crest emblem beside `_title` on a carved rosewood top bar + compact right-side Linh Thạch (`res_linh_thach.png`) & Season (`season_*.png`) pill.
3. **`GameWindow` (`src/ui/windows/game_window.gd`):**  
   - Add optional `icon_path: String = ""` + `divider_brass_filigree_1x.png` to `section()`/`section_in()`.  
   - Add `rich_row(k, v_bbcode, tip, into, value_color)` supporting `UiSymbols` + subtle alternating row wash.  
   - Replace `"◈"` in `lock_badge()` with `status_lock.png` (`16px`) and fix `_dismiss_btn` `SIZE_SHRINK_CENTER`.
4. **`Illustrated` (`src/ui/windows/illustrated.gd`):**  
   - Add bottom linear dark-scrim option to `framed()` so overlaid titles/badges pop on bright place paintings.  
   - Swap `inset()`'s `1px ColorRect` divider for `divider_brass_filigree_1x.png`.  
   - Add `realm_badge()`, `rarity_ribbon()`, `corner_flourishes()`, `icon_tile_compact()`, and safe non-magenta fallback logging in `tex()`.
5. **`TooltipLayer` (`src/ui/tooltip/tooltip_layer.gd`):**  
   - Extend payload schema backward-compatibly with optional `icon`, `header_style` (`"wood"` | `"paper"`), and `accent`.  
   - Render dark rosewood header banner + `28×28` concept icon + `tooltip_pin_brass_1x.png` lock badge.  
   - Upgrade `fact`, `summary`, and `lines` via `_UI.rtxt()` + `UiSymbols.auto_decorate_line()` (jade `+` / cinnabar `−` breakdown coloring).  
   - Inject `16×16` `TextureRect` inline icons in `body` `HFlowContainer` for `[[term]]` links while preserving O(1) `_view_links` and `words(i)`.
6. **`ItemCardView` & `FighterCardView`:**  
   - Localize hardcoded `"AFFIXES"` / `"MODIFIERS"` / `"GRANTS"` via `Loc.t()` (`en.po`/`vi.po`), add `UiSymbols` stat/element/stone icons, and add gilt inner filigree for Rarity `>= 4`.  
   - Replace `6×6` `ColorRect` resistance dots in `FighterCardView` (`L593`) with crisp `14px` `UiSymbols` element icons + colourblind shapes.

---

## 5. Pillar 4 — Prioritized Window-by-Window Upgrade Waves

### Wave 0 — Foundation, 9 Baseline Defects & Shared Chrome
- Generate Track 1 (`$0`, 76 PNGs) & Track 2 (`~$0.15–$0.20`) assets and verify QC contact sheets.
- Build `UiSymbols` + `ui_symbols.json`, `_UI.rtxt()`, `RosewoodTheme` rich-text defaults, and `tests/unit/ui/inline_symbols_test.gd`.
- Ship Pillar 3 shared chrome (`WindowHost`, `FullScreenHost`, `GameWindow`, `Illustrated`, `TooltipLayer`, `ItemCardView`, `FighterCardView`).
- Close all 9 baseline defects (`AlertRow` kanji & modal overlap, `InventoryWindow` clipping, `achievement_earned.png`, Barter/Auction/Tribulation/News dev strings & missing icon, 3 Z2 dock medallions, `TalismanScreen` back button, `GameWindow` `×` stretch, `CentreWindow` initial art/clip fix).

### Wave 1 — S-Tier Core Loop & Climax Surfaces
- **`centre_window.gd` (Events & Mercy):** `140px` place painting + dark scrim + `56px` NPC portrait medallion + choice clip fix + `UiSymbols` choice cost/reward pills + `Loc.t()` migration.
- **`tribulation_screen.gd`:** Storm/realm-transition hero banner (`realm_*.png`), `status_warn.png` replacing `"[!]"`, framed icons for equipped Pill/Talisman/Arts/Phù Bảo (zero raw IDs), boss portraits + element/threat bars.
- **`focus_comparison.gd`:** `32px` framed focus emblems (`res_cultivation`, `bubble_explore`, `bubble_sect`, `prov_access`, `res_lifespan`, `bubble_work`), `UiSymbols` delta chips, `talisman_*.png` toggle icon, travel place thumbnail.
- **`character_window.gd`:** Pair all 6 Natural Stats with `tp_*.png`, display `realm_*.png` crest on overview, add tab icons, format Interact verb costs/odds & Breakthrough modifiers with `UiSymbols`.
- **`inventory_window.gd`:** Responsive left-pane grid, `res_linh_thach.png` top bar, `status_warn.png`, etched empty gear sockets, inline `▲`/`▼` equipped comparison deltas.
- **`province_window.gd` & `fight_screen.gd`:** `UiSymbols` in `_build_bbcode_section`, trade-good rows & Works Wing; Fight Prep odds meter & element chips, Combat Log `[img]` icons, Result Overlay calligraphy banner + framed loot tiles.

### Wave 2 — A-Tier Progression, Crafting & World Surfaces
- **`talisman_screen.gd`:** Painted T1 header chips (`tp_than_hon`, `elem_thuy`, `res_linh_thach`, `status_star`), `status_lock.png` on Seal tab, grade/success odds bar, `talisman_*.png` + `UiSymbols` Draw Preview.
- **`succession_screen.gd` & `perk_picker_overlay.gd`:** Ceremonial Memorial Plaque (faded deceased portrait + lifetime badges), 3 karma stat pills, `tie_*.png` on Heirs; `44px` perk medallions + `UiSymbols` effect lists.
- **`quests_window.gd` & `places_panel.gd`:** `40px` offerer medallions + reward icon pills + VI literal cleanup; `48×32` place thumbnails + `bubble_*.png` on `HereActions`.
- **`abode_screen.gd`, `refining_window.gd`, `sect_window.gd`, `dao_do_screen.gd`:** Fill remaining `icon = null` tiles (`Slots`, `Path`, `Craft`), inline stat diffs/yields/gate checklists, dark-header Dao Do mastery popover.
- **`market_window.gd`, `barter_window.gd`, `economy_window.gd`, `beasts_window.gd`, `relationships_window.gd`, `text_panel.gd`:** Vic3 price-deviation pills & supply/demand mini-bars, Barter fairness scale bar + clean copy, `"favour_owed"` icon fix, bipolar attitude bars, `tie_*.png` + `res_linh_thach.png`.

### Wave 3 — B/C-Tier Polish
- **`news_window.gd`, `wiki_window.gd`, `codex_window.gd`, `rankings_window.gd`, `auction_house.gd`:** Season/category seals + resolved place names + clickable entity links; Wiki entry header & inline `[img]` icons; Past Lives medallions; `res_rating.png` + 1st/2nd/3rd rank seals; Auction venue banner + `32px` rival medallions + `[img:lt]` bids.
- **`build_preflight_strip.gd`, `companion_material_picker.gd`, `map_context_menu.gd`, `game_menu.gd`, `music_player_widget.gd`:** Iconized preflight chips, material picker tiles, context menu icons, Save/Load portrait + realm/season cards, subtle playing pulse.

---

## 6. Pillar 5 — Overall UI & HUD Polish (`map_screen.gd` & `src/ui/hud/*`)

- **`AlertRow` (`alert_row.gd` + `map_screen.gd`):** Replace all 10 kanji with painted `UiSymbols` icons inside semantic lacquer/brass pennants (crimson critical / amber warning / jade-gold opportunity), inline-iconized tooltips, and strict modal/window occlusion.
- **Z2 Right Dock & `OutlinerPanel`:** Complete 13/13 `win_*.png` window medallions (`win_quests`, `win_news`, `win_codex`); upgrade Outliner with `22px` circular portrait medallions, `20px` companion icons, `18px` section icons, `status_warn.png` deadline pills (replacing `"[!]"`), and mini progress hairlines.
- **Z1 Top Bar, Z3 Portrait, Z4 Map Modes, Z5 End Turn:** Upgrade `HudReadouts.format_breakdown_steps()` with inline `res_*.png` icons + jade/cinnabar numbers; add Z3 corner realm crest + vitality rim; add icons (`prov_dev`, `good_herb1`, `win_places`) to Z4 map mode toggles; put active Focus icon + inline yield preview (`[img] +14`) on Z5 Focus button and brass seal trim on Commit.
- **`ToastStack` & `OnboardingHintBanner`:** Wire `achievement_earned.png` + `UiSymbols` BBCode + `2px` gilt auto-fade hairline; add `24px` mentor emblem + inline UI icons inside Hint Banner prose.

---

## 7. Pillar 6 — Multi-Round Native Swarm Loop & Verification Gates

Run iterative visual inspection and polish cycles using a 3-role native swarm (`@uiux-director`, `@playtester-gse`, `@playtester-rpg`) inspecting **real rendered screenshots** at `1600×900` and `1280×720` after each wave:

### 7.1 Swarm Roles & Round Cadence
- **Round 1 (Post-Wave 0 — Shared Chrome & Baseline Defects):**  
  Capture & audit `01_map_hud`, `02_hud_alerts_toasts`, `08_inventory`, `09_person_window`, `15_codex_achievements`, `17_market`, `18_barter`, `23_talismans`, `26_menu_settings`, `27_nested_tooltips`, `28_sect`, `29_relationships`, `30_character_overview`. Confirm all 9 baseline defects are visibly closed before starting Wave 1.
- **Round 2 (Post-Wave 1 — S-Tier Surfaces):**  
  - `@playtester-rpg` tests `03_event_card`, `04_event_fight_prep`, `05_character_equip`, `06_character_fate`, `07_character_formation`, `25_tribulation`, `30_character_overview`, and `FocusComparison` at `1600×900` & `1280×720`.  
  - `@playtester-gse` tests `01_map_hud`, `02_hud_alerts_toasts`, `08_inventory`, `20_province`, and `OutlinerPanel` / Z1–Z5 HUD polish.  
  - `@uiux-director` logs any `[img]` vertical misalignment, contrast violations, or compact-mode crowding for immediate fix before committing Wave 1.
- **Round 3 (Post-Wave 2 — A-Tier Progression, Crafting & World):**  
  - `@playtester-rpg` tests `21_abode`, `22_refining`, `23_talismans`, `11_quests_offer`, `12_quests_journal_outliner`, `SuccessionScreen`, `PerkPickerOverlay`, and `DaoDoScreen`.  
  - `@playtester-gse` tests `17_market`, `18_barter`, `19_beasts`, `28_sect`, `29_relationships`, `EconomyWindow`, `PlacesPanel`, and `TextPanel`.  
  - `@uiux-director` verifies Art Bible §4/§7 compliance (no brass on parchment, dark `#0B0D10` backing on all element symbols, rarity ladder parity).
- **Round 4 (Post-Wave 3 — Final B/C Polish & Regression Sweep):**  
  Verify `10_rankings`, `13_news_chronicle`, `14_codex_secrets`, `15_codex_achievements`, `16_wiki`, `24_auction`, `26_menu_settings`, and run full EN + VI + `1280×720` sweep across all 30+ scenes.

### 7.2 Baseline Defect Closure Checklist (`baseline/` -> `wave_<N>/`)
| Baseline Shot(s) | Defect / Gap Tracked | Visual Acceptance Criterion |
|---|---|---|
| `01_map_hud.png` | 3 blank Z2 dock buttons; plain Z4/Z5 controls | 13/13 `win_*.png` medallions; Z4/Z5 icons + yield preview |
| `02_hud_alerts_toasts.png`, `26_menu_settings.png`, `28..30` | Kanji alerts (`壽`,`圖`,`苗`); `AlertRow` overlaps windows/Settings | Painted pennant icons; zero overlap when any window/modal is open |
| `03_event_card.png` | Zero art; choices clipped at top; plain text costs | 140px place painting + scrim + medallion; unclipped choices; icon pills |
| `08_inventory.png` | Left-pane item cards clipped horizontally by `Selected` | Zero clipped cards at `1600×900`, `1920×1080`, and `1280×720` |
| `09_person_window.png` | Reply strip `×` button stretches vertically | Crisp 32×32 centered `×` button + brass header chrome |
| `13_news_chronicle.png`, `24_auction.png` | Raw `N-lang_dao-03`, `V_appraised`, `ART = 0` | Localized place names & copy; season/category seals; rival medallions |
| `15_codex_achievements.png` | Missing `achievement_earned.png` magenta stripes | Painted golden-jade seal icon; zero `PlaceholderArt` |
| `18_barter.png`, `25_tribulation.png` | Barter magenta tile + `V_npc`/`V_app`/`Rule 9`; `ngu_hanh_tran` | Valid item icon; clean localized labels; framed Pill/Talisman/Art icons |
| `23_talismans.png` | Duplicate back button; `[!]`/`[i]`; wall-of-text preview | Single unified back button; painted T1 chips + visual odds/preview |
| `27_nested_tooltips.png` | Plain parchment tooltips lacking icons/lock pin/colors | Dark rosewood header + icon + brass pin + `[[term]]` icons + jade/cinnabar |

### 7.3 Mandatory Verification Gates (Run After Every Wave & Before Final Handback)
1. **ADR-0006 Frontend Boundary:**  
   `python -I tools/run-tests-balanced.py tests/integration/ui/ui_frontend_rule_test.gd`
2. **UI Unit Suites (max 8 jobs; never invoke `GdUnitCmdTool.gd` directly):**  
   `python -I tools/run-tests-balanced.py tests/unit/ui/ui_scale_rule_test.gd tests/unit/ui/ui_l10n_tooltip_accesskit_remediation_test.gd tests/unit/ui/ui_placeholder_art_test.gd tests/unit/ui/inline_symbols_test.gd`
3. **Full Automated UI Crawl (`1920×1080` & `1280×720`, `en` & `vi`):**  
   Run `tools/qa/crawl_ui.gd` and verify **0 findings** across `zero_size`, `scroll_horiz_overflow`, `viewport_overflow`, `hud_zone_overlap`, `builtin_tooltip_text`, `raw_l10n_key`, `forbidden_literal`, `placeholder_art`, and `orphan_delta`.
4. **L10N Integrity Check:**  
   `python -I tools/l10n/run_l10n_ci.py`
5. **Visual Run-and-Observe Checkpoints:**  
   Capture screenshots at `1600×900` and `1280×720` into `production/qa/evidence/ui-ux-overnight/wave_<N>/` and inspect side-by-side against `baseline/`.
6. **Clean Logical Commits:**  
   Commit each completed wave cleanly on `feat/ui-ux-windows-symbols-eyecandy` using Conventional Commits (`feat(ui): ...`, `fix(ui): ...`, `art(ui): ...`) scoped strictly to touched files (`git commit -- <paths>`).
