# R2-01: Campaign map, qi flow, seat accuracy, crisp art, map HUD

Round 2 adversarial check of Wave 8 `F1` (C01 P0-01..05, P1-06..13) and the user's two reports.
Date 2026-12-24, working tree on top of `57d19570b`. Read-only: no source, test or oracle file was changed.

## Verdict

**Not at parity. 4 P0, 9 P1, 3 P2.** All five C01 P0 fixes hold at the fit zoom. Both user reports are real.

| User report | Answer | Cause |
|---|---|---|
| "The qi flow on the map is not flowing" | **True on screen, but the clock is not the fault.** `uTime` advances 1.017 s per ~1 s, and 61/61 frames change, on the default lens, the Qi lens, and after leaving Đạo Đồ and Fight. | At the opening zoom the terrain qi is not v1's formula: its pattern is about 4.5 times coarser and drifts 2 to 5 times slower (P0-4). From 7.5 px/tile up, opaque map art covers it (P0-2). The ribbons are fixed shapes whose texture scrolls, not travelling streams (P1-1). |
| "A lot of arts are broken and blurry" | **True.** No asset failed to load on the pages opened; the faults are in rendering. | A pile of 72 sparkles forms a white shard (P0-1). Detail chunks stop partway down the screen (P0-3). Seat art is averaged by mipmaps (P1-2). 156 spirit veins use another object's icon (P1-3). |

**Brief correction:** v1 has no `continent_map.gd`. The code is in `map_view.gd`, `terrain_view.gd` and `alive_layer.gd` under `my-game-oracle/src/ui/map/`.

## How this was measured

- Playwright, headless Chromium with `--use-angle=d3d11` (AMD RX 9070 XT), against the vite dev server already running on `127.0.0.1:4173`.
- `page.route` on `render/map/map_host.ts` exposed `mapScene` and `host` on `window`, in the browser only.
- Flow: click `btn-import-y200`, focus a tile, stop the loop, set `animTime`, hide one layer, render, `toDataURL`, compare pixels.
- "Changed" means the largest RGB channel difference is above 8/255, over land pixels only.
- The probe is in the appendix so each P0 can be rerun. PNGs are in `C:\Users\xphuo\AppData\Local\Temp\r2_01\` (temporary, not retained evidence).

**Not covered:** v1 was read and compared by its saved screenshot, not launched, so v1's motion was not measured directly; P0-4 uses v1's formula run inside v2. No source fix was applied. The v2 test suite was not run. Sharpness at DPR 2 was not compared. GPU memory figures are arithmetic.

Paths below are relative to `v2/apps/web/src/render/map/` (v2) and `my-game-oracle/src/ui/map/` (v1) unless given in full.

---

## P0

### P0-1. All 72 sparkles stack on one tile and draw a white shard

- **v2:** `map_alive_layer.ts:203-210` builds `sparkleMesh` as an `InstancedMesh` using `MIST_VERT`. `map_essence_weave_shader.ts:114-120` computes `modelViewMatrix * vec4(position, 1.0)` and never reads `instanceMatrix`. The two other instanced shaders do (`:157`, `:188`).
- **Proof:** the vertex shader contains no `instanceMatrix`. Hiding only the sparkles changes one box, x 577–589, y 359–378 at 720p fit, with a difference of up to 196/255. That is tile (270,180), the map centre. The shard shows at every zoom tested.
- **Fix, tried in memory:** with the instance matrix applied, the shard goes and the sparkles land in 11 separate places across the map (x 204–929, y 208–494), with no shader or GL error. They are faint at fit: 11 pixels in total, so the sparkle layer may then need tuning. Add a separate shader and leave `MIST_VERT` alone, because the plain mist meshes use it:

```glsl
// SPARKLE_VERT, used only by sparkleMat (map_alive_layer.ts:205)
varying vec2 vUv;
void main() {
  vUv = uv;
  gl_Position = projectionMatrix * modelViewMatrix * instanceMatrix * vec4(position, 1.0);
}
```

- **Guard:** a unit test that every `InstancedMesh` material in `render/map` has `instanceMatrix` in its vertex shader.

### P0-2. `paper_hi` art covers the qi, political tint, rivers and sea

- **v1:** the painted land is an input to the terrain shader (`canvas_map_terrain.gdshader:160`, `land = texture(TEXTURE, UV)`). Qi is mixed on top at `:180-253`. The near and hi layers go through the same path (`map_view.gd:1370-1382`).
- **v2:** `map_progressive_cache.ts:277` draws each chunk as a separate `MeshBasicMaterial` quad at z 0.008, above the terrain. Its opacity reaches 0.92 (`:166`). The qi block in `map_shaders.ts:276-303` runs underneath.
- **Proof** (Qi lens, terrain only, 4 s apart):

| Zoom | Shown today: mean / changed | Chunks hidden: mean / changed |
|---|---|---|
| 10 px/tile | 1.30 / 1.1% | 3.25 / 8.4% |
| 18 px/tile | 0.37 / **0.0%** | 3.22 / 7.9% |

On the default lens, terrain qi's static contribution falls from 5.20 at fit to 1.79 at 10 px/tile and 0.48 at 18.

- **Fix:** feed the chunks into the terrain shader as `land`, before tint, rivers, sea and qi. Either:
  1. **Recommended:** draw each chunk quad with the terrain `ShaderMaterial` program, sharing its uniforms, plus `uLandTex`, `uLandRect` and `uLandAlpha`. Sample `land = mix(overview, chunk, uLandAlpha)`, then run the existing code unchanged.
  2. Render overview and chunks into one screen-size target and sample that as `land`.
- Do not fix this by lowering chunk opacity. That brings the blur back.
- **Accept when:** on the Qi lens at 10 and 18 px/tile, "shown" motion is within 10% of the "chunks hidden" figures above.

### P0-3. Detail chunks run out partway down the screen, leaving a seam and a blurry lower half

- **v2:** `MAX_PAPER_HI_TILES = 12` (`map_progressive_cache.ts:18`; the header at `:5,:8` says 16). The fill at `:174-176` goes row by row from the top and breaks at the cap, so the bottom rows never load.
- **v1:** caches 30 chunks (`ui_hud.json` `map_zoom.hi_cache`, `map_view.gd:3673`) and starts them at 14 px/tile (`hi_from_px`). Below that it shows the 6480×4320 overview, 12 px/tile.
- **Proof:**
  - 10 px/tile needs 15 chunks at 720p and 24 at 1080p. Only 12 are drawn.
  - At 1080p there is a hard horizontal seam at y = 348. Row detail is 22.58 above and 8.47 below. The political tint is also missing above it (P0-2).
- **A second cause of blur:** `map_assets.ts:14` decodes the overview at 2560 px, 4.74 px/tile. Detail kept compared with the 6480 source:

| Zoom (px/tile) | 1.55 | 2.55 | 5 | 7.4 | 10 |
|---|---|---|---|---|---|
| Kept | 101% | 101% | 57% | 29% | 17% |

So the map is soft from about 4.7 px/tile until the chunks fade in, and at half that zoom on a DPR 2 screen.

- **Fix, one package copied from v1. The parts depend on each other:**
  1. Start chunks at 14 px/tile (`PAPER_HI_MIN_ZOOM_PX`), not 7.5.
  2. Load the overview at its full 6480×4320, 12 px/tile, so 7.5–14 px/tile stays sharp without chunks. Clamp to `MAX_TEXTURE_SIZE`.
  3. Set the cap to 30, and to the needed count if a very large window needs more.
  4. Collect the needed keys, sort by distance from the view centre, then request. Never `break` in row order.
  5. Correct the stale comments at `map_assets.ts:265` and `map_progressive_cache.ts:5,8`.
- **Raising the cap to 30 alone is not enough.** Worst-case chunks needed (40-tile chunks, computed over all view positions):

| Window | 7.5 px/tile | 10 | 14 | 18 |
|---|---|---|---|---|
| 1280×720 | 24 | 15 | 12 | 6 |
| 1920×1080 | **40** | 24 | 15 | 12 |
| 2560×1440 | **60** | **40** | 24 | 15 |

- **GPU memory:** overview about 112 MB plus 30 half-scale chunks about 116 MB, 228 MB in all, against about 64 MB today. Keeping the 7.5 start with a cap of 60 costs about the same and leaves 4.7–7.5 px/tile soft.
- **Decision for the team:** chunks decode at half scale, 24 px/tile (`:78-82`), so they soften above 24 px/tile while zoom goes to 40. Full scale costs four times the memory per chunk.
- **Guard:** for 720p, 1080p and 1440p at 14, 18, 24 and 40 px/tile, chunks requested must equal chunks intersecting the view; below 14, none.

### P0-4. At the opening zoom, the terrain qi is a different, slower pattern than v1's

`map_shaders.ts:280` calls this block a "v1 canvas_map_terrain.gdshader port". It is not one.

| | v1 `canvas_map_terrain.gdshader:183-253` | v2 `map_shaders.ts:276-303` |
|---|---|---|
| Noise | 256 px tiling texture, frequency 0.024, about 6.1 cells per repeat (`terrain_view.gd:628-654`) | `valueNoise`, 1 cell per unit, one octave (`:77-86`) |
| Main pattern size | 1 / (0.062 × 6.1) = **2.6 tiles** | 1 / 0.085 = **11.8 tiles** |
| Fine pattern size | 1.1 tiles | 5.3 tiles |
| Main drift, pattern cells per second (low / mid / high) | 0.36 / 0.31 / 0.45 | 0.07 / 0.13 / 0.20 |
| Bright thread layer | Yes, `f_thread`, plus an additive glow | None |
| Strength on the default lens | 1.0 (`terrain_view.gd:19`; `ui_hud.json` does not override it) | 0.72 (`map_palettes.ts:123-136`) |
| Ink threshold | 0.12–0.42 | 0.06–0.34 (`:204`) |
| Hill, valley and river masks | Yes | None |
| Flow map alpha | Per-element line sharpness | **Danger value** (`map_binary_data.ts:332`, `:393`), still used as line sharpness |

- **Proof:** v1's formula was put into the running v2 shader, in memory. Default lens, 720p fit, terrain only:

| | 1 s: mean / changed | 4 s: mean / changed |
|---|---|---|
| v2 today | 1.08 / **0.2%** | 2.49 / 3.6% |
| v1 formula | 2.36 / **2.7%** | 2.42 / 2.8% |

v1's pattern has fully moved on within a second. v2's needs about four, so the eye reads it as still.

- **Limits of this test:** the noise was a stand-in with v1's frequency and five octaves; the hill mask was a constant 0.77; the ground glow and valley mist layers were left out.
- **Fix:**
  1. Upload a 256×256 repeating three-channel noise texture (`uNoiseTex`, `RepeatWrapping`), baked from v1's generator, so it matches exactly.
  2. Port `:183-253` line by line: both drift tables, `f_ribbon`, `f_thread`, the three layers and the masks. Elevation, slope and river data are already in v2's textures.
  3. Mix in sRGB, as v1 does, then convert back to linear.
  4. Set the default lens strength to 1.0.
  5. Build the flow map's alpha from v1's per-element value, and give danger its own channel.
- **Expect a subtle result.** Still frames of the two look nearly the same at fit; the gain is in motion. If the user wants bolder flow than v1 at the opening zoom, that is a design choice, not a parity fix.
- **Accept when:** 1 s terrain-only motion at 720p fit is at least 2.0 mean.

---

## P1

### P1-1. Weave ribbons do not travel

- **v1:** each stream is a slice `[tail..head]` that spawns, runs along a Bézier path, frays and dissolves in 5.6–10.2 s (`alive_layer.gd:1451-1457`, `:1458-1598`). There are 26–36 or 11–16 streams per anchor (`:2202-2203`), with up to 22 anchors and 260 ribbons drawn (`:284-286`). Nothing is drawn below 13.5 px/tile; full strength is at 17.5 (`:40-41`).
- **v2:** `map_alive_layer.ts:389-466` builds one fixed ribbon per anchor, 96 for the whole continent (`:67-72`). Only the texture scrolls (`flowSpeed` 0.42, `:172`). Element sprites are static (`:468-486`).
- **Proof:** hiding the weave changes 1.8% of land at fit and 3.9% at 18 px/tile. On the Qi lens at fit, 4 s of motion changes 2.0% of land.
- **Fix:**
  1. Give each ribbon `aPhase` and `aLife`, and add `head`/`tail` fades in the fragment shader so a bright slice moves from u=0 to u=1, uphill.
  2. Choose anchors in the current view, up to 22, with v1's streams per anchor and a 260-ribbon cap, instead of 96 across the continent.
  3. Apply v1's zoom gate, `smoothstep(13.5, 17.5, pxPerTile)`.
- **Order matters:** land P0-2 and P0-4 first. With the gate alone, there would be almost no visible qi below 13.5 px/tile.
- **Note:** v1 shows no ribbons at the opening zoom. v2 does, so removing them there is part of parity.

### P1-2. Great-sect seats are soft and have no plinth

- **v1:** 256 px PNGs drawn by `map_view.gd`. No `texture_filter` override was found for it or its screen, and `project.godot` sets no default, so Godot's plain linear filter applies and mipmaps are not sampled. Three ellipses form a dark and brass plinth (`map_view.gd:1595-1607`).
- **v2:** a 128 px atlas cell (`map_symbols.ts:18-19`) with trilinear mipmaps and anisotropy 4 (`:230-234`). No plinth.
- **Proof** (in-memory A/B at 720p fit, seats Thúy Vi and Phượng Minh, judged by eye against v1):

| Variant | Result |
|---|---|
| Today: 128 px cells, mipmaps | Soft |
| 256 px cells, mipmaps | **Still soft. A bigger atlas alone does not fix it** |
| 256 px cells, no mipmaps | Closest to v1 |
| 256 px cells, LOD bias −1 | In between |

- **Fix:** `CELL_PX = 256`, `generateMipmaps = false`, `minFilter = THREE.LinearFilter`. Keep `CELL_PAD_PX` at 4; that is what was tested, and it is enough without mipmaps. The atlas becomes 2304×2304, about 21 MB. If icons shimmer while zooming, use the −1 bias instead. Draw v1's plinth under `great_seat`, with radii as fractions of the drawn side: 0.42×0.16 shadow, 0.34×0.13 dark, 0.28×0.10 brass. Other kinds get the light shadow at `map_view.gd:1657`.
- **Also:** the element sprite atlas uses 64 px cells from 512 px sources (`map_alive_layer.ts:84`). Use 256.

### P1-3. 156 spirit veins use a Great Project icon

- **v2:** `map_symbols.ts:157-158` falls back to slot 12, `gp_linh_mach_cu.png`. These are the repeated blue arches at 10 px/tile. 156 of 657 drawn symbols are this one.
- **v1:** a vein uses its own painted sprite if one exists (`map_view.gd:3991-4002`). Otherwise the kind has no symbol, and it falls to a small brass diamond (`:1711-1732`).
- **Fix:** return the bespoke slot if there is one, else the diamond from P1-4. Never slot 12.

### P1-4. Brass diamond markers are missing

- **v1:** below a near weight of 0.5, which is 8.1 px/tile (`smoothstep(6.6, 9.6)`, `map_view.gd:1078-1082`), minor seats, halls, cities, markets and towns are small diamonds (`:1693-1706`). The painted icon fades in by weight `w`. Mines stay diamonds at every zoom.
- **v2:** no diamond drawing exists in `render/map`. The painted icon appears at full size as soon as the place is revealed (`map_symbols.ts:137-151`). At 1080p this fills 3.4–8.1 px/tile with large icons v1 does not show. Mines return `null` (`:154-156`), so they never appear.
- **Fix:** add an instanced diamond pass with opacity `1 − 2w`. Multiply icon opacity by `w` for every kind except `great_seat`. Draw mines as diamonds from 10.5 px/tile.

### P1-5. Icons and medallions slide off their tiles towards the screen edge

- **v2:** the camera is a 45° perspective, but overlays sit at different heights: symbols 0.055 (`map_symbols.ts:219`), player 0.16 and abode 0.15 (`map_markers.ts:326, 340`), travellers 0.08 (`:226`). Labels and picking assume z = 0 (`map_camera.ts:139-164`).
- **Proof** (px of drift at screen point 100,140):

| Layer | fit | 10 px/tile | 18 | 40 |
|---|---|---|---|---|
| Symbols | 1.1 | 7.5 | 13.6 | 31.1 |
| Abode | 3.1 | 20.8 | 38.6 | 93.4 |
| Player | 3.3 | 22.3 | 41.4 | 100.7 |

At 40 px/tile, borders also drift 13.7 px, ribbons 9.8 and chunks 4.3.

- **Fix:** put every overlay at z = 0 and order with `renderOrder`, `depthTest: false`, `depthWrite: false`. An orthographic camera also works but touches more code.
- **Guard:** project each layer's anchor and `tileToScreen` at all four corners and four zooms; the difference must stay under 0.5 px.

### P1-6. THIÊN XU TÔNG has no name at the opening zoom

- **v1:** the comment at `map_view.gd:3253` states the aim: "so all 7 sects render".
- **v2:** `map_labels.ts:328` drops any label that overlaps an earlier one, great sects included. At 720p fit, 6 of 7 show. The missing one, anchored at (661,354), appears to collide with BĂNG TÂM's box; that was inferred from box arithmetic, not logged. TÙNG ĐÀO's label also covers its own seat.
- **Fix:** place great sects first and never drop them. On overlap, try offsets of ±1 and ±2 line heights, then the two-line form, then a font step down to 18 px, and accept the least overlap. Treat seat icons as occupied boxes.
- **Guard:** 7 of 7 great-sect labels at 720p, 1080p and 1440p fit, in vi, en and zh.

### P1-7. Built Great Projects never appear on the map

- **v1:** completed project emblems show at far zoom (`map_view.gd:8294-8302`), and near zoom has a separate path (`:8315`). Four extra icons are visible in `production/qa/evidence/v1-vs-v2/v1/01_map.png`.
- **v2:** atlas slots 8–17 hold the project icons, but the only one used is slot 12, wrongly (P1-3). `MapPlacePin` in `v2/crates/sim-api/src/view.rs` has no project field, so the renderer cannot know.
- **Fix:** add an optional project key, stage and completed flag to the map snapshot, fill it in `host_views.rs`, regenerate the TS types, and draw emblems by v1's rules.

### P1-8. Great-sect borders look dashed and too wide

- **v1:** two lines 2 px wide (`_draw_borders`: `maxf(2.0, border_px + 0.6)`, with `border_px` 1.4), offset ±1.5 px from centre (`_border_geometry`: `border_double_gap` 3.0 × 0.5), about 5 px in total, drawn as continuous polylines.
- **v2:** the lines sit 1.5–3.5 px from centre (`map_shaders.ts:388-394`), 7 px in total with a 3 px empty middle. `map_geometry.ts:132-177` emits one quad per segment with no joins, so corners break up.
- **Cause:** C01's own spec read the 3 px as the empty space between lines. It is centre to centre. `F1` built what C01 asked for.
- **Fix:** put line centres at ±1.5 px with a half-width of 1 px and 0.5 px of antialiasing, half-extent 3 px. Add mitre joins, or a round join quad per vertex.

### P1-9. The Names button does the opposite job from v1's

- **v1:** the button starts **off** and means "show every village's name" (`map_view.gd:308`, `:4586-4591`; `map_screen.gd:1899-1907`). When off, all other places keep their names, and villages and mines show theirs on hover (`:2112-2119`). Sect names are always drawn (`:1759`).
- **v2:** it starts **on** and is a master switch. Off clears every label, sect names included (`map_scene.ts:266-271`; default in `App.tsx:77`). The probe counted 0 labels.
- **Fix:** default to off. Rename the flag `allNames`. Use it only to decide whether `village` and `mine` anchors get a permanent label. Never clear the label list. Keep v1's exceptions: the player's place, the destination and Great Project sites always show.

---

## P2

- **P2-1. Window rail shape.** The 15 items, order and hotkeys are right (`WindowIconRail.tsx:25-41`). The buttons are 44×44 circles (`:91-104`) against v1's 52×38 rectangles. There is a 16th "More…" button (`:239-257`). Top offset is 62 px (`ShellWindowHosts.tsx:392`) against v1's 88.
- **P2-2. Population lens.** `MapLensPopover.tsx:16-21` offers Population, but `map_palettes.ts:167-172` maps it to `diplomatic`, so the button and the picture disagree.
- **P2-3. Possible dark fringe on icons (SPECULATIVE).** `SYMBOL_FRAG` (`map_shaders.ts:535-557`) mixes a dark colour with `tex.rgb` by alpha before blending, which may darken edges twice. Recheck after P1-2.

---

## C01 fixes, checked one by one

| C01 item | Result | Evidence |
|---|---|---|
| P0-01 terrain upright (`flipY`) | **Pass** | Correlation with the source: upright 0.468, flipped −0.003 |
| P0-02 live great seats within 1 px | **Pass at fit**, fails when zoomed (P1-5) | `tileToScreen` matches the C01 table to about 1 px for all 7; the drawn icon is up to 1.1 px further out |
| P0-03 region-holder ownership | **Pass** | One colour slot per region across 20 regions; no enclaves |
| P0-04 `ui_hud.json` colours | **Pass** | Palette and slot order match; alpha 0.35 / 0.50. Hidden above the P0-3 seam |
| P0-05 HUD-aware framing | **Pass** | 1.55 px/tile at 720p, 2.55 at 1080p, centre (270,180) |
| Zoom-gated minor places | **Partial** | Thresholds match; marker style does not (P1-4) |
| Double sect borders, no cell grid | **Partial** | Grid gone; line shape wrong (P1-8) |
| `coast.bin` bathymetry sea | **Pass at fit** | Chunks cover it up close (P0-2) |
| Crisp overview | **Fail above about 4.7 px/tile** | P0-3 |
| Dark-ink labels | **Partial** | Style present; one sect missing (P1-6), Names button wrong (P1-9) |
| 38 px player medallion on top | **Partial** | Size and order right; drifts off its tile (P1-5) |
| Cropped `paper_hi` chunks | **Pass** | Crop maths correct (`map_progressive_cache.ts:206-208`); the cap is the fault (P0-3) |
| 15-button rail, bottom bar, `Travelers: Off` | **Pass on content** | Rail shape differs (P2-1) |

Also checked and fine: DPR cap of 2 is applied (`webgl_host.ts:62-75`); the rAF loop runs (`:143-159`); no failed asset URLs or broken `<img>` on the pages opened; all 81 symbol PNGs are present; `reduced_motion` is off by default.

## Suggested order

1. **P0-1**: one small shader; removes the most visible defect.
2. **P0-4**: answers the qi complaint where the player first looks.
3. **P0-2 and P0-3 together**: same file, same chunk path. P0-2 then carries the new qi to every zoom.
4. **P1-1**: tune the ribbons only once the terrain qi is visible.
5. **P1-2, P1-3, P1-4**: one pass over `map_symbols.ts`.
6. **P1-5**, then **P1-6, P1-8, P1-9**.
7. **P1-7**: needs a Rust snapshot change and new TS types.

After the fixes, retake `01_map` at fit, 10 and 18 px/tile at 720p and 1080p, on the default and Qi lenses, with two frames 4 s apart for motion. Keep them in `production/qa/evidence/`. A fit-zoom screenshot alone is not enough: P0-2, P0-3, P1-3, P1-4 and most of P1-5 only show when zoomed in.

---

## Appendix: probe

Save outside the repo as `probe.mjs`, with the dev server on port 4173, and run `node probe.mjs`. It changes the page in the browser only.

```js
import fs from "node:fs";
import { chromium } from "file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/node_modules/%40playwright/test/index.mjs";
const b = await chromium.launch({ headless: true, args: ["--headless=new", "--use-angle=d3d11", "--enable-gpu", "--ignore-gpu-blocklist"] });
const p = await (await b.newContext({ viewport: { width: 1280, height: 720 } })).newPage();
await p.route(/render\/map\/map_host\.ts/, async (route) => {
  const r = await route.fetch();
  const t = (await r.text()).replace("window.__ttdMapStats =", "window.__scene = mapScene; window.__host = host; window.__ttdMapStats =");
  await route.fulfill({ response: r, body: t });
});
await p.goto("http://127.0.0.1:4173", { waitUntil: "domcontentloaded" });
await p.waitForFunction(() => window.__scene !== undefined);
await p.getByTestId("btn-import-y200").click();
await p.waitForFunction(() => window.__scene.info().placeCount > 0);
await p.waitForTimeout(3500);

const ALIVE = ["weaveMesh", "elemMesh", "sparkleMesh", "craneMesh", "mist"];
const shot = async (name, t, hide = []) => {
  const url = await p.evaluate(([t, hide]) => {
    const s = window.__scene, h = window.__host, a = s.alive, v = [];
    h.stopLoop(); s.animTime = t; s.update(0, 0);
    const off = (o) => { v.push([o, o.visible]); o.visible = false; };
    for (const k of hide) {
      if (k === "paper") s.progressive.paperSlots.forEach((x) => off(x.mesh));
      else if (k === "mist") a.mistMeshes.forEach(off);
      else off(a[k]);
    }
    h.renderer.render(h.scene, h.camera);
    const u = h.canvas.toDataURL("image/png");
    v.forEach(([o, x]) => { o.visible = x; });
    return u;
  }, [t, hide]);
  fs.writeFileSync(`${name}.png`, Buffer.from(url.split(",")[1], "base64"));
};
const go = async (tile, z) => {
  await p.evaluate(([tile, z]) => { window.__host.startLoop(); window.__scene.focusTile(tile, z); }, [tile, z]);
  await p.waitForTimeout(3500);
};

// P0-1: the only difference is one box at the map centre; and the shader never reads instanceMatrix (prints false)
await shot("p01_on", 10); await shot("p01_off", 10, ["sparkleMesh"]);
console.log(await p.evaluate(() => window.__scene.alive.sparkleMat.vertexShader.includes("instanceMatrix")));
// P0-4: terrain-only motion at fit, 1 s and 4 s
for (const t of [10, 11, 14]) await shot(`p04_t${t}`, t, ALIVE);
// P0-3 (seam in p02_shown_t10) and P0-2 (motion with chunks shown and hidden).
// For the P0-2 table, open the lens popover and pick Qi Density first; without that these are default-lens figures.
await go([300, 180], 10);
for (const t of [10, 14]) { await shot(`p02_shown_t${t}`, t, ALIVE); await shot(`p02_hidden_t${t}`, t, [...ALIVE, "paper"]); }
// P1-5: drift in px at screen (100,140) for each layer height
console.log(await p.evaluate(() => {
  const s = window.__scene, cam = window.__host.camera, [tx, ty] = s.cameraCtrl.screenToTile(100, 140);
  const V = cam.position.constructor, o = {};
  for (const [n, z] of [["terrain", 0], ["symbol", 0.055], ["abode", 0.15], ["player", 0.16]]) {
    const v = new V((tx - 270) * 0.05, (180 - ty) * 0.05, z).project(cam);
    o[n] = Math.hypot((v.x + 1) * 640 - 100, (1 - v.y) * 360 - 140).toFixed(1);
  }
  return o;
}));
await b.close();
```

Compare two PNGs with: `D = np.abs(a - b).max(2)`, then `D.mean()` and `(D > 8).mean()` over land pixels (`continent_11_province_ids.bin > 0`).
