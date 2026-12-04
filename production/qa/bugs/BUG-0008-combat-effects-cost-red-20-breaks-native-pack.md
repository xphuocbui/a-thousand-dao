# Bug Report

## Summary
**Title**: Uncommitted `assets/data/combat_effects.json` (`"cost_red": 20` on `"A Thin Stream Flows Far"`) breaks `NativeFightPack.pack_library_cached`
**ID**: BUG-0008
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Combat Data / Native Fight Pack (`assets/data/combat_effects.json`, `src/gameplay/combat/fight/native/native_pack.gd`)
- **Frequency**: Always
- **Regression**: Yes

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: Any native `FightBackend.compile_build_file` invocation
- **Game State**: Dirty working-tree edit in `assets/data/combat_effects.json:95751`

## Reproduction Steps
**Preconditions**: Current dirty working-tree `assets/data/combat_effects.json`.

1. Run `C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/qa/fuzz_deep_subsystems.gd`.
2. Any call to `FightBackend.compile_build_file(gd, ...)` triggers `NativeFightPack.pack_library_cached(gd)`.
3. `pack_library_cached` validates every effect in `combat_effects.json` upfront and encounters `"A Thin Stream Flows Far"` with `"cost_red": 20`.

**Expected Result**: `"cost_red"` is a normalized share (`|cost_red| <= 1.0`, e.g., `0.20`), and `NativeFightPack.pack_library_cached` packs the library so `FightBackend.compile_build_file` matches `FighterCompiler.from_build_file` (`25/25`).
**Actual Result**: `NativeFightPack: pack_library refused: lib effect A Thin Stream Flows Far: Effect eff:A Thin Stream Flows Far: cost_red must be a share (|cost_red| <= 1.0)`. Every `FightBackend.compile_build_file` call fails (`fight_parity=0/25` vs `25/25` before the concurrent edit), while GDScript `FighterCompiler.from_build_file` succeeds on builds that do not reference that effect.

## Technical Context
- **Likely affected files**:
  - [combat_effects.json](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/combat_effects.json#L95751)
  - [native_pack.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/native/native_pack.gd#L992)
  - [fight_backend.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/native/fight_backend.gd#L245)
- **Related systems**: `FightCore`, `NativeFightPack`, `FighterCompiler`
- **Possible root cause**: `"A Thin Stream Flows Far"` in the concurrent working-tree edit specifies `"cost_red": 20` (percentage integer) instead of a decimal share (`0.20`).
- **Recommended Fix**: Change `"cost_red": 20` to `"cost_red": 0.2` (or intended share <= `1.0`) in `assets/data/combat_effects.json:95751`, and run `parity_export.py` / `native_slice_gate.gd` / `fuzz_deep_subsystems.gd` to confirm `25/25` parity returns.

## Evidence
- **Logs**:
  - `ERROR: NativeFightPack: pack_library refused: lib effect A Thin Stream Flows Far: Effect eff:A Thin Stream Flows Far: cost_red must be a share (|cost_red| <= 1.0)`
  - `DEEP_FINDING [B-FightParity][S2] Compile path divergence on randomized build #0..#24 :: gd_err=[] nat_err=["pack_library failed", "pack_library failed"]`
- **Visual**: None.

## Related Issues
- [deep-fuzz-and-native-repro-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/deep-fuzz-and-native-repro-2026-12-04.md) (Finding #3)

## Notes
- **[Working-Tree Regression]**: Introduced by an uncommitted working-tree edit to `assets/data/combat_effects.json:95751` between runs of `tools/qa/fuzz_deep_subsystems.gd` (dropping `fight_parity` from `25/25` to `0/25`); runtime-reproduced in the latest `fuzz_deep_subsystems.gd` run (`exit 0`, `elapsed_ms=82369`).
