# Bug Report

## Summary
**Title**: `Fight::move_own_debuffs` drops `by_dtype` and `each` (`stack_timers`) when merging onto an existing status
**ID**: BUG-0011
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Combat (`native/fight_core`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: Combat execution (`fc::Fight::move_own_debuffs`, `fc::Fight::pulse`)
- **Game State**: Both fighters hold an active debuff with per-stack timers (`each`) or per-dtype stacks (`by_dtype`, e.g. `sundered`, `drunk`), and caster executes `V_MOVE_OWN_DEBUFFS`.

## Reproduction Steps
**Preconditions**: Both `SIDE_A` and `SIDE_B` hold an active status with `by_dtype` (e.g., `sundered`: `2` on A, `1` on B) or `stack_timers: true` (`drunk`: `2` on A, `1` on B).

1. Execute `move_own_debuffs(SIDE_A, 0.001)` (`fight_engine.hpp:2036, 2118-2123`).
2. Observe `ot.present == true` enters lines `2118-2123`, which only adds `ot.stacks` and takes `std::max(ot.until, stt.until)`, skipping `stt.each`, `stt.by_dtype`, and `stt.base_stacks`.
3. Advance to the next `Fight::pulse(SIDE_B)` (`fight_engine.hpp:1664-1719`).

**Expected Result**: `ot.each`, `ot.by_dtype`, and `ot.base_stacks` are merged alongside `ot.stacks` (with fresh timer IDs, `-1` duration preservation, and cap clamping), keeping `3.00` stacks after `pulse()`.
**Actual Result**: Immediately after `move_own_debuffs`, `SIDE_B` has `3.00` stacks, then on the next `pulse(SIDE_B)` at `t=1000`, `pulse()` recalculates `stacks` from `ot.each` / `ot.by_dtype` and silently drops `SIDE_B` back to `1.00` stack.

## Technical Context
- **Likely affected files**:
  - [fight_engine.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp#L2036-L2154)
  - [fight_engine.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp#L1664-L1719)
- **Related systems**: Combat status timers (`stack_timers`), `sundered`, `V_MOVE_OWN_DEBUFFS`
- **Possible root cause**: The `!ot.present` branch (`2124-2154`) copies `base_stacks`, `base_until`, `by_dtype`, and `each`, whereas the `ot.present` merge branch (`2118-2123`) only updates `stacks` and `until`.
- **Recommended Fix**: In `fight_engine.hpp:2118-2123`, merge `stt.each` timers (with fresh `o.next_status_timer_id++`), `stt.by_dtype`, and `stt.base_stacks`/`stt.base_until` into `ot`, clamp respecting `d.has_cap`, and preserve `-1` duration if either `ot.until < 0` or `stt.until < 0`.

## Evidence
- **Logs**:
  - `DEEP_FINDING [B-FightS2][S2] Fight::move_own_debuffs drops by_dtype on merge (sundered) :: after_move=3.00 -> after_pulse(t=1000)=1.00 (expected 3.00)`
  - `DEEP_FINDING [B-FightS2][S2] Fight::move_own_debuffs drops each (stack_timers) on merge (drunk) :: after_move=3.00 -> after_pulse(t=1000)=1.00 (expected 3.00)`
- **Visual**: None.

## Related Issues
- [static-audit-core-native.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-core-native.md) (Finding #3)
- [deep-fuzz-and-native-repro-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/deep-fuzz-and-native-repro-2026-12-04.md) (Finding #4)

## Notes
- **[Runtime-Reproduced]**: Dynamically reproduced via `FightProbeAdapter` in `C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/qa/fuzz_deep_subsystems.gd`, and confirmed at `native/fight_core/src/fight_engine.hpp:2118-2123`.
