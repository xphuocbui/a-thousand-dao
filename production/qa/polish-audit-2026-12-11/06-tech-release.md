# Technical Health, Performance, Packaging & Release Readiness Audit

**Lane:** `@tech-release-auditor`  
**Date:** 2026-12-11  
**Target:** *Ten Thousand Daos* (`Vạn Đạo Trường Sinh`), Godot `4.7.1`, `main` HEAD `8341933b7`  
**Scope:** Live headless verification gates (run strictly serially), asset/PCK & save budgets (`project.yaml`), codebase & native DLL/WASM hygiene, CI/repo hygiene, and Windows first-launch/release readiness.

---

## Executive Summary

1. **Core runtime engineering is clean and green — with one live CI breakage:** Headless boot (`0`), full 632-screen UI crawl (`0/0/0/0` findings, `5.11s` worldgen), `ADR-0006` UI-boundary rule suite (`3/3`), L10n CI (`3,854` keys, `0` violations), compiled-build linter (`1,833` builds, `0` P0/P1), native DLL freshness, and WASM parity (`1,012.4 KiB`, `diff <= 1e-12`) all **PASS**. However, **`tools/site/verify_site.py` FAILS (`33/34`, EXIT `1`)** because its sharpness unit check hardcodes `(128, 128)` for `map/symbols/city.png`, broken by the 2026-12-11 Map UX `256×256` symbol upgrade (`TR-02`).
2. **Release packaging has a critical size & hygiene blocker (`TR-01`, `TR-06`, `TR-07`):** `export_presets.cfg` does **not** exclude `build/*` (which already leaked `97.58 MiB` into the stale `2026-12-06` `.pck` and has now grown to `13.77 GiB`), and `1,183` newly added 2026-12-08 place banners (`assets/art/places/*.webp`) + `339` other art assets were imported at `compress/mode=0` (Lossless), inflating `1.72 GiB` of source assets into **`4.49 GiB` (`4,596.51 MiB`)** of active `.godot/imported/` textures. Fixing `export_presets.cfg`, switching those `.import` files to `compress/mode=1`, and excluding two unreferenced `94.59 MiB` map textures will cut a fresh release `.pck` from **`~4.8+ GiB` down to `~1.8–2.1 GiB`** (`$0 in-repo`).
3. **First-launch & save-budget polish gaps stand between the repo and a player-ready release (`TR-03`, `TR-04`, `TR-05`):** Real player autosaves on disk measure **`26.53 MiB`**, breaching `project.yaml`'s `save_size_mib: 25` budget (gzip level 6 shrinks them `9.22×` to **`2.88 MiB`**). Cold launch drops returning players straight into a mandatory `5.1s` fresh seed-7 `"Vô Danh"` worldgen with no Title/Continue gate, forces fullscreen with zero in-game Display Mode/Resolution/VSync settings, and ships without a Windows `.exe` icon, version string, or product metadata.

---

## Live Verification Gate Table (HEAD `8341933b7`)

All Godot processes were executed strictly serially (headless only, zero overlap).

| Gate | Command | Verdict | Exact Numbers / Notes |
|---|---|---|---|
| **Headless Boot Smoke** | `Godot_v4.7.1-stable_win64_console.exe --headless --path . --quit-after 5` | **PASS** *(2 warnings)* | EXIT `0` (`30s`). Emits 2× `Nodes with non-equal opposite anchors` warnings (`TR-08`). |
| **Headless UI Crawl** | `Godot_v4.7.1-stable_win64_console.exe --headless --path . --script tools/qa/crawl_ui.gd` | **PASS** *(8 warnings)* | EXIT `0` (`2m06s`). `screens=632 text_findings=0 layout_findings=0 runtime_findings=0 orphan_delta=0`, `World ready in 5111 ms`. 2× anchor + 6× `grab_focus` warnings (`TR-08`). |
| **ADR-0006 UI Boundary** | `python -I tools/run-tests-balanced.py tests/integration/ui/ui_frontend_rule_test.gd --jobs 1` | **PASS** | EXIT `0` (`11.3s`). `3/3` cases PASS, `0` UI/gameplay layer violations. |
| **L10n Launch CI** | `python -I tools/l10n/run_l10n_ci.py --skip-godot` | **PASS** | EXIT `0`. `C_ui(vi/en)=1.0000/1.0000` (`3,854` keys), `C_data_P0=1.0000/1.0000` (`13,375` recs), `C_data_P1=1.0000/1.0000` (`7,071` recs), `K_collision=0`, `violations=0`. |
| **Compiled Build Linter** | `python -I tools/design/world/lint_compiled_builds.py --check` | **PASS** | EXIT `0`. `1,833` living builds linted (`P0 author=0, P0 engine=0, P1=0`). |
| **WASM Parity Check** | `node native/fight_core/wasm/verify_wasm.cjs` | **PASS** | EXIT `0`. `fight_core.wasm = 1,036,660 B` (`1,012.4 KiB < 1.2 MB`), `diff <= 1e-12`, 1-fight latency `0.54 ms`. |
| **Compendium Verify** | `python -I tools/site/verify_site.py` | **FAIL** | **EXIT `1` (`33` passed, `1` failed):** `--web-optimize` sharpness check failed on `map/symbols/city.png: got (256, 256), downscaled=False` (`TR-02`). |
| **Native DLL Freshness** | Timestamp audit (`bin/windows/*.dll` vs `native/*/src`) | **PASS** *(export stale)* | `bin/windows/fight_core*.dll` (`2026-12-10 15:24`) newer than `dao_do_allocator.cpp` (`15:19`); `world_core*.dll` (`2026-12-04 22:37`) newer than `world_people_solver.hpp` (`18:15`). `build/windows/` export binaries are stale (`2026-12-06`, `TR-05`). |
| **Codebase Hygiene Scan** | Static scan of `src/**/*.gd` | **PASS** | `0` `TODO`/`FIXME`/`HACK`/`XXX`; `19` bare `print()` calls (all in `debug_terminal`, `map_shot_harness`, or debug/test-guarded `map_screen.gd`). |

---

## Ranked Findings

### TR-01 — Release `.pck` Bloat & `build/` Staging Leak Would Balloon Export to ~5+ GiB
- **Severity:** `P0`
- **Player Impact:** Download and install size explodes by **`~2.7–3.0 GiB`** unnecessarily (from a lean `~1.8–2.1 GiB` to **`~4.8+ GiB`**, or much higher if raw staging PNGs/JSONs under `build/` get swept in), inflating distribution bandwidth, cold-load I/O, and VRAM/RAM usage.
- **Concrete Evidence:**
  - `export_presets.cfg:42-43` (preset 1 `Windows Desktop`): `include_filter="*.json, *.bin, *.po, *.mo, *.otf, *.ttf, *.webp, *.png, *.ogg, *.mp3, *.wav, *.tres"` with `exclude_filter="prototypes/*, design/*, production/*, tools/*, studio-tests/*, tests/*, reports/*, docs/*, addons/gdUnit4/*, dist/*, site/*"` — **`build/*`, `native/*`, `.agents/*`, `.claude/*` are NOT excluded**.
  - Direct binary TOC parse of existing `build/windows/TenThousandDaos.pck` (`2,337.36 MiB`, `11,935` entries, exported `2026-12-06`) proves **`97.58 MiB` of internal dev/staging artifacts already leaked into the release `.pck`**: `build/l10n-zh/` (`94.22 MiB`, incl. `zh_CN_b120/manifest.json` `34.74 MiB`, `zh_TW/manifest.json` `32.87 MiB`, `zh_CN/cache.json` `16.98 MiB`), `build/qa-prose/` (`2.49 MiB`), `build/qa-visual/` (`0.77 MiB`), and `build/smoke-tests/` (`0.10 MiB`). Today `build/` totals **`13,769.35 MiB` (`6,820` files)** and lacks a root `.gdignore`.
  - Deduplicated audit of active `.godot/imported/` files referenced by `assets/**/*.import` totals **`4,596.51 MiB` (`8,024` files)** from only `1,756.15 MiB` of source assets because recent asset imports defaulted to `compress/mode=0` (**Lossless**) instead of `compress/mode=1` (**Lossy**):
    - `assets/art/places/`: `544.48 MiB` source -> **`2,225.46 MiB`** imported (`4.1×`; `311` older banners use `mode=1`, while all `1,183` new 2026-12-08 banners use `mode=0`, e.g., `1000.webp` `438.6 KiB -> 1,969.3 KiB` vs `1.webp` `276.1 KiB -> 413.0 KiB`).
    - `assets/portraits/cast/`: `451.45 MiB` -> **`862.96 MiB`** (`1,930` at `mode=1`, `188` newer portraits at `mode=0`).
    - `assets/art/tiles/`: `30.13 MiB` -> **`172.88 MiB`** (`5.7×`, `113/113` at `mode=0`).
    - `assets/portraits/tribulation/`: `10.61 MiB` -> **`49.14 MiB`** (`4.6×`, `30/30` at `mode=0`).
    - `assets/portraits/beasts/`: `2.62 MiB` -> **`12.06 MiB`** (`4.6×`, `8/8` at `mode=0`).
- **Root Cause & Fix Sketch:** New assets imported via `--headless --import` inherit Godot's default `compress/mode=0` (Lossless), which re-encodes WebPs into multi-MB lossless `.ctex` files, while `export_presets.cfg` omitted `build/*`.
  1. Add `build/*, native/*, .agents/*, .claude/*` to `export_presets.cfg:43` `exclude_filter` and place `.gdignore` at `build/.gdignore`.
  2. Batch-update `compress/mode=1` (`compress/lossy_quality=0.85`) on `assets/art/places/*.webp.import`, `assets/portraits/{cast,tribulation,beasts}/*.webp.import`, and `assets/art/tiles/*.webp.import`, then run `--headless --import`.
  - **Cost & Effort:** `$0 in-repo`, Effort `S` (saves `~2.7–3.0 GiB` on `.pck`).
- **Cross-Lane Links:** `@ui-visual-auditor` (verify visual parity at `lossy_quality=0.85` on 1–2 banners/portraits); links to `TR-06`, `TR-07`.

---

### TR-02 — Live Compendium Regression: `tools/site/verify_site.py` Fails (`33/34`, EXIT 1) & `site-pages.yml` Blind Spot
- **Severity:** `P0`
- **Player Impact:** Compendium GitHub Pages deployment (`.github/workflows/site-pages.yml`) is **currently broken on `main`** and will fail on the next push touching `site/**`, `tools/site/**`, or `assets/data/**`; additionally, the live Compendium map still displays only `18` legacy generic/Great Sect symbols instead of the `80` newly upgraded map symbols.
- **Concrete Evidence:**
  - Live command `python -I tools/site/verify_site.py` exited `1`:
    ```text
    [FAIL] --web-optimize sharpness sample check failed: icon map/symbols/city.png: got (256, 256), downscaled=False
    VERIFICATION FAILED: 33 passed, 1 failed.
    ```
  - `tools/site/verify_site.py:1546-1550` hardcodes `if im_icon.size != (128, 128) or r_icon["downscaled"]:` — broken by commit `912ee92f8` (`feat(art,map): upgrade all 80 map landmark symbols to grand tinted ivory-white`), which replaced `assets/map/symbols/*.png` with `256×256` RGBA PNGs.
  - `.github/workflows/site-pages.yml:6-9` triggers only on `site/**`, `tools/site/**`, `assets/data/**` — omitting `assets/map/**`, which allowed `912ee92f8` to land without running `verify_site.py`.
  - `tools/site/export_map_geo.py:800-896` scans only `assets/map/symbols/*.png` and asserts `len(symbols) == 18`, ignoring the `56` bespoke Minor Sect & Sect Hall icons in `assets/map/symbols/places/`.
- **Root Cause & Fix Sketch:** Update `tools/site/verify_site.py:1549` to compare output dimensions against the source image's native size (or `(256, 256)`) while still asserting `downscaled == False`; add `assets/map/**` to `.github/workflows/site-pages.yml:6-9`; optionally extend `export_map_geo.py` to export `assets/map/symbols/places/` for map parity.
  - **Cost & Effort:** `$0 in-repo`, Effort `S`.
- **Cross-Lane Links:** `@ui-visual-auditor` (notified on board `#7` regarding Map UX `256×256` icon upgrade); links to `TR-09`.

---

### TR-03 — Live Save Files Exceed `25 MiB` Budget (`26.53 MiB` Uncompressed JSON vs `2.88 MiB` Gzipped)
- **Severity:** `P1`
- **Player Impact:** Autosaves every 4 seasons (`ui_windows.json:73`) write `26.5+ MiB` of uncompressed text (`3` rotating autosave slots = `~80 MiB` + manual saves), exceeding the `project.yaml` `25 MiB` budget on early-game worlds and risking slower save/load pauses or eventually hitting `SaveStore.MAX_READ_BYTES` (`64 MiB`, `save_store.gd:9`) in multi-century Continue-mode worlds with growing `events`/`ties`/`items` tables.
- **Concrete Evidence:**
  - `project.yaml:71` defines `save_size_mib: 25`.
  - Live measured saves in `%APPDATA%/Godot/app_userdata/Ten Thousand Daos/saves/`:
    - `autosave_1.json`: **`26.530 MiB`** (`27,819,227 B`) — **+6.1% over budget**
    - `autosave_2.json`: **`26.531 MiB`**
    - `smoke_test.json`: **`25.619 MiB`**
  - Table breakdown of `autosave_1.json`: `db.tables.people` **`16.973 MiB`** (`5,183` rows), `items` **`6.220 MiB`** (`15,203` rows), `places` `1.687 MiB` (`1,536` rows), `ratings` `1.093 MiB` (`5,023` rows), `rating_current` `1.061 MiB`, `provinces` `0.972 MiB`, `ties` `0.729 MiB`, `events` `0.480 MiB`.
  - `src/core/save/save_store.gd:28-30` writes plain `JSON.stringify(data, "", false, true)`.
  - Measured Python `gzip.compress(..., compresslevel=6)` on `autosave_1.json`: **`2.877 MiB` (`3,017,227 B`, `10.8%` of raw, `9.22×` ratio)**.
- **Root Cause & Fix Sketch:** Pure UTF-8 JSON with 5,000+ structurally repetitive `people` and 15,000+ `items` dictionaries compresses nearly 10×. Add transparent gzip write/read in `AtomicFileStore` / `SaveStore` using Godot's built-in `PackedByteArray.compress(FileAccess.COMPRESSION_GZIP)` with magic-byte (`0x1F 0x8B`) auto-detection on read so legacy plain-text `.json` saves remain 100% readable while new saves drop to `~3 MiB` (keep `MAX_READ_BYTES` guard on decompressed output to prevent zip-bomb OOM).
  - **Cost & Effort:** `$0 in-repo`, Effort `M`.
- **Cross-Lane Links:** `@systems-balance-auditor` (multi-century Continue-mode world growth); links to `TR-12`.

---

### TR-04 — First-Launch & Display Settings Gap: Forced 5.1s Seed-7 Worldgen Every Boot & No In-Game Fullscreen/Windowed/Resolution Controls
- **Severity:** `P1`
- **Player Impact:**
  1. **Returning players cannot continue from launch:** Double-clicking the game always spends `~5.1s` generating a brand-new hardcoded seed-7 `"Vô Danh"` (`tan_tu`, `male`) world, then pops the "A New Life" summary, forcing the player to dismiss it, press `Esc -> Load Game`, and wait a second load cycle to resume their save.
  2. **Brand-new players bypass character creation:** New players land directly in an already-rolled `"Vô Danh"` life instead of choosing One Life vs Continue, Fated vs Self-Made, Origin, and Name on first launch.
  3. **Zero display settings:** The game forces `Window.MODE_FULLSCREEN` on every launch (`map_screen.gd:475`), with no in-game toggle for Windowed / Borderless / Fullscreen, Resolution, or VSync; multi-monitor or ultrawide players cannot switch to windowed mode without passing an undocumented CLI flag (`--windowed`).
- **Concrete Evidence:**
  - `src/app/bootstrap.gd:6,63` transitions straight to `res://src/ui/greybox/map_screen.tscn` (no Title/Landing scene exists anywhere in `src/`).
  - `src/ui/greybox/map_screen.gd:473-475`: `if not shot_or_demo and not OS.get_cmdline_args().has("--windowed"): get_window().mode = Window.MODE_FULLSCREEN`.
  - `src/ui/greybox/map_screen.gd:550,789`: unconditionally starts `_new_game(seed_v=7)` with `{"mode": "roll", "name": "Vô Danh", "gender": "male", "origin": "tan_tu"}` (`World ready in 5111 ms` measured live in `crawl_ui.gd`).
  - `assets/data/ui_windows.json:18-42` and `src/ui/windows/game_menu.gd:80-134` define 22 settings across Accessibility/Tooltips, Map/Interface, Audio, and Language/Notifications, with **0 display/video settings**.
- **Root Cause & Fix Sketch:** The current boot path is still the greybox fast-dev bootstrap.
  1. Add a lightweight Title/Landing overlay (reusing Rosewood/painted-banner styling) before triggering `_new_game()` in non-test runs: **Continue** (latest valid save if present), **New Game** (opens Birth/New Game setup), **Load Game**, **Settings**, **Wiki**, **Quit**.
  2. Add `display_mode` (`fullscreen` / `borderless` / `windowed`) and `vsync` (`on` / `off`) to `assets/data/ui_windows.json` `"settings"`, `PlayerSettings`, and `GameMenu`, applying `DisplayServer.window_set_mode()` / `DisplayServer.window_set_vsync_mode()` in `MapScreen._ready()` (honoring `--windowed` CLI override for test runs).
  - **Cost & Effort:** `$0 in-repo`, Effort `M`.
- **Cross-Lane Links:** `@loop-feel-auditor` (first-10-minutes onboarding & New Game flow), `@ui-visual-auditor` (Title screen & Settings UX parity).

---

### TR-05 — Incomplete Windows Release Packaging (`project.godot`, `export_presets.cfg`, Missing Version & Stale Export)
- **Severity:** `P1`
- **Player Impact:** Shipping today produces an unbranded `TenThousandDaos.exe` with the default Godot robot icon, empty Windows File Properties / Task Manager metadata, an exposed `TenThousandDaos.console.exe` debug wrapper alongside the game binary, and no visible version number anywhere in-game for player bug reports or support triage.
- **Concrete Evidence:**
  - `project.godot:1-23` defines only `config/name`, `run/main_scene`, `config/features`, `buses/default_bus_layout`, and `renderer/rendering_method` — missing `config/version`, `config/icon`, and `config/description`.
  - `export_presets.cfg:57-63` (`preset.1` `Windows Desktop`):
    - `debug/export_console_wrapper=2` (`2 = Debug and Release` in Godot 4, which already generated `build/windows/TenThousandDaos.console.exe`).
    - `application/modify_resources=false` (disables embedding custom `.ico`, `file_version`, `product_version`, `company_name`, `product_name`, `copyright`).
    - `codesign/enable=false` (Windows SmartScreen warning on unsigned binaries — expected until code-signing cert is acquired, but must be tracked on launch checklist).
  - `src/ui/windows/game_menu.gd:148-150` displays only world seed & date in the footer; grep across `src/` found `0` `config/version` / `APP_VERSION` / `GAME_VERSION` references.
  - `build/windows/` artifacts (`TenThousandDaos.exe`, `TenThousandDaos.pck`, `fight_core.windows.template_release.x86_64.dll`) are stale from `2026-12-06 07:27` — predating Acts VII–XI, Sprints 1–5, Audio Expansion, Fight VFX, 1,494 Place Banners, Map UX, and Paradox UI.
- **Root Cause & Fix Sketch:** Set `config/version="0.x.y"` and `config/icon` in `project.godot`; set `debug/export_console_wrapper=1` (Debug Only) and `application/modify_resources=true` with `.ico` + Windows version metadata in `export_presets.cfg`; render `ProjectSettings.get_setting("application/config/version", "dev")` in `GameMenu`'s footer; rebuild `build/windows/` after resolving `TR-01` and `TR-07`.
  - **Cost & Effort:** `$0 in-repo`, Effort `S` (code-signing cert external if distributing outside Steam).
- **Cross-Lane Links:** `@ui-visual-auditor` (custom app `.ico` asset from art bible crest).

---

### TR-06 — `28.77 GiB` `.godot/imported/` Cache Explosion & `28,223` Spurious `.import` Files Outside `assets/`
- **Severity:** `P1`
- **Player Impact:** Indirect engineering & build impact: local repo footprint exceeds **`79 GiB`** (excluding `.git`), Godot `--import` and editor/CLI boots scan tens of thousands of non-game pipeline images, and GitHub Actions `.godot/imported` cache/imports risk unnecessary churn or bloat.
- **Concrete Evidence:**
  - Top-level `.gdignore` audit shows `design/`, `native/`, `production/`, and `site/` have `.gdignore`, while **5 massive non-runtime directories lack `.gdignore`**:
    - `tools/` (`17,966.81 MiB`, `26,614` files — **`10,296` `.import` files generated!** Driven by `tools/asset-pipeline/portraits` `9.09 GiB` & `tools/asset-pipeline/icons` `8.00 GiB`)
    - `build/` (`13,769.35 MiB`, `6,820` files — **`3,122` `.import` files!**)
    - `dist/` (`861.15 MiB`, `11,964` files — **`5,967` `.import` files!**)
    - `reports/` (`744.37 MiB`, `52,832` files — **`6,000` `.import` files!**)
    - `prototypes/` (`666.73 MiB`, `6,642` files — **`2,837` `.import` files!**)
  - Total spurious `.import` files outside `assets/`: **`28,223` files**.
  - `.godot/` on disk is **`28,773.74 MiB` (`85,777` files)**, of which **`24,128.87 MiB` (`34,504` files)** in `.godot/imported/` are NOT referenced by any `assets/**/*.import` file!
- **Root Cause & Fix Sketch:** Godot recursively imports every image/audio file under the project root unless a `.gdignore` file exists in that directory. Place `.gdignore` in `tools/`, `build/`, `dist/`, `reports/`, and `prototypes/`, delete the `28,223` spurious `.import` files in those 5 directories, and wipe/re-import `.godot/imported/` cleanly (reclaiming `~24+ GiB` disk space immediately).
  - **Cost & Effort:** `$0 in-repo`, Effort `S`.
- **Cross-Lane Links:** Directly reinforces `TR-01`.

---

### TR-07 — `94.59 MiB` of Unreferenced / Site-Only Map Textures Packed Into Release `.pck`
- **Severity:** `P2`
- **Player Impact:** Wastes **`94.59 MiB`** of the player's download/PCK on two giant textures (`#1` and `#2` largest entries in the entire `.pck`) that the Godot game never loads at runtime.
- **Concrete Evidence:**
  - `assets/map/map_paper_16px.jpg` (`19.69 MiB` source -> **`58.99 MiB`** `.ctex`, **#1 largest file in `TenThousandDaos.pck`**): `0` references in `src/` or `assets/data/` (referenced only once in `tools/`).
  - `assets/map/map_near_relief.jpg` (`11.84 MiB` source -> **`35.60 MiB`** `.ctex`, **#2 largest file in `TenThousandDaos.pck`**): `0` references in `src/` or `assets/data/` (`assets/data/ui_hud.json:289-290` loads `map_far_paper.jpg` and `map_paper_overview.jpg`). Note: `map_near_relief.jpg` *is* referenced by Compendium `site/` (`verify_site.py` media check), so it must remain on disk or be moved with a `site/` update.
  - Also note 6 UI banner PNGs in `assets/art/ui_banners/` (`0.51–0.80 MiB` each, `6.73 MiB` total) could be WebP, and `assets/map/terrain/biomes_array.png` is `42.64 MiB` PNG on disk (properly VRAM-compressed to `25.33 MiB` `.bptc.ctexarray` in `.pck`).
- **Root Cause & Fix Sketch:** Add `assets/map/map_paper_16px.jpg*, assets/map/map_near_relief.jpg*` to `export_presets.cfg` `exclude_filter` (keeps Compendium `site/` intact while dropping `94.59 MiB` from `.pck` immediately).
  - **Cost & Effort:** `$0 in-repo`, Effort `S`.
- **Cross-Lane Links:** Links to `TR-01`, `TR-02`; also note `@sensory-juice-auditor` (`#8`, `SJ-01`) confirmed `25/66` shipped OGG music tracks (`~37.9%` of the `214.43 MiB` `assets/audio/music/` `.pck` budget) are currently unreachable in live play due to `GameQuery.sect()` / `map_screen.gd:6107` wiring mismatches — fixing those unlocks `~80 MiB` of already-packed OST for `$0`.

---

### TR-08 — Runtime Engine Warnings on Every Boot & UI Crawl (6× `grab_focus` AccessKit + 2× Anchor Override)
- **Severity:** `P2`
- **Player Impact:** Pollutes logs/console on every launch and window open; calling `grab_focus()` on `FOCUS_ACCESSIBILITY`-only controls without a screen reader silently fails to move keyboard focus, creating subtle keyboard-navigation dead spots.
- **Concrete Evidence:**
  - Every cold boot (`--quit-after 5` and `crawl_ui.gd`) emits 2×:
    `WARNING: Nodes with non-equal opposite anchors will have their size overridden after _ready(). at: _set_size (scene/gui/control.cpp:1519)`
  - `tools/qa/crawl_ui.gd` emits 6×:
    `WARNING: This control can grab focus only when screen reader is active... at: grab_focus (scene/gui/control.cpp:3000)`
    `[0] focus_now (res://src/ui/windows/window_ui_helpers.gd:902) / [1] _focus_now (res://src/ui/windows/game_window.gd:645)`
  - `src/ui/windows/window_ui_helpers.gd:900-902` checks `is_instance_valid(c) and c.is_inside_tree() and c.is_visible_in_tree()` without verifying `c.focus_mode == Control.FOCUS_ALL` (or `c.get_tree().is_accessibility_enabled()`).
  - Candidate anchor-size sites found in boot-instantiated controls (`src/ui/fight/fight_screen.gd:304`, `src/ui/tooltip/tooltip_layer.gd:229`, `src/ui/windows/window_ui_helpers.gd:945`).
- **Root Cause & Fix Sketch:**
  1. Guard `window_ui_helpers.gd:901` with `and (c.focus_mode == Control.FOCUS_ALL or (c.focus_mode == Control.FOCUS_ACCESSIBILITY and c.get_tree().is_accessibility_enabled()))`.
  2. Audit the 2 `_ready()`-time `.size =` assignments on full-rect-anchored controls and use `set_deferred(&"size", ...)` or top-left anchors so headless boot emits **0 engine warnings**.
  - **Cost & Effort:** `$0 in-repo`, Effort `S`.
- **Cross-Lane Links:** `@ui-visual-auditor` (keyboard focus & AccessKit accessibility; reported on board `#7`).

---

### TR-09 — GitHub Actions CI Misses Fast Static Gates (L10n, Build Linter, WASM Parity, UI Crawl, Site Verify)
- **Severity:** `P2`
- **Player Impact:** Regressions like `TR-02`, L10n key leaks, WASM drift, or `crawl_ui.gd` layout/orphan breaks can merge to `main` undetected whenever contributors forget to run the full local checklist.
- **Concrete Evidence:**
  - `.github/workflows/tests.yml` runs `registry.sh validate`, Python combat parity, Linux/Windows native builds, ASan+UBSan, and parallel GdUnit4 — an excellent engineering core — but **omits**:
    1. `python -I tools/l10n/run_l10n_ci.py --skip-godot` (`~3s`)
    2. `python -I tools/design/world/lint_compiled_builds.py --check` (`~2s`)
    3. `node native/fight_core/wasm/verify_wasm.cjs` (`~1s`)
    4. `Godot --headless --path . --script tools/qa/crawl_ui.gd` (`~2m`, already has Godot + `.godot/imported` in `godot-gdunit4` job)
  - `.github/workflows/site-pages.yml:6-9` omits `assets/map/**` and `assets/portraits/**` from push path triggers, letting `912ee92f8` break `verify_site.py` silently.
- **Root Cause & Fix Sketch:** Add the three sub-5-second Python/Node checks to `registry-and-python-parity` in `tests.yml`, add `crawl_ui.gd` as a step in `godot-gdunit4`, and widen `site-pages.yml` path triggers to include `assets/map/**`.
  - **Cost & Effort:** `$0 in-repo`, Effort `S`.
- **Cross-Lane Links:** `@narrative-l10n-auditor` (L10n CI protection), `@systems-balance-auditor` (compiled-build lint protection); links to `TR-02`.

---

### TR-10 — Test Coverage Gaps on 2026-12-11 UI Polish Commits & Repo Working-Tree Hygiene
- **Severity:** `P2`
- **Player Impact:** Recently merged UI polish (`fa16a785b`, `8341933b7`) relies solely on visual screenshots and `crawl_ui.gd` smoke rather than targeted unit assertions, risking silent regressions during subsequent UI tweaks; untracked QA PNGs and a leftover git worktree clutter repo operations.
- **Concrete Evidence:**
  - `git log -n 12` diff audit:
    - `fa16a785b` (`Increment Round 2`): modified **`23` `src/**/*.gd` files**, **`0` `tests/**/*.gd` files**.
    - `5634cf4b6` (`Increment Round 1`): modified **`33` `src/**/*.gd` files**, only `1` test file.
    - `8341933b7` (`harmonize MapTableVignette`): modified `src/ui/greybox/map_screen.gd`, `0` test files.
  - `git status --short` shows **`21` untracked screenshot files/folders** under `production/qa/evidence/map-ux-overnight/` and `production/qa/evidence/ui-ux-overnight/`.
  - `git worktree list` shows an unpruned stale worktree: `C:/Users/xphuo/.t3/worktrees/my-game/feat-map-qi-silk-ribbon-a39008fd08b81fd0` (`fb17dc5df [feat/map-qi-silk-ribbons]`).
  - Note: positive signal — every script under `src/ui/{map,dao_do,hud,fight,audio}` is at least referenced across `tests/`, and `ui_frontend_rule_test.gd` passes `3/3`.
- **Root Cause & Fix Sketch:** Add small unit assertions for the Round 2 additions (`MusicPlayerWidget`, `MapTableVignette` shader uniform sync, `GameMenu` compact height math); decide whether to commit (via LFS) or clean the untracked `production/qa/evidence/` PNGs; remove the stale `feat/map-qi-silk-ribbons` worktree if merged/abandoned.
  - **Cost & Effort:** `$0 in-repo`, Effort `S`.
- **Cross-Lane Links:** `@ui-visual-auditor` (Round 2 UI regression coverage).

---

### TR-11 — GDScript Monolith Hotspots (`16.7k`–`9.0k` LOC Files) vs Clean Hygiene Discipline
- **Severity:** `P2`
- **Player Impact:** Increases merge conflict risk across parallel polish lanes and raises bug-fix turnaround time on the most player-facing screens (Combat VFX, Map HUD, Fight Screen, Character Sheet).
- **Concrete Evidence:**
  - Largest GDScript files in `src/`:
    - `src/ui/fight/fight_vfx_layer.gd`: **`16,689` lines**
    - `src/ui/greybox/map_screen.gd`: **`11,461` lines**
    - `src/ui/fight/fight_screen.gd`: **`9,707` lines**
    - `src/gameplay/session/game_session.gd`: **`9,018` lines**
    - `src/ui/windows/character_window.gd`: **`6,704` lines**
    - `src/gameplay/build/build_generator.gd`: **`6,185` lines**
    - `src/gameplay/session/game_query.gd`: **`5,701` lines**
    - `src/ui/map/map_view.gd`: **`5,077` lines**
  - **Positive hygiene baseline verified:** `0` `TODO`/`FIXME`/`HACK`/`XXX` across all `600` files in `src/`; `19` bare `print()` calls (all properly scoped to `debug_terminal`, `map_shot_harness`, or `OS.is_debug_build()`/test-cache branches); `DebugConsole` (`src/ui/greybox/map_screen.gd:1824-1829`) is properly gated behind `OS.is_debug_build() or _args.has("--debug-console")` and sets `session.cheated = true` on all mutating ops (`src/gameplay/session/debug_console_ops.gd`).
- **Root Cause & Fix Sketch:** Rapid iterative feature additions concentrated in hub files. Avoid risky big-bang refactors; instead, extract cohesive stateless helpers (following the clean `map_save_coordinator.gd` and `session_persistence.gd` precedent) opportunistically when editing `fight_vfx_layer.gd` or `map_screen.gd`.
  - **Cost & Effort:** `$0 in-repo`, Effort `L` (incremental).
- **Cross-Lane Links:** `@sensory-juice-auditor` (`fight_vfx_layer.gd`), `@ui-visual-auditor` (`map_screen.gd`, `fight_screen.gd`).

---

### TR-12 — Strict Exact-Match Save Version Gates Will Break Active Player Saves on Post-Launch Content Patches
- **Severity:** `P3`
- **Player Impact:** Crash-safe atomic writes (`AtomicFileStore` `.swap` recovery), corrupt-profile quarantine (`ProfileNoticeAlert`), and removed Đạo Đồ node pruning (`prune_removed_tree_nodes()`) are **exceptionally well-engineered**. However, any post-launch balance/content patch that increments `world_data_version`, `provinces_version`, or `map_version` will hard-refuse all existing player saves in `GameMenu` (`row["ok"] = false`).
- **Concrete Evidence:**
  - `src/gameplay/session/session_persistence.gd:6-7, 206-234` and `src/ui/greybox/map_save_coordinator.gd:123-154` reject saves whenever `meta_map != map_now`, `int(mp) != prov_now`, or `int(mw) != wdv_now`, with no minor/additive patch tolerance or in-place migration path.
- **Root Cause & Fix Sketch:** Pre-1.0 fail-closed behavior is smart during rapid development; before public launch, split `world_data_version` into `(breaking_major, additive_minor)` so additive content/balance patches load existing saves cleanly (with optional warning banner) instead of locking players out of 50-hour runs.
  - **Cost & Effort:** `$0 in-repo`, Effort `M` (pre-launch).
- **Cross-Lane Links:** `@systems-balance-auditor`, `@narrative-l10n-auditor` (post-launch content patches).

---

## Verified Strengths (Do Not Regress)

- **Crash-Safe Persistence Architecture:** `AtomicFileStore` (`write_text` `.tmp -> .swap` protocol + `quarantine_corrupt()`), `SaveStore` (`normalize_slot` via `TextNorm.safe_slot_stem` with Windows DOS-name protection), `ProfileNoticeAlert`, and `SessionPersistence` pre-mutation validation are production-grade.
- **Native Engine & WASM Parity:** Both `fight_core` and `world_core` Windows DLLs are fresh against `native/` C++ sources, Linux ASan+UBSan runs in CI, and `fight_core.wasm` (`1,012.4 KiB`) matches native C++ within `1e-12` at `0.54 ms/fight`.
- **Zero Technical Debt Markers & Clean Layer Boundaries:** `0` `TODO`/`FIXME`/`HACK`/`XXX` in `src/`, `0` `ADR-0006` frontend/gameplay boundary violations (`ui_frontend_rule_test.gd` `3/3`), `0` `crawl_ui.gd` text/layout/runtime/orphan findings across `632` screens, and `DebugConsole` is properly disabled in release builds and taints `session.cheated = true`.
