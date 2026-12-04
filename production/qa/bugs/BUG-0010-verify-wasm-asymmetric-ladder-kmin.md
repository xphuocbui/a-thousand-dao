# Bug Report

## Summary
**Title**: `verify_wasm.cjs` fails on asymmetric `combat_rankings.json` ladder (`k_min: -256` vs `2 * k_max + 1`)
**ID**: BUG-0010
**Severity**: S2-High
**Priority**: P1-Fix this sprint
**Status**: Verified Fixed
**Reported**: 2026-12-04
**Reporter**: —

## Classification
- **Category**: Gameplay
- **System**: Combat WASM Verification (`native/fight_core/wasm/verify_wasm.cjs`)
- **Frequency**: Always
- **Regression**: Yes

## Environment
- **Build**: `f4d485b46` (dirty working tree)
- **Platform**: Windows (`Node.js v22.19.0`, `site/assets/wasm/fight_core.{js,wasm}`)
- **Scene/Level**: WASM verification harness (`verify_wasm.cjs`)
- **Game State**: `assets/data/combat_rankings.json` defines asymmetric rung bounds (`k_min: -256`, `k_max: 416`, ladder row length `673`).

## Reproduction Steps
**Preconditions**: Node `v22.19.0` and built `site/assets/wasm/fight_core.{js,wasm}`.

1. Run `node native/fight_core/wasm/verify_wasm.cjs`.
2. Parity (`4/4`) and compile+DLL (`5/5`) checks pass, then `verify_wasm.cjs:306-318` builds `ladderPayload` omitting `k_min` and calls `_fc_wasm_rate_build`.
3. `verify_wasm.cjs:320` asserts `rateSelf.ok === true`.

**Expected Result**: `ladderPayload` and `fc_wasm_rate_build` support asymmetric `k_min`/`k_max` bounds (`673` rungs) matching `combat_rankings.json`, and `verify_wasm.cjs` exits `0`.
**Actual Result**: `verify_wasm.cjs` exits `1` with `AssertionError [ERR_ASSERTION]: rate_build(typical-r2) failed: ladder row length does not match 2 * k_max + 1` (`833` expected vs `673` actual).

## Technical Context
- **Likely affected files**:
  - [verify_wasm.cjs](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/wasm/verify_wasm.cjs#L305-L320)
  - [combat_rankings.json](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/combat_rankings.json)
- **Related systems**: `fight_wasm_api.cpp`, `CombatRankings`
- **Possible root cause**: `assets/data/combat_rankings.json` uses asymmetric rung bounds (`k_min: -256`, `k_max: 416`, row length `673`), while `verify_wasm.cjs:306-314` constructs `ladderPayload` without `k_min` and the WASM `fc_wasm_rate_build` check expects `2 * k_max + 1` (`833`).
- **Recommended Fix**: Pass `k_min: rankings.k_min` in `verify_wasm.cjs` `ladderPayload` and ensure `fight_wasm_api.cpp` / `fight_core.wasm` handles asymmetric `[k_min, k_max]` ladder row lengths (and rebuild WASM artifacts if needed).

## Evidence
- **Logs**:
  - `VERIFICATION FAILED: AssertionError [ERR_ASSERTION]: rate_build(typical-r2) failed: ladder row length does not match 2 * k_max + 1 at main (C:\Users\xphuo\IdeaProjects\my-game\native\fight_core\wasm\verify_wasm.cjs:320:10)`
- **Visual**: None.

## Related Issues
- [stress-world-autoplay-2026-12-04.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/reports/stress-world-autoplay-2026-12-04.md) (Section 3.1)
- [regression-suite.md](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/regression-suite.md) (Section 3 & Section 4 CI gap note)

## Notes
- **[Working-Tree Regression]**: Uncommitted/recent `k_min: -256` asymmetric ladder change vs `verify_wasm.cjs` / WASM check; runtime-reproduced via `node native/fight_core/wasm/verify_wasm.cjs` (`exit 1`) in `stress-world-autoplay-2026-12-04.md`.
