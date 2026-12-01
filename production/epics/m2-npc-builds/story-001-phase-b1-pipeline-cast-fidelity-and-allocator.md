# Story 001: Phase B1 Pipeline Reordering, Cast Fidelity, Đạo Đồ Allocator Fixes & Config Externalization

> **Epic**: NPC Build Generation & Cast Ratings Regeneration
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/npc-builds.md` (Rules 1, 2a, 3, 4a–c, 5a–d; Formulas F2, F3; Part A Baseline `AC-NB-01..04`; Part B Phase B1 `AC-NB-05`, `AC-NB-06`, `AC-NB-07`, `AC-NB-08`, `AC-NB-09`, `AC-NB-13`, `AC-NB-14`)
**Requirement**: `TR-sim-001`, `TR-meridian-001`, `TR-config-001`, `TR-realms-001`, `TR-stats-001`, `TR-items-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0002: Random Streams`, `ADR-0004: Đạo Đồ from the Drawn Map`, `ADR-0009: The World-Depth Export`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0014: World Scale, Tick Order & Simulation Budget`
**ADR Decision Summary**: Both procedural (`BuildGenerator.create_person`) and authored (`CastBuilds.make`) pipelines run `_allocate_tree` strictly before `_equip_build` on the frozen Đạo Đồ v5 map (`ADR-0004`) so tree `than_thuc_pct`, `artifact_slots`, and Capabilities `#2`/`#3` are live during `StatSheet.build()` (`ADR-0013`), backfill all `1,312` Tier-C cast `thien_phu` via isolated person-keyed `cast_tp:<key>` streams (`ADR-0002`, `ADR-0009`), enforce deterministic `tree_alloc_max_pops = 2000` (with wall-clock `tree_alloc_budget_ms <= 0.0` in cast/export/CI per `ADR-0014`), and externalize all hardcoded build constants into `world_generation.json` read through frozen `DataRegistry`/`GameData` (`ADR-0012`).
**ADR Version**: `ADR-0002`: `2026-11-29`; `ADR-0004`: `2026-11-19`; `ADR-0009`: `2026-11-26`; `ADR-0012`: `2026-11-29`; `ADR-0013`: `2026-11-29`; `ADR-0014`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `BuildGenerator`, `CastBuilds`, `DaoDoTree`, and `StatSheet` are pure `RefCounted` GDScript (`LOW` risk; uses `Time.get_ticks_usec()` rather than deprecated `OS.get_ticks_msec()`). `ADR-0012` and `ADR-0014` carry `MEDIUM` risk for recursive post-order `DataRegistry.freeze()` immutability across worker snapshots and meeting `<= 50 ms` at `566` pts / `<= 5 ms` at `120` pts allocation budgets in release builds.

**Control Manifest Rules (this layer)**:
- Required: Seed all keyed streams through `RngUtils.stable_hash(...)` (`"cast_tp:%s"` seedless, `"%s:cast_fate:%s"` per-life); allocate strictly on frozen `assets/data/dao_do_map.json`; enforce `tree_alloc_max_pops = 2000` deterministically everywhere and `tree_alloc_budget_ms <= 0.0` in `_step_cast`, `export_cast_ratings.gd`, and CI/replays; read all `npc_builds` knobs via frozen `DataRegistry`/`GameData`; construct `StatSheet.build()` freshly on demand.
- Forbidden: Never call Godot global random functions (`randi`, `randf`, `shuffle`, `pick_random`) or `hash()` in `src/gameplay/`; never hand-edit `assets/data/world_history.json`; never hardcode realm counts (`5`) or tuning constants in `build_generator.gd`; never open `res://assets/data/*.json` via `FileAccess` outside `DataRegistry`.
- Guardrail: `BuildGenerator.allocate()` `<= 50 ms` at `566` pts and `<= 5 ms` at `120` pts (`TR-meridian-001`); 5,000-cultivator world generation `<= 30 s` (`ADR-0014`).

---

## Acceptance Criteria

*From GDD `design/gdd/npc-builds.md` (`AC-NB-01..04`, `AC-NB-05`, `AC-NB-06`, `AC-NB-07`, `AC-NB-08`, `AC-NB-09`, `AC-NB-13`, `AC-NB-14`):*

- [x] **Pipeline Order `_allocate_tree` Before `_equip_build` & Authored Cast Step-1 Fidelity (`AC-NB-05`, `AC-NB-06`, `AC-NB-07`, `AC-NB-01..04`)**: Both `BuildGenerator.create_person()` and `CastBuilds.make(..., game_seed)` execute Đạo Đồ allocation strictly before gear equipping so tree `than_thuc_pct`, `artifact_slots`, and Capabilities `#2`/`#3` are live inside `StatSheet.build()` and `EquipSlots.slot_for()` (equipping `base + extra_slots_by_realm[2] + 1` pieces cleanly with `unslotted.is_empty()`); `CastBuilds.make()` initializes `c.npc_traits` via `NpcTraits.from_authored()` + `NpcTraits.grant_authored()` in Step 1 (removing the duplicate post-hoc write at `world_builder.gd:346–347` for authored builds); all `1,312` Tier-C empty `thien_phu` cast entries are backfilled deterministically via `CharacterFactory.roll_thien_phu(gd, tp_rng)` on isolated seedless stream `"cast_tp:%s" % [p.key]` (preserving all `436` authored Tier-A/B entries verbatim, partial entries keeping authored keys, `0` empty/incomplete `thien_phu` across `1,748` living cast, identical across distinct `game_seed`s); authored cast perks remain authored-only (`0` rolled perks); cast members with authored upbringing in `world_generation.json:npc_builds.rich_family_upbringings` (`["clan_heir", "mortal_noble"]`, `93` living cast) derive `background == "rich_family"` unless explicitly authored; and any peak-stage cast entry rolls `bt_fate` on isolated `"%s:cast_fate:%s" % [game_seed, p.key]` without mutating `build_sig(p)` across seeds.
- [x] **Đạo Đồ Allocator Fixes: Chaos Focus, `purity_mult`, Road/Gate Cache Invalidation, Lazy Unparking & Cast Leftover Focus (`AC-NB-08`, F3)**: `BuildGenerator.allocate()` matches `"hon_don"` focus against Chaos-land nodes via `int(nd.get("area_kind", 0)) == DaoDoTree.AREA_CHAOS and focus.has(DaoDoTree.CHAOS)` alongside `area_ids`/`grants`; multiplies each newly seen node's score by `_tree.node_scale(nb, c.linh_can, _gd)` using a per-call `scales` cache keyed by `"%d|%s" % [area_kind, str(area_ids)]` (scoring Metal `9.6` vs Fire `1.0` for `kim = 70, hoa = 0` pre-jitter); clears/invalidates `scales` immediately whenever `open_node()` returns non-empty `grants` or flips `st.gate` (`false → true`); stores only node IDs in `parked` while `nd.gated and not st.gate` and computes parked Chaos scores lazily upon unparking (guaranteeing gate-open `node_scale >= 0.80`, never stale `0.25`); and `CastBuilds.make()` passes deduplicated `[start_id] + archetype.tree_focus` (falling back to `[c.linh_can.strongest_element()]` if `start_id == ""`) for leftover `tree_points`.
- [x] **`npc: false` Filter, Cap `#16/#17` Exclusivity, Deterministic Allocator Safety Cap & Allocation Budget (`AC-NB-09`, `AC-NB-14`)**: Stamp `"npc": false` on *Seal of Full Payment* (*Túc Phó Ấn*) in `assets/data/combat_effects.json` (and its host item in `assets/data/items_named.json` if present) and add `"incompatible": [17]` / `"incompatible": [16]` to Capabilities `#16` and `#17` in `assets/data/dao_do_capabilities.json`; `BuildGenerator.allocate()` (and `CastBuilds` target opening / procedural item rolls) permanently skips `npc: false` Effect nodes/items (`AC-EF-34`) and checks symmetric capability incompatibility on both `see()` and pop (with a defensive `16 ↔ 17` fallback if `incompatible` is absent, `AC-SB-13`); guard the allocation loop with deterministic `tree_alloc_max_pops = 2000` everywhere and `tree_alloc_budget_ms` (`50.0` ms default; **`<= 0.0` disabled** in `_step_cast`, `export_cast_ratings.gd`, and CI/replays), stopping cleanly on breach while keeping opened nodes, leaving remaining `tree_points` unspent, setting `stats["budget_exceeded"] = true`, and incrementing `BuildGenerator.alloc_timeout_count`; per-NPC allocation completes within `<= 50 ms` at `566` pts and `<= 5 ms` at `120` pts (`TR-meridian-001`) with `alloc_timeout_count == 0` under normal data.
- [x] **Retire Legacy `c.traits` & Externalize All 5 Hardcoded `build_generator.gd` Constants (`AC-NB-13`)**: Externalize `tech_layers_per_realm: 3`, `cong_phap_tier_max: 3`, `artifact_grade_cap_base: 1`, `artifact_grade_cap_max: 4`, `tree_score_jitter: 0.5`, `skill_level_jitter_max: 1`, `skill_level_min: 1`, `skill_level_max: 9`, `aux_retry_attempts: 3`, `rich_family_upbringings: ["clan_heir", "mortal_noble"]`, `tree_alloc_budget_ms: 50.0`, and `tree_alloc_max_pops: 2000` into `assets/data/world_generation.json` (`npc_builds`), removing all hardcoded overrides from `build_generator.gd` (modifying any knob visibly alters generated output); stop writing legacy `c.traits` in `BuildGenerator` (leaving `c.traits == []` on new records and marking `people.traits_per_person` retired), and migrate both remaining legacy `c.traits` / `world_names.json:traits` readers (`src/gameplay/events/event_context.gd:94` and `src/debug_terminal/terminal_views.gd:788, 1017`) to read `npc_traits`.

---

## Implementation Notes

*Derived from `ADR-0002`, `ADR-0004`, `ADR-0009`, `ADR-0012`, `ADR-0013`, and `ADR-0014` Implementation Guidelines:*

- Keep `cast_tp:<key>` strictly separate from `cast_build:<key>` so Tier-C `thien_phu` backfills never shift existing cast gear affix or Đạo Đồ jitter draws.
- In `BuildGenerator.create_person()` and `CastBuilds.make()`, run Steps 1–3 (`Identity/Traits` → `Techniques` → `Đạo Đồ`) before Step 4 (`StatSheet.build` + `_equip_build`), ensuring `StatSheet` is built freshly after `_allocate_tree` without caching it on `Character` (`ADR-0013`).
- In `BuildGenerator.allocate()`, accept an optional `budget_ms` override (or read `cfg.tree_alloc_budget_ms`), and pass `0.0` (disabled) from `WorldBuilder._step_cast()`, `CastBuilds.make()`, `export_cast_ratings.gd`, and deterministic test/CI paths so wall-clock jitter can never cause a `cast_ratings.json` `build_sig` mismatch (`ADR-0014`).
- Keep `DataRegistry` JSON purity intact when editing `assets/data/world_generation.json`, `assets/data/combat_effects.json`, and `assets/data/dao_do_capabilities.json` (retain valid `schema_version >= 1`, pure JSON types only, zero `FileAccess` reads outside `DataRegistry`).
- Preserve existing Part A baseline tests (`tests/unit/build/build_generator_equip_test.gd`, `tests/unit/world/cast_builds_test.gd`) while migrating `event_context.gd` and `terminal_views.gd` cleanly off `c.traits` to `NpcTraits.held()`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 002: Dynamic `on_stage_up` / `on_breakthrough` progression hooks, uncapped runtime `EquipSlots` growth, and rating-backed `WorldTicker` world duels (`AC-NB-10..12`).
- Story 003: Zero-write lazy Natal nourishment (`natal_base_seasons`/`natal_anchor_season`), 6-skill `_train_skills()` + cast `ngu_thu` backfill, `scripture_pavilion` worldgen/intake ordering, `sects[].lineage`, and QR 2-piece set 1-worn/2nd-held (`AC-NB-15..18`).
- Story 004: Unified `try_equip_acquired` Market swap and Option A standalone `c.is_beast` compilation (`AC-NB-19..20`).
- Story 005: Flag-gated `#17` Diagrams, `#18` Talisman pouches, and `#19` bounded procedural companions (`AC-NB-21..23`).
- Story 006: `RatingService.CAST_ASSET_FILES` selective digest, Balance Harness census gates, and final `cast_ratings.json` regeneration (`AC-NB-24`).

---

## Files

*Implemented code, data, and test files:*

- `src/gameplay/build/build_generator.gd`
- `src/gameplay/world/cast_builds.gd`
- `src/gameplay/world/world_builder.gd`
- `src/gameplay/events/event_context.gd`
- `src/debug_terminal/terminal_views.gd`
- `assets/data/world_generation.json`
- `assets/data/combat_effects.json`
- `assets/data/dao_do_capabilities.json`
- `assets/data/items_named.json` (`metal-heaven-minted-coin` stamped `"npc": false`)
- `tests/unit/build/build_generator_equip_test.gd` (updated / extended for `AC-NB-05`)
- `tests/unit/build/build_generator_allocator_and_config_test.gd` (new — `AC-NB-08`, `AC-NB-09`, `AC-NB-13`, `AC-NB-14`)
- `tests/unit/world/cast_builds_test.gd` (updated / extended for `AC-NB-05..08`)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Pipeline ordering (`_allocate_tree` before `_equip_build`) & authored cast fidelity (`AC-NB-05`, `AC-NB-06`, `AC-NB-07`)
  - Given: (a) Procedural Core Formation fixture overriding `extra_slots_by_realm[2] = 0` with `artifacts_base = artifacts_max = 6` and a Đạo Đồ path granting `+1` `artifact_slots` or Cap `#2`; (b) Core Formation cast fixture with `base + extra_slots_by_realm[2] + 1` gear pieces; (c) all `1,748` living cast instantiated under `game_seed = "101"` and `"999"`, plus a synthetic partial-`thien_phu` and peak-stage (`stage = 3`) cast fixture.
  - When: Running `BuildGenerator.create_person()` and `CastBuilds.make(..., game_seed)` into fresh `WorldDB` instances.
  - Then: Both CF fixtures slot all gear cleanly (`unslotted.is_empty()`); `0 / 1,748` living cast have empty or incomplete `thien_phu` (all 6 keys in `[1, 100]`); all `436` authored Tier-A/B entries match `world_history.json` verbatim; all `1,312` Tier-C cast match bit-for-bit between seeds `"101"` and `"999"`; partial fixtures preserve authored keys; `c.npc_traits` is populated inside Step 1 (`0` duplicate post-hoc overwrites); `0` un-authored perks roll; all `93` `clan_heir`/`mortal_noble` living cast receive `background == "rich_family"` while `village_born`/`servant_born` stay `""`; peak-stage cast fixture rolls `bt_fate.realm == r` on `"<seed>:cast_fate:<key>"` without mutating `build_sig(p)`.
  - Edge cases: Explicit authored `b.background` overrides `rich_family_upbringings`; unknown `tech_id` appends to `CastBuilds.unknown_ids` without silent substitution.
- **AC-2**: Chaos focus fix, `purity_mult` scoring, `scales` invalidation, lazy unparking & cast leftover focus (`AC-NB-08`)
  - Given: (a) `hon_don` (`purity = 80`) cultivator with `focus = ["hon_don"]` adjacent to a Chaos notable (`area_kind == AREA_CHAOS`, `area_ids == []`) and non-focus notable; (b) Metal cultivator (`kim = 70, hoa = 0`) adjacent to equal-kind Metal and Fire notables with `tree_score_jitter = 0.0`; (c) five-element cultivator whose frontier parks gated Chaos nodes while `st.gate == false` then opens the final road flipping `st.gate: false → true`; (d) Tier-C cast member with leftover `tree_points > 0`.
  - When: Running `BuildGenerator.allocate()` and `CastBuilds.make()`.
  - Then: Chaos notable receives both `tree_focus_weight = 2.0` and `node_scale = 1.30`; Metal notable scores `9.6` vs Fire `1.0`; unparked Chaos nodes after gate flip evaluate lazily at `node_scale >= 0.80` (never stale `0.25`); and Tier-C cast leftover focus equals deduplicated `[start_id] + archetype.tree_focus`.
  - Edge cases: Cast entry with `start_id == ""` falls back cleanly to `[c.linh_can.strongest_element()]`.
- **AC-3**: `npc: false` guard, Cap `#16/#17` exclusivity, allocator safety caps & allocation budget (`AC-NB-09`, `AC-NB-14`)
  - Given: Live `combat_effects.json` (`"npc": false` on *Seal of Full Payment*) and `dao_do_capabilities.json` (`"incompatible": [17]` / `[16]`), a `500`-point `r = 2` NPC adjacent to the `npc: false` node plus Cap `#16` (`#6580`) and Cap `#17` (`#6542`), a second fixture stripping `"incompatible"` to test defensive fallback, and a `20`-point fixture with `tree_alloc_max_pops = 5`.
  - When: Running `BuildGenerator.allocate()` and benchmarking `120`-pt and `566`-pt allocations across seeded cultivators.
  - Then: `0` `npc: false` nodes open (`AC-EF-34`); NPC holds at most one of `{16, 17}` under both JSON and fallback modes (`AC-SB-13`); `tree_alloc_max_pops = 5` stops at `5` opened nodes with `15` `tree_points` remaining, `stats["budget_exceeded"] == true`, and `alloc_timeout_count` incremented by `1`; `566`-pt allocation `<= 50 ms` and `120`-pt `<= 5 ms` with `alloc_timeout_count == 0` under normal data.
  - Edge cases: Setting `tree_alloc_budget_ms = 0.0` disables wall-clock cutoff completely while still enforcing deterministic `tree_alloc_max_pops = 2000`.
- **AC-4**: Config externalization & legacy `c.traits` retirement (`AC-NB-13`)
  - Given: `assets/data/world_generation.json` (`npc_builds`), `BuildGenerator.create_person()`, `EventContext`, and `TerminalViews`.
  - When: Overriding each externalized `npc_builds` knob (`tech_layers_per_realm`, `cong_phap_tier_max`, `artifact_grade_cap_base`, `artifact_grade_cap_max`, `tree_score_jitter`, `skill_level_jitter_max`, `skill_level_min`, `skill_level_max`, `aux_retry_attempts`) in an isolated test `GameData` and inspecting generated NPCs + `EventContext`/`TerminalViews` output.
  - Then: Every knob override visibly alters output with zero hardcoded fallbacks masking it; newly generated NPCs have `c.traits == []` and valid `c.npc_traits`; `event_context.gd` and `terminal_views.gd` resolve traits from `npc_traits` without touching legacy `world_names.json:traits`.
  - Edge cases: Loading a legacy save record whose `c.traits` is non-empty remains structurally valid without crashing.

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/build/build_generator_allocator_and_config_test.gd`, `tests/unit/build/build_generator_equip_test.gd`, and `tests/unit/world/cast_builds_test.gd` — must exist and pass under GdUnit4

**Status**: [x] Verified (2026-12-01, Godot 4.7.1 headless GdUnit4)
- `res://tests/unit/build/build_generator_allocator_and_config_test.gd`: **8/8 PASSED** (0 errors, 0 failures, 0 orphans; `120`-pt `<= 5 ms` & `566`-pt `<= 50 ms` perf budgets verified with `alloc_timeout_count == 0`)
- `res://tests/unit/build/build_generator_equip_test.gd`: **7/7 PASSED** (0 errors, 0 failures, 0 orphans)
- `res://tests/unit/world/cast_builds_test.gd`: **6/6 PASSED** (0 errors, 0 failures, 0 orphans; all `1,748` living cast verified across seeds `"101"` and `"999"`, `436` authored + `1,312` backfilled, `93` `rich_family`)
- `res://tests/unit/beasts/companion_data_lint_test.gd`: **4/4 PASSED** (0 errors, 0 failures, 0 orphans)
- `res://tests/unit/dao_do/dao_do_tree_test.gd`: **28/28 PASSED** (0 errors, 0 failures, 0 orphans)
- `res://tests/unit/world/world_builder_test.gd`: **12/12 PASSED** (0 errors, 0 failures, 0 orphans; full 5,000-cultivator worldgen regression check)

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/m2-npc-builds/story-002-phase-b1-dynamic-progression-and-rating-duels.md`, `production/epics/m2-npc-builds/story-003-phase-b2-lazy-natal-six-skills-and-worldgen-wiring.md`, `production/epics/m2-npc-builds/story-004-phase-b3-unified-equip-swap-and-beast-compilation.md`, `production/epics/m2-npc-builds/story-005-phase-b4-diagrams-talisman-pouches-and-bounded-companions.md`, `production/epics/m2-npc-builds/story-006-cast-ratings-regeneration-census-and-perf-gate.md`
