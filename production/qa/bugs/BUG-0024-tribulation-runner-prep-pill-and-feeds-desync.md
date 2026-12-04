# Bug Report

## Summary
**Title**: `TribulationRunner._wave_player_profile` ignores `prep.pill` override when `player_profile.pill` is non-empty and misaligns `clone.feeds` after pruning depleted talismans
**ID**: BUG-0024
**Severity**: S2-High
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Tribulation (`src/gameplay/tribulation/tribulation_runner.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `TribulationRunner.run` -> `TribulationRunner._wave_player_profile`
- **Game State**: Tribulation run with `prep.pill` overriding an already-populated `player_profile.pill`, or with `clone.feeds` referencing art indices after a depleted legacy talisman art.

## Reproduction Steps
**Preconditions**: `player_profile` has `pill = {"id": "old_pill", ...}` and `feeds = [[1, 2]]` following a depleted non-`is_talisman` `"talisman"`-tagged art at index `0`.

1. Call `TribulationRunner.run()` with `prep = {"pill": {"id": "new_pill", ...}}`.
2. `_wave_player_profile` (`tribulation_runner.gd:597`) checks `not prepared_pill.is_empty() and base.pill.is_empty()` (`false`), skipping the `prep.pill` override.
3. Lines `621-622` drop the depleted talisman from `kept` (`clone.arts` shrinks from 3 to 2) while lines `652-663` keep `clone.feeds = [[1, 2]]` unshifted when `diagram_apply_fn` is invalid.

**Expected Result**: `prep.pill` overrides `base.pill` whenever `base.pill != prepared_pill`, and `clone.feeds` indices are remapped (or dropped if their endpoint was pruned) using an `old_idx -> new_idx` map.
**Actual Result**: Wave 0 fights with `wave0_pill='old_pill'`, and `wave0_arts_count=2` with unshifted/out-of-bounds `wave0_feeds=[[1, 2]]`.

## Technical Context
- **Likely affected files**:
  - [tribulation_runner.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/tribulation/tribulation_runner.gd#L172-L176)
  - [tribulation_runner.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/tribulation/tribulation_runner.gd#L597-L664)
- **Related systems**: `TribulationScreen`, `Talismans`
- **Possible root cause**: `needs_pill` checks `base.pill.is_empty()` instead of `base.pill != prepared_pill`, and `clone.feeds` is not remapped after pruning depleted legacy talismans.
- **Recommended Fix**: Change `tribulation_runner.gd:597` to `not prepared_pill.is_empty() and base.pill != prepared_pill`, and track `old_idx -> new_idx` while filtering `kept` to remap or drop invalidated `[fi, ti]` pairs in `clone.feeds`.

## Evidence
- **Logs**:
  - `PROBE_10_TRIBULATION_PREP_PILL_AND_FEEDS`: `run_ok=true reason='' wave0_pill='old_pill' wave0_arts_count=2 wave0_feeds=[[1, 2]]`
- **Visual**: None.

## Related Issues
- [static-audit-combat-dao.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-combat-dao.md) (BUG-05)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_10_TRIBULATION_PREP_PILL_AND_FEEDS`)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_10_TRIBULATION_PREP_PILL_AND_FEEDS`).
