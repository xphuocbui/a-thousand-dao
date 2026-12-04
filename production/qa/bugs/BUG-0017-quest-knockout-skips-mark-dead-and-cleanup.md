# Bug Report

## Summary
**Title**: `QuestService._kill_adversary_at_knockout` and `on_entity_killed` set `alive = false` without `WorldDB.mark_dead` and skip death cleanup
**ID**: BUG-0017
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Quests (`src/gameplay/quests/quest_service.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `QuestService.on_entity_killed` / `QuestService._kill_adversary_at_knockout`
- **Game State**: Active `defeat` quest stage allowing adversary death where target NPC owns beasts, Claim Box items, pending auction lots, active loans, natal bond, or sect leadership.

## Reproduction Steps
**Preconditions**: Active quest whose plan permits adversary death (`_plan_allows_adversary_death == true`).

1. Defeat the adversary with `"knockout"` so `QuestService._kill_adversary_at_knockout` (`quest_service.gd:2574-2585`) runs (or trigger `on_entity_killed` at `1061-1067`).
2. Observe `adv_rec["alive"] = false` is mutated without calling `_db.mark_dead(pid)` or `_db.put("people", adv_rec)`, and without `MarketAuctions.on_person_death`, beast release, `BuildGenerator.clear_natal_bond`, `InteractionService.on_npc_death`, `TieTick` death enqueue, or sect leader succession.

**Expected Result**: Killing an NPC via quest knockout/entity kill calls `WorldDB.mark_dead(pid)` and performs full death cleanup (`MarketAuctions.on_person_death`, beast release, `clear_natal_bond`, `InteractionService.on_npc_death`, `TieTick`, sect leader succession).
**Actual Result**: `adv.alive` becomes `false`, yet `pid` remains in `WorldDB.living_raw()`, `_inh_by_master`, and `_inh_by_sect` (`still_in_living_raw=true`), Claim Box items and owned beasts remain bound to the dead NPC, and sect leadership is not transferred.

## Technical Context
- **Likely affected files**:
  - [quest_service.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/quests/quest_service.gd#L1061-L1067)
  - [quest_service.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/quests/quest_service.gd#L2574-L2585)
- **Related systems**: `WorldDB`, `MarketAuctions`, `InteractionService`, `BuildGenerator`, `SectPolitics`, `TieTick`
- **Possible root cause**: Direct `rec["alive"] = false` mutation instead of `WorldDB.mark_dead(pid)` and a shared NPC death cleanup pipeline.
- **Recommended Fix**: Call `MarketAuctions.on_person_death(_db, pid, null)` before `WorldMoney.settle_death`, call `_db.mark_dead(pid)` after setting `alive = false`, release `beasts`, call `BuildGenerator.clear_natal_bond`, `InteractionService.on_npc_death`, enqueue `TieTick` death event, and settle sect leader succession (also call `_db.mark_dead(dead_id)` in `on_entity_killed`).

## Evidence
- **Logs**:
  - `PROBE_15_QUEST_KNOCKOUT_MARK_DEAD`: `pre_living_raw=2 adv.alive=false still_in_living_raw=true`
- **Visual**: None.

## Related Issues
- [static-audit-world-session.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-world-session.md) (BUG-04)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_15_QUEST_KNOCKOUT_MARK_DEAD`)
- `BUG-0018` (`SectPolitics._war_losses` incomplete death cleanup)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_15_QUEST_KNOCKOUT_MARK_DEAD`).
