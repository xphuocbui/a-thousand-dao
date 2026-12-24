# v2 Cross-Wave Frontend / UI / Art / Audio Regression Audit (Waves 2–6)

**Audit date:** 2026-12-24  
**Auditor:** Review sub-agent (read-only code audit — zero source/test/`my-game-oracle` edits)  
**Comparison:**
- **v1 (Godot 4.7.1 oracle):** `C:/Users/xphuo/IdeaProjects/my-game-oracle/src/ui/` + `assets/`
- **v2 (Web/Electron + Three.js):** `C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/` + `v2/apps/desktop/src/`

> [!NOTE]
> **Static repo assets note:** `v2/apps/web/vite.config.ts` serves the entire top-level `assets/` folder at `/assets/*` (same file counts as `my-game-oracle/assets/`). Every missing asset below is **already on disk** and ready to load — nothing is blocked on missing art generation.  
> **In-flight work note:** Dao Do medallion sheets (`di-sheet-0..3.webp` + `icons.json`) and `dao_do_halos.json` are already wired in the current working tree (`render/dao_do/medallion_atlas.ts`, `halo_mesh.ts`, `dao_scene.ts`); remaining Dao Do gaps are listed separately below.

---

## Executive Verdict

v2 achieved solid structural parity on **4 of the 7 flagship panels** (`character`, `sect`, `market`, `wiki` warm-parchment layouts), a working `MapScene` parchment atlas with 16 monument sprites, a working `DaoDoScene` (atlas/halo fix in flight), and a live `FightScene` running portrait cards + shader overlays. **Beyond those flagship surfaces, v2 suffers severe, systematic asset, visual, UX, and audio regressions relative to v1:**

| Dimension | v1 Reality | v2 Current State | Severity |
|---|---|---|---|
| **Secondary windows (16 + `succession` + `tribulation`)** | 42 `.gd` files, 200+ painted asset refs, `NonCombatVfxFx` bursts, `HistoricalChartCanvas`, `LineageTreeCanvas` | **18/18** windows have **`0` `<img>` tags and `0` `/assets/` refs**; **5–18%** of v1 line count; **9 `<PlaceholderArt>`** magenta frames | **P0** |
| **Overlays (9) & shared UI components (6)** | Painted banners, `PlaceLandPlate` (`1,494` place illustrations), `ItemCardView`, portraits, destiny bursts | **9/9** overlays & **6/6** shared components have **`0` `<img>` tags and `0` `/assets/` refs**; **6 `<PlaceholderArt>`** frames | **P0** |
| **Audio runtime wiring (`596` files)** | 5-bus mixer + `MusicDirector` (9 pools) + `AmbienceDirector` (5 pools) + `audio_cue_router.gd` (38/39 SFX, 9 UI cues) | `AmbienceDirector` has **0 callers**; **36/37** SFX cues & **7/9** UI cues have **0 callers**; `MusicDirector` boots `setPaused(true)` with **0** `evaluateContext` calls; `CombatSfxMixer` is constructed **without `engine` or `loader`** | **P0** |
| **Fight VFX & animation** | P4b living fighters, 105 direct VFX refs, 192 `vfx_recipes.json` assets, multi-beat choreography, 23 tribulation bosses, 14 xianxia rigs, status auras, companions | P4a portrait cards; `fbNormMesh` hard-disabled; `particleMat` `uHasTexture` stays `0`; `statuses` & `companion` computed then **discarded**; `recipe.beats`, `tribulation_bosses`, `vfx/xianxia/` (14), `vfx/tribulation/` (3) **completely ignored** | **P0** |
| **Map living & painted layers** | `canvas_map_terrain.gdshader` (58 uniforms), `map_essence_weave.gdshader` (194L), `alive_layer.gd` (4,222L, 15 VFX textures), `paper_hi/` (127 tiles), `map/places/` (481 sprites), 81 `map/symbols/` | `TERRAIN_FRAG` drops to 19 uniforms; **`map_essence_weave` unported**; **`alive_layer` absent (0/15 VFX)**; **`paper_hi/` 0/127**; **`map/places/` 0/481**; **`map/symbols/` 65/81 unused**; **`map/terrain/` 0/8**; **Row 1 & Row 2 lens buttons share identical 4 IDs** | **P0** |
| **Unported HUD & widget modules** | 10 dedicated modules (`alive_layer`, `historical_chart_canvas`, `lineage_tree_canvas`, 4 observer widgets, `onboarding_hint_banner`, `season_pause_banner`, `toast_stack`, `alert_row`) | **All 10 completely absent** (0 hits / 0 components) | **P1** |
| **Rosewood 9-slice UI kit (`assets/ui/kit.json`)** | All 12 nine-slice/ornament kit pieces + full `assets/ui/` (44 files) | **9 of 12 `kit.json` pieces have 0 hits** (`frame_board`, `frame_window`, `bar_trough`, `card_tooltip`, `header_ribbon_wood`, `corner_flourish_brass`, `crest_socket_realm`, `rarity_ribbon_mask`, `tooltip_pin_brass`) | **P1** |
| **Non-combat VFX (`non_combat_vfx_fx.gd`)** | 1,116L, 7 painted flipbook textures (`heal_*`, `imp_*`) used in 11 windows/overlays | `render/fx/non_combat_fx.ts`: 271L, **`0` asset refs** | **P1** |
| **Shaders (20 `.gdshader` files)** | 1 Dao Do + 17 Fight + 2 Map | 19/20 have GLSL equivalents, **1 completely missing** (`map_essence_weave.gdshader`); **1 dead at runtime** (`vfx_flipbook`); **1 heavily stripped** (`canvas_map_terrain.gdshader`, 58→19 uniforms) | **P1** |

---

## Methodology

Four deterministic Python scripts were run against the live checkouts (zero guessing from memory):
1. **Literal & dynamic asset scan:** Every quoted `assets/<cat>/...` reference in `my-game-oracle/src/ui/**/*.{gd,gdshader,tscn,tres}` vs `my-game/v2/apps/{web,desktop}/src/**/*.{ts,tsx,css,js,glsl}`, cross-checked against actual files on disk (excluding `.import` / `.uid`).
2. **Data-driven indirection scan:** `assets/data/audio_config.json`, `assets/data/vfx_recipes.json`, `assets/ui/kit.json`, `assets/icons/dao_do/game/icons.json`, `assets/data/dao_do_halos.json`, and CSS `url("/assets/...")` rules.
3. **Runtime consumption scan:** Verified whether computed/exported fields (`statuses`, `companion`, `propUrl`, `fbNormMesh`, `AmbienceDirector`, `CombatSfxMixer`, `MusicDirector`) actually reach rendering or audio output.
4. **Window/widget parity scan:** Mapped all 42 `src/ui/windows/*.gd` files + `map_screen.gd`, `map_view.gd`, `alive_layer.gd`, `dao_do/*`, `fight/*`, `hud/*`, `tooltip/*`, `settings/*`, `widgets/*`, and `audio/music_player_widget.gd` to their v2 counterparts.

---

## 1. Unused v1 Asset Diff (`my-game-oracle/src/ui/` vs `v2/apps/{web,desktop}/src/`)

### 1.1 Master Category Summary

Counts under **DISK** exclude `.import` and `.uid` sidecars. `MISS_LIT` = literal paths referenced in v1 `src/ui/` that exist on disk and are absent from v2 source literals; `MAYBE_DYN` = v1 literal paths potentially covered by a v2 template literal.

| Category | DISK | v1 Lit | v2 Lit | `MISS_LIT` | `MAYBE_DYN` | v1 Dyn | v2 Dyn | v1 Dirs | v2 Dirs | Missing Dirs in v2 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `icons/` | 4,356 | 271 | 139 | 126 | 67 | 45 | 5 | 17 | 12 | `dao_do/` (non-game), `effects/`, `insects/`, `techniques/` |
| `ui/` | 44 | 6 | 10 | 1 | 1 | 2 | 1 | 3 | 4 | `assets/ui/` root (`kit.json`) |
| `art/` | 1,631 | 17 | 7 | 13 | 0 | 5 | 0 | 3 | 1 | `art/places/` (1,494), `art/tiles/` (113) |
| `map/` | 705 | 1 | 20 | 1 | 0 | 1 | 0 | 2 | 3 | *(sub-dirs `paper_hi/`, `places/`, `terrain/` loaded dynamically in v1 `map_view.gd` — 0 hits in v2!)* |
| `vfx/` | 327 | 117 | 32 | 72 | 15 | 6 | 2 | 11 | 5 | `dao_do/` (60)*, `map/` (15), `masks/domains/` (58)**, `projectiles/` (26)**, `tribulation/` (3), `xianxia/` (14) |
| `portraits/` | 2,758 | 3 | 3 | 2 | 0 | 4 | 4 | 3 | 3 | `portraits/beasts/` (16), `portraits/tribulation/` (30) |
| `illustrations/` | 55 | 1 | 0 | 1 | 0 | 2 | 0 | 1 | 0 | `illustrations/great_projects/` (55) |
| `audio/` | 596 | 2 | 0 | 2 | 0 | 0 | 0 | 2 | 0 | Loaded via `audio_config.json` (but SFX/Ambience/Music largely unwired — see §1.8) |
| `data/` | 236 | 19 | 11 | 16 | 0 | 2 | 1 | 3 | 1 | `data/l10n/vi/` (53 files — v2 uses `.po` instead), plus 13 JSON literals not directly referenced in v2 UI |
| `l10n/` | 3 | 1 | 1 | 0 | 0 | 0 | 0 | 1 | 1 | — |
| `fonts/` | 11 | 0 | 5 | 0 | 0 | 0 | 0 | 0 | 1 | v2 serves 6 font files from `v2/apps/web/public/fonts/` |

*\* `assets/vfx/dao_do/` (60 files) is dynamically referenced via `assets/data/dao_do_halos.json` in the in-flight Dao Do halo loader (`halo_mesh.ts` / `medallion_atlas.ts`), though 0 direct path strings appear in v2 source.*  
*\*\* `vfx/masks/domains/` (58) and `vfx/projectiles/` (26) are passed via `vfx_recipes.json` URL normalization in `vfx_timeline.ts` (let's note exact caveat in §1.2).*

### 1.2 `assets/vfx/` (327 files) — Exact Subdirectory Inventory

| Subdirectory | Disk Files | v1 `vfx_recipes.json` / Code | v2 Files With Path Hits | v2 Runtime Status |
|---|---:|---|---|---|
| `assets/vfx/map/` | **15** | `alive_layer.gd:24-70` (all 15!) | **0 files** | **COMPLETELY UNUSED** — `map_spirit_mist_ribbon.webp`, `map_qi_filament_tile.webp`, `map_spirit_sparkle_cluster.webp`, and all 12 `map_b_*.webp` (`am_shadow`, `bang_frost`, `hoa_ember`, `kim_sword_a/b`, `loi_thunder`, `moc_jade_a/b`, `phong_wind`, `quang_gold`, `tho_amber`, `thuy_aqua`) |
| `assets/vfx/xianxia/` | **14** | `fight_vfx_layer.gd:80-93` (all 14!) | **0 files** | **COMPLETELY UNUSED** — `sword_intent_blade`, `iron_chain_link`, `curse_seal_lock`, `golden_temple_bell`, `bronze_furnace_crest`, `jade_vine_crest`, `spirit_lantern_rig`, `talisman_fan_rig`, `frost_crown_rig`, `crane_gale_ribbon`, `phoenix_plume_crest`, `stone_stele_pillar`, `thunder_drum_coil`, `guqin_chord_arc` |
| `assets/vfx/tribulation/` | **3** | `fight_vfx_layer.gd:149-151` + `vfx_recipes.json` (`tribulation_bosses` `vortex_tex`, `seal_tex`, `pillar_tex`) | **0 files** | **COMPLETELY UNUSED** — `trib_heaven_bolt_pillar.webp`, `trib_phase2_seal_burst.webp`, `trib_sky_vortex_halo.webp` |
| `assets/vfx/companions/` | **8** | Fight companion strikes | `archetypes.ts`, `persistent_layer.ts` | **DEAD AT RUNTIME** — `evalFightFrame` emits `companion` (`vfx_timeline.ts:268`), but neither `fight_scene.ts` nor `FightScreen.tsx` reads `.companion`! |
| `assets/vfx/status_auras/` | **8** | Fight lingering status auras | `archetypes.ts`, `persistent_layer.ts` | **DEAD AT RUNTIME** — `evalFightFrame` emits `statuses` (`vfx_timeline.ts:218`), but neither `fight_scene.ts` nor `FightScreen.tsx` reads `.statuses`! |
| `assets/vfx/props/` | **27** | 26 unique `prop_id` in `vfx_recipes.json` | `archetypes.ts`, `vfx_timeline.ts` | **HALF-WIRED** — `propBurn` loads 1 prop (`fight_scene.ts:454-458`), **but `particleMat` never sets `uHasTexture = 1`** (`fight_mesh_bank.ts:336`, `fight_scene.ts:460-473`), ignoring `p.propUrl` so all 64 instanced particles render as untextured glowing orbs! |
| `assets/vfx/flipbooks/` | **98** | 75 `impact_flipbook`, 8 `heal_flipbook`, 15 `trib_*.webp` (`fight_vfx_layer.gd:95-330`) | `archetypes.ts` (6 literals), `vfx_timeline.ts` (1 literal: `imp_ko_heaven_shatter.webp`) | **PARTIAL / BROKEN** — `fbNormMesh` (`vfx_flipbook`) is hard-disabled at `fight_scene.ts:451-452` (`fbNormMesh.visible = false`); only 1 `flipbookAdd` slot renders at a time; all **15** `trib_*.webp` flipbooks & **all 7** `non_combat_vfx_fx.gd` flipbook calls (`heal_lotus_bloom`, `heal_jade_rain`, `heal_golden_furnace`, `imp_talisman_detonate`, `imp_cinnabar_seal`, `imp_ko_heaven_shatter`, `imp_thunder_cloud`) outside combat are **unused** |
| `assets/vfx/masks/domains/` | **58** | 57 unique `domain_mask` in `vfx_recipes.json` + `tribulation_strike.webp` | 0 literal hits | Dynamic via `vfx_timeline.ts:402` (`normalizeVfxUrl(recipe?.domain_mask)`) — works only for single active domain at `tier >= 2`; `tribulation_strike.webp` literal absent |
| `assets/vfx/projectiles/` | **26** | 26 unique `projectile_sprite` in `vfx_recipes.json` | 0 literal hits | Dynamic via `vfx_timeline.ts:360` (`normalizeVfxUrl(sig?.projectile_sprite)`) — only `leadBolt = f.bolts[0]` gets a sprite mesh (`fight_scene.ts:418-427`); `bolts[1..3]` and `tribulation_bosses[].secondary_projectile` get NO sprite texture! |
| `assets/vfx/wards/` | **10** | 57 wards in `vfx_recipes.json` | `archetypes.ts`, `persistent_layer.ts` | Wired for 2 hardcoded styles only (`"porcelain"`, `"obsidian"`/`"jade_lotus"` at `vfx_timeline.ts:391-392`) — **ignores `vfx_recipes.json` `wards[id].texture_path`!** |
| `assets/vfx/dao_do/` | **60** | `way_graph_view.gd:2329-2331` + `dao_do_halos.json` | 0 literal hits (`halo_mesh.ts` via JSON) | In-flight Dao Do halo fix loads dynamically from `dao_do_halos.json` (capped at `MAX_PAINTED_HALOS = 24`) |

### 1.3 `assets/map/` (705 files) — Exact Inventory

| Path | Disk Files | v2 Status |
|---|---:|---|
| `map_far_paper.jpg`, `map_near_relief.jpg`, `continent_11_province_ids.bin`, `continent_11_provinces.json` | 4 | **USED** (`render/map/map_assets.ts:11-14`) |
| `continent_11_grid.bin`, `continent_11_qi.bin`, `map_paper_16px.jpg`, `map_paper_overview.jpg` | 4 | **UNUSED** (0 hits — qi flow/density & grid elevation/biome/river data not loaded!) |
| `assets/map/paper_hi/` | **127** | **UNUSED** (0 hits — high-res zoom parchment tiles missing) |
| `assets/map/places/` | **481** | **UNUSED** (0 hits — bespoke painted map landmark sprites missing) |
| `assets/map/terrain/` | **8** | **UNUSED** (0 hits — biome terrain textures missing) |
| `assets/map/symbols/` | **81** | **16 used / 65 unused** (`map_symbols.ts:23-40` loads 7 great-sect palaces + 7 generic tiers + `gp_hai_de` + `gp_thuong_hoi_quan`; **drops** `mine.png`, `gp_dan_lo.png`, `gp_ho_thanh_dai_tran.png`, `gp_linh_dien.png`, `gp_linh_mach_cu.png`, `gp_tang_kinh_cac.png`, `gp_thien_the.png`, `gp_tinh_that.png`, `gp_tu_linh_dai_tran.png`, and ~56 `symbols/places/*.png`!) |

### 1.4 `assets/art/` (1,631 files) & `assets/illustrations/` (55 files)

| Path | Disk Files | v2 Hits | Missing in v2 |
|---|---:|---|---|
| `assets/art/places/` | **1,494** | **0 path hits** | ALL painted place/landmark illustrations (`portrait_picker.gd:148`, `places_panel.gd:2271`, `quests_window.gd`). Directly causes `<PlaceholderArt label="LAND" />` in `PlaceLandPlate.tsx:86`! |
| `assets/art/tiles/` | **113** | **0 hits** | ALL biome tile artworks (`portrait_picker.gd:156` + `tile_biome_art.json`). |
| `assets/art/ui_banners/` | **24** | 7 filenames (`sect_helpers.ts`, `portrait_resolver.ts`) | **13 v1 literal banners missing on disk-verified check:** `arc_blood_vendetta.png`, `arc_fallen_sect_revival.png`, `arc_forbidden_bond.png`, `arc_hermit_inheritance.png`, `arc_mentor_betrayal.png`, `arc_prodigy_rivalry.png`, `arc_relic_scramble.png`, `event_road.png`, `observer_chronicle_header.png`, `observer_economy_header.png`, `observer_war_header.png`, `thien_dao_header.png`, `tribulation_storm.png` |
| `assets/illustrations/great_projects/` | **55** | **0 path hits** | ALL Great Project stage illustrations (`province_window.gd:321,324`, `sect_window.gd`, `codex_window.gd:1976` `ho_thanh_dai_tran.png`) |

### 1.5 `assets/portraits/` (2,758 files)

| Path | Disk Files | v2 Status |
|---|---:|---|
| `assets/portraits/cast/` | 2,542 | Dynamic (`character/portrait_resolver.ts:109`, `render/fight/portrait_resolver.ts:114`) |
| `assets/portraits/type/` | 168 | Dynamic fallback (`portrait_resolver.ts:127-128`) |
| `assets/portraits/beasts/` | **16** | **0 hits** (`fight_screen.gd:12223,12228,12247`, `beasts_window.gd`) — causes `<PlaceholderArt label="BEAST" />`! |
| `assets/portraits/tribulation/` | **30** | **0 hits in both v2 and v1 `src/`** (unwired assets on disk; could upgrade `tribulation/route.tsx:194` `<PlaceholderArt label="BOSS" />`!) |
| `assets/portraits/training_dummy.webp` | 1 | Missing in v2 (`debug_console.gd:1647`) |

### 1.6 `assets/icons/` (4,356 files)

| Subdirectory | Disk Files | v2 Path Hits | v2 Filename Hits | Notes |
|---|---:|---|---:|---|
| `icons/arts/` | 668 | `fight_dashboard_data.ts` | dynamic only | Used in fight dashboard; **NOT** used in `wiki` (`wiki_helpers.ts`) or `character` |
| `icons/buildings/` | 21 | `wiki_helpers.ts` only | 9 | **0 usage** in `provinces/`, `abode/`, `sect/`, `codex/` (`gathering_array.png`, `road.png`, `warding_wall.png` missing literals) |
| `icons/dao_do/` | 1,876 | `medallion_atlas.ts` (`game/` 5 files) | 1 | `game/` sheets (`di-sheet-0..3.webp` + `icons.json`) wired in flight; `_src/` (1,868) are source icons for wiki/tooling; `CATALOGUE.json`, `FRAMES.json`, `INDEX.json` unused |
| `icons/hud/` | 10 | HUD, char, market, sect, wiki | 9 | Missing literal `res_renown.png` (`character_window.gd:5721`) |
| `icons/insects/` | **8** | **0 files** | **0** | **COMPLETELY UNUSED** (`fight_screen.gd:12204,12207`, `beasts_window.gd`, `codex_window.gd`, `wiki_window.gd:960`) |
| `icons/items/` | 885 | char, fight, market, wiki | 21 | **0 usage** in `inventory/`, `abode/`, `barter/`, `auction/`, `refining/`, `talismans/`, `codex/`, `ItemCardView`! Breakdown on disk: `named_*` **731**, `pill_*` **35**, `artifact_*` **32**, `herb_*` **28**, `material_*` **25**, `treasure_*` **14**, `talisman_*` **13**, `cong_*` **6**, `diagram_*` **1** |
| `icons/status/` | 165 | `fight_dashboard_data.ts` only | 17 | Dynamic `buff_${elSlug}.png` only; misses `debuff_*`, `counter_*`, `stance_*`, `effect_*`, `status_*` outside fight |
| `icons/symbols/` | 80 | rail, char, fight, wiki | 19 | Missing `elem_%s_cb.png` colourblind element variants (`rosewood_theme.gd:932`) |
| `icons/techniques/` | **295** | **0 files** | **0** | **COMPLETELY UNUSED** (`ui_symbols.gd:448-449`, `dao_way_icons.gd:196-534`, `wiki_window.gd:958`) |
| `icons/ties/` | 11 | char, wiki | 5 | **0 usage** in `relationships/route.tsx`! |
| `icons/trade_goods/` | 62 | `market/` only | 7 | **0 usage** in `economy/`, `abode/`, `provinces/`, `refining/`, `barter/`! |
| `icons/traits/` | 158 | `wiki_helpers.ts` only | 5 | Dynamic trait icons missing from `character/` overview? (verify `CharacterOverviewTab.tsx` uses `wiki` vs direct) — `traits/index.json` unused |
| `icons/ui/` | 98 | HUD, rail, char, fight, market, sect, wiki | 38 | **~60 unused**, incl. **all 10 medallions** (`medallion_battle_clash`, `breakthrough`, `divine_decree`, `drama_climax`, `legend_death`, `prosperity`, `realm_power`, `relic_spark`, `sect_politics`, `world_happenings`), **18+ clock/verdict/category badges** (`badge_auto_pause_gear`, `badge_cat_bond/death/duel/era/realm/relic/travel/tribulation`, `badge_clock_pause/play/run_until/step`, `badge_memorial_tablet`, `badge_verdict_yes/no`, `badge_warn_brass`, `badge_watch_star(_double)`), **4 medals** (`medal_observer_elite`, `medal_rank_1_gold/2_silver/3_bronze`), **`achievement_earned.png`**, **`bubble_abode.png`**, **`bubble_people.png`**, **`prov_access.png`**, **`prov_pop.png`**, **`seal_sandbox.png`**, **`seal_thien_dao.png`**, **`status_star.png`** |
| `icons/wards/` | 17 | fight, wiki | 11 | Missing literals `ward_fire_shunning_veil.png`, `ward_still_lake_aura.png`, `ward_thousand_layer_cloud.png` |

### 1.7 `assets/ui/` (44 files) & `assets/ui/kit.json` (12 nine-slice pieces)

**9 of 12 `kit.json` pieces have `0` hits anywhere in v2** (`frame_board`, `frame_window`, `bar_trough`, `card_tooltip`, `header_ribbon_wood`, `corner_flourish_brass`, `crest_socket_realm`, `rarity_ribbon_mask`, `tooltip_pin_brass`). Only `plaque_wood` (1), `plaque_cinnabar` (1), and `divider_brass_filigree` (5) are referenced.

File-by-file status (only CSS/TS/TSX references counted; `rosewood.css` uses `tex_parchment.png`, `tex_rosewood.png`, `topbar_strip.png`, `plaque_wood.png`, `plaque_cinnabar.png`; `PlayerPortraitDock.tsx` uses `topbar_socket.png` & `frame_portrait_realm_{0..4}.png` dynamically):

| Status | Files |
|---|---|
| **Used in v2 (16)** | `textures/tex_parchment.png`, `textures/tex_rosewood.png`, `topbar/topbar_strip.png`, `topbar/topbar_socket.png`, `plaques/plaque_wood.png`, `plaques/plaque_cinnabar.png`, `ornaments/divider_brass_filigree.png`, `ornaments/seal_jade.png`, `ornaments/seal_vermilion.png`, `ornaments/watermark_bagua.png`, `ornaments/frame_portrait_realm_{0..4}.png` (5 dynamic), `kit.json` (Wait: string ref only — verify CSS doesn't parse `kit.json`!) |
| **Unused in v2 (28)** | `bars/bar_trough.png` (+`_1x`), `frames/card_tooltip.png` (+`_1x`), `frames/frame_board.png` (+`_1x`), `frames/frame_window.png` (+`_1x`), `ornaments/corner_flourish_brass.png` (+`_1x`), `ornaments/crest_socket_realm.png` (+`_1x`), `ornaments/divider_brass_filigree_1x.png`, `ornaments/frame_portrait_hero.png`, `ornaments/header_ribbon_wood.png` (+`_1x`), `ornaments/rarity_ribbon_mask.png` (+`_1x`), `ornaments/tooltip_pin_brass.png` (+`_1x`), `plaques/plaque_cinnabar_1x.png`, `plaques/plaque_wood_1x.png`, `topbar/topbar_cartouche.png` (+`_1x`), `topbar/topbar_divider.png` (+`_1x`), `topbar/topbar_socket_1x.png`, `topbar/topbar_strip_1x.png` |

*(Note: `_1x.png` variants exist for Godot's `StyleBoxTexture` 1x scaling and are intentionally unnecessary in CSS/HiDPI web; the real missing painted UI art is the **12 distinct base PNGs**: `bar_trough`, `card_tooltip`, `frame_board`, `frame_window`, `corner_flourish_brass`, `crest_socket_realm`, `frame_portrait_hero`, `header_ribbon_wood`, `rarity_ribbon_mask`, `tooltip_pin_brass`, `topbar_cartouche`, `topbar_divider`.)*

### 1.8 `assets/audio/` (596 files) & `audio_config.json` Runtime Wiring

| Audio Asset Pool | Disk Files | `audio_config.json` Entries | v1 Runtime | v2 Runtime Proof |
|---|---:|---:|---|---|
| `assets/audio/music/` | **76** | 9 pools (`calamity`, `event_special`, `map_peace`, `map_peace_medieval`, `map_peace_solo`, `menu`, `sect_theme`, `tribulation`, `war`) | Driven continuously by `music_director.gd` | `use_shell_media.ts:127-133` creates `MusicDirector` and calls **`director.setPaused(true)`**; **`evaluateContext()` is NEVER called anywhere outside `src/audio/`** — music never auto-starts or switches on fight/tribulation/sect/menu/calamity/war! |
| `assets/audio/ambience/` | **13** | 5 pools (`abode_sanctum`, `map_default`, `market_auction`, `tribulation_storm`, `winter_peaks`) | Driven by scene/season | **`AmbienceDirector` has `0` callers in `App.tsx` or `src/ui/`** — 100% silent / dead code! |
| `assets/audio/sfx/` | **496** | 37 cues (38/39 disk entries referenced in v1 `audio_cue_router.gd` + `combat_sfx_mixer.gd`) | Routed on every gameplay event | **36/37 cues have `0` literal callers in v2!** Only `CombatSfxMixer` is instantiated at [FightScreen.tsx:210](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/fight/FightScreen.tsx#L210) — **WITHOUT `engine` or `loader` (`new CombatSfxMixer({ recipes: handle.sfxRecipes })`)**, so it runs virtual voices with NO Web Audio output, and [FightScreen.tsx:352](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/fight/FightScreen.tsx#L352) only calls `playArt(row.name, { tier: 1 })` (hardcoded tier 1, skips hit/crit/ward/evade/KO/tribulation)! |
| `assets/audio/ui/` | **10** | 9 cues (`alert_warn`, `refusal`, `save_ok`, `tab_switch`, `toast_notify`, `window_close`, `window_open`, + 2 others) | Played on clicks, tabs, saves, alerts | **`0` `playUi`/`playSfx`/`playCue` calls exist anywhere outside `src/audio/`!** 7/9 UI cue IDs never appear in v2. |

---

## 2. Window-by-Window Audit (All 42 `src/ui/windows/*.gd` + Map + Dao Do + Fight + HUD + Overlays)

### 2.1 Flagship 7 Screens

1. **`map` (`map_screen.gd` 25,228L + `map_view.gd` 9,686L + `alive_layer.gd` 4,222L → `ui/hud/` 2,380L + `render/map/` 3,162L)**
   - **What works:** Painted `map_far_paper.jpg` / `map_near_relief.jpg`, province ID SDF coastlines, 1,770 extruded border lines, 16 painted palace/city/harbor symbols (`map_symbols.ts`), floating labels, zoom/pan, hover/click picking.
   - **Concrete regressions:**
     - **Zero `alive_layer.gd` port:** All **15** `assets/vfx/map/*.webp` textures unused (no drifting spirit mist ribbons, qi filaments, sparkles, or elemental/sword/petal ambient life).
     - **`map_essence_weave.gdshader` completely unported** (0 hits).
     - **`canvas_map_terrain.gdshader` heavily stripped** (58 uniforms → 19): drops `river_map`, `elev_map`, `biome_map`, `relief_map`, `noise_map`, `biome_tex`, `painted_land`, `tex_tiles`, `edge_noise`, `edge_warp`, `cloud_shadow`/`cloud_cover`, `temp_map`, `snow_hatch_col`, `qi_color_map`, `qi_flow_map`, `river_flow`, `water_glint`.
     - **Missing painted tiles & landmarks:** `paper_hi/` (127 tiles), `map/places/` (481 sprites), `map/terrain/` (8 files), `continent_11_grid.bin`, `continent_11_qi.bin`, and 65/81 `map/symbols/` PNGs unused.
     - **Fake duplicate bottom-bar buttons:** [MapBottomBar.tsx:90-137](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/hud/MapBottomBar.tsx#L90-L137) binds Row 1 (`Terrain`, `Seats & Cities`, `Trade Hub`, `Wilds & Realms`) and Row 2 (`Terrain`, `Dev`, `Goods`, `War`) to the **exact same 4 lens IDs** (`sect_realms`, `population`, `tax_base`, `qi_density`)!
     - **Stale WIP tooltip:** [MapBottomBar.tsx:242](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/hud/MapBottomBar.tsx#L242) still shows `title="Bật/tắt ranh giới (chờ đồng bộ shader bản đồ)"`.
     - **Missing HUD banners/feedback:** Zero `onboarding_hint_banner.gd` (map hint toast), zero `season_pause_banner.gd`, zero `toast_stack.gd`, zero `alert_row.gd`, zero observer chrome (`observer_clock_bar`, `observer_spotlight_strip`, `observer_watchlist_popover`, `observer_world_pulse_dock`).

2. **`character` (`character_window.gd` 10,288L, 158 funcs → `ui/windows/character/` 1,596L, 31 `<img>`, 74 asset refs — 16% of v1)**
   - **What works:** Warm parchment parity on Overview (`CharacterOverviewTab.tsx`), painted portrait + `frame_portrait_realm_{0..4}`, 5 tabs, 8-phase `BreakdownTable`, quick-links.
   - **Concrete regressions:**
     - **Tab 1 replaced:** v1's `const TABS` starts with `["interact", "Interact", ["interact", "verbs"]]` (direct cultivator interactions); v2 [character/route.tsx:176](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/character/route.tsx#L176) replaces it with `biography` — social/interaction verbs are gone from the character sheet.
     - **Missing `LineageTreeCanvas`:** v1 preloads `lineage_tree_canvas.gd` (1,263L); v2 has **0** lineage tree widget.
     - **Missing `NonCombatVfxFx`:** v1 uses `TEX_JADE_RAIN`, `TEX_LOTUS_BLOOM`, `play_radial_celebration`; v2 has 0 VFX bursts.
     - **Missing `res_renown.png`** (`character_window.gd:5721`).

3. **`dao_do` (`dao_do_screen.gd` 4,416L + `dao_do_canvas.gd` 4,312L + `way_graph_view.gd` 3,289L + `way_glimpse_modal.gd` 1,746L + `side_tree_view.gd` 1,694L → `ui/windows/dao_do/` 2,765L + `render/dao_do/` 4,411L)**
   - **Status note:** Medallion sprite sheets (`di-sheet-0..3.webp` + `icons.json`) and additive halos (`dao_do_halos.json`) are actively wired in the current working tree (`medallion_atlas.ts`, `halo_mesh.ts`, `dao_scene.ts`, `vortex_mesh.ts`).
   - **Concrete regressions remaining:**
     - **No `WayGlimpseModal` card UI:** v1 has a dedicated 1,746L `way_glimpse_modal.gd` (Bagua watermark + `play_way_unlock_burst`); v2 [WayPanel.tsx:59-105](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/dao_do/WayPanel.tsx#L59-L105) renders Glimpse Offers as plain compact text rows inside a sidebar.
     - **No `NonCombatVfxFx.play_dao_do_allocate_vfx`**, no `ui/ornaments/watermark_bagua.png` overlay in `SideTreePanel.tsx` / `WayPanel.tsx`.
     - **`SideTreePanel.tsx`** renders a flat card list instead of v1's interactive tree/graph (`side_tree_view.gd`, 1,694L).
     - **`icons/techniques/` (295) & `icons/traits/` (158)** used by `dao_way_icons.gd` are unused in Dao Do UI.
     - **`WayPanel.tsx:194`** caps visible ways list at 80 matches.

4. **`fight` (`fight_screen.gd` 12,828L + `fight_vfx_layer.gd` 17,112L → `ui/windows/fight/` 2,921L + `render/fight/` 3,023L)**
   - **What works:** All 17 fight shaders exist as GLSL constants, live Y200 practice fight via `SimHost`, painted arena backdrop, realm-framed portrait cards, dual trays, formation editor, autopsy verdict card, scrub bar.
   - **Concrete regressions (all verified by exact line):**
     - **P4a portrait cards instead of P4b living fighters** ([fighter_visual.ts:65](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/fighter_visual.ts#L65), [fight_scene.ts:224](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/fight_scene.ts#L224)).
     - **`vfx_flipbook` (normal-blend) hard-disabled:** [fight_scene.ts:451-452](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/fight_scene.ts#L451-L452) unconditionally executes `if (fbNormMesh !== undefined) fbNormMesh.visible = false;`.
     - **Instanced particles untextured:** [fight_mesh_bank.ts:336](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/fight_mesh_bank.ts#L336) initializes `uHasTexture: { value: 0 }` and `fight_scene.ts:460-473` **never updates it or binds `p.propUrl`** — all 27 prop textures stay invisible as particles!
     - **`statuses` (8 `aura_*.webp`) & `companion` (8 `comp_*.webp`) dead code:** emitted in `vfx_timeline.ts:218,268`, **0 reads** in `fight_scene.ts` or `FightScreen.tsx`.
     - **`recipe.beats` completely ignored** (0 occurrences in `vfx_timeline.ts`) — v2 plays a single synthesized pose/layer snapshot instead of v1's multi-beat choreography.
     - **`tribulation_bosses` (23 bosses) ignored** — `vortex_tex`, `seal_tex`, `pillar_tex` (`assets/vfx/tribulation/`), 15 `trib_*.webp` flipbooks, and `secondary_projectile` have **0 reads** in `vfx_timeline.ts` / `fight_scene.ts`.
     - **`assets/vfx/xianxia/` (14 rig sprites)** completely unused; `rigs.ts` emits procedural trigonometric particle offsets only.
     - **Multi-bolt sprites dropped:** only `f.bolts[0]` binds `projSprite` (`fight_scene.ts:418-427`).
     - **Ward shells ignore `vfx_recipes.json` `wards[].texture_path`:** hardcoded to `"porcelain"`, `"obsidian"`, `"jade_lotus"` ([vfx_timeline.ts:391-392](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/vfx_timeline.ts#L391-L392)).
     - **`assets/icons/insects/` (8) & `assets/portraits/beasts/` (16)** completely unused (`fight_screen.gd:12204-12247`).
     - **Silent `CombatSfxMixer`:** [FightScreen.tsx:210](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/fight/FightScreen.tsx#L210) omits `engine` & `loader`; [FightScreen.tsx:352](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/fight/FightScreen.tsx#L352) hardcodes `{ tier: 1 }` and only triggers on `row.kind === "art"`.

5. **`sect` (`sect_window.gd` 4,438L → `ui/windows/sect/` 985L, 9 `<img>`, 26 asset refs — 22% of v1)**
   - **What works:** Parchment header, hegemony rank, Great Sects painted mountain banners (`SectGreatList.tsx`), virtualized 844-member roster, 4 tabs (`overview`, `great`, `diplomacy`, `works`).
   - **Concrete regressions:**
     - **0 `assets/illustrations/great_projects/*.png`** (`sect_window.gd` renders stage-specific `_s%d.png` great project illustrations).
     - **0 `NonCombatVfxFx.play_sect_rank_up_burst`**.
     - **0 `sfx_sect_rank_bell`**.

6. **`market` (`market_window.gd` 4,792L → `ui/windows/market/` 1,339L, 15 `<img>`, 34 asset refs — 28% of v1)**
   - **What works:** Top balance bar, 4 tabs (`buy`, `sell`, `pavilion`, `auctions`), grouped listings, `MarketDetailPane`, painted trade-good/item icons.
   - **Concrete regressions:**
     - **Entire `shadow_desk` tab dropped** (`market_window.gd:399-926+` `_build_shadow_desk_tab`, 0 hits in v2 `market/route.tsx`).
     - **0 `sfx_trade_spirit_stones`** / auction cues.
     - Only **7/62** `assets/icons/trade_goods/` filenames explicitly referenced (dynamic lookup covers `trade_goods/${norm}.png` for buy listings, while `items/` icons use only partial mappings).

7. **`wiki` (`wiki_window.gd` 1,310L + `wiki_data.gd` 1,001L → `ui/windows/wiki/` 788L, 10 `<img>`, 92 asset refs — 60% of v1)**
   - **What works:** Closest parity among all windows — 8 tabs, live search, jade count badge, framed icon tiles, detail reader.
   - **Concrete regressions:**
     - `wiki_helpers.ts` maps **8** icon directories vs v1 `wiki_window.gd`'s **12** — **missing** `icons/arts/` (668), `icons/dao_do/` (1,876), `icons/insects/` (8), `icons/techniques/` (295), and `icons/trade_goods/` (62) (wiki entry cards in those groups cannot display their real v1 art).

---

### 2.2 All 16 Secondary Windows + `succession` + `tribulation` (ALL 18 = `0` `<img>` / `0` `/assets/`!)

| v1 File | v1 Lines / Funcs | v1 Assets / Charts / VFX | v2 Route | v2 Lines (%) | `IMG` / `AS` / `PH` / `SVG` | Key Missing v1 Features / Art |
|---|---:|---|---|---:|---|---|
| `abode_screen.gd` | 4,472 / 84 | 7 refs (`herb_*`, `pill_*`, `trade_goods/`), 11 `NonCombatVfxFx` (`TEX_LOTUS_BLOOM`, `TEX_JADE_RAIN`, `TEX_GOLDEN_FURNACE`, spirit array, harvest VFX) | `ui/windows/abode/route.tsx` | 545 (12%) | 0 / 0 / **2** / 0 | Generic card grid; **2 `<PlaceholderArt>`** (`ABODE`, `HERB`); no herb/pill/array art, no spirit array shader/VFX, no harvest VFX, no `sfx_field_plant`/`harvest` |
| `auction_house.gd` | 3,084 / 82 | 3 refs (`artifact_nhan`, `cong_phap_kim`, `named_blade-mirror-trace-sword`), `play_auction_win_burst` | `ui/windows/auction/route.tsx` | 542 (18%) | 0 / 0 / **1** / 0 | `<PlaceholderArt label="HALL" />`; no lot item icons, no gavel/win burst VFX, no `auction_won` SFX |
| `barter_window.gd` | 3,189 / 91 | **19** item/artifact/cong_phap/talisman/material icon refs | `ui/windows/barter/route.tsx` | 360 (11%) | 0 / 0 / 0 / 0 | Plain text lists; drops all item/artifact/talisman painted icons & rich appraisal card layout |
| `beasts_window.gd` | 4,698 / 58 | 7 refs (`portraits/beasts/`, `portraits/cast/`, `icons/insects/`), `play_beast_hatch_vfx` | `ui/windows/beasts/route.tsx` | 506 (11%) | 0 / 0 / **1** / 0 | `<PlaceholderArt label="BEAST" />`; drops all **16** beast portraits, all **8** insect icons, `TAB_BEASTS`/`TAB_INSECTS` rich view, hatch VFX, `beast_tame` SFX |
| `character_finder_window.gd` | 1,732 / 70 | Directory filters & portraits | `ui/windows/character_finder/route.tsx` | 319 (18%) | 0 / 0 / 0 / 0 | Basic search/sect/alive list; no portraits, no multi-facet filter chips/realm/trait sorting |
| `codex_window.gd` | 2,121 / 39 | **53** asset refs (arts, buildings, insects, items, `ho_thanh_dai_tran.png`, `bubble_abode.png`, `talisman_phu_bao.png`, `treasure_*`) | `ui/windows/codex/route.tsx` | 300 (14%) | 0 / 0 / 0 / 0 | Plain text tabs (`entries`, `origins`, `lives`); drops **all 53** illustrated codex icons & great project plate |
| `economy_window.gd` | 4,256 / 78 | **27** refs (`trade_goods/*`), **5 tabs** (`goods`, `markets`, `arbitrage`, `auctions`, `wonders`) | `ui/windows/economy/route.tsx` | 253 (**6%**) | 0 / 0 / 0 / 2 | Drops all 5 tabs & 27 trade-good icons; replaced by 2 basic SVGs (`economy-conservation-svg`, `economy-spreads-svg`) + conservation table |
| `inventory_window.gd` | 2,304 / 46 | 4 refs (`items/%s.png`, `named_*`) | `ui/windows/inventory/route.tsx` | 286 (12%) | 0 / 0 / 0 / 0 | Plain list with Equip/Use/Unequip; drops item icon grid, `ItemCardView` painted art, rarity ribbons |
| `news_window.gd` | 1,727 / 40 | Category badges & medallions | `ui/windows/news/route.tsx` | 151 (**9%**) | 0 / 0 / 0 / 0 | Minimal text feed; drops all category/medallion icons, rich filters, article banners |
| `province_window.gd` | 5,027 / 88 | **17** refs (`buildings/*`, `road.png`, `prov_access/dev/pop.png`, `trade_goods/*`, **55 `illustrations/great_projects/*`**) | `ui/windows/provinces/route.tsx` | 266 (**5%**) | 0 / 0 / 0 / 0 | Tiny summary stub; drops v1 section tabs, **all 55** Great Project stage illustrations, building icons, trade-good icons, province stat icons |
| `quests_window.gd` | 2,252 / 42 | `assets/art/places/%d.webp` | `ui/windows/quests/route.tsx` | 223 (10%) | 0 / 0 / 0 / 0 | Simple Active/Board list; drops place illustrations, quest medallions, rich objective timeline |
| `rankings_window.gd` | 1,989 / 43 | `win_rankings.png`, medals | `ui/windows/rankings/route.tsx` | 162 (**8%**) | 0 / 0 / 0 / 0 | Bare table; drops gold/silver/bronze rank medals (`medal_rank_1..3`), category ladders, portraits |
| `refining_window.gd` | 5,486 / 135 | **13** refs (`artifact_*`, `named_*`, `trade_goods/*`), **4 tabs** (`FORGE`/`BLUEPRINTS`/`UPGRADE`/`NATAL`), 8 `NonCombatVfxFx` (`TEX_GOLDEN_FURNACE`, `TEX_CINNABAR_SEAL`) | `ui/windows/refining/route.tsx` | 491 (**9%**) | 0 / 0 / **1** / 0 | `<PlaceholderArt label="KILN" />`; drops 13 painted artifact/material icons, furnace/seal VFX, `craft_forge`/`craft_pill`/`sfx_refine_crack_fail` |
| `relationships_window.gd` | 1,695 / 37 | `icons/ties/%s.png`, `icons/ui/tie_%s.png`, `play_dao_companion_bond_burst` | `ui/windows/relationships/route.tsx` | 268 (16%) | 0 / 0 / 0 / 0 | Text list; drops tie icons, NPC portraits, bond burst VFX, `sfx_dao_companion_guzheng` |
| `succession_screen.gd` | 3,115 / 81 | 6 `NonCombatVfxFx` (`attach_samsara_backdrop`) | `ui/windows/succession/route.tsx` | 319 (10%) | 0 / 0 / 0 / 0 | Text lineage cards; drops samsara animated backdrop VFX, portraits, visual tree |
| `talisman_screen.gd` | 3,926 / 120 | **13** refs (`talisman_*`, `diagram_manual.png`), **3 tabs** (`DRAW`/`PATTERNS`/`SEAL`), 7 `NonCombatVfxFx` (`TEX_CINNABAR_SEAL`, `TEX_TALISMAN_DETONATE`) | `ui/windows/talismans/route.tsx` | 412 (10%) | 0 / 0 / **2** / 0 | **2 `<PlaceholderArt>`** (`SEAL`, `PB`/`TL`); drops interactive draw canvas, all talisman icons, seal/detonate VFX, `craft_talisman`/`sfx_talisman_brush_seal` |
| `tribulation_screen.gd` | 3,495 / 63 | `tribulation_storm.png`, `talisman_%s.png`, `seal_vermilion.png`, **16 `NonCombatVfxFx`** (`attach_storm_sky_backdrop`, `trigger_lightning_flash`, `TEX_HEAVEN_SHATTER`) | `ui/windows/tribulation/route.tsx` | 393 (11%) | 0 / 0 / **1** / 0 | `<PlaceholderArt label="BOSS" />`; drops storm banner, storm sky shader backdrop, lightning flash VFX, talisman icons, `tribulation_*` SFX (and unused `portraits/tribulation/` 30 files exist on disk!) |
| `world_legends_window.gd` | 3,694 / 101 | **2** `HistoricalChartCanvas` (1,653L widget), `art/ui_banners/%s.png`, `icons/ui/%s.png` | `ui/windows/world_legends/route.tsx` | 287 (**8%**) | 0 / 0 / 0 / 2 | Drops historical canvas charts, all arc/era banners & medallions; replaced by 2 simple SVGs (`legends-eras-svg`, `legends-powers-svg`) |

### 2.3 All 9 Overlays & 6 Shared Components (ALL = `0` `<img>` / `0` `/assets/`!)

| v1 File (Lines) | v2 File (Lines, %) | `PH` | Missing v1 Features / Art |
|---|---|---:|---|
| `game_menu.gd` (3,278) | `ui/overlays/GameMenuOverlay.tsx` (533, 16%) | 0 | Missing `badge_lock_brass.png`, `badge_observer_eye.png`, pause-menu music ducking, `save_ok`/UI SFX |
| `centre_window.gd` (2,401) | `ui/overlays/EventDialogueModal.tsx` (335, 14%) | **1** | `<PlaceholderArt label="EVENT" />`; drops **all `event_*.png` banners** (`event_road.png`, etc.), `NonCombatVfxFx`, `event_open` SFX |
| `companion_material_picker.gd` (989) | `ui/overlays/CompanionMaterialPicker.tsx` (327, 33%) | **1** | `<PlaceholderArt label="NPC" />`; drops real `portraits/cast/` & item icons |
| `god_mode_drawer.gd` (8,784) | `ui/overlays/GodModeDrawer.tsx` (427, **5%**) | 0 | Tiny fraction of v1's 144-function authority drawer; drops `ui_banners/%s.png`, `icons/ui/%s.png`, rich item/trait/event/realm pickers |
| `observer_journal_window.gd` (857) | `ui/overlays/ObserverJournalOverlay.tsx` (435, 51%) | 0 | Drops `observer_chronicle_header.png`, `observer_economy_header.png`, `observer_war_header.png`, `thien_dao_header.png`, `icons/ui/*` medallions |
| `perk_picker_overlay.gd` (1,479) | `ui/overlays/PerkPickerOverlay.tsx` (212, 14%) | 0 | Drops `seal_vermilion.png`, **5 `NonCombatVfxFx`** (`play_destiny_perk_burst`) |
| `places_panel.gd` (3,284) | `ui/overlays/PlacesPanelOverlay.tsx` (272, **8%**) | 0 | Drops **all 1,494** `assets/art/places/*.webp` illustrations & `map/symbols/%s.png` |
| `map_context_menu.gd` (613) | `ui/overlays/MapContextMenu.tsx` (232, 38%) | 0 | Text-only context actions; no icons/tooltips |
| *(New game modal)* | `ui/overlays/TitleNewGameModal.tsx` (344) | **1** | `<PlaceholderArt label="EMBLEM" />`; drops `thien_dao_header.png`, `seal_thien_dao.png`, `watermark_bagua.png` |
| `focus_comparison.gd` (1,922) | `ui/components/FocusComparison.tsx` (247, 13%) | **1** | `<PlaceholderArt label="ITEM" />`; 0 real item icons |
| `illustrated.gd` (1,319) | `ui/components/IllustratedFrame.tsx` (122, 9%) | **1** | `<PlaceholderArt label={emblemLabel} />`; 0 real banner/ornament art |
| `item_card_view.gd` (1,682) | `ui/components/ItemCardView.tsx` (202, 12%) | **1** | `<PlaceholderArt label="ICON" />`; 0 `icons/items/` / `rarity_ribbon_mask.png` |
| `place_land_plate.gd` (1,947) | `ui/components/PlaceLandPlate.tsx` (202, 10%) | **1** | `<PlaceholderArt label="LAND" />`; 0 `art/places/` / `prov_access.png` / `status_star.png` |
| `build_preflight_strip.gd` (804) | `ui/components/BuildPreflightStrip.tsx` (245, 30%) | 0 | Uses 1 inline `<svg>` instead of painted verdict/warning badges |
| `text_panel.gd` (2,105) | `ui/components/TextPanel.tsx` (115, 5%) | 0 | Minimal wrapper; loses rich v1 parchment formatting/inline icons |

### 2.4 Unported v1 HUD, Widgets & Shared Chrome

**11 entire v1 UI modules have NO v2 port (0 hits in `v2/apps/web/src/`):**
1. `map/alive_layer.gd` (4,222L, 72 funcs, 15 `assets/vfx/map/*.webp` textures)
2. `widgets/historical_chart_canvas.gd` (1,653L)
3. `widgets/lineage_tree_canvas.gd` (1,263L)
4. `hud/observer_clock_bar.gd` (1,087L)
5. `hud/observer_spotlight_strip.gd` (1,103L)
6. `hud/observer_watchlist_popover.gd` (2,524L) *(only a small Watchlist section in `ObserverJournalOverlay.tsx:222`)*
7. `hud/observer_world_pulse_dock.gd` (1,466L)
8. `hud/onboarding_hint_banner.gd` (424L — missing map hint toast!)
9. `hud/season_pause_banner.gd` (1,381L)
10. `hud/toast_stack.gd` (747L — `achievement_earned.png`, `toast_notify` cue)
11. `hud/alert_row.gd` (689L — `alert_warn` cue)

**Shared chrome gaps in existing v2 files:**
- **`TopHudBar.tsx` (384L):** Uses 2 inline `<svg>` icons (`OutlinerIcon`, `MenuIcon`); omits `topbar_cartouche.png` & `topbar_divider.png` textures; clean vitals strip otherwise.
- **`WindowIconRail.tsx` (148L):** 18 launchers (clean real painted icons); **no rail launchers** for `world_legends`, `auction`, `refining`, `talismans`, `tribulation`, `succession` (must be reached via secondary navigation or hotkeys).
- **`OutlinerPanel.tsx` (275L vs 975L):** 0 `<img>`, 0 category icons/badges, plain text pins.
- **`TooltipLayer.tsx` (324L vs 1,547L):** 0 `<img>`, skips `frames/card_tooltip.png` and `ornaments/tooltip_pin_brass.png`.
- **`SettingsModal.tsx` (417L vs 255L):** Good functional coverage for audio buses/locale/locks/accessibility (only missing UI click cues).
- **`MusicPlayerWidget.tsx` (276L vs 827L):** Functional pill, **but** `director` never receives context changes (`evaluateContext`) and boots paused.

### 2.5 Complete `<PlaceholderArt>` Audit (All 15 JSX Sites)

Every single magenta-striped `<PlaceholderArt>` rendered in v2 has **real painted v1 art already sitting on disk in `assets/`**:

| v2 Location | Label | Real v1 Assets Already on Disk |
|---|---|---|
| [FocusComparison.tsx:115](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/components/FocusComparison.tsx#L115) | `"ITEM"` | `assets/icons/items/` (885), `trade_goods/` (62), `wards/` (17) |
| [IllustratedFrame.tsx:84](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/components/IllustratedFrame.tsx#L84) | `emblemLabel` | `assets/art/ui_banners/` (24), `assets/ui/ornaments/` (21) |
| [ItemCardView.tsx:87](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/components/ItemCardView.tsx#L87) | `"ICON"` | `assets/icons/items/` (885), `trade_goods/` (62), `wards/` (17) |
| [PlaceLandPlate.tsx:86](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/components/PlaceLandPlate.tsx#L86) | `"LAND"` | `assets/art/places/` (1,494), `assets/art/tiles/` (113), `assets/map/places/` (481) |
| [CompanionMaterialPicker.tsx:301](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/overlays/CompanionMaterialPicker.tsx#L301) | `"NPC"` | `assets/portraits/cast/` (2,542), `portraits/type/` (168) |
| [EventDialogueModal.tsx:113](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/overlays/EventDialogueModal.tsx#L113) | `"EVENT"` | `assets/art/ui_banners/event_*.png` (incl. `event_road.png`), `assets/art/places/` (1,494) |
| [TitleNewGameModal.tsx:159](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/overlays/TitleNewGameModal.tsx#L159) | `"EMBLEM"` | `assets/art/ui_banners/thien_dao_header.png`, `assets/icons/ui/seal_thien_dao.png`, `assets/ui/ornaments/watermark_bagua.png` |
| [abode/route.tsx:143](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/abode/route.tsx#L143) | `"ABODE"` | `assets/art/places/` (1,494), `assets/icons/ui/bubble_abode.png`, `assets/icons/buildings/` (21) |
| [abode/route.tsx:362](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/abode/route.tsx#L362) | `"HERB"` | `assets/icons/items/herb_*.png` (28 files!) |
| [auction/route.tsx:148](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/auction/route.tsx#L148) | `"HALL"` | `assets/icons/ui/medallion_auction_bell.png`, `assets/art/places/` (1,494) |
| [beasts/route.tsx:171](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/beasts/route.tsx#L171) | `"BEAST"` | `assets/portraits/beasts/` (16), `assets/icons/insects/` (8) |
| [refining/route.tsx:133](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/refining/route.tsx#L133) | `"KILN"` | `assets/icons/buildings/` (21), `assets/icons/items/artifact_*.png` (32), `assets/vfx/flipbooks/heal_golden_furnace.webp` |
| [talismans/route.tsx:124](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/talismans/route.tsx#L124) | `"SEAL"` | `assets/vfx/flipbooks/imp_cinnabar_seal.webp`, `assets/vfx/flipbooks/imp_talisman_detonate.webp` |
| [talismans/route.tsx:254](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/talismans/route.tsx#L254) | `"PB"` / `"TL"` | `assets/icons/items/talisman_*.png` (13 files!) |
| [tribulation/route.tsx:194](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/tribulation/route.tsx#L194) | `"BOSS"` | `assets/art/ui_banners/tribulation_storm.png`, `assets/vfx/tribulation/` (3), `assets/portraits/tribulation/` (30) |

---

## 3. Shader & VFX Audit (All 20 `.gdshader` Files + Non-Combat VFX)

| # | v1 `.gdshader` | Size / Lines / Uniforms | v2 Target | Runtime Status |
|---:|---|---:|---|---|
| 1 | `dao_do/dao_do_sky.gdshader` | 10,902 B / 236 L / 6 | `render/dao_do/sky_shader.ts` (241 L) | **PORTED & ACTIVE** |
| 2 | `map/canvas_map_terrain.gdshader` | 20,380 B / 312 L / **58** | `render/map/map_shaders.ts` `TERRAIN_FRAG` (**19 uniforms**) | **SIMPLIFIED** — drops rivers, biome blend, relief, cloud shadows, temperature snow-hatch, qi essence flow, macro noise |
| 3 | `map/map_essence_weave.gdshader` | 10,587 B / 194 L / 8 | **NONE** | **UNPORTED (0 hits)** |
| 4 | `fight/shaders/duel_scroll_backdrop.gdshader` | 4,972 B / 111 L / 10 | `shaders/backdrop_and_ui.ts` | **PORTED & ACTIVE** |
| 5 | `fight/shaders/vfx_aura_column.gdshader` | 19,959 B / 366 L / 10 | `shaders/fields.ts` | **PORTED & ACTIVE** |
| 6 | `fight/shaders/vfx_blade_arc.gdshader` | 6,371 B / 133 L / 10 | `shaders/strokes_and_proj.ts` | **PORTED & ACTIVE** |
| 7 | `fight/shaders/vfx_dao_array.gdshader` | 31,131 B / 454 L / 15 | `shaders/index.ts` | **PORTED & ACTIVE** |
| 8 | `fight/shaders/vfx_domain_wash.gdshader` | 5,579 B / 115 L / 8 | `shaders/backdrop_and_ui.ts` | **PORTED & ACTIVE** (single layer, `tier >= 2`) |
| 9 | `fight/shaders/vfx_earth_fissure.gdshader` | 7,415 B / 154 L / 8 | `shaders/fields.ts` | **PORTED & ACTIVE** |
| 10 | `fight/shaders/vfx_energy_bolt.gdshader` | 11,263 B / 225 L / 9 | `shaders/strokes_and_proj.ts` | **PORTED & ACTIVE** (pool size 4) |
| 11 | `fight/shaders/vfx_flipbook.gdshader` | 3,103 B / 68 L / 7 | `shaders/fields.ts` | **DEAD AT RUNTIME** (`fight_scene.ts:452`: `fbNormMesh.visible = false`) |
| 12 | `fight/shaders/vfx_flipbook_add.gdshader` | 2,531 B / 61 L / 7 | `shaders/fields.ts` | **PORTED & ACTIVE** (1 slot; never loads `trib_*.webp`) |
| 13 | `fight/shaders/vfx_impact_bloom.gdshader` | 9,140 B / 188 L / 7 | `shaders/fields.ts` | **PORTED & ACTIVE** |
| 14 | `fight/shaders/vfx_ink_ribbon.gdshader` | 4,720 B / 95 L / 9 | `shaders/strokes_and_proj.ts` | **PORTED & ACTIVE** |
| 15 | `fight/shaders/vfx_ink_ring.gdshader` | 4,797 B / 116 L / 8 | `shaders/strokes_and_proj.ts` | **PORTED & ACTIVE** |
| 16 | `fight/shaders/vfx_portrait_juice.gdshader` | 3,149 B / 66 L / 6 | `shaders/backdrop_and_ui.ts` | **PORTED & ACTIVE** |
| 17 | `fight/shaders/vfx_projectile_sprite.gdshader` | 2,307 B / 47 L / 8 | `shaders/strokes_and_proj.ts` | **PARTIAL** (`leadBolt = bolts[0]` only) |
| 18 | `fight/shaders/vfx_prop_burn.gdshader` | 4,764 B / 101 L / 9 | `shaders/strokes_and_proj.ts` | **PARTIAL** (1 slot; `particleMat` never enables `uHasTexture`) |
| 19 | `fight/shaders/vfx_qi_beam.gdshader` | 14,215 B / 298 L / 9 | `shaders/index.ts` | **PORTED & ACTIVE** |
| 20 | `fight/shaders/vfx_ward_mandala.gdshader` | 9,780 B / 226 L / 19 | `shaders/backdrop_and_ui.ts` | **PARTIAL** (hardcoded 3 ward styles; ignores `wards[].texture_path`) |
| — | `windows/non_combat_vfx_fx.gd` | 44,203 B / 1,116 L / 7 flipbooks | `render/fx/non_combat_fx.ts` (271 L / **0 assets**) | **STUBBED PROCEDURAL** — drops all 7 flipbooks (`heal_lotus_bloom`, `heal_jade_rain`, `heal_golden_furnace`, `imp_talisman_detonate`, `imp_cinnabar_seal`, `imp_ko_heaven_shatter`, `imp_thunder_cloud`) across 11 screens |

---

## 4. Prioritized Remediation Plan (Concrete Waves, Ranked by Player Impact)

### Wave A — **P0 Quickest High-Impact Wins (Zero New Art, Pure Wiring)**
1. **Wire existing Audio engine (`596` files unlocked immediately):**
   - Pass `audioEngine` + real `fetch`/`decodeAudioData` loader into `CombatSfxMixer` at `FightScreen.tsx:210`; trigger hit/crit/ward/evade/KO/tribulation cues + real art `tier`.
   - Instantiate `AmbienceDirector` inside `use_shell_media.ts` and bind scene/season ambience pools (5 pools, 13 files).
   - Wire `MusicDirector.evaluateContext(...)` to live screen/fight/tribulation/sect/menu/war state instead of leaving `setPaused(true)` permanently.
   - Add `playUiCue(...)` helper wired to `ShellWindowHosts`, tab switches, save confirmation, alert/toast, and button refusals (9 cues, 10 files).
2. **Eliminate all 15 `<PlaceholderArt>` frames using existing `assets/`:**
   - Wire `PlaceLandPlate.tsx` (`assets/art/places/`, 1,494 files), `ItemCardView.tsx` + `FocusComparison.tsx` (`assets/icons/items/`, 885 files), `CompanionMaterialPicker.tsx` (`portraits/cast/`), `EventDialogueModal.tsx` (`art/ui_banners/event_*.png`), `TitleNewGameModal.tsx` (`thien_dao_header.png` + `seal_thien_dao.png` + `watermark_bagua.png`), `abode/` (`herb_*.png` + `bubble_abode.png`), `auction/` (`medallion_auction_bell.png`), `beasts/` (`portraits/beasts/` 16 + `icons/insects/` 8), `refining/` (`artifact_*.png` + `heal_golden_furnace.webp`), `talismans/` (`talisman_*.png` + `imp_cinnabar_seal.webp`), `tribulation/` (`tribulation_storm.png` + `portraits/tribulation/` 30).
3. **Fix dead Fight VFX wiring (already computed in `evalFightFrame`!):**
   - Bind `p.propUrl` & flip `uHasTexture = 1` on `particleMat` (`fight_scene.ts:460-473`).
   - Enable `fbNormMesh` (`vfx_flipbook`) when `additive === false` (`fight_scene.ts:451-452`).
   - Render `f.statuses` (`aura_*.webp`, 8 files) & `f.companion` (`comp_*.webp`, 8 files) on fighters.
   - Read `vfx_recipes.json` `wards[id].texture_path`, `tribulation_bosses` (`vortex_tex`, `seal_tex`, `pillar_tex`, `flipbook`, `secondary_projectile`), and `bolts[1..3]` sprite meshes.
4. **Fix `MapBottomBar.tsx` duplicate lens IDs** (`row1`/`row2` both bound to the same 4 IDs) and remove stale `chờ đồng bộ shader bản đồ` tooltip.

### Wave B — **P1 Campaign Map Living Layer & Shader Parity**
1. Port `map/map_essence_weave.gdshader` and `map/alive_layer.gd` (all **15** `assets/vfx/map/*.webp` ambient ribbons/filaments/sparkles/sprites).
2. Expand `TERRAIN_FRAG` to consume `continent_11_grid.bin` + `continent_11_qi.bin` + `assets/map/terrain/` (8 files) for rivers, relief, cloud shadows, snow hatching, and qi veins.
3. Add zoom-progressive `assets/map/paper_hi/` (127 tiles), `assets/map/places/` (481 painted sprites), and remaining 65 `assets/map/symbols/` PNGs (mines + all 8 Great Project symbols).

### Wave C — **P1 Flagship Depth & Fight Choreography**
1. **Fight multi-beat + Xianxia rigs + P4b:** Drive `evalFightFrame` from `recipe.beats` (multi-layer concurrent VFX), load all **14** `assets/vfx/xianxia/*.webp` support rigs, and drop P4b painted living fighters behind the existing 4-method `FighterVisual` interface.
2. **Character / Market / Wiki / Dao Do parity:** Restore `Interact` tab in `character/`, add `LineageTreeCanvas` port, restore `shadow_desk` tab in `market/`, add remaining 5 icon dirs (`arts/`, `dao_do/`, `insects/`, `techniques/`, `trade_goods/`) to `wiki_helpers.ts`, build `WayGlimpseModal` + interactive `SideTreePanel` + `watermark_bagua.png` in `dao_do/`.

### Wave D — **P1 Secondary Windows, Overlays & Rosewood Kit Parity**
1. Replace generic CRUD panels across the 16 secondary windows + `succession` + `tribulation` with v1 warm-parchment layouts, tabs (`refining` 4 tabs, `talismans` 3 tabs + draw canvas, `economy` 5 tabs, `beasts` 2 tabs, `provinces` section tabs), real painted icons (`items/`, `buildings/`, `trade_goods/`, `ties/`, `medallions/`, `great_projects/` 55 illustrations), and `non_combat_fx.ts` wired to all 7 flipbooks.
2. Upgrade `WorldLegends` & `Economy` with a real `HistoricalChartCanvas` port (replacing the 4 minimal inline SVGs).
3. Wire the remaining **9 `assets/ui/kit.json` nine-slice/ornament pieces** (`frame_board`, `frame_window`, `bar_trough`, `card_tooltip`, `header_ribbon_wood`, `corner_flourish_brass`, `crest_socket_realm`, `rarity_ribbon_mask`, `tooltip_pin_brass`) into `rosewood.css`, `TooltipLayer`, and `TopHudBar`.

### Wave E — **P2 HUD Chrome, Observer Suite & Notifications**
1. Port `onboarding_hint_banner.gd`, `season_pause_banner.gd`, `toast_stack.gd` (`achievement_earned.png`), and `alert_row.gd`.
2. Port the full observer suite (`observer_clock_bar`, `observer_spotlight_strip`, `observer_watchlist_popover`, `observer_world_pulse_dock`) and expand `GodModeDrawer.tsx` (currently 5% of v1) & `PlacesPanelOverlay.tsx` (currently 8% of v1) & `GameMenuOverlay.tsx` (16% of v1).
3. Add `icons/symbols/elem_*_cb.png` colourblind element icons across all windows and quick-access launchers for the 6 windows missing from `WindowIconRail.tsx`.
