# Story 003: Phase B2 Zero-Write Lazy Natal Nourishment, 6-Skill Craft Mastery, Worldgen/Intake Ordering & Sect Lineage

> **Epic**: NPC Build Generation & Cast Ratings Regeneration
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/npc-builds.md` (Rules 2b, 4d, 5e, 6a–b [Cap `#3` banking & CF Natal], 7, 8, 12; Formulas F2, F4, F5; `AC-NB-15`, `AC-NB-16`, `AC-NB-17`, `AC-NB-18`; closes `#16` OQ `#5`, enforces `#13` Rule 22e & `#26` Rule 20b)
**Requirement**: `TR-sim-001`, `TR-world-001`, `TR-world-002`, `TR-world-003`, `TR-items-001`, `TR-stats-001`, `TR-config-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0014: World Scale, Tick Order & Simulation Budget`, `ADR-0008: Provinces as World Records`, `ADR-0003: Fight-Based Power Ratings`, `ADR-0011: Save Format & WorldDB Persistence`, `ADR-0009: The World-Depth Export`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: Core Formation+ NPCs persist zero-write two-field lazy Natal tenure (`natal_base_seasons`, `natal_anchor_season`, `natal_paused`) under `SAVE_VERSION = 3` (`ADR-0011`, `ADR-0014`) with targeted `BuildGenerator.sync_natal_pause()` on S8/S8b/S9 `artifact_slots` shifts, main-thread `natal_mult` pre-baking for `RatingWorkerPool`, and quantized `natal_sig_bucket` in `RatingService.build_sig()` (`ADR-0003`); `_train_skills()` expands to all 6 craft skills plus cast `ngu_thu`/calling backfills (`ADR-0009`, `ADR-0012`); and `WorldBuilder` moves the entire `Provinces` → `MapProduction` → `Provinces.season` → `ProvinceBuildings` chain before `_step_random_fill` while `WorldTicker._intake()` adopts pre-stub S4 admission (`ADR-0008`, `ADR-0014`).
**ADR Version**: `ADR-0014`: `2026-11-29`; `ADR-0008`: `2026-11-29`; `ADR-0003`: `2026-11-29`; `ADR-0011`: `2026-11-29`; `ADR-0009`: `2026-11-26`; `ADR-0012`: `2026-11-29`; `ADR-0013`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `BuildGenerator`, `WorldBuilder`, `WorldTicker`, `Provinces`, `FighterCompiler`, and `GameSession.succeed_heir()` are pure `RefCounted` GDScript (`LOW` risk); `ADR-0003`, `ADR-0011`, and `ADR-0014` carry `MEDIUM` risk for worker-process `from_build_file()` isolation (empty `WorldDB.new()`), `SAVE_VERSION = 3` JSON-normalized round-trip fidelity, and keeping `WorldTicker.tick()` within `<= 150 ms` mean / `<= 250 ms` p99.

**Control Manifest Rules (this layer)**:
- Required: Persist `natal_base_seasons`, `natal_anchor_season`, and `natal_paused` cleanly under `SAVE_VERSION = 3` additive defaults (never bumping to `SAVE_VERSION = 4`); pre-bake `natal_mult` on the main thread in `FighterCompiler.character_build_file()` before `RatingWorkerPool` dispatch; run `Provinces.build → MapProduction.season(..., true, false) → Provinces.season → ProvinceBuildings.place_start → project → tally_halls` strictly before `_step_random_fill`, and preserve `ADR-0008` one-season province lag in `WorldTicker` S6; run pre-stub S4 admission before `BuildGenerator.create_person()`.
- Forbidden: Never tick `natal_seasons` across `5,000` NPCs per season inside `WorldTicker.tick()`; never mutate `WorldDB` from read paths (`FighterCompiler`, `RatingService`, `GameQuery`); never evaluate lazy `natal_mult` against `Ties.now(db)` inside `RatingWorker` (`WorldDB.new()`); never hand-edit `assets/data/world_history.json` (any `sects[].lineage` or held-gear export flows from `tools/design/world/export_world.py`).
- Guardrail: `0` full-world per-season Natal writes; `WorldTicker.tick() <= 150 ms` mean / `<= 250 ms` p99; `Provinces.season <= 5 ms` (`ADR-0008`, `ADR-0014`).

---

## Acceptance Criteria

*From GDD `design/gdd/npc-builds.md` (`AC-NB-15`, `AC-NB-16`, `AC-NB-17`, `AC-NB-18`, Rules 2b, 4d, 5e, 7, 8, 12, F2, F4, F5):*

- [x] **Zero-Write Two-Field Lazy Natal Nourishment, `sync_natal_pause`, Cap `#3` Banking, `succeed_heir()` Materialization & Worker Pre-Bake (`AC-NB-15`, Rules 7, 12, F5)**: Externalize `natal_tenure_frac: 0.50` and `natal_sig_step: 0.50` under `world_generation.json:npc_builds`; every living non-beast Core Formation+ (`r >= 2`) NPC attunes its highest-priority active equipped non-`0/0` artifact (weapons first, then other combat pieces; `unique > named > rolled (tier, grade, attack+defense)`, strictly excluding `0/0` jewellery `nhan`/`ngoc_boi`) with `natal_base_seasons = floor(natal_tenure_frac * max(0.0, age - age_min_by_realm[2]) * seasons_per_year) * (2 if cap3 else 1)`, `natal_anchor_season = now_season`, `natal_paused = false` (live `r: 1 → 2` breakthrough starts at `natal_base_seasons = 0, natal_anchor_season = now_season`); advancing seasons performs **`0` full-world per-season writes** to Natal fields; `BuildGenerator.sync_natal_pause(db, pid, now_season)` runs strictly on CF+ NPCs (`natal_item_id != ""`) whose `artifact_slots` modifier shifts in S8 / S8b (`_hook_dirty`) / S9, banking `natal_base_seasons` and setting `natal_paused = true, natal_anchor_season = -1` on pause and resuming with `natal_anchor_season = now_season` (`0` paused seasons credited, read paths `ADR-0006` pure); unlocking Cap `#3` mid-life in `on_stage_up`/`on_breakthrough` banks prior `1×` tenure and resets `natal_anchor_season = now_season` (zero retroactive doubling); `GameSession.succeed_heir(heir_id)` materializes `heir.natal_seasons` from `natal_base_seasons` (if paused) or `natal_seasons_eff(heir, season_index())` and clears `natal_base_seasons = 0, natal_anchor_season = -1` strictly before player control begins; `FighterCompiler.character_build_file()` pre-bakes `natal_mult` on the main thread so `from_build_file()` on an empty `WorldDB.new()` (`RatingWorkerPool`) compiles identically; `RatingService.build_sig(p)` hashes `natal_item_id`, `natal_paused`, and `natal_sig_bucket = floor(sqrt(natal_seasons_eff / 4.0) / natal_sig_step)` (replacing legacy `nurtured_id`); and all three Natal fields round-trip cleanly under `SAVE_VERSION = 3`.
- [x] **All 6 Craft Skills in `_train_skills()` & Authored Cast Craft-Calling / Beast-Owner `ngu_thu` Backfill (`AC-NB-16`, Rule 8, F4)**: Add `calling_skills` mapping all 6 craft callings (`alchemist → dan_dao`, `herbalist → linh_thuc`, `formation_master → tran_phap`, `refiner → luyen_khi`, `talisman_maker → phu_luc`, `beast_tamer → ngu_thu`) to `world_generation.json:npc_builds`; `_train_skills()` trains all triggered skills from both `archetype_skills` and `npc_traits.calling` at `clamp(skill_level_base + r * skill_level_per_realm + jitter + synergy_bonus, skill_level_min, skill_level_max)` (`+1` synergy when archetype and calling match; both granted when distinct); `CastBuilds.make()` backfills every authored cast member holding any of the 6 craft callings to `>= clamp(1 + r, 1, 9)` when absent from `b.skills`; and `WorldBuilder._step_beasts()` backfills `16/16` living authored beast owners to `ngu_thu >= clamp(1 + r, 1, 9)` (never lowering a higher authored level) and calls `_builds.refresh_power(owner_id)` after attaching each beast so `--ratings off` cached `owner["power"]` reflects `BeastKeeper.power_shares`.
- [x] **`scripture_pavilion` Worldgen Chain, Pre-Stub S4 `_intake()` & `sects.md` Rule 20b Lineage/`tree_route` (`AC-NB-17`, Rules 2b, 5e, F2)**: Move the full chain `Provinces.build(_gd, _db)` → `MapProduction.season(_gd, _db, true, false)` → `Provinces.season(_gd, _db)` → `ProvinceBuildings.place_start(_gd, _db)` → `ProvinceBuildings.project(_gd, _db, v)` loop → `ProvinceBuildings.tally_halls(_gd, _db)` strictly before `_step_random_fill(rng)` in `WorldBuilder.generate()` (keeping `WorldEconomy.build` after `_step_money()`), preserving every settlement province's exact pre-reorder `good_building` count (`0` wiped buildings) while making `scripture_pavilion` halls live during random fill; convert `WorldTicker._intake()` to the pre-stub admission path (rolling candidate `(birthplace, linh_can, thien_phu)` stubs, running `SectAdmission.fill_claims()` + `SectEconomy.pick_master()` first, then calling `BuildGenerator.create_person()` once with final `sect_id`/`sect_rank`/`location_id`/`master_id`, eliminating the post-hoc `NpcTraits.roll` overwrite at `world_ticker.gd:364`); and wire `sects.md` Rule 20b `sect.lineage` (`outer`/`inner`/`main`/`secret`/`body` techniques + `tree_route` notables opened via `tree.path_to` before greedy `allocate()`), skipping lineage for `khach_khanh`, `tap_dich`, and hired-craft exceptions and falling back cleanly when `lineage` is absent.
- [x] **Qi Refining 2-Piece Set 1-Worn / 2nd-Held Enforcement (`AC-NB-18`, Rule 4d / `#13` Rule 22e)**: In `CastBuilds.make()`, equip at most `n_start(c.realm_index)` gear pieces at world start (`1` for Qi Refining); instantiate any additional `b.gear` pieces beyond `n_start(r)` and any explicit `b.held_gear` entries into `WorldDB` with `owner_id = c.id` as unequipped (`Held`) inventory so `0` `set:*` bonuses activate on Qi Refining 2-piece set holders until their Foundation Establishment breakthrough (`AC-ID-102`).

---

## Implementation Notes

*Derived from `ADR-0014`, `ADR-0008`, `ADR-0003`, `ADR-0011`, `ADR-0009`, `ADR-0012`, and `ADR-0013` Implementation Guidelines:*

- Add helper `BuildGenerator.natal_seasons_eff(rec_or_c, now_season: int) -> int` and `BuildGenerator.sync_natal_pause(db: WorldDB, gd: GameData, tree: DaoDoTree, pid: String, now_season: int) -> bool` using selective in-place write-back strictly on `(natal_base_seasons, natal_anchor_season, natal_paused)` (`0` writes when state is unchanged).
- Wire `sync_natal_pause` strictly at the three non-breakthrough `artifact_slots` mutation sites (`WorldTicker` S8 NPC event outcomes affecting CF+ NPCs, `TieTick` S8b `_hook_dirty` pass for CF+ NPCs, and `NpcTraits` S9 grant/expiry for CF+ NPCs), plus bond-break cleanup on item loss/destruction/death (`natal_item_id = ""`, `natal_base_seasons = 0`, `natal_anchor_season = -1`, `natal_paused = false`).
- In `FighterCompiler.character_build_file()`, read `now_season = Ties.now(db)` on the main thread, compute `natal_seasons_eff` / `natal_mult`, and bake the multiplier directly into compiled weapon/armour numbers so `RatingWorker` (`WorldDB.new()`) never queries `Ties.now(db)`.
- Verify `WorldBuilder.generate()` ordering preserves `ProvinceBuildings.place_start()` `good_building` counts because `MapProduction.season(_gd, _db, true, false)` and `Provinces.season(_gd, _db)` do not depend on `people` or `_step_money()`.
- Guard `sect.get("lineage", {})` gracefully so existing `world_history.json` works immediately while supporting exported `sects[].lineage` and `held_gear` from `tools/design/world/export_world.py`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001: Phase B1 pipeline ordering, Tier-C `thien_phu`, and Đạo Đồ allocator fixes.
- Story 002: Base `on_stage_up`/`on_breakthrough` and rating-backed world duels.
- Story 004: Unified `try_equip_acquired` (including `_step_named_items` CF+ Natal Priority-1 re-selection and `try_equip_acquired` `sync_natal_pause` call) and Option A standalone `c.is_beast` compilation.
- Story 005: Flag-gated `#17` Diagrams, `#18` Talisman pouches, and `#19` bounded procedural companions.
- Story 006: `RatingService.CAST_ASSET_FILES` selective digest and final `cast_ratings.json` regeneration.

---

## Files

*Planned code and test files:*

- `src/gameplay/build/build_generator.gd`
- `src/gameplay/world/cast_builds.gd`
- `src/gameplay/world/world_builder.gd`
- `src/gameplay/world/world_ticker.gd`
- `src/gameplay/relationships/tie_tick.gd`
- `src/gameplay/character/npc_traits.gd`
- `src/gameplay/character/character.gd`
- `src/gameplay/combat/combat_power.gd`
- `src/gameplay/combat/fight/fighter_compiler.gd`
- `src/gameplay/combat/ranking/rating_service.gd`
- `src/gameplay/session/game_session.gd`
- `src/gameplay/session/game_query.gd`
- `assets/data/world_generation.json`
- `tests/integration/world/npc_lazy_natal_and_skills_test.gd` (new)
- `tests/integration/world/worldgen_scripture_pavilion_and_lineage_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Zero-write lazy Natal attunement, `sync_natal_pause`, Cap `#3` non-retroactive banking, `succeed_heir()` & worker pre-bake (`AC-NB-15`)
  - Given: A `280`-year-old Core Formation (`r = 2`) NPC at `now_season = 4,800` wearing a `0/0` ring, a rolled `Phi Kiếm`, and a `unique` sword; plus a worldgen-Cap-`#3` peer, a CF prodigy with `age = 75 < 80`, a CF NPC wearing only `0/0` jewellery, and an FE (`r = 1`) NPC breaking through `1 → 2`.
  - When: Instantiating, advancing `40` seasons (`4,840`), pausing via `sync_natal_pause(db, pid, 4840)` (`extra_limit == 0`, Natal in extra slot), resuming at `4,860`, unlocking Cap `#3` at `4,860`, advancing to `4,880`, calling `GameSession.succeed_heir(pid)` (both active at `4,880` and paused at `4,850`), compiling on an empty `WorldDB.new()` via `from_build_file()`, and saving/loading under `SAVE_VERSION = 3`.
  - Then: Unique sword is attuned with `natal_base_seasons == 400`, `natal_anchor_season == 4,800`, `natal_mult == 1.500 ± 1e-4`, `natal_sig_bucket == 20`; `40` seasons incur `0` writes and keep `natal_seasons_eff == 440`, `natal_sig_bucket == 20`; pause/resume yields `natal_seasons_eff == 440` (`0` paused seasons credited, float `linh_thach` untouched); mid-life Cap `#3` banks `440` (not `880`) and reaches `480` (`natal_mult == 1.5477 ± 1e-4`) at `4,880` while worldgen-Cap-`#3` peer starts at `800` (`1.7071 ± 1e-4`); `succeed_heir()` sets `heir.natal_seasons == 480` (or `440` if paused) and clears `natal_base_seasons == 0, natal_anchor_season == -1`; empty-`WorldDB` worker compilation matches main-thread compiled stats identically; `age = 75` and `1 → 2` breakthrough start at `0` seasons (`natal_mult == 1.000`); `0/0`-only and FE NPCs have `natal_item_id == ""`; and save/load preserves all fields verbatim.
  - Edge cases: Corrupted `now_season < natal_anchor_season` clamps delta to `0`; bond break resets all four fields cleanly.
- **AC-2**: Full 6-skill `_train_skills()`, cast calling/beast-owner `ngu_thu` backfill & `_step_beasts` power refresh (`AC-NB-16`)
  - Given: `200` procedural NPCs spanning all `14` `traits.json` callings and `7` archetypes, plus full continent worldgen of `world_history.json`.
  - When: Inspecting craft skills on the procedural cohort and on all living authored cast + `16` authored beast owners.
  - Then: All `6` craft skills (`dan_dao`, `linh_thuc`, `tran_phap`, `luyen_khi`, `phu_luc`, `ngu_thu`) appear in `[1, 9]` (`+1` synergy when archetype and calling coincide; both trained when distinct); `16/16` living authored beast owners hold `ngu_thu >= clamp(1 + r, 1, 9)` with cached `owner["power"]` refreshed post-`_step_beasts`; every living authored cast member with any of the `6` craft callings holds `level >= clamp(1 + r, 1, 9)` in that calling's skill.
  - Edge cases: Authored cast member whose `b.skills["ngu_thu"]` already exceeds `clamp(1 + r, 1, 9)` keeps their higher authored level.
- **AC-3**: `scripture_pavilion` worldgen chain, pre-stub S4 `_intake()` & Rule 20b sect `lineage`/`tree_route` (`AC-NB-17`)
  - Given: Full continent `WorldBuilder.generate()`, a Level-3 `scripture_pavilion` sect vs a Level-0 sect (`N = 200` seeded `r = 1` builds across both `_step_random_fill` and pre-stub `_intake()`), and a sect fixture carrying `lineage: {outer, main, secret, tree_route: [n1, n2]}` tested on a normal disciple vs a `khach_khanh` guest elder.
  - When: Generating the continent and running seasonal `_intake()`.
  - Then: Every settlement province preserves its exact pre-reorder `good_building` count (`0` wiped); `ProvinceBuildings.sect_hall(db, sect_id, "scripture_pavilion") == 3` is live in BOTH `_step_random_fill` and `_intake()`, producing `mean_tier(L3) - mean_tier(L0) >= 0.30` and single-pass `npc_traits`/`calling` consistency in `_intake`; normal sect members learn rank-appropriate `lineage` methods and open `n1, n2` before greedy `allocate()`, while `khach_khanh` skips lineage and rolls outside methods.
  - Edge cases: Sect without `lineage` falls back cleanly to rolled `_items.cong_phap`.
- **AC-4**: Qi Refining 2-piece set 1-worn / 2nd-held enforcement (`AC-NB-18`)
  - Given: A Qi Refining (`r = 0`) authored cast fixture carrying `2` pieces of a 2-piece set (tested via both `gear` length `2` and explicit `held_gear`).
  - When: Running `CastBuilds.make()` and building `StatSheet`.
  - Then: Strictly `1` piece is in `c.equipped`, the 2nd piece exists in `WorldDB` with `owner_id == c.id` unequipped (`Held`), and `0` `set:*` bonuses are active.
  - Edge cases: Foundation Establishment (`r = 1`) cast member with `2` pieces equips both within `n_start(1) = 2`.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/world/npc_lazy_natal_and_skills_test.gd` (6/6 PASS, 0 errors, 0 failures, 0 orphans) and `tests/integration/world/worldgen_scripture_pavilion_and_lineage_test.gd` (3/3 PASS, 0 errors, 0 failures, 0 orphans)
- Regression (GdUnit4 headless via `python -I tools/run-tests-balanced.py`):
  - `tests/unit/world/cast_builds_test.gd`: PASS
  - `tests/unit/world/world_ticker_s11_and_order_test.gd`: PASS
  - `tests/unit/session/save_load_hardening_test.gd`: 9/9 PASS
  - `tests/integration/world/progression_edges_npc_fate_test.gd`: PASS
  - `tests/unit/crafting/refining_natal_bond_test.gd`: PASS
  - `tests/integration/crafting/refining_session_economy_save_test.gd`: PASS
  - `tests/integration/world/npc_dynamic_progression_and_duels_test.gd`: 5/5 PASS
  - `tests/unit/build/build_generator_allocator_and_config_test.gd`: 8/8 PASS
  - `tests/unit/ranking/rating_service_test.gd`: 6/7 PASS (1 pre-existing failure on `test_shipped_cast_ratings_file_matches_headers_and_counts_ac_pr_58`: commit `4d5a8b077` edited `assets/data/combat_rules.json` shifting `cast_asset_digest` from `934ba52b79bd5333` to `e276913210140f0a`; `assets/data/cast_ratings.json` regeneration belongs to Story 006 and is out of Story 003 scope)

**Status**: [x] Verified and passing under GdUnit4

---

## Dependencies

- Depends on: `production/epics/m2-npc-builds/story-001-phase-b1-pipeline-cast-fidelity-and-allocator.md`, `production/epics/m2-npc-builds/story-002-phase-b1-dynamic-progression-and-rating-duels.md`
- Unlocks: `production/epics/m2-npc-builds/story-004-phase-b3-unified-equip-swap-and-beast-compilation.md`, `production/epics/m2-npc-builds/story-005-phase-b4-diagrams-talisman-pouches-and-bounded-companions.md`, `production/epics/m2-npc-builds/story-006-cast-ratings-regeneration-census-and-perf-gate.md`
