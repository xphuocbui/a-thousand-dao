# Performance Benchmarks & Investigation Probes

This directory separates **active ADR benchmarks and standing performance scripts** from **archived one-off investigation probes**. None of these scripts are GdUnit4 suites; they are standalone `SceneTree` or `Node` runners invoked directly via Godot CLI or export presets.

## Active Benchmarks & Standing Performance Scripts

### `combat/`
- `combat_bench.gd` / `combat_bench.tscn` — ADR-0001 GDScript fight engine timing spike (p50/p95/max vs 50 ms budget) and export-build dispatcher.
- `rating_spike.gd` — ADR-0003 `WorkerThreadPool` rating fights verification spike (`--rating-spike`).
- `ratings_world_run.gd` — ADR-0003 measured world run for Power Rankings (`AC-PR-51`, `AC-PR-54`, `AC-PR-55`; `--ratings-world`).

### `dao_do/`
- `allocator_perf.gd` — `AC-KMD-54` NPC Đạo Đồ allocator computational budget benchmark.
- `worldgen_perf.gd` — `AC-KMD-54` world generation Đạo Đồ allocation benchmark.

### `world/`
- `century_bulk_bench.gd` — ADR-0014 century bulk benchmark (`AC-LW-40`, `AC-LW-26`, `AC-LW-16`, `AC-LW-27`, `AC-LW-37..39`).
- `world_db_scale_bloat_bench.gd` — ADR-0014 / `AC-WD-17` standalone `WorldDB` 10× scale & `D=45,000` dead-record bloat benchmark.
- `tie_cost_bench.gd` — `AC-NR-31` NPC Relationships S8b + hook pass export benchmark (`--tie-cost`).
- `tie_cost_probe.gd` — Standing profile for NPC Relationships S8b (`TieTick.run`) and hook pass cost.
- `tick_profile_probe.gd` — Standing season tick breakdown profiler by step.
- `money_profile_probe.gd` — Standing `WorldMoney.season` sub-step profiler.
- `worldbuild_probe.gd` — Standing `WorldBuilder` continent generation timing & count probe.
- `gate_odds_probe.gd` — Retained at `world/gate_odds_probe.gd` because `tests/integration/world/progression_edges_npc_fate_test.gd` statically audits it by literal path for 3-arg `ProgressionEdges.npc_step_chance(rec, gd, db)` parity.

## Archived One-Off Investigation Probes (`probes/`)

Historical Nov-2026 calibration, balance, and diagnostic probes kept for reference:

- **`probes/combat/`** (3): `fight_rate_probe.gd`, `process_workers_probe.gd`, `scale_probe.gd`
- **`probes/dao_do/`** (4): `keystone_fight_probe.gd`, `npc_fight_length_probe.gd`, `npc_strength_probe.gd`, `tree_power_probe.gd`
- **`probes/world/`** (22): `age_shape_probe.gd`, `cast_power_probe.gd`, `census_cause_probe.gd`, `census_probe.gd`, `craft_plan_probe.gd`, `crafted_gap_probe.gd`, `economy_probe.gd`, `entry_age_probe.gd`, `herb_fit_probe.gd`, `home_rate_probe.gd`, `hook_parts_probe.gd`, `market_probe.gd`, `price_drift_probe.gd`, `rare_goods_probe.gd`, `refresh_cost_probe.gd`, `site_friction_probe.gd`, `stage_boost_probe.gd`, `tick_bloat_probe.gd`, `tick_growth_probe.gd`, `tie_world_probe.gd`, `travel_debug.gd`, `war_probe.gd`
