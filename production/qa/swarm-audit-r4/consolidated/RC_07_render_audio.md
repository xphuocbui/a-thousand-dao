# RC_07: Consolidated Root-Cause Plan — Render & Audio
RAW_INPUT: P0=2 P1=28 P2=34 P3=27
ROOT_CAUSES: P0=2 P1=19 P2=19 P3=17 FALSE_POSITIVES=5 DUPLICATES_MERGED=29

> **Scope:** Independent root-cause interrogation and consolidation of all **91** raw findings across `R4_N15.md` (`14`), `R4_H15.md` (`21`), `R4_N16.md` (`20`), `R4_H16.md` (`13`), and `R4_C01.md` (`23`) covering Campaign Map WebGL, Fight VFX, Dao Do Atlases, Non-Combat FX, and Audio. Every finding was verified directly against live v2 TypeScript/Rust/GLSL code, live binary/WebP/Ogg/JSON/`.po` assets, `three@0.188.0`, and the v1 oracle (`C:\Users\xphuo\IdeaProjects\my-game-oracle\src\`).

## Reconciliation Summary

| Source Report | Raw P0 | Raw P1 | Raw P2 | Raw P3 | Total | Primary Root Causes | Merged Duplicates | False Positives |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `R4_N15.md` (Map Neon) | 0 | 5 | 5 | 4 | 14 | 10 | 4 | 0 |
| `R4_H15.md` (Map Helium) | 1 | 6 | 8 | 6 | 21 | 12 | 6 | 3 |
| `R4_N16.md` (Fight/DaoDo/FX/Audio Neon) | 0 | 7 | 7 | 6 | 20 | 17 | 3 | 0 |
| `R4_H16.md` (Fight/DaoDo/FX/Audio Helium) | 0 | 4 | 5 | 4 | 13 | 3 | 9 | 1 |
| `R4_C01.md` (Forensic Cross-Domain) | 1 | 6 | 9 | 7 | 23 | 15 | 7 | 1 |
| **Total** | **2** | **28** | **34** | **27** | **91** | **57** | **29** | **5** |

- **Conservation check:** `57` consolidated root causes (`P0=2`, `P1=19`, `P2=19`, `P3=17`) + `29` duplicates merged + `5` rejected false positives = **`91`** exact 1-to-1 accounting.
- **Hard guardrails honored across all Fix Specs:** every touched or newly extracted file remains **`<= 600` LOC**, **zero raw `#hex` literals** in code, **zero TypeScript `!` assertions**, and **zero edits to `zh_CN.po`** (reserved for the dedicated Batch API sync pipeline).

---

## P0 Root Causes

### RC07-P0-01 [7B FX] — Non-Combat FX CSS Stacking-Context Isolation, Single-Layer Z-Order Inversion & Edge-Mask Clip
- **Merged Sources (4):** `R4_C01:P0-01` *(primary)*, `R4_N16:P1-1`, `R4_H16:P1-1`, `R4_H16:P2-1` *(3 duplicates merged)*
- **Exact Locations:**
  - `v2/apps/web/src/render/fx/non_combat_fx.ts:195-202,511-513` (`525` LOC)
  - `v2/apps/web/src/render/fx/non_combat_fx_dom.ts:34,43-62,67-119,139-149`
  - `v2/apps/web/src/render/fx/non_combat_catalog.ts:11-19`
  - All 6 host routes: `v2/apps/web/src/ui/windows/{abode:204-211, auction:146-153, refining:199-206, succession:167-198, talismans:134-141, tribulation:209-219}/route.tsx`
- **Verified Root Cause & v1 Parity Proof:**
  1. **Stacking-context black-disc trap:** Live PIL audit proves all **7/7** shipped non-combat flipbooks (`heal_lotus_bloom`, `heal_jade_rain`, `heal_golden_furnace`, `imp_talisman_detonate`, `imp_cinnabar_seal`, `imp_ko_heaven_shatter`, `imp_thunder_cloud`) are alpha-less `RGB 1024x1024` VP8 sheets (`corner = (0, 0, 0)`). `createFxDom` sets `mixBlendMode = "screen"` on `aura`/`bloom`/`flipbook` (`non_combat_fx_dom.ts:87,96,115`), but `overlayRoot` (`position: "absolute"; zIndex: "5"`) and `dom.root` (`opacity < 1` + `transform` updated every frame at `:141-142`) both establish isolated CSS stacking contexts (CSS Compositing Level 1 §3). `flipbook` (`α=1`, black background) screens only against `dom.root`'s transparent group buffer, producing near-opaque black feathered circles stamped `source-over` onto the window instead of v1's additive black-keying (`vfx_flipbook_add.gdshader:48`: `smoothstep(0.05, 0.30, max(peak * 0.80, luma))`, `BLEND_MODE_ADD`).
  2. **Single-container z-order inversion:** `attachOverlay()` mounts BOTH persistent backdrops (v1 `non_combat_vfx_fx.gd:520,536,864`: `sky.z_index = -1; parent.move_child(sky, 0)`) AND foreground FX bursts (v1 `z_index = 22`) inside a **single** `overlayRoot` (`zIndex: "5"`). Because all 6 host routes wrap their content panel in `zIndex: 10`, foreground FX bursts are buried behind opaque parchment modals (`zIndex: 10`), while any host without `zIndex: 10` has its UI buried under the `0.72`-opaque `storm_sky` backdrop!
  3. **Flat-edge radial mask clip:** `FLIPBOOK_EDGE_MASK` (`non_combat_fx_dom.ts:34`) uses `radial-gradient(circle, ... 50%, ... 74%)` (implicit `farthest-corner`, `r = 0.7071 * W`), leaving alpha `(52.33 - 50.0) / (52.33 - 35.36) = 0.137` at flat edge midpoints instead of v1's `1.0 - smoothstep(0.68, 0.97, ellip_r)` (`vfx_flipbook_add.gdshader:55`).
- **Root-Cause Fix Spec (7B):**
  1. Split `NonCombatFxController.attachOverlay(parent)` into **two** sibling layers:
     - `backdropRoot`: inserted as first child (`parent.insertBefore(backdropRoot, parent.firstChild)`), `position: "absolute"; inset: "0"; zIndex: "1"; pointerEvents: "none"` (strictly behind `zIndex: 10` route content).
     - `fxLayerRoot`: appended as last child (`parent.appendChild(fxLayerRoot)`), `position: "absolute"; inset: "0"; zIndex: "25"; pointerEvents: "none"` (strictly above `zIndex: 10` route content, matching v1 `z_index = 22`).
  2. Extract a small pooled `<canvas>` flipbook renderer (`v2/apps/web/src/render/fx/non_combat_fx_canvas.ts`, `<= 180` LOC, keeping `non_combat_fx.ts <= 545` LOC): on first load of each of the 7 flipbook URLs, decode the `1024x1024` sheet once into an offscreen alpha-keyed canvas (`a = smoothstep(0.05, 0.30, max(peak * 0.80, luma))` per v1 `vfx_flipbook_add.gdshader:48`, with per-cell elliptical edge vignette `1 - smoothstep(0.68, 0.97, r)` baked per `4x4` cell). Per animation frame, draw only the active cell (`drawImage` 256×256 blit) onto the cue's `<canvas>` with `globalAlpha = env.alpha` (zero CSS `mix-blend-mode` isolation, zero black discs on any parchment/dark backdrop, zero per-frame pixel loop).
  3. Update `FLIPBOOK_EDGE_MASK` fallback in `non_combat_fx_dom.ts:34` to `"radial-gradient(circle closest-side, rgba(0, 0, 0, 1) 68%, rgba(0, 0, 0, 0) 97%)"`, and remove `mixBlendMode: "screen"` from isolated `aura`/`bloom` children (use pure radial alpha gradients colored via CSS custom properties / RGBA from `non_combat_catalog.ts`).

### RC07-P0-02 [7A Map/Bridge] — Stale `@ttd/bridge-types/dist` (`130` Declarations) & Incomplete 5-Member `TravelerScope` Rollout
- **Merged Sources (2):** `R4_H15:P0-1` *(primary)*, `R4_H15:P1-1` *(1 duplicate merged)*
- **Exact Locations:**
  - `v2/packages/bridge-types/package.json:6-13` (`"types": "./dist/index.d.ts"`)
  - `v2/packages/bridge-types/src/generated/TravelerScope.ts:6` (5 members: `"off" | "watched" | "arc_leads" | "elites" | "all"`) vs `v2/packages/bridge-types/dist/generated/TravelerScope.d.ts:4` (stale 3 members: `"off" | "watched" | "all"`)
  - `v2/apps/web/src/ui/shell/shell_host_helpers.ts:117` (`TRAVELER_ORDER`)
  - `v2/apps/web/src/App.tsx:300-310`
- **Verified Root Cause & Proof:**
  - Empirical audit of `v2/packages/bridge-types/src/generated/` vs `dist/generated/` found **130 stale/missing declarations**: `FocusBaselineDto.ts` and `OutlinerPinDto.ts` are missing from `dist/`, `TravelerScope.ts` is `24,386 s` newer than `dist/generated/TravelerScope.d.ts`, and 127 other `.d.ts` files are `~20,835 s` stale.
  - Because `package.json` exports `./dist/index.d.ts`, `MapBottomBar.tsx:72-77` and `MapLensPopover.tsx:114-115` compile against the stale 3-member union (failing `tsc` on `"arc_leads"`/`"elites"`), while `shell_host_helpers.ts:117` still defines `TRAVELER_ORDER = ["off", "watched", "all"] as const`. Selecting `"arc_leads"` or `"elites"` in `MapLensPopover` then clicking the bottom-bar cycle button yields `indexOf(...) === -1` -> `(-1 + 1) % 3 = 0`, snapping straight back to `"off"` and failing `tsc` once `dist/` is rebuilt.
- **Root-Cause Fix Spec (7A — Serial Barrier before 7B `FightPlaybackView` rebuild):**
  1. In `v2/apps/web/src/ui/shell/shell_host_helpers.ts:117`, import `type { TravelerScope } from "@ttd/bridge-types"` and change `TRAVELER_ORDER` to `export const TRAVELER_ORDER = ["off", "watched", "arc_leads", "elites", "all"] as const satisfies readonly TravelerScope[];` (check `App.tsx:300-310` uses `TRAVELER_ORDER.length`, not hardcoded `3`).
  2. Rebuild `@ttd/bridge-types` (`pnpm --filter @ttd/bridge-types build`) as a single coordinated barrier (after 7B adds `is_tribulation` if schema-synced in the same wave; see Sub-Lane Split).
  3. Add a fast staleness check in `v2/scripts` / `tools/check.py` verifying every `src/generated/*.ts` has a fresh `dist/generated/*.d.ts`.

---

## P1 Root Causes

### RC07-P1-01 [7A Map] — Static 12% Pan Clamp Locks 48/1,494 Places (Including `Băng Tâm Các`) Off-Screen at Near Zoom
- **Merged Sources (1):** `R4_N15:P1-1`
- **Exact Location:** `v2/apps/web/src/render/map/map_camera.ts:178-186`
- **Verified Root Cause & v1 Parity Proof:**
  - `MapCameraController.clamp()` hardcodes `marginX = MAP_GRID_WIDTH * 0.12` (`64.8` tiles) and `marginY = MAP_GRID_HEIGHT * 0.12` (`43.2` tiles).
  - Verified against `assets/data/world_continent.json` and `continent_11_provinces.json`: at `1280x720` (`pxPerTile = 40`), **48/1,494 places** — including Great Sect HQ **Băng Tâm Các** (`id=214`, `[400, 24]`) and **23/705 province centers** — are unreachable off-screen; **25 places** (including `Băng Tâm Các`) stay off-screen even at `20 px/tile`, breaking `focusTile([400, 24], 20)`. At overview (`1.55 px/tile`), the same 12% margin lets the continent drag 200+ tiles off-center.
  - v1 oracle `src/ui/map/map_view.gd:1040-1049` (`_clamp_center`) computes dynamic viewport half-extents `half = safe_rect.size * 0.5 / px_per_tile` and pins to `grid * 0.5` when `grid <= half * 2`.
- **Root-Cause Fix Spec (7A):** Replace `map_camera.ts:178-186` with v1's viewport-scaled clamp:
  - `halfW = (s.w * 0.5) / this.pxPerTile; halfH = (s.h * 0.5) / this.pxPerTile;`
  - `centerTileX = MAP_GRID_WIDTH <= halfW * 2 ? MAP_GRID_WIDTH * 0.5 : Math.min(MAP_GRID_WIDTH - halfW, Math.max(halfW, centerTileX))` (same for `Y`). Add unit tests covering `[400, 24]` at `pxPerTile = 40`, `20`, and `1.55`.

### RC07-P1-02 [7A Map] — Upright Place Silhouette Overhang Samples Wrong/Ocean `provinceId` & `tile` on All 7/7 Great Seats
- **Merged Sources (1):** `R4_N15:P1-2`
- **Exact Locations:** `v2/apps/web/src/render/map/province_picker.ts:103-105,154-169`, `v2/apps/web/src/render/map/map_scene_helpers.ts:51-79`, `v2/apps/web/src/App.tsx:184`
- **Verified Root Cause & Empirical Proof:**
  - Upright Great Seat icons extend `-36 px` north (`~23.2` tiles north at `1.55 px/tile`), yet `pickMapEntity()` (`province_picker.ts:161`) always reads `provinceId` from the raw cursor tile `(tileX, tileY)`.
  - Verified on `continent_11_province_ids.bin` at `dyPx = -30 px` (`1.55 px/tile`): **7/7 Great Seats mismatch**, including `Băng Tâm Các` (`base_prov = 657` -> roof samples **`provinceId = 0` ocean**, swallowing left-clicks at `App.tsx:184` and sending ocean tile `[400, 5]` to Abode), `Thiên Xu` (`155 -> 253`), `Tùng Đào` (`162 -> 96`), `Phượng Minh` (`150 -> 76`), `Lạc Hà` (`222 -> 552`), `Thính Vũ` (`391 -> 290`), `Thúy Vi` (`510 -> 506`).
- **Root-Cause Fix Spec (7A):**
  1. In `province_picker.ts:154-169`, when `place !== null`, resolve `provinceId` from `place.province_id > 0 ? place.province_id : pickProvinceId(idGrid, place.tile[0] + 0.5, place.tile[1] + 0.5)`.
  2. In `map_scene_helpers.ts:60`, set `tile` to `pick.place !== null ? [pick.place.tile[0], pick.place.tile[1]] : [Math.floor(pick.tileX), Math.floor(pick.tileY)]`.

### RC07-P1-03 [7A Map] — Traveler Clusters Suppress `place` Picking & Disable Settlement Right-Click Actions
- **Merged Sources (1):** `R4_N15:P1-3`
- **Exact Locations:** `v2/apps/web/src/render/map/province_picker.ts:162-163`, `v2/apps/web/src/render/map/map_scene_helpers.ts:63`
- **Verified Root Cause & v1 Parity Proof:**
  - `province_picker.ts:163` writes `const place = traveler === null ? pickPlacePin(...) : null;`. Because living travelers dock on place tiles (`host_views.rs:40`), whenever Travelers overlay is enabled, right-clicking a populated settlement delivers `place: null` -> `placeId: ""`, disabling **Travel Here**, **Blink (Mark)**, and place **Watch** in `MapContextMenu`.
  - v1 oracle `src/ui/map/map_view.gd:7820-7833` (`context_info_at`) unconditionally calls `_place_at(local_pos)` regardless of co-located travelers.
- **Root-Cause Fix Spec (7A):** Unconditionally evaluate `const place = pickPlacePin(places, tileX, tileY, pxPerTile, 12, ctx);` in `province_picker.ts:163`, returning both `traveler` and `place` on `MapPickResult`. In `buildMapContextMenuEvent()` (`map_scene_helpers.ts:63`), fall back to `pick.traveler?.place_id ?? ""` if `pick.place === null`.

### RC07-P1-04 [7A Map] — Cloud Shadows Sample Clamped `tilePos`, Streaking Dark Bands Across Outer Ocean Margins
- **Merged Sources (1):** `R4_N15:P1-4`
- **Exact Location:** `v2/apps/web/src/render/map/map_terrain_shader.ts:240-242,409-413`
- **Verified Root Cause & v1 Parity Proof:**
  - Cloud shadows run outside `if (insideGrid)` using `tilePos = clamp(vTileUv, 0.0, 1.0) * uGridSize`, stretching boundary clouds as solid dark bands across all 4 outer ocean margins on 16:9 screens.
  - v1 oracle `src/ui/map/canvas_map_terrain.gdshader:114,289` samples unclamped `t = (px - map_origin) / safe_px`.
- **Root-Cause Fix Spec (7A):** At `map_terrain_shader.ts:410`, replace `tilePos` with `(vTileUv * uGridSize)`: `vec2 cw = (vTileUv * uGridSize) * 0.018 + vec2(0.55, 0.12) * 0.018 * animClock;`.

### RC07-P1-05 [7A Map] — Four of 9 Map Lenses Render Bogus `color_slot` Choropleths (`danger_beasts`, `trade_routes`, `great_projects`, `diplomatic` Minor Sects)
- **Merged Sources (1):** `R4_N15:P1-5`
- **Exact Locations:**
  - `v2/apps/web/src/render/map/map_palettes.ts:230-242,304-325`
  - `v2/apps/web/src/render/map/map_scene.ts:465` (`588` LOC — keep additions minimal, put logic in `map_palettes.ts`)
  - `v2/crates/sim-session/src/host_views.rs:195-210`
- **Verified Root Cause & Proof:**
  - `host_views.rs:195-210` (`build_province_cells`) computes real metrics only for `qi_density`, `population`, and `tax_base`, falling into `_ => f64::from(color_slot)` for all other lenses.
  - `map_palettes.ts:304-325` then feeds `cell.metric_norm` into opaque `heatRamp` (`62%` / `50%`) for `danger_beasts` & `trade_routes` (painting safe Great Sect `Phượng Minh` slot 7 crimson and drowning `uDangerOverlay`/`uRoadOverlay`), highlights **all** `owner_sect_id !== null && slot 1..9` provinces in `great_projects` regardless of projects, and ignores `SECT_EXT_PALETTE`/`SECT_EXT_PALETTE_CB` for `diplomatic` minor-sect slots `10..13`.
- **Root-Cause Fix Spec (7A):**
  1. In `map_palettes.ts`, neutralize province heat wash on `danger_beasts` and `trade_routes` (low-alpha neutral tint or real per-province danger/trade metrics emitted by `host_views.rs`) so `uDangerOverlay` (`DAN1..3`) and `uRoadOverlay` (`ROAD`) drive the lens cleanly.
  2. Pass `projectProvinceIds?: ReadonlySet<number>` into `fillProvincePaletteBuffer` (derived in `map_scene.ts` via a 2-line helper in `map_palettes.ts` from `places` where `project_key !== null`) so `great_projects` highlights only actual project provinces.
  3. In `diplomatic`, map `slot >= 10 && slot <= 13` to `SECT_EXT_PALETTE` / `SECT_EXT_PALETTE_CB` (eliminating dead exports).

### RC07-P1-06 [7A Map] — `map_input.ts` Right-Drag Context Menu, Missing `pointerId` Guards & WASD/Modifier Hotkey Collisions
- **Merged Sources (2):** `R4_H15:P1-2` *(primary)*, `R4_N15:P2-1` *(1 duplicate merged)*
- **Exact Locations:** `v2/apps/web/src/render/map/map_input.ts:42-168`, `v2/apps/web/src/ui/shell/WindowIconRail.tsx:37,38,42`, `v2/apps/web/src/ui/hud/use_shell_hotkeys.ts:84`
- **Verified Root Cause & v1 Parity Proof:**
  1. `contextmenu` (`:120-126`) fires unconditionally after right-dragging across the map (no `button === 2` press-origin / `DRAG_THRESHOLD_PX` check, violating v1 `map_view.gd:7947-7956`) and fails to cancel an active left-drag (`dragging = true`).
  2. `pointermove`/`pointerup`/`pointercancel` (`:74-116`) never filter by `ev.pointerId === this.activePointerId`, allowing multi-touch or right-button release to jump pan deltas or strand pointer capture.
  3. `onKeyDown` (`:146-163`) checks only `shouldSuppressHotkey(ev)` (text focus only), ignoring `ev.defaultPrevented || ev.ctrlKey || ev.metaKey || ev.altKey` and binding WASD (`A`/`S`/`D` collide with `WindowIconRail` Abode/Sect/Đạo Đồ; `Alt+ArrowLeft/Right` collides with drawer history; `Ctrl+0/+/-` collides with browser zoom). v1 `map_view.gd:13` binds Arrow keys only.
- **Root-Cause Fix Spec (7A):**
  1. Track `rightPressPos: { x: number; y: number } | null` on `pointerdown` (`ev.button === 2`); in `contextmenu`, cancel any active left-drag via `endDrag()`, suppress dispatch if right-button moved `> DRAG_THRESHOLD_PX` or `dragMoved` was true, and clear `rightPressPos`.
  2. Guard `pointermove`/`pointerup`/`pointercancel` on `this.activePointerId !== null && ev.pointerId === this.activePointerId`.
  3. In `onKeyDown`, bail immediately if `ev.defaultPrevented || ev.ctrlKey || ev.metaKey || ev.altKey`, and restrict keyboard pan bindings to `arrowup`/`arrowdown`/`arrowleft`/`arrowright` (removing `w`/`a`/`s`/`d`).

### RC07-P1-07 [7A Map] — `DAN1..3` Unfiltered `Math.max` Over Water/Zero-Share Sub-Biomes & Pink-Washing Shader Ramp
- **Merged Sources (2):** `R4_H15:P1-3` *(primary)*, `R4_N15:P3-2` *(1 duplicate merged)*
- **Exact Locations:** `v2/apps/web/src/render/map/map_binary_data.ts:258-262`, `v2/apps/web/src/render/map/map_terrain_shader.ts:378-381`
- **Verified Root Cause & Binary Proof (`continent_11_qi.bin` + `continent_11_grid.bin`):**
  - `DAN1..3` are correctly decoded as `u8` (`0..6`), **but** `Math.max(...danLayers.map(...))` (`map_binary_data.ts:260`) ignores `SHR2/3 == 0` and water sub-biomes `BIO2/3 ∈ {17, 18}`: **`1,093`** bad `DAN2` tiles and **`245`** bad `DAN3` tiles inflate **`679`** land tiles under filtered max and **`5,311`** land tiles vs v1 `src/gameplay/world/travel_grid.gd:384-393` share-weighted average, while also allocating `388,800` transient arrays on load.
  - In `map_terrain_shader.ts:378`, `smoothstep(0.08, 0.88, ert.a)` washes **`57,587`** safe `DAN=1` tiles (`ert.a = 0.165`) pink and saturates `DAN=5` (`0.989`) indistinguishably from `DAN=6` (`1.000`).
- **Root-Cause Fix Spec (7A):**
  1. In `map_binary_data.ts:258-262`, replace `danLayers.map(...)` with zero-allocation scalar share-weighted averaging across land sub-biomes (`shrK > 0 && bioK !== 17 && bioK !== 18 && bioK !== 255`), matching v1 `travel_grid.gd:384-393`.
  2. In `map_terrain_shader.ts:378`, adjust the danger ramp to `smoothstep(0.20, 0.98, ert.a)` so `DAN=1` (`0.167`) remains visually clean and `DAN=5` vs `DAN=6` stay clearly distinguishable.

### RC07-P1-08 [7A Map] — `ESSENCE_WEAVE_FRAG` Drops Backbuffer `ink_preserve` (Qi Ribbons Paint Over Dark Ink Ridges)
- **Merged Sources (2):** `R4_H15:P1-4` *(primary)*, `R4_C01:P1-05` *(1 duplicate merged)*
- **Exact Locations:** `v2/apps/web/src/render/map/map_essence_weave_shader.ts:154-179`, `v2/apps/web/src/render/map/map_stream_ribbons.ts`, `v2/apps/web/src/render/map/map_alive_layer.ts`
- **Verified Root Cause & v1 Parity Proof:**
  - v1 `src/ui/map/map_essence_weave.gdshader:114-118,165-189` samples `screen_tex`, computes `bg_luma`, masks `ink_preserve = smoothstep(0.08, 0.22, bg_luma)` into `out_a`, and blends `screen_weight = mix(0.58, 0.18, bright_bg)`.
  - v2 hardcodes constant `vec3(0.72, 0.68, 0.56)` at fixed `0.22` weight and omits `ink_preserve` entirely (`:154,176`), painting glowing silk ribbons straight on top of dark hand-inked mountain ridges and pine outlines.
- **Root-Cause Fix Spec (7A):**
  - Bind the already-loaded `uFarTex` overview map (`4096x2730`, zero additional GPU VRAM!) into `MapStreamRibbons` via `MapAliveLayer.setBaseTexture(farTex)` (called from `map_scene.ts` when overview loads).
  - Pass tile UV `vTileUv` from `ESSENCE_WEAVE_VERT`, sample `vec3 bg = texture2D(uFarTex, clamp(vTileUv, 0.0, 1.0)).rgb` in `ESSENCE_WEAVE_FRAG`, compute `bgLuma = dot(bg, vec3(0.299, 0.587, 0.114))`, `inkPreserve = smoothstep(0.08, 0.22, bgLuma)`, `brightBg = smoothstep(0.32, 0.78, bgLuma)`, `screenWeight = mix(0.58, 0.18, brightBg)`, screen against real `bg`, and multiply `outA *= inkPreserve`.

### RC07-P1-09 [7A Map] — Dual-Scale Chunk Stand-In Budget Deadlock (`132.9 > 120 MiB`) & Opaque Reveal Overdraw Race
- **Merged Sources (2):** `R4_H15:P1-5` *(primary)*, `R4_N15:P2-4` *(1 duplicate merged)*
- **Exact Locations:** `v2/apps/web/src/render/map/map_progressive_cache.ts:122-145,198-219,289`, `v2/apps/web/src/render/map/map_paper_chunks.ts:9,18-19`
- **Verified Root Cause & Proof:**
  1. **Budget deadlock on zoom-out:** Verified from `paper_hi/manifest.json`: `@1` chunk = `14.77 MiB`, `@0.5` chunk = `3.69 MiB`, budget = `120 MiB`. During zoom-out across `FULL_RES_FROM_DEVICE_PX = 28`, `updateCamera()` pins every `@1` stand-in with `standIn.lastUsedTick = this.tick` (`:129`), and `oldest()` refuses to evict slots with `lastUsedTick === this.tick`. With `6×@1` (`88.62 MiB`) + `12×@0.5` (`44.28 MiB`) = **`132.90 MiB > 120 MiB`**, `acquireSlot()` returns `null` and stalls `@0.5` loading.
  2. **Opaque reveal overwrite:** Chunk materials are opaque (`transparent: false`, `:238-246`). When `wanted` (`@1`, `renderOrder 1.01`) is `ready` and `revealing` (`readyAtMs > 0`) while `standIn` (`@0.5`, `renderOrder 1.00`) finishes within 180 ms, BOTH opaque terrain passes execute and `@1` overwrites crisp `@0.5` with `mix(overview, chunk, partialAlpha)`. Line `144` also lacks `Math.max(0, ...)` clamp.
- **Root-Cause Fix Spec (7A):**
  1. In `updateCamera()` (`:122-129`), if `wanted?.state === "ready"` and `standIn?.state === "ready"`, immediately snap `wanted.readyAtMs = 0` and hide `standIn` (`standIn = undefined`) so only one opaque quad renders per cell; clamp reveal progress with `Math.max(0, Math.min(1, (now - slot.readyAtMs) / REVEAL_MS))`.
  2. In `acquireSlot()` / `oldest()`, add a second-pass eviction fallback that evicts opposite-scale stand-ins (preferring farthest-from-center `@1` slots when acquiring `@0.5`, freeing `14.77 MiB` for `3.69 MiB`) whenever strict non-current-tick eviction cannot fit the `120 MiB` budget.

### RC07-P1-10 [7A Map / Shared Host] — Immutable 4× MSAA Locked ON Across Window Resize/Maximize (`+47.5–265 MiB` VRAM) & Hardcoded `spike_scene` `1280x720`
- **Merged Sources (3):** `R4_C01:P1-04` *(primary)*, `R4_N15:P2-5`, `R4_H15:P2-7` *(2 duplicates merged)*
- **Exact Locations:** `v2/apps/web/src/render/webgl_host.ts:116-127`, `v2/apps/web/src/render/spike_scene.ts:235`
- **Verified Root Cause & Proof:**
  - WebGL's `antialias` context attribute is immutable after creation. Launching at `<= 1080p@1x` (`<= 2.07M <= 2.5M`) enables 4× MSAA permanently even after maximizing to `1440p` or `4K` (`~124–265 MiB` MSAA color+depth VRAM), and even steady `1080p@1x` burns `+47.5 MiB` (`63.3` vs `15.8 MiB`) despite analytical per-fragment AA across Map, Fight, and Dao Do shaders. `spike_scene.ts:235` hardcodes `new WebGLHost(1280, 720)`, guaranteeing MSAA stays locked on.
- **Root-Cause Fix Spec (7A):**
  1. In `webgl_host.ts:125`, set `antialias: false` unconditionally (all 3 scenes use analytical shader AA / SDF smoothing / mip-filtered textures; add a unit test asserting `antialias: false` regardless of initial viewport size).
  2. In `spike_scene.ts:235`, pass actual container dimensions (`Math.max(1, Math.round(rect.width))`, `Math.max(1, Math.round(rect.height))`) to `new WebGLHost(w, h)`.

### RC07-P1-11 [7A Map l10n] — `26/27` `ui.map.lens.*` Keys Missing From `.po` Catalogs & `MapBottomBar` Unwired From `l10n`
- **Merged Sources (1):** `R4_H15:P1-6`
- **Exact Locations:** `v2/apps/web/src/ui/hud/MapLensPopover.tsx:215-272`, `v2/apps/web/src/ui/hud/MapBottomBar.tsx:72-93,113-166`, `assets/l10n/ui/{en,vi}.po`
- **Verified Root Cause & Empirical Proof:**
  - Scan of all 27 keys referenced by `MapLensPopover.tsx`: `en.po` contains `1/27` (`ui.common.close`), `vi.po` contains `1/27`, `zh_CN.po` contains `0/27`. All 26 `ui.map.lens.*` keys fall back to hardcoded inline strings, bypassing `.po` translation catalogs and `en_PSEUDO` expansion checks. `MapBottomBar.tsx` takes no `l10n` prop at all.
- **Root-Cause Fix Spec (7A):**
  1. Add all 26 `ui.map.lens.*` entries to `assets/l10n/ui/en.po` and `assets/l10n/ui/vi.po` (**do NOT edit `zh_CN.po`** — leave it to its dedicated Batch API sync pipeline).
  2. Pass optional `l10n` into `MapBottomBar.tsx` and route its labels through `l10n.t(...)` with the existing fallback helper.

### RC07-P1-12 [7B Fight] — Fight Impact Double-Fires & Teleport-Jumps on All `563/563` Delayed-Impact Recipes + Unconditional Earth Fissures
- **Merged Sources (1):** `R4_N16:P1-2`
- **Exact Locations:** `v2/apps/web/src/render/fight/vfx_timeline.ts:294-339,369-372,497-498`, `v2/crates/sim-combat/src/engine/act_fire.rs:176-183,295-320`
- **Verified Root Cause & Empirical Proof:**
  - Rust `act_fire.rs` emits `art` and `hit` rows at identical `t_ms`. `landedHit` (`vfx_timeline.ts:294`) is therefore `true` at `beatElapsedMs = 0`, firing lunge, recoil, hitstop, shake, bloom, and fissure at `t = 0`.
  - Audited `assets/data/vfx_recipes.json`: **`563/563`** impact recipes have `impact.delay_ms > 0` (`268–735 ms`). When `beatMix.hasImpact` flips `true` at `impact.delay_ms`, `impactElapsedMs` (`:310-314`) discontinuously **snaps back to `0`**, teleporting both fighters back to lunge/recoil start and double-firing hitstop and shake.
  - Line `497` (`arch.useFissure || isHit || beatMix.hasImpact`) also spawns earth fissures on every basic hit even when `arch.useFissure === false`.
- **Root-Cause Fix Spec (7B):**
  1. Compute `const recipeHasImpactBeat = recipe?.beats.some((b) => b.kind === "impact") ?? false;`.
  2. When `recipeHasImpactBeat` is `true`, gate `isHit` strictly on `beatMix.hasImpact` (using `beatMix.impactElapsedMs` monotonically). When `false`, gate `landedHit` after strike arrival (`strikeBeat ? strikeBeat.delay_ms + strikeBeat.duration_ms * 0.72 : 0`, matching v1 `fight_vfx_layer.gd:8993`) and anchor `impactElapsedMs` to that arrival instant.
  3. Change `fissure.active` (`:497`) to `isActing && arch.useFissure && (isHit || beatMix.hasImpact)`. Add unit tests verifying monotonic `impactElapsedMs` and zero double-fire on delayed-impact recipes.

### RC07-P1-13 [7B Fight] — Fight Xianxia Support Rigs Double-Premultiply Alpha (`a²`), Darkening Feathered Edges on All `14/14` Rigs
- **Merged Sources (1):** `R4_N16:P1-3` *(also resolves the `fight_scene_layers.ts` clause of `R4_C01:P3-01`)*
- **Exact Locations:** `v2/apps/web/src/render/fight/fight_mesh_bank.ts:258-260`, `v2/apps/web/src/render/fight/fight_scene.ts:405` (`584` LOC), `v2/apps/web/src/render/fight/fight_scene_layers.ts:88-115,322-339`
- **Verified Root Cause & Three.js Proof:**
  - All 14 `assets/vfx/xianxia/*.webp` are `RGBA` with transparent black `(0,0,0,0)` outer pixels (`~86%` of zero-alpha pixels are `(0,0,0)`).
  - `ensureRigTex` (`fight_scene.ts:405`) uploads premultiplied `SRGBColorSpace` into `THREE.MeshBasicMaterial({ premultipliedAlpha: true })`. Direct inspection of `v2/node_modules/.pnpm/three@0.188.0/node_modules/three/build/three.module.js` confirms `meshbasic_frag` runs `#include <colorspace_fragment>` THEN `#include <premultiplied_alpha_fragment>` (`gl_FragColor.rgb *= gl_FragColor.a`), producing `tint * C_srgb * a² * opacity` (-50% edge luminance at `a = 0.5`, -75% at `a = 0.25`) plus sRGB-premultiply distortion.
- **Root-Cause Fix Spec (7B):**
  - Replace `xianxiaRig`'s `MeshBasicMaterial` in `fight_mesh_bank.ts:258-260` with a tiny dedicated sRGB un-premultiplying `ShaderMaterial` (matching `FRAME_OVERLAY_FRAG` in `fighter_visual.ts:206-207`):
    - Keep `premultiply = true` during `createImageBitmap` (preventing transparent-black bilinear filtering halos) and upload with `THREE.NoColorSpace` (add `colorSpace` option to `uploadOwnedImageTexture`).
    - In the fragment shader: `vec3 rgb = min(tex.rgb / max(tex.a, 0.0039), vec3(1.0)); gl_FragColor = vec4(rgb * uTint, tex.a * uOpacity);` with `NormalBlending`, `premultipliedAlpha: false`, no `<colorspace_fragment>` (direct sRGB output, zero `a²`, zero dark fringe).

### RC07-P1-14 [7B DaoDo] — Medallion Atlas sRGB-Premultiply + `SRGBColorSpace` Causes Dark Rim Fringes (`a^0.545`) Across `18.5%–22.0%` of Sheet Pixels
- **Merged Sources (2):** `R4_N16:P1-4` *(primary)*, `R4_C01:P3-01` *(1 duplicate merged)*
- **Exact Locations:** `v2/apps/web/src/render/dao_do/medallion_atlas.ts:316-326,340-348` (`552` LOC), `v2/apps/web/src/render/dao_do/node_mesh.ts:108-114,223-229` (`508` LOC)
- **Verified Root Cause & Proof:**
  - PIL audit of `assets/icons/dao_do/game/di-sheet-{0..3}.webp` confirms `18.5% / 22.0% / 22.0% / 21.8%` semi-transparent pixels.
  - `decodeBitmap` premultiplies in **sRGB** (`C_srgb * a`), then `uploadAndReleaseBitmap` tags `THREE.SRGBColorSpace`. GPU decode computes `(C_srgb * a)^2.2`, and `node_mesh.ts:224` divides by `a`, yielding `C_srgb^2.2 * a^1.2` -> displayed sRGB `C_srgb * a^0.545` (**-31%** at `a = 0.5`, **-53%** at `a = 0.25`).
- **Root-Cause Fix Spec (7B):**
  1. Add `colorSpace: THREE.ColorSpace = THREE.SRGBColorSpace` to `uploadAndReleaseBitmap` (`medallion_atlas.ts:340`); pass `THREE.NoColorSpace` for the 4 `RGBA` medallion sheets (keeping `THREE.SRGBColorSpace` for opaque `RGB` halos).
  2. In `node_mesh.ts:224`, un-premultiply in sRGB first, then linearize via exact `toLin()`:
     `vec3 unpremul = toLin(min(texCol.rgb / max(texCol.a, 0.0039), vec3(1.0)));`.

### RC07-P1-15 [7B DaoDo] — Halo & Vortex Linear-Space `peak < 0.004` Hard-Clips Glow Tails at `13/255` sRGB
- **Merged Sources (1):** `R4_N16:P1-5`
- **Exact Locations:** `v2/apps/web/src/render/dao_do/halo_mesh.ts:179-184` (`513` LOC), `v2/apps/web/src/render/dao_do/vortex_mesh.ts:72-77`
- **Verified Root Cause & Proof:**
  - Wave 10 linearized halo/vortex output (`art * pow(k, 2.2)`) before `#include <colorspace_fragment>`, leaving `if (peak < 0.004) discard;` in linear space. `sRGBTransferOETF(0.004) = 0.0508` (`13/255` sRGB) creates a hard concentric cutoff ring against the `2..11/255` cosmic sky.
- **Root-Cause Fix Spec (7B):** Lower the linear discard threshold in `halo_mesh.ts:182` and `vortex_mesh.ts:75` from `0.004` to `0.00005` (`< 0.2/255` sRGB).

### RC07-P1-16 [7B DaoDo / Fight] — Missing `isContextLost()` Guard Before Async `initTexture` + `bitmap.close()`
- **Merged Sources (1):** `R4_C01:P1-03`
- **Exact Locations:** `v2/apps/web/src/render/dao_do/medallion_atlas.ts:349-352`, `v2/apps/web/src/render/fight/fight_scene_layers.ts:103-106`
- **Verified Root Cause & Reference Proof:**
  - Unlike `v2/apps/web/src/render/map/map_texture_upload.ts:33-37`, neither `uploadAndReleaseBitmap` nor `uploadOwnedImageTexture` checks `renderer.getContext?.()?.isContextLost?.() ?? false` before calling `renderer.initTexture(tex); bitmap.close(); tex.image = null;`. A context loss mid-decode permanently destroys the bitmap with an uninitialized texture handle.
- **Root-Cause Fix Spec (7B):** Port the exact `ctxLost` guard from `map_texture_upload.ts:33-37` into both functions; when `ctxLost` is true (or `renderer === null`), retain the bitmap until `scope.onDispose` closes it on teardown/restore.

### RC07-P1-17 [7B Audio] — `MusicDirector.setPaused(false)` During Silence Gap Replays Finished/Inactive Decks While `currentTrack === null`
- **Merged Sources (2):** `R4_N16:P1-6` *(primary)*, `R4_H16:P1-3` *(1 duplicate merged)*
- **Exact Location:** `v2/apps/web/src/audio/music_director.ts:269-307,447-482` (`576` LOC)
- **Verified Root Cause & Proof:**
  - `onTrackEnded` (`:447-482`) sets `currentTrack = null` and `inSilenceGap = true` without calling `this.decks[slot].stop()`, leaving `deck.src` non-empty.
  - `setPaused(false)` (`:272-277`) loops `for (const deck of this.decks) if (deck.src.length > 0) void deck.play()` **before** checking `if (this.inSilenceGap)` (`:295`), restarting ended HTML5 `<audio>` elements from `t=0` at full volume during the silence gap while the UI shows `"—"`.
- **Root-Cause Fix Spec (7B):**
  1. Call `this.decks[slot].stop()` inside `onTrackEnded` (`:454`).
  2. Move the resume `deck.play()` call *below* the `if (this.inSilenceGap)` branch in `setPaused(false)`, and only call `play()` when `!this.inSilenceGap && this.currentTrack !== null`, targeting strictly `this.decks[this.activeSlot]` (plus the inactive deck only when `this.crossfading === true`). Add a unit test pausing/resuming inside a silence gap asserting zero deck `play()` calls.

### RC07-P1-18 [7B Audio] — Tribulation & `collectFightPreloadStems` Decoded Float32 PCM Overflows `SFX_CACHE_MAX_BYTES` (`6.000 MiB`)
- **Merged Sources (3):** `R4_N16:P1-7` *(primary)*, `R4_H16:P1-4`, `R4_C01:P1-02` *(2 duplicates merged)*
- **Exact Locations:** `v2/apps/web/src/audio/audio_runtime.ts:395-402` (`575` LOC), `v2/apps/web/src/audio/combat_cues.ts:132-138,350-381` (`563` LOC), `v2/apps/web/src/ui/windows/fight/FightScreen.tsx:203-205` (`570` LOC), `v2/apps/web/src/audio/audio_types.ts:22`
- **Verified Root Cause & Exact Ogg Vorbis PCM Measurements (2ch float32, verified directly from disk headers):**
  - `UI_9`: `1.0319 MiB` @ 44.1 kHz (`1.1231 MiB` @ 48 kHz)
  - `CINEMA_3` (`1.7917 MiB`) + `DEATH_REFUSAL` `ward_shatter_bell` (`0.5653 MiB`) = **`2.3570 MiB`** @ 44.1 kHz (`2.5654 MiB` @ 48 kHz) *(correcting `R4_H16`'s minor arithmetic slip `2.157 MiB`)*
  - `FIGHT_CORE_5`: `1.4640 MiB` @ 44.1 kHz (`1.5935 MiB` @ 48 kHz)
  - `TRIB_5`: **`2.8456 MiB`** @ 44.1 kHz (`3.0973 MiB` @ 48 kHz) — `trib_cloud_strike_impact` (`0.343`), `trib_wave_reveal` (`0.538`), `trib_phase2_manifest` (`0.521`), `trib_death_fall` (`0.676`), `trib_survived_ascend` (`0.767`)
  - **Totals vs `6.000 MiB` cap:**
    - Normal Fight (`UI_9 + CINEMA_3 + DEATH_REFUSAL + FIGHT_CORE_5`): `4.853 MiB` (`5.282 MiB` @ 48 kHz) — PASS
    - `UI_9 + CINEMA_3 + DEATH_REFUSAL + TRIB_5`: **`6.235 MiB`** (**`6.786 MiB`** @ 48 kHz) — **FAIL**
    - Tribulation Fight (`+ FIGHT_CORE_5`): **`7.699 MiB`** (**`8.379 MiB`** @ 48 kHz) — **FAIL**
    - `collectFightPreloadStems` base 27 stems (before recipes): **`11.193 MiB`** (**`12.182 MiB`** @ 48 kHz) — **FAIL**
- **Root-Cause Fix Spec (7B):**
  1. In `combat_cues.ts`, split `TRIBULATION_TRANSITION_STEMS` into `TRIBULATION_OPENING_STEMS` (`trib_wave_reveal` + `trib_cloud_strike_impact` = `0.882 MiB` @ 44.1 kHz / `0.960 MiB` @ 48 kHz) and lazy late-phase stems (`trib_phase2_manifest`, `trib_death_fall`, `trib_survived_ascend` = `1.964 MiB` loaded on demand).
  2. In `audio_runtime.ts:395-402`, preload only `TRIBULATION_OPENING_STEMS` when `isTribulation: true`, and in `FightScreen.tsx:203-205` skip redundant non-tribulation `combat_win`/`combat_loss` preloads when `isTribulation` (or defer `cinema_t3_clash_boom` `0.740 MiB`), keeping worst-case peak **`<= 4.99 MiB` @ 44.1 kHz (`<= 5.43 MiB` @ 48 kHz < `6.000 MiB`)** with zero LRU thrash on `UI_9`.
  3. Refactor `collectFightPreloadStems` (`combat_cues.ts:350-381`) to omit non-occurring mechanic/tribulation stems and enforce a strict stem/byte budget (`<= 4.2 MiB`), plus add a unit test summing real decoded sizes against `SFX_CACHE_MAX_BYTES`.

### RC07-P1-19 [7B Audio / Fight] — `FightScreen.tsx` Omits `{ isTribulation }` on Combat Mixer & Audio Shell Context
- **Merged Sources (1):** `R4_H16:P1-2`
- **Exact Locations:** `v2/apps/web/src/ui/windows/fight/FightScreen.tsx:108-121,186,189` (`570` LOC), `v2/packages/bridge-types/src/generated/FightPlaybackView.ts`
- **Verified Root Cause & Proof:**
  - `FightScreen.tsx:186` invokes `createLiveCombatSfxMixer(handle.sfxRecipes)` without `{ isTribulation }`, and `:189` invokes `updateAudioShellContext({ inFight: true })` without `inTribulation`. `FightPlaybackView.ts` has no `is_tribulation` field, though `vfx_timeline.ts:246` already detects tribulation fights from playback rows/boss ID.
- **Root-Cause Fix Spec (7B):**
  - Extract a pure `isTribulationPlayback(view: FightPlaybackView): boolean` helper (reusing `vfx_timeline.ts:246` logic, or add `is_tribulation: boolean` to Rust `FightPlaybackView` + regenerate `bridge-types` in coordination with `RC07-P0-02`).
  - Inside `applyPlayback()` (`FightScreen.tsx:108-121`), compute `const isTrib = isTribulationPlayback(liveFight);`, call `updateAudioShellContext({ inFight: true, inTribulation: isTrib })`, and warm `TRIBULATION_OPENING_STEMS` via the bounded `RC07-P1-18` path (keeping `FightScreen.tsx <= 585` LOC).

---

## P2 Root Causes

### RC07-P2-01 [7A Map] — World-Scaled Traveler Rings Balloon to `240–383 px` & Player Portrait Medallion Stalls on Stale DOM Scrape
- **Merged Sources (3):** `R4_N15:P2-2` *(primary)*, `R4_C01:P2-04`, `R4_H15:P3-6` *(2 duplicates merged)*
- **Exact Locations:** `v2/apps/web/src/render/map/map_markers.ts:207,258,289,339-356`, `v2/apps/web/src/render/map/map_shaders.ts:74-93`
- **Verified Root Cause:** Traveler quads scale in world tiles (`halfSize = 0.15` = `6.0..9.57` tiles diameter -> `240–383 px` at `40 px/tile` vs `14 px` picker radius). `trySyncPlayerPortrait()` scrapes `[data-testid="player-portrait-dock"] img` from inside `render/map/` and stops running once `loadedPortraitUrl !== null`, freezing the old character's portrait after save-load/succession.
- **Root-Cause Fix Spec (7A):** Pass `uPxPerTile` and `uWorldScale` into `MARKER_VERT` (`map_shaders.ts:74-93`) to clamp traveler rings to screen-constant `18–26 px` diameter. Remove the DOM query from `map_markers.ts:339-346` and accept `playerPortraitUrl: string | null` explicitly through `MapScene` / `updateBeacons()`, reloading whenever the URL changes.

### RC07-P2-02 [7A Map] — Fading `great_sect` & Higher-Priority `region` Labels Occlude Zoomed Nameplates; Missing Fade & `14/13/12` Hierarchy
- **Merged Sources (2):** `R4_N15:P2-3` *(primary)*, `R4_H15:P2-4` *(1 duplicate merged)*
- **Exact Locations:** `v2/apps/web/src/render/map/map_labels.ts:269,478-537` (`592` LOC — **near 600 cap!**), `v2/apps/web/src/ui/hud/MapFloatingLabels.tsx:31,47,65,101`
- **Verified Root Cause:** Fading `great_sect` rects remain in `placed` up to `9.59 px/tile` and `region` priority (`120..160`) outranks `alwaysShow` (`110`), hiding zoomed seat nameplates (`8.1..9.6`). `region` and `seat` omit fade `opacity`, and all seat labels render flat `11 px` instead of v1 `14/13/12` (`map_view.gd:1147,1759-1763,2133-2206`).
- **Root-Cause Fix Spec (7A):** Extract layout/collision helpers into a new file `v2/apps/web/src/render/map/map_label_layout.ts` (`<= 200` LOC, bringing `map_labels.ts` down to `~450` LOC!). Separate `headerPlaced` (`great_sect`/`region`) from `seatPlaced` (`seat`), emit v1 fade opacity for `region` (`smoothstep(5.0,5.8)* (1-smoothstep(6.6,9.6)) * 0.94`) and near `seat` (`smoothstep(8.04,8.76)`), restore `14/13/12 px` tier sizing, and remove dead default `fontSize` keys in `MapFloatingLabels.tsx`.

### RC07-P2-03 [7A Map] — `ELEM_ATLAS_FRAG` Linear-Space Luma Clip & Un-Gated Mist/Cranes at Continent Overview
- **Merged Sources (2):** `R4_C01:P2-02` *(primary)*, `R4_H15:P2-2` *(1 duplicate merged)*
- **Exact Locations:** `v2/apps/web/src/render/map/map_essence_weave_shader.ts:199-226,264-265`, `v2/apps/web/src/render/map/map_alive_layer.ts:258-296,372`
- **Verified Root Cause:** `ELEM_ATLAS_FRAG` runs sRGB `smoothstep(0.06, 0.65, lum)` on linear `SRGBColorSpace` RGB (clipping soft filaments where sRGB `0.30` becomes linear `0.071`). Meanwhile mist (`uOpacity` peaking at `0.095` when zoomed out) and cranes (`birdScale` up to `2.2×`) lack zoom-gating.
- **Root-Cause Fix Spec (7A):** Sample `elemAtlas` with `THREE.NoColorSpace` (or apply `linToSrgb` before luma key in `ELEM_ATLAS_FRAG`, matching `ESSENCE_WEAVE_FRAG`). Cap mist opacity to v1 `0.05..0.07` and smoothly zoom-gate mist/cranes (`smoothstep(4.0, 8.5, pxPerTile)` for cranes; gentle overview attenuation for mist).

### RC07-P2-04 [7A Map] — Missing v1 `AliveLayer` Chimney Smoke, Arrival/Season Ripples & World-State Landmark Rings
- **Merged Sources (1):** `R4_C01:P2-01`
- **Exact Locations:** `v2/apps/web/src/render/map/map_alive_layer.ts` vs v1 `src/ui/map/alive_layer.gd`
- **Verified Root Cause:** `MapAliveLayer` wires qi ribbons, mist, sparkles, cranes, and elemental sprites, but omits v1's pooled settlement chimney smoke, transient travel/season ripples, and pulsing Great Project / War / Calamity rings.
- **Root-Cause Fix Spec (7A):** Author a dedicated leaf helper `v2/apps/web/src/render/map/map_alive_accents.ts` (`<= 240` LOC, keeping `map_alive_layer.ts <= 440` LOC) implementing pooled instanced smoke plumes, arrival/season ripples, and world-state rings respecting `reducedMotion` and zoom gating.

### RC07-P2-05 [7A Map] — `TERRAIN_FRAG` Linear-Space Overlay Blends, `sect_realms` Relief Multiply, `pow(2.2)` Approx & `540x360` Bathymetry
- **Merged Sources (2):** `R4_C01:P2-03` *(primary)*, `R4_H15:P2-8` *(1 duplicate merged; its `MapContextMenu.tsx` zh clause is covered in `RC07-P2-08`)*
- **Exact Locations:** `v2/apps/web/src/render/map/map_terrain_shader.ts:72-78,313-315,372-408`, `v2/apps/web/src/render/map/map_palettes.ts:151`, `v2/apps/web/src/render/map/map_binary_data.ts:307`
- **Verified Root Cause:** `uRoadOverlay`, `uDangerOverlay`, hover/select, and `coastInk` blend in linear space instead of v1 sRGB; `sect_realms` sets `reliefStrength: 0.14` (v1 `canvas_map_terrain.gdshader:131,158` skips relief on painted land); `srgbToLin`/`linToSrgb` use `pow(2.2)` approx; `uElevSignedTex` is `540x360` vs v1 `2160x1440`.
- **Root-Cause Fix Spec (7A):** Wrap `uRoadOverlay`, `uDangerOverlay`, hover/select, and `coastInk` in exact piecewise sRGB `srgbToLin`/`linToSrgb` helpers in `map_terrain_shader.ts`, set `reliefStrength: 0.0` on `sect_realms` in `map_palettes.ts:151`, and document (or optionally promote if VRAM permits) `540x360` bathymetry resolution.

### RC07-P2-06 [7A Map/Rust] — `build_traveler_clusters` Omits v1 Priority Caps (`32/40/40`), Truncating Eastern/Southern Clusters Past `512`
- **Merged Sources (1):** `R4_H15:P2-6`
- **Exact Locations:** `v2/crates/sim-session/src/host_views.rs:357-452`, `v2/apps/web/src/render/map/map_markers.ts:21,277`
- **Verified Root Cause:** v1 `map_view.gd:162-164` caps clusters by priority (`32` watched, `40` arc_leads, `40` elites). v2 sorts purely by `(tile[0], tile[1])`, silently dropping eastern/southern travelers past `MAX_TRAVELER_INSTANCES = 512`.
- **Root-Cause Fix Spec (7A):** Rank clusters in `host_views.rs:357-452` by `(has_watched desc, has_arc_lead desc, max_realm desc, count desc)` and enforce v1 caps (`32` watched, `40` arc_leads, `40` elites; total `<= 512`).

### RC07-P2-07 [7A Map UI] — `MapBottomBar.tsx` Pinned Mode Labels Misalign With Underlying 9 Lens IDs
- **Merged Sources (1):** `R4_H15:P2-3`
- **Exact Location:** `v2/apps/web/src/ui/hud/MapBottomBar.tsx:113-166`
- **Verified Root Cause:** `"Terrain"` triggers `sect_realms` (not `geography`), `"Seats & Cities"` triggers `great_projects`, `"Dev"` triggers `tax_base`, `"War"` triggers `danger_beasts`, and `diplomatic` has no pinned label alignment.
- **Root-Cause Fix Spec (7A):** Align pinned button labels, tooltips, and icons in `MapBottomBar.tsx:113-166` directly with the canonical lens IDs (`Sect Realms`, `Great Projects`, `Tax Base / Prosperity`, `Trade`, `Danger`, `Diplomatic`/`Geography`) using the `l10n` keys from `RC07-P1-11`.

### RC07-P2-08 [7A Map UI] — `MapContextMenu.tsx` Missing `9` `zh_CN` Args, Hardcoded `aria-label`s, & Missing Coord/Qi Row + Right-Click Re-Target
- **Merged Sources (2):** `R4_C01:P2-07` *(primary)*, `R4_C01:P2-08` *(1 duplicate merged; also subsumes `R4_H15:P2-8`'s `MapContextMenu.tsx` zh clause)*
- **Exact Locations:** `v2/apps/web/src/ui/overlays/MapContextMenu.tsx:148,171,266-367`, `v2/apps/web/src/ui/hud/MapBottomBar.tsx:259,270,281`
- **Verified Root Cause:** 9 `uiText` calls in `MapContextMenu.tsx` (`:148,171,266,284,289,297,302,350,367`) omit the 4th `zh_CN` string; `MapContextMenu.tsx:272` (`"Close"`) and `MapBottomBar.tsx:259,270,281` (`"Zoom out"`, `"Zoom in"`, `"Reset camera"`) hardcode English `aria-label`s; tile coordinate/qi metadata row and right-click-outside reopen from v1 `map_context_menu.gd` are omitted.
- **Root-Cause Fix Spec (7A):** Supply all 9 `zh_CN` strings in `MapContextMenu.tsx`, localize all 4 `aria-label` attributes, render a compact tile `(x, y)` + qi summary header row, and allow right-clicking outside the menu to re-target at the new cursor tile.

### RC07-P2-09 [7A Map + 7B DaoDo/Audio] — `39` Banned TypeScript Non-Null Assertions (`!`) Across `9` Files
- **Merged Sources (1):** `R4_C01:P2-09`
- **Exact Locations (39 tokens across 37 lines, verified via AST-stripped scan):**
  - **7A Map (14 tokens):** `map_border_lines.ts` (`5`: `:92-93,95-96,123`), `map_labels.ts` (`5` on 3 lines: `:446,492,499`), `map_alive_layer.ts` (`1`: `:282`), `map_binary_data.ts` (`1`: `:383`), `map_geometry.ts` (`1`: `:98`), `map_stream_ribbons.ts` (`1`: `:160`).
  - **7B DaoDo/Audio (25 tokens):** `halo_mesh.ts` (`16`: `:359-362,365-368,384,485,494,496-500`), `vortex_mesh.ts` (`8`: `:208-213,218-219`), `gain_schedule.ts` (`1`: `:48`).
- **Root-Cause Fix Spec (split cleanly: 7A owns the 6 Map files; 7B owns the 3 DaoDo/Audio files):**
  - Replace all `mat.uniforms[key]!.value = ...` with a typed `setUniform<T>(mat, key, value)` helper (`if (u !== undefined) u.value = value;`).
  - Replace `param.cancelAndHoldAtTime!(now)` in `gain_schedule.ts:48` with `const hold = param.cancelAndHoldAtTime; if (typeof hold === "function") hold.call(param, now);`.
  - Replace array/map lookup `!` in Map files with explicit `undefined` guards.

### RC07-P2-10 [7B Fight] — Latent Black-Box Hazard: `prop_phubao_channel_seal.webp` (Alpha-Less `RGB`) Wired to `NormalBlending` `vfx_prop_burn`
- **Merged Sources (3):** `R4_C01:P1-01` *(primary — calibrated to P2 because 0 recipes reference it today)*, `R4_N16:P2-7`, `R4_H16:P3-1` *(2 duplicates merged)*
- **Exact Locations:** `v2/apps/web/src/render/fight/archetypes.ts:100`, `v2/apps/web/src/render/fight/fight_mesh_bank.ts:329-330`, `v2/apps/web/src/render/fight/shaders/strokes_and_proj.ts:379-429,438`
- **Verified Root Cause & Proof:** PIL audit confirms `prop_phubao_channel_seal.webp` (`256x384`) is the lone alpha-less `RGB` file among 27 `assets/vfx/props/*.webp` (`0` current refs in `vfx_recipes.json`). v1 `fight_vfx_layer.gd:49,11177` renders it with `BLEND_MODE_ADD`, never `vfx_prop_burn` (`NormalBlending`).
- **Root-Cause Fix Spec (7B):** Remove `"prop_phubao_channel_seal"` from `PROP_TEXTURE_PATHS` (routing it onto an additive channel-seal path matching v1) OR add a `uBlackKey` uniform to `VFX_PROP_BURN_FRAG` enabled whenever the prop is `prop_phubao_channel_seal` (and/or re-export RGBA).

### RC07-P2-11 [7B Fight] — Companion Sprite Resolver Falls Back to Random Hash & Omits Element Tint
- **Merged Sources (2):** `R4_N16:P2-6` *(primary)*, `R4_C01:P2-05` *(1 duplicate merged)*
- **Exact Locations:** `v2/apps/web/src/render/fight/persistent_layer.ts:100-108`, `v2/apps/web/src/render/fight/fight_scene_layers.ts:298-311`
- **Verified Root Cause:** `resolveCompanionUrl` checks only exact keys (`crane_gale`, etc.), falling back to `charCodeSum % 8` on real sim companion IDs (`beast:bach_ho_vuong`, `colony:thiet_khai`, etc.) instead of v1's keyword classifier (`fight_vfx_layer.gd:11049`). `applyStatusAurasAndCompanion` also never applies `setSpriteTint(bank.companionMat, ...)` (`fight_vfx_layer.gd:15129,15146`).
- **Root-Cause Fix Spec (7B):** Port v1's Vietnamese/English keyword classifier (mirroring `COMPANION_ALIAS_PAIRS` in `audio/combat_cues.ts:239`) into `resolveCompanionUrl`, and pass the companion's element color to `setSpriteTint(bank.companionMat, ...)` in `fight_scene_layers.ts:306`.

### RC07-P2-12 [7B Fight] — `clearVfxImageCache()` Evicts Immutable Parsed Recipe JSON Caches on Every Fight Mount/Unmount
- **Merged Sources (1):** `R4_C01:P2-06`
- **Exact Locations:** `v2/apps/web/src/render/fight/vfx_recipes_loader.ts:321-325`, `v2/apps/web/src/render/fight/fight_scene.ts:132,291`
- **Verified Root Cause:** Calling `clearVfxImageCache()` on every Fight mount/unmount nulls `vfxRecipesPromise` and `sfxRecipesPromise`, forcing redundant fetch + JSON parse of static manifests every combat.
- **Root-Cause Fix Spec (7B):** Clear only `imageCache` and `imageRetryAtMs` inside `clearVfxImageCache()`, and expose a separate test-only `clearVfxRecipeCaches()`.

### RC07-P2-13 [7B DaoDo] — `di-sheet-0.webp` Non-Integer Scale (`2048/4032 = 0.50794`) + Lanczos `"high"` Bakes Cross-Tile Bleed
- **Merged Sources (1):** `R4_N16:P2-5`
- **Exact Locations:** `v2/apps/web/src/render/dao_do/medallion_atlas.ts:316-326,425`, `v2/apps/web/src/render/dao_do/medallion_tables.ts:10-11`
- **Verified Root Cause:** `di-sheet-0.webp` (`2048x4032`, 359 zero-gutter tiles of `128/144/208/224 px`) downsamples to `1040x2048` (`ratio = 0.50794`) with Lanczos `"high"`, placing every tile seam on fractional texels (`65.016`, `73.143`, `105.651`, `113.778`) and baking ringing bleed across adjacent icons.
- **Root-Cause Fix Spec (7B):** When `max(w, h) > maxSidePx` in `decodeBitmap` (`medallion_atlas.ts:318`), snap the scale factor to an exact power-of-two reciprocal (`0.5` -> `1024x2016` for `di-sheet-0`, mapping `128/144/208/224` cleanly to integer `64/72/104/112` tiles) and use `resizeQuality: "medium"` (2×2 box/bilinear, zero ringing).

### RC07-P2-14 [7B Audio] — Crossfade Timers Use Raw `setTimeout` (Ignore Pause) & `PauseableTimeout` Uses Wall-Clock `Date.now()`
- **Merged Sources (3):** `R4_C01:P1-06` *(primary — calibrated to P2 narrow pause-mid-crossfade window)*, `R4_H16:P2-4`, `R4_N16:P3-6` *(2 duplicates merged)*
- **Exact Locations:** `v2/apps/web/src/audio/music_director.ts:108,433-444` (`576` LOC), `v2/apps/web/src/audio/ambience_director.ts:260-265,297-302`, `v2/apps/web/src/audio/music_timers.ts:34-40,68-70`
- **Verified Root Cause:** `music_director.ts` `fadeTimer` and `ambience_director.ts` `fadeOutTimer` still use raw `setTimeout`, firing `outgoing.stop()` while paused. `PauseableTimeout` reads wall-clock `Date.now()`, making timers vulnerable to NTP/DST jumps.
- **Root-Cause Fix Spec (7B):** Convert `fadeTimer` and `fadeOutTimer` to `PauseableTimeout` instances paused/resumed in `setPaused()`, and switch `PauseableTimeout` (`music_timers.ts`) to monotonic `typeof performance !== "undefined" ? performance.now() : Date.now()`.

### RC07-P2-15 [7B Audio] — Breakthrough Stinger Aborted on Re-Eval, Aliased Events Dropped, & Missing Post-Tribulation Calm Track
- **Merged Sources (2):** `R4_N16:P2-1` *(primary)*, `R4_H16:P2-3` *(1 duplicate merged)*
- **Exact Locations:** `v2/apps/web/src/audio/music_director.ts:185-191,304-306`, `v2/apps/web/src/audio/audio_runtime.ts:344-348,371-378` (`575` LOC), `v2/apps/web/src/audio/ui_cues.ts:133-169`, `v2/apps/web/src/ui/windows/tribulation/route.tsx:148`
- **Verified Root Cause & v1 Parity Proof:**
  1. `evaluateContextInternal` (`music_director.ts:189`) clears `stingerActive` on repeated re-evals while `inTribulation` remains true (and on `setPaused(false)`).
  2. `AudioRuntime.playUi`/`playSfx` (`:344-348,371-378`) do not normalize aliases via `resolveUiCueId`/`resolveGameSfxId`, silently dropping aliased DOM cues (`"confirm"`, `"breakthrough"`, `"turn_end"`, `"trade"`).
  3. `tribulation/route.tsx:148` plays `"tribulation_pass"` without firing `"dawn_of_a_new_realm"` stinger or v1's post-tribulation calm track `"after_the_tribulation_rain"` (`map_screen.gd:12652,12797`).
- **Root-Cause Fix Spec (7B):**
  1. Normalize `cueId` via `resolveUiCueId`/`resolveGameSfxId` at entry of `AudioRuntime.playUi` and `AudioRuntime.playSfx`.
  2. In `music_director.ts:189`, clear `stingerActive` only on an actual *transition into* `inMenu`/`inFight`/`inTribulation` (compare against `prevCtx`), preserving active stingers across same-screen re-evals and pause/resume.
  3. On resolved `"tribulation_pass"`, trigger `"dawn_of_a_new_realm"` stinger followed by `"after_the_tribulation_rain"` (or route via `tribulationSurvived` context flag) matching v1.

### RC07-P2-16 [7B Audio] — Exponential `setTargetAtTime` Ducking Tracked as Linear `GainRamp` + `setValueAtTime` Overwrites Exact `cancelAndHoldAtTime`
- **Merged Sources (2):** `R4_N16:P2-2` *(primary)*, `R4_H16:P3-3` *(1 duplicate merged)*
- **Exact Locations:** `v2/apps/web/src/audio/gain_schedule.ts:12-65`, `v2/apps/web/src/audio/audio_engine.ts:380-396,540-548` (`576` LOC), `v2/apps/web/src/audio/stream_deck.ts:200`
- **Verified Root Cause:** Exponential `setTargetAtTime` moves `63.2%` by `dur/3`, while linear `gainRampAt` reports `33.3%` (~30% error). Passing that inaccurate estimate as `currentGain` into `scheduleGainTarget` (`gain_schedule.ts:52-53`) overwrites the exact value frozen by `cancelAndHoldAtTime(now)`, causing audible clicks on rapid duck/unduck toggles. Pre-graph `stream_deck.ts:200` also clamps `el.volume <= 1`.
- **Root-Cause Fix Spec (7B):** Add `readonly mode?: "linear" | "target"` to `GainRamp` and evaluate `to + (from - to) * Math.exp(-(nowSec - startSec) / Math.max(0.001, (endSec - startSec) / 3))` for `"target"`. In `scheduleGainTarget` (`gain_schedule.ts:48-55`), only call `param.setValueAtTime(currentGain, now)` in the fallback branch when `cancelAndHoldAtTime` is absent (never overwriting a successful `cancelAndHoldAtTime`).

### RC07-P2-17 [7B Audio] — `CombatSfxMixer.fireLayer` Discards `VoicePool.acquire()` Return Value, Bypassing `COMBAT_VOICE_CAP = 6`
- **Merged Sources (1):** `R4_N16:P2-3`
- **Exact Location:** `v2/apps/web/src/audio/sfx_mixer.ts:441-468` (compare proper check in `cue_router.ts:215-229`)
- **Verified Root Cause:** `fireLayer` ignores `this.voices.acquire(...) === -1`, spawning unbounded Web Audio `AudioBufferSourceNode` voices during multi-hit AoE bursts.
- **Root-Cause Fix Spec (7B):** Capture `const slot = this.voices.acquire(...)`; return early (skipping both immediate `play()` and async `loader` playback) when `slot < 0`. Add a unit test verifying at most 6 concurrent voices fire when 12 equal-priority hits arrive simultaneously.

### RC07-P2-18 [7B Audio] — Ward SFX Precedence Inverted vs v1 Makes All Material-Matched Ward Stems Dead Code
- **Merged Sources (1):** `R4_N16:P2-4`
- **Exact Locations:** `v2/apps/web/src/audio/combat_cues.ts:172-200` (`563` LOC), `assets/data/sfx_recipes.json`
- **Verified Root Cause:** Empirical JSON audit confirms **`57/57`** authored wards in `sfx_recipes.json` have non-empty `raise_stem` and `shatter_stem`. Because `combat_cues.ts:200` checks `recipeStem` before `materialStem` (inverted vs v1 `combat_sfx_mixer.gd:251-253`), the entire `materialStem` classifier (`:172-190`) is unreachable dead code.
- **Root-Cause Fix Spec (7B):** Restore v1 precedence at `combat_cues.ts:200`: `const stem = materialStem || (recipeStem && recipeStem.length > 0 ? recipeStem : fallbackStem);` and add a unit test covering a bell/frost/seal ward defined in `sfx_recipes.json`.

### RC07-P2-19 [7B Audio / DaoDo] — Dao Do Missing Allocation/Respec SFX Handlers & Fragile `routeIds` Fallback
- **Merged Sources (1):** `R4_H16:P2-2`
- **Exact Locations:** `v2/apps/web/src/ui/windows/dao_do/DaoDoScreen.tsx:386,435,442,550-551,573-574` (`592` LOC — **near 600 cap!**), `v2/apps/web/src/render/dao_do/dao_scene.ts:44-48,112` (`546` LOC), `v2/apps/web/src/audio/dao_do_cues.ts`
- **Verified Root Cause:** `triggerAwakening(lastId)` omits `plan` as `allocatedIds`; `dao_choose_start`, `side_tree_apply`, `side_tree_unallocate`, `way_unallocate`, and repeat `way_apply` play no SFX vs v1 `audio_cue_router.gd:1048-1068` (all 5 flat `.ogg` files exist on disk).
- **Root-Cause Fix Spec (7B):** Add compact dispatcher helpers in `v2/apps/web/src/audio/dao_do_cues.ts` (`playDaoActionCue(action)`), pass `plan` into `triggerAwakening(lastId, plan)` at `DaoDoScreen.tsx:442`, and invoke the 1-line cue helper on the 5 missing handlers (keeping `DaoDoScreen.tsx <= 598` LOC, or extract `dao_do_actions.ts` if needed).

---

## P3 Root Causes

### RC07-P3-01 [7A Map UI] — `MapLensPopover` & `MapBottomBar` Raw `===` Fails to Highlight Alias Lens IDs
- **Merged Sources (1):** `R4_N15:P3-1`
- **Exact Locations:** `v2/apps/web/src/ui/hud/MapLensPopover.tsx:229`, `v2/apps/web/src/ui/hud/MapBottomBar.tsx:220,222`
- **Fix Spec (7A):** Import pure `normalizeLensId` from `../../render/map/map_palettes.js` and compare `normalizeLensId(activeLens) === opt.id` (and `item.id` in `MapBottomBar`).

### RC07-P3-02 [7A Map] — `getAliveStats()` Reports Stale Zoomed-In Counts After Zoom-Out Below `13.5 px/tile`
- **Merged Sources (1):** `R4_N15:P3-3`
- **Exact Locations:** `v2/apps/web/src/render/map/map_stream_ribbons.ts:116-135`, `v2/apps/web/src/render/map/map_alive_layer.ts:307-316`
- **Fix Spec (7A):** Gate `MapStreamRibbons.count` on `this.mesh.visible ? this.plans.length : 0` and gate `sparkleCount`/`elementSpriteCount` in `MapAliveLayer.stats()` on each mesh's `.visible`.

### RC07-P3-03 [7A Map] — In-Progress Great Projects on Villages/Mines Unlabelled & `geography` Lens Uses Dark-Choropleth Label Polarity
- **Merged Sources (1):** `R4_N15:P3-4`
- **Exact Locations:** `v2/apps/web/src/render/map/map_labels.ts:278-281,505`, `v2/apps/web/src/render/map/map_scene.ts:582`
- **Fix Spec (7A):** Label any place with `hasProject` from `Math.min(revealPx, 6.6)` regardless of `allNames` (in `map_label_layout.ts` / `map_labels.ts`), and change `map_scene.ts:582` to `analyticalLens: lens !== "sect_realms" && lens !== "geography"`.

### RC07-P3-04 [7A Map] — `river.bin` 2×2 Max-Pool Dilates River Area `1.22×` (`0.532% -> 0.651%`) & `relief.bin` 4×4 Softens Hillshade
- **Merged Sources (1):** `R4_H15:P2-1` *(calibrated to P3: intentional 8.9 MiB VRAM tradeoff, minor visual dilation)*
- **Exact Locations:** `v2/apps/web/src/render/map/map_binary_data.ts:26-29,265-295`, `v2/apps/web/src/render/map/map_terrain_shader.ts:348`
- **Fix Spec (7A):** Tighten `river_cut` in `map_terrain_shader.ts:348` from `0.38..0.56` to `0.42..0.58` to offset max-pool dilation while preserving the 8.90 MiB VRAM savings.

### RC07-P3-05 [7A Map] — `map_half_float.ts` Half-Away-From-Zero Ties & `NaN -> +Inf`
- **Merged Sources (1):** `R4_H15:P2-5` *(calibrated to P3: visually negligible 0.5-ULP tie diffs; `NaN` already guarded by callers)*
- **Exact Location:** `v2/apps/web/src/render/map/map_half_float.ts:10-26`
- **Fix Spec (7A):** Return `0x7e00` for `Number.isNaN(v)` and implement IEEE-754 round-to-nearest-even (`mant + 0x00000fff + ((mant >> 13) & 1)`).

### RC07-P3-06 [7A Map] — Misnamed Biome Constant `BIOME_ICE = 17` (`17` Is `lake`, `15` Is `glacier`)
- **Merged Sources (1):** `R4_H15:P3-2`
- **Exact Location:** `v2/apps/web/src/render/map/map_qi_fields.ts:10`
- **Fix Spec (7A):** Rename `BIOME_ICE` -> `BIOME_LAKE` (`17`) across `map_qi_fields.ts` (zero behavior change).

### RC07-P3-07 [7A Map] — Ribbon Shader Redundant `fract()` ALU & Unbounded `uWaveTime` fp32 Drift
- **Merged Sources (1):** `R4_H15:P3-4`
- **Exact Locations:** `v2/apps/web/src/render/map/map_essence_weave_shader.ts:111-125`, `v2/apps/web/src/render/map/map_stream_ribbons.ts:126`
- **Fix Spec (7A):** Wrap `uWaveTime` periodically (e.g., `animTime % 10000`) to prevent long-session fp32 phase drift, and optionally remove redundant `fract()` on non-mipmapped `RepeatWrapping` UVs.

### RC07-P3-08 [7B Fight] — Runtime Circular Value Import Between `fight_mesh_bank.ts` and `vfx_timeline.ts`
- **Merged Sources (1):** `R4_N16:P3-1`
- **Exact Locations:** `v2/apps/web/src/render/fight/fight_mesh_bank.ts:13,16`, `v2/apps/web/src/render/fight/vfx_timeline.ts:58`
- **Fix Spec (7B):** Move `DUEL_HALF_X`, `DUEL_HALF_Y`, and `BOLT_POOL_SIZE` into a leaf `v2/apps/web/src/render/fight/fight_constants.ts` (`<= 30` LOC) imported by both modules.

### RC07-P3-09 [7B Fight] — `chooseStageRow` Truncates `12` Trailing-Beat Recipes & Mode-2 Backdrop Wash / Vignette RGB Drift
- **Merged Sources (3):** `R4_N16:P3-2` *(primary)*, `R4_H16:P3-2`, `R4_C01:P3-04` *(2 duplicates merged)*
- **Exact Locations:** `v2/apps/web/src/render/fight/vfx_timeline.ts:194`, `v2/apps/web/src/render/fight/shaders/backdrop_and_ui.ts:95-98`, `v2/apps/web/src/render/fight/palette.ts:37`
- **Verified Proof:** `12` recipes in `assets/data/vfx_recipes.json` have a beat with `delay_ms + duration_ms > recipe.duration_ms`; Mode-2 wash (`0.145/0.106/0.082 -> 0.212/0.149/0.106`) is +42% brighter than v1 `duel_scroll_backdrop.gdshader:89-90` (`0.102/0.078/0.063 -> 0.149/0.106/0.078`); vignette uses `[0.082, 0.051, 0.035]` vs v1 `[0.071, 0.043, 0.027]`.
- **Fix Spec (7B):** Compute effective recipe duration as `Math.max(beatDurationMs(recipe?.duration_ms), maxBeatEndMs(recipe))` in `vfx_timeline.ts:194`, and restore v1's exact Mode-2 wash & vignette RGB constants in `backdrop_and_ui.ts:95-98` / `palette.ts:37`.

### RC07-P3-10 [7B Fight / DaoDo] — Scrub-Shake Non-Deterministic Clock & `pow(2.2)` Gamma Approximations
- **Merged Sources (1):** `R4_H16:P3-4`
- **Exact Locations:** `v2/apps/web/src/render/fight/vfx_timeline.ts:373-374`, `v2/apps/web/src/render/fight/fight_scene.ts:392`, `v2/apps/web/src/render/dao_do/{node_mesh.ts:215, halo_mesh.ts:180, vortex_mesh.ts:73}`
- **Fix Spec (7B):** Drive impact shake `sin`/`cos` from `tMs / 1000` (deterministic during playback/scrubbing) and optionally upgrade `pow(x, 2.2)` in Dao Do shaders to exact piecewise sRGB `toLin`.

### RC07-P3-11 [7B DaoDo] — `node_mesh.ts` `maxGrad = tileSpan * 0.03125` Caps Minification at Mip 1
- **Merged Sources (1):** `R4_N16:P3-3`
- **Exact Location:** `v2/apps/web/src/render/dao_do/node_mesh.ts:148-151`
- **Fix Spec (7B):** After landing `RC07-P2-13` (exact `0.5` integer tile grid on `di-sheet-0`), relax `maxGrad` to `tileSpan * 0.125` (mip `3` on `64 px` tiles) to remove medium-zoom brushwork shimmer.

### RC07-P3-12 [7B DaoDo] — `vortex_mesh.ts` Non-Linearized Fallback Ring Color & Clamped `uGain` (`0.90 * 1.18 = 1.062`)
- **Merged Sources (1):** `R4_N16:P3-4`
- **Exact Location:** `v2/apps/web/src/render/dao_do/vortex_mesh.ts:65,72,158`
- **Fix Spec (7B):** Linearize fallback ring base color (`pow(vec3(0.42, 0.52, 0.72), vec3(2.2))`) at `:65`, and factor `pow(max(uGain, 0.0), 2.2)` outside the `[0, 1]` clamp on `uAlpha * zoomFade * edgeMask` at `:72`.

### RC07-P3-13 [7B DaoDo] — `sky_shader.ts` Omits `5` Minor v1 Astrolabe & Chaos-Well Procedural Terms
- **Merged Sources (1):** `R4_C01:P3-02`
- **Exact Location:** `v2/apps/web/src/render/dao_do/sky_shader.ts:152-200` vs v1 `src/ui/dao_do/dao_do_sky.gdshader:162-221`
- **Fix Spec (7B):** Port v1's `ink_turb`, `mist_ring`, `star_veil` dimming, `arc24` (24 minor Bagua ticks), and `arc60` (60 fine degree ticks) into `sky_shader.ts`.

### RC07-P3-14 [7B DaoDo] — `dao_scene.ts` Leaves Awakening Pulse Running When `reducedMotion` Flips `true`
- **Merged Sources (1):** `R4_C01:P3-03`
- **Exact Location:** `v2/apps/web/src/render/dao_do/dao_scene.ts:192-206`
- **Fix Spec (7B):** Add `if (overlay.reducedMotion) this.stopAwakeningPulse();` inside `setStateOverlay()`.

### RC07-P3-15 [7B FX] — Non-Combat FX `MAX_ACTIVE_FX` Eviction Omits `refreshBackdrop()`
- **Merged Sources (1):** `R4_N16:P3-5`
- **Exact Location:** `v2/apps/web/src/render/fx/non_combat_fx.ts:260-269,297-298`
- **Fix Spec (7B):** Track `evictedBackdrop` inside the ring-buffer eviction loop (`:260-269`) and invoke `this.refreshBackdrop()` when `evictedBackdrop || spec.persistentBackdrop !== "none"`.

### RC07-P3-16 [7B Audio UI] — `MusicPlayerWidget.tsx` Unicode/Emoji Glyphs & Optional `title_zh` Track Support
- **Merged Sources (1):** `R4_C01:P3-05`
- **Exact Locations:** `v2/apps/web/src/audio/music_director.ts:135-140`, `v2/apps/web/src/audio/MusicPlayerWidget.tsx:212,232,241,254,265`
- **Fix Spec (7B):** Replace emoji/Unicode glyphs (`♪`, `▶`, `❚❚`, `⏭`, `🔇`, `🔊`, `▴`, `▾`) with inline Rosewood `<svg>` icons (zero raw `#hex`, `currentColor`) and add optional `title_zh?: string` handling in `displayTrackTitle`.

### RC07-P3-17 [7B Audio] — `MusicDirector` & `AmbienceDirector` Default RNG Uses `Math.random` Instead of `createPrivateRng()`
- **Merged Sources (1):** `R4_C01:P3-06`
- **Exact Locations:** `v2/apps/web/src/audio/ambience_director.ts:123`, `v2/apps/web/src/audio/music_director.ts:113`
- **Fix Spec (7B):** Default both constructors to `options.rng ?? createPrivateRng()` from `audio_types.ts`.

---

## Sub-Lane Split (7A Map / 7B Fight+DaoDo+FX+Audio)

`7A` and `7B` have **100% disjoint writable file ownership** so both lanes can execute in parallel, with **one explicit serial barrier** (`@ttd/bridge-types` rebuild) if `7B` adds `is_tribulation` to Rust `FightPlaybackView`.

### Sub-Lane `7A` — Campaign Map WebGL, Map UI, Map Rust Views & Bridge Types
- **Root Causes Owned (`27` pure `7A` + `7A` slice of shared `RC07-P2-09`):**
  - **P0 (`1`):** `RC07-P0-02`
  - **P1 (`11`):** `RC07-P1-01` .. `RC07-P1-11`
  - **P2 (`8` + `7A` slice of `P2-09`):** `RC07-P2-01` .. `RC07-P2-08`, `RC07-P2-09` *(6 Map files)*
  - **P3 (`7`):** `RC07-P3-01` .. `RC07-P3-07`
- **Writable Paths (disjoint from `7B`):**
  - `v2/apps/web/src/render/webgl_host.ts`, `v2/apps/web/src/render/spike_scene.ts`
  - `v2/apps/web/src/render/map/**` *(new helpers: `map_label_layout.ts`, `map_alive_accents.ts`)*
  - `v2/apps/web/src/ui/hud/{MapFloatingLabels,MapLensPopover,MapBottomBar}.tsx`
  - `v2/apps/web/src/ui/overlays/MapContextMenu.tsx`
  - `v2/apps/web/src/ui/shell/shell_host_helpers.ts`, `v2/apps/web/src/App.tsx` *(TravelerScope cycle only)*
  - `v2/crates/sim-session/src/host_views.rs` *(traveler caps & province lens metrics)*
  - `v2/packages/bridge-types/**` *(build `dist/`)*
  - `assets/l10n/ui/{en,vi}.po` *(NEVER touch `zh_CN.po`)*
- **LOC Guardrails (`<= 600` LOC):**
  - `map_labels.ts` (`592` LOC) -> **must** extract `map_label_layout.ts` (`~200` LOC) for `RC07-P2-02` / `RC07-P3-03`.
  - `map_scene.ts` (`588` LOC) -> keep edits to `<= 6` lines (delegate lens/portrait helpers to `map_palettes.ts` / `map_markers.ts`).
  - `map_alive_layer.ts` -> extract `map_alive_accents.ts` for `RC07-P2-04`.
- **Recommended Execution Order:**
  1. `RC07-P0-02` (`TRAVELER_ORDER` + `bridge-types` rebuild) + `RC07-P1-10` (`WebGLHost` `antialias: false`)
  2. Interaction & picking correctness: `RC07-P1-01`, `RC07-P1-02`, `RC07-P1-03`, `RC07-P1-06`
  3. Shader, data & VRAM correctness: `RC07-P1-04`, `RC07-P1-05`, `RC07-P1-07`, `RC07-P1-08`, `RC07-P1-09`
  4. UI/l10n & P2/P3 polish: `RC07-P1-11`, `RC07-P2-01`..`09 (Map)`, `RC07-P3-01`..`07`.

### Sub-Lane `7B` — Fight VFX, Dao Do Atlases, Non-Combat FX & Audio
- **Root Causes Owned (`29` pure `7B` + `7B` slice of shared `RC07-P2-09`):**
  - **P0 (`1`):** `RC07-P0-01`
  - **P1 (`8`):** `RC07-P1-12` .. `RC07-P1-19`
  - **P2 (`10` + `7B` slice of `P2-09`):** `RC07-P2-09` *(3 DaoDo/Audio files)*, `RC07-P2-10` .. `RC07-P2-19`
  - **P3 (`10`):** `RC07-P3-08` .. `RC07-P3-17`
- **Writable Paths (disjoint from `7A`):**
  - `v2/apps/web/src/render/fx/**` *(new helper: `non_combat_fx_canvas.ts`)*
  - `v2/apps/web/src/render/fight/**` *(new leaf: `fight_constants.ts`)*
  - `v2/apps/web/src/render/dao_do/**`
  - `v2/apps/web/src/audio/**`
  - `v2/apps/web/src/ui/windows/fight/FightScreen.tsx`
  - `v2/apps/web/src/ui/windows/dao_do/DaoDoScreen.tsx`
  - `v2/apps/web/src/ui/windows/tribulation/route.tsx` *(only if `tribulation_pass` stinger hook is wired there; otherwise handle cleanly in `audio_runtime.ts` so `route.tsx` stays untouched!)*
- **LOC Guardrails (`<= 600` LOC):**
  - `DaoDoScreen.tsx` (`592` LOC) -> keep `RC07-P2-19` logic inside `audio/dao_do_cues.ts` (adds `<= 5` lines to `DaoDoScreen.tsx`).
  - `fight_scene.ts` (`584` LOC), `music_director.ts` (`576` LOC), `audio_engine.ts` (`576` LOC), `audio_runtime.ts` (`575` LOC), `FightScreen.tsx` (`570` LOC), `combat_cues.ts` (`563` LOC), `medallion_atlas.ts` (`552` LOC), `non_combat_fx.ts` (`525` LOC) -> extract `non_combat_fx_canvas.ts` (`RC07-P0-01`) and `fight_constants.ts` (`RC07-P3-08`) so every file stays comfortably `<= 590` LOC.
- **Serial Barrier Note:** Implement `RC07-P1-19` using a pure client-side `isTribulationPlayback(view)` helper (reusing `vfx_timeline.ts:246`) so `7B` needs **zero** edits to `v2/packages/bridge-types/` or Rust DTOs and can run 100% in parallel with `7A`.
- **Recommended Execution Order:**
  1. `RC07-P0-01` (Non-Combat FX split backdrop/foreground + canvas black-keying)
  2. Fight & Dao Do rendering P1s: `RC07-P1-12`, `RC07-P1-13`, `RC07-P1-14`, `RC07-P1-15`, `RC07-P1-16`
  3. Audio P1s: `RC07-P1-17`, `RC07-P1-18`, `RC07-P1-19`
  4. P2/P3 polish & hygiene: `RC07-P2-09 (DaoDo/Audio)`, `RC07-P2-10`..`19`, `RC07-P3-08`..`17`.

---

## Rejected False Positives

### Counted False Positives From the 91 Raw Findings (`5`)

| # | Source ID | Claimed Defect | Interrogation Proof (Why Rejected) |
|---|---|---|---|
| 1 | `R4_H15:P3-1` | `#hex` comments in `map_palettes.ts:207-225` and `map_terrain_shader.ts:346` | Verified **0** runtime/code `#hex` literals across all 90+ audited files. Documentation comments explaining RGB float constants (`// #4d7a98`) are not raw `#hex` styling violations. |
| 2 | `R4_H15:P3-3` | LOC headroom note (`map_labels.ts` 592, `map_scene.ts` 588) | Informational observation, not a defect: **0/90+** files exceed the `600` LOC ceiling. Headroom is enforced proactively as a guardrail in the Fix Specs above. |
| 3 | `R4_H15:P3-5` | `map_progressive_cache.ts:227` evicted `slot.tex` retained in `scope` | False leak claim: `MapProgressiveCache` maintains a bounded fixed pool (`<= 30` slots) and reuses `slot.tex` in-place via `acquireSlot()` (`:209`), calling `tex.dispose()` to free GPU storage before re-uploading; `scope` never grows unboundedly. |
| 4 | `R4_H16:P2-5` | Redundant `premultiplyAlpha: "premultiply"` on `createImageBitmap` resize + WebGL1 `texture2DGradEXT` portability | Per HTML `createImageBitmap` spec, passing `premultiplyAlpha: "premultiply"` on an already-premultiplied `ImageBitmap` is idempotent (no double-premultiply; the real rim darkening is `SRGBColorSpace` decode tracked in `RC07-P1-14`). `three@0.188.0` auto-defines `#define texture2DGradEXT textureGrad` for WebGL2. |
| 5 | `R4_C01:P3-07` | Commented empty `catch` on `await ctx.resume()` in `audio_engine.ts:223` | Intentional, documented guard for expected browser autoplay rejection before user gesture (identical pattern to `stream_deck.ts:177` and `map_input.ts:47`); not a defect. |

### Pre-Cleared Non-Issues Independently Re-Verified Clean *(Not Counted in the 5 Above)*
- **`assets/vfx/map/map_qi_filament_tile.webp` corners `(134, 0, 224)`:** Confirmed 3-channel noise/warp texture (`R` veil, `G` threads, `B` warp) uploaded with `THREE.NoColorSpace` + `RepeatWrapping` (`map_alive_layer.ts:364-368`), matching v1 `alive_layer.gd:26` — **NOT** a black-box bug.
- **`node_mesh.ts:116` `texture2DGradEXT`:** Confirmed directly in `v2/node_modules/.pnpm/three@0.188.0/node_modules/three/build/three.module.js` (`#define texture2DGradEXT textureGrad`) — **PASS**.
- **`map_shaders.ts:55` double-border `~2.0 px`:** Confirmed matches v1 `map_view.gd:2556` (`maxf(2.0, border_px + 0.6)`) — **PASS**.
- **Fight companion negative-X scale (`-3.2`):** Confirmed in `three@0.188.0` `WebGLRenderer` flips winding when `determinant() < 0` — side-B companions are **NOT** backface-culled.
- **Asset presence on disk:** `81/81` map symbols, `15/15` map VFX, `126/126` `paper_hi` chunks, `98/98` fight flipbooks, `8/8` companions, `8/8` status auras, `3/3` tribulation, `14/14` xianxia, `27/27` props, `60/60` Dao Do halos, and `58/58` audio paths verified present on disk with `0` missing files.
