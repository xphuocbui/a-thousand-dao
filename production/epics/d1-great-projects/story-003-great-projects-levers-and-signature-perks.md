# Story 003: Great Projects F4 Scaling, Multi-Project Aggregation & 10 Signature Landmark Perks

> **Epic**: Great Projects (Đại Công Trình — System #49)
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-02

## Context

**GDD**: `design/gdd/great-projects.md` (Core Rules 1, 2, 3, 6, 9; Interactions with Other Systems; Formula F4; Boundary & Feedback-Loop Audit; Edge Cases; `AC-GP-09`, `AC-GP-10`, `AC-GP-11`, `AC-GP-12`, `AC-GP-28`)
**UX Spec**: `design/ux/province-panel.md` (`Active Signature Landmark Perk Banner`, `Breakdown` steps), `design/ux/abode-screen.md` (`Tụ Linh Trận` Layer-1 yearly upkeep cut `Breakdown`)
**Requirement**: `TR-modifiers-001`, `TR-realms-001`, `TR-sim-001`, `TR-world-001`, `TR-world-004`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0008: Provinces as World Records and the Economy's Unit`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0014: World Scale, Tick Order, and Simulation Budget`, `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`
**ADR Decision Summary**: Implements Formula F4 (`L_eff`, `H_red`, `A_cap`, `D_miss`) and deterministic Rule 2 multi-project aggregation (`max` for region/sect perks, `min` multiplier for province/link mitigations, `sum` for additive province flows) inside `GreatProjects`, and wires all 10 projects' passive world levers and active Signature Landmark Perks into their respective host systems while strictly preserving every external system cap and anti-arbitrage boundary (`market.md` Rule 6 `0.84` universal buy floor, `artifact-refining.md` telescoping parity & `< 0.40` Unbound `fuel_cut`, `growth_skip_kinds: ["linh_thach"]`, `canh-gioi.md` `q_extras_ceiling_pp = 10 pp`, and `travel-map.md` `grade_realm_min`), returning structured `Breakdown` steps for UI inspection.
**ADR Version**: `ADR-0008`: `2026-11-29`; `ADR-0013`: `2026-11-29`; `ADR-0014`: `2026-12-02`; `ADR-0012`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Keep every host-system lookup sparse (`O(1)` or cached per-place/per-province/per-region/per-sect over `db.table("great_projects")`), never scanning all `1,494` places inside per-tile or per-market loops (`ADR-0014`). Zero new combat or character stat kinds are introduced (`great-projects.md` Rule 1); every hook feeds existing host formulas and preserves existing test suites when `"great_projects"` is empty.

**Control Manifest Rules (this layer)**:
- Required: Compute player-observable lever and perk values with structured `Breakdown` steps (`ADR-0013`) so Story 004/006 UI tooltips render directly from `Breakdown.to_dict().steps`; enforce `thuong_hoi_quan` `bm_eff` strictly BEFORE `market.md` Rule 6 `0.84` universal buy floor (`P_buy_floor_universal`) across `f_buy_mod = 0.56` and `#30` `haggle_prices`; enforce `dan_lo` Unbound Custom Forging strictly inside `fuel_cut_asym = 0.40` and bound/Mode-A `fuel_mult_gp >= 0.70` (combined `< 58%` off, telescoping parity preserved); enforce `growth_skip_kinds: ["linh_thach"]` on `linh_mach_cu` reserve drain; enforce `q_extras_ceiling_pp = 10 pp` on `tinh_that` breakthrough bonus; enforce `grade_realm_min` on `tinh_that` `max_grade` lift; enforce `sects.md` F8 `def` baseline (`1.20` seat region / `1.00` non-seat border region, `max` per region).
- Forbidden: Never introduce a new combat or character stat kind; never route `linh_dien` private field aging through logarithmic `hgp` (must multiply `Δage` directly by `1 + A_cap < ×1.10`); never sum region/sect-scoped perks across multiple monuments (`max` only) or multiply province/link `H_red` across two monuments (`min` multiplier only); never buff `linh_thach` spirit-stone mine output or reserve drain; never add `StatSheet.build()` calls inside `WorldTicker.tick()` loops (`ADR-0014`).
- Guardrail: All host-system queries with empty or populated `"great_projects"` add `< 0.5 ms` to `Provinces.season` / `WorldEconomy.season` / `Market`, holding total S6 Great Projects `<= 2.0 ms` mean.

---

## Acceptance Criteria

*From GDD `design/gdd/great-projects.md` (Core Rules 1–3, 9; Formula F4; Boundary Audit; Edge Cases; `AC-GP-09`, `10`, `11`, `12`, `28`):*

- [x] **Formula F4 Canonical Scaling & Neutral / Extreme Bounds (`TR-modifiers-001`, `AC-GP-09`)**: `GreatProjects` implements `L_eff(k, s, R)`, `H_red(x, c)`, `A_cap(R, M_asym, c_a)`, and `D_miss(p, c_m, x)` returning neutral `0` / `1.0` / `p` whenever `effective_stage == 0` (`"unbuilt"` or `"unpaid"`) and using `stage - 1` (`R = 0`) when `"damaged"`; verified across all 10 kinds at `s = 0`, `s = N_k (R = 0)`, `R = 1`, `R = 5`, and `R = 20`: every `H_red ∈ (0, 1]`, every `D_miss ∈ [0, 1]`, every `A_cap ∈ [0, M_asym)`, `tu_linh_dai_tran` city `settled_density_cap < 2.10`, `linh_dien` direct `Δage · (1 + A_cap) < ×1.10`, `tinh_that` `q_extras < 3.0 pp`, and `dan_lo` seat `p_brew`/`p_forge ∈ [0.05, 0.95]`.
- [x] **All 10 Projects' Passive World Levers & Active Signature Landmark Perks Wired (`TR-realms-001`, `TR-world-001`, `AC-GP-09`, `11`, `12`)**:
  - `tu_linh_dai_tran`: `LandQi`/`MapWorks` `ΔD2u` & `settled_density_cap` lift; `Formations`/`CaveAbode` yearly Layer-1 `Tụ Linh Trận` upkeep cut (`× 1/(1 + 0.20(1+R))`, `min 1` LT, gated by F5).
  - `linh_mach_cu`: `LandQi`/`MapWorks` `ΔD2p` + `Δs_2`; `HerbFit` `fit'`; `MapProduction` excess reserve drain cut strictly excluding `linh_thach` (`AC-GP-11`: ore drain `×0.40` at `R = 5`, `linh_thach` unchanged `×1.00`).
  - `linh_dien`: `Provinces` `out[gp, herb]`, `cap_b`, blight softening; `HerbField` direct `Δage · (1 + A_cap)` (gated by F5).
  - `thien_the`: `Provinces` `infra[gp]`; `Travel` mountain/karst/highland/gorge `c_t`, province hazard `h[d_t]`, leftover-season arrival `η_eff`.
  - `thuong_hoi_quan`: `Provinces` `infra[gp]`; `WorldEconomy`/`Market` Trade equiv, `Dp_eff = Dp · (1 + 0.35(1+R))` slippage depth, and `bm_eff` VIP Broker pass (gated by F5).
  - `hai_de`: `Provinces` `infra[gp]`; `Travel` coastal/river port speed & storm hazard; `WorldEconomy` water/port market link `τ` cut (`min` multiplier across endpoints).
  - `ho_thanh_dai_tran`: `Provinces` raid/tide shock softening; `WorldEconomy` `safe_v`; `SectPolitics` F8 `def` lift (`1.20 → <1.28` seat region; `1.00 → <1.08` non-seat region); F6 setback mitigation.
  - `tang_kinh_cac`: `BuildGenerator`/`SectEconomy` intake tier roll + Institutions stock/board equiv; `CongPhap` Study Hall mastery multiplier `< ×1.25` (gated by F5); `Market` `+1` (Stage 3) / `+2` (`R >= 4`, hard-capped `+2`) Archive manual/blueprint shelf slots.
  - `dan_lo`: `CraftEconomy.ps_at` regional hall equiv; `Alchemy` & `Refinery` seat divider points, bounded kiln `fuel_mult_gp`, Unbound `fuel_cut_raw`, `grade_heat`, and Alchemy `ρ` (gated by F5).
  - `tinh_that`: `MapChange` `ΔD_scar` cut; `Travel`/`CaveAbode` `max_grade` lift (`+1`/`+2`, cap `5`, honoring `grade_realm_min`); `CultivationRules` Breakthrough Pavilion `+q_extras` inside `10 pp` ceiling & `failure_tam_ma_gain`/qi-deviation divider (`AC-GP-12`: `9.5 + 1.0 → 10.0 pp` clamp printed in breakdown, backlash `×0.80` at `R = 0`).
- [x] **Zero-Arbitrage Guarantees (`thuong_hoi_quan` & `dan_lo`) (`AC-GP-10`)**: At `R = 0`, `R = 3`, and `R = 20` with `f_buy_mod = 0.56`, `#30` `haggle_prices` (`×0.90` buy / `×1.05` sell), and all settlement margin pairs `mg_buy`/`mg_sell`, `thuong_hoi_quan`'s `bm_eff` routes strictly BEFORE `market.md` Rule 6 `P_buy_floor_universal` (`0.84` floor) so effective buy factor stays `>= 0.84 * mg_buy` (`> 0.792 * mg_sell`, ratio `<= 0.9429 < 1.0`, zero same-place or cross-settlement arbitrage); at `R = 20`, `dan_lo` Unbound Custom Forging `fuel_cut` remains `< 0.40`, while bound/Mode-A `fuel_mult_gp * (1 - fuel_cut)` stays `> 0.42` (`< 58%` off) with exact telescoping parity (`T2 Named + T2→T3 + T3→T4 == Direct T4 Named`).
- [x] **Deterministic Multi-Project Aggregation (`AC-GP-28`)**: Region-scoped perks (`ho_thanh_dai_tran` F8 `def`, `dan_lo` `CraftEconomy.ps_at`) and sect-scoped perks (`tang_kinh_cac` intake tier roll & Institutions equiv) take `max` across intact active monuments (never summed); market-link `hai_de` `τ` and province multiplicative mitigations (`ho_thanh_dai_tran` shock/setback, `linh_mach_cu` reserve drain, `linh_dien` blight, `thien_the` hazard) take `min` multiplier; additive province flows (`linh_dien` `out`/`cap_b`, `infra[gp]`, `ho_thanh_dai_tran` Military `safe_v` equiv) sum across distinct places in the province.

---

## Implementation Notes

*Measured baseline across 19 host files (`22,279` non-blank lines / `5,227` branch lines — keep each host file edit minimal and surgical, delegating math & aggregation to `GreatProjects`):*

- **Centralized Read Helpers on `GreatProjects`:** Implement all F4 math, Rule 2 aggregation, and `Breakdown` step builders inside `src/gameplay/world/great_projects.gd` (e.g., `place_density_bonus(gd, db, place)`, `settled_cap_lift(gd, db, place)`, `layer1_array_upkeep_mult(gd, db, player, place)`, `herb_fit_apply(gd, db, place, fit)`, `reserve_drain_mult(gd, db, province, site_kind)`, `province_herb_out_and_cap(gd, db, province)`, `private_field_age_mult(gd, db, player, place)`, `province_infra_bonus(gd, db, province)`, `travel_terrain_mult(...)`, `travel_hazard_mult(...)`, `travel_arrival_eta_mult(...)`, `port_route_mult(...)`, `water_link_tau_mult(...)`, `market_vip_terms(gd, db, player, place)`, `region_defense_bonus(gd, db, region_id, is_seat)`, `sect_scripture_bonus(gd, db, sect_id)`, `study_mastery_mult(gd, db, player, place)`, `archive_extra_slots(gd, db, place)`, `region_craft_ps_equiv(gd, db, region_id)`, `seat_craft_bonus(gd, db, player, place, is_unbound)`, `scar_mult(gd, db, place)`, `max_grade_lift(gd, db, place)`, `breakthrough_pavilion_bonus(gd, db, player, place)`). Each host script adds a 3–10 line call site!
- **Exact File Mapping (verified in repo):**
  - Artifact Refining lives in `src/gameplay/crafting/refinery.gd` (`2,834` nb / `515` br); Alchemy in `src/gameplay/crafting/alchemy.gd` (`257` nb / `61` br).
  - Spirit Herbs private fields live in `src/gameplay/crafting/herb_field.gd` (`213` nb / `56` br); herb fit lives in `src/gameplay/world/herb_fit.gd` (`152` nb / `38` br).
  - Layer-1 `Tụ Linh Trận` yearly upkeep lives in `src/gameplay/crafting/formations.gd` (`172` nb / `43` br) and `src/gameplay/world/cave_abode.gd` (`850` nb / `202` br).
  - `market.gd` L1462–1515 owns `bm_fin` & `f_buy_floor = 0.56`; ensure `bm_eff` replaces `sh.bm_fin` **before** `max(0.84, ...)` universal buy floor clamp.
  - `sect_politics.gd` L1401 (`_defends_seat`) owns F8 `def` (`1.20` seat / `1.00` non-seat).
- **F5 Access Integration on Active Perks:** Per-use perks (`dan_lo`, `tinh_that`) call `GreatProjects.access_check()` on preview and charge via `MoneyLedger.player_pay(..., "sect:" + holder_id, fee, "great_project_fee")` on commit; per-season/yearly perks (`thuong_hoi_quan`, `tang_kinh_cac`, `linh_dien`, `tu_linh_dai_tran`) check the player's active toggle/pass status (auto-pausing cleanly with zero debt if invalid).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 004: `GameQuery` UI DTOs, `.po` localization keys, and `audio_config.json` cues.
- Stories 005–006: Rendering lever/perk `Breakdown`s in `ProvinceWindow`, `AbodeScreen`, `MapView`, and `MapScreen`.
- Story 007: 400-season multi-seed `world_sim` balance & performance gate.

---

## Files

*Expected code and test files:*

- `src/gameplay/world/great_projects.gd` (modify — F4 formulas, deterministic Rule 2 multi-project aggregation, structured `Breakdown` helpers for all 10 kinds)
- `src/gameplay/world/land_qi.gd` & `src/gameplay/world/map_works.gd` (modify — `tu_linh_dai_tran` `ΔD2u` + `settled_density_cap` lift; `linh_mach_cu` `ΔD2p` + `Δs_2`)
- `src/gameplay/crafting/formations.gd` & `src/gameplay/world/cave_abode.gd` (modify — `tu_linh_dai_tran` yearly Layer-1 `Tụ Linh Trận` upkeep cut; `tinh_that` `max_grade` lift honoring `grade_realm_min`)
- `src/gameplay/world/herb_fit.gd` & `src/gameplay/world/map_production.gd` (modify — `linh_mach_cu` `fit'` & non-`linh_thach` reserve drain cut)
- `src/gameplay/world/provinces.gd` (modify — `linh_dien` `out[gp, herb]` + `cap_b` + blight; `thien_the`/`thuong_hoi_quan`/`hai_de` `infra[gp]`; `ho_thanh_dai_tran` shock softening)
- `src/gameplay/crafting/herb_field.gd` (modify — `linh_dien` direct `Δage · (1 + A_cap)`)
- `src/gameplay/world/travel.gd` (modify — `thien_the` mountain/karst/highland/gorge `c_t`, `h[d_t]`, arrival `η_eff`; `hai_de` coastal/river port speed & hazard)
- `src/gameplay/economy/world_economy.gd` & `src/gameplay/economy/market.gd` (modify — `thuong_hoi_quan` Trade equiv, `Dp_eff`, `bm_eff` strictly before `0.84` floor; `hai_de` water/port link `τ`; `ho_thanh_dai_tran` `safe_v`; `tang_kinh_cac` `+1/+2` Archive shelf slots)
- `src/gameplay/sects/sect_politics.gd`, `src/gameplay/sects/sect_economy.gd`, `src/gameplay/build/build_generator.gd` (modify — `ho_thanh_dai_tran` F8 `def` `1.20`/`1.00`; `tang_kinh_cac` intake tier roll + Institutions stock/board equiv)
- `src/gameplay/economy/craft_economy.gd`, `src/gameplay/crafting/alchemy.gd`, `src/gameplay/crafting/refinery.gd` (modify — `dan_lo` regional `ps_at`, seat dividers `[0.05, 0.95]`, kiln fuel bounds & telescoping parity, Unbound `< 0.40`, `grade_heat`, `ρ`)
- `src/gameplay/world/map_change.gd`, `src/gameplay/cultivation/cultivation_rules.gd`, `src/gameplay/cultivation/cong_phap.gd` (modify — `tinh_that` `ΔD_scar`, `q_extras` inside `10 pp` & backlash cut; `tang_kinh_cac` mastery speed)
- `tests/unit/world/great_projects_perks_and_bounds_test.gd` (new — full integration & anti-arbitrage suite covering `AC-GP-09..12`, `28`)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: All 10 projects F4 bounds & host-system integration (`AC-GP-09`, `AC-GP-11`, `AC-GP-12`)
  - Setup: Evaluate every one of the 10 projects at `s = 0`, `s = N_k (R = 0)`, `R = 1`, `R = 5`, `R = 20` through the real host system call sites (`LandQi`, `Formations`, `HerbFit`, `MapProduction`, `Provinces`, `HerbField`, `Travel`, `WorldEconomy`, `Market`, `SectPolitics`, `BuildGenerator`, `CongPhap`, `CraftEconomy`, `Alchemy`, `Refinery`, `MapChange`, `CultivationRules`).
  - Verify: Every bound holds (`H_red ∈ (0, 1]`, `D_miss ∈ [0, 1]`, `A_cap < M_asym`), `linh_mach_cu` `R = 5` cuts ore drain to `×0.40` while leaving `linh_thach` at `×1.00`, `linh_dien` multiplies `Δage` directly (`< ×1.10`), and `tinh_that` `R = 0` clamps `9.5 + 1.0 → 10.0 pp` with `×0.80` backlash.
  - Pass condition: All 10 host integrations produce exact expected values and structured `Breakdown` steps.
- **AC-2**: `thuong_hoi_quan` & `dan_lo` zero-arbitrage & telescoping parity (`AC-GP-10`)
  - Setup: Grid-test `thuong_hoi_quan` at `R ∈ {0, 3, 20}` with `f_buy_mod = 0.56`, `#30` `haggle_prices`, and all `(mg_buy, mg_sell)` pairs (`city`, `town/market`, `village`); test `dan_lo` at `R = 20` on Unbound Custom Forging and `T2 Named + T2→T3 + T3→T4` vs `Direct T4 Named`.
  - Verify: Max sell/buy ratio `<= 0.9429 < 1.0` everywhere (`buy_factor_eff >= 0.84`), Unbound `fuel_cut < 0.40`, bound/Mode-A fuel `> 0.42×`, and exact telescoping parity holds.
  - Pass condition: Zero arbitrage loopholes across the entire parameter grid.
- **AC-3**: Deterministic multi-project aggregation & F8 `def` seat vs non-seat baseline (`AC-GP-28`)
  - Setup: Place two completed `ho_thanh_dai_tran` (`R = 0`, `R = 2`) in one region (tested as seat region and non-seat border region), two completed `tang_kinh_cac` in one sect, and two completed `hai_de` on opposite endpoints of one water market link.
  - Verify: F8 `def` equals `1.248` (seat) / `1.048` (non-seat) via `max`, sect intake/Institutions take `max`, and water-link `τ` takes `min` multiplier across endpoints.
  - Pass condition: Zero unintended additive/multiplicative stacking across multi-monument fixtures.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Automated GdUnit4 required integration suite: `python -I tools/run-tests-balanced.py tests/unit/world/great_projects_perks_and_bounds_test.gd tests/unit/economy/market_shop_test.gd tests/unit/crafting/refining_economy_invariants_test.gd tests/unit/cultivation/cultivation_rules_test.gd tests/unit/sects/sect_politics_test.gd --jobs 5` — **PASS: 64/64 cases across 5 units, exit code `0`, `0` failures, `0` orphans** (15.0s wall).
- Extended host & native-parity GdUnit4 regression (36 host/GP/native-parity suites + 5 build/session suites, including `great_projects_schema_and_save_test.gd`, `great_projects_sim_and_economy_test.gd`, `world_core_native_parity_test.gd`, `world_core_s2_parity_test.gd`, `provinces_test.gd`, `map_production_test.gd`, `travel_test.gd`, `herb_fit_test.gd`, `land_qi_test.gd`, `map_works_test.gd`, `map_change_test.gd`, `cave_abode_formulas_test.gd`, `formations_burn_test.gd`, `herb_field_harvest_test.gd`, `refining_*_test.gd`, `market_*_test.gd`, `world_economy_test.gd`, `craft_economy_test.gd`, `sect_*_test.gd`, `cong_phap_test.gd`, `build_generator_*_test.gd`, `breakthrough_flow_test.gd`, `game_session_flow_test.gd`, `save_load_hardening_test.gd`) — **PASS: 357/357 cases across 41 units, exit code `0`, `0` errors, `0` failures, `0` orphans**.
- GDScript parse/compile clean across all 24 modified source files and `tests/unit/world/great_projects_perks_and_bounds_test.gd`.

**Status**: [x] Done

---

## Dependencies

- Depends on: `production/epics/d1-great-projects/story-002-great-projects-sim-core-pool-economy-and-tick.md`
- Unlocks: `production/epics/d1-great-projects/story-004-great-projects-gamequery-l10n-and-audio-cues.md`
