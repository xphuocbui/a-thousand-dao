# Bug Report

## Summary
**Title**: `SuccessionScreen` overflows `1280x720` viewport vertically (`2392 px`), pushing confirm/end buttons off-screen
**ID**: BUG-0028
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: UI
- **System**: Game UI / Succession (`src/ui/windows/succession_screen.gd`, `src/ui/windows/full_screen_host.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `FullScreenHost` -> `SuccessionScreen` at `1280x720`
- **Game State**: Mid-life or post-load succession screen in `1280x720` compact single-column mode.

## Reproduction Steps
**Preconditions**: Viewport at `1280x720`.

1. Open `SuccessionScreen` inside `FullScreenHost` (`mid_en`, `mid_vi`, `post_load_en`).
2. Inspect `FullScreenHost` and action bar geometry (`ConfirmSuccession`, `EndPlaythrough`).

**Expected Result**: `SuccessionScreen` scrolls inside `FullScreenHost` (with sticky footer or scroll container sized to viewport height `<= 720 px`), keeping `ConfirmSuccession` and `EndPlaythrough` visible and reachable.
**Actual Result**: `FullScreenHost` expands vertically to `rect=[P: (0.0, 92.0), S: (1280.0, 2392.0)]`, pushing `ConfirmSuccession` and `EndPlaythrough` to `y = 2420.5 px` off the bottom of the `720 px` viewport (`45` overflowing node entries).

## Technical Context
- **Likely affected files**:
  - [succession_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/succession_screen.gd#L251-L278)
  - [full_screen_host.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/full_screen_host.gd#L179-L186)
- **Related systems**: `MapScreen`, `GameSession` succession flow
- **Possible root cause**: `FullScreenHost` / `SuccessionScreen` compact single-column body expands the host container vertically instead of bounding the scroll area to viewport height.
- **Recommended Fix**: Constrain `FullScreenHost` container height to viewport bounds with internal `ScrollContainer` scrolling and keep `SuccessionScreen`'s action bar docked/reachable within `720 px`.

## Evidence
- **Logs**:
  - `ui-crawl-2026-12-04.md`: `FullScreenHost expands vertically to rect=[P: (0.0, 92.0), S: (1280.0, 2392.0)], pushing the bottom action bar (ConfirmSuccession and EndPlaythrough) to y = 2420.5 px` (`45` node entries across `mid_en`, `mid_vi`, `post_load_en`).
- **Visual**: Measured headless geometry in `crawl_ui.gd`.

## Related Issues
- [ui-crawl-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/ui-crawl-2026-12-04.md) (Layout Finding #3)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/crawl_ui.gd` and `tests/integration/ui/ui_all_screens_crawl_test.gd`.
