# Bug Report

## Summary
**Title**: Use-After-Free / iterator invalidation on `dfn.tal_shields` during `EV_SHIELD_BROKEN` in `fc::defend` and `Fight::hit`
**ID**: BUG-0002
**Severity**: S1-Critical
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Crash
- **System**: Combat (`native/fight_core`)
- **Frequency**: Rare (<10%)
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: All (C++17 `fight_core`)
- **Scene/Level**: Combat execution (`fc::defend` / `fc::Fight::hit`)
- **Game State**: Fighter `dfn` has an active talisman shield (`talisman_ward_s > 0`) and an `"on": "shield_broken"` effect that triggers `V_SELF_HIT`, `V_FREE_HIT` (with reflection/thorns), or `V_FIRE_ART` on a talisman ward art.

## Reproduction Steps
**Preconditions**: Fighter `dfn` holds a talisman ward art and an effect listening on `"shield_broken"` that re-enters `defend`/`hit` or fires another talisman ward art.

1. Start combat where `att` breaks `dfn`'s talisman shield via direct damage in `fc::defend` or via `MK_SWEEP_WARDS` in `fc::Fight::hit`.
2. Both `defence_path.hpp:384-408` and `fight_engine.hpp:3430-3448` iterate `for (TalShieldState &ts : dfn.tal_shields)` by reference while accumulating survivors in `live_ts`.
3. When `ts.left <= 1e-9`, `fire_event(dfn, EV_SHIELD_BROKEN, sev)` executes synchronously mid-loop, reassigning `dfn.tal_shields` in the nested callback.

**Expected Result**: `dfn.tal_shields` is updated and committed (`dfn.tal_shields = std::move(live_ts)`) before firing `EV_SHIELD_BROKEN`, so callbacks cannot invalidate the outer iterator or have newly added shields overwritten.
**Actual Result**: Nested `EV_SHIELD_BROKEN` execution frees/reallocates `dfn.tal_shields` while the outer range-for loop continues iterating it (Use-After-Free / dangling iterator), and the outer loop's trailing `dfn.tal_shields = std::move(live_ts)` silently overwrites any shield granted during the callback.

## Technical Context
- **Likely affected files**:
  - [defence_path.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/defence_path.hpp#L381-L409)
  - [fight_engine.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp#L3427-L3449)
- **Related systems**: Combat talisman wards, effect event hooks (`EV_SHIELD_BROKEN`)
- **Possible root cause**: `fire_event(dfn, EV_SHIELD_BROKEN, sev)` is invoked inside `for (TalShieldState &ts : dfn.tal_shields)` before `dfn.tal_shields = std::move(live_ts)` completes (`defence_path.hpp:400`, `fight_engine.hpp:3441`).
- **Recommended Fix**: Finish filtering `dfn.tal_shields` into `live_ts` and move `live_ts` into `dfn.tal_shields` first while buffering broken-shield events in a small local array (`broken_count`), then fire `EV_SHIELD_BROKEN` after `dfn.tal_shields` is committed.

## Evidence
- **Logs**: None (not triggered dynamically; `fuzz_deep_subsystems.gd` only verified non-reentrant `EV_SHIELD_BROKEN`).
- **Visual**: None.

## Related Issues
- [static-audit-core-native.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-core-native.md) (Finding #1)

## Notes
- **[Static-Verified]**: Directly verified at `native/fight_core/src/defence_path.hpp:381-409` (`fc::defend`) and `native/fight_core/src/fight_engine.hpp:3427-3449` (`fc::Fight::hit`, `MK_SWEEP_WARDS`).
