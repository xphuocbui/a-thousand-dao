# Bug Report

## Summary
**Title**: `BuildGenerator._equip_build` ignores `single_artifact` slot risk during fast extra-slot assignment
**ID**: BUG-0045
**Severity**: S3-Medium
**Priority**: P3-Backlog
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: NPC Build Generator (`src/gameplay/build/build_generator.gd`)
- **Frequency**: Rare (<10%)
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: All
- **Scene/Level**: `BuildGenerator._equip_build`
- **Game State**: Higher-realm NPC (`realm_extra >= 2`, `count >= 6`) holding a `single_artifact` effect/node when `_gd_slot_risks(_gd)["has_neg"] == false`.

## Reproduction Steps
**Preconditions**: NPC build generated via `BuildGenerator._equip_build` with `single_artifact` slot risk active and `_gd_slot_risks(_gd)["has_neg"] == false`.

1. Inspect `BuildGenerator._equip_build` (`build_generator.gd:1537, 1554-1560`).
2. `no_neg_slots` only checks `not bool(_gd_slot_risks(_gd)["has_neg"]) and _tree_slot_flags(_tree)[1].is_empty()`.
3. Line `1555` (`if no_neg_slots and extra_used < realm_extra: slot = EquipSlots.EXTRA`) bypasses `StatSheet` + `EquipSlots.slot_for` without checking `has_single` (`single_artifact`), unlike `pick_natal_target` (`2005`) and `_try_equip_item_on_char` (`2832`).

**Expected Result**: `_equip_build` enforces `extra_used == 0 or not has_single` (or falls back to `_slot_risk_check` / `EquipSlots.slot_for`), never placing `> 1` artifact in `EquipSlots.EXTRA` under `single_artifact`.
**Actual Result**: `_equip_build` can equip multiple artifacts into `EquipSlots.EXTRA` for an NPC affected by `single_artifact`.

## Technical Context
- **Likely affected files**:
  - [build_generator.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/build/build_generator.gd#L1537-L1560)
- **Related systems**: `EquipSlots`, `StatSheet`
- **Possible root cause**: Fast-path guard `no_neg_slots` omits `has_single` check.
- **Recommended Fix**: Include `_slot_risk_check` (or check `extra_used == 0 or not has_single` from `_gd_slot_risks` / `_tree_slot_flags`) in `_equip_build`'s fast-path condition.

## Evidence
- **Logs**: None (static audit finding).
- **Visual**: None.

## Related Issues
- [static-audit-combat-dao.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-combat-dao.md) (BUG-11)

## Notes
- **[Static-Verified]**: Directly verified at `src/gameplay/build/build_generator.gd:1537, 1554-1560` vs `2005` and `2832`.
