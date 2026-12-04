# Bug Report

## Summary
**Title**: `SaveStore.delete` rejects valid non-ASCII-only slot names that `SaveStore.write` and `read` accept
**ID**: BUG-0032
**Severity**: S3-Medium
**Priority**: P2-Fix soon
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Save/Load (`src/core/save/save_store.gd`)
- **Frequency**: Always
- **Regression**: Unknown

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Godot_v4.7.1-stable_win64_console.exe`)
- **Scene/Level**: `SaveStore.delete`, `SaveStore._has_alnum_stem`
- **Game State**: Player saves a slot with a non-ASCII-only name (e.g., `"修仙"`).

## Reproduction Steps
**Preconditions**: `SaveStore` initialized on a writable save directory.

1. Call `store.write("修仙", {"ok": 1})` (`TextNorm.safe_slot_stem("修仙")` hashes to `"save_c40e8e22"`).
2. Confirm `store.read("修仙")` returns `{"ok": 1}`.
3. Call `store.delete("修仙")` (`save_store.gd:95-97`).

**Expected Result**: `SaveStore.delete("修仙")` normalizes the slot identically to `write`/`read` and deletes `"save_c40e8e22.json"`, returning `OK` (`0`).
**Actual Result**: `_has_alnum_stem("修仙")` (`save_store.gd:125-131`) checks only ASCII `0x61..0x7A` and `0x30..0x39` on the un-normalized string, returning `ERR_INVALID_PARAMETER` (`31`) and leaving the save file on disk (`still_present=true`).

## Technical Context
- **Likely affected files**:
  - [save_store.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/core/save/save_store.gd#L38-L60)
  - [save_store.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/core/save/save_store.gd#L95-L97)
  - [save_store.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/core/save/save_store.gd#L125-L131)
  - [text_norm.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/core/text_norm.gd#L252-L256)
- **Related systems**: `TextNorm`, `TerminalApp` (which worked around this at `terminal_app.gd:1140`), `MapScreen`
- **Possible root cause**: `SaveStore.delete` validates `_has_alnum_stem(slot)` on raw `slot` rather than accepting non-ASCII characters hashed by `TextNorm.safe_slot_stem()`.
- **Recommended Fix**: Update `_has_alnum_stem(slot)` (or `SaveStore.delete`) to accept slots whose `TextNorm.safe_slot_stem()` yields a non-empty stem (rejecting only empty/whitespace/ASCII-punctuation-only/`. `/`..` inputs).

## Evidence
- **Logs**:
  - `PROBE_01_SAVESTORE_DELETE_NON_ASCII`: `norm='save_c40e8e22' write=0 read_ok=true delete=31 (ERR_INVALID_PARAMETER=31) still_present=true`
  - `DEEP_FINDING [A-SaveStore][S3] SaveStore.delete rejects non-ASCII slot accepted by write/read :: write(修仙)=0 read_ok=true delete(修仙)=31 (ERR_INVALID_PARAMETER)`
- **Visual**: None.

## Related Issues
- [static-audit-core-native.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/static-audit-core-native.md) (Finding #7)
- [repro-verification-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/repro-verification-2026-12-04.md) (`PROBE_01_SAVESTORE_DELETE_NON_ASCII`)
- [deep-fuzz-and-native-repro-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/deep-fuzz-and-native-repro-2026-12-04.md) (Finding #9)

## Notes
- **[Runtime-Reproduced]**: Reproduced independently in both `tools/qa/repro_wave1_bugs.gd` (`PROBE_01`) and `tools/qa/fuzz_deep_subsystems.gd` (`A-SaveStore`).
