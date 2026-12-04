# Story 008: Map Terrain Shader, MapView Rendering/Input & Engine Lifecycle Fixes

> **Epic**: Code Review Remediation (`code-review-remediation`)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: M (1.0 / 1.5 / 2.0 d)
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-04

## Context

**GDD**: `design/gdd/travel-map.md`, `design/ux/hud.md`, `design/gdd/audio.md`, `design/gdd/localization.md`
**Requirement**: `TR-ui-001`, `TR-travel-001`, `TR-session-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade and Frontend Rule`, `ADR-0010: String Externalization, Localization, and TextNorm`
**ADR Decision Summary**: Eliminates ~15 discarded per-pixel texture fetches, `ColorRect` full-screen overdraw, grayscale `NoiseTexture2D` diagonal collapse, Forward+ HDR unclamped output, and child `queue_redraw()` 1-frame lag inside `MapView._draw()`; restores frame-rate-independent gamepad trigger zoom, AccessKit reduced-motion parity, Godot 4.7 non-feathered line widths, and cached map label layouts; and hardens `BackgroundCall`, `AudioBusController`, and `MusicDirector` against thread-start deadlocks, leaked payloads, unjoined threads on predelete, stuck audio mutes, and null-stream track drift.
**ADR Version**: `ADR-0005`: `2026-11-29`; `ADR-0006`: `2026-11-29`; `ADR-0010`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Under Godot 4.7.1 Forward+ (Windows default driver: **Vulkan**), `CanvasItem` shader `COLOR` is written to an HDR buffer without automatic `[0.0, 1.0]` clamping (`modules/rendering.md`), and `CanvasItem` lines draw without an antialiasing feather (`breaking-changes.md:31`, appearing thinner than 4.6 unless widened). Godot 4.5+ SDL3 gamepad triggers emit continuous `InputEventJoypadMotion` events, requiring `delta`-scaled `_process()` zoom. `DisplayServer.accessibility_should_reduce_animation()` returns tri-state `int` and must be checked via `== 1` inside `is_reduced_motion_active()`.

**Control Manifest Rules (this layer)**:
- Required: Respect Godot 4.7.1 Forward+ HDR clamping (`clamp(col, 0.0, 1.0)`), non-feathered 2D line thickness compensation, tri-state `DisplayServer.accessibility_*() == 1`, and main-thread `<= 16.7 ms` frame budget (`ADR-0005`, `ADR-0006`, `ADR-0010`); check `Thread.start() -> Error`, release job results in `BackgroundCall.finish()`, and join active threads safely in `NOTIFICATION_PREDELETE`; retain dual-resolution Vulkan screenshots (`1280x720`, `1920x1080`) in `production/qa/evidence/` before closing any UI story (`AGENTS.md`).
- Forbidden: Never call `queue_redraw()` on children (`_terrain.set_layers()`, `_alive.set_smoke_sources()`) from inside a parent `_draw()` pass; never evaluate `pow(0.0, y)` or unguarded uniform divisions in `canvas_map_terrain.gdshader`; never ignore `Thread.start()` errors or leave muted audio buses stuck at `muted = true` above `0%` volume.
- Guardrail: Main-thread frame time stays `<= 16.7 ms` (never `> 33 ms`) during map pan/zoom at both `1280x720` and `1920x1080`; fragment texture fetches in live `painted_land = true` mode drop by ~15 fetches/pixel with zero visual regression.

---

## Acceptance Criteria

*From full-codebase code review (`lane6.md`, `engine.md`) mapped to Godot 4.7.1 rendering, input, threading, and audio rules:*

- [x] **AC-1: Terrain Shader Optimization, Precision Guards & HDR Clamping (`TR-travel-001`, `TR-ui-001`)**: `src/ui/map/canvas_map_terrain.gdshader` wraps procedural biome/relief land computation (`L105-133`) in `if (!painted_land)` (saving ~15 wasted texture fetches/pixel in live `painted_land = true` mode), branches water animation fetches on `water_motion > 0.0` / water coverage, guards `pow(max(..., 1e-5), ...)` (`L119`) and uniform divisions (`px_per_tile`, `fine`, `tex_tiles`, `grid`), clamps final HDR output `clamp(col, 0.0, 1.0)` (`L184`), removes dead uniforms (`rect_size`, `relief_scale`, `light_dir`), and produces decorrelated 2D noise channels instead of grayscale 45° diagonal collapse.
- [x] **AC-2: `TerrainView` Overdraw Elimination, Defensive Load Guards & Pre-Draw Sync (`TR-travel-001`, `TR-ui-001`)**: `TerrainView` (`src/ui/map/terrain_view.gd`) extends `Control` (removing `ColorRect` full-viewport base-quad overdraw when `painted_land == true`, drawing a base rect only when not painted), stops setting removed `rect_size` uniform (`L104`), validates `JSON.parse_string()` (`L20-29`) and `_raw()` file existence + byte length (`L110-113`) before `Image.create_from_data()`, and `MapView` pushes `_terrain.set_layers()` (`map_view.gd:803`) and `_alive.set_smoke_sources()` (`L1018`) during `_relayout()` / pre-draw update rather than inside `_draw()`.
- [x] **AC-3: `MapView` Input Rate Independence, Reduced Motion, 4.7 Line Widths & Cached Name Layouts (`TR-ui-001`)**: `MapView` (`src/ui/map/map_view.gd`) converts gamepad trigger zoom (`L3126-3133`) from per-event impulses to `delta`-scaled `_process(delta)` continuous zoom, passes `is_reduced_motion_active()` instead of raw `_reduced_motion` in `_load_alive()` (`L1948`), widens Godot 4.7 non-feathered thin lines (`L1003-1007, 1195, 1207, 2965`) to remain legible without AA feathering, and caches `_draw_names()` (`L1335-1583`) / `_draw_province_names()` (`L1604-1686`) string measurements and layouts across pan/zoom frames instead of reallocating closures and `get_string_size()` every `_draw()`.
- [x] **AC-4: `BackgroundCall` Thread Safety & Audio Bus/Music Director Fixes (`TR-session-001`, `TR-ui-001`)**: `BackgroundCall` (`src/ui/turn/background_call.gd:21-50`) checks `Thread.start() != OK` (clearing `_thread = null` and returning `false` on failure), clears `_result = null` inside `finish()` before returning the captured result, and joins any running thread inline in `_notification(NOTIFICATION_PREDELETE)`; `AudioBusController.set_bus_volume_pct()` (`src/ui/audio/audio_bus_controller.gd:57-65`) unmutes the bus when volume rises above `0%`; `MusicDirector._start_next_track()` (`src/ui/audio/music_director.gd:343-346`) null-checks `stream` before mutating `_current_track`; and dual-resolution Vulkan screenshots (`1280x720`, `1920x1080`) verify clean visual rendering with zero regressions.

---

## Implementation Notes

*Derived from `lane6.md` and `engine.md`:*

- **`canvas_map_terrain.gdshader` (`src/ui/map/canvas_map_terrain.gdshader`):**
  - Keep `e`, `rl`, `slope`, and `rock` available if needed for depth/steep shores, and put lines `105-133` (4 `biome_map` `texelFetch`, `c0..c3` + peak snow `tex_at` lookups, `warp`/`macro` `noise_map` reads, relief multiply) inside `if (!painted_land) { ... } else { land = texture(TEXTURE, UV).rgb; }`.
  - Gate the animated water `tex_at(..., 18.0)` fetches (`L158-159`) so inland pixels (`water <= 0.001`) skip water sampling completely and `water_motion <= 0.0` skips dual-scrolling animation fetches.
  - Guard `pow(max(vec4(ws[0], ws[1], ws[2], ws[3]), vec4(1e-5)), vec4(blend_sharpness))` (`L119`) and guard divisions by `max(px_per_tile, 1e-4)`, `max(fine, vec2(1e-4))`, `max(tex_tiles, 1e-4)`, `max(grid, vec2(1e-4))` (and add `: hint_range(...)` where helpful).
  - Clamp final output `COLOR = vec4(clamp(inside ? col : deep_col, vec3(0.0), vec3(1.0)), 1.0);` (`L184`).
  - Remove unused uniforms `rect_size` (`L16`), `relief_scale` (`L54`), and `light_dir` (`L55`).
  - **Grayscale `NoiseTexture2D` fix (`terrain_view.gd:34-41` + `canvas_map_terrain.gdshader:101-105, 163-164, 181`):** Because `NoiseTexture2D` yields `R == G == B`, either generate a 2-channel/3-channel `ImageTexture` from seeded `FastNoiseLite` instances in `TerrainView` (e.g., distinct seeds for R/G/B) or sample decorrelated UV offsets (`vec2(texture(noise_map, p).r, texture(noise_map, p + vec2(0.37, 0.71)).r)`). Keep noise seed deterministic (`seed = 11`, etc.).
- **`TerrainView` (`src/ui/map/terrain_view.gd`):**
  - Change line 2 from `extends ColorRect` to `extends Control`. In `_draw()`, if `not is_painted()`, call `draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)` so procedural mode still draws its full quad, while painted mode draws only `_layers` with zero wasted base-quad overdraw.
  - Remove `mat.set_shader_parameter("rect_size", ...)` at `L104`.
  - In `load_data()` (`L20-29`): assign `var parsed: Variant = JSON.parse_string(...)`, guard `if not (parsed is Dictionary): return false` (or safe early return), validate positive `width`/`height` via `.get()`.
  - In `_raw()` (`L110-113`): check `FileAccess.file_exists(path)`, read `bytes`, compute expected byte count from `w * h * bytes_per_pixel(fmt)`, and return `null` with `push_warning`/`push_error` if empty or mismatched instead of crashing `Image.create_from_data()`.
- **`MapView` (`src/ui/map/map_view.gd`):**
  - Move `_terrain.set_layers(layers)` (`L803-810`) and `_alive.set_smoke_sources(...)` (`L1017-1018`) out of `_draw_map()` into `_relayout()` / a pre-draw sync helper called whenever zoom, pan, viewport size, or map data changes (so `_draw()` is strictly read-only on scene nodes).
  - Gamepad trigger zoom (`L3126-3133`): record right/left trigger values (`_joy_zoom_in`, `_joy_zoom_out`) in `_gui_input()` (applying deadzone `0.6` and `accept_event()`), and apply `zoom_by(pow(step, trigger_rate * delta))` inside `_process(delta)` while active so zoom speed is identical across 60 Hz and 1000 Hz controllers.
  - `_load_alive()` (`L1948`): pass `is_reduced_motion_active()` instead of raw `_reduced_motion`.
  - Godot 4.7 line widths (`L1003-1007, 1195, 1207, 2965`): widen `1.0`–`1.4` px lines (e.g., `+0.5`–`1.0` px or `>= 1.8–2.0` px matching `rosewood_theme.gd:359, 827`) and verify visually in the Vulkan screenshots that map roads/borders/routes read crisply without looking overly heavy or vanishing.
  - `_draw_names()` (`L1335-1583`) & `_draw_province_names()` (`L1604-1686`): cache pre-measured label sizes and layout placements keyed by `(zoom_bucket, locale, data_version, viewport_scale)` so steady-state pan/redraw frames avoid repeated `Font.get_string_size()` and closure allocations.
- **Engine Lifecycle & Audio:**
  - `BackgroundCall` (`src/ui/turn/background_call.gd:21-50`):
    ```gdscript
    var err: Error = _thread.start(_run.bind(work))
    if err != OK:
        _thread = null
        _done = false
        push_error("BackgroundCall: Thread.start failed (%d)" % err)
        return false
    ```
    In `finish()`: capture `var out: Variant = _result; _result = null`, join `_thread`, clear `_thread = null`, return `out`. Add `_notification(what: int)` handling `NOTIFICATION_PREDELETE` inline (`if _thread != null: _thread.wait_to_finish(); _thread = null; _result = null`, calling no methods on `self`).
  - `AudioBusController.set_bus_volume_pct()` (`src/ui/audio/audio_bus_controller.gd:57-65`): set `AudioServer.set_bus_mute(idx, clamped <= 0.0)` (preserving master/explicit mute flag if tracked by the controller, matching `apply_levels()` at `L52-53`).
  - `MusicDirector._start_next_track()` (`src/ui/audio/music_director.gd:343-346`): move `_current_track = tr_dict` strictly after `if stream == null: return false`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Stories 001–007: Native C++17 `fight_core`/`world_core`, gameplay simulation, `GameSession`, `GameQuery`, `Advisor`, `RatingService`, Debug Terminal, and `LlmClient`/`LlmService`.
- Story 009: `HudReadouts.default_loc()`, `MapScreen.build_save_rows()`, `TooltipLayer` caching/structured breakdown, AccessKit live regions, `FightScreen` contrast check, `OutlinerPins.from_save()`, `GameMenu`/`ToastStack`/`FullScreenHost`/`MapBubble`/`MarketWindow`/`TurnController` UI fixes.
- Story 010: Full native rebuilds and end-to-end parity/fuzz/crawl regression gate.

---

## Files

*Expected code and test files:*

- `src/ui/map/canvas_map_terrain.gdshader` (modify — `if (!painted_land)`, `water_motion` branch, `pow`/`div` guards, HDR `clamp`, decorrelated noise, remove dead uniforms)
- `src/ui/map/terrain_view.gd` (modify — `extends Control`, decorrelated noise texture or shader sync, remove `rect_size` upload, harden `JSON.parse_string()` and `_raw()` guards)
- `src/ui/map/map_view.gd` (modify — move `_terrain.set_layers()`/`_alive.set_smoke_sources()` out of `_draw()`, `delta`-scaled gamepad trigger zoom, `is_reduced_motion_active()`, 4.7 line widths, cache `_draw_names()`/`_draw_province_names()` layouts)
- `src/ui/turn/background_call.gd` (modify — `Thread.start()` error handling, clear `_result = null` in `finish()`, `NOTIFICATION_PREDELETE` inline thread join)
- `src/ui/audio/audio_bus_controller.gd` (modify — unmute bus in `set_bus_volume_pct()` when raised above `0%`)
- `src/ui/audio/music_director.gd` (modify — null-check `stream` before setting `_current_track` in `_start_next_track()`)
- `tests/unit/ui/terrain_view_and_lifecycle_remediation_test.gd` (new — GdUnit4 suite covering `TerrainView` malformed JSON/raw guards, `BackgroundCall` start-error/`_result` release/PREDELETE, `AudioBusController` unmute, `MusicDirector` null stream, `MapView` trigger zoom & reduced-motion)
- `production/qa/evidence/code-review-remediation/story-008-map-1280x720.png` (new — retained Vulkan screenshot)
- `production/qa/evidence/code-review-remediation/story-008-map-1920x1080.png` (new — retained Vulkan screenshot)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Terrain shader optimization, numerical guards, HDR clamp & decorrelated noise (`TR-travel-001`, `TR-ui-001`)
  - Setup: Launch the game on Windows Vulkan at `1280x720` and `1920x1080` in default `painted_land = true` mode (and test procedural `painted_land = false` in a unit/render check); inspect shader compilation logs.
  - Verify: Zero GLSL/Vulkan shader compile warnings or errors; zero references to removed uniforms `rect_size`, `relief_scale`, `light_dir`; no NaN pixels on exact tile grid lines or HDR bloom clipping on bright snow/water glints; water shimmer/warp shows natural 2D variation rather than 45° streaks.
  - Pass condition: Clean shader compile, zero visual artifacts in both `1280x720` and `1920x1080` Vulkan screenshots, and frame time remains `<= 16.7 ms` during pan/zoom.
- **AC-2**: `TerrainView` `Control` migration, defensive load guards & `MapView` pre-draw child sync (`TR-travel-001`)
  - Setup: Run automated unit tests passing corrupt JSON, missing binary file, and truncated byte arrays to `TerrainView.load_data()` / `_raw()`; pan and zoom the live map in Vulkan.
  - Verify: Malformed inputs fail cleanly without crashing `Image.create_from_data()`; `TerrainView` extends `Control` with no extra full-screen `ColorRect` base quad in `painted_land = true` mode; panning/zooming shows zero 1-frame tear or lag between terrain layers, alive smoke layer, and map overlays.
  - Pass condition: All `TerrainView` unit tests pass with `0` orphans and live map pan/zoom renders synchronously.
- **AC-3**: `MapView` `delta`-scaled trigger zoom, reduced motion, 4.7 line thickness & label layout caching (`TR-ui-001`)
  - Setup: Feed synthetic `InputEventJoypadMotion` trigger events at varying event frequencies with fixed total `delta` in unit tests; toggle OS/setting reduced motion; inspect map borders/routes/labels at `1280x720` and `1920x1080`.
  - Verify: Total zoom delta depends on elapsed `delta` rather than event count; `_load_alive()` honors `is_reduced_motion_active()` (including `DisplayServer.accessibility_should_reduce_animation() == 1`); map route/border lines are crisp and unbroken in Vulkan 4.7; steady-state redraws hit cached name layouts without per-draw recomputation.
  - Pass condition: Automated unit assertions pass and retained Vulkan screenshots show legible lines and labels at both resolutions.
- **AC-4**: `BackgroundCall` thread lifecycle & Audio bus/music director correctness (`TR-session-001`, `TR-ui-001`)
  - Setup: Run GdUnit4 tests covering `BackgroundCall` result clearing (`_result == null` after `finish()`), `NOTIFICATION_PREDELETE` drop while running (no crash/orphan), `Thread.start()` error path (via injectable/simulated failure), `AudioBusController.set_bus_volume_pct(bus, 0.0)` followed by `set_bus_volume_pct(bus, 60.0)`, and `MusicDirector._start_next_track()` with a missing audio file.
  - Verify: `BackgroundCall` never deadlocks `is_running()` on start error, releases `_result` on `finish()`, and joins cleanly on predelete; `AudioServer.is_bus_mute(idx)` becomes `true` at `0%` and `false` at `60%`; `MusicDirector.current_track()` remains unchanged when `load_stream()` returns `null`.
  - Pass condition: All automated assertions pass with `0` failures and `0` leaked threads/orphans.

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- Automated GdUnit4 suite: `python -I tools/run-tests-balanced.py tests/unit/ui/terrain_view_and_lifecycle_remediation_test.gd tests/unit/ui/audio_bus_controller_test.gd tests/unit/ui/music_director_test.gd tests/unit/ui/map_view_test.gd` (adjust exact existing test filenames on disk; exit code `0`, `0` failures, `0` orphans)
- Parse check on all modified `.gd` files
- Retained dual-resolution Vulkan screenshots (run-and-observe, non-waivable):
  - `production/qa/evidence/code-review-remediation/story-008-map-1280x720.png`
  - `production/qa/evidence/code-review-remediation/story-008-map-1920x1080.png`

**Status**: [x] Verified via Story 010 GdUnit4 gate & retained dual-resolution Vulkan screenshots (`story-008-map-1280x720.png`, `story-008-map-1920x1080.png`; see `production/qa/code-review-remediation-gate.md`)

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/code-review-remediation/story-010-remediation-e2e-parity-and-regression-gate.md`
