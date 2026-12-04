# Bug Report

## Summary
**Title**: Uncommitted UI edits introduce 96 uncovered localization keys (`PO_UNCOVERED_KEY` in `en.po` and `vi.po`, failing `lint_strings.py` & Bucket B13)
**ID**: BUG-0009
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: UI
- **System**: Localization (`assets/l10n/ui/en.po`, `assets/l10n/ui/vi.po`)
- **Frequency**: Always
- **Regression**: Yes

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`, Python)
- **Scene/Level**: `EconomyWindow`, `MarketWindow`, `ProvinceWindow`, `MapScreen`, `MapView`
- **Game State**: Uncommitted working-tree changes referencing 96 new `ui.economy.*`, `ui.map.*`, `ui.map_view.*`, and `ui.province.*` keys.

## Reproduction Steps
**Preconditions**: Current dirty working tree.

1. Run `python -I tools/l10n/lint_strings.py --json` (or Bucket B13 `tests/integration/l10n/live_locale_switch_and_w8_test.gd`).
2. Observe the linter scans `src/ui/windows/economy_window.gd`, `market_window.gd`, `province_window.gd`, `src/ui/greybox/map_screen.gd`, and `src/ui/map/map_view.gd`.

**Expected Result**: All 3,167 required UI keys are covered (`C_ui_en = 1.0`, `C_ui_vi = 1.0`, `0` violations), and both `lint_strings.py` and `live_locale_switch_and_w8_test.gd` pass.
**Actual Result**: `lint_strings.py --json` exits `1` with `C_ui_en=0.969687`, `C_ui_vi=0.969687`, and `192` `PO_UNCOVERED_KEY` violations (`96` in `en.po`, `96` in `vi.po`). Bucket B13 fails 5 assertions at `live_locale_switch_and_w8_test.gd:168, 172-175`. (Note: `run_l10n_ci.py --skip-godot` exited `0` without flagging those 96 keys.)

## Technical Context
- **Likely affected files**:
  - [en.po](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/l10n/ui/en.po)
  - [vi.po](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/l10n/ui/vi.po)
  - [economy_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/economy_window.gd)
  - [market_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/market_window.gd)
  - [province_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/province_window.gd)
  - [map_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd)
  - [map_view.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/map/map_view.gd)
  - [live_locale_switch_and_w8_test.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/integration/l10n/live_locale_switch_and_w8_test.gd#L168-L175)
- **Related systems**: Localization CI (`tools/l10n/lint_strings.py`, `tools/l10n/run_l10n_ci.py`)
- **Possible root cause**: New UI localization keys added in uncommitted Trade Goods / Map / Province edits were not added to `assets/l10n/ui/en.po` and `assets/l10n/ui/vi.po`.
- **Recommended Fix**: Add and translate all 96 missing `ui.economy.*`, `ui.map.*`, `ui.map_view.*`, and `ui.province.*` keys in both `assets/l10n/ui/en.po` and `assets/l10n/ui/vi.po`, and check why `run_l10n_ci.py --skip-godot` missed them.

## Evidence
- **Logs**:
  - `lint_strings.py --json`: `required_ui_keys=3167, C_ui_en=0.969687, C_ui_vi=0.969687, 192 PO_UNCOVERED_KEY violations (96 en.po, 96 vi.po)`
  - Bucket B13 (`live_locale_switch_and_w8_test.gd:168, 172-175`): `0 err | 5 fail`
- **Visual**: None.

## Related Issues
- [smoke-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/smoke-2026-12-04.md) (Failure #3)
- `BUG-0030` (Hardcoded English strings bypassing `Loc` in other UI screens)

## Notes
- **[Working-Tree Regression]**: Caused by uncommitted working-tree UI edits lacking corresponding `en.po`/`vi.po` entries; reproduced in `smoke-2026-12-04.md` Commands 1 (Bucket B13) & 5 (`python -I tools/l10n/lint_strings.py --json`).
