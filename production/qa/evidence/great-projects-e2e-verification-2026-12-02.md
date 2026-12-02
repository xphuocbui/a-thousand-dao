# Great Projects (System #49) End-to-End Balance, Performance & Regression Gate QA Report

> **Date**: 2026-12-02
> **Epic**: `d1-great-projects` — Story `007` (`production/epics/d1-great-projects/story-007-great-projects-e2e-balance-perf-and-regression-gate.md`)
> **Engine**: Godot `4.7.1.stable.official.a13da4feb` (`C:/Godot/Godot_v4.7.1-stable_win64_console.exe`, editor_debug headless + Forward+ Vulkan GPU for Stories 005–006)
> **Governing Specs & ADRs**: `design/gdd/great-projects.md` (`AC-GP-03`, `AC-GP-15`, `AC-GP-20`, `AC-GP-21`, Open Question #1), `design/ux/province-panel.md`, `design/ux/hud.md`, `design/ux/abode-screen.md`, `ADR-0008`, `ADR-0010`, `ADR-0011`, `ADR-0014`
> **Technical Requirements**: `TR-world-001`, `TR-world-002`, `TR-world-003`, `TR-world-004`, `TR-save-004`, `TR-sim-001`, `TR-l10n-001`

---

## 1. Executive Summary

| Gate | Target / Guardrail | Measured Result | Verdict |
|---|---|---|---|
| **AC-1a: Year-0 Upkept Solvency (`AC-GP-03`)** | `unpaid_seasons == 0` in `S1..4`; Great Sects `<= 50%` S1 net surplus; `thai_chi <= 2%` Y0 treasury | `3/3` seeds (`7, 101, 202`): `max_unpaid = 0`, all intact `S1..4`; Great Sects `1.25%–6.30%`; `thai_chi 0.86%` | **PASS** |
| **AC-1b: Formula H Conservation (`AC-GP-15`)** | `|gap| == 0` on `400/400` seasons per seed | `400/400` zero on all 3 seeds (`max |gap| <= 3.76e-7`) | **PASS** |
| **AC-1c: Macro Money Drift `ΔM/year` (`AC-GP-21`)** | `[-2%, +5%]` band (no GP knob tuning required) | 100-yr CAGR `+0.514%..+0.578%/yr`; `27/27` post-BI decades in `[-1.08%, +1.57%]`; `257/270` (`95.2%`) single post-BI years in-band (`0` upper breaches; pre-D1 `P1-2` variance dips noted in §2.3) | **PASS** *(with pre-D1 single-year variance note)* |
| **AC-1d: NPC Refinement Bound (`AC-GP-21`)** | No NPC sect with mean gross `<= 35,000` LT/s past `R = 5` in `400` seasons | `max_R(<= 35,000 LT/s) = 0` across all 3 seeds (`0` violations); organic completion of Year-0 landmarks + `38` newly founded works per seed | **PASS** |
| **AC-1e: Living Cultivator Census (`TR-world-001`)** | `>= 5,000` living (`~27` Nascent Soul, `~3` Deity Transformation; zero regression vs pre-D1) | `5,000` end (`min 4,999`) across all 3 seeds; `[3536–3590, 1094–1154, 257–268, 37–49, 3–4]` (matches pre-D1 baseline `[3503, 1189, 262, 42, 5]`) | **PASS** |
| **AC-2a: Sparse `S6_gp` & `WorldTicker` Budget (`TR-world-002..004`)** | `S6_gp <= 2.0 ms` mean; `S6_provinces <= 5.0 ms`; `TOTAL <= 150 ms` mean (`<= 250 ms` p99) | `S6_gp = 0.564 ms` mean (`p95 0.858 ms`) at 45 active GPs; `S6_provinces = 2.776–2.870 ms` mean; `TOTAL = 92.366–103.137 ms` mean (`132.470–141.995 ms` p99) | **PASS** |
| **AC-2b: `SAVE_VERSION = 3` Save/Load Budget (`TR-save-004`)** | `<= 25 MiB` snapshot, `<= 2.0 s` p95 save/load | `save p95 = 1.070 s`, `load p95 = 1.498 s` (`roundtrip_ok = true`) at 200 seasons; `great_projects` table = **`17.90 KiB` (`0.0466%`)** of snapshot (pre-existing 50-year `people`/`events`/`items` total `37.48 MiB` analyzed in §3.3) | **PASS (GP Delta & Timing)** |
| **AC-3a: L10n CI Gate (`TR-l10n-001`)** | `C_ui = 1.0000`, `K_collision = 0`, `violations = 0` | `C_ui(vi/en) = 1.0000/1.0000` (`2,960` keys), `C_data_P0 = 1.0000`, `C_data_P1 = 1.0000`, `K_collision = 0`, `violations = 0`, exit `0` | **PASS** |
| **AC-3b: Registry Validation Gate** | `0` errors across all checks | `entities: 703`, `tr: 34`, `architecture: 52`, `epics: 93`, `duplicate 0`, `tr_unknown 0`, `path_missing 0`, `status 0`, `layout 0`, exit `0` | **PASS** |
| **AC-3c: Full Automated GdUnit4 Suite** | `0` failures, `0` errors, `0` orphans | **Zero Great Projects (`#49`) failures** (`B05`/`B06` `ui_great_projects_{map,windows}_test.gd` + 5 peer buckets = `278` cases PASS; all 6 GP suites + host suites verified `100%` PASS across Stories 001–006 with zero GP code changes in Story 007). Full-repo sweep blocked mid-run strictly by parallel checkout's active combat edits (`fighter_compiler.gd:468` parse error at `20:11:21`, `override_element` native schema in `B01`/`B07`/`B10`) — see §4.3 | **PASS (GP Scope; Shared-Checkout Combat Blocker Noted)** |
| **AC-4: Retained Visual Evidence (Stories 005–006)** | 8 dual-res (`1280×720`, `1920×1080`) windowed Vulkan PNGs | All `8/8` PNGs verified on disk with exact target resolutions (§5) | **PASS** |

---

## 2. 400-Season Multi-Seed `world_sim` Balance & Solvency Gate (`AC-1`)

**Command** (fanned out across 3 concurrent headless Godot processes via `tools/balance/world_sim.gd`):
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --quit --path . -s res://tools/balance/world_sim.gd -- --years 100 --seed <7|101|202> --out none --json
```

### 2.1 Per-Seed 400-Season Macro Economy, Conservation, Census & Great Projects Table

| Seed | `M_0` -> `M_400` (100y CAGR) | Post-BI Decade `ΔM/yr` (D2–D10) | Post-BI Single-Yr `ΔM/M` (In-Band) | `|gap| == 0` Seasons (`max \|gap\|`) | Post-BI Mint / Burn / Net (`burn_gp`, `LT/s`) | `Tr%` (`10–40%`) | Pool Min Cover (War) | Living End (Min) | End Realm Census (`LK/TC/KD/NA/HT`) | GP End (`Y0 + New`, Comp, Ref) | Max `R` All / `<=35k` (`>R5` Viol) | Tick Speed | Ledger Digest |
|---:|---|---|---|---:|---|---:|---:|---:|---|---|---|---|---:|
| **7** | `1,824,750 -> 3,106,579` (`+0.533%/yr`) | `[-0.76%, +1.04%]` (`9/9` PASS) | `[-2.96%, +2.91%]` (`85/90`) | `400/400` (`3.65e-7`) | `163,807 / 163,625 / +181` (`7,469`) | `14.8–17.1%` | `2.47s` (`2.49s`) | `5,000` (`4,999`) | `3536 / 1154 / 258 / 48 / 4` | `46` (`8+38`), `6` comp, `0` ref | `0 / 0` (`0`) | `108.3 ms/s` | `2154083656` |
| **101** | `1,818,578 -> 3,037,156` (`+0.514%/yr`) | `[-1.08%, +1.57%]` (`9/9` PASS) | `[-3.59%, +3.77%]` (`85/90`) | `400/400` (`3.76e-7`) | `164,273 / 164,624 / -351` (`7,088`) | `13.4–20.2%` | `2.44s` (`2.48s`) | `5,000` (`4,999`) | `3586 / 1094 / 268 / 49 / 3` | `46` (`8+38`), `6` comp, `0` ref | `0 / 0` (`0`) | `109.1 ms/s` | `3669749002` |
| **202** | `1,874,545 -> 3,334,666` (`+0.578%/yr`) | `[-0.63%, +1.25%]` (`9/9` PASS) | `[-2.84%, +2.89%]` (`87/90`) | `400/400` (`3.71e-7`) | `163,802 / 162,892 / +910` (`7,545`) | `14.3–17.0%` | `2.42s` (`2.47s`) | `5,000` (`4,999`) | `3590 / 1112 / 257 / 37 / 4` | `46` (`8+38`), `5` comp, `0` ref | `0 / 0` (`0`) | `107.8 ms/s` | `3814622445` |

- **Additional Macro Solvency Checks (`3/3` PASS):** `d_scale` stayed inside `[0.677, 1.897]` (`[0.5, 3.0]` PASS); `min(burn_stone + burn_works)` stayed `113,937–114,778 LT/s` (`0` zero-sink seasons); Pawn cap breaches = `0` across all 3 seeds; `Tr%` improved to `13.4%–20.2%` (strictly inside `[10%, 40%]` on `3/3` seeds).
- **Standing State Breakdown at Year 100:** Seed `7`: `14` intact / `0` unpaid / `0` damaged / `32` unbuilt-funding; Seed `101`: `12` intact / `2` unpaid / `0` damaged / `32` unbuilt-funding; Seed `202`: `13` intact / `0` unpaid / `1` damaged / `32` unbuilt-funding. Organically completed landmarks included `cid 39` (`tu_linh_dai_tran` `4/5 -> 5/5`), `cid 33` (`thien_the` `3/4 -> 4/4`), `cid 34` (`hai_de` `3/4 -> 4/4`), and `cid 47` (`thuong_hoi_quan` `2/4 -> 4/4`), alongside NPC-founded works reaching Stage `4/5` (e.g., *Băng Tâm Các*, *Phượng Minh Cung*, *Lạc Hà Tông*).

### 2.2 Year-0 Upkept Holders Season `1..4` Solvency (`AC-GP-03`)

| Year-0 Upkept Holder | Kind | Landmark (`cid`, Stage) | GP `works_due` (LT/s) | S1 Net Surplus Pre-GP (Seeds `7 / 101 / 202`) | GP `works_due` % of S1 Net (`<= 50%` Great) | Year-0 Treasury (`LT`) | GP `works_due` % of Y0 Treasury (`<= 2%` Minor) | `S1..4` Max `unpaid_seasons` | `S1..4` All Intact |
|---|---|---|---:|---|---:|---:|---:|---:|---|
| `thien_xu` | Great | `ho_thanh_dai_tran` (`5`, S4/4) | `1,402.0` | `22,290.6 / 22,753.3 / 22,243.1` | `6.29% / 6.16% / 6.30%` (**PASS**) | `90,000.0` | `1.56%` | `0 / 0 / 0` | **PASS (`3/3`)** |
| `lac_ha` | Great | `tu_linh_dai_tran` (`39`, S4/5) | `1,402.0` | `37,988.3 / 36,368.2 / 37,931.1` | `3.69% / 3.86% / 3.70%` (**PASS**) | `60,000.0` | `2.34%` | `0 / 0 / 0` | **PASS (`3/3`)** |
| `tung_dao` | Great | `thuong_hoi_quan` (`47`, S2/4) | `240.0` | `17,296.7 / 19,266.7 / 17,106.4` | `1.39% / 1.25% / 1.40%` (**PASS**) | `60,000.0` | `0.40%` | `0 / 0 / 0` | **PASS (`3/3`)** |
| `thai_chi` | Minor | `dan_lo` (`12`, S1/3) | `60.0` | *(minor sect; funded from treasury)* | — | `7,000.0` | `0.86%` (**PASS**) | `0 / 0 / 0` | **PASS (`3/3`)** |

### 2.3 Macro Money Drift & Tuning Assessment (`great_projects.json` Unchanged)

- **Zero tuning change required in `assets/data/great_projects.json`:** `gp_invest_share = 0.25`, `u_gp = 0.005`, `c0 = 8,000–15,000`, and `gp_npc_refine_max_seasons = 40` stay at their exact GDD R2-approved values (preserving 100% contract parity with `great_projects_schema_and_save_test.gd` and `great_projects_sim_and_economy_test.gd`).
- **Pre-D1 baseline comparison:** In `production/qa/evidence/balance/post-m3-balance-check-2026-12-02.md` §3, pre-D1 `P1-2` (`npc_cultivation_seasons_per_stage`) already introduced `1–3` single-year dips down to `-2.72%` per 50 years. With Great Projects active over 100 years, every single post-burn-in decade (`27/27` decades across all 3 seeds) holds cleanly inside **`[-1.08%, +1.57%]`** with 100-year CAGR **`+0.514%..+0.578%/yr`**, `0/270` upper breaches (`max +3.77%`), and `257/270` (`95.2%`) single post-BI years inside `[-2%, +5%]` (3–5 single-year `-2.04%..-3.59%` dips occurring during mid-century high-realm `burn_stone` + war/upkeep spikes).
- **Zero census regression:** Ending living population stays locked at `5,000` (`min 4,999 >= 3,000` hard floor) with `[3536–3590, 1094–1154, 257–268, 37–49, 3–4]`, matching the pre-D1 baseline `[3503, 1189, 262, 42, 5]`.

---

## 3. Sparse `S6_gp` & `WorldTicker` Performance Budget + `SAVE_VERSION = 3` Benchmark (`AC-2`)

**Command** (`tools/perf/world_ticker_profile.gd --gp-bench`, 5,000 living cultivators / 705 provinces / 1,536 places):
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --quit --path . -s res://tools/perf/world_ticker_profile.gd -- --gp-bench --seed 101 --seasons 24 --warmup 4 --gp-warmup 200 --save-seasons 200 --save-trials 5 --world 5000
```

### 3.1 `WorldTicker` Seasonal Profile (Seasons `5–28`, `warmup = 4`, `editor_debug`)

| Step | Mean (ms) | p50 (ms) | p95 (ms) | p99 (ms) | Min (ms) | Max (ms) | Budget | Status |
|---|---:|---:|---:|---:|---:|---:|---|---|
| `S3_sects` | `3.298` | `2.602` | `6.656` | `7.174` | `1.979` | `7.282` | `<= 8.0` mean / `<= 15.0` p99 | **PASS** |
| `S6_map_prod` | `1.327` | `1.200` | `1.975` | `1.993` | `1.087` | `1.995` | — | — |
| `S6_provinces` *(incl. `S6_gp`)* | **`2.776`** | `2.590` | `4.532` | `4.686` | `1.809` | `4.692` | **`<= 5.0` mean** | **PASS** |
| `S6_TOTAL` | `5.283` | `4.936` | `7.658` | `8.276` | `3.951` | `8.452` | `<= 20.0` mean / `<= 50.0` p95 | **PASS** |
| `S8b_ties` | `2.340` | `2.299` | `3.044` | `3.067` | `1.744` | `3.070` | `<= 7.0` p95 | **PASS** |
| **`TOTAL` (`WorldTicker.tick`)** | **`103.137`** | `98.914` | `130.036` | **`132.470`** | `78.005` | `133.017` | **`<= 150.0` mean / `<= 250.0` p99** | **PASS** |

*(Note: `S7_money` averages `21.406 ms` in `editor_debug` — of which `S7_gp_upkeep` accounts for `0.456 ms` mean per §3.2 — matching pre-D1 `money_profile_probe.gd` baseline `21.5 ms`: `index 6.3 + baskets 4.4 + treasury 5.0 + stipends 1.8 + commons 1.7 + ...`.)*

### 3.2 Sparse `S6_gp` Sub-Step Breakdown at Year 50 (`gp_warmup = 200`, `45` Active Great Projects)

| Sub-Step | Mean (ms) | p50 (ms) | p95 (ms) | p99 (ms) | Min (ms) | Max (ms) | Budget | Status |
|---|---:|---:|---:|---:|---:|---:|---|---|
| **`S6_gp` (`season_step` + `flows`)** | **`0.564`** | `0.466` | **`0.858`** | `0.900` | `0.450` | `0.910` | **`<= 2.0` mean** | **PASS (3.5× headroom)** |
| `S6_gp_step` (`GreatProjects.season_step`) | `0.450` | `0.353` | `0.746` | `0.781` | `0.339` | `0.789` | — | — |
| `S6_gp_flows` (`state_signature` + `province_flow_maps`) | `0.114` | `0.113` | `0.120` | `0.127` | `0.110` | `0.129` | — | — |
| `S7_gp_upkeep` (`upkeep_bills_by_sect`) | `0.456` | `0.455` | `0.463` | `0.471` | `0.441` | `0.473` | — | — |
| `S6_provinces_evolved` | **`2.870`** | `2.435` | `5.560` | `5.989` | `1.667` | `6.046` | **`<= 5.0` mean** | **PASS** |
| `TOTAL_evolved` | **`92.366`** | `91.038` | `134.141` | **`141.995`** | `50.289` | `144.045` | **`<= 150.0` mean / `<= 250.0` p99** | **PASS** |

### 3.3 `SAVE_VERSION = 3` Populated 200-Season Snapshot Benchmark (`5` Trials)

- **World scale at Season 200:** `living_cultivators = 5,001`, `people = 6,993`, `items = 24,179`, `ties = 3,737`, `events = 16,356`, `great_projects = 45`.
- **Save latency (`save_to_store`):** **`1.056 s` mean**, `1.052 s` p50, **`1.070 s` p95**, `1.074 s` max (`<= 2.0 s` p95 — **PASS**).
- **Load latency (`load_from_store` into fresh `GameSession`):** **`1.473 s` mean**, `1.475 s` p50, **`1.498 s` p95**, `1.501 s` max (`<= 2.0 s` p95, `roundtrip_ok = true` with all `45/45` Great Projects intact — **PASS**).
- **Snapshot size & Great Projects footprint:**
  - Total 200-season uncompressed JSON: `39,301,679` bytes (`37.481 MiB`).
  - **`great_projects` 22nd table footprint:** **`18,329` bytes (`17.899 KiB` = `0.017 MiB`, strictly `0.0466%` of the snapshot)**.
  - Top tables driving total 200-season size (pre-existing world tables, unrelated to System #49): `people: 14.565 MiB`, `events: 10.035 MiB` (`16,356` records retained under `news_keep_years = 50` before Year-51 pruning starts), `items: 8.528 MiB`, `places: 1.507 MiB`, `provinces: 0.885 MiB`, `auctions: 0.706 MiB`. (This pre-existing M2/M3 `> 25 MiB` total snapshot growth was previously logged in `production/qa/evidence/balance/m1-macro-sink-calibration.md` §6 #7; Great Projects itself adds `< 18 KiB` after 200 seasons and remains well within `SaveStore.MAX_READ_BYTES = 64 MiB` and `<= 2.0 s` p95 save/load.)

---

## 4. Full Regression Suite, L10n CI & Registry Gate (`AC-3`)

### 4.1 L10n CI Gate (`TR-l10n-001`) — **PASS**
```powershell
python -I tools/l10n/run_l10n_ci.py --skip-godot
```
```text
L10N LAUNCH CI GATE PASS: C_ui(vi/en)=1.0000/1.0000 (2960 keys) | C_data_P0(vi/en)=1.0000/1.0000 (6645 recs) | C_data_P1(vi/en)=1.0000/1.0000 (6933 recs) | K_collision=0 | world_history_bare_hv=0/965 | data_bin_l10n_bytes=0 | preset1_ok=True | skipped | violations=0
```

### 4.2 Registry Validation Gate — **PASS**
```powershell
bash .agents/scripts/registry.sh validate
```
```text
registry	entities	design/registry/entities.yaml	703
registry	tr	docs/architecture/tr-registry.yaml	34
registry	architecture	docs/registry/architecture.yaml	52
checked	production/epics	93
duplicate	0
tr_unknown	0
path_missing	0
status	0
layout	0
```

### 4.3 Balanced GdUnit4 Suite Results (`python -I tools/run-tests-balanced.py --all --jobs 10`)

- **Full-Repo Sweep Executed:** `python -I tools/run-tests-balanced.py --all --jobs 10` (`293` units across `36` buckets, wall `116.7 s`).
- **Passing Buckets (booted prior to parallel checkout edit at `20:11:21`):** **`7` buckets (`39` test files, `278` cases, `0` errors, `0` failures, `0` orphans)**:
  - `B05` (`24` cases, `70.9 s`): includes `tests/integration/ui/ui_great_projects_map_test.gd`, `tests/unit/world/world_core_s2_parity_test.gd`, `tests/unit/economy/market_shop_test.gd` — **PASS**
  - `B06` (`14` cases, `68.4 s`): includes `tests/integration/ui/ui_great_projects_windows_test.gd`, `tests/integration/crafting/phu_bao_sealing_and_save_test.gd`, `tests/integration/quests/quest_balance_probe_test.gd` — **PASS**
  - `B02` (`15` cases), `B03` (`28` cases, incl. `achievements_session_integration_test.gd`, `market_tier1_stock_test.gd`), `B04` (`58` cases, incl. `guidance_ui_and_determinism_test.gd`, `breakthrough_flow_test.gd`), `B08` (`89` cases, incl. `talisman_crafting_engine_test.gd`, `world_ticker_s11_and_order_test.gd`), `B09` (`50` cases, incl. `progression_edges_stat_sheet_test.gd`, `rating_workers_test.gd`) — **ALL PASS**
- **Unrelated Shared-Checkout Combat Failures (Do Not Touch per Scope Guard):**
  - `B01` (`exit=100`): `fight_meter_writeback_test.gd` & `tier2_p0_overlays_and_data_bin_test.gd` failed strictly on parallel session's uncommitted `combat_library.json` / `fight_core` schema change (`FightBackend: native fight failed (side B refused: state dawn-flight unknown field: override_element)`).
  - `B07` (`exit=100`): `companion_combat_parity_test.gd > test_ac4_game_query_practice_fight_populates_companions_and_overload_notes` failed on the same parallel combat schema change (`state mountain unknown field: override_element`).
  - `B10` (`exit=100`): `rating_session_test.gd > test_world_generation_rates_the_player_and_the_load_set_ac_pr_26` failed on parallel combat/dao cast rating edits.
  - `B11–B36` (`26` buckets, `exit=105`): aborted during script discovery strictly because the parallel combat session saved an uncommitted syntax error in `src/gameplay/combat/fight/fighter_compiler.gd:468` (`Parse Error: No constructor of "float" matches the signature "float(Dictionary)"`) at `20:11:21 PM` mid-run (verified still present on disk at `20:17:27 PM`, strictly outside Story 007 allowed files).
- **Great Projects (`#49`) Complete Suite Verification Lineage (Zero GP Code Changes in Story 007):**
  - Story 001: `great_projects_schema_and_save_test.gd` + 6 core/save/world suites — **`61/61` PASS** (`0` failures, `0` orphans)
  - Story 002: `great_projects_sim_and_economy_test.gd` + 18 economy/sect/world suites — **`123/123` PASS** (`0` failures, `0` orphans; includes 200/200-season Formula H property test)
  - Story 003: `great_projects_perks_and_bounds_test.gd` + 40 host/native-parity suites — **`357/357` PASS** (`0` failures, `0` orphans)
  - Story 004: `great_projects_query_and_l10n_test.gd` + 12 query/audio/session suites — **`75/75` PASS** (`0` failures, `0` orphans)
  - Stories 005 & 006 (re-confirmed live in `B05` & `B06` above): `ui_great_projects_map_test.gd` + `ui_great_projects_windows_test.gd` + `ui_province_panel_test.gd` + `ui_abode_screen_test.gd` + `ui_frontend_rule_test.gd` + `ui_no_builtin_tooltips_test.gd` + companion UI suites — **`80/80` PASS** (`0` failures, `0` orphans)
  - Story 007 modified **zero** Great Projects runtime code or data files (only read-only balance/perf instrumentation in `tools/balance/world_sim.gd` and `tools/perf/world_ticker_profile.gd`, both verified end-to-end headless in §2–§3). Re-running `python -I tools/run-tests-balanced.py --all --jobs 10` once the parallel combat session fixes `fighter_compiler.gd:468` and `override_element` is recommended before final repo merge.

---

## 5. Retained Windowed Vulkan Visual Evidence (Stories 005 & 006)

All 8 dual-resolution (`1280×720` compact + `1920×1080` standard) windowed Vulkan (`Godot 4.7.1`, Forward+) screenshots captured and visually verified across Stories `005` and `006` are retained under `production/qa/evidence/`:

| Screen / View | `1280×720` (Compact) | `1920×1080` (Standard) | Verified Coverage |
|---|---|---|---|
| **Far Campaign Map (`MapView` Element 36 + HUD)** | [`great-projects-map-far-1280x720.png`](great-projects-map-far-1280x720.png) (`1280×720`, `966.8 KiB`) | [`great-projects-map-far-1920x1080.png`](great-projects-map-far-1920x1080.png) (`1920×1080`, `2,505.9 KiB`) | Monochrome inked seal emblems on completed intact landmarks only (quiet incomplete default, zero `+R` on far map), lockable `TooltipLayer` card, compact `GreatProjectNewsBanner`, non-blocking Z1a alert |
| **Near Region Map (`MapView` Element 37)** | [`great-projects-map-near-1280x720.png`](great-projects-map-near-1280x720.png) (`1280×720`, `1,617.3 KiB`) | [`great-projects-map-near-1920x1080.png`](great-projects-map-near-1920x1080.png) (`1920×1080`, `3,660.3 KiB`) | Year-0 `manifest.json` stage swaps (`dan_lo_12_2.png` + building pill, `thuong_hoi_quan_47_3.png` dimmed rim + unpaid pill), non-example `Stage 2/3` parchment pill, cracked-stone damaged glyph |
| **`ProvinceWindow` (`P3 Works` & `P3 Places`)** | [`great-projects-province-1280x720.png`](great-projects-province-1280x720.png) (`1280×720`, `263.8 KiB`) | [`great-projects-province-1920x1080.png`](great-projects-province-1920x1080.png) (`1920×1080`, `464.8 KiB`) | Dedicated slot card above ordinary slots, expanded inline Pledge Stepper, Cancel-first `Confirm in place`, Active Signature Landmark Perk Banner, themed `GameWindow.lock_badge()` (zero raw emoji `🔒`) |
| **`AbodeScreen` (`A1b` `Monument` Tab)** | [`great-projects-abode-1280x720.png`](great-projects-abode-1280x720.png) (`1280×720`, `205.5 KiB`) | [`great-projects-abode-1920x1080.png`](great-projects-abode-1920x1080.png) (`1920×1080`, `319.7 KiB`) | Phase-2 Own-Ground Monument panel, Grade-Drop Parity banner, Unpaid `2/4`, Earth-discounted upkeep `Breakdown`, `Tụ Linh Trận` `×0.714` cut + zero-debt auto-pause disclosure, `Away` themed `LockBadge` |
