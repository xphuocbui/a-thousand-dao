# Bug Report

## Summary
**Title**: People Sim SoA cache becomes stale when `src/gameplay/` mutates `people`/`sects` via non-dirtying `WorldDB` readers (`_clan_family`, `WorldMoney._desert`)
**ID**: BUG-0006
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: World DB / World Simulation (`src/gameplay/world/world_db.gd`)
- **Frequency**: Sometimes (10-50%)
- **Regression**: Yes

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: World initialization & seasonal tick (`GameSession._clan_family`, `WorldMoney._desert`, `SectPolitics._found`, `WorldTicker._succeed_leader`, `GameSession._on_player_death`)
- **Game State**: Any session after `WorldDB.ensure_people_soa()` sets `_s2_soa_ready = true`.

## Reproduction Steps
**Preconditions**: `WorldBuilder.generate()` or `WorldTicker.warm_world_caches()` has populated `WorldDB._s2_soa_ready = true`.

1. Start a `gia_toc` game via `GameSession.new_game(..., {"origin": "gia_toc"})` so `_clan_family` fetches `ordinary` via `db.living()` and mutates `parent["location_id"] = str(home.id)` (`game_session.gd:2119`) without `db.put("people", parent)` or `mark_s2_dirty`.
2. Or invoke `WorldMoney._desert()` (`world_money.gd:1311-1319`) on the non-`use_econ_soa` `_stipends()` path (`1305`), which mutates `p["sect_id"] = ""` and `p["sect_rank"] = ""` without `mark_s2_dirty` or `shared_econ_idx["has_deserted"]`.

**Expected Result**: Every gameplay mutation of People-Sim-cached fields (`location_id`, `sect_id`, `sect_rank`, `alive`, `leader_id`) marks the affected SoA slot dirty (or goes through `db.put` / `db.mark_dead` / `db.mark_s2_dirty`).
**Actual Result**: `_s2_place_idx` in `gia_toc` points to the stale old place (`244` vs `78`, masked at Season 0 only by `_s2_player_id` changing from `""` to `player.id`); `_s2_sect_idx` after `_desert` on the non-fast path continues pointing to the old sect (`0` instead of `-1`). Additional non-dirtying mutation paths exist in `SectPolitics._found`, `WorldTicker._succeed_leader`, and `GameSession._on_player_death`/`_end_life`.

## Technical Context
- **Likely affected files**:
  - [world_db.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/world_db.gd#L333)
  - [world_db.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/world_db.gd#L1730-L1848)
  - [game_session.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd#L2103-L2129)
  - [game_session.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd#L9113-L9148)
  - [world_money.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/world_money.gd#L1305-L1319)
  - [sect_politics.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd#L718-L752)
  - [world_ticker.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/world_ticker.gd#L1968-L1978)
- **Related systems**: `WorldBuilder`, `WorldTicker`, `SectPolitics`, `WorldMoney`, `GameSession`
- **Possible root cause**: `WorldDB.all("people")`, `living()`, `living_raw()`, `find()`, and `peek_record()` return mutable dictionaries without marking SoA slots dirty, and callers mutate cached fields directly without calling `db.put()`, `db.mark_dead()`, or `db.mark_s2_dirty()`.
- **Recommended Fix**: Call `db.put("people", parent)` / `mark_s2_dirty` in `_clan_family`, `WorldMoney._desert`, `SectPolitics._found`, and `db.put("sects", sect)` in `_succeed_leader`, and call `db.mark_dead(player.id)` in `_on_player_death`/`_end_life`.

## Evidence
- **Logs**:
  - `PROBE_22B_PEOPLE_SOA_CLAN_FAMILY`: `par=p4991 home_pidx=78 soa_pidx_before_rebuild=244 soa_pidx_after_player_id_rebuild=78`
  - `PROBE_22C_PEOPLE_SOA_DESERT_NON_SOA`: `npc=npc_m0 dict.sect_id='' soa_sect_idx=0 (still points to sec_0)`
- **Visual**: None.

## Related Issues
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (Section 1 & Probes `22B`, `22C`)
- `BUG-0007` (Uncommitted SoA pre-warming breaking 4 test suites)

## Notes
- **[Runtime-Reproduced]**: Reproduced via `C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/qa/repro_wave1_bugs.gd` (`PROBE_22B_PEOPLE_SOA_CLAN_FAMILY` and `PROBE_22C_PEOPLE_SOA_DESERT_NON_SOA`). Conditional cases in `SectPolitics._found`, `WorldTicker._succeed_leader`, and `GameSession._end_life` are **[Static-Verified]**.
