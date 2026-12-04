# Bug Report

## Summary
**Title**: `Character.natal_attuned_this_season` omitted from `to_dict()` and reset to `false` in `from_dict()`
**ID**: BUG-0051
**Severity**: S4-Low
**Priority**: P4-Won't fix
**Status**: Closed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Character / Save Persistence (`src/gameplay/character/character.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `Character.to_dict`, `Character.from_dict`, `Refinery.step_natal_nourishment`
- **Game State**: Player attunes a Natal Treasure in Season T (`natal_attuned_this_season = true`), saves, and reloads within Season T.

## Reproduction Steps
**Preconditions**: Player attunes a Natal Treasure during Season T (`c.natal_attuned_this_season = true`).

1. Call `c.to_dict()` (`character.gd:400-401`) and `Character.from_dict(d)` (`1381-1383`), or save and reload `GameSession` within Season T.
2. Advance past Season T (`GameSession._pass_season` Step 9b `1137-1138` -> `Refinery.step_natal_nourishment` `3154-3163`).

**Expected Result**: `natal_attuned_this_season` is preserved across `to_dict()` / `from_dict()`, so `step_natal_nourishment` skips the attunement season (`"attuned_this_season"`).
**Actual Result**: `to_dict()` omits `"natal_attuned_this_season"` (`to_dict_has_key=false`) and `from_dict()` hardcodes `c.natal_attuned_this_season = false` (`after_from_dict=false`), causing `natal_seasons` to increment (`+1` or `+2`) one season early after reload.

## Technical Context
- **Likely affected files**:
  - [character.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/character/character.gd#L199)
  - [character.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/character/character.gd#L400-L401)
  - [character.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/character/character.gd#L1381-L1383)
  - [refinery.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/crafting/refinery.gd#L3154-L3163)
- **Related systems**: `GameSession`
- **Possible root cause**: `natal_attuned_this_season` was missed when serializing Natal fields in `Character.to_dict()` and `from_dict()`.
- **Recommended Fix**: Serialize `"natal_attuned_this_season": natal_attuned_this_season` in `Character.to_dict()` and restore `c.natal_attuned_this_season = bool(d.get("natal_attuned_this_season", false))` in `Character.from_dict()`.

## Evidence
- **Logs**:
  - `PROBE_20_CHARACTER_NATAL_ATTUNED_ROUNDTRIP`: `to_dict_has_key=false after_from_dict=false`
- **Visual**: None.

## Related Issues
- [static-audit-world-session.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-world-session.md) (BUG-09)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_20_CHARACTER_NATAL_ATTUNED_ROUNDTRIP`)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_20_CHARACTER_NATAL_ATTUNED_ROUNDTRIP`).
- **Won't Fix**: `tests/unit/crafting/refining_natal_bond_test.gd:586,593` explicitly requires `natal_attuned_this_season` to remain transient (never serialized in `Character.to_dict()`, defaults `false` in `Character.from_dict()`).
