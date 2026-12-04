# Bug Report

## Summary
**Title**: `DaoWay.prep_choice_catalog` fallback out of sync with `combat_engine.json` (`thien_dao_rewrite`, string-mode `luan_hoi_path` & `ky_go_sacrifice`)
**ID**: BUG-0020
**Severity**: S2-High
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Dao / The Way (`src/gameplay/dao/dao_way.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `DaoWay.prep_choice_catalog`, `available_prep_choices`, `validate_prep_choice_value`
- **Game State**: Partial/fixture `GameData` or `gd == null` where `PREP_CHOICES` is absent from `combat_engine.json`.

## Reproduction Steps
**Preconditions**: `gd == null` or `GameData` lacks `PREP_CHOICES`.

1. Call `DaoWay.prep_choice_catalog(gd)` / `DaoWay.available_prep_choices(c, gd)`.
2. Inspect `"thien_dao_*"`, `"luan_hoi_path"`, and `"ky_go_sacrifice"` definitions (`dao_way.gd:2529-2671`).

**Expected Result**: Fallback catalog uses `"thien_dao_law"`, `"luan_hoi_path"` (`mode: "int_range"`, `0..5`), and `"ky_go_sacrifice"` (`mode: "int_range"`, `-1..15`), matching `combat_engine.json`.
**Actual Result**: Fallback emits `"thien_dao_rewrite"` (`has_thien_dao_law=false`), and defines `"luan_hoi_path"` and `"ky_go_sacrifice"` as `"mode": "single"` strings, causing `BuildFileCompiler._apply_prep_choices` to evaluate every non-empty string to `1.0`.

## Technical Context
- **Likely affected files**:
  - [dao_way.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/dao/dao_way.gd#L2529-L2671)
- **Related systems**: `BuildFileCompiler`, `combat_engine.json`, `combat_effects.json`
- **Possible root cause**: Hardcoded fallback table in `DaoWay.prep_choice_catalog` was not updated when `PREP_CHOICES` in `combat_engine.json` changed.
- **Recommended Fix**: Update fallback entries in `DaoWay.prep_choice_catalog` to `"thien_dao_law"`, `"luan_hoi_path"` (`int_range` `0..5`), and `"ky_go_sacrifice"` (`int_range` `-1..15`).

## Evidence
- **Logs**:
  - `PROBE_06_DAOWAY_PREP_CATALOG_FALLBACK`: `has_thien_dao_rewrite=true has_thien_dao_law=false luan_hoi_path.mode='single' ky_go_sacrifice.mode='single'`
- **Visual**: None.

## Related Issues
- [static-audit-combat-dao.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-combat-dao.md) (BUG-02)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_06_DAOWAY_PREP_CATALOG_FALLBACK`)
- `BUG-0019` (`prep_choices` compiler mismatches)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_06_DAOWAY_PREP_CATALOG_FALLBACK`).
