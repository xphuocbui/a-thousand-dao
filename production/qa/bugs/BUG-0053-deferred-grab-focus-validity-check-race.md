# Bug Report

## Summary
**Title**: `MapScreen._close_z7_companion_modals` checks `is_instance_valid` before deferring `grab_focus` instead of inside the deferred invocation
**ID**: BUG-0053
**Severity**: S4-Low
**Priority**: P3-Backlog
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: UI
- **System**: Game UI (`src/ui/greybox/map_screen.gd`)
- **Frequency**: Rare (<10%)
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: All
- **Scene/Level**: `MapScreen._close_z7_companion_modals`
- **Game State**: Closing a Z7 companion modal from a button inside a panel that also frees `_z7_modal_opener` in the same frame.

## Reproduction Steps
**Preconditions**: `_z7_modal_opener` points to a button inside a window/row that gets `queue_free()`'d on rebuild in the same frame the modal closes.

1. Call `MapScreen._close_z7_companion_modals` (`map_screen.gd:8809-8810`).
2. `_close_z7_companion_modals` checks `is_instance_valid(_z7_modal_opener)` synchronously, then calls `_z7_modal_opener.grab_focus.call_deferred()`.
3. Another callback in the same frame queues `_z7_modal_opener` for free before the deferred queue flushes.

**Expected Result**: The deferred callback re-checks `is_instance_valid(opener) and opener.is_inside_tree() and opener.is_visible_in_tree()` before calling `opener.grab_focus()`.
**Actual Result**: `grab_focus.call_deferred()` executes on a freed/exiting `Control`, raising a freed-object error at deferred flush time.

## Technical Context
- **Likely affected files**:
  - [map_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd#L8809-L8810)
- **Related systems**: Z7 Companion Modals (`CompanionMaterialPicker`)
- **Possible root cause**: Validity check happens synchronously before `call_deferred()` rather than inside the deferred lambda/helper.
- **Recommended Fix**: Defer a lambda/helper that re-checks `is_instance_valid(opener) and opener.is_inside_tree() and opener.is_visible_in_tree()` immediately prior to `opener.grab_focus()`.

## Evidence
- **Logs**: None (static audit finding).
- **Visual**: None.

## Related Issues
- [static-audit-ui.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-ui.md) (UI-09)

## Notes
- **[Static-Verified]**: Directly verified at `src/ui/greybox/map_screen.gd:8809-8810`.
