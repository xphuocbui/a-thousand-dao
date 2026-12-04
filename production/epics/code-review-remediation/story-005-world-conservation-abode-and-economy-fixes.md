# Story 005: World Stone Conservation, `CaveAbode`, `Formations` & Economy Fixes

> **Epic**: Code Review Remediation (`code-review-remediation`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: L (1.0 / 1.5 / 2.5 d)
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-04

## Context

**GDD**: `design/gdd/economy.md`, `design/gdd/market.md`, `design/gdd/cave-abode.md`, `design/gdd/formations.md`, `design/gdd/alchemy.md`, `design/gdd/herb-field.md`, `design/gdd/sects.md`, `design/gdd/interactions.md`, `design/gdd/living-world-tick.md`
**Requirement**: `TR-world-002`, `TR-world-003`, `TR-sim-001`, `TR-config-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0014: World Scale, Tick Order, and Simulation Budget`, `ADR-0008: Provinces as World Records and the Economy's Unit`, `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`, `ADR-0002: Random Streams`
**ADR Decision Summary**: Enforces strict spirit-stone conservation across `WorldDB` People Sim SoA dirty-purse buffers, `CaveAbode`, `WorldMoney`, and `MoneyLedger`; honors `ADR-0008` D4 uncapped standing arrays/works in `Formations` (`work_max = 0`); maintains 8-key `ItemFactory.stack_key` merging and `ItemFactory`-sourced Phù Bảo creation (`ADR-0012`); and keeps `S1–S11` single-threaded world tick deterministic and within budget.
**ADR Version**: `ADR-0014`: `2026-12-02`; `ADR-0008`: `2026-11-29`; `ADR-0012`: `2026-11-29`; `ADR-0002`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: In Godot 4.7.1 GDScript, `PackedByteArray` / `PackedFloat64Array` are **copy-on-write value types**. Writing `pdirty[sl] = 0` on a local alias detaches the local copy and never modifies `db._purse_dirty[sl]` unless written back (`db._purse_dirty = pdirty`) or updated via `WorldDB.sync_purse()` (`current-best-practices.md`).

**Control Manifest Rules (this layer)**:
- Required: Preserve exact spirit-stone conservation (`MoneyLedger.check()`) across `S6` `CaveAbode`, `S7` `WorldMoney`, and `MoneyLedger` transfers; use `WorldDB.get_record("people", pid)` / `db.sync_purse(pid)` whenever mutating `linh_thach` or People Sim SoA fields (`ADR-0014`); keep standing arrays uncapped by `max_level` (`ADR-0008` D4); route item creation and pricing through `ItemFactory` / `GameData` (`ADR-0012`); preserve canonical `S1–S11` tick order and `WORLD_SIM_FORCE_GDSCRIPT=1` native/GDScript parity.
- Forbidden: Never mutate `linh_thach` on a `peek_record("people", pid)` record without syncing/marking dirty purses (`ADR-0014`); never detach a `PackedByteArray` dirty-flag buffer without writing it back; never hardcode Phù Bảo prices/dicts bypassing `ItemFactory` (`ADR-0012`); never cap `Formations.add_mods()` at legacy `f.max_level` while billing uncapped upkeep (`ADR-0008` D4).
- Guardrail: `WorldTicker.tick()` stays `<= 150 ms` mean / `<= 250 ms` p99 (`S6_abode ~0.57 ms`, `S7_TOTAL <= 16 ms` M2); `MoneyLedger` world conservation drift remains `0.0` across multi-season ticks with dirty purses and abode burns.

---

## Acceptance Criteria

*From full-codebase code review (`lane3.md` §2.1, §5.2; `lane4.md` §1.1, §1.2, §1.3, §1.8, §2.1–2.6, §2.8, §5.3) and `ADR-0008` / `ADR-0012` / `ADR-0014`:*

- [x] **Spirit-Stone Conservation Fixed Across `CaveAbode`, `WorldMoney` & `MoneyLedger` (`ADR-0014`, `TR-world-003`)**: `CaveAbode.npc_season()` (`cave_abode.gd:589-592, 631-634, 772-775` — *concurrently in Story 006*) clears `db._purse_dirty` cleanly (no Godot 4 `PackedByteArray` COW write-loss) so abode upkeep/upgrade burns are never overwritten back to stale `_purse_buf` on `MoneyLedger.money_in_world()`, `db.sync_purse()`, or `db.flush_all_purses()`; `WorldMoney._heads_draw()` (`world_money.gd:1373-1385` and deferred path `L266-269` — *implemented*) uses `db.get_record("people", ...)` / `db.sync_purse()` before mutating `head["linh_thach"]`; `MoneyLedger.pay_out()` (`money_ledger.gd:110-128` — *implemented*) skips self-transfers (`from == to`) without destroying stones; and `MoneyLedger` batch NPC helpers (`pay_out_npcs`, `collect_in_npcs`, `burn_many_npcs` at `L155-215` — *implemented*) sync dirty purses before reading/writing `rec["linh_thach"]`.
- [x] **`Formations` Uncapped Stats & `Alchemy` 8-Key Stack Merge Fixed (`ADR-0008`, `TR-sim-001`)**: `Formations.add_mods()` (`formations.gd:213`) passes `0` (`_work_max()`) instead of `int(f.max_level) + extra` to `CaveAbode.eff_level()` so L6–L10 standing arrays grant full stats matching `_billed_level()`, and `build_cost()` (`L48`) / `pay_upkeep()` (`L164`) guard unknown formation IDs safely without crashing; `Alchemy.add_pills()` (`alchemy.gd:305-312`) enforces the full 8-key `ItemFactory.stack_key` merge predicate (`reserved`, `bound`, `origin_market`, `crafted_season`, `shelf_origin`, `auction_bought_s` alongside `kind`/`template`/`quality`), preventing merges into `reserved`/`bound` or stale-`crafted_season` stacks (`AC-QS-63`).
- [x] **Sect, `HerbField`, `InteractionRules` & `MarketAuctions` Correctness Restored (`ADR-0012`)**: `SectMembers.recruit_line(sect)` (`sect_members.gd:83-85`) reads live `sect.dials.recruitment` (fallback `c.default_dials.recruitment`) and `mission_reward()` (`L198-203`) guards empty `c.sect_id`; `SectEconomy` (`sect_economy.gd:300-305`) clamps negative `tr_bal` via `maxf(0.0, tr_bal)` so `upkeep_total` is never under-reported; `HerbField.is_seed_allowed_at_realm()` (`herb_field.gd:67-75`) honors `ItemFactory.is_basic_herb(t)` (matching `seed_catalog()`) and `grow()` (`L189-192`) caches `planted(c)` once before the loop; `InteractionRules._player_has_spare_item()` (`interaction_rules.gd:590-600`) excludes `bound`, `reserved`, and `consigned` items; and `MarketAuctions` Phù Bảo creation (`market_auctions.gd:3115-3133`) routes through `ItemFactory` / `crafting_talismans.json` with full canonical item fields instead of hardcoded `[0, 0, 1800, 9000, 40000]` prices.

---

## Implementation Notes

- **`CaveAbode.npc_season()` `PackedByteArray` COW Fix (`cave_abode.gd:589-592, 631-634, 772-775`):**
  - Root cause: `var pdirty: PackedByteArray = db._purse_dirty` creates a COW alias; writing `pdirty[sl] = 0` detaches the local buffer without clearing `db._purse_dirty[sl]`.
  - Fix in both the native (`L631-634`) and GDScript fallback (`L772-775`) branches: either call `db.sync_purse(pid)` directly before reading/mutating `p["linh_thach"]` (cleanest for encapsulation — check hot-path cost on tracked hermits, typically small count) OR write `db._purse_dirty = pdirty` back to `db` whenever `pdirty` was modified (matching `world_ticker.gd:1113` and `talent_place.gd:111`). Verify both native and `WORLD_SIM_FORCE_GDSCRIPT=1` paths stay bit-identical and `MoneyLedger.check()` holds after S6 + S7 + `flush_all_purses()`.
- **`WorldMoney._heads_draw()` & `MoneyLedger` (`world_money.gd`, `money_ledger.gd`):**
  - `world_money.gd:1373-1385` (and deferred path `L266-269`): replace `db.peek_record("people", leader_id)` with `db.get_record("people", leader_id)` and invoke `db.sync_purse(leader_id)` before modifying `head["linh_thach"]` (keep read-only checks on `peek_record`, switching to `get_record` + `sync_purse` only when actually crediting `paid > 0.0`).
  - `money_ledger.gd:110-128` (`pay_out()`): before crediting `to`, check `if to[0] == at[0] and to[1] == at[1]: continue` (or compare canonical container/key identity) so self-transfers are a true no-op and never destroy `n` linh thạch when `at[0][at[1]] = left` executes.
  - `money_ledger.gd:155-215` (`pay_out_npcs`, `collect_in_npcs`, `burn_many_npcs`): when `_db._any_purse_dirty` is true, call `_db.sync_purse(pid)` for each touched NPC before reading/writing `rec["linh_thach"]`.
- **`Formations`, `Alchemy`, `SectMembers`, `SectEconomy`, `HerbField`, `InteractionRules`, `MarketAuctions`:**
  - `formations.gd:213`: pass `0` (or `_work_max()`) as the 6th argument (`work_max`) to `CaveAbode.eff_level(gd, home_qi, c.id, "f:%s" % str(f.id), lv, 0)`. At `L48` (`build_cost`) and `L164` (`pay_upkeep`), guard `var f: Dictionary = def(id); if f.is_empty(): return 0` (using `.get("cost_lt", 0)` / `.get("upkeep_lt_per_level", 0)`).
  - `alchemy.gd:305-312`: compare `ItemFactory.stack_key(item) == ItemFactory.stack_key(candidate)` (or check all 8 stack keys: `kind`, `template`, `quality`, `reserved`, `bound`, `origin_market`, `crafted_season`, `shelf_origin`, `auction_bought_s`) before merging into an existing pill stack.
  - `sect_members.gd:83-85`: read `var dials: Dictionary = sect.get("dials", {}); var rec_dial: float = float(dials.get("recruitment", c.default_dials.recruitment))` (guarding `sect.is_empty()`). At `L198-203` (`mission_reward`), guard `if c.sect_id.is_empty(): return ...`.
  - `sect_economy.gd:300-305`: change `minf(maxf(0.0, cash_due), tr_bal)` to `minf(maxf(0.0, cash_due), maxf(0.0, tr_bal))`.
  - `herb_field.gd:67-75`: return `true` when `ItemFactory.is_basic_herb(t)` before checking `rarity <= max_r`, matching `seed_catalog()` (`L62`). At `L189-192` (`grow()`), hoist `var pl: Dictionary = planted(c)` above the loop and index `pl[plot_idx]`.
  - `interaction_rules.gd:590-600`: add `bool(it.get("bound", false))`, `bool(it.get("reserved", false))`, and `bool(it.get("consigned", false))` exclusions in `_player_has_spare_item()`, matching `trade_items_for()` (`L395`).
  - `market_auctions.gd:3115-3133`: route auction Phù Bảo lot creation through `ItemFactory` (reading base pricing from `crafting_talismans.json` and populating `v_q0`, `sealed_l4_pts`, `blind_auto_arm`, `default_guard`, `bound`, `quality`, `origin_market`).
- **ADR / GDD Follow-Up Note (`market_auctions.gd:158-167` Formula F8):**
  - `lane4.md` §1.3 flags a GDD-vs-ADR conflict at `market_auctions.gd:158-167` (`is_scheduled_season()` / `next_fire_season()`), which computes `posmod(s_abs + int(RngUtils.stable_hash(place_id)), m)` with `m = 16` per `design/gdd/market.md` Formula F8, conflicting with `ADR-0002` Decision 4 (`no stable_hash % N`). **Do NOT change Formula F8 unilaterally in this story** (changing schedule cadence alters auction determinism and requires GDD/ADR alignment); instead, file an `/architecture-decision` follow-up to either ratify a documented `ADR-0002` exception for Formula F8 or update `market.md` Formula F8 to use `RngUtils.keyed_index()`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- `market_auctions.gd:158-167` Formula F8 (`posmod(stable_hash, 16)`) GDD-vs-`ADR-0002` resolution (requires explicit `/architecture-decision` ruling).
- `production/epics/code-review-remediation/story-001-foundation-layering-and-profile-store-hardening.md`: `MarketEval.evict_db_cache()` mutex fix and `MarketPavilion`/`SectPolitics`/`EventConditions`/`MapChange` eviction hooks.
- `production/epics/code-review-remediation/story-003-native-world-core-bounds-and-thread-safety.md`: `native/world_core/` C++17 bounds checks.
- `production/epics/code-review-remediation/story-004-core-stat-sheet-items-and-character-fixes.md`: Core `StatSheet`, `BeastKeeper`, `ItemCard`, and `Character` fixes.
- Broad `ADR-0014` `ties.gd`/`tie_tick.gd` in-place `rec.pin` cloning, `WorldDB` private-field accessor refactor (37 sites), `event_context.gd` / `quest_rules.gd` full-table scan cleanup, and `ADR-0013` 5-realm (`0..4`) removal across economy/sects/tribulation (tracked in subsequent ADR-compliance stories).

---

## Files

*Planned code and test files:*

- `src/gameplay/world/cave_abode.gd` (modify — fix `PackedByteArray` COW write-loss on `db._purse_dirty` in `npc_season()` L589-592, 631-634, 772-775)
- `src/gameplay/economy/world_money.gd` (modify — use `db.get_record()` / `db.sync_purse()` in `_heads_draw()` L1373-1385 & deferred path L266-269)
- `src/gameplay/economy/money_ledger.gd` (modify — skip self-transfers in `pay_out()` L110-128; sync dirty purses in `*_npcs` methods L155-215)
- `src/gameplay/economy/market_auctions.gd` (modify — route Phù Bảo lot creation at L3115-3133 through `ItemFactory`)
- `src/gameplay/crafting/formations.gd` (modify — pass `work_max = 0` in `add_mods()` L213; guard unknown formation IDs at L48, L164)
- `src/gameplay/crafting/alchemy.gd` (modify — enforce full 8-key `ItemFactory.stack_key` merge in `add_pills()` L305-312)
- `src/gameplay/crafting/herb_field.gd` (modify — include `ItemFactory.is_basic_herb(t)` in `is_seed_allowed_at_realm()` L67-75; cache `planted(c)` in `grow()` L189-192)
- `src/gameplay/sects/sect_members.gd` (modify — read live `sect.dials.recruitment` in `recruit_line()` L83-85; guard empty `c.sect_id` in `mission_reward()` L198-203)
- `src/gameplay/sects/sect_economy.gd` (modify — clamp negative `tr_bal` in `L300-305`)
- `src/gameplay/interaction/interaction_rules.gd` (modify — exclude `bound`/`reserved`/`consigned` in `_player_has_spare_item()` L590-600)
- `tests/unit/world/cave_abode_purse_conservation_test.gd` (new — dirty-purse `CaveAbode.npc_season()` + `MoneyLedger.check()` + `flush_all_purses()` test across native & GDScript paths)
- `tests/unit/economy/money_conservation_and_auctions_remediation_test.gd` (new — `WorldMoney._heads_draw()` dirty-purse sync, `MoneyLedger.pay_out()` self-transfer & `*_npcs` dirty-purse sync, `MarketAuctions` `ItemFactory` Phù Bảo creation)
- `tests/unit/crafting/formations_alchemy_herbfield_remediation_test.gd` (new — L6–L10 `Formations.add_mods()` uncapped stats & unknown IDs, `Alchemy.add_pills()` 8-key stack merge, `HerbField` basic-herb exemption & `grow()` caching)
- `tests/unit/sects/sect_members_economy_remediation_test.gd` (new — `SectMembers.recruit_line()` live dial & empty `sect_id`, `SectEconomy` negative `tr_bal`, `InteractionRules._player_has_spare_item()` `bound`/`reserved`/`consigned`)

---

## QA Test Cases

*Automated test specs (Logic):*

- **AC-1**: Dirty-purse `CaveAbode` burn conservation, `WorldMoney._heads_draw()`, and `MoneyLedger` self-transfer / `*_npcs` sync
  - Given: (a) A `WorldDB` with tracked hermit NPCs whose purses are dirty in `db._purse_buf` / `db._purse_dirty` (`db._any_purse_dirty == true`); (b) a sect head with a dirty purse drawing head pay via `WorldMoney._heads_draw()`; and (c) a `MoneyLedger` executing `pay_out()` where `from` also appears in `pays`, plus `pay_out_npcs`/`collect_in_npcs`/`burn_many_npcs` on dirty-purse NPCs.
  - When: Running `CaveAbode.npc_season(gd, db, money, ...)` (both native and `WORLD_SIM_FORCE_GDSCRIPT=1`) followed by `db.flush_all_purses()` and `money.check()`; running `_heads_draw()` followed by `db.flush_all_purses()`; and executing the `MoneyLedger` transfers.
  - Then: (a) Hermit purses remain decremented after `flush_all_purses()` and `money.check()` passes with `0.0` drift (no refunded burned stones); (b) sect head receives exact `paid` on top of the dirty-buffer balance and retains it after `flush_all_purses()`; (c) `pay_out()` self-transfer preserves exact total stones (`0.0` destroyed) and `*_npcs` helpers reflect dirty-purse balances accurately.
  - Edge cases: Multi-season `WorldTicker.tick()` with active S6 abode burns + S7 `WorldMoney` passes `MoneyLedger.check()` on every season.
- **AC-2**: `Formations` uncapped L6–L10 stats & `Alchemy` 8-key stack merge
  - Given: A character with a standing array built to Level 8 (above legacy `f.max_level = 5`), an unknown formation ID `"nonexistent_array"`, and a character holding existing `reserved`, `bound`, and prior-season (`crafted_season = 1`) pill stacks of the same recipe and quality.
  - When: Calling `Formations.add_mods()`, `Formations.build_cost("nonexistent_array")`, `Formations.pay_upkeep(..., "nonexistent_array")`, and `Alchemy.add_pills()` for a newly brewed pill at season `5`.
  - Then: `Formations.add_mods()` grants full Level 8 stats matching `_billed_level()`; unknown formation IDs return `0` / no-op without crashing; and `Alchemy.add_pills()` creates a new stack instead of merging into any `reserved`, `bound`, or differing `crafted_season` stack (while still merging when all 8 stack keys match).
  - Edge cases: `CaveAbode.eff_level` Qi-scaling still throttles effective level when home Qi is insufficient, without re-imposing a hard L5 cap.
- **AC-3**: `SectMembers`, `SectEconomy`, `HerbField`, `InteractionRules` & `MarketAuctions` Phù Bảo parity
  - Given: Two sects with `dials.recruitment = 0` vs `4`; a sectless character (`sect_id = ""`); a sect treasury with `tr_bal = -500.0`; a basic herb seed above `max_r` for Realm 0; a player whose only non-equipped items are `bound`, `reserved`, or `consigned`; and a `MarketAuctions` Phù Bảo lot generation call.
  - When: Evaluating `SectMembers.recruit_line()`, `SectMembers.mission_reward()`, `SectEconomy` upkeep settlement, `HerbField.is_seed_allowed_at_realm()` / `grow()`, `InteractionRules._player_has_spare_item()`, and `MarketAuctions` Phù Bảo creation.
  - Then: `recruit_line()` differs cleanly by `4 * recruit_line_per_dial` between dial `0` and `4`; `mission_reward()` handles empty `sect_id` safely; negative `tr_bal` contributes `0.0` (never negative) to `upkeep_total`; `is_seed_allowed_at_realm()` returns `true` for basic herbs matching `seed_catalog()`; `_player_has_spare_item()` returns `false` when all spare items are `bound`/`reserved`/`consigned`; and `MarketAuctions` Phù Bảo items come from `ItemFactory` with canonical `v_q0`, `sealed_l4_pts`, `blind_auto_arm`, `default_guard`, `bound`, `quality`, and `origin_market` fields.
  - Edge cases: `sect` dict missing `"dials"` falls back cleanly to `c.default_dials.recruitment`.

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Automated GdUnit4 suites via balanced runner: `python -I tools/run-tests-balanced.py tests/unit/world/cave_abode_purse_conservation_test.gd tests/unit/world/cave_abode_npc_test.gd tests/unit/economy/money_conservation_and_auctions_remediation_test.gd tests/unit/crafting/formations_alchemy_herbfield_remediation_test.gd tests/unit/sects/sect_members_economy_remediation_test.gd tests/unit/economy/money_ledger_test.gd tests/unit/crafting/formations_test.gd tests/unit/crafting/alchemy_test.gd tests/unit/crafting/herb_field_test.gd` (exit code `0`, `0` failures, `0` orphans)
- Parse check on all modified `.gd` files via `godot --headless --path . -s res://.claude/scripts/godot-parse-check.gd`
- Conservation smoke verification confirming `0.0` drift across both native and `WORLD_SIM_FORCE_GDSCRIPT=1` ticks

**Status**: [x] Verified via Story 010 GdUnit4, native/GDScript parity & session fuzzing gate (2026-12-04; see `production/qa/code-review-remediation-gate.md`)

---

## Dependencies

- Depends on: None (benefits from `production/epics/code-review-remediation/story-003-native-world-core-bounds-and-thread-safety.md` for native `step_money_npcs` bounds safety, but code files do not overlap)
- Unlocks: Clean world conservation & economy baseline for follow-up `ADR-0002` Formula F8 decision and ADR-drift cleanup stories
