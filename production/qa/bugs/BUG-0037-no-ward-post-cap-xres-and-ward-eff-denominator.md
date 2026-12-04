# Bug Report

## Summary
**Title**: Unguarded `1 + we / 100` ward denominator and `no_ward` post-cap subtraction of `_xres` in `BuildFileCompiler` and C++ `build_compiler.hpp`
**ID**: BUG-0037
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Combat (`src/gameplay/combat/fight/build_file_compiler.gd`, `native/fight_core/src/build_compiler.hpp`)
- **Frequency**: Sometimes (10-50%)
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `BuildFileCompiler._to_build` / C++ `fc::build::compile_build_file`
- **Game State**: Build with `no_ward: true`, `reserved = 0.80`, `WM_RESERVED` extra ward `_xres = 0.30` (`reserved_cap = 0.90`), or negative `ward_efficiency_pct <= -100`.

## Reproduction Steps
**Preconditions**: Build compiled through `BuildFileCompiler` or `fc::build::compile_build_file`.

1. Compile a build with `reserved = 0.80`, `_xres = 0.30`, `reserved_cap = 0.90`, and `no_ward: true`.
2. Both compilers compute `reserved = min(reserved_cap, reserved + xres)` (`0.90`) at `build_file_compiler.gd:998` / `build_compiler.hpp:5183`, then subtract `xres` (`0.90 - 0.30 = 0.60`) at `build_file_compiler.gd:1007` / `build_compiler.hpp:5188`.
3. Separately, at `build_file_compiler.gd:883, 897, 1140, 1150-1156` and `build_compiler.hpp:5111, 5126, 5148-5151`, `1 + we / 100` has no lower floor (`ws_floor = 0.1`), causing division by zero / negative values when `we <= -100.0`.

**Expected Result**: Under `no_ward`, `reserved` clamps `st.reserved` alone (`0.80`), and `1 + we / 100` is floored at `_file.ws_floor` (`0.1`, matching `BuildGenerator.estimate_reserved_share`).
**Actual Result**: `no_ward` under-counts legitimate non-ward reservation (`no_ward_reserved=0.600`, expected `0.80`); `we <= -100` produces `INF`/`NAN`/negative ward drain/cost/reserve.

## Technical Context
- **Likely affected files**:
  - [build_file_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/build_file_compiler.gd#L883-L1156)
  - [build_compiler.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/build_compiler.hpp#L5111-L5189)
- **Related systems**: `FightCore`, `BuildGenerator`
- **Possible root cause**: `xres` is added and clamped to `reserved_cap` before `no_ward` subtracts `xres` back out; `eff`/`eff_w` lacks `_file.ws_floor` lower clamp.
- **Recommended Fix**: When `no_ward` is true, compute `reserved = min(reserved_cap, d.reserved)` without adding/subtracting `xres`; floor `eff`/`eff_w` at `_file.ws_floor` (`0.1`) in both GDScript and C++.

## Evidence
- **Logs**:
  - `PROBE_11_BUILD_FILE_COMPILER_NO_WARD_AND_EMPTY_SLOTS`: `no_ward_reserved=0.600 (expected 0.80, got 0.60)`
- **Visual**: None.

## Related Issues
- [static-audit-core-native.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-core-native.md) (Finding #9)
- [static-audit-combat-dao.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-combat-dao.md) (BUG-09)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_11_BUILD_FILE_COMPILER_NO_WARD_AND_EMPTY_SLOTS`)

## Notes
- **[Runtime-Reproduced]**: `no_ward` post-cap `_xres` subtraction reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_11`).
- C++ `build_compiler.hpp:5183-5189` mirror and unguarded `1 + we / 100` denominator in both compilers are **[Static-Verified]**.
