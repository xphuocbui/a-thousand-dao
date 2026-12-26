RAW_INPUT: P0=2 P1=22 P2=27 P3=37
ROOT_CAUSES: P0=2 P1=17 P2=17 P3=20 FALSE_POSITIVES=4 DUPLICATES_MERGED=28

# Round 5 Consolidated Root-Cause Report — Lane RC5_07 (Render & Audio)

- **Scope**: Campaign Map WebGL/shaders/picking/camera/labels (`v2/apps/web/src/render/{webgl_host.ts,spike_scene.ts,map/**}`), Fight VFX (`v2/apps/web/src/render/fight/**`), Dao Do WebGL (`v2/apps/web/src/render/dao_do/**`), Non-Combat FX (`v2/apps/web/src/render/fx/**`), 5-Bus Web Audio & `MusicPlayerWidget` (`v2/apps/web/src/audio/**`), Map HUD/ContextMenu (`MapBottomBar.tsx`, `MapLensPopover.tsx`, `MapContextMenu.tsx`, `MapFloatingLabels.tsx`), and `assets/l10n/ui/{en,vi}.po` map keys (NEVER `zh_CN.po`).
- **Input Reports Audited (88 raw items)**:
  - Primary: `R5_N15.md` (`P0=1, P1=4, P2=5, P3=5`), `R5_H15.md` (`P0=0, P1=1, P2=4, P3=8`), `R5_N16.md` (`P0=0, P1=5, P2=8, P3=5`), `R5_H16.md` (`P0=0, P1=0, P2=5, P3=12`), `R5_X01.md` (`P0=1, P1=10, P2=5, P3=5`).
  - Cross-Cutting: `R5_N18.md` (`P1-8`, `P3-6` MapContextMenu half), `R5_N17.md` (`P1-07`, `P3-02` MapBottomBar/MapLensPopover `resolveLocale` half).
- **Conservation Check**: `56 ROOT_CAUSES + 4 FALSE_POSITIVES + 28 DUPLICATES_MERGED = 88 RAW_INPUT`.
- **Verification**: Every claim was interrogated directly against live `v2/apps/web/src/**`, Rust `v2/crates/sim-session/src/views/fight.rs`, live binary/JSON/PO assets (`continent_11_grid.bin`, `world_continent.json`, `vfx_recipes.json`, `{en,vi,zh_CN}.po`), and v1 oracle (`C:/Users/xphuo/IdeaProjects/my-game-oracle/src/ui/`).
- **Hard Guardrails for Wave 12**: All web files MUST remain `<= 600` LOC and contain **zero** raw `#hex` literals in executable code (never touch `assets/l10n/ui/zh_CN.po`).
  - **Tight LOC headroom files** (extract helpers rather than growing in-place): `map_scene.ts` (591), `fight_scene.ts` (589), `audio_runtime.ts` (577), `audio_engine.ts` (576), `music_director.ts` (567), `combat_cues.ts` (565), `medallion_atlas.ts` (564), `dao_scene.ts` (552), `non_combat_fx.ts` (550), `vfx_timeline.ts` (541), `MapContextMenu.tsx` (535), `halo_mesh.ts` (531).

---

## Wave 12 Sub-Lane Partition (Strictly Disjoint)

| Sub-Lane | Ownership | Root Cause Counts | Root Cause IDs |
|---|---|---|---|
| **7A** | Map WebGL/shaders/picking/camera/labels (`render/map/**`) + Map HUD/ContextMenu (`MapBottomBar.tsx`, `MapLensPopover.tsx`, `MapContextMenu.tsx`) + `assets/l10n/ui/{en,vi}.po` (NEVER `zh_CN.po`) | `P0=1, P1=5, P2=6, P3=9` (**21**) | `RC507-P0-02`, `RC507-P1-11..15`, `RC507-P2-01..06`, `RC507-P3-01..09` |
| **7B** | Fight VFX (`render/fight/**`) + Dao Do WebGL (`render/dao_do/**`) + Non-Combat FX (`render/fx/**`) + Audio & `MusicPlayerWidget` (`audio/**`) | `P0=1, P1=11, P2=10, P3=9` (**31**) | `RC507-P0-01`, `RC507-P1-01..10`, `RC507-P1-16`, `RC507-P2-07..16`, `RC507-P3-10..16`, `RC507-P3-19..20` |
| **Cross-Crate Handoff (UI)** | UI-caller-only root causes + UI-caller halves of hybrid 7A/7B root causes (`App.tsx`, `TopHudBar.tsx`, `use_shell_media.ts`, `HudOverlaysMount.tsx`, `FightScreen.tsx`, `fight_playback_helpers.ts`, `DaoDoScreen.tsx`, `tribulation/route.tsx`, 5 other FX routes, `SettingsModal.tsx`, `GameMenuAudioStrip.tsx`, gameplay windows) | `P0=0, P1=1, P2=1, P3=2` (**4 pure** + **9 hybrid halves**) | Pure: `RC507-P1-17`, `RC507-P2-17`, `RC507-P3-17`, `RC507-P3-18`; Hybrids: `RC507-P0-01`, `RC507-P1-03`, `RC507-P1-04`, `RC507-P1-09`, `RC507-P1-10`, `RC507-P1-11`, `RC507-P1-16`, `RC507-P2-07`, `RC507-P3-08` |

---

## P0 — Critical Root Causes (2)

### `RC507-P0-01` [Lane 7B + Handoff: `TopHudBar.tsx`] — `AudioRuntime.worldCtx.onTitleScreen` initializes `true` and is never cleared, trapping campaign music in `menu` and silencing 4 of 5 ambience pools
- **Merged Raw Inputs**: `R5_X01 X01-01` (P0).
- **Exact Locations**:
  - `v2/apps/web/src/audio/audio_runtime.ts:131,138,149,214,337-340`
  - `v2/apps/web/src/audio/ambience_director.ts:49`
  - Callers (Handoff): `v2/apps/web/src/ui/hud/TopHudBar.tsx:166-170`, `v2/apps/web/src/ui/hud/use_shell_media.ts:186-189`, `v2/apps/web/src/ui/shell/shell_nav_effects.ts:81-85`.
- **True Root Cause**: `AudioRuntime` initializes `private worldCtx: AudioWorldContextPatch = { onTitleScreen: true };` (`audio_runtime.ts:214`), and `deriveAudioContexts` computes `const onTitleScreen = shell.onTitleScreen === true || world.onTitleScreen === true;` (`audio_runtime.ts:131`). `shell_nav_effects.ts:81-85` updates `shellCtx.onTitleScreen`, while neither caller of `updateAudioWorldContext` (`TopHudBar.tsx:166-170`, `use_shell_media.ts:186-189`) ever passes `onTitleScreen`. Because `||` keeps `onTitleScreen === true` forever, `music.inMenu` (priority 100) overrides `event_special`, `calamity`, `war`, all 21 `sect_theme` tracks, and all 21 `map_peace*` tracks on every screen except Fight and Tribulation, while `resolveAmbiencePool` returns `""`, permanently silencing `map_default`, `winter_peaks`, `abode_sanctum`, and `market_auction`.
- **Concrete Fix Spec (7B)**:
  1. In `v2/apps/web/src/audio/audio_runtime.ts:214`, change initializer to `private worldCtx: AudioWorldContextPatch = {};`.
  2. In `v2/apps/web/src/audio/audio_runtime.ts:131`, change derivation to prefer explicit shell state when provided: `const onTitleScreen = shell.onTitleScreen ?? world.onTitleScreen ?? false;`.
  3. Add a unit test verifying `updateShellContext({ onTitleScreen: false })` + `updateWorldContext({ season: 0, sectKey: "thien_xu" })` resolves `music.inMenu === false` (`sect_theme`) and `ambience.onTitleScreen === false` (`map_default`).
  4. See `## Cross-Crate Handoffs` for `TopHudBar.tsx:166-170` passing `onTitleScreen: !worldLoaded`.

### `RC507-P0-02` [Lane 7A] — Map traveler right-click actions (`Inspect` / `Watch Traveler`) are 100% dead due to `MapTravelerCluster` DTO field mismatch
- **Merged Raw Inputs**: `R5_N15 P0-1` (P0), `R5_H15 P1-1` (P1, dup), `R5_X01 X01-04` (P1, dup).
- **Exact Locations**:
  - `v2/packages/bridge-types/src/generated/MapTravelerCluster.ts:22-26` (generated wire schema: `sample_person_id: string | null`, `sample_name: string`)
  - `v2/apps/web/src/render/map/map_scene_helpers.ts:51-87` (`buildMapContextMenuEvent`)
  - `v2/apps/web/src/ui/overlays/MapContextMenu.tsx:44,84-85,422-455`
- **True Root Cause**: `MapTravelerCluster` defines `sample_person_id` and `sample_name` (no `person_id`/`name`). `buildMapContextMenuEvent` forwards `traveler: pick.traveler` without setting `travelerId` or `travelerName`, and when `pick.place === null && pick.traveler !== null`, uses raw cursor `Math.floor(pick.tileX/Y)` instead of `pick.traveler.tile` and omits `sample_name` from `label`. `MapContextMenu.tsx:84-85` reads `ctx.travelerId ?? ctx.traveler?.person_id ?? ""`, which is always `""` on live right-clicks, making `map-ctx-traveler-inspect` and `map-ctx-traveler-watch` unreachable.
- **Concrete Fix Spec (7A)**:
  1. In `v2/apps/web/src/render/map/map_scene_helpers.ts:36-87`, add `readonly travelerId: string; readonly travelerName: string;` to `MapContextMenuEvent`, populate `travelerId: pick.traveler?.sample_person_id ?? ""` and `travelerName: pick.traveler?.sample_name ?? ""`, and when `pick.place === null && pick.traveler !== null`, anchor `tile` on `[pick.traveler.tile[0], pick.traveler.tile[1]]` and show `pick.traveler.sample_name` in `label` (falling back to province name / coords if empty).
  2. In `v2/apps/web/src/ui/overlays/MapContextMenu.tsx:44,84-85`, type `traveler` to accept `sample_person_id?: string | null; sample_name?: string; person_id?: string; name?: string;` and resolve `ctx.travelerId ?? ctx.traveler?.sample_person_id ?? ctx.traveler?.person_id ?? ""` and `ctx.travelerName ?? ctx.traveler?.sample_name ?? ctx.traveler?.name ?? travelerId`.

---

## P1 — High-Severity Root Causes (17)

### `RC507-P1-01` [Lane 7B] — `scheduleGainTarget` snaps/clicks on steady-state linear fades (Wave 11 `cancelAndHoldAtTime` regression)
- **Merged Raw Inputs**: `R5_N16 P1-1` (P1).
- **Exact Locations**: `v2/apps/web/src/audio/gain_schedule.ts:51-75`, `v2/apps/web/src/audio/stream_deck.ts:187-196`, `v2/apps/web/src/audio/audio_engine.ts:530-548`.
- **True Root Cause**: Per W3C Web Audio API §1.9.2, `cancelAndHoldAtTime(now)` ONLY inserts an implicit hold event at `now` when an automation event actually spans `now`. After a steady-state gain has settled (`now >= ramp.endSec`), `cancelAndHoldAtTime(now)` is a no-op; the immediately following `linearRampToValueAtTime(safeTarget, now + safeDur)` therefore interpolates from the last historical event `t_prev` to `now + safeDur`, jumping straight to near `safeTarget` on sample 0 of every Music/Ambience crossfade-out, bus slider ramp, mute fade, and Music duck attack.
- **Concrete Fix Spec (7B)**:
  1. Add `priorRampActive?: boolean` to `scheduleGainTarget` (`gain_schedule.ts:40-75`), or add a `hasActiveRamp(ramp, now)` helper (`ramp.endSec > now`).
  2. When `hasCancelAndHold` is true and `mode === "linear"` and `!priorRampActive`, call `param.setValueAtTime(anchor, now)` (using finite `currentGain ?? param.value`) right after `hold.call(param, now)` so linear ramps always start at `(now, anchor)`.
  3. Pass `now < ramp.endSec` from `stream_deck.ts:195`, `audio_engine.ts:535`, and `audio_engine.ts:547`. Add a unit test verifying steady-state linear fade-out anchors at `now` even when `cancelAndHoldAtTime` exists.

### `RC507-P1-02` [Lane 7B] — `MusicDirector` resumes stale old-pool track after a context/pool switch while paused
- **Merged Raw Inputs**: `R5_N16 P1-2` (P1).
- **Exact Locations**: `v2/apps/web/src/audio/music_director.ts:238-246,273-304,548-552`.
- **True Root Cause**: While paused (`this.paused === true`), `isPlaying()` returns `false`. When a pool switch occurs during pause (e.g., entering Fight/Tribulation), `evaluateContextInternal` (`:238-245`) switches `activePool` to `"war"` without stopping `decks[activeSlot]` or clearing `this.currentTrack`. On `setPaused(false)` (`:291-303`), `active.play()` resumes the stale peaceful track BEFORE `evaluateContext(this.lastCtx)`, which then sees `samePool === true && isPlaying() === true` and returns `"keep"`, playing exploration music throughout combat.
- **Concrete Fix Spec (7B)**:
  1. In `v2/apps/web/src/audio/music_director.ts:238-245`, when `!this.isPlaying()` and `this.paused` is true, stop the paused deck and clear `this.currentTrack` before calling `this.switchPoolState(targetPool, sectKey)`:
     ```ts
     if (this.paused) {
       this.cancelFade();
       this.decks[this.activeSlot].stop();
       this.currentTrack = null;
     }
     ```
  2. Add a regression test: play `map_peace`, `setPaused(true)`, `evaluateContext({ inFight: true })`, `setPaused(false)` -> assert `decks` plays a `"war"` track, never the paused peaceful track.

### `RC507-P1-03` [Lane 7B + Handoff: `tribulation/route.tsx`] — Major Tribulation survival double-stinger clobber wipes `after_the_tribulation_rain` and leaves ambience/music stuck in `tribulation_storm`
- **Merged Raw Inputs**: `R5_X01 X01-02` (P1).
- **Exact Locations**:
  - `v2/apps/web/src/audio/audio_runtime.ts:381-386`
  - `v2/apps/web/src/audio/music_director.ts:260-272`
  - Handoff: `v2/apps/web/src/ui/windows/tribulation/route.tsx:153-154`.
- **True Root Cause**: Two compounding bugs:
  1. `audio_runtime.ts:383-385` updates `this.shellCtx = { ...this.shellCtx, inTribulation: false, tribulationSurvived: true }` on `tribulation_pass` WITHOUT calling `this.evaluateAll()`, leaving `AmbienceDirector` stuck on `tribulation_storm` thunder and `musicDirector`'s `lastCtx.inTribulation === true`.
  2. `tribulation/route.tsx:153-154` calls `playGameSfx("tribulation_pass")` immediately followed by `playGameSfx("breakthrough_success")`. The second call invokes `triggerSpecialStinger("dawn_of_a_new_realm", 24.0, "")`, and `music_director.ts:266` unconditionally overwrites `this.afterStingerTrackId = ""`, wiping `"after_the_tribulation_rain"`.
- **Concrete Fix Spec (7B)**:
  1. In `v2/apps/web/src/audio/audio_runtime.ts:383-386`, call `this.evaluateAll()` immediately after updating `this.shellCtx` on `tribulation_pass` (before `this.triggerSpecialStinger(...)`) so `AmbienceDirector` crossfades out of `tribulation_storm` and `musicDirector` receives `inTribulation: false`.
  2. In `v2/apps/web/src/audio/music_director.ts:265-267`, preserve an existing non-empty `this.afterStingerTrackId` when `this.stingerActive` is already true for the same `preferredTrackId` and the incoming `followUpTrackId.trim()` is empty.
  3. See `## Cross-Crate Handoffs` for removing the duplicate `playGameSfx("breakthrough_success")` call in `tribulation/route.tsx:154`.

### `RC507-P1-04` [Lane 7B + Handoff: `App.tsx`] — `MusicPlayerWidget` mute & volume controls bypass settings persistence and silently revert on any unrelated setting change
- **Merged Raw Inputs**: `R5_X01 X01-03` (P1).
- **Exact Locations**:
  - `v2/apps/web/src/audio/MusicPlayerWidget.tsx:17-27,203-210`
  - Handoff: `v2/apps/web/src/App.tsx:94,367`
  - v1 Oracle: `C:/Users/xphuo/IdeaProjects/my-game-oracle/src/ui/audio/music_player_widget.gd:486-515`.
- **True Root Cause**: `handleMute` and `handleVolumeChange` in `MusicPlayerWidget.tsx:203-210` call `engine.setMasterMute` / `engine.setBusVolumePct` directly without persisting to `SettingsDto`. Whenever any unrelated setting changes, `App.tsx:94`'s `useEffect([audioEngine, settings])` re-applies the stale `settings.audio_mute` and `settings.audio_music`, silently unmuting or snapping volume back.
- **Concrete Fix Spec (7B)**:
  1. Add an optional `readonly onPersistSettings?: (patch: { readonly audio_mute?: boolean; readonly audio_music?: number }) => void;` prop to `MusicPlayerWidgetProps` (`MusicPlayerWidget.tsx:17-27`).
  2. Mirror `GameMenuAudioStrip.tsx:66-100`: call `engine.setMasterMute`/`engine.setBusVolumePct` immediately for zero-latency audio feedback, queue `{ audio_mute }` / `{ audio_music }` into a 150 ms debounced `pendingPatchRef` (with immediate flush on unmount) invoking `onPersistSettings?.(patch)`.
  3. See `## Cross-Crate Handoffs` for wiring `onPersistSettings={(p) => void session.patchSettings(p)}` at `App.tsx:367`.

### `RC507-P1-05` [Lane 7B] — Generic `row.sfx_cue_key` shadows `row.name`, and `CombatSfxMixer.recipeFor` omits `tal:` / `phu_bao*` resolution (15 `phu_bao*` recipes dead + heavy-hit cooldown collisions)
- **Merged Raw Inputs**: `R5_N16 P1-3` (P1), `R5_H16 P2-01` (P2, dup).
- **Exact Locations**:
  - `v2/apps/web/src/audio/combat_cues.ts:440,478-515`
  - `v2/apps/web/src/audio/sfx_mixer.ts:254-275`
  - Backend proof: `v2/crates/sim-session/src/views/fight.rs:212-222,520-528` (unconditionally sets `sfx_cue_key = Some("combat_hit")` on `Hit`/`Soul` and `Some("combat_art")` on `Art`)
  - v1 Oracle: `C:/Users/xphuo/IdeaProjects/my-game-oracle/src/ui/audio/combat_sfx_mixer.gd:159-206`.
- **True Root Cause**: When `row.vfx_recipe_key` is `null` (every Phù Bảo strike and any art/talisman/hit lacking a VFX recipe), `combat_cues.ts:440` evaluates `(row.vfx_recipe_key ?? row.sfx_cue_key ?? row.name).trim()` to `"combat_hit"` or `"combat_art"`, discarding `row.name`. Separately, `sfx_mixer.ts:254-258` performs only a flat dict lookup (`arts[clean] ?? talismans[clean] ?? special[clean]`), never porting v1's `tal:<tpl>:t<tier>` split or `phu_bao` meta chain (`sealed_art_id` -> `phu_bao_<elem>` -> `phu_bao_t<tier>` -> `phu_bao`). All 15 shipped `phu_bao*` recipes in `sfx_recipes.json` are unreachable, and distinct heavy hits collide on the single `art:combat_hit` 50 ms cooldown bucket.
- **Concrete Fix Spec (7B)**:
  1. In `v2/apps/web/src/audio/combat_cues.ts:440`, resolve `const rowKey = (row.vfx_recipe_key ?? row.name).trim();` (drop `row.sfx_cue_key` from recipe-key lookup).
  2. In `v2/apps/web/src/audio/sfx_mixer.ts:254-275` (and `CombatAudioSink` in `combat_cues.ts:281-294`), expand `recipeFor(artId, meta?: { readonly hitKind?: string; readonly element?: string; readonly tier?: number; readonly sealedArtId?: string })` and `playArt(artId, meta)` to match v1 `combat_sfx_mixer.gd:159-206` (`arts` -> `tal:<tpl>` in `talismans` -> `phu_bao` / `pb:` chain -> `talismans[clean]` -> `special[clean]`).
  3. Pass `{ hitKind: row.hit_kind, element: normalizeAudioElement(actor.element), tier: pbRec?.tier ?? 2 }` from `combat_cues.ts:478-483`.

### `RC507-P1-06` [Lane 7B] — Fight ward mandala (`vfx_ward_mandala`) renders behind opaque portrait cards (z-order inversion vs v1)
- **Merged Raw Inputs**: `R5_X01 X01-07` (P1).
- **Exact Locations**:
  - `v2/apps/web/src/render/fight/fight_mesh_bank.ts:220-290`
  - `v2/apps/web/src/render/fight/fight_scene.ts:142-143,474-481`
  - `v2/apps/web/src/render/fight/fighter_visual.ts:290,311,334`
  - v1 Oracle: `C:/Users/xphuo/IdeaProjects/my-game-oracle/src/ui/fight/fight_screen.gd:709-725,960,984`.
- **True Root Cause**: `PortraitCardVisual` sits at `z = 0.25` with opaque `cardMesh` (`3.0 × 4.0 * cardScale`, `renderOrder = 6`), `frameMesh` (`renderOrder = 7`), and `rimMesh` (`renderOrder = 8`). `wardA`/`wardB` (`3.2 × 4.1 * cardScale`) are placed at `z = -0.12`, `renderOrder = 4` (strictly behind `cardMesh`), burying the ward shell texture, hit ripple shockwaves, Voronoi damage cracks, colorblind dashes, and shatter dissolve behind the opaque portrait card. (Additionally, `fissure`/`blade`/`inkRing` share `renderOrder = 6..8` with `PortraitCardVisual` instead of sitting cleanly in front as v1's `VfxStage z=5` does.)
- **Concrete Fix Spec (7B)**:
  1. In `v2/apps/web/src/render/fight/fight_mesh_bank.ts:220-380` and `fight_scene.ts:477-481`, establish monotonic v1 painter's order (`Portrait z=3 < Ward z=4 < VfxStage z=5`):
     - `backdrop` (`0`), `domain` (`1`), `tribVortex` (`1`), `dao` (`2`), `auraA`/`auraB` (`3`), `koActive` dimmed background overlays (`4..5`), `PortraitCardVisual` (`card=6, frame=7, rim=8` at `z=0.25..0.30`),
     - `wardA`/`wardB`: move to `z = 0.32`, `renderOrder = 9`,
     - `statusAuraMeshes`: `z = 0.36`, `renderOrder = 10`,
     - foreground VFX (`fissure=11, blade=12, inkRing=13 [koActive=4], inkRibbon=14, xianxiaRig=15, companion=16, qiBeam=17, tribPillar=17, tribSeal=18, bolts=19, projSprites=20, bloom=21 [koActive=5], flipbook=22 [koActive=5], flipbookAdd=23 [koActive=5], propBurn=24, particles=25`).
  2. Update `fight_scene_layers.ts:144,158` (`flipbookAdd`/`flipbook` `renderOrder`) and `fight_scene.ts:512,529` (`inkRing`/`bloom` `renderOrder`) to match.

### `RC507-P1-07` [Lane 7B] — Delayed-impact flash desync: `378 / 563` (67.1%) impact recipes fire `candidateFlashMs` at cast `t=0` and decay to `0.0` before impact lands
- **Merged Raw Inputs**: `R5_N16 P1-4` (P1).
- **Exact Locations**:
  - `v2/apps/web/src/render/fight/vfx_timeline_scan.ts:130-138`
  - `v2/apps/web/src/render/fight/palette.ts:138-183` (`clampFlashEvents`, `240 ms` decay)
  - `v2/apps/web/src/render/fight/vfx_timeline.ts:298,346-360,378-386`
  - `v2/apps/web/src/render/fight/fight_scene.ts:535`.
- **True Root Cause**: `vfx_timeline_scan.ts:132-137` pushes raw `row.t_ms` into `candidateFlashMs`, while Wave 11 delayed `isHit` / `struckSide` until `beatMix.hasImpact` (`vfx_timeline.ts:346-360`). Verified on live `assets/data/vfx_recipes.json`: `378 / 563` impact-bearing recipes have earliest `impact.delay_ms >= 240 ms`. By the time `beatMix.hasImpact` activates, `clampFlashEvents`'s `240 ms` decay has reached `0.0`, so struck portraits never flash and `bloom` flares prematurely at `t=0` instead of on impact.
- **Concrete Fix Spec (7B)**:
  1. In `v2/apps/web/src/render/fight/vfx_timeline_scan.ts:130-138`, for `isDamageFlash`, look up `const rec = lookupVfxRecipe(recipes, row.vfx_recipe_key ?? row.name);` and compute `earliestImpactDelay = min(b.delay_ms for b in rec.beats where b.kind === "impact")` (default `0`). Push `const flashT = row.t_ms + earliestImpactDelay;` ONLY when `flashT <= tMs` (keep KO rows unshifted at `row.t_ms`, and deduplicate equal timestamps).
  2. Sort `candidateFlashMs.sort((a, b) => a - b)` before returning so interleaved delayed impacts enter `clampFlashEvents` in strictly chronological order (required by `clampFlashEvents`'s earliest-first 1000 ms admission window).

### `RC507-P1-08` [Lane 7B] — Fight-wide `isTrib` flag hijacks all Side A (player) VFX turns during Tribulation fights
- **Merged Raw Inputs**: `R5_N16 P1-5` (P1).
- **Exact Locations**:
  - `v2/apps/web/src/render/fight/vfx_timeline.ts:276,364-368,390,405-406,460-462,525-531`
  - `v2/apps/web/src/render/fight/vfx_beats.ts:310-341`.
- **True Root Cause**: `isTrib` is true for the entire Tribulation fight regardless of `activeSide`. Five active-turn systems consume `isTrib` / `tribulation.active` unconditionally: (1) `resolveTribulationVfxState` blasts `pillarOpacity` & Phase-1 `sealOpacity` onto Side A on every Side A cast, (2) `rawFlip` overwrites every player art and heal flipbook with the boss's `trib_*.webp`, (3) `qiBeam` forces a vertical sky-drop beam on every player cast, and (4) `bolts[1..6]` overwrite player volley sprite & palette with boss secondary projectile & palette.
- **Concrete Fix Spec (7B)**:
  1. In `v2/apps/web/src/render/fight/vfx_timeline.ts:363`, define:
     `const isTribBossTurn = isTrib && isActing && (activeSide === "B" || artKey === "tribulation_strike");`
  2. Pass `isTribBossTurn` into `resolveTribulationVfxState` (`vfx_beats.ts:275-341`): keep `vortexOpacity` and Phase-2 ambient boss seal active whenever `active` (`isTrib`), but set `strikeEnv = isTribBossTurn ? Math.sin(clamp01(localT) * Math.PI) : 0` so `pillarOpacity` and Phase-1 strike `sealOpacity` animate ONLY on `isTribBossTurn`.
  3. Gate `secondaryBoltSprite` (`:390`), `bolts[i].palette` (`:405`), `rawFlip` boss override (`:460`), and `qiBeam` sky-drop override (`:525-530`) strictly on `isTribBossTurn`.

### `RC507-P1-09` [Lane 7B + Handoff: `DaoDoScreen.tsx`] — `dao_events.ts` capture-phase `window` keydown hijacks browser/app modifier shortcuts and fires over `side_trees` & modals; pointer drag lacks capture
- **Merged Raw Inputs**: `R5_X01 X01-10` (P1), `R5_H16 P3-11` (P3, dup).
- **Exact Locations**:
  - `v2/apps/web/src/render/dao_do/dao_events.ts:14-24,42-177`
  - `v2/apps/web/src/render/dao_do/dao_scene.ts:173-184`
  - Handoff: `v2/apps/web/src/ui/windows/dao_do/DaoDoScreen.tsx:279-280`.
- **True Root Cause**: `dao_events.ts:147-170` registers capture-phase `window` `keydown` calling `ev.stopImmediatePropagation()` for `0`, `+`, `=`, `-`, `w`, `a`, `s`, `d`, `Arrow*` while checking ONLY `shouldSuppressHotkey(ev)` — omitting `ev.defaultPrevented || ev.ctrlKey || ev.metaKey || ev.altKey` and omitting any interactivity gate when `side_trees` or overlays (`MasteryPopover`, `WayGlimpseModal`, `SettingsModal`) are open. Meanwhile, `pointerdown`/`pointermove`/`pointerup` (`:42-130`) lack `activePointerId`, `setPointerCapture`/`releasePointerCapture`, `pointercancel`, and `contextmenu` suppression.
- **Concrete Fix Spec (7B)**:
  1. In `v2/apps/web/src/render/dao_do/dao_events.ts:14-24`, add optional `readonly isInteractive?: () => boolean;` to `DaoEventBindingsDeps` (and forward an optional `isInteractive` callback through `DaoDoScene.bindCanvasEvents` in `dao_scene.ts:174`).
  2. In `dao_events.ts:148`, guard:
     `if (ev.defaultPrevented || ev.ctrlKey || ev.metaKey || ev.altKey || shouldSuppressHotkey(ev) || deps.isInteractive?.() === false) return;`
  3. Add `activePointerId: number | null`, `activeButton: number | null`, `canvas.setPointerCapture?.(ev.pointerId)` on `pointerdown` (ignoring secondary pointers while dragging), `pointercancel` cleanup, `releasePointerCapture` in `endDrag()`, and `contextmenu` `preventDefault()` mirroring `map_input.ts`.
  4. See `## Cross-Crate Handoffs` for passing `isInteractive` from `DaoDoScreen.tsx:279`.

### `RC507-P1-10` [Lane 7B + Handoff: 6 FX routes] — Non-Combat FX overlay scrolls off-screen on all 6 routes + flipbook cache permanent failure poisoning & per-frame listener stampede
- **Merged Raw Inputs**: `R5_X01 X01-11` (P1), `R5_N16 P2-6` (P2, dup), `R5_H16 P3-06` (P3, dup). *(Crossfade pop split cleanly into `RC507-P2-11`; double vignette + tint split cleanly into `RC507-P3-10`.)*
- **Exact Locations**:
  - `v2/apps/web/src/render/fx/non_combat_fx.ts:195-244`
  - `v2/apps/web/src/render/fx/non_combat_fx_canvas.ts:28-33,127-163,197-202,249-253`
  - Handoff (6 scroll containers): `abode/route.tsx:205` (`abode_helpers.ts:51`), `auction/route.tsx:200` (`auction_helpers.ts:26`), `refining/route.tsx:216` (`refining_helpers.ts:108`), `succession/route.tsx:272,278`, `talismans/route.tsx:180` (`talisman_helpers.ts:70`), `tribulation/route.tsx:214`.
- **True Root Cause**:
  1. All 6 consumer routes attach `controller.attachOverlay(fxStageRef.current)` onto an `overflowY: "auto"` scroll container, while `backdropEl` and `fxEl` use `position: absolute; inset: 0;` anchored at `scrollTop = 0` — scrolling down scrolls backdrops and FX bursts out of view.
  2. `non_combat_fx_canvas.ts:135,155,197-201` appends a fresh anonymous arrow closure into `existing.listeners` (`Set`) on EVERY rAF frame while a sheet decodes; when `img.onload` fires, all N stale closures run synchronously in one frame.
  3. `non_combat_fx_canvas.ts:31,150,159` caches transient failures as `{ state: "failed" }` permanently (no retry TTL), uses FIFO eviction instead of LRU, and never zeros evicted `canvas.width = canvas.height = 0` backing stores.
- **Concrete Fix Spec (7B)**:
  1. In `v2/apps/web/src/render/fx/non_combat_fx.ts:195-244`: when `attachOverlay(parent)` attaches to a scrollable container (`scrollHeight > clientHeight`), pin `backdropEl`/`fxEl` to the visible viewport slice (`top: ${parent.scrollTop}px; height: ${parent.clientHeight}px` kept in sync via a passive `scroll` listener + `ResizeObserver` cleaned up in `detachOverlay()`) as defense-in-depth alongside the 6-route structural container split in `## Cross-Crate Handoffs`.
  2. In `v2/apps/web/src/render/fx/non_combat_fx_canvas.ts:28-163`:
     - Replace `listeners: Set<() => void>` with `listeners: Map<HTMLCanvasElement, () => void>` keyed by target `canvas` so each active canvas stores at most 1 latest callback (zero stampede).
     - Change failed entry to `{ readonly state: "failed"; readonly retryAtMs: number }` (`Date.now() + 15_000`), evicting and retrying once expired.
     - Refresh `sheetCache` recency on `ready` hits (true LRU) and zero `evicted.sheet.canvas.width = evicted.sheet.canvas.height = 0` on eviction and in `clearFlipbookCanvasCache()`.

### `RC507-P1-11` [Lane 7A + Handoff: `HudOverlaysMount.tsx`] — Right-clicking outside an open `MapContextMenu` is silently dropped and replays stale target context
- **Merged Raw Inputs**: `R5_N15 P1-1` (P1), `R5_X01 X01-05` (P1, dup), `R5_N18 P1-8` (P1, dup).
- **Exact Locations**:
  - `v2/apps/web/src/ui/overlays/MapContextMenu.tsx:294-305`
  - `v2/apps/web/src/render/map/map_scene.ts:503-510`, `v2/apps/web/src/render/map/map_host.ts:151-180`
  - Handoff: `v2/apps/web/src/ui/overlays/HudOverlaysMount.tsx:194`, `v2/apps/web/src/App.tsx:437`
  - v1 Oracle: `C:/Users/xphuo/IdeaProjects/my-game-oracle/src/ui/windows/map_context_menu.gd:55` (`right_clicked_outside`).
- **True Root Cause**: `MapContextMenu.tsx:296-303` re-dispatches `ttd:map-context-menu` with `{ ...ctx, x: ev.clientX, y: ev.clientY }` (carrying over the previous tile's `provinceId`/`placeId`/`traveler`/`tile`/`label`). Worse, `App.tsx:437` sets `hasActiveOverlay = true` while `map_context` is open, so `HudOverlaysMount.tsx:194` immediately drops the event — right-clicking elsewhere on the map does nothing.
- **Concrete Fix Spec (7A)**:
  1. Add `pickContextMenuAtClient(clientX: number, clientY: number): void` on `MapScene` (converting `clientX/Y` via `this.canvasRef.getBoundingClientRect()` and calling `this.emitContextMenuAt(...)`) and expose it on `MapControls` (`window.__ttdMapControls`) in `map_host.ts` (keep `map_scene.ts <= 600` LOC by trimming the redundant `placeMarks()` filter loop per `RC507-P2-04`).
  2. Also listen for a `ttd:map-context-repick` CustomEvent (`{ clientX, clientY }`) in `map_input.ts` (owned by `scope`) forwarding to `onContextMenu`, OR have `MapContextMenu.tsx:296-303` call `onClose()` and then dispatch `ttd:map-context-repick` (on the next microtask/rAF or synchronously once `HudOverlaysMount` permits replacing `map_context`) so `MapScene` performs a fresh hit-test at `(ev.clientX, ev.clientY)` matching v1 `right_clicked_outside`.
  3. See `## Cross-Crate Handoffs` for `HudOverlaysMount.tsx:194` / `App.tsx:437` allowing replacement when `map_context` is the only active overlay.

### `RC507-P1-12` [Lane 7A] — `MapScene` permanently loses `playerPortraitUrl` on every remount (Fight/Dao Do return or `webglcontextrestored`)
- **Merged Raw Inputs**: `R5_N15 P1-2` (P1), `R5_H15 P2-1` (P2, dup), `R5_X01 X01-06` (P1, dup).
- **Exact Locations**: `v2/apps/web/src/render/map/map_scene.ts:65,195,253,487` (seam: `App.tsx:238-240`, `FightScreen.tsx:190`, `DaoDoScreen.tsx:286`).
- **True Root Cause**: `MapScene.setPlayerPortraitUrl(url)` (`map_scene.ts:253`) forwards directly to `this.markers` without caching `url` on `MapScene`. Every `mount()` (context restore or returning from Fight/Dao Do via `mountMap()`) constructs a brand-new `MapMarkerLayers` initialized with the placeholder silhouette, while `App.tsx:238-240`'s `useEffect([playerPortraitUrl])` never re-runs because the URL string is unchanged.
- **Concrete Fix Spec (7A)**:
  1. Add `private playerPortraitUrl: string | null = null;` to `MapScene` (`map_scene.ts`).
  2. Save `this.playerPortraitUrl = url;` in `setPlayerPortraitUrl(url)` and call `this.markers.setPlayerPortraitUrl(this.playerPortraitUrl);` in `mount()` right after `new MapMarkerLayers(...)` (`map_scene.ts:195-196`).
  3. Add a unit test verifying `setPlayerPortraitUrl("/assets/portraits/...")` survives `dispose()` + `mount()` remount cycle.

### `RC507-P1-13` [Lane 7A] — `trade_routes` lens hides all 966 sea trade lane tiles (`ROAD_LANE == 3`)
- **Merged Raw Inputs**: `R5_N15 P1-3` (P1).
- **Exact Locations**:
  - `v2/apps/web/src/render/map/map_terrain_shader.ts:300,371-375,386-398`
  - `v2/apps/web/src/render/map/map_binary_data.ts:264` (`elevRoadTempRgba.g = round((road / 3) * 255)`)
  - Verified live data: `assets/map/continent_11_grid.bin` contains `1,479` `ROAD=1`, `1,259` `ROAD=2`, and **`966` `ROAD=3` sea lane tiles — 100% of which lie on `MAIN == 18` (`waterCov >= 0.995`)**.
- **True Root Cause**: `uRoadOverlay` is evaluated strictly inside `if (waterCov < 0.995)` (`map_terrain_shader.ts:300,371-375`), so every sea trade lane tile (`ROAD == 3`) is skipped.
- **Concrete Fix Spec (7A)**:
  1. In `v2/apps/web/src/render/map/map_terrain_shader.ts:392-399` (after `outCol = mix(land, seaCol, waterCov);`, alongside the water branch), when `uHasTerrainExtra > 0.5 && uRoadOverlay > 0.005 && waterCov > 0.001`:
     - Sample `float seaRoad = texture2D(uElevRoadTempTex, clampTileUv).g;`
     - Compute `float laneMask = smoothstep(0.70, 0.92, seaRoad) * waterCov * uRoadOverlay;`
     - Blend maritime trade lane pigment in sRGB (`vec3 seaLaneSrgb = uColorblind > 0.5 ? vec3(0.90, 0.62, 0.00) : vec3(0.86, 0.64, 0.24);`, or distinct warm brass-amber against cool sea) over `outCol` (`laneMask * 0.68`).

### `RC507-P1-14` [Lane 7A] — `MapAliveAccents` caps chimney smoke at the first 48 raw place IDs, starving 5 of 7 Great Seats and 41 cities/minor seats
- **Merged Raw Inputs**: `R5_N15 P1-4` (P1). *(Also noted in `R5_H15 P3-4`.)*
- **Exact Locations**: `v2/apps/web/src/render/map/map_alive_accents.ts:18-20,234-249` (verified against `assets/data/world_continent.json` & `v2/crates/sim-session/src/host_views.rs:58`).
- **True Root Cause**: `places` arrives sorted by numeric `id` (`1..1494`); `world_continent.json` has `501` smoke-eligible settlements. Taking the first `MAX_SMOKE_SOURCES = 48` sequentially fits only `Tùng Đào Cung` (`id=2`, rank 2) and `Thiên Xu Tông` (`id=5`, rank 5), starving the other 5 Great Seats (`Băng Tâm Các` `id=214`, `Phượng Minh Cung` `id=449`, `Lạc Hà Tông` `id=558`, `Thính Vũ Lâu` `id=874`, `Thúy Vi Tông` `id=1110`) plus 41 cities/minor seats.
- **Concrete Fix Spec (7A)**:
  1. In `v2/apps/web/src/render/map/map_alive_accents.ts:234`, define a tier rank helper (`great_seat=0, city=1, minor_seat=2, sect_hall=3, town=4, market=5, village=6`), filter `SMOKE_SETTLEMENT_KINDS`, sort by `(tierRank, p.id)`, and take the top `MAX_SMOKE_SOURCES` (optionally raise `MAX_SMOKE_SOURCES` from `48` to `96` — still only 288 tiny pooled quads — so all 7 Great Seats + all cities/minor seats receive smoke).

### `RC507-P1-15` [Lane 7A] — `MapBottomBar` and `MapLensPopover` render all 27 map-lens & traveler labels in English under `zh_CN` and collapse `en_PSEUDO` to `"en"`
- **Merged Raw Inputs**: `R5_N17 P1-07` (P1), `R5_N15 P2-1` (P2, dup), `R5_N17 P3-02` (`MapBottomBar`/`MapLensPopover` `resolveLocale` half, P3, dup).
- **Exact Locations**:
  - `v2/apps/web/src/ui/hud/MapBottomBar.tsx:83-104,208,377`
  - `v2/apps/web/src/ui/hud/MapLensPopover.tsx:168-189`
  - Verified live data: `assets/l10n/ui/zh_CN.po` has `0` `ui.map.lens.*` entries; `L10nStore.lookupEntry` (`v2/apps/web/src/l10n/l10n.ts:481-495`) silently falls back to `en.po`.
- **True Root Cause**: `localized()` calls `l10n.t(key)` and checks only `!out.startsWith("[MISSING:")`. Because `l10n.t(key)` falls back to `en.po` when `zh_CN.po` lacks a key, it returns English text and bypasses every handcrafted inline `zh` string in `MapBottomBar` and `MapLensPopover` (causing mixed UI like `"行旅: Watched"`). Furthermore, `resolveLocale()` checks only `"vi" | "zh_CN"` (reading `backingLocale()`), collapsing `"en_PSEUDO"` to `"en"` so inline `trUiText` calls skip `pseudoTransform`.
- **Concrete Fix Spec (7A)**:
  1. In `MapBottomBar.tsx:83-104` and `MapLensPopover.tsx:168-189`, preserve `PSEUDO_LOCALE` in `resolveLocale` (reading `locale || l10n?.activeLocale() || "en"`).
  2. Mirror `shell_host_helpers.ts:80-90` inside `localized()`: check `const cat = l10n.getCatalog(locale === PSEUDO_LOCALE ? "en" : locale);` and use `l10n.t(key)` ONLY when `cat?.entries.has(key)` is true (with non-empty `msgstr`); otherwise fall through to `trUiText(locale, en, vi, zh, l10n)`. (Do NOT edit `zh_CN.po`.)

### `RC507-P1-16` [Lane 7B + Handoff: `FightScreen.tsx`] — Fight scrubbing wipes `CombatRowTracker` without replaying prior rows, corrupting ward shatter audio, climax pulse & heal detection
- **Merged Raw Inputs**: `R5_X01 X01-09` (P1).
- **Exact Locations**:
  - `v2/apps/web/src/audio/combat_cues.ts:304-315`, `v2/apps/web/src/audio/combat_row_state.ts:110-269`
  - Handoff: `v2/apps/web/src/ui/windows/fight/FightScreen.tsx:305-318,390-397`.
- **True Root Cause**: `FightScreen.tsx:309` calls `resetCombatAudioState` on scrub (resetting `wardLeft=0`, `wardId=""`, `hp=hpMax`, `climaxPlayed=false`) and sets `lastAudioRowRef.current = -1`. On subsequent Play from `curMs > 0`, the loop skips every row with `row.t_ms <= curMs`, leaving `CombatRowTracker` desynced from fight state (ward shatters play generic absorb with wrong material, climax pulse replays, heal delta compares against `hpMax`).
- **Concrete Fix Spec (7B)**:
  1. Add `syncCombatAudioStateToTime(sink: CombatAudioSink, playback: FightPlaybackView, tMs: number): number` in `v2/apps/web/src/audio/combat_cues.ts` (delegating silent replay of `tal_ward`, `effect/ward_raise`, `hit` ward consume, `pulse`, `updateHpQi`, `checkClimaxOnce` to a method `replayToTime(playback, tMs): number` on `CombatRowTracker` in `combat_row_state.ts`, keeping `combat_cues.ts <= 600` LOC) returning the highest replayed `row.index` (`-1` if none).
  2. Export `syncCombatAudioStateToTime` from `v2/apps/web/src/audio/index.ts` and add unit tests verifying post-scrub ward shatter & climax suppression.
  3. See `## Cross-Crate Handoffs` for wiring `FightScreen.tsx:305-318`.

### `RC507-P1-17` [Cross-Crate Handoff (UI): `FightScreen.tsx`] — `FightScene.setColorblind` is dead code; colorblind ward dashes never activate and live settings edits never reach an open `FightScreen`
- **Merged Raw Inputs**: `R5_X01 X01-08` (P1).
- **Exact Locations**: `v2/apps/web/src/ui/windows/fight/FightScreen.tsx:213-217,354` (target API: `v2/apps/web/src/render/fight/fight_scene.ts:192-195,495`).
- **True Root Cause**: `FightScene.setColorblind(flag)` is implemented and drives `uColourblindDashed` on `wardA`/`wardB`, but `FightScreen.tsx:217` only calls `setReducedMotion(settingsReply.reduced_motion)` once on mount, never calling `setColorblind(...)` and never observing live `data-colorblind` / `data-reduced-motion` dataset updates while open.
- **Concrete Fix Spec**: Routed wholly to UI lane under `## Cross-Crate Handoffs` (zero `7B` edits needed; `FightScene.setColorblind` is already live).

---

## P2 — Medium-Severity Root Causes (17)

### `RC507-P2-01` [Lane 7A] — Campaign Map linear vs sRGB mismatches across terrain `inkPreserve`/relief/snow, `MIST_FRAG`/`SPARKLE_FRAG` luma keying, and `CRANE_FRAG` washout
- **Merged Raw Inputs**: `R5_X01 X01-12` (P2), `R5_N15 P2-2` (P2, dup), `R5_H15 P2-2` (P2, dup).
- **Exact Locations**:
  - `v2/apps/web/src/render/map/map_terrain_shader.ts:302-317,326,342,379`
  - `v2/apps/web/src/render/map/map_essence_weave_shader.ts:212-253,316-327`
  - `v2/apps/web/src/render/map/map_alive_layer.ts:398-399,408`
  - v1 Oracle: `C:/Users/xphuo/IdeaProjects/my-game-oracle/src/ui/map/canvas_map_terrain.gdshader:156,193`.
- **True Root Cause**:
  1. `uFarTex`/`uLandTex` upload as `THREE.SRGBColorSpace`, so `land` is **linear RGB** at `map_terrain_shader.ts:302`. Computing `luma` and `inkPreserve = smoothstep(0.06, 0.34, luma)` on linear RGB maps thresholds to sRGB `0.27..0.62`, crushing `uElevTint`, `uDangerOverlay`, and fallback `snowMask` (`smoothstep(0.30, 0.72, luma)` -> sRGB `0.58..0.87`) over dark forests/mountains. Multiplying linear `land` by sRGB-authored relief `shade` (`:315-316`) also halves relief contrast vs v1.
  2. `MIST_FRAG` and `SPARKLE_FRAG` sample `SRGBColorSpace` textures (`map_alive_layer.ts:398-399`) and key `smoothstep(0.08, 0.72, lum)` on **linear** RGB (hard-clipping sRGB `<= 0.317`), unlike `ELEM_ATLAS_FRAG:294` which converts via `linToSrgb(tex.rgb)`. Srgb `uTint` also passes through `#include <colorspace_fragment>` (double-gamma lift).
  3. `CRANE_FRAG` (`:325-326`) passes sRGB sumi-e ink `vec3(0.08, 0.06, 0.05)` into `#include <colorspace_fragment>`, encoding dark ink `(20,15,13)` into medium grey-brown `(80,69,63)`.
- **Concrete Fix Spec (7A)**:
  1. In `map_terrain_shader.ts:303-317`, compute `vec3 landSrgb = linToSrgb(land); float luma = dot(landSrgb, vec3(0.299, 0.587, 0.114)); float inkPreserve = smoothstep(0.06, 0.34, luma);` and apply relief in sRGB (`land = srgbToLin(landSrgb * mix(1.0, shade, uReliefStrength));`).
  2. In `map_essence_weave_shader.ts:212-253` (`MIST_FRAG`/`SPARKLE_FRAG`), add `linToSrgb`/`srgbToLin`, compute luma key on `linToSrgb(tex.rgb)`, and output `srgbToLin(uTint) * (0.85 + 0.25 * tex.rgb)` before `#include <colorspace_fragment>` (or drop `#include <colorspace_fragment>` and blend consistently in display sRGB).
  3. In `map_essence_weave_shader.ts:316-327` (`CRANE_FRAG`), drop `#include <colorspace_fragment>` (matching `BORDER_FRAG`/`ESSENCE_WEAVE_FRAG`) or encode ink in linear `vec3(0.007, 0.005, 0.004)`.

### `RC507-P2-02` [Lane 7A] — In-progress Great Project labels flash `1.0 -> 0.02` at `8.10 px/tile`, and `alwaysShow` (`isPlayerPlace`) is suppressed below `8.1`
- **Merged Raw Inputs**: `R5_N15 P2-3` (P2).
- **Exact Locations**: `v2/apps/web/src/render/map/map_labels.ts:260,365,377,383`, `v2/apps/web/src/render/map/map_label_layout.ts:111-116`.
- **True Root Cause**: `map_labels.ts:377` computes `const isFarLandmark = isCompletedProject || (hasProject && cam.pxPerTile < 8.1);`. Crossing from `8.09` to `8.10 px/tile` flips `isFarLandmark` from `true` (`opacity = 1.0`) to `false` (`smoothstep(8.04, 8.76, 8.10) = 0.020`), causing a 98% blink on in-progress Great Project nameplates. Meanwhile, `map_labels.ts:260` sets `alwaysShow = isPlayerPlace || isCompletedProject`, yet line `365` drops any non-project seat below `8.1`, suppressing `isPlayerPlace` below `8.1`.
- **Concrete Fix Spec (7A)**:
  1. In `map_labels.ts:365`, guard `if (!isCompletedProject && !hasProject && anchor.alwaysShow !== true && cam.pxPerTile < 8.1) continue;`.
  2. In `map_labels.ts:377`, set `const isFarLandmark = isCompletedProject || hasProject || anchor.alwaysShow === true;` so every landmark visible below `8.1` stays smoothly at `opacity = 1` across `8.10..8.76`.

### `RC507-P2-03` [Lane 7A] — Out-of-bounds and deep-ocean right-clicks emit invalid coordinates and leave `"Claim / Open Abode"` enabled
- **Merged Raw Inputs**: `R5_N15 P2-4` (P2).
- **Exact Locations**: `v2/apps/web/src/render/map/map_scene.ts:503-510`, `v2/apps/web/src/render/map/map_scene_helpers.ts:60-86`, `v2/apps/web/src/ui/overlays/MapContextMenu.tsx:87,502-503` (v1 oracle: `map_view.gd:7825` `in_bounds`).
- **True Root Cause**: `emitContextMenuAt` / `buildMapContextMenuEvent` do not check `0 <= tx < MAP_GRID_WIDTH && 0 <= ty < MAP_GRID_HEIGHT`, emitting negative/out-of-grid coordinates over outer sea margins and deep sea (`provinceId === 0`). `MapContextMenu.tsx:502` disables `map-ctx-abode` only when `abodeTileArg.length === 0`, leaving `"Claim / Open Abode"` clickable over off-map or open-ocean tiles.
- **Concrete Fix Spec (7A)**:
  1. In `map_scene.ts:503-510`, suppress context menu emission when `pick.place === null && pick.traveler === null && (pick.tileX < 0 || pick.tileX >= MAP_GRID_WIDTH || pick.tileY < 0 || pick.tileY >= MAP_GRID_HEIGHT)`.
  2. In `MapContextMenu.tsx:502`, change `disabled={abodeTileArg.length === 0 || (provinceId.length === 0 && placeId.length === 0)}` so deep-ocean clicks cannot invoke Abode claim.

### `RC507-P2-04` [Lane 7A] — `province_picker.ts` hits unrevealed places via base-circle fallback, lets overhanging `great_seat` hijack unrelated north travelers, and drops coastal traveler `provinceId`
- **Merged Raw Inputs**: `R5_N15 P2-5` (P2), `R5_H15 P2-3` (P2, dup/merged).
- **Exact Locations**: `v2/apps/web/src/render/map/province_picker.ts:90-117,152-177`, `v2/apps/web/src/render/map/map_scene.ts:490-499`.
- **True Root Cause**:
  1. `province_picker.ts:90` guards only the upright icon box with `if (pxPerTile >= look.revealPx)`, letting the 12 px base-circle fallback (`:114-117`) hit unrevealed villages/mines for direct callers (forcing `map_scene.ts:494-498` to run a redundant `placeMarks()` filter loop).
  2. `pickMapEntity` tests `traveler` and `place` independently; if a traveler stands north of a `great_seat` inside its 66.6 px spire overhang (`traveler.place_id !== place.id`), `buildMapContextMenuEvent` overwrites the target with `pick.place`'s tile/place/province/label.
  3. When `place === null && traveler !== null` and the 14 px traveler disc overhangs coastal sea (`rawProvinceId === 0`), `provinceId` does not fall back to `traveler.tile`.
- **Concrete Fix Spec (7A)**:
  1. In `province_picker.ts:90`, replace `if (pxPerTile >= look.revealPx) {` with `if (pxPerTile < look.revealPx) continue;` so unrevealed places are excluded from both icon and base-circle hit tests; remove the duplicate `placeMarks()` pre-filter from `map_scene.ts:494-498` (also freeing 5 LOC in `map_scene.ts`).
  2. In `province_picker.ts:161-170`: if `traveler !== null && place !== null && traveler.place_id !== place.id`, check whether the cursor is closer to `traveler.tile` than `place.tile` (or whether `place` only matched via icon overhang rather than base circle); when the traveler hit wins, set `place = null` so the traveler's own tile/province/name drives the menu.
  3. When `place === null && traveler !== null && rawProvinceId === 0`, resolve `provinceId` via `pickProvinceId(idGrid, traveler.tile[0] + 0.5, traveler.tile[1] + 0.5)`.

### `RC507-P2-05` [Lane 7A] — `map_input.ts` hotkeys fire behind open modals/overlays, and `pointerdown`/`pointerup` allow multi-pointer & chorded-button drag corruption
- **Merged Raw Inputs**: `R5_H15 P2-4` (P2).
- **Exact Locations**: `v2/apps/web/src/render/map/map_input.ts:57-76,111-120,177-187`.
- **True Root Cause**:
  1. `onKeyDown` (`:178`) checks only `ev.defaultPrevented || ev.ctrlKey || ev.metaKey || ev.altKey || shouldSuppressHotkey(ev)`, so `0`/`+`/`=`/`-`/`Arrow*` pan/zoom the map behind open modals/dialogs (`SettingsModal`, `GameMenuOverlay`, `MapLensPopover`, `ProvinceLedgerPanel`).
  2. `pointerdown` (`:63`) omits `if (activePointerId !== null) return;`, letting a second pointer overwrite capture state.
  3. `pointerup` (`:113`) matches `activePointerId` without checking `ev.button === activeButton`, so releasing RMB during an LMB drag cancels the LMB drag.
- **Concrete Fix Spec (7A)**:
  1. In `map_input.ts`, track `activeButton: number | null = null;`, bail on `pointerdown` if `activePointerId !== null`, and ignore `pointerup` when `activeButton !== null && ev.button !== activeButton` (resetting `activeButton = null` in `endDrag`).
  2. In `onKeyDown`, ignore map navigation hotkeys when an open modal/dialog/menu blocks the map (`document.querySelector('[role="dialog"], [role="alertdialog"], [role="menu"], [data-testid="settings-modal"]') !== null` or an `isInteractive?: () => boolean` handler guard).

### `RC507-P2-06` [Lane 7A] — `MapScene.mount()` resets camera position & zoom on every Fight / Dao Do return
- **Merged Raw Inputs**: `R5_X01 X01-15` (P2).
- **Exact Locations**: `v2/apps/web/src/render/map/map_scene.ts:135-138` (callers: `FightScreen.tsx:190`, `DaoDoScreen.tsx:286`).
- **True Root Cause**: `MapScene.mount()` executes `if (!restoring) { this.userMovedCamera = false; this.cameraCtrl.setViewport(1280, 720, true); }` unconditionally. Returning from Fight or Dao Do calls `window.__ttdMapControls.mountMap()` (`restoring === false`), wiping the player's pan/zoom state and snapping back to full-continent fit.
- **Concrete Fix Spec (7A)**:
  1. Track `private cameraInitialized = false;` on `MapScene`. Inside `mount()`, fit the continent ONLY when `!restoring && !this.cameraInitialized`, then set `this.cameraInitialized = true;` (preserving `cameraCtrl` and `userMovedCamera` across Fight/Dao Do roundtrips; explicit `resetView()` still resets to continent fit).

### `RC507-P2-07` [Lane 7B + Handoff: `FightScreen.tsx`] — `collectFightPreloadStems` starves 100% of fight recipes in tribulation mode & has zero live callers
- **Merged Raw Inputs**: `R5_N16 P2-1` (P2), `R5_H16 P3-02` (P3, dup).
- **Exact Locations**:
  - `v2/apps/web/src/audio/combat_cues.ts:318-378`
  - `v2/apps/web/src/audio/combat_cue_tables.ts:25-49`
  - `v2/apps/web/src/audio/audio_runtime.ts:391-401`
  - Handoff: `v2/apps/web/src/ui/windows/fight/FightScreen.tsx:218-220,344-346`.
- **True Root Cause**: In `collectFightPreloadStems(..., { isTribulation: true })`, the 9 fixed opening stems consume `4,153,728 B` against `FIGHT_PRELOAD_MAX_BYTES = 4,404,019 B`, leaving `250,291 B < DEFAULT_RECIPE_STEM_BYTES_EST (286,720 B)`, so zero occurring art/ward/mechanic stems ever pass `tryAdd`. Meanwhile, `collectFightPreloadStems` has zero live callers: `FightScreen.tsx:218-220` unconditionally preloads `combat_win`/`combat_loss` (`0.879 MiB`) even during tribulation, and `createCombatSfxMixer` (`audio_runtime.ts:391-401`) unconditionally preloads `ward_shatter_bell` (`645 KiB`) even when no death-refusal occurs.
- **Concrete Fix Spec (7B)**:
  1. In `combat_cues.ts:318-378` & `combat_cue_tables.ts:25-49`: lower fixed opening overhead in tribulation mode (drop one-shot `sfx/combat_start` & `sfx/tribulation_start` from the preload budget since they trigger before combat rows or load on demand, and use realistic `DEFAULT_RECIPE_STEM_BYTES_EST = 160 * 1024` matching median combat stems) so at least the top 6–8 occurring art/ward/mechanic stems fit cleanly under `6.0 MiB` total (including the `1.123 MiB` UI cues).
  2. In `audio_runtime.ts:391-401`, accept optional `preloadStems?: readonly string[]` in `createCombatSfxMixer` (skipping redundant `death_refusal_trigger` / fixed preloads when caller supplies `collectFightPreloadStems(...)`).
  3. See `## Cross-Crate Handoffs` for wiring `FightScreen.tsx` to pass `collectFightPreloadStems(liveFight, h.sfxRecipes, { isTribulation: isTrib })`.

### `RC507-P2-08` [Lane 7B] — `afterStingerTrackId` (`after_the_tribulation_rain`) locks `MusicDirector` in an infinite `event_special` loop
- **Merged Raw Inputs**: `R5_N16 P2-2` (P2), `R5_H16 P3-03` (P3, dup).
- **Exact Locations**: `v2/apps/web/src/audio/music_director.ts:440-449,467-498` (caller: `audio_runtime.ts:382-385`).
- **True Root Cause**: When the `dawn_of_a_new_realm` stinger finishes (`onTrackEnded:443` or `onStingerTimeout:486`), `MusicDirector` sets `this.lastCtx = { ...(this.lastCtx ?? {}), specialEvent: true, preferredTrackId: followUp }` and clears `stingerActive = false`. When `after_the_tribulation_rain` ends, `onGapTimeout` (`:467-473`) re-evaluates `this.lastCtx`, sees `specialEvent: true` + `preferredTrackId: "after_the_tribulation_rain"`, and replays it indefinitely until an unrelated context push overwrites `lastCtx`.
- **Concrete Fix Spec (7B)**:
  1. Add a `private followUpTrackPending = false;` flag on `MusicDirector`. Set it `true` when queuing `followUp` in `onTrackEnded`/`onStingerTimeout`; once `startNextTrack`/`beginCrossfade` begins playing `followUp`, clear `specialEvent: false` and `preferredTrackId: undefined` on `this.lastCtx` (and clear `followUpTrackPending = false`) so the next silence gap transitions naturally back to the underlying world/sect pool.

### `RC507-P2-09` [Lane 7B] — Unreachable `tk_` boss cue branch in `tribulation_strike` dispatch + duplicate `tribulation_start` SFX fired twice per strike
- **Merged Raw Inputs**: `R5_N16 P2-3` (P2), `R5_H16 P2-04` (P2, dup).
- **Exact Locations**: `v2/apps/web/src/audio/combat_cues.ts:451-477` (v1 oracle: `C:/Users/xphuo/IdeaProjects/my-game-oracle/src/ui/fight/fight_screen.gd:5483,5506,5557`).
- **True Root Cause**: In `case "art":` (`combat_cues.ts:451-458`), `if (nameLow.startsWith("tk_"))` returns early via `break`, making line `455`'s ternary `nameLow.startsWith("tk_") ? row.name : ""` strictly unreachable; in both `art` and `hit` rows for `tribulation_strike`, `playTribulationStrike` always receives `""` instead of `playback.side_b.person_id` / `side_b.name`, silencing bespoke `boss_tk_*.ogg` layers. Additionally, both `case "art":` (`:456`) and `case "hit":` (`:472`) call `onGameSfx?.("tribulation_start")`, blasting the battle-opening horn twice per strike (v1 `fight_screen.gd` never triggers `tribulation_start` on strike rows).
- **Concrete Fix Spec (7B)**:
  1. In `v2/apps/web/src/audio/combat_cues.ts:451-477`, resolve `const bossId = nameLow.startsWith("tk_") ? row.name : (playback.side_b.person_id?.startsWith("tk_") ? playback.side_b.person_id : playback.side_b.name.startsWith("tk_") ? playback.side_b.name : "");`, pass `bossId` into `mixer.playTribulationStrike(bossId)`, and remove both per-strike `onGameSfx?.("tribulation_start")` calls (`:456` and `:472`).

### `RC507-P2-10` [Lane 7B] — Late-loaded async combat stems bypass `COMBAT_VOICE_CAP = 6` between `0.25 s` and `0.50 s`
- **Merged Raw Inputs**: `R5_N16 P2-4` (P2), `R5_H16 P3-05` (P3, dup).
- **Exact Locations**: `v2/apps/web/src/audio/sfx_mixer.ts:80,88,450-476`.
- **True Root Cause**: `fireLayer` acquires a `VoicePool` slot with `DEFAULT_VIRTUAL_VOICE_SEC = 0.25` (`:80`), which expires at `0.25 s`, while the async `loader(entry.stem, onReady)` callback fires `play()` up to `MAX_LATE_START_SEC = 0.50` (`:88`) without re-verifying or re-acquiring a voice slot, letting late-arriving stems exceed `COMBAT_VOICE_CAP = 6`.
- **Concrete Fix Spec (7B)**:
  1. In `v2/apps/web/src/audio/sfx_mixer.ts:462-472`, inside the `onReady(loadedBuf)` callback, re-acquire a voice slot with the decoded duration `Math.max(0.05, (loadedBuf.duration || DEFAULT_VIRTUAL_VOICE_SEC) / entry.pitchScale)` (or extend the held slot only if still owned by this request, else re-acquire) and skip `play()` if `this.voices.acquire(...) < 0`.

### `RC507-P2-11` [Lane 7B] — Non-combat flipbook temporal crossfade leaves `idx0` at `100%` alpha, causing brightness pulsing and frame-boundary strobe pops
- **Merged Raw Inputs**: `R5_N16 P2-5` (P2). *(Also noted in `R5_X01 X01-11` item 4.)*
- **Exact Locations**: `v2/apps/web/src/render/fx/non_combat_fx_canvas.ts:218-246` (v1 oracle: `C:/Users/xphuo/IdeaProjects/my-game-oracle/src/ui/fight/shaders/vfx_flipbook_add.gdshader:37-43`).
- **True Root Cause**: `drawFlipbookCanvasFrame` draws `idx0` at `ctx.globalAlpha = clamp01(alpha)` (never multiplied by `1 - fracT`) and then draws `idx1` over it with `source-over` at `alpha * fracT`. Sparks unique to `idx0` stay at 100% opacity until `fracT = 0.99` and vanish abruptly to 0% on the next frame.
- **Concrete Fix Spec (7B)**:
  1. In `v2/apps/web/src/render/fx/non_combat_fx_canvas.ts:219-245`, weight `idx0` by `const w0 = idx1 !== idx0 && fracT > 0.02 ? 1 - fracT : 1; ctx.globalAlpha = clamp01(alpha * w0);`, and composite `idx1` using `ctx.globalCompositeOperation = "lighter"` at `ctx.globalAlpha = clamp01(alpha * fracT)` so blended output approximates v1's energy-conserving `c0 * (1 - fracT) + c1 * fracT` without dark mid-transition dips.

### `RC507-P2-12` [Lane 7B] — Fight ward shader ignores all 57 `vfx_recipes.json` ward `color` and 23 `rotation_deg_per_sec` definitions
- **Merged Raw Inputs**: `R5_N16 P2-7` (P2), `R5_H16 P3-08` (P3, dup).
- **Exact Locations**:
  - `v2/apps/web/src/render/fight/persistent_layer.ts:19-31` (`WardVisualState`)
  - `v2/apps/web/src/render/fight/vfx_timeline.ts:448-453,477-487`
  - `v2/apps/web/src/render/fight/fight_scene.ts:475-496`
  - Verified live data: `57 / 57` wards in `vfx_recipes.json` specify `color` and `23` distinct `rotation_deg_per_sec` (`-24.5..+34.0 deg/s`).
- **True Root Cause**: `vfx_timeline.ts:448-453` extracts only `style` and `texture_path` from `wardRecA`/`wardRecB`, discarding `color`, `element`, and `rotation_deg_per_sec`. `fight_scene.ts:482,496` hardcodes `this.elapsedSeconds * 0.45` (`+25.78 deg/s`) and overwrites `uTintColor`/`uCoreColor` with the fighter's innate `aura.palette`.
- **Concrete Fix Spec (7B)**:
  1. Add `readonly tintRgb: Rgb; readonly coreRgb: Rgb; readonly rotationRadPerSec: number;` to `WardVisualState` (`persistent_layer.ts:19-31`).
  2. In `vfx_timeline.ts:448-487`, derive `tintRgb = rgbFromHex(wardRec?.color, wardPal.mid)`, `coreRgb = wardPal.core`, and `rotationRadPerSec = ((wardRec?.rotation_deg_per_sec ?? 25.8) * Math.PI) / 180` (where `wardPal = resolveElementPalette(wardRec?.element ?? fighterElem)`).
  3. In `fight_scene.ts:482,496` (or helper extracted to `fight_scene_layers.ts`), bind `uAngleRad = this.reducedMotion ? 0 : this.elapsedSeconds * ward.rotationRadPerSec`, `uTintColor = ward.tintRgb`, and `uCoreColor = ward.coreRgb`.

### `RC507-P2-13` [Lane 7B] — `lookupWardRecipe` substring fallback lets `status` rows overwrite active fighter ward visuals
- **Merged Raw Inputs**: `R5_H16 P2-03` (P2).
- **Exact Locations**: `v2/apps/web/src/render/fight/vfx_timeline_scan.ts:169-171`, `v2/apps/web/src/render/fight/vfx_recipes_loader.ts:204-208`.
- **True Root Cause**: `scanFightTimeline` executes `if (lookupWardRecipe(recipes, row.name) !== null) wardKey[statusTarget] = row.name;` on every `status` row, while `lookupWardRecipe` matches `key.toLowerCase().includes(lower) || entry.style.toLowerCase() === lower`. Common status names (`frost`, `ice`, `seal`, `silence`, `blood`, `soul`, `wind`, `thunder`, `sword`, etc. — 21 collisions) therefore hijack and swap the fighter's active ward visual mid-fight.
- **Concrete Fix Spec (7B)**:
  1. Add `lookupWardRecipeExact(bundle, wardId)` in `vfx_recipes_loader.ts` (exact key / case-insensitive key / normalized slug only — NO `.includes(lower)` or `style` fallback) and use it at `vfx_timeline_scan.ts:169` (or restrict `wardKey` assignment strictly to `tal_ward` and `effect/ward_raise:*` rows).

### `RC507-P2-14` [Lane 7B] — Fight VFX aspect-ratio distortion (`proj_*.webp` 24% squash & `prop_phubao_channel_seal.webp` 1.5× stretch) + zeroed `rimMask` under `uBlackKey > 0.5`
- **Merged Raw Inputs**: `R5_X01 X01-13` (P2), `R5_H16 P2-02` (P2, dup), `R5_H16 P3-01` (P3, dup).
- **Exact Locations**:
  - `v2/apps/web/src/render/fight/fight_scene_layers.ts:209` (`projSpriteMeshes`)
  - `v2/apps/web/src/render/fight/fight_scene.ts:539-553` (`propBurn`)
  - `v2/apps/web/src/render/fight/shaders/strokes_and_proj.ts:408-418` (`VFX_PROP_BURN_FRAG`)
  - v1 Oracle: `fight_vfx_layer.gd:49,1553,1580,11154,11249`, `vfx_prop_burn.gdshader:54-60`.
- **True Root Cause**:
  1. All 26 `assets/vfx/projectiles/proj_*.webp` sprites are `512×256` (aspect `2.0`), yet `fight_scene_layers.ts:209` scales `psMesh` to `(cmd.scale * 1.3, cmd.scale * 0.85, 1)` (aspect `1.529`, squashing projectiles 24% horizontally).
  2. `assets/vfx/props/prop_phubao_channel_seal.webp` (`256×384`, 2:3 RGB, 0 refs in `vfx_recipes.json`) is scaled uniformly to 1:1 (`pbMesh.scale.setScalar`, `fight_scene.ts:539`) instead of preserving its 2:3 aspect (`88×132` in v1) and is never bound on `pb_start`/`pb_interrupt` rows.
  3. In `strokes_and_proj.ts:414-416`, `minNa` reads raw neighbor `.a` (`1.0` everywhere on alpha-less RGB `prop_phubao_channel_seal`), forcing `baseA - minNa <= 0` and silencing `rimMask` whenever `uBlackKey > 0.5`.
- **Concrete Fix Spec (7B)**:
  1. Pass `aspectOf` into `applyBoltSprites` (`fight_scene_layers.ts:174,209`) and scale `psMesh` preserving true texture aspect (`const asp = aspectOf(cmd.spriteUrl); const h = cmd.scale * 0.80; psMesh.scale.set(h * asp, h, 1);`).
  2. Wire `pb_start`/`pb_interrupt` in `vfx_timeline.ts:538` to bind `prop_phubao_channel_seal.webp` on `propBurn`, scale `pbMesh` in `fight_scene.ts:539` by `aspectOf(f.propBurn.url)` (`scale * aspect, scale, 1` when `aspect < 1`), and extract a GLSL helper `samplePropAlpha(vec2 uv)` in `strokes_and_proj.ts:406-418` so both `baseA` and the 4 `minNa` neighbor taps apply the `uBlackKey` luminance key.

### `RC507-P2-15` [Lane 7B] — Fight first-frame CPU texture retention, unbounded `imageCache`, and `onContextRestored` `ResourceScope` accumulation
- **Merged Raw Inputs**: `R5_X01 X01-14` (P2).
- **Exact Locations**:
  - `v2/apps/web/src/render/fight/fight_scene.ts:112-122,153,222,340-366`
  - `v2/apps/web/src/render/fight/fight_scene_layers.ts:88-115`
  - `v2/apps/web/src/render/fight/vfx_recipes_loader.ts:298-315`.
- **True Root Cause**:
  1. `FightScene.mount()` (`:153`) runs `this.applyFrameState()` while `this.lastRenderer === null`, forcing initial textures (`arena` backdrop, initial wards/auras) onto the CPU-retained `tex.image = img` fallback instead of `createImageBitmap` + `initTexture` + `bitmap.close()`.
  2. `imageCache` (`vfx_recipes_loader.ts:298-315`) retains every decoded `HTMLImageElement` in CPU RAM for the entire fight duration, defeating `uploadOwnedImageTexture`'s bitmap release.
  3. `onContextRestored` (`fight_scene.ts:112-122`) disposes textures directly without a replaceable child `assetScope` (unlike `DaoDoScene`), leaking dead disposers/closures into `this.scope` across resets and skipping a paused-state redraw.
- **Concrete Fix Spec (7B)**:
  1. Add `setRenderer(renderer: THREE.WebGLRenderer | null)` (or capture `host.renderer` via `attachHost(host)` on `FightScene` mirroring `MapScene`/`DaoDoScene`) before `mount()`, and move dynamic fight textures onto a replaceable child `assetScope = new ResourceScope()` disposed and recreated inside `onContextRestored` (triggering `host?.renderOnce(0)` when restored).
  2. In `vfx_recipes_loader.ts:298-315`, cap `imageCache` via LRU (or add `releaseVfxImage(url)` invoked right after GPU upload completes in `FightScene.ensureTexture`) so decoded `HTMLImageElement`s do not accumulate in RAM. *(Keep `fight_scene.ts <= 600` LOC by keeping texture-upload helpers in `fight_scene_layers.ts`.)*

### `RC507-P2-16` [Lane 7B] — Dao Do awakening pulse stamps `t0` before cold async WebP fetch/decode, clipping or skipping the first burst
- **Merged Raw Inputs**: `R5_N16 P2-8` (P2).
- **Exact Locations**: `v2/apps/web/src/render/dao_do/dao_scene.ts:124-133,419-431`.
- **True Root Cause**: `daodo_halo_60_awakening_pulse.webp` is not preloaded on mount. `triggerAwakening` stamps `t0: performance.now()` before `this.haloCache.request(...)` fetches and decodes the image. By the time `stepAwakeningPulse` runs, network + decode latency has already consumed most or all of `AWAKENING_PULSE_MS = 700 ms`, truncating or immediately skipping the burst (`p >= 1`).
- **Concrete Fix Spec (7B)**:
  1. Change `pulseState.t0` type to `number | null` initialized to `null` in `triggerAwakening` (`dao_scene.ts:126`), and stamp `if (ps.t0 === null) ps.t0 = performance.now();` inside `stepAwakeningPulse` (`:425`) only once `this.haloCache.get(url) !== null`.
  2. Optionally pre-warm `this.haloCatalog?.awakeningPulseUrl` inside `kickstartAssetLoads()`.

### `RC507-P2-17` [Cross-Crate Handoff (UI): Gameplay Windows, `SettingsModal.tsx`, `GameMenuAudioStrip.tsx`, `TopHudBar.tsx`] — 8 shipped gameplay SFX cues, Settings `slider_tick`, and 4 `winter_peaks` ambience fields are unwired dead audio paths
- **Merged Raw Inputs**: `R5_X01 X01-16` (P2).
- **Exact Locations**:
  - Verified zero callers outside `v2/apps/web/src/audio/ui_cues.ts`: `sfx_trade_spirit_stones`, `sfx_sect_rank_bell`, `sfx_dao_companion_guzheng`, `beast_tame`, `achievement_unlock`, `sfx_gp_pledge`, `sfx_gp_setback`, `sfx_gp_stage_complete`.
  - `slider_tick`: absent from `SettingsModal.tsx` (10 sliders) and `GameMenuAudioStrip.tsx` (3 sliders).
  - `winter_peaks` ambience fields (`biome`, `climateBand`, `tempC`, `regionName`): absent from `TopHudBar.tsx:166-170`.
- **Concrete Fix Spec**: Routed wholly to UI lanes under `## Cross-Crate Handoffs` (all `.ogg` files and `ui_cues.ts` / `ambience_director.ts` definitions are already live and verified on disk).

---

## P3 — Minor / Polish Root Causes (20)

### `RC507-P3-01` [Lane 7A] — `MapStreamRibbons` GPU `uWaveTime` modulo (`time % 10000`) desyncs from CPU `ribbonCycle` after 10,000 s
- **Merged Raw Inputs**: `R5_N15 P3-1` (P3), `R5_X01 X01-18` (P3, dup).
- **Exact Location**: `v2/apps/web/src/render/map/map_stream_ribbons.ts:154,173`.
- **True Root Cause**: `uWaveTime` receives `time % 10000` while `ribbonCycle(plan, time)` receives unwrapped `time`. Because `10000` is not a multiple of ribbon `period` (`5.6..10.2 s`), CPU path respawns desync from GPU `life = 0` after 2.78 h, causing mid-flight path pops.
- **Concrete Fix Spec (7A)**: Pass a single consistent `wrappedTime` (or per-ribbon cycle-relative epoch / unwrapped `time` modulo period) to both `uWaveTime` and `ribbonCycle`.

### `RC507-P3-02` [Lane 7A] — `placeGreatSect` early-return can return an earlier overlapping candidate instead of the clean candidate
- **Merged Raw Inputs**: `R5_N15 P3-2` (P3).
- **Exact Location**: `v2/apps/web/src/render/map/map_label_layout.ts:239-256`.
- **True Root Cause**: The zero-overlap early return at `:254` runs outside `if (score < bestScore)`. If an unshifted candidate had minor overlap (`seatOv = 2 -> score = 4.0`) and a later shifted candidate has zero overlap (`dySteps = -1 -> score = 6.0`), `bestLabel` stays on the overlapping candidate yet `:254` immediately returns it.
- **Concrete Fix Spec (7A)**: Move the zero-overlap early return inside `if (score < bestScore)` AND weight overlap penalties (`takenOv * 40 + seatOv * 20`) strictly above positional shift penalties so any overlap-free candidate always beats an overlapping one.

### `RC507-P3-03` [Lane 7A] — `map_input.ts` leaks right-drag state on off-canvas release & `MapScene.onLeave` skips clearing non-province hover
- **Merged Raw Inputs**: `R5_N15 P3-3` (P3).
- **Exact Locations**: `v2/apps/web/src/render/map/map_input.ts:58-62,112-139`, `v2/apps/web/src/render/map/map_scene.ts:220-228`.
- **True Root Cause**: `pointerup` returns early when `!dragging`, so RMB release never resets `rightPressPos`, and `pointerleave` never clears `rightPressPos`/`rightDragged`. Meanwhile `MapScene.onLeave` gates `onProvinceHover?.(null)` on `this.hoverProvId !== 0`, leaving HUD hover stuck after leaving a sea-lane traveler or `provinceId === 0` pin.
- **Concrete Fix Spec (7A)**: Reset `rightPressPos = null; rightDragged = false;` on `pointerup` (`ev.button === 2`) and `pointerleave` in `map_input.ts`; track `private hasHover = false;` in `MapScene` (or clear unconditionally on `onLeave` whenever `hasHover` is true).

### `RC507-P3-04` [Lane 7A] — `MapContextMenu.tsx`: stale `resolvedSeatId`, hardcoded `"Close"` `aria-label`, missing `zh_CN` `"Travel Here"`, and menu left open after Travel/Blink/Watch
- **Merged Raw Inputs**: `R5_N15 P3-4` (P3), `R5_N18 P3-6` (`MapContextMenu` half, P3, dup).
- **Exact Locations**: `v2/apps/web/src/ui/overlays/MapContextMenu.tsx:75,92-112,215-285,348,366-383,445-456,514` (v1 oracle: `map_context_menu.gd:252-260`).
- **True Root Cause**: `useEffect` never resets `setResolvedSeatId("")` when `provinceId`/`rawPlaceId` changes; close button has hardcoded English `aria-label="Close"`; `"Travel Here"` omits 3rd `zh` arg (`"前往此处"`); and Travel/Blink/Watch keep the menu open after succeeding instead of dismissing with a toast like v1.
- **Concrete Fix Spec (7A)**: Call `setResolvedSeatId("")` at the start of the effect (`:93`); localize `aria-label` via `uiText(lang, "Close", "Đóng", "关闭")`; supply `zh` strings for `"Travel Here"` (`"前往此处"`) and remaining `uiText` calls; on `res.ok` in Travel/Blink/Watch, emit a `ttd:toast` with `res.message` and call `onClose()`.

### `RC507-P3-05` [Lane 7A] — `MapProgressiveCache`: missing render callback on async load, no `AbortController` fetch timeout, and missing `chunkCount <= 6` scale hysteresis
- **Merged Raw Inputs**: `R5_N15 P3-5` (P3), `R5_H15 P3-2` (P3, dup).
- **Exact Locations**: `v2/apps/web/src/render/map/map_progressive_cache.ts:294,328-330`, `v2/apps/web/src/render/map/map_paper_chunks.ts:83-84`.
- **True Root Cause**: Completed async chunks do not notify `onAssetReady` / `host.requestRender()` (stalling paused/deterministic single-frame renders); hung fetches lack an `AbortController` timeout (`15 s`) and can exhaust `MAX_PARALLEL_LOADS = 4`; and `paperChunkScale` flips strictly at `chunkCount <= 6` with zero hysteresis, causing `@1`/`@0.5` reload churn when panning 1 px across a chunk boundary at high DPR.
- **Concrete Fix Spec (7A)**: Add optional `onChunkReady?: () => void` wired to `this.callbacks.onAssetReady?.()`, wrap `fetch` in an `AbortController` timeout (`15_000 ms`, cleared in `finally` & `clear()`), and pass `prevScale` into `paperChunkScale` to promote to `1` at `<= 6` and demote to `0.5` only at `> 8` (or budget pressure).

### `RC507-P3-06` [Lane 7A] — Danger/road overlay colorblind parity & tier-2 legibility
- **Merged Raw Inputs**: `R5_H15 P3-1` (P3).
- **Exact Locations**: `v2/apps/web/src/render/map/map_terrain_shader.ts:371-382` (v1 oracle: `map_screen.gd:6349-6350`).
- **True Root Cause**: `TERRAIN_FRAG` lacks a `uColorblind` uniform for `uDangerOverlay`/`uRoadOverlay` (v1 shifts `#A62626 -> #D55E00` and `#D47B2A -> #E69F00`), and tier-2 danger (`byte=85` -> `0.333`) blends at only `~3.3%` (`smoothstep(0.20, 0.98, 0.333)`).
- **Concrete Fix Spec (7A)**: Add `uColorblind` float uniform synced in `MapScene.setColorblind`, switch danger/road overlay pigments to Okabe-Ito vermilion/amber under `uColorblind > 0.5`, and adjust danger curve (`pow(smoothstep(0.18, 0.98, ert.a), 0.72)`) so tier 2 reads distinctly from safe tier 1 while preserving tier 5 vs 6 separation.

### `RC507-P3-07` [Lane 7A] — `project_stage` & `undefined` guard gaps in `collectProjectProvinceIds` / `MapAliveAccents` + unreachable `sect_war`/`calamity` rings
- **Merged Raw Inputs**: `R5_H15 P3-4` (P3), `R5_X01 X01-17` (P3, dup).
- **Exact Locations**: `v2/apps/web/src/render/map/map_palettes.ts:297-305`, `v2/apps/web/src/render/map/map_alive_accents.ts:138,251,331-339`.
- **True Root Cause**: `collectProjectProvinceIds` and `MapAliveAccents.syncWorldState` check only `project_key.length > 0` without `(project_stage ?? 0) >= 1 || project_completed === true` (unlike `projectIconSlot` in `map_place_marks.ts:69`); `map_alive_accents.ts:251` uses `p.project_key !== null` (throwing if `undefined`); and `sect_war`/`calamity` branches in `writeRing` (`:331-339`) are never emitted.
- **Concrete Fix Spec (7A)**: Share a helper `hasVisibleProject(p)` checking `p.project_key != null && p.project_key.length > 0 && ((p.project_stage ?? 0) >= 1 || p.project_completed === true)` across `map_palettes.ts` and `map_alive_accents.ts`, and remove or wire the dead `sect_war`/`calamity` branches cleanly.

### `RC507-P3-08` [Lane 7A + Handoff: `App.tsx`] — `MapBottomBar` static legend lacks `aria-pressed`/swatches & 2 inline strings bypass `.po`
- **Merged Raw Inputs**: `R5_H15 P3-5` (P3).
- **Exact Locations**: `v2/apps/web/src/ui/hud/MapBottomBar.tsx:129-159,208,236-260,377`, `assets/l10n/ui/{en,vi}.po` (Handoff: `App.tsx:311`).
- **True Root Cause**: Row 1 legend buttons omit `aria-pressed={normalizedLens === item.lensId}` and color swatches; lines `208` (`"Travelers"`) and `377` (`"Show all village and mine labels"`) bypass `l10n` `.po` lookup.
- **Concrete Fix Spec (7A)**: Add `aria-pressed={normalizedLens === item.lensId}` on Row 1 buttons, route `"Travelers"` (`ui.map.lens.travelers_short`) and `"Show all village and mine labels"` (`ui.map.names_hint`) through `localized(...)`, and add matching keys to BOTH `assets/l10n/ui/en.po` and `assets/l10n/ui/vi.po` (NEVER `zh_CN.po`). See `## Cross-Crate Handoffs` for `normalizeLensId` in `App.tsx:311`.

### `RC507-P3-09` [Lane 7A] — Minor map input, picking, and portrait-swap edge cases
- **Merged Raw Inputs**: `R5_H15 P3-7` (P3).
- **Exact Locations**: `v2/apps/web/src/render/map/map_scene.ts:297-300`, `map_input.ts:177-186`, `province_picker.ts:96,104`, `map_markers.ts:238,327`.
- **True Root Cause**: (1) Diagonal Arrow pan is unnormalized (`√2 × 420 px/s` vs v1 `dir.normalized()`). (2) `0`/`+`/`=`/`-` omit `ev.preventDefault()` and v1 `Home` reset shortcut is absent. (3) Equal-`tile[1]` icon tie-break in `province_picker.ts:104` disagrees with `map_symbols.ts:162`'s `(seat(a) - seat(b) || a.id - b.id)` and ignores the `0.45 px/tile` reveal fade. (4) Switching from loaded portrait A to failing URL B (`img === null`) in `map_markers.ts:327` retains stale portrait A instead of reverting to the placeholder medallion.
- **Concrete Fix Spec (7A)**: Normalize `(mx, my)` by `Math.hypot(mx, my)` in `map_scene.ts:299`; call `ev.preventDefault()` on `0`/`+`/`=`/`-`/`Home` in `map_input.ts`; align equal-Y tie-break in `province_picker.ts:104` with `map_symbols.ts:162`; clear `this.loadedPortraitUrl = null` and redraw silhouette when `img === null` in `map_markers.ts:327`.

### `RC507-P3-10` [Lane 7B] — Non-combat flipbook applies double radial vignette & ignores `fx.accentRgb` and `fx.additive`
- **Merged Raw Inputs**: `R5_N16 P3-1` (P3). *(Also noted in `R5_X01 X01-11` item 3 & `R5_H16 P3-06`.)*
- **Exact Locations**: `v2/apps/web/src/render/fx/non_combat_fx_dom.ts:107-112,135-138`, `v2/apps/web/src/render/fx/non_combat_fx_canvas.ts:108-112,190-248` (v1 oracle: `non_combat_vfx_fx.gd:452`).
- **True Root Cause**: `bakeKeyedSheetCanvas` bakes `1 - smoothstep(0.68, 0.97, r)` into pixel alpha, and `createFxDom` reapplies identical `FLIPBOOK_EDGE_MASK` via CSS `maskImage` (`vig^2` shrinkage). `drawFlipbookCanvasFrame` also drops `fx.accentRgb` tint and `fx.additive`.
- **Concrete Fix Spec (7B)**: Remove redundant `maskImage`/`-webkit-mask-image` from `non_combat_fx_dom.ts:109-110`; pass optional `accentRgb` into `drawFlipbookCanvasFrame` and apply subtle v1 tint modulation when non-neutral.

### `RC507-P3-11` [Lane 7B] — 301-Way sky brass compass pinned to screen center (`wp - uCenter`) + minor `sky_shader.ts` / `edge_mesh.ts` v1 astrolabe parity
- **Merged Raw Inputs**: `R5_N16 P3-2` (P3), `R5_H16 P3-10` (P3, dup).
- **Exact Locations**: `v2/apps/web/src/render/dao_do/sky_shader.ts:162-210` (v1 oracle: `dao_do_sky.gdshader:185-231`), `v2/apps/web/src/render/dao_do/edge_mesh.ts:170-185`.
- **True Root Cause**: `sky_shader.ts:200` computes `float rWorld = length(wp - uCenter);`, canceling `uCenter` so panning drags the 301-Way compass glued to the viewport center. Main mode also omits v1's `r=95.8` companion hairline, 5 major Wu Xing cardinal ticks, and antique brass `vec3(0.84, 0.64, 0.34)` ring tint.
- **Concrete Fix Spec (7B)**: Change `sky_shader.ts:200` to `float rWorld = length(wp);`, and restore v1's `r=95.8` hairline, `tick_maj` cardinal ticks, and antique brass `vec3(0.84, 0.64, 0.34)` tint on main-mode astrolabe rings.

### `RC507-P3-12` [Lane 7B] — Dao Do pre-mount `setStateOverlay({ matchIds })` skips match pulse timer & `HaloTextureCache` lacks failure retry backoff
- **Merged Raw Inputs**: `R5_N16 P3-3` (P3).
- **Exact Locations**: `v2/apps/web/src/render/dao_do/dao_scene.ts:141-171,376-388`, `v2/apps/web/src/render/dao_do/medallion_atlas.ts:500-546`.
- **True Root Cause**: Calling `setStateOverlay` with `matchIds` before `mount()` exits `syncMatchPulse()` early (`outerScope === null`), and `mount()` never calls `this.syncMatchPulse()`. In `HaloTextureCache.request()`, failed fetches delete `url` from `inFlight` with zero retry cooldown, re-fetching broken URLs on every camera move.
- **Concrete Fix Spec (7B)**: Invoke `this.syncMatchPulse()` at the end of `DaoDoScene.mount()` (`dao_scene.ts:169`), and add a `failedRetryAtMs = new Map<string, number>()` (`15_000 ms` TTL) guard to `HaloTextureCache.request()`.

### `RC507-P3-13` [Lane 7B] — `render/fight/portrait_resolver.ts` `loadPortraitsManifest()` permanently memoizes `null` on transient fetch failure
- **Merged Raw Inputs**: `R5_N16 P3-4` (P3).
- **Exact Location**: `v2/apps/web/src/render/fight/portrait_resolver.ts:237-254`.
- **True Root Cause**: `manifestPromise` is never cleared when `!res.ok` or `.catch()` fires, permanently disabling cast/tier fallback portrait resolution after a single transient error.
- **Concrete Fix Spec (7B)**: Clear `manifestPromise = null` when `!res.ok` or inside `.catch()` (gated by a short retry timestamp) mirroring `loadVfxRecipes()`.

### `RC507-P3-14` [Lane 7B] — Fight timeline edge cases: suppressed opponent `basic_attack` flash, asymmetric `daoArray.y`/`inkRing.y`, and `floatingNumbers < 10` dropping newest hits
- **Merged Raw Inputs**: `R5_N16 P3-5` (P3), `R5_H16 P3-07` (P3, dup).
- **Exact Locations**: `v2/apps/web/src/render/fight/vfx_timeline.ts:356-360,514-515,533`, `v2/apps/web/src/render/fight/vfx_timeline_scan.ts:207`.
- **True Root Cause**: (1) `struckSide` gates `activeRow` on `!recipeHasImpactBeat || beatMix.hasImpact` even when `actingSide(activeRow) !== activeSide`, suppressing an opponent's instant hit flash while the other side winds up a delayed art. (2) `daoArray.y` hardcodes `baseA.y` and `inkRing.y` hardcodes `toPos.y` even when `inkRing.x` switches to `fromPos.x`. (3) `floatingNumbers.length < 10` drops newer damage popups instead of evicting the oldest.
- **Concrete Fix Spec (7B)**: (1) Apply `recipeHasImpactBeat` gating to `activeRow` only when `actingSide(activeRow) === activeSide`. (2) Set `daoArray.y = isActing ? (activeSide === "A" ? baseA.y : baseB.y) : -0.1` and `inkRing.y = beatMix.hasImpact ? toPos.y : isActing ? (beatMix.hasCastSigil ? fromPos.y : toPos.y) : -0.1`. (3) Keep the 10 most recent entries (`if (floatingNumbers.length >= 10) floatingNumbers.shift(); floatingNumbers.push(...);`).

### `RC507-P3-15` [Lane 7B] — Tier-3 swell always uses `bell_charge` regardless of element
- **Merged Raw Inputs**: `R5_H16 P3-04` (P3).
- **Exact Location**: `v2/apps/web/src/audio/sfx_mixer.ts:287-292` (v1 oracle: `combat_sfx_mixer.gd:941-947`).
- **True Root Cause**: v2 hardcodes `"combat/cast/bell_charge"` for all Tier-3 arts, whereas v1 uses `"combat/cast/bell_charge"` for `metal`/`earth`/`thunder`/`light`/`phys` and `"combat/cast/qi_channel"` for other elements (`fire`/`water`/`ice`/`wood`/`wind`/`soul`/`chaos`).
- **Concrete Fix Spec (7B)**: Pick `primarySwell = BELL_ELEMENTS.has(recipe.element) ? "combat/cast/bell_charge" : "combat/cast/qi_channel"` with fallback to the alternate stem in `sfx_mixer.ts:287-292`.

### `RC507-P3-16` [Lane 7B] — Unreachable `isOpen ? ... : ...` dead ternary branches in `halo_mesh.ts`
- **Merged Raw Inputs**: `R5_H16 P3-09` (P3).
- **Exact Location**: `v2/apps/web/src/render/dao_do/halo_mesh.ts:444,461-465`.
- **True Root Cause**: Line `444` executes `if (!isOpen) continue;`, leaving the false branches (`: 3`, `: 2.65`, `: 0.42`) on lines `461-465` strictly unreachable.
- **Concrete Fix Spec (7B)**: Simplify lines `461-465` to `priority: isMajor ? 1 : 2`, `radiusWorld: baseD * (isMajor ? 3.05 : 2.05) * 0.5`, `alpha: (isMajor ? 0.92 : 0.85) * masteryDim`.

### `RC507-P3-17` [Cross-Crate Handoff (UI): `fight_playback_helpers.ts`] — Unused divergent `isTribulationPlayback` duplicate in `fight_playback_helpers.ts`
- **Merged Raw Inputs**: `R5_H16 P2-05` (P2, downgraded to P3 — 0 live callers).
- **Exact Location**: `v2/apps/web/src/ui/windows/fight/fight_playback_helpers.ts:29-51` vs canonical `v2/apps/web/src/render/fight/vfx_timeline.ts:217-227`.
- **True Root Cause**: Both `fight_scene.ts:315` and `FightScreen.tsx:120` import `isTribulationPlayback` from `vfx_timeline.ts`; the unreferenced duplicate in `fight_playback_helpers.ts` diverges (inspects `row.kind` instead of `row.name`, omits `tk_` portrait regex) and risks future split-brain imports.
- **Concrete Fix Spec**: Routed to UI lane under `## Cross-Crate Handoffs` (delete duplicate or re-export from `vfx_timeline.ts`).

### `RC507-P3-18` [Cross-Crate Handoff (UI): `FightScreen.tsx`, `DaoDoScreen.tsx`] — `FightScreen` spins 60 FPS `WebGLHost` behind Formation tab & direct Fight↔Dao Do swap remounts Map unnecessarily
- **Merged Raw Inputs**: `R5_X01 X01-19` (P3).
- **Exact Locations**: `v2/apps/web/src/ui/windows/fight/FightScreen.tsx:183,190,194-196`, `v2/apps/web/src/ui/windows/dao_do/DaoDoScreen.tsx:286`.
- **True Root Cause**: `webglHost.startLoop()` keeps ticking behind the opaque Formation Board tab, and unmount cleanup on both screens synchronously calls `__ttdMapControls.mountMap()`, causing a redundant Map mount+unmount on direct Fight↔Dao Do switches.
- **Concrete Fix Spec**: Routed to UI lane under `## Cross-Crate Handoffs`.

### `RC507-P3-19` [Lane 7B] — `NonCombatFxController` persistent backdrops render static CSS gradients instead of animated storm sky / rotating spirit array & motes
- **Merged Raw Inputs**: `R5_X01 X01-20` (P3).
- **Exact Location**: `v2/apps/web/src/render/fx/non_combat_fx_dom.ts:46-67` (v1 oracle: `C:/Users/xphuo/IdeaProjects/my-game-oracle/src/ui/windows/non_combat_vfx_fx.gd`).
- **True Root Cause**: `mountFxBackdrop` creates a single static `radial-gradient` `div`, omitting v1's slow-rotating Dao Array ring (`spirit_array`), pulsing storm sky (`storm_sky`), and drifting spirit motes (`samsara`/`spirit_array`) when `!reducedMotion`.
- **Concrete Fix Spec (7B)**: Add lightweight GPU-composited CSS keyframe / transform layers (rotating concentric brass/jade SVG/CSS ring for `spirit_array`, slow pulsing lightning-cloud gradient layer for `storm_sky`, and slow drifting mote dots for `samsara`) inside `mountFxBackdrop`, frozen cleanly when `reducedMotion === true` (zero raw `#hex`).

### `RC507-P3-20` [Lane 7B] — `AudioBusEngine.onVisibilityChange` suspends `AudioContext` without pausing `<audio>` decks or `MusicDirector` timers; `AsyncSfxLoader` eagerly calls `ensureContext()`
- **Merged Raw Inputs**: `R5_X01 X01-21` (P3).
- **Exact Locations**: `v2/apps/web/src/audio/audio_engine.ts:132-145`, `v2/apps/web/src/audio/audio_runtime.ts:502-520`, `v2/apps/web/src/audio/sfx_loader.ts:191,216`.
- **True Root Cause**: Backgrounding the tab suspends `AudioContext` without notifying `MusicDirector`/`AmbienceDirector` to pause `<audio>` playback or freeze `PauseableTimeout` gap/stinger timers, letting tracks and stingers advance silently while hidden. Meanwhile, `AsyncSfxLoader.getSync`/`loadAsync` call `this.engine.ensureContext()` before any user gesture (triggering autoplay console warnings on boot).
- **Concrete Fix Spec (7B)**:
  1. Add a visibility callback hook (e.g. `onVisibilitySuspendChange`) or handle `visibilitychange` inside `AudioRuntime` to temporarily pause/resume `MusicDirector` & `AmbienceDirector` (respecting explicit `this.userPaused`) without altering user pause state.
  2. In `sfx_loader.ts:191,216`, read `this.engine.context()` instead of calling `ensureContext()` before first gesture unlock (so `preloadMany` prior to unlock either waits for `unlockFromGesture()` — which already calls `preloadMany` — or decodes only once `ctx !== null`).

---

## Rejected False Positives (4)

| # | Raw Input | Claim | Rejection Proof |
|---|---|---|---|
| **FP-1** | `R5_H15 P3-3` | `ESSENCE_WEAVE_FRAG` `ink_preserve` samples 7.6 px/tile overview (`uFarTex`) instead of rendered `paper_hi` chunks. | **Intentional zero-VRAM architectural trade-off** (acknowledged by `R5_H15` itself). Sampling a live `paper_hi` backbuffer requires an extra full-screen WebGL render target (+32 MiB VRAM + double fill-rate) to preserve the same coastline/mountain ridges already represented in `uFarTex`. |
| **FP-2** | `R5_H15 P3-6` | `en.po` has 4 Vietnamese strings (`HT · Hóa Thần`, `NA · Nguyên Anh`, `KD · Kết Đan`, `HT: {ht} · NA: {na} · KD: {kd}`) and `zh_CN.po` lacks 26 new keys. | **Standing convention + pipeline boundary**: Per `han-viet-terminology.md`, Hán-Việt cultivation realm names in `en.po` are intentional v1 terminology, not untranslated leakage. `assets/l10n/ui/{en,vi}.po` have 114/114 exact `ui.map.lens.*` parity (`407/407` across `ui.map.*`). `zh_CN.po` is owned solely by the Batch API pipeline (`l10n-zh-sync.md`) and must never be hand-edited; the actual `zh_CN` English display bug is `RC507-P1-15` in `MapBottomBar`/`MapLensPopover`. |
| **FP-3** | `R5_H15 P3-8` | 14 `#hex` mentions in `//` comments of `map_palettes.ts:207-226` & `map_scene.ts` 591 LOC headroom. | **Not a defect**: Zero `#hex` literals exist in executable code across all scoped files, and `map_scene.ts` (591 LOC) passes the `<= 600` LOC ceiling. Tracked purely as a Wave 12 maintenance guardrail. |
| **FP-4** | `R5_H16 P3-12` | `FIGHT_INSTANCED_PARTICLE_FRAG` lacks `uBlackKey` support. | **Zero triggerable assets**: Verified on disk — 26/27 props in `assets/vfx/props/` have native RGBA alpha, and the sole RGB prop (`prop_phubao_channel_seal.webp`) is a single-sprite `propBurn` overlay (never an instanced particle). Adding `uBlackKey` to the hot 64-instance particle shader adds dead branch cost for zero assets. |

---

## Cross-Crate Handoffs

All UI-caller files below sit **outside** Wave 12 Lanes `7A` and `7B` writable paths and must be executed by the corresponding Shell/UI Wave 12 lanes:

| Target File(s) | Related RC ID | Severity | Required UI-Caller Change |
|---|---|---|---|
| `v2/apps/web/src/ui/hud/TopHudBar.tsx:166-170`, `v2/apps/web/src/ui/hud/use_shell_media.ts:186-189` | `RC507-P0-01` (hybrid), `RC507-P2-17` (pure) | **P0 / P2** | Pass `onTitleScreen: !worldLoaded` in `TopHudBar.tsx:166-170` `updateAudioWorldContext(...)` so world-load state stays authoritative before the first shell nav tick; also pass `biome`, `regionName`, `climateBand`, and `tempC` once exposed on summary DTO so `winter_peaks` ambience triggers on cold regions. |
| `v2/apps/web/src/ui/windows/tribulation/route.tsx:153-154` | `RC507-P1-03` (hybrid) | **P1** | Remove the duplicate `if (isMajorTribulation) playGameSfx("breakthrough_success");` call at line `154` so `tribulation_pass`'s `dawn_of_a_new_realm` -> `after_the_tribulation_rain` stinger chain is not clobbered. |
| `v2/apps/web/src/App.tsx:311,367,437` | `RC507-P1-04` (hybrid), `RC507-P1-11` (hybrid), `RC507-P3-08` (hybrid) | **P1 / P3** | (1) At `App.tsx:367`, pass `onPersistSettings={(p) => void session.patchSettings(p)}` to `<MusicPlayerWidget>`. (2) At `App.tsx:437`, pass `hasBlockingOverlay` excluding sole `map_context` (or `activeOverlayIds`) to `HudOverlaysMount` so outside right-click can re-pick and replace an open `MapContextMenu`. (3) At `App.tsx:311`, wrap `activeLens` in `normalizeLensId(activeLens)` inside `handleCycleLens`. |
| `v2/apps/web/src/ui/overlays/HudOverlaysMount.tsx:194` | `RC507-P1-11` (hybrid) | **P1** | Permit `onMapCtx` (`ttd:map-context-menu`) to open/replace `map_context` when no modal/settings/fullscreen blocks it (i.e., when `map_context` is the only active overlay). |
| `v2/apps/web/src/ui/windows/fight/FightScreen.tsx:183-196,213-220,305-318,344-346,390-397` | `RC507-P1-16` (hybrid), `RC507-P1-17` (pure), `RC507-P2-07` (hybrid), `RC507-P3-18` (pure) | **P1 / P2 / P3** | (1) **P1 (`RC507-P1-17`)**: Read `settingsReply.colorblind` (and observe live `document.documentElement.dataset.colorblind` / `reducedMotion` mutations) and call `fightSceneRef.current?.setColorblind(...)` + `setReducedMotion(...)`. (2) **P1 (`RC507-P1-16`)**: In `handleScrub`, replace `resetCombatAudioState` with `lastAudioRowRef.current = syncCombatAudioStateToTime(sfxRef.current, playbackRef.current, clamped)`. (3) **P2 (`RC507-P2-07`)**: Replace unconditional `combat_win`/`combat_loss` preloads with `collectFightPreloadStems(liveFight, h.sfxRecipes, { isTribulation: isTrib })`. (4) **P3 (`RC507-P3-18`)**: Pause `webglHost.stopLoop()` when `tab !== "fight"` (resuming on `"fight"`), and defer `mountMap()` via microtask checking active full-screen route to avoid redundant Map remount on direct Fight↔Dao Do switches. |
| `v2/apps/web/src/ui/windows/fight/fight_playback_helpers.ts:29-51` | `RC507-P3-17` (pure) | **P3** | Delete the unused divergent `isTribulationPlayback` duplicate or re-export canonical `isTribulationPlayback` from `../../../render/fight/vfx_timeline.js`. |
| `v2/apps/web/src/ui/windows/dao_do/DaoDoScreen.tsx:279-286` | `RC507-P1-09` (hybrid), `RC507-P3-18` (pure) | **P1 / P3** | Pass `isInteractive: () => activeTabRef.current !== "side_trees" && !hasOpenOverlayRef.current` into `scene.bindCanvasEvents(...)` at `:279` so Dao Do hotkeys never fire over `side_trees`, `MasteryPopover`, `WayGlimpseModal`, or `SettingsModal`; defer `mountMap()` on unmount when switching directly to Fight. |
| 6 Non-Combat FX Routes: `abode/route.tsx` (`abode_helpers.ts`), `auction/route.tsx` (`auction_helpers.ts`), `refining/route.tsx` (`refining_helpers.ts`), `succession/route.tsx`, `talismans/route.tsx` (`talisman_helpers.ts`), `tribulation/route.tsx` | `RC507-P1-10` (hybrid) | **P1** | Split the outer non-scrolling FX host (`ref={fxStageRef}`, `position: "relative"; height: "100%"; overflow: "hidden"`) from an inner scrollable content wrapper (`position: "relative"; zIndex: 10; height: "100%"; overflowY: "auto"`) so backdrops and FX bursts stay viewport-anchored while scrolling. |
| `v2/apps/web/src/ui/settings/SettingsModal.tsx`, `v2/apps/web/src/ui/overlays/GameMenuAudioStrip.tsx`, gameplay windows (`market`, `barter`, `sect`, `relationships`, `beasts`, `world_legends`, `provinces`/Great Projects) | `RC507-P2-17` (pure) | **P2** | Wire `playUiCue("slider_tick")` onto range sliders in `SettingsModal` and `GameMenuAudioStrip`; wire the 8 shipped gameplay SFX cues (`sfx_trade_spirit_stones`, `sfx_sect_rank_bell`, `sfx_dao_companion_guzheng`, `beast_tame`, `achievement_unlock`, `sfx_gp_pledge`, `sfx_gp_setback`, `sfx_gp_stage_complete`) at their respective command-success handlers. |

---

## Complete Raw-to-Root-Cause Traceability Table (88 / 88 Accounted)

| Source Report | Raw ID | Raw Sev | Disposition | Target ID / Reason | Lane |
|---|---|---|---|---|---|
| `R5_N15` | `P0-1` | P0 | Root Cause | `RC507-P0-02` | 7A |
| `R5_N15` | `P1-1` | P1 | Root Cause | `RC507-P1-11` | 7A + Handoff |
| `R5_N15` | `P1-2` | P1 | Root Cause | `RC507-P1-12` | 7A |
| `R5_N15` | `P1-3` | P1 | Root Cause | `RC507-P1-13` | 7A |
| `R5_N15` | `P1-4` | P1 | Root Cause | `RC507-P1-14` | 7A |
| `R5_N15` | `P2-1` | P2 | Dup Merged | `RC507-P1-15` | 7A |
| `R5_N15` | `P2-2` | P2 | Dup Merged | `RC507-P2-01` | 7A |
| `R5_N15` | `P2-3` | P2 | Root Cause | `RC507-P2-02` | 7A |
| `R5_N15` | `P2-4` | P2 | Root Cause | `RC507-P2-03` | 7A |
| `R5_N15` | `P2-5` | P2 | Root Cause | `RC507-P2-04` | 7A |
| `R5_N15` | `P3-1` | P3 | Root Cause | `RC507-P3-01` | 7A |
| `R5_N15` | `P3-2` | P3 | Root Cause | `RC507-P3-02` | 7A |
| `R5_N15` | `P3-3` | P3 | Root Cause | `RC507-P3-03` | 7A |
| `R5_N15` | `P3-4` | P3 | Root Cause | `RC507-P3-04` | 7A |
| `R5_N15` | `P3-5` | P3 | Root Cause | `RC507-P3-05` | 7A |
| `R5_H15` | `P1-1` | P1 | Dup Merged | `RC507-P0-02` | 7A |
| `R5_H15` | `P2-1` | P2 | Dup Merged | `RC507-P1-12` | 7A |
| `R5_H15` | `P2-2` | P2 | Dup Merged | `RC507-P2-01` | 7A |
| `R5_H15` | `P2-3` | P2 | Dup Merged | `RC507-P2-04` | 7A |
| `R5_H15` | `P2-4` | P2 | Root Cause | `RC507-P2-05` | 7A |
| `R5_H15` | `P3-1` | P3 | Root Cause | `RC507-P3-06` | 7A |
| `R5_H15` | `P3-2` | P3 | Dup Merged | `RC507-P3-05` | 7A |
| `R5_H15` | `P3-3` | P3 | False Positive | `FP-1` (zero-VRAM trade-off) | — |
| `R5_H15` | `P3-4` | P3 | Root Cause | `RC507-P3-07` | 7A |
| `R5_H15` | `P3-5` | P3 | Root Cause | `RC507-P3-08` | 7A + Handoff |
| `R5_H15` | `P3-6` | P3 | False Positive | `FP-2` (Hán-Việt + `zh_CN.po` policy) | — |
| `R5_H15` | `P3-7` | P3 | Root Cause | `RC507-P3-09` | 7A |
| `R5_H15` | `P3-8` | P3 | False Positive | `FP-3` (comment-only `#hex`, LOC pass) | — |
| `R5_N16` | `P1-1` | P1 | Root Cause | `RC507-P1-01` | 7B |
| `R5_N16` | `P1-2` | P1 | Root Cause | `RC507-P1-02` | 7B |
| `R5_N16` | `P1-3` | P1 | Root Cause | `RC507-P1-05` | 7B |
| `R5_N16` | `P1-4` | P1 | Root Cause | `RC507-P1-07` | 7B |
| `R5_N16` | `P1-5` | P1 | Root Cause | `RC507-P1-08` | 7B |
| `R5_N16` | `P2-1` | P2 | Root Cause | `RC507-P2-07` | 7B + Handoff |
| `R5_N16` | `P2-2` | P2 | Root Cause | `RC507-P2-08` | 7B |
| `R5_N16` | `P2-3` | P2 | Root Cause | `RC507-P2-09` | 7B |
| `R5_N16` | `P2-4` | P2 | Root Cause | `RC507-P2-10` | 7B |
| `R5_N16` | `P2-5` | P2 | Root Cause | `RC507-P2-11` | 7B |
| `R5_N16` | `P2-6` | P2 | Dup Merged | `RC507-P1-10` | 7B |
| `R5_N16` | `P2-7` | P2 | Root Cause | `RC507-P2-12` | 7B |
| `R5_N16` | `P2-8` | P2 | Root Cause | `RC507-P2-16` | 7B |
| `R5_N16` | `P3-1` | P3 | Root Cause | `RC507-P3-10` | 7B |
| `R5_N16` | `P3-2` | P3 | Root Cause | `RC507-P3-11` | 7B |
| `R5_N16` | `P3-3` | P3 | Root Cause | `RC507-P3-12` | 7B |
| `R5_N16` | `P3-4` | P3 | Root Cause | `RC507-P3-13` | 7B |
| `R5_N16` | `P3-5` | P3 | Root Cause | `RC507-P3-14` | 7B |
| `R5_H16` | `P2-01` | P2 | Dup Merged | `RC507-P1-05` | 7B |
| `R5_H16` | `P2-02` | P2 | Dup Merged | `RC507-P2-14` | 7B |
| `R5_H16` | `P2-03` | P2 | Root Cause | `RC507-P2-13` | 7B |
| `R5_H16` | `P2-04` | P2 | Dup Merged | `RC507-P2-09` | 7B |
| `R5_H16` | `P2-05` | P2 | Root Cause (P3) | `RC507-P3-17` | Handoff (UI) |
| `R5_H16` | `P3-01` | P3 | Dup Merged | `RC507-P2-14` | 7B |
| `R5_H16` | `P3-02` | P3 | Dup Merged | `RC507-P2-07` | 7B + Handoff |
| `R5_H16` | `P3-03` | P3 | Dup Merged | `RC507-P2-08` | 7B |
| `R5_H16` | `P3-04` | P3 | Root Cause | `RC507-P3-15` | 7B |
| `R5_H16` | `P3-05` | P3 | Dup Merged | `RC507-P2-10` | 7B |
| `R5_H16` | `P3-06` | P3 | Dup Merged | `RC507-P1-10` | 7B |
| `R5_H16` | `P3-07` | P3 | Dup Merged | `RC507-P3-14` | 7B |
| `R5_H16` | `P3-08` | P3 | Dup Merged | `RC507-P2-12` | 7B |
| `R5_H16` | `P3-09` | P3 | Root Cause | `RC507-P3-16` | 7B |
| `R5_H16` | `P3-10` | P3 | Dup Merged | `RC507-P3-11` | 7B |
| `R5_H16` | `P3-11` | P3 | Dup Merged | `RC507-P1-09` | 7B |
| `R5_H16` | `P3-12` | P3 | False Positive | `FP-4` (0 RGB particle props) | — |
| `R5_X01` | `X01-01` | P0 | Root Cause | `RC507-P0-01` | 7B + Handoff |
| `R5_X01` | `X01-02` | P1 | Root Cause | `RC507-P1-03` | 7B + Handoff |
| `R5_X01` | `X01-03` | P1 | Root Cause | `RC507-P1-04` | 7B + Handoff |
| `R5_X01` | `X01-04` | P1 | Dup Merged | `RC507-P0-02` | 7A |
| `R5_X01` | `X01-05` | P1 | Dup Merged | `RC507-P1-11` | 7A + Handoff |
| `R5_X01` | `X01-06` | P1 | Dup Merged | `RC507-P1-12` | 7A |
| `R5_X01` | `X01-07` | P1 | Root Cause | `RC507-P1-06` | 7B |
| `R5_X01` | `X01-08` | P1 | Root Cause | `RC507-P1-17` | Handoff (UI) |
| `R5_X01` | `X01-09` | P1 | Root Cause | `RC507-P1-16` | 7B + Handoff |
| `R5_X01` | `X01-10` | P1 | Root Cause | `RC507-P1-09` | 7B + Handoff |
| `R5_X01` | `X01-11` | P1 | Root Cause | `RC507-P1-10` | 7B + Handoff |
| `R5_X01` | `X01-12` | P2 | Root Cause | `RC507-P2-01` | 7A |
| `R5_X01` | `X01-13` | P2 | Root Cause | `RC507-P2-14` | 7B |
| `R5_X01` | `X01-14` | P2 | Root Cause | `RC507-P2-15` | 7B |
| `R5_X01` | `X01-15` | P2 | Root Cause | `RC507-P2-06` | 7A |
| `R5_X01` | `X01-16` | P2 | Root Cause | `RC507-P2-17` | Handoff (UI) |
| `R5_X01` | `X01-17` | P3 | Dup Merged | `RC507-P3-07` | 7A |
| `R5_X01` | `X01-18` | P3 | Dup Merged | `RC507-P3-01` | 7A |
| `R5_X01` | `X01-19` | P3 | Root Cause | `RC507-P3-18` | Handoff (UI) |
| `R5_X01` | `X01-20` | P3 | Root Cause | `RC507-P3-19` | 7B |
| `R5_X01` | `X01-21` | P3 | Root Cause | `RC507-P3-20` | 7B |
| `R5_N18` | `P1-8` | P1 | Dup Merged | `RC507-P1-11` | 7A + Handoff |
| `R5_N18` | `P3-6 (map)` | P3 | Dup Merged | `RC507-P3-04` | 7A |
| `R5_N17` | `P1-07` | P1 | Root Cause | `RC507-P1-15` | 7A |
| `R5_N17` | `P3-02 (map)` | P3 | Dup Merged | `RC507-P1-15` | 7A |
