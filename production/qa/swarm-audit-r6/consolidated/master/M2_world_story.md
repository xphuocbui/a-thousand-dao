MASTER_COUNTS: P0=15 P1=86 P2=69 P3=29 REG=106 PRE=93 DROPPED_DUPES=0

# Wave 13 Master Section `M2` — `sim-world` (`3A`, `3B`) & `sim-story` (`4A`, `4B`)

- **Consolidated Sources**: `RC6_03_sim_world.md` (`101` RCs from `140` raw inputs: `2` FPs + `37` stage-1 dupes removed) + `RC6_04_sim_story.md` (`98` RCs from `126` raw inputs: `1` FP + `27` stage-1 dupes removed).
- **Cross-Consolidation Accounting**: `101 + 98 = 199` unique root causes (`15 P0`, `86 P1`, `69 P2`, `29 P3`; `106 [REGRESSION]`, `93 [PRE-EXISTING]`). Cross-consolidation `DROPPED_DUPES = 0` (zero overlaps between `RC6_03` and `RC6_04`, and zero overlaps with `M1`, `M3`, or `M4` — every cross-crate handoff is partitioned to strictly one owner; see Section 3).
- **Crate Boundaries**: `v2/crates/sim-world/**` (`3A`, `3B`) and `v2/crates/sim-story/**` (`4A`, `4B`). **100% file-disjoint across all 4 sub-lanes and all sibling master sections (`M1`/`M3`/`M4`).**
- **Recommended Wave 13 Model Tier**: All 4 lanes (`3A`, `3B`, `4A`, `4B`) are invariant-critical Rust (`MoneyLedger` conservation, `S2/S3/S6/S7/S8/S11` simulation parity, `build_gen`, `rating_bg_compile`, `quests`, `interaction`, `agency`, `succession`) -> **`gemini-4-neon` (`high`; `xhigh` on escalation)**.

---

## 1. Executive Breakdown & Disjoint Lane Ownership

### 1.1 Exact Severity & Regression Split (Row-Verified)

| Sub-Lane | Crate | Exclusive File Boundary | P0 (R/P) | P1 (R/P) | P2 (R/P) | P3 (R/P) | Total | REG | PRE |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|
| **`3A`** | `sim-world` | `src/{economy/**, auctions/**, provinces/**, bilingual.rs}`, `tests/world_econ_*.rs` | 3 (1/2) | 14 (8/6) | 19 (15/4) | 9 (3/6) | **45** | 27 | 18 |
| **`3B`** | `sim-world` | `src/{sects/**, ties/**, demographics/**, pruning/**, build_gen/**, rating_bg_compile/**}`, `tests/world_sects_ties*.rs` | 3 (2/1) | 28 (15/13) | 20 (8/12) | 5 (1/4) | **56** | 26 | 30 |
| **`4A`** | `sim-story` | `src/{events/**, scripted/**, cast_life/**, data_cache.rs, story_facts.rs, lib.rs}`, `tests/story_engine_*.rs`, `tests/wave13_4a_*.rs` | 3 (3/0) | 15 (12/3) | 16 (8/8) | 6 (2/4) | **40** | 25 | 15 |
| **`4B`** | `sim-story` | `src/{quests/**, interaction/**, agency/**, evergreen/**, succession.rs, succession/**}`, `tests/wave8_f5_story_parity.rs`, `tests/wave13_4b_*.rs` | 6 (5/1) | 29 (18/11) | 14 (4/10) | 9 (1/8) | **58** | 28 | 30 |
| **`M2` Total** | `sim-world` + `sim-story` | **0 shared files** across `3A`/`3B`/`4A`/`4B`/`M1`/`M3`/`M4` | **15** (11/4) | **86** (53/33) | **69** (35/34) | **29** (7/22) | **199** | **106** | **93** |

*(Note: Row-level audit of `RC6_03` corrected a ±1 REG/PRE header swap between `3A` P2 (`15R/4P`) and `3B` P2 (`8R/12P`); `RC6_03` total remains exact at `53 REG / 48 PRE = 101`.)*

### 1.2 Rejected False Positives Preserved (DO NOT IMPLEMENT)

- **`RC6_03:FP-01` (`R6_H07:P2-10`)**: Non-sect player-owned Great Projects bill **100% cash** with zero `goods_frac` split (`great_projects_catalog.gd:1177-1190`, `great_projects_sim.gd:1556-1595`). Do NOT multiply non-sect upkeep by `(1.0 - goods_frac)`.
- **`RC6_03:FP-02` (`R6_H07:P3-09`)**: `economy/world_money_late.rs:618-624` (`settle_death`) routing `< 1.0 LT` fractional dust after player inheritance to `sect:<sid>`/`heirless` matches `world_money.gd:1919-1934` (`1e-12` tighter conservation).
- **`RC6_03:SUB-FP-01` (`R6_H08:P2-11` inverted claim)**: Winter `compact_dead_cast_records` (`pruning/mod.rs`) MUST **NOT** read `p.observer_watched` or `w_observer_state` (ADR-0002 / ADR-0017 watchlist invariance; `world_ticker_pruning.gd:1271-1285`).
- **`RC6_04:FP-01` (`H10-P2-7`)**: `agency/mod.rs:615-626` (`collect_reloc_protected`) matches 100% of live v1/v2 `tie.pin` types (`dao_lu`/`ket_nghia`/`kin`: `bool`; `su_do`: `String`).

---

## 2. Locked Cross-Crate & Intra-`M2` Interface Contracts (Confirmed on Swarm Board #70–#82)

Every Wave 13 worker MUST honor these frozen ABI/schema contracts so `1A`–`8C` compile cleanly in parallel with zero merge conflicts.

| Contract ID | Seam / Symbol | Authority | Consumers | Locked Invariant & Exact Rust Signature / Schema |
|---|---|---|---|---|
| **`IC-M2-01`** | `DialogueExtras<'a>::speaker_sect_name` (**BREAKING `E0063` sync**, `M1` `IC-01`) | `M1 (2A)` `sim-rules/src/text` | **`4B`** `sim-story/src/interaction/dialogue_voice.rs:177-194,435-441` | `DialogueExtras<'a>` adds `pub speaker_sect_name: &'a str` (`""` default). **`4B`** executes `[CONTRACT-SYNC]` **`CS-4B-01`** populating BOTH `select_dialogue_line_bilingual` (`:177-194`) and `select_greeting_line_inner` (`:435-441`) with `speaker.parsed_sect_id().and_then(|sid| db.sects.get(sid)).map_or("", |s| s.name.as_str())`. |
| **`IC-M2-02`** | `dao_lu` `"authored": true` + `"allow_vow_break"` + `"kin"` pin + `has_past_tie` + mourning `max` | **`4A`** (`data_cache.rs`, `marriages.rs`, `materialize.rs`, `story_facts.rs`) + **`3B`** (`ties/{tie_parse,ties_pin,tie_tick}.rs`) | **`4B`** (`arcs_climax.rs`, `interaction/*`) | `4A` freezes 7-arg `enqueue_story_tie_op`, emits `"authored": true` on `dao_lu` pins and supports `"pin_kin"\|"kin"`, extends `StoryTieOpts`/`EventEffect::TieOp` with `authored` & `allow_vow_break`, enforces `past_su_do`/`past_ket_nghia` in `can_pair_marry_ex`/`can_pair_dao_lu_ex`, drops duplicate `"dao_lu_bond"` memories (`ties_pin.rs:193-214` is single owner), and fixes `is_in_mourning` (`max(mourning_until, mourning_cd_until)`). **`3B`** executes `[CONTRACT-SYNC]` **`CS-3B-01`** (absorbed from `RC6_04:CC-01`): parses `"allow_vow_break"` on `TieOp::Pinned` (`tie_parse.rs:144-165`), forwards it in `tie_tick.rs:195` to `ties_pin.rs:114-135` bypassing `has_celibacy_or_widow_vow` when true, mirrors `max(mourning_until, mourning_cd_until) > season` (`ties_pin.rs:144-149`), and clears `co_residing_with` + `co_residing` on `dao_lu` death/end. |
| **`IC-M2-03`** | `co_residing` unified schema (`C-04` / `IC-04` / `XCR-P0-02`) | **`4B`** (`interaction/service.rs`) + **`3B`** (`ties/tie_tick.rs`, `ties_pin.rs`) | `M3 (5A)` `actions/story_life.rs`, `M3 (5C)` `views/{character,story}.rs`, `M4` UI | Canonical persistent key is `spouse.extras["co_residing_with"] = Value::String(actor_id.to_string())` (oracle `ties.gd:1314`, `tie_tick.rs:419`). `4B` (`RC6-04-P0-09`) targets `actor.home_id` (fallback `actor.location_id`), moves spouse via `db.set_person_location`, syncs `spouse.home_id`, writes `extras["co_residing_with"] = String(actor_id)` AND legacy mirror `extras["co_residing"] = Bool(true)`, and exports `pub fn separate_dao_lu(db: &mut WorldDb, actor_id: PersonId, spouse_id: PersonId) -> InteractionOutcome` clearing both keys + detaching `spouse.home_id`. `3B` keeps reading `co_residing_with` in `tie_tick.rs:419` and clears both keys on `dao_lu` death/end. `5A` calls `separate_dao_lu` on disable; `5C` checks active `dao_lu`/spouse pin + `co_residing_with` (fallback `co_residing == true`, never raw colocation). |
| **`IC-M2-04`** | `w_clock["season"]` = `abs_season` (`C-08` / `IC-01`) | **`3A`** (`economy/mod.rs:64-68`) + **`4A`** (`story_facts.rs:595-604`) | **`3B`**, **`4B`**, `M3 (5B)` `worldgen_history_events.rs:494` | `w_clock["season"]` is ALWAYS `abs_season` (`year * 4 + season_i`); `w_clock["season_i"]` is `0..=3`; `w_clock["year"]` is `year`. `4A` (`RC6-04-P0-01`) fixes `abs_season_of_db` to mirror `resolve_clock_abs_season` (`(Some(s), Some(_)) => s.max(0)`, `(Some(s), None) if s >= 4 => s.max(0)`, else `year*4 + s.clamp(0,3)`). `M3 (5B)` fixes `worldgen_history_events.rs:494` (`X03-23`). |
| **`IC-M2-05`** | `w_npc_arcs["active"]` schema & `arc_tempo_mult` (`IC-12`) | **`4B`** (`agency/{arcs,arcs_climax}.rs`) | `M3 (5B)` `lifecycle.rs`, `god_mode/ops_world.rs`, `M3 (5C)` `ObserverDashboardView.arcs` | Canonical container key is `w_npc_arcs["active"]` (fallback read legacy `"arcs"`). Canonical record shape: `{ arc_id, family, variant_id, stage, state, roles: { lead_a, lead_b }, stage_entered_season }` (matches `70/70` live Y200 arcs). `4B` (`RC6-04-P1-43`, `P1-44`) reads both Y200 and legacy v2 (`id`, top-level `lead_a/b`, `stage_started_season`), writes canonical `"active"`, and reads `w_storyteller_rules["arc_tempo_mult"]` (`clamp(0.5, 2.5)`, default `1.0`). |
| **`IC-M2-06`** | `trigger_stage_event` for `269` `"event"` quest stages (`IC-05` / `CC-02`) | **`4B`** (`quests/stages.rs` / `quests/stage_events.rs`) | `M3 (5A)` `actions/story_ops.rs:306-322`, `actions/story.rs:221-228` | `4B` (`RC6-04-P0-04`) exports `pub struct QuestStageEventOutcome { pub ok: bool, pub status: String, pub stage: usize, pub reason: String, pub pending_event: Option<Value> }` and `pub fn trigger_stage_event(db: &mut WorldDb, actor_id: PersonId, quest_id: &str, abs_season: i64) -> QuestStageEventOutcome` returning `LiveEvent`-compatible JSON with top-level `"quest_id": quest_id` AND mirroring to `db.world.extras["pending_event"]`. `5A` calls it on `"event" \| "trigger_event"` and active-event `"stage" \| "advance"`, setting `ctx.session.pending_event = ev` (live `story.rs:221-228` already forwards `pending["quest_id"]` to `on_event_resolved`). |
| **`IC-M2-07`** | `sects::members::join_sect` branch halls & `treasury_stock_for` (`C-07`) | **`3B`** (`sects/members.rs:208-221`, `sects/economy_treasury.rs`) | `M3 (5C)` `views/world.rs:219-247`, `M3 (5A)` `actions/sects_shop.rs`, `M4` `SectTreasuryShop` | 1. `join_sect` (`RC6-03-P1-23`) accepts `loc == hq \|\| place.hall_of == Some(sect.key) \|\| (place.kind == "sect_hall" && place.holder == Some(sect.id))`. 2. `3B` (`RC6-03-P1-24`) exports `sim_world::sects::economy::treasury_stock_for(sect: &SectRecord, abs_season: i64, gd: &GameData, db: &WorldDb) -> Vec<TreasuryStockEntry>` with exact locked 18-field struct: `TreasuryStockEntry { pub item_id: String, pub category: String, pub name: String, pub kind: String, pub template_id: Option<String>, pub qty: u32, pub age: Option<f64>, pub quality: Option<i64>, pub rarity: i64, pub min_rank: String, pub cost_lt: f64, pub cost_contrib: f64, pub stock: Option<u32>, pub min_realm: i32, pub min_skill: i32, pub bound: bool, pub market_value: f64, pub p_loc: f64 }` (`item_id = "<sid>:<abs_season>:<slot_idx>"`, `stock = Some(1)`, `bound = false`). |
| **`IC-M2-08`** | `prov_cache.reg_val_by_class` single-`access` invariant (`C-01`) | **`3A`** (`provinces/provinces_season.rs:584`) | **`3A`** (`world_economy.rs`, `world_economy_cal.rs`, `world_money_late.rs`); verified 0 `sim-session` readers | `reg_val_by_class[rid][cid]` stores **RAW UNSCALED** `sum(adj_v)` (NO `* access`). All three `3A` consumers multiply by `access` **exactly once**; remove `if prov_cache.is_some()` skip in `world_economy.rs:425`. |
| **`IC-M2-09`** | `works::build_best` & `SectEconomyConfig` (`C-02`) | **`3B`** (`sects/works.rs`, `sects/economy.rs`) | **`3A`** (`world_money.rs:416`, `world_money_late.rs:558`, `buildings.rs:584`, `great_projects_sim.rs:148`) | `3B` keeps `sect_economy_config_current() -> Arc<SectEconomyConfig>` (64-bit hash incl. `pay_by_state`) and adds `build_best_with_gd(cfg, gd, db, sid, track, budget, year, season, member_count) -> SimResult<WorkBuildOutcome>` (existing `build_best` delegates with `gd = None`). `3A` switches `buildings.rs`/`great_projects_sim.rs` to `sect_economy_config_current()`, reads `.desert_share` in `world_money.rs:416`, and calls `works::build_best` in `world_money_late.rs:558`. |
| **`IC-M2-10`** | `cave_abode` schema & `leave_abode` (`C-03`) | **`3A`** (`provinces/{cave_abode,cave_abode_npc}.rs`) | **`3B`** (`demographics/beasts.rs:550-577`), `M3 (5A)` (`OpenAbode`, `leave_abode`), `M3 (5C)` | `PlaceRecord.qi` stores `abode: {grade, owner, state, pending, unpaid, dormant}`, `works: {"beast_pen": {level, ...}}` (NOT `"w:beast_pen"`), `layer1` (excluded from shared `place_density_q`). `3A` preserves existing `pub fn leave_abode(db: &mut WorldDb, person_id: PersonId, place_id_str: &str)` (`cave_abode.rs:536`) called directly by `5A`. `3B` checks `works["beast_pen"].level >= 1 && !"beast_pen" in dormant` (no `abode_grade >= 2` fallback). |
| **`IC-M2-11`** | `build_gen` `AllocProfile` (`C-05` / `XHANDOFF-P0-01`) & `SectRecord.lineage_elements` (`C-10`) | **`3B`** (`build_gen/{generator,alloc_profile,mod}.rs`, `demographics/admission.rs`) | `M1 (2A)` `sim-rules/src/dao/allocator.rs` (frozen), `M1 (1A)` `sim-data` (`lineage_elements: Vec<String>` frozen), **`4A`/`4B`** | `3B` keeps frozen `allocate_npc_build(...)` signature (fixing `has_initial_keystone`), builds full `AllocProfile` in `build_gen/alloc_profile.rs` (`PROF_ACTIVE \| PROF_HAS_BUILD_ARTS \| PROF_LIMIT_ONE_KEYSTONE`, `PROF_FORBID_KEYSTONES`, `PROF_BOOST_SYNERGY_KS`, `active_tags`, `dmg_tags`, `art_els`, `art_entries`, `PROF_CLOSED_*`). `SectRecord.lineage_elements` stays `Vec<String>` in Wave 13 (#77); `3B` (`RC6-03-P2-27`) checks `sect.extras.get("lineage_elements")` when empty before falling back to `leans`. |
| **`IC-M2-12`** | `S3Outputs.war_deaths`, `S2_people` `gd_opt`, `places_tile_epoch` (`C-15`), `observer_watched`, `refund_item_tree` | **`3A`/`3B`** (`sects/politics.rs`, `s2_people.rs`, `cave_abode_npc.rs`, `duels.rs`, `pruning/`, `economy/`) | `M1 (1B/2A)`, `M3 (5B/5C)` | 1. `3B` preserves `S3Outputs.war_deaths: u64` (`M3:X03-11` wires `S3->S10b`). 2. `3B` fixes `credit_level_peak_tree_points` default ladder when `gd_opt == None` & player-beast filter (`M3:X03-12` passes `Some(&gd)`). 3. `3A` (`RC6-03-P2-15`) avoids in-place ruin overwrite / calls `db.upsert_place` triggering `M1` `C-15` `places_tile_epoch` (`M3:X03-19`). 4. `3B` checks `observer_watched == Some(true)` in `duels.rs:333` & Spring pruning ONLY (NEVER Winter, ADR-0002/0017). 5. `3A` calls frozen `sim_rules::dao::side_tree::refund_item_tree` in `barter_commit`, `consign_auction_item`, `consume_sold_item` (`RC6-03-P1-14`). |
| **`IC-M2-13`** | `rating_bg_compile` `T-1` lag snapshot `sig` (`C-06`) | **`3B`** (`rating_bg_compile/{service,season_batch}.rs`) | `M1 (2B)` `sim-combat`, `M3 (5B)` `WorldTicker` | Carry snapshot-time `(sig, realm, panels_before, max_fights)` through `SeasonBatchInput`/`SeasonBatchResult`; reject realm/`panels_before` mismatches on commit; stamp snapshot-time `sig` (never live commit-time `sig`); reset stale `prev`/`prev_realm` on untouched dirty fighters. |
| **`IC-M2-14`** | Intra-`sim-story` frozen seams (`IC-02`, `IC-06..IC-11`) | **`4A`** ↔ **`4B`** | `M1`, `M3` | 1. Routed LT (`IC-02`): bare `MarketKey("s<N>")` everywhere; omitted-source event LT routes to local `Holder::Pool` (above floor + `Stash` overflow), mint/burn only if `db.markets.is_empty()`. 2. `SeasonMatchCache` (`IC-06`): reads `ref_id` fallback `ref`/`owner` on `w_npc_arcs.actor_claims`. 3. `settle_heir_estate_ex` (`IC-07`): relocates beasts via `db.set_person_location`, order-independent `eff_abode_grade`, verifies `abode.owner`; signatures unchanged. 4. `agency/ambition.rs` (`IC-08`): `pub(crate) fn hash_i64_dec`/`hash_u64_dec` untouched; `cultivate_diligently` included in roulette. 5. `QuestTemplate` (`IC-09`): `rare_reward: Option<Value>` with `#[serde(default)]`, `templates_from_game_data` unchanged. 6. `marriages.rs` (`IC-10`): frozen exports; `4B` adds local `is_celibate_only_blocked` in `interaction/reqs.rs`. 7. `templates_released` (`IC-11`): `4A` guards `install_from_game_data` & `*_from_gd` (`M3` fixes `god_mode/ops_world.rs`). |

---

## 3. Cross-Crate Handoff Reconciliation (Zero Duplicates, Zero Orphans)

### 3.1 Handoffs CLAIMED by `M2` (Dropped from `M1`/`M3`/`M4` Counts)

| Source Handoff ID | Origin | `M2` Owner | Target RC / Contract Sync |
|---|---|---|---|
| `XHANDOFF-P0-01` (`R6_N03:P0-1`) | `M1` (`RC6_02`) | **`3B`** | `RC6-03-P0-06` (`build_gen` `AllocProfile` & keystone boost) |
| `XHANDOFF-P1-05` (`R6_N03:P1-6`) | `M1` (`RC6_02`) | **`3B`** | `RC6-03-P1-39` (`way_points_spent_from_record` `dao_node_cost = 2`) |
| `XHANDOFF-P1-18` (`R6_X02:P1-10`) | `M1` (`RC6_02`) | **`3A`** | `RC6-03-P1-14` (`barter`/`auctions`/`market_ops` `refund_departed_item_tree`) |
| `XHANDOFF-P1-20` (`s2_people.rs` half) | `M1` (`RC6_02`) | **`3B`** | `RC6-03-P1-32` (`gd_opt` fallback) & `RC6-03-P1-33` (player beast filter & `snap_*`) |
| `XHANDOFF-P2-02` (`R6_N03:P2-3/4`) | `M1` (`RC6_02`) | **`3B`** | `RC6-03-P2-35` (`build_gen` empty `insect_colonies` & `peak_realm`) |
| `HO601-04` (`sim-story` half) & `XCR-P0-02` (`3B`/`4B` half) | `M1` / `M4` | **`4B` + `3B`** | `RC6-04-P0-09` (`interaction/service.rs`) + `3B` `CS-3B-01` (`tie_tick`/`ties_pin`) |
| `HO601-16` (`sim-story/src/data_cache.rs` half) | `M1` (`RC6_01`) | **`4A`** | `RC6-04-P2-16` (`GameData::templates_released` guard) |
| `HO601-19` (`sim-world/duels.rs` half) | `M1` (`RC6_01`) | **`3B`** | `RC6-03-P1-34` (`duels.rs:333` `observer_watched == Some(true)`) |
| `XCR-P1-04` (`R6_N20:P1-06`) | `M4` (`RC6_08`) | **`3B`** | `RC6-03-P1-23` (`sects/members::join_sect` accepts 13 Y200 branch halls) |
| `XCR-P1-06` (`R6_N20:P1-08` `sim-world` half) | `M4` (`RC6_08`) | **`3B`** | `RC6-03-P1-24` (`sects/economy_treasury.rs::treasury_stock_for` rotating stock) |
| `RC6_04:CC-01` (`allow_vow_break` + mourning `max`) | Internal `4A->3B` | **`3B`** | **`CS-3B-01`** `[CONTRACT-SYNC]` folded into `3B` `RC6-03-P1-27` (0 extra count) |
| `RC6_04:CC-06` (`X03-22` `pruning/mod.rs:247`) | Internal `4B->3B` | **`3B`** | `RC6-03-P2-34` (active-quest `"issuer_id"` & `"player_id"` protection) |
| `M1:IC-01` (`DialogueExtras.speaker_sect_name`) | `M1` (`2A`) | **`4B`** | **`CS-4B-01`** `[CONTRACT-SYNC]` (`dialogue_voice.rs:177-194,435-441`; 0 extra count) |

### 3.2 Handoffs ROUTED OUT of `M2` (Confirmed Owned by `M1`/`M3`/`M4` — Zero `M2` Edits)

- **To `M3` (`sim-session`, confirmed #76/#82)**: `CC-02` (`actions/story_ops.rs:306-322` `trigger_stage_event` + `story.rs:221-228`), `CC-03` (`co_residing` in `actions/story_life.rs` + `views/{character,story}.rs`), `CC-04` (`X03-13` `turn_cult_manuals.rs:274` typed `adapted_copy`), `CC-05` (`X03-19` `ticker/mod.rs:582-586` `places_tile_epoch`), `CC-07` (`god_mode/ops_world.rs:101-119`), `X03-06` (`OpenAbode` -> `claim_abode`), `X03-07` (`abode_herbs` `pool:mk:s*`), `X03-08` (`op_barter_tier1`), `X03-10` (`actions/observer.rs`), `X03-11` (`S3Outputs.war_deaths -> S10b`), `X03-12` (`ticker/mod.rs` passing `Some(&gd)` to `run_s2_people`), `X03-16` (`views/world_market.rs` `claim:<place>:<pid>`), `X03-20`, `X03-21`, `X03-23` (`worldgen_history_events.rs:494` `w_clock["season"]`), `R6_N03:P1-2`, `R6_N03:P3-2`/`H03:P1-05` (`dormant_formations`), `R6_H03:P1-08` (`worldgen_history.rs`), `views/world.rs:219-247` + `actions/sects_shop.rs` (`treasury_stock_for` wiring), and `leave_abode` op in `5A` calling live `sim-world/src/provinces/cave_abode.rs:536`.
- **To `M1` (`sim-state`/`sim-rules`, confirmed #77)**: `C-15` (`WorldDb::places_tile_epoch`), `sim-rules` `PersonTechRecord::def: None` fallback (`R6_N03:P2-7` rules half).

---

## 4. Wave 13 Lane `3A` Backlog (`sim-world` Economy / Auctions / Provinces — `45` RCs)

**Exclusive Writable Paths**: `v2/crates/sim-world/src/{economy/**, auctions/**, provinces/**, bilingual.rs}`, `v2/crates/sim-world/tests/world_econ_*.rs`.

### Lane `3A` — P0 (`3`: `1 [REGRESSION]`, `2 [PRE-EXISTING]`)

- **`RC6-03-P0-01` `[P0]` `[REGRESSION]`** *(merges `R6_N07:P0-1`, `R6_H07:P1-01/02`)* — **Double `access` multiplication on `prov_cache.reg_val_by_class` (`access^2` collapse in `S7a_money` & `S7_economy` calibration)**
  - **Files**: `src/provinces/provinces_season.rs:584`, `src/economy/world_money_late.rs:146`, `src/economy/world_economy_cal.rs:45,95`, `src/economy/world_economy.rs:425`.
  - **Fix**: Store raw unscaled `adj_v` in `provinces_season.rs:584` (`IC-M2-08`); remove the `if prov_cache.is_some()` skip in `world_economy.rs:425` so all 3 consumers multiply by `access` once (`world_economy.gd:760,1152`). **LOC Split**: `provinces_season.rs` (`764` LOC) -> extract GP herb/flow/building helpers to `src/provinces/provinces_season_steps.rs`.
- **`RC6-03-P0-02` `[P0]` `[PRE-EXISTING]`** *(merges `R6_N07:P0-2`, `R6_H07:P2-17`)* — **Auction NPC bidding gives flat `1.35 * V_app` WTP to every finalist, bypassing anti-flip/fodder/realm/sect-support gates**
  - **Files**: `src/auctions/bidding.rs:137-180`.
  - **Fix**: Port `market_auctions_bidding.gd:945-1020`: `provenance_resale_cap` (`0.55`), `max_uses_upgrade_cap` (`0.79`), `fodder_mult_base` (`0.55`) + `collector_bonus` (`0.25`), `g_eval > 0 && fit_raw >= 0` gating on `sect_support`, `sect.status == "active" && state != "strained"|"collapsing"`, and `wtp_eff >= reserve` pre-filter. **LOC Split (MANDATORY)**: `bidding.rs` (`774` LOC) -> extract WTP/finalist logic to `src/auctions/bidding_wtp.rs`.
- **`RC6-03-P0-03` `[P0]` `[PRE-EXISTING]`** *(merges `R6_N07:P0-3`, `R6_H07:P1-06`)* — **Missing co-location (`location_id == place_id`) and liveness (`alive`) guards in `bulk_sell`, `pawn_item_desk`, `consign_auction_item`, `bulk_buy`, `buy_showcase`, `validate_outbound_item`**
  - **Files**: `src/economy/market_ops.rs:145-160,274-305`, `src/economy/pavilion.rs:55-68,483`, `src/economy/outbound.rs:124-168`, `src/auctions/mod.rs:101-126`.
  - **Fix**: Enforce `person.alive` and `person.location_id.as_deref() == Some(place_id)` across all 6 entry points (`wrong_location` / `dead_actor`).

### Lane `3A` — P1 (`14`: `8 [REGRESSION]`, `6 [PRE-EXISTING]`)

- **`RC6-03-P1-01` `[P1]` `[REGRESSION]`** *(merges `R6_N07:P1-1`, `R6_H07:P1-05`, `R6_H07:P3-12`)* — `src/provinces/cave_abode.rs:432,449-535`, `cave_abode_npc.rs`: Gate `raise_abode` on `pending == 0`, presence (`location_id == place_id`), and `target <= effective_max_grade(place)`; wire player abode upkeep/fade into seasonal `s6_abode`; remove dead `"claim_season": true`; preserve `leave_abode` signature (`IC-M2-10`).
- **`RC6-03-P1-02` `[P1]` `[PRE-EXISTING]`** *(merges `R6_N07:P1-2`, `R6_H07:P2-01`)* — `src/economy/market_ops_quote.rs:247-255`, `market_ops_tests.rs:191,226`: Remove per-unit `.max(1)` inflation on sub-1-LT bulk sales when `place_demand.is_some()` (use lot total `floori(qty * unit_raw + 1e-6)`); populate `d`/`d_last` in `market_ops_tests.rs`.
- **`RC6-03-P1-03` `[P1]` `[REGRESSION]`** *(merges `R6_N07:P1-3`, `R6_H07:P3-05`)* — `src/economy/world_economy.rs:480-505`, `market_ops.rs`: Port `TradeGoods.compose` raw pool accounting (`own + imp_g + sold - bought - draw - spoil - over`), record `sold_g` in `bulk_sell`, and replace `0.01` dust pruning with `1e-6` (`_quantize_f6`). **LOC Split**: extract local-price/pool compose to `src/economy/world_economy_local.rs`.
- **`RC6-03-P1-04` `[P1]` `[PRE-EXISTING]`** *(`R6_N07:P1-4`)* — `src/economy/world_economy.rs:542-595`, `market_ops_quote.rs:527-570`: Implement Formula L1 per-region `p_loc` (quantized `1e-4`) and persist/decay `m.regions[rid].trades` player-trade memory (`world_economy.gd:2930-2945`).
- **`RC6-03-P1-05` `[P1]` `[PRE-EXISTING]`** *(`R6_N07:P1-5`)* — `src/economy/world_economy.rs:461-464`, `world_economy_cal.rs:197-199`: Subtract demand (`d` & `exp`) from `stock + supply + imp` BEFORE applying `dk * left` spoilage in both raw and crafted settlement (`world_economy.gd:1322-1326`).
- **`RC6-03-P1-06` `[P1]` `[REGRESSION]`** *(`R6_N07:P1-6`)* — `src/provinces/great_projects_tick.rs:47-55,444-458,526-529`, `great_projects_ops.rs:104-108`, `provinces_events.rs:241-296`: Deduplicate `beast_tide` setback to once per onset, enqueue province `raid` shocks, make `conquest` mutually exclusive with `war_raid`, and apply `GreatProjects::province_shock_mult` in `provinces_events.rs`.
- **`RC6-03-P1-07` `[P1]` `[REGRESSION]`** *(`R6_N07:P1-7`)* — `src/provinces/great_projects.rs:621-640`: Port full `gp_holder` precedence (`owner_player_id` -> `wilderness` -> `place.sect_id` -> `place.holder` -> `region.holder`) and remove stale `founder_sect_id` fallback. **LOC Split**: `great_projects.rs` (`757` LOC) -> extract holder/allocation planning to `src/provinces/great_projects_plan.rs`.
- **`RC6-03-P1-08` `[P1]` `[PRE-EXISTING]`** *(merges `R6_N07:P1-8`, `R6_H07:P2-13`)* — `src/economy/pavilion_curate.rs:225,240-315`: Adopt oracle manual-leak schema (`owner_sect_id`/`seller_id`/`holder_id`/`seasons_remaining`, accepting legacy v2 keys on read), roll exact `trail_seasons` (`20`), default missing-tile `dist` to `d_reach` (not `0.0`), and prune expired/discovered leaks.
- **`RC6-03-P1-09` `[P1]` `[PRE-EXISTING]`** *(merges `R6_N07:P1-9`, `R6_H07:P1-09`)* — `src/auctions/clearing_settle.rs:138-145,307-425,480-496`: Reject `winner_sect_holder == house_target` support on house lots (require `total_moved >= win_bid && win_bid >= reserve` before marking `"sold"` & delivering), preserving legitimate consigned `RC03-P1-11` self-subsidy.
- **`RC6-03-P1-10` `[P1]` `[REGRESSION]`** *(`R6_H07:P1-04`)* — `src/auctions/clearing_settle.rs:163-173,285-289`, `auctions/pool_refund.rs:166-175`: Eliminate double-refund of unsold listing-fee shortfall on non-escrow legacy lots (`total_credited + pending_refund + fee_forfeited == deposit`).
- **`RC6-03-P1-11` `[P1]` `[REGRESSION]`** *(`R6_H07:P1-03`)* — `src/provinces/buildings.rs:386,418`, `economy/world_money_late.rs:217`: Filter `kd.live == true` before billing/ruining province buildings (skipping `live: false` `storehouse`, `market_hall`, `warding_wall`).
- **`RC6-03-P1-12` `[P1]` `[REGRESSION]`** *(`R6_H07:P1-08`)* — `src/provinces/great_projects_sim.rs:139-142,211,306`: Preserve `pool_lt` (`min(pool_lt, target_cost)`) via `retarget_work` when `ensure_stage_order` / `open_sect_project` retargets a damaged Great Project.
- **`RC6-03-P1-13` `[P1]` `[PRE-EXISTING]`** *(merges `R6_N07:P1-10`, `R6_H07:P1-07`, `R6_H07:P2-03`)* — `src/economy/world_economy_flows.rs:102,142,193-220,232`, `world_economy_cal.rs:166,248`: Move `apply_intermarket_flows` pre-settlement with Formula F `safe_ab`/`q_close`/proportional cap/season-1 `flow_reserve_mult`, refresh `mk_links` on holder change, and wire `tp_by_realm`/`v_lo`/`fill_tol`/dynamic `ps_at` into `step_crafted_goods`.
- **`RC6-03-P1-14` `[P1]` `[REGRESSION]`** *(merges `R6_X02:P1-10` / `XHANDOFF-P1-18`, `R6_N07:P2-6`, `R6_H07:P2-06`)* — `src/economy/barter.rs:407-422`, `auctions/mod.rs:171-172`, `economy/market_ops_quote.rs:519-520`: Call `refund_departed_item_tree` (`IC-M2-12`) on outbound ownership departure in all 3 call sites, and return post-merge live `ItemId`s from `barter_commit`.

### Lane `3A` — P2 (`19`: `15 [REGRESSION]`, `4 [PRE-EXISTING]`)

| ID | Tag | Location | Concrete Fix Spec |
|---|---|---|---|
| `RC6-03-P2-01` | `[PRE-EXISTING]` | `src/economy/world_money.rs:416` | Replace hardcoded `0.10` desertion with `sect_economy_config_current().desert_share` (`0.05`, `IC-M2-09`; split `world_money.rs` `776` LOC). |
| `RC6-03-P2-02` | `[PRE-EXISTING]` | `src/provinces/mod.rs:344-346,423` | Filter `!p.is_player` in `recompute_talent_place`; exclude personal Layer-1 `home_array_density` from shared `place_density_q` (`IC-M2-10`). |
| `RC6-03-P2-03` | `[REGRESSION]` | `src/economy/market_ops_quote.rs:116-140` | Replace nonexistent `gp.extras["vip_members"]` with Formula F5 VIP broker terms (GP patrons, honored standing, lord-sect members, VIP passes). |
| `RC6-03-P2-04` | `[REGRESSION]` | `src/economy/goods.rs:172` | Include `SPIRIT_STONE_ORE` (`"linh_thach_khoang"`) in `is_tradeable_good`. |
| `RC6-03-P2-05` | `[PRE-EXISTING]` | `src/economy/market_ops.rs:102-112` | Check both directions of `relation == "war"` and `sect.wars` array in `market_access_check`. |
| `RC6-03-P2-06` | `[REGRESSION]` | `src/provinces/buildings.rs:584`, `great_projects_sim.rs:148` | Switch legacy `sect_economy_config()` calls to `sect_economy_config_current()` (`IC-M2-09`). |
| `RC6-03-P2-07` | `[REGRESSION]` | `src/economy/goods_helpers.rs:69-71` | Remove premature early-return in `normalize_market_classes` when `"special1"` is absent so raw class backfill & `v_ref` always run. |
| `RC6-03-P2-08` | `[PRE-EXISTING]` | `src/economy/world_money_late.rs:558`, `provinces_season.rs:259,358,761` | Wire `works::build_best` + leader `first_track` in `run_treasury_rule` (`IC-M2-09`); restore oracle `s6_provinces` ordering (building countdowns, `grow_sites`, `ProvinceBuildings::project`, `great_projects_sim::season_step` before `gp_flows`). |
| `RC6-03-P2-09` | `[REGRESSION]` | `src/economy/market_ops_quote.rs:448`, `pavilion.rs:556` | Stamp `shelf_origin = true` (and `market_bought` for `cong_phap`/protected) on bought blueprints/manuals/patterns/techniques. |
| `RC6-03-P2-10` | `[REGRESSION]` | `src/economy/pavilion.rs:153-154` | Gate `pawn_item_desk` pool-headroom clamp on explicit confirmation flag, returning `needs_confirm: true` / `"pool_shortfall"` otherwise. |
| `RC6-03-P2-11` | `[REGRESSION]` | `src/provinces/great_projects.rs:678-681` | Reject sects with any `"war"` entry in `relation` or non-empty `wars` in `plan_sect_allocation`. |
| `RC6-03-P2-12` | `[REGRESSION]` | `src/provinces/great_projects_tick.rs:537-550` | Retarget damaged Great Projects (`damaged_stage > 0`) strictly to `MODE_REPAIR` on decay. |
| `RC6-03-P2-13` | `[REGRESSION]` | `src/provinces/cave_abode_npc.rs:372-389` | Read `elements.tho + road`, falling back to `variants.tho + road` only when `elements` lacks `"tho"` (fix double-count). |
| `RC6-03-P2-14` | `[REGRESSION]` | `src/provinces/cave_abode.rs:443` | Clear prior abode ownership when `claim_abode` switches `person.home_id`. |
| `RC6-03-P2-15` | `[REGRESSION]` | `src/provinces/cave_abode_npc.rs:190-220` | Allocate fresh `PlaceId` (or safely relocate occupants + call `db.upsert_place` to bump `places_tile_epoch`, `IC-M2-12`) in `place_or_recycle_ruin`. |
| `RC6-03-P2-16` | `[REGRESSION]` | `src/economy/pavilion_curate.rs:180-196`, `pavilion_curate_gen.rs:325,352-358,499-502` | Pre-filter empty candidate pools in `curate_showcase_yearly`, align curated brood/egg tier/rarity/value, read `economy.json:storage_names_by_rarity`. |
| `RC6-03-P2-17` | `[REGRESSION]` | `src/provinces/provinces_season.rs:381-405` | Data-drive `gp_herb_by_pid` herb template (no hardcoded `"ngung_khi_thao"`) and apply settlement modifiers to forwarded wilderness goods. |
| `RC6-03-P2-18` | `[REGRESSION]` | `src/provinces/provinces_events.rs:244,289` | Restrict `beast_tide` ruin candidates to `state == "active"` and require `unpaid == 0` on `warding_wall`. |
| `RC6-03-P2-19` | `[REGRESSION]` | `src/auctions/mod.rs:358-462` | Pre-validate all lots/balances (or roll back) in `cancel_auction` so a later `release_fee` error never leaves a half-cancelled auction. |

### Lane `3A` — P3 (`9`: `3 [REGRESSION]`, `6 [PRE-EXISTING]`)

- `RC6-03-P3-01` `[PRE]` (`auctions/clearing_settle.rs:647`, `auctions/mod.rs:545`): Skip cargo-cap check when `add_w == 0` (storage rings).
- `RC6-03-P3-02` `[PRE]` (`provinces/buildings.rs:199-201`): Replace `core::hint::spin_loop()` fallback with explicit `break`/error.
- `RC6-03-P3-03` `[PRE]` (`economy/{goods.rs:681,market_ops.rs:551,market_eval.rs}`): Unify `value` vs `v_q0` precedence via shared `item_base_value`.
- `RC6-03-P3-04` `[REG]` (`economy/market_ops.rs:190,501-518`): Enforce per-good pool cap & breakthrough-herb exclusion in class-level `bulk_buy`.
- `RC6-03-P3-05` `[PRE]` (`economy/market_eval.rs:270`): Use `ceil(q)` (`max(1)` for `q > 0`) in `cargo_weight` when `unit_w > 0`.
- `RC6-03-P3-06` `[REG]` (`economy/world_economy.rs:562`): Clear `m.fields["player"]` strictly at end of completed season settlement.
- `RC6-03-P3-07` `[PRE]` (`economy/world_money_late.rs:351`): Add `!p.is_beast` filter to `run_heads_draw`.
- `RC6-03-P3-08` `[PRE]` (`economy/world_money_late.rs:527`): Clamp `run_treasury_rule` `funded_track` against `burned / (1 - goods_frac)`.
- `RC6-03-P3-09` `[REG]` (`tests/world_econ_*.rs`): Add Wave 12/13 economy/auction/GP regression coverage in `tests/world_econ_w13.rs`.

---

## 5. Wave 13 Lane `3B` Backlog (`sim-world` Sects / Ties / Demographics / Pruning / BuildGen / Ratings — `56` RCs + `CS-3B-01`)

**Exclusive Writable Paths**: `v2/crates/sim-world/src/{sects/**, ties/**, demographics/**, pruning/**, build_gen/**, rating_bg_compile/**}`, `v2/crates/sim-world/tests/world_sects_ties*.rs`.

### Lane `3B` — P0 (`3`: `2 [REGRESSION]`, `1 [PRE-EXISTING]`)

- **`RC6-03-P0-04` `[P0]` `[REGRESSION]`** *(merges `R6_H08:P0-1/02`, `R6_N08:P1-03`, `R6_H08:P1-2`)* — **`sects/works::build_best` corrupts `prov.buildings`, completes instantly, drops `kind_due` (50% discount), overcharges repairs 2x, writes bogus `"auto"` track, drops `map_works.json` knobs**
  - **Files**: `src/sects/works.rs:20,175-305`.
  - **Fix**: Preserve multi-building `prov.buildings` array, book `"building"` + `left` & `kind_due`, apply `repair_frac = 0.5`, remove bogus `"auto"` track writes, credit total value into `invested`, and port all `map_works.json` knobs (`w.per_level`, `infra` `usage`/`access_value_share = 0.3`, seat works `density_value_per_member = 2.0`, `builds_per_season = 2`, `save_seasons_max = 8`, `save_payback_max = 80`, `pinned_work_key`, bounded `works_saving`) via `build_best_with_gd` (`IC-M2-09`). **LOC Split (MANDATORY)**: extract valuation/candidate scoring to `src/sects/works_eval.rs`.
- **`RC6-03-P0-05` `[P0]` `[PRE-EXISTING]`** *(`R6_H08:P0-3`)* — **`sects/politics::update_sect_states_and_dials` permanently ratchets every sect dial to `0` or `4`**
  - **Files**: `src/sects/politics.rs:631`.
  - **Fix**: Port `sect_politics.gd:1040-1046`: `tgt = clamp(2 + nd + round(pull), 0, cap_hi)` and bounded step `cur + sign(tgt - cur) * min(|tgt - cur|, max_step)` with `dial_bias`, `bold`, `fickle`, and `compact_keeper` cap.
- **`RC6-03-P0-06` `[P0]` `[REGRESSION]`** *(claims `XHANDOFF-P0-01` / `R6_N03:P0-1`)* — **NPC Dao Do allocation passes `has_build_arts` as `has_initial_keystone` and leaves `AllocProfile` unpopulated, disabling all 48 `KS_NEVER_GREEDY` guards and inverting Core Formation+ keystone boost**
  - **Files**: `src/build_gen/generator.rs:142-156`, `src/build_gen/mod.rs:51-61`.
  - **Fix**: Port `_build_alloc_profile_core` (`build_generator.gd:2560-2843`) into new **`src/build_gen/alloc_profile.rs`** (`IC-M2-11`), wire `generator.rs:156` to `build_alloc_profile(...)`, and fix `has_initial_keystone` in `build_gen/mod.rs:51-61` while preserving `allocate_npc_build`'s frozen signature. **LOC Split (MANDATORY)**: `generator.rs` (`768` LOC) -> add `alloc_profile.rs` and extract `natal_pause.rs`.

### Lane `3B` — P1 (`28`: `15 [REGRESSION]`, `13 [PRE-EXISTING]`, plus `CS-3B-01`)

- **`RC6-03-P1-15` `[P1]` `[REGRESSION]`** *(merges `R6_N08:P1-01`, `R6_H08:P1-4`)* — `src/sects/succession.rs:334-340,384-408,452-462,571-592,618-634`: Emit full oracle `pending_head_succession` schema (`status: "open"`, `sect_id`, `player_id`, `previous_leader_id`, `contender_id`, `opened_season`); allow player claims during an open window despite interim contender; enforce `status == "open"` + `player_id`; clear `pending_head_succession` on `challenge_sect_head` loss. **LOC Split**: extract `src/sects/succession_trial.rs`.
- **`RC6-03-P1-16` `[P1]` `[REGRESSION]`** *(merges `R6_N08:P1-02`, `R6_H08:P2-6`)* — `src/sects/succession.rs:55,82-205,571`: Use `holder.strip_prefix("mk:").unwrap_or(holder)` in `dissolve_minor_sect` so bare `region.holder` transfers treasury to hosting market pool; clear `sect.leader_id = None`; fix `pick_successor` `linh_can.is_none()` & `retired_head` checks.
- **`RC6-03-P1-17` `[P1]` `[PRE-EXISTING]`** *(`R6_H08:P1-5`)* — `src/sects/succession.rs:60-68`, `succession_cfg.rs:78-84`: Port `_kin_ids_of` (`pin["kin"]`, parents, siblings) and `_hereditary_clan_successor`; read `politics.hereditary_clan_kin_realm_bonus` before `succession.*`, plus `fail_cooldown_seasons`, `fail_contribution_share`, `fail_standing_penalty`.
- **`RC6-03-P1-18` `[P1]` `[PRE-EXISTING]`** *(`R6_H08:P1-1`)* — `src/sects/{economy.rs:94-96,203-235,276-288, members_ops.rs:13-14, succession_cfg.rs:90}` & internal callers: Thread `&SectEconomyConfig`/`&AdmissionConfig`/`&SuccessionConfig` explicitly internally; fix `SectEconomyConfig::cache_key` to 64-bit hash including `pay_by_state` (`IC-M2-09`).
- **`RC6-03-P1-19` `[P1]` `[PRE-EXISTING]`** *(`R6_H08:P1-3`)* — `src/sects/works.rs:342-438`: Implement pro-rata `pb_paid / max(pb_cash, 1e-9)` settlement in `upkeep_works` and integrate priority-4 Upkept Great Projects (`MoneyCause::BurnGreatProject`, `pending_upkeep = 1 / -1`).
- **`RC6-03-P1-20` `[P1]` `[PRE-EXISTING]`** *(`R6_H08:P1-6`)* — `src/sects/wars.rs:199`: Return `Ok(false)` (no-op) when `conclude_war` finds `war_meta == None` instead of defaulting to `"region"` conquest.
- **`RC6-03-P1-21` `[P1]` `[PRE-EXISTING]`** *(`R6_H08:P1-7`)* — `src/sects/wars_resolve.rs:200-209`: Include `target_vassal` in `target_id` extraction before `war_defense_mult_for`.
- **`RC6-03-P1-22` `[P1]` `[PRE-EXISTING]`** *(`R6_H08:P1-8`)* — `src/sects/wars_diplomacy.rs:355,488-525`: Pass `GameData` into `diplomacy_action`; apply `+1e-9` float tolerance and validate preconditions (or refund stones & contribution) on inner failure in `diplomacy_action_gated_with_gd`.
- **`RC6-03-P1-23` `[P1]` `[REGRESSION]`** *(claims `XCR-P1-04` / `R6_N20:P1-06`)* — `src/sects/members.rs:208-221`: Accept branch halls (`place.hall_of == Some(sect.key)` or `place.kind == "sect_hall" && place.holder == Some(sect.id)`) in `join_sect` (`IC-M2-07`). **LOC Split**: move shop/manual/errand guards from `members.rs` (`726` LOC) to `members_ops.rs`.
- **`RC6-03-P1-24` `[P1]` `[REGRESSION]`** *(claims `XCR-P1-06` `sim-world` half / `R6_N20:P1-08`)* — `src/sects/economy_treasury.rs` (new split from `economy.rs` `734` LOC): Port `sect_economy.gd:733-840` exporting `treasury_stock_for` returning locked 18-field `Vec<TreasuryStockEntry>` (`IC-M2-07`).
- **`RC6-03-P1-25` `[P1]` `[REGRESSION]`** *(`R6_N08:P1-04`)* — `src/ties/families.rs:53-77,174-207`: Skip `!p.alive` children in `ChildrenIndex` and `Families::link_inner` so dead siblings never receive live `"kin"` ties.
- **`RC6-03-P1-26` `[P1]` `[REGRESSION]`** *(`R6_N08:P1-05`)* — `src/ties/ties_ops.rs:272`: Match `authored_rank` against canonical notable ranks (`truong_lao`, `thai_thuong`, `tong_chu`, `chan_truyen`, `chap_su`, etc.), not every non-empty string.
- **`RC6-03-P1-27` `[P1]` `[REGRESSION]`** *(`R6_N08:P1-06` + **`CS-3B-01`** absorbing `RC6_04:CC-01`)* — `src/ties/ties_pin.rs:105-149,241-310`, `ties/tie_tick.rs:195-203`, `ties/tie_parse.rs:144-165`: Enforce Rule 6 `authored || notable(a) || notable(b)` on `"ket_nghia"`; forward `"dao_lu"` in `add_pinned_opts` through `pin_dao_lu_checked`; AND (`CS-3B-01`, `IC-M2-02`) parse `"allow_vow_break"` on `TieOp::Pinned`, bypass `has_celibacy_or_widow_vow` when true, use `max(mourning_until, mourning_cd_until) > season`, and clear both `co_residing_with` + `co_residing` on `dao_lu` death/end (`IC-M2-03`). **LOC Split**: `tie_tick.rs` (`750` LOC) -> extract `tie_tick_ops.rs` if needed.
- **`RC6-03-P1-28` `[P1]` `[PRE-EXISTING]`** *(`R6_H08:P1-9`)* — `src/ties/ties_pin.rs:479,499`: Treat all death reasons (`partner_died`, `slain`, `avenged`, `target_died`, `holder_died`, `died`, `natural_death`) or `!other_alive` as widow endings preserving `late_spouse`/`late_dao_lu` (and clearing `co_residing_with`/`co_residing`).
- **`RC6-03-P1-29` `[P1]` `[PRE-EXISTING]`** *(`R6_H08:P1-10`)* — `src/ties/families.rs:25-34`: Read `sp.aged_old || sp.extras.get("aged_old").and_then(Value::as_bool).unwrap_or(false)` in `widow_status_for`.
- **`RC6-03-P1-30` `[P1]` `[REGRESSION]`** *(merges `R6_N08:P1-07`, `R6_H08:P1-12`)* — `src/demographics/beasts.rs:550-577`: Check `works["beast_pen"].level >= 1` and `!"beast_pen"` in `dormant`; remove `"w:"` prefix and `abode_grade >= 2` fallback (`IC-M2-10`).
- **`RC6-03-P1-31` `[P1]` `[REGRESSION]`** *(merges `R6_N08:P1-08`, `R6_H08:P1-11`)* — `src/demographics/s2_intake.rs:124-137`: Compute `sect_effective_capacity` from effective `"institutions"` level (incl. free levels) * `capacity_mult`, not `"holdings"`.
- **`RC6-03-P1-32` `[P1]` `[REGRESSION]`** *(`R6_N08:P1-09`, `XHANDOFF-P1-20` half)* — `src/demographics/s2_people.rs:146-163`: Use canonical ladder fallback constants when `gd_opt == None` in `credit_level_peak_tree_points` so stage & breakthrough Dao Do points are never dropped (`IC-M2-12`).
- **`RC6-03-P1-33` `[P1]` `[REGRESSION]`** *(`R6_X03:X03-12`, `XHANDOFF-P1-20` half)* — `src/demographics/s2_people.rs:256-269,391-405`: Exclude player-owned beasts (`owner_id == player_id`) from `npc_beasts`/NPC mortality and decrement `snap_tc`/`snap_kd`/`snap_na`/`snap_ht` on realm deaths.
- **`RC6-03-P1-34` `[P1]` `[PRE-EXISTING]`** *(claims `HO601-19` `duels.rs` half / `R6_X03:X03-10`)* — `src/demographics/duels.rs:332-358`: Check typed `p.observer_watched == Some(true)` alongside `w_observer_state` in `is_watched` (`IC-M2-12`).
- **`RC6-03-P1-35` `[P1]` `[PRE-EXISTING]`** *(merges `R6_N08:P1-10`, `R6_H08:P2-12`)* — `src/pruning/events_auctions.rs:151,474-493,531-564`: Port oracle `is_immortal_news`, `_is_expiring_rel_lull_cast_life` (`_is_truthy` on `"tier"|"id"|"milestone_id"` strictly inside fast-prune agency/`cast_life` lulls, key presence on non-agency events), recursive `w_world_ledgers` scan, `EVENT_ACTOR_DATA_KEYS`, met/quest/story/flag protections, and **newest-256** archive retention.
- **`RC6-03-P1-36` `[P1]` `[PRE-EXISTING]`** *(`R6_N08:P1-11`)* — `src/pruning/items_clutter.rs:265-305,344-354`: Exempt dead cast/history/active-arc/prior-player/divine-touched owners from mundane estate GC, collect non-exempt unowned/dead-stranger items immediately (30y delay only on `is_place_lost`), and exempt `prior_player`/`prior_life`/`was_player` in `compact_living_npc_item_clutter`.
- **`RC6-03-P1-37` `[P1]` `[PRE-EXISTING]`** *(`R6_N08:P1-12`)* — `src/build_gen/generator.rs:88-160,360-430`: Seed empty `person.tree_nodes` with deterministic `graph.npc_start(&root, gd)` before `allocate_npc` and persist in `apply_plan_to_person`.
- **`RC6-03-P1-38` `[P1]` `[REGRESSION]`** *(`R6_N08:P1-13` + `R6_H08:P2-13` natal overlap)* — `src/build_gen/generator.rs:540-650` (extract to **`src/build_gen/natal_pause.rs`**): Pass `dao_do_mods` + `mastery_mods` + `held_effects` into `SheetContext`, evaluate actual slot assignment of `natal_item_id` (not raw extra count), and apply `capability(3)` 2x banking speed.
- **`RC6-03-P1-39` `[P1]` `[REGRESSION]`** *(claims `XHANDOFF-P1-05` / `R6_N03:P1-6`)* — `src/build_gen/generator_cache.rs:344-372`: Multiply non-start Way node count by `dao_node_cost` from `gd` (default `2`), not `1`.
- **`RC6-03-P1-40` `[P1]` `[PRE-EXISTING]`** *(`R6_N08:P1-14`)* — `src/rating_bg_compile/{service.rs:210-335, season_batch.rs}`: Carry snapshot-time `(sig, realm, panels_before)` through `SeasonBatchInput`/`SeasonBatchResult`; skip mismatched realm/`panels_before`/`gone` on commit; stamp snapshot-time `sig` (`IC-M2-13`). **LOC Split (MANDATORY)**: `service.rs` (`768` LOC) -> extract `build_ephemeral_key*` to `src/rating_bg_compile/ephemeral_key.rs`.
- **`RC6-03-P1-41` `[P1]` `[REGRESSION]`** *(`R6_N08:P1-15`)* — `src/rating_bg_compile/season_batch.rs:124-150`: Compute per-panel worst-case `max_fights` from `(ladder.k_min..=ladder.k_max, knobs, coarse, warm)` and admit waves while `reserve + p.max_fights <= left` (eliminate `probe_fights * 8` 56% overshoot).
- **`RC6-03-P1-42` `[P1]` `[REGRESSION]`** *(`R6_H08:P1-15`)* — `tests/world_sects_ties_w12.rs:103-135`: Fix hollow `resolve_wars_weariness_truce_uses_pipe_key` test to populate real weariness fields and assert unconditionally (`tc.expect(...)`, `"s1|s2"` present, war ended `"truce"`).

### Lane `3B` — P2 (`20`: `8 [REGRESSION]`, `12 [PRE-EXISTING]`)

| ID | Tag | Location | Concrete Fix Spec |
|---|---|---|---|
| `RC6-03-P2-20` | `[REGRESSION]` | `src/sects/politics_war_ai.rs` | Set rebellion war `goal_threshold = 44` (not `48`) and persist `"backer"`. |
| `RC6-03-P2-21` | `[REGRESSION]` | `src/sects/politics_relations.rs`, `politics_war_ai.rs` | Decay `compact_breach` in peace and enforce `compact_intervene_odds` (`1.15`). |
| `RC6-03-P2-22` | `[PRE-EXISTING]` | `src/sects/politics.rs:548,619`, `politics_relations.rs:145,324,389` | Gate `expansion` on `_borders_mat > 0`, align truce-expiry/Spring-grudge order, step `pact -> peace` (never `pact -> feud` in 1 tick). |
| `RC6-03-P2-23` | `[PRE-EXISTING]` | `src/sects/politics_war_ai.rs:212-249` | Require `sa_str > 0.0`, decouple `fallback_pairs`, guard `has_active_war`. |
| `RC6-03-P2-24` | `[PRE-EXISTING]` | `src/sects/wars.rs:434,545-597`, `wars_resolve.rs:432-498` | Guard fallen great-sect vassal transfer on `victor.kind == "great"`, book war cost into `cash_costs`, wire HQ `form_ruin` hook. |
| `RC6-03-P2-25` | `[PRE-EXISTING]` | `src/sects/members.rs:46-52,224-238,377-387,504` | Data-drive `recruit_line_of`; block switching from existing sect, enforce `join_realm_floor` & non-empty player `location_id`, block rank skipping, fix atonement standing & clear `expulsion_season`. |
| `RC6-03-P2-26` | `[PRE-EXISTING]` | `src/sects/members.rs:510-544,595,641-650,697-715`, `members_ops.rs:301` | Add active-sect/hostile/expelled/NaN/`su_do` guards on shop/manual/errand; initialize `layer: Some(1)` + hydrate `def` in `learn_sect_manual`; fix `teaching_contrib_cost` fallback to `[60,200,600,1500,4000]`. |
| `RC6-03-P2-27` | `[PRE-EXISTING]` | `src/demographics/admission.rs:88-93` | Check `sect.extras.get("lineage_elements")` presence when `sect.lineage_elements.is_empty()` before falling through to `leans` (`IC-M2-11`). |
| `RC6-03-P2-28` | `[REGRESSION]` | `src/ties/ties_ops.rs` | Clear BOTH endpoints from `outside_cap` in `write_soft` enmity. |
| `RC6-03-P2-29` | `[PRE-EXISTING]` | `src/ties/tie_tick.rs:559-566,649-650`, `ties_pin.rs:171,444` | Fix `apply_repay` empty-object `soft` & `outside_cap`; fix `apply_betrayal` double victim memory & empty `favour`; honor `allow_taboo` on `ket_nghia`/past-tie in `pin_dao_lu_checked`; handle `"companion"`/`"kin"` in `end_record`. |
| `RC6-03-P2-30` | `[PRE-EXISTING]` | `src/ties/tie_inherit.rs:209,228,362` | Port oracle feud inheritance (`target == living_killer`, `"origin"` in `cause2`) and simultaneous-death labels (`"avenged"`/`"slain"`/`"target_died"`). |
| `RC6-03-P2-31` | `[PRE-EXISTING]` | `src/demographics/mod.rs:355-366,549` | Sort `default_heir_of` by `(realm_index, stage, numeric_id)`; guard empty `location_id` fallback (`home_id`) on war-death loot & fix non-war lethal duel loot. |
| `RC6-03-P2-32` | `[PRE-EXISTING]` | `src/demographics/s2_people.rs:358` | Compare `aged_old` against `0.92 * lifespan.max(1.0)` (including `lifespan_bonus`), not `base_life`. |
| `RC6-03-P2-33` | `[REGRESSION]` | `src/pruning/mod.rs:180-209,301`, `pruning/dead_strangers.rs:281-376` | Strip `w_observer_state` from Winter `compact_dead_cast_records` (ADR-0002/0017; NEVER read `observer_watched` in Winter!); add `w_world_ledgers`/dead-tie/`is_protected_history_event` blockers; complete Spring protection set (`met_list`, `past_ties`, `event_stories`, non-world `event_flags`). |
| `RC6-03-P2-34` | `[REGRESSION]` | `src/pruning/mod.rs:236-254` | Add canonical `"issuer_id"` & `"player_id"` to active-quest person protection (`X03-22` / `CC-06`). |
| `RC6-03-P2-35` | `[REGRESSION]` | `src/build_gen/generator.rs:182,187` | Claims `XHANDOFF-P2-02`: require non-empty `insect_colonies` for `has_companions`; pass monotonic `peak_realm` from `level_peak` to `allocate_npc_masteries_scored`. |
| `RC6-03-P2-36` | `[PRE-EXISTING]` | `src/build_gen/generator_cache.rs:51-52,142,225`, `generator.rs:345` | Hash full capability/artifact-base definitions in cache key; deduplicate `p.tree_nodes` in `unspent_tree_points`. |
| `RC6-03-P2-37` | `[PRE-EXISTING]` | `src/rating_bg_compile/service.rs:18-24,240-355` | Track `_prev_dirty` & reset stale `prev`/`prev_realm` on untouched fighters (`IC-M2-13`); load Elo knobs from `gd.combat_rankings.config`. |
| `RC6-03-P2-38` | `[REGRESSION]` | `src/rating_bg_compile/ephemeral_key.rs` (split from `service.rs:430-630`) | Hash `way_nodes_open`, `avatar_way_id`, `diagram_preset_foreseen`, all `capabilities`, `Value::Object`-shaped `equipped` stats, and `natal_seasons_eff`. |
| `RC6-03-P2-39` | `[REGRESSION]` | `tests/world_sects_ties_w12.rs`, `tests/world_sects_ties.rs` | Replace remaining conditional `if let` assertions with unconditional `expect`/`assert_eq!` (freeze `world_sects_ties.rs` `779` LOC; put new tests in `world_sects_ties_w13.rs`). |

### Lane `3B` — P3 (`5`: `1 [REGRESSION]`, `4 [PRE-EXISTING]`)

- `RC6-03-P3-10` `[REG]` (`rating_bg_compile/{service.rs:196, season_batch.rs:206,245}`): Respect explicit `panel_budget_share = 0.0`, thread `panel_budget_share` into `run_batch_with_threads`, and hash `panel_coarse`.
- `RC6-03-P3-11` `[PRE]` (`sects/economy.rs`): Gate unseeded sect auto-seeding to worldgen and refresh all tracks on unpaid drop.
- `RC6-03-P3-12` `[PRE]` (`ties/ties_cfg.rs`, `pruning/mod.rs`): Add `from_game_data(&GameData)` loaders for `TiesConfig` & `PruneConfig`.
- `RC6-03-P3-13` `[PRE]` (`ties/{ties_ops.rs, ties_ops_debt_feud.rs}`): Allocate tie IDs via `db.ties.next_id()` (never fabricate `TieId(1)`); clear both endpoints from `outside_cap` in `write_debt_opts`.
- `RC6-03-P3-14` `[PRE]` (`build_gen/preflight.rs:383-396`): Match `if_tag` strictly against `element` and `tags` (remove `lower_extra` chaining).

---

## 6. Wave 13 Lane `4A` Backlog (`sim-story` Events / Scripted / Cast Life / Cache — `40` RCs)

**Exclusive Writable Paths**: `v2/crates/sim-story/src/{events/**, scripted/**, cast_life/**, data_cache.rs, story_facts.rs, lib.rs}`, `v2/crates/sim-story/tests/story_engine_*.rs`, `v2/crates/sim-story/tests/wave13_4a_*.rs`.

### Lane `4A` — P0 (`3`: `3 [REGRESSION]`, `0 [PRE-EXISTING]`)

- **`RC6-04-P0-01` `[P0]` `[REGRESSION]`** *(merges `N09-P0-1`, `H09-P0-1`, `X03-01`)* — **`abs_season_of_db` double-counts `abs_season` (`2x`, Year 2400 at Year 1200) on live `w_clock`**
  - **Files**: `src/story_facts.rs:595-604` (test blind spot `tests/story_engine_events.rs:570`).
  - **Fix**: Mirror `sim-session::views::resolve_clock_abs_season` (`IC-M2-04`) so `{"year": 1200, "season": 4800, "season_i": 0}` and `{"season": 4808}` return `4800` / `4808` (never `9600`).
- **`RC6-04-P0-02` `[P0]` `[REGRESSION]`** *(merges `N09-P0-2`, `H09-P0-2`)* — **LT conservation violation: `62` omitted-source `linh_thach` effects (`7` pos, `55` neg), `StonesDelta` debits, and `mercy_perk` costs net-mint/net-burn stones**
  - **Files**: `src/events/{effects_world.rs:78-200, convert_effects.rs:76-107, convert.rs:344-354, materialize.rs:370, resolver.rs:514-521, mercy_perk.rs:108}`.
  - **Fix**: Route default/omitted/`"event_reward"`/`"event_cost"`/`"commons"`/unknown `source` in `resolve_payee_holder` to local active market `Holder::Pool(MarketKey("s<N>"))` (above reserve floor + `Holder::Stash` overflow; fallback first non-detached market; mint/burn ONLY if `db.markets.is_empty()`), route negative `StonesDelta` through `charge_event_stones`, and route `mercy_perk.rs:108` to counterparty `Holder::Npc` or local `Holder::Pool` (`IC-M2-14`). **LOC Split (MANDATORY)**: `resolver.rs` (`759` LOC) -> extract `src/events/resolver_checks.rs`.
- **`RC6-04-P0-03` `[P0]` `[REGRESSION]`** *(merges `N09-P0-3`, `H09-P1-6`)* — **Permanent `spouse_id` / `dao_lu` tie desync: missing `"authored": true` & `"allow_vow_break"`, missing `past_su_do`/`past_ket_nghia` guards, duplicate `"dao_lu_bond"` memories**
  - **Files**: `src/data_cache.rs:321-383`, `src/cast_life/{marriages.rs:321-370,647-671, courtship.rs:196-209, courtship_ops.rs:55}`, `src/scripted/{world_ops.rs:297-298, mutations.rs:453-474}`, `src/events/{resolver.rs:589,647-649,723, convert_effects.rs:193-212, materialize.rs:107-165}`, `src/story_facts.rs:619-639`.
  - **Fix**: Emit `"authored": true` on `dao_lu` pins in `enqueue_story_tie_op` (keeping 7-arg signature frozen), add `authored` & `allow_vow_break` to `StoryTieOpts` & `EventEffect::TieOp` (`IC-M2-02`; paired with `3B` `CS-3B-01`), parse `"authored"` in `convert_effects.rs`, mirror `past_su_do`/`past_ket_nghia` in `can_pair_marry_ex`/`can_pair_dao_lu_ex`, and delete duplicate `"dao_lu_bond"` memory writes in `marriages.rs`/`courtship.rs`. **LOC Split (MANDATORY)**: `marriages.rs` (`768` LOC) -> extract `src/cast_life/marriages_rules.rs`.

### Lane `4A` — P1 (`15`: `12 [REGRESSION]`, `3 [PRE-EXISTING]`)

- **`RC6-04-P1-01` `[P1]` `[REGRESSION]`** *(`N09-P1-1`)* — `src/cast_life/scenario_match.rs:467,478-487`: Enforce `req_war_unary` (`sc.requires_sect_war && (slot_idx == 0 || !matches!(slot.war_side, "same"|"ally"|"enemy"))`) inside `slot_matches_base`, rejecting empty `sect_id` or peaceful sects.
- **`RC6-04-P1-02` `[P1]` `[REGRESSION]`** *(`N09-P1-2`)* — `src/cast_life/scenario_match.rs:299-310`: Pass `slot_idx` into `slot_matches_base` and apply `sctx.sc.regions` strictly when `slot_idx == 0 && !sctx.sc.regions.is_empty()`.
- **`RC6-04-P1-03` `[P1]` `[REGRESSION]`** *(`N09-P1-3`)* — `src/events/resolver.rs:413-418` (`resolver_checks.rs`): Compute `evade_bonus` strictly from equipped/derived stealth/flee bonuses (`0.0` default), never raw `thien_phu.than_hon`.
- **`RC6-04-P1-04` `[P1]` `[REGRESSION]`** *(merges `N09-P1-5`, `H09-P1-5`)* — `src/cast_life/natal_sync.rs:106-119`: Compute active base/extra equipment slot assignment for `p.realm_index` (`build_generator.gd:3467-3504`) and set `should_pause = true` when `natal_item_id` is unslotted or overflows `EXTRA`.
- **`RC6-04-P1-05` `[P1]` `[REGRESSION]`** *(`N09-P1-6`)* — `src/cast_life/scenario_effects.rs:40-53,73-88`: Default `grant_traits` `permanent` to `false` (expire at `abs_season + 40`, `authored: false`, keep out of flat `p.traits`).
- **`RC6-04-P1-06` `[P1]` `[REGRESSION]`** *(`N09-P1-7`)* — `src/cast_life/arrivals.rs:306-326,620-642`: Filter `unattached_young_female` and `all_cast_sorted` by `featured_set = featured_cast ∪ arrived_featured` (`246` featured roster, not all `2,014` cast keys).
- **`RC6-04-P1-07` `[P1]` `[PRE-EXISTING]`** *(`N09-P1-8`)* — `src/events/{effects_apply.rs:124-132, resolver.rs:524-529}`: Add shared `apply_tu_vi_delta(db, gd, pid, amount)` in `effects_world.rs` using `sim_rules::cultivation::rules::tu_vi_step_plan` (updating `level`, `stage`, `tu_vi`, `level_peak`, `tree_points`, `extras["at_bottleneck"]`, `mark_hook_dirty`).
- **`RC6-04-P1-08` `[P1]` `[PRE-EXISTING]`** *(merges `N09-P1-9`, `H09-P1-3`)* — `src/events/{effects_apply.rs:648-657, effects_items.rs:97-123}`: Return `Option<(String, f64)>` `(herb_id, target_age)` from `resolve_plan_herb` (`min_age + 1.0` for main herbs; age search up to `500.0` for elemental herbs) and pass `"age": target_age` to `grant_event_item`.
- **`RC6-04-P1-09` `[P1]` `[REGRESSION]`** *(`N09-P1-10`)* — `src/events/{pulse.rs:413-415,553, engine.rs}`: Enqueue `kind: "hook"` at `PRIO_HOOK = 100` into `db.event_store.queue` when `engine.busy || has_pending_event_in_world(db)` and dispatch `"hook"` entries in `EventEngine::drain_queue`. **LOC Split (MANDATORY)**: `engine.rs` (`762` LOC) -> extract `src/events/engine_queue.rs`.
- **`RC6-04-P1-10` `[P1]` `[REGRESSION]`** *(`N09-P1-11`)* — `src/data_cache.rs:321-383`, `events/convert_effects.rs:193-197`: Support `"pin_kin" | "kin"` in `enqueue_story_tie_op_opts` (`"pk": "kin"`, `"authored": opts.authored`) and map `"kin" => "pin_kin"` in `convert_effects.rs` (`IC-M2-02`).
- **`RC6-04-P1-11` `[P1]` `[REGRESSION]`** *(`N09-P1-12`)* — `src/scripted/{mod.rs:414-416, actors.rs:99,152,209}`: Retain scripted claims for `until = ctx.abs_season + claim_span.max(1)` without mid-season release, mirror into `w_npc_arcs.actor_claims` (`IC-M2-14`), and check persisted claims in `scripted/actors.rs`.
- **`RC6-04-P1-12` `[P1]` `[REGRESSION]`** *(merges `N09-P1-13`, `H09-P3-15`)* — `src/events/{stories.rs, engine.rs:265-289, materialize.rs:299-307, effects_world.rs:34, convert_effects.rs:198-204, resolver.rs:638, conditions.rs:234-241}`: Add `pub story_anchor_id: String` to `LiveEvent` (from `srec.scopes["other"]`), preserve `"other"` in `convert_effects.rs:201`, and resolve `"other"` via `story_anchor_id` (fallback `npc_id`).
- **`RC6-04-P1-13` `[P1]` `[REGRESSION]`** *(merges `H09-P1-4`, `N09-P2-4`)* — `src/events/effects_items.rs:146-185,325-390`: Use per-kind `events_budgets.json` caps & default offsets (`herb_rarity_max`, `herb_age_max`, `material_rarity_max`, `cong_phap_tier_max`, `pill_price_max`, `beast_egg_rarity_max`, `insect_brood_tier_max`, `treasures`), clamp `talisman` `qty` to `1..=2`, and pass `element: Option<&str>` into `pick_catalogue_id`.
- **`RC6-04-P1-14` `[P1]` `[PRE-EXISTING]`** *(`H09-P1-7`)* — `src/events/{pulse.rs:239-256,339-363,510-527, pulse_hooks.rs:86-114, validator.rs:486-520, binding.rs:240-275}`: Track freshly spawned `PersonId` from `bind_npc` (`"new"`/`"beast"`) and roll back (`db.remove_person(pid)`) on every post-bind rejection path.
- **`RC6-04-P1-15` `[P1]` `[REGRESSION]`** *(merges `X03-14`, `H09-P2-10`)* — `src/cast_life/scenario_match_cache.rs:26-34`: Read `e.get("ref_id").or_else(|| e.get("ref")).or_else(|| e.get("owner"))` (`IC-M2-14`).

### Lane `4A` — P2 (`16`: `8 [REGRESSION]`, `8 [PRE-EXISTING]`)

| ID | Tag | Location | Concrete Fix Spec |
|---|---|---|---|
| `RC6-04-P2-01` | `[PRE-EXISTING]` | `src/scripted/mutations.rs:226-250`, `events/effects_apply.rs:189-205` | Write `grant_traits`/`grant_trait` to typed `p.npc_traits.gained` (TTL or `-1` permanent) and sync flat `p.traits` for permanent traits only. |
| `RC6-04-P2-02` | `[REGRESSION]` | `src/events/resolver.rs:280-296` | Include positive `StonesDelta`, `linh_thach_routed`, and `linh_thach_budget` in `promised_grants`. |
| `RC6-04-P2-03` | `[PRE-EXISTING]` | `src/scripted/{extra_mutations.rs:436-501, mutations.rs:350-355}` | Add `at_war` guard before `s.relation[dst]` writes, enforce `pact >= 45` / `feud <= -45` floors & truce clearing, run `sect_diplomacy` before `sect_war_start`. |
| `RC6-04-P2-04` | `[PRE-EXISTING]` | `src/cast_life/arrivals.rs:414`, `scripted/mutations.rs:195-205` | Map raw `"chan_truyen"` through `world_generation.json:continent.authored_rank` (`"noi_mon"`) and preserve raw in `authored_rank`. |
| `RC6-04-P2-05` | `[REGRESSION]` | `src/cast_life/{scenario_match.rs:331,506-532, scenarios.rs:153-157}` | Support `once_per_pair == false` fallback, key `pair_not_done` by sorted `cast_key` (fallback `PersonId`), allow rogue NPCs in `different_sect` when `s0` is non-empty. |
| `RC6-04-P2-06` | `[PRE-EXISTING]` | `src/cast_life/marriages.rs:464,575-588,632` | Remove `MAX_MARRIAGES_PER_SPRING = 3` clamp (read `proc_max_couples_per_year`, default `6`) and use keyed `GodotPcg32::keyed(ctx.seed, "proc_marriage:{year}:{season}")`. |
| `RC6-04-P2-07` | `[REGRESSION]` | `src/cast_life/courtship.rs:117-155,175-188` | Resolve `arc.sect_a`/`arc.sect_b` slugs to `SectId`; include `next_stage.min_year` (`year_wait`) in claim horizon. |
| `RC6-04-P2-08` | `[REGRESSION]` | `src/scripted/mod.rs:372-386` | Parse `legacy_summary_{vi,en}`, prefer them when `is_legacy && pf_body_*.is_empty()`, run `sub_legacy` on body strings. |
| `RC6-04-P2-09` | `[PRE-EXISTING]` | `src/scripted/mutations.rs:176-194` | Set `aged_old = true` (`!is_beast && age >= 0.92 * cur_r_life`) and clear `extras["bt_fate"]` on scripted breakthroughs (`target_r > cur_r`). |
| `RC6-04-P2-10` | `[REGRESSION]` | `src/events/{engine,effects_apply,stories}.rs` | Track `stones_granted`/`items_granted` on `StoryInstanceRecord` and enforce per-story `budget_mult` and `items_max` ceilings. |
| `RC6-04-P2-11` | `[REGRESSION]` | `src/events/conditions_custom.rs:191-195` | Return `has_flag_active(db, &sid, flag, env.abs_season) == wanted(payload)` for custom `"has_flag"`. |
| `RC6-04-P2-12` | `[PRE-EXISTING]` | `src/events/effects_apply.rs:316-347` | Mutate one-way `sa.attitude[sb]` (with `npc.sect_id` fallback) and drop dead `extras["event_attitude"]`. |
| `RC6-04-P2-13` | `[REGRESSION]` | `src/events/effects_world.rs:208-209` | Remove both string and object-form `{ "id": tr }` entries in `remove_trait_everywhere`. |
| `RC6-04-P2-14` | `[PRE-EXISTING]` | `src/events/conditions_custom.rs:543-552` | Filter `!it.lost.unwrap_or(false)` in `eval_items`. |
| `RC6-04-P2-15` | `[PRE-EXISTING]` | `src/scripted/extra_mutations.rs:217-229` | Prune expired `event_shocks` (`expires_season >= spec.abs_season`) before pushing in `apply_price_shock_to_markets`. |
| `RC6-04-P2-16` | `[REGRESSION]` | `src/data_cache.rs:115-160`, `cast_life/arrivals.rs:227`, `scripted/mod.rs:125` | Claims `HO601-16` `sim-story` half (`N02-05`): return early from `install_from_game_data` if `gd.templates_released`, and fall back to `get_cached_story_data()` in `*_from_gd` (`IC-M2-14`). |

### Lane `4A` — P3 (`6`: `2 [REGRESSION]`, `4 [PRE-EXISTING]`)

- `RC6-04-P3-01` `[REG]` (`scripted/{world_ops.rs:278-286, mod.rs:276-334}`): Resolve `sect_a`/`sect_b` before marriage check so combined `royal_marriage` + `pact_fallback` branches execute war-end/pact consistently with `:pact_only`.
- `RC6-04-P3-02` `[PRE]` (`cast_life/living_era.rs:144-158,236-240`): Complete `w_world_ledgers["eras"]` schema (unique `era_id`, `tier`/`title`/`text`/`start_year`/`end_year`/`people`/`places`/`event_id`) and lexicographic apex tie-break (`cmp_lex`).
- `RC6-04-P3-03` `[REG]` (`events/conditions_custom.rs:407-413,617-618`): Enforce `soft_s > 0` for `"enmity"` in `eval_tie_kind`; fix numeric `sect_rank_min` mapping (`0 => 1`, `1 => 2`).
- `RC6-04-P3-04` `[PRE]` (`cast_life/scenario_effects.rs:106-156,188-204,318-344`): Deduplicate unique `named_items` in `grant_gear`, clear stale `truce[dst]` on `"pact"`, reject feud/enmity on `"su_do"`.
- `RC6-04-P3-05` `[PRE]` (`events/validator.rs:604-619`, `data_cache.rs:208-216`): Preserve `live.log` for `line_vi` in NPC events; rebuild `out.facts` on partial `items_recipes`/`world_history.people`/`economy.sections` merges.
- `RC6-04-P3-06` `[PRE]` (`story_facts.rs:607-615`): Take `max(mourning_until, mourning_cd_until) > abs_season` in `is_in_mourning` (mirrored in `3B` `CS-3B-01`).

---

## 7. Wave 13 Lane `4B` Backlog (`sim-story` Quests / Interaction / Agency / Evergreen / Succession — `58` RCs + `CS-4B-01`)

**Exclusive Writable Paths**: `v2/crates/sim-story/src/{quests/**, interaction/**, agency/**, evergreen/**, succession.rs, succession/**}`, `v2/crates/sim-story/tests/wave8_f5_story_parity.rs`, `v2/crates/sim-story/tests/wave13_4b_*.rs`.

### Lane `4B` — Mandatory `[CONTRACT-SYNC]` (0 Extra RC Count — Owned by `M1`, Required for Clean Compile)

- **`CS-4B-01` `[CONTRACT-SYNC]`** *(from `M1` `IC-01` / `IC-M2-01` — **BREAKING `E0063`**)* — `src/interaction/dialogue_voice.rs:177-194,435-441`: Populate `speaker_sect_name: &'a str` on BOTH `DialogueExtras` builders (`select_dialogue_line_bilingual` and `select_greeting_line_inner`) from `speaker.parsed_sect_id().and_then(|sid| db.sects.get(sid)).map_or("", |s| s.name.as_str())`.

### Lane `4B` — P0 (`6`: `5 [REGRESSION]`, `1 [PRE-EXISTING]`)

- **`RC6-04-P0-04` `[P0]` `[PRE-EXISTING]`** *(`N10-P0-1`)* — **All `269` authored `"event"` quest stages (across `204/225` templates) are permanently softlocked**
  - **Files**: `src/quests/{stages.rs:318,477-513, generator.rs:293-305}` (extract **`src/quests/stage_events.rs`**).
  - **Fix**: Implement `pub fn trigger_stage_event(db, actor_id, quest_id, abs_season) -> QuestStageEventOutcome` (`IC-M2-06`) mirroring `quest_service.gd:745-780`, validating owner/active/deadline/stage-kind/co-location and returning + mirroring a `quest_id`-stamped `LiveEvent`-compatible `pending_event` (`M3` `5A` wires `actions/story_ops.rs:306-322`). **LOC Split (MANDATORY)**: `stages.rs` (`721` LOC) -> extract `stage_events.rs`.
- **`RC6-04-P0-05` `[P0]` `[REGRESSION]`** *(merges `N10-P0-2`, `H10-P1-1`)* — **Infinite Evergreen Beast Tide Defense Bounty farming exploit**
  - **Files**: `src/quests/board.rs:146-218`.
  - **Fix**: Gate injection on `!rec.spent_pairs.contains("evergreen_beast_tide_defense|<def_tag>")`, `!open_tpls.contains(...)`, and no active player defense quest for `reg_id` (aligned with `RC6-04-P2-23`).
- **`RC6-04-P0-06` `[P0]` `[REGRESSION]`** *(merges `N10-P0-3`, `H10-P0-2`, `H10-P1-5`)* — **NPC-to-NPC overdue loans corrupt player-facing `attitude` and `interaction_flags`; `refresh_lender_loan_flags` clobbers multi-borrower state**
  - **Files**: `src/interaction/{season_tick.rs:163-196,212-235, verb_loans.rs:47-91, verbs.rs:212-235}`.
  - **Fix**: Move `lender.attitude -= overdue_pen` & `refresh_lender_loan_flags` strictly inside `if debtor_is_player`; aggregate `refresh_lender_loan_flags` strictly over `debtor_id == active_player_id`; keep pair-scoped `soft_enmity` for NPC-to-NPC overdue loans; evaluate `owes_loan`/`owes_loan_overdue` per `(actor_id, npc_id)` pair in `verbs.rs:212-235`. **LOC Split (MANDATORY)**: `verb_loans.rs` (`734` LOC) -> extract `src/interaction/verb_manuals.rs`.
- **`RC6-04-P0-07` `[P0]` `[REGRESSION]`** *(`N10-P0-4`)* — **`select_ambition_fast_with_travel` skips `cultivate_diligently`, causing ~0% idle cultivation and runaway NPC travel**
  - **Files**: `src/agency/{ambition.rs:306-308, mod.rs:395}`.
  - **Fix**: Include `cultivate_diligently` in weighted roulette whenever `base_weight > 0.0 && tier_gate > 0.0` (`IC-M2-14`), keeping `GOAL_CULTIVATE_DILIGENTLY` as `total_w <= 0.0` fallback and keeping `hash_i64_dec`/`hash_u64_dec` untouched.
- **`RC6-04-P0-08` `[P0]` `[REGRESSION]`** *(merges `N10-P0-5`, `X03-03`)* — **Direct `b.location_id` mutation in `settle_heir_estate_ex` corrupts `WorldDb::by_place`/`by_province` (`db.audit()` fails)**
  - **Files**: `src/succession.rs:547-557`.
  - **Fix**: Replace direct `b.location_id = heir_loc.clone()` with `let _ = db.set_person_location(bid, heir_place_id);` after releasing mutable borrow (`IC-M2-14`). **LOC Split (MANDATORY)**: `succession.rs` (`761` LOC) -> split into `src/succession/{mod,estate,abode}.rs`.
- **`RC6-04-P0-09` `[P0]` `[REGRESSION]`** *(claims `HO601-04`/`XCR-P0-02` `sim-story` half; merges `R6-X04-P0-04`, `R6_N20-P0-04`)* — **`co_reside_dao_lu` omits `spouse.home_id` and `extras["co_residing_with"]`, breaking `S8b` relocation and co-residing UI toggle**
  - **Files**: `src/interaction/service.rs:373-417`.
  - **Fix**: Target `actor.home_id` (fallback `actor.location_id`), move via `db.set_person_location`, sync `spouse.home_id`, set BOTH `extras["co_residing_with"] = String(actor_id)` and `extras["co_residing"] = Bool(true)`, and export `pub fn separate_dao_lu(db, actor_id, spouse_id) -> InteractionOutcome` clearing both keys and detaching `spouse.home_id` (`IC-M2-03`).

### Lane `4B` — P1 (`29`: `18 [REGRESSION]`, `11 [PRE-EXISTING]`)

- **`RC6-04-P1-16` `[P1]` `[REGRESSION]`** *(merges `N10-P1-1`, `H10-P1-2`)* — `src/succession/estate.rs` (`succession.rs:189-201,255-263,291-297,330-375`): Compute `eff_abode_grade = if abode_inherited { heir_abode_grade.max((prev_grade - 1).max(1)) } else { heir_abode_grade }` for `max_plots`, mark untransferred planted herbs `lost = true`, skip items with non-null `extras["destroyed_year"]` during disposal (`IC-M2-14`).
- **`RC6-04-P1-17` `[P1]` `[REGRESSION]`** *(merges `N10-P1-2`, `H10-P1-7`)* — `src/quests/stages.rs:637-657`: Honor explicit `abs_season` parameter in `on_mission_tick_at` (fallback `abs_season_of_db(db)` only if `< 0`).
- **`RC6-04-P1-18` `[P1]` `[PRE-EXISTING]`** *(`N10-P1-3`)* — `src/quests/generator.rs:338-348,617-655` (extract **`src/quests/rewards.rs`**): Filter `reward_standing` to `role.is_empty() || matches!(role, "player"|"offerer_sect")`; implement Formula A (`quest_cash_share = 0.20`, `quest_tu_vi_share = 0.50`, `S_plan`, `I_r`, `E_r`). **LOC Split (MANDATORY)**: `generator.rs` (`700` LOC) -> extract `rewards.rs`.
- **`RC6-04-P1-19` `[P1]` `[PRE-EXISTING]`** *(`N10-P1-4`)* — `src/quests/{generator.rs:375, service.rs:666, service_deadlines.rs:14-78}`: Preserve `rare_reward: Option<Value>` on `QuestTemplate`/`QuestOffer`/`QuestRecord` (`IC-M2-14`) and dispatch all 4 kinds (`quest_boon` cap `48.0`, `tree_point` cap `3`, `insight` at Nascent Soul+, `above_cap_item`). **LOC Split (MANDATORY)**: `service.rs` (`727` LOC) -> extract `service_offers.rs`.
- **`RC6-04-P1-20` `[P1]` `[REGRESSION]`** *(merges `N10-P1-5`, `H10-P0-1`)* — `src/quests/{board.rs:119-146, service.rs:656-665, service_deadlines.rs:113,155,213, generator.rs}`: Skip global `cd::<tpl_id>` on board quests (or key by `place_id:tpl_id`); pass `&rec.spent_pairs` into `QuestOfferParams` and filter strictly by `(tpl.id, fact_id)` pair.
- **`RC6-04-P1-21` `[P1]` `[PRE-EXISTING]`** *(`N10-P1-6`)* — `src/quests/service.rs:150-198,215-323`: Validate `actor.alive`, co-location (`place_id`), and living `target_id` on `accept_quest` & direct `"offered"` accepts; cap `ask_work` at `rule_i64("offers_per_season", 3)`.
- **`RC6-04-P1-22` `[P1]` `[PRE-EXISTING]`** *(`N10-P1-7`)* — `src/quests/{board.rs:226, service_deadlines.rs:282-320}`: Resolve `holder_sect` from `db.places[place_id].holder` in `refresh_place_board` so holding sects fund board bounties before `Holder::Pool`.
- **`RC6-04-P1-23` `[P1]` `[PRE-EXISTING]`** *(`N10-P1-8`)* — `src/interaction/verbs.rs`: Enforce `actor.season_time_used.unwrap_or(0.0) + vdef.time <= 1.0 + 1e-6` (`"insufficient_focus_time"`) and increment `season_time_used` on the 7 timed verbs.
- **`RC6-04-P1-24` `[P1]` `[REGRESSION]`** *(merges `N10-P1-9`, `H10-P2-4`)* — `src/interaction/reqs.rs:228-303`: Use local `is_celibate_only_blocked(db, actor)` for player (`IC-M2-14`), check high-rank & elderly on `npc` only, remove trailing `&& rt == "romance_eligible"`, and enforce `!are_spouses` living-spouse rejection for `dao_lu`, `charm`, and `dual_cultivation_eligible`.
- **`RC6-04-P1-25` `[P1]` `[REGRESSION]`** *(`N10-P1-10`)* — `src/interaction/{verb_loans.rs:221-260,359-450, season_tick.rs:212-235}`: Support repaying `t.pin["favour"] == actor.id` obligations; add `cancel_loan_followups(db, loan_id, debtor, lender)` called from both `apply_loan_repay` and deceased write-off.
- **`RC6-04-P1-26` `[P1]` `[REGRESSION]`** *(`N10-P1-11`)* — `src/interaction/{verb_effects.rs:467-512,599-616, season_tick.rs:47-66}`: Default omitted `set_flag` TTL to `-1` (permanent); read `eff.get("duration_seasons").or_else(|| eff.get("seasons")).unwrap_or(4)` in `clan_invoke_bonus`.
- **`RC6-04-P1-27` `[P1]` `[REGRESSION]`** *(`N10-P1-12`)* — `src/interaction/reqs.rs:46-75`: Check `vdef.source_trait` against `held_trait_ids(p)` before consulting `get_cached_story_data()`.
- **`RC6-04-P1-28` `[P1]` `[REGRESSION]`** *(`N10-P1-13`)* — `src/interaction/{verb_effects_ext.rs:327,357-369, verb_effects.rs:198-206,583-590, verbs.rs:450-460,549-555}`: Clamp `wager_stones` `p_win` to `[0.25, 0.75]` & replace `+att_gain` with `greedy_loss_att`; compute `charm_tier` from `comely` tier; remove unauthored `+1` on `news`/`about`/`ask_history`/`drink_with`; honor `righteous_amount`/`demonic_amount` & exempt `tempt` refuse from `att_cap`; return `reason = "refused"` on `threaten` `"refuse"|"ambush"`.
- **`RC6-04-P1-29` `[P1]` `[REGRESSION]`** *(merges `N10-P1-14`, `H10-P1-10`)* — `src/agency/arcs_climax.rs:297-356`: Match oracle escape talismans `["than_hanh", "kim_cuong", "an_than", "huyen_thuan_phu"]` (excluding `is_phu_bao`/`reserved`), read typed `injured_seasons`/`injured_this_season` + severe extras, and check `"bloodthirsty"`, `"wrathful"`, `"warlike"`.
- **`RC6-04-P1-30` `[P1]` `[PRE-EXISTING]`** *(`N10-P1-15`)* — `src/agency/{mod.rs:352,411-432,510-590, tier_cadence.rs:25, tier_sync.rs}`: Filter `all_places` by `!hidden && open`; pass Top-50/prodigy/player-tie sets into `derived_floor_fast`; persist `agent["goal_cooldowns"][goal]`.
- **`RC6-04-P1-31` `[P1]` `[PRE-EXISTING]`** *(merges `N10-P1-16`, `H10-P1-16`)* — `src/agency/{dynamic_ages.rs:325,366,407,414, dynamic_ages_gp.rs:94-99}`: Implement `_build_top_ranked_with_hysteresis` (`gp_entry_hysteresis_margin = 0.12`), honor `gp_exit_season`, and port exact oracle GP demotion disjunction (`high_elders == 0 || regs == 0 || ...`). **LOC Split (MANDATORY)**: `dynamic_ages.rs` (`738` LOC) -> move GP logic to `dynamic_ages_gp.rs`.
- **`RC6-04-P1-32` `[P1]` `[REGRESSION]`** *(merges `N10-P1-17`, `H10-P1-14`)* — `src/agency/dynamic_ages_ruins.rs:216,260-310`, `src/succession/estate.rs`: Stamp `"ruined"` (or `"scarred_landmark"` for HQ/last market), route both sweeps through detached-aware `resolve_market_sect_for_place` (`IC-M2-14`), and retain ruin rows if `bal > 0.0` and zero active markets exist.
- **`RC6-04-P1-33` `[P1]` `[REGRESSION]`** *(merges `N10-P1-18`, `H10-P2-13`)* — `src/evergreen/{mod.rs:246-260,531-546, state.rs:233-242}`: Release `CLAIM_OWNER` claims in `clear_active_prodigies`; recompute due years dynamically against current `eff_mult`.
- **`RC6-04-P1-34` `[P1]` `[REGRESSION]`** *(`H10-P0-3`)* — `src/agency/{dynamic_ages_telemetry.rs:388-405, colocation.rs:291-297}`: Emit `"winner"`/`"loser"` in `coloc_duel` `ev.data`; resolve `ht_fall` victim strictly from `ev.data["loser"|"victim_id"|"dead"]` (fallback `ev.people` only when `len() == 1`).
- **`RC6-04-P1-35` `[P1]` `[PRE-EXISTING]`** *(`H10-P1-3`)* — `src/succession/estate.rs` (`succession.rs:594-617`): Include `p.equip_slots.values()` in `equipped_item_ids`.
- **`RC6-04-P1-36` `[P1]` `[REGRESSION]`** *(`H10-P1-4`)* — `src/succession/abode.rs` (`succession.rs:737-756`): Verify existing `places[home_id].qi["abode"]["owner"]` is absent/empty or `== old_pid` before overwriting in `inherit_abode` (`IC-M2-14`).
- **`RC6-04-P1-37` `[P1]` `[REGRESSION]`** *(`H10-P1-6`)* — `src/interaction/verb_effects.rs:637-680`: Delegate dialogue `"work"` to shared `quests::service::ask_work` logic enforcing active cap, `offers_per_season`, hostility, and sect `source`; set `result_override = Some("no_work")` when no offer generated. **LOC Split**: extract `src/interaction/verb_prevalidate.rs`.
- **`RC6-04-P1-38` `[P1]` `[REGRESSION]`** *(`H10-P1-8`)* — `src/agency/dynamic_ages_telemetry.rs:108-132`: Fall back to `pl.density / qi["base_density"|"land_density"]` in `avg_world_qi_ratio` (fixing constant `1.0` across all `1,536` Y200 places).
- **`RC6-04-P1-39` `[P1]` `[REGRESSION]`** *(`H10-P1-9`)* — `src/agency/dynamic_ages.rs:562-578`: Deduplicate active Beast Tides / Demonic Incursions by `region_id` across `active_cycles` and `regions.extras["crisis_pressure"]`.
- **`RC6-04-P1-40` `[P1]` `[REGRESSION]`** *(`H10-P1-11`)* — `src/agency/{arcs.rs:41-56, arcs_climax.rs:60-85}`: Persist `pub variant_id: String` on `ArcRecord`, select deterministically at seed time, and resolve matching variant in `stage4_spec_for_family`.
- **`RC6-04-P1-41` `[P1]` `[REGRESSION]`** *(`H10-P1-13`)* — `src/evergreen/mod.rs:113-168,447-457`: Branch `ProseComposer` key & event type on `is_demon` (`"demonic_incursion"` / `"evergreen_demonic_incursion"`) and recompute `flag:world|beast_tide_active` expiry in `record_defense_bounty_completed`.
- **`RC6-04-P1-42` `[P1]` `[PRE-EXISTING]`** *(`H10-P1-15`)* — `src/interaction/{reqs.rs:487-505, verb_effects.rs:63-170, verb_effects_ext.rs:427-470}`: Allow `trade_curio` natal `param = "confirm:<id>"` through `player_has_giftable` and prevalidate `"trade_curio_debt"` in `prevalidate_effects`.
- **`RC6-04-P1-43` `[P1]` `[PRE-EXISTING]`** *(`X03-17`)* — `src/agency/arcs.rs:285-305`: Read `w_storyteller_rules["arc_tempo_mult"]` (`clamp(0.5, 2.5)`, default `1.0`) and scale stage advance (`clamp(0.0, 0.95)`) (`IC-M2-05`).
- **`RC6-04-P1-44` `[P1]` `[PRE-EXISTING]`** *(`N10-P2-4`, upgraded to P1 by Y200 proof)* — `src/agency/{arcs.rs:39,240-470, arcs_climax.rs:478-545}` (extract **`src/agency/arcs_store.rs`**): Load/save canonical `w_npc_arcs["active"]` (fallback `"arcs"`) supporting Y200 (`arc_id`, `variant_id`, `roles.{lead_a,lead_b}`, `stage_entered_season`) & legacy v2 (`IC-M2-05`), loop organic seeding up to `max_new_arcs_per_season`/`arc_warmup_cap`, and sync `agent["state"] = STATE_IN_ARC`.

### Lane `4B` — P2 (`14`: `4 [REGRESSION]`, `10 [PRE-EXISTING]`)

| ID | Tag | Location | Concrete Fix Spec |
|---|---|---|---|
| `RC6-04-P2-17` | `[PRE-EXISTING]` | `src/quests/{generator.rs:583-587, stages.rs:256-267}` | Set `s.target_id = target_id` for `"deliver"` when `target_slot` is non-empty; prefer stage `target_id` over `issuer_id` in `consume_deliver_requirement`. |
| `RC6-04-P2-18` | `[REGRESSION]` | `src/quests/service_deadlines.rs:116-198` | Branch on `status == "orphaned"` before mutating status so orphaned quests drop penalty-free (`reoffer_cooldown_dropped = 8`). |
| `RC6-04-P2-19` | `[REGRESSION]` | `src/quests/board.rs:32-44,250-308` | Use `4usize.saturating_sub(leads.len())`, filter hostile/hidden contacts, pick via keyed RNG, align oracle schema (`contact_npc_id`/`major_rumor_lead`/`+4` TTL), read `board_place_kinds` from config. |
| `RC6-04-P2-20` | `[PRE-EXISTING]` | `src/succession/estate.rs` (`succession.rs:364,412-418,505-540`) | Resolve `heir_holder` via `db.ledger.player_id() == Some(new_pid)` and union `old.beasts` with all living `owner_id == old_pid` beasts. |
| `RC6-04-P2-21` | `[PRE-EXISTING]` | `tests/wave8_f5_story_parity.rs:146-661` | Remove dead `let _ = resolve_choice;` and add real-data parity assertions (new Wave 13 tests in `tests/wave13_4b_*.rs`). |
| `RC6-04-P2-22` | `[PRE-EXISTING]` | `src/interaction/service.rs:135,162-295` | Reject empty `location_id` interactions and route typed `InteractionVerb` variants through `exec_verb_from_data` when `npc_interactions` is cached. |
| `RC6-04-P2-23` | `[REGRESSION]` | `src/quests/board.rs:171-173,214` | Read canonical `tag` from `evergreen_defense_quest_region_{reg_id}` flag payload; do not evict `offers[0]` on same-season non-rotating refresh. |
| `RC6-04-P2-24` | `[REGRESSION]` | `src/interaction/{verb_loans.rs:209-214,287-292, verb_effects_ext.rs:302-307}` | Reject non-empty unparseable/non-finite/`<= 0.0` `param` (except `"loan"` sentinel on `"help"`) with `"invalid_amount"`. |
| `RC6-04-P2-25` | `[PRE-EXISTING]` | `src/interaction/verb_loans.rs:248-255,403-415,569-585` | Check `sim_world::ties::debt_s > 0` before tie-debt repayment; inspect typed `cp_opt` element metadata in `teachable_manuals`. |
| `RC6-04-P2-26` | `[PRE-EXISTING]` | `src/agency/arcs_climax.rs:455-465` | Fall back to `obj.get("payload").and_then(|p| p.get("a"|"b"))` in `has_pending_ket_nghia_tie`. |
| `RC6-04-P2-27` | `[PRE-EXISTING]` | `src/agency/dynamic_ages_gp.rs:47-69` | Validate `fallback_lord` exists, is `"active"`, and `kind == Some("great")` in `apply_gp_demotion`. |
| `RC6-04-P2-28` | `[PRE-EXISTING]` | `src/agency/dynamic_ages_ruins.rs:133,163-167,180,416-430` | Add `.max(0.0)` on `balance(&src_holder)`, seed `ruin_seq` from max existing numeric suffix, gate `from_pool` salvage on `salvage_eligible == true`. |
| `RC6-04-P2-29` | `[PRE-EXISTING]` | `src/agency/{travel.rs:12-83, config_loader.rs:41}` | Load travel speeds from `travel_rules.json` (fallback defaults) and encounter cap from config data. |
| `RC6-04-P2-30` | `[PRE-EXISTING]` | `src/agency/milestones.rs:301-327` | Model multi-season `milestone_dur_min..max` (`3..6`) with `ActorClaims` locking, preserving `last_notable_season` refresh upon completion. |

### Lane `4B` — P3 (`9`: `1 [REGRESSION]`, `8 [PRE-EXISTING]`)

- `RC6-04-P3-07` `[REG]` (`quests/generator.rs:410-415,592`): Gate `board_ok` on `strict_source`; clamp fallback `reach` `target_realm` to `<= 4`.
- `RC6-04-P3-08` `[PRE]` (`evergreen/state.rs:169-176,200-228`): Sync `last_champion_id` back to `cycles.grand_gathering.previous_winner` in `save_state`.
- `RC6-04-P3-09` `[PRE]` (`interaction/dialogue_voice.rs:537-546`): Return `""` when unresolved `late_dao_lu`/`late_spouse` string parses as a raw `PersonId` (`"p42"`).
- `RC6-04-P3-10` `[PRE]` (`agency/colocation.rs:242,291-297`): Pass `"soft_friend"` (not `"soft"`) and emit `"upset"` in `coloc_duel` `ev.data`.
- `RC6-04-P3-11` `[PRE]` (`agency/dynamic_ages_ruins.rs:565-618`): Left-pad shorter columns to `years.len()` in `fold_series_slice`.
- `RC6-04-P3-12` `[PRE]` (`agency/arcs.rs:289-294`): Replace magic `0.30` sentinel with `base_advance_override: Option<f64>`.
- `RC6-04-P3-13` `[PRE]` (`agency/arcs.rs:409-413`): Prefer co-located/same-region/tied partner via keyed RNG in forced-arc partner picker.
- `RC6-04-P3-14` `[PRE]` (`agency/dynamic_ages_telemetry.rs:199-207`): Fail closed in `sect_can_promote_to_gp` when `leader_id` is empty/absent.
- `RC6-04-P3-15` `[PRE]` (`interaction/season_tick.rs:231-242`): Remove misleading `"repay"` tie op enqueue on deceased loan write-off.

---

## 8. Mandatory Regression Test Matrix (ALL `15` P0 + ALL `86` P1 + `2` Contract Syncs = `103` Tests)

Every P0, P1, and `[CONTRACT-SYNC]` MUST ship with a deterministic, unconditional regression test (`db.audit().is_ok()` and `db.ledger_gap().abs() < 1e-5` on every stateful test).

### 8.1 Lane `3A` (`17` Tests — `tests/world_econ_w13.rs` & `src/economy/market_ops_tests.rs`)

| ID | Test Function | Key Unconditional Assertion |
|---|---|---|
| `RC6-03-P0-01` | `p0_01_prov_cache_single_access_scale` | `access = 0.25`, output `1000.0`: `reg_val_by_class == 1000.0`; `S7a` `goods_income` & `calibrate_markets` reflect `250.0` (1x), never `62.5` (`access^2`). |
| `RC6-03-P0-02` | `p0_02_auction_wtp_anti_flip_and_sect_support_gate` | `shelf_origin` lot (`v_app=1000, reserve=700`) yields `0` finalists (`550 < 700`); strained/non-upgrade elder gets `sect_support == 0`. |
| `RC6-03-P0-03` | `p0_03_remote_and_dead_market_auction_rejected` | Remote actor & dead actor calling `bulk_sell`, `pawn_item_desk`, `consign_auction_item`, `bulk_buy`, `buy_showcase` all fail with zero mutation. |
| `RC6-03-P1-01` | `p1_01_raise_abode_guards_and_player_upkeep_fade` | Rejects `pending > 0`, remote actor, `target > effective_max_grade`; `s6_abode` bills & fades insolvent player abode. |
| `RC6-03-P1-02` | `p1_02_sub_1_lt_micro_sale_no_stone_printing` | Populated `d`/`d_last` (`place_demand == Some`); selling `10` units of `0.15 LT` item yields `<= 2 LT`, never `10 LT`. |
| `RC6-03-P1-03` | `p1_03_s7_raw_pool_subtracts_demand_and_player_trades` | 20 seasons of `s7_economy` + `bulk_buy`/`bulk_sell` keeps `classes[cid].pool` bounded near equilibrium and preserves `0.005 > 1e-6`. |
| `RC6-03-P1-04` | `p1_04_formula_l1_local_prices_and_region_trades` | Surplus `r1` vs deficit `r2` (`access < 1`) produces `r1.p_loc < m.p < r2.p_loc` and persists/decays `m.regions["r2"].trades`. |
| `RC6-03-P1-05` | `p1_05_formula_de_demand_before_spoilage` | `stock=100, supply=0, demand=100, dk=0.5` -> `short == 0.0` & `spoil == 0.0`. |
| `RC6-03-P1-06` | `p1_06_gp_setbacks_single_roll_and_shock_mult` | 4-season `beast_tide` rolls setback once per onset; `raid` queues shock; `conquest` skips `war_raid`; `provinces_events` applies `province_shock_mult`. |
| `RC6-03-P1-07` | `p1_07_gp_paying_sect_precedence_no_founder_fallback` | Verifies `owner_player_id -> None`, `wilderness -> None`, conquered `region.holder = s2 -> Some(s2)`, unheld with `founder = s1 -> None`. |
| `RC6-03-P1-08` | `p1_08_manual_leaks_v1_schema_20_rolls_dist_and_prune` | v1-schema leak rolls exact `20` times; missing-tile `dist == d_reach`; discovered leaks prune. |
| `RC6-03-P1-09` | `p1_09_auction_house_lot_forbids_zero_stone_self_subsidy` | House lot won by `house_target` elder with `0` cash is NOT sold for `0` stones; consigned `RC03-P1-11` self-subsidy still works. |
| `RC6-03-P1-10` | `p1_10_legacy_unsold_lot_no_double_refund` | Legacy unsold lot (`deposit=100, fee=20, headroom=50`) conserves `credited + pending_refund + fee_forfeited == 100.0`. |
| `RC6-03-P1-11` | `p1_11_non_live_province_buildings_never_billed_or_ruined` | `storehouse`/`market_hall`/`warding_wall` (`live: false`) incur `0.0` upkeep and never ruin. |
| `RC6-03-P1-12` | `p1_12_retarget_damaged_gp_preserves_pool_lt` | Retargeting damaged GP with `pool_lt = 400` preserves `min(400, new_target_cost)`. |
| `RC6-03-P1-13` | `p1_13_formula_f_flows_and_crafted_config_knobs` | Season-1 flows honor reserve floor & Formula F `q_close`/`safe_ab`; crafted settlement honors `tp_by_realm`/`v_lo`/`fill_tol`. |
| `RC6-03-P1-14` | `p1_14_outbound_barter_auction_sell_refunds_side_tree_and_valid_id` | Side-tree points refund in `barter_commit` (incl. stack merge), `consign_auction_item`, `bulk_sell`; `barter_commit` returns live post-merge `ItemId`s. |

### 8.2 Lane `3B` (`32` Tests — `tests/world_sects_ties_w13.rs` & `tests/world_sects_ties_w12.rs`)

| ID | Test Function | Key Unconditional Assertion |
|---|---|---|
| `RC6-03-P0-04` | `p0_04_works_build_best_schema_kind_due_repair_and_track` | Preserves multi-building array, sets `"building"` + `left`, books `kind_due`, `0.5x` repair, zero `"auto"` track, honors `builds_per_season=2`/`save_seasons_max=8`. |
| `RC6-03-P0-05` | `p0_05_sect_dials_converge_to_neutral_no_ratchet` | Dial at `4` with `nd=0, pull=0` steps `4 -> 3 -> 2` and stabilizes at `2`. |
| `RC6-03-P0-06` | `p0_06_build_gen_alloc_profile_and_keystone_boost` | Core Formation NPC with 1 tech & no initial keystone gets `PROF_BOOST_SYNERGY_KS` + populated `active_tags`/`dmg_tags`; realm-1 non-authored gets `PROF_FORBID_KEYSTONES`. |
| `RC6-03-P1-15` | `p1_15_force_succession_claim_and_loss_cleanup` | `force_succession` writes full schema (`status: "open"`, `player_id`, `contender_id`); `claim_sect_succession` succeeds; challenge defeat clears pending. |
| `RC6-03-P1-16` | `p1_16_dissolve_minor_sect_transfers_bare_holder_and_clears_leader` | Bare `holder = "s1"` receives dissolved treasury in `pool:s1`, `sect.leader_id == None`, `ledger_gap == 0`. |
| `RC6-03-P1-17` | `p1_17_hereditary_clan_kin_ties_and_fail_cooldown_cfg` | `pin["kin"]` sibling beats non-kin elder; config reads `fail_cooldown_seasons` & `politics.hereditary_clan_kin_realm_bonus`. |
| `RC6-03-P1-18` | `p1_18_sect_economy_cache_key_includes_pay_by_state` | Differing `pay_by_state["strained"]` yields distinct 64-bit `cache_key` and zero cross-world bleed. |
| `RC6-03-P1-19` | `p1_19_upkeep_works_pro_rata_and_great_projects` | Province buildings settle pro-rata (`pb_paid/pb_cash`); priority-4 Great Projects set `pending_upkeep = 1 / -1` with `BurnGreatProject`. |
| `RC6-03-P1-20` | `p1_20_conclude_war_missing_war_is_noop` | Missing active war returns `Ok(false)` with zero annexation. |
| `RC6-03-P1-21` | `p1_21_resolve_wars_reads_target_vassal_def_mult` | `"vassal"` war using `"target_vassal"` computes vassal `def_mult`, not overlord seat fortress. |
| `RC6-03-P1-22` | `p1_22_diplomacy_gated_refunds_on_inner_failure` | Inner failure returns `false` with 100% unchanged stones and contribution (`ledger_gap == 0`). |
| `RC6-03-P1-23` | `p1_23_join_sect_succeeds_at_branch_hall` | Loose cultivator at branch hall (`hall_of == sect.key`, distinct from HQ) joins with `ok == true`. |
| `RC6-03-P1-24` | `p1_24_treasury_stock_for_deterministic_3_to_6_slots` | Returns `3..=6` deterministic 18-field `TreasuryStockEntry` items (`item_id = "<sid>:<abs_season>:<idx>"`, `stock = Some(1)`, `bound = false`), rotating by season. |
| `RC6-03-P1-25` | `p1_25_families_link_skips_dead_siblings` | Newborn does NOT get `"kin"` tie to dead sibling; dead sibling compacts cleanly. |
| `RC6-03-P1-26` | `p1_26_notable_ignores_outer_authored_rank` | `authored_rank = Some("ngoai_mon")` -> `notable == false`; `Some("truong_lao")` -> `true`. |
| `RC6-03-P1-27` | `p1_27_rule6_notable_gate_ket_nghia_and_dao_lu_opts` | Rejects non-authored non-notable `ket_nghia`; `add_pinned_opts(..., "dao_lu")` enforces `pin_dao_lu_checked`. |
| `CS-3B-01` | `cs_3b_01_tie_parse_allow_vow_break_mourning_max_and_co_residing_clear` | `TieOp::Pinned { allow_vow_break: true }` bypasses celibacy/widow vow; `max(mourning_until, mourning_cd_until)` blocks correctly; `dao_lu` death/end clears both `co_residing_with` & `co_residing`. |
| `RC6-03-P1-28` | `p1_28_clear_spouse_field_preserves_late_spouse_all_death_reasons` | `"avenged"`, `"target_died"`, `"natural_death"`, and `!other_alive` all preserve `late_spouse`/`late_dao_lu`. |
| `RC6-03-P1-29` | `p1_29_widow_status_reads_typed_aged_old` | Typed `p.aged_old = true` (empty `extras`) classifies aged-old widow. |
| `RC6-03-P1-30` | `p1_30_owner_has_active_beast_pen_exact_key_level_dormant` | Checks `works["beast_pen"].level >= 1 && !"beast_pen" in dormant`; rejects `abode.grade = 3` without pen. |
| `RC6-03-P1-31` | `p1_31_sect_effective_capacity_uses_institutions_and_mult` | Scales strictly with effective `"institutions" * capacity_mult`, unaffected by `"holdings"`. |
| `RC6-03-P1-32` | `p1_32_credit_level_peak_points_when_gd_none` | `run_s2_people` (`gd_opt = None`) credits stage & breakthrough bonuses matching `ladder::points_total`. |
| `RC6-03-P1-33` | `p1_33_s2_people_skips_player_beasts_and_decrements_realm_snaps` | Player beast excluded from `npc_beasts`/NPC mortality; dying `realm = 4` NPC decrements `snap_ht`. |
| `RC6-03-P1-34` | `p1_34_duels_is_watched_checks_typed_observer_watched` | Typed `p.observer_watched = Some(true)` with empty `w_observer_state` -> `is_watched == true`. |
| `RC6-03-P1-35` | `p1_35_prune_old_events_immortal_news_data_keys_and_newest_256` | Preserves immortal `news: true`, `data["killer_id"]`, nested `w_world_ledgers`; prunes `cast_life` lull; retains newest 256 archived events. |
| `RC6-03-P1-36` | `p1_36_gc_items_exempts_cast_active_arc_and_immediate_stranger_gc` | Exempts dead cast/active-arc & living `prior_player`; collects dead stranger & unowned immediately. |
| `RC6-03-P1-37` | `p1_37_build_gen_seeds_empty_tree_nodes_via_npc_start` | Empty `tree_nodes` with `tree_points = 5` seeds `npc_start` and allocates `> 0` non-start nodes. |
| `RC6-03-P1-38` | `p1_38_sync_natal_pause_dao_mods_slot_check_and_cap3` | Honors Dao Do `+1 artifact_slots`, checks natal slot directly, banks at 2x speed under `capability(3)`. |
| `RC6-03-P1-39` | `p1_39_way_points_spent_uses_dao_node_cost_2` | 3 open non-start Way nodes deduct `3 * 2 = 6` points (from `dao_node_cost`), not `3`. |
| `RC6-03-P1-40` | `p1_40_roll_ratings_enforces_realm_panels_before_and_snapshot_sig` | Skips realm/`panels_before` mismatch; commits snapshot-time `sig_t0` (never commit-time `sig_t1`). |
| `RC6-03-P1-41` | `p1_41_season_batch_panel_budget_no_overshoot_and_coarse_fit` | Live ladder (`-256..=416`, `panel_budget=90`) has `used_fights <= panel_budget` and admits coarse panels. |
| `RC6-03-P1-42` | `resolve_wars_weariness_truce_uses_pipe_key` (`world_sects_ties_w12.rs`) | Real weariness fields -> `tc.expect(...)`, `"s1|s2"` present, `!contains("s1:s2")`, `relation == "truce"`. |

### 8.3 Lane `4A` (`18` Tests — `tests/story_engine_events.rs`, `tests/story_engine_stories.rs`, `tests/wave13_4a_regressions.rs`)

| ID | Test Function | Key Unconditional Assertion |
|---|---|---|
| `RC6-04-P0-01` | `w13_4a_abs_season_clock_parity` | `s1_begin_season(1205, 1, 4821)` & Y200 `{"season": 4808}` -> `abs_season_of_db == 4821` / `4808`; mourning & timed flags active. |
| `RC6-04-P0-02` | `w13_4a_omitted_source_lt_and_mercy_conservation` | Omitted-source `linh_thach_budget`/cost, negative `StonesDelta`, `choose_mercy` all route to `Pool`/`Stash`/`Npc` (`0` mint/burn, `ledger_gap < 1e-5`). |
| `RC6-04-P0-03` | `w13_4a_dao_lu_authored_bijection_and_single_memory` | Non-notable NPC marriage -> `dao_lu` tie exists after `S8b`, `spouse_id` bijects, `"dao_lu_bond"` memory count == `1`, `past_su_do`/`past_ket_nghia` blocked. |
| `RC6-04-P1-01` | `w13_4a_war_scenario_requires_sect_war_s0` | `requires_sect_war: true` with `slots[0].war_side == ""` rejects peaceful sects and matches warring sects. |
| `RC6-04-P1-02` | `w13_4a_scenario_regions_only_constrains_slot0` | `regions: [1], same_region: false` matches `(a0 in r1, a1 in r2)` and rejects `a0 in r2`. |
| `RC6-04-P1-03` | `w13_4a_evade_check_ignores_raw_than_hon` | Unequipped `than_hon = 90` evade check matches base formula (~`0.05..0.15`), never pinned at `0.95`. |
| `RC6-04-P1-04` | `w13_4a_natal_sync_pauses_on_slot_overflow` | Overflowed natal artifact sets `natal_paused == Some(true)` and banks tenure; re-slotting unpauses. |
| `RC6-04-P1-05` | `w13_4a_scenario_grant_traits_temporary_default` | Omitted `permanent` writes `npc_traits.gained` (`expires: +40, authored: false`) without flat `p.traits`; explicit `permanent: true` sets `expires: -1`. |
| `RC6-04-P1-06` | `w13_4a_cast_life_restricts_to_featured_roster` | `50` non-featured cast females + `2` featured females triggers `or_pool_refill_below: 16` and excludes background cast from scenarios. |
| `RC6-04-P1-07` | `w13_4a_event_tu_vi_uses_step_plan` | Large `TuViDelta`/`tu_vi_budget` advances `level`/`stage`/`level_peak`/`tree_points` and clamps at bottleneck with `at_bottleneck == true`. |
| `RC6-04-P1-08` | `w13_4a_plan_herb_grants_aged_breakthrough_herb` | Granted main/elemental herb has `age >= min_age + 1` (or required potency `<= 500.0`) and satisfies `missing_breakthrough_herb`. |
| `RC6-04-P1-09` | `w13_4a_raise_hook_queues_when_engine_busy` | `engine.busy = true` enqueues `PRIO_HOOK` `"hook"` entry; clearing `busy` + `drain_queue` delivers it. |
| `RC6-04-P1-10` | `w13_4a_enqueue_story_tie_preserves_kin_pin` | Timed arrival `"kin"` tie persists after `S8b` (`has_pin("kin") == true`, `can_pair_marry == false`). |
| `RC6-04-P1-11` | `w13_4a_scripted_claims_persist_same_season` | Scripted event retains `claims` + `w_npc_arcs.actor_claims["p1"]["ref_id"]` same-season; persisted claim defers `S8_scripted`. |
| `RC6-04-P1-12` | `w13_4a_story_anchor_other_vs_stage_cameo` | `"npc": "other"` `tie_add` targets `srec.scopes["other"]` (even on `mode: "none"` stages), never stage cameo `npc_id`. |
| `RC6-04-P1-13` | `w13_4a_grant_event_item_per_realm_caps_and_herb_element` | At `luyen_khi`: `cong_phap.tier <= 1`, `herb` matches `"hoa"` element, `talisman.qty <= 2`, `treasure` honors allowlist. |
| `RC6-04-P1-14` | `w13_4a_bind_npc_rolls_back_orphan_on_gate_fail` | Post-bind gate failure rolls back spawned `"new"`/`"beast"` NPC (`db.people.len()` & ledger count unchanged, `db.audit().is_ok()`). |
| `RC6-04-P1-15` | `w13_4a_season_match_cache_reads_ref_id` | Persisted `{"owner": "cast_life", "ref_id": "cast_life:sc_1"}` returns `is_persisted_claimed(p2, "cast_life:sc_1") == false` and `"cast_life:sc_2" == true`. |

### 8.4 Lane `4B` (`36` Tests — `tests/wave13_4b_{quests,interaction,agency_evergreen,succession}.rs`)

| ID | Test Function | Key Unconditional Assertion |
|---|---|---|
| `CS-4B-01` | `w13_4b_dialogue_extras_populates_speaker_sect_name` | Both `select_dialogue_line_bilingual` and `select_greeting_line_ex` pass live `sect.name` via `DialogueExtras::speaker_sect_name` so `{sect}` templates render sect name (not blank). |
| `RC6-04-P0-04` | `w13_4b_quest_event_stage_completes_end_to_end` | Real `qt_errand_patrol_duty` reaches stage 1 (`kind == "event"`), `trigger_stage_event` returns `QuestStageEventOutcome` with `pending_event["quest_id"]`, `on_event_resolved` completes quest. |
| `RC6-04-P0-05` | `w13_4b_evergreen_defense_bounty_not_farmable` | Completed `evergreen_beast_tide_defense` is blocked from re-posting via `spent_pairs` while crisis flag remains active. |
| `RC6-04-P0-06` | `w13_4b_npc_to_npc_overdue_loan_preserves_player_attitude` | NPC-to-NPC default leaves lender's player attitude & player flags untouched (enqueues `soft_enmity`); repaying NPC `p4` never clears player `p1`'s `owes_loan`. |
| `RC6-04-P0-07` | `w13_4b_tier2_ambition_selects_cultivate_diligently` | `> 60%` of 200 Tier-2 cultivators pick `cultivate_diligently` and clear `person.agent = None`. |
| `RC6-04-P0-08` | `w13_4b_succession_beast_transfer_keeps_by_place_audit_clean` | Inherited living beast updates `by_place`/`by_province` cleanly (`db.audit().is_ok()`). |
| `RC6-04-P0-09` | `w13_4b_co_reside_syncs_home_id_and_co_residing_with` | `co_reside_dao_lu` moves to `actor.home_id`, syncs `spouse.home_id`, sets `co_residing_with` & `co_residing`; `separate_dao_lu` clears both & detaches `home_id`. |
| `RC6-04-P1-16` | `w13_4b_succession_planted_herbs_both_orders_and_destroyed_year` | Both `settle -> inherit_abode` and `inherit_abode -> settle` preserve grade-2 plot cap, mark overflow `lost = true`, preserve historical `destroyed_year`. |
| `RC6-04-P1-17` | `w13_4b_mission_tick_at_honors_explicit_abs_season` | Distinct explicit `abs_season` calls succeed even with `w_clock = None`; same season refuses. |
| `RC6-04-P1-18` | `w13_4b_quest_formula_a_rewards_and_standing` | `reward_standing >= 0.0`, `reward_stones <= floor(0.20 * B)`, `reward_tu_vi <= 0.50 * tv_b`. |
| `RC6-04-P1-19` | `w13_4b_rare_quest_rewards_all_four_kinds` | Dispatches `quest_boon` (`<= 48.0`), `tree_point` (`<= 3`), `insight` (`has_insight == Some(true)`), `above_cap_item`. |
| `RC6-04-P1-20` | `w13_4b_spent_pairs_and_board_cd_no_global_lockout` | Completing `(tpl_A, fact_1)` on `l1` still allows `tpl_A` on `l2` and `(tpl_A, fact_2)` on `l1`. |
| `RC6-04-P1-21` | `w13_4b_accept_quest_guards_and_ask_work_season_cap` | Rejects dead actor/wrong place/dead target; 4th `ask_work` in one season returns `None` (`offers_per_season = 3`). |
| `RC6-04-P1-22` | `w13_4b_board_quest_pays_from_holding_sect_before_pool` | `Holder::Sect(s1)` pays regular board quest before `Holder::Pool("s1")` (`ledger_gap < 1e-5`). |
| `RC6-04-P1-23` | `w13_4b_timed_verbs_enforce_season_time_used` | 4x `teach` (`0.25`) reaches `1.0`; 5th timed verb (`spar`) refuses `"insufficient_focus_time"`. |
| `RC6-04-P1-24` | `w13_4b_romance_open_sect_leader_and_dual_cult_spouse_gate` | Open-sect elderly player `tong_chu` can romance; married player refused `"already_has_dao_lu"` on non-spouse `dual_cultivation`/`charm`. |
| `RC6-04-P1-25` | `w13_4b_favour_repay_and_cancel_loan_followups` | Repays `pin["favour"] == actor.id`; both repay and deceased write-off cancel `loan_collection` followups. |
| `RC6-04-P1-26` | `w13_4b_permanent_deed_flags_and_clan_invoke_4s` | `threatened_by` persists (`expires = -1`); `clan_invoked` expires at `+4` (not `+8`). |
| `RC6-04-P1-27` | `w13_4b_trait_verb_works_without_global_cache` | `check_trait_side` succeeds via `vdef.source_trait` even without global cache. |
| `RC6-04-P1-28` | `w13_4b_interaction_verb_parity_wager_charm_news_tempt_threaten` | Verifies greedy wager `-3` & `[0.25, 0.75]`, `charm_tier`, `0` att on `news`/`about`, `-18` righteous `tempt` refuse, `"refused"` on `threaten`. |
| `RC6-04-P1-29` | `w13_4b_arc_mortality_talisman_typed_injury_reckless` | `than_hanh` (`+0.25`), typed `injured_seasons = Some(2)` (`-0.15`), `"bloodthirsty"` (`-0.15`). |
| `RC6-04-P1-30` | `w13_4b_agency_skips_hidden_places_and_writes_cooldowns` | Never routes to `hidden`/`!open` places; Top-50/prodigy/player-tie hold floor `<= 1`; writes `agent["goal_cooldowns"]`. |
| `RC6-04-P1-31` | `w13_4b_dynamic_ages_gp_hysteresis_and_demotion_disjunction` | `+12%` hysteresis blocks `1.05x` challenger; `gp_exit_season` blocks early re-entry; `0`-region/`0`-elder GP demotes even with `60` members. |
| `RC6-04-P1-32` | `w13_4b_ruin_status_ruined_and_detached_market_sweep` | Normal ruin -> `"ruined"`, HQ -> `"scarred_landmark"`; detached market sweep routes to active fallback (`ledger_gap < 1e-5`). |
| `RC6-04-P1-33` | `w13_4b_evergreen_prodigy_releases_claims_and_era_cadence` | New wave releases old `CLAIM_OWNER` claims; `crisis_mult` 1.0 -> 2.0 shortens cadence immediately. |
| `RC6-04-P1-34` | `w13_4b_ht_fall_uses_victim_not_winner` | Only duel loser `p2` forms `ht_fall` ruin even if winner `p1` dies later that season. |
| `RC6-04-P1-35` | `w13_4b_succession_protects_equip_slots_as_heirlooms` | `3` items equipped solely in `p.equip_slots` inherit as priority-1 heirlooms (`heirlooms_moved == 3`). |
| `RC6-04-P1-36` | `w13_4b_inherit_abode_verifies_place_owner` | Refuses (`0`) and leaves `l1.qi["abode"]["owner"] == "p99"` untouched when owned by another NPC. |
| `RC6-04-P1-37` | `w13_4b_dialogue_ask_work_enforces_cap_and_sect_source` | Enforces 3-quest cap, sets `source == "sect"` for sect NPC, returns `result_override == "no_work"` when empty. |
| `RC6-04-P1-38` | `w13_4b_avg_world_qi_ratio_reads_typed_density` | Y200 shape (`density: 0.9`, `qi.land_density: 1.8`) yields `~0.50` (not `1.0`). |
| `RC6-04-P1-39` | `w13_4b_dynamic_ages_dedupes_active_crises_by_region` | Single region crisis in both `active_cycles` & `crisis_pressure` counts as `1` (not `2`). |
| `RC6-04-P1-40` | `w13_4b_arc_persists_and_uses_selected_variant_id` | `variant_id = "blood_vendetta_v2"` resolves `extreme_execution` (`0.50`), not `v1`. |
| `RC6-04-P1-41` | `w13_4b_demonic_incursion_label_and_trim_beast_tide_flag` | Logs `"evergreen_demonic_incursion"`; `record_defense_bounty_completed` trims `flag:world|beast_tide_active` expiry. |
| `RC6-04-P1-42` | `w13_4b_trade_curio_natal_confirm_and_prevalidation` | Refuses `"natal_confirm_required"` with `0` mutation; `"confirm:i5"` transfers `i5`. |
| `RC6-04-P1-43` | `w13_4b_arc_engine_honors_storyteller_arc_tempo_mult` | `arc_tempo_mult = 2.5` advances significantly more arcs than `0.5` across 100 seeds. |
| `RC6-04-P1-44` | `w13_4b_arc_engine_loads_y200_active_schema_and_warmup_cap` | Loads/steps Y200 `w_npc_arcs["active"]`, sets `STATE_IN_ARC`, persists to `"active"`, admits `> 1` arc/season below warmup cap. |

---

## 9. Complete Tight-LOC Split Watchlist (`<= 780` Rust Hard Cap)

All Wave 13 lanes MUST split **RED / MUST SPLIT** files into sibling modules within their own disjoint lane directory BEFORE adding fix code, and place all new regression tests in dedicated `w13` test files.

| Priority | Lane | File (Relative to Crate Root) | Current LOC | Headroom | Mandatory Split Plan (`<= 780` LOC) |
|---|---|---|---:|---:|---|
| **MUST SPLIT** | `3B` | `sim-world/tests/world_sects_ties.rs` | 779 | 1 | Freeze size; put all new `3B` tests in **`tests/world_sects_ties_w13.rs`**. |
| **MUST SPLIT** | `3A` | `sim-world/src/economy/world_money.rs` | 776 | 4 | Extract stipend/desertion helpers to **`src/economy/world_money_stipends.rs`**. |
| **MUST SPLIT** | `3A` | `sim-world/src/auctions/bidding.rs` | 774 | 6 | Extract WTP appraisal/finalist selection (`RC6-03-P0-02`) to **`src/auctions/bidding_wtp.rs`**. |
| **MUST SPLIT** | `3B` | `sim-world/src/rating_bg_compile/service.rs` | 768 | 12 | Extract `build_ephemeral_key*` (~230 LOC) to **`src/rating_bg_compile/ephemeral_key.rs`**. |
| **MUST SPLIT** | `3B` | `sim-world/src/build_gen/generator.rs` | 768 | 12 | Add **`src/build_gen/alloc_profile.rs`** (`P0-06`) & extract `sync_natal_pause*` to **`src/build_gen/natal_pause.rs`** (`P1-38`). |
| **MUST SPLIT** | `4A` | `sim-story/src/cast_life/marriages.rs` | 768 | 12 | Extract `can_pair_marry*`/celibacy/kin/past-tie helpers to **`src/cast_life/marriages_rules.rs`**. |
| **MUST SPLIT** | `3A` | `sim-world/src/provinces/provinces_season.rs` | 764 | 16 | Extract GP herb/flow forwarding & building projection to **`src/provinces/provinces_season_steps.rs`**. |
| **MUST SPLIT** | `4A` | `sim-story/src/events/engine.rs` | 762 | 18 | Extract `drain_queue`/`"hook"` dispatch to **`src/events/engine_queue.rs`**. |
| **MUST SPLIT** | `4B` | `sim-story/src/succession.rs` | 761 | 19 | Split into **`src/succession/{mod,estate,abode}.rs`** preserving `succession::*` exports. |
| **MUST SPLIT** | `4A` | `sim-story/src/events/resolver.rs` | 759 | 21 | Extract `evaluate_check` to **`src/events/resolver_checks.rs`**; put `apply_tu_vi_delta` in `effects_world.rs`. |
| **MUST SPLIT** | `3A` | `sim-world/src/provinces/great_projects.rs` | 757 | 23 | Extract `paying_sect`/`plan_sect_allocation` to **`src/provinces/great_projects_plan.rs`**. |
| **MUST SPLIT** | `3B` | `sim-world/src/ties/tie_tick.rs` | 750 | 30 | Extract betrayal/repay handlers to **`src/ties/tie_tick_ops.rs`**. |
| **MUST SPLIT** | `4B` | `sim-story/src/agency/dynamic_ages.rs` | 738 | 42 | Move GP ranking hysteresis & demotion evaluation into **`src/agency/dynamic_ages_gp.rs`**. |
| **MUST SPLIT** | `3B` | `sim-world/src/sects/economy.rs` | 734 | 46 | Put `treasury_stock_for` (`P1-24`) in **`src/sects/economy_treasury.rs`**. |
| **MUST SPLIT** | `4B` | `sim-story/src/interaction/verb_loans.rs` | 734 | 46 | Extract `teachable_manuals`/Formula B gift helpers to **`src/interaction/verb_manuals.rs`**. |
| **MUST SPLIT** | `4B` | `sim-story/src/quests/service.rs` | 727 | 53 | Move `ask_work`/`offers_per_season` & offer helpers to **`src/quests/service_offers.rs`** (or `service_deadlines.rs`). |
| **MUST SPLIT** | `3B` | `sim-world/src/sects/members.rs` | 726 | 54 | Move shop/manual/errand guards to **`src/sects/members_ops.rs`**. |
| **MUST SPLIT** | `3A` | `sim-world/src/economy/world_money_late.rs` | 723 | 57 | Move `run_treasury_rule` + `settle_death` to **`src/economy/world_money_treasury.rs`**. |
| **MUST SPLIT** | `4B` | `sim-story/src/quests/stages.rs` | 721 | 59 | Extract `trigger_stage_event`/`on_event_resolved*` (`P0-04`) to **`src/quests/stage_events.rs`**. |
| **MUST SPLIT** | `4B` | `sim-story/src/quests/generator.rs` | 700 | 80 | Extract Formula A rewards & rare-reward payload conversion to **`src/quests/rewards.rs`**. |
| **MUST SPLIT** | `3B` | `sim-world/src/sects/works.rs` | 510 | 270 | Full `sect_works.gd` port (`P0-04`+`P1-19`) will exceed 780 -> extract valuation/scoring to **`src/sects/works_eval.rs`**. |
| **WATCH** | `3A` | `sim-world/src/economy/world_economy.rs` | 634 | 146 | Likely > 740 after `P1-03`/`04`/`05` -> extract Formula L1 `p_loc`/pool compose to **`src/economy/world_economy_local.rs`**. |
| **WATCH** | `3B` | `sim-world/src/sects/succession.rs` | 655 | 125 | Likely > 750 after `P1-15..18` -> extract `hereditary_clan`/Rule 28 to **`src/sects/succession_trial.rs`**. |
| **WATCH** | `4A` | `sim-story/src/{story_facts.rs, cast_life/scenario_match.rs, events/pulse.rs, events/effects_apply.rs}` | 680–721 | 59–100 | Split to `story_facts_clock.rs` / `scenario_match_cache.rs` / `pulse_hooks.rs` / `effects_world.rs` if `> 750`. |
| **WATCH** | `4B` | `sim-story/src/{interaction/verb_effects.rs, agency/arcs.rs, agency/mod.rs}` + `tests/wave8_f5_story_parity.rs` | 661–697 | 83–119 | Extract `verb_prevalidate.rs` & `arcs_store.rs`; place all new `4B` tests in **`tests/wave13_4b_{quests,interaction,agency_evergreen,succession}.rs`**. |
