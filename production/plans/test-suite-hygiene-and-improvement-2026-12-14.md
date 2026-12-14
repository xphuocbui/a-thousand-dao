# Test Suite Hygiene, Organization & Improvement Plan (2026-12-14)

**Status:** Active — Overnight Execution Campaign  
**Date:** 2026-12-14  
**Scope:** Full GdUnit4 test suite (`tests/`), UI crawler (`crawl_ui.gd`), Python tooling test suite (`tests/unit/tools/`), balanced test runner (`tools/run-tests-balanced.py`), CI gates, and test artifact hygiene (`reports/`, `.gitignore`).

---

## 1. Exact Measured Baseline (2026-12-14)

All measurements were collected immediately before Wave 0 began on the current checkout:

| Gate / Surface | Metric | Baseline Value |
|---|---|---|
| **GdUnit4 Full Suite** (`python -I tools/run-tests-balanced.py --all --jobs 8`) | Wall-clock time | **899.7s (~15.0 min)** |
| | Serial sum of test units | **6,965.2s** |
| | Total test cases | **3,424 cases** |
| | Total test units | **438 units** (`435` `*_test.gd` files + `4` shards for `combat_parity_test.gd`, minus the unsharded parent) |
| | Buckets scheduled | **146 buckets** |
| | Failing buckets / failures | **9 / 146 buckets failed (38 failures)** |
| **UI Crawler** (`crawl_ui.gd`) | Screens crawled | **714 screens** |
| | Runtime | **120.0s** |
| | Text findings | **0** |
| | Layout findings | **5** (`Full:abode:monument` — `OnboardingHintBanner` vs `SectionJumpBar` 17.5px overlap) |
| | Runtime findings / orphan delta | **0 / 0** |
| **Python Tooling Tests** (`tests/unit/tools/`) | Pass / Fail | **31 / 33 passed**, **2 pre-existing failures** in `test_v3_build_scoring.py` |
| **Local Artifact Bloat** (`reports/`) | Disk usage | **744.4 MB** across **52,833 files** in **136 stale subdirectories** |

### Breakdown of the 9 Failing GdUnit4 Buckets (38 Failures)

1. **4 Wall-Clock Contention Flakes (under 8-core load):** Timing-sensitive assertions tripping when 8 Godot headless workers compete for CPU.
2. **4 User-Flagged Pre-Existing Suites:**
   - `polish_s2_combat_sensory_test.gd`
   - `tribulation_ui_test.gd`
   - `refining_data_lint_test.gd`
   - `provinces_test.gd`
3. **1 Pre-Existing UI Suite:**
   - `polish_w2_combat_audio_ergonomics_test.gd`

### Breakdown of the 2 Pre-Existing Python Failures (`test_v3_build_scoring.py`)

1. **`test_world_history_build_levels_match_and_backward_compat_exports`:** Stale hardcoded total `2038` vs actual `2058` (`2,014` people + `44` beasts after World Content Phases A–D in `cc61dd296` added 20 people). Fixed in Wave 0 by deriving the expected count dynamically from `assets/data/world_history.json` with a `>= 2058` sanity floor.
2. **`test_strict_bucket_monotonicity_across_n502`:** Genuine Tier-B Elo-collapse regression on `duong_minh_chinh` (`nguyen_anh` stage 1, Elo `58,560.4`, `craft = 4.99`, `v3_mimic_tier = "trap"`). In `cc61dd296`, 5 lower-Elo `nguyen_anh` NPCs were re-tiered to `ket_dan` s3, raising the `nguyen_anh` realm median (`63,851.9 -> 66,034.6`) and stage-1 median (`65,196.4 -> 66,786.7`). That flipped `duong_minh_chinh`'s `eff_vs_median` (`0.9171 -> 0.8868 < 0.90`, `viable_floor_ok = False`) and pushed her `elo_stage_deficit` from `6,636.0 -> 8,226.3` (`>= 8,000` severe collapse threshold). **Must be resolved via a build/data fix in `assets/data/world_history.json` + `cast_ratings.json`, not silenced in the test.**

---

## 2. Core Anti-Bloat Strategy & Quantitative Targets

### 2.1 Speed & Anti-Bloat Target: `< 240s` Wall-Clock (~3.5–4x Speedup)

Bring `python -I tools/run-tests-balanced.py --all --jobs 8` from **899.7s** down to **`< 240s` (~3–4 min)** without sacrificing determinism or coverage:

1. **True Small Fixture (`TestFixtures.small_game_data()`):** Provide a ~80-NPC realistic subset fixture instead of deserializing the full ~2,014-NPC `world_history.json` for unit suites that do not require global cast completeness.
2. **World/Spec Decoupling in `cached_session()`:** Separate immutable spec/catalog caches from mutable per-test world session instances so repeated suites do not re-parse static JSON catalogs.
3. **Trusted Snapshot Restore (`to_dict(false)` + `skip_validation`):** Skip redundant full schema re-validation when restoring trusted in-memory snapshots created by the same fixture process.
4. **Shared Localization (`shared_loc()`):** Reuse a single read-only localization table across test cases instead of reloading `l10n/` dictionaries per test/suite.
5. **`dao_way_loader_test.gd` 10-Way Negative Slice:** Narrow exhaustive negative-path matrix from full cross-product to a targeted 10-Way slice (**139s -> ~4s**).
6. **Balanced Runner Packing (`tools/run-tests-balanced.py`):** Tune `max_per_bucket = 24` and wave-aligned Regime 2 packing to cut Godot process startup overhead across 146 buckets while keeping tail latency balanced across 8 workers.

### 2.2 Organization Target: Domain-First Layout & Zero Sprawl

1. **Eliminate All 5 Stray / Duplicate Directories:**
   - `tests/unit/random/`
   - `tests/unit/save/`
   - `tests/unit/fight/`
   - `tests/unit/audio/`
   - `tests/integration/relationships/`
   Move tests into their canonical domain directories so every system has exactly one home.
2. **Consolidate ~84 Campaign / Wave / Phase / Polish / Remediation Sprawl Files:**
   - Merge overlapping temporal-named test files (`polish_*`, `wave_*`, `phase_*`, `remediation_*`, etc.) into clean permanent domain test suites.
   - Target reduction: **-40 to -45 files** (from `435` down to **~390 files**) with **0 lost test cases** (`>= 3,424` cases preserved + new high-ROI cases added).
3. **Organize Performance Probes:** Relocate ad-hoc probe scripts cleanly under `tests/performance/probes/`.
4. **Permanent Governance:** Document canonical folder layout, naming conventions, and fixture rules in `tests/README.md`, and enforce them via a **CI static hygiene gate** preventing future wave/polish sprawl, unseeded RNGs, bare `assert()`, or missing `super()`.

### 2.3 Quality Target: 100% Green, Deterministic & Non-Vacuous

| Quality Dimension | Baseline Debt | Target |
|---|---|---|
| Suite Failures / Errors / Orphans | 9 buckets / 38 failures | **0 failures, 0 errors, 0 orphans** |
| `crawl_ui.gd` Findings | 5 layout findings (`Full:abode:monument` 17.5px overlap) | **0 text, 0 layout, 0 runtime, 0 orphan delta** |
| Vacuous-Pass Tests | **15+** tests that pass without meaningful assertions or early-return on missing data | **0 vacuous passes** |
| Self-Fulfilling UI Tautologies | Tests asserting mocked/constructed values against themselves instead of rendered/wired state | **0 tautologies** |
| Wall-Clock Timing Assertions | **23** flaky wall-clock assertions sensitive to 8-core contention | **Gated (perf-only) or converted to deterministic step/frame counts** |
| Unseeded RNGs | **39** unseeded `RandomNumberGenerator` / global `rand*` usages | **0 unseeded RNGs** |
| Lifecycle / Base Class Bugs | **16** `before()` overrides missing `super()` + **3** raw `GdUnitTestSuite` holdouts | **0 missing `super()`, 0 raw `GdUnitTestSuite` holdouts** |
| Bare `assert()` Calls | **47** bare GDScript `assert()` calls (silently stripped in release / poor GdUnit reporting) | **0 bare `assert()` calls** (converted to `assert_*`) |
| Shared Fixture Immutability | Mutable `TestFixtures.game_data()` risking cross-test contamination | **Frozen / read-only `TestFixtures.game_data()`** |
| Noisy Output | **38** stray `print()` calls polluting test logs | **0 stray `print()` calls** |

### 2.4 High-ROI Coverage Additions (Zero Bloat — Fast `< 1s` Targeted Units)

Add focused, deterministic, sub-second unit tests exclusively for P0/P1 blind spots:

- **Save / Persistence & Migrations:**
  - `SessionPersistence` schema migrations & `_validate_way_glimpse`
  - `MapSaveCoordinator` UTF-8 slot disambiguation
- **World Simulation & Economy Guards:**
  - `WorldTickerPruning` data-loss exemptions (protected NPCs/ties/artifacts)
  - `MoneyLedger` negative amount, self-collect, and `NaN` guards
  - `MarketAuctionsClearing.reconcile_player_refunds` & `MarketBarter` rollback guards
  - `Families` / `Ties` integrity & `SessionSuccession`
- **Native Extension & Combat Parity:**
  - Native `world_core` / `fight_core` bounds checks & `recompute_talent_place` parity
  - `ArtOverride` & `TribulationRules`
  - `SectMembers` Rule 28
  - `SessionMultiRunner`
- **Core Helpers & UI Assets:**
  - `ItemStats`, `StackMath`, `UiThemeAssets`, `DebugConsoleOps`
- **Python QA & Runner Infrastructure (`tests/unit/tools/`):**
  - Unit tests for `tools/run-tests-balanced.py` (bucket packing, stale pruning, shard expansion)
  - Unit tests for `tools/qa/*` scripts

---

## 3. Wave Execution Plan

### Wave 0 — Foundation, Pre-Existing Fixes & Bloat Cleanup
- **W0-A (Strategy, Artifact Hygiene & Tooling Triage):**
  - Author this master strategy plan (`production/plans/test-suite-hygiene-and-improvement-2026-12-14.md`).
  - Clean 136 stale subdirectories (`744.4 MB`) in `reports/` while strictly preserving `reports/.gdignore` and `reports/test-times.tsv`.
  - Delete stale `tests/unit/tools/__pycache__/` and deduplicate `.gitignore` (`/reports/` vs `reports/`).
  - Diagnose & fix `tests/unit/tools/test_v3_build_scoring.py` stale cast-count expectation; escalate genuine `duong_minh_chinh` data regression for data-owner remediation.
- **W0-B..E (Pre-Existing Failures, UI Layout & Framework Core):**
  - Fix the 5 pre-existing failing GdUnit4 suites (`polish_s2_combat_sensory_test.gd`, `tribulation_ui_test.gd`, `refining_data_lint_test.gd`, `provinces_test.gd`, `polish_w2_combat_audio_ergonomics_test.gd`).
  - Fix `crawl_ui.gd` `Full:abode:monument` 17.5px overlap (`OnboardingHintBanner` vs `SectionJumpBar`).
  - Upgrade test framework (`TestFixtures.small_game_data()`, frozen `game_data()`, decoupled `cached_session()`, trusted snapshot restore, `shared_loc()`).
  - Tune `tools/run-tests-balanced.py` (`max_per_bucket=24`, wave-aligned Regime 2) & CI configuration.

### Wave 1 — Hygiene, Consolidation, Quality Fixes & Folder Cleanup (6 Disjoint Domain Lanes)
- Parallelize across 6 non-overlapping domain lanes (combat, world/sim, economy/items, UI/screens, sects/narrative/relationships, persistence/tools).
- Eliminate the 5 stray/duplicate directories and consolidate ~84 campaign/wave/phase/polish/remediation files into canonical domain suites (`-40..45` files, `0` dropped cases).
- Organize `tests/performance/probes/`.
- Remediate all quality debt: 15+ vacuous passes, UI tautologies, 23 wall-clock timing assertions, 39 unseeded RNGs, 16 missing `super()` calls, 3 `GdUnitTestSuite` holdouts, 47 bare `assert()` calls, and 38 stray `print()` calls.

### Wave 2 — Speed & Anti-Bloat Migration (Top-40 Slowest Suites)
- Migrate the Top-40 slowest suites to `TestFixtures.small_game_data()`, `cached_session()`, trusted snapshot restore, and `shared_loc()`.
- Implement the `dao_way_loader_test.gd` 10-Way negative slice (`139s -> ~4s`).
- Re-benchmark serial-sum and 8-worker wall-clock against the `< 240s` target.

### Wave 3 — High-ROI Coverage Additions & Static Hygiene Gate
- Add fast (`< 1s`), deterministic unit tests covering all P0/P1 blind spots listed in §2.4 (GDScript + Python `tools/run-tests-balanced.py` & `tools/qa/*`).
- Add the automated static hygiene gate to CI (enforcing domain naming, zero unseeded RNG, zero bare `assert()`, zero missing `super()`, zero stray `print()`).

### Wave 4 — Cross-Review, Full Verification & Documentation Sync
- Cross-review all consolidated and newly added suites.
- Run full verification battery:
  - `python -I tools/run-tests-balanced.py --all --jobs 8 --record-times --prune-stale` (confirm `< 240s`, `0` failures, `0` errors, `0` orphans)
  - `crawl_ui.gd` (confirm `0` text, `0` layout, `0` runtime, `0` orphan delta)
  - Python `tests/unit/tools/` (`100%` green), L10n, and C++/GDScript parity gates
- Update `tests/regression-suite.md`, `tests/README.md`, and `production/session-state/active.md` checkpoint.

---

## 4. Verification & Exit Criteria

Campaign closes only when every criterion below is verified with fresh run evidence:

1. `python -I tools/run-tests-balanced.py --all --jobs 8 --record-times --prune-stale` exits `0` in **`< 240s`** with **`0` failures**, **`0` errors**, **`0` orphans**, and **`>= 3,424` test cases** across **`~390` domain-organized files**.
2. `crawl_ui.gd` reports **`0` text**, **`0` layout**, **`0` runtime**, and **`0` orphan delta**.
3. `python -I -m unittest discover -s tests/unit/tools -p "test_*.py" -v` exits `0` (`100%` pass, including new runner & QA tool tests and resolved `duong_minh_chinh` balance/data fix).
4. Static hygiene gate exits `0` across all `tests/**/*.gd`.
5. `reports/` contains only `.gdignore`, `test-times.tsv`, and clean active-run outputs (`< 10 MB`).
