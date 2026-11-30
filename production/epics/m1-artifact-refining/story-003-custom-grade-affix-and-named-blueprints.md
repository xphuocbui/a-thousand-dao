# Story 003: Custom Forging Grade Rolls, Affix Bias, `forge_scarred` & Named Blueprints

> **Epic**: Artifact Refining (Luyện Chế Pháp Bảo) (`m1-artifact-refining`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/gdd/artifact-refining.md` (`#16`, Rules 2, 5, 6, 10, 11, Formulas F3, F4, F8, `AC-AR-06`, `AC-AR-07`, `AC-AR-08`, `AC-AR-09`, `AC-AR-14`)
**Requirement**: `TR-sim-001`, `TR-modifiers-001`, `TR-codex-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0002: Random Streams`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0011: Save Format and WorldDB Persistence`
**ADR Decision Summary**: All custom-forge grade, crit, and affix draws consume the explicit passed `session.rng` in one canonical draw order (zero global RNG); `refine_grade_chance` and `khi_van` flow from ephemeral `StatSheet`; discovered repeatable named blueprints record on `c.known_blueprints` (save) and `CodexStore` (profile outside saves).
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: LOW
**Engine Notes**: `RandomNumberGenerator`, `Dictionary`, `Array`, and `RefCounted` are unchanged and LOW risk on Godot 4.7.1 (`ADR-0002`, `ADR-0013`). Sampling/determinism tests must use fixed seed lists (never wall-clock seeds) and verify zero draws on preview calls.

**Control Manifest Rules (this layer)**:
- Required: Pass `session.rng` explicitly into every drawing function (never store it on `Refinery`); enforce exact `ADR-0002` draw order (`roll_success` → `roll_grade` → `roll_crit` → sorted affix pool `roll_affix_id`/`roll_affix_val`; `1` draw on Named Forging; `0` draws on `learn_blueprint` and previews); keep `CodexStore` profile writes strictly outside save slots.
- Forbidden: Never call global `randf()`, `randi()`, `Array.shuffle()`, or `Array.pick_random()` in `src/gameplay/`; never hardcode material IDs for `resource_kind` lookups (read `map_resources.json:resource_kind`).
- Guardrail: Single custom or named forge resolution executes in `< 1 ms` (no per-frame or per-world-tick invocation).

---

## Acceptance Criteria

*From GDD `design/gdd/artifact-refining.md` (`AC-AR-06`, `AC-AR-07`, `AC-AR-08`, `AC-AR-09`, `AC-AR-14`), scoped to this story:*

- [x] **AC-1 (F3 `grade_cap`, `refine_grade_chance`, `forge_scarred` clamp, Khí vận crit, F8 XP overflow, & `ADR-0002` RNG order — `AC-AR-06`, `AC-AR-14`)**: Custom Forging computes `grade_cap = clamp(1 + floor(L/2) + floor(avg_rarity - min_rarity[tier] + 0.5) + floor(max(0, refine_grade_chance)/10), 0, min(4, tier + 2))` and `s = 1 + 0.65*ln(max(ρ, 1)) + 0.25*max(0, avg_rarity - min_rarity[tier]) + 0.025*max(0, refine_grade_chance) + max(0, furnace_level_eff)*0.08`: at Tier 2 (`min_rarity=3, avg_rarity=3.0, rgc=0`, no furnace), `L=4 → grade_cap=3` (rising to `4` with `rgc=10` and `s += 0.25`, while `rgc=-10` floors at `0`), `L=6 → grade_cap=4` with `P_raw == [40, 30, 18, 9, 3]%` at `ρ=1.0` and `s=1.4505 ± 0.001` (`Cực` `8.2% ± 0.2%`) at `ρ=2.0`; `avg_rarity=3.95` and `4.0` both yield `grade_cap=4` at `T2, L=4`; Tier 0 clamps `grade_cap` at `2` (*Trung*) and Khí vận crit (`p_crit = clamp(eff(khi_van) * 0.0015, 0, 0.50)`, live cap `22.5%`) advances at most `2 → 3` (*Thượng*), never `4`; `forge_scarred` (`craft:refining`) clamps `Phàm` (`0`) rolls upward to `min(1, grade_cap)` (`[0.0%, 51.5%, 23.4%, 16.9%, 8.2%]` at `s=1.4505`, never inflating `Cực`, and safe if a test override sets `grade_cap == 0`); F8 XP overflow advances `L=0 + 350 XP → L=2, 50 XP` and clamps surplus XP to `0` at `L=9`; two identical seeded runs execute exact `ADR-0002` draw order and produce byte-identical artifacts.
- [x] **AC-2 (F4 `≥ 25%` affix bias, `phong` `nguyen_to` rule, tie-break, variant convergence, & `exclude_roles` — `AC-AR-07`)**: Submitted structural materials apply `w_eff(a) = a.weight * (1 + 2.0 * match_share(a))` gated at `>= 25%` share of `V_struct` per element and live `map_resources.json:resource_kind` (`"ore"` default / `"beast"` / `"special"`): Tier 0 *Phi Kiếm* with 100% `tinh_thiet` sets `element="kim"` with `3×` weight on `liet` (`60`), `thiet_bich` (`30`), and `nguyen_to` (`45`); Tier 1 *Phi Kiếm* with 100% `yeu_dan` (`resource_kind == "beast"`) sets `element=""`, excludes `nguyen_to` before rolling, and gives `3×` weight on `ho_than` (`36`), `liet` (`60`), and `kien` (`60`); `11 × tinh_thiet` (`82.5%`) + `1 × han_ngoc` (`17.5% < 25%`) adds `0` Water bias; 50%/50% Metal/Fire tie resolves to `kim` in headless mode (`kim→moc→thuy→hoa→tho`) or player-chosen `tie_break_elem`; variant-root opt-in sets `loi` (Fire `>=25%` & Metal `>=25%`), `am` (Earth `>=25%` & Water `>=25%`), `hon_don` (`>=3` base elements `>=20%`), `bang` (Water `>=50%`), `quang` (Fire `>=50%`), or `phong` (any qualifying mats, keeping `nguyen_to` eligible at `1.0×` weight `15`, `match_share=0.0`); forged `nhan`/`ngoc_boi` keep `liet` and `kien` at weight `0`.
- [x] **AC-3 (`artifact_blueprint` rarity/stacking, 0-season `learn_blueprint`, `blueprint_min_tier`, `is_unique` refusal, & Bind-on-Forge Named Forging — `AC-AR-08`)**: `ItemRarity.of` handles `"artifact_blueprint"` using `kind_offset["artifact_blueprint"] = 2` so Grades `1/2/3` return rarity `3/4/5`; `ItemFactory` constructs `artifact_blueprint` records (`{kind: "artifact_blueprint", template: named_id, grade, qty, value, bound, reserved, owner_id}`) using the 8-key `add_or_merge` stack key and `value = max(1, ceil((base.base_value * tier[blueprint_min_tier[grade]].value_scale * grade.value_mult * 1.5) - 1e-6))`; `learn_blueprint` consumes `0` seasons and `0` RNG draws, refuses under `event_waiting`, succeeds even when `season_time_used = 0.75` (`< 50%` focus), adds `template` to `c.known_blueprints` and profile `CodexStore`, refuses duplicate blueprints without consuming them, and degrades blueprints referencing removed `named_id` to `value = 1` + refused learn; Named Forging refuses unknown blueprints, `tier < blueprint_min_tier[grade]`, and any `is_unique(id)` or non-`"craft"` template; on success (`1` RNG draw, `khi_van` crit disabled) `named_forge` for `"blade-whetted-ring"` at Tier 1 (`V_req = ceil(120*1.2) = 144`, `fc = 0`) charges `fuel_named = 211` LT (`rho_fuel_k = 0.0`) and spawns `ItemFactory.named_artifact("blade-whetted-ring", 1)` with permanent `bound: true`, `maker_id = c.id`, and Formula I `origin_market` computed strictly over `V_struct`.
- [x] **AC-4 (Decoupled `rarity >= 1` element catalyst validator for Named Forging & Tier Raising — `AC-AR-09`)**: Shared element-catalyst validator accepts `1 <= rarity < min_rarity[tier]` materials strictly on Named Forging and Tier Raising (never Custom Forging or Affix Tempering): for a Tier 4 (`min_rarity=4`) Thunder (`loi`) blueprint or Tier 3→4 Thunder Tier Raise with `V_struct` met by R4 `loi_kich_moc` (Wood), adding only R2 Water `han_ngoc` is refused, whereas adding `1 × tinh_thiet` (R1 Metal) OR `1 × xich_dong` (R2 Fire) is accepted without requiring R4 Fire/Metal, and the catalyst never contributes to `V_struct`, `ρ`, `avg_rarity`, or Formula I `origin_market`; all preview calls consume `0` RNG draws and run in `< 1 ms`.

---

## Implementation Notes

*Derived from `ADR-0002`, `ADR-0013`, `ADR-0011`, and `design/gdd/artifact-refining.md` Rules 5–6, 10–11:*

- Implement Formula I `origin_market` calculation strictly over `V_struct` entries (`r_i >= min_rarity[tier]`) as a shared helper on `Refinery` (reused by Custom Forging and Named Forging; Tier Raising and Tempering preserve existing `origin_market` and `maker_id`). Tie rule: shared origin among max-value structural stacks → that origin; different origins or untagged → crafter's current market; no local market → lowest `origin_market` ID lexicographically.
- In `ItemFactory.artifact(...)` / `Refinery`: add an optional affix-weight map parameter so `Refinery` passes F4's `w_eff(a)` directly while keeping existing callers backward-compatible; sort eligible affixes by `id` ascending before sampling without replacement (`roll_affix_id`, then `roll_affix_val`) to enforce `ADR-0002` cross-platform determinism.
- In `src/gameplay/items/item_rarity.gd`, add explicit `"artifact_blueprint"` match arm reading `int(item.get("grade", 1))` + `kind_offset["artifact_blueprint"]` (`2`).
- Store `known_blueprints: Array` (sorted or deduplicated `Array[String]`) on `Character` (`src/gameplay/character/character.gd`), initialized empty in `new()` and serialized cleanly in `to_dict()` / `from_dict()`.
- Check `c.has_edge("craft:refining")` (or the repo's exact `NpcTraits` edge query API on `Character` / `StatSheet`) for `forge_scarred` clamp-upward behavior.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 002: Base F1 `p_refine`, F2 `fuel_cut`, `earth_fire_furnace` pre-guards, pre-flight refusals, and knapsack picker.
- Story 004: Tier Raising (`tier_raise`), Master Refiner Commissions (`commission_tier_raise`, `W4`), Affix Tempering Modes A & B, and fine-grid Formula J scan.
- Story 005: Natal Treasure attunement, Step 9b tick, and `W4` Cap `#3` slot gating.
- Story 006: `MoneyLedger.player_pay(..., "burn_craft")` settlement, `GameSession` / `GameQuery` exposure, and full `SAVE_VERSION = 3` integration round-trip.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/crafting/refinery.gd`
- `src/gameplay/items/item_factory.gd`
- `src/gameplay/items/item_rarity.gd`
- `src/gameplay/character/character.gd`
- `src/gameplay/meta/codex_store.gd`
- `src/gameplay/economy/market.gd`
- `tests/unit/crafting/refining_grade_affix_blueprints_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: F3 `grade_cap`, `refine_grade_chance`, `forge_scarred`, Khí vận crit, F8 XP overflow, and `ADR-0002` determinism
  - Given: Tier 2 refiner (`min_rarity=3`) tested at `L=4` vs. `L=6`, `avg_rarity=3.0 / 3.95 / 4.0`, `rgc=-10 / 0 / +10`, `ρ=1.0 / 2.0`, `forge_scarred` off/on (plus synthetic `grade_cap=0` override), Tier 0 max-stat refiner (`L=9, avg_r=4.0, rgc=20`), and fixed seed list `[101, 202, 303]`
  - When: Computing grade distributions, executing Custom Forging on identical seeds, and awarding `350` XP at `L=0` plus `500` XP at `L=9`
  - Then: `T2 L=4` gives `grade_cap=3` (`4` with `rgc=+10` and `s += 0.25`; `3` with `rgc=-10`); `avg_rarity=3.95` and `4.0` both give `grade_cap=4`; `T2 L=6 ρ=1.0` matches `[40,30,18,9,3]%` and `ρ=2.0` gives `s=1.4505 ± 0.001` (`Cực 8.2% ± 0.2%`); `forge_scarred` yields `[0.0%, 51.5%, 23.4%, 16.9%, 8.2%]` (and clamps safely to `0` when `grade_cap == 0`); Tier 0 caps `grade_cap == 2` and crits reach at most `3`; `L=0 + 350 XP` ends at `L=2, xp=50` and `L=9` clamps `xp=0`; repeated fixed-seed runs yield byte-identical artifacts
  - Edge cases: Crit on `grade_pre_crit == 4` clamps cleanly at `4` (never `5`)

- **AC-2**: F4 `>= 25%` affix bias, elementless/Wind/`exclude_roles`, tie-break, and variant convergence
  - Given: Tier 0 Metal (`tinh_thiet`), Tier 1 Beast (`yeu_dan`), Tier 0 splash (`11 × tinh_thiet` + `1 × han_ngoc`), 50/50 Metal/Fire tie, Thunder-root (`>=25%` Fire & Metal), innate Wind (`phong`) with 100% `tinh_thiet`, and `nhan` ring with Metal ore
  - When: Computing F4 affix weight tables and resolved artifact elements
  - Then: Metal sword triples `liet`/`thiet_bich`/`nguyen_to` (`60`/`30`/`45`); beast sword sets `element=""`, excludes `nguyen_to`, triples `ho_than`/`liet`/`kien` (`36`/`60`/`60`); `17.5%` Water splash adds `0` Water bias; headless 50/50 tie selects `kim`; Thunder convergence sets `loi`; Wind convergence sets `phong` with `nguyen_to` weight `15` (`1.0×`); ring keeps `liet == 0` and `kien == 0`
  - Edge cases: Chaos (`hon_don`) `20%/20%/60%` blend qualifies for Chaos convergence while activating only the `60%` individual element row and `100%` constituent sum for `nguyen_to`

- **AC-3**: `artifact_blueprint` rarity, 0-season `learn_blueprint`, `blueprint_min_tier`, `is_unique` refusal, and Bind-on-Forge Named Forging
  - Given: Grade 1/2/3 `artifact_blueprint` items, `"blade-whetted-ring"` blueprint (`base="nhan"`, G1), a Grade-3 blueprint, a `unique: true` template, a grade-4 template, and a removed-template blueprint
  - When: Checking `ItemRarity.of`, invoking `learn_blueprint` under `event_waiting` vs. `season_time_used=0.75` vs. duplicate vs. removed template, and invoking `named_forge` at valid and invalid tiers
  - Then: `ItemRarity.of` returns `3/4/5`; `learn_blueprint` refuses under `event_waiting`, succeeds in `0` seasons at `season_time_used=0.75` adding to `known_blueprints` + `CodexStore`, refuses duplicate without consuming it, and degrades removed template to `value=1` + refused learn; Grade-3 blueprint refuses at Tier 0/1; unique/grade-4/non-`"craft"` refuse; Tier 1 `"blade-whetted-ring"` charges `211` LT (`fc=0`) and spawns `bound: true`, `maker_id = c.id`
  - Edge cases: `named_forge` consumes strictly `1` RNG draw (`khi_van` crit never rolls)

- **AC-4**: Decoupled `rarity >= 1` catalyst acceptance without padding `V_struct`, `ρ`, `avg_rarity`, or Formula I `origin_market`
  - Given: Tier 4 (`min_rarity=4`) Thunder (`loi`) blueprint with `V_struct` met by R4 `loi_kich_moc` (`origin_market="mkt_a"`)
  - When: Validating with R2 Water `han_ngoc` vs. R1 Metal `tinh_thiet` (`origin_market="mkt_cat"`) vs. R2 Fire `xich_dong`
  - Then: Water catalyst is refused; R1 Metal or R2 Fire catalyst is accepted; `V_struct`, `ρ`, `avg_rarity`, and Formula I `origin_market` (`"mkt_a"`) exclude the catalyst completely; preview draws `0` RNG values
  - Edge cases: Submitting the same R1 catalyst in Custom Forging is refused (`V_cat = 0`)

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/crafting/refining_grade_affix_blueprints_test.gd` — must exist and pass

**Status**: [x] Verified (2026-11-30, Godot 4.7.1 GdUnit4)
- `res://tests/unit/crafting`: 74/74 test cases (10/10 suites; `refining_grade_affix_blueprints_test.gd` 4/4 in 57ms), 0 errors, 0 failures, 0 orphans
- `res://tests/unit/items`, `res://tests/unit/character`, `res://tests/unit/meta`, `res://tests/unit/codex`, `res://tests/unit/economy/market_shop_test.gd`, `res://tests/unit/economy/market_stock_test.gd`: 236/236 test cases (25/25 suites), 0 errors, 0 failures, 0 orphans

---

## Dependencies

- Depends on: `production/epics/m1-artifact-refining/story-001-refining-data-schema-and-furnace-config.md`, `production/epics/m1-artifact-refining/story-002-success-fuel-furnace-and-knapsack.md`
- Unlocks: `production/epics/m1-artifact-refining/story-004-tier-raising-commissions-and-tempering.md`, `production/epics/m1-artifact-refining/story-006-session-economy-and-save-integration.md`
