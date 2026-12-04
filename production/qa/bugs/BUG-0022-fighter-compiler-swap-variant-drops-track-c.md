# Bug Report

## Summary
**Title**: `FighterCompiler._compile_swap_variant` and `_shallow_clone_for_swap` omit all Track C combat hooks
**ID**: BUG-0022
**Severity**: S2-High
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Combat / Market Mirror (`src/gameplay/combat/fight/fighter_compiler.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `MarketAuctions.compile_mirror_pair` -> `FighterCompiler._compile_swap_variant`
- **Game State**: Core Formation+ NPC holding Track C Way hooks (`prep_choice_presets`, `free_slots_*`, `carried_ground`, `alt_arts`, `stored_jade_art`, or `si_chosen_tag`).

## Reproduction Steps
**Preconditions**: Character has Track C hooks (`prep_choice_presets`, `si_chosen_tag = "hoa"`, `stored_jade_art`, etc.).

1. Call `FighterCompiler.character_build_file(c, ...)` directly (includes `_compile_track_c_hooks` at `440`, `446-540`).
2. Compare against `FighterCompiler.build_swap_baseline` / `character_build_file_with_item_swap`, which invoke `_shallow_clone_for_swap` (`900-949`) and `_compile_swap_variant` (`952-1130`).

**Expected Result**: `_shallow_clone_for_swap` preserves all Track C `Character` fields and `_compile_swap_variant` calls `_compile_track_c_hooks(...)` so mirror pairs match direct compilation.
**Actual Result**: `_shallow_clone_for_swap` drops `prep_choice_presets`, `stored_jade_art`, `si_chosen_tag` (and `canonical_dao`, `dao_facet`, `scripted_dao`, `tie_rows`, `tribulation_buffs`, `quest_boons`, `interaction_buffs`, `formations`), and `_compile_swap_variant` never calls `_compile_track_c_hooks` (`direct{prep=true,chosen_tag='hoa'} vs swap_build_a{prep=false,chosen_tag=''}`).

## Technical Context
- **Likely affected files**:
  - [fighter_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd#L440-L540)
  - [fighter_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd#L900-L1130)
  - [market_auctions.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market_auctions.gd#L469-L484)
- **Related systems**: `MarketAuctions`, `DaoWay` (Track C hooks)
- **Possible root cause**: `_shallow_clone_for_swap` and `_compile_swap_variant` were not updated when Track C hooks were added to `character_build_file`.
- **Recommended Fix**: Copy the missing Track C `Character` fields in `_shallow_clone_for_swap` and invoke `_compile_track_c_hooks(...)` inside `_compile_swap_variant`.

## Evidence
- **Logs**:
  - `PROBE_08_FIGHTER_COMPILER_SWAP_TRACK_C_DROP`: `direct{prep=true,chosen_tag='hoa'} vs swap_build_a{prep=false,chosen_tag=''}`
- **Visual**: None.

## Related Issues
- [static-audit-combat-dao.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-combat-dao.md) (BUG-04)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_08_FIGHTER_COMPILER_SWAP_TRACK_C_DROP`)

## Notes
- **[Runtime-Reproduced]**: Reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_08_FIGHTER_COMPILER_SWAP_TRACK_C_DROP`).
