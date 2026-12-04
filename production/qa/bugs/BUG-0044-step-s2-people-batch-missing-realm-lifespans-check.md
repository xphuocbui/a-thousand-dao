# Bug Report

## Summary
**Title**: `WorldSimCore::step_s2_people_batch` omits `realm_lifespans.size() < n_realms` boundary validation
**ID**: BUG-0044
**Severity**: S3-Medium
**Priority**: P3-Backlog
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Crash
- **System**: World Simulation (`native/world_core`)
- **Frequency**: Rare (<10%)
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: All (C++17 `world_core`)
- **Scene/Level**: `WorldSimCore::step_s2_people_batch` -> `wc::solve_s2_people_batch`
- **Game State**: Caller passes `realm_lifespans` shorter than `n_realms` (production GDScript callers currently supply matching lengths).

## Reproduction Steps
**Preconditions**: `world_core` native extension loaded.

1. Call `WorldSimCore.step_s2_people_batch` with valid `beast_lifespans` and `realm_max_stages` (`size >= n_realms`) and an empty or truncated `realm_lifespans` array (`size < n_realms`).
2. `world_sim_core.cpp:1189-1192` validates `beast_lifespans` and `realm_max_stages` but omits `realm_lifespans`, assigning raw `in.realm_lifespans = realm_lifespans.ptr()` at line `1249`.
3. `wc::solve_s2_people_batch` (`world_people_solver.hpp:334, 339`) reads `in.realm_lifespans[realm]`.

**Expected Result**: `step_s2_people_batch` validates `realm_lifespans.size() < n_realms` and uses `ptr_or_null(realm_lifespans, n_realms)`, rejecting malformed callers cleanly.
**Actual Result**: An empty or short `realm_lifespans` array bypasses validation and causes an out-of-bounds read at `world_people_solver.hpp:334, 339`.

## Technical Context
- **Likely affected files**:
  - [world_sim_core.cpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/world_core/src/world_sim_core.cpp#L1189-L1192)
  - [world_sim_core.cpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/world_core/src/world_sim_core.cpp#L1249)
  - [world_people_solver.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/world_core/src/world_people_solver.hpp#L256)
  - [world_people_solver.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/world_core/src/world_people_solver.hpp#L334-L339)
- **Related systems**: `WorldSimBackend`, `WorldTicker`
- **Possible root cause**: `realm_lifespans` omitted from the `n_realms` validation check at `world_sim_core.cpp:1189-1190`.
- **Recommended Fix**: Add `realm_lifespans.size() < n_realms` to `world_sim_core.cpp:1190` and assign `ptr_or_null(realm_lifespans, n_realms)` at line `1249`.

## Evidence
- **Logs**: None (static audit finding).
- **Visual**: None.

## Related Issues
- [static-audit-core-native.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-core-native.md) (Finding #6)
- `BUG-0001` (`NativeWorldGeo::bake` crash and bounds checks)

## Notes
- **[Static-Verified]**: Directly verified at `native/world_core/src/world_sim_core.cpp:1189-1192, 1249` and `native/world_core/src/world_people_solver.hpp:256, 334, 339`.
