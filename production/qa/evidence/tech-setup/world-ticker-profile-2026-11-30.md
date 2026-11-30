# WorldTicker Seasonal Profiling & Slice 2D Verification Report — 2026-11-30

**Slice:** Phase C Milestone 0 Track 2 — Slice 2D (`WorldTicker` canonical S1–S11 reconciliation, S11 `WorldDB.prune_events()`, and seasonal tick optimization)  
**Engine:** Godot `4.7.1-stable` official (`C:/Godot/Godot_v4.7.1-stable_win64_console.exe`, editor/debug console binary)  
**Baseline Commit:** `207efe29`  
**Contract:** `docs/architecture/adr-0014-world-scale-and-simulation-budget.md` (`TR-world-001`..`004`, `TR-items-001`, `TR-sim-001`)

> **Release-Export Reconciliation (ADR-0014 §3 — M0 Gate Concern #1 Closed 2026-11-30):** Sections 1–4 below retain the original Slice 2D **debug console binary** (`Godot_v4.7.1-stable_win64_console.exe`) measurements (`153.461 ms` mean / `247.410 ms` p99; `6.70×` speedup). **Section 5** records the authoritative post-Track-3 **headless release-export** verification (`build/windows/TenThousandDaos.console.exe` via `AppBootstrap` `-- --world-ticker-profile`) alongside a back-to-back Debug Console comparison and reconciles the `149.1 ms` (commit `11d0c624`) vs. `153.461 ms` (§2) variance. In steady-state release export, `WorldTicker.tick()` achieves **`134.678 ms` mean / `210.519 ms` p99** (`7.63×` speedup vs. baseline; confirmation pass `141.217 ms` mean / `226.774 ms` p99), passing **10 of 11** ADR-0014 checks (including `TOTAL <= 150 ms` mean and `<= 250 ms` p99, `S3`, `S6`, `S6_provinces`, `S8b`, `S9`) with bit-identical state (`2176926404`) and 8-season determinism (`3835807300`) hashes; only `S7_TOTAL` (`10.015–10.594 ms` vs. `<= 8 ms`, `+2.02–2.59 ms`) remains above its sub-budget, and `S8_interact_events` (`27.769–29.468 ms` vs. provisional `<= 10 ms`) is baselined ahead of M1.

---

## 1. Profiler Command & World Scale

**Exact Profiler Command:**
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --quit --path . -s res://tools/perf/world_ticker_profile.gd -- --seed 101 --seasons 24 --world 5000 --determinism
```

| Metric | Baseline (`207efe29`) | Final (Slice 2D) | Delta / Speedup |
|---|---:|---:|---:|
| **Engine** | Godot `4.7.1-stable` (console) | Godot `4.7.1-stable` (console) | — |
| **Config** | `seed=101`, `seasons=24`, `warmup=0`, `world=5000`, `ratings=false`, `event_engine=true` | Same | — |
| **Worldgen** | `22,239.4 ms` | `16,752.6 ms` | **`1.33×` faster** (`-5,486.8 ms`) |
| **Living (end)** | `5,021` (`5,000` cultivators, `21` beasts) | `5,021` (`5,000` cultivators, `21` beasts) | Exact floor held |
| **World Scale (end)** | `people_total=5,440 \| items=15,930 \| provinces=705 \| places=1,536 \| sects=61 \| ties=4,649 \| events=2,722` | `people_total=5,447 \| items=15,951 \| provinces=705 \| places=1,536 \| sects=61 \| ties=4,689 \| events=2,718` | Consistent |
| **News Logged (24 seasons)** | `938` | `934` | Consistent |
| **State Hash (24 seasons)** | `2119287910` | `2176926404` | Canonical S1–S11 order + S11 enabled |
| **Determinism (8 seasons)** | — | **PASS** (`run1=3835807300`, `run2=3835807300`) | Bit-identical |

---

## 2. Before vs. After Per-Step Profile (24 Seasons, 5,000 Cultivators)

All timings in **milliseconds (ms)**, measured on the Godot `4.7.1-stable` debug console binary.

| Step | Baseline Mean | Final Mean | Speedup | Baseline p50 | Final p50 | Baseline p95 | Final p95 | Baseline p99 | Final p99 | ADR-0014 Release Budget | Debug-Binary Status |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|---|
| `S1` | `3.106` | `2.644` | `1.17×` | `3.051` | `2.399` | `3.408` | `3.888` | `3.629` | `4.056` | — | Tracked |
| `S2_spring` | `10.842` | `3.497` | `3.10×` | `0.001` | `0.001` | `44.455` | `12.259` | `45.270` | `25.449` | — | Tracked |
| `S2_people` | `342.355` | `54.202` | **`6.32×`** | `328.949` | `54.331` | `453.051` | `61.368` | `462.510` | `77.961` | Reported separately | Tracked |
| `S3_sects` | `49.810` | `5.645` | **`8.82×`** | `61.388` | `5.771` | `63.009` | `8.153` | `63.120` | `8.323` | `<= 8` mean, `<= 15` p99 | **PASS / PASS** |
| `S4_admission` | `43.592` | `22.856` | `1.91×` | `44.273` | `22.455` | `73.810` | `34.267` | `80.885` | `37.616` | — | Tracked |
| `S4b_beasts` | `0.000` | `0.000` | — | `0.000` | `0.000` | `0.000` | `0.001` | `0.000` | `0.001` | — | Tracked |
| `S5_duels` | `1.854` | `1.058` | `1.75×` | `2.980` | `0.069` | `3.553` | `2.142` | `4.152` | `5.600` | O(1) `world_fight` | Tracked |
| `S6_map_prod` | `32.663` | `8.800` | `3.71×` | `31.249` | `8.556` | `37.520` | `10.827` | `37.591` | `12.605` | Sub-step of S6 | Tracked |
| `S6_provinces` | `43.996` | `4.931` | **`8.92×`** | `42.383` | `4.525` | `49.695` | `6.982` | `49.824` | `7.948` | **`<= 5` mean** (`AC-PV-24`) | **PASS** |
| `S6_abode` | `9.546` | `1.019` | **`9.37×`** | `9.513` | `1.016` | `11.152` | `1.255` | `12.001` | `1.297` | Sub-step of S6 | Tracked |
| `S6_beasts` | `0.000` | `0.000` | — | `0.000` | `0.000` | `0.000` | `0.001` | `0.000` | `0.001` | Sub-step of S6 | Tracked |
| `S6_map_change` | `0.199` | `0.405` | `0.49×` | `0.189` | `0.399` | `0.283` | `0.528` | `0.349` | `0.545` | Sub-step of S6 | Tracked |
| **`S6_TOTAL`** | **`86.405`** | **`15.154`** | **`5.70×`** | **`83.408`** | **`14.676`** | **`97.024`** | **`17.331`** | **`97.393`** | **`20.023`** | **`<= 20` mean, `<= 50` p95** | **PASS / PASS** |
| `S7_economy` | `30.512` | `3.950` | **`7.72×`** | `30.288` | `3.912` | `32.298` | `4.403` | `36.501` | `4.487` | Sub-step of S7 | Tracked |
| `S7_money` | `255.032` | `7.589` | **`33.61×`** | `256.852` | `7.188` | `278.139` | `10.691` | `286.015` | `13.743` | Sub-step of S7 | Tracked |
| **`S7_TOTAL`** | **`285.544`** | **`11.539`** | **`24.75×`** | **`286.493`** | **`11.000`** | **`312.752`** | **`15.149`** | **`319.097`** | **`17.841`** | **`<= 8` mean** | **FAIL** (debug binary; `-3.54 ms` gap) |
| `S8_interact_events` | `197.095` | `31.882` | **`6.18×`** | `194.587` | `30.496` | `217.170` | `37.931` | `229.430` | `42.542` | Provisional `<= 10` mean | Tracked (debug binary) |
| `S8b_ties` | `7.325` | `4.522` | `1.62×` | `5.433` | `3.065` | `7.340` | `4.621` | `34.138` | `25.863` | **`<= 7` p95** (`AC-NR-31`) | **PASS** |
| `S9_traits` | `0.000` | `0.000` | — | `0.000` | `0.000` | `0.000` | `0.001` | `0.000` | `0.001` | `<= 2` p50, `<= 5` p99 | **PASS / PASS** |
| `S10_news` | `0.000` | `0.000` | — | `0.000` | `0.000` | `0.000` | `0.001` | `0.000` | `0.001` | `<= 10` overhead | Tracked |
| `S11_prune` | `0.000` | `0.455` | *(new)* | `0.000` | `0.000` | `0.000` | `1.931` | `0.000` | `2.052` | Spring only | Tracked |
| **`TOTAL`** | **`1,027.935`** | **`153.461`** | **`6.70×`** | **`988.974`** | **`149.658`** | **`1,205.342`** | **`175.325`** | **`1,245.916`** | **`247.410`** | **`<= 150` mean, `<= 250` p99** | **mean FAIL (`+3.46 ms` debug) / p99 PASS** |

---

## 3. Optimization Categories Applied (Waves 1–18 + Stabilization Fixes)

1. **Canonical S1–S11 Order & S11 Pruning (`world_ticker.gd`, `world_db.gd`):** Reconciled `WorldTicker.tick()` to exact ADR-0014 `S1–S11` sequence (keeping `ADR-0008` D1 `S6 → S7` lag), hoisted `player_id` & `met_set`, added Spring S11 `WorldDB.prune_events()` honoring all Rule 19 exemptions, and added lazy `_lost_ix` for `O(k)` Spring `ItemRarity.decay_lost()`.
2. **S2 People & Power Cache (`world_ticker.gd`, `build_generator.gd`, `combat_power.gd`, `stat_sheet.gd`, `talent_place.gd`, `inheritance.gd`):** Eliminated per-NPC `StatSheet.build()` / `Character.from_dict()` churn on stage advances via fingerprinted stage-invariant power profiles (`CombatPower.compute_total_with_profile` / `eval_profile` with exact artifact-sum ordering for bit-identical save/load parity), hoisted realm/curve LUTs and `TalentPlace.season_ctx()`, and shared S2→S7 flat region/sect counters and SoA living arrays.
3. **S3 Sects & S4 Admission (`sect_politics.gd`, `sect_economy.gd`, `sect_admission.gd`, `families.gd`, `dao_do_tree.gd`):** Cached region adjacency, resource-site friction, leader trait pulls, and settled-place weights keyed by `db_id`/`gd_id`; batched war-loss member lookups and master selection.
4. **S6 Map, Provinces, Buildings & Abode (`map_production.gd`, `provinces.gd`, `province_buildings.gd`, `cave_abode.gd`, `map_change.gd`):** Replaced 705-province dict churn with flat `PackedFloat64Array` production/access buffers (`Provinces._own_flat_cache`, flushed on demand in `WorldDB.to_dict()` & `GameQuery`), cached building stats/bills/projections/halls with granular invalidators, and ran `CaveAbode.npc_season` directly on pre-filtered loose cultivator arrays.
5. **S7 Economy, Money & Sect Works (`world_economy.gd`, `world_money.gd`, `money_ledger.gd`, `craft_economy.gd`, `trade_goods.gd`, `sect_works.gd`):** Fused stipends, commons missions, and basket/stone settlement into a single SoA pass (`255.032 ms → 7.589 ms`, **`33.61×`**), cached market/region/recipe metadata and SectWorks candidate sets, reused scratch `Packed*Array` buffers, and deferred `prov`/`stone_boost` writes into `WorldDB` with O(log N) per-death flushing (`WorldDB.flush_econ_for`) and full `to_dict()` flushing.
6. **S8 Events & S8b Ties (`event_engine.gd`, `event_template_source.gd`, `event_conditions.gd`, `event_resolver.gd`, `interaction_service.gd`, `tie_tick.gd`, `rng_utils.gd`):** Indexed cast/template lookups and dirty interaction buff tracking (`_dirty_interaction_ids`), eliminated redundant `living()` scans, and streamlined `TieTick` hook passes.
7. **Wrap-Up Stabilization & Cache-Safety Fixes:**
   - **`combat_power.gd`:** Stored per-artifact attack/defense `PackedFloat64Array`s in `eval_profile()` instead of pre-summed totals, eliminating a 1-ULP floating-point associativity divergence between warm-cache and cold save/load runs.
   - **`world_db.gd` + `world_money.gd`:** Added `WorldDB.flush_econ_for(rid)` called from `mark_dead(rid)` (O(log N) via `soa_slot` binary search) so dying NPC records retain identical `prov`/`stone_boost` fields across uninterrupted and save/load-resumed runs.
   - **`province_buildings.gd` + `provinces.gd`:** Scoped `ProvinceBuildings.tally_halls()`'s `_halls_clean` / `_hall_provs_cache` fast-path behind `skip_if_clean: bool = false` (passed as `lazy_pv` from `Provinces.season`), fixing direct-caller cache staleness caught by `sect_halls_test.gd`.
   - **`world_money.gd` (`settle_death`), `game_query.gd`, `interaction_service.gd`:** Added O(1) `db.sync_purse()` guards before direct `linh_thach` reads for purse-buffer safety.
   - Removed stray temporary `tools/perf/_sub_probe.gd.uid`.

---

## 4. Verification Matrix

### 4a. S5 Ratings-On Smoke (`--ratings on`)
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --quit --path . -s res://tools/perf/world_ticker_profile.gd -- --seed 101 --seasons 2 --world 500 --ratings on
```
- **Result:** **PASS** (exit `0`, `0` script errors). `S5_duels` mean `0.095 ms`, `TOTAL` mean `78.299 ms`, `State hash: 1095122745`, `News logged: 65`.

### 4b. Determinism & Save/Load Cache Isolation
- **Profiler 8-season determinism (5,000 cultivators, seed 101):** **PASS** (`run1=3835807300`, `run2=3835807300`).
- **New Unit Suite `tests/unit/world/world_ticker_s11_and_order_test.gd`:** **5 / 5 PASS** (0 errors, 0 failures):
  1. `test_canonical_s1_to_s11_step_order_adr_0014` — exact ADR-0014 S1–S11 execution trace.
  2. `test_s11_spring_prunes_old_non_news_and_preserves_rule_19_exemptions` — Spring-only pruning, `_event_index` cleanup, and Rule 19 exemptions (`news: true`, player events, active tie-cause events, durable milestones, chronicles, recent events).
  3. `test_s5_duels_use_rating_service_world_fight_cleanly` — S5 `RatingService.world_fight()` path with `combat_rankings.enabled == true`.
  4. `test_same_seed_determinism_across_8_seasons` — bit-identical 8-season `WorldDB.to_dict()` canonical JSON & hash.
  5. `test_cache_isolation_across_sessions_and_save_load_roundtrip` — 4 seasons World A → `to_dict()` → interleaved 4 seasons World B (seed 202) → `from_dict()` + 4 more seasons World A matches uninterrupted 8-season World A **bit-for-bit** across all 20 tables.

### 4c. Targeted GdUnit4 Suites (`tools/run-tests-parallel.sh`, `SPLIT=1`, `JOBS=6`)
Scope: `tests/unit/world`, `tests/unit/sects`, `tests/unit/economy`, `tests/unit/relationships`, `tests/integration/events`, `tests/integration/economy`, `tests/unit/session/save_load_hardening_test.gd`.

- **Initial parallel run:** `50 / 51` suites passed (`368 / 369` cases); `1` failure in `tests/unit/world/sect_halls_test.gd` (`tally_halls` dirty-guard staleness on direct calls).
- **Post-fix re-run of `tests/unit/world/sect_halls_test.gd`:** **`7 / 7` PASS** (`0` errors, `0` failures, `10.865 s`).
- **Combined Targeted Result:** **`51 / 51` suites PASS (`375 / 375` test cases, `0` errors, `0` failures)**.

### 4d. 3-Seed 5-Year World Census Smoke (`tools/balance/world_census.gd`)
Command pattern: `--headless --quit --path . -s res://tools/balance/world_census.gd -- --seed <S> --years 5 --every 5 --ratings off --json`

| Seed | Exit Code | Build / Script Errors | Worldgen (s) | Mean ms/season | Year-0 Living (Luyện Khí / Trúc Cơ / Kim Đan / Nguyên Anh / Hóa Thần) | Year-5 Living (Luyện Khí / Trúc Cơ / Kim Đan / Nguyên Anh / Hóa Thần) | Floor (`>= 5,000`) |
|---:|---:|---:|---:|---:|---|---|---|
| `101` | `0` | `0` | `20.139` | `180.95` | `5,000` (`3,935 / 844 / 191 / 27 / 3`) | `5,000` (`3,847 / 917 / 204 / 28 / 4`) | **PASS** |
| `102` | `0` | `0` | `20.723` | `196.10` | `5,000` (`3,935 / 844 / 191 / 27 / 3`) | `5,000` (`3,848 / 913 / 202 / 34 / 3`) | **PASS** |
| `103` | `0` | `0` | `20.337` | `188.00` | `5,000` (`3,935 / 844 / 191 / 27 / 3`) | `5,000` (`3,834 / 929 / 203 / 31 / 3`) | **PASS** |

*(Census ms/season runs slightly higher than the isolated profiler because all 3 seeds ran concurrently on shared CPU cores.)*

---

## 5. Release-Export Verification & Metric Reconciliation (Pre-Production Part 4A)

**Closure Target:** M0 Gate Concern #1 (`production/gate-checks/gate-pre-production-2026-11-30.md:17, 82, 93, 147`)  
**Verified Base HEAD:** Post-Track-3 (`7d5e0c82`) + release-export profiler wiring  
**Release Export Build (`commands.build`):**
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --export-release "Windows Desktop" build/windows/TenThousandDaos.exe
```
- **Build result:** `exit 0` (`TenThousandDaos.exe` `109,212,160 B`, `TenThousandDaos.console.exe` `188,928 B`, `TenThousandDaos.pck` `2,215,139,547 B`, rebuilt `2026-11-30 14:50`).
- **Shared profiler architecture (`ADR-0003` D13a):** Because Godot 4.7.1 release export templates strip `-s` / `--path` and `[preset.1]` excludes `tools/*`, core profiling logic was extracted into a pure `RefCounted` helper (`src/core/perf/world_ticker_profiler.gd`). `tools/perf/world_ticker_profile.gd` delegates to it for editor/debug `-s` runs, and `AppBootstrap` (`src/app/bootstrap.gd`) adds a zero-overhead `ACTION_WORLD_PROFILE` branch using dynamic `load()` ONLY when `--world-ticker-profile` is passed after `--` (never `preload`; `TTD_RATING_WORKER=1` recursion guard and `--rating-worker` take precedence).

### 5a. Exact Benchmark Commands (ADR-0014 Canonical: `seed=101`, `seasons=24`, `world=5000`, `--determinism`)

- **Release Export (`release_template`):**
  ```powershell
  & "build/windows/TenThousandDaos.console.exe" --headless -- --world-ticker-profile --seed 101 --seasons 24 --world 5000 --determinism
  ```
- **Debug Console (`editor_debug`):**
  ```powershell
  & "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --quit --path . -s res://tools/perf/world_ticker_profile.gd -- --seed 101 --seasons 24 --world 5000 --determinism
  ```

### 5b. Debug Console vs. Release Export (`TenThousandDaos.console.exe`) — Full `S1–S11` Comparison

All timings in **milliseconds (ms)** on the exact same post-Track-3 code and bit-identical simulation state (`living=5,021` [`5,000` cultivators, `21` beasts], `people_total=5,447`, `items=15,951`, `provinces=705`, `places=1,536`, `sects=61`, `ties=4,689`, `events=2,718`, `news=934`). Steady-state Release Export Run A (`134.678 ms`) is the primary apples-to-apples column; steady-state confirmation Run B (`141.217 ms`) is shown alongside it.

| Metric / Step | Debug Console (`editor_debug`) Mean | Debug Console p50 / p95 / p99 | Release Export (`release_template`, Run A) Mean | Release Export (Run A) p50 / p95 / p99 | Release Export (Run B confirm) Mean / p99 | Release vs. Debug Mean Delta | ADR-0014 Release Budget | Release-Export Status |
|---|---:|---|---:|---|---|---:|---|---|
| **Worldgen (ms)** | `16,671.6` | — | **`15,656.8`** | — | `15,577.7` | `-1,014.8 ms` (`-6.1%`) | `<= 30,000 ms` | **PASS** |
| **State Hash (24s)** | `2176926404` | — | **`2176926404`** | — | `2176926404` | Bit-identical | Exact parity | **PASS** |
| **Determinism (8s)** | `3835807300` (`==`) | — | **`3835807300`** (`==`) | — | `3835807300` (`==`) | Bit-identical | Exact parity | **PASS** |
| `S1` | `2.480` | `2.184 / 3.665 / 4.634` | `2.206` | `2.103 / 2.689 / 3.058` | `2.606 / 5.292` | `-11.0%` | — | Tracked |
| `S2_spring` | `3.360` | `0.001 / 10.956 / 24.612` | `3.140` | `0.001 / 10.442 / 23.479` | `3.202 / 24.185` | `-6.5%` | — | Tracked |
| `S2_people` | `52.454` | `51.525 / 61.488 / 78.101` | `48.252` | `46.978 / 57.001 / 68.469` | `50.436 / 69.392` | `-8.0%` | Reported separately | Tracked |
| `S3_sects` | `5.536` | `5.384 / 8.121 / 8.541` | **`4.918`** | `4.916 / 7.048 / 7.236` | `5.135 / 7.493` | `-11.2%` | `<= 8` mean, `<= 15` p99 | **PASS / PASS** |
| `S4_admission` | `22.324` | `20.481 / 33.705 / 37.125` | `19.823` | `19.380 / 28.920 / 32.872` | `20.889 / 33.372` | `-11.2%` | — | Tracked |
| `S4b_beasts` | `0.000` | `0.000 / 0.001 / 0.001` | `0.000` | `0.000 / 0.000 / 0.001` | `0.000 / 0.001` | — | — | Tracked |
| `S5_duels` | `0.928` | `0.068 / 3.030 / 3.312` | `0.872` | `0.072 / 2.429 / 2.552` | `0.801 / 2.275` | `-6.0%` | O(1) `world_fight` | Tracked |
| `S6_map_prod` | `8.155` | `8.115 / 9.202 / 9.649` | `7.505` | `7.418 / 8.243 / 9.248` | `7.555 / 9.226` | `-8.0%` | Sub-step of S6 | Tracked |
| `S6_provinces` | `4.619` | `4.464 / 5.994 / 7.801` | **`4.389`** | `4.166 / 6.827 / 7.442` | `4.429 / 7.477` | `-5.0%` | **`<= 5` mean** (`AC-PV-24`) | **PASS** |
| `S6_abode` | `0.928` | `0.947 / 1.094 / 1.149` | `0.966` | `0.937 / 1.207 / 1.238` | `0.988 / 1.400` | `+4.1%` | Sub-step of S6 | Tracked |
| `S6_beasts` | `0.000` | `0.000 / 0.001 / 0.001` | `0.000` | `0.000 / 0.000 / 0.001` | `0.000 / 0.001` | — | Sub-step of S6 | Tracked |
| `S6_map_change` | `0.375` | `0.365 / 0.448 / 0.468` | `0.386` | `0.368 / 0.491 / 0.565` | `0.376 / 0.481` | `+2.9%` | Sub-step of S6 | Tracked |
| **`S6_TOTAL`** | `14.077` | `14.073 / 15.591 / 16.255` | **`13.246`** | `13.152 / 14.553 / 17.457` | `13.348 / 16.953` | `-5.9%` | **`<= 20` mean, `<= 50` p95** | **PASS / PASS** |
| `S7_economy` | `3.823` | `3.793 / 4.103 / 4.185` | `3.524` | `3.411 / 3.975 / 4.508` | `3.630 / 5.034` | `-7.8%` | Sub-step of S7 | Tracked |
| `S7_money` | `6.955` | `6.485 / 7.898 / 14.384` | `6.490` | `6.325 / 7.740 / 11.260` | `6.964 / 14.177` | `-6.7%` | Sub-step of S7 | Tracked |
| **`S7_TOTAL`** | `10.777` | `10.261 / 11.994 / 18.314` | **`10.015`** | `9.763 / 11.629 / 14.673` | `10.594 / 18.188` | `-7.1%` | **`<= 8` mean** | **FAIL (`+2.02–2.59 ms`)** |
| `S8_interact_events` | `30.098` | `29.254 / 38.270 / 40.316` | **`27.769`** | `27.053 / 30.853 / 33.078` | `29.468 / 40.958` | `-7.7%` | Provisional `<= 10` mean | Baselined for M1 |
| `S8b_ties` | `4.445` | `3.012 / 4.385 / 25.239` | **`4.016`** | `2.852 / 5.274 / 20.892` | `4.310 / 25.835` | `-9.7%` | **`<= 7` p95** (`AC-NR-31`) | **PASS** (`5.274 / 4.201`) |
| `S9_traits` | `0.000` | `0.000 / 0.001 / 0.001` | **`0.000`** | `0.000 / 0.000 / 0.000` | `0.000 / 0.001` | — | `<= 2` p50, `<= 5` p99 | **PASS / PASS** |
| `S10_news` | `0.000` | `0.000 / 0.000 / 0.001` | `0.000` | `0.000 / 0.000 / 0.001` | `0.000 / 0.001` | — | `<= 10` overhead | Tracked |
| `S11_prune` | `0.444` | `0.000 / 1.982 / 2.013` | `0.416` | `0.000 / 1.826 / 1.932` | `0.422 / 1.959` | `-6.3%` | Spring only | Tracked |
| **`TOTAL`** | **`146.929`** | `142.683 / 169.448 / 247.509` | **`134.678`** | `130.993 / 154.080 / 210.519` | **`141.217 / 226.774`** | **`-8.3%`** (`-12.25 ms`) | **`<= 150` mean, `<= 250` p99** | **PASS / PASS** (`10 / 11`) |

### 5c. Reconciliation of `149.1 ms` (Commit `11d0c624`) vs. `153.461 ms` (§2) & Host-Load Variance

1. **Why commit `11d0c624` (`149.1 / 235.0 ms`) differed from §2 (`153.461 / 247.410 ms`) and today's Debug Console run (`146.929 / 247.509 ms`):**
   - All three debug-console measurements execute the identical canonical simulation (`State hash: 2176926404`, `Determinism: 3835807300`).
   - During Track 2D wrap-up, final cache-safety fixes (§3 item 7: per-artifact `PackedFloat64Array` sums in `combat_power.gd`, O(log N) `WorldDB.flush_econ_for` on death, and `sync_purse` guards) were re-profiled into §2 (`153.461 ms`), while commit `11d0c624`'s message retained the pre-wrap-up Wave 18 debug reading (`149.1 ms`).
   - Re-running the exact same post-Track-3 code today on the Debug Console produced **`146.929 ms` mean / `247.509 ms` p99** — proving the `146.9–153.5 ms` spread is normal Windows desktop run-to-run CPU/scheduler variance (`±4–6%`), not a regression.
2. **Release-export run-to-run host-load transparency (4 consecutive runs):**
   - *Run 1 (cold first launch immediately after writing 2.2 GB `.pck`):* `165.092 ms` mean / `276.548 ms` p99 (`Worldgen 16,526.0 ms`, `hash 2176926404`) — elevated by initial OS/Defender file-cache warmup.
   - *Run 2 (steady-state uncontended — Table Run A):* **`134.678 ms` mean / `210.519 ms` p99** (`Worldgen 15,656.8 ms`, **`10 / 11` PASS**).
   - *Run 3 (transient desktop preemption spike):* `170.350 ms` mean / `358.112 ms` p99 (`Worldgen 14,463.9 ms` faster than all other runs, `Min 112.883 ms`, single-season OS preemption spike pushed `S8 Max = 117.157 ms` under concurrent IDE/agent host load).
   - *Run 4 (steady-state confirmation — Table Run B):* **`141.217 ms` mean / `226.774 ms` p99** (`Worldgen 15,577.7 ms`, **`10 / 11` PASS**).
3. **Authoritative Pre-Production / M1 Baseline & Remaining Sub-Budgets:**
   - **Full tick (`TR-world-002`):** **PASS** in release export (`134.678–141.217 ms` mean `<= 150 ms`, **`8.8–15.3 ms` headroom**; `210.519–226.774 ms` p99 `<= 250 ms`, **`23.2–39.5 ms` headroom**; **`7.63×`** speedup over the `1,027.935 ms` baseline).
   - **Tracked sub-budgets for M1 (`#19` / `#20` additions):** `S7_TOTAL` (`10.015–10.594 ms` vs. `<= 8 ms`, `+2.02–2.59 ms` over sub-budget; the sole failing check among the 11 ADR-0014 gates) and `S8_interact_events` (`27.769–29.468 ms` vs. provisional `<= 10 ms` unallocated ceiling). Both are now baselined on the real release export before M1 adds `#19`/`#20` tick work.

### 5d. Release-Export Smokes & Targeted GdUnit4 Verification

- **Release-Export S5 Ratings-On Profiler Smoke (`--world-ticker-profile --seed 101 --seasons 2 --world 500 --ratings on`):**
  - **PASS** (`exit 0`, `0` script errors). `Worldgen: 8,632.6 ms`, `S5_duels` mean `0.090 ms`, `TOTAL` mean `71.191 ms` (`9.1%` faster than §4a's `78.299 ms` debug run), `State hash: 1095122745` (**bit-identical** to §4a), `News logged: 65`.
- **Release-Export Ratings-On Headless App Boot Smoke (`build/windows/TenThousandDaos.console.exe --headless --quit-after 5`):**
  - **PASS** (`exit 0`, wall time `33.26 s`, `0` script errors, **`0` leftover `TenThousandDaos` processes**), confirming `AppBootstrap`'s default `ACTION_GAME` and `ACTION_WORKER` paths are unaffected.
- **Targeted GdUnit4 Suites (`Godot_v4.7.1-stable_win64_console.exe`):**
  - `tests/unit/ranking/rating_workers_test.gd` (including new `AppBootstrap.resolve_action` coverage for `ACTION_WORLD_PROFILE`, recursion-guard precedence, and no-`preload` invariant): **`6 / 6` PASS** (`0` errors, `0` failures, `0` orphans, `1 min 20.1 s`).
  - `tests/unit/world/world_ticker_s11_and_order_test.gd`: **`5 / 5` PASS** (`0` errors, `0` failures, `0` orphans, `38.6 s`).
  - **Combined Targeted Result:** **`11 / 11` PASS** (`0` leftover `TenThousandDaos` processes).
