RAW_INPUT: P0=7 P1=55 P2=55 P3=23
ROOT_CAUSES: P0=6 P1=42 P2=39 P3=14 FALSE_POSITIVES=2 DUPLICATES_MERGED=37

# Round 6 Consolidated Root-Cause Audit — Lane `RC6_03` (`sim-world`)

- **Scope**: `v2/crates/sim-world/**` (all `src/**` and `tests/**`).
- **Interrogated Inputs (10 reports)**:
  - **Primary (`sim-world`)**: `R6_N07.md` (25), `R6_H07.md` (39), `R6_N08.md` (25), `R6_H08.md` (38) — **127** raw findings.
  - **Cross-Cutting (`sim-world` defect slices)**: `R6_X02.md` (1), `R6_X03.md` (4), `R6_N02.md` (0 direct; 2 handoffs), `R6_N03.md` (5), `R6_H03.md` (1), `R6_N20.md` (2) — **13** raw findings.
  - **Total In-Scope `RAW_INPUT`**: `7 P0 + 55 P1 + 55 P2 + 23 P3 = 140`.
  - **Accounting Identity**: `101 ROOT_CAUSES (6 P0 + 42 P1 + 39 P2 + 14 P3) + 2 FALSE_POSITIVES + 37 DUPLICATES_MERGED = 140` (exact 1:1 reconciliation; see Appendix A).
- **Verification Basis**: Every finding was verified directly against live `v2/crates/sim-world/**`, live `assets/data/*.json`, live `v2/crates/sim-rules/**` & `sim-data/**`, and v1 oracle `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\`.

---

## 1. Executive Summary & `[REGRESSION]` vs `[PRE-EXISTING]` Breakdown

| Severity | `[REGRESSION]` | `[PRE-EXISTING]` | Verified Total | Lane `3A` | Lane `3B` |
|---|---:|---:|---:|---:|---:|
| **P0** | 3 | 3 | **6** | 3 | 3 |
| **P1** | 23 | 19 | **42** | 14 | 28 |
| **P2** | 23 | 16 | **39** | 19 | 20 |
| **P3** | 4 | 10 | **14** | 9 | 5 |
| **Total** | **53** | **48** | **101** | **45** | **56** |

### Strict Wave 13 Disjoint Sub-Lane Partition (ZERO Shared Files)

| Sub-Lane | Exclusive File Boundary | Verified RCs | Unique Touched Files | Overlap |
|---|---|---:|---:|---:|
| **`3A`** | `economy/**`, `auctions/**`, `provinces/**`, `bilingual.rs`, `tests/world_econ_*.rs` | **45** (`3 P0, 14 P1, 19 P2, 9 P3`) | 32 | **0** |
| **`3B`** | `sects/**`, `ties/**`, `demographics/**`, `pruning/**`, `build_gen/**`, `rating_bg_compile/**`, `tests/world_sects_ties*.rs` | **56** (`3 P0, 28 P1, 20 P2, 5 P3`) | 37 | **0** |

### Severity Re-Ratings During Interrogation
- **Upgraded**: `R6_H07:P1-01` & `P1-02` merged into `P0` (`RC6-03-P0-01` double-`access` multiplication); `R6_H07:P1-06` merged into `P0` (`RC6-03-P0-03` remote arbitrage); `R6_N08:P1-03` & `R6_H08:P1-2` merged into `P0` (`RC6-03-P0-04` `works::build_best`); `R6_N07:P2-6` & `R6_H07:P2-06` merged into `P1` (`RC6-03-P1-14`, aligned with `R6_X02:P1-10` Dao Do point leak); `R6_N07:P3-3` merged with `R6_H07:P2-16` at `P2` (`RC6-03-P2-18`); `R6_H07:P3-10` merged with `R6_X03:X03-19` at `P2` (`RC6-03-P2-15`).
- **Downgraded**: `R6_H08:P1-13` downgraded to `P2` (`RC6-03-P2-27`: cross-crate `sim-data` `SectRecord.lineage_elements: Vec<String>` presence edge case; 0 occurrences in `assets/data/sects*.json`); `R6_H08:P1-14` merged with `R6_N08:P3-03` & `R6_H08:P3-4` at `P3` (`RC6-03-P3-10`: live `combat_rankings.json` sets `panel_budget_share = 0.5`; `0.0` only occurs under custom override).

---

## 2. Rejected False Positives & Contradiction Resolution

| ID | Raw Source | Verdict | Live Code & v1 Oracle Proof |
|---|---|---|---|
| **FP-01** | `R6_H07:P2-10` | **REJECTED (FALSE POSITIVE)** | Claimed `provinces/great_projects_tick.rs:395` should multiply non-sect monument upkeep by `(1.0 - goods_frac)`. **Oracle proof**: `great_projects_catalog.gd:1177-1190` (`upkeep_player_ground`) and `great_projects_sim.gd:1556-1595` (`bill_player_own_ground_upkeep`) bill non-sect player-owned monuments **100% cash** via `MoneyLedger.player_pay(..., "burn_great_project")` with zero `goods_frac` split (`goods_frac` applies strictly to sect treasuries in `upkeep_bills_by_sect`). Applying `goods_frac` would introduce a v1 parity bug. *(Note: `great_projects_tick.rs:395` separately omits `tho_upkeep_cut_per_purity` and rounds with `floor(due+0.5)` instead of `ceil`; track under `RC6-03-P1-07`/`great_projects` follow-up without adding `goods_frac`.)* |
| **FP-02** | `R6_H07:P3-09` | **REJECTED (FALSE POSITIVE)** | Claimed `economy/world_money_late.rs:618-624` (`settle_death`) routing sub-1-LT fractional player-inheritance dust to sect/burn is a defect. **Oracle proof**: `world_money.gd:1919-1934` performs the exact same transfer (`who -> MoneyLedger.PLAYER`, returning early only if `money.balance(who) <= 1e-6`, then falling through residual `< 1.0` LT fractional dust to `sect:<sid>` or `heirless` burn so dead NPC balances never strand). `1e-12` vs `1e-6` is strictly tighter conservation. |
| **SUB-FP-01** *(Rejected Sub-Claim inside `R6_H08:P2-11`)* | `R6_H08:P2-11` vs `R6_N08:P2-05` | **INVERTED CLAIM REJECTED** (valid `w_world_ledgers`/`data_prot` parts merged into `RC6-03-P2-33`) | `R6_H08:P2-11` demanded adding `p.observer_watched == Some(true)` into Winter `compact_dead_cast_records`, directly contradicting `R6_N08:P2-05`. **Oracle proof**: `world_ticker_pruning.gd:1271-1285` explicitly forbids reading `observer_watched` or `w_observer_state` in Winter `compact_dead_cast_records` (*"regardless of `observer_watched` so Winter never stamps `cast_compacted=true` before Spring can stub it to `compacted=true` (preserving watchlist invariance...)"*, ADR-0002 / ADR-0017). **Verdict**: `R6_N08:P2-05` WINS; `3B` MUST remove `w_observer_state` from Winter `protected` (`pruning/mod.rs:193-209,301`) and MUST NOT add `observer_watched` to Winter. |

> **Nuance Callout on `R6_H08:P2-12` (merged into `RC6-03-P1-35`)**: In `world_ticker_pruning.gd:1906-1934`, oracle uses `_is_truthy(data.get("tier"|"id"|"milestone_id"))` **strictly** inside `_FAST_PRUNE_AGENCY_EVENT_TYPES` / `_is_expiring_rel_lull_cast_life` (L1906-1915), while non-agency events (L1925-1934) intentionally use key presence `data.has("tier") or data.has("id") or data.has("milestone_id")`. Lane `3B` must mirror that exact split.

---

## 3. Cross-Worker Swarm Interface Contract Table (`3A` ↔ `3B` ↔ `sim-story` ↔ `sim-session` ↔ `sim-data`)

Every Wave 13 worker MUST honor these frozen ABI/schema contracts so `3A`, `3B`, and sibling crate lanes compile and integrate with zero merge conflicts or split-brains.

| # | Contract Seam | Producer / Authority | Consumers | Frozen Invariant / Exact Schema |
|---|---|---|---|---|
| **C-01** | `prov_cache.reg_val_by_class` single-`access` invariant | **`3A`** `provinces/provinces_season.rs:584` (`ProvinceSeasonCache`) | **`3A`** `economy/world_economy.rs:425`, `world_economy_cal.rs:45,95`, `world_money_late.rs:146`; **`sim-session`** `world_ticker` | `reg_val_by_class[rid][cid]` stores **RAW UNSCALED** regional production value (`sum(adj_v)` **without** multiplying by `access`). All three consumers (`world_economy.rs`, `world_economy_cal.rs`, `world_money_late.rs`) multiply by `access` **exactly once** (matching oracle `world_economy.gd:760,1152`). Remove the `if prov_cache.is_some()` branch skip in `world_economy.rs:425` once `provinces_season.rs:584` stores raw `adj_v`. |
| **C-02** | `works::build_best` & `SectEconomyConfig` (`desert_share`, `free_level`) | **`3B`** `sects/works.rs`, `sects/economy.rs` | **`3A`** `economy/world_money.rs:416`, `world_money_late.rs:558`, `provinces/buildings.rs:584`, `provinces/great_projects_sim.rs:148` | 1. **`3B`** preserves `pub fn sect_economy_config_current() -> Arc<SectEconomyConfig>` (fixing `cache_key` to hash `pay_by_state` with 64-bit FNV) AND adds `pub fn build_best_with_gd(cfg: &SectEconomyConfig, gd: Option<&GameData>, db: &mut WorldDb, sid: SectId, track: &str, budget: f64, year: i32, season: u32, member_count: usize) -> SimResult<WorkBuildOutcome>` while keeping existing `pub fn build_best(...)` delegating with `gd = None`. 2. **`3A`** reads `sect_economy_config_current().desert_share` in `world_money.rs:416`, replaces `sect_economy_config()` with `sect_economy_config_current()` in `buildings.rs:584` & `great_projects_sim.rs:148`, and calls `works::build_best` when `invest_track == "holdings"` in `world_money_late.rs:558`. **Zero shared file edits.** |
| **C-03** | `cave_abode` schema (`qi.abode`, `qi.layer1`, `works`, `dormant`) | **`3A`** `provinces/cave_abode.rs`, `provinces/cave_abode_npc.rs` | **`3B`** `demographics/beasts.rs:550-577`; **`sim-session`** `actions/economy_abode.rs` (`OpenAbode`), `views/fight_compile_sheet.rs` | `PlaceRecord.qi` is a JSON object with: `abode`: `{grade: i64, owner_id: String, pending: i64, paid_this_season: bool, unpaid_seasons: i64, dormant: Vec<String>}`; `works`: `{ "beast_pen": { level: i64, ... } }` (key `"beast_pen"`, **NOT** `"w:beast_pen"`); `layer1`: personal home array density (excluded from shared `place_density_q`). `3B` (`beasts.rs`) checks `works["beast_pen"].level >= 1` and `!"beast_pen" in dormant` (no `abode_grade >= 2` fallback). `sim-session` (`OpenAbode`) must delegate to `sim_world::provinces::cave_abode::claim_abode` instead of writing `qi["abode"] = "p1"`. |
| **C-04** | `co_residing` Dao Lu relocation & UI state | **`3B`** `ties/tie_tick.rs:419` (canonical oracle key) | **`sim-story`** `interaction/service.rs:403,416`; **`sim-session`** `actions/story_life.rs:35`, `views/story.rs:630-637`, `views/character.rs:205` | Canonical persistent key (matching `ties.gd:1314` & `tie_tick.gd:795`) is **`person.extras["co_residing_with"] = Value::String(partner_id)`** (removed on separate). **`3B`** keeps `tie_tick.rs:419` reading `extras["co_residing_with"]` (and may also clear stale `extras["co_residing"]` on `dao_lu` death/breakup). **`sim-story`** (`co_reside_dao_lu`) and **`sim-session`** (`co_reside_dao_lu_cmd`, `views/story.rs`, `views/character.rs`) MUST write/read `extras["co_residing_with"]` instead of `extras["co_residing"]` bool or `same_home \|\| same_loc`. |
| **C-05** | `build_gen` `AllocProfile` & `allocate_npc_build` frozen seam | **`3B`** `build_gen/generator.rs`, `build_gen/mod.rs`, `build_gen/alloc_profile.rs` (new split) | **`sim-story`** (`allocate_npc_build` caller); **`sim-rules`** `dao::allocator::{AllocProfile, AllocatorInput}` | `pub fn allocate_npc_build(graph, open_ids, points, root, realm_index, gd, op_cap) -> AllocPlan` keeps its exact frozen signature for `sim-story` (fixing its `has_initial_keystone` check internally). Full NPC build gen (`generate_npc_build_cached`) constructs `AllocProfile` via `build_alloc_profile(db, person, graph, gd, is_authored)` populating `PROF_ACTIVE \| PROF_HAS_BUILD_ARTS \| PROF_LIMIT_ONE_KEYSTONE`, `PROF_FORBID_KEYSTONES` (non-authored `< realm 2`), `PROF_BOOST_SYNERGY_KS` (`realm >= 2 && !has_initial_keystone`), `active_tags`, `dmg_tags`, `art_els`, `art_entries`, and `PROF_CLOSED_*` flags (`build_generator.gd:2560-2843`). |
| **C-06** | `rating_bg_compile` `T-1` lag batch & snapshot `sig` contract | **`3B`** `rating_bg_compile/service.rs`, `rating_bg_compile/season_batch.rs` | **`sim-combat`** `ranking::PanelJobIn`; **`sim-session`** `WorldTicker` ratings orchestration | `SeasonBatchResult` / `PanelJobIn` carries snapshot-time `panel_sigs: Vec<String>`, `panel_realms: Vec<i64>`, `panel_panels_before: Vec<i64>`, and `panel_max_fights: Vec<usize>` (or derived per-panel from `coarse`/ladder bounds). `roll_ratings_into_db` MUST skip any panel whose `rec.realm != snap_realm`, `rec.state == "gone"`, or `rec.panels != snap_panels_before`, MUST stamp snapshot-time `sig` (never commit-time live `sig`), and MUST reset stale `prev`/`prev_realm` on previously-dirty untouched fighters (`rating_service.gd:1952-2035`). |
| **C-07** | `sect` branch-hall join & rotating `treasury_stock_for` | **`3B`** `sects/members.rs:208-221`, `sects/economy.rs` (or `sects/economy_treasury.rs`) | **`sim-session`** `actions/sects.rs:36-53`, `views/world.rs:219-247`; **`web`** `sect/route.tsx:136-144`, `SectTreasuryShop.tsx` | 1. **Branch-hall join**: `join_sect` accepts `loc_id` when `loc_id == sect.hq_place_id` **OR** `place.hall_of == Some(sect.key)` **OR** `(place.kind == "sect_hall" && place.holder == Some(sect.id))`, aligning `sim-world` with `actions/sects.rs:38-45` & `sect/route.tsx:136-144` *(note: intentional v2 extension over v1 HQ-only `sect_members.gd:658`)*. 2. **Treasury stock**: `3B` exports `pub fn treasury_stock_for(sect: &SectRecord, abs_season: i64, gd: &GameData, db: &WorldDb) -> Vec<TreasuryStockEntry>` mirroring `sect_economy.gd:733-840`; `sim-session/views/world.rs:219-247` consumes it to populate `SectView.treasury_shop`. |
| **C-08** | `w_clock["season"]` = `abs_season` vs `season_i` (`0..=3`) | **`3A`** `economy/mod.rs:63-69` (`s1_begin_season`) | **`3B`** `ties/ties_ops_debt_feud.rs:192`; **`sim-story`** `abs_season_of_db`; **`sim-session`** `worldgen_history_events.rs` | `w_clock["season"]` is **ALWAYS** `abs_season` (`year * 4 + season_i`, e.g. `4808`); `w_clock["season_i"]` is `0..=3`; `w_clock["year"]` is `year`. `3A` & `3B` stay canonical; `sim-story` (`X03-01`) and `sim-session` (`X03-23`) fix their reader/writer in Cross-Crate Handoffs. |
| **C-09** | `claim:<place>:<pid>`, `refund_departed_item_tree`, `observer_watched` | **`3A`** `auctions/pool.rs:28`, `economy/outbound.rs`; **`3B`** `demographics/duels.rs`, `pruning/mod.rs` | **`sim-session`** `views/world_market.rs`, `actions/observer.rs`; **`sim-rules`** `dao::side_tree::refund_item_tree` | 1. Place-scoped claim boxes use `claim:<place_id>:<person_id>` (auction global fallback `claim:<person_id>`). 2. All outbound transfers (`barter_commit`, `consign_auction_item`, `consume_sold_item`, `pawn_item_desk`) call `refund_departed_item_tree` via `sim_rules::dao::side_tree`. 3. `observer_watched == Some(true)` is checked in `duels.rs:333` & Spring `pruning/mod.rs` (NEVER in Winter `compact_dead_cast_records`, ADR-0002/0017). |
| **C-10** | `SectRecord.lineage_elements` empty vs omitted | **`sim-data`** `records_entities_item_sect.rs:239` | **`3B`** `demographics/admission.rs:88-93` | In `sim-data`, `SectRecord.lineage_elements` is currently `Vec<String>`, conflating omitted vs explicit `[]`. Until `sim-data` changes it to `Option<Vec<String>>` (or tracks presence), `3B` checks `sect.extras.get("lineage_elements")` when `sect.lineage_elements.is_empty()` before falling through to `sect.leans` (`sect_admission.gd:26-38`). |

---

## 4. Lane `3A` Verified Root Causes (`45` total: `3 P0`, `14 P1`, `19 P2`, `9 P3`)

**Exclusive Writable Scope**: `v2/crates/sim-world/src/{economy/**, auctions/**, provinces/**, bilingual.rs}`, `v2/crates/sim-world/tests/world_econ_*.rs`.

### Lane `3A` — P0 (`3`: `1 [REGRESSION]`, `2 [PRE-EXISTING]`)

- **`RC6-03-P0-01` `[P0]` `[REGRESSION]`** *(merges `R6_N07:P0-1`, `R6_H07:P1-01`, `R6_H07:P1-02`)* — **Double `access` multiplication on `prov_cache.reg_val_by_class` corrupts `S7a_money` sect `goods_income`/`kind_due` AND `S7_economy` market calibration**
  - **Locations**: `src/provinces/provinces_season.rs:584`, `src/economy/world_money_late.rs:146`, `src/economy/world_economy_cal.rs:45,95`, `src/economy/world_economy.rs:425`.
  - **Proof**: `provinces_season.rs:584` inserts `adj_v * access` into `reg_val_by_class`. `world_economy.rs:425` skips multiplying by `*acc` when `prov_cache.is_some()`, but `world_money_late.rs:146` (`raw * acc`) and `world_economy_cal.rs:45,95` (`* *acc`) unconditionally multiply again -> `access^2` collapse on low-access regions. Oracle `world_economy.gd:760,1152` stores raw unscaled `adj_v` and multiplies by `access` once at consumption.
  - **Fix Spec**: Store raw unscaled `adj_v` in `provinces_season.rs:584` (Contract **C-01**); remove the `prov_cache.is_some()` skip in `world_economy.rs:425` so all three consumers multiply by `access` exactly once.

- **`RC6-03-P0-02` `[P0]` `[PRE-EXISTING]`** *(merges `R6_N07:P0-2`, `R6_H07:P2-17`)* — **Auction NPC bidding assigns flat `1.35 * V_app` WTP to every finalist, ignoring provenance anti-flip caps, `max_uses` cap, realm usability, `g_eval`/`fit_raw` gates on `sect_support`, and sect `status`/`state`**
  - **Locations**: `src/auctions/bidding.rs:137-180` (`select_lot_finalists_from_pool`).
  - **Proof**: Live `bidding.rs:137-180` computes flat `wtp_cap = floori(v_app * bid_cap)` for every pool member without checking `provenance_resale_cap` (`0.55`), `max_uses_upgrade_cap` (`0.79`), `fodder_mult_base` (`0.55`) + `collector_bonus` (`0.25`), `max_possible_v_npc < reserve`, `g_eval > 0 && fit_raw >= 0` gating on `sect_support`, or `sect.status == "active" && sect.state != "strained"|"collapsing"` (oracle `market_auctions_bidding.gd:945-1020`).
  - **Fix Spec**: Extract WTP/finalist evaluation into `src/auctions/bidding_wtp.rs` (keeps `bidding.rs` `<= 780` LOC), porting `provenance_resale_cap`, `max_uses_upgrade_cap`, realm usability/fodder caps, `g_eval`/`fit_raw` gating for `s_sup`, active/non-strained sect check, and `wtp_eff >= reserve` pre-filter.

- **`RC6-03-P0-03` `[P0]` `[PRE-EXISTING]`** *(merges `R6_N07:P0-3`, `R6_H07:P1-06`)* — **Missing co-location (`location_id == place_id`) and liveness (`alive`) guards in `bulk_sell`, `pawn_item_desk`, `consign_auction_item`, `bulk_buy`, `buy_showcase`, and `validate_outbound_item`**
  - **Locations**: `src/economy/market_ops.rs:145-160,274-305`, `src/economy/pavilion.rs:55-68,483`, `src/economy/outbound.rs:124-168`, `src/auctions/mod.rs:101-126`.
  - **Proof**: Direct API calls allow dead actors and off-continent actors (`location_id != place_id`) to sell, pawn, consign, and buy remotely without travel or alive checks.
  - **Fix Spec**: Enforce `person.alive` and `person.location_id.as_deref() == Some(place_id)` in `validate_outbound_item`, `bulk_sell`, `pawn_item_desk`, `consign_auction_item`, `bulk_buy`, and `buy_showcase` (preserving `wrong_location` / `dead_actor` error codes).

### Lane `3A` — P1 (`14`: `8 [REGRESSION]`, `6 [PRE-EXISTING]`)

- **`RC6-03-P1-01` `[P1]` `[REGRESSION]`** *(merges `R6_N07:P1-1`, `R6_H07:P1-05`, `R6_H07:P3-12`)* — **`cave_abode::raise_abode` omits `abode.pending > 0`, presence, and `effective_max_grade` guards; dead `"claim_season": true`; `s6_abode` never bills player abode upkeep/fade**
  - **Locations**: `src/provinces/cave_abode.rs:432,449-535`, `src/provinces/cave_abode_npc.rs`.
  - **Proof**: `raise_abode` allows repeated charging while `pending > 0`, allows remote raises, clamps against global `max_grade` (`7`) instead of `effective_max_grade(place)` (contradicting its own doc comment), writes unused `"claim_season": true`, and `s6_abode` never processes player abode upkeep/fade (`cave_abode.gd`).
  - **Fix Spec**: Gate `raise_abode` on `pending == 0`, actor presence (`location_id == place_id`), and `target <= effective_max_grade(place)`; wire player abode upkeep/fade into seasonal `s6_abode` step and remove dead `claim_season`.

- **`RC6-03-P1-02` `[P1]` `[PRE-EXISTING]`** *(merges `R6_N07:P1-2`, `R6_H07:P2-01`)* — **Sub-1 LT micro-sale stone-printing exploit in `quote_sell_lots` on every live market (`place_demand == Some`), masked by false-green test**
  - **Locations**: `src/economy/market_ops_quote.rs:247-255`, `src/economy/market_ops_tests.rs:191,226`.
  - **Proof**: `quote_sell_lots` clamps per-unit sell proceeds via `floori(raw + 1e-6).max(1)` when `place_demand.is_some()`, printing `1` LT per unit for sub-1-LT items; `market_ops_tests.rs:191,226` omits `d`/`d_last` so tests only exercise the `None` branch.
  - **Fix Spec**: Compute lot total `floori(qty * unit_raw + 1e-6)` without per-unit `.max(1)` inflation on sub-1-LT bulk lots (matching oracle `market.gd`), and populate `d`/`d_last` in `market_ops_tests.rs`.

- **`RC6-03-P1-03` `[P1]` `[REGRESSION]`** *(merges `R6_N07:P1-3`, `R6_H07:P3-05`)* — **`s7_economy` raw `classes[cid].pool` never subtracts demand `sold` or `player.bought_g`/`sold_g` and hardcodes `0.01` dust pruning**
  - **Locations**: `src/economy/world_economy.rs:480-505`, `src/economy/market_ops.rs` (`bulk_sell`).
  - **Proof**: `world_economy.gd:1203-1340` composes `pool + own + sold - bought` via `TradeGoods.compose` and quantizes via `_quantize_f6` (`1e-6`). `world_economy.rs:480-505` never subtracts `sold`/`bought_g`, `bulk_sell` never records `sold_g`, and `< 0.01` dust pruning deletes rare fractions.
  - **Fix Spec**: Port `TradeGoods.compose` pool accounting (`own + imp_g + sold - bought - draw - spoil - over`), record `sold_g` in `bulk_sell`, and replace `0.01` with `1e-6` (`_quantize_f6`).

- **`RC6-03-P1-04` `[P1]` `[PRE-EXISTING]`** *(from `R6_N07:P1-4`)* — **Formula L1 per-region local prices (`p_loc`) and `m.regions[rid].trades` player-trade memory are missing**
  - **Locations**: `src/economy/world_economy.rs:542-595`, `src/economy/market_ops_quote.rs:527-570`.
  - **Proof**: `economy_rules.gd:344-360` & `world_economy.gd:2930-2945` compute per-region `p_loc` from `(value_r + sell_pl + 1) / (d_r + buy_pl + 1) / rho` with `m.regions[rid].trades` decay. v2 stamps uniform market price `c.p` across all regions and never persists regional `trades`.
  - **Fix Spec**: Compute and quantize (`1e-4`) Formula L1 `p_loc` per region in `s7_economy`, persist/decay `m.regions[rid].trades`, and update `record_player_trade` to populate `trades`.

- **`RC6-03-P1-05` `[P1]` `[PRE-EXISTING]`** *(from `R6_N07:P1-5`)* — **Formula D/E stock decay destroys `dk * stock` BEFORE buyers buy in both raw and crafted classes**
  - **Locations**: `src/economy/world_economy.rs:461-464`, `src/economy/world_economy_cal.rs:197-199`.
  - **Proof**: `world_economy.gd:1322-1326` computes `left = max(0, total - exp - d)` first and then `spoil = dk * left`. v2 applies `stock * (1 - dk) + supply` before subtracting demand `d`, starving shortage markets.
  - **Fix Spec**: Subtract demand (`d` and `exp`) from `stock + supply + imp` before applying `dk * left` spoilage in both raw and crafted settlement.

- **`RC6-03-P1-06` `[P1]` `[REGRESSION]`** *(from `R6_N07:P1-6`)* — **Great Project setbacks quadruple-roll `beast_tide`, miss province `raid` shocks, double-roll `war_raid` on conquest, and `provinces_events` ignores `GreatProjects::province_shock_mult`**
  - **Locations**: `src/provinces/great_projects_tick.rs:47-55,444-458,526-529`, `src/provinces/great_projects_ops.rs:104-108`, `src/provinces/provinces_events.rs:241-296`.
  - **Proof**: `great_projects_tick.rs` rolls `beast_tide` every season it remains active (4x), omits `raid` shock enqueueing, double-rolls `war_raid` alongside `conquest`, and `provinces_events.rs:241,271` skips `GreatProjects::province_shock_mult` and stops after the first `warding_wall`.
  - **Fix Spec**: Deduplicate shock triggers per event onset, queue province `raid` shocks, make `conquest` mutually exclusive with `war_raid`, and apply `province_shock_mult` in `provinces_events.rs`.

- **`RC6-03-P1-07` `[P1]` `[REGRESSION]`** *(from `R6_N07:P1-7`)* — **`great_projects::paying_sect` only reads `place.holder` and falls back to `founder_sect_id`, ignoring `owner_player_id`, `place.sect_id`, `region.holder`, and `wilderness`**
  - **Locations**: `src/provinces/great_projects.rs:621-640`.
  - **Proof**: Oracle `great_projects_catalog.gd:gp_holder` checks `owner_player_id` (own-ground -> `"player:<pid>"`), `wilderness` (no sect), `place.sect_id`, and `region.holder`, never falling back to a deposed `founder_sect_id`.
  - **Fix Spec**: Port full `gp_holder` precedence (`owner_player_id`, `wilderness`, `place.sect_id`, `place.holder`, `region.holder`) and remove stale `founder_sect_id` fallback.

- **`RC6-03-P1-08` `[P1]` `[PRE-EXISTING]`** *(merges `R6_N07:P1-8`, `R6_H07:P2-13`)* — **`pavilion_curate::tick_manual_leaks` uses incompatible schema (`sect_owner_id`/`buyer_id`/`expires_season`), rolls 21 times instead of 20, pins missing-tile `dist=0.0`, and retains discovered leaks unboundedly**
  - **Locations**: `src/economy/pavilion_curate.rs:225,240-315`.
  - **Proof**: `market_pavilion.gd:868-945` uses `owner_sect_id`, `seller_id`, `holder_id`, `seasons_remaining` (`20`, decremented once per roll), `armed_year`, `armed_season`, `discovered`, and `dist` (fallback `d_reach` when tile missing, not `0.0`). v2 deletes all imported v1 leaks on tick 1, rolls 21 times, gives missing tiles maximum discovery chance (`dist=0.0`), and never trims discovered records.
  - **Fix Spec**: Adopt oracle schema (`owner_sect_id`/`seller_id`/`holder_id`/`seasons_remaining`), accept legacy v2 alias keys on read, roll exactly `trail_seasons` (`20`) times, default missing-tile distance to `d_reach`, and prune expired/discovered leaks.

- **`RC6-03-P1-09` `[P1]` `[PRE-EXISTING]`** *(merges `R6_N07:P1-9`, `R6_H07:P1-09`)* — **`clearing_settle::settle_lot` marks house lots `"sold"` and delivers items for `0` stones (or below reserve) when `winner_sect_holder == house_target`**
  - **Locations**: `src/auctions/clearing_settle.rs:138-145,307-425,480-496`.
  - **Proof**: When a house lot is won by an NPC whose sect support holder equals `house_target`, `settle_lot` skips the self-transfer (`m4 = 0`) and still transitions the lot to `"sold"` and delivers the item with `0` stones (or `< reserve`) moved, breaking conservation while preserving legitimate `RC03-P1-11` consigned self-subsidy.
  - **Fix Spec**: Reject `winner_sect_holder == house_target` support on house lots (or require `total_moved >= win_bid && win_bid >= reserve` before setting `"sold"` and transferring ownership; mark unsold/fallback if payment fails).

- **`RC6-03-P1-10` `[P1]` `[REGRESSION]`** *(from `R6_H07:P1-04`)* — **Double-refund of forfeited unsold listing fee on non-escrow legacy lots**
  - **Locations**: `src/auctions/clearing_settle.rs:163-173,285-289`, `src/auctions/pool_refund.rs:166-175`.
  - **Proof**: `refund_person_deposit_scoped` queues pool shortfall to `_pending_auction_refund`, and the unsold branch ALSO subtracts that same shortfall from `fee_due`, crediting the consignor twice.
  - **Fix Spec**: Either deduct the shortfall from `fee_due` **without** enqueueing `_pending_auction_refund`, or enqueue only the residual after `fee_due` offset, enforcing `total_credited + fee_forfeited == deposit`.

- **`RC6-03-P1-11` `[P1]` `[REGRESSION]`** *(from `R6_H07:P1-03`)* — **Non-live (`live: false`: `storehouse`, `market_hall`, `warding_wall`) province buildings are billed upkeep and ruined**
  - **Locations**: `src/provinces/buildings.rs:386,418`, `src/economy/world_money_late.rs:217`.
  - **Proof**: Live `assets/data/province_buildings.json` sets `"live": false` on `storehouse` (upkeep 6), `market_hall` (8), and `warding_wall` (10). Oracle `province_buildings.gd:120,1007` skips any kind where `live != true` before billing or ruining.
  - **Fix Spec**: Filter `kd.live == true` in `buildings.rs` upkeep bill generation and `world_money_late.rs` billing/ruin settlement.

- **`RC6-03-P1-12` `[P1]` `[REGRESSION]`** *(from `R6_H07:P1-08`)* — **Silent `pool_lt` wipe when `ensure_stage_order` or `open_sect_project` retargets a damaged Great Project**
  - **Locations**: `src/provinces/great_projects_sim.rs:139-142,211,306`.
  - **Proof**: Calling `open_order` unconditionally resets `pool_lt = 0` and `player_pledged_stage = 0` instead of preserving pooled stones via `_retarget_work` (`great_projects_sim.gd:44-52`), silently destroying pledged/allocated stones.
  - **Fix Spec**: Use `retarget_work` (clamping `pool_lt = min(pool_lt, target_cost)`) when retargeting an existing funded/damaged project, or reject overwriting an order with `pool_lt > 0`.

- **`RC6-03-P1-13` `[P1]` `[PRE-EXISTING]`** *(merges `R6_N07:P1-10`, `R6_H07:P1-07`, `R6_H07:P2-03`)* — **`apply_intermarket_flows` diverges from Formula F (`safe_ab`, `q_close`, pre-settlement order, reserve floor, stale links); `step_crafted_goods` hardcodes `ps_at=0.8` and ignores `tp_by_realm`/`v_lo`/`fill_tol`**
  - **Locations**: `src/economy/world_economy_flows.rs:102,142,193-220,232`, `src/economy/world_economy_cal.rs:166,248`.
  - **Proof**: `world_economy.gd:1265,2391-2510` runs `_flows` **before** price settlement using `safe_ab`, Formula F `q_close`, proportional cap scaling (not alphabetical greedy), and `flow_reserve_mult = reserve_mult + 1` (even season 1). Live `economy.json:crafted` defines `tp_by_realm: [1..5]`, `v_lo: [1,10,25,40,50,60]`, `fill_tol: 0.95`, and dynamic `ps_at` (all ignored in `world_economy_cal.rs:166,248`).
  - **Fix Spec**: Move `apply_intermarket_flows` pre-settlement, port Formula F `safe_ab`/`q_close`/proportional cap/season-1 reserve floor, refresh `mk_links` on holder change, and wire `tp_by_realm`/`v_lo`/`fill_tol`/dynamic `ps_at` into `step_crafted_goods`.

- **`RC6-03-P1-14` `[P1]` `[REGRESSION]`** *(merges `R6_X02:P1-10`, `R6_N07:P2-6`, `R6_H07:P2-06`)* — **`barter_commit`, `consign_auction_item`, and `consume_sold_item` omit `refund_departed_item_tree`, stranding Dao Do `side_tree` points; `barter_commit` returns pre-merge dangling `ItemId`s**
  - **Locations**: `src/economy/barter.rs:407-422`, `src/auctions/mod.rs:171-172`, `src/economy/market_ops_quote.rs:519-520`.
  - **Proof**: While `pavilion.rs:423` calls `refund_departed_item_tree`, `barter_commit`, `consign_auction_item`, and `consume_sold_item` transfer/consume items without refunding item side-tree points (permanently leaking shared Dao Do points); `barter_commit:421-422` returns pre-merge `ItemId`s deleted by `add_or_merge`.
  - **Fix Spec**: Call `refund_departed_item_tree` on outbound ownership departure in all three call sites (Contract **C-09**), and return the post-merge `ItemId`s from `barter_commit`.

### Lane `3A` — P2 (`19`: `14 [REGRESSION]`, `5 [PRE-EXISTING]`)

| ID | Tag | Merged Sources | Location | Summary & Concrete Fix Spec |
|---|---|---|---|---|
| `RC6-03-P2-01` | `[PRE-EXISTING]` | `R6_N07:P2-1` | `src/economy/world_money.rs:416` | `run_stipends` hardcodes `0.10` desertion instead of `sects_members.json:economy.desert_share` (`0.05`). Read `sect_economy_config_current().desert_share` (Contract **C-02**). |
| `RC6-03-P2-02` | `[PRE-EXISTING]` | `R6_N07:P2-2` | `src/provinces/mod.rs:344-346,423` | `recompute_talent_place` includes `p.is_player` in `w_talent` means; `place_density_q` leaks Layer-1 `home_array_density` into shared `q_i`. Filter `!p.is_player` and exclude personal Layer-1 density from shared `q_i` (Contract **C-03**). |
| `RC6-03-P2-03` | `[REGRESSION]` | `R6_N07:P2-3` | `src/economy/market_ops_quote.rs:116-140` | `vip_broker_terms` checks nonexistent `gp.extras["vip_members"]`. Implement Formula F5 checks: GP patrons, honored standing, lord-sect members, and VIP passes. |
| `RC6-03-P2-04` | `[REGRESSION]` | `R6_N07:P2-4` | `src/economy/goods.rs:172` | `is_tradeable_good` excludes `SPIRIT_STONE_ORE` (`"linh_thach_khoang"`), making its fixed `9`/`7` LT pricing in `market_unit_price` & `bulk_buy` dead code. Include `SPIRIT_STONE_ORE` in tradeable goods. |
| `RC6-03-P2-05` | `[PRE-EXISTING]` | `R6_N07:P2-5` | `src/economy/market_ops.rs:102-112` | `market_access_check` war gate checks only one-way `relation == "war"`, ignoring `sect.wars` array and reverse-direction wars. Check both directions and `sect.wars`. |
| `RC6-03-P2-06` | `[REGRESSION]` | `R6_N07:P2-7` | `src/provinces/buildings.rs:584`, `src/provinces/great_projects_sim.rs:148` | Both call legacy `OnceLock` `sect_economy_config()` instead of `sect_economy_config_current()`. Switch to `sect_economy_config_current()` (Contract **C-02**). |
| `RC6-03-P2-07` | `[REGRESSION]` | `R6_N07:P2-8`, `R6_H07:P2-04` | `src/economy/goods_helpers.rs:69-71` | `normalize_market_classes` aborts early when `"special1"` is absent and no crafted shadows exist, skipping raw class backfill and `v_ref`. Remove the early return so raw class backfill always runs. |
| `RC6-03-P2-08` | `[PRE-EXISTING]` | `R6_N07:P2-9` | `src/economy/world_money_late.rs:558`, `src/provinces/provinces_season.rs:259,358,761` | `run_treasury_rule` skips `SectWorks::build_best` & leader `first_track` (`world_money.gd:1886-1897`); `s6_provinces` omits building construction countdowns, `grow_sites`, `ProvinceBuildings::project`, and runs `great_projects_sim::season_step` at end instead of before `gp_flows`. Wire `build_best` + `first_track` (Contract **C-02**) and restore oracle `s6_provinces` step ordering. |
| `RC6-03-P2-09` | `[REGRESSION]` | `R6_H07:P2-05` | `src/economy/market_ops_quote.rs:448`, `src/economy/pavilion.rs:556` | Missing `shelf_origin = true` provenance tag on bought `artifact_blueprint`, `diagram_manual`, `talisman_pattern`, and `cong_phap` (`market.gd:1802-1812`). Stamp `shelf_origin` (and `market_bought` for `cong_phap`/protected). |
| `RC6-03-P2-10` | `[REGRESSION]` | `R6_H07:P2-07` | `src/economy/pavilion.rs:153-154` | `pawn_item_desk` silently clamps payout to pool headroom without returning `needs_confirm: true` / `"pool_shortfall"` (`market_pavilion.gd:550-575`). Gate shortfall clamp on explicit confirmation flag. |
| `RC6-03-P2-11` | `[REGRESSION]` | `R6_H07:P2-08` | `src/provinces/great_projects.rs:678-681` | `plan_sect_allocation` ignores `s.relation == "war"` when gating wartime Great Project spending. Reject sects with any `"war"` entry in `relation` or non-empty `wars`. |
| `RC6-03-P2-12` | `[REGRESSION]` | `R6_H07:P2-09` | `src/provinces/great_projects_tick.rs:537-550` | `decay` retargets damaged project (`damaged_stage > 0`) to `MODE_STAGE`/`MODE_REFINEMENT` instead of `MODE_REPAIR` (`great_projects_sim.gd:1782-1788`). Retarget damaged projects strictly to `MODE_REPAIR`. |
| `RC6-03-P2-13` | `[REGRESSION]` | `R6_H07:P2-11` | `src/provinces/cave_abode_npc.rs:372-389` | Double-counts `tho` purity from both `elements.tho` and `variants.tho` (`base + road + var`). Match `cave_abode.gd:1310-1317`: read `elements.tho + road`, falling back to `variants.tho + road` only when `elements` lacks `"tho"`. |
| `RC6-03-P2-14` | `[REGRESSION]` | `R6_H07:P2-12` | `src/provinces/cave_abode.rs:443` | `claim_abode` overwrites `person.home_id` without vacating old home abode ownership. Clear prior abode ownership when switching `home_id`. |
| `RC6-03-P2-15` | `[REGRESSION]` | `R6_X03:X03-19`, `R6_H07:P3-10` | `src/provinces/cave_abode_npc.rs:190-220` | `place_or_recycle_ruin` overwrites `keep_pl_id` in place with a new tile/region without checking occupants or allocating a fresh `PlaceId`, teleporting present actors and staling `TravelCostMatrix`. Allocate a fresh `PlaceId` (removing old unoccupied ruin) or relocate occupants safely and bump world geo version. |
| `RC6-03-P2-16` | `[REGRESSION]` | `R6_H07:P2-14`, `R6_H07:P2-02`, `R6_N07:P3-1` | `src/economy/pavilion_curate.rs:180-196`, `src/economy/pavilion_curate_gen.rs:325,352-358,499-502` | Curated `insect_brood`/`beast_egg` decouple `tier`/`rarity` from `unit_value`; `fill_storage` hardcodes 2 names ignoring `economy.json:storage_names_by_rarity`; `curate_showcase_yearly` fails to pre-filter empty candidate pools (`market_pavilion.gd:820-835`). Pre-filter pools, align tier/rarity/value, and read `storage_names_by_rarity`. |
| `RC6-03-P2-17` | `[REGRESSION]` | `R6_H07:P2-15` | `src/provinces/provinces_season.rs:381-405` | `gp_herb_by_pid` credits hardcoded `"ngung_khi_thao"` instead of configured GP herb yield, and forwarded wilderness goods skip settlement modifiers. Data-drive herb template and apply settlement modifiers. |
| `RC6-03-P2-18` | `[REGRESSION]` | `R6_N07:P3-3`, `R6_H07:P2-16` | `src/provinces/provinces_events.rs:244,289` | `beast_tide` ruin selection checks `!is_ruined(v)` instead of `state == "active"` (ruining `"building"`/`"cancelled"` rows), and `warding_wall` omits unpaid check. Restrict ruin candidates to `state == "active"` and check `unpaid == 0`. |
| `RC6-03-P2-19` | `[REGRESSION]` | `R6_H07:P2-18` | `src/auctions/mod.rs:358-462` | `cancel_auction` mutates/cancels earlier lots before a later lot's `release_fee` returns `Err`, leaving a half-cancelled auction. Pre-validate all lots/balances before mutating or roll back cleanly. |

### Lane `3A` — P3 (`9`: `3 [REGRESSION]`, `6 [PRE-EXISTING]`)

| ID | Tag | Raw Source | Location | Summary & Concrete Fix Spec |
|---|---|---|---|---|
| `RC6-03-P3-01` | `[PRE-EXISTING]` | `R6_N07:P3-2` | `src/auctions/clearing_settle.rs:647`, `src/auctions/mod.rs:545` | `deliver_to_player` & `collect_claim_box` reject `0`-weight items (storage rings) when over-encumbered. Skip cargo-cap check when `add_w == 0` (`market.gd:1829`). |
| `RC6-03-P3-02` | `[PRE-EXISTING]` | `R6_H07:P3-01` | `src/provinces/buildings.rs:199-201` | `normalize_buildings_map` uses `core::hint::spin_loop()` in unreachable fallback. Replace with explicit `break`/error handling. |
| `RC6-03-P3-03` | `[PRE-EXISTING]` | `R6_H07:P3-02` | `src/economy/goods.rs:681`, `src/economy/market_ops.rs:551`, `src/economy/market_eval.rs` | Inconsistent `value` vs `v_q0` precedence across economy helpers. Extract one shared `item_base_value` helper matching oracle precedence. |
| `RC6-03-P3-04` | `[REGRESSION]` | `R6_H07:P3-03` | `src/economy/market_ops.rs:190,501-518` | Class-level `bulk_buy` bypasses per-good pool cap and breakthrough-herb exclusion. Enforce per-good pool cap & breakthrough-herb guard. |
| `RC6-03-P3-05` | `[PRE-EXISTING]` | `R6_H07:P3-04` | `src/economy/market_eval.rs:270` | `cargo_weight` assigns `0` weight to fractional stacks `0 < q < 1`. Use `ceil(q)` (`max(1)` for `q > 0`) when `unit_w > 0`. |
| `RC6-03-P3-06` | `[REGRESSION]` | `R6_H07:P3-06` | `src/economy/world_economy.rs:562` | `s7_economy` unconditionally wipes `m.fields["player"]` (non-idempotent on re-entry). Clear strictly at end of completed season settlement. |
| `RC6-03-P3-07` | `[PRE-EXISTING]` | `R6_H07:P3-07` | `src/economy/world_money_late.rs:351` | `run_heads_draw` omits `!p.is_beast` filter. Exclude beasts from cultivator head draws. |
| `RC6-03-P3-08` | `[PRE-EXISTING]` | `R6_H07:P3-08` | `src/economy/world_money_late.rs:527` | `run_treasury_rule` passes unclamped `track_v` instead of `funded_track`. Clamp against `burned / (1 - goods_frac)` (`great_projects_sim.gd:63`). |
| `RC6-03-P3-09` | `[REGRESSION]` | `R6_H07:P3-11` | `tests/world_econ_auction_gp.rs`, `tests/world_econ_prune.rs` | Missing targeted regression tests for Wave 12 economy/auction/GP invariants. Covered by Section 6 (`tests/world_econ_w13.rs`). |

---

## 5. Lane `3B` Verified Root Causes (`56` total: `3 P0`, `28 P1`, `20 P2`, `5 P3`)

**Exclusive Writable Scope**: `v2/crates/sim-world/src/{sects/**, ties/**, demographics/**, pruning/**, build_gen/**, rating_bg_compile/**}`, `v2/crates/sim-world/tests/world_sects_ties*.rs`.

### Lane `3B` — P0 (`3`: `2 [REGRESSION]`, `1 [PRE-EXISTING]`)

- **`RC6-03-P0-04` `[P0]` `[REGRESSION]`** *(merges `R6_H08:P0-1`, `R6_H08:P0-2`, `R6_N08:P1-03`, `R6_H08:P1-2`)* — **`sects/works::build_best` corrupts `prov.buildings` schema & duplicate buildings, completes instantaneously, drops `kind_due` (50% free discount), overcharges repairs 2x, pollutes bogus `"auto"` track, mis-credits `invested`, and omits valuation/seat-works/`map_works.json` knobs**
  - **Locations**: `src/sects/works.rs:20,175-305`.
  - **Proof**: Compared with `sect_works.gd:268-315,795-915` & `assets/data/map_works.json`: (1) `map.insert(kind, ...)` clobbers duplicate-kind buildings and writes `state: "active"` immediately instead of `"building"` + `left`; (2) drops `kind_due` goods share (free 50% discount); (3) omits `repair_frac = 0.5` (2x overcharge); (4) writes bogus `"auto"` track key into `SectRecord.invested` & applies province `TRACK_SURCHARGE` to Formula F1 tracks while mis-crediting `burned` instead of total value into `invested`; (5) omits `w.per_level`, `infra` `usage`/`access_value_share (0.3)`, seat-based works (`density_value_per_member = 2.0`), `builds_per_season = 2`, `save_seasons_max = 8` (hardcoded `4.0`), `save_payback_max = 80`, `pinned_work_key`, and bounded `works_saving`.
  - **Fix Spec**: Split valuation/candidate scoring into `src/sects/works_eval.rs` (keeping `works.rs` well under 780 LOC), preserve array/multi-building `prov.buildings`, book `"building"` + `left` & `kind_due`, load all `map_works.json` knobs via `build_best_with_gd` (Contract **C-02**), and eliminate bogus `"auto"` track writes.

- **`RC6-03-P0-05` `[P0]` `[PRE-EXISTING]`** *(from `R6_H08:P0-3`)* — **`sects/politics::update_sect_states_and_dials` permanently ratchets every sect dial to `0` or `4`**
  - **Locations**: `src/sects/politics.rs:631`.
  - **Proof**: Live `politics.rs:631` computes `next = (cur + nd.clamp(-1, 1)).clamp(0, 4)`, adding `nd` directly to `cur` so dials accumulate monotonically to `0`/`4` and never return toward neutral `2` when `nd == 0`. Oracle `sect_politics.gd:1040-1046` computes `tgt = clampi(2 + nd + round(pull), 0, cap_hi)` and steps `nv = cur + signi(tgt - cur) * mini(absi(tgt - cur), max_step)` (clamping `expansion <= ck_exp_max` for `compact_keeper`).
  - **Fix Spec**: Port exact `tgt = clamp(2 + nd + round(pull), 0, cap_hi)` and bounded step toward `tgt` (including `dial_bias`, `bold`, `fickle`, and `compact_keeper` cap).

- **`RC6-03-P0-06` `[P0]` `[REGRESSION]`** *(from `R6_N03:P0-1`)* — **NPC Dao Do allocation passes `has_build_arts` into `has_initial_keystone` and never populates `AllocProfile`, disabling all 48 `KS_NEVER_GREEDY` guards and inverting Core Formation+ keystone boost**
  - **Locations**: `src/build_gen/generator.rs:142-156`, `src/build_gen/mod.rs:51-61`.
  - **Proof**: `sim-rules/src/dao/allocator.rs:190-199` defines `AllocProfile::npc_default(realm_index, has_initial_keystone)` where `PROF_BOOST_SYNERGY_KS` is enabled iff `realm_index >= 2 && !has_initial_keystone`. `generator.rs:142-156` computes `has_build_arts = !person.techniques.is_empty() || person.main_tech.is_some() || ...` and passes it as `has_initial_keystone` — inverting the boost for EVERY Core Formation+ NPC with a technique! Furthermore, `npc_default` leaves `PROF_HAS_BUILD_ARTS = 0`, `active_tags = 0`, `dmg_tags = 0`, `art_els = 0`, `art_entries = []`, and `PROF_FORBID_KEYSTONES = 0`, disabling all 48 `KS_NEVER_GREEDY` guards (`build_generator.gd:2560-2843`).
  - **Fix Spec**: Create `src/build_gen/alloc_profile.rs` (keeping `generator.rs` `<= 780` LOC) porting `_build_alloc_profile_core`; wire `generator.rs:156` to `build_alloc_profile(...)`; fix `has_initial_keystone` in `build_gen/mod.rs:51-61` (Contract **C-05**).

### Lane `3B` — P1 (`28`: `15 [REGRESSION]`, `13 [PRE-EXISTING]`)

- **`RC6-03-P1-15` `[P1]` `[REGRESSION]`** *(merges `R6_N08:P1-01`, `R6_H08:P1-4`)* — **`force_succession` + `claim_sect_succession` deadlock (`seat_occupied`), missing `pending_head_succession` schema fields, and stale opp on `challenge_sect_head` loss**
  - **Locations**: `src/sects/succession.rs:334-340,384-408,452-462,571-592,618-634`.
  - **Proof**: `force_succession` immediately installs an NPC leader while writing a stripped `pending_head_succession` lacking `"status": "open"`, `"sect_id"`, `"player_id"`, `"previous_leader_id"`, `"contender_id"`, `"opened_season"` (`inheritance.gd:318-329`); `claim_sect_succession` then rejects the player with `seat_occupied` because it ignores open `pending_head_succession`, checks `min_contribution` too early, fails to validate `status == "open"` & `player_id`, and `challenge_sect_head` leaves `pending_head_succession` open after loss (`sect_members.gd:1229`).
  - **Fix Spec**: Emit the full oracle `pending_head_succession` schema; permit player claims during an active open window even while an interim contender holds the seat; enforce `status == "open"` + `player_id` match; clear `pending_head_succession` on challenge defeat.

- **`RC6-03-P1-16` `[P1]` `[REGRESSION]`** *(merges `R6_N08:P1-02`, `R6_H08:P2-6`)* — **`dissolve_minor_sect` `strip_prefix("mk:").unwrap_or("")` always zeroes bare `r.holder` (dead market transfer) and leaves stale `leader_id`; minor `pick_successor` / `challenge_sect_head` parity gaps**
  - **Locations**: `src/sects/succession.rs:55,82-205,571`.
  - **Proof**: `region.holder` holds bare `"s1"`, so `.strip_prefix("mk:").unwrap_or("")` evaluates to `""` 100% of the time, burning the dissolved minor sect's treasury instead of transferring to the hosting market pool; also leaves stale `sect.leader_id` and grants `root_ok = 1` when `linh_can.is_none()` in leaned sects.
  - **Fix Spec**: Use `holder.strip_prefix("mk:").unwrap_or(holder)` (matching `wars_resolve.rs:437`), clear `sect.leader_id = None` on dissolution, and fix `pick_successor` `linh_can.is_none()` & `retired_head` checks (`inheritance.gd:125-134`).

- **`RC6-03-P1-17` `[P1]` `[PRE-EXISTING]`** *(from `R6_H08:P1-5`)* — **`hereditary_clan` succession ignores `pin["kin"]`/siblings/parents, mis-prioritizes rank buckets, and misreads config keys (`loss_cooldown_seasons` vs `fail_cooldown_seasons`)**
  - **Locations**: `src/sects/succession.rs:60-68`, `src/sects/succession_cfg.rs:78-84`.
  - **Proof**: `inheritance.gd:173-228` collects full `_kin_ids_of` (including `pin["kin"]`, parents, siblings), compares `best_kin` directly against `best_other` using `politics.hereditary_clan_kin_realm_bonus` (`sects_members.json:554`) before `succession.hereditary_clan_kin_realm_bonus` (`:308`), and `sect_members.gd:1273` reads `fail_cooldown_seasons` (not `loss_cooldown_seasons`).
  - **Fix Spec**: Port `_kin_ids_of` + `_hereditary_clan_successor` comparison and read `politics.hereditary_clan_kin_realm_bonus`, `fail_cooldown_seasons`, `fail_contribution_share`, and `fail_standing_penalty`.

- **`RC6-03-P1-18` `[P1]` `[PRE-EXISTING]`** *(from `R6_H08:P1-1`)* — **Process-global `Mutex`/`OnceLock` config caches in `sects/*` leak across worlds and 32-bit `SectEconomyConfig::cache_key` omits `pay_by_state`**
  - **Locations**: `src/sects/economy.rs:94-96,203-235,276-288`, `src/sects/members_ops.rs:13-14`, `src/sects/succession_cfg.rs:90` (and callers `politics.rs:548`, `wars_resolve.rs:498`, `s2_intake.rs:133`, `members.rs:238,387`, `succession.rs:24`).
  - **Proof**: `SECT_ECO_KEYED` is an unbounded global map keyed by 32-bit `fnv1a_32_str` that omits `pay_by_state`; multiple `OnceLock`/`Mutex` globals bleed across concurrent tests/worlds.
  - **Fix Spec**: Thread `&SectEconomyConfig` / `&AdmissionConfig` / `&SuccessionConfig` explicitly in internal `3B` callers; bound/key the backward-compatible `sect_economy_config_current()` shim with a 64-bit hash including `pay_by_state` (Contract **C-02**).

- **`RC6-03-P1-19` `[P1]` `[PRE-EXISTING]`** *(from `R6_H08:P1-3`)* — **`sects/works::upkeep_works` skips priority-4 Upkept Great Projects and replaces pro-rata `settle_rows` with per-row all-or-nothing**
  - **Locations**: `src/sects/works.rs:342-438`.
  - **Proof**: `sect_works.gd:960-1040` settles province buildings (priorities 0..3) via pro-rata ratio `pb_paid / max(pb_cash, 1e-9)` and settles priority-4 Upkept Great Projects (`burn_great_project`, `pending_upkeep = 1 / -1`). Live `works.rs:408` does per-row all-or-nothing and skips Great Projects completely.
  - **Fix Spec**: Implement pro-rata `pb_paid / pb_cash` settlement and integrate priority-4 Upkept Great Projects with `MoneyCause::BurnGreatProject`.

- **`RC6-03-P1-20` `[P1]` `[PRE-EXISTING]`** *(from `R6_H08:P1-6`)* — **`sects/wars::conclude_war` silently defaults missing war to `"region"` conquest**
  - **Locations**: `src/sects/wars.rs:199`.
  - **Proof**: `war_meta.unwrap_or_else(|| ("region".to_owned(), None, None, false))` annexes an arbitrary held region and can trigger `check_fall` if `conclude_war` is invoked twice or without an active war.
  - **Fix Spec**: Return `Ok(false)` (no-op) when `war_meta` is `None`.

- **`RC6-03-P1-21` `[P1]` `[PRE-EXISTING]`** *(from `R6_H08:P1-7`)* — **`wars_resolve::resolve_wars_with_stats` omits `target_vassal`, giving vassal wars wrong `def_mult`**
  - **Locations**: `src/sects/wars_resolve.rs:200-209`.
  - **Proof**: `target_id` checks `goal_id`, `target_region`, and `goal.id`, omitting `target_vassal` (unlike `wars.rs:172`), causing `war_defense_mult_for` to treat vassal wars as great-sect seat sieges (`ho_thanh_dai_tran`).
  - **Fix Spec**: Include `target_vassal` in `target_id` extraction before calling `war_defense_mult_for`.

- **`RC6-03-P1-22` `[P1]` `[PRE-EXISTING]`** *(from `R6_H08:P1-8`)* — **`wars_diplomacy::diplomacy_action` ignores `GameData`, and `diplomacy_action_gated_with_gd` omits `+1e-9` and never refunds stones/contribution on inner failure**
  - **Locations**: `src/sects/wars_diplomacy.rs:355,488-525`.
  - **Proof**: Charges stones and contribution up front without epsilon tolerance and never restores either if `diplomacy_action` returns `false`; `diplomacy_action` ignores live `GameData` thresholds.
  - **Fix Spec**: Validate inner preconditions (or refund both stones via `MoneyLedger` and contribution) on failure, apply `+1e-9` float tolerance, and pass `GameData` into `diplomacy_action`.

- **`RC6-03-P1-23` `[P1]` `[REGRESSION]`** *(from `R6_N20:P1-06`)* — **`sects/members::join_sect` rejects all 13 Y200 branch halls (`hall_of` / `sect_hall`)**
  - **Locations**: `src/sects/members.rs:208-221`.
  - **Proof**: `web` (`sect/route.tsx:136-144`) and `sim-session` (`actions/sects.rs:38-45`) explicitly enable Join Sect at branch halls (`pl.hall_of == sect.key`), but `members.rs:208-221` rejects any `loc != sect.hq_place_id` with `wrong_location`.
  - **Fix Spec**: Accept `loc_id` when `loc_id == hq` OR `place.hall_of == Some(sect.key)` OR `(place.kind == "sect_hall" && place.holder == Some(sect.id))` (Contract **C-07**).

- **`RC6-03-P1-24` `[P1]` `[REGRESSION]`** *(from `R6_N20:P1-08`)* — **Missing `SectEconomy::treasury_stock_for` rotating seasonal Sect Treasury Shop catalog generator**
  - **Locations**: `src/sects/economy.rs` (extract new `src/sects/economy_treasury.rs` to stay `<= 780` LOC).
  - **Proof**: Oracle `sect_economy.gd:733-840` implements `treasury_stock_for(sect, season_idx, gd, db)` generating 3-6 deterministic rotating specialty herbs, cleansing/respec pills, refining materials, and breakthrough ingredients. v2 has no generator, leaving Sect Treasury Shop empty across all 50 active Y200 sects.
  - **Fix Spec**: Port `treasury_stock_for` into `src/sects/economy_treasury.rs` and export it from `sects::economy` (Contract **C-07**; `sim-session/views/world.rs` wiring routed to Cross-Crate Handoffs).

- **`RC6-03-P1-25` `[P1]` `[REGRESSION]`** *(from `R6_N08:P1-04`)* — **`ChildrenIndex` and `Families::link_inner` create permanent live `"kin"` ties on DEAD siblings**
  - **Locations**: `src/ties/families.rs:53-77,174-207`.
  - **Proof**: `ChildrenIndex` indexes dead children and `link_inner` inserts live `"kin"` ties between newborn and dead siblings, leaking ties permanently and blocking `compact_dead_strangers`.
  - **Fix Spec**: Skip `!p.alive` children when building `ChildrenIndex` and when linking sibling `"kin"` ties.

- **`RC6-03-P1-26` `[P1]` `[REGRESSION]`** *(from `R6_N08:P1-05`)* — **`ties_ops::notable` treats every non-empty `authored_rank` as notable**
  - **Locations**: `src/ties/ties_ops.rs:272`.
  - **Proof**: Any outer disciple with non-empty `authored_rank` (e.g., `"ngoai_mon"`) passes `notable(&db, pid)` regardless of rank tier, inflating notable caps (`16` vs `6`).
  - **Fix Spec**: Check `authored_rank` against the canonical notable rank set (`truong_lao`, `thai_thuong`, `tong_chu`, `chan_truyen`, `chap_su`, etc., matching `ties.gd:notable`).

- **`RC6-03-P1-27` `[P1]` `[REGRESSION]`** *(from `R6_N08:P1-06`)* — **Missing Rule 6 `notable` gate for non-authored `"ket_nghia"` and `add_pinned_opts` `"dao_lu"` forwarding**
  - **Locations**: `src/ties/ties_pin.rs:105-111,241-310`, `src/ties/tie_tick.rs:195-203`.
  - **Proof**: Non-authored ordinary NPCs can form `"ket_nghia"` bypassing Rule 6's `notable` requirement, and `add_pinned_opts` fails to forward `"dao_lu"` through `pin_dao_lu_checked` invariants.
  - **Fix Spec**: Enforce `authored || notable(a) || notable(b)` on `"ket_nghia"` and route `"dao_lu"` in `add_pinned_opts` through `pin_dao_lu_checked`.

- **`RC6-03-P1-28` `[P1]` `[PRE-EXISTING]`** *(from `R6_H08:P1-9`)* — **`ties_pin::clear_spouse_field` recognizes only `"partner_died" | "slain"` as death endings**
  - **Locations**: `src/ties/ties_pin.rs:479,499`.
  - **Proof**: Misses `"avenged"`, `"target_died"`, `"holder_died"`, `"died"`, `"natural_death"`, and `!other_alive`, failing to record `late_spouse` / `late_dao_lu` on death endings.
  - **Fix Spec**: Treat any death reason (`partner_died`, `slain`, `avenged`, `target_died`, `holder_died`, `died`, `natural_death`) or `!other_alive` as a widow/death ending preserving `late_spouse`/`late_dao_lu`.

- **`RC6-03-P1-29` `[P1]` `[PRE-EXISTING]`** *(from `R6_H08:P1-10`)* — **`families::widow_status_for` reads `extras["aged_old"]` instead of typed `PersonRecord.aged_old`**
  - **Locations**: `src/ties/families.rs:25-34`.
  - **Proof**: `s2_people` writes typed `p.aged_old: bool`, while `widow_status_for` inspects `p.extras.get("aged_old")`, never seeing the flag.
  - **Fix Spec**: Read `sp.aged_old || sp.extras.get("aged_old").and_then(Value::as_bool).unwrap_or(false)`.

- **`RC6-03-P1-30` `[P1]` `[REGRESSION]`** *(merges `R6_N08:P1-07`, `R6_H08:P1-12`)* — **`beasts::owner_has_active_beast_pen` has inverted colony dormancy protection**
  - **Locations**: `src/demographics/beasts.rs:550-577`.
  - **Proof**: Checks `"w:beast_pen"` instead of `"beast_pen"`, omits `level >= 1` and `dormant` array checks, and adds a spurious `abode_grade >= 2` fallback (Contract **C-03**).
  - **Fix Spec**: Check `works["beast_pen"].level >= 1` and `!"beast_pen"` in `dormant`, removing the `"w:"` prefix and `abode_grade >= 2` fallback.

- **`RC6-03-P1-31` `[P1]` `[REGRESSION]`** *(merges `R6_N08:P1-08`, `R6_H08:P1-11`)* — **`s2_intake::sect_effective_capacity` computes seat cap from `"holdings"` instead of `"institutions"` effective level and ignores `capacity_mult`**
  - **Locations**: `src/demographics/s2_intake.rs:124-137`.
  - **Proof**: Reads `sect.levels["holdings"]` instead of effective `"institutions"` level (including free levels) and ignores `capacity_mult`, distorting sect recruitment caps.
  - **Fix Spec**: Compute effective `"institutions"` level and apply `capacity_mult` per `sect_admission.gd`.

- **`RC6-03-P1-32` `[P1]` `[REGRESSION]`** *(from `R6_N08:P1-09`)* — **`s2_people::credit_level_peak_tree_points` drops all stage & breakthrough Dao Do point bonuses when `gd_opt` is `None`**
  - **Locations**: `src/demographics/s2_people.rs:146-163`.
  - **Proof**: Default `run_s2_people` path passes `gd_opt = None`, causing `credit_level_peak_tree_points` to fall back to `level_delta` only and drop all stage/breakthrough bonus points.
  - **Fix Spec**: Use canonical ladder fallback constants when `gd_opt` is `None` (matching `ladder::points_total`), and wire `gd` through `run_s2_people_with_gd` (`sim-session` caller handoff in Section 8).

- **`RC6-03-P1-33` `[P1]` `[REGRESSION]`** *(from `R6_X03:X03-12`)* — **`s2_people` ignores `_player_id` for beasts (aging/killing player beasts and pushing into `npc_beasts`) and fails to decrement `snap_tc`/`snap_kd`/`snap_na`/`snap_ht` on deaths**
  - **Locations**: `src/demographics/s2_people.rs:256-269,391-405`.
  - **Proof**: `_player_id` parameter is unused in the beast loop, so player-owned beasts are aged/killed by NPC mortality logic and pushed into `npc_beasts`; mortal/old-age deaths never decrement the realm population snapshots `snap_tc/kd/na/ht`, skewing `ht_breakthrough_dampener` & `ht_floor_bt_mult`.
  - **Fix Spec**: Exclude player-owned beasts (`owner_id == player_id`) from `npc_beasts`/NPC beast mortality and decrement `snap_tc`/`snap_kd`/`snap_na`/`snap_ht` upon each realm-appropriate death.

- **`RC6-03-P1-34` `[P1]` `[PRE-EXISTING]`** *(from `R6_X03:X03-10`)* — **`demographics/duels::is_watched` never checks `p.observer_watched == Some(true)`**
  - **Locations**: `src/demographics/duels.rs:332-358`.
  - **Proof**: Only scans `w_observer_state` lists, missing NPCs marked via typed `p.observer_watched == Some(true)` (Contract **C-09**).
  - **Fix Spec**: Check `p.observer_watched == Some(true)` alongside `w_observer_state` in `duels.rs:333`.

- **`RC6-03-P1-35` `[P1]` `[PRE-EXISTING]`** *(merges `R6_N08:P1-10`, `R6_H08:P2-12`)* — **`pruning/events_auctions::prune_old_events` deletes immortal `news: true` events, uses shallow `w_world_ledgers` scan, omits `EVENT_ACTOR_DATA_KEYS`/`cast_life` lulls/met/quest/story/flag protections & newest-256 archive ordering**
  - **Locations**: `src/pruning/events_auctions.rs:151,474-493,531-564`.
  - **Proof**: `world_ticker_pruning.gd:1460-1482,1886-1940` treats `news: true` as immortal (except `tie_end`, 20y `npc_event`, and `_EXPIRING_NEWS_EVENT_TYPES`), checks `_is_truthy` on `"tier"`/`"id"`/`"milestone_id"` for fast-prune agency/`cast_life` rel-lull events (and key presence on non-agency events), recurses `w_world_ledgers`, scans `EVENT_ACTOR_DATA_KEYS` for player/exempt actors, honors met/quest/story/flag protections, and caps `archived_events` to the **newest 256** (not arbitrary insertion order).
  - **Fix Spec**: Port exact oracle `is_immortal_news`, `_is_expiring_rel_lull_cast_life`, `_is_protected_event_header`, recursive `w_world_ledgers` scan, `EVENT_ACTOR_DATA_KEYS`, protected-entity checks, and newest-256 archive retention.

- **`RC6-03-P1-36` `[P1]` `[PRE-EXISTING]`** *(from `R6_N08:P1-11`)* — **`pruning/items_clutter`: `gc_mundane_dead_and_unowned_items` deletes dead cast/history and active-arc NPC items while delaying unowned/dead-stranger GC by 30 years; `compact_living_npc_item_clutter` omits `prior_player`/`prior_life`/`was_player`**
  - **Locations**: `src/pruning/items_clutter.rs:265-305,344-354`.
  - **Proof**: `world_db.gd:4502-4605,4820-4890` exempts dead cast/history/active-arc/prior-player/divine-touched owners from mundane estate GC, collects non-exempt unowned and dead-stranger items immediately (only `is_place_lost` waits `decay_wait`), and exempts `prior_player`/`prior_life`/`was_player` from living clutter compaction.
  - **Fix Spec**: Port full `is_estate_sink_exempt_item` / `_is_estate_sink_exempt_person` rules, remove the 30-year delay on non-place-lost unowned/dead-stranger items, and exempt `prior_player`/`prior_life`/`was_player` in `compact_living_npc_item_clutter`.

- **`RC6-03-P1-37` `[P1]` `[PRE-EXISTING]`** *(from `R6_N08:P1-12`)* — **Empty `tree_nodes` on intake/newborn NPCs is never seeded via `npc_start` before `allocate_npc`, allocating `0` Dao Do nodes forever**
  - **Locations**: `src/build_gen/generator.rs:88-160,360-430`.
  - **Proof**: `build_generator.gd:3655-3659` checks `if c.tree_nodes.is_empty(): start_nid = _tree.npc_start(c.linh_can, _gd); c.tree_nodes = [start_nid]` before allocating. v2 passes empty `initial_open = []` to `allocate_npc`, which has an empty frontier and allocates `0` nodes forever.
  - **Fix Spec**: Seed `initial_open` with deterministic `graph.npc_start(&root, gd)` (and persist into `p.tree_nodes` in `apply_plan_to_person`) whenever `person.tree_nodes.is_empty()`.

- **`RC6-03-P1-38` `[P1]` `[REGRESSION]`** *(from `R6_N08:P1-13`, with natal extra-slot overlap from `R6_H08:P2-13`)* — **`build_gen::sync_natal_pause_cached` ignores Dao Do / Mastery slot modifiers, checks total extra count instead of whether `natal_item_id` is slotted, and drops `capability(3)` 2x tenure speed when banking**
  - **Locations**: `src/build_gen/generator.rs:540-650`.
  - **Proof**: `build_generator.gd:3482-3508` builds full `StatSheet.build_combat(c, gd, db, eff_tree)` (including Dao Do & Mastery `artifact_slots` mods), runs `EquipSlots.assign` to check whether `natal_item_id` itself is unslotted (not merely `equipped_extra_arts > avail_extra`), and banks tenure via `natal_seasons_eff` (applying `capability(3)` 2x speed).
  - **Fix Spec**: Pass `dao_do_mods` + `mastery_mods` + `held_effects` into `SheetContext` inside `sync_natal_pause_cached`, evaluate slot assignment for `natal_item_id`, and apply `capability(3)` 2x multiplier when banking `natal_base_seasons`.

- **`RC6-03-P1-39` `[P1]` `[REGRESSION]`** *(from `R6_N03:P1-6`)* — **`build_gen::way_points_spent_from_record` counts `1` point per Way node instead of `dao.json:constants.dao_node_cost` (`2`)**
  - **Locations**: `src/build_gen/generator_cache.rs:344-372`.
  - **Proof**: Live `assets/data/dao.json` sets `"dao_node_cost": 2`, yet `generator_cache.rs:370` adds `seen.len() as i64` (`* 1`), doubling unspent Dao Do point refunds for every NPC with open Dao Way nodes.
  - **Fix Spec**: Multiply non-start Way node count by `dao_node_cost` read from `gd` (default `2`).

- **`RC6-03-P1-40` `[P1]` `[PRE-EXISTING]`** *(from `R6_N08:P1-14`)* — **`rating_bg_compile::roll_ratings_into_db` violates `T-1` lag contract: missing realm-mismatch & `panels_before` guards, and stamps commit-time `sig` masking build upgrades**
  - **Locations**: `src/rating_bg_compile/service.rs:210-335`, `src/rating_bg_compile/season_batch.rs`.
  - **Proof**: `rating_service.gd:1966-1972` checks `int(rec.realm) != p.realm`, `str(rec.state) == GONE`, and `int(rec.get("panels", 0)) != p.panels_before`, and stamps **snapshot-time** `p.sig` into `rec.sig`. Live `service.rs:289` recomputes `build_ephemeral_key_with_db(&person_snap, db)` at commit time, silently stamping the fighter's *new* post-upgrade build signature onto their *stale* `T-1` rating so the upgrade is never re-rated!
  - **Fix Spec**: Carry snapshot-time `(sig, realm, panels_before)` through `SeasonBatchInput`/`SeasonBatchResult` (Contract **C-06**); reject mismatched realm/panels_before on commit; write snapshot-time `sig`.

- **`RC6-03-P1-41` `[P1]` `[REGRESSION]`** *(from `R6_N08:P1-15`)* — **`rating_bg_compile::run_season_batch_with_share` hardcodes `est_per_panel = probe_fights * 8`, causing up to 56% `panel_budget` overshoot on live ladders and starving coarse panels**
  - **Locations**: `src/rating_bg_compile/season_batch.rs:124-150`.
  - **Proof**: `season_batch.gd:647-662` reserves each panel's actual `panels[next].max_fights` (full live 673-rung ladder takes up to ~12-13 probes = `~100+` fights, not `8 * probe_fights = 64`, while coarse panels take far fewer). Hardcoding `probe_fights * 8` overshoots `panel_budget` by up to 56% on live ladders and prevents coarse panels from fitting in small remaining budgets.
  - **Fix Spec**: Compute per-panel worst-case `max_fights` from `(ladder.k_min..=ladder.k_max, knobs, p.coarse, p.warm)` and admit waves while `reserve + p.max_fights <= left` (`season_batch.gd:647-662`).

- **`RC6-03-P1-42` `[P1]` `[REGRESSION]`** *(from `R6_H08:P1-15`)* — **Wave 12 test `resolve_wars_weariness_truce_uses_pipe_key` sets wrong fields and wraps assertion in hollow `if let Some(map)` so it silently passes without testing a truce**
  - **Locations**: `tests/world_sects_ties_w12.rs:103-135`.
  - **Proof**: Test writes `"weariness"`/`"wear"` onto `w_wars.wars[0]` (which `wars_resolve` does not read) and checks `if let Some(map) = tc { assert!(...); }` — when no truce triggers, `tc` is `None` and the test passes vacuously!
  - **Fix Spec**: Set the real weariness field on the active war/sect state, assert unconditionally (`let map = tc.expect("expected truce_count");`), and verify `"s1|s2"` is present and the war ended in `"truce"`.

### Lane `3B` — P2 (`20`: `9 [REGRESSION]`, `11 [PRE-EXISTING]`)

| ID | Tag | Merged Sources | Location | Summary & Concrete Fix Spec |
|---|---|---|---|---|
| `RC6-03-P2-20` | `[REGRESSION]` | `R6_N08:P2-01` | `src/sects/politics_war_ai.rs` | Rebellion wars hardcode `goal_threshold: 48` (should be `44`) and drop `"backer"` read by `wars.rs`. Set `44` and persist `"backer"`. |
| `RC6-03-P2-21` | `[REGRESSION]` | `R6_N08:P2-02` | `src/sects/politics_relations.rs`, `src/sects/politics_war_ai.rs` | `compact_breach` never decays in peace and `compact_enforce` ignores `compact_intervene_odds` (`1.15`). Decay `compact_breach` during peace and enforce `compact_intervene_odds`. |
| `RC6-03-P2-22` | `[PRE-EXISTING]` | `R6_H08:P2-3`, `R6_N08:P3-01` | `src/sects/politics.rs:548,619`, `src/sects/politics_relations.rs:145,324,389` | `expansion` gain omits border check (`_borders_mat > 0`); truce expiry & Spring grudge fade run in wrong order vs `sect_politics.gd:1340,1363`; `evaluate_pair_relations` allows `pact -> feud` in one tick instead of `pact -> peace` (`sect_politics.gd:1396`). Align order, border check, and `pact -> peace` step. |
| `RC6-03-P2-23` | `[PRE-EXISTING]` | `R6_H08:P2-4` | `src/sects/politics_war_ai.rs:212-249` | AI war odds short-circuits on `sa_str <= 0.0` (0-strength attacker declares war); `fresh_rival` fallback unreachable; missing `has_active_war` guard. Require `sa_str > 0.0`, decouple `fallback_pairs`, and guard `has_active_war`. |
| `RC6-03-P2-24` | `[PRE-EXISTING]` | `R6_H08:P2-5` | `src/sects/wars.rs:434,545-597`, `src/sects/wars_resolve.rs:432-498` | `check_fall` omits HQ `form_ruin` (`sect_politics.gd:3648`) & transfers fallen great-sect vassals to minor victors; `charge_war_cost` never increments `sect.cash_costs`. Guard vassal transfer on `victor.kind == "great"`, book paid war cost into `cash_costs`, and wire HQ ruin hook. |
| `RC6-03-P2-25` | `[PRE-EXISTING]` | `R6_H08:P2-1` | `src/sects/members.rs:46-52,224-238,377-387,504` | `recruit_line_of` hardcodes formula ignoring `recruit_line_base`/`per_dial`/preset; `join_sect` allows switching from existing sect, omits `join_realm_floor`, allows empty `location_id` for player; `promote_member` permits skipping ranks; atonement hardcodes `-20.0` & leaves `expulsion_season`. Enforce `sect_members.gd:652-835` gates and config knobs. |
| `RC6-03-P2-26` | `[PRE-EXISTING]` | `R6_H08:P2-2`, `R6_N03:P2-7` | `src/sects/members.rs:510-544,595,641-650,697-715`, `src/sects/members_ops.rs:301` | `buy_sect_item` omits active-sect/hostile/expelled/NaN checks; `learn_sect_manual_checked` uses `rank_order` (defaulting unknown to 1) & omits active-sect; `learn_sect_manual` omits `layer: Some(1)` & inserts `def: None`; `dispatch_disciple_errand` omits active/alive/`su_do` checks; `teaching_contrib_cost` fallback `[5..220]` mismatches `sects_teaching.json` `[60,200,600,1500,4000]`. Add all guards, initialize `layer: Some(1)` + hydrate `def`, and fix fallback array. |
| `RC6-03-P2-27` | `[PRE-EXISTING]` | `R6_H08:P1-13` | `src/demographics/admission.rs:88-93` | `elements_of` falls through to `leans` when `lineage_elements` is explicitly `[]` (`sect_admission.gd:26-38`). Check `sect.extras.get("lineage_elements")` presence before falling through to `leans` (Contract **C-10**; `sim-data` `Option<Vec<String>>` follow-up in Section 8). |
| `RC6-03-P2-28` | `[REGRESSION]` | `R6_N08:P2-03` | `src/ties/ties_ops.rs` | `write_soft` enmity clears only `other_s` from `outside_cap`, stranding `holder_s`. Clear both endpoints from `outside_cap`. |
| `RC6-03-P2-29` | `[PRE-EXISTING]` | `R6_N08:P2-04`, `R6_H08:P2-7` | `src/ties/tie_tick.rs:559-566,649-650`, `src/ties/ties_pin.rs:171,444` | `apply_repay` skips `repay_friend` when `rec.soft == Some({})` and bypasses `outside_cap`; `apply_betrayal` double-records victim memory on betrayer & sets `favour = Some("")`; `pin_dao_lu_checked` ignores `allow_taboo` on `ket_nghia`/past-tie; `end_record` skips `"companion"`/`"kin"`. Fix all four invariants cleanly. |
| `RC6-03-P2-30` | `[PRE-EXISTING]` | `R6_H08:P2-8`, `R6_N08:P3-02` | `src/ties/tie_inherit.rs:209,228,362` | `inherit_on_death` skips `target == living_killer`, omits `"origin"` in `cause2`, and lacks simultaneous-death feud resolution (`"avenged"`/`"slain"`/`"target_died"`, `tie_tick.gd:561,575,695-700`). Mirror oracle feud inheritance & mutual-death labels. |
| `RC6-03-P2-31` | `[PRE-EXISTING]` | `R6_H08:P2-9` | `src/demographics/mod.rs:355-366,549` | `default_heir_of` compares `(realm_index, power)` instead of `(realm_index, stage, numeric_id)` (`inheritance.gd:377-386`); `npc_death_inner` war-death with empty `location_id` orphans items (`drop_owner = None`) and non-war lethal duel loot diverges. Align comparator and guard empty `location_id` fallback (`home_id`). |
| `RC6-03-P2-32` | `[PRE-EXISTING]` | `R6_H08:P2-10` | `src/demographics/s2_people.rs:358` | Flags `aged_old` at `0.92 * base_life` instead of `0.92 * lifespan` (ignoring `lifespan_bonus`). Compare against `lifespan.max(1.0)`. |
| `RC6-03-P2-33` | `[REGRESSION]` | `R6_N08:P2-05`, `R6_H08:P2-11` *(valid parts only; `observer_watched` claim REJECTED)* | `src/pruning/mod.rs:180-209,301`, `src/pruning/dead_strangers.rs:281-376` | Winter `compact_dead_cast_records` breaks ADR-0002/0017 watchlist invariance by including `w_observer_state` in `protected`, and drops `w_world_ledgers`/dead-tie/chronicle-data (`chronicle`/`milestone`/`era_*`/`year<1200`) blockers; Spring `collect_protected_people_bits` misses prior-player `met_list`, `past_ties`, active `event_stories`, and non-world `event_flags`. Strip `w_observer_state` from Winter (do NOT check `observer_watched` in Winter!), add `w_world_ledgers` + dead-tie + full `is_protected_history_event` blockers, and complete Spring protection set. |
| `RC6-03-P2-34` | `[REGRESSION]` | `R6_X03:X03-22` | `src/pruning/mod.rs:236-254` | Active-quest person protection omits canonical `"issuer_id"` & `"player_id"` keys (`world_ticker_pruning.gd:2045`). Add both keys at `pruning/mod.rs:247`. |
| `RC6-03-P2-35` | `[REGRESSION]` | `R6_N03:P2-3`, `R6_N03:P2-4`, `R6_H03:P2-04` | `src/build_gen/generator.rs:182,187` | `has_companions` treats `Some(Value::Array([]))` `insect_colonies` as `true` (compare `beasts.rs:456`); passes `realm_index` instead of monotonic `peak_realm` (`level_peak`, `build_generator.gd:2055`) to `allocate_npc_masteries_scored`. Check non-empty `insect_colonies` and compute `peak_realm` from `level_peak`. |
| `RC6-03-P2-36` | `[PRE-EXISTING]` | `R6_H08:P2-13` *(non-natal parts)* | `src/build_gen/generator_cache.rs:51-52,142,225`, `src/build_gen/generator.rs:345` | Global single-slot `Mutex` cache key hashes only `.len()` of `items_artifacts.bases` and capability keys (not values); `unspent_tree_points` does not deduplicate `p.tree_nodes`. Hash full capability/artifact-base definitions and deduplicate `p.tree_nodes`. |
| `RC6-03-P2-37` | `[PRE-EXISTING]` | `R6_N08:P2-06`, `R6_H08:P2-14` *(Elo knobs)* | `src/rating_bg_compile/service.rs:18-24,240-355` | `roll_ratings_into_db` leaves stale `prev`/`prev_realm` leaderboard deltas on untouched fighters (`rating_service.gd:2008-2035`), and hardcodes `K_0`/`K_min`/`n_half`/`offset_cap`/`offset_keep` instead of loading from `gd.combat_rankings.config`. Track `_prev_dirty` & reset untouched fighters on next rating batch; load Elo knobs in `configure_from_gd`. |
| `RC6-03-P2-38` | `[REGRESSION]` | `R6_N08:P2-07` *(+ `H08:P2-14` Object `equipped`)* | `src/rating_bg_compile/service.rs:430-630` | `build_ephemeral_key_inner` omits `way_nodes_open` node IDs, `avatar_way_id`, `diagram_preset_foreseen`, non-(4/25) `capabilities`, `Value::Object`-shaped `equipped` item stats, and `natal_seasons_eff`. Extract `src/rating_bg_compile/ephemeral_key.rs` and hash all missing fields (`rating_bg_compile.gd:112-296`). |
| `RC6-03-P2-39` | `[REGRESSION]` | `R6_H08:P2-15` | `tests/world_sects_ties_w12.rs`, `tests/world_sects_ties.rs` | Remaining hollow/incomplete assertions (e.g., `if let Some(Value::Object(map))` in `works_build_best_preserves_array_buildings`). Replace conditional `if let` assertions with unconditional `expect`/`assert_eq!`. |

### Lane `3B` — P3 (`5`: `1 [REGRESSION]`, `4 [PRE-EXISTING]`)

| ID | Tag | Merged Sources | Location | Summary & Concrete Fix Spec |
|---|---|---|---|---|
| `RC6-03-P3-10` | `[REGRESSION]` | `R6_N08:P3-03`, `R6_H08:P1-14`, `R6_H08:P3-4` | `src/rating_bg_compile/service.rs:196`, `src/rating_bg_compile/season_batch.rs:206,245` | `start_ratings_batch` overrides explicit `panel_budget_share = 0.0` back to `0.5`; `run_batch_with_threads` hardcodes `0.5`; `hash_batch_result` omits `panel_coarse`. Use `self.panel_budget_share` directly (already initialized to `0.5`), pass `panel_budget_share` to thread wrapper, and hash `panel_coarse`. |
| `RC6-03-P3-11` | `[PRE-EXISTING]` | `R6_H08:P3-1` | `src/sects/economy.rs` | `season_upkeep_and_tribute` auto-seeds unseeded sects (`sect_economy.gd:210-227` seeds only at worldgen) and `settle_unpaid` refreshes only the dropped track. Gate seeding strictly at worldgen and refresh all tracks on unpaid drop. |
| `RC6-03-P3-12` | `[PRE-EXISTING]` | `R6_H08:P3-2` | `src/ties/ties_cfg.rs`, `src/pruning/mod.rs` | `TiesConfig` and `PruneConfig` lack `from_game_data(&GameData)` loaders. Add `from_game_data` loaders reading `npc_relationships.json` & pruning config. |
| `RC6-03-P3-13` | `[PRE-EXISTING]` | `R6_H08:P3-3` | `src/ties/ties_ops.rs`, `src/ties/ties_ops_debt_feud.rs` | Legacy `ensure_tie_record` fallback fabricates `TieId(1)` and `write_debt_opts` partially clears `outside_cap`. Allocate via `db.ties.next_id()` and clear both endpoints from `outside_cap`. |
| `RC6-03-P3-14` | `[PRE-EXISTING]` | `R6_H08:P3-5` | `src/build_gen/preflight.rs:383-396` | `apply_art_tag_grants` matches `if_tag` against `extra_elements` (chaining risk); oracle `build_preflight_analyzer.gd:1148` matches strictly `element` and `tags`. Remove `lower_extra` matching. |

---

## 6. Mandatory Regression Test Spec (ALL 6 P0 + ALL 42 P1 = 48 Tests)

Every P0 and P1 root cause MUST ship with a deterministic, non-hollow regression test that **fails before the fix** and **passes after**. To avoid breaching the `780` LOC cap, `3A` adds new tests in `tests/world_econ_w13.rs` (plus fixing `src/economy/market_ops_tests.rs`), and `3B` adds new tests in `tests/world_sects_ties_w13.rs` (plus fixing `tests/world_sects_ties_w12.rs`).

### Lane `3A` Mandatory Tests (`17` tests: `3 P0`, `14 P1`)

| RC ID | Test Name & File | Setup & Unconditional Assertions |
|---|---|---|
| `RC6-03-P0-01` | `p0_01_prov_cache_single_access_scale` (`tests/world_econ_w13.rs`) | Region with `access = 0.25`, raw site output `1000.0`; run `s6_provinces` -> `s7_economy` -> `s7a_money` AND `calibrate_markets`. Assert `prov_cache.reg_val_by_class` holds `1000.0` (not `250.0`), and sect `goods_income` & calibrated supply reflect `250.0` (1x `access`), **not** `62.5` (`access^2`). |
| `RC6-03-P0-02` | `p0_02_auction_wtp_anti_flip_and_sect_support_gate` (`tests/world_econ_w13.rs`) | Lot A (`shelf_origin: true`, `v_app=1000`, `reserve=700`); Lot B (non-upgrade fodder for elder of strained sect). Assert Lot A produces **0** finalists (`550 < 700`), and Lot B grants `sect_support == 0` when `g_eval <= 0` or `sect.state == "strained"`. |
| `RC6-03-P0-03` | `p0_03_remote_and_dead_market_auction_rejected` (`tests/world_econ_w13.rs`) | Actor at `l2` (not `l1`) and dead actor at `l1` each call `bulk_sell`, `pawn_item_desk`, `consign_auction_item`, `bulk_buy`, `buy_showcase` at `l1`. Assert ALL 10 calls return `Err` / `ok == false` with zero ledger or inventory mutation. |
| `RC6-03-P1-01` | `p1_01_raise_abode_guards_and_player_upkeep_fade` (`tests/world_econ_w13.rs`) | Grade-1 abode on max-grade-3 site: (a) second `raise_abode` while `pending > 0` fails without charging; (b) remote actor fails; (c) raising past `effective_max_grade` (`3`) fails; (d) `s6_abode` bills player upkeep and increments `unpaid_seasons`/fades when insolvent. |
| `RC6-03-P1-02` | `p1_02_sub_1_lt_micro_sale_no_stone_printing` (`src/economy/market_ops_tests.rs` & `tests/world_econ_w13.rs`) | Live market with populated `d`/`d_last` (`place_demand == Some`); quote & sell `10` units of a `0.15 LT` raw item. Assert total payout is `floor(10 * unit_raw + 1e-6)` (`<= 2 LT`), **never** `10 LT`. |
| `RC6-03-P1-03` | `p1_03_s7_raw_pool_subtracts_demand_and_player_trades` (`tests/world_econ_w13.rs`) | Run 20 seasons of `s7_economy` with steady supply/demand plus player `bulk_buy`/`bulk_sell` (including `0.005` rare good). Assert `classes[cid].pool` stays bounded near equilibrium `stock` (no 100x bloat), reflects `bought_g`/`sold_g`, and preserves `0.005 > 1e-6`. |
| `RC6-03-P1-04` | `p1_04_formula_l1_local_prices_and_region_trades` (`tests/world_econ_w13.rs`) | Two regions under one market (surplus region `r1`, deficit region `r2`, `access < 1`); record player buy in `r2` and run `s7_economy`. Assert `r1.p_loc < m.p < r2.p_loc`, `m.regions["r2"].trades` persists and decays over seasons. |
| `RC6-03-P1-05` | `p1_05_formula_de_demand_before_spoilage` (`tests/world_econ_w13.rs`) | Market with `stock = 100`, `supply = 0`, `demand = 100`, `dk = 0.5`. Assert `short == 0.0` and `spoil == 0.0` (buyers consume `100` before spoilage, leaving `0` to spoil, rather than spoiling `50` and causing `short == 50`). |
| `RC6-03-P1-06` | `p1_06_gp_setbacks_single_roll_and_shock_mult` (`tests/world_econ_w13.rs`) | 4-season `beast_tide` + `raid` + `conquest` on province with GP & `warding_wall`: assert `beast_tide` triggers at most 1 setback roll per onset, `raid` queues a shock, `conquest` does not double-roll `war_raid`, and `provinces_events` applies `province_shock_mult`. |
| `RC6-03-P1-07` | `p1_07_gp_paying_sect_precedence_no_founder_fallback` (`tests/world_econ_w13.rs`) | Test 4 places: (a) `owner_player_id` set -> `None` (player-owned); (b) `wilderness` -> `None`; (c) conquered `region.holder = "s2"` with `founder_sect_id = "s1"` -> `Some(s2)`; (d) unheld region with `founder_sect_id = "s1"` -> `None`. |
| `RC6-03-P1-08` | `p1_08_manual_leaks_v1_schema_20_rolls_dist_and_prune` (`tests/world_econ_w13.rs`) | Seed v1-schema leak (`owner_sect_id`/`seller_id`/`seasons_remaining: 20`) + missing-tile leak; tick 20 seasons. Assert v1 leak survives & rolls **exact 20** times (not 21), missing-tile leak uses `dist = d_reach` (not `0.0`), and discovered leaks are pruned. |
| `RC6-03-P1-09` | `p1_09_auction_house_lot_forbids_zero_stone_self_subsidy` (`tests/world_econ_w13.rs`) | House lot (`reserve = 500`, `house_target = Sect(s1)`) bid on by `s1` elder with `cash = 0` relying on `s1` support. Assert lot is **NOT** sold for `0` stones (either rejected or marked unsold), while a consigned lot still allows valid `RC03-P1-11` self-subsidy. |
| `RC6-03-P1-10` | `p1_10_legacy_unsold_lot_no_double_refund` (`tests/world_econ_w13.rs`) | Legacy non-escrow lot (`deposit = 100`, `fee_due = 20`) with pool headroom `50` goes unsold. Assert `credited_cash + pending_refund + fee_forfeited == 100.0` (exact conservation; no double credit of the `50` shortfall). |
| `RC6-03-P1-11` | `p1_11_non_live_province_buildings_never_billed_or_ruined` (`tests/world_econ_w13.rs`) | Province containing `storehouse`, `market_hall`, `warding_wall` (`live: false`) and bankrupt payer sect. Run `s7a_money` upkeep 8 seasons. Assert `upkeep_due == 0.0` and none of the three transition to `"ruined"`. |
| `RC6-03-P1-12` | `p1_12_retarget_damaged_gp_preserves_pool_lt` (`tests/world_econ_w13.rs`) | Damaged GP with `pool_lt = 400`, `player_pledged_stage = 200`; call `ensure_stage_order` / `open_sect_project`. Assert `pool_lt` is preserved (`min(400, new_target_cost)`) rather than wiped to `0`. |
| `RC6-03-P1-13` | `p1_13_formula_f_flows_and_crafted_config_knobs` (`tests/world_econ_w13.rs`) | Two linked markets at season 1 with large price gap + custom `economy.json:crafted` (`tp_by_realm`/`v_lo`/`fill_tol`). Assert flows respect season-1 reserve floor & pre-settlement Formula F `q_close`/`safe_ab`, and crafted demand/plan responds to `tp_by_realm`/`v_lo`/`fill_tol`. |
| `RC6-03-P1-14` | `p1_14_outbound_barter_auction_sell_refunds_side_tree_and_valid_id` (`tests/world_econ_w13.rs`) | Player invests 2 side-tree points into an artifact, then transfers via `barter_commit` (including stack-merge), `consign_auction_item`, and `bulk_sell`. Assert side-tree points are refunded in all 3 paths and `barter_commit` returns live post-merge `ItemId`s present in `db.items`. |

### Lane `3B` Mandatory Tests (`31` tests: `3 P0`, `28 P1`)

| RC ID | Test Name & File | Setup & Unconditional Assertions |
|---|---|---|
| `RC6-03-P0-04` | `p0_04_works_build_best_schema_kind_due_repair_and_track` (`tests/world_sects_ties_w13.rs`) | Province with two buildings + ruined `mine_works` + sect with `holdings` budget. Run `build_best_with_gd`. Assert: (a) existing buildings are NOT clobbered; (b) new build sets `state: "building"` + `left > 0`; (c) `kind_due` receives goods share; (d) repair charges `0.5x`; (e) zero `"auto"` track key created; (f) `builds_per_season = 2` & `save_seasons_max = 8` honored. |
| `RC6-03-P0-05` | `p0_05_sect_dials_converge_to_neutral_no_ratchet` (`tests/world_sects_ties_w13.rs`) | Sect with `dials["expansion"] = 4` and neutral needs (`nd = 0`, `pull = 0`). Run 3 ticks of `update_sect_states_and_dials`. Assert dial steps `4 -> 3 -> 2` and stabilizes at `2` (never stuck at `4` or ratcheting to `0`/`4`). |
| `RC6-03-P0-06` | `p0_06_build_gen_alloc_profile_and_keystone_boost` (`tests/world_sects_ties_w13.rs`) | Core Formation (`realm = 2`) NPC with 1 technique and NO initial keystone, plus Foundation (`realm = 1`) non-authored NPC. Assert: (a) Core Formation NPC gets `PROF_BOOST_SYNERGY_KS` set (`has_initial_keystone == false`) and `PROF_HAS_BUILD_ARTS` + populated `active_tags`/`dmg_tags`; (b) `realm = 1` non-authored NPC gets `PROF_FORBID_KEYSTONES` and allocates 0 `KS_NEVER_GREEDY` keystones. |
| `RC6-03-P1-15` | `p1_15_force_succession_claim_and_loss_cleanup` (`tests/world_sects_ties_w13.rs`) | Trigger `force_succession` for sect with eligible player elder. Assert `pending_head_succession` has `status == "open"`, `sect_id`, `player_id`, `contender_id`, `opened_season`; assert `claim_sect_succession` succeeds (no `seat_occupied` deadlock); assert on a separate challenge loss `pending_head_succession` is cleared. |
| `RC6-03-P1-16` | `p1_16_dissolve_minor_sect_transfers_bare_holder_and_clears_leader` (`tests/world_sects_ties_w13.rs`) | Minor sect (`treasury = 500`, `leader_id = Some("p5")`) in region with bare `holder = "s1"` (`mk:s1` exists). Run `dissolve_minor_sect`. Assert `pool:s1` increases by `500`, `sect.leader_id == None`, and `db.ledger_gap() == 0`. |
| `RC6-03-P1-17` | `p1_17_hereditary_clan_kin_ties_and_fail_cooldown_cfg` (`tests/world_sects_ties_w13.rs`) | Hereditary clan sect whose leader dies leaving a sibling linked via `pin["kin"]` (realm 2) vs non-kin elder (realm 2) + custom `fail_cooldown_seasons = 9` & `politics.hereditary_clan_kin_realm_bonus = 1`. Assert kin sibling wins and config reads `fail_cooldown_seasons == 9`. |
| `RC6-03-P1-18` | `p1_18_sect_economy_cache_key_includes_pay_by_state` (`tests/world_sects_ties_w13.rs`) | Two `GameData` configs differing ONLY in `pay_by_state["strained"]` (`0.5` vs `0.2`). Assert `SectEconomyConfig::cache_key` differs and explicit config threading yields exact per-world stipend multipliers without cross-world bleed. |
| `RC6-03-P1-19` | `p1_19_upkeep_works_pro_rata_and_great_projects` (`tests/world_sects_ties_w13.rs`) | Sect with 2 province buildings + 1 upkept Great Project and cash covering 60% of PB bill + 0% of GP bill. Assert PB rows settle pro-rata (`pb_paid / pb_cash`) and GP receives `pending_upkeep = -1` (and `1` + `BurnGreatProject` when funded). |
| `RC6-03-P1-20` | `p1_20_conclude_war_missing_war_is_noop` (`tests/world_sects_ties_w13.rs`) | Call `conclude_war(db, s1, s2, ...)` when no active war exists between `s1` and `s2`. Assert `Ok(false)`, zero region transfers, and `s2.status == Some("active")`. |
| `RC6-03-P1-21` | `p1_21_resolve_wars_reads_target_vassal_def_mult` (`tests/world_sects_ties_w13.rs`) | Open a `"vassal"` war storing target under `"target_vassal"` on a minor vassal whose overlord has `ho_thanh_dai_tran` on its seat. Assert `resolve_wars_with_stats` computes non-seat `def_mult` for the vassal target, not the overlord's seat fortress multiplier. |
| `RC6-03-P1-22` | `p1_22_diplomacy_gated_refunds_on_inner_failure` (`tests/world_sects_ties_w13.rs`) | Call `diplomacy_action_gated_with_gd` with valid stones/contribution but an invalid inner transition (e.g., already in pact/war). Assert `false` returned AND both player stones and sect contribution are 100% unchanged (`db.ledger_gap() == 0`). |
| `RC6-03-P1-23` | `p1_23_join_sect_succeeds_at_branch_hall` (`tests/world_sects_ties_w13.rs`) | Place eligible loose cultivator at a branch hall (`hall_of: "thuy_vi"`, `kind: "sect_hall"`, distinct from `sect.hq_place_id`). Call `join_sect`. Assert `ok == true` and `p.sect_id == Some("s1")`. |
| `RC6-03-P1-24` | `p1_24_treasury_stock_for_deterministic_3_to_6_slots` (`tests/world_sects_ties_w13.rs`) | Load live `GameData`, call `treasury_stock_for` for a great sect and minor sect across two seasons. Assert `3..=6` deterministic items per call, valid contribution/stone prices, rotation across seasons, and bit-identical repeatability. |
| `RC6-03-P1-25` | `p1_25_families_link_skips_dead_siblings` (`tests/world_sects_ties_w13.rs`) | Parent with dead child `p1` (`alive: false`); link newborn `p2` via `Families::link`. Assert zero `"kin"` tie created between `p1` and `p2`, and `compact_dead_strangers` compacts `p1`. |
| `RC6-03-P1-26` | `p1_26_notable_ignores_outer_authored_rank` (`tests/world_sects_ties_w13.rs`) | Realm-0 NPC with `authored_rank = Some("ngoai_mon")` vs `Some("truong_lao")`. Assert `notable(&db, outer) == false` and `notable(&db, elder) == true`. |
| `RC6-03-P1-27` | `p1_27_rule6_notable_gate_ket_nghia_and_dao_lu_opts` (`tests/world_sects_ties_w13.rs`) | Two non-notable, non-authored NPCs attempt `add_pinned_opts(..., "ket_nghia", authored=false)` -> assert rejected (`false`); verify `add_pinned_opts(..., "dao_lu", ...)` enforces `pin_dao_lu_checked` monogamy/kin guards. |
| `RC6-03-P1-28` | `p1_28_clear_spouse_field_preserves_late_spouse_all_death_reasons` (`tests/world_sects_ties_w13.rs`) | End `dao_lu` tie with reasons `"avenged"`, `"target_died"`, `"natural_death"`, and `!other_alive`. Assert `spouse_id == None` AND `late_spouse` / `late_dao_lu` is preserved in every case. |
| `RC6-03-P1-29` | `p1_29_widow_status_reads_typed_aged_old` (`tests/world_sects_ties_w13.rs`) | Widowed spouse with typed `p.aged_old = true` and empty `p.extras`. Assert `widow_status_for` returns the aged-old widow classification. |
| `RC6-03-P1-30` | `p1_30_owner_has_active_beast_pen_exact_key_level_dormant` (`tests/world_sects_ties_w13.rs`) | Test 4 homes: (a) `works["beast_pen"].level = 1`, not dormant -> `true`; (b) `works["beast_pen"].level = 0` -> `false`; (c) `"beast_pen"` in `dormant` -> `false`; (d) `abode.grade = 3` without `beast_pen` -> `false`. |
| `RC6-03-P1-31` | `p1_31_sect_effective_capacity_uses_institutions_and_mult` (`tests/world_sects_ties_w13.rs`) | Sect with `levels["holdings"] = 5`, `levels["institutions"] = 1`, `capacity_mult = 1.5`. Assert `sect_effective_capacity` scales strictly with `institutions = 1` * `1.5`, unaffected by changing `holdings`. |
| `RC6-03-P1-32` | `p1_32_credit_level_peak_points_when_gd_none` (`tests/world_sects_ties_w13.rs`) | Advance NPC across a stage boundary and a realm breakthrough via `run_s2_people` (`gd_opt = None`). Assert `p.tree_points` includes both stage and breakthrough bonuses matching `ladder::points_total(gd, new_peak) - ladder::points_total(gd, old_peak)`. |
| `RC6-03-P1-33` | `p1_33_s2_people_skips_player_beasts_and_decrements_realm_snaps` (`tests/world_sects_ties_w13.rs`) | Old player-owned beast (`age >= lifespan`) + dying `realm = 4` (`HT`) NPC. Run `run_s2_people`. Assert player beast is NOT aged/killed or added to `npc_beasts`, and `snap_ht` decrements on the HT NPC's death. |
| `RC6-03-P1-34` | `p1_34_duels_is_watched_checks_typed_observer_watched` (`tests/world_sects_ties_w13.rs`) | Duelist with `p.observer_watched = Some(true)` and empty `w_observer_state`. Assert `is_watched` returns `true` and spectator replay is captured. |
| `RC6-03-P1-35` | `p1_35_prune_old_events_immortal_news_data_keys_and_newest_256` (`tests/world_sects_ties_w13.rs`) | Seed 300 old events including: immortal `news: true` duel, player-in-`data["killer_id"]`, nested `w_world_ledgers` actor, `cast_life` lull, and 300 watched agency events. Run `prune_old_events`. Assert immortal news, `data`-actor, and nested-ledger events survive; `cast_life` lull prunes; `archived_events` keeps the **newest 256**. |
| `RC6-03-P1-36` | `p1_36_gc_items_exempts_cast_active_arc_and_immediate_stranger_gc` (`tests/world_sects_ties_w13.rs`) | Seed mundane T1 items owned by (a) dead `cast_key` NPC, (b) dead active-arc NPC, (c) dead stranger (died 1 year ago), (d) unowned, plus living `prior_player` clutter. Run GC + clutter compaction. Assert (a), (b), and `prior_player` items survive while (c) and (d) are collected immediately. |
| `RC6-03-P1-37` | `p1_37_build_gen_seeds_empty_tree_nodes_via_npc_start` (`tests/world_sects_ties_w13.rs`) | Newborn NPC with `tree_nodes = []`, `tree_points = 5`, `linh_can = {"moc": 60}`. Run `on_stage_up` / `generate_npc_build`. Assert `p.tree_nodes` is seeded with `npc_start` and allocates `> 0` non-start nodes. |
| `RC6-03-P1-38` | `p1_38_sync_natal_pause_dao_mods_slot_check_and_cap3` (`tests/world_sects_ties_w13.rs`) | Core Formation NPC with Dao Do `+1 artifact_slots` node, `capability(3)`, and natal artifact slotted in Extra slot #1 while another artifact overflows slot #N. Assert `natal_paused == false` when natal fits, and when paused `natal_base_seasons` banks at 2x speed under `capability(3)`. |
| `RC6-03-P1-39` | `p1_39_way_points_spent_uses_dao_node_cost_2` (`tests/world_sects_ties_w13.rs`) | NPC with 3 non-start Way nodes open in `way_nodes_open` and `tree_points = None`. Assert `unspent_tree_points` deducts `3 * 2 = 6` points (from `dao.json:constants.dao_node_cost`), not `3`. |
| `RC6-03-P1-40` | `p1_40_roll_ratings_enforces_realm_panels_before_and_snapshot_sig` (`tests/world_sects_ties_w13.rs`) | Snapshot fighter at `realm = 1` with `sig_t0`, then mutate fighter before `roll_ratings_into_db`: (a) fighter breaks through to `realm = 2` -> assert stale `realm = 1` panel is skipped; (b) fighter equips upgrade at `realm = 1` -> assert committed `rec.sig == sig_t0` (NOT commit-time `sig_t1`), keeping fighter stale for next batch. |
| `RC6-03-P1-41` | `p1_41_season_batch_panel_budget_no_overshoot_and_coarse_fit` (`tests/world_sects_ties_w13.rs`) | Live-sized ladder (`-256..=416`, `probe_fights = 8`) with `panel_budget = 90` and mixed full + coarse panels. Assert `used_fights <= panel_budget` (zero overshoot) and coarse panels still run when full panels cannot fit. |
| `RC6-03-P1-42` | `resolve_wars_weariness_truce_uses_pipe_key` (`tests/world_sects_ties_w12.rs` — fix in place) | Seed real weariness fields above truce threshold; unconditionally `let map = tc.expect("truce_count must exist");`, assert `map.contains_key("s1\|s2")`, `!map.contains_key("s1:s2")`, and `relation == "truce"`. |

---

## 7. Tight-LOC Split Watchlist (`<= 780` Rust Cap)

All `sim-world` files currently `>= 630` physical LOC (exact counts from live repo). **RED (`>= 720` LOC)** files with Wave 13 fixes **MUST** be split into sibling modules inside their owning sub-lane before adding logic.

| Physical LOC | File | Lane | Status | Wave 13 RCs Touching File | Mandatory Split Strategy (`<= 780` LOC) |
|---:|---|---|---|---|---|
| **779** | `tests/world_sects_ties.rs` | `3B` | **RED (1 LOC left)** | `P2-39` | Freeze size; place ALL new `3B` regression tests in new **`tests/world_sects_ties_w13.rs`**. |
| **776** | `src/economy/world_money.rs` | `3A` | **RED (4 LOC left)** | `P2-01` | Extract stipend/desertion helpers to `world_money_late.rs` or new `src/economy/world_money_stipends.rs`. |
| **774** | `src/auctions/bidding.rs` | `3A` | **RED (6 LOC left)** | **`P0-02`** | **MUST SPLIT**: move WTP appraisal/finalist selection into new **`src/auctions/bidding_wtp.rs`**. |
| **768** | `src/rating_bg_compile/service.rs` | `3B` | **RED (12 LOC left)** | **`P1-40`**, `P2-37`, `P2-38`, `P3-10` | **MUST SPLIT**: move `build_ephemeral_key*` (~230 LOC) into new **`src/rating_bg_compile/ephemeral_key.rs`**. |
| **768** | `src/build_gen/generator.rs` | `3B` | **RED (12 LOC left)** | **`P0-06`**, **`P1-37`**, **`P1-38`**, `P2-35`, `P2-36` | **MUST SPLIT**: add **`src/build_gen/alloc_profile.rs`** (`_build_alloc_profile_core`) and move `sync_natal_pause*` (~160 LOC) to **`src/build_gen/natal_pause.rs`**. |
| **764** | `src/provinces/provinces_season.rs` | `3A` | **RED (16 LOC left)** | **`P0-01`**, `P2-08`, `P2-17` | **MUST SPLIT**: move GP herb/flow forwarding & building projection helpers into **`src/provinces/provinces_season_steps.rs`**. |
| **757** | `src/provinces/great_projects.rs` | `3A` | **RED (23 LOC left)** | **`P1-07`**, `P2-11` | **MUST SPLIT** if growing: extract holder/allocation planning (`paying_sect`, `plan_sect_allocation`) to **`src/provinces/great_projects_plan.rs`**. |
| **750** | `src/ties/tie_tick.rs` | `3B` | **RED (30 LOC left)** | **`P1-27`**, `P2-29` | Split betrayal/repay handlers into **`src/ties/tie_tick_ops.rs`** if approaching 760 LOC. |
| **734** | `src/sects/economy.rs` | `3B` | **RED (46 LOC left)** | **`P1-18`**, **`P1-24`**, `P3-11` | **MUST SPLIT**: put `treasury_stock_for` (~150 LOC) in new **`src/sects/economy_treasury.rs`**. |
| **729** | `src/ties/ties_ops.rs` | `3B` | **RED (51 LOC left)** | **`P1-26`**, `P2-28`, `P3-13` | Monitor; keep edits compact (~20 LOC net). |
| **726** | `src/sects/members.rs` | `3B` | **RED (54 LOC left)** | **`P1-18`**, **`P1-23`**, `P2-25`, `P2-26` | **MUST SPLIT**: move `buy_sect_item`/`learn_sect_manual`/`dispatch_disciple_errand` guards to `src/sects/members_ops.rs` (currently `< 400` LOC). |
| **723** | `src/economy/world_money_late.rs` | `3A` | **RED (57 LOC left)** | **`P0-01`**, **`P1-11`**, `P2-08`, `P3-07`, `P3-08` | **MUST SPLIT** if `> 750`: move `run_treasury_rule` + `settle_death` to **`src/economy/world_money_treasury.rs`**. |
| 716 | `src/economy/goods.rs` | `3A` | AMBER | `P2-04`, `P3-03` | Small delta (~15 LOC); stays `<= 740`. |
| 702 | `src/sects/wars.rs` | `3B` | AMBER | **`P1-20`**, `P2-24` | Small delta (~25 LOC); stays `<= 730`. |
| 688 | `src/auctions/clearing_settle.rs` | `3A` | AMBER | **`P1-09`**, **`P1-10`**, `P3-01` | ~40 LOC delta; stays `<= 740`. |
| 686 | `src/provinces/great_projects_tick.rs` | `3A` | AMBER | **`P1-06`**, `P2-12` | ~45 LOC delta; watch 750 threshold. |
| 681 | `src/auctions/mod.rs` | `3A` | AMBER | **`P0-03`**, **`P1-14`**, `P2-19`, `P3-01` | ~50 LOC delta; watch 750 threshold. |
| 671 | `src/demographics/mod.rs` | `3B` | WATCH | `P2-31` | ~20 LOC delta. |
| 665 | `src/auctions/pool.rs` | `3A` | WATCH | *(none)* | Clean. |
| 660 | `src/provinces/map_production_local.rs` | `3A` | WATCH | *(none)* | Clean. |
| 655 | `src/sects/succession.rs` | `3B` | WATCH | **`P1-15`**, **`P1-16`**, **`P1-17`**, **`P1-18`** | **LIKELY SPLIT** (~100 LOC delta -> extract `hereditary_clan` / Rule 28 gates to **`src/sects/succession_trial.rs`**). |
| 651 | `src/provinces/map_production.rs` | `3A` | WATCH | *(none)* | Clean. |
| 639 | `src/sects/politics.rs` | `3B` | WATCH | **`P0-05`**, **`P1-18`**, `P2-22` | ~45 LOC delta; stays `<= 700`. |
| 638 | `src/provinces/buildings.rs` | `3A` | WATCH | **`P1-11`**, `P2-06`, `P3-02` | ~25 LOC delta. |
| 635 | `src/economy/market_ops.rs` | `3A` | WATCH | **`P0-03`**, **`P1-03`**, `P2-05`, `P3-03`, `P3-04` | ~60 LOC delta; watch 720 threshold. |
| 634 | `src/economy/world_economy.rs` | `3A` | WATCH | **`P0-01`**, **`P1-03`**, **`P1-04`**, **`P1-05`**, `P3-06` | **LIKELY SPLIT** (~110 LOC delta -> extract Formula L1 `p_loc`/pool compose to **`src/economy/world_economy_local.rs`**). |
| 632 | `src/pruning/items_clutter.rs` | `3B` | WATCH | **`P1-36`** | ~60 LOC delta; stays `<= 710`. |
| *(510)* | `src/sects/works.rs` | `3B` | WATCH | **`P0-04`**, **`P1-19`** | **WILL EXCEED 780** after full `sect_works.gd` port -> split scoring into **`src/sects/works_eval.rs`**. |

---

## 8. Cross-Crate Handoffs (Out of `sim-world` Scope)

These items from the 6 cross-cutting audit reports reference `sim-world` contracts or callers, but the defect and writable files belong to sibling crates. Routed strictly outside `3A`/`3B`:

| Target Crate / Lane | Source IDs | Summary & Contract Link |
|---|---|---|
| **`sim-story`** (`RC6_04`) | `R6_X03:X03-01` (P0) | `abs_season_of_db` computes `year * 4 + w_clock["season"]` (doubling `abs_season`). Fix to read `w_clock["season"]` directly (Contract **C-08**). |
| **`sim-story`** (`RC6_04`) | `R6_N20:P0-04` (P0 slice) | `interaction/service.rs:403,416` writes `extras["co_residing"] = Bool(true)` instead of `extras["co_residing_with"] = String(partner_id)`, breaking `sim-world/ties/tie_tick.rs:419` relocation (Contract **C-04**). |
| **`sim-session`** (`RC6_05`) | `R6_X03:X03-06` (P1), `X03-07` (P1), `X03-08` (P1) | `OpenAbode` string schema `qi["abode"]="p1"` (Contract **C-03**); `abode_herbs` double-prefix `pool:mk:s*`; `op_barter_tier1` bypassing `sim-world/economy/barter.rs` Tier-2 guards. |
| **`sim-session`** (`RC6_05`) | `R6_X03:X03-10` (P1 slice), `X03-11` (P1), `X03-12` (P1 slice) | Persist `ObserverWatch`/`ObserverPinReplay` to `WorldDb` (`observer_watched` / `w_observer_state`); pass `S3` `war_deaths` to `S10b`; pass `Some(&gd)` to `run_s2_people` in `WorldTicker`. |
| **`sim-session`** (`RC6_05`) | `R6_X03:X03-16` (P1), `X03-19` (P2 slice), `X03-20` (P2), `X03-21` (P2), `X03-23` (P2) | `MarketView` claim-box key `claim:<place>:<pid>` + cargo/shadow lots (Contract **C-09**); `TravelCostMatrix` cache invalidation; typed-vs-`extras` crafted/fallen split-brain; God Mode death bypassing `demographics::npc_death`; `worldgen_history_events.rs` writing `0..=3` into `w_clock["season"]` (Contract **C-08**). |
| **`sim-session`** (`RC6_05`) | `R6_N03:P1-2` (P1), `R6_N03:P3-2`/`R6_H03:P1-05` (P1/P3), `R6_H03:P1-08` (P1) | Home formation density + `land_match_mult` in cultivation; populate `SheetContext::dormant_formations` in `fight_compile_sheet.rs` (Contract **C-03**); pass full `NpcMasteryContext` & `peak_realm` in `worldgen_history.rs`. |
| **`sim-session` + `web`** (`RC6_05` / `RC6_06`) | `R6_N20:P0-01/02/03/04`, `P1-01..05`, `P1-07`, `P1-08` (view wiring), `P1-09..12`, `P2-01..08`, `P3-01` | Auction `player_entered` (`live_state["active"]`); Shadow Desk UI+action; Market `cargo_weight`/`cargo_capacity` & unit mismatch; `co_residing` in `views/story.rs` & `actions/story_life.rs` (Contract **C-04**); wire `SectEconomy::treasury_stock_for` into `views/world.rs:219-247` (Contract **C-07**); Vassal levers; Barter boot/peers; GP repair 50-LT clamp; CharacterFinder beasts/switches. |
| **`sim-data`** (`RC6_01`) | `R6_N02:R6-N02-01`, `R6-N02-05`; `RC6-03-P2-27` companion | `PersonRecord` positional serde slot shift; `templates_released` guard; upgrade `SectRecord.lineage_elements` to `Option<Vec<String>>` so omitted vs explicit `[]` is lossless (Contract **C-10**). |
| **`sim-rules`** (`RC6_02`) | `R6_N03:P2-7` / `R6_H03:P2-06` (P2 slice) | `cong_phap` / `cong_phap_progress` template fallback when `PersonTechRecord::def` is `None`. |

---

## Appendix A — Complete 140-Item Raw-to-Root-Cause Traceability Table

Every in-scope raw item (`7 P0 + 55 P1 + 55 P2 + 23 P3 = 140`) maps to exactly one row below (`101 PRIMARY + 37 DUP + 2 FP = 140`).

| Raw Finding | Raw Sev | Disposition | Target ID | Lane |
|---|---|---|---|---|
| `R6_N07:P0-1` | P0 | PRIMARY | `RC6-03-P0-01` | `3A` |
| `R6_N07:P0-2` | P0 | PRIMARY | `RC6-03-P0-02` | `3A` |
| `R6_N07:P0-3` | P0 | PRIMARY | `RC6-03-P0-03` | `3A` |
| `R6_N07:P1-1` | P1 | PRIMARY | `RC6-03-P1-01` | `3A` |
| `R6_N07:P1-2` | P1 | PRIMARY | `RC6-03-P1-02` | `3A` |
| `R6_N07:P1-3` | P1 | PRIMARY | `RC6-03-P1-03` | `3A` |
| `R6_N07:P1-4` | P1 | PRIMARY | `RC6-03-P1-04` | `3A` |
| `R6_N07:P1-5` | P1 | PRIMARY | `RC6-03-P1-05` | `3A` |
| `R6_N07:P1-6` | P1 | PRIMARY | `RC6-03-P1-06` | `3A` |
| `R6_N07:P1-7` | P1 | PRIMARY | `RC6-03-P1-07` | `3A` |
| `R6_N07:P1-8` | P1 | PRIMARY | `RC6-03-P1-08` | `3A` |
| `R6_N07:P1-9` | P1 | PRIMARY | `RC6-03-P1-09` | `3A` |
| `R6_N07:P1-10` | P1 | PRIMARY | `RC6-03-P1-13` | `3A` |
| `R6_N07:P2-1` | P2 | PRIMARY | `RC6-03-P2-01` | `3A` |
| `R6_N07:P2-2` | P2 | PRIMARY | `RC6-03-P2-02` | `3A` |
| `R6_N07:P2-3` | P2 | PRIMARY | `RC6-03-P2-03` | `3A` |
| `R6_N07:P2-4` | P2 | PRIMARY | `RC6-03-P2-04` | `3A` |
| `R6_N07:P2-5` | P2 | PRIMARY | `RC6-03-P2-05` | `3A` |
| `R6_N07:P2-6` | P2 | DUP | `RC6-03-P1-14` | `3A` |
| `R6_N07:P2-7` | P2 | PRIMARY | `RC6-03-P2-06` | `3A` |
| `R6_N07:P2-8` | P2 | PRIMARY | `RC6-03-P2-07` | `3A` |
| `R6_N07:P2-9` | P2 | PRIMARY | `RC6-03-P2-08` | `3A` |
| `R6_N07:P3-1` | P3 | DUP | `RC6-03-P2-16` | `3A` |
| `R6_N07:P3-2` | P3 | PRIMARY | `RC6-03-P3-01` | `3A` |
| `R6_N07:P3-3` | P3 | PRIMARY | `RC6-03-P2-18` | `3A` |
| `R6_H07:P1-01` | P1 | DUP | `RC6-03-P0-01` | `3A` |
| `R6_H07:P1-02` | P1 | DUP | `RC6-03-P0-01` | `3A` |
| `R6_H07:P1-03` | P1 | PRIMARY | `RC6-03-P1-11` | `3A` |
| `R6_H07:P1-04` | P1 | PRIMARY | `RC6-03-P1-10` | `3A` |
| `R6_H07:P1-05` | P1 | DUP | `RC6-03-P1-01` | `3A` |
| `R6_H07:P1-06` | P1 | DUP | `RC6-03-P0-03` | `3A` |
| `R6_H07:P1-07` | P1 | DUP | `RC6-03-P1-13` | `3A` |
| `R6_H07:P1-08` | P1 | PRIMARY | `RC6-03-P1-12` | `3A` |
| `R6_H07:P1-09` | P1 | DUP | `RC6-03-P1-09` | `3A` |
| `R6_H07:P2-01` | P2 | DUP | `RC6-03-P1-02` | `3A` |
| `R6_H07:P2-02` | P2 | DUP | `RC6-03-P2-16` | `3A` |
| `R6_H07:P2-03` | P2 | DUP | `RC6-03-P1-13` | `3A` |
| `R6_H07:P2-04` | P2 | DUP | `RC6-03-P2-07` | `3A` |
| `R6_H07:P2-05` | P2 | PRIMARY | `RC6-03-P2-09` | `3A` |
| `R6_H07:P2-06` | P2 | DUP | `RC6-03-P1-14` | `3A` |
| `R6_H07:P2-07` | P2 | PRIMARY | `RC6-03-P2-10` | `3A` |
| `R6_H07:P2-08` | P2 | PRIMARY | `RC6-03-P2-11` | `3A` |
| `R6_H07:P2-09` | P2 | PRIMARY | `RC6-03-P2-12` | `3A` |
| `R6_H07:P2-10` | P2 | FP | `FP-01` | — |
| `R6_H07:P2-11` | P2 | PRIMARY | `RC6-03-P2-13` | `3A` |
| `R6_H07:P2-12` | P2 | PRIMARY | `RC6-03-P2-14` | `3A` |
| `R6_H07:P2-13` | P2 | DUP | `RC6-03-P1-08` | `3A` |
| `R6_H07:P2-14` | P2 | PRIMARY | `RC6-03-P2-16` | `3A` |
| `R6_H07:P2-15` | P2 | PRIMARY | `RC6-03-P2-17` | `3A` |
| `R6_H07:P2-16` | P2 | DUP | `RC6-03-P2-18` | `3A` |
| `R6_H07:P2-17` | P2 | DUP | `RC6-03-P0-02` | `3A` |
| `R6_H07:P2-18` | P2 | PRIMARY | `RC6-03-P2-19` | `3A` |
| `R6_H07:P3-01` | P3 | PRIMARY | `RC6-03-P3-02` | `3A` |
| `R6_H07:P3-02` | P3 | PRIMARY | `RC6-03-P3-03` | `3A` |
| `R6_H07:P3-03` | P3 | PRIMARY | `RC6-03-P3-04` | `3A` |
| `R6_H07:P3-04` | P3 | PRIMARY | `RC6-03-P3-05` | `3A` |
| `R6_H07:P3-05` | P3 | DUP | `RC6-03-P1-03` | `3A` |
| `R6_H07:P3-06` | P3 | PRIMARY | `RC6-03-P3-06` | `3A` |
| `R6_H07:P3-07` | P3 | PRIMARY | `RC6-03-P3-07` | `3A` |
| `R6_H07:P3-08` | P3 | PRIMARY | `RC6-03-P3-08` | `3A` |
| `R6_H07:P3-09` | P3 | FP | `FP-02` | — |
| `R6_H07:P3-10` | P3 | DUP | `RC6-03-P2-15` | `3A` |
| `R6_H07:P3-11` | P3 | PRIMARY | `RC6-03-P3-09` | `3A` |
| `R6_H07:P3-12` | P3 | DUP | `RC6-03-P1-01` | `3A` |
| `R6_N08:P1-01` | P1 | PRIMARY | `RC6-03-P1-15` | `3B` |
| `R6_N08:P1-02` | P1 | PRIMARY | `RC6-03-P1-16` | `3B` |
| `R6_N08:P1-03` | P1 | DUP | `RC6-03-P0-04` | `3B` |
| `R6_N08:P1-04` | P1 | PRIMARY | `RC6-03-P1-25` | `3B` |
| `R6_N08:P1-05` | P1 | PRIMARY | `RC6-03-P1-26` | `3B` |
| `R6_N08:P1-06` | P1 | PRIMARY | `RC6-03-P1-27` | `3B` |
| `R6_N08:P1-07` | P1 | PRIMARY | `RC6-03-P1-30` | `3B` |
| `R6_N08:P1-08` | P1 | PRIMARY | `RC6-03-P1-31` | `3B` |
| `R6_N08:P1-09` | P1 | PRIMARY | `RC6-03-P1-32` | `3B` |
| `R6_N08:P1-10` | P1 | PRIMARY | `RC6-03-P1-35` | `3B` |
| `R6_N08:P1-11` | P1 | PRIMARY | `RC6-03-P1-36` | `3B` |
| `R6_N08:P1-12` | P1 | PRIMARY | `RC6-03-P1-37` | `3B` |
| `R6_N08:P1-13` | P1 | PRIMARY | `RC6-03-P1-38` | `3B` |
| `R6_N08:P1-14` | P1 | PRIMARY | `RC6-03-P1-40` | `3B` |
| `R6_N08:P1-15` | P1 | PRIMARY | `RC6-03-P1-41` | `3B` |
| `R6_N08:P2-01` | P2 | PRIMARY | `RC6-03-P2-20` | `3B` |
| `R6_N08:P2-02` | P2 | PRIMARY | `RC6-03-P2-21` | `3B` |
| `R6_N08:P2-03` | P2 | PRIMARY | `RC6-03-P2-28` | `3B` |
| `R6_N08:P2-04` | P2 | PRIMARY | `RC6-03-P2-29` | `3B` |
| `R6_N08:P2-05` | P2 | PRIMARY | `RC6-03-P2-33` | `3B` |
| `R6_N08:P2-06` | P2 | PRIMARY | `RC6-03-P2-37` | `3B` |
| `R6_N08:P2-07` | P2 | PRIMARY | `RC6-03-P2-38` | `3B` |
| `R6_N08:P3-01` | P3 | DUP | `RC6-03-P2-22` | `3B` |
| `R6_N08:P3-02` | P3 | DUP | `RC6-03-P2-30` | `3B` |
| `R6_N08:P3-03` | P3 | PRIMARY | `RC6-03-P3-10` | `3B` |
| `R6_H08:P0-1` | P0 | PRIMARY | `RC6-03-P0-04` | `3B` |
| `R6_H08:P0-2` | P0 | DUP | `RC6-03-P0-04` | `3B` |
| `R6_H08:P0-3` | P0 | PRIMARY | `RC6-03-P0-05` | `3B` |
| `R6_H08:P1-1` | P1 | PRIMARY | `RC6-03-P1-18` | `3B` |
| `R6_H08:P1-2` | P1 | DUP | `RC6-03-P0-04` | `3B` |
| `R6_H08:P1-3` | P1 | PRIMARY | `RC6-03-P1-19` | `3B` |
| `R6_H08:P1-4` | P1 | DUP | `RC6-03-P1-15` | `3B` |
| `R6_H08:P1-5` | P1 | PRIMARY | `RC6-03-P1-17` | `3B` |
| `R6_H08:P1-6` | P1 | PRIMARY | `RC6-03-P1-20` | `3B` |
| `R6_H08:P1-7` | P1 | PRIMARY | `RC6-03-P1-21` | `3B` |
| `R6_H08:P1-8` | P1 | PRIMARY | `RC6-03-P1-22` | `3B` |
| `R6_H08:P1-9` | P1 | PRIMARY | `RC6-03-P1-28` | `3B` |
| `R6_H08:P1-10` | P1 | PRIMARY | `RC6-03-P1-29` | `3B` |
| `R6_H08:P1-11` | P1 | DUP | `RC6-03-P1-31` | `3B` |
| `R6_H08:P1-12` | P1 | DUP | `RC6-03-P1-30` | `3B` |
| `R6_H08:P1-13` | P1 | PRIMARY | `RC6-03-P2-27` | `3B` |
| `R6_H08:P1-14` | P1 | DUP | `RC6-03-P3-10` | `3B` |
| `R6_H08:P1-15` | P1 | PRIMARY | `RC6-03-P1-42` | `3B` |
| `R6_H08:P2-1` | P2 | PRIMARY | `RC6-03-P2-25` | `3B` |
| `R6_H08:P2-2` | P2 | PRIMARY | `RC6-03-P2-26` | `3B` |
| `R6_H08:P2-3` | P2 | PRIMARY | `RC6-03-P2-22` | `3B` |
| `R6_H08:P2-4` | P2 | PRIMARY | `RC6-03-P2-23` | `3B` |
| `R6_H08:P2-5` | P2 | PRIMARY | `RC6-03-P2-24` | `3B` |
| `R6_H08:P2-6` | P2 | DUP | `RC6-03-P1-16` | `3B` |
| `R6_H08:P2-7` | P2 | DUP | `RC6-03-P2-29` | `3B` |
| `R6_H08:P2-8` | P2 | PRIMARY | `RC6-03-P2-30` | `3B` |
| `R6_H08:P2-9` | P2 | PRIMARY | `RC6-03-P2-31` | `3B` |
| `R6_H08:P2-10` | P2 | PRIMARY | `RC6-03-P2-32` | `3B` |
| `R6_H08:P2-11` | P2 | DUP *(+ `SUB-FP-01`)* | `RC6-03-P2-33` | `3B` |
| `R6_H08:P2-12` | P2 | DUP | `RC6-03-P1-35` | `3B` |
| `R6_H08:P2-13` | P2 | PRIMARY | `RC6-03-P2-36` | `3B` |
| `R6_H08:P2-14` | P2 | DUP | `RC6-03-P2-37` | `3B` |
| `R6_H08:P2-15` | P2 | PRIMARY | `RC6-03-P2-39` | `3B` |
| `R6_H08:P3-1` | P3 | PRIMARY | `RC6-03-P3-11` | `3B` |
| `R6_H08:P3-2` | P3 | PRIMARY | `RC6-03-P3-12` | `3B` |
| `R6_H08:P3-3` | P3 | PRIMARY | `RC6-03-P3-13` | `3B` |
| `R6_H08:P3-4` | P3 | DUP | `RC6-03-P3-10` | `3B` |
| `R6_H08:P3-5` | P3 | PRIMARY | `RC6-03-P3-14` | `3B` |
| `R6_X02:P1-10` | P1 | PRIMARY | `RC6-03-P1-14` | `3A` |
| `R6_X03:X03-10` | P1 | PRIMARY | `RC6-03-P1-34` | `3B` |
| `R6_X03:X03-12` | P1 | PRIMARY | `RC6-03-P1-33` | `3B` |
| `R6_X03:X03-19` | P2 | PRIMARY | `RC6-03-P2-15` | `3A` |
| `R6_X03:X03-22` | P2 | PRIMARY | `RC6-03-P2-34` | `3B` |
| `R6_N03:P0-1` | P0 | PRIMARY | `RC6-03-P0-06` | `3B` |
| `R6_N03:P1-6` | P1 | PRIMARY | `RC6-03-P1-39` | `3B` |
| `R6_N03:P2-3` | P2 | PRIMARY | `RC6-03-P2-35` | `3B` |
| `R6_N03:P2-4` | P2 | DUP | `RC6-03-P2-35` | `3B` |
| `R6_N03:P2-7` | P2 | DUP | `RC6-03-P2-26` | `3B` |
| `R6_H03:P2-04` | P2 | DUP | `RC6-03-P2-35` | `3B` |
| `R6_N20:P1-06` | P1 | PRIMARY | `RC6-03-P1-23` | `3B` |
| `R6_N20:P1-08` | P1 | PRIMARY | `RC6-03-P1-24` | `3B` |
