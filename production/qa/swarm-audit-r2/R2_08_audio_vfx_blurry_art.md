# R2-08: Audio, Fight / Dao Do VFX, Non-Combat FX, blurry and broken art

Scope: Wave 8 `F7` fixes (H08 + C07) and the report that "a lot of arts are broken and blurry".
Read-only audit of the live working tree above `57d19570b` (2026-12-24). Other agents had uncommitted edits, so line numbers can drift.
Paths are relative to `v2/apps/web/src/` unless they start with `v2/` or `assets/`.

**Evidence labels.** EXECUTED = I ran it in headless Chromium on the real GPU (D3D11) against the dev server on port 4173, at 1524x857 CSS px, DPR 2.52 (a 3840x2160 screen) unless noted. CALC = arithmetic from source constants and image sizes. STATIC = read from source only.

## Answer to the user's report

No image failed to load. The faults are in how art is drawn:

1. Fight art is drawn at about half its real brightness (P0-1) and soft edges get dark fringes (P1-1).
2. Dao Do halos and icons are shrunk before upload, then enlarged 1.3x to 10.7x (P1-3, P1-4).
3. The WebGL canvas stops at DPR 2 and is stretched on a DPR 2.52 screen (P1-2).
4. The portrait frame is squashed into boxes of the wrong shape (P1-5).
5. The map has its own faults. See `R2_01_map_qiflow_art.md` (white sparkle shard, P0-1; detail chunks running out, P0-3).

## Findings

| ID | Finding | Evidence |
|---|---|---|
| P0-1 | Fight art drawn far too dark | EXECUTED |
| P1-1 | Dark fringes on soft-edged fight sprites | EXECUTED |
| P1-2 | WebGL canvas capped at DPR 2, never re-read | EXECUTED (cap), STATIC (stale DPR) |
| P1-3 | Dao Do halos decoded at 128 px from 512 px art | CALC + screenshot |
| P1-4 | Dao Do medallions decoded at half size, no mipmaps | CALC |
| P1-5 | Portrait frame squashed | EXECUTED |
| P1-6 | First music and ambience fade starts at full volume | EXECUTED |
| P1-7 | War and calamity music cannot play on the map | STATIC |
| P1-8 | Dao Do allocate and respec are silent | STATIC |
| P1-9 | Six windows still skip the opening FX frames | STATIC + CALC |
| P2-1..13 | See below | mixed |

### P0-1. Fight art is drawn far too dark

- **Proof:** textures are tagged `SRGBColorSpace` (`render/fight/fight_scene_layers.ts:49, 64`; `render/fight/fighter_visual.ts:258, 336, 355`), so the GPU converts them to linear. No file under `render/fight/` contains `colorspace_fragment` (0 matches; `dao_do` and `map` have it), so linear values reach the screen unconverted.
- **EXECUTED:** the shipped `PortraitCardVisual`, frame and rim hidden, over the same crop of the same file: rendered mean RGB **76.8 / 71.7 / 70.2**, source **135.8 / 132.7 / 132.8**.
- **Affects:** portraits, frames, backdrop, flipbooks, projectile sprites, props and every other textured custom fight shader.
- **Fix:** in custom fight shaders, sample sRGB values unchanged, because their palette constants are already authored as sRGB.
  1. `fighter_visual.ts:258, 336, 355`: use `THREE.NoColorSpace`.
  2. `fight_scene_layers.ts:30`: add a parameter `colorSpace: "raw" | "srgb"` to `uploadOwnedImageTexture`, used at `:49` and `:64`.
  3. `fight_scene.ts:312-332`: pass `"srgb"` only for textures bound to `MeshBasicMaterial` (companion, xianxia rig, tribulation vortex/pillar/seal, status auras: `fight_mesh_bank.ts:44-54`), which already convert on output. Pass `"raw"` for the rest, and include the mode in the `textureCache` key.
  4. Do **not** simply add `#include <colorspace_fragment>`: it would also brighten the sRGB palette constants.
- **Accept when:** the mean of a rendered portrait is within 3 levels of its source crop, and companion and tribulation art look unchanged.

### P1-1. Dark fringes on soft-edged fight sprites

- **Proof:** `render/fight/fight_scene_layers.ts:42` calls `createImageBitmap(img, { imageOrientation: "flipY" })`. The default premultiplies alpha, and the materials then multiply by alpha again.
- **EXECUTED:** a 50% white texel over white gives **191** on this path and **255** on the plain image path.
- **Fix:** `createImageBitmap(img, { imageOrientation: "flipY", premultiplyAlpha: "none" })`, as `render/dao_do/medallion_atlas.ts:319` does.

### P1-2. WebGL canvas capped at DPR 2

- **Proof:** `render/webgl_host.ts:62`: `Math.min(window.devicePixelRatio || 1, 2)`.
- **EXECUTED:** at DPR 2.52 the canvas is 3048x1714, stretched to 3840x2160 (**1.26x**). Map, Dao Do and fight all share it.
- **Also (STATIC):** DPR is read only in the constructor. `syncSize` (`:197-205`) never updates it, so browser zoom or moving to another monitor leaves the wrong resolution.
- **Fix:** add `pickPixelRatio(w, h)` returning `min(devicePixelRatio, 3, sqrt(8.3e6 / (w * h)))`, which allows full 4K. Call `renderer.setPixelRatio` with it in both the constructor and `syncSize`, and listen for `matchMedia("(resolution: ...)")` changes. Measure frame time at 4K first: it draws 1.59x the pixels.
- Same cap at `ui/widgets/HistoricalChartCanvas.tsx:158`.

### P1-3. Dao Do halos are 128 px copies of 512 px art

- **Proof:** `render/dao_do/medallion_tables.ts:11` `HALO_TARGET_SIZE = 128`, used at `medallion_atlas.ts:514`. All 60 `assets/vfx/dao_do/daodo_halo_*.webp` files are 512x512.
- **CALC:** the Start halo covers about 511 physical px at the opening zoom (**4x** upscale) and **10.7x** at maximum zoom. The screenshot shows clear square pixels.
- **Fix:** set it to 512. With the 32-entry LRU that is about 32 MiB at worst; 256 costs about 8 MiB but still leaves 2x at opening zoom. Correct the comments at `medallion_atlas.ts:9, 449` and `halo_mesh.ts:7`.

### P1-4. Dao Do medallions are decoded at half size

- **Proof:** `medallion_tables.ts:10` `SHEET_SCALE_FACTOR = 0.5` (uncommitted; HEAD has 0.28). `medallion_atlas.ts:349-350` turns mipmaps off.
- **CALC at DPR 2.52:**

| Frame | Source px | Upscale at zoom 36: 0.5 / 0.28 | Upscale at zoom 96: 0.5 / 0.28 |
|---|---|---|---|
| road | 64 | 1.50 / 2.68 | 4.01 / 7.15 |
| small | 96 | 1.29 / 2.29 | 3.43 / 6.12 |
| notable | 128 | 1.45 / 2.58 | 3.86 / 6.88 |
| capability | 144 | 1.45 / 2.59 | 3.86 / 6.90 |
| keystone | 208 | 1.41 / 2.52 | 3.77 / 6.73 |
| start | 224 | 1.45 / 2.59 | 3.87 / 6.90 |

- **Fix:** scale 1.0. The four sheets (2048 x 4032, 4096, 4096, 1888) need about 110 MiB, or about 147 MiB with mipmaps. Turn on `generateMipmaps` with `LinearMipmapLinearFilter`, and check cell padding for bleed at low mips. Correct the stale "0.28x" at `medallion_atlas.ts:8`.
- **Limit:** even at 1.0, maximum zoom is still about 1.7-2.0x. Fixing that needs larger source icons or a lower maximum zoom.

### P1-5. Portrait frame squashed

`frame_portrait_realm_{0..4}.png` is 320x426 (aspect 0.751) and is forced to fill other shapes.

| Place | Drawn at | Off aspect | Lines | Evidence |
|---|---|---|---|---|
| Character window | 148x138 | 43% | `ui/windows/character/CharacterPortraitFrame.tsx:45-46, 95` | EXECUTED |
| HUD portrait, every screen | 88x110 | 6-7% | `ui/hud/PlayerPortraitDock.tsx:109-117`; `theme/rosewood.css:599-602` | EXECUTED |
| Companion picker | 38x38 | 33% | `ui/overlays/CompanionMaterialPicker.tsx:361-364` | CALC |
| Succession heirs | 52x52 over a round portrait | 33% | `ui/windows/succession/route.tsx:494` | CALC |

- **Cause in the Character window:** `maxHeight: 142` defeats `aspectRatio: "4 / 5"` because `width` is 100%.
- **Fix:** Character: `height: 142, width: "auto", aspectRatio: "320 / 426", margin: "0 auto"`. HUD box: 90x120. Companion: 38x51. Succession: a 39x52 rectangular portrait, or a real ring asset, since the "realm ring" is a rectangular frame.

### P1-6. The first music and ambience fade starts at full volume

- **Proof:** `audio/stream_deck.ts:194-200` reads `gainNode.gain.value` straight after scheduling `setValueAtTime(0, now)`. A new gain node still reports its default, 1, until audio is processed. The code then schedules 1 and ramps from there. The callers are `audio/ambience_director.ts:288-290` and `audio/music_director.ts:448-450`.
- **EXECUTED** (director built before the audio context, as in the app). Calls recorded on the new deck: `set 0, set 1, set 0, set 1, ramp to 0.398 over 2.5 s`. Measured gain: 1 -> 0.90 -> 0.70 -> 0.52 -> 0.398. Same result with a 600 ms wait first.
- **Effect:** ambience starts about 8 dB too loud. By the same code, the first music track jumps in with no fade (music itself not run). Later crossfades are correct: 0 -> 0.398 and back, linear, twice.
- **Fix:** do not read `.value`. Store the ramp in the deck (`from`, `to`, `startSec`, `endSec`), compute the current gain from `ctx.currentTime`, and set all four in `ensureGraph` (`:109`) and `setGain`.
- **Guard:** a fake context whose `gain.value` stays 1 must still produce a ramp from 0.

### P1-7. War and calamity music cannot play on the map

- **Proof:** `ui/hud/TopHudBar.tsx:139-144` sends only `onTitleScreen`, `season`, `sectKey` and `placeName`. `audio/audio_runtime.ts:130-131` and `audio/music_selector.ts:47, 55` are ready for `atWar` and `inCalamity`, but nothing sets them, and no `at_war` / `in_calamity` field exists in `v2/crates/sim-session/src/views`. Biome, region, climate and temperature are not sent either.
- **Fix:** add `player_at_war: bool` and `in_calamity: bool` to `WorldSummaryView` (Rust + generated TypeScript), then pass both in `updateAudioWorldContext` and add them to the effect's dependencies.

### P1-8. Dao Do allocate and respec are silent

- **Proof:** `ui/windows/dao_do/` has 0 calls to `playGameSfx` or `playUiCue`. `DaoDoScreen.tsx:413` (`handleAllocate`) and `:414` (`handleRespec`) only run commands and visuals.
- **Fix:** on success in `handleAllocate`, play one cue for the highest frame in the plan: keystone `sfx_daodo_keystone_awaken`, notable `sfx_daodo_notable_unlock`, otherwise `sfx_daodo_mark_allocate`. In `handleRespec`, play `sfx_respec_meridian_clear` on success. Play `sfx_way_unlock_guqin` when a Way opens, and `refusal` on failure.

### P1-9. Non-combat FX still skip their opening frames

- **Proof:** the controller now has its own animation loop (`render/fx/non_combat_fx.ts:343-373`), but screens still jump ahead by hand: `advance(0.18)` at `ui/windows/abode/route.tsx:135`, `auction/route.tsx:102`, `refining/route.tsx:100`, `succession/route.tsx:119`, `talismans/route.tsx:91`, `tribulation/route.tsx:92, 111`, and `advance(0.14)` at `tribulation/route.tsx:75`.
- **CALC:** a 1.1 s, 16-frame effect starts at about frame 2.6, so frames 0-1 never show.
- **Fix:** delete all eight calls.

### P2

1. **Flipbooks upscaled.** Fight sheets are 1024x1024 (256 px per frame), drawn at scale 3.2, or 5.2 at KO (`render/fight/vfx_timeline.ts:430`): about 780-1270 physical px, **3.0-4.9x** (CALC). Non-combat FX are about 2.9-3.5x. The fight portrait frame is about 2.3x. Fix: 2048 px sheets for the most used effects, 640 px wide frames.
2. **Pale box around both fight portraits.** The rim quad is 1.055x the card (`fighter_visual.ts:305`) and always on at strength 0.45 (`:314`), so its outer line falls outside the ornate frame. Visible in the screenshot; cause STATIC. Fix: size it to the card and show it only on a hit or active turn.
3. **"-0!" floats for zero-damage crits** (`vfx_timeline_scan.ts:225-242`; seen on screen). Fix: skip damage and crit numbers when `amount <= 0`.
4. **Fight prop covers the defeated fighter's face at KO** (seen on screen; `vfx_timeline.ts:431`). Fix: hide props when `koActive`.
5. **Stretched button plaques.** `plaque_cinnabar.png` (96x49) on the 264x44 End Turn button: 6.9x sideways (`theme/rosewood.css:690-691`). `plaque_wood.png` on 34x34 buttons: 1.75x (`:418-419`). Fix: `border-image` nine-slice.
6. **Low-resolution banners.** Talismans, auction and refining headers 3.9x; codex 3.5x; news 2.3x; abode monument 2.8x (EXECUTED). Fix: wider art, or cap the banner width. `64x64` element and tie icons at 32 px in the wiki are only 1.26x.
7. **Dashboard values still invented** (`ui/windows/fight/fight_dashboard_data.ts`). `:511` Formation Power is `qi_reserve_share * 10 + filled * 2`. `:530` the foe's "diagram" is made from observed art order. `:321` the Ward stat uses the end-of-fight total from the start. `:407` untyped hits are labelled with the foe's root element. `:281` every belt pill shows one herb icon. Fix: send real fields, or hide the row.
8. **Music duck releases about twice as fast in fights.** `audio/audio_runtime.ts:432` and `audio/sfx_mixer.ts:385` both call `stepDuck`. Remove the mixer call.
9. **Cue cooldowns can expire early.** `audio/cue_router.ts:112-120` adds the full step even when `advanceFromWallClock` (`:122-131`) already counted part of it. Fix: when `nowFn` exists, `step` should only call `advanceFromWallClock()`.
10. **Cues with no caller found:** `breakthrough_fail`, `tribulation_fail`, `beast_tame`, `achievement_unlock`, `sfx_gp_pledge`, `sfx_gp_stage_complete`, `sfx_gp_setback`, `sfx_trade_spirit_stones`, `sfx_sect_rank_bell`, `sfx_dao_companion_guzheng`. A literal and alias search; cue names computed at run time could be missed. A refused or failed tribulation command plays only the generic `refusal` sound (`ui/windows/tribulation/route.tsx:113-115`). `alert_warn` plays only in `FormationBoard.tsx:112, 136`.
11. **Tribulation success burst can be dropped.** The `breakthrough` flash at `tribulation/route.tsx:110` is refused if the command returns within `MIN_FLASH_GAP_MS = 340` (`non_combat_fx.ts:96, 221`) of the opening flash. `succession/route.tsx:116` and `tribulation/route.tsx:109` also trigger the breakthrough stinger for plain rewards.
12. **Reduced motion ignored in six windows:** `new NonCombatFxController(false)` at `abode:103`, `auction:68`, `refining:67`, `succession:74`, `talismans:58`, `tribulation:69`. Pass the user's setting.
13. **Lost WebGL context likely leaves art blank.** Images are dropped after upload (`fight_scene_layers.ts:54`, `medallion_atlas.ts:361`), and `onContextRestored` (`webgl_host.ts:52-55`) only redraws. Fix: remount the active scene on restore. STATIC, not triggered.

## F7 fix verification

| Fix | Verdict | Evidence |
|---|---|---|
| Cue router wall-clock recovery | **Holds**, with P2-9 | STATIC `cue_router.ts:122-131`, `audio_runtime.ts:428-467` |
| Smooth fade-out | **Holds** | EXECUTED |
| Smooth fade-in | **Fails on first play** (P1-6) | EXECUTED |
| `AmbienceDirector.stepRotation()` | **Holds** | Pump wiring STATIC; two forced rotations EXECUTED |
| All 28 `sim-combat` event kinds | **Holds** | STATIC `combat_cues.ts:418-557`, exhaustive `never` |
| `breakthrough_success` stinger | **Holds**, over-triggers (P2-11) | STATIC `audio_runtime.ts:369-371` |
| War / calamity music on the map | **Not fixed** (P1-7) | STATIC |
| Dao Do allocation SFX | **Not fixed** (P1-8) | STATIC |
| UV Y-flip in 7 fight shaders | **Holds** | STATIC `backdrop_and_ui.ts:228, 367`; `common.ts:59`; `strokes_and_proj.ts:356, 406-411`; `fields.ts:274, 312` |
| Portrait-aligned VFX and number anchors | **Holds** | STATIC `fight_scene.ts:134-150, 339-353` + screenshot |
| `loadFighters()` GPU leak | **Holds** | EXECUTED: 8 rematches, textures steady at 17, geometries at 8; 20 mount cycles end at 0 / 0 |
| Ward hit-ripple uniforms | **Holds** | STATIC `vfx_timeline_scan.ts:277-298`, `fight_scene.ts:439-446` |
| Real Block / Crit / Dry-at | **Holds**; other values invented (P2-7) | STATIC `fight_dashboard_data.ts:321-327, 462-467` |
| FX animation loop | **Loop holds, manual skips remain** (P1-9) | STATIC |
| Halo LRU and `di-sheet-3` first | **Holds**; resolution too low (P1-3) | STATIC `medallion_atlas.ts:369, 455-544`; live: 4 of 4 sheets loaded |

## Coverage and limits

- Opened live: the map and 22 windows, plus the Character, Market, Wiki, Sect, Provinces, Rankings, Quests and Beasts tabs. 0 broken images, no HTTP error responses. 1,003 literal asset URLs checked; none missing apart from a doc comment.
- **Not opened:** sub-tabs in Economy, World Legends and Codex (my selector matched none); overlays such as Game Menu, God Mode, Perk Picker and Companion Picker; tribulation and succession windows.
- The practice duels all lasted 1,530 ms, so longer fights and their effects were not watched.
- No fix was applied or tested. The project's test suite was not run. Firefox and Electron were not tested. Sound was measured, not listened to.
- GPU memory figures are arithmetic.
- The dev server stopped before the end of the audit; I had not started it and did not stop it.
