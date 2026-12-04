# Story 013: `StatSheet` Pipeline Unification, Companion Cycle Break, Mega-File Decomposition & Dead-Code / Doc-Comment Cleanup

> **Epic**: Code Review Remediation (`code-review-remediation`)
> **Status**: Done
> **Layer**: Core / Feature / Application / Presentation
> **Type**: Logic
> **Estimate**: L (1.5 / 2.5 / 4.0 d)
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-04

## Context

**GDD**: `design/gdd/character-stats.md`, `design/gdd/modifiers.md`, `design/gdd/dao-do.md`, `design/gdd/great-projects.md`, `design/gdd/market.md`, `design/ux/hud.md`
**Requirement**: `TR-stats-001`, `TR-modifiers-001`, `TR-session-001`, `TR-world-002`, `TR-world-003`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0013: StatSheet and Provider Interface`, `ADR-0006: GameSession Facade`, `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`, `ADR-0014: World Scale and Simulation Budget`
**ADR Decision Summary**: Eliminates `StatSheet`'s three duplicated 8-phase pipelines (and the resulting parity/encapsulation bugs) via a shared phase runner and typed sink API, breaks the `BeastKeeper` <-> `InsectColonyKeeper` circular runtime `load()` via shared `CompanionRules`, removes gameplay reads of `ui_windows` config and remaining cross-class private accesses, decomposes top mega-files into cohesive `RefCounted` collaborators while preserving every public facade, removes verified dead code, and brings public API `##` doc-comment coverage to `100%`.
**ADR Version**: `ADR-0013`: `2026-11-29`; `ADR-0006`: `2026-11-29`; `ADR-0012`: `2026-11-29`; `ADR-0014`: `2026-12-02`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Splitting `RefCounted` helpers in Godot 4.7.1 must avoid introducing cyclic `class_name` back-pointers (`ADR-0001`), preserve typed-return method overrides with explicit `return` statements (`docs/engine-reference/godot/current-best-practices.md`), and keep `NOTIFICATION_PREDELETE` inline cleanup safe (no method calls or lambdas on `self` inside `PREDELETE`, as established in `game_session.gd:9810-9830`). Avoid `preload` cycles between new sub-modules and their parent facade.

**Control Manifest Rules (this layer)**:
- Required: Preserve `StatSheet`'s strict 8-phase acyclic build order (`(1)` Roots/Đạo Đồ -> `(2)` Progression Edges -> `(3)` Abode/Formations -> `(4)` Traits/Tribulation -> `(5)` Techniques -> `(6)` Capabilities/Ties/Quests/Interactions/Sects -> `(7)` Controlled Worn Artifacts/Sets -> `(8)` Post-pass `sheet_from`, `#39` The Way, Beasts, Talismans) with integer-grid quantization and `0.000` numeric parity; keep `GameSession`, `GameQuery`, `Advisor` as thin, pure-peek-compliant facades; keep all gameplay modules strictly free of `src/ui/` and `ui_windows` config; document 100% of public APIs with `##` doc comments (`AGENTS.md`).
- Forbidden: Never introduce a dynamic `@abstract StatProvider` registry replacing explicit phase ordering (`ADR-0013`); never cache mutable `StatSheet` on `Character` or across turns; never add `static var` caches to `GameQuery`/`Advisor`; never read `ui_windows` or `src/ui/` from `src/gameplay/`; never weaken `ui_frontend_rule_test.gd` allowlists when splitting `GameSession` or `MapScreen`.
- Guardrail: `StatSheet.build()` `< 0.5 ms`; `StatSheet.build_numeric()` `<= 135.3 us/NPC` with `0.000` diff; `WorldTicker.tick()` `<= 150 ms` mean / `<= 250 ms` p99; `MapScreen` main-thread frame time `<= 16.7 ms`.

---

## Acceptance Criteria

*From full-codebase code review findings (Lanes 1–6) against `AGENTS.md`, `ADR-0013`, `ADR-0006`, `ADR-0012`, and `ADR-0014`:*

- [x] **Unify `StatSheet`'s 3 Duplicated 8-Phase Pipelines & Eliminate Private `sheet._*` Breaches (`TR-stats-001`, `TR-modifiers-001`)**: `StatSheet.build()`, `build_numeric()`, and `_build_combat_pre_item_into()` share one unified 8-phase runner backed by a typed sink interface (`add_numeric_mod()`, `add_scoped_combat_mod()`, etc.) so phase ordering, `not_run` tree-effect filtering, `SideTree.KIND_ITEM` placement, and `way_fx` deduplication cannot diverge across modes; all private `sheet._*` accesses in `cong_phap.gd:506-507, 575-577` and `npc_traits.gd:2171, 2196-2197, 2222-2225` (plus `stat_sheet.gd:363` `CombatPower._controlled_with_arts` and `L665` `tree._node_scale_cached`) are replaced with clean public APIs while keeping `build() < 0.5 ms` and `build_numeric()` `0.000` diff.
- [x] **Break `BeastKeeper` <-> `InsectColonyKeeper` Circular `load()` & Remove Gameplay `ui_windows` / Private-Boundary Breaches (`ADR-0006`, `ADR-0012`)**: Shared companion helpers are extracted into `src/gameplay/character/companion_rules.gd` (`CompanionRules`), removing the runtime `load("res://src/gameplay/character/insect_colony_keeper.gd")` cycle-breaker at `beast_keeper.gd:1766`; gameplay reads of `gd.file("ui_windows")` in `item_card.gd:649, 656` (also replacing its O(n) set scan at `L1000-1005` with `ItemSets`'s O(1) index) and `dao_do_tree.gd:1452` are eliminated; and cross-class private accesses (`map_screen.gd:7054-7058` -> `DaoDoScreen` owning its own `NOTIFICATION_PREDELETE`, `rating_service.gd:1158` `bg._*`, `cast_builds.gd:183, 200, 225, 255` `BuildGenerator._*`, `travel_grid.gd:129` `_grid._layers`, `travel.gd:655` `tg._grid`, `narrator.gd:88` `EventValidator._text`, and `world_ticker.gd:2725-2781` private static cache clears) are replaced with clean public APIs.
- [x] **Decompose Top God-Files & Deduplicate Repeated Core Loops Without Breaking Public Facades (`TR-session-001`, `TR-world-002`)**: Cohesive `RefCounted` sub-modules are extracted behind preserved public facades for `game_session.gd` (persistence & multi-season runner), `game_query.gd` (domain view projections), `advisor.gd` (plant-plan solver & focus preview), `map_screen.gd` (save/sidecar coordinator, window action router, `_shot_and_quit` harness), `great_projects.gd` (catalog/eligibility, F1–F6 simulation, 10 signature perks, and DI stage-manifest loading replacing `L4740` raw `FileAccess`), `market_auctions.gd` (scheduling/curation, finalist/bidding AI, clearing/UI views), `provinces.gd`, and `world_ticker.gd`; and duplicated hot logic is unified in `fighter_compiler.gd` (`character_build_file` vs `_compile_swap_variant`), `combat_power.gd` (`_sum_artifacts_numeric` / `artifact_numbers` / 4 total-power methods), `dao_do_mastery.gd` (4× cluster-amplification loops at `L941-1285`), `travel.gd` (binary-heap Dijkstra at `L33-194`), `equip_slots.gd` (`assign_numeric_with_arts` at `L256-468`), and `native_dao_do_allocator.gd` (delegating `recompute_derived` math instead of duplicating `LinhCan` at `L344-386`).
- [x] **Remove All Verified Dead Code & Restore 100% Public API `##` Doc-Comment Coverage (`AGENTS.md`)**: All 11 verified dead-code sites (`stat_sheet.gd:1067, 1083, 1477`, `combat_power.gd:629-641`, `money_ledger.gd:542-551`, `sect_economy.gd:374-380`, `tie_tick.gd:189, 754-757`, `province_buildings.gd:921-972`, `provinces.gd:2338-2341, 2459-2469, 2483-2517`, `herb_fit.gd:38-45`, `inheritance.gd:156-161`, `map_knowledge.gd:91`, `world_generator.gd:411`) are removed; all `168` undocumented public methods across Lanes 1–6 (plus stale docstrings in `combat_constants.gd:213`, `character.gd:85`, `state_snapshot.gd:5-6`, `game_session.gd:9972-9973`) are documented with accurate `##` doc comments, verified by an automated check reporting `0` undocumented public APIs.

---

## Implementation Notes

*Estimate breakdown: Optimistic `1.5 d` / Expected `2.5 d` / Pessimistic `4.0 d` (L) — structural refactor across 13+ large files; execute in small, test-gated commits per subsystem so regressions are isolated immediately.*

- **`StatSheet` Unified Phase Runner Design (`stat_sheet.gd`):**
  - Keep `StatSheet`'s public methods (`build`, `build_numeric`, `build_combat`, `total`, `breakdown`, `scoped_lines`, `tree_breakthrough`, `other_breakthrough`, `perk_breakthrough`, etc.) 100% unchanged for all ~20 dependents (`TR-stats-001`).
  - Factor the 8-phase traversal into a single internal `_run_phases(c, gd, db, tree, mode, ...)` with mode-specific sink helpers (`add_numeric_mod`, `add_scoped_combat_mod`, `is_numeric_mode`, `is_combat_mode`) exposed as documented public methods so `CongPhap` and `NpcTraits` never touch `_numeric`, `_building`, `_split_item_sums`, `_num_sums`, `_units_cache`, `_combat_mode`, or `_add_scoped_combat`.
  - Address the latent `_numeric` mode bypass in `StatSheet.total()` (`stat_sheet.gd:1217-1225`) with a debug assertion or explicit guard if a curved/capped stat is ever queried in numeric mode.
  - Also close the 4 partial stale-cache guards (`stat_sheet.gd:105-125`, `cong_phap.gd:30-56`, `equip_slots.gd:32-60`, `npc_traits.gd:115-123, 379-381`) if not already resolved in Track 1, by checking all cached `gd.file(...)` pointers (or keying on `gd.is_frozen()` + file refs).
- **Companion Cycle Break (`CompanionRules`) & `ui_windows` Removal:**
  - Extract pure shared helpers (spendability check uniting `bound`/`reserved`/`consigned`/`destroyed_year`, spirit-garden node lookup, upkeep/feeding constants) into `src/gameplay/character/companion_rules.gd`, letting both `BeastKeeper` and `InsectColonyKeeper` depend strictly downward on `CompanionRules` (zero runtime `load()`).
  - `item_card.gd:649, 656`: move gameplay-irrelevant presentation layout flags out of `ItemCard` (pass display options from UI caller or read gameplay limits from item config), and use `ItemSets` O(1) index at `L1000-1005`.
  - `dao_do_tree.gd:1452`: move any gameplay threshold out of `ui_windows` into `dao_do_tree.json` (or pass UI-only display parameter from `DaoDoScreen`/`DaoDoCanvas`).
- **God-File Decomposition Guardrails:**
  - **Preserve every public signature** on `GameSession`, `GameQuery`, `Advisor`, `MapScreen`, `GreatProjects`, `MarketAuctions`, `Provinces`, `WorldTicker`, `FighterCompiler`, `CombatPower`, `DaoDoMastery`, `Travel`, and `EquipSlots` so zero callers or tests break.
  - Preserve `GameSession`'s ADR-0006 doc markings (`## Action.`, `## Job.`, `## Read-only.`, `## Internal:`) and make sure extracted `GameSession` helpers live under `src/gameplay/session/` with `ui_frontend_rule_test.gd` continuing to pass.
  - In `map_screen.gd`, move `_dao_do_screen` 10-child cleanup (`L7054-7058`) into `DaoDoScreen`'s own `NOTIFICATION_PREDELETE` (inline, no method calls on `self`), and fix `NOTIFICATION_WM_CLOSE_REQUEST` + `NOTIFICATION_PREDELETE` double `session.shutdown()` (`L7040-7050`) if not already fixed in Track 1.
  - In `great_projects.gd:4740-4742`, replace direct `FileAccess.get_file_as_string(STAGE_MANIFEST_PATH)` with an injectable manifest loader or `DataRegistry`-sourced/caller-supplied dictionary so `GreatProjects` matches its own header contract (`L9`).
  - Also clean up `rating_service.gd:25` (`MarketAuctions` preload) via an optional callback/observer hook if convenient, while keeping `"m"` mirror-wave semantics bit-identical.
- **Exact Dead-Code Removal Checklist (verify zero callers before deleting):**
  - `stat_sheet.gd:1067, 1083, 1477`: `_add_tree_effect_lines()`, `_add_tree_effect_from()`, `_sum()`
  - `combat_power.gd:629-641`: `_pair_count()`, `_affix()`
  - `money_ledger.gd:542-551`: `_add()`
  - `sect_economy.gd:374-380`: `_note_mil()`
  - `tie_tick.gd:189, 754-757`: unused `"in_place": true` param & `_want()`
  - `province_buildings.gd:921-972`: `_build_bills_for_payer()`, `_build_bills_by_payer()`
  - `provinces.gd:2338-2341, 2459-2469, 2483-2517`: `_class_of()`, `_staple_cover()`, `_access()`
  - `herb_fit.gd:38-45`: `_element_factor()`
  - `inheritance.gd:156-161`: `_strongest()`
  - `map_knowledge.gd:91`: unused `var seen := {}`
  - `world_generator.gd:411`: wasted `WorldDB.new()`
  - *(Note: `rating_service.gd:1350-1361` `_candidates()` is still referenced by `tests/unit/ranking/rating_season_batch_test.gd:194-195` — either migrate those 2 assertions to `_candidates_adj()` and remove `_candidates()`, or document it as test-only.)*
- **Exact Missing `##` Doc-Comment Inventory (168 public methods across Lanes 1–6):**
  - Lane 1 (3): `cong_phap.gd:125` (`tier_of`, orphaned at L22), `beast_keeper.gd:1858` (`npc_season`, orphaned at L1811), `item_factory.gd:649` (`manual_from_template`).
  - Lane 2 (1): `build_file_compiler.gd:593` (`build_counts`, orphaned at L563-565).
  - Lane 3 (26): `world_db.gd` (5: L185, 212, 226, 1346, 1403), `province_buildings.gd` (6: L56, 60, 65, 474, 478, 906), `map_knowledge.gd` (5: L108, 112, 116, 120, 150), `provinces.gd` (4: L45, 49, 171, 2762), `cave_abode.gd` (2: L25, 560), `map_works.gd` (2: L23, 27), `discovery.gd` (1: L29), `talent_place.gd` (1: L63).
  - Lane 4 (16): `build_generator.gd:581`, `diagrams.gd:24, 56`, `craft_economy.gd:461`, `money_ledger.gd:234, 238`, `trade_goods.gd:263, 534`, `world_economy.gd:132, 1169`, `world_money.gd:1394`, `tie_tick.gd:38`, `sect_politics.gd:66, 395`, `sect_works.gd:97, 112`.
  - Lane 5 (2): `game_query.gd:1151` (`provinces`, detached at L1145-1146), `game_query.gd:2404` (`place_lore`).
  - Lane 6 (120 across `src/ui/`, top clusters: `dao_do_canvas.gd` 9, `market_window.gd` 7, `dao_do_screen.gd` 6, `economy_window.gd` 6, `auction_house.gd` 6, `refining_window.gd` 5, `talisman_screen.gd` 5, `barter_window.gd` 5, `character_window.gd` 5, plus remaining files).
  - Stale docstrings to correct: `combat_constants.gd:213` (claims `WeakRef`), `character.gd:85` (`Level 1..300` -> data-driven ladder), `state_snapshot.gd:5-6` & `game_session.gd:9972-9973` (pre-ADR-0006 stale panel-run claim).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Track 1 remediation stories (initial functional bugfixes for `StatSheet` 3-way parity, `BeastKeeper.npc_season` colony skip, `ItemCard._root_matches`, `WorldTickerProfiler` move out of `src/core/`, blocking UI/L10n/shader/GDExtension thread-safety defects).
- [story-011-tr-realms-001-and-data-driven-config-cleanup.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/epics/code-review-remediation/story-011-tr-realms-001-and-data-driven-config-cleanup.md): `TR-realms-001` dynamic realm geometry, config externalization, and `RngUtils.chance` tightening.
- [story-012-worlddb-encapsulation-and-hot-path-peek-cleanup.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/epics/code-review-remediation/story-012-worlddb-encapsulation-and-hot-path-peek-cleanup.md): `WorldDB.peek_record` and `WorldDB._*` private-field encapsulation.
- [story-014-ui-l10n-ime-polish-and-zero-test-coverage-expansion.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/epics/code-review-remediation/story-014-ui-l10n-ime-polish-and-zero-test-coverage-expansion.md): UI L10n/IME polish, guard-test hardening, and zero-test coverage expansion.

---

## Files

*Expected code and test files:*

- `src/gameplay/character/stat_sheet.gd`, `beast_keeper.gd`, `insect_colony_keeper.gd`, `npc_traits.gd`, `character.gd` (modify)
- `src/gameplay/character/companion_rules.gd` (new — shared companion rules breaking circular runtime `load()`)
- `src/gameplay/cultivation/cong_phap.gd`, `src/gameplay/items/item_card.gd`, `equip_slots.gd`, `item_factory.gd` (modify)
- `src/gameplay/dao_do/dao_do_tree.gd`, `dao_do_mastery.gd`, `native_dao_do_allocator.gd` (modify)
- `src/gameplay/combat/combat_power.gd`, `fight/fighter_compiler.gd`, `fight/build_file_compiler.gd`, `fight/combat_constants.gd`, `ranking/rating_service.gd` (modify)
- `src/gameplay/world/great_projects.gd`, `provinces.gd`, `province_buildings.gd`, `world_ticker.gd`, `travel.gd`, `travel_grid.gd`, `cast_builds.gd`, `herb_fit.gd`, `inheritance.gd`, `map_knowledge.gd`, `world_generator.gd`, `cave_abode.gd`, `map_works.gd`, `discovery.gd`, `talent_place.gd` (+ new extracted `RefCounted` helper scripts under `src/gameplay/world/`)
- `src/gameplay/economy/market_auctions.gd`, `money_ledger.gd`, `craft_economy.gd`, `trade_goods.gd`, `world_economy.gd`, `world_money.gd`, `src/gameplay/sects/sect_economy.gd`, `sect_politics.gd`, `sect_works.gd`, `src/gameplay/relationships/tie_tick.gd`, `src/gameplay/crafting/diagrams.gd`, `src/gameplay/build/build_generator.gd`, `src/gameplay/narrative/narrator.gd` (+ new extracted `RefCounted` helper scripts under `src/gameplay/economy/`)
- `src/gameplay/session/game_session.gd`, `game_query.gd`, `advisor.gd`, `state_snapshot.gd` (+ new extracted `RefCounted` sub-modules under `src/gameplay/session/`)
- `src/ui/greybox/map_screen.gd`, `src/ui/dao_do/dao_do_screen.gd`, and `src/ui/**/*.gd` files missing `##` public doc comments (+ new extracted `MapScreen` collaborator scripts under `src/ui/greybox/`)
- `tests/unit/character/stat_sheet_unification_and_companion_rules_test.gd` (new — 3-mode `StatSheet` parity, zero `sheet._*` / `ui_windows` in gameplay, `CompanionRules`, and public `##` doc-comment compliance test)

---

## QA Test Cases

*Written for Logic verification — automated GdUnit4 specs:*

- **AC-1**: Unified `StatSheet` 3-mode parity & zero private `sheet._*` breaches (`TR-stats-001`, `TR-modifiers-001`)
  - Given: Characters with mixed Đạo Đồ nodes (including `not_run` `sheet_from` effects), `SideTree.KIND_ITEM` & `KIND_TECH` nodes, `#39` The Way nodes with overlapping `_held_effects`, techniques (`CongPhap`), `NpcTraits`, worn artifacts/sets, beasts, and talismans.
  - When: Computing `StatSheet.build()`, `StatSheet.build_numeric()`, and `StatSheet.build_combat()` and scanning `cong_phap.gd` / `npc_traits.gd` for `sheet._`.
  - Then: All plain numeric stat totals match to `0.000` across all 3 pipelines, `not_run` / `SideTree.KIND_ITEM` / `way_fx` behave identically across modes, `StatSheet.build()` completes `< 0.5 ms`, and static scan finds `0` `sheet._` accesses outside `stat_sheet.gd`.
  - Edge cases: Empty `Character`, negative modifiers with curved stats (`curve(Σ⁺) + Σ⁻`), `KIND_PERK` breakthrough itemization.
- **AC-2**: Acyclic `CompanionRules` & zero gameplay `ui_windows` / cross-class private breaches (`ADR-0006`, `ADR-0012`)
  - Given: Source files under `src/gameplay/` and `src/ui/greybox/map_screen.gd`.
  - When: Scanning `src/gameplay/` for `gd.file("ui_windows")` and runtime `load("res://src/gameplay/character/insect_colony_keeper.gd")`, scanning `map_screen.gd` for `_dao_do_screen._`, and running beast + insect colony upkeep/spendability tests through `CompanionRules`.
  - Then: Zero `ui_windows` reads exist in `src/gameplay/`, zero runtime `load()` cycle-breakers exist in `beast_keeper.gd`, `DaoDoScreen` frees cleanly with `0` orphan nodes on `PREDELETE`, and `ItemCard` produces identical set lines via `ItemSets`'s O(1) index.
  - Edge cases: `ItemCard.build()` on an item belonging to multiple sets; `DaoDoScreen` freed before entering scene tree.
- **AC-3**: Behavioral equivalence & performance preservation after mega-file decomposition (`TR-session-001`, `TR-world-002`)
  - Given: Full existing test suite + seed-101 24-season world tick and combat/compile parity suites.
  - When: Running `session_reads_test.gd`, `save_load_hardening_test.gd`, `great_projects_*`, `market_auctions_*`, `provinces_*`, `native_compile_parity_test.gd`, `dao_do_mastery_*`, `travel_*`, `equip_slots_*`, and `ui_frontend_rule_test.gd`.
  - Then: Every public facade method returns identical results, world-tick hashes are bit-identical, `WorldTicker.tick()` stays `<= 150 ms` mean / `<= 250 ms` p99, and zero `ui_frontend_rule_test` or orphan-node violations occur.
  - Edge cases: Save/load round-trip across refactored `session_persistence.gd`; stepped multi-season abort across `session_multi_runner.gd`; `GreatProjects` with injected mock stage manifest.
- **AC-4**: Dead-code removal & `100%` `##` public doc-comment coverage (`AGENTS.md`)
  - Given: All `.gd` files under `src/`.
  - When: Running an automated doc-comment check verifying every non-`_`-prefixed `func` / `static func` (excluding Godot virtual overrides starting with `_`) has an immediately preceding `##` doc comment, and verifying none of the 11 removed dead helpers exist.
  - Then: `0` undocumented public functions remain across `src/`, and `godot-parse-check.gd` + full GdUnit4 suite pass with `0` errors.
  - Edge cases: `static var` blocks between class header and first `static func` must not orphan doc comments (e.g., `cong_phap.gd:tier_of`, `beast_keeper.gd:npc_season`, `build_file_compiler.gd:build_counts`, `game_query.gd:provinces`).

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Automated GdUnit4 regression sweep: `python -I tools/run-tests-balanced.py --all --jobs 10` (exit code `0`, `0` failures, `0` orphans — mandatory given cross-layer scope)
- Targeted new suite: `tests/unit/character/stat_sheet_unification_and_companion_rules_test.gd`
- Performance spot-check: `stat_power_numeric_parity_test.gd` and `world_ticker_profile.gd`
- Parse check on all new and modified `.gd` files

**Status**: [x] Verified via Story 010 gate (`0` undocumented public funcs across `262` `src/` scripts, `0` `StatSheet._*` / cyclic companion `load()` / gameplay `ui_windows` reads, `/code-review` `APPROVED`; see `production/qa/code-review-remediation-gate.md`).

---

## Dependencies

- Depends on: Track 1 remediation stories (especially `StatSheet` parity bugs, `BeastKeeper.npc_season`, `ItemCard._root_matches`, `MapScreen` `BackgroundCall`/tooltip fixes) and [story-012-worlddb-encapsulation-and-hot-path-peek-cleanup.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/epics/code-review-remediation/story-012-worlddb-encapsulation-and-hot-path-peek-cleanup.md) (`WorldDB` encapsulation before extracting `WorldTicker`/`MarketAuctions` helpers).
- Unlocks: None (Phase 2 structural hardening milestone).
