# Bug Report

## Summary
**Title**: Stale cross-session and cross-life UI state after Save/Load and New Game
**ID**: BUG-0029
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: UI
- **System**: Game UI (`src/ui/greybox/map_screen.gd`, `src/ui/windows/window_host.gd`, `src/ui/windows/full_screen_host.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: All
- **Scene/Level**: `MapScreen._on_load_done`, `_on_start_new_game_done`, `WindowHost`, `FullScreenHost`, `ToastStack`, `DaoDoScreen`
- **Game State**: Loading a save or starting a new game after playing an earlier session.

## Reproduction Steps
**Preconditions**: Active Session A with Z6 `WindowHost` navigation history, deferred toasts queued while `GameMenu` or `FightScreen` is active, snoozed GP alerts/banners, or `DaoDoScreen._migration_notice_shown = true`.

1. Open `GameMenu` and either Load Save B (`_on_load_done`, `map_screen.gd:6418-6464`) or Start New Game (`_on_start_new_game_done`, `map_screen.gd:6476-6510`).
2. `_on_load_done` calls `_restore_frontend_block(...)` (`6434`) without calling `_clear_frontend_life_flags()` (`6004-6024`).
3. Both handlers call `_win.close_panel()` (`window_host.gd:299-306`) and `_full.close_screen()` (`full_screen_host.gd:304-305`), which only toggle `visible = false`, and neither calls `_toast_stack.clear_all()` before `_menu.close_menu()`.

**Expected Result**: Loading a save or starting a new game clears all prior-session frontend flags, `WindowHost` history/cached views, `FullScreenHost` screen state, and deferred `ToastStack` messages.
**Actual Result**: Deferred toasts from Session A flush onto Session B when `GameMenu` closes (`_sync_toast_deferral` at `6380-6386`); `WindowHost` `< Back` navigates into Session A's history; old `_snoozed_alert_ids`, `_gp_*`, `_hint_shown_keys`, `_multi_*`, and `DaoDoScreen._migration_notice_shown` leak across sessions/saves.

## Technical Context
- **Likely affected files**:
  - [map_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd#L6004-L6024)
  - [map_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd#L6380-L6510)
  - [window_host.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/window_host.gd#L299-L306)
  - [full_screen_host.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/full_screen_host.gd#L304-L305)
  - [toast_stack.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/hud/toast_stack.gd)
  - [dao_do_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/dao_do/dao_do_screen.gd#L396)
- **Related systems**: Save/Load UI, `GameMenu`
- **Possible root cause**: Missing `_clear_frontend_life_flags()` in `_on_load_done`, missing `reset_session()` on `WindowHost`/`FullScreenHost`, and missing `_toast_stack.clear_all()` on session swap.
- **Recommended Fix**: Call `_clear_frontend_life_flags()` at the start of `_on_load_done`, add `reset_session()` to `WindowHost` and `FullScreenHost`, and call `_toast_stack.clear_all()` before `_menu.close_menu()` in both `_on_load_done` and `_on_start_new_game_done`.

## Evidence
- **Logs**: None (static audit finding).
- **Visual**: None.

## Related Issues
- [static-audit-ui.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-ui.md) (UI-01)

## Notes
- **[Static-Verified]**: Directly verified at `src/ui/greybox/map_screen.gd:6004-6024, 6380-6510`, `src/ui/windows/window_host.gd:299-306`, `src/ui/windows/full_screen_host.gd:304-305`, and `src/ui/dao_do/dao_do_screen.gd:396`.
