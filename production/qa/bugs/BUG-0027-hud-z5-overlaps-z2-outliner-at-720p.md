# Bug Report

## Summary
**Title**: HUD `Z5` End Turn panel overlaps `Z2_Outliner` (`108 × 48 px`) at `1280x720`
**ID**: BUG-0027
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: UI
- **System**: Game UI / HUD (`src/ui/greybox/map_screen.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `MapScreen` HUD at `1280x720` (`_layout_right_rail`)
- **Game State**: Any active HUD state (`early_en`, `mid_en`, `mid_vi`, `post_load_en`) at `1280x720`.

## Reproduction Steps
**Preconditions**: `MapScreen` mounted at `1280x720` viewport size.

1. Run `C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/qa/crawl_ui.gd` (or `ui_all_screens_crawl_test.gd`).
2. `_layout_right_rail()` (`map_screen.gd:5362-5373`) lays out the 13 compact rail buttons in `_z2_box`, pushing `_z2_box.offset_bottom` to `~618 px` and `_outliner_plate.offset_top` to `624 px`.
3. `avail_h = maxf(48.0, (vh - 170.0) - _outliner_plate.offset_top)` clamps to `48 px` even though `offset_top > vh - 170` (`550 px`).

**Expected Result**: `Z2_Outliner` and `Z5` End Turn panel never intersect at `1280x720` (e.g., `_z2_box` wraps/scrolls or `Z2_Outliner` collapses/repositions when vertical space above `Z5` is exhausted).
**Actual Result**: `Z5` (`[P: (944.0, 596.0), S: (320.0, 108.0)]`) overlaps `Z2_Outliner` (`[P: (1156.0, 624.0), S: (108.0, 48.0)]`) by `108 × 48 px` across all 4 `1280x720` crawl states.

## Technical Context
- **Likely affected files**:
  - [map_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd#L5362-L5373)
- **Related systems**: `OutlinerPanel` (`src/ui/hud/outliner_panel.gd`)
- **Possible root cause**: `avail_h` uses `maxf(48.0, ...)` instead of hiding/wrapping or bounding `_z2_box` height when `offset_top > vh - 170.0`.
- **Recommended Fix**: Constrain `_z2_box` height / enable two-column or scrollable Z2 rail at `720p`, or clamp/hide `Z2_Outliner` above `Z5` so `_outliner_plate.offset_bottom` stays strictly above `Z5.position.y`.

## Evidence
- **Logs**:
  - `ui-crawl-2026-12-04.md`: `Z5 ([P: (944.0, 596.0), S: (320.0, 108.0)]) intersects Z2_Outliner ([P: (1156.0, 624.0), S: (108.0, 48.0)]), producing a 108 × 48 px overlap` (`4` occurrences: `early_en`, `mid_en`, `mid_vi`, `post_load_en`).
- **Visual**: Measured headless geometry in `crawl_ui.gd`.

## Related Issues
- [ui-crawl-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/ui-crawl-2026-12-04.md) (Layout Finding #1)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/crawl_ui.gd` and `tests/integration/ui/ui_all_screens_crawl_test.gd`.
