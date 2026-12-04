# Bug Report

## Summary
**Title**: `MarketWindow` Pavilion tab overflows horizontal scroll viewport (`8–11 px`) at `1280x720`
**ID**: BUG-0042
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: UI
- **System**: Game UI / Market (`src/ui/windows/market_window.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `MarketWindow` (`pavilion` tab) at `1280x720`
- **Game State**: Mid-life or localized (`en`, `vi`) state at `1280x720`.

## Reproduction Steps
**Preconditions**: Viewport at `1280x720`.

1. Open `MarketWindow` and switch to the `pavilion` tab (`market_window.gd:1226-1230`, `_build_pavilion_tab`).
2. Inspect `ScrollContainer` (`scroll=[P: (34.0, 227.5), S: (441.0, 345.0)]`, horizontal scroll disabled via `SCROLL_MODE_SHOW_NEVER`) and its children (`PavilionSubHeader`, Showcase, Instant Pawn).

**Expected Result**: Child sections fit within the `441 px` scroll viewport width without clipping at `1280x720`.
**Actual Result**: `PavilionSubHeader` and the Showcase / Instant Pawn sections expand to `440–452 px` (`452 px` in `en`, `449 px` in `vi`), overflowing the `441 px` scroll viewport by `8–11 px` and clipping the right border (`8` occurrences across `mid_en` and `mid_vi`).

## Technical Context
- **Likely affected files**:
  - [market_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/market_window.gd#L1226-L1230)
- **Related systems**: `WindowHost`
- **Possible root cause**: Minimum widths or non-wrapping row/button layouts inside `_build_pavilion_tab` exceed the `441 px` compact `WindowHost` scroll viewport width.
- **Recommended Fix**: Allow text wrapping / tighter compact spacing or `size_flags_horizontal = SIZE_EXPAND_FILL` / `clip_text` inside `_build_pavilion_tab` so all rows fit within `441 px` at `1280x720`.

## Evidence
- **Logs**:
  - `ui-crawl-2026-12-04.md`: `scroll=[P: (34.0, 227.5), S: (441.0, 345.0)] ... PavilionSubHeader and the Showcase / Instant Pawn sections expand to 440–452 px (452 px in en, 449 px in vi), overflowing the 441 px scroll viewport by 8–11 px` (`8` occurrences across `mid_en` and `mid_vi`).
- **Visual**: Measured headless geometry in `crawl_ui.gd`.

## Related Issues
- [ui-crawl-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/ui-crawl-2026-12-04.md) (Layout Finding #2)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/crawl_ui.gd` and `tests/integration/ui/ui_all_screens_crawl_test.gd`.
