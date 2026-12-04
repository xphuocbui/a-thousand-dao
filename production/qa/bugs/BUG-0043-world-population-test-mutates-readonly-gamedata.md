# Bug Report

## Summary
**Title**: `world_population_test.gd` mutates read-only `GameData` dictionaries (Bucket B22, 5 test errors)
**ID**: BUG-0043
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: World Population Tests (`tests/unit/world/world_population_test.gd`)
- **Frequency**: Always
- **Regression**: Yes

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: GdUnit4 Bucket B22 (`tests/unit/world/world_population_test.gd`)
- **Game State**: `DataRegistry` and `GameData` freeze loaded dictionaries via `make_read_only()`.

## Reproduction Steps
**Preconditions**: Standard repository state.

1. Run `python -I tools/run-tests-balanced.py --all --jobs 8` (Bucket B22).
2. `world_population_test.gd` lines `63`, `74`, `93`, `138`, and `150` assign `game_data().world_gen().people.world_cultivators` and `world_cultivators_min` in place.

**Expected Result**: Tests clone or use non-frozen `GameData` / config overrides rather than mutating frozen dictionaries, and all 5 cases pass cleanly without `no living leader` errors.
**Actual Result**: Bucket B22 fails with `5 err | 0 fail`: `ERROR: Dictionary is in read-only state.` / `SCRIPT ERROR: Invalid assignment on read-only value (on base: 'Dictionary').`, plus 50 `ERROR: World build: sect <name> has no living leader;` lines and `ERROR: 6 resources still in use at exit`.

## Technical Context
- **Likely affected files**:
  - [world_population_test.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/world_population_test.gd#L63-L150)
  - [data_registry.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/core/data/data_registry.gd#L209)
  - [game_data.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/game_data.gd#L107)
- **Related systems**: `WorldBuilder`, `WorldTicker`
- **Possible root cause**: `DataRegistry` (`209`) and `GameData` (`107`) freeze loaded JSON dictionaries with `make_read_only()`, breaking tests that mutate `world_gen().people` in place.
- **Recommended Fix**: Construct a mutable `duplicate(true)` copy of `world_gen()` / `GameData` fixture in `world_population_test.gd` (or pass population overrides via test helper) rather than mutating frozen dictionaries in place.

## Evidence
- **Logs**:
  - `smoke-2026-12-04.md` Failure #2 (`B22`, `5 err | 0 fail`): `SCRIPT ERROR: Invalid assignment on read-only value (on base: 'Dictionary').` at `world_population_test.gd:63, 74, 93, 138, 150`.
- **Visual**: None.

## Related Issues
- [smoke-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/smoke-2026-12-04.md) (Failure #2)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `smoke-2026-12-04.md` Command 1 (`python -I tools/run-tests-balanced.py --all --jobs 8`, Bucket B22).
