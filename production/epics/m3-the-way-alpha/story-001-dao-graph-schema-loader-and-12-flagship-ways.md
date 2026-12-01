# Story 001: `#39` The Way Flat-Indexed `dao.json` Schema, `DaoWay` Graph Loader & 12 Flagship Ways

> **Epic**: The Way — Scoped Alpha Subset (Đạo)
> **Status**: Done
> **Layer**: Feature
> **Type**: Config/Data
> **Estimate**: M
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/dao.md` (Core Rules 1–5, 7, 8, 10, 12; Catalogue; Formulas D1; Tuning Knobs; `AC-DAO-01`, `AC-DAO-02`, `AC-DAO-03`, `AC-DAO-21`, `AC-DAO-22`, `AC-DAO-23`, `AC-DAO-26`, `AC-DAO-27`, `AC-DAO-28`)
**UX Spec**: `design/ux/dao-do-view.md` (`D1` Tab bar reservation; authored planar layout metadata)
**Requirement**: `TR-dao-001`, `TR-config-001`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0016: The Way 94-Way Graph Loader, Shared-Pool Persistence & Combat/UI Contract`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`, `ADR-0004: Đạo Đồ from the Drawn Map`
**ADR Decision Summary**: Establishes one flat-indexed top-level pure-JSON file `assets/data/dao.json` (`schema_version: 1`) using the exact 94-Way production schema, scoped to **12 flagship Ways** (`110–170` nodes each, `>= 6` open Ways) for Alpha, loaded exclusively through frozen `DataRegistry`/`GameData` (`gd.file("dao")`) with weak-cached `PackedInt32Array` adjacency indexes in `src/gameplay/dao/dao_way.gd` (`< 15 ms` load, `<= 4 MB` RAM at full 94-Way scale), and enforced by a Python + GdUnit4 linter covering every Formulas D1 / Locked Ruling A1 (`dao_node_cost = 2`, `dao_premium = 1.0`) invariant.
**ADR Version**: `ADR-0016`: `2026-12-02`; `ADR-0012`: `2026-11-29`; `ADR-0004`: `2026-11-19`

**Engine**: Godot 4.7.1 | **Risk**: LOW
**Engine Notes**: `DataRegistry.freeze()` performs recursive post-order `make_read_only()` and `DataRegistry.validate_json_value()` rejects any `TYPE_OBJECT` (`ADR-0012` Probes #2–#3). `assets/data/dao.json` must contain strictly pure JSON primitives (`Dictionary`, `Array`, `String`, `int`/`float`, `bool`) and `DaoWay` must never mutate frozen `GameData` containers.

**Control Manifest Rules (this layer)**:
- Required: Load `assets/data/dao.json` exclusively via `DataRegistry`/`GameData` (`gd.file("dao")`) with `schema_version >= 1`, recursive post-order `freeze()`, and pure-JSON `data.bin` compatibility; store `ways` in canonical sorted `id` string order and dense `0..N-1` node IDs starting at `start_id = 0`; enforce Locked Ruling A1 (`dao_node_cost = 2`, `dao_premium = 1.0`, `W_small = 2.4 W ± 20%`, `W_notable = 16 W ± 20%`, priced mean `>= 1.86 W/pt`) and `dao_open_min >= 6`; keep `DaoWay` pure `RefCounted` with weak-cached `PackedInt32Array` adjacency lists and zero `Node`/scene/global-RNG dependencies.
- Forbidden: Never split `dao.json` into subdirectory files under `assets/data/dao/`; never open `assets/data/dao.json` via `FileAccess` under `src/` outside `DataRegistry`; never read `design/` or `tools/` authoring scripts at runtime; never violate `theme_stats`, `dao_rate_cap_pct` (`10%`), facet slot limits, or symmetric rival declarations; never use `TYPE_OBJECT` inside `DataRegistry._files`.
- Guardrail: Load + validate + post-order `freeze()` + `DaoWay` index build `< 15 ms` and `<= 4 MB` RAM at full 94-Way (~14,100-node) scale (`< 3 ms` / `<= 0.7 MB` for 12-Way Alpha).

---

## Acceptance Criteria

*From GDD `design/gdd/dao.md` (Core Rules 1–5, 7, 8, 10, 12; Formulas D1; `AC-DAO-01`–`03`, `21`–`23`, `26`–`28`) and `ADR-0016` Decision 1:*

- [x] **12 Flagship Ways in Production 94-Way `assets/data/dao.json` (`TR-dao-001`, `TR-config-001`, `AC-DAO-01`, `02`, `03`, `21`)**: `assets/data/dao.json` (`schema_version: 1`, `baseline: "m3-alpha-1"`) ships with canonical `constants` (`dao_node_cost: 2`, `dao_premium: 1.0`, etc.) and **12 flagship Ways** in canonical sorted `id` order — Sword pilot (`kiem`, 158 nodes matching approved pilot v2 structure, 6 capstones at depth `11–12`), 5 base-element flagships (`kim`, `moc`, `thuy`, `hoa`, `tho` with `min_purity: 30`), and 6 variant/utility/capstone archetypes (`loi` [Thunder variant `>= 30`], `am_duong`, `thoi`, `can_khon`, `hon`, `nghich`), providing **6 open Ways** (`>= dao_open_min = 6`) — each carrying Hán-Việt name first, poetic *hiệu* title, English gloss, 5 named facets, `theme_stats`, `110–170` dense `0..N-1` nodes, and planar undirected `edges`, loading cleanly through `DataRegistry.load_dir()`, `validate_json_value()`, recursive post-order `freeze()`, and atomic `data.bin` serialization.
- [x] **Automated Python & GdUnit4 Schema, Geometry, Slot-Table & Locked Ruling A1 Parity Linter (`AC-DAO-01`, `21`–`23`, `26`–`28`)**: `tools/design/dao/lint_dao.py` and `tests/unit/dao/dao_way_loader_test.gd` validate every Way in `assets/data/dao.json` (and verify rejection of intentionally malformed negative fixtures) for: `110 <= N <= 170`, full connectivity & reachability from `start_id = 0`, zero edge crossings, `min_spacing >= 0.6`, `2 <= capstones <= 6`, shortest-path BFS depth `>= 10` nodes (`20` pts) to every capstone, per-node W bands (`1.92–2.88 W` small/road, `12.8–19.2 W` stat notable, scaling with `dao_premium`), priced-node mean `>= 1.86 W/pt`, facet slot table (`<= 1` major, `<= 2` minor per facet; `<= 4` shared minor/Way; `<= 20%` Ways with an art; `<= 2` Ways with 2 arts; road/small nodes carry stat lines only), symmetric rival pairs (intra- and cross-Way), `cultivation_speed_pct <= 10%` per Way, zero cap raises / root multipliers on stat lines, `theme_stats` adherence, and `dao_open_min >= dao_offer_size + 4 * dao_glimpses_per_realm - 1`.
- [x] **`DaoWay` Pure-GDScript Loader, Graph Query API & 94-Way Performance Proof (`TR-dao-001`, `ADR-0016`)**: `src/gameplay/dao/dao_way.gd` (`class_name DaoWay extends RefCounted`) exposes read-only catalog/index queries (`catalog`, `constants`, `way`, `way_ids`, `node`, `neighbors`, `shortest_path`, `capstone_depths`, `validate_catalog`) backed by a thread-safe weak cache (`PackedInt32Array` adjacency lists, zero mutation of frozen `GameData`), and a synthetic 94-Way (~14,100-node) stress test in `tests/unit/dao/dao_way_loader_test.gd` proves load + `validate_json_value()` + post-order `freeze()` + index build completes in **`< 15 ms`** and **`<= 4 MB` RAM** (`< 3 ms` / `<= 0.7 MB` on the shipped 12-Way file).

---

## Implementation Notes

*Derived from `ADR-0016` Decision 1 and `ADR-0012` Implementation Guidelines:*

- Build a clean reproducible generator/exporter script `tools/design/dao/export_dao.py` (reusing the approved `tools/design/dao_do_rework/regions/dao_sword.py` Sword pilot geometry/facets/effects and authoring planar cluster graphs for the other 11 flagship Ways with distinct silhouettes/layouts per `dao.md` Rule 1 — never reusing a silhouette outline) that outputs `assets/data/dao.json` deterministically and runs `lint_dao.py --check`.
- Price every stat node using the exact Modifier System W weights (`assets/data/dao_do_tree.json` / `design/gdd/modifiers.md` Formulas C) so `W_small` sits strictly inside `[1.92, 2.88]` and `W_notable` strictly inside `[12.8, 19.2]`.
- Keep all Way Effect names in `dao.json` canonical plain English keys (matching `ADR-0009`/`ADR-0010` Effect key convention) with Hán-Việt + English display names on the node's `name` field; Story 003 registers their full `combat_effects.json` runtime entries (so Story 001's linter verifies Effect name format, tier, uniqueness of `major`/`keystone`/`enabler` across Ways, and `host_dao` consistency for shared `minor`s).
- Follow `StatSheet._units_map_for` and `FighterCompiler._combat_keys_for` for the thread-safe `Mutex`-guarded weak cache pattern keyed by `gd.get_instance_id()` + `is_same(cached_src, gd.file("dao"))`.

---

## Out of Scope

*Handled by neighbouring stories or later milestones — do not implement here:*

- Story 002: `Character` persistence fields, `SideTree.shared_point_budget()` wiring, `EventResolver` `dao_glimpse`, `GameSession` actions, `GameQuery.dao_ways()`, `StatSheet` Phase 8, and `Advisor` hooks.
- Story 003: `assets/data/combat_effects.json` runtime Effect definitions, `FighterCompiler`, `RatingService.build_sig(p)`, and Core Formation+ NPC Way assignment.
- Story 004: `DaoDoScreen` `D1` Tab 3 (`WayGraphView`), `WayGlimpseModal`, and UI visual evidence.
- Phase D: Authoring the remaining ~82 of the 94 catalogue Ways.

---

## Files

*Expected code, data, tooling, and test files:*

- `tools/design/dao/export_dao.py` (new — deterministic exporter for the 12 Alpha flagship Ways into `assets/data/dao.json`)
- `tools/design/dao/lint_dao.py` (new — full `AC-DAO-01`/`21`–`23`/`26`–`28` schema, geometry, slot-table & Locked Ruling A1 parity linter)
- `assets/data/dao.json` (new — `schema_version: 1`, 12 flagship Ways, pure JSON)
- `src/gameplay/dao/dao_way.gd` (new — `DaoWay` catalog loader, weak-cached O(1) graph index, BFS shortest-path & validation API)
- `tests/unit/dao/dao_way_loader_test.gd` (new — GdUnit4 unit & negative-fixture lint suite + 94-Way `< 15 ms` / `<= 4 MB` benchmark)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: `assets/data/dao.json` 12 flagship Ways & `DataRegistry` frozen snapshot compliance (`TR-dao-001`, `TR-config-001`)
  - Setup: Boot `DataRegistry.load_dir("res://assets/data")`, run `validate_json_value()`, post-order `freeze()`, and verify `data.bin` round-trip
  - Verify: `dao.json` loads with `0` registry errors, contains exactly 12 flagship Ways in sorted `id` order (`kiem` + 5 base elements + 6 variant/utility/capstone archetypes, `>= 6` open Ways), `kiem` has 158 nodes / 6 capstones at depth `11–12`, and frozen containers reject mutation
  - Pass condition: All `DataRegistry`, `GameData`, and `DaoWay` catalog assertions pass with `0` errors.
- **AC-2**: Python & GdUnit4 negative-fixture linter coverage (`AC-DAO-01`, `21`–`23`, `26`–`28`)
  - Setup: Run `python -I tools/design/dao/lint_dao.py --check --selftest` and `tests/unit/dao/dao_way_loader_test.gd`
  - Verify: Shipped `dao.json` passes `0` warnings/errors; negative fixtures fail predictably for: small node at `1.8 W` or `3.0 W`, notable at `12 W` or `20 W`, unreachable node, crossing edges, spacing `< 0.6`, capstone at depth `9`, `1` or `7` capstones, `2` major or `3` minor Effects in a facet, `5` shared minors, asymmetric rival, `11%` `cultivation_speed_pct`, off-theme stat key, and `< 6` open Ways
  - Pass condition: Both `lint_dao.py` and `dao_way_loader_test.gd` exit `0` with every positive and negative check passing.
- **AC-3**: 94-Way synthetic load & memory budget (`ADR-0016`)
  - Setup: Synthesize a 94-Way × 150-node (~14,100-node) in-memory/temp `dao.json` fixture inside `dao_way_loader_test.gd`
  - Verify: Measure parse + `validate_json_value()` + post-order `freeze()` + `DaoWay.catalog(gd)` index build wall time and static memory delta
  - Pass condition: Total time `< 15 ms` and RAM delta `<= 4 MB` (and shipped 12-Way `< 3 ms` / `<= 0.7 MB`), with `0` orphan leaks.

---

## Test Evidence

**Story Type**: Config/Data
**Required evidence**:
- Python linter pass: `python -I tools/design/dao/lint_dao.py --check --selftest` (exit code 0)
- Automated GdUnit4 unit suite: `python -I tools/run-tests-balanced.py tests/unit/dao/dao_way_loader_test.gd` (exit code 0, 0 failures, 0 orphans)
- Smoke check: `DataRegistry` full boot with `assets/data/dao.json` + existing `data_registry` unit tests passing

**Status**: [x] Verified (2026-12-02)
- `python -I tools/design/dao/export_dao.py --check`: PASS (`12 Ways`, `1,792 nodes`, `84,743 bytes`, deterministic, `0` lint errors)
- `python -I tools/design/dao/lint_dao.py --check --selftest`: PASS (`12 Ways (6 open), 1,792 nodes, 52 capstones, 0 errors`; all `22` positive/negative selftest fixtures passed)
- `python -I tools/run-tests-balanced.py --jobs 4 tests/unit/dao/dao_way_loader_test.gd tests/unit/core/data_registry_test.gd tests/unit/core/game_data_test.gd`: PASS (`24` cases across `3` units, `0` errors, `0` failures, `0` orphans, exit code `0`)
- Godot 4.7.1 benchmark (`parse + validate_json_value + freeze + DaoWay.catalog`):
  - Shipped 12-Way (`1,792` nodes): **`1.53 ms`** (`< 3.0 ms`), **`0.494 MB`** RAM (`<= 0.7 MB`)
  - Synthetic 94-Way (`14,100` nodes): **`11.20 ms`** (`< 15.0 ms`), **`3.727 MB`** RAM (`<= 4.0 MB`)

---

## Dependencies

- Depends on: `docs/architecture/adr-0016-the-way-94-way-graph-loader.md` (Accepted 2026-12-02)
- Unlocks: `production/epics/m3-the-way-alpha/story-002-shared-point-pool-glimpse-persistence-and-statsheet.md`
