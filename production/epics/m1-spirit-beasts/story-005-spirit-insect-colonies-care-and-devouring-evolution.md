# Story 005: Spirit Insect Colonies, Swarm Budget, Care Modes & Devouring Evolution

> **Epic**: Spirit Beasts & Spirit Insects (Linh Thú & Linh Trùng)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: L
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/gdd/spirit-beasts.md` (Rules 2, 5, 8; Formulas F1, F2, F5; `AC-SB-01`, `AC-SB-07`, `AC-SB-08`, `AC-SB-09`, `AC-SB-17`, `AC-SB-18`, `AC-SB-20`)
**Requirement**: `TR-sim-001`, `TR-modifiers-001`, `TR-stats-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0002: Random Streams`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`, `ADR-0014: World Scale, Tick Order & Simulation Budget`
**ADR Decision Summary**: Devouring Evolution and Swarm Sovereign awakening draw exclusively from keyed `RngUtils.stable_hash` streams (`ADR-0002`); `B_swarm` reads canonical `CharacterRules.than_thuc()` and `swarm_control_pct` from ephemeral `StatSheet.build()` (`ADR-0013`); colonies live as lightweight `Character.insect_colonies` dicts (`0` `WorldDB` `"people"` rows, `ADR-0014`) configured via frozen `creatures_linh_trung.json` (`ADR-0012`).
**ADR Version**: `ADR-0002`: `2026-11-29`; `ADR-0013`: `2026-11-29`; `ADR-0012`: `2026-11-29`; `ADR-0014`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Colony management and math are pure `RefCounted` GDScript (`LOW` risk); `ADR-0012` / `ADR-0014` add `MEDIUM` risk for maintaining frozen `GameData` immutability and zero `WorldDB` `"people"` row inflation for insect colonies.

**Control Manifest Rules (this layer)**:
- Required: Store insect colonies strictly on `Character.insect_colonies` (`<= 1` per `species_id`); compute `B_swarm`, `load_i`, `swarm_feed_season`, `V_diet_season`, and `evolve_chance` through `Breakdown`; use IEEE-754 epsilon `ceil(x - 1e-9)` on all stone/material ceilings; pre-check atomic payment before deducting any stone, item, or `diet_credit`, routing all stones via `MoneyLedger.player_pay(db, c, "", cost, "craft_fuel")`.
- Forbidden: Never create `WorldDB` `"people"` records for insects, never call global RNG, never overwrite saved `deploy_count` during Overload Trim, never allow living colonies/surplus insects to sell for stones (`0` resale), and never bypass the `held_value` / aged-herb auto-feed guard.
- Guardrail: Single-character Step 13b colony upkeep + auto-feed inventory sort + Overload Trim completes in `< 1 ms` (no performance impact on `WorldTicker` `<= 150 ms` budget because player colonies tick once per season in Step 13b).

---

## Acceptance Criteria

*From GDD `design/gdd/spirit-beasts.md` (`AC-SB-01`, `AC-SB-07`, `AC-SB-08`, `AC-SB-09`, `AC-SB-17`, `AC-SB-18`, `AC-SB-20`):*

- [x] **Colony Slots, `hatch_insect`, `B_swarm` & Reverse-Priority Overload Trim (`AC-SB-01`, `AC-SB-07`, `AC-SB-09`, `AC-SB-18`)**: `colony_slots_total = 1 + floor(L / 3) + (1 if has_active_pen else 0) + (1 if has_cap16 else 0)` (unaffected by `Spirit Garden`; dropping `has_active_pen` never deletes existing colonies and refuses new hatches until below cap); `hatch_insect(brood_item_id)` refuses `brood.tier > owner.realm_index`, full slots, or duplicate `species_id` in `0` seasons, otherwise appends a lightweight record to `Character.insect_colonies` (`0` rows added to `WorldDB` `"people"`, `tier = brood.tier`, `count = brood.start_count`, `mode = "breed"`, `hatched_this_season = true`, `deploy_count = 0` under Cap `#17` if another companion is active else `brood.start_count`, `Codex.BOOK_BEASTS` `"insect:" + species_id`, `xp_per_hatch_insect = 40.0`); `B_swarm = max(1, floor(max(1.0, than_thuc) * (1.0 + 0.12 * L) * max(0.25, 1.0 + (swarm_control_pct + (50.0 if has_cap16 else 0.0)) / 100.0)))` satisfies `459` (FE Mid `than_thuc=207, L=4, cap16`), `25` (`than_thuc=100, L=0, swarm_control_pct=-100`), and `1` (`than_thuc=1.0, swarm_control_pct=-100`); and reverse-priority Overload Trim trims `N_eff` to `B_swarm` without mutating saved `deploy_count`, zeroing any secondary (`k > 0`) colony trimmed below `N_deploy_min[t_k]` while preserving primary (`k == 0`) direct strikes.
- [x] **Care Modes, `prepaid_feed_lt` Wake Offset, `cull_colony`, `disband_colony` & Unpaid Shock (`AC-SB-07`, `AC-SB-09`)**: Waking `dormant → maintain|breed` charges upfront `maintain_feed = max(1, ceil(0.35 * swarm_feed_season - 1e-9))` via `MoneyLedger` `"craft_fuel"`, sets `prepaid_feed_lt = maintain_feed`, blocks returning to `dormant` until Step 13b clears `prepaid_feed_lt`, and Step 13b bills `max(0, full_bill - prepaid_feed_lt)` even after a mid-season `cull_colony` lowers `full_bill` (`0` double-billing, `0` negative refund); `breed` hitting `breed_target > 0` auto-switches to `"maintain"`; unpaid atomic failure in `breed` or `maintain` consumes `0` stones/materials/`diet_credit`, resets `prepaid_feed_lt = 0`, forces `mode = "dormant"`, and culls `10%` (`count = max(1, floor(count * 0.90))`) at same-realm OR culls `15%` + inflicts exact `+5` Heart Demon via `CharacterRules.add_tam_ma` at `+1` realm (`2.0×` stones AND `2.0×` `V_diet_season`); `dormant` decays `-5%`/season only after `8` dormant seasons when `not has_active_pen` and `not heirloom_locked`; `cull_colony` refuses `keep_count < 1` or `keep_count >= count`, clamps `deploy_count <= keep_count`, and both `cull_colony` and `disband_colony` refund `0` stones and `0` materials.
- [x] **Auto-Feed `diet_credit`, `held_value` / Aged-Herb Guard, Immature/Mature Herb Credit & `3.5×` Substitute (`AC-SB-17`)**: Step 13b `breed` auto-feed draws strictly from carried `material`/`herb` items matching species diet, skips planted (`plot >= 0`), `bound`, `reserved`, `breakthrough_main_herbs`, `linh_thach_khoang`, and any item matching `held_value > max(60, 3 * V_diet_season) OR (item.kind == "herb" and held_value > 2 * herb_credit)` (protecting a 100-yr `xich_huyet_dang` [`held_value = 864 > 90`] at BOTH `T0` and `T2` where `3 * V_diet_season = 1140 > 864`), sorts deterministically by `(held_value asc, age asc, item_id asc)`, credits herbs strictly at `herb_credit = max(1, floor(base_value * min(1.0, E(age))))` (`60`-yr `xich_huyet_dang` → `45`, `10`-yr → `22`), caps `diet_credit` at `2.0 * V_diet_season` (e.g., `50 - 12 → 24`, then Season-2 `count = 58` `V_diet = 14` consumes `diet_credit: 24 → 10` with `0` diet items/stones), and when `stone_substitute == true` on shortfall bills `stone_due = swarm_feed_season + ceil(3.5 * shortfall - 1e-9)` atomically (`3 + 42 == 45` LT for `count = 50` `bich_doc`).
- [x] **Deterministic Devouring Evolution, `evolved_this_season` Protection & Persistent Swarm Sovereign (`AC-SB-08`, `AC-SB-20`)**: `evolve_swarm(colony_id, material_selection)` refuses `mode == "dormant"`, `tier >= min(4, owner.realm_index + 1)`, `count < evolve_min_count[t]`, or disallowed items (`linh_thach_khoang`, `bound`, `reserved`, planted/breakthrough herbs, non-`material`/`herb`) in `0` seasons; consumes `V_evolve[target_t]` (`ItemRarity.of >= min_rarity[target_t]`, herb credit `max(1, floor(base_value * min(1.0, E(age))))`) and `evolve_fuel` via `craft_fuel`; rolls on `"%d:swarm_evolve:%d:%s:%d"` and (on success if `not sovereign`) `"%d:swarm_sovereign:%d:%s:%d"` with `p_sovereign = clamp(0.10 + 0.05 * target_t + eff(khi_van) * 0.001, 0.05, 0.50)`; success culls `80%` (`count_new = max(10, floor(count * 0.20))`), increments `tier += 1`, clamps `deploy_count <= count_new`, clears `evolve_insight_pp = 0`, sets `evolved_this_season = true` (skipping same-turn Step 13b billing), and permanently preserves `sovereign = true` across subsequent evolutions without re-rolling; failure culls `40%` (`count_new = max(1, floor(count * 0.60))`), clamps `deploy_count`, sets `evolved_this_season = true`, and adds `+10 pp` `evolve_insight_pp` capped at `30 pp`; and single-colony `T4` full-budget `payload_scale` (`1.2929 ± 1e-3`) exceeds `T0` (`0.3004 ± 1e-3`) by `4.30×`.

---

## Implementation Notes

*Derived from `ADR-0002`, `ADR-0013`, `ADR-0012`, and `ADR-0014` Implementation Guidelines:*

- Add `insect_colonies: Array = []` on `Character` (`src/gameplay/character/character.gd`) and implement all colony helpers inside `src/gameplay/character/beast_keeper.gd` (or a dedicated `src/gameplay/character/insect_colony_keeper.gd` (new) `RefCounted` helper composed by `BeastKeeper`).
- Keep Overload Trim deterministic and side-effect-free (returning `{trims, n_eff_by_id, total_load, overloaded}`) so `FighterCompiler`, `GameQuery.beasts`, and `BeastsWindow` share one exact computation without mutating saved `deploy_count`.
- Always run the atomic pre-check (`c.linh_thach >= stone_due` and `(shortfall == 0 or colony.stone_substitute)`) on simulated item picks **before** removing any item from `c.inventory`, decrementing `diet_credit`, or calling `MoneyLedger.player_pay()`.
- Keep `N_deploy_min[t]`, `unit_load[t]`, `feed_per_ref[t]`, `diet_val_per_ref[t]`, `evolve_min_count[t]`, and `v_evolve[t]` read strictly from frozen `gd.file("creatures_linh_trung")`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 003: Spirit Beast lifecycle, taming, advancement, Natal contract, and mount speed.
- Story 006: Full combat compilation (`FighterCompiler`), share-weighted Hölder-conjugate multi-colony combat parity in `fight.gd`/`engine.py`, and post-fight F6 swarm attrition.
- Story 007: Continue-mode `"succession"` colony inheritance (`heirloom_locked`) and save/load round-trip.
- Story 009: `BeastsWindow` Tab 2 UI controls and Z7 `evolve_swarm` material picker.

---

## Files

*Implemented code and test files:*

- `src/gameplay/character/character.gd` (added additive `insect_colonies: Array = []`, `to_dict()`, `validate_dict()`, `from_dict()` with `[]` fallback, no `SAVE_VERSION` bump)
- `src/gameplay/character/insect_colony_keeper.gd` (new pure `RefCounted` Spirit Insect colony engine)
- `src/gameplay/character/beast_keeper.gd` (added static `BeastKeeper.character_feed_cut()` shared helper)
- `src/gameplay/meta/codex.gd` (reused existing `"insect:<species_id>"` `BOOK_BEASTS` entries landed in Story 003; no edits required)
- `tests/unit/beasts/spirit_insect_colonies_test.gd` (new GdUnit4 test suite — 8 tests)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Colony slots, `hatch_insect`, `B_swarm` clamps & Overload Trim (`AC-SB-01`, `AC-SB-07`, `AC-SB-09`, `AC-SB-18`)
  - Given: FE Mid owner (`than_thuc = 207.0, L = 4, has_active_pen = true, has_cap16 = true`) with `T1`/`T2` broods and two colonies exceeding `B_swarm` where trimming colony `k = 1` leaves `0 < N_eff,1 < N_deploy_min[t_1]`
  - When: Computing `colony_slots_total` and `B_swarm`, hatching valid/invalid broods, and running Overload Trim
  - Then: `colony_slots_total == 4`, `B_swarm == 459` (and `25` at `than_thuc=100, swarm_control_pct=-100`, `1` at `than_thuc=1.0`); `T1` brood hatches into `Character.insect_colonies` (`0` `WorldDB` people rows, `hatched_this_season == true`), `T2` brood and duplicate `species_id` refuse in `0` seasons; Overload Trim zeroes `k = 1` (`N_eff,1 == 0`) while a sole/primary `k = 0` colony trimmed below `N_deploy_min` keeps `N_eff,0 > 0`, with saved `deploy_count` unchanged.
  - Edge cases: `has_active_pen` dropping to `false` retains 2 existing colonies at `L = 0` while refusing a 3rd hatch.
- **AC-2**: Care modes, `prepaid_feed_lt` wake-up offset, unpaid shocks & `cull_colony`/`disband_colony` (`AC-SB-07`, `AC-SB-09`)
  - Given: A dormant colony, a `breed` colony with `breed_target`, and unpaid same-realm & `+1` realm colonies
  - When: Waking from dormant, culling mid-season so `full_bill < prepaid_feed_lt`, ticking Step 13b, triggering unpaid failure, and running `cull_colony` / `disband_colony`
  - Then: Wake burns `maintain_feed` upfront (`craft_fuel`), sets `prepaid_feed_lt = maintain_feed`, blocks re-hibernation until Step 13b, and Step 13b bills `0` with `0` refund after mid-season cull; hitting `breed_target` switches to `"maintain"`; same-realm unpaid culls `10%` & forces `"dormant"`, `+1` unpaid culls `15%`, adds `+5` Heart Demon, and forces `"dormant"`; `cull_colony(id, 50)` on `count = 20` refuses; `cull_colony(id, 10)` and `disband_colony` refund `0` stones/materials.
  - Edge cases: Dormant decay `-5%` applies only after `dormant_seasons > 8` when `not has_active_pen` and `not heirloom_locked`, clamping `count >= 1`.
- **AC-3**: Auto-feed `diet_credit`, rare/aged-herb guard, herb credit & `3.5×` substitute (`AC-SB-17`)
  - Given: Pinned `bich_doc` `T0` `breed` colony (`count = 50`, `V_diet_season = 12`, `swarm_feed_season = 3`) with planted, `bound`, breakthrough, `400`-LT `van_nien_moc_linh`, `100`-yr `xich_huyet_dang` (`864` LT), and `50`-LT `linh_moc_tam`; plus a `T2` `bich_doc` (`count = 600`, `3 * V_diet = 1140`) holding `100`-yr `xich_huyet_dang`
  - When: Running Season-1 & Season-2 Step 13b, `stone_substitute == true`, `60`-yr / `10`-yr `xich_huyet_dang`, and `T2` auto-feed
  - Then: Season 1 skips all 5 protected items, consumes `linh_moc_tam`, caps `diet_credit == 24`, bills `3` LT, grows `50 → 58`; Season 2 with empty inventory uses `diet_credit: 24 → 10`, bills `4` LT, grows `58 → 67`; empty-inventory `stone_substitute` bills `45` LT atomically; `60`-yr credits `45`, `10`-yr credits `22`; `T2` herb-ratio guard (`864 > 90`) still skips the 100-yr `xich_huyet_dang`.
  - Edge cases: Failed atomic check with `stone_substitute == false` consumes `0` items and `0` `diet_credit`.
- **AC-4**: Deterministic Devouring Evolution, `evolved_this_season` skip & Swarm Sovereign (`AC-SB-08`, `AC-SB-20`)
  - Given: Awake `T1` colony (`count = 250, deploy_count = 250, owner.realm_index = 2, khi_van = 50`) with `V_evolve >= 320` (`ItemRarity.of >= 3`) + `evolve_fuel`
  - When: Running `evolve_swarm` with `u = 0.0, v = 0.0` (success + sovereign), then `T2 → T3`, and separately with `u = 0.999` (failure) and `mode == "dormant"`
  - Then: Success sets `tier == 2, count == 50, deploy_count == 50, sovereign == true, evolved_this_season == true` (skipping same-turn Step 13b with empty inventory), `payload_scale` rises `0.5148 → 0.5341 ± 1e-4` (pre-sovereign) / `0.6143 ± 1e-4` (with sovereign), and `T2 → T3` preserves `sovereign == true` without re-rolling; failure sets `count == 150, deploy_count == 150, evolved_this_season == true, evolve_insight_pp == 10` (capped at `30`); `dormant` and disallowed items refuse in `0` seasons; `p_sovereign` clamps to `[0.05, 0.50]` at `khi_van = -500/+1000`.
  - Edge cases: `T4` full-budget (`B_swarm = 15,000`) `payload_scale` (`1.2929 ± 1e-3`) exceeds `T0` (`0.3004 ± 1e-3`) by `4.30×`.

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/beasts/spirit_insect_colonies_test.gd` — exists and passes under GdUnit4

**Status**: [x] Verified 2026-11-30 — GdUnit4 (`Godot 4.7.1`) targeted beasts run: **20/20 PASSED** (`spirit_insect_colonies_test.gd` 8/8, `spirit_beast_lifecycle_test.gd` 8/8, `companion_data_lint_test.gd` 4/4), **0 errors, 0 failures, 0 flaky, 0 skipped, 0 orphans** (`reports/report_750`).

---

## Dependencies

- Depends on: `production/epics/m1-spirit-beasts/story-001-companion-data-v2-and-supply-pipeline.md`, `production/epics/m1-spirit-beasts/story-002-continent-supply-market-and-abode-beast-pen.md`, `production/epics/m1-spirit-beasts/story-004-step-13b-world-ticker-and-npc-beast-upkeep.md`
- Unlocks: `production/epics/m1-spirit-beasts/story-006-companion-combat-compilation-and-dual-engine-parity.md`, `production/epics/m1-spirit-beasts/story-007-succession-holding-death-release-and-save-roundtrip.md`, `production/epics/m1-spirit-beasts/story-008-game-session-actions-and-game-query-beasts.md`
