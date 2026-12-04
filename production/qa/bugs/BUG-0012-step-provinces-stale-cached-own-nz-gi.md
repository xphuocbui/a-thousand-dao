# Bug Report

## Summary
**Title**: `NativeWorldGeo::step_provinces` falls back to stale `cached_own_nz_gi` when caller supplies `own_flat` + `own_nz_offsets`
**ID**: BUG-0012
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: World Simulation (`native/world_core`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: Native world province step (`NativeWorldGeo.step_provinces`)
- **Game State**: `geo.step_map_production(...)` has previously populated `cached_own_nz_gi`.

## Reproduction Steps
**Preconditions**: Run `geo.step_map_production(...)` so `cached_own_nz_gi` holds `[0]`.

1. Call `geo.step_provinces(...)` passing custom `own_flat` (`[0.0, 50.0]`), `own_nz_offsets` (`[0, 1]`), and empty `own_nz_gi = PackedInt32Array()`.
2. Observe `world_sim_core.cpp:485`: `in.own_nz_gi = own_nz_gi_in.size() > 0 ? own_nz_gi_in.ptr() : cached_own_nz_gi.data();`.

**Expected Result**: When `own_nz_gi_in` is empty or shorter than `own_nz_off_in[topo.n_provs]`, both `in.own_nz_offsets` and `in.own_nz_gi` remain `nullptr` so the solver uses dense `in.own_flat`.
**Actual Result**: `in.own_nz_offsets` uses the new `own_nz_off_in` while `in.own_nz_gi` falls back to stale `cached_own_nz_gi.data()` (`[0]`), mapping province output to stale good index `0` (`reg_acc=[0.0, 0.0], nz=[]` instead of `reg_acc=[0.0, 2.0], nz=[1]`), or reading OOB if `own_nz_off_in[topo.n_provs] > cached_own_nz_gi.size()`.

## Technical Context
- **Likely affected files**:
  - [world_sim_core.cpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/world_core/src/world_sim_core.cpp#L481-L493)
- **Related systems**: `Provinces`, `MapProduction`, `WorldSimBackend`
- **Possible root cause**: `NativeWorldGeo::step_provinces` mixes caller-provided `own_nz_off_in` with cached `cached_own_nz_gi.data()` when `own_nz_gi_in` is empty.
- **Recommended Fix**: Enable `in.own_nz_offsets` and `in.own_nz_gi` only when `own_nz_off_in.size() == topo.n_provs + 1`, `own_nz_off_in` is nonnegative monotonic, and `own_nz_gi_in.size() >= own_nz_off_in[topo.n_provs]`; otherwise leave both `nullptr` to fall back cleanly to dense `in.own_flat`.

## Evidence
- **Logs**:
  - `DEEP_FINDING [C-WorldGeo][S2] NativeWorldGeo::step_provinces falls back to stale cached_own_nz_gi when own_nz_gi is empty :: cached_nz_gi=[0] explicit=(reg_acc=[0.0, 2.0] nz=[1]) stale=(reg_acc=[0.0, 0.0] nz=[])`
- **Visual**: None.

## Related Issues
- [static-audit-core-native.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-core-native.md) (Finding #5)
- [deep-fuzz-and-native-repro-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/deep-fuzz-and-native-repro-2026-12-04.md) (Finding #6)

## Notes
- **[Runtime-Reproduced]**: Dynamically reproduced in `C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/qa/fuzz_deep_subsystems.gd`.
