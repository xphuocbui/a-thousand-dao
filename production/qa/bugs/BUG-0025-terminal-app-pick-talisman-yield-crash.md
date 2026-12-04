# Bug Report

## Summary
**Title**: `TerminalApp._pick_talisman()` crashes on bare `talisman` command (`Dictionary.yield` key error)
**ID**: BUG-0025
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
- **Scene/Level**: `TerminalApp._pick_talisman`
- **Game State**: Active `GameSession` in debug terminal.

## Reproduction Steps
**Preconditions**: Debug terminal session running.

1. Run bare `talisman`, `phu`, or `phuluc` with no arguments (`terminal_app.gd:542`).
2. `_pick_talisman` (`terminal_app.gd:1295`) evaluates `int(t.yield)` on entries from `assets/data/crafting_talismans.json`.

**Expected Result**: `_pick_talisman` reads `int(t.get("yield_base", 1))` and opens the talisman picker cleanly.
**Actual Result**: Crashes with `SCRIPT ERROR: Invalid access to property or key 'yield' on a base object of type 'Dictionary'.` because `crafting_talismans.json:157` defines `"yield_base"`, not `"yield"`.

## Technical Context
- **Likely affected files**:
  - [terminal_app.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/debug_terminal/terminal_app.gd#L1295)
  - [crafting_talismans.json](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/crafting_talismans.json#L157)
- **Related systems**: `Talismans`
- **Possible root cause**: Outdated field name `t.yield` instead of `t.get("yield_base", ...)` in `_pick_talisman`.
- **Recommended Fix**: Replace `int(t.yield)` with `int(t.get("yield_base", t.get("yield", 1)))` at `terminal_app.gd:1295`.

## Evidence
- **Logs**:
  - `SCRIPT ERROR: Invalid access to property or key 'yield' on a base object of type 'Dictionary'. at: TerminalApp._pick_talisman (res://src/debug_terminal/terminal_app.gd:1295)`
- **Visual**: None.

## Related Issues
- [deep-fuzz-and-native-repro-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/deep-fuzz-and-native-repro-2026-12-04.md) (Finding #1)

## Notes
- **[Runtime-Reproduced]**: Reproduced during `TerminalApp` REPL fuzzing in `tools/qa/fuzz_deep_subsystems.gd`.
