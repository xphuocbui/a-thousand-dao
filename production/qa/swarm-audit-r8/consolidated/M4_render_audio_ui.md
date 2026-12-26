# Round 8 Consolidated Audit & Wave 15 Execution Plan — Mega-Domain 4 (`M4_render_audio_ui.md`)

- **Owner:** `r8c-m4-render-ui` (Render, Audio, Web Shell, Overlays & All 24 Windows)
- **Interrogated Reports (14):** `R8_C01.md`, `R8_C04.md` (exact 1-owner split locked with M1/M3), `R8_N15.md`, `R8_H15.md`, `R8_N16.md`, `R8_H16.md`, `R8_N17.md`, `R8_H17.md`, `R8_N18.md`, `R8_H18.md`, `R8_N19.md`, `R8_H19.md`, `R8_N20.md`, `R8_H20.md`
- **Live Verification Sources:** Live `v2/` TypeScript/CSS/Rust workspace, `assets/data/*.json`, `assets/l10n/ui/{en,vi}.po`, generated `@ttd/bridge-types`, and v1 Godot oracle (`C:\Users\xphuo\IdeaProjects\my-game-oracle`).
- **Deliberate Exclusions Honored (0 defects logged):** `zh_CN.po`, missing `elem_{hu_khong,huyet}_cb.png`, desktop RSS `< 1400 MiB`, generated `crates/sim-api/bindings/Command.ts` (746 LOC).

---

## 1. Executive Totals & Raw-ID Accounting Summary

| Metric | Count | Breakdown |
|---|---:|---|
| **Raw findings across 14 reports** | **246** | `C01`: 10 · `C04`: 14 · `N15`: 10 · `H15`: 7 · `N16`: 16 · `H16`: 16 · `N17`: 20 · `H17`: 16 · `N18`: 18 · `H18`: 26 · `N19`: 27 · `H19`: 17 · `N20`: 27 · `H20`: 22 |
| **Owned by M3 (`R8_C04` Desktop split, locked #297)** | **5** | `C04-02`, `C04-05` (`8A` mirrors default under `IC-W15-M4-07`), `C04-09`, `C04-10`, `C04-12` |
| **Owned by M1 (`R8_C04` `sim-api` split, locked #297)** | **1** | `C04-14` (`1A` `sim-api/src/settings.rs` + `IC-W15-M1-SETTINGS` mirror in `6`/`8A`) |
| **Rejected / False Positive / Not-M4** | **2** | `R8_H17-P3-05` (REJECTED-FP: literal `[i]` info icon badge), `R8_H18-P3-14` (NOT-M4: Rust never populates `observer_milestones`) *(plus EN `"THIÊN PHÚ"`/`"LINH CĂN"` critique inside `H19-17` rejected per `han-viet-terminology.md`)* |
| **Verified M4 Raw Findings Consolidated** | **238** | Deduplicated & root-cause-clustered into **57 canonical M4 RCs** |
| **Canonical M4 RCs (`P0 / P1 / P2 / P3`)** | **57** | **`1` P0 · `31` P1 · `18` P2 · `7` P3** |

### Sub-Lane RC Distribution (100% Disjoint Writable Paths)

| Sub-Lane | Scope | P0 | P1 | P2 | P3 | Total RCs | Dedicated W15 Test File(s) |
|---|---|---:|---:|---:|---:|---:|---|
| **`7A`** | `webgl_host`, `spike_scene`, `render/map/**`, Map HUD & `MapContextMenu` | 0 | 2 | 3 | 3 | **8** | `v2/apps/web/tests/wave15_7a_map.test.ts` |
| **`7B`** | `resource_scope`, `render/{fight,dao_do,fx}/**`, `audio/**` | 1 | 3 | 5 | 1 | **10** | `v2/apps/web/tests/wave15_7b_vfx_audio.test.ts` |
| **`8A`** | `App`, `client/**`, `theme/**`, `l10n/**`, `ui/{shell,hud,input,outliner,components,overlays,settings,tooltip}/**`, `assets/l10n/ui/{en,vi}.po` | 0 | 11 | 6 | 1 | **18** | `v2/apps/web/tests/wave15_8a_shell_overlays.test.ts`, `v2/apps/web/tests/wave15_8a_settings_hotkeys.test.ts` |
| **`8B`** | 9 Cultivation/Combat/Craft Windows (`abode`, `beasts`, `character`, `dao_do`, `fight`, `inventory`, `refining`, `talismans`, `tribulation`) | 0 | 8 | 2 | 1 | **11** | `v2/apps/web/tests/wave15_8b_windows_core.test.ts` |
| **`8C`** | 15 World/Economy/Politics Windows + `smoke_3browser_*.mjs` + `wave4_windows_2b.spec.ts` | 0 | 7 | 2 | 1 | **10** | `v2/apps/web/tests/wave15_8c_windows_world.test.ts`, `v2/apps/web/tests/wave4_windows_2b.spec.ts` |
| **Total** | **All M4 Sub-Lanes** | **1** | **31** | **18** | **7** | **57** | **0 overlapping files across all lanes** |

---

## 2. Locked Interface Contracts (`IC-W15-*`)

### 2.1 Cross-Layer Contracts Locked with M1 (`#296`) & M3 (`#297`)

| Contract ID | Producer(s) | Consumer(s) | Exact Wire / Behavioral Contract |
|---|---|---|---|
| **`IC-W15-M4-01`** | M1 `1A` (`sim-api/src/view_character.rs` + `bridge-types`), M3 `5C` (`views/character_inventory.rs`) | M4 `8C` (`market`, `succession`) | Add `#[serde(default)]` fields on `ItemCardDto`: `charges: Option<f64>`, `max_charges: Option<f64>`, `appraised_lt: Option<f64>`, `lost: bool`, `planted: bool`, `is_bt: bool`, `tier: Option<i32>` (`#[ts(optional = nullable)]` on `Option`s). `5C` populates from `it`, `v_appraised(it)`, `is_planted_herb(it)`, and `estate.rs` BT pill/herb check. |
| **`IC-W15-M4-02`** | M1 `1A` (`sim-api/src/view_craft_abode.rs`, `lib.rs`, `bridge-types`), M3 `5C` (`views/craft_abode*.rs`) | M4 `8B` (`refining`, `talismans`) | Add `SealableArtDto { id: String, name: String }` and `#[serde(default)] pub sealable_arts: Vec<SealableArtDto>` on `RefiningDetailView` & `TalismanDetailView`, plus `#[serde(default)] pub affix_count: u32` on `RefiningItemDto`. `5C` populates strictly from `collect_known_art_ids(&p)` filtered by `sim_rules::crafting::talismans::is_sealable_art`. |
| **`IC-W15-M4-03`** | M1 `1A` (`view_world.rs`, `view_craft_abode.rs`), M3 `5C` (`views/world_market.rs`, `views/craft_abode_auction.rs`) | M4 `8C` (`market`, `auction`) | Add `#[serde(default)] pub place_id: Option<String>` and `place_name: Option<String>` on `MarketShowcaseLotDto`; add `#[serde(default)] pub claim_box_here_count: u32` and `claim_box_place_ids: Vec<String>` on `AuctionDetailView` (`claim:<loc>:<pid>` + legacy `claim:<pid>`). |
| **`IC-W15-M4-04`** | M1 `1A` (`view_world.rs`), M3 `5C` (`views/world.rs`) | M4 `8C` (`sect`) | Add `#[serde(default)] pub player_contribution: Option<f64>`, `player_standing: Option<f64>` on `SectView`; add `#[serde(default)] pub compact_breach: Option<f64>`, `sect_kind: String` on `SectWarDto`. `5C` populates all 4 AND sets `SectLeverDto.max` for `expansion` on `compact_keeper` sects to `expansion_max` (`1.0`). |
| **`IC-W15-M4-05`** | M1 `1A` (`view_world.rs`), M3 `5C` (`views/world.rs`) + `5A` (`actions/abode_formations.rs`) | M4 `8C` (`provinces`), M4 `8A` (`asset_resolvers.ts`) | Add `#[serde(default)] pub place_id: String`, `owner_player_id: Option<String>`, `founder_sect_id: Option<String>` on `GreatProjectSummaryDto`. `5C`/`5A` emit canonical `kind` (and accept `#idx` prefix) for `ProvinceBuildingDto.id` / `op_fund_building`. |
| **`IC-W15-M4-06`** | M1 `1A` (`view_story.rs`), M3 `5C` (`views/{craft_abode,craft_abode_extra,story,observer_god}.rs`) | M4 `8A` (`hud_overlays_helpers`), `8B` (`abode`, `beasts`), `8C` (`quests`, `relationships`) | `1A` adds `#[serde(default)] pub target_sect_id: Option<String>`, `has_conflicting_pin: bool` on `TieRowDto` (`target_age` & `co_residing` already exist!). `5C`: (a) emits dynamic formation `max_level = skill + 1 + cap15` in `craft_abode.rs:420`; (b) excludes `it.bound` & drops `"beast_core"\|"core"` from `feed_item_ids`; (c) dedups `(board_id, offer_id)` in `views/story.rs` & filters `!p.is_beast` in `PlaceDetailView.residents`; (d) computes monotonic `total_events_count = db.events.next_id().saturating_sub(1).max(db.events.len() as u32)` in `observer_god.rs:599`; (e) populates `TieRowDto.{target_sect_id, has_conflicting_pin}`. |
| **`IC-W15-M4-07`** | M3 `6` (`apps/desktop/src/main/{settings-store.ts,sim-control.js}`) | M4 `8A` (`settings_helpers.ts`, `SettingsModal.tsx`, `use_world_session.ts`) | `6` defaults `window_mode: "fullscreen"`, `audio_{master,sfx,ui}: 80`, fixes `sim-control.js:110` `patch:` -> `settings:`. `8A` mirrors `DEFAULT_DISPLAY_PREFS.window_mode = "fullscreen"`, mirrors Desktop `readSettings()` into `localStorage` on boot/open, and patch-merges writes so `localStorage` never wipes Desktop `settings.json`. |
| **`IC-W15-M1-C02A`** | M1 `1A` (`sim-api/src/command.rs`), M3 `5A` (`turn_cult_bt.rs`) | M4 `8B` (`tribulation`) | `1A` adds `#[serde(default)] #[ts(optional = nullable)] burn_life: Option<bool>` on `Command::AttemptBreakthrough`. `8B` wires the Cap #23 Burn Life toggle in `TribulationPrepControls.tsx` + `tribulation/route.tsx`. |
| **`IC-W15-M1-SETTINGS`** | M1 `1A` (`sim-api/src/settings.rs` — `C04-14`), M3 `6` (`settings-store.ts`) | M4 `8A` (`App.tsx`, `settings_helpers.ts`, `SettingsModal.tsx`, `use_shell_hotkeys.ts`) | Locked #299: `1A` adds 7 ADR-0007-pure `#[serde(default)]` fields (`letter_hotkeys: bool = true`, `vsync: bool = true`, `fight_speed: f64 = 1.0`, `fight_auto_pace: bool = true`, `spirit_stone_format: String = "plain"`, `new_player_hints: bool = true`, `quiet_season_mode: String = "toast"`) to `SettingsView`/`SettingsPatch`. `8A` defaults `outliner_open: true` in `App.tsx:75` and mirrors/wires the 7 fields cleanly. |

### 2.2 Intra-M4 Zero-Overlap Contracts (`7A` / `7B` / `8A` / `8B` / `8C`)

| Contract ID | Producer Lane | Consumer Lane(s) | Exact Contract |
|---|---|---|---|
| **`IC-W15-M4-INT-01`** | `8A` (`assets/l10n/ui/{en,vi}.po`) | `7A` (`map_palettes.ts`) | `8A` adds `ui.map.lens.legend_sparse_pop` (`"Low Density"` / `"Thưa thớt"`) and updates `ui.map.lens.legend_great_seat` in `vi.po` to `"Sơn môn"`. `7A` switches `population` legend swatch to `ui.map.lens.legend_sparse_pop`. |
| **`IC-W15-M4-INT-02`** | `8A` (`theme/rosewood.css`) | `7A` (`MapLensPopover.tsx`), `7B` (`MusicPlayerWidget.tsx`) | `8A` re-orders monotonic z-index tokens in `rosewood.css`: `--ttd-z-hud-stack: 34` (below drawer `40`), `--ttd-z-drawer: 40`, `--ttd-z-map-lens: 44`, `--ttd-z-fullscreen: 45`, `--ttd-z-music-popover: 48` (all strictly `< --ttd-z-toast: 62`). `7A` uses `var(--ttd-z-map-lens, 44)`; `7B` uses `var(--ttd-z-music-popover, 48)`. |
| **`IC-W15-M4-INT-03`** | `8A` (`ui/shell/app_shell_helpers.ts`) | `7A` (`MapLensPopover.tsx`, `MapBottomBar.tsx`) | `8A` writes `--ttd-map-bottom-safe` (`${marginPx}px`) onto `document.documentElement` inside `observeMapBottomBarMargin`. `7A` sets `MapLensPopover` `bottom: "var(--ttd-map-bottom-safe, 112px)"` and includes `+ 8` offset in `MapBottomBar.onHeightChange`. |
| **`IC-W15-M4-INT-04`** | `7A` (`map_host.ts`, `map_scene.ts`) | `8A` (`App.tsx`) | `7A` adds optional `resetWorldEffects(): void` on `MapHostHandle` delegating to `scene.resetWorldEffects()`. `8A` calls `mapHostRef.current?.resetWorldEffects()` inside `App.tsx`'s `worldResetNonce` effect. |

---

## 3. Sub-Lane `7A` — Campaign Map, `WebGLHost` & Map HUD/ContextMenu (8 RCs: `0 P0 · 2 P1 · 3 P2 · 3 P3`)

### `RC15-7A-P1-01` [P1] `[REGRESSION]` `WebGLHost.onContextRestored` active-scene ownership / `reducedMotion` RAF leak & `SpikeScene` loop-coordinator bypass
- **Merged Raw IDs:** `R8_N15-P1-01`, `R8_H15-01`, `R8_N15-P3-02`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 introduced `remountOnContextRestore`, `wasLoopRunning`, deferred `queueMicrotask` restore (`webgl_host.ts:91-110`), and `createMapLoopCoordinator` (`map_host.ts:101-105`), but (1) omitted `this.activeScene !== scene` and monotonic `sceneGen`/`loopGen` checks inside the deferred microtask, (2) called `this.startLoop()` unconditionally on `remountOnContextRestore` after `MapScene.dispose()` cleared `pressedKeys` without consulting `MapLoopCoordinator.syncLoopState()` (leaking a permanent 60 FPS RAF loop under `reducedMotion`), and (3) returned `true` unconditionally from `isOwned()` when `forceSpikeScene === true` instead of tracking the mounted `SpikeScene` instance.
  - **Sibling sweep:** Checked `DaoDoScene` and `FightScene` (`remountOnContextRestore` unset, listening on canvas `webglcontextrestored`); both hit the deferred microtask path and are protected once `sceneGen`/`loopGen` guards it. Checked `MapScene.dispose()` (`map_scene.ts:364-376`) — confirmed `pressedKeys.clear()` also skips `onLoopDemandChanged`.
  - **Structural fix design:**
    1. In `webgl_host.ts`, add monotonic `sceneGen` (incremented in `mountScene`, `unmountScene`, `dispose`) and `loopControlGen` (incremented in `startLoop`, `stopLoop`, `mountScene`, `unmountScene`), plus an optional `ManagedScene.shouldResumeLoopOnRestore?(): boolean` hook.
    2. On `onContextRestored`: for `remountOnContextRestore === true`, call `this.mountScene(scene)`, then resume ONLY if `resume && (scene.shouldResumeLoopOnRestore?.() ?? true)`; for deferred non-remount scenes, capture `mySceneGen` and `myLoopGen`, and inside `queueMicrotask` bail if `this.disposed || this.contextLost || this.sceneGen !== mySceneGen || this.activeScene !== scene`, and start loop ONLY if `resume && this.loopControlGen === myLoopGen && (scene.shouldResumeLoopOnRestore?.() ?? true)`.
    3. In `map_scene.ts`, implement `shouldResumeLoopOnRestore(): boolean { return this.needsContinuousLoop(); }` and invoke `onLoopDemandChanged?.()` when `dispose()` clears non-empty `pressedKeys`.
    4. In `map_host.ts`, retain `let spikeScene: SpikeScene | null = null` when mounting `forceSpikeScene` and check `host.isActiveScene(spikeScene)` inside `isOwned()`.
- **Writable Files (`7A`):** `v2/apps/web/src/render/webgl_host.ts`, `v2/apps/web/src/render/map/map_scene.ts` *(585 LOC — keep edits tight `<= 12` lines)*, `v2/apps/web/src/render/map/map_host.ts`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_7a_map.test.ts`):**
  1. Non-remount scene loses & restores context while `loopRunning === true`; swap to a static scene before microtask flushes -> assert `startLoop()` is NOT invoked on the new scene.
  2. `MapScene` with `reducedMotion === true` + held `ArrowRight` (`needsContinuousLoop() === true`) loses & restores context -> `dispose()` clears `pressedKeys` -> assert `host.isLoopRunning()` is `false` post-restore.
  3. `forceSpikeScene === true` mounts `SpikeScene`, then swaps to a foreign scene -> calling `mapHost.setLoopPaused(true)` MUST NOT stop the foreign scene's loop.

### `RC15-7A-P1-02` [P1] `[REGRESSION]` `MapProgressiveCache` stalls remaining `paper_hi` chunks under `reducedMotion` and starves visible chunks behind off-screen fetches
- **Merged Raw IDs:** `R8_N15-P1-02`, `R8_H15-02`, `R8_C01-P3-3`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added `reducedMotion` demand-driven rendering (`onChunkReady`) and `AbortController`/timeout/`loadGen`/stale-scale guards (`map_progressive_cache.ts:190-204, 446-467`), but (1) only called `onChunkReady()` on the happy path at line 489, leaving all 3 early returns after `this.loading -= 1` (abort/gen mismatch, timeout/error, stale opposite-scale rejection) silent so remaining visible chunks never schedule when `reducedMotion === true`; (2) never scheduled a one-shot retry timer for `RETRY_MS` (`5000 ms`) when the RAF loop is stopped (`R8_C01-P3-3`); and (3) never aborted off-screen `state === "loading"` slots on rapid pan or `hideAll()`, starving new visible chunks up to `15 s` (`R8_H15-02`).
  - **Sibling sweep:** Checked `manifestRetryAtMs` (`map_progressive_cache.ts:272`) — exact same stopped-loop retry gap when manifest fetch fails under `reducedMotion`; folded into the same retry timer. Checked `DaoDo` `HaloTextureCache` (`medallion_atlas.ts`) — uses `onSettled` callback; its separate pulse-preload bug is tracked in `RC15-7B-P2-02`.
  - **Structural fix design:**
    1. Store `abortCtrl: AbortController | null` on each `ChunkSlot`; abort & release off-screen `state === "loading"` slots (`slot.lastUsedTick !== this.tick`) whenever `this.loading >= MAX_PARALLEL_LOADS` and a visible chunk needs a slot, and abort all loading slots inside `hideAll()`.
    2. On all 3 non-success exits in `loadChunk` after `this.loading -= 1`, if `!this.disposed`, invoke `this.onChunkReady?.()` (debounced/microtask-guarded so it wakes `updateCamera` once to fill newly freed load slots under `reducedMotion`).
    3. Add a single `retryTimerId` in `MapProgressiveCache` (`scheduleRetryWake(delayMs)`) armed whenever `retryAtMs.set(...)` or `manifestRetryAtMs` is set, calling `this.onChunkReady?.()` once `RETRY_MS` elapses, and cleared in `clear()` / `dispose()`.
- **Writable Files (`7A`):** `v2/apps/web/src/render/map/map_progressive_cache.ts`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_7a_map.test.ts`):**
  1. Zoom-in (4 loads in flight) -> zoom-out (`releaseAll`) -> immediate zoom-in under `reducedMotion === true`: once the 4 aborted fetches settle, assert `onChunkReady` fires and the new visible chunks start loading.
  2. Fail 4 of 8 visible chunks with HTTP 500 -> assert `onChunkReady` wakes immediately for chunks 5–8 AND fires again after `RETRY_MS` timer advances for chunks 1–4; assert timer clears on `dispose()`.
  3. Pan viewport while 4 off-screen fetches hang -> assert off-screen `AbortController`s abort and visible chunks acquire load slots immediately without waiting 15 s.

### `RC15-7A-P2-01` [P2] `[REGRESSION / PRE-EXISTING]` Map pointer/drag & modal-input leaks (`map_input.ts` & `MapContextMenu.tsx`)
- **Merged Raw IDs:** `R8_C01-P2-6` *(map slice)*, `R8_N15-P3-03`, `R8_N15-P3-05`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added `if (activeButton !== null && ev.button !== activeButton) return;` (`map_input.ts:211`), breaking dual-button release order (Pointer Events emit `pointermove` for intermediate button releases and `pointerup` only on the last button). Separately, canvas `wheel`/`pointerdown` never checked `isMapInputBlocked()`, `rightPressPos` only initialized on canvas `pointerdown` (missing HUD-to-canvas RMB drag), and `MapContextMenu.tsx:187-192` omitted `pointercancel` and window `blur` cleanup.
  - **Sibling sweep:** Found the EXACT same `activeButton` dual-button release bug in `render/dao_do/dao_events.ts:129` (owned by `7B`, folded into `RC15-7B-P2-02`) and swept all `addEventListener("pointerup")` sites across `render/**`, `ui/**`, `audio/**` (`MapContextMenu.tsx` was the sole remaining window listener missing `pointercancel`/`blur`).
  - **Structural fix design:**
    1. In `map_input.ts`: define `buttonBit(btn)` (`0 -> 1`, `1 -> 4`, `2 -> 2`) and end drag whenever `(ev.buttons & buttonBit(activeButton)) === 0` in BOTH `pointermove` and `pointerup`.
    2. Gate canvas `wheel` and `pointerdown` on `if (isMapInputBlocked() || h.isInteractive?.() === false) return;` (for `wheel`, do not zoom behind modal dialogs like `MapLensPopover`). Track `rightPressPos` on `window` `pointerdown` (`ev.button === 2`) so HUD-to-canvas drags set `rightDragged = true`.
    3. In `MapContextMenu.tsx` *(552 LOC — compact 8-line edit)*: register `pointercancel` and `blur` listeners alongside `pointerup` to clear `rightDownPosRef` / `rightDraggedRef`.
- **Writable Files (`7A`):** `v2/apps/web/src/render/map/map_input.ts`, `v2/apps/web/src/ui/overlays/MapContextMenu.tsx`

### `RC15-7A-P2-02` [P2] `[REGRESSION]` `MapLensPopover` focus-trap / `Shift+digit` deadlock & `MapBottomBar` dynamic safe-margin mismatch
- **Merged Raw IDs:** `R8_N15-P2-02`, `R8_C01-P3-2`, `R8_N15-P2-03`, `R8_H15-06` *(+ sibling sweep `MapBottomBar.tsx:266` hardcoded `fontSize: 11`)*
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added `role="dialog"` + a raw `document.addEventListener("keydown", ...)` Tab focus trap inside `MapLensPopover.tsx:260-309` outside the shared LIFO `useModalFocusTrap` stack, which both (a) steals `Tab` focus from higher-z modals (`SettingsModal` z:88, `EventDialogueModal` z:78) and (b) matches `MODAL_BLOCKER_SELECTOR` (`[role="dialog"]`), causing `MapBottomBar.tsx:159` `isMapInputBlocked()` to block the exact `Shift+1..0` lens shortcuts advertised inside the open popover! Simultaneously, `MapBottomBar` sits at `bottom: 8` (`onHeightChange` reports raw `h` without `+ 8` and spins up an unused `ResizeObserver` when `onHeightChange` is omitted), while `MapLensPopover` hardcodes `bottom: 112px`.
  - **Sibling sweep:** Verified all other overlays (`GameMenuOverlay`, `SettingsModal`, `PerkPickerOverlay`, `EventDialogueModal`, `MapContextMenu`) already use `useModalFocusTrap` — `MapLensPopover` was the sole outlier. Also swept `MapBottomBar.tsx:266` hardcoded `fontSize: 11` bypassing `--ttd-ui-scale`.
  - **Structural fix design:**
    1. Replace `MapLensPopover.tsx`'s standalone `document` `Tab` listener with `useModalFocusTrap(open, popoverRef)` (read-only import from `../overlays/modal_focus.js`), set `zIndex: "var(--ttd-z-map-lens, 44)"` (`IC-W15-M4-INT-02`), and set `bottom: "var(--ttd-map-bottom-safe, 112px)"` (`IC-W15-M4-INT-03`).
    2. In `MapBottomBar.tsx`: exempt `[data-testid="map-lens-popover"]` in the `Shift+digit` hotkey guard (allow `Shift+1..0` when no *other* modal/dialog besides `map-lens-popover` is open); only instantiate `ResizeObserver` when `onHeightChange` is provided and emit `Math.ceil(h) + 8`; replace `fontSize: 11` (`L266`) with `var(--ttd-text-xs)`.
- **Writable Files (`7A`):** `v2/apps/web/src/ui/hud/MapLensPopover.tsx`, `v2/apps/web/src/ui/hud/MapBottomBar.tsx`

### `RC15-7A-P2-03` [P2] `[REGRESSION]` `buildMapLabelAnchors` asymmetric `zh_CN -> en/vi` override renders stale Hanzi sect/region labels
- **Merged Raw IDs:** `R8_N15-P2-01`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `RC7A-P1-09` (`map_labels.ts:290-336`) filtered canonical Hán-Việt strings out of `snapshot.sect_labels` / `snapshot.region_labels` when `zh === true`, but used `!zh || ...`, which unconditionally accepted stale `meta.han` / `REGION_HAN_NAMES[regionId]` overrides on the reverse `zh_CN -> en/vi` switch before the new-locale snapshot arrives.
  - **Sibling sweep:** Checked both `sect_labels` (`L290-296`) and `region_labels` (`L331-336`) in `map_labels.ts` — both share the identical asymmetric condition. Checked `MapFloatingLabels.tsx` — renders `anchor.lines` directly, no duplicate override.
  - **Structural fix design:** Make the stale-locale filter symmetric: when `!zh`, reject `trimmedOverride === meta.han` (and `trimmedRegion === REGION_HAN_NAMES[regionId]`) so switching `zh_CN -> en/vi` immediately falls back to canonical Hán-Việt `meta.lines` / `REGION_DISPLAY_NAMES[regionId]` while still honoring genuine custom/dynamic renamed sect names.
- **Writable Files (`7A`):** `v2/apps/web/src/render/map/map_labels.ts`

### `RC15-7A-P3-01` [P3] `[REGRESSION]` Map lens palette/legend drift (`trade_routes`, `danger_beasts`, `great_projects`, shared `legend_low_power` key)
- **Merged Raw IDs:** `R8_N15-P3-01`, `R8_H15-07`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Post-`7e97463e8`, `map_palettes.ts:445-452` replaced `heatRamp(cell.metric_norm, ...)` for `danger_beasts` and `trade_routes` with uniform `0.08`-alpha washes (making `heatRamp`'s cases unreachable and losing live Beast Tide danger & Trade Hub highlights), gave `great_projects` a gold legend swatch while tinting crimson-terracotta (`L374`), and reused `ui.map.lens.legend_low_power` for both `qi_density` and `population`.
  - **Sibling sweep:** Verified all 10 lenses in `map_palettes.ts` (`MAP_LENSES`); the other 7 lenses match shader ramps and legend swatches cleanly.
  - **Structural fix design:** Blend subtle `metric_norm` heat tint (`alpha 0.08..0.28`) for high-danger Beast Tide provinces (`danger_beasts`) and trade hubs (`trade_routes`, gold tint matching `Trade Hub` swatch) without obscuring `DAN1..3`/`ROAD` overlays; align `great_projects` swatch color with its active province tint (or tint active projects warm gold); switch `population` low-density swatch key to `ui.map.lens.legend_sparse_pop` (`IC-W15-M4-INT-01`; `8A` owns `.po` updates).
- **Writable Files (`7A`):** `v2/apps/web/src/render/map/map_palettes.ts` *(556 LOC — net neutral edit)*

### `RC15-7A-P3-02` [P3] `[REGRESSION / PRE-EXISTING]` Map stale-state guards (`hoverProvId`, same-`(year, season)` reset, `MapContextMenu` async `finishMenuAction`)
- **Merged Raw IDs:** `R8_N15-P3-04`, `R8_H15-03`, `R8_H15-05`
- **Root-Cause Diagnosis:**
  - **Why it happened:** `MapScene.dispose()` omitted clearing `hoverProvId`/`hasHover` on non-restore swaps; `MapScene.setSnapshot()` only detected world resets via backward `(year, season)` comparison (missing `Y200 Spring -> Y200 Spring` New Game/Load) and `MapHostHandle` did not expose `resetWorldEffects()`; `MapContextMenu.finishMenuAction` / `handlePinOutliner` awaited async RPCs without a mount/openSeq guard, allowing a slow RPC to close a newly reopened menu.
  - **Sibling sweep:** Checked `DaoDoScene` and `FightScene` — `FightScene.dispose()` stale `lastFrame` is tracked in `RC15-7B-P3-01`; `MapContextMenu` is the only context menu in `7A`.
  - **Structural fix design:**
    1. In `map_scene.ts` (`dispose()`): when `!this.restoringContext`, reset `this.hoverProvId = 0`, `this.hasHover = false`, and call `this.callbacks.onProvinceHover?.(null)`. Expose `resetWorldEffects(): void` on `MapScene` and `MapHostHandle` (`map_host.ts`, `IC-W15-M4-INT-04`).
    2. In `MapContextMenu.tsx`: track `mountedRef` + monotonic `openSeqRef` incremented when `(subject, rawProvinceId, rawClickedPlaceId, ctx.x, ctx.y)` changes; guard `setBusy`, `setStatus`, and `onClose()` inside `finishMenuAction` & `handlePinOutliner` against stale `openSeqRef` / unmounted state.
- **Writable Files (`7A`):** `v2/apps/web/src/render/map/map_scene.ts`, `v2/apps/web/src/render/map/map_host.ts`, `v2/apps/web/src/ui/overlays/MapContextMenu.tsx`

### `RC15-7A-P3-03` [P3] `[REGRESSION]` Unclamped `pow(0.0, y)` defensive GLSL ES 3.00 hardening in map shaders
- **Merged Raw IDs:** `R8_H15-04`
- **Root-Cause Diagnosis:**
  - **Why it happened:** While GLSL ES 3.00 §8.2 defines `pow(0.0, y)` for `y > 0` (`R8_C01` confirmed 0 negative bases), ANGLE/D3D11/HLSL lowering via `exp2(y * log2(x))` can emit warnings or NaN on pure-zero texels or `smoothstep`/`clamp` zeros introduced in the post-`7e97463e8` terrain/essence/alive shaders.
  - **Sibling sweep:** Checked `map_terrain_shader.ts` (`L81,109-110,382`), `map_essence_weave_shader.ts` (`L74,105,148,151,225,265,311`), and `map_alive_accents.ts` (`L198,203`).
  - **Structural fix design:** Clamp every potentially-zero `pow` base in those 3 shaders with `max(base, 1e-6)` / `max(base, vec3(1e-6))`.
- **Writable Files (`7A`):** `v2/apps/web/src/render/map/map_terrain_shader.ts`, `v2/apps/web/src/render/map/map_essence_weave_shader.ts`, `v2/apps/web/src/render/map/map_alive_accents.ts`

---

## 4. Sub-Lane `7B` — Fight VFX, Dao Do Render, Non-Combat FX & Audio (10 RCs: `1 P0 · 3 P1 · 5 P2 · 1 P3`)

### `RC15-7B-P0-01` [P0] `[REGRESSION / PRE-EXISTING]` Unified Fight VFX photosensitive `<= 3 flash/s` limiter bypasses (overlapping envelopes, `t+241ms` pop-in, `wallFlashLimiter.reset()`, 76 afterglow flipbooks, ward-shatter & tribulation pillar)
- **Merged Raw IDs:** `R8_N16-P0-01`, `R8_H16-P1-01`, `R8_C01-P2-1`, `R8_C01-P2-3`, `R8_C01-P2-4`, `R8_C01-P3-1`, `R8_N16-P3-01`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 bolted a single scalar boolean `flashAdmitted` (`vfx_timeline.ts:304-305`) and a wall-clock `FlashSafetyLimiter` (`fight_scene.ts:466-478`) onto an existing timeline evaluator without per-event admission tracking:
    1. **Overlapping-envelope bypass (`R8_N16-P0-01`):** `flashAdmitted = !hasActiveCandidateFlash || flash.flashIntensity > 0` evaluates `true` for a suppressed Hit 4 whenever admitted Hit 3 is still within `240 ms` (`flashIntensity > 0`), AND `fight_scene.ts:471` sees unchanged `rawFrame.latestFlashMs` so `wallFlashLimiter.tryAdmit()` is never called.
    2. **Mid-animation pop-in at `t + 241 ms` (`R8_N16-P0-01`, `R8_C01-P3-1`):** Both `hasActiveCandidateFlash` (`<= 240 ms`) and `fight_scene.ts:475` (`rawFrame.flashIntensity <= 0 -> currentFlashAdmitted = true`) re-open admission after 240 ms while impact flipbooks (69 recipes > 240 ms) and ward shatters (560 ms) are still active, popping denied additive VFX onto screen mid-beat! Plus `age === 240` off-by-one dip (`<= 240` vs `(1 - 240/240)^2 = 0`).
    3. **Wall-clock history erasure (`R8_H16-P1-01`):** `fight_scene.ts` calls `wallFlashLimiter.reset()` in `mount()`, `setPlayback()`, `setReducedMotion()`, `dispose()`, and `applyFrameState()`, wiping flashes emitted on the monitor in the trailing 1000 ms (allowing up to 12 flash/s across playback/toggle transitions).
    4. **Uncounted additive onsets (`R8_C01-P2-1`, `P2-3`, `P2-4`):** Verified live in `assets/data/vfx_recipes.json`: **127 arts (+1 special = 128) with flipbooks have NO `impact` beat, only an `afterglow` beat 330–459 ms later** (76 additive at opacity 0.85, outside the 240 ms window so never counted/gated; 0-damage additive casts also uncounted); ward shatter sets `lastShatterMs = row.t_ms` (firing its 134 ms flash BEFORE the impact beat and ignoring `flashAllowed` in `fight_scene_stage.ts:87` / `backdrop_and_ui.ts:355`); tribulation bolt pillar (`vfx_beats.ts:320,346` -> `fight_scene_layers.ts:389`, additive height 7.4) fires outside `flashAdmitted` at 525 ms vs 735 ms impact beat and still pulses `0.42` under Calm (`reducedMotion`).
    5. **Boundary mismatch (`R8_N16-P3-01`):** `flash_safety.ts:73` uses closed `[t-W, t]` while admission/prune (`L65,135`) uses half-open `(t-W, t]`.
  - **Sibling sweep:** Checked `NonCombatFxController` (`render/fx/non_combat_catalog.ts`) — found sibling `succession` strobe flipbook missing `flashClass: true` (folded into `RC15-7B-P2-05`). Checked `rigs.ts` / `fighter_visual.ts` / `shaders/**` — folded into `RC15-7B-P1-01`.
  - **Structural fix design:**
    1. **Per-event flash admission (`flash_safety.ts`):** Unify half-open `(t - effWindowMs, t]` everywhere (lines 65, 73, 135). Return `admittedSet: ReadonlySet<number>` and `suppressedSet: ReadonlySet<number>` from `clampFlashEvents(...)` (keyed by candidate flash timestamp or event ID) so callers know whether the **specific active event/beat** (not merely *some* earlier overlapping event) was admitted!
    2. **Register ALL bright visual onset beats (`vfx_timeline_scan.ts`):** Register a flash candidate at (a) earliest `impact` beat (or `afterglow` beat when a recipe has an additive flipbook and no `impact` beat — covering all 76 additive afterglow-only recipes and 0-damage additive casts), (b) ward shatter onset aligned to `shatterT = row.t_ms + hitImpactDelayMs` (also set `lastShatterMs[targetSide] = shatterT` and `lastAbsorbMs[targetSide] = row.t_ms + hitImpactDelayMs` so the shatter/ripple fires on impact, not before!), and (c) tribulation bolt pillar peak/onset when `isBossStrikeTurn`.
    3. **Pin admission for the ENTIRE beat lifetime (`vfx_timeline.ts`, `vfx_flipbook_eval.ts`, `vfx_beats.ts`, `fight_scene.ts`):** Tie `activeRowFlashAdmitted`, `shatterFlashAdmitted`, and `tribPillarAdmitted` directly to whether that specific beat's candidate timestamp is in `admittedSet` (never reverting to `true` after `240 ms`!). In `fight_scene.ts`, track wall-clock admission per `activeBeatKey` (`Map<string, boolean>` bounded to recent keys) using a persistent `wallFlashLimiter` that is **NEVER `.reset()`** in `mount`, `setPlayback`, `setReducedMotion`, `dispose`, or `applyFrameState` (natural `prune(nowWallMs)` expires `>= 1000 ms` timestamps).
    4. **Gate ALL flash emitters (`fight_scene_stage.ts`, `fight_scene_layers.ts`, `shaders/backdrop_and_ui.ts`):** Pass `uFlashAllowed` (0 or 1) to ward shatter shader (`shatterFlash *= uFlashAllowed`), gate `tribPillarMat.opacity` on `flashAdmitted` and suppress pillar pulse to `0` (or static calm `0.0`) under `reducedMotion`, and zero denied additive flipbooks/impact blooms for the entire beat duration.
    - *LOC note:* `fight_scene.ts` is 592 LOC and `vfx_timeline.ts` is 567 LOC — put the per-event admission helpers inside `flash_safety.ts` (short file) so `fight_scene.ts` and `vfx_timeline.ts` stay strictly `<= 595` LOC!
- **Writable Files (`7B`):** `v2/apps/web/src/render/fight/flash_safety.ts`, `v2/apps/web/src/render/fight/vfx_timeline_scan.ts`, `v2/apps/web/src/render/fight/vfx_timeline.ts`, `v2/apps/web/src/render/fight/vfx_flipbook_eval.ts`, `v2/apps/web/src/render/fight/vfx_beats.ts`, `v2/apps/web/src/render/fight/fight_scene.ts`, `v2/apps/web/src/render/fight/fight_scene_stage.ts`, `v2/apps/web/src/render/fight/fight_scene_layers.ts`, `v2/apps/web/src/render/fight/shaders/backdrop_and_ui.ts`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_7b_vfx_audio.test.ts`):**
  1. Overlapping burst `[0, 100, 200, 300]` (`1x`) and `[0, 200, 400, 500]` (`4x`): assert Hit 4 has `flashAdmitted === false`, `flipbook.active === false` (when additive), and `shatterFlash` suppressed even while Hit 3's envelope is decaying.
  2. Long-beat denial: Hit 4 at `t = 1500 ms` (`4x`) with 640 ms impact flipbook + 560 ms ward shatter: sweep `t = 1500..2200 ms` in 10 ms steps -> assert `flashAdmitted === false` and additive `flipbook.opacity === 0` at `t = 1741..2140 ms` (zero mid-animation pop-in) AND zero `age === 240` dip on admitted Hit 1.
  3. Persistent `wallFlashLimiter`: emit 3 flashes at `0, 100, 200 ms`, call `setReducedMotion(true)` + `setReducedMotion(false)` or `setPlayback(...)`, emit flash at `300 ms` -> assert denied (`<= 3` total in trailing 1000 ms).
  4. Afterglow-only additive recipe (`metal-hundred-edge-flight`, afterglow at 330 ms), ward shatter (impact delay 264 ms), and tribulation boss strike turn: assert each registers a flash candidate at its real onset, ward shatter stays inactive before impact, and tribulation pillar opacity is `0` when denied or under `reducedMotion`.
  5. Half-open window consistency: for accepted `[0, 500]` at `t = 1000` (`W = 1000`), assert `clampFlashEvents.allowedFlashesInWindow === 1 === FlashSafetyLimiter.flashesInWindow(1000)`.

### `RC15-7B-P1-01` [P1] `[REGRESSION / PRE-EXISTING]` Calm (`reducedMotion`) KO `ward_shatter` 14-quad white glare hotspot & defense-in-depth shader guards
- **Merged Raw IDs:** `R8_N16-P1-01`, `R8_N16-P3-04`, `R8_H16-P3-03`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 changed `rigs.ts:237` from `motion = 0.25` to `shatterMotion = reducedMotion ? 0 : motion`, collapsing all 14 additive `mirror_shard` quads (`fight_mesh_bank.ts:388`) onto `(anchor.x, anchor.y)` (`14 * 0.42 * 0.9 ≈ 5.3` RGB clamped-white glare hotspot!). Meanwhile, `PortraitCardVisual.pose()` (`fighter_visual.ts:473-475`) passed unguarded `p.flashAmount` to `rimMat`, `VFX_PORTRAIT_JUICE_FRAG` (`backdrop_and_ui.ts:154`) retained `36%` flash under `uReducedMotion = 1`, and `VFX_QI_BEAM_FRAG` (4.62 Hz) / `VFX_PROJECTILE_SPRITE_FRAG` (3.18 Hz) lacked `uReducedMotion` / `uFlashAllowed` damping.
  - **Sibling sweep:** Audited all rig presets in `rigs.ts` (`ward_shatter` was the only preset zeroing radial spread while leaving `alpha > 0` on additive particles) and all 27 fight shaders (`backdrop_and_ui.ts`, `shaders/index.ts`, `strokes_and_proj.ts`).
  - **Structural fix design:**
    1. In `rigs.ts`, when `spec.preset === "ward_shatter" && reducedMotion`, emit zero active particles (alpha `0` / skip emission — Calm KO uses static portrait dim, not additive shatter shards).
    2. In `fighter_visual.ts:473-475`, clamp `effFlash = p.reducedMotion ? 0 : p.flashAmount` for BOTH `cardMat` and `rimMat`.
    3. In `backdrop_and_ui.ts:154`, set `float effFlash = uFlashAmount * (1.0 - reduced);`; add `uReducedMotion` / `uFlashAllowed` damping to `VFX_QI_BEAM_FRAG` (`shaders/index.ts:70`) and `VFX_PROJECTILE_SPRITE_FRAG` (`strokes_and_proj.ts:362`) and cap pulse frequency `<= 2.5 Hz` (or static `1.0` when `!flashAllowed || reducedMotion`).
- **Writable Files (`7B`):** `v2/apps/web/src/render/fight/rigs.ts`, `v2/apps/web/src/render/fight/fighter_visual.ts`, `v2/apps/web/src/render/fight/shaders/backdrop_and_ui.ts`, `v2/apps/web/src/render/fight/shaders/index.ts`, `v2/apps/web/src/render/fight/shaders/strokes_and_proj.ts`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_7b_vfx_audio.test.ts`):**
  1. Evaluate `ward_shatter` rig at `t = 0.5` with `reducedMotion = true` -> assert every emitted particle has `alpha === 0` (0 additive stacking).
  2. Call `PortraitCardVisual.pose({ ...pose, reducedMotion: true, flashAmount: 0.9 }, 0.5)` -> assert `rimMat.uniforms.uFlashAmount.value === 0` and `rimMesh.visible === false` when `rim === 0`.

### `RC15-7B-P1-02` [P1] `[REGRESSION]` `MusicDirector` & `AudioRuntime` post-tribulation/stinger/pause state-machine regressions
- **Merged Raw IDs:** `R8_N16-P1-02`, `R8_H16-P1-02`, `R8_N16-P1-03`, `R8_N16-P1-04`, `R8_H16-P3-06`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added `syncBaseContext`, `tribulation_pass` stinger + follow-up (`"after_the_tribulation_rain"`), and `PauseableTimeout` gap/stinger timers, introducing 4 interacting state-machine bugs:
    1. `setPaused(false)` (`music_director.ts:303-331`) falls through after `onStingerTimeout()` AND runs `this.evaluateContext(this.lastCtx)` while `"after_the_tribulation_rain"` is playing with `lastCtx.specialEvent === false`, immediately crossfading back to `map_peace` on unpause or tab resume (`R8_N16-P1-02`, `R8_H16-P1-02`).
    2. `audio_runtime.ts:289-314` `playSfx("tribulation_pass")` calls `syncBaseContext(...)` (no evaluate) then `triggerSpecialStinger(...)` which returns `false` when `isMasterMuted() === true`, leaving `MusicDirector` permanently stuck in `"tribulation"` storm music (`R8_N16-P1-03`).
    3. `evaluateContextInternal` (`music_director.ts:246-259`) switches pools while `paused === true` without clearing `this.inSilenceGap` / `this.gapTimer`, so unpausing stalls an interrupting pool or stinger in up to 12 s of silence (`R8_N16-P1-04`).
    4. `onStingerTimeout` (`music_director.ts:544`) preserves stale `preferredTrackId` on `cleanCtx` (`R8_H16-P3-06`).
  - **Sibling sweep:** Audited `ambience_director.ts` — confirmed clean (`pendingCrossfade` deferral and `PauseableTimeout` handle pause/resume properly).
  - **Structural fix design:**
    1. In `music_director.ts` *(590 LOC — extract tiny helper or keep net lines `<= 595`)*: track `private playingFollowUpTrackId: string | null = null` (set when starting a stinger follow-up track, cleared in `onTrackEnded` or when an interrupting pool such as `war`/`tribulation`/`menu` arrives). Inside `setPaused(false)`, if `onStingerTimeout()` started a follow-up/crossfade, return cleanly without re-calling `active.play()`/`evaluateContext()`; when `playingFollowUpTrackId !== null` and `!isInterruptingPool(targetPool)`, let the follow-up finish instead of crossfading away on `longRemainingSec`.
    2. Inside `evaluateContextInternal` (`L246-259`), whenever switching to a new pool or starting a stinger while paused, cancel `this.gapTimer` and set `this.inSilenceGap = false`.
    3. Inside `onStingerTimeout`, strip `preferredTrackId` from `cleanCtx` (matching `consumePendingFollowUp`).
    4. In `audio_runtime.ts:311-314`: if `triggerSpecialStinger(...)` returns `false` (e.g., Master Muted), invoke `this.musicDirector?.evaluateContext({ ...baseMusic, inTribulation: false, specialEvent: false })` so the pool exits `"tribulation"` cleanly!
- **Writable Files (`7B`):** `v2/apps/web/src/audio/music_director.ts`, `v2/apps/web/src/audio/audio_runtime.ts`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_7b_vfx_audio.test.ts`):**
  1. `tribulation_pass` -> stinger finishes -> `"after_the_tribulation_rain"` plays -> `setPaused(true)` then `setPaused(false)` (and separately stinger expires while paused -> `setPaused(false)`) -> assert current track stays `"after_the_tribulation_rain"` and no premature crossfade to `map_peace` starts.
  2. Master Mute on during `"tribulation"` -> `playSfx("tribulation_pass")` -> assert `musicDirector.activePool !== "tribulation"`.
  3. Enter silence gap (`inSilenceGap = true`), pause, switch context to `"war"` (or trigger stinger), unpause -> assert `inSilenceGap === false` and new track starts immediately without waiting out the gap timer.

### `RC15-7B-P1-03` [P1] `[REGRESSION / PRE-EXISTING]` `CombatRowTracker` ward tier drain diverges from Rust `sim-combat`
- **Merged Raw IDs:** `R8_N16-P1-05`, `R8_H16-P2-01`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 rewrote `combat_row_state.ts` to use a JS `Map` (`wardBars`) with two-pass draining (`non-tal` before `tal`), but (1) `applyTalWard` (`L232-235`) created a new `tal:${talSeq}` key on every cast instead of replacing existing entries with the same `wardId` (unlike Rust `act_fire.rs:130` `retain(|ts| ts.id_hash != art.base.id_hash)`), doubling shield HP on recast and dropping shatter SFX/VFX; and (2) `consumeHitWard` (`L289`) deleted `"standing:0"` on depletion so `applyWardRaise` (`L257`) re-inserted `"standing:0"` at the **tail** of `wardBars` after cast ward `"sh:1"`, inverting Rust's ascending `bar_id` drain order (`defence_shields.rs:208`).
  - **Sibling sweep:** Checked `vfx_timeline_scan.ts` — consumes `CombatRowTracker` directly; fixing `combat_row_state.ts` fixes both combat audio (`combat_cues.ts`) and fight VFX ward shells simultaneously.
  - **Structural fix design:**
    1. In `applyTalWard`: when `wardId.trim().length > 0`, key by `` `tal:${wardId.trim().toLowerCase()}` `` (or delete prior `tal:*` entries matching normalized `wardId` before inserting) to match Rust `id_hash` replacement semantics.
    2. In `consumeHitWard`: preserve ascending bar order for non-`tal:` wards (either sort non-`tal:` keys by numeric `bar_id` suffix — `standing:0` before `sh:1` before `sh:2` — or keep `"standing:0"` in place at `left = 0` without deleting its slot order).
- **Writable Files (`7B`):** `v2/apps/web/src/audio/combat_row_state.ts`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_7b_vfx_audio.test.ts`):**
  1. Cast talisman ward `"tal_aegis"` (100), absorb 40 (`left=60`), recast `"tal_aegis"` (100) -> assert `wardLeft === 100`; apply 100-soak hit -> assert outcome is `"shatter"` and `wardLeft === 0`.
  2. Raise `"standing:0"` (50) and `"sh:1"` (50, expires `t=5000`); absorb 50 (depletes `"standing:0"`), recharge `"standing:0"` (50), absorb 50 -> assert `"standing:0"` drains first (leaving `"sh:1"` = 50), matching Rust `defence_shields.rs:208`.

### `RC15-7B-P2-01` [P2] `[PRE-EXISTING]` Fight VFX visual parity: 128 afterglow-only flipbooks, status aura map/expiry, and stale absorb ripple
- **Merged Raw IDs:** `R8_C01-P2-2`, `R8_C01-P2-5`, `R8_H16-P3-08`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original v2 port omissions: (1) `vfx_flipbook_eval.ts:158` used `localT` instead of `beatMix.afterglowProgress` when `!beatMix.hasImpact`, skipping frames 1–8 of 16 on 128 tier-2 flipbooks; (2) `persistent_layer.ts:84-94` used broad substring checks (`"ward"` -> `"empowered"` misclassified `leaking_ward` curse as a buff, omitted `bound`/`afraid`/`slackened_soul`, misgrouped `corpse_rot`/`slowed_time`/`stagnation`/`sundered`), and `vfx_timeline_scan.ts:360` hardcoded a 5 s aura expiry instead of using `row.values[1]` (`until`); (3) `lastAbsorbMs[side]` was never cleared on ward raise/expiry, animating a stale absorb ripple on a freshly raised ward (`R8_H16-P3-08`).
  - **Sibling sweep:** Checked `isBuffStatusAura` (`vfx_timeline_scan.ts:71`) — directly affected by `leaking_ward` -> `empowered`; fixed automatically by exact status mapping.
  - **Structural fix design:**
    1. In `vfx_flipbook_eval.ts:158`: use `beatMix.hasImpact ? beatMix.impactProgress : beatMix.hasAfterglow ? beatMix.afterglowProgress : localT`.
    2. In `persistent_layer.ts`: replace broad substring matching with an exact ID table matching v1 `oracle:fight_vfx_layer.gd:10949-10971` (with `leaking_ward -> ""`, `bound/stagnation/sundered -> sealed`, `afraid/slackened_soul -> curse`, `corpse_rot -> poison`, `slowed_time -> frost`, and safe keyword fallback excluding `leaking_ward`).
    3. In `vfx_timeline_scan.ts`: honor `row.values[1]` (`until_s * 1000`, fallback `row.t_ms + 5000`) as status aura end time, and clear `lastAbsorbMs[actorSide] = -Infinity` on `tal_ward` / `ward_raise` when raising a fresh ward from zero.
- **Writable Files (`7B`):** `v2/apps/web/src/render/fight/vfx_flipbook_eval.ts`, `v2/apps/web/src/render/fight/persistent_layer.ts`, `v2/apps/web/src/render/fight/vfx_timeline_scan.ts`

### `RC15-7B-P2-02` [P2] `[REGRESSION / PRE-EXISTING]` Dao Do render/input/atlas resilience (`dao_events.ts`, `dao_scene.ts`, `medallion_atlas.ts`)
- **Merged Raw IDs:** `R8_C01-P2-6` *(dao_do slice)*, `R8_C01-P3-4`, `R8_N16-P2-03`, `R8_H16-P2-05`, `R8_H16-P3-09`
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) `dao_events.ts:129` shared the `activeButton` dual-button release trap (`R8_C01-P2-6`, sibling of `map_input.ts`) and lacked `pointerleave` drag termination; (2) `dao_scene.ts:379` preloaded the pulse halo with an empty callback `() => {}` instead of `this.onHaloSettled`, risking a 10 s loading overlay hang (`R8_C01-P3-4`), and `isRespecShrink` (`dao_scene.ts:45-49`) skipped the respec cue on full respec to `openIds.size === 0` (`R8_H16-P3-09`); (3) `medallion_atlas.ts:364-372,440-463,556` called `renderer.initTexture(tex)` unguarded (leaking up to 16 MiB `ImageBitmap`), wrapped the entire 4-sheet loop in one `try` (1 bad sheet aborts all remaining sheets), appended unbounded `onDispose` closures on recycled halo textures, and dropped `recycled` handle on error.
  - **Sibling sweep:** Checked `fight_scene_layers.ts:106-123` (already wraps `initTexture` in `try/catch` + `bitmap.close()`).
  - **Structural fix design:**
    1. `dao_events.ts`: end drag in `pointermove`/`pointerup` whenever `(ev.buttons & buttonBit(activeButton)) === 0`, and reset on `pointercancel`/`blur`.
    2. `dao_scene.ts`: pass `this.onHaloSettled` at line 379; change `isRespecShrink` (`L46`) to allow `next.openIds.size === 0 && prev.openIds.size > 0 && next.startId === prev.startId`.
    3. `medallion_atlas.ts` *(597 LOC — refactor cleanly to stay `<= 599` LOC)*: wrap `renderer.initTexture(tex)` in `try/finally` closing `bitmap`; move `try/catch` inside the per-sheet loop in `loadSheets`; track a single `Map<THREE.Texture, ImageBitmap>` cleaned once in `assetScope.onDispose` instead of pushing unbounded per-upload closures; push `recycled` back into `freeTextures` on upload failure.
- **Writable Files (`7B`):** `v2/apps/web/src/render/dao_do/dao_events.ts`, `v2/apps/web/src/render/dao_do/dao_scene.ts`, `v2/apps/web/src/render/dao_do/medallion_atlas.ts`

### `RC15-7B-P2-03` [P2] `[REGRESSION]` `MusicPlayerWidget` compact portal leaks listeners, flashes at `(44px, 12px)`, ties `FULLSCREEN_STYLE` at `zIndex: 45`, and lacks dismiss handlers
- **Merged Raw IDs:** `R8_N16-P2-01`, `R8_H16-P2-03`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 migrated the compact volume popover to `createPortal` (`MusicPlayerWidget.tsx:216-238, 375-401`), omitting `expanded` from the `useEffect` deps (leaking `window` `resize`/`scroll` listeners when collapsed), computing position in `useEffect` instead of `useLayoutEffect` (frame-1 jump from fallback `(44, 12)`), hardcoding `zIndex: 45` (tying `FULLSCREEN_STYLE`), and omitting `Escape` / outside-click dismissal and zero-size rect closing.
  - **Sibling sweep:** Checked all other portaled HUD popovers (`MapLensPopover`, `ToastStack`, `SettingsModal`, `TooltipLayer`) — all use `--ttd-z-*` CSS ladder tokens and have dismissal handlers; `MusicPlayerWidget` was the sole outlier.
  - **Structural fix design:** Switch positioning to `useLayoutEffect` with `[compact, volumeOpen, expanded]` deps (closing `volumeOpen` if collapsed or anchor rect is `0x0`); use `zIndex: "var(--ttd-z-music-popover, 48)"` (`IC-W15-M4-INT-02`); attach `Escape` (respecting `isCoveredByHigherSurface()`) and outside `pointerdown` dismissal while `compact && expanded && volumeOpen`.
- **Writable Files (`7B`):** `v2/apps/web/src/audio/MusicPlayerWidget.tsx`

### `RC15-7B-P2-04` [P2] `[REGRESSION / PRE-EXISTING]` Audio SFX voice-pool cap (`14 > 8`), late-load stealing, cache-rejection ghost kill, sync loader double-play, and `NaN` cache accounting
- **Merged Raw IDs:** `R8_N16-P2-02`, `R8_H16-P2-02`, `R8_H16-P2-04`, `R8_N16-P3-02`, `R8_H16-P3-04`, `R8_H16-P3-05`
- **Root-Cause Diagnosis:**
  - **Why it happened:** `audio_runtime.ts` split UI/SFX (`tracker`, cap 8) and combat (`combatTracker`, cap 6) into two separate `ActiveBufferTracker`s sharing the same `"SFX"` bus (`8 + 6 = 14 > 8`), and post-`7e97463e8` `playCueWithLateLoad` omitted `stopOldest(bus)`. Meanwhile `AsyncSfxLoader.loadAsync` ignored `cache.set(...) === false` (still firing `cb` so `CombatSfxMixer` stole a live voice and then played silence), didn't clear `readyCallbacks` on early empty-URL returns, `sfx_mixer.ts:476-512` didn't guard against sync loader firing both `onReady` and returning a buffer (or refresh duration from `DEFAULT_VIRTUAL_VOICE_SEC = 0.25s`), and `sfx_cache.ts:16` allowed `Math.max(0, NaN) === NaN` to poison `bytesUsed`.
  - **Sibling sweep:** Checked `AudioBusEngine` (`audio_engine.ts`) — clean; all voice-tracking defects are localized to `audio_runtime.ts`, `sfx_mixer.ts`, `sfx_loader.ts`, `sfx_cache.ts`.
  - **Structural fix design:**
    1. Enforce shared `"SFX"` bus budget (`<= SFX_VOICE_CAP = 8`) across `tracker` + `combatTracker` (tag voice origin so `stopAllCues()` / `CombatSfxMixer.stopAll()` still isolate stops), and call `stopOldest(bus)` in `playCueWithLateLoad`.
    2. In `sfx_loader.ts`: clear `this.readyCallbacks.delete(clean)` on every early return in `loadAsync`; pass decoded buffer directly to `onReady(decoded)` AND if `cache.set` returns `false`, skip stealing or play from `readyBuf` cleanly.
    3. In `sfx_mixer.ts`: guard sync `onReady` + return with `let playedFromCallback = false`, and call `refreshIfOwned(slot, heldSeq, loaded.duration / entry.pitchScale)` on synchronous loads.
    4. In `sfx_cache.ts`: guard `audioBufferBytes` with `Number.isFinite(raw) && raw > 0 ? Math.trunc(raw) : 0`.
- **Writable Files (`7B`):** `v2/apps/web/src/audio/audio_runtime.ts`, `v2/apps/web/src/audio/sfx_mixer.ts`, `v2/apps/web/src/audio/sfx_loader.ts`, `v2/apps/web/src/audio/sfx_cache.ts`

### `RC15-7B-P2-05` [P2] `[PRE-EXISTING / REGRESSION]` `NonCombatFx` photosensitive `succession` strobe bypass & canvas/backdrop polish
- **Merged Raw IDs:** `R8_N16-P2-04`, `R8_N16-P3-03`, `R8_H16-P3-01`, `R8_H16-P3-07`
- **Root-Cause Diagnosis:**
  - **Why it happened:** `non_combat_catalog.ts:158` configured `succession` with the same additive `360px` `imp_ko_heaven_shatter.webp` strobe sheet as `breakthrough` (`L148`) but omitted `flashClass: true`, bypassing `MAX_FLASHES_PER_SECOND = 3` and `MIN_FLASH_GAP_MS = 340`. Separately, `non_combat_fx.ts:313,359,571` stamped `data-fx-flipbook` and charged flash budget under `reducedMotion`, skipped calming an already-attached same-mode backdrop on `reducedMotion: true`, and `non_combat_fx_canvas.ts:109,273-294` dipped alpha to `0.75` on `additive === false` crossfade and left offscreen canvas dims nonzero on `getImageData` catch.
  - **Sibling sweep:** Checked all entries in `NON_COMBAT_FX_SPECS` (`non_combat_catalog.ts`) — `succession` was the sole strobe flipbook missing `flashClass: true`.
  - **Structural fix design:** Add `flashClass: true` to `succession` in `non_combat_catalog.ts`; in `non_combat_fx.ts` *(599 LOC — keep net change `<= 0` lines by tightening comments or delegating to `non_combat_fx_dom.ts`)*, null `flipbookUrl` & skip flash quota charge when `effReducedMotion === true` and calm matching attached backdrop; in `non_combat_fx_canvas.ts`, draw `idx0` at `globalAlpha = alpha` before blending `idx1` at `alpha * fracT` when `additive === false`, and zero `canvas.width = canvas.height = 0` on catch.
- **Writable Files (`7B`):** `v2/apps/web/src/render/fx/non_combat_catalog.ts`, `v2/apps/web/src/render/fx/non_combat_fx.ts`, `v2/apps/web/src/render/fx/non_combat_fx_dom.ts`, `v2/apps/web/src/render/fx/non_combat_fx_canvas.ts`

### `RC15-7B-P3-01` [P3] `[PRE-EXISTING / REGRESSION]` `FightScene` / `DaoDoScene` mount re-entry, stale `lastFrame`, fallback image eviction & dead `aNodeGlyph` GPU buffer
- **Merged Raw IDs:** `R8_N16-P3-05`, `R8_N16-P3-06`, `R8_H16-P3-02`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Direct `mount()` re-entry without `dispose()` skipped disposing prior `fighterScope`/`graphScope`; `FightScene.dispose()` left `lastFrame` populated; `ensureTexture` (`fight_scene.ts:438`) called `releaseVfxImage(url)` even when `uploadOwnedImageTexture` fell back to CPU `tex.image = img`; `node_mesh.ts` allocated & interpolated an unused `aNodeGlyph`/`vGlyph` buffer across all 8,066 Dao Do nodes.
  - **Sibling sweep:** Checked `MapScene.mount()` — disposes cleanly via `WebGLHost`; `FightScene` & `DaoDoScene` are the two direct-mount scenes in `7B`.
  - **Structural fix design:** Dispose prior `fighterScope`/`graphScope` at top of `mount()`; clear `this.lastFrame = null` in `FightScene.dispose()`; return `usedBitmapUpload: boolean` from `uploadOwnedImageTexture` (`fight_scene_layers.ts`) and only call `releaseVfxImage(url)` when `uploaded.usedBitmapUpload === true`; remove unused `aNodeGlyph`/`vGlyph` attribute/varying from `node_mesh.ts`.
- **Writable Files (`7B`):** `v2/apps/web/src/render/fight/fight_scene.ts`, `v2/apps/web/src/render/fight/fight_scene_layers.ts`, `v2/apps/web/src/render/dao_do/dao_scene.ts`, `v2/apps/web/src/render/dao_do/node_mesh.ts`

---

## 5. Sub-Lane `8A` — Web Shell, Client Transport, Theme, L10n, HUD, Input, Overlays, Settings & Tooltips (18 RCs: `0 P0 · 11 P1 · 6 P2 · 1 P3`)

### `RC15-8A-P1-01` [P1] `[REGRESSION]` `<main data-theme="rosewood">` resets `--ttd-ui-scale: 1`, freezing the entire main HUD at 100% scale (+ 11 shell chrome hardcoded `px` fonts)
- **Merged Raw IDs:** `R8_N17-P1-01`, `R8_N17-P3-03`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 (`RC8A-P2-22`) defined `--ttd-ui-scale: 1;` and `--ttd-text-*: calc(... * var(--ttd-ui-scale, 1));` inside the `[data-theme="rosewood"]` selector (`rosewood.css:51,203-216`), while `applyDisplayPrefsToDocument()` wrote `--ttd-ui-scale` onto `document.documentElement` (`<html>`). Because `<main className="ttd-shell" data-theme="rosewood">` (`App.tsx:418`) re-matches `[data-theme="rosewood"]`, CSS cascade resets `--ttd-ui-scale` to `1` and recomputes all `--ttd-text-*` at `1×` for the entire main HUD subtree! Additionally, 11 primary chrome font-sizes in `rosewood_kit.css`, `WindowIconRail.tsx`, `ProvinceLedgerPanel.tsx`, and `OutlinerPanel.tsx` used hardcoded `px` values.
  - **Sibling sweep:** Swept ALL `theme/*.css` and `ui/**/*.ts*` files — discovered **254 hardcoded numeric `fontSize`/`font-size: Npx` sites across 32 files (90 `< 11px`)**! Partitioned cleanly with ZERO file overlap: `8A` owns the 11 shell/kit sites + `rosewood.css`, `7A` owns `MapBottomBar.tsx:266` (`RC15-7A-P2-02`), `8B` owns `character/*` & `dao_do/*` (`RC15-8B-P3-01`), and `8C` owns `market/*`, `sect/*`, `wiki/*`, `rankings` (`RC15-8C-P3-01`).
  - **Structural fix design:**
    1. Move `--ttd-ui-scale: 1;` out of `[data-theme="rosewood"]` onto `:root` (or `html`) in `rosewood.css` AND compute `--ttd-text-*` on `:root` so `<main data-theme="rosewood">` inherits the inline `--ttd-ui-scale` from `<html>` without shadowing it!
    2. Replace all 11 hardcoded `px` font sizes in `rosewood_kit.css` (`L97,187,255,310,327,384`), `WindowIconRail.tsx` (`L304,355`), `ProvinceLedgerPanel.tsx` (`L99,189`), and `OutlinerPanel.tsx` (`L128`) with the corresponding `var(--ttd-text-*)` tokens.
- **Writable Files (`8A`):** `v2/apps/web/src/theme/rosewood.css`, `v2/apps/web/src/theme/rosewood_kit.css`, `v2/apps/web/src/ui/shell/WindowIconRail.tsx`, `v2/apps/web/src/ui/hud/ProvinceLedgerPanel.tsx`, `v2/apps/web/src/ui/outliner/OutlinerPanel.tsx`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8a_settings_hotkeys.test.ts`):**
  1. Parse `rosewood.css` and assert `[data-theme="rosewood"]` does NOT declare `--ttd-ui-scale:` (only `:root` declares the default).
  2. Set `document.documentElement.style.setProperty("--ttd-ui-scale", "1.5")` with `<main data-theme="rosewood">` mounted -> assert `--ttd-ui-scale` inherited on `<main>` is `"1.5"` and computed `--ttd-text-body` scales by `1.5×`.
  3. Assert 0 hardcoded `px` `font-size` literals remain in `rosewood_kit.css`, `WindowIconRail.tsx`, `ProvinceLedgerPanel.tsx`, `OutlinerPanel.tsx`.

### `RC15-8A-P1-02` [P1] `[REGRESSION]` Settings persistence & display-prefs failure family (`applyDisplayPrefsToDocument` scale reset, Desktop IPC clobber, boot race, Web OS locale loss, slider snap-back & IPC flood)
- **Merged Raw IDs:** `R8_N18-P1-01`, `R8_H18-P1-01`, `C04-03`, `R8_N18-P1-02`, `R8_H18-P1-02`, `R8_N17-P2-02`, `R8_H17-P2-02`, `R8_H17-P2-04`, `C04-11`, `R8_N18-P2-01`, `R8_H18-P2-02`, `R8_H18-P3-03`, `R8_H18-P3-04` *(+ mirrors `C04-05` default `"fullscreen"` under `IC-W15-M4-07`)*
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added display preferences (`ui_scale`, `window_mode`) and Desktop IPC `readSettings`/`writeSettings` across `settings_helpers.ts`, `SettingsModal.tsx`, `use_world_session.ts`, and `session_mutation_queue.ts` with 7 compounding flaws:
    1. `applyDisplayPrefsToDocument({ window_mode })` (`settings_helpers.ts:280`) omitted `if (prefs.ui_scale !== undefined)`, calling `clampUiScale(undefined) -> 100` and snapping `--ttd-ui-scale` back to `1` (`R8_N18-P1-01`, `R8_H18-P1-01`, `C04-03`).
    2. `replayPersistedSettingsToClient` read Desktop IPC `settings.json` without mirroring into `localStorage` (and ran outside `mutationQueue`, racing early user edits), while `SettingsModal` and `use_world_session.patchSettings` hydrated and merged writes strictly against `loadPersistedSettingsSync()` (`localStorage`-only), wiping Desktop `settings.json` fields (`R8_N18-P1-02`, `R8_H18-P1-02`, `R8_N17-P2-02`, `R8_H17-P2-02`, `R8_H17-P2-04`).
    3. Changing only `ui_scale`/`window_mode` on Web saved a partial payload lacking `locale`; next load saw `found: true`, skipped `detectOsLocale`, and fell back to `"en"` (`C04-11`).
    4. `SettingsModal.tsx:142-154` cleared `draftValues` and overwrote `audioEngine` with stale pre-refetch `settings` the instant `busy` flipped `true -> false` (`R8_N18-P2-01`); `slider-ui-scale` called `savePersistedSettings` on every `onChange` tick instead of commit (`R8_H18-P2-02`); `tooltip_depth_max` reconciliation compared unclamped values (`R8_H18-P3-03`); `Reset to Defaults` omitted immediate `setBusVolumePct` (`R8_H18-P3-04`).
    5. `DEFAULT_DISPLAY_PREFS.window_mode` defaulted to `"windowed"` instead of v1 `"fullscreen"` (`IC-W15-M4-07`).
  - **Sibling sweep:** Checked `GameMenuAudioStrip.tsx` (also persisted settings via wrong path — tracked in `RC15-8A-P1-03`) and `MusicPlayerWidget.tsx` (calls `onPatchSettings` -> `useWorldSession.patchSettings`, fixed automatically here!).
  - **Structural fix design:**
    1. In `settings_helpers.ts`: guard `if (prefs.ui_scale !== undefined)` in `applyDisplayPrefsToDocument`; default `DEFAULT_DISPLAY_PREFS.window_mode = "fullscreen"` (`IC-W15-M4-07`); maintain an in-memory authoritative cache `lastLoadedPersisted` populated by `loadPersistedSettings()` AND mirrored to `localStorage` on load; export `patchPersistedSettings(delta)` that merges `delta` over `lastLoadedPersisted` (never wiping unmentioned keys); in `buildSettingsReplayPatch`, fall back to `detectOsLocale(osLang)` whenever `d.locale === undefined` (not only when `!loaded.found`).
    2. In `use_world_session.ts` & `session_mutation_queue.ts`: pause `mutationQueueRef` during initial `ensureSharedGameDataLoaded()` + `replayPersistedSettingsToClient()` (matching reconnect) and use `patchPersistedSettings(...)` inside `patchSettings`.
    3. In `SettingsModal.tsx` *(575 LOC — keep edits lean `<= 15` net lines)*: hydrate `uiScale`/`windowMode` via async `loadPersistedSettings()` on open; commit `slider-ui-scale` persistence on `onPointerUp`/`onKeyUp`/`onBlur` (preview CSS live on `onChange`); clear `draftValues` only when `settings` object reference actually updates (or matches committed values), not prematurely on `busy: true -> false`; clamp `tooltip_depth_max` consistently; apply all 5 `setBusVolumePct` immediately on `Reset to Defaults`.
- **Writable Files (`8A`):** `v2/apps/web/src/ui/settings/settings_helpers.ts`, `v2/apps/web/src/ui/settings/SettingsModal.tsx`, `v2/apps/web/src/ui/hud/use_world_session.ts`, `v2/apps/web/src/ui/hud/session_mutation_queue.ts`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8a_settings_hotkeys.test.ts`):**
  1. Set `--ttd-ui-scale` to `1.35`, call `applyDisplayPrefsToDocument({ window_mode: "borderless" })` -> assert `--ttd-ui-scale` stays `"1.35"`.
  2. Mock `window.ttdDesktop.readSettings` returning `{ locale: "vi", ui_scale: 130, window_mode: "fullscreen", audio_master: 60 }` with empty `localStorage` -> load & patch `{ ui_scale: 120 }` -> assert `writeSettings` preserves `locale: "vi"`, `window_mode: "fullscreen"`, `audio_master: 60`.
  3. Web `localStorage` contains only `{ ui_scale: 125 }` with `osLang = "vi-VN"` -> `buildSettingsReplayPatch` returns `locale: "vi"` (not `null` / `"en"`).
  4. Verify `DEFAULT_DISPLAY_PREFS.window_mode === "fullscreen"` and `SettingsModal` slider commit does not snap back on `busy: true -> false` before updated `settings` prop arrives.

### `RC15-8A-P1-03` [P1] `[PRE-EXISTING / REGRESSION]` `GameMenuAudioStrip` never persists audio changes & clears `pendingPatchRef` before IPC settles
- **Merged Raw IDs:** `R8_N18-P1-03`, `R8_H18-P1-03`, `R8_H18-P2-05`
- **Root-Cause Diagnosis:**
  - **Why it happened:** `GameMenuAudioStrip.tsx:65` dispatched `Command::UpdateSettings` via `dispatchWindowCommand` (`window_runtime.ts:360-365`) instead of `useWorldSession.patchSettings`, completely bypassing `savePersistedSettings(...)`. Additionally, clearing `pendingPatchRef.current = null` synchronously before the IPC resolved allowed intermediate re-renders carrying the old `settings` prop to snap sliders back, and the unmount `flushPending` effect closed over the initial `lang`.
  - **Sibling sweep:** Checked all callers of `kind: "update_settings"` across `v2/apps/web/src` — `use_world_session.ts` and `GameMenuAudioStrip.tsx` are the only two; intercepting `update_settings` centrally inside `window_runtime.ts` (or routing `GameMenuAudioStrip` to `patchSettings` + `patchPersistedSettings`) closes the entire class permanently.
  - **Structural fix design:**
    1. In `window_runtime.ts` *(587 LOC — tiny 5-line addition)*: when `dispatchWindowCommand` succeeds on `command.kind === "update_settings"`, call `void patchPersistedSettings(parsed.kind === "settings" ? parsed : command.settings)` so EVERY caller persists automatically.
    2. In `GameMenuAudioStrip.tsx`: track an `inFlightCountRef` / `lastSentSeqRef` so `useEffect([settings])` does not overwrite local draft state while a command is in flight, and store `langRef.current = lang` for unmount flush.
- **Writable Files (`8A`):** `v2/apps/web/src/ui/overlays/GameMenuAudioStrip.tsx`, `v2/apps/web/src/ui/components/window_runtime.ts`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8a_settings_hotkeys.test.ts`):**
  1. Dispatch `update_settings` (`{ audio_mute: true, audio_master: 40 }`) via `GameMenuAudioStrip` / `dispatchWindowCommand` -> assert `savePersistedSettings` / `localStorage` receives `{ audio_mute: true, audio_master: 40 }`.
  2. Re-render `GameMenuAudioStrip` with stale pre-patch `settings` while IPC promise is unresolved -> assert local mute/slider state remains at the user's draft value until IPC resolves.

### `RC15-8A-P1-04` [P1] `[REGRESSION]` Coalesced `updateFrontend` drains against stale `summaryFrontendRef` and drops user reverts to baseline
- **Merged Raw IDs:** `R8_N17-P1-02`, `R8_H17-P2-06`, `R8_H17-P2-03`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added `SessionMutationQueue.setOnIdle` (`session_mutation_queue.ts:177-181`) and `mergeFrontendPatch` (`session_ops.ts:54-112`). Because `pump()` fires `onIdle` in `.finally()` synchronously *before* React commits `bumpRevision()` and `useView` refetches `world_summary`, `summaryFrontendRef.current` is **guaranteed stale** (`F0`), causing `resolveDrainedFrontendBlock` to overwrite Call 1's committed change (`F1`) with `F0` (100% deterministic clobber!). Separately, diffing `incoming !== baseline` cannot distinguish "field untouched" from "user explicitly reverted field back to `baseline`".
  - **Sibling sweep:** Checked `pendingSettingsRef` (`coalescePendingSettings`) — settings patches already use explicit `null` for untouched fields, so settings do not suffer from baseline-revert ambiguity; only `FrontendBlock` lacked per-field dirty tracking.
  - **Structural fix design:**
    1. Maintain `committedFrontendRef` in `use_world_session.ts`: update `committedFrontendRef.current = effectiveNext` immediately on successful `update_frontend` ack (and sync from `summary.frontend` only when `summaryRevision >= lastFrontendWriteRevision`).
    2. In `session_ops.ts` / `session_mutation_queue.ts`, track an explicit `dirtyKeys: Set<keyof FrontendBlock>` (including nested `map_traveler_filter` keys) on `PendingFrontendEntry` (recording every key where `next[k] !== currentVisibleBase[k]`, and merging `dirtyKeys` across coalesced calls so explicit reverts back to `baseline` remain marked dirty and overwrite `prev`!).
    3. When draining after a `postCommand` that may have mutated `FrontendBlock` server-side, await the next `world_summary` revision (or fetch `world_summary` before merging `dirtyKeys` onto fresh server state).
- **Writable Files (`8A`):** `v2/apps/web/src/ui/hud/use_world_session.ts`, `v2/apps/web/src/ui/hud/session_mutation_queue.ts`, `v2/apps/web/src/ui/shell/session_ops.ts`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8a_shell_overlays.test.ts`):**
  1. Call 1 mutates `observer_map_lens: "qi_density"` while Call 2 (in flight) mutates `observer_last_run_speed: "4x"` from stale `F0` -> assert Call 2 transmits `{ observer_map_lens: "qi_density", observer_last_run_speed: "4x" }` (zero clobber!).
  2. While busy at `lens: "sect_realms"`, queue `"qi_density"` then revert to `"sect_realms"` -> assert drained payload sends `observer_map_lens: "sect_realms"`.

### `RC15-8A-P1-05` [P1] `[REGRESSION]` `electron_client.ts` handshake races replace live `MessagePort` with closed port & close valid `!restarted` rebind frames
- **Merged Raw IDs:** `R8_N17-P1-03`, `R8_N17-P1-04`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added `pendingConnectRestartPort` (`electron_client.ts:131-182, 485-492`) without monotonic delivery ordering relative to `requestSimPort("sim-k")` — so an older buffered `restarted: true` port (`port_A`, remote-closed when main brokers `"sim-k"`) unconditionally closed the freshly delivered live `port_B`! Simultaneously, both `!restarted` branches in `handleSharedSimPortMessage` (`L156-158, L185-189`) closed unmatched ports without checking `activeRebindListeners > 0`, making `ElectronGameClient.onPortRebind`'s `!restarted` rebind path dead code.
  - **Sibling sweep:** Checked `wasm_client.ts` (single worker, no `MessagePort` broker) and `port_protocol.ts` (clean) — race is strictly in `electron_client.ts`.
  - **Structural fix design:**
    1. Assign a monotonic `arrivalSeq` to every incoming `ttd:sim-port` message and record the `matchedArrivalSeq` of the `"sim-k"` handshake port AND track `latestIssuedNonceSeq`.
    2. Ignore/close stale nonce frames whose `nonceSeq < latestIssuedNonceSeq`. Only adopt `pendingConnectRestartPort` at `connect()` completion if `buffered.arrivalSeq > matchedArrivalSeq` (i.e., the restart genuinely occurred **after** the `"sim-k"` port arrived, never before!).
    3. In both `!restarted` branches of `handleSharedSimPortMessage`, when `activeRebindListeners > 0` and no waiter matched, return without adding to `claimedHandshakePorts` or calling `transferred.close()` so `ElectronGameClient.onPortRebind` can adopt it.
- **Writable Files (`8A`):** `v2/apps/web/src/client/electron_client.ts` *(584 LOC — surgical `<= 15` net-line fix)*
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8a_shell_overlays.test.ts`):**
  1. Deliver stale `restarted: true` `port_A` BEFORE `"sim-k"` `port_B` resolves -> assert `connect()` keeps `port_B` open and closes `port_A` (never vice versa).
  2. Deliver `restarted: true` `port_C` AFTER `"sim-k"` `port_B` arrives (before `connect()` installs listener) -> assert `connect()` adopts `port_C` and closes `port_B`.
  3. With an active connected client (`activeRebindListeners === 1`), deliver an unsolicited `{ restarted: false }` `port_D` -> assert `handleSharedSimPortMessage` does NOT close `port_D` and `onPortRebind` adopts it.

### `RC15-8A-P1-06` [P1] `[REGRESSION]` Electron crash-restart (`worldRestored: false`) resumes stale queued mutations onto empty world & leaves `SettingsView` stale
- **Merged Raw IDs:** `R8_N17-P1-07`, `R8_H17-P1-01`
- **Root-Cause Diagnosis:**
  - **Why it happened:** `SessionMutationQueue` (`session_mutation_queue.ts:102-115`) lacked a `clear()`/`discardPending()` method, so on `restarted && !worldRestored`, `.finally()` resumed pre-crash queued `advanceSeason`/`postCommand` mutations onto the empty lost world (overwriting the `"World lost"` error banner). Separately, `deps.setReconnecting(true)` didn't block `useView("settings")` from fetching factory defaults *before* `replayPersistedSettings()` ran, and the `worldRestored === false` branch (`L301-315`) returned without calling `deps.bumpRevision()`, leaving `SettingsView` permanently stuck on factory defaults.
  - **Sibling sweep:** Checked `worldRestored === true` branch (`L290-300`) — calls `deps.bumpRevision()`, so it refreshes `SettingsView`, but still benefits from discarding pre-crash unexecuted world mutations if world state rolled back to an earlier autosave.
  - **Structural fix design:**
    1. Add `clear(reason?: string): void` on `SessionMutationQueue` (resolving/rejecting queued waiters cleanly without invoking their `run()` bodies).
    2. In `attachElectronClientHandlers` (`session_mutation_queue.ts:271-338`): when `info?.restarted`, call `deps.mutationQueue.clear("sim_restarted")` and clear `pendingFrontendRef` immediately; call `deps.bumpRevision()` unconditionally AFTER `replayPersistedSettings()` completes on BOTH `worldRestored: true` and `worldRestored: false` (and keep `busy` / reconnect guard active until replay finishes).
- **Writable Files (`8A`):** `v2/apps/web/src/ui/hud/session_mutation_queue.ts`, `v2/apps/web/src/ui/hud/use_world_session.ts`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8a_shell_overlays.test.ts`):**
  1. Queue a pending `advanceSeason` mutation, trigger `{ restarted: true, worldRestored: false }` -> assert the queued mutation NEVER executes, `"World lost"` banner stays intact, and `bumpRevision()` fires AFTER `replayPersistedSettings()` resolves.

### `RC15-8A-P1-07` [P1] `[REGRESSION]` Broken z-index ladder: HUD top stack (`z: 42`) paints over `WindowHost` side drawer (`z: 40`) and modal `MapLensPopover` (`z: 42`)
- **Merged Raw IDs:** `R8_N17-P1-05`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 moved the unified top HUD stack (`HudOverlaysMount.tsx:404`) onto `--ttd-z-hud-stack: 42`, placing it ABOVE `WindowHost` drawer (`ShellWindowHosts.tsx:110`, `zIndex: 40`) and EQUAL to earlier-DOM modal `MapLensPopover` (`zIndex: var(--ttd-z-hud-stack, 45)` -> `42`). Meanwhile `AlertRow.tsx:299` (`50`) and `ObserverHudSuite.tsx:113` (`50`) were trapped inside the `42` stacking context.
  - **Sibling sweep:** Audited ALL numeric `zIndex` values across `ui/**` and `audio/**`: `MapFloatingLabels: 6`, `ProvinceLedgerPanel: 19`, `MapBottomBar: 22`, `PlayerPortraitDock: 24`, `TurnControls: 25`, `OutlinerPanel: 26`, `WindowIconRail: 28`, `DevStrip: 29`, `TopHudBar: 30`, `HudOverlaysMount` top stack -> **`34`**, `WindowHost drawer: 40`, `MapLensPopover: 44`, `FullScreenHost: 45`, `MusicPlayerWidget popover: 48`, `Toast: 62`..`Tooltip: 90+` (`IC-W15-M4-INT-02`).
  - **Structural fix design:** Update `rosewood.css` (`--ttd-z-hud-stack: 34`, `--ttd-z-drawer: 40`, `--ttd-z-map-lens: 44`, `--ttd-z-fullscreen: 45`, `--ttd-z-music-popover: 48`); wire `ShellWindowHosts.tsx` drawer to `var(--ttd-z-drawer, 40)` and `FULLSCREEN_STYLE` to `var(--ttd-z-fullscreen, 45)`; keep `HudOverlaysMount.tsx` top stack at `var(--ttd-z-hud-stack, 34)` (strictly above `TopHudBar: 30` and strictly below `WindowHost drawer: 40`!). Normalize `AlertRow.tsx:299` and `ObserverHudSuite.tsx:113` local child z-indices cleanly inside the stack.
- **Writable Files (`8A`):** `v2/apps/web/src/theme/rosewood.css`, `v2/apps/web/src/ui/overlays/HudOverlaysMount.tsx`, `v2/apps/web/src/ui/hud/AlertRow.tsx`, `v2/apps/web/src/ui/hud/ObserverHudSuite.tsx`, `v2/apps/web/src/ui/shell/ShellWindowHosts.tsx`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8a_shell_overlays.test.ts`):**
  1. Parse `rosewood.css` + `ShellWindowHosts.tsx` + `MapLensPopover.tsx` + `MusicPlayerWidget.tsx` -> assert strict monotonic inequality `TopHudBar (30) < hud-stack (34) < drawer (40) < map-lens (44) < fullscreen (45) < music-popover (48) < toast (62) < ... < settings (88) < tooltip (90)`.

### `RC15-8A-P1-08` [P1] `[REGRESSION / PRE-EXISTING]` Keyboard `Escape` & IME arbitration (`buildHigherSurfaceSelector`, FIFO capture popovers, `UncontrolledTextInput` IME commit, modal raw `<input>` blur-first)
- **Merged Raw IDs:** `R8_N17-P1-06`, `R8_N17-P1-08`, `R8_N17-P2-01`, `R8_H17-P3-08`
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) `buildHigherSurfaceSelector()` (`input_guards.ts:93-102`) omitted `[data-testid="window-host-drawer"]`, `[data-testid="season-pause-banner"]`, and `[data-testid="season-pause-banner-pill"]`, letting 4 capture-phase background popovers (`WindowIconRail`, `AlertRow`, `ObserverClockBar`, `ObserverWatchlistPopover`) steal `Escape` from an active drawer or `SeasonPauseBanner` AND dismiss FIFO instead of LIFO/z-order; (2) `UncontrolledTextInput.tsx:163` took the `composingRef.current` branch without setting `skipNextBlurCommitRef.current = true` and called `handleEscapeBlurFirst` (which blurred and fired `onCommit` with uncommitted IME preedit text when `isComposing === false` right before `compositionend`), and `skipNextBlurCommitRef` wasn't reset on `onFocus`/`onInput` (`R8_H17-P3-08`); (3) `useShellHotkeys.ts:194-228` ran `routeEsc` before `handleEscapeBlurFirst`, so `Escape` inside raw modal `<input>` (`SettingsModal.tsx:511`) closed the modal without blurring first (`R8_N17-P2-01`).
  - **Sibling sweep:** Swept ALL `addEventListener("keydown")` files across `ui/**` (16 files) — confirmed those 4 popovers are the ONLY capture-phase `Escape` listeners; checked all raw `<input>`/`<textarea>` inside modals (`SettingsModal`, `GameMenuOverlay`, `GodModeDrawer`) — fixed globally by running `handleEscapeBlurFirst(ev)` in `useShellHotkeys` BEFORE `routeEsc`!
  - **Structural fix design:**
    1. In `input_guards.ts`: add `[data-testid="window-host-drawer"]`, `[data-testid="season-pause-banner"]`, and `[data-testid="season-pause-banner-pill"]` to `buildHigherSurfaceSelector()`, and provide a tiny LIFO popover-Escape registry (`registerHudPopoverEsc(id, zRank, close)`) so higher-z / most-recently-opened popovers close first!
    2. Wire `WindowIconRail.tsx`, `AlertRow.tsx`, and `ObserverHudSuite.tsx` onto `registerHudPopoverEsc(...)` (removing competing capture-phase `window` listeners).
    3. In `UncontrolledTextInput.tsx`: in the `composingRef.current || isImeComposingEvent(...)` branch, call `ev.preventDefault(); ev.stopPropagation(); composingRef.current = false;` WITHOUT calling `target.blur()` (preserving focus during composition cancel!) and never firing `onCommit`; clear `skipNextBlurCommitRef.current = false` inside `onFocus` and `onInput`.
    4. In `use_shell_hotkeys.ts`: run `if (handleEscapeBlurFirst(ev)) { ev.preventDefault(); return; }` BEFORE `routeEsc(...)` so raw `<input>`/`<textarea>` elements inside modals blur on first `Escape` and close the modal on second `Escape`.
- **Writable Files (`8A`):** `v2/apps/web/src/ui/input/input_guards.ts`, `v2/apps/web/src/ui/input/UncontrolledTextInput.tsx`, `v2/apps/web/src/ui/hud/use_shell_hotkeys.ts`, `v2/apps/web/src/ui/shell/WindowIconRail.tsx`, `v2/apps/web/src/ui/hud/AlertRow.tsx`, `v2/apps/web/src/ui/hud/ObserverHudSuite.tsx`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8a_settings_hotkeys.test.ts`):**
  1. Open `WindowIconRail` "More..." AND `[data-testid="window-host-drawer"]` -> press `Escape` -> assert drawer closes first while "More..." stands down (`isCoveredByHigherSurface() === true`).
  2. Open `WindowIconRail` (`z: 28`) then `ObserverWatchlistPopover` (`z: 34`) -> press `Escape` -> assert `ObserverWatchlistPopover` closes first (LIFO/z-order, not FIFO).
  3. Trigger `compositionstart` on `UncontrolledTextInput`, type preedit text, dispatch `keydown("Escape", { isComposing: false })` -> assert input stays focused and `onCommit` is NOT called.
  4. Focus `<input type="number" data-testid="input-retreat-max-seasons">` inside open `SettingsModal`, press `Escape` once -> assert input blurs and `SettingsModal` remains open; press `Escape` twice -> assert `SettingsModal` closes.

### `RC15-8A-P1-09` [P1] `[REGRESSION]` Observer `RunUntil` cursor breaks on Spring S11 pruning, slices wrong end in fallback, and false-triggers on unanchored regexes
- **Merged Raw IDs:** `R8_N18-P1-04`, `R8_H18-P1-04`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `evaluateRunUntilStop` (`hud_overlays_helpers.ts:261-315`) (1) subtracted `observerData.total_events_count - state.baselineTotalEvents`, which broke every Spring when S11 `prune_old_events` shrank `db.events.len()` (now fixed at the Rust producer by `IC-W15-M4-06(d)` monotonic `next_id - 1`!); (2) sliced `headlines.slice(state.baselineHeadlineCount)` (oldest tail!) instead of newest prefix `headlines.slice(0, headlines.length - state.baselineHeadlineCount)` in fallback mode; (3) used unanchored `/era|...|war/i` regexes matching `"Several"`, `"veteran"`, `"warning"`, `"reward"`; (4) stopped on *any* headline when `watchedNames.length === 0`; and (5) didn't verify `observerData.year * 4 + observerData.season > state.startAbsSeason` against async `observerData` lag (`HudOverlaysMount.tsx:433-448`).
  - **Sibling sweep:** Audited all headline/log matchers in `ui/overlays/hud_overlays_*.ts*` — only `evaluateRunUntilStop` had this pattern.
  - **Structural fix design:**
    1. In `hud_overlays_helpers.ts`: guard `observerAbsSeason = observerData.year * 4 + observerData.season > state.startAbsSeason`; diff new headlines using BOTH monotonic `total_events_count` (`IC-W15-M4-06(d)`) AND `baselineHeadHeadline` anchor (falling back cleanly if `delta <= 0` when `headlines[0] !== baselineHeadHeadline`), and fix the length fallback to `headlines.slice(0, Math.max(0, headlines.length - state.baselineHeadlineCount))`.
    2. Anchor Latin tokens with word boundaries (`/\b(?:era|calamity)\b|kỷ nguyên|纪元|kiếp|大劫/i` and `/\b(?:climax|schism|vendetta|betray\w*|duel|war)\b|cao trào|高潮/i`).
    3. For `next_watched_event`: require `watchedNames.length > 0` (if watchlist is empty, never false-trigger on arbitrary headlines — or notify user before starting).
    4. In `HudOverlaysMount.tsx` *(561 LOC — 5-line edit)*: pass `observerData` abs-season verification cleanly.
- **Writable Files (`8A`):** `v2/apps/web/src/ui/overlays/hud_overlays_helpers.ts`, `v2/apps/web/src/ui/overlays/HudOverlaysMount.tsx`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8a_shell_overlays.test.ts`):**
  1. Verify `"Several veteran cultivators earned a warning reward"` does NOT trigger `next_era` or `next_arc_climax`, while `"A new Era begins"` and `"Sect War erupted"` DO trigger.
  2. Verify newest-first ring fallback slices index `0..delta`, empty `watchedNames` does NOT halt `next_watched_event`, and stale pre-start `observerData` (`absSeason <= startAbsSeason`) never false-triggers.

### `RC15-8A-P1-10` [P1] `[PRE-EXISTING / REGRESSION]` Tooltip lifecycle, layout & staleness defects (`lastDrawerKindRef`, right-edge L2->L0 overlap, stale `pointerHit`, stale async fetch, `#root` observer thrash)
- **Merged Raw IDs:** `R8_N18-P1-05`, `R8_N18-P2-05`, `R8_H18-P2-04`, `R8_H18-P2-03`, `R8_H18-P2-07`, `R8_N17-P2-05`, `R8_H17-P3-01`, `R8_H17-P3-04`, `R8_N18-P3-05`, `R8_H18-P3-09`, `R8_H18-P3-10`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Multiple pre-existing & Wave 14 tooltip-pipeline flaws interacted across 6 files:
    1. `TooltipLayer.tsx:255` only refreshed `lastDrawerKindRef.current = readKind()` when `=== null`, so closing a tooltip -> switching/closing a drawer -> opening a new tooltip left the stale drawer kind in `lastDrawerKindRef`, slamming the new tooltip shut on the very next `#root` DOM mutation (`R8_N18-P1-05`)!
    2. Observing `#root` with `{ childList: true, subtree: true }` ran `document.querySelector` on every toast/HUD tick across 3 mounted `TooltipLayer` instances (`R8_H18-P2-07`); `measuredHeights` never cleared on `!isOpen` (`R8_H18-P3-09`); `<article onMouseDown>` locked cards when clicking inner `×`/`Wiki`/`.ttd-tooltip-link` buttons (`R8_N18-P3-05`).
    3. `tooltip_layout.ts:149-151` applied `CASCADE_STEP_Y` only when flipping left (`leftX`), so on `vw >= 1450` near the right edge, L1 flipped left and L2 bounced back right onto the EXACT `(left, top)` of L0 (`R8_N18-P2-05`, `R8_H18-P2-04`).
    4. `WindowTooltipPortal.tsx` (`R8_H18-P2-03`, `R8_H18-P3-10`) and `App.tsx:462` (`onLeavePin`, `R8_H17-P3-04`) left `pointerHit.level >= 0` stale when cards unmounted via `Esc`/`×`/`Wiki`/`closeAll` and lacked `worldResetEpoch` guard in `loadAndUpdate`.
    5. `session_mutation_queue.ts:369,379` (`R8_N17-P2-05`) wrote stale pre-revision/pre-locale tooltip responses back into the cleared cache and invoked stale `onResolved()`, and `App.tsx` vs `use_shell_hotkeys.ts` used two separate tooltip request seq refs (`R8_H17-P3-01`).
  - **Sibling sweep:** Checked all 3 `TooltipLayer` mount points (`App.tsx`, `WindowTooltipPortal.tsx`, `DaoDoScreen.tsx`) — fixing `TooltipLayer.tsx` + `tooltip_layout.ts` + `WindowTooltipPortal.tsx` covers all 3.
  - **Structural fix design:**
    1. In `TooltipLayer.tsx`: ALWAYS snapshot `lastDrawerKindRef.current = readKind()` unconditionally when `isOpen` transitions `false -> true` (removing the broken `if (... === null)` guard!), clear `measuredHeights` when `!isOpen`, observe ONLY direct children of `#root` / `[data-testid="window-host-drawer"]` (`attributes: true, attributeFilter: ["data-window-kind"], childList: true, subtree: false` — zero perf thrash!), and ignore `mousedown` inside `<article>` when `(ev.target as Element)?.closest("button, a")` is truthy.
    2. In `tooltip_layout.ts`: pass accumulated `placedRects` (or check `index >= 2` grandparent X overlap) in `computeCardPosition`, cascading downward by `CASCADE_STEP_Y` whenever `rightX` or `leftX` overlaps an ancestor card horizontally.
    3. In `WindowTooltipPortal.tsx`: reset `pointerHit = { level: -1, ... }` inside `closeAllWindowTooltips`, `closeWindowTooltipTop`, and whenever `chain.isOpen()` drops to `false`; capture `worldResetEpoch` before `fetchTooltip` in `loadAndUpdate` and drop stale resolutions.
    4. In `session_mutation_queue.ts:369,379`: verify `inFlight.get(cacheKey) === promise` before `storeBounded` and before `onResolved?.()`.
    5. In `App.tsx` & `use_shell_hotkeys.ts`: share a single `tooltipReqSeqRef` across map clicks, ledger clicks, and `Q`/`F2` hotkeys; guard `onLeavePin` with `if (pointerHitRef.current.level < 0)` and reset `pointerHitRef` on tooltip close.
- **Writable Files (`8A`):** `v2/apps/web/src/ui/tooltip/TooltipLayer.tsx`, `v2/apps/web/src/ui/tooltip/tooltip_layout.ts`, `v2/apps/web/src/ui/components/WindowTooltipPortal.tsx`, `v2/apps/web/src/ui/hud/session_mutation_queue.ts`, `v2/apps/web/src/App.tsx`, `v2/apps/web/src/ui/hud/use_shell_hotkeys.ts`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8a_shell_overlays.test.ts`):**
  1. `TooltipLayer`: open/close tooltip with `data-window-kind="character"` -> switch drawer to `"sect"` -> open new tooltip -> mutate DOM inside `#root` -> assert new tooltip stays open!
  2. `computeCardPosition`: at `vw = 1920`, anchor `(1500, 200)` -> assert Level 2 `top >= Level 0 top + CASCADE_STEP_Y` (zero pixel-for-pixel overlap onto L0).
  3. `fetchTooltipWithDedup`: start fetch at `rev=1`, clear `inFlight` + `cache` on revision bump, resolve old promise -> assert `cache.size === 0` and `onResolved` is NOT called.
  4. `WindowTooltipPortal`: hover card `0`, call `closeAllWindowTooltips()` -> assert `pointerHit.level === -1`.

### `RC15-8A-P1-11` [P1] `[PRE-EXISTING]` Expose v1 Places & Discovery actions (`search`, `corroborate_discovery_clue`, `discard_discovery_clue`, `track_set_rumor`) in `PlacesPanelOverlay`
- **Merged Raw IDs:** `C04-01` *(Places/Discovery 8A slice; primary raw ID mapped across `8A`/`8B`/`8C` with zero file overlap)*
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original v2 port omission — live Rust `actions/world_misc.rs:224-227` implements `search`, `corroborate_discovery_clue`, `discard_discovery_clue`, and `track_set_rumor` (v1 `places_panel.gd:390,1398` & `map_screen.gd:2409-2426,4257-4264`), but no v2 UI component ever wired `world_misc_op` for them.
  - **Sibling sweep:** Audited all 11+1 unexposed v1 actions from `C04-01`: 4 belong here in `8A` (`PlacesPanelOverlay`), 6 belong in `8B` (`RC15-8B-P1-08`), and 2 belong in `8C` (`RC15-8C-P2-02`).
  - **Structural fix design:** Extract a dedicated sub-component `v2/apps/web/src/ui/overlays/places_discovery_section.tsx` (keeping `PlacesPanelOverlay.tsx` well below 600 LOC from 559!) mounted inside `PlacesPanelOverlay.tsx` that exposes: (1) `Search Wilds` (`world_misc_op`, `op: "search"` when at a non-city/searchable place or wilds), (2) `Track Set Rumor` (`op: "track_set_rumor"` with selectable set/target), and (3) active Discovery Clue cards with `Corroborate` (`op: "corroborate_discovery_clue"`) and `Discard` (`op: "discard_discovery_clue"`), routing errors through `formatUserCommandError`.
- **Writable Files (`8A`):** `v2/apps/web/src/ui/overlays/PlacesPanelOverlay.tsx`, `v2/apps/web/src/ui/overlays/places_discovery_section.tsx` *(new)*
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8a_shell_overlays.test.ts`):**
  1. Render `PlacesDiscoverySection` and verify clicking `Search`, `Corroborate`, `Discard`, and `Track Rumor` dispatches exact `world_misc_op` commands (`op: "search"`, `"corroborate_discovery_clue"`, `"discard_discovery_clue"`, `"track_set_rumor"`).

### `RC15-8A-P2-01` [P2] `[REGRESSION / PRE-EXISTING]` Web save-slot safety, OPFS autosave ring & `GameMenuOverlay` correctness
- **Merged Raw IDs:** `C04-04`, `C04-06`, `R8_N18-P2-03`, `R8_N18-P2-04`, `R8_H18-P2-06`, `R8_N18-P3-04`, `R8_N18-P3-06`, `R8_H18-P3-01`, `R8_H18-P3-05`
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) `game_menu_storage.ts:255-268` overwrote `${slotId}.ttd2.b64` in place and then called `dir.removeEntry(...)` if the metadata write failed, destroying a good existing save when storage filled up (`C04-04`); (2) `wasm_worker.ts` / Web session never wrote periodic (every 4 seasons) or `pagehide` autosaves to OPFS (`C04-06`, ADR-0011:174); (3) `GameMenuOverlay.tsx` omitted `delete_save_slot` rollback when `!writeRes.ok` (leaving phantom Rust `slot_registry` rows, `R8_N18-P2-03`), treated `worldQuery.loading && worldQuery.data === null` as `!hasWorld` (opening `title_new_game` on Resume and bypassing Load confirmation, `R8_N18-P2-04`), read `MEMORY_SLOT_STORE.keys()` in Desktop mode and lost numeric sort for `>= 10` slots (`R8_N18-P3-04`), and omitted `playUiCue("refusal")` on Retire error (`R8_H18-P3-05`); (4) `deleteOpfsSlot` swallowed non-`NotFoundError` errors (`R8_H18-P2-06`), `writeOpfsSlot` left stale `localStorage` payload on OPFS success (`R8_H18-P3-01`), and `isAutosaveSlotId` missed non-numeric `autosave_*` suffixes (`R8_N18-P3-06`).
  - **Sibling sweep:** Checked Desktop `save-slots.ts` (already uses atomic temp-write + rename and `autosave_*` prefix check); Web storage now achieves full parity.
  - **Structural fix design:**
    1. In `game_menu_storage.ts`: write payload & metadata to temporary staged names or keep old bytes in memory before overwriting so a failed metadata write restores the prior payload (never deleting the prior save!); clean stale `localStorage` key when OPFS write succeeds; propagate non-`NotFoundError` errors in `deleteOpfsSlot`; widen `isAutosaveSlotId` to `/^autosave(?:_[a-z0-9_-]+)?$/i`.
    2. In `use_world_session.ts` & `wasm_worker.ts`: on non-Desktop Web transport, trigger a rolling OPFS autosave (`autosave_1..3`) every 4 seasons after `advanceSeason` (and best-effort on `pagehide` when dirty).
    3. In `GameMenuOverlay.tsx` *(582 LOC — keep net change `<= 10` lines)*: roll back via `delete_save_slot` when `!writeRes.ok`; gate `handleResumeOrClose` and `hasActiveWorld` on `worldQuery.data !== null ? hasWorld : sharedWorldLoaded` (never opening `title_new_game` while loading!); gate `MEMORY_SLOT_STORE.keys()` behind `!desktopMode`; numerically sort `slotList` via `localeCompare(..., { numeric: true })`; play `"refusal"` cue on Retire error.
- **Writable Files (`8A`):** `v2/apps/web/src/ui/overlays/game_menu_storage.ts`, `v2/apps/web/src/ui/overlays/GameMenuOverlay.tsx`, `v2/apps/web/src/client/wasm_worker.ts`, `v2/apps/web/src/ui/hud/use_world_session.ts`

### `RC15-8A-P2-02` [P2] `[PRE-EXISTING]` Wire missing v1 map/shell hotkeys (`F5`, `F9`, `Ctrl+S`, `Ctrl+L`, `Ctrl+F`, `Space`, `Enter`)
- **Merged Raw IDs:** `C04-07`
- **Root-Cause Diagnosis:**
  - **Why it happened:** `use_shell_hotkeys.ts:349` returned early whenever `ev.ctrlKey || ev.metaKey || ev.altKey`, blocking `Ctrl+S`/`Ctrl+L`/`Ctrl+F`, and omitted handlers for `F5` (Quicksave), `F9` (Quickload), `Space` (pause multi-season run), and `Enter` (end turn on map).
  - **Sibling sweep:** Verified Market, Wiki, and Dao Do already handle `Ctrl+F` locally (`Home` works in `map_input.ts:319`), so shell `Ctrl+F` only fires when no text input/modal/window with its own `Ctrl+F` is focused.
  - **Structural fix design:** In `use_shell_hotkeys.ts` & `App.tsx`: before the modifier early-return, handle `Ctrl+S` / `Ctrl+L` (open `game_menu` focused on save/load), `Ctrl+F` (open `character_finder` when on campaign map with no modal/drawer capturing it), `F5` (quicksave to `quicksave` slot via `save_to_slot` + `writeOpfsSlot` + toast), `F9` (quickload `quicksave` slot with confirmation/toast), `Space` (pause active observer/multi-season run), and `Enter` (trigger next season when on campaign map with no modal/drawer/button/input focused).
- **Writable Files (`8A`):** `v2/apps/web/src/ui/hud/use_shell_hotkeys.ts`, `v2/apps/web/src/App.tsx`

### `RC15-8A-P2-03` [P2] `[REGRESSION]` Client wire/WASM transport parity (`WORLD_REPLACE_MISC_OPS`, tail regex spoofing, `decodeRawPostReplyBytes` metadata)
- **Merged Raw IDs:** `R8_N17-P2-03`, `R8_H17-P2-01`, `R8_N17-P2-07`, `R8_H17-P3-03`, `R8_N17-P3-05`, `R8_H17-P3-02`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 extracted `port_protocol_helpers.ts` and `wasm_worker_helpers.ts`, but (1) `wasm_worker.ts:142` checked only `WORLD_REPLACE_COMMANDS` (omitting `WORLD_REPLACE_MISC_OPS` `"retire_peacefully"` / `"end_playthrough"` handled in Electron `sim-process.js:295`); (2) both `port_protocol_helpers.ts:172` and `wasm_worker_helpers.ts:26` ran unanchored `COMMAND_KIND_PREFIX_RE` / `AFTER_PROP_RE` before end-anchored `COMMAND_KIND_TAIL_RE` on large envelopes, enabling nested JSON strings to spoof `commandKind`; and (3) `decodeRawPostReplyBytes` hardcoded `simHash: "0"`, `rngState: "0"`, and dropped `domainCode`.
  - **Sibling sweep:** Checked `sim-protocol.js` (M3 lane `6`) — already uses `isWorldReplaceCommand`; only WASM worker and client protocol helpers had these gaps.
  - **Structural fix design:**
    1. In `wasm_worker.ts`: use `isWorldReplaceCommand` (checking both `WORLD_REPLACE_COMMANDS` and `cmdKind === "world_misc_op" && WORLD_REPLACE_MISC_OPS.has(miscOp)`) to cancel active multi-step runs.
    2. In `port_protocol_helpers.ts` and `wasm_worker_helpers.ts`: check end-anchored `COMMAND_KIND_TAIL_RE` FIRST on `tail` (and fall back to full `JSON.parse` when head misses `"command":{"kind":...}` on envelopes where unanchored regexes could collide).
    3. In `decodeRawPostReplyBytes`: extract `state_hash`, `rng_state`, and `errObj["domainCode"]` from the already-parsed `parsed` object.
- **Writable Files (`8A`):** `v2/apps/web/src/client/wasm_worker.ts`, `v2/apps/web/src/client/wasm_worker_helpers.ts`, `v2/apps/web/src/client/port_protocol_helpers.ts`

### `RC15-8A-P2-04` [P2] `[REGRESSION / PRE-EXISTING]` Shell navigation & world-reset invariants (async `F1` Wiki re-check, `worldResetNonce` cleanup, `full_screen_host` ownership guards)
- **Merged Raw IDs:** `R8_N17-P2-04`, `R8_H17-P2-05`, `R8_N17-P2-06`, `R8_N17-P3-02`, `R8_H17-P3-09`
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) Post-`7e97463e8` async-race hardening on `F1` Wiki (`use_shell_hotkeys.ts:329-346`, `ShellWindowHosts.tsx:233-252`, `shell_nav_effects.ts:270-289`) omitted post-await modal/Z7/`settingsOpen`/`lensMenuOpen`/`!wasFullVisible && latestFs.visible` re-checks; (2) `App.tsx:123-129` `worldResetNonce` reset omitted clearing tooltips, `tooltipReqSeqRef`, `selectedProv`, `hoverLabel`, `lensMenuOpen`, and `mapHost.resetWorldEffects()`; (3) `full_screen_host.ts:234-280` allowed untagged `set_back_visible` to unlock locked non-succession screens (`fight`/`tribulation`/`auction`), let untagged `visible: false` flip preview `succession` to `postDeathSuccession: true`, and let `clear_post_death` unlock non-succession screens.
  - **Sibling sweep:** Verified single-letter hotkeys (`use_shell_hotkeys.ts:403-415`) already perform the full post-await check; `F1` across all 3 navigation sites was the exact missing sibling.
  - **Structural fix design:**
    1. Share a single `canPushWikiNow(stateRef.current)` post-await validator across `use_shell_hotkeys.ts`, `ShellWindowHosts.tsx`, and `shell_nav_effects.ts` checking `settingsOpen`, `lensMenuOpen`, `modal`/`z7` overlays, `isFullScreenLocked(latestFs)`, and `FULL_SCREEN_F1_LOCKED_KINDS.has(latestFs.active?.kind ?? "")` regardless of `wasFullVisible`.
    2. In `App.tsx` `worldResetNonce` effect: close map & window tooltips, bump `tooltipReqSeqRef`, reset `selectedProv`, `hoverLabel`, `lensMenuOpen`, and invoke `mapHostRef.current?.resetWorldEffects()` (`IC-W15-M4-INT-04`).
    3. In `full_screen_host.ts`: require matching `action.kind === state.active.kind` for `set_back_visible` when `state.active` is locked or `"succession"`, and require `state.active.kind === "succession"` inside `clear_post_death`.
- **Writable Files (`8A`):** `v2/apps/web/src/ui/hud/use_shell_hotkeys.ts`, `v2/apps/web/src/ui/shell/ShellWindowHosts.tsx`, `v2/apps/web/src/ui/shell/shell_nav_effects.ts`, `v2/apps/web/src/ui/shell/full_screen_host.ts`, `v2/apps/web/src/App.tsx`

### `RC15-8A-P2-05` [P2] `[REGRESSION / PRE-EXISTING]` Overlay accessibility & input-ref integrity (`PerkPickerOverlay`, `GodModeDrawer`, `EventDialogueModal`)
- **Merged Raw IDs:** `R8_N18-P2-02`, `R8_N18-P2-06`, `R8_H18-P2-01`, `R8_N18-P3-02`, `R8_H18-P3-06`, `R8_H18-P3-07`, `R8_H18-P3-08`
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) `PerkPickerOverlay.tsx:255-365` failed to reconcile `selectedId` when `offers` changed (deadlocking roving `tabIndex` to `-1` on every card) and nested interactive `<button>Claim Perk</button>` inside `role="radio"` (WAI-ARIA 1.2 violation + breaks Arrow-key nav), while `EventModalSections.tsx:190` used a mismatched testid `perk-claim-btn-*`; (2) `GodModeDrawer.tsx:291-332,444-458` wrapped `<button>Pick</button>` before `<UncontrolledTextInput>` inside `<label>` (hijacking label clicks) and only cleared `targetInputRef.current.value` on tab switch, omitting `secondaryInputRef`, `amountInputRef`, and `textInputRef`; (3) `EventDialogueModal.tsx:200-236,283-292` lacked a synchronous `busyRef` guard and `[lang, onClose, query]` deps on `1-9` choice hotkeys, and clipped fallback square icon `win_character.png` inside `borderRadius: "50%"`.
  - **Sibling sweep:** Checked `TitleNewGameModal`, `SettingsModal`, `GameMenuOverlay`, `PlacesPanelOverlay` — no other `<label>` wraps a `<button>` ahead of `<input>`, and no other `role="radio"` nests buttons.
  - **Structural fix design:**
    1. `PerkPickerOverlay.tsx` + `EventModalSections.tsx`: reconcile `selectedId` via `effectiveSelectedId = offers.some(o => o.perk_id === selectedId) ? selectedId : (offers[0]?.perk_id ?? "")`; move `<button data-testid="btn-perk-claim-...">` outside `role="radio"` as a sibling inside each card wrapper (or single radiogroup + action footer) with `aria-labelledby`; align `EventModalSections.tsx:190` to `btn-perk-claim-${offer.perk_id}`.
    2. `GodModeDrawer.tsx` *(567 LOC)*: replace wrapping `<label>` with `<div ...>` + `<label htmlFor="god-target-input">` / `<label htmlFor="god-secondary-input">` as siblings of the `<button>`s, and clear `secondaryInputRef`, `amountInputRef`, and `textInputRef` DOM `.value` on tab switch.
    3. `EventDialogueModal.tsx` *(558 LOC)*: add synchronous `busyRef` inside `runAction`, include `lang`/`onClose`/`query` in `1-9` hotkey deps (or read via ref), and use `borderRadius: 4, objectFit: "contain"` on fallback `win_character.png`.
- **Writable Files (`8A`):** `v2/apps/web/src/ui/overlays/PerkPickerOverlay.tsx`, `v2/apps/web/src/ui/overlays/EventModalSections.tsx`, `v2/apps/web/src/ui/overlays/GodModeDrawer.tsx`, `v2/apps/web/src/ui/overlays/EventDialogueModal.tsx`

### `RC15-8A-P2-06` [P2] `[REGRESSION / PRE-EXISTING]` Shared localization & error-formatting infrastructure (`window_runtime*`, `TooltipLayer`, `SettingsModal`, `TitleNewGameModal`, `en.po`/`vi.po`)
- **Merged Raw IDs:** `R8_N18-P2-07`, `R8_H18-P2-08`, `C04-13`, `H19-12`, `R8-N20-P2-11` *(shared layer)*, `R8_H20-P2-09`, `R8_H18-P3-12`, `R8_N18-P3-01`, `R8_H18-P3-02`, `R8_N18-P3-03`
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) `window_runtime.ts:363-370` threw `new Error(parsed.error.message)`, dropping `errorCode` so `useView`/`fetchWindowView` consumers couldn't localize query errors (`C04-13`, plus raw strings in `use_world_session.ts`, `HudOverlaysMount.tsx`, `session_ops.ts`); (2) `formatUserCommandError` (`window_runtime_helpers.ts:186-225`) queried `store.tExact(...)` using `store.activeLocale()` instead of caller `lang`, skipped `pseudoTransform` on stripped fallback strings, mapped unused `insufficient_funds` instead of emitted `insufficient_stones`, and lacked 43+ Rust domain error codes; (3) `ui.tooltip.opens_in_wiki` and `ui.tooltip.inspect_details` were absent from `en.po`/`vi.po` (`R8_H18-P2-08`), and `TooltipLayer` used EN-only fallbacks; (4) `SettingsModal.tsx:528` printed raw Rust ack `"event=true cap=true max=20"` (`R8_N18-P3-01`/`R8_H18-P3-02`), and decorative seals / `TitleNewGameModal` / `event_modal_helpers` leaked hardcoded VI `alt` / raw English `playthrough_mode` / `(verb: ...)` (`R8_N18-P3-03`).
  - **Sibling sweep:** Cross-checked ALL `err("<code>", ...)` across `v2/crates/sim-session/src/actions/*.rs` and ALL 24 windows (`8B` wires its windows in `RC15-8B-P2-02`, `8C` wires its 15 windows in `RC15-8C-P2-02`; `8A` owns the shared helpers & `.po` catalogs!).
  - **Structural fix design:**
    1. In `window_runtime.ts` *(587 LOC)*: attach `errorCode` to thrown `Error` (and store `errorCode` on `useWindowView` / format `query.error` cleanly via `formatUserCommandError({ ok: false, message, errorCode }, lang)` inside `useWindowView` or return `errorResult`). Localize fixed English status/toast strings in `use_world_session.ts`, `HudOverlaysMount.tsx:318-320`, and `session_ops.ts`.
    2. In `window_runtime_helpers.ts`: look up catalog errors in the locale matching caller `lang` (falling back to `USER_ERROR_FALLBACKS[code][langIdx]` if `store.activeLocale()` lags); apply `pseudoTransform` on stripped messages when `lang === "en_PSEUDO"`; add `insufficient_stones` + all 43+ verified Rust domain error codes (`not_at_market`, `item_not_in_showcase`, `phu_bao_spent`, `cargo_full`, `pool_shortfall`, `pawn_cap_exhausted`, `not_black_market`, `fence_season_cap`, `npc_boot_exceeds_cap`, `insufficient_offer`, `attitude_too_low`, `attitude_too_low_unique`, `not_tier2`, `not_at_project`, `child_too_old`, `not_great_sect`, `insufficient_breach`, `season_spent`, `not_at_sect`, `insufficient_contribution`, `insufficient_standing`, `rank_too_low`, `wrong_place`, `quest_cap_full`, `no_work_available`, `board_full`, `consign_ineligible`, `not_at_auction`, `slots_full`, `missing_prereq`, `forbidden`, `natal_slot_occupied`, `already_attuned`, `art_not_known`, `art_not_sealable`, `not_monster_core`, `planted_herb`, `element_mismatch`, `wrong_talisman_context`, `invalid_residence_grade`, `no_affixes`, `grade_too_low`, `bare_cap_reached`, `not_at_bottleneck`, `claim_box_empty`, `not_colocated`, `different_sect`, `tie_conflict`, `not_owned`, `unknown_building`, etc.) to `USER_ERROR_FALLBACKS` + `assets/l10n/ui/{en,vi}.po`!
    3. In `assets/l10n/ui/{en,vi}.po` (**NEVER touch `zh_CN.po`!**): add `ui.tooltip.opens_in_wiki`, `ui.tooltip.inspect_details`, `ui.map.lens.legend_sparse_pop`, `ui.error.*` entries, and update `ui.map.lens.legend_great_seat` in `vi.po` to `"Sơn môn"` (`IC-W15-M4-INT-01`).
    4. In `TooltipLayer.tsx`, `SettingsModal.tsx`, `TitleNewGameModal.tsx`, `PerkPickerOverlay.tsx`, `GodModeDrawer.tsx`, `event_modal_helpers.ts`: use `trUiText` fallbacks in `TooltipLayer`; render localized confirmation for `set_retreat_wake_prefs`; set `alt="" aria-hidden="true"` on decorative seals; localize `playthrough_mode` (`Mortal`/`Observer`/`Sandbox`) in VI/ZH; remove `(verb: ...)` internal slugs from `mercyOptionHint`.
- **Writable Files (`8A`):** `v2/apps/web/src/ui/components/window_runtime.ts`, `v2/apps/web/src/ui/components/window_runtime_helpers.ts`, `v2/apps/web/src/ui/tooltip/TooltipLayer.tsx`, `v2/apps/web/src/ui/settings/SettingsModal.tsx`, `v2/apps/web/src/ui/overlays/TitleNewGameModal.tsx`, `v2/apps/web/src/ui/overlays/event_modal_helpers.ts`, `v2/apps/web/src/ui/overlays/HudOverlaysMount.tsx`, `v2/apps/web/src/ui/shell/session_ops.ts`, `assets/l10n/ui/en.po`, `assets/l10n/ui/vi.po`

### `RC15-8A-P3-01` [P3] `[REGRESSION / PRE-EXISTING]` Shell/L10n/Overlay minor polish (`osReducedMotion`, `use_shell_media`, `po_parser`, `arc_*` routing, `PlacesPanelOverlay` stage, `resolveBuildingIcon`, `--ttd-map-bottom-safe`, `outliner_open`)
- **Merged Raw IDs:** `R8_N17-P3-01`, `R8_H17-P3-07`, `R8_N17-P3-04`, `R8_H17-P3-06`, `R8_H18-P3-11`, `R8_H18-P3-13`, `R8_H20-P2-08` *(asset_resolvers.ts)*
- **Root-Cause Diagnosis:**
  - **Why it happened:** Minor isolated polish regressions/omissions across shell helpers: `App.tsx:72` initialized `osReducedMotion` to `false` (1-frame RAF spin on OS reduced motion) and `outliner_open` to `false` (v1 default `true`, `IC-W15-M1-SETTINGS`); `use_shell_media.ts:93` could flip `l10n.activeLocale()` back to an unloaded locale after fallback; `po_parser.ts:318,474` accepted singular `msgstr` after `msgid_plural` and silently dropped incomplete entries without incrementing a diagnostic counter; `window_runtime_helpers.ts:140` routed `arc_*` to `"wiki"` while `hud_overlays_observer.tsx:86` routed `arc_*` to `"observer_journal"`; `PlacesPanelOverlay.tsx:519` defaulted missing Great Project stage to `1` instead of `0`; `asset_resolvers.ts:435` didn't strip `#idx` in `resolveBuildingIcon`; `app_shell_helpers.ts:132` didn't publish `--ttd-map-bottom-safe` (`IC-W15-M4-INT-03`).
  - **Sibling sweep:** Checked `useEffectiveReducedMotion` (`reduced_motion.ts:29`, already reads `matchMedia` lazily) and all `resolve*Icon` helpers in `asset_resolvers.ts` (only `resolveBuildingIcon` receives `#idx`-suffixed IDs).
  - **Structural fix design:**
    1. `App.tsx`: lazily initialize `osReducedMotion` via `readOsReducedMotion()`, default `outlinerOpen` to `true` (`IC-W15-M1-SETTINGS`).
    2. `app_shell_helpers.ts`: write `document.documentElement.style.setProperty("--ttd-map-bottom-safe", `${marginPx}px`)` inside `observeMapBottomBarMargin` (`IC-W15-M4-INT-03`).
    3. `use_shell_media.ts:93`: only call `l10n.setLocale(activeLocaleRef.current)` if `l10n.hasLocale(activeLocaleRef.current)` (otherwise keep `"en"`).
    4. `po_parser.ts`: throw if `current.hasMsgidPlural` when parsing singular `msgstr`; record `incompleteCount` on `PoParseResult` (keeping existing tolerant behavior non-breaking while eliminating coverage blindness).
    5. `window_runtime_helpers.ts` / `hud_overlays_observer.tsx`: align `arc_*` routing consistently to `"observer_journal"`.
    6. `PlacesPanelOverlay.tsx:519`: default missing stage to `0`.
    7. `asset_resolvers.ts:435`: strip `/#\d+$/` inside `resolveBuildingIcon` before `BUILDING_SET.has(s)`.
- **Writable Files (`8A`):** `v2/apps/web/src/App.tsx`, `v2/apps/web/src/ui/shell/app_shell_helpers.ts`, `v2/apps/web/src/ui/hud/use_shell_media.ts`, `v2/apps/web/src/l10n/po_parser.ts`, `v2/apps/web/src/ui/components/window_runtime_helpers.ts`, `v2/apps/web/src/ui/overlays/hud_overlays_observer.tsx`, `v2/apps/web/src/ui/overlays/PlacesPanelOverlay.tsx`, `v2/apps/web/src/ui/components/asset_resolvers.ts`

---

## 6. Sub-Lane `8B` — Cultivation, Combat & Craft Windows (11 RCs: `0 P0 · 8 P1 · 2 P2 · 1 P3`)

### `RC15-8B-P1-01` [P1] `[REGRESSION]` `beasts`: Natal `bind_natal_beast` false displacement flow (`natal_slot_occupied`) & natal `release_beast` misleading `+5 Tâm Ma` copy
- **Merged Raw IDs:** `R8-N19-P1-01`, `H19-01`, `R8-N19-P1-02`, `H19-02`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Post-`7e97463e8`, `BeastsTab.tsx:364-417` invented a `"Replace X (+15 Tâm Ma, -10% Tu Vi)?"` confirmation dialog for `bind_natal_beast` while live Rust (`actions/beasts_colonies.rs:169-174`) and v1 oracle (`beast_keeper.gd:1123-1146`) unconditionally reject with `natal_slot_occupied` whenever another living natal beast exists. Simultaneously, `BeastsTab.tsx:457-483` warned `+5 Tâm Ma` on natal `release_beast`, whereas live Rust (`beasts_colonies.rs:645-659`) and v1 oracle (`beast_keeper.gd:1203-1276`) invoke violent severance (`apply_natal_severance(..., true)` -> **`+15 Tâm Ma` AND `-10% Tu Vi`**; only `unbind_natal_beast` is peaceful `+5 Tâm Ma`).
  - **Sibling sweep:** Checked `unbind_natal_beast` in `BeastsTab.tsx` (correctly peaceful `+5 Tâm Ma`) and `InsectsTab.tsx` (no natal bond on insect colonies).
  - **Structural fix design:**
    1. When `existingNatalOther !== null`, disable `Bind Natal` (`disabled={busyCmd || locked || existingNatalOther !== null}`) with a localized tooltip instructing the player to peacefully `Unbind Natal` on `existingNatalOther.name` first (deleting the bogus displacement confirm flow).
    2. Update natal `release_beast` tooltip and confirm button copy in EN/VI/ZH to accurately warn **`+15 Tâm Ma` and `-10% Tu Vi` (violent severance)** and suggest peaceful `Unbind Natal` (`+5 Tâm Ma`) first.
- **Writable Files (`8B`):** `v2/apps/web/src/ui/windows/beasts/BeastsTab.tsx`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8b_windows_core.test.ts`):**
  1. Render `BeastsTab` with Beast A (`is_natal: true`) and Beast B (`is_natal: false`) -> assert Beast B's `Bind Natal` button is disabled and never displays `"Displaces"` / `"Replace ... (+15"`.
  2. Arm `Release` on natal Beast A -> assert confirm copy explicitly warns `+15 Tâm Ma` and `-10% Tu Vi` (never `+5 Tâm Ma`).

### `RC15-8B-P1-02` [P1] `[REGRESSION / PRE-EXISTING]` `beasts`: Feed Core invalid fallback poisoning, stack single-unit dedup & bound-item leak in `advance_beast`/`evolve_swarm`, and `BeastRenameRow` NFC/40-char/`busyRef`
- **Merged Raw IDs:** `R8-N19-P1-03`, `H19-06`, `R8-N19-P1-04`, `R8-N19-P3-01`
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) Post-`7e97463e8`, `beasts_logic.ts:10-67` fell back to EVERY owned `material`/`herb`/`beast_core`/`core` (including non-beast ores, planted/wrong-element herbs, and `bound` items) whenever Rust's already-authoritative `data.feed_item_ids` was legitimately empty `[]` — and `views/craft_abode.rs:676-690` itself included dead `"beast_core"|"core"` and omitted `!it.bound` (fixed server-side by `IC-W15-M4-06(b)`!); (2) `BeastsTab.tsx:123-126` & `InsectsTab.tsx:113-117` toggled material IDs as a deduplicated set, capping every stack at 1 unit even though Rust `collect_companion_materials` (`beasts_colonies_ops.rs:580-722`) consumes 1 unit per occurrence in `material_ids` (`80..3800` LT required!), and `filterCompanionAdvanceMaterials` omitted `!it.bound`; (3) `BeastRenameRow` (`BeastsTab.tsx:66-92`) read `inputRef.current?.value` raw on button click (skipping `nfc()` and 40-char cap) and `beasts/route.tsx:77` lacked a synchronous `busyRef`.
  - **Sibling sweep:** Found identical single-unit `material_ids` dedup in `refining/route.tsx:210` and `talismans/route.tsx:228` (folded into `RC15-8B-P1-03`!).
  - **Structural fix design:**
    1. In `beasts_logic.ts`: trust `data.feed_item_ids` authoritatively (NO fallback to unfiltered `items` when empty!), filter out `bound`/`reserved`/`consigned`/`qty<=0` & `"beast_core"|"core"` defensively, and add `!it.bound` inside `filterCompanionAdvanceMaterials`.
    2. In `BeastsTab.tsx` & `InsectsTab.tsx`: store per-item quantity counts `Record<string, number>` (`0..Math.floor(it.qty)`) with `-`/`+`/`Max` steppers and expand into repeated `material_ids` entries matching Rust's 1-unit-per-occurrence contract; normalize `BeastRenameRow` button submission via `nfc(raw).trim().slice(0, 40)` + `maxLengthCommit={40}`.
    3. In `beasts/route.tsx`: add synchronous `busyRef` guard in `runBeastOp`.
- **Writable Files (`8B`):** `v2/apps/web/src/ui/windows/beasts/beasts_logic.ts`, `v2/apps/web/src/ui/windows/beasts/BeastsTab.tsx`, `v2/apps/web/src/ui/windows/beasts/InsectsTab.tsx`, `v2/apps/web/src/ui/windows/beasts/route.tsx`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8b_windows_core.test.ts`):**
  1. `filterBeastFeedCoreIds([], [oreItem, wrongHerb, boundCore])` returns `[]` (never poisons dropdown).
  2. `filterCompanionAdvanceMaterials([boundMat, validMat])` excludes `boundMat`; selecting `qty = 4` of a 25 LT stack produces `material_ids = [id, id, id, id]` (`100 LT >= 80 LT`).
  3. `BeastRenameRow` click on decomposed Vietnamese string `> 40` chars sends NFC-normalized, `<= 40`-char string.

### `RC15-8B-P1-03` [P1] `[REGRESSION / PRE-EXISTING]` `refining` & `talismans`: remove dead `nurture` button, wire `data.sealable_arts` (`IC-W15-M4-02`), support multi-unit stacks & auto-pick/art-only sealing, and fix workshop pre-gates
- **Merged Raw IDs:** `R8-N19-P1-05`, `H19-03`, `R8-N19-P1-06`, `H19-04`, `R8-N19-P1-07`, `R8-N19-P2-01`, `R8-N19-P2-02`, `R8-N19-P2-03`, `H19-10`, `H19-13`, `H19-16`
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) `RefiningItemsTab.tsx:142-177` rendered `btn-refining-nurture-*` ONLY when `it.is_natal === true`, while Rust `refining.rs:120` aliases `"nurture"` to `op_attune_natal` (100% guaranteed `already_attuned` failure; v1 `refinery.gd:3341` is passive seasonal nourishment only); (2) post-`7e97463e8`, `loadSealableArtsList()` (`RefiningKilnAndNamedTab.tsx:38-69`, reused by `talismans/route.tsx`) loaded all 668 arts from `combat_library.json` (0 have a `sealable` field!) and auto-selected `arts[0]`, failing with `art_not_known`/`excluded_*`; (3) `refining/route.tsx:210` & `talismans/route.tsx:228` deduplicated `material_ids` (blocking stacked materials for T5 Phù Bảo's 36,000 LT requirement), blocked Rust's empty-`material_ids` auto-picker & `item_id: None` art-only sealing, and `talismans/route.tsx` lacked UI removal/pruning for `selectedSealMaterials`; (4) missing disable gates for `multi_step` on paused jobs, `multi_begin` on active jobs, `reattune_masterwork_art` on `grade < 3`, `temper_affixes` on `affix_count === 0`, unknown/Grade-4 implicit-unique blueprints (`grade >= 4`), and `toggle_utility_talisman` on Phù Bảo / non-utility talismans; (5) EN substring sniffing in `refining/route.tsx:143` & `talismans/route.tsx:143-157`.
  - **Sibling sweep:** Verified both `refining` and `talismans` share the identical sealing art picker and material stack dedup — both are fixed together here.
  - **Structural fix design:**
    1. `RefiningItemsTab.tsx`: remove dead `btn-refining-nurture-*` button (show passive `"Nurtured each season"` badge on natal items); disable `reattune_masterwork_art` when `it.grade < 3` and `temper_affixes` when `(it.affix_count ?? 1) === 0` (`IC-W15-M4-02`).
    2. `RefiningKilnAndNamedTab.tsx` + `talismans/route.tsx` + `TalismanArsenalTab.tsx` *(578 LOC — keep edits lean!)*: delete `loadSealableArtsList()` raw JSON fetch and populate the sealing art dropdown strictly from `data.sealable_arts` (`IC-W15-M4-02`, defaulting to `""` / `"Auto-select known sealable art"` so Rust auto-pick works too!). Replace `selectedMaterials` string-set dedup with quantity counts `Record<string, number>` (with `+`/`-`/Clear + inventory prune `useEffect` in BOTH `refining/route.tsx` and `talismans/route.tsx`), and remove the over-restrictive `ownedTalismans.length === 0 || selectedMaterials.length === 0` disable blocks so Rust auto-pick & art-only sealing work!
    3. Gate `multi_step` on `!isJobPaused`, `multi_begin` on `data.active_multi_job === null`, filter Grade-4 implicit uniques (`(rec.grade ?? 0) >= 4`) in `loadNamedBlueprints()`, disable `Inscribe Named Forge` unless `knownNamedSet.has(selectedBlueprint)`, and in `TalismanArsenalTab.tsx` hide/disable `toggle_utility_talisman` for `tal.is_phu_bao` and filter `VALID_UTILITY_CONTEXTS` strictly by `tal.use_kind`.
    4. Replace English substring sniffing with `res.ok` + refreshed inventory/item-count delta verification (`talismans/route.tsx`, `refining/route.tsx`).
- **Writable Files (`8B`):** `v2/apps/web/src/ui/windows/refining/route.tsx`, `v2/apps/web/src/ui/windows/refining/RefiningItemsTab.tsx`, `v2/apps/web/src/ui/windows/refining/RefiningKilnAndNamedTab.tsx`, `v2/apps/web/src/ui/windows/talismans/route.tsx`, `v2/apps/web/src/ui/windows/talismans/TalismanArsenalTab.tsx`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8b_windows_core.test.ts`):**
  1. Render `RefiningItemsTab` with `is_natal: true` -> assert `btn-refining-nurture-*` does NOT exist; assert `reattune_masterwork_art` disabled at `grade: 2`, enabled at `grade: 3`; `temper_affixes` disabled at `affix_count: 0`.
  2. Render Phù Bảo sealing with `data.sealable_arts = [{ id: "sword_slash", name: "Sword Slash" }]`, `ownedTalismans = []`, `selectedMaterials = {}` -> assert dropdown lists ONLY `sword_slash` (never 668 unlearned arts) and `Seal Phù Bảo` remains enabled (auto-pick + art-only sealing).
  3. Pick `3` units of a stacked material -> assert `material_ids` sends `[id, id, id]`; update inventory removing `id` -> assert `talismans` prunes `selectedSealMaterials` automatically.
  4. Verify `multi_step` disabled when `active_multi_job_paused === true`, `multi_begin` disabled when `active_multi_job !== null`, and `toggle_utility_talisman` hidden/disabled on `is_phu_bao: true` & `use_kind: "combat_art"`.

### `RC15-8B-P1-04` [P1] `[PRE-EXISTING / REGRESSION]` `abode`: Uncap formation upgrades past Lv.5 (`IC-W15-M4-06`), unlock Grade 5 residence, remove misleading global `price_mult` badge, and revalidate selections
- **Merged Raw IDs:** `R8-N19-P1-08`, `R8-N19-P2-05`, `H19-09`, `R8-N19-P3-02`, `H19-15` *(abode slice)*
- **Root-Cause Diagnosis:**
  - **Why it happened:** `AbodeWorksSection.tsx:101-105,152` disabled formation upgrades at `curLevel >= work.max_level` where `views/craft_abode.rs:420` emitted static `fdef.max_level = 5` despite v1 & Rust `abode_formations.rs:97` allowing up to `skill + 1 + cap15` (Lv.10–12; fixed in `5C` under `IC-W15-M4-06(a)`!). Separately, `AbodeHeaderActions.tsx:66,101,162` hardcoded residence grades `[1, 2, 3, 4]` and `Math.min(4, ...)` (blocking Grade 5 at Great Seats / realm 3+), `AbodeWorksSection.tsx:135` printed global `data.price_mult` (computed for highest work level) on Lv.0/1 rows, and `abode/route.tsx:165-166` kept stale `selectedHerb`/`selectedRecipe` across world resets.
  - **Sibling sweep:** Checked `ProvinceWorksTab.tsx` (buildings have no Lv.5 cap in UI; its `fund_building` `#idx` bug is in `RC15-8C-P1-05`).
  - **Structural fix design:**
    1. `AbodeWorksSection.tsx`: honor dynamic `work.max_level` emitted by `IC-W15-M4-06(a)` (and treat `work.max_level <= 0` as uncapped, never hardcoding 5); move the global `price_mult` indicator into the section header summary (not per-row on Lv.0/1 works).
    2. `AbodeHeaderActions.tsx`: offer residence grades `[1, 2, 3, 4, 5]` and clamp `Math.max(1, Math.min(5, ...))`.
    3. `abode/route.tsx`: validate `selectedHerb` against `data.known_herbs` and `selectedRecipe` against `recipeIds` via derived `activeHerb`/`activeRecipe` fallback.
- **Writable Files (`8B`):** `v2/apps/web/src/ui/windows/abode/AbodeWorksSection.tsx`, `v2/apps/web/src/ui/windows/abode/AbodeHeaderActions.tsx`, `v2/apps/web/src/ui/windows/abode/route.tsx`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8b_windows_core.test.ts`):**
  1. Render `AbodeWorksSection` with formation `level: 5, max_level: 10` (and `level: 5, max_level: 0`) -> assert upgrade button is ENABLED; assert Lv.0 row does NOT append global `price_mult` suffix.
  2. Select Grade `5` in `AbodeHeaderActions` -> assert `take_residence` dispatches `seasons: 5`.

### `RC15-8B-P1-05` [P1] `[REGRESSION / PRE-EXISTING]` `dao_do`: Fix stale `activeWay` closure in `handleConfirmUnlock`, `loadWay` busy/epoch coordination, `benchBusyRef` guard, and 8 dead `DAO_STAT_LABELS` keys
- **Merged Raw IDs:** `R8-N19-P1-09`, `R8-N19-P2-08`, `R8-N19-P2-10`, `H19-05`
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) Verified live in `assets/data/dao.json`: 301/301 Ways have `start_id === 0`, so `handleConfirmUnlock` (`DaoDoScreen.tsx:327-345`) ALWAYS fetches pre-unlock `loadedWay`, queues `setActiveWay(loadedWay)`, and immediately calls `executeCommandLocked(..., true)` from the SAME render closure where `activeWay` is still `null` or `Way A` — skipping refresh or overwriting newly unlocked `Way B` back to `Way A`! (2) `loadWay` (`L225-248`) toggled shared `busy` without participating in `busyRef` or incrementing `wayLoadEpochRef` inside `executeCommandLocked` (and `WayPanel.tsx:419` didn't disable Way selection while `busy`); (3) `runBenchmark` (`L377-387`) guarded only on async React state `benchBusy` without a synchronous `benchBusyRef`; (4) 8 of 17 `DAO_STAT_LABELS` keys in `dao_filters.ts:156-174` (`cong_kich_pct`, `phong_ngu_pct`, etc.) have 0 occurrences in `dao_do_map.json` (actual keys: `attack_pct` 1,650, `defense_pct` 183, `crit_chance_pct` 458, `crit_damage_pct` 290, `evade_pct` 197, `cultivation_speed_pct` 234).
  - **Sibling sweep:** Audited `SEARCH_STAT_ALIASES` in `dao_filters.ts` (already uses the real English keys); checked all other async handlers in `DaoDoScreen.tsx` (`handleConfirmUnlock` already acquires `busyRef`, `runBenchmark` and `loadWay` were the two gaps).
  - **Structural fix design:**
    1. In `DaoDoScreen.tsx` *(554 LOC — surgical `<= 15` net lines)*: pass explicit `refreshWayId?: string | null` into `executeCommandLocked(cmd, refreshWayId)` (so `handleConfirmUnlock` passes `wayId` directly, never reading stale closure `activeWay`!), increment `wayLoadEpochRef` at the start of `executeCommandLocked` and guard `loadWay` with `busyRef` (or separate `wayLoading` state), and add synchronous `benchBusyRef` inside `runBenchmark`.
    2. In `WayPanel.tsx:419`: pass `disabled={busy}` onto Way sidebar buttons.
    3. In `dao_filters.ts:156-174`: replace the 8 dead keys with the canonical `dao_do_map.json` keys (`attack_pct`, `defense_pct`, `crit_chance_pct`, `crit_damage_pct`, `evade_pct`, `cultivation_speed_pct`, etc.).
- **Writable Files (`8B`):** `v2/apps/web/src/ui/windows/dao_do/DaoDoScreen.tsx`, `v2/apps/web/src/ui/windows/dao_do/WayPanel.tsx`, `v2/apps/web/src/ui/windows/dao_do/dao_filters.ts`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8b_windows_core.test.ts`):**
  1. Unlock Way B while `activeWay` is `null` (and separately while `activeWay` is Way A) -> assert post-`way_apply` refresh fetches `Way B` and updates `activeWay` to unlocked Way B.
  2. Double-invoke `runBenchmark` synchronously -> assert `runLiveDaoBenchmark` launches exactly ONCE.
  3. Assert every canonical stat key (`attack_pct`, `defense_pct`, `crit_chance_pct`, `crit_damage_pct`, `evade_pct`, `cultivation_speed_pct`) resolves to non-fallback localized labels in `DAO_STAT_LABELS`.

### `RC15-8B-P1-06` [P1] `[REGRESSION / PRE-EXISTING]` `inventory`: `linh_can_qua` 5-root consumption, remove bogus unattuned `dao_slip` picker, innate-only `ownedElements`, combat-only `slot_talisman` + Unslot, and card button parity
- **Merged Raw IDs:** `R8-N19-P1-10`, `H19-07`, `R8-N19-P1-11`, `H19-08`, `R8-N19-P2-11`, `R8-N19-P3-04`, `H19-14`, `H19-15` *(inventory slice)*
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) Post-`7e97463e8`, `inventory_logic.ts:74-99` disabled `linh_can_qua` when `ownedElements` had all 5 base roots (blocking Rust `turn_cult_treasures.rs:289-325`'s valid weakest-root `+8` purity deepen path!), forced a bogus 301-Way picker on unattuned `dao_slip` even though Rust `turn_cult_treasures.rs:672` does NOT accept `target_id`, and `inventory/route.tsx:120-128` computed `ownedElements` from `row.total > 0` (including `dao_do_road` purity instead of innate `lc.elements` only); (2) `InventoryDetailPane.tsx:274` & `inventory/route.tsx:157` offered `Slot Talisman` on utility/prep talismans (with no Unslot) and broke on legacy Phù Bảo with `template_id: null` (`item.id` sent instead of `"phu_bao"`); (3) list cards rendered active `Use` on breakthrough/respec pills (`use_breakthrough`/`use_respec`) and `"Choose Target"` on keepsake-only `dao_an` (`R8-N19-P3-04`); (4) `inventory_logic.ts` vs `inventory_helpers.ts` had divergent `ARTIFACT_KINDS` (`H19-14`) and `InventoryDetailPane` omitted `ownedElements` from effect deps (`H19-15`).
  - **Sibling sweep:** Checked `tribulation_logic.ts` (uses canonical `BREAKTHROUGH_PILL_IDS` — reuse the exact same breakthrough/respec list in `inventory_helpers.ts`!).
  - **Structural fix design:**
    1. `inventory_logic.ts` + `inventory_helpers.ts`: (a) when `tpl === "linh_can_qua"` and `allowedElements.length === 0`, return `{ useDisabled: false, effectiveTarget: null }` with localized note `"Deepens weakest spirit root (+8 purity)"`; (b) for unattuned `dao_slip`, return `{ useTargetKind: null, effectiveTarget: null, useDisabled: false }` (removing the misleading 301-Way dropdown and `/assets/data/dao.json` fetch blocker!); (c) export one unified `ARTIFACT_KINDS` set; (d) exclude breakthrough pills (`truc_co_dan`, `ngung_nguyen_dan`, `hoa_anh_dan`, `hoa_than_dan`), respec pill (`tay_mach_dan`), and retired relic (`dao_an`) from `isUsableInventoryItem` / list-card `"Choose Target"` (show `"Use in Tribulation"` / `"Use in Đạo Đồ"` / `"Keepsake"` hint instead).
    2. `inventory/route.tsx`: derive `ownedElements` strictly from `row.breakdown.steps.find(s => s.label === "innate")?.value > 0` (falling back to `row.total > 0` only when `breakdown` is absent); restrict `slot_talisman` to combat talismans / Phù Bảo, send `recipe_id: item.template_id ?? (item.is_phu_bao ? "phu_bao" : item.id)`, and expose an `Unslot` button (or link to Talismans) for slotted talismans.
    3. `InventoryDetailPane.tsx`: drive `<select>` value cleanly from `spec.effectiveTarget ?? ""` (eliminating stale local state lag).
- **Writable Files (`8B`):** `v2/apps/web/src/ui/windows/inventory/inventory_logic.ts`, `v2/apps/web/src/ui/windows/inventory/inventory_helpers.ts`, `v2/apps/web/src/ui/windows/inventory/InventoryDetailPane.tsx`, `v2/apps/web/src/ui/windows/inventory/route.tsx`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8b_windows_core.test.ts`):**
  1. `resolveTreasureUseSpec(linhCanQua, ["metal","wood","water","fire","earth"], "")` returns `useDisabled: false, effectiveTarget: null`.
  2. `resolveTreasureUseSpec(unattunedDaoSlip, [], "")` returns `useDisabled: false, effectiveTarget: null` with zero Way-picker requirement.
  3. `extractInnateOwnedElements` with `{ key: "linh_can_fire", total: 12, breakdown: { steps: [{ label: "dao_do_road", value: 12 }] } }` does NOT mark `"fire"` as owned.
  4. Verify `slot_talisman` hidden on `pha_canh` utility talisman and sends `recipe_id: "phu_bao"` when `is_phu_bao: true, template_id: null`.

### `RC15-8B-P1-07` [P1] `[REGRESSION]` `tribulation`: Filter `reserved`/`consigned`/`qty<=0` breakthrough pills & wire Cap #23 `burn_life` toggle (`IC-W15-M1-C02A`)
- **Merged Raw IDs:** `R8-N19-P1-12` *(+ `IC-W15-M1-C02A` locked with M1/M3)*
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added `filterBreakthroughPills` (`tribulation_logic.ts:44-57`) omitting `!it.reserved && !it.consigned && it.qty > 0`, whereas `resolvePhaCanhCount` right below it (`L71`) properly checked `!t.reserved && !t.consigned`. Consequently, consigned/reserved pills poisoned the selector and falsely enabled the `Phá Cảnh Phù` checkbox. Separately, `IC-W15-M1-C02A` restores v1 Cap #23 `burn_life: Option<bool>` on `Command::AttemptBreakthrough`.
  - **Sibling sweep:** Checked `resolvePhaCanhCount` (`L71`, already checks `!reserved && !consigned`) and `beasts_logic.ts` (fixed in `RC15-8B-P1-02`).
  - **Structural fix design:**
    1. In `tribulation_logic.ts:52`: add `if (it.reserved || it.consigned || it.qty <= 0) return false;` inside `filterBreakthroughPills`.
    2. In `TribulationPrepControls.tsx` + `tribulation/route.tsx`: add the Cap #23 `"Burn Life (burn_life)"` toggle (shown when breakthrough is eligible and passing `burn_life: burnLife ? true : null` on `Command::AttemptBreakthrough` per `IC-W15-M1-C02A`).
- **Writable Files (`8B`):** `v2/apps/web/src/ui/windows/tribulation/tribulation_logic.ts`, `v2/apps/web/src/ui/windows/tribulation/TribulationPrepControls.tsx`, `v2/apps/web/src/ui/windows/tribulation/route.tsx`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8b_windows_core.test.ts`):**
  1. `filterBreakthroughPills([reservedPill, consignedPill, zeroQtyPill, usablePill], 1)` returns ONLY `[usablePill]`; with 0 usable pills and `phaCanhCount = 2`, assert `canUseTribulationTalisman` is `false`.
  2. Enable `Burn Life` checkbox and confirm breakthrough -> assert dispatched `attempt_breakthrough` includes `burn_life: true`.

### `RC15-8B-P1-08` [P1] `[PRE-EXISTING]` Expose 6 v1 Abode/Fight/Character actions (`abode_sleep`, `scavenge_ruin`, `commission_own_great_project`, `set_combat_belt_pill`, `apply_advisor_prep_preset`, `reorder_plain_art`)
- **Merged Raw IDs:** `C04-01` *(primary canonical RC for `C04-01`; paired with `RC15-8A-P1-11` and `RC15-8C-P2-02` for zero overlap)*
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original v2 port omission — verified live in Rust (`actions/world_misc.rs:143,167,210,222,228` and `actions/abode_beasts.rs:54`) and v1 oracle (`abode_screen.gd:1402,1627,3934`, `fight_screen.gd:2380,2563`, `character_window.gd:5502`), all 6 handlers exist in Rust with zero UI callers in `v2/apps/web/src`.
  - **Sibling sweep:** Checked all 11+1 v1 ops in `C04-01` — the other 4 live in `8A` (`RC15-8A-P1-11`) and 2 live in `8C` (`RC15-8C-P2-02`); the 3 router-only internal ops (`set_si_chosen_tag`, `set_prep_choice_preset`, `use_sovereign_treasury_copay`) had no v1 buttons and are confirmed non-defects.
  - **Structural fix design:**
    1. **Abode (`AbodeHeaderActions.tsx`):** Add `Rest / Sleep` (`abode_op`, `op: "abode_sleep"`), `Scavenge Ruin` (`world_misc_op`, `op: "scavenge_ruin"` when ruin present at place), and `Commission Personal Great Project` (`world_misc_op`, `op: "commission_own_great_project"`).
    2. **Fight (`FormationBoard.tsx` + new `formation_prep_helpers.ts` to keep `FormationBoard.tsx` `<= 580` LOC from 557!):** Add Combat Belt Pill selector (`world_misc_op`, `op: "set_combat_belt_pill"`) and Advisor Prep Preset quick-apply button (`world_misc_op`, `op: "apply_advisor_prep_preset"`).
    3. **Character (`CharacterTabs.tsx`):** Add Up/Down reorder buttons on the Plain Art row (`world_misc_op`, `op: "reorder_plain_art"`).
- **Writable Files (`8B`):** `v2/apps/web/src/ui/windows/abode/AbodeHeaderActions.tsx`, `v2/apps/web/src/ui/windows/fight/FormationBoard.tsx`, `v2/apps/web/src/ui/windows/fight/formation_prep_helpers.ts` *(new)*, `v2/apps/web/src/ui/windows/character/CharacterTabs.tsx`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8b_windows_core.test.ts`):**
  1. Trigger each of the 6 new UI controls and assert exact wire payloads: `abode_op("abode_sleep")`, `world_misc_op("scavenge_ruin")`, `world_misc_op("commission_own_great_project")`, `world_misc_op("set_combat_belt_pill")`, `world_misc_op("apply_advisor_prep_preset")`, and `world_misc_op("reorder_plain_art")`.

### `RC15-8B-P2-01` [P2] `[PRE-EXISTING]` `character`: Expose data-driven `npc_interactions.json` verbs (closing 27-verb gap) & `needs_confirm` lethal-lifespan Cong Phap retry
- **Merged Raw IDs:** `C04-08`, `R8-N19-P2-04`
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) `CharacterInteractTab.tsx:65-176` hardcoded only 8 verbs (`greet`, `counsel`, `news`, `gift`, `inspect`/`about`, `spar`, `sworn`/`brotherhood`, `dao_lu`), leaving **28 of 36** authored verbs in `assets/data/npc_interactions.json` (all accepted by Rust `sim-story/src/interaction/verbs.rs:23-34` & `actions/story_ops.rs:502`!) unreachable from the UI (hostile, debt, master-disciple, social, trade verbs); (2) `CharacterCongPhapEditor.tsx:66-85` never implemented a confirmation retry when `set_cong_phap_slot` returns `err("needs_confirm", ...)` on a lethal lifespan drop (`actions/turn_cult_manuals.rs:396`, expecting retry with `slot: "confirm:${slotKey}"`).
  - **Sibling sweep:** Checked `relationships/TieCard.tsx` (deliberately compact quick-verbs `talk`/`gift`/`spar`; full verb suite belongs on `CharacterInteractTab`, matching v1 `character_window.gd:500-520`).
  - **Structural fix design:**
    1. Extract `v2/apps/web/src/ui/windows/character/character_interact_catalog.ts` grouping all 36 `npc_interactions.json` verbs by v1 category (`Social`, `Craft & Trade`, `Martial & Hostile`, `Bonds & Lineage`, `Sect & Duties`), loading verb metadata/labels cleanly (with EN/VI/ZH labels & confirmation prompts for `confirm: true` verbs like `declare_enmity`, `threaten`, `challenge`, `take_disciple`, `propose_dual_cultivation`), and render grouped verb tabs/chips in `CharacterInteractTab.tsx` dispatching `{ kind: "interact_npc", target_id, verb, note }`.
    2. In `CharacterCongPhapEditor.tsx`: when `res.errorCode === "needs_confirm"`, render an inline lethal-lifespan warning banner with a `"Confirm Swap (Fatal)"` retry button dispatching `slot: "confirm:${slotKey}"`.
- **Writable Files (`8B`):** `v2/apps/web/src/ui/windows/character/CharacterInteractTab.tsx`, `v2/apps/web/src/ui/windows/character/character_interact_catalog.ts` *(new)*, `v2/apps/web/src/ui/windows/character/CharacterCongPhapEditor.tsx`

### `RC15-8B-P2-02` [P2] `[PRE-EXISTING]` `fight`, `dao_do` & `8B` windows: live reduced-motion observer, `FormationBoard` unmount cleanup, `section="formation"` mount skip, and localized command/query error formatting
- **Merged Raw IDs:** `R8-N19-P2-06`, `R8-N19-P2-07`, `R8-N19-P2-09`, `H19-11`, `R8-N19-P3-03` *(+ `8B` raw `{query.error}` sibling sweep across `abode`, `beasts`, `character`, `inventory`, `refining`, `tribulation`)*
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) `FightScreen.tsx:212` called `observeDocumentA11yFlags(setColorblind)` omitting the 2nd callback `setSettingsReducedMotion` (even though `fight_screen_helpers.ts:69-101` implemented it!) and initialized `settingsReducedMotion` to `false` instead of `readInitialReducedMotion()`; (2) `FormationBoard.tsx:70-151` lacked an unmount cleanup bumping `refreshSeqRef`/`mountedRef`; (3) `use_fight_session.ts:68-73` ran `loadSubjectFight` on initial mount even when `sect === "formation" && subj.length === 0` (triggering a practice duel + `combat_start` SFX); (4) `DaoDoScreen.tsx`, `FormationBoard.tsx`, `FightScreen.tsx` bypassed `formatUserCommandError` completely (discarding `err.errorCode`), and 6 `8B` routes rendered raw `{query.error}`.
  - **Sibling sweep:** Audited ALL 9 `8B` windows — every single raw error path in `8B` is closed in this RC.
  - **Structural fix design:**
    1. `FightScreen.tsx` *(568 LOC)*: initialize `useState(readInitialReducedMotion)` and wire `observeDocumentA11yFlags(setColorblind, setSettingsReducedMotion)`; route error banners through `formatUserCommandError`.
    2. `FormationBoard.tsx` *(557 LOC)*: add `mountedRef` + unmount `refreshSeqRef.current += 1` cleanup; preserve `reply.error.code` and pass through `formatUserCommandError`.
    3. `use_fight_session.ts`: skip `loadSubjectFight` on initial mount when `sect === "formation" && subj.length === 0` (matching post-mount `L117`).
    4. `DaoDoScreen.tsx` & `abode`/`beasts`/`character`/`inventory`/`refining`/`tribulation` `route.tsx`: format caught command errors (reading `(err as { errorCode?: string }).errorCode`) and `query.error` banners through `formatUserCommandError`.
- **Writable Files (`8B`):** `v2/apps/web/src/ui/windows/fight/FightScreen.tsx`, `v2/apps/web/src/ui/windows/fight/FormationBoard.tsx`, `v2/apps/web/src/ui/windows/fight/use_fight_session.ts`, `v2/apps/web/src/ui/windows/dao_do/DaoDoScreen.tsx`, `v2/apps/web/src/ui/windows/abode/route.tsx`, `v2/apps/web/src/ui/windows/beasts/route.tsx`, `v2/apps/web/src/ui/windows/character/route.tsx`, `v2/apps/web/src/ui/windows/inventory/route.tsx`, `v2/apps/web/src/ui/windows/refining/route.tsx`, `v2/apps/web/src/ui/windows/tribulation/route.tsx`

### `RC15-8B-P3-01` [P3] `[PRE-EXISTING / REGRESSION]` `8B` cross-window hygiene (`useWindowRuntimeEpoch`, `useResolvedSection`, `--ttd-text-*` font tokens, dedicated W15 test file)
- **Merged Raw IDs:** `H19-17` *(spec headroom/coverage slice; EN `"THIÊN PHÚ"`/`"LINH CĂN"` label critique REJECTED per `han-viet-terminology.md`; `rankings` subject routed to `RC15-8C-P3-01`)* + `8B` sibling sweeps (`R8-N20-P3-02` 5 siblings, `R8-N20-P2-09` 4 siblings, `R8_N17-P3-03` hardcoded `px` / `< 11px` font sweep)
- **Root-Cause Diagnosis:**
  - **Why it happened:** Our repo-wide sibling sweeps discovered: (1) 5 `8B` windows (`beasts`, `inventory`, `refining`, `talismans`, `tribulation`) subscribed to `useSimSession().revision` (static `0` in standalone harnesses) instead of `useWindowRuntimeEpoch().revision`; (2) 4 `8B` windows (`beasts`, `character`, `refining`, `talismans`) read raw `section` prop without calling `useResolvedSection`; (3) 10 `8B` files (`character/*` + `dao_do/*`) contained 88 hardcoded `fontSize: 10..32` literals (including `< 11px`!) bypassing `--ttd-ui-scale`; and (4) `wave4_windows_2a.spec.ts` sits at 594/600 LOC with only 6 lines of headroom.
  - **Sibling sweep:** Complete across all 9 `8B` windows (parallel `8C` cleanup lives in `RC15-8C-P3-01`).
  - **Structural fix design:** Switch the 5 routes to `useWindowRuntimeEpoch().revision`, wire `useResolvedSection` in the 4 routes, replace hardcoded numeric `fontSize` in `character/*` and `dao_do/*` with `var(--ttd-text-xs)` (`>= 11px` base, scaled by `--ttd-ui-scale`) through `var(--ttd-text-title)`, and place all new `8B` regression tests in `v2/apps/web/tests/wave15_8b_windows_core.test.ts` (leaving `wave4_windows_2a.spec.ts` untouched at 594 LOC).
- **Writable Files (`8B`):** `v2/apps/web/src/ui/windows/{beasts,character,inventory,refining,talismans,tribulation}/route.tsx`, `v2/apps/web/src/ui/windows/character/{CharacterCongPhapEditor.tsx,CharacterInteractTab.tsx,CharacterOverviewTab.tsx,CharacterPortraitFrame.tsx,CharacterTabs.tsx,character_helpers.ts}`, `v2/apps/web/src/ui/windows/dao_do/{DaoDoSeedsBenchmarkPanel.tsx,SideTreePanel.tsx,WayGlimpseModal.tsx}`, `v2/apps/web/tests/wave15_8b_windows_core.test.ts` *(new)*

---

## 7. Sub-Lane `8C` — World, Politics, Economy & Chronicle Windows + Smoke Runner (10 RCs: `0 P0 · 7 P1 · 2 P2 · 1 P3`)

### `RC15-8C-P1-01` [P1] `[REGRESSION]` `market`: Wire `ItemCardDto` Phù Bảo charges/appraised value (`IC-W15-M4-01`), gate regional Showcase buys on host `place_id` (`IC-W15-M4-03`), live `price_index`/`7 LT` ore sellback & locked Tier-2 Pawn view
- **Merged Raw IDs:** `R8-N20-P1-01`, `R8-N20-P1-02`, `R8-N20-P2-01`
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) `market_logic.ts:62-84` checked non-existent `it.charges`/`it.max_charges` and un-prorated `it.value_lt`, leaving spent Phù Bảo enabled (`phu_bao_spent`) and over-quoting partial charges, while `MarketSellTab.tsx:96,217` quoted `0.55×` Pavilion Pawn on Phù Bảo instead of Rust `pavilion.rs:129-141`'s `0.60× * slip` (`IC-W15-M4-01` supplies `charges`, `max_charges`, `appraised_lt`!); (2) `market/route.tsx:271-293` & `MarketNetworkTabs.tsx:126-135` enabled Showcase `Buy` across ALL regional market towns via `is_local_market`, while `pavilion.rs:501-514` requires standing at the exact host place (`showcase:<place_id>`, supplied by `IC-W15-M4-03`!); (3) `MarketSellTab` ignored live `data.prices` (`price_index`) and `linh_thach_khoang` fixed `7 LT` sellback, and `isTier2PawnableItem` (`market_logic.ts:100`) returned `false` on locked Tier-2 items, dropping them into bulk-sell UI instead of locked Pawn UI (`R8-N20-P2-01`).
  - **Sibling sweep:** Checked `MarketShadowDeskTab.tsx` (uses the same `isPhuBaoSpent` / `computePhuBaoCollectorQuote` helpers — fixed simultaneously!).
  - **Structural fix design:**
    1. `market_logic.ts`: consume `it.charges`, `it.max_charges`, and `it.appraised_lt` from `IC-W15-M4-01` in `isPhuBaoSpent` & `computePhuBaoCollectorQuote`; keep `isTier2PawnableItem(it)` based strictly on `Boolean(it.is_non_fungible)` (separate from `isItemMarketLocked(it)` so locked Tier-2 items stay in disabled Pawn UI!).
    2. `MarketSellTab.tsx` & `MarketShadowDeskTab.tsx`: route Phù Bảo items cleanly to unified `0.60×` Collector Appraisal pricing (no contradictory `0.55×` quote); multiply bulk commodity sell quotes by live `data.prices[good_id].price_index` and apply fixed `7 LT` unit buyback for `linh_thach_khoang`.
    3. `market/route.tsx` & `MarketNetworkTabs.tsx`: compare `lot.place_id === playerLocationId` (`IC-W15-M4-03`) to enable `market_buy_showcase`, displaying `lot.place_name` and a `"Travel to <host town>"` hint when remote.
- **Writable Files (`8C`):** `v2/apps/web/src/ui/windows/market/market_logic.ts`, `v2/apps/web/src/ui/windows/market/MarketSellTab.tsx`, `v2/apps/web/src/ui/windows/market/MarketShadowDeskTab.tsx`, `v2/apps/web/src/ui/windows/market/MarketNetworkTabs.tsx`, `v2/apps/web/src/ui/windows/market/route.tsx`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8c_windows_world.test.ts`):**
  1. Phù Bảo with `{ charges: 0, max_charges: 3, value_lt: 1000, appraised_lt: 0 }` -> `isPhuBaoSpent === true`, collector sell disabled; partial `{ charges: 1, max_charges: 3, appraised_lt: 333 }` -> quotes `Math.floor(333 * 0.60)` with single unified Collector quote (no `0.55×` pawn quote).
  2. Regional showcase lot with `place_id: "l_city_b"` while player at `"l_town_a"` (`is_local_market: true`) -> Buy button disabled; when player at `"l_city_b"` -> Buy button enabled.
  3. Locked non-fungible artifact (`equipped: true, is_non_fungible: true`) renders disabled Pawn view (never bulk qty stepper).

### `RC15-8C-P1-02` [P1] `[REGRESSION / PRE-EXISTING]` `auction`: Per-venue Claim Box gating (`IC-W15-M4-03`), `open`+colocated `Enter` gate, composite `lot_id` fixes, and `reserveDraft` preservation
- **Merged Raw IDs:** `R8-N20-P1-03`, `R8_H20-P2-01`, `R8-N20-P2-02`, `R8-N20-P2-05`, `R8_H20-P2-02`, `R8-N20-P3-01`, `R8_H20-P3-01`
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) `auction/route.tsx:188-199` guessed claim-box availability from `data.auctions.some(s => s.place_id === playerLocationId)` while `data.claim_box_count` was global — BOTH falsely disabling collection at pruned/legacy venues (`R8-N20-P1-03`) AND falsely enabling collection at a venue with 0 claim-box items (`R8_H20-P2-01`); `IC-W15-M4-03` adds exact `claim_box_here_count` & `claim_box_place_ids`! (2) Both `auction/route.tsx:362` and `MarketNetworkTabs.tsx:333` only disabled `Enter` on `"settled"`, leaving `"scheduled"` and remote auctions enabled (`auction_not_open` / `wrong_place`, `R8-N20-P2-02`); (3) `AuctionLiveStage.tsx:253,266` compared raw `lot.lot_id === liveLotId` and emitted raw `data-testid="auction-lot-${lot.lot_id}"` despite computing `lotCompositeId` (`R8-N20-P2-05`); (4) `auction/route.tsx:198-211` reset user-typed `reserveDraft` whenever `consignableItems` got a new array reference on `revision` (`R8_H20-P2-02`); (5) `auction_logic.ts` exported unused duplicate `auctionBidDraftKey`/`auctionLotRowKey` diverging from `AuctionLiveStage.tsx` (`R8-N20-P3-01`), and per-lot Watch duplicated session-level watching (`R8_H20-P3-01`).
  - **Sibling sweep:** Checked BOTH `auction/route.tsx` and `market/MarketNetworkTabs.tsx` for `Enter` auction button gating — both fixed in `8C`!
  - **Structural fix design:**
    1. `auction/route.tsx`: gate `canCollectClaimBoxHere` strictly on `(data.claim_box_here_count ?? 0) > 0` (showing `claim_box_place_ids` tooltip when `claim_box_count > 0 && claim_box_here_count === 0`!); gate `Enter` on `status.toLowerCase() === "open" && playerLocationId === auc.place_id` (and mirror in `MarketNetworkTabs.tsx:333`); key `reserveDraft` reset strictly on `prevItemIdRef.current !== activeConsignItem` (never on `consignableItems` array identity!).
    2. `AuctionLiveStage.tsx` + `auction_logic.ts` + `auction_helpers.ts`: compare `lotCompositeId === liveCompositeId` for `isLive`, emit unique composite `data-testid` (preserving backward-compat when unique or `auction-lot-${lotCompositeId}`), unify `auctionBidDraftKey`/`auctionLotRowKey` onto `buildAuctionLotCompositeId`, and promote session-level `Watch Auction` clearly in the active session header.
- **Writable Files (`8C`):** `v2/apps/web/src/ui/windows/auction/route.tsx`, `v2/apps/web/src/ui/windows/auction/AuctionLiveStage.tsx`, `v2/apps/web/src/ui/windows/auction/auction_logic.ts`, `v2/apps/web/src/ui/windows/auction/auction_helpers.ts`, `v2/apps/web/src/ui/windows/market/MarketNetworkTabs.tsx`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8c_windows_world.test.ts`):**
  1. Pruned venue with `auctions = [otherVenue]`, `claim_box_count = 2`, `claim_box_here_count = 2` -> `btn-auction-claim-box` ENABLED; wrong venue with `claim_box_count = 2`, `claim_box_here_count = 0` -> DISABLED.
  2. Auction with `status: "scheduled"` or `place_id !== playerLocationId` -> `Enter` disabled; `status: "open" && place_id === playerLocationId` -> enabled.
  3. Two lots sharing `lot_id = "lot_1"` with distinct `item_id` -> only matching composite ID has `isLive === true` and unique `data-testid`; typing custom `reserveDraft` survives `consignableItems` array refresh.

### `RC15-8C-P1-03` [P1] `[PRE-EXISTING / REGRESSION]` `barter`: Eliminate counterparty mismatch soft-lock, clamp stale boot drafts, and unblock valid cash-only & NPC-WTP trades
- **Merged Raw IDs:** `R8-N20-P1-04`, `R8_H20-P2-03`, `R8-N20-P2-03`, `R8-N20-P2-04`, `R8_H20-P3-02`
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) When `selectedPartnerId` differed from Rust's fallback `data.partner_id`, `barter/route.tsx:326` hid `<select>` when `partner_ids.length <= 1` and rendered an unmatched `<select value={activePartnerId}>` when `> 1`, soft-locking the player with no way to switch back to `data.partner_id` while claiming `Tier-1 Offer` worked on the non-colocated NPC (`R8-N20-P1-04`), AND `isHostActivePartner` (`L117`) returned `true` when `data.partner_id === null` (`R8_H20-P2-03`); (2) `normalizeBarterBootState` (`barter_helpers.ts:62`) never clamped `playerBootDraft`/`npcBootDraft` when `maxPlayerBoot`/`maxNpcBoot` shrank (`R8-N20-P2-03`) and omitted NPC cash cap hint (`R8_H20-P3-02`); (3) `barter/route.tsx:184-189` hard-blocked `giveIds.length === 0` (preventing valid cash-only Warm-peer purchases!) and hard-blocked raw `effectiveGive < effectiveTake` (blocking valid `1.15×` NPC-upgrade WTP trades!).
  - **Sibling sweep:** Checked `barter/route.tsx` LOC (`597/600` LOC — critically near limit!). Extracting `barter_partner_panel.tsx` creates ~120 LOC of headroom while eliminating the soft-lock cleanly.
  - **Structural fix design:**
    1. Extract `v2/apps/web/src/ui/windows/barter/barter_partner_panel.tsx` from `barter/route.tsx` (bringing `barter/route.tsx` `< 480` LOC!).
    2. Auto-reconcile `selectedPartnerId` to `data.partner_id ?? ""` via `useEffect` whenever `!data.partner_ids.includes(selectedPartnerId)` (and display a one-click `"Switch to <partner_name>"` reset button if ever mismatched); make `isHostActivePartner` return `false` when `data.partner_id === null && activePartnerId.length > 0`; disable `Tier-1 Offer` when `!isHostActivePartner`.
    3. In `barter_helpers.ts`: clamp `playerBootDraft`/`npcBootDraft` against `maxPlayerBoot`/`maxNpcBoot` (clamping `maxNpcBoot` to NPC balance if surfaced, with explanatory hint); in `barter/route.tsx`, only block commit when BOTH baskets are empty (`giveIds.length === 0 && takeIds.length === 0`) and change `effectiveGive < effectiveTake` from a hard button disable into an advisory warning badge (allowing valid `1.15×` WTP & cash-only trades to submit to Rust!).
- **Writable Files (`8C`):** `v2/apps/web/src/ui/windows/barter/route.tsx`, `v2/apps/web/src/ui/windows/barter/barter_helpers.ts`, `v2/apps/web/src/ui/windows/barter/barter_partner_panel.tsx` *(new)*
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8c_windows_world.test.ts`):**
  1. Mount Barter with stale `subject = "p_remote"` while `data.partner_ids = ["p_local"]`, `data.partner_id = "p_local"` -> assert auto-reconciles to `"p_local"` with zero soft-lock and `Commit Barter` works.
  2. Select `giveIds = []`, `takeIds = ["i1"]` (`100 LT`), `playerBoot = 100` -> assert Commit is ENABLED (cash-only trade unblocked); offer `100 LT` item for `110 LT` item -> assert advisory warning shown and Commit remains ENABLED (`1.15×` WTP).
  3. Shrink basket so `maxNpcBoot` drops from `300` to `150` -> assert `npcBootDraft` clamps to `"150"`.

### `RC15-8C-P1-04` [P1] `[REGRESSION / PRE-EXISTING]` `sect`: Strict HQ-only `SectTreasuryShop`, wire `player_contribution`/`player_standing` (`IC-W15-M4-04`) & Diagram gates, fix diplomacy ranks/war & petition aggressors, and sync epoch cache reset
- **Merged Raw IDs:** `R8-N20-P1-05`, `R8_H20-P1-03`, `R8-N20-P1-06`, `R8_H20-P2-06`, `R8-N20-P1-07`, `R8_H20-P1-04`, `R8_H20-P3-03`, `R8-N20-P1-08`, `R8_H20-P2-07`, `R8-N20-P2-07`, `R8_H20-P3-05`
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) `sect/route.tsx:480` passed `atSectSeat` (HQ OR branch hall) to `<SectTreasuryShop>`, while all 4 shop/pavilion/diagram/starter Rust handlers (`sects_shop.rs:146`, `world_misc_sect.rs:62,165`) require strict `atSectHq` (`R8-N20-P1-05`, `R8_H20-P1-03`); (2) `sect/route.tsx` never passed `playerContrib`/`playerStanding` (now exposed on `SectView` by `IC-W15-M4-04`!), and Formation Diagrams (`SectTreasuryShop.tsx:375-413`) omitted rank/standing/contrib/realm/skill gating & `req_standing` display (`R8-N20-P1-06`, `R8_H20-P2-06`); (3) `SECT_DIPLOMACY_SLUGS` (`sect_helpers.ts:288`) omitted `thai_thuong`/`retired_head`/`khach_khanh` (all diplomacy) and `noi_mon`/`chan_truyen`/`chap_su` (`Rally Banner` `"war"`), and `SectActionDialogs.tsx:215` checked pair-level `isAtWar` instead of sect-wide `anyActiveWar` for `Ally` (`R8-N20-P1-07`, `R8_H20-P1-04`, `R8_H20-P3-03`); (4) `filterPetitionAggressors` read non-existent `compact_breach` and allowed minor sects (`IC-W15-M4-04` adds `compact_breach` & `sect_kind` on `SectWarDto`!, `R8-N20-P1-08`); (5) `use_sect_catalog.ts` exported `resolveSectCacheOnWorldEpoch` without calling it synchronously (`R8-N20-P2-07`) and preserved stale hardcoded Great Sect metadata on live name override (`R8_H20-P3-05`); (6) `SectWorksSection` dial max `4.0` vs `compact_keeper` `1.0` is now authoritatively emitted by `5C` (`IC-W15-M4-04`, `R8_H20-P2-07`).
  - **Sibling sweep:** Checked `isSectLeadRank` (`sect_helpers.ts:281`) — also imported by `ProvinceWorksTab.tsx`; fixed together with `RC15-8C-P1-05` via explicit `isSectGreatProjectLeaderRank` (`tong_chu | pho_tong_chu | thai_thuong | truong_lao`) vs `canonicalSectLadderRank` matching Rust `sects_politics.rs:25-32`!
  - **Structural fix design:**
    1. `sect/route.tsx`: pass `atSectHq={atSectHq}` (NOT `atSectSeat`!) and `playerContrib={data.player_contribution ?? null}`, `playerStanding={data.player_standing ?? null}` (`IC-W15-M4-04`) to `<SectTreasuryShop>`; compute `canDiplomacy` (canonical `truong_lao | tong_chu`, including `thai_thuong`/`retired_head`/`khach_khanh`) AND `canRallyBanner` (canonical `noi_mon | truong_lao | tong_chu`, including `chan_truyen`/`chap_su`) AND `anyActiveWar = data.diplomacy.some(r => r.status === "war")`.
    2. `SectTreasuryShop.tsx`: rename prop to `atSectHq` (requiring HQ with clear notice at branch halls); apply rank/standing/contrib/realm/skill eligibility & `req_standing` display to Formation Diagrams (matching `actions/sects_shop.rs:15-58` & `world_misc_sect.rs:206-238`).
    3. `SectActionDialogs.tsx`: gate `Ally` on `!anyActiveWar`, gate `Rally Banner` on `canRallyBanner`, and in `filterPetitionAggressors` require `rel.sect_kind === "great"` AND `(rel.compact_breach ?? 0) >= 1.5` (`IC-W15-M4-04`).
    4. `use_sect_catalog.ts`: apply `resolveSectCacheOnWorldEpoch(lastEpochRef.current, worldResetEpoch, liveSects)` synchronously during render (preventing 1-frame stale render and stale re-seeding) and prefer live `SectView` metadata over static fallback when present.
- **Writable Files (`8C`):** `v2/apps/web/src/ui/windows/sect/route.tsx`, `v2/apps/web/src/ui/windows/sect/SectTreasuryShop.tsx`, `v2/apps/web/src/ui/windows/sect/SectActionDialogs.tsx`, `v2/apps/web/src/ui/windows/sect/SectWorksSection.tsx`, `v2/apps/web/src/ui/windows/sect/sect_helpers.ts`, `v2/apps/web/src/ui/windows/sect/use_sect_catalog.ts`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8c_windows_world.test.ts`):**
  1. At branch hall (`atSectHq: false, atBranchHall: true`): assert `SectTreasuryShop` disables Buy/Study/Learn/Starter buttons and displays HQ-required notice.
  2. `thai_thuong` & `retired_head` -> `canDiplomacy === true`; `noi_mon` & `chan_truyen` -> `canDiplomacy === false, canRallyBanner === true`; when `diplomacy` has war with Sect B, neutral Sect C's `Ally` button is DISABLED.
  3. `filterPetitionAggressors` rejects `sect_kind: "minor"` and `compact_breach: 1.2`, accepts `sect_kind: "great", compact_breach: 1.5`.
  4. Bumping `worldResetEpoch` synchronously returns `{}` from `useSectCatalogData` on the exact reset render.

### `RC15-8C-P1-05` [P1] `[REGRESSION / PRE-EXISTING]` `provinces`: Fix `fund_building` `#idx`-stripped ID (`IC-W15-M4-05`), exact-site/founder/rank Great Project gates, and synthetic `PlaceLandPlate`
- **Merged Raw IDs:** `R8-N20-P1-09`, `R8_H20-P1-01`, `R8-N20-P3-05`
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) `views/world.rs:492` emitted `format!("{kind}#{idx}")` for array-encoded buildings, which `provinces/route.tsx:498` forwarded raw to `abode_op("fund_building")` where `abode_formations.rs:342` rejected `#idx` with `unknown_building` (both `5C`/`5A` and `8C` now strip `#idx` cleanly per `IC-W15-M4-05`!); (2) `ProvinceWorksTab.tsx:136-155` approximated `canContribute = playerInProvince || ownsProvince` and `canManageAccess = ownsProvince && playerIsLead` because `GreatProjectSummaryDto` lacked `place_id`, `owner_player_id`, and `founder_sect_id` (now added by `IC-W15-M4-05`!) and `isSectLeadRank` inverted `pho_tong_chu` vs `retired_head` relative to `world_misc_travel.rs:404`; (3) `provinces/route.tsx:396-416` constructed a synthetic `PlaceDetailView` with hardcoded `hall_of: null` and redundant casts (`R8-N20-P3-05`).
  - **Sibling sweep:** Checked `asset_resolvers.ts:435` (`resolveBuildingIcon` also missed `#idx` — fixed in `8A` `RC15-8A-P3-01`!).
  - **Structural fix design:**
    1. `provinces/route.tsx` *(562 LOC)*: strip `/#\d+$/` from `buildingId` before dispatching `abode_op("fund_building")` (`IC-W15-M4-05`); fetch/pass player `location_id`, `home_id`, `person_id`, `sect_id`, `sect_rank_id` to `ProvinceWorksTab`; remove redundant casts and load real `PlaceDetailView` (or preserve `hall_of`) for `PlaceLandPlate`.
    2. `ProvinceWorksTab.tsx` + `sect_helpers.ts`: compute `canContribute = (playerLocationId === gp.place_id) || (playerHomeId === gp.place_id) || (gp.owner_player_id === playerId) || (playerSectId !== null && gp.founder_sect_id === playerSectId)` (matching `story_life.rs:82-98` 1:1!) and `canManageAccess = (gp.owner_player_id === playerId) || (isGpSectLeader(rank) && (ownsProvince || gp.founder_sect_id === playerSectId))` where `isGpSectLeader` matches `tong_chu | pho_tong_chu | thai_thuong | truong_lao` (matching `world_misc_travel.rs:404-420` 1:1!).
- **Writable Files (`8C`):** `v2/apps/web/src/ui/windows/provinces/route.tsx`, `v2/apps/web/src/ui/windows/provinces/ProvinceWorksTab.tsx`, `v2/apps/web/src/ui/windows/sect/sect_helpers.ts`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8c_windows_world.test.ts`):**
  1. Click `Fund` on `building.id = "spirit_fields#0"` -> assert dispatched `abode_op` has `work_id: "spirit_fields"`.
  2. Player at another place in the same province (`playerLocationId !== gp.place_id`, non-founder, non-member) -> `Fund`/`Pledge`/`Repair` DISABLED; remote personal founder (`gp.owner_player_id === playerId`) -> BOTH `Fund` AND `Toggle Access` ENABLED; `pho_tong_chu` -> `Toggle Access` ENABLED; `retired_head` (non-founder) -> DISABLED.

### `RC15-8C-P1-06` [P1] `[REGRESSION]` `succession`: Fix `BREAKTHROUGH_TEMPLATE_TOKENS` (`ngung_nguyen_dan`, `hoa_anh_dan`) & consume `ItemCardDto.{lost,planted,is_bt,tier}` (`IC-W15-M4-01`)
- **Merged Raw IDs:** `R8-N20-P1-10`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `use_succession_inventory.ts:21-46` misspelled Core Formation & Nascent Soul breakthrough pill template IDs as `"ket_dan_dan"` and `"nguyen_anh_dan"` instead of `assets/data/items_recipes.json`'s canonical `"ngung_nguyen_dan"` and `"hoa_anh_dan"`, checked `ItemCardDto` fields (`lost`, `planted`, `is_bt`) that Rust didn't emit yet (`IC-W15-M4-01` now emits them + `tier`!), and omitted Rust `estate.rs:94-95`'s `matches!(kind, "cong_phap" | "manual") && tier > heir_realm + 1` exclusion.
  - **Sibling sweep:** Verified `tribulation_logic.ts` (`BREAKTHROUGH_PILL_IDS`) already uses the correct canonical 4 IDs (`truc_co_dan`, `ngung_nguyen_dan`, `hoa_anh_dan`, `hoa_than_dan`); only `use_succession_inventory.ts` had the typo.
  - **Structural fix design:** Update `BREAKTHROUGH_TEMPLATE_TOKENS` in `use_succession_inventory.ts` to `["truc_co_dan", "ngung_nguyen_dan", "hoa_anh_dan", "hoa_than_dan", "pha_canh", "breakthrough"]`; filter out `it.lost === true`, `it.planted === true`, `it.is_bt === true`, and pass selected heir's `heirRealmIndex` from `succession/route.tsx` to exclude `("cong_phap" | "manual") && (it.tier ?? 0) > heirRealmIndex + 1`.
- **Writable Files (`8C`):** `v2/apps/web/src/ui/windows/succession/use_succession_inventory.ts`, `v2/apps/web/src/ui/windows/succession/route.tsx`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8c_windows_world.test.ts`):**
  1. Assert `isEstateTransferableHeirloom` returns `false` for `ngung_nguyen_dan`, `hoa_anh_dan`, `lost: true`, `planted: true`, `is_bt: true`, and a Tier-4 manual for a Realm-0 heir (`4 > 0 + 1`), and `true` for an unbound Tier-1 artifact.

### `RC15-8C-P1-07` [P1] `[REGRESSION]` 3-Browser Smoke Runner: Fix tribulation aura-preview click trap, `way_glimpse` (`dao_do`) blocker resolution, and `btn-perk-claim-*` selector
- **Merged Raw IDs:** `R8-N20-P1-11`, `R8_H20-P1-02`, `R8-N20-P3-03`
- **Root-Cause Diagnosis:**
  - **Why it happened:** Post-`7e97463e8`, `smoke_3browser_helpers.mjs:507-516` used overly broad `'button[data-testid^="btn-tribulation-"]:not([disabled])'` which matched header cosmetic button `btn-tribulation-preview-aura` FIRST in DOM order (stalling the smoke run for 10 s until timeout!), clicked `[data-testid="event-payload-way-glimpse"] button` which navigates to `[data-fullscreen-kind="dao_do"]` without resolving `way_glimpse` (unhandled by runner!), and used exact `[data-testid="btn-perk-claim"]` instead of prefix `[data-testid^="btn-perk-claim-"]`.
  - **Sibling sweep:** Verified `wave4_windows_2b.spec.ts:153` explicitly tests `btn-tribulation-preview-aura` intentionally; only `smoke_3browser_helpers.mjs` & `smoke_3browser_runner.mjs` had the auto-resolver traps.
  - **Structural fix design:**
    1. In `smoke_3browser_helpers.mjs` *(569 LOC)*: replace the tribulation selector with explicit action selectors (`[data-testid="btn-tribulation-claim-reward"]:not([disabled])`, `[data-testid="btn-tribulation-attempt"]:not([disabled])`, excluding `btn-tribulation-preview-aura`!); fix `[data-testid^="btn-perk-claim-"]:not([disabled])`; add a `[data-fullscreen-kind="dao_do"]` way-glimpse modal branch (`[data-testid="way-glimpse-modal"] button[data-testid^="btn-glimpse-"]:not([disabled])` + close/back when done).
    2. In `smoke_3browser_runner.mjs`: include `[data-testid="way-glimpse-modal"]` / `[data-fullscreen-kind="dao_do"]` in `blockerSelectors` / `waitForStableHudAfterAdvance` recovery loop.
- **Writable Files (`8C`):** `v2/apps/web/scripts/smoke_3browser_helpers.mjs`, `v2/apps/web/scripts/smoke_3browser_runner.mjs`
- **Mandatory Regression Test Spec (`v2/apps/web/tests/wave15_8c_windows_world.test.ts`):**
  1. Unit-test `resolveBlockingModalInDoc` against a mock DOM containing `btn-tribulation-preview-aura` before `btn-tribulation-claim-reward` -> assert it clicks `btn-tribulation-claim-reward` (NEVER `btn-tribulation-preview-aura`).
  2. Unit-test `resolveBlockingModalInDoc` on `perk-picker` (`btn-perk-claim-p1`) and `dao_do` `way-glimpse-modal` -> assert exact claim/glimpse buttons are clicked.

### `RC15-8C-P2-01` [P2] `[REGRESSION / PRE-EXISTING]` `8C` world-window correctness cluster (`character_finder`, `quests`, `codex`, `relationships`)
- **Merged Raw IDs:** `R8-N20-P2-06`, `R8-N20-P2-08`, `R8-N20-P2-09`, `R8-N20-P2-10`, `R8_H20-P2-04`, `R8_H20-P2-05`
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) `character_finder/route.tsx:88-116` embedded `:init` and `sect_count` into `worldKey` (wiping pages on initial resolve and whenever a sect forms/falls!) and omitted clearing `watchedIds` on `worldResetEpoch`; (2) `quests/route.tsx:135,314` didn't deduplicate `Ask for Work` `(board_id, offer_id)` offers (also fixed in `5C` by `IC-W15-M4-06(c)`) or filter `!r.is_beast` on fallback issuers; (3) `codex/route.tsx:55,70` omitted `useResolvedSection`/`useResolvedSubject`; (4) `relationships/tie_logic.ts:13-45` gated `canAdoptTieDisciple` on `target_realm_index > subjectRealmIndex` (which Rust `sects.rs:423-482` NEVER checks!) while ignoring `tie.target_age`, `tie.co_residing` (BOTH already on `TieRowDto`!), `target_sect_id`, and `has_conflicting_pin` (`IC-W15-M4-06` adds the last two!), and `relationships/route.tsx:197` disabled only the clicked `TieCard` instead of all sibling cards while `busyTieId !== null`.
  - **Sibling sweep:** Checked `useResolvedSection` across all 24 windows — `codex` (`8C`) and 4 `8B` routes (`RC15-8B-P3-01`) were the exact 5 gaps.
  - **Structural fix design:**
    1. `character_finder/route.tsx`: key `worldKey` strictly on `String(worldResetEpoch)` (eliminating `:init` and `sect_count` wipes) and synchronously clear `watchedIds` on `worldResetEpoch` change.
    2. `quests/route.tsx`: deduplicate `board_offers` by `${offer.board_id}:${offer.offer_id}` defensively and filter `!r.is_beast` in the fallback issuer list.
    3. `codex/route.tsx`: adopt `useResolvedSection("codex", section)` and `useResolvedSubject("codex", subject)`.
    4. `relationships/{route.tsx,tie_logic.ts}`: remove the bogus `realm_index` check in `canAdoptTieDisciple`; check `tie.co_residing`, `tie.target_age !== null && subjectAge !== null && tie.target_age < subjectAge`, `(tie.target_sect_id === null || tie.target_sect_id === subjectSectId)`, and `!tie.has_conflicting_pin` (`IC-W15-M4-06`); pass `busy={locked || busyTieId !== null}` to every `<TieCard>`.
- **Writable Files (`8C`):** `v2/apps/web/src/ui/windows/character_finder/route.tsx`, `v2/apps/web/src/ui/windows/quests/route.tsx`, `v2/apps/web/src/ui/windows/codex/route.tsx`, `v2/apps/web/src/ui/windows/relationships/route.tsx`, `v2/apps/web/src/ui/windows/relationships/tie_logic.ts`

### `RC15-8C-P2-02` [P2] `[PRE-EXISTING]` Expose `enter_evergreen_tournament` & `pin_sovereign_priority` (`C04-01`) and localize `{query.error}` across all 15 `8C` windows
- **Merged Raw IDs:** `R8_H20-P2-10` *(+ `C04-01` Economy/Sect slice + `R8-N20-P2-11` `8C` window banners)*
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) `enter_evergreen_tournament` (`actions/world_misc.rs:229`, v1 `economy_window.gd:3849`) and `pin_sovereign_priority` (`actions/world_misc.rs:214`, v1 `sect_window.gd:3530`) lacked Web UI buttons; (2) all 15 `8C` window routes rendered raw `{query.error}` verbatim instead of formatting through `formatUserCommandError` (`window_runtime.ts` preserves `errorCode` in `RC15-8A-P2-06`).
  - **Sibling sweep:** Covers all 15 `8C` routes (`auction`, `barter`, `character_finder`, `codex`, `economy`, `market`, `news`, `provinces`, `quests`, `rankings`, `relationships`, `sect`, `succession`, `wiki`, `world_legends`); the 9 `8B` routes are covered in `RC15-8B-P2-02`.
  - **Structural fix design:** Add `Enter Evergreen Tournament` (`world_misc_op`, `op: "enter_evergreen_tournament"`) in `economy/route.tsx` (and/or `news/route.tsx`) and `Pin Sovereign Priority` (`world_misc_op`, `op: "pin_sovereign_priority"`) in `sect/SectWorksSection.tsx` (for sovereign/elder sect leaders); route every `{query.error}` alert banner across all 15 `8C` routes through `formatUserCommandError`.
- **Writable Files (`8C`):** `v2/apps/web/src/ui/windows/{auction,barter,character_finder,codex,economy,market,news,provinces,quests,rankings,relationships,sect,succession,wiki,world_legends}/route.tsx`, `v2/apps/web/src/ui/windows/sect/SectWorksSection.tsx`

### `RC15-8C-P3-01` [P3] `[PRE-EXISTING / REGRESSION]` `8C` polish & test hardening (`useWindowRuntimeEpoch`, dynamic Y200 spec count, `codex`/`economy`/`rankings`/`news`/`world_legends`, and `--ttd-text-*` font tokens)
- **Merged Raw IDs:** `R8-N20-P3-02` *(8C slice)*, `R8-N20-P3-04`, `R8_H20-P3-04`, `R8_H20-P3-06`, `R8_H20-P3-07`, `R8_H20-P3-08`, `H19-17` *(`rankings` subject slice)* + `8C` hardcoded `px` / `< 11px` font sweep
- **Root-Cause Diagnosis:**
  - **Why it happened:** (1) `market`, `auction`, and `succession` used `useSimSession().revision` instead of `useWindowRuntimeEpoch().revision`; (2) `wave4_windows_2b.spec.ts:104` hardcoded Y200 living count `"5,112"` and skipped sub-tab & `zh_CN` assertions; (3) `CodexTabs.tsx:59` marked suffix-less rows unlocked by default; `EconomySubTabs.tsx:37` omitted `member_count` from `SectTreasuryLike`; `rankings/route.tsx` ignored `subject` (`person_id` highlight); `news_helpers.ts` / `world_legends_helpers.ts` omitted minor v1 filter/tab labels; (4) 15 `8C` files (`market/*`, `sect/*`, `wiki/*`, `rankings/route.tsx`) contained 154 hardcoded `fontSize: 10..22` literals bypassing `--ttd-ui-scale`.
  - **Sibling sweep:** Completes the 24-window sweeps for `useWindowRuntimeEpoch`, `--ttd-text-*` scaling, and `subject` handling.
  - **Structural fix design:** Switch `market`/`auction`/`succession` to `useWindowRuntimeEpoch().revision`; read dynamic `fixtureLiving` from `y200_prestate.json` and add sub-tab + `zh_CN` assertions in `wave4_windows_2b.spec.ts`; check explicit unlock marker in `CodexTabs.tsx`; display `member_count` in `EconomySubTabs.tsx`; highlight matching `subject` row in `rankings/route.tsx`; avoid raw `P123` ID fallback in `news/route.tsx` when label missing and add `personal`/`chronicles` filter support where emitted; replace hardcoded numeric `fontSize` in `market/*`, `sect/*`, `wiki/*`, `rankings/route.tsx` with `var(--ttd-text-*)`.
- **Writable Files (`8C`):** `v2/apps/web/src/ui/windows/codex/CodexTabs.tsx`, `v2/apps/web/src/ui/windows/economy/EconomySubTabs.tsx`, `v2/apps/web/src/ui/windows/news/news_helpers.ts`, `v2/apps/web/src/ui/windows/world_legends/world_legends_helpers.ts`, `v2/apps/web/src/ui/windows/market/{MarketDetailPane.tsx,MarketHeaderBar.tsx,MarketListPane.tsx,market_helpers.ts}`, `v2/apps/web/src/ui/windows/sect/SectGreatList.tsx`, `v2/apps/web/src/ui/windows/wiki/{WikiEntryDetail.tsx,wiki_helpers.ts}`, `v2/apps/web/tests/wave4_windows_2b.spec.ts`, `v2/apps/web/tests/wave15_8c_windows_world.test.ts` *(new)*

---

## 8. Rejected / False Positive / Not-M4 / Exclusions Ledger

| Raw ID | Disposition | Live Verification Proof |
|---|---|---|
| `R8_H17-P3-05` | **REJECTED-FP** | Verified in `assets/l10n/ui/{en,vi}.po` (`L3429,3432,13958,13961`) and `v2/apps/web/src/l10n/markup.ts:138-151`: the 4 strings (`"[i] Origin split: ..."`, `"[i] Ambush/Blind preset is unset..."`, etc.) use `[i] ` as a literal ASCII info-icon marker (`ⓘ`), NOT an unclosed BBCode italic tag. `parseMarkup` intentionally emits unclosed `[i]` as literal text. |
| `R8_H18-P3-14` | **NOT-M4 (Rust gap)** | Verified live: `ObserverJournalOverlay.tsx:56-68,480` renders all 10 `JOURNAL_MILESTONES` from `ObserverDashboardView.milestones`, and `views/observer_god.rs:522` reads `obs_state.get("milestones")`/`"observer_milestones"`. No Rust world/ticker writer populates `observer_milestones` yet — zero Web UI defect. Logged for M2/M3 visibility. |
| `H19-17` *(EN label slice only)* | **PARTIAL-REJECT** | `CharacterOverviewTab.tsx:233,409` keeping `"THIÊN PHÚ"` / `"LINH CĂN"` in EN mode conforms to standing rule `han-viet-terminology.md` and v1 visual layout. The valid `rankings` subject & `wave4_windows_2a.spec.ts` headroom/coverage parts are kept in `RC15-8C-P3-01` & `RC15-8B-P3-01`. |
| `C04-02`, `C04-05`, `C04-09`, `C04-10`, `C04-12` | **M3-OWNED (5)** | Locked with `@r8c-m3-sess-edge` (#297): Desktop Electron main process (`v2/apps/desktop/src/main/{sim-process.js,settings-store.ts,sim-control.js,sim-broker.ts}`). M4 mirrors `C04-05` `"fullscreen"` default under `IC-W15-M4-07`. |
| `C04-14` | **M1-OWNED (1)** | Locked with `@r8c-m1-found-rules` (#299): `v2/crates/sim-api/src/settings.rs`. M4 `8A` mirrors `outliner_open: true` and additive fields under `IC-W15-M1-SETTINGS`. |
| Deliberate Exclusions | **EXCLUDED (Clean)** | `zh_CN.po` (never edited by M4), `elem_{hu_khong,huyet}_cb.png`, desktop RSS `< 1400 MiB`, generated `crates/sim-api/bindings/Command.ts` (746 LOC). |

---

## 9. Disjoint Writable File Manifest & 600-LOC Headroom Guard (ZERO Overlap Across All Lanes)

> **Hard Rule:** Every `.ts`/`.tsx`/`.mjs` source & test file under `v2/apps/web/` MUST remain `<= 600` LOC with `0` CR bytes, `0` raw `#hex` outside `theme/**`, `0` `as any`, and `0` `three` imports in `ui/**`. Files marked **`[HOT]`** are currently `>= 550` LOC — implementers MUST keep edits net-neutral or extract into the named new helper modules.

### Sub-Lane `7A` (14 files)
- `v2/apps/web/src/render/webgl_host.ts`
- `v2/apps/web/src/render/map/map_alive_accents.ts`
- `v2/apps/web/src/render/map/map_essence_weave_shader.ts`
- `v2/apps/web/src/render/map/map_host.ts`
- `v2/apps/web/src/render/map/map_input.ts`
- `v2/apps/web/src/render/map/map_labels.ts`
- `v2/apps/web/src/render/map/map_palettes.ts` `[HOT: 556 LOC]`
- `v2/apps/web/src/render/map/map_progressive_cache.ts`
- `v2/apps/web/src/render/map/map_scene.ts` `[HOT: 585 LOC]`
- `v2/apps/web/src/render/map/map_terrain_shader.ts`
- `v2/apps/web/src/ui/hud/MapBottomBar.tsx`
- `v2/apps/web/src/ui/hud/MapLensPopover.tsx`
- `v2/apps/web/src/ui/overlays/MapContextMenu.tsx` `[HOT: 552 LOC]`
- `v2/apps/web/tests/wave15_7a_map.test.ts` *(new)*

### Sub-Lane `7B` (30 files)
- `v2/apps/web/src/render/fight/fight_scene.ts` `[HOT: 592 LOC]`
- `v2/apps/web/src/render/fight/fight_scene_layers.ts`
- `v2/apps/web/src/render/fight/fight_scene_stage.ts`
- `v2/apps/web/src/render/fight/fighter_visual.ts`
- `v2/apps/web/src/render/fight/flash_safety.ts`
- `v2/apps/web/src/render/fight/persistent_layer.ts`
- `v2/apps/web/src/render/fight/rigs.ts`
- `v2/apps/web/src/render/fight/vfx_beats.ts`
- `v2/apps/web/src/render/fight/vfx_flipbook_eval.ts`
- `v2/apps/web/src/render/fight/vfx_timeline.ts` `[HOT: 567 LOC]`
- `v2/apps/web/src/render/fight/vfx_timeline_scan.ts`
- `v2/apps/web/src/render/fight/shaders/backdrop_and_ui.ts`
- `v2/apps/web/src/render/fight/shaders/index.ts`
- `v2/apps/web/src/render/fight/shaders/strokes_and_proj.ts`
- `v2/apps/web/src/render/dao_do/dao_events.ts`
- `v2/apps/web/src/render/dao_do/dao_scene.ts` `[HOT: 561 LOC]`
- `v2/apps/web/src/render/dao_do/medallion_atlas.ts` `[HOT: 597 LOC]`
- `v2/apps/web/src/render/dao_do/node_mesh.ts`
- `v2/apps/web/src/render/fx/non_combat_catalog.ts`
- `v2/apps/web/src/render/fx/non_combat_fx.ts` `[HOT: 599 LOC]`
- `v2/apps/web/src/render/fx/non_combat_fx_canvas.ts`
- `v2/apps/web/src/render/fx/non_combat_fx_dom.ts`
- `v2/apps/web/src/audio/MusicPlayerWidget.tsx`
- `v2/apps/web/src/audio/audio_runtime.ts`
- `v2/apps/web/src/audio/combat_row_state.ts`
- `v2/apps/web/src/audio/music_director.ts` `[HOT: 590 LOC]`
- `v2/apps/web/src/audio/sfx_cache.ts`
- `v2/apps/web/src/audio/sfx_loader.ts`
- `v2/apps/web/src/audio/sfx_mixer.ts` `[HOT: 550 LOC]`
- `v2/apps/web/tests/wave15_7b_vfx_audio.test.ts` *(new)*

### Sub-Lane `8A` (50 files)
- `v2/apps/web/src/App.tsx` `[HOT: 569 LOC]`
- `v2/apps/web/src/client/electron_client.ts` `[HOT: 584 LOC]`
- `v2/apps/web/src/client/port_protocol_helpers.ts`
- `v2/apps/web/src/client/wasm_worker.ts`
- `v2/apps/web/src/client/wasm_worker_helpers.ts`
- `v2/apps/web/src/theme/rosewood.css`
- `v2/apps/web/src/theme/rosewood_kit.css`
- `v2/apps/web/src/l10n/po_parser.ts`
- `v2/apps/web/src/ui/shell/ShellWindowHosts.tsx` `[HOT: 557 LOC]`
- `v2/apps/web/src/ui/shell/WindowIconRail.tsx`
- `v2/apps/web/src/ui/shell/app_shell_helpers.ts`
- `v2/apps/web/src/ui/shell/full_screen_host.ts`
- `v2/apps/web/src/ui/shell/session_ops.ts`
- `v2/apps/web/src/ui/shell/shell_nav_effects.ts`
- `v2/apps/web/src/ui/hud/AlertRow.tsx`
- `v2/apps/web/src/ui/hud/ObserverHudSuite.tsx`
- `v2/apps/web/src/ui/hud/ProvinceLedgerPanel.tsx`
- `v2/apps/web/src/ui/hud/session_mutation_queue.ts`
- `v2/apps/web/src/ui/hud/use_shell_hotkeys.ts`
- `v2/apps/web/src/ui/hud/use_shell_media.ts`
- `v2/apps/web/src/ui/hud/use_world_session.ts` `[HOT: 573 LOC]`
- `v2/apps/web/src/ui/input/UncontrolledTextInput.tsx`
- `v2/apps/web/src/ui/input/input_guards.ts`
- `v2/apps/web/src/ui/outliner/OutlinerPanel.tsx`
- `v2/apps/web/src/ui/components/WindowTooltipPortal.tsx`
- `v2/apps/web/src/ui/components/asset_resolvers.ts`
- `v2/apps/web/src/ui/components/window_runtime.ts` `[HOT: 587 LOC]`
- `v2/apps/web/src/ui/components/window_runtime_helpers.ts`
- `v2/apps/web/src/ui/overlays/EventDialogueModal.tsx` `[HOT: 558 LOC]`
- `v2/apps/web/src/ui/overlays/EventModalSections.tsx`
- `v2/apps/web/src/ui/overlays/GameMenuAudioStrip.tsx`
- `v2/apps/web/src/ui/overlays/GameMenuOverlay.tsx` `[HOT: 582 LOC]`
- `v2/apps/web/src/ui/overlays/GodModeDrawer.tsx` `[HOT: 567 LOC]`
- `v2/apps/web/src/ui/overlays/HudOverlaysMount.tsx` `[HOT: 561 LOC]`
- `v2/apps/web/src/ui/overlays/PerkPickerOverlay.tsx`
- `v2/apps/web/src/ui/overlays/PlacesPanelOverlay.tsx` `[HOT: 559 LOC]`
- `v2/apps/web/src/ui/overlays/TitleNewGameModal.tsx`
- `v2/apps/web/src/ui/overlays/event_modal_helpers.ts`
- `v2/apps/web/src/ui/overlays/game_menu_storage.ts`
- `v2/apps/web/src/ui/overlays/hud_overlays_helpers.ts`
- `v2/apps/web/src/ui/overlays/hud_overlays_observer.tsx`
- `v2/apps/web/src/ui/overlays/places_discovery_section.tsx` *(new)*
- `v2/apps/web/src/ui/settings/SettingsModal.tsx` `[HOT: 575 LOC]`
- `v2/apps/web/src/ui/settings/settings_helpers.ts`
- `v2/apps/web/src/ui/tooltip/TooltipLayer.tsx`
- `v2/apps/web/src/ui/tooltip/tooltip_layout.ts`
- `assets/l10n/ui/en.po` *(NEVER `zh_CN.po`!)*
- `assets/l10n/ui/vi.po` *(NEVER `zh_CN.po`!)*
- `v2/apps/web/tests/wave15_8a_shell_overlays.test.ts` *(new)*
- `v2/apps/web/tests/wave15_8a_settings_hotkeys.test.ts` *(new)*
*(All 50 files strictly disjoint from `7A`, `7B`, `8B`, `8C`, and M1–M3)*

### Sub-Lane `8B` (38 files)
- `v2/apps/web/src/ui/windows/abode/AbodeHeaderActions.tsx`
- `v2/apps/web/src/ui/windows/abode/AbodeWorksSection.tsx`
- `v2/apps/web/src/ui/windows/abode/route.tsx`
- `v2/apps/web/src/ui/windows/beasts/BeastsTab.tsx`
- `v2/apps/web/src/ui/windows/beasts/InsectsTab.tsx`
- `v2/apps/web/src/ui/windows/beasts/beasts_logic.ts`
- `v2/apps/web/src/ui/windows/beasts/route.tsx`
- `v2/apps/web/src/ui/windows/character/CharacterCongPhapEditor.tsx`
- `v2/apps/web/src/ui/windows/character/CharacterInteractTab.tsx`
- `v2/apps/web/src/ui/windows/character/CharacterOverviewTab.tsx` `[HOT: 558 LOC]`
- `v2/apps/web/src/ui/windows/character/CharacterPortraitFrame.tsx`
- `v2/apps/web/src/ui/windows/character/CharacterTabs.tsx`
- `v2/apps/web/src/ui/windows/character/character_helpers.ts`
- `v2/apps/web/src/ui/windows/character/character_interact_catalog.ts` *(new)*
- `v2/apps/web/src/ui/windows/character/route.tsx`
- `v2/apps/web/src/ui/windows/dao_do/DaoDoScreen.tsx` `[HOT: 554 LOC]`
- `v2/apps/web/src/ui/windows/dao_do/DaoDoSeedsBenchmarkPanel.tsx`
- `v2/apps/web/src/ui/windows/dao_do/SideTreePanel.tsx`
- `v2/apps/web/src/ui/windows/dao_do/WayGlimpseModal.tsx`
- `v2/apps/web/src/ui/windows/dao_do/WayPanel.tsx`
- `v2/apps/web/src/ui/windows/dao_do/dao_filters.ts`
- `v2/apps/web/src/ui/windows/fight/FightScreen.tsx` `[HOT: 568 LOC]`
- `v2/apps/web/src/ui/windows/fight/FormationBoard.tsx` `[HOT: 557 LOC]`
- `v2/apps/web/src/ui/windows/fight/formation_prep_helpers.ts` *(new)*
- `v2/apps/web/src/ui/windows/fight/use_fight_session.ts`
- `v2/apps/web/src/ui/windows/inventory/InventoryDetailPane.tsx`
- `v2/apps/web/src/ui/windows/inventory/inventory_helpers.ts`
- `v2/apps/web/src/ui/windows/inventory/inventory_logic.ts`
- `v2/apps/web/src/ui/windows/inventory/route.tsx`
- `v2/apps/web/src/ui/windows/refining/RefiningItemsTab.tsx`
- `v2/apps/web/src/ui/windows/refining/RefiningKilnAndNamedTab.tsx`
- `v2/apps/web/src/ui/windows/refining/route.tsx`
- `v2/apps/web/src/ui/windows/talismans/TalismanArsenalTab.tsx` `[HOT: 578 LOC]`
- `v2/apps/web/src/ui/windows/talismans/route.tsx`
- `v2/apps/web/src/ui/windows/tribulation/TribulationPrepControls.tsx`
- `v2/apps/web/src/ui/windows/tribulation/route.tsx` `[HOT: 560 LOC]`
- `v2/apps/web/src/ui/windows/tribulation/tribulation_logic.ts`
- `v2/apps/web/tests/wave15_8b_windows_core.test.ts` *(new; `wave4_windows_2a.spec.ts` stays untouched at 594 LOC)*
*(All 38 files strictly disjoint from `7A`, `7B`, `8A`, `8C`, and M1–M3)*

### Sub-Lane `8C` (47 files)
- `v2/apps/web/src/ui/windows/auction/AuctionLiveStage.tsx`
- `v2/apps/web/src/ui/windows/auction/auction_helpers.ts`
- `v2/apps/web/src/ui/windows/auction/auction_logic.ts`
- `v2/apps/web/src/ui/windows/auction/route.tsx`
- `v2/apps/web/src/ui/windows/barter/barter_helpers.ts`
- `v2/apps/web/src/ui/windows/barter/barter_partner_panel.tsx` *(new)*
- `v2/apps/web/src/ui/windows/barter/route.tsx` `[HOT: 597 LOC — extract partner panel]`
- `v2/apps/web/src/ui/windows/character_finder/route.tsx` `[HOT: 559 LOC]`
- `v2/apps/web/src/ui/windows/codex/CodexTabs.tsx`
- `v2/apps/web/src/ui/windows/codex/route.tsx`
- `v2/apps/web/src/ui/windows/economy/EconomySubTabs.tsx`
- `v2/apps/web/src/ui/windows/economy/route.tsx`
- `v2/apps/web/src/ui/windows/market/MarketDetailPane.tsx`
- `v2/apps/web/src/ui/windows/market/MarketHeaderBar.tsx`
- `v2/apps/web/src/ui/windows/market/MarketListPane.tsx`
- `v2/apps/web/src/ui/windows/market/MarketNetworkTabs.tsx`
- `v2/apps/web/src/ui/windows/market/MarketSellTab.tsx`
- `v2/apps/web/src/ui/windows/market/MarketShadowDeskTab.tsx`
- `v2/apps/web/src/ui/windows/market/market_helpers.ts`
- `v2/apps/web/src/ui/windows/market/market_logic.ts`
- `v2/apps/web/src/ui/windows/market/route.tsx` `[HOT: 564 LOC]`
- `v2/apps/web/src/ui/windows/news/news_helpers.ts`
- `v2/apps/web/src/ui/windows/news/route.tsx`
- `v2/apps/web/src/ui/windows/provinces/ProvinceWorksTab.tsx`
- `v2/apps/web/src/ui/windows/provinces/route.tsx` `[HOT: 562 LOC]`
- `v2/apps/web/src/ui/windows/quests/route.tsx`
- `v2/apps/web/src/ui/windows/rankings/route.tsx`
- `v2/apps/web/src/ui/windows/relationships/route.tsx`
- `v2/apps/web/src/ui/windows/relationships/tie_logic.ts`
- `v2/apps/web/src/ui/windows/sect/SectActionDialogs.tsx`
- `v2/apps/web/src/ui/windows/sect/SectGreatList.tsx`
- `v2/apps/web/src/ui/windows/sect/SectTreasuryShop.tsx`
- `v2/apps/web/src/ui/windows/sect/SectWorksSection.tsx`
- `v2/apps/web/src/ui/windows/sect/route.tsx`
- `v2/apps/web/src/ui/windows/sect/sect_helpers.ts`
- `v2/apps/web/src/ui/windows/sect/use_sect_catalog.ts`
- `v2/apps/web/src/ui/windows/succession/route.tsx`
- `v2/apps/web/src/ui/windows/succession/use_succession_inventory.ts`
- `v2/apps/web/src/ui/windows/wiki/WikiEntryDetail.tsx`
- `v2/apps/web/src/ui/windows/wiki/route.tsx`
- `v2/apps/web/src/ui/windows/wiki/wiki_helpers.ts`
- `v2/apps/web/src/ui/windows/world_legends/route.tsx`
- `v2/apps/web/src/ui/windows/world_legends/world_legends_helpers.ts`
- `v2/apps/web/scripts/smoke_3browser_helpers.mjs` `[HOT: 569 LOC]`
- `v2/apps/web/scripts/smoke_3browser_runner.mjs`
- `v2/apps/web/tests/wave4_windows_2b.spec.ts`
- `v2/apps/web/tests/wave15_8c_windows_world.test.ts` *(new)*

---

## 10. 100% Raw-ID Accounting Table (All 14 Reports = 246 Raw Findings)

| # | Report | Raw ID | Raw Sev | Disposition / Canonical RC | Lane | Notes |
|---:|---|---|---|---|---|---|
| 1 | `R8_C01` | `R8_C01-P2-1` | P2 | `RC15-7B-P0-01` | `7B` | Upgraded into P0 flash-safety limiter family (76 additive afterglow flipbooks) |
| 2 | `R8_C01` | `R8_C01-P2-2` | P2 | `RC15-7B-P2-01` | `7B` | 128 tier-2 flipbooks skip first half (`afterglowProgress`) |
| 3 | `R8_C01` | `R8_C01-P2-3` | P2 | `RC15-7B-P0-01` | `7B` | Upgraded into P0 flash-safety family (early/unthrottled ward-shatter flash) |
| 4 | `R8_C01` | `R8_C01-P2-4` | P2 | `RC15-7B-P0-01` | `7B` | Upgraded into P0 flash-safety family (unthrottled tribulation bolt pillar) |
| 5 | `R8_C01` | `R8_C01-P2-5` | P2 | `RC15-7B-P2-01` | `7B` | Status aura misclassifications (`leaking_ward`, `bound`, `afraid`) & fixed 5 s |
| 6 | `R8_C01` | `R8_C01-P2-6` | P2 | `RC15-7A-P2-01` | `7A` | Dual-button release stuck drag (`map_input.ts` in `7A`; `dao_events.ts` slice in `RC15-7B-P2-02`) |
| 7 | `R8_C01` | `R8_C01-P3-1` | P3 | `RC15-7B-P0-01` | `7B` | Merged into P0 flash-safety family (`t+241ms` late flash reopen) |
| 8 | `R8_C01` | `R8_C01-P3-2` | P3 | `RC15-7A-P2-02` | `7A` | Lens `Shift+digit` blocked while `MapLensPopover` is open |
| 9 | `R8_C01` | `R8_C01-P3-3` | P3 | `RC15-7A-P1-02` | `7A` | Failed `paper_hi` chunk not retried under `reducedMotion` |
| 10 | `R8_C01` | `R8_C01-P3-4` | P3 | `RC15-7B-P2-02` | `7B` | Dao Do pulse preload empty callback delays loading overlay 10 s |
| 11 | `R8_C04` | `C04-01` | P1 | `RC15-8B-P1-08` | `8B` | 11+1 v1 actions partitioned cleanly (`8A` `RC15-8A-P1-11`, `8B` `RC15-8B-P1-08`, `8C` `RC15-8C-P2-02`) |
| 12 | `R8_C04` | `C04-02` | P2 | `M3-OWNED` | `6` | Locked #297 (`apps/desktop/src/main/sim-process.js`) |
| 13 | `R8_C04` | `C04-03` | P2 | `RC15-8A-P1-02` | `8A` | Dup of `R8_N18-P1-01` / `R8_H18-P1-01` |
| 14 | `R8_C04` | `C04-04` | P2 | `RC15-8A-P2-01` | `8A` | Failed web OPFS overwrite deletes previous save |
| 15 | `R8_C04` | `C04-05` | P2 | `M3-OWNED` | `6` | Locked #297 (`settings-store.ts`; M4 `8A` mirrors `window_mode: "fullscreen"` via `IC-W15-M4-07`) |
| 16 | `R8_C04` | `C04-06` | P2 | `RC15-8A-P2-01` | `8A` | Web client periodic/pagehide OPFS autosave ring |
| 17 | `R8_C04` | `C04-07` | P2 | `RC15-8A-P2-02` | `8A` | `F5`/`F9`/`Ctrl+S`/`Ctrl+L`/`Ctrl+F`/`Space`/`Enter` hotkeys |
| 18 | `R8_C04` | `C04-08` | P2 | `RC15-8B-P2-01` | `8B` | 28/36 `npc_interactions.json` verbs unreachable in `CharacterInteractTab` |
| 19 | `R8_C04` | `C04-09` | P3 | `M3-OWNED` | `6` | Locked #297 (`apps/desktop/src/main/sim-control.js:110` `patch:` vs `settings:`) |
| 20 | `R8_C04` | `C04-10` | P3 | `M3-OWNED` | `6` | Locked #297 (`settings-store.ts` audio defaults 100 vs 80) |
| 21 | `R8_C04` | `C04-11` | P3 | `RC15-8A-P1-02` | `8A` | Web forgets detected OS locale after partial display-pref save |
| 22 | `R8_C04` | `C04-12` | P3 | `M3-OWNED` | `6` | Locked #297 (`apps/desktop/src/main/sim-broker.ts` crash-cap respawn) |
| 23 | `R8_C04` | `C04-13` | P3 | `RC15-8A-P2-06` | `8A` | Raw English errors in `window_runtime.ts`, `use_world_session.ts`, `HudOverlaysMount.tsx`, `session_ops.ts` |
| 24 | `R8_C04` | `C04-14` | P3 | `M1-OWNED` | `1A` | Locked #299 (`sim-api/src/settings.rs` 7 v1 settings; M4 `8A` mirrors `outliner_open: true` & fields via `IC-W15-M1-SETTINGS`) |
| 25 | `R8_N15` | `R8_N15-P1-01` | P1 | `RC15-7A-P1-01` | `7A` | `WebGLHost.onContextRestored` active-scene guard & `reducedMotion` RAF leak |
| 26 | `R8_N15` | `R8_N15-P1-02` | P1 | `RC15-7A-P1-02` | `7A` | `MapProgressiveCache.loadChunk` omits wakeup on non-success exits |
| 27 | `R8_N15` | `R8_N15-P2-01` | P2 | `RC15-7A-P2-03` | `7A` | Asymmetric `zh_CN -> en/vi` label override |
| 28 | `R8_N15` | `R8_N15-P2-02` | P2 | `RC15-7A-P2-02` | `7A` | `MapLensPopover` standalone `Tab` trap steals focus from higher modals |
| 29 | `R8_N15` | `R8_N15-P2-03` | P2 | `RC15-7A-P2-02` | `7A` | `MapBottomBar` `+8px` offset & `MapLensPopover` static `bottom: 112px` |
| 30 | `R8_N15` | `R8_N15-P3-01` | P3 | `RC15-7A-P3-01` | `7A` | Lens legend/palette drift on `trade_routes`, `danger_beasts`, `great_projects` |
| 31 | `R8_N15` | `R8_N15-P3-02` | P3 | `RC15-7A-P1-01` | `7A` | `createMapLoopCoordinator.isOwned()` skips `isActiveScene` for `SpikeScene` |
| 32 | `R8_N15` | `R8_N15-P3-03` | P3 | `RC15-7A-P2-01` | `7A` | Canvas `wheel`/`pointerdown` omit `isMapInputBlocked()` & HUD-to-canvas RMB drag |
| 33 | `R8_N15` | `R8_N15-P3-04` | P3 | `RC15-7A-P3-02` | `7A` | `MapScene.dispose()` retains stale `hoverProvId`/`hasHover` |
| 34 | `R8_N15` | `R8_N15-P3-05` | P3 | `RC15-7A-P2-01` | `7A` | `MapContextMenu` window RMB tracker omits `pointercancel`/`blur` |
| 35 | `R8_H15` | `R8_H15-01` | P2 | `RC15-7A-P1-01` | `7A` | Dup of `R8_N15-P1-01` |
| 36 | `R8_H15` | `R8_H15-02` | P2 | `RC15-7A-P1-02` | `7A` | Off-screen `loading` chunks never aborted on pan / `hideAll()` |
| 37 | `R8_H15` | `R8_H15-03` | P3 | `RC15-7A-P3-02` | `7A` | `setSnapshot` misses same-`(year, season)` reset; expose `resetWorldEffects()` |
| 38 | `R8_H15` | `R8_H15-04` | P3 | `RC15-7A-P3-03` | `7A` | Defensive clamp for `pow(0.0, y)` in map GLSL shaders |
| 39 | `R8_H15` | `R8_H15-05` | P3 | `RC15-7A-P3-02` | `7A` | `MapContextMenu` async `finishMenuAction` lacks mount/openSeq guard |
| 40 | `R8_H15` | `R8_H15-06` | P3 | `RC15-7A-P2-02` | `7A` | Dup of `R8_N15-P2-03` (`MapLensPopover` static `bottom: 112`) |
| 41 | `R8_H15` | `R8_H15-07` | P3 | `RC15-7A-P3-01` | `7A` | Shared `legend_low_power` key & `legend_great_seat` VI drift (`IC-W15-M4-INT-01`) |
| 42 | `R8_N16` | `R8_N16-P0-01` | P0 | `RC15-7B-P0-01` | `7B` | Photosensitive `<= 3 flash/s` cap bypass (overlapping envelopes + `t+241ms` pop-in) |
| 43 | `R8_N16` | `R8_N16-P1-01` | P1 | `RC15-7B-P1-01` | `7B` | Calm KO `ward_shatter` 14-quad white glare hotspot |
| 44 | `R8_N16` | `R8_N16-P1-02` | P1 | `RC15-7B-P1-02` | `7B` | `MusicDirector.setPaused(false)` aborts `"after_the_tribulation_rain"` |
| 45 | `R8_N16` | `R8_N16-P1-03` | P1 | `RC15-7B-P1-02` | `7B` | `playSfx("tribulation_pass")` while muted stuck in storm pool |
| 46 | `R8_N16` | `R8_N16-P1-04` | P1 | `RC15-7B-P1-02` | `7B` | Pool switch while paused during silence gap stalls resume up to 12 s |
| 47 | `R8_N16` | `R8_N16-P1-05` | P1 | `RC15-7B-P1-03` | `7B` | `CombatRowTracker` talisman recast stacking & standing-ward drain order inversion |
| 48 | `R8_N16` | `R8_N16-P2-01` | P2 | `RC15-7B-P2-03` | `7B` | `MusicPlayerWidget` compact portal leak, `(44,12)` flash, missing dismiss |
| 49 | `R8_N16` | `R8_N16-P2-02` | P2 | `RC15-7B-P2-04` | `7B` | Cold-cache voice-stealing gaps across `AudioRuntime`/`CombatSfxMixer`/`AsyncSfxLoader` |
| 50 | `R8_N16` | `R8_N16-P2-03` | P2 | `RC15-7B-P2-02` | `7B` | `medallion_atlas.ts` `ImageBitmap` leak & unbounded `onDispose` closures |
| 51 | `R8_N16` | `R8_N16-P2-04` | P2 | `RC15-7B-P2-05` | `7B` | `non_combat_catalog.ts` `succession` strobe missing `flashClass: true` |
| 52 | `R8_N16` | `R8_N16-P3-01` | P3 | `RC15-7B-P0-01` | `7B` | `flash_safety.ts` `<` vs `>=` rolling-window boundary mismatch |
| 53 | `R8_N16` | `R8_N16-P3-02` | P3 | `RC15-7B-P2-04` | `7B` | `audioBufferBytes` `NaN` cache accounting poison |
| 54 | `R8_N16` | `R8_N16-P3-03` | P3 | `RC15-7B-P2-05` | `7B` | `NonCombatFxController` `data-fx-flipbook` attribute under `reducedMotion` |
| 55 | `R8_N16` | `R8_N16-P3-04` | P3 | `RC15-7B-P1-01` | `7B` | `PortraitCardVisual.pose()` passes unguarded `flashAmount` to `rimMat` |
| 56 | `R8_N16` | `R8_N16-P3-05` | P3 | `RC15-7B-P3-01` | `7B` | Direct `mount()` re-entry leaks & `FightScene.dispose()` stale `lastFrame` |
| 57 | `R8_N16` | `R8_N16-P3-06` | P3 | `RC15-7B-P3-01` | `7B` | Unused `aNodeGlyph`/`vGlyph` GPU buffer in `node_mesh.ts` |
| 58 | `R8_H16` | `R8_H16-P1-01` | P1 | `RC15-7B-P0-01` | `7B` | `FightScene` resets `wallFlashLimiter`, permitting `> 3 flash/s` wall-clock flashes |
| 59 | `R8_H16` | `R8_H16-P1-02` | P1 | `RC15-7B-P1-02` | `7B` | Dup/complement of `R8_N16-P1-02` (expired stinger fallthrough in `setPaused(false)`) |
| 60 | `R8_H16` | `R8_H16-P2-01` | P2 | `RC15-7B-P1-03` | `7B` | Dup of `R8_N16-P1-05` (`applyTalWard` duplicate stacking) |
| 61 | `R8_H16` | `R8_H16-P2-02` | P2 | `RC15-7B-P2-04` | `7B` | Dual `ActiveBufferTracker` allows 14 SFX voices (cap 8) + late-load `stopOldest` |
| 62 | `R8_H16` | `R8_H16-P2-03` | P2 | `RC15-7B-P2-03` | `7B` | Dup/complement of `R8_N16-P2-01` (hardcoded `zIndex: 45` tie + no dismiss) |
| 63 | `R8_H16` | `R8_H16-P2-04` | P2 | `RC15-7B-P2-04` | `7B` | `CombatSfxMixer.fireLayer` sync loader `onReady` + return double-play |
| 64 | `R8_H16` | `R8_H16-P2-05` | P2 | `RC15-7B-P2-02` | `7B` | Dup/complement of `R8_N16-P2-03` (`loadSheets` single-error abort + recycled leak) |
| 65 | `R8_H16` | `R8_H16-P3-01` | P3 | `RC15-7B-P2-05` | `7B` | `drawFlipbookCanvasFrame` `additive === false` `0.75` alpha dip |
| 66 | `R8_H16` | `R8_H16-P3-02` | P3 | `RC15-7B-P3-01` | `7B` | `FightScene.ensureTexture` evicts CPU image cache on fallback upload |
| 67 | `R8_H16` | `R8_H16-P3-03` | P3 | `RC15-7B-P1-01` | `7B` | Photosensitivity defense-in-depth shader & stage gates |
| 68 | `R8_H16` | `R8_H16-P3-04` | P3 | `RC15-7B-P2-04` | `7B` | Dup of `R8_N16-P3-02` (`audioBufferBytes` `NaN`) |
| 69 | `R8_H16` | `R8_H16-P3-05` | P3 | `RC15-7B-P2-04` | `7B` | `AsyncSfxLoader.getSync` leaks `readyCallbacks` on early return |
| 70 | `R8_H16` | `R8_H16-P3-06` | P3 | `RC15-7B-P1-02` | `7B` | `MusicDirector.onStingerTimeout` leaves stale `preferredTrackId` |
| 71 | `R8_H16` | `R8_H16-P3-07` | P3 | `RC15-7B-P2-05` | `7B` | `NonCombatFx` reducedMotion quota, backdrop calm & canvas error cleanup |
| 72 | `R8_H16` | `R8_H16-P3-08` | P3 | `RC15-7B-P2-01` | `7B` | `vfx_timeline_scan` stale absorb ripple on newly raised ward |
| 73 | `R8_H16` | `R8_H16-P3-09` | P3 | `RC15-7B-P2-02` | `7B` | `isRespecShrink` skips respec cue on full respec to 0 marks |
| 74 | `R8_N17` | `R8_N17-P1-01` | P1 | `RC15-8A-P1-01` | `8A` | `<main data-theme="rosewood">` resets `--ttd-ui-scale: 1` |
| 75 | `R8_N17` | `R8_N17-P1-02` | P1 | `RC15-8A-P1-04` | `8A` | Coalesced `updateFrontend` drains against stale `summaryFrontendRef` |
| 76 | `R8_N17` | `R8_N17-P1-03` | P1 | `RC15-8A-P1-05` | `8A` | `pendingConnectRestartPort` replaces live port with older closed port |
| 77 | `R8_N17` | `R8_N17-P1-04` | P1 | `RC15-8A-P1-05` | `8A` | `handleSharedSimPortMessage` closes `!restarted` rebind frames |
| 78 | `R8_N17` | `R8_N17-P1-05` | P1 | `RC15-8A-P1-07` | `8A` | Broken z-index ladder (`hud-stack: 42` over `drawer: 40` & `MapLensPopover: 42`) |
| 79 | `R8_N17` | `R8_N17-P1-06` | P1 | `RC15-8A-P1-08` | `8A` | `buildHigherSurfaceSelector()` omits drawer/banner; capture popovers steal `Escape` |
| 80 | `R8_N17` | `R8_N17-P1-07` | P1 | `RC15-8A-P1-06` | `8A` | Crash-restart `worldRestored: false` omits `bumpRevision()` after settings replay |
| 81 | `R8_N17` | `R8_N17-P1-08` | P1 | `RC15-8A-P1-08` | `8A` | `UncontrolledTextInput` IME `Escape` blurs & commits preedit text |
| 82 | `R8_N17` | `R8_N17-P2-01` | P2 | `RC15-8A-P1-08` | `8A` | `Escape` inside raw modal `<input>` closes modal without blurring first |
| 83 | `R8_N17` | `R8_N17-P2-02` | P2 | `RC15-8A-P1-02` | `8A` | Boot data/settings replay outside `mutationQueue` + Desktop IPC sync race |
| 84 | `R8_N17` | `R8_N17-P2-03` | P2 | `RC15-8A-P2-03` | `8A` | `wasm_worker.ts` omits `WORLD_REPLACE_MISC_OPS` run cancellation |
| 85 | `R8_N17` | `R8_N17-P2-04` | P2 | `RC15-8A-P2-04` | `8A` | Async `F1` Wiki omits post-await modal/Z7/unlocked-F1-locked checks |
| 86 | `R8_N17` | `R8_N17-P2-05` | P2 | `RC15-8A-P1-10` | `8A` | Stale pre-revision/pre-locale tooltip fetch writes back into cleared cache |
| 87 | `R8_N17` | `R8_N17-P2-06` | P2 | `RC15-8A-P2-04` | `8A` | `worldResetNonce` leaves tooltips, `selectedProv`, `hoverLabel`, `lensMenuOpen` stale |
| 88 | `R8_N17` | `R8_N17-P2-07` | P2 | `RC15-8A-P2-03` | `8A` | Tail regex precedence enables `commandKind` payload spoofing |
| 89 | `R8_N17` | `R8_N17-P3-01` | P3 | `RC15-8A-P3-01` | `8A` | `osReducedMotion` initializes `false` instead of reading `matchMedia` |
| 90 | `R8_N17` | `R8_N17-P3-02` | P3 | `RC15-8A-P2-04` | `8A` | Asymmetric screen-`kind` guards in `full_screen_host.ts` |
| 91 | `R8_N17` | `R8_N17-P3-03` | P3 | `RC15-8A-P1-01` | `8A` | 11 hardcoded `px` font sizes in shell/HUD chrome bypass `--ttd-ui-scale` |
| 92 | `R8_N17` | `R8_N17-P3-04` | P3 | `RC15-8A-P3-01` | `8A` | `parsePo` accepts singular `msgstr` after `msgid_plural` |
| 93 | `R8_N17` | `R8_N17-P3-05` | P3 | `RC15-8A-P2-03` | `8A` | `decodeRawPostReplyBytes` hardcodes `simHash: "0"` / `rngState: "0"` |
| 94 | `R8_H17` | `R8_H17-P1-01` | P1 | `RC15-8A-P1-06` | `8A` | Stale queued mutations resumed onto empty world after crash world-loss |
| 95 | `R8_H17` | `R8_H17-P2-01` | P2 | `RC15-8A-P2-03` | `8A` | Dup of `R8_N17-P2-03` (`wasm_worker.ts` `WORLD_REPLACE_MISC_OPS`) |
| 96 | `R8_H17` | `R8_H17-P2-02` | P2 | `RC15-8A-P1-02` | `8A` | Dup of `R8_N17-P2-02` (`replayPersistedSettingsToClient` boot race) |
| 97 | `R8_H17` | `R8_H17-P2-03` | P2 | `RC15-8A-P1-04` | `8A` | `coalescePendingFrontend` + `mergeFrontendPatch` drops reverts to baseline |
| 98 | `R8_H17` | `R8_H17-P2-04` | P2 | `RC15-8A-P1-02` | `8A` | Dup of `R8_N17-P2-02` / `R8_N18-P1-02` (`patchSettings` drops Desktop display prefs) |
| 99 | `R8_H17` | `R8_H17-P2-05` | P2 | `RC15-8A-P2-04` | `8A` | Dup/complement of `R8_N17-P2-04` (`ShellWindowHosts` & `shell_nav_effects` F1 gap) |
| 100 | `R8_H17` | `R8_H17-P2-06` | P2 | `RC15-8A-P1-04` | `8A` | Dup/complement of `R8_N17-P1-02` (`drainQueuedMutations` after `postCommand`) |
| 101 | `R8_H17` | `R8_H17-P3-01` | P3 | `RC15-8A-P1-10` | `8A` | Separate tooltip request seq refs in `App.tsx` vs `use_shell_hotkeys.ts` |
| 102 | `R8_H17` | `R8_H17-P3-02` | P3 | `RC15-8A-P2-03` | `8A` | Dup/complement of `R8_N17-P3-05` (`decodeRawPostReplyBytes` drops `domainCode`) |
| 103 | `R8_H17` | `R8_H17-P3-03` | P3 | `RC15-8A-P2-03` | `8A` | Dup of `R8_N17-P2-07` (`COMMAND_KIND_TAIL_RE` nested `"kind"`) |
| 104 | `R8_H17` | `R8_H17-P3-04` | P3 | `RC15-8A-P1-10` | `8A` | `App.tsx` `onLeavePin` clears `pointerHitRef` unconditionally |
| 105 | `R8_H17` | `R8_H17-P3-05` | P3 | `REJECTED-FP` | — | Literal `[i] ` info-icon marker in 4 `.po` entries; `markup.ts` emits literal text |
| 106 | `R8_H17` | `R8_H17-P3-06` | P3 | `RC15-8A-P3-01` | `8A` | `po_parser.ts` skips incomplete entries without counter |
| 107 | `R8_H17` | `R8_H17-P3-07` | P3 | `RC15-8A-P3-01` | `8A` | `use_shell_media.ts` `loadLocale("en")` flips `activeLocale` back to unloaded locale |
| 108 | `R8_H17` | `R8_H17-P3-08` | P3 | `RC15-8A-P1-08` | `8A` | `UncontrolledTextInput` `skipNextBlurCommitRef` never cleared if `blur()` skips |
| 109 | `R8_H17` | `R8_H17-P3-09` | P3 | `RC15-8A-P2-04` | `8A` | Dup of `R8_N17-P3-02` (`full_screen_host.ts` untagged `set_back_visible`) |
| 110 | `R8_N18` | `R8_N18-P1-01` | P1 | `RC15-8A-P1-02` | `8A` | `applyDisplayPrefsToDocument({ window_mode })` resets `--ttd-ui-scale` to `1` |
| 111 | `R8_N18` | `R8_N18-P1-02` | P1 | `RC15-8A-P1-02` | `8A` | `SettingsModal` hydrates/merges `localStorage` only, overwriting Desktop `settings.json` |
| 112 | `R8_N18` | `R8_N18-P1-03` | P1 | `RC15-8A-P1-03` | `8A` | `GameMenuAudioStrip` never persists audio mute/volumes |
| 113 | `R8_N18` | `R8_N18-P1-04` | P1 | `RC15-8A-P1-09` | `8A` | `evaluateRunUntilStop` breaks on Spring S11 pruning & inverted fallback slice |
| 114 | `R8_N18` | `R8_N18-P1-05` | P1 | `RC15-8A-P1-10` | `8A` | `TooltipLayer` stale `lastDrawerKindRef` immediately closes newly-opened tooltips |
| 115 | `R8_N18` | `R8_N18-P2-01` | P2 | `RC15-8A-P1-02` | `8A` | `SettingsModal` snaps sliders & audio back to stale `settings` when `busy` ends |
| 116 | `R8_N18` | `R8_N18-P2-02` | P2 | `RC15-8A-P2-05` | `8A` | `PerkPickerOverlay` roving `tabIndex` deadlock & nested button inside `role="radio"` |
| 117 | `R8_N18` | `R8_N18-P2-03` | P2 | `RC15-8A-P2-01` | `8A` | `GameMenuOverlay` failed save write leaves phantom slot in Rust `slot_registry` |
| 118 | `R8_N18` | `R8_N18-P2-04` | P2 | `RC15-8A-P2-01` | `8A` | `GameMenuOverlay` treats loading `worldQuery.data === null` as no active world |
| 119 | `R8_N18` | `R8_N18-P2-05` | P2 | `RC15-8A-P1-10` | `8A` | `computeCardPosition` overlaps Level 2 onto Level 0 near right edge (`vw >= 1450`) |
| 120 | `R8_N18` | `R8_N18-P2-06` | P2 | `RC15-8A-P2-05` | `8A` | `GodModeDrawer` wraps `<button>` before `<UncontrolledTextInput>` inside `<label>` |
| 121 | `R8_N18` | `R8_N18-P2-07` | P2 | `RC15-8A-P2-06` | `8A` | `formatUserCommandError` looks up in `store.activeLocale()` instead of `lang` |
| 122 | `R8_N18` | `R8_N18-P3-01` | P3 | `RC15-8A-P2-06` | `8A` | `SettingsModal` displays raw Rust `"event=true cap=true max=20"` ack |
| 123 | `R8_N18` | `R8_N18-P3-02` | P3 | `RC15-8A-P2-05` | `8A` | `EventDialogueModal` `1-9` hotkey listener lacks synchronous `busyRef` |
| 124 | `R8_N18` | `R8_N18-P3-03` | P3 | `RC15-8A-P2-06` | `8A` | Hardcoded VI `alt` on seals, raw EN `playthrough_mode`, `(verb: ...)` in mercy hint |
| 125 | `R8_N18` | `R8_N18-P3-04` | P3 | `RC15-8A-P2-01` | `8A` | `GameMenuOverlay` reads `MEMORY_SLOT_STORE` in Desktop & loses numeric sort |
| 126 | `R8_N18` | `R8_N18-P3-05` | P3 | `RC15-8A-P1-10` | `8A` | `TooltipLayer` `<article onMouseDown>` locks card on inner `×`/link press |
| 127 | `R8_N18` | `R8_N18-P3-06` | P3 | `RC15-8A-P2-01` | `8A` | `isAutosaveSlotId` regex misses non-numeric `autosave_*` slots |
| 128 | `R8_H18` | `R8_H18-P1-01` | P1 | `RC15-8A-P1-02` | `8A` | Dup of `R8_N18-P1-01` (`applyDisplayPrefsToDocument` resets scale) |
| 129 | `R8_H18` | `R8_H18-P1-02` | P1 | `RC15-8A-P1-02` | `8A` | Dup of `R8_N18-P1-02` (`SettingsModal` overwrites Desktop IPC settings) |
| 130 | `R8_H18` | `R8_H18-P1-03` | P1 | `RC15-8A-P1-03` | `8A` | Dup of `R8_N18-P1-03` (`GameMenuAudioStrip` skips `savePersistedSettings`) |
| 131 | `R8_H18` | `R8_H18-P1-04` | P1 | `RC15-8A-P1-09` | `8A` | Dup/complement of `R8_N18-P1-04` (unanchored `/era\|war/i` regexes & empty watchlist) |
| 132 | `R8_H18` | `R8_H18-P2-01` | P2 | `RC15-8A-P2-05` | `8A` | `GodModeDrawer` tab-switch fails to clear `secondary`/`amount`/`text` DOM `.value` |
| 133 | `R8_H18` | `R8_H18-P2-02` | P2 | `RC15-8A-P1-02` | `8A` | `slider-ui-scale` fires `savePersistedSettings` on every `onChange` tick |
| 134 | `R8_H18` | `R8_H18-P2-03` | P2 | `RC15-8A-P1-10` | `8A` | Unmounting hovered tooltip leaves `pointerHit.level >= 0` stale |
| 135 | `R8_H18` | `R8_H18-P2-04` | P2 | `RC15-8A-P1-10` | `8A` | Dup of `R8_N18-P2-05` (`computeCardPosition` L2 overlaps L0) |
| 136 | `R8_H18` | `R8_H18-P2-05` | P2 | `RC15-8A-P1-03` | `8A` | `GameMenuAudioStrip` clears `pendingPatchRef` before IPC settles + stale `lang` |
| 137 | `R8_H18` | `R8_H18-P2-06` | P2 | `RC15-8A-P2-01` | `8A` | `deleteOpfsSlot` swallows individual `removeEntry` errors |
| 138 | `R8_H18` | `R8_H18-P2-07` | P2 | `RC15-8A-P1-10` | `8A` | `TooltipLayer` `#root` subtree `MutationObserver` runs `querySelector` on every tick |
| 139 | `R8_H18` | `R8_H18-P2-08` | P2 | `RC15-8A-P2-06` | `8A` | Missing `ui.tooltip.{opens_in_wiki,inspect_details}` in `{en,vi}.po` & EN fallbacks |
| 140 | `R8_H18` | `R8_H18-P3-01` | P3 | `RC15-8A-P2-01` | `8A` | `writeOpfsSlot` leaves stale `localStorage` entry on OPFS success |
| 141 | `R8_H18` | `R8_H18-P3-02` | P3 | `RC15-8A-P2-06` | `8A` | Dup of `R8_N18-P3-01` (`settings-wake-status` raw ack) |
| 142 | `R8_H18` | `R8_H18-P3-03` | P3 | `RC15-8A-P1-02` | `8A` | `SettingsModal` compares unclamped `tooltip_depth_max` |
| 143 | `R8_H18` | `R8_H18-P3-04` | P3 | `RC15-8A-P1-02` | `8A` | `Reset to Defaults` omits immediate `setBusVolumePct` |
| 144 | `R8_H18` | `R8_H18-P3-05` | P3 | `RC15-8A-P2-01` | `8A` | `GameMenuOverlay` Retire error omits `playUiCue("refusal")` |
| 145 | `R8_H18` | `R8_H18-P3-06` | P3 | `RC15-8A-P2-05` | `8A` | `PerkPickerOverlay` vs `EventModalSections` claim button `data-testid` drift |
| 146 | `R8_H18` | `R8_H18-P3-07` | P3 | `RC15-8A-P2-05` | `8A` | `EventDialogueModal` `1-9` hotkey effect omits `lang`/`onClose`/`query` deps |
| 147 | `R8_H18` | `R8_H18-P3-08` | P3 | `RC15-8A-P2-05` | `8A` | `EventDialogueModal` mercy fallback icon clipped by `borderRadius: "50%"` |
| 148 | `R8_H18` | `R8_H18-P3-09` | P3 | `RC15-8A-P1-10` | `8A` | `TooltipLayer` `measuredHeights` never cleared on `!isOpen` |
| 149 | `R8_H18` | `R8_H18-P3-10` | P3 | `RC15-8A-P1-10` | `8A` | `WindowTooltipPortal` `loadAndUpdate` omits `worldResetEpoch` guard |
| 150 | `R8_H18` | `R8_H18-P3-11` | P3 | `RC15-8A-P3-01` | `8A` | `arc_*` routing mismatch (`wiki` vs `observer_journal`) |
| 151 | `R8_H18` | `R8_H18-P3-12` | P3 | `RC15-8A-P2-06` | `8A` | `formatUserCommandError` skips `pseudoTransform` on stripped fallback |
| 152 | `R8_H18` | `R8_H18-P3-13` | P3 | `RC15-8A-P3-01` | `8A` | `PlacesPanelOverlay` Great Project stage defaults to `1` instead of `0` |
| 153 | `R8_H18` | `R8_H18-P3-14` | P3 | `NOT-M4` | — | Cross-layer Rust gap (`observer_milestones` never written in Rust; UI renders 10/10 cleanly) |
| 154 | `R8_N19` | `R8-N19-P1-01` | P1 | `RC15-8B-P1-01` | `8B` | `beasts` natal replacement UI promises displacement; Rust returns `natal_slot_occupied` |
| 155 | `R8_N19` | `R8-N19-P1-02` | P1 | `RC15-8B-P1-01` | `8B` | `beasts` natal `release_beast` warns `+5 Tâm Ma` vs actual `+15 Tâm Ma, -10% Tu Vi` |
| 156 | `R8_N19` | `R8-N19-P1-03` | P1 | `RC15-8B-P1-02` | `8B` | `filterBeastFeedCoreIds` fallback poisons dropdown when `feed_item_ids` empty |
| 157 | `R8_N19` | `R8-N19-P1-04` | P1 | `RC15-8B-P1-02` | `8B` | `advance_beast`/`evolve_swarm` deduplicate `material_ids` & accept `bound` items |
| 158 | `R8_N19` | `R8-N19-P1-05` | P1 | `RC15-8B-P1-03` | `8B` | `refining` `Nurture Natal Artifact` button always fails with `already_attuned` |
| 159 | `R8_N19` | `R8-N19-P1-06` | P1 | `RC15-8B-P1-03` | `8B` | `loadSealableArtsList()` loads 668 unlearned/unsealable arts (`IC-W15-M4-02`) |
| 160 | `R8_N19` | `R8-N19-P1-07` | P1 | `RC15-8B-P1-03` | `8B` | `refining`/`talismans` stack dedup, auto-pick/art-only block, unpruned `selectedSealMaterials` |
| 161 | `R8_N19` | `R8-N19-P1-08` | P1 | `RC15-8B-P1-04` | `8B` | `abode` formations prematurely capped at Lv.5 (`IC-W15-M4-06`) |
| 162 | `R8_N19` | `R8-N19-P1-09` | P1 | `RC15-8B-P1-05` | `8B` | `dao_do` stale `activeWay` closure in `handleConfirmUnlock` -> `executeCommandLocked` |
| 163 | `R8_N19` | `R8-N19-P1-10` | P1 | `RC15-8B-P1-06` | `8B` | `inventory` `linh_can_qua` disabled for 5-root cultivators |
| 164 | `R8_N19` | `R8-N19-P1-11` | P1 | `RC15-8B-P1-06` | `8B` | `inventory` unattuned `dao_slip` forces bogus 301-Way picker ignored by Rust |
| 165 | `R8_N19` | `R8-N19-P1-12` | P1 | `RC15-8B-P1-07` | `8B` | `tribulation` `filterBreakthroughPills` includes `reserved`/`consigned`/`qty<=0` |
| 166 | `R8_N19` | `R8-N19-P2-01` | P2 | `RC15-8B-P1-03` | `8B` | `multi_step` not disabled when paused; `multi_begin` not disabled when active |
| 167 | `R8_N19` | `R8-N19-P2-02` | P2 | `RC15-8B-P1-03` | `8B` | `loadNamedBlueprints()` leaks Grade-4 implicit uniques & enables unknown blueprints |
| 168 | `R8_N19` | `R8-N19-P2-03` | P2 | `RC15-8B-P1-03` | `8B` | `TalismanGuardsTab` renders `toggle_utility_talisman` on Phù Bảo / combat talismans |
| 169 | `R8_N19` | `R8-N19-P2-04` | P2 | `RC15-8B-P2-01` | `8B` | `CharacterCongPhapEditor` lacks `needs_confirm` lethal-lifespan retry |
| 170 | `R8_N19` | `R8-N19-P2-05` | P2 | `RC15-8B-P1-04` | `8B` | `abode` residence selector capped at Grade 4 (omits Grade 5) |
| 171 | `R8_N19` | `R8-N19-P2-06` | P2 | `RC15-8B-P2-02` | `8B` | `FightScreen` omits `setSettingsReducedMotion` from `observeDocumentA11yFlags` |
| 172 | `R8_N19` | `R8-N19-P2-07` | P2 | `RC15-8B-P2-02` | `8B` | `FormationBoard` lacks unmount cleanup & bypasses `formatUserCommandError` |
| 173 | `R8_N19` | `R8-N19-P2-08` | P2 | `RC15-8B-P1-05` | `8B` | `dao_do` `loadWay` mutates `busy` without `busyRef`/epoch coordination |
| 174 | `R8_N19` | `R8-N19-P2-09` | P2 | `RC15-8B-P2-02` | `8B` | `DaoDoScreen` bypasses `formatUserCommandError` |
| 175 | `R8_N19` | `R8-N19-P2-10` | P2 | `RC15-8B-P1-05` | `8B` | `dao_do` `runBenchmark` lacks synchronous `benchBusyRef` guard |
| 176 | `R8_N19` | `R8-N19-P2-11` | P2 | `RC15-8B-P1-06` | `8B` | `inventory` `Slot Talisman` on non-combat talismans (no Unslot) & legacy Phù Bảo |
| 177 | `R8_N19` | `R8-N19-P3-01` | P3 | `RC15-8B-P1-02` | `8B` | `BeastRenameRow` button skips `nfc()`, omits 40-char cap & `busyRef` |
| 178 | `R8_N19` | `R8-N19-P3-02` | P3 | `RC15-8B-P1-04` | `8B` | `abode` global `price_mult` badge printed on Lv.0/1 rows |
| 179 | `R8_N19` | `R8-N19-P3-03` | P3 | `RC15-8B-P2-02` | `8B` | `fight` `section="formation"` mount still launches practice duel + SFX |
| 180 | `R8_N19` | `R8-N19-P3-04` | P3 | `RC15-8B-P1-06` | `8B` | `inventory` list cards show `Use` on BT/respec pills & `Choose Target` on `dao_an` |
| 181 | `R8_H19` | `H19-01` | P1 | `RC15-8B-P1-01` | `8B` | Dup of `R8-N19-P1-01` |
| 182 | `R8_H19` | `H19-02` | P1 | `RC15-8B-P1-01` | `8B` | Dup of `R8-N19-P1-02` |
| 183 | `R8_H19` | `H19-03` | P1 | `RC15-8B-P1-03` | `8B` | Dup of `R8-N19-P1-05` |
| 184 | `R8_H19` | `H19-04` | P1 | `RC15-8B-P1-03` | `8B` | Dup of `R8-N19-P1-06` |
| 185 | `R8_H19` | `H19-05` | P2 | `RC15-8B-P1-05` | `8B` | 8 of 17 `DAO_STAT_LABELS` keys don't exist in `dao_do_map.json` |
| 186 | `R8_H19` | `H19-06` | P2 | `RC15-8B-P1-02` | `8B` | Dup/complement of `R8-N19-P1-03` (`craft_abode.rs:678` `"beast_core"|"core"`) |
| 187 | `R8_H19` | `H19-07` | P2 | `RC15-8B-P1-06` | `8B` | Dup of `R8-N19-P1-10` (`linh_can_qua` 5-root block) |
| 188 | `R8_H19` | `H19-08` | P2 | `RC15-8B-P1-06` | `8B` | `inventory` `ownedElements` includes `dao_do_road` purity instead of innate only |
| 189 | `R8_H19` | `H19-09` | P2 | `RC15-8B-P1-04` | `8B` | Dup of `R8-N19-P2-05` (Grade 5 residence cap) |
| 190 | `R8_H19` | `H19-10` | P2 | `RC15-8B-P1-03` | `8B` | Dup of `R8-N19-P2-03` (`toggle_utility_talisman`) |
| 191 | `R8_H19` | `H19-11` | P2 | `RC15-8B-P2-02` | `8B` | Dup of `R8-N19-P2-07` & `R8-N19-P2-09` (`dao_do`/`fight` raw `err.message`) |
| 192 | `R8_H19` | `H19-12` | P3 | `RC15-8A-P2-06` | `8A` | `USER_ERROR_FALLBACKS` `insufficient_funds` vs `insufficient_stones` + missing codes |
| 193 | `R8_H19` | `H19-13` | P3 | `RC15-8B-P1-03` | `8B` | Refining action buttons omit pre-disable guards (`grade < 3`, `affix_count === 0`, etc.) |
| 194 | `R8_H19` | `H19-14` | P3 | `RC15-8B-P1-06` | `8B` | Divergent unused `isArtifactComparisonKind` vs `ARTIFACT_KINDS` |
| 195 | `R8_H19` | `H19-15` | P3 | `RC15-8B-P1-06` | `8B` | Stale selection edge cases in `InventoryDetailPane` & `abode/route.tsx` (`RC15-8B-P1-04`) |
| 196 | `R8_H19` | `H19-16` | P3 | `RC15-8B-P1-03` | `8B` | English substring sniffing in `talismans/route.tsx` & `refining/route.tsx` |
| 197 | `R8_H19` | `H19-17` | P3 | `RC15-8B-P3-01` | `8B` | Spec headroom/coverage in `8B`, `rankings` subject in `RC15-8C-P3-01`; EN label critique rejected |
| 198 | `R8_N20` | `R8-N20-P1-01` | P1 | `RC15-8C-P1-01` | `8C` | Market Phù Bảo spent/charge proration dead & `0.55×` vs `0.60×` quote (`IC-W15-M4-01`) |
| 199 | `R8_N20` | `R8-N20-P1-02` | P1 | `RC15-8C-P1-01` | `8C` | Market regional Showcase lots enable Buy at non-host towns (`IC-W15-M4-03`) |
| 200 | `R8_N20` | `R8-N20-P1-03` | P1 | `RC15-8C-P1-02` | `8C` | Auction `canCollectClaimBoxHere` falsely disables at pruned/legacy venues (`IC-W15-M4-03`) |
| 201 | `R8_N20` | `R8-N20-P1-04` | P1 | `RC15-8C-P1-03` | `8C` | Barter counterparty mismatch soft-lock & misleading `Tier-1 Offer` |
| 202 | `R8_N20` | `R8-N20-P1-05` | P1 | `RC15-8C-P1-04` | `8C` | Sect `atSectSeat` passed to `SectTreasuryShop` instead of strict `atSectHq` |
| 203 | `R8_N20` | `R8-N20-P1-06` | P1 | `RC15-8C-P1-04` | `8C` | Sect `playerContrib`/`playerStanding` never passed + Formation Diagram gates (`IC-W15-M4-04`) |
| 204 | `R8_N20` | `R8-N20-P1-07` | P1 | `RC15-8C-P1-04` | `8C` | Sect diplomacy rank & war gates (`thai_thuong`/`retired_head`/`noi_mon`/`anyActiveWar`) |
| 205 | `R8_N20` | `R8-N20-P1-08` | P1 | `RC15-8C-P1-04` | `8C` | Sect `filterPetitionAggressors` missing `compact_breach` & `sect_kind === "great"` (`IC-W15-M4-04`) |
| 206 | `R8_N20` | `R8-N20-P1-09` | P1 | `RC15-8C-P1-05` | `8C` | Provinces Great Project `Fund`/`Pledge`/`Repair`/`Toggle Access` auth mismatch (`IC-W15-M4-05`) |
| 207 | `R8_N20` | `R8-N20-P1-10` | P1 | `RC15-8C-P1-06` | `8C` | Succession wrong pill IDs (`ket_dan_dan`/`nguyen_anh_dan`) & `ItemCardDto` exclusions (`IC-W15-M4-01`) |
| 208 | `R8_N20` | `R8-N20-P1-11` | P1 | `RC15-8C-P1-07` | `8C` | Smoke runner clicks `btn-tribulation-preview-aura` & leaves `way_glimpse` unhandled |
| 209 | `R8_N20` | `R8-N20-P2-01` | P2 | `RC15-8C-P1-01` | `8C` | Market Sell quotes ignore `price_index` & `7 LT` ore; locked Tier-2 drops to bulk sell |
| 210 | `R8_N20` | `R8-N20-P2-02` | P2 | `RC15-8C-P1-02` | `8C` | Market & Auction `Enter` enabled on `"scheduled"` & non-colocated auctions |
| 211 | `R8_N20` | `R8-N20-P2-03` | P2 | `RC15-8C-P1-03` | `8C` | Barter boot draft stays stale & unclamped when max shrinks |
| 212 | `R8_N20` | `R8-N20-P2-04` | P2 | `RC15-8C-P1-03` | `8C` | Barter commit gate blocks valid cash-only & `1.15×` WTP trades |
| 213 | `R8_N20` | `R8-N20-P2-05` | P2 | `RC15-8C-P1-02` | `8C` | `AuctionLiveStage` uses raw `lot.lot_id` for `isLive` & `data-testid` |
| 214 | `R8_N20` | `R8-N20-P2-06` | P2 | `RC15-8C-P2-01` | `8C` | `character_finder` `worldKey` wipes cache on mount/`sect_count`; `watchedIds` stale |
| 215 | `R8_N20` | `R8-N20-P2-07` | P2 | `RC15-8C-P1-04` | `8C` | `useSectCatalogData` dead `resolveSectCacheOnWorldEpoch` leaks stale frame on reset |
| 216 | `R8_N20` | `R8-N20-P2-08` | P2 | `RC15-8C-P2-01` | `8C` | `quests` duplicate `Ask for Work` cards & fallback issuer omits `!r.is_beast` (`IC-W15-M4-06`) |
| 217 | `R8_N20` | `R8-N20-P2-09` | P2 | `RC15-8C-P2-01` | `8C` | `codex` ignores `useResolvedSection`/`useResolvedSubject` (+ 4 `8B` siblings in `RC15-8B-P3-01`) |
| 218 | `R8_N20` | `R8-N20-P2-10` | P2 | `RC15-8C-P2-01` | `8C` | `relationships` `canAdoptTieDisciple` omits age/colocation/sect checks (verified `target_age`/`co_residing` already on DTO; `IC-W15-M4-06` adds `target_sect_id` & `has_conflicting_pin`) |
| 219 | `R8_N20` | `R8-N20-P2-11` | P2 | `RC15-8A-P2-06` | `8A` | 43 Rust domain error codes in `8A` shared `.po`/fallbacks + raw `{query.error}` banners in `8B`/`8C` |
| 220 | `R8_N20` | `R8-N20-P3-01` | P3 | `RC15-8C-P1-02` | `8C` | Dead/duplicate `auctionBidDraftKey`/`auctionLotRowKey` in `auction_logic.ts` |
| 221 | `R8_N20` | `R8-N20-P3-02` | P3 | `RC15-8C-P3-01` | `8C` | `useSimSession().revision` -> `useWindowRuntimeEpoch().revision` (`8C` 3 windows + `8B` 5 siblings) |
| 222 | `R8_N20` | `R8-N20-P3-03` | P3 | `RC15-8C-P1-07` | `8C` | Smoke runner dead exact selector `[data-testid="btn-perk-claim"]` |
| 223 | `R8_N20` | `R8-N20-P3-04` | P3 | `RC15-8C-P3-01` | `8C` | `wave4_windows_2b.spec.ts` hardcoded `"5,112"` living count & missing sub-tabs/`zh_CN` |
| 224 | `R8_N20` | `R8-N20-P3-05` | P3 | `RC15-8C-P1-05` | `8C` | `provinces` synthetic `PlaceLandPlate` hardcodes `hall_of: null` |
| 225 | `R8_H20` | `R8_H20-P1-01` | P1 | `RC15-8C-P1-05` | `8C` | `provinces` `fund_building` sends `#idx`-suffixed ID rejected by Rust (`IC-W15-M4-05`) |
| 226 | `R8_H20` | `R8_H20-P1-02` | P1 | `RC15-8C-P1-07` | `8C` | Dup of `R8-N20-P1-11` (smoke clicks `btn-tribulation-preview-aura`) |
| 227 | `R8_H20` | `R8_H20-P1-03` | P1 | `RC15-8C-P1-04` | `8C` | Dup of `R8-N20-P1-05` (`SectTreasuryShop` `atSectSeat` vs `atSectHq`) |
| 228 | `R8_H20` | `R8_H20-P1-04` | P1 | `RC15-8C-P1-04` | `8C` | Dup of `R8-N20-P1-07` (`noi_mon` locked out of `Rally Banner`) |
| 229 | `R8_H20` | `R8_H20-P2-01` | P2 | `RC15-8C-P1-02` | `8C` | Complement of `R8-N20-P1-03` (global claim box enabled at wrong auction venue; `IC-W15-M4-03`) |
| 230 | `R8_H20` | `R8_H20-P2-02` | P2 | `RC15-8C-P1-02` | `8C` | `auction` `useEffect` overwrites user-typed `reserveDraft` on refetch |
| 231 | `R8_H20` | `R8_H20-P2-03` | P2 | `RC15-8C-P1-03` | `8C` | `barter` `isHostActivePartner` returns `true` when `data.partner_id === null` |
| 232 | `R8_H20` | `R8_H20-P2-04` | P2 | `RC15-8C-P2-01` | `8C` | Dup/complement of `R8-N20-P2-10` (`canAdoptTieDisciple` gates on realm instead of age) |
| 233 | `R8_H20` | `R8_H20-P2-05` | P2 | `RC15-8C-P2-01` | `8C` | `relationships` only clicked `TieCard` disabled while command in flight |
| 234 | `R8_H20` | `R8_H20-P2-06` | P2 | `RC15-8C-P1-04` | `8C` | Dup of `R8-N20-P1-06` (`sect` DTO gap for contrib/standing; `IC-W15-M4-04`) |
| 235 | `R8_H20` | `R8_H20-P2-07` | P2 | `RC15-8C-P1-04` | `8C` | `sect` hardcoded dial `max: 4.0` on `compact_keeper` sects (`IC-W15-M4-04`) |
| 236 | `R8_H20` | `R8_H20-P2-08` | P2 | `RC15-8A-P3-01` | `8A` | `resolveBuildingIcon` misses `#idx`-suffixed building icons (`asset_resolvers.ts` in `8A`) |
| 237 | `R8_H20` | `R8_H20-P2-09` | P2 | `RC15-8A-P2-06` | `8A` | Dup/complement of `R8-N20-P2-11` (29 Rust `err(code, code)` missing from `.po`/fallbacks) |
| 238 | `R8_H20` | `R8_H20-P2-10` | P2 | `RC15-8C-P2-02` | `8C` | All 15 `8C` windows render raw `{query.error}` without localized formatting |
| 239 | `R8_H20` | `R8_H20-P3-01` | P3 | `RC15-8C-P1-02` | `8C` | `auction` per-lot Watch toggles whole session |
| 240 | `R8_H20` | `R8_H20-P3-02` | P3 | `RC15-8C-P1-03` | `8C` | `barter` `maxNpcBoot` omits NPC cash cap hint |
| 241 | `R8_H20` | `R8_H20-P3-03` | P3 | `RC15-8C-P1-04` | `8C` | Dup of `R8-N20-P1-07` (`Ally` disables only on pair war, not any active war) |
| 242 | `R8_H20` | `R8_H20-P3-04` | P3 | `RC15-8C-P3-01` | `8C` | `codex` `parseAchievements` suffix-less fallback hardening |
| 243 | `R8_H20` | `R8_H20-P3-05` | P3 | `RC15-8C-P1-04` | `8C` | `sect` `dynamicCatalog` preserves hardcoded metadata on live name override |
| 244 | `R8_H20` | `R8_H20-P3-06` | P3 | `RC15-8C-P3-01` | `8C` | `news` entity slug fallback & omitted v1 filters |
| 245 | `R8_H20` | `R8_H20-P3-07` | P3 | `RC15-8C-P3-01` | `8C` | `world_legends` v1 tab parity notes |
| 246 | `R8_H20` | `R8_H20-P3-08` | P3 | `RC15-8C-P3-01` | `8C` | `economy` `SectTreasuryLike` drops `member_count` from Rust DTO |
