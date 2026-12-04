# Bug Report

## Summary
**Title**: `pavilion_source` `"pawn"` vs `"pawned"` mismatch permanently deletes carryover vault items on unsold or cancelled auctions
**ID**: BUG-0015
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Economy / Pavilion & Auctions (`src/gameplay/economy/market_auctions.gd`, `src/gameplay/economy/market_pavilion.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `MarketPavilion.pawn_item` -> `MarketAuctions.cancel_auction` / `_settle_lot`
- **Game State**: A Tier-2 item pawned via `GameSession.pawn_item()` enters a Pavilion auction lot (`consignor_id == ""`).

## Reproduction Steps
**Preconditions**: Active `GameSession` with a Tier-2 item eligible for Pavilion pawning.

1. Pawn the Tier-2 item into a Pavilion (`MarketPavilion.pawn_item`, which sets `unit_item["pavilion_source"] = "pawn"` at `market_pavilion.gd:647`).
2. Wait for the item to be listed in a seasonal Pavilion auction lot (`consignor_id == ""`), then either cancel the auction (`MarketAuctions.cancel_auction`) or let the lot go unsold at settlement (`MarketAuctions._settle_lot`).
3. Both `cancel_auction` (`1775`) and `_settle_lot` (`2536`) test `if str(item.get("pavilion_source", "")) == "pawned":`.

**Expected Result**: Unsold or cancelled pawned Tier-2 items return to `_MarketPavilion.vault_owner(place_id)`.
**Actual Result**: Because `"pawn" != "pawned"`, the fallback branch executes `db.remove("items", ...)` (`1778`, `2540`), permanently deleting the item (`item_exists_after_cancel_auction=false`).

## Technical Context
- **Likely affected files**:
  - [market_pavilion.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market_pavilion.gd#L647)
  - [market_auctions.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market_auctions.gd#L1774-L1778)
  - [market_auctions.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market_auctions.gd#L2535-L2540)
- **Related systems**: `WorldDB`, `GameSession.pawn_item`
- **Possible root cause**: Sentinel mismatch (`"pawn"` written by `MarketPavilion.pawn_item` vs `"pawned"` checked by `MarketAuctions`).
- **Recommended Fix**: Check `in ["pawn", "pawned"]` in `market_auctions.gd:1775, 2536` (preserving compatibility with existing saves) and align `market_pavilion.gd:647` if desired.

## Evidence
- **Logs**:
  - `PROBE_12_PAWN_VS_PAWNED_MISMATCH`: `pawn_ok=true reason='' pavilion_source='pawn' item_exists_after_cancel_auction=false`
- **Visual**: None.

## Related Issues
- [static-audit-world-session.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-world-session.md) (BUG-01)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_12_PAWN_VS_PAWNED_MISMATCH`)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_12_PAWN_VS_PAWNED_MISMATCH`).
