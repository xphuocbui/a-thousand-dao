# Regression Hunter H07 — Campaign Map Visual, Coordinate, Zoom-Gating, Sect Colors, Borders, Ocean, Player Token & Map HUD Forensic Audit

**Mode:** Read-Only Forensic Audit (no source edits, no commits, `../my-game-oracle` untouched)  
**Evidence Inspected:**
- `C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/v1/01_map.png` (1280×720, seed=7)
- `C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v2/wave5/l6_map_1080p_en.png` (1920×1080, Y202 live en)
- `C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/map_v1_vs_v2.png` (side-by-side 1280×720)

**Pixel & Geometry Measurements Summary:**
| Metric | v1 (`01_map.png`, 1280×720) | v2 (`l6_map_1080p_en.png`, 1920×1080) | Delta / Impact |
|---|---:|---:|---|
| Isotropic grid fit (`continent_11_province_ids.bin`, 540×360) | `1.60 px/tile` (`864×576 px`, origin `144,85`, IoU `0.774`) | `3.10 px/tile` (`1674×1116 px`, origin `138,1`, IoU `0.896`) | v2 is **+20.3%** larger at 1080p vs v1 safe-fit (`2.59`), **+30.5%** larger at 720p (`2.08` vs `1.59`) |
| Anisotropic stretch (`sx / sy` best IoU) | `1.00` (isotropic) | `1.00` (isotropic) | **No pixel aspect distortion** — framing/margin bug, not non-square camera |
| Ocean NW mean RGB | `[144.4, 174.8, 188.6]` | `[143.5, 175.1, 190.7]` | Base hue matches; texture contrast fails |
| Ocean NW luma `std` / `p5–p95` range | `6.21` / `151.4–173.3` (**`21.9`**) | `2.69` / `162.6–171.3` (**`8.7`**) | v2 has **2.52× flatter tonal range** |
| Ocean high-freq grain (`mean |dx|`, `|dy|`) | `4.00`, `4.04` | `0.96`, `1.01` | v2 has **4.1× weaker paper-grain stipple** |
| Land ROI dark ink (`luma < 45` / `< 65`) | `1.76%` / `2.81%` | `3.78%` / `4.76%` | v2 has **2.15× more harsh black pixels** (enclaves + spiderweb seams) |

---

## Executive Summary of P0 / P1 Root Causes

| ID | Severity | Area | Root Cause | Primary File:Line |
|---|---|---|---|---|
| **H07-01** | **P0** | Sect Colors | `host_views.rs` assigns `color_slot 1..7` in `world_continent.json` `great_sects` order (`thien_xu, tung_dao, lac_ha, thinh_vu, bang_tam, thuy_vi, phuong_minh`), while `SECT_REALM_PALETTE` is ordered `[phuong_minh, bang_tam, thien_xu, thinh_vu, tung_dao, lac_ha, thuy_vi]`. **6 of 7 Great Sects get the wrong sect's color** (only `thinh_vu` slot 4 matches by coincidence). RGBs also diverge from v1 `ui_hud.json` `sect_colours`, and wash alpha is `0.56` vs v1 `0.35`. | `v2/crates/sim-session/src/host_views.rs:90-141`, `v2/apps/web/src/render/map/map_palettes.ts:192-202,249` |
| **H07-02** | **P0** | Enclaves & Inner Border Spiderweb | (a) `host_views.rs` colors and borders by per-province `seat_place.holder`/`territory`/`sect_id` instead of v1's **region** holder (`_regn -> region.holder_key`). (b) `map_geometry.ts` classifies ANY `ownA !== ownB` (including minor enclaves & held↔unheld) as `kind = 2.0` (bold border). (c) `BORDER_VERT`/`BORDER_FRAG` draws `kind = 2.0` at **~5.75 px solid black** (`0.90 * 2.25 + 0.85` half-width) instead of v1's refined double hairline (`1.4 px`, gap `3.0 px`). (d) `TERRAIN_FRAG` bakes a **pixel-stepped 22% dark brown seam** on ALL 705 province borders at every zoom. (e) `map_scene.ts` fades in province dash-dot lines at `pxPerTile > 2.2` (already `0.29` alpha at 1080p fit vs v1's `0.00` at fit). (f) `TERRAIN_FRAG` adds harsh blocky `isCoast` (`0.58` mix) ink on top of painted coast. | `v2/crates/sim-session/src/host_views.rs:172-177`, `v2/apps/web/src/render/map/map_geometry.ts:116-123,205-213`, `v2/apps/web/src/render/map/map_shaders.ts:223-229,273-310`, `v2/apps/web/src/render/map/map_scene.ts:465-466` |
| **H07-03** | **P0** | Places Scattered / Zoom-Gating Broken | (a) `map_symbols.ts` has continent-visible `minZoom` thresholds far below `fitZoomPx()` (`2.08` at 720p, `3.12` at 1080p): `bespoke` (56 non-great_seat IDs) at `1.5`, `minor_seat`/`city`/`market` at `0.5`, `GP` (11) at `2.2`, `sect_hall` at `2.3`, `spirit_vein` (156 live!) at `2.8`, `town` (51) at `3.1`. At 1080p fit this feeds **310+ raw candidates** (vs v1's **7 `great_seat`s + player/dest + active far GP emblems**!). (b) `map_labels.ts` shows `region` names at `pxPerTile >= 2.9` (exposing 13+ cluttered region labels at 1080p fit vs v1's `region_names_from_px: 5.0`). (c) 30 of the 63 `PLACE_SYMBOL_IDS` in `map_symbols.ts` are absent from `assets/map/places/manifest.json`, while `GREAT_PROJECT_MONUMENTS` hardcodes static place tiles (including `spirit_vein` id `1395` & `peak` id `181`) regardless of live `GameState`. (d) `TERRAIN_FRAG`/`map_symbols.ts` Y-axis math is consistent (`tileY=0` at top), so scattering is caused by **over-eager LOD/minZoom thresholds + hardcoded monument/vein/mine arrays + `tooClose` jitter**, NOT a Y-flip. | `v2/apps/web/src/render/map/map_symbols.ts:60-88,154-192,272-355`, `v2/apps/web/src/render/map/map_labels.ts:169-170`, `v2/apps/web/src/render/map/map_progressive_cache.ts:19-20` |
| **H07-04** | **P0** | Continent Framing / Oversized Fit | **No pixel aspect distortion** (`sx/sy = 1.00` proven mathematically on both images). However, `map_camera.ts` fits to `1.04×` full viewport with **zero HUD safe margins** (`2.08` at 720p, `3.12` at 1080p) and shifts `centerTileX = 0.49` (left, pushing land under right rail) and `centerTileY = 0.475` (up, clipping north edge under TopHudBar & pushing bottom into MapBottomBar/HintBanner). This 20–30% oversizing also triggers all H07-03 zoom-gating failures! | `v2/apps/web/src/render/map/map_camera.ts:52-77`, `v2/apps/web/src/render/map/map_scene.ts:449-467` |
| **H07-05** | **P0** | Player Token (Green Circle) | `map_markers.ts` renders the player as a flat pulsing teal-green shader disc (`[0.13, 0.69, 0.48]`, `scale=1.2`) and abode as a flat amber disc (`[0.88, 0.63, 0.25]`). v1 `MapBubble` renders a **38×38 px carved Rosewood-and-Brass circular medallion** with the **circular-cropped player portrait**, crimson (`#84191B`) + gilded brass (`#E2C275`) double bezel, directional pointer triangle, and an adjacent **32×32 px `bubble_<kind>.png` medallion** (abode / sect). | `v2/apps/web/src/render/map/map_markers.ts:91,207-222`, `v2/apps/web/src/render/map/map_shaders.ts:340-367` |
| **H07-06** | **P1** | Flat Pale Ocean Wash | v2 `TERRAIN_FRAG:computePaperSea()` uses smooth `valueNoise` (3-octave fbm) with weak stipple (`0.22`) and `uPxPerTile`-independent scale, plus washes out `paintedCol` sea texture in a tiny edge fade (`0.045`). Result: **4.1× lower grain energy** and **2.52× flatter tonal range** than v1. Also misses v1's painted far-map textured sea (`map_far_paper.jpg` has luma `std = 10.70`, blended out only past `near_from_px: 6.6`) and misses soft wide coastal wash bloom. | `v2/apps/web/src/render/map/map_shaders.ts:96-123,238-243`, `v2/apps/web/src/render/map/map_assets.ts:14` |
| **H07-07** | **P1** | Map HUD Parity (Bottom Bar, Icon Rail, Alert Row, Portrait Dock) | (a) `MapBottomBar.tsx` replaced v1's mortal pinned lenses (`Terrain \| Dev \| Goods \| War \| Lenses`) & observer strategic lenses (`Sect Realms \| Live Dramas \| Titans & Relics \| Terrain`) with 8 invented labels (`Sects \| Terrain \| Qi Density \| Wealth` / `Monuments \| Danger \| Trade \| Influence \| Lenses`). (b) `WindowIconRail.tsx` packs **24 cramped `36×36 px` square tiles** (12 rows, overlapping `13px` hotkey pills) vs v1's **15–16 large medallions** (`52×38 px` compact in `map_screen.gd:10935-10937`). (c) `AlertRow.tsx` shows only 1 lone red square in `l6_map_1080p_en.png` because `HudOverlaysMount.tsx` only sources alerts from `pendingModal`, `low-lifespan`, and `runtime-error` (missing gameplay/advisor alerts like perk/breakthrough/harvest/sect/quest/auction). (d) `PlayerPortraitDock` truncates name to `CensusMor...` (`width: 96px`). | `v2/apps/web/src/ui/hud/MapBottomBar.tsx:90-141`, `v2/apps/web/src/ui/shell/WindowIconRail.tsx:25-51,93-105`, `v2/apps/web/src/theme/rosewood.css:529-626`, `v2/apps/web/src/ui/overlays/HudOverlaysMount.tsx:180-250` |
| **H07-08** | **P1** | Wrong Painted Map Layer & Place Art Patch | `map_assets.ts:14` loads `map_near_relief.jpg` (`NEAR_MAP_URL`) instead of v1's `map_paper_overview.jpg` (`ui_hud.json` `near_layer`), and `map_progressive_cache.ts:19-20` enables square painted `places/` patch overlays at `pxPerTile >= 6.0` even though v1 disabled them (`place_art_on_map: false`). | `v2/apps/web/src/render/map/map_assets.ts:14`, `v2/apps/web/src/render/map/map_progressive_cache.ts:19-20` |

---

## Detailed Forensic Breakdown (with exact `file:line` & math proof)

### 1. Why Are Places All Over the Place? (Coordinates, Y-Flip, Hardcoded Arrays & Zoom-Gating)

#### 1a. Coordinate System / Y-Flip Verification (RULED OUT as bug)
- `v2/apps/web/src/render/map/map_shaders.ts:9-13` (`TERRAIN_VERT`): `vTileUv = vec2(uv.x, 1.0 - uv.y)`. World top (`+hh`, `uv.y=1`) maps to `vTileUv.y=0` (grid row 0). `TERRAIN_FRAG:129` sets `sampleUv = vec2(clampTileUv.x, 1.0 - clampTileUv.y)` (`sampleUv.y=1` = top of Three.js `flipY=true` JPEGs). `idTex`/`coastTex`/`terrainExtra` use `flipY=false` (`map_scene.ts:446`).
- `v2/apps/web/src/render/map/map_camera.ts:28-33` (`tileToWorld`): `wx = (tileX - 270) * 0.05`, `wy = (180 - tileY) * 0.05`. `tileY=0` maps to world top (`+hh`).
- All 7 `great_seat` coordinates match between `assets/map/places/manifest.json` (`1..7`), `assets/data/world_continent.json` (`places[1..7]`), and `assets/map/continent_11_provinces.json` (`centre`):
  - `id=1` (`prov_thuy_vi`): manifest `[147,95]`, wc `[147,95]` (*Thúy Vi Nhai Đường*, `sect_hall`), prov `[149,95]`
  - `id=2` (`prov_tung_dao`): manifest `[236,124]`, wc `[236,124]` (*Tùng Đào Cung*, `great_seat`), prov `[236,125]`
  - `id=3` (`prov_bang_tam`): manifest `[455,139]`, wc `[455,139]` (*Cựu Các*, `sect_hall`), prov `[456,143]`
  - `id=4` (`prov_lac_ha`): manifest `[198,205]`, wc `[198,205]` (*Cựu Hà Viện*, `sect_hall`), prov `[198,204]`
  - `id=5` (`prov_thien_xu`): manifest `[281,182]`, wc `[281,182]` (*Thiên Xu Tông*, `great_seat`), prov `[281,181]`
  - `id=6` (`prov_phuong_minh`): manifest `[369,250]`, wc `[369,250]` (*Ngô Đồng Đình*, `sect_hall`), prov `[369,249]`
  - `id=7` (`prov_thinh_vu`): manifest `[253,249]`, wc `[253,249]` (*Vũ Lâu*, `sect_hall`), prov `[253,252]`
  *(Note: `world_continent.json` also has separate `kind=="great_seat"` entries `214` `[400,24]`, `449` `[487,243]`, `558` `[232,184]`, `874` `[337,262]`, `1110` `[148,87]` alongside `2` and `5` — live `places` in `v2` sends those `kind=="great_seat"` entries, while `map_symbols.ts:274` places the 7 Great Sect sprites from `staticData.provinces` `kind=="great_seat"` — mostly matching except `id=214` Băng Tâm north archipelago vs `455,139` mainland! That explains the extra white pagoda on the far-north island in `01_map.png` too — in v1 `01_map.png`, the north island palace at `[382,49]` is a far GP emblem, while v2 shows sprites for BOTH `staticData.provinces` AND `GREAT_PROJECT_MONUMENTS` AND `livePlaces`!)*

#### 1b. Exact Zoom-Gating & Clutter Root Causes (**THE REAL BUG**)
Compare **v1** (`my-game-oracle/src/ui/map/map_view.gd:4603-4657` + `assets/data/ui_hud.json` `greybox.map_zoom`):
- Always visible at continent fit:
  - `great_seat` (the **7** Great Sect capitals)
  - `player_place` and `destination_id`
  - Active far Great Project emblems (`is_far_emblem_active(gp)`)
- Hidden at continent fit (`sc = 1.594` at 720p, `2.594` at 1080p):
  - `minor_seat`, `sect_hall`, `city`: revealed at `fit * mid_places_from_fit` (`fit * 1.35` = `2.15` at 720p, `3.50` at 1080p)
  - `town`, `market`: `min(near_from_px=6.6, fit * 1.65)` (`2.63` at 720p, `4.28` at 1080p)
  - `landmarks`: `max(6.6, 8.0) = 8.0 px/tile`
  - `villages`, `mines`: `max(6.6, 10.5) = 10.5 px/tile`
  - `region` names: `region_names_from_px = 5.0 px/tile`
  - `province` names: `province_names_px = [8.0, 11.0, 24.0]`

Compare **v2** (`v2/apps/web/src/render/map/map_symbols.ts:60-88,154-192,272-355` + `map_labels.ts:169-170`):
- `map_symbols.ts:154-160`: **ALL 63 `PLACE_SYMBOL_IDS` (13 `sect_hall`, 43 `minor_seat`, 7 `great_seat`) override `slotForKind` with `minZoom: 1.5`** — visible at BOTH 720p fit (`2.08`) AND 1080p fit (`3.12`)! Note: 30 of those 63 IDs (`260, 263, 284, 302, 330, 337, 359, 361, 364, 367, 372, 376, 406, 423, 427, ...`) do NOT exist in `assets/map/places/manifest.json` (only in `symbols/places/`).
- `map_symbols.ts:162-174`: `great_seat` (`0.5`), `minor_seat` (`0.5`), `city` (`0.5`), `market` (`0.5`), `sect_hall` (`2.3`), `town` (`3.1`), `spirit_vein` (`2.8`), `mine` (`3.6`), `hasMarket` (`2.2`).
- `map_symbols.ts:289-327`: Hardcodes **11 `GREAT_PROJECT_MONUMENTS` (`minZoom: 2.2`)** + **7 `SPIRIT_VEIN_TILES` (`minZoom: 2.8`)** + **10 `MINE_TILES` (`minZoom: 3.4`)** unconditionally even when no GP exists at that site (e.g. `[382,49]` is `spirit_vein` `1395`, `[370,140]` is `peak` `181`, `[379,234]` is `village` `145`!).
- **Exact candidate count fed into `tooClose` filter at continent fit:**
  - At **720p fit (`2.08 px/tile`)**: **103 live candidates** (`56` bespoke + `7` great_seat + `30` city + `10` market) + **11 hardcoded GPs** (fade start `2.2-0.45=1.75`) = **114 raw symbols**!
  - At **1080p fit (`3.12 px/tile`)**: **310 live candidates** (`56` bespoke + `7` great_seat + `30` city + `10` market + `51` town + `156` spirit_vein!) + **11 GPs + 7 hard veins + 10 hard mines** = **338 raw symbols**! Only `tooClose` (`spacing 7..22 px` -> ~50–80 survivors) stops all 338 from piling on top of each other, producing the exact "places scattered all over the place" look!
- `map_labels.ts:169-170`: Shows `region` names at `cam.pxPerTile >= 2.9` and `seat` names at `>= 4.2`. At 1080p fit (`3.12 >= 2.9`), **13+ small region names** (`Thanh Loan Lĩnh`, `Tuyết Hỏa Giác`, `Thâm Tùng Hải`, `Lãnh Nguyệt Lâm`, `Ngọc Hồ Sơn`, `Hàn Sương Châu`, `Dao Quang Lĩnh`, `Thiên Tuyền Nguyên`, `Ngọc Hành Sơn`, `Tiêu Vũ Lâm`, `Kinh Trập Sơn`, `Đan Huyệt Châu`, `Cô Vụ Đảo`) clutter the map — v1 shows **0** region names below `5.0 px/tile`!
- Minor sprite anchor mismatch: `map_symbols.ts:390` uses `(uv.y - 0.14)` (`+0.36 * side` up), vs v1 `map_view.gd:1572,1608` `(at - Vector2(side*0.5, side*0.90))` (`+0.40 * side` up). Minor, easy to align.

---

### 2. Why Is the Continent Framed Wrong ("Horizontally Stretched")?

**Key Proof:** There is **no non-square pixel stretching** in WebGL. `WebGLHost` (`v2/apps/web/src/render/webgl_host.ts:183-189`) sets `renderer.setSize(width, height, false)` and `camera.aspect = width / height`; `.ttd-webgl-canvas` (`v2/apps/web/src/theme/rosewood.css:322-326`) is `width: 100%; height: 100%`; `tileToWorld` uses isotropic `MAP_WORLD_SCALE = 0.05` on both X and Y (`map_camera.ts:8,28-33`); and our anisotropic template-fit test confirms optimal `sx / sy = 1.00` on BOTH `01_map.png` and `l6_map_1080p_en.png`.

**Why it looks wider / squashed / badly framed:**
1. **`map_camera.ts:52-57`** ignores all HUD chrome and multiplies viewport by **`1.04`**:
   ```ts
   const zx = (this.viewportWidth * 1.04) / MAP_GRID_WIDTH;
   const zy = (this.viewportHeight * 1.04) / MAP_GRID_HEIGHT;
   return Math.max(MIN_ZOOM_PX, Math.min(zx, zy));
   ```
   Compare **v1** `map_view.gd:905-909` + `map_screen.gd:11102-11116`:
   ```gdscript
   _map.set_safe_margins(16.0, BAR_TOP + _bar_h + overhang + 6.0, right_rail_w + extra_right + 24.0, 72.0)
   return minf(sr.size.x / float(_grid_size.x), sr.size.y / float(_grid_size.y))
   ```
   - **1280×720**: v1 `_fit_px() = min(1133/540, 574/360) = 1.594 px/tile` (`861×574`, 67.3%×79.7%) vs v2 **`2.080 px/tile`** (**+30.5%**, `1123×749`, **overflowing top/bottom to 104%**).
   - **1920×1080**: v1 `_fit_px() = min(1660/540, 934/360) = 2.594 px/tile` (`1401×934`, 73.0%×86.5%) vs v2 **`3.120 px/tile`** (**+20.3%**, `1685×1123`, **104% height**).
2. **`map_camera.ts:73-75`** sets `centerTileX = MAP_GRID_WIDTH * 0.49` (`264.6`, **shifting the map RIGHT** toward the icon rail instead of offsetting LEFT into the safe rect center!) and `centerTileY = MAP_GRID_HEIGHT * 0.475` (`171.0`, shifting landmass **9 tiles UP** behind `TopHudBar`/`AlertRow`).
3. **Note on `map_v1_vs_v2.png` perception:** Because v2 fills `104%` height and stretches far-west islands to `83%` of viewport width with no breathing ocean margins, while clipping north/south coasts into HUD bars, the silhouette reads visually flatter and wider — AND crosses all the broken `pxPerTile` thresholds in Section 1b.

---

### 3. Why Are ALL 7 Great Sect Colors Wrong & Why Are Ugly Black-Bordered Enclaves / Spiderweb Inner Lines Everywhere?

#### 3a. Exact Sect Color Slot Permutation Proof
`registry_ingest.rs:55-61` reads `great_sects` from `world_continent.json` in exact array order:
`["thien_xu", "tung_dao", "lac_ha", "thinh_vu", "bang_tam", "thuy_vi", "phuong_minh"]`.

`host_views.rs:90-141` (`build_sect_color_slots`) assigns `color_slot = 1..7` in that exact order.  
`map_palettes.ts:192-202` (`SECT_REALM_PALETTE`, indexed `slot - 1`) stores colors in a **COMPLETELY DIFFERENT order**:

| `color_slot` | Actual Sect (from `host_views.rs`) | v2 `SECT_REALM_PALETTE[slot-1]` RGB (Comment Name) | Rendered Result in `l6_map_1080p_en.png` | v1 `ui_hud.json` `sect_colours` (Approved Hex) |
|---:|---|---|---|---|
| **1** | **`thien_xu`** (Thiên Xu) | `[0.775, 0.455, 0.405]` (*"Phượng Minh"*) | **WRONG:** Salmon / Terracotta Rose | `#B8923A` (Imperial Ochre-Gold) |
| **2** | **`tung_dao`** (Tùng Đào) | `[0.525, 0.625, 0.745]` (*"Băng Tâm"*) | **WRONG:** Pale Slate Blue | `#2F7F86` (Deep Pine Teal-Jade) |
| **3** | **`lac_ha`** (Lạc Hà) | `[0.805, 0.705, 0.345]` (*"Thiên Xu"*) | **WRONG:** Mustard Yellow-Gold | `#C8845A` (Sunset Terracotta-Amber) |
| **4** | **`thinh_vu`** (Thính Vũ) | `[0.640, 0.515, 0.675]` (*"Thính Vũ"*) | *Matches by coincidence* (Lavender) | `#6B4A8C` (Wisteria Plum) |
| **5** | **`bang_tam`** (Băng Tâm) | `[0.365, 0.615, 0.540]` (*"Tùng Đào"*) | **WRONG:** Seafoam Sage-Teal / Green | `#3F5FA8` (Frost Cobalt-Indigo) |
| **6** | **`thuy_vi`** (Thúy Vi) | `[0.835, 0.640, 0.400]` (*"Lạc Hà"*) | **WRONG:** Sandy Tan / Apricot | `#5FA041` (Moss Sage Green) |
| **7** | **`phuong_minh`** (Phượng Minh) | `[0.495, 0.675, 0.360]` (*"Thúy Vi"*) | **WRONG:** Olive Moss Green | `#A82E3A` (Cinnabar Crimson-Rose) |

**Secondary tint bug:** `map_palettes.ts:249` sets `alpha: 0.56` (normal) / `0.62` (CB), vs v1 `ui_hud.json` `political_alpha: 0.35` / `political_alpha_cb: 0.50` (`sect_realms_alpha: 0.42`). Plus `SECT_REALM_PALETTE` RGBs are pastelized approximations, NOT the approved `ui_hud.json` hex values.

#### 3b. Enclaves, Fat Black Outlines & Inner Province Spiderweb (5 Compounding Bugs)
1. **Per-province holder instead of region holder (`host_views.rs:172-177`):**  
   v1 (`map_view.gd:4211-4259`) colors and puts bold borders **strictly by region** (`_regn -> region.holder_key`). v2 prefers `seat_place.holder -> seat_place.territory -> seat_place.sect_id -> region.holder`, so every minor sect seat or unheld wilderness pocket inside a Great Sect's region becomes a discordant enclave (`color_slot >= 10` or `0`)!
2. **Bold border triggered on minor enclaves & null edges (`map_geometry.ts:116-123` and `205-213`):**  
   `if (ownA !== ownB && (ownA !== null || ownB !== null)) kind = 2.0;`  
   Every tiny enclave, hole, and island edge gets upgraded to `kind = 2.0`!
3. **Bold border thickness ~3× too fat (`map_shaders.ts:273-275,297-310`, `map_scene.ts:192`):**  
   `uHalfWidthPx = 0.90`, `widthBoost = 2.25` -> `halfW = 2.025 + 0.85 = 2.875 px` -> **5.75 px solid black stripe** (`#24170d` at `uHolderAlpha: 0.94`). v1 (`map_view.gd:2554-2570`, `ui_hud.json`) uses **one delicate `1.4 px` ink stroke** (`border_alpha: 0.8`) drawn as a refined **double line (`border_double_gap: 3.0 px`)** ONLY between differing region holders!
4. **Baked pixel-stepped dark seams inside `TERRAIN_FRAG` (`map_shaders.ts:223-229`):**  
   - `if (isCoast) land = mix(..., vec3(0.16, 0.11, 0.07), 0.58);` — blocky 1-tile stair-step dark coastline!
   - `else if (isSeam && uBordersOn > 0.5) land = mix(..., vec3(0.18, 0.12, 0.08), 0.22);` — **permanently paints a 22% dark brown raster grid around ALL 705 provinces at EVERY zoom**, completely independent of `BORDER_MESH`!
5. **Province dash-dot borders turned on way too early (`map_scene.ts:465-466`):**  
   - `uProvAlpha = clamp((pxPerTile - 2.2) / 3.2, 0, 0.72)` -> **`0.288` alpha at 1080p fit (`3.12`)**! v1 (`map_view.gd:3547-3550`, `ui_hud.json`): `smoothstep(fit * 1.15, fit * 1.7, sc)` -> **strictly `0.00` at continent fit!**
   - `uRegionAlpha = clamp(0.44 + (pxPerTile - 1.5) * 0.09, 0.42, 0.84)` -> `0.586` at 1080p fit.
   - Combined result: **2.15× more dark ink pixels (`<45 luma`)** inside the landmass (`3.78%` vs v1 `1.76%`).

---

### 4. Why Does v2's Ocean Look Flat Pale Blue Instead of v1's Rich Mottled Teal-Blue Song Parchment Wash?

Compare **v1** (`canvas_map_terrain.gdshader:249-292`, `ui_hud.json` `terrain_shader`, and `map_view.gd:1439,8763-8789`):
- At continent zoom (`w = 0`), v1 draws **`map_far_paper.jpg`** across the map (`luma_std = 10.70`, rich hand-painted mottled celadon/teal Song parchment wash & cloud-like coastal halos!).
- At near zoom (`w > 0`), `canvas_map_terrain.gdshader` samples:
  - Seamless **baked `biome_tex` slice 18** (two drifting rotated layers at `uv * 1.7` and `uv * 1.3`, `ripple_strength: 0.12`)
  - Seamless **3-channel decorrelated `noise_map`** (`nz2.x * 0.5 * paper_grain`, `paper_grain: 0.08`)
  - Shallow turquoise fringe `shallow_col: #cfe0dd`, `mid_col: #b4cdd2`, `deep_col: #93b2c0`, `shore_tint: 0.6`, `shore_width: 0.35`
  - Soft anti-aliased SDF coastline (`coast_map` float RF, `ink_strength: 0.85`, `ink_width: 0.045` tiles).

Compare **v2** (`v2/apps/web/src/render/map/map_shaders.ts:96-123,238-243`):
- `TERRAIN_FRAG:238-243` discards v1's `map_far_paper.jpg` ocean completely and replaces it with `computePaperSea()`, only modulating it by `seaTexLuma / 0.44` with a tiny `0.045` UV border fade!
- `computePaperSea()` uses smooth analytic `valueNoise` (`0.022`, `0.095`, `0.82` tile freqs) and `stipple * 0.22` with `hash21(floor(tilePos * 2.6))` — at `pxPerTile = 3.12`, each noise texel is blurry/low-contrast (`mean |dx| = 0.96` vs v1 **`4.00`**; `p5–p95` range `8.7` vs v1 **`21.9`**!).
- Also lacks v1's multi-layer feathered coastal shallow-water wash halo matching the painted parchment edge, and uses harsh blocky `isCoast` shading inside land instead of smooth SDF `ink_width: 0.045`.

---

### 5. Why Is the Player Token a Green Circle Instead of v1's Framed Circular Portrait + Sect Emblem?

- **v1** (`my-game-oracle/src/ui/map/map_bubble.gd:7-10,97-184`):
  - Renders actual **DOM/Control `MapBubble` medallion buttons** positioned over the map (never raw WebGL discs):
    - **Player bubble (`38×38 px`):** Drop shadow, brass anchor pointer triangle, ink rim (`#160D08`), brass bezel (`#C9A25A`), cinnabar ring (`#84191B`), gilded inner ring (`#E2C275`), and **circular-cropped player portrait texture** (`_circular_portrait(player_tex)` cropped `0.22` from top).
    - **Abode / Sect / Area bubbles (`32×32 px`):** Dark rosewood backing (`#2A1A12`) + painted medallion PNG (`assets/icons/ui/bubble_<kind>.png`, e.g., `bubble_sect.png`, `bubble_abode.png`, `bubble_market.png`) + cinnabar count pip + lock icon.
- **v2** (`v2/apps/web/src/render/map/map_markers.ts:91,207-222` + `map_shaders.ts:340-367`):
  - Renders a 2-instance `THREE.InstancedMesh` (`beacon`) using `MARKER_FRAG` (a soft flat ringed disc shader):
    - Player = flat teal-green circle (`[0.13, 0.69, 0.48]`, `scale=1.2`).
    - Abode = flat amber circle (`[0.88, 0.63, 0.25]`, `scale=1.0`).
  - Zero portrait image, zero crimson/brass bezel, zero sect/abode emblem medallion, zero clickability/tooltip parity!

---

### 6. Map HUD Parity (Bottom Bar, Window Icon Rail, Alert Row, Portrait Dock & Onboarding Hint)

| HUD Surface | v1 Exact Spec (Code + `01_map.png`) | v2 Current Implementation | Exact Divergence |
|---|---|---|---|
| **MapBottomBar** (`Z4`) | **Mortal (`map_lenses_popover.gd:169-174`, `map_screen.gd:1830-1928`):** Pinned lenses `Terrain \| Dev \| Goods \| War \| Lenses` (+ Observer strategic bar `Sect Realms \| Live Dramas \| Titans & Relics \| Terrain`). Controls row: `Region view \| − \| + \| [zoom_fit] \| Borders \| Travelers: Off \| Names`. *(Note: `01_map.png` shows an older 3-row header `Terrain \| Seats & Cities \| Trade Hub \| Wilds & Realms` above `Terrain \| Dev \| Goods \| War \| Lenses`.)* | `MapBottomBar.tsx:90-141`: Row 1 `Sects \| Terrain \| Qi Density \| Wealth`; Row 2 `Monuments \| Danger \| Trade \| Influence \| Lenses`; Row 3 `Region view \| − \| + \| [zoom_fit] \| Borders \| Travelers: Watched \| Names`. | All 8 lens labels/IDs changed vs v1 `MapLensesPopover`; default `Travelers` starts at `Watched` instead of `Off` (adds clutter). Also missing brass vertical divider between `Region view` and `− / +`. |
| **WindowIconRail** (`Z2`) | `ui_windows.json` (12) + `economy`, `world_legends`, `character_finder` + compact `outliner` toggle (`map_screen.gd:8987-9115,10931-10965`) = **16 max in compact 2-col rail** (`15` visible in `01_map.png`, **note: user prompt cited 17 @ 44px; actual v1 code at `<1500px` is `52×38 px` buttons, `26px` icons, `sep: 3px`; `220×34 px` wide labeled rail at `>=1500px`**). Clean dark circular medallions in brass bezels. | `WindowIconRail.tsx:25-51,93-105` + `rosewood.css:529-576`: **24 cramped `36×36 px` square tiles** (12 rows × 2 cols, `gap: 4px`, `476px` tall), `26px` icons inside tight `2px` padding, `13px` hotkey badges colliding with icon corners. | +8–9 extra buttons squeezed into right rail (`Dao Do`, `Barter`, `Market`, `Wiki`, `Beasts`, `Fight`, `Auction`, `Refining`, `Talismans`, `Tribulation`, `Succession` — several should live inside contextual panels/menus or bottom drawer, not the primary rail); cramped `36px` square vs spacious `~44–52×38px` medallions. |
| **AlertRow** (`Z1a`) | `alert_row.gd:46-96,245-315` + `01_map.png`: Top-center single rosewood bar holding **4+ framed hanging pennants/medallions** (blocking/warning/opportunity + brass rod + domain icon + severity seal pip). Fed by full `Advisor.alerts(s)` (events, mercy, perk, breakthrough, bottleneck, lifespan, harvest, alchemy, auction, sect, quest, injury, beasts, formation, abode, great_project). | `AlertRow.tsx` (good visual shell) fed by `HudOverlaysMount.tsx:180-250`, which **only checks `pendingModal`, `low-lifespan`, and `runtime-error`** -> only **1 lone icon** renders in `l6_map_1080p_en.png`! | Missing advisor/gameplay alert producers from Rust backend; also `AlertRow.tsx` styles plain squares without v1's top brass hanging rod (`PennantRod`) & bottom-right circular bezel pip framing. |
| **PlayerPortraitDock** | `01_map.png`: Full portrait with crisp full character name (`Vô Danh`) readable under frame. | `rosewood.css:579-626`: `.ttd-portrait-plaque` fixed `width: 96px` with `white-space: nowrap; text-overflow: ellipsis;` -> truncates **`CensusMor...`** in `l6_map_1080p_en.png`! | Needs `min-width: 96px; width: auto; max-width: 148px` (or clean name formatting). |
| **Painted Base Layer & Patches** | `ui_hud.json`: `far_layer: map_far_paper.jpg`, `near_layer: map_paper_overview.jpg`, `place_art_on_map: false`. | `map_assets.ts:14`: `NEAR_MAP_URL = "/assets/map/map_near_relief.jpg"`; `map_progressive_cache.ts:19-20`: loads `places/*.png` square patches at `pxPerTile >= 6.0`. | Wrong near-map asset & unauthorized square painted patches overlaying the relief. |

---

## Step-by-Step Exact Fix Blueprint

Execute in this exact dependency order (Tier 1 bounded edits + Tier 0 shader/palette review; single verification screenshot at 1280×720 AND 1920×1080 after steps 1–6):

1. **Fix Sect Color Slot Order & Region-Only Ownership (`host_views.rs` + `map_palettes.ts`):**
   - `v2/crates/sim-session/src/host_views.rs:90-141` — Keep `color_slot 1..7` canonical order explicit by key (`thien_xu=1, tung_dao=2, lac_ha=3, thinh_vu=4, bang_tam=5, thuy_vi=6, phuong_minh=7`).
   - `v2/crates/sim-session/src/host_views.rs:172-177` — For `sect_realms` political view (and border `kind` classification), expose/use **region holder** (`region.holder`) as the primary realm owner (matching v1 `map_view.gd:4211-4259`), keeping `seat_place.holder` strictly as a secondary detail field so minor enclaves do NOT fracture Great Sect realms or draw black boxes inside territories!
   - `v2/apps/web/src/render/map/map_palettes.ts:192-202,249` — Replace `SECT_REALM_PALETTE` with the **exact approved v1 `ui_hud.json` hex colors in canonical `great_sect_keys` order**:
     1. `thien_xu`: `#B8923A` → `[0.722, 0.573, 0.227]`
     2. `tung_dao`: `#2F7F86` → `[0.184, 0.498, 0.525]`
     3. `lac_ha`: `#C8845A` → `[0.784, 0.518, 0.353]`
     4. `thinh_vu`: `#6B4A8C` → `[0.420, 0.290, 0.549]`
     5. `bang_tam`: `#3F5FA8` → `[0.247, 0.373, 0.659]`
     6. `thuy_vi`: `#5FA041` → `[0.373, 0.627, 0.255]`
     7. `phuong_minh`: `#A82E3A` → `[0.659, 0.180, 0.227]`
     Lower `sect_realms` tint alpha from `0.56` → **`0.35`** (CB: `0.50`) matching `ui_hud.json` `political_alpha`.

2. **Fix Enclave Borders, Double-Line Great Sect Borders & Kill Spiderweb Seams (`map_geometry.ts` + `map_shaders.ts` + `map_scene.ts`):**
   - `v2/apps/web/src/render/map/map_geometry.ts:116-123` and `205-213` — Classify `kind = 2.0` (holder border) **only** when `regionHolderA !== regionHolderB` (and both regions belong to Great Sects / non-empty holders), NOT on minor-sect enclaves or `ownA !== null && ownB === null` coastal pockets.
   - `v2/apps/web/src/render/map/map_shaders.ts:273-275,297-310` + `map_scene.ts:192` — Match v1 `border_px: 1.4` (`uHalfWidthPx: 0.7`), `border_alpha: 0.80`, and render `kind == 2.0` as a **double ink hairline** (`border_double_gap: 3.0 px` in fragment or dual offset quads), NOT a `5.75 px` solid black stripe!
   - `v2/apps/web/src/render/map/map_shaders.ts:223-229` — **Remove** the rasterized `isSeam` (`0.22` dark brown grid) and heavy `isCoast` (`0.58` mix) from `TERRAIN_FRAG`. Replace shoreline ink with smooth SDF `coastDist` hairline matching v1 (`ink_strength: 0.85`, `ink_width: 0.045` tiles).
   - `v2/apps/web/src/render/map/map_scene.ts:465-466` — Gate province dash-dot lines with v1's exact formula: `smoothstep(fitPx * 1.15, fitPx * 1.70, snap.pxPerTile)` (`0.00` at continent fit!). Gate region dashed lines softly (`0.45`–`0.65`, only visible with `Borders` toggle on).

3. **Fix Camera Safe Margins & Fit Framing (`map_camera.ts` + `map_scene.ts`):**
   - `v2/apps/web/src/render/map/map_camera.ts:52-77` — Add `setSafeMargins(left, top, right, bottom)` mirroring v1 `map_screen.gd:11102-11116` (`left=16`, `top=74`, `right=railWidth+24`, `bottom=72`).
   - Change `fitZoomPx()` from `min(vw * 1.04 / 540, vh * 1.04 / 360)` to `min(safeW / 540, safeH / 360)`.
   - Change `reset()` to center tile `[270, 180]` inside the **center of `safeRect`** (NOT `0.49, 0.475` of full viewport). Result: `1.594 px/tile` at 720p, `2.594 px/tile` at 1080p, matching v1 `01_map.png` breathing margins and clearing all HUD chrome.

4. **Fix Place Symbol Zoom-Gating, Hardcoded Arrays & Floating Labels (`map_symbols.ts` + `map_labels.ts`):**
   - `v2/apps/web/src/render/map/map_symbols.ts:154-192` — Tie thresholds to `fitPx` matching v1 `map_view.gd:4603-4638`:
     - `great_seat` (7), `player_place`, `destination`, active far GP emblem: `minZoom: 0` (always visible).
     - **Remove the blanket `minZoom: 1.5` override on all 63 `bespoke` IDs** — bespoke art supplies the *texture slot*, while `kind` supplies the *zoom tier*!
     - `minor_seat`, `sect_hall`, `city`: `minZoom = fitPx * 1.35`.
     - `town`, `market`: `minZoom = Math.min(6.6, fitPx * 1.65)`.
     - `spirit_vein` / landmarks: `minZoom = 8.0`.
     - `village`, `mine`: `minZoom = 10.5`.
   - `v2/apps/web/src/render/map/map_symbols.ts:289-327` — Remove unconditionally hardcoded `GREAT_PROJECT_MONUMENTS` (11), `SPIRIT_VEIN_TILES` (7), `MINE_TILES` (10) from continent fit; drive Great Projects strictly from live snapshot DTOs (only far-emblem-active ones visible at fit).
   - `v2/apps/web/src/render/map/map_symbols.ts:390` — Change anchor `(uv.y - 0.14)` → `(uv.y - 0.10)` to match v1 `0.90` ground offset.
   - `v2/apps/web/src/render/map/map_labels.ts:169-170` — Raise `region` label gate from `2.9` → **`5.0`** (`ui_hud.json` `region_names_from_px`), and `seat` gate from `4.2` → **`6.6`** (`near_from_px`). Only the 7 bold white-serif Great Sect banners appear at continent fit!

5. **Restore Rich Mottled Song-Parchment Ocean & Correct Painted Map Asset (`map_shaders.ts` + `map_assets.ts` + `map_progressive_cache.ts`):**
   - `v2/apps/web/src/render/map/map_assets.ts:14` — Change `NEAR_MAP_URL` from `map_near_relief.jpg` → `map_paper_overview.jpg` (matching v1 `ui_hud.json`).
   - `v2/apps/web/src/render/map/map_shaders.ts:96-123,238-243` — Use v1's actual **`map_far_paper.jpg`** sea texture directly at continent zoom (or tile a real seamless noise/paper grain texture + `biome_tex` slice 18 ripple texture at `uv * 1.7` and `1.3`) so ocean luma `std` rises from `2.69` → `~6.0` and HF stipple `|dx|/|dy|` rises from `~1.0` → `~4.0`, with a smooth wide turquoise coastal halo (`shallow_col: #cfe0dd`, `mid_col: #b4cdd2`, `deep_col: #93b2c0`, `paper_grain: 0.08`).
   - `v2/apps/web/src/render/map/map_progressive_cache.ts:19-20` — Gate off `places/` square patch overlays (`place_art_on_map: false` parity with v1).

6. **Replace Green-Circle Player Token with Framed Portrait + Sect/Abode Medallion (`map_markers.ts` + new React/DOM `MapBubblesLayer.tsx`):**
   - `v2/apps/web/src/render/map/map_markers.ts:91,207-222` — Remove `beacon` flat teal-green & amber discs.
   - Add a DOM overlay `MapBubblesLayer.tsx` projected from `cameraCtrl.tileToScreen(playerTile)` / `abodeTile` matching v1 `map_bubble.gd`:
     - **Player token (`38×38 px`):** Circular-cropped portrait (`resolveCharacterPortraitUrl`) inside crimson (`#84191B`) + brass (`#C9A25A` / `#E2C275`) double bezel with directional brass pointer triangle.
     - **Abode / Sect medallion (`32×32 px`):** Dark rosewood circle + `bubble_abode.png` / `bubble_sect.png` icon, clickable to jump/open window with tooltip.

7. **Restore Map HUD Parity (`MapBottomBar.tsx`, `WindowIconRail.tsx`, `rosewood.css`, `AlertRow.tsx`, `HudOverlaysMount.tsx`):**
   - `v2/apps/web/src/ui/hud/MapBottomBar.tsx:90-141` — Match v1 `MapLensesPopover` pinned modes (Mortal: `Terrain | Dev | Goods | War | Lenses`; Observer: `Sect Realms | Live Dramas | Titans & Relics | Terrain | Lenses`), add brass divider between `Region view` and `− / +`, default `Travelers` scope to **`Off`** in mortal mode.
   - `v2/apps/web/src/ui/shell/WindowIconRail.tsx:25-51,93-105` + `rosewood.css:529-576` — Trim primary rail back to v1's **15–16 canonical buttons** (`character_finder, character, inventory, dao_do, abode, places, provinces, economy, sect, relationships, quests, news, rankings, world_legends, codex` + compact `outliner`), enlarge tiles to `44–52 × 38–44 px` circular/brass medallions with non-overlapping hotkey chips. Move workshop/secondary launchers (`Auction`, `Refining`, `Talismans`, `Tribulation`, `Succession`, `Beasts`, `Fight`, `Market`, `Barter`) into their parent windows/sub-tabs or collapsible drawer.
   - `v2/apps/web/src/ui/overlays/HudOverlaysMount.tsx:180-250` + `AlertRow.tsx` — Wire full live advisor alerts from Rust session (`breakthrough`, `bottleneck`, `harvest`, `sect`, `quest`, `auction`, `injury`, `great_project`, `abode`) so top-center bar mirrors v1's pennant row; add brass hanging rod bar (`PennantRod`) styling in `AlertRow.tsx`.
   - `v2/apps/web/src/theme/rosewood.css:612-625` — Fix `.ttd-portrait-plaque` truncation (`width: auto; min-width: 96px; max-width: 156px`).

---

## Verification Gate (After Fixes)
1. Capture fresh `1280×720` and `1920×1080` live map screenshots and compare side-by-side against `v1/01_map.png`.
2. Confirm:
   - All **7 Great Sects** match v1 `ui_hud.json` hues (`thuy_vi` green, `tung_dao` teal, `bang_tam` indigo-blue, `lac_ha` terracotta-amber, `thien_xu` gold, `phuong_minh` crimson-rose, `thinh_vu` plum).
   - **0** minor-enclave thick black borders inside Great Sect realms; **0** province spiderweb lines at continent fit (`pxPerTile <= fit * 1.15`); land dark-ink ratio `< 2.1%`.
   - **7** Great Sect capital symbols + **7** Great Sect serif labels only at continent fit (**0** scattered minor shrines/towns/veins/region labels).
   - Continent clears top bar, right icon rail, and bottom bar with ocean margins matching v1 (`1.59 px/tile` @ 720p, `2.59 px/tile` @ 1080p).
   - Ocean NW `luma_std >= 5.0` and HF `|dx|, |dy| >= 3.0`.
   - Player token displays circular-cropped portrait in crimson/brass medallion + adjacent sect/abode medallion (no green circle).
   - `MapBottomBar`, `WindowIconRail` (15–16 large medallions), `AlertRow`, and `PlayerPortraitDock` (no ellipsis truncation) match v1.
