RAW_INPUT: P0=2 P1=28 P2=32 P3=30
ROOT_CAUSES: P0=2 P1=19 P2=23 P3=24 FALSE_POSITIVES=6 DUPLICATES_MERGED=18

# Round 6 Consolidated Root-Cause Report — Lane `RC6_07` (Render & Audio)

- **Audit Lane:** `RC6_07` (`v2/apps/web/src/render/**`, `v2/apps/web/src/audio/**`, `v2/apps/web/src/ui/hud/{MapFloatingLabels.tsx,MapLensPopover.tsx,MapBottomBar.tsx}`, `v2/apps/web/src/ui/overlays/MapContextMenu.tsx`)
- **Raw Reports Interrogated (10):**
  - Primary (5): `R6_N15.md` (`14`), `R6_H15.md` (`24`), `R6_N16.md` (`12`), `R6_H16.md` (`23`), `R6_X01.md` (`14`)
  - Cross-cutting slices (5): `R6_N17.md` (`2`), `R6_H17.md` (`2`), `R6_N18.md` (`0`), `R6_H18.md` (`0`), `R6_N19.md` (`1`)
- **Conservation Check:** `68 (ROOT_CAUSES: 2+19+23+24) + 6 (FALSE_POSITIVES) + 18 (DUPLICATES_MERGED) = 92 === RAW_INPUT (2+28+32+30)`
- **Oracle & Live Verification:** Every raw finding was verified directly against live v2 TypeScript/GLSL/Rust files, `assets/data/*.json`, `assets/l10n/ui/*.po`, and v1 oracle (`C:\Users\xphuo\IdeaProjects\my-game-oracle\`).

---

## 1. Executive Summary & `[REGRESSION]` vs `[PRE-EXISTING]` Split

| Severity | Root Causes | `[REGRESSION]` | `[PRE-EXISTING]` | Sub-Lane `7A` | Sub-Lane `7B` | Pure Handoff (`5C`/`8A`/`8B`) |
|---|---:|---:|---:|---:|---:|---:|
| **P0** | 2 | 0 | 2 | 0 | 2 | 0 |
| **P1** | 19 | 13 | 6 | 10 | 8 | 1 |
| **P2** | 23 | 12 | 11 | 10 | 9 | 4 |
| **P3** | 24 | 3 | 21 | 8 | 16 | 0 |
| **Total** | **68** | **28** | **40** | **28** | **35** | **5** |

- **In-Lane Verified Root Causes (`7A` + `7B`):** **63** (`P0=2`, `P1=18`, `P2=19`, `P3=24`)
  - **`7A` (Map, WebGLHost, SpikeScene, Map HUD/ContextMenu):** `28` (`P0=0, P1=10, P2=10, P3=8`; `13` `[REGRESSION]`, `15` `[PRE-EXISTING]`)
  - **`7B` (Fight, Dao Do, Non-Combat FX, ResourceScope, Audio):** `35` (`P0=2, P1=8, P2=9, P3=16`; `12` `[REGRESSION]`, `23` `[PRE-EXISTING]`)
- **Pure Cross-Crate Handoffs (zero files in `7A`/`7B`):** **5** (`P0=0, P1=1, P2=4, P3=0`; `3` `[REGRESSION]`, `2` `[PRE-EXISTING]`) — plus **9** hybrid in-lane root causes (`RC607-P0-01`, `RC607-P1-08`, `RC607-P1-10`, `RC607-P1-12`, `RC607-P1-18`, `RC607-P2-03`, `RC607-P2-05`, `RC607-P2-10`, `RC607-P3-23`) with explicit partner contracts in `5B`/`5C`/`8A`/`8B`.
- **Severity Re-Grades Applied (2):**
  1. `R6_H15 P1-4` → **`P2`** (`RC607-P2-04`, merged with `R6_N15 F-11` and `R6_H15 P2-4`): missing `MapContextMenu` oracle actions/preconditions (`Teleport`, `Tile Details`, self-travel guard, `can_blink`, `Open Abode` on occupied settlements). Rust validates all ops safely with no crash/data corruption; Travel/Abode remain functional via panels.
  2. `R6-N17-P1-05` (`lensMenuOpen` slice) → **`P2`** (`RC607-P2-22`, merged with `R6_H17 F-08`): `use_shell_hotkeys.ts:148-152` early Escape bypass fires only when `MapLensPopover` is open simultaneously with a higher modal/input/tooltip (the broader `openWindows` half of `R6-N17-P1-05` belongs to `RC6_08`/`8A`).

---

## 2. Wave 13 Disjoint Sub-Lane Partition (ZERO Shared Files)

| Sub-Lane | Exclusive File Ownership | Root Causes Assigned |
|---|---|---|
| **`7A`** | `v2/apps/web/src/render/webgl_host.ts`<br>`v2/apps/web/src/render/spike_scene.ts`<br>`v2/apps/web/src/render/map/**`<br>`v2/apps/web/src/ui/hud/MapFloatingLabels.tsx`<br>`v2/apps/web/src/ui/hud/MapLensPopover.tsx`<br>`v2/apps/web/src/ui/hud/MapBottomBar.tsx`<br>`v2/apps/web/src/ui/overlays/MapContextMenu.tsx` | **28 total:** `P1-01`..`P1-10` (10), `P2-01`..`P2-10` (10), `P3-01`..`P3-08` (8) |
| **`7B`** | `v2/apps/web/src/render/resource_scope.ts`<br>`v2/apps/web/src/render/fight/**`<br>`v2/apps/web/src/render/dao_do/**`<br>`v2/apps/web/src/render/fx/**`<br>`v2/apps/web/src/audio/**` | **35 total:** `P0-01`..`P0-02` (2), `P1-11`..`P1-18` (8), `P2-11`..`P2-19` (9), `P3-09`..`P3-24` (16) |
| **Cross-Crate Handoffs** (Out of `7A`/`7B`) | `v2/crates/sim-api/src/host_views.rs` (`5C`), `view_dao.rs` (`5B`/`5C`)<br>`v2/apps/web/src/App.tsx`, `TopHudBar.tsx`, `shell_nav_effects.ts`, `use_shell_media.ts`, `use_shell_hotkeys.ts`, `ShellWindowHosts.tsx`, `PerkPickerOverlay.tsx` (`8A`)<br>`v2/apps/web/src/ui/windows/fight/FightScreen.tsx`, `tribulation/abode/refining/talismans` FX routes (`8B`) | **5 pure:** `P1-19`, `P2-20`, `P2-21`, `P2-22`, `P2-23`<br>**9 hybrid partner halves:** see §3 & §9 |

**File Intersection Verification (`7A` ∩ `7B`):** `∅` (strictly disjoint; zero overlapping paths or barrel modules).

---

## 3. Cross-Worker Swarm Interface Contract Table

| Contract ID | Producers ↔ Consumers | Root Causes | Exact Wire / API / Ownership Contract |
|---|---|---|---|
| **IF-01: Map Strategic Lens IDs & `diplomatic` Metric** | `5C` (`host_views.rs:309-358`, `MapProvinceCell`) ↔ `7A` (`map_palettes.ts`, `map_scene.ts`, `MapBottomBar.tsx`, `MapLensPopover.tsx`) | `RC607-P1-08` | Standardize canonical lens IDs across Rust & TS (with backward-compatible alias decoding on both sides): `sect_realms`, `geography` (aliases: `terrain`, `biomes`), `qi_density`, `population` (alias: `development`), `tax_base`, `great_projects`, `danger_beasts` (aliases: `danger`, `qi_danger`), `trade_routes` (aliases: `trade`, `goods`), `diplomatic` (aliases: `diplomatic_war`, `wars`), `calamity` (alias: `calamities`). Rust `host_views.rs` populates `metric_norm` for `diplomatic` (war/feud/ally/neutral encoding) and `calamity` (real hazard weight), and returns canonical `lens_id`. `7A` removes `sect_realms` collapse in `normalizeLensId()`, shades `diplomatic` from `metric_norm` (not a 34% blue-wash over `color_slot`), renders active-lens legend in `MapBottomBar` Row 1, and binds `Shift+1..0`. |
| **IF-02: Map Sovereign Holder IDs, Localized Labels & Traveler Metadata** | `5C` (`host_views.rs:155-260`, `MapProvinceCell`, `MapSnapshotView`, `MapTravelerCluster`) ↔ `7A` (`map_border_lines.ts`, `map_labels.ts`, `map_markers.ts`) | `RC607-P1-10`, `RC607-P2-03`, `RC607-P2-05` | 1. Add optional `owner_sect_id?: string \| null` / `region_holder_id?: string \| null` on `MapProvinceCell` so `borderKind()` compares true holder identity instead of modulo-4 `color_slot` (`10..13`).<br>2. Add optional `sect_labels?: Record<string, string>` and `region_labels?: Record<number, string>` (or locale-resolved `name`/`name_han` from `world_continent.json` + live renamed sects) on `MapSnapshotView` so `7A` drops hardcoded Vietnamese-only `SLOT_SECT_META`/`REGION_DISPLAY_NAMES` (`zh_CN` renders Hanzi `name_han`, EN follows `han-viet-terminology.md` + dynamic renames).<br>3. Add optional `lead_realm_tier?: number` and `route_tiles?: [number, number][]` on `MapTravelerCluster` for `7A` medallion realm jewel & Bezier travel arcs (gracefully falls back if absent). |
| **IF-03: `onTitleScreen` Audio Context & World Climate** | `7B` (`audio_context.ts:96`) ↔ `8A` (`shell_nav_effects.ts:88`, `TopHudBar.tsx:166-177`, `use_shell_media.ts:189-196`) ↔ `5C` (`WorldSummaryView`) | `RC607-P1-12`, `RC607-P2-21` | **Strict `onTitleScreen` Truth Table (`7B` `audio_context.ts:96`):**<br>`const onTitleScreen = shell.onTitleScreen === undefined && world.onTitleScreen === undefined ? true : shell.onTitleScreen === true \|\| world.onTitleScreen === true;`<br>— Both `undefined` (cold boot) → `true` (preserves `RC507-P0-01`).<br>— Either `shell.onTitleScreen === true` (`title_new_game` open) OR `world.onTitleScreen === true` (`!worldLoaded`, e.g., Load-Save modal from Title) → `true`.<br>— Only `false` when world is loaded (`world.onTitleScreen === false`) AND title overlay is closed (`shell.onTitleScreen !== true`).<br>**`8A` ownership:** Delete duplicate `updateAudioWorldContext` in `TopHudBar.tsx:166-177` and delete stale non-reactive `document.querySelector('[data-testid="overlay-title_new_game"]')` checks; `use_shell_media.ts` is the sole emitter of `world.onTitleScreen = !worldLoaded` and climate fields; `shell_nav_effects.ts` emits only `shell.onTitleScreen = ids.includes("title_new_game")`.<br>**`5C` climate fields:** Add `biome`, `region_name`, `climate_band`, `temp_c` to `WorldSummaryView` so `use_shell_media.ts` forwards them to `AmbienceDirector` for non-winter `winter_peaks`. |
| **IF-04: Shell Map Lifecycle, Hotkeys & Perk SFX** | `7A` (`map_host.ts`, `MapLensPopover.tsx`, `MapContextMenu.tsx`) / `7B` (`audio_runtime.ts`) ↔ `8A` (`App.tsx`, `use_shell_hotkeys.ts`, `ShellWindowHosts.tsx`, `PerkPickerOverlay.tsx`) | `RC607-P1-19`, `RC607-P2-02`, `RC607-P2-07`, `RC607-P2-10`, `RC607-P2-20`, `RC607-P2-22` | 1. **`App.tsx` (`8A`):** Sync `setReducedMotion`, `setColorblind`, `setSnapshot` *after* `mountMapHost` assigns `mapHostRef.current` (inside the mount effect + reactive sync effects keyed on `hostReady`).<br>2. **On-demand Map Loop (`7A`+`8A`):** `7A` exposes `mapHost.setLoopPaused(paused: boolean)` and skips RAF when `paused` or static under `reduced_motion`; `8A` passes `setLoopPaused(activeFullScreenRoute !== null)` for the 6 opaque non-WebGL full-screen routes.<br>3. **`MapLensPopover` Escape (`7A`+`8A`):** `8A` removes the early `if (s.lensMenuOpen)` return in `use_shell_hotkeys.ts:148-152` and registers `MapLensPopover` in `EscRouter` below modal dialogs/inputs; `7A` adds outside-click dismissal, focus trap, and `locale` prop.<br>4. **`PerkPickerOverlay.tsx:154` (`8A`):** Replace `playGameSfx("breakthrough")` with `playGameSfx("daodo_keystone_awaken")` (mapped by `7B` to `sfx_daodo_keystone_awaken` without firing the 24 s breakthrough music stinger). |
| **IF-05: Fight Wall-Clock Flash Cap, `reduced_motion`, & Single-Budget SFX Preload** | `7B` (`palette.ts`, `vfx_timeline.ts`, `fight_scene.ts`, `backdrop_and_ui.ts`, `audio_runtime.ts`, `combat_cues.ts`) ↔ `8B` (`FightScreen.tsx`, 4 non-combat FX routes: `tribulation`, `abode`, `refining`, `talismans`) | `RC607-P0-01`, `RC607-P0-02`, `RC607-P1-18`, `RC607-P2-23` | 1. **Wall-Clock Flash Cap:** `7B` adds `playbackSpeed?: number` (default `1`) to `EvalFrameOptions` / `clampFlashEvents` (effective sim window = `FLASH_WINDOW_MS * Math.max(1, playbackSpeed)`) AND adds a live wall-clock `FlashSafetyLimiter` (`performance.now()`, `<= 3` in `1000 ms`) on `FightScene.setPlaybackSpeed(effectiveSpeed)`. `8B` (`FightScreen.tsx:385-456`) computes `effectiveSpeed = speed * paceMult` (`1.0`..`5.8`) and passes it to both `FightScene.setPlaybackSpeed` and `evalFightFrame`.<br>2. **`reduced_motion` (`Calm`):** `7B` disables all additive/KO flipbooks (`imp_ko_heaven_shatter`, `t3_*`, `trib_tk_*`), freezes non-additive heal at `progress = 0.48` (`opacity <= 0.35`), and multiplies `vfx_ward_mandala` `shatterFlash` by `motionOn`. `8B` stops overwriting OS `prefers-reduced-motion: reduce` with `settingsReply.reduced_motion = false` in `FightScreen.tsx:102,220-221,588` and the 4 FX routes (use `osReducedMotion \|\| settings.reduced_motion`, and persist explicit `Calm` toggle).<br>3. **Single-Budget Combat SFX Preload:** `8B` (`FightScreen.tsx:118`) computes `const preloadStems = collectFightPreloadStems(logRows, recipes, isTribulation)` and passes `{ isTribulation, preloadStems }` into `createLiveCombatSfxMixer`, deleting the duplicate `preloadMany` at `FightScreen.tsx:136`. `7B` trims fallback preload in `audio_runtime.ts:285-296` to `CINEMA_OPENING_STEMS` only when `preloadStems` is omitted and protects `ui/*` cues from LRU eviction in `sfx_loader.ts`. |
| **IF-06: Optional Dao Way Element Metadata** | `5B`/`5C` (`v2/crates/sim-api/src/view_dao.rs:249-270`, `DaoWayGraphView`) ↔ `7B` (`dao_do/way_graph.ts:342`) | `RC607-P3-23` | Add optional `element?: string \| null` to `DaoWayGraphView`; `7B` forwards `view.element ?? null` into `wayMeta.element` instead of hardcoding `null`. Non-blocking P3. |

---

## 4. Tight-LOC Split Watchlist (`<= 600` TS/TSX Ceiling)

All files in `7A`/`7B` currently pass `<= 600` LOC, but **14 files sit at `508–599` LOC**. Workers MUST split flagged red-zone files **before** applying Wave 13 feature/bug edits to stay strictly `<= 600` LOC.

| File | Sub-Lane | Live LOC | Headroom | Wave 13 Edit Pressure | Mandatory Pre-Edit Split Seam |
|---|---|---:|---:|---|---|
| `v2/apps/web/src/render/map/map_scene.ts` | `7A` | **599** | **1** | **CRITICAL** (`P1-05`, `P1-08`, `P2-01`, `P2-10`, `P3-01`, `P3-05`) | Extract pointer/context repick & label projection bridge into `map_scene_interact.ts` (~120 LOC) BEFORE any edit. |
| `v2/apps/web/src/audio/music_director.ts` | `7B` | **597** | **3** | **CRITICAL** (`P1-11`, `P2-12`) | Extract stinger/follow-up state machine (`triggerSpecialStinger`, `consumePendingFollowUp`, `clearStinger`) into `music_stinger_state.ts` (~110 LOC) BEFORE any edit. |
| `v2/apps/web/src/audio/audio_engine.ts` | `7B` | **592** | **8** | **HIGH** (`P2-17`, `P3-09`, `P3-22`) | Extract master bus/compressor chain & media-element tracking into `audio_bus_graph.ts` (~130 LOC) BEFORE any edit. |
| `v2/apps/web/src/render/dao_do/medallion_atlas.ts` | `7B` | **578** | **22** | MEDIUM (`P3-10`) | Extract URL resolver helpers (`resolveWayNodeHaloUrl`, element/chaos lookup) into `medallion_urls.ts` if >590 LOC. |
| `v2/apps/web/src/render/fx/non_combat_fx.ts` | `7B` | **576** | **24** | MEDIUM (`P2-19`) | Keep lifecycle hooks concise or extract flipbook cache coordination into `non_combat_fx_canvas.ts` (currently 300 LOC). |
| `v2/apps/web/src/audio/sfx_mixer.ts` | `7B` | **572** | **28** | MEDIUM (`P2-13`) | Extract tribulation strike/boss dispatch into `sfx_tribulation.ts` (~90 LOC) to cleanly implement oracle parity. |
| `v2/apps/web/src/render/dao_do/dao_scene.ts` | `7B` | **560** | **40** | LOW (`P3-11`, `P3-21`) | Safe for 2-line fixes; watch ceiling. |
| `v2/apps/web/src/render/fight/vfx_timeline.ts` | `7B` | **555** | **45** | **HIGH** (`P0-01`, `P0-02`) | Extract flipbook `reducedMotion` gating & frame clamping into `vfx_flipbook_eval.ts` (~80 LOC) if approaching 590 LOC. |
| `v2/apps/web/src/ui/overlays/MapContextMenu.tsx` | `7A` | **548** | **52** | **CRITICAL** (`P1-05`, `P1-06`, `P1-07`, `P2-04`, `P2-07`, `P2-08`, `P3-08`) | Extract action-eligibility predicates & `.po` label helpers into `map_context_actions.ts` (~140 LOC) BEFORE editing. |
| `v2/apps/web/src/audio/combat_cues.ts` | `7B` | **547** | **53** | MEDIUM (`P1-18`, `P2-16`) | Monitor; extract `collectFightPreloadStems` to `combat_preload.ts` if >585 LOC. |
| `v2/apps/web/src/render/dao_do/halo_mesh.ts` | `7B` | **531** | **69** | LOW (`P1-14`) | Safe for 1-line `smoothstep` fix. |
| `v2/apps/web/src/render/fight/fight_scene.ts` | `7B` | **530** | **70** | MEDIUM (`P0-01`, `P2-14`, `P3-13`) | Safe; extract wall-clock `FlashSafetyLimiter` into `flash_safety.ts` (~60 LOC) to keep `fight_scene.ts` lean. |
| `v2/apps/web/src/render/dao_do/node_mesh.ts` | `7B` | **512** | **88** | NONE | Monitor only. |
| `v2/apps/web/src/render/fight/fighter_visual.ts` | `7B` | **508** | **92** | NONE | Monitor only. |
| *(Watch)* `v2/apps/web/src/audio/audio_runtime.ts` | `7B` | **477** | **123** | **HIGH** (`P1-11`, `P1-18`, `P2-15`, `P2-17`, `P3-09`) | Safe headroom, but avoid bloating past 560 LOC; delegate late-load voice caps to `ActiveBufferTracker`. |

---

## 5. Verified P0 Root Causes (2 — Both `7B` `[PRE-EXISTING]`)

### `RC607-P0-01` `[PRE-EXISTING]` — Fight `<= 3 flash/s` photosensitivity cap runs in simulation `tMs` instead of wall-clock time
- **Sub-Lane:** `7B` (+ Partner Handoff `8B`: `FightScreen.tsx`)
- **Raw Sources:** `R6-X01-01` (P0)
- **Live Evidence & Oracle Proof:**
  - `v2/apps/web/src/render/fight/palette.ts:125-174` (`clampFlashEvents`) checks `ts - prev < FLASH_WINDOW_MS` (`1000`) directly on simulation-log timestamps `tMs`, invoked from `v2/apps/web/src/render/fight/vfx_timeline.ts:297` with zero playback-speed scaling.
  - `v2/apps/web/src/ui/windows/fight/FightScreen.tsx:385-456` advances `tMs` at `speed * paceMult` (`speed ∈ {1, 2, 4}`, `autoPace` up to `1.45x` → `5.8x` real-time). Thus 3 permitted flashes per 1000 sim-ms become **6 flashes/real-s at `2x`**, **12 flashes/real-s at `4x`**, and **17.4 flashes/real-s at `4x` + Auto-Pace**, breaching the WCAG 2.3.1 / photosensitivity `<= 3 flash/s` hard invariant.
  - Oracle `src/ui/screens/fight_vfx_layer.gd` enforces its 3-flash window against an unscaled real-time wall clock (`_flash_clock_ms`), independent of playback speed.
- **Concrete Fix Spec:**
  1. **`7B` (`palette.ts`, `vfx_timeline.ts`, `fight_scene.ts`):** Add `playbackSpeed?: number` (default `1`, clamped `>= 1`) to `EvalFrameOptions` and `clampFlashEvents`; scale the suppression window to `FLASH_WINDOW_MS * Math.max(1, playbackSpeed)` so `<= 3` flashes ever pass per real wall-clock second even when scrubbing or advancing at `4x * 1.45x`. Additionally add a stateful wall-clock `FlashSafetyLimiter` (`performance.now()`, rolling 1000 ms ring buffer, cap `3`) inside `FightScene` (`setPlaybackSpeed(effectiveSpeed: number)`) as a hard backstop against burst playback or speed toggles.
  2. **`8B` (`FightScreen.tsx:385-456`):** Compute `effectiveSpeed = speed * paceMult` and pass it to `fightScene.setPlaybackSpeed(effectiveSpeed)` and `evalFightFrame(..., { playbackSpeed: effectiveSpeed })`.
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/render/fight/__tests__/flash_safety_wallclock.test.ts`
  - **Test 1 (`clamps sim timestamps by effective playbackSpeed`):** Feed 12 flash candidates spaced 350 sim-ms apart (`0, 350, ..., 3850 ms`) into `clampFlashEvents(ts, 3, { playbackSpeed: 4 })` and `{ playbackSpeed: 5.8 }`. Assert that in EVERY sliding real-time window of `1000 ms` (`[t/speed, t/speed + 1000)`), `allowed.length <= 3`, and at `speed = 1` the first 3 within `[0, 1000)` are preserved.
  - **Test 2 (`FightScene wall-clock FlashSafetyLimiter backstop`):** Drive `FlashSafetyLimiter` with synthetic wall-clock `nowMs` timestamps (`0, 100, 200, 300, 400, 999, 1001`) at `speed = 4` and assert timestamps `0, 100, 200` pass, `300, 400, 999` are rejected (`false`), and `1001` passes.

### `RC607-P0-02` `[PRE-EXISTING]` — Fight `reduced_motion` (`Calm`) fails to suppress 16-frame additive strobe flipbooks and `vfx_ward_mandala` `shatterFlash`
- **Sub-Lane:** `7B` (see also `8B` Handoff `RC607-P2-23` for OS `prefers-reduced-motion` preservation)
- **Raw Sources:** `R6-X01-02` (P0), merged dup `R6_H16 P2-04` (P2)
- **Live Evidence & Oracle Proof:**
  - `v2/apps/web/src/render/fight/vfx_timeline.ts:464-471,546` emits active flipbooks (`imp_ko_heaven_shatter`, Tier-2/3 `t3_*`, Tribulation `trib_tk_*`) without inspecting `opts.reducedMotion`.
  - `v2/apps/web/src/render/fight/fight_scene_layers.ts:130-169` renders those 16-frame `AdditiveBlending` sprites at full opacity (`0.95`–`1.0`) and full frame rate regardless of `reducedMotion`.
  - `v2/apps/web/src/render/fight/shaders/backdrop_and_ui.ts:349-355,427-429` computes `shatterFlash = sin(clamp(sp / 0.24, 0.0, 1.0) * 3.14159265) * 1.15` without multiplying by `motionOn` (`1.0 - step(0.5, uReducedMotion)`), and `v2/apps/web/src/render/fight/vfx_timeline_scan.ts:163-169` never pushes ward-shatter timestamps into `candidateFlashMs`.
  - Oracle `src/ui/screens/fight_vfx_layer.gd:3099-3117` disables additive/strobe flipbooks under `reduced_motion` and freezes calm non-additive effects at a low-opacity static hold.
- **Concrete Fix Spec:**
  1. In `vfx_timeline.ts` (when `opts.reducedMotion === true`): drop all additive/impact/KO/tribulation flipbooks (`imp_*`, `t3_*`, `trib_tk_*`, any entry with `additive === true`), and freeze non-additive heal/calm flipbooks at static `progress = 0.48` with `opacity = Math.min(opacity, 0.35)`.
  2. In `fight_scene_layers.ts`: enforce defensive guard hiding additive flipbook meshes whenever `reducedMotion` is active.
  3. In `shaders/backdrop_and_ui.ts:355,427`: multiply `shatterFlash *= motionOn;`.
  4. In `vfx_timeline_scan.ts:163-169`: push every ward-shatter timestamp into `candidateFlashMs` so rapid repeated ward shatters are gated by `clampFlashEvents` (`<= 3 flash/s`).
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/render/fight/__tests__/reduced_motion_safety.test.ts`
  - **Test 1 (`suppresses additive & KO flipbooks under reducedMotion`):** Evaluate `evalFightFrame` on fixture logs containing `imp_ko_heaven_shatter`, `t3_*`, `trib_tk_*`, and a non-additive heal flipbook with `{ reducedMotion: true }`. Assert `frame.flipbooks.filter(f => f.additive || f.sheet.startsWith("imp_ko") || f.sheet.startsWith("t3_") || f.sheet.startsWith("trib_tk_")).length === 0`, and any remaining non-additive heal flipbook has `progress === 0.48` and `opacity <= 0.35`.
  - **Test 2 (`ward shatterFlash gated by motionOn and counted in candidateFlashMs`):** Assert `WARD_MANDALA_FRAG` multiplies `shatterFlash` by `motionOn` (regex/AST check on shader source) AND assert `scanFightTimeline` on 5 rapid ward-shatter rows within `900 ms` pushes all 5 timestamps into `candidateFlashMs` and yields `<= 3` allowed flashes via `clampFlashEvents`.

---

## 6. Verified P1 Root Causes (19 — `10` in `7A`, `8` in `7B`, `1` in `8A`)

### Sub-Lane `7A` P1s (10)

#### `RC607-P1-01` `[REGRESSION]` — `paper_hi` full-res hysteresis (`6 -> 8`) exceeds `PAPER_HI_BUDGET_BYTES` (`96 MiB`) and destroys ready `0.5x` stand-ins
- **Sub-Lane:** `7A` | **Raw Sources:** `R6_N15 F-01` (P1)
- **Live Evidence:** `v2/apps/web/src/render/map/map_paper_chunks.ts:10,21-22,96-105` sets `PAPER_HI_BUDGET_BYTES = 96 * 1024 * 1024` (`96 MiB`), `FULL_RES_ENTER_CHUNKS = 6` (`88.65 MiB` at `14.77 MiB`/chunk), `FULL_RES_EXIT_CHUNKS = 8` (`118.20 MiB`). When 7 (`103.42 MiB`) or 8 (`118.20 MiB`) chunks are visible inside hysteresis, `v2/apps/web/src/render/map/map_progressive_cache.ts:250-276` (`acquireSlot()`) evicts/destroys the existing ready `0.5x` stand-in (`3.69 MiB`) *before* verifying that `usedBytes + fullChunkBytes <= PAPER_HI_BUDGET_BYTES`, leaving corner chunks permanently blank (`state = "empty"`) or thrashing.
- **Concrete Fix Spec:** (a) Lower `FULL_RES_EXIT_CHUNKS` to `6` (matching `floor(96 MiB / 14.77 MiB) = 6`, with `FULL_RES_ENTER_CHUNKS = 5` for 1-chunk hysteresis strictly within budget), OR compute effective per-chunk scale dynamically from `budgetBytes / visibleCount`; (b) in `acquireSlot()`, verify budget feasibility *before* evicting a ready `0.5x` stand-in and keep the `0.5x` texture bound until the `1.0x` texture finishes uploading (atomic swap).
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/render/map/__tests__/map_progressive_cache_budget.test.ts`
  - **Test:** Drive `MapProgressiveCache` with 7 and 8 simultaneously visible chunks under `PAPER_HI_BUDGET_BYTES = 96 MiB`. Assert (1) `usedBytes <= PAPER_HI_BUDGET_BYTES` at all ticks, (2) zero visible chunks revert to `"empty"` while a ready `0.5x` stand-in exists, and (3) transitioning `6 -> 7 -> 8 -> 5` visible chunks produces zero starvation/thrash loops.

#### `RC607-P1-02` `[REGRESSION]` — Aborted `paper_hi` chunk fetch race poisons `retryAtMs` (+5 s) and kills fresh load
- **Sub-Lane:** `7A` | **Raw Sources:** `R6_H15 P1-1` (P1)
- **Live Evidence:** `v2/apps/web/src/render/map/map_progressive_cache.ts:213-220,304-345` guards async `.catch()` only by `if (slot.key !== key) return;`. When a visible chunk is evicted/aborted (`ctrl.abort()`) and immediately re-requested with the same `key` on pan-back, the aborted first fetch's rejection runs against the reused slot (`slot.key === key`), sets `slot.retryAtMs = now + 5000`, resets `slot.state = "empty"`, and destroys the fresh load.
- **Concrete Fix Spec:** Add a monotonically incrementing `slot.loadGen` counter bumped on every `abort`/evict/start; check `if (slot.loadGen !== myGen || ctrl.signal.aborted) return;` in both `.then()` and `.catch()`, and never apply `retryAtMs` penalties to `AbortError` / aborted controllers.
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/render/map/__tests__/map_progressive_cache_abort_race.test.ts`
  - **Test:** Start fetch #1 for chunk `key="c_0_0_full"`, abort/evict it, immediately re-request `"c_0_0_full"` (fetch #2), resolve fetch #1 with a rejection, then resolve fetch #2 with a bitmap. Assert `slot.retryAtMs === 0`, fetch #2 is NOT cancelled, and final slot state is `"ready"` with fetch #2's texture.

#### `RC607-P1-03` `[REGRESSION]` — `7A` GLSL ES 3.00 / WebGL2 Undefined Behavior: 20 reversed `smoothstep(hi, lo)` calls + non-uniform `fwidth(r)` after `discard`
- **Sub-Lane:** `7A` | **Raw Sources:** `R6_N15 F-02` (P1)
- **Live Evidence:** GLSL ES 3.00 §8.3 declares `smoothstep(edge0, edge1, x)` undefined when `edge0 >= edge1`, and §8.8 declares derivatives (`fwidth`) undefined in non-uniform control flow after `discard`. Verified live call sites (**20** `smoothstep(hi, lo)` + **1** `fwidth` after `discard`):
  - `v2/apps/web/src/render/map/map_alive_accents.ts:79,80,125,130,135,136,144` (**8** reversed `smoothstep`) + `L115-116` (`if (r > 1.0) discard; float fw = max(fwidth(r), 0.008);`).
  - `v2/apps/web/src/render/map/map_essence_weave_shader.ts:144(x2),145,347` (**4** reversed `smoothstep`).
  - `v2/apps/web/src/render/map/map_shaders.ts:129(x2),130(x2),131` (**5** reversed `smoothstep`).
  - `v2/apps/web/src/render/spike_scene.ts:45(x2),46` (**3** reversed `smoothstep`).
- **Concrete Fix Spec:** Replace every `smoothstep(hi, lo, x)` with `1.0 - smoothstep(lo, hi, x)` across all 20 sites, and hoist `float fw = max(fwidth(r), 0.008);` *above* `if (r > 1.0) discard;` in `map_alive_accents.ts:115-116`.
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/render/map/__tests__/glsl_es300_ub_7a.test.ts`
  - **Test:** Static shader-source invariant test over all `7A` GLSL strings (`map_alive_accents.ts`, `map_essence_weave_shader.ts`, `map_shaders.ts`, `map_terrain_shader.ts`, `spike_scene.ts`): (1) parse every `smoothstep(a, b, x)` with numeric literal endpoints and assert `a < b` (0 violations); (2) assert no `fwidth(` / `dFdx(` / `dFdy(` appears lexically after a conditional `discard;` in the same function scope.

#### `RC607-P1-04` `[REGRESSION]` — `map_input.ts` `pointerup(button=2)` wipes right-drag state before Windows/Linux `contextmenu` fires
- **Sub-Lane:** `7A` | **Raw Sources:** `R6_N15 F-03` (P1)
- **Live Evidence:** `v2/apps/web/src/render/map/map_input.ts:134-138` resets `this.rightPressPos = null; this.rightDragged = false;` inside `pointerup`. On Windows and Linux Chromium/Electron, `contextmenu` fires **after** `pointerup`, so `onContextMenu` always sees `rightDragged === false` and opens `MapContextMenu` at the end of every right-button camera pan.
- **Concrete Fix Spec:** Record `lastRightDragSuppressedAtMs = performance.now()` (or retain `suppressNextContextMenu = this.rightDragged` consumed once by `contextmenu` within a 250 ms window) on `pointerup(button=2)` before clearing `rightPressPos`, so `contextmenu` reliably suppresses right-drag pans on Windows/Linux/macOS.
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/render/map/__tests__/map_input_right_drag.test.ts`
  - **Test:** Simulate Windows/Linux event order: `pointerdown(button=2, 100, 100)` → `pointermove(140, 100)` (40 px > 10 px threshold) → `pointerup(button=2, 140, 100)` → `contextmenu(140, 100)`. Assert `onContextPick` is NOT called and `contextmenu.preventDefault()` IS called. Then simulate short click (`pointerdown(100,100)` → `pointermove(103,102)` → `pointerup` → `contextmenu`) and assert `onContextPick` IS called once.

#### `RC607-P1-05` `[REGRESSION]` — `MapContextMenu` outside-RMB repick lacks 10 px right-drag guard and HUD/drawer hit-block check
- **Sub-Lane:** `7A` | **Raw Sources:** `R6_N15 F-04` (P1), merged dup `R6_H15 P1-2` (P1)
- **Live Evidence:** `v2/apps/web/src/ui/overlays/MapContextMenu.tsx:308-320` listens to window-level `contextmenu` / `pointerdown(button=2)` and invokes `onRepick` immediately without (1) checking whether the user dragged >10 px with RMB, or (2) verifying the click hit the map canvas rather than a HUD bar, popover, or open drawer (`v2/apps/web/src/render/map/map_scene.ts:503-508` picks directly from raw client coordinates without checking `document.elementFromPoint(clientX, clientY) === this.canvasRef`).
- **Concrete Fix Spec:** (a) In `MapContextMenu.tsx`, track RMB drag distance from `pointerdown(button=2)` to `contextmenu` (`<= 10 px`) before calling `onRepick`, and close-without-repick when the target is outside the map canvas (`!(target instanceof HTMLCanvasElement)` or obscured by any HUD/drawer/modal element); (b) in `map_scene.ts` (`pickContextAtClient`), guard with `document.elementFromPoint(clientX, clientY) === this.canvasRef` and return `null` when any DOM overlay sits above the canvas.
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/ui/overlays/__tests__/MapContextMenu.repick.test.tsx`
  - **Test:** Mount `MapContextMenu` over a mock canvas + sibling HUD panel (`[data-testid="top-hud-bar"]`). Assert: (1) right-clicking the HUD panel closes the menu without invoking `onRepick`; (2) right-dragging 25 px on the canvas closes without invoking `onRepick`; (3) short right-click (`<= 10 px`) directly on the canvas invokes `onRepick(clientX, clientY)` once.

#### `RC607-P1-06` `[REGRESSION]` — `MapContextMenu` async `resolvedSeatId` hijacks wilderness/province right-clicks, corrupting Outliner pin & Travel/Blink target
- **Sub-Lane:** `7A` | **Raw Sources:** `R6_N15 F-05` (P1), merged dup `R6_H15 P2-3` (P2)
- **Live Evidence:** `v2/apps/web/src/ui/overlays/MapContextMenu.tsx:86-115,171-202,370-405` fetches a province's seat asynchronously and overwrites `effectivePlaceId = ctx.placeId ?? resolvedSeatId`. When the player right-clicks an unheld wilderness tile or bare province: (1) `pinId` mutates mid-render from `v${provinceId}` to `l${resolvedSeatId}` (breaking Outliner unpin detection and creating duplicate pins with the wrong label), and (2) `Travel Here` / `Blink` silently redirects from the clicked tile/province to the remote seat `resolvedSeatId`.
- **Concrete Fix Spec:** Strictly separate `clickedPlaceId` (`ctx.placeId`, only non-null when the user clicked a place icon/tile) from `provinceSeatId` (`resolvedSeatId`, used ONLY for seat-specific inspect/dossier actions if explicitly offered). Keep `pinId`, pin label, `Travel Here`, and `Blink` anchored strictly to the clicked subject (`clickedPlaceId` for place clicks, `provinceId`/`tile` for province/wilderness clicks).
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/ui/overlays/__tests__/MapContextMenu.subject_integrity.test.tsx`
  - **Test:** Open `MapContextMenu` on a wilderness/province click (`placeId: null, provinceId: 42, tile: [120, 88]`) while the async province-inspect mock resolves `seat_id: "seat_north"`. Assert: (1) Outliner pin ID stays `"v42"` before AND after async resolution (never mutates to `"lseat_north"`), (2) clicking `Travel Here` dispatches `tile: [120, 88]` (not `seat_north`), and (3) clicking `Pin` / `Unpin` matches the existing `"v42"` pin cleanly.

#### `RC607-P1-07` `[REGRESSION]` — `MapContextMenu` leaves mortal-only actions (`Travel Here`, `Blink`, `Claim / Open Abode`) enabled in detached Observer Mode
- **Sub-Lane:** `7A` | **Raw Sources:** `R6_N15 F-06` (P1)
- **Live Evidence:** `v2/apps/web/src/ui/overlays/MapContextMenu.tsx:72,370-405,511-524` computes `showPlayerWorldActions` without checking `sim.observerModeActive` (unlike oracle `map_context_menu.gd:320-355`, which gates all mortal travel/blink/abode actions behind `not is_observer_mode`). Clicking these buttons in detached Observer Mode dispatches invalid mortal commands with no live avatar on the map.
- **Concrete Fix Spec:** Read `observerModeActive` from `useSimStore` (or pass via prop/selector) and set `const canActAsMortal = !observerModeActive;`; hide or disable `Travel Here`, `Blink`, and `Claim / Open Abode` with an observer-mode tooltip whenever `observerModeActive === true`, while retaining read-only inspection (`Inspect`, `Pin to Outliner`, `Watch Traveler`).
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/ui/overlays/__tests__/MapContextMenu.observer.test.tsx`
  - **Test:** Render `MapContextMenu` on a settlement and on a wilderness tile with `observerModeActive: true`. Assert `Travel Here`, `Blink`, and `Claim / Open Abode` are absent or `disabled`, and assert `Inspect` and `Pin` remain enabled. Re-render with `observerModeActive: false` and assert mortal actions are restored.

#### `RC607-P1-08` `[PRE-EXISTING]` — Strategic lens parity & Rust/TS contract mismatch (`diplomatic` blank clone, 7+ lens IDs collapse to `sect_realms`, duplicate Row 1 legend, missing `Shift+1..0`)
- **Sub-Lane:** `7A` (+ Partner Handoff `5C`: `v2/crates/sim-api/src/host_views.rs:309-358`)
- **Raw Sources:** `R6_N15 F-07` (P1), merged dup `R6_H15 P1-3` (P1)
- **Live Evidence:**
  - `v2/apps/web/src/render/map/map_palettes.ts` defines TS lens IDs `danger_beasts`, `trade_routes`, `diplomatic`, `geography`, whereas `v2/crates/sim-api/src/host_views.rs:309-358` matches Rust arms `"danger"`, `"trade"`, `"wars"`, `"biomes"`, `"calamity"`.
  - Unknown/unmapped canonical v1/Rust IDs (`danger`, `trade`, `wars`, `biomes`, `calamity`, `development`, `terrain`) fall through `normalizeLensId()` directly to `"sect_realms"`.
  - `"diplomatic"` in `map_palettes.ts` ignores `cell.metric_norm` entirely and paints a 34% blue-wash clone of `sect_realms` (`color_slot`), producing zero war/ally/feud differentiation.
  - `v2/apps/web/src/ui/hud/MapBottomBar.tsx` Row 1 duplicates the Row 2 lens selector pills instead of rendering the active lens's swatch legend, and `Shift+1..0` strategic lens hotkeys (oracle `map_screen.gd:4400-4545`) are missing.
- **Concrete Fix Spec:**
  1. **`7A` + `5C` (see Contract IF-01):** Align canonical lens IDs and bidirectional aliases in `map_palettes.ts`, `MapLensPopover.tsx`, `MapBottomBar.tsx`, and `host_views.rs:309-358`.
  2. **`7A` (`map_palettes.ts`):** Shade `diplomatic` from `metric_norm` (war crimson, feud amber, ally jade, neutral parchment) and add `calamity` palette support.
  3. **`7A` (`MapBottomBar.tsx`, `map_input.ts`):** Render the active lens's dynamic swatch legend in Row 1 (removing Row 2 duplication) and bind `Shift+1..0` lens selection hotkeys (gated by `MODAL_BLOCKER_SELECTOR`).
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/render/map/__tests__/map_lenses_parity.test.ts`
  - **Test:** (1) Assert `normalizeLensId` maps all 10 canonical lenses and all Rust/v1 aliases (`danger`, `trade`, `wars`, `biomes`, `calamity`, `development`, `terrain`) to their distinct target lenses (NEVER collapsing to `sect_realms`); (2) assert `diplomatic` palette produces distinct RGB values for `metric_norm` values representing war vs ally vs feud vs neutral on identical `color_slot`; (3) assert `MapBottomBar` Row 1 renders legend swatches matching the active lens and `Shift+1`..`Shift+0` triggers the corresponding `onLensChange`.

#### `RC607-P1-09` `[PRE-EXISTING]` — Bottom safe margin (`72–78 px`) under-clears the ~`100–106 px` 3-row `MapBottomBar`
- **Sub-Lane:** `7A` | **Raw Sources:** `R6_H15 P1-5` (P1)
- **Live Evidence:** `v2/apps/web/src/render/map/map_camera.ts:66` reserves `b = 72`, `v2/apps/web/src/render/map/map_labels.ts:285` reserves `78`, and `v2/apps/web/src/render/map/map_label_layout.ts:198` reserves `74`, whereas the 3-row `MapBottomBar` (`v2/apps/web/src/ui/hud/MapBottomBar.tsx`) measures ~`100–106 px` high (and oracle `map_view.gd:3271` reserves `maxf(_safe_margins.w + 6.0, 144.0 if grand_sim else 78.0)`). Southern continent seats and floating labels (`Đan Huyệt Châu`, `Kinh Trập Sơn`, `Phượng Minh Cung`) clip behind the bottom bar on default fit-zoom.
- **Concrete Fix Spec:** Define a shared `MAP_BOTTOM_SAFE_MARGIN_PX = 112` (or dynamically propagate `ResizeObserver` measured `MapBottomBar` height + `8 px` clearance into `cameraCtrl.setSafeMargins` and `projectMapLabels`) across `map_camera.ts`, `map_labels.ts`, and `map_label_layout.ts`.
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/render/map/__tests__/map_safe_margins.test.ts`
  - **Test:** At `1280x720` and `1920x1080` with `bottomSafePx = 112`, assert (1) default fit-zoom places southern continent bounds (`y = MAP_GRID_HEIGHT`) at or above `viewportH - 112`, and (2) `projectMapLabels` clamps every visible label's `screenY + halfHeight <= viewportH - 112`.

#### `RC607-P1-10` `[PRE-EXISTING]` — Hardcoded Vietnamese-only Great Sect & Region floating labels + thinner sect halo stroke vs oracle
- **Sub-Lane:** `7A` (+ Partner Handoff `5C`: optional `sect_labels`/`region_labels` on `MapSnapshotView`)
- **Raw Sources:** `R6-X01-07` (P1), merged dup `R6_H15 P2-9` (P2)
- **Live Evidence & Oracle Proof:**
  - `v2/apps/web/src/render/map/map_labels.ts:33-42,57-63` hardcodes `SLOT_SECT_META` (`"THIÊN XU TÔNG"`..`"PHƯỢNG MINH CUNG"`) and `REGION_DISPLAY_NAMES` (`"Lãnh Nguyệt Lâm"`..`"Đan Huyệt Châu"`) exclusively in Vietnamese, ignoring locale (`zh_CN` requires Hanzi `name_han` from `assets/data/world_continent.json:11-12,1565-1567`, e.g., `天樞宗` / `冷月林`, while EN keeps Hán-Việt proper nouns per `han-viet-terminology.md`) and ignoring live/renamed sects from world snapshots (oracle `map_view.gd:2827,2924-2941,4136` reads live localized `realm.name` keyed by `loc_str` + `_locale_ver`).
  - `v2/apps/web/src/ui/hud/MapFloatingLabels.tsx:86` computes `Math.max(3.5, Math.min(7, label.fontSize * 0.24))`, ~30% thinner than oracle `map_view.gd:3227-3248` (`clampi(round(fs * 0.34), 5, 8)` on terrain; `clampi(round(fs * 0.34) + 1, 6, 9)` on analytical lenses).
- **Concrete Fix Spec:**
  1. **`7A` (`map_labels.ts`, `map_assets.ts`):** Accept `locale` and live snapshot `sect_labels` / `region_labels` (Contract IF-02), falling back to locale-aware metadata (`name` for `vi`/`en` per `han-viet-terminology.md`, `name_han` for `zh_CN`) and dynamic two-line wrapping for renamed/localized strings instead of hardcoded Vietnamese constants.
  2. **`7A` (`MapFloatingLabels.tsx:86`):** Match oracle halo stroke formula: analytical `clamp(round(fontSize * 0.34) + 1, 6, 9) px`, terrain `clamp(round(fontSize * 0.34), 5, 8) px`.
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/render/map/__tests__/map_labels_l10n_halo.test.tsx`
  - **Test:** (1) Project labels under `locale: "zh_CN"` and assert zero Vietnamese diacritic fallback strings (`THIÊN XU`, `Lãnh Nguyệt`) appear while Hanzi names (`天樞宗`, `冷月林`) render; (2) pass a live snapshot override `{ sect_labels: { thien_xu: "CUSTOM SECT" } }` and assert the live name overrides the default; (3) render `<MapFloatingLabels>` at `fontSize = 24` in both terrain and analytical modes and assert `WebkitTextStroke` width is `8.0px` (terrain) and `9.0px` (analytical).

---

### Sub-Lane `7B` P1s (8)

#### `RC607-P1-11` `[REGRESSION]` — `AudioRuntime.playSfx("tribulation_pass")` immediately overwrites `"dawn_of_a_new_realm"` stinger
- **Sub-Lane:** `7B` | **Raw Sources:** `R6-N16-01` (P1), merged dup `R6-X01-03` (P1)
- **Live Evidence:** `v2/apps/web/src/audio/audio_runtime.ts:274-279` sets `this.tribulationSurvived = true`, calls `this.evaluateAll()` (which computes `lastCtx.preferredTrackId = "after_the_tribulation_rain"`), and THEN calls `this.music.triggerSpecialStinger("dawn_of_a_new_realm", "after_the_tribulation_rain")`. Inside `v2/apps/web/src/audio/music_director.ts:218-226,283-284`, `triggerSpecialStinger` spreads `...this.lastCtx`, overwriting the stinger's `preferredTrackId` with `"after_the_tribulation_rain"`, so the 24 s `"dawn_of_a_new_realm"` breakthrough stinger is skipped **100% of the time**. Additionally, `updateShellContext` clears `tribulationSurvived` as soon as the player leaves the Tribulation screen, aborting the post-stinger rain follow-up.
- **Concrete Fix Spec:** (a) In `music_director.ts:218-226`, construct the stinger context with `preferredTrackId: stingerTrackId` *after* spreading `...this.lastCtx` (never letting `lastCtx.preferredTrackId` overwrite the stinger), and store `followUpTrackId` cleanly in `music_stinger_state.ts`; (b) in `audio_runtime.ts:274-279`, trigger the stinger directly without pre-evaluating `"after_the_tribulation_rain"`, and allow the queued follow-up to persist across the Tribulation → Map transition until consumed.
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/audio/__tests__/tribulation_pass_stinger.test.ts`
  - **Test:** Call `runtime.playSfx("tribulation_pass")` during a tribulation session. Assert: (1) active deck immediately starts `"dawn_of_a_new_realm"` (NOT `"after_the_tribulation_rain"`), (2) closing the Tribulation screen while the stinger plays does NOT cancel the stinger or drop the follow-up, and (3) firing the stinger track's `ended` event transitions smoothly to `"after_the_tribulation_rain"`.

#### `RC607-P1-12` `[REGRESSION]` — `deriveAudioContexts` `onTitleScreen` shadowed by explicit `shell.onTitleScreen = false`, playing in-world audio on Title/Load screens
- **Sub-Lane:** `7B` (+ Partner Handoff `8A`: `shell_nav_effects.ts:88`, `TopHudBar.tsx:166-177`, `use_shell_media.ts:189-196`)
- **Raw Sources:** `R6-N16-02` (P1), merged 4 dups: `R6_H16 P1-04` (P1), `R6-X01-04` (P1), `R6-N17-P1-01` (P1), `R6_H17 F-01` (P1)
- **Live Evidence:** `v2/apps/web/src/audio/audio_context.ts:96` computes `const onTitleScreen = shell.onTitleScreen ?? world.onTitleScreen ?? true;`. Because `shell_nav_effects.ts:88` unconditionally passes `onTitleScreen: ids.includes("title_new_game")` (a concrete boolean, never `undefined`), any state where `!worldLoaded` and the `title_new_game` overlay is not mounted (cold boot before overlay mounts, Load-Save dialog opened from Title, world reset transitions) has `shell.onTitleScreen = false` shadowing `world.onTitleScreen = true`. Music immediately switches from `menu` to in-world `peace`, and map ambience begins playing on the Title/Load screens.
- **Concrete Fix Spec:**
  1. **`7B` (`audio_context.ts:96`):** Implement Contract IF-03 exact truth table:
     ```ts
     const onTitleScreen =
       shell.onTitleScreen === undefined && world.onTitleScreen === undefined
         ? true
         : shell.onTitleScreen === true || world.onTitleScreen === true;
     ```
     (Preserves `RC507-P0-01` cold-boot default `true` when both are `undefined`, AND ensures `world.onTitleScreen === true` keeps title mode active even when `shell.onTitleScreen === false`.)
  2. **`8A` (`TopHudBar.tsx:166-177`, `use_shell_media.ts:189-196`):** Remove the duplicate `updateAudioWorldContext` effect in `TopHudBar.tsx` and delete all non-reactive `document.querySelector('[data-testid="overlay-title_new_game"]')` reads; `use_shell_media.ts` emits solely `onTitleScreen: !worldLoaded`.
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/audio/__tests__/audio_context_title_truth_table.test.ts`
  - **Test:** Exhaustively test all `3 x 3` combinations of `(shell.onTitleScreen, world.onTitleScreen) ∈ {undefined, false, true}²` in `deriveAudioContexts`: assert `music.mood === "menu"` and `ambience.profile === "none"` for `(undefined, undefined)`, `(false, true)`, `(true, false)`, `(true, true)`, `(undefined, true)`, `(true, undefined)`, and assert in-world music/ambience ONLY activates when `(false, false)` or `(undefined, false)` (and never on Load-Save-from-Title).

#### `RC607-P1-13` `[REGRESSION]` — Newly introduced GLSL ES 3.00 §8.3 UB `smoothstep(hi, lo)` in `dao_do/sky_shader.ts:156`
- **Sub-Lane:** `7B` | **Raw Sources:** `R6-N16-03` (P1)
- **Live Evidence:** `v2/apps/web/src/render/dao_do/sky_shader.ts:156` (`SKY_FRAG`) computes `smoothstep(32.5 * spread, 19.0 * spread, rWorld)` with `edge0 = 32.5 * spread > edge1 = 19.0 * spread` (`spread > 0`), which is GLSL ES 3.00 §8.3 undefined behavior on WebGL2/ANGLE drivers (newly added during Wave 11–12).
- **Concrete Fix Spec:** Replace `smoothstep(32.5 * spread, 19.0 * spread, rWorld)` with `1.0 - smoothstep(19.0 * spread, 32.5 * spread, rWorld)`.
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/render/dao_do/__tests__/glsl_es300_ub_7b.test.ts` (shared static gate covering `RC607-P1-13`, `P1-14`, `P1-15`)
  - **Test:** Assert `SKY_FRAG` contains zero `smoothstep(a, b, x)` expressions where `a >= b` (literal or positive-multiple factor comparison).

#### `RC607-P1-14` `[PRE-EXISTING]` — GLSL ES 3.00 §8.3 UB: 7 reversed `smoothstep(hi, lo)` call sites across Fight & Dao Do shaders
- **Sub-Lane:** `7B` | **Raw Sources:** `R6-N16-04` (P1)
- **Live Evidence:** Verified 7 live call sites where `edge0 > edge1`:
  - `v2/apps/web/src/render/fight/shaders/fields.ts:112,114,131,140(x2)` (**5** sites)
  - `v2/apps/web/src/render/dao_do/vortex_mesh.ts:80` (**1** site)
  - `v2/apps/web/src/render/dao_do/halo_mesh.ts:182` (**1** site)
- **Concrete Fix Spec:** Replace all 7 `smoothstep(hi, lo, x)` calls with `1.0 - smoothstep(lo, hi, x)`.
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/render/dao_do/__tests__/glsl_es300_ub_7b.test.ts`
  - **Test:** Scan every exported shader source across `v2/apps/web/src/render/{fight,dao_do,fx}/**/*.ts` and assert zero reversed `smoothstep(hi, lo, ...)` sites remain.

#### `RC607-P1-15` `[PRE-EXISTING]` — GLSL ES 3.00 §8.2 UB: 12 `pow(negative, 2.0)` ANGLE D3D11 NaN-poisoning call sites
- **Sub-Lane:** `7B` | **Raw Sources:** `R6_H16 P1-01` (P1)
- **Live Evidence:** Verified 12 live sites passing signed differences directly to `pow(..., 2.0)` inside `THREE.AdditiveBlending` shaders (poisoning framebuffer pixels with `NaN` on Windows ANGLE D3D11):
  - `v2/apps/web/src/render/fight/shaders/fields.ts:48,49,64(x2),80,113,114,139` (**8** sites)
  - `v2/apps/web/src/render/fight/shaders/index.ts:89,91,93,94` (**4** sites)
- **Concrete Fix Spec:** Define `float sq(float x) { return x * x; }` in `fields.ts` and `index.ts` and replace all 12 `pow(expr, 2.0)` calls with `sq(expr)`.
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/render/dao_do/__tests__/glsl_es300_ub_7b.test.ts`
  - **Test:** Scan all `7B` shader sources and assert zero `pow(..., 2.0)` calls exist (and that any remaining `pow(base, exp)` wraps `base` in `max(..., 0.0)` or `abs(...)`).

#### `RC607-P1-16` `[REGRESSION]` — `CombatRowTracker.consumeHitWard` subtracts Qi drained (`ward_drain`) from shield HP (`wardLeft`)
- **Sub-Lane:** `7B` | **Raw Sources:** `R6_H16 P1-02` (P1)
- **Live Evidence:** `v2/apps/web/src/audio/combat_row_state.ts:184` computes `const total = soaked + drained;` and subtracts `total` from `st.wardLeft`. In Rust (`v2/crates/sim-combat/src/engine/hit_dot_soul.rs:213-215`, `defence.rs:395,545`), `values[7]` (`ward_sh`) is shield HP absorbed while `values[9]` (`ward_drain`) is **Qi paid** by a `Drain` ward. When a fighter holds both a `Drain` ward and a `Shield` ward, Qi spend prematurely zeroes `wardLeft`, triggering false `"shatter"` audio and premature ward mandala shatter VFX.
- **Concrete Fix Spec:** Subtract ONLY `soaked` (`values[7]`) from `st.wardLeft`; use `drained` (`values[9]`) strictly to trigger `"absorb"` ripple feedback when `soaked === 0 && drained > 0` without mutating shield HP.
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/audio/__tests__/combat_row_state_wards.test.ts`
  - **Test:** Raise a 100-HP shield ward, then process a `hit` row with `values[7] = 20` (`ward_sh`) and `values[9] = 90` (`ward_drain`). Assert `wardLeft === 80` (NOT `0`), returned event is `"absorb"` (NOT `"shatter"`), and a subsequent pure-drain hit (`values[7] = 0, values[9] = 40`) leaves `wardLeft === 80` while emitting `"absorb"`.

#### `RC607-P1-17` `[REGRESSION]` — `CombatRowTracker.applyWardRaise` overwrites total `wardLeft` and ignores `bar_id` / `until_w`
- **Sub-Lane:** `7B` | **Raw Sources:** `R6_H16 P1-03` (P1)
- **Live Evidence:** `v2/apps/web/src/audio/combat_row_state.ts:161-177` overwrites `st.wardLeft = Math.max(0, left)` while ignoring `values[1]` (`until_w`) and `values[2]` (`bar_id`). Rust emits three distinct shield sources (`act_fire.rs:143-149` `tal_ward`, `statuses_cleanse.rs:159-165` `ward_raise:sh:{bid}`, `pulse.rs:224-233` `ward_raise:standing:{bar_id}`). Any standing shield pulse recharge clobbers active `tal_ward` / `sh:{bid}` balances back to the standing bar alone, and expired timed bars never expire.
- **Concrete Fix Spec:** Track per-side active shield bars in a map keyed by `standing:${barId}`, `sh:${bid}`, and `tal:${seq}` with `{ left, cap, untilMs }`. Prune bars with `untilMs >= 0 && untilMs <= row.t_ms` on every row advance, deduct `values[7]` (`soaked`) across active bars in FIFO/priority order, and compute aggregate `wardLeft` / `wardCap` as the sum of live bars.
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/audio/__tests__/combat_row_state_wards.test.ts`
  - **Test:** (1) Apply `tal_ward` (`left=150, until_w=5000`), then `ward_raise:standing:0` (`left=40, until_w=-1, bar_id=0, cap=40`) at `t_ms=1000`. Assert aggregate `wardLeft === 190` (NOT `40`) and zero shatter cues fire; (2) advance a row to `t_ms=5100` and assert the expired `tal_ward` is pruned so `wardLeft === 40`.

#### `RC607-P1-18` `[REGRESSION]` — Double combat SFX preload blows `6 MiB` `SFX_CACHE_MAX_BYTES` LRU and evicts `ui/*` & opening cues
- **Sub-Lane:** `7B` (+ Partner Handoff `8B`: `FightScreen.tsx:118,136`)
- **Raw Sources:** `R6-X01-05` (P1), merged dup `R6_H16 P2-01` (P2)
- **Live Evidence:** `v2/apps/web/src/ui/windows/fight/FightScreen.tsx:118` calls `createLiveCombatSfxMixer(engine, { isTribulation })` *without* `preloadStems`, causing `v2/apps/web/src/audio/audio_runtime.ts:285-296` to unconditionally preload ~`2.69 MiB` (`CINEMA_CUE_SPECS` + `ward_shatter_bell`; `2.85 MiB` tribulation). Then `FightScreen.tsx:136` calls `preloadMany(collectFightPreloadStems(...))` for up to `4.2 MiB` on top of ~`1.12 MiB` decoded UI cues — totalling up to ~`7.95 MiB` into `SFX_CACHE_MAX_BYTES = 6 MiB` (`audio_types.ts:22`), thrashing LRU and evicting `ui/*` and opening combat hits.
- **Concrete Fix Spec:**
  1. **`8B` (`FightScreen.tsx:118,136`):** Compute one budgeted `preloadStems = collectFightPreloadStems(...)` list (including opening cinema/ward cues inside the budget) and pass `{ isTribulation, preloadStems }` to `createLiveCombatSfxMixer`; delete the redundant `preloadMany` call at line `136`.
  2. **`7B` (`audio_runtime.ts:285-296`, `sfx_loader.ts`):** When `preloadStems` is omitted, preload only minimal `CINEMA_OPENING_STEMS` (`<= 1.2 MiB`), and exempt pinned `ui/*` stems from LRU eviction in `sfx_loader.ts` (keeping total decoded cache strictly within `SFX_CACHE_MAX_BYTES` or raising cap cleanly within Blueprint §4.3 `<= 48 MB` ceiling).
- **Mandatory Regression Test Spec:**
  - **File:** `v2/apps/web/src/audio/__tests__/sfx_preload_budget.test.ts`
  - **Test:** Preload 9 `ui/*` cues, then create a live combat mixer with a heavy tribulation log passing explicit `preloadStems`. Assert: (1) `preloadMany` is invoked once (not twice), (2) total decoded cache bytes `<= SFX_CACHE_MAX_BYTES`, and (3) zero `ui/*` cues are evicted during fight preload.

---

### Pure Cross-Crate Handoff P1 (1 — `8A`)

#### `RC607-P1-19` `[PRE-EXISTING]` — `App.tsx` `useEffect` ordering drops initial `setReducedMotion`, `setColorblind`, and `setSnapshot` on map mount
- **Sub-Lane:** Pure Cross-Crate Handoff → **`8A`** (`v2/apps/web/src/App.tsx:99-111` vs `143-209`)
- **Raw Sources:** `R6-X01-06` (P1)
- **Live Evidence:** In `App.tsx`, the three sync `useEffect`s calling `mapHostRef.current?.setReducedMotion(...)` (`L99-102`), `setColorblind(...)` (`L103-106`), and `setSnapshot(...)` (`L107-111`) are declared **above** the mount effect (`L143-209`) that assigns `mapHostRef.current = mountMapHost(...)`. React runs effects in declaration order, so on mount all three see `mapHostRef.current === null` and silently drop initial accessibility settings and snapshot state until a later prop change occurs.
- **Concrete Fix Spec (`8A`):** Apply current `reducedMotion`, `colorblind`, and `snapshot` immediately inside the mount effect right after `mapHostRef.current` is created (or toggle a `mapHostReady` state/reorder the sync effects below the mount effect).
- **Mandatory Regression Test Spec (for `8A`):**
  - **File:** `v2/apps/web/src/__tests__/App.map_mount_sync.test.tsx`
  - **Test:** Mount `<App />` with initial store state `{ reducedMotion: true, colorblind: "deuteranopia", mapSnapshot: mockSnap }`. Assert the mocked `mountMapHost` handle receives `setReducedMotion(true)`, `setColorblind("deuteranopia")`, and `setSnapshot(mockSnap)` on the initial mount commit without requiring a subsequent state update.

---

## 7. Verified P2 Root Causes (23 — `10` in `7A`, `9` in `7B`, `4` Pure Handoffs)

### Sub-Lane `7A` P2s (10)

| ID | Tag | Raw Sources | Location & Verified Defect | Concrete Fix Spec |
|---|---|---|---|---|
| **`RC607-P2-01`** | `[REGRESSION]` | `R6_N15 F-08` | `map_input.ts:21` `MODAL_BLOCKER_SELECTOR` omits `[data-testid="full-screen-host"]`, leaking map hotkeys (`0`, `Home`, `+`, `-`, `Arrow*`) behind 6 non-WebGL full-screen routes; `map_scene.ts:299-313` leaves held `pressedKeys` active when a modal opens. | Add `[data-testid="full-screen-host"]` to `MODAL_BLOCKER_SELECTOR` and call `input.clearPressedKeys()` whenever a blocker becomes active or canvas loses focus. |
| **`RC607-P2-02`** | `[PRE-EXISTING]` | `R6_N15 F-09`, dup `R6_H15 P2-8` | `MapLensPopover.tsx` (`role="dialog"`) lacks outside-click dismissal, modal focus trap / initial active-button focus, and explicit `locale` prop; `MapBottomBar.tsx:305-315` `btn-lens-menu` lacks `aria-expanded`, `aria-haspopup="dialog"`, `aria-controls`. | Add outside-pointerdown dismissal (excluding `btn-lens-menu`), focus trap + initial active lens focus + focus return on close, accept `locale` prop, and wire ARIA attributes on `btn-lens-menu`. |
| **`RC607-P2-03`** | `[REGRESSION]` | `R6_N15 F-10` | `map_border_lines.ts:27-36` & `map_scene_helpers.ts:145-157` compare modulo-4 `color_slot` (`10..13` from `host_views.rs:175`), misclassifying ~25% of adjacent minor-sect sovereign borders as internal dashed borders. | Compare actual `owner_sect_id` / `region_holder_id` from Contract IF-02 (`5C`), falling back to `color_slot` only when holder IDs are absent. |
| **`RC607-P2-04`** | `[PRE-EXISTING]` | `R6_H15 P1-4` (P1→P2), dups `R6_N15 F-11`, `R6_H15 P2-4` | `MapContextMenu.tsx:370-405,511-524` omits oracle `Teleport` action (despite live Rust `op_teleport` in `world_misc_travel.rs:28-55`), omits `Tile Details` / unheld `Region`, lacks self-travel guard against `player_tile`, lacks `can_blink` check, and enables `Open Abode` on all occupied non-player settlements. | Extract `map_context_actions.ts`: add `Teleport` (`op_teleport` when teleport array reachable), `Tile Details` on unheld/wild tiles, disable `Travel Here` on `is_self_tile`, gate `Blink` on `can_blink`, and enable `Open Abode` only when `is_player_abode` (showing `Claim Abode` only on eligible unoccupied/wild tiles). |
| **`RC607-P2-05`** | `[PRE-EXISTING]` | `R6_N15 F-12` | `map_markers.ts:210-235` & `map_shaders.ts:80-137` render traveler clusters as plain hollow rings without cluster count badge, carved medallion disc/realm jewel, or Bezier travel arcs (oracle `map_view.gd`). | Render traveler medallion disc + count badge (`>1`) in `map_markers.ts` and render realm jewel + Bezier travel arcs when `MapTravelerCluster` supplies `lead_realm_tier`/`route_tiles` (Contract IF-02). |
| **`RC607-P2-06`** | `[REGRESSION]` | `R6_H15 P2-1` | `map_progressive_cache.ts:56-69,195-206` shares mount 1's `AbortSignal` across remounts in module-level `loadManifest()`, causing a 5 s `paper_hi` stall when mount 1 unmounts mid-manifest fetch. | Decouple module-level manifest fetch from per-mount `AbortSignal` (never abort shared singleton promise on single-consumer unmount; check consumer `disposed` on await). |
| **`RC607-P2-07`** | `[REGRESSION]` | `R6_H15 P2-2` | Reopening `MapContextMenu.tsx` at a new location while already open retains stale `status`, `busy`, and `resolvedSeatId` until async calls complete. | Reset `status`, `busy`, and `resolvedSeatId` in a `useEffect` keyed on `[ctx.subject, ctx.provinceId, ctx.placeId, ctx.x, ctx.y]` (and optionally key `<MapContextMenu>` in `8A` `ShellWindowHosts.tsx:536`). |
| **`RC607-P2-08`** | `[PRE-EXISTING]` | `R6_H15 P2-5` | `MapContextMenu.tsx` bypasses `.po` l10n (uses inline `uiText` literals only) and `map-ctx-traveler-watch` (`L457-462`) omits `setStatus(null)` on click. | Route user-facing strings through `t(...)` `.po` keys (with `en`/`vi` entries) and clear `setStatus(null)` inside the traveler watch handler. |
| **`RC607-P2-09`** | `[PRE-EXISTING]` | `R6_H15 P2-7` | `MapBottomBar.tsx:76,236` reuses `ui.map.lens.dialog_label` for the 3-row toolbar `aria-label`, and `ui.map.lens.traveler.elites` (`"Elites & Masters"`) overflows the compact `"Elites"` pill width. | Add dedicated `ui.map.bottom_bar.label` and compact `ui.map.lens.traveler.elites_short` keys in `en.po`/`vi.po` (never edit `zh_CN.po`; inline `zh` fallback). |
| **`RC607-P2-10`** | `[PRE-EXISTING]` | `R6-X01-11` | `map_host.ts:97,145` runs an unconditional 60–144 FPS WebGL RAF loop even when static under `reduced_motion` and behind 6 100%-opaque non-WebGL full-screen routes (violating Blueprint §4.1 on-demand rendering). | Add `setLoopPaused(paused: boolean)` on `MapHost` (Contract IF-04 with `8A`) and switch to dirty-driven `requestRender()` when `reducedMotion && !cameraMoving && !animating`. |

### Sub-Lane `7B` P2s (9)

| ID | Tag | Raw Sources | Location & Verified Defect | Concrete Fix Spec |
|---|---|---|---|---|
| **`RC607-P2-11`** | `[REGRESSION]` | `R6-N16-05`, dup `R6-X01-08` | `ambience_director.ts:201-212,240-245,292-315` ignores `this.paused` inside `stepRotation()`, `unlockPlayback()`, and `crossfadeTo()`, resuming streaming `<audio>` while the browser tab is hidden/paused. | Early-return when `this.paused` in `stepRotation()`, `unlockPlayback()`, and `crossfadeTo()`; defer pending profile/rotation until `setPaused(false)`. |
| **`RC607-P2-12`** | `[PRE-EXISTING]` | `R6-N16-06`, dup `R6_H16 P3-11` | `music_director.ts:194,284,336-355,557` mutates `this.lastCtx.specialEvent = true` inside `triggerSpecialStinger`, and `skipTrack()` calls `clearStinger()` without `consumePendingFollowUp()`, trapping `skipTrack()` in an infinite `event_special` replay loop. | Never mutate `this.lastCtx.specialEvent` from `triggerSpecialStinger` (pass ephemeral context copy) and call `this.consumePendingFollowUp()` inside `skipTrack()`. |
| **`RC607-P2-13`** | `[PRE-EXISTING]` | `R6-N16-07` | `sfx_mixer.ts:409-413` `playTribulationStrike(bossId)` unconditionally plays BOTH the 4-layer+swell generic `tribulation_strike` AND `playTribulationBossCue` (6 voices instantaneous saturation, `-9 dB` over-duck) and leaves preloaded `trib_cloud_strike_impact` (`392 KB`) unreachable (contrast oracle `combat_sfx_mixer.gd:750-802`). | Match oracle `combat_sfx_mixer.gd:750-802`: play boss-specific cue *replacing* overlapping generic body layers (keeping `trib_cloud_strike_impact` as the cloud strike impact layer), staying within voice/duck budgets. |
| **`RC607-P2-14`** | `[PRE-EXISTING]` | `R6-N16-08` | `vfx_beats.ts:57-83,303-344` & `fight_scene.ts:467-470` bind foreground `primary`/`shadow` to the tribulation storm backdrop instead of authored `backdrop_primary`/`backdrop_shadow` (verified present on 23/23 bosses in `assets/data/vfx_recipes.json`). | Read `boss.backdrop_primary ?? boss.primary` and `boss.backdrop_shadow ?? boss.shadow` in `vfx_beats.ts` and forward them to `fight_scene.ts` backdrop uniforms. |
| **`RC607-P2-15`** | `[REGRESSION]` | `R6_H16 P2-02` | `audio_runtime.ts:238-277` (`playCueWithLateLoad`) fires decoded buffers directly into `ActiveBufferTracker` for up to 500 ms without checking `SFX_VOICE_CAP = 8` / `UI_VOICE_CAP = 4` or a `stopAll()` / `configure()` epoch. | Add a monotonic `cueEpoch` bumped on `stopAll()`/`configure()` (reject stale late-load callbacks) and enforce per-bus active-node caps (`8` SFX, `4` UI) inside `ActiveBufferTracker`. |
| **`RC607-P2-16`** | `[REGRESSION]` | `R6_H16 P2-03` | `combat_cues.ts:347-350` `collectFightPreloadStems` passes raw `ward_raise:*` to `resolveWardEventSpec` without calling `parseWardRaiseTag`, missing `46 / 57` unique ward stems on concrete `ward_raise:<id>` rows. | Normalize via `const wid = row.kind === "tal_ward" ? row.name : parseWardRaiseTag(row.name);` and skip empty IDs before calling `resolveWardEventSpec`. |
| **`RC607-P2-17`** | `[PRE-EXISTING]` | `R6_H16 P2-05` | `audio_runtime.ts:185` → `stream_deck.ts:171` (`ensureGraph(true)`) creates a suspended `AudioContext` inside `configure()` before the first user gesture, triggering autoplay warnings and `ctx.currentTime === 0` fade drift. | Defer `ensureGraph(true)` and initial `deck.play()` until `unlockPlayback()` runs on first user gesture (or `engine.context()?.state === "running"`). |
| **`RC607-P2-18`** | `[REGRESSION]` | `R6_H16 P2-06` | `vfx_timeline_scan.ts:182-196` collects `status` rows in a fixed `age <= 5000 ms` window and never prunes cleansed status auras on `row.kind === "cleanse"` (contrast oracle `fight_vfx_layer.gd:3955`). | Maintain a mutable active-status map per fighter during timeline scan; on `cleanse`, prune matching status keys (or all debuffs when `cleanse` clears generically) prior to emitting `statuses`. |
| **`RC607-P2-19`** | `[REGRESSION]` | `R6-X01-12`, dup `R6-N16-12` (P3) | `non_combat_fx_canvas.ts:20,31,163-182,292-297` & `non_combat_fx.ts:511-520`: `sheetCache` pins up to 16 `1024x1024` canvases (~`64 MiB`) forever because `clearFlipbookCanvasCache()` has zero callers, and `clearFlipbookCanvasCache()` lacks a `cacheEpoch` guard so in-flight `Image.onload` re-inserts cleared sheets. | Add `cacheEpoch` incremented in `clearFlipbookCanvasCache()` (discard stale `Image.onload` callbacks), and invoke `clearFlipbookCanvasCache()` on `NonCombatFxController` unmount/refcount-0 (or idle TTL eviction). |

### Pure Cross-Crate Handoff P2s (4 — Out of `7A`/`7B`)

| ID | Tag | Target Lane | Raw Sources | Location & Verified Defect | Concrete Fix Spec |
|---|---|---|---|---|---|
| **`RC607-P2-20`** | `[PRE-EXISTING]` | **`8A`** | `R6-X01-09` | `v2/apps/web/src/ui/overlays/PerkPickerOverlay.tsx:154` calls `playGameSfx("breakthrough")` on `commit_perk`, hijacking music with the 24 s Realm Breakthrough stinger instead of oracle `sfx_daodo_keystone_awaken`. | Switch to `playGameSfx("daodo_keystone_awaken")` (no music stinger trigger; Contract IF-04). |
| **`RC607-P2-21`** | `[REGRESSION]` | **`5C` + `8A`** | `R6-X01-10` | `WorldSummaryView` omits `biome`, `region_name`, `climate_band`, and `temp_c`, so non-winter `winter_peaks` ambience never triggers for alpine/cold regions; `TopHudBar.tsx` and `use_shell_media.ts` split `updateAudioWorldContext` ownership. | `5C` exposes `biome`, `region_name`, `climate_band`, `temp_c` on `WorldSummaryView`; `8A` consolidates `updateAudioWorldContext` solely in `use_shell_media.ts` (Contract IF-03). |
| **`RC607-P2-22`** | `[REGRESSION]` | **`8A`** | `R6-N17-P1-05` [lens slice] (P1→P2), dup `R6_H17 F-08` | `v2/apps/web/src/ui/shell/use_shell_hotkeys.ts:148-152` short-circuits `Escape` when `s.lensMenuOpen` before `EscRouter`, bypassing open modal dialogs, tooltips, and focused text inputs. | Remove the early `if (s.lensMenuOpen)` block in `use_shell_hotkeys.ts` and register `MapLensPopover` dismissal inside `EscRouter` at popover priority (Contract IF-04). |
| **`RC607-P2-23`** | `[REGRESSION]` | **`8B`** | `R6-N19-14` | `FightScreen.tsx:102,220-221,588` + 4 non-combat FX routes (`tribulation`, `abode`, `refining`, `talismans`): async `settingsReply` overwrites OS `prefers-reduced-motion: reduce` back to `false` (turning off `Calm ✓` in `FightScene` & `NonCombatFxController`), and the `Calm` toggle does not persist. | Compute effective `reducedMotion = osReducedMotion \|\| settings.reduced_motion` across `FightScreen.tsx` and all 4 FX routes, and persist explicit `Calm` toggle updates back to settings (Contract IF-05). |

---

## 8. Verified P3 Root Causes (24 — `8` in `7A`, `16` in `7B`)

### Sub-Lane `7A` P3s (8)
- **`RC607-P3-01`** `[REGRESSION]` (`R6_N15 F-13`) — `map_scene.ts:320-333,505-506`: Pointer handlers call `cameraCtrl.setViewport()` without a `> 0` guard and race `frame()`'s `fitZoomPx` resize rebuild. Guard `w > 0 && h > 0` and unify viewport sync inside one helper.
- **`RC607-P3-02`** `[REGRESSION]` (`R6_N15 F-14`) — `map_alive_accents.ts:20-24,32-34,62-64,255,305`: Chimney smoke hardcodes stale params and includes `"market"` instead of reading `assets/data/ui_hud.json` `greybox.alive.smoke` & `place_symbols.px`. Load from `ui_hud.json` (with exact matching fallback defaults).
- **`RC607-P3-03`** `[PRE-EXISTING]` (`R6_H15 P3-3`) — `map_alive_accents.ts:4-5,147,264`: Stale docstring advertises Wars & Calamities rings (`kinds 1, 2`), while `WorldRingKind = "great_project"` implements only kind `0`. Align docstring with implementation (or wire Wars/Calamities rings).
- **`RC607-P3-04`** `[PRE-EXISTING]` (`R6_H15 P3-4`) — `map_terrain_shader.ts:227-228`: `outsideDistTiles` multiplies both X and Y overflow by `max(uGridSize.x, uGridSize.y)` (`540.0`), skewing vertical ocean depth ramp by `1.5x` vs oracle `canvas_map_terrain.gdshader:114`. Multiply overflow vector by `uGridSize` before `length(...)`.
- **`RC607-P3-05`** `[PRE-EXISTING]` (`R6_H15 P3-5`) — `map_scene.ts:294-312`: `this.alive?.update(...)` runs before `frame()` calls `setViewport()`, lagging 1 frame behind resize. Sync viewport before calling `alive.update`.
- **`RC607-P3-06`** `[PRE-EXISTING]` (`R6_H15 P3-6`) — `map_shaders.ts:104`: `MARKER_FRAG` uses approximate `pow(max(c, vec3(0.0)), vec3(2.2))` instead of exact piecewise `srgbToLin` used in terrain/essence shaders. Align helper.
- **`RC607-P3-07`** `[PRE-EXISTING]` (`R6_H15 P3-7`) — `map_markers.ts:313-318`: When `url === ""`, `"" === null` is false, causing redundant placeholder redraws & GPU uploads. Normalize `const nextUrl = url && url.length > 0 ? url : null;`.
- **`RC607-P3-08`** `[PRE-EXISTING]` (`R6_H15 P3-9`) — `MapContextMenu.tsx:138-140`: Menu opens at `(rawX, rawY)` with zero cursor offset vs oracle `(12, 8)`, risking accidental hover/click on row 1. Apply `(12, 8)` offset before viewport clamping. *(Note: the other two sub-notes in `R6_H15 P3-9` — `updateBeacons` optional portrait arg and `borderKind` returning `1` for `regA === regB` — were verified benign/oracle-aligned.)*

### Sub-Lane `7B` P3s (16)
- **`RC607-P3-09`** `[PRE-EXISTING]` (`R6-N16-09`) — `audio_runtime.ts:320-327`, `audio_context.ts:130-136`: Pause Menu does not duck the `Ambience` bus by `-4 dB` (v1 FP-46 parity gap). Add `-4 dB` (`0.631` gain) pause-menu duck multiplier on `Ambience` bus.
- **`RC607-P3-10`** `[PRE-EXISTING]` (`R6-N16-10`) — `medallion_atlas.ts:296-315`: `resolveWayNodeHaloUrl` omits Chaos (`hon_don` / `chaos`), falling back to Water/Exact instead of `daodo_halo_yinyang_swirl.webp`. Add Chaos branch.
- **`RC607-P3-11`** `[PRE-EXISTING]` (`R6-N16-11`) — `dao_scene.ts:431-446`: `disposeGraphScope()` does not call `this.stopAwakeningPulse()` on graph swap. Call `this.stopAwakeningPulse()` inside `disposeGraphScope()`.
- **`RC607-P3-12`** `[PRE-EXISTING]` (`R6-X01-13`) — `resource_scope.ts:81-93`: `ResourceScope.dispose()` is not exception-safe; one throwing disposer aborts the LIFO loop and leaks remaining GPU resources. Wrap each LIFO step in `try/catch`, collect first error, finish all disposals, and rethrow (or log) after full cleanup.
- **`RC607-P3-13`** `[REGRESSION]` (`R6-X01-14`) — `fight_scene.ts:413-417`: `ensureTexture()` omits `this.hostRef?.requestRender()` after async GPU upload, leaving paused/scrubbed or post-context-restore frames stale. Call `this.hostRef?.requestRender()` on upload completion.
- **`RC607-P3-14`** `[PRE-EXISTING]` (`R6_H16 P3-01`) — `MusicPlayerWidget.tsx:47`: Raw `"inset 0 1px 3px rgba(0, 0, 0, 0.5)"` instead of Rosewood CSS token. Replace with `var(--ttd-shadow)` / inset token.
- **`RC607-P3-15`** `[PRE-EXISTING]` (`R6_H16 P3-02`) — `MusicPlayerWidget.tsx:222`: `handlePlayPause` calls `getAudioRuntime()` unconditionally, instantiating the global singleton in isolated mounts. Expose side-effect-free `peekAudioRuntime()` or accept `onTogglePause`.
- **`RC607-P3-16`** `[PRE-EXISTING]` (`R6_H16 P3-03`) — `non_combat_fx_dom.ts:37`: Dead exported `FLIPBOOK_EDGE_MASK` containing raw `rgba(...)`. Remove unused export.
- **`RC607-P3-17`** `[PRE-EXISTING]` (`R6_H16 P3-04`) — `non_combat_fx_canvas.ts:157,205`: Unused `FlipbookDrawOptions.additive` option and theoretical `"loading"` entry eviction overrun. Remove/honor `additive` and skip `"loading"` entries during eviction (plus trim post-`onload`).
- **`RC607-P3-18`** `[PRE-EXISTING]` (`R6_H16 P3-05`) — `grid_picker.ts:61`: `cellSpan` clamped to `4` cells (`16` world units), missing nodes within `11 px` hit radius at `scale = 0.25`. Raise cap or fall back to linear scan when `cellSpan > 4`.
- **`RC607-P3-19`** `[PRE-EXISTING]` (`R6_H16 P3-06`) — `edge_mesh.ts:4,19`: Stale docstring says `6-segment strip` while `EDGE_SEGMENTS = 10`. Update comment.
- **`RC607-P3-20`** `[PRE-EXISTING]` (`R6_H16 P3-07`) — `vfx_timeline_scan.ts:306,336`: Redundant `candidateFlashMs.sort` inside `buildWard` (3 sorts per frame instead of 1). Delete line `306`.
- **`RC607-P3-21`** `[PRE-EXISTING]` (`R6_H16 P3-08`) — `dao_scene.ts:342`: Unguarded `document.hidden` inside `syncMatchPulse`. Guard with `typeof document === "undefined" || !document.hidden`.
- **`RC607-P3-22`** `[PRE-EXISTING]` (`R6_H16 P3-09`) — `stream_deck.ts:208`, `audio_engine.ts:205-218`: `stream_deck.ts` `dispose()` omits `el.load()`; `connectMediaElement` does not track/disconnect created `MediaElementAudioSourceNode`. Add `el.load()` and return/track disposer.
- **`RC607-P3-23`** `[PRE-EXISTING]` (`R6_H16 P3-10`) — `dao_do/way_graph.ts:342` (+ optional `5B`/`5C` `view_dao.rs:249-270`): `DaoWayGraphView` omits `element`, hardcoding `wayMeta.element: null` (Contract IF-06). Forward `view.element ?? null` once exposed.
- **`RC607-P3-24`** `[PRE-EXISTING]` (`R6_H16 P3-13`) — `fight/palette.ts:134-152`: `clampFlashEvents` assumes pre-sorted `candidateTimestampsMs`. Sort a shallow copy before sliding-window filtering (apply alongside `RC607-P0-01`).

---

## 9. Cross-Crate Handoffs Summary (Outside `7A` & `7B`)

| Target Lane | Owned Files | Root Causes (Pure vs Hybrid) | Required Action |
|---|---|---|---|
| **`5C`** (Sim-API Host Views) | `v2/crates/sim-api/src/host_views.rs`<br>`v2/crates/sim-api/src/view_dao.rs` (`5B`/`5C`) | **Hybrid (5):** `P1-08`, `P1-10`, `P2-03`, `P2-05`, `P3-23`<br>**Pure (1 shared w/ `8A`):** `P2-21` | Implement Contracts IF-01, IF-02, IF-03 (`WorldSummaryView` climate fields), and optional IF-06 (`DaoWayGraphView.element`). |
| **`8A`** (Shell, HUD, Overlays) | `App.tsx`, `TopHudBar.tsx`, `shell_nav_effects.ts`, `use_shell_media.ts`, `use_shell_hotkeys.ts`, `ShellWindowHosts.tsx`, `PerkPickerOverlay.tsx` | **Pure (3 + 1 shared):** `P1-19` (P1), `P2-20`, `P2-21`, `P2-22`<br>**Hybrid (3):** `P1-12` (P1), `P2-07` (opt), `P2-10` | Fix `App.tsx` mount effect order (`P1-19`, regression test required); delete duplicate `updateAudioWorldContext` & DOM `querySelector` (`P1-12`, `P2-21`); wire `mapHost.setLoopPaused` (`P2-10`); move `lensMenuOpen` Escape into `EscRouter` (`P2-22`); switch `PerkPickerOverlay:154` to `daodo_keystone_awaken` (`P2-20`). |
| **`8B`** (Fight & Non-Combat FX Windows) | `FightScreen.tsx`, `tribulation`/`abode`/`refining`/`talismans` FX routes | **Pure (1):** `P2-23`<br>**Hybrid (2):** `P0-01` (P0), `P1-18` (P1) | Pass `effectiveSpeed = speed * paceMult` to `FightScene` & `evalFightFrame` (`P0-01`); pass single-budget `preloadStems` to `createLiveCombatSfxMixer` and remove `FightScreen.tsx:136` (`P1-18`); stop overwriting OS `prefers-reduced-motion: reduce` on async `settingsReply` & persist `Calm` toggle (`P2-23`). |

---

## 10. Rejected False Positives (6 — With Live-Code Proof)

| FP ID | Raw Source | Original Claim | Proof of Rejection |
|---|---|---|---|
| **`FP-01`** | `R6_H15 P2-6` (P2) | `zh_CN.po` missing 115 `ui.map.lens.*` keys & `.po` files use CRLF | Standing policy (`GEMINI.md` / `l10n-zh-sync.md`) strictly forbids agent edits to `assets/l10n/ui/zh_CN.po` (Batch API pipeline only); `MapBottomBar`/`MapLensPopover` already resolve inline `zh` fallbacks cleanly via `getCatalog(locale)` (`RC507-P1-15`), and `en.po`/`vi.po` CRLF is Windows `core.autocrlf` checkout state normalized by `po_parser.ts:261,296`. |
| **`FP-02`** | `R6_H15 P2-10` (P2) | `pickPixelRatio` (`webgl_host.ts:17-30`) `Math.max(1, ...)` exceeds 2.6M px at 1440p/4K | Intentional `1.0x` minimum DPR floor to prevent sub-native blurry downscaling on QHD/4K monitors; `MAX_FRAMEBUFFER_PIXELS` bounds high-DPR (`>1.0x`) supersampling. Independently verified PASS by `R6_N15` and `R6_X01`. |
| **`FP-03`** | `R6_H15 P3-1` (P3) | 14 `#hex` literals in `map_palettes.ts:207-226` | Comments only (`// ... #B8923A`), zero executable `#hex` literals. Previously rejected as `RC5_07 FP-3`. |
| **`FP-04`** | `R6_H15 P3-2` (P3) | `map_scene.ts` is 599 LOC | Strictly passes `<= 600` LOC policy (`599 <= 600`). Tracked as an engineering guardrail in §4 Tight-LOC Split Watchlist, not a defect. |
| **`FP-05`** | `R6_H16 P3-12` (P3) | Near-cap LOC files (`music_director.ts` 597, `audio_engine.ts` 592, `medallion_atlas.ts` 578, `non_combat_fx.ts` 576, `sfx_mixer.ts` 572) | All 5 strictly pass `<= 600` LOC policy. Tracked in §4 Tight-LOC Split Watchlist, not a defect. |
| **`FP-06`** | `R6_H15 P3-8` (P3) | `geography` keeps dark-ink sect headers & `App.tsx:404` omits `analyticalLens` prop on `<MapFloatingLabels>` | Pale terrain-relief `geography` requires dark ink + cream halo for contrast, and `placeGreatSect` (`map_label_layout.ts:242`) already stamps `label.analytical` per label so `App.tsx:404` prop is redundant (`MapFloatingLabels.tsx:85`). |

---

## 11. Complete Raw-to-Root-Cause Traceability Matrix (92 / 92)

| # | Raw Report | Raw ID | Raw Sev | Disposition | Target ID | Lane |
|---:|---|---|---|---|---|---|
| 1 | `R6_N15.md` | `F-01` | P1 | Root Cause | `RC607-P1-01` | `7A` |
| 2 | `R6_N15.md` | `F-02` | P1 | Root Cause | `RC607-P1-03` | `7A` |
| 3 | `R6_N15.md` | `F-03` | P1 | Root Cause | `RC607-P1-04` | `7A` |
| 4 | `R6_N15.md` | `F-04` | P1 | Root Cause | `RC607-P1-05` | `7A` |
| 5 | `R6_N15.md` | `F-05` | P1 | Root Cause | `RC607-P1-06` | `7A` |
| 6 | `R6_N15.md` | `F-06` | P1 | Root Cause | `RC607-P1-07` | `7A` |
| 7 | `R6_N15.md` | `F-07` | P1 | Root Cause | `RC607-P1-08` | `7A` (+`5C`) |
| 8 | `R6_N15.md` | `F-08` | P2 | Root Cause | `RC607-P2-01` | `7A` |
| 9 | `R6_N15.md` | `F-09` | P2 | Root Cause | `RC607-P2-02` | `7A` |
| 10 | `R6_N15.md` | `F-10` | P2 | Root Cause | `RC607-P2-03` | `7A` (+`5C`) |
| 11 | `R6_N15.md` | `F-11` | P2 | Duplicate Merged | `RC607-P2-04` | `7A` |
| 12 | `R6_N15.md` | `F-12` | P2 | Root Cause | `RC607-P2-05` | `7A` (+`5C`) |
| 13 | `R6_N15.md` | `F-13` | P3 | Root Cause | `RC607-P3-01` | `7A` |
| 14 | `R6_N15.md` | `F-14` | P3 | Root Cause | `RC607-P3-02` | `7A` |
| 15 | `R6_H15.md` | `P1-1` | P1 | Root Cause | `RC607-P1-02` | `7A` |
| 16 | `R6_H15.md` | `P1-2` | P1 | Duplicate Merged | `RC607-P1-05` | `7A` |
| 17 | `R6_H15.md` | `P1-3` | P1 | Duplicate Merged | `RC607-P1-08` | `7A` (+`5C`) |
| 18 | `R6_H15.md` | `P1-4` | P1 | Root Cause (P1→P2) | `RC607-P2-04` | `7A` |
| 19 | `R6_H15.md` | `P1-5` | P1 | Root Cause | `RC607-P1-09` | `7A` |
| 20 | `R6_H15.md` | `P2-1` | P2 | Root Cause | `RC607-P2-06` | `7A` |
| 21 | `R6_H15.md` | `P2-2` | P2 | Root Cause | `RC607-P2-07` | `7A` (+`8A` opt) |
| 22 | `R6_H15.md` | `P2-3` | P2 | Duplicate Merged | `RC607-P1-06` | `7A` |
| 23 | `R6_H15.md` | `P2-4` | P2 | Duplicate Merged | `RC607-P2-04` | `7A` |
| 24 | `R6_H15.md` | `P2-5` | P2 | Root Cause | `RC607-P2-08` | `7A` |
| 25 | `R6_H15.md` | `P2-6` | P2 | False Positive | `FP-01` | — |
| 26 | `R6_H15.md` | `P2-7` | P2 | Root Cause | `RC607-P2-09` | `7A` |
| 27 | `R6_H15.md` | `P2-8` | P2 | Duplicate Merged | `RC607-P2-02` | `7A` |
| 28 | `R6_H15.md` | `P2-9` | P2 | Duplicate Merged | `RC607-P1-10` | `7A` (+`5C`) |
| 29 | `R6_H15.md` | `P2-10` | P2 | False Positive | `FP-02` | — |
| 30 | `R6_H15.md` | `P3-1` | P3 | False Positive | `FP-03` | — |
| 31 | `R6_H15.md` | `P3-2` | P3 | False Positive | `FP-04` | — |
| 32 | `R6_H15.md` | `P3-3` | P3 | Root Cause | `RC607-P3-03` | `7A` |
| 33 | `R6_H15.md` | `P3-4` | P3 | Root Cause | `RC607-P3-04` | `7A` |
| 34 | `R6_H15.md` | `P3-5` | P3 | Root Cause | `RC607-P3-05` | `7A` |
| 35 | `R6_H15.md` | `P3-6` | P3 | Root Cause | `RC607-P3-06` | `7A` |
| 36 | `R6_H15.md` | `P3-7` | P3 | Root Cause | `RC607-P3-07` | `7A` |
| 37 | `R6_H15.md` | `P3-8` | P3 | False Positive | `FP-06` | — |
| 38 | `R6_H15.md` | `P3-9` | P3 | Root Cause | `RC607-P3-08` | `7A` |
| 39 | `R6_N16.md` | `R6-N16-01` | P1 | Root Cause | `RC607-P1-11` | `7B` |
| 40 | `R6_N16.md` | `R6-N16-02` | P1 | Root Cause | `RC607-P1-12` | `7B` (+`8A`) |
| 41 | `R6_N16.md` | `R6-N16-03` | P1 | Root Cause | `RC607-P1-13` | `7B` |
| 42 | `R6_N16.md` | `R6-N16-04` | P1 | Root Cause | `RC607-P1-14` | `7B` |
| 43 | `R6_N16.md` | `R6-N16-05` | P2 | Root Cause | `RC607-P2-11` | `7B` |
| 44 | `R6_N16.md` | `R6-N16-06` | P2 | Root Cause | `RC607-P2-12` | `7B` |
| 45 | `R6_N16.md` | `R6-N16-07` | P2 | Root Cause | `RC607-P2-13` | `7B` |
| 46 | `R6_N16.md` | `R6-N16-08` | P2 | Root Cause | `RC607-P2-14` | `7B` |
| 47 | `R6_N16.md` | `R6-N16-09` | P3 | Root Cause | `RC607-P3-09` | `7B` |
| 48 | `R6_N16.md` | `R6-N16-10` | P3 | Root Cause | `RC607-P3-10` | `7B` |
| 49 | `R6_N16.md` | `R6-N16-11` | P3 | Root Cause | `RC607-P3-11` | `7B` |
| 50 | `R6_N16.md` | `R6-N16-12` | P3 | Duplicate Merged | `RC607-P2-19` | `7B` |
| 51 | `R6_H16.md` | `P1-01` | P1 | Root Cause | `RC607-P1-15` | `7B` |
| 52 | `R6_H16.md` | `P1-02` | P1 | Root Cause | `RC607-P1-16` | `7B` |
| 53 | `R6_H16.md` | `P1-03` | P1 | Root Cause | `RC607-P1-17` | `7B` |
| 54 | `R6_H16.md` | `P1-04` | P1 | Duplicate Merged | `RC607-P1-12` | `7B` (+`8A`) |
| 55 | `R6_H16.md` | `P2-01` | P2 | Duplicate Merged | `RC607-P1-18` | `7B` (+`8B`) |
| 56 | `R6_H16.md` | `P2-02` | P2 | Root Cause | `RC607-P2-15` | `7B` |
| 57 | `R6_H16.md` | `P2-03` | P2 | Root Cause | `RC607-P2-16` | `7B` |
| 58 | `R6_H16.md` | `P2-04` | P2 | Duplicate Merged | `RC607-P0-02` | `7B` |
| 59 | `R6_H16.md` | `P2-05` | P2 | Root Cause | `RC607-P2-17` | `7B` |
| 60 | `R6_H16.md` | `P2-06` | P2 | Root Cause | `RC607-P2-18` | `7B` |
| 61 | `R6_H16.md` | `P3-01` | P3 | Root Cause | `RC607-P3-14` | `7B` |
| 62 | `R6_H16.md` | `P3-02` | P3 | Root Cause | `RC607-P3-15` | `7B` |
| 63 | `R6_H16.md` | `P3-03` | P3 | Root Cause | `RC607-P3-16` | `7B` |
| 64 | `R6_H16.md` | `P3-04` | P3 | Root Cause | `RC607-P3-17` | `7B` |
| 65 | `R6_H16.md` | `P3-05` | P3 | Root Cause | `RC607-P3-18` | `7B` |
| 66 | `R6_H16.md` | `P3-06` | P3 | Root Cause | `RC607-P3-19` | `7B` |
| 67 | `R6_H16.md` | `P3-07` | P3 | Root Cause | `RC607-P3-20` | `7B` |
| 68 | `R6_H16.md` | `P3-08` | P3 | Root Cause | `RC607-P3-21` | `7B` |
| 69 | `R6_H16.md` | `P3-09` | P3 | Root Cause | `RC607-P3-22` | `7B` |
| 70 | `R6_H16.md` | `P3-10` | P3 | Root Cause | `RC607-P3-23` | `7B` (+`5B`/`5C`) |
| 71 | `R6_H16.md` | `P3-11` | P3 | Duplicate Merged | `RC607-P2-12` | `7B` |
| 72 | `R6_H16.md` | `P3-12` | P3 | False Positive | `FP-05` | — |
| 73 | `R6_H16.md` | `P3-13` | P3 | Root Cause | `RC607-P3-24` | `7B` |
| 74 | `R6_X01.md` | `R6-X01-01` | P0 | Root Cause | `RC607-P0-01` | `7B` (+`8B`) |
| 75 | `R6_X01.md` | `R6-X01-02` | P0 | Root Cause | `RC607-P0-02` | `7B` |
| 76 | `R6_X01.md` | `R6-X01-03` | P1 | Duplicate Merged | `RC607-P1-11` | `7B` |
| 77 | `R6_X01.md` | `R6-X01-04` | P1 | Duplicate Merged | `RC607-P1-12` | `7B` (+`8A`) |
| 78 | `R6_X01.md` | `R6-X01-05` | P1 | Root Cause | `RC607-P1-18` | `7B` (+`8B`) |
| 79 | `R6_X01.md` | `R6-X01-06` | P1 | Root Cause | `RC607-P1-19` | Handoff `8A` |
| 80 | `R6_X01.md` | `R6-X01-07` | P1 | Root Cause | `RC607-P1-10` | `7A` (+`5C`) |
| 81 | `R6_X01.md` | `R6-X01-08` | P2 | Duplicate Merged | `RC607-P2-11` | `7B` |
| 82 | `R6_X01.md` | `R6-X01-09` | P2 | Root Cause | `RC607-P2-20` | Handoff `8A` |
| 83 | `R6_X01.md` | `R6-X01-10` | P2 | Root Cause | `RC607-P2-21` | Handoff `5C`+`8A` |
| 84 | `R6_X01.md` | `R6-X01-11` | P2 | Root Cause | `RC607-P2-10` | `7A` (+`8A`) |
| 85 | `R6_X01.md` | `R6-X01-12` | P2 | Root Cause | `RC607-P2-19` | `7B` |
| 86 | `R6_X01.md` | `R6-X01-13` | P3 | Root Cause | `RC607-P3-12` | `7B` |
| 87 | `R6_X01.md` | `R6-X01-14` | P3 | Root Cause | `RC607-P3-13` | `7B` |
| 88 | `R6_N17.md` | `R6-N17-P1-01` | P1 | Duplicate Merged | `RC607-P1-12` | `7B` (+`8A`) |
| 89 | `R6_N17.md` | `R6-N17-P1-05` *(lensMenuOpen slice)* | P1 | Root Cause (P1→P2) | `RC607-P2-22` | Handoff `8A` |
| 90 | `R6_H17.md` | `F-01` | P1 | Duplicate Merged | `RC607-P1-12` | `7B` (+`8A`) |
| 91 | `R6_H17.md` | `F-08` | P2 | Duplicate Merged | `RC607-P2-22` | Handoff `8A` |
| 92 | `R6_N19.md` | `R6-N19-14` | P2 | Root Cause | `RC607-P2-23` | Handoff `8B` |
