# Story 006: Travel Departure Toggles (`suc_dia`/`an_than`), Breakthrough & Event Utility Integration

> **Epic**: Talismans (Phù Lục / Phù Đạo)
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/talismans.md` (`#18`, Core Rules 2, 5c, 7; Formula F7; States Table 2; Edge Cases; `AC-TL-10`, `AC-TL-11`, `AC-TL-14a`, `AC-TL-17`)
**Requirement**: `TR-sim-001`, `TR-realms-001`, `TR-session-001`, `TR-travel-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0002: Random Streams`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: All utility consumption `p_keep` rolls draw deterministically in fixed order (`suc_dia` -> `an_than`) from the passed `session_rng` stream with zero draws on pure-peek previews (`ADR-0002`, `ADR-0006`); Realm-Breaking Talisman (`pha_canh`) routes strictly through `CultivationRules.breakthrough_chance()`'s itemized `Breakdown` respecting `Ladder` great-breakthrough resets (`ADR-0013`).
**ADR Version**: 2026-11-29 (`ADR-0002`: 2026-11-29; `ADR-0006`: 2026-11-29; `ADR-0013`: 2026-11-29)

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `ADR-0002` & `ADR-0013` (LOW risk): plain `RefCounted` GDScript with `RngUtils.chance()`, `clampf(..., 0.0, 1.0)` for IEEE-754 piecewise tile split `α`, and `Ladder` realm-step queries. `ADR-0006` (MEDIUM risk): pure-peek travel/breakthrough/event previews return deep copies with `0` `WorldDB` or `rng` mutations, and `toggle_utility_talisman` obeys partitioned `Look-only lock`.

**Control Manifest Rules (this layer)**:
- Required: Keep every travel/breakthrough/event preview strictly side-effect-free (`to_dict()` and `session.rng` identical before/after); draw `p_keep` via `RngUtils.chance(rng, p_keep)` in fixed order `(1) suc_dia -> (2) an_than` on combined departure; route all consumption through universal multi-stack deduction order (`bound: true -> origin_market asc -> item_id asc`) (`ADR-0002`, `ADR-0006`, `ADR-0013`).
- Forbidden: Never apply `talisman_power_pct` to `pha_canh`, `than_hanh`, `an_than`, or `suc_dia`; never apply `suc_dia` on Teleport Array jumps; never allow Breakthrough mutations under `Look-only lock` or block in-context Event Card utility toggles during a pending event (`ADR-0006`, `ADR-0013`).
- Guardrail: Route travel calculation with piecewise `suc_dia`/`an_than` runs in `< 1 ms` per departure preview/commit (no per-frame impact expected — runs once on route selection or departure confirmation).

---

## Acceptance Criteria

*From GDD `design/gdd/talismans.md`, scoped to this story:*

- [x] **AC-1 (Locked Realm-Breaking Talisman `pha_canh` Breakthrough Contract — `AC-TL-10`, `AC-TL-14a`)**: Drawing `pha_canh` (exempt from combat `tier <= realm_index` gate, fixed Tier 2 `V_struct = 300, min_rarity = 3, ink_base = 188, allow_bonus_yield = false`) produces exact `1` slip even with `calligrapher`. In Breakthrough Preview on a realm step's first pill attempt while holding `pha_canh`, the toggle defaults **`ON`**, and the player may toggle it **`OFF`** (leaving the slip unused and `talisman_used_this_breakthrough` unset). When left `ON` on a pill breakthrough, `CultivationRules.breakthrough_chance()` adds exact **`+5 pp` (`τ = 0.05`)** unscaled by `talisman_power_pct = +100%`, evaluates `p_keep` using universal multi-stack deduction order, sets `talisman_used_this_breakthrough = true` even when preserved by `p_keep` (blocking any second use on that realm step), clears that flag on a successful **great breakthrough**, and never applies or consumes on a **bare** breakthrough. While `GameSession.pending_blocker().kind != "none"`, toggling `pha_canh` or triggering breakthrough is refused (`Look-only lock`), while read-only breakthrough preview remains allowed.
- [x] **AC-2 (Dual-Use `than_hanh` & Event Card Utility Toggles Under Partitioned `Look-only lock` — `AC-TL-11`, `AC-TL-14a`)**: Qi Refining (`realm_index = 0, L = 1`) cultivators draw and use `than_hanh` (fixed Tier 1) without realm refusal. `than_hanh` acts both as a slotted Combat escape art (`e_art = 0.55, escape_channel = 1.0 s, cd = 6.0 s, cost_share = 0`) AND as an opt-in (OFF by default) Event Card flee check bonus (`+20` `flee_score`, never applied to hide/stealth checks), drawing from the same shared stack pool: consuming the last `owned_qty = 1` unit on an Event flee check (`talisman_keep_pct = 0`) immediately auto-unslots it from Combat (`Exhausted`). `an_than` (fixed Tier 1) acts as an opt-in Event Card hide/sneak bonus (`+25` `stealth`). Both Event Card toggles (`than_hanh` flee and `an_than` hide) are explicitly **ALLOWED** in-context while a blocking event is pending (`pending_blocker().kind == "event"`).
- [x] **AC-3 (Travel Departure Toggles `suc_dia` & `an_than`, Exact Piecewise Cutoffs, Combined Order, & RNG Determinism — `AC-TL-11`, `AC-TL-17`)**: On non-teleport travel departure (both toggles opt-in OFF by default; max `1` `an_than` + `1` `suc_dia` per departure; `suc_dia` refused on Teleport Arrays):
  - `an_than` multiplies Travel Formula E stretch hazard by `0.50x` for stretches `s <= 3` only (`1.0x` for `s >= 4`): Stretch 2 hazard `0.2982` lowers encounter probability from `25.78%` to `13.85% ± 0.05 pp`, while Stretch 4 runs unmodified.
  - `suc_dia` (fixed Tier 2, Foundation Establishment `realm_index = 1` exempt from combat realm gate) adds `+100` `travel_speed_pct` (`tsp`) for up to `S_max = 2.0` seasons piecewise: (a) `36` grassland road (`c = 1, v = 54`) + `14` jungle (`c = 2, v = 18`) at `tsp = +20` cuts `1.852` seasons to `1.010 ± 0.001` seasons; (b) `10` road + `40` jungle at `tsp = 0` (`4.630` baseline) splits at exact `α = clamp(rem / Δt_boost(k), 0.0, 1.0) = 1/3` on jungle tile 35 (route tile `k = 45`), yielding `2.630 ± 0.001` seasons (`2 + 17/27`, saving exact `2.000` seasons, with flight drain reading boosted speed before cutoff and unboosted after).
  - When BOTH `suc_dia` and `an_than` are toggled ON on the same departure, `suc_dia` computes compressed tile durations and stretches `s = 1..ceil(T_eff)` FIRST (Formula D), `an_than` then applies `0.50x` hazard to stretches `1..3` of that compressed itinerary (Formula E), and departure `p_keep` RNG draws execute deterministically in fixed order `(1) suc_dia -> (2) an_than` (pure-peek travel previews leave `to_dict()` and `rng.state` byte-identical).

---

## Implementation Notes

*Derived from `ADR-0002`, `ADR-0006`, & `ADR-0013` Implementation Guidelines:*

1. **Breakthrough Integration (`src/gameplay/cultivation/cultivation_rules.gd`, `src/gameplay/character/character.gd`, `src/gameplay/session/game_session.gd`):**
   - Replace automatic `Talismans.apply_for_check(..., "breakthrough", ...)` with explicit toggle state (`use_pha_canh`: defaults `true` on first pill attempt of a realm step when held and `not c.talisman_used_this_breakthrough`, opt-out via `toggle_utility_talisman({context: "breakthrough", template_id: "pha_canh", on: bool})`).
   - Apply unscaled `+5.0` (`τ = 0.05`) in `CultivationRules.breakthrough_chance()` only on pill attempts when armed, roll `p_keep` via `Talismans.consume_utility(...)` (universal stack order), set `talisman_used_this_breakthrough = true` regardless of `p_keep`, and clear `talisman_used_this_breakthrough = false` on successful great breakthrough.
2. **Event Engine Integration (`src/gameplay/events/event_resolver.gd`, `src/gameplay/events/event_engine.gd`, `src/gameplay/session/game_session.gd`):**
   - Replace legacy automatic `evade` talisman consumption with explicit opt-in toggle state on the active Event Card (`than_hanh` `+20` `flee_score` for flee checks; `an_than` `+25` `stealth` for hide/sneak checks).
   - Ensure consuming the last unit of a dual-use `than_hanh` stack immediately cleans up any `Slotted` Combat loadout reference (`auto-unslot` -> `Exhausted`).
   - Permit `toggle_utility_talisman({context: "event", ...})` when `pending_blocker().kind == "event"` (in-context exemption per `talismans.md:41`).
3. **Travel Integration (`src/gameplay/world/travel.gd`, `src/gameplay/session/game_session.gd`):**
   - Extend `Travel.plan()` / `Travel.preview()` / `Travel.depart()` with optional `{use_suc_dia: bool, use_an_than: bool}` (default both `false`), refusing `use_suc_dia == true` on Teleport Array routes and exposing `suc_dia_truncated: bool` / `an_than_truncated: bool` metadata for Travel Focus Comparison amber `⚠` warnings.
   - Implement exact F7 piecewise tile loop with `α = clampf(rem / dt_boost, 0.0, 1.0)` FIRST, then stretch hazard loop (`s <= 3 -> 0.50x`) over the compressed stretches, and on commit run `p_keep` in fixed order `(1) suc_dia -> (2) an_than`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- `production/epics/m1-talismans/story-008-cross-screen-talisman-touchpoints-ui.md`: UI rendering of Breakthrough Preview toggle, Travel Focus Comparison cap-truncation `⚠` banners, and Event Card opt-in toggles.
- `production/epics/m1-talismans/story-004-combat-pouch-and-dual-engine-parity.md`: Combat compilation of `than_hanh` as a slotted escape art (already handled there; this story wires shared-stack consumption and auto-unslot from Event flee checks).

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/crafting/talismans.gd`
- `src/gameplay/cultivation/cultivation_rules.gd`
- `src/gameplay/world/travel.gd`
- `src/gameplay/events/event_resolver.gd`
- `src/gameplay/character/character.gd`
- `src/gameplay/session/game_session.gd`
- `tests/unit/crafting/talismans_test.gd` (updated)
- `tests/integration/crafting/talisman_utilities_integration_test.gd` (new)

---

## QA Test Cases

*Written by `qa-lead` at story creation (`review_mode: full`). Implement in `tests/integration/crafting/talisman_utilities_integration_test.gd`.*

- **AC-1**: Locked `pha_canh` breakthrough contract & `Look-only lock`
  - Given: Foundation Establishment scribe (`L = 4`, `calligrapher`, `talisman_power_pct = +100%`) holding `pha_canh`, tested on pill breakthrough (default ON, opted OFF, kept by `p_keep`, second attempt on same step, after great breakthrough), bare breakthrough, and with `pending_event` active.
  - When: Previewing and executing breakthroughs across each state.
  - Then: Draw yields exact `1` slip; first pill attempt defaults ON and adds exact `+5 pp` (`0.05`, unscaled); opting OFF leaves slip untouched and flag unset; using it sets `talisman_used_this_breakthrough = true` even when kept by `p_keep`, blocking a second use until cleared by a great breakthrough; bare breakthrough neither adds `+5 pp` nor consumes; active `pending_event` refuses toggle/trigger while permitting read-only preview.
  - Edge cases: `pha_canh` deduction follows universal multi-stack order (`bound: true` first).

- **AC-2**: Dual-use `than_hanh`, `an_than` stealth, shared stack auto-unslot, & in-context Event Card lock exemption
  - Given: Qi Refining (`realm_index = 0, L = 1`, `talisman_keep_pct = 0`) character holding `owned_qty = 1` `than_hanh` slotted in Combat AND `owned_qty = 1` `an_than`, with a blocking event pending (`pending_blocker().kind == "event"`).
  - When: Toggling `than_hanh` ON for a flee check and `an_than` ON for a hide check during the blocking event.
  - Then: Both toggles succeed in-context under `Look-only lock`; `than_hanh` adds `+20` `flee_score` (and `0` to hide/stealth), consumes the `1` unit, and immediately removes `than_hanh` from Combat loadout (`Exhausted`); `an_than` adds `+25` `stealth` on hide check.
  - Edge cases: Toggling `than_hanh` on a non-flee stat check or hide check is refused / has `0` effect.

- **AC-3**: Travel departure `suc_dia` & `an_than`, exact piecewise split `α`, combined order, & RNG determinism
  - Given: Foundation Establishment (`realm_index = 1`) traveler on: (a) `36` grassland road + `14` jungle (`tsp = +20`), (b) `10` road + `40` jungle (`tsp = 0`), (c) 4-stretch trip with Stretch 2 hazard `0.2982`, and (d) Teleport Array jump.
  - When: Previewing and departing with `suc_dia` alone, `an_than` alone, both combined, and `suc_dia` on Teleport Array, across two identical seeded sessions.
  - Then: (a) cuts `1.852 -> 1.010 ± 0.001` seasons; (b) splits at `α = 1/3` on route tile `k = 45` yielding `2.630 ± 0.001` seasons (`suc_dia_truncated == true`); (c) Stretch 2 encounter prob drops `25.78% -> 13.85% ± 0.05 pp` while Stretch 4 is unmodified (`an_than_truncated == true`); combined (b) applies `suc_dia` (`2.630` s = `3` stretches) first so `an_than` halves all `3` compressed stretches, and rolls `p_keep` in `(1) suc_dia -> (2) an_than` order identically across both seeds; (d) Teleport Array refuses `suc_dia`; pure-peek previews leave `to_dict()` and `rng.state` byte-identical.
  - Edge cases: Attempting to arm `2` `suc_dia` or `2` `an_than` on one departure is refused.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/crafting/talisman_utilities_integration_test.gd` — must exist and pass under gdUnit4.

**Status**: [x] Verified under GdUnit4 (Godot 4.7.1, 2026-12-01) — 0 errors, 0 failures, 0 orphans:
- `tests/integration/crafting/talisman_utilities_integration_test.gd`: 8/8 PASSED
- `tests/unit/crafting/talismans_test.gd`: 3/3 PASSED
- `tests/unit/crafting/talisman_crafting_engine_test.gd`: 8/8 PASSED
- `tests/unit/events/event_engine_runtime_test.gd`: 11/11 PASSED
- `tests/unit/session/event_stealth_test.gd`: 3/3 PASSED
- `tests/unit/world/travel_test.gd`: 8/8 PASSED
- `tests/unit/world/travel_grid_test.gd`: 7/7 PASSED
- `tests/unit/cultivation/cultivation_rules_test.gd`: 33/33 PASSED
- `tests/integration/crafting/talisman_tribulation_and_economy_test.gd`: 6/6 PASSED

---

## Dependencies

- Depends on: `production/epics/m1-talismans/story-002-slip-crafting-engine-and-ledger.md`, `production/epics/m1-talismans/story-004-combat-pouch-and-dual-engine-parity.md`
- Unlocks: `production/epics/m1-talismans/story-007-talisman-screen-workshop-ui.md`, `production/epics/m1-talismans/story-008-cross-screen-talisman-touchpoints-ui.md`
