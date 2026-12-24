# H08 Regression Audit — Fight VFX, 17 Shaders, Dao Do Atlases/Halos, Non-Combat 7-Flipbook FX & Audio

- **Date:** 2026-12-24
- **Scope:** `v2/apps/web/src/render/{fight,dao_do,fx}/**`, `v2/apps/web/src/audio/**`, `v2/apps/web/src/ui/hud/use_shell_media.ts`, `v2/apps/web/src/ui/windows/fight/**`, plus related `DaoDoScreen`/`DaoDoToolbar`/`WayPanel`/`compare_v1_v2.py` checks against read-only v1 (`C:/Users/xphuo/IdeaProjects/my-game-oracle/src/`).
- **Evidence Inspected:**
  - `production/qa/evidence/v1-vs-v2/combat_v1_vs_v2.png` + full-res `v2/combat.png`
  - `production/qa/evidence/v1-vs-v2/dao_do_v1_vs_v2.png` + full-res `v2/dao_do.png`
  - `production/qa/evidence/v1-vs-v2/v2/capture_v2.json` & `visuals_results.json`
  - Disk verification of all referenced `.ogg`, `.webp`, `.png`, `.json` assets against `assets/`
- **Mode:** Strictly read-only on codebase & v1 oracle; zero commits.

---

## Executive Summary

| Severity | Count | Key Themes |
| --- | :---: | --- |
| **P0** | 3 | `AudioCueRouter.step()` never called (every UI/SFX cue permanently locks out after 1st play); `NonCombatFxController.advance()` has no animation loop (all 7 flipbooks freeze on ~frame 2); UV Y-flip bug renders 6 Fight GLSL shaders + textured particles upside-down (and flipbook rows bottom-to-top). |
| **P1** | 7 | `MAX_CACHED_HALOS = 8` silently drops halos with no LRU; Dao Do screenshot captured before sheets 1–3 load + dimming overlay covers canvas; hardcoded `±3.55` & `21%/79%` fight VFX/damage anchors detach from portraits (`-344` collides with left frame); GPU leak in `FightScene.loadFighters()`; fabricated fight HP/Qi/stat-strip/verdict values; `AmbienceDirector.stepRotation()` never called (120s rotation dead); `vfx_ward_mandala` hit-ripple uniforms dead. |
| **P2** | 10 | Dead `Auto-Pace` button; `alert_warn` & `triggerSpecialStinger()` unwired; fight Mute ignores `playGameSfx`/`playUiCue`; 301-Way `element: null`; raw `tay_mach_dan` label; per-frame `mat.needsUpdate = true`; permanent image/SFX failure caching; `stream_deck.ts` pre-gesture `ensureContext()` / `stop()` / gain clamp; bolt cap 4 / early flipbook / typo; `tex.image = null` context-loss risk + missing Dao Do `Build Seeds`/`Benchmark` buttons. |

**Asset count correction:** `assets/audio/` and `my-game-oracle/assets/audio/` both contain **583 `.ogg` files** (not 596). Every single referenced audio, halo, VFX, flipbook, and portrait URL checked out with **0 HTTP 404 candidates**.

---

## P0 Findings (Critical)

### H08-P0-01 — `AudioCueRouter.step()` is never called -> UI cues & non-combat SFX lock out after first play
- **Where:**
  - [cue_router.ts:99-112](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/audio/cue_router.ts#L99-L112)
  - [cue_router.ts:134-149](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/audio/cue_router.ts#L134-L149)
  - [audio_runtime.ts:292-304](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/audio/audio_runtime.ts#L292-L304)
  - [audio_runtime.ts:340-369](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/audio/audio_runtime.ts#L340-L369)
- **Evidence:** `AudioCueRouter.clockSec` starts at `0` and only increments inside `step(deltaSec)`. `cooldownUntilSec.set(cdKey, this.clockSec + cooldownMs / 1000.0)` sets `until = 0.035..0.060`. Codebase-wide search confirmed **0 callers** of `cueRouter.step()` inside or outside `src/audio/`.
- **Impact:** After the very first play of each cue ID (`button_click`, `tab_switch`, `refusal`, `save_ok`, `slider_tick`, `window_open`, `window_close`, `toast_notify`, `turn_settle`, `combat_start`, `combat_hit`, `combat_crit`, `combat_win`, `combat_loss`, `event_open`, `tribulation_*`, `breakthrough_success`, etc.), every subsequent call returns `{ played: false, reason: "cooldown" }` for the entire session. In addition, `sfxVoices` / `uiVoices` never decrement `remainingSec`, forcing voice-stealing after 4 distinct UI / 8 distinct SFX cues. (`engine.stepDuck()` is also only stepped inside `CombatSfxMixer.step()` at [sfx_mixer.ts:385](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/audio/sfx_mixer.ts#L385), never in `AudioRuntime`.)
- **Fix:** Add a lightweight monotonic timer inside `AudioRuntime` (gated by `this.useTimers`, cleared cleanly in `dispose()`) ticking `cueRouter.step(dt)`, `ambienceDirector.stepRotation(dt)`, and `engine.stepDuck(dt)` (or switch `AudioCueRouter` cooldowns/voice decay to an optional injected `nowSec` clock defaulting to `performance.now() / 1000` when `step()` isn't driven manually by unit tests).

### H08-P0-02 — `NonCombatFxController.advance()` has no animation loop across all 6 routes -> all 7 flipbooks freeze on ~frame 2
- **Where:**
  - [abode/route.tsx:105-106](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/abode/route.tsx#L105-L106)
  - [auction/route.tsx:101-102](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/auction/route.tsx#L101-L102)
  - [refining/route.tsx:95-96](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/refining/route.tsx#L95-L96)
  - [succession/route.tsx:115-116](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/succession/route.tsx#L115-L116)
  - [talismans/route.tsx:86-87](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/talismans/route.tsx#L86-L87)
  - [tribulation/route.tsx:74-75](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/tribulation/route.tsx#L74-L75), [tribulation/route.tsx:92](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/tribulation/route.tsx#L92), [tribulation/route.tsx:110-111](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/tribulation/route.tsx#L110-L111)
  - [non_combat_fx.ts:310-335](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fx/non_combat_fx.ts#L310-L335)
- **Evidence:** Every single screen calls `trigger(...)` followed immediately by one hardcoded `advance(0.18)` (or `advance(0.14)`). Codebase-wide search confirmed zero `requestAnimationFrame` or interval loops calling `NonCombatFxController.advance()`.
- **Impact:** All 7 non-combat 4×4 flipbooks (`heal_lotus_bloom`, `heal_jade_rain`, `heal_golden_furnace`, `imp_talisman_detonate`, `imp_cinnabar_seal`, `imp_ko_heaven_shatter`, `imp_thunder_cloud`) remain frozen at `t = 0.14..0.18s` (frame ~2 of 16), never animate, never fade out, and never remove their DOM overlay until route unmount. Repeated triggers stack frozen overlays.
- **v1 Parity Gap:** v1 `NonCombatVfxFx` also triggers on `dao_do_screen.gd:3301` (`play_dao_do_allocate_vfx`), `way_glimpse_modal.gd:207` (`play_way_unlock_burst`), `beasts_window.gd:370` (`play_beast_hatch_vfx`), and `map_screen.gd` (`play_minor_stage_up_burst`, `play_sect_head_accession_burst`, `play_formal_adoption_burst`, `play_subtree_respec_burst`, `play_destiny_perk_burst`, `play_divine_ripple`). None of those screens import `NonCombatFxController` in v2.
- **Fix:** Add a shared `useNonCombatFx` hook (or managed opt-in rAF pump inside `NonCombatFxController` when `autoAdvance` is true, kept off in deterministic unit tests) that steps `advance(dt)` while `getActive().length > 0` and cancels cleanly on `dispose()`. Wire the remaining milestone cues listed above.

### H08-P0-03 — Vertical UV Y-flip bug renders 6 Fight GLSL shaders + textured particles upside-down (and plays 4×4 flipbooks row-reversed)
- **Where:**
  - Root cause: [fight_scene_layers.ts:39-44](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/fight_scene_layers.ts#L39-L44) (`createImageBitmap(img, { imageOrientation: "flipY" })` + `tex.flipY = false`, so texture `v = 0` is image **bottom** and `v = 1` is image **top**; fallback path at lines `:56-60` with `tex.flipY = true` yields the exact same layout) paired with [common.ts:21](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/shaders/common.ts#L21) & [common.ts:35](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/shaders/common.ts#L35) (`vUv = vec2(uv.x, 1.0 - uv.y)`, so `vUv.y = 0` is quad **top**).
  - Reference shader that **already handles this correctly**: `duel_scroll_backdrop` at [backdrop_and_ui.ts:76-78](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/shaders/backdrop_and_ui.ts#L76-L78) (`vec2 imgUv = vec2(uv.x, 1.0 - uv.y);`).
  - **6 Shaders + instanced particles missing the flip-back:**
    1. `vfx_domain_wash`: [backdrop_and_ui.ts:219](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/shaders/backdrop_and_ui.ts#L219)
    2. `vfx_ward_mandala`: [backdrop_and_ui.ts:340](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/shaders/backdrop_and_ui.ts#L340)
    3. `vfx_projectile_sprite`: [strokes_and_proj.ts:340](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/shaders/strokes_and_proj.ts#L340)
    4. `vfx_prop_burn`: [strokes_and_proj.ts:386](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/shaders/strokes_and_proj.ts#L386), [:389-390](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/shaders/strokes_and_proj.ts#L389-L390), [:396](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/shaders/strokes_and_proj.ts#L396) (also runs dissolve top-to-bottom instead of bottom-to-top)
    5. `vfx_flipbook`: [fields.ts:242](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/shaders/fields.ts#L242) (each frame upside-down AND sheet rows sample bottom-to-top, playing frames `12..15` first!)
    6. `vfx_flipbook_add`: [fields.ts:276](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/shaders/fields.ts#L276) (same upside-down + reversed row order)
    7. `FIGHT_INSTANCED_PARTICLE_FRAG`: [common.ts:56](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/shaders/common.ts#L56) (textured prop particles upside-down)
- **Visual note:** Confirmed in `v2/combat.png` where the floating `propBurn` tablet and dart show inverted shading/orientation. (`MeshBasicMaterial` layers — companion, xianxia rig, tribulation vortex/pillar/seal, status auras — use standard Three.js bottom-up `uv` and are right-side-up.)
- **Fix:** Flip `v` (`1.0 - uv.y`) wherever those 7 shaders sample `uTexture`. For `vfx_flipbook` and `vfx_flipbook_add`, convert `frameUv()` return value via `vec2(res.x, 1.0 - res.y)` so row `0` maps to the top row of the WebP sheet and each cell is right-side-up.

---

## P1 Findings (High)

### H08-P1-01 — `MAX_CACHED_HALOS = 8` permanently drops halos with no LRU eviction + stale doc comment
- **Where:**
  - [medallion_tables.ts:10-12](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/dao_do/medallion_tables.ts#L10-L12) (`SHEET_SCALE_FACTOR = 0.28`, `HALO_TARGET_SIZE = 128`, `MAX_CACHED_HALOS = 8`)
  - [medallion_atlas.ts:7-8](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/dao_do/medallion_atlas.ts#L7-L8) (claims `0.5x` and `256x256`)
  - [medallion_atlas.ts:453](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/dao_do/medallion_atlas.ts#L453) (`if (this.loaded.size + this.inFlight.size >= MAX_CACHED_HALOS) return;`)
  - [halo_mesh.ts:34](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/dao_do/halo_mesh.ts#L34) (`MAX_PAINTED_HALOS = 24`)
- **Impact:** Once 8 distinct halo URLs load (e.g., 1 Start vortex + 7 notables/keystones/clusters), ALL remaining 52 halos in `dao_do_halos.json` are silently dropped forever when panning across the 8,066-node constellation or switching to any of the 301 Ways.
- **Fix:** Raise `MAX_CACHED_HALOS` to `>= 32` (`128×128` RGBA without mipmaps = only `~2 MiB` GPU total; `256×256` = `~8 MiB`) and add true LRU eviction (calling `dispose()` on evicted textures). Align the header comment in `medallion_atlas.ts:7-8` with `medallion_tables.ts`.

### H08-P1-02 — Dao Do screenshot & UX blocked by dimming loading overlay while sheets 1–3 (94.9% of nodes) are still unloaded
- **Where:**
  - Screenshot: `production/qa/evidence/v1-vs-v2/v2/dao_do.png` (`meanLum = 17.23`, `"Loading painted Dao Do medallions..."` centered across canvas; only `di-sheet-0` painted notables visible while most nodes render brown/maroon `ready < 0.5` fallbacks).
  - [DaoDoScreen.tsx:123](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/dao_do/DaoDoScreen.tsx#L123), [:253](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/dao_do/DaoDoScreen.tsx#L253), [:461](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/dao_do/DaoDoScreen.tsx#L461) & [dao_do.css:445-457](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/dao_do/dao_do.css#L445-L457)
  - [medallion_atlas.ts:352-375](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/dao_do/medallion_atlas.ts#L352-L375) (sequential fetch + decode + upload for 8.77 MiB across sheets 0..3)
  - [compare_v1_v2.py:1106-1114](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/tools/compare_v1_v2.py#L1106-L1114) (only waits `nodeCount === 8066 && s.render.mounted` + `450ms`; never waits for `s.atlasReady === true` or `dao-loading` detached!)
- **Data distribution (`icons.json`):** `sheet 0: 411`, `sheet 1: 635`, `sheet 2: 639`, `sheet 3: 6381` (**79.1%** of all nodes sit on `di-sheet-3.webp`, loaded dead last!).
- **Fix:** (1) Wait for `s.atlasReady === true` (and `dao-loading` detached) in `compare_v1_v2.py:1106-1114` before capturing `dao_do.png`. (2) Fetch sheets concurrently (keep sequential `createImageBitmap` + `initTexture` + `bitmap.close()` to bound RSS) and prioritize sheet 3 (or 0 + 3 first). (3) Replace full-canvas dimming `dao-loading-overlay` during atlas streaming with a small non-blocking corner pill so sky, halos, zoom controls, and minimap stay crisp.

### H08-P1-03 — Fight VFX & floating damage numbers detached from actual portrait positions (`-344` collides with left frame)
- **Where:**
  - [fight_scene.ts:173](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/fight_scene.ts#L173) (dynamically computes `this.flankOffsetX` outward from center)
  - [vfx_timeline.ts:52-53](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/vfx_timeline.ts#L52-L53) (hardcodes `SIDE_A_BASE.x = -3.55`, `SIDE_B_BASE.x = 3.55`)
  - [fight_scene.ts:313-379](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/fight_scene.ts#L313-L379) (only remaps `daoArray`, `auraA/B`, `wardA/B`, `statusAura` to `flankOffsetX`; leaves `qiBeam`, `bolts`, `bladeArc`, `inkRing`, `inkRibbon`, `fissure`, `bloom`, `flipbook`, `propBurn`, `xianxiaRig`, `companion`, `tribulation` at `±3.55`)
  - [FightScreen.tsx:456-457](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/fight/FightScreen.tsx#L456-L457) (`DEFEATED` stamp hardcoded `left: "14%" / "86%"`)
  - [FightScreen.tsx:464](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/fight/FightScreen.tsx#L464) (floating damage numbers hardcoded `left: fn.side === "A" ? "21%" : "79%"`, ignoring `fn.screenX01`)
- **Visual evidence (`v2/combat.png`):** `-344` directly touches/clips the right edge of `CensusMortal_11`'s portrait frame; the beam impact ring & earth fissure float well left of `Doãn Ngọc Hành`'s portrait; `propBurn` tablet floats mid-air inside the arena.
- **Fix:** Pass `{ sideAX: -this.flankOffsetX, sideBX: this.flankOffsetX }` into `evalFightFrame` (and use `sideA.anchor(...)` / `sideB.anchor(...)` hand/chest positions for beam/bolt origins/targets). Bind floating number `left` to projected `fn.screenX01` (clamped clear of portrait borders) and derive `DEFEATED` stamp X from projected portrait centers.

### H08-P1-04 — GPU memory leak in `FightScene.loadFighters()` across repeated `setPlayback()` calls
- **Where:**
  - [fight_scene.ts:207-237](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/fight_scene.ts#L207-L237) (`this.sideA.group.clear(); this.sideB.group.clear();` followed by `load(look, this.scope)`)
  - [fighter_visual.ts:238-323](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/fighter_visual.ts#L238-L323) (allocates 3 geometries + 3 shader materials + `backingTex` + `frameTex` + `portraitTex` per fighter directly in scene-lifetime `this.scope`, without releasing prior ones or closing decoded `ImageBitmap`s)
- **Impact:** Every `New Practice Duel` click ([FightScreen.tsx:314](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/fight/FightScreen.tsx#L314)) leaks up to **6 geometries, 6 shader materials, and 6 textures** until `FightScene` unmounts.
- **Fix:** Maintain a dedicated child `fighterScope: ResourceScope` in `FightScene` that is disposed and recreated on every `loadFighters()` call (and disposed in `FightScene.dispose()`). Upload portrait/frame images via `uploadOwnedImageTexture` so CPU bitmaps are closed immediately.

### H08-P1-05 — Fight HP/Qi interpolation, stat strips, and Autopsy verdict bullets use fabricated heuristics
- **Where:**
  - [vfx_timeline.ts:323-327](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/vfx_timeline.ts#L323-L327): `sideAHp = 1 - dmgToA / hpMaxA` sums raw `row.values[0]` for `hit`/`soul`/`tick` without subtracting heals or ward absorption; `sideAQi`/`sideBQi` linearly lerp to `qi_end`.
  - [fight_dashboard_data.ts:328-333](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/fight/fight_dashboard_data.ts#L328-L333): `wardStat` falls back to `qiMax * 0.48`; `blockStat = blocks * 2.4 + (realm + 1) * 1.85`; `evadePct = evades * 8`; `critPct` enforces a hardcoded `15%` floor even with 0 crits; `atkScore`/`defScore` are synthetic formulas.
  - [fight_dashboard_data.ts:413-453](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/fight/fight_dashboard_data.ts#L413-L453): `buildVerdictSummary` sets `topKind` from `row.hit_kind` (`"normal"`/`"crit"`) instead of element (unlike v1 `"87% ... was Wood"`), falls back `artShare` to literal `46`, and fabricates `qiExhaustLabel` as `durSec * 0.45`.
  - [fight_dashboard_data.ts:482-498](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/fight/fight_dashboard_data.ts#L482-L498): Side B mini formation hardcodes `"Three Flowers Crown"`, `fillPct: 100`, and `powerBonus: realm_index * 3`.
- **Visual evidence (`v2/combat.png`):** `CensusMortal_11 (You)` displays **`Health 0 / 601`** at `2.8 / 5.0 s` (`Paused`) with **no `DEFEATED` stamp**; bottom strips show `Block 1.85` / `Crit 15%` (left, realm 0) and `Block 7.40` / `Crit 15%` (right, realm 3).
- **Fix:** Expose exact per-row HP/Qi snapshots (or account for `heal`/ward rows and clamp pre-KO HP `>= 1` until `down`/`cull`). Pull real `ward`/`block`/`evade`/`crit`, elemental damage share, exact Qi-dry timestamp, and Side B formation metadata from `SimHost` (`FightPlaybackView`) instead of synthetic fallbacks.

### H08-P1-06 — `AmbienceDirector.stepRotation()` is never called -> 120s rotation is dead
- **Where:** [ambience_director.ts:199-208](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/audio/ambience_director.ts#L199-L208). Codebase-wide search found **0 callers**.
- **Impact:** The 4 multi-track ambience pools (`map_default`: 5, `abode_sanctum`: 2, `market_auction`: 2, `winter_peaks`: 2) play only their initial random pick forever instead of rotating every 120 seconds.
- **Fix:** Step `this.ambienceDirector?.stepRotation(dt)` from the same `AudioRuntime` timer introduced for `H08-P0-01`.

### H08-P1-07 — `vfx_ward_mandala` hit-ripple uniforms are dead
- **Where:**
  - [fight_mesh_bank.ts:210-213](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/fight_mesh_bank.ts#L210-L213) (`uFrameSize: (240, 320)`, `uHitUv: (0.66, 0.5)`, `uRippleProgress: 1`, `uRippleStrength: 0`)
  - [fight_scene.ts:340-355](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/fight_scene.ts#L340-L355) (never updates any of those 4 uniforms)
  - [backdrop_and_ui.ts:363-373](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/shaders/backdrop_and_ui.ts#L363-L373) (ripple block never runs)
- **Fix:** Add `rippleProgress`, `rippleStrength`, and `hitUv` to `WardVisualState` driven by blocked/absorbed hits in `evalFightFrame`, and sync them + actual screen pixel `uFrameSize` in `fight_scene.ts`.

---

## P2 Findings (Moderate / Polish)

| ID | File:Line | Issue | Exact Fix |
| --- | --- | --- | --- |
| **H08-P2-01** | [FightScreen.tsx:148](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/fight/FightScreen.tsx#L148), [:355-379](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/fight/FightScreen.tsx#L355-L379) | `Auto-Pace` button toggles React state/styling only — never read in the playback interval. | Wire `autoPace` speed modulation (e.g., slow on T3/KO/big hits, faster during idle ticks) or hide the button until implemented. |
| **H08-P2-02** | [ui_cues.ts:39](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/audio/ui_cues.ts#L39), [music_director.ts:289](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/audio/music_director.ts#L289) | `alert_warn` (1 of 9 UI cues) has **0 callers**; `MusicDirector.triggerSpecialStinger()` has **0 callers** (`event_special` only plays when `inSuccession`). The other 8 UI cues are wired (`button_click` 49, `tab_switch` 48, `refusal` 34, `save_ok` 6, `window_open` 4, `window_close` 3, `slider_tick` 2, `toast_notify` 1). | Wire `alert_warn` on warning toasts/low-lifespan alerts and call `triggerSpecialStinger()` on major breakthroughs/events. |
| **H08-P2-03** | [FightScreen.tsx:349](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/fight/FightScreen.tsx#L349) | Fight `SFX On`/`Muted` toggle only mutes `CombatSfxMixer`, not `playGameSfx` (`combat_start`, `combat_hit`, `combat_crit`, `combat_win`, `combat_loss`) or `playUiCue`. | Gate `playGameSfx` calls inside `FightScreen.tsx` by `!muted` (or route fight mute through a fight-scoped gain/flag). |
| **H08-P2-04** | [way_graph.ts:302](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/dao_do/way_graph.ts#L302) | All 301 Dao Ways pass `element: null` (compare v1 `dao_way_icons.gd` elemental pool resolution). | Derive `element` from `way` metadata / `way_id` / category so non-element-named Ways resolve matching medallions and halos. |
| **H08-P2-05** | [WayPanel.tsx:218](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/dao_do/WayPanel.tsx#L218) | Checkbox renders raw snake_case `tay_mach_dan`. | Localize using the same label logic as [DaoDoToolbar.tsx:76](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/dao_do/DaoDoToolbar.tsx#L76) (`locale === "zh_CN" ? "洗脉丹" : "Tẩy Mạch Đan"`). |
| **H08-P2-06** | [fight_scene_layers.ts:212-220](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/fight_scene_layers.ts#L212-L220), [:248-283](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/fight_scene_layers.ts#L248-L283) | Sets `mat.needsUpdate = true` **every frame** on status aura, companion, xianxia rig, and tribulation materials even when `map` didn't change. | Only set `mat.needsUpdate = true` when `mat.map !== tex` (changing `opacity` / `color` does not require material recompile/version bump). |
| **H08-P2-07** | [vfx_recipes_loader.ts:290-299](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/vfx_recipes_loader.ts#L290-L299), [sfx_loader.ts:207-208](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/audio/sfx_loader.ts#L207-L208) | Failed `loadImageCached()` URLs cache `null` forever; non-OK SFX responses enter `this.failed` permanently until `clearFailures()`. | Evict failed entries (or add a retry TTL) so transient network/dev-server glitches recover. |
| **H08-P2-08** | [stream_deck.ts:109](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/audio/stream_deck.ts#L109), [:171-185](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/audio/stream_deck.ts#L171-L185), [ambience_director.ts:20](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/audio/ambience_director.ts#L20) | `setGain()` calls `ensureGraph()` -> `ensureContext()` before user gesture; `stop()` omits `el.load()` (unlike `set src("")`); `setGain()` clamps gain to `[0, 1]`, clipping `MAX_AMBIENCE_VOLUME_DB = 6.0`. | Defer `ensureContext()` until `play()`/`unlock()`, call `el.load()` in `stop()`, and raise `gainNode` clamp upper bound (keeping `<audio>` fallback clamped to `1`). |
| **H08-P2-09** | [vfx_timeline.ts:161](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/vfx_timeline.ts#L161), [:399-400](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/vfx_timeline.ts#L399-L400), [:449](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/vfx_timeline.ts#L449) | `BOLT_POOL_SIZE = 4` truncates `sword_rain_barrage` (`defaultCount: 6`) and `insect_swarm_cloud` (`defaultCount: 7`); `flipbook` activates early at `localT >= 0.15` even without an `impact` beat; `sideAPortrait` local var reads `side_b.portrait_path`. | Expand bolt pool to `7` (or document 4-bolt web budget), gate impact flipbook on `beatMix.hasImpact` / `hasAfterglow` when `recipe.beats` is non-empty, rename var to `sideBPortrait`. |
| **H08-P2-10** | [medallion_atlas.ts:334](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/dao_do/medallion_atlas.ts#L334), [fight_scene_layers.ts:52](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/render/fight/fight_scene_layers.ts#L52), [DaoDoToolbar.tsx](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/windows/dao_do/DaoDoToolbar.tsx) | Setting `tex.image = null` after `initTexture()` leaves no CPU backing if WebGL context is lost and restored (requires explicit reload). Also v1's Dao Do `Build Seeds (Đạo Chủng)` & `Benchmark (24 Fights)` buttons are absent from `DaoDoToolbar.tsx`, and the top global `TopHudBar` (`MusicPlayerWidget`) is hidden on full-screen `DaoDoScreen`/`FightScreen`. | Hook `webglcontextrestored` to reload cached sheets/halos/fight textures cleanly; port `Build Seeds` & `Benchmark` or record explicit parity deferral. |

---

## Verified Clean (No Regression Found)

- **Zero missing assets / 404 URLs** verified directly against `assets/`:
  - `audio_config.json`: 9 music pools (`menu:4`, `event_special:4`, `tribulation:4`, `calamity:3`, `war:8`, `map_peace:19`, `map_peace_solo:2`, `map_peace_medieval:2`, `sect_theme:22`), 67 tracks — **0 missing**.
  - `audio_config.json`: 5 ambience pools, 37 SFX cues, 9 UI cues — **0 missing**. All 37 SFX cues match `GAME_SFX_PATHS`.
  - `sfx_recipes.json`: 402 unique stems — **0 missing**, **0 nested-only `resolveSfxStemUrl` mismatches**.
  - `ui_cues.ts`: 58 `.ogg` refs — **0 missing**; `combat_cues.ts`: 31 stems — **0 missing**.
  - `dao_do_halos.json`: 60 unique WebP halos — **0 missing**.
  - `archetypes.ts`: 49 explicit WebP URLs + 27 props + 15 tribulation flipbooks — **0 missing**.
  - `vfx_recipes.json`: 889 `res://` URLs (28 archetypes, 668 arts, 57 wards, 4 special, 27 talismans, 23 tribulation bosses) — **0 missing**.
  - `portrait_resolver.ts`: 9 explicit URLs + 16 beasts + 8 insects + 30 tribulation bosses + 5 realm frames — **0 missing**.
  - `assets/vfx/flipbooks/`: **98 / 98** sheets are `1024×1024` (square 4×4); all 7 non-combat flipbooks exist.
- **Exact v1 shader blend-mode parity:** All 17 fight shaders match v1 `.gdshader` `render_mode` (`duel_scroll_backdrop` opaque; `vfx_aura_column`, `vfx_dao_array`, `vfx_flipbook_add`, `vfx_impact_bloom`, `vfx_projectile_sprite`, `vfx_qi_beam`, `vfx_ward_mandala` additive; remaining 9 normal mix). Double `final_a` multiplication in `vfx_qi_beam`/`vfx_dao_array`/`vfx_aura_column`/`vfx_impact_bloom` matches v1 verbatim (not a regression).
- **Audio streaming & bus graph:** `vite.config.ts` serves `/assets/*` with HTTP `Range`/`206` and `audio/ogg` MIME type (`dist/assets/` wins first in preview). `AudioBusEngine` faithfully constructs all 5 buses (`Master` limiter `-1 dB / 20:1`, `SFX` glue `-14 dB / 2.5:1`, separate `duckGain` nodes). `ShellWindowHosts.tsx:278-290` and `TopHudBar.tsx:139` wire live shell/world context updates.
- **Dao Do `Water start` & Fight shell checks:** Full-res `v2/dao_do.png` and `dist/assets/route-CSWrx1GS.js` confirm all 3 start buttons (`Earth start ✓`, `Metal start`, `Water start`) render. `v2/combat.png` + `capture_v2.json` confirm `shaderCount: 17`, `hasLegacyFightBackOverlap: false`, zero console/WebGL/page errors, and clean bottom-right `FORMATION · THREE FLOWERS CROWN` (fixing v1's 3 overlapping buttons reported in `visuals_results.json`).
