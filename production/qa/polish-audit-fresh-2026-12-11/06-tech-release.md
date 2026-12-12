# Fresh Clean-Room Audit — Engineering Health, Live Runtime, Packaging, Saves, Compendium & 1.0 Ship Readiness (`@tech-release-auditor`)

**Date:** 2026-12-11  
**Scope:** Live `HEAD` runtime verification (strictly serial headless Godot 4.7.1 + exported release binary), CI gates, packaging (`build/windows/`, `export_presets.cfg`), Save/Load & migration readiness, engineering debt, and Compendium `site/`.  
**Methodology:** Clean-room, zero-bias audit from live repo files, build artifacts, and direct measurements.

---

## Executive Diagnosis

*Ten Thousand Daos* has unusually strong foundation engineering for a solo/indie Godot 4.7.1 project: zero `TODO`/`FIXME` debt in `src/`, strict ADR-0006 UI-boundary enforcement (13/13 tests pass), bit-exact C++17 `FightCore` + WASM + Godot parity (`max_diff <= 3.64e-12`), deterministic 5,000-cultivator world simulation, crash-safe Windows backup-swap atomic saves with gzip compression (`1.31 s` save / `1.41 s` load p95), and a clean, zero-warning headless boot of the exported `TenThousandDaos.exe` release binary. However, live probes on `HEAD` caught **two active CI-blocking regressions** (`export_combat_library.py --check` fails with 524 KB / 290-entry SSOT drift; headless `tools/qa/crawl_ui.gd` hangs past >180 s without tripping its 90 s watchdog), a **broken live Settings row** (`fight_speed` displays raw key text with `"0%"`/`"1%"`/`"1%"` dropdown labels), and **ADR-0014 seasonal tick budget failures** (`192.8 ms` mean / `396.3 ms` p99 vs `<= 150 / 250 ms`). For 1.0 retail shipping, the biggest packaging and polish gaps are the **2.65 GiB `.pck` payload** (driven by lossy/mipmapped portrait/place re-encoding, BPTC map tile inflation, and a 33.7 MiB lossless overview image), **zero Credits / Third-Party Licenses UI** (required for Godot MIT & bundled fonts), **`Alt+F4`/window-close bypassing `autosave_on_quit`**, an uncompressed save payload already at **~27.4 MiB at Year 10** (trending toward the hard `64 MiB` decompressed read cap), a **26.85 GiB `.godot/imported/` workspace explosion** from missing `.gdignore` in `tools/asset-pipeline/`, and a **38.71 MiB synchronous JS payload** exposing internal dev QA scores on the public Compendium Characters page.

---

## Live Runtime & Probe Summary Table

| # | Command / Probe | Result | Key Measured Metrics & Notes |
|---|---|---|---|
| 1 | `python -I tools/build/verify_export_pck.py` | **PASS** | `TenThousandDaos.pck` = **2.65 GiB** (`2,841,119,514 B`, format v4, 17,769 entries; `.ctex`=7,889 / 2.29 GiB; `.oggvorbisstr`=575 / 229.06 MiB); `fight_core` & `world_core` release DLLs exact SHA-256 match with `bin/windows/`; PE x86_64 branded `Ten Thousand Daos` `0.9.0`. |
| 2 | `python -I tools/site/verify_site.py` | **PASS** | **34/34 checks passed** (~28 s): all 8 exporters byte-identical, 6,438 media files verified, 6,466 deep-links valid, planner engine 7/7, WASM smoke `6.76 ms`, dist dry-run `1,455.35 MB` unoptimized. |
| 3 | `python -I tools/design/world/lint_compiled_builds.py` | **PASS** | `n=1,833` living authored builds: **0 P0**, **0 P1**, 1,270 advisory badges (`LINT-B09`: 23, `LINT-B15`: 1,241, `LINT-B16`: 29). |
| 4 | `node native/fight_core/wasm/verify_wasm.cjs` | **PASS** | `fight_core.wasm` = `477.8 KiB`; instantiate `3.39 ms`; init `207.07 ms`; 4 parity + 5 compile+DLL fixtures exact `<= 1e-12`; 1-fight latency `0.53 ms`. |
| 5 | `python -I tools/l10n/run_l10n_ci.py --skip-godot` | **PASS** | `C_ui(vi/en)=1.0000/1.0000` (4,089 keys), `C_data_P0=1.0000` (13,401 recs), `C_data_P1=1.0000` (7,071 recs), `K_collision=0`, `preset1_ok=True`, `violations=0`. |
| 6 | `bash .agents/scripts/registry.sh validate` | **PASS** | 711 entities, 34 TRs, 52 arch nodes, 108 epics: `0` duplicate, `0` tr_unknown, `0` path_missing, `0` status, `0` layout. |
| 7 | `FC_NO_AUTOBUILD=1 python -I tools/design/combat_sim/test_engine.py` | **PASS** | Exit 0 (all combat engine unit assertions passed). |
| 8 | `FC_NO_AUTOBUILD=1 python -I tools/design/combat_sim/parity_export.py --check --quick` | **PASS** | Exit 0 (49/49 exact golden regression snapshots identical). |
| 9 | `FC_NO_AUTOBUILD=1 python -I tools/design/combat_sim/export_combat_library.py --check` | **FAIL (exit 1)** | **`DRIFT assets/data/combat_library.json`** — committed `1,969,506 B` vs generated `1,445,420 B` (**524 KB drift** across 145 `arts`, 10 `bases`, 134 `items`, 1 `tech_effects`). Active blocker in `.github/workflows/tests.yml:63`. |
| 10 | `python -I tests/unit/tools/test_v3_build_scoring.py -v` | **FAIL (2/11)** | `co_ky_am` (`:461`: `partial != high`) & `uy_thanh_diem` (`:534`: 1 trap in n=502). Masked by `continue-on-error: true` in `tests.yml:105`. |
| 11 | `Godot_v4.7.1_console.exe --headless --path . --quit-after 5` | **PASS** | Exit 0, wall `24,456 ms` (includes headless auto-worldgen join on close), 0 warnings/errors. |
| 12 | `build/windows/TenThousandDaos.console.exe --headless --quit-after 5` | **PASS** | Wall `17,612 ms`, **0 stderr warnings/errors**; confirmed true `template_release` binary (`109,186,048 B` vs `109,212,160 B` stock release template). |
| 13 | `Godot --headless -s res://tools/perf/native_slice_gate.gd -- --slice=0 --mode=rng` & `--slice=5 --mode=parity` | **PASS** | Combined wall `2,769 ms`: `FightCore=true`, `16,000/16,000` RNG draws identical, `49/49` exact parity (`max_diff=3.64e-12`). |
| 14 | `python -I tools/run-tests-balanced.py tests/integration/ui/ui_frontend_rule_test.gd tests/unit/core/save_store_test.gd --jobs 1` | **PASS** | **13/13 cases passed** in `10.1 s` (ADR-0006 frontend rule + `SaveStore` atomic swap/gzip). |
| 15 | `Godot --headless -s res://tools/perf/world_ticker_profile.gd -- --seed 101 --seasons 24 --world 5000 --ratings off --warmup 4 --determinism` | **FAIL (ADR-0014)** | Worldgen **`8,680.7 ms`** (PASS); Determinism 8s **PASS** (`3932078433`); **`TOTAL mean=192.80 ms`** (`>150 ms` FAIL), **`TOTAL p99=396.27 ms` / max `410.75 ms`** (`>250 ms` FAIL). Bottlenecks: `S2_people` (`77.61 ms` mean / `106.62 ms` p99), `S8_interact_events` (`41.60 ms` mean / **`236.13 ms` p99**). |
| 16 | `Godot --headless -s res://tools/perf/world_ticker_profile.gd -- --gp-bench --seed 101 --seasons 8 --warmup 2 --gp-warmup 20 --save-seasons 40 --save-trials 2 --world 5000` | **MIXED (Save PASS / Tick FAIL)** | `SAVE_VERSION=3` (5,591 people, 17,832 items, 4,950 ties, 4,228 events): gzipped **`3.646 MiB`** (PASS), Save `p95=1.312 s` (PASS), Load `p95=1.412 s` (PASS), `roundtrip_ok=true`. **Uncompressed table sum already `~27.4 MiB` at Year 10** (`people 14.66`, `items 6.89`, `events 2.51`, `places 1.69`, `provinces 0.97`, `ties 0.67`). Tick: `TOTAL=222.40 ms` / `TOTAL_evolved=196.82 ms` (FAIL). |
| 17 | `Godot --headless --path . -s res://tools/qa/crawl_ui.gd` | **FAIL (HANG / TIMEOUT)** | **Reproduced 2/2 runs:** printed `World ready in 5125 ms` / `5140 ms`, then produced **0 output and 0 stderr** for `>180 s` (Run 1) and `105 s` kill cap (Run 2) without its own `create_timer(90.0)` watchdog firing. Active blocker in `tests.yml:362-366`. |

---

## Ranked Findings

### TR-01 — Active CI Blocker & SSOT Split: `export_combat_library.py --check` Fails with 524 KB Drift on `HEAD`
- **Proposed Severity:** **P0**
- **Player Impact / Ship Risk:** Every push/PR fails the mandatory `registry-and-python-parity` CI job (`.github/workflows/tests.yml:63`). Worse, `combat_library.json` (used by the live Godot game and WASM planner) and `fight.py` (used by Python combat tooling/exporters) have silently diverged — running `export_combat_library.py` without `--check` would **silently delete 145 arts, 10 weapon bases, 134 item records, and 1 technique effect** and revert art balance numbers!
- **Exact Verified Evidence:**
  - `FC_NO_AUTOBUILD=1 python -I tools/design/combat_sim/export_combat_library.py --check` exits **`1`** with `DRIFT C:\Users\xphuo\IdeaProjects\my-game\assets\data\combat_library.json`.
  - Byte comparison: committed `assets/data/combat_library.json` = `1,969,506 B` vs `export_combat_library.build_all()` = `1,445,420 B` (**524,086 B** smaller).
  - Exact diff breakdown:
    - `arts`: **145** sub-keys differ — e.g. `abacus-coin-barrage` and `aloud-verse-chime` exist in committed JSON but are `None` in `fight.py` output; `a-branch-in-spring` has `c_art: 3.8, cooldown: 3.4, debuff: [4, 10]` in committed JSON vs `c_art: 1.2, cooldown: 5.0, debuff: [1, 10]` in `fight.py`.
    - `bases`: **10** weapon bases (`ban_tinh`, `bua_ren`, `but_long`, `chuong_rong`, `con`, `cung`, `keo_cat`, `quat_so`, `sao_do`, `thuong`) are missing from `export_combat_library.py` output.
    - `items`: **134** item entries differ.
    - `tech_effects`: `hundred-arts-sage-canon` (`Before the Sects`, `All Rivers Return to the Abyss`) is missing from `export_combat_library.py` output.
- **Concrete Fix Proposal:** Reconcile the SSOT boundary immediately: either backport the 145 arts, 10 weapon bases, 134 items, and `hundred-arts-sage-canon` into the upstream sources read by `tools/design/combat_sim/export_combat_library.py` (`fight.py` / `design/items/*`) and re-verify `--check == 0`, OR (if `assets/data/combat_library.json` is now the canonical post-design source of truth) retire the reverse exporter check in `tests.yml:63` and replace it with a schema/referential integrity linter so nobody can accidentally clobber 524 KB of authored combat content.
- **Effort:** M  
- **Cost:** `$0 in-repo`

---

### TR-02 — Active CI Blocker: Headless UI Crawl Gate (`tools/qa/crawl_ui.gd`) Hangs Past >180 s Without Tripping Its 90 s Watchdog
- **Proposed Severity:** **P0**
- **Player Impact / Ship Risk:** `.github/workflows/tests.yml:362-366` executes `tools/qa/crawl_ui.gd` as a blocking CI gate for UI text leaks, layout overflows, locale switches, and orphan leaks. On `HEAD`, the script stalls indefinitely right after worldgen without firing its own `create_timer(90.0)` watchdog (`tools/qa/crawl_ui.gd:40-42`), indicating either a synchronous main-thread hang/loop inside one of the crawled UI screens or extreme headless frame starvation (>180 s real wall time while `<90 s` of clamped frame `delta` accrues).
- **Exact Verified Evidence:**
  - Run 1 (`task-47`): printed `World ready in 5125 ms`, then emitted zero stdout/stderr for **`>180 s`** before cancellation.
  - Run 2 (`task-119`, redirected stdout/stderr, 105 s cap): printed `World ready in 5140 ms`, then zero stdout/stderr until hard-killed at **`105,018 ms`**. Neither run emitted `UI_CRAWL_WATCHDOG_TIMEOUT` (`crawl_ui.gd:41`).
  - `crawl_ui.gd:40-42` relies on `SceneTree.create_timer(90.0)` (which does not tick during a synchronous main-thread stall and lags behind wall-clock under long frames) and prints zero phase checkpoints until `L1134`.
- **Concrete Fix Proposal:** Add per-phase wall-clock timing prints (`Time.get_ticks_msec()`) at each phase/screen entry in `tools/qa/crawl_ui.gd` and check wall-clock elapsed time inside `_audit_tree` / phase boundaries (or spawn a lightweight watchdog thread/CLI timeout) to pinpoint the exact hanging screen/tab, then fix the underlying UI stall/infinite rebuild so `crawl_ui.gd` completes reliably in `< 45 s`.
- **Effort:** S  
- **Cost:** `$0 in-repo`

---

### TR-03 — Broken Live Settings Row: `fight_speed` Renders Raw Key Text Under Wrong Section with `"0%" / "1%" / "1%"` Labels
- **Proposed Severity:** **P1**
- **Player Impact / Ship Risk:** Every player who opens **Settings** immediately sees a broken, unlocalized, misaligned row labeled raw **`fight_speed`** sitting inside **ACCESSIBILITY & TOOLTIPS** with nonsensical dropdown values **`0%`, `1%`, `1%`, `2%`, `3%`, `4%`** (two identical `"1%"` entries and `"0%"` for `0.5x` speed) — an unmistakable unfinished-beta blemish right in the core Settings screen.
- **Exact Verified Evidence:**
  - `assets/data/ui_windows.json:34` defines `"fight_speed": {"default": 1.0, "options": [0.5, 1.0, 1.5, 2.0, 3.0, 4.0]}`.
  - `assets/l10n/ui/en.po` (`"ui.settings.fight_speed"` → `"Default Fight Speed"`) and `vi.po` (`"Tốc độ chiến đấu mặc định"`) already have translations (`zh_CN.po` has `0` matches).
  - `src/ui/windows/game_menu.gd:116-142` (`SETTING_ICONS`), `:144-170` (`SETTING_GROUPS`), and `:1918-1944` (`labels`) **all omit `"fight_speed"`**.
  - Because `game_menu.gd:1978-1988` routes unknown keys to `_: left_primary.append(key)`, `"fight_speed"` lands under `accessibility_tooltips` with no icon (`L1773`) and raw label `str(labels.get(key, key))` = `"fight_speed"` (`L1782`).
  - `game_menu.gd:1854-1856` formats every numeric option as `str(int(opts[i])) + (" %" if key == "ui_scale" else "%")`, truncating `[0.5, 1.0, 1.5, 2.0, 3.0, 4.0]` to `["0%", "1%", "1%", "2%", "3%", "4%"]`.
- **Concrete Fix Proposal:** In `src/ui/windows/game_menu.gd`: add `"fight_speed": "sym_speed"` to `SETTING_ICONS`, `"fight_speed": "map_interface"` to `SETTING_GROUPS`, `"fight_speed": _t("ui.settings.fight_speed")` to `labels`, and format `fight_speed` options cleanly as `("%gx" % float(opts[i]))` (or `"%.1fx"` -> `0.5x, 1.0x, 1.5x, 2.0x, 3.0x, 4.0x`). Add `"ui.settings.fight_speed"` to `assets/l10n/ui/zh_CN.po`.
- **Effort:** XS  
- **Cost:** `$0 in-repo`

---

### TR-04 — ADR-0014 Performance Budget Failure: 5,000-Cultivator Season Tick Runs `192.8–222.4 ms` Mean and `396.3 ms` p99
- **Proposed Severity:** **P1**
- **Player Impact / Ship Risk:** Both `project.yaml:68-69` and ADR-0014 mandate `<= 150 ms` mean and `<= 250 ms` p99 per season tick so single-turn resolution feels snappy and multi-year retreats stay responsive (`<= 60 s` per century). On `HEAD`, the 5,000-cultivator tick exceeds mean by **+28.5% to +48.3%** and p99 by **+58.5%**, driven by `S2_people` (`77.6 ms` mean) and severe periodic spikes in `S8_interact_events` (`236.1 ms` p99 / `246.5 ms` max).
- **Exact Verified Evidence:**
  - `world_ticker_profile.gd` (`seed=101`, `seasons=24`, `warmup=4`, `world=5000`, `ratings=off`, `editor_debug`):
    - `TOTAL`: mean **`192.799 ms`** (`<=150` **FAIL**), p50 `172.779 ms`, p95 `330.023 ms`, p99 **`396.273 ms`** (`<=250` **FAIL**), max `410.754 ms`.
    - Primary contributors: `S2_people` (`77.612 ms` mean, `106.621 ms` p99), `S8_interact_events` (`41.603 ms` mean, `24.833 ms` p50, **`176.210 ms` p95, `236.126 ms` p99, `246.516 ms` max**), `S7_TOTAL` (`31.648 ms` mean; jumped to **`36.829 ms` FAIL** in `--gp-bench`), `S4_admission` (`14.452 ms` mean, `36.289 ms` p99).
  - `src/gameplay/world/world_ticker.gd:1190-1220` runs `InteractionService.tick_world_season`, `event_engine.run_npc_season`, `_ScriptedWorldEvents.tick_season`, and `_CastLifeEngine.tick_season` sequentially inside `S8_interact_events`; the 10× ratio between p50 (`24.8 ms`) and p99 (`236.1 ms`) points to a yearly/periodic full-cast scan inside `CastLifeEngine` or `EventEngine`.
  - Secondary note: `AppBootstrap` (`src/app/bootstrap.gd:12,50-58`) attempts to run release-export profiling via `load("res://tools/perf/world_ticker_profiler.gd")`, which is excluded from `TenThousandDaos.pck` (`export_presets.cfg:43` excludes `tools/*`), preventing release-mode profiling verification without a separate export preset.
- **Concrete Fix Proposal:** Profile the 4 sub-calls inside `world_ticker.gd:1190-1220` to isolate the `~210 ms` `S8_interact_events` spike (likely yearly `CastLifeEngine` / `EventEngine` cast iteration) and stagger or index it across seasons; audit `S2_people` (`77.6 ms` — verify native `WorldCore` acceleration is active for `S2_people` in both debug and release builds); add a non-blocking or scheduled ADR-0014 regression check in CI.
- **Effort:** M  
- **Cost:** `$0 in-repo`

---

### TR-05 — Missing Credits, About & Third-Party Open-Source Licenses Screen (1.0 Legal & Ship Blocker)
- **Proposed Severity:** **P1**
- **Player Impact / Ship Risk:** Godot Engine's MIT license (and bundled open-source fonts under OFL/Apache plus native C++ dependencies like `godot-cpp`) legally requires distributing copyright and license notices with shipped binaries. Currently there is **zero** Credits, About, or Third-Party Licenses page anywhere in the game UI (`GameMenu` or Title screen), and the root `README.md`, `LICENSE`, and `CHANGELOG.md` are still unmodified studio-template boilerplate (`Copyright (c) 2026 Donchitos` / `"Claude Code Game Studios"`).
- **Exact Verified Evidence:**
  - `src/ui/windows/game_menu.gd:70`: `const PAGES := ["title", "menu", "new_game", "save", "load", "settings"]` — no `"credits"` or `"about"` page.
  - Repo-wide regex scan across `src/ui/**/*.gd` for `credit|license|third.party|attribution|copyright|open.source` returned **0 UI references** (only 1 gameplay comment in `companion_material_picker.gd:162` about `herb_credit`).
  - Root `LICENSE:1-4`, `README.md:1-6`, `CHANGELOG.md:1-6` contain only the upstream `Claude Code Game Studios` template text.
- **Concrete Fix Proposal:** Add a `"credits"` / `"about"` sub-page to `GameMenu` (accessible from both Title and Pause menus) displaying game version (`app_version_tag()`), creator/studio credits, and a scrollable Third-Party Licenses section (Godot Engine MIT via `Engine.get_license_text()` / `Engine.get_copyright_info()`, `godot-cpp` MIT, and bundled fonts). Also ship a `THIRD_PARTY_LICENSES.txt` alongside `TenThousandDaos.exe` in the release packager and update root `README.md`/`LICENSE` before public release.
- **Effort:** S  
- **Cost:** `$0 in-repo`

---

### TR-06 — Exported `.pck` Bloat (`2.65 GiB`): Lossy Mipmap Re-Encoding, 3.84× BPTC Map Inflation, 33.7 MiB Lossless Overview & 61 Dead Portraits
- **Proposed Severity:** **P1**
- **Player Impact / Ship Risk:** `build/windows/TenThousandDaos.pck` is **`2.65 GiB` (`2,841,119,514 B`)**, making the download ~2.8 GiB for a 2D map/RPG — nearly **2× larger** than the raw `assets/` on disk (`1.94 GiB`, which itself includes unused assets). That increases player download friction, disk footprint, itch.io/Steam upload times, and cold asset I/O.
- **Exact Verified Evidence (deduplicated `.pck` audit of `build/windows/TenThousandDaos.pck`):**
  - `.godot/imported/*.ctex` = **`2,344.34 MiB`** across 7,889 files (`86.5%` of total `.pck`):
    1. `assets/portraits/cast`: **`732.89 MiB`** in PCK (2,528 files) vs `569.06 MiB` raw `.webp` on disk — inflated by Godot re-encoding `.webp` with `compress/mode=1, mipmaps/generate=true` (`837.24 MiB` across 2,385 files with `mode=1,mip=true`).
    2. `assets/art/places`: **`611.37 MiB`** in PCK (1,494 files) vs `544.48 MiB` raw `.webp`.
    3. `assets/map/paper_hi`: **`599.11 MiB`** in PCK (126 BPTC `.ctex` at `4.93 MiB` each) vs `156.28 MiB` raw `.jpg` (**3.84× expansion** from JPEG → VRAM BPTC).
    4. `assets/map/map_paper_overview.jpg`: **`33.68 MiB` for ONE image** because `assets/map/map_paper_overview.jpg.import` uses **`compress/mode=0` (Lossless)**!
    5. `.oggvorbisstr`: `229.06 MiB` across 575 audio files (see also `@sensory-juice-auditor` SJ-08 on 192 kHz music tracks).
  - `export_presets.cfg:43` and `tools/build/export_presets.template.cfg:43` contain a fragile ~5 KB manual list excluding **61 specific `assets/portraits/cast/*__p1.webp*` files** — all 61 files still exist on disk with **0 references in `assets/portraits/portraits.json`**.
  - `build/windows/` also ships `TenThousandDaos.console.exe` (`164,864 B`) beside `TenThousandDaos.exe`, and `tools/build/` has no release-packaging script to produce a clean zipped distribution or enforce `verify_export_pck.py` + size budgets.
- **Concrete Fix Proposal:**
  1. Switch `map_paper_overview.jpg.import` from `compress/mode=0` (Lossless, 33.7 MiB) to `mode=1` Lossy (`~2–3 MiB`, instant **~30 MiB** saving).
  2. Audit `compress/mode` & `compress/lossy_quality` on `assets/portraits/cast/*` and `assets/art/places/*` (e.g., WebP lossy quality `0.78–0.82` and disabling unnecessary mipmaps where textures render at fixed panel sizes, or resizing non-featured cast portraits to match display size — easily saving **500–800 MiB**).
  3. Evaluate `mode=1` (Lossy WebP) vs `mode=2` (BPTC) for `assets/map/paper_hi/` (126 tiles: ~160 MiB vs 599 MiB — **~440 MiB** saving, trading trivial CPU decode on tile stream-in for huge disk savings).
  4. Delete the 61 unreferenced `__p1.webp` files from `assets/portraits/cast/` and remove the brittle 61-file exclusion hack from `export_presets.cfg` / `export_presets.template.cfg`.
  5. Add a `tools/build/package_windows_release.py` script that runs `--export-release`, strips `.console.exe` (or sets `export_console_wrapper=0` for retail), runs `verify_export_pck.py`, bundles `THIRD_PARTY_LICENSES.txt`, and archives a clean zip.
- **Effort:** M  
- **Cost:** `$0 in-repo`

---

### TR-07 — Window Close (`Alt+F4` / Title-Bar `×`) Silently Discards Unsaved Progress Despite `autosave_on_quit: true`
- **Proposed Severity:** **P1**
- **Player Impact / Ship Risk:** `assets/data/ui_windows.json:77` enables `"autosave_on_quit": true` and `MapScreen._on_quit_requested(false)` (`map_screen.gd:7516-7524`) runs a rolling autosave when quitting via the pause menu. However, if a player closes the game via **`Alt+F4`**, the OS window **`×`** button, or taskbar close, `MapScreen._notification(NOTIFICATION_WM_CLOSE_REQUEST)` (`map_screen.gd:8031-8043`) immediately cancels ratings and shuts down the session **without saving**, silently losing up to 3 seasons of play (or mid-season crafting/build edits).
- **Exact Verified Evidence:**
  - `src/ui/greybox/map_screen.gd:8031-8043`: `NOTIFICATION_WM_CLOSE_REQUEST` joins `_job`, reaps `_shutdown_jobs`, and calls `session.shutdown()` with zero call to `_start_rolling_autosave(true)`.
  - `set_auto_accept_quit(false)` is never called anywhere in `src/` (0 matches), so Godot exits immediately after `NOTIFICATION_WM_CLOSE_REQUEST` returns.
- **Concrete Fix Proposal:** Call `get_tree().set_auto_accept_quit(false)` in `MapScreen._ready()` (for non-headless interactive runs), and in `NOTIFICATION_WM_CLOSE_REQUEST`: if `_autosave_on_quit_enabled() and not _is_test_run() and session != null and not _busy() and not _is_ended_playthrough()`, trigger `_start_rolling_autosave(true)` (which quits cleanly on completion in `_on_save_done`); otherwise run teardown and call `get_tree().quit()`. Add a second-close force-quit guard so a stuck save never traps the user.
- **Effort:** S  
- **Cost:** `$0 in-repo`

---

### TR-08 — Uncompressed Save Snapshot Already `~27.4 MiB` at Year 10 (Risking `64 MiB` Hard Decompressed Brick Cap in Multi-Century Runs)
- **Proposed Severity:** **P1**
- **Player Impact / Ship Risk:** Gzip compression keeps disk saves small (`3.65 MiB` at Year 10), masking the fact that the uncompressed JSON payload is **already `~27.4 MiB` after just 10 in-game years (40 seasons)** — above ADR-0011's `<= 25 MiB` uncompressed ceiling. Crucially, `SaveStore._read_payload_text()` (`src/core/save/save_store.gd:10, 248-251`) enforces `MAX_READ_BYTES = 67,108,864` (`64 MiB`) on the **decompressed** payload (`raw.decompress_dynamic(cap, COMPRESSION_GZIP)`). In a 100–300 year late-realm or multi-generation Continue run, if dead `people`, `items`, and `events` push uncompressed JSON past `64 MiB`, `SaveStore.write()` succeeds (gzipped is ~9 MiB), **but `SaveStore.read()` fails with `"corrupt_gzip"` and permanently bricks the player's save!**
- **Exact Verified Evidence:**
  - Live `gp-bench` at 40 seasons (`5,001` living cultivators, `5,591` total people, `17,832` items, `4,950` ties, `4,228` events):
    - Gzipped file: `3,823,057 B` (`3.646 MiB`).
    - Uncompressed top tables reported by `world_ticker_profile.gd`: `people = 14.664 MiB`, `items = 6.890 MiB`, `events = 2.509 MiB`, `places = 1.693 MiB`, `provinces = 0.965 MiB`, `ties = 0.667 MiB` (**total >= 27.39 MiB** before remaining 15 tables).
  - `src/core/save/save_store.gd:249-251`: `var plain := raw.decompress_dynamic(cap, FileAccess.COMPRESSION_GZIP); if plain.is_empty() or plain.size() > max_bytes: return {"status": "corrupt_gzip", ...}`.
  - Note: `world_ticker_profile.gd:98` tests `save_res.bytes <= 25 MiB` against the **gzipped** byte size (`3.646 MiB`), hiding the fact that uncompressed JSON already breached ADR-0011's `25 MiB` uncompressed budget!
- **Concrete Fix Proposal:**
  1. Immediately raise `SaveStore.MAX_READ_BYTES` for decompressed payloads (e.g., `128 MiB` or `256 MiB` while keeping compressed file cap at `64 MiB`) and add a post-write warning/check if uncompressed UTF-8 exceeds `50%` of the read cap so a save can never be written that `SaveStore.read()` will refuse.
  2. Run a 200-year (800-season) save-growth soak to verify S11 pruning bounds `people` (compacted dead records), `items`, and `events` strictly flat; strip further default/derived fields from non-player `people` (`14.66 MiB`) and `items` (`6.89 MiB`) records.
  3. Update `world_ticker_profile.gd` to report **both** compressed and uncompressed save sizes against ADR-0011's `<= 25 MiB` uncompressed budget.
- **Effort:** M  
- **Cost:** `$0 in-repo`

---

### TR-09 — Cold-Boot Main-Thread Freeze & Unhandled `null` Worker Crash in `MapScreen._on_world_ready()`
- **Proposed Severity:** **P2**
- **Player Impact / Ship Risk:**
  1. On cold launch of `TenThousandDaos.exe`, `MapScreen._ready()` (`src/ui/greybox/map_screen.gd:502-584`) calls `_show_loading("Generating the world...")` and then immediately runs **84 JSON file parses (`39.34 MiB`)**, `RosewoodTheme.build()`, `ContinentGrid.from_continent()`, and `_map.setup()` (loading 33.7 MiB + 18 MiB map textures) **synchronously on the main thread before frame 1 is rendered**. Players stare at a blank/frozen window for several seconds before the Title Screen pops in.
  2. If the headless/auto-boot `"new_game"` background job fails or hits a GDScript error (`_job.finish()` returns `null` -> synthesized error dict at `map_screen.gd:938-939` with no `session`/`grid`/`result` keys), `_on_world_ready(out)` (`map_screen.gd:988-1012`) unconditionally indexes `out.session`, `out.grid`, and `out.result`, causing a hard crash instead of clean recovery (unlike `_on_start_new_game_done` at `L7309`).
- **Exact Verified Evidence:**
  - `src/ui/greybox/map_screen.gd:502-578`: synchronous `GameData.load_from(data_dir)` (`84` files, `39.34 MiB`) + `ContinentGrid.from_continent(gd)` + `_map.setup(...)` all inside `_ready()`.
  - `src/ui/greybox/map_screen.gd:938-944` & `:988-1012`: `out = {"ok": false, ...}` routed to `_on_world_ready(out)` which immediately executes `session = out.session` and `var grid: ContinentGrid = out.grid`.
- **Concrete Fix Proposal:**
  1. Guard `_on_world_ready(out)` identically to `_on_start_new_game_done(out)` (`if not bool(out.get("ok", false)) or out.get("session") == null:`), surfacing `_show_fatal_data_error` or returning to Title with a clear error banner.
  2. Defer heavy cold-boot `GameData.load_from()` + `ContinentGrid` onto a 1-frame deferred splash / `BackgroundCall` so Godot draws a branded Rosewood loading plate immediately on frame 1 (instant perceived launch responsiveness).
- **Effort:** S  
- **Cost:** `$0 in-repo`

---

### TR-10 — Compendium `site/` Ships 38.71 MiB Synchronous JS on Characters Page & Exposes Internal Dev QA Metrics Publicly
- **Proposed Severity:** **P2**
- **Player Impact / Ship Risk:**
  1. Opening `site/characters/index.html` forces the browser to download and **synchronously parse `38.71 MiB` of JS/data** (`characters.data.js` 16.88 MiB, `build_reviews_v2.data.js` 9.25 MiB, `dao.data.js` 3.69 MiB, `places.data.js` 3.63 MiB, `codex.data.js` 3.21 MiB, `site_meta.js` 1.01 MiB, `history.data.js` 0.89 MiB) before the page becomes interactive — sluggish on mobile and mid-range browsers.
  2. The `9.25 MiB` `build_reviews_v2.data.js` file and `site/characters/index.html:2988, 3580, 3796, 5104, 5217, 5750` expose internal developer scoring jargon (`"v3.1 Synergy-First Mechanical Craft"`, `"BL 0–10 Authoring Depth"`, `"502-build v2 5-Advisor Panel Review"`, `"10,200 wishlist pitches"`) unconditionally to public players (0 dev-mode toggle hits).
  3. Unoptimized `--dist` is `1,455.35 MB` (exceeding GitHub Pages' 1 GiB soft cap), and neither `build_site.py` nor `verify_site.py` asserts that the `--web-optimize` output stays under `1,000 MB`.
- **Exact Verified Evidence:**
  - Per-page `<script src=...>` audit: `site/characters/index.html` = **`38.71 MiB`**, `site/planner/index.html` = `10.71 MiB`, `site/codex/index.html` = `8.95 MiB`.
  - `site/characters/index.html`: `devMode`/`dev_mode`/`auditMode` = **0 hits**; `v3.1` = **13 hits**; `build_reviews_v2` = **3 hits**.
  - `verify_site.py` step 9: `Total bundle: 6,467 files (1455.35 MB)` pre-optimize.
- **Concrete Fix Proposal:** Gate the dev build-review/craft audit panels behind a `?dev=1` query flag (or lazy-load `build_reviews_v2.data.js` only when requested — instantly cutting **9.25 MiB** off every player's Characters page load!), lazy-fetch cross-reference bundles (`dao.data.js`, `places.data.js`, `codex.data.js`) on tooltip/drawer open rather than blocking initial paint, and add a `< 950 MB` post-`--web-optimize` size check in `site-pages.yml` / `verify_site.py`.
- **Effort:** M  
- **Cost:** `$0 in-repo`

---

### TR-11 — CI Coverage Gaps: PRs Editing `assets/data/**` Skip Site Verification, Masked Build-Scoring Failures, and No Export Gate
- **Proposed Severity:** **P2**
- **Player Impact / Ship Risk:**
  1. `.github/workflows/tests.yml:141` only triggers `compendium-site-verify` on PRs matching `^(site/|tools/site/)`, whereas `.github/workflows/site-pages.yml:9-13` rebuilds and deploys on changes to `assets/data/**`, `assets/map/**`, `assets/portraits/**`, `assets/art/places/**`, and `assets/l10n/**`. Any PR editing game data without regenerating `site/data/*.js` passes PR CI and then **breaks the GitHub Pages deploy on `main`**.
  2. `.github/workflows/tests.yml:104-109` marks `tests/unit/tools/test_v3_build_scoring.py` as `continue-on-error: true`, masking 2 real failures (`co_ky_am` and `uy_thanh_diem`).
  3. No CI job runs `tools/build/verify_export_pck.py` or validates `tools/build/export_presets.template.cfg` against required asset/L10n filters.
- **Exact Verified Evidence:**
  - `.github/workflows/tests.yml:141`: `grep -qE '^(site/|tools/site/)'` vs `.github/workflows/site-pages.yml:7-13`.
  - `.github/workflows/tests.yml:105`: `continue-on-error: true` on `test_v3_build_scoring.py` (live run failed 2/11 tests at `:461` and `:534`).
- **Concrete Fix Proposal:** Expand `tests.yml:141` path regex to match `site-pages.yml` (`^(site/|tools/site/|assets/(data|map|portraits|art/places|l10n)/)`), recalibrate or fix the 2 failing expectations in `test_v3_build_scoring.py` and remove `continue-on-error: true`, and add a lightweight static check of `export_presets.template.cfg` (plus optional release-export workflow on tags) running `verify_export_pck.py`.
- **Effort:** S  
- **Cost:** `$0 in-repo`

---

### TR-12 — Five UI Modals Leak `get_viewport().size_changed` Connections Without `_exit_tree()` Disconnect
- **Proposed Severity:** **P2**
- **Player Impact / Ship Risk:** Unlike `GameMenu` (`game_menu.gd:361-372`), five modal Controls connect `get_viewport().size_changed` in `_ready()` and never disconnect it in `_exit_tree()`. While persistent children of `MapScreen` survive the session, freeing/re-instantiating these modals in scene resets, tests, or future refactors leaves dangling/stale signal connections and risks orphan-node or resize-callback warnings.
- **Exact Verified Evidence:**
  - `src/ui/dao_do/way_glimpse_modal.gd:160`: `get_viewport().size_changed.connect(_on_viewport_resized)` (0 `disconnect` calls)
  - `src/ui/windows/centre_window.gd:258`: `get_viewport().size_changed.connect(_on_viewport_resized)` (0 `disconnect` calls)
  - `src/ui/windows/companion_material_picker.gd:271`: `get_viewport().size_changed.connect(_apply_size)` (0 `disconnect` calls)
  - `src/ui/windows/focus_comparison.gd:226`: `get_viewport().size_changed.connect(_on_viewport_resized)` (0 `disconnect` calls)
  - `src/ui/windows/perk_picker_overlay.gd:151`: `get_viewport().size_changed.connect(_on_viewport_resized)` (0 `disconnect` calls)
- **Concrete Fix Proposal:** Mirror `game_menu.gd:361-372` across all 5 scripts: store `_connected_viewport: Viewport`, check `is_instance_valid(_connected_viewport)` in `_exit_tree()`, disconnect `size_changed`, and clear the reference.
- **Effort:** XS  
- **Cost:** `$0 in-repo`

---

### TR-13 — Missing `.gdignore` in `tools/asset-pipeline/` Causes 26.85 GiB `.godot/imported/` Workspace Explosion (10,296 Bogus Imports)
- **Proposed Severity:** **P2**
- **Player Impact / Ship Risk:** Zero direct shipped-PCK impact (because `tools/*` is excluded at export), **high engineering/CI velocity impact**: `tools/asset-pipeline/` (`17.95 GiB`, `25,973` files) has no `.gdignore`, so Godot auto-imports **10,296** pipeline staging images into `.godot/imported/`, bloating `.godot/imported/` to **`26.85 GiB` (`86,043` files)** (over **10×** the `2.54 GiB` actually packed into the game!). Every `--import` scan and editor startup pays the filesystem cost across tens of thousands of dead imports. Meanwhile `build/` holds another `15.45 GiB` of untracked/ignored pipeline staging (`10.42 GiB` in `build/place-art-pipeline/` alone).
- **Exact Verified Evidence:**
  - `.godot/imported/` = **`26,846.8 MiB`** (`86,043` files) vs `.godot/imported/` packed in `.pck` = `2,603.18 MiB` (`8,470` files) → **`~24.2 GiB` (`77,573` files)** of dead/pipeline imports.
  - `tools/asset-pipeline/` = **`17,945.1 MiB`** (`25,973` files), `.gdignore` = absent; **10,296** `.import` files generated under `tools/`.
- **Concrete Fix Proposal:** Place a `.gdignore` file inside `tools/asset-pipeline/` (keeping `tools/qa/`, `tools/perf/`, `tools/design/` visible to `-s res://tools/...`), delete the 10,296 generated `tools/asset-pipeline/**/*.import` sidecars, and run a clean `.godot/imported/` rebuild (reclaiming **~24 GiB** of disk space and drastically accelerating Godot startup/import).
- **Effort:** XS  
- **Cost:** `$0 in-repo`

---

### TR-14 — Save/Load Edge Polish: One Life Quicksave/Manual-Load Asymmetry & Post-1.0 `world_data_version` Migration Rigidity
- **Proposed Severity:** **P3**
- **Player Impact / Ship Risk:**
  1. **One Life (Ironman) UX inconsistency:** `F9` Quick-Load is explicitly blocked in One Life (`map_screen.gd:6868, 6896`), yet **`F5` Quicksave still succeeds** (`map_screen.gd:6873` has no One Life guard), writing `quicksave.json`, and `Ctrl+L` → Load Game lets the player load `quicksave` (or any manual save) without warning that post-death reloads permanently latch `death_reloaded = true` and disqualify One Life prestige achievements (`session_persistence.gd:559-564`).
  2. **Post-1.0 additive update rigidity:** `session_persistence.gd:206-234` and `map_save_coordinator.gd:131-150` perform hard equality refusals on `map_version`, `provinces_version`, and `world_data_version`. While observational `data_version` edits remain compatible (good!), any post-1.0 patch that bumps `world_data_version` (`1` → `2`) has no soft-migration path and will invalidate all active 1.0 player saves.
  3. **`PlayerSettings` non-atomic write:** `player_settings.gd:228` writes `user://settings.cfg` directly via `_file.save(path)` (acceptable per ADR-0011 §2.8, but lacks a "Reset to Defaults" button in `GameMenu`).
- **Exact Verified Evidence:**
  - `src/ui/greybox/map_screen.gd:6868-6908`: `can_quickload_mode` blocks `MODE_ONE_LIFE`, `_try_quicksave` does not.
  - `src/gameplay/session/session_persistence.gd:226-234`: `if int(mw) != wdv_now: return _err(...)`.
- **Concrete Fix Proposal:** In One Life mode, display an inline note on the Load confirmation button when loading an older save (`"Loading a prior save after death voids One Life prestige eligibility"`) and clarify `F5` toast text (`"Quicksaved (use Pause → Load to resume)"`) or keep `F5` as save-and-exit bookmark. Document the 1.0 save-compatibility contract explicitly (freeze `map_version` / `provinces_version` / `world_data_version` across all `1.0.x` patches; reserve bumps strictly for `1.x` major expansions with an opt-in legacy branch).
- **Effort:** S  
- **Cost:** `$0 in-repo`

---

## Verified Healthy Engineering Areas

The following areas were directly inspected or executed on `HEAD` and verified solid:

1. **Zero `TODO`/`FIXME`/`HACK`/`XXX` Code Debt & Strict ADR-0006 Boundary:** 0 markers across all `src/**/*.gd`; 0 banned `WorldDB`/`TerminalViews`/`TerminalIO` references in `src/ui/`; `ui_frontend_rule_test.gd` passes cleanly (`13/13` with `save_store_test.gd`).
2. **Native C++17 `FightCore`, `WorldCore` & WASM Parity + Freshness:** Both `bin/windows/` release DLLs are newer than their C++ sources (`fight_core` +176 s, `world_core` +15,694 s), byte-identical (SHA-256) to `build/windows/`, zero MinGW runtime DLL dependencies (gated in `tests.yml:475-492`), and pass `16,000/16,000` RNG draws, `49/49` Godot native parity (`max_diff <= 3.64e-12`), `49/49` Python parity, and `verify_wasm.cjs` (`477.8 KiB` WASM, `0.53 ms/fight`).
3. **Exported Release Binary & PE Branding:** `build/windows/TenThousandDaos.exe` (`109.19 MiB`) is confirmed `template_release` (`x86_64`), properly PE-branded (`Ten Thousand Daos`, `0.9.0`, `Ten Thousand Daos Studio`, copyright), ships a valid 6-frame `app_icon.ico` (`16`–`256 px`), has zero dev-folder leaks in `.pck`, and boots cleanly headless with **0 warnings/errors**. All 13 `Image.load_from_file()` fallbacks in `src/ui/` safely check `ResourceLoader.exists()` first (PCK-safe).
4. **Crash-Safe Atomic Save Architecture & Profile Isolation:** `SaveStore` (`src/core/save/save_store.gd`) and `AtomicFileStore` implement full Windows-safe `.tmp` → `.swap` backup-swap, orphan `.swap` recovery, Vietnamese diacritic + Windows DOS device-name (`CON`/`NUL`) defense, transparent gzip (`3.65 MiB` at 5k cultivators), off-thread `BackgroundCall` execution (`1.31 s` save / `1.41 s` load p95, `roundtrip_ok=true`), and persistent non-auto-dismissing `ProfileNoticeAlert` (`map_screen.gd:718-765`) for quarantined corrupt `codex.json`/`achievements.json`.
5. **World Simulation Determinism & Worldgen Speed:** 8-season 5,000-cultivator determinism hash is bit-identical (`3932078433 == 3932078433`); 5,000-cultivator worldgen runs in **`8.68 s`** (well under `<= 30 s`); `S3`, `S6`, `S6_gp` (`0.332 ms` mean), `S8b`, and `S9` all meet ADR-0014 budgets.
6. **L10n CI Gate, Studio Registries, Build Linter & Compendium Functional Integrity:** `run_l10n_ci.py --skip-godot` (`1.0000/1.0000` VI/EN, 0 violations), `registry.sh validate` (0 issues across 711 entities / 108 epics), `lint_compiled_builds.py` (0 P0 / 0 P1 across 1,833 builds), and `verify_site.py` (34/34 checks, 0 broken links/media across 6,438 assets) all pass cleanly.
7. **Release Security Hygiene:** Developer debug console (`map_screen.gd:2042-2047`) is properly disabled in release builds unless explicitly opted in via `--debug-console`.
