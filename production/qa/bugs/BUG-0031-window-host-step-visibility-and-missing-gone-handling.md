# Bug Report

## Summary
**Title**: Missing `gone` handling across 8 `WindowHost` windows and visibility bug in `WindowHost._step`
**ID**: BUG-0031
**Severity**: S2-High
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: UI
- **System**: Game UI / WindowHost (`src/ui/windows/window_host.gd`)
- **Frequency**: Sometimes (10-50%)
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: All
- **Scene/Level**: `WindowHost._step`, plus 8 `WindowHost` windows (`wiki`, `codex`, `quests`, `news`, `inventory`, `relationships`, `rankings`, `sect`)
- **Game State**: Navigating Back/Forward in `WindowHost` to a subject that vanished (e.g., fallen sect or deleted record where `reader.call(kind, subject)` returns `{}`).

## Reproduction Steps
**Preconditions**: Navigate `WindowHost` to a `SectWindow` entry, then forward to `CharacterWindow`; advance seasons until that sect disappears so `reader.call("sect", id)` returns `{}`.

1. Click `< Back` in `WindowHost` (`window_host.gd:361-378`).
2. `WindowHost._step` enters the `else` (`not is_busy.call()`) branch (`373`), calling `w.show_view({"gone": true}, "", true)`.
3. The child visibility loop (`for k in _windows: (_windows[k] as Control).visible = k == str(e.kind)`) only executes inside `if bool(is_busy.call()):` (`365-367`), not in the `else` (`gone`) branch.
4. Additionally, 8 windows (`wiki_window.gd`, `codex_window.gd`, `quests_window.gd`, `news_window.gd`, `inventory_window.gd`, `relationships_window.gd`, `rankings_window.gd`, `sect_window.gd`) never check `v.get("gone", false)`.

**Expected Result**: `WindowHost._step` switches visible child to `w` and syncs title for `{"gone": true}`, and all `WindowHost` windows render a clean "record unavailable" state.
**Actual Result**: `CharacterWindow` remains visible while `SectWindow` stays hidden, and `SectWindow` (plus the other 7 windows) lacks a `gone` branch (e.g., rendering `"Loose cultivator"` instead of record unavailable).

## Technical Context
- **Likely affected files**:
  - [window_host.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/window_host.gd#L361-L395)
  - [sect_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/sect_window.gd)
  - [wiki_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/wiki_window.gd)
  - [codex_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/codex_window.gd)
  - [quests_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/quests_window.gd)
  - [news_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/news_window.gd)
  - [inventory_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/inventory_window.gd)
  - [relationships_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/relationships_window.gd)
  - [rankings_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/rankings_window.gd)
- **Related systems**: `MapScreen`, `GameWindow`
- **Possible root cause**: Child visibility loop placed inside `if is_busy.call():` in `WindowHost._step`, and missing `v.get("gone", false)` checks in 8 of 14 registered windows.
- **Recommended Fix**: Move the visibility loop and title sync outside `if bool(is_busy.call()):` in `WindowHost._step`, and handle `v.get("gone", false)` in `GameWindow` or all 8 subclasses.

## Evidence
- **Logs**: Note `ui-crawl-2026-12-04.md` tested `WindowHost:gone_record` on a window that handled `gone`, so the `WindowHost._step` visibility bug and the 8 missing subclasses were not caught by the crawler.
- **Visual**: None.

## Related Issues
- [static-audit-ui.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-ui.md) (UI-03)

## Notes
- **[Static-Verified]**: Directly verified at `src/ui/windows/window_host.gd:361-378` and across the 8 `WindowHost` subclasses in `static-audit-ui.md` (UI-03).
