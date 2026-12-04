# Bug Report

## Summary
**Title**: Unguarded two-element array indexing in `FightPlayback.state_at`
**ID**: BUG-0049
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Crash
- **System**: Combat UI (`src/ui/fight/fight_playback.gd`)
- **Frequency**: Rare (<10%)
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: All
- **Scene/Level**: `FightPlayback.state_at` (`FightScreen`)
- **Game State**: Replay frame containing a 0-element or 1-element array on `"stacks"` or `"status"`.

## Reproduction Steps
**Preconditions**: Replay frame passed to `FightPlayback.state_at`.

1. Scrub playback to a frame where `"stacks"` (`fight_playback.gd:146-147`) or `"status"` (`149`) holds an array `v` with `v.size() < 2`.
2. `FightPlayback.state_at` indexes `v[0]` and `v[1]` directly without checking `v.size() >= 2`.

**Expected Result**: `state_at` guards `if v.size() < 2: continue` cleanly before indexing `v[0]` and `v[1]`.
**Actual Result**: Out-of-bounds array access crashes fight playback scrubbing on malformed/truncated replay frames.

## Technical Context
- **Likely affected files**:
  - [fight_playback.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_playback.gd#L145-L150)
- **Related systems**: `FightScreen`
- **Possible root cause**: Missing `v.size() < 2` bounds guard before indexing `v[0]` and `v[1]`.
- **Recommended Fix**: Add `if v.size() < 2: continue` for both `"stacks"` and `"status"` in `FightPlayback.state_at`.

## Evidence
- **Logs**: None (static audit finding).
- **Visual**: None.

## Related Issues
- [static-audit-ui.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-ui.md) (UI-07)

## Notes
- **[Static-Verified]**: Directly verified at `src/ui/fight/fight_playback.gd:145-150`.
