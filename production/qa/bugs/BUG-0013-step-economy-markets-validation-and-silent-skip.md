# Bug Report

## Summary
**Title**: `WorldSimCore::step_economy_markets` missing `R < 0` check, silently skips crafted market on malformed inputs, and has unchecked CSR pointers
**ID**: BUG-0013
**Severity**: S2-High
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
- **Scene/Level**: Native world economy step (`WorldSimCore.step_economy_markets`)
- **Game State**: Malformed `n_regions = -1` or truncated/omitted crafted-market arrays when `n_craft_classes > 0 && n_craft_kinds > 0`.

## Reproduction Steps
**Preconditions**: `world_core` native extension loaded.

1. Call `WorldSimCore.step_economy_markets(...)` with `n_craft_classes = 1`, `n_craft_kinds > 0`, and truncated crafted arrays (`grp_offsets`, `grp_inv_n`, `rec_*`, etc.).
2. Or pass `n_regions = -1` (bypassing `M <= 0 || C <= 0 || K <= 0 || G <= 0` at `world_sim_core.cpp:727`) or omit `grp_offsets`/`rec_*` while passing `cc_rec_offsets` > 0.

**Expected Result**: `step_economy_markets` rejects `R < 0`, `NG < 0`, `NR <= 0`, and malformed/short crafted CSR arrays by returning `Dictionary()` with an error instead of crashing or silently dropping crafted markets.
**Actual Result**: Truncated crafted inputs silently skip crafted simulation (`mcc_p_new` omitted while returning a non-empty base dict without error); omitted `grp_offsets`/`grp_inv_n`/`rec_*` arrays leave `in.n_craft_classes = CC` with `nullptr` pointers dereferenced in `world_economy_solver.hpp:684-692, 744-758`; `n_regions = -1` passes `world_sim_core.cpp:727` and wraps `static_cast<size_t>(R) * C` at `world_economy_solver.hpp:326`.

## Technical Context
- **Likely affected files**:
  - [world_sim_core.cpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/world_core/src/world_sim_core.cpp#L722-L729)
  - [world_sim_core.cpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/world_core/src/world_sim_core.cpp#L893-L966)
  - [world_economy_solver.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/world_core/src/world_economy_solver.hpp#L324-L345)
  - [world_economy_solver.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/world_core/src/world_economy_solver.hpp#L684-L692)
  - [world_economy_solver.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/world_core/src/world_economy_solver.hpp#L744-L758)
- **Related systems**: `WorldMarkets`, `WorldSimBackend`
- **Possible root cause**: Missing `R < 0` check at `727`, missing length/bounds validation for `grp_*` and `rec_*` arrays at `895-926`, and silent fallthrough skipping `in.n_craft_classes` assignment when earlier crafted checks fail.
- **Recommended Fix**: Add `R < 0` to line `727`, validate `NG >= 0`, `NR > 0`, and exact required lengths/CSR index bounds for `grp_offsets`, `grp_gi`, `grp_inv_n`, `rec_is_named`, `rec_share`, `rec_grp_idx`, `rec_ing_offsets`, `rec_ing_gi`, and `rec_ing_a`, and return `Dictionary()` on any invalid crafted input.

## Evidence
- **Logs**:
  - `DEEP_FINDING [C-WorldSim][S2] WorldSimCore::step_economy_markets silently skips crafted simulation on truncated crafted inputs :: returned non-empty base dict without error and omitted mcc_p_new despite n_craft_classes=1`
- **Visual**: None.

## Related Issues
- [static-audit-core-native.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-core-native.md) (Finding #4)
- [deep-fuzz-and-native-repro-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/deep-fuzz-and-native-repro-2026-12-04.md) (Finding #7)

## Notes
- **[Runtime-Reproduced]**: Silent crafted-market skip on truncated crafted inputs reproduced in `tools/qa/fuzz_deep_subsystems.gd`.
- `R < 0` wrap and null CSR pointer dereferences in `world_economy_solver.hpp:324-345, 684-692, 744-758` are **[Static-Verified]**.
