# Bug Report

## Summary
**Title**: Multi-artifact Tier-2 barter double-allocates the same NPC base slot and double-pins `equip_slots`
**ID**: BUG-0039
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Economy / Barter (`src/gameplay/economy/market_barter.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `MarketBarter.appraise_barter`, `MarketBarter.commit_barter`
- **Game State**: Player offers 2+ artifacts fitting the same NPC single-capacity base slot (e.g., two `"weapon"` swords) in a single Tier-2 barter.

## Reproduction Steps
**Preconditions**: NPC has an empty (or weak) `"weapon"` base slot; player offers two `"weapon"` artifacts with `g_eval > 0` and `fit_raw >= 0`.

1. Call `MarketBarter.appraise_barter` (`market_barter.gd:220`), which evaluates every player item independently against the static pre-trade `npc["equipped"]` and `npc["equip_slots"]` snapshot (`_pick_artifact_slot_target`, `market_eval.gd:2239-2275`).
2. Call `MarketBarter.commit_barter` (`492-508`), which loops through won artifacts and unconditionally appends each `unit_id` to `npc["equipped"]` and sets `eslots[unit_id] = tslot` (`500-506`).

**Expected Result**: `commit_barter` (or multi-item appraisal) updates slot allocation incrementally via `EquipSlots.assign`, placing only one artifact in `"weapon"` and routing the second to another eligible/`EXTRA` slot or unequipped inventory.
**Actual Result**: Both newly traded swords are appended to `npc["equipped"]` and both get `npc["equip_slots"][id] == "weapon"` (`weapon_slots_assigned=2`).

## Technical Context
- **Likely affected files**:
  - [market_barter.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market_barter.gd#L220)
  - [market_barter.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market_barter.gd#L492-L508)
  - [market_eval.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market_eval.gd#L2239-L2275)
- **Related systems**: `EquipSlots`, `BarterWindow`
- **Possible root cause**: Independent per-item appraisal against a static pre-trade NPC equipment snapshot without incremental slot simulation in `commit_barter`.
- **Recommended Fix**: Simulate/re-run `EquipSlots.assign` on a working copy of `npc`'s equipped state per won artifact inside `commit_barter` (or across the bundle in `appraise_barter`).

## Evidence
- **Logs**:
  - `PROBE_17_BARTER_DOUBLE_SLOT_ALLOC`: `barter_ok=true reason='' slot1='weapon' slot2='weapon' weapon_slots_assigned=2`
- **Visual**: None.

## Related Issues
- [static-audit-world-session.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-world-session.md) (BUG-06)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_17_BARTER_DOUBLE_SLOT_ALLOC`)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_17_BARTER_DOUBLE_SLOT_ALLOC`).
