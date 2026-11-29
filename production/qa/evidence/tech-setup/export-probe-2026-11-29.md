# Release Export Setup & Headless Verification Probe — 2026-11-29

**Lane:** Wave 0 Lane 0A (Technical Setup & Export Engineer)  
**Engine:** Godot 4.7.1 (`C:/Godot/Godot_v4.7.1-stable_win64_console.exe`, export templates `4.7.1.stable`)  
**Preset:** `[preset.1]` `"Windows Desktop"` (`build/windows/TenThousandDaos.exe`)

## 1. Configuration Changes Applied

- **`export_presets.cfg`**: Added `[preset.1]` `"Windows Desktop"` (kept `[preset.0]` `"Windows Combat Bench"` untouched):
  - `platform="Windows Desktop"`, `runnable=true`, `export_filter="all_resources"`, `script_export_mode=2`
  - `include_filter="*.json, *.bin, *.po, *.mo, *.otf, *.ttf, *.webp, *.png"`
  - `exclude_filter="prototypes/*, design/*, production/*, tools/*, studio-tests/*, tests/*"`
  - `export_path="build/windows/TenThousandDaos.exe"`
  - Options: `debug/export_console_wrapper=2`, `binary_format/embed_pck=false`, `texture_format/s3tc_bptc=true`, `texture_format/etc2_astc=false`, `binary_format/architecture="x86_64"`, `codesign/enable=false`, `application/modify_resources=false`
- **`project.godot`**: Set `run/main_scene="res://src/ui/greybox/map_screen.tscn"` under `[application]`; kept `run/main_scene.combat_bench="res://tests/performance/combat/combat_bench.tscn"` intact and updated comments.
- **`project.yaml`**: Set `commands.build` to:
  ```yaml
  build: '"C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --export-release "Windows Desktop" build/windows/TenThousandDaos.exe'
  ```

## 2. Release Export Build Result

**Command:**
```powershell
New-Item -ItemType Directory -Force build/windows | Out-Null
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --export-release "Windows Desktop" build/windows/TenThousandDaos.exe
```

- **Exit code:** `0`
- **Artifacts produced in `build/windows/`:**
  | File | Size (bytes) | Human Size |
  |---|---:|---:|
  | `TenThousandDaos.exe` | 109,212,160 | 104.15 MB |
  | `TenThousandDaos.console.exe` | 188,928 | 184.50 KB |
  | `TenThousandDaos.pck` | 2,435,299,644 | 2.27 GB |
- **Export warnings:** One expected scan warning (`Detected another project.godot at res://prototypes/dao-engine-concept. The folder will be ignored.`) and Godot headless exit RID/ObjectDB cleanup warnings; zero asset/script export errors.

## 3. Headless Verification Checks

### 3a. Smoke Boot

| Invocation | Result | Exit Code | Wall Time | Notes |
|---|---|---:|---:|---|
| `build/windows/TenThousandDaos.console.exe --headless --quit-after 5` | **FAIL (fork bomb)** | Killed @ 45 s | >45 s | Hit ADR-0003 Decision 13 release-export `-s` bug (see §3b). At ~23 s worldgen finished and spawned 12 workers; each ignored `-s`, booted `map_screen.tscn`, and spawned 12 more (~144 total at 60 s). All processes killed cleanly (`0` remaining). |
| `build/windows/TenThousandDaos.console.exe --headless --quit-after 5 -- --ratings-off` | **PASS** | `0` | 21.05 s | Loaded `res://assets/data`, Rosewood theme, fonts, and generated world cleanly. Zero script, data, or theme warnings/errors (`NOTIFICATION_PREDELETE` in `map_screen.gd:3604` waits for `_job.finish()`, so `--quit-after 5` waits for worldgen before exiting). Only standard headless shutdown RID/ObjectDB leak warnings. `0` leftover processes. |

### 3b. ADR-0003 Decision 13 Worker-Process Check (CRITICAL BLOCKER)

- **Verdict:** **FAIL — CRITICAL RELEASE-EXPORT BLOCKER (exponential fork bomb when Power Rankings is enabled).**
- **Root cause proven empirically:**
  1. `build/windows/TenThousandDaos.console.exe --help` prints:
     ```text
     Option legend (this build = release export template):
       R  Available in editor builds, debug export templates and release export templates.
     ```
     **`-s` / `--script` and `--path` are NOT available in Godot 4.7.1 release export templates** (they are editor/debug-only CLI flags).
  2. Probed directly with:
     ```powershell
     & "build/windows/TenThousandDaos.console.exe" --headless --verbose -s res://src/gameplay/combat/ranking/rating_worker.gd --quit-after 2 -- --ratings-off
     ```
     If `-s` had worked, `rating_worker.gd` would have exited immediately with code `3` (missing `batch.bin`). Instead, verbose startup output showed the engine **silently ignored `-s`** and booted `run/main_scene`:
     ```text
     Loading resource: res://.godot/exported/133200997/export-0109b8744658a1f2ef29d0e5fcc6220c-map_screen.scn
     Loading resource: res://src/ui/greybox/map_screen.gdc
     ```
  3. `RatingWorkerPool.begin()` (`src/gameplay/combat/ranking/rating_worker_pool.gd:105-109`) spawns workers with:
     ```gdscript
     argv.append_array(["-s", WORKER_SCRIPT, "--", "--dir=" + _batch_dir, "--slice=%d" % wi, "--of=%d" % workers])
     OS.create_process(OS.get_executable_path(), argv)
     ```
     In the exported release build, each child ignores `-s`, runs `map_screen.tscn` (with ratings enabled), finishes worldgen, and spawns 12 more copies of itself (`1 → 12 → 144 → ...`, ~200 MB RAM per process).
  4. **Why the 2026-11-15 spike missed this:** `tests/performance/combat/process_workers_probe.gd:96-97` did **not** use `-s`; it passed `-- --fight-worker ...` as user arguments (`OS.get_cmdline_user_args()`) and dispatched inside the main scene's `_ready()`.
- **Recommended fix (follow-up coding lane):**
  - Replace `-s res://src/gameplay/combat/ranking/rating_worker.gd` in `RatingWorkerPool.begin()` (at least when `OS.has_feature("template")`, or unconditionally) with user arguments after `--`, e.g.:
    `["--headless", "--", "--rating-worker", "--dir=" + _batch_dir, "--slice=%d" % wi, "--of=%d" % workers]`.
  - Intercept `--rating-worker` at startup (ideally via a minimal bootstrap `main_scene` that checks `OS.get_cmdline_user_args().has("--rating-worker")` before preloading/instantiating `map_screen.tscn`, so workers avoid loading UI themes/textures), invoke `RatingWorker._run(args)`, and call `get_tree().quit(code)`.
  - Note: `rating_worker.gd` is already packed as `src/gameplay/combat/ranking/rating_worker.gdc` + `.gd.remap` in `TenThousandDaos.pck`, so calling its static `_run()` from a bootstrap scene works with `script_export_mode=2`.

### 3c. `.pck` Contents & `res://` Reachability Check

Directly parsed `build/windows/TenThousandDaos.pck` (format `GDPC` v4, Godot 4.7.1, **25,966 files**, **2,435,299,644 bytes**):

| Category | Count | Payload Size | Verification |
|---|---:|---:|---|
| `assets/data/*.json` | **67 / 67** | 12.36 MB | Exact match against disk (`0` missing, `0` extra); loaded by `GameData.load_from("res://assets/data")` in smoke boot. |
| `assets/fonts/` (`.import` + `.godot/imported/*.fontdata`) | **3 / 3** | 1.56 MB | `cormorant_garamond_vf.ttf`, `literata_vf.ttf`, `literata_italic_vf.ttf` all packed and observed `Completed load` in `--verbose` smoke boot with `0` `RosewoodTheme` errors. |
| `assets/icons/` | 4,496 | 6.94 MB (+ `.ctex`) | All `.import` + `icons.json` packed. |
| `assets/portraits/` | 2,054 | 0.44 MB (+ `.ctex`) | All `.import` packed. |
| `assets/map/` | 714 | 65.95 MB (+ `.ctex`) | All 9 `.bin` files + map JSONs + map texture `.import`s packed. |
| `assets/art/` | 311 | 0.06 MB (+ `.ctex`) | All `.import` packed. |
| `assets/ui/` | 23 | 0.01 MB (+ `.ctex`) | `kit.json` + all UI texture `.import`s packed; loaded cleanly in `--verbose` boot. |
| `src/` (`.gdc`, `.remap`, `.scn`, `.gdshader`) | 382 | 2.65 MB | Includes `map_screen.scn`, `rating_worker.gdc`, `rating_worker_pool.gdc`. |
| `.godot/imported/` (`.ctex`, `.ctexarray`, `.fontdata`, caches) | 12,512 | 2,221.70 MB | `assets/` = 7,450 payloads (1,343.58 MB S3TC + BPTC/variants); `reports/` = 4,906 payloads (199.02 MB). |

- **Raw vs imported check:** `0` raw `.png`/`.webp`/`.jpg`/`.ttf` files were duplicated in `assets/`; Godot exported imported resources via `.import` + `.godot/imported/*` while `include_filter` handled non-resource files (`.json`, `.bin`).
- **Localization readiness (`*.po`, `*.mo`, `assets/data/l10n/`, `assets/l10n/`):**
  - Neither `assets/data/l10n/` nor `assets/l10n/` nor any `.po`/`.mo` files exist in the repo yet.
  - Verified empirically that `[preset.1]`'s comma-separated `include_filter` matches extensions at arbitrary subdirectory depth (e.g., `assets/map/terrain/*.bin`, `assets/icons/dao_do/game/icons.json`, `docs/characters/characters.json`).
  - Therefore, future `.po` and `.mo` files placed under `assets/data/l10n/` or `assets/l10n/` will be included cleanly by `[preset.1]` (`export_filter="all_resources"` covers Godot's native `TranslationLoaderPO` `.po` handling, and `include_filter` explicitly includes `*.po, *.mo`).
- **Packaging bloat finding (non-blocking, recommended follow-up):**
  - Because `exclude_filter` does not yet exclude `reports/*`, `addons/*`, or `docs/*`, `TenThousandDaos.pck` currently packs:
    - `reports/*`: **4,906** test-report `.import` entries + **199.02 MB** of `.godot/imported/*.ctex` textures (from local gdUnit4/screenshot reports).
    - `docs/characters/characters.json`: **8.14 MB** (matched by `*.json`).
    - `addons/gdUnit4/*`: **496** test-runner files (**0.65 MB**).
  - Adding `reports/*, addons/gdUnit4/*, docs/*` to `[preset.1]` `exclude_filter` would trim ~208 MB and ~5,400 extraneous files from release exports.

### 3d. ADR-0005 Tooltip Demo Command (Exported Release Build)

From `production/qa/evidence/hud-greybox/README.md`, `docs/architecture/adr-0005-tooltip-layer.md` (Validation Criteria), and `src/ui/greybox/map_screen.gd`:

- **Visible window required:** **Yes — cannot be run headless.** Viewport screenshots (`get_viewport().get_texture().get_image()`) require rendering, and the tooltip hover checks move the real OS cursor (`Input.warp_mouse`, since Godot 4.3+ hover tracks the real cursor; do not move the mouse while the demo runs).
- **Exported-build differences from the editor command:**
  1. Do **not** pass `--path .` or `res://src/ui/greybox/map_screen.tscn` (stripped in release templates; `run/main_scene` is already `map_screen.tscn`).
  2. `--shot-dir` **must** be an absolute filesystem path (or `user://...`), not `res://...`, because `res://` is read-only inside `TenThousandDaos.pck`.
  3. `--windowed` and `--resolution <W>x<H>` are verified release-template (`R`) flags.
  4. Use `TenThousandDaos.console.exe` so `INPUT CHECK` PASS/FAIL lines stream to stdout.
  5. Keep `--ratings-off` until the ADR-0003 `-s` worker-process bug (§3b) is fixed.
- **Exact commands (run manually by the user with a visible desktop session):**
  ```powershell
  # 1280x720 full demo + tooltip real-input checks
  & "build/windows/TenThousandDaos.console.exe" --windowed --resolution 1280x720 -- --ratings-off --demo --shot-dir "C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/hud-greybox-release"

  # 1920x1080 full demo + tooltip real-input checks
  & "build/windows/TenThousandDaos.console.exe" --windowed --resolution 1920x1080 -- --ratings-off --demo --shot-dir "C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/hud-greybox-release"
  ```
  (ADR-0005 also requires an NVDA/Narrator screen-reader check of an opened tooltip before moving from `Proposed` to `Accepted`.)

## 4. Addendum (Wave 2-H — `exclude_filter` Trim)
- Updated `[preset.1]` `exclude_filter` in `export_presets.cfg` to also exclude `reports/*, docs/*, addons/gdUnit4/*`.
- Re-ran `--export-release "Windows Desktop" build/windows/TenThousandDaos.exe` (exit code `0`): `TenThousandDaos.pck` dropped from `2,435,299,644` bytes (`2.27 GB`) to `2,214,710,204` bytes (`2.06 GB`), saving `220,589,440` bytes (`210.37 MB`).
