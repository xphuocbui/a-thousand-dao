# Story 002: Slip Crafting Engine, Smart-Default Picker, Altar & MoneyLedger

> **Epic**: Talismans (Phù Lục / Phù Đạo)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: L
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/talismans.md` (`#18`, Core Rules 2–4, 6–8; Formulas F1, F2, F6; States Table 1; Edge Cases; `AC-TL-01`, `AC-TL-02`, `AC-TL-03a`, `AC-TL-04`, `AC-TL-05`, `AC-TL-14a`, `AC-TL-14b`, `AC-TL-17`)
**Requirement**: `TR-sim-001`, `TR-sim-002`, `TR-modifiers-001`, `TR-stats-001`, `TR-config-001`, `TR-world-003`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0002: Random Streams`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`, `ADR-0014: World Scale, Tick Order & Simulation Budget`
**ADR Decision Summary**: All drawing, altar-yield, and Fortune-crit rolls draw in strict deterministic order from the passed `session_rng` stream with zero global RNG and zero draws on degenerate `0.0`/`1.0` chances (`ADR-0002`); all success, ink, and yield readouts flow through structured `Breakdown` (`ADR-0013`) reading frozen `GameData` (`ADR-0012`) and booking atomic `MoneyLedger.player_pay(..., "burn_craft")` (`ADR-0014`).
**ADR Version**: 2026-11-29 (`ADR-0002`: 2026-11-29; `ADR-0012`: 2026-11-29; `ADR-0013`: 2026-11-29; `ADR-0014`: 2026-11-29)

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `ADR-0002` (LOW risk): `RandomNumberGenerator` passed explicitly, `RngUtils.chance()` short-circuits `<= 0.0` / `>= 1.0` / `NAN` with `0` draws. `ADR-0012` / `ADR-0014` (MEDIUM risk): frozen `GameData` reads and `WorldDB` indexed `items_of()` access (`owner_id` never mutated in place before `put()`); `snappedf(..., 0.000001)` upkeep rounding matches `cave_abode.gd:38`.

**Control Manifest Rules (this layer)**:
- Required: Pass `session_rng` explicitly and consume `0` draws when `p_altar <= 0` or `p_crit <= 0`; compute player-observable totals through `Breakdown`; route all `items` lookups through `WorldDB.items_of()` and all ink/altar stone spends through `MoneyLedger.player_pay(db, c, "", cost, "burn_craft")` (`ADR-0002`, `ADR-0013`, `ADR-0014`).
- Forbidden: Never call global Godot RNG (`randf()`, `randi()`, `Array.shuffle()`); never read `assets/data/*.json` via `FileAccess`; never mutate `owner_id` in place on a live `WorldDB` item dict before `put()`; never instantiate `StatSheet.build()` inside `WorldTicker.tick()`'s per-NPC loop (`ADR-0002`, `ADR-0012`, `ADR-0013`, `ADR-0014`).
- Guardrail: Single `Talismans.draw()` and pure-peek `preview()` complete in `< 2 ms` headless (`0` per-frame work; `StatSheet.build() < 0.5 ms`; no performance impact expected on the `<= 150 ms` seasonal world tick because player draws execute once per player turn).

---

## Acceptance Criteria

*From GDD `design/gdd/talismans.md`, scoped to this story:*

- [x] **AC-1 (F1 Success Breakdown, Root Affinities, `CaveAbode.eff_level`, & Non-Stacking Facilities — `AC-TL-01`, `AC-TL-02`)**: `Talismans.success_chance(c, sheet, template_id, tier, ...)` returns a structured `Breakdown` matching F1 within `±0.05 pp`: Foundation Establishment fixture (`L = 3, than_hon = 70, Thuy = 40, Hoa = 60`, active home `talisman_altar` L2 `+8`) on T1 `hoa_cau` (`diff_eff = 55`) returns `80.74%`; extreme low (`L = 0, than_hon = 1, Thuy = -20, Elem_match = -10, talisman_success_total = -50`, `diff_eff = 90`) clamps to `5.00%` (`35.20%` at `diff_eff = 55`); high fixture (`L = 9, than_hon = 100, Thuy = 80, Hoa = 80, talisman_success_total = 20`, T0 `diff_eff = 45`) clamps `fail_raw` to `0.0` and returns `95.00%`. Water talismans (`an_than`) apply both `+0.08/purity` Water ink-flow and `+0.15/purity` `Elem_match` (`Thuy = 60` → `+13.8 pp`); elementless (`kim_cuong`) uses `Elem_match = 0`; variant elements read `max(innate_variant_purity, constituent_base_purities...)`. `altar_level_eff = max(0, CaveAbode.eff_level(gd, qi, c.id, "w:talisman_altar", altar_level, 0))` when `at_home and not work.left` counts in `Active`, `Fading` (`level > 0`), and raise-in-progress `Building` (`L2 → L3` reads `2`), and reads `0` for initial L0→L1 `Building`, `Dormant`, `Left`, `Faded` to `0`, away-from-home, or negative level; when home sits inside a sect seat with L2 `talisman_hall` (`+6`), only `max(8, 6) = +8` applies (non-stacking).
- [x] **AC-2 (F2 Asymptotic Ink, Mixed Penalty + Discount, Decoupled `V_struct` / Catalyst Rules, & Smart-Default Picker — `AC-TL-03a`, `AC-TL-04`)**: Ink calculation satisfies exact integer LT on all F2 fixtures: T1 `hoa_cau` (`Thuy = 60, talisman_ink_pct = -10, altar_level_eff = 2`) gives `discount = 0.1914`, `ink_mult = 0.8086`, `ink = 73` LT; T0 `hoa_cau` with `Thuy = 80` AND `talisman_ink_pct = +40` gives `ink_mult = 1.2000`, `ink = 18` LT (`21` LT at `Thuy = 0`); `d_raw = 10,000` stays strictly `ink_mult > 0.50` (`ink = 8` LT); `altar_level_eff = 10` gives `p_altar = 0.50` (strictly `< 1.0`). Material validation enforces `V_struct >= V_mat_talisman[tier]` counting strictly `kind == "material"` with `rarity >= min_rarity[tier]` (excluding `linh_thach_khoang`); below-`min_rarity` materials and unplanted herbs (`V_cat`) NEVER count toward `V_struct`; submitting `> 1` catalyst or missing a required element catalyst is refused (`0` spend, `0` seasons); surplus `V_struct` returns no change. Smart-default picker follows exact deterministic order: Step 1 `(rarity asc, is_element_match desc, base_value asc, origin_market asc, item_id asc)`, Step 2(a) below-`min_rarity` material catalyst `(rarity asc, base_value asc, origin_market asc, item_id asc)`, Step 2(b) unplanted herb catalyst sorted strictly `(herb_value asc, age asc, origin_market asc, item_id asc)` (selecting `11` LT `hoa_linh_chi` over `3,000` LT `hoa_than_qua`), and Step 2(c) qualifying-substrate fallback (holding only `yeu_cot` R1 + `xich_dong` R2 and no herbs on T0 `hoa_cau` selects `1 × xich_dong` without wasting `yeu_cot`).
- [x] **AC-3 (1-Season Draw Execution, `calligrapher` Perks, Atomic `MoneyLedger` Formula H Conservation, & RNG Determinism — `AC-TL-05`, `AC-TL-17`)**: Pre-flight requires `c.linh_thach >= ink` upfront even with `calligrapher` (`c.linh_thach == 72` vs `ink = 73` refuses with `0` spend, `0` XP, `0` seasons). On resolution, deterministic RNG draws execute in fixed order `(1) F1 success roll -> (2) altar_bonus_yield [drawn iff p_altar > 0 and allow_bonus_yield] -> (3) crit_bonus_yield [drawn iff p_crit > 0 and allow_bonus_yield]`; `calligrapher` (`craft:talismans`) adds `+1` yield when `allow_bonus_yield == true` and saves `floor(0.50 * ink)` on failure (`ink_net = max(1, ink - ink_fail_refund)`, so `ink = 73` fail burns `37` LT once and `ink = 1` fail burns `1` LT once) via `MoneyLedger.player_pay(db, c, "", ink_net, "burn_craft")` (`ΔM == 0, gap == 0`). Output stack inherits `origin_market` via Trade Goods Formula I (`argmax V_i * q_i` as held, with exact 3-step tie-break) and merges by canonical `stack_key`. A 50,000-trial randomized property test over draws, fail refunds, `ink = 1`, and positive/negative `talisman_ink_pct` asserts `0` violations (`gap == 0`, `ink_net >= 1`, `ink_mult > 0.50`). Pure-peek previews leave `to_dict()` and `session.rng` byte-identical.
- [x] **AC-4 (Mastery XP, `talisman_altar` Build/Raise/Upkeep via `MoneyLedger`, Rare Patterns, & Partitioned `Look-only lock` — `AC-TL-14a`, `AC-TL-14b`)**: Mastery XP uses `template.xp_override` when non-null (replacing `xp_base[tier]` directly: `pha_canh` success = `80`, `than_hanh` success = `35`, `than_hanh` fail = `round_half_up(17.5) = 18`), advances `L = 0 -> 1` at `100` XP (`next = 200`), and adds `0` XP at `L == 9`. Raising a Grade-1 Cave Abode's `talisman_altar` from L1 to L2 costs `1,920` LT (`800 * 2.4^1`), charges seasonal upkeep `ceil(snappedf(24 * 0.80, 0.000001)) = 20` LT at Earth purity `50`, and routes both build/raise and upkeep through `MoneyLedger.player_pay(db, c, "", cost, "burn_craft")` (on-continent `|gap| < 1e-6`, off-continent direct deduction per `money_ledger.gd:201–206`). Learning a `talisman_pattern` consumes `0` seasons, records in `character.known_talisman_patterns` and `Codex`, and refuses duplicates unconsumed (`0` seasons). While `GameSession.pending_blocker().kind != "none"`, `draw_talisman` and `learn_talisman_pattern` are refused (`Look-only lock`, `0` spend, `0` mutation).

---

## Implementation Notes

*Derived from `ADR-0002`, `ADR-0012`, `ADR-0013`, & `ADR-0014` Implementation Guidelines:*

1. **Rewrite `src/gameplay/crafting/talismans.gd`:**
   - Replace the legacy 4-talisman stub with `preview_draw(...)` (pure-peek returning `Breakdown`s, smart-default picks, warnings, and exact refusal reason without mutating `WorldDB` or `rng`), `smart_pick_inputs(...)`, `validate_inputs(...)`, `success_chance(...)` (F1), `ink_cost(...)` (F2), `draw(...)`, and `learn_pattern(...)`.
   - Remove the legacy `keeps_talisman()` `has_capability(13)` shortcut; read `sheet.total("talisman_keep_pct")` in F4 (`p_keep = keep_raw / (keep_raw + keep_half_k)`).
   - Inherit `origin_market` using Trade Goods Formula I verbatim (reuse `TradeGoods` helper if present or implement the exact 3-step tie-break shared with `Alchemy`/`Refinery`).
2. **Altar Integration (`src/gameplay/world/cave_abode.gd`, `src/gameplay/world/map_works.gd`):**
   - Ensure `MapWorks` / `CaveAbode` recognizes `stat: "talisman_altar"` with `material_elements: ["thuy", "moc"]`, `tho_cut` upkeep with `ceil(snappedf(..., 0.000001))`, and `MoneyLedger.player_pay(db, c, "", cost, "burn_craft")`.
   - In `Talismans`, read `CaveAbode.eff_level(gd, qi, c.id, "w:talisman_altar", altar_level, 0)` when `at_home and not work.left`, and resolve facility non-stacking against `talisman_hall` via `sheet.total("talisman_success") + max(0.0, altar_level_eff * altar_success_per_level - seat_hall_success_already_on_sheet)`.
3. **Session Facade & Codex (`src/gameplay/session/game_session.gd`, `src/gameplay/character/character.gd`, `src/gameplay/meta/codex.gd`):**
   - Add `known_talisman_patterns: Array[String]` to `Character` (`to_dict()`/`from_dict()`).
   - Update `GameSession.draw_talisman(params)` (`## Action.`) to accept structured `{template_id, tier, material_ids, catalyst_id}` (keeping backward-compatible single-string overload for legacy terminal/tests if helpful), enforce `pending_blocker().kind == "none"` and `focus_yield_share >= 0.50`, book ink via `MoneyLedger.player_pay(..., "burn_craft")`, and return `{ok, lines, events: [{kind: "talisman_drawn", ...}]}`.
   - Add `GameSession.learn_talisman_pattern(item_id)` (`## Action.`, `0` seasons, enforced under `Look-only lock`, updates `Codex`).
4. **Determinism (`ADR-0002`):** Use `RngUtils.chance(rng, p)` for `altar_bonus_yield` and `crit_bonus_yield` so `0.0` consumes `0` draws. Never draw from global RNG.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- `production/epics/m1-talismans/story-003-phu-bao-sealing-escrow-and-save.md`: Multi-season `seal_phu_bao`, `sealing_job`, `reserved_ink`/`reserved_items` escrow, `Sealing Exhaustion`, and save/load migration.
- `production/epics/m1-talismans/story-004-combat-pouch-and-dual-engine-parity.md`: Combat slotting, Fight-Start Prep, *Phù Bảo* combat execution, and GDScript/Python combat parity.
- `production/epics/m1-talismans/story-006-travel-breakthrough-and-event-utilities.md`: Runtime consumption of `pha_canh`, `than_hanh`, `an_than`, and `suc_dia` during breakthrough, travel, and event checks.
- `production/epics/m1-talismans/story-007-talisman-screen-workshop-ui.md`: `TalismanScreen` UI and `GameQuery` preview wrappers.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/crafting/talismans.gd`
- `src/gameplay/world/cave_abode.gd`
- `src/gameplay/world/map_works.gd`
- `src/gameplay/character/character.gd`
- `src/gameplay/meta/codex.gd`
- `src/gameplay/session/game_session.gd`
- `tests/unit/crafting/talismans_test.gd` (updated)
- `tests/unit/crafting/talisman_crafting_engine_test.gd` (new)

---

## QA Test Cases

*Written by `qa-lead` at story creation (`review_mode: full`). Implement in `tests/unit/crafting/talisman_crafting_engine_test.gd`.*

- **AC-1**: F1 success formula, root affinities, `CaveAbode.eff_level`, & facility non-stacking
  - Given: Controlled `Character` + `StatSheet` fixtures matching `AC-TL-01` and `AC-TL-02`, plus a Cave Abode with `talisman_altar` L2 in each lifecycle state (`Active`, `Fading` L2, raise-in-progress `Building` L2→L3, initial `Building` L0→L1, `Dormant`, `Left`, away-from-home) and a sect seat with L2 `talisman_hall` (`+6`).
  - When: Calling `Talismans.success_chance(...)` across all fixtures.
  - Then: Typical T1 `hoa_cau` = `80.74% ± 0.05 pp`; extreme low `diff_eff = 90` = `5.00%` (`35.20%` at `diff_eff = 55`); high T0 = `95.00%`; Water `an_than` (`Thuy = 60`) = `70.80%`; Thunder variant innate (`75/20/30`) reads `75` while non-innate (`0/60/40`) reads `60`; `Active`/`Fading`/raise `Building` give `altar_level_eff = 2` (`+8`), all others `0`; co-located home altar L2 (`+8`) + sect hall L2 (`+6`) adds `+8` total (never `+14`).
  - Edge cases: Negative `Thuy = -20`, negative `Elem_match = -10`, negative `talisman_success_total = -50`, and negative `altar_level = -1` floor cleanly with zero NaN or division errors.

- **AC-2**: F2 asymptotic ink, decoupled `V_struct` vs `V_cat`, & deterministic smart-default picker
  - Given: Scribe inventories covering mixed-rarity materials, `linh_thach_khoang`, cheap vs rare herbs (`11` LT `hoa_linh_chi` vs `3,000` LT `hoa_than_qua`), and `yeu_cot` + `xich_dong` with zero herbs.
  - When: Evaluating `ink_cost()`, `validate_inputs()`, and `smart_pick_inputs()`.
  - Then: Exact ink values (`73`, `18`, `21`, `8` LT) and `p_altar(10) == 0.50`; `linh_thach_khoang`, below-`min_rarity` padding, `> 1` catalyst, and missing catalyst all return `ok == false` with `0` spend; smart-default picks `hoa_linh_chi` over `hoa_than_qua` and triggers Step 2(c) qualifying-substrate fallback (`1 × xich_dong`, leaving `yeu_cot` untouched) on T0 `hoa_cau` with no herbs.
  - Edge cases: Surplus `V_struct` consumes whole units with `0` LT change; `d_raw = 10,000` still keeps `ink_mult > 0.50` strictly.

- **AC-3**: 1-season draw execution, `calligrapher` fail refund, 50,000-trial Formula H conservation, & RNG determinism
  - Given: Two identical seeded `GameSession` instances and a fixed-seed 50,000-trial property harness (`MoneyLedger` on-continent).
  - When: Running `draw_talisman` with `linh_thach == ink - 1` (refusal), with `calligrapher` on forced success/fail seeds (including `ink = 1`), running pure-peek `preview_draw`, and executing the 50,000-trial randomized conservation loop.
  - Then: Short purse refuses (`0` spend/XP/seasons); `calligrapher` adds `+1` yield on `allow_bonus_yield` success and burns `37` LT once on `ink = 73` fail (`1` LT on `ink = 1` fail); identical seeds yield byte-identical state and inventory; `preview_draw` leaves `to_dict()` and `rng.state` byte-identical; 50,000-trial property test records `0` violations (`gap == 0`, `ink_net >= 1`, `ink_mult > 0.50`).
  - Edge cases: `p_altar == 0.0` and `p_crit == 0.0` consume `0` extra RNG draws after the F1 roll.

- **AC-4**: Mastery XP `xp_override`, `talisman_altar` `MoneyLedger` accounting, patterns, & `Look-only lock`
  - Given: Scribe drawing `pha_canh` and `than_hanh`, scribe at `L = 9`, Grade-1 Cave Abode raising L1 `talisman_altar` to L2 at Earth purity `50`, a `talisman_pattern` item (plus duplicate), and a session with `pending_event` active.
  - When: Executing draws, altar raise + seasonal upkeep, `learn_talisman_pattern`, and attempting draw/learn during `pending_event`.
  - Then: `pha_canh` awards `80` XP, `than_hanh` awards `35` success / `18` fail XP, `L = 9` awards `0` XP; L1→L2 raise burns `1,920` LT and L2 upkeep burns `20` LT via `MoneyLedger.player_pay(..., "burn_craft")` (`|gap| < 1e-6` on-continent, direct deduction off-continent); learning pattern takes `0` seasons and logs to `known_talisman_patterns` + `Codex`, duplicate is refused unconsumed; active `pending_event` refuses both `draw_talisman` and `learn_talisman_pattern` with `0` mutation.
  - Edge cases: Learning a *Phù Bảo* pattern below Core Formation succeeds (`0` seasons, Codex logged).

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/crafting/talisman_crafting_engine_test.gd` (plus updated `tests/unit/crafting/talismans_test.gd`) — must exist and pass under gdUnit4.

**Status**: [x] Verified under GdUnit4 (Godot 4.7.1, 2026-12-01) — 0 errors, 0 failures, 0 orphans:
- `tests/unit/crafting/talisman_crafting_engine_test.gd`: 8/8 PASSED
- `tests/unit/crafting/talismans_test.gd`: 3/3 PASSED
- `tests/unit/crafting/talisman_data_catalogue_test.gd`: 5/5 PASSED
- `tests/unit/world/cave_abode_home_test.gd`: 12/12 PASSED
- `tests/unit/world/map_works_test.gd`: 7/7 PASSED
- `tests/integration/economy/money_conservation_test.gd`: 1/1 PASSED
- `tests/unit/world/sect_halls_test.gd`: 7/7 PASSED

---

## Dependencies

- Depends on: `production/epics/m1-talismans/story-001-data-catalogue-modifiers-and-materials.md`
- Unlocks: `production/epics/m1-talismans/story-003-phu-bao-sealing-escrow-and-save.md`, `production/epics/m1-talismans/story-004-combat-pouch-and-dual-engine-parity.md`, `production/epics/m1-talismans/story-006-travel-breakthrough-and-event-utilities.md`
