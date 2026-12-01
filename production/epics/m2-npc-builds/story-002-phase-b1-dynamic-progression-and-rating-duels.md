# Story 002: Phase B1 Dynamic Stage-Up/Breakthrough Progression, Uncapped Runtime Slots & Rating-Backed World Duels

> **Epic**: NPC Build Generation & Cast Ratings Regeneration
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/npc-builds.md` (Rules 4d, 6a–b, 11a; Formulas F1, F4, F7; Author Ruling A1 `bound: true` manuals; `AC-NB-10`, `AC-NB-11`, `AC-NB-12`; closes `#13` OQ `#26`, `#13` OQ `#30`, `AC-ID-102`)
**Requirement**: `TR-sim-001`, `TR-combat-003`, `TR-power-002`, `TR-world-002`, `TR-world-003`, `TR-stats-001`, `TR-realms-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0003: Fight-Based Power Ratings`, `ADR-0014: World Scale, Tick Order & Simulation Budget`, `ADR-0002: Random Streams`, `ADR-0011: Save Format & WorldDB Persistence`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: `WorldTicker` invokes `BuildGenerator.on_stage_up()` and `BuildGenerator.on_breakthrough()` on keyed `"%s:npc_grow:%s:%d:%d"` streams (`ADR-0002`), committing strictly `#24`-mutated build keys via selective in-place write-back so float `linh_thach` (`MoneyLedger` conservation) and foreign `WorldDB` metadata stay intact (`ADR-0011`, `ADR-0014`), uncapping runtime gear to Rule 11 `EquipSlots` (`ADR-0013`), and routing `WorldTicker` duel underdog/kill checks exclusively through `#44` `RatingService` F7 when ratings are enabled (`ADR-0003`).
**ADR Version**: `ADR-0003`: `2026-11-29`; `ADR-0014`: `2026-11-29`; `ADR-0002`: `2026-11-29`; `ADR-0011`: `2026-11-29`; `ADR-0013`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `BuildGenerator`, `WorldTicker`, `EquipSlots`, and `RatingService` duel lookups are pure `RefCounted` GDScript (`LOW` risk); `ADR-0003` and `ADR-0014` carry `MEDIUM` risk for maintaining the single-threaded `S1–S11` tick order, `WorldTicker.tick() <= 150 ms` mean / `<= 250 ms` p99 budget, and zero `StatSheet`/`Character` allocations on non-advancing NPCs inside the seasonal people loop.

**Control Manifest Rules (this layer)**:
- Required: Seed every stage-up/breakthrough progression draw on `"%s:npc_grow:%s:%d:%d"` (`0` `session.rng` draws); call `db.mark_hook_dirty(pid)` on every realm/place change (`WorldTicker` primary owner + defensive call in `on_breakthrough()`); resolve world duels through `RatingService.world_fight()` / `rating_of()` when `ratings.enabled()` (`ADR-0003`); preserve exact `S1–S11` tick order and Formula H `|MoneyLedger.season_check().gap| < 1e-6` (`ADR-0014`).
- Forbidden: Never overwrite a `WorldDB` `people` record with full `c.to_dict()` (which truncates float `linh_thach` to `int` and drops foreign/Phase-B fields); never instantiate `Character`/`StatSheet.build()` on non-advancing NPCs inside `WorldTicker.tick()`; never use `artifacts_max = 3` as a runtime equip cap; never run `CombatService.resolve()` for NPC-vs-NPC world duels.
- Guardrail: `WorldTicker.tick()` `<= 150 ms` mean / `<= 250 ms` p99 at `>= 5,000` cultivators (`TR-world-002`); `StatSheet.build()` `< 0.5 ms` per advancing NPC (`ADR-0013`).

---

## Acceptance Criteria

*From GDD `design/gdd/npc-builds.md` (`AC-NB-10`, `AC-NB-11`, `AC-NB-12`, Rules 4d, 6a–b, 11a, F1, F4, F7):*

- [x] **Incremental `on_stage_up`, Selective In-Place Write-Back & Stage-Loss Non-Double-Pay (`AC-NB-10`, Rule 6a, F4)**: `BuildGenerator.on_stage_up(person_id, game_seed, now_season)` runs from `WorldTicker` on non-beast, non-player stage advances, computes `new_level = Ladder.stage_first_level(gd, r, stage)` and `Δpts = max(0, points_total(new_level) - points_total(c.level_peak))` (yielding `Δpts == 0` when regaining a previously lost stage without refunding or closing nodes), allocates `Δpts` incrementally on keyed stream `"%s:npc_grow:%s:%d:%d"` (leaving `session.rng` untouched and preserving all prior `tree_nodes`), advances each slotted technique (`main_tech`, `second_tech`, `aux_tech`) by `+1` layer up to `clamp(tech_layers_per_realm * (r + 1), 1, def.layers)`, and commits **strictly `#24`-mutated build keys in place** onto `rec` (never calling full `c.to_dict()` replacement) so fractional `rec["linh_thach"]` (e.g., `123.45`, `|MoneyLedger.season_check().gap| < 1e-6`) and all foreign/Phase-B keys (`joined_season`, `flags`, `abode`, `abode_slot`, `family_id`, `insect_colonies`, `beasts`, etc.) remain verbatim while `#44` `RatingService.refresh_person()` detects the `build_sig` change (`Rated → Stale`).
- [x] **Realm Breakthrough `on_breakthrough`, Held-Gear Set Equip (`#13` OQ `#30`/`AC-ID-102`), `bound: true` Manuals & Uncapped Runtime Slots (`#13` OQ `#26`) (`AC-NB-11`, Rules 4d, 6b, F1, F4)**: `WorldTicker` updates `realm_index → r'`, resets `stage = 0`, calls `db.mark_hook_dirty(pid)`, and invokes `BuildGenerator.on_breakthrough(person_id, game_seed, now_season)` (which also calls `db.mark_hook_dirty(person_id)` defensively for non-`WorldTicker` callers): (1) executes `on_stage_up` steps at `(r', 0)` (unlocking `cap_realm_min = 2` notables on CF breakthrough); (2) runs the prioritized unequipped held-gear equip pass (`tier <= r'`, not reserved/consigned: Priority 1 worn-set completion → Priority 2 `unique`/`named` → Priority 3 `tier`/`grade`/`value_of`/`item_id`), equipping Piece 2 on QR→FE breakthrough to activate `set:*` Modifiers and Effects (`AC-ID-102`; if Piece 2 was lost beforehand, `set:*` stays inactive); (3) unlocks additional auxiliary slots up to `aux_techniques_by_realm[r']` (`1 → 2` at QR→FE); (4) advances every trained craft skill (`level >= 1`, plus archetype/calling implied skill if missing) by `+skill_level_per_realm` (`+2`, capped at `skill_level_max = 9`); (5) performs Market-aware baseline refresh at `0` LT purse cost — upgrading `main_tech` only if below `max(0, r' - 1)` (stamping any materialized baseline technique manual **`bound: true`** per Author Ruling A1) and rolling `1` deterministic baseline artifact at `tier = r'` only if `max_worn_tier < r'` (skipping when Market `#20` or held heirlooms already fill tier `r'`); and (6) keeps `artifacts_max = 3` strictly as worldgen starting budget while allowing runtime NPC equipping up to full player Rule 11 `EquipSlots` capacity (`slots_runtime(c) = 5 + extra_limit(c)`, closing `#13` OQ `#26`).
- [x] **Rating-Backed World Duel Semantics & `--ratings off` Fallback (`AC-NB-12`, Rule 11a, F7)**: Externalize `elo_kill_scale: 800.0` under `world_generation.json:tick`; when `ratings != null and ratings.enabled()`, `WorldTicker` duel resolution evaluates `defeated_by_lesser` (`"humbled"` trait grant) strictly via `ratings.rating_of(winner.id) < ratings.rating_of(loser.id)` (ignoring inverted legacy `power`) and computes `duel_kill_p` via `ratio_eff = pow(10.0, clampf((R_win - R_lose) / elo_kill_scale, -2.0, 2.0))`, `kp = min(duel_kill_p * ratio_eff, duel_kill_p_max)` (handling negative/zero ratings cleanly without div-by-zero); when `ratings == null or not ratings.enabled()`, falls back verbatim to legacy `winner.power < loser.power` and `min(duel_kill_p * winner.power / max(loser.power, 1.0), duel_kill_p_max)`.

---

## Implementation Notes

*Derived from `ADR-0003`, `ADR-0014`, `ADR-0002`, `ADR-0011`, and `ADR-0013` Implementation Guidelines:*

- Extract a dedicated helper `_write_build_fields(rec: Dictionary, c: Character, update_power: bool)` in `src/gameplay/build/build_generator.gd` that mutates only the `#24`-owned build keys (`level`, `level_peak`, `tree_nodes`, `tree_points`, `capabilities`, `linh_can`, `techniques`, `main_tech`, `second_tech`, `aux_tech`, `equipped`, `equip_slots`, `skills`, `natal_item_id`, `natal_base_seasons`, `natal_anchor_season`, `natal_paused`, `diagram`, `talisman_pouch`, and cached `power` when ratings are off) onto the existing `rec` before `_db.put("people", rec)` — preserving float `linh_thach` and every foreign/Phase-B field.
- Call `on_stage_up` / `on_breakthrough` strictly inside the rare branch where an NPC actually advances stage or realm inside `WorldTicker.tick()` S2 so non-advancing NPCs incur `0` `Character`/`StatSheet` allocations (`ADR-0014`).
- In `on_breakthrough` Priority-1 held-gear equip, if all compatible Rule-11 slots are full when equipping a set-completing piece, displace the lowest-`V_appraised` compatible non-Natal, non-unique, non-set piece to unequipped surplus (which Story 004 subsequently unifies under `try_equip_acquired`).
- Ensure any manual item materialized during `on_breakthrough` baseline technique refresh or 2nd aux unlock is marked `"bound": true` so players cannot farm unbound manuals off freshly promoted NPCs (`AC-NI-31`, Author Ruling A1).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001: Worldgen `_allocate_tree` before `_equip_build`, Tier-C `thien_phu` backfill, allocator fixes, and config externalization.
- Story 003: Zero-write lazy Natal attunement & `sync_natal_pause` (CF first Natal attunement & mid-life Cap `#3` banking hooks wire in Story 003), 6-skill initialization, `scripture_pavilion` worldgen/intake ordering, and `sects[].lineage`.
- Story 004: Unified `try_equip_acquired` Market `#20` Rule 11 swap and Option A standalone beast compilation.
- Story 005: Refreshing `#17` `c.diagram` placement and `#18` `talisman_pouch` inside `on_stage_up`/`on_breakthrough`.
- Story 006: `cast_ratings.json` regeneration and 5,000-NPC performance/census gate.

---

## Files

*Modified and created code and test files:*

- `src/gameplay/build/build_generator.gd` — `_write_build_fields`, `on_stage_up`, `on_breakthrough`, prioritized held-gear set equip & surplus displacement, `bound: true` breakthrough manuals, Market-aware 0-LT baseline refresh
- `src/gameplay/world/world_ticker.gd` — S2 `on_stage_up`/`on_breakthrough` wiring (non-beast/non-player), S5 `duel_is_underdog` & `duel_kill_chance` (`RatingService` F7 + `--ratings off` fallback)
- `src/gameplay/items/equip_slots.gd` — `base_capacity`, `runtime_capacity` (F1 uncapped Rule 11 slots, closing `#13` OQ `#26`), `slot_for(..., respect_single_artifact)`
- `assets/data/world_generation.json` — externalized `tick.elo_kill_scale: 800.0`
- `tests/integration/world/npc_dynamic_progression_and_duels_test.gd` (new — 5 integration tests covering AC-1..AC-3 & edge cases)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: `on_stage_up` incremental progression, selective in-place write-back & stage-loss non-double-pay (`AC-NB-10`)
  - Given: A Qi Refining stage-0 NPC (`level = level_peak = 1`, `points_total = 2`) with `rec["linh_thach"] = 123.45` and foreign/Phase-B fields (`joined_season`, `flags`, `abode`, `family_id`, `insect_colonies`) in a `WorldDB` with `MoneyLedger` active.
  - When: Advancing stage `0 → 1` (`level = 4`, `points_total = 18`) via `WorldTicker` / `on_stage_up`, then simulating stage loss (`level = 1`, `level_peak = 4`) and regaining stage 1.
  - Then: First advance sets `level_peak == 4`, allocates `16` delta Đạo Đồ points preserving all prior `tree_nodes` with `0` `session.rng` draws, raises slotted techniques `+1` layer (`<= 3`), preserves `rec["linh_thach"] == 123.45` verbatim (`|MoneyLedger.season_check().gap| < 1e-6`) and every foreign key, and marks `#44` `Rated → Stale`; second climb computes `Δpts == 0` with zero refunded or closed nodes.
  - Edge cases: Technique already at `min(layer_cap, def.layers)` does not overflow `def.layers`.
- **AC-2**: `on_breakthrough`, `mark_hook_dirty`, `#13` OQ `#30` / `AC-ID-102` set equip, `bound: true` manuals & uncapped Rule 11 slots (`AC-NB-11`)
  - Given: (a) QR stage-3 cast member (`level_peak = 10`) wearing Piece A of 2-piece set `S2`, holding Piece B unequipped, `1` aux tech, `luyen_khi = 2` (plus a variant with `luyen_khi = 8` and a variant where Piece B was removed beforehand); (b) a peer already wearing a Market-won `tier = 1` artifact; (c) a Core Formation NPC with `slots_runtime = 11` acquiring a 4th and 5th artifact.
  - When: Executing breakthrough `0 → 1` both through `WorldTicker` and directly via `on_breakthrough()` (simulating Event/Quest invocation), and equipping 4th/5th artifacts on the CF NPC.
  - Then: `level_peak == 11`, `31` delta points allocate, `db.take_hook_dirty()` contains `pid` in both call paths; Piece B equips automatically activating `set:S2` Modifiers & Effects (not activated when Piece B was removed); `aux_tech` fills `2/2`; `luyen_khi` advances `2 → 4` (`8 → 9` capped); any materialized baseline manual has `bound == true` and costs `0` LT; baseline FE artifact rolls only when `max_worn_tier < 1` (skipped on the Market-geared peer); and the CF NPC equips all `5` artifacts cleanly without being blocked by `artifacts_max = 3`.
  - Edge cases: Breakthrough when `c.main_tech` is already higher tier than `max(0, r' - 1)` never downgrades `main_tech`.
- **AC-3**: Rating-backed `WorldTicker` duel semantics & `--ratings off` fallback (`AC-NB-12`)
  - Given: Two Core Formation NPCs `A` (`rating = 44,100.0`, legacy `power = 500`) and `B` (`rating = 43,300.0`, legacy `power = 900`), plus negative-rating QR pair (`R_win = -2,000`, `R_lose = -2,800`), tested under `ratings.enabled() == true` and `ratings.enabled() == false`.
  - When: Resolving `B` defeats `A` (`ΔR = -800`), `A` defeats `B` (`ΔR = +800`), and negative-rating `ΔR = +800` in `WorldTicker`.
  - Then: With ratings enabled, `B` beating `A` grants `A` `"humbled"` and computes `kp == 0.005 ± 1e-6`; `A` beating `B` does NOT trigger `"humbled"` and computes `kp == 0.25 ± 1e-6`; negative-rating `ΔR = +800` computes `kp == 0.25` with zero div-by-zero; with ratings disabled, `WorldTicker` uses legacy `power` verbatim.
  - Edge cases: Cross-realm `ΔR = +22,200` clamps exponent cleanly at `+2.0` (`ratio_eff == 100.0`, `kp == duel_kill_p_max`).

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/world/npc_dynamic_progression_and_duels_test.gd` — PASS (`5/5`, `0` failures, `0` errors, `0` orphans)
- Regression (build unit): `tests/unit/build/build_generator_allocator_and_config_test.gd` (`8/8`) & `tests/unit/build/build_generator_equip_test.gd` (`7/7`) — PASS (`15/15`)
- Regression (equip slots): `tests/unit/items/equip_slots_test.gd` — PASS (`13/13`)
- Regression (world ticker order, S5 ratings, 8-season determinism & save/load round-trip): `tests/unit/world/world_ticker_s11_and_order_test.gd` — PASS (`5/5`)
- Combined GdUnit4 run (`reports/report_816/results.xml`, 2026-12-01): **38/38 PASSED** (`0` failures, `0` errors, `0` skipped, `0` orphans)

**Status**: [x] Verified under GdUnit4 (Godot 4.7.1)

---

## Dependencies

- Depends on: `production/epics/m2-npc-builds/story-001-phase-b1-pipeline-cast-fidelity-and-allocator.md`
- Unlocks: `production/epics/m2-npc-builds/story-003-phase-b2-lazy-natal-six-skills-and-worldgen-wiring.md`, `production/epics/m2-npc-builds/story-004-phase-b3-unified-equip-swap-and-beast-compilation.md`, `production/epics/m2-npc-builds/story-005-phase-b4-diagrams-talisman-pouches-and-bounded-companions.md`, `production/epics/m2-npc-builds/story-006-cast-ratings-regeneration-census-and-perf-gate.md`
