# Bug Report

## Summary
**Title**: `ProvinceBuildings._proj_sig` process-static cache causes post-save/load deterministic trajectory divergence
**ID**: BUG-0004
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: World / Province Buildings (`src/gameplay/world/province_buildings.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `GameSession` multi-turn world simulation across Save/Load
- **Game State**: Any playthrough where province buildings transition state (e.g., `unpaid`/`ruined`) before a Save/Load roundtrip.

## Reproduction Steps
**Preconditions**: Run a seeded `GameSession` (`seed = 2038`, `origin = "gia_toc"`, `mode = "continue"`) for 6+ years / 25 turns so a province building enters `state="ruined"` (e.g., `v8_b2` `gathering_array`).

1. Perform an in-memory `to_dict(true)` -> `load_dict(snap, false)` (or disk Save/Load) roundtrip into a second session `s2`.
2. Verify immediate post-load parity matches (`gap = 0.000000`).
3. Advance 1–3 deterministic turns (`cultivate(1)`) identically on both live session `s` and reloaded session `s2`.

**Expected Result**: Live session `s` and reloaded session `s2` follow identical deterministic trajectories (`money_in_world`, `WorldDB.events`, `player.tu_vi`, and `qi.layer2`).
**Actual Result**: `101 / 105` Save -> Load roundtrips in `tools/qa/fuzz_session.gd` diverged within 1–3 subsequent turns (`88` `money_in_world`, `12` `WorldDB` `events` count, `1` `player.tu_vi`). In `s`, `_proj_sig[s.db_id]` (a process-static dictionary not stored in saves) retains `700` entries and skips re-projecting `l9.qi.layer2` (leaving stale `{"sect_array": ...}`), whereas `s2` starts with empty `_proj_sig[s2.db_id]`, re-projects all provinces, clears `l9.qi.layer2` to `{}`, and diverges in `MapProduction`, `WorldMoney`, `GreatProjects`, and `player.tu_vi`.

## Technical Context
- **Likely affected files**:
  - [province_buildings.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/province_buildings.gd#L25)
  - [province_buildings.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/province_buildings.gd#L606)
  - [provinces.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/provinces.gd)
- **Related systems**: `MapProduction`, `WorldMoney`, `GameSession`, `GreatProjects`
- **Possible root cause**: `ProvinceBuildings` caches projection signatures in a process-static dictionary (`_proj_sig[db_id]`) excluded from save snapshots and skips `qi.layer2` recomputation when `_proj_sig` matches even after building state transitions to `unpaid`/`ruined`.
- **Recommended Fix**: Recompute/invalidate `qi.layer2` projection cleanly whenever a province building's state or upkeep changes, or derive `_proj_sig` / skip checks purely from serialized `WorldDB` state so live and freshly loaded sessions project identically.

## Evidence
- **Logs**:
  - `fuzz_session.gd`: `ANOMALY_CATEGORIES: {'post_load_divergence': 101}` (`SUBTYPES: {'money_in_world': 88, 'WorldDB': 12, 'player': 1}`)
  - `fuzz_deep_subsystems.gd`: `DEEP_FINDING [C-Repro-ProjSig][S2] ProvinceBuildings._proj_sig static cache causes post-load divergence :: sig_entries(live=700, loaded=0) immediate_gap=0.000000 post_3_turns_gap=46.7142 (2707032.5422 vs 2706985.8280) layer2_diff=l9 ({ "sect_array": { "level": 1, "unpaid": 0, "element": "", "by": "province" } } vs {  })`
- **Visual**: None.

## Related Issues
- [fuzz-session-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/fuzz-session-2026-12-04.md) (Bug 2)
- [deep-fuzz-and-native-repro-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/deep-fuzz-and-native-repro-2026-12-04.md) (Finding #11)

## Notes
- **[Runtime-Reproduced]**: Reproduced across 20 main seeds (`101` anomalies in `tools/qa/fuzz_session.gd`, exit 1), standalone minimal repro in `tools/qa/fuzz_deep_subsystems.gd` (`C-Repro-ProjSig`), and documented in `tests/integration/session/session_fuzz_invariant_test.gd` (`PASS 2/2`).
- **Additional Post-Load Root Causes Fixed (2026-12-04)**: Also fixed `WorldSimBackend.invalidate_geo_cache` / `MapProduction.invalidate_settle_grid` on site/map mutations and JSON `TYPE_FLOAT` vs `TYPE_INT` roundtrip normalization across `WorldDB.from_dict`, `Market`, `MarketEval`, `Refinery`, `Talismans`, and `GameSession` (`fuzz_session.gd`: `anomalies=0` across 20 seeds / 105 roundtrips).
