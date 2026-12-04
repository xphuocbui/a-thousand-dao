# Bug Report

## Summary
**Title**: `Inheritance.heir_of` selecting the player routes NPC inheritance to `"npc:<player_id>"`, leaking Formula H and wiping linh thạch on `sync_player()`
**ID**: BUG-0014
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: World / Economy (`src/gameplay/economy/world_money.gd`, `src/gameplay/world/inheritance.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `GameSession._pass_season()` -> `WorldTicker.npc_death()` -> `WorldMoney.settle_death()`
- **Game State**: Player forms a `su_do` master-disciple bond with an NPC who holds `purse > 0` linh thạch and has no living disciples of their own.

## Reproduction Steps
**Preconditions**: Active `GameSession` where an NPC disciple has `master_id == player.id` (`interaction_service.gd:1100-1101`) and `linh_thach > 0`.

1. Advance seasons until that NPC disciple dies in `WorldTicker.npc_death` (`world_ticker.gd:1860`).
2. `Inheritance.heir_of` (`inheritance.gd:61-65`) selects `player.id`, and `WorldMoney.settle_death` (`world_money.gd:2212-2215`) transfers `purse` to `"npc:<player_id>"`.
3. Observe `MoneyLedger.season_check()` and `GameSession.sync_player()` (`game_session.gd:548-560, 1207`).

**Expected Result**: Inheritance to the player routes via `MoneyLedger.PLAYER`, crediting `player.linh_thach` and `books.player_net` with `MoneyLedger.season_check().gap == 0.0`, and survives `sync_player()`.
**Actual Result**: `MoneyLedger._find_slot("npc:<player_id>")` writes the inherited funds to `people[player.id]["linh_thach"]` (`173.00`) while `player.linh_thach` stays `50.00` and `MoneyLedger.money_in_world()` skips `is_player` records (`gap = -123.00`). Then `sync_player()` overwrites `people[player.id]` with `player.to_dict()`, permanently destroying the inherited `123.00` linh thạch (`50.00`).

## Technical Context
- **Likely affected files**:
  - [world_money.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/world_money.gd#L2212-L2215)
  - [inheritance.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/inheritance.gd#L43-L66)
  - [money_ledger.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/money_ledger.gd#L413)
  - [money_ledger.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/money_ledger.gd#L533-L546)
  - [game_session.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd#L548-L560)
- **Related systems**: `WorldTicker`, `InteractionService` (`su_do`), Formula H `MoneyLedger`
- **Possible root cause**: `WorldMoney.settle_death` unconditionally formats the heir holder as `"npc:%s" % heir_id` without checking whether `heir_rec.get("is_player", false)` is true.
- **Recommended Fix**: In `WorldMoney.settle_death`, check if `heir_rec` has `is_player == true` and route the transfer via `MoneyLedger.PLAYER` when `money.player != null` (or refresh `player.linh_thach` before `sync_player()`).

## Evidence
- **Logs**:
  - `PROBE_13_INHERITANCE_PLAYER_HEIR_LEAK`: `heir='p_master' ledger_gap=-123.00 db_after_death=173.00 char_obj_lt=50.00 db_after_sync_player=50.00`
- **Visual**: None.

## Related Issues
- [static-audit-world-session.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-world-session.md) (BUG-02)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_13_INHERITANCE_PLAYER_HEIR_LEAK`)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_13_INHERITANCE_PLAYER_HEIR_LEAK`).
