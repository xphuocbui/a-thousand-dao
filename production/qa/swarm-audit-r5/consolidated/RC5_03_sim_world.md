RAW_INPUT: P0=14 P1=55 P2=50 P3=20
ROOT_CAUSES: P0=9 P1=37 P2=29 P3=14 FALSE_POSITIVES=8 DUPLICATES_MERGED=50

# Round 5 Root-Cause Consolidation — Lane RC5_03 (`sim-world`)

- **Consolidated Scope**: `v2/crates/sim-world/**` (88 `.rs` files; 0 CRLF; max LOC `769` in `src/economy/world_money.rs`, `759` in `tests/world_sects_ties.rs`)
- **Primary Input Reports**: `R5_N07.md` (`P0=2 P1=8 P2=15 P3=6`), `R5_H07.md` (`P0=1 P1=6 P2=7 P3=5`), `R5_N08.md` (`P0=5 P1=21 P2=11 P3=5`), `R5_H08.md` (`P0=2 P1=7 P2=8 P3=3`)
- **Cross-Cutting Input Reports (`sim-world` slices)**: `R5_X02.md` (`P1=2 P2=3`), `R5_X03.md` (`P0=2 P1=6 P2=4`), `R5_N02.md` (`P0=2 P1=3`), `R5_N03.md` (`P1=1 P2=1 P3=1`), `R5_H03.md` (`P1=1`), `R5_H06.md` (`P2=1`)
- **Accounting Proof**: `139` raw `sim-world` input findings (`14+55+50+20`) partition 1-to-1 into **`89` verified root causes** (`9+37+29+14`) + **`50` duplicates merged** (`89 + 50 = 139`). Additionally, **`8` false-positive sub-claims** embedded inside compound findings/checklists were rejected with line-level live-code and v1-oracle proof (`0` standalone whole-finding FPs).
- **v1 Oracle & Live Data Checked**: `C:/Users/xphuo/IdeaProjects/my-game-oracle/src/gameplay/**` and `C:/Users/xphuo/IdeaProjects/my-game/assets/data/*.json` (strictly read-only; no `cargo`/`npm`/commits executed).

---

## Wave 12 Sub-Lane Partition & Hard Constraints

| Sub-Lane | Exclusive File Ownership (100% Disjoint) | Verified Root Causes | LOC Split Watchlist (`<= 780` LOC hard cap) | `#[allow(clippy::too_many_arguments)]` to Eliminate |
|---|---|---:|---|---|
| **3A** | `src/economy/**`, `src/auctions/**`, `src/provinces/**`, `src/bilingual.rs`, `tests/world_econ_auction_gp.rs` | `40` (`P0=3, P1=13, P2=15, P3=9`) | `world_money.rs` (`769`, +0 net), `pavilion_curate.rs` (`757` -> extract `pavilion_curate_gen.rs`), `bidding.rs` (`756`), `map_production.rs` (`731` -> extract `map_production_local.rs`), `pool.rs` (`731` -> extract `pool_refund.rs` if >760), `world_money_late.rs` (`722`) | 4 (`economy/market_ops_quote.rs:135`, `auctions/bidding_lots.rs:15`, `auctions/house_lots.rs:16`, `provinces/provinces_events.rs:162`) |
| **3B** | `src/sects/**`, `src/ties/**`, `src/demographics/**`, `src/pruning/**`, `src/build_gen/**`, `src/rating_bg_compile/**`, `tests/world_sects_ties.rs` (+ new `tests/world_sects_ties_w12.rs`) | `49` (`P0=6, P1=24, P2=14, P3=5`) | `tests/world_sects_ties.rs` (`759` -> put new Wave 12 tests in `tests/world_sects_ties_w12.rs`), `sects/economy.rs` (`722`), `sects/members.rs` (`718` -> move manual/errand helpers to `members_ops.rs` if >760), `ties/tie_tick.rs` (`711`), `sects/wars.rs` (`709`, -20 on P0-04) | 3 (`sects/members.rs:541`, `ties/ties_ops_debt_feud.rs:54`, `demographics/s2_intake.rs:172`) |

### Parallel Merge-Safety Contracts Between 3A and 3B
1. **`provinces/buildings.rs` (`3A`) vs `sects/works.rs` (`3B`)**: `3A` MUST preserve existing `pub fn read_buildings_snapshot(Option<&Value>) -> Vec<(String, Value)>` backward-compatibly and add `pub fn read_buildings_keyed_snapshot(Option<&Value>) -> Vec<(String, String, Value)>`. `3B` (`sects/works.rs`) uses existing `pub fn normalize_buildings_map(&mut Option<Value>) -> &mut Map<String, Value>` (`buildings.rs:166`) directly when mutating and reading by map key, avoiding any cross-lane API breakage.
2. **`economy/world_money_late.rs` (`3A`) vs `sects/economy.rs` (`3B`)**: `init_sect_economy_from_gd` and `sect_economy_config_current` ALREADY exist as `pub` in `sects/economy.rs:235, 266`. `3A` calls them from `economy/config.rs` (`init_economy_from_gd`) and `economy/world_money_late.rs:163, 479`; `3B` fixes `mil_window` and `cash_costs` inside `sects/economy.rs`.
3. **`economy/world_money_late.rs:567` (`3A`) vs `sects/works.rs:52` (`3B`)**: Keep `build_best(cfg, db, sect_id, track, budget)` signature unchanged. `3B` treats `budget` as **cash budget** (comparing `eff_budget` against cash share `cost * (1.0 - goods_frac)` / `step_need * (1.0 - goods_frac)` using `economy_config().demand.goods_frac`, returning `wr.spent = actual_cash_burned`); `3A` passes `works_burn` (cash share) and only calls `credit_track(..., target_track, works_goods)` when `wr.track == target_track` (never crediting a track when a building was constructed).

---

## P0 — Build Blockers, Guaranteed Test Failures & Critical State Corruption (`9`)

### Sub-Lane 3A (`3` P0s)

#### RC503-P0-01 `[3A]` — Compile Error (`E0412`): Unexported `sim_data::HerbGroundEntry` in `map_production.rs`
- **File:Line**: `v2/crates/sim-world/src/provinces/map_production.rs:244` (vs `v2/crates/sim-data/src/lib.rs:97-102`)
- **Sources**: `R5_N02:P0-2`, `R5_X03:P0-02` (3A part)
- **Root Cause**: `herb_split_goods` references `grounds: &[sim_data::HerbGroundEntry]`, but `sim-data/src/lib.rs` only re-exports top-level table records, not `HerbGroundEntry` (which lives at `sim_data::records_world::HerbGroundEntry`).
- **Fix Spec**: Change `sim_data::HerbGroundEntry` at `provinces/map_production.rs:244` to `sim_data::records_world::HerbGroundEntry` (makes `sim-world` compile independently of `sim-data` handoff).

#### RC503-P0-02 `[3A]` — Wave 11 Regression: `refund_person_deposit` Always Returns `0`, Trapping Queued Refunds & Breaking Integration Test
- **File:Line**: `v2/crates/sim-world/src/auctions/pool.rs:17, 569-633`, `v2/crates/sim-world/src/auctions/mod.rs:465-477, 542-662`, `v2/crates/sim-world/tests/world_econ_auction_gp.rs:220-232`
- **Oracle**: `market_auctions.gd:15` (`PENDING_REFUND_KEY := "_pending_auction_refund"`), `market_auctions_clearing.gd:1270-1331`
- **Sources**: `R5_N07:P0-01`, `R5_H07:P0-1`, `R5_X03:P1-02`
- **Root Cause**:
  1. `refund_person_deposit` (`pool.rs:612-618`) unconditionally calls `queue_pending_refund` and returns `0`.
  2. `reconcile_player_refunds` (`auctions/mod.rs:465-477`) pops `PENDING_REFUND_KEY` and calls `refund_person_deposit`, immediately re-queuing the exact same amount in an infinite no-op loop.
  3. `cleanup_for_detach` (`auctions/mod.rs:542`) only invokes `reconcile_player_refunds` at entry, never again after leaving active auctions and cancelling consignments (v1 `market_auctions_clearing.gd:1330` calls it a second time at exit).
  4. `tests/world_econ_auction_gp.rs:221-232` seeds `Holder::Stash(MarketKey("__auction_refund_src"))` and asserts `refund_person_deposit(&mut db, p2, 50) == 50`, which now panics deterministically.
  5. Save key mismatch: `pool.rs:17` uses `"_pending_auc_refund"` vs v1 `"_pending_auction_refund"`.
- **Fix Spec**:
  - Change `PENDING_REFUND_KEY` to `"_pending_auction_refund"` while also draining legacy `"_pending_auc_refund"` on read.
  - Store scoped entries `[{"amount": i64, "market_sect_id": str, "holder_sect_id": str}]` (plus tolerate legacy scalar `i64` by resolving the person's location's active `(holder_id, market_sect_id)` via `active_holder_and_market_sect`, or designated `Holder::Stash(MarketKey("__auction_refund_src"))` if funded and no owning market/sect covers it).
  - Have `reconcile_player_refunds` drain each queued entry via `refund_person_deposit_scoped`, re-queuing only unpaid remainders, and call `reconcile_player_refunds` a second time at the end of `cleanup_for_detach`.
  - Have `refund_person_deposit` resolve the person's current place's `(holder_id, market_sect_id)` (plus explicit `__auction_refund_src` stash fallback) without raiding unrelated markets/sects, and add tests for both scoped auction drain and deferred reconciliation in `tests/world_econ_auction_gp.rs`.

#### RC503-P0-03 `[3A]` — Wave 11 Regression: `claim_abode` State Guard Panics Integration Test `abode_density_preserved_and_barter_pavilion_great_project_roundtrip`
- **File:Line**: `v2/crates/sim-world/src/provinces/cave_abode.rs:378-382`, `v2/crates/sim-world/tests/world_econ_auction_gp.rs:236-246`, `v2/crates/sim-world/tests/common/econ_prune.rs:64-76`
- **Oracle**: `cave_abode.gd:494-498` (`claimable` strictly requires `ab.state in ["left", "ruin"]`)
- **Sources**: `R5_N07:P0-02`
- **Root Cause**: `make_sandbox_db(true)` seeds `l1` as `kind: Some("great_seat")` with no `qi.abode`. Wave 11 correctly added the v1 `matches!(existing_state.as_str(), "left" | "ruin")` guard in `cave_abode.rs:378-382`, causing `world_econ_auction_gp.rs:242` (`claim_abode(&mut db, p1, "l1").expect("claim abode")`) to panic on every test run.
- **Fix Spec**: Keep the `cave_abode.rs:378-382` guard intact; update `tests/world_econ_auction_gp.rs:236-246` to assert `claim_abode(&mut db, p1, "l1").is_err()` on `great_seat` `l1`, then seed a dedicated claimable `PlaceRecord` (`kind: Some("abode")`, `qi: {"abode": {"state": "ruin", "grade": 2, "owner": "p99"}}`) for the `claim_abode`/`leave_abode` density roundtrip.

### Sub-Lane 3B (`6` P0s)

#### RC503-P0-04 `[3B]` — Compile Error (`E0255`): Duplicate `war_defense_mult` in `sects/wars.rs`
- **File:Line**: `v2/crates/sim-world/src/sects/wars.rs:18-20, 61-78` (vs `v2/crates/sim-world/src/sects/wars_resolve.rs:33-85`)
- **Oracle**: `sect_politics.gd:3025-3056`
- **Sources**: `R5_N08:P0-1`, `R5_H08:P0-1`, `R5_X03:P0-03`
- **Root Cause**: `wars.rs:19` re-exports `wars_resolve::war_defense_mult`, while `wars.rs:61-78` still defines the stale `pub fn war_defense_mult` (which also double-counts `military` level and omits `DEF_SEAT = 1.2` and `ho_thanh_dai_tran`).
- **Fix Spec**: Delete lines `59-78` in `sects/wars.rs`, leaving only the `pub use self::wars_resolve::war_defense_mult` re-export.

#### RC503-P0-05 `[3B]` — Compile Error (`E0599`): `OrdMap::remove` Does Not Exist in `sects/wars_resolve.rs`
- **File:Line**: `v2/crates/sim-world/src/sects/wars_resolve.rs:302` (vs `v2/crates/sim-core/src/ord_map.rs:90`)
- **Sources**: `R5_N08:P0-2`, `R5_H08:P0-2`
- **Root Cause**: `db.world.w_wars` is `Option<OrdMap<String, Value>>`; `OrdMap` intentionally exposes only `shift_remove`, not `remove`.
- **Fix Spec**: Replace `wm.remove("truce_count")` with `wm.shift_remove("truce_count")` at `sects/wars_resolve.rs:302`.

#### RC503-P0-06 `[3B]` — Compile Error (`E0609`): `ProvinceRecord` Has No `.holder` Field in `sects/politics_relations.rs`
- **File:Line**: `v2/crates/sim-world/src/sects/politics_relations.rs:46-48, 59-63` (vs `v2/crates/sim-data/src/records_world.rs:103-178`)
- **Oracle**: `sect_politics.gd:219-230, 326-336`
- **Sources**: `R5_N08:P0-3`
- **Root Cause**: `ProvinceRecord` has `pub region_id: String` and no `holder` field (`holder` lives on `RegionRecord` and `PlaceRecord`). Furthermore, counting raw province adjacency edges instead of distinct great-sect region pairs inflates `bord` 4–10× and multi-counts `production_total`.
- **Fix Spec**: Resolve each province's holder from `db.regions.get(parse_prefixed_id::<RegionId>("r", &prov.region_id)?)?.holder`, restrict borders/friction to active `"great"` sects, deduplicate unordered region pairs `(r_a, r_b)` for `border_counts`, and sum distinct bordering provinces' site value symmetrically for both `(h_a, h_b)` and `(h_b, h_a)`.

#### RC503-P0-07 `[3B]` — Compile Error (`E0432`): Unexported `sim_data::NpcTraitsRecord` in `demographics/s2_people.rs`
- **File:Line**: `v2/crates/sim-world/src/demographics/s2_people.rs:20` (vs `v2/crates/sim-data/src/lib.rs:97-102`)
- **Sources**: `R5_N02:P0-1`, `R5_X03:P0-02` (3B part)
- **Root Cause**: `s2_people.rs:20` imports `sim_data::NpcTraitsRecord`, which is only exported at `sim_data::records_entities::NpcTraitsRecord`.
- **Fix Spec**: Change `s2_people.rs:20` to `use sim_data::records_entities::NpcTraitsRecord; use sim_data::{DataVal, GameData};`.

#### RC503-P0-08 `[3B]` — Player Death with Successor Permanently Freezes Estate on `Holder::Npc(dead_pid)` and Corrupts `WorldDb::by_clan`
- **File:Line**: `v2/crates/sim-world/src/demographics/mod.rs:154-176` (vs `v2/crates/sim-state/src/ledger/mod.rs:471-494`)
- **Oracle**: `inheritance.gd:14-60`, `world_ticker_demographics.gd`
- **Sources**: `R5_N08:P0-4`, `R5_X03:P1-03` (`sim-world` half)
- **Root Cause**: `migrate_player(Some(pid), Some(np))` moves `pid`'s purse to `Holder::Npc(pid)` and loads `np`'s own purse into `Holder::Player` (it does NOT transfer `pid`'s estate to `np`). Setting `settled_via_migrate = true` skips `economy::settle_death`, permanently freezing `pid`'s entire estate on a dead holder. Simultaneously, directly writing `np_rec.is_player = true` bypasses `db.switch_player`, leaving `np` stale inside `db.by_clan` (failing `db.audit()` whenever `np` has a `clan_id`).
- **Fix Spec**: Replace lines `154-176` with `db.try_switch_player(target_player)?` (which atomically updates `is_player`, `by_clan`, and `ledger.migrate_player`), delete `settled_via_migrate`, and unconditionally call `economy::settle_death(db, economy_config(), pid, chosen_heir.or(target_player), false)` when `!is_beast` so `Holder::Npc(pid)` drains to `0.0` (add `assert_eq!(db.ledger.balance(&Holder::Npc(player_id)), 0.0)` in `tests/world_sects_ties.rs:310-340`).

#### RC503-P0-09 `[3B]` — Data Loss (`RC03-P0-10` Regression): `sects/works.rs` Wipes Hydrated v1 `Value::Array` `prov.buildings` and Corrupts Duplicate-Kind Upkeep
- **File:Line**: `v2/crates/sim-world/src/sects/works.rs:104, 155-163, 275, 311, 317`
- **Oracle / Fixture**: `province_buildings.gd`, `y200_prestate.json` (705 provinces with array `buildings`, 37 with duplicate `kind`)
- **Sources**: `R5_N08:P0-5`, `R5_H06:P2-3` (3B half), `R5_H08:P2-6` (`buildings` shape)
- **Root Cause**: `works.rs:104, 275` call `prov.buildings.as_ref().and_then(Value::as_object)`, treating all hydrated v1 `Array` buildings as level 0 and skipping their upkeep; lines `155-158` replace non-`Object` `prov.buildings` with `Map::new()`, **destroying every existing v1 building** on first build; lines `311, 317` index `blds.get_mut(&bkind)` instead of the entry's map key, never updating `unpaid`/`ruined` on duplicate-kind entries.
- **Fix Spec**: Use `crate::provinces::buildings::normalize_buildings_map(&mut prov.buildings)` before mutating (`works.rs:155, 275`), use `read_buildings_snapshot` for read-only lookups (`works.rs:104`), and in `upkeep_works` track `(ProvinceId, map_key, bkind, up)` (skipping `state == "cancelled"` / `ruined`, sorting by D3 priority, mutating by `map_key`, and keeping `"state"` synced with `"unpaid"`/`"ruined"`).

---

## P1 — Major Gameplay, Conservation, Formula & Invariant Bugs (`37`)

### Sub-Lane 3A (`13` P1s)

#### RC503-P1-01 `[3A]` — Unbounded Sect Treasury Raid in `settle_lot` When `sect_budgets_rem` Omits `winner_sect_id`
- **File:Line**: `v2/crates/sim-world/src/auctions/clearing_settle.rs:235-251`
- **Oracle**: `market_auctions_clearing.gd:1572-1580`, `market_auctions_pool.gd:215-245`
- **Sources**: `R5_N07:P1-01`
- **Root Cause**: When `sect_budgets_rem.get(&winner_sect_id)` returns `None` (city auctions, `strained`/`collapsing`/inactive sects, or zero budget), lines `241-246` skip clamping `sect_avail`, allowing a `Finalist` with non-empty `sect_id` (e.g., from persisted `live_state` after status change or direct `settle_lot` call) to drain 100% of that sect's treasury even for self-consigned lots.
- **Fix Spec**: Default missing `sect_budgets_rem` entries to `0`, verify `winner_sect_id != consignor_sect_id` and that the sect is `"active"` and not `"strained" | "collapsing"`, and compute `sect_avail = if sect_ok && rem_b > 0 { balance.min(rem_b) } else { 0 }`.

#### RC503-P1-02 `[3A]` — Double-Charging Unsold Listing Fee on Unfunded Non-Escrow Legacy Lots & Misreported `charged_fee`
- **File:Line**: `v2/crates/sim-world/src/auctions/clearing_settle.rs:157-172, 262-273`
- **Oracle**: `market_auctions_clearing.gd:1525-1588`
- **Sources**: `R5_N07:P1-02`, `R5_H07:P2-4` (`charged_fee` part)
- **Root Cause**: Legacy non-escrow lots discard the return value of `refund_person_deposit_scoped` (`let _ = ...`), clear `reserved_listing_fee = 0`, and if unsold still debit `Holder::Player` for the full `listing_fee` (double-charging when the refund returned `0` and queued to `PENDING_REFUND_KEY`). Line `272` also reports `charged_fee = listing_fee` regardless of actual `moved`.
- **Fix Spec**: Capture `let refunded_deposit = refund_person_deposit_scoped(...);`; when `!escrow_held && refunded_deposit < reserved_fee`, cap unsold debit at `listing_fee.saturating_sub(reserved_fee - refunded_deposit)` and set `charged_fee = gmath::floori(moved + 1e-6)`.

#### RC503-P1-03 `[3A]` — `cleanup_for_detach`, `cancel_auction`, and `sweep_dead_npc_lots` Orphan Escrow Holds on `release_fee` Error
- **File:Line**: `v2/crates/sim-world/src/auctions/mod.rs:391-456, 605-632`, `v2/crates/sim-world/src/auctions/pool.rs:500-548`
- **Oracle**: `sim-state/src/ledger/escrow.rs` (`check_escrow_invariant`)
- **Sources**: `R5_N07:P1-03`
- **Root Cause**: On `db.ledger.release_fee(&fk)` error, `cleanup_for_detach` unconditionally clears `reserved_listing_fee = 0`, `escrow_held = false`, and sets `status = "cancelled"`; `cancel_auction` and `sweep_dead_npc_lots` still mark the lot (and auction) `"cancelled"`, making the trapped escrow hold unreachable on retries.
- **Fix Spec**: Guard lot flag clearing, item release, and `status = "cancelled"` on `if released` in all three functions; in `cancel_auction`, keep `auc.status` unchanged if any escrowed lot failed release.

#### RC503-P1-04 `[3A]` — Pavilion Showcase Violates Core Tier-2 Curation Invariants (Grade 3–4 & Unique Blueprints, Grade 3–4 Diagrams + Live `"truong_xa"`, `dao_an`/`dao_slip`/R6 Treasures, Missing City T3 Artifacts)
- **File:Line**: `v2/crates/sim-world/src/economy/pavilion_curate.rs:98-103, 128-156, 220-237, 306-348`, `v2/crates/sim-world/src/economy/goods.rs:254-263, 355-391`
- **Oracle / Live Data**: `market_pavilion.gd:10-12, 1055-1120`; `assets/data/economy.json:showcase` (`blueprint_grade=2`, `diagram_grade=2`, `talisman_pattern_rarity=4`, `storage_rarity=3`, `artifact_tier_weights.city={"2":80,"3":20}`); live `items_named.json` (711 `grade>=2`, 567 `grade>=3`, 525 `unique`), live `crafting_diagrams.json` (12 `grade>=3` + `"truong_xa"` present!), live `items_treasures.json` (`dao_an`, `dao_slip`, 3 rarity-6 relics).
- **Sources**: `R5_N07:P1-04`, `R5_H07:P1-1`
- **Root Cause**: Showcase shares `generate_curated_item` with House Auctions without a showcase cap, uses `>= g` (stamping grade `g` onto grade 3–4 templates!), pushes all 711 `grade >= 2` named items (ignoring `unique` and craftability), includes `"truong_xa"` and `dao_an`/`dao_slip`, ignores `market_shelved == false` and `talisman_pattern_rarity == 4`, upgrades showcase storage to rarity 4 on `great_seat`, caps neither treasure rarity on `city`, nor reads `artifact_tier_weights.city`.
- **Fix Spec**:
  - In `goods.rs`: exclude `"truong_xa"` from `diagram_manuals`, exclude `"dao_an" | "dao_slip"` from `treasures`, exclude `is_phu_bao || market_shelved == false` from regular `talisman_patterns` (separately adding `phu_bao_pattern_rarities` patterns matching `market_pavilion.gd:1089-1097`), and record `(is_unique, is_craftable)` on `curated.blueprints`.
  - Split curated generation into `src/economy/pavilion_curate_gen.rs` (`<= 780` LOC) with explicit `for_showcase: bool` mode: when `true`, enforce `grade == sc.diagram_grade` (`2`), `grade == sc.blueprint_grade` (`2`) & `!is_unique` & `is_craftable`, `clamp(t_hint + 1, 2, 5) == sc.talisman_pattern_rarity` (`4`), `storage_rarity == sc.storage_rarity` (`3`), `city` treasure rarity cap, and sample artifact tiers from `cfg.showcase.artifact_tier_weights[place_kind]` (`80/20` city, `55/45` great_seat).

#### RC503-P1-05 `[3A]` — `cave_abode` State Machine Broken Across `raise_abode`, `leave_abode`, `claim_abode`, and `apply_pending_upgrades`
- **File:Line**: `v2/crates/sim-world/src/provinces/cave_abode.rs:388-399, 425-438, 485-512, 554-572`, `v2/crates/sim-world/src/provinces/cave_abode_npc.rs:15-24`
- **Oracle**: `cave_abode.gd:127, 246, 447-466, 494-525`
- **Sources**: `R5_N07:P1-05`
- **Root Cause**:
  1. `raise_abode` (`cave_abode.rs:508`) clamps via `effective_max_grade` (which is for settlement rentals and returns `base_max_grade = 3` for `"abode"`), locking all Cave Abodes at Grade 3 forever instead of `5_i64.min(top_grade(realm_idx))`.
  2. `leave_abode` (`cave_abode.rs:554-572`) overwrites `ab["owner"] = ""` instead of retaining the departing owner, breaking `claim_abode:425-438` `layer1` work migration & `arrays_left` cleanup; also forgets to clear `place.owner_key`, reset `unpaid`/`pending`/`dormant`, and flag `qi.layer1[pid][*]["left"] = true`.
  3. `claim_abode:388-399` rejects valid `"left"` abodes whenever `existing_owner` is alive (violating `cave_abode.gd:494-498`).
  4. `apply_pending_upgrades` (`cave_abode_npc.rs:20`) requires `state == "claimed"`, skipping every self-built (`state == "open"`) abode (`cave_abode.gd:127` accepts `["open", "claimed"]`).
- **Fix Spec**:
  - `cave_abode.rs:508`: use `let max_g = 5_i64.min(top_grade(realm_idx));`.
  - `cave_abode.rs:554-572`: keep `ab["owner"]` intact, set `state = "left"`, `unpaid = 0`, `pending = 0`, `dormant = []`, clear `place.owner_key = None`, and mark `qi.layer1[pid_s][*]["left"] = true`.
  - `cave_abode.rs:388-399`: remove the living-owner rejection block (lines `378-387` already enforce `left|ruin` and forbid self-ruin reclaim).
  - `cave_abode_npc.rs:20`: accept `matches!(..., Some("open" | "claimed"))`.

#### RC503-P1-06 `[3A]` — `cave_abode_npc.rs:190` Bypasses `db.upsert_place` on Ruin Recycle, Corrupting `WorldDb::by_province`
- **File:Line**: `v2/crates/sim-world/src/provinces/cave_abode_npc.rs:190` (also line `215` for consistency)
- **Sources**: `R5_X03:P1-04` (3A half)
- **Root Cause**: Recycling an existing ruined `PlaceId` (`keep_pl_id`) calls `db.places.insert_with_id(keep_pl_id, rec)` directly instead of `db.upsert_place(keep_pl_id, rec)`. If any living person stands at `keep_pl_id` and `province_id` changes, `db.by_province` desynchronizes (`db.audit()` fails).
- **Fix Spec**: Replace `db.places.insert_with_id(keep_pl_id, rec)` (line `190`) and `db.places.insert_with_id(new_pl_id, ...)` (line `215`) with `db.upsert_place(...)`.

#### RC503-P1-07 `[3A]` — `s6_map_prod` Drops All `place.local` Settlement Output (Formula H2), Omits `herb_site` Modifiers, and Ignores `linh_mach_cu` Reserve Drain Mitigation
- **File:Line**: `v2/crates/sim-world/src/provinces/map_production.rs:450, 558, 614-635`
- **Oracle / Live Data**: `map_production.gd:638-675, 1367-1405, 1480-1560`, `great_projects.json:linh_mach_cu.perk` (`reserve_drain_c = 0.25`, `exclude_site_kinds = ["linh_thach"]`)
- **Sources**: `R5_N07:P1-06`, `R5_H07:P1-5`
- **Root Cause**:
  1. Line `450` skips every settlement with `place.site.is_none() && place.herb_site.is_none()`, dropping 100% of `place.local` Formula H2 herb/ore production.
  2. Lines `614-635` ignore `worked` (`owner_w.rested`), `scar`, `works_prod`, and `spoils` on `herb_site`.
  3. Lines `558, 633` never apply `linh_mach_cu` `reserve_drain_mult` (`h_red(1 + R, reserve_drain_c)`) to excess reserve drain on non-`linh_thach` sites and `herb_site`s.
- **Fix Spec**: Extract Formula H2 `place.local` production and `linh_mach_cu` province drain map into `src/provinces/map_production_local.rs` (keeping `map_production.rs <= 780` LOC); gate line `450` on `site.is_none() && herb_site.is_none() && local.is_none()`; apply `worked`/`scar`/`works_prod`/`spoils` to `herb_site`; pass `drain_mult` (`1.0` for `exclude_site_kinds`) into `next_reserve`.

#### RC503-P1-08 `[3A]` — `s6_provinces` Makes Wilderness `blight` a Complete No-Op and Never Throttles Market Supply by Province `access`
- **File:Line**: `v2/crates/sim-world/src/provinces/provinces_season.rs:250-275, 317, 351-378, 436`, `v2/crates/sim-world/src/economy/world_economy.rs:393`
- **Oracle**: `provinces_season.gd:882-947, 1335-1365`, `world_economy.gd:1998`
- **Sources**: `R5_N07:P1-07`
- **Root Cause**:
  1. Wilderness `own_vals` are forwarded to settlements (`250-275`) BEFORE `tick_and_roll_modifiers` (`317`), and line `351` applies `prod_mods` only to `prod_vals[pid]` (empty for wilderness), making wilderness `blight` (`-70%` herbs) a 0% no-op.
  2. `reg_val_by_class` accumulates unscaled `adj_v`, and `report.econ_cache.access` is never read anywhere in `sim-world` nor synced back to `markets[mk].regions[rid].acc`, so `under_connected` bottlenecks never throttle market supply.
- **Fix Spec**: Roll `tick_and_roll_modifiers` across all provinces first; scale wilderness `own_vals` by each wilderness province's `prod_mods` before distributing to `wild_hits`; compute settlement `access` before populating `reg_val_by_class` (`adj_v * access`) and write production-weighted regional mean `access` (`reg_asum / reg_wsum`) to `markets[mk].regions[rid].acc` (matching `provinces_season.gd:1344-1365` & `world_economy.gd:1998`).

#### RC503-P1-09 `[3A]` — `thuong_hoi_quan` `vip_bm_override` Breaches `bm_floor = 1.30`, Activates Prematurely & While Damaged, and Omits `dp_mult` Slippage Relief
- **File:Line**: `v2/crates/sim-world/src/economy/market_ops_quote.rs:104-133, 250-303`
- **Oracle / Live Data**: `great_projects_perks.gd:915-947`, `great_projects.json:thuong_hoi_quan` (`stages=4`, `bm_floor=1.30`, `bm_base=1.50`, `bm_c=0.25`, `slip_dp_c=0.35`)
- **Sources**: `R5_N07:P1-08`
- **Root Cause**: `vip_bm_override` activates at `effective_stage >= 2` (even when `STANDING_DAMAGED`!), computes `bm_fin * (1 - 0.04*eff)` down to `1.14` (breaching `bm_floor = 1.30`), ignores `gp.refinement`, and never applies `dp_mult = 1 + 0.35 * (1 + R)` to `demand` in `quote_sell_lots`.
- **Fix Spec**: Require `gp.standing_state == STANDING_INTACT && gp.stage >= cached_kind_spec(&gp.kind).max_stages`; compute `bm_eff = bm_floor + (bm_base - bm_floor) * h_red((1 + gp.refinement.max(0)) as f64, bm_c)` reading perk params from config; multiply `demand` by `dp_mult = 1.0 + slip_dp_c * (1 + gp.refinement.max(0)) as f64` in `quote_sell_lots` when seller qualifies for VIP terms.

#### RC503-P1-10 `[3A]` — `run_works_upkeep` & `buildings.rs` Skip Duplicate-Kind Buildings, Ignore D3 Upkeep Priority, Bill `cancelled`, and Leave `state` Out of Sync
- **File:Line**: `v2/crates/sim-world/src/economy/world_money_late.rs:177-237`, `v2/crates/sim-world/src/provinces/buildings.rs:144-216, 495-505`, `v2/crates/sim-world/src/provinces/provinces_events.rs:280`
- **Oracle / Fixture**: `province_buildings.gd:9, 928, 995-999, 1085-1091` (`PRIORITY = ["production", "logistics", "society", "cultivation"]`); `y200_prestate.json` (37 duplicate-kind provinces); `sim-state/src/import_tables_norm.rs:108-145`
- **Sources**: `R5_H07:P1-2`, `R5_N07:P2-02`, `R5_H06:P2-3` (3A half)
- **Root Cause**:
  1. `array_to_buildings_map` (`buildings.rs:155-159`) uses `"{kind}_{idx}"` vs `import_tables_norm.rs` `id -> "{kind}#{n}"`; `read_buildings_snapshot` drops the map key, so `world_money_late.rs:220` (`bmap.get_mut(&bkind)`) always mutates the first entry and ignores duplicate-kind buildings.
  2. `world_money_late.rs:206` sorts bills by `(pid, bkind)` instead of D3 group priority (`production -> logistics -> society -> cultivation`), starving production buildings during shortfalls.
  3. Line `195` does not skip `state == "cancelled"`, and lines `220-231` (plus `buildings.rs:495-505` & `provinces_events.rs:280`) never synchronize `"state"` (`"active"` / `"unpaid"` / `"ruined"`) alongside `"ruined"` / `"unpaid"`.
- **Fix Spec**: Align `array_to_buildings_map` to `kind -> id -> "{kind}#{n}"` matching `import_tables_norm.rs`; add `pub fn read_buildings_keyed_snapshot(Option<&Value>) -> Vec<(String, String, Value)>` (keeping `read_buildings_snapshot` intact); in `run_works_upkeep`, skip `state == "cancelled"`, sort bills by `(d3_group_priority(&bkind), bkind, pid, map_key)`, mutate by `map_key`, and sync `"state"` in `run_works_upkeep`, `construct_or_upgrade`, and `provinces_events.rs:280`.

#### RC503-P1-11 `[3A]` — `ward_factor_in_province` Activates Early (Stage 1 / Damaged) and Hardcodes `0.25` Instead of Completed `ho_thanh_dai_tran` (`setback_c = 0.50`)
- **File:Line**: `v2/crates/sim-world/src/provinces/great_projects_tick.rs:58-74`
- **Oracle / Live Data**: `great_projects_sim.gd:1625-1645`, `great_projects.json:ho_thanh_dai_tran` (`stages=4`, `perk.setback_c=0.5`)
- **Sources**: `R5_H07:P1-4`, `R5_N07:P2-05`
- **Root Cause**: Activates at `effective_stage >= 1` (including `STANDING_DAMAGED` stage 2+ and unfinished stage 1–3) with `1 / (1 + 0.25 * eff)`.
- **Fix Spec**: Require `rec.standing_state == STANDING_INTACT && rec.stage >= cached_kind_spec(&rec.kind).max_stages`, read `setback_c` from config (default `0.50`), and compute `1.0 / (1.0 + setback_c * (1 + rec.refinement.max(0)) as f64)`.

#### RC503-P1-12 `[3A]` — `auctions/house_lots.rs` Drops `"pill"`, `"herb"`, and `"ore"` Grand-Venue Specialties Across 8 of 10 Venues and Lacks `"max_uses_pill"`
- **File:Line**: `v2/crates/sim-world/src/auctions/house_lots.rs:115-135`, `v2/crates/sim-world/src/economy/pavilion_curate.rs:76-380`
- **Oracle / Live Data**: `market_auctions.gd:633-695`, `market_auctions_pool.gd:288-293`; live `economy.json:grand_auctions.venues` (8 of 10 venues: `#45, #46, #47, #48, #49, #51, #52, #54` list `"herb"`, `"pill"`, and/or `"ore"`).
- **Sources**: `R5_H07:P1-6`, `R5_N07:P2-12`
- **Root Cause**: `house_lots.rs:115-131` filters out `"pill"`, `"herb"`, and `"ore"`, silently discarding 25–50% of authored grand-venue specialties, and neither `house_lots.rs` nor `pavilion_curate.rs` implements `"max_uses_pill"`.
- **Fix Spec**: Implement `_map_specialty_to_house_cat` matching `market_auctions.gd:633-644` (`"pill" -> "max_uses_pill"`, `"herb" -> "max_uses_pill"` 60% / `"storage"` 40%, `"ore" -> "artifact_blueprint"` 50% / `"artifact"` 50%), weight specialty draws by `max(8.0, wmap.get(mapped, 15.0))`, and add `"max_uses_pill"` generation in `pavilion_curate_gen.rs` drawing from `permanent_pill_ids` (fallback `storage`).

#### RC503-P1-13 `[3A]` — `build_mk_links` Omits Distance `"d"`, Collapsing Road Transport Tariffs to `tau0`, and Flows Skip Pool Composition Transfer
- **File:Line**: `v2/crates/sim-world/src/economy/world_economy_cal.rs:356-363`, `v2/crates/sim-world/src/economy/world_economy_flows.rs:117-125`
- **Oracle / Live Data**: `economy_rules.gd:125`, `economy.json:links` (`tau0=0.05`, `tau_tile=0.0005`, `tau_array=0.03`), `world_economy.gd:2866-2880`
- **Sources**: `R5_H07:P1-3`, `R5_N07:P2-15` (flows part)
- **Root Cause**: `build_mk_links` writes `{a, b, array, flow_ab, flow_ba}` without `"d"`, and the fallback at `world_economy_flows.rs:123` passes `0.0`, collapsing all non-array inter-market road tariffs to `tau0`; inter-market flows also move aggregate stock without transferring per-good `classes[cid].pool` entries.
- **Fix Spec**: Compute Euclidean hub-tile distance `"d"` between each market pair's hub/HQ places in `build_mk_links` (return `(a, b, is_array, dist)`), store `"d"` in `mk_links`, and transfer proportional `classes[cid].pool` goods during `apply_intermarket_flows`.

### Sub-Lane 3B (`24` P1s)

#### RC503-P1-14 `[3B]` — Money Black Hole: `charge_war_cost` Sends War Costs to Orphan `"pool:mk:sX"` Slot and Uses Flat `alive_n * 2.0` Stipend Estimate
- **File:Line**: `v2/crates/sim-world/src/sects/wars_resolve.rs:470-500`
- **Oracle**: `sect_politics.gd:3013-3030`
- **Sources**: `R5_N08:P1-1`, `R5_X03:P1-01` (`sim-world` site), `R5_H08:P1-3` (stipend part)
- **Root Cause**: `MoneyLedger` keys `Holder::Pool` by bare sect ID (`MarketKey("s1")`), whereas `db.markets` keys by `"mk:s1"`. Lines `487-498` pass `MarketKey("mk:s1")` into `Holder::Pool`, trapping every war-cost transfer in an unreachable `"pool:mk:s1"` slot. Line `470` also approximates stipends as flat `alive_n * 2.0` instead of realm-weighted stipends (`db.ledger.stipends_by_sect()`).
- **Fix Spec**: Strip any `"mk:"` prefix to get bare `ms_bare`; check `db.markets.contains_key(&format!("mk:{ms_bare}"))`, then transfer to `Holder::Pool(MarketKey(ms_bare))`. Read `stip` from `db.ledger.stipends_by_sect().get(&sid.to_string())`, falling back to realm-weighted living member stipends (`[1, 4, 16, 64, 256]`).

#### RC503-P1-15 `[3B]` — AI `"vassal"` Wars Permanently No-Op on Victory (`RegionId` Stored Instead of `SectId`) and `"compact_enforce"` Ignores Object-Form `goal`
- **File:Line**: `v2/crates/sim-world/src/sects/politics_war_ai.rs:185-191, 232-269`, `v2/crates/sim-world/src/sects/wars.rs:176-193, 287, 327-353`
- **Oracle**: `sect_politics.gd:2685-2720, 3330-3355`
- **Sources**: `R5_N08:P1-2`, `R5_H08:P1-2`, `R5_X03:P1-12`
- **Root Cause**: When AI opens `goal = "vassal"`, `politics_war_ai.rs:237-247` populates `target_region` with a `RegionId` (`"rN"`), which `conclude_war` (`wars.rs:330`) tries to parse as `SectId` (`Err`), so zero vassalization occurs. Separately, `wars.rs:287` (`"compact_enforce"`) reads `v.get("goal").and_then(Value::as_str)` only, ignoring object-form `{"kind": ...}`.
- **Fix Spec**: In `politics_war_ai.rs`, when `goal == "vassal"`, set `target_region: Some(defender.to_string())` (or target vassal `SectId`); in `wars.rs:330`, fall back to `loser` when `loser.kind != Some("great")` and `target_id_opt` fails `SectId` parse; extract a shared `goal_kind_of(v)` helper and use it in `"compact_enforce"` (`wars.rs:287`).

#### RC503-P1-16 `[3B]` — Double Contribution Penalty & Sitting-Head Charge in `challenge_sect_head`
- **File:Line**: `v2/crates/sim-world/src/sects/succession.rs:410-436`
- **Oracle**: `sect_members.gd:1254-1274`
- **Sources**: `R5_N08:P1-3`
- **Root Cause**: Lines `410-412` unconditionally subtract `1500` BEFORE line `417` checks `if head == challenger`, charging a sitting head `1500` on an error return. On defeat, line `431` then halves the challenger's entire remaining balance (`1500 + 0.5*(bal - 1500)` instead of `750` total = `round(1500 * 0.5)`).
- **Fix Spec**: Move `if head == challenger` above any contribution mutation; deduct `trial_cost` (`1500`) only on win/claim-vacant, and deduct `round(trial_cost * fail_share)` (`750`) once on defeat.

#### RC503-P1-17 `[3B]` — War Casualties Auto-Inherit Items Instead of Dropping Lost at Battlefield & Missing `it.lost = Some(true)`
- **File:Line**: `v2/crates/sim-world/src/sects/wars_resolve.rs:414-443`, `v2/crates/sim-world/src/demographics/mod.rs:130-132, 236-265`
- **Oracle**: `sect_politics.gd:3102, 3161-3165`
- **Sources**: `R5_N08:P1-4`, `R5_H08:P1-6`
- **Root Cause**: `apply_war_casualties` calls `npc_death(..., cause_key: "war", heir: None)`. Inside `npc_death`, `default_heir_of` transfers all unbound items away before `wars_resolve.rs:432-441` scans for remaining items (making the battlefield drop loop dead code). Even if an item remained, line `441` sets `it.lost_since` without `it.lost = Some(true)`, preventing Summer GC (`items_clutter.rs:146`) from ever cleaning it up.
- **Fix Spec**: When `req.cause_key == "war"` inside `npc_death`, skip peaceful unbound-item inheritance to `chosen_heir` and drop unbound items at `place_str` with both `it.lost = Some(true)` and `it.lost_since = Some(i64::from(req.year))`; remove the redundant dead post-scan in `wars_resolve.rs:431-443` (or also stamp `it.lost = Some(true)` on any remaining items).

#### RC503-P1-18 `[3B]` — `sects/works.rs` Wrong Building Scoring, Unreserved `works_saving` Discount, Inflated `works_spent`, Cash/Value Unit Mismatch, and Broken Track Fallback
- **File:Line**: `v2/crates/sim-world/src/sects/works.rs:123, 128-221`
- **Oracle**: `sect_works.gd:130-310`, `world_money.gd:1871-1895`
- **Sources**: `R5_N08:P1-5`, `R5_H08:P2-6` (`works.rs` parts)
- **Root Cause**:
  1. Line `123` selects the cheapest building (`cost < b.3`) instead of highest `eff_val / cost` and ignores province `slots` and `needs_water`.
  2. Lines `130-135` bank into `works_saving` without burning/reserving stones AND increment `s.works_spent` prematurely; later line `144` burns `cost.min(avail)`, constructing an 800-stone building for 500 stones whenever `avail < cost`.
  3. Line `187` compares 50% cash `eff_budget` against 100% `step_need`, and line `202` spends `budget.min(avail)` (ignoring `saved`) while still subtracting `saved.min(burned)` from `works_saving`.
- **Fix Spec**: Score candidate buildings by `eff_val / cost` respecting `slots` and `needs_water`; scale `cost` and `step_need` to cash share via `(1.0 - economy_config().demand.goods_frac)` so `build_best` matches `world_money_late.rs`'s cash budget; require `avail >= cash_need` before building/advancing (zero free discount); move `works_spent` increment strictly to actual `burned` spend; spend `cash_need.min(eff_budget).min(avail)` in track fallback.

#### RC503-P1-19 `[3B]` — `effective_war_odds` Formula Is Inverted Relative to v1 and Unwired in War AI
- **File:Line**: `v2/crates/sim-world/src/sects/wars.rs:51-57`, `v2/crates/sim-world/src/sects/politics_war_ai.rs`
- **Oracle**: `sect_politics.gd:2754-2757, 2815-2822`
- **Sources**: `R5_H08:P1-1`
- **Root Cause**: `wars.rs:55` computes `(pair_odds * war_mult.max(0.0)).clamp(0.0, 1.0)` — multiplying instead of dividing and clamping `<= 1.0`. Peaceful `war_mult = 0.5` lowers required odds (making AI MORE aggressive), and `war_mult = 1.01` slams odds to `1.0`. Function is also never called by `politics_war_ai.rs`.
- **Fix Spec**: Change `wars.rs:55` to `(pair_odds / war_mult.max(0.25)).max(0.45)` (keeping exact `pair_odds` when `(war_mult - 1.0).abs() <= 1e-9`) and wire it into `politics_war_ai.rs` using `w_storyteller_rules` `war_mult`.

#### RC503-P1-20 `[3B]` — Politics F7 Attitude, F5 Vassal Loyalty/Rebellion & Truce Pair-Key Drift
- **File:Line**: `v2/crates/sim-world/src/sects/politics_relations.rs:101-178, 270-305`, `v2/crates/sim-world/src/sects/wars_resolve.rs:307`
- **Oracle**: `sect_politics.gd:1305-1355, 2220-2221, 3960-4026, 6143-6147`
- **Sources**: `R5_N08:P1-6`, `R5_H08:P1-3`
- **Root Cause**:
  1. Missing `balance_of_power` (`-floor((top1/top2 - 1.0)/0.10)`) and `"truce"` convergence target `0.0`; `strength_map` is unused in attitude loop.
  2. Line `130-131` subtracts an extra `-10.0` via `same_reg && bord == 0`, and applies asymmetric borders/site friction to minor sects instead of symmetric great-to-great region borders.
  3. Vassal loyalty (`158`) uses flat `if !lord_war { 2.0 } else { 0.0 }` instead of `k_prot * clamp(log2(S_lord / threat), -1, 1)`; defiant vassals only check rebellion when `lord_war == true`, omitting peacetime rebellion & `vassal_new_lord` defection; `check_rebellions:300` checks `backed || v_str >= l_str` instead of `(v_str + best_backer_str) / (lord_str / (lord_wars + 1)) >= rebel_odds`.
  4. `wars_resolve.rs:307` writes truce pair keys as `"{a}:{d}"` instead of v1 `"{a}|{b}"` (`sect_politics.gd:2221`).
- **Fix Spec**: Compute `balance_of_power` from `strength_map`; converge `"truce"` pairs toward `0.0`; restrict symmetric border/site friction to great sects and remove the bogus `same_reg && bord == 0` `-10.0`; compute `prot = gmath::clamp_f64(gmath::ln(s_lord.max(1e-9) / threat.max(1e-9)) / gmath::ln(2.0), -1.0, 1.0)`; evaluate `vassal_new_lord` defection and `_maybe_rebel` odds ratio for all defiant vassals regardless of `lord_war`; use `"{lo}|{hi}"` in `wars_resolve.rs:307`.

#### RC503-P1-21 `[3B]` — Player Diplomacy Omits `_truce_willingness`, Misapplies `rank_bonus` to Attitude, Pays Own Sect Instead of Target, Omits Rally Rewards/Auto-Pact & Hardcodes Flat Costs
- **File:Line**: `v2/crates/sim-world/src/sects/wars_diplomacy.rs:48-190`
- **Oracle / Live Data**: `sect_politics.gd:6403-6445, 6840-6900, 7010-7180`; `assets/data/sects_members.json:592-648`
- **Sources**: `R5_N08:P1-7`, `R5_H08:P1-4` (`sim-world` half)
- **Root Cause**:
  1. `ProposeTruce` omits `_truce_willingness` (`rel_ws >= -floor(thr * 0.35) && score >= -10.0`) and mistakenly adds `rank_bonus` (`+8`/`+15`) to mutual attitude (`+23` vs v1 `+8.0`; verified `sect_politics.gd:6412, 6876` uses `rank_bonus` strictly inside `_truce_willingness`).
  2. `diplomacy_action_gated:177` pays `Holder::Sect(actor)` (own sect) instead of `Holder::Sect(target)`, hardcodes flat `(300,200)/(120,0)/(200,150)` ignoring `realm_stone_mult`, `realm_contrib_mult`, `rank_stone_mult`, and uses `+ 1e-9` slack with `let _ = db.ledger.transfer(...)`.
  3. `RallyWarBanner` omits `+40` contribution & `+4.0` standing rewards; `SendPactEnvoy` omits `already_pact` rejection & immediate pact sealing when both attitudes reach `>= 40`.
- **Fix Spec**: Add config-driven `diplomacy_action_gated_with_gd` (reading `sects_members.json:politics.player_diplomacy` realm/rank multipliers, delegating from `diplomacy_action_gated`), enforce `_truce_willingness` before mutating war state, keep truce attitude shift at `attitude_gain` (`+8.0`), transfer truce/envoy stones strictly to `Holder::Sect(target)` checking `transfer().is_ok()` BEFORE mutating war/relation state, grant rally `+40 cp`/`+4 standing`, and reject `already_pact` / auto-seal pact at `>= 40`.

#### RC503-P1-22 `[3B]` — Ties `outside_cap`, Eviction Tie-Breaker, Pass 5 Overflow Eviction, and Empty-`{}` `soft`/`debt` Record Leak
- **File:Line**: `v2/crates/sim-world/src/ties/ties_ops.rs:498-524, 647-656`, `v2/crates/sim-world/src/ties/tie_tick.rs:202-214`
- **Oracle**: `ties_fast.gd:556-652`, `ties.gd:915-990`, `tie_tick.gd` Rule 7
- **Sources**: `R5_N08:P1-8`
- **Root Cause**:
  1. `ties_ops.rs:498` (`if !req.outside_cap`) skips cap checks on BOTH `holder` and `other`, whereas v1 `ties_fast.gd:643-648` (`collect_evict_pair`) always checks `holder` and exempts ONLY `other`.
  2. `ties_ops.rs:503-517` evicts at most 1 record even when `mine.len() > limit`, breaks ties by `(s, t.get())` instead of `(evict_s, set_season, other_id)`, and checks unclamped `delta_h` before `.min(10_000)`.
  3. `tie_tick.rs:205-212` runs `evict_to_limit` unconditionally on both endpoints after Pass 5 deferred ops, breaking Rule 7 pinned-overflow and evicting `outside_cap` entries.
  4. `ties_ops.rs:656-657` checks `rec.soft.is_none()` and `rec.debt.is_none()` without checking empty `Value::Object({})` (note: `no_pin` and `no_feud` already check `!m.is_empty()`).
- **Fix Spec**: Always enforce cap on `holder` in `write_soft` and exempt only `other` when `req.outside_cap`; clamp `entry_s = delta_h.clamp(0, 10_000)` before comparison; evict `need = mine.len() - (limit - 1)` weakest ties sorted by `(evict_s, set_season, other_id)`; remove redundant Pass 5 `evict_to_limit` calls for `outside_cap`/pinned-overflow; treat `Some(Value::Object(m)) if m.is_empty()` as empty for `soft` and `debt` in `is_empty_record`.

#### RC503-P1-23 `[3B]` — `past_ket_nghia` Never Written & Pass 5 `TieOp::Pinned` Hardcodes `authored = true` and Drops `allow_taboo`
- **File:Line**: `v2/crates/sim-world/src/ties/ties_pin.rs:39-43, 340-385`, `v2/crates/sim-world/src/ties/tie_tick.rs:183-194`
- **Oracle**: `npc_agency_guards.gd:430-450` (`on_ket_nghia_ended`), `ties.gd:625-740`
- **Sources**: `R5_N08:P1-9`, `R5_H08:P2-1`
- **Root Cause**: `ties_pin.rs:39` reads `p.extras["past_ket_nghia"]` to block former sworn siblings from marrying, but `end_part` (`ties_pin.rs:354-380`) never writes `past_ket_nghia` on either endpoint. Meanwhile, `tie_tick.rs:189-192` invokes `pin_dao_lu(..., true)` (hardcoding `authored = true`, bypassing `notable` and unpaired `"married"` guards) and `add_pinned` (discarding `*allow_taboo`).
- **Fix Spec**: In `ties_pin::end_part`, whenever `part == "ket_nghia"`, append the partner's ID into `p.extras["past_ket_nghia"]` on both endpoints (deduplicated, non-beast). Add `authored: bool` (default `false`) to `TieOp::Pinned`, call `pin_dao_lu_checked(..., *allow_taboo, *authored)` for `"dao_lu"` and `add_pinned_opts(..., *allow_taboo)` for other pinned kinds.

#### RC503-P1-24 `[3B]` — Ties Co-Residence Relocation Bypasses `db.set_person_location`, Skips Partner Hook Recompute & Scans `db.places` Linearly
- **File:Line**: `v2/crates/sim-world/src/ties/tie_tick.rs:421-441`
- **Oracle**: `tie_tick.gd:851-862, 1063-1070`
- **Sources**: `R5_N08:P1-10`, `R5_X03:P1-04` (3B half), `R5_H08:P2-2` (relocation part)
- **Root Cause**: Line `432` mutates `pm.location_id = Some(partner_home)` directly instead of calling `db.set_person_location` (corrupting `db.by_place` and `db.by_province`), line `428` runs O(places) `db.places.iter().any(...)`, and `partner_id` is never marked dirty/recomputed.
- **Fix Spec**: Validate `partner_home` in O(1) via `parse_prefixed_id::<PlaceId>("l", &partner_home).filter(|&pl| db.places.get(pl).is_some())`, relocate via `db.set_person_location(pid, Some(new_pl))` (updating `pm.home_id` separately), mark `db.mark_hook_dirty(partner_id)`, and include `partner_id` in the same Pass-7 recompute wave.

#### RC503-P1-25 `[3B]` — `w_clock["season"]` (Absolute Season) Confused with `season_i` (`0..3`) in `set_feud` and `kill_npc`
- **File:Line**: `v2/crates/sim-world/src/ties/ties_ops_debt_feud.rs:181-190`, `v2/crates/sim-world/src/demographics/mod.rs:58-64`
- **Oracle**: `ties.gd:75`, `v2/crates/sim-world/src/economy/mod.rs:64-66` (`w_clock["season"]` = `abs_season`, `w_clock["season_i"]` = `0..3`)
- **Sources**: `R5_N08:P1-11`
- **Root Cause**: When `"season_i"` is absent (standard v1 `w_clock`), `set_feud` computes `yr * 4 + abs_season` (`4800 + 4801 = 9601`), and `kill_npc` passes `season = 4801` instead of `4801 % 4 = 1`.
- **Fix Spec**: In `set_feud`, read `c.get("season").and_then(Value::as_i64)` directly as `abs_season` (falling back to `yr * 4 + season_i`). In `kill_npc`, read `c.get("season_i").and_then(Value::as_u64).or_else(|| c.get("season").and_then(Value::as_i64).map(|s| s.rem_euclid(4) as u64))`.

#### RC503-P1-26 `[3B]` — `Families::link` Hardcodes `PARENT_AGE_GAP = 16.0` and Overwrites `s2_intake`'s `co_parent_id`
- **File:Line**: `v2/crates/sim-world/src/ties/families.rs:11, 58-87`, `v2/crates/sim-world/src/demographics/s2_intake.rs:23, 259-277, 382, 405`
- **Oracle / Live Data**: `world_generation.json:families.parent_age_gap = 18`, `families.gd:260-310`
- **Sources**: `R5_N08:P1-12`
- **Root Cause**: `families.rs:11` hardcodes `PARENT_AGE_GAP = 16.0` instead of `18.0`. When `s2_intake.rs:405` calls `Families::link`, line `86` unconditionally overwrites `ch.co_parent_id` using `dao_lu_of` and `16.0`, wiping valid `spouse_id` co-parents lacking a `dao_lu` pin or accepting 16–17y gaps.
- **Fix Spec**: Change `PARENT_AGE_GAP` to `18.0` in `families.rs:11`; resolve `co_parent` from `dao_lu_of(db, parent).or_else(|| parent.spouse_id.parse())` (or preserve an already-valid `ch.co_parent_id` satisfying `>= child_age + 18.0`).

#### RC503-P1-27 `[3B]` — `admission::refusal_reason` Contradicts `admits_core` for Variant and Core/Head Sects
- **File:Line**: `v2/crates/sim-world/src/demographics/admission.rs:233-274`
- **Oracle**: `sect_admission.gd:170-195`
- **Sources**: `R5_N08:P1-13`, `R5_H08:P2-7` (`admission` part)
- **Root Cause**: `refusal_reason` unconditionally emits `b1` even for non-convergence variant sects where `admits_core` rejects `b1`, and omits `sect.accepted_variants` for `core`/`head` ranks.
- **Fix Spec**: Mirror `sect_admission.gd:178-193`: for non-outer ranks, include `b1` ONLY when `vars.is_empty()` or `cfg.convergence_variants.contains(&v1)`, and append all `sect.accepted_variants` (excluding duplicate `v1`) with `req_p` for `tong_chu`.

#### RC503-P1-28 `[3B]` — `duels.rs` Ignores `cfg.rival_gap` When `use_elo == true`
- **File:Line**: `v2/crates/sim-world/src/demographics/duels.rs:23-36, 408`
- **Oracle**: `world_ticker.gd:1343-1355`
- **Sources**: `R5_N08:P1-14`
- **Root Cause**: Line `408` always compares `w_elo.min(l_elo) >= cfg.rival_power_ratio * w_elo.max(l_elo)`, ignoring `cfg.rival_gap` (`100.0`). At Nascent Soul Elo (~65,000), a 9,750-Elo mismatch is falsely tagged a close rival duel.
- **Fix Spec**: Check `if (use_elo && (w_elo - l_elo).abs() <= cfg.rival_gap) || (!use_elo && w_elo.min(l_elo) >= cfg.rival_power_ratio * w_elo.max(l_elo))`.

#### RC503-P1-29 `[3B]` — Pruning Reads Typed `w_observer_state`, `w_world_ledgers`, and `it.maker_id` from `.extras` (Always `None`) & Ignores `observer_watched`
- **File:Line**: `v2/crates/sim-world/src/pruning/mod.rs:162, 230`, `v2/crates/sim-world/src/pruning/items_clutter.rs:93, 348`, `v2/crates/sim-world/src/pruning/dead_strangers.rs:48-65`
- **Oracle / Schema**: `sim-data/src/records_world_aux.rs:360, 366`, `records_entities_item_sect.rs:42`, `records_entities.rs:290`, `world_ticker_pruning.gd:230-245, 698, 868`
- **Sources**: `R5_N08:P1-15`, `R5_X03:P1-13` (`sim-world` sites), `R5_N02:P1-3` (`sim-world` sites)
- **Root Cause**: `w_observer_state`, `w_world_ledgers`, `it.maker_id`, and `p.observer_watched` are typed struct fields, so `.extras.get(...)` always returns `None`, leaving observer watchlists, memorials, world-ledger legends/artifacts, and player-crafted items completely unprotected during S11 pruning.
- **Fix Spec**: Read `db.world.w_observer_state.as_ref()` (supporting both `Array` and `Object` maps on `watchlist_npcs`/`memorials`), `db.world.w_world_ledgers.as_ref()`, `p.observer_watched == Some(true)` (in Spring `compact_dead_strangers` only, preserving Winter watchlist invariance), and `it.maker_id.as_deref()` matched against `player_ids`.

#### RC503-P1-30 `[3B]` — Winter Cast Compaction Sabotaged by Shared Spring `protected` Set, Wipes `life_ledger` on `is_bio_only` Legends, and Misses `ev.data.*` Refs
- **File:Line**: `v2/crates/sim-world/src/pruning/mod.rs:236-265, 284, 344-354`, `v2/crates/sim-world/src/pruning/dead_strangers.rs:161-189, 205, 244-248, 380`
- **Oracle**: `world_ticker_pruning.gd:1255-1295`
- **Sources**: `R5_N08:P1-16`, `R5_H08:P2-8`
- **Root Cause**:
  1. `s11_prune` passes the Spring `protected` set (which includes all chronicle/biography/divine/authored/tier/id event participants & world ledgers) into Winter `compact_dead_cast_records_protected`, causing line `205` to skip them before lines `244-248` (`blocked_event_pids`) can ever run (making Winter noncast slimming dead code and blocking dead cast slimming).
  2. Line `380` clears `p.life_ledger` whenever `!is_true_cast`, wiping `life_ledger` on `is_bio_only` dead legends (v1 clears `life_ledger` ONLY when `is_long_dead_noncast`).
  3. `blocked_event_pids` (`161-189`) only scans `ev.people`, missing `ev.data.{actor_id,subject_id,target_id,lead_a,lead_b,person_id}`.
- **Fix Spec**: Add `include_chronicle_and_ledgers: bool` to `collect_protected_people` and pass `false` in Winter (`bucket == 3`); pass `is_long_dead_noncast` into `strip_heavy_dead_cast_fields` and clear `p.life_ledger` only when `is_long_dead_noncast == true`; extract `ev.data.{actor_id,subject_id,target_id,lead_a,lead_b,person_id}` in `blocked_event_pids`.

#### RC503-P1-31 `[3B]` — `prune_old_events` Wipes Cast/Prior-Player/Divine/Quest/Arc History, Miscalculates Retention Windows & Archives to Wrong World Key
- **File:Line**: `v2/crates/sim-world/src/pruning/events_auctions.rs:101-103, 212-301`
- **Oracle**: `world_ticker_pruning.gd:1435-1580, 1650-1680`
- **Sources**: `R5_N08:P1-17`
- **Root Cause**:
  1. Checks only current `pid_str`, ignoring `prior_player`/`prior_life`/`was_player`, `divine_touched`, `has_ledger_or_biography_milestone`, `cast_key`, `fixed`, `met_player`, `attitude != 0`, `protected_entities`, and active `data["arc_id"]`.
  2. Checks only `data["part"] == "dao_lu"`, missing v1's `data["has_pin"] == true && data["tie_kind"] == "dao_lu"`.
  3. Prunes lethal/upset `coloc_duel` at `age > 2` (v1 keeps for `agency_cutoff_year`), uses `keep_years.max(20)` (`50y`!) for `npc_event` instead of `min(keep_years, 20)`, and prunes `news == true` `tie_end` at `10y` instead of `keep_years`.
  4. Archives into `db.world.extras["w_s11_archived_events"]` instead of archiving watched-participant events into `db.world.w_observer_state["archived_events"]`.
- **Fix Spec**: Port `_is_event_exempt_without_watch` and `is_event_past_retention_and_unprotected_header` from `world_ticker_pruning.gd:1435-1580` (accepting both `part == "dao_lu"` and `has_pin && tie_kind == "dao_lu"`), and archive watched-participant events into `db.world.w_observer_state["archived_events"]`.

#### RC503-P1-32 `[3B]` — Summer Item GC Destroys Tier-2 / Pills / Talismans / Worldgen Relics & Exempts All NPC-Crafted Items
- **File:Line**: `v2/crates/sim-world/src/pruning/items_clutter.rs:107-172, 315-355`
- **Oracle**: `world_db.gd:4540-4605, 4935-4944`
- **Sources**: `R5_N08:P1-18`
- **Root Cause**:
  1. Summer `gc_mundane_dead_and_unowned_items` reuses Autumn clutter's `tier >= 3 || grade >= 4` predicate instead of v1's estate-sink threshold (`tier >= 2 || grade >= 2`, `kind in ["pill", "talisman"]`, `discoverable`, `created_by/source in ["worldgen", "history", "treasure_lost"]`, event refs).
  2. Line `165-167` defaults missing `death_year` to `0`, immediately deleting items of dead NPCs lacking `death_year`.
  3. Lines `348-353` treat ANY non-empty string in `ITEM_PLAYER_OWNER_KEYS` (even NPC IDs) as player-owned instead of checking membership in `player_ids`.
  4. Never logs `"tick_item_decay"` when bare-place `lost` items expire.
- **Fix Spec**: Split `is_estate_gc_exempt` from `is_living_clutter_exempt` matching `world_db.gd:4540-4605`; check `maker_id` and `ITEM_PLAYER_OWNER_KEYS` strictly against `player_ids`; skip dead owners with `death_year.is_none()`; emit `"tick_item_decay"` events for expired place-lost items.

#### RC503-P1-33 `[3B]` — NPC `tree_points` Permanently Stuck at `Some(0)` After Initial Build & `None` Fallback Double-Counts `__free_spent__` / Ignores `way_nodes_open`
- **File:Line**: `v2/crates/sim-world/src/build_gen/generator.rs:260-333, 499`, `v2/crates/sim-world/src/demographics/s2_people.rs:385-392, 444-454`
- **Oracle**: `build_generator.gd:3630-3655, 3974-4105`, `side_tree.gd:152-160`
- **Sources**: `R5_N08:P1-19`, `R5_H08:P1-5`, `R5_X02:P1-06`, `R5_N03:P1-06`, `R5_H03:P1-3`
- **Root Cause**:
  1. `apply_plan_to_person` (`generator.rs:499`) sets `p.tree_points = Some(0)`. Later, `s2_people.rs:388, 451` bumps `p.level`/`p.level_peak` without crediting the newly earned points to `p.tree_points`, so `unspent_tree_points` returns `0` and `on_stage_up`/`on_breakthrough` permanently no-op!
  2. When `p.tree_points` is `None`, `generator.rs:270-288` sums every integer in `side_tree_ranks` (including `"__free_spent__"` metadata, double-deducting free mastery points!) and reads nonexistent `p.extras["way_points_spent"]` instead of `p.way_nodes_open`.
- **Fix Spec**:
  - In `s2_people.rs:388, 451`, whenever `new_peak > old_peak` and `p.tree_points.is_some()`, add `points_total(gd, new_peak) - points_total(gd, old_peak)` to `p.tree_points` (and in `unspent_tree_points`, reconcile against computed remaining points if `level_peak` advanced externally).
  - In `generator.rs:270-288`, delegate side-tree spend to `sim_rules::dao::side_tree::shared_points_spent_total` and Way spend to `sim_rules::dao::way::way_points_spent` from `p.way_nodes_open`.
  - In `on_breakthrough`, ensure `p.stage = 0` and call `sync_natal_pause` alongside power refresh.

#### RC503-P1-34 `[3B]` — `build_gen/generator.rs::sync_natal_pause` Missing Guards, Stale `natal_seasons`, Base-Slot False Pause, Hardcoded Slots & O(N_items) Scans
- **File:Line**: `v2/crates/sim-world/src/build_gen/generator.rs:351-443`
- **Oracle**: `build_generator.gd:3448-3505`
- **Sources**: `R5_N08:P1-20`, `R5_H08:P2-3`, `R5_X02:P2-08`, `R5_N08:P3-3` (`generator.rs` half)
- **Root Cause**:
  1. Missing `!p.alive || p.is_player || p.is_beast || p.realm_index < 2` early return and `!it.lost` validation check.
  2. Bond-clear path (`380-383`) omits `p.natal_seasons = None`.
  3. Line `427` never checks whether `natal_id` itself sits in a base slot (`weapon`/`armour`/`ring`/`necklace`), falsely pausing base-slot natal weapons, hardcodes `[2,3,4,5,6]` ignoring `EquipConfig` & `StatSheet` `artifact_slots`/`single_artifact`, ignores `Value::Object` `equipped`, and performs O(N_items) `db.items.iter().find(...)` at lines `372, 394` (`386, 412`).
- **Fix Spec**: Return `false` unless `p.alive && !p.is_player && !p.is_beast && p.realm_index >= 2`; use O(1) `natal_id.parse::<ItemId>().ok().and_then(|id| db.items.get(id))` (rejecting `it.lost == Some(true)`); clear `p.natal_seasons = None` on invalid bond; never pause when `natal_id` is in a base slot; support both `Value::Array` and `Value::Object` `equipped`; compute effective extra slots from `EquipConfig` / `StatSheet` (accepting `gd: Option<&GameData>` or adding `sync_natal_pause_with_gd`).

#### RC503-P1-35 `[3B]` — `build_gen/generator.rs` Omits `held_effects` from `SheetContext` and Never Wires `allocate_npc_masteries_scored`
- **File:Line**: `v2/crates/sim-world/src/build_gen/generator.rs:160-200, 233-242`
- **Oracle**: `build_generator.gd:2045-2142`, `assets/data/dao_do_masteries.json` (`npc_budget_by_realm: [0,0,1,2,3]`)
- **Sources**: `R5_X02:P1-08`, `R5_N03:P2-03`
- **Root Cause**: `generate_npc_build` and `refresh_power_impl` pass `dao_do_mods` into `SheetContext` without `held_effects: &graph.held_effects(...)`, dropping all Dao Do held effects' static/Phase-8 lines from `GeneratedBuild.sheet` and cached `p.power`. Additionally, Wave 11's `allocate_npc_masteries_scored` has zero production callers, so Kim Đan+ NPCs get 0 Cluster Masteries.
- **Fix Spec**: Compute `let held = graph.held_effects(&open_after);` (and `&person.tree_nodes` in `refresh_power_impl`) and pass `held_effects: &held` into `SheetContext`; wire `allocate_npc_masteries_scored` in `generate_npc_build`/`apply_plan_to_person` to populate `person.dao_do_masteries` and feed `mastery_mods` into `SheetContext`.

#### RC503-P1-36 `[3B]` — `rating_bg_compile` Wipes `~season.kd_ids`/Fighter `seeds`, Drops Pair-Only `prev`, Hardcodes `"rated"` on Coarse Panels & Ignores `panel_budget_share = 0.5`
- **File:Line**: `v2/crates/sim-world/src/rating_bg_compile/service.rs:198-316`, `v2/crates/sim-world/src/rating_bg_compile/season_batch.rs:109-141`
- **Oracle / Live Data**: `rating_service.gd:1950-2003, 2684-2698`, `season_batch.gd:650-666`, `assets/data/combat_rankings.json` (`panel_budget_share: 0.5`, `season_fight_budget: 60000`)
- **Sources**: `R5_N08:P1-21`, `R5_H08:P1-7` (budget part)
- **Root Cause**:
  1. `service.rs:308-315` replaces `"~season"` with `..RatingRecord::default()`, wiping `kd_ids` and `kd_year`; lines `244-258` overwrite fighter `RatingRecord`s, wiping `seeds` and `extras`.
  2. Lines `260-306` never snapshot `rec.prev`/`rec.prev_realm` for fighters touched only by pair fights.
  3. Line `251` hardcodes `state: Some("rated")` even on coarse panels (v1 sets `"stale"`).
  4. `season_batch.rs:116-141` lets panels consume 100% of `max_jobs` (overshooting via `.max(1)`), ignoring `panel_budget_share = 0.5` and starving pair fights.
- **Fix Spec**: Mutate existing `~season` and fighter `RatingRecord`s in place preserving `kd_ids`/`kd_year`/`seeds`/`extras`; snapshot `prev`/`prev_realm` for every touched panel + pair fighter before applying Elo deltas; carry `coarse: bool` to stamp `"stale"` when coarse; enforce `panel_budget = gmath::floori((max_jobs as f64) * panel_budget_share) as usize` (stopping when `used_fights + est_next > panel_budget`, no `.max(1)` overshoot past budget).

#### RC503-P1-37 `[3B]` — `rating_bg_compile` Incomplete Ephemeral Key, O(N_items) Linear Scan & Fragile `pair_scores` Ordering Contract
- **File:Line**: `v2/crates/sim-world/src/rating_bg_compile/service.rs:263, 339-534`
- **Oracle**: `rating_bg_compile.gd:112-155`
- **Sources**: `R5_H08:P1-7` (ephemeral key part), `R5_H08:P2-4`, `R5_N08:P3-3` (`service.rs` half)
- **Root Cause**:
  1. `build_ephemeral_key_inner` omits `at_seat` (`location_id == sect.hq_place_id`), `person.level`, `natal_anchor_season`, `tribulation_buffs`, `quest_boons`, `interaction_buffs`, `season_buffs`, `scripted_dao`, `prep_choice_presets`, item `roles`/`arts`/`set_id`/`named`, and companion beast combat stats (hashes IDs only), causing stale cache hits.
  2. Line `468` scans `db.items.iter().find(|(_, it)| it.id == iid)` (O(fighters × equip × items)).
  3. Line `263` assumes `pair_scores[i]` is always `lo_id`'s score without validating `pair.a_idx` corresponds to `lo_id`.
- **Fix Spec**: Hash all missing combat-affecting fields (including `at_seat` `0`/`1`, `level`, buffs, item metadata, beast stats); replace line `468` linear scan with O(1) `iid.parse::<ItemId>().ok().and_then(|id| db.items.get(id))`; enforce/assert canonical `lo_id == a_id` mapping on `PairJob` construction and in `run_season_batch`.

---

## P2 — Moderate Parity, Arbitrage, State Hygiene & Performance Bugs (`29`)

### Sub-Lane 3A (`15` P2s)

#### RC503-P2-01 `[3A]` — `v_own_shares` Skips Wild/Unheld Sites Instead of Crediting Market Host Sect
- **File:Line**: `v2/crates/sim-world/src/economy/world_money_late.rs:242-316`
- **Oracle**: `world_money_fast.gd:1182-1190`
- **Sources**: `R5_N07:P2-01`
- **Root Cause**: Lines `254-264` skip places without an active `holder` instead of crediting unheld/wild site output to `fallback_sid` (the market host sect), letting a minor vassal with one small site capture 100% of market tax.
- **Fix Spec**: Resolve `let owner_sid = active_holder_sid.unwrap_or(fallback_sid);` before summing `site_v + herb_v`.

#### RC503-P2-02 `[3A]` — `world_money_late.rs` Pins Stale `SectEconomyConfig` (`OnceLock`), `init_economy_from_gd` Omits `init_sect_economy_from_gd`, and `works_goods` Always Credits Track
- **File:Line**: `v2/crates/sim-world/src/economy/world_money_late.rs:163, 479, 562-576`, `v2/crates/sim-world/src/economy/config.rs` (`init_economy_from_gd`)
- **Oracle**: `world_money.gd:1871-1895`
- **Sources**: `R5_N07:P2-03`, `R5_X03:P2-07` (`sim-world` 3A half)
- **Root Cause**: `init_sect_economy_from_gd` has zero callers, and `world_money_late.rs:163, 479` reads `OnceLock`-pinned `sect_economy_config()` instead of `sect_economy_config_current()`, locking `S7a_money` to hardcoded defaults. Additionally, line `572` unconditionally calls `credit_track(..., target_track, works_goods)` even if `wr.track != target_track` (building built).
- **Fix Spec**: Call `crate::sects::economy::init_sect_economy_from_gd(gd);` inside `init_economy_from_gd(gd)`; switch `world_money_late.rs:163, 479` to `sect_economy_config_current()`; only call `credit_track(..., target_track, works_goods)` when `wr.track == target_track` (paired with `RC503-P1-18` cash-unit fix in `sects/works.rs`).

#### RC503-P2-03 `[3A]` — `great_projects::plan_sect_allocation` Keeps Funding Open Orders During War, `strained`, and `collapsing`
- **File:Line**: `v2/crates/sim-world/src/provinces/great_projects.rs:621-650`
- **Oracle**: `great_projects_sim.gd:344-354`
- **Sources**: `R5_N07:P2-04`
- **Root Cause**: `plan_sect_allocation` lacks the `strained`/`collapsing`/`sect_at_war` guard present in `open_sect_project`, draining 25% of track investment into open orders during war and fiscal crisis.
- **Fix Spec**: Return `ProjectAllocPlan::default()` early in `plan_sect_allocation` when `sect.status != "active"`, `sect.state` is `"strained" | "collapsing"`, or `sect.wars` is non-empty.

#### RC503-P2-04 `[3A]` — `great_projects_tick::season_step` Rolls `"war_raid"` Empire-Wide and Suppresses It During Beast Tides
- **File:Line**: `v2/crates/sim-world/src/provinces/great_projects_tick.rs:353, 400-404`
- **Oracle**: `great_projects_sim.gd:1978-1979, 2249-2277` (`is_contested_war_province`)
- **Sources**: `R5_N07:P2-06`, `R5_H07:P2-6` (`war_raid` part)
- **Root Cause**: Line `353` checks global `sect_at_war` instead of neighboring enemy-held provinces, raiding peaceful interior monuments; lines `400-404` use `else if at_war`, suppressing `"war_raid"` whenever `"beast_tide"` is active.
- **Fix Spec**: Implement `is_contested_war_province(db, &rec.province_id)` checking whether any neighbor province's region holder is in `my_holder.wars`, and replace `else if at_war` with an independent `if at_war`.

#### RC503-P2-05 `[3A]` — `great_projects_sim`: `pick_order` Violates 1-Active-Per-Province Rule & `found_project` Omits `max_unbuilt_per_sect` / `pinned_wonder_id`
- **File:Line**: `v2/crates/sim-world/src/provinces/great_projects_sim.rs:292-415`
- **Oracle**: `great_projects_sim.gd:460-585`
- **Sources**: `R5_N07:P2-07`, `R5_H07:P2-6` (`found_project` part)
- **Root Cause**: `pick_order` never checks `active_provs` (allowing 2 active projects in one province); `open_sect_project`/`found_project` ignore `sect.extras["pinned_wonder_id"]` Priority (0) and `gp_npc_max_unbuilt_per_sect` (1).
- **Fix Spec**: Compute `active_provs` in `open_sect_project`, pass it to `pick_order` to skip busy provinces, honor `pinned_wonder_id` before Priority (1), and gate `found_project` on `unbuilt_count < max_unbuilt_per_sect`.

#### RC503-P2-06 `[3A]` — `great_projects::effective_max_grade` Hardcodes Wrong Settlement Base Grades vs `map_works.json`
- **File:Line**: `v2/crates/sim-world/src/provinces/great_projects.rs:542-565`
- **Oracle / Live Data**: `great_projects_perks.gd:1132-1140`, `assets/data/map_works.json:210-218` (`village:2, town:3, sect_hall:3, market:4, city:4, great_seat:5, minor_seat:5`)
- **Sources**: `R5_N07:P2-08`
- **Root Cause**: Hardcodes `city => 5` (making `tinh_that`'s `+1/+2` lift a no-op in every city), `minor_seat => 4`, and `town | sect_hall => 4`.
- **Fix Spec**: Load `gd.map_works.config["max_grade"]` in `init_great_project_config_from_gd` with fallback matching `map_works.json:210-218`.

#### RC503-P2-07 `[3A]` — `provinces_events::tick_and_roll_modifiers` Deletes Permanent Modifiers and Mislabels `"inc"`/`"more"` as `"struck"`
- **File:Line**: `v2/crates/sim-world/src/provinces/provinces_events.rs:182-200, 306`
- **Oracle**: `provinces_events.gd:206-215`, `provinces_geo.gd:1082-1094`
- **Sources**: `R5_N07:P2-09`
- **Root Cause**: Lines `182-189` default missing `"seasons"` to `0` and drop `left == 0 || left == 1`, deleting every permanent modifier (v1 defaults to `-1` and retains `ms < 0`). Lines `195-200` copy `"kind": "inc" | "more"` into `"event"`, falsely tripping `has_event_mod` -> `"struck"`.
- **Fix Spec**: Default missing `"seasons"` to `-1` (retaining `left < 0`); only copy `"kind"` to `"event"` when `!matches!(k, "inc" | "more")`.

#### RC503-P2-08 `[3A]` — Typed-Field vs `.extras` Writes in 3A (`PlaceRecord.scars` and `PersonRecord.deserted`)
- **File:Line**: `v2/crates/sim-world/src/provinces/map_change.rs:419-426`, `v2/crates/sim-world/src/economy/world_money.rs:423`
- **Schema**: `sim-data/src/records_world.rs:308` (`PlaceRecord.scars`), `records_entities.rs` (`PersonRecord.deserted`), `sim-state/src/import_keys.rs:483`
- **Sources**: `R5_N07:P2-10`, `R5_X03:P2-09` (`sim-world` sites), `R5_N02:P1-5` (`sim-world` sites)
- **Root Cause**: `map_change::scar` writes `place.extras["scars"]` instead of typed `place.scars`; `world_money.rs:423` writes `p.extras["deserted"]` instead of typed `p.deserted = Some(true)`, splitting runtime state from imported/sparse-saved records.
- **Fix Spec**: Push to `place.scars.get_or_insert_with(Vec::new).push(entry)` in `map_change.rs:419-426` and set `p.deserted = Some(true)` in `world_money.rs:423`.

#### RC503-P2-09 `[3A]` — `pavilion.rs` Vault Resolution Traps Village Pawns, Rejects Off-Continent Pawn, Uses Wrong Cause, and Skips `SideTree::refund_item_tree`
- **File:Line**: `v2/crates/sim-world/src/economy/pavilion.rs:85-87, 168, 204-212, 288-330`
- **Oracle**: `market_pavilion.gd:187-223, 560-585`, `sim-rules/src/dao/side_tree.rs:553`
- **Sources**: `R5_N07:P2-11`, `R5_H07:P2-1`
- **Root Cause**:
  1. `resolve_vault_dest` skips `m.primary_market_place_id` / `hub_place_id`, hub distance tie-break, and global `great_seat`/`city` fallback, stranding village pawns in unpromoted `"vault:<village>"`.
  2. `pawn_item_desk` rejects off-continent pawn (`no_market`), uses `"pawn"` instead of `"pavilion_pawn"`, and permanently destroys Phù Bảo/forbidden/junk items (and transfers pawned non-split items) without invoking `sim_rules::dao::side_tree::refund_item_tree`, leaking player shared Dao Do `tree_points`.
- **Fix Spec**: Mirror `market_pavilion.gd:187-223` in `resolve_vault_dest`; change cause to `MoneyCause::Moved("pavilion_pawn".to_owned())`; support off-continent fallback when `db.markets.is_empty()` or document continent-only contract; invoke `sim_rules::dao::side_tree::refund_item_tree` on `seller_id`'s `side_tree_ranks`/`tree_points` whenever `!was_split` leaves the seller's possession.

#### RC503-P2-10 `[3A]` — `resolve_auction_npc_only` Corrupts Active NPC Leader `Finalist` When `player_id == None`
- **File:Line**: `v2/crates/sim-world/src/auctions/clearing.rs:401-410`, `v2/crates/sim-world/src/auctions/bidding_lots.rs:220-231`
- **Oracle**: `market_auctions_clearing.gd:1032-1055`
- **Sources**: `R5_N07:P2-13`, `R5_H07:P3-3`
- **Root Cause**: When `player_id == None`, `clearing.rs:401-410` passes `dummy = leader_id.parse::<PersonId>()` as `player_id` into `finish_active_lot`, where `cur_leader == pid_str` matches `dummy` and replaces the NPC winner's real `Finalist` with `Finalist { sect_id: "", cash_max: full balance }`, stripping Elder sect support and bypassing `reserve_by_realm`.
- **Fix Spec**: Change `finish_active_lot` to take `player_id: Option<PersonId>` and build the player `Finalist` ONLY when `player_id.is_some_and(|p| p.to_string() == cur_leader)`; otherwise return the matching NPC `Finalist` from `bidders`.

#### RC503-P2-11 `[3A]` — `auction_leave` Rejects Unentered / Away Leave & `grand_venue_for_place` Ignores `continent_id`/`name`
- **File:Line**: `v2/crates/sim-world/src/auctions/bidding.rs:711-755`, `v2/crates/sim-world/src/auctions/pool.rs:96-105`
- **Oracle**: `market_auctions_clearing.gd:940-949`, `market_auctions.gd:315-350, 610-630`
- **Sources**: `R5_N07:P2-14`
- **Root Cause**: `auction_leave` calls `read_open_lot(..., true)`, returning `wrong_place`/`not_entered`/`lot_closed` instead of cleanly resolving remaining lots when a player leaves from afar or without entering; `grand_venue_for_place` only strips `'l'` from `place_id`, ignoring `place.continent_id` and `place.name`.
- **Fix Spec**: In `auction_leave`, accept any `"open"` auction (`status != "open"` -> ok no-op), finish the active pending lot only if `live_state.active`, then run `resolve_auction_npc_only`; pass `&PlaceRecord` to `grand_venue_for_place` matching `place.continent_id`, then numeric `place.id`, then case-insensitive `place.name`.

#### RC503-P2-12 `[3A]` — `scarcity_factor` Returns `1.0` for Absent Goods & Omits Normalization; `bulk_buy` Skips Per-Good Pool Cap, Allows Breakthrough Main Herbs & Skips Co-Location
- **File:Line**: `v2/crates/sim-world/src/economy/world_economy.rs:133-186`, `v2/crates/sim-world/src/economy/market_ops.rs:153-185, 430-462`, `v2/crates/sim-world/src/economy/goods.rs:137-152`, `v2/crates/sim-world/src/economy/pavilion.rs:349-360`
- **Oracle**: `trade_goods.gd:364-419`, `market.gd:173-187, 1840-1855`
- **Sources**: `R5_N07:P2-15` (scarcity + `bulk_buy` + `buy_showcase`), `R5_H07:P2-2`
- **Root Cause**:
  1. `scarcity_factor` skips classes whose `pool` lacks `good`, returning `1.0` instead of the absent-good scarcity spike and omitting shelved-goods share-weighted normalization.
  2. `bulk_buy` checks aggregate class stock `s` instead of `classes[k].pool[good] - player.bought_g[k][good]` (`pool_exhausted`), does not block breakthrough main herbs (`anh_tam_lien`, `hoa_than_qua`, `hoang_tinh_sam`, `kim_tuy_qua`), and neither `bulk_buy` nor `buy_showcase` verifies `buyer.location_id == Some(place_id)`.
- **Fix Spec**: Resolve `class_of(good)` directly in `scarcity_factor` and normalize across shelved goods matching `trade_goods.gd:364-419`; track `breakthrough_main_herbs` in `GoodsCatalogue` and reject them in `resolve_buy_target`; check per-good `pool[good] - bought_g[k][good]` for raw goods in `bulk_buy`; enforce `buyer.location_id == Some(place_id)` in `bulk_buy` and `buy_showcase`.

#### RC503-P2-13 `[3A]` — Unrounded Sell-Slippage Float Sum, `item_class_key` Checking `market_class` Before Permanent/Breakthrough Pills & `barter.rs` Pill Check
- **File:Line**: `v2/crates/sim-world/src/economy/market_ops_quote.rs:249-256`, `v2/crates/sim-world/src/economy/goods.rs:621-640`, `v2/crates/sim-world/src/economy/barter.rs:120-127`
- **Oracle**: `market.gd:1945-1951`
- **Sources**: `R5_H07:P2-3` (verified parts; `sell_lot` `value` vs `v_q0` sub-claim rejected as FP-01)
- **Root Cause**:
  1. `quote_sell_lots` sums unrounded floats instead of v1's per-unit `maxi(1, floori(raw + 1e-6))` with early-exit at `1`.
  2. `goods.rs:621-640` checks `extras["market_class"]` BEFORE checking `is_permanent_or_breakthrough_pill(tpl)`.
  3. `barter.rs:120-127` checks only `extras["max_uses"]` without `goods_catalogue().is_permanent_pill(...)`.
- **Fix Spec**: Apply per-unit integer flooring + early-exit at `1` in `quote_sell_lots` (matching `market.gd:1945-1951`); move the `is_permanent_or_breakthrough_pill` check above `extras["market_class"]` in `item_class_key`; check `is_permanent_pill` in `barter.rs:120-127`.

#### RC503-P2-14 `[3A]` — `world_economy.rs` Unweighted Crafted `price_index` & `provinces_season.rs` Missing Great Project `province_flow_maps`
- **File:Line**: `v2/crates/sim-world/src/economy/world_economy.rs:500-505`, `v2/crates/sim-world/src/provinces/provinces_season.rs:328-378`
- **Oracle**: `world_economy.gd:2045-2055`, `great_projects_perks.gd:552-590`, `provinces_geo.gd:1035`, `provinces_season.gd:1196-1201`
- **Sources**: `R5_H07:P2-7`
- **Root Cause**: `world_economy.rs:500-505` averages crafted `p_next` with equal weight instead of weighting by `max(cc.d, 1e-6)`; `provinces_season.rs` computes `bld_infra`, `cap_b`, and province herb output without Great Project `province_flow_maps` (`thien_the`/`thuong_hoi_quan`/`hai_de` `infra`, `cap_b`, and `linh_mach_cu` `herb_out`).
- **Fix Spec**: Weight crafted kind `price_index` means by `cc.d.max(1e-6)` in `world_economy.rs`; add `province_flow_maps(db)` in `great_projects.rs` and fold `infra`, `cap_b`, and `herb_out` into `provinces_season.rs`.

#### RC503-P2-15 `[3A]` — Barter Exceeds `barter_bid_cap` (`1.25` vs `1.15`) and Bypasses `auction_resale_lock_seasons` / `provenance_resale_cap`
- **File:Line**: `v2/crates/sim-world/src/economy/barter.rs:129, 185-204`
- **Oracle / Live Data**: `market_eval.gd:1742-1808`, `assets/data/economy.json:appraisal` (`barter_bid_cap=1.15`, `provenance_resale_cap=0.55`, `auction_resale_lock_seasons=4`, `auction_resale_barter_cap=0.80`)
- **Sources**: `R5_X03:P2-01`
- **Root Cause**: `eval_item_for_npc` hardcodes `0.55..=1.25` instead of `economy_config().appraisal.barter_bid_cap` (`1.15`), and `appraise_barter` never checks `it.auction_bought_s` against `auction_resale_lock_seasons` (capping at `auction_resale_barter_cap = 0.80`) or `shelf_origin`/`market_bought` against `provenance_resale_cap = 0.55`, enabling same-season auction->barter arbitrage.
- **Fix Spec**: Read `barter_bid_cap`, `provenance_resale_cap`, `auction_resale_lock_seasons`, and `auction_resale_barter_cap` from `economy_config().appraisal`, clamping `fit` in `eval_item_for_npc` / `appraise_barter` against current `w_clock["season"]`.

### Sub-Lane 3B (`14` P2s)

#### RC503-P2-16 `[3B]` — `sects/politics.rs:337-338` Writes `former_sect_id` to `p.extras` Instead of Typed `PersonRecord.former_sect_id`
- **File:Line**: `v2/crates/sim-world/src/sects/politics.rs:337-338`, `v2/crates/sim-world/tests/world_sects_ties.rs:298-303`
- **Schema**: `sim-data/src/records_entities.rs:386`, `sim-state/src/import_keys.rs:135`
- **Sources**: `R5_N08:P2-1`, `R5_N02:P1-2` (`sim-world` site)
- **Root Cause**: Writes `p.extras.insert("former_sect_id", ...)` leaving typed `p.former_sect_id = None`.
- **Fix Spec**: Set `p.former_sect_id = Some(fsid_s.clone())` in `sects/politics.rs:338` and update `tests/world_sects_ties.rs:300` to assert `p.former_sect_id.as_deref() == Some("s2")`.

#### RC503-P2-17 `[3B]` — `conclude_war` Stamps Permanent Un-Expiring Truce Toward Newly Fallen Sect
- **File:Line**: `v2/crates/sim-world/src/sects/wars.rs:437, 459`
- **Oracle**: `sect_politics.gd:3360, 3610`
- **Sources**: `R5_N08:P2-2`
- **Root Cause**: After `check_fall` marks `loser` `"fallen"` and clears wars/truces, line `459` unconditionally runs `set_relation_pair(db, victor, loser, "truce")`.
- **Fix Spec**: Guard line `459` with `if !did_fall { set_relation_pair(db, victor, loser, "truce"); }`.

#### RC503-P2-18 `[3B]` — `tick_expired_truces` Runs After `evaluate_pair_relations` (1-Season Delay) & Missing Sect `state`/`dials` Updates
- **File:Line**: `v2/crates/sim-world/src/sects/politics.rs:482-516`
- **Oracle**: `sect_politics.gd:1310-1365, 2200-2310`
- **Sources**: `R5_N08:P2-3`
- **Root Cause**: `tick_expired_truces` runs at line `514` after `tick_attitudes_and_relations` (`482`), delaying expired truce transitions by 1 full season; `run_s3_sects` also never updates sect `state` (`thriving`/`steady`/`strained`/`collapsing`) or AI `dials`.
- **Fix Spec**: Call `tick_expired_truces(db, &active_ids)` before `tick_attitudes_and_relations`, and add sect `state`/`dials` updates per `sect_politics.gd`.

#### RC503-P2-19 `[3B]` — `wars_state::shift_warscore` Does Not Clamp and Ignores Hydrated v1 `"ws"` Key
- **File:Line**: `v2/crates/sim-world/src/sects/wars_state.rs:98-124`
- **Oracle**: `sect_politics.gd:7040-7055`
- **Sources**: `R5_N08:P2-4`
- **Root Cause**: Reads only `"warscore"` (ignoring v1 `"ws"`) and does not clamp to `[-goal_threshold, goal_threshold]`.
- **Fix Spec**: Read `obj.get("warscore").or_else(|| obj.get("ws"))`, read `thresh = obj.get("goal_threshold").or_else(|| obj.get("threshold")).unwrap_or(100).max(1)`, clamp `(cur ± delta).clamp(-thresh, thresh)`, and write `"warscore"`.

#### RC503-P2-20 `[3B]` — `sects/economy.rs` Reads `mil_window` from Wrong Config File & `add_cash_cost` Accumulates on Standalone Calls
- **File:Line**: `v2/crates/sim-world/src/sects/economy.rs:190-191, 671`
- **Oracle**: `sect_economy.gd:310` (`world_economy.json:demand.mil_window`)
- **Sources**: `R5_N08:P2-5`, `R5_H08:P2-6` (`cash_costs` part)
- **Root Cause**: `SectEconomyConfig::from_game_data` reads `mil_window` only from `sects_members.json:economy`, ignoring `gd.economy` / `demand.mil_window`; `add_cash_cost` adds onto `s.cash_costs` assuming `world_money.rs:245` reset it first.
- **Fix Spec**: Read `mil_window` from `gd.economy` (`demand.mil_window`) first with fallback to `sects_members.json:economy`; document `s.cash_costs` reset requirement or reset per-call when invoked standalone.

#### RC503-P2-21 `[3B]` — `sects/members.rs` & `members_ops.rs` Standing Inequality (`<= -25`), `AdmissionConfig::default()`, Wrong Expulsion Key, Stub Tech Def & Heuristic Errands
- **File:Line**: `v2/crates/sim-world/src/sects/members.rs:158, 237, 386, 439, 607-625`, `v2/crates/sim-world/src/sects/members_ops.rs:108-138`
- **Oracle / Live Data**: `sect_members.gd:309`, `assets/data/sects_members.json:289` (`atonement_stone_cost_base`)
- **Sources**: `R5_N08:P2-6`, `R5_H08:P2-5` (`members`/`members_ops` parts)
- **Root Cause**:
  1. Line `158` triggers `enforcement_warning` at `<= -25.0` instead of strict `< -25.0`.
  2. Lines `237, 386` pass `AdmissionConfig::default()` instead of `GameData`-loaded config.
  3. Line `439` reads `"expelled_at_season"` instead of v1 `"expulsion_season"` and never validates `fine_stones` against realm-scaled `atonement_stone_cost_base`.
  4. Lines `607-625` populate `PersonTechDefRecord` with `..default()` (dropping `bonuses`, `passives`, `effects`, `abilities`), and `members_ops.rs:108-138` synthesizes `base_lt`/`base_cp` heuristically.
- **Fix Spec**: Change `<= -25.0` -> `< -25.0` (`>= -25.0` on clear); read both `"expulsion_season"` and `"expelled_at_season"`; accept `Option<&GameData>` (or cached admission config) in `join_sect`/`promote_member`/`atone_sect_expulsion`; hydrate full `PersonTechDefRecord` fields from `gd.items_cong_phap.templates` when present; align `disciple_errand_params` to v1 errand reward tables.

#### RC503-P2-22 `[3B]` — `sects/succession.rs` Freezes Dissolved Minor Treasuries, Omits `canonical_ladder_rank` / `admits_head` / `pending_head_succession` & Hardcodes Constants
- **File:Line**: `v2/crates/sim-world/src/sects/succession.rs:11-16, 28-72, 237-305`
- **Oracle**: `sect_members.gd:1040-1210`
- **Sources**: `R5_N08:P2-7`, `R5_X03:P2-02` (`sim-world` site), `R5_H08:P2-5` (`succession` part)
- **Root Cause**:
  1. Lines `237-255` mark 0-member minor sects `"fallen"` without sweeping `Holder::Sect(sect_id)` treasury (to lord / regional pool / burn), clearing held places, closing active wars, or reattaching markets.
  2. Line `281` rejects `thai_thuong`/`khach_khanh` (missing `canonical_ladder_rank`), line `301` passes `AdmissionConfig::default()`, `pick_successor` lacks full rank-ladder/kin/`admits_head` rules, `force_succession` never sets `pending_head_succession` for eligible player Elders, and lines `11-16` hardcode `SUCCESSION_*` constants.
- **Fix Spec**: Sweep treasury (`lord -> market pool -> burn`), close active wars, release places & reattach markets on minor dissolution; normalize ranks via `canonical_ladder_rank`; align `pick_successor` with `admits_head` & kin tie-breaks; record `pending_head_succession` when an eligible player Elder exists; load `SUCCESSION_*` constants from `GameData` with fallback defaults.

#### RC503-P2-23 `[3B]` — Ties Parity Gaps (`clear_spouse_field` `"divorced"` on Betrayal, Missing `mem.widowed`, Unwritten `mourning_until`, `tie_parse` Delta Default & Missing `tie_end` Events)
- **File:Line**: `v2/crates/sim-world/src/ties/ties_pin.rs:145-151, 340-385, 444-445`, `v2/crates/sim-world/src/ties/families.rs:155-199`, `v2/crates/sim-world/src/ties/tie_parse.rs:108`
- **Oracle**: `ties.gd:455-485, 625, 1170-1185`, `families.gd:680-696`
- **Sources**: `R5_H08:P2-2` (non-relocation parts)
- **Root Cause**: `clear_spouse_field` sets `marital_status = "divorced"` on `"betrayed"` (v1 `ties.gd:477` sets `"single"`); `apply_widow_transition` omits `mem.widowed` memory & `life_ledger` entry; `mourning_until` is checked in `pin_dao_lu_checked` but never stamped on widow/divorce; `tie_parse.rs:108` defaults missing soft delta to `1` instead of config defaults; `end_part` emits no `tie_end` event.
- **Fix Spec**: Set `marital_status = "single"` on `"betrayed"`/`"parted"`; record `mem.widowed` memory & `life_ledger` `"widowed"` entry in `apply_widow_transition`; stamp `mourning_until = abs_season + 1` on widow/divorce; use `TiesConfig` defaults in `tie_parse.rs:108`; emit `tie_end` event with `{"has_pin": true, "tie_kind": part, "part": part, "reason": reason}` in `end_part` for pinned endings.

#### RC503-P2-24 `[3B]` — `demographics/beasts.rs` Wrong Pen Check (`abode_grade >= 2`) & Missing `b.level` Sync on `advance_tu_vi`
- **File:Line**: `v2/crates/sim-world/src/demographics/beasts.rs:423-426, 448`
- **Oracle**: `beast_keeper.gd:31-41, 155`
- **Sources**: `R5_N08:P2-8`, `R5_H08:P2-7` (`beasts.rs` part)
- **Root Cause**: Line `448` checks `p.abode_grade >= 2` instead of active `w:beast_pen` abode work; line `425` updates `b.stage` without updating `b.level`.
- **Fix Spec**: Check active `w:beast_pen` in the owner's abode `qi.layer1` (falling back to `abode_grade >= 2` only when `home_id` has no `layer1` works) and sync `b.level = sim_rules::cultivation::ladder::stage_first_level(gd, b.realm_index, b.stage)` whenever `b.stage` changes.

#### RC503-P2-25 `[3B]` — `demographics/duels.rs` Grants `"humbled"` Trait to Dead Loser & Always Uses Power-Ratio Fallback
- **File:Line**: `v2/crates/sim-world/src/demographics/duels.rs:277, 353-373`
- **Oracle**: `world_ticker.gd:1330-1365`
- **Sources**: `R5_N08:P2-9`, `R5_H08:P2-7` (`duels.rs` part)
- **Root Cause**: Lines `368-373` push `"humbled"` onto `loser.traits` even when `is_lethal == true` just killed `loser`; line `277` passes `(None, None, None)` into `resolve_duel_combat`.
- **Fix Spec**: Guard `humbled` push with `if !is_lethal`; expose a combat-profile-capable overload (or optional compiled profile resolver) for `resolve_duel_combat` when `run_fight` profiles/constants are supplied.

#### RC503-P2-26 `[3B]` — `s2_people.rs` Freezes Realm Thermostat Snapshots Mid-Season & Hardcodes Ladder/Hazards; `s2_intake.rs` Trusts Cached `s.capacity` & Skips Province Land Bias
- **File:Line**: `v2/crates/sim-world/src/demographics/s2_people.rs:122-131, 166, 394-450`, `v2/crates/sim-world/src/demographics/s2_intake.rs:192, 279, 301`
- **Oracle**: `world_ticker_s2.gd:1132`
- **Sources**: `R5_N08:P3-2`, `R5_H08:P2-7` (`s2_people`/`s2_intake` parts)
- **Root Cause**: `snap_tc`/`snap_kd`/`snap_na`/`snap_ht` stay frozen across the entire pass, letting multiple NPCs break through past hard caps (`920`/`58`/`9`) in one season; `stage_first_level_default` & hazard rates duplicate `sim_rules`/`GameData`; `s2_intake` trusts cached `s.capacity` instead of F2 capacity and calls `roll_intake_linh_can` without province land bias.
- **Fix Spec**: Increment destination `snap_*` (and decrement source band) immediately when `did_bt == true`; delegate level lookup to `sim_rules::cultivation::ladder::stage_first_level` and load hazard params from `GameData`; compute F2 capacity fallback and thread province land bias into `roll_intake_linh_can`.

#### RC503-P2-27 `[3B]` — `pruning/dead_strangers.rs` Drops `_STUB_KEEP_KEYS`, Checks `has_living_tie` vs Any Live Tie & Misses Strip Keys
- **File:Line**: `v2/crates/sim-world/src/pruning/dead_strangers.rs:71, 78-112, 241-342`
- **Oracle**: `world_ticker_pruning.gd:94-184, 247-292, 721`
- **Sources**: `R5_N08:P2-10`
- **Root Cause**: Stub reconstruction wipes `peak_realm_index`, `death_season`, `killer_id`, `heir_id`, and `death_place_id` from `extras`; line `71` calls `has_living_tie` (ignoring live tie records between two dead people, whereas v1 uses `first_live_tie_rid`); `strip_heavy_dead_cast_fields` leaves `natal_item_id`, `vitality`, `home_id`, `dan_doc`, `tam_ma`, `lifespan_bonus`, and transient `extras` keys unstripped.
- **Fix Spec**: Preserve `_STUB_KEEP_KEYS` in `stub.extras`; change line `71` to `!db.ties_by_person(pid).is_empty()`; strip remaining transient fields in `strip_heavy_dead_cast_fields`.

#### RC503-P2-28 `[3B]` — `build_gen/preflight.rs` Canonical Dedup in `apply_art_tag_grants` Breaks Raw `only_tag` Match & Diverges from v1 `_TAG_CANON`
- **File:Line**: `v2/crates/sim-world/src/build_gen/preflight.rs:18-45, 157-170, 372`
- **Oracle**: `build_preflight_analyzer.gd:19-56, 235-242, 1126-1161`
- **Sources**: `R5_N08:P2-11`, `R5_X02:P2-09`
- **Root Cause**: `apply_art_tag_grants:372` deduplicates by `canon_tag(t)` (skipping `"saber"`/`"hoa"` if `"sabre"`/`"fire"` exists), while `only_tag` (`164-169`) compares raw lowercase strings without canonicalization — falsely stripping arts! Also `canon_tag` returns Vietnamese keys (`"kim"`, `"hoa"`) instead of v1's English canonical tags (`"metal"`, `"fire"`).
- **Fix Spec**: Deduplicate `add_tags` by raw `.to_ascii_lowercase()` matching `build_preflight_analyzer.gd:1126-1156`, canonicalize both `art.tags` and `input.only_tags` in `only_tag` matching, and align `canon_tag` with v1 `_TAG_CANON` (English) while mapping `root_key_by_canon` to canonical Vietnamese `linh_can` keys.

#### RC503-P2-29 `[3B]` — `build_gen/generator.rs::BUILD_GEN_CACHE` Allocates `format!("{nb:?}")` Per Call, Misses Trait/Graph Hash Contents, Deep-Clones & Lacks Clear Hook
- **File:Line**: `v2/crates/sim-world/src/build_gen/generator.rs:18-92`
- **Sources**: `R5_X02:P2-05`, `R5_N08:P3-4`
- **Root Cause**: `game_data_cache_key` allocates `format!("{nb:?}")` on every lookup and hashes only trait keys & graph counts (omitting trait modifier values & node/edge payloads); `cached_cfg_and_traits` clones `(AllocatorConfig, Option<TraitEffects>)` on every hit; no clear helper exists for test/world isolation.
- **Fix Spec**: Store `(u64, Arc<AllocatorConfig>, Option<Arc<TraitEffects>>)` in `BUILD_GEN_CACHE`; recursively hash `DataVal`, trait modifier values, and graph node/edge digest with zero heap formatting; export `pub fn clear_build_gen_cache()`.

---

## P3 — Minor Parity, Lint Hygiene (`#[allow]` Elimination) & Test Coverage (`14`)

### Sub-Lane 3A (`9` P3s)

#### RC503-P3-01 `[3A]` — `compute_jump_bid` Missing `- 1e-9` Before `gmath::ceili`
- **File:Line**: `v2/crates/sim-world/src/auctions/bidding.rs:57-65`
- **Oracle**: `market_auctions.gd:766`
- **Sources**: `R5_N07:P3-01`
- **Root Cause**: Binary-inexact float products (e.g. `1100 * 1.30 = 1430.0000000000002`) round up by +1 (`1431` vs `1430`).
- **Fix Spec**: Subtract `1e-9` inside `gmath::ceili(...)` in both branches of `compute_jump_bid`.

#### RC503-P3-02 `[3A]` — Float Truncation (`as i64`) on `pay_holder_to` Returns & `map_production` `out`
- **File:Line**: `v2/crates/sim-world/src/auctions/clearing_settle.rs:315, 323, 364, 371, 392-393`, `v2/crates/sim-world/src/provinces/map_production.rs:642`
- **Sources**: `R5_N07:P3-02`, `R5_H07:P2-4` (truncation half), `R5_H07:P3-5` (`out as i64`)
- **Root Cause**: Direct `as i64` truncation under-reports integer legs by 1 if float arithmetic lands at `n - 1e-12`.
- **Fix Spec**: Replace all 7 `as i64` casts with `gmath::floori(x + 1e-6)`.

#### RC503-P3-03 `[3A]` — `settle_death` `<= 1e-6` Early-Return Leaves Sub-`1e-6` Dust on Dead NPCs
- **File:Line**: `v2/crates/sim-world/src/economy/world_money_late.rs:620, 626, 659`
- **Oracle**: `world_money.gd:1933` (`if rem <= 0.0: return`)
- **Sources**: `R5_N07:P3-03`, `R5_H07:P3-1`
- **Root Cause**: Early return at `<= 1e-6` leaves positive sub-`1e-6` dust on dead NPC slots (note: `ledger_gap` remains `0.0` per `sim-state/src/ledger/mod.rs:589-595`, but violates `dead_non_player_lt_nz == 0` and blocks `WorldDb::remove_person` once tightened).
- **Fix Spec**: Change `<= 1e-6` to `<= 0.0` at lines `626` and `659` (and `<= 1e-12` at line `620`).

#### RC503-P3-04 `[3A]` — `max_showcase_slots` Hardcoded `4/2/0` & Unmerged Stackable Tier-2 Items on Buy/Barter
- **File:Line**: `v2/crates/sim-world/src/economy/pavilion.rs:340-346, 417`, `v2/crates/sim-world/src/economy/barter.rs:368-371`
- **Oracle**: `market_pavilion.gd:330-342`, `market_barter.gd:215-225`
- **Sources**: `R5_N07:P3-04`
- **Root Cause**: `max_showcase_slots` hardcodes `4/2/0` instead of deriving max counts from `economy_config().showcase.slots`; `buy_showcase` and `barter_commit` transfer standalone records instead of merging identical stackable Tier-2 items.
- **Fix Spec**: Derive max slots from `economy_config().showcase.slots.get(place_kind)` (`counts.iter().max()`); merge stackable received items into matching inventory stacks.

#### RC503-P3-05 `[3A]` — `provinces_by_payer` Scans All `prov.places` Instead of Checking `prov.seat_place.sect_id` First
- **File:Line**: `v2/crates/sim-world/src/provinces/buildings.rs:348-365`
- **Oracle**: `province_buildings.gd:606-617`
- **Sources**: `R5_N07:P3-05`
- **Root Cause**: Scans all `prov.places` and falls back to `pl.holder`, risking billing the wrong sect when a province has multiple places or `holder != seat_place.sect_id`.
- **Fix Spec**: Resolve `prov.seat_place` first and inspect its `sect_id` before falling back to `region.holder`.

#### RC503-P3-06 `[3A]` — Production `unreachable!()` in `buildings.rs:178`, Same-Season `g+1` Upkeep Shift in `cave_abode_npc.rs:413-427` & Stale Doc Comment in `pavilion.rs:44`
- **File:Line**: `v2/crates/sim-world/src/provinces/buildings.rs:178`, `v2/crates/sim-world/src/provinces/cave_abode_npc.rs:413-427`, `v2/crates/sim-world/src/economy/pavilion.rs:44`
- **Oracle**: `cave_abode.gd:844-846`
- **Sources**: `R5_N07:P3-06`, `R5_H07:P3-4` (verified parts; `PROV_TOPO_CACHE` rejected as FP-04)
- **Root Cause**: Non-test `unreachable!()` at `buildings.rs:178`; `cave_abode_npc.rs:413-427` charges `g+1` upkeep on the same season `raise_cost` is paid (v1 bills current `g`, then increments `g += 1`); `pavilion.rs:44` says `"Bound/unbound Phù Bảo"` though bound items are rejected.
- **Fix Spec**: Refactor `normalize_buildings_map` via `if let Some(Value::Object(map)) = val` + `val.insert(Value::Object(...))` with zero `unreachable!()`; bill current-grade `up` in `cave_abode_npc::npc_season`; fix `pavilion.rs:44` doc comment to `"Unbound Phù Bảo"`.

#### RC503-P3-07 `[3A]` — `house_lots.rs:62-66` Returning Unsold Lot Reserve Missing `.min(house_reserve_of(v_app))` Cap
- **File:Line**: `v2/crates/sim-world/src/auctions/house_lots.rs:62-66`
- **Oracle**: `market_auctions.gd:603-609` (`mini(h_res, ret_res)`)
- **Sources**: `R5_H07:P2-5`
- **Root Cause**: Safe under current JSON (`0.80 < 0.90`), but missing the explicit `.min(house_reserve_of(v_app))` guard if tuning edits ever raise `returning_lot_reserve_mult`.
- **Fix Spec**: Wrap returning reserve in `.min(house_reserve_of(v_app))`.

#### RC503-P3-08 `[3A]` — `cargo_weight` Charges Weight `1` for `qty == 0` Stacks & Redundant `local_price` Call
- **File:Line**: `v2/crates/sim-world/src/economy/market_eval.rs:269`, `v2/crates/sim-world/src/economy/market_ops_quote.rs:154-164`
- **Sources**: `R5_H07:P3-2`
- **Root Cause**: `gmath::floori(it.qty.unwrap_or(1.0)).max(1)` turns `qty == 0.0` into weight `1`; `effective_shop_unit_price` calls `local_price` twice in the fallback branch.
- **Fix Spec**: Use `.max(0)` when `it.qty.is_some()` (skipping `qty <= 0.0` stacks) in `cargo_weight`, and bind `let lp = local_price(db, region_id, class_id);` once in `market_ops_quote.rs:154`.

#### RC503-P3-09 `[3A]` — Eliminate All 4 Unapproved `#[allow(clippy::too_many_arguments)]` Attributes in Sub-Lane 3A
- **File:Line**: `v2/crates/sim-world/src/economy/market_ops_quote.rs:135`, `v2/crates/sim-world/src/auctions/bidding_lots.rs:15`, `v2/crates/sim-world/src/auctions/house_lots.rs:16`, `v2/crates/sim-world/src/provinces/provinces_events.rs:162`
- **Sources**: `R5_H07:P3-5` (`too_many_arguments` part)
- **Root Cause**: Wave 12 hard requirement: **zero unapproved `#[allow(clippy::too_many_arguments)]`**.
- **Fix Spec**: Introduce small private request/context structs (`ShopUnitPriceReq<'a>`, `PopulateLotsCtx<'a>`, `ModRollCtx<'a>`) and delete all 4 `#[allow(clippy::too_many_arguments)]` attributes.

### Sub-Lane 3B (`5` P3s)

#### RC503-P3-10 `[3B]` — `ties_ops::notable` Omits `p.authored_rank` Check
- **File:Line**: `v2/crates/sim-world/src/ties/ties_ops.rs:281-297`
- **Oracle**: `ties_fast.gd:378`
- **Sources**: `R5_N08:P3-1`
- **Root Cause**: `notable()` omits `p.authored_rank.as_deref().is_some_and(|s| !s.is_empty())`.
- **Fix Spec**: Add `|| p.authored_rank.as_deref().is_some_and(|s| !s.is_empty())` to `ties_ops::notable`.

#### RC503-P3-11 `[3B]` — Eliminate All 3 Unapproved `#[allow(clippy::too_many_arguments)]` Attributes in Sub-Lane 3B
- **File:Line**: `v2/crates/sim-world/src/sects/members.rs:541`, `v2/crates/sim-world/src/ties/ties_ops_debt_feud.rs:54`, `v2/crates/sim-world/src/demographics/s2_intake.rs:172`
- **Sources**: `R5_H08:P3-1` (`too_many_arguments` part; test `unreachable!()` rejected as FP-05)
- **Root Cause**: Wave 12 hard requirement: **zero unapproved `#[allow(clippy::too_many_arguments)]`**.
- **Fix Spec**: Bundle parameters into `LearnManualReq<'a>` (preserving a thin wrapper if public callers exist or updating internal signature), `DebtWriteReq<'a>`, and `IntakeSpawnCtx<'a>`, and delete all 3 `#[allow(clippy::too_many_arguments)]` attributes.

#### RC503-P3-12 `[3B]` — `rating_bg_compile/service.rs:21` Hardcodes `RATING_DATA_VERSION` Instead of Reading `GameData`
- **File:Line**: `v2/crates/sim-world/src/rating_bg_compile/service.rs:21`
- **Live Data**: `assets/data/combat_rankings.json:4` (`"data_version": "f1ed872cbcf8b3be"`)
- **Sources**: `R5_H08:P3-3` (`sim-world` half)
- **Root Cause**: Matches live JSON today, but will silently drift on any `combat_rankings.json` data bump.
- **Fix Spec**: Store `data_version: String` on `RatingBgService` (defaulting to `RATING_DATA_VERSION`, overridden via `set_data_version(&gd.combat_rankings.data_version)` / constructor).

#### RC503-P3-13 `[3B]` — `build_gen` Hardcodes `AllocProfile::npc_default(realm_u, false)`
- **File:Line**: `v2/crates/sim-world/src/build_gen/generator.rs:169`, `v2/crates/sim-world/src/build_gen/mod.rs:51`
- **Oracle**: `build_generator.gd`
- **Sources**: `R5_N03:P3-05`
- **Root Cause**: Hardcodes `false` for the second flag (`has_build_arts`/keystones) instead of inspecting whether the NPC already has build arts or opened keystones.
- **Fix Spec**: Derive `has_build_arts` from the NPC's techniques/gear or existing keystones in `initial_open` matching `build_generator.gd`.

#### RC503-P3-14 `[3B]` — `tests/world_sects_ties.rs` Regression Gaps & Tight `759/780` LOC Headroom
- **File:Line**: `v2/crates/sim-world/tests/world_sects_ties.rs:298-303, 310-340, 591-594` (new `v2/crates/sim-world/tests/world_sects_ties_w12.rs`)
- **Sources**: `R5_N08:P3-5`, `R5_H08:P3-2`
- **Root Cause**: `world_sects_ties.rs` has only 21 lines below the 780-LOC cap, asserts `extras["former_sect_id"]` (locking in `RC503-P2-16`), misses `Holder::Npc(dead_player) == 0.0` (missing `RC503-P0-08`), misses `~season.kd_ids` + pair-only `prev` assertions (`RC503-P1-36`), and lacks regression tests for Wave 12 fixes.
- **Fix Spec**: Update the 3 existing assertions in `tests/world_sects_ties.rs` (staying `<= 770` LOC) and add a new `tests/world_sects_ties_w12.rs` covering `war_defense_mult`, `effective_war_odds`, `conclude_war` (`vassal`/`compact_enforce`), `resolve_wars` truce (`truce_count`), `diplomacy_action_gated`, `unspent_tree_points` post-stage-up/breakthrough, `sync_natal_pause`, and `pruning` typed `w_observer_state`/`w_world_ledgers`.

---

## Rejected False Positives (`8` Sub-Claims with Line-Level Proof)

| FP ID | Source Claim | Rejected Assertion | Line-Level Proof of Rejection |
|---|---|---|---|
| **FP-01** | `R5_H07:P2-3` (sub-claim 3) | `market_ops.rs:480-490` (`sell_lot`) preferring `it.value.or(it.v_q0)` is a bug vs `v_appraised`'s `v_q0.or(value)`. | v1 `item_factory.gd:2299-2307` (`value_of`) uses quality/age-adjusted `item.value` for Tier-1 market selling, whereas `v_q0` is the Q0 base reserved for Tier-2 `v_appraised` Option A. `sell_lot` is **correct v1 parity**. |
| **FP-02** | `R5_H08:P1-7` (sub-claim 2) | `RatingBgService::start_ratings_batch` (`service.rs:148-155`) executing synchronously is a P1 defect. | `v2/clippy.toml` bans `std::thread::spawn` in deterministic sim crates and `sim-world` compiles to `wasm32` (`v2/crates/sim-world/Cargo.toml:1-23`). Parallelism runs deterministically inside `sim-combat::ranking` via `rayon` (`--features parallel`), verified `1T==2T==16T` in `tests/world_sects_ties.rs:575-596`. |
| **FP-03** | `R5_H07:P1-1` (parenthetical) | `"truong_xa"` omission in `goods.rs:382` is "latent: not in live `crafting_diagrams.json`". | Live `assets/data/crafting_diagrams.json` DOES contain `"truong_xa"` (`has truong_xa: True`). This is a live Showcase leak (`RC503-P1-04`), not latent. |
| **FP-04** | `R5_H07:P3-4` (sub-claim 3) | `PROV_TOPO_CACHE` `static Mutex` (`provinces/provinces_topo.rs:17`) is a concurrency/hygiene concern. | `provinces_topo.rs:19-45` hashes `(len, next_id, max_hops, pid, id, is_settlement, neighbours)` into a full deterministic content signature and returns immutable `Arc<CachedProvTopo>`; `std::sync::Mutex` is allowed by `v2/clippy.toml`. |
| **FP-05** | `R5_H08:P3-1` (sub-claim 2) | Three test-only `unreachable!()` calls (`ties/mod.rs:53`, `pruning/events_auctions.rs:562-564`, `rating_bg_compile/service.rs:544-545`) are panic-hygiene issues. | All three sit strictly inside `#[cfg(test)]` modules where `v2/clippy.toml` explicitly sets `allow-panic-in-tests = true`. |
| **FP-06** | `R5_N08:P1-8` (sub-claim 4 partial) | `ties_ops::is_empty_record` (`ties_ops.rs:647-656`) fails to treat `{}` as empty for `pin` and `feud`. | Lines `648-655` already check `rec.pin.as_ref().and_then(Value::as_object).is_some_and(|m| !m.is_empty())` and identically for `rec.feud`. Only `rec.soft` and `rec.debt` (lines `656-657`) miss `{}` (captured in `RC503-P1-22`). |
| **FP-07** | `R5_N07:P3-03` (causal claim) | Dead-NPC `<= 1e-6` dust in `world_money_late.rs:626, 659` drifts `ledger_gap` over long runs. | `sim-state/src/ledger/mod.rs:589-595` (`total_m`) sums all `people_order` non-player slots including dead NPCs, so `ledger_gap` stays `0.0`. The real P3 defect (`RC503-P3-03`) is leaving `dead_non_player_lt_nz > 0` vs v1 `rem <= 0.0`. |
| **FP-08** | `R5_H07` checklist row 7 | "`cave_abode.rs` and `cave_abode_npc.rs` look clean (`effective_max_grade` enforced)". | Directly refuted by live code: `cave_abode.rs:378-382` panics `world_econ_auction_gp.rs:242` (`RC503-P0-03`), `effective_max_grade` at `cave_abode.rs:508` wrongly locks Cave Abodes at Grade 3 (`RC503-P1-05`), `cave_abode_npc.rs:190` corrupts `by_province` (`RC503-P1-06`), and `cave_abode_npc.rs:413-427` shifts raise upkeep (`RC503-P3-06`). |

---

## Cross-Crate Handoffs (Non-`sim-world` Items)

| Target Crate / Lane | Source IDs | Handoff Summary |
|---|---|---|
| **`sim-data`** (`RC5_01`) | `R5_N02:P0-1, P0-2`, `R5_X03:P0-02` | Optionally re-export `NpcTraitsRecord` and `HerbGroundEntry` at `sim-data/src/lib.rs` (note: `RC503-P0-01` and `RC503-P0-07` fix `sim-world` imports directly so `sim-world` does not block on `sim-data`). All other `R5_N02` findings (`P0-3, P0-4, P1-1, P1-4, P2-1..P2-4, P3-1..P3-4`) belong exclusively to `sim-data`/`sim-story`/`sim-session`. |
| **`sim-state`** (`RC5_02`) | `R5_H06:P0-1, P2-1, P2-2, P2-3, P3-1..P3-6`, `R5_X03:P0-01` | `ledger/batch.rs:66-69` (`on_settled` compile error); `world_db/setters.rs:165-169` (`remove_person` `1e-9`/`NaN` dust); `hydrate_godot/person.rs:239-301` (`milestone_founded_clan`, `signature_forged_item_name`); keep `import_tables_norm.rs:108-145` building-key convention (`kind -> id -> "{kind}#{n}"`) aligned with `RC503-P1-10`. |
| **`sim-rules`** (`RC5_02`) | `R5_X02:P0-01, P0-05, P1-01, P1-10, P2-04, P2-10, P3-01`, `R5_N03:P0-01, P0-02, P1-01, P1-02, P1-04, P2-01, P2-05, P2-06, P2-08, P3-01, P3-02, P3-04`, `R5_H03:P0-1, P1-1, P1-2, P2-5..P2-7, P3-1..P3-9` | `stat_sheet.rs:429` (`&key` E0425), `character/mod.rs` (`add_dan_doc`), `character/rules.rs:214` (double `comp_strength`), `stat_sheet.rs:698-719` (`way_held_effects` / `Nirvana`), `crafting/{alchemy,refinery}.rs`, `dao/{side_tree,way_glimpse}.rs`. |
| **`sim-combat`** (`RC5_02`) | `R5_H08:P2-4`, `R5_X02:P2-01, P2-07` | Document/assert `lo_id == a_id` contract in `ranking.rs:479-488` paired with `RC503-P1-37`; change 44 `&mut Constants` compiler signatures to `&Constants`; add `p.shrink_to_fit()` in `compile_sim_build_json`. |
| **`sim-story`** (`RC5_04`) | `R5_X03:P0-04..P0-07, P1-01, P1-03, P1-11, P1-13, P2-09, P3-03, P3-04`, `R5_N02:P0-3, P0-4, P1-1..P1-3`, `R5_H08:P3-3`, `R5_N08:P2-1` | `succession.rs:343-394` (`"mk:s*"` `MarketKey`, direct `is_player` mutation breaking `by_clan`, orphaned beast `owner_id`, `db.world.year`); `dynamic_ages_ruins.rs:280`, `effects_world.rs:94`, `quests/stages.rs:192` (`"mk:s*"` `MarketKey`); `cast_life/natal_sync.rs:76-82` (delegate to `sim_world::build_gen::sync_natal_pause` after `RC503-P1-34`); `story_facts.rs:534-538` (read typed `p.former_sect_id` after `RC503-P2-16`); `scenario_effects.rs:229-237` (route `"war"`/`"truce"` through `sim_world::sects::wars`); typed `w_storyteller_rules`/`ItemRecord`/`PlaceRecord.slot` reads; all `sim-story` compile errors. |
| **`sim-session`** (`RC5_05`) | `R5_H08:P1-4`, `R5_X03:P0-08, P0-09, P1-05..P1-11, P1-13, P2-02..P2-09, P3-01..P3-03`, `R5_X02:P0-02..P0-04, P0-06..P0-09, P1-01..P1-05, P1-07, P1-09, P1-11..P1-15, P2-02, P2-03, P2-06, P2-11, P3-02, P3-03`, `R5_N02:P1-2, P1-4, P1-5`, `R5_N03:P0-03..P0-05, P1-03..P1-05, P1-07..P1-09, P2-02, P2-04, P2-07, P3-03, P3-06`, `R5_H03:P2-1..P2-4` | `actions/sects.rs:230-335` (delegate `diplomacy_cmd` to `sim_world::sects::wars::diplomacy_action_gated_with_gd` instead of ad-hoc flat costs & ungated `diplomacy_action`); `worldgen.rs:79` & `ticker/runtime.rs:112` (call `init_sect_economy_from_gd(gd)`); `views/mod.rs:115-127` (`is_truce_active` countdown vs absolute season); `actions/world_misc_sect.rs:347-370` (`op_petition_thien_xu`); `god_mode/ops_world_sects.rs:463-685` (`op_found_sect`/`op_shatter_sect`); `actions/turn_cult_manuals.rs:64-85` (`refund_item_tree`/`reconcile_orphaned_item_trees`); `actions/turn_cult.rs:434-435` & `views/lifecycle_codex.rs:677` (typed `p.hoa_than_root_tier` matching `sim-world/src/pruning/dead_strangers.rs`); `actions/world_misc_auction.rs` fencing/Phù Bảo arbitrage; all `sim-session` compile & gameplay fixes. |

---

## Complete Raw-to-Root-Cause Traceability Matrix (`139` Raw Inputs -> `89` Root Causes + `50` Merged Duplicates)

| Source Report | Raw Finding ID | Raw Sev | Disposition | Consolidated ID | Sub-Lane |
|---|---|---|---|---|---|
| `R5_N07` | `P0-01` | P0 | Primary | `RC503-P0-02` | 3A |
| `R5_N07` | `P0-02` | P0 | Primary | `RC503-P0-03` | 3A |
| `R5_N07` | `P1-01` | P1 | Primary | `RC503-P1-01` | 3A |
| `R5_N07` | `P1-02` | P1 | Primary | `RC503-P1-02` | 3A |
| `R5_N07` | `P1-03` | P1 | Primary | `RC503-P1-03` | 3A |
| `R5_N07` | `P1-04` | P1 | Primary | `RC503-P1-04` | 3A |
| `R5_N07` | `P1-05` | P1 | Primary | `RC503-P1-05` | 3A |
| `R5_N07` | `P1-06` | P1 | Primary | `RC503-P1-07` | 3A |
| `R5_N07` | `P1-07` | P1 | Primary | `RC503-P1-08` | 3A |
| `R5_N07` | `P1-08` | P1 | Primary | `RC503-P1-09` | 3A |
| `R5_N07` | `P2-01` | P2 | Primary | `RC503-P2-01` | 3A |
| `R5_N07` | `P2-02` | P2 | Duplicate (elevated to P1) | `RC503-P1-10` | 3A |
| `R5_N07` | `P2-03` | P2 | Primary | `RC503-P2-02` | 3A |
| `R5_N07` | `P2-04` | P2 | Primary | `RC503-P2-03` | 3A |
| `R5_N07` | `P2-05` | P2 | Duplicate (elevated to P1) | `RC503-P1-11` | 3A |
| `R5_N07` | `P2-06` | P2 | Primary | `RC503-P2-04` | 3A |
| `R5_N07` | `P2-07` | P2 | Primary | `RC503-P2-05` | 3A |
| `R5_N07` | `P2-08` | P2 | Primary | `RC503-P2-06` | 3A |
| `R5_N07` | `P2-09` | P2 | Primary | `RC503-P2-07` | 3A |
| `R5_N07` | `P2-10` | P2 | Primary | `RC503-P2-08` | 3A |
| `R5_N07` | `P2-11` | P2 | Primary | `RC503-P2-09` | 3A |
| `R5_N07` | `P2-12` | P2 | Duplicate (elevated to P1) | `RC503-P1-12` | 3A |
| `R5_N07` | `P2-13` | P2 | Primary | `RC503-P2-10` | 3A |
| `R5_N07` | `P2-14` | P2 | Primary | `RC503-P2-11` | 3A |
| `R5_N07` | `P2-15` | P2 | Primary (+ flows -> `RC503-P1-13`) | `RC503-P2-12` | 3A |
| `R5_N07` | `P3-01` | P3 | Primary | `RC503-P3-01` | 3A |
| `R5_N07` | `P3-02` | P3 | Primary | `RC503-P3-02` | 3A |
| `R5_N07` | `P3-03` | P3 | Primary (causal FP-07 noted) | `RC503-P3-03` | 3A |
| `R5_N07` | `P3-04` | P3 | Primary | `RC503-P3-04` | 3A |
| `R5_N07` | `P3-05` | P3 | Primary | `RC503-P3-05` | 3A |
| `R5_N07` | `P3-06` | P3 | Primary | `RC503-P3-06` | 3A |
| `R5_H07` | `P0-1` | P0 | Duplicate | `RC503-P0-02` | 3A |
| `R5_H07` | `P1-1` | P1 | Duplicate (sub-claim FP-03) | `RC503-P1-04` | 3A |
| `R5_H07` | `P1-2` | P1 | Primary | `RC503-P1-10` | 3A |
| `R5_H07` | `P1-3` | P1 | Primary | `RC503-P1-13` | 3A |
| `R5_H07` | `P1-4` | P1 | Primary | `RC503-P1-11` | 3A |
| `R5_H07` | `P1-5` | P1 | Duplicate | `RC503-P1-07` | 3A |
| `R5_H07` | `P1-6` | P1 | Primary | `RC503-P1-12` | 3A |
| `R5_H07` | `P2-1` | P2 | Duplicate | `RC503-P2-09` | 3A |
| `R5_H07` | `P2-2` | P2 | Duplicate | `RC503-P2-12` | 3A |
| `R5_H07` | `P2-3` | P2 | Primary (sub-claim FP-01) | `RC503-P2-13` | 3A |
| `R5_H07` | `P2-4` | P2 | Duplicate (+ `RC503-P1-02`) | `RC503-P3-02` | 3A |
| `R5_H07` | `P2-5` | P2 | Primary (adjudicated P3) | `RC503-P3-07` | 3A |
| `R5_H07` | `P2-6` | P2 | Duplicate (+ `RC503-P2-04`) | `RC503-P2-05` | 3A |
| `R5_H07` | `P2-7` | P2 | Primary | `RC503-P2-14` | 3A |
| `R5_H07` | `P3-1` | P3 | Duplicate | `RC503-P3-03` | 3A |
| `R5_H07` | `P3-2` | P3 | Primary | `RC503-P3-08` | 3A |
| `R5_H07` | `P3-3` | P3 | Duplicate (elevated to P2) | `RC503-P2-10` | 3A |
| `R5_H07` | `P3-4` | P3 | Duplicate (sub-claim FP-04) | `RC503-P3-06` | 3A |
| `R5_H07` | `P3-5` | P3 | Primary (+ `out as i64` -> `RC503-P3-02`) | `RC503-P3-09` | 3A |
| `R5_N08` | `P0-1` | P0 | Primary | `RC503-P0-04` | 3B |
| `R5_N08` | `P0-2` | P0 | Primary | `RC503-P0-05` | 3B |
| `R5_N08` | `P0-3` | P0 | Primary | `RC503-P0-06` | 3B |
| `R5_N08` | `P0-4` | P0 | Primary | `RC503-P0-08` | 3B |
| `R5_N08` | `P0-5` | P0 | Primary | `RC503-P0-09` | 3B |
| `R5_N08` | `P1-1` | P1 | Primary | `RC503-P1-14` | 3B |
| `R5_N08` | `P1-2` | P1 | Primary | `RC503-P1-15` | 3B |
| `R5_N08` | `P1-3` | P1 | Primary | `RC503-P1-16` | 3B |
| `R5_N08` | `P1-4` | P1 | Primary | `RC503-P1-17` | 3B |
| `R5_N08` | `P1-5` | P1 | Primary | `RC503-P1-18` | 3B |
| `R5_N08` | `P1-6` | P1 | Primary | `RC503-P1-20` | 3B |
| `R5_N08` | `P1-7` | P1 | Primary | `RC503-P1-21` | 3B |
| `R5_N08` | `P1-8` | P1 | Primary (sub-claim FP-06) | `RC503-P1-22` | 3B |
| `R5_N08` | `P1-9` | P1 | Primary | `RC503-P1-23` | 3B |
| `R5_N08` | `P1-10` | P1 | Primary | `RC503-P1-24` | 3B |
| `R5_N08` | `P1-11` | P1 | Primary | `RC503-P1-25` | 3B |
| `R5_N08` | `P1-12` | P1 | Primary | `RC503-P1-26` | 3B |
| `R5_N08` | `P1-13` | P1 | Primary | `RC503-P1-27` | 3B |
| `R5_N08` | `P1-14` | P1 | Primary | `RC503-P1-28` | 3B |
| `R5_N08` | `P1-15` | P1 | Primary | `RC503-P1-29` | 3B |
| `R5_N08` | `P1-16` | P1 | Primary | `RC503-P1-30` | 3B |
| `R5_N08` | `P1-17` | P1 | Primary | `RC503-P1-31` | 3B |
| `R5_N08` | `P1-18` | P1 | Primary | `RC503-P1-32` | 3B |
| `R5_N08` | `P1-19` | P1 | Primary | `RC503-P1-33` | 3B |
| `R5_N08` | `P1-20` | P1 | Primary | `RC503-P1-34` | 3B |
| `R5_N08` | `P1-21` | P1 | Primary | `RC503-P1-36` | 3B |
| `R5_N08` | `P2-1` | P2 | Primary | `RC503-P2-16` | 3B |
| `R5_N08` | `P2-2` | P2 | Primary | `RC503-P2-17` | 3B |
| `R5_N08` | `P2-3` | P2 | Primary | `RC503-P2-18` | 3B |
| `R5_N08` | `P2-4` | P2 | Primary | `RC503-P2-19` | 3B |
| `R5_N08` | `P2-5` | P2 | Primary | `RC503-P2-20` | 3B |
| `R5_N08` | `P2-6` | P2 | Primary | `RC503-P2-21` | 3B |
| `R5_N08` | `P2-7` | P2 | Primary | `RC503-P2-22` | 3B |
| `R5_N08` | `P2-8` | P2 | Primary | `RC503-P2-24` | 3B |
| `R5_N08` | `P2-9` | P2 | Primary | `RC503-P2-25` | 3B |
| `R5_N08` | `P2-10` | P2 | Primary | `RC503-P2-27` | 3B |
| `R5_N08` | `P2-11` | P2 | Primary | `RC503-P2-28` | 3B |
| `R5_N08` | `P3-1` | P3 | Primary | `RC503-P3-10` | 3B |
| `R5_N08` | `P3-2` | P3 | Primary (elevated to P2) | `RC503-P2-26` | 3B |
| `R5_N08` | `P3-3` | P3 | Duplicate (+ `RC503-P1-34`) | `RC503-P1-37` | 3B |
| `R5_N08` | `P3-4` | P3 | Duplicate | `RC503-P2-29` | 3B |
| `R5_N08` | `P3-5` | P3 | Primary | `RC503-P3-14` | 3B |
| `R5_H08` | `P0-1` | P0 | Duplicate | `RC503-P0-04` | 3B |
| `R5_H08` | `P0-2` | P0 | Duplicate | `RC503-P0-05` | 3B |
| `R5_H08` | `P1-1` | P1 | Primary | `RC503-P1-19` | 3B |
| `R5_H08` | `P1-2` | P1 | Duplicate | `RC503-P1-15` | 3B |
| `R5_H08` | `P1-3` | P1 | Duplicate (+ `RC503-P1-14`) | `RC503-P1-20` | 3B |
| `R5_H08` | `P1-4` | P1 | Duplicate (+ `sim-session` handoff) | `RC503-P1-21` | 3B |
| `R5_H08` | `P1-5` | P1 | Duplicate | `RC503-P1-33` | 3B |
| `R5_H08` | `P1-6` | P1 | Duplicate | `RC503-P1-17` | 3B |
| `R5_H08` | `P1-7` | P1 | Primary (+ budget -> `RC503-P1-36`, sync FP-02) | `RC503-P1-37` | 3B |
| `R5_H08` | `P2-1` | P2 | Duplicate | `RC503-P1-23` | 3B |
| `R5_H08` | `P2-2` | P2 | Primary (+ reloc -> `RC503-P1-24`) | `RC503-P2-23` | 3B |
| `R5_H08` | `P2-3` | P2 | Duplicate | `RC503-P1-34` | 3B |
| `R5_H08` | `P2-4` | P2 | Duplicate (+ `sim-combat` handoff) | `RC503-P1-37` | 3B |
| `R5_H08` | `P2-5` | P2 | Duplicate (+ `RC503-P2-22`) | `RC503-P2-21` | 3B |
| `R5_H08` | `P2-6` | P2 | Duplicate (+ `RC503-P0-09`, `RC503-P2-20`) | `RC503-P1-18` | 3B |
| `R5_H08` | `P2-7` | P2 | Duplicate (+ `RC503-P1-27`, `P2-24`, `P2-25`) | `RC503-P2-26` | 3B |
| `R5_H08` | `P2-8` | P2 | Duplicate | `RC503-P1-30` | 3B |
| `R5_H08` | `P3-1` | P3 | Primary (test `unreachable!()` FP-05) | `RC503-P3-11` | 3B |
| `R5_H08` | `P3-2` | P3 | Duplicate | `RC503-P3-14` | 3B |
| `R5_H08` | `P3-3` | P3 | Primary (+ `sim-story` handoff) | `RC503-P3-12` | 3B |
| `R5_X02` | `P1-06` | P1 | Duplicate | `RC503-P1-33` | 3B |
| `R5_X02` | `P1-08` | P1 | Primary | `RC503-P1-35` | 3B |
| `R5_X02` | `P2-05` | P2 | Primary | `RC503-P2-29` | 3B |
| `R5_X02` | `P2-08` | P2 | Duplicate | `RC503-P1-34` | 3B |
| `R5_X02` | `P2-09` | P2 | Duplicate | `RC503-P2-28` | 3B |
| `R5_X03` | `P0-02` | P0 | Duplicate (covers `RC503-P0-01` & `P0-07`) | `RC503-P0-01` | 3A/3B |
| `R5_X03` | `P0-03` | P0 | Duplicate | `RC503-P0-04` | 3B |
| `R5_X03` | `P1-01` | P1 | Duplicate (+ `sim-story` handoff) | `RC503-P1-14` | 3B |
| `R5_X03` | `P1-02` | P1 | Duplicate | `RC503-P0-02` | 3A |
| `R5_X03` | `P1-03` | P1 | Duplicate (+ `sim-story` handoff) | `RC503-P0-08` | 3B |
| `R5_X03` | `P1-04` | P1 | Primary (+ 3B -> `RC503-P1-24`) | `RC503-P1-06` | 3A |
| `R5_X03` | `P1-12` | P1 | Duplicate | `RC503-P1-15` | 3B |
| `R5_X03` | `P1-13` | P1 | Duplicate (+ `sim-story`/`sim-session` handoff) | `RC503-P1-29` | 3B |
| `R5_X03` | `P2-01` | P2 | Primary | `RC503-P2-15` | 3A |
| `R5_X03` | `P2-02` | P2 | Duplicate (+ `sim-session` handoff) | `RC503-P2-22` | 3B |
| `R5_X03` | `P2-07` | P2 | Duplicate (+ `sim-session` handoff) | `RC503-P2-02` | 3A |
| `R5_X03` | `P2-09` | P2 | Duplicate (+ `sim-story`/`sim-session` handoff) | `RC503-P2-08` | 3A |
| `R5_N02` | `P0-1` | P0 | Primary (+ `sim-data` handoff) | `RC503-P0-07` | 3B |
| `R5_N02` | `P0-2` | P0 | Primary (+ `sim-data` handoff) | `RC503-P0-01` | 3A |
| `R5_N02` | `P1-2` | P1 | Duplicate (+ `sim-story`/`sim-session` handoff) | `RC503-P2-16` | 3B |
| `R5_N02` | `P1-3` | P1 | Duplicate (+ `sim-story` handoff) | `RC503-P1-29` | 3B |
| `R5_N02` | `P1-5` | P1 | Duplicate (+ `sim-session` handoff) | `RC503-P2-08` | 3A |
| `R5_N03` | `P1-06` | P1 | Duplicate | `RC503-P1-33` | 3B |
| `R5_N03` | `P2-03` | P2 | Duplicate | `RC503-P1-35` | 3B |
| `R5_N03` | `P3-05` | P3 | Primary | `RC503-P3-13` | 3B |
| `R5_H03` | `P1-3` | P1 | Duplicate | `RC503-P1-33` | 3B |
| `R5_H06` | `P2-3` | P2 | Duplicate (+ 3B `works.rs` -> `RC503-P0-09`, `sim-state` handoff) | `RC503-P1-10` | 3A |
