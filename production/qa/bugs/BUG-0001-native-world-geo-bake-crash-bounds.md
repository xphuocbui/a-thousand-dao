# Bug Report

## Summary
**Title**: `NativeWorldGeo::bake` aborts process (`std::length_error`) on `n_provs = -1` and omits `n_terrs`, `n_res`, and CSR bounds checks
**ID**: BUG-0001
**Severity**: S1-Critical
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Crash
- **System**: World Simulation (`native/world_core`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: Headless native GDExtension call (`NativeWorldGeo.bake`)
- **Game State**: Malformed or negative topology inputs passed to `NativeWorldGeo.bake()`

## Reproduction Steps
**Preconditions**: `world_core` native extension loaded in Godot 4.7.1.

1. Call `NativeWorldGeo.bake({"n_provs": -1})` (or pass `n_terrs = -1`, `n_res = -1`, or mismatched `loc_ridx` / `loc_pidx` / `hs_*` / `ss_*` / `site_*` array sizes).
2. Observe `native/world_core/src/world_sim_core.cpp:223` executes `topo.prov_hash_prefix.assign(static_cast<size_t>(topo.n_provs), wc::FNV1A_OFFSET)` before line `307` checks `topo.n_provs < 0`.

**Expected Result**: `NativeWorldGeo.bake()` validates all counts (`n_provs`, `n_terrs`, `n_res` >= 0) and all `wd_*`, `loc_*`, `hs_*`, `ss_*`, and `site_*` array/CSR bounds first, returning `false` cleanly without crashing or accepting corrupted topology.
**Actual Result**: `n_provs = -1` wraps `static_cast<size_t>(-1)` and aborts the Godot process with `std::length_error: cannot create std::vector larger than max_size()`. Negative `n_terrs = -1`, `n_res = -1`, and mismatched `loc_ridx` (`size 0` vs `loc_pidx` `size 1`) return `true` instead of rejecting.

## Technical Context
- **Likely affected files**:
  - [world_sim_core.cpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/world_core/src/world_sim_core.cpp#L201-L340)
- **Related systems**: `WorldSimBackend`, `WorldTicker`
- **Possible root cause**: `NativeWorldGeo::bake` assigns `topo.prov_hash_prefix` at line `223` before checking `topo.n_provs < 0` at line `307`, omits `n_terrs < 0` and `n_res < 0` checks (`201`, `204`, `307`), and omits size/CSR-offset checks for `wd_sidx`/`wd_share`, `loc_*`, `hs_*`, `ss_*`, and `site_*`.
- **Recommended Fix**: Validate `n_provs >= 0`, `n_terrs >= 0`, `n_res >= 0` at entry before any `assign`/`resize` using `static_cast<size_t>(...)`, and add length and CSR-offset bounds checks for `wd_*`, `loc_*`, `hs_*`, `ss_*`, and `site_*`.

## Evidence
- **Logs**:
  - `terminate called after throwing an instance of 'std::length_error' what(): cannot create std::vector larger than max_size()`
  - `DEEP_FINDING [C-WorldGeo][S3] NativeWorldGeo.bake accepts negative n_terrs=-1 and n_res=-1 :: bake() returned true instead of rejecting`
  - `DEEP_FINDING [C-WorldGeo][S3] NativeWorldGeo.bake accepts mismatched loc_ridx (size 0 vs loc_pidx size 1) :: bake() returned true`
- **Visual**: None (headless native probe).

## Related Issues
- [static-audit-core-native.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-core-native.md) (Finding #6)
- [deep-fuzz-and-native-repro-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/deep-fuzz-and-native-repro-2026-12-04.md) (Findings #5 & #8)
- `BUG-0044` (`WorldSimCore::step_s2_people_batch` missing `realm_lifespans` check)

## Notes
- **[Runtime-Reproduced]**: `n_provs = -1` `std::length_error` abort observed in initial run of `C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/qa/fuzz_deep_subsystems.gd` before isolating crashing input; `n_terrs = -1`, `n_res = -1`, and `loc_ridx` mismatch reproduced in latest full run (`exit 0`, `elapsed_ms=82369`).
- Remaining `wd_*`, `hs_*`, `ss_*`, `site_*` unchecked bounds are **[Static-Verified]** at `native/world_core/src/world_sim_core.cpp:260-340`.
