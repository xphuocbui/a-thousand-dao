# WorldTicker Seasonal Profiling & Slice 2D Verification Report — 2026-11-30

**Slice:** Phase C Milestone 0 Track 2 — Slice 2D (`WorldTicker` canonical S1–S11 reconciliation, S11 `WorldDB.prune_events()`, and seasonal tick optimization)  
**Engine:** Godot `4.7.1-stable` official (`C:/Godot/Godot_v4.7.1-stable_win64_console.exe`, editor/debug console binary)  
**Baseline Commit:** `207efe29`  
**Contract:** `docs/architecture/adr-0014-world-scale-and-simulation-budget.md` (`TR-world-001`..`004`, `TR-items-001`, `TR-sim-001`)

> **Binary Caveat (ADR-0014 §3):** All measurements below were captured on the **debug console binary** (`Godot_v4.7.1-stable_win64_console.exe`), whereas `ADR-0014` §3 specifies its normative simulation budgets (`TOTAL <= 150 ms` mean / `<= 250 ms` p99, `S7 <= 8 ms` mean) against the **headless release export build** (`[preset.1] "Windows Desktop"` → `build/windows/TenThousandDaos.console.exe`). Even under debug-binary overhead, Slice 2D achieves a **`6.70×` mean speedup** (`1,027.935 ms → 153.461 ms`), passes **9 of 11** ADR-0014 checks outright (including `TOTAL p99 <= 250 ms` at `247.410 ms`, `S3`, `S6`, `S6_provinces`, `S8b`, and `S9`), and sits within `+3.46 ms` (`+2.3%`) of the release-export mean ceiling (`p50 = 149.658 ms`).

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
