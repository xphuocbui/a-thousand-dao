# Bug Report

## Summary
**Title**: Uncommitted `WorldTicker` / `WorldBuilder` People Sim SoA pre-warming breaks 4 world and relationship test suites
**ID**: BUG-0007
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: World Simulation (`src/gameplay/world/world_ticker.gd`, `src/gameplay/world/world_builder.gd`)
- **Frequency**: Always
- **Regression**: Yes

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: GdUnit4 test buckets `B14`, `B19`, `B20`, `B24`
- **Game State**: Tests mutate `Dictionary` records in `people` directly (`age`, `alive`, `tie_rows`) after `WorldBuilder.generate()` or `WorldTicker._init()`.

## Reproduction Steps
**Preconditions**: Dirty working-tree edits in `src/gameplay/world/world_builder.gd` and `src/gameplay/world/world_ticker.gd`.

1. Run `python -I tools/run-tests-balanced.py --all --jobs 8`.
2. Observe `WorldBuilder.generate()` (`world_builder.gd:132`) and `WorldTicker._init()` (`world_ticker.gd:348`, when `db.count("people") > 256`) eagerly call `WorldTicker.warm_world_caches(_gd, _db)` -> `db.ensure_people_soa(...)`, setting `_s2_soa_ready = true`.
3. Tests in `relationships_season_test.gd`, `event_chains_npc_chronicle_test.gd`, `relationships_family_test.gd`, and `money_conservation_test.gd` mutate `p["age"]`, `p["alive"] = false`, or `p["tie_rows"]` directly on records without invalidating `_s2_soa_ready`, then call `WorldTicker.tick()`.

**Expected Result**: All 4 test suites pass (or tests/warmers keep `WorldDB` SoA synchronized when `people` dictionaries are updated).
**Actual Result**: `WorldTicker.tick()` reads stale `_s2_age`/`_s2_alive` SoA arrays, causing 6 test failures across 4 buckets:
- B14 (`relationships_season_test.gd:530`): `x5 stage chance: 153 against 83: expected true`
- B19 (`event_chains_npc_chronicle_test.gd:289-291`): 3 failures (`aged victim died in tick`, `estate_at_death`, `purse settled after death`)
- B20 (`relationships_family_test.gd:67`): `the intake refilled: 0: expected true`
- B24 (`money_conservation_test.gd:26`): `the thirty died: expected true`

## Technical Context
- **Likely affected files**:
  - [world_builder.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/world_builder.gd#L132)
  - [world_ticker.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/world_ticker.gd#L250-L278)
  - [world_ticker.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/world_ticker.gd#L348)
  - [relationships_season_test.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/relationships/relationships_season_test.gd#L530)
  - [event_chains_npc_chronicle_test.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/integration/events/event_chains_npc_chronicle_test.gd#L289-L291)
  - [relationships_family_test.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/relationships/relationships_family_test.gd#L67)
  - [money_conservation_test.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/integration/economy/money_conservation_test.gd#L26)
- **Related systems**: `WorldDB` People Sim SoA
- **Possible root cause**: Eagerly calling `warm_world_caches()` in `WorldBuilder.generate()` / `WorldTicker._init()` populates `_s2_soa_ready = true` before test setups directly mutate `people` dictionaries without `put()`/`mark_dead()`/`mark_s2_dirty()`.
- **Recommended Fix**: Either defer SoA warming until first tick (or gate/update the 4 test suites to call `db.put`/`db.mark_dead`/`db.mark_s2_dirty` or mutate via `db.get_record("people", id)`).

## Evidence
- **Logs**:
  - Smoke Command 1 (`python -I tools/run-tests-balanced.py --all --jobs 8`): 4 buckets failed (`B14`, `B19`, `B20`, `B24`, 6 failures total).
  - `PROBE_22A_PEOPLE_SOA_DIRECT_MUTATION`: `npc=p1 dict_age=940.0 soa_age=440.0 dict_alive=false soa_alive=true`
- **Visual**: None.

## Related Issues
- [smoke-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/smoke-2026-12-04.md) (Failure #1)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_22A_PEOPLE_SOA_DIRECT_MUTATION`)
- `BUG-0006` (Real in-game People SoA staleness call sites)

## Notes
- **[Working-Tree Regression]**: Caused by uncommitted working-tree edits in `src/gameplay/world/world_builder.gd` and `src/gameplay/world/world_ticker.gd` interacting with direct-mutation test setups; reproduced in `tools/run-tests-balanced.py --all --jobs 8` and `PROBE_22A_PEOPLE_SOA_DIRECT_MUTATION` (`tools/qa/repro_wave1_bugs.gd`).
