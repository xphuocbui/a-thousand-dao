# Bug Report

## Summary
**Title**: `TalismanScreen` auto-dismiss timers trigger full `_build()` stealing focus + unguarded `_search_edit.has_focus()`
**ID**: BUG-0050
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: UI
- **System**: Game UI / Talisman Screen (`src/ui/windows/talisman_screen.gd`)
- **Frequency**: Often (>50%)
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: All
- **Scene/Level**: `TalismanScreen._unhandled_input`, `_clear_refusal`, `_clear_toast`
- **Game State**: User triggers a toast or refusal in `TalismanScreen` and immediately focuses `_search_edit` (`Ctrl+F`) to type.

## Reproduction Steps
**Preconditions**: `TalismanScreen` open with `not view.is_empty()`.

1. Trigger a toast or refusal banner (which arms a 2s/3s one-shot timer calling `_clear_refusal()` or `_clear_toast()` at `talisman_screen.gd:2488-2498`).
2. Immediately press `Ctrl+F` to focus `_search_edit` and begin typing.
3. Also note `_unhandled_input` (`653`) calls `_search_edit == null or not _search_edit.has_focus()` without `is_instance_valid(_search_edit)` (unlike line `635`).

**Expected Result**: `_clear_refusal()` and `_clear_toast()` update only the toast/refusal label node in place without destroying `_search_edit` or stealing focus, and line `653` checks `is_instance_valid(_search_edit)`.
**Actual Result**: When the 2–3s timer fires, `_clear_toast()`/`_clear_refusal()` calls full `_build()`, freeing and recreating `_search_edit` and dropping keyboard focus mid-keystroke; additionally, `KEY_Q` at `653` can hit a freed-instance error if `_search_edit` is freed before being cleared.

## Technical Context
- **Likely affected files**:
  - [talisman_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/talisman_screen.gd#L653)
  - [talisman_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/talisman_screen.gd#L2488-L2498)
- **Related systems**: `FullScreenHost`
- **Possible root cause**: Auto-dismiss callbacks rebuild the entire screen tree via `_build()` instead of toggling the banner label node, and line `653` omits `is_instance_valid(_search_edit)`.
- **Recommended Fix**: Update `_clear_refusal()` and `_clear_toast()` to hide/clear the banner node in place rather than calling `_build()`, and guard `_search_edit` with `is_instance_valid(_search_edit)` at `talisman_screen.gd:653`.

## Evidence
- **Logs**: None (static audit finding).
- **Visual**: None.

## Related Issues
- [static-audit-ui.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-ui.md) (UI-08)

## Notes
- **[Static-Verified]**: Directly verified at `src/ui/windows/talisman_screen.gd:653` and `2488-2498`.
