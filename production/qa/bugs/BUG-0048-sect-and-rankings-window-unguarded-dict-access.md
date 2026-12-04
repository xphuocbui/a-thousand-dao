# Bug Report

## Summary
**Title**: Unguarded `GameQuery` dictionary member accesses in `SectWindow` and `RankingsWindow`
**ID**: BUG-0048
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Crash
- **System**: Game UI (`src/ui/windows/sect_window.gd`, `src/ui/windows/rankings_window.gd`)
- **Frequency**: Rare (<10%)
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: All
- **Scene/Level**: `SectWindow._build`, `RankingsWindow._build`
- **Game State**: Partial/minimal `GameQuery` payload (e.g., fallen sect snapshot omitting `cause`, older save projection omitting optional `you` subkeys, or fixture dictionary omitting `r.you`/`my.state`).

## Reproduction Steps
**Preconditions**: `SectWindow` or `RankingsWindow` receives a `Dictionary` view missing optional subkeys.

1. Open `SectWindow` with a view missing `you`, `you.rank_name`/`contribution`/`standing`/`hostile` (`sect_window.gd:100-101`), `join.standing` (`114-115`), or `sc.fell_year`/`sc.cause` (`125`).
2. Or open `RankingsWindow` with a row missing `r.you` (`rankings_window.gd:148`) or `my.state`/`my.power` (`154-156`).

**Expected Result**: All optional `GameQuery` keys use `.get(key, default)` safely without crashing.
**Actual Result**: GDScript dot-property dictionary access (`d.key`) aborts `_build()` with an invalid-index runtime error when the key is absent.

## Technical Context
- **Likely affected files**:
  - [sect_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/sect_window.gd#L100-L125)
  - [rankings_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/rankings_window.gd#L148-L156)
- **Related systems**: `GameQuery`, `WindowHost`
- **Possible root cause**: Direct dictionary dot-property reads (`v.you`, `y.rank_name`, `sc.cause`, `r.you`, `my.state`, `my.power`) instead of `.get(key, default)`.
- **Recommended Fix**: Replace all listed dot-property dictionary accesses with typed `.get(key, default)` lookups.

## Evidence
- **Logs**: None (static audit finding).
- **Visual**: None.

## Related Issues
- [static-audit-ui.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-ui.md) (UI-06)

## Notes
- **[Static-Verified]**: Directly verified at `src/ui/windows/sect_window.gd:100-101, 114-115, 125` and `src/ui/windows/rankings_window.gd:148, 154-156`.
