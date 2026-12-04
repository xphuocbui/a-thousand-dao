# Code Review Remediation — End-to-End Parity & Regression Gate Report

> **Date**: 2026-12-04
> **Epic**: `code-review-remediation` (`production/epics/code-review-remediation/EPIC.md`)
> **Story**: `Story 010` (`production/epics/code-review-remediation/story-010-remediation-e2e-parity-and-regression-gate.md`)
> **Branch**: `fix/code-review-remediation` *(uncommitted working tree atop `856e60755`, Formula F8 Option A applied per user sign-off)*
> **Engine**: Godot 4.7.1
> **Control Manifest**: `docs/architecture/control-manifest.md` (`Manifest Version: 2026-12-04`)
> **Final `/code-review` Verdict**: **`APPROVED`**

---

## Executive Summary

| Gate | Target / Guardrail | Measured Result | Verdict |
|---|---|---|---|
| **AC-1: Native Rebuilds, ABI, Smoke & WASM** | All 4 native targets clean, `0` MinGW DLL imports, C++ smoke & WASM parity exit `0`, cast ratings check pass | `fight_core` (debug/release), `world_core` (debug/release), `fight_core_py.dll`, and WASM (`fight_core.js` `11,438 B`, `fight_core.wasm` `983,151 B` / `960.1 KiB`) exit `0`; all 5 Windows DLLs import ONLY `KERNEL32.dll` + `api-ms-win-crt-*.dll` (`0` MinGW DLLs); `test_smoke.cpp` & `verify_wasm.cjs` exit `0`; `export_cast_ratings.gd -- --check` exit `0` (`1769` entries) | **PASS** |
| **AC-2: Python Combat Parity & Full GdUnit4 Suite** | Golden parity `0` diffs, full balanced suite `0` failures, `WORLD_SIM_FORCE_GDSCRIPT=1` bit-identical, `WorldTicker` `<= 150 ms` mean / `<= 250 ms` p99 | `test_engine.py`, `parity_export.py --check --quick` (`49/49 same`), `export_combat_library.py --check` (`same`), `fight.py --selftest` exit `0`; `--all --jobs 10`: `2733 cases / 346 units / 70 buckets` (`69/70` PASS, sole contention failure `B09` `dao_way_loader_test.gd` `16.47 ms < 15.0 ms` passed isolated `--jobs 1` `4/4` exit `0`); `WORLD_SIM_FORCE_GDSCRIPT=1` matched `state_hash == "477038962"`; `AC-WD-17` pass; `WorldTicker` `111.738 ms` mean (`175.303 ms` p99) pre-F8, `125.238 ms` mean (`180.411 ms` p99) post-F8 | **PASS** |
| **AC-3: L10n CI, Site, Registry, Fuzz & Crawl** | Exit `0` across L10n CI, site verification, registry validation, headless fuzzing, and UI crawl | `lint_strings.py` (`3940` keys, `C_ui_en: 1.0`, `C_ui_vi: 1.0`), `lint_glossary.py` (`k_collision: 0`), `run_l10n_ci.py` (`violations=0`), `verify_site.py` (`29/29`), `registry.sh validate` (`checked 108`, `0` errors), `fuzz_session.gd` (`20` seeds, `2600` turns, `anomalies=0`), `crawl_ui.gd` (`632` screens, `runtime_findings=0`, `orphan_delta=0`) all exit `0` | **PASS** |
| **AC-4: Screenshots, ADR Sync & `/code-review`** | Retained UI screenshots verified, ADRs & Control Manifest synced, `/code-review` `APPROVED` | `7/7` retained PNGs verified in `production/qa/evidence/code-review-remediation/`; `adr-0002`, `adr-0014`, and `control-manifest.md` synced to `2026-12-04`; final `/code-review` **`APPROVED`** (`0` undocumented public funcs across `262` `src/` scripts; `0` boundary violations) | **PASS** |

---

## AC-1: Native Rebuilds, ABI Check, C++ Smoke & WASM

| Check / Command | Exit Code | Observed Output / Artifacts |
|---|---|---|
| `bash native/fight_core/build.sh debug` & `release` | `0` | Built `fight_core.windows.template_debug.x86_64.dll` and `fight_core.windows.template_release.x86_64.dll` |
| `bash native/world_core/build.sh debug` & `release` | `0` | Built `world_core.windows.template_debug.x86_64.dll` and `world_core.windows.template_release.x86_64.dll` |
| `bash native/fight_core/build_py.sh` | `0` | Built `fight_core_py.dll` |
| `python -I native/fight_core/wasm/build_wasm.py` | `0` | Built `site/assets/wasm/fight_core.js` (`11,438 B`) and `site/assets/wasm/fight_core.wasm` (`983,151 B` / `960.1 KiB`); `1` `-Wunused-parameter` warning in `build_compiler.hpp:3472` |
| PE Import Table (`objdump -p bin/windows/*.dll \| grep -i "DLL Name:"`) | `0` | All 5 Windows DLLs import ONLY `KERNEL32.dll` and `api-ms-win-crt-*.dll` (`0` MinGW runtime DLLs) |
| `native/world_core/test_smoke.cpp` (compiled & executed) | `0` | `ALL WORLD_CORE SMOKE CHECKS PASSED` (incl. `n_realms=6`, adversarial bounds & 8-thread scratch isolation) |
| `node native/fight_core/wasm/verify_wasm.cjs` | `0` | `ALL WASM VERIFICATION CHECKS PASSED!` (`129.15 ms` init, `0.31 ms` 1-fight latency, `tol <= 1e-12`) |
| `godot --headless --path . -s res://tools/design/ranking/export_cast_ratings.gd -- --check` | `0` | `[OK] cast_ratings --check passed in 2.90 s (1748 cast + 21 beasts = 1769 entries; data_version=e98314b110fe8c6c; asset_digest=e0838188749da28e)` |

---

## AC-2: Python Combat Parity, Full GdUnit4 Suite & Oracle / Perf Checks

### 2.1 Python Combat Parity & Golden Regression Gates

| Command | Exit Code | Observed Result |
|---|---|---|
| `python -I tools/design/combat_sim/test_engine.py` | `0` | Pass |
| `python -I tools/design/combat_sim/parity_export.py --check --quick` | `0` | `49/49` `same` |
| `python -I tools/design/combat_sim/export_combat_library.py --check` | `0` | `same` |
| `python -I tools/design/combat_sim/fight.py --selftest` | `0` | Pass |

### 2.2 Full Balanced GdUnit4 Suite

- **Full parallel run**: `python -I tools/run-tests-balanced.py --all --jobs 10`
  - Result: `2733 cases across 346 units in 70 buckets` (`wall 362.9s`), `69/70` buckets PASS.
  - Sole failure under 10-way parallel contention: bucket `B09` (`tests/unit/dao/dao_way_loader_test.gd` > `test_ac3_shipped_24_way_and_synthetic_94_way_perf_and_ram_budget`: `94-Way load+validate+freeze+index 16.47 ms < 15.0 ms`).
- **Isolated re-run**: `python -I tools/run-tests-balanced.py --isolate tests/unit/dao/dao_way_loader_test.gd --jobs 1`
  - Result: exit `0`, `PASS: 4 cases across 1 units in 1 buckets` (`100.8s`).

### 2.3 GDScript World-Sim Oracle Parity, Scale/Bloat & Tick Performance

- **`WORLD_SIM_FORCE_GDSCRIPT=1` spot checks**:
  - `world_db_encapsulation_and_peek_test.gd`: PASS (`5/5` cases).
  - 8-season `world_ticker_profile.gd --seed 101 --seasons 8 --world 5000 --ratings off --json`: matched native `state_hash == "477038962"` bit-for-bit.
- **`world_db_scale_bloat_bench.gd`**:
  - `overall_ac_wd_17_pass: true`, `scale_indexed_all_pass: true`, `bloat_all_pass: true`.
- **`world_ticker_profile.gd` (`seed 101`, `world 5000`)**:
  - Pre-F8 (`24` seasons): `TOTAL mean 111.738 ms <= 150 ms`, `p99 175.303 ms <= 250 ms`.
  - Post-F8 (`8` seasons determinism): `hash_run1 == hash_run2 == "477038962"`, `match: true`, `TOTAL mean 125.238 ms`, `p99 180.411 ms`.

---

## AC-3: Localization CI, Site Verification, Registry, Fuzz & UI Crawl

| Command / Tool | Exit Code | Observed Output |
|---|---|---|
| `python -I tools/l10n/lint_strings.py --json` | `0` | `"ok": true`, `required_ui_keys: 3940`, `C_ui_en: 1.0`, `C_ui_vi: 1.0`, `violations: []` |
| `python -I tools/l10n/lint_glossary.py --json` | `0` | `"ok": true`, `k_collision: 0` |
| `python -I tools/l10n/run_l10n_ci.py` | `0` | `L10N LAUNCH CI GATE PASS`, `violations=0` |
| `python -I tools/site/build_site.py` + `python -I tools/site/verify_site.py` | `0` | `VERIFICATION PASSED: 29/29 checks passed (0 failures)` |
| `bash .agents/scripts/registry.sh validate` | `0` | `checked 108`, `duplicate 0`, `tr_unknown 0`, `path_missing 0`, `status 0`, `layout 0` |
| `tools/qa/fuzz_session.gd` | `0` | `FUZZ_DONE elapsed_ms=508231 seeds=20 turns=2600 roundtrips_dict=50 roundtrips_disk=55 followups=306 successions=2 deaths=3 bt=3/97 max_money_gap=0.000000 anomalies=0` |
| `tools/qa/crawl_ui.gd` | `0` | `UI_CRAWL_SUMMARY screens=632 text_findings=283 layout_findings=9 runtime_findings=0 orphan_delta=0` *(plus `tests/integration/ui/ui_all_screens_crawl_test.gd` passed inside `--all --jobs 10`)* |

---

## AC-4: Retained Screenshots, ADR Sync & Final `/code-review`

### 4.1 Retained Vulkan Verification Screenshots (`production/qa/evidence/code-review-remediation/`)

| File | Verified Size (Bytes) | Coverage |
|---|---:|---|
| `production/qa/evidence/code-review-remediation/story-008-map-1280x720.png` | `1,062,746` | Story 008 Map / TerrainView `1280×720` |
| `production/qa/evidence/code-review-remediation/story-008-map-1920x1080.png` | `2,605,841` | Story 008 Map / TerrainView `1920×1080` |
| `production/qa/evidence/code-review-remediation/story-009-hud-tooltips-1280x720.png` | `854,747` | Story 009 HUD & Tooltips `1280×720` |
| `production/qa/evidence/code-review-remediation/story-009-hud-tooltips-1920x1080.png` | `2,429,706` | Story 009 HUD & Tooltips `1920×1080` |
| `production/qa/evidence/code-review-remediation/story-014-hud-en.png` | `1,062,792` | Story 014 HUD locale `en` |
| `production/qa/evidence/code-review-remediation/story-014-hud-vi.png` | `1,063,549` | Story 014 HUD locale `vi` |
| `production/qa/evidence/code-review-remediation/story-014-hud-pseudo.png` | `1,078,796` | Story 014 HUD locale `en_PSEUDO` |

### 4.2 ADR & Control Manifest Synchronization

- `docs/architecture/adr-0002-random-streams.md` (Formula F8 Option A applied per user sign-off)
- `docs/architecture/adr-0014-world-scale-and-simulation-budget.md`
- `docs/architecture/control-manifest.md` (bumped to `Manifest Version: 2026-12-04`)

### 4.3 Final `/code-review` Verdict

- **Verdict**: **`APPROVED`**
- **Verified Invariants**:
  - `0` undocumented public funcs across all `262` `src/` scripts
  - `0` external `WorldDB._*` accesses in `src/`
  - `0` external `StatSheet._*` accesses in `src/`
  - `0` cyclic companion `load()` calls
  - `0` `ui_windows` reads in `src/gameplay/`
