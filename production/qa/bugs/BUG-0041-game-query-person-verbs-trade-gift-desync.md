# Bug Report

## Summary
**Title**: `GameQuery.person_verbs` omits `Market.filter_npc_trade_offer` and outbound item filters, desyncing trade/gift/sell previews from `InteractionService`
**ID**: BUG-0041
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Session Query (`src/gameplay/session/game_query.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `GameQuery.person_verbs` (`CharacterWindow` NPC interaction tab)
- **Game State**: NPC holds an item in `npc.talisman_pouch` / `slotted_phu_bao`, or player holds a `bound`, `reserved`, `consigned`, `shelf_protected`, `destroyed_year`, living-companion, or spent-Phù Bảo item.

## Reproduction Steps
**Preconditions**: Active `GameSession` with an NPC having a `talisman_pouch` item and a player holding a `bound` item.

1. Call `GameQuery.person_verbs(session, npc_id)` (`game_query.gd:2650-2723`).
2. Inspect `trade_preview` (`2701-2723`), `giftable_items`, and `player_sellable` (`2652-2676`).

**Expected Result**: `GameQuery.person_verbs` applies `Market.filter_npc_trade_offer(npc, ...)` to `trade_preview` and filters `giftable_items` / `player_sellable` with `Market.validate_outbound_item` + `Market.is_npc_trade_banned`, matching `InteractionService`.
**Actual Result**: `bound` items appear in `giftable_items` (`bound_in_giftable=true`) and NPC `talisman_pouch` items appear in `trade_preview` (`pouch_in_trade_preview=true`, `pouch_in_filtered_offer=false`), yet `session.interact(...)` rejects those trades/gifts.

## Technical Context
- **Likely affected files**:
  - [game_query.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd#L2650-L2723)
  - [interaction_service.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/interaction/interaction_service.gd#L2080-L2134)
  - [market.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market.gd#L738-L755)
- **Related systems**: `InteractionRules`, `CharacterWindow`
- **Possible root cause**: `GameQuery.person_verbs` omits `Market.filter_npc_trade_offer` and `Market.validate_outbound_item` checks used by `InteractionService`.
- **Recommended Fix**: Wrap `InteractionRules.trade_items_for(...)` with `Market.filter_npc_trade_offer(npc, ...)` at `game_query.gd:2701` and filter `giftable_items` / `player_sellable` through `Market.validate_outbound_item` and `Market.is_npc_trade_banned`.

## Evidence
- **Logs**:
  - `PROBE_19_GAME_QUERY_PERSON_VERBS_DESYNC`: `bound_in_giftable=true pouch_in_trade_preview=true pouch_in_filtered_offer=false`
- **Visual**: None.

## Related Issues
- [static-audit-world-session.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-world-session.md) (BUG-08)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_19_GAME_QUERY_PERSON_VERBS_DESYNC`)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_19_GAME_QUERY_PERSON_VERBS_DESYNC`).
