# Bug Report

## Summary
**Title**: `GameSession.search()` passes `Array` tile to `TravelGrid.biome_at(Vector2i)` in `_road_encounter()`
**ID**: BUG-0005
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Travel & Session (`src/gameplay/session/game_session.gd`)
- **Frequency**: Often (>50%)
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `GameSession.search()` -> `GameSession._road_encounter()`
- **Game State**: Player executes `search()` at a place with `danger > 0` where a road encounter rolls (e.g., `place = l7`, `danger = 3`, `tile = [253.0, 249.0]`).

## Reproduction Steps
**Preconditions**: Active `GameSession` with player at a dangerous location (e.g., `l7`, `danger = 3`).

1. Call `session.search()`.
2. `GameSession.search()` (`game_session.gd:1765`) invokes `_road_encounter({"tile": place.get("tile", [0, 0]), "mode": "search", "danger": danger})`, where `place.get("tile")` is a JSON-decoded `Array`.
3. `_road_encounter(st)` (`game_session.gd:1682`) passes `st.tile` directly into `tg.biome_at(st.tile)`.

**Expected Result**: `place.get("tile", [0, 0])` is converted to `Vector2i` before calling `TravelGrid.biome_at()`, allowing the road encounter to resolve and return banners cleanly.
**Actual Result**: `_road_encounter` aborts with `SCRIPT ERROR: Invalid type in function 'biome_at' in base 'RefCounted (TravelGrid)'. Cannot convert argument 1 from Array to Vector2i.` (`8/25` `search` calls in `fuzz_session.gd`; `0` road encounter banners in standalone repro).

## Technical Context
- **Likely affected files**:
  - [game_session.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd#L1682)
  - [game_session.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd#L1765)
- **Related systems**: `TravelGrid`, Search / Road Encounter engine
- **Possible root cause**: `place["tile"]` is stored as a 2-element JSON `Array` (`[x, y]`), while `TravelGrid.biome_at` expects `Vector2i`.
- **Recommended Fix**: Convert `place.get("tile", [0, 0])` to `Vector2i(int(t[0]), int(t[1]))` in `GameSession.search()` or handle `Array` -> `Vector2i` normalization inside `_road_encounter()`.

## Evidence
- **Logs**:
  - `SCRIPT ERROR: Invalid type in function 'biome_at' in base 'RefCounted (TravelGrid)'. Cannot convert argument 1 from Array to Vector2i. at: GameSession._road_encounter (res://src/gameplay/session/game_session.gd:1682)`
  - `DEEP_FINDING [C-Repro-Search][S2] GameSession.search() passes Array tile to TravelGrid.biome_at(Vector2i) :: place=l7 danger=3 tile=[253.0, 249.0] (Array) search_calls=6 -> _road_encounter aborts with SCRIPT ERROR (0 road encounter banners)`
- **Visual**: None.

## Related Issues
- [fuzz-session-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/fuzz-session-2026-12-04.md) (Bug 1)
- [deep-fuzz-and-native-repro-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/deep-fuzz-and-native-repro-2026-12-04.md) (Finding #10)

## Notes
- **[Runtime-Reproduced]**: Reproduced 8 times across 25 `search` invocations in `tools/qa/fuzz_session.gd` (seeds `2149`, `2260` x2, `2445`, `2519`, `2556`, `2667`, `2704`) and in standalone repro `tools/qa/fuzz_deep_subsystems.gd` (`C-Repro-Search`).
