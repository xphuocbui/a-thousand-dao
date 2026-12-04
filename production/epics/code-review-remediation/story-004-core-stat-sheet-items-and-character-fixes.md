# Story 004: Core `StatSheet` Parity, Items, `Character` & Cache Hardening

> **Epic**: Code Review Remediation (`code-review-remediation`)
> **Status**: Done
> **Layer**: Core / Feature
> **Type**: Logic
> **Estimate**: L (1.0 / 1.5 / 2.5 d)
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-04

## Context

**GDD**: `design/gdd/character-stats.md`, `design/gdd/modifiers.md`, `design/gdd/item-database.md`, `design/gdd/canh-gioi.md`, `design/gdd/spirit-beasts.md`, `design/gdd/spirit-insect-colonies.md`, `design/gdd/dao.md`, `design/gdd/dao-do.md`, `design/gdd/npc-traits.md`
**Requirement**: `TR-stats-001`, `TR-modifiers-001`, `TR-realms-001`, `TR-sim-001`, `TR-save-001`, `TR-config-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0004: Đạo Đồ from the Drawn Map`, `ADR-0002: Random Streams`, `ADR-0011: Save Format and WorldDB Persistence`, `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`, `ADR-0016: The Way (Đạo) 94-Way Graph Loader, Shared-Pool Persistence & Combat/UI Contract`
**ADR Decision Summary**: Establishes `StatSheet` as the single unidirectional 8-phase Core stat hub with exact parity across `build()`, `build_numeric()`, and `build_combat()`; enforces float uncapped `LinhCan` purity with separate `road` storage (roads never grant root ownership); mandates JSON-normalized save/load round-trip integer casting on `Character`; and requires thread-safe, bounded, multi-file-validated caches over frozen/unfrozen `GameData`.
**ADR Version**: `ADR-0013`: `2026-11-29`; `ADR-0004`: `2026-11-19`; `ADR-0002`: `2026-11-29`; `ADR-0011`: `2026-11-29`; `ADR-0012`: `2026-11-29`; `ADR-0016`: `2026-12-03`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: In Godot 4.7.1, `RandomNumberGenerator.randf()` returns **`[0.0, 1.0]` inclusive**, so `int(floorf(rng.randf() * n))` can evaluate to `n` (out-of-bounds crash) when `randf() == 1.0`. JSON numbers parse as `float`; `Character.from_dict()` must cast integer fields back to `int` (`ADR-0011`). `bool("false")` evaluates to `true` in GDScript. Never call `gd.freeze()` on shallow clones of `TestFixtures.game_data()`.

**Control Manifest Rules (this layer)**:
- Required: Preserve exact 8-phase `StatSheet` ordering and 3-way parity (`build`, `build_numeric`, `build_combat`); keep `LinhCan` road purity separate from owned root membership (`lc.has(el)`); pass explicit `RandomNumberGenerator` instances everywhere; cast JSON-loaded integer fields back to `int` in domain deserializers (`ADR-0011`); protect shared static `GameData` caches with `Mutex`, bounded eviction, `is_instance_id_valid`/`is_same`, and multi-file identity validation on unfrozen `GameData`.
- Forbidden: Never call global RNG functions (`randf()`, `randi()`, `Array.shuffle()`, `Array.pick_random()`) in `src/gameplay/`; never mutate live `Character` state inside read-only preview helpers (`TreasureEffects.preview_lines()`); never bypass `_curve`/`_ceiling`/breakthrough partitioning silently; never mutate shared cached catalogues (`NpcTraits` `upbringing_cache`) without holding `_cache_mutex`.
- Guardrail: `StatSheet.build()` stays `< 0.5 ms` per build; `StatSheet.build_numeric()` + hybrid `NpcTraits`/`EquipSlots`/`CongPhap`/`CombatPower` preserves `0.000` numeric diff across NPCs and `<= 135.3 us/NPC` baseline (`ADR-0013`, `ADR-0014`).

---

## Acceptance Criteria

*From full-codebase code review (`lane1.md` §2.1–2.11, §5) and `ADR-0013` / `ADR-0004` / `ADR-0011` / `ADR-0012`:*

- [x] **`BeastKeeper.npc_season()` Colony Fix & `StatSheet` 3-Way Pipeline Parity (`ADR-0013`, `ADR-0016`, `TR-stats-001`)**: `BeastKeeper.npc_season()` (`beast_keeper.gd:1858-1862`) no longer early-returns before `db.living_colony_holders()` (`L1897-1934`) when `beasts_opt` is empty, so NPC Spirit Insect Colonies are maintained even with `0` NPC beasts; `StatSheet._add_tree_effect_from_list()` (`stat_sheet.gd:1087-1093`) enforces `if e.is_empty() or e.get("not_run"): continue`; `SideTree.KIND_ITEM` Phase 7 ordering (`L295, 530, 624, 812`) and `way_fx` deduplication against `_held_effects` (`L416, 627, 884`) are aligned identically across `build()`, `build_numeric()`, and `build_combat()`; and `StatSheet.total()` (`L1217-1225`) guards `_numeric` mode against silently skipping `_curve`/`_ceiling`/breakthrough partitioning.
- [x] **Item/Root Accuracy, Non-Mutating Preview, `randf() == 1.0` OOB Safety & Spendability Guards (`ADR-0004`, `ADR-0002`, `TR-sim-001`)**: `ItemCard._root_matches()` (`item_card.gd:693-707`) matches `CombatPower` strictly on owned roots (`lc.has(el)`, never `road`-only) across both `LinhCan` and `Dictionary` inputs; `ItemCard.build()` (`item_card.gd:46-545`) renders dedicated branches for `artifact_blueprint`, `talisman_pattern`, `storage`, `beast_egg`, `insect_brood`, and `is_phu_bao`; `LinhCan.fmt()` (`linh_can.gd:521`) uses `int(roundf(p))` so `29.999999 -> "30"`; `treasure_effects.gd:194, 196` and `linh_can.gd:185` eliminate `rng.randf() == 1.0` OOB indexing; `TreasureEffects.preview_lines()` (`treasure_effects.gd:169-171`) never mutates `c.linh_can`; and `pill_effects.gd` (`L28-32, 51`), `treasure_effects.gd` (`L24-26, 47, 74`), `beast_keeper.gd` (`L1013-1016`), and `insect_colony_keeper.gd` (`L827, 1289-1292`) uniformly reject `reserved`/`consigned`/`destroyed_year`, guard unknown `recipe` / unknown `realm_scale` (`-1`), and decrement stacked treasure `qty` instead of deleting the whole stack.
- [x] **Malformed-Data Guards, `Character` Serialization/Aliasing & `NpcTraits` Safety (`ADR-0011`, `ADR-0012`, `TR-realms-001`, `TR-save-001`)**: `item_factory.gd` guards `b.max == b.min` (`L560`) and null `pick`/`weighted_pick` returns (`L151-152, 216, 509, 556, 958-959`); `ladder.gd` guards `m <= 1` and `climb_growth == 1.0` in `level_cost()` (`L79-80`) and empty/OOB gate arrays (`L21-36, 65, 106-115`); `progression_edges.gd` guards empty `perks(gd)` (`L107`) and `steps` (`L149`); `character_rules.gd` null-checks `sheet` in `add_dan_doc()`/`add_tam_ma()` (`L108-122`); `Character` (`character.gd`) deep-copies in the `diagram` setter (`L48-54`), guards `is_nan`/`is_inf` in `_as_int()` (`L1226-1232`), parses `"false"`/`"0"` as `false` in `_as_bool()` (`L1246-1248`), and casts `techniques[k].seal_seasons`, `def.tier`, `def.layers`, and `bt_fate.realm` back to `int` in `from_dict()` (`L1337, 1404`); and `NpcTraits` synchronizes `_ensure_hash_constants()` (`L44-66`) and `cat.upbringing_cache` (`L477, 1221-1248`) under `_cache_mutex` and calls `_maybe_sync_natal()` in `update_waning()` (`L2025-2032`) on `hs[0]` eviction.
- [x] **Thread-Safe, Bounded, Multi-File Validated `GameData` Caches Across All 8 Core Modules (`ADR-0012`)**: `ItemFactory` (`item_factory.gd:18, 29-36`), `LinhCan` (`linh_can.gd:39, 138-163`), `BeastKeeper` (`beast_keeper.gd:31, 151-165, 1818-1855`), and `ItemSets` (`item_sets.gd:14-16, 56-80`) gain `Mutex` synchronization, bounded eviction (`is_instance_id_valid`/`is_same`), and unfrozen-`GameData` file-identity validation; and `StatSheet` (`stat_sheet.gd:105-125`), `CongPhap` (`cong_phap.gd:30-56`), `EquipSlots` (`equip_slots.gd:32-60`), and `NpcTraits` (`npc_traits.gd:115-123, 379-381`) verify `is_same(...)` across **every** cached `gd.file(...)` source on unfrozen `GameData` (not just one).

---

## Implementation Notes

- **`BeastKeeper.npc_season()` (`beast_keeper.gd:1858-1862, 1896-1934`):**
  - Replace the early `return 0.0` when `beasts_opt` is empty with a conditional guard around the beast-upkeep section only so execution always falls through to `db.living_colony_holders()` and returns the sum of beast + colony upkeep burned.
- **`StatSheet` 3-Way Parity (`stat_sheet.gd`):**
  - `_add_tree_effect_from_list()` (`L1087-1093`): add `if e.is_empty() or e.get("not_run"): continue` before processing `"sheet_from"`.
  - `SideTree.KIND_ITEM` Phase 7 order (`L295, 530, 624, 812`): align `build()`, `build_numeric()`, and `build_combat()` to the single canonical order per `ADR-0013` (if item side-trees depend on controlled worn items, apply `KIND_ITEM` consistently after `CombatPower.controlled()`, or before if they are independent; verify against `stat_power_numeric_parity_test.gd` and `dao_do_side_trees_test.gd` so all 3 paths produce identical totals!).
  - `way_fx` deduplication (`L416, 627, 884`): deduplicate `way_fx` against `_held_effects` consistently across all 3 pipelines (matching `mastery_fx`).
  - `_numeric` mode in `total()` (`L1217-1225`): apply `_curve(stat)`, `_ceiling(stat)`, and `breakthrough_chance` partitioning when a requested stat has a curve/cap/partition even if `_numeric == true` (keeping the fast-path intact for uncurved combat stats so `build_numeric()` performance does not regress).
- **`ItemCard`, `LinhCan`, `randf() == 1.0`, `TreasureEffects`, `PillEffects`:**
  - `item_card.gd:693-707`: remove the `road` check on the `Dictionary` branch and use `root.has(elem)` (not `root.purity(elem) > 0.0`) on the `LinhCan` branch so both agree with `CombatPower` (`combat_power.gd:480, 565`).
  - `item_card.gd:46-545`: add clean helper branches for `artifact_blueprint`, `talisman_pattern`, `storage`, `beast_egg`, `insect_brood`, and `is_phu_bao` items.
  - `linh_can.gd:521`: change `str(int(p))` to `str(int(roundf(p)))`.
  - `linh_can.gd:185` and `treasure_effects.gd:194, 196`: clamp `mini(int(floorf(rng.randf() * float(n))), n - 1)` (preserving exact single-`randf()` draw parity on existing seeds while eliminating the `1.0` OOB crash) — or use `rng.randi_range()` where draw-stream parity is not pinned by a golden seed (check `linh_can_rules_test.gd` before switching RNG call type!).
  - `treasure_effects.gd:169-171`: eliminate the temporary `c.linh_can = next` assignment in `preview_lines()` by passing `next` into a pure helper or building the preview against a non-mutating copy.
  - `pill_effects.gd:28-32, 51`: check `item.get("reserved", false)`, `item.get("consigned", false)`, and `int(item.get("destroyed_year", 0)) > 0`; guard `if recipe.is_empty(): return ...`; guard `var s_idx: int = gd.realm_index(realm_scale); if s_idx >= 0 and s_idx < c.realm_index:`.
  - `treasure_effects.gd:24-26, 47, 74`: reject `reserved`, `consigned`, `destroyed_year`; decrement `qty` (`item["qty"] = q - 1; db.put("items", item)`) when `q > 1`, removing only when `q <= 1`.
  - `beast_keeper.gd:1013-1016` and `insect_colony_keeper.gd:827, 1289-1292`: add `consigned` and `destroyed_year` checks matching `material_bag.gd:16`.
- **`Character`, `Ladder`, `ItemFactory`, `ProgressionEdges`, `CharacterRules`, `NpcTraits`:**
  - `character.gd:48-54`: duplicate `v.duplicate(true)` when assigning `diagram_preset_foreseen`, and mirror cleanly in `is_player` setter / `from_dict` if `diagram` was set before `is_player = true`.
  - `character.gd:1226-1248`: guard `if is_nan(f) or is_inf(f): return fallback` in `_as_int()`; in `_as_bool()`, handle `TYPE_STRING` explicitly (`"false"`, `"0"`, `""` -> `false`; `"true"`, `"1"` -> `true`).
  - `character.gd:1337, 1404`: explicitly cast `seal_seasons`, `def.tier`, `def.layers`, and `bt_fate.realm` via `_as_int(...)` in `from_dict()`.
  - `item_factory.gd:560`: when `is_equal_approx(float(b.max), float(b.min))`, use `0.5` (or `0.0`) instead of dividing by `0.0`; guard null picks at `L151-152, 216, 509, 556, 958-959`.
  - `ladder.gd:21-36, 65, 79-80, 106-115`: if `m <= 1`, return `base_cost`; if `is_equal_approx(climb_growth, 1.0)`, use linear spacing instead of dividing by `climb_growth - 1.0`; guard empty arrays and `.get()` lookups.
  - `progression_edges.gd:107, 149`: return safe empty/fallback if `perks(gd).is_empty()` or `steps.is_empty()`.
  - `character_rules.gd:108-122`: guard `if sheet != null:` before reading `sheet.total(...)`.
  - `npc_traits.gd`: move `_ensure_hash_constants()` (`L44-66`) and `cat.upbringing_cache` reads/writes (`L477, 1221-1248`) under `_cache_mutex`; call `_maybe_sync_natal(...)` in `update_waning()` (`L2025-2032`) when `hs[0]` changes/evicts.
- **Static Cache Pattern (8 modules):**
  - Follow the established bounded `Mutex` + `is_instance_id_valid` + `is_same` pattern (e.g., `DaoWay` / `CombatConstants`, max 16–64 entries). On unfrozen `GameData`, store and check `is_same` against **all** `gd.file(...)` dictionaries contributing to the cached entry (`StatSheet`: all 5 files; `CongPhap`: `cong_phap` + `character_elements`; `EquipSlots`: all 4 files; `NpcTraits`: `traits` + `world_generation`; `LinhCan`: `world_provinces`; `ItemFactory`, `BeastKeeper`, `ItemSets`: all source files).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- `production/epics/code-review-remediation/story-001-foundation-layering-and-profile-store-hardening.md`: `WorldDB` per-DB cache eviction and `CodexStore`/`AchievementStore` hardening.
- `production/epics/code-review-remediation/story-005-world-conservation-abode-and-economy-fixes.md`: `CaveAbode`, `WorldMoney`, `MoneyLedger`, and Feature economy/crafting fixes.
- Broad `ADR-0013` hardcoded realm-cap (`0..4`) removal across `item_rarity.gd`/`item_factory.gd`/`character.gd`, `ADR-0002` `rng.randf() < p` -> `RngUtils.chance()` migration, `ADR-0014` `get_record` -> `peek_record` sweep, and SRP decomposition of god classes (`npc_traits.gd`, `beast_keeper.gd`, `character.gd`, `item_card.gd`) — tracked in dedicated refactoring / ADR-drift stories.

---

## Files

*Planned code and test files:*

- `src/gameplay/character/beast_keeper.gd` (modify — fix `npc_season()` empty `beasts_opt` colony skip L1858-1862; add `consigned`/`destroyed_year` checks L1013-1016; mutex/bounded/identity guards on `_spirit_garden_nodes_cache` & `_npc_upkeep_*` L31, 151-165, 1818-1855)
- `src/gameplay/character/insect_colony_keeper.gd` (modify — add `consigned`/`destroyed_year` checks L827, 1289-1292)
- `src/gameplay/character/stat_sheet.gd` (modify — `not_run` guard L1087-1093; align `SideTree.KIND_ITEM` & `way_fx` across `build`/`build_numeric`/`build_combat`; guard `_numeric` `total()` L1217-1225; multi-file `is_same` cache check L105-125)
- `src/gameplay/character/linh_can.gd` (modify — `fmt()` rounding L521; `randf() == 1.0` OOB clamp L185; mutex/bounded/identity guard on `_land_cache` L39, 138-163)
- `src/gameplay/character/character.gd` (modify — deep-copy `diagram` setter L48-54; `_as_int` NaN/Inf guard L1226-1232; `_as_bool("false")` fix L1246-1248; int casts for `seal_seasons`/`tier`/`layers`/`realm` L1337, 1404)
- `src/gameplay/character/character_rules.gd` (modify — null-check `sheet` in `add_dan_doc()`/`add_tam_ma()` L108-122)
- `src/gameplay/character/npc_traits.gd` (modify — lock `_ensure_hash_constants()` L44-66 & `upbringing_cache` L477, 1221-1248; call `_maybe_sync_natal()` in `update_waning()` L2025-2032; multi-file `is_same` cache check L115-123, 379-381)
- `src/gameplay/items/item_card.gd` (modify — align `_root_matches()` with `CombatPower` L693-707; add 5 missing item kind branches + `is_phu_bao` L46-545)
- `src/gameplay/items/item_factory.gd` (modify — `b.max == b.min` div-by-zero L560; null pick guards L151-152, 216, 509, 556, 958-959; mutex/bounded/identity guard on `_gd_cache` L18, 29-36)
- `src/gameplay/items/item_sets.gd` (modify — mutex/bounded/identity guards on `_frozen_cache`/`_mutable_cache` L14-16, 56-80)
- `src/gameplay/items/equip_slots.gd` (modify — multi-file `is_same` cache check L32-60)
- `src/gameplay/items/pill_effects.gd` (modify — `reserved`/`consigned`/`destroyed_year`, unknown `recipe`, unknown `realm_scale` guards L28-32, 51)
- `src/gameplay/items/treasure_effects.gd` (modify — non-mutating `preview_lines()` L169-171; `randf() == 1.0` OOB guard L194, 196; `reserved`/`consigned`/`destroyed_year` & stacked `qty` decrement L24-26, 47, 74)
- `src/gameplay/cultivation/ladder.gd` (modify — `m <= 1`, `climb_growth == 1.0` guards L79-80; safe array/.get() guards L21-36, 65, 106-115)
- `src/gameplay/cultivation/progression_edges.gd` (modify — empty `perks(gd)` / `steps` guards L107, 149)
- `src/gameplay/cultivation/cong_phap.gd` (modify — multi-file `is_same` cache check L30-56)
- `tests/unit/character/stat_sheet_and_character_remediation_test.gd` (new — `BeastKeeper` empty-beasts colony upkeep, `StatSheet` 3-way parity, `LinhCan.fmt`, `Character` aliasing/coercion, `NpcTraits` natal sync & concurrency)
- `tests/unit/items/items_and_effects_remediation_test.gd` (new — `ItemCard._root_matches()` & 5 new kind branches, `TreasureEffects` non-mutating preview / stacked qty / spendability, `PillEffects` guards, `ItemFactory` div-by-zero/null, multi-file cache invalidation)
- `tests/unit/cultivation/ladder_and_edges_remediation_test.gd` (new — `Ladder` `m <= 1` / `climb_growth == 1.0` & `ProgressionEdges` empty lists)

---

## QA Test Cases

*Automated test specs (Logic):*

- **AC-1**: `BeastKeeper.npc_season()` colony upkeep & `StatSheet` 3-way parity
  - Given: (a) A `WorldDB` with `0` living NPC beasts and `>= 1` living NPC holding a Spirit Insect Colony; (b) a `Character` with a `not_run` tree effect containing `sheet_from`, an active `SideTree.KIND_ITEM` node, and a `way_fx` entry overlapping `_held_effects`.
  - When: Calling `BeastKeeper.npc_season(gd, db, ..., [])` and comparing `StatSheet.build()`, `build_numeric()`, and `build_combat()`.
  - Then: (a) Colony upkeep executes and returns `> 0.0` LT burned; (b) all 3 `StatSheet` pipelines ignore the `not_run` tree effect and agree identically on `KIND_ITEM` totals and deduplicated `way_fx` totals; curved/capped stats queried in `_numeric` mode still apply curves/caps.
  - Edge cases: `beasts_opt = null` vs `[]` produce identical colony upkeep; existing `stat_power_numeric_parity_test.gd` remains `0.000` diff.
- **AC-2**: `ItemCard`, `LinhCan.fmt`, `randf() == 1.0`, `TreasureEffects` & spendability guards
  - Given: A character with `road`-only Metal purity (`0` owned Metal root), items of all 5 newly covered kinds + `is_phu_bao`, a `LinhCan` purity of `29.999999`, a stacked treasure (`qty = 3`), and `reserved`/`consigned`/`destroyed_year` items.
  - When: Rendering `ItemCard.build()`, formatting `LinhCan.fmt(29.999999)`, calling `TreasureEffects.preview_lines()`, consuming a stacked treasure, and attempting to consume `reserved`/`consigned`/`destroyed_year` pills/treasures/feeds.
  - Then: `ItemCard._root_matches()` returns `false` for `road`-only (matching `CombatPower`) and renders dedicated lines for all 5 kinds + `is_phu_bao`; `LinhCan.fmt(29.999999) == "30"`; `preview_lines()` leaves `c.linh_can` untouched (same object/values); stacked treasure decrements `qty` to `2` instead of deleting; all `reserved`/`consigned`/`destroyed_year` items and unknown `recipe` / `realm_scale` are rejected/handled safely; and boundary index math never exceeds `size - 1` when `randf()` yields `1.0`.
  - Edge cases: Single-qty treasure (`qty = 1`) still removes the record on consumption.
- **AC-3**: Malformed-data guards, `Character` round-trip/aliasing, `NpcTraits` natal sync & multi-file cache invalidation
  - Given: Minimal/edge `GameData` fixtures (`b.max == b.min`, `m = 1`, `climb_growth = 1.0`, empty `perks`/`steps`), a `Character` with `diagram` assigned and JSON-deserialized `techniques`/`bt_fate` + `"false"` bool + `NAN` int, an NPC whose `hs[0]` health trait wanes, and unfrozen `GameData` where a secondary JSON file (`character_elements`, `world_generation`, etc.) is replaced via `set_file()`.
  - When: Running `ItemFactory`, `Ladder.level_cost()`, `ProgressionEdges`, `CharacterRules.add_dan_doc(..., null)`, `Character.from_dict()`, `NpcTraits.update_waning()`, and re-querying all 8 cached modules after secondary-file replacement.
  - Then: Zero div-by-zero, `NaN`, or null-deref crashes; mutating `c.diagram` does not mutate `c.diagram_preset_foreseen`; `_as_bool("false") == false`, `_as_int(NAN, 7) == 7`, and `seal_seasons`/`tier`/`layers`/`realm` are `TYPE_INT`; `update_waning()` syncs natal pause state; and all 8 static caches detect secondary-file replacement on unfrozen `GameData` and survive concurrent thread access cleanly.
  - Edge cases: `Character` with `diagram` set before `is_player = true` stays properly isolated.

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Automated GdUnit4 suites via balanced runner: `python -I tools/run-tests-balanced.py tests/unit/character tests/unit/items tests/unit/cultivation tests/unit/beasts` (exit code `0`, `0` failures, `0` orphans)
- Parse check on all modified `.gd` files via `godot --headless --path . -s res://.claude/scripts/godot-parse-check.gd`
- Parity check confirming `stat_power_numeric_parity_test.gd` passes with `0.000` diff

**Status**: [x] Code, tests & Story 010 GdUnit4 parity gate passed (2026-12-04; see `production/qa/code-review-remediation-gate.md`)

---

## Dependencies

- Depends on: None (can run in parallel with `story-001`, `story-002`, `story-003`, `story-005` — zero overlapping files)
- Unlocks: Clean Core rules & cache baseline for downstream gameplay/UI work
