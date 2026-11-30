# Story 006: Companion & Swarm Combat Integration, F6 Outcomes & GDScript/Python Parity

> **Epic**: Spirit Beasts & Spirit Insects (Linh Thú & Linh Trùng)
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/gdd/spirit-beasts.md` (Rules 5, 6, 8, 9, 10, 11; Formulas F1, F3, F5, F6; `AC-SB-09`, `AC-SB-10`, `AC-SB-11a`, `AC-SB-11b`, `AC-SB-13`, `AC-SB-14a`, `AC-SB-14b`, `AC-SB-14c`, `AC-SB-18`, `AC-SB-19`, `AC-SB-20`, `AC-SB-21`, `AC-SB-23`)
**Requirement**: `TR-combat-001`, `TR-combat-002`, `TR-effects-001`, `TR-modifiers-001`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0001: Combat Engine in Godot`, `ADR-0002: Random Streams`, `ADR-0003: Fight-Based Power Ratings`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: All companion combat compilation (`FighterProfile.companions`, inline Effects, Capabilities `#16`/`#17`, share-weighted Hölder-conjugate swarm split, multiplicative runtime `companion_power_pct`, and `plog` identity) lands simultaneously in headless `RefCounted` GDScript (`src/gameplay/combat/fight/`) and Python (`tools/design/combat_sim/`) with parity fixtures and `< 50 ms` fight time (`ADR-0001`), using plain-dict worker-safe build files (`ADR-0003`), keyed F6 injury streams (`ADR-0002`), and single-sourced `StatSheet` modifiers (`ADR-0013`).
**ADR Version**: `ADR-0001`: `2026-11-13`; `ADR-0002`: `2026-11-29`; `ADR-0003`: `2026-11-29`; `ADR-0013`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: `ADR-0001` carries `HIGH` knowledge risk (Godot 4.5–4.7 postdate model training cutoff; GDScript 4.7 requires explicit typed returns on overrides and typed hot loops). `ADR-0003` carries `MEDIUM` risk for off-process rating workers compiling plain build-file dicts with an empty `WorldDB`.

**Control Manifest Rules (this layer)**:
- Required: Keep `src/gameplay/combat/fight/` pure headless `RefCounted` with zero `Node`/`WorldDB`/`GameSession` references; land every combat rule change in BOTH GDScript and Python in the same change with parity fixtures (`tests/parity/fixtures/`, exact within `1e-6` on chance-free fixtures); use integer milliseconds with half-up `round_ms(s) = int(floor(s * 1000.0 + 0.5))`; emit concrete plain-dict companions and inline Effects in `FighterCompiler.character_build_file()` so `RatingWorker` compiles identically without `WorldDB`; keep UI-only Swarm Overload notes in `side_info.overload_notes` outside `Fight.log_rows`.
- Forbidden: Never mutate `FighterProfile` during a `Fight`, never read raw JSON inside the fight loop, never double-count `companion_power_pct`/`companion_speed_pct` at compile time, never apply `c_comp_cap` or allow companion hits to trigger `gain_on_hit`/`avoid_budget`/`PER_HIT` ward fees/`stack_grant`, and never run F6 attrition/injury inside `RatingService`, `GameQuery.practice_fight()`, or spars.
- Guardrail: Single 1v1 headless fight resolves in `< 50 ms` (`TR-combat-002`); synchronous player build-change rating panel `<= 200 ms`.

---

## Acceptance Criteria

*From GDD `design/gdd/spirit-beasts.md` (`AC-SB-09`, `AC-SB-10`, `AC-SB-11a`, `AC-SB-11b`, `AC-SB-13`, `AC-SB-14a`, `AC-SB-14b`, `AC-SB-14c`, `AC-SB-18`, `AC-SB-19`, `AC-SB-20`, `AC-SB-21`, `AC-SB-23`):*

- [x] **Dual-Engine Companion Compilation, Cap `#16`/`#17`, Hölder-Conjugate Split & `RatingService` (`AC-SB-09`, `AC-SB-13`, `AC-SB-18`, `AC-SB-19`, `AC-SB-23`)**: `BuildFileCompiler.KEYS` adds `"companions"`, `"bonus_slots"`, `"max_companions"` (`_to_build()` forwards `"companions"`); Python `fight.py` `TOP_KEYS` adds `"max_companions"`; BOTH `BuildFileCompiler` and `fight.py` compute `max_art_slots = max(1, slots_by_realm[r] + bonus_slots)` (keeping `empty_art_slots`/`_extra_wards()` free of phantom slots, slicing `slots`/`base.arts` in `FighterCompiler`, upgrading `fight.py:858–859` to `raise BadInput(...)`, and fatally rejecting `companions.size() > max_companions` naming the second companion per `AC-EF-62`); Cap `#16` emits `"on": "always"` with 3 explicit `"mod"` actions (`dmg_more: -0.15` on `art`, `dmg_more: -0.15` on `basic`, `cost_red: -0.15`) and is mutually exclusive with Cap `#17` (`AC-EF-32`), while Cap `#17` gives `×2` sole share (`+20%` `cap17_natal_bonus` for Natal at max `+1` realm; sole swarm `payload_scale` stays `1×`) and auto-benches extras; `FighterCompiler` caps simultaneous active `+1` Spirit Beasts at `1`, enforces dampened `+1` `beast_hook_scale = sqrt(U[r_b]/U[r_owner])` (`1.5848 ± 1e-4`), skips sub-`0.10` stacks/statuses at compile time (DT with 4 QR beasts + 4 `T0` `N_eff=1` colonies gives `Σ c_comp_eff == 0.0797 ± 1e-4`, 4 QR `cattle_turtle` shields `0.16% ± 0.01% H_max/3 s`), evaluates exact share-weighted Hölder-conjugate `colony_split_mult_i` / `payload_split_mult_i` (`1.0000 ± 1e-6` conservation across equal and unequal partitions `[1500, 300]` / `[1000, 500, 300]`, strict monotonicity when adding a `T0` brood beside `T2`, `1 × 4,411` beating `6 × 180` by `1.64×` raw / `1.82×` DPS, sub-`N_deploy_min` zero payload without diluting others), applies symmetric realm-gated Pack Resonance (`res_set` + `r_b >= max(0, t_i - 1)`), updates `RatingService.build_sig()` + `CAST_ASSET_FILES` (`creatures_linh_thu`, `creatures_linh_trung`), compiles cleanly in `RatingWorker` with empty `WorldDB`, and removes deprecated `BeastKeeper.power_shares()`.
- [x] **Runtime `fight.gd` / `engine.py` Parity Across All 8 Beast Families & All 8 Insect Species (`AC-SB-10`, `AC-SB-19`, `AC-SB-21`)**: Both `fight.gd` and `engine.py` apply single-sourced multiplicative `companion_power_pct` (`c_comp_eff = comp.c * max(0.0, 1.0 + mod("companion_power") / 100.0)`, `c_comp_cap` removed) and `companion_speed_pct` (`cs = max(0.01, 1.0 + mod("companion_speed") / 100.0)` applied on initial `comp_ready[j]` and subsequent hits via half-up `round_ms`), handle negative `companion_power_pct`/`companion_speed_pct` without div-by-zero, pass deduplicated `"companion"` + `ctags` into `layers_m()` at BOTH main hit and *Returning Wave* reflect branches (updating *Bare Rack* in `combat_effects.json`), exclude companion hits from `gain_on_hit`, `avoid_budget` decoys, `PER_HIT` extra-ward fees (`DefencePath.extra_wards(is_companion=true)` / `engine.py:1455`), and owner `stack_grant` (`add_stacks(is_companion=true)` / `effect_runner.gd:453`), stamp `art_id == comp_id` at `fight.gd:1340` (independent of `_bare_ctx`) matching `engine.py:1405` `plog` byte-identically for both `_fx == true` and `_fx == false`, cease all companion hits immediately on owner Down, and pass table-driven GDScript/Python parity fixtures across all 8 Spirit Beast Families (`crane_raptor`, `spirit_bird` [incl. Light], `wolf_hound` [Metal & Ice], `spirit_steed`, `sable_marten`, `lynx_tiger`, `cattle_turtle`, `seal_aquatic`) and all 8 Spirit Insect species (`thiet_khai`, `han_tam`, `huyet_sat`, `xich_diem`, `loi_cham`, `thon_linh`, `bich_doc`, `u_anh`), with each single 1v1 headless fight resolving in `< 50 ms` (`TR-combat-002`).
- [x] **Post-Fight F6 Attrition/Injury, 4-State `fled_side`, `FighterEnd.crossed` & Heavenly Tribulation (`AC-SB-11a`, `AC-SB-11b`, `AC-SB-14b`)**: `FightResult` exposes 4-state `fled_side` (`"none"|"a"|"b"|"both"`) and `FighterEnd` exposes `crossed: bool` identically in GDScript and Python; Clean Victory (`KNOCKOUT` with `not owner_end.crossed` in non-Boss/non-Tribulation fights, including same-tick owner flee + foe `hp <= 0` per `AC-TK-42`) and opponent-only flee (`ending == FLIGHT and fled_side == foe_side`) cause `0` attrition and `0` injury; `narrow_win` (`crossed == true` or full Tribulation knockout win), `draw_time` (`300 s` / mutual Down), `flee` (`ending == FLIGHT` and `fled_side in [owner_side, "both"]`), and `loss` apply `V_mit = 1 / max(0.25, 1 + companion_health_pct / 100)` (`loss_rate <= 0.60`, `p_injure <= 0.90`), losing `0` on undeployed (`N_eff == 0`) or `count == 1` colonies while losing `1` on `count = 5, N_eff = 1` loss and clamping `N_after >= 1`, rolling injury on `"%d:beast_injury:%d:%s"`; multi-wave Heavenly Tribulation incurs `0` inter-wave attrition and runs F6 once post-run on `"%d:tribulation_beast_injury:%s:%s"` (`narrow_win` on full knockout clear; `loss` before Continue-mode `_end_life()` on any failed wave, keeping outer world `rng` byte-identical per `AC-TK-20`); and `RatingService`, `GameQuery.practice_fight()`, and friendly spars skip F6 completely.
- [x] **Fight Prep Overrides, `GameQuery.practice_fight()`, `FightLog` & `FightPlayback` Identity Plumbing (`AC-SB-14a`, `AC-SB-14c`)**: Foreseen/Ambush Fight Preparation accepts per-fight-only Active/Benched and `N_deploy` overrides without mutating saved defaults or allowing waking `dormant` colonies, while `Blind` fights compile strictly from saved defaults; `GameQuery.practice_fight()` populates `side_info.companions` and `side_info.overload_notes` (outside `Fight.log_rows`); `FightLog.type_label()` resolves exact companion `dtype` via `comp_id` (never defaulting to `"phys"`), `FightLog.FILTER_GROUPS` adds `"companions"` toggling independently of `"damage"` (covering companion hits and `side_info.overload_notes`), `FightLog.summary()` keeps distinct `comp_id`s separate, and `FightPlayback` registers companion cooldowns, `fires`, and damage keyed by `comp_id` (never `"basic"`).

---

## Implementation Notes

*Derived from `ADR-0001`, `ADR-0002`, `ADR-0003`, and `ADR-0013` Implementation Guidelines:*

- Mirror every rule change across `src/gameplay/combat/fight/` and `tools/design/combat_sim/` (`fight.py`, `engine.py`, `test_engine.py`) in the same implementation pass, updating existing legacy additive `companion_power` expectations in `tools/design/combat_sim/test_engine.py:1874` and `tests/unit/combat/fight_depth_test.gd` (if present) to multiplicative `I`.
- Emit each beast/colony's inline Effects as 1 or 2 separate concrete `Effect` dicts inside `build_file["effects"]` using unique internal filter tags `"beast:<id>"` / `"colony:<id>"`, placing cooldowns strictly in Effect `limit: {per_pulse: 1, cooldown: <sec>}`.
- Guard `var id: StringName = art.id if art != null else (comp_id if comp_id != &"" else kind)` directly inside `fight.gd:1340` regardless of `_bare_ctx` so bare (`_fx == false`) and full (`_fx == true`) fights both emit byte-identical `plog` / `FightLogRow.to_array()`.
- Keep Overload trim notes strictly in `side_info.overload_notes` (synthesized in `FightLog`/`FightLogView` at `t = 0 ms`), never appending synthetic rows to `Fight.log_rows`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 003–005: Out-of-combat beast/colony feeding, taming, advancement, and Devouring Evolution actions.
- Story 007: Continue-mode `"succession"` holding window and save/load round-trip.
- Story 009: `FightScreen` bottom Companions Strip visual layout and `BeastsWindow` UI.
- M2 (`m2-npc-builds`): Option A standalone `c.is_beast` `FighterCompiler` parity (`#24` Phases B3–B4).

---

## Files

*Planned code and test files:*

- `src/gameplay/combat/fight/build_file_compiler.gd`
- `src/gameplay/combat/fight/fighter_compiler.gd`
- `src/gameplay/combat/fight/fighter_profile.gd`
- `src/gameplay/combat/fight/fighter_profile_loader.gd`
- `src/gameplay/combat/fight/fighter_end.gd`
- `src/gameplay/combat/fight/fight_result.gd`
- `src/gameplay/combat/fight/fight_log_row.gd`
- `src/gameplay/combat/fight/fight.gd`
- `src/gameplay/combat/fight/defence_path.gd`
- `src/gameplay/combat/fight/effect_runner.gd`
- `src/gameplay/combat/fight/combat_service.gd`
- `src/gameplay/combat/combat_power.gd`
- `src/gameplay/combat/ranking/rating_service.gd`
- `src/gameplay/character/beast_keeper.gd`
- `src/gameplay/session/game_query.gd`
- `src/ui/fight/fight_log.gd`
- `src/ui/fight/fight_playback.gd`
- `assets/data/combat_effects.json`
- `tools/design/combat_sim/fight.py`
- `tools/design/combat_sim/engine.py`
- `tools/design/combat_sim/test_engine.py`
- `tests/parity/fixtures/t36_companions_parity_exact.json` (new)
- `tests/parity/expected/t36_companions_parity_exact.json` (new)
- `tests/parity/expected/t1_realm_gap.json` (regenerated for companion `gain_on_hit` exclusion)
- `tests/parity/expected/t33_stage6_leftovers_exact.json` (regenerated for multiplicative `companion_power` & initial `companion_speed`)
- `tests/parity/expected/t4_effects_exact_a.json` (regenerated for companion `layers_m` / flood exclusions)
- `tests/parity/expected/t4_mechanics_exact.json` (regenerated for companion `layers_m` / flood exclusions)
- `tests/parity/compile/compile_cases.json` (regenerated for *Bare Rack* `L5: 5`)
- `tests/unit/combat/fight_depth_test.gd` (updated legacy additive `companion_power` test to multiplicative `I`)
- `tests/integration/beasts/companion_combat_parity_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Compilation, Cap `#16`/`#17`, Hölder-conjugate split, anti-exploit bounds & `RatingService` (`AC-SB-09`, `AC-SB-13`, `AC-SB-18`, `AC-SB-19`, `AC-SB-23`)
  - Given: Pinned build fixtures for Cap `#16`, Cap `#17`, 2 active `+1` Spirit Beasts, DT with 4 QR beasts + 4 `T0` `N_eff=1` colonies, `T4` `N=1800` equal/unequal splits (`[1500, 300]`, `[1000, 500, 300]`), and `T2 N=600 + T0 N=20`
  - When: Compiling via `FighterCompiler` → `BuildFileCompiler` and Python `fight.py`, plus `RatingService.build_sig()` and `RatingWorker` with empty `WorldDB`
  - Then: Both compilers reject `> max_companions` and `arts.size() > max_art_slots` fatally (`fight.py` raises `BadInput`), zero phantom `empty_art_slots` occur, Cap `#16` emits 3 explicit `"mod"` actions, Cap `#17` doubles sole swarm `c_swarm_base` with `payload_scale` at `1×`, max `1` active `+1` beast compiles, DT 4-QR + 4-T0 yields `Σ c_comp_eff == 0.0797 ± 1e-4` & shields `0.16% ± 0.01% H_max/3 s`, Hölder splits conserve `1.0000 ± 1e-6`, adding `T0` brood raises combined `c_comp_base` & `payload_scale` monotonically (`0.5736 → 0.5738`), and mutating any companion field invalidates `RatingService.build_sig()`.
  - Edge cases: Taking both `#16` and `#17` is rejected (`AC-EF-32`); `RatingWorker` compiles plain companion dicts cleanly with empty `WorldDB`.
- **AC-2**: Table-driven 8-family + 8-species GDScript/Python fight parity & `< 50 ms` budget (`AC-SB-10`, `AC-SB-19`, `AC-SB-21`)
  - Given: Table-driven fixtures covering all 8 Beast Families (incl. Light `spirit_bird`, Ice/Metal `wolf_hound`, `seal_aquatic`, `spirit_steed`, `cattle_turtle`) and all 8 Insect Species (incl. `thiet_khai`, `huyet_sat`, `u_anh`, `xich_diem`, `han_tam`) for both `_fx == true` and `_fx == false`
  - When: Running identical seeds in `fight.gd` and `engine.py` (plus parity fixture `t36_companions_parity_exact.json`)
  - Then: `FightLogRow.to_array()` and `engine.py` `plog` match byte-identically with `art_id == comp_id`; Pack Resonance activates symmetrically (`kim` and `phong` with `thiet_khai` at `r_b >= max(0, t-1)`, never `r_b = 0` with `T2`); `layers_m()` applies at main hit & *Returning Wave*; `gain_on_hit`, `avoid_budget`, `PER_HIT` ward fees, and `stack_grant` are skipped; `huyet_sat`/Light `spirit_bird` obey `no_heal` while `cattle_turtle` `body_bar` does not; `0` hits fire after Down; and headless fight runtime is `< 50 ms`.
  - Edge cases: `companion_power_pct = -200`, `companion_speed_pct = -150` yield `c_comp_eff == 0.0`, `cs == 0.01`, finite `cd_eff_ms`.
- **AC-3**: Post-fight F6 attrition/injury, 4-state `fled_side`, `FighterEnd.crossed` & Tribulation (`AC-SB-11a`, `AC-SB-11b`, `AC-SB-14b`)
  - Given: Owner with `companion_health_pct = +60` (`V_mit = 0.625`), 1 active beast, 1 deployed colony (`200`), 1 undeployed colony (`200`), 1 `count = 1` colony, and a 3-wave Tribulation fixture
  - When: Evaluating Clean Victory (`not crossed`), same-tick flee+KO (`Ending.KNOCKOUT`), opponent-only flee, `crossed == true` win, `flee` (`owner_side` and `"both"`), `draw_time`, `loss`, Tribulation full clear vs wave failure, and `RatingService`/`practice_fight`/spar
  - Then: Clean Victory, same-tick flee+KO, opponent-only flee, and `RatingService`/`practice_fight`/spar produce `0` attrition & `0` injury; `flee` (`owner_side` or `"both"`) loses `25` on deployed `200`, `0` on undeployed/`count == 1`, `p_injure == 0.3125 ± 1e-4`; `count = 5, N_eff = 1` on `loss` loses `1`; Tribulation runs F6 once post-run on `"%d:tribulation_beast_injury:..."` with outer world `rng` byte-identical.
  - Edge cases: Negative `companion_health_pct = -150` caps `V_mit == 4.0`, `loss_rate <= 0.60`, `p_injure <= 0.90`.
- **AC-4**: Fight Prep overrides, `GameQuery.practice_fight()`, `FightLog` & `FightPlayback` (`AC-SB-14a`, `AC-SB-14c`)
  - Given: Saved companion loadout (`deploy_count = 100`, 1 dormant colony) entered in Foreseen vs `Blind` Fight Prep
  - When: Applying Foreseen overrides, attempting to wake a dormant colony in Fight Prep, running `GameQuery.practice_fight()`, filtering `FightLog`, and building `FightPlayback`
  - Then: Foreseen overrides apply to that fight only (saved `deploy_count` stays `100`), waking dormant refuses, `Blind` ignores overrides; `side_info.companions` and `side_info.overload_notes` populate cleanly; `FightLog.type_label()` returns exact `dtype`, `"companions"` toggles independently of `"damage"`, distinct `comp_id`s never merge in `summary()`, and `FightPlayback` keys fires/damage by `comp_id`.
  - Edge cases: `side_info.overload_notes` never mutates `Fight.log_rows`.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/beasts/companion_combat_parity_test.gd` passing under GdUnit4 + shared parity fixture `tests/parity/fixtures/t36_companions_parity_exact.json` passing `tests/parity/combat_parity_test.gd` and `python -I tools/design/combat_sim/test_engine.py`

**Status**: [x] Verified (2026-11-30)
- `python -I tools/design/combat_sim/test_engine.py`: **345/345 PASS, 0 failed**
- `python -I tools/design/combat_sim/parity_export.py --check --quick`: **0 drift** across all 45 exact fixtures including `t36_companions_parity_exact.json` (791 rows)
- `python -I tools/design/combat_sim/compile_parity_export.py --check`: **0 drift** across all 144 compile cases
- GdUnit4 `res://tests/integration/beasts/companion_combat_parity_test.gd`: **9/9 PASS, 0 errors, 0 failures, 0 orphans** (18 single-companion 8-family + 8-species fights ran in 48 ms total ~2.7 ms/fight; `t36_companions_parity_exact` matched Python row-for-row within `1e-6` under `< 50 ms`)
- GdUnit4 `res://tests/unit/combat`: **154/154 PASS (7/7 suites), 0 errors, 0 failures, 0 orphans**
- GdUnit4 `res://tests/unit/ranking/rating_workers_test.gd`: **6/6 PASS, 0 errors, 0 failures, 0 orphans**
- GdUnit4 `res://tests/unit/character/linh_thu_test.gd`: **5/5 PASS, 0 errors, 0 failures, 0 orphans**
- GdUnit4 `res://tests/parity/compile_parity_test.gd`: **4/4 PASS, 0 errors, 0 failures, 0 orphans**

---

## Dependencies

- Depends on: `production/epics/m1-spirit-beasts/story-001-companion-data-v2-and-supply-pipeline.md`, `production/epics/m1-spirit-beasts/story-003-spirit-beast-lifecycle-contract-and-advancement.md`, `production/epics/m1-spirit-beasts/story-005-spirit-insect-colonies-care-and-devouring-evolution.md`
- Unlocks: `production/epics/m1-spirit-beasts/story-007-succession-holding-death-release-and-save-roundtrip.md`, `production/epics/m1-spirit-beasts/story-008-game-session-actions-and-game-query-beasts.md`, `production/epics/m1-spirit-beasts/story-009-beasts-window-ui-picker-and-companion-touchpoints.md`
