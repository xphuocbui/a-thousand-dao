# Story 002: Continent-11 Supply, Market Companion Hooks & Cave Abode Beast Pen

> **Epic**: Spirit Beasts & Spirit Insects (Linh Thú & Linh Trùng)
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-11-30

## Context

**GDD**: `design/gdd/spirit-beasts.md` (Rules 4, 6, 8; `AC-SB-12`, `AC-SB-16`, `AC-SB-24b`)
**Requirement**: `TR-config-001`, `TR-world-004`, `TR-sim-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0012: Data-Driven Config & Worker Snapshot Contract`, `ADR-0014: World Scale, Tick Order & Simulation Budget`, `ADR-0002: Random Streams`
**ADR Decision Summary**: Production, province staple cover, market restock, item factories, and Cave Abode works read exclusively from frozen `GameData` (`ADR-0012`), execute deterministically within the canonical `S1–S11` tick order and callee budgets (`ADR-0014`), and draw strictly from passed RNG streams (`ADR-0002`).
**ADR Version**: `ADR-0012`: `2026-11-29`; `ADR-0014`: `2026-11-29`; `ADR-0002`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `MapProduction`, `Provinces`, `Market`, `ItemFactory`, `ItemRarity`, `MapWorks`, and `CaveAbode` are plain `RefCounted` GDScript operating on frozen `GameData` and live `WorldDB` dictionaries (`LOW` risk); `ADR-0014` carries `MEDIUM` risk for maintaining `S6` (`<= 20 ms` mean / `<= 50 ms` p95) and `Provinces.season` (`<= 5 ms`) budgets across 5,000+ cultivators, 705 provinces, and 1,494 places.

**Control Manifest Rules (this layer)**:
- Required: Keep `S6` (`MapProduction` → `Provinces.season` → `CaveAbode` → `BeastKeeper` → `MapChange`) and `S7` (`WorldEconomy` → `WorldMoney`) in canonical order; book player Cave Abode `beast_pen` build/raise/upkeep via `MoneyLedger.player_pay(db, c, "", cost, "burn_craft")` (Formula H `|gap| == 0`) and Sect Beast Hall purchases via `MoneyLedger.player_pay(db, c, "sect:" + sect_id, price, "sect_beast_hall")`; read all config through frozen `GameData`.
- Forbidden: Never reorder economy before `Provinces.season`, never scan `all("people")` or `find("items")` linearly inside seasonal passes, never use global RNG, and never allow `breakthrough_main_herbs(gd)` onto raw market shelves.
- Guardrail: `S6` Map/Provinces/Abode/Beasts `<= 20 ms` mean / `<= 50 ms` p95 (`Provinces.season` `<= 5 ms`); `S7` Economy/Market `<= 8 ms` mean.

---

## Acceptance Criteria

*From GDD `design/gdd/spirit-beasts.md` (`AC-SB-24b`, `AC-SB-12`, `AC-SB-16`):*

- [x] **Continent-11 `site_split`, Primary-Hub Shelf Floor & `Provinces._staple_cover()` Band-1 Guard (`AC-SB-24b`)**: `MapProduction.kind_split()` reads `map_resources.json` `site_split` (splitting `hot_spring`, `lava_vent`, and Earth `mine` values across listed goods by `ω^(rarity - 1)` using largest remainder with exact sum preserved) so all 5 new R3–R4 materials (`yeu_dan_kim`, `yeu_hon_tinh` [`unit_value = 180`], `huyen_bang_tinh`, `thien_hoa_tinh`, `hau_tho_tinh`) achieve strictly positive Season-0 Continent-11 production; `Market` resolves `m.primary_market_place_id` (`hub_place_id` if `hub.market == true`, else highest-`w_place` `place.market == true` settlement in `m.id`, tie-broken by shortest Euclidean distance to `m.hub_tile` then `place_id` ascending) and in `Market.restock_raw()` (sequenced strictly after `breakthrough_main_herbs(gd)` filtering) sets `units = maxi(1, units)` whenever `pool[g] >= unit_value` on `primary_market_place_id`, guaranteeing `units >= 1` shelf visibility for all 5 materials with zero breakthrough main herbs shelved; and `Provinces._staple_cover()` averages strictly `str(k) in ["herb1", "beast1"]` so `"beast2"` scarcity (`cover == 0.0`) never lowers staple cover or triggers false mortal famines.
- [x] **Companion Item Schemas, `ItemRarity.of()`, Market Stage-2B & Sect Beast Hall (`AC-SB-16`)**: `ItemFactory` constructs non-stacking `beast_egg` (`{id, kind: "beast_egg", template, family_id, species, element, realm_index, rarity, value, tags, bound, reserved}`) and `insect_brood` (`{id, kind: "insect_brood", template, species_id, element, tier, start_count, value, tags, bound, reserved}`) using `"value"` (`[120, 450, 2200, 12000, 45000]` / `[120, 500, 2600, 15000, 60000]`) so `ItemFactory.value_of()` returns real values (never `1`); `ItemRarity.of(gd, item)` returns `int(item.rarity)` for `beast_egg` and `int(item.tier) + 1` for `insect_brood`; Market Stage-1/Stage-2B evaluates `fit_raw > 0` and `g_eval > 0` for a matching-root NPC on `rarity = 3` (`realm_index = 1`) eggs and `T1` broods; and Sect Beast Hall (*Ngự Thú Đường*) sells 1 starter `T0` egg or brood per life per active sect (`standing >= 10`, `openness > 0 or c.sect_id == sect_id`, upfront purse check `c.linh_thach >= ceil(1.2 * value - 1e-9)`, cargo cap & Look-only lock checked) transferring exact `price` via `MoneyLedger.player_pay(db, c, "sect:" + sect_id, price, "sect_beast_hall")` while refusing non-members at `openness == 0` and refusing a 2nd purchase from the same sect in the same life.
- [x] **Cave Abode `beast_pen` Split Reads, `MapWorks.build()` & Dormancy Protection (`AC-SB-12`)**: `MapWorks.build()` honors `material_elements` OR `material_resource_kinds` (`resource_kind == "beast"`) at template `rarity >= 2` while excluding `linh_thach_khoang`, `bound`, and `reserved`; `CaveAbode.lines()` prints `beast_pen` growth/taming/feed-discount/colony-slot/dormancy lines; `beast_pen` build/raise/upkeep routes via `MoneyLedger.player_pay(db, c, "", cost, "burn_craft")` (`ΔM == 0`, `|gap| < 1e-6`); `BeastKeeper.pen_eff_here()` and `has_active_pen()` pre-guard `not CaveAbode.home_rec(qi, c.id).is_empty()` (preserving `CaveAbode.eff_level()`'s legacy `:119–125` fallback); at home an active Level-3 pen yields `pen_eff_here == 3, has_active_pen == true`; away from home (even with Cap `#14`) `pen_eff_here == 0` while `has_active_pen == true` preserves both `+1` colony slot and `0` dormancy decay past 8 seasons; and when `Dormant`, `left == true`, or `home_rec` is empty, both return `0`/`false`.
- [x] **Simulation Tick Budget Preservation**: Extending `MapProduction.kind_split()`, `Provinces._staple_cover()`, and `Market.restock_raw()` keeps `Provinces.season()` `<= 5 ms` and `S6` total `<= 20 ms` mean / `<= 50 ms` p95 at 5,000+ cultivators (`TR-world-004`).

---

## Implementation Notes

*Derived from `ADR-0012`, `ADR-0014`, and `ADR-0002` Implementation Guidelines:*

- In `src/gameplay/world/map_production.gd`, extend `kind_split()` to read `map_resources.json` `site_split` for `"special"` and `"ore"` sites in addition to `"beast"` sites, preserving exact integer/float conservation via largest remainder.
- In `src/gameplay/world/provinces.gd:326–330`, replace prefix checks `str(k).begins_with("herb") or str(k).begins_with("beast")` with exact membership `str(k) in ["herb1", "beast1"]` so opening `"beast2"` (`yeu_dan_kim`, `yeu_hon_tinh`) never pollutes mortal food cover.
- In `src/gameplay/economy/market.gd`, compute `primary_market_place_id` deterministically during market build/restock and apply the `units = maxi(1, units)` floor strictly after `breakthrough_main_herbs(gd)` filtering.
- In `src/gameplay/world/cave_abode.gd`, do NOT break `CaveAbode.eff_level()`'s existing empty-record fallback for non-abode callers; instead guard `CaveAbode.home_rec(qi, c.id)` inside `BeastKeeper`'s `pen_eff_here()` and `has_active_pen()` helpers.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001: Authoring the JSON schemas in `assets/data/`.
- Story 003: Spirit Beast taming, hatching, advancement, Natal binding, and mount speed.
- Story 004: Step 13b player companion tick and `WorldTicker` S6 `BeastKeeper.npc_season()`.
- Story 005: Spirit Insect colony breeding, `diet_credit`, dormancy decay counter, and Devouring Evolution.
- Story 009: `SectWindow` and `AbodeScreen` UI rendering for Sect Beast Hall and `beast_pen`.

---

## Files

*Implemented and verified code and test files:*

- `src/gameplay/world/provinces.gd` (updated: band-1 staple guard in `_staple_cover()` and `yearly()`)
- `src/gameplay/economy/market.gd` (updated: `resolve_primary_market_place()`, `restock_raw()` breakthrough filter + primary-hub floor, carry-capacity helpers, `evaluate_companion_offer()` Stage-1/Stage-2B, Sect Beast Hall `sect_beast_hall_price`/`sect_beast_hall_offers`/`buy_sect_beast_hall`)
- `src/gameplay/items/item_factory.gd` (updated: `beast_egg()`, `insect_brood()`, `describe()` branches; existing `beast_egg_value()`/`insect_brood_value()` verified)
- `src/gameplay/world/map_works.gd` (updated: `material_resource_kinds` + `bound`/`reserved` filter + `MoneyLedger.player_pay(..., "burn_craft")` in `build()` and `upkeep()`)
- `src/gameplay/world/cave_abode.gd` (updated: `lines()` `beast_pen` formatter; `eff_level()` legacy fallback preserved)
- `src/gameplay/character/beast_keeper.gd` (updated: `PEN_WORK_ID`, `PEN_KEY`, `pen_eff_here()`, `has_active_pen()`, `colony_slots_pen_bonus()`, `dormancy_decay_protected()`)
- `src/gameplay/world/map_production.gd` (verified Wave 1 `site_split` + largest-remainder conservation on Continent-11)
- `src/gameplay/items/item_rarity.gd` (verified Wave 1 `beast_egg` & `insect_brood` arms)
- `tests/integration/beasts/supply_market_and_beast_pen_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Continent-11 production, primary-hub shelf visibility & `_staple_cover()` band-1 guard (`AC-SB-24b`)
  - Given: A live Continent-11 `WorldDB` (`world_continent.json`, `world_generation.json`, `map_resources.json`, `items_materials.json` v2)
  - When: Running Season-0 `MapProduction.season()`, `WorldEconomy.build()`, `Market.restock_raw()` on every market's `primary_market_place_id`, and `Provinces._staple_cover()`
  - Then: All 5 new R3–R4 materials have `> 0` Season-0 production and `>= 1` market with `pool[g] >= unit_value` shelving `units >= 1` on a `place.market == true` settlement; zero breakthrough main herbs appear on shelves; setting `"beast2"` cover to `0.0` while `"herb1"`/`"beast1"` are `1.5` leaves `_staple_cover() == 1.5`
  - Edge cases: Markets whose `hub_place_id` is a `great_seat` (`market == false`) deterministically select their top `w_place` `market == true` settlement (tie-break distance then `place_id` asc).
- **AC-2**: Companion item schemas, `ItemRarity.of()`, Market Stage-2B & Sect Beast Hall (`AC-SB-16`)
  - Given: A `rarity = 3` (`realm_index = 1`) `beast_egg` (`value = 2200`, `phong`), a `T1` `insect_brood` (`value = 500`, `kim`), a `T0` `rarity = 1` `beast_egg` (`value = 120`), a matching-root NPC (`realm_index = 2`, `ngu_thu = 2`, free slots, `0` `thiet_khai` colonies), and an active sect
  - When: Calling `ItemFactory.value_of()`, `ItemRarity.of()`, Market Stage-1/Stage-2B evaluation, and Sect Beast Hall purchase (`standing = 10`, `c.linh_thach = 144`)
  - Then: Values return `2200`/`500`/`120`, rarities return `3`/`2`/`1`, Stage-2B `fit_raw > 0` and `g_eval > 0`; purchase transfers `144` LT to `"sect:" + sect_id` (`cause: "sect_beast_hall"`); Embargoed (`openness == 0`) permits sect member `c.sect_id == sect_id` and refuses non-member; 2nd purchase in same life is refused; short purse (`143` LT) is refused with `0` deduction.
  - Edge cases: Look-only lock or full cargo refuses Sect Beast Hall purchase with `0` stones moved.
- **AC-3**: Cave Abode `beast_pen` build, split reads & dormancy protection (`AC-SB-12`)
  - Given: A player with a Cave Abode and Level-3 `beast_pen`
  - When: Building/raising via `MapWorks.build()` and evaluating `pen_eff_here()`, `has_active_pen()`, and `CaveAbode.lines()` at home, away from home (with Cap `#14`), dormant, `left == true`, and with empty `home_rec`
  - Then: `MapWorks.build()` accepts `moc` or `beast` (`rarity >= 2`) and rejects `linh_thach_khoang`/`bound`/`reserved`; stones burn via `MoneyLedger.player_pay(..., "burn_craft")` (`|gap| < 1e-6`); at home `(3, true)`, away `(0, true)`, dormant/left/empty `(0, false)`; `CaveAbode.lines()` includes `beast_pen` summary; `CaveAbode.eff_level()` retains legacy fallback when called directly without pre-guard.
  - Edge cases: Off-continent build deducts `c.linh_thach` directly without error.
- **AC-4**: `S6` and `Provinces.season()` budget guard
  - Given: A full Continent-11 world fixture with 705 provinces and 1,494 places
  - When: Timing `MapProduction.season()` and `Provinces.season()` over 10 consecutive ticks
  - Then: Mean `Provinces.season()` `<= 5 ms` and `MapProduction` + `Provinces` + `CaveAbode` stay within the `S6` `<= 20 ms` mean budget.
  - Edge cases: Verify zero `all("people")` full-table scans added to `MapProduction` or `Provinces`.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/beasts/supply_market_and_beast_pen_test.gd` — must exist and pass under GdUnit4

**Status**: [x] Verified under GdUnit4 (Godot 4.7.1, 2026-11-30) — **59/59 passed, 0 errors, 0 failures, 0 orphans** across 8 suites:
- `tests/integration/beasts/supply_market_and_beast_pen_test.gd`: **4/4 PASSED** (12.55 s; `Provinces.season()` mean = `3.172 ms <= 5.0 ms`, S6 mean = `9.184 ms <= 20.0 ms`)
- `tests/unit/beasts/companion_data_lint_test.gd`: **4/4 PASSED** (2.26 s)
- `tests/unit/world/map_production_test.gd`: **9/9 PASSED** (14.06 s)
- `tests/unit/world/map_works_test.gd`: **7/7 PASSED** (60.75 s)
- `tests/unit/world/provinces_test.gd`: **10/10 PASSED** (15.96 s)
- `tests/unit/economy/market_stock_test.gd`: **5/5 PASSED** (112 ms)
- `tests/unit/economy/market_shop_test.gd`: **8/8 PASSED** (11.85 s)
- `tests/unit/world/cave_abode_home_test.gd`: **12/12 PASSED** (56 ms)

---

## Dependencies

- Depends on: `production/epics/m1-spirit-beasts/story-001-companion-data-v2-and-supply-pipeline.md`
- Unlocks: `production/epics/m1-spirit-beasts/story-003-spirit-beast-lifecycle-contract-and-advancement.md`, `production/epics/m1-spirit-beasts/story-004-step-13b-world-ticker-and-npc-beast-upkeep.md`, `production/epics/m1-spirit-beasts/story-005-spirit-insect-colonies-care-and-devouring-evolution.md`, `production/epics/m1-spirit-beasts/story-008-game-session-actions-and-game-query-beasts.md`, `production/epics/m1-spirit-beasts/story-009-beasts-window-ui-picker-and-companion-touchpoints.md`
