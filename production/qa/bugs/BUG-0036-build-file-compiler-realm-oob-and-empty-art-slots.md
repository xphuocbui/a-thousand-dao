# Bug Report

## Summary
**Title**: `BuildFileCompiler._expand` indexes `slots_by_realm[r]` before `realm` bounds validation, and `empty_art_slots` subtracts free-slot arts (GDScript & C++)
**ID**: BUG-0036
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Combat (`src/gameplay/combat/fight/build_file_compiler.gd`, `native/fight_core/src/build_compiler.hpp`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `BuildFileCompiler.compile`, `_expand`, `build_counts`, C++ `build_compiler.hpp:4811-4814`
- **Game State**: Build file with `tree_effects` and out-of-range `"realm"` (`-1` or `5`), or `d["arts"]` containing `talisman_free_slot: true` / `free_slot_kind` entries alongside an `empty_art_slots`-scaling effect.

## Reproduction Steps
**Preconditions**: Build file dictionary compiled via `BuildFileCompiler.compile` or C++ `compile_build`.

1. Pass a build file with `d["arts"]` containing 1 ordinary art and 1 `talisman_free_slot` / `free_slot_kind` art at `realm = 0` (`slots = 3`), and inspect `build_counts(d)["empty_art_slots"]` (`build_file_compiler.gd:559`, `build_compiler.hpp:4812`).
2. Or pass `"realm": 5` (or `-1`) with `"tree_effects": [...]` to `BuildFileCompiler.compile()`, which calls `_expand` (`208`) -> `build_counts` (`404`) -> `_max_art_slots` -> `_c.slots_by_realm[r]` (`551`) before `_to_build` checks `r < 0 or r > 4` (`856`).

**Expected Result**: `realm` bounds are validated before `_expand()`, and `empty_art_slots` ignores free-slot arts (`talisman_free_slot` / `free_slot_kind != ""`), yielding `2` empty slots in step 1.
**Actual Result**: Step 1 yields `empty_art_slots_with_1_free_slot=1` instead of `2`; step 2 triggers an out-of-bounds array index error on `_c.slots_by_realm[r]` instead of a clean validation error.

## Technical Context
- **Likely affected files**:
  - [build_file_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/build_file_compiler.gd#L208)
  - [build_file_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/build_file_compiler.gd#L404)
  - [build_file_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/build_file_compiler.gd#L550-L560)
  - [build_file_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/build_file_compiler.gd#L855-L858)
  - [build_compiler.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/build_compiler.hpp#L4811-L4814)
- **Related systems**: `FightCore`, `Open Sky` / `empty_art_slots`-scaling effects
- **Possible root cause**: `empty_art_slots` uses raw `arts.size()` without excluding free-slot entries, and GDScript `BuildFileCompiler.compile()` defers `realm` bounds checking until `_to_build()`.
- **Recommended Fix**: Validate `realm` bounds before `_expand` in `BuildFileCompiler.compile`, and exclude `talisman_free_slot` / `free_slot_kind != ""` entries when counting ordinary arts for `empty_art_slots` in both GDScript and C++.

## Evidence
- **Logs**:
  - `PROBE_11_BUILD_FILE_COMPILER_NO_WARD_AND_EMPTY_SLOTS`: `empty_art_slots_with_1_free_slot=1 (expected 2) errors=[]`
- **Visual**: None.

## Related Issues
- [static-audit-combat-dao.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-combat-dao.md) (BUG-08)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_11_BUILD_FILE_COMPILER_NO_WARD_AND_EMPTY_SLOTS`)

## Notes
- **[Runtime-Reproduced]**: `empty_art_slots` over-subtraction reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_11`).
- Pre-validation `slots_by_realm[r]` OOB index and C++ `empty_art_slots` mirror are **[Static-Verified]** at `build_file_compiler.gd:208, 404, 551` and `build_compiler.hpp:4811-4814`.
