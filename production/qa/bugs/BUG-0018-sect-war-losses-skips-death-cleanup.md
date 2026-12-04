# Bug Report

## Summary
**Title**: `SectPolitics._war_losses` skips `MarketAuctions.on_person_death`, `InteractionService.on_npc_death`, natal clearing, and leader succession
**ID**: BUG-0018
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Sects (`src/gameplay/sects/sect_politics.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `SectPolitics.season()` -> `SectPolitics._war_losses()`
- **Game State**: Warring sect loses casualties who own Claim Box items (`claim:<place>:<pid>`), natal items, open player loans/follow-ups, or sect leadership.

## Reproduction Steps
**Preconditions**: NPC member of a warring sect has Claim Box items (`claim:*:<pid>`) and `natal_item_id != ""` (or open loan / leader status).

1. Trigger `SectPolitics._war_losses` (`sect_politics.gd:1441-1458`) during sect war resolution.
2. Observe `_war_losses` drops direct items via `_drop_fallen_items` (`1465-1473`) and `WorldTicker.tick()` releases beasts (`874-875`), but omits `MarketAuctions.on_person_death`, `InteractionService.on_npc_death`, `BuildGenerator.clear_natal_bond`, and `settle_sect_leader`.

**Expected Result**: War casualties receive full death cleanup (`MarketAuctions.on_person_death` before `_drop_fallen_items`, `InteractionService.on_npc_death`, `clear_natal_bond`, and leader succession if the sect leader fell).
**Actual Result**: Fallen NPC retains Claim Box items (`has_claim_items=true`) and `natal_item_id='i1'`, open loans/follow-ups stay dangling, and `sect["leader_id"]` can remain pointing to a dead NPC.

## Technical Context
- **Likely affected files**:
  - [sect_politics.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd#L1397)
  - [sect_politics.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd#L1441-L1474)
  - [world_ticker.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/world_ticker.gd#L870-L890)
- **Related systems**: `MarketAuctions`, `InteractionService`, `BuildGenerator`, `WorldTicker`
- **Possible root cause**: `_war_losses` duplicates a subset of `WorldTicker.npc_death` (`1855-1898`) and omits Claim Box, loan, natal bond, and leader succession cleanups.
- **Recommended Fix**: Call `MarketAuctions.on_person_death(db, pid, null)` before `WorldMoney.settle_death` and `_drop_fallen_items`, call `BuildGenerator.clear_natal_bond(p)` and `InteractionService.on_npc_death(db, pid, year, season_i)`, and settle `leader_id` succession if `str(s.get("leader_id", "")) == str(p.id)`.

## Evidence
- **Logs**:
  - `PROBE_16_SECT_WAR_LOSSES_CLEANUP`: `alive=false has_claim_items=true natal_item_id='i1'`
- **Visual**: None.

## Related Issues
- [static-audit-world-session.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-world-session.md) (BUG-05)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_16_SECT_WAR_LOSSES_CLEANUP`)
- `BUG-0017` (`QuestService` knockout kill incomplete death cleanup)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_16_SECT_WAR_LOSSES_CLEANUP`).
