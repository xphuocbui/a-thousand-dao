# Story 005: Natal Treasure Attunement, Slot Priority, Step 9b Nourishment & Cap `#3` (W4)

> **Epic**: Artifact Refining (Luyện Chế Pháp Bảo) (`m1-artifact-refining`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/gdd/artifact-refining.md` (`#16`, Rule 9, Formula F7, `AC-AR-13a`, Scenario Warning `W4`)
**Requirement**: `TR-sim-001`, `TR-world-003`, `TR-modifiers-001`, `TR-stats-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0014: World Scale, Tick Order, and Simulation Budget`
**ADR Decision Summary**: Natal attack/defense scaling (`natal_mult`), dual slot-priority (`EquipSlots.assign` + `CombatPower.controlled`), and `W4` Cap `#3` `+1` extra slot evaluate cleanly through ephemeral `StatSheet.build()` / `CombatPower` / `FighterCompiler`; player Natal nourishment ticks strictly out-of-combat at `S0` `_pass_season` Step 9b without touching `WorldTicker.tick()`.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Pure `RefCounted` GDScript (`EquipSlots`, `CombatPower`, `FighterCompiler`, `Character`, `S0` Step 9b) uses pre-cutoff `Dictionary`, `Array`, and `sqrt` (`ADR-0013` LOW risk; `ADR-0014` MEDIUM risk for `S0` rollover ordering and ensuring zero `StatSheet.build()` instantiation inside `WorldTicker.tick()`).

**Control Manifest Rules (this layer)**:
- Required: Execute player Natal nourishment strictly at `S0` `_pass_season` Step 9b (immediately after Step 9 seasonal resets/`interaction_buffs` expiry, before Step 10/12/16 rating refreshes and Step 17 old-age check); keep `StatSheet` ephemeral; keep Phase 7 worn-artifact evaluation acyclic (`EquipSlots.assign` depends only on Phases 1–6 `than_thuc` and `artifact_slots`).
- Forbidden: Never instantiate `StatSheet.build()` inside `WorldTicker.tick()`; never key Cap `#3`'s `+1` extra slot circularly on `not c.natal_paused`; never pause or break a Natal bond on mid-combat `thần thức` debuffs.
- Guardrail: `S0` Step 9b runs once per player season (`< 0.5 ms`, `0` NPC iterations; `0` impact on `WorldTicker.tick()`'s `<= 150 ms` mean budget).

---

## Acceptance Criteria

*From GDD `design/gdd/artifact-refining.md` (`AC-AR-13a`, Rule 9, Formula F7) & Scenario Warning `W4`, scoped to this story:*

- [x] **AC-1 (1-season `attune_natal`, same-season skip flag, & uncapped `natal_mult` in `CombatPower`/`FighterCompiler` — `AC-AR-13a`)**: `attune_natal(item_id)` replaces legacy 0-season `nurture(item_id)` and legacy `nurtured_id`/`nurture_years` fields with canonical `c.natal_item_id`, `c.natal_seasons`, `c.natal_paused`, and transient `natal_attuned_this_season`; refuses unequipped items, unslotted/inactive items, non-artifacts, the already-attuned item, and pure `0/0` jewellery (`item.attack == 0 && item.defense == 0`) in `0` seasons with explicit reasons; on valid active equipped artifact, consumes `1` season (`0` RNG draws), sets `natal_item_id = item_id`, `natal_seasons = 0`, `natal_paused = false`, and skips Step 9b during the attunement season itself so `natal_seasons == 0` immediately after attunement (zero off-by-one); `natal_mult = 1 + (5.0 / 100.0) * sqrt(max(0, natal_seasons / 4.0))` evaluates uncapped (`40` seasons → `1.1581 ± 0.0005`; `4,000` seasons → `2.5811 ± 0.0005`) and multiplies `item.attack` and `item.defense` multiplicatively inside `CombatPower.artifact_numbers` and `FighterCompiler` (routing `compiled_defense` to `a_b` for `body_gear` and `a_w` for all other roles, never multiplying non-ATK/DEF modifiers, Effects, arts, or set bonuses).
- [x] **AC-2 (Dual slot priority in `EquipSlots.assign` + `CombatPower.controlled` & `W4` Cap `#3` `c.natal_item_id != ""` gating — `AC-AR-13a` + `W4`)**: When a cultivator holds `single_artifact` (`2.5×`) with another extra artifact equipped **first** and `c.natal_item_id` equipped **second** in `c.equipped`, `EquipSlots.assign` places `c.natal_item_id` at `slots.extra[0]` whenever it sits in the extra-slot pool and `limit >= 1`, AND `CombatPower.controlled` selects `slots.extra[0]` (`c.natal_item_id`) into `control.used` with combined `2.5 × natal_mult` while placing the first-equipped extra piece in `control.overflow`; AND **`W4` Cap `#3` gating** updates `EquipSlots.extra_limit` so Đạo Đồ Capability `#3` (*Treasure Nurtured Within*) grants its `+1` extra artifact slot strictly when **`c.natal_item_id != ""`** (0 bonus slots when `c.natal_item_id == ""`, staying `+1` even when `c.natal_paused == true`, never circularly keyed on `not c.natal_paused`), while Step 9b increments `natal_seasons += 2` (vs. `+1` without Cap `#3`) whenever active (`40` active seasons → `80` with Cap `#3`).
- [x] **AC-3 (Step 9b pause/resume, mid-combat immunity, voluntary vs. involuntary break, & performance budget — `AC-AR-13a`)**: At `_pass_season` Step 9b, rebuilding `EquipSlots.assign` out-of-combat sets `natal_paused = true` and **freezes `natal_seasons` without resetting to `0`** (disabling `natal_mult` while paused) whenever a negative `artifact_slots` modifier (`<= -extra_slots_by_realm[r]`, e.g., `-2` at Qi Refining with `0` thần thức slots) drives `extra_limit == 0` while `natal_item_id` sits in the extra-slot pool, and auto-resumes (`natal_paused = false`) on a later Step 9b when `extra_limit >= 1`; temporary mid-combat `thần thức` debuffs never pause or break the Natal bond; voluntary unequip, switch, sell, gift, or discard resets `natal_item_id = ""`, `natal_seasons = 0`, `natal_paused = false` with `+0` `heart_demon`; involuntary theft/destruction breaks the bond (`natal_seasons = 0`) and inflicts `+8` `heart_demon` (`natal_break_heart_demon`); Tier Raising and Affix Tempering preserve the bond (and Step 9b still ticks `40 → 41` on the season spent); `Step 9b` + `EquipSlots.assign` run in `< 0.5 ms` with zero world-tick loop overhead.

---

## Implementation Notes

*Derived from `ADR-0013`, `ADR-0014`, `design/gdd/artifact-refining.md` Rule 9 & F7, and `W4`:*

- Replace `nurtured_id` / `nurture_years` references on `Character` (`src/gameplay/character/character.gd`) with `natal_item_id: String = ""`, `natal_seasons: int = 0`, `natal_paused: bool = false`, and non-serialized transient `natal_attuned_this_season: bool = false`. Keep `Character.from_dict()` ready for Story 006's legacy migration hook.
- In `src/gameplay/items/equip_slots.gd`:
  - Fix lines 90–92 so Capability `2` stays unconditional (`c.has_capability(2)`), while Capability `3` applies ONLY when `c.has_capability(3) and c.natal_item_id != ""` (**W4**).
  - In `assign(...)`, when ordering extra-slot items, move `c.natal_item_id` to index `0` of the extra pool before slicing by `limit`, guaranteeing it occupies `slots.extra[0]` whenever `limit >= 1`.
- In `src/gameplay/combat/combat_power.gd`:
  - In `controlled(...)` under `single_artifact`, select `slots.extra[0]` (prioritizing `c.natal_item_id` when in `slots.extra`) instead of raw `c.equipped` order.
  - In `artifact_numbers(...)` (and `src/gameplay/combat/fight/fighter_compiler.gd` / `build_file_compiler.gd`), apply `Refinery.natal_mult(gd, c)` multiplicatively to `item.attack` and `item.defense` ONLY when `item.id == c.natal_item_id and not c.natal_paused`.
- Add a clean helper `Refinery.step_natal_nourishment(gd, db, c, sheet)` called exclusively from `GameSession._pass_season` Step 9b (removing legacy `_yearly` `nurture_years` increment) so unit tests can also test Step 9b deterministically in isolation.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 004: Tier Raising and Affix Tempering core logic (already preserves `natal_seasons`).
- Story 006: Multi-season `closed_door`/`cultivate(N)`/`travel` integration, `_advance_world_only` skip, Continue-mode `GameSession.succeed_heir()` NPC lazy-to-ticked materialization, `SAVE_VERSION = 3` save/load round-trip, and legacy `nurtured_id`/`nurture_years` + orphan sanitization (`AC-AR-13b`, `AC-AR-16`).
- Story 007: `RefiningWindow` Tab 4 UI, `InventoryWindow` top-left *Bản Mệnh* badge & `Unequip`/`Equip… → Replace` `Confirm in place`, and `CharacterWindow` Natal status readout.
- M2 (`m2-npc-builds`): NPC lazy Natal nourishment (`natal_base_seasons` / `natal_anchor_season`, `BuildGenerator.sync_natal_pause()`).

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/character/character.gd`
- `src/gameplay/crafting/refinery.gd`
- `src/gameplay/items/equip_slots.gd`
- `src/gameplay/combat/combat_power.gd`
- `src/gameplay/combat/fight/fighter_compiler.gd`
- `src/gameplay/session/game_session.gd` (`_pass_season` Step 9b hook, `attune_natal`, replacing legacy `_yearly` `nurture_years`)
- `tests/unit/crafting/refining_natal_bond_test.gd` (new)
- `tests/unit/items/session_equip_test.gd` (updated Cap `#3` test for W4 `natal_item_id != ""` & `attune_natal`)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: `attune_natal`, zero off-by-one on attunement season, refusals, and uncapped `natal_mult` combat routing
  - Given: Cultivator with an active equipped sword (`attack=100, defense=20`), an active equipped `body_gear` armour (`attack=0, defense=80`), an active equipped `0/0` `nhan`, and an unequipped sword
  - When: Calling `attune_natal` on the `0/0` ring, unequipped sword, already-attuned sword, and valid sword/armour, then stepping `40` and `4,000` active seasons and compiling via `CombatPower.artifact_numbers` & `FighterCompiler`
  - Then: `0/0` ring, unequipped, unslotted, and already-attuned refuse in `0` seasons; valid attunement takes `1` season (`0` RNG draws) and leaves `natal_seasons == 0` immediately after; after `40` active seasons `natal_seasons == 40` (`natal_mult == 1.1581 ± 0.0005`); at `4,000` seasons `natal_mult == 2.5811 ± 0.0005`; armour routes scaled defense to `a_b` and sword routes scaled defense to `a_w`
  - Edge cases: Switching Natal Treasure from sword A (`natal_seasons=40`) to armour B resets `natal_seasons` to `0` with `+0` `heart_demon`

- **AC-2**: Dual slot priority under `single_artifact` and `W4` Cap `#3` `+1` slot strictly keyed on `c.natal_item_id != ""`
  - Given: Cultivator with `single_artifact` equipping extra piece A first and Natal sword B second; and a second cultivator holding Đạo Đồ Capability `#3` tested in three states: (i) `natal_item_id == ""`, (ii) `natal_item_id != ""` and `natal_paused == false`, (iii) `natal_item_id != ""` and `natal_paused == true`
  - When: Calling `EquipSlots.assign`, `CombatPower.controlled`, `EquipSlots.extra_limit`, and running `40` Step 9b ticks with Cap `#3`
  - Then: `EquipSlots.assign` places Natal sword B at `slots.extra[0]` and `CombatPower.controlled` puts B in `control.used` (`2.5 × natal_mult`) and A in `control.overflow`; Cap `#3` adds `0` extra slots in state (i) and `+1` extra slot in BOTH states (ii) and (iii) (`W4`); active Cap `#3` ticks `natal_seasons` to `80` after `40` seasons
  - Edge cases: When `extra_limit == 0` with Cap `#3` not held, Natal extra item moves to `slots.unslotted` cleanly

- **AC-3**: Step 9b pause/resume on negative `artifact_slots`, mid-combat immunity, and voluntary vs. involuntary break
  - Given: Qi Refining cultivator (`extra_slots_by_realm[0] = 2`, `0` thần thức extra slots) with an extra-slot Natal sword at `natal_seasons = 40`
  - When: Applying a `-2` `artifact_slots` modifier across Step 9b, then removing it across a later Step 9b; simulating a mid-combat `thần thức` debuff; and separately testing voluntary unequip/discard vs. involuntary theft/destruction
  - Then: Negative `-2` `artifact_slots` drives `extra_limit == 0` at Step 9b → `natal_paused == true`, `natal_seasons` stays frozen at `40` (NOT `0`), and `natal_mult == 1.0`; removing the debuff resumes `natal_paused == false` and ticks `40 → 41`; mid-combat `thần thức` debuff leaves `natal_paused == false` and `natal_seasons == 40`; voluntary unequip/discard resets to `0` with `+0` `heart_demon`; involuntary loss resets to `0` and adds `+8` `heart_demon`
  - Edge cases: `natal_paused == true` does NOT increment `natal_seasons` even while holding Cap `#3`

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/crafting/refining_natal_bond_test.gd` — must exist and pass

**Status**: [x] Verified (2026-11-30, Godot 4.7.1 GdUnit4):
- `res://tests/unit/crafting/refining_natal_bond_test.gd`: **11/11 PASSED** (0 errors, 0 failures, 0 orphans)
- `res://tests/unit/items/equip_slots_test.gd`: **13/13 PASSED** (0 errors, 0 failures, 0 orphans)
- `res://tests/unit/items/session_equip_test.gd`: **5/5 PASSED** (0 errors, 0 failures, 0 orphans)
- `res://tests/unit/combat` (7 suites): **154/154 PASSED** (0 errors, 0 failures, 0 orphans)
- `res://tests/unit/crafting/refining_upgrade_commission_temper_test.gd`: **3/3 PASSED** (0 errors, 0 failures, 0 orphans)
- `res://tests/unit/items/item_card_test.gd`: **8/8 PASSED** (0 errors, 0 failures, 0 orphans)

---

## Dependencies

- Depends on: `production/epics/m1-artifact-refining/story-001-refining-data-schema-and-furnace-config.md`, `production/epics/m1-artifact-refining/story-002-success-fuel-furnace-and-knapsack.md`
- Unlocks: `production/epics/m1-artifact-refining/story-006-session-economy-and-save-integration.md`, `production/epics/m1-artifact-refining/story-007-refining-window-and-cross-window-ui.md`
