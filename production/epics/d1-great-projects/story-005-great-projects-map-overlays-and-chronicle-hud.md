# Story 005: Great Projects Near/Far Map Overlays, Chronicle/Alert Routing & HUD Parity

> **Epic**: Great Projects (Đại Công Trình — System #49)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: L
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/great-projects.md` (Visual/Audio Requirements; UI Requirements; `AC-GP-22`, `AC-GP-23`, `AC-GP-25`)
**UX Spec**: `design/ux/hud.md` (Elements `36–37`, `Great Project Map Overlays & Chronicle Hooks`, `Information Hierarchy`, `Feedback & Notification Systems`, `AC-HUD-GP-01..06`), `design/ux/reviews/great-projects-ux-review-log.md` (`B4`, `B5`, `R1`, `R3`, `R8`)
**Requirement**: `TR-ui-001`, `TR-ui-002`, `TR-session-001`, `TR-l10n-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade and Frontend Rule`, `ADR-0010: String Externalization, Localization, and TextNorm`
**ADR Decision Summary**: Implements `design/ux/hud.md` Elements `36` (Far-Map Inked Landmark Emblem) and `37` (Near-Map Staged Place Art Swap & Non-Colour State Glyphs) inside `src/ui/map/map_view.gd`, wires `holder_kind`-aware Chronicle / Season Summary / News Banner / Z1a alert jump routing, `AccessibilityServer.LIVE_POLITE` announcements, and audio cue hooks (`sfx_gp_stage_complete`, `sfx_gp_setback`) inside `src/ui/greybox/map_screen.gd`, and adds screen-reader/keyboard Great Project text parity to `src/ui/windows/places_panel.gd`, reading exclusively through pure-peek `GameQuery.map_great_projects(s)` and `TooltipLayer.set_tip()`.
**ADR Version**: `ADR-0005`: `2026-11-29`; `ADR-0006`: `2026-11-29`; `ADR-0010`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: Godot 4.7.1 AccessKit requires `Control.accessibility_live = AccessibilityServer.LIVE_POLITE` (removed `DisplayServer.AccessibilityLiveMode` breaks parse/runtime); tri-state OS queries MUST compare strictly against `== 1` (`DisplayServer.accessibility_should_reduce_animation() == 1`); dual-focus separates mouse and keyboard/gamepad focus; `CanvasItem` lines draw without antialiasing feather in 4.7 (widen ink outlines accordingly); never use built-in `Control.tooltip_text` (`ui_no_builtin_tooltips_test.gd` enforces).

**Control Manifest Rules (this layer)**:
- Required: Read continent-wide landmark state strictly through pure-peek `GameQuery.map_great_projects(s)` (`ADR-0006`); register all far-map emblem and near-map pill tooltips strictly via `TooltipLayer.set_tip()` (`ADR-0005`); route all labels and Chronicle lines through injected `loc.t()` / `loc.fmt.*` (`ADR-0010`); enforce `AccessibilityServer.LIVE_POLITE` on completion/setback banners and alerts; compare `DisplayServer.accessibility_should_reduce_animation() == 1` strictly; route Chronicle/banner/Z1a alert clicks by `holder_kind` (`"player"` → `AbodeScreen` `jump_to("monument")`; else camera glide to `place_id` at `region_zoom_px` + `ProvinceWindow` `P3 Works` focusing `focus_place_id`, `UX B4`); keep `V` / Gamepad `Y` open-land guard so `Y` on a focused far-map emblem opens its `TooltipLayer` card (`UX R8`); capture retained windowed Vulkan screenshots at `1280×720` and `1920×1080` per `.agents/docs/run-and-observe.md`.
- Forbidden: Never read `WorldDB` or `assets/data/*.json` directly in `src/ui/`; never print `+R` on the far paper campaign map (quiet far-map default); never reuse another place's stage sprite for a non-example place; never use colour alone for `building`, `unpaid`, or `damaged` indicators; never use `Control.tooltip_text`, `DisplayServer.AccessibilityLiveMode`, or GDScript truthiness on `DisplayServer.accessibility_*()`; never add to Z1–Z5 `chrome_share_max`.
- Guardrail: UI frame time `<= 16.7 ms` (never `> 33 ms`); `0%` added to Z1–Z5 `chrome_share_max`; every interactive far-map emblem and near-map state pill maintains `>= 24×24` screen-px hit target at `75%` `UiScale`; `>= 4.5:1` text contrast and `>= 3:1` non-text contrast.

---

## Acceptance Criteria

*From GDD `design/gdd/great-projects.md` (`AC-GP-22`, `23`, `25`) and UX Spec `design/ux/hud.md` (`AC-HUD-GP-01..06`):*

- [x] **Far-Map Monochrome Inked Emblem & Quiet Default (`TR-ui-001`, `AC-GP-22`, `AC-HUD-GP-01`, `AC-HUD-GP-02`)**: On the paper campaign map (`< gp_emblem_fade_from_px = 6.6` px/tile), renders one monochrome inked silhouette (`16×16` / `24×24` logical px, parchment halo `>= 4.5:1` contrast over paper and political tint) beside the place name **only** when `stage == N_k` and `standing_state == "intact"` (hidden for Stages `1..N_k-1`, `"unpaid"`, or `"damaged"`; zero `+R` printed on far map); fades monotonically across `6.6..9.6` px/tile and is hit-tested/focusable/clickable iff paper weight `>= 0.5` (clipped cleanly behind Z1–Z6); displays explicit crisp printed ink seal glyph (or `PlaceholderArt` in dev builds if texture path missing) until all 10 custom silhouettes ship; hover / `Q` / `F2` / Gamepad `Y` opens lockable `TooltipLayer` card from `GameQuery.map_great_projects(s)` showing EN + Hán-Việt name, `Stage S/N +R`, holder (or `Unheld`), cinnabar `Patron` badge, and 1-line Signature Perk summary; click / `Enter` / Gamepad `A` opens `ProvinceWindow` scrolled directly to `P3 Works` (while clicking the place diamond/name keeps standard place routing).
- [x] **Near-Map Staged Art Swap & Non-Example Fallback Pill (`AC-GP-22`, `AC-GP-23`, `AC-HUD-GP-03`)**: At region/local zoom (`>= near_to_px = 9.6` px/tile), swaps the place's miniature from `assets/map/places/stages/manifest.json` (`<kind>_<continent_id>_<s>.png` at manifest `tile` and `size_tiles`) for all 8/8 Year-0 landmarks (`5, 39, 21, 12, 34, 33, 47, 181`) and any matching example (`145, 4`), stepping down to `stage - 1` sprite when `"damaged"`, keeping built sprite with dimmed rim when `"unpaid"`, reverting to base sprite if decayed to Stage `0`, and preserving `tinh_that` (`181`) summit untouched; non-example places with no custom manifest entry retain their own base miniature plus a crisp engine-printed parchment `Stage X/N` pill (`<= 120` layout px, `>= 4.5:1` contrast, localized via `loc.t`).
- [x] **Non-Colour State Glyphs & `Reduced Motion` Compliance (`TR-l10n-001`, `AC-HUD-GP-04`)**: Near-map places in `work_phase == "building"` (hammer/scaffold + `<X>s`), `standing_state == "unpaid"` (dimmed rim + pause/warning glyph), and `standing_state == "damaged"` (cracked-stone glyph) render readable parchment-and-ink pills legible without colour alone; when in-game Reduced Motion is enabled OR `DisplayServer.accessibility_should_reduce_animation() == 1`, zero looping shimmer/aura/glow tweens run on monuments and camera jump glides land in 1 frame.
- [x] **`holder_kind`-Aware Chronicle / News Banner / Z1a Alert Routing, AccessKit & Audio (`TR-ui-002`, `AC-GP-25`, `AC-HUD-GP-05`)**: All 7 `history.great_project_*` entries render cleanly via `loc.t` + typed `text_params` across mid-save locale switches (`vi <-> en`); `great_project_completed` and player-Patron `great_project_setback` raise a non-blocking Z1a alert (counting inside `alerts_shown_max`, never displacing blocking alerts) + `4.5 s` hover-pausable news banner above Z4 + `Control.accessibility_live = AccessibilityServer.LIVE_POLITE` announcement + audio cues (`sfx_gp_stage_complete` / `sfx_gp_setback`); clicking any `great_project_*` Chronicle link, Season Summary line, news banner, or Z1a alert routes by `holder_kind` — opening `AbodeScreen` (`jump_to("monument")`) when `holder_kind == "player"`, or gliding camera to `place_id` (`region_zoom_px = 12`) and opening `ProvinceWindow` scrolled to `P3 Works` (`focus_place_id`) otherwise.
- [x] **Keyboard/Gamepad Reachability, `Places` Panel Text Parity & Visual Evidence (`AC-HUD-GP-06`)**: Map `Tab`/`Shift+Tab` and gamepad snap reach visible far-map emblems (weight `>= 0.5`); every clickable emblem and state pill has `>= 24×24` screen-px hit target at `75%` `UiScale`; `PlacesPanel` (`P`) exposes each known place's Great Project summary and jump to `ProvinceWindow` `P3 Works` in text; retained windowed Vulkan screenshots at `1280×720` and `1920×1080` verify far-map emblems, near-map Year-0 staged miniatures, non-example fallback pill, and state glyphs with zero clipping or chrome-budget regression.

---

## Implementation Notes

*Measured baseline files (`src/ui/greybox/map_screen.gd`: `8,801` nb / `1,453` br; `src/ui/map/map_view.gd`: `2,436` nb / `576` br; `src/ui/windows/places_panel.gd`: `971` nb / `175` br):*

- **Exact Map Renderer Paths (verified in repo):** Map canvas rendering, place sprite loading (`_load_sprites` at L203), zoom cross-fade, and map hit-testing live in **`src/ui/map/map_view.gd`**; HUD zones (`Z1–Z7`), Z1a alert row, news banner, audio trigger calls, `ProvinceWindow`/`AbodeScreen` opening, and `BackgroundCall` coordination live in **`src/ui/greybox/map_screen.gd`**.
- **Stage Sprite Swap Architecture (`map_view.gd`):** Load `assets/map/places/stages/manifest.json` index alongside `place_sprites` (cached once at map init; only great-project entries where `"project" != ""` or `"kind" != "level"`), indexing by `(continent_id, kind, stage) -> {file, tile, size_tiles}` and loading textures lazily on demand. Refresh active overlay data from `GameQuery.map_great_projects(s)` on initial load, season settle, and after Great Project actions (never per `_draw()` frame).
- **Quiet Far-Map Ink Seal Fallback:** When a project kind's monochrome silhouette texture is not yet present on disk, draw an explicit crisp printed ink seal glyph (stamped square seal mark with kind glyph on thin parchment halo, `>= 4.5:1` contrast) — or `PlaceholderArt` marker when an explicit configured texture path is missing in dev mode — matching `hud.md` Element 36.
- **Windowed Vulkan Run-and-Observe Procedure:** Follow `.agents/docs/run-and-observe.md` using `--shots` + cached test world (`ratings=off`) so only a clean single batch of Godot windows opens; inspect every retained PNG at `1280×720` and `1920×1080` visually before closing.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 006: `ProvinceWindow` Great Project cards / Pledge Stepper / Active Landmark Perk Banner and `AbodeScreen` `Monument` UI (Story 005 emits the standard `open_province_works` / `jump_to("monument")` handoff signals; Story 006 implements the destination card & monument sections).
- Story 007: 400-season balance & tick-budget regression gate.

---

## Files

*Expected code, test, and visual evidence files:*

- `src/ui/map/map_view.gd` (modify — Element 36 far-map monochrome inked emblem, zoom-band cross-fade & hit-testing, `TooltipLayer` wiring; Element 37 near-map staged sprite swap via `manifest.json`, non-example parchment `Stage X/N` pill, non-colour state glyphs, `Reduced Motion` static guard)
- `src/ui/greybox/map_screen.gd` (modify — `GameQuery.map_great_projects(s)` refresh wiring, `holder_kind`-aware Chronicle/Season Summary/news banner/Z1a alert jump routing, `AccessibilityServer.LIVE_POLITE`, `sfx_gp_stage_complete` / `sfx_gp_setback` hooks, `V`/`Y` open-land guard)
- `src/ui/windows/places_panel.gd` (modify — text-mode Great Project summary & jump link per known place row for screen-reader/keyboard parity)
- `tests/integration/ui/ui_great_projects_map_test.gd` (new — GdUnit4 integration suite covering `AC-GP-22`, `23`, `AC-HUD-GP-01..06`)
- `production/qa/evidence/great-projects-map-far-1280x720.png` (new — retained windowed screenshot)
- `production/qa/evidence/great-projects-map-far-1920x1080.png` (new — retained windowed screenshot)
- `production/qa/evidence/great-projects-map-near-1280x720.png` (new — retained windowed screenshot)
- `production/qa/evidence/great-projects-map-near-1920x1080.png` (new — retained windowed screenshot)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Far-map emblem visibility, zoom band, tooltip & click routing (`AC-GP-22`, `AC-HUD-GP-01`, `02`)
  - Setup: Open `MapScreen` / `MapView` with Year-0 intact landmarks (`continent_id 5, 21, 181`), `continent_id 39` at Stage `4/5` then advanced to Stage `5/5` (`R = 2`, Patron) and toggled to `"unpaid"` / `"damaged"`.
  - Verify: Zero emblem at Stages `1..4`, `"unpaid"`, or `"damaged"`; monochrome emblem appears at Stage `5` `"intact"` with zero `+R` printed on far map; hit-tested iff paper weight `>= 0.5`; `Q`/`F2`/hover opens lockable `TooltipLayer` card showing `Stage 5/5 +2` + `Patron`; click/`Enter` opens `ProvinceWindow` at `P3 Works`.
  - Pass condition: All far-map assertions pass with `0` built-in tooltips.
- **AC-2**: Near-map `manifest.json` stage swap, non-example fallback pill, state glyphs & `Reduced Motion` (`AC-GP-22`, `23`, `AC-HUD-GP-03`, `04`)
  - Setup: Inspect all 8/8 Year-0 landmarks at `>= 9.6` px/tile, a non-example place at Stage `2/3`, and fixtures in `"building"`, `"unpaid"`, `"damaged"` states with Reduced Motion enabled.
  - Verify: All 8/8 Year-0 landmarks resolve their exact manifest stage sprite; non-example place keeps base sprite + printed `Stage 2/3` pill; distinct non-colour state glyphs render; Reduced Motion halts all monument tweens and lands camera jumps in 1 frame.
  - Pass condition: All near-map sprite, fallback, glyph, and Reduced Motion checks pass.
- **AC-3**: `holder_kind` Chronicle/Z1a alert routing, `LIVE_POLITE`, `PlacesPanel` parity & frontend boundary (`AC-GP-25`, `AC-HUD-GP-05`, `06`)
  - Setup: Trigger all 7 `history.great_project_*` events across both `holder_kind == "sect"` and `holder_kind == "player"`, hot-switch `en <-> vi`, and run `ui_frontend_rule_test.gd` + `ui_no_builtin_tooltips_test.gd`.
  - Verify: Zero raw loc keys, `AccessibilityServer.LIVE_POLITE` set, `holder_kind == "player"` jumps to `AbodeScreen` `Monument`, `holder_kind != "player"` glides camera + opens `ProvinceWindow` `P3 Works`, `PlacesPanel` lists monument summaries, and dual-resolution screenshots (`1280×720`, `1920×1080`) visually confirm crisp layout.
  - Pass condition: All integration tests, static UI rule gates, and visual inspections pass.

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- Combined Story 005 + 006 + Legacy UI GdUnit4 suite: `python -I tools/run-tests-balanced.py tests/integration/ui/ui_great_projects_map_test.gd tests/integration/ui/ui_great_projects_windows_test.gd tests/unit/ui/ui_province_panel_test.gd tests/unit/ui/ui_abode_screen_test.gd tests/integration/ui/ui_frontend_rule_test.gd tests/integration/ui/ui_no_builtin_tooltips_test.gd --jobs 6` — **PASS** (`47` cases across `6` units in `3` buckets: `ui_great_projects_map_test.gd` `4` cases, `ui_great_projects_windows_test.gd` `5` cases, legacy UI + static gates `38` cases; `0` errors, `0` failures, `0` orphans, exit code `0`)
- Companion regression suite: `python -I tools/run-tests-balanced.py tests/unit/ui/ui_map_zoom_test.gd tests/unit/crafting/talisman_query_and_actions_test.gd --jobs 2` — **PASS** (`33` cases across `2` units, `0` errors, `0` failures, `0` orphans, exit code `0`)
- L10n CI gate: `python -I tools/l10n/run_l10n_ci.py --skip-godot` — **PASS** (`C_ui(vi/en)=1.0000/1.0000` across `2960` keys, `C_data_P0=1.0000/1.0000`, `C_data_P1=1.0000/1.0000`, `K_collision=0`, `violations=0`, exit code `0`)
- Retained windowed Vulkan screenshots (`Godot 4.7.1`, Forward+ `AMD Radeon RX 9070 XT`) visually inspected:
  - `production/qa/evidence/great-projects-map-far-1280x720.png`
  - `production/qa/evidence/great-projects-map-far-1920x1080.png`
  - `production/qa/evidence/great-projects-map-near-1280x720.png`
  - `production/qa/evidence/great-projects-map-near-1920x1080.png`
- `Run result: OBSERVED — Far campaign map renders monochrome inked square seal emblems with parchment halos only on completed intact landmarks (Thiên Xu Tông 城, Nam Phố Đường 閣, Tử Điện Thành 陣 + cinnabar Patron dot; zero +R on map; incomplete landmarks quiet), lockable TooltipLayer card, compact GreatProjectNewsBanner above Z4, and Z1a alerts without displacing blocking alerts; near region map swaps Year-0 manifest stage miniatures (Thải Chi Cốc dan_lo_12_2.png + hammer 3s pill, Đào Sa Thị thuong_hoi_quan_47_3.png dimmed rim + ||! unpaid pill) and displays non-example base miniatures with Stage 2/3 parchment pill (Đà Công Thôn) and cracked-stone damaged glyph + Stage 2/4 (Bạch Thạch Thôn), clean at 1280×720 and 1920×1080 with zero clipping or chrome overflow — production/qa/evidence/great-projects-map-{far,near}-{1280x720,1920x1080}.png.`

**Status**: [x] Verified

---

## Dependencies

- Depends on: `production/epics/d1-great-projects/story-004-great-projects-gamequery-l10n-and-audio-cues.md`
- Unlocks: `production/epics/d1-great-projects/story-007-great-projects-e2e-balance-perf-and-regression-gate.md`
