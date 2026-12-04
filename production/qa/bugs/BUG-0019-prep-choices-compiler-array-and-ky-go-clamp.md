# Bug Report

## Summary
**Title**: `prep_choices`: `kiep_trials` `+8` L2 passive and `thien_dao_rule` `no_refusal` unreachable for canonical `Array` inputs; `ky_go_sacrifice` clamped `[0, 3]` vs `[-1, 15]` (GDScript & C++)
**ID**: BUG-0019
**Severity**: S2-High
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Combat / Dao Prep (`src/gameplay/combat/fight/build_file_compiler.gd`, `native/fight_core/src/build_compiler.hpp`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: Foreseen combat compilation (`BuildFileCompiler._apply_prep_choices`, C++ `compile_build` step 10b)
- **Game State**: Cultivator uses `PREP_CHOICES` (`kiep_trials`, `thien_dao_rule`, or `ky_go_sacrifice`).

## Reproduction Steps
**Preconditions**: Canonical `PREP_CHOICES` in `assets/data/combat_engine.json` (`kiep_trials` & `thien_dao_rule` have `"mode": "multi"` returning `Array`; `ky_go_sacrifice` has `"min": -1, "max": 15`).

1. Compile a build with `"kiep_trials": ["half_qi", "seventy_hp"]`, `"thien_dao_rule": ["no_refusal"]`, or `"ky_go_sacrifice": -1` / `5`.
2. Both `BuildFileCompiler._apply_prep_choices` (`build_file_compiler.gd:448-502`) and C++ `build_compiler.hpp:4919-5025` only emit `prep:kiep_trials` (`L2: +8.0 * nv`) in the number branch, only emit `prep:thien_dao_rule:no_refusal` in the `String` branch, and clamp `ky_go_sacrifice` to `[0, 3]`.

**Expected Result**: `Array` inputs grant `prep:kiep_trials` (`L2: +8` per trial) and `prep:thien_dao_rule:no_refusal`, and `ky_go_sacrifice` preserves `[-1, 15]` (`-1` auto, `4..15` high-realm slots).
**Actual Result**: `has_prep_kiep_trials=false`, `has_no_refusal_passive=false`, `ky_go(-1)=0.0`, and `ky_go(5)=3.0`.

## Technical Context
- **Likely affected files**:
  - [build_file_compiler.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/build_file_compiler.gd#L448-L502)
  - [build_compiler.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/build_compiler.hpp#L4919-L5025)
  - [fight_engine.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp#L564-L578)
  - [combat_engine.json](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/combat_engine.json)
- **Related systems**: `DaoWay`, Track C Way mechanics (`Kiếp Đạo`, `Thiên Đạo`, `Kỳ Gộ`)
- **Possible root cause**: Compiler `Array` vs `String`/number branch mismatches against `PREP_CHOICES` schema in `combat_engine.json`, plus hardcoded `[0, 3]` clamp on `ky_go_sacrifice`.
- **Recommended Fix**: Handle `kiep_trials` (`prep:kiep_trials` `L2: 8.0 * float(min(cnt, max_t))` and `prep.kiep_trials`) and `thien_dao_rule` (`no_refusal` passive and `prep.thien_dao_rule`) in the `Array` branch, and clamp `ky_go_sacrifice` to `[-1, 15]` in both GDScript and C++.

## Evidence
- **Logs**:
  - `PROBE_05_PREP_CHOICES_COMPILER`: `has_prep_kiep_trials=false has_no_refusal_passive=false ky_go(-1)=0.0 ky_go(5)=3.0 errors=[]`
- **Visual**: None.

## Related Issues
- [static-audit-combat-dao.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-combat-dao.md) (BUG-01)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_05_PREP_CHOICES_COMPILER`)
- `BUG-0020` (`DaoWay.prep_choice_catalog` fallback mismatch)

## Notes
- **[Runtime-Reproduced]**: GDScript compiler behavior reproduced in `tools/qa/repro_wave1_bugs.gd` (`PROBE_05_PREP_CHOICES_COMPILER`); C++ parity mirror **[Static-Verified]** in `native/fight_core/src/build_compiler.hpp:4919-5025`.
