# Bug Report

## Summary
**Title**: `EffectCompiler` omits `"not_art_id"` from `FILTER_KEYS` / `_FILTER_KEYS_SET`, rejecting valid `"mod"` filters
**ID**: BUG-0035
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Combat (`src/gameplay/combat/fight/effect_compiler.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `EffectCompiler._action` (invoked via `FighterProfileLoader`)
- **Game State**: Compiling an effect `"mod"` action that specifies `"not_art_id"`.

## Reproduction Steps
**Preconditions**: `FighterProfile` or effect definition containing a `"mod"` action with `"not_art_id": "<art_id>"` (e.g. used in `assets/data/combat_effects.json` `"Fished from the Shallows"`, `"Noon on One Side"`).

1. Compile via `EffectCompiler` (`effect_compiler.gd:23, 36-38, 202-205`).
2. Line `204` checks `if not _mod_keys.has(ks) and not _FILTER_KEYS_SET.has(ks)`.

**Expected Result**: `"not_art_id"` is accepted in `FILTER_KEYS` / `_FILTER_KEYS_SET` (matching `BuildFileCompiler`, `NativeFightPack`, and C++ `pack_common.hpp:641`).
**Actual Result**: Compilation fails with `errors=["probe[0] (probe:not_art_id): mod key not_art_id is not in the engine"]`.

## Technical Context
- **Likely affected files**:
  - [effect_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/effect_compiler.gd#L23)
  - [effect_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/effect_compiler.gd#L36-L38)
  - [effect_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/effect_compiler.gd#L202-L205)
- **Related systems**: `FighterProfileLoader`, `BuildFileCompiler`, `NativeFightPack`
- **Possible root cause**: `"not_art_id"` was added to `BuildFileCompiler` (`build_file_compiler.gd:508`), `NativeFightPack` (`native_pack.gd:319`), and C++ `pack_common.hpp`, but omitted from `EffectCompiler.FILTER_KEYS` / `_FILTER_KEYS_SET`.
- **Recommended Fix**: Add `"not_art_id"` to `EffectCompiler.FILTER_KEYS` and `_FILTER_KEYS_SET`.

## Evidence
- **Logs**:
  - `PROBE_04_EFFECT_COMPILER_NOT_ART_ID`: `compiled=false errors=["probe[0] (probe:not_art_id): mod key not_art_id is not in the engine"]`
- **Visual**: None.

## Related Issues
- [static-audit-combat-dao.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-combat-dao.md) (BUG-07)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_04_EFFECT_COMPILER_NOT_ART_ID`)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_04_EFFECT_COMPILER_NOT_ART_ID`).
