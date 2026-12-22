# `native/sim_cli/` — Standalone Godot-Free C++17 Full-World + FightCore Soak Engine

Standalone C++17 executable (`build/sim_cli/sim_cli.exe`) that loads a real Seed-11 Y1200 `WCS1` binary snapshot exported from Godot (`tools/qa/export_world_snap.gd`) and runs:

1. **Season-0 Bit-Exact Golden Parity Gate (`--verify-golden`)**: Executes all 7 `world_core` solver families (`geo`, `economy`, `people`, `money`, `misc`, `agency`, `dao_do_tree`) and all 3 `fight_core` batch engines (`pairs`, `mirrors`, `panels`) on the exact real Seed-11 Y1200 tables and verifies 100% bit-exact 64-bit FNV-1a parity against the embedded Godot native DLL reference digests.
2. **Full-Scale Multi-Seed Soak (`--seasons 800 --seeds 16 --threads 16 --ratings on|off`)**: Drives 800-season (200-year) kernel sweeps across 1..N seeds on 1..T threads with zero `godot-cpp` dependency, zero MinGW runtime DLL dependencies (`-static -static-libgcc -static-libstdc++`), and exact `1T == NT` deterministic digest verification.

## TU Isolation Architecture (`pcg32.hpp` Basename Clash Prevention)

`native/world_core/src/pcg32.hpp` (`namespace wc`) and `native/fight_core/src/pcg32.hpp` (`namespace fc`) share an identical basename and `#pragma once`. `sim_cli` keeps them strictly isolated in separate translation units with zero edits to either core:

| Translation Unit | Include Paths | Headers Included |
|---|---|---|
| `sim_types.hpp` | *(none)* | Pure C++17 STL only |
| `snap_reader.cpp` | *(none)* | `sim_types.hpp` + STL only |
| `main.cpp` | *(none)* | `sim_types.hpp` + STL only |
| `world_runner.cpp` | `-I../world_core/src` **ONLY** | `sim_types.hpp` + `wc::` solver headers |
| `fight_runner.cpp` | `-I../fight_core/src -I../fight_core/c_api` **ONLY** | `sim_types.hpp` + `fc::` headers + `mini_json.hpp` |

## Build & Run

Use the orchestrator script (handles cached compilation in `build/sim_cli/`, snapshot export, golden check, DLL dependency audit, and `--ratings off`/`on` 800-season benchmarks):

```powershell
python -I tools/qa/run_sim_cli.py --export --verify-golden --seasons 800 --seeds 16 --threads 16
python -I tools/qa/run_sim_cli.py --verify-golden --seasons 800 --seeds 16 --threads 16 --ratings-full-scale
python -I tools/qa/run_sim_cli.py --self-test
```

### Full-Scale Ratings Workload (`--ratings-full-scale`)

The exported `WCS1` snapshot carries a compact golden fight batch (`32` pairs, `8` mirrors, `5` panel jobs) to keep `--verify-golden` fast and bit-exact (`20/20` Season-0 parity). To match production rating stride volume without bumping the `WCS1` binary format:

- `--ratings-full-scale` deterministically prebuilds separate `stride_pair_*` / `stride_mir_*` job vectors over all `cast_ptrs` (`5,200` pairs + `800` mirrors = **`6,000` fights/stride**, or **`1,200,000` pair+mirror fights per 200-year seed** at default `--ratings-stride 4`), pairing fighters within the same realm bucket whenever a realm has `>= 2` cast profiles.
- `--ratings-pairs <N>` and `--ratings-mirrors <M>` override the pair/mirror stride counts individually (non-negative integers).
- Golden `shared.pair_*` / `shared.mir_*` arrays remain completely untouched so `--verify-golden` stays 100% bit-exact (`20/20`).

### Fail-Closed Negative Self-Test (`--self-test`)

`python -I tools/qa/run_sim_cli.py --self-test` mutates temporary copies of the `WCS1` snapshot (recomputing header `payload_fnv64` for checks 4–9 so each actually reaches its target parser guard) and verifies all 9 fail-closed checks exit non-zero with the expected `stderr` diagnostic: bad magic `"BAD!"`, unsupported version `99`, payload bitflip checksum mismatch, truncated EOF, unknown section tag `0xFF`, trailing unparsed bytes, missing required world section, stripped `FIGHT_JSON (0x08)` on `--verify-golden --no-soak`, and non-integer float `knobs.warm_step: 1.9`.

Manual build flags (determinism-safe per `D-OPT-05`; never `-ffast-math`):

```text
-std=c++17 -fno-exceptions -ffp-contract=off -O3 -pthread -Wall -Wextra -Werror
Link (Windows): -static -static-libgcc -static-libstdc++
```

## Parity Honesty Gate (`D-OPT-06`)

- **What `sim_cli` proves bit-exact (Season-0 ONLY via `--verify-golden`):** Exactly **20/20** Season-0 golden digest checks (`17` `world_core` digests across `16` C++17 `wc::` solver kernels + `3` `fight_core` batch kernels, plus `1T == MT` parity on `fight_core`) on real Seed-11 Y1200 continent scale (`5,000` living NPCs, `~1,536` places, `705` provinces, `~61` sects, `5 × 673` ladder rungs, real compiled cast profiles):
  - **`world_core` (17 golden digest checks across 7 solver families):**
    1. `geo.events` — `wc::solve_roll_province_events`
    2. `geo.map_production` — `wc::solve_map_production`
    3. `geo.provinces_season` — `wc::solve_provinces_season`
    4. `economy.markets` — `wc::solve_economy_markets`
    5. `people.talent_place` — `wc::solve_recompute_talent_place`
    6. `people.s2_batch` — `wc::solve_s2_people_batch` (updated SoA arrays + sparse event lists)
    7. `people.rng_state_out` — `wc::solve_s2_people_batch` (PCG32 `out_rng_state` handoff)
    8. `money.npcs` — `wc::solve_money_npcs`
    9. `money.mission_payouts` — `wc::solve_mission_payouts_and_sum`
    10. `misc.sect_attitudes` — `wc::solve_sect_attitudes`
    11. `misc.cave_abode` — `wc::solve_cave_abode`
    12. `agency.travel_matrix` — `wc::solve_build_travel_cost_matrix`
    13. `agency.travel_step` — `wc::solve_step_travelers_batch`
    14. `agency.eval_due` — `wc::solve_agency_eval_due_batch`
    15. `agency.coloc_shortlist` — `wc::solve_agency_coloc_shortlists`
    16. `dao_do_tree.path_to` — `wc::solve_path_to`
    17. `dao_do_tree.plain_mods` — `wc::solve_sum_plain_mods`
  - **`fight_core` (3 batch kernels, verified both `1T` vs Godot and `MT == 1T`):**
    18. `fight_core.pairs` — `fc::run_pairs_batch`
    19. `fight_core.mirrors` — `fc::run_mirrors_batch`
    20. `fight_core.panels` — `fc::run_panels_batch`
- **Scope of the 800-season multi-seed run:** Bit-exact parity against Godot is verified for **Season-0 only** (`--verify-golden`). The 800-season multi-seed soak verifies **`1T == NT` multi-thread determinism** (bit-exact `world_digest`, `fight_digest`, and `combined_digest` match between 1-thread and N-thread runs across all seeds) and kernel throughput on the real Seed-11 Y1200 topology.
- **What it does NOT cover or replace:**
  - Additional `world_core` helpers not invoked by `sim_cli` (`solve_trade_compose` standalone, `solve_sum_living_purses`, `solve_step_active_travelers`, `solve_agency_filter_due_batch`, `solve_agency_score_and_plan_batch`).
  - `fight_core` stride timing (including `--ratings-full-scale`) measures **C++ combat execution ONLY** — it does **NOT** include GDScript `compile_ms`, `plan_ms`, `refresh_ms`, or `upsert_ms`.
  - Godot's GDScript `WorldTicker.tick()` glue between native kernel calls (`WorldEconomy._flows()`, auctions, scripted/evergreen/cast-life events, ties, duels, news, pruning, and `agency_resolve_coloc_chunk`). All throughput numbers are reported explicitly as **C++17 Full-World Kernel + FightCore Soak**.
