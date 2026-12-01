# Story 004: Phase B3 Unified NPC Equip/Surplus-Swap Contract & Option A Standalone Spirit Beast Compilation

> **Epic**: NPC Build Generation & Cast Ratings Regeneration
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/npc-builds.md` (Rules 10, 11b; Formula F8; Author Ruling A1 Option A standalone beast compilation; `AC-NB-19`, `AC-NB-20`)
**Requirement**: `TR-combat-001`, `TR-sim-001`, `TR-stats-001`, `TR-items-001`, `TR-config-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0001: Combat Engine in Godot`, `ADR-0003: Fight-Based Power Ratings`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0014: World Scale, Tick Order & Simulation Budget`
**ADR Decision Summary**: Centralizes all post-worldgen NPC artifact equipping under `BuildGenerator.try_equip_acquired()` (honoring `#20` Rule 11 gates, Natal/unique/set protection, `_step_named_items` CF+ Natal re-selection, `sync_natal_pause`, and `#30` Rule 9 / `#20` Rule 18 bans per `ADR-0013` and `ADR-0014`), and implements Author Ruling A1 Option A standalone `c.is_beast` creature compilation in `FighterCompiler.character_build_file()` using strictly existing `BuildFileCompiler.KEYS` (`ADR-0001`, `ADR-0003`) for instant GDScript oracle, Python `fight.py`, and native packer parity without adding schema keys.
**ADR Version**: `ADR-0001`: `2026-12-01`; `ADR-0003`: `2026-11-29`; `ADR-0012`: `2026-11-29`; `ADR-0013`: `2026-11-29`; `ADR-0014`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: `ADR-0001` carries `HIGH` knowledge risk (Godot 4.5–4.7 postdate model training cutoff; GDScript 4.7 typed-return overrides and typed hot loops apply to `FighterCompiler` and combat compilation). Option A emits strictly existing `BuildFileCompiler.KEYS` (`{"name", "realm", "layers", "n_body", "n_qi", "ward", "arts", "purity", "effects", "stage_mult"}`), keeping `RatingWorkerPool` (`ADR-0003`, `MEDIUM` risk), Python `tools/design/combat_sim/fight.py`, and GDScript `BuildFileCompiler` in exact parity.

**Control Manifest Rules (this layer)**:
- Required: Keep `src/gameplay/combat/fight/` pure headless `RefCounted` with zero `Node`/`WorldDB` references in the fight loop; emit concrete plain-dict build files in `FighterCompiler.character_build_file()` using only existing `BuildFileCompiler.KEYS` (`0` new keys) and verify GDScript/Python compile parity within `1e-4`; read `creatures_linh_thu.json` v2 and `combat_rules.json` strictly through frozen `DataRegistry`/`GameData`; route post-worldgen NPC equips through selective in-place write-back preserving float `linh_thach`.
- Forbidden: Never mutate `FighterProfile` during a `Fight`; never write `beast_tags` instead of canonical `tags`; never double-apply `beast.power_mult` (`1.21×`) instead of `sqrt(beast.power_mult)` (`1.1000×`); never auto-break a Natal bond for a non-unique rolled piece; never offer `c.equipped` or `c.talisman_pouch` items in Barter/Auctions (`#30` Rule 9) or let NPCs touch `shelf_protected: true` Rule 18 par manuals.
- Guardrail: Single 1v1 headless fight resolves in `< 50 ms` (`ADR-0001`); `StatSheet.build()` `< 0.5 ms` (`ADR-0013`).

---

## Acceptance Criteria

*From GDD `design/gdd/npc-builds.md` (`AC-NB-19`, `AC-NB-20`, Rules 10, 11b, F8):*

- [x] **Unified `BuildGenerator.try_equip_acquired` & Protected-Piece Surplus-Swap Contract (`AC-NB-19`, Rule 10)**: Implement `BuildGenerator.try_equip_acquired(pid, item_id, eval_ctx)` unifying `WorldBuilder._step_named_items._equip_held`, `on_breakthrough` refresh, Market `#20` Barter/Auction wins, inheritance, and Event loot: (1) for Market acquisitions, equip iff `g_eval > 0.0 and fit_raw >= 0.0`, otherwise leave unequipped in surplus; (2) place into a free Rule-11 slot via `EquipSlots.slot_for` (honoring `single_artifact`), or if full displace the lowest-`V_appraised` compatible non-Natal (`id != c.natal_item_id`), non-unique (`not unique`), non-set-completing artifact to unequipped surplus; (3) displace a non-Natal protected piece only when the incoming piece has strictly higher `tier` or `unique == true`, and **never** auto-break an active Natal bond for a non-unique rolled piece; (4) when called from `WorldBuilder._step_named_items` on a Core Formation+ recipient, immediately re-run Rule 7 Natal target selection (preserving initial `natal_base_seasons` and `natal_anchor_season`) so worldgen `unique` pieces take Priority 1; and (5) invoke `BuildGenerator.sync_natal_pause(db, pid, now_season)` whenever an equipped or displaced base-slot artifact alters `artifact_slots` on a CF+ NPC with `natal_item_id != ""`, using selective in-place write-back preserving float `linh_thach`.
- [x] **`#30` Rule 9 Trade/Consignment Protection & `#20` Rule 18 `shelf_protected` NPC Ban (`AC-NB-19`, Rule 10)**: Enforce across `Market` / `WorldMoney` / `InteractionService` / `InteractionValidator` that `0` items referenced in `c.equipped` OR `c.talisman_pouch` ever appear in NPC Barter offers or Auction consignment lists (`#30` Rule 9, while remaining lootable on death via `db.items_on_death`), and that every NPC acquisition, barter, loot, and auction path refuses `shelf_protected: true` Rule 18 par manuals (`#20` Rule 5).
- [x] **Option A Standalone `c.is_beast` `FighterCompiler` Branch & GDScript/Python Parity (`AC-NB-20`, Rule 11b, F8, Author Ruling A1)**: Add an explicit `if c.is_beast:` branch in `FighterCompiler.character_build_file()` reading canonical `tags` (NEVER `beast_tags`, verifying `WorldBuilder._step_beasts()` writes canonical `tags`) and `creatures_linh_thu.json` v2 family data: compute `m_beast = sqrt(max(0.01, beast.power_mult))` (`1.0488088` at `1.1`), set `layers = typical[r].layers.duplicate()`, `stage_mult = Ladder.stage_mult(gd, c.stage) * m_beast`, `n_body = typical[r].n_body * m_beast` (yielding exact `1.1000×` net solo scaling, NOT `1.21×`), `n_qi = typical[r].n_qi`, `ward = {"ws_base": typical[r].ward.ws_base}`, `purity` via `scope_element`, `2` creature-native strike arts (`beast_quick`: `c_art = typical[r].arts[0].c_art, cost_share = 0.03, cooldown = 2.0`; `beast_heavy`: `c_art = typical[r].arts[1].c_art, cost_share = 0.05, cooldown = 4.0`; `element = el`, `kind = "phys" | "elem"`, `tags = ["beast:" + c.id, "creature", fam.id]`, never appending `"fights with the typical kit"` to `report`), and inline family Effects A + optional cooled Effect B with `filter: {tags: ["beast:" + c.id]}` and `beast_hook_scale = 1.0 * (0.70 if injured_seasons > 0 else 1.0)`; emit strictly existing `BuildFileCompiler.KEYS` (`0` new keys) and verify across all `21` authored beasts (including `ngoc_dieu`: `stage_mult == 1.0488 ± 1e-4`, `n_body == 1.1414 ± 1e-4`, `n_qi == 1.053`, `ward.ws_base == 47.9`, `purity == {"water": 40.0, "ice": 52.0}`) that GDScript (`BuildFileCompiler` + `FighterProfileLoader`) and Python (`tools/design/combat_sim/fight.py`) produce identical `M`, `n_body`, `n_qi`, `stage_mult`, `ward_pts`, `arts.size()`, and `effects.size()` within `1e-4`.

---

## Implementation Notes

*Derived from `ADR-0001`, `ADR-0003`, `ADR-0012`, `ADR-0013`, and `ADR-0014` Implementation Guidelines:*

- Refactor `WorldBuilder._step_named_items._equip_held` (`world_builder.gd:1068–1101`) and `on_breakthrough` gear equip calls to delegate directly to `BuildGenerator.try_equip_acquired(pid, item_id, eval_ctx)` so every post-worldgen NPC equip path shares one audited contract.
- Keep `try_equip_acquired` ready for Story 005's diagram placement refresh hook (refreshing `c.diagram` placement via `art_tags_of()` when `npc_use == true` and slotted arts change).
- In `FighterCompiler.character_build_file()`, resolve `c.is_beast` primary element `el ∈ CombatConstants.ELEMENTS` via `spirit-beasts.md` Rule 6 (`combat.strikes` → root highest-purity variant/element → family default, mapped via `combat_engine.json:CHARACTER_MODS.scope_element`) and reuse the exact `creatures_linh_thu.json` v2 inline Effect builder already validated in M1 (`m1-spirit-beasts/story-006`) so standalone beast Effects and owner-companion beast Effects share one single-sourced vocabulary.
- Verify all `21` authored beasts compile cleanly in `BuildFileCompiler`, Python `fight.py`, and headless fights (`< 50 ms`) with `0` compile errors and `0` `"fights with the typical kit"` warnings.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001–003: Phase B1/B2 pipeline, progression, lazy Natal, 6-skill mastery, and worldgen/intake ordering.
- Story 005: Flag-gated `#17` Diagrams (and `try_equip_acquired` diagram-placement refresh), `#18` Talisman pouches, and `#19` bounded procedural companions.
- Story 006: `RatingService.CAST_ASSET_FILES` selective digest and final `cast_ratings.json` regeneration (`AC-NB-24`).

---

## Files

*Implemented code and test files:*

- `src/gameplay/build/build_generator.gd` (unified `try_equip_acquired`, displacement protection, `on_breakthrough` unification, CF+ Natal re-selection & `sync_natal_pause`)
- `src/gameplay/world/world_builder.gd` (`_step_named_items._equip_held` routed to `try_equip_acquired`; verified `_step_beasts` writes canonical `tags`)
- `src/gameplay/economy/market.gd` (`#30` Rule 9 `talisman_pouch_ids` / `is_npc_protected_item` / `is_npc_offer_blocked` / `filter_npc_barter_offer` / `filter_npc_trade_offer` / `npc_auction_consignment_candidates` and `#20` Rule 18 `shelf_protected` guards)
- `src/gameplay/economy/world_money.gd` (audited; stone-only ledger & death settlement preserving float `linh_thach`; `db.items_on_death` retains equipped & `talisman_pouch` death lootability)
- `src/gameplay/interaction/interaction_service.gd` (filtered trade/barter offers, `#30` Rule 9 pouch/equipped refusal, `#20` Rule 18 `shelf_protected` refusal across gift/trade/barter/curio, post-barter `sync_natal_pause`)
- `src/gameplay/interaction/interaction_validator.gd` (`is_npc_offer_allowed` & `validate_npc_offer_list`)
- `src/gameplay/combat/fight/fighter_compiler.gd` (Author Ruling A1 Option A standalone `c.is_beast` branch `_beast_build_file` & `_compile_beast_hook` using strictly existing `BuildFileCompiler.KEYS`)
- `tests/integration/world/npc_equip_swap_and_beast_compile_parity_test.gd` (new — 4 integration test cases covering AC-1, AC-2, and AC-3 + 21-beast GDScript/Python parity)
- `tools/design/combat_sim/test_engine.py` (extended with `t_m2_nb_004_standalone_beast_compile_parity` covering all 21 authored beasts, `ngoc_dieu`, injured `0.70`, `power_mult` floor, and native Fight smoke)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Unified `try_equip_acquired`, displacement protection, `_step_named_items` Natal re-selection & `sync_natal_pause` (`AC-NB-19`)
  - Given: An NPC wearing a Natal `unique` weapon, a non-Natal 2-piece set armour (`tier = 1`), and a rolled Tier-1 armour in full compatible slots; plus a CF+ procedural NPC receiving a worldgen `unique` weapon from `_step_named_items` and a CF+ NPC whose base-slot artifact swap removes `+1` `artifact_slots`.
  - When: Calling `try_equip_acquired` with (a) Tier-2 armour (`g_eval = +0.25, fit_raw = +0.40`), (b) off-element Tier-2 weapon (`g_eval = -0.10` or `fit_raw = -0.20`), (c) strictly higher-tier (`tier = 2`) or `unique` armour when only the non-Natal Tier-1 set piece occupies the slot, (d) non-unique rolled Tier-3 weapon when only the Natal weapon occupies weapon slots, and (e) `_step_named_items` placement.
  - Then: (a) displaces the unprotected rolled Tier-1 armour to unequipped surplus while keeping Natal and set intact; (b) leaves off-build item unequipped in surplus; (c) displaces the non-Natal Tier-1 set piece cleanly; (d) refuses to break the active Natal bond (`natal_item_id` remains equipped); (e) `_step_named_items` equips via `try_equip_acquired` and re-runs Rule 7 Natal selection so the `unique` piece takes Priority 1 while preserving `natal_base_seasons`/`natal_anchor_season`; and removing base-slot `artifact_slots` triggers `sync_natal_pause` cleanly.
  - Edge cases: Incoming item with `g_eval == 0.0` fails `g_eval > 0.0` and stays in surplus; float `linh_thach` is preserved verbatim.
- **AC-2**: `#30` Rule 9 trade/consignment ban & `#20` Rule 18 `shelf_protected` ban (`AC-NB-19`)
  - Given: An NPC owning equipped artifacts, `talisman_pouch` items, unequipped surplus items, and a market/merchant shelf holding a `shelf_protected: true` Rule 18 par manual.
  - When: Querying NPC Barter offers, Auction consignment candidates, and NPC purchase/barter/loot/auction paths against the `shelf_protected` manual.
  - Then: `0` equipped items and `0` `talisman_pouch` items appear in Barter or Auction offers (only unequipped surplus appears); every NPC action targeting `shelf_protected: true` is refused cleanly.
  - Edge cases: On NPC death (`db.items_on_death`), equipped and `talisman_pouch` items remain eligible for death loot settlement.
- **AC-3**: Option A standalone `c.is_beast` compilation & GDScript/Python parity across all 21 authored beasts (`AC-NB-20`)
  - Given: `ngoc_dieu` (Ice `sable_marten`, `r = 2, stage = 0`, healthy, canonical `tags == ["sable", "companion"]`), an injured beast fixture (`injured_seasons = 2`), and all `21` authored beasts from `world_history.json`.
  - When: Compiling via `FighterCompiler.character_build_file()`, `BuildFileCompiler.compile()`, `FighterProfileLoader`, and Python `tools/design/combat_sim/fight.py`.
  - Then: Build file uses strictly existing `BuildFileCompiler.KEYS` (`0` new keys, `0` compile errors); `ngoc_dieu` matches `stage_mult == 1.0488 ± 1e-4`, `n_body == 1.1414 ± 1e-4` (`1.1000×` net), `n_qi == 1.053`, `ward.ws_base == 47.9`, `purity == {"water": 40.0, "ice": 52.0}`, `arts.size() == 2` (`beast_quick` `1.773/2.0`, `beast_heavy` `2.655/4.0`, `ice`/`elem`, `tags` containing `"beast:" + id`), `effects` holding `sable_marten` inline Effects A + B, and `report` free of `"fights with the typical kit"`; injured beast scales Effect hook by `0.70`; and GDScript vs Python `M`, `n_body`, `n_qi`, `stage_mult`, `ward_pts`, `arts.size()`, and `effects.size()` match within `1e-4` across all `21` beasts.
  - Edge cases: `beast.power_mult` floor `max(0.01, ...)` guards negative/zero config values; `r` clamps to `0..4`.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/world/npc_equip_swap_and_beast_compile_parity_test.gd` passing under GdUnit4 + Python `python -I tools/design/combat_sim/test_engine.py` standalone beast compile parity assertion passing

**Status**: [x] Verified 2026-12-01
- `python -I tools/run-tests-balanced.py --jobs 1 tests/integration/world/npc_equip_swap_and_beast_compile_parity_test.gd` -> **PASS: 4 cases across 1 unit (0 errors, 0 failures)** (including 21/21 authored Spirit Beast GDScript vs Python `fight.py` parity within `1e-4` and `< 50 ms` headless `FightBackend.run`)
- `python -I tools/run-tests-balanced.py --jobs 4 tests/integration/world/npc_equip_swap_and_beast_compile_parity_test.gd tests/integration/world/npc_lazy_natal_and_skills_test.gd tests/unit/world/cast_builds_test.gd tests/unit/combat/fighter_compiler_character_test.gd tests/unit/combat/fighter_compiler_test.gd tests/unit/combat/fight_native_parity_test.gd tests/unit/economy tests/unit/interaction` -> **PASS: 157 cases across 21 units in 3 buckets (0 errors, 0 failures)**
- `python -I tools/design/combat_sim/test_engine.py` -> **PASS: 423 assertions, 0 failed (exit 0)**

---

## Dependencies

- Depends on: `production/epics/m2-npc-builds/story-002-phase-b1-dynamic-progression-and-rating-duels.md`, `production/epics/m2-npc-builds/story-003-phase-b2-lazy-natal-six-skills-and-worldgen-wiring.md`
- Unlocks: `production/epics/m2-npc-builds/story-005-phase-b4-diagrams-talisman-pouches-and-bounded-companions.md`, `production/epics/m2-npc-builds/story-006-cast-ratings-regeneration-census-and-perf-gate.md`
