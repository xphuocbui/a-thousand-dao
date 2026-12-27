# Ten Thousand Daos — Live v1 vs v2 Comparison Report

- **Generated:** `2026-12-27T12:29:19Z` by `v2/tools/compare_v1_v2.py`
- **Evidence Root:** `C:\Users\xphuo\IdeaProjects\my-game\production\qa\evidence\v1-vs-v2`
- **Oracle:** `oracle-ref-v1` (`ec1fde9a9`) · clean=`True` · deviations=`0`

> **Note on visual audit:** Contact sheet metrics below are generated automatically. Qualitative per-screen visual review is added after manual inspection of all 7 stitched PNGs.

## 1. Measured Performance Comparison (v1 vs v2)

| Metric | v1 Baseline | v1 Source | v2 Measured (Live) | Speedup / Delta |
|---|---:|---|---:|---:|
| `WorldTicker` mean tick | `181.49 ms` | `reports\rebench_w10_clean_800s.json` (Y1200–Y1400, seed 11) | `19.029 ms` (`perf_ratchet` Y1202×40s, ok=`False`) | **9.5×** |
| `WorldTicker` p99 tick | `333.68 ms` | `reports\rebench_w10_clean_800s.json` | `23.354 ms` (`perf_ratchet` Y1202×40s, ok=`False`) | **14.3×** |
| 800-season soak (`ratings=off`) | `—` | Not run standalone in `rebench_w10_clean_800s.json` | `9.995 s` (mean `12.385 ms/s`, RSS `78.9 MiB`, checks `35/35`, ok=`True`) | — |
| 800-season soak (`ratings=compact`) | `—` | Not run standalone in `rebench_w10_clean_800s.json` | `11.601 s` (mean `14.403 ms/s`, RSS `86.2 MiB`, checks `35/35`, ok=`True`) | — |
| 800-season soak (`ratings=full @ 2,400`) | `—` | Not run standalone in `rebench_w10_clean_800s.json` | `13.084 s` (mean `16.257 ms/s`, RSS `85.9 MiB`, checks `35/35`, ok=`True`) | — |
| 800-season soak (`ratings=full @ 6,000`) | `322.08 s` | `reports\rebench_w10_clean_800s.json` (`ticker=145.2s`, `harness=128.7s`) | `10.810 s` (mean `13.392 ms/s`, RSS `84.9 MiB`, checks `35/35`, ok=`True`) | **29.8×** |
| Y200 save encode (`TTD2` vs `TTDB`) | `2334 ms` | `reports\rebench_w10_clean_800s.json` (`Y200_s800`) | `66.39 ms` (`sim-cli import-save --ttd2-bench`, Y1202) | **35.2×** |
| Y200 save load (`TTD2` vs `TTDB`) | `1216.9 ms` | `reports\rebench_w10_clean_800s.json` (`Y200_s800`) | `106.95 ms` (`sim-cli import-save --ttd2-bench`, Y1202) | **11.4×** |
| Y200 save size | `4.648 MiB` (`zstd`) | `reports\rebench_w10_clean_800s.json` (`Y200_s800`, `16.0 MiB` UTF-8) | `4.843 MiB` (`lz4_flex`, `11.94 MiB` msgpack) | `+0.195 MiB` |
| 88-JSON data load (`validate-data`) | `7.25 s` (full worldgen) | `reports\rebench_w10_clean_800s.json` | `305.6 ms` (`88` stems, 0 dupes) | — |
| 200-fight batch (core engine, warm) | `1.38 ms` (`145180 f/s`, pack `2.1 ms`, total `3.45 ms`) | Live `fight_core_py.dll` (`ctypes`, 1T) | Serial: `11.61 ms` · Parallel: `6.52 ms` (incl. compile) (exact match `200/200`) | 0.53× (slower) (par incl. compile) |
| Headless peak RSS (`sim-cli` / `perf_ratchet`) | `—` | Not logged in `rebench_w10_clean_800s.json` | `415.4 MiB` (40s live) / `43.4 MiB` (end) | — |
| Desktop tree RSS (real GPU) | `1637.93 MiB` | `production/plans/v2-arch/ARCHITECTURE-BLUEPRINT.md §7 (Y1400 desktop tree)` | **FAIL** `1571.86 MiB` (peak `fight`, `ANGLE (AMD, AMD Radeon RX 9070 XT (0x00007550) Direct3D11 vs_5_0 ps_5_0, D3D11)`) | `-66.07 MiB` |
| Full test suite wall time | `458.4 s` | `production/plans/v2-arch/ARCHITECTURE-BLUEPRINT.md §7 (471 GdUnit4 suites)` | `62.38 s` (`252/252` `cargo nextest` warm, ok=`True`) | **7.3×** |
| Web core bundle (gzip) | N/A (Godot desktop) | — | `3.435 MiB` (budget `5.000 MiB`) | PASS=True |

## 2. Parity & Correctness Scorecard

| Gate / Domain | Machine-Checked Count / Status |
|---|---|
| Oracle anchor & deviations | `oracle-ref-v1` (`ec1fde9a9`), `0` deviations, oracle clean=`True` |
| Workspace Rust tests (`cargo nextest`) | `252/252` passed, `0` failed (`62.384 s`) |
| Parallel determinism (`sim-session --features parallel`) | `32/32` passed, `0` failed |
| Combat DLL fuzz fixture | `200` packed fights (`combat_dll_fuzz_200.jsonl`) |
| Dao Do constellation | `8066` nodes / `8933` edges / `921` clusters / `16` areas / `58` keystones + `11` starts / `19` mastery groups |
| 301-Way graphs | `44599` nodes / `60251` edges / `301` ways |
| World map dimensions | `705` provinces / `1494` places / `50` sects / `20` regions |
| Actions inventory & vectors | `196` actions / `234` vectors |
| `EscRouter` truth matrix (live Node run) | `ok=True`, mentions 40,960=`True` |
| L10n `.po` (`assets/l10n/ui/`) | `en`: `8574` (`0` empty) · `vi`: `8574` (`0` empty) · `zh_CN`: `5012` (`0` empty) |
| `coverage_summary.json` | `471` total (`464` mapped, `7` retired, `0` pending) |
| `query_map_v2.json` | `276` total (`246` mapped, `30` dropped, `0` pending) |

## 3. Side-by-Side Visual Contact Sheets (1920×1080)

| Screen | Contact Sheet | v1 Bytes | v2 Bytes | v2 Lum σ | v2 Overflow X |
|---|---|---:|---:|---:|---|
| Map + Rosewood HUD | [map_v1_vs_v2.png](C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/map_v1_vs_v2.png) | `3,283,618` | `2,967,134` | `53.42` | `False` |
| Character / StatSheet | [character_v1_vs_v2.png](C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/character_v1_vs_v2.png) | `1,800,194` | `1,735,270` | `70.72` | `False` |
| Dao Do (8,066-node Constellation) | [dao_do_v1_vs_v2.png](C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/dao_do_v1_vs_v2.png) | `885,306` | `866,737` | `30.35` | `False` |
| Combat / Fight P4a + Formation | [combat_v1_vs_v2.png](C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/combat_v1_vs_v2.png) | `1,312,966` | `1,385,160` | `29.86` | `False` |
| Sect Overview & Roster | [sect_v1_vs_v2.png](C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/sect_v1_vs_v2.png) | `1,923,937` | `1,820,690` | `69.32` | `False` |
| Local Market | [market_v1_vs_v2.png](C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/market_v1_vs_v2.png) | `1,735,058` | `1,662,228` | `71.07` | `False` |
| Wiki / Dao Codex (F1) | [wiki_v1_vs_v2.png](C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/v1-vs-v2/wiki_v1_vs_v2.png) | `1,811,199` | `1,698,351` | `70.89` | `False` |

- **v2 Console errors:** `0` · **Page errors:** `0` · **WebGL warnings:** `0`
- **v1 Godot clean after capture:** `True`

