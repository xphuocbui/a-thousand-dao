# Bug Report

## Summary
**Title**: Typical-kit fallback fills all ordinary art slots before `_compile_talismans_and_prep`, silently dropping slotted ordinary talismans
**ID**: BUG-0021
**Severity**: S2-High
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Combat (`src/gameplay/combat/fight/fighter_compiler.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `FighterCompiler.character_build_file`, `_compile_swap_variant`, `_compile_talismans_and_prep`
- **Game State**: Cultivator (`realm = 0`, `slots = 3`) with no technique/weapon/Way arts slots an ordinary-slot combat talisman (e.g., `hoa_cau`, `free_slot = false`).

## Reproduction Steps
**Preconditions**: Character has `c.slotted_talismans` containing an ordinary-slot talisman (`hoa_cau`) and zero non-talisman arts.

1. Compile the fighter via `FighterCompiler` (`character_build_file` lines `371-375` or `_compile_swap_variant` lines `1089-1092`).
2. Because `arts.is_empty()`, `d["arts"]` is filled with `Array(base.arts).slice(0, slots)` (`3` typical ordinary arts).
3. `_compile_talismans_and_prep` (`433`, `1117`, `1296-1377`) counts `ord_count == slots` and skips ordinary slotted talismans at line `1330` (`if not is_free and ord_count >= slots: continue`).

**Expected Result**: Slotted ordinary talismans are compiled into `d["arts"]`, with remaining empty ordinary slots backfilled from the typical kit only if needed.
**Actual Result**: `d["arts"]` contains 3 typical-kit arts (`arts_count=3`), `hoa_cau` is dropped (`found_slotted_hoa_cau=false`), and the report reads `"no arts of its own: fights with the typical kit"`.

## Technical Context
- **Likely affected files**:
  - [fighter_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd#L371-L375)
  - [fighter_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd#L431-L433)
  - [fighter_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd#L1089-L1117)
  - [fighter_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd#L1296-L1377)
- **Related systems**: `CombatService`, `Talismans`
- **Possible root cause**: Typical-kit fallback executes before `_compile_talismans_and_prep`, consuming all ordinary art slots.
- **Recommended Fix**: Run `_compile_talismans_and_prep` (or count ordinary slotted talismans) before applying the typical-kit fallback, only backfilling remaining empty ordinary slots if `d["arts"]` still has no non-talisman arts.

## Evidence
- **Logs**:
  - `PROBE_07_FIGHTER_COMPILER_TYPICAL_TALISMAN_DROP`: `arts_count=3 found_slotted_hoa_cau=false report=["no arts of its own: fights with the typical kit"]`
- **Visual**: None.

## Related Issues
- [static-audit-combat-dao.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-combat-dao.md) (BUG-03)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_07_FIGHTER_COMPILER_TYPICAL_TALISMAN_DROP`)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_07_FIGHTER_COMPILER_TYPICAL_TALISMAN_DROP`).
