# UI/UX, Visual Cohesion & Accessibility Polish Audit — *Ten Thousand Daos*

- **Auditor:** `@ui-visual-auditor`
- **Date:** 2026-12-11
- **Baseline:** `main` HEAD `8341933b7` (*post-* Map UX Overhaul, Celestial Astrolabe Đạo Đồ, and Paradox Rosewood 29-window UI/UX Overhaul)
- **Scope:** Read-only code audit of `src/ui/` & `src/app/bootstrap.gd`, asset & portrait census under `assets/`, `design/art/art-bible.md` §7.9–7.16, and direct visual inspection of **19 retained screenshots** across `production/qa/evidence/ui-ux-overnight/{merged_check,round2_final}/`, `production/qa/evidence/map-ux-overnight/`, and `production/qa/evidence/sprint5/`.

---

## Executive Summary (Top 3 Takeaways)

1. **The in-game Rosewood UI is now 9.5+/10, but the *front door* (`Title / New Game / Birth Creation`) and two showcase surfaces (`WayGlimpseModal`, `FormationBoard`) were left behind.** Booting the game still bypasses any Title/Continue/New-Game screen straight into a hardcoded male `Vô Danh` (`tan_tu`), while `GameMenu -> New Game` lacks a Gender picker, has zero painted art/icons, and lets players select `Self-made (Tự định)` with **no customizer UI** (silently voiding Codex/achievement eligibility while passing empty custom stats to `GameSession.new_game`). Meanwhile, `WayGlimpseModal` (`UiSymbols = 0, Tex = 0`) and `FormationBoard` (flat `#140E0B` void + empty `Plain Row` caverns) visibly clash with the newly polished Rosewood campaign-table aesthetic.
2. **Power-user navigation and search have critical functional friction on the game's densest data surfaces.** Searching the 7,289-node `Đạo Đồ` indexes only raw internal stat IDs (`khi_huyet_pct`, `attack_pct`, `dan_doc_resist_pct`) — returning **0 matches** for English `"health"`/`"qi"`/`"pill toxicity"` or Vietnamese `"sát thương"`/`"bạo kích"`, omitting capabilities/lands/masteries despite the search tooltip promising them, and providing no `< Prev / Next >` controls or filter chips. Likewise, `InventoryWindow`, `MarketWindow`, and `PlacesPanel` (1,494 places) still have **zero user-controlled sorting**, and the `DaoDo` hover card currently overflows and clips past the bottom of the viewport (`21_dao_do_map.png`).
3. **Accessibility wiring (`colourblind` and `reduced_motion`) has wide silent drop-offs after the `UiSymbols` rollout.** Although `UiSymbols` supports `_cb` variants, **448 of 636 (70.4%)** `UiSymbols` calls omit the `cb` argument (defaulting to `false`), and `MapScreen._apply_accessibility()` fails to propagate `reduced_motion` / `colourblind` to 8+ live surfaces — including `TooltipLayer`, `AbodeScreen` (animated `NonCombatVfxFx`), `TribulationScreen`, `CharacterWindow`, `RefiningWindow`, `TalismanScreen`, and `FormationBoard`. Combined with forced fullscreen (no Display Mode toggle in Settings) and Godot 4.7 `FOCUS_ACCESSIBILITY` warnings in `focus_now()`, a targeted `$0 in-repo` accessibility & ergonomics pass will close nearly every remaining UI polish seam.

---

## Ranked Findings

### UV-01 — No Title Screen, Zero-Choice Auto-Boot, Missing Gender & Broken `Self-made (Tự định)` in `New Game`
- **Severity:** `P0`
- **Player Impact:** Launching *Ten Thousand Daos* skips straight into an active world as a hardcoded male loose cultivator (`Vô Danh`, seed 7) with no Continue / Load / New Game landing flow. Players who open `Esc -> New Game` cannot choose Female on Life 1 (Gender only exists on `SuccessionScreen` Rebirth), see an unstyled plain-button form with zero art, and if they pick `Self-made (Tự định)` (`tu_dinh`), they forfeit Codex/achievement eligibility while receiving **no root/talent/variant customization UI whatsoever** — just an uncustomized roll/default.
- **Concrete Evidence:**
  - `src/app/bootstrap.gd:6, 62-66`: `MAIN_GAME_SCENE := "res://src/ui/greybox/map_screen.tscn"` boots directly into `MapScreen`.
  - `src/ui/greybox/map_screen.gd:554-556, 789`: `_ready()` immediately launches `_new_game(seed_v)` with hardcoded `{"mode": "roll", "name": "Vô Danh", "gender": "male", "origin": "tan_tu"}`.
  - `src/ui/windows/game_menu.gd:687-847`: `_build_new_game()` renders plain stacked `_button()` rows with Unicode `"✓ "` prefixes, zero origin medallions, and zero gender controls. `_emit_new_game()` (`L835-846`) sends `"mode": "custom"` when `_new_birth_mode == "tu_dinh"`, omitting `gender`, `thien_phu`, `purities`, `variants`, and `start`.
  - `src/gameplay/session/game_session.gd:369-372`: `CharacterFactory.custom_player(gd, rng, name, gender, origin, spec.get("thien_phu", {}), spec.get("purities", {}), spec.get("variants", []))` already implements full custom birth!
  - Same `tu_dinh` customizer omission exists in `src/ui/windows/succession_screen.gd:225, 740-764`.
- **Root Cause & Fix Sketch:** `$0 in-repo` (optional `[API ~$0.05]` title crest/backdrop at `quality="low"`), Effort `L`.
  - Add a lightweight Rosewood Title/Landing overlay on first boot (over the rendered continent map or cached backdrop): **Continue** (latest save, if any), **New Game**, **Load Game**, **Codex**, **Settings**, **Quit**.
  - Upgrade `GameMenu._build_new_game()` (and `SuccessionScreen` Rebirth) to match the overhauled Rosewood style: painted origin medallions (`tan_tu` / `tong_mon` / `gia_toc`), Male/Female toggle, default name parity, and a collapsible `Self-made` customizer (6 `Thiên Phú` sliders + Five-Element `Linh Căn` purity/variant pickers) wired directly into `spec["thien_phu"]`, `spec["purities"]`, `spec["variants"]`, and `spec["gender"]`.
- **Cross-Lane Links:** `@loop-feel-auditor` (first-10-min onboarding & origin choice), `@tech-release-auditor` (first-launch & release readiness), `@sensory-juice-auditor` (title screen music cue).

---

### UV-02 — `UiSymbols` Colourblind Drop-Off (`70.4%` Missing `cb`) & `MapScreen._apply_accessibility()` Missing 8+ Surfaces
- **Severity:** `P1`
- **Player Impact:** Players enabling `Colourblind mode: red_green` or `Reduced motion: on` in Settings still see standard red/green symbols across most windows and nested tooltips, animated spirit-array VFX on `AbodeScreen`, un-swapped red/green polarity pips on `FormationBoard`, and stale un-refreshed windows when toggling settings live.
- **Concrete Evidence:**
  - `src/ui/theme/ui_symbols.gd:178`: `static func path(id: String, cb: bool = false)` defaults to `false` with no global active state. Full scan of `src/ui/**/*.gd` measured **`636` total `UiSymbols.*` calls**, of which **`448` (`70.4%`) omit `cb`**: including `tribulation_screen.gd` (`37/37`), `sect_window.gd` (`26/26`), `centre_window.gd` (`26/26`), `quests_window.gd` (`25/25`), `beasts_window.gd` (`21/26`), `succession_screen.gd` (`19/19`), `economy_window.gd` (`19/19`), `province_window.gd` (`17/17`), `abode_screen.gd` (`17/17`), `inventory_window.gd` (`12/12`), `relationships_window.gd` (`9/9`), `build_preflight_strip.gd` (`3/3`), and `tooltip_layer.gd` (`4/15`).
  - `src/ui/greybox/map_screen.gd:5751-5775` (`_apply_accessibility`): propagates `reduced_motion` / `colourblind` to `_map`, `_fight`, `_beasts_win`, `_market_win`, `_barter_win`, `_auction_screen`, `_mat_picker`, `_dao_do_screen`, `_panel`, `_toast_stack`, `_alert_row`, `_hint_banner`. **Omitted completely:** `_tooltip_layer` (`tooltip_layer.gd:49` `var colourblind` is never set!), `_abode_screen` (`reduced_motion` gates `NonCombatVfxFx`), `_tribulation_screen`, `_character_win`, `_refining_screen` (only sets `reduced_motion` inside `_apply_compact` at `L7830`, never `colourblind`, never on live toggle), `_talisman_screen`, and `_win.current()` / `_full.current()` live refresh.
  - `src/ui/formations/formation_board.gd:54`: `POL := {"+": Color(0.43, 0.75, 0.41), "-": Color(0.86, 0.37, 0.33), "?": Color(0.45, 0.67, 0.92)}` — hardcoded red/green with `cb = 0`.
  - `src/ui/windows/build_preflight_strip.gd:10-26, 167-218`: hardcoded crimson/emerald/amber pills & stat-tile overrides with no colourblind palette hook.
- **Root Cause & Fix Sketch:** `$0 in-repo`, Effort `S/M`.
  - Add `static var _global_cb: bool = false` + `UiSymbols.set_colourblind(on: bool)` (used whenever caller passes default `cb = false`, or via sentinel), immediately fixing all 448 calls in one stroke.
  - Update `MapScreen._apply_accessibility()` to call `UiSymbols.set_colourblind(colourblind)`, propagate to `_tooltip_layer`, `_abode_screen`, `_tribulation_screen`, `_character_win`, `_refining_screen`, `_talisman_screen`, and trigger live re-render of any currently open Z6/full-screen window.
  - Add colourblind-safe blue/orange polarity colors + distinct shapes (`+` / `−` / `?` already exist; pair with blue/vermilion) in `FormationBoard` and `BuildPreflightStrip`.
- **Cross-Lane Links:** `@sensory-juice-auditor` (`NonCombatVfxFx` reduced-motion enforcement), `@tech-release-auditor` (regression test for `_apply_accessibility` coverage).

---

### UV-03 — `Đạo Đồ` Search Across 7,289 Nodes Fails on Player-Facing Stat Terms, Non-English Locales, Capabilities & Masteries
- **Severity:** `P1`
- **Player Impact:** Planning a build on the 7,289-node `Đạo Đồ` tree relies heavily on search (`Ctrl+F`), yet searching `"health"`, `"qi"`, `"spiritual power"`, `"pill toxicity"`, or `"heart demon"` in English returns **0 matches** on stat nodes, and Vietnamese (`"sát thương"`, `"bạo kích"`, `"phòng thủ"`) or Chinese (`"生命"`, `"暴击"`) queries fail on English-keyed stats. Searching capabilities or masteries also returns nothing despite the tooltip explicitly promising `"Search marks by name, stat, or capability (Ctrl+F)"`. Players also lack clickable `< Prev / Next >` match buttons or quick filter pills.
- **Concrete Evidence:**
  - `src/ui/dao_do/dao_do_screen.gd:2217-2228`: `_ensure_search_names()` only concatenates `nd.get("name")`, raw `m.get("stat")` keys (e.g., `khi_huyet_pct`, `linh_luc_pct`, `dan_doc_resist_pct`, `attack_pct`, `crit_chance_pct`), and `nd.get("effect")`.
  - `src/ui/dao_do/dao_do_screen.gd:502`: search tooltip promises `"ui.dao_do.search_marks_by_name_stat_or_capability_ctrl"`, yet `cap_name`, `cap_desc`, `effect_rule`, `area` (land names), and Mastery options are never indexed.
  - `_names` cache is never cleared on `refresh_locale()`, and `dao_do_screen.gd:2257-2274` only cycles forward on `Enter` (`_next_match()`), with no `Shift+Enter`, no `<` / `>` buttons beside `_count`, and no node-class filter toggles (`Keystone`, `Notable`, `Capability`, `Mastery`, `Allocated`).
  - In `WayGraphView` (`src/ui/dao_do/way_graph_view.gd:522-545`), search is scoped strictly to the single currently open Way (`active_way()`), with no cross-Way browse/filter over the 301 Ways (for unlocked/glimpsed/codex-seen Ways).
- **Root Cause & Fix Sketch:** `$0 in-repo`, Effort `M`.
  - Expand `_ensure_search_names()` to index localized stat names (`Loc`), `cap_name`, `cap_desc`, `effect_rule`, localized land labels (`area_label`), and cluster Mastery names/summaries; clear `_names` inside `refresh_locale()`.
  - Add compact `<` / `>` match-step buttons next to `_count` (plus `Shift+Enter` for previous) and 4–5 toggleable filter pills (`Keystones`, `Notables`, `Capabilities`, `Masteries`) in the D1/D2 toolbar.
- **Cross-Lane Links:** `@narrative-l10n-auditor` (localized search terms in EN/VI/`zh_CN`), `@systems-balance-auditor` (buildcraft usability across 7,289 nodes & 301 Ways).

---

### UV-04 — `DaoDoScreen` Node Hover Card Over-Sizes and Clips Below Viewport Bottom
- **Severity:** `P1`
- **Player Impact:** Hovering a node on the `Đạo Đồ` canvas displays a stretched dark card with ~450 px of empty vertical space whose bottom border clips off the bottom of the screen, obscuring the astrolabe canvas beneath it and risking hiding the cost/status/mastery lines on taller Keystone/Route-Gain cards.
- **Concrete Evidence:**
  - **Visually inspected screenshot:** `production/qa/evidence/ui-ux-overnight/round2_final/21_dao_do_map.png` — the right-hand hover card (`Small mark (đạo văn)`) starts around `y ≈ 255 px` and runs straight past the `900 px` bottom edge of the 1600×900 viewport with massive empty brown fill below `"Click to plan: 1 point after the plan"`.
  - `src/ui/dao_do/dao_do_screen.gd:2001-2154` & `1971-1990`: `_show_card()` rebuilds autowrapping labels (`_W.wlbl`, `min.x = 280`), calls `_card.reset_size()` synchronously on `L2151`, and immediately calls `_position_floating_panel(_card, at, Vector2(22, 18))` before Godot's next layout pass recomputes wrapped label heights — and never resets `_card.size = Vector2.ZERO` or clamps `_card.size.y` to `area.y - 24.0`.
- **Root Cause & Fix Sketch:** `$0 in-repo`, Effort `S`.
  - Clear `_card.custom_minimum_size = Vector2.ZERO` and `_card.size = Vector2.ZERO` before `_card.reset_size()`, then re-clamp position and size via `_reposition_card.call_deferred(at)` after layout settles, capping height to `area.y - 24.0` (with an optional inner `ScrollContainer` when a Keystone + Route Gain + Mastery card exceeds viewport height at `720p`).
- **Cross-Lane Links:** `@tech-release-auditor` (extend `crawl_ui.gd` to assert `_card` stays inside `CanvasHolder` bounds).

---

### UV-05 — Unstyled / Clashing Showcase Surfaces Missed by Overhaul: `WayGlimpseModal` (`ART = 0`) & `FormationBoard`
- **Severity:** `P1`
- **Player Impact:** Two core buildcraft moments look visibly unfinished next to the 29 polished Rosewood screens:
  1. `WayGlimpseModal` — the high-ceremony realm-breakthrough modal where the player chooses their eternal Dao Way — renders flat text cards with zero painted icons, banners, or ornaments.
  2. `FormationBoard` — visible on both the Character Combat tab and the Live Fight screen — renders as a flat black programmer diagram box (`#140E0B`) with neon-green `+` / grey `-` dots; and when fighting with `Plain Row`, both left and right formation boxes become huge empty wooden caverns occupying ~35% of the lower combat deck.
- **Concrete Evidence:**
  - `src/ui/dao_do/way_glimpse_modal.gd`: static scan confirms **`UiSymbols = 0, TextureRect/Texture2D = 0, colourblind = 0`** across 945 lines; hardcodes plain English/Hán-Việt `ELEMENT_LABELS` (`L60-71`) instead of painted element emblems.
  - **Visually inspected screenshots:**
    - `production/qa/evidence/ui-ux-overnight/round2_final/13_character_formation.png` & `23_fight_live.png`: flat `#140E0B` void in `FormationBoard` (`src/ui/formations/formation_board.gd:42, 54`) clashing with the adjacent carved rosewood/brass plates.
    - `production/qa/evidence/ui-ux-overnight/round2_final/04_fight_talisman.png`: `FORMATION · Plain Row` leaves two massive blank wooden rectangles on both left and right lower panels during combat.
- **Root Cause & Fix Sketch:** `$0 in-repo`, Effort `M`.
  - **`WayGlimpseModal`:** Add carved dark-rosewood header plaque with `win_dao_do.png`, subtle `watermark_bagua.png` card backing, `UiSymbols` element & facet/capstone emblems, and gilded corner flourishes (`Illustrated.corner_flourishes`).
  - **`FormationBoard`:** Layer a subtle radial `watermark_bagua.png` + fine etched brass compass rings behind the array, upgrade `+`/`-`/`?` pips to recessed brass-rimmed lacquer badges with colourblind shapes, and when `Plain Row` (no diagram) is active in `FightScreen`, either display a tasteful engraved brass "Unformed / Plain Row" seal or let the Wards/Buffs/Status trays expand horizontally to use the freed space.
- **Cross-Lane Links:** `@sensory-juice-auditor` (Way Glimpse reveal ceremony & formation-lay visual juice), `@systems-balance-auditor` (Formation diagram prominence).

---

### UV-06 — Missing User-Controlled Sorting in `InventoryWindow`, `MarketWindow`, and `PlacesPanel` (1,494 Places)
- **Severity:** `P1`
- **Player Impact:** As inventories, markets, and the 1,494-place continent directory grow across a multi-realm playthrough, players cannot sort items by Rarity/Tier/Value/Weight, cannot sort market listings by **Price or Bargain %** (despite the newly added Vic3 price-deviation badges!), and cannot sort world places by **Travel Time, Qi Density, Danger, or Development**.
- **Concrete Evidence:**
  - `src/ui/windows/inventory_window.gd:306` (`sort_tokens = 0` user controls): hardcodes static `equipped`-first ordering with no Sort UI.
  - `src/ui/windows/market_window.gd` (verified visually in `round2_final/17_market.png` & `29_720p_market.png`): Buy/Sell panes have search (`Ctrl+F`) and category chips, but zero Sort dropdown (`OptionButton` in `29_720p_market.png` is the compact category filter only).
  - `src/ui/windows/places_panel.gd:592-594`: hardcodes a single static `sort_custom` order over 1,494 places with search + kind filter, but zero user sort modes.
  - Secondary gap: `src/ui/windows/quests_window.gd` has no sort-by-deadline/reward control.
- **Root Cause & Fix Sketch:** `$0 in-repo`, Effort `M`.
  - Add a compact brass `Sort:` `OptionButton` beside the search/filter strip in:
    - `InventoryWindow`: `Default`, `Rarity ↓`, `Tier ↓`, `Value ↓`, `Weight ↑`.
    - `MarketWindow`: `Default`, `Bargain % ↑`, `Price ↑`, `Price ↓`, `Tier ↓`, `Rarity ↓`.
    - `PlacesPanel`: `Distance ↑`, `Qi Density ↓`, `Development ↓`, `Danger ↑`, `Name A–Z`.
- **Cross-Lane Links:** `@loop-feel-auditor` (trade, inventory & travel seasonal loop ergonomics).

---

### UV-07 — Forced Fullscreen (No Display Mode Setting), Misleading Hotkey Copy, Wrong Audio Icons & `Settings` Height Overflow
- **Severity:** `P1`
- **Player Impact:** Multi-monitor and alt-tabbing players cannot switch out of Fullscreen without editing CLI launch flags. Inside `Settings`, all 6 audio controls display an unrelated event-diamond icon, the hotkey toggle says `(Q and V stay on)` even though `V` is labeled `Province (V)` on the HUD and `Q` is never explained, and the Settings modal collides with both the top bar and bottom map toolbar.
- **Concrete Evidence:**
  - **Forced Fullscreen:** `src/ui/greybox/map_screen.gd:474-475` forces `Window.MODE_FULLSCREEN` unless `--windowed` is passed; `assets/data/ui_windows.json:18-42` defines 22 settings with **no display/window mode option**.
  - **Visually inspected screenshot `round2_final/24_settings.png` + `src/ui/windows/game_menu.gd:96-101, 1250`:**
    - `SETTING_ICONS` maps `audio_mute`, `audio_master`, `audio_music`, `audio_ambience`, `audio_sfx`, `audio_ui` all to `"sym_event"`.
    - `L1250` prints `"Single-letter window hotkeys (Q and V stay on)"` — colliding with `Province (V)` (`ui_windows.json:80`) because `map_screen.gd:6591` hijacks `V` to `jump_to_verbs()` only while a Person sheet is open.
    - In `24_settings.png`, the Settings modal frame overlaps the Z1 Top Bar at top and Z4 `Borders`/`Names` at bottom.
  - **Hidden hotkeys / icon reuse (`map_screen.gd:4460-4461`, `merged_1280x720_hud.png`):** `F` (Refining) and `B` (Beasts) are bound single-letter hotkeys with no Z2 dock button; at `1280×720`, Z2 `Outliner (O)` and Z4 `Names` share the exact same icon.
- **Root Cause & Fix Sketch:** `$0 in-repo`, Effort `S`.
  - Add `"window_mode": {"default": "fullscreen", "options": ["fullscreen", "borderless", "windowed"]}` to `ui_windows.json` (preserving fullscreen default per user ruling) and apply via `DisplayServer.window_set_mode()`.
  - Add/map distinct speaker/note symbols for audio settings in `SETTING_ICONS`; reword `letter_hotkeys` description & tooltip (`"Single-letter window hotkeys (Q tooltip inspect & NPC V-actions stay on)"`); clamp `GameMenu.fit_height()` inside `[TOP_BAR_BOTTOM + 8, viewport_h - 60]`.
  - Give `Outliner (O)` a dedicated pin/bookmark medallion distinct from Z4 `Names`.
- **Cross-Lane Links:** `@tech-release-auditor` (display settings persistence & release checklist), `@sensory-juice-auditor` (audio UX & icon cohesion).

---

### UV-08 — Far-Map Citadel Overlap Over `THIÊN XU TÔNG`, Pale Biome Realm Contrast & Near-Map Subregion Label Readability
- **Severity:** `P2`
- **Player Impact:** At continent overview zoom, two white Great Sect citadels sit directly over the middle letters of `THIÊN XU TÔNG`, `PHƯỢNG MINH CUNG` renders noticeably smaller/fainter, and `BĂNG TÂM CÁC` loses legibility over pale tundra. At near zoom, province/subregion names fade into busy forest textures while clustered dark action bubbles crowd over settlement silhouettes.
- **Concrete Evidence:**
  - **Visually inspected screenshots:** `production/qa/evidence/ui-ux-overnight/merged_check/merged_1600x900_hud.png` & `merged_1280x720_hud.png` (`THIÊN XU TÔNG` occluded by citadels; `BĂNG TÂM CÁC` low contrast on grey-blue snow; `PHƯỢNG MINH CUNG` smaller wrapped font).
  - `src/ui/map/map_view.gd:1147-1158`: `_draw_names(pol)` executes **before** the settlement-icon loop (`_places_sorted`), and `_ensure_realm_world_layout()` does not avoid far-seat icon rects.
  - **Visually inspected screenshot:** `production/qa/evidence/map-ux-overnight/pass4-04-near-home.png` — subregion labels (`THẠCH LÂU`, `VÂN BỘ`, `BÀN SƠN`, `ĐÔNG DƯ`, `PHỦ MỘC`) are thin pale uppercase over textured forest canopies, and 10+ dark `MapBubble` discs cluster tightly around `Tùng Đào Cung` / `Tùng Hạ Thị`.
- **Root Cause & Fix Sketch:** `$0 in-repo`, Effort `S/M`.
  - Pass far-zoom citadel icon rects as soft avoidance boxes in `_ensure_realm_world_layout()` (nudging `THIÊN XU TÔNG` ~18–24 px clear vertically) or draw far-zoom realm titles above far citadels with a subtle halo; boost `_realm_name_style()` outline alpha/thickness on pale tundra (`BĂNG TÂM CÁC`) and slightly raise the 2-line wrap min font size (`PHƯỢNG MINH CUNG`).
  - Strengthen near-zoom subregion label outline halo opacity (`0.75 -> 0.90`) so names stay legible over dense canopies.
- **Cross-Lane Links:** `@tech-release-auditor` (`verify_site.py` `256×256` map symbol parity issue flagged in board #7).

---

### UV-09 — `FullScreenHost` Double Top-Bar Stack & Post-Death `← Back to map` / Alive Vitals on `SuccessionScreen`
- **Severity:** `P2`
- **Player Impact:** Every full-screen workshop (`Abode`, `DaoDo`, `Tribulation`, `Succession`, `Refining`, `Talisman`) stacks a 36 px `FullScreenTopBar` directly under the 56 px Z1 Top Bar (~108 px combined = 15% of a `1280×720` screen), with an unused blank right slot. On `SuccessionScreen` (after player death!), both `← Back to map` and the dead character's Z1 Top Bar (`104y left`, `Luyện Khí Sơ kỳ 0%`) stay visible — jarring the emotional climax of death & reincarnation.
- **Concrete Evidence:**
  - **Visually inspected screenshots:** `round2_final/02_tribulation.png`, `06_succession.png`, `20_abode.png`, `21_dao_do_map.png`.
  - `src/ui/windows/full_screen_host.gd:73, 108-145, 293-320`: `TOP_BAR_BOTTOM := 72.0` mounts below Z1; `set_header_resources()` deliberately hides `_res_pill` because Z1 duplicates it, leaving the right third of `FullScreenTopBar` blank unless `set_header_context()` is explicitly called.
  - `src/ui/greybox/map_screen.gd:9182-9196` (`_close_full`): `SuccessionScreen` does not hide `_back` or mute Z1 live character vitals during post-death succession.
  - Secondary nit on `round2_final/02_tribulation.png`: `Ground tags: Vein · Tribulation` uses terrain-like `"Vein"` wording on a combat setup screen (potential player confusion against the `no-environment-conditions` combat design rule).
- **Root Cause & Fix Sketch:** `$0 in-repo`, Effort `S`.
  - When `SuccessionScreen` is open in post-death state, hide `_back` (or show a read-only `"Inspect Map"` label only if intended) and dim/hide Z1 live lifespan/cultivation readouts.
  - Wire `set_header_context()` on `Abode` (Slots & Density), `DaoDo` (Unspent Points & Mastery), and `Tribulation` (Wave count) so `FullScreenTopBar` earns its space.
- **Cross-Lane Links:** `@loop-feel-auditor` (death & succession ceremony), `@systems-balance-auditor` (`Ground tags: Vein` Tribulation copy).

---

### UV-10 — Godot 4.7 `FOCUS_ACCESSIBILITY` Warnings, `Abode` Focus Artifact, `CentreWindow` Mixed-Locale Leaks & Combat HUD Micro-Readability
- **Severity:** `P2`
- **Player Impact:** Clean crawl metrics (`0` text/layout/runtime findings) still mask subtle polish blemishes: 6× live Godot 4.7 focus warnings, a stray blue focus rectangle around `AbodeScreen`'s Plant Plan heading, hardcoded English parentheticals `(ambush)` / `"Unavailable"` inside Vietnamese event cards, and minor text-contrast / truncation rough edges in the Combat HUD & Build Pre-Flight cards.
- **Concrete Evidence:**
  - **Live Godot 4.7 warnings (from `@tech-release-auditor` board #7):** `src/ui/windows/window_ui_helpers.gd:900-902` (`focus_now`) calls `c.grab_focus()` on `FOCUS_ACCESSIBILITY` controls when screen reader is inactive (6× warnings in `crawl_ui.gd`), plus 2× boot anchor warnings.
  - **Visually inspected `round2_final/20_abode.png`:** Faint light-blue focus outline wraps the `SPIRIT FIELD · PLANT PLAN (TRÚC CƠ ĐAN)` section header.
  - **Visually inspected `round2_final/01_event_card.png` + `src/ui/windows/centre_window.gd:1032-1036, 1691`:** `_situation_label` hardcodes `"Chủ động (foreseen)"`, `"Phục kích (ambush)"`, `"Bất ngờ (blind)"` (`58% · Phục kích (ambush)` visible in screenshot), and Choice 5 shows English `"Unavailable"` inside a Vietnamese card.
  - **Visually inspected `round2_final/23_fight_live.png`, `sprint5/combat_hud_1080p.png`, `sprint5/preflight_sheet_en_1080p.png`:**
    - Floating damage numbers (`-241 -29 -90`) overlap the player portrait top frame, with low contrast on `-29` (`23_fight_live.png`).
    - Dual `Soul` bar text (`Soul 1,650 / 1,650`) has low contrast against violet fill, and STATUS chips truncate (`"Bind The Flam... 1"`, `"Assay None Cr... 1"`) (`combat_hud_1080p.png`).
    - Stripped art cards (`Flesh-Seal Slam` in `preflight_sheet_en_1080p.png`) render dark ink over dark grey fill (< 4.5:1 contrast).
  - **Stale missing-asset reference:** `src/ui/greybox/map_shot_harness.gd:1280` still references non-existent `res://assets/icons/items/missing_icon_placeholder.png`.
- **Root Cause & Fix Sketch:** `$0 in-repo`, Effort `S`.
  - Guard `focus_now()` so `grab_focus()` is skipped on `FOCUS_ACCESSIBILITY` controls unless accessibility mode is active; ensure non-interactive section headers in `AbodeScreen` never grab default focus on open.
  - Route `centre_window.gd:1032-1036` through `Loc.t()` (no English parentheticals in VI).
  - Add a 1–2 px dark outline to `FightStatBar` text (`Soul`/`Health`), offset floating damage spawn Y slightly clear of the portrait top rim, widen STATUS chip max-width, and lighten stripped-card label color in `CharacterWindow` (`#D8CFC0` with crimson strikethrough).
  - Remove the stale `missing_icon_placeholder.png` string in `map_shot_harness.gd:1280`.
- **Cross-Lane Links:** `@tech-release-auditor` (crawl warnings & boot anchors), `@narrative-l10n-auditor` (`centre_window.gd` hardcoded VI/EN strings).

---

### UV-11 — Portrait Aging (`__p1`/`__p2`) Covers Only `1.8%` of Named Cast & High-Realm Generic Face Repetition
- **Severity:** `P2`
- **Player Impact:** While base portrait coverage is an impressive `100%` (`2,046` named cast + `30` Tribulation boss phases + `144` generic types = zero `PlaceholderArt` in normal play), `PortraitPicker.phase_for()` supports 3 life-phase aging portraits (`youth -> prime __p1 -> elder/transcendent __p2`) across 100–300+ year lifespans, yet **98.2% of named cast never visually age or ascend**. Meanwhile, high-realm generic NPCs share only **6** `high`-tier loose portraits across the whole continent, causing noticeable face repetition in late-game courts and auctions.
- **Concrete Evidence:**
  - Python census of `assets/portraits/portraits.json` + `src/ui/portraits/portrait_picker.gd:23-75`:
    - `cast`: `2,046` base portraits, only **`38` `__p1`** and **`34` `__p2`** (`1.8%` aging coverage).
    - `type`: `144` portraits (`72` male / `72` female; `24` per `sex_look`), with `by_tier: {'high': 6, 'low': 18, ...}` — only 3 male & 3 female `high`-tier loose cultivator faces for all high-realm ordinary NPCs.
    - `tribulation`: `30` (`15` bosses × 2 phases — complete).
- **Root Cause & Fix Sketch:** `[API ~$1.00–$1.80]` via OpenAI Batch API at `quality="low"` (standing policy), Effort `M`.
  - Generate `__p1` and `__p2` ascension/aging portraits for the **22 Heroines + top ~40 recurring faction leaders/rivals** (`~124` calls ≈ `$0.68` batch / `$1.36` sync at `low`), plus **`+24` `high`-tier generic `type` portraits** (`~$0.13` batch / `$0.26` sync at `low`) to eliminate high-realm face repetition.
- **Cross-Lane Links:** `@narrative-l10n-auditor` (heroine & recurring cast priority list), `@sensory-juice-auditor` (life-phase portrait transition moment).

---

### UV-12 — `1280×720` Clutter (`OnboardingHintBanner` Over Side Windows, `Thiên Phú` Fold Clip) & Scattered Crafting Workshop Entry Points
- **Severity:** `P3`
- **Player Impact:** At `1280×720` (and `1920×1080` at `150%` UI Scale), opening a Z6 side window (`Character`, `Inventory`, `Market`) leaves `OnboardingHintBanner` pinned ~6 px below the window frame and Z4 toolbar, crowding the screen. On `CharacterWindow` at `720p`, the 5th and 6th `Thiên Phú` tiles (`Đạo tâm`, `Mị lực`) are sliced mid-card at the bottom fold. In `InventoryWindow`, `Phù lục` has an inline `"Open Workshop"` button, whereas `Đồ phổ`/`Tài liệu` (Refining), `Linh thảo` (Alchemy), and `Trứng Linh Thú` (Beasts) lack equivalent one-click workshop links.
- **Concrete Evidence:**
  - **Visually inspected screenshots:** `round2_final/27_720p_character.png` (`Đạo tâm` & `Mị lực` clipped mid-card below portrait; `OnboardingHintBanner` crowds Z4 + window bottom), `28_720p_inventory.png`, `29_720p_market.png`.
  - `src/ui/greybox/map_screen.gd:9827-9835`: `_is_hint_banner_suppressed()` hides the banner during fights, modals, and auctions, but not when Z6 side windows are open at compact (`<= 760 px`) height.
  - `src/ui/windows/inventory_window.gd:365, 1622` (verified in `15_inventory.png`): `"Open Workshop"` button exists only for Talismans (`Phù lục`), not Refining (`Đồ phổ`/`Tài liệu`) or Beasts (`Trứng Linh Thú`).
- **Root Cause & Fix Sketch:** `$0 in-repo`, Effort `S`.
  - Suppress `OnboardingHintBanner` when `_win.visible` at compact viewport height (`<= 760 px`).
  - Tighten portrait/tile vertical spacing slightly in `CharacterWindow` compact mode so all 6 `Thiên Phú` tiles fit cleanly above the fold at `720p`.
  - Add matching `"Open Refining"` / `"Open Abode (Alchemy)"` / `"Open Beasts"` inline workshop buttons in `InventoryWindow` section headers alongside `Phù lục`'s `"Open Workshop"`.
- **Cross-Lane Links:** `@loop-feel-auditor` (crafting loop discoverability & click reduction).

---

## Summary Priority Matrix

| ID | Severity | Area | Cost | Effort |
|---|:---:|---|---:|:---:|
| **UV-01** | `P0` | Title Screen / Auto-Boot / Missing Gender & Broken `Self-made` New Game | `$0` *(opt. `~$0.05`)* | `L` |
| **UV-02** | `P1` | `UiSymbols` Colourblind Drop-Off (`70.4%`) & `_apply_accessibility` Gaps | `$0` | `S/M` |
| **UV-03** | `P1` | `DaoDoScreen` 7,289-Node Search (Raw Stat IDs, Broken Locales, No Prev/Next) | `$0` | `M` |
| **UV-04** | `P1` | `DaoDoScreen` Hover Card Oversize & Viewport-Bottom Clipping (`21_dao_do_map.png`) | `$0` | `S` |
| **UV-05** | `P1` | Unstyled `WayGlimpseModal` (`ART = 0`) & `FormationBoard` Void / Empty `Plain Row` | `$0` | `M` |
| **UV-06** | `P1` | Missing User Sorting in `InventoryWindow`, `MarketWindow` & `PlacesPanel` (1,494) | `$0` | `M` |
| **UV-07** | `P1` | Forced Fullscreen (No Display Mode Setting), Wrong Audio Icons & Hotkey Copy | `$0` | `S` |
| **UV-08** | `P2` | Far-Map Citadel Overlap (`THIÊN XU TÔNG`), Tundra Contrast & Near-Map Labels | `$0` | `S/M` |
| **UV-09** | `P2` | `FullScreenHost` Double Top Bar & Post-Death `← Back to map` on `SuccessionScreen` | `$0` | `S` |
| **UV-10** | `P2` | Godot 4.7 `focus_now()` Warnings, Abode Focus Box, Event Locale & Fight Micro-Nits | `$0` | `S` |
| **UV-11** | `P2` | Portrait Aging Coverage (`1.8%` Named Cast) & High-Realm Generic Face Variety | `[API ~$1.00–$1.80]` | `M` |
| **UV-12** | `P3` | `720p` Hint-Banner Crowding, `Thiên Phú` Clip & `Inventory` Workshop Links | `$0` | `S` |
