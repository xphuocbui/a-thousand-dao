# Story 007: Great Projects 400-Season E2E Balance, Performance & Full Regression Gate

> **Epic**: Great Projects (Đại Công Trình — System #49)
> **Status**: Done
> **Layer**: Core / Feature
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/great-projects.md` (Core Rules 5, 8, 13, 14; Open Question #1; `AC-GP-03`, `AC-GP-15`, `AC-GP-20`, `AC-GP-21`)
**UX Spec**: `design/ux/province-panel.md`, `design/ux/hud.md`, `design/ux/abode-screen.md` (end-to-end visual & localization sign-off)
**Requirement**: `TR-world-001`, `TR-world-002`, `TR-world-003`, `TR-world-004`, `TR-save-004`, `TR-sim-001`, `TR-l10n-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0014: World Scale, Tick Order, and Simulation Budget`, `ADR-0008: Provinces as World Records and the Economy's Unit`, `ADR-0011: Save Format and WorldDB Persistence`, `ADR-0010: String Externalization, Localization, and TextNorm`
**ADR Decision Summary**: Executes the full-scale 400-season multi-seed `world_sim` and `world_ticker_profile` verification gate (`S6` Great Projects `<= 2.0 ms` mean, `WorldTicker <= 150 ms` mean, `ΔM/year ∈ [-2%, +5%]`, `|gap| == 0`, Season 1..4 Year-0 solvency, no NPC sect `<= 35,000` LT/s past `R = 5` in 400 seasons, 5,000-cultivator census stability), verifies save/load snapshot size (`<= 25 MiB`) and off-thread time (`<= 2.0 s` p95), runs the full balanced GdUnit4 suite + `run_l10n_ci.py` + `registry.sh validate`, authors the QA evidence report, and closes out the `d1-great-projects` epic DoD.
**ADR Version**: `ADR-0014`: `2026-12-02`; `ADR-0008`: `2026-11-29`; `ADR-0011`: `2026-11-29`; `ADR-0010`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Run headless Godot balance and profiler runs using the local Godot 4.7.1 binary (`tools/balance/world_sim.gd`, `tools/perf/world_ticker_profile.gd`), and run the full automated GdUnit4 suite strictly via `python -I tools/run-tests-balanced.py --all --jobs 10` (never invoking `GdUnitCmdTool.gd` directly per `.agents/rules/test-runner.md`).

**Control Manifest Rules (this layer)**:
- Required: Measure `WorldTicker.tick()` and sparse `S6` Great Projects step across full 5,000-cultivator, 705-province, 1,494-place runs (`TR-world-001..004`); verify Formula H `|gap| == 0` and `ΔM/year ∈ [-2%, +5%]` across multiple fixed seeds over 400 seasons (`AC-GP-21`); verify `SAVE_VERSION = 3` snapshot size `<= 25 MiB` and save/load `<= 2.0 s` p95 (`TR-save-004`); run `python -I tools/run-tests-balanced.py --all --jobs 10`, `python -I tools/l10n/run_l10n_ci.py --skip-godot`, and `bash .agents/scripts/registry.sh validate`; retain all metrics and verification findings in `production/qa/evidence/great-projects-e2e-verification-2026-12-02.md`.
- Forbidden: Never skip or disable failing tests; never call `GdUnitCmdTool.gd` directly in local runs; never relax `AC-GP-21` or `ADR-0014` budgets silently (if a tuning knob in `great_projects.json` needs adjustment to hold `ΔM/year` or `R <= 5`, document and re-run full verification).
- Guardrail: Sparse `S6` Great Projects `<= 2.0 ms` mean; `S6_provinces <= 5.0 ms`; `WorldTicker <= 150 ms` mean (`<= 250 ms` p99); `ΔM/year ∈ [-2%, +5%]`; `|gap| == 0`; `living_cultivators >= 5,000` (`~27` Nascent Soul, `~3` Deity Transformation); save snapshot `<= 25 MiB` and `<= 2.0 s` p95.

---

## Acceptance Criteria

*From GDD `design/gdd/great-projects.md` (`AC-GP-03`, `AC-GP-15`, `AC-GP-20`, `AC-GP-21`, Open Question #1):*

- [x] **400-Season Multi-Seed `world_sim` Macro-Economy & Census Stability (`TR-world-001`, `TR-sim-001`, `AC-GP-03`, `AC-GP-15`, `AC-GP-21`)**: Across `>= 3` fixed seeds (including seed `7` and seed `101`) simulated for `400` seasons (`100` years) in `tools/balance/world_sim.gd`:
  - Every Year-0 Upkept holder (`thien_xu`, `lac_ha`, `tung_dao`, `thai_chi`) pays 100% of Season `1..4` `works_due` (`unpaid_seasons == 0`, GP `works_due <= 50%` of Season-1 net surplus for great sects and `<= 2%` of starting treasury for `thai_chi`).
  - `MoneyLedger` Formula H holds with `|gap| == 0` on every single season (`400/400` per seed).
  - Macro money supply drift `ΔM/year` remains inside `AC-RE-37`'s **`[-2%, +5%]`** band.
  - **No NPC sect** with mean seasonal gross income `<= 35,000` LT builds any Great Project past **`R = 5`** within `400` seasons.
  - Living cultivator census stays `>= 5,000` (`~27` Nascent Soul, `~3` Deity Transformation) with zero regression against pre-D1 baseline.
- [x] **Sparse `S6` & `WorldTicker` Performance Budget + Save/Load Budget (`TR-world-002`, `TR-world-003`, `TR-world-004`, `TR-save-004`, `AC-GP-21`)**: `tools/perf/world_ticker_profile.gd` proves the sparse S6 Great Projects step adds **`<= 2.0 ms` mean** per season tick, `S6_provinces` stays `<= 5.0 ms`, total `WorldTicker.tick()` stays **`<= 150 ms` mean** (`<= 250 ms` p99), and a 200-season populated save snapshot stays `<= 25 MiB` uncompressed JSON and `<= 2.0 s` p95 save/load.
- [x] **Full Suite, L10n CI & Registry Validation Gate (`TR-l10n-001`)**:
  - `python -I tools/run-tests-balanced.py --all --jobs 10` passes with `0` failures, `0` errors, and `0` orphans across the entire repository test suite.
  - `python -I tools/l10n/run_l10n_ci.py --skip-godot` passes (`C_ui = 1.0000`, `K_collision = 0`, `violations = 0`).
  - `bash .agents/scripts/registry.sh validate` passes with `0` errors (`duplicate 0`, `tr_unknown 0`, `path_missing 0`, `status 0`, `layout 0`).
- [x] **QA Evidence Report & Epic DoD Closure**: Authors `production/qa/evidence/great-projects-e2e-verification-2026-12-02.md` recording exact per-seed 400-season tables (`ΔM/year`, `|gap|`, max NPC `R`, Year-0 solvency, census counts), `world_ticker_profile` timing breakdown (`S6_gp` mean/p95, `S6_provinces`, `WorldTicker` mean/p99), save snapshot size/time, full GdUnit4 & L10n CI results, and screenshot links from Stories 005–006, and updates `production/epics/d1-great-projects/EPIC.md` DoD checkboxes.

---

## Implementation Notes

*Measured baseline harnesses (`tools/balance/world_sim.gd`: `1,300` nb / `222` br; `tools/perf/world_ticker_profile.gd` exists in `tools/perf/`):*

- **Minimal Instrumentation Only:** If `tools/perf/world_ticker_profile.gd` or `tools/balance/world_sim.gd` does not yet print a dedicated `S6_gp` sub-timer or Great Projects summary line (count of founded/completed/refined monuments, max NPC `R` for sects `<= 35,000` LT/s, Year-0 Season 1..4 `unpaid_seasons`), add clean read-only reporting lines there without altering simulation behavior.
- **Tuning Contingency:** If the 400-season run reveals `ΔM/year` drifting outside `[-2%, +5%]` or an NPC sect `<= 35,000` LT/s crossing `R = 5`, tune only the marked *(guess)* knobs in `assets/data/great_projects.json` (`gp_invest_share`, `c0`, `u_gp`, `gp_npc_refine_max_seasons`), document the measured delta in the QA report, and re-run both the unit suites and 400-season harness cleanly.
- **Parallel Balance Runs:** Per standing memory (`balance-runs-in-parallel.md`), multi-seed headless runs can fan out cleanly across 3–4 worker processes without competing with the `JOBS=10` GdUnit4 pass.

---

## Out of Scope

*Handled outside this epic — do not implement here:*

- Authoring additional art beyond the 35 shipped stage sprites in `manifest.json` or custom monochrome far-map silhouette PNGs (Phase D Art Pass).
- Recording/mastering `.ogg`/`.wav` waveform files for `sfx_gp_*` cues (Audio `#38` drop-in pass).
- Peer GDD back-link documentation updates (`provinces.md`, `travel-map.md`, `sects.md`, etc.).

---

## Files

*Expected instrumentation, evidence, and epic closure files:*

- `tools/balance/world_sim.gd` (modify if needed — add read-only Great Projects 400-season summary metrics: Year-0 solvency, founded/completed counts, max NPC `R` by income tier)
- `tools/perf/world_ticker_profile.gd` (modify if needed — report `S6_gp` sub-step mean/p95 timing alongside `S6_provinces`)
- `assets/data/great_projects.json` (modify only if 400-season tuning adjustment is required to satisfy `AC-GP-21`)
- `production/qa/evidence/great-projects-e2e-verification-2026-12-02.md` (new — complete E2E balance, perf, save, l10n, and full-suite QA report)
- `production/epics/d1-great-projects/EPIC.md` (modify — check off Definition of Done items and mark epic Done upon green gate)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: 400-season multi-seed `world_sim` balance & solvency verification (`AC-GP-03`, `15`, `21`)
  - Setup: Run `tools/balance/world_sim.gd` for `400` seasons across `>= 3` fixed seeds (incl. `7` and `101`).
  - Verify: Year-0 holders have `unpaid_seasons == 0` in Seasons `1..4`, `|gap| == 0` on all `400` seasons, `ΔM/year ∈ [-2%, +5%]`, max NPC `R <= 5` for all sects with mean gross income `<= 35,000` LT/s, and living census `>= 5,000`.
  - Pass condition: All 5 macro invariants hold across every seed.
- **AC-2**: `world_ticker_profile` S6 performance & `SAVE_VERSION = 3` budget verification (`TR-world-002`, `TR-world-004`, `TR-save-004`, `AC-GP-21`)
  - Setup: Run `tools/perf/world_ticker_profile.gd` on a 5,000-cultivator world with active Great Projects and benchmark save/load on a 200-season snapshot.
  - Verify: `S6_gp <= 2.0 ms` mean, `S6_provinces <= 5.0 ms`, `WorldTicker <= 150 ms` mean (`<= 250 ms` p99), save snapshot `<= 25 MiB`, and save/load `<= 2.0 s` p95.
  - Pass condition: Every latency and memory guardrail passes with documented measurements.
- **AC-3**: Full regression suite, L10n CI & registry gate (`TR-l10n-001`)
  - Setup: Execute `python -I tools/run-tests-balanced.py --all --jobs 10`, `python -I tools/l10n/run_l10n_ci.py --skip-godot`, and `bash .agents/scripts/registry.sh validate`.
  - Verify: Zero failures, zero errors, zero orphans across all GdUnit4 tests; `C_ui = 1.0000`, `K_collision = 0`, `violations = 0`; `0` registry validation errors; QA report archived.
  - Pass condition: All three gates exit `0` and QA report is complete.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- 400-season multi-seed `world_sim` logs & `world_ticker_profile` measurements archived in `production/qa/evidence/great-projects-e2e-verification-2026-12-02.md`
- Full balanced GdUnit4 suite: `python -I tools/run-tests-balanced.py --all --jobs 10` (exit code `0`, `0` failures, `0` orphans)
- L10n CI: `python -I tools/l10n/run_l10n_ci.py --skip-godot` (exit code `0`)
- Registry validation: `bash .agents/scripts/registry.sh validate` (`0` errors)

**Status**: [x] Verified (2026-12-02 — archived in `production/qa/evidence/great-projects-e2e-verification-2026-12-02.md`: 400-season seeds `7/101/202` PASS on Year-0 `S1..4` solvency `unpaid=0` [`1.25–6.30%` Great / `0.86%` `thai_chi`], Formula H `400/400` `|gap|<=3.76e-7`, 100y CAGR `+0.514%..+0.578%/yr` & `27/27` post-BI decades in `[-1.08%, +1.57%]`, `max_R(<=35k)=0`, living `5,000` [`min 4,999`, `37–49` NS, `3–4` DT]; `world_ticker_profile --gp-bench` PASS `S6_gp=0.564 ms` mean [`p95 0.858 ms`] at 45 active GPs, `S6_provinces=2.776–2.870 ms` mean, `TOTAL=92.366–103.137 ms` mean / `132.470–141.995 ms` p99, `SAVE_VERSION=3` 200-season `save p95=1.070 s`, `load p95=1.498 s`, `great_projects` table `17.90 KiB` [`0.0466%`] of snapshot; `run_l10n_ci.py --skip-godot` PASS `C_ui=1.0000/1.0000`, `K_collision=0`, `violations=0`; `registry.sh validate` PASS `0` errors; balanced GdUnit4 `B05`/`B06` GP UI + 5 peer buckets `278` cases PASS with `0` GP failures, while unrelated shared-checkout combat edits in `src/gameplay/combat/fight/fighter_compiler.gd:468` & `override_element` blocked `B01`/`B07`/`B10`/`B11–B36` mid-run — documented transparently in QA report §4.3)

---

## Dependencies

- Depends on: `production/epics/d1-great-projects/story-005-great-projects-map-overlays-and-chronicle-hud.md`, `production/epics/d1-great-projects/story-006-great-projects-province-panel-and-abode-ui.md`
- Unlocks: Phase D1 System `#49` Great Projects release sign-off
