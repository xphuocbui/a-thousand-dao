# Bug Report

## Summary
**Title**: `FighterCompiler` and `BuildGenerator` include `second_tech` when `CongPhap.main_entry(c)` is empty, violating CongPhap Rule 6
**ID**: BUG-0023
**Severity**: S2-High
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Combat / Cultivation (`src/gameplay/combat/fight/fighter_compiler.gd`, `src/gameplay/build/build_generator.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `FighterCompiler`, `BuildGenerator`, vs `CongPhap.slotted`
- **Game State**: Character has `second_tech` populated while `main_tech` is unslotted or unusable by their spiritual roots (`CongPhap.main_entry(c).is_empty()`).

## Reproduction Steps
**Preconditions**: Character has `main_tech` empty/unusable and `second_tech` populated.

1. Query `CongPhap.slotted(c)` (`cong_phap.gd:161-170`), which enforces Rule 6 (`second_tech` only active when `not main_entry(c).is_empty()`).
2. Compile the fighter via `FighterCompiler.character_build_file` (`267`) / `build_swap_baseline` (`752`) or evaluate via `BuildGenerator.art_tags_of` (`3332`) / `estimate_reserved_share` (`3457`).

**Expected Result**: `FighterCompiler` and `BuildGenerator` iterate `CongPhap.slotted(c)` (or gate `second_tech` on `not CongPhap.main_entry(c).is_empty()`), matching `StatSheet` and `CombatPower`.
**Actual Result**: `CongPhap.slotted(c).size()` is `0`, while `FighterCompiler` compiles `second_tech` (`tech_layers = { "<id>": 1 }`) into combat and `BuildGenerator` counts its art tags and reserved share.

## Technical Context
- **Likely affected files**:
  - [fighter_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd#L267)
  - [fighter_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd#L752)
  - [build_generator.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/build/build_generator.gd#L3332)
  - [build_generator.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/build/build_generator.gd#L3457)
  - [cong_phap.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/cultivation/cong_phap.gd#L161-L170)
- **Related systems**: `StatSheet`, `CombatPower`
- **Possible root cause**: Direct iteration of `[c.main_tech, c.second_tech] + Array(c.aux_tech)` instead of `CongPhap.slotted(c)`.
- **Recommended Fix**: Use `CongPhap.slotted(c)` (or guard `c.second_tech` on `not CongPhap.main_entry(c).is_empty()`) in all four functions.

## Evidence
- **Logs**:
  - `PROBE_09_FIGHTER_COMPILER_SECOND_TECH_EMPTY_MAIN`: `CongPhap.slotted.size=0 FighterCompiler.tech_layers={ "gen_2746144898": 1 }`
- **Visual**: None.

## Related Issues
- [static-audit-combat-dao.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-combat-dao.md) (BUG-06)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_09_FIGHTER_COMPILER_SECOND_TECH_EMPTY_MAIN`)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_09_FIGHTER_COMPILER_SECOND_TECH_EMPTY_MAIN`) for `FighterCompiler`; `BuildGenerator` sites **[Static-Verified]**.
