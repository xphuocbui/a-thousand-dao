# Story 002: Native Fight Core Memory Safety, Loop Guards & Cross-Target Parity

> **Epic**: Code Review Remediation (`code-review-remediation`)
> **Status**: Done
> **Layer**: Core / Feature
> **Type**: Logic
> **Estimate**: M (1.0 / 1.5 / 2.0 d)
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-04

## Context

**GDD**: `design/gdd/combat.md`, `design/gdd/effects.md`, `design/gdd/power-rankings.md`, `design/gdd/data-driven-config.md`
**Requirement**: `TR-combat-001`, `TR-combat-002`, `TR-effects-001`, `TR-sim-001`, `TR-config-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0015: The Native Fight Core (C++ GDExtension)`, `ADR-0001: The Combat Engine in Godot`, `ADR-0003: Fight-Based Power Ratings`, `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`
**ADR Decision Summary**: `native/fight_core/src/` is the single C++17 combat simulation engine shared across Godot GDExtension, Python C ABI (`ctypes`), and WASM; every combat fix lands once in C++ with aligned packers, dual-target (plus WASM) rebuilds shipping zero MinGW runtime DLLs, strict IEEE `-ffp-contract=off` float determinism, and zero regressions against the `tests/parity/expected/*.json` golden snapshots.
**ADR Version**: `ADR-0015`: `2026-12-02`; `ADR-0001`: `2026-12-01`; `ADR-0003`: `2026-11-29`; `ADR-0012`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Godot GDExtension builds against `godot-cpp 10.0.0-stable` (`api_version=4.7`, `bin/fight_core.gdextension` `compatibility_minimum = "4.7"`, `reloadable = false`) with `-ffp-contract=off` and static MinGW C++ runtime (`use_static_cpp=yes`). Never rebuild Windows DLLs while Godot tests or rating batches hold the DLL loaded. All 3 Windows DLLs must import only `KERNEL32.dll` and UCRT (`0` MinGW runtime DLLs).

**Control Manifest Rules (this layer)**:
- Required: Edit `native/fight_core/src/` once for every combat rule fix; keep `pack_common.hpp`, `native_pack.gd`, `_native_pack.py`, and `fight_wasm_api.cpp` aligned; fail immediately on invalid vocabulary/parameters in `pack_common.hpp` (`V_LAST_ACT_WINDOW` `every <= 0.0`); rebuild Godot GDExtension (`build.sh`), Python C ABI (`build_py.sh`), and WASM (`build_wasm.py`); pass `test_engine.py`, `parity_export.py --check --quick`, `export_combat_library.py --check`, `fight.py --selftest`, and GdUnit4 `tests/unit/combat`, `tests/unit/ranking`, `tests/parity`; keep `ClassDB`-only discovery in GDScript and `#ifdef DEBUG_ENABLED`-only `FightProbe`.
- Forbidden: Never name native classes (`FightCore`, `NativeLibrary`, `NativeLadder`, `NativeBatchCancel`, `FightProbe`) directly in GDScript; never skip rebuilding `build.sh`, `build_py.sh`, or WASM after C++ edits; never use `-ffast-math` / FMA contraction; never throw C++ exceptions or keep static mutable state in `native/fight_core/src/`; never weaken `tests/parity/expected/*.json` golden snapshots.
- Guardrail: 1v1 fight resolution stays `<= 4.8 ms` (`< 50 ms` `TR-combat-002`, baseline `0.2931 ms/fight` release `-O3`); `FightBackend.compile_build_file()` stays `~0.049 ms` avg; `0` diffs across 49 exact + 13 chancy golden parity fixtures.

---

## Acceptance Criteria

*From full-codebase code review (`lane2.md` §1.2, §4.1, §4.2, §4.3, §4.4, §4.6, §5) and `ADR-0015` / `ADR-0001` / `ADR-0012`:*

- [x] **C++17 Re-Entrancy UAF Closed & Loop/Stance/Talisman Safety Fixed (`ADR-0015`, `TR-combat-001`)**: `V_FIRE_ART` (`native/fight_core/src/effect_runner.hpp:2144-2153`) copies `ArtDef` by value before invoking `Fight::hit()` so re-entrant `V_SWAP_LOADOUT` or `V_COPY_FOE_ART` callbacks cannot leave a dangling pointer into `s.live_arts`; `V_LAST_ACT_WINDOW` rejects `every <= 0.0` (and `ms(every) <= 0`) in `pack_common.hpp:1968` with a defensive guard in `fight_engine.hpp:2514-2524`; `Fight::act()` (`fight_engine.hpp:2536-2542`) refreshes stance `suppress` inside the per-art loop when an earlier art changes stance via `V_STATE`; and `side_talisman_usages()` (`fight_core.cpp:436-459`, `fight_c_internal.hpp:180-206`) preserves pre-swap talisman counts across `swap_loadout` (`fight_engine.hpp:526-529`).
- [x] **GDScript Profile, Ladder & Log Parity Restored (`ADR-0001`, `ADR-0003`, `ADR-0012`)**: `RatingLadder._clone_rung_profile()` (`rating_ladder.gd:116-184`) preserves all 6 previously dropped `FighterProfile` fields (`alt_arts`, `max_art_slots`, `tags`, `life`, `formation_standing`, `base_lifespan`) matching C++ `scale_profile_rung()`; `FighterProfileLoader.from_sim_build()` (`fighter_profile_loader.gd:84-88`) accepts `formation_standing` and `base_lifespan`; `FightLogRow.to_array()` (`fight_log_row.gd:28-79`) formats `Kind.FEED` cleanly; `CombatConstants.REQUIRED_K` (`combat_constants.gd:23-34, 288`) includes `"avoid_budget"` with safe `.get()` access; and `BuildFileCompiler._max_art_slots()` (`build_file_compiler.gd:588-590`) bounds-guards missing/empty `slots_by_realm`.
- [x] **WASM Resolved-Build Normalizer Parity Restored (`ADR-0015`, `TR-effects-001`)**: `native/fight_core/wasm/fight_wasm_api.cpp:438-455, 485-488, 730-732` preserves `guards`, `movements`, `steps`, and `empower` in `normalize_resolved_art()`, maps `null` buff/debuff stack durations (`bv->arr[1]`) to `-1.0` (permanent) instead of `0.0`, and accepts sim builds' `counters` array in `normalize_resolved_build_json()`.
- [x] **All 3 Native Targets Rebuilt & Parity/Regression Suites Green (`ADR-0015`, `TR-sim-001`)**: Godot GDExtension (`build.sh`, debug + release), Python C ABI (`build_py.sh`), and WASM (`build_wasm.py`) rebuild cleanly with `0` MinGW runtime DLL imports; Python & WASM gates pass except `t26_bang_tam_kit_exact` in `parity_export.py --check --quick` (48/49 exact `same`; `t26_bang_tam_kit_exact.json` was exported under pre-fix stale `sup` so `rime-lotus` fired at `t=6000` despite `jade-vessel` suppressing it); GdUnit4 `tests/unit/combat tests/unit/ranking tests/parity` pending Wave 1 Godot test barrier.

---

## Implementation Notes

- **`V_FIRE_ART` Value Copy (`native/fight_core/src/effect_runner.hpp:2099-2154`):**
  - Mirror the existing `base_art_copy` fix in `Fight::act()` (`fight_engine.hpp:2637-2645`) and `shape()` (`L3002-3003`): bind `const ArtDef fa_copy = arts[static_cast<size_t>(ai)];` (by value, not `const auto &fa`) before calling `f.hit(s, o, fa_copy.c * a.share * n, fa_copy.dtype, &fa_copy, HK_ART, false, nullptr, false);`.
  - Audit all other `s.arts()` / `s.live_arts` references in `effect_runner.hpp` passed into `f.hit()` or event emitters to confirm no second dangling reference exists.
- **`V_LAST_ACT_WINDOW` Infinite-Loop Guard (`pack_common.hpp:1968`, `fight_engine.hpp:2514-2524, 4954-4956`):**
  - In `pack_common.hpp:1968`, reject `out.window_spec.every <= 0.0` (and `ms(out.window_spec.every) <= 0`) with an explicit pack error, matching `V_CONSUME:1808` (`per == 0.0`).
  - In `fight_engine.hpp:2514-2524` (and where `s.window_every` is initialized at `L4954-4956`), add a defensive `if (s.window_every <= 0) break;` guard so malformed direct structs can never infinite-loop.
- **Stance `suppress` Refresh & Pre-Swap Talisman Accounting (`fight_engine.hpp`, `fight_core.cpp`, `fight_c_internal.hpp`):**
  - In `Fight::act()` (`fight_engine.hpp:2536-2542`), resolve `sup` inside the per-art `for (size_t i = 0; i < s.arts().size(); i++)` loop whenever `s.state_idx` changes (matching `state_ov_el` at `L2586` and `post_ov_el` at `L2662`).
  - In `Side` (`types.hpp` / `fight_engine.hpp:526-529`), accumulate talisman usage counts in a swap-persistent ledger (e.g., flushed from `s.fired` / `s.art_stock` before `swap_loadout` resets them, and reset in `Side::reset()`) and merge/read it in `side_talisman_usages()` in both `fight_core.cpp:436-459` and `c_api/fight_c_internal.hpp:180-206`.
- **GDScript Fixes:**
  - `rating_ladder.gd:116-184`: copy `alt_arts` (deep-cloning `ArtDef` entries if mutable), `max_art_slots`, `tags` (`.duplicate()`), `life` (`.duplicate(true)`), `formation_standing`, and `base_lifespan` in `_clone_rung_profile()`.
  - `fighter_profile_loader.gd:84-88`: add `"formation_standing"` and `"base_lifespan"` to the allowed/parsed field set matching `fighter_profile.gd:125,127` and `pack_common.hpp:3059-3060`.
  - `fight_log_row.gd:28-79`: add `Kind.FEED:` in `to_array()` returning `["feed", t_ms, side, art_id]` (appending `values` if non-empty, matching `NativeFightUnpack.to_log_row` and Python log row schema).
  - `combat_constants.gd:23-34, 288`: add `"avoid_budget"` to `REQUIRED_K` and use `.get("avoid_budget", ...)` (and replace unguarded `kd.*` dot-access in the same block with `.get()`).
  - `build_file_compiler.gd:588-590`: guard `if _c == null or _c.slots_by_realm.is_empty(): return 0` and `clampi(rc, 0, _c.slots_by_realm.size() - 1)` in `_max_art_slots()`.
- **WASM Normalizer (`native/fight_core/wasm/fight_wasm_api.cpp:438-455, 485-488, 730-732`):**
  - Preserve incoming `guards`, `movements`, `steps`, and `empower` arrays from the resolved art JSON (defaulting to empty arrays only when absent).
  - Check `bv->arr[1].is_null()` before calling `.as_double()` and emit `-1.0` for permanent (`null`) stack durations.
  - In `normalize_resolved_build_json()` (`L730-732`), accept `counters` array in addition to `counter_def`.
- **Rebuilds & Verification Order:**
  - Ensure no Godot processes are running before rebuilding DLLs on Windows.
  - Run `bash native/fight_core/build.sh` (debug + release), `bash native/fight_core/build_py.sh`, and `python -I native/fight_core/wasm/build_wasm.py`.
  - Verify `0` MinGW runtime DLL imports on rebuilt Windows DLLs (`objdump -p ... | grep "DLL Name"` via Git Bash or Python `pefile`/script).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- `RatingService.world_fight()` / `ranking()` `ADR-0006` `peek_person()` fix and widespread `ADR-0013` hardcoded 5-realm (`0..4`) cleanup across `fight_core` / `rating_service.gd` / `combat_constants.gd` (tracked in dedicated ADR-compliance / facade remediation stories).
- `production/epics/code-review-remediation/story-003-native-world-core-bounds-and-thread-safety.md`: `native/world_core/` C++17 bounds & concurrency fixes.
- `production/epics/code-review-remediation/story-004-core-stat-sheet-items-and-character-fixes.md`: Core `StatSheet`, `ItemCard`, `LinhCan`, and `Character` fixes.

---

## Files

*Planned code, native, and test files:*

- `native/fight_core/src/effect_runner.hpp` (modify — value-copy `ArtDef` in `V_FIRE_ART` L2144-2153)
- `native/fight_core/src/pack_common.hpp` (modify — reject `every <= 0.0` for `V_LAST_ACT_WINDOW` L1968)
- `native/fight_core/src/fight_engine.hpp` (modify — defensive `window_every <= 0` guard L2514-2524, per-art stance `suppress` refresh L2536-2542, swap-persistent talisman usage tally L526-529)
- `native/fight_core/src/types.hpp` (modify if needed — swap-persistent talisman usage accumulator on `Side`)
- `native/fight_core/src/fight_core.cpp` (modify — merge pre-swap talisman counts in `side_talisman_usages()` L436-459)
- `native/fight_core/c_api/fight_c_internal.hpp` (modify — merge pre-swap talisman counts in `side_talisman_usages()` L180-206)
- `native/fight_core/wasm/fight_wasm_api.cpp` (modify — preserve `guards`/`movements`/`steps`/`empower`, `null -> -1.0` durations, and `counters` at L438-455, 485-488, 730-732)
- `src/gameplay/combat/ranking/rating_ladder.gd` (modify — copy all 6 missing `FighterProfile` fields in `_clone_rung_profile()` L116-184)
- `src/gameplay/combat/fight/fighter_profile_loader.gd` (modify — accept `formation_standing` and `base_lifespan` at L84-88)
- `src/gameplay/combat/fight/fight_log_row.gd` (modify — add `Kind.FEED` branch in `to_array()` L28-79)
- `src/gameplay/combat/fight/combat_constants.gd` (modify — add `avoid_budget` to `REQUIRED_K` L23-34 and safe `.get()` L288)
- `src/gameplay/combat/fight/build_file_compiler.gd` (modify — bounds-guard `_max_art_slots()` L588-590)
- `bin/windows/libfight_core*.dll`, `bin/windows/fight_core_py.dll`, and WASM output artifacts (rebuilt binaries)
- `tests/unit/combat/fight_core_bugfixes_test.gd` (modify or new `tests/unit/combat/fight_core_remediation_test.gd` — UAF re-entrancy, `every <= 0`, stance `suppress`, pre-swap talisman usage, `Kind.FEED`, `avoid_budget`, `_max_art_slots`, `FighterProfileLoader`)
- `tests/unit/ranking/rating_ladder_clone_parity_test.gd` (new — 6-field `_clone_rung_profile()` parity vs `NativeLadder`)

---

## QA Test Cases

*Automated test specs (Logic):*

- **AC-1**: `V_FIRE_ART` UAF re-entrancy, `V_LAST_ACT_WINDOW` `every <= 0`, stance `suppress` refresh, and pre-swap talisman counts
  - Given: Custom `FighterProfile` fixtures containing (a) an art fired via `V_FIRE_ART` whose on-hit/ward/shield callback triggers `V_SWAP_LOADOUT` or `V_COPY_FOE_ART` resizing `live_arts`, (b) a `last_act_window` effect with `every = 0.0` and `every = -1.0`, (c) a fighter with two arts where art 0 switches stance via `V_STATE` to a stance suppressing art 1, and (d) a fighter firing a talisman before triggering `V_SWAP_LOADOUT`.
  - When: Packing and executing each fight through `FightBackend.run(...)` (and Python C ABI where applicable).
  - Then: (a) completes cleanly with valid `art` element/status/debuff application and zero crash/UB (verified under debug `at_checked` and ASan/UBSan if available); (b) fails pack validation cleanly without hanging; (c) art 1 is suppressed in the same tick under the new stance; and (d) `FightResult` reports the pre-swap talisman usage count.
  - Edge cases: `every = 0.0001` rounding to `ms(every) == 0` is also rejected; multi-swap talisman counts accumulate without double-counting on `Side::reset()`.
- **AC-2**: `RatingLadder` 6-field clone parity, `FighterProfileLoader`, `FightLogRow.Kind.FEED`, `CombatConstants.avoid_budget`, and `_max_art_slots()`
  - Given: A `FighterProfile` populating all 6 fields (`alt_arts`, `max_art_slots`, `tags`, `life`, `formation_standing`, `base_lifespan`); a sim build dict with `formation_standing` and `base_lifespan`; a `FightLogRow` with `kind = Kind.FEED`; a `CombatConstants` JSON dict missing `avoid_budget`; and a `BuildFileCompiler` fixture with empty `slots_by_realm`.
  - When: Scaling via `RatingLadder._clone_rung_profile()` vs `NativeLadder`, loading via `FighterProfileLoader.from_sim_build()`, calling `FightLogRow.to_array()`, loading `CombatConstants`, and calling `_max_art_slots()`.
  - Then: All 6 fields match identically between GDScript and `NativeLadder`; `from_sim_build()` loads `formation_standing` and `base_lifespan` with zero errors; `FightLogRow(Kind.FEED).to_array()` emits `["feed", t_ms, side, art_id, ...]`; missing `avoid_budget` records a validation error instead of crashing; and `_max_art_slots()` returns safely with zero OOB error.
  - Edge cases: `tags` / `life` mutations on a cloned rung do not alias the base profile.
- **AC-3**: WASM resolved-build normalizer & cross-target parity gates
  - Given: A resolved sim-build JSON containing art `guards`, `movements`, `steps`, `empower`, a `counters` array, and a permanent (`null`) stack duration, plus the full repository parity fixture suite.
  - When: Running `verify_wasm.cjs` (with a new assertion for those fields), `tools/design/combat_sim/test_engine.py`, `parity_export.py --check --quick`, `export_combat_library.py --check`, `fight.py --selftest`, and GdUnit4 `tests/parity/`.
  - Then: WASM preserves all art arrays, `counters`, and `-1.0` permanent duration; every Python, WASM, and Godot parity suite passes with `0` diffs against `tests/parity/expected/*.json`.
  - Edge cases: Absent optional arrays default cleanly to empty arrays without crashing.

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Automated GdUnit4 suites: `python -I tools/run-tests-balanced.py tests/unit/combat tests/unit/ranking tests/parity` (exit code `0`, `0` failures, `0` orphans)
- Python & WASM parity gates:
  - `python -I tools/design/combat_sim/test_engine.py`
  - `python -I tools/design/combat_sim/parity_export.py --check --quick`
  - `python -I tools/design/combat_sim/export_combat_library.py --check`
  - `python -I tools/design/combat_sim/fight.py --selftest`
  - `node native/fight_core/wasm/verify_wasm.cjs`
- DLL import hygiene check confirming `0` MinGW runtime DLL imports on rebuilt `libfight_core*.dll` and `fight_core_py.dll`

**Status**: [x] C++ native suite, DLL checks, Python/WASM parity (`49/49` `same`) & Story 010 GdUnit4 gate passed (2026-12-04; see `production/qa/code-review-remediation-gate.md`)

---

## Dependencies

- Depends on: None
- Unlocks: Clean C++17 combat baseline for future combat/ranking ADR-compliance stories
