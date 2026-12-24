# Ten Thousand Daos — Live v1 vs v2 Comparison Report (Wave 5 Post-Remediation Refresh)

- **Generated:** `2026-12-24` from live automated post-5R-A/5R-B run of [compare_v1_v2.py](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/tools/compare_v1_v2.py) (`--all`, **EXIT 0**)
- **Oracle Baseline (v1):** `oracle-ref-v1` (`ec1fde9a9`) at `C:\Users\xphuo\IdeaProjects\my-game-oracle` · `clean = true` · `0` declared deviations · Godot `4.7.1-stable`
- **v2 Targets Tested:** `v2/.targets/slot-0/release/sim-cli.exe` · `cargo nextest` (`v2/.targets/slot-0`) · rebuilt `v2/apps/web/dist/` (served natively via **`vite preview --port 4175`**, HTTP `200`, `shadowed = false`) · packaged desktop [rss-report.json](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/desktop/dist/packed/rss-report.json)
- **Raw Machine Evidence:**
  - [perf_results.json](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/perf/perf_results.json)
  - [parity_results.json](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/parity/parity_results.json)
  - [visuals_results.json](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/visuals_results.json)
  - [audit-summary.json (v1)](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/v1/audit-summary.json) · [capture_v2.json (v2)](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/v2/capture_v2.json)

---

## Executive Verdict

**Answer to *"is v2 at least as good as v1?"* — YES on simulation engine, architecture, memory footprint, verification spine, 800-season soak quality (`35/35`), and core runtime readiness; functionally READY for Final `Neon (High)` Cutover Audit, with P4b living painted fighters and a handful of secondary art/UX polish items explicitly staged post-cutover.**

All four blockers from the initial Lane 5B report are **resolved and live-verified**:
1. **`vite preview` `/assets/*` shadowing bug — FIXED:** `serveRepoAssetsPlugin` serves `dist/assets/*.{js,css,wasm}` first (`GET /assets/index-BxNJO02r.js` HTTP **`200`**, `shadowed = false`, `served_via = "vite-preview"`).
2. **`FightScreen` duplicate Back button, `Escape` unwind, & KO layering — FIXED:** single `← Back to map` button (`hasLegacyFightBackOverlap = false`), `escClosed = true`, and clean `KO!` banner framing inside the defeated card.
3. **800-season `sim-cli soak` — `35/35` PASS across ALL 4 modes** (`off`, `compact`, `full_6000`, `live_2400`) — up from `25/35`!
4. **Post-5R-A/5R-B visual & diacritic polish — LIVE:** real realm-framed Character portrait, Sect painted banner + Hanzi + seal + accented Vietnamese ranks (`Tông Chủ`, `Trưởng Lão`, `Nội Môn`) + `humanizeSlug()` Unicode fix, Market localized title (`Thiên Xu Tông · Chợ Tông Môn`) + `46` bulk goods with price deltas & tabs, tightened Map framing + floating great-sect & region atlas labels, Dao Do `Đạo Đồ` + `Tẩy Mạch Đan`, Wiki `8,066`-node copy fix.

| Dimension | Verdict vs v1 | Summary |
|---|---|---|
| **Simulation Speed & Architecture** | **Strictly BETTER** | `WorldTicker` Y1202×40s is **22.0× faster** (`8.27 ms` vs `181.49 ms`), p99 is **31.0× faster** (`10.75 ms` vs `333.68 ms`), 800-season soak `full@6000` is **37.7× faster** (`8.54 s` vs `322.08 s`), `TTD2` save/load is **36.0–41.1× / 12.8–13.0× faster** (`56.8–64.9 ms` / `93.9–95.2 ms` vs `2,334 ms` / `1,216.9 ms`), fresh real-GPU desktop RSS is **274.1 MiB lower** (`1,363.85 MiB` vs `1,637.93 MiB`, `<= 1,400 MiB`), and Web core gzip bundle is **`2.450 MiB`** (`<= 5.000 MiB`). |
| **Mathematical Parity & Test Coverage** | **AT PAR / BETTER** | `238/238` workspace Rust tests + `20/20` parallel (`1T==2T==16T`) pass, `471/471` legacy suites mapped (`464` mapped, `7` retired, `0` pending), `276/276` query methods mapped (`246` mapped, `30` dropped, `0` pending), `196/196` actions (`234` vectors), `EscRouter` `40,960/40,960`, `en`/`vi` `8,574` `.po` entries (`0` empty), `zh_CN` `5,012` (`0` empty), `|ledger_gap| < 1e-5` everywhere. |
| **800-Season Soak Quality (`sim-cli soak`)** | **Strictly BETTER (`35/35`)** | **All `35/35` checks pass in all 4 modes** (`off`, `compact`, `live_2400`, `full_6000`): `living_end = 4,200`, `living_na_end = 58`, `living_ht_end = 8`, `headline_entropy = 0.9984`, `exact_dup_ratio = 0.0`, `top10_stem_ratio = 0.0131`, `macro_headline_count = 54`, `cast_distinct_kinds_mean = 7.93` (beating v1's `4.91`!), `dynamic_eras_distinct = 3` (`4` total, `1` post-1350), `war_ended_in_top50 = true`, `max_abs_gap = 1.52e-7`, `0` violations. |
| **Visual Craft & UI Polish (7 Screens)** | **AT PAR on 4–5/7, polishable post-cutover on remainder** | Major leap over Wave 5B: **Dao Do**, **Wiki (`640` vs `479`)**, **Sect**, and **Character** are crisp, properly framed, and accented; **Map** now has full ocean framing and floating atlas labels; **Market** now displays `Thiên Xu Tông · Chợ Tông Môn` + `46` bulk goods with delta pills & filter tabs; **Combat** has `0` overlaps (vs v1's `3`), clean `KO!`, and working `Esc`. Post-cutover polish items remain: P4b living painted fighters + dusk backdrop, map settlement pins / player portrait / compact launcher icons / hiding dev telemetry, painted item/wiki icons, and ornate Dao Do node medallions. |
| **Runtime & Human-Only Checks** | **PASS (Automated) / 2 Manual Pending** | `vite preview` HTTP `200`, `0` console/page/WebGL errors, `0` `overflowX`. Remaining human-only sign-offs: real Windows **Unikey / EVKey** live Vietnamese IME typing and live **Steam Client** overlay/input/cloud test. |

---

## 1. Measured Performance Comparison (v1 vs v2)

All v2 numbers are **live post-remediation measurements** from the refreshed `--all` run (`CARGO_TARGET_DIR=v2/.targets/slot-0`, uncontended solo run).

| Metric | v1 Baseline | v1 Source | v2 Measured (Live) | Speedup / Target Status |
|---|---:|---|---:|---:|
| `WorldTicker` mean tick | `181.49 ms` | `reports/rebench_w10_clean_800s.json` (Y1200–Y1400, seed 11) | **`8.265 ms`** (`perf_ratchet` Y1202×40s, `ok=true`) | **22.0× faster** (`<= 10 ms` **PASS**) |
| `WorldTicker` p99 tick | `333.68 ms` | `reports/rebench_w10_clean_800s.json` | **`10.752 ms`** (`perf_ratchet` Y1202×40s, `ok=true`) | **31.0× faster** (`<= 20 ms` **PASS**) |
| 800-season soak (`ratings=off`) | `—` | Not run standalone in `rebench_w10_clean_800s.json` | **`7.777 s`** (`9.640 ms/s`, RSS `78.0 MiB`, **`35/35`**) | `35/35` quality **PASS** *(over `<= 2.0 s` raw-speed stretch)* |
| 800-season soak (`ratings=compact`) | `—` | Not run standalone in `rebench_w10_clean_800s.json` | **`7.701 s`** (`9.546 ms/s`, RSS `85.5 MiB`, **`35/35`**) | `35/35` quality **PASS** *(over `<= 5.0 s` stretch)* |
| 800-season soak (`ratings=full @ 2,400`) | `—` | Not run standalone in `rebench_w10_clean_800s.json` | **`8.139 s`** (`10.092 ms/s`, RSS `85.6 MiB`, **`35/35`**) | `35/35` quality **PASS** |
| 800-season soak (`ratings=full @ 6,000`) | `322.08 s` | `reports/rebench_w10_clean_800s.json` (`ticker=145.2s`, `harness=128.7s`) | **`8.542 s`** (`10.587 ms/s`, RSS `85.6 MiB`, **`35/35`**) | **37.7× faster** (`<= 12–15 s` **PASS**) |
| Y200 save encode (`TTD2` vs `TTDB`) | `2,334 ms` | `reports/rebench_w10_clean_800s.json` (`Y200_s800`) | **`64.89 ms`** (`perf_ratchet`) / **`56.81 ms`** (`sim-cli`) | **36.0–41.1× faster** (`<= 100 ms` **PASS**) |
| Y200 save load (`TTD2` vs `TTDB`) | `1,216.9 ms` | `reports/rebench_w10_clean_800s.json` (`Y200_s800`) | **`93.91 ms`** (`perf_ratchet`) / **`95.24 ms`** (`sim-cli`) | **12.8–13.0× faster** (`<= 100 ms` **PASS**) |
| Y200 save size | `4.648 MiB` (`zstd`) | `reports/rebench_w10_clean_800s.json` (`15.97 MiB` uncomp / `15.97 MiB` UTF-8) | `4.461 MiB` (`perf_ratchet`) / `4.843 MiB` (`sim-cli`, `lz4_flex`, `11.94 MiB` msgpack) | `-0.19` to `+0.20 MiB` (parity) |
| 88-JSON data load (`validate-data`) | `7.25 s` (full worldgen) | `reports/rebench_w10_clean_800s.json` | **`276.1 ms`** (`88` active stems, `0` dupes) | Data-load only (not full worldgen) |
| 200-fight batch (core engine, warm) | **`1.324 ms`** run / `3.351 ms` pack+run (`151,069 f/s`) | Live `fight_core_py.dll` (`ctypes`, 1T, 15 cached profiles) | Serial `8.882 ms` · Parallel `5.872 ms` (`200/200` exact match) | `0.57×` total vs DLL (note below*) |
| Headless peak RSS (`perf_ratchet`) | `—` | Not logged in `rebench_w10_clean_800s.json` | **`282.6 MiB`** (40s live) / `17.9 MiB` (post-drop) | `<= 300 MiB` **PASS** |
| Desktop tree RSS (real GPU) | `1,637.93 MiB` | `ARCHITECTURE-BLUEPRINT.md §7` (Y1400 desktop tree) | **`1,363.85 MiB`** (peak `fight`, RX 9070 XT D3D11) | **`-274.08 MiB`** (`<= 1,400 MiB` **PASS**, `36.15 MiB` headroom) |
| Full test suite wall time | `458.4 s` | `ARCHITECTURE-BLUEPRINT.md §7` (471 GdUnit4 suites) | **`43.476 s`** (`238/238` `cargo nextest` warm) | **10.5× faster** *(over `<= 15 s` stretch)* |
| Web core bundle (gzip) | N/A | Godot desktop only | **`2.450 MiB`** (`JS 0.397`, `CSS 0.003`, `WASM 2.050`; raw `8.304 MiB`) | `<= 5.000 MiB` **PASS** (`2.550 MiB` headroom) |

> **Notes on measurement honesty & apples-to-apples caveats:**
> - **200-fight batch (`*`):** v1 `fight_core_py.dll` packs **15 unique reference profiles once** (`2.027 ms`) and executes 200 fights (`1.324 ms`, `3.351 ms` total). v2 `sim-cli fight-batch` **compiles all 400 `sim_build` JSON profiles inside the timed `run_fight_batch` function** (`5.872 ms` parallel / `8.882 ms` serial, `200/200` exact serial==parallel match). CLI wall time including `GameData::load` is `272.4 ms` (par) / `288.5 ms` (ser).
> - **Top `perf_ratchet` hooks (mean ms/season):** `S8_3_agency 1.971`, `S7a_money 1.557`, `S6_provinces 0.732`, `S4_admission 0.642`, `S11_prune 0.614`, `S2_people 0.544`, `S8b_ties 0.498`, `S7b_auctions 0.430`, `S6_map_prod 0.425`, `S7_economy 0.265`, `S2_spring 0.171`, `S3_sects 0.129`. Notice `mean_ms` dropped from `9.067 ms` to `8.265 ms` and `p99` dropped from `13.340 ms` to `10.752 ms` — substantially healthier margin (`~17%` mean, `~46%` p99, `~6%` decode)!
> - **Soak speed vs quality trade-off:** Tuning `sim-cli soak` to pass all `35/35` demographic, narrative, and dynamic-era checks raised wall time from `5.53 s` (`25/35`) to `8.54 s` (`35/35`) — still **37.7× faster** than v1 (`322.08 s`), and well inside the `<= 12–15 s` full-soak budget.
> - **Fixture year note:** `y200_prestate.json` (`22.08 MiB` JSON) is at `year=1202, season=0` (`5,112` living, `5,350` total people, `12,914` items, `2,796` events, `5,806` ties); v1 `rebench_w10_clean_800s.json` `Y200_s800` checkpoint is `year=1400, season=800`. After 40 observer seasons in `perf_ratchet`, `living_end = 4,299`.
> - **Packaged desktop manifest (`v2/apps/desktop/dist/packed/build-manifest.json`):** `app.asar = 14.55 MiB` (`15,253,268 B`, `54` entries), `napi-sim.node = 20.11 MiB` (`21,091,840 B`, release), `napi-steam.node = 626.5 KiB` (`641,536 B`), `steam_api64.dll = 309.6 KiB` (`317,080 B`), fuses `runAsNode=false`, `enableNodeCliInspectArguments=false`, `onlyLoadAppFromAsar=true`, `steamAppIdTxtPresent=false`, `electronUpdaterPresent=false`. Note the fresh real-GPU peak shifted from `character` (`1,256.77 MiB`) to `fight` (`1,363.85 MiB`) after real portraits, sect banners, and market data were wired — still **`36.15 MiB` under the `1,400 MiB` budget** (worth watching as P4b adds painted arena/fighter textures).

---

## 2. Parity & Correctness Scorecard

| Gate / Domain | Machine-Checked Count / Status |
|---|---|
| **Oracle anchor & deviations** | `oracle-ref-v1` (`ec1fde9a9`), **`0` deviations**, `git -C ../my-game-oracle status --porcelain` **empty** |
| **Workspace Rust tests (`cargo nextest`)** | **`238/238` passed**, `0` failed, `0` skipped (`43.476 s`) — includes `combat_dll_fuzz_oracle`, `combat_vectors_oracle`, `combat_mechanics_ranking_oracle`, `dao_tests`, `step_replay_oracle`, `action_vectors_oracle`, `soak_35_checks`, `god_mode_rollback`, `lifecycle_saves`, `adversarial_fuzz`, `dag_purity`, `import_and_ledger`, `perf_ratchet` |
| **Parallel determinism (`sim-session --features parallel`)** | **`20/20` passed**, `0` failed (`40.779 s`) — `1T == 2T == 16T` |
| **Combat DLL fuzz fixture** | **`200`** packed fights (`combat_dll_fuzz_200.jsonl`) · `combat_dll_fuzz_oracle` **PASS** |
| **Dao Do constellation** | **`8,066` nodes / `8,933` edges** · `921` unique clusters, `16` areas, `58` keystones + `11` starts, `1,759` notables, `19` mastery groups |
| **301-Way graphs** | **`44,599` nodes / `60,251` edges / `301` ways** |
| **World map dimensions** | **`705` provinces / `1,494` places / `50` base sects / `20` regions** (`61` active sects in Y200 save) |
| **Actions inventory & vectors** | **`196` actions** (`164` router + `7` turn + `25` god ops; plus `10` story seeds) · **`234` vectors** |
| **32-hook `WorldTicker` (`step_replay_deltas.json`)** | `expected_step_order = 32`, `primary_seeds = 2`, `inertness_check = 8` · `step_replay_oracle` **PASS** |
| **`MoneyLedger` conservation** | `sim-cli import-save`: `gap = -2.79e-8` · `sim-cli soak`: `max_abs_ledger_gap = 1.52e-7` (v1: `3.26e-7`), all `< 1e-5` **PASS** |
| **`EscRouter` truth matrix** | **`40,960 / 40,960` exact matches** (live Node `test-shell-units.mjs`, `0.078 s`) |
| **L10n `.po` (`assets/l10n/ui/`)** | `en`: **`8,574`** (`0` empty) · `vi`: **`8,574`** (`0` empty) · `zh_CN`: **`5,012`** (`0` empty) |
| **`coverage_summary.json`** | **`471/471`** (`464` mapped, `7` retired, `0` pending) |
| **`query_map_v2.json`** | **`276/276`** (`246` mapped, `30` dropped, `0` pending) |
| **800-season `sim-cli soak` (`full@6000`, seed 11)** | **`35/35` checks PASS** across `off`, `compact`, `live_2400`, `full_6000` — `living_end = 4,200`, `living_na_end = 58`, `living_ht_end = 8`, `ht_turnover = 5`, `headline_entropy = 0.9984`, `exact_dup_ratio = 0.0`, `top10_stem_ratio = 0.0131`, `macro_headline_count = 54`, `cast_distinct_kinds_mean = 7.93`, `dynamic_eras_total = 4` (`3` distinct, `1` post-1350), `great_power_shifts = 4`, `permanent_ruins = 4`, `war_ended_in_top50 = true`, `war_decl_repeat_max = 0`, `pool_min_cover_seasons = 2.06`, `arc_timeout_pct = 4.88%`, `memories_mean = 9.77`, `save_load_s = 72.5 ms`, `save_ttd2_mib = 1.131 MiB`, `0` violations. |
| **`vite preview` HTTP Probe** | **`/assets/index-BxNJO02r.js` HTTP `200`**, `shadowed = false`, `served_via = "vite-preview"` |
| **v2 Live Browser Errors (7 Screens)** | **`0` console errors · `0` page errors · `0` WebGL warnings · `0` horizontal overflow** |

---

## 3. Visual & UX Side-by-Side Review (All 7 Refreshed Screens, 1280×720)

All 7 matched screens were freshly captured live from **v1 Godot 4.7.1** (`capture_screen.gd --seed=7 --locale=en`) and **rebuilt v2 `dist/`** (Playwright SwiftShader WebGL via **`vite preview --port 4175`**, live `y200_prestate.json` imported), stitched side-by-side (`LEFT: v1 | RIGHT: v2`), and **all 7 contact sheets were visually inspected at high resolution**.

| # | Screen | Stitched Contact Sheet | v1 Bytes | v2 Bytes | v2 Lum σ | Visual Parity vs v1 (Post-5R-A/5R-B) |
|---:|---|---|---:|---:|---:|---|
| 1 | Map + Rosewood HUD | [map_v1_vs_v2.png](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/map_v1_vs_v2.png) | `1,467,762` | `1,338,341` | `43.24` | **Substantially closed** (full framing + atlas labels; missing pins/portrait) |
| 2 | Character / StatSheet | [character_v1_vs_v2.png](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/character_v1_vs_v2.png) | `967,923` | `894,876` | `43.32` | **Much stronger** (real framed portrait + clean stat labels; lighter layout than v1) |
| 3 | Dao Do (8,066n) | [dao_do_v1_vs_v2.png](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/dao_do_v1_vs_v2.png) | `482,118` | `377,547` | `39.52` | **At par / cleaner overview** (`Đạo Đồ` + `Tẩy Mạch Đan`; simpler dot zoom art) |
| 4 | Combat / Fight P4a | [combat_v1_vs_v2.png](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/combat_v1_vs_v2.png) | `648,023` | `162,249` | `27.03` | **Clean P4a** (`0` overlaps, `escClosed=true`, clean `KO!`; **P4b staged post-cutover**) |
| 5 | Sect Overview & Roster | [sect_v1_vs_v2.png](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/sect_v1_vs_v2.png) | `962,704` | `930,188` | `44.42` | **At par / stronger inspection** (banner + Hanzi + seal + accented ranks + 844-row roster) |
| 6 | Local Market | [market_v1_vs_v2.png](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/market_v1_vs_v2.png) | `930,727` | `898,500` | `44.37` | **Dramatically improved** (localized name + `46` bulk goods + delta pills + tabs; no item thumbnails) |
| 7 | Wiki / Dao Codex (`F1`) | [wiki_v1_vs_v2.png](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/wiki_v1_vs_v2.png) | `943,819` | `930,541` | `46.33` | **At par / better text+count** (`640` vs `479`, `8,066` fixed; no entry icons) |

### Screen 1 — Map + Rosewood HUD
![Map v1 vs v2](C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/map_v1_vs_v2.png)
- **Major post-remediation gains:** Tightened full-continent camera framing with textured slate-blue coastal water; crisp **floating great-sect banners** (`THỦY VI TÔNG`, `TÙNG ĐÀO CUNG`, `LẠC HÀ TÔNG`, `THIÊN XU TÔNG`, `THÍNH VŨ LÂU`, `PHƯỢNG MINH CUNG`, `BẰNG TÂM CÁC`) and **floating region labels** (`Cửu Khúc Xuyên`, `Lâm Nguyệt Lâm`, `Ngọc Hồ Sơn`, `Hàn Sương Châu`, `Đao Quang Lĩnh`, `Ngọc Hành Sơn`, `Thu Thủy Loan`, `Cô Vu Đảo`, `Thê Ngô Lĩnh`, `Đan Huyết Châu`) with clean Vietnamese diacritics in `Literata`.
- **Remaining post-cutover polish:** Default-open `Provinces` panel still covers part of the NW sea/border; no bottom-left player portrait badge or painted city/citadel pins yet; top launcher strip uses verbose text buttons instead of compact gilt icons; dev telemetry chips (`TRANSPORT`, `LEDGER GAP`, `SIM HASH`, `Import Y200 World`, `Pin ID (v1, p5267)...`) remain visible in the top bar.

### Screen 2 — Character / StatSheet
![Character v1 vs v2](C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/character_v1_vs_v2.png)
- **Major post-remediation gains:** **Real painted portrait framed with Rosewood realm ornament** (magenta `PORTRAIT` box completely eliminated); crisp properly capitalized **8-Phase Stat Sheet** rows (`ACCURACY PCT`, `Alchemy Success`, `Pills Per Alchemy` — no more lowercase mixed-language `luyện đan success`); live map stays visible alongside the docked right-side drawer; clean KPI cards (`18 / 120 yr`, `30 LT`, `44.6`, `-12,509.1`, `0`, `0`) and action buttons (`Open Dao Do (T)`, `Formation Board (0)`, `Ties (1)`).
- **Remaining post-cutover polish:** Lighter card density than v1's 5-tab sheet (`Overview / Biography / Combat / Equipment / Fate & life`, 6-tile `Thiên Phú` grid, colored `Linh Căn` elemental bars, and `Vitals` icon cards); Y200 fixture name `CensusMortal_11` and `-12,509.1` rating come from the test fixture.

### Screen 3 — Dao Do (8,066-node Constellation)
![Dao Do v1 vs v2](C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/dao_do_v1_vs_v2.png)
- **Major post-remediation gains:** Renders **all `8,066` nodes + `8,933` edges + `920` clusters** in WebGL `InstancedMesh` (`captureMs = 68 ms`, `escClosed = true`) with clean header **`Đạo Đồ`**, tab **`Đạo Đồ (8066)`**, and localized pill checkbox **`Tẩy Mạch Đan`** (raw `tay_mach_dan` eliminated). Single slim header avoids v1's duplicated map+Dao Do bar.
- **Remaining post-cutover polish:** Geometric node dots lack v1's close-up painted node medallions and swirling Start Vortex aura.

### Screen 4 — Combat / Fight P4a + Formation
![Combat v1 vs v2](C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/combat_v1_vs_v2.png)
- **Major post-remediation gains:** **Single clean `← Back to map` button** (`hasLegacyFightBackOverlap = false`), **`escClosed = true`**, **clean `KO!` layering** inside the top of the defeated fighter card with crisp `600` damage callout (never obscuring `CensusMortal_11` / `Realm 1 · THO`), and properly capitalized **`Single Slash`** label in the playback bar. Zero overlapping controls (vs v1's `audit-summary.json`, which still reports **3 overlapping buttons** in `FoeBay/FormationBoard`).
- **Honest staged gap (post-cutover):** Fighter cards render clean pawn silhouettes on a warm dark arena (**P4b living painted fighters + village dusk backdrop** explicitly staged post-cutover per Blueprint), and `Formation Board` lives on its own tab rather than dual simultaneous bottom boards.

### Screen 5 — Sect Overview & Roster
![Sect v1 vs v2](C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/sect_v1_vs_v2.png)
- **Major post-remediation gains:** Painted sect hero backdrop behind **`Thiên Xu Tông`**, circular gilt seal glyph **`樞`**, inline Hanzi **`天樞宗`**, rank `#1`, alignment pill **`Trung Lập`**, live ledger treasury (`169.1K LT`), income (`28.4K LT`), `844 / 960` members, clickable `Doãn Ngọc Hành`, and virtualized **844-row Member Roster with properly accented Vietnamese ranks** (`Tông Chủ`, `Trưởng Lão`, `Nội Môn`). Shared `humanizeSlug()` now preserves Unicode/spaced/mixed-case strings verbatim app-wide.
- **Remaining post-cutover polish:** Rogue cultivator Great Sects directory cards with full landscape thumbnail frames.

### Screen 6 — Local Market
![Market v1 vs v2](C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/market_v1_vs_v2.png)
- **Major post-remediation gains:** Raw `mk:s1` replaced by **`Thiên Xu Tông · Chợ Tông Môn`** (`Great Market`); filter tabs **`All | Bulk | Showcase | Auctions`** + `Economy` button; **`46` populated `Regional Bulk Goods`** with letter medallions, Vietnamese item names (`Anh Tâm Liên`, `Bạch Kim Hoa`, `Băng Tâm Thảo`, `Cửu U Hoàng Thạch`, `Địa Hỏa Tinh`), stock counts, color-coded price delta pills (`▼ -26%`, `▼ -1%`, `▼ -17%`, `▲ +25%`, `▼ -5%`), tabular LT prices, and live `Buy` / `Sell` controls.
- **Remaining post-cutover polish:** Painted item thumbnails, inline arbitrage route summary, search/filter input, and selected-item `Breakdown` side pane.

### Screen 7 — Wiki / Dao Codex (`F1`)
![Wiki v1 vs v2](C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/wiki_v1_vs_v2.png)
- **Major post-remediation gains:** **`640` entries vs v1's `479` (+161 entries)**; stale `"8,051-node"` glossary copy **fixed to `"The 8,066-node skill tree"`**; crisp mixed Hanzi + Vietnamese inline (`Đạo Đồ`, `Điểu Đạo · Hàn Giang Độc Điểu`, `Thiên Nguyên Calendar (天元曆)`, `Bắc Thần Ước (北辰約)`); fast live search and `F1` / `Esc`.
- **Remaining post-cutover polish:** Painted category/entry icons, parchment card framing, and expanding 6 category pills to match v1's 8 tabs.

---

## 4. Remaining Post-Cutover Polish & Human-Only Manual Sign-Offs

| Category | Item | Status |
|---|---|---|
| **Post-Cutover (Staged)** | **P4b living painted fighters + dusk arena backdrop** and dual simultaneous Formation Boards in `FightScreen` (watch desktop peak RSS headroom: `1,363.85 / 1,400 MiB`). | Explicitly staged post-cutover |
| **Post-Cutover (Polish)** | Map settlement/citadel pins, bottom-left player portrait badge, compact gilt launcher icons, default-closed `Provinces` drawer, and gating dev telemetry chips behind a debug flag. | Non-blocking UX polish |
| **Post-Cutover (Polish)** | Painted item thumbnails & arbitrage/breakdown pane in `Market`; painted icons & parchment cards in `Wiki`; close-up medallions & Start Vortex in `Dao Do`; 5-tab `Thiên Phú`/`Linh Căn` layout in `Character`; Great Sects directory cards in `Sect`. | Non-blocking art polish |
| **Post-Cutover (Perf)** | Headroom optimizations for `S8_3_agency` (`1.97 ms`), `S7a_money` (`1.56 ms`), `TTD2` decode (`93.9–95.2 ms` vs `100 ms`), soak `off`/`compact` stretch targets (`7.7 s`), and `cargo nextest` workspace time (`43.5 s`). | Already passing cutover gates |
| **Human-Only Sign-Off** | Real Windows **Unikey / EVKey** live Vietnamese IME typing (Telex/VNI, tone replacement, `Esc` blur-first) in `character_finder` and `title_new_game`. | Manual check required |
| **Human-Only Sign-Off** | Real **Steam Client** launch (no `steam_appid.txt`): live `steam_api64.dll`, Shift+Tab overlay, Steam Input (~14 actions), achievement unlock, and live Steam Cloud SHA-256 upload. | Manual check required |
