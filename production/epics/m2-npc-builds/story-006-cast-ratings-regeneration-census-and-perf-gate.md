# Story 006: Phase B4/C Selective Cast Digest, Census Gates, cast_ratings.json Regeneration & Simulation Budgets

> **Epic**: NPC Build Generation & Cast Ratings Regeneration
> **Status**: Ready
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

- [ ] **Selective `RatingService.cast_asset_digest(gd)` & `CAST_ASSET_FILES` Tamper Invalidation (`AC-NB-24`, Rule 12)**: Register `creatures_linh_thu` and `creatures_linh_trung` (plus `crafting_diagrams` and `sects_teaching` when `npc_use == true`) in `RatingService.CAST_ASSET_FILES`, and hash strictly `world_generation.{npc_builds, archetypes, people.age_min_by_realm}` inside `cast_asset_digest(gd)` (mutating an unrelated `world_generation.history.texts`, `tick`, `families`, or `continent` string leaves `cast_asset_digest(gd)` bit-identical, whereas mutating `npc_builds` invalidates it, and switching combat backend leaves `asset_digest` unchanged); verify tampering with any cast member's `thien_phu`, `natal_sig_bucket`, or `diagram` cleanly transitions `Rated → Stale` (or triggers Rule 16 fallback on load without applying stale ratings).
- [ ] **5,000-NPC Census Gates, Recalibration Check & `cast_ratings.json` Regeneration (`AC-NB-21` Part 4, `AC-NB-23`, `AC-NB-24`, `AC-PR-58`)**: Run a `5,000`-cultivator headless census across all realms `r ∈ [0..4]` verifying: (1) `#17` OQ `#6` diversity bound `max_{d != {}} count_r(d) / N_r <= 0.25` (including starter `truong_xa`; only empty `{}` exempt) before flipping `crafting_diagrams.json:npc_use = true` (if any diagram exceeds `0.25`, keep `npc_use = false` and document the offending realm/diagram rather than silently waiving); (2) `#19` bounded companion census (`<= 80` procedural beasts, `<= 40` colonies, Formula H `|gap| < 1e-6`) before flipping `npc_companions_enabled = true`; (3) `#44` anchor/clipping check — trigger full `combat_rankings.json` ladder recalibration if any cohort clips ladder ends (`±k_max = ±256`) or any realm median shifts `> 1,500` Elo; and (4) re-run `tools/design/ranking/export_cast_ratings.gd` with `tree_alloc_budget_ms <= 0.0` so `export_cast_ratings.gd --check` and `RatingService.worldgen()` pass **`1,769 / 1,769` hits (`1,748` living cast + `21` authored beasts, `0` fallback misses, `0` load-time fights)** (`AC-PR-58`).
- [ ] **Full-Continent Worldgen, Allocator, `WorldTicker` & `RatingService` Performance Budgets (`AC-NB-14`, `TR-meridian-001`, `TR-world-001`, `TR-world-002`, `TR-power-001`)**: Measure on a full `>= 5,000`-cultivator continent with Phases B1–B4 enabled (`npc_use == true` using lightweight `art_tags_of()`, `sync_natal_pause()`, dynamic stage-up/breakthrough, and bounded `80/40` companions): per-NPC `BuildGenerator.allocate()` `<= 50 ms` at `566` pts and `<= 5 ms` at `120` pts with `alloc_timeout_count == 0`; full `5,000`-NPC worldgen `<= 30 s`; release-export `WorldTicker.tick()` `<= 150 ms` mean and `<= 250 ms` p99; and `RatingService` seasonal batch `<= 10,000` fights off the main thread with synchronous player panel `<= 200 ms` (`AC-PR-51`).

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

*Planned code and test files:*

- `src/gameplay/combat/ranking/rating_service.gd`
- `tools/design/ranking/export_cast_ratings.gd`
- `assets/data/cast_ratings.json` (regenerated)
- `assets/data/combat_rankings.json` (recalibrated only if median shift `> 1,500` Elo or `±256` clipping triggers)
- `assets/data/crafting_diagrams.json` (`npc_use` rollout toggle after OQ `#6` census passes)
- `assets/data/world_generation.json` (`npc_companions_enabled` rollout toggle after census passes)
- `tests/integration/world/cast_ratings_digest_and_census_gate_test.gd` (new)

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

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/m2-npc-builds/story-001-phase-b1-pipeline-cast-fidelity-and-allocator.md`, `production/epics/m2-npc-builds/story-002-phase-b1-dynamic-progression-and-rating-duels.md`, `production/epics/m2-npc-builds/story-003-phase-b2-lazy-natal-six-skills-and-worldgen-wiring.md`, `production/epics/m2-npc-builds/story-004-phase-b3-unified-equip-swap-and-beast-compilation.md`, `production/epics/m2-npc-builds/story-005-phase-b4-diagrams-talisman-pouches-and-bounded-companions.md`
- Unlocks: None
