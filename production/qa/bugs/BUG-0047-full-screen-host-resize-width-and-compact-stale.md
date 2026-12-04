# Bug Report

## Summary
**Title**: `FullScreenHost` does not update width clamping or `compact` layout on viewport resize to `1280x720`
**ID**: BUG-0047
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: UI
- **System**: Game UI / FullScreenHost (`src/ui/windows/full_screen_host.gd`, `src/ui/greybox/map_screen.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: All
- **Scene/Level**: `FullScreenHost._show`, `MapScreen._sync_compact_windows`
- **Game State**: Player opens `AbodeScreen`, `TribulationScreen`, `RefiningWindow`, `TalismanScreen`, or `AuctionHouse` at `1920x1080`, then resizes viewport down to `1280x720`.

## Reproduction Steps
**Preconditions**: Game running at `1920x1080`.

1. Open `AbodeScreen` (`column_width()` `1440` vs `900` compact), `TribulationScreen` (`1360` vs `900` compact), `RefiningWindow` (`1440`), `TalismanScreen` (`1440`), or `AuctionHouse` (`1200`).
2. `FullScreenHost._show` (`full_screen_host.gd:308-327`) computes `_column.custom_minimum_size` once (`1360`–`1440`).
3. Resize the game window down to `1280x720`: `MapScreen._apply_scale()` (`517-538`) invokes `_sync_compact_windows()` (`4275-4301`), which updates `_win`, `_places`, and `_panel`, omitting `_full` screens.

**Expected Result**: `FullScreenHost` recomputes `_column.custom_minimum_size` from the new viewport width and propagates `is_compact` to full-screen overlays on resize.
**Actual Result**: `_column.custom_minimum_size.x` stays `1360`–`1440`, overflowing the `1280 px` viewport horizontally, and `AbodeScreen` / `TribulationScreen` fail to switch into `compact` (`900 px`) layout.

## Technical Context
- **Likely affected files**:
  - [full_screen_host.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/full_screen_host.gd#L308-L327)
  - [map_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd#L517-L538)
  - [map_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd#L4275-L4301)
  - [abode_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/abode_screen.gd#L162)
  - [tribulation_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/tribulation_screen.gd#L68)
- **Related systems**: `RefiningWindow`, `TalismanScreen`, `AuctionHouse`
- **Possible root cause**: `FullScreenHost` does not react to viewport `resized` / `size_changed`, and `MapScreen._sync_compact_windows` excludes `_full`.
- **Recommended Fix**: Add `sync_width()` on `FullScreenHost` (called on `resized` and from `MapScreen._sync_compact_windows`) to reclamp `_column.custom_minimum_size.x`, propagate `is_compact` to full-screen overlays, and rebuild `_full.current()` when `compact` flips while visible.

## Evidence
- **Logs**: None (static audit finding).
- **Visual**: None.

## Related Issues
- [static-audit-ui.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-ui.md) (UI-05)

## Notes
- **[Static-Verified]**: Directly verified at `src/ui/windows/full_screen_host.gd:308-327` and `src/ui/greybox/map_screen.gd:277, 517-538, 4275-4301`.
