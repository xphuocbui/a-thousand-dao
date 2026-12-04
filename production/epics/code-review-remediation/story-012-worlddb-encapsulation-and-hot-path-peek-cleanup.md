# Story 012: `WorldDB` Encapsulation, Hot-Path `peek_record` Cleanup & Secondary-Index Hygiene

> **Epic**: Code Review Remediation (`code-review-remediation`)
> **Status**: Done
> **Layer**: Foundation / Feature
> **Type**: Logic
> **Estimate**: M (1.0 / 1.5 / 2.5 d)
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-04

## Context

**GDD**: `design/gdd/world-database.md` (`AC-WD-17`), `design/gdd/living-world-tick.md`, `design/gdd/relationships.md`, `design/gdd/quests.md`, `design/gdd/guidance-layer.md`
**Requirement**: `TR-world-001`, `TR-world-002`, `TR-world-003`, `TR-world-004`, `TR-items-001`, `TR-session-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0014: World Scale and Simulation Budget`, `ADR-0006: GameSession Facade`, `ADR-0011: Save Format and WorldDB Persistence`
**ADR Decision Summary**: Restores strict `WorldDB` read/write and encapsulation discipline by converting 35+ read-only `db.get_record("people", ...)` calls to non-dirtying `db.peek_record("people", ...)`, fixing live in-place `rec.pin` mutations before `db.put("ties", ...)`, eliminating unindexed full-table `people` scans in `event_context.gd` and `quest_rules.gd`, and replacing 37+ cross-file `db._*` private field accesses/mutations (plus `WorldDB.evict_all_caches`'s upward dependency inversion) with clean public `WorldDB` APIs.
**ADR Version**: `ADR-0014`: `2026-12-02`; `ADR-0006`: `2026-11-29`; `ADR-0011`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: In Godot 4.7.1, `PackedByteArray` and `PackedFloat64Array` are copy-on-write value types; any `WorldDB` SoA accessor returning packed buffers for bulk read loops must clearly separate read-only views from mutating writeback helpers (assigning mutated packed arrays back onto `WorldDB` or mutating inside `WorldDB` methods directly) so COW write-loss bugs like `CaveAbode`'s `_purse_dirty` defect cannot recur (`docs/engine-reference/godot/current-best-practices.md`).

**Control Manifest Rules (this layer)**:
- Required: Route hot lookups through `WorldDB` secondary indexes (`living()`, `items_of()`, `ties_of*()`, `tie_between()`, `hook_ties()`, `children_of()`, `events_of()`, `living_colony_holders()`); use `WorldDB.peek_record("people", pid)` for read-only lookups (no `_s2_dirty` / `_colony_dirty_ids` barriers); use `WorldDB.get_record("people", pid)` or `mark_s2_dirty()` whenever mutating People Sim SoA fields; keep `GameQuery`/`Advisor` reads side-effect-free (`ADR-0006`).
- Forbidden: Never use `get_record("people", pid)` in hot read-only loops where `peek_record("people", pid)` applies; never mutate People Sim SoA fields on a record read via `peek_record("people", pid)`; never mutate `owner_id` (on `"items"`) or `a`/`b`/`pin` (on `"ties"`) in place on a live `WorldDB` `Dictionary` before `db.put()`; never scan `all("people")` or `find("people", ...)` for living-only filters inside per-season or frequent queries.
- Guardrail: `WorldTicker.tick()` `<= 150 ms` mean / `<= 250 ms` p99 at `5,000` cultivators; `WorldDB` warm indexed lookups `< 2.5×` across `10×` world scale and `D = 45,000` dead-record bloat (`AC-WD-17`); `S8b TieTick.run <= 7 ms` p95; `S3 Sects <= 8 ms` mean.

---

## Acceptance Criteria

*From full-codebase code review findings (Lanes 1, 3, 4, 5) against `ADR-0014` and `ADR-0006`:*

- [x] **Convert All 35+ Read-Only `db.get_record("people", ...)` Calls to `db.peek_record("people", ...)` (`TR-world-002`, `TR-session-001`)**: All verified read-only `"people"` lookups across `world_ticker.gd`, `cave_abode.gd`, `inheritance.gd`, `beast_keeper.gd`, `npc_traits.gd`, `insect_colony_keeper.gd`, `karmic_rules.gd`, `event_store.gd`, `ties.gd`, `diagrams.gd`, `interaction_rules.gd`, `quest_rules.gd`, `quest_board.gd`, `market_barter.gd`, `game_query.gd` (25 sites), and `advisor.gd` (4 sites) use `db.peek_record("people", ...)` so read-only paths never mark `_s2_dirty` or `_colony_dirty_ids`; any read-only call site needing live deferred purse balances reads through a pure non-mutating `WorldDB` purse helper instead of triggering a write barrier.
- [x] **Fix In-Place `rec.pin` Mutation Before `db.put("ties", ...)` & Eliminate Full `people` Scans (`TR-world-002`, `TR-world-004`)**: `ties.gd:338` and `tie_tick.gd:184` clone `rec["pin"]` onto a shallow record copy before calling `db.put("ties", ...)` so `_note_tie_write` observes pre- vs. post-mutation pin state even when `_tie_on == false`; `event_context.gd:25-33` replaces both `db.find("people", ...)` scans (and unguarded dot-accesses `p.alive`/`p.location_id`/`p.sect_id`) with `db.living()` / `sect.members` + `.get()`; `quest_rules.gd:439-442` (`direct_ties_of()`) replaces its O(N) `db.living()` master scan with O(degree) `db.ties_of(root_id)` / `inheritance_index` lookup; and `build_generator.gd:4050` + `terminal_views.gd:383` switch from `db.all("people")` to `db.living()`.
- [x] **Replace 37+ Direct `WorldDB._*` Private Field Accesses/Mutations with Public `WorldDB` APIs (`ADR-0014`)**: Every cross-file read and write of `WorldDB._*` private fields (`_tables`, `_living`, `_living_ok`, `_dead_uncompacted`, `_event_index`, `_owner_ix`, `_ix_on`, `_ord`, `_slots_on`, `_slot_ids`, `_person_slot`, `_purse_buf`, `_purse_dirty`, `_any_purse_dirty`, `_econ_mult`, `_econ_dirty`, `_kids_on`, `_kids_ix`, `_tie_on`, `_tie_ix`, `_claim_by_person`, `_inh_on`, `_inh_by_sect`, `_next_id`) across `world_money.gd`, `market_auctions.gd`, `market_eval.gd`, `money_ledger.gd`, `event_engine.gd`, `event_template_source.gd`, `world_ticker.gd`, `talent_place.gd`, `cave_abode.gd`, `rating_service.gd`, and `beast_keeper.gd` is replaced with explicit, documented public `WorldDB` methods; an automated static guard test asserts `0` external `db._` private accesses under `src/`.
- [x] **Bit-Identical Determinism & Zero Performance Regression (`TR-world-002`, `TR-sim-001`)**: 24-season seed-101 world ticks (`ratings=on` and `ratings=off`) remain bit-identical to baseline with `WorldTicker.tick()` `<= 150 ms` mean / `<= 250 ms` p99, `WORLD_SIM_FORCE_GDSCRIPT=1` native/GDScript parity intact, and `AC-WD-17` scale/bloat benchmarks remaining `< 2.5×`.

---

## Implementation Notes

*Estimate breakdown: Optimistic `1.0 d` / Expected `1.5 d` / Pessimistic `2.5 d` (M).*

- **ADR Consideration (`WorldDB.evict_all_caches` DIP Inversion):**
  - `world_db.gd:1432-1448` statically couples Foundation/World `WorldDB` to 14 higher-level gameplay/economy classes (`WorldSimBackend`, `BuildGenerator`, `WorldTicker`, `Provinces`, `ProvinceBuildings`, `WorldEconomy`, `SectWorks`, `TalentPlace`, `WorldMoney`, `InteractionService`, `MapProduction`, `GreatProjects`, `MarketAuctions`, `MarketEval`), and `world_db.gd:2799` statically calls `Provinces.flush_values(self)`.
  - If Track 1 has not already inverted this via a teardown callback registry (`WorldDB.register_evict_hook(key: StringName, cb: Callable)` + `WorldDB.register_flush_hook(...)`) or moved orchestration to `GameSession`, introduce the callback registry in this story and record an `ADR-0014` addendum via `/architecture-decision` if the public `WorldDB` lifecycle contract changes.
- **Exact Read-Only `get_record("people", ...)` -> `peek_record("people", ...)` Call Sites:**
  - **Lane 1:** `beast_keeper.gd:467, 913, 935, 1455` (`best_mount()` — called inside `StatSheet.build` / `build_numeric` / `build_combat`!), `1508, 2049`; `npc_traits.gd:2732` (`leader_pulls()` — S3 Sects hot path); `insect_colony_keeper.gd:215` (`has_pack_resonance()`), `1761`; `karmic_rules.gd:338, 351` (`heir_candidates()`).
  - **Lane 3:** `world_ticker.gd:395` (`met_list`), `933` (`parent_id`), `1160` (S8 event person), `1988`, `2116-2122`, `2493` (`_log`), `2526-2555` (`_is_newsworthy`), `2833` (`_prune_old_events`); `cave_abode.gd:582` (`npc_season` read-only alive check), `849` (`npc_ruins`); `inheritance.gd:63` (`master` lookup).
  - **Lane 4:** `event_store.gd:139, 157`; `ties.gd:168, 183, 321-350`; `diagrams.gd:736, 979, 991`; `interaction_rules.gd:485`; `quest_rules.gd:419-661`; `quest_board.gd:243`; `market_barter.gd:126`.
  - **Lane 5:** `game_query.gd` (25 sites including `L181, 2481, 2548, 2786, 3283, 3331, 3616, 3805, 5080, 5726, 6913, 7235`) and `advisor.gd` (4 sites: `L244, 3207, 3589, 5120`).
  - **Safety rule during migration:** Inspect each site's surrounding 20 lines to confirm it never mutates any field on the returned `Dictionary` (especially `linh_thach`, `age`, `realm_index`, `level`, `location_id`, `sect_id`, `alive`). If a read-only caller reads `p["linh_thach"]` while `_any_purse_dirty` may be true (e.g., `GameQuery` or `MoneyLedger.money_in_world()`), expose a pure `WorldDB.peek_purse(pid: String) -> float` that checks `_purse_dirty[slot]` and returns `_purse_buf[slot]` without mutating `p` or dirtying SoA.
- **In-Place `rec.pin` Fix (`ties.gd:338`, `tie_tick.gd:184`):**
  - Replace direct `rec.pin[kind] = pin_payload` / `rec.pin.erase(k)` with:
    ```gdscript
    var updated: Dictionary = rec.duplicate(false)
    var new_pin: Dictionary = (rec.get("pin", {}) as Dictionary).duplicate(false)
    # apply mutation to new_pin
    updated["pin"] = new_pin
    db.put("ties", updated)
    ```
  - This guarantees `WorldDB._note_tie_write()` can compare old vs. new `pin` entries and mark `_hook_dirty` reliably regardless of `_tie_on`.
- **Full-Scan Replacements:**
  - `event_context.gd:25-33`: replace `db.find("people", ...)` with `db.living()` filtered by `str(p.get("location_id", ""))` / `sect.get("members", [])` + `db.peek_record("people", id)`.
  - `quest_rules.gd:439-442`: in `direct_ties_of()`, query `db.ties_of(root_id)` / `db.inheritance_index()` for `su_do` / master-disciple edges instead of scanning all 5,000+ `db.living()` records.
- **Public `WorldDB` SoA / Index API Design (Replacing 37+ `db._*` Sites):**
  - Keep zero-allocation hot-path performance intact! In GDScript, returning an existing `Dictionary` or `Array` reference from a documented read-only getter (e.g., `living_table_view()`, `person_slots_view()`, `econ_mult_view()`, `has_dirty_purses()`, `clear_econ_dirty()`, `set_econ_mult(arr)`, `sync_and_get_purse(pid)`, `get_owner_items_map()`, `get_claim_by_person_map()`, `get_tie_index_ready()`, `get_inheritance_by_sect()`) adds negligible call overhead (~1 call per season loop, hoisted outside inner loops) while making `WorldDB` the single owner of its invariants and COW writebacks.
  - Specifically eliminate the 3 external private **writes** in `world_money.gd:623` (`db._econ_mult = PackedFloat64Array()`), `:766`, and `:1012` (`db._econ_dirty = false`), plus direct `db._purse_dirty` manipulation in `cave_abode.gd:589-593` and `talent_place.gd:88-94, 147-155, 375-392`.
  - Verify `world_ticker.gd:2684-2691, 2725-2781`, `market_auctions.gd`, `market_eval.gd`, `money_ledger.gd`, `event_engine.gd`, `event_template_source.gd`, `rating_service.gd:456`, and `beast_keeper.gd:1941` contain zero `_`-prefixed field accesses on `db`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Track 1 remediation stories (fixing `CaveAbode.npc_season` COW refund bug, `WorldMoney._heads_draw` `peek_record` mutation bug, `WorldDB.inheritance_index` omitted-`"alive"` & `_note_tie_remove` bug, `MarketPavilion`/`SectPolitics`/`EventConditions`/`MapChange` eviction hooks, and `GameSession` `new_game`/`load_dict`/`PREDELETE` eviction).
- [story-011-tr-realms-001-and-data-driven-config-cleanup.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/epics/code-review-remediation/story-011-tr-realms-001-and-data-driven-config-cleanup.md): `TR-realms-001` dynamic realm geometry, config externalization, and `RngUtils.chance` tightening.
- [story-013-mega-file-decomposition-and-stat-sheet-unification.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/epics/code-review-remediation/story-013-mega-file-decomposition-and-stat-sheet-unification.md): `StatSheet` unification, god-file decomposition, non-`WorldDB` private accesses (`CongPhap`/`NpcTraits`/`MapScreen`/`CastBuilds`/`Travel`), dead code, and `##` doc comments.
- [story-014-ui-l10n-ime-polish-and-zero-test-coverage-expansion.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/epics/code-review-remediation/story-014-ui-l10n-ime-polish-and-zero-test-coverage-expansion.md): UI L10n/IME polish and zero-test coverage expansion.

---

## Files

*Expected code and test files:*

- `src/gameplay/world/world_db.gd` (modify — add documented public read-only/SoA/index/purse APIs, `peek_purse()`, and optional eviction-hook registry)
- `src/gameplay/world/world_ticker.gd`, `cave_abode.gd`, `inheritance.gd`, `talent_place.gd` (modify — `peek_record` + public `WorldDB` APIs)
- `src/gameplay/character/beast_keeper.gd`, `npc_traits.gd`, `insect_colony_keeper.gd`, `src/gameplay/meta/karmic_rules.gd` (modify — `peek_record` + `has_dirty_purses()`)
- `src/gameplay/relationships/ties.gd`, `tie_tick.gd` (modify — `peek_record` + clone `rec.pin` before `db.put`)
- `src/gameplay/events/event_store.gd`, `event_context.gd`, `event_engine.gd`, `event_template_source.gd` (modify — `peek_record`, remove `db.find("people", ...)`, public `WorldDB` APIs)
- `src/gameplay/quests/quest_rules.gd`, `quest_board.gd`, `src/gameplay/crafting/diagrams.gd`, `src/gameplay/interaction/interaction_rules.gd`, `src/gameplay/build/build_generator.gd` (modify — `peek_record`, replace O(N) `living()`/`all()` scans)
- `src/gameplay/economy/world_money.gd`, `market_auctions.gd`, `market_eval.gd`, `market_barter.gd`, `money_ledger.gd` (modify — `peek_record` + replace `db._*` accesses/writes)
- `src/gameplay/combat/ranking/rating_service.gd` (modify — replace `_db._living` with public `WorldDB` API)
- `src/gameplay/session/game_query.gd`, `advisor.gd`, `src/debug_terminal/terminal_views.gd` (modify — `peek_record` + `db.living()`)
- `tests/unit/world/world_db_encapsulation_and_peek_test.gd` (new — static guard for zero external `db._`, non-dirtying `peek_record` checks, cold-index `ties.pin` hook-dirty regression, and `direct_ties_of` / `event_context` parity tests)

---

## QA Test Cases

*Written for Logic verification — automated GdUnit4 specs:*

- **AC-1**: Read-only `"people"` lookups never dirty `WorldDB` SoA or colony caches (`TR-world-002`, `TR-session-001`)
  - Given: A seeded `WorldDB` with warmed People Sim SoA (`ensure_people_soa()`) and clean dirty flags (`_s2_dirty` empty, `_colony_dirty_ids` empty).
  - When: Invoking `BeastKeeper.best_mount()`, `NpcTraits.leader_pulls()`, `InsectColonyKeeper.has_pack_resonance()`, `KarmicRules.heir_candidates()`, `CaveAbode.npc_ruins()`, `Inheritance` master lookup, `Ties` read queries, `QuestRules` queries, `GameQuery.*`, and `Advisor.*`.
  - Then: Zero People Sim SoA slots are marked dirty, `_colony_dirty_ids` remains empty, `to_dict()` is unchanged before/after, and `WorldDB.peek_purse()` reflects dirty `_purse_buf` balances without mutating records.
  - Edge cases: Unknown `pid` returns `{}` cleanly; dirty `_purse_buf` value read via `peek_purse()` matches `sync_purse()` value without clearing `_purse_dirty`.
- **AC-2**: Cold-index `ties.pin` update marks `_hook_dirty` & indexed `event_context` / `quest_rules` parity (`TR-world-002`, `TR-world-004`)
  - Given: A `WorldDB` where `_tie_on == false` (cold tie index) containing a hook-eligible tie, plus a populated world with living and dead NPCs and master-disciple ties.
  - When: Adding a pin via `ties.gd` and expiring/erasing a pin via `tie_tick.gd`; calling `EventContext` queries and `QuestRules.direct_ties_of(root_id)`.
  - Then: The original `rec.pin` dictionary reference is never mutated in place prior to `db.put("ties", ...)`, `db.take_hook_dirty()` includes both endpoints, `EventContext` excludes dead stubs and handles records missing optional keys without crashing, and `QuestRules.direct_ties_of()` returns identical results without scanning all `db.living()`.
  - Edge cases: `rec` missing `"pin"` key; `root_id` with zero ties; `sect` with empty `members`.
- **AC-3**: Zero external `WorldDB._*` private-field accesses across `src/` (`ADR-0014`)
  - Given: All `.gd` source files under `src/` excluding `src/gameplay/world/world_db.gd`.
  - When: Running a static regex/token check in `world_db_encapsulation_and_peek_test.gd` scanning for `(?:\b_?db|world_db)\._[A-Za-z0-9_]+`.
  - Then: Match count is strictly `0`, and `WorldMoney`, `MarketAuctions`, `MarketEval`, `MoneyLedger`, `WorldTicker`, `TalentPlace`, `CaveAbode`, `RatingService`, `BeastKeeper`, `EventEngine`, and `EventTemplateSource` pass all existing unit/integration suites via the new public `WorldDB` APIs.
  - Edge cases: `WorldMoney` deferred-purse & econ-mult cycle followed by `CaveAbode.npc_season` and `MoneyLedger.check()` preserves exact stone conservation (`0.0` drift).
- **AC-4**: Bit-identical determinism & `WorldTicker` / `AC-WD-17` performance preservation (`TR-sim-001`, `TR-world-002`)
  - Given: Seed `101` 5,000-cultivator world.
  - When: Running `world_db_hardening_test.gd`, `world_core_native_parity_test.gd`, `world_db_scale_bloat_bench.gd`, and `world_ticker_profile.gd` (`ratings=on` & `WORLD_SIM_FORCE_GDSCRIPT=1`).
  - Then: State hashes remain bit-identical across native and GDScript oracle paths, `WorldTicker.tick()` stays `<= 150 ms` mean / `<= 250 ms` p99, and `AC-WD-17` scaling ratios remain `< 2.5×`.
  - Edge cases: Dead-record bloat `D = 45,000` with S11 compaction enabled.

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Automated GdUnit4 unit & integration suites: `python -I tools/run-tests-balanced.py tests/unit/world/world_db_encapsulation_and_peek_test.gd tests/unit/world/world_db_hardening_test.gd tests/unit/world/world_core_native_parity_test.gd tests/unit/relationships tests/unit/quests tests/unit/economy tests/unit/session/session_reads_test.gd` (exit code `0`, `0` failures, `0` orphans)
- Performance verification: `world_db_scale_bloat_bench.gd` (`AC-WD-17 < 2.5×`) and `world_ticker_profile.gd` (`<= 150 ms` mean / `<= 250 ms` p99)
- Parse check on `world_db.gd` and all modified `.gd` files

**Status**: [x] Verified via Story 010 gate (`0` external `WorldDB._*` accesses, `AC-WD-17` pass, `WORLD_SIM_FORCE_GDSCRIPT=1` bit-identical; see `production/qa/code-review-remediation-gate.md`).

---

## Dependencies

- Depends on: Track 1 remediation stories fixing `CaveAbode.npc_season` COW write-loss, `WorldMoney._heads_draw` `peek_record` mutation, `WorldDB.inheritance_index`, and cache-eviction gaps (avoids conflicting edits in `world_db.gd`, `cave_abode.gd`, and `world_money.gd`).
- Unlocks: [story-013-mega-file-decomposition-and-stat-sheet-unification.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/epics/code-review-remediation/story-013-mega-file-decomposition-and-stat-sheet-unification.md) (clean `WorldDB` boundaries simplify extracting `WorldTicker` and `MarketAuctions` sub-modules).
