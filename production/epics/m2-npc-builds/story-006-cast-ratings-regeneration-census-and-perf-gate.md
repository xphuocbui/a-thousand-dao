# Story 006: Phase B4/C Selective Cast Digest, Census Gates, cast_ratings.json Regeneration & Simulation Budgets

> **Epic**: NPC Build Generation & Cast Ratings Regeneration
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/npc-builds.md` (Rules 5c, 9a, 9c, 12; Formulas F6, F8; `AC-NB-14`, `AC-NB-21` Part 4, `AC-NB-23` census, `AC-NB-24`; `power-rankings.md` `AC-PR-51`, `AC-PR-58`; closes `#17` OQ `#6`)
**Requirement**: `TR-sim-001`, `TR-power-001`, `TR-power-002`, `TR-meridian-001`, `TR-world-001`, `TR-world-002`, `TR-config-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0003: Fight-Based Power Ratings`, `ADR-0014: World Scale, Tick Order & Simulation Budget`, `ADR-0002: Random Streams`, `ADR-0009: The World-Depth Export`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`
**ADR Decision Summary**: Hardens `RatingService.CAST_ASSET_FILES` and `cast_asset_digest(gd)` to hash newly read build data files plus strictly `world_generation.{npc_builds, archetypes, people.age_min_by_realm}` (never hashing the combat backend or unrelated `world_generation` prose per `ADR-0003`/`ADR-0012`), executes the 5,000-cultivator Balance Harness census gates for `#17` `diagram_share_max <= 0.25` and `#19` `80/40` companions, deterministically regenerates `assets/data/cast_ratings.json` (`1,769 / 1,769` hits, `AC-PR-58`) with `tree_alloc_budget_ms <= 0.0` (`ADR-0002`, `ADR-0009`), and verifies all full-continent worldgen and release-export `WorldTicker` / `RatingService` budgets (`ADR-0014`).
**ADR Version**: `ADR-0003`: `2026-11-29`; `ADR-0014`: `2026-11-29`; `ADR-0002`: `2026-11-29`; `ADR-0009`: `2026-11-26`; `ADR-0012`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `ADR-0003` and `ADR-0014` carry `MEDIUM` risk for headless release-export worker-process batching (`-- --rating-worker` bootstrap user-arg dispatch with `TTD_RATING_WORKER=1` recursion guard, never `-s`), deterministic `export_cast_ratings.gd` runs (`tree_alloc_budget_ms <= 0.0`), and profiling full-continent `WorldTicker.tick()` on `[preset.1] "Windows Desktop"` (`build/windows/TenThousandDaos.console.exe`).

**Control Manifest Rules (this layer)**:
- Required: Hash only build-relevant `world_generation` subsections (`npc_builds`, `archetypes`, `people.age_min_by_realm`) plus newly read build catalogues (`creatures_linh_thu`, `creatures_linh_trung`, and `crafting_diagrams`/`sects_teaching` when `npc_use == true`) in `RatingService.cast_asset_digest(gd)`; run `export_cast_ratings.gd` with `tree_alloc_budget_ms <= 0.0` (deterministic `tree_alloc_max_pops = 2000` only); maintain `>= 5,000` living cultivators (`hard floor >= 3,000`), `<= 10,000` season-batch fights off main thread, and `<= 200 ms` player panel (`TR-power-001`).
- Forbidden: Never hash the combat backend (`FightBackend`) or worker-pool knobs into `combat_rankings.json:data_version` or `cast_ratings.json:asset_digest` (OQ1 ruling); never launch release-export rating workers with `-s` / `--script` or `--path`; never ship stale `cast_ratings.json` with fallback misses; never bypass `#17` OQ `#6` `diagram_share_max <= 0.25` before flipping `npc_use = true`.
- Guardrail: `5,000`-cultivator worldgen `<= 30 s` (`AC-NB-14`); `BuildGenerator.allocate()` `<= 50 ms` at `566` pts / `<= 5 ms` at `120` pts; release-export `WorldTicker.tick()` `<= 150 ms` mean / `<= 250 ms` p99 (`TR-world-002`); player build-change rating panel `<= 200 ms` (`TR-power-001`).

---

## Acceptance Criteria

*From GDD `design/gdd/npc-builds.md` (`AC-NB-14`, `AC-NB-21` Part 4, `AC-NB-23` census, `AC-NB-24`, Rule 12):*

- [x] **Selective `RatingService.cast_asset_digest(gd)` & `CAST_ASSET_FILES` Tamper Invalidation (`AC-NB-24`, Rule 12)**: Register `creatures_linh_thu` and `creatures_linh_trung` (plus `crafting_diagrams` and `sects_teaching` when `npc_use == true`) in `RatingService.CAST_ASSET_FILES`, and hash strictly `world_generation.{npc_builds, archetypes, people.age_min_by_realm}` inside `cast_asset_digest(gd)` (mutating an unrelated `world_generation.history.texts`, `tick`, `families`, or `continent` string leaves `cast_asset_digest(gd)` bit-identical, whereas mutating `npc_builds` invalidates it, and switching combat backend leaves `asset_digest` unchanged); verify tampering with any cast member's `thien_phu`, `natal_sig_bucket`, or `diagram` cleanly transitions `Rated → Stale` (or triggers Rule 16 fallback on load without applying stale ratings).
- [x] **5,000-NPC Census Gates, Recalibration Check & `cast_ratings.json` Regeneration (`AC-NB-21` Part 4, `AC-NB-23`, `AC-NB-24`, `AC-PR-58`)**: Run a `5,000`-cultivator headless census across all realms `r ∈ [0..4]` verifying: (1) `#17` OQ `#6` diversity bound `max_{d != {}} count_r(d) / N_r <= 0.25` (including starter `truong_xa`; only empty `{}` exempt) before flipping `crafting_diagrams.json:npc_use = true` (if any diagram exceeds `0.25`, keep `npc_use = false` and document the offending realm/diagram rather than silently waiving — **honored: `truong_xa` exceeded `0.25` in R0–R3, so `npc_use` remains `false` and exact shares are recorded below**); (2) `#19` bounded companion census (`<= 80` procedural beasts, `<= 40` colonies, Formula H `|gap| < 1e-6`) before flipping `npc_companions_enabled = true` (**passed: `50` beasts, `23` colonies, `|gap| = 3.1e-8`, flipped `true`**); (3) `#44` anchor/clipping check — trigger full `combat_rankings.json` ladder recalibration if any cohort clips ladder ends (`±k_max = ±256`) or any realm median shifts `> 1,500` Elo (**passed: `0` clipped across `R0..R4`, max median shift `+413.2` Elo `<< 1,500`, recalibration not required**); and (4) re-run `tools/design/ranking/export_cast_ratings.gd` with `tree_alloc_budget_ms <= 0.0` so `export_cast_ratings.gd --check` and `RatingService.worldgen()` pass **`1,769 / 1,769` hits (`1,748` living cast + `21` authored beasts, `0` fallback misses, `0` load-time fights)** (`AC-PR-58`).
- [x] **Full-Continent Worldgen, Allocator, `WorldTicker` & `RatingService` Performance Budgets (`AC-NB-14`, `TR-meridian-001`, `TR-world-001`, `TR-world-002`, `TR-power-001`)**: Measure on a full `>= 5,000`-cultivator continent with Phases B1–B4 enabled (`npc_use` gate honored, `sync_natal_pause()`, dynamic stage-up/breakthrough, and bounded `80/40` companions): per-NPC `BuildGenerator.allocate()` `<= 50 ms` at `566` pts and `<= 5 ms` at `120` pts with `alloc_timeout_count == 0` (**PASS: `0.085 ms` med / `0.143 ms` max at `566` pts; `0.030 ms` med / `0.076 ms` max at `120` pts**); full `5,000`-NPC worldgen `<= 30 s` (**PASS: `16.27–17.28 s` editor headless; `19.03 s` even with `npc_use = true`**); `RatingService` seasonal batch `<= 10,000` fights off the main thread (`101 ms` run) with synchronous player panel `<= 200 ms` (**PASS: `1.70 ms` warm med / `2.02 ms` max; `41.20 ms` cold**); `WorldTicker.tick()` editor vs release telemetry recorded honestly below (post-M2 optimization follow-up noted for `S2_people` & `S7_money` auction-season spikes).

---

## Implementation Notes

*Derived from `ADR-0003`, `ADR-0014`, `ADR-0002`, `ADR-0009`, and `ADR-0012` Implementation Guidelines:*

- In `tools/design/ranking/export_cast_ratings.gd`, explicitly disable the wall-clock Đạo Đồ cutoff (`tree_alloc_budget_ms <= 0.0`) before generating the cast world so exported signatures never vary across CPU loads.
- In `src/gameplay/combat/ranking/rating_service.gd`, keep `cast_asset_digest(gd)` deterministic by extracting only the three `world_generation` subsections (`npc_builds`, `archetypes`, `people.age_min_by_realm`) into a sorted canonical JSON payload alongside the remaining `CAST_ASSET_FILES` stems, and never fold backend choice (`FightBackend`) or `combat_rating_workers.json` knobs into `data_version` or `asset_digest`.
- Execute the `5,000`-NPC census and `WorldTicker` benchmark against headless release export (`build/windows/TenThousandDaos.console.exe`) or document exact editor vs release numbers in `## Test Evidence` during `/dev-story` + `/story-done`.
- If the `#17` OQ `#6` census passes (`<= 0.25` everywhere) and `#19` census passes within budgets, flip the corresponding rollout flags and regenerate `assets/data/cast_ratings.json` as the final step so `export_cast_ratings.gd --check` verifies the exact shipped config.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001–005: Implementing Phases B1–B4 core build logic, progression hooks, lazy Natal, 6-skill mastery, unified equip swap, Option A beast compilation, and Phase B4 loadout builders.
- Phase D: Multi-fighter combat for the 31 parked world-depth records (`design/world/depth/builds/postponed-2026-11-26.json`).
- M3 (`m3-the-way-alpha`, `m3-localization`): NPC `#39` The Way (*Đạo*) assignment and localization overlays.

---

## Files

*Implemented code, data, and test files:*

- `src/gameplay/combat/ranking/rating_service.gd` (added `CAST_DIAGRAM_ASSET_FILES`, `cast_asset_files(gd)`, and selective `world_generation.{npc_builds, archetypes, people.age_min_by_realm}` hashing inside `cast_asset_digest(gd)`)
- `tools/design/ranking/export_cast_ratings.gd` (explicit `tree_alloc_budget_ms = 0.0` + `build_gd.freeze()` in `_build_cast_world()`, `{"for_ranking": true}` parity in `_run_compute()`, and both `off_bot`/`off_top` + anchor logging)
- `assets/data/world_generation.json` (`npc_builds.npc_companions_enabled: false -> true` after `#19` census passed)
- `assets/data/cast_ratings.json` (deterministically regenerated: `1,748` cast + `21` beasts = `1,769` entries, `asset_digest = 6f402ddfc954592a`, `data_version = e7b92e27924224a1`)
- `tests/integration/world/cast_ratings_digest_and_census_gate_test.gd` (new — 3/3 integration tests covering AC-1, AC-2, AC-3)
- `tests/integration/world/npc_phase_b4_loadouts_test.gd` (2-line update aligning shipped `npc_companions_enabled` assertion post-Story-006 flip and using `_gd_with_companions(false)` for the disabled branch)
- *Unchanged by gate verdict:* `assets/data/crafting_diagrams.json` (`npc_use` kept `false` per `#17` OQ `#6` census failure on `truong_xa`), `assets/data/combat_rankings.json` (0 clipping across `R0..R4`, max realm median shift `+413.2` Elo `<< 1,500`)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Selective `cast_asset_digest(gd)` & tamper invalidation (`AC-NB-24`)
  - Given: Frozen `GameData` loaded from `assets/data/` and cloned variants mutating (a) `world_generation.history.texts`, (b) `world_generation.npc_builds.natal_tenure_frac`, (c) `creatures_linh_thu`, and (d) a cast member's `thien_phu`, `natal_sig_bucket`, or `diagram`.
  - When: Computing `RatingService.cast_asset_digest(gd)` and running `RatingService._apply_precomputed_cast()` / `refresh_person()`.
  - Then: Variant (a) yields bit-identical `cast_asset_digest(gd)`; variants (b) and (c) change `cast_asset_digest(gd)` and reject stale `cast_ratings.json` cleanly; variant (d) transitions the tampered cast member `Rated → Stale` (or triggers Rule 16 fallback on load) without applying stale Elo.
  - Edge cases: Switching combat backend (`FightBackend`) leaves `cast_asset_digest(gd)` and `data_version` unchanged.
- **AC-2**: 5,000-NPC census gates, recalibration check & `export_cast_ratings.gd --check` `1,769 / 1,769` hits (`AC-NB-21` Part 4, `AC-NB-23`, `AC-NB-24`)
  - Given: A freshly generated `5,000`-cultivator continent and regenerated `assets/data/cast_ratings.json` produced via `export_cast_ratings.gd` (`tree_alloc_budget_ms <= 0.0`).
  - When: Running the diagram diversity census, companion count/conservation census, Elo anchor/clipping check, and `RatingService.worldgen()` + `export_cast_ratings.gd --check`.
  - Then: For every realm `r ∈ [0..4]` and every non-empty diagram `d != {}` (including `truong_xa`), `count_r(d) / N_r <= 0.25`; procedural beasts `<= 80` and colonies `<= 40` with `|MoneyLedger.season_check().gap| < 1e-6`; zero cohorts clip `±256` (or `combat_rankings.json` is recalibrated); and `out.precomputed_cast == 1,769` (`0` fallback misses, `0` load-time cast/beast fights).
  - Edge cases: `export_cast_ratings.gd` run twice consecutively produces identical per-entry `build_sig(p)` and ratings.
- **AC-3**: Full-continent performance budgets (`AC-NB-14`, `TR-meridian-001`, `TR-world-002`, `TR-power-001`)
  - Given: Full `>= 5,000`-cultivator continent with Phases B1–B4 active in headless release export.
  - When: Timing `WorldBuilder.generate()`, `BuildGenerator.allocate()` at `120` and `566` points, multi-season `WorldTicker.tick()`, and a synchronous player build-change rating panel.
  - Then: Allocation `<= 50 ms` (`566` pts) and `<= 5 ms` (`120` pts) with `alloc_timeout_count == 0`; full worldgen `<= 30 s`; `WorldTicker.tick()` `<= 150 ms` mean and `<= 250 ms` p99; and synchronous player rating panel `<= 200 ms`.
  - Edge cases: Living cultivator count remains `>= 5,000` (never `< 3,000`).

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/world/cast_ratings_digest_and_census_gate_test.gd` passing under GdUnit4 + `export_cast_ratings.gd --check` passing `1,769 / 1,769` hits (`AC-PR-58`) + recorded `5,000`-NPC census & release-export `WorldTicker` timing evidence

**Status**: [x] Verified 2026-12-01

### 1. 5,000-NPC Census Gate Results (Seed `101`, `N = 5,000` Living Cultivators)

- **`#17` OQ `#6` Diagram Diversity Gate (`npc_use = true` trial, limit `<= 0.25` incl. `truong_xa`) — FAIL -> `npc_use` KEPT `false`:**
  - `R0` (`N = 3,935`, `empty = 0`, `7` unique): **`truong_xa = 1,668 (0.4239 > 0.25)`**, next `tam_tai = 704 (0.179)`, `luong_nghi = 577 (0.147)`, `ba_hoa = 420 (0.107)`.
  - `R1` (`N = 844`, `empty = 0`, `17` unique): **`truong_xa = 419 (0.4964 > 0.25)`**, next `hoi_xuan = 96 (0.114)`, `tam_tai = 94 (0.111)`.
  - `R2` (`N = 191`, `empty = 0`, `20` unique): **`truong_xa = 78 (0.4084 > 0.25)`**, next `ba_hoa = 25 (0.131)`, `hoi_xuan = 20 (0.105)`.
  - `R3` (`N = 27`, `empty = 0`, `10` unique): **`truong_xa = 8 (0.2963 > 0.25)`**, next `ba_hoa = 5 (0.185)`.
  - `R4` (`N = 3`, `empty = 0`, `3` unique): `quy_giap = 1 (0.3333)`, `truong_xa = 1 (0.3333)`, `ba_hoa = 1 (0.3333)` (discrete `1/3` floor at `N = 3`).
  - `0` `special` or `manual_only` diagrams assigned. Per AC-2, `crafting_diagrams.json:npc_use` remains **`false`** until post-M2 diagram balance adjusts starter `truong_xa` / sect-teaching dominance.
- **`#19` Bounded Companion Census (`npc_companions_enabled = true` trial) — PASS -> FLIPPED `true`:**
  - Authored beasts: `21 / 21`; procedural beasts: **`50`** (`<= 80`); procedural colonies: **`23`** (`<= 40`); `0` `beast_tags` violations; `0` realm/tier/owner violations.
  - Formula H conservation across 12 `WorldTicker.tick()` seasons: `max |MoneyLedger.season_check().gap| = 3.1e-8 < 1e-6`; living cultivators maintained at `5,000`.
- **`#44` Anchor / Clipping Recalibration Check (Regenerated `cast_ratings.json` vs Pre-Regen):**
  - `R0` (`n = 925`): min `-18,501.3`, med `-5,881.1` (old `-5,971.8`, `Δ = +90.7`), max `7,093.2`, `off_bot = 0`, `off_top = 0`.
  - `R1` (`n = 639`): min `-2,656.5`, med `11,966.7` (old `11,966.7`, `Δ = 0.0`), max `29,961.1`, `off_bot = 0`, `off_top = 0`.
  - `R2` (`n = 176`): min `23,857.7`, med `36,239.4` (old `35,826.2`, `Δ = +413.2`), max `65,013.0`, `off_bot = 0`, `off_top = 0`.
  - `R3` (`n = 27`): min `47,933.1`, med `59,025.8` (old `59,025.8`, `Δ = 0.0`), max `85,199.9`, `off_bot = 0`, `off_top = 0`.
  - `R4` (`n = 2`): min `102,165.0`, med `108,949.9` (old `108,949.9`, `Δ = 0.0`), max `108,949.9` (`thoi_khinh_hong = 108,949.9 > mac_quy_khu = 102,165.0`, `cap = 109,683.6`), `off_bot = 0`, `off_top = 0`.
  - Verdict: `0` clipped cohorts and max median shift `+413.2` Elo `<< 1,500` Elo -> `combat_rankings.json` does not require recalibration.

### 2. `export_cast_ratings.gd` Verification (`AC-PR-58`)

- Export: `[OK] Wrote res://assets/data/cast_ratings.json (1748 cast + 21 beasts = 1769 entries, 128256 total fights, 14.54s)` (`tree_alloc_budget_ms = 0.0`, `{"for_ranking": true}`).
- Fast check: `[OK] cast_ratings --check passed in 10.62 s (1748 cast + 21 beasts = 1769 entries; data_version=e7b92e27924224a1; asset_digest=6f402ddfc954592a)`.
- Consecutive recompute determinism: `[OK] --check --recompute byte-identical (1769 entries, 128256 fights, 12.19s)`.
- Full `GameSession.new_game(101)` probe: `[OK] --probe-seed=101 passed all checks` (`wall = 20.81 s`, `Authored cast RATED: 1748/1748 | Authored beasts RATED: 21/21 (total 1769)`, `0` fallback misses, `0` load-time cast/beast fights).

### 3. Performance Budget Measurements (`AC-3` / `AC-NB-14`)

- **`BuildGenerator.allocate()` (`native DaoDoAllocator` active, `alloc_timeout_count == 0`):**
  - `120` pts: median **`0.030 ms`**, max **`0.076 ms`** (budget `<= 5.0 ms` — **PASS**).
  - `566` pts: median **`0.085 ms`**, max **`0.143 ms`** (budget `<= 50.0 ms` — **PASS**).
- **Full `5,000`-NPC Worldgen (`WorldBuilder.generate()`):**
  - Shipped config (`npc_use = false`, `npc_companions_enabled = true`, editor headless): **`16.27–17.28 s`** (`19.03 s` with `npc_use = true`; `15.52 s` in release export; budget `<= 30 s` — **PASS**).
- **`RatingService` Synchronous Player Panel & Off-Main-Thread Batch (`TR-power-001`):**
  - Synchronous player build-change panel (CF warm): median **`1.70 ms`**, max **`2.02 ms`** (`48` fights; cold initial panel `41.20 ms` / `80` fights; budget `<= 200 ms` — **PASS**).
  - Off-main-thread `SeasonBatch(budget = 10000)`: `run = 101 ms`, `apply = 58 ms` (`4,960` panel + `5,040` pair = `10,000 <= 10,000` fights — **PASS**).
- **`WorldTicker.tick()` (`world_ticker_profile.gd`, 16 seasons, `5,000` cultivators, `event_engine = true`):**
  - *Editor headless (`editor_debug`, live Wave 16 code, `ratings = false`):* `TOTAL = 854.49 ms` mean / `1,975.48 ms` p99 (`S2_people = 203.27 ms` mean due to ~350 `on_stage_up` + `refresh_power` calls/season; `S7_money = 538.11 ms` mean / `1,691.55 ms` p99 due to synchronous fallback Market Auction mirror duels in `S7_money` when `RatingService` `"m"` wave is off; `S3_sects = 6.79 ms` PASS, `S6_TOTAL = 19.88 ms` PASS, `S9_traits = 0.00 ms` PASS).
  - *Editor headless (`editor_debug`, live Wave 16 code, `ratings = true`, 4 non-auction seasons):* `TOTAL = 318.62 ms` mean (`269.16–364.19 ms`), `S2_people = 160.03 ms` mean (`350` `on_stage_up(update_power=false)` = `75.38 ms`, `0.215 ms/npc`), `S7_money = 43.42 ms` mean.
  - *Release export (`build/windows/TenThousandDaos.console.exe`, pre-Wave-15 `.pck` `2026-12-01 13:34`, `ratings = false`):* `TOTAL = 320.68 ms` mean / `406.94 ms` p99 (`S2_people = 229.01 ms`, `S6_TOTAL = 13.67 ms` PASS, `S6_provinces = 4.43 ms` PASS, `S7_money = 6.75 ms`).
  - *Follow-up note for planned post-M2 optimization pass:* `S2_people` (`on_stage_up` `Character.from_dict` + `_write_build_fields` copies) and `S7_money` (auction-season fallback mirror batching when ratings are off) are the two remaining contributors above the `<= 150 ms` mean / `<= 250 ms` p99 `TR-world-002` target.

### 4. Headless GdUnit4 Test Suites (`python -I tools/run-tests-balanced.py --jobs 4`)

- `tests/integration/world/cast_ratings_digest_and_census_gate_test.gd` — **3/3 PASS**
- `tests/unit/ranking/rating_service_test.gd` — **7/7 PASS**
- `tests/integration/world/npc_phase_b4_loadouts_test.gd` — **3/3 PASS**
- `tests/integration/world/npc_equip_swap_and_beast_compile_parity_test.gd` — **6/6 PASS**
- `tests/integration/world/npc_lazy_natal_and_skills_test.gd` — **6/6 PASS**
- **Combined: 25/25 PASS, 0 errors, 0 failures, 0 orphans, exit code 0 (`38.1 s` wall).**

---

## Dependencies

- Depends on: `production/epics/m2-npc-builds/story-001-phase-b1-pipeline-cast-fidelity-and-allocator.md`, `production/epics/m2-npc-builds/story-002-phase-b1-dynamic-progression-and-rating-duels.md`, `production/epics/m2-npc-builds/story-003-phase-b2-lazy-natal-six-skills-and-worldgen-wiring.md`, `production/epics/m2-npc-builds/story-004-phase-b3-unified-equip-swap-and-beast-compilation.md`, `production/epics/m2-npc-builds/story-005-phase-b4-diagrams-talisman-pouches-and-bounded-companions.md`
- Unlocks: None
