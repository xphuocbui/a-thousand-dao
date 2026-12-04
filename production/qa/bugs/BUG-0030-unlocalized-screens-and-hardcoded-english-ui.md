# Bug Report

## Summary
**Title**: Unlocalized screens and hardcoded English strings bypassing `Loc` (`TalismanScreen`, `ItemCardView`, `RefiningWindow`, `CodexWindow`, `ProvinceWindow`, `CharacterWindow`, etc.)
**ID**: BUG-0030
**Severity**: S2-High
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: UI
- **System**: Game UI / Localization (`src/ui/windows/`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: All
- **Scene/Level**: `TalismanScreen`, `ItemCardView`, `RefiningWindow`, `CodexWindow`, `ProvinceWindow`, `CharacterWindow`, `MapScreen`, `AbodeScreen`, `MarketWindow`
- **Game State**: Active locale set to Vietnamese (`vi`) or pseudo-locale (`en-XA`).

## Reproduction Steps
**Preconditions**: Switch active locale to `vi` or `en-XA` in Settings.

1. Open `TalismanScreen` (`talisman_screen.gd`: 2,739 lines, 0 `Loc` calls — `CATEGORY_CHIPS`, `PATTERN_CHIPS`, `UI_COPY`, `"Inspect Mode ON"`/`"OFF"`, `"Gamepad disconnected..."`), `ItemCardView` (`item_card_view.gd`: 1,043 lines, 0 `Loc` calls — `_SLOT_LABELS`), or `RefiningWindow` (`refining_window.gd`: 4,309 lines, only 5 `Loc` calls — raw `_t_dyn(...)`).
2. Open `CodexWindow` (`UI_STRINGS`, `" · %d/%d achievements"`), `ProvinceWindow` (`_ECON_L10N_FALLBACKS`, raw `_t_dyn(...)`, `"gp.work." + wp`, `"gp.maintenance." + ...`), `CharacterWindow` (`GUARD_READ_OPTIONS`, raw `p.archetype`, `t.kinds`), or check Z2 `"Economy"` (`map_screen.gd:4158, 5602`), `AbodeScreen` (`"Retry"`, `"Yes"`/`"No"`), and `MarketWindow:572`.

**Expected Result**: All player-facing labels, chips, headers, tooltips, and enum display names resolve through PO-backed `Loc.t()` keys in both `en.po` and `vi.po`.
**Actual Result**: All listed strings remain hardcoded English or raw internal tokens (`p.archetype`, `t.kinds`) in non-English locales.

## Technical Context
- **Likely affected files**:
  - [talisman_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/talisman_screen.gd#L26-L93)
  - [item_card_view.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/item_card_view.gd#L28-L35)
  - [refining_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/refining_window.gd#L251)
  - [codex_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/codex_window.gd#L22-L58)
  - [province_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/province_window.gd#L40-L57)
  - [character_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/character_window.gd#L65-L71)
  - [map_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd#L4158)
  - [abode_screen.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/abode_screen.gd#L1333)
  - [market_window.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/market_window.gd#L572)
- **Related systems**: Localization (`assets/l10n/ui/{en,vi}.po`), `GameQuery`
- **Possible root cause**: Hardcoded English dictionaries/constants and raw `_t_dyn("English...")` calls bypass `Loc.t()` and PO validation.
- **Recommended Fix**: Replace hardcoded English tables and raw `_t_dyn` literals with semantic `Loc.t("ui....")` keys registered in `en.po` and `vi.po`, and map `p.archetype` / `t.kinds` via `Loc` keys or `GameQuery` display names.

## Evidence
- **Logs**: None (Note: `crawl_ui.gd` checks raw `ui.*`/`err.*` keys and `[MISSING:...]` markers, so hardcoded English strings do not fail the crawler).
- **Visual**: None.

## Related Issues
- [static-audit-ui.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-ui.md) (UI-02)
- `BUG-0009` (`PO_UNCOVERED_KEY` 96 keys)

## Notes
- **[Static-Verified]**: Directly verified across listed files in `static-audit-ui.md` (UI-02).
