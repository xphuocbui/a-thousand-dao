# Story 005: Phase B4 Flag-Gated Combat Formation Diagrams, Real-Fight Talisman Pouches & Bounded Procedural Companions

> **Epic**: NPC Build Generation & Cast Ratings Regeneration
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/npc-builds.md` (Rules 6a–b [Step 7 diagram/pouch refresh], 9a–c, 10 [diagram refresh]; Formulas F6, F8; `AC-NB-21` [Parts 1–3], `AC-NB-22`, `AC-NB-23`; closes `#19` OQ `#1`)
**Requirement**: `TR-sim-001`, `TR-combat-001`, `TR-world-001`, `TR-world-002`, `TR-items-001`, `TR-config-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0001: Combat Engine in Godot`, `ADR-0002: Random Streams`, `ADR-0003: Fight-Based Power Ratings`, `ADR-0011: Save Format & WorldDB Persistence`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`, `ADR-0014: World Scale, Tick Order & Simulation Budget`
**ADR Decision Summary**: Adds flag-gated Phase B4 NPC combat loadouts: pre-selected `#17` `person.diagram` using lightweight `BuildGenerator.art_tags_of()` (zero `FighterProfile` construction) for `O(1)` compile behind `crafting_diagrams.json:npc_use` (`ADR-0001`, `ADR-0014`), `#18` `phu_luc`/`talisman_maker` real-fight `talisman_pouch` on keyed `"%s:npc_talisman:%s:%d"` streams strictly excluded from `#44` `RatingService` and `#30` trade (`ADR-0002`, `ADR-0003`), and `#19` bounded procedural companions (`npc_generated_beasts_max = 80`, `npc_generated_colonies_max = 40`) behind `npc_companions_enabled` on `"%s:npc_comp:%s"` with conserved `BeastKeeper.npc_season()` upkeep (`ADR-0014`), all persisted cleanly under `SAVE_VERSION = 3` (`ADR-0011`, `ADR-0012`).
**ADR Version**: `ADR-0001`: `2026-12-01`; `ADR-0002`: `2026-11-29`; `ADR-0003`: `2026-11-29`; `ADR-0011`: `2026-11-29`; `ADR-0012`: `2026-11-29`; `ADR-0014`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: `ADR-0001` carries `HIGH` knowledge risk because pre-selected `person.diagram`, real-fight `talisman_pouch`, and procedural companion loadouts feed into `FighterCompiler` and `CombatService` (pure headless `RefCounted` GDScript with typed loops and Godot 4.7 typed-return overrides). `ADR-0011`, `ADR-0012`, and `ADR-0014` carry `MEDIUM` risk for `SAVE_VERSION = 3` additive persistence, frozen config access, and bounded world-scale budgets.

**Control Manifest Rules (this layer)**:
- Required: Seed talisman pouch rolls on `"%s:npc_talisman:%s:%d"` and procedural companion rolls on `"%s:npc_comp:%s"` via `RngUtils.stable_hash()` (`0` `session.rng` draws); persist `diagram`, `talisman_pouch`, `beasts`, and `insect_colonies` under `SAVE_VERSION = 3` additive defaults; keep `npc_use = false` and `npc_companions_enabled = false` as defaults until Story 006 census gates pass; route all procedural companion seasonal upkeep through `BeastKeeper.npc_season()` (`MoneyLedger.burn_many(..., "craft_fuel")`, Formula H `|gap| < 1e-6`).
- Forbidden: Never construct a full `FighterProfile` / `BuildFileCompiler` during worldgen diagram selection; never assign `special` or `manual_only` diagrams at worldgen; never spawn `is_phu_bao == true` items on generic procedural NPCs; never include finite `talisman_pouch` items in `#44` `RatingService` panels/`build_sig(p)` or `#30` Rule 9 Barter/Auction offers; never dump obsolete pouch stacks into tradable inventory on breakthrough refill.
- Guardrail: Hard worldgen companion bounds `<= 80` procedural beasts and `<= 40` procedural colonies (`ADR-0014`); `O(1)` diagram compile via `Diagrams.panel_payload()`.

---

## Acceptance Criteria

*From GDD `design/gdd/npc-builds.md` (`AC-NB-21` [Parts 1–3], `AC-NB-22`, `AC-NB-23`, Rules 6a–b, 9a–c, 10, F6, F8):*

- [x] **Flag-Gated `#17` Pre-Selected `person.diagram`, Lightweight `art_tags_of()` & Art-Change Refresh (`AC-NB-21` Parts 1–3, Rule 9a, F6)**: When `crafting_diagrams.json:npc_use == false` (default until Story 006 census), all non-authored NPCs stay on the default art line (`c.diagram == {}`); when `npc_use == true`, `BuildGenerator` and `CastBuilds` (unless `b.diagram` is hand-authored) pre-select and persist `c.diagram = {"id": d.id, "level": 1, "placement": pick.placement, "lay": true}` using a lightweight `BuildGenerator.art_tags_of(c, gd, db, sheet)` extractor (reading slotted unlocked technique abilities + `CombatPower.controlled().used` named/base `common_art` IDs and tags directly from `combat_library.json` with **zero** `FighterProfile`/`BuildFileCompiler` construction) and enforcing all five gates: (1) `d.realm_min <= r` and `d.skill_min <= tran_phap`; (2) `Diagrams.open_count(d, 1) <= slots_by_realm[r] + int(sheet.total("bonus_slots"))`; (3) `Diagrams.can_set(d, slot_count, p_reserved, eff, k.reserve_cap, l_eff).ok`; (4) excluding ALL `sects_teaching.json:special` and `sects_teaching.json:manual_only` (`phong_hoa_luan`, `van_tuong`) diagrams; and (5) `sects_teaching.json:sects` rank gate (or starter `truong_xa`) for sect members vs `d.grade <= 1` for loose cultivators; `Diagrams.panel_payload()` compiles `c.diagram` in `O(1)` without scanning the catalogue at compile time; and `on_stage_up`, `on_breakthrough`, and `try_equip_acquired` refresh `c.diagram.placement` whenever slotted arts change so `0` dead `art.id`s remain.
- [x] **`#18` Real-Fight Talisman Pouch, `#44` Exclusion, `#30` Trade Protection, Clean Refill & Zero Random *Phù Bảo* (`AC-NB-22`, Rule 9b, F6)**: Externalize `talisman_lower_tier_chance: 0.35` in `world_generation.json:npc_builds`; generate `c.talisman_pouch` strictly for NPCs with `c.skill_level("phu_luc") >= 1` or `NpcTraits.held(c).has("talisman_maker")` on keyed stream `"%s:npc_talisman:%s:%d"` (`n_templates = 1` at `r <= 1` or `2` at `r >= 2`, `pouch_tier = clamp(r - (1 if u < talisman_lower_tier_chance and r > 0 else 0), 0, r)`, `pouch_qty = clamp(1 + floor(phu_luc / 3), 1, 3)`, drawn strictly from non-`pha_canh`, non-`requires_pattern` combat/prep talismans in `crafting_talismans.json` matching owned elements or elementless, `0` random `is_phu_bao == true` ever spawned); store pouch slips as real `WorldDB` items (`owner_id = c.id`) compiled **only** by `CombatService` for live player/event fights while leaving `RatingService.build_sig(p)` and `#44` panel ratings bit-identical on pouch mutation (`talismans.md:142`); exclude all `talisman_pouch` item IDs from `#30` Rule 9 Barter/Auction offers (while keeping them lootable on death via `items_on_death`); and cleanly delete/replace obsolete prior pouch item rows in `WorldDB` on `on_breakthrough` refill (`0` surplus leak into tradable inventory).
- [x] **`#19` Bounded Procedural Companions (`80` Beasts / `40` Colonies), Conserved Upkeep & `SAVE_VERSION = 3` Persistence (`AC-NB-23`, Rule 9c, F8)**: Externalize `npc_companions_enabled: false`, `npc_beast_tamer_spawn_chance: 0.25`, `npc_insect_tamer_spawn_chance: 0.10`, `npc_generated_beasts_max: 80`, and `npc_generated_colonies_max: 40` in `world_generation.json:npc_builds`; when `npc_companions_enabled == false`, spawn `0` procedural companions (strictly the `21` authored beasts with canonical `tags`); when `npc_companions_enabled == true`, iterate eligible procedural non-cast, non-beast cultivators (`ngu_thu >= 1` or `beast_tamer`) in deterministic creation order on `"%s:npc_comp:%s"`, spawning at most `1` Spirit Beast (`beast.realm_index <= owner.realm_index`, cap `npc_generated_beasts_max = 80`) and/or `1` starter Spirit Insect Colony (`tier <= min(1, owner.realm_index)`, cap `npc_generated_colonies_max = 40`), stopping cleanly at caps; verify `WorldTicker.tick()` with `BeastKeeper.npc_season()` preserves Formula H `|MoneyLedger.season_check().gap| < 1e-6`; and verify `diagram`, `talisman_pouch`, `beasts`, and `insect_colonies` round-trip cleanly under `SAVE_VERSION = 3`.

---

## Implementation Notes

*Derived from `ADR-0001`, `ADR-0002`, `ADR-0003`, `ADR-0011`, `ADR-0012`, and `ADR-0014` Implementation Guidelines:*

- Keep `crafting_diagrams.json:npc_use` (`false`) and `world_generation.json:npc_builds.npc_companions_enabled` (`false`) at safe off-defaults in this story; unit/integration tests override those flags in isolated test `GameData` instances before Story 006 executes the 5,000-NPC Balance Harness census gates.
- Implement `BuildGenerator.art_tags_of(c, gd, db, sheet)` strictly from unlocked technique abilities + `CombatPower.controlled(c, gd, db, sheet).used` weapon/named `common_art` lookups in `combat_library.json` so worldgen diagram choosing adds negligible cost without allocating `FighterProfile`s.
- In `Diagrams.compile_for_info()` / `Diagrams.panel_payload()`, consume persisted `c.diagram` in `O(1)` when present rather than scanning `crafting_diagrams.json` on every fight compilation.
- On `on_breakthrough` talisman pouch refill, delete superseded pouch item records from `WorldDB` (`db.erase("items", old_id)`) before storing the new realm's pouch items so unbacked talisman stacks never enter NPC tradable surplus.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001–004: Phases B1–B3 pipeline, dynamic progression, lazy Natal, 6-skill mastery, worldgen/intake ordering, `try_equip_acquired`, and Option A standalone beast compilation.
- Story 006: Full `5,000`-NPC Balance Harness census verifying `diagram_share_max <= 0.25` (`#17` OQ `#6`), flipping production rollout flags, selective `CAST_ASSET_FILES` digest, and final `cast_ratings.json` regeneration (`AC-NB-24`).
- M3 (`m3-localization`): Any localization overlay or `.po` translation work for diagram, talisman, or beast display strings.

---

## Files

*Planned code and test files:*

- `src/gameplay/build/build_generator.gd`
- `src/gameplay/world/cast_builds.gd`
- `src/gameplay/world/world_builder.gd`
- `src/gameplay/crafting/diagrams.gd`
- `src/gameplay/crafting/talismans.gd`
- `src/gameplay/character/beast_keeper.gd`
- `src/gameplay/character/insect_colony_keeper.gd`
- `src/gameplay/character/character.gd`
- `src/gameplay/combat/fight/combat_service.gd`
- `src/gameplay/combat/fight/fighter_compiler.gd`
- `src/gameplay/combat/ranking/rating_service.gd`
- `assets/data/world_generation.json`
- `assets/data/crafting_diagrams.json`
- `tests/integration/world/npc_phase_b4_loadouts_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: `#17` pre-selected `person.diagram`, 5 eligibility gates, `art_tags_of()` & art-change refresh (`AC-NB-21` Parts 1–3)
  - Given: Isolated test `GameData` toggled between `npc_use = false` and `npc_use = true`, fixtures covering sect members at varying ranks, loose cultivators, an NPC with high ward/Effect `p_reserved` exceeding `reserve_cap = 0.90` on heavy diagrams, and an NPC undergoing `on_stage_up` (new unlocked ability) and `try_equip_acquired` (weapon swap).
  - When: Building NPCs, compiling via `Diagrams.panel_payload()`, and mutating slotted arts via `on_stage_up` and `try_equip_acquired`.
  - Then: `npc_use == false` leaves `c.diagram == {}`; `npc_use == true` persists valid `c.diagram` using `art_tags_of()` (`0` `FighterProfile` constructions), selects `0` `special` or `manual_only` (`phong_hoa_luan`, `van_tuong`) diagrams, respects `sects_teaching.json` rank / `realm_min` / `tran_phap` `skill_min` / `slots_by_realm + bonus_slots` / `Diagrams.can_set` `reserve_cap`, compiles in `O(1)` via `Diagrams.panel_payload()`, and leaves `0` dead `art.id`s in `c.diagram.placement` after art changes.
  - Edge cases: When no allowed diagram beats `fit_min` or fits `reserve_cap`, `c.diagram` cleanly stays `{}` (default plain art line).
- **AC-2**: `#18` real-fight `talisman_pouch`, `#44`/`#30` exclusions, clean breakthrough refill & zero random *Phù Bảo* (`AC-NB-22`)
  - Given: `200` procedural NPCs spanning `talisman_maker` / `phu_luc >= 1` and non-talisman callings across realms `0..4`.
  - When: Inspecting pouches, running a live `CombatService` fight vs `#44` `RatingService.build_sig(p)` / panel, querying `#30` Barter/Auction offers, running `on_breakthrough` refill, and triggering `db.items_on_death`.
  - Then: Only `phu_luc >= 1` / `talisman_maker` carry `talisman_pouch` (`1–2` templates, `1–3` qty, `tier <= r`, `0` `pha_canh`); `0 / 200` carry `is_phu_bao == true`; talismans fire in live `CombatService` fights; mutating `talisman_pouch` leaves `RatingService.build_sig(p)` and `#44` ratings bit-identical; `0` pouch item IDs appear in Barter/Auction offers; `on_breakthrough` deletes prior pouch item rows cleanly (`0` orphaned tradable slips); and `items_on_death` includes pouch items on death.
  - Edge cases: `r == 0` forces `pouch_tier == 0`; `phu_luc == 0` on a `talisman_maker` (pre-backfill) yields `pouch_qty == 1`; `phu_luc == 9` clamps `pouch_qty == 3`.
- **AC-3**: `#19` bounded procedural companions (`80/40`), conserved upkeep & `SAVE_VERSION = 3` round-trip (`AC-NB-23`)
  - Given: A continent generated with `npc_companions_enabled == false` vs `npc_companions_enabled == true` (plus a cap-stress fixture with `npc_generated_beasts_max = 80`, `npc_generated_colonies_max = 40`).
  - When: Generating the world, ticking `WorldTicker.tick()` with `BeastKeeper.npc_season()`, and running a `SAVE_VERSION = 3` save/load round-trip.
  - Then: Flag `false` spawns `0` procedural companions (strictly `21` authored beasts with canonical `tags`); flag `true` spawns `<= 80` procedural beasts (`beast.realm_index <= owner.realm_index`) and `<= 40` colonies (`tier <= min(1, r)`), all owned by `ngu_thu >= 1` / `beast_tamer`; `WorldTicker.tick()` yields Formula H `|MoneyLedger.season_check().gap| < 1e-6`; and `diagram`, `talisman_pouch`, `beasts`, and `insect_colonies` survive save/load identically.
  - Edge cases: Setting caps to `0` spawns `0` procedural companions cleanly even with `npc_companions_enabled == true`.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/world/npc_phase_b4_loadouts_test.gd` — 3 cases (`AC-1` / `AC-NB-21`, `AC-2` / `AC-NB-22`, `AC-3` / `AC-NB-23`), PASS (0 errors, 0 failures, 0 orphans)

**Status**: [x] Verified under headless GdUnit4 (`python -I tools/run-tests-balanced.py --jobs 4 tests/integration/world/npc_phase_b4_loadouts_test.gd tests/integration/world/npc_equip_swap_and_beast_compile_parity_test.gd tests/integration/world/npc_lazy_natal_and_skills_test.gd tests/unit/session/save_load_hardening_test.gd tests/unit/crafting/diagrams_test.gd tests/integration/session/q4_combat_odds_and_diagram_presets_test.gd tests/unit/world/cast_builds_test.gd` -> **PASS: 49 cases across 7 units**, 0 errors, 0 failures, 0 orphans, exit code 0)

---

## Dependencies

- Depends on: `production/epics/m2-npc-builds/story-003-phase-b2-lazy-natal-six-skills-and-worldgen-wiring.md`, `production/epics/m2-npc-builds/story-004-phase-b3-unified-equip-swap-and-beast-compilation.md`
- Unlocks: `production/epics/m2-npc-builds/story-006-cast-ratings-regeneration-census-and-perf-gate.md`
