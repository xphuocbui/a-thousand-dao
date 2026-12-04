# Bug Report

## Summary
**Title**: `TerminalApp._db()` crashes on `db events` (`Dictionary.type` unguarded access)
**ID**: BUG-0026
**Severity**: S2-High
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Crash
- **System**: Debug Terminal (`src/debug_terminal/terminal_app.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `TerminalApp._db`
- **Game State**: Active `GameSession` with `events` rows in `WorldDB` lacking a `"type"` key.

## Reproduction Steps
**Preconditions**: Active `GameSession` in debug terminal with recorded `events` in `s.db.all("events")`.

1. Execute `db events` in `TerminalApp`.
2. `_db()` (`terminal_app.gd:1215`) directly accesses `e.type` on event records.

**Expected Result**: `_db()` uses `str(e.get("type", e.get("kind", "")))` safely and lists `events` without throwing script errors.
**Actual Result**: Aborts with `SCRIPT ERROR: Invalid access to property or key 'type' on a base object of type 'Dictionary'.` at `terminal_app.gd:1215`.

## Technical Context
- **Likely affected files**:
  - [terminal_app.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/debug_terminal/terminal_app.gd#L1215)
- **Related systems**: `WorldDB` (`events` table)
- **Possible root cause**: Direct dot-property access `e.type` on dictionaries where `"type"` may be absent.
- **Recommended Fix**: Use `e.get("type", ...)` at `terminal_app.gd:1215`.

## Evidence
- **Logs**:
  - `SCRIPT ERROR: Invalid access to property or key 'type' on a base object of type 'Dictionary'. at: TerminalApp._db (res://src/debug_terminal/terminal_app.gd:1215)`
- **Visual**: None.

## Related Issues
- [deep-fuzz-and-native-repro-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/deep-fuzz-and-native-repro-2026-12-04.md) (Finding #2)

## Notes
- **[Runtime-Reproduced]**: Reproduced during `TerminalApp` REPL fuzzing in `tools/qa/fuzz_deep_subsystems.gd`.
