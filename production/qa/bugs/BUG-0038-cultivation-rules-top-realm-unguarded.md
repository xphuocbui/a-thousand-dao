# Bug Report

## Summary
**Title**: `CultivationRules.breakthrough_condition` and `breakthrough_chance` fail to guard top realm (`4`), reading clamped Hóa Thần requirements
**ID**: BUG-0038
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Cultivation (`src/gameplay/cultivation/cultivation_rules.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `CultivationRules.breakthrough_condition`, `CultivationRules.breakthrough_chance`
- **Game State**: Character at top realm (`realm_index == 4`, Hóa Thần).

## Reproduction Steps
**Preconditions**: Character with `c.realm_index = 4` (top realm).

1. Call `CultivationRules.breakthrough_condition(c, gd, density)` (`cultivation_rules.gd:156-169`).
2. Call `CultivationRules.breakthrough_chance(c, gd, sh, ...)` (`cultivation_rules.gd:191-198`).
3. Both unconditionally invoke `gd.realm(c.realm_index + 1)`, which clamps `5` back to `4` in `GameData.realm` (`game_data.gd:131-136`).

**Expected Result**: Matching `gate_factor` (`cultivation_rules.gd:180-184`), both functions return early for `c.realm_index >= gd.realms().size() - 1` (`{"met": true, "text": ""}` and `"No bottleneck", 1.0`).
**Actual Result**: `breakthrough_condition` returns `{met=false, text='breakthrough insight not gained'}` and `breakthrough_chance` returns `0.0030` (Hóa Thần's own entry requirement), while `gate_factor` returns `1.00`.

## Technical Context
- **Likely affected files**:
  - [cultivation_rules.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/cultivation/cultivation_rules.gd#L156-L198)
  - [game_data.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/game_data.gd#L131-L136)
  - [terminal_views.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/debug_terminal/terminal_views.gd#L537)
- **Related systems**: `TerminalViews` (bottleneck display), `GameSession`
- **Possible root cause**: Missing `if c.realm_index >= gd.realms().size() - 1:` guard in `breakthrough_condition` and `breakthrough_chance`.
- **Recommended Fix**: Add `if c.realm_index >= gd.realms().size() - 1:` early returns at the start of `breakthrough_condition` (`{"met": true, "text": ""}`) and `breakthrough_chance` (`"No bottleneck", 1.0`).

## Evidence
- **Logs**:
  - `PROBE_03_CULTIVATION_TOP_REALM_GUARD`: `realm=4 cond={met=false,text='breakthrough insight not gained'} bare_chance=0.0030 gate_factor=1.00`
- **Visual**: None.

## Related Issues
- [static-audit-combat-dao.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-combat-dao.md) (BUG-10)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_03_CULTIVATION_TOP_REALM_GUARD`)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_03_CULTIVATION_TOP_REALM_GUARD`).
