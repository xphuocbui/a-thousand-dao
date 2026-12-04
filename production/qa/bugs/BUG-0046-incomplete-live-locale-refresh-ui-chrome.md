# Bug Report

## Summary
**Title**: Incomplete live locale refresh across keeper widgets, side panels, `FightScreen`, and `WindowHost` non-wiki windows
**ID**: BUG-0046
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: UI
- **System**: Game UI / Localization (`src/ui/greybox/map_screen.gd`, `src/ui/windows/window_host.gd`, keeper widgets)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: All
- **Scene/Level**: `MapScreen._on_locale_changed`, `WindowHost.refresh_locale`, `OutlinerPanel`, `PlacesPanel`, `EconomyWindow`, `MarketWindow`, `FocusComparison`, `TextPanel`, `DaoDoCanvas`, `DaoDoMinimap`, `FightScreen`
- **Game State**: Player switches locale (`en` <-> `vi`) live in Settings while HUD/windows/FightScreen are mounted.

## Reproduction Steps
**Preconditions**: Active game with `EconomyWindow`, `PlacesPanel`, `OutlinerPanel`, or `FightScreen` mounted.

1. Open `GameMenu` -> Settings and switch locale (`en` -> `vi`).
2. `MapScreen._on_locale_changed` (`map_screen.gd:5623-5671`) omits `OutlinerPanel`, `PlacesPanel` static chrome when closed/open, and `FightScreen` (which has no `refresh_locale()`).
3. Keeper widgets (`EconomyWindow._search`/`_sort_option`, `PlacesPanel`, `MarketWindow`, `FocusComparison`, `TextPanel`, `DaoDoCanvas`, `DaoDoMinimap`) instantiate `_t()` strings in `_init()` without overriding `refresh_locale()`.
4. `WindowHost.refresh_locale()` (`window_host.gd:170-185`) only re-queries `reader.call(...)` for `"wiki"`, rebuilding other windows from stale pre-switch cached `view` dictionaries.

**Expected Result**: All mounted HUD panels, keeper widget chrome, `FightScreen`, and active `WindowHost` views update immediately to the new locale.
**Actual Result**: Old-locale text persists in `OutlinerPanel` header/rows, `EconomyWindow` search placeholder/sort options/tooltips, `PlacesPanel` header/chips/buttons, `MarketWindow`/`FocusComparison`/`TextPanel`/`DaoDoCanvas`/`DaoDoMinimap` `_init()` chrome, `FightScreen`, and cached `GameQuery` text in non-wiki `WindowHost` windows.

## Technical Context
- **Likely affected files**:
  - [map_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd#L5623-L5671)
  - [window_host.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/window_host.gd#L170-L185)
  - [outliner_panel.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/hud/outliner_panel.gd#L43-L64)
  - [places_panel.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/places_panel.gd)
  - [economy_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/economy_window.gd#L78-L100)
  - [market_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/market_window.gd)
  - [focus_comparison.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/focus_comparison.gd)
  - [text_panel.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/text_panel.gd)
  - [dao_do_canvas.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/dao_do/dao_do_canvas.gd)
  - [dao_do_minimap.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/dao_do/dao_do_minimap.gd)
  - [fight_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd)
- **Related systems**: `Loc`, `GameQuery`
- **Possible root cause**: `_init()`-created UI chrome is not refreshed on locale change, `MapScreen._on_locale_changed` misses `OutlinerPanel`/`PlacesPanel`/`FightScreen`, and `WindowHost.refresh_locale` only re-queries `"wiki"`.
- **Recommended Fix**: Add `refresh_locale()` chrome sync methods to all listed keeper widgets and `FightScreen`, call `OutlinerPanel`/`PlacesPanel`/`FightScreen.refresh_locale()` from `MapScreen._on_locale_changed`, and allow `WindowHost.refresh_locale` (and `FullScreenHost.refresh_locale`) to re-query the active view when not busy.

## Evidence
- **Logs**: None (static audit finding).
- **Visual**: None.

## Related Issues
- [static-audit-ui.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-ui.md) (UI-04)

## Notes
- **[Static-Verified]**: Directly verified across listed UI scripts in `static-audit-ui.md` (UI-04).
