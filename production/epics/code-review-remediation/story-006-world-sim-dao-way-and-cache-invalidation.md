# Story 006: World Simulation, DaoWay Keying, WorldDB Indexing & Cache Invalidation

> **Epic**: Code Review Remediation (`code-review-remediation`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: M (0.5 / 1.0 / 1.5 d)
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-04

## Context

**GDD**: `design/gdd/dao.md` (Rules 2, 11), `design/gdd/living-world-tick.md` (Steps `S2`, `S4b`, `S6`, `S8b`), `design/gdd/world-database.md`, `design/gdd/great-projects.md` (Core Rules 3, 7), `design/gdd/save-load.md`, `design/gdd/npc-relationships.md`
**Requirement**: `TR-sim-001`, `TR-save-001`, `TR-dao-001`, `TR-world-002`, `TR-world-003`, `TR-config-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0002: Random Streams`, `ADR-0008: Provinces as World Records and the Economy's Unit`, `ADR-0011: Save Format and WorldDB Persistence`, `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`, `ADR-0014: World Scale, Tick Order, and Simulation Budget`, `ADR-0016: The Way (Đạo) 94-Way Graph Loader, Shared-Pool Persistence & Combat/UI Contract`
**ADR Decision Summary**: Keeps keyed deterministic RNG streams (`DaoWay` glimpse offers and `TieTick` eviction tie-breakers) unambiguous and reproducible, ensures `WorldTicker` executes canonical `S1–S11` steps without silently truncating native batches or serving stale settled/hidden place caches, keeps `WorldDB` integer normalization and secondary indexes (`inheritance_index`, `_inh_by_master`) consistent across cold builds and mutations, and keeps `TalentPlace`, `CaveAbode`, `GreatProjects`, `MapProduction`, and `LandQi` caches invalidated and synchronized across world mutations.
**ADR Version**: `ADR-0002`: `2026-11-29`; `ADR-0008`: `2026-11-29`; `ADR-0011`: `2026-11-29`; `ADR-0012`: `2026-11-29`; `ADR-0014`: `2026-12-02`; `ADR-0016`: `2026-12-03`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: JSON deserialization parses numbers as `float`, so `WorldDB` integer-field normalization (`_AUCTION_INT_FIELDS`) must explicitly cast `"settled_season"` back to `int` (`ADR-0011`). All static caches keyed by `GameData` or `WorldDB` instance IDs must verify `is_instance_id_valid()` and `is_same()` to prevent recycled-ID aliasing across test suites and sessions. Never call `gd.freeze()` on shallow clones of `TestFixtures.game_data()`.

**Control Manifest Rules (this layer)**:
- Required: Hash keyed RNG streams with unambiguous entity/slot keys (`ADR-0002`, `ADR-0016`); maintain bit-identical `WORLD_SIM_FORCE_GDSCRIPT=1` GDScript/native parity and propagate native failures instead of silent partial-tick truncation (`ADR-0014`, `ADR-0015`); keep `WorldDB` secondary indexes (`inheritance_index`, `_inh_by_master`) and integer coercion (`_AUCTION_INT_FIELDS`) exact across cold/incremental paths and JSON round-trips (`ADR-0011`, `ADR-0014`); keep static per-`gd`/per-`db` caches validated by `is_instance_id_valid`/`is_same` and invalidated on every place/work/scar/ruin mutation; keep deterministic tie-breakers (`_other` partner ID) on tie eviction (`ADR-0002`).
- Forbidden: Never hash `c.realm_index` instead of `slot_k` when a non-`"avatar"` `slot_key_override` is supplied; never silently return `{"ok": true}` after a mid-tick native `step_s2_people_batch` failure; never leave `TalentPlace` `place_q`, `WorldSimBackend` geo cache, `MapProduction` herb breakdowns, or `GreatProjects` `place_density_min` eligibility stale after mutations; never open hardcoded manifest paths via `FileAccess` without a DI seam in testable world modules.
- Guardrail: `WorldTicker.tick()` stays `<= 150 ms` mean / `<= 250 ms` p99 at 5,000 cultivators (`S6 <= 20 ms`, `S8b <= 7 ms` p95); `DaoWay` load/index remains `< 15 ms` and `<= 4 MB` RAM (`ADR-0014`, `ADR-0016`).

---

## Acceptance Criteria

*From full-codebase code review (`lane3.md`, `lane4.md`) mapped to `ADR-0002`, `ADR-0011`, `ADR-0014`, and `ADR-0016`:*

- [x] **AC-1: `DaoWay` Glimpse Slot Keying & Deterministic `TieTick` Eviction (`TR-sim-001`, `TR-dao-001`)**: `DaoWay.roll_glimpse_offer()` (`src/gameplay/dao/dao_way.gd:1436-1497`) hashes `slot_k` rather than `c.realm_index` for all non-`"avatar"` `slot_key_override` values (preserving byte-identical streams when `slot_key_override == ""` or `"avatar"`, while distinct custom overrides produce distinct deterministic streams), and `TieTick._evict_to_limit()` (`src/gameplay/relationships/tie_tick.gd:219-222`) breaks `(evict_s, _set_of)` ties deterministically by ascending partner ID (`_other`), matching `Ties.room()`.
- [x] **AC-2: `WorldTicker` Native Failure Propagation, `_settled_cache` `hidden` Tracking & `S4b_beasts` Resolution (`TR-world-003`, `TR-sim-001`)**: `WorldTicker._run_s2_people_native()` (`src/gameplay/world/world_ticker.gd:1616-1619`) propagates segment 2+ `step_s2_people_batch` empty/error returns as an explicit failure (`push_error` + `{"ok": false}` / non-truncating handling) instead of silently breaking and returning `{"ok": true}`; `_settled_cache` (`L2351-2383`) reflects `hidden` flag flips even at constant place count; and `S4b_beasts` (`L959-963`) is either implemented with deterministic wild-beast refill or formally resolved/documented via an `ADR-0014` note so the trace stub is no longer an undocumented gap.
- [x] **AC-3: `WorldDB` Auction Int Normalization & `inheritance_index` / `_inh_by_master` Consistency (`TR-save-001`, `TR-world-002`)**: `WorldDB._AUCTION_INT_FIELDS` (`src/gameplay/world/world_db.gd:3041-3044`) includes `"settled_season"` so auction JSON round-trips preserve `int` typing; `WorldDB.inheritance_index` (`L2163`) defaults omitted `"alive"` to `true` matching `living()` / `_note_person` / `_note_tie_write`; and `_note_tie_remove()` (`L2613-2625`) cleans up `_inh_by_master` whenever a `su_do` tie is removed.
- [x] **AC-4: World Cache Invalidation, Keying, `lazy_pv` Breakdown Sync & `LandQi` `linh_mach_cu` Parity (`TR-sim-001`, `TR-config-001`)**: `TalentPlace.season_ctx()` (`talent_place.gd:231-292`) honors caller-supplied `q_cache`; `MapWorks.build`/`upkeep` (including `place.site["works_prod"]`), `Discovery.discover`, `MapChange.scar`, and `CaveAbode._npc_ruin` (plus `WorldSimBackend.invalidate_geo_cache(db)`) call `TalentPlace.invalidate_place_q()`; `CaveAbode._grid` (`cave_abode.gd:863`) is keyed by `gd` with `is_instance_id_valid`/`is_same`; `GreatProjects._eligible_kinds_cached()` (`great_projects.gd:1352,1378,1434`) re-evaluates/invalidates mutable `place_density_min` and validates `db_id`/`gd_id` with `is_same`, while `_ensure_stage_manifest_loaded()` (`L4740`) accepts an injectable manifest loader/path seam; `MapProduction._season_native()` (`map_production.gd:740-782`) keeps `local["last_herbs"]` and `herb_site["by_good"]` synchronized under `lazy_pv = true`; and `LandQi.land_match_total_ctx()` (`land_qi.gd:157-201`) forwards `db`/`place_id` so Great Projects `linh_mach_cu` layer-2 push matches `land_match()` and `land_match_total()`.

---

## Implementation Notes

*Derived from `lane3.md`, `lane4.md`, `ADR-0002`, `ADR-0011`, `ADR-0014`, and `ADR-0016`:*

- **`DaoWay.roll_glimpse_offer()` (`src/gameplay/dao/dao_way.gd:1436-1497`):**
  - Lines `1439-1442`, `1471-1474`, and `1494-1497` branch `if slot_k == AVATAR_GLIMPSE_KEY` and fall back to hashing `c.realm_index` in the `else` branch. Replace `str(c.realm_index)` in the non-avatar branch with `slot_k` (since `glimpse_slot_key(c, gd)` already returns the canonical realm key when `eff_slot_override == ""`, verify default offers remain bit-identical for existing seeds).
- **`WorldTicker` (`src/gameplay/world/world_ticker.gd`):**
  - `_run_s2_people_native()` (`L1616-1619`): when `seg_count > 0` and `step_s2_people_batch` returns `{}` (or invalid/truncated response), log `push_error` and return `{"ok": false, "error": "s2_native_segment_failed", "resume_idx": resume_idx}` so the caller never silently drops the remainder of the living population.
  - `_settled_cache` (`L90`, `L2351-2383`): track a `hidden` mutation counter (or hash/count of visible settled places / invalidation hook from `Discovery.discover`) rather than keying solely on total place count `db.count("places")`.
  - `S4b_beasts` (`L959-963`): check `design/gdd/living-world-tick.md` and `ADR-0014` for whether S4b wild-beast refill has an active GDD rule or was intentionally subsumed by `BeastKeeper`/worldgen; if deferred or intentionally a no-op, record the decision formally via `/architecture-decision` (`ADR-0014` amendment) and document the rationale inline rather than leaving an unexplained empty stub.
- **`WorldDB` (`src/gameplay/world/world_db.gd`):**
  - Add `"settled_season"` to `_AUCTION_INT_FIELDS` (`L3041-3044`) so `WorldTicker._prune_old_auctions()` (`world_ticker.gd:2757`) always receives an `int` after save/load.
  - At `L2163` (`inheritance_index` cold build), change `if not bool(p.get("alive", false)):` to `if not bool(p.get("alive", true)):` to match every other `WorldDB` index (`L776, 1566, 1756, 1774, 2181, 2436, 2591`).
  - At `L2613-2625` (`_note_tie_remove`), when removing a tie containing `"su_do"`, remove the disciple from `_inh_by_master[master_id]` (and erase empty arrays/entries) symmetrically with `_note_tie_write` (`L2581-2592`).
  - **ADR Update Note:** `WorldDB.evict_all_caches()` (`world_db.gd:1432-1448`) currently statically couples `WorldDB` to 14 higher-level modules (`lane3.md` §4.1). If introducing an observer/eviction-callback registry on `WorldDB` (either here or coordinated with Story 001/005), document the teardown contract via `/architecture-decision` against `ADR-0014` / `ADR-0011`.
- **Cache Invalidation & Parity Fixes:**
  - `TalentPlace.season_ctx(gd, db, q_cache)` (`src/gameplay/world/talent_place.gd:231-292`): when caller passes a non-null `q_cache` `Dictionary`, read from and populate `q_cache` instead of returning `_place_q_world[db_id]`; keep static world cache only when `q_cache == null`.
  - Call `TalentPlace.invalidate_place_q(db, place_id)` at:
    * `MapWorks.build()` (`src/gameplay/world/map_works.gd:249`)
    * `MapWorks.upkeep()` when a work fades (`src/gameplay/world/map_works.gd:314-317`), and also update `place.site["works_prod"]`
    * `Discovery.discover()` when activating layer 3 (`src/gameplay/world/discovery.gd:201`)
    * `MapChange.scar()` (`src/gameplay/world/map_change.gd:132`)
    * `CaveAbode._npc_ruin()` on ruin reuse (`src/gameplay/world/cave_abode.gd:910-915`), plus `WorldSimBackend.invalidate_geo_cache(db)`.
  - `CaveAbode._grid` (`src/gameplay/world/cave_abode.gd:863, 873-874`): replace the unkeyed singleton `_grid` with a bounded per-`gd_id` cache validated by `is_instance_id_valid(gd_id)` and `is_same(entry.gd, gd)` (or clear on `gd` mismatch).
  - `GreatProjects` (`src/gameplay/world/great_projects.gd`):
    * `_eligible_kinds_cached()` (`L1352, 1378, 1434`): validate cached `db_id`/`gd_id` using `is_instance_id_valid` + `is_same`; evaluate `place_density_min` (`L4437-4438`) against live `float(place.get("density", 0.0))` outside the static eligibility cache (or invalidate the place entry on `MapChange.scar`).
    * `_ensure_stage_manifest_loaded()` (`L4740-4742`): accept an optional injectable `manifest_loader: Callable` / `manifest_path: String = STAGE_MANIFEST_PATH` seam (with reset helper for tests) and reconcile the header docstring at `L9` so it accurately reflects `assets/map/` manifest loading vs `assets/data/` `DataRegistry` exclusivity.
  - `MapProduction._season_native()` (`src/gameplay/world/map_production.gd:740-782`): when `lazy_pv == true`, either record deferred place-herb outputs and flush them in `Provinces.flush_values(db)` (or a paired `MapProduction.flush_place_breakdowns(db)` called from `WorldDB.to_dict()` / `Provinces.flush_values()`), or update `loc["last_herbs"]` and `hsite["by_good"]` directly so UI/save reads never see stale herb breakdowns.
  - `LandQi.land_match_total_ctx()` (`src/gameplay/world/land_qi.gd:157-201`): add optional `db: WorldDB = null, place_id: String = ""` parameters and pass them through to `MapWorks.match_gain(gd, qi, c, db, place_id)`, updating callers that have `db`/`place_id` in hand so `linh_mach_cu` bonuses apply identically across `land_match`, `land_match_total`, and `land_match_total_ctx`.
  - `TieTick._evict_to_limit()` (`src/gameplay/relationships/tie_tick.gd:219-222`): update comparator to break ties by `_other(rec_a, pid) < _other(rec_b, pid)` when `evict_s` and `_set_of` are equal, matching `Ties.room()` (`ties.gd:254`).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Stories 001–005: `CaveAbode.npc_season` `PackedByteArray` COW `_purse_dirty` write-loss fix, `world_core` C++17 bounds/null-deref fixes (`step_money_npcs`, `step_sect_attitudes`, `set_event_seed`, `NativeDaoDoTree::bake`), `WorldSimCore`/`NativeDaoDoTree` thread-safety, `WorldDB.evict_all_caches()` rollout to `MapChange`/`MarketPavilion`/`SectPolitics`/`EventConditions`, `WorldDB` `peek_record` migrations in `WorldTicker`/`CaveAbode`/`Inheritance`, `Ties`/`TieTick` in-place `rec.pin` cloning, `Formations`/`Alchemy`/`MoneyLedger`/`MarketAuctions` Formula F8 fixes, and Foundation/Core kernel bugs (`BeastKeeper`, `StatSheet`, `ItemCard`, `LinhCan`).
- Story 007: `GameSession`, `GameQuery`, `Advisor`, `StateSnapshot`, `RatingService` pure-peek, Debug Terminal, and `LlmClient`/`LlmService` fixes.
- Stories 008–009: Map terrain shader, `TerrainView`/`MapView`, `BackgroundCall`/audio, and UI/L10n/Tooltip/AccessKit fixes.
- Story 010: Full native rebuilds and end-to-end parity/fuzz/crawl regression gate.

---

## Files

*Expected code and test files:*

- `src/gameplay/dao/dao_way.gd` (modify — hash `slot_k` for non-`"avatar"` `slot_key_override` in `roll_glimpse_offer()`)
- `src/gameplay/world/world_ticker.gd` (modify — propagate S2 segment 2+ native failure, track `hidden` in `_settled_cache`, resolve/document `S4b_beasts`)
- `src/gameplay/world/world_db.gd` (modify — add `"settled_season"` to `_AUCTION_INT_FIELDS`, align `inheritance_index` omitted-`"alive"` default, clear `_inh_by_master` in `_note_tie_remove`)
- `src/gameplay/world/talent_place.gd` (modify — honor caller-supplied `q_cache` in `season_ctx()`)
- `src/gameplay/world/map_works.gd` (modify — call `TalentPlace.invalidate_place_q` in `build()` and `upkeep()` fade + sync `place.site["works_prod"]`)
- `src/gameplay/world/discovery.gd` (modify — call `TalentPlace.invalidate_place_q` on layer-3 activation; invalidate `_settled_cache` if needed)
- `src/gameplay/world/map_change.gd` (modify — call `TalentPlace.invalidate_place_q` in `scar()`)
- `src/gameplay/world/cave_abode.gd` (modify — call `TalentPlace.invalidate_place_q` and `WorldSimBackend.invalidate_geo_cache` in `_npc_ruin()`, key `_grid` by `gd`)
- `src/gameplay/world/great_projects.gd` (modify — dynamic `place_density_min` check & `is_same` in `_eligible_kinds_cached()`, DI seam for `STAGE_MANIFEST_PATH`)
- `src/gameplay/world/map_production.gd` (modify — synchronize/flush `local["last_herbs"]` and `herb_site["by_good"]` under `lazy_pv = true`)
- `src/gameplay/world/land_qi.gd` (modify — forward `db`/`place_id` for `linh_mach_cu` in `land_match_total_ctx()`)
- `src/gameplay/relationships/tie_tick.gd` (modify — add partner-ID `_other` tie-breaker in `_evict_to_limit()`)
- `tests/unit/world/world_sim_dao_way_and_cache_invalidation_test.gd` (new — GdUnit4 suite covering AC-1 through AC-4)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: `DaoWay.roll_glimpse_offer()` custom `slot_key_override` & `TieTick._evict_to_limit()` deterministic tie-breaker
  - Given: A character at realm `r = 1` with fixed `game_seed`, plus a person with excess soft ties sharing identical `(evict_s, _set_of)` scores in two different insertion orders.
  - When: Calling `DaoWay.roll_glimpse_offer()` with `slot_key_override = ""`, `"avatar"`, `"quest_alpha"`, and `"quest_beta"`, and running `TieTick._evict_to_limit()` on both insertion orders.
  - Then: `""` matches baseline realm offers; `"quest_alpha"` and `"quest_beta"` produce distinct, reproducible offers that do not collapse to `c.realm_index`; and `_evict_to_limit()` evicts the exact same tie regardless of input order, matching `Ties.room()` partner-ID tie-breaking.
  - Edge cases: `slot_key_override = "avatar"` preserves existing avatar stream; empty tie list or exactly-at-limit tie list performs zero evictions.
- **AC-2**: `WorldTicker` S2 segment failure propagation, `_settled_cache` `hidden` invalidation & `S4b_beasts` status
  - Given: A `WorldDB` with living cultivators across a sect-leader death checkpoint (forcing multi-segment S2 execution) and a settled place whose `"hidden"` flag flips from `true` to `false` without changing `db.count("places")`.
  - When: Injecting/simulating an empty `{}` return from `step_s2_people_batch` on segment 2+, and querying settled places before and after flipping `"hidden"`.
  - Then: `_run_s2_people_native()` returns `ok: false` (never silently returning `ok: true` with skipped NPCs); `_settled_cache` immediately reflects the newly revealed place; and `S4b_beasts` matches its documented/implemented behavior in `trace` and `ADR-0014`.
  - Edge cases: Segment 1 failure (`seg_count == 0`) still returns `ok: false` cleanly; flipping `"hidden"` back to `true` removes the place from `_settled_cache`.
- **AC-3**: `WorldDB` `"settled_season"` int coercion & `inheritance_index` / `_inh_by_master` invariants
  - Given: An auction record with `"settled_season": 42` round-tripped through `JSON.stringify` / `JSON.parse_string` -> `WorldDB.from_dict()`, a person record omitting `"alive"` before cold `inheritance_index` build, and an active `su_do` tie removed via `db.remove("ties", tid)`.
  - When: Reading `typeof(auc["settled_season"])`, querying `inheritance_index` cold vs incremental, and inspecting `_inh_by_master` after `su_do` removal.
  - Then: `typeof(auc["settled_season"]) == TYPE_INT`; person omitting `"alive"` is included consistently in cold and incremental `inheritance_index`; and `_inh_by_master` contains no stale disciple ID after `su_do` tie removal.
  - Edge cases: Removing the last disciple of a master leaves no orphan empty entry; removing a non-`su_do` tie does not disturb `_inh_by_master`.
- **AC-4**: Cache invalidation (`TalentPlace`, `CaveAbode`, `GreatProjects`), `MapProduction` `lazy_pv` breakdown sync & `LandQi.land_match_total_ctx` `linh_mach_cu`
  - Given: Warm `TalentPlace` `place_q` cache, a custom caller `q_cache` dict, two distinct `GameData` instances for `CaveAbode._grid` and `GreatProjects._eligible_kinds_cached`, a place scarred by `MapChange.scar()` dropping below `place_density_min`, a `MapProduction._season_native(..., lazy_pv = true)` run, and a place with a completed `linh_mach_cu` Great Project.
  - When: Triggering `MapWorks.build`, `MapWorks.upkeep` fade, `Discovery.discover` (layer 3), `MapChange.scar`, `CaveAbode._npc_ruin`, `TalentPlace.season_ctx(gd, db, custom_q_cache)`, `GreatProjects.eligible_kinds()` with injected manifest loader, `MapProduction._season_native()` + flush, and `LandQi.land_match_total_ctx(gd, place, c, db, place_id)`.
  - Then: `custom_q_cache` is populated and used; every mutation invalidates stale `place_q` (and `works_prod` / geo cache where applicable); `CaveAbode._grid` does not alias across distinct `GameData` instances; scarred place below `place_density_min` is no longer eligible; injected manifest path works without touching disk; `local["last_herbs"]` and `herb_site["by_good"]` match the GDScript oracle; and `LandQi.land_match_total_ctx()` equals `LandQi.land_match_total()` with `linh_mach_cu` active.
  - Edge cases: `q_cache == null` still uses world cache; `db == null` in `LandQi.land_match_total_ctx()` gracefully omits `linh_mach_cu` without error.

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Automated GdUnit4 unit suite: `python -I tools/run-tests-balanced.py tests/unit/world/world_sim_dao_way_and_cache_invalidation_test.gd tests/unit/world/world_db_hardening_test.gd tests/unit/world/world_core_native_parity_test.gd tests/unit/dao/dao_way_test.gd` (exit code `0`, `0` failures, `0` orphans)
- Parse check on all modified `.gd` files via `godot --headless --path . -s res://.claude/scripts/godot-parse-check.gd -- <file>`
- Native/GDScript parity check (`WORLD_SIM_FORCE_GDSCRIPT=1` vs default native)

**Status**: [x] Verified via Story 010 GdUnit4 & `WORLD_SIM_FORCE_GDSCRIPT=1` parity gate (2026-12-04; see `production/qa/code-review-remediation-gate.md`)

---

## Dependencies

- Depends on: None (coordinate with Stories 001–005 on shared `world_db.gd` / `cave_abode.gd` / `tie_tick.gd` edits to avoid merge conflicts; `WorldDB.evict_all_caches()` architecture coordinated with Story 005 if refactored)
- Unlocks: `production/epics/code-review-remediation/story-010-remediation-e2e-parity-and-regression-gate.md`
