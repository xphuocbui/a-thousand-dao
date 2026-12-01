# Story 006: `#10` Đạo Đồ — 4 Pending Out-of-Fight Tree Effects & Burning Lifespan Host Hook

> **Epic**: Guidance Layer & Đạo Đồ Polish (Tầng Chỉ Dẫn & Đạo Đồ)
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/dao-do.md` (Known gaps in the build — 4 out-of-fight tree Effects Pending non-combat hosts), `design/gdd/effects.md` (Đạo Đồ Effects: *Alchemist's Heart*, *Earth Vein Tap*, *Spirit Garden*, *Sun That Never Sets*, *Burning Lifespan* `AC-EF-39`), `design/dao-do/tree-effects-engine.md`
**Requirement**: `TR-dao-002`, `TR-effects-001`, `TR-meridian-001`, `TR-combat-001`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0004: Đạo Đồ from the Drawn Map`, `ADR-0001: Combat Engine in Godot`, `ADR-0002: Random Streams`, `ADR-0012: Data-Driven Config & Registry`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0014: World Scale, Tick Order & Simulation Budget`
**ADR Decision Summary**: All Đạo Đồ tree Effects stay validated JSON records in `assets/data/combat_effects.json` loaded via `DataRegistry`/`GameData` (`ADR-0004`, `ADR-0012`) and run identically across combat engines where combat-side rules apply (`ADR-0001`, `ADR-0002`), while their out-of-fight triggers and closings route cleanly through their owning gameplay hosts (`SpiritField`/`BeastKeeper`, `CharacterRules`/`GameSession`, `Alchemy`/`PillEffects`, `StatSheet`, `EventResolver`, `ADR-0013`) without degrading the NPC Đạo Đồ allocator budget (`<= 50 ms` at `566` pts, `<= 5 ms` at `120` pts, `ADR-0014`).
**ADR Version**: `ADR-0004`: `2026-11-19`; `ADR-0001`: `2026-12-01`; `ADR-0002`: `2026-11-29`; `ADR-0012`: `2026-11-29`; `ADR-0013`: `2026-11-29`; `ADR-0014`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: `ADR-0001` carries `HIGH` knowledge risk because any combat-side Effect change (*Earth Vein Tap*, *Burning Lifespan*) must land across GDScript (`effect_runner.gd`), Python (`tools/design/combat_sim/`), and native C++ (`native/fight_core/` if active) in parity with typed hot loops and explicit `return` on GDScript 4.7 typed-return overrides; out-of-fight host wiring is plain `RefCounted` GDScript (`LOW` risk).

**Control Manifest Rules (this layer)**:
- Required: Keep all Effects validated JSON records in `assets/data/combat_effects.json` with zero unknown vocabulary tokens at load (`ADR-0001`, `ADR-0012`); route static closing penalties (such as `tam_ma_resist_pct -30%` on *Sun That Never Sets*) through `StatSheet` in one `static` channel only (never double-applied in both `StatSheet` and host code); keep `Fight` pure headless `RefCounted` so *Burning Lifespan* reports `life_costs` years in `FightResult` and lets the caller (`EventResolver`/`GameSession`) apply it to `Character.age` (`ADR-0001`); preserve `BuildGenerator.allocate()` determinism (`tree_alloc_max_pops = 2000`) and timing (`<= 50 ms` at 566 pts, `<= 5 ms` at 120 pts, `ADR-0014`).
- Forbidden: Never write Effects as ad-hoc GDScript subclasses bypassing `combat_effects.json`; never mutate `Character.age` directly inside headless `Fight` (must report via `FightResult.life_costs`); never delete existing owned Spirit Beasts when *Spirit Garden*'s closing overrides `beast_slots_total` to `min(1, ...)`; never load compilable tree Effects as `Pending` once their host exists (`ADR-0004`).
- Guardrail: `BuildGenerator.allocate()` `<= 50 ms` at `566` pts / `<= 5 ms` at `120` pts (`TR-meridian-001`); single combat fight `< 50 ms` headless (`ADR-0001`); `StatSheet.build()` `< 0.5 ms` (`ADR-0013`).

---

## Acceptance Criteria

*From GDD `design/gdd/dao-do.md` (Known gaps in the build) and `design/gdd/effects.md` (`AC-EF-39`, Đạo Đồ Effects table):*

- [x] ***Spirit Garden (Linh Viên, `#6496`)* & *Sun That Never Sets (Bất Lạc Nhật, `#8995`)* Host Wiring**: Holding *Spirit Garden* reduces spirit field herb ripening time by `1` season (`herb_field.gd` + reflected cleanly in `Advisor.plant_plan()` / `years_until` / `retreat_until_ripe()`) and enforces its closing (`beast_slots_total = min(1, ...)` for new taming/hatching via `BeastKeeper`/`StatSheet` without deleting any already-owned Spirit Beasts per `spirit-beasts.md` Rule 5); holding *Sun That Never Sets* grants `+1` permanent `dao_tam` per cultivating season in `GameSession._pass_season()` capped at `+10` per realm (persisted additively under `SAVE_VERSION = 3` and reset on realm breakthrough), and enforces its closings (`stealth` resolves to `0`, Capability `#20` *Concealed Breath* cannot act / is listed suppressed, and `tam_ma_resist_pct -30%` applies through one `static` `StatSheet` channel).
- [x] ***Alchemist's Heart (Đan Tâm, `#2978`)* & *Earth Vein Tap (Địa Mạch Dẫn, `#3839`)* Host Wiring**: Holding *Alchemist's Heart* applies its out-of-fight closing (pill toxicity `dan_doc` fades at `0.5×` normal decay rate in `CharacterRules`/`GameSession`) and doubles the first combat/host pill effect per fight (`pill_double` in single C++17 engine `V_BURN_PILL`, zero `Pending`/`not_run` status on its validated JSON record); holding *Earth Vein Tap* evaluates live active combat formation standing (`own.field_up` combining laid `#17` Diagrams `formation_standing` and `"field"` stance in the single C++17 engine, parity across Godot & Python) to grant `linh_luc_regen_inc_pct +50` (`regen: 0.0175`) while an own formation stands and `0` linh lực regeneration (`no_regen`) while no own formation stands.
- [x] ***Burning Lifespan (Nhiên Thọ, `#2893`)* `FightResult.life_costs` Hook (`AC-EF-39`), JSON Validation & Allocator Non-Regression (`TR-dao-002`, `TR-meridian-001`, `TR-effects-001`)**: When *Burning Lifespan* fires in combat (`health <= 30%`, once per fight), headless `Fight` reports `0.02 × L_base` years lost in `FightResult.life_costs` on both win and loss without mutating `Character.age` during the fight (`AC-EF-39`), and the caller (`EventResolver.fight_check()` / `CombatService.apply_life_costs()`) applies those burned years to `Character.age` after fight resolution (surfacing cleanly via `StateSnapshot` `"age_burn"`); all 4 former-`Pending` tree Effects + *Burning Lifespan* validate cleanly in `assets/data/combat_effects.json` (`tree_effects_check.py` / `dao_do_effects_test.gd` report `0` unhandled non-combat pending Effects on shipped hosts); and `BuildGenerator.allocate()` stays deterministic and within `<= 50 ms` at `566` pts / `<= 5 ms` at `120` pts (`AC-KMD-54`).

---

## Implementation Notes

*Derived from `ADR-0004`, `ADR-0001`, `ADR-0012`, `ADR-0013`, and `ADR-0014` Implementation Guidelines:*

- Keep `assets/data/combat_effects.json` as the single Effect SSOT regenerated/verified alongside `tools/design/dao_do_rework/content/tree_effects.py` so `export_game.py --check` and `DataRegistry` load validation remain 100% green.
- For *Earth Vein Tap* and *Burning Lifespan*, land any combat-loop vocabulary addition simultaneously in Python (`tools/design/combat_sim/engine.py`), GDScript (`src/gameplay/combat/fight/`), and native C++ (`native/fight_core/` if present) with shared parity fixtures (`tests/parity/fixtures/`), matching `ADR-0001` / `ADR-0015` three-engine parity rules.
- For *Sun That Never Sets*'s `+10` per-realm `dao_tam` cap, store the per-realm counter additively on `Character` under `SAVE_VERSION = 3` (default `0`, reset on great breakthrough) so save/load round-trips preserve exact remaining cap without bumping `SAVE_VERSION`.
- Verify *Spirit Garden*'s `-1` season ripening bonus integrates with `HerbField` AND `Advisor.plant_plan()` so displayed `T_k` and `retreat_until_ripe()` projections stay exact.

---

## Out of Scope

*Handled by neighbouring stories or later milestones — do not implement here:*

- Story 007: Dedicated `#10` Đạo Đồ Side-Tree tab UI for cultivation techniques & items and `DaoDoScreen` UX polish.
- Content pass / user review items (`design/dao-do/content-decisions.md` #1–34 and the 257 lines waiting on Light arts / future hosts per `tree-effects-engine.md:76`).
- M3 (`m3-the-way-alpha`): `#39` The Way graph loader and capstones.

---

## Files

*Implemented code, data, single C++17 combat engine (post-`e18b7e3b9`), and test files:*

- Data & generators: `assets/data/combat_engine.json`, `assets/data/combat_effects.json`, `tools/design/dao_do_rework/content/tree_effects.py`, `tools/design/combat_sim/tree_effects_check.py`
- Single C++17 combat engine & C API (rebuilt all 3 Windows DLLs: `bin/windows/fight_core.windows.template_debug.x86_64.dll`, `bin/windows/fight_core.windows.template_release.x86_64.dll`, `bin/windows/fight_core_py.dll`):
  - `native/fight_core/src/{types.hpp, effect_runner.hpp, fight_engine.hpp, pack_common.hpp, build_compiler.hpp, fight_core.cpp, fight_probe.cpp}`
  - `native/fight_core/c_api/{fight_c_internal.hpp, fight_c_probe.cpp}`
- Godot & Python combat bridges:
  - `src/gameplay/combat/fight/{combat_constants.gd, fighter_profile.gd, fight_result.gd, combat_service.gd}`
  - `src/gameplay/combat/fight/native/{native_pack.gd, native_unpack.gd}`
  - `src/gameplay/crafting/diagrams.gd`
  - `tools/design/combat_sim/{engine.py, _native_pack.py, _native_bridge.py, test_engine.py}`
- Out-of-fight gameplay hosts & caller hooks:
  - `src/gameplay/dao_do/dao_do_tree.gd`
  - `src/gameplay/character/{character.gd, character_rules.gd, stat_sheet.gd}` (existing `beast_keeper.gd` `has_spirit_garden` / `capacity_breakdown` verified unchanged)
  - `src/gameplay/cultivation/cultivation_rules.gd`
  - `src/gameplay/crafting/herb_field.gd`
  - `src/gameplay/session/{advisor.gd, game_session.gd}`
  - `src/gameplay/events/{event_engine.gd, event_resolver.gd}`
- Tests:
  - `tests/unit/dao_do/dao_do_out_of_fight_effects_test.gd` (new, 8 cases)
  - `tests/unit/dao_do/dao_do_effects_test.gd` (updated, 9 cases)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: *Spirit Garden* & *Sun That Never Sets* host behavior, caps & closings
  - Given: (a) A cultivator holding *Spirit Garden* (`#6496`) with planted herbs and `2` already-owned Spirit Beasts; (b) a cultivator holding *Sun That Never Sets* (`#8995`) cultivating across `12` seasons in one realm, then breaking through, and also holding Capability `#20` (*Concealed Breath*)
  - When: Advancing seasons, attempting to tame/hatch a new beast under *Spirit Garden*, checking `StatSheet` / stealth / Cap `#20`, and round-tripping save/load
  - Then: *Spirit Garden* ripens herbs `1` season earlier, preserves existing `2` owned beasts, and caps new taming/hatching slots at `min(1, ...)`; *Sun That Never Sets* grants `+1` permanent `dao_tam` per cultivating season capped at `+10` per realm (resetting cap on great breakthrough), sets stealth to `0`, suppresses Cap `#20`, applies `-30%` `tam_ma_resist_pct` once via `StatSheet`, and round-trips cleanly across save/load.
  - Edge cases: Non-cultivating seasons (travel/explore) do not trigger *Sun That Never Sets* `dao_tam` gain; removing/reloading save preserves exact per-realm counter.
- **AC-2**: *Alchemist's Heart* & *Earth Vein Tap* host & dual-engine combat behavior
  - Given: (a) A cultivator holding *Alchemist's Heart* (`#2978`) with elevated `dan_doc` across seasonal decay and triggering first pill effect; (b) a fighter holding *Earth Vein Tap* (`#3839`) fighting once with an active standing formation and once with no formation standing
  - When: Running seasonal toxicity decay, pill application, and paired GDScript + Python combat fights on fixed seeds
  - Then: *Alchemist's Heart* halves `dan_doc` decay rate and doubles the first eligible pill effect once per fight; *Earth Vein Tap* grants `+50%` `linh_luc_regen_inc_pct` while an own formation stands and suppresses linh lực regeneration (`0` regen) when no formation stands, matching between GDScript and Python within `1e-6`.
  - Edge cases: *Earth Vein Tap* in an ambush where the formation was not laid / broke immediately switches to `0` regen cleanly.
- **AC-3**: *Burning Lifespan* `FightResult.life_costs` (`AC-EF-39`), JSON validation & allocator budget (`TR-meridian-001`)
  - Given: A fighter holding *Burning Lifespan* (`#2893`) at realm base lifespan `L = 200` falling to `<= 30%` HP in both a winning fight and a losing fight, plus `dao_do_effects_test.gd` and allocator timing check
  - When: Resolving both fights through `CombatService` / `EventResolver` and inspecting `FightResult.life_costs`, post-fight `Character.age`, JSON validation, and `BuildGenerator.allocate()` timing
  - Then: `FightResult.life_costs` reports `0.02 * 200 = 4.0` years lost on both win and loss without mutating `Character.age` inside `Fight`; caller adds `4.0` years to `Character.age` after resolution; `DataRegistry` / `combat_effects.json` loads with `0` validation errors; and `BuildGenerator.allocate()` stays deterministic and within `<= 50 ms` at `566` pts / `<= 5 ms` at `120` pts.
  - Edge cases: If fighter never falls to `<= 30%` HP, *Burning Lifespan* does not fire and `life_costs` reports `0.0` years burned.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/unit/dao_do/dao_do_out_of_fight_effects_test.gd` and updated `tests/unit/dao_do/dao_do_effects_test.gd` — must exist and pass under GdUnit4 (plus Python `test_engine.py` / `tree_effects_check.py` parity green)

**Status**: [x] Verified & Passing (2026-12-01)

- **Native C++17 builds (all 3 DLLs rebuilt cleanly, exit 0)**:
  - `native/fight_core/build.sh` -> `bin/windows/fight_core.windows.template_debug.x86_64.dll` (2,130,432 B) & `bin/windows/fight_core.windows.template_release.x86_64.dll` (1,865,728 B)
  - `native/fight_core/build_py.sh` -> `bin/windows/fight_core_py.dll` (1,245,184 B)
- **Python verification gates (all exit 0)**:
  - `python -I tools/design/dao_do_rework/content/tree_effects.py --check` -> `same`
  - `python -I tools/design/dao_do_rework/content/export_game.py --check` -> exit `0`
  - `python -I tools/design/combat_sim/tree_effects_check.py` -> `0` Pending/not_run; `Earth Vein Tap changes 12/12 seeds`; `Spirit Garden Out-of-fight host (herb_field)`; `Sun That Never Sets Out-of-fight host (cultivation)`
  - `python -I tools/design/combat_sim/export_combat_library.py --check` -> `same`
  - `python -I tools/design/combat_sim/parity_export.py --check --quick` -> all fixtures `same`
  - `python -I tools/design/combat_sim/test_engine.py` -> **439 PASS, 0 FAIL** (including `t_m2_gd_006_tree_effects_and_burning_lifespan`)
- **Headless GdUnit4 suites via `python -I tools/run-tests-balanced.py` (all exit 0, 0 errors, 0 failures, 0 orphans)**:
  - Full regression + parity run (`--jobs 4`): `tests/unit/dao_do/dao_do_out_of_fight_effects_test.gd`, `tests/unit/dao_do/dao_do_effects_test.gd`, `tests/parity/native_compile_parity_test.gd`, `tests/parity/combat_parity_test.gd` (4 shards), `tests/unit/build/dao_do_allocator_native_parity_test.gd`, `tests/unit/combat/`, `tests/unit/session/guidance_phase_b1_test.gd`, `tests/unit/session/guidance_alerts_and_snapshot_test.gd`, `tests/unit/session/guidance_focus_and_onboarding_test.gd`, `tests/unit/session/save_load_hardening_test.gd`, `tests/unit/character/linh_thu_test.gd` -> **265 cases across 22 units PASS**
  - Integration follow-up (`--jobs 2`): `tests/integration/session/plant_plan_and_retreat_until_ripe_test.gd` (8 cases) + `tests/unit/dao_do/dao_do_out_of_fight_effects_test.gd` (8 cases) -> **16 cases PASS**
- **Allocator non-regression (`BuildGenerator.allocate()`, native C++17 parity preserved)**:
  - `120` pts: `0.035 ms` (budget `<= 5.0 ms`), `121` nodes, deterministic
  - `566` pts: `0.087 ms` (budget `<= 50.0 ms`), `567` nodes, deterministic

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/m2-guidance-and-dao-do/story-007-dao-do-side-tree-tab-and-screen-polish.md`
