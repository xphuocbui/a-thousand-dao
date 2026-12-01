# Story 004: Slotted Combat Talismans, Fight-Start Prep, Phù Bảo Combat & Dual-Engine Parity

> **Epic**: Talismans (Phù Lục / Phù Đạo)
> **Status**: Done
> **Layer**: Core
> **Type**: Logic
> **Estimate**: L
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/talismans.md` (`#18`, Core Rules 5a, 5b, 5d, 7, 9; Formulas F3, F4, F5; Edge Cases; `AC-TL-06a`, `AC-TL-06b`, `AC-TL-07`, `AC-TL-08`, `AC-TL-09`, `AC-TL-13` combat, `AC-TL-17` fight/cleanse RNG)
**Requirement**: `TR-combat-001`, `TR-combat-002`, `TR-sim-001`, `TR-sim-002`, `TR-effects-001`, `TR-modifiers-001`, `TR-realms-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0001: Combat Engine in Godot`, `ADR-0002: Random Streams`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: Every combat talisman rule — `source: talisman` `U_r[tier]` attacks, `W4_standing`/`W4_shield`/`W4_tal` ward separation, deterministic `floor(x)` + fractional cleanse, build-scoped Fight-Start Prep, Formation node rules, and *Phù Bảo* windup/blood-essence ignition — lands simultaneously in pure `RefCounted` GDScript (`src/gameplay/combat/fight/`) and Python (`tools/design/combat_sim/`) with shared parity fixtures (`tests/parity/fixtures/`) under the `< 50 ms` headless fight budget (`ADR-0001`).
**ADR Version**: 2026-11-29 (`ADR-0001`: 2026-11-13; `ADR-0002`: 2026-11-29; `ADR-0013`: 2026-11-29)

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: `ADR-0001` (HIGH risk — 4.5–4.7 post-cutoff): pure `RefCounted` GDScript with zero `Node`/scene/`GameSession`/`WorldDB` imports; integer-ms timeline; typed variables and typed `Array[Type]` in hot loops; explicit `return` on typed-return overrides; no cyclic `RefCounted`/`class_name` back-pointers; exact parity within `1e-6` on chance-free fixtures and `< 50 ms` per fight in headless export.

**Control Manifest Rules (this layer)**:
- Required: Land every combat rule change simultaneously in GDScript (`src/gameplay/combat/fight/`) and Python (`tools/design/combat_sim/`) with mechanism tests in both and shared parity fixtures (`1e-6` exact on chance-free, `5%` time / `0.05` win-share over `1,000` seeds on chancy); keep `FighterProfile` immutable during `Fight`; draw fight RNG strictly from the fight's single seeded stream (`ADR-0001`, `ADR-0002`).
- Forbidden: Never mutate `FighterProfile` during a fight, read raw JSON in the fight loop, call global RNG, create cyclic `RefCounted` references, or include finite talismans/*Phù Bảo* in Power Rankings (`ADR-0001`, `ADR-0002`).
- Guardrail: Single 1v1 GDScript `Fight` (including slotted combat talismans, Fight-Start Prep, Formation nodes, and *Phù Bảo*) resolves in **`< 50 ms`** headless (`TR-combat-002`, `ADR-0001`).

---

## Acceptance Criteria

*From GDD `design/gdd/talismans.md`, scoped to this story:*

- [x] **AC-1 (Slotted Attack, Cast-Ward `W4_standing`/`W4_shield`/`W4_tal` Separation, & Deterministic Cleanse — `AC-TL-06a`, `AC-TL-06b`, `AC-TL-17`)**: Slotted normal combat talismans enforce `tier <= wielder.realm_index` and unique template per loadout (ordinary + `free_slots[talisman]` combined), compile with `cost_share = 0`, `body_cost_share = 0`, no `cheap` tag, and `0` spiritual power gained from `linh_luc_on_hit_pct`/`linh_luc_on_crit_pct`/`leech_linh_luc_pct`. Attack (`hoa_cau`, `base = U_r[tier] * stage_eff * c_art`) yields `134.56` at T2 `stage_att = 1.30` (`41.21` at T1 `stage_eff = 1.0`), routes `tp >= 0` into L4 (no 6th layer, no double-dip with Prep, `150` cap) and `tp < 0` into `[talisman]` L1 floored at `-50%`. Cast-ward `kim_cuong` (`S_tal,0 = 4.5 * U_r[tier] * stage_eff`) separates `W4_standing`, `W4_shield`, and `W4_tal`: at CF (`y_4,other = 20, ws_standing = 47.9, tp = +50`), `S_tal = 375.35` while `Common Ward` stays on `W4_standing = 1.20`; with T2 `huyen_thuan_phu` armed and `tp = -30`, `W4_standing = 1.00`, `W4_shield = 1.14`, `W4_tal = 1.20`, and `S_tal = S_tal,0 * 1.20 * 0.70` (negative `tp` applies once; `tp = -80` floors at `0.50x`, zero illegal `W1`); T0 `kim_cuong` at DT yields `2.51%` of T4. Cleanse `thanh_tam` (unscaled by `tp`, unshifted by `khi_van`, deterministic Formulas I RNG order `curse -> sorted (effect_id, batch_applied_ms, batch_index)`) removes `1` cleansable curse (`0` RNG draws at `supp = 1.0`) and strips `floor(x) + frac_roll` (`x = 0.50 * supp * stacks`, `0` draws when `x - floor(x) <= 1e-6`, skipping cleanse-locked debuffs `Embers Never Die`/`Moss Ledger` and fatigue; T0 vs DT `supp = 0.25` strips `1`-stack `Corpse Rot` with `12.5%` roll, never `ceil()`).
- [x] **AC-2 (Per-Fight Stock, `p_keep`, Universal Multi-Stack Deduction Order, Formations `#17`, Fight-Start Prep, & Power Rankings Exclusion — `AC-TL-07`, `AC-TL-08`, `AC-TL-09`)**: `usable_in_fight = min(max(0, owned_qty), 3 + max(0, floor(talisman_stock)))`; `p_keep = max(0, talisman_keep_pct) / (max(0, talisman_keep_pct) + 100.0)` (`+30 -> 23.08%`, `+90 -> 47.37%`, negative floors at `0`). Post-fight `p_keep` draws execute in fixed order `(1) Offense Prep -> (2) Defense Prep -> (3) Slotted Combat ascending ordinary then free_slots[talisman] then firing index`, deducting unkept units via universal stack order (`bound: true` first -> lexicographically smallest `origin_market` -> lowest `item_id`); surviving units remain `Slotted`. Fight-Start Prep toggles default `OFF` on Foreseen/Ambush (max 1 Offense + 1 Defense; `liet_hoa_phu` L4 `[fire]`, `thiet_cot_phu` B4 `body_more`, `huyen_thuan_phu` `W4_shield`/`W4_tal` shield-payload-only refused when no shield-payload ward is slotted; never activates or consumes in Blind fights). In Formations (`carried_ground_share = 0.7, S = 2.0`), `free_slots[talisman]` runs outside the diagram; `+30% art_cost_pct` scales `hoa_cau` to `round_ms(3.0 * 1.21) = 3.630 s` and `ARMED` *Phù Bảo* to `round_ms(2.5 * 1.21) = 3.025 s`; unarmed *Phù Bảo* and exhausted talismans read `"empty"`; Effect extra-fire consumes normal stock (skipped at `0`) and is suppressed on *Phù Bảo*; `Final Clause` excludes *Phù Bảo*; `ARMED` *Phù Bảo* obeys Gate/adjacency (`pb.compiled_tags`), applies `-damage` (floored `0.50x`), and ignores `+damage`, `±art_speed_pct`, and Feed links. Slotting normal talismans or *Phù Bảo* produces `0` change in Power Rankings (`RatingService` / `FighterCompiler` ranking mode).
- [x] **AC-3 (*Phù Bảo* Combat Compile, Pre-Activation Curse Gate, `pb_windup`, `qi_use` + `pb_blood_ratio = 0.50` Full-Affordability Blood-Essence Ignition, & Safety Latch — `AC-TL-13`)**: Max `1` *Phù Bảo* slotted; Foreseen/Ambush Safety Latch defaults `SAFE` (`0` charges spent if `SAFE`), Blind follows persistent `blind_auto_arm` (default `true`). Pre-activation gate (both `gap == 0` and `gap >= 1`) waits cleanly (`0` spend, `0` charge, no `pb_ready_cd` reset) if `Silence` (blocking `"talisman"`/`sealed_element`), `Charmed`, or `Sleep` is active; `Sleep` (`stop_clock`) pauses `pb_ready_cd = 2.5 s`. At `gap == 0`: `0` windup, `0` qi/HP. At `gap >= 1` (`gap = 2`, T2 *Phù Bảo* `c_art = 3.5 -> c_pb = 3.675`, `sealed_l4_pts = 18`, `M_pb = 53.10`, `L = 0, tp = 0`): pays `24.0%` `qi_use` at channel start, channels `pb_windup = 2.000 s` (`1.000 s` & `8.28%` `qi_use` at `L = 9, tp = +100`), deals pre-defence `7,768.62` direct Fire hit (`6,991.76` vs NS `supp = 0.90`; omits secondary DoT/curse/donor attached Effects; `c_art = 6.75 -> c_pb = 4.4875`), fires at most `1` charge/fight, and decrements `charges` unconditionally (`0` burns to ash & unslots). When `live_qi = 0, health_max = 1,000` (`hp_need = 120` HP): `live_hp = 500` or `121` pays `120` HP (exempt from `Debt of Stone`, `Shield Pays the Blood`, `Whetstone Vow`) and channels; `live_hp = 120` or `2` (`live_hp - 1 < hp_need`) waits cleanly (`0` spend, `0` charge, no `pb_ready_cd` reset — NO partial-HP discount). Mid-channel Down, flee, or newly applied `Silence`/`Charmed`/`Sleep` while `pb_windup > 0` aborts cleanly (`0` charge spent, channel-start `qi_paid`/`hp_blood` unrefunded) and resets readiness to full `pb_ready_cd`.
- [x] **AC-4 (Simultaneous GDScript + Python Dual-Engine Parity & `< 50 ms` Budget — `ADR-0001`, `TR-combat-002`)**: All AC-1..AC-3 rules are implemented simultaneously in GDScript (`src/gameplay/combat/fight/`) and Python (`tools/design/combat_sim/engine.py` / `fight.py`), with new shared parity fixtures under `tests/parity/fixtures/` covering (a) chance-free slotted attack + `W4_tal` ward + Prep + Formation `+art_cost_pct` + *Phù Bảo* windup/blood-essence/interrupt exact within `1e-6`, and (b) chancy `thanh_tam` cleanse fixture matching within `5%` mean fight time and `0.05` win share over `1,000` seeds. Headless GDScript 1v1 fight resolution with full talisman pouch + *Phù Bảo* completes in `< 50 ms`.

---

## Implementation Notes

*Derived from `ADR-0001`, `ADR-0002`, & `ADR-0013` Implementation Guidelines:*

1. **Dual-Engine Implementation (`src/gameplay/combat/fight/` + `tools/design/combat_sim/`):**
   - Extend `ArtDef`, `FighterProfile`, `FighterState`, `FighterCompiler`, `BuildFileCompiler`, `DefencePath`, `EffectRunner`, `Fight`, `FightResult`, and `FightLogRow` in GDScript alongside `tools/design/combat_sim/engine.py` & `fight.py` in the same change set.
   - Add `talisman_usages` / `phu_bao_charges_used` / `blood_essence_hp_paid` / `talisman_non_fire_reasons` (exact 8-reason vocabulary from `talismans.md:649`) to `FightResult` and `FightLogRow` (only allocated when `log_enabled == true`) so `CombatService` and Fight Screen consume them cleanly without mutating `FighterProfile`.
   - Separate `W4_standing`, `W4_shield`, and `W4_tal` explicitly in `DefencePath` and `FighterCompiler`; verify dual-payload wards read `W4_shield` for shield payload and `W4_standing` for resistance payload.
   - Implement *Phù Bảo* independent activation channel (`pb_windup_remaining_ms`) on `FighterState` so ordinary arts, basic attacks, wards, and `escape_channel` continue concurrently during windup.
   - Guard `hp_blood` deduction explicitly against `Debt of Stone`, `Shield Pays the Blood`, and `Whetstone Vow` trigger hooks in `EffectRunner`.
2. **Loadout & Post-Fight Settlement (`src/gameplay/crafting/talismans.gd`, `src/gameplay/combat/fight/combat_service.gd`, `src/gameplay/character/character.gd`):**
   - Add persistent talisman combat loadout slots (`slotted_talismans`, `slotted_phu_bao`, per-slot `guard_spec`, `blind_auto_arm`) and `CombatService` post-fight `p_keep` + universal multi-stack deduction (`bound: true -> origin_market asc -> item_id asc`) + `0`-charge *Phù Bảo* burn-to-ash removal.
   - Ensure `RatingService` / `FighterCompiler` strips all finite talismans and *Phù Bảo* when compiling for Power Rankings (`combat.md` Formulas K).
3. **Parity Fixtures & Python Tests:** Add `tests/parity/fixtures/t36_talismans_exact.json`, `tests/parity/fixtures/t37_phu_bao_exact.json`, and `tests/parity/fixtures/t38_talisman_cleanse_chancy.json`, and run both `python -I tools/design/combat_sim/test_engine.py` and the GDScript parity suite.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- `production/epics/m1-talismans/story-005-tribulation-multiwave-and-economy.md`: Multi-wave Heavenly Tribulation `run_remaining`/`run_pb_charges` loop and isolated `(tribulation_id, "talisman_keep")` post-run roll, plus *Phù Bảo* collector resale.
- `production/epics/m1-talismans/story-006-travel-breakthrough-and-event-utilities.md`: Travel departure toggles, Breakthrough `pha_canh`, and Event Card flee/hide checks.
- `production/epics/m1-talismans/story-008-cross-screen-talisman-touchpoints-ui.md`: `CombatTab`, Fight Preparation overlay, and Fight Screen visual playback of `pb_windup` / `"-N Blood-Essence"` / `Talismans Used`.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/combat/fight/art_def.gd`
- `src/gameplay/combat/fight/fighter_profile.gd`
- `src/gameplay/combat/fight/fighter_profile_loader.gd`
- `src/gameplay/combat/fight/fighter_state.gd`
- `src/gameplay/combat/fight/fighter_compiler.gd`
- `src/gameplay/combat/fight/build_file_compiler.gd`
- `src/gameplay/combat/fight/defence_path.gd`
- `src/gameplay/combat/fight/effect_compiler.gd`
- `src/gameplay/combat/fight/effect_runner.gd`
- `src/gameplay/combat/fight/fight.gd`
- `src/gameplay/combat/fight/fight_result.gd`
- `src/gameplay/combat/fight/fight_log_row.gd`
- `src/gameplay/combat/fight/combat_service.gd`
- `src/gameplay/combat/ranking/rating_service.gd`
- `src/gameplay/crafting/diagrams.gd`
- `src/gameplay/crafting/formations.gd`
- `src/gameplay/crafting/talismans.gd`
- `src/gameplay/character/character.gd`
- `tools/design/combat_sim/engine.py`
- `tools/design/combat_sim/fight.py`
- `tools/design/combat_sim/parity_export.py`
- `tools/design/combat_sim/compile_parity_export.py`
- `tools/design/combat_sim/test_engine.py`
- `tests/parity/sim_defaults.json`
- `tests/parity/fixtures/t36_talismans_exact.json` (new)
- `tests/parity/fixtures/t37_phu_bao_exact.json` (new)
- `tests/parity/fixtures/t38_talisman_cleanse_chancy.json` (new)
- `tests/parity/expected/t36_talismans_exact.json` (new)
- `tests/parity/expected/t37_phu_bao_exact.json` (new)
- `tests/parity/expected/t38_talisman_cleanse_chancy.json` (new)
- `tests/unit/crafting/talisman_combat_parity_test.gd` (new)

---

## QA Test Cases

*Written by `qa-lead` at story creation (`review_mode: full`). Implement in `tests/unit/crafting/talisman_combat_parity_test.gd`, Python `test_engine.py`, and parity fixtures.*

- **AC-1**: Attack `U_r`, `W4_standing`/`W4_shield`/`W4_tal` separation, negative `tp`, & `thanh_tam` cleanse
  - Given: Core Formation (`U_2 = 39.81`) and Deity Transformation (`U_4 = 251.19`) fighter fixtures with `hoa_cau`, `kim_cuong`, `thanh_tam`, `Common Ward`, a dual-payload ward, and `huyen_thuan_phu`.
  - When: Compiling and running fights across `tp = +50`, `tp = -30`, `tp = -80`, same-realm cleanse (`supp = 1.0`), and T0-vs-DT cleanse (`supp = 0.25`) with cleanse-locked debuffs (`Embers Never Die`, `Moss Ledger`) and fatigue active.
  - Then: `hoa_cau` base = `134.56` (T2 `stage_att 1.30`) / `41.21` (T1), `0` spiritual power gained on hit/crit/leech; `kim_cuong` `S_tal = 375.35` (`tp +50`) without altering `W4_standing = 1.20`; with `huyen_thuan_phu` at `tp = -30`, `W4_standing = 1.00`, `W4_shield = 1.14`, `W4_tal = 1.20`, `S_tal = S_tal,0 * 1.20 * 0.70` (once); `thanh_tam` consumes `0` RNG draws at `supp = 1.0` on a `2`-stack debuff, skips cleanse-locked debuffs and fatigue, and at `supp = 0.25` strips `1`-stack `Corpse Rot` with `12.5%` roll (`0` when roll `>= 0.125`).
  - Edge cases: Slotting `tier > realm_index` normal talisman or a duplicate template ID is refused; `tp = -80` floors `hoa_cau` at `-50%` L1 and `kim_cuong` at `0.50x`.

- **AC-2**: Stock cap, `p_keep`, universal deduction order, Formations `#17`, Fight-Start Prep, & Power Rankings exclusion
  - Given: Fighter with bound (`2`, `"mkt_b"`) + free (`2` `"mkt_a"`, `1` `"mkt_c"`) stacks, `talisman_stock = 1`, `talisman_keep_pct = 30`, carried Formation (`carried_ground_share = 0.7, S = 2.0`) with `+30% art_cost_pct`, `-20% / +30% damage`, `±20% art_speed_pct`, Feed, Gate, Effect extra-fire, and `Final Clause`, plus Foreseen/Ambush/Blind encounter fixtures.
  - When: Running normal fight settlement, Formation compile/execution, Prep arming (with and without shield ward), Blind fight, and `RatingService` rating compile.
  - Then: `usable_in_fight = 4`; `p_keep = 23.08%`; unkept deductions drain bound -> `"mkt_a"` -> `"mkt_c"`; `hoa_cau` cd = `3.630 s` and `ARMED` *Phù Bảo* ready cd = `3.025 s` (`-14%` damage applies, `+30%` damage / `±speed` / Feed / extra-fire / `Final Clause` ignored, shut Gate blocks windup, `SAFE` reads `"empty"`); `huyen_thuan_phu` refused with only `Common Ward` slotted; Blind fight activates `0` Prep and consumes `0` Prep; Power Rankings rating diff with vs without slotted talismans/*Phù Bảo* is `0.0`.
  - Edge cases: Negative `talisman_keep_pct = -40` and `talisman_stock = -2` floor at `p_keep = 0.0` and `fight_stock_cap = 3`; `free_slots[talisman]` runs outside Formation nodes.

- **AC-3**: *Phù Bảo* `gap == 0`/`gap >= 1`, curse gate, `Sleep` pause, `pb_blood_ratio = 0.50` full-affordability, & mid-channel interrupt
  - Given: T2 Fire *Phù Bảo* (`c_art = 3.5 -> c_pb = 3.675`, `sealed_l4_pts = 18`, `M_pb = 53.10`, `3/3` charges) slotted by CF (`gap = 0`) and QR (`gap = 2, health_max = 1,000, live_qi = 0`) wielders under `SAFE`/`ARMED`/Blind, pre-existing vs mid-channel `Silence`/`Charmed`/`Sleep`, `live_hp in {500, 121, 120, 2}`, and `Debt of Stone`/`Shield Pays the Blood`/`Whetstone Vow`.
  - When: Running combat timelines for each case.
  - Then: `gap = 0` pays `0` windup/qi/HP and still waits cleanly if pre-cursed; `gap = 2` channels `2.000 s` (`1.000 s` at `L = 9, tp = +100`), deals `7,768.62` pre-defence Fire hit (`6,991.76` vs NS) omitting donor DoT/curses/Effects, spends `1` charge (`3 -> 2`, `0` burns to ash); at `live_qi = 0`, `live_hp = 500` and `121` pay `120` HP (exempt from all 3 Effects) while `live_hp = 120` and `2` wait cleanly (`0` spend, `0` charge, no cd reset); mid-channel curse/Down/flee aborts with `0` charge spent, unrefunded `qi_paid`/`hp_blood`, and resets full `pb_ready_cd`.
  - Edge cases: Slotting a second *Phù Bảo* is refused; `Sleep` (`stop_clock`) pauses `pb_ready_cd` countdown without resetting it.

- **AC-4**: GDScript / Python dual-engine parity & `< 50 ms` fight performance budget
  - Given: Shared fixtures `t36_talismans_exact.json`, `t37_phu_bao_exact.json`, and `t38_talisman_cleanse_chancy.json`.
  - When: Running both GDScript parity runner and Python `combat_sim` runner, plus timing 20 headless GDScript talisman + *Phù Bảo* fights.
  - Then: Chance-free fixtures (`t36`, `t37`) match within `1e-6` on final HP, qi, damage, shield, and firing counts; chancy fixture (`t38`) matches within `5%` mean fight time and `0.05` win share across `1,000` seeds; headless GDScript fight resolves in `< 50 ms`.
  - Edge cases: Simultaneous pulse/action ties use deterministic fight-stream coin flip (and fixed A-first mode for exact parity fixtures).

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/crafting/talisman_combat_parity_test.gd` (gdUnit4), Python `tools/design/combat_sim/test_engine.py`, and shared parity fixtures `tests/parity/fixtures/t36_talismans_exact.json`, `t37_phu_bao_exact.json`, `t38_talisman_cleanse_chancy.json` — must exist and pass.

**Status**: [x] Verified and Passing (2026-12-01)
- `python -I tools/design/combat_sim/test_engine.py`: **0 failed** (including `t_m1_talismans_combat_and_phu_bao`).
- `python -I tools/design/combat_sim/parity_export.py --check --quick`: **100% `same`, 0 drift** (`sim_defaults.json` + all 48 exact fixtures including `t36_companions_parity_exact`, `t36_talismans_exact`, `t37_phu_bao_exact`).
- `python -I tools/design/combat_sim/compile_parity_export.py --check`: **`same`, 0 drift**.
- GdUnit4 `res://tests/unit/crafting/talisman_combat_parity_test.gd`: **7/7 PASSED**, 0 errors, 0 failures, 0 orphans (926 ms; 20 headless fights + exact parity < 4 ms/fight vs < 50 ms budget).
- GdUnit4 `res://tests/parity/combat_parity_test.gd`: **8/8 PASSED**, 0 errors, 0 failures, 0 orphans (`t36_talismans_exact` & `t37_phu_bao_exact` match Python within `1e-6`; `t38_talisman_cleanse_chancy` GDScript 1000 seeds `mean 58.23 s, A 0.238, B 0.756, draw 0.006` vs Python 5000 seeds `mean 58.22 s, A 0.239, B 0.749, draw 0.012`; 0 object leaks).
- GdUnit4 `res://tests/parity/compile_parity_test.gd`: **4/4 PASSED**, 0 errors, 0 failures, 0 orphans.
- GdUnit4 `res://tests/unit/combat`: **158/158 PASSED** (8/8 suites), 0 errors, 0 failures, 0 orphans.
- GdUnit4 `res://tests/integration/beasts/companion_combat_parity_test.gd`: **9/9 PASSED**, 0 errors, 0 failures, 0 orphans.
- GdUnit4 `res://tests/unit/crafting` talisman/diagram/formation suites (`diagrams_test`, `diagram_catalogue_test`, `formations_burn_test`, `talismans_test`, `talisman_combat_parity_test`, `talisman_crafting_engine_test`, `talisman_data_catalogue_test`): **49/49 PASSED**, 0 errors, 0 failures, 0 orphans.

---

## Dependencies

- Depends on: `production/epics/m1-talismans/story-001-data-catalogue-modifiers-and-materials.md`, `production/epics/m1-talismans/story-002-slip-crafting-engine-and-ledger.md`
- Unlocks: `production/epics/m1-talismans/story-005-tribulation-multiwave-and-economy.md`, `production/epics/m1-talismans/story-006-travel-breakthrough-and-event-utilities.md`
