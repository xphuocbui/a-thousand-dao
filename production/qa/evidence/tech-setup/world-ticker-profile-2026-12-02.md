# WorldTicker Release-Export & Tier 2 Benchmark Report — 2026-12-02

**Baseline Commit:** `main` @ `f9cbf9aac`  
**Contract:** `docs/architecture/adr-0014-world-scale-and-simulation-budget.md` (`TR-world-001`..`004`, `TR-items-001`, `TR-sim-001`)  
**Export Target:** Windows `release_template` (`build/windows/TenThousandDaos.console.exe` with `world_core.windows.template_release.x86_64.dll` `0.78 MiB` & `fight_core` `1.78 MiB`) + `editor_debug` (`Godot_v4.7.1-stable_win64_console.exe`)

> **Summary Verdict:** **PASS** on all primary `ADR-0014` full-tick, worldgen, century-bulk, scaling, save-size, and determinism gates in both Windows release export (`release_template`) and `editor_debug`. Post-P1-tuning release export with `ratings=on` achieves **`3,282.9 ms` (`3.28 s`)** worldgen and **`66.182 ms` mean / `187.349 ms` p99** per season (`<= 150 ms` mean / `<= 250 ms` p99). Pre-P1-tuning release export with `ratings=off` also passes (`106.658 ms` mean / `236.051 ms` p99).

---

## 1. Release-Export Benchmark Summary (`TenThousandDaos.console.exe`)

Canonical configuration: `seed=101`, `seasons=24`, `world=5000` cultivators, `--determinism`.

| Metric | Post-P1 Release (`ratings=on`) | Pre-P1 Release (`ratings=off`) | Budget (`ADR-0014`) | Status |
|---|---:|---:|---|---|
| **Worldgen** | **`3,282.9 ms` (`3.28 s`)** | `3,441.6 ms` (`3.44 s`) | `<= 30,000 ms` | **PASS** |
| **`TOTAL` Mean** | **`66.182 ms`** | `106.658 ms` | `<= 150 ms` (`TOTAL_mean_le_150`) | **PASS** |
| **`TOTAL` p50** | `58.776 ms` | `98.286 ms` | — | Tracked |
| **`TOTAL` p95** | `75.722 ms` | — | — | Tracked |
| **`TOTAL` p99** | **`187.349 ms`** | `236.051 ms` | `<= 250 ms` (`TOTAL_p99_le_250`) | **PASS** |
| **`TOTAL` Max** | `220.443 ms` | — | — | Tracked |
| **Determinism (8s)** | **PASS (`2322710037 == 2322710037`)** | **PASS (`3322751624`)** | Bit-identical | **PASS** |
| **State Hash (24s)** | `439875586` | — | Deterministic | **PASS** |

---

## 2. Post-P1 Release Export Per-Step Profile (`ratings=on`, 24s, 5k, seed 101)

All step timings in **milliseconds (ms)** on `TenThousandDaos.console.exe` (`release_template`):

| Step | Mean (ms) | Notes / Budget Context |
|---|---:|---|
| `S1` | `1.239` | — |
| `S2_spring` | `3.102` | — |
| `S2_people` | `16.485` | Native `world_core` People Sim SoA + hybrid `StatSheet`/`CombatPower` |
| `S3` | `3.423` | `<= 8 ms` mean (**PASS**) |
| `S4` | `7.873` | — |
| `S5` | `0.604` | `ratings=on` C++17 `fight_core` world duels |
| **`S6_TOTAL`** | **`4.563`** | `<= 20 ms` mean (**PASS**) |
| `S7_economy` | `2.604` | Sub-step of S7 |
| `S7_money` | `14.331` | Sub-step of S7 (includes M2 `MarketAuctions.season()`) |
| **`S7_TOTAL`** | **`16.935`** | Exceeds legacy `<= 8 ms` pre-M2 target (see §4) |
| `S8_interact_events` | `8.309` | Under `<= 10 ms` provisional ceiling |
| `S8b_ties` | `3.012` | — |
| `S11_prune` | `0.634` | Spring event compaction |
| **`TOTAL`** | **`66.182`** | `p50=58.776`, `p95=75.722`, `p99=187.349`, `max=220.443` (**PASS**) |

---

## 3. 400-Season Century Bulk, Scaling & Save Footprint (`editor_debug`)

| Check | Result | Target / Budget | Status |
|---|---|---|---|
| **400-Season Century (`editor_debug`, `ratings=on`)** | **`31.589 s`** (`78.973 ms` mean / `147.235 ms` p99) | `<= 60 s` | **PASS** |
| **Money Conservation (`AC-LW-16`)** | `max |gap| = 6.76e-7` | `< 1e-6` | **PASS** |
| **S11 Pruning & Reference Integrity** | `2,757` S11 stubs, `0` broken refs | `0` broken refs | **PASS** |
| **WorldDB Scaling (`AC-WD-17`)** | `0.82x–1.23x` | `< 2.5x` | **PASS** |
| **5,000-Cultivator Save Size** | **`21.21 MiB`** | `<= 25 MiB` | **PASS** |

---

## 4. Sub-Budget Note (`S7_TOTAL`)

`S7_TOTAL` measures **`16.94 ms`** (`16.935 ms`: `S7_economy 2.604 ms` + `S7_money 14.331 ms`) against the legacy **`8 ms`** pre-M2 target. This delta is expected and transparent: M2 introduced `MarketAuctions.season()` auction processing inside `S7_money`, which was not present when the legacy pre-M2 `8 ms` sub-budget was drafted. Full-tick simulation remains well inside `ADR-0014` budgets at **`66.182 ms` mean** (`> 83 ms` headroom below `150 ms`) and **`187.349 ms` p99** (`> 62 ms` headroom below `250 ms`).
