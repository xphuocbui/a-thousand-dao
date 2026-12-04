# Bug Report

## Summary
**Title**: `InteractionService._pick_curio` and `_verb_options("trade_curio")` omit `bound`, `reserved`, `destroyed_year`, `quest_token`, and Natal confirmation guards
**ID**: BUG-0040
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: NPC Interaction (`src/gameplay/interaction/interaction_service.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `InteractionService._pick_curio`, `_verb_options("trade_curio")`, `_exec_trait`, `GameSession.interact`
- **Game State**: Player unlocks `trade_curio` trait verb while owning an unequipped rarity 2+ `bound` artifact, `reserved` crafting item, `quest_token`, `slotted_phu_bao`, or unequipped `natal_item_id`.

## Reproduction Steps
**Preconditions**: Player has `trade_curio` unlocked and holds protected unequipped rarity 2+ items (`bound: true`, `quest_token: true`, `reserved: true`, `slotted_phu_bao`, or `natal_item_id`).

1. Call `InteractionService._pick_curio` (`interaction_service.gd:1965-1979`) or `_verb_options("trade_curio")` (`2105-2114`), or execute `session.interact(npc_id, "trade_curio", ...)` (`game_session.gd:8604-8607`).
2. Observe filters only exclude `owner_id != player.id`, `player.equipped`, `Market.is_npc_trade_banned`, planted herbs, and `rarity < 2`.

**Expected Result**: `trade_curio` enforces the same outbound restrictions as `Market.validate_outbound_item` and `discard_bound_artifact` (rejecting `bound`, `reserved`, `consigned`, `destroyed_year`, quest tokens, `slotted_phu_bao`, and unconfirmed/auto-picked `natal_item_id`).
**Actual Result**: `_pick_curio` auto-picks and transfers `bound` and `quest_token` items (`picked_bound=true picked_quest_token=true auto_picked='i1'`), and `GameSession.interact` silently severs `natal_item_id` without confirmation.

## Technical Context
- **Likely affected files**:
  - [interaction_service.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/interaction/interaction_service.gd#L1303-L1315)
  - [interaction_service.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/interaction/interaction_service.gd#L1965-L1979)
  - [interaction_service.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/interaction/interaction_service.gd#L2105-L2114)
  - [game_session.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd#L8604-L8607)
  - [market.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market.gd#L1315-L1363)
- **Related systems**: `Market`, `Refinery`, `QuestService`
- **Possible root cause**: `_pick_curio` and `_verb_options("trade_curio")` inline incomplete item filters instead of delegating to `Market.validate_outbound_item` and quest/Natal/Phù Bảo guards.
- **Recommended Fix**: Enforce `Market.validate_outbound_item`, quest token checks, `slotted_phu_bao.item_id` exclusion, and Natal bond confirmation (excluding `natal_item_id` from auto-pick) in both `_pick_curio` and `_verb_options("trade_curio")`.

## Evidence
- **Logs**:
  - `PROBE_18_TRADE_CURIO_OMITS_GUARDS`: `picked_bound=true picked_quest_token=true auto_picked='i1'`
- **Visual**: None.

## Related Issues
- [static-audit-world-session.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-world-session.md) (BUG-07)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_18_TRADE_CURIO_OMITS_GUARDS`)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_18_TRADE_CURIO_OMITS_GUARDS`).
