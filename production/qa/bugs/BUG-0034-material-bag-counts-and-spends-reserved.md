# Bug Report

## Summary
**Title**: `MaterialBag.count` and `MaterialBag.spend` count and consume `reserved: true` crafting materials
**ID**: BUG-0034
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Crafting / Items (`src/gameplay/items/material_bag.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `MaterialBag.count`, `MaterialBag.spend` (used by `formations.gd` & `talismans.gd`)
- **Game State**: Character owns a material stack marked `reserved: true` (reserved for an active crafting job).

## Reproduction Steps
**Preconditions**: Character has a material record (e.g., `linh_thach_khoang`, `rarity = 1`, `qty = 2`) with `reserved = true` in `WorldDB`.

1. Call `MaterialBag.count(c, gd, db, 1)`.
2. Call `MaterialBag.spend(c, gd, db, 1, 1)`.

**Expected Result**: `MaterialBag` excludes `reserved`, `consigned`, and `destroyed_year` items (matching outbound item rules), returning `0` counted and `0` spent.
**Actual Result**: `MaterialBag.count` counts the reserved material (`2`) and `MaterialBag.spend` deducts `1` from the reserved stack (`remaining_qty=1`), corrupting active crafting reservations.

## Technical Context
- **Likely affected files**:
  - [material_bag.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/items/material_bag.gd#L14-L35)
- **Related systems**: `Formations`, `Talismans`, `Refinery`
- **Possible root cause**: `MaterialBag.count()` and `MaterialBag.spend()` only check `it.kind == "material"` and `rarity >= rarity`, omitting `reserved`, `consigned`, and `destroyed_year` filters.
- **Recommended Fix**: Filter out items with `bool(it.get("reserved", false))`, `bool(it.get("consigned", false))`, or `it.get("destroyed_year", null) != null` in both `MaterialBag.count` and `MaterialBag.spend`, and add `tests/unit/items/material_bag_test.gd` (flagged as a coverage gap in `tests/regression-suite.md`).

## Evidence
- **Logs**:
  - `PROBE_21_MATERIAL_BAG_EDGE_CASES`: `tpl='linh_thach_khoang' rarity=1 reserved_mat_counted=2 spent=1 remaining_qty=1`
- **Visual**: None.

## Related Issues
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_21_MATERIAL_BAG_EDGE_CASES`)
- [regression-suite.md](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/regression-suite.md) (Section 4 `MaterialBag` coverage gap)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_21_MATERIAL_BAG_EDGE_CASES`), and verified directly at `src/gameplay/items/material_bag.gd:14-35`.
