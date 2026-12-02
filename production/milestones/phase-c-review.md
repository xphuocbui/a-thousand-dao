# Milestone Review: Phase C (M1–M3)

## Input Inventory

| Input | Path / Glob | Status | Notes |
|---|---|---|---|
| Milestone Definitions | `production/milestones/` | **ABSENT** | Directory did not exist prior to this review; reviewed against `production/plans/phase-c-milestones.md` (`FOUND`), `production/epics/index.md` (`FOUND`), `production/sprints/sprint-001.md` (`FOUND`), and `production/sprint-status.yaml` (`FOUND`) |
| Sprint Reports | `production/sprints/` | **FOUND** | 1 file: `production/sprints/sprint-001.md` (8/8 Done; `production/sprint-status.yaml` present) |
| Epics & Stories | `production/epics/**/story-*.md` | **FOUND** | 11 Phase C epics (`M1–M3`), 69 in-repo stories (`0` blocked) |
| Bug Reports | `production/qa/bugs/` | **FOUND** | 2 files from `2026-11-23` (`2026-11-23-session-test-shutdown-crash.md`, `2026-11-23-season-end-waits-for-ratings.md`) |
| Risk Register | `production/risk-register/` | **ABSENT** | Directory does not exist; risks assessed directly from gate checks, bug reports, and current repo state |
| Source, Tests & QA Evidence | `src/`, `tests/`, `production/qa/evidence/` | **FOUND** | Active code, GdUnit4 + Python suites, release-export benchmarks, and post-M3 balance report |

---

## Overview

- **Target Date**: Phase C M1–M3 Alpha Closeout (`sprint-001.md` window `2026-12-01` to `2026-12-14`)
- **Current Date**: `2026-12-02`
- **Days Remaining**: `12` (against `sprint-001.md` end date; user waived subsequent sprint planning on `2026-12-02`)
- **Sprints Completed**: `1/1` (`sprint-001.md` `8/8` Complete; user opted out of further sprint planning in favor of epic/story tracking)
- **Reviewed Baseline**: `C:\Users\xphuo\IdeaProjects\my-game` (`main` @ `f9cbf9aac`)

---

## Feature Completeness

**Summary**: **10/11 Phase C epics Complete** (`69/69` in-repo M1–M3 stories Done: **M1 35/35**, **M2 24/24**, **M3 in-repo 10/10**); **0 Partially Complete**; **0 Blocked** (`0` blocked stories across `production/epics/**/story-*.md` and `production/sprint-status.yaml`); **1 Not Started** (`m3-audio-integration` `#38` Audio — Ready, decoupled external handoff awaiting user track verdicts in `prototypes/audio/review/`).

### Fully Complete

| Feature / Epic | Acceptance Criteria | Test Status |
|---|---|---|
| `m1-artifact-refining` (`#16` Artifact Refining) | 8/8 stories Done (`20/20` GDD ACs covered) | Passing in GdUnit4 (`2,337/2,337` at `fe77e1310`; targeted + full `--all` running on `f9cbf9aac`) |
| `m1-talismans` (`#18` Talismans) | 8/8 stories Done (`19/19` GDD ACs covered) | Passing in GdUnit4 (`2,337/2,337` at `fe77e1310`) |
| `m1-spirit-beasts` (`#19` Spirit Beasts & Spirit Insects) | 9/9 stories Done (`28/28` GDD ACs covered) | Passing in GdUnit4 + Python parity |
| `m1-market-economy` (`#20` Market & `#43` A3 Sinks) | 10/10 stories Done (`30/30` GDD ACs covered; `AC-RE-37` calibrated) | Passing in GdUnit4 + `world_sim.gd` |
| `m2-npc-builds` (`#24` NPC Build Generation) | 6/6 stories Done (`1,769/1,769` `cast_ratings.json` hits) | Passing in GdUnit4 + census gates |
| `m2-progression-edges` (`#11` Progression Edges) | 6/6 stories Done (`PE-B01..07`) | Passing in GdUnit4 |
| `m2-achievements` (`#32` Achievements) | 5/5 stories Done (`AC-B01..09`) | Passing in GdUnit4 + UI screenshots |
| `m2-guidance-and-dao-do` (`#35` Guidance & `#10` Đạo Đồ) | 7/7 stories Done (`GL-B01..09`) | Passing in GdUnit4 + UI screenshots |
| `m3-localization` (`#34` Localization & Hán-Việt Glossary) | 6/6 stories Done (`vi`/`en` 100% coverage) | Passing in `tools/l10n/run_l10n_ci.py` + GdUnit4 + release `.pck` boot |
| `m3-the-way-alpha` (`#39` The Way — 12 Flagship Ways) | 4/4 stories Done (`ADR-0016` ratified `2026-12-02`) | Passing in GdUnit4 + `lint_strings.py` + UI screenshots |

### Partially Complete

| Feature | % Done | Remaining Work | Risk to Milestone |
|---|---:|---|---|
| *(None — 0 partially complete epics)* | — | — | — |

### Blocked

| Feature | Blocked Stories | Blocker | Next Action / Owner |
|---|---:|---|---|
| *(None — `0` blocked stories across `production/epics/**/story-*.md` and `production/sprint-status.yaml`)* | 0 | — | — |

### Not Started

| Feature | Priority | Can Cut? | Impact of Cutting |
|---|---|---|---|
| `m3-audio-integration` (`#38` Audio Integration — Ready, decoupled external handoff awaiting user track verdicts in `prototypes/audio/review/`) | Should Have *(decoupled M3b)* | Yes (deferrable to M3b / post-Alpha) | Game runs cleanly muted/headless with zero missing-bus errors; audio track drop-in (`story-004`) remains deferred until user verdicts settle in `prototypes/audio/review/`. *(Note: `production/epics/index.md` lists epic as Ready external handoff; `m3-audio-integration/EPIC.md` tracks bus/routing/settings wiring `story-001..003` Done and final drop-in `story-004` Ready.)* |

---

## Quality Metrics

- **Open S1 Bugs**: `0` — None
- **Open S2 Bugs**: `1` — [`production/qa/bugs/2026-11-23-session-test-shutdown-crash.md`](../qa/bugs/2026-11-23-session-test-shutdown-crash.md) (missing `NOTIFICATION_PREDELETE` guard in `GameSession` when dropped without calling `shutdown()`; test-side fix landed, engine-side guard remains open). *Closed `2026-12-02`:* `2026-11-23-season-end-waits-for-ratings.md` (resolved/superseded by `ADR-0015` `fight_core` + `ADR-0014` `world_core`).
- **Open S3 Bugs**: `0`
- **Test Coverage**: `2,337/2,337` GdUnit4 green at `fe77e1310` (`224.5 s`); `260+` targeted green on `f9cbf9aac`; full `/smoke-check` (`GdUnit4 --all`) currently running on `f9cbf9aac`.
- **Performance**: Within budget on Release export (`main` @ `f9cbf9aac`, Windows `TenThousandDaos.console.exe`):
  - **Worldgen (5k)**: `3.28 s` (`<= 30 s` budget — **PASS**)
  - **`WorldTicker.tick()` (`ratings=on`, 24s, 5k)**: `66.18 ms` mean / `187.35 ms` p99 (`<= 150 ms` mean / `<= 250 ms` p99 — **PASS**)
  - **`WorldTicker.tick()` (`ratings=off`, 24s, 5k)**: `106.66 ms` mean / `236.05 ms` p99 (`<= 150 ms` mean / `<= 250 ms` p99 — **PASS**)
  - **400-Season Century (`editor_debug`, `ratings=on`)**: `31.59 s` (`<= 60 s` — **PASS**)
  - **5k Save File Size**: `21.21 MiB` (`<= 25 MiB` — **PASS**)
  - **Macro Balance Check**: Verdict **`WATCH`** (`0` P0 issues; P1-1 & P1-4 PASS).

---

## Code Health

- **TODO count**: `0` across `src/`
- **FIXME count**: `0` across `src/`
- **HACK count**: `0` across `src/`
- **Technical debt items**:
  - `GameSession` `NOTIFICATION_PREDELETE` cleanup guard (`2026-11-23-session-test-shutdown-crash.md`).
  - `S7_TOTAL` (`16.94 ms`) exceeds legacy pre-M2 `8 ms` sub-budget due to M2 `MarketAuctions.season()` processing (full tick remains well under `<= 150 ms` mean / `<= 250 ms` p99).
  - Phase D deferrals cleanly partitioned: remaining `~82` of 94 Ways (`dao.json`) and 21 Spirit Beast portraits (`PlaceholderArt`).

---

## Risk Assessment

*(Note: `production/risk-register/` is `ABSENT`; risks below are compiled from current QA state and gate evidence.)*

| Risk | Status | Impact if Realized | Mitigation Status |
|---|---|---|---|
| Full `/smoke-check` (`GdUnit4 --all`) not yet completed on `f9cbf9aac` | Active (running) | Late regression after P1/Tier 2C merge | Parent lane actively running full `--all` suite; `260+` targeted cases already green |
| Zero documented human playtests on `TenThousandDaos.exe` (`production/qa/playtests/` absent) | Open | Uncaught UX flow, pacing, or visual polish friction in real play | Schedule 1+ documented human playtest on `TenThousandDaos.exe` before Polish sign-off |
| Decoupled M3b Audio & 21 Spirit Beast portraits lack explicit Polish schedule/cut-line | Open | Audio drop-in or portrait art could delay Polish exit or ship incomplete | Set explicit M3b Audio (`prototypes/audio/review/`) & 21-portrait schedule/cut-line |
| Open S2 `GameSession` `NOTIFICATION_PREDELETE` guard | Open (low runtime impact) | Process hang/crash if future caller drops `GameSession` without `shutdown()` | Guard in Polish backlog (`2026-11-23-session-test-shutdown-crash.md`) |

---

## Velocity Analysis

- **Planned vs Completed** (across all sprints): `NOT ASSESSED — NO DATA` across multi-sprint history (only `sprint-001.md` was logged [`8/8` Complete]; on `2026-12-02` the user opted out of sprint planning in favor of epic/story tracking).
- **Trend**: `NOT ASSESSED — NO DATA`
- **Adjusted estimate for remaining work**: `NOT ASSESSED — NO DATA` (in-repo Phase C story scope is `69/69` Complete; remaining Polish items are tracked via stories and `/qa-plan`).

---

## Scope Recommendations

### Protect (Must ship with milestone)
- All `69/69` in-repo M1–M3 stories (`#16`, `#18`, `#19`, `#20`/`#43`, `#24`, `#11`, `#32`, `#35`/`#10`, `#34`, `#39` Alpha 12 flagship Ways).
- Native C++17 `fight_core` + `world_core` performance budgets (`66.18 ms` mean / `187.35 ms` p99 in release export) and `MoneyLedger` conservation.

### At Risk (May need to cut or simplify)
- `m3-audio-integration` (`#38` final track drop-in awaiting user track verdicts in `prototypes/audio/review/`).
- Live Windows desktop NVDA/Narrator + Telex/Unikey/EVKey IME manual validation (`ADR-0005`/`0010`).

### Cut Candidates (Can defer without compromising milestone)
- 21 Spirit Beast portraits (already isolated behind `PlaceholderArt`; deferrable if art pipeline remains decoupled).
- Remaining `~82` of 94 Ways (`dao.json`) and `zh_CN`/`zh_TW` full localization copy (already partitioned to Phase D / post-Alpha).

---

## Go/No-Go Assessment

> *PR-MILESTONE skipped — Lean mode.*

**Recommendation**: **`CONDITIONAL GO`**

**Conditions**:
1. Full `/smoke-check` (`GdUnit4 --all`) passes cleanly on `main` @ `f9cbf9aac`.
2. At least `1` documented human playtest is recorded on `TenThousandDaos.exe` in `production/qa/playtests/`.
3. Explicit schedule or cut-line is locked for M3b Audio (`prototypes/audio/review/` track verdicts) and the 21 Spirit Beast portraits.

**Rationale**: In-repo Phase C feature implementation is `100%` complete (`69/69` stories Done across `10/11` epics, `0` blocked, `0` open S1 bugs, `0` `TODO`/`FIXME`/`HACK` markers in `src/`), release-export simulation budgets pass with substantial headroom (`66.18 ms` mean / `187.35 ms` p99), and post-M3 macro balance sits at `WATCH` with `0` P0 issues. Advancing into Polish is viable once the in-flight `f9cbf9aac` full test sweep, a documented human playtest, and an explicit M3b Audio / 21-portrait schedule or cut-line are settled.

---

## Action Items

| # | Action | Owner | Deadline |
|---|---|---|---|
| 1 | Complete full `/smoke-check` (`GdUnit4 --all`) on `f9cbf9aac` and retain report in `production/qa/` | Parent / QA | Immediate |
| 2 | Run and document 1+ human playtest on `TenThousandDaos.exe` in `production/qa/playtests/` | User / QA | Polish entry |
| 3 | Lock M3b Audio (`prototypes/audio/review/` verdicts) and 21 Spirit Beast portrait schedule/cut-line | User / Producer | Polish entry |
| 4 | Add `NOTIFICATION_PREDELETE` `GameSession` guard (`2026-11-23-session-test-shutdown-crash.md`) | Gameplay | Polish |
