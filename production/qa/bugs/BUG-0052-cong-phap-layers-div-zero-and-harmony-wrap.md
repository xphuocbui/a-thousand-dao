# Bug Report

## Summary
**Title**: `CongPhap` / `CombatPower` divide by `layers - 1` without `layers > 1` guard, and `harmony` / `_harmony_fast` wrap missing elements (`find == -1`) to Earth
**ID**: BUG-0052
**Severity**: S4-Low
**Priority**: P3-Backlog
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Cultivation / Công Pháp (`src/gameplay/cultivation/cong_phap.gd`, `src/gameplay/combat/combat_power.gd`)
- **Frequency**: Rare (<10%)
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: All
- **Scene/Level**: `CongPhap`, `CombatPower`
- **Game State**: Custom/modded/test technique with `layers == 1` (existing `assets/data/items_cong_phap.json` templates all have `layers >= 6`), or element/variant `requires` ID absent from `element_cycle()`.

## Reproduction Steps
**Preconditions**: Technique fixture with `layers = 1` or element ID not in `element_cycle()`.

1. Evaluate `CongPhap.tech_power_for_main`, `bonus_lines`, `_apply_entry_bonuses_numeric` (`cong_phap.gd:328, 384, 471`), or `CombatPower.compute` / `compute_total_with_profile` (`combat_power.gd:177, 306`) on a 1-layer technique (`float(int(layer) - 1) / float(int(layers) - 1)`).
2. Evaluate `CongPhap.harmony` (`358`) or `_harmony_fast` (`451`) with an unknown element (`cycle.find(...) == -1`), passing `-1` into `posmod(..., 5)`.

**Expected Result**: `depth` evaluates to `1.0` when `layers <= 1`, and missing elements (`find < 0`) return `cfg.neutral` without wrapping `-1` to `4` (Earth).
**Actual Result**: `layers == 1` computes `0.0 / 0.0` (`NaN`), and missing elements wrap `posmod(-1 - m, 5)` / `cycle.find == -1` as Earth index `4`.

## Technical Context
- **Likely affected files**:
  - [cong_phap.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/cultivation/cong_phap.gd#L73-L83)
  - [cong_phap.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/cultivation/cong_phap.gd#L328-L471)
  - [combat_power.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/combat_power.gd#L177)
  - [combat_power.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/combat_power.gd#L306)
- **Related systems**: `StatSheet`, `FighterCompiler`
- **Possible root cause**: Unguarded division by `layers - 1` and unguarded `cycle.find(...)` return value `-1` passed to `posmod`.
- **Recommended Fix**: Guard `depth = 1.0 if int(def.layers) <= 1 else float(int(layer) - 1) / float(int(def.layers) - 1)`, return/skip as `cfg.neutral` when `cycle.find(...) < 0`, and omit `-1` indices when building `harmony_idx`.

## Evidence
- **Logs**: None (static audit finding).
- **Visual**: None.

## Related Issues
- [static-audit-combat-dao.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-combat-dao.md) (BUG-12)

## Notes
- **[Static-Verified]**: Directly verified at `src/gameplay/cultivation/cong_phap.gd:73, 83, 328, 358, 384, 451, 471` and `src/gameplay/combat/combat_power.gd:177, 306`.
