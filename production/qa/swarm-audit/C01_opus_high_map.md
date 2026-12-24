# C01: v2 campaign map vs v1 `01_map.png`, root causes and fix spec

**Auditor:** Claude Opus 5.6 (high). **Mode:** read-only.
**Status:** no fix below has been applied, built or tested. Root causes are measured; the fix code is a proposal.
**Baseline:** `main` at `57d19570b`. Line numbers refer to that tree.
**Independence:** I read `H07_map_visual_coord_hud.md` only after reaching these findings. Section 7 lists where we differ.

Path shorthand: `MAP/` = `v2/apps/web/src/render/map/`, `UI/` = `v2/apps/web/src/ui/`, `V1/` = `my-game-oracle/src/ui/`.

---

## 1. Findings

| ID | Sev | What the player sees | Cause | Where |
|---|---|---|---|---|
| C01-01 | **P0** | Four great sect seats stand 39 to 132 tiles from their true place, a fifth is 8 tiles off, and five have the wrong painting | Seats are drawn from stale province data; the correct live pins are skipped | `MAP/map_symbols.ts:63-71, 294-309, 362` |
| C01-02 | **P0** | Painted mountains, rivers and seas do not match the land they sit on | Painted textures upload upside down since Wave 7 | `MAP/map_assets.ts:243-251`, `MAP/map_progressive_cache.ts:109`, `MAP/map_scene.ts:437-439` |
| C01-03 | **P0** | Small black-ringed patches of foreign colour inside each sect | Ownership is resolved per province seat; v1 uses the region holder only | `v2/crates/sim-session/src/host_views.rs:171-175, 199-202`; `MAP/map_geometry.ts:124-128, 224-228` |
| C01-04 | **P0** | Six of seven sects wear another sect's colour | Server slot order and client palette order disagree | `host_views.rs:90-104`; `MAP/map_palettes.ts:181-204` |
| C01-05 | **P0** | Continent too large, south cropped, north under the top bar | Camera fits the raw viewport and ignores the HUD | `MAP/map_camera.ts:54-79, 97-137, 140-164` |
| C01-06 | P1 | Dozens of towns, halls and monuments at the opening zoom; v1 shows seven seats | Fixed reveal thresholds below the fit zoom, plus hard-coded monuments, mines and veins | `MAP/map_symbols.ts:74-101, 161-192, 312-358, 398-402`; `MAP/map_markers.ts:26, 146-154` |
| C01-07 | P1 | Brown cell grid over all land; heavy single border | Per-tile seam darkening, province lines visible at fit, one thick holder line | `MAP/map_shaders.ts:257-265, 301-385`; `MAP/map_scene.ts:582-583` |
| C01-08 | P1 | Stair-stepped coast, flat sea without depth | Land/sea picked by nearest tile id; `coast.bin` loaded but unused; no bathymetry | `MAP/map_shaders.ts:102-130, 142-146, 163, 256-263`; `MAP/map_assets.ts:79`; `MAP/map_binary_data.ts:309` |
| C01-09 | P1 | Washed-out, blurred land | Wrong painted layer at 1280 px, parchment lift, always-on relief, strong wash | `MAP/map_assets.ts:13-14, 263-268`; `MAP/map_shaders.ts:165, 182-184, 199-202` |
| C01-10 | P1 | Sect names in the wrong places and inverted (light on dark) | Anchors use the stale seats plus hand offsets; style copied from v1's other lenses | `MAP/map_labels.ts:35, 102-119, 173-181`; `UI/hud/MapFloatingLabels.tsx:24-40` |
| C01-11 | P1 | Player is a green disc under the seat art; v1 shows a portrait medallion | World-space shader disc | `MAP/map_markers.ts:89, 202-218` |
| C01-12 | P1 | Seams and 2.5% stretch in the close-up art | 24 px chunk padding parsed but never cropped | `MAP/map_progressive_cache.ts:26, 69, 193, 223-230` |
| C01-13 | P1 | Rail has 24 small buttons with different hotkeys; bottom bar has different modes | HUD content differs from v1 | `UI/shell/WindowIconRail.tsx:25-51, 85-105`; `UI/hud/MapBottomBar.tsx:92-140` |
| C01-14 | P2 | Alert tint, top bar, vignette, half-tile offset | See section 5 | |

**Fix order:** 01, 02, 05, 03, 04, then 06 to 10. C01-01 needs C01-05: with today's camera the true Băng Tâm seat falls under the top bar.

---

## 2. Question 1: why places are "all over the place"

There are three separate faults. The tile-to-world maths (`map_camera.ts:32-37`) is correct and has no Y-flip.

### C01-01 (P0): seats drawn from stale data

`update()` takes every province with `kind === "great_seat"` from `continent_11_provinces.json`, draws it at the province `centre`, then skips the live pins at `:362`. That file's `kind` values predate the current world: five of its seven "great seats" are now branch halls. v1 draws `world_continent.json` `great_sects[].seat`.

| Sect | True seat (place id, tile) | v2 draws at | Error (tiles) | True seat in `01_map.png` (px) |
|---|---|---|---:|---|
| Thiên Xu | 5, [281,182] | [281,181] | 1.0 | 601, 373 |
| Tùng Đào | 2, [236,124] | [236,125] | 1.0 | 531, 283 |
| Thúy Vi | 1110, [148,87] | [149,95] | 8.1 | 395, 226 |
| Lạc Hà | 558, [232,184] | [198,204] | 39.4 | 525, 376 |
| Thính Vũ | 874, [337,262] | [253,252] | 84.6 | 688, 497 |
| Phượng Minh | 449, [487,243] | [369,249] | 118.2 | 920, 467 |
| Băng Tâm | 214, [400,24] | [456,143] | 131.5 | 785, 128 |

**Proof on both images.** All seven true tiles land on seat art in `01_map.png`. In `v2/map.png` I cropped both positions for each sect: the seat sprite stands at the stale tile every time. The true tiles of Lạc Hà, Thính Vũ and Phượng Minh have no great seat, and Băng Tâm's falls at y = 54 px, on the top bar's lower edge.

```bash
python -I -c "
import json,math
w=json.load(open('assets/data/world_continent.json',encoding='utf8'));P={p['id']:p for p in w['places']}
q={a['key']:a for a in json.load(open('assets/map/continent_11_provinces.json',encoding='utf8'))['provinces'] if a['kind']=='great_seat'}
for g in w['great_sects']:
  t=P[g['seat']]['tile'];c=q['prov_'+g['key']]['centre'];print(g['key'],g['seat'],t,c,round(math.dist(t,c),1))"
```

**Fix, `MAP/map_symbols.ts`**

1. Delete `GREAT_SECT_SLOT_BY_KEY` (`:63-71`) and the static seat loop (`:294-309`).
2. Add a pass over live seats in place of that loop. **Keep** the skip at `:362`; it now only prevents drawing them twice. Do **not** send them through `slotForKind`: its bespoke branch (`:162-167`) runs before `case "great_seat"`, so seats would shrink to 28 px, fade below 1.5 px/tile and be culled by `tooClose`.

```ts
for (const p of livePlaces) {
  if (p.kind !== "great_seat") continue;
  placed.push({
    tileX: p.tile[0] + 0.5, tileY: p.tile[1] + 0.5,
    slot: BESPOKE_SLOT_BY_PLACE_ID[String(p.id)] ?? 0,
    farPx: 40 * boost, nearPx: 74 * boost,
    minZoom: 0, opacity: 1, priority: 100, isMonument: true,
  });
}
// candidate loop keeps `if (p.kind === "great_seat") continue;` (already placed above)
```

3. Delete the static-province fallback (`:377-394`); it uses the same stale `kind`.

I checked that this will draw: `build_place_pins` (`host_views.rs:276-339`) returns every place with its kind and tile and has no cap, and all seven bespoke sprites exist and are listed in `PLACE_SYMBOL_IDS`.

**Other readers of the stale fields:** `map_labels.ts:102-128` (C01-10) and `map_markers.ts:146-154` (C01-06). `map_scene.ts:306` uses `centre` only as a province position, which is fine.

### C01-02 (P0): painted terrain is upside down

Wave 7 switched the painted textures to `createImageBitmap`. Browsers ignore WebGL's flip setting for `ImageBitmap`, and three r188 does not set it for them. The shader samples with `1.0 - y` (`map_shaders.ts:136`), which assumes a flipped upload, so the art is mirrored north to south. Close-up chunks and place sprites are each flipped in place.

| Capture | Written | Correlation upright | Correlation flipped |
|---|---|---:|---:|
| `v2/wave5/l6_map_1080p_en.png` | 24 Dec 12:43 | **0.250** | 0.003 |
| `v1-vs-v2/v2/map.png` | 24 Dec 13:12 | 0.010 | **0.178** |
| `map_v1_vs_v2.png`, right pane | 24 Dec 13:12 | same pixels as `v2/map.png` | same |

Values are for high-pass land detail against `map_far_paper.jpg`. A broader correlation gave the same verdict (−0.011 upright, 0.335 flipped). Land that mirrors onto sea is also measurably paler: rgb(156,156,134) against rgb(147,137,107).

Run from the repo root:

```python
import numpy as np
from PIL import Image,ImageFilter
hp=lambda a:a-np.asarray(Image.fromarray(np.clip(a,0,255).astype('uint8')).filter(ImageFilter.GaussianBlur(5)),float)
A=np.asarray(Image.open('assets/map/map_far_paper.jpg').convert('L').resize((1080,720),Image.LANCZOS),float)
ids=np.frombuffer(open('assets/map/continent_11_province_ids.bin','rb').read(),'<u2')[:194400].reshape(360,540)
y,x=np.mgrid[0:720,0:1080]; x=(x+.5)/2; y=(y+.5)/2
for p in ('v2/wave5/l6_map_1080p_en.png','v1-vs-v2/v2/map.png'):
    G=np.asarray(Image.open('production/qa/evidence/'+p).convert('L'),float); h,w=G.shape; k=min(w*1.04/540,h*1.04/360)
    sx=(x-264.6)*k+w/2; sy=(y-171)*k+h/2
    ok=(sx>60)&(sx<w-120)&(sy>70)&(sy<h-110)&(ids[y.astype(int),x.astype(int)]>0)
    s=hp(G[np.clip(sy,0,h-1).astype(int),np.clip(sx,0,w-1).astype(int)])[ok]
    print(p,*('%s %.3f'%(n,np.corrcoef(s,hp(B)[ok])[0,1]) for n,B in (('upright',A),('flipped',A[::-1]))))
```

The change arrived in Wave 7:

```bash
for c in d15881029 150c02276 57d19570b; do for f in map_assets map_scene map_progressive_cache; do
 echo $c $f $(git show $c:v2/apps/web/src/render/map/$f.ts | grep -c createImageBitmap); done; done   # only 57d19570b is non-zero
grep -rn imageOrientation v2/apps/web/src/render/map   # no result
```

**Fix.** Copy the working pattern in `v2/apps/web/src/render/fight/fight_scene_layers.ts:42-48`.

- `map_assets.ts:243`: `createImageBitmap(blob, { imageOrientation: "flipY" })`. Flip here only, not in the resize call at `:247`. This also covers the early return at `:244`.
- `map_progressive_cache.ts:109`: the same option. Set `tex.flipY = false` after `:343`.
- `map_scene.ts:437-439`: set `tex.flipY = !isBitmap`, moving the `isBitmap` line above it. The `HTMLImageElement` fallback must keep `flipY = true`.

**Regression check:** repeat the correlation on a fresh capture; upright must win.

### C01-06 (P1): zoom gating and clutter

v1 shows at fit zoom only the seven seats, the player's place and destination, and completed Great Projects. Its thresholds scale with the fit (`V1/map/map_view.gd:4600`):

| Kind | v1 reveal (px/tile) | v2 `minZoom` | v1 size (px) |
|---|---|---|---|
| great_seat | always | 0.5 | 40 far, 74 near |
| minor_seat | fit × 1.35 | 0.5 | 58 |
| city | fit × 1.35 | 0.5 | 64 |
| sect_hall | fit × 1.35 | 2.3 | 50 |
| town | min(6.6, fit × 1.65) | 3.1 | 46 |
| market | min(6.6, fit × 1.65) | 0.5 | 48 |
| landmarks | 8.0 | 1.5 (bespoke), 2.8 (vein) | n/a |
| village | 10.5 | 5.2 | 32 |
| mine | 10.5, never a sprite | 3.6 | n/a |

v2's fit is 2.08 at 720p and 3.12 at 1080p, so most of its thresholds are already passed on opening.

**Fix, `MAP/map_symbols.ts`**

- Compute `minZoom` from the table with a new `fitPx` argument, and rebuild when the viewport size changes.
- In `slotForKind`, let the bespoke branch change only the sprite slot. Size and reveal must come from `kind`.
- `map_shaders.ts:461`: use `smoothstep(aMinZoom, aMinZoom + 0.45, uPxPerTile)`. Today's curve starts 0.45 early and leaves faint ghosts.
- `map_shaders.ts:464`: use `smoothstep(6.6, 9.6, uPxPerTile)` for the far-to-near size change.
- `map_shaders.ts:476`: anchor `uv.y - 0.10` for seats and `- 0.08` for others (now `- 0.14`).
- Delete `MINE_TILES` and `SPIRIT_VEIN_TILES` (`:94-101, 327-358`); they duplicate live pins.
- Replace `GREAT_PROJECT_MONUMENTS` (`:74-91, 311-325`) with live projects. Draw one only when `stage >= max_stages` and `standing_state == "intact"`, at 28 px (32 px at a seat or city), 18.8 px to the right of a seat, fading out over 6.6 to 9.6. The map snapshot does not carry project state today, so it needs a new field.
- Remove the `tooClose` culling (`:400`). It silently drops real places. Then raise `MAX_SYMBOL_INSTANCES` (`:21`) from 520 to at least 800: seats, halls, cities, towns, markets and villages total 501, spirit veins add 156, and other landmarks add more. Mines need no sprite.
- Below 6.6 px/tile, v1 draws revealed minor places as small brass diamonds, not sprites.
- `map_markers.ts`: stop drawing the 705 province dots and the place dots. v1 has neither.

---

## 3. Question 2: framing, projection and sea

### C01-05 (P0): camera fit

There is **no aspect distortion**; both games use a uniform scale. The faults are size and centring.

| | v1 | v2 |
|---|---|---|
| Fit area | viewport minus HUD margins | whole viewport × 1.04 |
| 1280×720 | **1.55 px/tile**, map centre at (582.5, 369) | 2.08, tile (264.6, 171) at (640, 360) |
| 1920×1080 | 2.55 px/tile, centre at (846, 549) | 3.12 |
| Minimum zoom | equals the fit | `min(1.2, 0.9 × fit)` |

Fitting the screenshot independently gave 1.55 at (583, 370), matching v1's source (`V1/greybox/map_screen.gd:11102`, `V1/map/map_view.gd:637, 905`).

**Fix, `MAP/map_camera.ts`.** The margins are v1's own values, not v2's current bar sizes. Use them unchanged to match the screenshot.

```ts
private safe() {
  const l = 16, t = 90, b = 72;
  const r = this.viewportWidth < 1500 ? 131 : 244;   // v1 rail 107 or 220, plus 24
  const w = Math.max(64, this.viewportWidth - l - r), h = Math.max(64, this.viewportHeight - t - b);
  return { w, h, cx: l + w / 2, cy: t + h / 2 };
}
fitZoomPx() { const s = this.safe(); return Math.min(s.w / MAP_GRID_WIDTH, s.h / MAP_GRID_HEIGHT); }
```

- `reset()` (`:73-79`): centre on tile (270, 180). Remove the 0.49 and 0.475 factors.
- `zoomAtScreen`, `screenToTile`, `tileToScreen` (`:97-137`): replace `viewportWidth * 0.5` and `viewportHeight * 0.5` with `cx` and `cy`.
- `snapshot()` (`:140-155`): the camera must look at the tile under the **viewport** centre, `centerTileX + (viewportWidth / 2 - cx) / pxPerTile`, and the same for Y. Expose it as `viewTileX/Y`.
- `map_scene.ts:575`: pass `viewTileX/Y` to `progressive.updateCamera`, or chunks at the screen edge will be missed.
- `map_scene.ts:293-294`: button zoom should pivot on `cx, cy`.
- `:99, :113, :158`: minimum zoom = `fitZoomPx()`.

If the labelled 220 px rail is not built for wide screens, use 131 at every width. The map will then be slightly wider than v1's at 1080p but correctly centred.

### C01-08 (P1): sea and coast

| | v1 | v2 |
|---|---|---|
| Coastline | `coast.bin`, 2160×1440 signed distance | nearest tile id on a 540×360 grid, so visible steps |
| Sea colour | real depth: `#cfe0dd` → `#b4cdd2` → `#93b2c0`, 80 m to 4000 m | noise, plus a 0 to 4.2 tile halo |
| Pale coastal band | shallow bathymetry | distance halo at 0.42 |
| Foam | 0 | 0.34 |
| Shore tint | 0.6 over 0.35 tiles | none equivalent |
| Coast ink | 0.045 tiles wide, 0.85, rgb(0.22, 0.16, 0.10) | about one whole tile, 0.48 plus 0.58 |

**Fix**

1. `map_binary_data.ts:416-437` already packs fine coast distance into the relief texture's blue channel. Upload it as its own signed 2160×1440 texture (R16F, linear), and use it at `map_shaders.ts:142-144` and in place of `provId > 0.5` at `:163`.
2. Where smooth land falls on a tile with id 0, look up the nearest land id for the tint, or the coast will show gaps.
3. `map_binary_data.ts:309` packs elevation as `(elev + 200) / 4800`, which discards everything below −200 m. Add a signed elevation texture.
4. Replace `computePaperSea` (`:102-130`):

```glsl
float depth = max(0.0, -elevM);
float t = clamp((depth - 80.0) / 3920.0, 0.0, 1.0);
vec3 sea = t < 0.5 ? mix(shallow, mid, t * 2.0) : mix(mid, deep, t * 2.0 - 1.0);
sea = mix(sea, shallow, 0.6 * (1.0 - smoothstep(0.0, 0.35, seaDistTiles)));
// then ripple 0.12, paper grain 0.08, glint 0.06; no halo and no foam
```

   The colours, depths and strengths are v1's config. The two-step ramp is my reading of it, so compare against `canvas_map_terrain.gdshader` when porting.
5. Replace both coast ink steps (`:260-263`) with one line: `0.85 * (1.0 - smoothstep(0.0, 0.045, landDistTiles))`, at least one screen pixel wide.

### C01-09 (P1): painted land

- v1's painted mode draws only `map_paper_overview.jpg` (6480×4320) plus `paper_hi`. v2 blends `map_far_paper.jpg` into the retired `map_near_relief.jpg`, both shrunk to 1280 px. That is 2.37 px per tile, below the 1080p fit. Point `map_assets.ts:13-14` at the overview and drop the near layer and `zoomBlend`. Load it at its full 6480 px (12 px per tile) to match v1. That takes about 112 MB of GPU memory without mipmaps, against about 9 MB now. A 4096 px version takes about 45 MB but is softer than v1 above 7.6 px/tile. **This is a memory-budget decision for the team.**
- Delete the parchment lift (`map_shaders.ts:165`). Set `reliefStrength` and `roadOverlay` to 0 in the default lens; the painting already contains both.

### C01-12 (P1): close-up chunks

Each 1968 px chunk has a 24 px border that v1 crops. v2 stretches the whole image over 40 tiles, giving a 2.5% scale error, up to half a tile of drift, and seams. Set the crop where a `paper_hi` slot is assigned (before `map_progressive_cache.ts:229`), because pooled slots are reused and the right-hand column is narrower (1008 px, 20 tiles):

```ts
const pw = cw * m.px_per_tile, ph = ch * m.px_per_tile;
slot.tex.repeat.set(pw / (pw + 2 * m.pad), ph / (ph + 2 * m.pad));
slot.tex.offset.set(m.pad / (pw + 2 * m.pad), m.pad / (ph + 2 * m.pad));
```

Then:

- `:20`: raise `PAPER_HI_MIN_ZOOM_PX` from 7.5 to v1's 14, but **only with the 6480 px overview**. With a 4096 px overview keep it at 7.5, or zooms 7.6 to 14 will be blurrier than v1.
- `:18`: raise `MAX_PAPER_HI_TILES` from 8 to at least 16. A 1920×1080 view at 14 px/tile can touch 15 chunks (v1 caches 30). Keeping 7.5 would need about 40.
- Each full chunk takes about 15.5 MB, so 16 take about 250 MB. Decoding them at half size (24 px per tile) cuts that to about 62 MB and stays sharp up to 24 px/tile.
- `:242-290`: stop drawing `places/` paintings on the map. v1 sets `place_art_on_map: false`.

---

## 4. Question 3: colours, enclaves, borders, glow

### C01-03 (P0): enclaves

The bug is in `host_views.rs`, not `views/world.rs`. Each province takes its seat place's `holder`, then `territory`, then `sect_id`, and reaches the region holder only as a last resort. v1's `_bake_politics` (`V1/map/map_view.gd:4211`) uses **only** the region holder: 20 regions, 7 holders, no enclaves. The black-ringed patches are plain in `v2/map.png`. As a rough count, 41 of 705 provinces differ from their region's holder in static data. That uses each province's `seed_place`, not the live `seat_place`, so the live number may differ.

```bash
python -I -c "
import json
w=json.load(open('assets/data/world_continent.json',encoding='utf8'));P={p['id']:p for p in w['places']};H={r['id']:r['holder'] for r in w['regions']}
Q=json.load(open('assets/map/continent_11_provinces.json',encoding='utf8'))['provinces']
f=lambda q:P.get(q['seed_place'],{})
print(sum((f(q).get('holder') or f(q).get('territory') or H[q['region']])!=H[q['region']] for q in Q))"   # 41
```

**Fix**

- `v2/crates/sim-api/src/view.rs:287`: add `pub region_holder_sect_id: Option<String>` to `MapProvinceCell`, then regenerate the TypeScript bindings.
- `host_views.rs`, after `:170`: `let region_holder = region.and_then(|r| non_empty_value_str(r.holder.as_ref()));`
- `host_views.rs:199-202`: compute `color_slot` from `region_holder`. Keep `owner_sect_id` for tooltips and the ledger. Fill the new field in the static branch too (`:246-264`), which already uses the region holder for colour.
- `map_geometry.ts:208` and `map_scene.ts:470`: use `region_holder_sect_id` for border kinds.

The region lookup itself works: ids parse in `"r5"` form (`v2/crates/sim-core/src/ids.rs:128-132`).

### C01-04 (P0): sect colours

The server numbers slots in `great_sect_keys` order. The client palette assumes a different order, so only Thính Vũ (slot 4) matches. Use these values from v1's `ui_hud.json`, and key them by sect wherever possible:

| Slot | Sect key | Colour | Colour-blind |
|---:|---|---|---|
| 1 | `thien_xu` | `#B8923A` | `#F0D030` |
| 2 | `tung_dao` | `#2F7F86` | `#1B4FA8` |
| 3 | `lac_ha` | `#C8845A` | `#B84A14` |
| 4 | `thinh_vu` | `#6B4A8C` | `#6B94E8` |
| 5 | `bang_tam` | `#3F5FA8` | `#78C4F5` |
| 6 | `thuy_vi` | `#5FA041` | `#E69F00` |
| 7 | `phuong_minh` | `#A82E3A` | `#4E2A5C` |

- `map_palettes.ts:181-204`: replace both arrays, in slot order 1 to 7. The server can assign slots 8 and 9 to a later great sect, so keep the existing entries 8 and 9.
- `map_palettes.ts:307`: alpha 0.35, or 0.50 colour-blind (now 0.56 and 0.62). Give minor sects alpha 0 in the default lens.
- `map_shaders.ts:199-202`: use a flat mix **in sRGB**, with no luma weighting: `land = srgbToLin(mix(linToSrgb(land), linToSrgb(tint.rgb), tint.a * mix(1.0, 0.45, nearWeight)));` where `nearWeight = smoothstep(6.6, 9.6, uPxPerTile)`.

**Check of the formula.** I mixed 65% `map_paper_overview` with 35% of these colours and compared median land colour with v1's screenshot:

| Sect | v1 screenshot | Formula | v2 today | Distance, formula | Distance, v2 today |
|---|---|---|---|---:|---:|
| Thiên Xu | `#ac975c` | `#ad985e` | `#ab8468` | 2 | 22 |
| Phượng Minh | `#a77958` | `#a97959` | `#8d9a66` | 2 | 44 |
| Lạc Hà | `#b69961` | `#ba9b63` | `#a79d5c` | 5 | 16 |
| Thính Vũ | `#8f7e6f` | `#917f75` | `#8b8177` | 7 | 9 |
| Băng Tâm | `#898e87` | `#7f8582` | `#869d7e` | 14 | 18 |
| Thúy Vi | `#8ea263` | `#7e9451` | `#b9a16c` | 27 | 44 |
| Tùng Đào | `#7c9579` | `#6a8766` | `#929792` | 30 | 33 |

The formula is closer for all seven. The three northern sects stay 14 to 30 off, with v1 lighter. That fits v1's spring snow, which I did not model.

**Lens names.** v1's default "Terrain" mode is painted land *with* the political tint. v2's "Terrain" pill nearly removes the tint, and its default is "Sects". Make v1's Terrain look the default.

### C01-07 (P1): borders

| Line | v1 | v2 |
|---|---|---|
| Sect | two 2 px lines, 3 px gap, alpha 0.8, drawn even with Borders off | one thick line, alpha 0.94 |
| Region | 1.4 px, dash 9/5, alpha 0.8 | similar |
| Province | hidden at fit; fades in from fit × 1.15 to × 1.7 | alpha 0.29 at the 1080p fit |
| Per-tile seams | none | 22% darkening on every province edge |

**Fix**

- `map_shaders.ts:264-265`: delete the `isSeam` darkening. This removes the visible cells. Keep `isSeam` for hover and selection (`:269, 271`).
- `map_scene.ts:582`: `uProvAlpha = 0.8 * smoothstep(fit * 1.15, fit * 1.7, px)`. At `:583`, set the region alpha to a constant 0.8.
- `BORDER_FRAG`, holder branch: half-width 3.5 px, discard where the distance from the centre is under 1.5 px, ink rgb(0.15, 0.10, 0.07), alpha 0.8. Set `BORDER_VERT` to the same half-width.
- `map_shaders.ts:344`: apply `uBordersOn` only to region and province lines.

**Coastal glow:** v1 has no glow effect. Its pale band is shallow water, covered in C01-08.

### C01-10 (P1): sect names

`buildMapLabelAnchors` blends the stale seat with a region centroid and adds hand offsets. Compared with my port of v1's anchor search, v2's names sit 8 to 53 tiles away:

| Sect | v1 algorithm (tile) | v2 (tile) | Gap |
|---|---|---|---:|
| Tùng Đào | 274, 102 | 222, 105 | 53 |
| Thiên Xu | 320, 170 | 285, 207 | 52 |
| Thính Vũ | 264, 300 | 231, 279 | 40 |
| Phượng Minh | 378, 236 | 377, 275 | 39 |
| Thúy Vi | 140, 100 | 129, 112 | 16 |
| Lạc Hà | 180, 206 | 165, 208 | 15 |
| Băng Tâm | 438, 148 | 431, 147 | 8 |

These v1 values are first-choice anchors only. v1 then moves names to avoid seats and medallions, and **I did not validate the port against the screenshot**.

**Fix**

- Port `_compute_realm_anchors` (`V1/map/map_view.gd:4340`): for each holder on a half-resolution grid, maximise `dist*3 + min(left,right)*1.4 + min(left+right-1, 80)*0.35`. Then avoid the seat, project and medallion rectangles. Delete `GREAT_SECT_TILE_OFFSET` (`:35`).
- `MapFloatingLabels.tsx:24-40`: v1's default style is dark ink, rgb(0.13, 0.07, 0.04), with a cream halo, rgb(0.98, 0.94, 0.84), wide letter-spacing, and a size fitted from 11 to 40 px. v2's light-on-dark is v1's style for its *other* lenses. Confirmed in `01_map.png`: along the "TÙNG ĐÀO CUNG" lettering, stroke centres read 28 of 255 and the halo 234.
- `map_labels.ts:180`: show region names from 5.0 px/tile (now 2.9), and drop them once the near view takes over.

---

## 5. Question 4: HUD

### C01-11 (P1): player token

v1 (`V1/map/map_bubble.gd`) draws a 38 px round **portrait** with a cinnabar and brass double rim and a pointer. It stays the same size on screen, sits at least 32 px off the place, and is drawn on top. The abode is a 32 px medallion. v2 draws a green disc that grows with zoom and sits under the seat art.

**Fix:** remove `updateBeacons` and its layer. Render two HTML medallions in the overlay that already hosts map labels, positioned with `tileToScreen(tile + 0.5)`. Use the portrait from `PlayerPortraitDock` and v1's `bubble_abode.png`.

### C01-13 (P1): right rail and bottom bar

**The brief's "17 vs 24" is wrong: `01_map.png` shows 15 buttons.** In order, two per row:

| Left | Right |
|---|---|
| C Character | I Inventory |
| D Đạo Đồ | A Abode |
| P Places | V Provinces |
| E Economy | S Sect |
| R Relationships | J Quests |
| N News | K Rankings |
| L World Legends | X Codex |
| O Outliner | |

v1's current source also defines a Character Finder button that does not appear in the capture.

**Fix, `WindowIconRail.tsx`**

- Cut `SHELL_RAIL_ITEMS` (`:25-51`) to these 15, in this order. **Places** and **Outliner** are missing from v2's rail today.
- Change the hotkeys to match v1: Đạo Đồ T→D, Provinces P→V, Rankings R→K, Relationships L→R, World Legends W→L. V and K are used in v2 by Barter and Finder, so reassign those two. Update `UI/hud/use_shell_hotkeys.ts` in the same change.
- The other 11 v2 entries need another way in **before** they leave the rail: Barter, Finder, Market, Wiki, Beasts, Fight, Auction, Refining, Talismans, Tribulation, Succession. Tests click rail buttons, so expect to update them.
- `:85-105`: buttons 52×38, gap 3, icon 26, right 16, top 88, border `#B68F48` 2 px, fill `#24150E`.

**Fix, `MapBottomBar.tsx`**

| Row | v1 | v2 |
|---|---|---|
| 1 | Legend: Terrain, Seats & Cities, Trade Hub, Wilds & Realms | four lens pills |
| 2 | Modes: Terrain, Dev, Goods, War, Lenses | Monuments, Danger, Trade, Influence, Lenses |
| 3 | Region view, −, +, fit, Borders, Travelers: **Off**, Names (**off**) | same controls; Travelers: **Watched**, Names **on** |

- Restore the legend row and v1's pinned modes. Move v2's other lenses into the Lenses menu. `v2/apps/web/tests/wave2_map_shell.spec.ts` clicks `btn-lens-*` buttons and will need updating.
- `use_world_session.ts:270` reads `map_traveler_filter.observer` even in normal play. Read `.mortal` there; the server already defaults it to Off (`frontend_block.rs:31-37`). `App.tsx:305, 389` also write only `observer`, so they need the same change.
- **Do not simply turn Names off.** v1's Names button controls *village* names only; sect names always show. v2's toggle hides every label (`map_scene.ts:589`). Make it affect village names only, then default it to off.

### P2 items

- **Alert row:** v1 shows four alerts and v2 one, but the captures are from different years (1200 and 1202), so the **count is not a proven defect**. Sizes and caps match. `AlertRow.tsx:73` uses a bright text colour as a background; v1's is `#163F30`.
- **Top bar:** v1 is inset 16 px, 56 px high, with an overhanging date plate and two buttons. v2 is flush, 52 px, with three.
- **Vignette:** v1 darkens the outer 16 px (alpha 0.14).
- **Half tile:** v1 draws at tile + 0.5. Apply this to v2 symbols, markers, travelers and labels.

---

## 6. Corrections to the brief

- `continent_map.gd`, `map_symbols.gd` and `map_hud.gd` do not exist in v1. The code is in `map_view.gd`, `terrain_view.gd` and `greybox/map_screen.gd`.
- The palette source is `ui_hud.json`, not `sects.json`.
- The ownership and colour bugs are in `host_views.rs`, not `views/world.rs`.
- There is no aspect-ratio or coordinate Y-flip bug. The flip is in texture upload only.

## 7. Differences from H07

- **H07 notices the seat mismatch but dismisses it.** It checks place ids 1 to 7 and reports that "all 7 `great_seat` coordinates match", although its own list shows ids 1, 3, 4, 6 and 7 are now `sect_hall`. A note there lists the real seats and calls the result "mostly matching except `id=214`". Measured, four of the seven are 39 to 132 tiles out. Its zoom, hard-coded array and spacing findings are real (C01-06), but fixing only those leaves the seats wrong.
- **H07 says there is no Y-flip.** That holds for tile coordinates and for the Wave 5 image, but not for the current build's painted textures (C01-02).
- H07 measures v1's scale as 1.60 px/tile. I get 1.55 from both the source and the seat positions.

I read H07's summary table and its coordinate section, not the whole file.

## 8. Acceptance checks after fixing

Capture at 1280×720 with the same world state as `01_map.png`:

1. Each great seat is within 2 px of its position in the section 2 table.
2. Painted detail correlates upright, not flipped.
3. Median land colour per sect is within 10 of v1 for Thiên Xu, Phượng Minh, Lạc Hà and Thính Vũ; review the three northern sects by eye once snow matches.
4. At fit zoom: seven seats, no towns, no province lines, and no enclaves.
5. Compare full-resolution crops by eye. The numbers above do not replace that.

## 9. Not verified

- No fix was compiled or run, and no v2 tests were run.
- Live `region.holder` values were not read from a running session. The enclave count uses static data.
- All GPU memory figures are arithmetic (width × height × 4 bytes), not measurements.
- v1's pan limits were not compared with v2's.
