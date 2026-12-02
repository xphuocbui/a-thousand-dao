# Story 003: Way Combat Effects, Capstones, Single C++17 `FightCore` & `RatingService` Parity, and Core Formation+ NPC Way Assignment

> **Epic**: The Way — Scoped Alpha Subset (Đạo)
> **Status**: Done
> **Layer**: Core
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/dao.md` (Core Rules 3, 4, 10, 11; Formulas D3; Edge Cases — Arts/Effects & NPCs; `AC-DAO-11`, `AC-DAO-12`, `AC-DAO-16`, `AC-DAO-22`, `AC-DAO-25`, `AC-DAO-29`), `design/gdd/effects.md`, `design/gdd/combat.md`, `design/gdd/power-rankings.md`
**UX Spec**: N/A (Core/Feature combat, rating, and NPC simulation layer)
**Requirement**: `TR-dao-001`, `TR-effects-001`, `TR-combat-001`, `TR-combat-002`, `TR-power-001`, `TR-power-002`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0016: The Way 94-Way Graph Loader, Shared-Pool Persistence & Combat/UI Contract`, `ADR-0015: Native Fight Core (C++ GDExtension)`, `ADR-0001: Combat Engine in Godot`, `ADR-0002: Random Streams`, `ADR-0003: Fight-Based Power Ratings`, `ADR-0014: World Scale, Tick Order & Simulation Budget`
**ADR Decision Summary**: Registers all 12 flagship Ways' combat Effects and capstones in the single shared JSON Effect vocabulary (`assets/data/combat_effects.json`), compiles them through `FighterCompiler.character_build_file()` into `d["tree_effects"]` (and rare Way arts into `d["arts"]` without forcing slots) so Godot `FightCore`/`NativeLibrary` (`compile_build_file()`) and Python `fight_core_py` execute them identically with zero C++ engine forks (`ADR-0015`), adds `ways_unlocked` / `way_nodes_open` to `RatingService.build_sig(p)` (`ADR-0003`), and implements deterministic Core Formation+ NPC Way assignment (`Formulas D3` `P_npc` / `power_mult` + WorldDB fact, `ADR-0002`, `ADR-0014`).
**ADR Version**: `ADR-0016`: `2026-12-02`; `ADR-0015`: `2026-12-01`; `ADR-0001`: `2026-12-01`; `ADR-0002`: `2026-11-29`; `ADR-0003`: `2026-11-29`; `ADR-0014`: `2026-11-29`

**Engine**: Godot 4.7.1 + Single C++17 `fight_core` (`godot-cpp 10.0.0-stable` `api_version=4.7` & `native/fight_core/c_api/`) | **Risk**: HIGH
**Engine Notes**: Per `ADR-0015`, `native/fight_core/src/` is the **only** combat simulation engine shared by Godot and Python tooling. Most Way Effects compile cleanly using existing `combat_effects.json` primitives (`0` C++ edits). If any flagship capstone needs a clean generic op, land it **once** in `native/fight_core/src/`, keep `pack_common.hpp` / `native_pack.gd` / `_native_pack.py` aligned, rebuild **both** `native/fight_core/build.sh` (SCons) and `bash native/fight_core/build_py.sh` (verifying `0` MinGW runtime DLL imports on Windows), and keep all `tests/parity/expected/*.json` golden snapshots green. Never rebuild Windows DLLs while tests or rating batches run.

**Control Manifest Rules (this layer)**:
- Required: Register every Way combat Effect and capstone in `assets/data/combat_effects.json` (`TR-effects-001`; out-of-fight Effects marked `"not_run": true`); compile held Way Effects through `FighterCompiler` -> `d["tree_effects"]` and `FightBackend.compile_build_file()` (`ClassDB`-only lookup, `ADR-0015`); include normalized `ways_unlocked` and `way_nodes_open` in `RatingService.build_sig(p)`; roll Core Formation+ NPCs (`r >= 2`, max `1` Way, `npc_dao_chance = 0.5`) via deterministic keyed RNG `"npc_dao:<seed>:<npc_id>:<realm>"` (`0` global RNG, never `stable_hash % N`); deduct `P_npc` before `BuildGenerator.allocate()` / `DaoDoAllocator` and apply Formulas D3 `power_mult` (`1.330–1.333` at `dao_premium = 1.0`); never instantiate `Character`/`StatSheet` per NPC inside `WorldTicker.tick()`.
- Forbidden: Never fork or duplicate the C++17 combat engine, add bespoke GDScript Way combat loops, silently ignore unknown Effect vocabulary tokens at load, weaken `tests/parity/expected/*.json` golden snapshots, hash combat backend into rating version/digest fields (OQ1), or allocate per-node Way graphs for NPCs.
- Guardrail: Single 1v1 fight in `FightCore` `<= 4.8 ms` (`< 50 ms` `TR-combat-002`; current `~0.29 ms`), `compile_build_file()` `< 0.2 ms`, `WorldTicker.tick()` unaffected (`<= 150 ms` mean), `DaoDoAllocator` `<= 50 ms` at `566` pts.

---

## Acceptance Criteria

*From GDD `design/gdd/dao.md` (Rules 3, 4, 10, 11; Formulas D3; `AC-DAO-11`, `12`, `16`, `22`, `25`, `29`), `ADR-0015`, and `ADR-0016` Decision 5:*

- [x] **12 Flagship Ways Combat Effects & Capstones in `combat_effects.json` + Single C++17 `FightCore` Compilation (`TR-effects-001`, `TR-combat-001`, `TR-combat-002`, `AC-DAO-22`)**:
  - Every combat Effect (`minor`, `major`) and capstone (`keystone`, `enabler`) across all 12 flagship Ways in `assets/data/dao.json` has a validated entry in `assets/data/combat_effects.json` (passing `EffectCompiler` in Godot, `NativeLibrary` in C++, and `engine.py` validation in Python; out-of-fight Effects explicitly flagged `"not_run": true` with their domain hook wired where applicable, e.g., herb ageing / risky breakthrough odds per `AC-DAO-29`), and any rare Way art (`node.art`) resolves cleanly from `assets/data/combat_library.json` with typed damage parts.
  - `FighterCompiler.character_build_file()` merges `DaoWay.held_effects(c, gd)` (deduplicated, sorted, omitting suppressed duplicate shared minors) into `d["tree_effects"]` (with `tree_lines_on_sheet = true`) and exposes owned Way arts respecting realm art-slot caps (never forcing a slot).
  - Flagship capstones (including *One Sword* / *Ten Thousand Swords* / *Called Blow* / *Unmoving Heart* / *Body Is the Sword* / *Winter Never Ends* on `kiem` plus representative capstones across elemental/archetype Ways) execute measurably in real `FightCore` fights via both Godot (`FightBackend.compile_build_file()` + `FightBackend.run()`) and Python (`fight.py` / `test_engine.py`), with `parity_export.py --check --quick`, `export_combat_library.py --check`, and `tests/unit/combat` all passing.
- [x] **`RatingService.build_sig(p)` Parity & Synchronous Player Re-Rating (`TR-power-001`, `TR-power-002`, `ADR-0003`)**:
  - `RatingService.build_sig(person)` incorporates normalized `ways_unlocked` and `way_nodes_open` (JSON float/int normalized so save/load leaves `build_sig` identical), invalidating stale ratings immediately when a Way is glimpsed or a Way node is applied via `GameSession.way_apply()`.
  - `RatingService.run_panel()` compiles Way-bearing characters cleanly through `FightBackend.compile_build_file()` and `run_panels_batch()` within existing `<= 200 ms` player-panel budgets and `0` packing refusals.
- [x] **Deterministic Core Formation+ NPC Way Assignment (`Formulas D3`, `AC-DAO-11`, `12`, `16`, `25`)**:
  - `DaoWay.npc_point_split(c, gd, points_total)` implements Formulas D3 exactly: at `dao_full_points = 298`, `dao_premium = 1.0`, `npc_dao_share = 0.25`, stage totals `161 -> (40, 121, 1.331)`, `216 -> (54, 162, 1.333)`, `278 -> (69, 209, 1.330)`, `458 -> (114, 344, 1.331)`, `566 -> (141, 425, 1.332)` (each `±0.001`; `1.000` with no Way; `AC-DAO-11`).
  - `BuildGenerator` (at Core Formation+ generation) and `WorldTicker` (on NPC breakthrough to a new realm `>= 2`) call `DaoWay.npc_roll_way()` once per eligible realm using keyed RNG `"npc_dao:<seed>:<npc_id>:<realm>"` at `npc_dao_chance = 0.5`: over `16,000` trials `50% ± 1.6 pp` succeed; an NPC generated at Core Formation rolls once for its current realm only; an NPC holding a Way never rolls again; empty eligibility leaves it with none so it rolls again next realm (`AC-DAO-12`).
  - Assigned NPCs store `ways_unlocked = [way_id]` on their WorldDB person record, write **one** WorldDB fact (`AC-DAO-25`, surviving save/load round-trips), pass `map_points` (not `points_total`) to `BuildGenerator.allocate()` / `DaoDoAllocator`, and apply `power_mult` to compiled NPC combat power (`AC-DAO-16`).

---

## Implementation Notes

*Derived from `ADR-0016` Decision 5, `ADR-0015`, and `ADR-0003`:*

- Audit every Effect across the 12 flagship Ways before editing `combat_effects.json` so all combat Effects express cleanly in the existing `EffectCompiler` / `pack_common.hpp` vocabulary (conditions, triggers, `mod`, `trigger_hit`, `counted_chance`, `stack`, `convert`, `drain`, `shorten_cd`, etc.). If any single capstone requires a clean generic op not yet present, implement it once in `native/fight_core/src/`, update `pack_common.hpp` + `native_pack.gd` + `_native_pack.py`, rebuild both `build.sh` and `build_py.sh`, and verify `objdump -p` shows `0` MinGW runtime DLL imports on Windows.
- Extend `tools/design/dao/lint_dao.py` to cross-check every non-empty `node.effect` against `assets/data/combat_effects.json` and every `node.art` against `assets/data/combat_library.json` so zero dangling Effect/art references can ship.
- In `FighterCompiler.character_build_file()`, apply NPC Formulas D3 `power_mult` cleanly for non-player characters with `not c.ways_unlocked.is_empty()` and `c.way_nodes_open.is_empty()` (e.g., scaling combat output via `stage_mult` / `n_body` split `sqrt(power_mult)` matching existing standalone multiplier convention, or direct documented multiplier — verify `AC-DAO-16` combat power scales by `power_mult` without breaking player builds or `cast_ratings.json` when NPCs have no Way).
- Note on `cast_ratings.json`: do NOT silently break existing cast-rating digest tests if `world_history.json` cast doesn't assign Ways during static digest verification; keep NPC Way assignment deterministic and verify `rating_service` / `world_gen` test suites stay green.

---

## Out of Scope

*Handled by neighbouring stories or later milestones — do not implement here:*

- Story 004: `DaoDoScreen` `D1` Tab 3 (`WayGraphView`), `WayGlimpseModal`, and windowed visual evidence.
- Phase D: Re-running full 144-life balance sweeps (`dao.md` Open Questions 4 & 5) and authoring the remaining ~82 Ways.

---

## Files

*Implemented code, data, and test files (0 C++ / DLL edits required — all 221 new Way Effects express cleanly in existing `pack_common.hpp` / `EffectCompiler` primitives):*

- `assets/data/combat_effects.json` (purely additive: +221 Way Effect & capstone entries across the 12 flagship Ways, `474 -> 695` keys; 203 active combat + 18 out-of-fight `not_run: true`; all 474 original keys preserved verbatim)
- `tools/l10n/lint_glossary.py` (updated `BASELINE_COMBAT_EFFECTS_COUNT = 695` & `BASELINE_COMBAT_EFFECTS_SHA256` after purely additive `#39` Way Effects)
- `tools/design/dao/lint_dao.py` (cross-file `combat_effects.json` Effect validation + selftest #21 `dangling_effect`, 23 fixtures total)
- `src/gameplay/dao/dao_way.gd` (`npc_point_split`, `npc_power_mult`, `npc_roll_way`, `npc_way_facts` implementing Formulas D3 + deterministic Core Formation+ NPC Way rolls)
- `src/gameplay/combat/fight/fighter_compiler.gd` (merge `DaoWay.held_effects` into `d["tree_effects"]` in `character_build_file` & swap path, expose Way arts respecting slot cap, apply NPC Formulas D3 `power_mult`)
- `src/gameplay/combat/ranking/rating_service.gd` (include normalized `ways_unlocked` & `way_nodes_open` in `build_sig(person)` when non-empty; preserves pre-M3 `cast_ratings.json` signatures bit-for-bit)
- `src/gameplay/build/build_generator.gd` (Core Formation+ NPC Way roll at generation & breakthrough, `map_points` deduction via `npc_point_split`, `power_mult` scaling, persistence of `ways_unlocked` / `way_nodes_open`)
- `src/gameplay/world/world_ticker.gd` (protect `fact: true` & `"npc_dao_way"` / `"dao_glimpse"` / `"dao_capstone"` events from Spring S11 pruning)
- `tests/integration/dao/dao_way_combat_and_npc_test.gd` (new — 7 GdUnit4 integration cases covering AC-1, AC-2, AC-3, all 230 Way Effects in `EffectCompiler` & C++ `NativeLibrary`, 17 flagship capstones across all 12 Ways in real `FightCore` fights, `RatingService.build_sig` + `run_panel` <= 200 ms, Formulas D3 exact split, 16,000-trial roll rate, WorldDB fact save/load)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Way combat Effects & capstones execute cleanly in single C++17 `FightCore` & Python `fight_core_py` (`TR-effects-001`, `TR-combat-001`, `AC-DAO-22`)
  - Setup: Compile fighters holding `kiem` capstones (e.g., *One Sword*, *Ten Thousand Swords*, *Called Blow*, *Winter Never Ends*) and elemental/archetype capstones through `FighterCompiler` -> `FightBackend.compile_build_file()` -> `FightBackend.run()`
  - Verify: Zero `EffectCompiler` or C++ `pack_common.hpp` refusals; every Way Effect fires its rule deterministically (`fired` log & fight outcome deltas verified); `python -I tools/design/combat_sim/test_engine.py`, `python -I tools/design/combat_sim/parity_export.py --check --quick`, and `python -I tools/design/dao/lint_dao.py --check` all exit `0`
  - Pass condition: All Godot and Python combat/parity/lint suites pass with `0` regressions on existing 62 golden snapshots.
- **AC-2**: `RatingService.build_sig(p)` & synchronous player rating panel (`TR-power-001`, `TR-power-002`)
  - Setup: Compute `build_sig(p)` before glimpse, after glimpse, after `way_apply()`, and after a save/load round-trip; run `RatingService.run_panel()`
  - Verify: `build_sig` changes on glimpse and on node purchase, remains identical across JSON save/load round-trip, and `run_panel()` completes in `<= 200 ms` with `0` pack errors
  - Pass condition: All rating signature and panel tests pass.
- **AC-3**: Core Formation+ NPC Way assignment & Formulas D3 (`AC-DAO-11`, `12`, `16`, `25`)
  - Setup: Test `npc_point_split()` on stage totals `161`, `216`, `278`, `458`, `566`; run `16,000` seeded NPC rolls; generate Core Formation+ NPCs and advance realms in `WorldTicker`; save/load
  - Verify: `P_npc`, `map_points`, and `power_mult` match `AC-DAO-11` within `±0.001`; `16,000`-trial rate lands in `50% ± 1.6 pp`; NPC holds at most `1` Way and never re-rolls; empty eligibility retries next realm; allocator receives `map_points` (not `points_total`); WorldDB fact written once and survives save/load; NPC without Way has `power_mult = 1.000` and no fact
  - Pass condition: All NPC Formulas D3, statistical roll, and WorldDB persistence assertions pass.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Automated GdUnit4 suites (`python -I tools/run-tests-balanced.py --jobs 4`):
  - `tests/integration/dao/dao_way_combat_and_npc_test.gd` — 7/7 PASS
  - `tests/integration/dao/dao_way_session_test.gd` — 5/5 PASS
  - `tests/unit/dao/dao_way_loader_test.gd` — 4/4 PASS
  - `tests/parity/native_compile_parity_test.gd` — 7/7 PASS
  - `tests/parity/combat_parity_test.gd` — 36/36 PASS (4 shards)
  - `tests/unit/ranking/rating_service_test.gd` — 7/7 PASS
  - `tests/unit/l10n/glossary_lint_test.gd` — 4/4 PASS
  - `tests/integration/world/cast_ratings_digest_and_census_gate_test.gd` — 3/3 PASS
  - Total: **73/73 PASS** across 11 units in 7 buckets (`wall 41.8s`, exit code `0`, `0` failures, `0` errors, `0` orphans)
- Python combat & linter verification (all exit code `0`):
  - `python -I tools/design/dao/lint_dao.py --check --selftest` — PASS (`12 Ways (6 open), 1792 nodes, 52 capstones, 0 errors`; 23/23 selftests PASS)
  - `python -I tools/l10n/lint_glossary.py` — OK (`K_collision = 0`, `695+168` key immutability passed)
  - `python -I tools/design/combat_sim/export_combat_library.py --check` — `same`
  - `python -I tools/design/combat_sim/test_engine.py` — PASS
  - `python -I tools/design/combat_sim/parity_export.py --check --quick` — PASS (all 62 golden snapshots `same`)

**Status**: [x] Verified (2026-12-02)

---

## Dependencies

- Depends on: `production/epics/m3-the-way-alpha/story-002-shared-point-pool-glimpse-persistence-and-statsheet.md`
- Unlocks: `production/epics/m3-the-way-alpha/story-004-the-way-tab-glimpse-ui-and-visual-verification.md`
