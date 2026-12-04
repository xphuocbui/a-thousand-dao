# Story 010: Remediation End-to-End Native Rebuild, Parity & Final `/code-review` Gate

> **Epic**: Code Review Remediation (`code-review-remediation`)
> **Status**: Done
> **Layer**: Core / Feature / Presentation
> **Type**: Integration
> **Estimate**: M (0.5 / 1.0 / 1.5 d)
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-04

## Context

**GDD**: All active GDDs covered by remediation Stories `001`–`009` (`design/gdd/combat.md`, `design/gdd/effects.md`, `design/gdd/living-world-tick.md`, `design/gdd/save-load.md`, `design/gdd/data-driven-config.md`, `design/gdd/localization.md`, `design/gdd/guidance-layer.md`, `design/gdd/dao.md`, `design/ux/hud.md`)
**Requirement**: `TR-sim-001`, `TR-sim-002`, `TR-combat-001`, `TR-combat-002`, `TR-save-001`, `TR-config-001`, `TR-l10n-001`, `TR-session-001`, `TR-world-002`, `TR-ui-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0001` through `ADR-0016` (specifically `ADR-0001`, `ADR-0002`, `ADR-0003`, `ADR-0005`, `ADR-0006`, `ADR-0007`, `ADR-0010`, `ADR-0011`, `ADR-0012`, `ADR-0013`, `ADR-0014`, `ADR-0015`, `ADR-0016`)
**ADR Decision Summary**: Rebuilds all native C++17 targets (`fight_core`, `world_core`, `fight_core_py`, WASM) after Stories `001`–`009` land, verifies bit-exact cross-engine parity (Godot GDExtension, Python C ABI, WASM, GDScript world-sim oracle) and zero-regression compliance across the full GdUnit4 suite, L10n CI, TR/entity registries, session fuzzing, and UI screen crawl, and executes a clean re-review via `/code-review` confirming an `APPROVED` verdict across all modified code.
**ADR Version**: `ADR-0001`: `2026-12-01`; `ADR-0002`: `2026-11-29`; `ADR-0003`: `2026-11-29`; `ADR-0005`: `2026-11-29`; `ADR-0006`: `2026-11-29`; `ADR-0007`: `2026-11-29`; `ADR-0010`: `2026-11-29`; `ADR-0011`: `2026-11-29`; `ADR-0012`: `2026-11-29`; `ADR-0013`: `2026-11-29`; `ADR-0014`: `2026-12-02`; `ADR-0015`: `2026-12-02`; `ADR-0016`: `2026-12-03`

**Engine**: Godot 4.7.1 | **Risk**: LOW
**Engine Notes**: Never rebuild Windows native DLLs (`fight_core`, `world_core`, `fight_core_py`) while any Godot test, editor, or rating-worker process holds a DLL lock (`control-manifest.md:98`). Always run the full GdUnit4 suite via the project default balanced runner `python -I tools/run-tests-balanced.py --all --jobs 10` (never calling `GdUnitCmdTool.gd` directly). Verify all 3 Windows DLLs ship only `KERNEL32.dll` and UCRT imports (0 MinGW runtime DLLs).

**Control Manifest Rules (this layer)**:
- Required: Rebuild **all** native targets (`native/fight_core/build.sh`, `native/fight_core/build_py.sh`, `native/fight_core/wasm/build_wasm.py`, `native/world_core/build.sh`) after C++ edits (`ADR-0014`, `ADR-0015`); pass `test_engine.py`, `parity_export.py --check --quick`, `export_combat_library.py --check`, `fight.py --selftest`, `verify_wasm.cjs`, `test_smoke.cpp`, `run_l10n_ci.py`, `registry.sh validate`, `fuzz_session.gd`, `crawl_ui.gd`, and `python -I tools/run-tests-balanced.py --all --jobs 10`; confirm any ADR amendments made in Stories `001`–`009` (e.g., `market_auctions.gd` Formula F8 or `WorldDB` eviction callback) have `control-manifest.md` synchronized via `/create-control-manifest update`.
- Forbidden: Never skip rebuilding either Godot GDExtension, `fight_core_py`, or WASM after C++ edits; never weaken `tests/parity/expected/*.json` golden snapshots; never disable or skip failing GdUnit4 tests; never invoke `GdUnitCmdTool.gd` directly in local runs; never run `rm -rf`, `git reset --hard`, `git clean -f`, or `git stash`.
- Guardrail: `0` GdUnit4 failures, `0` orphan leaks, `0` parse errors; `0` MinGW runtime DLL imports on Windows; `FightCore` `<= 4.8 ms` / `WorldTicker` `<= 150 ms` mean / `<= 250 ms` p99; `/code-review` verdict `APPROVED`.

---

## Acceptance Criteria

*From full-codebase remediation exit criteria (`ADR-0001`, `ADR-0010`, `ADR-0014`, `ADR-0015`, `AGENTS.md`):*

- [x] **AC-1: Clean Rebuild & ABI/Smoke Verification of All Native Binaries (`TR-combat-001`, `TR-combat-002`, `TR-sim-001`)**: All four native targets rebuild cleanly from HEAD with zero warnings/errors — `fight_core` GDExtension (`native/fight_core/build.sh`), `world_core` GDExtension (`native/world_core/build.sh`), `fight_core_py` Python C ABI (`native/fight_core/build_py.sh`), and WASM (`native/fight_core/wasm/build_wasm.py`) — Windows DLLs verify `0` MinGW runtime DLL imports (`KERNEL32.dll` + UCRT only), `native/world_core/test_smoke.cpp` compiles and passes with exit code `0`, and `node native/fight_core/wasm/verify_wasm.cjs` passes with exit code `0`.
- [x] **AC-2: Full GdUnit4 Balanced Suite & Cross-Engine Combat Parity Gates (`TR-sim-001`, `TR-sim-002`, `TR-save-001`, `TR-config-001`)**: `python -I tools/run-tests-balanced.py --all --jobs 10` exits `0` (`0` failures, `0` orphans, `0` parse errors), and Python combat parity/golden suites (`python -I tools/design/combat_sim/test_engine.py`, `python -I tools/design/combat_sim/parity_export.py --check --quick`, `python -I tools/design/combat_sim/export_combat_library.py --check`, `python -I tools/design/combat_sim/fight.py --selftest`) all exit `0` without modifying or weakening `tests/parity/expected/*.json`.
- [x] **AC-3: Localization CI, Registry Validation, Session Fuzzing & UI Screen Crawl (`TR-l10n-001`, `TR-session-001`, `TR-ui-001`)**: `python -I tools/l10n/run_l10n_ci.py` exits `0`, `bash .agents/scripts/registry.sh validate` exits `0`, headless session fuzzing (`tools/qa/fuzz_session.gd` and `tests/integration/session/session_fuzz_invariant_test.gd`) passes with `0` invariant violations, and UI screen crawl (`tools/qa/crawl_ui.gd` and `tests/integration/ui/ui_all_screens_crawl_test.gd`) passes with `0` errors across all screens.
- [x] **AC-4: Final `/code-review` Re-Audit `APPROVED` & Retained Gate Evidence (`TR-world-002`)**: Re-running `/code-review` across the full diff of Stories `001`–`009` confirms **`APPROVED`** (`0` blocking architectural violations, `0` unresolved high-severity correctness/memory/thread-safety defects, `0` regressions on retained Vulkan screenshots from Stories `008`–`009`), any ADR amendments landed during Stories `001`–`009` are reflected in `docs/architecture/control-manifest.md`, and the complete command/output gate report is recorded in `production/qa/code-review-remediation-gate.md`.

---

## Implementation Notes

*Exact verification commands and sequencing (execute in order so native binaries are fresh before running tests):*

1. **Ensure Zero Locked DLLs & Rebuild Native Targets:**
   - Confirm no Godot or Python process holds handles on `bin/windows/*.dll`.
   - Rebuild Godot `fight_core`: `bash native/fight_core/build.sh` (both `debug` and `release` targets as needed by project `.gdextension`).
   - Rebuild Godot `world_core`: `bash native/world_core/build.sh` (both `debug` and `release` targets).
   - Rebuild Python C ABI: `bash native/fight_core/build_py.sh`.
   - Rebuild WASM: `python -I native/fight_core/wasm/build_wasm.py`.
   - Inspect PE import tables (e.g., `objdump -p bin/windows/*.dll | findstr "DLL Name"` or Python PE check) to confirm `0` MinGW runtime DLL dependencies (`libstdc++-6.dll`, `libgcc_s_seh-1.dll`, `libwinpthread-1.dll`).
2. **Native C++17 & WASM Verification:**
   - Compile and execute `native/world_core/test_smoke.cpp` (confirm `0` failures, including new adversarial bounds/null-deref cases added in Stories `001`–`005`).
   - Run `node native/fight_core/wasm/verify_wasm.cjs` (confirm resolved-build art feature/counter/`null`-duration parity passes).
3. **Python Combat Parity & Golden Regression Gates:**
   - `python -I tools/design/combat_sim/test_engine.py`
   - `python -I tools/design/combat_sim/parity_export.py --check --quick`
   - `python -I tools/design/combat_sim/export_combat_library.py --check`
   - `python -I tools/design/combat_sim/fight.py --selftest`
4. **Full GdUnit4 Balanced Suite:**
   - `python -I tools/run-tests-balanced.py --all --jobs 10`
   - Also spot-check `WORLD_SIM_FORCE_GDSCRIPT=1` against `tests/unit/world/world_core_native_parity_test.gd` to confirm bit-identical GDScript oracle parity.
5. **Localization, Registry, Fuzz & Crawl Gates:**
   - `python -I tools/l10n/run_l10n_ci.py`
   - `bash .agents/scripts/registry.sh validate`
   - Run `tools/qa/fuzz_session.gd` (`godot --headless --path . -s res://tools/qa/fuzz_session.gd`) and `tools/qa/crawl_ui.gd` (`godot --headless --path . -s res://tools/qa/crawl_ui.gd`) — note exact CLI flags from each script's header before running.
6. **ADR / Control-Manifest Sync & Final `/code-review`:**
   - If Stories `001`–`009` added or amended any ADR (e.g., `market_auctions.gd` Formula F8 under `ADR-0002`, `WorldDB` eviction callback under `ADR-0014`/`ADR-0011`, or `S4b_beasts` under `ADR-0014`), verify `/create-control-manifest update` has synchronized `docs/architecture/control-manifest.md`.
   - Execute `/code-review` on all files modified across Stories `001`–`009` and verify verdict is **`APPROVED`**.
   - Record all command exit codes, timings, test counts, DLL import verification, screenshot references (Stories `008`–`009`), and `/code-review` verdict in `production/qa/code-review-remediation-gate.md`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Stories 001–009: Implementing the individual C++17, Core/Feature, Session/Guidance/Terminal, Shader/Map/Audio, and UI/L10n/Tooltip/AccessKit fixes (if a gate fails in Story 010, fix only small integration fallout or bounce back to the owning story rather than absorbing new feature scope).

---

## Files

*Expected rebuild artifacts and QA gate documentation:*

- `bin/windows/libfight_core.windows.template_debug.x86_64.dll` (rebuilt — if modified by Stories 001–009)
- `bin/windows/libfight_core.windows.template_release.x86_64.dll` (rebuilt — if modified by Stories 001–009)
- `bin/windows/fight_core_py.dll` (rebuilt — if modified by Stories 001–009)
- `bin/windows/libworld_core.windows.template_debug.x86_64.dll` (rebuilt — if modified by Stories 001–009)
- `bin/windows/libworld_core.windows.template_release.x86_64.dll` (rebuilt — if modified by Stories 001–009)
- `native/fight_core/wasm/` build output (rebuilt — if modified by Stories 001–009)
- `production/qa/code-review-remediation-gate.md` (new — retained end-to-end gate report with command logs, counts, DLL import check, screenshot index, and `/code-review` `APPROVED` verdict)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Native rebuilds, zero-MinGW ABI check, C++ smoke & WASM parity (`TR-combat-001`, `TR-combat-002`)
  - Given: All code changes from Stories `001`–`009` merged cleanly with no processes locking `bin/windows/*.dll`.
  - When: Running `native/fight_core/build.sh`, `native/world_core/build.sh`, `native/fight_core/build_py.sh`, `native/fight_core/wasm/build_wasm.py`, compiling & running `native/world_core/test_smoke.cpp`, checking DLL imports, and running `node native/fight_core/wasm/verify_wasm.cjs`.
  - Then: Every build and test command exits `0`; PE import check confirms zero MinGW runtime DLLs; and WASM + C++ smoke suites pass 100%.
  - Edge cases: Both `template_debug` (`DEBUG_ENABLED` probe active) and `template_release` (`FightProbe` compiled out) build cleanly.
- **AC-2**: Full GdUnit4 balanced suite & Python golden combat parity (`TR-sim-001`, `TR-sim-002`, `TR-save-001`)
  - Given: Freshly rebuilt native binaries from AC-1.
  - When: Running `python -I tools/run-tests-balanced.py --all --jobs 10`, `test_engine.py`, `parity_export.py --check --quick`, `export_combat_library.py --check`, and `fight.py --selftest`.
  - Then: Every suite exits `0` with `0` failures, `0` orphans, `0` parse errors, and zero modifications to `tests/parity/expected/*.json`.
  - Edge cases: `WORLD_SIM_FORCE_GDSCRIPT=1` parity run matches default native world-sim hashes bit-for-bit.
- **AC-3**: L10n CI, registry validation, fuzz & UI crawl (`TR-l10n-001`, `TR-session-001`, `TR-ui-001`)
  - Given: Freshly rebuilt binaries and all UI/L10n remediation changes from Stories `007`–`009`.
  - When: Running `python -I tools/l10n/run_l10n_ci.py`, `bash .agents/scripts/registry.sh validate`, `tools/qa/fuzz_session.gd`, and `tools/qa/crawl_ui.gd`.
  - Then: Every check exits `0` with zero missing/orphan l10n keys, zero registry schema errors, zero fuzz invariant failures, and zero UI crawl errors/exceptions.
  - Edge cases: `fuzz_session.gd` exercises save/load round-trips, multi-season seclusion, and death/succession without money-conservation or RNG drift.
- **AC-4**: Final `/code-review` `APPROVED` & retained evidence report (`TR-world-002`)
  - Given: AC-1 through AC-3 all green and dual-resolution Vulkan screenshots retained from Stories `008` and `009`.
  - When: Executing `/code-review` across all modified files in Stories `001`–`009` and writing `production/qa/code-review-remediation-gate.md`.
  - Then: `/code-review` returns `APPROVED` with `0` blocking architectural violations and `0` open high-severity findings; `production/qa/code-review-remediation-gate.md` documents every command, exit code, and evidence path.
  - Edge cases: Any `CONCERNS` or `BLOCKED` item surfaced during re-review is resolved and re-verified before closing Story 010.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Retained gate report: `production/qa/code-review-remediation-gate.md` recording exit code `0` for:
  - Native rebuilds (`fight_core`, `world_core`, `fight_core_py`, WASM) + DLL import check
  - `native/world_core/test_smoke.cpp` & `node native/fight_core/wasm/verify_wasm.cjs`
  - `python -I tools/run-tests-balanced.py --all --jobs 10` (`0` failures, `0` orphans, `0` parse errors)
  - `python -I tools/design/combat_sim/test_engine.py`, `parity_export.py --check --quick`, `export_combat_library.py --check`, `fight.py --selftest`
  - `python -I tools/l10n/run_l10n_ci.py` & `bash .agents/scripts/registry.sh validate`
  - `tools/qa/fuzz_session.gd` & `tools/qa/crawl_ui.gd`
  - Final `/code-review` verdict: `APPROVED`
  - Verified retained Vulkan screenshots from Stories `008` and `009`

**Status**: [x] Passed — full gate evidence & `/code-review` `APPROVED` verdict recorded in [`production/qa/code-review-remediation-gate.md`](../../qa/code-review-remediation-gate.md) (2026-12-04).

---

## Dependencies

- Depends on: Stories `001`–`009` under `production/epics/code-review-remediation/` (specifically `story-001` through `story-005`, `production/epics/code-review-remediation/story-006-world-sim-dao-way-and-cache-invalidation.md`, `production/epics/code-review-remediation/story-007-session-guidance-rating-and-terminal-fixes.md`, `production/epics/code-review-remediation/story-008-map-terrain-shader-and-engine-lifecycle-fixes.md`, `production/epics/code-review-remediation/story-009-ui-l10n-tooltip-caching-and-accesskit-fixes.md`)
- Unlocks: None (epic completion & production-hardening sign-off)
