# Story 003: Spirit Beast v2 Lifecycle, Blood-Soul Contract, Mounts & Advancement

> **Epic**: Spirit Beasts & Spirit Insects (Linh Thú & Linh Trùng)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: L
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/gdd/spirit-beasts.md` (Rules 2, 3, 5, 6, 7, 11; Formulas F1–F4; `AC-SB-01`, `AC-SB-02`, `AC-SB-04`, `AC-SB-05`, `AC-SB-06`, `AC-SB-11b`, `AC-SB-16`, `AC-SB-18`, `AC-SB-23`)
**Requirement**: `TR-sim-001`, `TR-modifiers-001`, `TR-stats-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0002: Random Streams`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`
**ADR Decision Summary**: Taming and Beast Advancement draw strictly from keyed deterministic RNG streams (`RngUtils.stable_hash("<game_seed>:<domain>:...")`, zero global RNG, `ADR-0002`); all companion stat modifiers (`beast_slots`, `taming_chance`, `companion_health_pct`, Cap `#17` `bonus_slots: -1`, and non-stacking `mount` `travel_speed_pct`) route through ephemeral `StatSheet.build()` (`ADR-0013`) reading frozen `GameData` (`ADR-0012`).
**ADR Version**: `ADR-0002`: `2026-11-29`; `ADR-0013`: `2026-11-29`; `ADR-0012`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `BeastKeeper`, `StatSheet`, `Breakdown`, and `RngUtils` are pure `RefCounted` GDScript (`LOW` risk); `ADR-0012` adds `MEDIUM` risk for read-only frozen `GameData` container discipline (never mutating returned catalogue arrays/dicts in place).

**Control Manifest Rules (this layer)**:
- Required: Seed local `RandomNumberGenerator`s via `RngUtils.stable_hash` with string-embedded `game_seed`; compute every player-observable probability, slot cap, feed cost, and mount bonus through `Breakdown`; route Cap `#17` `"bonus_slots": -1.0` through `StatSheet._add_capability_mods()` and best loyal uninjured `"mount"` `travel_speed_pct` through `StatSheet.build()` Phase 8; pre-check `c.linh_thach >= cost` before `MoneyLedger.player_pay(db, c, "", cost, "craft_fuel")`.
- Forbidden: Never call global `randf()`/`randi()`/`Array.pick_random()`, never cache mutable `StatSheet` on `Character`, never hardcode realm counts (`5`) or lifespan arrays in GDScript, and never allow `MoneyLedger.player_pay()` silent partial clamps.
- Guardrail: `StatSheet.build()` remains `< 0.5 ms` per character; `BeastKeeper` single-action math (`tame_chance`, `advance_beast`, `bind_natal_beast`, `tend_beast`) executes in `< 1 ms` with zero full-world scans.

---

## Acceptance Criteria

*From GDD `design/gdd/spirit-beasts.md` (`AC-SB-01`, `AC-SB-02`, `AC-SB-04`, `AC-SB-05`, `AC-SB-06`, `AC-SB-11b`, `AC-SB-16`, `AC-SB-18`, `AC-SB-23`):*

- [x] **Beast Capacity, Wild Taming, `hatch_beast` & `craft:beasts` (`AC-SB-01`, `AC-SB-02`, `AC-SB-16`, `AC-SB-18`, `AC-SB-23`)**: `beast_slots_total` computes `max_beasts_base + floor(eff(than_hon)/40) + max(0, floor(beast_slots)) + (2 if has_cap16 else 0)` overridden to `min(1, ...)` for new acquisitions when `Spirit Garden` is active without deleting existing beasts; `tame_chance` applies op `D` (`taming_chance`) with a single linear negative penalty (`p_raw,tame = 0.38 ± 1e-4`, `tame_chance = 0.4833 ± 1e-4` for `eff(than_hon)=70, L=2, craft:beasts=true, taming_chance=20`; `p_final = 0.6321 ± 1e-4` for `p_raw,adv=0.70, pen_eff_here=3, taming_chance=-10`), refuses `beast.realm_index > owner.realm_index` with `0` draws, rolls on `"%d:beast_tame:%d:%s:%s" % [game_seed, season_index, str(fight_seed_or_event_id), beast_id]` (both integer `fight_seed` and String `event_id`), initializes `loyalty = 80, tu_vi = 0.0, active_in_combat = (not (has_cap17 and has_any_active_companion))`, awards `60.0` `ngu_thu` XP, and records to `Codex.BOOK_BEASTS`; `hatch_beast(egg_item_id)` refuses `egg.realm_index > owner.realm_index` or full slots in `0` seasons, otherwise spawns `stage = 0, loyalty = 85, hatched_this_season = true` with `60.0` XP; `has_craft_beasts` applies `+0.20` feed-discount raw share and `+5 pp` F2 odds strictly once across `beast_tamer`/`beast_bonded`/`wild_raised` while their `companion_health_pct` modifiers stack normally.
- [x] **Deterministic Beast Advancement (`AC-SB-04`)**: `advance_beast(beast_id, material_selection)` requires `stage == 3`, `injured_seasons == 0`, `target_r = r + 1 <= max_allowed_realm`, `< 1` existing living `+1` Spirit Beast when `target_r > owner.realm_index`, upfront `c.linh_thach >= beast_advance_fuel`, and `item.kind in ["material", "herb"]` meeting `V_core[target_r]` (`[—, 80, 240, 800, 2800]`) at `ItemRarity.of >= min_rarity[target_r]` with `>= 1` `resource_kind == "beast"` catalyst, canonical variant-element matching (`bang → thuy`, `loi → hoa|kim`, `am → tho|thuy`, `quang → hoa`, `phong → moc|kim`, `huyet → hoa|moc`, `hu_khong → thuy|kim`, `hon_don → any`, plus `beast.root.elements`), and `herb_credit = max(1, floor(base_value * min(1.0, E(age))))` while refusing `artifact`/`pill`/`linh_thach_khoang`/`bound`/`reserved`/planted/breakthrough herbs in `0` seasons; rolls on `"%d:beast_advance:%d:%s:%d" % [game_seed, season_index, beast_id, target_r]`; success sets `realm_index = target_r, stage = 0, tu_vi = 0.0, advance_insight_pp = 0.0` and awards `xp_per_advance[target_r]`; failure keeps `alive = true`, sets `injured_seasons = 2, injured_this_season = true`, and adds `+15 pp` `advance_insight_pp` capped at `45 pp`.
- [x] **Natal Blood-Soul Contract, Peaceful Unbinding Anti-Exploit, Severance & `tend_beast` (`AC-SB-05`, `AC-SB-11b`, `AC-SB-16`)**: `bind_natal_beast` refuses `loyalty < 70` or an already-occupied Natal slot, otherwise sets `is_natal = true` (loyalty floor `50`, `natal_bond_pct = 5.0 * sqrt(bond_years)` giving `20.0 ± 1e-4` at `16.0` years, unlocking `+1` realm advancement); `unbind_natal_beast` clears `is_natal = false, bond_years = 0`, applies exact `+5` Heart Demon via `CharacterRules.add_tam_ma` and `0` `tu_vi` loss, and still counts the living `+1` beast toward Rule 5's 1-living `+1` Spirit Beast cap (refusing `+1` `advance_beast` on any newly bound Natal Beast); Violent Release (`release_beast` on Natal) or Lethal Death clears `is_natal`, removes from `c.beasts`, applies exact `+15` Heart Demon and `-10%` strictly on current level/bottleneck `tu_vi` bar (never dropping a level or stage), whereas non-Natal `release_beast` incurs `0` Heart Demon and `0` `tu_vi` loss; `tend_beast` refuses when `injured_seasons == 0 AND loyalty >= 70` or purse `< tend_cost`, otherwise burns `tend_cost = max(1, ceil(0.50 * beast_feed_season - 1e-9))` via `MoneyLedger` `"craft_fuel"`, clears `injured_seasons = 0`, and adds `+15` loyalty (capped at `100`).
- [x] **Mount Travel Speed & `StatSheet` Phase 8 Integration (`AC-SB-06`)**: `StatSheet.build()` grants non-stacking `travel_speed_pct` (`+15/+25/+35/+45/+55%` by realm `0..4`) from the single highest living owned `"mount"` beast with `injured_seasons == 0 AND loyalty >= loyalty_min` (whether Active or Benched for combat), falling back cleanly to the next eligible mount when injured or disobedient; hatched juvenile `crane_raptor` (`stage >= 1`) and `wolf_hound`/`lynx_tiger`/`cattle_turtle` (`realm_index >= 1`) gain `"mount"` once on reaching maturity; `StatSheet._add_capability_mods()` adds `"bonus_slots": -1.0` when `c.has_capability(17)`; and `StatSheet.build()` remains `< 0.5 ms` per character.

---

## Implementation Notes

*Derived from `ADR-0002`, `ADR-0013`, and `ADR-0012` Implementation Guidelines:*

- Extend `src/gameplay/character/beast_keeper.gd` to read all v2 keys from `creatures_linh_thu.json` via `gd.file("creatures_linh_thu")`, retiring legacy v1 `feed_lt_by_realm` / `power_share` assumptions cleanly.
- Expose `Breakdown`-returning methods (`capacity_breakdown`, `tame_chance`, `advance_chance`, `feed_cost_breakdown`, `mount_bonus_breakdown`) so both `GameQuery` and `BeastsWindow` render structured `Breakdown.to_dict().steps` without recalculating formulas in UI.
- For `Elem_match` on variant elements, consult `assets/data/character_elements.json` constituent base elements (`max(variant_purity, constituent_base_purities...)`) via `LinhCan.purity()`.
- Keep `CharacterRules.add_tam_ma(c, gd, sheet, delta)` as the sole Heart Demon entry point so `tam_ma_resist_pct` applies uniformly.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 004: Step 13b seasonal feeding/aging/loyalty tick, `_yearly()` removal, and `WorldTicker` S6 `BeastKeeper.npc_season()`.
- Story 005: Spirit Insect colony slots, `B_swarm`, care modes, breeding, and Devouring Evolution.
- Story 006: Combat compilation (`FighterCompiler`), inline hooks, and post-fight F6 injury rolls.
- Story 007: Continue-mode `"succession"` holding window and save/load round-trip.

---

## Files

*Implemented code and test files:*

- `src/gameplay/character/beast_keeper.gd` (extended: v2 capacity/`Spirit Garden`, `has_craft_beasts`, Op `D` `tame_chance`/`try_tame` keyed RNG, `hatch_beast`, `advance_chance`/`advance_beast` + `herb_credit` + variant matching + material exclusions, Natal `bind_natal_beast`/`unbind_natal_beast`/`release_beast`/`on_beast_death`/`tend_beast`, F4 `feed_cut`/`feed_cost_breakdown`, juvenile mount maturation `sync_mount_maturation`/`apply_beast_tu_vi`, and `best_mount`/`mount_bonus_breakdown`; preserved `m1-sb-002` pen helpers)
- `src/gameplay/character/stat_sheet.gd` (extended: `_held_effects`/`has_held_effect()`, Capability `#17` `bonus_slots: -1.0` preserving `#13`, Phase 8 `_add_mount_mod()` non-stacking `travel_speed_pct`)
- `src/gameplay/character/character_rules.gd` (verified unchanged — `CharacterRules.add_tam_ma` & `than_thuc` already match contract)
- `src/gameplay/meta/codex.gd` (extended `BOOK_BEASTS` `_authored_catalogue` with 21 authored beasts + 8 `"family:<id>"` + 8 `"insect:<id>"`)
- `tests/unit/beasts/spirit_beast_lifecycle_test.gd` (new — 8 test cases covering AC-1..AC-4 and all edge cases)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Capacity, wild taming, `hatch_beast` & `craft:beasts` (`AC-SB-01`, `AC-SB-02`, `AC-SB-16`, `AC-SB-18`, `AC-SB-23`)
  - Given: FE cultivator (`eff(than_hon)=60`, `has_cap16=true`, `Spirit Garden=false`) for capacity; cultivator (`eff(than_hon)=70, L=2, has_craft_beasts=true, taming_chance=20`) for `try_tame`; `T0` and `T1` `beast_egg`s for a QR owner; cultivator holding both `beast_tamer` and `beast_bonded`
  - When: Computing `beast_slots_total`, running `try_tame` with injected roll `0.0`, running `hatch_beast`, and querying `has_craft_beasts` + `companion_health_pct`
  - Then: `beast_slots_total == 4` (drops to `1` under `Spirit Garden` without deleting 2 existing beasts); `p_raw,tame == 0.38 ± 1e-4`, `tame_chance == 0.4833 ± 1e-4`, tamed beast gets `loyalty == 80`, `xp == 60.0`; higher-realm wild beast refuses with `0` draws; `T0` egg hatches (`loyalty == 85, hatched_this_season == true`), `T1` egg refuses in `0` seasons; `companion_health_pct` sums both traits (`+15`) while `has_craft_beasts` applies once (`+0.20` feed raw, `+5 pp` odds).
  - Edge cases: `taming_chance = -10` with `pen_eff_here = 3` on `p_raw,adv = 0.70` produces `0.6321 ± 1e-4`; String `event_id` and integer `fight_seed` both format cleanly on `"%d:beast_tame:%d:%s:%s"`.
- **AC-2**: Deterministic Beast Advancement (`AC-SB-04`)
  - Given: Uninjured QR `phong` beast at `stage == 3` (`owner.realm_index = 1`) with `V_core >= 80` (`>= 1` beast catalyst + `moc`/`kim` item, `ItemRarity.of >= 2`) and `craft_fuel`
  - When: Running `advance_beast` with injected `u = 0.0` (success) and `u = 0.999` (4 consecutive failures)
  - Then: Success sets `realm_index == 1, stage == 0, advance_insight_pp == 0, xp += 80`; failures keep `alive == true`, set `injured_seasons == 2, injured_this_season == true`, and clamp `advance_insight_pp` at `15, 30, 45, 45`.
  - Edge cases: Injured beast, `artifact`/`pill`, `linh_thach_khoang`, `bound`/`reserved`, planted herb, or breakthrough main herb all refuse in `0` seasons with `0` items/stones spent; immature 10-yr `xich_huyet_dang` credits `22` (not `45`).
- **AC-3**: Natal Blood-Soul Contract, Peaceful Unbinding anti-exploit, Severance & `tend_beast` (`AC-SB-05`, `AC-SB-11b`, `AC-SB-16`)
  - Given: FE owner (`tam_ma_resist_pct = 0`) with owned beasts at `loyalty = 65` and `75`, plus an injured beast (`injured_seasons = 4, loyalty = 55, beast_feed_season = 10`)
  - When: Binding Natal, unbinding peacefully after `+1` CF advancement, binding a 2nd FE beast as Natal and attempting `+1` advancement, violently releasing a Natal beast, releasing a non-Natal beast, and calling `tend_beast`
  - Then: `loyalty = 65` refuses bind; `75` binds (`bond_years = 16.0 → natal_bond_pct == 20.0 ± 1e-4`); Peaceful Unbind gives `+5` Heart Demon and `0` `tu_vi` loss, and 2nd beast's `+1` `advance_beast` is refused while 1st living `+1` beast remains owned; Violent Release gives `+15` Heart Demon and `-10%` current bar `tu_vi` (never dropping level/stage); non-Natal release gives `0` penalty; `tend_beast` burns `5` LT (`craft_fuel`), sets `injured_seasons == 0, loyalty == 70`, and refuses once `injured_seasons == 0 AND loyalty >= 70`.
  - Edge cases: Binding a 2nd Natal beast while one is active is refused in `0` seasons.
- **AC-4**: Mount travel speed & `StatSheet` Phase 8 (`AC-SB-06`)
  - Given: Living QR horse (`"mount"`, `+15%`) and CF crane (`"mount"`, `+35%`) both Benched for combat, plus a Cap `#17` owner
  - When: Calling `StatSheet.build()` with crane healthy/loyal, then injured (`injured_seasons = 1`), then disobedient (`loyalty = 20`)
  - Then: `travel_speed_pct` adds `+35%` when healthy/loyal and falls back to `+15%` when crane is injured or disobedient; Cap `#17` yields `sheet.total("bonus_slots") == -1.0`; `StatSheet.build()` executes in `< 0.5 ms`.
  - Edge cases: Juvenile hatched `crane_raptor` lacks `"mount"` at `stage = 0` and gains `"mount"` once at `stage = 1`.

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/beasts/spirit_beast_lifecycle_test.gd` — must exist and pass under GdUnit4

**Status**: [x] Verified 2026-11-30 under Godot 4.7.1 GdUnit4 (`48/48` PASS, `0` errors, `0` failures, `0` orphans across 6 suites):
- `res://tests/unit/beasts/spirit_beast_lifecycle_test.gd`: **8/8 PASS** (397 ms; `StatSheet.build()` avg `< 0.5 ms`)
- `res://tests/unit/beasts/companion_data_lint_test.gd`: **4/4 PASS** (2.35 s)
- `res://tests/unit/character/linh_thu_test.gd`: **5/5 PASS**
- `res://tests/unit/character/character_stats_test.gd`: **21/21 PASS** (84 ms)
- `res://tests/unit/codex/codex_knowledge_test.gd`: **6/6 PASS** (7.32 s)
- `res://tests/integration/beasts/supply_market_and_beast_pen_test.gd`: **4/4 PASS** (8.65 s)

---

## Dependencies

- Depends on: `production/epics/m1-spirit-beasts/story-001-companion-data-v2-and-supply-pipeline.md`, `production/epics/m1-spirit-beasts/story-002-continent-supply-market-and-abode-beast-pen.md`
- Unlocks: `production/epics/m1-spirit-beasts/story-004-step-13b-world-ticker-and-npc-beast-upkeep.md`, `production/epics/m1-spirit-beasts/story-006-companion-combat-compilation-and-dual-engine-parity.md`, `production/epics/m1-spirit-beasts/story-007-succession-holding-death-release-and-save-roundtrip.md`, `production/epics/m1-spirit-beasts/story-008-game-session-actions-and-game-query-beasts.md`
