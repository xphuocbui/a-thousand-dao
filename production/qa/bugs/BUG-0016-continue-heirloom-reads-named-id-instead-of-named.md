# Bug Report

## Summary
**Title**: Continue-mode heirloom retention reads `"named_id"` instead of `"named"`, losing non-unique named artifacts
**ID**: BUG-0016
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Session / Succession (`src/gameplay/session/game_session.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `GameSession._settle_continue_heir_estate`
- **Game State**: `continue` playthrough where player owns an unequipped non-`unique` named artifact (`kind == "artifact"`, `named != ""`, `unique == false`).

## Reproduction Steps
**Preconditions**: Active `continue` mode playthrough with an unequipped non-`unique` named artifact (e.g., `named = "blade-edge-hiding-robe"`).

1. Die and trigger succession via `GameSession.succeed_heir(...)`.
2. `_settle_continue_heir_estate` (`game_session.gd:11267`) evaluates `var is_named: bool = kind == "artifact" and (str(it.get("named_id", "")) != "" or bool(it.get("unique", false)))`.

**Expected Result**: `_settle_continue_heir_estate` reads `"named"` (matching `ItemFactory`, `WorldDB._named_ix`, `discard_bound_artifact`, and `_codex_note_item`) and retains the named artifact as an heirloom for the heir.
**Actual Result**: `it.get("named_id", "")` is `""`, so `is_named` evaluates `false` and the named artifact is treated as a non-heirloom item and lost to the estate (`owner_after='l49'` instead of `heir='p5244'`).

## Technical Context
- **Likely affected files**:
  - [game_session.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd#L11267)
- **Related systems**: `ItemFactory`, `WorldDB._named_ix`, `SuccessionScreen`
- **Possible root cause**: Typo reading `"named_id"` instead of `"named"` in `_settle_continue_heir_estate`.
- **Recommended Fix**: Update `game_session.gd:11267` to `str(it.get("named", it.get("named_id", ""))) != ""`.

## Evidence
- **Logs**:
  - `PROBE_14_CONTINUE_HEIRLOOM_NAMED_ID`: `item.named='blade-edge-hiding-robe' item.named_id='' owner_after='l49' (heir='p5244', lost=true)`
- **Visual**: None.

## Related Issues
- [static-audit-world-session.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-world-session.md) (BUG-03)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_14_CONTINUE_HEIRLOOM_NAMED_ID`)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_14_CONTINUE_HEIRLOOM_NAMED_ID`).
