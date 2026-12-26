# Wave 14 Consolidation & Interrogation Blueprint — Meta-Lane M2 (`sim-world` & `sim-story`)

- **Author:** `r7c-m2-world-story` (Round 7 Consolidation & Interrogation Meta-Lane M2)
- **Owned Crates:** `v2/crates/sim-world/**` (`123` `.rs` files), `v2/crates/sim-story/**` (`100` `.rs` files)
- **Primary R7 Inputs (Read in Full):** `R7_N07.md`, `R7_H07.md`, `R7_N08.md`, `R7_H08.md`, `R7_N09.md`, `R7_H09.md`, `R7_N10.md`, `R7_H10.md` (`188` raw findings)
- **Cross-Cutting R7 Inputs Scanned & Adjudicated:** `R7_C02.md`, `R7_C03.md`, `R7_C04.md`, `R7_C11.md`, `R7_C13.md`, `R7_N04.md`, `R7_H06.md`, `R7_H11.md`, `R7_H12.md`, `R7_H13.md`, `R7_N12.md`, `R7_H20.md` (`30` M2-intersecting raw findings)
- **Oracles & Baselines:** Live `v2/` working tree vs v1 oracle (`C:\Users\xphuo\IdeaProjects\my-game-oracle`) and git baseline `HEAD 7e97463e8` (Wave 8)
- **Contract Lock Status:** **100% LOCKED** on Swarm board (`#192` M3, `#193` M4, `#194` M1, `#195` M2, `#196` M3 Full ACK, `#197` M2 ACK `IC-W14-M1-03`/`05`, `#198` M1 Full ACK)

---

## 1. Exact Conservation Accounting & Regression Breakdown

### 1.1 Exact Conservation Equation

$$\text{RAW\_INPUT}\ (218) = \text{VERIFIED\_IN\_LANE}\ (167) + \text{HANDED\_OUT}\ (11) + \text{DEFERRED}\ (0) + \text{FALSE\_POSITIVES}\ (3) + \text{DUPLICATES\_MERGED}\ (37)$$

| Input Source | Raw Input | Verified in M2 | Handed Out | Deferred | False Positives | Duplicates Merged | Sum Check |
|---|---:|---:|---:|---:|---:|---:|---:|
| `R7_N07.md` (`3A`, Neon) | 14 | 13 | 0 | 0 | 0 | 1 (`N07-P2-01 -> RC3A-P1-06`) | 14 |
| `R7_H07.md` (`3A`, Helium) | 18 | 10 | 0 | 0 | 1 (`H07-F18`) | 7 (`F01,F03,F05,F06,F07,F14,F16`) | 18 |
| `R7_N08.md` (`3B`, Neon) | 31 | 29 | 0 | 0 | 1 (`N08-16`) | 1 (`N08-31`) | 31 |
| `R7_H08.md` (`3B`, Helium) | 13 | 7 | 0 | 0 | 0 | 6 (`H08-01,02,05,09,11,12`) | 13 |
| `R7_N09.md` (`4A`, Neon) | 26 | 24 | 0 | 0 | 0 | 2 (`N09-P2-03,P3-03`) | 26 |
| `R7_H09.md` (`4A`, Helium) | 26 | 19 | 0 | 0 | 0 | 7 (`P1-1,2,3; P2-6,10; P3-7,9`) | 26 |
| `R7_N10.md` (`4B`, Neon) | 26 | 23 | 0 | 0 | 0 | 3 (`P2-10,P3-01,P3-03`) | 26 |
| `R7_H10.md` (`4B`, Helium) | 34 | 31 | 0 | 0 | 1 (`H10-P3-04`) | 2 (`P1-02,P2-18`) | 34 |
| **Primary Subtotal (8 reports)** | **188** | **156** | **0** | **0** | **3** | **29** | **188** |
| Cross-Cutting M2-Intersecting (`C02,C03,C04,C11,C13,N04,H06,H11,H12,H13,N12,H20`) | 30 | 11 | 11 | 0 | 0 | 8 | 30 |
| **M2 Grand Total** | **218** | **167** | **11** | **0** | **3** | **37** | **218** |

> Note on `R7-H09-P3-8`: originated in `R7_H09` (Slice 09) but its root cause is `sim-world/src/tick_ctx.rs:185` (`<=` vs `<`), so it is verified in M2 sub-lane `3B` (`RC3B-P3-13`, keeping `4A` + `3B` total exact).

### 1.2 Verified Root Causes — `[REGRESSION]` vs `[PRE-EXISTING]` Split

#### By Severity

| Severity | Verified Total | `[REGRESSION]` (post-`7e97463e8`) | `[PRE-EXISTING]` (at/before `7e97463e8`) | Mandatory Regression Tests |
|---|---:|---:|---:|---:|
| **P0** (Hard Invariant / Showstopper) | **5** | **5** | **0** | **5 / 5** |
| **P1** (High Parity / Economy / Lockout) | **51** | **37** | **14** | **51 / 51** |
| **P2** (Moderate Parity / Edge Cases) | **71** | **44** | **27** | Recommended |
| **P3** (Low / Defensive / Polish) | **40** | **22** | **18** | Optional |
| **M2 Grand Total** | **167** | **108** | **59** | **56 mandatory (all P0+P1)** |

#### By Wave 14 Sub-Lane

| Sub-Lane | Scope | P0 | P1 | P2 | P3 | Total | `[REGRESSION]` | `[PRE-EXISTING]` | Recommended Model |
|---|---|---:|---:|---:|---:|---:|---:|---:|---|
| **`3A`** | `sim-world` Economy, Auctions, Provinces, Bilingual | 2 | 9 | 11 | 4 | **26** | 21 | 5 | `gemini-4-neon-xhigh` (LT ledger, Formula F/G/F7, `upkeep_works` wiring) |
| **`3B`** | `sim-world` Sects, Ties, Demographics, Pruning, BuildGen, Ratings, `tick_ctx` | 0 | 14 | 14 | 13 | **41** | 16 | 25 | `gemini-4-neon-xhigh` (ADR-0002/0017, `RatingBatchState`, `ties_pin`, GC) |
| **`4A`** | `sim-story` Events, Scripted, Cast-Life, `data_cache`, `story_facts`, `lib` | 1 | 12 | 17 | 12 | **42** | 35 | 7 | `gemini-4-neon-xhigh` (dead-NPC LT conservation, event pacing/queue, `natal_sync`) |
| **`4B`** | `sim-story` Quests, Interaction, Agency, Evergreen, Succession | 2 | 16 | 29 | 11 | **58** | 36 | 22 | `gemini-4-neon-xhigh` (quest turn-in P0, `ActorClaims` hydration, `ht_fall` LT conservation) |
| **Total** | **`sim-world` + `sim-story`** | **5** | **51** | **71** | **40** | **167** | **108** | **59** | All 4 invariant-critical Rust lanes on `gemini-4-neon-xhigh` |

> **Severity Escalations / Downgrades from Interrogation:**
> - **Upgraded `P2 -> P0`:** `R7-H07-F08` -> `RC3A-P0-02` (`sweep_dead_npc_lots` calls `release_fee`/`refund_person_deposit_scoped` onto `Holder::Npc(dead_pid)`, directly breaching `dead_non_player_lt_nz == 0` and blocking `remove_person`).
> - **Upgraded `P2 -> P1`:** `R7-N08-14` -> `RC3B-P1-14` (`meta_from_building_def` sets `value_per_member = 0.0`, disabling all 7 sect hall kinds on every live tick); `R7-N08-24` + `R7_C11-P2-10`/`H20-02`/`H11-P1-07` -> `RC3B-P1-13` (Pavilion pricing & catalog SSOT); `R7-N09-P2-03` + `R7-H09-P1-4` -> `RC4A-P1-12` (`245+` live authored effects mutating cameo NPC instead of story anchor); `R7-N10-P2-10` + `R7-H10-P1-06` -> `RC4B-P1-14` (live succession herb transfer without abode); `R7-N07-P2-01` + `R7-H07-F04` -> `RC3A-P1-06` (systematically depresses all NPC upgrade auction bids by `16.7%`).
> - **Downgraded `P1 -> P2`:** `R7-N08-09` + `R7-H08-12` -> `RC3B-P2-01` (verified `sim-rules/src/items/slots.rs:469` caps only `EXTRA` slots on `single_artifact`, narrowing the bug to duplicate base-slot overflow / stale `equip_slots` metadata).

### 1.3 Rejected False Positives (`3` Total, With Code & Oracle Proof)

| Raw ID | Claimed Defect | Rejection Verdict & Code/Oracle Proof |
|---|---|---|
| `R7-H07-F18` | `world_money_stipends.rs:88-95` books `h_amt` in `gross_income` while minting full `out` on unassigned-region mines | **`[FP / ORACLE-MATCH]`** — Verified verbatim match with v1 oracle `my-game-oracle/src/gameplay/economy/world_money.gd:1329-1334` (`(holder_v as Dictionary)["gross_income"] += h_amt`). Altering it breaks strict v1 parity. |
| `R7-N08-16` | `sects/succession_trial.rs:175-182` compares `kin.1 + hereditary_kin_bonus >= oth.1` without comparing `root_ok` against `best_other` | **`[FP / ORACLE-MATCH]`** — Verified verbatim match with v1 oracle `my-game-oracle/src/gameplay/world/inheritance.gd:193-216` (`kin_eff_realm >= other_realm`, independently confirmed clean by `R7_H08`). |
| `R7-H10-P3-04` | `quests/service_deadlines.rs:128` sets overdue quest status to `"expired"` instead of v1 `"lapsed"` | **`[FP / INTENTIONAL-V2-TOKEN]`** — All 5 quest modules (`service.rs`, `service_deadlines.rs`, `service_offers.rs`, `stages.rs`, `stage_events.rs`), `sim-session/src/views/story.rs`, and web UI/tests standardize on `"expired"` (`0` quest-status readers for `"lapsed"` in `v2/`). |

### 1.4 Cross-Model Duplicates Merged (`37` Total)

| Merged Raw ID(s) | Canonical M2 RC | Overlap Summary |
|---|---|---|
| `R7-H07-F03` | `RC3A-P1-02` (`R7-N07-P1-02`) | `pay_project_upkeep` omits typed `r.owner_player_id` |
| `R7-H07-F05` | `RC3A-P1-03` (`R7-N07-P1-03`) | `claim_abode` removes `claim_season` |
| `R7-H07-F01` | `RC3A-P1-04` (`R7-N07-P1-04`) | Double-counted `p_sell` in crafted goods stock |
| `R7_H20-06` | `RC3A-P1-05` (`R7-N07-P1-05`) | Barter SSOT (`barter_partner_attitude` export for `5C`) |
| `R7-N07-P2-01` | `RC3A-P1-06` (`R7-H07-F04`) | Auction WTP `(1 + eval_half)`, `npc_traits`, Phù Bảo usability |
| `R7-H07-F06`, `R7-H07-F07` | `RC3A-P2-01` (`R7-N07-P2-02`) | Crafted flow `0.25 * cap_orig` floor & `tariff_in` wipe |
| `R7-H07-F16` | `RC3A-P2-03` (`R7-N07-P2-04`) | Legacy non-escrow deposit refunded before Step-3 rollback |
| `R7-H07-F14` | `RC3A-P2-04` (`R7-N07-P2-05`) | `"permanent_pill"` typo vs `"max_uses_pill"` |
| `R7-N08-31` | `RC3B-P1-01` (`R7-N08-01`) | Regression-cementing test assertions (`w13_tdp`, `w13_sects`, `w12`, `w13_tdp_b` updated across `RC3B-P1-01/08/11`) |
| `R7_C03-P3-1` | `RC3B-P1-04` (`R7-N08-04`) | `start_ratings_batch` live commit-time `sig` bypass |
| `R7-H08-01` | `RC3B-P1-10` (`R7-N08-11`) | `is_protected_history_event_for_people` widens dead-person blockers |
| `R7-H08-05` | `RC3B-P1-11` (`R7-N08-12`) | `is_common_protected_item` protects closed-quest items forever |
| `R7_C11-P2-10`, `R7_H20-02`, `R7_H11-P1-07` | `RC3B-P1-13` (`R7-N08-24`) | Unified `pavilion_manual_terms` SSOT across `sim-world`/`sim-session`/UI |
| `R7-H08-12` | `RC3B-P2-01` (`R7-N08-09`) | `sync_natal_pause_cached` base-slot short-circuit |
| `R7-H08-02`, `R7-H08-11` | `RC3B-P2-02` (`R7-N08-13`) | `ephemeral_key` omits `art_guards`/`plain_order` & beast `alive` |
| `R7-H08-09` | `RC3B-P2-08` (`R7-N08-21`) | `is_duelist_watched` ignores map-format `watchlist_npcs` |
| `R7-H09-P1-1` | `RC4A-P1-04` (`R7-N09-P1-04`) | `market_shock` without `"sect"` shocks all markets worldwide |
| `R7-H09-P1-3` | `RC4A-P1-06` (`R7-N09-P1-06`) | `tick_s8_event_engine` deletes non-player queue items without draining |
| `R7-H09-P2-10` | `RC4A-P1-07` (`R7-N09-P1-07`) | Follow-up dequeue skips `bind_npc_tracked` & drops `story_instance_id` |
| `R7-H09-P1-2`, `R7-H09-P2-6` | `RC4A-P1-11` (`R7-N09-P1-11`) | Blocked `royal_marriage` drops pact fallback, leaks `clear_world_flags`, `ties_add` `dao_lu` |
| `R7-N09-P2-03` | `RC4A-P1-12` (`R7-H09-P1-4`) | `"other"` vs `"npc"` story-anchor mismatch (`relationship`, `npc_dao_awaken`, `set_npc_flag`, `kill_npc`) |
| `R7-H09-P3-7` | `RC4A-P2-06` (`R7-N09-P2-07`) | `scenario_match` `same_region` missing `place_id` fallback |
| `R7-N09-P3-03` | `RC4A-P2-14` (`R7-H09-P2-7`) | `scripted/actors.rs` sequential fallback collision + stale `truce` on `"pact"` |
| `R7-H09-P3-9` | `RC4A-P3-03` (`R7-N09-P3-04`) | `abs_season_of_db` relative season + `sect_loyalty` fallback |
| `R7-H10-P2-18` | `RC4B-P1-02` (`R7-N10-P1-02`) | `generate_offer` `filter(false, false)` drops `board_ok` |
| `R7-H10-P1-02` | `RC4B-P1-04` (`R7-N10-P1-04`) | Orphaned quest never triggered & `if_target_lost` unimplemented |
| `R7_C03-P1-1` | `RC4B-P1-05` (`R7-N10-P1-05`) | `ActorClaims` lost on load/rollback/Y200 import |
| `R7_N04-07` | `RC4B-P1-08` (`R7-N10-P1-08`) | `{sect}` raw key leak (`4B` caller half; `2A` helper half in M1) |
| `R7_C11-P2-12` | `RC4B-P1-13` (`R7-H10-P1-05`) | Great Sect Tournament player challenge & rewards |
| `R7-N10-P2-10` | `RC4B-P1-14` (`R7-H10-P1-06`) | `settle_heir_estate` vs `inherit_abode` ownership desync |
| `R7-N10-P3-01` | `RC4B-P2-13` (`R7-H10-P2-03`) | `grant_insight` at Hóa Thần + `grant_above_cap_item` legendary gate |
| `R7-N10-P3-03` | `RC4B-P2-26` (`R7-H10-P2-16`) | Live milestone cadence ignores exported low-diversity helpers |

### 1.5 Handed Out to Peer Meta-Lanes (`11` Total, All Accepted on Board)

| Raw ID | Receiving Lane | Locked Contract | Reason Not in M2 |
|---|---|---|---|
| `R7_H06-OPEN` | M1 (`1B` `sim-state`) | `IC-W14-M2-07` (`#198`) | `import_auctions` NPC escrow hold seeding lives in `sim-state/src/import_tables.rs:467` |
| `R7_H13-02` | M3 (`5C` `sim-session`) | `IC-W14-M2-03` (`#196`) | `resolve_barter_partner_attitude` lives in `views/craft_abode_extra.rs:151`; consumes `3A::barter_partner_attitude` |
| `R7_C13-P2-2` | M3 (`5C` `sim-session`) | `IC-W14-M2-02` (`#196`) | `s.works_due` scalar matches v1 oracle; `views/world.rs:224` must read `prov.buildings` |
| `R7_H11-P1-05` | M3 (`5A` `sim-session`) | `#192`/`#196` | `diplomacy_cmd`/`lever_cmd` in `sim-session/src/actions/sects*.rs` diverge from `sim-world` |
| `R7_C03-P2-3` | M3 (`5B` `sim-session`) | `IC-W14-M2-06` (`#196`) | `S9_traits` (`run_s9_traits`) lives in `ticker/gd_bridge.rs:320`; expires `nt.gained`/`nt.coping` |
| `R7_C03-P1-3` | M3 (`5B` `sim-session`) | `IC-W14-M2-06` (`#196`) | `op_trigger_arc` `lead_b = ""` in `god_mode/ops_world.rs`; restores `4B`'s `forced_arc_family` |
| `R7_N12-P1-07` | M3 (`5B` `sim-session`) | `IC-W14-M2-06` (`#196`) | Duplicate of `R7_C03-P1-3` in `ops_world.rs` / `helpers_cycles.rs` |
| `R7_C03-P2-1` | M3 (`5B` `sim-session`) | `IC-W14-M2-05` (`#196`) | `ticker/mod.rs:617` duplicates `arc_tempo_mult`; `4B` `arcs.rs` is sole owner |
| `R7_N12-P1-01` | M3 (`5B` `sim-session`) | `IC-W14-M2-05` (`#196`) | Duplicate of `R7_C03-P2-1` in `ticker/mod.rs:617` |
| `R7_C04-P2-05` | M3 (`5A`) + M4 (`8A-8C`) | `IC-W14-M4-04` (`#196`) | Wire error formatting & localization owned by `5A` + web `formatCommandError` |
| `R7_N12-P0-01` | M3 (`5B` `sim-session`) | `#192`/`#196` | `soak_runner_metrics.rs:139` reads `w_npc_arcs["active"]` instead of closed `arcs` |

---

## 2. Systemic Root-Cause Themes Across M2 (`sim-world` & `sim-story`)

1. **Duplicate Parallel Implementations Bypassing Fixed SSOT Modules:** Wave 13 fixed or wrote canonical implementations in one module while live callers continued invoking an older copy (`world_money_late::run_works_upkeep` bypassing `sects::works::upkeep_works`; `start_ratings_batch` bypassing `start_ratings_batch_with_db`; `events/gates.rs` writing `flag:*|ev_*` instead of `event_store.meta["pacing"]`; `views/craft_abode_extra.rs` reinventing barter attitude; `actions/sects.rs` duplicating `place_accepts_sect_join`; `sects_shop.rs` duplicating Pavilion pricing). **Wave 14 mandate:** delete/delegate duplicate logic to ONE exported SSOT helper per invariant.
2. **Dead-NPC Ledger Conservation & Escrow Leakage (`dead_non_player_lt_nz == 0`):** Every transfer/refund/release path targeting a `PersonId` MUST verify `p.alive` or immediately settle through `economy::settle_death` (`auctions/pool.rs:537` `release_fee`/`refund_person_deposit_scoped`, `events/effects_world.rs:412` `"other_purse"`/`"victim"`, `events/mercy_perk.rs:103`, `demographics/mod.rs:277` + `dynamic_ages_telemetry.rs:423` unused `_ht_heirless_estate`).
3. **Dual-State Ephemeral vs Persisted Drift (`ActorClaims`, `RatingBgService`, `prov.buildings`, `reg.production_value`):** In-memory runtime caches (`ActorClaims`, `RatingBgService`) and cached projections (`reg.production_value`, `qi.layer2`, `site.works_prod`, `abode_works`) were mutated in one half without synchronizing or hydrating from the persisted `WorldDb`/`SessionState` source of truth across save/load/rollback.
4. **Typed Struct Field vs Legacy `extras` Lookups:** Several Wave 13 helpers queried `rec.extras.get(...)` for fields that Serde deserializes onto typed struct fields (`GreatProjectRecord::owner_player_id`, `RegionRecord::halls`, `PersonRecord::npc_traits`, `ItemRecord::rarity` vs `tier`/`grade`, `EventRecord` `story_anchor_id` vs `npc_id`).
5. **Wave 13 Partial-Rewrite Regressions & Bug-Cementing Tests:** Several Wave 13 fixes introduced local guard ordering bugs or stripped fields consumed by sibling ticks (`cave_abode.rs:443` stripping `claim_season` + `world_econ_w13.rs:363` asserting its absence; `ties_pin.rs:148` moving `ket_nghia` inside `if !allow_taboo` + `world_sects_ties_w13_tdp.rs:351` asserting it; `quests/stages.rs:525` returning `quest_already_complete` before `stage_not_deliver`; `events/pulse.rs:724` deleting NPC queue entries without draining them).

---

## 3. Locked Cross-Crate & Intra-M2 Contracts (`IC-W14-*`)

| Contract ID | Board Seqs | Producer (M2 Sub-Lane) | Consumer(s) | Exact Locked Signature / Invariant |
|---|---|---|---|---|
| **`IC-W14-M1-03`** / **`IC-W14-M3-03`** | `#192`, `#194`, `#195`, `#196`, `#197`, `#198` | `3B` (`rating_bg_compile/service.rs`, `tick_ctx.rs`) + `4B` (`agency/arcs_store.rs`) + `4A` (`events/validator.rs`) | `5A`/`5B` (`host.rs`, `god_mode/mod.rs`, `ticker/mod.rs`), `1B` (`save_sparse.rs`) | `RatingBgService::{export_pending_batch(&self) -> sim_state::RatingBatchState, restore_pending_batch(&mut self, batch: &sim_state::RatingBatchState)}` (`0` TTD2 bump); `sim_story::agency::hydrate_claims_from_db(db, &mut claims, abs_season)` reading `w_npc_arcs["actor_claims"]`, active arc leads, and `agent["milestone"]`; `ActorClaims::cleanup_stale` uses `< current_season` + `upsert_from_db`. |
| **`IC-W14-M2-01`** | `#195`, `#196` | `4B` (`quests/{stages,service_deadlines,stage_events}.rs`) | `5A` (`actions/story_ops.rs`) | `submit_deliver` checks `stage_kind_at(&rec, cur) != "deliver"` BEFORE `cur >= total` (returning `"stage_not_deliver"` when `cur >= total`); `abandon_quest` accepts `"offered"` (-> `"declined"` + 8s CD); `trigger_stage_event` refuses `"event_waiting"` when `has_pending_event_in_world(db)`. |
| **`IC-W14-M2-02`** | `#195`, `#196` | `3A` (`economy/world_money.rs`, `provinces/great_projects_tick.rs`) + `3B` (`sects/{works,works_eval}.rs`) | `5C` (`views/world.rs`, `views/fight_compile_sheet.rs`) | `world_money.rs:222` delegates sect upkeep to `sects::works::upkeep_works` (fixed `continent_id` GP sort) + `great_projects_sim::pay_player_own_ground_upkeep`; `works_eval.rs:703` initializes empty `prov.buildings` as `Value::Object`; `s.works_due` stays scalar float; `5C` builds `SectView.works` from `prov.buildings` by entry `.kind`. |
| **`IC-W14-M2-03`** | `#195`, `#196` | `3A` (`economy/barter.rs`) | `5C` (`views/craft_abode_extra.rs`), `8C` (`barter`) | `pub fn barter_partner_attitude(npc: &PersonRecord) -> i64` reading `npc.attitude` (`i64`/`f64`) directly per oracle `market_barter.gd:37,129` & `query_market.gd:1752`. |
| **`IC-W14-M2-04`** | `#195`, `#196` | `3B` (`sects/{members,members_ops,mod}.rs`) | `5A` (`actions/{sects,sects_shop,world_misc_sect}.rs`), `5C` (`views/world.rs`), `8C` (`SectTreasuryShop.tsx`) | `pub fn is_at_sect_seat_or_hall(db, sect_id, loc) -> bool`; `pub fn pavilion_manual_terms(gd, sect_key, manual_id) -> Option<PavilionManualTerms>` (catalog-validated `req_rank`, `req_standing`, `contrib_cost = entry.contribution.unwrap_or_else(|| tier_floor.max(round(val * 0.4)))`). |
| **`IC-W14-M2-05`** | `#195`, `#196` | `3B` (`demographics/mod.rs`) + `4B` (`agency/{arcs,dynamic_ages_telemetry}.rs`) | `5B` (`ticker/mod.rs`), `5A` (`turn_cult_death.rs`) | `4B` (`arcs.rs`) is sole owner of `arc_tempo_mult`; `3B` restores `defer_ht_estate = !is_beast && realm >= 4 && cause != "old_age"`; `4B` diverts `_ht_heirless_estate` into `ht_fall` ruins AND re-settles unused deferred estates via `economy::settle_death(..., false)` at end of `S10b`. |
| **`IC-W14-M2-06`** | `#192`, `#195`, `#196`, `#198` | `3A` (`provinces/{great_projects,cave_abode}.rs`, `economy/world_economy.rs`, `auctions/clearing.rs`) + `4B` (`interaction/service.rs`, `agency/{travel,mod}.rs`, `evergreen/mod.rs`, `succession/estate.rs`) | `5A`/`5B`/`5C`, `1B` (`import_tables.rs`) | `3A` exports `is_gp_complete_active`, `check_gp_access`, `compute_gp_use_fee`, `attach_region_to_market`, `invalidate_market_links_cache`; `leave_abode` clears `abode_works`/`abode_work_levels` + migrates `formations` -> `arrays_left`; `clearing.rs` records `total_hammer`/`settled_season`; `4B` exports `resolve_player_tournament_challenge`, adds imported traveler fallback, fixes `separate_dao_lu`/`co_reside_dao_lu` & `settle_heir_estate` abode-owner check. |
| **`IC-W14-M2-07`** | `#195`, `#198` | `1A` (`defs_story.rs`), `1B` (`import_tables.rs`), `2A` (`bilingual.rs`) ↔ `4A` (`scenario_match.rs`, `events/gates.rs`), `4B` (`dialogue_voice.rs`), `3A` (`auctions/pool.rs`) | Cross-M1/M2 | `2A` stops falling back to raw `speaker_sect` into `{sect}` & `4B` stops passing raw `"s<N>"`; `1A` adds `CastLifeScenarioDef.once_per_pair: bool` consumed by `4A`; `1B` seeds NPC auction escrow holds alongside `3A`'s P0 `sweep_dead_npc_lots` fix; `4A` aligns event pacing to `meta["pacing"]`. |

---

## 4. Strictly Disjoint Wave 14 File Partitioning (`0` Overlap) & Hygiene Budgets

- **Complete M2 file count:** `123` files in `sim-world` + `100` files in `sim-story` = `223` existing `.rs` files (`+ 4` new Wave 14 regression test files = `227` total).
- **Read-only / Unedited `sim-world` files (0 edits needed):** `v2/crates/sim-world/src/lib.rs`, `v2/crates/sim-world/src/builder/mod.rs`, `v2/crates/sim-world/src/memories/mod.rs` (`3` files).
- **Stage Execution Order:**
  - `3A` and `3B` are **100% file-disjoint** and can execute in parallel after `1A`/`1B` (note: `3A` calls `3B`'s existing `sects::works::upkeep_works` signature — zero signature change needed on `upkeep_works`!).
  - `4A` and `4B` are **100% file-disjoint** and can execute in parallel once `1A`/`1B`/`2A` and `3A`/`3B` helper exports (`is_gp_complete_active`, `ActorClaims::upsert_from_db`, `CastLifeScenarioDef.once_per_pair`) land (Stage S1).
- **LOC Budget Pre-Split Advisories (`<= 780` LOC hard gate, `0` CR, `0` `#[allow]`):**
  - `3A`: `provinces_season.rs` (`739`), `goods.rs` (`731`), `bidding.rs` (`712`), `world_economy_flows.rs` (`711`), `great_projects_tick.rs` (`709`), `config.rs` (`708`), `world_economy_local.rs` (`704`) — pre-split if an edit pushes any file `> 750` LOC.
  - `3B`: `tests/world_sects_ties.rs` (`779`), `sects/economy.rs` (`769`), `tests/world_sects_ties_w13_tdp_b.rs` (`759`), `sects/wars.rs` (`752`), `sects/works_eval.rs` (`749`), `tests/world_sects_ties_w13_tdp.rs` (`748`) — put new W14 tests in `tests/world_sects_ties_w14.rs` and pre-split `works_eval.rs` if needed.
  - `4A`: `events/effects_items.rs` (`756`), `cast_life/scenario_match.rs` (`751`), `events/resolver.rs` (`736`), `events/pulse.rs` (`735`), `story_facts.rs` (`735`), `events/effects_apply.rs` (`733`), `cast_life/arrivals.rs` (`714`) — put new W14 tests in `tests/wave14_4a_*.rs` and split `effects_items.rs`/`effects_apply.rs` if approaching `760` LOC.
  - `4B`: `quests/generator.rs` (`755`), `agency/mod.rs` (`725`), `agency/arcs.rs` (`701`), `quests/stages.rs` (`691`), `evergreen/state.rs` (`678`), `agency/dynamic_ages_ruins.rs` (`671`), `interaction/service.rs` (`660`), `evergreen/mod.rs` (`654`) — put new W14 tests in `tests/wave14_4b_*.rs` and pre-split `quests/generator.rs` / `evergreen/mod.rs` / `agency/mod.rs` if approaching `760` LOC.

### Exact Disjoint File Lists

- **Sub-Lane `3A` (`58` existing + `1` new = `59` files):**
  - `v2/crates/sim-world/src/economy/{barter,config,config_defaults,goods,goods_helpers,market_eval,market_ops,market_ops_quote,market_ops_telemetry,market_ops_tests,mod,outbound,pavilion,pavilion_curate,pavilion_curate_gen,world_economy,world_economy_cal,world_economy_flows,world_economy_local,world_money,world_money_late,world_money_shares,world_money_stipends,world_money_treasury}.rs` (`24`)
  - `v2/crates/sim-world/src/auctions/{bidding,bidding_lots,bidding_wtp,clearing,clearing_deliver,clearing_settle,house_lots,mod,pool,pool_refund}.rs` (`10`)
  - `v2/crates/sim-world/src/provinces/{buildings,cave_abode,cave_abode_npc,great_projects,great_projects_ops,great_projects_plan,great_projects_sim,great_projects_tests,great_projects_tick,map_change,map_production,map_production_local,mod,provinces_events,provinces_season,provinces_season_steps,provinces_topo}.rs` (`17`)
  - `v2/crates/sim-world/src/bilingual.rs` (`1`)
  - `v2/crates/sim-world/tests/{common/econ_prune,world_econ_auction_gp,world_econ_prune,world_econ_w13,world_econ_w13_extra,world_econ_w13_part2}.rs` (`6`) + NEW `v2/crates/sim-world/tests/world_econ_w14.rs` (`1`)
- **Sub-Lane `3B` (`62` existing + `1` new = `63` files):**
  - `v2/crates/sim-world/src/sects/{economy,economy_treasury,economy_treasury_cfg,members,members_ops,mod,politics,politics_relations,politics_war_ai,succession,succession_cfg,succession_trial,wars,wars_diplomacy,wars_log,wars_resolve,wars_state,works,works_eval}.rs` (`19`)
  - `v2/crates/sim-world/src/ties/{families,mod,tie_inherit,tie_parse,tie_tick,tie_tick_ops,ties_cfg,ties_ops,ties_ops_debt_feud,ties_pin}.rs` (`10`)
  - `v2/crates/sim-world/src/demographics/{admission,beasts,duels,mod,s2_intake,s2_people,s2_people_helpers}.rs` (`7`)
  - `v2/crates/sim-world/src/pruning/{dead_strangers,events_auctions,events_auctions_aux,items_clutter,mod}.rs` (`5`)
  - `v2/crates/sim-world/src/build_gen/{alloc_profile,alloc_profile_meta,cast_builds,generator,generator_cache,mod,natal_pause,preflight}.rs` (`8`)
  - `v2/crates/sim-world/src/rating_bg_compile/{ephemeral_key,mod,season_batch,service}.rs` (`4`)
  - `v2/crates/sim-world/src/tick_ctx.rs` (`1`)
  - `v2/crates/sim-world/tests/{world_sects_ties,world_sects_ties_w12,world_sects_ties_w13_br,world_sects_ties_w13_br_extra,world_sects_ties_w13_sects,world_sects_ties_w13_sects_ops,world_sects_ties_w13_tdp,world_sects_ties_w13_tdp_b}.rs` (`8`) + NEW `v2/crates/sim-world/tests/world_sects_ties_w14.rs` (`1`)
- **Sub-Lane `4A` (`50` existing + `1` new = `51` files):**
  - `v2/crates/sim-story/src/events/{binding,conditions,conditions_custom,conditions_items,convert,convert_effects,effects_apply,effects_items,effects_world,engine,engine_queue,gates,housekeeping,materialize,mercy_perk,mod,pulse,pulse_hooks,resolver,resolver_checks,stories,story_helpers,validator}.rs` (`23`)
  - `v2/crates/sim-story/src/scripted/{actors,extra_mutations,mod,mutations,world_ops}.rs` (`5`)
  - `v2/crates/sim-story/src/cast_life/{arrivals,convert,courtship,courtship_ops,living_era,marriages,marriages_rules,mod,natal_sync,scenario_effects,scenario_match,scenario_match_cache,scenarios}.rs` (`13`)
  - `v2/crates/sim-story/src/{data_cache,story_facts,lib}.rs` (`3`)
  - `v2/crates/sim-story/tests/{story_engine_events,story_engine_stories,wave13_4a_cast_life,wave13_4a_events,wave13_4a_regressions,wave8_f5_story_parity}.rs` (`6`) + NEW `v2/crates/sim-story/tests/wave14_4a_regressions.rs` (`1`)
- **Sub-Lane `4B` (`50` existing + `1` new = `51` files):**
  - `v2/crates/sim-story/src/quests/{board,default_templates,generator,mod,rewards,service,service_deadlines,service_offers,stage_events,stage_items,stages}.rs` (`11`)
  - `v2/crates/sim-story/src/interaction/{dialogue_voice,mod,reqs,season_tick,service,verb_effects,verb_effects_ext,verb_loans,verb_manuals,verb_prevalidate,verbs}.rs` (`11`)
  - `v2/crates/sim-story/src/agency/{ambition,arcs,arcs_climax,arcs_store,colocation,config_loader,dynamic_ages,dynamic_ages_gp,dynamic_ages_ruins,dynamic_ages_score,dynamic_ages_telemetry,milestones,mod,tier_cadence,tier_sync,travel}.rs` (`16`)
  - `v2/crates/sim-story/src/evergreen/{mod,state}.rs` (`2`)
  - `v2/crates/sim-story/src/succession/{abode,estate,mod}.rs` (`3`)
  - `v2/crates/sim-story/tests/{wave13_4b_agency_evergreen,wave13_4b_agency_evergreen_b,wave13_4b_interaction,wave13_4b_interaction_b,wave13_4b_quests,wave13_4b_quests_b,wave13_4b_succession}.rs` (`7`) + NEW `v2/crates/sim-story/tests/wave14_4b_regressions.rs` (`1`)

**Pairwise Intersections:** `3A ∩ 3B = ∅`, `3A ∩ 4A = ∅`, `3A ∩ 4B = ∅`, `3B ∩ 4A = ∅`, `3B ∩ 4B = ∅`, `4A ∩ 4B = ∅`.

---

## 5. Sub-Lane `3A` — `sim-world` Economy, Auctions, Provinces & Bilingual (`26` RCs: `2 P0, 9 P1, 11 P2, 4 P3`)

### P0 (`2`)

#### `RC3A-P0-01` `[REGRESSION]` — `run_works_upkeep` clobbers `state == "building"` upgrades and bypasses `sects::works::upkeep_works` D3 Priority 4 gating (`IC-W14-M2-02`)
- **Sources:** `R7-N07-P0-01`
- **Locations:** `v2/crates/sim-world/src/economy/world_money.rs:222`, `v2/crates/sim-world/src/economy/world_money_late.rs:184-320`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 implemented the canonical oracle pro-rata + Priority-4-gated upkeep logic in `sects::works::upkeep_works`, tested it in `world_sects_ties_w13_sects.rs`, but forgot to wire `world_money.rs:222` to it. Live `S7a_money` kept invoking the legacy `world_money_late::run_works_upkeep`, which omits `"building"` from its skip filter (`L204-206`), unconditionally overwrites `bobj["state"]` (`L290-303`) to `"active"`/`"unpaid"`/`"ruined"`, never populates `s.works_due`, and calls `great_projects_sim::pay_project_upkeep` unconditionally (`L318`) without Priority 0–3 completion gating (`pb_full`).
  2. *Sibling sweep:* Checked all callers of `run_works_upkeep` (only `world_money.rs:222`) and `upkeep_works` (only tests). Also verified `provinces_season_steps.rs:149-182` only mutates `state` on `"active"|"unpaid"`, while `sects/works.rs:495` has a sibling GP sort bug (`RC3B-P1-05`).
  3. *Structural fix design:* Delete duplicate sect-building billing from `world_money_late::run_works_upkeep`. Have `world_money.rs:222` call `crate::sects::works::upkeep_works(&sect_eco, db)` for all active sects (fixing D3 Priority 0–3 pro-rata, `state == "building"` preservation, `s.works_due`, and Priority 4 `pb_full` gating) PLUS `great_projects_sim::pay_player_own_ground_upkeep(db, ...)` for non-sect player own-ground monuments (and ensure `s.cash_costs` / `s.kind_due` booking stays identical).
- **Mandatory Regression Test (`tests/world_econ_w14.rs::rc3a_p0_01_works_upkeep_preserves_building_and_gates_gp`):** Seed an active sect upgrading a live upkept building (`level = 2`, `target = 3`, `state = "building"`, `left = 2`) plus an active upkept Priority-4 Great Project under tight treasury (`pb_cash > tr > gp_cash`). Run `s7a_money` + `s6_provinces` across 2 seasons; assert building stays `state == "building"` after Season 1, completes to `level == 3, state == "active"` after Season 2 (no abort loop), `s.works_due > 0.0`, and Great Project gets `pending_upkeep == -1` when Priority 0–3 buildings are not fully paid.

#### `RC3A-P0-02` `[REGRESSION]` — `sweep_dead_npc_lots` releases escrow / refunds deposits directly onto dead NPC purses (`dead_non_player_lt_nz > 0`) (`IC-W14-M2-07`)
- **Sources:** `R7-H07-F08` (upgraded `P2 -> P0`)
- **Locations:** `v2/crates/sim-world/src/auctions/pool.rs:537-579`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Post-`7e97463e8` escrow hardening added `db.ledger.release_fee(&fk)` and `refund_person_deposit_scoped(db, cpid, ...)` inside both `item_destroyed` (`L540-550`) and `!consignor_alive` (`L567-577`) branches. Because `MoneyLedger::release_fee` (`sim-state/src/ledger/escrow.rs:81-106`) credits `hold.payer` (`Holder::Npc(dead_pid)`), running `sweep_dead_npc_lots` after `settle_death` strands stones on a dead NPC, breaching `dead_non_player_lt_nz == 0` and causing `WorldDb::remove_person` to refuse pruning.
  2. *Sibling sweep:* Audited `auctions/clearing_settle.rs` (checked in `RC3A-P2-03`), `auctions/pool_refund.rs`, and `sim-state/src/import_tables.rs:467` (handed to M1 `1B` under `IC-W14-M2-07`). Both `item_destroyed` (when consignor is dead) and `!consignor_alive` in `pool.rs` share this flaw.
  3. *Structural fix design:* Extract a helper `release_or_settle_lot_deposit(db, auc_id_s, lot_id, cid_s, rfee, escrow_held, market_sid, holder_sid)` that: (a) if `escrow_held && rfee > 0`, calls `db.ledger.release_fee(&fk)` to preserve escrow conservation, and immediately if consignor is dead (non-player), settles `Holder::Npc(cpid)` via `crate::economy::settle_death(db, economy_config(), cpid, None, false)` (or burns/routes to local market pool via `MoneyCause::DeathDust`); (b) if `!escrow_held`, NEVER calls `refund_person_deposit_scoped` for a dead consignor (matching oracle `market_auctions_pool.gd:1418`).
- **Mandatory Regression Test (`tests/world_econ_w14.rs::rc3a_p0_02_sweep_dead_npc_lots_preserves_zero_dead_balance`):** Consign an item by living NPC `p2` (escrow held) and another legacy non-escrow lot by `p3`; kill both `p2` and `p3` via `npc_death`; run `sweep_dead_npc_lots` (both `!consignor_alive` and `item_destroyed` paths); assert `db.ledger.balance(&Holder::Npc(p2)) == 0.0`, `db.ledger.balance(&Holder::Npc(p3)) == 0.0`, `db.ledger.escrow_held_total() == 0.0`, and `db.ledger.ledger_gap_from_total_m(...) == 0.0`.

### P1 (`9`)

#### `RC3A-P1-01` `[PRE-EXISTING]` — `provinces/mod.rs` queries nonexistent `"early"/"mid"/"late"/"peak"` keys in `element_count_curve`, flattening `root_i` to `1.0`
- **Sources:** `R7-N07-P1-01`
- **Locations:** `v2/crates/sim-world/src/provinces/mod.rs:407-420, 448-457, 525-531`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `person_root_factor` and `recompute_talent_place` hardcoded generic stage labels `["early", "mid", "late", "peak"]`, whereas `assets/data/character_attributes.json:45-51` (`element_count_curve`) keys on the 13 realm-stage tokens defined in `cultivation_realms.json` (`stage_curve_groups`: `lk_early..ht`). Every lookup silently missed and returned `1.0`.
  2. *Sibling sweep:* Audited all readers of `element_count_curve` in `sim-world`; both sites are in `provinces/mod.rs` (`person_root_factor` and `recompute_talent_place`).
  3. *Structural fix design:* Resolve `group` from `gd.realms[realm_index].stage_curve_groups[stage_idx]` (with canonical fallback table `[["lk_early","lk_mid","lk_late","lk_late"], ["tc_so","tc_trung","tc_hau","tc_dvm"], ["kd_so","kd_trung","kd_hau","kd_dvm"], ["na";4], ["ht";4]]`), and index `element_count_curve[n][group]` inside a single shared helper `resolve_element_count_factor(gd, realm_idx, stage_idx, elem_count)`.
- **Mandatory Regression Test (`tests/world_econ_w14.rs::rc3a_p1_01_talent_place_uses_realm_stage_curve_groups`):** Load real `GameData`, evaluate `person_root_factor` & `recompute_talent_place` for 5-root `lk_early` (`0.3`) vs 5-root `ht` (`9.0`) and 1-root `lk_early`; assert non-`1.0` factors match `character_attributes.json` within `1e-9` and produce distinct `w_talent` multipliers.

#### `RC3A-P1-02` `[REGRESSION]` — `pay_project_upkeep` ignores typed `GreatProjectRecord::owner_player_id` and omits Earth purity discount & `home_id` gate
- **Sources:** `R7-N07-P1-02`, merged `R7-H07-F03`
- **Locations:** `v2/crates/sim-world/src/provinces/great_projects_tick.rs:462-495`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 updated `paying_sect` (`great_projects_plan.rs:36`) to read typed `rec.owner_player_id` and route player own-ground monuments to the non-sect branch of `pay_project_upkeep`, but `pay_project_upkeep` (`L463-467`) only checked `r.extras.get("owner_player_id")` (empty on typed structs), permanently flagging `pending_upkeep = -1`. It also omitted oracle `great_projects_sim.gd:1555-1595`'s Earth (`tho`) purity discount and `player.home_id == place_id` check.
  2. *Sibling sweep:* Audited `great_projects_plan.rs`, `great_projects_sim.rs`, `great_projects_ops.rs`, and `market_ops_quote.rs:141`. Added shared `rec_owner_player_id(rec)` helper so no sibling reads only `extras`.
  3. *Structural fix design:* Extract `pub(super) fn rec_owner_player_id(rec: &GreatProjectRecord) -> Option<&str>` reading `rec.owner_player_id` then `rec.extras`. Split player own-ground upkeep into `pub(crate) fn pay_player_own_ground_upkeep(...)` called from `world_money.rs:222` (`IC-W14-M2-02`), checking `owner.home_id.as_deref() == Some(rec.place_id.as_str())`, applying `tho` purity discount (`upkeep_player_ground`), and debiting `Holder::Player` (or `Holder::Npc(pid)` if living non-player).
- **Mandatory Regression Test (`tests/world_econ_w14.rs::rc3a_p1_02_player_own_ground_gp_upkeep_reads_typed_owner`):** Create a player own-ground upkept Great Project with typed `owner_player_id: Some("p1")`, `extras` empty, `player.home_id == place_id`, and Earth purity `50.0`. Assert upkeep deducts discounted LT from `Holder::Player`, sets `pending_upkeep == 1`, and marks `pending_upkeep == -1` when `player.home_id != place_id`.

#### `RC3A-P1-03` `[REGRESSION]` — `raise_abode` caps cave abodes at Grade 3 (Grades 4–5 unreachable), and `claim_abode` strips `claim_season` breaking upkeep grace
- **Sources:** `R7-N07-P1-03`, merged `R7-H07-F05`
- **Locations:** `v2/crates/sim-world/src/provinces/cave_abode.rs:443, 526-532`, `v2/crates/sim-world/tests/world_econ_w13.rs:351-405`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 added `is_cave_abode` (`pl.kind == Some("abode")`) in `raise_abode` while keeping `effective_max_grade(db, place_id)` (`great_projects.rs:585`), which has no `"abode"` entry in `map_works.json:max_grade` and falls through to `base_max_grade = 3`, locking Grades 4–5 out forever. Simultaneously, Wave 13 implemented `claim_season` grace in `cave_abode_npc.rs:101-120` yet inserted `ab_obj.remove("claim_season")` in `claim_abode` (`L443`) and cemented it in `world_econ_w13.rs:363`.
  2. *Sibling sweep:* Audited `cave_abode.rs`, `cave_abode_npc.rs`, and `great_projects.rs::effective_max_grade` (still valid for settled residences `"village".."great_seat"`).
  3. *Structural fix design:* In `raise_abode`, bound cave abodes strictly by `top_grade(realm_idx).min(5)` (matching oracle `cave_abode.gd:245`; keep `effective_max_grade` solely for settled residences). In `claim_abode`, write `ab_obj.insert("claim_season".to_owned(), Value::Bool(true))` (`cave_abode.gd:498`). Update `world_econ_w13.rs:351-405` to assert `claim_season == true` on claim and cleared with `0.0` upkeep on next `s6_abode` tick.
- **Mandatory Regression Test (`tests/world_econ_w14.rs::rc3a_p1_03_cave_abode_grade4_5_and_claim_season_grace`):** (a) Claim an abode with a Realm 3 (`nguyen_anh`) player, assert `qi["abode"]["claim_season"] == true`, run `s6_abode`, assert `0.0` upkeep charged and `claim_season` removed; (b) raise the `"abode"` place from Grade 3 -> 4 -> 5 across ticks and assert Grade 5 succeeds while Realm 1 caps at Grade 3.

#### `RC3A-P1-04` `[PRE-EXISTING]` — `bulk_buy`/`bulk_sell` mutate stock `s` AND record `player.buy`/`sell`, double-counting trades in `S7_economy` (phantom crafted stock & `s`-vs-`pool` drift)
- **Sources:** `R7-N07-P1-04`, merged `R7-H07-F01`
- **Locations:** `v2/crates/sim-world/src/economy/market_ops.rs:239, 256, 389-390`, `v2/crates/sim-world/src/economy/world_economy.rs:274, 282-291`, `v2/crates/sim-world/src/economy/world_economy_cal.rs:264-271, 308, 370-388`, `v2/crates/sim-world/src/economy/market_ops_tests.rs:88-96`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `market_ops.rs` mutated live `s` immediately via `adjust_market_stock` AND also wrote `player.buy`/`player.sell`, whereas `S7_economy` (`world_economy.rs` + `step_crafted_goods`) assumes oracle `market.gd:1857,2048` semantics where trades only book `player.buy`/`sell` and `S7` settles stock once (`avail = s_live + out + imp + p_sell - exp`). Consequently, raw `bulk_buy` deducted twice and crafted `bulk_sell` printed phantom stock out of thin air. Also `step_crafted_goods` omitted `.remove("stock")` legacy cleanup.
  2. *Sibling sweep:* Audited `market_ops.rs`, `world_economy.rs`, `world_economy_cal.rs`, and `market_ops_quote.rs` (`lookup_market_price` / `effective_stock` / `available_to_buy`).
  3. *Structural fix design:* Stop calling `adjust_market_stock` inside `bulk_buy` and `bulk_sell` (booking strictly `player.buy`/`player.sell`, `bought_g`/`sold_g`, `sold_at` as in oracle `market.gd`), compute live in-season remaining stock in `market_ops` quotes as `(s - p_buy + p_sell).max(0.0)`, remove legacy `"stock"` in `step_crafted_goods`, and update `market_ops_tests.rs:88-96` to verify single-counted end-of-season stock + `s`/pool alignment.
- **Mandatory Regression Test (`tests/world_econ_w14.rs::rc3a_p1_04_player_bulk_trades_settled_once_no_phantom_stock`):** Execute both a crafted `bulk_sell` (`+V`) and a raw `bulk_buy` (`-V`), then run `s7_economy`; assert crafted `avail` increases by exactly `1 * V` (not `2 * V`), raw `left` decreases by `1 * V` (not `2 * V`), and raw `s` stays aligned with `pool` total value.

#### `RC3A-P1-05` `[REGRESSION]` — `barter::eval_item_for_npc` omits `max_uses_upgrade_cap (0.79x)` (`AC-MK-13a`), uses `1.0x` fodder baseline, and needs shared `barter_partner_attitude` SSOT (`IC-W14-M2-03`)
- **Sources:** `R7-N07-P1-05`, merged `R7_H20-06`
- **Locations:** `v2/crates/sim-world/src/economy/barter.rs:108-205`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Post-`7e97463e8` `eval_item_for_npc` implemented a simplified `fit = 1.0` multiplier (multiplying permanent `max_uses` pills by `1.04` up to `barter_bid_cap = 1.15`) instead of oracle `market_eval.gd:1740-1796`'s two-branch upgrade/fodder curve (`fodder_mult_base = 0.55`, collector `+0.25`, `max_uses_upgrade_cap = 0.79`). Meanwhile, `barter.rs:199` read `npc.attitude` via `as_i64()` only (dropping float JSON numbers) and did not export a shared helper, causing `sim-session/src/views/craft_abode_extra.rs` to invent an incompatible tie-derived attitude.
  2. *Sibling sweep:* Audited `auctions/bidding_wtp.rs` (`RC3A-P1-06`) — both auction WTP and barter WTP compute `MarketEval::compute_wtp`! They MUST share ONE `market_eval::compute_npc_wtp` helper.
  3. *Structural fix design:* Extract a single shared `compute_npc_wtp(db, npc, item, s_abs, is_auction, consignor_is_house)` in `economy/market_eval.rs` (called by both `barter.rs` and `auctions/bidding_wtp.rs`), enforcing `max_uses_upgrade_cap = 0.79` (`AC-MK-13a`), `fodder_mult_base = 0.55` (`+0.25` collector/refiner/heir via `npc.npc_traits`), and `(1 + eval_half) * g / (g + eval_half)`. Export `pub fn barter_partner_attitude(npc: &PersonRecord) -> i64` reading `npc.attitude` (`as_i64().or_else(|| as_f64().map(|f| f as i64))`) for `5C` (`IC-W14-M2-03`).
- **Mandatory Regression Test (`tests/world_econ_w14.rs::rc3a_p1_05_barter_caps_max_uses_pills_and_fodder_and_exports_attitude`):** Appraise (a) a permanent `max_uses` pill -> assert `v_player_offered <= floor(0.79 * v_appraised)`; (b) an unusable higher-realm artifact for a non-collector NPC -> assert `~0.55 * v_appraised` (not `1.0x`); (c) `barter_partner_attitude` on both integer `15` and float `15.0` `npc.attitude` -> returns `15`.

#### `RC3A-P1-06` `[REGRESSION]` — Formula F7 auction WTP drops `(1 + eval_half)`, reads legacy `npc.traits`, and inverts Phù Bảo usability
- **Sources:** `R7-H07-F04`, merged `R7-N07-P2-01`
- **Locations:** `v2/crates/sim-world/src/auctions/bidding_wtp.rs:41-48, 128-135, 250-261`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Post-`7e97463e8` `bidding_wtp.rs` omitted the `(1.0 + eval_half)` normalization factor from `market_eval.gd:1760` (`u = (1 + eval_half) * g_eval / (g_eval + eval_half)`), scanned legacy `npc.traits` instead of typed `npc.npc_traits` (missing `"collector"`, `"refiner"`, and living `su_do` disciple/heir checks), and wrote `tier <= realm` without `charges >= 1` for Phù Bảo instead of `charges >= 1 && pb_th - 2 <= realm <= pb_th`.
  2. *Sibling sweep:* Unifies directly with `RC3A-P1-05` via shared `market_eval::compute_npc_wtp`.
  3. *Structural fix design:* Route `bidding_wtp.rs` through shared `compute_npc_wtp`: include `(1.0 + eval_half)` (`u` clamped to `1.0`), check `npc.npc_traits` (`collector` / `refiner` on artifact/blueprint) and living `su_do` heir for `+0.25` fodder bonus, and check `charges >= 1 && tier - 2 <= realm && realm <= tier` for Phù Bảo.
- **Mandatory Regression Test (`tests/world_econ_w14.rs::rc3a_p1_06_auction_wtp_eval_half_collector_and_phu_bao_bounds`):** Verify (a) upgrade lot with `eval_half = 0.20, g_eval = 0.35` matches `(1.2 * 0.35 / 0.55) = 0.7636...`; (b) typed `npc_traits` collector receives `+0.25` fodder bonus; (c) Realm 1 NPC bids on Tier 3 Phù Bảo (`charges = 2`), while `charges = 0` Phù Bảo gets `fodder` only.

#### `RC3A-P1-07` `[PRE-EXISTING]` — `great_projects.rs` bakes static flat `use_fee` without realm scaling/openness/standing or SSOT complete-active/access helpers (`IC-W14-M2-06`)
- **Sources:** `R7_C02-P1-02` (`#192` M3 handoff #1)
- **Locations:** `v2/crates/sim-world/src/provinces/great_projects.rs:497-506`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `great_projects.rs:499` stamped static `use_fee = fee_base.round()` (`20`/`30`) at creation without providing runtime SSOT helpers for `is_complete_active`, `access_check`, or `per_use_perk_fee`, causing `sim-session` (`refining_quotes.rs`, `turn_cult.rs`, `craft_abode_workshop.rs`) and `sim-story` (`dynamic_ages_score.rs:466`) to each invent broken partial checks (early stage-1 activation, no access checks, flat fees).
  2. *Sibling sweep:* Covers `dan_lo`, `tinh_that`, and all perk-bearing Great Projects across `sim-world`, `sim-story` (`RC4B-P2-21`), and `sim-session` (`5A`/`5C`).
  3. *Structural fix design:* Export three SSOT helpers in `provinces/great_projects.rs`: (a) `pub fn is_gp_complete_active(rec: &GreatProjectRecord) -> bool` (`rec.standing_state == "intact" && rec.stage >= max_stage(&rec.kind) && rec.damaged_stage == 0`); (b) `pub fn check_gp_access(db: &WorldDb, rec: &GreatProjectRecord, actor_id: PersonId) -> Result<(), &'static str>` (enforcing owner/sect membership, `access_open`, and non-hostile standing); (c) `pub fn compute_gp_use_fee(db: &WorldDb, gd: Option<&GameData>, rec: &GreatProjectRecord, actor_id: PersonId) -> i64` scaling `fee_base` by realm `[1, 5, 30, 150, 750]`, openness, and standing per `great_projects_perks.gd:1597`.
- **Mandatory Regression Test (`tests/world_econ_w14.rs::rc3a_p1_07_gp_complete_active_access_and_realm_scaled_use_fee`):** Assert stage `1/3` or `damaged` `dan_lo` returns `is_gp_complete_active == false`, intact `3/3` returns `true`, hostile/closed outsider fails `check_gp_access`, and `compute_gp_use_fee` scales across Realms `0..=4` by `[1, 5, 30, 150, 750]` with standing/openness adjustments.

#### `RC3A-P1-08` `[REGRESSION]` — Missing `attach_region_to_market` & `invalidate_market_links_cache` orphans regions on sect shatter / transfer (`IC-W14-M2-06`)
- **Sources:** `R7_H12-P1-01` (`#192` M3 handoff #2)
- **Locations:** `v2/crates/sim-world/src/economy/world_economy.rs:55-90`, `v2/crates/sim-world/src/provinces/map_change.rs:248-295`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `map_change::transfer` only updates `reg.holder`, `place.holder`, and `place.territory` without updating `sect.regions` or `db.markets[mk:<dest>]["regions"]`, and `world_economy.rs` exposed no helper to re-attach regions or invalidate `mk_links` topology cache when a sect shatters.
  2. *Sibling sweep:* Checked `provinces/map_change.rs`, `economy/world_economy.rs`, and `economy/world_economy_cal.rs:455` (`RC3A-P2-09`).
  3. *Structural fix design:* Export `pub fn attach_region_to_market(db: &mut WorldDb, region_id: &str, dest_sect_id: SectId)` (removes `region_id` from any stale market, appends to `dest.regions` & `db.markets[mk:<dest>]["regions"]` idempotently) and `pub fn invalidate_market_links_cache(db: &mut WorldDb)` (clears cached `mk_links` topology signature so next `S7_economy` rebuilds links cleanly). Call from `map_change::on_holder_changed` when `dest_sect_id` is active and expose for `5B` `op_shatter_sect`.
- **Mandatory Regression Test (`tests/world_econ_w14.rs::rc3a_p1_08_attach_region_to_market_and_invalidate_links`):** Transfer a region from shattered `s1` to surviving `s2`, delete `mk:s1`, call `attach_region_to_market` + `invalidate_market_links_cache`; assert `market_of_region(db, "r1") == "mk:s2"`, `s2.regions` contains `"r1"`, and next `s7_economy` recomputes `mk_links`.

#### `RC3A-P1-09` `[REGRESSION]` — `project_province_buildings` never writes `works_prod`, and `advance_province_buildings_season` skips externally updated buildings
- **Sources:** `R7-H07-F02`
- **Locations:** `v2/crates/sim-world/src/provinces/provinces_season_steps.rs:144-205, 440-485`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 ported `project_province_buildings` writing `qi.layer2`, but omitted the final `p.site["works_prod"] = MapWorks.production_gain(gd, p.qi)` write (`province_buildings.gd:883-890`) even though `map_production.rs:259,425,516` and `map_production_local.rs:551` read `works_prod`. Furthermore, `advance_province_buildings_season` set `touched = true` ONLY when it itself transitioned `st`, skipping re-projection whenever upkeep (`upkeep_works`), `construct_or_upgrade`, or `provinces_events` mutated a building's state externally.
  2. *Sibling sweep:* Checked all writers of `prov.buildings` (`buildings.rs`, `provinces_events.rs`, `sects/works.rs`, `sects/works_eval.rs`) and readers of `works_prod` (`map_production*.rs`).
  3. *Structural fix design:* Compute and write `place.site["works_prod"]` (and `herb_site_mods.works_prod` where applicable) inside `project_province_buildings` matching `MapWorks.production_gain`. Replace fragile `touched`-only gating with a deterministic per-province live building signature (`prov.extras["bldg_proj_sig"]`) so ANY external mutation triggers `grow_minor_sites` + `project_province_buildings` automatically.
- **Mandatory Regression Test (`tests/world_econ_w14.rs::rc3a_p1_09_province_buildings_write_works_prod_and_reproject_on_external_change`):** Construct/activate a `mine_works` externally and run `s6_provinces` + `s6_map_prod`; assert `place.site["works_prod"] > 0.0`, `qi.layer2` updates despite `st` already being `"active"`, and ruining the building clears `works_prod` back to `0.0` on the next tick.

### P2 (`11`)

#### `RC3A-P2-01` `[REGRESSION]` — Inter-market Formula F wipes crafted `tariff_in`, starves crafted link capacity, miscomputes `hai_de` `water_link_tau_mult`, and omits `thuong_hoi_quan` `market_trade_equiv`
- **Sources:** `R7-N07-P2-02`, merged `R7-H07-F06`, `R7-H07-F07`
- **Locations:** `v2/crates/sim-world/src/economy/world_economy_flows.rs:62-95, 134-174, 353-396, 568-605`, `v2/crates/sim-world/src/economy/world_economy_cal.rs:372`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Post-`7e97463e8` extraction of `world_economy_flows.rs` mutated `cap_left` in-place during raw flows (dropping oracle's `cap_cr = max(0.25 * cap_orig, cap_orig - raw_moved)` reservation), wrote crafted `tariff_in` right before `step_crafted_goods` unconditionally zeroed `"tariff_in"`, approximated `hai_de` as `(1 - c)` instead of `1 / (1 + c * (1 + R))`, and omitted `thuong_hoi_quan` `gp_market_trade_equiv` in `active_link_meta`.
  2. *Sibling sweep:* Checked raw vs crafted flow blocks in `world_economy_flows.rs` and `world_economy_cal.rs` (raw `tariff_in` is preserved; only crafted is clobbered).
  3. *Structural fix design:* Keep `cap_orig` immutable and compute `cap_cr = (0.25 * cap_orig).max(cap_orig - raw_moved)`; preserve crafted `tariff_in` during `step_crafted_goods` (matching raw classes) and zero only at start of next tick; compute `hai_de` as `1.0 / (1.0 + c_tau * (1.0 + refinement))` (`great_projects_perks.gd:821`); add `thuong_hoi_quan` `gp_market_trade_equiv` to `trade_lv` in `active_link_meta`.

#### `RC3A-P2-02` `[REGRESSION]` — `s6_provinces` never updates `reg.production_value`, desynchronizing `S7_economy` raw `own` inflows and `S7a_money` fallback
- **Sources:** `R7-N07-P2-03`
- **Locations:** `v2/crates/sim-world/src/provinces/provinces_season.rs:722-733`, `v2/crates/sim-world/src/economy/world_economy.rs:150-182, 299-307`, `v2/crates/sim-world/src/economy/world_money_late.rs:112-135`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `s6_provinces` applied blight (`-70%`), raid (`-30%`), `linh_dien` GP `herb_out`, and `wild_hops` into `prov_cache.reg_val_by_class` while updating only scalar `reg.production`, leaving `reg.production_value` at pre-province `s6_map_prod` values. Both `world_economy.rs` (`own` inflows) and `world_money_late.rs` (`.or_else` when a region has `0` output for a class) fell back to stale `reg.production_value`.
  2. *Sibling sweep:* Checked all readers of `reg.production_value` across `economy/` and `provinces/`.
  3. *Structural fix design:* Write reconciled per-class totals from `prov_cache.reg_val_by_class` back into `reg.production_value` at the end of `s6_provinces`, and in `world_money_late.rs:112-135` treat `prov_cache.is_some()` as authoritative (`0.0` when class key is absent rather than falling back to `reg.production_value`).

#### `RC3A-P2-03` `[REGRESSION]` — Consigned lot rollback skips unsold `listing_fee` forfeiture, refunds legacy deposit prematurely, and `player_id` ignores `db.ledger.player_id()`
- **Sources:** `R7-N07-P2-04`, merged `R7-H07-F16`
- **Locations:** `v2/crates/sim-world/src/auctions/clearing_settle.rs:125, 199, 342-352, 505-562`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Step 1 released `FeeLotKey` escrow and Step 3 refunded `legacy_non_escrow_deposit` BEFORE validating payment transfers (`m1..m4`), so rollback returned `"unsold"` with `fee_eff = 0`. Additionally, `ctx.player_id` was not coalesced with `db.ledger.player_id()`.
  2. *Sibling sweep:* Audited `clearing.rs`, `clearing_settle.rs`, and `clearing_deliver.rs`.
  3. *Structural fix design:* Coalesce `eff_player_id = ctx.player_id.or_else(|| db.ledger.player_id())`; defer `legacy_non_escrow_deposit` refund until AFTER payment transfers commit; on rollback to `"unsold"`, route unsold `listing_fee` forfeiture cleanly (debiting `listing_fee` or retaining it from `legacy_non_escrow_deposit`) and set `fee_eff = listing_fee`.

#### `RC3A-P2-04` `[REGRESSION]` — `pavilion_curate_gen::category_has_candidates` checks `"permanent_pill"` typo and relaxes Showcase exact grade/rarity filters
- **Sources:** `R7-N07-P2-05`, merged `R7-H07-F14`
- **Locations:** `v2/crates/sim-world/src/economy/pavilion_curate_gen.rs:99, 134-156, 204-243, 520-538`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Category pre-filter matched `"permanent_pill"` instead of `"max_uses_pill"` (falling through `_ => true`), and checked looser grade/rarity bounds (`<= max_g`, non-empty) than `generate_curated_item`'s exact `for_showcase` filters (`== target_g`, `== pat_rar`).
  2. *Sibling sweep:* Checked `auctions/house_lots.rs:25` and `pavilion_curate.rs` (both use `"max_uses_pill"`).
  3. *Structural fix design:* Match `"max_uses_pill" | "permanent_pill"` and mirror `generate_curated_item`'s exact Showcase grade/rarity predicates inside `category_has_candidates`.

#### `RC3A-P2-05` `[PRE-EXISTING]` — `buildings::construct_or_upgrade` completes instantaneously, omits `"building"` guard, and overwrites `map[kind]` directly
- **Sources:** `R7-N07-P2-06`
- **Locations:** `v2/crates/sim-world/src/provinces/buildings.rs:583-656`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Legacy direct helper inserted `state: "active", level: next_lv` under `map[kind]`, bypassing construction duration, dropping existing `id`/`element` metadata, ignoring multi-slot instances (`road#2`), and allowing upgrades on already-building entries.
  2. *Sibling sweep:* Contrast with `sects/works_eval.rs::place_work_order` which implements multi-slot + `"building"` properly.
  3. *Structural fix design:* Reject upgrading an already `"building"` instance, select the lowest-level non-building slot for multi-slot kinds, preserve existing `id`/`element` fields, and set `state = "building"`, `target = next_lv`, `left = build_seasons(kind, next_lv)` (permanent: `seasons * next_lv`; upkept: `1 + next_lv / 3`).

#### `RC3A-P2-06` `[REGRESSION]` — Stack merges in `pavilion.rs` and `market_ops_quote.rs` drop provenance and custody fields
- **Sources:** `R7-H07-F09`
- **Locations:** `v2/crates/sim-world/src/economy/pavilion.rs:452-476`, `v2/crates/sim-world/src/economy/market_ops_quote.rs:528-547`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Both merge predicates checked `origin_market`/`market_bought`/`max_uses` but omitted `shelf_origin`, `auction_bought_s`, `sect_owner_id`, `shelf_protected`, `named`, and `lost`, allowing looted/crafted items to merge with provenance-capped or resale-locked items.
  2. *Sibling sweep:* Checked `barter.rs:492` (`mark_market_bought_if_manual`) and `auctions/clearing_deliver.rs`.
  3. *Structural fix design:* Extract one shared `items_stack_compatible(dst: &ItemRecord, src: &ItemRecord) -> bool` helper in `economy/market_eval.rs` checking `shelf_origin`, `auction_bought_s`, `sect_owner_id`, `shelf_protected`, `named`, and `lost != Some(true)` alongside existing keys, and call it from both `pavilion.rs` and `market_ops_quote.rs`.

#### `RC3A-P2-07` `[REGRESSION]` — `grow_minor_sites` promotes `site.grade` without persisting `extras.site_grade`
- **Sources:** `R7-H07-F10`
- **Locations:** `v2/crates/sim-world/src/provinces/provinces_season_steps.rs:269-309`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `grow_minor_sites` fell back to checking `pl.site["grade"] == "minor"` when `pl.extras["site_grade"]` was absent, then immediately overwrote `pl.site["grade"] = "small"` without stamping `pl.extras["site_grade"] = "minor"`, blocking subsequent growth to `"medium"`/`"large"`.
  2. *Sibling sweep:* Checked `provinces_season_steps.rs` and `map_production.rs`.
  3. *Structural fix design:* Before mutating `site["grade"]`, insert `pl.extras.entry("site_grade").or_insert_with(|| Value::String("minor".to_owned()))` when matched via the fallback.

#### `RC3A-P2-08` `[REGRESSION]` — `paying_sect` treats missing/pruned `SectId` as active (`is_none_or`)
- **Sources:** `R7-H07-F11`
- **Locations:** `v2/crates/sim-world/src/provinces/great_projects_plan.rs:72-78`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `active_sect` used `db.sects.get(sid).is_none_or(...)` instead of `is_some_and(...)`, accepting dangling/deleted sect IDs and blocking fallback to `place.holder`, seat sect, or `region.holder`.
  2. *Sibling sweep:* Verified `provinces/buildings.rs:437` already uses `is_some_and`.
  3. *Structural fix design:* Change `is_none_or` -> `is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")`.

#### `RC3A-P2-09` `[REGRESSION]` — `links_topology_sig` omits province borders, hub IDs, and tile coordinates
- **Sources:** `R7-H07-F12`
- **Locations:** `v2/crates/sim-world/src/economy/world_economy_cal.rs:455-475`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Signature only hashed `db.provinces.len()` instead of province adjacency (`neighbours`), hub/primary/HQ place IDs, and hub tile coordinates, causing stale `mk_links` distances/edges if borders or hubs change without altering province count.
  2. *Sibling sweep:* Matches `provinces/provinces_topo.rs:19-56` which hashes borders properly.
  3. *Structural fix design:* Hash sorted province `neighbours`, market `hub_place_id`/`primary_market_place_id`/`hq_place_id`, and hub tile coordinates into `links_topology_sig` (and clear via `invalidate_market_links_cache` in `RC3A-P1-08`).

#### `RC3A-P2-10` `[REGRESSION]` — `economy_config_from_gd` silently falls back to empty-map defaults on schema error
- **Sources:** `R7-H07-F13`
- **Locations:** `v2/crates/sim-world/src/economy/config.rs:447-453`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `serde_json::from_value(...).unwrap_or_else(|_| fallback_economy_config().clone())` silently discards the entire `economy.json` file on any field error, zeroing `classes.bmix`, basket costs, and shop/showcase tables.
  2. *Sibling sweep:* Checked `config.rs` and `config_defaults.rs` (`fallback_economy_config()` has empty maps).
  3. *Structural fix design:* Add `pub fn try_economy_config_from_gd(gd: &GameData) -> SimResult<EconomyConfig>` (used by tests & strict initialization) AND populate sane non-empty baseline maps inside `fallback_economy_config()` so fallback never silently zeros basket costs.

#### `RC3A-P2-11` `[PRE-EXISTING]` — `leave_abode` does not clear `person.extras["abode_works"]`/`"abode_work_levels"` or migrate `person.formations` into `qi["arrays_left"]` (`IC-W14-M2-06`)
- **Sources:** `R7_C11-P2-07`
- **Locations:** `v2/crates/sim-world/src/provinces/cave_abode.rs:585-622`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `leave_abode` marked `qi.layer1[pid][*]["left"] = true` and cleared `person.home_id`, but never cleared `person.extras["abode_works"]`/`"abode_work_levels"` or moved `person.formations` into `qi["arrays_left"][pid]` (`cave_abode.gd:411-432`), letting old abode works follow the player into a newly claimed home.
  2. *Sibling sweep:* Verified `claim_abode` (`L433-436`) already removes `arrays_left[existing_owner]`; `sim-session` `abode_ops.rs` and `helpers_player.rs` read `person.extras["abode_works"]`.
  3. *Structural fix design:* Inside `cave_abode::leave_abode`, move any active `person.formations` into `place.qi["arrays_left"][pid_str]` (clearing `person.formations = None`) and remove `"abode_works"` & `"abode_work_levels"` from `person.extras`.

### P3 (`4`)

#### `RC3A-P3-01` `[REGRESSION]` — `collect_market_craft_bonuses` queries `reg.extras["halls"]` instead of typed `RegionRecord::halls` and double-counts with `prov.buildings`
- **Sources:** `R7-N07-P3-01`
- **Locations:** `v2/crates/sim-world/src/economy/world_economy_local.rs:584-631`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Read `reg.extras.get("halls")` (dead on typed `RegionRecord::halls`) and summed additively with `prov.buildings` instead of deriving from one source (`province_buildings.gd:883-948`).
  2. *Sibling sweep:* Checked `world_economy_local.rs` and `provinces_season_steps.rs`.
  3. *Structural fix design:* Prefer live active `prov.buildings` per region, falling back to typed `reg.halls` (then `reg.extras.get("halls")`) ONLY when a region has zero province building records — never summing both.

#### `RC3A-P3-02` `[REGRESSION]` — `great_projects_sim::free_level_for` uses flat `wild_free_level (3)` on player own-ground monuments
- **Sources:** `R7-N07-P3-02`
- **Locations:** `v2/crates/sim-world/src/provinces/great_projects_sim.rs:120-125`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Checked only `paying_sect(db, rec)`, falling back to `wild_free_level` (`3`) for player own-ground monuments instead of `max(1, abode_grade) + abode_free_level_offset (2)` (`great_projects_catalog.gd:1032-1052`).
  2. *Sibling sweep:* Checked `great_projects_plan.rs` and `great_projects_tick.rs`.
  3. *Structural fix design:* When `rec_owner_player_id(rec)` is `Some(pid)` (and `paying_sect` is `None`), look up `abode_grade` from place/person and return `abode_grade.max(1) + great_project_config().constants.abode_free_level_offset` (`2`, clamped `3..=7`).

#### `RC3A-P3-03` `[REGRESSION]` — Claim-box delivery weight uses `floori(qty)` instead of `ceili(qty)`
- **Sources:** `R7-H07-F15`
- **Locations:** `v2/crates/sim-world/src/auctions/clearing_deliver.rs:198, 292`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Used `gmath::floori(it.qty.unwrap_or(1.0)).max(1)` instead of `market_eval::cargo_weight`'s `gmath::ceili(q).max(1)` (`RC6-03-P3-05`), undercounting fractional stacks by `1` weight unit.
  2. *Sibling sweep:* Checked `market_eval.rs:277` (uses `ceili`) and both sites in `clearing_deliver.rs`.
  3. *Structural fix design:* Extract `pub fn item_stack_weight(it: &ItemRecord) -> i64` (`item_weight_unit(it) * gmath::ceili(it.qty.unwrap_or(1.0)).max(1)`) in `market_eval.rs` and call it at `clearing_deliver.rs:198, 292`.

#### `RC3A-P3-04` `[REGRESSION]` — Stale doc comment on `quote_sell_lots` contradicts raw-float accumulation
- **Sources:** `R7-H07-F17`
- **Locations:** `v2/crates/sim-world/src/economy/market_ops_quote.rs:254`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 `RC6-03-P1-02` changed `quote_sell_lots` to raw-float accumulation without `.max(1)` per-unit floor but left the old doc comment intact.
  2. *Sibling sweep:* Checked `market_ops_quote.rs` doc comments.
  3. *Structural fix design:* Update the doc comment on `quote_sell_lots` to document intentional raw-float proceeds accumulation (`RC6-03-P1-02`).

> **Intra-M2 Contract Note (`3A` -> `4B` `RC4B-P1-10` / `IC-W14-M2-06`):** In `auctions/clearing.rs:207` and `auctions/clearing_deliver.rs:220`, also include `"total_hammer": total_h` in `auction_settled` event `data` and stamp `auc.extras["settled_season"] = json!(s_abs)` when settling an auction so `4B`'s `dynamic_ages_telemetry.rs:493` sums exact seasonal auction volume (`auction_vol`).

---

## 6. Sub-Lane `3B` — `sim-world` Sects, Ties, Demographics, Pruning, BuildGen, Ratings & `tick_ctx` (`41` RCs: `0 P0, 14 P1, 14 P2, 13 P3`)

### P1 (`14`)

#### `RC3B-P1-01` `[REGRESSION]` — `allow_taboo == true` bypasses strict unconditional `ket_nghia <-> dao_lu` mutual exclusion
- **Sources:** `R7-N08-01`, merged `R7-N08-31` (test update across `w13_tdp`, `w13_sects`, `w12`, `w13_tdp_b`)
- **Locations:** `v2/crates/sim-world/src/ties/ties_pin.rs:148-185`, `v2/crates/sim-world/tests/world_sects_ties_w13_tdp.rs:351-355`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 moved both current `has_pin(ket_nghia)` and past `ket_nghia` inside `if !allow_taboo` and wrote an assertion cementing the bug at `world_sects_ties_w13_tdp.rs:351-355`. Oracle `ties.gd:546-564` strictly scopes `allow_taboo` to `kin` and `su_do` while enforcing `is_past_or_current_ket_nghia` **unconditionally** outside `allow_taboo`.
  2. *Sibling sweep:* Audited `ties/ties_pin.rs` (`pin_dao_lu_checked`, `add_pinned_checked` — see `RC3B-P2-10`) and `sim-story/src/cast_life/marriages_rules.rs`.
  3. *Structural fix design:* Check `has_pin(db, a, b, "ket_nghia") || has_past_ket_nghia(pa, &b_s) || has_past_ket_nghia(pb, &a_s)` unconditionally BEFORE `if !allow_taboo` in `pin_dao_lu_checked` (keeping `allow_taboo` scoped to `kin`, `su_do`, and `past_su_do`, and `rekindled` scoped to `past_spouses`). Fix `world_sects_ties_w13_tdp.rs:351-355` to assert `ket_nghia` stays blocked even with `allow_taboo = true` while `su_do`/`kin` honor `allow_taboo = true`.
- **Mandatory Regression Test (`tests/world_sects_ties_w14.rs::rc3b_p1_01_ket_nghia_dao_lu_exclusion_unconditional`):** Pin current and past `ket_nghia` between `(a, b)`, call `pin_dao_lu_checked(..., allow_taboo = true, authored = true)` -> assert returns `false` and no `dao_lu` pin or `spouse_id` is written; verify `su_do` with `allow_taboo = true` succeeds.

#### `RC3B-P1-02` `[REGRESSION]` — Non-transitive comparator `cmp_id_numeric` violates Rust total-order invariant and can panic `slice::sort_by`
- **Sources:** `R7-N08-02`
- **Locations:** `v2/crates/sim-world/src/rating_bg_compile/season_batch.rs:102-111, 189-196`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Post-`7e97463e8` `cmp_id_numeric` fell back to raw lexicographic `a.cmp(b)` when only one side parsed as `"p<u64>"`, creating a cycle: `"p2" < "p10" < "p1a" < "p2"`. Rust's driftsort panics on non-transitive comparators.
  2. *Sibling sweep:* Audited all `.sort_by` comparators in `rating_bg_compile/`, `ties/`, `sects/`, and `pruning/` (`PersonId::cmp_numeric` is total; only `cmp_id_numeric` in `season_batch.rs` is broken).
  3. *Structural fix design:* Partition parsed vs unparsed IDs into a strict total order: `(Some(na), Some(nb)) => na.cmp(&nb).then_with(|| a.cmp(b)), (Some(_), None) => Less, (None, Some(_)) => Greater, (None, None) => a.cmp(b)`.
- **Mandatory Regression Test (`tests/world_sects_ties_w14.rs::rc3b_p1_02_cmp_id_numeric_is_strict_total_order`):** Test all permutations of `["p2", "p10", "p1a", "p0", "npc_x", "p99"]` through `sort_by` + exhaustive pairwise transitivity/antisymmetry verification (`0` panics, canonical deterministic order).

#### `RC3B-P1-03` `[PRE-EXISTING]` — `run_season_batch_with_meta` re-sorts `panels` by ID before wave budget admission, destroying caller priority queue
- **Sources:** `R7-N08-03`
- **Locations:** `v2/crates/sim-world/src/rating_bg_compile/season_batch.rs:195-196, 233-249`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `sim-session/src/ticker/mod.rs:312-327` orders `panel_ids` by `(player, cast, npc)` priority, but `season_batch.rs:196` immediately re-sorted `panels` by `cmp_id_numeric` BEFORE applying `panel_budget`, letting low-ID generic NPCs (`p1..p20`) starve newly spawned high-ID players and cast characters.
  2. *Sibling sweep:* Checked `pairs` sort (pairs have no priority queue, deterministic ID sort is fine) vs `panels` (must preserve caller priority order per `season_batch.gd:652-666`).
  3. *Structural fix design:* Remove `panels.sort_by(...)` before wave admission so `input.panel_jobs` is admitted in exact caller priority order while stopping wave admission cleanly at `panel_budget`; keep deterministic result order (by input order or post-run ID sort).
- **Mandatory Regression Test (`tests/world_sects_ties_w14.rs::rc3b_p1_03_season_batch_preserves_caller_panel_priority`):** Pass `[high_id_player ("p5267"), low_id_npc ("p1")]` with a `panel_budget` permitting only 1 panel; assert `"p5267"` is rated and `"p1"` is deferred.

#### `RC3B-P1-04` `[PRE-EXISTING]` — `start_ratings_batch` bypasses T-1 snapshot `sig`/`panels_before`, and `roll_ratings_into_db` never persists `rec.seeds` (`IC-W14-M1-03`)
- **Sources:** `R7-N08-04`, merged `R7_C03-P3-1`
- **Locations:** `v2/crates/sim-world/src/rating_bg_compile/service.rs:299-311, 502-565`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 added `start_ratings_batch_with_db` for tests while leaving `start_ratings_batch` (passing `&OrdMap::new()`) alive for `ticker/mod.rs:360`, disabling the `panels_before >= 0` concurrency guard and stamping commit-time `sig` at T+1 instead of snapshot-time `sig` at T-1. Meanwhile `roll_ratings_into_db` never persisted `PanelJobOut.counts` into `RatingRecord::seeds` (`rating_service.gd:1968`), replaying identical probe seeds (`idx0 = 0`) on same-season repeat panels.
  2. *Sibling sweep:* Checked `rating_bg_compile/service.rs` (`roll_ratings_into_db`, `start_ratings_batch*`) and `sim-session/src/ticker/mod.rs:360` (`5B` switches caller to `start_ratings_batch_with_db` per `IC-W14-M3-03`).
  3. *Structural fix design:* Mark `start_ratings_batch` deprecated (or route tests cleanly through `start_ratings_batch_with_db`), and in `roll_ratings_into_db` populate `rec.seeds = Some(RatingSeedsRecord { season: rolled_season, counts })` converting `panel.counts` (`BTreeMap`/`OrdMap<i64, u32>` -> `OrdMap<String, i64>`).
- **Mandatory Regression Test (`tests/world_sects_ties_w14.rs::rc3b_p1_04_ratings_roll_persists_snapshot_sig_and_rec_seeds`):** Start a batch via `start_ratings_batch_with_db`, mutate the fighter's build before rolling, call `roll_ratings_into_db`, and assert `rec.sig` equals the T-1 snapshot `sig` (not the mutated T+1 `sig`), concurrent panel increment is rejected by `panels_before`, and `rec.seeds` stores `{ season, counts }` matching `PanelJobOut.counts`.

#### `RC3B-P1-05` `[REGRESSION]` — `sects/works.rs` misreports saved-budget spend (`spent` includes `used_saved`) and sorts Great Project upkeep by `place_id` instead of `continent_id` (`IC-W14-M2-02`)
- **Sources:** `R7-N08-05`
- **Locations:** `v2/crates/sim-world/src/sects/works.rs:265-277, 480-496`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13's `works.rs` rewrite returned `spent: cash_spent_buildings` instead of `(cash_spent_buildings - used_saved).max(0.0)` (`sect_works.gd:915-918`), causing `world_money_treasury.rs:133` to zero out current-season Holdings investment whenever prior `works_saving` funded a build. In `upkeep_works` (`L495`), `gp_by_sect` sorted by lexicographic `place_id` (`"l10" < "l2"`) instead of ascending `rec.continent_id` (`sect_works.gd:976-977`, ADR-0008 D7).
  2. *Sibling sweep:* Audited all callers of `build_best_with_gd` (`world_money_treasury.rs:122`) and `upkeep_works` (`world_money.rs:222` per `IC-W14-M2-02`).
  3. *Structural fix design:* Return `spent: (cash_spent_buildings - used_saved).max(0.0)` from `build_best_with_gd` (keeping `s.works_spent` tracking total burned). Store `(rec.continent_id, k.clone(), due)` in `gp_by_sect` and sort by `(continent_id, place_key)`.
- **Mandatory Regression Test (`tests/world_sects_ties_w14.rs::rc3b_p1_05_works_saved_spend_and_gp_continent_id_order`):** (a) Fund a build costing `100` using `works_saving = 60` + `budget = 80` -> assert `res.spent == 40.0`, `s.works_saving == 0.0`, leaving `40.0` for Holdings; (b) give a sect two upkept Great Projects at `"l10"` (`continent_id = 5`) and `"l2"` (`continent_id = 20`) with treasury sufficient for 1 -> assert `"l10"` (`continent_id = 5`) is paid and `"l2"` (`continent_id = 20`) gets `pending_upkeep == -1` (and vice versa if `"l2"` has smaller `continent_id`).

#### `RC3B-P1-06` `[REGRESSION]` — Formula F9 war fortune rolls consume shared `session.rng` instead of per-war keyed RNG (ADR-0002)
- **Sources:** `R7-N08-06`
- **Locations:** `v2/crates/sim-world/src/sects/wars_resolve.rs:220-221`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Post-`7e97463e8` `wars_resolve.rs` drew `ea`/`ed` from the shared `rng: &mut GodotPcg32` parameter instead of keying per war (`sect_politics.gd:2945-2948`), shifting downstream `session.rng` by 2 draws per active war per season.
  2. *Sibling sweep:* Audited `sects/wars.rs`, `sects/wars_resolve.rs`, `sects/politics.rs`, `sects/politics_war_ai.rs` (confirmed `tick_fallen_loyalist_drift` already uses keyed `GodotPcg32`).
  3. *Structural fix design:* Thread `game_seed: u64` (or read `db.world.w_meta` / `TickCtx.seed`) into `resolve_wars_with_stats_cfg` and draw `ea`/`ed` from `GodotPcg32::keyed_str(&format!("{game_seed}:war:{war_id}:{abs_season}"))`, consuming `0` draws from shared `session.rng`.
- **Mandatory Regression Test (`tests/world_sects_ties_w14.rs::rc3b_p1_06_war_fortune_rolls_isolated_from_session_rng`):** Clone two worlds differing only by an active war; run `resolve_wars_with_stats_cfg` with identical `session.rng` state; assert `session.rng.state()` after war resolution is bit-identical to before (0 draws consumed) and `ea`/`ed` are deterministic per `(game_seed, war_id, abs_season)`.

#### `RC3B-P1-07` `[PRE-EXISTING]` — `SendPactEnvoy` seals pacts during `"truce"` without clearing `s.truce` and only checks war against target
- **Sources:** `R7-N08-07`
- **Locations:** `v2/crates/sim-world/src/sects/wars_diplomacy.rs:265-310, 479-490`, `v2/crates/sim-world/src/sects/politics_relations.rs:175-182, 295`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `SendPactEnvoy` checked only `has_active_war(db, actor, target)` instead of `is_sect_at_war(db, actor)` (`sect_politics.gd:7093`), did not require `cur_rel == "peace"` (`sect_politics.gd:7185`), hardcoded `40.0` instead of `gd`'s `pact_line`, and wrote `relation = "pact"` without removing `s.truce[other]`. Because `evaluate_pair_relations` only decrements `s.truce` when `rel == "truce"`, stale `s.truce > 0` permanently pinned attitude target to `0.0`.
  2. *Sibling sweep:* Audited `ProposeTruce`, `RallyWarBanner`, `SendPactEnvoy`, and `politics_relations.rs:295`.
  3. *Structural fix design:* Gate `SendPactEnvoy` on `!is_sect_at_war(db, actor)` (any active war), transition to `"pact"` ONLY when `cur_rel == "peace" && ab >= pact_line && ba >= pact_line` (reading `pact_line` from `gd`), and defensively clear `s.truce[other]` whenever any helper writes `relation[other] != "truce"`.
- **Mandatory Regression Test (`tests/world_sects_ties_w14.rs::rc3b_p1_07_send_pact_envoy_respects_war_peace_and_clears_truce`):** Verify (a) sect at war with third party `s3` cannot `SendPactEnvoy` to `s2`; (b) `SendPactEnvoy` during `"truce"` does not prematurely flip `relation` to `"pact"` or strand `s.truce > 0`; (c) during `"peace"` with `ab, ba >= pact_line`, pact seals cleanly and attitude target stays positive across `evaluate_pair_relations`.

#### `RC3B-P1-08` `[PRE-EXISTING]` — `p.linh_can.is_some()` lets rootless characters bypass spiritual-root admission gates in leaned sects
- **Sources:** `R7-N08-08` (with test updates from `R7-N08-31`)
- **Locations:** `v2/crates/sim-world/src/sects/members.rs:307, 437`, `v2/crates/sim-world/src/sects/succession_trial.rs:212, 277`, `v2/crates/sim-world/tests/{world_sects_ties_w12.rs:208, world_sects_ties_w13_sects.rs:171}`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 fixed `linh_can.is_none()` bypass in `pick_successor_with_cfg` (`succession_trial.rs:149`), but left identical `p.linh_can.is_some()` short-circuit guards at 4 sibling call sites (`join_sect_with_cfg`, `promote_member`, `find_eligible_player_for_opp`, `check_rule28_gates`), letting rootless characters enter, promote to core, and claim headship of leaned sects.
  2. *Sibling sweep:* Swept all calls to `admits_outer`, `admits_core`, and `admits_head` across `sim-world/src/sects/**`; all 4 remaining sites caught.
  3. *Structural fix design:* Remove `p.linh_can.is_some()` at all 4 sites (`admits_*` already returns `true` for `is_no_lean(sect)` and `false` for `linh_can: None` on leaned sects), and give synthetic fixtures in `world_sects_ties_w12.rs:208` / `world_sects_ties_w13_sects.rs:171` explicit matching roots or no-lean sects.
- **Mandatory Regression Test (`tests/world_sects_ties_w14.rs::rc3b_p1_08_rootless_rejected_by_leaned_sect_admission_gates`):** For a leaned sect (`lineage_elements = ["hoa"]`) and a character with `linh_can: None`, assert `join_sect_with_cfg`, `promote_member` (core), `find_eligible_player_for_opp`, and `check_rule28_gates` all reject; verify all 4 accept when `is_no_lean(sect) == true`.

#### `RC3B-P1-09` `[PRE-EXISTING]` — ADR-0002 Decision 6 zero-probability guard violated in `s2_people` and `duels`
- **Sources:** `R7-N08-10`
- **Locations:** `v2/crates/sim-world/src/demographics/s2_people.rs:463, 521`, `v2/crates/sim-world/src/demographics/duels.rs:212`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Evaluated `rng.randf() < p` directly without guarding `p > 0.0 && (p >= 1.0 || rng.randf() < p)`, burning `session.rng` draws whenever `eff_bt == 0.0` (macro caps, fate blocks, `0x` storyteller dial) or `event_chance_per_season <= 0.0`, directly violating ADR-0002 Decision 6.
  2. *Sibling sweep:* Swept all `rng.randf()` comparisons across `demographics/**`, `sects/**`, and `ties/**`.
  3. *Structural fix design:* Introduce a small inline helper `roll_chance(rng: &mut GodotPcg32, p: f64) -> bool { p > 0.0 && (p >= 1.0 || f64::from(rng.randf()) < p) }` and use it at `s2_people.rs:463, 521` and `duels.rs:212`.
- **Mandatory Regression Test (`tests/world_sects_ties_w14.rs::rc3b_p1_09_zero_and_one_prob_rolls_consume_zero_rng_draws`):** Run `s2_people` with `eff_bt == 0.0` (fate-blocked / macro-capped) and `duels` with `event_chance_per_season = 0.0` and `1.0`; assert `rng.state()` is unchanged (`0` draws consumed).

#### `RC3B-P1-10` `[REGRESSION]` — Pruning drops `data["authored"]` protection on agency events and over-blocks dead strangers from Spring stubbing
- **Sources:** `R7-N08-11`, merged `R7-H08-01`
- **Locations:** `v2/crates/sim-world/src/pruning/events_auctions.rs:146-200`, `v2/crates/sim-world/src/pruning/dead_strangers.rs:270-289`, `v2/crates/sim-world/src/pruning/mod.rs:438`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 unified event retention and dead-person compaction blocking under `is_protected_history_event_for_people`, which: (a) dropped `has_data_flag("authored")` from the `is_agency_or_lull` branch (regressing `7e97463e8` / `world_ticker_pruning.gd:391`); (b) omitted `EXPIRING_NEWS_EVENT_TYPES` and `EXPIRED_NON_NEWS_TICK_EVENTS` from fast-prune classification; and (c) treated routine `PROTECTED_EVENT_TYPES` (`realm_breakthrough`, `tribulation`, `cast_life`), `era_*`, and `ev.year < 1200` as dead-person compaction blockers (missing `ev.people.contains(player_id)`), pushing ordinary dead strangers into Winter `cast_compacted` instead of Spring `compacted` stubs.
  2. *Sibling sweep:* Audited `pruning/{mod,events_auctions,dead_strangers}.rs` (confirmed ADR-0017 `include_watchlist = false` in Winter stays intact).
  3. *Structural fix design:* Restore `has_data_flag("authored")` in `is_agency_or_lull`. Split dead-person compaction blocking into a dedicated `is_chronicle_or_bio_blocker(ev, player_id_str)` matching `world_pruning_fast.gd:127-184` (fast-prune branch includes agency + rel-lull + `EXPIRING_NEWS_EVENT_TYPES` + `EXPIRED_NON_NEWS_TICK_EVENTS`; blocker predicate checks chronicle/hidden/biography/divine, truthy bio/secret/divine/milestone/authored flags, or `ev.people.contains(player_id)` — NOT routine `realm_breakthrough`/`tribulation`/`ev.year < 1200`).
- **Mandatory Regression Test (`tests/world_sects_ties_w14.rs::rc3b_p1_10_pruning_preserves_authored_agency_and_splits_person_blockers`):** Verify (a) an >10-year-old `npc_agency` event with `data["authored"] = true` is retained by Spring event pruning; (b) a dead stranger referenced only by an old `realm_breakthrough` event is stub-compacted in Spring (`compacted == true`, NOT blocked into Winter `cast_compacted`); (c) a dead stranger referenced by a `biography` or player-participating event stays blocked.

#### `RC3B-P1-11` `[REGRESSION]` — `is_estate_gc_exempt` leaks all mundane herbs/materials (`tier: None, grade: None`), ignores `rarity`, and protects closed-quest items forever
- **Sources:** `R7-N08-12`, merged `R7-H08-05` (with test fix from `R7-N08-31`)
- **Locations:** `v2/crates/sim-world/src/pruning/items_clutter.rs:585-625`, `v2/crates/sim-world/tests/world_sects_ties_w13_tdp_b.rs:514`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13's `is_estate_gc_exempt` returned `true` whenever `it.tier.is_none() && it.grade.is_none()`, which matches EVERY real herb and material (since herbs/materials carry `rarity`, not `tier`/`grade`), permanently leaking dead-stranger/unowned mundane herbs and materials while ignoring `it.rarity >= 2` when `tier: Some(1)` is present (masked by synthetic `tier: Some(1)` in `world_sects_ties_w13_tdp_b.rs:514`). Simultaneously, `is_common_protected_item` checked non-empty `extras["quest_id"]` without excluding `CLOSED_QUEST_STATUSES` and omitted `extras["auction_id"]`.
  2. *Sibling sweep:* Audited both Summer GC (`gc_mundane_dead_and_unowned_items`) and Autumn clutter compaction in `items_clutter.rs`.
  3. *Structural fix design:* Match v1 `world_pruning_fast.gd:1278-1291` explicit kind dispatch: `"artifact" | "cong_phap"` -> `tier.unwrap_or(0) > 1`; `"herb" | "material"` -> `rarity.unwrap_or(1) > 1`; `"diagram_manual" | "artifact_blueprint"` -> `grade.unwrap_or(0) > 1`; all other kinds (`pill`, `talisman`, etc.) -> exempt. Pass `closed_quest_ids` into `is_common_protected_item` so only active-quest items are protected, and protect non-empty `extras["auction_id"]`. Fix `world_sects_ties_w13_tdp_b.rs:514` to test realistic `rarity: Some(1), tier: None` material.
- **Mandatory Regression Test (`tests/world_sects_ties_w14.rs::rc3b_p1_11_summer_gc_reclaims_rarity1_herbs_and_closed_quest_items`):** Create unowned/dead-stranger items: (a) `herb` with `rarity: Some(1), tier: None, grade: None` -> GC'd; (b) `material` with `rarity: Some(2), tier: Some(1)` -> exempt; (c) item tagged with closed quest `"q_done"` (`status = "completed"`) -> GC'd; (d) item tagged with active quest `"q_live"` or `auction_id` -> exempt.

#### `RC3B-P1-12` `[PRE-EXISTING]` — `RatingBgService` loses pending Winter ratings batch across save/load/rollback (`IC-W14-M1-03`)
- **Sources:** `R7_C03-P1-2` (`#192`/`#194`/`#197`/`#198`)
- **Locations:** `v2/crates/sim-world/src/rating_bg_compile/service.rs:60-110, 295-360`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `RatingBgService` stored `pending_season` and `pending_result` strictly in memory while `SessionState.rating_pending: sim_state::RatingBatchState` (`sim-state/src/session_state.rs:230`) was already serialized in `save_sparse.rs:272` but never populated or restored by `RatingBgService`, causing Save (Winter) -> Load -> Step (Spring) to silently drop the entire year's rating updates and diverge `sim_hash`.
  2. *Sibling sweep:* Verified `RatingBatchState` fields (`season`, `panels: Vec<RatingPanelRecord>`, `pairs`, `mirrors`) match `SeasonBatchResult` 1-to-1 with zero TTD2 schema change (`#197`).
  3. *Structural fix design:* Add `pub fn export_pending_batch(&self) -> sim_state::RatingBatchState` and `pub fn restore_pending_batch(&mut self, batch: &sim_state::RatingBatchState)` on `RatingBgService` (mapping `pending_season` + `SeasonBatchResult.{panels, pairs, panel_meta}` losslessly to/from `RatingBatchState`, clearing `pending_result` when `batch.panels.is_empty() && batch.pairs.is_empty()`). On restore, set `prev_synced = false` so first roll cleanly re-syncs `prev` matching v1.
- **Mandatory Regression Test (`tests/world_sects_ties_w14.rs::rc3b_p1_12_rating_service_pending_batch_roundtrip_matches_uninterrupted_roll`):** Run `start_ratings_batch_with_db` on Winter state, export via `export_pending_batch()`, restore into a fresh `RatingBgService::default()` via `restore_pending_batch()`, roll both into cloned `WorldDb`s, and assert resulting `db.ratings` (including `base`, `offset`, `n`, `sig`, `seeds`) are bit-identical.

#### `RC3B-P1-13` `[PRE-EXISTING]` — `learn_sect_manual_checked` fabricates dummy techniques without validating taught catalog + unified `pavilion_manual_terms` SSOT (`IC-W14-M2-04`)
- **Sources:** `R7-N08-24` (upgraded `P2 -> P1`), merged `R7_C11-P2-10`, `R7_H20-02`, `R7_H11-P1-07`
- **Locations:** `v2/crates/sim-world/src/sects/members_ops.rs:450-515`, `v2/crates/sim-world/src/sects/mod.rs`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `learn_sect_manual_checked` lacked a shared Pavilion catalog/pricing function (`sect_members.gd:1360-1448`), so unknown `tech_id`s fabricated placeholder `tier: 1, layers: 1` techniques, while `sim-session/src/actions/sects_shop.rs` (`buy_item_cmd` vs `learn_manual_cmd`), `world_misc_sect.rs` (`op_learn_sect_diagram`), and `SectTreasuryShop.tsx` all computed conflicting contribution costs (T3 `1500` vs `4800`) and skipped `pavilion.standing_by_rank`.
  2. *Sibling sweep:* Covers `learn_sect_manual_checked` (`3B`), `SectBuyItem` / `SectLearnManual` / `learn_sect_diagram` (`5A`), and `SectView` / `SectTreasuryShop.tsx` (`5C`/`8C`).
  3. *Structural fix design:* Export `pub struct PavilionManualTerms { pub req_rank: String, pub req_standing: f64, pub contrib_cost: f64, pub tier: i64 }` and `pub fn pavilion_manual_terms(gd: &GameData, sect_key: &str, manual_id: &str) -> Option<PavilionManualTerms>` from `sects/members_ops.rs` (re-exported in `sects/mod.rs`), verifying `manual_id` exists in `sects_teaching.json` for `sect_key` and computing `contrib_cost = entry.contribution.unwrap_or_else(|| tier_floor.max(round(value * val_ratio)))` + `req_standing` from `pavilion.standing_by_rank`. In `learn_sect_manual_checked`, when `req.gd` is `Some(gd)` and the sect has a catalog, reject unknown/untaught `tech_id` with `"not_in_catalog"` without deducting contribution.
- **Mandatory Regression Test (`tests/world_sects_ties_w14.rs::rc3b_p1_13_pavilion_manual_terms_and_catalog_validation`):** Verify (a) `learn_sect_manual_checked` with real `GameData` rejects arbitrary/cross-sect `tech_id` without spending contribution or inserting a stub; (b) `pavilion_manual_terms` matches v1 pricing across Tiers 0–4 (`T0 = 80`, `T1 = 220`, `T2 = 600`, `T3 = 4800`) and returns `standing_by_rank` thresholds.

#### `RC3B-P1-14` `[REGRESSION]` — `meta_from_building_def` hardcodes `value_per_member = 0.0` and `seasons = 1`, disabling all 7 sect hall kinds on live seasonal ticks
- **Sources:** `R7-N08-14` (upgraded `P2 -> P1`)
- **Locations:** `v2/crates/sim-world/src/sects/works_eval.rs:229-255` (live caller `v2/crates/sim-world/src/economy/world_money_treasury.rs:122`)
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13's `works_eval.rs` fallback `meta_from_building_def` (invoked whenever `gd` is `None`, which is EVERY live tick via `world_money_treasury.rs:122`) hardcoded `value_per_member = 0.0` and `seasons = 1`. All 7 seat-hall kinds in `province_buildings.json:255-405` (`alchemy_hall`, `artifact_forge`, `talisman_hall`, `formation_hall`, `scripture_pavilion`, `meditation_chamber`, `recruitment_hall`) derive their sole AI valuation from `value_per_member > 0.0`, so AI sects could never order any sect hall in live runs.
  2. *Sibling sweep:* Audited `provinces/buildings.rs` (`BuildingKindDef`) and `sects/works_eval.rs` (`SectWorksKnobs::resolve`). Note `provinces/buildings.rs` is in `3A`; `works_eval.rs` can either read `init_sect_works_knobs_from_gd` (cached global `OnceLock` populated at boot alongside `building_config`) OR derive default `value_per_member`/`seasons` directly inside `meta_from_building_def` matching `province_buildings.json` (zero file conflict with `3A`!).
  3. *Structural fix design:* Populate a `OnceLock<SectWorksKnobs>` cache in `sects/works_eval.rs` (`init_works_knobs_from_gd(gd)`) AND map exact `province_buildings.json` `value_per_member` and `seasons` (`scripture_pavilion = 2`) for all 7 seat-hall kinds inside `meta_from_building_def` so `SectWorksKnobs::resolve(None)` evaluates all 7 halls accurately on live ticks without touching `3A` files.
- **Mandatory Regression Test (`tests/world_sects_ties_w14.rs::rc3b_p1_14_ai_sects_evaluate_and_order_sect_halls_with_gd_none`):** Call `build_best_with_gd(&sect_eco, None, ...)` for an active sect with members and treasury at its seat; assert seat-hall candidates (`alchemy_hall`, `scripture_pavilion`, etc.) produce `val > 0.0` and can be ordered with `scripture_pavilion` receiving `build_seasons == 2 * level`.

### P2 (`14`)

#### `RC3B-P2-01` `[REGRESSION]` — `sync_natal_pause_cached` short-circuits base-slot names, skipping `EquipSlots::controlled_linear` on duplicate base-slot overflow
- **Sources:** `R7-N08-09` (downgraded `P1 -> P2` after confirming `slots.rs:469` caps only `EXTRA` on `single_artifact`), merged `R7-H08-12`
- **Locations:** `v2/crates/sim-world/src/build_gen/natal_pause.rs:148-168`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Short-circuiting `if is_base_slot_name(natal_slot) { false }` trusts cached `equip_slots` or static `item.extras["slot"]`, missing the case where a second weapon overflows into `EXTRA` slots while `waning_years` or negative `artifact_slots` caps `EXTRA` to `0` (`controlled_linear` unslots it).
  2. *Sibling sweep:* Checked `natal_pause.rs` and `sim-story/src/cast_life/natal_sync.rs` (`RC4A-P1-02`).
  3. *Structural fix design:* Remove the `is_base_slot_name(natal_slot)` short-circuit whenever `gd.is_some()` and always delegate to `evaluate_natal_pause_with_sheet` (`EquipSlots::controlled_linear`).

#### `RC3B-P2-02` `[PRE-EXISTING]` — `ephemeral_key` omits beast `alive`/injury/element, unsorted `beasts`, `interaction_flags.{art_guards,plain_order}`, `tie_rows`, and conflates `sig` with `ephemeral_key`
- **Sources:** `R7-N08-13`, merged `R7-H08-02`, `R7-H08-11`
- **Locations:** `v2/crates/sim-world/src/rating_bg_compile/ephemeral_key.rs:170-275`, `v2/crates/sim-world/src/rating_bg_compile/service.rs:283`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Ported a subset of `rating_service.gd:718-865`, omitting beast sorting, `bp.alive`, `bp.injured_seasons > 0`, beast `combat`/family/primary element, canonical `interaction_flags.art_guards` & `plain_order`, `tie_rows`, `stored_jade_art`, `si_chosen_tag`, `canonical_dao`, `dao_facet`, and `aged_old`, and used unbucketed `ephemeral_key` as `RatingRecord.sig`.
  2. *Sibling sweep:* Checked `ephemeral_key.rs` and `service.rs`.
  3. *Structural fix design:* Sort `person.beasts` IDs before hashing, hash `bp.alive` + `bp.injured_seasons > 0` + beast combat/family/element, hash canonical `art_guards`/`plain_order` and missing fighter fields, and separate bucketed build `sig` from per-season `ephemeral_key`.

#### `RC3B-P2-03` `[PRE-EXISTING]` — Vassal loyalty skips `lord` active check and sets `"rebelling"` even when no rebellion war opens
- **Sources:** `R7-N08-15`
- **Locations:** `v2/crates/sim-world/src/sects/politics_relations.rs:219-264, 449-467`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Loyalty loop did not verify `lord.status == Some("active")` (`sect_politics.gd:3972-3978`), and `open_war_with_backer` returned `()` so callers stamped `loyalty_state = "rebelling"` even when war opening refused a fallen lord.
  2. *Sibling sweep:* Checked `politics_relations.rs` and `wars.rs::open_war_with_backer`.
  3. *Structural fix design:* Skip vassals whose `lord` is missing/inactive; have `open_war_with_backer` return `bool` and stamp `"rebelling"` ONLY when a rebellion war actually opened.

#### `RC3B-P2-04` `[REGRESSION]` — `on_stage_up_cached` passes `allow_synergy_ks = true`; `on_breakthrough_cached` omits `attune_npc_natal` and technique advancement
- **Sources:** `R7-N08-17`
- **Locations:** `v2/crates/sim-world/src/build_gen/generator.rs:456, 474-510`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 `on_stage_up_cached` passed `allow_synergy_ks = true` (oracle `build_generator.gd:3834` passes `false` on stage-up and reserves `true` for breakthroughs), and `on_breakthrough_cached` omitted `_advance_slotted_techniques` and `realm_index >= 2` Natal Treasure attunement (`build_generator.gd:4056-4069`).
  2. *Sibling sweep:* Checked `generator.rs` (`on_stage_up*`, `on_breakthrough*`).
  3. *Structural fix design:* Pass `false` in `on_stage_up_cached`, advance slotted technique layers on stage-up/breakthrough, and bind an equipped artifact as Natal Treasure when `realm_index >= 2 && p.natal_item_id.is_none()` in `on_breakthrough_cached`.

#### `RC3B-P2-05` `[PRE-EXISTING]` — `spawn_intake_people` writes `"M"`/`"F"` instead of canonical `"male"`/`"female"`
- **Sources:** `R7-N08-18`
- **Locations:** `v2/crates/sim-world/src/demographics/s2_intake.rs:459-466`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Hardcoded `"M"`/`"F"` while worldgen, hydration, `PersonRecord::gender`, and `sim-story` (`cast_life/arrivals.rs:342,485`) expect lowercase `"male"`/`"female"`.
  2. *Sibling sweep:* Swept all `gender:` writes across `sim-world`; only `s2_intake.rs` emits `"M"`/`"F"`.
  3. *Structural fix design:* Emit `"male"` / `"female"` in `s2_intake.rs:459-466`.

#### `RC3B-P2-06` `[REGRESSION]` — `npc_death_inner` hardcodes `defer_ht_estate = false`, leaves stale natal timing fields, and omits bereavement traits (`IC-W14-M2-05`)
- **Sources:** `R7-N08-19` (paired with `4B` `RC4B-P2-29` for `R7_C03-P2-2`)
- **Locations:** `v2/crates/sim-world/src/demographics/mod.rs:272-279, 336-341`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Post-`7e97463e8` changed `settle_death(..., true)` to `false` to avoid stranding money because `S10b` hadn't ported unused-estate re-settlement, making `_ht_heirless_estate` dead. Also only cleared `p.natal_item_id` (leaving 4 natal timing fields stale) and omitted bereavement traits on close survivors.
  2. *Sibling sweep:* Paired with `4B` `RC4B-P2-29` (`dynamic_ages_telemetry.rs` re-settles unused deferred estates at end of `S10b` so `dead_non_player_lt_nz == 0` holds!).
  3. *Structural fix design:* Pass `defer_ht_estate = !is_beast && realm_index >= 4 && req.cause_key != "old_age"` to `settle_death`, clear all 5 natal fields (`natal_item_id`, `natal_paused`, `natal_anchor_season`, `natal_base_seasons`, `natal_seasons`), and grant timed `"grieving"`/`"grudge"` traits (`npc_traits.gained`) to close living ties (`world_ticker_demographics.gd:315-355`).

#### `RC3B-P2-07` `[PRE-EXISTING]` — `run_s6_beasts` omits conserved NPC beast/colony seasonal feed upkeep and breeds colonies unconditionally past `breed_target`
- **Sources:** `R7-N08-20`
- **Locations:** `v2/crates/sim-world/src/demographics/beasts.rs:322-510`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Simplified `run_s6_beasts` skipped `BeastKeeper.npc_season` (`beast_keeper.gd:1794-1906`) `MoneyCause::CraftFuel` upkeep above `reserve_by_realm` for NPC beasts/colonies, and grew all `"breed"` colonies by `+10%` unconditionally without checking `breed_target` or excluding player colonies.
  2. *Sibling sweep:* Verified player beast upkeep is already handled in `sim-session/src/ticker/helpers_player.rs` (`RC5B-P1-11`).
  3. *Structural fix design:* Implement conserved NPC beast & non-dormant colony `MoneyCause::CraftFuel` upkeep strictly above `reserve_by_realm[r]`, honor `breed_target` caps on `"breed"` colonies, and exclude player-owned colonies from the simplified NPC `+10%` free breed path.

#### `RC3B-P2-08` `[PRE-EXISTING]` — `demographics/duels.rs` ignores `db.ratings` Elo, misses `Object`/`memorials` watch containers, and omits ADR-0017 replay fields
- **Sources:** `R7-N08-21`, merged `R7-H08-09`
- **Locations:** `v2/crates/sim-world/src/demographics/duels.rs:165-190, 269-296, 429-462`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Unprofiled duels always used power ratio even when `db.ratings` has Elo for both fighters; `is_duelist_watched` only checked `Value::Array` on `watchlist_npcs` and skipped `memorials`; `capture_spectator_replay` omitted `replay_kind`, `build_a`, `build_b`, `build_fp_a`, `build_fp_b`, and `cause_ref` (ADR-0017 Decision 4).
  2. *Sibling sweep:* Checked `pruning/events_auctions.rs:372` (handles both `Array` and `Object` watchlists).
  3. *Structural fix design:* Use Elo win probability (`expected_score`) from `db.ratings` when both fighters are rated and `combat` is `None`; handle both `Value::Array` and `Value::Object` + `memorials` in `is_duelist_watched`; populate all ADR-0017 Decision 4 replay descriptor fields.

#### `RC3B-P2-09` `[PRE-EXISTING]` — `sect.accepted_variants` is not normalized through `normalize_elem_id`
- **Sources:** `R7-N08-22`
- **Locations:** `v2/crates/sim-world/src/demographics/admission.rs:198, 246-248, 381`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `elements_of` normalized `lineage_elements`/`leans` via `normalize_elem_id`, but `sect.accepted_variants` was passed raw to `owned_purity`, failing on English variant tokens (`"Ice"`, `"Thunder"`, `"Chaos"`, `"Wind"`, `"Shadow"`).
  2. *Sibling sweep:* Audited all 3 sites in `admission.rs` (`L198`, `L246-248`, `L381`).
  3. *Structural fix design:* Add `accepted_variants_of(sect) -> Vec<String>` mapping via `normalize_elem_id` and use it at all 3 sites.

#### `RC3B-P2-10` `[REGRESSION]` — `mourning_until` overwrites longer cooldowns & ignores JSON floats; `add_pinned_checked` misses past-tie/spouse checks & `allow_taboo` on `su_do`
- **Sources:** `R7-N08-23`
- **Locations:** `v2/crates/sim-world/src/ties/families.rs:321`, `v2/crates/sim-world/src/ties/ties_pin.rs:159-172, 335-360, 629-637`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 mourning stamps overwrote `mourning_until = abs_season + 1` instead of `existing.max(abs_season + 1)` and parsed via `as_i64()` only (ignoring GDScript JSON floats like `4810.0`). `add_pinned_checked` omitted `has_past_tie` checks for `ket_nghia` and `past_ket_nghia`/`master_id`/`spouse_id` + `allow_taboo` on `su_do` (`ties.gd:760-778`).
  2. *Sibling sweep:* Audited both `families.rs` and `ties_pin.rs`.
  3. *Structural fix design:* Extract `read_season_i64(v: &Value) -> Option<i64>` (`as_i64().or_else(|| as_f64().map(|f| f as i64))`) and `stamp_mourning_until(p, until)` preserving `existing.max(until)`. Align `add_pinned_checked` guards with `ties.gd:760-778`.

#### `RC3B-P2-11` `[PRE-EXISTING]` — `build_gen/generator.rs` wipes map-encoded `person.capabilities` (`Value::Object`)
- **Sources:** `R7-H08-03`
- **Locations:** `v2/crates/sim-world/src/build_gen/generator.rs:125-134, 575-585`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Assumed `person.capabilities` is always `Value::Array`, silently discarding existing capabilities whenever a record uses map encoding (`{"3": true}`), unlike `natal_pause.rs:34-37` and `ephemeral_key.rs:334-341`.
  2. *Sibling sweep:* Audited `build_gen/**` for `capabilities` access.
  3. *Structural fix design:* Extract a shared `read_capability_ids(val: Option<&Value>) -> Vec<u32>` handling both `Value::Array` and `Value::Object` (`v == true`), and preserve all existing IDs in `apply_plan_to_person`.

#### `RC3B-P2-12` `[REGRESSION]` — `works_eval::place_work_order` creates `Value::Array` when `prov.buildings` is `None` (`IC-W14-M2-02`)
- **Sources:** `R7_C13-P2-9`
- **Locations:** `v2/crates/sim-world/src/sects/works_eval.rs:640-715`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* When `prov.buildings` was `None`, `place_work_order` fell through the `is_obj` branch and initialized `prov.buildings = Some(Value::Array(Vec::new()))`, breaking object-only readers (`views/fight_compile_sheet.rs:253`, `views/world.rs:440`).
  2. *Sibling sweep:* Audited `works_eval.rs` and `provinces/buildings.rs` (`normalize_buildings_map` already canonicalizes to `Value::Object`).
  3. *Structural fix design:* Initialize `None` as `Some(Value::Object(Map::new()))` (only taking the `Array` branch when `prov.buildings` is ALREADY a legacy `Some(Value::Array(_))`), keeping `prov.buildings` canonical `Value::Object` on all v2-created entries.

#### `RC3B-P2-13` `[PRE-EXISTING]` — Export `pub fn is_at_sect_seat_or_hall` SSOT for `join_sect` branch halls (`IC-W14-M2-04`)
- **Sources:** `R7_H20-04`
- **Locations:** `v2/crates/sim-world/src/sects/members.rs:82-105`, `v2/crates/sim-world/src/sects/mod.rs`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `place_accepts_sect_join` was private (`fn`), causing `sim-session/src/actions/sects.rs:39-52` to duplicate the location check without the `kind == "sect_hall" && holder == sect.id` branch-hall arm.
  2. *Sibling sweep:* Audited `sects/members.rs` and `sects/mod.rs`.
  3. *Structural fix design:* Expose `pub fn is_at_sect_seat_or_hall(db: &WorldDb, sect_id: SectId, loc: &str) -> bool` wrapping `place_accepts_sect_join` and re-export from `sects/mod.rs` for `5A` (`actions/sects.rs`).

#### `RC3B-P2-14` `[PRE-EXISTING]` — `atone_sect_expulsion` (`gd = None`) silently bypasses realm-scaled `min_fine`
- **Sources:** `R7-H08-04`
- **Locations:** `v2/crates/sim-world/src/sects/members.rs:486-555`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Guarded the `min_fine` check on `if gd.is_some()` even though `members_config_for(gd)` already loads the live cached `GameData` config (or defaults with `atonement_stone_cost_base = 500.0`), letting callers of the 4-arg `atone_sect_expulsion` clear expulsion for `0.0` stones.
  2. *Sibling sweep:* Checked `atone_sect_expulsion` and `atone_sect_expulsion_with_gd`.
  3. *Structural fix design:* Enforce `fine_stones + 1e-9 >= min_fine` uniformly from `mcfg` regardless of whether `gd` was explicitly passed.

### P3 (`13`)

#### `RC3B-P3-01` `[PRE-EXISTING]` — `record_s11_watch_retained` writes volatile metadata into persisted `db.world.extras`
- **Sources:** `R7-N08-25` | **Locations:** `v2/crates/sim-world/src/pruning/events_auctions_aux.rs:14-35`
- **Root-Cause Diagnosis:** (1) Persisted runtime diagnostic counter `events_count` into `db.world.extras["w_s11_watch_retained"]` instead of keeping it transient (`world_ticker.gd:2595-2656`). (2) Audited `pruning/events_auctions_aux.rs`. (3) Return watch-retained metrics in the `S11PruneReport` struct instead of mutating persisted `db.world.extras`.

#### `RC3B-P3-02` `[PRE-EXISTING]` — Dead prior-player `met_list` protection misses dead `p.is_player == true` records
- **Sources:** `R7-N08-26` | **Locations:** `v2/crates/sim-world/src/pruning/mod.rs:265-274`
- **Root-Cause Diagnosis:** (1) Checked only `extras["prior_player"|"prior_life"|"was_player"]`, missing legacy dead records marked `p.is_player == true && !p.alive && Some(pid) != player_id`. (2) Checked `pruning/mod.rs`. (3) Add `(!p.alive && p.is_player && Some(pid) != player_id)` to `is_prior`.

#### `RC3B-P3-03` `[PRE-EXISTING]` — `prune_expired_event_state` pacing key parsing matches bare non-piped keys
- **Sources:** `R7-N08-27` | **Locations:** `v2/crates/sim-world/src/pruning/events_auctions_aux.rs:138, 158`
- **Root-Cause Diagnosis:** (1) `k.split('|').next()` matches bare non-piped keys as person IDs (`world_ticker_pruning.gd:2151` requires `'|'` present). (2) Both lines in `events_auctions_aux.rs`. (3) Replace with `k.split_once('|').map_or("", |(p, _)| p)`.

#### `RC3B-P3-04` `[PRE-EXISTING]` — `write_soft` retrofits `outside_cap` onto pre-existing tie records
- **Sources:** `R7-N08-28` | **Locations:** `v2/crates/sim-world/src/ties/ties_ops.rs:638-643`
- **Root-Cause Diagnosis:** (1) Unconditionally called `add_outside_cap` on updates instead of only newly created tie records (`ties.gd:992-996`). (2) Checked `ties_ops.rs`. (3) Track `is_new` before `ensure_tie_record` and only set `outside_cap` when `is_new && req.outside_cap && next_s > 0`.

#### `RC3B-P3-05` `[PRE-EXISTING]` — `co_residing_with` relocation omits active-travel cleanup and stale-partner pruning
- **Sources:** `R7-N08-29` | **Locations:** `v2/crates/sim-world/src/ties/tie_tick.rs:444-458`
- **Root-Cause Diagnosis:** (1) Relocated co-residing spouse without clearing `agent["travel"]` (`tie_tick.gd:851`) and left stale `co_residing_with` when partner died or `dao_lu` was removed outside `end_part`. (2) Paired with `4B` `RC4B-P0-02`/`RC4B-P2-01`. (3) Clear `agent["travel"]` on relocation and prune `co_residing_with`/`co_residing` when `!has_pin(dao_lu)` or partner is dead.

#### `RC3B-P3-06` `[PRE-EXISTING]` — `leader_dial_pulls` reads unpopulated `extras` keys instead of `npc_traits.json` / doctrine pulls
- **Sources:** `R7-N08-30` | **Locations:** `v2/crates/sim-world/src/sects/politics_relations.rs:619-647`
- **Root-Cause Diagnosis:** (1) Read `leader.extras["sect_dial_pulls"]` and `s.extras["dial_when_thriving"]` (never written anywhere in `v2/`) instead of `npc_traits`/`sects_members` config. (2) Checked `politics_relations.rs`. (3) Resolve trait/doctrine dial pulls from cached `GameData` configs while preserving `extras` overrides.

#### `RC3B-P3-07` `[PRE-EXISTING]` — Duel traits `humbled`/`renowned` pushed to flat `p.traits` instead of typed `npc_traits.gained`
- **Sources:** `R7_C03-P3-2` | **Locations:** `v2/crates/sim-world/src/demographics/duels.rs:367-378`
- **Root-Cause Diagnosis:** (1) `held_traits` (`sim-rules/src/character/traits.rs`) ignores flat `p.traits` whenever typed `npc_traits` is present, making flat-pushed `"humbled"`/`"renowned"` inert. (2) Checked `duels.rs`. (3) Grant `"humbled"`/`"renowned"` into `p.npc_traits.gained` (with finite `expires` per `world_ticker.gd:1288-1289`) so `StatSheet` applies them and `S9_traits` expires them.

#### `RC3B-P3-08` `[PRE-EXISTING]` — `challenge_sect_head_with_cfg` clears `pending_head_succession` on defeat regardless of owner
- **Sources:** `R7-H08-06` | **Locations:** `v2/crates/sim-world/src/sects/succession_trial.rs:488-491`
- **Root-Cause Diagnosis:** (1) Public function accepts any `challenger_id`, so a third-party loss unconditionally erased another claimant's `pending_head_succession` window. (2) Checked `succession_trial.rs`. (3) Remove `pending_head_succession` only when its `player_id` is absent or matches `challenger_id`.

#### `RC3B-P3-09` `[REGRESSION]` — `end_part_inner` betrayal logging asymmetry and `news: part == "dao_lu"`
- **Sources:** `R7-H08-07` | **Locations:** `v2/crates/sim-world/src/ties/ties_pin.rs:442-492, 570-620`
- **Root-Cause Diagnosis:** (1) On `reason == "betrayed"`, `dao_lu` recorded only memory, `ket_nghia` only `life_ledger`, `su_do` neither; `news` checked `part == "dao_lu"` instead of `reason` (`ties.gd:34-47, 1180-1182`). (2) Checked `ties_pin.rs`. (3) Record betrayal memory/ledger consistently across all 3 pinned bonds and compute `news` from `reason` matching `ties.gd`.

#### `RC3B-P3-10` `[REGRESSION]` — `prune_old_events` archives full `ev.data` instead of v1's 23-key bounded projection
- **Sources:** `R7-H08-08` | **Locations:** `v2/crates/sim-world/src/pruning/events_auctions.rs:630-639`
- **Root-Cause Diagnosis:** (1) Cloned unbounded `ev.data` into up to 256 snapshots in `w_observer_state["archived_events"]`. (2) Checked `events_auctions.rs`. (3) Project only v1 `world_ticker_pruning.gd:1603-1635`'s 23 allowlisted keys and omit empty fields.

#### `RC3B-P3-11` `[REGRESSION]` — `game_data_cache_key` hashes `.len()` only for 5 combat/set tables
- **Sources:** `R7-H08-10` | **Locations:** `v2/crates/sim-world/src/build_gen/generator_cache.rs:255-259`
- **Root-Cause Diagnosis:** (1) Only hashed `.len()` of `combat_arts/effects/items/bases` and `items_sets` and omitted `items_cong_phap`/`named_items`/`dao_ways`. (2) Checked `generator_cache.rs`. (3) Hash keys + lengths of all referenced tables so same-length test/mod mutations never hit stale `BUILD_GEN_CACHE`.

#### `RC3B-P3-12` `[REGRESSION]` — Direct `fnv1a_32_str(...) % 4` violates ADR-0002 Decision 4 + `randi() % N` modulo bias sites
- **Sources:** `R7-H08-13` | **Locations:** `v2/crates/sim-world/src/sects/wars_log.rs:21, 85`, `demographics/beasts.rs:132,162,171-172`, `sects/politics_relations.rs:652`
- **Root-Cause Diagnosis:** (1) Power-of-two modulo on raw FNV-1a 32-bit hash violates ADR-0002 Decision 4 (zero high-bit avalanche on bit 0). (2) Note `sects/economy_treasury.rs:425,485,587,626,656` intentionally mirrors v1 `sect_economy.gd` RNG draws — leave those untouched for oracle stream parity. (3) Replace `wars_log.rs:21,85` with `GodotPcg32::keyed_str(...).rand_bounded(4)` and `beasts.rs`/`politics_relations.rs` `% N` with `rand_bounded`.

#### `RC3B-P3-13` `[PRE-EXISTING]` — `ActorClaims::cleanup_stale` expiry off-by-one (`<=` vs `<`) and missing `upsert_from_db` hydration API (`IC-W14-M1-03`)
- **Sources:** `R7-H09-P3-8`
- **Locations:** `v2/crates/sim-world/src/tick_ctx.rs:180-200`
- **Root-Cause Diagnosis:** (1) `ActorClaims::cleanup_stale` evicted `claim.expires_season <= current_season` while `sim-story/src/events/validator.rs:138` evicted `until_s < abs_season`, creating a 1-season split-brain between memory and `w_npc_arcs["actor_claims"]`. (2) Checked `tick_ctx.rs` and `validator.rs`. (3) Change `tick_ctx.rs:185` to `claim.expires_season < current_season` (matching `validator.rs:138` and v1 inclusive `until_season`) and add `pub fn upsert_from_db(&mut self, person_id: PersonId, owner: &str, expires_season: i64)` for `hydrate_claims_from_db`.

---

## 7. Sub-Lane `4A` — `sim-story` Events, Scripted, Cast-Life, `data_cache`, `story_facts` & `lib` (`42` RCs: `1 P0, 12 P1, 17 P2, 12 P3`)

### P0 (`1`)

#### `RC4A-P0-01` `[REGRESSION]` — Dead-NPC purse trap (`dead_person_balance > 0`), unnecessary `source: "sect"` LT burns/zeroed rewards, and off-screen NPC empty-market mint/burn
- **Sources:** `R7-N09-P0-01`
- **Locations:** `v2/crates/sim-story/src/events/effects_world.rs:255-280, 345-400`, `v2/crates/sim-story/src/events/mercy_perk.rs:100-132`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Post-`7e97463e8` payee routing in `resolve_payee_holder` (`effects_world.rs:384-391`) and `choose_mercy` (`mercy_perk.rs:107`) never verified `p.alive` before returning `Holder::Npc(pid)`. Across `119` live `other_purse`/`victim` effects (plus `allow_dead_other` templates and dead mercy-offer NPCs), stones transferred directly onto dead NPCs whose `settle_death` had already run — permanently trapping stones (`dead_non_player_lt_nz > 0`). Additionally, `source: "sect"` (`111` live effects) skipped `place.sect_id`/`place.holder`/market pool fallback (`event_resolver.gd:3674, 3721-3723`), burning charges or zeroing grants when `event.sect_id` was empty; and off-screen NPC pulses (`event.source == "npc"`) minted/burned even when `db.markets.is_empty()` (`event_resolver.gd:3415`).
  2. *Sibling sweep:* Audited all `db.ledger.{transfer,burn,mint}` call sites in `sim-story/src/events/**` and `scripted/**` (`mercy_perk.rs:107` had the exact same missing `p.alive` guard as `effects_world.rs:385`).
  3. *Structural fix design:* Extract `resolve_live_person_holder(db, pid) -> Option<Holder>` returning `Some(Holder::Player)` if `db.ledger.player_id() == Some(pid)`, `Some(Holder::Npc(pid))` ONLY when `db.people.get(pid).is_some_and(|p| p.alive)`, else `None` (falling back to local market `Holder::Pool`). Use it in both `resolve_payee_holder` and `choose_mercy`. In `source: "sect"`, resolve `event.sect_id` -> `place.sect_id` -> `place.holder` (active sect) -> local market `Holder::Pool`. In off-screen NPC pulses (`event.source == "npc"`), return `0.0` early when `db.markets.is_empty()`.
- **Mandatory Regression Test (`tests/wave14_4a_regressions.rs::rc4a_p0_01_event_and_mercy_stones_never_credit_dead_npc`):** Execute (a) `charge_event_stones` with `source: "other_purse"` targeting a dead `event.npc_id`; (b) `choose_mercy` ransom against a dead `offer.npc_id`; (c) `charge_event_stones` & `grant_event_stones` with `source: "sect"` and empty `event.sect_id` at a sect-held place; (d) off-screen NPC pulse with `db.markets` empty. Assert `dead_non_player_lt_nz == 0.0`, `ledger_gap == 0.0`, place/market pool receives conserved funds, and off-screen NPC pulse returns `0.0`.

### P1 (`12`)

#### `RC4A-P1-01` `[REGRESSION]` — Stealth completely ignored on all `49` live evade/hide stat checks (`hide: true` uses `flee_score`, raw `thien_phu` used instead of effective sheet)
- **Sources:** `R7-N09-P1-01`
- **Locations:** `v2/crates/sim-story/src/events/convert.rs:425-445`, `v2/crates/sim-story/src/events/resolver_checks.rs:80-150`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `convert_check` collapsed all 5 booleans (`evade`, `flee`, `hide`, `stealth`, `sneak`) into `evade_kind = "evade"`, while `derived_evade_bonus` only read `stealth` for `"hide"` and read `flee_score` for `"evade"`, ignoring `stealth` on all `48` `evade: true` checks and using `flee_score` on the `hide: true` check (`event_resolver.gd:516-565`). Also `resolver_checks.rs:94` skipped `derived_evade_bonus` when `evade_kind == "flee"` & `evade == false`, and `L84-86` read raw `inp.thien_phu` instead of `sheet.effective(...)`.
  2. *Sibling sweep:* Audited `convert.rs`, `resolver_checks.rs`, and `resolver.rs`.
  3. *Structural fix design:* Preserve exact kind in `convert_check`: `hide|stealth|sneak -> "hide"`, `flee -> "flee"`, `evade -> "evade"`. In `derived_evade_bonus`: `"hide"` -> `stealth * stealth_per`, `"flee"` -> `flee_score * flee_per`, `"evade"` -> `stealth * stealth_per + flee_score * flee_per` (triggered whenever `evade || !evade_kind.is_empty()`). Read effective stat-sheet values (`sheet.effective(stat)`) for `thien_phu` checks.
- **Mandatory Regression Test (`tests/wave14_4a_regressions.rs::rc4a_p1_01_evade_hide_checks_honor_stealth_and_effective_stats`):** Run `convert_check` + `evaluate_check` on `hide: true`, `flee: true`, and `evade: true` with a high-`stealth` / low-`flee_score` character + trait-buffed `thien_phu`; assert `hide` uses `stealth`, `flee` uses `flee_score`, `evade` adds both, and effective stat buffs apply.

#### `RC4A-P1-02` `[REGRESSION]` — `natal_sync.rs` undercounts extra artifact slots (`StoryFacts.rules` omits `dao_do_capabilities` & `character_attributes`, empty `SheetContext`), causing false natal bond pauses
- **Sources:** `R7-N09-P1-02`
- **Locations:** `v2/crates/sim-story/src/story_facts.rs:60-85`, `v2/crates/sim-story/src/cast_life/natal_sync.rs:47-108`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `StoryFacts::from_game_data` cloned only a subset of `GameData` fields into `StoryFacts.rules`, omitting `dao_do_capabilities` (Cap #2 `+1` slot & `+20%` `than_thuc`, Cap #3 `+1` slot) and `character_attributes` (`than_thuc_per_than_hon`). Simultaneously `natal_sync.rs:64-70` passed default empty Dao Do / Way / Mastery / Side-Tree / Cap #2 modifiers into `build_numeric`, undercounting `EXTRA` slots and falsely pausing Natal Treasure bonds on Kết Đan+ NPCs (`build_generator.gd:3489`).
  2. *Sibling sweep:* Audited `story_facts.rs` and `cast_life/natal_sync.rs` (compare `sim-world/src/build_gen/natal_pause.rs`, `RC3B-P2-01`).
  3. *Structural fix design:* Clone `dao_do_capabilities` and `character_attributes` (and Dao/Way/Mastery tables needed by `StatSheet`) into `StoryFacts.rules`, and delegate `natal_sync.rs` overflow evaluation to full combat stat-sheet context (including Cap #2/#3, Dao Do, Dao Ways, Masteries, and Side-Tree modifiers — or invoke `sim_world::build_gen::natal_pause::sync_natal_pause_cached` as SSOT).
- **Mandatory Regression Test (`tests/wave14_4a_regressions.rs::rc4a_p1_02_natal_sync_counts_cap2_cap3_and_dao_extra_slots`):** Build a Kết Đan NPC with Cap #2 + Cap #3 filling `realm_extra + 2` extra artifact slots including their Natal Treasure; run `tick_s8_natal_sync` with `StoryFacts::from_game_data(gd)`; assert `p.natal_paused != Some(true)` and bond tenure continues accruing.

#### `RC4A-P1-03` `[REGRESSION]` — Event-granted artifacts omit `ItemRecord.base` (unequippable in base slots), `build_piece` diagram grants fabricate broken stub items, and item failures omit `:empty`
- **Sources:** `R7-N09-P1-03` (also resolves `:empty` half of `R7-H09-P3-10`)
- **Locations:** `v2/crates/sim-story/src/events/effects_items.rs:256-310, 365-367, 437-525`, `v2/crates/sim-story/src/events/effects_apply.rs:716-728`, `v2/crates/sim-story/src/events/resolver.rs:297-315`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `grant_event_item` set `template_id` without populating `ItemRecord.base` (or named-item `base`/`grade`/`element`), causing `sim-rules/src/items/slots.rs:219` (`can_equip_in_slot`) to reject every event-granted artifact from base slots (`weapon`, `armour`, `ring`, `necklace`). `grant_build_piece` mapped `"diagram"|"diagram_manual"` to `kind = "diagram"`, which missed `pick_catalogue_id` and fell through to stub `template_id = "diagram"` (`L365`). Finally, `effects_apply.rs:716-728` omitted `"{effect_type}:empty"` lines and `resolver.rs:297-315` omitted item effect types from `promised_grants`.
  2. *Sibling sweep:* Audited `events/effects_items.rs`, `scripted/mutations.rs` (`RC4A-P2-09`), and `cast_life/scenario_effects.rs` (`RC4A-P2-10`) — all three share the root cause of ad-hoc `ItemRecord { ..default() }` construction without a shared factory helper.
  3. *Structural fix design:* Populate `base` (from `combat_items`/`items_artifacts`/`named_items` def) and named `grade`/`element`/`stats` in `grant_event_item`; map `"diagram"|"diagram_manual"` to canonical `"diagram_manual"` with a real `pick_catalogue_id` arm reading `crafting_diagrams` (returning `None` on catalogue miss rather than minting stub `"diagram"` items); emit `"{effect_type}:empty"` in `effects_apply.rs` and include item grants in `promised_grants` in `resolver.rs`.
- **Mandatory Regression Test (`tests/wave14_4a_regressions.rs::rc4a_p1_03_event_artifacts_set_base_and_build_piece_diagrams_valid`):** Grant (a) an event `artifact` -> assert `it.base.is_some()` and `sim_rules::items::slots::can_equip_in_slot` accepts it in its base slot; (b) `build_piece` with `pool: "diagram"` -> assert real `diagram_manual` template ID from `crafting_diagrams` (never stub `"diagram"`); (c) blocked unique drop -> emits `"{kind}:empty"` and triggers `empty_text` fallback.

#### `RC4A-P1-04` `[REGRESSION]` — Event `market_shock` without explicit `sect` shocks every market worldwide for 4 seasons instead of local market for 2 seasons (`61/88` live effects)
- **Sources:** `R7-N09-P1-04`, merged `R7-H09-P1-1`
- **Locations:** `v2/crates/sim-story/src/events/effects_apply.rs:407-415`, `v2/crates/sim-story/src/scripted/extra_mutations.rs:124-143, 187-196`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Post-`7e97463e8` delegated event `market_shock` straight to `scripted::apply_market_shock_val(db, payload, abs_season)`, where omitted `"sect"` means `only_mk = None` (global shock across all `mk:*` markets) and default duration is `4` seasons — whereas `61` of `88` authored event `market_shock` effects omit `"sect"`, expecting oracle `event_resolver.gd:2548-2557` local market (`market_sect_of(db, root.location_id)`) and default duration `2`.
  2. *Sibling sweep:* Checked both `events/effects_apply.rs:407` and `scripted/extra_mutations.rs:124` (scripted global world events intentionally allow omitted `"sect"` -> continental shock; event effects must default to local market).
  3. *Structural fix design:* Add `apply_market_shock_scoped(db, payload, abs_season, default_mk: Option<&str>, default_duration: i64)` in `scripted/extra_mutations.rs`. From `events/effects_apply.rs:407`, pass `default_mk = resolve_default_market_pool(db, &event.place_id)` and `default_duration = 2` (if no local market resolves and `"sect"` is empty, no-op rather than shocking all markets worldwide).
- **Mandatory Regression Test (`tests/wave14_4a_regressions.rs::rc4a_p1_04_event_market_shock_targets_local_market_for_2_seasons`):** Populate 2 markets (`mk:s1`, `mk:s2`) with player located in `s1`'s region; apply an event `market_shock` without `"sect"` or `"duration_seasons"`; assert ONLY `mk:s1` receives the shock with `expires == abs_season + 2` and `mk:s2` is untouched.

#### `RC4A-P1-05` `[PRE-EXISTING]` — Pacing storage schema split: `events/gates.rs` ignores imported v1 `event_meta["pacing"]` and leaks unpruned `flag:*|ev_*` & `meta["season_event_counts"]` (`IC-W14-M2-07`)
- **Sources:** `R7-N09-P1-05`
- **Locations:** `v2/crates/sim-story/src/events/gates.rs:152-265`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `events/gates.rs` stored once-per-world/life/cooldown/season counts in ad-hoc `flag:*|ev_{once,life,cd}_*` records and `meta["season_event_counts"]`, whereas oracle `event_store.gd`, M1's importer (`sim-state/src/import_tables.rs:663`), and `3B`'s pruner (`sim-world/src/pruning/events_auctions_aux.rs:131-214`) all use `db.event_store.meta["pacing"]` (`last_fired`, `fired_life`, `season_counts`). Imported v1 saves immediately re-fired one-shot events, and dead-NPC `ev_life_*` flags accumulated unboundedly.
  2. *Sibling sweep:* Audited all writers/readers of `ev_once_`, `ev_life_`, `ev_cd_`, and `season_event_counts` across `sim-story/src/events/**`.
  3. *Structural fix design:* Migrate `pacing_allows`, `mark_template_fired`, `season_event_count`, and `note_season_event` in `events/gates.rs` to read/write canonical `db.event_store.meta["pacing"]` (`last_fired["{root}|{id}"]`, `fired_life["{root}|{id}"]` / `fired_world["{id}"]`, `season_counts["{root}|{abs_season}"]`), keeping a read-only fallback on legacy `flag:*|ev_*` for existing v2 `.ttd2` saves.
- **Mandatory Regression Test (`tests/wave14_4a_regressions.rs::rc4a_p1_05_event_pacing_reads_and_writes_canonical_meta_pacing`):** Seed `db.event_store.meta["pacing"]` in v1 imported format with `fired_life` and `last_fired` cooldown entries; assert `pacing_allows` blocks re-firing, `mark_template_fired`/`note_season_event` write strictly into `meta["pacing"]` (zero new `flag:*|ev_*` rows), and `sim_world::pruning::events_auctions_aux::prune_expired_event_state` cleanly prunes expired entries.

#### `RC4A-P1-06` `[REGRESSION]` — Off-screen NPC event defects: queue deletion starves all NPC stories/follow-ups, lethal `khi_huyet_loss_pct` kills NPCs, and `relationship` corrupts player attitude
- **Sources:** `R7-N09-P1-06`, merged `R7-H09-P1-3`
- **Locations:** `v2/crates/sim-story/src/events/pulse.rs:682-734`, `v2/crates/sim-story/src/events/effects_apply.rs:161-190, 285-305`, `v2/crates/sim-story/src/events/validator.rs:550-585`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Post-`7e97463e8` `pulse.rs:724-733` added `q.retain(|item| item.root_id == player_s)` to stop queue leaks without ever draining non-player entries first, deleting every NPC follow-up (`ev_fu_rival_revenge_call`) and NPC-rooted story stage on the tick it was queued. Separately, `effects_apply.rs:173-189` called `npc_death` on off-screen NPC pulse vitality loss (oracle `event_resolver.gd:3449-3451` clamps to `max(0.1, v)`), and `L285-305` mutated `npc.attitude` (toward the player!) on `event.source == "npc"` instead of an NPC-NPC soft `friend`/`enmity` tie (`event_resolver.gd:3456-3470`).
  2. *Sibling sweep:* Audited `pulse.rs`, `validator.rs`, `engine_queue.rs`, and `effects_apply.rs`.
  3. *Structural fix design:* Before `q.retain`, drain due non-player `"followup"` and `"story"` queue entries off-screen via `auto_resolve_npc_event` (recording news/story progression and removing consumed followups/entries cleanly). In `effects_apply.rs`: when `event.source == "npc"`, clamp `khi_huyet_loss_pct` vitality to `>= 0.1` (never calling `npc_death`) and route `relationship` delta into an NPC-NPC `soft_friend`/`soft_enmity` tie op rather than `npc.attitude`.
- **Mandatory Regression Test (`tests/wave14_4a_regressions.rs::rc4a_p1_06_npc_queue_drains_and_offscreen_pulses_safe`):** (a) Queue an NPC follow-up (`root_id = p2`) and an active NPC story stage, run `tick_s8_event_engine` -> assert both drain and advance (not silently discarded); (b) resolve an `event.source == "npc"` event with `khi_huyet_loss_pct = 1.5` and `relationship = -30` -> assert NPC survives with `vitality >= 0.1` and `target.attitude` toward player is unchanged while NPC-NPC `soft_enmity` tie is enqueued.

#### `RC4A-P1-07` `[REGRESSION]` — Story stage & Stage-0 NPC binding swallows `bind_npc_tracked == None`, follow-up dequeue skips NPC binding & drops `story_instance_id`
- **Sources:** `R7-N09-P1-07`, merged `R7-H09-P2-10`
- **Locations:** `v2/crates/sim-story/src/events/engine_queue.rs:94-126, 200-238`, `v2/crates/sim-story/src/events/pulse_hooks.rs:84-126`, `v2/crates/sim-story/src/events/housekeeping.rs:106-114`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Both `engine_queue.rs:208-226` and `pulse_hooks.rs:86-107` wrapped `bind_npc_tracked` in `if let Some(bound) = ...` with NO `else` abort, so failed explicit NPC binding still materialized the stage with an empty/wrong `other_id` and permanently burned `srec.stage_fired = srec.stage` (`event_engine.gd:2063-2068`). Meanwhile, follow-up dequeue (`engine_queue.rs:94-126`) never called `bind_npc_tracked` when `other_id` was empty and `has_explicit_npc_spec(&tpl)` was true, and `housekeeping.rs:106-114` passed `story_instance_id: None` into `build_env` when checking follow-up conditions.
  2. *Sibling sweep:* Audited all 3 dequeue/materialization paths (`engine_queue.rs`, `pulse_hooks.rs`, `housekeeping.rs`).
  3. *Structural fix design:* Add `else { continue; }` (or `return None` in `preflight_stage0`) whenever `has_explicit_npc_spec(&tpl)` and `bind_npc_tracked` returns `None` (leaving `srec.stage_fired` untouched so the stage can retry next season). In `"followup"` dequeue, invoke `bind_npc_tracked` when `other_id.is_empty() && has_explicit_npc_spec(&tpl)` (aborting/deferring on `None`). In `housekeeping.rs:106-114`, resolve matching active story by `fu.chain_id` and pass its `story_instance_id` to `build_env`.
- **Mandatory Regression Test (`tests/wave14_4a_regressions.rs::rc4a_p1_07_failed_explicit_npc_bind_aborts_stage_and_followup_binds`):** (a) Dequeue a story stage requiring an explicit `npc` spec with zero matching NPCs -> assert stage does NOT materialize and `srec.stage_fired` stays unchanged; (b) dequeue a follow-up with empty `other_id` and explicit `npc` spec -> assert NPC is bound (or skipped on miss) and `housekeeping` sees story vars via `fu.chain_id`.

#### `RC4A-P1-08` `[REGRESSION]` — Dao Companion event eligibility omits base `attitude >= 60`, blocks player `tong_chu`/elderly player, and blocks on faded enmity
- **Sources:** `R7-N09-P1-08`
- **Locations:** `v2/crates/sim-story/src/events/materialize.rs:84, 124-187`, `v2/crates/sim-story/src/cast_life/marriages_rules.rs:314-319`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Post-`7e97463e8` `dao_lu_attainable_ok` gated `attitude >= 60` ONLY inside `if sect_policy == "sect_restricted"`, unlocking non-story `OfferDaoLu` choices at `attitude <= 0` in all `"open"` sects (`interaction_rules.gd:924-927`). `can_pair_dao_lu_ex` checked `is_elderly_visage` and `is_high_rank_or_celibate_blocked` on BOTH `root` and `other`, locking out players who become `tong_chu` or elderly (`interaction_rules.gd:790, 899, 1018` applies those NPC-only rules only to non-player targets). And enmity checks (`materialize.rs:148`, `marriages_rules.rs:314`) omitted `soft_s > 0`.
  2. *Sibling sweep:* Checked both `events/materialize.rs` and `cast_life/marriages_rules.rs` (`soft_s > 0` fixed in both; kin children slices fixed with `RC4A-P1-10`).
  3. *Structural fix design:* Always require `att >= 60 + restricted_bonus` for non-story `dao_lu` offers (`restricted_bonus = 10` when `sect_restricted`, else `0`). Apply `is_elderly_visage` and `CLOSED_HIGH_RANKS` (`tong_chu`/`thai_thuong`/`pho_tong_chu`) strictly to non-player participants (keep celibacy vow check on both). Require `t.soft_s > 0` before treating `soft.kind == "enmity"` as active.
- **Mandatory Regression Test (`tests/wave14_4a_regressions.rs::rc4a_p1_08_dao_lu_event_gate_attitude_player_head_and_faded_enmity`):** Verify (a) open-sect NPC with `attitude = 20` fails `dao_lu_attainable_ok`, passes at `60`; (b) player with `sect_rank = "tong_chu"` and elderly visage CAN pair with eligible NPC; (c) expired enmity (`soft.kind = "enmity"`, `soft_s = 0`) does NOT block pairing.

#### `RC4A-P1-09` `[REGRESSION]` — Courtship & scenario actor claims never persisted to `w_npc_arcs.actor_claims`, courtships ignore persisted claims, and cap skips stale claim release (`IC-W14-M1-03`)
- **Sources:** `R7-N09-P1-09`
- **Locations:** `v2/crates/sim-story/src/cast_life/courtship.rs:41, 95, 195-210`, `v2/crates/sim-story/src/cast_life/scenarios.rs:313-315`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `courtship.rs` and `scenarios.rs` wrote claims ONLY into in-memory `ActorClaims` (never mirroring into `w_npc_arcs["actor_claims"]`), and `courtship.rs:95` checked only in-memory `claims.is_claimed` while `S8_marriages` (`marriages.rs:163`) checked ONLY `w_npc_arcs["actor_claims"]` — creating complete mutual blindness across systems and save/load. Moreover, `courtship.rs:41` short-circuited on `advanced_ids.len() >= max_court` before releasing stale claims on interrupted `stage > 0` arcs.
  2. *Sibling sweep:* Audited `courtship.rs`, `scenarios.rs`, `scripted/world_ops.rs:459` (`RC4A-P2-07`), and `cast_life/marriages.rs`.
  3. *Structural fix design:* Add shared persisted+in-memory claim helpers in `events/validator.rs` (`is_actor_claimed_synced`, `try_claim_actor_synced`, `release_actor_claim_synced`) writing canonical `{"owner", "ref_id", "until_season"}` into `w_npc_arcs["actor_claims"]` AND `ActorClaims` atomically. Call them in `courtship.rs`, `scenarios.rs`, and `scripted/world_ops.rs`. In `courtship.rs`, run stale-claim cleanup for interrupted `stage > 0` arcs BEFORE the `advanced_ids.len() >= max_court` guard.
- **Mandatory Regression Test (`tests/wave14_4a_regressions.rs::rc4a_p1_09_courtship_and_scenario_claims_sync_with_db_and_release_past_cap`):** (a) Seed persisted `w_npc_arcs["actor_claims"]` for `pa` -> assert `tick_courtships` skips `pa`; (b) advance a courtship/scenario -> assert `w_npc_arcs["actor_claims"]` contains canonical entries visible to `S8_marriages`; (c) hit `max_court` cap while another `stage > 0` courtship is interrupted -> assert its stale claims are still released.

#### `RC4A-P1-10` `[REGRESSION]` — Procedural marriages (`S8_marriages`) pair warring-sect enemies, treat genderless NPCs as male, ignore config knobs, leave stale `"married"` widows, and pass empty children slices
- **Sources:** `R7-N09-P1-10`
- **Locations:** `v2/crates/sim-story/src/cast_life/marriages.rs:180-183, 230-270, 323-355`, `v2/crates/sim-story/src/cast_life/marriages_rules.rs:206-322`, `v2/crates/sim-story/src/events/materialize.rs:84`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 broadened procedural matching from oracle's same-sect+same-place bucket (`world_ticker_demographics.gd:1270`) to `same_loc || same_sect || same_region` without adding `are_sects_at_war(db, sa, sb)` rejection; treated `None`/unknown gender as male via `!is_female`; hardcoded age/realm/gap constants instead of reading `marriage_cfg`; omitted stale `"married"` widow recovery (`world_ticker_demographics.gd:1221-1224`); and passed `&[], &[]` for children slices into `shares_kin_relation`.
  2. *Sibling sweep:* Audited `marriages.rs`, `marriages_rules.rs` (`are_sects_at_war` also fixed in `RC4A-P3-10`), and `events/materialize.rs:84`.
  3. *Structural fix design:* Add explicit `is_male`/`is_female` (skipping unknown/empty gender); reject pairs whose sects are at war (`are_sects_at_war`) inside `can_pair_marry_ex`; read `proc_min_age`, `proc_max_realm_gap`, and `proc_max_age_gap` from `marriage_cfg`; recover stale `marital_status == "married"` with empty `spouse_id` and no living `dao_lu` tie to `"widowed_open"`; populate real `children_of(db, a)` / `children_of(db, b)` slices for `shares_kin_relation` in both `marriages_rules.rs` and `materialize.rs`.
- **Mandatory Regression Test (`tests/wave14_4a_regressions.rs::rc4a_p1_10_procedural_marriages_block_warring_sects_genderless_and_recover_widows`):** Verify (a) warring-sect opposite-sex pair at same place is rejected; (b) `gender: None` NPC is never paired; (c) stale `marital_status == "married"` with `spouse_id: None` and no `dao_lu` recovers to `"widowed_open"`; (d) parent-child via `children_of` (without `parent_id`) is blocked by `shares_kin_relation`.

#### `RC4A-P1-11` `[REGRESSION]` — Blocked scripted `royal_marriage` drops diplomatic pact fallback on all `12/12` live branches, leaks partial pre-check mutations & `clear_world_flags`, and ignores blocked `ties_add` `dao_lu`
- **Sources:** `R7-N09-P1-11`, merged `R7-H09-P1-2`, `R7-H09-P2-6`
- **Locations:** `v2/crates/sim-story/src/scripted/world_ops.rs:323-388`, `v2/crates/sim-story/src/scripted/mod.rs:236-325`, `v2/crates/sim-story/src/scripted/mutations.rs:157-174, 479-495`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* None of the `12` `royal_marriage` branches in `world_scripted_events.json` (`swe_geo_19..22`) author a `pact_fallback` key, so gating diplomatic `end_war`/`pact`/grudge relief on `if !has_pact_fallback { continue; }` broke diplomatic fallbacks on 100% of live dynastic weddings (`scripted_world_events.gd:1278-1356` ALWAYS executes diplomatic pact/end-war fallback when `sid_a != "" && sid_b != ""`, recording `:pact_only` + pact chronicle). Furthermore, `mod.rs:236-248` and `mutations.rs:157-295` mutated treasuries, loyalty, and `clear_world_flags` BEFORE checking marriage eligibility, and `apply_ties_add` did not propagate `marriage_blocked` when `dao_lu` failed `can_pair_marry_ex`.
  2. *Sibling sweep:* Audited `scripted/{mod,mutations,world_ops}.rs` (dead `:marriage_blocked` branch at `mod.rs:446` also cleaned up in `RC4A-P3-12`).
  3. *Structural fix design:* Pre-check `royal_marriage` and `ties_add(dao_lu)` eligibility BEFORE executing `clear_world_flags`, `set_world_flags`, or branch mutations. When a `royal_marriage` is blocked: if `sid_a` and `sid_b` are both active sects (even without an authored `pact_fallback` key), ALWAYS execute diplomatic war-end + `pact` + attitude/grudge relief (`-25.0`), publish pact-only chronicle/news, and record `"{branch_id}:pact_only"`; if no diplomatic fallback applies, abort cleanly BEFORE mutating treasuries or `clear_world_flags` and record `"{branch_id}:marriage_blocked"`. Propagate `marriage_blocked` from `apply_ties_add` for blocked `dao_lu`.
- **Mandatory Regression Test (`tests/wave14_4a_regressions.rs::rc4a_p1_11_blocked_royal_marriage_applies_pact_fallback_and_withholds_partial_mutations`):** Run a `swe_geo_19`-shaped `royal_marriage` (no `pact_fallback` key) when bride is already married to player -> assert (a) no wedding tie created, (b) sects end war + establish `"pact"` + grudge `-25` + record `":pact_only"`; (c) when no active sects exist for pact fallback, assert `clear_world_flags` and `sect_treasury_delta` are NOT leaked and `":marriage_blocked"` is recorded.

#### `RC4A-P1-12` `[REGRESSION]` — Story anchor `"other"` vs cameo `"npc"` mismatch across `npc_dao_awaken` (`207` uses), `relationship` (`38` uses), `set_npc_flag`, and `kill_npc`
- **Sources:** `R7-H09-P1-4`, merged `R7-N09-P2-03`
- **Locations:** `v2/crates/sim-story/src/events/effects_apply.rs:285-305, 640-672`, `v2/crates/sim-story/src/events/effects_world.rs:36-46, 580-615, 635-657`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Post-`7e97463e8` added `event.story_anchor_id` and `resolve_event_scope` (`effects_world.rs:36-46`), but 4 effect handlers bypassed `resolve_event_scope` and read `event.npc_id` directly (`relationship` explicitly discarded `"other"` in `.filter(...)` at `effects_apply.rs:294`!), causing `245+` authored story effects to awaken/mutate/flag/kill a stage cameo NPC instead of the story anchor (`event_resolver.gd:3681-3688`).
  2. *Sibling sweep:* Swept all references to `event.npc_id` across `events/effects_*.rs`; all 4 bypassing handlers identified.
  3. *Structural fix design:* Route `relationship`, `npc_dao_awaken`, `set_npc_flag`, and `kill_npc` through `resolve_event_scope(event, scope_or_npc_token)` so `"other"` resolves `event.story_anchor_id` (falling back to `event.npc_id` only if empty), while `"event_npc" | "npc"` resolves `event.npc_id`.
- **Mandatory Regression Test (`tests/wave14_4a_regressions.rs::rc4a_p1_12_other_scope_targets_story_anchor_not_cameo`):** Materialize a story event with `story_anchor_id = "p10"` and cameo `npc_id = "p20"`; resolve `relationship { npc: "other", amount: 15 }`, `npc_dao_awaken { scope: "other" }`, `set_npc_flag { scope: "other" }`, and `kill_npc { scope: "other" }`; assert `p10` receives all 4 effects and cameo `p20` is untouched.

### P2 (`17`)

#### `RC4A-P2-01` `[REGRESSION]` — `data_cache::merge_snapshot` wipes `prev.facts` on partial `GameData` install, and `build_snapshot`/`TemplateLibrary::from_game_data` ignore `gd.templates_released`
- **Sources:** `R7-N09-P2-01` | **Locations:** `v2/crates/sim-story/src/data_cache.rs:116, 166-221, 242-264`, `v2/crates/sim-story/src/events/stories.rs:495-499`
- **Root-Cause Diagnosis:** (1) `merge_snapshot` overwrote the entire `out.facts` struct whenever any 1 of 9 `StoryFacts` inputs was non-empty, wiping the other 8; `build_snapshot` and `TemplateLibrary::from_game_data` ignored `gd.templates_released`, returning emptied snapshots/libraries post-release. (2) Audited `data_cache.rs` and `events/stories.rs`. (3) Merge `StoryFacts` field-by-field inside `merge_snapshot` (preserving non-empty sub-tables from `prev.facts`); when `gd.templates_released` is true, return existing cached snapshot/templates instead of rebuilding empty ones.

#### `RC4A-P2-02` `[REGRESSION]` — `HookGatePayload` unreachable from hook dispatch entrypoints, deferred `"hook"` breaks queue priority & uses stale year, and hook stories starve alphabetically
- **Sources:** `R7-N09-P2-02` | **Locations:** `v2/crates/sim-story/src/events/pulse.rs:285-296, 552, 588-611`, `events/engine_queue.rs:126-153`, `events/mod.rs`
- **Root-Cause Diagnosis:** (1) `raise_hook_with_payload` was unexported; `engine_queue.rs:131` mixed stale `entry.year`/`entry.season` with live `abs_season` and reloaded `items` unsorted after a miss (breaking `PRIO_STORY > PRIO_FOLLOWUP > PRIO_HOOK`); `pulse.rs:552` picked hook stories by alphabetical `a.id` instead of specificity-tiered keyed RNG (`event_engine.gd:1889-1938`). (2) Audited `pulse.rs`, `engine_queue.rs`, `events/mod.rs`. (3) Re-export `raise_hook_with_payload`, carry optional payload on `QueuedEvent`, derive `year`/`season` from `abs_season` (or caller `year`/`season`), re-sort reloaded `items` by priority, and pick among equal-priority hook stories via keyed RNG.

#### `RC4A-P2-03` `[REGRESSION]` — Story `on_scope_death` reads stale local `srec` clone, bypassing `wait_seasons`
- **Sources:** `R7-N09-P2-04` | **Locations:** `v2/crates/sim-story/src/events/housekeeping.rs:175-222`
- **Root-Cause Diagnosis:** (1) Line 180 wrote `stage_entered_season = abs_season` to `db.event_store.stories`, but line 215 read `srec.extras` from the pre-mutation local clone, immediately firing death-transition stages regardless of `wait_seasons`. (2) Checked `housekeeping.rs`. (3) Update `srec.extras.insert("stage_entered_season", ...)` alongside the DB write (or track `let mut entered = ...`).

#### `RC4A-P2-04` `[REGRESSION]` — `has_flag_active` ignores `people.flags`/`interaction_flags`, and `apply_mercy_action("spare")` writes `spared_by` only to `interaction_flags`
- **Sources:** `R7-N09-P2-05` | **Locations:** `v2/crates/sim-story/src/events/conditions.rs:208-235`, `events/mercy_perk.rs:195-211`
- **Root-Cause Diagnosis:** (1) `apply_mercy_action("spare")` wrote `spared_by` only to `p.interaction_flags` while `has_flag_active` checked ONLY `db.event_store` (`event_store.gd:136-143`, `event_resolver.gd:1046`). (2) Audited `conditions.rs` and `mercy_perk.rs`. (3) Write `spared_by` to BOTH `EventStore` and `p.interaction_flags` in `apply_mercy_action`, and fall back to `p.flags`/`p.interaction_flags` in `has_flag_active` for person-scoped flags.

#### `RC4A-P2-05` `[PRE-EXISTING]` — `arrivals.rs` deduplication ignores persisted `state["arrivals"]` map (duplicate spawn risk on v1 saves)
- **Sources:** `R7-N09-P2-06` | **Locations:** `v2/crates/sim-story/src/cast_life/arrivals.rs:364-379`
- **Root-Cause Diagnosis:** (1) Checked only `state["arrived_featured"]` and live `db.people`, missing v1 `state["arrivals"]` (`cast_life_engine.gd:563`), so pruned dead featured cast on imported v1 saves re-spawned. (2) Checked `arrivals.rs`. (3) Also check `state.get("arrivals").and_then(Value::as_object).is_some_and(|m| m.contains_key(&arr.cast_key))` and record new arrivals into both `arrived_featured` and `arrivals`.

#### `RC4A-P2-06` `[REGRESSION]` — `scenario_match.rs` `same_region` passes unrelated candidates when `a0` has no region
- **Sources:** `R7-N09-P2-07`, merged `R7-H09-P3-7` | **Locations:** `v2/crates/sim-story/src/cast_life/scenario_match.rs:347-363, 709-731`
- **Root-Cause Diagnosis:** (1) `if let Some((r0, _)) = place_region_info(a0.location_id)` silently skipped the check when `r0` was `None`, letting any continent-wide candidate satisfy `same_region` (`cast_life_engine.gd:1808-1814` falls back to `cand.location_id == a0.location_id`). (2) Checked both `slot_matches_pair_no_tie` and `pick_remaining_slots`. (3) Fall back to `pc.location_id.is_some() && pc.location_id == a0.location_id` whenever `place_region_info(a0.location_id)` is `None`.

#### `RC4A-P2-07` `[REGRESSION]` — `apply_technique_dissemination` ignores persisted `w_npc_arcs.actor_claims` (`51` live events)
- **Sources:** `R7-N09-P2-08` | **Locations:** `v2/crates/sim-story/src/scripted/world_ops.rs:455-465`
- **Root-Cause Diagnosis:** (1) Checked only in-memory `claims.is_claimed` instead of `is_actor_claimed_synced` (unlike `scripted/actors.rs:144`). (2) Audited `scripted/world_ops.rs` and `scripted/actors.rs`. (3) Use shared `is_actor_claimed_synced(db, claims, pid, Some(claim_ref))` (`RC4A-P1-09`).

#### `RC4A-P2-08` `[REGRESSION]` — Event budget & binding gaps: missing non-story follow-up chain budget, `tu_vi` cap, single-event fixed-stone cap, and `"existing_any"` NPC relocation
- **Sources:** `R7-N09-P2-09` | **Locations:** `v2/crates/sim-story/src/events/effects_world.rs:133-234`, `events/resolver.rs:515-545, 643-660`, `events/binding.rs:112-130`
- **Root-Cause Diagnosis:** (1) Budget helpers returned unbounded whenever `event.story_instance_id.is_empty()` (omitting non-story chain budgets, `tu_vi` cap, and single-event `event_cap` on fixed `StonesDelta`, plus `resolver.rs:647` leaving `chain_id` empty); `binding.rs:112-130` did not relocate `"existing_any"` NPCs to `event.place_id` (`event_template_source.gd:2150-2162`). (2) Audited `effects_world.rs`, `resolver.rs`, `binding.rs`. (3) Track non-story chain IDs & budgets (`m_chain`, `chain_items_max`, `tu_vi` cap, single-event `event_cap`) keyed by `story_instance_id` or `chain_id`, and relocate `"existing_any"` bound NPCs to `event.place_id` (clearing any in-flight travel).

#### `RC4A-P2-09` `[PRE-EXISTING]` — `grant_scripted_gear` omits stats/affixes, hardcodes `value: 150.0`, skips `artifact_base` check, and ignores `"named"` (`160` authored mutations)
- **Sources:** `R7-H09-P2-1` | **Locations:** `v2/crates/sim-story/src/scripted/mutations.rs:423-448`
- **Root-Cause Diagnosis:** (1) Constructed bare `ItemRecord { value: Some(150.0), ..default() }` without resolving `named` items, validating `artifact_base`, or computing tier/grade-scaled `attack`/`defense`/`value`/affixes (`scripted_world_events.gd:1735-1755`). (2) Sibling of `RC4A-P2-10` and `RC4A-P1-03`. (3) Share one `build_authored_artifact_item(gd, rng, iid, owner, spec)` helper across `scripted/mutations.rs` and `cast_life/scenario_effects.rs` that hydrates named items from `gd.named_items`, validates `base` against `gd.combat_bases`/`gd.items_artifacts`, and generates real stats/affixes/value.

#### `RC4A-P2-10` `[REGRESSION]` — `cast_life` `scenario_effects` `grant_gear` omits stats/affixes, hardcodes `value: 120.0`, and omits named-item stats (`22` authored entries)
- **Sources:** `R7-H09-P2-2` | **Locations:** `v2/crates/sim-story/src/cast_life/scenario_effects.rs:142-175`
- **Root-Cause Diagnosis:** (1) Same root cause as `RC4A-P2-09`: bare `ItemRecord` with hardcoded `value: 120.0` and zero stats/affixes. (2) Sibling of `RC4A-P2-09`. (3) Delegate to the shared `build_authored_artifact_item` helper introduced in `RC4A-P2-09`.

#### `RC4A-P2-11` `[REGRESSION]` — `scripted` `great_project_start` bypasses catalog validation, active-sect/province collision checks, and hardcodes `target_cost: 20_000.0` (`33` authored entries)
- **Sources:** `R7-H09-P2-3` | **Locations:** `v2/crates/sim-story/src/scripted/world_ops.rs:122-179`
- **Root-Cause Diagnosis:** (1) Inserted `GreatProjectRecord` directly into `db.great_projects` with hardcoded `20_000.0` without checking `great_projects.json` kind validity, `sect.status == "active"`, or existing active work in the province (`great_projects_sim.gd:692-765`). (2) Audited `scripted/world_ops.rs`. (3) Validate `kind` against `gd.great_projects`, require active `founder_sect_id` (if sect-funded) and no active project collision in the province, and compute stage-1 `target_cost`/`build_seasons` from `sim_world::provinces::great_projects`.

#### `RC4A-P2-12` `[REGRESSION]` — `scripted` `realm`/`stage` upgrade leaves `lifespan` and `max_tu_vi` unchanged and writes dead key `tu_vi_cap_dirty` (`250`/`264` mutations)
- **Sources:** `R7-H09-P2-4` | **Locations:** `v2/crates/sim-story/src/scripted/mutations.rs:202-218`
- **Root-Cause Diagnosis:** (1) Wrote `p.extras["tu_vi_cap_dirty"] = true` (0 readers across `v2/crates/`) instead of immediately recomputing `p.lifespan` and `p.max_tu_vi` from `gd.realms` (`scripted_world_events.gd:787-796`). (2) Checked `scripted/mutations.rs` and `cast_life/arrivals.rs` (`RC4A-P2-16`). (3) Recompute and assign `p.lifespan` (`realm_lifespan(target_r) + p.lifespan_bonus`) and `p.max_tu_vi` directly (removing dead `tu_vi_cap_dirty`).

#### `RC4A-P2-13` `[PRE-EXISTING]` — `scripted` `set_coping` bypasses `NpcTraits` rules and forces `expires: -1, hardened: true` (`IC-W14-M2-06`)
- **Sources:** `R7-H09-P2-5` | **Locations:** `v2/crates/sim-story/src/scripted/mutations.rs:289-299`
- **Root-Cause Diagnosis:** (1) Hardcoded permanent `expires: -1, hardened: true` instead of finite coping duration/refresh semantics (`scripted_world_events.gd:832-840`), preventing `5B`'s `S9_traits` from ever expiring scripted coping traits. (2) Paired with M3 `5B` `R7_C03-P2-3`. (3) Use a shared `grant_coping_trait(p, gd, coping_id, abs_season)` helper honoring `traits.json` duration/refusal/refresh thresholds (`hardened` only after refresh cap).

#### `RC4A-P2-14` `[REGRESSION]` — `scripted/actors.rs` sequential fallback collides with later live `required_cast` & `apply_sect_war_end` leaves stale `truce` entry on `"pact"`
- **Sources:** `R7-H09-P2-7`, merged `R7-N09-P3-03` | **Locations:** `v2/crates/sim-story/src/scripted/actors.rs:92-175`, `v2/crates/sim-story/src/scripted/extra_mutations.rs:367-377`
- **Root-Cause Diagnosis:** (1) Single-pass actor resolution let slot 0's fallback pick slot 1's still-unresolved living `required_cast` actor (`scripted_world_events.gd:490-545` binds all live required actors FIRST, then resolves fallbacks); `apply_sect_war_end` left pre-existing `s.truce[dst]` intact when transitioning to `"pact"` with `truce_seasons == 0`. (2) Checked `scripted/actors.rs` and `extra_mutations.rs`. (3) Two-pass resolution in `resolve_scripted_actors` (pass 1 reserves all living required cast; pass 2 fills missing slots excluding all reserved IDs), and always remove `s.truce[dst]` when `rel == "pact"` in `apply_sect_war_end`.

#### `RC4A-P2-15` `[REGRESSION]` — `scripted` chronicle logging attaches all `actors` without name-presence guard and omits `places` and sect IDs in `people`
- **Sources:** `R7-H09-P2-8` | **Locations:** `v2/crates/sim-story/src/scripted/mod.rs:402-421`
- **Root-Cause Diagnosis:** (1) Attached every actor in `actors` to `EventRecord.people` even for sect-only announcements, polluting NPC biographies, while leaving `EventRecord.places` empty when `chronicle.place` was authored (`scripted_world_events.gd:1895-1925`). (2) Checked `scripted/mod.rs`. (3) Port `_person_named_in_chronicle` name-presence guard for `EventRecord.people`, include authored sect IDs in `people`, and populate `EventRecord.places` from `chronicle.place`.

#### `RC4A-P2-16` `[REGRESSION]` — `cast_life/arrivals.rs` spawns bare `PersonRecord` without `techniques`, `lifespan`, `max_tu_vi`, or `gained` traits (`16` timed arrivals)
- **Sources:** `R7-H09-P2-9` | **Locations:** `v2/crates/sim-story/src/cast_life/arrivals.rs:408-460`
- **Root-Cause Diagnosis:** (1) Computed only synthetic `power` formula on arrival without hydrating `lifespan`, `max_tu_vi`, starter/authored `techniques`, or `gained` traits (`cast_life_engine.gd:746-816`). (2) Sibling of `RC4A-P2-12`. (3) Hydrate `lifespan`, `max_tu_vi`, `techniques`, and `gained` traits from `arr` + `StoryFacts.rules` on spawn (and invoke `build_gen` if `techniques` is empty).

#### `RC4A-P2-17` `[PRE-EXISTING]` — Event `clue` effect ignores `payload.region_id` (`14/97` authored uses) and skips rumor/map-knowledge integration
- **Sources:** `R7-H09-P2-11` | **Locations:** `v2/crates/sim-story/src/events/effects_apply.rs:484-505`
- **Root-Cause Diagnosis:** (1) Wrote only `clue_{kind}_{template_id}` flag + memory without storing `region_id` or appending a structured clue record for player discovery (`event_resolver.gd:2583-2595`). (2) Checked `effects_apply.rs`. (3) Store structured `{kind, template_id, region_id, place_id, season}` on the flag value AND mirror into `db.world.extras["pending_event_clues"]` / player clue metadata when `region_id` is present.

### P3 (`12`)

#### `RC4A-P3-01` `[REGRESSION]` — `events/gates.rs` `weight_mods` clamps zero/negative factors up to `0.1x` instead of vetoing to `0.0`
- **Sources:** `R7-N09-P3-01` | **Locations:** `v2/crates/sim-story/src/events/gates.rs:513-525`
- **Root-Cause Diagnosis:** (1) `w.clamp(tpl.weight * lo, tpl.weight * hi)` with `lo = 0.1` overrode `factor <= 0.0` vetoes (`event_conditions.gd:536-539`). (2) Checked `gates.rs`. (3) Return `0.0` immediately when any matching `weight_mod` has `m.factor <= 0.0`.

#### `RC4A-P3-02` `[REGRESSION]` — `events/conditions_custom.rs` scope/state gaps (`linh_thach_min`, `event_logged_within` place scope, `player_has_way` states)
- **Sources:** `R7-N09-P3-02` | **Locations:** `v2/crates/sim-story/src/events/conditions_custom.rs:179, 625-689`
- **Root-Cause Diagnosis:** (1) `linh_thach_min` ignored `scope`; `eval_event_logged` ignored `e.places` for `"place"` scope; `player_has_way` only checked `"glimpsed"`. (2) Audited `conditions_custom.rs`. (3) Respect `scope` (`other`/`npc`/`sect`) in `linh_thach_min`, match `e.places` for `"place"` scope in `eval_event_logged`, and check full way state (`"glimpsed"|"opened"|"deep"|"mastered"`) in `player_has_way`.

#### `RC4A-P3-03` `[REGRESSION]` — `story_facts::abs_season_of_db` returns relative `season` when `season < 4 && season_i.is_some()` & `sect_loyalty` omits `event.sect_id`/`root.sect_id` fallback
- **Sources:** `R7-N09-P3-04`, merged `R7-H09-P3-9` | **Locations:** `v2/crates/sim-story/src/story_facts.rs:598-613`, `events/effects_apply.rs:382-390`
- **Root-Cause Diagnosis:** (1) Arm `(Some(s), Some(_)) => s.max(0)` misread relative `season < 4` alongside `year > 0`; `sect_loyalty` dropped updates when `payload.sect` was empty. (2) Audited `story_facts.rs` and `effects_apply.rs`. (3) Return `s.max(0)` only when `s >= SEASONS_PER_YEAR || year <= 0`, else `year * SEASONS_PER_YEAR + si.clamp(0, 3)`; fall back to `event.sect_id` / `root.sect_id` in `sect_loyalty`.

#### `RC4A-P3-04` `[REGRESSION]` — `scenario_match.rs` hardcodes `once_per_pair = false` (`IC-W14-M2-07`)
- **Sources:** `R7-N09-P3-05` | **Locations:** `v2/crates/sim-story/src/cast_life/scenario_match.rs:552-562`
- **Root-Cause Diagnosis:** (1) `CastLifeScenarioDef` lacked `once_per_pair`, so `scenario_match.rs` always populated `repeat_fallback`. (2) Paired with M1 `1A` adding `pub once_per_pair: bool` to `CastLifeScenarioDef` (`#198`). (3) Skip `repeat_fallback` whenever `sctx.sc.once_per_pair` is `true` (`cast_life_engine.gd:1656`).

#### `RC4A-P3-05` `[REGRESSION]` — `grant_or_upgrade_tech` creates empty `PersonTechRecord { def: None }` when `tech_id` is absent from templates
- **Sources:** `R7-H09-P3-1` | **Locations:** `v2/crates/sim-story/src/scripted/world_ops.rs:489-515`
- **Root-Cause Diagnosis:** (1) Inserted `def: None` stub when `items_cong_phap.templates` had no entry (`scripted_world_events.gd:1544-1546` skips). (2) Checked `world_ops.rs`. (3) Skip insertion when `gd` is present and `tech_id` is missing from `items_cong_phap.templates`.

#### `RC4A-P3-06` `[REGRESSION]` — `royal_marriage` sets `"truce"` whenever `!set_pact && truce_s > 0`, even if no war ended
- **Sources:** `R7-H09-P3-2` | **Locations:** `v2/crates/sim-story/src/scripted/world_ops.rs:356-362`
- **Root-Cause Diagnosis:** (1) Set `"truce"` unconditionally without checking `war_ended` (`scripted_world_events.gd:1334`). (2) Checked `world_ops.rs`. (3) Set `"truce"` ONLY when `war_ended && truce_s > 0`, otherwise `"peace"`.

#### `RC4A-P3-07` `[PRE-EXISTING]` — `apply_sect_war_start` ignores `goal_name` and `threshold` (hardcodes `goal_threshold: 100`)
- **Sources:** `R7-H09-P3-3` | **Locations:** `v2/crates/sim-story/src/scripted/extra_mutations.rs:260-285`
- **Root-Cause Diagnosis:** (1) Ignored authored `goal_name` and `threshold` fields (`scripted_world_events.gd:1210-1212`). (2) Checked `extra_mutations.rs`. (3) Forward both fields onto the created `WarRecord` with default `100` fallback.

#### `RC4A-P3-08` `[REGRESSION]` — `persist_scripted_claims` forces `claim_span >= 1`
- **Sources:** `R7-H09-P3-4` | **Locations:** `v2/crates/sim-story/src/scripted/mod.rs:432-440, 534-565`
- **Root-Cause Diagnosis:** (1) Claimed through `abs_season + 1` even when `claim_seasons == 0` (`scripted_world_events.gd:183-204` returns early when `claim_span <= 0` and no `w_npc_arcs`, else claims through `abs_season`). (2) Checked `scripted/mod.rs`. (3) Match oracle `claim_span <= 0` handling.

#### `RC4A-P3-09` `[REGRESSION]` — `scripted/actors.rs` unknown fallback role selects an arbitrary sect member
- **Sources:** `R7-H09-P3-5` | **Locations:** `v2/crates/sim-story/src/scripted/actors.rs:389`
- **Root-Cause Diagnosis:** (1) Wildcard `_ =>` matched any sect member instead of returning `None` (`scripted_world_events.gd:422`). (2) Checked `scripted/actors.rs`. (3) Return `None` for unrecognized fallback role strings.

#### `RC4A-P3-10` `[REGRESSION]` — `cast_life/marriages_rules.rs` `are_sects_at_war` omits `"attacker"`/`"defender"` keys and `Value::Object` `s.wars` shape
- **Sources:** `R7-H09-P3-6` | **Locations:** `v2/crates/sim-story/src/cast_life/marriages_rules.rs:340-365`
- **Root-Cause Diagnosis:** (1) Only checked `"a"`/`"b"` on `w_wars` and array-shaped `s.wars`, unlike `scripted/extra_mutations.rs:312-335` and `cast_life/scenarios.rs:384-391`. (2) Swept all 3 war-check helpers in `sim-story`. (3) Extract one shared `are_sects_at_war_any(db, sa, sb)` handling `"attacker"/"defender"`, `"a"/"b"`, and both `Array` & `Object` `s.wars` shapes.

#### `RC4A-P3-11` `[PRE-EXISTING]` — `roll_npc_events` `start_stories` skips exact `cast_key` matching
- **Sources:** `R7-H09-P3-10` (part 1; `:empty` part 2 folded into `RC4A-P1-03`) | **Locations:** `v2/crates/sim-story/src/events/validator.rs:571-579`
- **Root-Cause Diagnosis:** (1) Checked `!anchor_cast_key.is_empty()` instead of `npc.cast_key == want` (unlike `engine.rs:206-214`). (2) Checked `validator.rs`. (3) Match `npc.cast_key.as_deref() == Some(want)` when `anchor_cast_key` is non-empty.

#### `RC4A-P3-12` `[REGRESSION]` — `cast_life/arrivals.rs` defaults `ties_add` `delta` to `15` (v1 `20`) & dead `:marriage_blocked` branch in `scripted/mod.rs`
- **Sources:** `R7-H09-P3-11` | **Locations:** `v2/crates/sim-story/src/cast_life/arrivals.rs:506`, `v2/crates/sim-story/src/scripted/mod.rs:446-455`
- **Root-Cause Diagnosis:** (1) Default `delta` in `arrivals.rs:506` was `15` instead of v1 `20`; `scripted/mod.rs:446-455` duplicated early-return `:marriage_blocked` and tested `pact_fallback.is_some()` (which mislabels `Some(Bool(false))`). (2) Checked both sites. (3) Change default `delta` to `20`, remove dead branch in `scripted/mod.rs`, and check truthy/object `pact_fallback` cleanly (`RC4A-P1-11`).

---

## 8. Sub-Lane `4B` — `sim-story` Quests, Interaction, Agency, Evergreen & Succession (`58` RCs: `2 P0, 16 P1, 29 P2, 11 P3`)

### P0 (`2`)

#### `RC4B-P0-01` `[REGRESSION]` — `submit_deliver` rejects `cur >= total` with `"quest_already_complete"` before `"stage_not_deliver"`, permanently blocking ALL quest turn-ins via `quest_action("deliver")` (`IC-W14-M2-01`)
- **Sources:** `R7-N10-P0-01`
- **Locations:** `v2/crates/sim-story/src/quests/stages.rs:519-530` (caller `v2/crates/sim-session/src/actions/story_ops.rs:355-369`)
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 split stage delivery (`submit_deliver`) from final quest turn-in (`deliver_quest`) while `story_ops.rs:355-369` falls through to `QuestAction::Deliver` **only** when `submit_deliver` returns `reason == "stage_not_deliver"`. Placing `if cur >= total { return refuse("quest_already_complete", ...); }` before `if stage_kind_at(&rec, cur) != "deliver"` made `deliver_quest` unreachable for every completed quest (`stage >= total_stages, status == "active"`).
  2. *Sibling sweep:* Audited all handlers in `quests/stages.rs`, `quests/service.rs`, and `sim-session/src/actions/story_ops.rs:355-388` (`"decline"` on `"offered"` also caught in `RC4B-P2-04`).
  3. *Structural fix design:* Check `if cur >= total || stage_kind_at(&rec, cur) != "deliver" { return refuse("stage_not_deliver", quest_id); }` in `submit_deliver` (keeping `"quest_already_complete"` strictly for `status == "completed"`), so `story_ops.rs` cleanly falls through to `QuestAction::Deliver` for ready-to-turn-in quests.
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p0_01_submit_deliver_falls_through_to_deliver_quest_on_completed_stages`):** Create an active 1-stage `"visit"` quest, advance `stage` from `0 -> 1` (`cur == total`), call `submit_deliver` -> assert `ok == false && reason == "stage_not_deliver"`; then call `execute_quest_action(QuestAction::Deliver)` -> assert `ok == true && status == "completed"` and rewards paid. Also verify an active `"deliver"` stage at `cur == 0` still succeeds via `submit_deliver`.

#### `RC4B-P0-02` `[REGRESSION]` — `separate_dao_lu` allows any unrelated stranger to evict someone else's co-residing spouse, leaves `actor_id` co-residing, wipes independent `home_id`, and skips `mark_hook_dirty` (`IC-W14-M2-06`)
- **Sources:** `R7-N10-P0-02`
- **Locations:** `v2/crates/sim-story/src/interaction/service.rs:513-554`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `separate_dao_lu` included bare `spouse.extras.get("co_residing") == Some(true)` in `linked` without verifying `co_residing_with == actor_str` (or `actor_id != spouse_id`), letting any stranger evict an unrelated NPC's spouse. It also cleared ONLY `spouse_id`'s `co_residing*` (leaving `actor_id.extras["co_residing_with"]` alive so `views/mod.rs:254` `is_co_residing` & `tie_tick.rs:434` kept relocating them!), unconditionally wiped `spouse.home_id = None` even when not sharing `actor.home_id`, and omitted `db.mark_hook_dirty` on both endpoints.
  2. *Sibling sweep:* Audited `co_reside_dao_lu` (`RC4B-P2-01`) and `sim-world/src/ties/tie_tick.rs:444` (`RC3B-P3-05`).
  3. *Structural fix design:* Reject `actor_id == spouse_id`. Require `linked` to verify an explicit bilateral link to `actor_id` (`spouse_id` match, active `dao_lu` pin, `spouse.extras["co_residing_with"] == actor_str`, OR `actor.extras["co_residing_with"] == spouse_str` — NEVER bare `spouse.extras["co_residing"] == true`). Clear `co_residing_with` & `co_residing` on BOTH `actor_id` and `spouse_id`, clear `sp_mut.home_id = None` ONLY when `sp_mut.home_id == actor_home_id` (and `actor` if `actor` held `co_residing_with == spouse_str` and shared `spouse_home_id`), and call `db.mark_hook_dirty(actor_id)` + `db.mark_hook_dirty(spouse_id)`.
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p0_02_separate_dao_lu_blocks_stranger_and_clears_both_endpoints`):** Pair `(p1, p2)` co-residing at `p1`'s home; (a) call `separate_dao_lu(db, stranger_p3, p2)` -> assert `ok == false, reason == "not_dao_lu"`, `p2.home_id` & `co_residing_with` intact; (b) call `separate_dao_lu(db, p1, p1)` -> refused; (c) call `separate_dao_lu(db, p1, p2)` (and test reverse when `p1` holds `co_residing_with`) -> assert both endpoints have `co_residing*` cleared, independent `home_id` preserved when distinct, shared `home_id` cleared, and hooks marked dirty.

### P1 (`16`)

#### `RC4B-P1-01` `[REGRESSION]` — Static region-only `defense_quest_tag` permanently locks out all future Beast Tide / Demonic Incursion defense bounties in that region
- **Sources:** `R7-N10-P1-01`
- **Locations:** `v2/crates/sim-story/src/evergreen/mod.rs:435, 471`, `v2/crates/sim-story/src/quests/board.rs:163-173`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `evergreen/mod.rs` built `defense_tag = format!("evergreen_defense_{reg_id}")` without occurrence index or crisis mode (oracle `evergreen_world_cycles.gd:1512`: `"evergreen_defense_%s_%d" % [mode, cycle_idx]`). Completing one defense bounty permanently poisoned `board.spent_pairs` for every future crisis in `reg_id`.
  2. *Sibling sweep:* Checked `evergreen/mod.rs`, `evergreen/state.rs`, `quests/board.rs`, and `quests/service.rs:472`.
  3. *Structural fix design:* Include crisis mode + cycle/occurrence index (or `start_abs_season`) in `defense_tag`: `format!("evergreen_defense_{kind}_{reg_id}_{occ_idx}")` (storing it on the defense flag value so `quests/board.rs` reads `def_tag` cleanly and never collides across cycles).
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p1_01_evergreen_defense_tag_unique_per_cycle_no_lockout`):** Trigger Beast Tide #1 in `r1`, post & complete defense bounty (writes `spent_pairs`); trigger Beast Tide #2 (and Demonic Incursion #1) in `r1`; assert board generates a fresh defense bounty for each new occurrence.

#### `RC4B-P1-02` `[REGRESSION]` — Relaxing `board_ok` under `strict_source = false` leaks `board_allowed: false` `major` and `legendary` quests onto standing quest boards
- **Sources:** `R7-N10-P1-02`, merged `R7-H10-P2-18`
- **Locations:** `v2/crates/sim-story/src/quests/generator.rs:528-563`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 `RC6-04-P3-07` tied `board_ok` to `strict_source`, so when the `filter(false, false)` fallback ran on an exhausted board, `board_ok` became unconditionally `true`, leaking `major` and `legendary` templates (`quest_boon`, `tree_point`, `insight`, `above_cap_item`) onto standing boards (`quest_rules.json` strictly forbids `board_allowed: false` on boards).
  2. *Sibling sweep:* Audited `quests/generator.rs` and `quests/board.rs`.
  3. *Structural fix design:* Keep `board_ok` (`params.source != "board" || (t.offer_kinds.iter().any(|k| k == "board") && !matches!(t.kind.as_str(), "major" | "legendary"))`) ALWAYS enforced even in `filter(false, false)` fallback; only relax `place_ok` / non-board `source` preferences on fallback.
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p1_02_quest_board_fallback_never_leaks_major_or_legendary`):** Populate template list with exhausted board templates + non-board `major` & `legendary` templates; call `generate_offer` with `source = "board"`; assert `None` (or only `board`-allowed errand/ordinary template), NEVER `major` or `legendary`.

#### `RC4B-P1-03` `[REGRESSION]` — Evergreen defense bounty bypasses Formula A economy caps (`120 LT` at Luyện Khí = `2x E_r`) and mislabels Demonic Incursions
- **Sources:** `R7-N10-P1-03`
- **Locations:** `v2/crates/sim-story/src/quests/board.rs:234-258`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `board.rs:234-258` hardcoded linear `120 * (1 + realm)` stones (`5x` oracle cash cap at Luyện Khí, `20x` underpaid at Hóa Thần), hardcoded `deadline_season = abs_season + 6` ignoring `def_flag["expires_season"]`, and hardcoded Beast Tide title/text even for Demonic Incursions (`quest_generator.gd:414-530`).
  2. *Sibling sweep:* Audited `quests/board.rs` and `quests/rewards.rs` (Formula A `compute_formula_a_budget` already exists in `quests/rewards.rs`!).
  3. *Structural fix design:* Compute evergreen defense bounty rewards via `quests::rewards` Formula A (`tier: "ordinary"`, `cash_share = 0.4` against realm ceiling `E_r`), clamp `deadline_season` to `def_flag["expires_season"]` (`2..=4` seasons remaining), and select distinct bilingual Beast Tide vs Demonic Incursion titles/descriptions from `def_flag["kind"]`.
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p1_03_evergreen_defense_bounty_uses_formula_a_and_crisis_kind`):** Generate defense bounties for (a) Luyện Khí (`realm = 0`) Beast Tide -> assert `reward_stones <= 24.0` (`<= 0.4 * E_0`), `deadline_season == def_flag["expires_season"]`; (b) Hóa Thần (`realm = 4`) Demonic Incursion -> assert Formula A scaling (`~12,000 LT`) and Demonic Incursion title (not Beast Tide).

#### `RC4B-P1-04` `[REGRESSION]` — Orphaned quest completion pays 100% + rare rewards, AND no runtime path transitions quests to `"orphaned"`/`"dropped"` on entity death (`if_target_lost`)
- **Sources:** `R7-N10-P1-04`, merged `R7-H10-P1-02`
- **Locations:** `v2/crates/sim-story/src/quests/service.rs:267, 399-500`, `v2/crates/sim-story/src/quests/service_deadlines.rs:108-167`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `deliver_quest` computed `was_orphaned` (`L267`) and then used it ONLY in the expiry branch — paying 100% stones, `tu_vi`, `standing`, and rare rewards (`quest_boon`/`tree_point`/`insight`/`above_cap_item`) on orphaned turn-in (`quest_service.gd:1558-1617`, AC-QS-53/55/88 require `orphan_reward_share = 50%` cash cap and ZERO lasting/rare gains). Simultaneously, nothing in `quests/` ever implemented `_evaluate_loss_and_orphaning` (`quest_service.gd:929-986, 2408-2442`) on dead issuer/target/collapsed sect or `if_target_lost` (`"skip"` vs `"drop"`), soft-locking active quests until deadline penalties hit.
  2. *Sibling sweep:* Audited `quests/{service,service_deadlines,stages,rewards}.rs`.
  3. *Structural fix design:* (1) In `deliver_quest`, when `was_orphaned == true`, cap cash payout at `orphan_reward_share` (`0.50` of remaining stage budget) and suppress `grant_rare_quest_reward` (`quest_boon`, `tree_point`, `insight`, `above_cap_item`). (2) Add `reconcile_quest_orphaning(db, abs_season)` called inside `check_quest_deadlines` (and exported for death hooks): detect dead issuer or collapsed issuer sect -> transition active quest to `"orphaned"` (or `"dropped"` penalty-free when uncompletable); detect dead stage target -> honor stage `if_target_lost` (`"skip"` auto-advances stage, `"drop"` sets `"dropped"` penalty-free, `"orphan"` sets `"orphaned"`).
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p1_04_orphaned_quest_reconciles_on_death_and_caps_rewards`):** (a) Kill quest issuer -> run `check_quest_deadlines` -> assert quest transitions to `"orphaned"`, turning it in pays `<= 50%` stones and grants ZERO rare `quest_boon`/`tree_point`; (b) kill `"defeat"` target with `if_target_lost = "skip"` -> stage auto-advances; with `"drop"` -> quest becomes `"dropped"` with `0` attitude penalty & `0` cooldown.

#### `RC4B-P1-05` `[PRE-EXISTING]` — Ephemeral `ActorClaims` is never hydrated from persisted `w_npc_arcs` / `agent["milestone"]` after save/load/rollback (`IC-W14-M1-03`)
- **Sources:** `R7-N10-P1-05`, merged `R7_C03-P1-1`
- **Locations:** `v2/crates/sim-story/src/agency/arcs_store.rs:290-335`, `v2/crates/sim-story/src/agency/arcs.rs:299-325`, `v2/crates/sim-story/src/agency/mod.rs:294-345, 384`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `WorldTickerRuntime::default()` starts with empty `ActorClaims::new()` on load, Y200 import, and God Mode rollback, and `S8_claims_prepass` only purged stale DB entries without hydrating `ActorClaims` from `w_npc_arcs["actor_claims"]`, active `w_npc_arcs["active"]` leads, or active `agent["milestone"]`. Consequently, all 140 active arc leads in `y200_prestate.json` re-entered `eligible_arc_pool` (diverging `rand_bounded(pool.len())`), could be double-booked into a 2nd arc, and could be sent travelling mid-arc.
  2. *Sibling sweep:* Audited `agency/arcs_store.rs`, `agency/arcs.rs`, `agency/mod.rs`, `agency/milestones.rs`, and `events/validator.rs` (`RC4A-P1-09` + `RC3B-P3-13`).
  3. *Structural fix design:* Export `pub fn hydrate_claims_from_db(db: &WorldDb, claims: &mut ActorClaims, abs_season: i64) -> usize` from `sim-story/src/agency/arcs_store.rs` (re-exported in `agency/mod.rs`): clear & repopulate `claims` via `claims.upsert_from_db(...)` from (a) all non-expired valid entries in `w_npc_arcs["actor_claims"]`, (b) all leads of active arcs in `w_npc_arcs["active"]` (also ensuring `agent["arc_id"]` & `actor_claims` stay synced), and (c) all living NPCs holding an active `agent["milestone"]`. Also call `hydrate_claims_from_db` idempotently inside `tick_s8_claims_prepass` if `claims` is empty while persisted claims exist (defense-in-depth alongside `5A`/`5B` calling it explicitly on load/import/rollback).
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p1_05_hydrate_claims_from_db_prevents_post_load_double_booking`):** Seed `WorldDb` with 2 active arcs + 1 active milestone in `w_npc_arcs`/`agent`, create fresh `ActorClaims::new()`, call `hydrate_claims_from_db`, then run `tick_s8_3_agency`; assert all 4 arc leads and milestone NPC are excluded from `eligible_arc_pool`, cannot start travel, and cannot be booked into a second concurrent arc.

#### `RC4B-P1-06` `[REGRESSION]` — `on_reentry_cooldown` mistakenly blocks Great Sect DEMOTION for 10 years right after a collapsing sect drops out of Top 6
- **Sources:** `R7-N10-P1-06`
- **Locations:** `v2/crates/sim-story/src/agency/dynamic_ages_gp.rs:314-359`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Post-`7e97463e8` added `!on_cd` (`on_reentry_cooldown` reading `gp_exit_season`) to the Great Sect `weak` demotion predicate (`L319`). Whenever a collapsing Great Sect dropped out of Top 6, `L357` stamped `gp_exit_season`, immediately granting it 10 years (`40` seasons) of demotion immunity and wiping its demotion streak (`L357` / `L342`). Oracle `dynamic_ages_engine.gd:2128-2140` checks ONLY `!in_prom_grace` for demotion (`on_reentry_cooldown` applies solely to Top-6 re-entry / minor promotion).
  2. *Sibling sweep:* Audited promotion vs demotion branches in `dynamic_ages_gp.rs`.
  3. *Structural fix design:* Remove `&& !on_cd` from the Great Sect demotion `weak` predicate at `L319`, retaining `on_reentry_cooldown` strictly on promotion/re-entry.
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p1_06_collapsing_great_sect_demotes_despite_recent_top6_exit`):** Place a collapsing Great Sect with `gp_exit_season = cur_abs_season - 4`, `score < dem_thresh`, and `0` high elders (outside promotion grace); tick `demote_sustain_years` years; assert demotion streak increments each year and the sect demotes cleanly without 10-year immunity.

#### `RC4B-P1-07` `[REGRESSION]` — `resolve_ruin_delve` rejects `salvage_eligible == false` before draining `stash_acct`, permanently trapping conserved ruin stash stones
- **Sources:** `R7-N10-P1-07`
- **Locations:** `v2/crates/sim-story/src/agency/dynamic_ages_ruins.rs:374-430`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Returned `"ruin_exhausted"` upfront when `salvage_eligible == false` BEFORE checking/draining `stash_acct` (`Holder::Stash(stash_key)`), whereas oracle `dynamic_ages_engine.gd:1668-1678` ALWAYS drains `stash_acct` first (`from_stash`) and gates ONLY supplemental regional market pool draw (`from_pool`) on `salvage_eligible`.
  2. *Sibling sweep:* Audited `dynamic_ages_ruins.rs` and `dynamic_ages_telemetry.rs`.
  3. *Structural fix design:* Check `stash_avail = db.ledger.balance(&Holder::Stash(stash_key))` first; refuse `"ruin_exhausted"` ONLY when `!eligible && stash_avail <= 0.0`. Drain `from_stash` unconditionally, and draw `rem` from regional pool ONLY when `eligible == true`.
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p1_07_ruin_delve_drains_stash_even_when_salvage_ineligible`):** Seed a ruin with `salvage_eligible = false` and `500.0` LT in `Holder::Stash(stash_key)`; call `resolve_ruin_delve`; assert `ok == true`, player receives conserved stones from `stash_acct` (`0.0` drawn from regional pool), and a follow-up delve after stash reaches `0.0` returns `"ruin_exhausted"`.

#### `RC4B-P1-08` `[REGRESSION]` — `select_greeting_line` leaks raw sect ID `"s<N>"` (or snake_case `sect.key`) into `{sect}` dialogue token (`IC-W14-M2-07`)
- **Sources:** `R7-N10-P1-08`, merged `R7_N04-07`
- **Locations:** `v2/crates/sim-story/src/interaction/dialogue_voice.rs:367-374, 439-455`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `dialogue_voice.rs:374` fell back to raw `speaker.sect_id` (`"s12"`) as `sect_key` when `db` was `None` or `db.sects.get(sid)` missed, while `speaker_sect_name` became `""`. Combined with `sim-rules/src/text/bilingual.rs:523-527` falling back to `req.speaker_sect`, player-facing dialogue interpolated `"s12"` or snake_case `sect.key` into `{sect}` (`dialogue_voice.gd:1377-1417`).
  2. *Sibling sweep:* Paired with M1 `2A` (`bilingual.rs:523-527`, `#198`) and sibling `late_dao_lu` leak (`RC4B-P3-01`).
  3. *Structural fix design:* In `dialogue_voice.rs:367-374`, pass `sect_key = ""` whenever `db.sects.get(sid)` does not resolve a real `s.key` (NEVER falling back to raw `speaker.sect_id` `"s<N>"`), and set `speaker_sect_name` strictly from non-empty `s.name` (so `2A` `bilingual.rs` uses localized default `"tán tu"` / `"a rogue cultivator"` / `"bản môn"` whenever empty).
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p1_08_greeting_never_leaks_raw_sect_id_or_snake_key`):** Call `select_greeting_line` (`db = None`) and `select_greeting_line_with_db` for a speaker with `sect_id = Some("s12")` (missing/dissolved sect and empty `s.name`) on a `{sect}` template; assert rendered output never contains `"s12"` or raw `sect.key`.

#### `RC4B-P1-09` `[REGRESSION]` — `trigger_stage_event` unconditionally overwrites `db.world.extras["pending_event"]`, destroying any active unresolved story/tribulation event (`IC-W14-M2-01`)
- **Sources:** `R7-N10-P1-09`
- **Locations:** `v2/crates/sim-story/src/quests/stage_events.rs:220-236`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Unlike `events/pulse.rs:421, 649` (`has_pending_event_in_world(db)`), `trigger_stage_event` wrote `db.world.extras["pending_event"]` without checking whether an unresolved event was already pending, silently erasing active story/courtship/tribulation events.
  2. *Sibling sweep:* Audited all writers of `db.world.extras["pending_event"]` across `sim-story` (`pulse.rs` guards properly; only `stage_events.rs` lacked the guard).
  3. *Structural fix design:* Check `crate::events::pulse::has_pending_event_in_world(db)` at the top of `trigger_stage_event` BEFORE mutating state; if `true`, return `QuestStageEventOutcome { ok: false, reason: "event_waiting", .. }`.
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p1_09_trigger_stage_event_refuses_when_pending_event_active`):** Populate `db.world.extras["pending_event"]` with an active story event, call `trigger_stage_event` on a quest `"event"` stage; assert `ok == false, reason == "event_waiting"` and the existing `pending_event` is untouched.

#### `RC4B-P1-10` `[REGRESSION]` — `auction_vol` permanently evaluates to `0.0` in `S10b` Dynamic Ages telemetry (`IC-W14-M2-06`)
- **Sources:** `R7-H10-P1-01`
- **Locations:** `v2/crates/sim-story/src/agency/dynamic_ages_telemetry.rs:493-504`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `dynamic_ages_telemetry.rs:497-500` summed `a.extras["season_volume"]` / `a.extras["hammer_price"]`, neither of which is written anywhere by `sim-world/src/auctions/` (`clearing_deliver.rs:220,233` writes `"hammer"` on each sold lot in `a.lots`, and `clearing.rs:207` emits `"auction_settled"` events matching oracle `dynamic_ages_engine.gd:467`). As a result `golden_trade` permanently lost up to `0.504` of its `1.45` cap.
  2. *Sibling sweep:* Audited all telemetry terms in `dynamic_ages_telemetry.rs` (`gdp_turnover` confirmed live via `world_money.rs:426`; `auction_vol` was the sole dead term).
  3. *Structural fix design:* Sum sold lot `"hammer"` values across auctions settled in the current season (`a.status == "settled"` with `a.extras["settled_season"] == cur_abs_season`, or `"auction_settled"` events from `(year, season)` reading `ev.data["total_hammer"]` populated by `3A` `clearing.rs`, with fallback to summing `lot["hammer"]` on settled lots).
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p1_10_dynamic_ages_telemetry_reads_live_auction_hammer_volume`):** Settle an auction with 2 sold lots (`hammer = 400`, `600`) via `sim_world::auctions::clearing`, run `collect_s10b_telemetry`; assert `stats.auction_vol == 1000.0` (non-zero) and feeds `golden_trade` score.

#### `RC4B-P1-11` `[REGRESSION]` — Seven authored `npc_interactions.json` verb effects are hardcoded or omitted
- **Sources:** `R7-H10-P1-03`
- **Locations:** `v2/crates/sim-story/src/interaction/verb_effects.rs:86-90, 302-306, 431-442`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 hardcoded flat numbers (`exhort => 3`, `tea|poetry|go => 5`, flat `tam_ma`, `are_spouses`-only dual cultivation) instead of reading the authored fields in `assets/data/npc_interactions.json` (`amount`, `soften_enmity`, `synergy_amount`, `friendly_soft_friend`, `per_realm_above`, `senior_amount`, and `dual_cultivator` trait synergy per `interaction_service.gd:2198-2311`).
  2. *Sibling sweep:* Audited all verb effect arms in `verb_effects.rs` and `verb_effects_ext.rs`.
  3. *Structural fix design:* Drive all 7 verb effects directly from `eff` (`DataVal`) fields: `exhort` (`amount: 6` + `soften_enmity: 15`), `share_tea` (`amount: 5` / `synergy_amount: 8`), `exchange_poems` (`amount: 5` / `synergy_amount: 8` + `friendly_soft_friend: 10`), `play_go` (`amount: 6` / `synergy_amount: 9`), `counsel` (`amount: -4` + `per_realm_above: -2` * realm diff), `play_for` (`amount: -2` / `senior_amount: -3`), and `propose_dual_cultivation` (`synergy_value: 20.0` when `are_spouses || npc_has_trait("dual_cultivator")`, else `15.0`).
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p1_11_seven_interaction_verbs_read_authored_json_effects`):** Execute all 7 verbs with real `npc_interactions.json` data under both baseline and synergy/senior/enmity conditions; assert exact `delta_att`, `soft_enmity` reduction, `soft_friend` boost, `tam_ma` reduction, and `20.0` dual-cultivation buff for `"dual_cultivator"` non-spouse.

#### `RC4B-P1-12` `[REGRESSION]` — Repaying sworn-sibling `pin["favour"]` is free and farms unauthored `+5` attitude and `+10` `soft_friend`
- **Sources:** `R7-H10-P1-04`
- **Locations:** `v2/crates/sim-story/src/interaction/verb_loans.rs:475-495`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 `RC6-04-P1-25` removed `pin["favour"]` without debiting `fcost` via `MoneyLedger` and fabricated `+5` attitude + `+10` `soft_friend` bonuses, diverging from oracle `interaction_service.gd:1906-1928` (`MoneyLedger.player_pay(..., fcost, "favour_repay")` with `0` attitude/`soft_friend` bonus).
  2. *Sibling sweep:* Checked loan repayment (`L497-520`, properly debits ledger) vs favour repayment (`L476-494`).
  3. *Structural fix design:* Compute realm-scaled `fcost` (matching `interaction_service.gd:1910` / `npc_interactions.json`), require `balance >= fcost` (else `"insufficient_stones"`), transfer/burn `fcost` via `MoneyLedger` (`"favour_repay"`), clear `pin["favour"]`, and remove the unauthored `*delta_att += 5` and `soft_friend: 10` grants.
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p1_12_repay_sworn_sibling_favour_charges_stones_without_free_farming`):** Set `pin["favour"] = actor_id`, test repayment with `0` LT -> assert `"insufficient_stones"`; fund player and repay -> assert `fcost` debited, `pin["favour"]` removed, `delta_att == 0`, and no `soft_friend` op enqueued.

#### `RC4B-P1-13` `[PRE-EXISTING]` — `evergreen` `grand_auction` & `sect_tournament` omit core v1 gameplay (real auction lot injection & `resolve_player_tournament_challenge`) (`IC-W14-M2-06`)
- **Sources:** `R7-H10-P1-05`, merged `R7_C11-P2-12`
- **Locations:** `v2/crates/sim-story/src/evergreen/mod.rs:512-582`, `v2/crates/sim-story/src/evergreen/state.rs:584-648`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `grand_auction` only applied an artifact `market_shock` without scheduling/injecting real announced auction lots (`evergreen_world_cycles.gd:1828-1934`); `sect_tournament` only set `open_tournament = true` and rolled a random winner on expiry, omitting player opt-in challenge (`resolve_player_tournament_challenge`), host/incumbent claims, prize purse transfer, standing/contrib rewards, and trophy relic minting (`evergreen_world_cycles.gd:2760-2820`), leaving `5A` `world_misc_ops.rs:511` with nothing to call.
  2. *Sibling sweep:* Paired with `RC4B-P2-09` (preserving `tournament_participants` on concurrent opens) and `5A` `world_misc_ops.rs:511` (`IC-W14-M2-06`).
  3. *Structural fix design:* (1) In `grand_auction`, schedule or inject curated `evergreen_grand_lot` entries into the host venue's `MarketAuctions` table alongside the market pulse. (2) In `sect_tournament`, store host sect & incumbent contender on `w_world_ledgers["open_tournament_meta"]`, claim participants cleanly, and export `pub fn resolve_player_tournament_challenge(db, player_id, won: bool, abs_season: i64) -> TournamentChallengeOutcome` paying conserved prize purse / standing / contribution / renown and recording champion state for `5A` `world_misc_ops.rs`.
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p1_13_evergreen_grand_auction_lots_and_tournament_challenge`):** Trigger (a) `grand_auction` -> assert real announced auction lot exists in `db.auctions`; (b) `sect_tournament` -> assert incumbent & host metadata populated, call `resolve_player_tournament_challenge(db, pid, true, abs_s)` -> assert conserved purse transfer, standing/contribution/renown awards, and champion recorded.

#### `RC4B-P1-14` `[REGRESSION]` — `settle_heir_estate` predicts `abode_inherited` without checking `places[home_id].qi["abode"]["owner"]`, disagreeing with `inherit_abode` (`IC-W14-M3-05`)
- **Sources:** `R7-H10-P1-06`, merged `R7-N10-P2-10`
- **Locations:** `v2/crates/sim-story/src/succession/estate.rs:22-47`, `v2/crates/sim-story/src/succession/abode.rs:20-40`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* Wave 13 `RC6-04-P1-36` added the living-third-party owner guard to `inherit_abode` (`abode.rs:24-37`), but `settle_heir_estate` (`estate.rs:44-46`) kept predicting `abode_inherited` purely from grades without checking `places[home_id].qi["abode"]["owner"]`, transferring planted herbs onto an heir whose abode inheritance was subsequently refused by `inherit_abode` (`story_life.rs:245-246`).
  2. *Sibling sweep:* Audited `succession/{abode,estate,mod}.rs`.
  3. *Structural fix design:* Extract `pub(crate) fn can_inherit_abode(db: &WorldDb, old_pid: PersonId, new_pid: PersonId) -> bool` in `succession/abode.rs` (including the `qi["abode"]["owner"]` living-owner guard) and call it from BOTH `inherit_abode` AND `settle_heir_estate` (while `5A` `story_life.rs:245` also invokes `inherit_abode` first and feeds the result into `settle_heir_estate_ex` per `IC-W14-M3-05`).
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p1_14_settle_heir_estate_matches_inherit_abode_owner_guard`):** Give predecessor a planted herb at `home_id` whose `qi["abode"]["owner"]` is a different living NPC `p99`; call `settle_heir_estate` followed by `inherit_abode`; assert `inherit_abode == 0`, `abode_inherited == false`, and planted herbs are NOT transferred with plot slots onto the heir.

#### `RC4B-P1-15` `[REGRESSION]` — `greet` grants attitude and increments `greet_cnt` on `first_meeting`
- **Sources:** `R7-H10-P1-07`
- **Locations:** `v2/crates/sim-story/src/interaction/verbs.rs:433-460, 536`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `verbs.rs:433-460` ran `greet_cnt` lookup/increment and `greet_gain` calculation unconditionally even when `first_meeting == true`, violating oracle `interaction_service.gd:695-725` (first meeting sets `result_key = "first_meeting"`, awards `0` attitude, does not increment `greet_year_count`, and selects dialogue using `cur_att`).
  2. *Sibling sweep:* Audited `verbs.rs` (`greet` + `first_meeting` flow).
  3. *Structural fix design:* Guard `greet_cnt` increment and `greet_gain` on `if accepted && cid == "greet" && !first_meeting` (leaving `delta_att = 0` on `first_meeting`), and select `first_meeting` dialogue using `cur_att`.
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p1_15_first_meeting_greet_awards_zero_attitude_and_preserves_counter`):** Greet an unmet NPC twice in the same year; assert 1st greet (`first_meeting`) gives `attitude_delta == 0` and leaves `greet_cnt == 0`; 2nd greet gives full undiminished `1.0x` first yearly greet gain and increments `greet_cnt` to `1`.

#### `RC4B-P1-16` `[PRE-EXISTING]` — `agency/travel.rs` & `agency/mod.rs` fail to read v1 imported `agent["travel"]` keys (`dest_id`, `eta_seasons`), stranding `692` imported travelers forever (`IC-W14-M2-06`)
- **Sources:** `R7_C13-P1-3`
- **Locations:** `v2/crates/sim-story/src/agency/travel.rs:225-255`, `v2/crates/sim-story/src/agency/mod.rs:311-331`
- **Root-Cause Diagnosis:**
  1. *Why it happened:* `y200_prestate.json` stores `agent["travel"] = {"origin_id", "dest_id", "route_step_id", "eta_seasons", ...}`, whereas `agency/mod.rs:315-324` and `travel.rs:237` only read `arrive_season` (defaulting to `i64::MAX`) and `dest`, trapping all `692` imported travelers in transit forever. While M1 (`1B` `import_tables.rs`, `#198`) will normalize on fresh v1 JSON import, pre-existing `.ttd2` saves still carry legacy keys.
  2. *Sibling sweep:* Audited all `agent["travel"]` readers across `sim-story/src/agency/**`.
  3. *Structural fix design:* Extract `read_travel_dest_and_arrive(travel: &Map<String, Value>, abs_season: i64) -> (String, i64)` reading `dest` -> fallback `dest_id`, and `arrive_season` -> fallback `eta_seasons` (decrementing/resolving when `eta_seasons <= 0` or converting to `abs_season + eta_seasons` on first tick), and call it in both `agency/mod.rs:315` and `travel.rs:237`.
- **Mandatory Regression Test (`tests/wave14_4b_regressions.rs::rc4b_p1_16_agency_resolves_legacy_v1_travel_dest_id_and_eta_seasons`):** Seed an NPC with legacy `agent["travel"] = {"origin_id": "l11", "dest_id": "l72", "eta_seasons": 1}` (no `dest`/`arrive_season`); step 2 seasons via `tick_s8_3_agency`; assert NPC arrives at `"l72"`, clears `agent["travel"]`, and resumes normal agency evaluation.

### P2 (`29`)

#### `RC4B-P2-01` `[PRE-EXISTING]` — `co_reside_dao_lu` skips `db.places` existence check, leaves in-flight `agent["travel"]` active, skips `mark_hook_dirty`, and permits self-call (`IC-W14-M2-06`)
- **Sources:** `R7-N10-P2-01` | **Locations:** `v2/crates/sim-story/src/interaction/service.rs:443-475`
- **Root-Cause Diagnosis:** (1) Verified only ID parse without `db.places.contains_key(target_loc)`, left `agent["travel"]` intact (causing spouse to bounce away on arrival), omitted `db.mark_hook_dirty` on both endpoints (leaving `+8%` co-location bonus stale), and missed `actor_id == spouse_id` (`ties.gd:1307-1318`). (2) Sibling of `RC4B-P0-02`. (3) Reject `actor_id == spouse_id`, verify `db.places.contains_key(target_loc)` BEFORE mutating, clear `spouse.agent["travel"]`, and call `db.mark_hook_dirty` on both endpoints.

#### `RC4B-P2-02` `[REGRESSION]` — `deliver` stages with `item_class == "linh_thach"` compute cost as `deliver_share * reward_stones` (`5x` below Formula A `deliver_share * B`)
- **Sources:** `R7-N10-P2-02` | **Locations:** `v2/crates/sim-story/src/quests/stages.rs:219-231, 344-356`
- **Root-Cause Diagnosis:** (1) Multiplied `deliver_share` by `reward_stones` (`0.20 * B`) instead of full budget `B` (`quest_generator.gd:1444-1446`: `min(deliver_max, floor(deliver_share * B))`), discounting stone deliveries `5x`. (2) Checked both sites in `stages.rs`. (3) Store/derive full Formula A budget `B` (or `deliver_price` stamped at generation) and compute `min(deliver_max, floor(deliver_share * B))`.

#### `RC4B-P2-03` `[PRE-EXISTING]` — Quest deadlines omit Formula C (`slack`, `travel_seasons`, `deadline_max`) and are frozen at offer creation rather than acceptance
- **Sources:** `R7-N10-P2-03` | **Locations:** `v2/crates/sim-story/src/quests/generator.rs:333-339, 738`, `v2/crates/sim-story/src/quests/service_offers.rs:228-235, 271-278`
- **Root-Cause Diagnosis:** (1) Double-counted `window + seasons`, omitted `slack` & `deadline_max` (`errand: 12, ordinary: 20, major: 32, legendary: 40`), and never recomputed `deadline_season = accepted_season + deadline_span` upon accept (`quest_rules.gd:195-207`, `quest_service.gd:455`). (2) Audited `generator.rs` & `service_offers.rs`. (3) Implement Formula C `min(ceil((travel + sum(stage_window)) * (1 + slack)), deadline_max)`, store `deadline_span`, and set `deadline_season = abs_season + deadline_span` on acceptance.

#### `RC4B-P2-04` `[REGRESSION]` — Direct `"offered"` quests cannot be declined via `abandon_quest` (`"quest_not_active"`) and never expire in `check_quest_deadlines` (`IC-W14-M2-01`)
- **Sources:** `R7-N10-P2-04` | **Locations:** `v2/crates/sim-story/src/quests/service_deadlines.rs:50-65, 113-128`
- **Root-Cause Diagnosis:** (1) `abandon_quest` gated on `is_active_status` (rejecting `"offered"` despite `story_ops.rs:381` routing `"decline"` to `Abandon`), and `check_quest_deadlines` skipped `"offered"` quests (`quest_service.gd:470-478, 1097-1105`). (2) Audited `service_deadlines.rs`. (3) In `abandon_quest`, accept `status == "offered"` -> set `"declined"` + 8-season issuer cooldown (no active-abandon attitude penalty); in `check_quest_deadlines`, expire `"offered"` quests whose `offer_expires_season <= abs_season` (`offer_seasons = 4`).

#### `RC4B-P2-05` `[REGRESSION]` — `on_greet_npc` falls back to quest-level `target_id` on place-only `"visit"` stages, letting players skip travel
- **Sources:** `R7-N10-P2-05` | **Locations:** `v2/crates/sim-story/src/quests/stages.rs:448-464`
- **Root-Cause Diagnosis:** (1) Fell back to quest-level `q_target` when stage `st_target` was empty (place-only `"visit"` stage), allowing players to greet a later `"defeat"` target anywhere to skip visiting the required place (`quest_service.gd:525-529`). (2) Checked `stages.rs`. (3) Match `npc_id` strictly against stage-level `st_target` (skipping when `st_target.is_empty()`).

#### `RC4B-P2-06` `[PRE-EXISTING]` — `help` verb with numeric loan amount param misses `sub_b_v_map["loan"]`
- **Sources:** `R7-N10-P2-06` | **Locations:** `v2/crates/sim-story/src/interaction/verbs.rs:180-208`
- **Root-Cause Diagnosis:** (1) Numeric `param = Some("50")` looked up `sub_b_v_map.get("50")` instead of `"loan"` (`-20`), falling back to `vdef.b_v + vdef.sub_b_v`. (2) Checked `verbs.rs` and `verb_prevalidate.rs:26`. (3) Normalize numeric `param` on `help` to `sub_kind = "loan"` before querying `sub_b_v_map`.

#### `RC4B-P2-07` `[REGRESSION]` — `form_bond` for `"su_do"` does not synchronously write `npc.master_id`, creating same-season `target_no_living_master` & heir race
- **Sources:** `R7-N10-P2-07` | **Locations:** `v2/crates/sim-story/src/interaction/verb_effects.rs:250-278`, `v2/crates/sim-story/src/interaction/reqs.rs:394-403`
- **Root-Cause Diagnosis:** (1) `"dao_lu"` updated `spouse_id` immediately, while `"su_do"` only enqueued `pin_su_do` until season-end `S8b_ties`, leaving `disciple.master_id == None` all season (`interaction_service.gd:1800-1804` calls `Ties.set_master` immediately). (2) Audited `verb_effects.rs`, `reqs.rs`, `succession/mod.rs:124`. (3) Write `disciple.master_id = Some(master_id.to_string())` synchronously inside `form_bond` for `"su_do"`/`"disciple"`.

#### `RC4B-P2-08` `[REGRESSION]` — `tick_s8_3_agency_with_matrix` overwrites `agent["tier"]` with stale pre-demotion `eff_tier` when soft demotion and eval coincide + `tier_cadence` refresh gap
- **Sources:** `R7-N10-P2-08` | **Locations:** `v2/crates/sim-story/src/agency/mod.rs:549-595`, `v2/crates/sim-story/src/agency/tier_cadence.rs:463-481`
- **Root-Cause Diagnosis:** (1) `apply_soft_demotion` updated `ag["tier"]` and `sticky_tier`, then `apply_eval_state` immediately overwrote `ag["tier"]` with the stale pre-demotion `eff_tier`; public `tier_cadence::apply_soft_demotion` also omitted refreshing `last_notable_season`. (2) Audited `agency/mod.rs`, `tier_sync.rs`, `tier_cadence.rs`. (3) Return the post-demotion `eff_tier` from `tier_sync::apply_soft_demotion` and pass it into both the zero-byte Tier-2 check and `apply_eval_state`; refresh `last_notable_season` in `tier_cadence::apply_soft_demotion` too.

#### `RC4B-P2-09` `[REGRESSION]` — `evergreen` overwrites longer `beast_tide_active` expiry with shorter tide, and wipes `tournament_participants` on concurrent tournament (`IC-W14-M2-06`)
- **Sources:** `R7-N10-P2-09` | **Locations:** `v2/crates/sim-story/src/evergreen/mod.rs:170-174, 464, 522-524`
- **Root-Cause Diagnosis:** (1) Overwrote `flag:world|beast_tide_active` unconditionally instead of `max(existing, expires)`; `record_defense_bounty_completed` trimmed `rec.expires_season` without updating `rec.value["expires_season"]`; `L523` removed `tournament_participants` even when a tournament was already open. (2) Checked `evergreen/mod.rs`. (3) Use `existing.max(expires)` for `beast_tide_active`, sync `rec.value["expires_season"]` on trim, and clear `tournament_participants` ONLY when opening a fresh tournament (not when `open_tournament` is already `true`).

#### `RC4B-P2-10` `[REGRESSION]` — `pick_forced_arc_partner` omits `can_pair_marry_ex` for `"forbidden_bond"`, and `is_protected_sworn_sibling_pair` / `call_sworn_sibling_help` treat `{"ket_nghia": false|null}` as active
- **Sources:** `R7-N10-P2-11` | **Locations:** `v2/crates/sim-story/src/agency/arcs_store.rs:365-419`, `agency/arcs.rs:571-576`, `interaction/service.rs:568-571`
- **Root-Cause Diagnosis:** (1) `pick_forced_arc_partner` skipped `can_pair_marry_ex` for `"forbidden_bond"` (unlike organic seeding at `L448`); two sworn-sibling checks tested `pin.contains_key("ket_nghia")` instead of checking truthy non-false/non-null values (`arcs_climax.rs:37-41`, `verb_manuals.rs:52`). (2) Audited all `"ket_nghia"` pin checks in `sim-story`. (3) Add `can_pair_marry_ex` guard to `pick_forced_arc_partner` for `"forbidden_bond"`, and share a `has_active_pin_key(pin, key)` helper (`pin.get(key).is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null))`).

#### `RC4B-P2-11` `[REGRESSION]` — `refresh_rumor_leads` slices `take(news_slots)` before filtering `ev.news`
- **Sources:** `R7-H10-P2-01` | **Locations:** `v2/crates/sim-story/src/quests/board.rs:462-488`
- **Root-Cause Diagnosis:** (1) `.rev().take(news_slots)` truncated raw events before filtering `ev.news == Some(true) && !ev.text.is_empty()`, posting `0` news leads whenever the latest 4 events were non-news. (2) Checked `quests/board.rs`. (3) Swap `.filter(...)` BEFORE `.take(news_slots)`.

#### `RC4B-P2-12` `[REGRESSION]` — `ask_work_with_templates` uses global seasonal offer counter instead of per-player
- **Sources:** `R7-H10-P2-02` | **Locations:** `v2/crates/sim-story/src/quests/service_offers.rs:68-80`
- **Root-Cause Diagnosis:** (1) Keyed counter as `offers_count_{abs_season}` instead of `offers_count_{actor_id}|{abs_season}` (`quest_service.gd:391`), sharing the cap across heir succession in the same season. (2) Checked `service_offers.rs`. (3) Scope the counter key by `{actor_id}|{abs_season}`.

#### `RC4B-P2-13` `[REGRESSION]` — `grant_insight` grants Nascent Soul insight at Hóa Thần (`realm_index >= 3`) & `grant_above_cap_item` omits `quest_kind == "legendary"` check
- **Sources:** `R7-H10-P2-03`, merged `R7-N10-P3-01` | **Locations:** `v2/crates/sim-story/src/quests/rewards.rs:225, 343-351`
- **Root-Cause Diagnosis:** (1) Checked `p.realm_index < 3` instead of `p.realm_index != 3` (`quest_service.gd:1686`) and omitted `quest_kind == "legendary"` gate on `grant_above_cap_item` (`quest_service.gd:1506`). (2) Audited `quests/rewards.rs`. (3) Require `p.realm_index == 3` in `grant_insight` and `quest_kind == "legendary"` in `grant_above_cap_item`.

#### `RC4B-P2-14` `[REGRESSION]` — Lore/rumour interaction verbs (`share_news`, `drink_rumour`, `describe_person`, `ask_history_lore`) are memory-only stubs
- **Sources:** `R7-H10-P2-04` | **Locations:** `v2/crates/sim-story/src/interaction/verb_effects.rs:481-488`
- **Root-Cause Diagnosis:** (1) Recorded a bare memory while spending `talk_cnt` and cooldown without querying unseen world news/rumours/history lore or returning `"nothing_new"` (`interaction_service.gd:2255-2263`). (2) Checked `verb_effects.rs`. (3) Query recent unseen `db.events` (`news == true` / lore / person deeds), track seen IDs on actor flags/extras, return localized lore/news text in `outcome.line`, and return `"nothing_new"` (refunding cooldown/talk count) when nothing unseen exists.

#### `RC4B-P2-15` `[REGRESSION]` — `apply_guide_place` mutates global `pl.hidden = false` and ignores `!pl.open`
- **Sources:** `R7-H10-P2-05` | **Locations:** `v2/crates/sim-story/src/interaction/verb_effects_ext.rs:379-415`
- **Root-Cause Diagnosis:** (1) Mutated world-global `pl.hidden = false` instead of recording per-player discovery (`MapKnowledge` / player discovery flag) and failed to skip closed places (`pl.open == Some(false)`). (2) Checked `verb_effects_ext.rs`. (3) Skip places with `pl.open == Some(false)` and record discovery in player knowledge/flags rather than mutating global `pl.hidden`.

#### `RC4B-P2-16` `[REGRESSION]` — `f7_trait_conflict` applies heart-demon `tam_ma` after verb effects
- **Sources:** `R7-H10-P2-06` | **Locations:** `v2/crates/sim-story/src/interaction/verbs.rs:388-425`
- **Root-Cause Diagnosis:** (1) Applied `f7_trait_conflict` `tam_ma` penalty AFTER dispatching verb effects, preventing calming verbs (`exhort`, `counsel`, `share_tea`, `play_for`) from offsetting conflict `tam_ma` when starting at `0` (`interaction_service.gd:563-570`). (2) Checked `verbs.rs`. (3) Apply `f7_trait_conflict` `tam_ma` delta BEFORE verb effect dispatch.

#### `RC4B-P2-17` `[PRE-EXISTING]` — `yearly_attitude_drift` is missing from `interaction/season_tick.rs`
- **Sources:** `R7-H10-P2-07` | **Locations:** `v2/crates/sim-story/src/interaction/season_tick.rs:1-140`
- **Root-Cause Diagnosis:** (1) `season_tick.rs` never ported oracle `interaction_service.gd:2635-2645` (`yearly_attitude_drift`), so met NPC attitudes never drifted `1` pt/year toward computed opinion. (2) Checked `season_tick.rs`. (3) On Spring (`season == 0`), drift every met living NPC's `attitude` by `±1` toward their baseline computed opinion (clamped `-100..=100`).

#### `RC4B-P2-18` `[REGRESSION]` — `beast_tide` / `demonic_incursion` parity gaps vs v1
- **Sources:** `R7-H10-P2-08` | **Locations:** `v2/crates/sim-story/src/evergreen/mod.rs:112-168, 398-440`, `v2/crates/sim-story/src/evergreen/state.rs:574-582`
- **Root-Cause Diagnosis:** (1) Selected target region uniformly instead of scoring war/low-loyalty/ma/wild-beasts, hardcoded `6` seasons instead of `crisis_duration_seasons: 8`, mutated base `pl.danger` (including hidden places), compounded `base_haz * crisis_mult`, omitted `provinces[..]["beast_tide_hazard"]` updates & `vassal_loyalty_penalty: 4.0`, and omitted `evergreen_beast_tide_region_<rid>` flag (`evergreen_world_cycles.gd:1453-1605`). (2) Checked `evergreen/{mod,state}.rs`. (3) Align region scoring, 8-season duration, `provinces[..]["beast_tide_hazard"]` (leaving hidden places / base `pl.danger` clean), `vassal_loyalty_penalty`, and regional flag naming with oracle.

#### `RC4B-P2-19` `[PRE-EXISTING]` — `prodigy_wave` skips talent scoring, promotion, reputation, and 8-season duration
- **Sources:** `R7-H10-P2-09` | **Locations:** `v2/crates/sim-story/src/evergreen/mod.rs:584-609`, `v2/crates/sim-story/src/evergreen/state.rs:650-678`
- **Root-Cause Diagnosis:** (1) Picked uniformly from `age <= 35 && realm < 4`, gave flat `tu_vi`, and held claims for `40` seasons instead of scoring `khi_van + can_cot + realm * 25 + stage * 6`, promoting stage/realm + `reputation += 25`, and expiring after `8` seasons (`evergreen_world_cycles.gd:3100-3225`). (2) Checked `evergreen/{mod,state}.rs`. (3) Port talent scoring, stage/reputation promotion, and 8-season wave flag & claim expiry.

#### `RC4B-P2-20` `[REGRESSION]` — `pick_secret_realm_place_id` does not exclude `hidden` or closed places and writes `secret_realm_open` instead of `evergreen_secret_realm_active`
- **Sources:** `R7-H10-P2-10` | **Locations:** `v2/crates/sim-story/src/evergreen/state.rs:528-562`, `v2/crates/sim-story/src/evergreen/mod.rs:370`
- **Root-Cause Diagnosis:** (1) Omitted `!pl.hidden.unwrap_or(false)` and `pl.open != Some(false)` checks in candidate filter, and wrote flag `secret_realm_open` instead of v1's `evergreen_secret_realm_active`. (2) Checked `evergreen/{mod,state}.rs`. (3) Filter `!pl.hidden.unwrap_or(false) && pl.open != Some(false)` and write `evergreen_secret_realm_active` (keeping `secret_realm_open` alias if any v2 UI reads it).

#### `RC4B-P2-21` `[PRE-EXISTING]` — `compute_power_score_with_regs` counts WIP Great Projects and reads stale `extras["war_wins"|"renown"]`
- **Sources:** `R7-H10-P2-11` | **Locations:** `v2/crates/sim-story/src/agency/dynamic_ages_score.rs:466-495`
- **Root-Cause Diagnosis:** (1) Counted `stage >= 1` WIP Great Projects instead of `3A::is_gp_complete_active(rec)` (`RC3A-P1-07`) and read unpopulated `sect.extras["war_wins"|"renown"]` instead of scanning `w_world_ledgers["wars"]` (last 20y) and `w_world_ledgers["dao_lineages"]`. (2) Checked `dynamic_ages_score.rs`. (3) Call `sim_world::provinces::great_projects::is_gp_complete_active(gp)` for `completed_gp` and derive 20-year war wins & lineage renown from `w_world_ledgers`.

#### `RC4B-P2-22` `[REGRESSION]` — `compute_coalition_friction_ex` diverges on overextension trigger and pact boost
- **Sources:** `R7-H10-P2-12` | **Locations:** `v2/crates/sim-story/src/agency/dynamic_ages_score.rs:512-557`
- **Root-Cause Diagnosis:** (1) Returned inactive whenever `rho <= 1.50` even if `r1_region_share > 0.45`, OR'd share and tenure instead of ANDing, omitted `share_excess * 40.0` friction scaling, and omitted `1.25x` `coalition_pact_bonus` (`dynamic_ages_engine.gd:1049-1071`). (2) Checked `dynamic_ages_score.rs`. (3) Port exact v1 activation (`rho > 1.50 || (r1_region_share > 0.45 && overext_tenure_years >= 40)`), `share_excess * 40.0`, and `1.25x` `coalition_pact_bonus`.

#### `RC4B-P2-23` `[REGRESSION]` — `colocation.rs` drops shortlist weighting, combat power/escape rolls, and upset chance formula
- **Sources:** `R7-H10-P2-13` | **Locations:** `v2/crates/sim-story/src/agency/colocation.rs:145-225`
- **Root-Cause Diagnosis:** (1) Picked pairs uniformly ignoring `max_coloc_shortlist`/`coloc_base_hook_prob`/`coloc_outcome_weights_by_hook`, used realm-gap linear chance with immediate `npc_death` (no escape/talisman mitigation), and defined upset as `winner_realm < loser_realm` instead of `winner_pre_chance < upset_chance_threshold (0.35)`. (2) Checked `colocation.rs` (actor claims also added in `RC4B-P3-11`). (3) Apply shortlist/hook weights from `npc_agency.json`, Elo/power win probability with escape mitigation on lethal duels, and `winner_pre_chance < 0.35` upset criterion.

#### `RC4B-P2-24` `[PRE-EXISTING]` — Formula B `score_ambitions` omits `tie_pressure`, `world_pull`, and `memory_bias`
- **Sources:** `R7-H10-P2-14` | **Locations:** `v2/crates/sim-story/src/agency/ambition.rs:195-265`, `v2/crates/sim-story/src/agency/mod.rs:425`
- **Root-Cause Diagnosis:** (1) Simplified Formula B to `trait_bias + stage_bias`, omitting `tie_pressure`, `world_pull`, and `memory_bias`, gating `flee_danger` strictly on `injured`, and gating `trade_or_auction` on `purse < 200` (`npc_agency_engine.gd:1045-1105`). (2) Checked `ambition.rs` & `agency/mod.rs`. (3) Add `tie_pressure`, `world_pull`, and `memory_bias` terms to `score_ambitions` and align `flee_danger` / `trade_or_auction` gates with oracle.

#### `RC4B-P2-25` `[PRE-EXISTING]` — Emergent arcs skip stage-3 duels, intermediate `tie_effect`s, ripples, and family role filters
- **Sources:** `R7-H10-P2-15` | **Locations:** `v2/crates/sim-story/src/agency/arcs.rs:344-365`, `v2/crates/sim-story/src/agency/arcs_store.rs:410-454`
- **Root-Cause Diagnosis:** (1) Only ran duels at `stage >= 4`, skipped stage 1–3 `tie_effect`s / per-stage cooldowns / ripples, and `pick_new_arc_pair_from_pool` omitted family-specific role/realm/same-sect/hostility filters from `npc_emergent_arcs.json`. (2) Checked `arcs.rs` and `arcs_store.rs`. (3) Enforce per-family partner filters from `npc_emergent_arcs.json`, apply stage 1–3 `tie_effect`s/cooldowns, and trigger stage-3 duels where authored.

#### `RC4B-P2-26` `[PRE-EXISTING]` — `milestones.rs` omits 3 of 10 authored kinds and ignores its own low-diversity cadence helpers
- **Sources:** `R7-H10-P2-16`, merged `R7-N10-P3-03` | **Locations:** `v2/crates/sim-story/src/agency/milestones.rs:19-27, 79-142, 232-254`, `v2/crates/sim-story/src/agency/mod.rs:297-368`
- **Root-Cause Diagnosis:** (1) `MILESTONE_KINDS` omitted `usurp_elder_seat`, `claim_sect_elder_seat`, and `avenge_fallen_kin`; live `step_milestones_for` hardcoded `target_wait = 15 + salt % 9` instead of calling the already-implemented `is_cast_low_diversity`, `effective_ms_lull_start` (`0.65x`), `milestone_next_wait_season`, and `cast_quiet_trigger_prob`. (2) Audited `milestones.rs` & `agency/mod.rs`. (3) Add the 3 missing milestone kinds to `MILESTONE_KINDS` and wire `step_milestones_for` through the exported low-diversity cadence helpers.

#### `RC4B-P2-27` `[PRE-EXISTING]` — `TravelCostMatrix` omits `sea` lane speed and hub/road/sea shortest-path routing
- **Sources:** `R7-H10-P2-17` | **Locations:** `v2/crates/sim-story/src/agency/travel.rs:1-130`
- **Root-Cause Diagnosis:** (1) Loaded only `road`/`wilderness`/`flight` speeds and used straight-line Euclidean tile distance instead of shortest-path over the road/hub/sea-lane network. (2) Checked `agency/travel.rs`. (3) Load `sea` speed from config and route over place links (`road`/`sea`/hub edges) via Dijkstra with Euclidean wilderness fallback when disconnected.

#### `RC4B-P2-28` `[PRE-EXISTING]` — Arc claims expire mid-arc because `claim_until` is never extended on stage advance (`IC-W14-M1-03`)
- **Sources:** `R7_C03-P2-4` | **Locations:** `v2/crates/sim-story/src/agency/arcs.rs:335-385, 453`
- **Root-Cause Diagnosis:** (1) `claim_until = ctx.abs_season + stage_timeout` (`12` seasons) was written once at seeding, while `stage_started_season` reset on every stage advance; any arc lasting `> 12` seasons lost its claims mid-arc (`npc_arc_engine.gd:1362-1372`). (2) Audited `arcs.rs` and `arcs_store.rs`. (3) Whenever an active arc stays `SEEDED`/`STAGE_ACTIVE` or advances a stage, extend `claim_until = ctx.abs_season + stage_timeout` in BOTH `ActorClaims` and `claim_writes` (`w_npc_arcs["actor_claims"]`).

#### `RC4B-P2-29` `[PRE-EXISTING]` — `S10b` `dynamic_ages_telemetry` must re-settle unused `_ht_heirless_estate` after ruin diversion to preserve `dead_non_player_lt_nz == 0` (`IC-W14-M2-05`)
- **Sources:** `R7_C03-P2-2` (`4B` half paired with `3B` `RC3B-P2-06`) | **Locations:** `v2/crates/sim-story/src/agency/dynamic_ages_telemetry.rs:415-455`
- **Root-Cause Diagnosis:** (1) `dynamic_ages_telemetry.rs:423` diverted `_ht_heirless_estate` when a ruin formed, but never re-settled leftover deferred estates when no ruin formed that season (`dynamic_ages_engine.gd:558-563`), which is why `3B` had disabled `defer_ht_estate`. (2) Paired with `3B` `RC3B-P2-06`. (3) At the end of `S10b` telemetry/ruins pass, iterate any remaining dead NPCs carrying `extras["_ht_heirless_estate"]`, clear the flag, and invoke `sim_world::economy::settle_death(db, economy_config(), pid, None, false)` so `dead_non_player_lt_nz == 0` holds unconditionally every season.

### P3 (`11`)

#### `RC4B-P3-01` `[REGRESSION]` — `resolve_spouse_dialogue_ctx` leaks unmatched `late_dao_lu` strings (`"p_..."` / `cast_key`) and omits widowed `marital_status` check
- **Sources:** `R7-N10-P3-02` | **Locations:** `v2/crates/sim-story/src/interaction/dialogue_voice.rs:539-563`
- **Root-Cause Diagnosis:** (1) `.or(Some(trimmed))` returned raw unresolved `"p_..."` / snake_case `cast_key` tokens and ignored `marital_status` (`dialogue_voice.gd:955,983`). (2) Sibling of `RC4B-P1-08`. (3) Gate `late_spouse` on `marital_status` in `["vowed_widow", "widowed_open", "widowed"]` and suppress unresolved `"p_..."` or raw ID strings.

#### `RC4B-P3-02` `[PRE-EXISTING]` — `advance_quest_stage` lacks a `deadline_season` check, allowing overdue hooks to advance and claim crafted items
- **Sources:** `R7-N10-P3-04` | **Locations:** `v2/crates/sim-story/src/quests/service.rs:163-200`, `v2/crates/sim-story/src/quests/stages.rs:584`
- **Root-Cause Diagnosis:** (1) Unlike `submit_deliver`/`deliver_quest`/`trigger_stage_event`, `advance_quest_stage` omitted `abs_season >= deadline_season`, letting overdue quests steal `quest_craft_claimed_by` before season-end expiry. (2) Audited `service.rs` & `stages.rs`. (3) Enforce `abs_season < deadline_season` inside `advance_quest_stage` and `on_item_crafted`.

#### `RC4B-P3-03` `[PRE-EXISTING]` — `legendary` templates filtered instead of downgraded to `major` below Realm 2
- **Sources:** `R7-H10-P3-01` | **Locations:** `v2/crates/sim-story/src/quests/generator.rs:537`
- **Root-Cause Diagnosis:** (1) Filtered out `legendary` instead of downgrading rolled tier `legendary -> major` below Realm 2 (`quest_rules.gd:55-60`). (2) Checked `generator.rs`. (3) Downgrade rolled `"legendary"` tier to `"major"` when `applicant_realm < 2`.

#### `RC4B-P3-04` `[PRE-EXISTING]` — `reach` stage default `target_realm` at Realm 4 is already met
- **Sources:** `R7-H10-P3-02` | **Locations:** `v2/crates/sim-story/src/quests/generator.rs:678-686`
- **Root-Cause Diagnosis:** (1) `(applicant_realm + 1).min(4)` produced `target_realm == 4` for a Hóa Thần (`4`) player, generating an already-satisfied stage. (2) Checked `generator.rs`. (3) When `applicant_realm >= 4` and no explicit threshold exists, target next `stage` (or skip `"reach"` template at max realm/stage).

#### `RC4B-P3-05` `[PRE-EXISTING]` — `accept_direct_offered_quest` / `accept_quest` offer hygiene gaps
- **Sources:** `R7-H10-P3-03` | **Locations:** `v2/crates/sim-story/src/quests/service_offers.rs:197-199, 260-293`
- **Root-Cause Diagnosis:** (1) Expired direct offers returned `"quest_expired"` without updating `status = "expired"`, and `accept_quest` did not check `issuer_id` liveness/co-location/hostility for person-offered quests. (2) Checked `service_offers.rs`. (3) Mark expired direct offers `status = "expired"` on rejection and verify issuer liveness/non-hostility on person-direct accept.

#### `RC4B-P3-06` `[REGRESSION]` — `apply_run_threat` omits `"bold"` trait weight and ambush scene launch
- **Sources:** `R7-H10-P3-05` | **Locations:** `v2/crates/sim-story/src/interaction/verb_effects_ext.rs:249-265`
- **Root-Cause Diagnosis:** (1) Checked only `"aggressive"` instead of `["aggressive", "bold"]` (`interaction_service.gd:1668`), defaulted `fail_att` to `-10` instead of `-15`, and set `threat_ambush_<npc>` without enqueueing an ambush followup/event. (2) Checked `verb_effects_ext.rs`. (3) Include `"bold"` in trait weight, default `fail_att = -15`, and enqueue ambush follow-up hook when triggered.

#### `RC4B-P3-07` `[PRE-EXISTING]` — `collect_pair_ties` ignores `pin_*` op prefixes and `"kind"` key in `w_tie_queue`
- **Sources:** `R7-H10-P3-06` | **Locations:** `v2/crates/sim-story/src/interaction/verb_manuals.rs:60-80`
- **Root-Cause Diagnosis:** (1) Only matched `"op": "pinned"` without handling `"pin_*"` prefixes or v1 `"kind"` keys (unlike `sim-world/src/ties/tie_parse.rs:30-31,58`). (2) Checked `verb_manuals.rs`. (3) Recognize `op.strip_prefix("pin_")` and `"kind"` fallback matching `tie_parse.rs`.

#### `RC4B-P3-08` `[PRE-EXISTING]` — `gt_damp` ignores non-standard Storyteller preset and `gp.history` logs yearly rows capped at `64`
- **Sources:** `R7-H10-P3-07` | **Locations:** `v2/crates/sim-story/src/agency/dynamic_ages_score.rs:92-96`, `v2/crates/sim-story/src/agency/dynamic_ages_gp.rs:582-592`
- **Root-Cause Diagnosis:** (1) Hardcoded `gt_damp = 0.62` instead of `0.78` when `!is_standard_st` (`dynamic_ages_engine.gd:778-782`), and appended every year capped at `64` instead of shift-only rows capped at `128`. (2) Checked both files. (3) Select `0.62` vs `0.78` from `w_storyteller_rules["preset"]`, and record shift-only rows capped at `128` in `gp.history`.

#### `RC4B-P3-09` `[REGRESSION]` — Non-numeric planted herb plot indices not reserved in `used_plots`
- **Sources:** `R7-H10-P3-08` | **Locations:** `v2/crates/sim-story/src/succession/estate.rs:194-199, 221-235, 565-574`
- **Root-Cause Diagnosis:** (1) `is_planted_herb` accepted string/object/bool plots while `planted_plot_index` parsed only `Number >= 0`, allowing inherited herbs to collide with `next_plot` starting at `0`. (2) Checked `estate.rs`. (3) Parse numeric strings in `planted_plot_index` and count non-numeric planted plots against `used_plots` slots so inherited herbs never collide.

#### `RC4B-P3-10` `[REGRESSION]` — Global `max_encounters_per_season` falls back to `max_coloc_per_place * 4` (`12`)
- **Sources:** `R7-H10-P3-09` | **Locations:** `v2/crates/sim-story/src/agency/config_loader.rs:36-49`
- **Root-Cause Diagnosis:** (1) Because `assets/data/npc_agency.json` defines `max_coloc_encounters_per_place: 3` without `max_coloc_encounters_per_season`, fallback `3 * 4 = 12` capped global co-location encounters across the entire continent to `12`/season. (2) Checked `config_loader.rs`. (3) Use oracle's realistic global seasonal cap default (e.g., `64` or uncapped beyond per-place `3`) when `max_coloc_encounters_per_season` is absent.

#### `RC4B-P3-11` `[PRE-EXISTING]` — `colocation.rs` ignores `ActorClaims`
- **Sources:** `R7_C03-P3-5` | **Locations:** `v2/crates/sim-story/src/agency/colocation.rs:100-175`
- **Root-Cause Diagnosis:** (1) `colocation.rs` never checked `claims.is_claimed(pid, None)` (or persisted `w_npc_arcs["actor_claims"]`), letting non-arc claimed NPCs (courtships, milestones, scripted events) get dragged into lethal co-location duels (`npc_colocation_resolver.gd:351-356, 939, 984`). (2) Paired with `RC4B-P1-05` & `RC4A-P1-09`. (3) Pass `&ActorClaims` into `colocation` and exclude non-arc claimed actors from random co-location encounter pairing.

---

## 9. Wave 14 M2 Verification Checklist

Before closing any M2 sub-lane (`3A`, `3B`, `4A`, `4B`):
1. **Zero compile/lint warnings:** `cargo clippy --manifest-path v2/Cargo.toml -p sim-world -p sim-story --all-targets -- -D warnings` -> `0` errors, `0` warnings.
2. **All tests + `56/56` mandatory Wave 14 P0/P1 regression tests green:** `cargo nextest run --manifest-path v2/Cargo.toml -p sim-world -p sim-story` -> `100%` PASS, `0` skipped.
3. **Hygiene gates:** Every edited/created `.rs` file `<= 780` LOC, `0` CR bytes (pure LF), `0` `#[allow]`/`#![allow]`/`#[expect]`, `0` `unsafe`/`HashMap`/`HashSet`/`sort_unstable`/`.unwrap()`/`.expect()`/`panic!()` in non-test `src/`.
4. **Conservation & determinism:** Zero `dead_non_player_lt_nz > 0`, `ledger_gap == 0.0`, ADR-0002 zero-prob & keyed war RNG isolation, ADR-0017 Winter compaction watchlist isolation, and save/load/rollback parity on `ActorClaims` + `RatingBgService`.
