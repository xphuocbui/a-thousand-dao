# Round 8 Consolidation & Root-Cause Interrogation — Mega-Domain 2 (`sim-world` & `sim-story`)

- **Consolidator:** `r8c-m2-world-story`
- **Reports Interrogated (9):** `R8_N07.md`, `R8_H07.md`, `R8_N08.md`, `R8_H08.md`, `R8_N09.md`, `R8_H09.md`, `R8_N10.md`, `R8_H10.md`, plus `R8_C03.md` (`sim-world`/`sim-story` slice locked 1:1 on board #295/#296/#297)
- **v1 Historical Test Migration Blueprint Folded In:** `R8_T01_v1_test_gap.md` clusters **`M10–M13`** (`sim-world` -> `3A`/`3B`) & **`M14–M17`** (`sim-story` -> `4A`/`4B`)
- **Sub-Lanes Owned:** `3A`, `3B`, `4A`, `4B` (read-only on code; strict LF, `0` CR)
- **Verification Basis:** Live `v2/` working tree, `assets/data/*.json`, and v1 oracle (`C:\Users\xphuo\IdeaProjects\my-game-oracle`)

---

## 1. Executive Summary & Exact Accounting

### 1.1 Per-Report Raw-to-Consolidated Accounting (`raw_in == merged_into_RCs + rejected_FPs + routed_to_partner`)

| Source Report | Sub-Lane(s) | Raw In (P0/P1/P2/P3) | Merged into M2 RCs | Rejected FPs | Routed to Partner | Identity Check |
|---|---|---:|---:|---:|---:|---|
| `R8_N07.md` | `3A` | **19** (3/7/6/3) | 19 | 0 | 0 | `19 == 19 + 0 + 0` PASS |
| `R8_H07.md` | `3A` | **13** (0/3/6/4) | 13 | 0 | 0 | `13 == 13 + 0 + 0` PASS |
| `R8_N08.md` | `3B` | **19** (1/5/9/4) | 19 | 0 | 0 | `19 == 19 + 0 + 0` PASS |
| `R8_H08.md` | `3B` | **27** (0/6/11/10) | 25 | 2 | 0 | `27 == 25 + 2 + 0` PASS |
| `R8_N09.md` | `4A` | **20** (0/10/7/3) | 20 | 0 | 0 | `20 == 20 + 0 + 0` PASS |
| `R8_H09.md` | `4A` | **20** (0/6/8/6) | 20 | 0 | 0 | `20 == 20 + 0 + 0` PASS |
| `R8_N10.md` | `4B` | **26** (2/10/11/3) | 26 | 0 | 0 | `26 == 26 + 0 + 0` PASS |
| `R8_H10.md` | `4B` | **29** (0/7/12/10) | 27 | 2 | 0 | `29 == 27 + 2 + 0` PASS |
| `R8_C03.md` | Shared (`3B/4B` + M1 + M3) | **13** (0/5/4/4) | 6 | 0 | 7 (`6` M3 + `1` M1) | `13 == 6 + 0 + 7` PASS |
| **TOTAL** | **`3A/3B/4A/4B`** | **186** (6/59/74/47) | **175** | **4** | **7** | **`186 == 175 + 4 + 7` PASS** |

### 1.2 Verified Consolidated RC Totals by Sub-Lane

| Sub-Lane | Crate / Domain | P0 | P1 | P2 | P3 | Total RCs | v1 Test Clusters (`R8_T01`) |
|---|---|---:|---:|---:|---:|---:|---|
| **`3A`** | `sim-world` Economy, Auctions, Provinces | 3 | 7 | 9 | 5 | **24** | `M10`, `M11` (24 v1 suites, ~1,260 LOC) |
| **`3B`** | `sim-world` Sects, Ties, Demographics, Pruning, BuildGen, RatingBgCompile | 1 | 8 | 15 | 9 | **33** | `M12`, `M13` (9 v1 suites, ~960 LOC) |
| **`4A`** | `sim-story` Events, Scripted, CastLife, DataCache, StoryFacts | 0 | 10 | 10 | 7 | **27** | `M14`, `M15`, `M16` (19 v1 suites, ~2,000 LOC) |
| **`4B`** | `sim-story` Quests, Interaction, Agency, Evergreen, Succession | 2 | 14 | 19 | 10 | **45** | `M17` (13 v1 suites, ~680 LOC) |
| **M2 TOTAL** | **`sim-world` + `sim-story`** | **6** | **39** | **53** | **31** | **129** | **`M10–M17` (8 files, 65 v1 suites, ~4,900 LOC)** |

### 1.3 Systemic Root-Cause Themes Across M2

1. **Wave 13/14 Fix-Interaction Regressions (`~55%` of P0/P1s):** Targeted single-bug fixes introduced systemic bugs at adjacent seams because invariants were enforced locally instead of structurally:
   - Adding `active_open` live-auction cleanup to `cleanup_for_detach` without gating on player identity (`RC15-3A-P0-01`).
   - Adding `claim_writes` renewal in `arcs.rs` while `arcs_store.rs` still applied `claim_clears` before `claim_writes` (`RC15-4B-P0-01` — even documented in a workaround comment at `sim-session/src/ticker/runtime.rs:224-226`!).
   - Adding `pending_upkeep` without checking `upkept` (`RC15-3A-P0-03`), `p_maxeff` without removing `.min(p_hi)` from the step clamp (`RC15-3A-P1-05`), `w_world_ledgers` GP readers inside a `.take()` window (`RC15-4B-P1-01`), `reconcile_quest_orphaning` without Rule 10 stage-end orphan completion (`RC15-4B-P0-02`), and `restore_pending_batch` without clearing `active_ratings` (`RC15-3B-P1-01`).
2. **Dual-Store & Schema Split Drift:** Maintaining parallel in-memory vs persisted maps (`ActorClaims` vs `w_npc_arcs["actor_claims"]`, `RatingBgService::active_ratings` vs `db.ratings`, `meta["pacing"]["season_counts"]` scoped vs unscoped keys, `started_year` vs `start_year`, `renown` vs `renown_points`, `tier` vs `realm_index`, `known_diagrams` string vs object, `insect_colonies` array vs object) caused silent drops across save/load and live ticks.
3. **Hardcoded Rust Fallback Drift vs `assets/data/*.json`:** `grow_minor_sites`, `step_crafted_classes`, `config_defaults.rs`, `map_production.rs`, `effects_artifact.rs`, `quests/rewards.rs`, and `EquipConfig::from_game_data` embedded stale numbers that diverge 2.5x–128x from live JSON.
4. **Incomplete Feature/Hook Wiring from v1 Oracle:** `tally_halls`, `CraftEconomy.draw_inputs`, `npc_death` event logging (`tick_death`/`tick_duel_kill`), quest item-share & `outcomes` / warscore / `evaluate_defeat_hold`, `call_favour`, `insect_colonies` inheritance, `att0` first meeting, and `DaoLineages` (`C03-P2-4`).

---

## 2. Locked Cross-Lane Contracts (`IC-W15-*`)

All cross-crate contracts were verified against live code and ACKed on the swarm board (#295, #296, #297, #298):

| Contract ID | Producer -> Consumer | Locked Specification | Source RCs / Board Seq |
|---|---|---|---|
| **`IC-W15-M2-01`** | M1 `2A` (`sim-rules/src/items/slots.rs:120-121`) -> M2 `4A` + all 11 callers | `EquipConfig::from_game_data(gd)` defaults `cap2_slots` & `cap3_slots` to `1.0` (matching `EquipConfig::default()`) when `gd.dao_do_capabilities` is empty, preventing Cap #2/#3 slot zeroing. | `RC15-4A-P1-08`, `RC15-4A-P1-04` (#295, ACK #296) |
| **`IC-W15-M2-02`** | M1 `1B` (`sim-state/src/session_state.rs`, `import_keys.rs`, `save_sparse_world.rs:628-647`) -> M2 `3B` (`rating_bg_compile/persist.rs`) | Add `#[serde(default)] pub max_fights: i64` on `RatingPanelRecord`, add `"max_fights"` to `RATING_PANEL_KEYS`, encode in Tag-3 via bit `0x08` of `rm` bitmask (`rm & !0x0F`, backward-compat `0` default). `3B` writes `panel_max_fights` to `max_fights` (preserving `start_k` strictly for rank index) with legacy fallback `if rec.max_fights > 0 { rec.max_fights } else { rec.start_k }`. | `RC15-3B-P1-06` (#295, ACK #296) |
| **`IC-W15-M2-03`** | M2 `3A` (`auctions/clearing_deliver.rs:304`, `provinces/great_projects_tick.rs:536`) -> M3 `5A`/`5B` | Preserve `pub fn cleanup_for_detach(db: &mut WorldDb, person_id: PersonId) -> i64` signature unchanged; gate `active_open` resolution strictly on `db.ledger.player_id() == Some(person_id) \|\| db.people.get(person_id).is_some_and(\|p\| p.is_player)` using current `w_clock` `abs_season` (fallback `fire_s`). `3A` guards `upkept` in `great_projects_tick.rs:536`; `5A` `turn_cult_death.rs:114` also skips non-upkept GPs. | `RC15-3A-P0-01`, `RC15-3A-P0-03` (#295, ACK #297) |
| **`IC-W15-M2-04`** | M2 `3B` (`rating_bg_compile/{service.rs,persist.rs}`) -> M3 `5B` (`ticker/runtime.rs:258`) | `RatingBgService::restore_pending_batch(&mut self, batch)` clears `self.active_ratings.clear()`, plus additive `pub fn hydrate_active_ratings_from_db(&mut self, db: &WorldDb)`. `restore_batch_state` keeps valid empty pending batches when `batch.season > 0`. `5B` calls `hydrate_active_ratings_from_db(db)` + `configure_from_gd(gd)` (`C03-P3-4`). | `RC15-3B-P1-01`, `RC15-3B-P2-02` (#295, ACK #297) |
| **`IC-W15-M2-05`** | M2 `3B` (`demographics/{mod.rs,duels.rs,s2_people.rs}`) -> M2 `4B` (`dynamic_ages_telemetry.rs`) & M3 `5B` (`ticker/mod.rs:651`) | `npc_death` settles immediately (`defer_ht_estate = false`) for mid-season kills (`mercy_perk`/`effects_world`/`god_mode`); additive `npc_death_deferred(db, req)` defers non-old-age Hóa Thần estates strictly on tick paths (`S5_duels`, `arcs.rs`, `colocation.rs`). `npc_death_inner` emits `"tick_death"` (`data: {dead, victim_id, cause, killer}`), `duels.rs` emits `"tick_duel_kill"` (`data: {winner, loser, victim_id, lethal: true, upset}`), `s2_people.rs` emits `"tick_breakthrough"` (`data: {person_id, realm_index}`). Confirmed `ticker/mod.rs:651` `collect_new_event_ids` captures all `(year, season)` events for `S10b`. | `RC15-3B-P0-01` (#295, ACK #297) |
| **`IC-W15-M2-06`** | M2 `3B` (`tick_ctx.rs`) + `4A` (`events/claims.rs`) + `4B` (`evergreen/tournament.rs`) <-> M3 `5A`/`5B` (`actions/{mod.rs,world_misc_ops.rs}`) | `3B` adds expiry-aware `ActorClaims::is_claimed_at` / `try_claim_at` / `owner_of_at`. `4A` `tick_s8_claims_prepass` unconditionally reconciles in-memory `ActorClaims` from `w_npc_arcs["actor_claims"]` (not only `is_empty()`), evicting dead/player/expired entries from BOTH stores. `4B` adds `resolve_player_tournament_challenge_with_claims(db, claims: Option<&mut ActorClaims>, ...)` (keeping wrapper delegating `None`); `5A` threads `claims: Option<&mut ActorClaims>` on `ActionCtx` into `world_misc_ops.rs:435`. | `RC15-4A-P1-09`, `RC15-4B-P1-04`, `RC15-3B-P3-08` (#295, ACK #297) |
| **`IC-W15-M2-07`** | M2 `3B` (`sects/members.rs:587`) -> M3 `5A` (`actions/sects_politics.rs:468`) | Preserve `apply_sect_lever(db, sect_id, dial, delta)` signature (deriving `abs_season` from `w_clock`, plus additive `apply_sect_lever_at`); persist `sect.extras["dial_bias"][dial] = {"dir": step, "expires_season": abs_season + 8}`, enforce `sect.status == "active"`, cap `compact_keeper` `expansion <= 1`. | `RC15-3B-P1-04` (#295, ACK #297) |
| **`IC-W15-M2-08`** | M2-internal: `3B` (`sects/works.rs`) <-> `3A` (`economy/world_money_treasury.rs`) | Zero struct-change parallel contract: when `build_best_with_gd` reserves budget in `works_saving` (even if `saved == avail`), `3B` sets `res.track = "saving".to_owned()` on existing `SectWorkResult`; `3A` treats `res.track == "saving" \|\| saved_after > saved_before + 1e-9` as `saved_for_work = true` and adds `used_saved` to `burned_total`. | `RC15-3A-P2-04`, `RC15-3B-P2-04` (#298) |
| **`IC-W15-M2-09`** | M2-internal: `4A` (`scripted/extra_mutations.rs`) <-> `4B` (`evergreen/auction.rs:240`) | `4A` enforces strict market locality in `apply_market_shock_val` (skip when `"sect"` absent, never global); `4B` `evergreen/auction.rs:240` resolves venue's market sect (`place_id -> region_id -> market_of_region -> sect_id`) and passes `"sect": venue_sect` so Grand Auction shocks its host market cleanly. | `RC15-4A-P1-02`, `RC15-4B-P3-09` (#298) |
| **`IC-W15-M3-01`** | M2 `4B` (`agency/{arcs.rs,arcs_store.rs}`) -> M3 `5B` (`soak_runner_eval.rs`, `ticker/helpers_cycles.rs`) | `4B` stamps `"fallback_reason"` (`"timeout"` \| `"actor_dead"` \| `"actor_missing"`) on every `"FALLBACK_RESOLVED"` arc and increments lifetime `"closed_total"` & `"fallback_timeout_total"` counters in `w_npc_arcs` (persisted across the 64-entry closed-arc cap). | `RC15-4B-P0-01` (#297, ACK #298) |

> **M1 `1A` Additive Heads-Up (#296):** `1A` (`R8_N02-P2-01`) restores `CastLifeEventsDef` omitted defaults (`max_fires: 1`, `max_scenarios_per_season: 4`, `max_courtships_per_season: 2`) and adds `same_sect: bool` & `season: i32` (`-1`) on `CastLifeScenarioDef` (`Default`-safe; `4A` `cast_life/scenario_match.rs` may honor them when `same_sect == true` or `season >= 0`).

---

## 3. Rejected False Positives (4) & Partner-Routed `R8_C03` Findings (7)

### 3.1 Rejected False Positives (Code + Oracle Proof)

| Raw ID | Claimed Defect | Rejection Verdict & Exact `file:line` Proof |
|---|---|---|
| **`R8_H08-P3-01`** | Modulo bias in `sects/economy_treasury.rs:425,485,587,626,656` (`(rng.randi() as usize) % pool.len()`) | **REJECTED FP (Exact v1 RNG Parity).** Oracle `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\sects\sect_economy.gd:687` uses `pool[rng.randi() % pool.size()]`. Switching to `rand_bounded` breaks deterministic RNG stream parity with v1. |
| **`R8_H08-P3-06`** | `pruning/events_auctions_aux.rs:320` retains all settled auctions at a `place_id` with any Claim Box | **REJECTED FP (Exact v1 Oracle Parity).** Oracle `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\world\world_ticker_pruning.gd:1374-1412` builds `claim_places[c_place] = true` and guards `if aid == "" or (pid_v != "" and claim_places.has(pid_v)): continue` verbatim. |
| **`R8_H10-15`** | `interaction/season_tick.rs:526-530` `compute_npc_opinion` ignores `en` when `target_regard >= 0` and double-counts when `< 0` | **REJECTED FP (Oracle-Verbatim Formula F3).** Identical to `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\character\npc_traits.gd:1708` (`op += tv - en + minf(target, en)`). Altering it without a GDD change breaks v1 parity. |
| **`R8_H10-27`** | `agency/arcs_store.rs:531` checks only `"op"` not `"kind"`, and `arcs_store.rs:693` `requires_hostility` accepts any tie | **REJECTED FP.** (1) `sim-world/src/ties/mod.rs:30-37` (`enqueue_tie_op`) unconditionally writes BOTH `"op"` and `"kind"` on every queued tie op (confirmed by `R8_H10`'s own Checked-OK table). (2) `assets/data/npc_emergent_arcs.json` has `requires_tie_or_hostility: false` / absent across all 8 families, and the field semantics literally permit any tie OR hostility (`arcs_store.rs:666, 693`). |

*(Severity downgrade noted: **`R8_H08-P1-06`** `demographics/admission.rs:152-175` downgraded **P1 -> P3** (`RC15-3B-P3-01`) because oracle `linh_can.gd:420-421` (`elements.has(id) or variants.has(id)`) also checks key presence; kept as a defensive P3 guard for malformed saves.)*

### 3.2 Partner-Routed `R8_C03.md` Findings (7 of 13; ACKed #295/#296/#297)

| Raw ID | Owner | Target Sub-Lane | Handoff Note |
|---|---|---|---|
| `R8_C03-P1-1` | `@r8c-m3-sess-edge` | `5B` | `sim-session/src/{lifecycle.rs:263,host.rs:318,ticker/runtime.rs:258}` NewGame ratings batch leak. |
| `R8_C03-P1-3` | `@r8c-m3-sess-edge` | `5B` | `sim-session/src/ticker/gd_bridge.rs:338-339` `coarse: true` + pair matchmaking + `PanelKnobs` (`sim-world/src/rating_bg_compile/service.rs:562` is correct). |
| `R8_C03-P2-2` | `@r8c-m3-sess-edge` | `5A`/`5B` | `sim-session/src/{host_hash.rs:208,host.rs:185}` `active_diagram_preset` persistence. |
| `R8_C03-P3-1` | `@r8c-m3-sess-edge` | `5A`/`5B` | Raw `tu_vi +=` in `world_misc_search.rs:517` & `helpers_player.rs:419` (M2 separately fixes `quests/service.rs:448` inside `RC15-4B-P1-05` and checks `agency/mod.rs:569` inside `RC15-4B-P2-09`). |
| `R8_C03-P3-2` | `@r8c-m3-sess-edge` | `5B` | `sim-session/src/{god_mode/ops_world.rs:531,host.rs:182}` `next_fight_seq` persistence. |
| `R8_C03-P3-4` | `@r8c-m3-sess-edge` | `5B` | Missing production caller in `sim-session/src/ticker/runtime.rs` for `RatingBgService::configure_from_gd` (`IC-W15-M2-04`). |
| `R8_C03-P3-3` | `@r8c-m1-found-rules` | `1B` | `sim-session/src/save_world.rs:367-470` `SaveMeta` header vs payload validation (ACKed #296). |

---

## 4. Sub-Lane `3A` — `sim-world` Economy, Auctions & Provinces (24 RCs: 3 P0, 7 P1, 9 P2, 5 P3)

### P0 RCs (`3A`)

#### `RC15-3A-P0-01` [P0] [REGRESSION] — `cleanup_for_detach` forcibly resolves living player's live auction on unrelated NPC death, dropping player's leading bid
- **Merged Raw IDs:** `R8-N07-01`
- **Verified Live Evidence:** `v2/crates/sim-world/src/auctions/clearing_deliver.rs:304-325` runs `active_open` resolution unconditionally; `v2/crates/sim-world/src/demographics/mod.rs:246-248` invokes `cleanup_for_detach(db, pid)` for **every dying non-beast person** (player and NPC alike). Passing `Some(dead_npc)` as `player_id` into `clearing::resolve_auction_npc_only(db, aid, fire_s, Some(person_id), false)` breaks `clearing.rs:390-396` (discarding living player's leading bid), breaks `clearing_settle.rs:120` (`is_player_consignor` false), and stamps stale `fire_s` instead of current `w_clock` `abs_season`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 13/14 ported v1's player-only detach hook (`market_auctions_clearing.gd:1267-1325`) directly into `cleanup_for_detach` without noticing that v2 `demographics/mod.rs:247` shares `cleanup_for_detach` for non-player NPC deaths.
  - **Sibling sweep:** Audited all 5 production call sites of `cleanup_for_detach`: `demographics/mod.rs:247` (both player & NPC, BEFORE `try_switch_player`), `sim-session/src/lifecycle.rs:572` (old player, BEFORE `switch_player`), `sim-session/src/actions/observer.rs:163` (prev player, BEFORE `switch_player(None)`), `sim-session/src/actions/turn_cult_death.rs:57` (dying player, BEFORE `try_switch_player`), `sim-session/src/actions/story_life.rs:244` (already-detached predecessor on `succeed_heir` -> safe idempotent no-op).
  - **Structural fix design (`IC-W15-M2-03`):** Keep `pub fn cleanup_for_detach(db: &mut WorldDb, person_id: PersonId) -> i64` signature unchanged. Gate the `active_open` live-auction resolution loop strictly on `let is_detaching_player = db.ledger.player_id() == Some(person_id) || db.people.get(person_id).is_some_and(|p| p.is_player);`, and resolve `s_abs` from `db.world.w_clock` (`year * 4 + season`, falling back to `fire_s`). For non-player NPC deaths, ONLY cancel that NPC's own pending consigned lots and sweep their claim box.
  - **Writable files:** `v2/crates/sim-world/src/auctions/clearing_deliver.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3a_p0_01_npc_death_preserves_player_live_auction` in `world_econ_w15.rs`: open live auction with player `p1` leading bid and consigned lot; kill unrelated NPC `p99` via `cleanup_for_detach(&mut db, p99)`; assert auction stays `"open"`, `live_state["active"] == true`, `p1` remains leading bidder, and `p99`'s own consigned lot (if any) is cancelled; then detach `p1` and assert live auction resolves cleanly with `w_clock` `abs_season`.

#### `RC15-3A-P0-02` [P0] [PRE-EXISTING / PARTIAL REGRESSION] — `settle_lot` lacks `alive` guard on non-player consignor & winning NPC, breaching `dead_non_player_lt_nz == 0` and stranding won items on corpses
- **Merged Raw IDs:** `R8-N07-02`, `R8-H07-P2-05`
- **Verified Live Evidence:** `v2/crates/sim-world/src/auctions/clearing_settle.rs:292-304, 517-543, 667-681`. Step 1 (`clearing_settle.rs:253`) calls `settle_dead_npc_balance_if_needed`, but Step 3 pays `m1 + m2` directly into `Holder::Npc(consignor_pid)` without checking `p.alive` or sweeping the balance; winning NPC `w_pid` is never checked for `alive`, allowing a dead elder finalist to draw `s_part = hammer` from their living sect treasury and receive the item via `db.set_item_owner(iid, Some(dead_winner_id))` (`clearing_deliver.rs:186`). `bidding.rs` interactive entry points (`auction_bid`/`auction_pass`/`auction_leave`) only call `sweep_dead_npc_lots` on `auction_enter` (`bidding.rs:237`), not on subsequent bids/passes/leaves.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original port omitted `alive` guards inside `settle_lot`; Wave 13/14 added `settle_dead_npc_balance_if_needed` to Step 1 escrow refund (`clearing_settle.rs:253`) while missing Step 3 sale proceeds and winner liveness.
  - **Sibling sweep:** Checked all 4 `settle_lot` callers (`bidding.rs:455, 629, 689`, `clearing.rs:411`) and `clearing_deliver.rs:101, 186` (`handle_unsold_item` checks `p.alive`, `handle_sold_item` does not).
  - **Structural fix design:** Inside `settle_lot`: (a) reject non-player `winner_info` when `!db.people.get(w_pid).is_some_and(|p| p.alive)` (fall through to unsold or next living bidder so no sect pays for or delivers to a corpse); (b) if `!is_player_consignor` and `consignor_pid` is dead, either cancel/unsold before payment OR immediately invoke `settle_dead_npc_balance_if_needed(db, cpid)` after `m1 + m2` so `dead_non_player_lt_nz == 0` is invariant; (c) invoke `sweep_dead_npc_lots(db, aid)` in `bidding.rs` (`auction_bid`/`auction_pass`/`auction_leave`) and purge dead NPCs from `live_state.bidders`.
  - **Writable files:** `v2/crates/sim-world/src/auctions/clearing_settle.rs`, `v2/crates/sim-world/src/auctions/bidding.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3a_p0_02_settle_lot_dead_winner_and_dead_consignor` in `world_econ_w15.rs`: (1) dead elder winner with active sect treasury must NOT win lot, must NOT debit sect, and must NOT own item; (2) dead consignor settled via `settle_lot` must leave `db.ledger.balance(&Holder::Npc(dead_cons)) == 0.0` and `assert_clean_world`.

#### `RC15-3A-P0-03` [P0] [REGRESSION] — `great_projects_tick::season_step` applies `pending_upkeep < 0` to permanent (`upkept == false`) Great Projects, permanently bricking them
- **Merged Raw IDs:** `R8-N07-03`
- **Verified Live Evidence:** `v2/crates/sim-world/src/provinces/great_projects_tick.rs:536-557` applies `flag < 0` (`standing_state = "unpaid"`, `unpaid_seasons += 1`, `decay`) unconditionally without checking `cached_kind_spec(&rec.kind).upkept`. In `assets/data/great_projects.json`, 6/10 kinds have `"upkept": false` (`linh_mach_cu`, `linh_dien`, `thien_the`, `hai_de`, `tang_kinh_cac`, `tinh_that`). Live `v2/crates/sim-session/src/actions/turn_cult_death.rs:114-120` stamps `pending_upkeep = -1` on any player-owned GP regardless of `upkept`; because upkeep billing skips non-upkept GPs (`project_upkeep == 0.0`), nothing can ever stamp `pending_upkeep = 1`, permanently bricking the wonder (`effective_stage == 0`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 13/14 ported `pending_upkeep` from `great_projects_sim.gd:1890-1906` but omitted the `if stg <= 0 or not _Catalog.is_upkept(gd, kind): continue` guard and the `up_flag == 0` abandoned-own-ground fallback.
  - **Sibling sweep:** Swept all `pending_upkeep` writers (`great_projects_ops.rs:248-294`, `great_projects_tick.rs:466`, `sim-session/src/actions/turn_cult_death.rs:119`). `great_projects_ops.rs:240-294` checks `due <= 0.0` (so skips non-upkept), `great_projects_tick.rs:466` checks `due > 0.0`, leaving `great_projects_tick.rs:536` and `turn_cult_death.rs:119` (`IC-W15-M2-03` optional `5A` guard) unguarded.
  - **Structural fix design:** In `great_projects_tick.rs:539-557`, after `rec.pending_upkeep.take()`, skip upkeep state transitions whenever `rec.stage <= 0 || !cached_kind_spec(&rec.kind).upkept`; for `upkept == true` player own-ground GPs with `flag == 0` whose owner is dead or away, implement oracle `great_projects_sim.gd:1895-1906` unpaid increment.
  - **Writable files:** `v2/crates/sim-world/src/provinces/great_projects_tick.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3a_p0_03_permanent_gp_immune_to_negative_pending_upkeep` in `world_econ_w15.rs`: stamp `pending_upkeep = -1` on `tinh_that` (`upkept: false`, `stage: 2`) and run `season_step` for `ruin_n + 2` seasons -> assert `standing_state == "intact"`, `unpaid_seasons == 0`, `stage == 2`, `effective_stage == 2`; verify an `upkept: true` project (`tu_linh_dai_tran`) DOES transition to unpaid & decay.

### P1 RCs (`3A`)

#### `RC15-3A-P1-01` [P1] [REGRESSION] — `grow_minor_sites` hardcodes wrong density caps, 4x–128x wrong `site_grade_value`/`kind_value_mult`, wrong `reserve_seasons`, skips upgrading buildings, and never demotes on ruin
- **Merged Raw IDs:** `R8-N07-04`, `R8-H07-P1-03` *(test-mask companion noted in `R8-N07-19`)*
- **Verified Live Evidence:** `v2/crates/sim-world/src/provinces/provinces_season_steps.rs:312-428` vs `assets/data/map_resources.json`:
  - `grade_by_density` is `[[1.5,"large"],[1.2,"medium"],[0.0,"small"]]`, but Rust hardcodes `2.5 / 1.5` (making `"large"` unreachable since continent density clamps at `2.4`).
  - `site_grade_value` is `{minor: 250, small: 2500, medium: 10000, large: 40000}` & `kind_value_mult` is `{ore: 0.375, herb: 0.113, beast: 1.6, special: 0.42}`, but Rust hardcodes `60/120/260/500` and `1.0/1.0/1.0/1.2` (shrinking beast lairs 3.3x on minor->small upgrade; 128x low at large).
  - `reserve_seasons` is `60`, Rust hardcodes `40.0`.
  - Skips `state == "building"` even when `level > 0` (`L316`), aborts early on `levels_by_pk.is_empty()` / `p_lv <= 0` (`L333, L372`) preventing demotion to `"minor"` on building ruin, and reads `pl.density` instead of `qi.land_density`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 wrote `grow_minor_sites` with placeholder constants instead of loading `map_resources.json` fields, and `world_econ_w14_extra.rs:375-394` only tested `level: 1` (zero promotion).
  - **Sibling sweep:** Checked `provinces/map_production.rs` (`MapProductionConfig` already loads `unit_value` and `settle_w_by_kind` from `map_resources.json`, just missing `grade_by_density`, `site_grade_value`, `kind_value_mult`, `reserve_seasons`).
  - **Structural fix design:** Deserialize `grade_by_density`, `site_grade_value`, `kind_value_mult`, `reserve_seasons` (with exact `map_resources.json` defaults) into `MapProductionConfig`; keep `level > 0` during `state == "building"`; remove early returns so `p_lv == 0` demotes back to `"minor"`; read `pl.qi["land_density"]` falling back to `pl.density`.
  - **Writable files:** `v2/crates/sim-world/src/provinces/map_production.rs`, `v2/crates/sim-world/src/provinces/provinces_season_steps.rs`, `v2/crates/sim-world/tests/world_econ_w14_extra.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3a_p1_01_grow_minor_sites_exact_json_tables_and_demotion` in `world_econ_w15.rs` (+ tighten `world_econ_w14_extra.rs:375-394`): test `level = 2..4` promotions (`minor -> small -> medium -> large` at `land_density = 1.6`) for `ore`, `herb`, `beast`; assert exact `base_output` (`2500*1.6/uv` etc.) and `reserve_max = 60.0 * base_output`; ruin building and assert demotion back to `"minor"`.

#### `RC15-3A-P1-02` [P1] [PRE-EXISTING] — `ProvinceBuildings.tally_halls` completely absent from `s6_provinces`, leaving `sect.halls` and `region.halls` permanently stale
- **Merged Raw IDs:** `R8-N07-05`
- **Verified Live Evidence:** Zero hits for `tally_halls` across all `v2/crates/`. Active live readers (`sim-rules/src/character/stat_sheet_phases.rs:207`, `sim-session/src/actions/refining_commission.rs:90`, `sim-world/src/economy/world_economy_local.rs:638`, `sim-world/src/rating_bg_compile/ephemeral_key.rs:312`, `sim-session/src/host_hash.rs:280`) read stale/empty `sect.halls` and `region.halls`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original `s6_provinces` port omitted `ProvinceBuildings.tally_halls(gd, db, lazy_pv)` (`provinces_season.gd:48`, `province_buildings.gd:851-912`).
  - **Sibling sweep:** Checked all `.halls` consumers; `world_economy_local.rs:629-638` already falls back to `reg.halls` and `refining_commission.rs:90` reads `sect.halls`.
  - **Structural fix design:** Implement `pub fn tally_halls(db: &mut WorldDb)` in a new helper `v2/crates/sim-world/src/provinces/buildings_halls.rs` (keeping `buildings.rs` at 726 LOC and `provinces_season.rs` at 753 LOC well under 780!) matching `province_buildings.gd:851-912` (live/unpaid/ruined status, hall kinds, `value_per_member` scaling), and invoke it at the end of `s6_provinces`.
  - **Writable files:** `v2/crates/sim-world/src/provinces/buildings_halls.rs` (new, `<= 200` LOC), `v2/crates/sim-world/src/provinces/mod.rs`, `v2/crates/sim-world/src/provinces/provinces_season.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3a_p1_02_tally_halls_updates_and_clears_sect_and_region_halls` in `world_econ_w15.rs`: build `alchemy_hall` level 3 in sect province, run `s6_provinces`, assert `sect.halls["alchemy_hall"]` and `region.halls["alchemy_hall"]` update; mark building unpaid/ruined, re-run `s6_provinces`, assert hall levels clear cleanly.

#### `RC15-3A-P1-03` [P1] [REGRESSION] — Consigned `is_fee_self_sub` corrupts `hammer` (`hammer < reserve`), zeroes `fee_eff`, and under-debits `sect_budgets_rem`
- **Merged Raw IDs:** `R8-N07-06`, `R8-N07-19`
- **Verified Live Evidence:** `v2/crates/sim-world/src/auctions/clearing_settle.rs:551-568, 646-671`: when `is_fee_self_sub == true` (`leg_4 = 80`, `m4_i = 0`), lines 648–652 write `fee_eff = m3_i + 0 = 0`, `s_part = 720`, `hammer = 720 < reserve (800)`, and debit `sect_budgets_rem` by `720` instead of `800`. Masked by weak assertions in `world_econ_w13_extra.rs:198-206`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 13 fix (`RC03-P1-11`) zeroed `m4` so `credit_sect_fee` wouldn't inflate `auction_fee_income` on self-subsidy, but forgot to keep `eff_m4 = leg_4` for `fee_eff`/`s_part`/`hammer`/`legs`/`sect_budgets_rem` accounting (`market_auctions_clearing.gd:1639-1660`).
  - **Sibling sweep:** Checked all other legs (`m1..m4`) in `clearing_settle.rs`; only `m4` has the `is_fee_self_sub` zeroing branch.
  - **Structural fix design:** Compute `let eff_m4 = if is_fee_self_sub { leg_4 } else { m4_i };`; pass actual moved `m3 + m4` to `credit_sect_fee`, while setting `fee_eff = m3_i + eff_m4`, `s_part = m2 + eff_m4`, `hammer = p_part + s_part`, `legs = [m1, m2, m3_i, eff_m4]`, and debiting `sect_budgets_rem` by `s_part`.
  - **Writable files:** `v2/crates/sim-world/src/auctions/clearing_settle.rs`, `v2/crates/sim-world/tests/world_econ_w13_extra.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.
  - **Mandatory Regression Test Spec:** Tighten `world_econ_w13_extra.rs:198-206` + `rc15_3a_p1_03_consigned_fee_self_sub_accounting` in `world_econ_w15.rs`: assert `res_cons.hammer == 800`, `res_cons.fee_eff == 80`, `res_cons.s_part == 800`, `res_cons.seller_net == 720`, `budgets["s1"] == initial - 800`, and `auction_fee_income` unchanged.

#### `RC15-3A-P1-04` [P1] [REGRESSION] — `step_crafted_classes` hardcodes 4.5x/2.75x military demand shares, mis-normalizes realm weights, synthesizes demand at zero `mil_spend`, overwrites `out` with `plan`, and drifts `plan_ref`
- **Merged Raw IDs:** `R8-N07-07`, `R8-H07-P1-01`, `R8-H07-P2-01`
- **Verified Live Evidence:** `v2/crates/sim-world/src/economy/world_economy_cal.rs:273-385` vs `assets/data/economy.json:208-213` (`military: {ore: 0.42, beast: 0.28, artifact: 0.2, talisman: 0.1}`) & `craft_economy.gd:449-453, 556, 1150, 1230-1310`: hardcodes `0.45`/`0.55`, divides by global `hb_sum` instead of per-kind tier weight sum, falls into fallback `(base * share).max(d_min)` when `has_heads && mil_spend <= 0.0`, reads `num("plan").or_else(|| num("out"))` overwriting real throttled `out`, clamps `cap = player_cap * d_pre.max(d_min)` and `ref_next` with `d_v.max(d_min)`, and maps `"talisman"` input price to unweighted `"beast"`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 rewrite of `step_crafted_classes` approximated `craft_economy.gd` formulas with hardcoded constants and flipped `out`/`plan` precedence; `world_econ_w14.rs` initialized `plan == out == 20.0`, masking the overwrite.
  - **Sibling sweep:** Checked all crafted classes (`pill`, `talisman`, `artifact`) in `world_economy_cal.rs` and `world_economy.rs`.
  - **Structural fix design:** Read `mil_share` from `cfg.demand.mix["military"][&kind]` (fallback `0.10`/`0.20`); normalize realm weights over `kind`'s tier range; return `0.0` when `has_heads && kind != "pill" && mil_spend <= 0.0`; read `out` (or `plan * fill_now`) before `plan` so input shortages throttle `out_v`; use `player_cap * d_pre` and `plan_ref + rho_ref * (d_v - plan_ref)`; compute input price from recipe inputs (mapping talisman via recipe/herb+beast/ink rather than flat `beast`).
  - **Writable files:** `v2/crates/sim-world/src/economy/world_economy_cal.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3a_p1_04_crafted_military_shares_fill_throttling_and_plan_ref` in `world_econ_w15.rs`: verify `talisman`/`artifact` demand uses `0.10`/`0.20` from `economy.json`, `mil_spend == 0` yields `d_pre == 0`, `fill_now = 0.5` with `plan = 100` preserves `out = 50`, and `d_v == 0` decays `plan_ref` toward `0`.

#### `RC15-3A-P1-05` [P1] [REGRESSION] — Formula E price recovery violates `delta` step bound due to inverted `clamp_f64` bounds
- **Merged Raw IDs:** `R8-N07-08`
- **Verified Live Evidence:** `v2/crates/sim-world/src/economy/world_economy.rs:625-641` and `v2/crates/sim-world/src/economy/world_economy_cal.rs:315-333`: when `p_prev = 3.0` (`p_maxeff`) recovers to normal `p_hi = 2.0` (`p_max`, `delta = 1.25`), `lo = (3.0 / 1.25) = 2.4 > hi = (3.0 * 1.25).min(2.0) = 2.0`. `gmath::clamp_f64` swaps inverted bounds, producing a `3.0 -> 2.0` cliff drop (1.5x, violating `delta = 1.25`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 13/14 added `p_maxeff` / dynamic `p_hi` while keeping `.min(p_hi)` on the step-rate clamp upper bound (at baseline `7e97463e8`, `p_maxeff` didn't exist so `p_prev <= p_hi` always held).
  - **Sibling sweep:** Audited all 11 `gmath::clamp_f64` calls in `sim-world/src/economy/` (`market_ops_quote.rs:45`, `world_economy.rs:458,633,637`, `world_economy_cal.rs:164,292,325,329`, `world_economy_flows.rs:393`, `world_economy_local.rs:384,389`). Only `world_economy.rs:637` and `world_economy_cal.rs:329` invert bounds; `world_economy_cal.rs:164` uses fixed `(p_min, p_max)`.
  - **Structural fix design:** Apply `p_hi` strictly to `target_p`, and clamp step transition via `gmath::clamp_f64(geom, pre_c.p_prev / delta, pre_c.p_prev * delta).clamp(p_min, p_maxeff)` in both `world_economy.rs:637` and `world_economy_cal.rs:329` (matching oracle `world_economy.gd`).
  - **Writable files:** `v2/crates/sim-world/src/economy/world_economy.rs`, `v2/crates/sim-world/src/economy/world_economy_cal.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3a_p1_05_formula_e_shortage_recovery_respects_delta` in `world_econ_w15.rs`: test raw & crafted class recovering from `p_prev = 3.0` (`p_max = 2.0`, `p_maxeff = 3.0`, `delta = 1.25`) with high cover; assert `p_next == 2.4` (`p_prev / delta`), NOT `2.0`.

#### `RC15-3A-P1-06` [P1] [PRE-EXISTING] — `s7_economy` omits `CraftEconomy.draw_inputs` raw drawdown, Formula C sect/works/settlement demand, shelved `cover`, `p_eff` pool draw, and post-tick economy hooks
- **Merged Raw IDs:** `R8-N07-09`, `R8-H07-P1-02`
- **Verified Live Evidence:** `v2/crates/sim-world/src/economy/world_economy.rs:326-344, 616-622, 657` & `world_economy_cal.rs:298-305, 343-355`: `0` hits for `draw_inputs`, `craft_in`, `chronic_shortage`, `shortage_streaks`, `black_market_heat`, `sync_sect_price`, and `0` writers for `mk_world_shares`. Raw `d_pre` omits sect track/works raw consumption & settlement labour weighting; `cover` uses un-shelved `after_exp` instead of `stock_sh + s_sh + imp - exp`; `draw` omits `p_eff` and `craft_in`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original `s7_economy` port simplified Formula C and omitted the raw->crafted input bridge (`craft_economy.gd:draw_inputs`) and post-tick shortage/heat/sect-price hooks; post-`7e97463e8` edits kept `after_exp` and `pre_c.d_pre` in pool draw.
  - **Sibling sweep:** Verified `world_economy.rs` (727 LOC) and `world_economy_local.rs` (722 LOC) are near 780 LOC — extract new `draw_inputs` + post-tick hooks into a dedicated helper module!
  - **Structural fix design:** Create `v2/crates/sim-world/src/economy/world_economy_craft_inputs.rs` (`<= 350` LOC) implementing: (a) `draw_inputs` deducting raw class inputs from market pools and writing real `fill_now` & `out = plan * fill_now` + `craft_in`; (b) Formula C sect track/works raw demand + settlement labour weight + `sub_floor` in `d_pre`; (c) shelved `cover` & `draw = exp + (d - craft_in).max(0.0) + spoil + over` (including `p_eff`); (d) post-tick `shortage_streaks`/`chronic_shortage`, `black_market_heat` decay, `sync_sect_price`, and `mk_world_shares` sync.
  - **Writable files:** `v2/crates/sim-world/src/economy/world_economy_craft_inputs.rs` (new), `v2/crates/sim-world/src/economy/mod.rs`, `v2/crates/sim-world/src/economy/world_economy.rs`, `v2/crates/sim-world/src/economy/world_economy_cal.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3a_p1_06_draw_inputs_throttles_crafted_and_post_tick_hooks` in `world_econ_w15.rs`: run `s7_economy` with empty raw herb pool -> assert pill `fill_now < 1.0` and `out < plan`; with stocked herb pool -> assert raw herb pool decreases by `craft_in`, `shortage_streaks` increments on chronic shortage, and `black_market_heat` decays each season.

#### `RC15-3A-P1-07` [P1] [PRE-EXISTING] — `settle_death` does not filter empty `sect_id`, swallows `Stash` transfer errors, and over-reports return value on failure
- **Merged Raw IDs:** `R8-N07-10`, `R8-H07-P3-03`
- **Verified Live Evidence:** `v2/crates/sim-world/src/economy/world_money_treasury.rs:250-275`: `msid` lacks `.filter(|s| !s.is_empty())`; if `sect_id == ""` (or `transfer` returns `Err`), `let _ = db.ledger.transfer(...)` swallows the error without falling back to `burn`, leaving `dead_non_player_lt_nz > 0`, and returns `moved_total + rem` regardless of actual settled amount.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Port missed `if ms != "":` (`world_money.gd:1945`) and assumed `transfer` cannot fail; post-`7e97463e8` return value assumed `rem` always cleared.
  - **Sibling sweep:** Audited all 4 `Holder::Stash` sites in `sim-world/src/`: `world_money_treasury.rs:271` (this RC), `sects/wars.rs:648` (`RC15-3B-P1-05`), `world_money_stipends.rs:109` (iterates `db.markets` with valid keys), `auctions/pool_refund.rs:279` (uses constant `REFUND_SRC_STASH`).
  - **Structural fix design:** Filter `sect_id` with `.filter(|s| !s.is_empty() && db.markets.contains_key(&format!("mk:{s}")))`, track actual `burned + transferred` amount, and unconditionally burn any remaining `db.ledger.balance(&who) > 0.0` at the end of the heirless branch so `db.ledger.balance(&who) == 0.0` is mathematically guaranteed.
  - **Writable files:** `v2/crates/sim-world/src/economy/world_money_treasury.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3a_p1_07_settle_death_empty_market_sect_falls_back_to_burn` in `world_econ_w15.rs`: give market `"sect_id": ""` and run `settle_death` on heirless dead NPC -> assert `db.ledger.balance(&Holder::Npc(dead)) == 0.0`, return value equals actual settled stones, and `assert_clean_world`.

### P2 RCs (`3A`)

#### `RC15-3A-P2-01` [P2] [REGRESSION] — `cave_abode_npc` permanently leaks retired ruin tiles into `taken` and breaches `ruin_cap` when all ruins are occupied
- **Merged Raw IDs:** `R8-N07-11`
- **Verified Live Evidence:** `v2/crates/sim-world/src/provinces/cave_abode_npc.rs:371-422`: retired ruins keep `tile` with `hidden = Some(true)`, yet `npc_season` marks every `db.places` tile as `taken` without skipping `hidden == Some(true)`; when `ruins.len() >= ruin_cap && recycle_idx.is_none()`, execution falls through to spawn a brand-new ruin exceeding `ruin_cap`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `place_or_recycle_ruin` hid retired places in-place rather than removing them, and forgot to skip hidden places in `taken` or return early when cap is full with no recyclable ruin.
  - **Sibling sweep:** Checked `cave_abode.rs` and `cave_abode_npc.rs` — only `npc_season` builds `taken` and enforces `ruin_cap`.
  - **Structural fix design:** Skip `pl.hidden == Some(true)` when populating `taken` (`L414`), and `return;` when `ruins.len() >= ruin_cap && recycle_idx.is_none()`.
  - **Writable files:** `v2/crates/sim-world/src/provinces/cave_abode_npc.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.

#### `RC15-3A-P2-02` [P2] [REGRESSION] — `great_projects_sim` stalls single-wonder sects at Refinement 1 forever and allows Priority-4 refinement with incomplete/unpaid wonders
- **Merged Raw IDs:** `R8-N07-12`
- **Verified Live Evidence:** `v2/crates/sim-world/src/provinces/great_projects_sim.rs:328-347, 405-424`: `finished` counts `payable(r)` without checking `r.stage >= max_of(r)`, omits `!any_incomplete_or_damaged`, and `open_sect_project` never runs Priority-4 refinement fallback after `found_project` fails (`great_projects_sim.gd:580-667`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 port of `open_sect_project`/`pick_order` collapsed Priority-4 refinement into `pick_order` before `found_project` without the post-found fallback or `stage >= max_of` guard.
  - **Sibling sweep:** Checked `great_projects_plan.rs` & `great_projects_sim.rs`; defect is isolated to `open_sect_project`/`pick_order`.
  - **Structural fix design:** Compute `any_incomplete_or_damaged` over `held`; require `r.stage >= max_of(r) && r.standing_state == STANDING_INTACT` for completed/refinable candidates; after `found_project` returns `false` (or `unbuilt_count >= max_unbuilt`), invoke Priority-4 refinement when `!any_incomplete_or_damaged`.
  - **Writable files:** `v2/crates/sim-world/src/provinces/great_projects_sim.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.

#### `RC15-3A-P2-03` [P2] [PRE-EXISTING] — Great-Seat auctions omit cross-market visitor pools, and NPCs never auto-equip won or bartered artifact upgrades
- **Merged Raw IDs:** `R8-N07-13`
- **Verified Live Evidence:** `v2/crates/sim-world/src/auctions/pool.rs:367-385` scans only `mkt_regs` (missing oracle `market_auctions_bidding.gd:987-1055` Great-Seat visitor pool); `clearing_deliver.rs:186` and `economy/barter.rs:364-390` transfer items to NPCs without auto-equipping superior artifacts (`market_auctions_clearing.gd:1707-1720`, `market_barter.gd:467-513`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original port omitted cross-market high-realm visitor expansion and post-acquisition NPC auto-equip hook.
  - **Sibling sweep:** Checked `auctions/clearing_deliver.rs`, `economy/barter.rs`, `auctions/pool.rs` (note `pool.rs` is 736 LOC — extract visitor helper cleanly to `auctions/pool_refund.rs` or a tiny `auctions/pool_visitors.rs`).
  - **Structural fix design:** Add Great-Seat high-realm/elder visitor inclusion in `pool_visitors.rs` (called by `pool.rs`), and add a shared `maybe_auto_equip_npc_item(db, npc_pid, iid)` helper called from `clearing_deliver.rs:handle_sold_item` and `barter.rs:barter_commit` for non-player NPC recipients.
  - **Writable files:** `v2/crates/sim-world/src/auctions/pool.rs`, `v2/crates/sim-world/src/auctions/pool_visitors.rs` (new), `v2/crates/sim-world/src/auctions/mod.rs`, `v2/crates/sim-world/src/auctions/clearing_deliver.rs`, `v2/crates/sim-world/src/economy/barter.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.

#### `RC15-3A-P2-04` [P2] [REGRESSION] — `run_treasury_investment` under-reports `report.invest` by `used_saved` and misdetects `saved_for_work` at `avail` cap
- **Merged Raw IDs:** `R8-N07-14`
- **Verified Live Evidence:** `v2/crates/sim-world/src/economy/world_money_treasury.rs:115-147`: accumulates `burned_total += res.spent` omitting `used_saved = (saved_before - saved_after).max(0.0)`, and checks `saved_after > saved_before + 1e-9` which fails when `saved == avail`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `works_saving` handoff between `world_money_treasury.rs` (`3A`) and `sects/works.rs` (`3B`) returned net new spend instead of total burned cash and used a fragile delta check.
  - **Sibling sweep:** Coordinated directly with `3B` `RC15-3B-P2-04` (`sects/works.rs:150-217`) via `IC-W15-M2-08`.
  - **Structural fix design (`IC-W15-M2-08`):** Compute `let used_saved = (saved_before - saved_after).max(0.0); burned_total += res.spent + used_saved;` and detect saving via `res.track == "saving" || (res.spent <= 0.0 && saved_after > saved_before + 1e-9)`.
  - **Writable files:** `v2/crates/sim-world/src/economy/world_money_treasury.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.

#### `RC15-3A-P2-05` [P2] [REGRESSION] — `v_own_shares_all` zero-production fallback distributes tax by place count instead of 100% to market host sect
- **Merged Raw IDs:** `R8-N07-15`, `R8-H07-P2-04`
- **Verified Live Evidence:** `v2/crates/sim-world/src/economy/world_money_shares.rs:89-107` prefers `fb_grands` (place count) over `fallback_sids[ms_u]` (host sect), contradicting oracle `world_money_fast.gd:1197-1215` (`if tot <= 0.0: out[mi] = {host_sect: 1.0}`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 extraction of `world_money_shares.rs` inserted `fb_totals` ahead of `fallback_sids`.
  - **Sibling sweep:** Checked `world_money_shares.rs` — sole market-tax share resolver.
  - **Structural fix design:** Swap branch priority: when `g <= 0.0`, return `vec![(fb, 1.0)]` from `fallback_sids[ms_u]` first, falling back to `fb_totals` only if `fallback_sids[ms_u]` is `None`.
  - **Writable files:** `v2/crates/sim-world/src/economy/world_money_shares.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.

#### `RC15-3A-P2-06` [P2] [PRE-EXISTING] — Embedded Rust fallback configs in `config_defaults.rs` and `map_production.rs` drift from `assets/data/{economy,map_resources}.json`
- **Merged Raw IDs:** `R8-N07-16`
- **Verified Live Evidence:** Verified directly against `assets/data/economy.json` and `assets/data/map_resources.json`: `showcase.slots` (`city: [0,1,2]/[25,50,25]`, `great_seat: [1,2,3,4]/[15,35,35,15]`), `showcase.category_weights` (no `"treasure"`, `artifact: 40`, etc.), `auction.house_category_weights` (no `"max_uses_pill"`, has `"insect_brood": 5`, `artifact: 34`, `storage: 21`, etc.), and `map_production.rs:79` `default_settle_reach = 12` vs `15`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Embedded fallback structs were hand-copied early and never synced when `economy.json`/`map_resources.json` were tuned.
  - **Sibling sweep:** Checked `config_defaults.rs` & `map_production.rs` against live JSON; also fold `map_resources.json` `site_grade_value`/`kind_value_mult`/`reserve_seasons`/`grade_by_density` into `map_production.rs` (`RC15-3A-P1-01`).
  - **Structural fix design:** Sync every fallback constant in `config_defaults.rs` and `map_production.rs` to exact `assets/data/{economy,map_resources}.json` values and add a drift-check unit test comparing defaults against loaded `GameData`.
  - **Writable files:** `v2/crates/sim-world/src/economy/config_defaults.rs`, `v2/crates/sim-world/src/provinces/map_production.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.

#### `RC15-3A-P2-07` [P2] [REGRESSION] — `house_self_subsidy` guard (`RC6-03-P1-09`) is bypassed whenever any market exists
- **Merged Raw IDs:** `R8-H07-P2-02`
- **Verified Live Evidence:** `v2/crates/sim-world/src/auctions/bidding_wtp.rs:120-126` (`auc_market_sect_id.is_empty() && sect_id == auc_holder_sect_id`) & `clearing_settle.rs:338-340` (`winner_sect_holder == house_target`). In live market auctions, `house_target` is `Holder::Pool(MarketKey(msid))` while `winner_sect_holder` is `Holder::Sect(sid)`, so equality is always `false`; masked by `db.markets.clear()` in `world_econ_w13_extra.rs:134`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 13 fix compared `Holder` enum variants instead of underlying sect IDs (`winner_sect_id == auc_holder_sect_id || winner_sect_id == auc_market_sect_id`) and tested only a market-less synthetic DB.
  - **Sibling sweep:** Checked both `bidding_wtp.rs:120-126` and `clearing_settle.rs:338-340`.
  - **Structural fix design:** Compare underlying sect IDs: for house lots (`consignor_s.is_empty()`), treat `winner_sect_id == auc_holder_sect_id || (!auc_market_sect_id.is_empty() && winner_sect_id == auc_market_sect_id)` as `house_self_sub = true` in both `bidding_wtp.rs` and `clearing_settle.rs`, and test with an active `db.markets` entry.
  - **Writable files:** `v2/crates/sim-world/src/auctions/bidding_wtp.rs`, `v2/crates/sim-world/src/auctions/clearing_settle.rs`, `v2/crates/sim-world/tests/world_econ_w13_extra.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.

#### `RC15-3A-P2-08` [P2] [REGRESSION] — `world_economy_local.rs` diverges from `trade_goods.gd` on pool dust (`1e-6` vs `dust * cmp_v`), `all_x` fallback, `p_loc` quantization (`1e-4` vs `1e-6`), and `scarcity_factor` clamp
- **Merged Raw IDs:** `R8-H07-P2-03`
- **Verified Live Evidence:** `v2/crates/sim-world/src/economy/world_economy_local.rs:18, 176-206, 559` vs oracle `trade_goods.gd:345, 354, 415-423` & `world_economy.gd:2824, 2835, 2841`. `world_econ_w13.rs:544-601` explicitly tests `0.005 > 1e-6`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 13 rewrite of `world_economy_local.rs` replaced `trade_goods.gd`'s shelf-relative dust rule (`cmp_inf <= 0 && e < dust * cmp_v` with `dust = 0.01`), `1e-6` quantization, and unclamped scarcity with ad-hoc constants.
  - **Sibling sweep:** Checked all pool/price-loc functions in `world_economy_local.rs`.
  - **Structural fix design:** Match oracle `trade_goods.gd:345-359`: draw only from `sh_x > 0.0` (remove `all_x` fallback), drop when `e <= 0.0 || (inflow <= 0.0 && e < cfg.dust * cmp_v)` (using `dust = 0.01` from `economy.json`), snap `p_loc` to `1e-6`, remove the `0.5..=2.0` clamp on `scarcity_factor`, and update `world_econ_w13.rs:544-601` to test oracle-exact `dust * cmp_v` preservation.
  - **Writable files:** `v2/crates/sim-world/src/economy/world_economy_local.rs`, `v2/crates/sim-world/tests/world_econ_w13.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.

#### `RC15-3A-P2-09` [P2] [REGRESSION] — `quote_sell_lots` accumulates unfloored float slippage across bulk units instead of per-unit `floori`
- **Merged Raw IDs:** `R8-H07-P2-06`
- **Verified Live Evidence:** `v2/crates/sim-world/src/economy/market_ops_quote.rs:315-320` sums raw float `raw` instead of flooring each whole unit (`market.gd:1945-1953`), inflating bulk fractional-price sales by up to ~9%.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 13 removed `.max(1)` (`RC6-03-P1-02`) to stop micro-sale stone printing and accidentally dropped per-unit `floori` alongside `.max(1)`.
  - **Sibling sweep:** Checked `market_ops_quote.rs` buy/sell quote loops; only `quote_sell_lots` accumulates unfloored fractional units.
  - **Structural fix design:** For whole-unit steps (`step >= 1.0 - 1e-9`), floor per-unit payout with `gmath::floori(raw + 1e-9).max(0) as f64` (preserving `0` on sub-1-LT micro-sales so `RC6-03-P1-02` stays intact, while matching oracle per-unit integer truncation for `>= 1` LT units).
  - **Writable files:** `v2/crates/sim-world/src/economy/market_ops_quote.rs`, `v2/crates/sim-world/tests/world_econ_w15.rs`.

### P3 RCs (`3A`)

#### `RC15-3A-P3-01` [P3] [PRE-EXISTING] — `contribute_project` does not verify `contributor` is alive before opening stage order
- **Merged Raw IDs:** `R8-N07-17`
- **Verified Live Evidence:** `v2/crates/sim-world/src/provinces/great_projects_ops.rs:151-200` calls `ensure_stage_order` (`L182`) before checking `db.people.get(contributor).is_some_and(|p| p.alive)`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original port omitted liveness check present in `claim_abode`/`raise_abode`.
  - **Sibling sweep:** Checked `great_projects_ops.rs` & `cave_abode.rs`; `claim_abode`/`raise_abode` check `alive`, only `contribute_project` omits it.
  - **Structural fix design:** Validate `db.people.get(contributor).is_some_and(|p| p.alive && !p.is_beast)` at top of `contribute_project` before `ensure_stage_order`.
  - **Writable files:** `v2/crates/sim-world/src/provinces/great_projects_ops.rs`.

#### `RC15-3A-P3-02` [P3] [REGRESSION] — Unused public `provinces::buildings::d3_group_priority(kind)` collides with `sects::works::d3_group_priority(group)`
- **Merged Raw IDs:** `R8-N07-18`
- **Verified Live Evidence:** `v2/crates/sim-world/src/provinces/buildings.rs:169-177` (0 workspace callers, expects building `kind`) vs `sects/works.rs:25` (expects `group`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added a helper in `buildings.rs` with the same name as `works.rs:25` but opposite parameter semantics and never wired it.
  - **Sibling sweep:** Checked all 4 occurrences of `d3_group_priority`; `sects/works.rs` is self-contained.
  - **Structural fix design:** Remove dead `provinces::buildings::d3_group_priority` (or rename to `d3_kind_priority` if needed by `3A` tests).
  - **Writable files:** `v2/crates/sim-world/src/provinces/buildings.rs`.

#### `RC15-3A-P3-03` [P3] [REGRESSION] — `outbound_block` omits `!is_player && item.shelf_protected == Some(true)`
- **Merged Raw IDs:** `R8-H07-P3-01`
- **Verified Live Evidence:** `v2/crates/sim-world/src/economy/outbound.rs:158, 176-182` (`validate_outbound_item` checks `!person.is_player && item.shelf_protected == Some(true)`, `outbound_block` omits `is_player`, called from `market_ops.rs:672`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 13 extracted `outbound_block` for inventory scans without passing `is_player`.
  - **Sibling sweep:** Checked all callers of `outbound_block` (`outbound.rs:164`, `market_ops.rs:672`).
  - **Structural fix design:** Add `is_player: bool` to `outbound_block` and enforce `!is_player && item.shelf_protected == Some(true) => Some("npc_trade_banned")` consistently in both callers.
  - **Writable files:** `v2/crates/sim-world/src/economy/outbound.rs`, `v2/crates/sim-world/src/economy/market_ops.rs`.

#### `RC15-3A-P3-04` [P3] [REGRESSION] — `resolve_link_edges` accepts sig-less stale `mk_links` (and `water_link_tau_mult` adds unrequested clamps)
- **Merged Raw IDs:** `R8-H07-P3-02`
- **Verified Live Evidence:** `v2/crates/sim-world/src/economy/world_economy_flows.rs:219-221, 330-335` accepts `mk_links` when `sig` is `None`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 13 `sig` check used `if let Some(stored) = sig_opt && stored != cur_sig` instead of `sig_opt != Some(cur_sig)`.
  - **Sibling sweep:** Checked `world_economy_flows.rs` (763 LOC — edit is 2 lines, zero LOC growth!).
  - **Structural fix design:** Change `L330-335` to `if sig_opt != Some(cur_sig) { return None; }` so missing-sig legacy `mk_links` cleanly recompute topology and write `sig`, and relax `water_link_tau_mult` clamps to match `great_projects_perks.gd:821` (keeping finite/positive guard `h.max(1e-6)`).
  - **Writable files:** `v2/crates/sim-world/src/economy/world_economy_flows.rs`.

#### `RC15-3A-P3-05` [P3] [PRE-EXISTING] — `raise_abode` reads `p.abode_grade` instead of preferring `qi.abode.grade`
- **Merged Raw IDs:** `R8-H07-P3-04`
- **Verified Live Evidence:** `v2/crates/sim-world/src/provinces/cave_abode.rs:468` reads `p.abode_grade` alone, unlike `cave_abode_npc.rs:92` which prefers `qi.abode.grade` with fallback to `p.abode_grade`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original `raise_abode` read person cache directly before `qi.abode.grade` became canonical in `cave_abode_npc.rs`.
  - **Sibling sweep:** Checked `cave_abode.rs` & `cave_abode_npc.rs`.
  - **Structural fix design:** Prefer `place.qi["abode"]["grade"]` when valid (`>= 1`), falling back to `p.abode_grade.unwrap_or(1).max(1)`.
  - **Writable files:** `v2/crates/sim-world/src/provinces/cave_abode.rs`.

---

## 5. Sub-Lane `3B` — `sim-world` Sects, Ties, Demographics, Pruning, BuildGen & RatingBgCompile (33 RCs: 1 P0, 8 P1, 15 P2, 9 P3)

### P0 RCs (`3B`)

#### `RC15-3B-P0-01` [P0] [PRE-EXISTING] — `npc_death_inner` unconditionally defers Hóa Thần estates on mid-season kills (breaching `dead_non_player_lt_nz > 0` before `S10b`) and omits `"tick_death"` / `"tick_duel_kill"` / `"tick_breakthrough"` event emission
- **Merged Raw IDs:** `R8-N08-P0-1`
- **Verified Live Evidence:**
  1. `v2/crates/sim-world/src/demographics/mod.rs:274` sets `defer_ht_estate = !is_beast && realm_index >= 4 && req.cause_key != "old_age"` unconditionally for all `npc_death` callers — including 5 mid-season callers (`sim-story/src/events/mercy_perk.rs:256`, `events/effects_apply.rs:193`, `events/effects_world.rs:629`, `sim-session/src/god_mode/ops_npc_trib.rs:385`, `ops_world.rs:560`). On a mid-season kill of a sectless heirless Hóa Thần followed by save/audit (before `S10b`), `Holder::Npc(dead_id) > 0.0` breaches `dead_non_player_lt_nz == 0` live! *(Interrogation note: on full seasonal ticks, `dynamic_ages_telemetry.rs:520-546` DOES sweep leftover `_ht_heirless_estate` via `settle_death(..., false)` at end of `S10b`, so full ticks do not leak permanently past `S10b`, contrary to the raw report's claim of permanent post-tick stranding — however, mid-tick `S5..S10` and mid-season `mercy_perk`/`effects_world`/`god_mode` kills DO breach `dead_non_player_lt_nz > 0`!)*
  2. `demographics/mod.rs` NEVER logs `"tick_death"` (contrast oracle `world_ticker_demographics.gd:217, 285, 1762`), `demographics/duels.rs:418-460` emits zero events on non-underdog lethal duels and only `"tick_duel"` (no `"tick_duel_kill"`, no `loser`/`victim_id`/`dead` key) on underdog lethal duels, and `demographics/s2_people.rs:532-556` never emits `"tick_breakthrough"`. Consequently, **0%** of `S5_duels` Hóa Thần kills form `ht_fall` ruins in `S10b` (`dynamic_ages_telemetry.rs:386-435`), `deaths_nat` / `non_agency_duel_kills` / `high_bt` are blind to `S2`/`S5`, and `ADR-0017` Observer Auto-Pause (`watched_npc_death`, `watched_npc_duel`) misses `S2`/`S5`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original `demographics` port deferred Hóa Thần estates without emitting the paired `"tick_death"`/`"tick_duel_kill"` events that `S10b` expects; Wave 14 narrowed deferral to `cause_key != "old_age"` and added a fallback sweep in `S10b` (`dynamic_ages_telemetry.rs:520`) without fixing the producer events or distinguishing mid-season vs tick kills.
  - **Sibling sweep:** Audited all 11 `npc_death` callers across `v2/crates/` (`duels.rs:419`, `demographics/mod.rs:75`, `sects/wars_resolve.rs:460`, `agency/arcs.rs:652`, `agency/colocation.rs:515`, `events/effects_apply.rs:193`, `events/effects_world.rs:629`, `events/mercy_perk.rs:256`, `god_mode/ops_npc_trib.rs:385`, `god_mode/ops_world.rs:560`) and verified `sim-session/src/ticker/mod.rs:651` `collect_new_event_ids(db, prev_event_max)` automatically feeds all `(year, season)` events into `S10b`.
  - **Structural fix design (`IC-W15-M2-05`):** Keep `DeathRequest` & `npc_death` signature unchanged (zero churn in `sim-session` `god_mode`): make `npc_death` settle immediately (`defer_ht_estate = false`) so all mid-season kills (`mercy_perk`/`effects_world`/`god_mode`) preserve `dead_non_player_lt_nz == 0` instantaneously; add `pub fn npc_death_deferred(db: &mut WorldDb, req: &DeathRequest<'_>)` (deferring non-old-age Hóa Thần estates strictly for tick paths `S5_duels`, `arcs.rs`, `colocation.rs` that feed `S10b`). Emit `"tick_death"` (`data: {dead, victim_id, cause, killer}`) in `demographics/death_events.rs` (new helper keeping `demographics/mod.rs` <= 780 LOC), emit `"tick_duel_kill"` (`data: {winner, loser, victim_id, lethal: true, upset}`) for ALL lethal duels in `duels.rs`, and emit `"tick_breakthrough"` (`data: {person_id, realm_index}`) in `s2_people.rs` for `final_r >= 2` (matching oracle).
  - **Writable files:** `v2/crates/sim-world/src/demographics/mod.rs`, `v2/crates/sim-world/src/demographics/death_events.rs` (new, `<= 160` LOC), `v2/crates/sim-world/src/demographics/duels.rs`, `v2/crates/sim-world/src/demographics/s2_people.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3b_p0_01_ht_death_immediate_vs_deferred_and_tick_events` in `world_sects_ties_w15.rs`: (1) mid-season `npc_death` / `kill_npc` on sectless heirless Hóa Thần settles balance to `0.0` immediately (`dead_non_player_lt_nz == 0`) AND logs `"tick_death"` with `victim_id`/`dead`; (2) `S5_duels` lethal duel (both normal & underdog) uses `npc_death_deferred` and logs `"tick_duel_kill"` with `winner`/`loser`/`victim_id`/`lethal: true`; (3) `S2_people` breakthrough logs `"tick_breakthrough"` with `realm_index`.

### P1 RCs (`3B`)

#### `RC15-3B-P1-01` [P1] [REGRESSION] — `RatingBgService::restore_pending_batch` never clears `active_ratings` (poisoning post-rollback ratings) and never hydrates from `db.ratings`
- **Merged Raw IDs:** `R8-N08-P1-1`, `R8-H08-P2-01`
- **Verified Live Evidence:** `v2/crates/sim-world/src/rating_bg_compile/service.rs:208-226, 308-318`: `restore_pending_batch` resets `prev_synced`/`prev_dirty` but leaves `self.active_ratings` untouched. Both `rating_of` (`L209`) and `rating_of_in_db` (`L215`) prefer `self.active_ratings.get(&pid)` over `db.ratings`, so Divine Checkpoint rollback or save load (`sim-session/src/ticker/runtime.rs:258`) serves stale future-timeline ratings while cold-load `rating_of` returns `1000.0`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added `restore_pending_batch` for TTD2 pending batch restoration while forgetting `self.active_ratings` is an in-memory mirror of `db.ratings` invalidated by every rollback/load.
  - **Sibling sweep:** Checked all fields of `RatingBgService` (`service.rs`): `prev_synced`, `prev_dirty`, `pending_season`, `pending_result`, `active_ratings`. Only `active_ratings` was skipped on restore.
  - **Structural fix design (`IC-W15-M2-04`):** Clear `self.active_ratings.clear();` inside `restore_pending_batch`, and add `pub fn hydrate_active_ratings_from_db(&mut self, db: &WorldDb)` populating `active_ratings` from non-`"gone"` `db.ratings` entries (invoked by `5B` `runtime.rs:258` after `restore_pending_batch`).
  - **Writable files:** `v2/crates/sim-world/src/rating_bg_compile/service.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3b_p1_01_restore_pending_batch_clears_and_hydrates_active_ratings` in `world_sects_ties_w15.rs`: commit rating `1850.0` for `p1`, restore rolled-back `db` (where `p1` is `1200.0`) + `restore_pending_batch` + `hydrate_active_ratings_from_db`; assert BOTH `rating_of(p1)` and `rating_of_in_db(&db, p1)` return `1200.0` (and `1000.0` if `p1` was unrated at checkpoint).

#### `RC15-3B-P1-02` [P1] [REGRESSION] — `colony_view` ignores canonical `"tier"` key (undercharging NPC insect colonies up to 1,833x), `beasts_upkeep.rs` uses single-step rounding, and unpaid NPCs free-breed colonies
- **Merged Raw IDs:** `R8-N08-P1-2`, `R8-H08-P1-03` *(plus free-breeding sub-item of `R8-H08-P3-09`)*
- **Verified Live Evidence:** `v2/crates/sim-world/src/demographics/beasts.rs:482, 496, 536-575, 703` & `beasts_upkeep.rs:73-96` vs oracle `beast_keeper.gd:1794-1906` & `sim-rules/src/character/beasts.rs:449`: `colony_view` reads ONLY `"realm_index"` (missing `"tier"`, evaluating all canonical tier-1..4 colonies as tier 0 -> `3 LT` instead of up to `5,500 LT` and zero `cross_realm_feed_mult`); `beasts_upkeep.rs:88-95` multiplies `maint_frac` before a single `ceili` without `-1e-9`; `beasts.rs:546-565` grows NPC colonies `+10%` before checking whether `burn_npc_feed_above_reserve` paid; and `beasts.rs:482, 496` only matches `Value::Array` colonies (missing `Value::Object` colonies).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added `beasts_upkeep.rs` and wired it directly to legacy `colony_view`'s `"realm_index"`-only reader without syncing to `sim-rules/src/character/beasts.rs:449` (`tier` fallback `realm_index`) or gating NPC breeding on paid feed.
  - **Sibling sweep:** Audited all 6 `insect_colonies` sites in `sim-world/src/`: `beasts.rs:482,496` (only `Value::Array`, fixed here), `alloc_profile.rs:311` (`RC15-3B-P3-04`), `generator.rs:201` (already handles Array & Object), `dead_strangers.rs:405`, `ephemeral_key.rs:401`.
  - **Structural fix design:** In `colony_view`: read `obj.get("tier").or_else(|| obj.get("realm_index")).and_then(Value::as_i64).unwrap_or(0)`. In `beasts_upkeep.rs`: implement exact two-step oracle ceiling `let full = gmath::ceili(raw_feed - 1e-9).max(1) as f64; if mode == "maintain" { gmath::ceili(full * self.colony_maintain_frac - 1e-9).max(1) as f64 } else { full }`. In `beasts.rs`: support both `Value::Array` and `Value::Object` colonies, and gate NPC `"breed"` growth strictly on `paid_feed >= colony_due - 1e-6` (downgrading unpaid NPC colonies to maintain/dormant without free `+10%` growth).
  - **Writable files:** `v2/crates/sim-world/src/demographics/beasts.rs`, `v2/crates/sim-world/src/demographics/beasts_upkeep.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3b_p1_02_colony_tier_key_two_step_ceil_and_no_free_breed` in `world_sects_ties_w15.rs`: verify `"tier": 3` colony (no `"realm_index"`) charges tier-3 feed + `2.0x` cross-realm mult, verify two-step maintain ceiling matches oracle on exact boundary, and verify broke NPC at/below reserve gets `0` breed growth.

#### `RC15-3B-P1-03` [P1] [REGRESSION] — `attune_npc_natal_on_breakthrough` attunes 0/0 jewellery and violates `pick_natal_target` controlled-slot & priority rules
- **Merged Raw IDs:** `R8-N08-P1-3`, `R8-H08-P1-02`
- **Verified Live Evidence:** `v2/crates/sim-world/src/build_gen/natal_pause.rs:148-199` vs oracle `build_generator.gd:3339-3408`: omits controlled-slot filter (`used_ids`), omits `attack <= 0.0 && defense <= 0.0` jewellery exclusion, ignores `unique > named > rolled`, `is_weapon`, and `attack + defense`, ranking strictly by `(tier, grade, value, iid)`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 created `natal_pause.rs` with a simplified value-ranker instead of porting `pick_natal_target` (`npc-builds.md` Rule 7, `AC-NB-15`).
  - **Sibling sweep:** Checked `build_gen/natal_pause.rs` & `sim-story/src/cast_life/natal_sync.rs` (only `natal_pause.rs` picks NPC natal targets).
  - **Structural fix design:** Filter equipped artifacts through controlled slots (`used_ids`), reject `atk <= 0.0 && dfn <= 0.0`, and rank strictly by `(cat: unique=2 > named=1 > rolled=0, is_weapon, tier, grade, atk + dfn, Reverse(eq_idx))`.
  - **Writable files:** `v2/crates/sim-world/src/build_gen/natal_pause.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3b_p1_03_natal_target_excludes_jewellery_and_follows_priority` in `world_sects_ties_w15.rs`: equip high-value 0/0 `nhan` ring + lower-value named sword + rolled armor; assert `attune_npc_natal_on_breakthrough` skips ring and selects named sword (`unique > named > weapon > atk+def`), ignoring uncontrolled overflow slots.

#### `RC15-3B-P1-04` [P1] [PRE-EXISTING] — `apply_sect_lever` never persists `dial_bias`, omits active status check, and ignores `compact_keeper` expansion cap
- **Merged Raw IDs:** `R8-N08-P1-4`
- **Verified Live Evidence:** `v2/crates/sim-world/src/sects/members.rs:587-611` vs `sects/politics.rs:670-687` & oracle `sect_politics.gd:7612-7619`: `politics.rs:670` reads `s.extras["dial_bias"]`, yet `apply_sect_lever` never writes `dial_bias`, never rejects `status != "active"`, and clamps unconditionally to `0..=4` (allowing `compact_keeper` expansion > `1`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added the `dial_bias` consumer in `politics.rs:670` without updating the pre-existing `apply_sect_lever` writer in `members.rs:587`.
  - **Sibling sweep:** Checked `sim-session/src/actions/sects_politics.rs:468` (only caller; also fixes pre-apply debit non-atomicity in `5A` per #297).
  - **Structural fix design (`IC-W15-M2-07`):** Keep `apply_sect_lever(db, sect_id, dial, delta)` reading `abs_season` from `db.world.w_clock` (plus additive `apply_sect_lever_at(..., abs_season)`): reject `sect.status.as_deref() != Some("active")`, cap `expansion <= 1` for `compact_keeper` sects, and write `sect.extras["dial_bias"][dial] = {"dir": delta.signum(), "expires_season": abs_season + 8}`.
  - **Writable files:** `v2/crates/sim-world/src/sects/members.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3b_p1_04_sect_lever_persists_dial_bias_and_caps_compact_keeper` in `world_sects_ties_w15.rs`: nudge dial -> verify `dial_bias` persisted and survives next `update_sect_states_and_dials` tick; verify fallen sect refused and `compact_keeper` expansion clamped `<= 1`.

#### `RC15-3B-P1-05` [P1] [REGRESSION] — `check_fall` sweeps 50% of fallen sect treasury into unchecked `Holder::Stash(MarketKey(vic_s))`, stranding funds when victor lacks a market
- **Merged Raw IDs:** `R8-N08-P1-5`
- **Verified Live Evidence:** `v2/crates/sim-world/src/sects/wars.rs:633-662`: transfers `rem` to `Holder::Stash(MarketKey(vic_s))` without checking `db.markets.contains_key(&format!("mk:{vic_s}"))`. Because `MoneyLedger::transfer` auto-creates any non-empty `stash_balances` key, `burn_rem` is unreachable dead code and funds are stranded forever when `victor` has no market.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 ported `sect_politics.gd:3666-3674` assuming v2's `MoneyLedger::transfer` rejects non-existent `mk:{vic_s}` as v1 did; contrast `wars_resolve.rs:536` and `succession.rs:124`, which explicitly check `db.markets.contains_key`.
  - **Sibling sweep:** Audited all 4 `Holder::Stash` sites in `sim-world/src/` (`wars.rs:648` here, `world_money_treasury.rs:271` in `RC15-3A-P1-07`, `world_money_stipends.rs:109` safe, `pool_refund.rs:279` safe).
  - **Structural fix design:** Guard the `Holder::Stash` transfer strictly on `db.markets.contains_key(&format!("mk:{vic_s}"))` (checking non-detached market), otherwise fall straight through to `db.ledger.burn(&Holder::Sect(defender), rem, &MoneyCause::Custom("sect_shatter".to_owned()))`.
  - **Writable files:** `v2/crates/sim-world/src/sects/wars.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3b_p1_05_check_fall_burns_remainder_when_victor_has_no_market` in `world_sects_ties_w15.rs`: shatter sect against marketless victor -> assert `stash_balances` has zero orphaned key for `vic_s`, `victor` receives 50%, remaining 50% is cleanly burned, and `ledger.conservation_gap() == 0.0`.

#### `RC15-3B-P1-06` [P1] [REGRESSION] — `RatingPanelRecord.start_k` hijacked to store `panel_max_fights`, corrupting TTD2 save semantics
- **Merged Raw IDs:** `R8-H08-P1-01`
- **Verified Live Evidence:** `v2/crates/sim-world/src/rating_bg_compile/persist.rs:37, 108` writes `panel_max_fights` into `RatingPanelRecord.start_k` (`sim-state/src/session_state.rs:155`: `/// Starting rank index.`) and zeros pair `(side, kind, seed)` at `L56-59`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `persist.rs` needed to persist `panel_max_fights` (`RC6-03-P1-41`) without touching `sim-state`, so it overloaded `start_k`.
  - **Sibling sweep:** Verified `RatingPanelRecord` schema in `sim-state/src/session_state.rs:145-164` & `save_sparse_world.rs:628-647`, locked `IC-W15-M2-02` with M1 `1B` (#296).
  - **Structural fix design (`IC-W15-M2-02`):** Write `panel_max_fights` to new `RatingPanelRecord.max_fights` (keeping `start_k` strictly for starting rank index, `0` if unsnapshotted); on restore, read `if rec.max_fights > 0 { rec.max_fights } else { rec.start_k }` for backward compatibility with Wave 14 saves.
  - **Writable files:** `v2/crates/sim-world/src/rating_bg_compile/persist.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3b_p1_06_rating_batch_persist_uses_max_fights_not_start_k` in `world_sects_ties_w15.rs`: roundtrip `export_batch_state` -> `restore_batch_state`, assert `panel.max_fights == expected`, `panel.start_k == 0` (not overwritten with `max_fights`), and legacy `max_fights == 0` fallback still restores cleanly.

#### `RC15-3B-P1-07` [P1] [REGRESSION] — `npc_death` drops mundane dead-stranger items onto `drop_place` with `lost = true` instead of immediate estate-sink deletion
- **Merged Raw IDs:** `R8-H08-P1-04`
- **Verified Live Evidence:** `v2/crates/sim-world/src/demographics/mod.rs:384-400` vs oracle `world_db.gd:4733-4773`: v1 `items_on_death` immediately deletes (`remove("items", iid)`) non-exempt mundane items of non-exempt dead strangers when there is no living taker. v2 instead sets `lost = Some(true); lost_since = Some(year)` and reparents onto `drop_place`, hitting `items_clutter.rs:356` (`owner.starts_with('l') && it.lost == Some(true)`) and retaining clutter for 30 years while spamming `tick_item_decay` events.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Post-`7e97463e8` `npc_death` item-drop block reparented all untaken items to `drop_place` without calling `pruning/items_clutter.rs`'s `is_estate_gc_exempt` / dead-stranger sink check.
  - **Sibling sweep:** Checked `demographics/mod.rs:375-400` and `pruning/items_clutter.rs:333-365` (which ALREADY has `is_estate_gc_exempt` and `collect_protected_item_ids`).
  - **Structural fix design:** Expose an estate-sink predicate from `pruning/items_clutter.rs` (matching `world_db.gd:4741-4769` — never deleting player/prior-player/cast/active-arc/open-quest/bound/named/unique/tier>=2/pill/talisman/consigned/reserved/ledger items, never reading `observer_watched`), and in `demographics/mod.rs:384-400` remove eligible mundane dead-stranger items immediately when `taker_s.is_none()` instead of reparenting onto `drop_place`.
  - **Writable files:** `v2/crates/sim-world/src/demographics/mod.rs`, `v2/crates/sim-world/src/pruning/items_clutter.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3b_p1_07_dead_stranger_mundane_items_deleted_immediately` in `world_sects_ties_w15.rs`: kill non-cast stranger with 1 mundane tier-0 item and 1 named artifact (no heir/killer); assert mundane item is removed immediately (`db.items.get(m_id).is_none()`), while named artifact drops to `drop_place` with `lost == Some(true)`.

#### `RC15-3B-P1-08` [P1] [REGRESSION] — `RatingBgService::snapshot_people_for_compile` rotates all fighters uniformly without player/cast priority
- **Merged Raw IDs:** `R8-H08-P1-05`
- **Verified Live Evidence:** `v2/crates/sim-world/src/rating_bg_compile/service.rs:233-260` sorts all living fighters by ID and applies `living.rotate_left(start)` across the whole slice before `truncate(cap)`, rotating player and cast out whenever `start > 0` (contrast `sim-session/src/ticker/mod.rs:312-327`, which prioritizes `player` (0) -> `cast` (1) -> others (2)).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added round-robin `rotate_left` to avoid starving high-ID NPCs but applied rotation to the unpartitioned list instead of only the non-priority tail.
  - **Sibling sweep:** Checked `rating_bg_compile/service.rs:233-260` & `sim-session/src/ticker/mod.rs:312-327`.
  - **Structural fix design:** Partition `living` into priority (`is_player`, then `cast_key` non-empty, sorted numerically) and rotating non-priority NPCs; apply `rotate_left` strictly to the non-priority slice, then concatenate `priority + rotated_others` and `truncate(cap)`.
  - **Writable files:** `v2/crates/sim-world/src/rating_bg_compile/service.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.
  - **Mandatory Regression Test Spec:** `rc15_3b_p1_08_snapshot_prioritizes_player_and_cast_across_seasons` in `world_sects_ties_w15.rs`: create 20 fighters with `cap = 5`, verify player + cast fighters appear in `snapshot_people_for_compile` on every season `0..10` while remaining slots rotate deterministically through non-cast NPCs.

### P2 RCs (`3B`)

#### `RC15-3B-P2-01` [P2] [REGRESSION] — `build_rating_sig` & `build_ephemeral_key` iterate insertion-ordered `OrdMap` (`IndexMap`) without sorting keys
- **Merged Raw IDs:** `R8-N08-P2-1`
- **Verified Live Evidence:** `v2/crates/sim-world/src/rating_bg_compile/ephemeral_key.rs:148-210, 272-280, 557-562` iterates `person.techniques`, `person.skills`, `person.equip_slots`, and JSON-serializes `IndexMap`-backed structs without key sorting (contrast v1 `rating_service.gd:571-746` `JSON.stringify(parts, "", true)`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** `sim_core::OrdMap` is `IndexMap` (insertion-ordered, order-insensitive `PartialEq`); Wave 14 assumed `OrdMap` was key-sorted like `BTreeMap`.
  - **Sibling sweep:** Audited all map iterations in `ephemeral_key.rs` (`techniques`, `skills`, `equip_slots`, `diagram`, `npc_traits`, item `bonuses`/`abilities`, `sect.halls`).
  - **Structural fix design:** Sort keys before hashing in every map iteration and canonicalize serialized JSON values recursively (`sort_json_keys`) inside `ephemeral_key.rs`.
  - **Writable files:** `v2/crates/sim-world/src/rating_bg_compile/ephemeral_key.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.

#### `RC15-3B-P2-02` [P2] [REGRESSION] — `restore_batch_state` drops valid empty pending batches (`batch.season > 0`), causing save/load divergence on 0-panel/0-pair seasons
- **Merged Raw IDs:** `R8-N08-P2-2`
- **Verified Live Evidence:** `v2/crates/sim-world/src/rating_bg_compile/persist.rs:75-78` returns `None` when `panels.is_empty() && pairs.is_empty()`, skipping `roll_ratings_into_db`'s dead-fighter `"gone"` sweep and `~season` update (`service.rs:461-479, 644-656`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 used empty `panels && pairs` as the "no pending batch" sentinel instead of `batch.season <= 0` (when `RatingBatchState::default()` has `season == 0`).
  - **Sibling sweep:** Checked `export_pending_batch` & `restore_pending_batch` (`service.rs`, `persist.rs`; `IC-W15-M2-04`).
  - **Structural fix design:** Return `None` only when `batch.season <= 0 && batch.panels.is_empty() && batch.pairs.is_empty()`; when `batch.season > 0` (or `batch.season == 0` with non-empty data), restore the valid empty `SeasonBatchResult` cleanly.
  - **Writable files:** `v2/crates/sim-world/src/rating_bg_compile/persist.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.

#### `RC15-3B-P2-03` [P2] [REGRESSION] — `pin_dao_lu_full` guard order breaks idempotency and conflates `allow_taboo` with ex-spouse `rekindled`
- **Merged Raw IDs:** `R8-N08-P2-3`
- **Verified Live Evidence:** `v2/crates/sim-world/src/ties/ties_pin.rs:169-220`: notability/vow/mourning checks execute BEFORE `if has_pin(db, a, b, "dao_lu")`, breaking idempotency (`ties.gd:565-577`), and `has_past_spouse` is gated on `!allow_taboo` instead of a distinct `rekindled` flag (`ties.gd:571`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 inserted new celibacy/mourning/past-spouse guards around `pin_dao_lu_full` in the wrong order and reused `allow_taboo` instead of adding `rekindled`.
  - **Sibling sweep:** Checked `pin_dao_lu` wrappers & `tie_tick_ops.rs` callers of `pin_dao_lu_full`.
  - **Structural fix design:** Move the idempotent `has_pin(db, a, b, "dao_lu")` check immediately after alive/self checks (before notability/vow/mourning), and gate `has_past_spouse` on `!rekindled` (separate option field/bool from `allow_taboo`).
  - **Writable files:** `v2/crates/sim-world/src/ties/ties_pin.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.

#### `RC15-3B-P2-04` [P2] [REGRESSION] — `build_best_with_gd` breaks treasury-rule saving handoff when `works_saving` hits `avail` and diverts `holdings` track fallback into `works_saving`
- **Merged Raw IDs:** `R8-N08-P2-4`
- **Verified Live Evidence:** `v2/crates/sim-world/src/sects/works.rs:150-217, 316-352` vs `economy/world_money_treasury.rs:122-151` & oracle `sect_works.gd:863-897`: returns `spent: 0.0` when `saved == avail` (so `saved_after == saved_before` fails `saved_for_work` detection), and lines `322-336` save track fallback cash into building `s.works_saving`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 split saving between `sects/works.rs` (`3B`) and `world_money_treasury.rs` (`3A`) without an explicit saving signal and conflated Formula F1 track investment with building saving.
  - **Sibling sweep:** Paired directly with `3A` `RC15-3A-P2-04` via `IC-W15-M2-08`.
  - **Structural fix design (`IC-W15-M2-08`):** Set `track: "saving".to_owned()` in `SectWorkResult` when `saved_this_season == true` (including when `saved` already reached `avail`), and remove the `works_saving` diversion from the Formula F1 track fallback (`L322-336`) so unspent holdings budget flows cleanly into incremental `credit_track`.
  - **Writable files:** `v2/crates/sim-world/src/sects/works.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.

#### `RC15-3B-P2-05` [P2] [PRE-EXISTING / PARTIAL REGRESSION] — AI war declaration ignores shared borders & `great` status, `conclude_war("vassal")` allows minor-sect lords, and war records miss `start_year` / ledger history
- **Merged Raw IDs:** `R8-N08-P2-5`, `R8-H08-P2-04` *(plus `3B` producer half of `R8_C03-P2-3`, whose raw ID is accounted 1:1 in `4B` `RC15-4B-P2-02`)*
- **Verified Live Evidence:** `v2/crates/sim-world/src/sects/politics_war_ai.rs:110-247` never checks `borders.border_counts` or `sa.kind == "great"` (`sect_politics.gd:2790-2825`); `sects/wars.rs:340-362` omits `victor.kind == "great"` in `"vassal"` transfer (unlike `check_fall` at `L517`); `sects/wars.rs:145-146` writes `"started_year"`/`"started_season"` (missing `"start_year"`/`"start_season"`), and `sects/wars_resolve.rs:340-366` drops concluded wars without logging them into `w_world_ledgers["wars"]`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Pre-existing `maybe_declare_ai_war` omitted border/great filters when extracted to `politics_war_ai.rs`; Wave 14 added `"vassal"` transfer without `victor.kind == "great"`; war conclusion never wrote `w_world_ledgers["wars"]` (`WorldLedgers.record_war`).
  - **Sibling sweep:** Checked `sects/politics.rs:527` (`borders = compute_great_borders(...)` is already computed and available to pass into `politics_war_ai.rs`!).
  - **Structural fix design:** Pass `&borders` into `politics_war_ai.rs`, enforce `sa.kind == Some("great")`, `border_counts > 0`, and adjacent border region selection; enforce `victor.kind == Some("great")` in `wars.rs:340`; write both `"start_year"`/`"started_year"` on war start and record every concluded war (`won`/`failed`/`truce`) to `w_world_ledgers["wars"]` via a new helper `sects/wars_ledger.rs` (`<= 120` LOC, keeping `wars.rs` 753 LOC under 780!).
  - **Writable files:** `v2/crates/sim-world/src/sects/politics.rs`, `v2/crates/sim-world/src/sects/politics_war_ai.rs`, `v2/crates/sim-world/src/sects/wars.rs`, `v2/crates/sim-world/src/sects/wars_resolve.rs`, `v2/crates/sim-world/src/sects/wars_ledger.rs` (new), `v2/crates/sim-world/src/sects/mod.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.

#### `RC15-3B-P2-06` [P2] [PRE-EXISTING] — `S2_people` never rolls or persists per-realm `bt_fate`, bypassing talent/fate gating for new & advancing NPCs
- **Merged Raw IDs:** `R8-N08-P2-6`
- **Verified Live Evidence:** `v2/crates/sim-world/src/demographics/s2_people.rs:502-555` only reads `p.bt_fate` if already present for `realm_idx`, never rolling or updating `p.bt_fate` when `None` or after breakthrough (`world_ticker.gd:998-1017`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added the read-only `fate_blocks` guard without implementing the per-realm `bt_fate` roll & persistence writer.
  - **Sibling sweep:** Checked `s2_people.rs` & `s2_intake.rs` (intake spawns NPCs with `bt_fate: None`).
  - **Structural fix design:** When an NPC at max stage lacks `p.bt_fate` matching `realm_idx`, roll `bt_fate = {realm: realm_idx, ok: rng.randf() < step_p}` using `world_ticker.gd:998-1017` (honoring authored `p.fates` first), persist on `p.bt_fate`, and clear/re-roll on breakthrough to next realm.
  - **Writable files:** `v2/crates/sim-world/src/demographics/s2_people.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.

#### `RC15-3B-P2-07` [P2] [REGRESSION / PRE-EXISTING] — `S5_duels` Elo probability omits vitality (`health_elo`) & `khi_van` Formula F modifiers and fires with prob `1.0` on `NaN`
- **Merged Raw IDs:** `R8-N08-P2-7`, `R8-H08-P2-02`
- **Verified Live Evidence:** `v2/crates/sim-world/src/demographics/duels.rs:288-293` (`NaN <= 0.0` and `NaN < 1.0` both `false` -> forces duel with 0 RNG draws, violating ADR-0002 Decision 6) and `duels.rs:346-356` (bare logistic without `health_elo * log10(max(vit, floor))` or `(kv_a - kv_b) * kv_per_pt`, contrast `rating_service.gd:2273-2295`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Baseline lacked `!is_finite()` check; Wave 14 added the `rated_elo` branch without Formula F vitality/fortune adjustments.
  - **Sibling sweep:** Checked all probability gates in `duels.rs` and `s2_people.rs` (`roll_chance` should also guard `!p.is_finite() || p <= 0.0`).
  - **Structural fix design:** Guard `if !cfg.event_chance_per_season.is_finite() || cfg.event_chance_per_season <= 0.0 { return ...; }`, and apply Formula F `health_elo` vitality adjustment + `khi_van` fortune shift to Elo win probability in `duels.rs`.
  - **Writable files:** `v2/crates/sim-world/src/demographics/duels.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.

#### `RC15-3B-P2-08` [P2] [REGRESSION] — Leader trait dial pulls hardcode `bold_abs_sum = 2.0`, pollute `abs_sum` with `fickle`/`thriving`, fire fallbacks over loaded `gd.traits`, and omit vassal `"loyalty"` pulls
- **Merged Raw IDs:** `R8-N08-P2-8`
- **Verified Live Evidence:** `v2/crates/sim-world/src/sects/politics_dials.rs:65, 163-212` vs `assets/data/sects_members.json:459` (`bold_abs_sum: 3`) & `sect_politics.gd:1005-1015`; `sects/politics_relations.rs:274-301` omits `pulls_of(v).loyalty + pulls_of(lord).loyalty` (`sect_politics.gd:3986`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 extracted `politics_dials.rs` and `politics_relations.rs` with hardcoded `2.0`, post-fickle `abs_sum`, and `.or_else(fallback)` that fired even when `TRAIT_DIAL_PULLS_CACHE` was populated.
  - **Sibling sweep:** Checked all `TRAIT_DIAL_PULLS_CACHE` readers in `politics_dials.rs` and vassal loyalty updates in `politics_relations.rs`.
  - **Structural fix design:** Read `bold_abs_sum` (`3.0` default) from config; compute `base_abs_sum` strictly before `dial_when_thriving`/`fickle` deltas; skip fallback table whenever `TRAIT_DIAL_PULLS_CACHE` is `Some(...)`; include leader+lord `"loyalty"` pulls in `politics_relations.rs:274-301`.
  - **Writable files:** `v2/crates/sim-world/src/sects/politics_dials.rs`, `v2/crates/sim-world/src/sects/politics_relations.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.

#### `RC15-3B-P2-09` [P2] [REGRESSION] — `on_stage_up_cached` omits `db.mark_hook_dirty(pid)` (and skips `sync_natal_pause_cached` when `pts == 0`), and `on_breakthrough_cached` resets `p.stage = 0` before guards
- **Merged Raw IDs:** `R8-N08-P2-9`, `R8-H08-P2-09`
- **Verified Live Evidence:** `v2/crates/sim-world/src/build_gen/generator.rs:456-505` mutates techniques (`L465`) and tree nodes/power without calling `db.mark_hook_dirty(pid)`, returns early before `sync_natal_pause_cached` when `pts == 0`, and `on_breakthrough_cached` (`L495`) zeroes `p.stage` before checking `alive && !is_beast && !is_player`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added `on_stage_up_cached` and `on_breakthrough_cached` asymmetrically; `s2_people.rs:579` only marks hook-dirty `if did_bt`.
  - **Sibling sweep:** Checked `generator.rs:456-535` & `s2_people.rs:578-580`.
  - **Structural fix design:** Guard `!p.alive || p.is_beast || p.is_player` at the top of both `on_stage_up_cached` and `on_breakthrough_cached` before mutating `stage` or techniques; always run `sync_natal_pause_cached` and `db.mark_hook_dirty(pid)` on stage-up mutations.
  - **Writable files:** `v2/crates/sim-world/src/build_gen/generator.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.

#### `RC15-3B-P2-10` [P2] [REGRESSION] — `diplomacy_action_gated_with_gd` ignores v1 `player_diplo_cd` cooldown map
- **Merged Raw IDs:** `R8-H08-P2-03`
- **Verified Live Evidence:** `v2/crates/sim-world/src/sects/wars_diplomacy.rs:413-485` reads/writes `s.extras["last_diplo_*_season"]` only, ignoring oracle `srec["player_diplo_cd"][action_id] = unlock_abs` (`sect_politics.gd:6276-6287`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 wrote `wars_diplomacy.rs` with flat extra keys instead of canonical `player_diplo_cd`.
  - **Sibling sweep:** Checked all cooldown keys in `wars_diplomacy.rs`.
  - **Structural fix design:** Check BOTH `s.extras["player_diplo_cd"][action_id]` (`unlock_abs > abs_season`) and legacy `last_diplo_*_season`, and write canonical `player_diplo_cd[action_id] = abs_season + params.cooldown_seasons` (keeping legacy key in sync if needed).
  - **Writable files:** `v2/crates/sim-world/src/sects/wars_diplomacy.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.

#### `RC15-3B-P2-11` [P2] [REGRESSION] — `hereditary_clan` succession includes non-bloodline `spouse_id` in `kin_ids_of` and ignores `root_ok` in `best_kin` vs `best_other`
- **Merged Raw IDs:** `R8-H08-P2-05`, `R8-N08-P3-1`
- **Verified Live Evidence:** `v2/crates/sim-world/src/sects/succession_trial.rs:55-59, 175-184` includes `rec.spouse_id` in bloodline `kin_ids_of` (contradicting `inheritance.gd:46-70`) and compares `kin.1 + bonus >= oth.1` without checking `kin.0 >= oth.0` (`root_ok`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `succession_trial.rs` mixed heir-priority (`spouse_id`) into bloodline `kin_ids_of` and dropped the leading tuple element `root_ok` from the hereditary tiebreak.
  - **Sibling sweep:** Checked `succession_trial.rs` & `succession.rs`.
  - **Structural fix design:** Remove `rec.spouse_id` from `kin_ids_of` and require `kin.0 > oth.0 || (kin.0 == oth.0 && kin.1 + cfg.hereditary_kin_bonus >= oth.1)` in `pick_successor_with_cfg`.
  - **Writable files:** `v2/crates/sim-world/src/sects/succession_trial.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.

#### `RC15-3B-P2-12` [P2] [PRE-EXISTING] — `pick_destination_sect` lets fallen loyalists with `linh_can == None` bypass `admits_outer`
- **Merged Raw IDs:** `R8-H08-P2-06`
- **Verified Live Evidence:** `v2/crates/sim-world/src/sects/politics.rs:400-404`: `if person.linh_can.is_some() && !is_no_lean(cand) && !admits_outer(...)` lets `linh_can == None` skip `admits_outer` (contradicting `sect_admission.gd:89-90`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original port added `person.linh_can.is_some()` guard to avoid calling `admits_outer` on missing `linh_can`, inverting the rejection rule.
  - **Sibling sweep:** Checked all `admits_outer` callers (`politics.rs:400`, `members_ops.rs`, `succession_trial.rs:148`). Only `politics.rs:400` skips on `linh_can.is_none()`.
  - **Structural fix design:** Remove `person.linh_can.is_some() &&` so `!is_no_lean(cand) && !admits_outer(adm_cfg, cand, person)` cleanly rejects rootless loyalists from leaned sects.
  - **Writable files:** `v2/crates/sim-world/src/sects/politics.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.

#### `RC15-3B-P2-13` [P2] [REGRESSION] — `collect_protected_item_ids` ignores top-level `EventRecord.items`
- **Merged Raw IDs:** `R8-H08-P2-08`
- **Verified Live Evidence:** `v2/crates/sim-world/src/pruning/items_clutter.rs:146-171` skips events where `ev.data.is_none()` and never scans `ev.items` or `ev.item` (contrast `events_auctions_aux.rs:94-96`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `collect_protected_item_ids` only inspected `ev.data` and missed top-level `EventRecord.items`/`EventRecord.item`.
  - **Sibling sweep:** Checked `pruning/items_clutter.rs` & `pruning/events_auctions_aux.rs`.
  - **Structural fix design:** Scan `ev.item` and `ev.items` BEFORE `let Some(data) = ev.data.as_ref() else { continue; }` inside `collect_protected_item_ids`.
  - **Writable files:** `v2/crates/sim-world/src/pruning/items_clutter.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.

#### `RC15-3B-P2-14` [P2] [REGRESSION] — `resolve_db_abs_season` treats relative `season < 4` as absolute when `season_i` is present
- **Merged Raw IDs:** `R8-H08-P2-10`
- **Verified Live Evidence:** `v2/crates/sim-world/src/rating_bg_compile/ephemeral_key.rs:463-475`: `(Some(s), Some(_)) => Some(s.max(0))` fails to check `s >= 4` when `w_clock` has both `season: 0..=3` and `season_i`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 assumed presence of `season_i` implied `season` was already absolute, unlike canonical `story_facts::abs_season_of_db`.
  - **Sibling sweep:** Checked `ephemeral_key.rs:463` and `story_facts.rs::abs_season_of_db`.
  - **Structural fix design:** Match `(Some(s), _) if s >= 4 => Some(s.max(0))`, else compute `year_v * 4 + season_i.or(season_v).unwrap_or(0).clamp(0, 3)`.
  - **Writable files:** `v2/crates/sim-world/src/rating_bg_compile/ephemeral_key.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.

#### `RC15-3B-P2-15` [P2] [REGRESSION] — `leave_sect` non-amicable clamp pushes standing to `-30.0` without setting `enforcement_warning`
- **Merged Raw IDs:** `R8-H08-P2-11`
- **Verified Live Evidence:** `v2/crates/sim-world/src/sects/members.rs:381-387`: when starting standing is `> 15.0`, `change_standing(..., -40.0, 0.0)` leaves standing `> -25.0` (no warning), then `rec.standing = st.min(-30.0)` directly mutates standing below threshold without setting `enforcement_warning`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added `enforcement_warning` inside `change_standing`, but `leave_sect` bypassed `change_standing` with a post-clamp direct field write.
  - **Sibling sweep:** Checked all direct `rec.standing =` writes in `sects/members*.rs`; only `leave_sect:385` bypasses `change_standing`.
  - **Structural fix design:** Compute the needed delta `(-40.0_f64).min(-30.0 - prev_standing)` and apply it in one `change_standing` call (or update `enforcement_warning` immediately after clamping).
  - **Writable files:** `v2/crates/sim-world/src/sects/members.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.

### P3 RCs (`3B`)

#### `RC15-3B-P3-01` [P3] [PRE-EXISTING] — `owned_purity` accepts `0.0` base entries boosted by `road` purity *(downgraded from raw P1 -> P3)*
- **Merged Raw IDs:** `R8-H08-P1-06`
- **Verified Live Evidence:** `v2/crates/sim-world/src/demographics/admission.rs:152-175` checks `base.is_some()` without `owned > 0.0`. *(Downgrade proof: oracle `linh_can.gd:420-421` `elements.has(id) or variants.has(id)` & `sect_admission.gd:80` also check key presence since valid `LinhCan` never stores `0.0`; retained as defensive P3 guard for malformed/imported saves.)*
- **Root-Cause Diagnosis:**
  - **Why it happened:** Direct mirror of v1's key-presence check without guarding malformed `0.0` entries.
  - **Sibling sweep:** Checked `admission.rs:152-175`.
  - **Structural fix design:** Add `.filter(|&v| v > 0.0)` to `base` in `owned_purity`.
  - **Writable files:** `v2/crates/sim-world/src/demographics/admission.rs`.

#### `RC15-3B-P3-02` [P3] [REGRESSION] — `truce_willing` grants `rank_bonus_elder` (`+8.0`) to non-elder / rankless callers in ungated `diplomacy_action_with_gd`
- **Merged Raw IDs:** `R8-N08-P3-2`
- **Verified Live Evidence:** `v2/crates/sim-world/src/sects/wars_diplomacy.rs:208-213`: `if canon == "tong_chu" { head } else { elder }` awards `+8.0` even for `""`/`"ngoai_mon"`/`"noi_mon"`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `truce_willing` assumed callers were already gated to elder+ by `diplomacy_action_gated_with_gd`, overlooking ungated `diplomacy_action_with_gd`.
  - **Sibling sweep:** Checked `wars_diplomacy.rs` rank bonuses.
  - **Structural fix design:** Match `"tong_chu" => params.rank_bonus_head`, `"truong_lao" | "pho_tong_chu" | "thai_thuong" => params.rank_bonus_elder`, `_ => 0.0`.
  - **Writable files:** `v2/crates/sim-world/src/sects/wars_diplomacy.rs`.

#### `RC15-3B-P3-03` [P3] [PRE-EXISTING / REGRESSION] — Minor `ties` lifecycle hygiene gaps (`apply_repay` debtor direction, unmirrored `master_id` & `past_su_do` dedup, negative soft delta on faded tie, mutual `co_residing_with` ping-pong)
- **Merged Raw IDs:** `R8-N08-P3-3`, `R8-H08-P3-07`
- **Verified Live Evidence:** `ties/tie_tick_ops.rs:88-116` omits `debt["debtor"] == debtor_s`; `ties/ties_pin.rs:718-726` skips `past_su_do` if `master_id` wasn't mirrored and pushes without dedup; `ties/ties_ops.rs:647-675` clears `outside_cap` on negative delta against `prev == 0`; `ties/tie_tick.rs:421-462` allows mutual `co_residing_with` with differing homes to ping-pong.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Port omissions across `ties/` edge cases plus Wave 14 `clear_master_field` missing dedup.
  - **Sibling sweep:** Swept `ties_pin.rs`, `ties_ops.rs`, `tie_tick_ops.rs`, `tie_tick.rs`.
  - **Structural fix design:** Validate `debt["debtor"] == debtor_s` (when present) in `apply_repay`; record & dedup `past_su_do` on `end_part("su_do")` even if `master_id` was unmirrored; no-op on `delta_units < 0 && prev == 0` in `ties_ops.rs`; break mutual `co_residing_with` tie deterministically (only move non-host / lower-ID partner when both set `co_residing_with`).
  - **Writable files:** `v2/crates/sim-world/src/ties/tie_tick_ops.rs`, `v2/crates/sim-world/src/ties/ties_pin.rs`, `v2/crates/sim-world/src/ties/ties_ops.rs`, `v2/crates/sim-world/src/ties/tie_tick.rs`.

#### `RC15-3B-P3-04` [P3] [REGRESSION] — `BuildGenCache` fingerprint hashes only table keys/lengths (omitting payloads & `character_mods`) and `alloc_profile` ignores `Value::Object` colonies
- **Merged Raw IDs:** `R8-N08-P3-4`, `R8-H08-P2-07`, `R8-H08-P3-03`
- **Verified Live Evidence:** `v2/crates/sim-world/src/build_gen/generator_cache.rs:251-306` hashes only keys/lengths and omits `combat_engine.character_mods`; `build_gen/alloc_profile.rs:286-314` uses `.and_then(Value::as_array)` ignoring `Value::Object` colonies (contrast `generator.rs:201`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 cache key hashed cheaply over keys only, and `alloc_profile.rs` assumed `Array`-only colonies.
  - **Sibling sweep:** Audited all `insect_colonies` sites (`beasts.rs` fixed in `RC15-3B-P1-02`, `alloc_profile.rs` here).
  - **Structural fix design:** Hash canonicalized serialized payloads of referenced tables + `combat_engine.character_mods` in `game_data_cache_key`, and count both `Value::Array` and `Value::Object` in `alloc_profile.rs:310`.
  - **Writable files:** `v2/crates/sim-world/src/build_gen/generator_cache.rs`, `v2/crates/sim-world/src/build_gen/alloc_profile.rs`.

#### `RC15-3B-P3-05` [P3] [PRE-EXISTING] — Process-global static config caches in `sects/` unkeyed by `GameData`
- **Merged Raw IDs:** `R8-H08-P3-02`
- **Verified Live Evidence:** `sects/economy.rs:98-100` (`OnceLock`), `sects/members_ops.rs:121`, `sects/politics_dials.rs:32`, `sects/succession_cfg.rs:117`, `sects/works_eval.rs:100`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Incremental port added single-slot `Mutex<Option<...>>` / `OnceLock` caches for convenience when `gd: Option<&GameData>` is `None`.
  - **Sibling sweep:** Checked all 5 static caches in `sects/` (`sects/economy.rs` is 771 LOC — keep edits tiny!).
  - **Structural fix design:** In `sect_economy_config()`, prefer `SECT_ECO_LATEST` before `SECT_ECO_CACHE` so re-initializing `GameData` in tests/multi-world runs is never pinned to stale `OnceLock` state, and document/key the 4 `Mutex` caches cleanly on `gd_key` where `Some(gd)` is passed.
  - **Writable files:** `v2/crates/sim-world/src/sects/economy.rs`, `v2/crates/sim-world/src/sects/members_ops.rs`, `v2/crates/sim-world/src/sects/politics_dials.rs`, `v2/crates/sim-world/src/sects/succession_cfg.rs`, `v2/crates/sim-world/src/sects/works_eval.rs`.

#### `RC15-3B-P3-06` [P3] [REGRESSION / PRE-EXISTING] — `kin_ids_of` O(N) full `db.people` scan & `retired_head` stamped unconditionally on displaced interim leaders
- **Merged Raw IDs:** `R8-H08-P3-04`
- **Verified Live Evidence:** `sects/succession_trial.rs:64-85` scans all `db.people` instead of using `db.children_of(pid)` + `db.ties_by_person(pid)`; `sects/succession.rs:262-272` stamps `authored_rank = Some("retired_head")` even on displaced interim heads.
- **Root-Cause Diagnosis:**
  - **Why it happened:** `succession_trial.rs` missed `WorldDb`'s `children_of` secondary index; `succession.rs` didn't distinguish interim leaders (`sect.extras["interim_leader"]` / `authored_rank == Some("interim_head")`).
  - **Sibling sweep:** Checked `succession_trial.rs` & `succession.rs`.
  - **Structural fix design:** Replace the `db.people.iter()` scan in `kin_ids_of` with `db.children_of(pid)` + `db.ties_by_person(pid)`, and skip stamping `"retired_head"` in `succession.rs:270` when `old` was only an interim leader.
  - **Writable files:** `v2/crates/sim-world/src/sects/succession_trial.rs`, `v2/crates/sim-world/src/sects/succession.rs`.

#### `RC15-3B-P3-07` [P3] [REGRESSION] — Spring `compact_dead_strangers_impl` omits defense-in-depth `p.agent["arc_id"]` guard
- **Merged Raw IDs:** `R8-H08-P3-05`
- **Verified Live Evidence:** `v2/crates/sim-world/src/pruning/dead_strangers.rs:101-125` lacks Winter's (`L300-304`) `p.agent.get("arc_id")` non-empty guard.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added the `agent["arc_id"]` guard to Winter cast compaction without mirroring it in Spring stranger compaction.
  - **Sibling sweep:** Checked Spring (`L101-125`) vs Winter (`L300-304`) in `dead_strangers.rs`.
  - **Structural fix design:** Add `p.agent.as_ref().and_then(|a| a.get("arc_id")).and_then(Value::as_str).is_some_and(|s| !s.is_empty())` skip guard in `compact_dead_strangers_impl`.
  - **Writable files:** `v2/crates/sim-world/src/pruning/dead_strangers.rs`.

#### `RC15-3B-P3-08` [P3] [PRE-EXISTING] — `ActorClaims::try_claim` / `is_claimed` do not check `expires_season` inline
- **Merged Raw IDs:** `R8-H08-P3-08`
- **Verified Live Evidence:** `v2/crates/sim-world/src/tick_ctx.rs:212-255` relies strictly on callers having already run `cleanup_stale(abs_season)`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original `ActorClaims` API took no `abs_season` parameter on `is_claimed`/`try_claim`.
  - **Sibling sweep:** Coordinated directly with `4A` `events/claims.rs` (`RC15-4A-P1-09`) and `4B` `colocation.rs` (`RC15-4B-P2-18`) via `IC-W15-M2-06`.
  - **Structural fix design (`IC-W15-M2-06`):** Keep existing methods for backward compat and add `is_claimed_at(&self, pid, allow_owner, abs_season) -> bool`, `owner_of_at(&self, pid, abs_season) -> Option<&str>`, and `try_claim_at(&mut self, pid, owner, expires_season, abs_season) -> bool` (evicting expired entries inline).
  - **Writable files:** `v2/crates/sim-world/src/tick_ctx.rs`, `v2/crates/sim-world/tests/world_sects_ties_w15.rs`.

#### `RC15-3B-P3-09` [P3] [PRE-EXISTING / REGRESSION] — `allocate_npc_build` omits `game_seed`, `duels.rs` hardcodes rival delta `30`, and `wars_resolve.rs` leaves legacy `"ws"` stale
- **Merged Raw IDs:** `R8-H08-P3-09`, `R8-H08-P3-10` *(note: `H08-P3-09`'s colony free-breeding sub-item is fixed in `RC15-3B-P1-02`; `H08-P3-10`'s LOC headroom warning is honored by placing all Wave 15 `3B` tests in new `world_sects_ties_w15.rs` rather than 779-LOC `world_sects_ties.rs`)*
- **Verified Live Evidence:** `build_gen/mod.rs:48` seeds `npc_alloc:...` without `game_seed`; `demographics/duels.rs:467, 477` hardcodes `"delta": 30` instead of `TiesConfig::default().delta_close_fight_rival`; `sects/wars_resolve.rs:273-278` reads `"warscore" | "ws"` then writes only `"warscore"`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Minor hardcoded constants & legacy field cleanup missed across waves.
  - **Sibling sweep:** Checked `build_gen/mod.rs`, `duels.rs:460-480`, `wars_resolve.rs:270-375`.
  - **Structural fix design:** Add additive `allocate_npc_build_seeded(..., game_seed: u64)` (keeping `allocate_npc_build` calling `0` for signature stability); use `crate::ties::TiesConfig::default().delta_close_fight_rival` in `duels.rs:467, 477`; remove stale `"ws"` key when updating `"warscore"` in `wars_resolve.rs:371`.
  - **Writable files:** `v2/crates/sim-world/src/build_gen/mod.rs`, `v2/crates/sim-world/src/demographics/duels.rs`, `v2/crates/sim-world/src/sects/wars_resolve.rs`.

---

## 6. Sub-Lane `4A` — `sim-story` Events, Scripted, CastLife, DataCache & StoryFacts (27 RCs: 0 P0, 10 P1, 10 P2, 7 P3)

### P1 RCs (`4A`)

#### `RC15-4A-P1-01` [P1] [REGRESSION] — Directional enmity blindness in marriage, `dao_lu`, event `has_tie`, and cast-life matching (`soft_s(..., a)` instead of `soft_level`)
- **Merged Raw IDs:** `R8-N09-P1-01`, `R8-H09-P1-3`
- **Verified Live Evidence:** `v2/crates/sim-story/src/cast_life/marriages_rules.rs:359-367` and `v2/crates/sim-story/src/events/materialize.rs:165-174` check `sim_world::ties::ties_ops::soft_s(&ties_cfg, t, a, abs_now) > 0`. Because `enmity` is directional (`ties_ops.rs:79-88` reads only `soft["dir"][holder]`), one-sided enmity held by `b` toward `a` (e.g., created by `events/mercy_perk.rs:244`) returns `0`, permitting procedural/courtship/royal marriage and `dao_lu` oath with an active sworn enemy!
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 replaced a fade-blind `kind == "enmity"` check with `soft_s(&ties_cfg, t, a, abs_now) > 0`, forgetting `soft_s` is single-direction for `"enmity"` (unlike `soft_level(&ties_cfg, t, abs_now)` at `ties_ops.rs:97` which takes `max` across both directions).
  - **Sibling sweep:** Swept ALL 17 `soft_s(` call sites across `v2/crates/` and discovered **TWO MORE SIBLING SITES** in `4A`:
    1. `v2/crates/sim-story/src/events/conditions_custom.rs:642` (`eval_has_tie` checks `soft_s(&cfg, t, a, env.abs_season) > 0`, missing enmity held by `b` against `a`).
    2. `v2/crates/sim-story/src/cast_life/scenario_match.rs:168` (`TieClause::SoftKind(want)` checks `soft_s(cfg, rec, first_pid, abs_season) <= 0`, missing `"enmity"` held by `second_pid`).
    *(Also note `cast_life/scenario_effects.rs:169-174` checked fade-blind enmity -> folded into `RC15-4A-P2-07` using `soft_level`!)*
  - **Structural fix design:** Replace `soft_s(&ties_cfg, t, a, abs_now) > 0` with `sim_world::ties::ties_ops::soft_level(&ties_cfg, t, abs_now) > 0` across `marriages_rules.rs:365`, `materialize.rs:171`, `conditions_custom.rs:642`, and `scenario_match.rs:168` (for `want == "enmity"` or any symmetric soft check).
  - **Writable files:** `v2/crates/sim-story/src/cast_life/marriages_rules.rs`, `v2/crates/sim-story/src/events/materialize.rs`, `v2/crates/sim-story/src/events/conditions_custom.rs`, `v2/crates/sim-story/src/cast_life/scenario_match.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4a_p1_01_one_sided_enmity_blocks_marriage_and_dao_lu` in `wave15_4a_regressions.rs`: create tie with `soft: {kind: "enmity", dir: {"p2": {s: 4000, set: 0}}}` (`p1` has no entry); assert `can_pair_marry_with_war_policy(p1, p2) == false`, `can_pair_dao_lu_ex(p1, p2) == false`, and `eval_has_tie("enmity")` returns `true` for `(p1, p2)`; verify after fade to `0` marriage & `dao_lu` become allowed again.

#### `RC15-4A-P1-02` [P1] [REGRESSION] — `market_shock` locality violation shocks every market worldwide on 7 live `cast_life` entries & marketless event places, and logs 0-hit shocks
- **Merged Raw IDs:** `R8-N09-P1-02`, `R8-H09-P1-2`, `R8-H09-P2-2`
- **Verified Live Evidence:** Verified directly against `assets/data/cast_life_events.json` (**7 live entries** omit `"sect"`: `scenarios[153]` `cl_a8_04` `silent_premium_raised` has NO `"sect"` and NO `"actor_idx"`, and `scenarios[22,23,37,38,40,53]` including `cl_dw_18` rely on `actor_idx: 0` which yields no `"sect"` when slot 0 is sectless!). `scripted/extra_mutations.rs:81-82` calls `apply_market_shock_scoped(..., None, 4, false)`, so `only_mk: None` shocks every `mk:*` market worldwide (contradicting `cast_life_engine.gd:2434-2436` & `scripted_world_events.gd:1127-1129`). Furthermore, `events/effects_apply.rs:466-475` calls `resolve_default_market_pool(db, place_ref)` (`effects_world.rs:139-145`), which falls back to the first non-detached `mk:*` on the continent instead of returning `None` (`event_resolver.gd:2553`), and `apply_price_shock_to_markets` (`extra_mutations.rs:244`) appends `event_shocks` even when `hit_count == 0` (`event_resolver.gd:2565-2578`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `apply_market_shock_val` left `require_target_mk = false` and reused `resolve_default_market_pool` (meant for LT charges, not price shocks) for event market shocks.
  - **Sibling sweep:** Audited all 11 `apply_market_shock` references across `v2/crates/`: `cast_life/scenario_effects.rs:221`, `events/effects_apply.rs:468`, `scripted/mutations.rs:406`, and discovered sibling `evergreen/auction.rs:240` (`4B`) which calls `apply_market_shock_val` without `"sect"` -> locked `IC-W15-M2-09` so `4B` passes venue's resolved `"sect"`!
  - **Structural fix design (`IC-W15-M2-09`):** Change `apply_market_shock_val` (`extra_mutations.rs:82`) to pass `require_target_mk = true` (skipping entries with no resolved market, matching oracle); in `cast_life/scenario_effects.rs:203-219`, if `"sect"` is missing and `"actor_idx"` is missing or sectless, attempt `place_id -> market_of_region` before skipping; in `events/effects_apply.rs:466`, resolve strictly `place_ref -> region -> market_of_region` (NO arbitrary remote fallback); in `apply_price_shock_to_markets`, only push `event_shocks` / `w_market_shocks` when `hit_count > 0`.
  - **Writable files:** `v2/crates/sim-story/src/scripted/extra_mutations.rs`, `v2/crates/sim-story/src/cast_life/scenario_effects.rs`, `v2/crates/sim-story/src/events/effects_apply.rs`, `v2/crates/sim-story/src/events/effects_world.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4a_p1_02_market_shock_strictly_local_and_zero_hit_noop` in `wave15_4a_regressions.rs`: (1) run `apply_market_shock_val` with omitted `sect` (as in `cl_a8_04`) on a 2-market world -> assert 0 markets shocked; (2) fire event `market_shock` at a marketless place -> assert distant market untouched; (3) shock non-matching `good_kind` -> assert `event_shocks` stays empty.

#### `RC15-4A-P1-03` [P1] [REGRESSION] — `build_piece` executes in off-screen NPC mode (stealing unique relics), breaks `set_piece`, leaves `named` uncapped, and `grant_diagram_manual` overprices manuals 2.5x–3x
- **Merged Raw IDs:** `R8-N09-P1-03`, `R8-H09-P1-4`
- **Verified Live Evidence:**
  1. `assets/data/events_budgets.json["player_only_effects"]` omits `"build_piece"`, while v1 `event_resolver.gd:3397` hardcodes `if ftype in ["dao_glimpse", "ascend_upper_realm", "build_piece"]: return` in NPC mode. `events/effects_apply.rs:64-73` omits this guard, letting NPC pulses mint unique relics across 36 live `build_piece` templates.
  2. `events/effects_items.rs:585-625` maps `"set_piece"` to generic `"artifact"` without reading `gd.items_sets` (10 live templates), draws `"named"` uniformly across all 754 `named_items` (including 176 grade-4 endgame relics) with zero realm/grade cap or owned non-unique dedup, and ignores `tag_bias`.
  3. `events/effects_artifact.rs:446-455` reads `crafting_diagrams.config["diagram_manual_base_value"]` (absent in `assets/data/crafting_diagrams.json`), falling back to `[120, 600, 3000, 15000, 80000]` — 2.5x–3x higher than `assets/data/economy.json["appraisal"]["diagram_manual_base_value"]` (`[40, 200, 1200, 6000, 30000]`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 implemented `grant_build_piece` and `grant_diagram_manual` without porting v1's NPC-mode hardcoded exclusion, set-piece picker, grade cap, or `economy.appraisal` table copy in `StoryFacts`.
  - **Sibling sweep:** Checked all `player_only_effects` checks (`effects_apply.rs:64-73`), `grant_build_piece` (`effects_items.rs:571-627`), `grant_diagram_manual` (`effects_artifact.rs:395-470`), and `StoryFacts::from_game_data` (`story_facts.rs`).
  - **Structural fix design:** Hard-block `"build_piece" | "dao_glimpse" | "ascend_upper_realm"` in `effects_apply.rs:64` whenever `event.source == "npc"`; in `grant_build_piece`, resolve `"set_piece"` from `gd.items_sets` honoring realm grade cap & `tag_bias`, cap `"named"` by `artifact_grade_max + rarity_offset` (excluding already-owned named items and falling back to `cong_phap`); copy `economy.appraisal.diagram_manual_base_value` into `StoryFacts` and fix `DEF_DIAG_VALS` to `[40.0, 200.0, 1_200.0, 6_000.0, 30_000.0]`.
  - **Writable files:** `v2/crates/sim-story/src/events/effects_apply.rs`, `v2/crates/sim-story/src/events/effects_items.rs`, `v2/crates/sim-story/src/events/effects_artifact.rs`, `v2/crates/sim-story/src/story_facts.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4a_p1_03_build_piece_npc_block_set_piece_named_cap_and_diag_value` in `wave15_4a_regressions.rs`: (1) `build_piece` with `event.source == "npc"` grants 0 items; (2) player `set_piece` mints an item belonging to `gd.items_sets`; (3) realm-0 player `named` never exceeds realm-0 grade cap; (4) `grant_diagram_manual` prices grade 0..4 at `[40, 200, 1200, 6000, 30000]`.

#### `RC15-4A-P1-04` [P1] [PRE-EXISTING / REGRESSION] — `evade`/`hide`/`flee` misclassification & missing Dao Do/Way/Mastery modifiers in `build_check_sheet`
- **Merged Raw IDs:** `R8-N09-P1-04`, `R8-H09-P1-1`
- **Verified Live Evidence:** `v2/crates/sim-story/src/events/convert.rs:441-451` checks `is_hide && !is_flee && !is_evade`, misclassifying `st_s2_ndd_2` (`evade: true, hide: true`) as `"evade"` instead of `"hide"`, and omits choice-label keyword classification (`event_resolver.gd:515-527`) across all 47 other `evade: true` choices. `resolver_checks.rs:106-110` omits `st * stealth_per` on `"flee"` (`event_resolver.gd:557, 776`), and `build_check_sheet` (`L142-148`) passes ONLY `items` and `trait_effects`, omitting `dao_do_mods`, `mastery_mods`, `way_mods`, `side_tree_tech_mods`, and `held_effects` (ignoring 165 live stealth nodes across `dao_do_map.json`/`dao.json`/`dao_do_masteries.json`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `convert.rs`/`resolver_checks.rs` added basic `evade_kind` and `build_check_sheet` without porting v1's flag precedence (`flee`/`hide` before `evade`), label keyword classifier, or full `SheetContext` Dao Do/Way/Mastery mods (and also hit `EquipConfig::from_game_data` Cap #2/#3 zeroing fixed by `IC-W15-M2-01`).
  - **Sibling sweep:** Checked `events/convert.rs`, `events/resolver_checks.rs`, and `cast_life/natal_sync.rs` (both use `build_numeric` — extract or share a full `SheetContext` builder).
  - **Structural fix design:** In `convert.rs`, check `is_flee` / `is_hide` BEFORE `is_evade`, and when only `evade: true` is set, classify choice label keywords (`"bỏ chạy"`/`"chạy"`/`"thoát"` -> `"flee"`, `"ẩn"`/`"lặng lẽ"`/`"lẻn"`/`"lẩn tránh"` -> `"hide"`) matching `event_resolver.gd:515-527`; in `resolver_checks.rs`, include `st * stealth_per` on `"flee"` when `evade` is true and populate `dao_do_mods`, `mastery_mods`, `way_mods`, `side_tree_tech_mods`, and `held_effects` in `build_check_sheet` (with `IC-W15-M2-01` fixing `EquipConfig`).
  - **Writable files:** `v2/crates/sim-story/src/events/convert.rs`, `v2/crates/sim-story/src/events/resolver_checks.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4a_p1_04_evade_hide_flee_classification_and_dao_do_stealth_mods` in `wave15_4a_regressions.rs`: verify `evade: true, hide: true` classifies as `"hide"`, `"Bỏ chạy"` / `"Lặng lẽ lui đi"` classify as `"flee"` / `"hide"`, and a cultivator with Dao Do stealth nodes receives increased evade check probability in `build_check_sheet`.

#### `RC15-4A-P1-05` [P1] [REGRESSION] — Canonical `meta["pacing"]["season_counts"]` key mismatch & non-player hooks/drains stealing global player season event cap
- **Merged Raw IDs:** `R8-N09-P1-05`, `R8-H09-P1-6`
- **Verified Live Evidence:** `v2/crates/sim-story/src/events/gates.rs:333-360`: `season_event_count` uses `sc.get(&scoped_key).or_else(|| sc.get(&season_key))`, while `note_season_event` writes ONLY `season_key` (`abs_season.to_string()`), so any pre-existing `"{root_id}|{abs_season}"` entry permanently shadows updates and bypasses `player_events_per_season_max`. Meanwhile, `events/pulse.rs:605` (`dispatch_hook_now`) and `events/engine_queue.rs:153, 294, 333` (`drain_queue_impl`) call `note_season_event` unconditionally without checking `is_player`, letting NPC events consume player slots!
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 migrated `season_counts` to canonical unscoped `abs_season` keys (`event_store.gd:339-345`) while leaving `.or_else()` read precedence for old scoped keys and omitting the `is_player` guard on 4 of 7 `note_season_event` call sites.
  - **Sibling sweep:** Audited all 9 `note_season_event` occurrences in `v2/crates/`: `pulse.rs:264` (player), `pulse.rs:401` (`if is_player`), `pulse.rs:605` (**unguarded**), `engine_queue.rs:153, 294, 333` (**3 unguarded**), `sim-session/src/actions/story.rs:409` (player).
  - **Structural fix design:** In `gates.rs:342`, take `max(sc.get(&scoped_key), sc.get(&season_key))` (and clear/update `scoped_key` if present on write); guard `note_season_event` on `db.people.get(root_pid).is_some_and(|p| p.is_player)` inside `note_season_event` itself (making it impossible for any caller to leak NPC counts into player `season_counts`!).
  - **Writable files:** `v2/crates/sim-story/src/events/gates.rs`, `v2/crates/sim-story/src/events/pulse.rs`, `v2/crates/sim-story/src/events/engine_queue.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4a_p1_05_season_counts_no_scoped_shadow_and_npc_isolation` in `wave15_4a_regressions.rs`: (1) pre-seed `season_counts["p1|10"] = 1`, call `note_season_event(p1, 10)` twice -> assert `season_event_count(p1, 10) == 3`; (2) run `dispatch_hook_now` & `drain_queue_impl` for non-player NPC `p2` -> assert player `p1`'s `season_event_count` remains `0`.

#### `RC15-4A-P1-06` [P1] [REGRESSION] — Off-screen NPC queue drain prematurely consumes follow-ups/stories, skips `required_living_scopes`, launches non-`npc_capable` stories, drops NPC hooks, and wipes observer queue
- **Merged Raw IDs:** `R8-N09-P1-06`, `R8-H09-P1-5`, `R8-H09-P3-6`
- **Verified Live Evidence:** `v2/crates/sim-story/src/events/pulse_hooks.rs:259-374` removes follow-up (`L259`), sets `rec.stage_fired = rec.stage` (`L325`), and calls `mark_template_fired` (`L260, L327`) BEFORE verifying `!unlocked.is_empty()` (`L355`) and `out.ok` (`L371`); omits `st_def.required_living_scopes` death check; returns `None` for `"hook"` entries (`L330`). `events/engine.rs:205-232` starts `out.start_stories` without checking `s.npc_capable` when `event.source == "npc"`. `events/pulse.rs:757-766` deletes ALL queue entries (including legacy `root_id == ""`) when `ctx.player_id` is `None` (observer mode).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `drain_npc_queue_entries` committed consumption side effects eagerly before resolution validation, and `pulse.rs:761` conflated "prune drained NPC entries" with `!player_s.is_empty()`.
  - **Sibling sweep:** Checked `pulse_hooks.rs`, `pulse.rs:755-767`, `engine_queue.rs:220-248`, `engine.rs:205-232`.
  - **Structural fix design:** Defer `remove_followup`, `rec.stage_fired = rec.stage`, and `mark_template_fired` strictly until AFTER `!unlocked.is_empty()` and `out.ok == true`; check `st_def.required_living_scopes` in the `"story"` arm (matching `engine_queue.rs:236-248`); handle `"hook"` entries in `drain_npc_queue_entries`; gate `out.start_stories` in `engine.rs:205-232` on `s.npc_capable` when `event.source == "npc"`; in `pulse.rs:760`, retain entries belonging to `player_s` OR legacy `root_id.is_empty()` (only stripping non-player NPC entries that were processed).
  - **Writable files:** `v2/crates/sim-story/src/events/pulse_hooks.rs`, `v2/crates/sim-story/src/events/pulse.rs`, `v2/crates/sim-story/src/events/engine.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4a_p1_06_npc_queue_drain_transactional_scope_guard_and_observer_preserve` in `wave15_4a_regressions.rs`: (1) locked NPC story stage leaves `stage_fired` unchanged and follow-up intact; (2) dead `required_living_scopes` skips story stage; (3) NPC event resolution refuses to start `npc_capable == false` story; (4) observer mode (`player_id = None`) preserves legacy `root_id == ""` queue entries.

#### `RC15-4A-P1-07` [P1] [PRE-EXISTING] — Dead-NPC mercy actions execute unchecked & `charge_event_stones` burns LT on fallen-sect / self-target payees
- **Merged Raw IDs:** `R8-N09-P1-07`
- **Verified Live Evidence:** `v2/crates/sim-story/src/events/mercy_perk.rs:185-263` never verifies `npc_pid` is alive (`event_resolver.gd:1042-1044`), letting `"spare"` charge stones and mutate dead NPC attitude/flags, `"rob"` enqueue enmity from dead NPC, and `"execute"` add duplicate `+8.0` `tam_ma` and memory. `events/effects_world.rs:33-41, 190-204, 336-355`: `resolve_live_person_holder` returns `Some(Holder::Player)` without checking `p.alive`; `resolve_payee_holder` returns `None` immediately for a fallen `sect_spec` even when `is_charge == true`, and `charge_event_stones` falls through to `db.ledger.burn()` whenever `payee` is `None` or `to == *from`, destroying LT instead of routing to a live market pool!
- **Root-Cause Diagnosis:**
  - **Why it happened:** Pre-existing mercy/stone-charge handlers omitted liveness gating and fell back directly to `burn` instead of routing to `resolve_default_market_pool` when a payee was fallen or self-targeted.
  - **Sibling sweep:** Checked `mercy_perk.rs`, `effects_world.rs:33-41, 180-210, 330-370`.
  - **Structural fix design:** At top of `apply_mercy_action`, reject with `ok: false, reason: "target_dead"` whenever `npc_pid` is missing or `!p.alive`; in `resolve_live_person_holder`, require `p.alive` for BOTH player and NPC; in `charge_event_stones` / `resolve_payee_holder`, when `is_charge == true` and primary payee is fallen, `None`, or `to == *from`, route to `resolve_default_market_pool(db, place_ref)` before falling back to `burn` ONLY when `db.markets.is_empty()` (and never charge a dead `Holder::Npc`).
  - **Writable files:** `v2/crates/sim-story/src/events/mercy_perk.rs`, `v2/crates/sim-story/src/events/effects_world.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4a_p1_07_dead_npc_mercy_rejected_and_charge_routes_to_pool` in `wave15_4a_regressions.rs`: (1) `"spare"`, `"rob"`, `"execute"` on dead NPC all return `ok == false`, 0 LT charged, 0 `tam_ma` added, 0 attitude/flag changes; (2) `charge_event_stones` targeting a fallen sect or self-target transfers to live market pool with `0` LT burned.

#### `RC15-4A-P1-08` [P1] [REGRESSION] — `S8_natal_sync` zeroes Cap #2/#3 slots on unpopulated `GameData`, leaks/wipes legacy `natal_seasons`, and accepts stale `equip_slots`
- **Merged Raw IDs:** `R8-N09-P1-08`, `R8-H09-P2-4`
- **Verified Live Evidence:** `v2/crates/sim-story/src/cast_life/natal_sync.rs:45-54, 325-409`: (1) calls `EquipConfig::from_game_data(gd)` which returns `cap2_slots = 0, cap3_slots = 0` when `gd.dao_do_capabilities` is empty (fixed structurally in M1 `2A` via `IC-W15-M2-01`!); (2) `is_item_equipped` (`L45-54`) accepts stale `equip_slots` absent from `person.equipped` (contrast `build_generator.gd:3472` & `sim-world/src/build_gen/natal_pause.rs:290`); (3) bond break (`L381-386`) fails to clear `person.natal_seasons`; (4) pause transition (`L395-402`) with `anchor < 0 && base_seasons == 0` banks `0` instead of legacy `natal_seasons`, and unpaused unchanged state with `anchor < 0` (`L406`) mutates `natal_anchor_season` without banking legacy `natal_seasons`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 rewrote `natal_sync.rs` (60 -> 414 LOC) independently of `sim-world/src/build_gen/natal_pause.rs`, creating 4 divergences in equip/clear/pause/resume semantics.
  - **Sibling sweep:** Compared line-by-line with `sim-world/src/build_gen/natal_pause.rs:290-345` and `sim-rules/src/items/slots.rs:120-121` (`IC-W15-M2-01`).
  - **Structural fix design (`IC-W15-M2-01`):** Require `equipped` membership in `is_item_equipped`; reset `person.natal_seasons = None` on bond clear (`L381-386`); on pause with `anchor < 0 && base_seasons == 0`, bank legacy `natal_seasons` into `natal_base_seasons` (matching `natal_pause.rs:325-343`); on unanchored unpaused state, bank legacy `natal_seasons` before setting `natal_anchor_season` (or no-op when unchanged per oracle `build_generator.gd:3496-3505`).
  - **Writable files:** `v2/crates/sim-story/src/cast_life/natal_sync.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4a_p1_08_natal_sync_cap2_cap3_legacy_seasons_and_clear` in `wave15_4a_regressions.rs`: (1) Cap #2/#3 cultivator stays unpaused even with partial `GameData` (`IC-W15-M2-01`); (2) unequipping clears `natal_seasons` even if stale `equip_slots` still names the item; (3) pausing legacy `natal_seasons = 12.0` banks `12` into `natal_base_seasons`.

#### `RC15-4A-P1-09` [P1] [REGRESSION] — `ActorClaims` dual-sync drift on dead/player claims, skipped hydration when non-empty, legacy `"ref"` deletion, and expired in-memory checks
- **Merged Raw IDs:** `R8-N09-P1-09`, `R8-H09-P2-3`
- **Verified Live Evidence:** `v2/crates/sim-story/src/events/claims.rs:101-275` & `cast_life/marriages.rs:164-182`: (1) `tick_s8_claims_prepass` evicts dead/player claims from `w_npc_arcs["actor_claims"]` but never from in-memory `ActorClaims`, and skips DB hydration whenever `!claims.is_empty()` (`L268`); (2) `cleanup_stale_actor_claims` (`L119`) reads only `"ref_id"` (deleting legacy `"ref"`-only rows); (3) `is_actor_claimed_synced` (`L153`) calls expiry-blind `claims.is_claimed`; (4) `marriages.rs:collect_active_actor_claims` reads only `w_npc_arcs`, ignoring in-memory `ActorClaims`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added dual persistence without making `w_npc_arcs["actor_claims"]` + active arcs the single reconciled source of truth on every prepass.
  - **Sibling sweep:** Coordinated end-to-end with `3B` `tick_ctx.rs` (`RC15-3B-P3-08`), `4B` `evergreen/tournament.rs` (`RC15-4B-P1-04`), `4B` `colocation.rs` (`RC15-4B-P2-18`), and `5A` `ActionCtx` (`IC-W15-M2-06`).
  - **Structural fix design (`IC-W15-M2-06`):** In `cleanup_stale_actor_claims`, accept `ref_id | ref`, and also remove orphaned `owner == "arc"` claims whose `ref_id` is absent from `w_npc_arcs["active"]`; in `tick_s8_claims_prepass`, unconditionally reconcile `claims` against cleaned `w_npc_arcs["actor_claims"]` + active arcs (evicting dead, player, expired, and DB-released claims even when `!claims.is_empty()`); in `is_actor_claimed_synced`, use `claims.is_claimed_at(pid, allow_ref, abs_season)`; pass `&ActorClaims` (or read reconciled store) in `marriages.rs`.
  - **Writable files:** `v2/crates/sim-story/src/events/claims.rs`, `v2/crates/sim-story/src/cast_life/marriages.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4a_p1_09_actor_claims_full_reconcile_dead_expired_and_legacy_ref` in `wave15_4a_regressions.rs`: verify `tick_s8_claims_prepass` evicts dead/player/DB-deleted claims from non-empty `ActorClaims`, hydrates newly persisted claims into non-empty `ActorClaims`, preserves legacy `"ref"` rows, and `is_actor_claimed_synced` ignores expired in-memory claims.

#### `RC15-4A-P1-10` [P1] [REGRESSION] — `StoryFacts::max_ways` & `glimpse_slot` break 5th Dao (*The Avatar Walks*) unlock
- **Merged Raw IDs:** `R8-N09-P1-10`
- **Verified Live Evidence:** `v2/crates/sim-story/src/story_facts.rs:266-308` checks non-existent `"avatar_capstone"`/`"hoa_than_avatar"` milestones instead of `sim_rules::dao::way::has_avatar_fifth_dao` (`"phan_than"` open node carrying `"The Avatar Walks"`, `sim-rules/src/dao/way.rs:484`), and `glimpse_slot` checks only `person.realm_index.to_string()`, omitting the `"avatar"` bonus glimpse slot (`sim-rules/src/dao/way_glimpse.rs:227-236`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 authored `story_facts.rs` by guessing milestone keys rather than delegating to `sim_rules::dao::way::{has_avatar_fifth_dao, max_ways}` and `way_glimpse::glimpse_slot_key`.
  - **Sibling sweep:** Checked `events/effects_world.rs:442` (`apply_dao_glimpse`) and `events/conditions_custom.rs` (`can_glimpse_way`) — both consume `StoryFacts::glimpse_slot` / `can_glimpse_way`, so fixing `story_facts.rs` repairs all callers!
  - **Structural fix design:** Inspect `person.ways_unlocked` + `person.way_nodes_open["phan_than"]` against `self.rules.dao_ways` (matching `sim_rules::dao::way::has_avatar_fifth_dao`) in `StoryFacts::has_avatar_fifth_dao` / `max_ways`, and in `glimpse_slot` fall back to `Some("avatar".to_owned())` when `has_avatar_fifth_dao && avatar_way_id.is_empty() && !way_glimpses_used["avatar"]` (matching `way_glimpse.rs:227-236`).
  - **Writable files:** `v2/crates/sim-story/src/story_facts.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4a_p1_10_avatar_walks_unlocks_fifth_dao_and_avatar_glimpse_slot` in `wave15_4a_regressions.rs`: unlock `"phan_than"` + open *The Avatar Walks* node with current realm's glimpse already used; assert `facts.max_ways(&p) == 5`, `facts.glimpse_slot(&p) == Some("avatar")`, and `can_glimpse_way` returns `true`.

### P2 RCs (`4A`)

#### `RC15-4A-P2-01` [P2] [REGRESSION] — `grant_diagram_manual` deduplication misses object-form `person.known_diagrams`
- **Merged Raw IDs:** `R8-N09-P2-01`
- **Verified Live Evidence:** `v2/crates/sim-story/src/events/effects_artifact.rs:408-414` checks only `v.as_str()`, missing `{"id": "<diag_id>", "level": N}` objects written by v1 saves and `sim-session/src/actions/observer_diagrams.rs:257`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 assumed `known_diagrams` held plain strings only.
  - **Sibling sweep:** Swept `known_diagrams` across `sim-story/src/` (1 hit: `effects_artifact.rs:409`).
  - **Structural fix design:** Extract `v.as_str().or_else(|| v.get("id").and_then(Value::as_str))` when building `known`.
  - **Writable files:** `v2/crates/sim-story/src/events/effects_artifact.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.

#### `RC15-4A-P2-02` [P2] [PRE-EXISTING] — `drain_queue_impl` default branch drops `entry.npc_id`
- **Merged Raw IDs:** `R8-N09-P2-02`
- **Verified Live Evidence:** `v2/crates/sim-story/src/events/engine_queue.rs:297-325` initializes `npc_id = String::new()` and passes `bound_npc: ""` instead of `&entry.npc_id`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Pre-existing default queue arm forgot to forward `entry.npc_id`.
  - **Sibling sweep:** Checked all 3 arms (`"followup"`, `"story"`, `_ =>`) in `engine_queue.rs`.
  - **Structural fix design:** Initialize `let mut npc_id = entry.npc_id.clone();` and pass `bound_npc: &entry.npc_id` into `bind_npc_tracked`.
  - **Writable files:** `v2/crates/sim-story/src/events/engine_queue.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.

#### `RC15-4A-P2-03` [P2] [REGRESSION] — Scripted `royal_marriage` pact fallback drops sibling branch mutations & dead spouse's `sect_id`, and runtime `rm_out.blocked` runs after partial mutations
- **Merged Raw IDs:** `R8-N09-P2-03`, `R8-H09-P2-1`
- **Verified Live Evidence:** `v2/crates/sim-story/src/scripted/mod.rs:258-348` & `scripted/world_ops.rs:344-376`: when `branch_pre_blocked`, sibling mutations (`trade_partnership`, `vassal_loyalty`, `sect_relations`, `market_shock`) are dropped (`scripted_world_events.gd:918-964` runs them and suppresses only the wedding tie + `set_world_flags`); `pa_opt`/`pb_opt` filter on `p.alive`, losing dead spouse's `sect_id` (`scripted_world_events.gd:1305-1312`); and on `!branch_pre_blocked`, `branch_marriages_eligible` does not reserve spouses across multi-entry arrays, so late `rm_out.blocked` leaves earlier branch mutations partially committed.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `branch_pre_blocked` split execution into an isolated `pact_fallback_only` helper instead of running normal branch mutations with a `skip_wedding_tie` flag, and checked `p.alive` when peeking `sect_id`.
  - **Sibling sweep:** Checked `scripted/{mod.rs,world_ops.rs,mutations.rs,actors.rs}`.
  - **Structural fix design:** Allow `world_ops.rs:344-366` to peek dead cast records' `sect_id` for pact fallback; validate multi-entry marriage arrays with reserved spouse tracking in `branch_marriages_eligible` BEFORE running any branch mutations; on `branch_pre_blocked`, execute sibling branch mutations while suppressing only the wedding `dao_lu` tie and normal `set_world_flags` (applying `pact_fallback.set_world_flags`).
  - **Writable files:** `v2/crates/sim-story/src/scripted/mod.rs`, `v2/crates/sim-story/src/scripted/world_ops.rs`, `v2/crates/sim-story/src/scripted/mutations.rs`, `v2/crates/sim-story/src/scripted/actors.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.

#### `RC15-4A-P2-04` [P2] [REGRESSION] — `StoryFacts::is_elderly_visage` omits 108-entry `CANON_OLD_CAST` list
- **Merged Raw IDs:** `R8-N09-P2-04`
- **Verified Live Evidence:** `v2/crates/sim-story/src/story_facts.rs:675-685` omits `CANON_OLD_CAST` (kept private in `cast_life/marriages.rs:39`), so `events/materialize.rs:129-130`, `cast_life/marriages_rules.rs:283`, and `interaction/reqs.rs:308,362` miss canon elders with `age / lifespan < 0.92` (`query_common.gd:376-378`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 moved `is_elderly_visage` to `story_facts.rs` without moving `CANON_OLD_CAST` out of `cast_life/marriages.rs` (`story_facts.rs` is 752 LOC!).
  - **Sibling sweep:** Checked all 7 `is_elderly_visage` & 5 `CANON_OLD_CAST` references; all `sim-story` callers go through `story_facts::is_elderly_visage`.
  - **Structural fix design:** Move the 108-entry `pub const CANON_OLD_CAST: &[&str]` into a new lean file `v2/crates/sim-story/src/story_facts_cast.rs` (`<= 140` LOC, keeping `story_facts.rs` <= 780!), check `p.cast_key.as_deref().is_some_and(|ck| CANON_OLD_CAST.contains(&ck))` inside `story_facts::is_elderly_visage`, and deduplicate `cast_life/marriages.rs:39` to import it.
  - **Writable files:** `v2/crates/sim-story/src/story_facts_cast.rs` (new), `v2/crates/sim-story/src/lib.rs`, `v2/crates/sim-story/src/story_facts.rs`, `v2/crates/sim-story/src/cast_life/marriages.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.

#### `RC15-4A-P2-05` [P2] [REGRESSION] — `data_cache::install_from_game_data` refuses aux-only `GameData` merges, `has_aux` omits `events_budgets.config`, and `realm_budget_value` rejects `0.0`
- **Merged Raw IDs:** `R8-N09-P2-05`, `R8-H09-P3-2`
- **Verified Live Evidence:** `v2/crates/sim-story/src/data_cache.rs:157, 179-181, 631-635`: line 139 already guards `gd.templates_released`, yet line 179 blocks ALL `!has_core_narrative && prev_has_core` merges even when `has_aux == true`; `has_aux` (`L157`) omits `!gd.events_budgets.config.is_empty()`; `realm_budget_value` (`L632`) rejects explicit `val == 0.0`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 over-broadened the post-`release_template_library_duplicates()` guard beyond `gd.templates_released`.
  - **Sibling sweep:** Checked `data_cache.rs` (`768` LOC — edits replace existing lines with net `0` LOC growth!).
  - **Structural fix design:** Remove the redundant `!has_core_narrative && prev_has_core` block when `has_aux && !gd.templates_released` (so aux-only bundles cleanly merge non-empty aux tables without clobbering core narrative); include `!gd.events_budgets.config.is_empty()` in `has_aux`; allow `val >= 0.0` in `realm_budget_value`.
  - **Writable files:** `v2/crates/sim-story/src/data_cache.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.

#### `RC15-4A-P2-06` [P2] [PRE-EXISTING / REGRESSION] — `grant_event_item` fabricates stub `template_id = kind` items on `None` catalogue pick and clamps explicit `grade: 0` up to `1`
- **Merged Raw IDs:** `R8-N09-P2-06`, `R8-H09-P2-7`
- **Verified Live Evidence:** `v2/crates/sim-story/src/events/effects_items.rs:329-338, 462-478`: only `"insect_brood"` returns `None` when `pick_catalogue_id` fails (other kinds fall through to bogus `template_id = kind.to_owned()`), and explicit `grade: 0` (`pham`) is clamped via `.clamp(1, art_cap)`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Pre-existing stub fallback survived the Wave 14 split, which only added early `None` for `"insect_brood"` and clamped `grade` to `1..=art_cap`.
  - **Sibling sweep:** Checked all item kinds in `effects_items.rs:325-485`.
  - **Structural fix design:** Return `None` when `data.is_some()` and `pick_catalogue_id` returns `None` for catalogue-backed kinds (`herb`, `material`, `pill`, `cong_phap`, `talisman`, `beast_egg`, `insect_brood`) so `effects_apply.rs` logs `{effect_type}:empty` cleanly; allow explicit `grade: 0` via `.clamp(0, art_cap)`.
  - **Writable files:** `v2/crates/sim-story/src/events/effects_items.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.

#### `RC15-4A-P2-07` [P2] [REGRESSION] — `has_item` condition ignores typed `ItemRecord::named`, and `su_do` scenario guard ignores enmity fade
- **Merged Raw IDs:** `R8-N09-P2-07`
- **Verified Live Evidence:** `v2/crates/sim-story/src/events/conditions_custom.rs:579-590` checks `it.extras.get("named_id")` instead of `it.named.as_deref() == Some(want)`; `cast_life/scenario_effects.rs:169-174` treats faded `soft["kind"] == "enmity"` as permanently hostile.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `has_item` checked legacy `extras["named_id"]` instead of typed `ItemRecord::named`, and `scenario_effects.rs` omitted `soft_level` decay check.
  - **Sibling sweep:** Checked `conditions_custom.rs:579` and `scenario_effects.rs:161-175`.
  - **Structural fix design:** Add `it.named.as_deref() == Some(want)` to `has_item`, and gate `scenario_effects.rs:169` on `sim_world::ties::ties_ops::soft_level(&ties_cfg, t, abs_season) > 0`.
  - **Writable files:** `v2/crates/sim-story/src/events/conditions_custom.rs`, `v2/crates/sim-story/src/cast_life/scenario_effects.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.

#### `RC15-4A-P2-08` [P2] [REGRESSION] — `cast_life/scenario_effects.rs` `sect_relations` bypasses war check, `±45.0` attitude floors, and truce clearing for `"pact"`/`"feud"`
- **Merged Raw IDs:** `R8-H09-P2-5`
- **Verified Live Evidence:** `v2/crates/sim-story/src/cast_life/scenario_effects.rs:279-325` mutates `sec.relation` directly for `"pact"`/`"feud"`, skipping `are_sects_at_war`, `±45.0` attitude floors, and `"feud"` truce removal (contrast `scripted/extra_mutations.rs::apply_pairwise_sect_change_ex`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 delegated only `"truce"` to `apply_pairwise_sect_change_ex` while keeping hand-rolled mutation loops for `"pact"`/`"feud"`.
  - **Sibling sweep:** Checked `scenario_effects.rs:278-325` & `scripted/extra_mutations.rs`.
  - **Structural fix design:** Delegate `"pact"`, `"feud"`, and `"truce"` uniformly through `apply_pairwise_sect_change_ex` (with war check, `±45.0` attitude floors, and truce removal on `"pact"`/`"feud"`).
  - **Writable files:** `v2/crates/sim-story/src/cast_life/scenario_effects.rs`, `v2/crates/sim-story/src/scripted/extra_mutations.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.

#### `RC15-4A-P2-09` [P2] [PRE-EXISTING] — `events/binding.rs` teleports existing NPCs before post-bind gates run, without rollback on rejection
- **Merged Raw IDs:** `R8-H09-P2-6`
- **Verified Live Evidence:** `v2/crates/sim-story/src/events/binding.rs:88-95, 132-136` invokes `move_to(db, &pick, &place)` for `"past_tie"` / `"existing_any"` / `"known"` BEFORE callers verify `eligible_weight > 0`, `!ev.choices.is_empty()`, or `dao_lu` eligibility; `rollback_spawned_npc` only deletes newly spawned NPCs, leaving existing NPCs permanently teleported on rejected events.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original `bind_npc` performed location side effects inline rather than deferring relocation until commit or tracking `(prev_loc, prev_travel)` for rollback.
  - **Sibling sweep:** Checked all `bind_npc_tracked` callers (`pulse.rs`, `validator.rs`, `engine_queue.rs`, `pulse_hooks.rs`).
  - **Structural fix design:** Record `moved_from: Option<(PersonId, Option<String>, Option<Value>)>` inside `BoundNpc` (or defer `move_to` until post-gate commit) and restore previous `location_id` & `agent["travel"]` inside `rollback_spawned_npc` (renamed/extended cleanly while preserving signature).
  - **Writable files:** `v2/crates/sim-story/src/events/binding.rs`, `v2/crates/sim-story/tests/wave15_4a_regressions.rs`.

#### `RC15-4A-P2-10` [P2] [REGRESSION] — `EventEffect::TieOp` with `"pin_dao_lu"|"dao_lu"` bypasses `choice_offers_dao_lu` yet still calls `set_synchronous_dao_lu`
- **Merged Raw IDs:** `R8-H09-P2-8`
- **Verified Live Evidence:** `v2/crates/sim-story/src/events/resolver.rs:550-552` calls `set_synchronous_dao_lu` on `EventEffect::TieOp { op: "pin_dao_lu" | "dao_lu", .. }`, while `events/stories.rs:580-588` (`choice_offers_dao_lu`) checks only `EventEffect::OfferDaoLu`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added `set_synchronous_dao_lu` to `EventEffect::TieOp` without mirroring `"pin_dao_lu" | "dao_lu"` in `choice_offers_dao_lu`.
  - **Sibling sweep:** Checked `stories.rs:580-595` & `resolver.rs:550-555`.
  - **Structural fix design:** Include `EventEffect::TieOp { op, .. } if matches!(op.as_str(), "pin_dao_lu" | "dao_lu")` in `choice_offers_dao_lu`, and guard `resolver.rs:550` with `can_pair_dao_lu_ex` before calling `set_synchronous_dao_lu`.
  - **Writable files:** `v2/crates/sim-story/src/events/stories.rs`, `v2/crates/sim-story/src/events/resolver.rs`.

### P3 RCs (`4A`)

#### `RC15-4A-P3-01` [P3] [REGRESSION] — `try_claim_actor_synced` skips input validation enforced by `cleanup_stale_actor_claims`
- **Merged Raw IDs:** `R8-N09-P3-01`
- **Verified Live Evidence:** `v2/crates/sim-story/src/events/claims.rs:188-221` writes unknown `owner`, blank `ref_id`, `until_season < abs_season`, or dead/player `pid` to both stores until the next prepass evicts them.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added validation only to `cleanup_stale_actor_claims` (`L117-130`), not to the writer `try_claim_actor_synced`.
  - **Sibling sweep:** Checked `events/claims.rs`.
  - **Structural fix design:** Validate `!ref_id.trim().is_empty()`, `ACTOR_CLAIM_OWNERS.contains(&owner)`, `until_season >= abs_season`, and `db.people.get(pid).is_some_and(|p| p.alive && !p.is_player)` at top of `try_claim_actor_synced`.
  - **Writable files:** `v2/crates/sim-story/src/events/claims.rs`.

#### `RC15-4A-P3-02` [P3] [REGRESSION] — `StoryFacts::realm_index_of` rejects `"qi_refining"` when `rules.realms` is empty
- **Merged Raw IDs:** `R8-N09-P3-02`
- **Verified Live Evidence:** `v2/crates/sim-story/src/story_facts.rs:219-220`: `(idx > 0 || slug == "luyen_khi").then_some(idx)` returns `None` for `"qi_refining"` despite `realm_slug_to_index("qi_refining") == 0`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Fallback guard checked only the Vietnamese slug `"luyen_khi"`.
  - **Sibling sweep:** Checked `data_cache.rs:581` & `story_facts.rs:219`.
  - **Structural fix design:** Match `idx > 0 || matches!(slug, "luyen_khi" | "qi_refining")`.
  - **Writable files:** `v2/crates/sim-story/src/story_facts.rs`.

#### `RC15-4A-P3-03` [P3] [REGRESSION] — `preflight_stage0` drops story vars on dry-run materialization & `w_market_shocks` `>=` vs `>` expiry drift
- **Merged Raw IDs:** `R8-N09-P3-03`
- **Verified Live Evidence:** `events/pulse_hooks.rs:115` passes `story_instance_id: ""` on dry-run materialization; `scripted/extra_mutations.rs:107` retains `exp >= abs_season` while `cast_life/scenarios.rs:466` checks `e > abs_season`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `preflight_stage0` had no temporary story vars parameter, and `extra_mutations.rs` / `scenarios.rs` chose opposite inclusive/exclusive bounds.
  - **Sibling sweep:** Checked `pulse_hooks.rs`, `extra_mutations.rs:107`, `scenarios.rs:466`.
  - **Structural fix design:** Align `extra_mutations.rs:107` to `exp > abs_season` (matching `scenarios.rs:466`), and forward `st_def.variables` into `preflight_stage0`'s dry-run condition evaluation.
  - **Writable files:** `v2/crates/sim-story/src/events/pulse_hooks.rs`, `v2/crates/sim-story/src/scripted/extra_mutations.rs`.

#### `RC15-4A-P3-04` [P3] [REGRESSION] — `effects_artifact.rs` fallback `tier_scales` & `grade_mults` diverge from live `items_artifacts.json`
- **Merged Raw IDs:** `R8-H09-P3-1`
- **Verified Live Evidence:** `v2/crates/sim-story/src/events/effects_artifact.rs:48-71` hardcodes `DEF_VM = [1,2,4,8,16]` and `DEF_PS = [1,2,4.5,10,24]` vs `assets/data/items_artifacts.json` `[1.0, 1.35, 1.9, 2.8, 4.0]` and `[1.0, 10.0, 100.0, 1000.0, 10000.0]`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Placeholder fallbacks written during Wave 14 split without copying exact JSON values.
  - **Sibling sweep:** Checked `effects_artifact.rs:47-75`.
  - **Structural fix design:** Sync `DEF_VM` and `DEF_PS` to exact `assets/data/items_artifacts.json` arrays.
  - **Writable files:** `v2/crates/sim-story/src/events/effects_artifact.rs`.

#### `RC15-4A-P3-05` [P3] [REGRESSION] — `scripted/actors.rs` skips claim check on optional `def.cast_key` when `required_cast` is non-empty
- **Merged Raw IDs:** `R8-H09-P3-3`
- **Verified Live Evidence:** `v2/crates/sim-story/src/scripted/actors.rs:160-165` inserts `pid` into `actor_map` without calling `is_actor_claimed_any`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `else if` branch bypassed `resolve_one`.
  - **Sibling sweep:** Checked `scripted/actors.rs:153-166`.
  - **Structural fix design:** Guard `L160-165` with `!is_actor_claimed_any(db, claims, pid, claim_ref, abs_season)` before inserting into `actor_map`.
  - **Writable files:** `v2/crates/sim-story/src/scripted/actors.rs`.

#### `RC15-4A-P3-06` [P3] [REGRESSION] — `clamp_event_stones_budget` skips `event_cap` on non-story, non-chain events
- **Merged Raw IDs:** `R8-H09-P3-4`
- **Verified Live Evidence:** `v2/crates/sim-story/src/events/effects_budget.rs:142-192` returns raw `want` unclamped by `event_cap = linh_thach_max * c_kv` when neither `story_instance_id` nor `chain_id` is set.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 returned `want` instead of `want.min(event_cap)` in the final fallback line.
  - **Sibling sweep:** Checked `effects_budget.rs:140-195`.
  - **Structural fix design:** Clamp standalone event stone grants to `want.min(event_cap)` when `event_cap > 0.0`.
  - **Writable files:** `v2/crates/sim-story/src/events/effects_budget.rs`.

#### `RC15-4A-P3-07` [P3] [PRE-EXISTING] — `events/gates.rs` omits `last_fired` when `cooldown_seasons <= 0`
- **Merged Raw IDs:** `R8-H09-P3-5`
- **Verified Live Evidence:** `v2/crates/sim-story/src/events/gates.rs:293-305` skips `set_pacing_entry(db, "last_fired", ...)` when `tpl.cooldown_seasons <= 0` (oracle `event_store.gd:258` always writes `last_fired`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Early optimization omitted `last_fired` on zero-cooldown templates.
  - **Sibling sweep:** Checked `events/gates.rs:290-310`.
  - **Structural fix design:** Record `last_fired` unconditionally (matching oracle `event_store.gd:258`; pruning already cleans expired entries in S11).
  - **Writable files:** `v2/crates/sim-story/src/events/gates.rs`.

---

## 7. Sub-Lane `4B` — `sim-story` Quests, Interaction, Agency, Evergreen & Succession (45 RCs: 2 P0, 14 P1, 19 P2, 10 P3)

### P0 RCs (`4B`)

#### `RC15-4B-P0-01` [P0] [REGRESSION] — Emergent arc `claim_clears` executes BEFORE `claim_writes`, permanently leaking zombie `actor_claims` into `w_npc_arcs` for 16 seasons on 100% of resolved/lethal arcs (plus `IC-W15-M3-01` timeout counters)
- **Merged Raw IDs:** `R8-N10-P0-1`, `R8-C03-P1-2` *(also fulfills `IC-W15-M3-01` from #297/#298)*
- **Verified Live Evidence:** `v2/crates/sim-story/src/agency/arcs.rs:334-338, 468-469` pushes `(pa, arc.id, renewed_until)` and `(pb, arc.id, renewed_until)` into `claim_writes` BEFORE rolling climax/resolution (`L415-469`), where `release_arc_pair` pushes `pa`/`pb` into `claim_clears`. At pass end, `agency/arcs_store.rs:487-494` removes `claim_clears` FIRST and inserts `claim_writes` SECOND, re-inserting both actors into `w_npc_arcs["actor_claims"]` with `until_season = abs_season + 16`! *(Smoking gun: `sim-session/src/ticker/runtime.rs:224-226` explicitly notes "closed arcs whose renewal write ran after clear in `arcs_store.rs`" and tried to patch only `hydrate_after_load` instead of fixing `arcs.rs`/`arcs_store.rs`!)*
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 (`RC4B-P2-28`) added `claim_writes` renewal at the top of the arc loop without deferring renewals until an arc is confirmed still-active or keying clears/writes by `(pid, arc_id)`.
  - **Sibling sweep:** Audited every claim writer/clearer in `agency/arcs.rs`, `agency/arcs_store.rs`, `events/claims.rs` (`RC15-4A-P1-09`), and `evergreen/tournament.rs` (`RC15-4B-P1-04`).
  - **Structural fix design (`IC-W15-M3-01`):**
    1. In `arcs.rs`: defer pushing renewal entries to `claim_writes` strictly until AFTER confirming the arc stays active (i.e. NOT `RESOLVED` / `FALLBACK_RESOLVED` / lethal); and in `arcs_store.rs:487-494`, key clears by `(pid, arc_id)` (removing only matching `ref_id == arc_id`) and apply clears AFTER renewals for closed arcs while preserving newly seeded same-season arcs.
    2. For `IC-W15-M3-01` (`R8_N12-P1-6` / `R8_H12-P1-4` `compute_arc_timeout_pct`): stamp `"fallback_reason"` (`"timeout"` vs `"actor_dead"` / `"actor_missing"`) on every `"FALLBACK_RESOLVED"` arc, and increment persisted lifetime counters `"closed_total"` and `"fallback_timeout_total"` in `w_npc_arcs` across the 64-entry closed-arc cap.
  - **Writable files:** `v2/crates/sim-story/src/agency/arcs.rs`, `v2/crates/sim-story/src/agency/arcs_store.rs`, `v2/crates/sim-story/tests/wave15_4b_agency_ev_succ.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4b_p0_01_resolved_arc_never_leaks_actor_claims_and_tracks_timeout_counters` in `wave15_4b_agency_ev_succ.rs`: resolve an active arc on climax/lethal step -> assert NEITHER `pa` nor `pb` remains in `w_npc_arcs["actor_claims"]` OR in-memory `ActorClaims`, same-season re-seeded actor keeps its new arc's claim, and `"fallback_reason"` + `"closed_total"` + `"fallback_timeout_total"` increment accurately.

#### `RC15-4B-P0-02` [P0] [REGRESSION] — Broken quest orphaning & payout lifecycle: current-stage target loss softlocks quest slots (AC-QS-94), orphaned quests cannot complete at current stage (Rule 10), final stage can auto-skip (Rule 5), and dead-offerer `estate_at_death`/non-board pool rules diverge (AC-QS-54)
- **Merged Raw IDs:** `R8-N10-P0-2`, `R8-H10-03`, `R8-H10-08`, `R8-N10-P2-1`
- **Verified Live Evidence:** `v2/crates/sim-story/src/quests/service_deadlines.rs:194-240, 329-396, 595-666` & `quests/service.rs:246-269, 337-346, 435-441`:
  1. `224/225` templates in `assets/data/quest_templates.json` set `if_target_lost: "orphan"`. On current-stage target death, `service_deadlines.rs:372` sets `should_orphan = true` instead of `should_drop = true` (`quest_service.gd:1931-1938` immediately drops current-stage target loss unless `"skip"`), permanently softlocking 1 of 3 active slots.
  2. `advance_quest_stage` (`service.rs:246-268`) never completes an `"orphaned"` quest upon finishing its current stage with proportional payout `floor(orphan_reward_share * unpaid * s_cur / s_rem)` (`quest_service.gd:1329-1339, 1560-1615`), and `deliver_quest` (`L344`) refuses `stage < total`.
  3. `service_deadlines.rs:329` allows auto-skipping the final stage (`cur == stages.len() - 1`), violating Rule 5 (`quest_service.gd:1995`).
  4. `orphan_has_solvent_payer` (`L203-239`) & `pay_quest_reward_conserved` (`L595-666`) ignore dead offerer `estate_at_death` (`0` hits in `sim-story`) while allowing non-board `source == "person"` quests to draw from town `Holder::Pool`/`Holder::Stash`, violating AC-QS-54 (`quest_service.gd:2045-2075`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 (`RC4B-P1-04`) ported `reconcile_quest_orphaning` without updating `advance_quest_stage`/`deliver_quest` for Rule 10 stage-end orphan payout, misapplied `"orphan"` to current-stage target loss, omitted `cur + 1 < stages.len()` on skip, and missed the `source == "board"` pool restriction.
  - **Sibling sweep:** Audited all quest status transitions across `service.rs`, `service_deadlines.rs`, `service_offers.rs`, `stages.rs`.
  - **Structural fix design:**
    1. In `service_deadlines.rs:329`: bound auto-skip strictly to `cur + 1 < stages.len() && cur + 1 < total` (Rule 5).
    2. On current-stage target loss (`L369-374`): immediately **Drop** (`should_drop = true`) whenever not auto-skipped (AC-QS-94); reserve `"orphaned"` strictly for lost issuer/sect or *future*-stage target loss where current stage remains completable.
    3. In `service.rs:advance_quest_stage` / `deliver_quest`: when `status == "orphaned"` and the player completes the current stage, immediately complete the quest with oracle proportional payout `floor(orphan_reward_share * unpaid * s_cur / s_rem)` (Rule 10).
    4. In `orphan_has_solvent_payer` & `pay_quest_reward_conserved`: restrict town `Holder::Pool`/`Holder::Stash` fallback strictly to `source == "board"` (AC-QS-54); for dead non-board offerers, check owning active sect treasury or dead issuer's recorded `estate_at_death` (settled via conserved heir/sect/estate cap without minting), dropping insolvent sectless person quests.
  - **Writable files:** `v2/crates/sim-story/src/quests/service_deadlines.rs`, `v2/crates/sim-story/src/quests/service.rs`, `v2/crates/sim-story/tests/wave15_4b_quests_inter.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4b_p0_02_quest_orphan_lifecycle_rule5_rule10_acqs54_acqs94` in `wave15_4b_quests_inter.rs`: (1) current-stage target death immediately drops quest (frees slot, AC-QS-94); (2) future-stage target death orphans quest, and finishing current stage completes it immediately with proportional Rule 10 payout; (3) last stage never auto-skips (Rule 5); (4) sectless dead person quest with insolvent estate drops cleanly instead of draining town market pool (AC-QS-54).

### P1 RCs (`4B`)

#### `RC15-4B-P1-01` [P1] [REGRESSION] — `tick_annual_spring` `.take()`s `w_world_ledgers` BEFORE `tick_great_powers_spring`, PLUS `"renown"` vs `"renown_points"` and missing `outcome` war-win derivation
- **Merged Raw IDs:** `R8-N10-P1-1`, `R8-C03-P1-4`
- **Verified Live Evidence:** Three compounding live faults in `v2/crates/sim-story/src/agency/dynamic_ages.rs:298-307` & `agency/dynamic_ages_telemetry.rs:648-725`:
  1. `tick_annual_spring` executes `let mut ledgers = db.world.w_world_ledgers.take().unwrap_or_default();` BEFORE `gp::tick_great_powers_spring(db, year, cfg, &mut ledgers, &mut res)`, so `count_recent_war_wins_20y(db, ...)` and `sum_lineage_renown_for_sect(db, ...)` always see `db.world.w_world_ledgers == None` during live Spring ticks!
  2. `sum_lineage_renown_for_sect` (`L713`) reads `obj.get("renown")` instead of canonical `"renown_points"` (losing `1,545` points for `s1` in `y200_prestate.json` against the `700` promotion floor!).
  3. `count_recent_war_wins_20y` (`L670-675`) reads only `"winner" | "winner_sect_id"`, missing v1 ledger war entries that encode outcome via `"outcome"` + `"attacker_id"`/`"defender_id"` (`dynamic_ages_engine.gd:3020-3055`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 (`RC4B-P2-21`) added `w_world_ledgers` readers inside `compute_power_score_with_regs` without noticing `tick_annual_spring` had `.take()`n `w_world_ledgers`, and guessed `"renown"`/`"winner"` instead of checking `y200_prestate.json` / oracle field names; unit tests passed by calling `compute_power_score(&db, sid)` directly.
  - **Sibling sweep:** Swept `w_world_ledgers.take` across `v2/crates/` (`1` hit: `dynamic_ages.rs:298`) and checked all callers of `tick_great_powers_spring`, `score_active_sects`, and `compute_power_score_with_regs`.
  - **Structural fix design:** Pass `ledgers: Option<&OrdMap<String, Value>>` (explicitly `&ledgers` from `tick_annual_spring`, falling back to `db.world.w_world_ledgers.as_ref()` for standalone callers) into `score_active_sects` -> `compute_power_score_with_regs` -> `count_recent_war_wins_20y` & `sum_lineage_renown_for_sect`; read `obj.get("renown_points").or_else(|| obj.get("renown"))`; derive war winner from `"winner" | "winner_sect_id"` OR `"outcome"` (`"attacker_win"|"won"|"annex"` -> `attacker_id`, `"defender_win"|"failed"` -> `defender_id`).
  - **Writable files:** `v2/crates/sim-story/src/agency/dynamic_ages.rs`, `v2/crates/sim-story/src/agency/dynamic_ages_gp.rs`, `v2/crates/sim-story/src/agency/dynamic_ages_score.rs`, `v2/crates/sim-story/src/agency/dynamic_ages_telemetry.rs`, `v2/crates/sim-story/tests/wave15_4b_agency_ev_succ.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4b_p1_01_spring_gp_ranking_reads_lineage_renown_points_and_ledger_war_wins` in `wave15_4b_agency_ev_succ.rs`: populate `w_world_ledgers["dao_lineages"]` with `"renown_points": 2472.0` and `w_world_ledgers["wars"]` with `outcome: "attacker_win"` + `attacker_id: "s1"` (no `"winner"` key), run full `tick_annual_spring` (not just `compute_power_score`) -> assert `s1` GP score includes `+1.25 * (50.0 + 0.5 * 2472.0)` and promotes cleanly.

#### `RC15-4B-P1-02` [P1] [PRE-EXISTING] — Spirit beasts (`npc.is_beast`) are never rejected from general NPC interactions
- **Merged Raw IDs:** `R8-N10-P1-2`
- **Verified Live Evidence:** `v2/crates/sim-story/src/interaction/verbs.rs:107-121` and `interaction/service.rs:120-135` check `alive` but never check `npc.is_beast || actor.is_beast` (contrast oracle `interaction_service.gd:102, 462`). Players can `greet`, `gift`, `help` (loans), `brotherhood`, `disciple`, `teach`, `wager`, `trade_curio`, `threaten`, and `ask_history` with spirit beasts.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original interaction service port gated `is_beast` only inside `reqs.rs:350` (romance/dual cultivation) instead of up front in `exec_verb_from_data` & `interact_npc_with_locale`.
  - **Sibling sweep:** Checked all entry points in `interaction/{verbs.rs,service.rs,reqs.rs}` (including `call_sworn_sibling_help` and `co_reside_dao_lu`).
  - **Structural fix design:** Immediately refuse with `refuse("target_is_beast")` whenever `npc_snap.is_beast || actor_snap.is_beast` at the top of `exec_verb_from_data` (`verbs.rs:116`) and `interact_npc_with_locale` (`service.rs:125`).
  - **Writable files:** `v2/crates/sim-story/src/interaction/verbs.rs`, `v2/crates/sim-story/src/interaction/service.rs`, `v2/crates/sim-story/tests/wave15_4b_quests_inter.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4b_p1_02_spirit_beasts_rejected_from_all_npc_interactions` in `wave15_4b_quests_inter.rs`: invoke `greet`, `gift`, `help`, `brotherhood`, `trade_curio` against an `is_beast = true` NPC -> assert every call refuses with `target_is_beast` and 0 state mutation.

#### `RC15-4B-P1-03` [P1] [PRE-EXISTING] — `call_sworn_sibling_help` never checks/sets `tie.favour` (infinite stipend farming), and synthetic `call_favour` verb is missing (`unknown_verb`)
- **Merged Raw IDs:** `R8-N10-P1-3`, `R8-H10-14`
- **Verified Live Evidence:** `v2/crates/sim-story/src/interaction/service.rs:647-686` never reads or writes `tie.favour` (`ties.gd:1682-1729`), letting players farm `stipend_aid` every 4 seasons indefinitely while making `verb_loans.rs:495-525` (`has_owed_favour_pin`) unreachable; `interaction/verbs.rs:103-106` looks up only `npc_interactions.json` verbs and refuses `"call_favour"` with `"unknown_verb"`, leaving NPC-owed `trade_curio_debt` & `spared_by` mercy obligations unredeemable (`interaction_service.gd:424-466, 1959-2075`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original port omitted `tie.favour` bookkeeping on `call_sworn_sibling_help` and never ported oracle's synthetic `_synthetic_call_favour_verb` / `_exec_call_favour`.
  - **Sibling sweep:** Checked `interaction/service.rs`, `verbs.rs`, `verb_loans.rs:495-525` (`has_owed_favour_pin` already checks `tie.pin["favour"]` / `tie.extras["favour"]`).
  - **Structural fix design:** In `call_sworn_sibling_help` (`service.rs:647-686`), check `tie.pin["favour"]` / `tie.extras["favour"] == Some(actor_str)` -> refuse `"favour_owed"`, and stamp `favour = actor_str` on success. Implement synthetic `"call_favour"` handling in a new helper `v2/crates/sim-story/src/interaction/verb_favour.rs` (`<= 220` LOC, keeping `verbs.rs` & `service.rs` <= 780!) redeeming NPC-owed gratitude debts (`trade_curio_debt`), `spared_by` mercy obligations, and NPC-owed sworn favours (clearing debt/favour synchronously and conserving LT via `MoneyLedger`).
  - **Writable files:** `v2/crates/sim-story/src/interaction/verb_favour.rs` (new), `v2/crates/sim-story/src/interaction/mod.rs`, `v2/crates/sim-story/src/interaction/service.rs`, `v2/crates/sim-story/src/interaction/verbs.rs`, `v2/crates/sim-story/tests/wave15_4b_quests_inter.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4b_p1_03_sworn_favour_owed_gate_and_synthetic_call_favour` in `wave15_4b_quests_inter.rs`: (1) `call_sworn_sibling_help` sets `favour = player`, second call after 4 seasons refuses `"favour_owed"` until repaid via `repay`; (2) `"call_favour"` redeems NPC-owed `trade_curio` debt and `spared_by` obligation cleanly with conserved LT.

#### `RC15-4B-P1-04` [P1] [REGRESSION] — Early player tournament settlement strips `"sect_tournament"` from `active_cycles` while releasing claims only in DB, stranding live `ActorClaims`
- **Merged Raw IDs:** `R8-N10-P1-4`, `R8-C03-P2-1`
- **Verified Live Evidence:** `v2/crates/sim-story/src/evergreen/tournament.rs:610-625` calls `release_evergreen_actor_db_only` and removes `"sect_tournament"` from `st.active_cycles`; `sim-session/src/actions/world_misc_ops.rs:435` had no `&mut ActorClaims`, leaving live `rt.claims` locked until natural expiry while save/load frees them (live-vs-load divergence!).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added `resolve_player_tournament_challenge` without an `Option<&mut ActorClaims>` parameter, and `tick_s8_claims_prepass` skipped re-hydration when `!claims.is_empty()`.
  - **Sibling sweep:** Coordinated end-to-end with `4A` `events/claims.rs` (`RC15-4A-P1-09`) and `5A` `ActionCtx` (`IC-W15-M2-06`, ACKed #297).
  - **Structural fix design (`IC-W15-M2-06`):** Add `pub fn resolve_player_tournament_challenge_with_claims(db, claims: Option<&mut ActorClaims>, player_id, player_won, abs_season)` that releases every contender + incumbent from BOTH `w_npc_arcs["actor_claims"]` and `claims` (when `Some`), keeping `resolve_player_tournament_challenge` as a thin wrapper delegating `None` (`5A` `world_misc_ops.rs:435` will pass `ctx.claims.as_deref_mut()`, AND `4A` `tick_s8_claims_prepass` unconditionally reconciles DB->memory as defense in depth).
  - **Writable files:** `v2/crates/sim-story/src/evergreen/tournament.rs`, `v2/crates/sim-story/src/evergreen/mod.rs`, `v2/crates/sim-story/tests/wave15_4b_agency_ev_succ.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4b_p1_04_player_tournament_challenge_releases_live_and_db_claims` in `wave15_4b_agency_ev_succ.rs`: open tournament (claiming contenders in both `ActorClaims` and `w_npc_arcs`), settle via `resolve_player_tournament_challenge_with_claims(..., Some(&mut claims), ...)` -> assert ALL contenders & incumbent are immediately unclaimed in BOTH `claims` and `w_npc_arcs["actor_claims"]`.

#### `RC15-4B-P1-05` [P1] [PRE-EXISTING] — Quests never pay the ~80% item share of the Formula A reward budget (and add raw `tu_vi +=` bypassing `tu_vi_step_plan`)
- **Merged Raw IDs:** `R8-C03-P1-5` *(also fixes `quests/service.rs:448` site of `R8-C03-P3-1`)*
- **Verified Live Evidence:** `v2/crates/sim-story/src/quests/rewards.rs:205-230` & `quests/service.rs:435-455` vs oracle `quest_generator.gd:1435-1459` & `quest_service.gd:1470-1489`: all 225 templates (853 stages) in `quest_templates.json` have no authored rewards; oracle fills every stage with cash up to `cash_budget_left` (`quest_cash_share = 0.20`) PLUS an item (`"material"` on intermediate stages, `"artifact"` on final stage) worth `cap_i - cash_i` (~80% of budget `B`), paid stage-by-stage! v2 pays only 17–20% cash on final delivery, grants zero ordinary stage items, and injects raw `p.tu_vi += effective_tu_vi` (`service.rs:448`) bypassing `sim_rules::cultivation::rules::tu_vi_step_plan`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original quest port compressed stage-by-stage cash+item payouts into a single end-of-quest cash + `tu_vi` lump sum.
  - **Sibling sweep:** Checked `quests/{generator.rs,rewards.rs,service.rs,stages.rs}` and all `tu_vi +=` sites (`service.rs:448` fixed here; `agency/mod.rs:569` checked in `RC15-4B-P2-09`; `sim-session` sites owned by M3 `C03-P3-1`).
  - **Structural fix design:** In `quests/rewards.rs` & `quests/generator.rs`: compute per-stage `stage_pays[i]` (`cash_i` up to `cash_budget_left` + `item_val = cap_i - cash_i` typed `"material"` for `i < n-1` and `"artifact"` for `i == n-1`) and attach `stage["rewards"]` to generated stages matching `quest_generator.gd:1440-1459`. On stage advance & final delivery (`service.rs`), pay each stage's cash (conserved via `pay_quest_reward_conserved`) and mint its budgeted item (`value = item_val`, realm-capped, clean catalogue pick), and route any residual `effective_tu_vi > 0.0` (if authored on custom quests) strictly through `sim_rules::cultivation::rules::tu_vi_step_plan` (never raw `+=`).
  - **Writable files:** `v2/crates/sim-story/src/quests/rewards.rs`, `v2/crates/sim-story/src/quests/generator.rs`, `v2/crates/sim-story/src/quests/service.rs`, `v2/crates/sim-story/tests/wave15_4b_quests_inter.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4b_p1_05_quest_stage_item_share_payout_and_no_raw_tu_vi` in `wave15_4b_quests_inter.rs`: generate a 3-stage template quest, advance stages 0..2 and deliver -> assert cash payout <= `cash_max`, intermediate stages grant `"material"` item(s) and final stage grants `"artifact"` item whose combined cash + item values match Formula A budget `B`, and any `tu_vi` gain respects `tu_vi_step_plan` bottleneck clamp.

#### `RC15-4B-P1-06` [P1] [PRE-EXISTING] — All 671 authored non-standing Quest `outcomes` (`wealth`, `adversary_sect` standing, `injury`, `death`) and `qt_p3_war_*` warscore shifts are silently dropped
- **Merged Raw IDs:** `R8-N10-P1-5`, `R8-H10-01`, `R8-H10-02`
- **Verified Live Evidence:** `v2/crates/sim-story/src/quests/generator_helpers.rs:244-268` discards all `outcomes` except `reward_standing` and dead `reward_wealth_share` (0 readers across `v2/crates/`); `assets/data/quest_templates.json` has `671` `outcomes` across `225/225` templates (`305 wealth`, `292 standing` incl. `adversary_sect`, `69 injury`, `5 death`) and `8` `qt_p3_war_*` templates governed by `assets/data/quest_rules.json["war_quest_warscore_shift"]` (`{errand:3, ordinary:5, major:8, legendary:8}`, `0` hits across `v2/crates/`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original quest generator only extracted a single scalar `reward_standing` instead of preserving resolved `outcomes` on `QuestOffer` and running `apply_outcomes` (`quest_service.gd:1111-1255`) on completion/failure/abandonment.
  - **Sibling sweep:** Checked `quests/{generator.rs,generator_helpers.rs,service.rs,service_deadlines.rs}`.
  - **Structural fix design:** Resolve template `outcomes` in `generator_helpers.rs` (computing `resolved_amount = floor(amount_share * B)` and filtering unresolved roles per `quest_generator.gd:1460-1475`), store them on `QuestOffer`/`QuestRecord`, and create a dedicated `v2/crates/sim-story/src/quests/service_outcomes.rs` (`<= 280` LOC, keeping `service.rs` 600 LOC well under 780!) implementing `apply_quest_outcomes(db, rec, trigger, abs_season)` (`wealth` via conserved ledger transfer, `standing` for both offerer & adversary sects, `injury` vitality delta, `death` via `npc_death`) AND `apply_war_quest_warscore(db, rec)` reading `war_quest_warscore_shift` from `quest_rules.json` for `qt_p3_war_*` quests.
  - **Writable files:** `v2/crates/sim-story/src/quests/service_outcomes.rs` (new), `v2/crates/sim-story/src/quests/mod.rs`, `v2/crates/sim-story/src/quests/generator.rs`, `v2/crates/sim-story/src/quests/generator_helpers.rs`, `v2/crates/sim-story/src/quests/service.rs`, `v2/crates/sim-story/src/quests/service_deadlines.rs`, `v2/crates/sim-story/tests/wave15_4b_quests_inter.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4b_p1_06_quest_outcomes_runner_and_war_quest_warscore_shift` in `wave15_4b_quests_inter.rs`: (1) complete quest with `wealth`, `adversary_sect` standing, `injury`, and `death` outcomes -> assert all 4 execute cleanly with conserved LT; (2) fail quest with `on == "failed"` outcome -> assert failure outcome triggers; (3) complete `qt_p3_war_vanguard_skirmish` -> assert active `w_wars` warscore shifts by `war_quest_warscore_shift[tier]`.

#### `RC15-4B-P1-07` [P1] [PRE-EXISTING] — Missing season-end `on_season_end` (`evaluate_defeat_hold` deadline extensions up to `stage_hold: 4` & auto-`reach`/`craft`)
- **Merged Raw IDs:** `R8-H10-04`
- **Verified Live Evidence:** `v2/crates/sim-story/src/quests/service_deadlines.rs:467-544` has `0` hits for `defeat_hold` / `evaluate_defeat_hold` / `fight_ratio` across `v2/crates/`. `135/225` quest templates contain a `defeat` stage, and `assets/data/quest_rules.json` configures `stage_hold: 4` (`quest_service.gd:1029-1075`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original `check_quest_deadlines` implemented only naive `abs_season >= deadline` expiration, omitting oracle `on_season_end` auto-advances (`reach`/`craft`) and `evaluate_defeat_hold`.
  - **Sibling sweep:** Checked `quests/service_deadlines.rs` & `quests/stages.rs` (`stages.rs` already has `item_matches_stage` and `reach` checks).
  - **Structural fix design:** Inside `check_quest_deadlines` (before expiration), run oracle `on_season_end`: (a) auto-advance met `reach` stages and unclaimed matching `craft` stages; (b) for active quests whose current stage is `"defeat"` with `abs_season >= deadline`, evaluate `defeat_hold` (`holds_used < stage_hold` (4) and target still alive & reachable/combat-eligible -> extend `deadline_season += 1` and increment `defeat_holds_used`).
  - **Writable files:** `v2/crates/sim-story/src/quests/service_deadlines.rs`, `v2/crates/sim-story/src/quests/stages.rs`, `v2/crates/sim-story/tests/wave15_4b_quests_inter.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4b_p1_07_season_end_defeat_hold_and_auto_reach_craft` in `wave15_4b_quests_inter.rs`: (1) defeat-stage quest reaching deadline extends up to `stage_hold = 4` seasons then expires cleanly on season 5; (2) player already at `reach` target place or holding matching newly crafted item auto-advances on `check_quest_deadlines`.

#### `RC15-4B-P1-08` [P1] [PRE-EXISTING] — `dialogue_voice` overwrites `seniority` with `"cold"`/`"hostile"` when `rank <= 1`, inverting Master/Disciple and Senior/Junior address forms
- **Merged Raw IDs:** `R8-N10-P1-6`
- **Verified Live Evidence:** `v2/crates/sim-story/src/interaction/dialogue_voice.rs:58-76, 273, 419` sets `register = "hostile" | "cold" | "senior" | "junior" | "peer"` and passes `seniority: &voice.register` into `AddressInput` (`bilingual_address.rs:20, 62-97`), which expects strictly `"senior" | "peer" | "junior"` orthogonal to `band`. A cold Master (`rank == 1`) speaking to a Disciple evaluates `("cold" == "senior") == false` -> selects `"disciple_to_master"`, calling their own disciple **"sư phụ" (Master)**!
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original `dialogue_voice.rs` collapsed two orthogonal axes (`band` = attitude, `seniority` = realm/master hierarchy) into a single `register` string.
  - **Sibling sweep:** Audited both `AddressInput` construction sites in `dialogue_voice.rs:273, 419` (and verified `sim-rules/src/text/bilingual_address.rs:62-97` already handles `band` & `seniority` orthogonally!).
  - **Structural fix design:** Add a separate `seniority: &'static str` (`"senior" | "peer" | "junior"` purely from realm / `su_do` master-disciple hierarchy) on `VoiceProfile`, keeping `register` for dialogue line selection while passing `band: &voice.band` and `seniority: voice.seniority` into `AddressInput` at `L273` and `L419`.
  - **Writable files:** `v2/crates/sim-story/src/interaction/dialogue_voice.rs`, `v2/crates/sim-story/tests/wave15_4b_quests_inter.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4b_p1_08_cold_master_addresses_disciple_as_master_not_disciple` in `wave15_4b_quests_inter.rs`: create cold (`attitude = -20`) Master (`realm = 3`) & Disciple (`realm = 1`) with `su_do` pin -> assert Master's `AddressInput` selects `"master_to_disciple"` (NOT `"disciple_to_master"`), and cold high-realm senior preserves `"senior"`.

#### `RC15-4B-P1-09` [P1] [PRE-EXISTING] — Spirit insect colonies (`insect_colonies`) are never inherited or cleared on succession
- **Merged Raw IDs:** `R8-N10-P1-7`
- **Verified Live Evidence:** `0` references to `insect_colonies` across `v2/crates/sim-story/src/succession/` (vs oracle `session_succession.gd:698, 802-822, 1785-1855` `_inherit_held_companions_to_heir` + `_inherit_colony_batch`). Dead predecessor retains all colonies while heir inherits zero.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original `succession/estate.rs` only ported `old.beasts`, omitting `old.insect_colonies`.
  - **Sibling sweep:** Swept `insect_colonies` across `sim-story/src/` (`0` hits) & `sim-world/src/` (`beasts.rs`, `alloc_profile.rs` — both fixed in `3B` to handle `Array` & `Object`!).
  - **Structural fix design:** In `succession/estate.rs`: extract & clear `old.insect_colonies` (supporting both `Value::Array` and `Value::Object`), transfer eligible colonies to heir up to heir's `colony_slots_total` (deduping species, setting `heirloom_locked = true` & `mode = "dormant"` when `tier > max_inherit_realm` matching `session_succession.gd:1785-1855`), and leave `old.insect_colonies = None`.
  - **Writable files:** `v2/crates/sim-story/src/succession/estate.rs`, `v2/crates/sim-story/tests/wave15_4b_agency_ev_succ.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4b_p1_09_succession_inherits_and_clears_insect_colonies` in `wave15_4b_agency_ev_succ.rs`: settle estate of predecessor holding 2 colonies (1 at heir realm, 1 above `max_inherit_realm`) -> assert predecessor's `insect_colonies` is cleared, heir receives eligible colonies up to slot cap, and over-realm colony is marked `heirloom_locked = true` + `mode = "dormant"`.

#### `RC15-4B-P1-10` [P1] [PRE-EXISTING] — First meeting (`greet` with `!met_player`) never computes Formula F3 `att0`, leaving newly met NPCs stuck at `attitude = 0`
- **Merged Raw IDs:** `R8-N10-P1-8`
- **Verified Live Evidence:** `v2/crates/sim-story/src/interaction/verbs.rs:119, 448-451, 522-527` sets `met_player = Some(true)` and `delta_att = 0` on `first_meeting` without calling `compute_npc_opinion` / Formula F3 `att0` (`interaction_service.gd:689`, `npc_traits.gd:1734-1743`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original `verbs.rs` skipped `greet`'s normal `+delta_att` on first meeting as intended by v1, but forgot to replace it with the `att0` initialization that `session.meet(npc)` performs.
  - **Sibling sweep:** Checked `interaction/verbs.rs` & `interaction/season_tick.rs` (`compute_npc_opinion` ALREADY exists in `season_tick.rs`!).
  - **Structural fix design:** When `first_meeting == true` on any interaction verb (especially `greet`), compute initial `att0` via `season_tick::compute_npc_opinion(db, &npc_snap, &actor_snap, abs_season)` + sect standing & hostile threshold clamp (`npc_traits.gd:1734-1743`), initialize `npc.attitude = Some(att0)` BEFORE applying verb effects (with `greet` keeping `delta_att = 0` on first meeting).
  - **Writable files:** `v2/crates/sim-story/src/interaction/verbs.rs`, `v2/crates/sim-story/src/interaction/season_tick.rs`, `v2/crates/sim-story/tests/wave15_4b_quests_inter.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4b_p1_10_first_meeting_initializes_formula_f3_att0` in `wave15_4b_quests_inter.rs`: greet an unmet NPC from an opposed demonic sect (or matching traits/high sect standing) -> assert `met_player == Some(true)` and `attitude` jumps immediately to non-zero Formula F3 `att0` (negative for opposed alignment/feud, positive for allied/shared traits).

#### `RC15-4B-P1-11` [P1] [PRE-EXISTING] — `pick_tournament_champion` does NOT exclude `p.is_player` and ignores active cycle's `contender_ids`
- **Merged Raw IDs:** `R8-N10-P1-9`, `R8-H10-18`
- **Verified Live Evidence:** `v2/crates/sim-story/src/evergreen/select.rs:204-254` omits `!p.is_player` (unlike `pick_prodigies:288` & `pick_tournament_contenders:400`) and pools top-8 living people from `db.living()` instead of using the active tournament cycle's `contender_ids` when `tournament_participants` is unset (`evergreen_world_cycles.gd:2221, 3008, 3356`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Pre-existing `pick_tournament_champion` omitted `!p.is_player` and didn't receive the cycle's `contender_ids` from `evergreen/state.rs:475`.
  - **Sibling sweep:** Checked all selector functions in `evergreen/select.rs` (`pick_prodigies`, `pick_tournament_contenders`, `pick_tournament_champion`).
  - **Structural fix design:** Filter `!p.is_player` inside `pick_tournament_champion` (`L207`), pass the active cycle's `contender_ids` from `state.rs:475` as primary candidate pool (falling back to `w_world_ledgers["tournament_participants"]` then non-player `db.living()` only when `contender_ids` has no living non-player fighters).
  - **Writable files:** `v2/crates/sim-story/src/evergreen/select.rs`, `v2/crates/sim-story/src/evergreen/state.rs`, `v2/crates/sim-story/tests/wave15_4b_agency_ev_succ.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4b_p1_11_auto_tournament_excludes_player_and_uses_contender_ids` in `wave15_4b_agency_ev_succ.rs`: make player the highest-rated cultivator in world while tournament bracket has specific `contender_ids`; auto-settle tournament -> assert champion is chosen strictly from `contender_ids` and is NEVER `player_id`.

#### `RC15-4B-P1-12` [P1] [PRE-EXISTING] — Quest offer generator fallback bypasses issuer cooldowns (`exclude_template_ids`) & `offer_kinds`/`place_kinds`, emits targetless `defeat` quests, and ignores `adversary_attitude_max` (`30`)
- **Merged Raw IDs:** `R8-N10-P1-10`
- **Verified Live Evidence:** `v2/crates/sim-story/src/quests/generator.rs:321-334, 365-374` & `generator_helpers.rs:320-351`: fallback `filter(false, true)` drops `exclude_template_ids` (re-offering templates on 8/16-season cooldown); `filter(false, false)` drops `offer_kinds`/`place_kinds`; empty `unspent_targets_for` still emits `QuestOffer` with `target_id = ""` (uncompletable `defeat` stage); `unspent_targets_for` omits `attitude <= adversary_attitude_max` (`30` in `assets/data/quest_rules.json`) and close-bond exclusions (`dao_lu`/`ket_nghia`/`su_do`/`kin`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original generator added broad relaxation fallbacks to ensure non-empty boards, inadvertently dropping hard cooldown/source/target/attitude invariants.
  - **Sibling sweep:** Checked `quests/generator.rs`, `generator_helpers.rs`, `service_offers.rs:88-100`.
  - **Structural fix design:** Never drop `exclude_template_ids` or `offer_kinds` on fallback (return `None` if no valid template exists); when `tpl_needs_non_offerer_target(tpl)` is true and `unspent_targets_for` is empty, reject that template / pick another (never emit `target_id = ""` for a `defeat` quest); in `unspent_targets_for`, reject candidates with `attitude > adversary_attitude_max` (`30`) or close bonds (`dao_lu`/`ket_nghia`/`su_do`/`kin`) with the player/issuer.
  - **Writable files:** `v2/crates/sim-story/src/quests/generator.rs`, `v2/crates/sim-story/src/quests/generator_helpers.rs`, `v2/crates/sim-story/tests/wave15_4b_quests_inter.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4b_p1_12_quest_generator_enforces_cooldown_target_and_adversary_att_cap` in `wave15_4b_quests_inter.rs`: (1) all matching templates in `exclude_template_ids` -> returns `None` (no cooldown bypass); (2) no valid adversary -> never emits targetless `defeat` offer; (3) NPC with `attitude = 50` or `dao_lu` pin is excluded from `unspent_targets_for`.

#### `RC15-4B-P1-13` [P1] [REGRESSION] — `f7_trait_conflict` mutates `actor.tam_ma` and `heart_demon_used` before fallible effect execution
- **Merged Raw IDs:** `R8-H10-05`
- **Verified Live Evidence:** `v2/crates/sim-story/src/interaction/verbs.rs:388-441` commits `a.tam_ma += raw_tm` and `a.heart_demon_used` BEFORE the `for eff in effects` loop where `verb_effects.rs:301-319` can return `Some("dao_lu_ineligible" | "bond_exclusion")` (missing from `verb_prevalidate.rs`), permanently corrupting `tam_ma` on refused interactions.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added `f7_trait_conflict` inline before effect execution and `verb_prevalidate.rs` omitted `"form_bond"` validation.
  - **Sibling sweep:** Audited all fallible effect arms in `verb_effects.rs` vs `verb_prevalidate.rs`.
  - **Structural fix design:** Add `"form_bond"` (`dao_lu_ineligible`, `bond_exclusion`) and all other fallible checks into `verb_prevalidate.rs`, AND defer committing `a.tam_ma` / `a.heart_demon_used` strictly until AFTER `for eff in effects` succeeds with `None` error!
  - **Writable files:** `v2/crates/sim-story/src/interaction/verbs.rs`, `v2/crates/sim-story/src/interaction/verb_prevalidate.rs`, `v2/crates/sim-story/tests/wave15_4b_quests_inter.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4b_p1_13_failed_bond_verb_never_mutates_tam_ma` in `wave15_4b_quests_inter.rs`: invoke trait-conflicting bond verb against ineligible NPC (`dao_lu_ineligible`) -> assert refusal AND `actor.tam_ma` & `actor.heart_demon_used` remain bit-identical to pre-call values.

#### `RC15-4B-P1-14` [P1] [REGRESSION] — `separate_dao_lu` wipes `spouse.home_id` when spouses independently share a home without co-residing
- **Merged Raw IDs:** `R8-H10-06`
- **Verified Live Evidence:** `v2/crates/sim-story/src/interaction/service.rs:579-585`: `clear_spouse_home = (shared_home && (!actor_co_with_spouse || spouse_co_with_actor)) || ...` evaluates to `true` when BOTH `actor_co_with_spouse == false` AND `spouse_co_with_actor == false` (spouses who independently had the same `home_id` and never co-resided!), wiping `spouse.home_id` to `None`; and when `actor.home_id == None` and `actor` traveled away after `co_reside_dao_lu`, `spouse_home_id == actor_loc_id` fails so `spouse.home_id` stays stuck.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 boolean formula used `!actor_co_with_spouse || spouse_co_with_actor` instead of requiring `spouse_co_with_actor` (the spouse actually moved in with the actor!).
  - **Sibling sweep:** Checked `co_reside_dao_lu` & `separate_dao_lu` in `interaction/service.rs`.
  - **Structural fix design:** Clear `actor.home_id` ONLY when `actor_co_with_spouse && shared_home`, and clear `spouse.home_id` ONLY when `spouse_co_with_actor && (shared_home || actor_home_id.is_none() || spouse_home_id == actor_loc_id)` (never when neither spouse co-resided, and also clean up when actor had no abode and later traveled).
  - **Writable files:** `v2/crates/sim-story/src/interaction/service.rs`, `v2/crates/sim-story/tests/wave15_4b_quests_inter.rs`.
  - **Mandatory Regression Test Spec:** `rc15_4b_p1_14_separate_dao_lu_preserves_independent_shared_home` in `wave15_4b_quests_inter.rs`: two non-co-residing Dao Companions sharing `home_id = "l1"` call `separate_dao_lu` -> assert NEITHER `home_id` is cleared; then test `spouse_co_with_actor = true` (both with actor abode and after actor traveled) -> assert `spouse.home_id` clears cleanly.

### P2 RCs (`4B`)

#### `RC15-4B-P2-01` [P2] [PRE-EXISTING] — NPC travel destination ignores ambition semantics, routing uniformly across continent-wide `all_places`
- **Merged Raw IDs:** `R8-N10-P2-7`, `R8-H10-07`
- **Verified Live Evidence:** `v2/crates/sim-story/src/agency/mod.rs:483-506` & `ambition_pull.rs:379-384`: every goal except `seek_treasure` with `relic_lure` picks `all_places[(h as usize) % all_places.len()]`, sending `serve_sect` away from `sect_hq` (fighting its own `+2.20` pull) and `flee_danger` into active war fronts / beast tides (`npc_agency_engine.gd:2221-2275`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original `agency/mod.rs` used a placeholder hash over `all_places` instead of per-goal destination pools (`agency/mod.rs` is already 753 LOC!).
  - **Sibling sweep:** Checked `agency/mod.rs`, `agency/ambition_pull.rs`, `agency/travel.rs`.
  - **Structural fix design:** Extract per-ambition destination picker into new `v2/crates/sim-story/src/agency/travel_targets.rs` (`<= 240` LOC): `serve_sect` -> sect war front or `sect.hq_place_id`; `trade_or_auction` -> active auction/tournament/market place; `explore_secret_realm` -> open secret realm; `seek_treasure` -> relic lure / ruin / secret realm; `hunt_rival` -> rival's location; `flee_danger` -> safe non-war non-crisis place in region; fallback to visible places only when semantic pool is empty.
  - **Writable files:** `v2/crates/sim-story/src/agency/travel_targets.rs` (new), `v2/crates/sim-story/src/agency/mod.rs`, `v2/crates/sim-story/tests/wave15_4b_agency_ev_succ.rs`.

#### `RC15-4B-P2-02` [P2] [PRE-EXISTING] — `recent_wars_5y` is always `0` (`start_year` vs `started_year` mismatch) and concluded wars are omitted from `count_war_metrics`
- **Merged Raw IDs:** `R8-C03-P2-3` *(paired with `3B` producer half in `RC15-3B-P2-05`)*
- **Verified Live Evidence:** `v2/crates/sim-story/src/agency/dynamic_ages_telemetry.rs:62-77` reads `"start_year" | "year" | "start_season"` while `sim-world/src/sects/wars.rs:145-146` writes `"started_year"` / `"started_season"`, and `count_war_metrics` never inspects concluded wars in `w_world_ledgers["wars"]` (`dynamic_ages_engine.gd:1800, 3820-3829`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Cross-crate key-name drift (`started_year` vs `start_year`) plus missing `w_world_ledgers["wars"]` scan.
  - **Sibling sweep:** Audited `dynamic_ages_telemetry.rs:40-88` & `648-693`, and `sects/wars*.rs` (`3B`).
  - **Structural fix design:** Read `"started_year" | "start_year" | "year"` and `"started_season" | "start_season"` in `count_war_metrics`, and count both active `w_wars` and concluded `w_world_ledgers["wars"]` ended/started within 5 years (deduped by war ID).
  - **Writable files:** `v2/crates/sim-story/src/agency/dynamic_ages_telemetry.rs`, `v2/crates/sim-story/tests/wave15_4b_agency_ev_succ.rs`.

#### `RC15-4B-P2-03` [P2] [PRE-EXISTING] — **Dao Lineages Scope Check & Phase-1 Foundation**: `dao_lineages.gd` unported in `v2/`
- **Merged Raw IDs:** `R8-C03-P2-4`
- **Verified Live Evidence:** Only 2 hits for `dao_lineages` across all `v2/crates/` (`dynamic_ages_telemetry.rs:695, 701`). Oracle `src/gameplay/world/dao_lineages.gd` is a 1,453-LOC feature system (`design/gdd/dynamic-ages-and-lineages.md` #52 Rules 10–11, Formula E).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original v2 port deferred `DaoLineages` while importing `y200_prestate.json` lineage records.
  - **Sibling sweep:** Cross-checked `R8_T01` cluster `M17` (`npc_memories_milestones_lineages_test.gd` & `test_cycle12_92_certification_gates.gd` `C12-A`: 24 compound surnames, `su_mon`/`blood` suffixes, 128-lineage cap eviction) and `C03-P1-4` GP renown scoring.
  - **Structural fix design (Explicit Wave 15 Scope Decision):**
    - **IN WAVE 15 SCOPE (`4B` Phase-1 Foundation):** Add `v2/crates/sim-story/src/agency/dao_lineages.rs` (`<= 550` LOC) implementing the core persisted `w_world_ledgers["dao_lineages"]` subsystem: 24 compound surnames, distinct `su_mon`/`blood` formatting, `register_lineage`, `enroll_member`, `add_renown`, `on_person_death`, `enforce_cap(MAX_LINEAGES = 128)` evicting extinct lineages first, and pure `get_lineage_bonus` query; wire renown/founding updates in `agency/milestones.rs`. This unblocks BOTH `M17` (`C12-A` & `npc_memories_milestones_lineages_test`) AND live GP renown accumulation (`RC15-4B-P1-01`) on new v2 worlds!
    - **EXPLICITLY DEFERRED TO POST-WAVE-15 FEATURE SLICE (zero churn on `2A`/`3B`/`5B`/`5C`/`8C`):** Wiring `get_lineage_bonus` (+2.5–8% cult / +1–3% bt) into `sim-rules::StatSheet` & `S2_people`, `bootstrap_initial_lineages` in `sim-session::worldgen`, and `build_3gen_tree` UI DTOs — deferred so Wave 15 does not alter `StatSheet`/worldgen parity baselines across 5 lanes.
  - **Writable files:** `v2/crates/sim-story/src/agency/dao_lineages.rs` (new, `<= 550` LOC), `v2/crates/sim-story/src/agency/milestones.rs`, `v2/crates/sim-story/src/agency/mod.rs`, `v2/crates/sim-story/tests/wave15_4b_agency_ev_succ.rs`.

#### `RC15-4B-P2-04` [P2] [REGRESSION] — Expired/lapsed quests apply 16-season `reoffer_cooldown_failed` instead of 8-season `reoffer_cooldown_default`, and read nonexistent `reoffer_cooldown_dropped`
- **Merged Raw IDs:** `R8-N10-P2-2`
- **Verified Live Evidence:** `v2/crates/sim-story/src/quests/service_deadlines.rs:474-478` & `quests/service.rs:321-326` vs `assets/data/quest_rules.json` (`reoffer_cooldown_default: 8`, `reoffer_cooldown_failed: 16`, NO `reoffer_cooldown_dropped`) & oracle `quest_service.gd:1851-1853`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 guessed `"reoffer_cooldown_dropped"` and lumped `"expired"`/`"lapsed"` with `"failed"`.
  - **Sibling sweep:** Checked all `record_reoffer_cooldown` call sites (`service.rs:321, 530`, `service_deadlines.rs:477`).
  - **Structural fix design:** Apply `rule_i64("reoffer_cooldown_failed", 16)` strictly on `"failed"` quests, and `rule_i64("reoffer_cooldown_default", 8)` on `"completed"`, `"expired"`, `"lapsed"`, `"dropped"`, and `"abandoned"` quests.
  - **Writable files:** `v2/crates/sim-story/src/quests/service_deadlines.rs`, `v2/crates/sim-story/src/quests/service.rs`.

#### `RC15-4B-P2-05` [P2] [REGRESSION] — `repay` for active tie gratitude debt does not clear `tie.debt` synchronously, allowing unlimited same-season `repay` spam
- **Merged Raw IDs:** `R8-N10-P2-3`
- **Verified Live Evidence:** `v2/crates/sim-story/src/interaction/verb_loans.rs:483-491` enqueues `"repay"` without clearing `tie.debt` synchronously (contrast oracle `interaction_service.gd:1935-1940`). Because `repay` has `bypass_season_limit: true` and `cooldown: 0`, players can spam `repay` infinitely in one season.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 (`RC6-04-P2-25`) queued `"repay"` for `S8b` instead of synchronously calling `sim_world::ties::ties_pin::end_part(db, actor, npc, "debt", "repaid", abs_season)`.
  - **Sibling sweep:** Checked `verb_loans.rs:480-525` (`favour` repayment vs `debt` repayment).
  - **Structural fix design:** Synchronously clear `tie.debt` via `sim_world::ties::ties_pin::end_part(req.db, req.actor_id, req.npc_id, "debt", "repaid", req.abs_season)` (and clear `tie.pin["favour"]` synchronously on favour repayment) so repeated same-season calls immediately refuse cleanly.
  - **Writable files:** `v2/crates/sim-story/src/interaction/verb_loans.rs`, `v2/crates/sim-story/tests/wave15_4b_quests_inter.rs`.

#### `RC15-4B-P2-06` [P2] [PRE-EXISTING] — Missing `clan_ripple`, missing `has_pending_event_in_world` guard on timed verbs, and missing `k_ch` presence scaling on general positive `attitude_delta`
- **Merged Raw IDs:** `R8-N10-P2-4`
- **Verified Live Evidence:** `v2/crates/sim-story/src/interaction/verbs.rs:145-155` omits `has_pending_event_in_world(req.db)` on `vdef.time > 0.0` (`interaction_service.gd:484`); `verb_effects.rs:64-142` omits `max(0.0, 1.0 + k_ch * (mi_luc - 50.0))` on positive `"attitude"` effects (`interaction_rules.gd:273-276`); `assets/data/npc_interactions.json["clan_ripple"]` (`min_abs_delta: 6.0, share: 0.25, max_recipients: 6`) is unimplemented.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original interaction engine applied `k_ch` only to `greet`/`gift`, omitted pending-event blocking on timed verbs, and left `clan_ripple` unported.
  - **Sibling sweep:** Checked `verbs.rs`, `verb_effects.rs`, `verb_manuals.rs`.
  - **Structural fix design:** Guard `vdef.time > 0.0` on `!crate::events::pulse::has_pending_event_in_world(req.db)` (`refuse("pending_event_blocks_timed_verb")`); apply `k_ch` presence multiplier to positive `"attitude"` gains in `verb_effects.rs`; apply `clan_ripple` (up to `max_recipients = 6` living clanmates when `|delta_att| >= 6`, `share = 0.25`) in `verbs.rs` after attitude commit.
  - **Writable files:** `v2/crates/sim-story/src/interaction/verbs.rs`, `v2/crates/sim-story/src/interaction/verb_effects.rs`, `v2/crates/sim-story/tests/wave15_4b_quests_inter.rs`.

#### `RC15-4B-P2-07` [P2] [REGRESSION] — `apply_copy_manual` uses 1-indexed fallback tier `(realm + 1).clamp(1, 4)` against 0-indexed 4-element `items_cong_phap.tiers` and ignores `def.tier == 0`
- **Merged Raw IDs:** `R8-N10-P2-5`
- **Verified Live Evidence:** `v2/crates/sim-story/src/interaction/verb_effects_ext.rs:44-56, 118-120`: `items_cong_phap.json["tiers"]` is 0-indexed `0..=3`, so `(realm + 1).clamp(1, 4)` overflows at `realm >= 3` and `if def.tier > 0` skips tier-0 defs.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 (`RC504-P0-08`) confused 1-indexed tier display with 0-indexed `tiers` array.
  - **Sibling sweep:** Checked `verb_effects_ext.rs` & `verb_manuals.rs`.
  - **Structural fix design:** Use `ec.npc.realm_index.clamp(0, 3)` as 0-indexed fallback tier, prefer `def.tier.clamp(0, 3)` unconditionally (`>= 0`), and index `items_cong_phap.tiers.get(tier as usize)`.
  - **Writable files:** `v2/crates/sim-story/src/interaction/verb_effects_ext.rs`.

#### `RC15-4B-P2-08` [P2] [REGRESSION] — `pull_unseen_news` & `apply_ask_history_lore` check `ev.people` for `npc_sect` instead of `ev.data` sect fields (and bypass cached dialogue overlays)
- **Merged Raw IDs:** `R8-N10-P2-6`, `R8-H10-25`
- **Verified Live Evidence:** `v2/crates/sim-story/src/interaction/verb_lore.rs:139, 219, 484`: `EventRecord` (`sim-data/src/records_world.rs:389-427`) has NO `sects` field — sect IDs live in `ev.data["sect_id" | "host_sect_id" | "attacker" | "defender" | "sects"]` and `ev.extras["sects"]`, never `ev.people`. Line `219` calls `get_dialogue_overlays()` directly instead of cached overlays.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `verb_lore.rs` reused `ev_mentions_str(&ev.people, npc_sect)` instead of adding a small `ev_mentions_sect(ev, npc_sect)` helper.
  - **Sibling sweep:** Checked both sites (`L139`, `L484`) and overlay lookup (`L219`) in `verb_lore.rs`.
  - **Structural fix design:** Add `ev_mentions_sect(ev, npc_sect)` checking `ev.data` (`sect_id`, `host_sect_id`, `attacker`, `defender`, `sects` array) and `ev.extras["sects"]`, and read cached dialogue overlays via `data_cache::story_data()`.
  - **Writable files:** `v2/crates/sim-story/src/interaction/verb_lore.rs`.

#### `RC15-4B-P2-09` [P2] [PRE-EXISTING] — Tier-2 `cultivate_diligently` early-`continue` never resets `agent["state"] = STATE_IDLE` once `goal_cooldowns` is populated, expired `goal_cooldowns` never prune, and NPC `tu_vi +=` lacks bottleneck clamp
- **Merged Raw IDs:** `R8-N10-P2-8` *(also sweeps `agency/mod.rs:569` sibling of `R8-C03-P3-1`)*
- **Verified Live Evidence:** `v2/crates/sim-story/src/agency/mod.rs:569, 579-605` & `agency/tier_sync.rs:88-98`: `goal_cooldowns` entries are never pruned (`npc_agency_engine.gd:1421, 1676`), so `can_clear` stays permanently `false` after one cooldown and `continue;` skips resetting `agent["state"] = STATE_IDLE` and clearing stale `ambitions`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Pre-existing `can_clear` check combined with Wave 14 `tier_sync.rs` populating `goal_cooldowns` without a prune step.
  - **Sibling sweep:** Checked `agency/mod.rs:560-615` & `agency/tier_sync.rs`.
  - **Structural fix design:** Prune expired entries (`exp <= ctx.abs_season`) from `ag["goal_cooldowns"]` on every evaluation BEFORE checking `can_clear`; when `chosen_goal == GOAL_CULTIVATE_DILIGENTLY && eff_tier >= 2 && !can_clear`, still reset `ag["state"] = "IDLE"` and clear `ag["ambitions"]` rather than leaving `"PURSUING_LOCAL"` stuck; ensure `agency/mod.rs:569` caps NPC `tu_vi` cleanly without runaway overflow.
  - **Writable files:** `v2/crates/sim-story/src/agency/mod.rs`, `v2/crates/sim-story/src/agency/tier_sync.rs`.

#### `RC15-4B-P2-10` [P2] [REGRESSION] — `refresh_rumor_leads` omits `template_id`/`template_name`, filters `p.realm_index >= applicant_realm`, and mixes generic world news into `rumor_leads`
- **Merged Raw IDs:** `R8-N10-P2-9`, `R8-H10-13`
- **Verified Live Evidence:** `v2/crates/sim-story/src/quests/board.rs:475-545`: excludes contacts with `p.realm_index < ctx.applicant_realm` (starving high-realm players), emits major leads with no `template_id`/`template_name`, and backfills generic `db.events` news into `rec.rumor_leads` (contrast `quest_board.gd:127-130, 344-450`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 (`RC6-04-P2-19`) synthesized rumor leads directly from `db.living()` + `db.events` without binding eligible `major` quest templates.
  - **Sibling sweep:** Checked `quests/board.rs:436-572`.
  - **Structural fix design:** Remove the `p.realm_index < ctx.applicant_realm` filter (allow any living regional patron with `attitude > -30` matching an eligible `major` template), bind `template_id` and `template_name` from an eligible `major` template on every major lead, and stop mixing unrelated `db.events` news items into `rec.rumor_leads`.
  - **Writable files:** `v2/crates/sim-story/src/quests/board.rs`.

#### `RC15-4B-P2-11` [P2] [REGRESSION] — Excluded breakthrough items are skipped from death disposal, leaving dead predecessors owning active `lost = false` breakthrough items
- **Merged Raw IDs:** `R8-N10-P2-10`
- **Verified Live Evidence:** `v2/crates/sim-story/src/succession/estate.rs:220-256` hits `continue;` on `is_breakthrough_item(&it_snap)` (`L229`) BEFORE lines `249-256` mark un-inherited items `lost = Some(true)` and `destroyed_year` (contrast `session_succession.gd:1707` -> `world_db.gd:4749-4773`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 reused the inheritance exclusion predicate (`is_breakthrough_item`) inside the post-inheritance disposal loop by mistake.
  - **Sibling sweep:** Checked `succession/estate.rs:95-102` (inheritance loop — MUST exclude BT items) vs `L220-256` (disposal loop — MUST dispose of un-inherited BT items!).
  - **Structural fix design:** Remove `|| is_breakthrough_item(&it_snap)` from the disposal skip guard at `estate.rs:229` so un-inherited breakthrough items owned by the deceased predecessor are properly marked `lost = Some(true)` / disposed.
  - **Writable files:** `v2/crates/sim-story/src/succession/estate.rs`.

#### `RC15-4B-P2-12` [P2] [PRE-EXISTING] — `inherit_abode` orphans heir's previous lower-grade abode in `places[heir_old_home].qi["abode"]`, and non-inherited predecessor abodes stay owned by dead predecessor
- **Merged Raw IDs:** `R8-N10-P2-11`
- **Verified Live Evidence:** `v2/crates/sim-story/src/succession/abode.rs:45-109`: when heir upgrades from old home `B` to inherited home `A`, `places[B].qi["abode"]` is never released (heir owns two place abodes); when `can_inherit_abode` is `false`, `places[old_home].qi["abode"]` stays owned by the dead predecessor (`session_succession.gd:2044-2068, 2224`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original `inherit_abode` only synced the newly inherited place's `qi["abode"]`, neglecting cleanup of superseded or non-inherited abode places.
  - **Sibling sweep:** Checked `succession/abode.rs`.
  - **Structural fix design:** Before overwriting `heir.home_id`, clear/release `places[heir_old_home].qi["abode"]` if distinct from `prev_home`; when `can_inherit_abode` is `false` (or `transferred == false`), release/ruin `places[old_home].qi["abode"]` and clear `old.home_id`/`old.abode_grade` so dead predecessors never remain active abode owners.
  - **Writable files:** `v2/crates/sim-story/src/succession/abode.rs`.

#### `RC15-4B-P2-13` [P2] [REGRESSION] — `on_item_crafted` stamps raw `abs_season` (potentially `-1`) before computing `eff_season`
- **Merged Raw IDs:** `R8-H10-09`
- **Verified Live Evidence:** `v2/crates/sim-story/src/quests/stages.rs:547-558`: inserts `crafted_season = abs_season` (`-1`) before computing `eff_season = abs_season_of_db(db)`, causing `item_matches_stage` (`L91`) to reject the item (`-1 < accepted_season`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 defined `eff_season` 5 lines too late.
  - **Sibling sweep:** Checked `quests/stages.rs` (`on_item_crafted` & `item_matches_stage`).
  - **Structural fix design:** Compute `eff_season` BEFORE stamping `it.extras["crafted_season"] = eff_season`.
  - **Writable files:** `v2/crates/sim-story/src/quests/stages.rs`.

#### `RC15-4B-P2-14` [P2] [PRE-EXISTING] — Completed non-board quests never permanently spend `source_fact` (`spent_facts`)
- **Merged Raw IDs:** `R8-H10-10`
- **Verified Live Evidence:** `v2/crates/sim-story/src/quests/service.rs:515-525` writes `tpl_id|fact_id` only to `db.quest_boards`, which `service_offers.rs:114` (`ask_work_with_templates`) ignores via `spent_pairs: &[]` (contrast `quest_service.gd:1844-1848`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Non-board offers had no persisted `spent_facts` store outside `db.quest_boards`.
  - **Sibling sweep:** Checked `quests/service.rs:515-533` & `quests/service_offers.rs:100-130`.
  - **Structural fix design:** Persist completed `tpl_id|fact_id` in `db.event_store` flag/meta (or `db.quest_boards` + world `spent_facts` map) and pass active `spent_pairs` into `ask_work_with_templates` (`service_offers.rs:114`).
  - **Writable files:** `v2/crates/sim-story/src/quests/service.rs`, `v2/crates/sim-story/src/quests/service_offers.rs`.

#### `RC15-4B-P2-15` [P2] [PRE-EXISTING] — Single-place templates roll unrelated `alt_reg_place` into `fact_id` and `travel_seasons`
- **Merged Raw IDs:** `R8-H10-11`
- **Verified Live Evidence:** `v2/crates/sim-story/src/quests/generator.rs:385-395, 486, 511-515`: `34/225` templates have zero stages with `place_slot == "target_place"`, yet `generate_offer` rolls a random `alt_reg_place`, adds `travel_seasons = 1`, and spends `tpl_id|<random_town>` on completion.
- **Root-Cause Diagnosis:**
  - **Why it happened:** `generate_offer` computed `resolved_target_place` unconditionally without checking whether any stage uses `"target_place"`.
  - **Sibling sweep:** Checked `quests/generator.rs` & `quests/generator_helpers.rs:373-388`.
  - **Structural fix design:** Gate `alt_reg_place` / `resolved_target_place` selection strictly on `tpl_uses_target_place(tpl)` (any stage with `place_slot == "target_place"`), keeping `resolved_target_place = params.place_id` and `travel_seasons = 0` for single-place templates.
  - **Writable files:** `v2/crates/sim-story/src/quests/generator.rs`, `v2/crates/sim-story/src/quests/generator_helpers.rs`.

#### `RC15-4B-P2-16` [P2] [PRE-EXISTING] — `accept_quest` omits issuer co-location, and neither accept path checks `sect_is_active` for `source == "sect"`
- **Merged Raw IDs:** `R8-H10-12`
- **Verified Live Evidence:** `v2/crates/sim-story/src/quests/service_offers.rs:216-237` checks `actor_loc != npc_loc`, while `accept_quest` (`L284-297`) omits co-location, and neither path checks `db.sects.get(sid).is_some_and(|s| s.status == Some("active"))` when `source == "sect"`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Post-`7e97463e8` added co-location to `accept_direct_offered_quest` only and omitted sect liveness in both functions.
  - **Sibling sweep:** Checked both accept paths in `quests/service_offers.rs`.
  - **Structural fix design:** Share a single `validate_accept_issuer_and_sect(db, actor_id, source, issuer_id, sect_id)` helper enforcing co-location for non-board person/sect offers AND active status for `source == "sect"` in both paths.
  - **Writable files:** `v2/crates/sim-story/src/quests/service_offers.rs`.

#### `RC15-4B-P2-17` [P2] [REGRESSION] — `TravelCostMatrix::eta_seasons` lets realm-0 ground travelers cross oceans via `direct_wild`
- **Merged Raw IDs:** `R8-H10-16`
- **Verified Live Evidence:** `v2/crates/sim-story/src/agency/travel.rs:285-292`: when `self.has_links` is true and `ground_network_cost` returns `None` (disconnected islands / no sea lane within cap) or exceeds `direct_wild`, realm-0 ground travelers (`band == 0`) fall back to Euclidean `direct_wild`, walking across oceans.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 added `has_links` ground graph routing while preserving `direct_wild` as an unconditional fallback/minimum instead of returning `None` for unreachable islands.
  - **Sibling sweep:** Checked `agency/travel.rs:270-310`.
  - **Structural fix design:** When `band == 0 && self.has_links`, return `None` if `ground_network_cost` returns `None` (no cross-ocean walking), and only allow `direct_wild` when origin and destination share the same continent/landmass (`region`/land-connected component).
  - **Writable files:** `v2/crates/sim-story/src/agency/travel.rs`.

#### `RC15-4B-P2-18` [P2] [REGRESSION] — `colocation.rs::is_non_arc_claimed` trusts `agent["arc_id"]` over actual in-memory `ActorClaims` owner
- **Merged Raw IDs:** `R8-H10-17`
- **Verified Live Evidence:** `v2/crates/sim-story/src/agency/colocation.rs:677-702`: calls `c.is_claimed(pid, None)` and returns `false` whenever `p.agent["arc_id"]` is non-empty, even if the active in-memory claim is a non-arc claim (`milestone`, `evergreen`, `cast_life`, `scripted`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** `ActorClaims` lacked an `owner_of_at` accessor, so Wave 14 approximated arc ownership by peeking `p.agent["arc_id"]`.
  - **Sibling sweep:** Paired with `3B` `tick_ctx.rs` `ActorClaims::owner_of_at` (`IC-W15-M2-06` / `RC15-3B-P3-08`).
  - **Structural fix design (`IC-W15-M2-06`):** Inspect the actual claim owner via `c.owner_of_at(pid, abs_season)` and treat it as an arc claim ONLY when the owner matches an active `arc_id` in `w_npc_arcs["active"]` (not merely `p.agent["arc_id"]` non-empty).
  - **Writable files:** `v2/crates/sim-story/src/agency/colocation.rs`.

#### `RC15-4B-P2-19` [P2] [PRE-EXISTING] — `settle_heir_estate_ex` uses wrong `max_plots` formula (`1 + realm + grade`), losing inherited planted herbs
- **Merged Raw IDs:** `R8-H10-19`
- **Verified Live Evidence:** `v2/crates/sim-story/src/succession/estate.rs:183-187`: computes `(1 + heir_realm + eff_abode_grade).max(1)` (`= 2` for realm-0 Grade-1 abode) instead of `sim_rules::character::rules::field_plots` (`base_plots = 3` + Thổ purity + sheet, `session_succession.gd:2069-2085`), permanently marking planted herbs on plots `>= 2` as `lost`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original succession port approximated plot cap instead of calling `sim_rules::character::rules::field_plots` (`sim-rules/src/character/rules.rs:139`).
  - **Sibling sweep:** Verified `sim-rules/src/character/rules.rs:139` & `sim-session/src/actions/economy_herbs.rs:26-30` use `field_plots` with `base_plots = 3`.
  - **Structural fix design:** Compute `max_plots` in `estate.rs:183` using `sim_rules::character::rules::field_plots` (reading `base_plots` from `cave_abode` / `GameData`, fallback `3`, plus heir's `LinhCan` Thổ purity & `StatSheet`).
  - **Writable files:** `v2/crates/sim-story/src/succession/estate.rs`, `v2/crates/sim-story/tests/wave15_4b_agency_ev_succ.rs`.

### P3 RCs (`4B`)

#### `RC15-4B-P3-01` [P3] [REGRESSION] — `quests/rewards.rs` hardcodes `realm_income_ir`, `FALLBACK_ER` is 2.5x–10x stale vs `events_budgets.json`, and `s_plan` clamps to `>= 1`
- **Merged Raw IDs:** `R8-N10-P3-1`, `R8-H10-21`
- **Verified Live Evidence:** `v2/crates/sim-story/src/quests/rewards.rs:94-116, 159`: `FALLBACK_ER = [60, 240, 1200, 6000, 30000]` vs `assets/data/events_budgets.json` `[80, 600, 5000, 40000, 300000]`; `realm_income_ir` hardcodes `FALLBACK_IR` instead of reading `session_actions.json` (`sect_base_income * income_realm_scale[realm]`); `s_plan` clamps `.max(1)` (`quest_rules.gd:69-74`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `quests/rewards.rs` copied outdated early-prototype fallback tables.
  - **Sibling sweep:** Checked `quests/rewards.rs` & `data_cache.rs:639-645` (`data_cache.rs` already has exact `[80, 600, 5000, 40000, 300000]`!).
  - **Structural fix design:** Sync `FALLBACK_ER` to `[80.0, 600.0, 5_000.0, 40_000.0, 300_000.0]`, derive `realm_income_ir` from cached `session_actions` (keeping `FALLBACK_IR` as fallback), and preserve `s_plan >= 0` for visit/reach-only custom quests.
  - **Writable files:** `v2/crates/sim-story/src/quests/rewards.rs`.

#### `RC15-4B-P3-02` [P3] [PRE-EXISTING] — Legacy auction volume fallback double-counts any auction without `settled_season` every season forever
- **Merged Raw IDs:** `R8-N10-P3-2`
- **Verified Live Evidence:** `v2/crates/sim-story/src/agency/dynamic_ages_telemetry.rs:585-594` re-adds `legacy_vol` on every season without checking `a.year == i64::from(year) && a.season == i64::from(season)`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Pre-existing fallback omitted date-match guard on `settled_s.is_none()`.
  - **Sibling sweep:** Checked `dynamic_ages_telemetry.rs:560-600`.
  - **Structural fix design:** Require `a.year == i64::from(year) && a.season == i64::from(season)` before adding `legacy_vol`.
  - **Writable files:** `v2/crates/sim-story/src/agency/dynamic_ages_telemetry.rs`.

#### `RC15-4B-P3-03` [P3] [REGRESSION] — Malformed `lead_a`/`lead_b` fallback skips releasing valid sibling lead's in-memory `ActorClaims` and `agent["arc_id"]`
- **Merged Raw IDs:** `R8-N10-P3-3`
- **Verified Live Evidence:** `v2/crates/sim-story/src/agency/arcs.rs:311-319` pushes both strings to `claim_clears` but never calls `claims.release(valid_pid, Some(&arc.id))` or `set_agent_arc_id(db, valid_pid, None)` on the valid sibling lead.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `let (Ok(pa), Ok(pb)) = ... else` discarded whichever lead parsed cleanly.
  - **Sibling sweep:** Checked `agency/arcs.rs:310-330`.
  - **Structural fix design:** Parse `pa_opt` and `pb_opt` independently; if either is `Err`, release `claims` and `set_agent_arc_id(db, pid, None)` for whichever side parsed `Ok(pid)` before pushing `claim_clears`.
  - **Writable files:** `v2/crates/sim-story/src/agency/arcs.rs`.

#### `RC15-4B-P3-04` [P3] [PRE-EXISTING] — `offer_still_valid` and `offered` orphan check ignore per-stage places/targets
- **Merged Raw IDs:** `R8-H10-20`
- **Verified Live Evidence:** `v2/crates/sim-story/src/quests/board.rs:602-621` & `quests/service_deadlines.rs:299` validate only top-level `place_id`/`target_id`, ignoring per-stage targets/places (`quest_board.gd:224-236`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Pre-existing validator only inspected top-level offer fields.
  - **Sibling sweep:** Checked `board.rs:602-621` & `service_deadlines.rs:290-315`.
  - **Structural fix design:** Iterate `offer.stages` / `rec["stages"]` in both checks and reject offers with missing stage places or dead non-skippable stage targets.
  - **Writable files:** `v2/crates/sim-story/src/quests/board.rs`, `v2/crates/sim-story/src/quests/service_deadlines.rs`.

#### `RC15-4B-P3-05` [P3] [PRE-EXISTING] — `trigger_stage_event` synthesizes stub `"Proceed"` choice; `on_event_resolved_with_story` skips place check
- **Merged Raw IDs:** `R8-H10-22`
- **Verified Live Evidence:** `v2/crates/sim-story/src/quests/stage_events.rs:186-207, 266-310` constructs a synthetic 1-choice event instead of loading an authored template when `stage.event_id` exists in `TemplateLibrary`, and `on_event_resolved_with_story` skips place check (latent on shipped JSON: `0` templates currently set `event_id` or `fail_on_check_fail`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Early stage-event stub left template lookup & place guard unimplemented.
  - **Sibling sweep:** Checked `quests/stage_events.rs`.
  - **Structural fix design:** When `stage.event_id` resolves in `TemplateLibrary` / `story_data()`, materialize the authored template (keeping `"Proceed"` strictly as fallback when `event_id` is empty/unauthored), and enforce stage place match in `on_event_resolved_with_story`.
  - **Writable files:** `v2/crates/sim-story/src/quests/stage_events.rs`.

#### `RC15-4B-P3-06` [P3] [PRE-EXISTING] — Missing `tgt.alive` guard on defeat attitude penalty and missing `fact_kinds` filter
- **Merged Raw IDs:** `R8-H10-23`
- **Verified Live Evidence:** `v2/crates/sim-story/src/quests/service.rs:502-513` mutates `tgt.attitude` without checking `tgt.alive`; `quests/generator.rs:299-330` does not filter templates by `fact_kinds`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Pre-existing omissions in quest completion & template filtering.
  - **Sibling sweep:** Checked `quests/service.rs:500-515` & `quests/generator.rs:295-335`.
  - **Structural fix design:** Add `&& tgt.alive` guard at `service.rs:509` and match optional `fact_kind` against `tpl.fact_kinds` (when non-empty and not containing `"any"`) in `generator.rs`.
  - **Writable files:** `v2/crates/sim-story/src/quests/service.rs`, `v2/crates/sim-story/src/quests/generator.rs`.

#### `RC15-4B-P3-07` [P3] [PRE-EXISTING] — `tempt` accept omits oracle's queued `soft` `"friend"` `+15` tie op
- **Merged Raw IDs:** `R8-H10-24`
- **Verified Live Evidence:** `v2/crates/sim-story/src/interaction/verb_effects.rs:96` executes JSON attitude delta only, omitting oracle `interaction_service.gd:2150-2165`'s `soft` `"friend"` `+15` (`cause: "tempt"`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Hardcoded oracle side effect outside `npc_interactions.json` was missed during initial verb port.
  - **Sibling sweep:** Checked `interaction/verb_effects.rs:85-105`.
  - **Structural fix design:** When `cid == "tempt"` and accepted, enqueue `soft` `"friend"` `+15` (`cause: {"kind": "tempt"}`) from `npc_id` to `actor_id`.
  - **Writable files:** `v2/crates/sim-story/src/interaction/verb_effects.rs`.

#### `RC15-4B-P3-08` [P3] [PRE-EXISTING] — `compute_coalition_friction_ex` omits turbulent/cataclysmic `st_war > 1.3 && rho_val > 1.25` coalition boost
- **Merged Raw IDs:** `R8-H10-26`
- **Verified Live Evidence:** `v2/crates/sim-story/src/agency/dynamic_ages_score.rs:536-590` omits `dynamic_ages_engine.gd:1078-1084` (`coalition_friction >= 12.0`, `coalition_pact_bonus = 1.40x` when `st_war > 1.3 && rho_val > 1.25`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original `compute_coalition_friction_ex` omitted the turbulent-era war boost branch.
  - **Sibling sweep:** Checked `agency/dynamic_ages_score.rs:530-595`.
  - **Structural fix design:** Apply `friction = friction.max(12.0)` and `pact_bonus *= 1.40` whenever active era has `st_war > 1.3 && rho_val > 1.25`.
  - **Writable files:** `v2/crates/sim-story/src/agency/dynamic_ages_score.rs`.

#### `RC15-4B-P3-09` [P3] [REGRESSION] — Lexicographic `anchor_place` bias in `evergreen/crisis.rs`, missing venue co-location in `evergreen/tournament.rs`, and unscoped Grand Auction shock (`IC-W15-M2-09`)
- **Merged Raw IDs:** `R8-H10-28` *(also fulfills `IC-W15-M2-09` from #298)*
- **Verified Live Evidence:** `v2/crates/sim-story/src/evergreen/crisis.rs:228-230` sorts lexicographically (`"l10"` < `"l2"`) and always picks `.first()` instead of seeded pick (`evergreen_world_cycles.gd:1495-1498`); `evergreen/tournament.rs:434-515` omits player co-location with `venue_place_id`; `evergreen/auction.rs:240` calls `apply_market_shock_val` without `"sect"`.
- **Root-Cause Diagnosis:**
  - **Why it happened:** Wave 14 `crisis.rs` used `.sort(); .first()`, `tournament.rs` omitted venue place check, and `auction.rs` relied on global shock fallback removed in `RC15-4A-P1-02`.
  - **Sibling sweep:** Checked all `evergreen/{crisis,tournament,auction}.rs` files.
  - **Structural fix design (`IC-W15-M2-09`):** Sort `visible_places` numerically (`PlaceId`) and pick `anchor_place` via seeded `lrng.rand_bounded`; enforce player `location_id == venue_place_id` in `resolve_player_tournament_challenge_with_claims` (when `venue_place_id` is non-empty); resolve `place_id -> region_id -> market_of_region -> sect_id` in `evergreen/auction.rs:240` and pass `"sect": venue_sect` to `apply_market_shock_val`.
  - **Writable files:** `v2/crates/sim-story/src/evergreen/crisis.rs`, `v2/crates/sim-story/src/evergreen/tournament.rs`, `v2/crates/sim-story/src/evergreen/auction.rs`.

#### `RC15-4B-P3-10` [P3] [PRE-EXISTING] — `abode_reattune_*` flags never consumed & `ascension_heirloom` ignores global `ascension_ids`
- **Merged Raw IDs:** `R8-H10-29`
- **Verified Live Evidence:** `v2/crates/sim-story/src/succession/abode.rs:70-73` writes `abode_reattune_needed`/`abode_reattune_seasons` (never cleared/settled) and `succession/estate.rs:39, 105` scans only `db.items_by_owner(&old_str)` ignoring global `ascension_ids` (`session_succession.gd:74-79, 1414, 1657`).
- **Root-Cause Diagnosis:**
  - **Why it happened:** Original succession port stamped flags without wiring reattune fee/clear helper or global `ascension_ids` lookup.
  - **Sibling sweep:** Checked `succession/{abode.rs,estate.rs,mod.rs}`.
  - **Structural fix design:** Add `settle_abode_reattune(db, heir_pid)` helper in `succession/abode.rs` (clearing `abode_reattune_*` once fee/season settles) and scan `db.world.extras["ascension_ids"]` (or `ascension_heirloom` ownerless items) alongside `db.items_by_owner(&old_str)` in `estate.rs:105`.
  - **Writable files:** `v2/crates/sim-story/src/succession/abode.rs`, `v2/crates/sim-story/src/succession/estate.rs`.

---

## 8. v1 Historical Test Migration Blueprint Fold-In (`R8_T01` Clusters `M10–M17`)

All 8 M2 clusters (`65` v1 GdUnit4 suites, `~4,900` est. LOC) are mapped disjointly across `3A`, `3B`, `4A`, `4B` with **zero file collisions** against any existing test file and strict **`<= 780` LOC** per file:

| Cluster | Wave 15 Sub-Lane | Exact Target Test File Path (`<= 780` LOC) | Est. LOC | Source v1 Suites | Core Invariants Migrated |
|---|---|---|---:|---:|---|
| **`M10`** | **`3A`** | `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` | ~620 | 12 | 705 provinces, Formula F1–F6 (slots, mortal population, shocks/blight/walls, access), minor-site growth/demotion (`RC15-3A-P1-01`), seat moves, `tally_halls` (`RC15-3A-P1-02`), uncapped works, Land Qi & Map Production F-H/I/L/J/M, map scars/secret realms. |
| **`M11`** | **`3A`** | `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` | ~640 | 12 | 10k–100k randomized `sell < buy` anti-arbitrage + haggle clamp, Pavilion 25% pool cap & 2-year vault FIFO expiry, stock bans (`AC-71`, `AC-ID-91`, Rule 18), Formulas A–L2, Trade Goods dust/scarcity (`RC15-3A-P2-08`), Craft Economy zero-demand & `draw_inputs` (`RC15-3A-P1-04`/`P1-06`), barter appraisal, 30y lost-item decay & unique return. |
| **`M12`** | **`3B`** | `v2/crates/sim-world/tests/v1_migrated_sects_compact_and_inheritance.rs` | ~600 | 8 | `compact_keeper` non-conquest doctrine & expansion cap (`RC15-3B-P1-04`), bankruptcy track step-down, F20/F21 & Thiên Xu `quang`/`am` admission, Rule 28 head succession & Enforcement Hall, inheritance priority chain + hereditary kin (`RC15-3B-P2-11`), celibate elders, and Great Project F4/F8 perks *(read-only calls to `provinces::great_projects`; 0 file overlap with `3A`)*. |
| **`M13`** | **`3B`** | `v2/crates/sim-world/tests/v1_migrated_build_preflight_analyzer.rs` | ~360 | 1 | All 9 `_detect_clock_conflicts` rules in `sim-world::build_gen::preflight`, `stance_cap` (>2 stances), scoped art speed `eff_cd`, zero-side-effect live extraction, and compiler parity for `art_tag_grant`/`root_has`/`root_lacks`/`adapted_copy`. |
| **`M14`** | **`4A`** | `v2/crates/sim-story/tests/v1_migrated_event_graph_and_content_lint.rs` | ~680 | 6 | Run `sim_story::events::validator::validate_library` + full v1 `EventDataValidator` rules on real shipped `assets/data/events_*.json` (342 stories, 1,112 story events, 915 hooks, 224 pulses): 0 dangling refs, 0 repeatable `tree_point` exploits, 50/50 sects, 69 cast Đạo awakenings, 93 way trials, 54 trait hooks, 0 missing `visible_when_locked` hints, 0 VI/EN `{token}` mismatches, compound AST & hook wiring. |
| **`M15`** | **`4A`** | `v2/crates/sim-story/tests/v1_migrated_special_branch_and_story_stages.rs` | ~660 | 7 | Full `visible_when_locked: true` contract (currently 0 tests in v2!), free-exit anti-softlock, locked resolve refusal & save/load retention, EventEngine priority/cooldown/Formula D cap (`RC15-4A-P1-05`/`P1-06`), stage-local `new_npc` binding, `market_shock` locality (`RC15-4A-P1-02`), cast scripted Đạo awakening & way trials. |
| **`M16`** | **`4A`** | `v2/crates/sim-story/tests/v1_migrated_cast_life_and_scripted_geopolitics.rs` | ~660 | 6 | CastLife expeditions/war deployment/3-stage courtship (`court_03` all 3 branches, player guardrail), `can_pair_marry` vetos (`RC15-4A-P1-01`/`P2-04`), scripted geopolitics (`border_clash`, `trade_partnership`, `royal_marriage` pact fallback `RC15-4A-P2-03`), 10 Y1300–1343 Di Nguyện `fallback_actor` chains, Connected Web ripples & Evergreen cycles *(read-only calls to `evergreen`; 0 file overlap with `4B`)*. |
| **`M17`** | **`4B`** | `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` | ~680 | 13 | Shipped `quest_templates.json` lint (`AC-QS-76..149`), Formula A–C budgets/item-share (`RC15-4B-P1-05`), outcomes & warscore (`RC15-4B-P1-06`), interaction/DialogueVoice register parity (`RC15-4B-P1-08`), romance structural gates, Cycles 4–12 coherence gates (`C9-Gate-1`, `C12-A` 128-lineage cap eviction & 24 compound surnames via `RC15-4B-P2-03`, `C12-C..E`). |

---

## 9. Exact Disjoint Writable File Manifest & LOC-Headroom Plan (ZERO Overlap)

Every path below is strictly disjoint across `3A`, `3B`, `4A`, `4B` AND disjoint from M1 (`sim-core`, `sim-api`, `sim-data`, `sim-state`, `sim-rules`, `sim-combat`, `save_sparse*.rs`, `save_world.rs`), M3 (`sim-session`, `edge`, `desktop`, `tools`), and M4 (`apps/web`, `assets/l10n`). Files near 780 LOC extract new logic into small sibling modules so every file remains strictly `<= 780` LOC, `0` CR bytes, `0` `#[allow]`.

### Sub-Lane `3A` Writable Files (37 files)
- `v2/crates/sim-world/src/auctions/bidding.rs`
- `v2/crates/sim-world/src/auctions/bidding_wtp.rs`
- `v2/crates/sim-world/src/auctions/clearing_deliver.rs`
- `v2/crates/sim-world/src/auctions/clearing_settle.rs`
- `v2/crates/sim-world/src/auctions/mod.rs`
- `v2/crates/sim-world/src/auctions/pool.rs` *(736 LOC — delegate visitor pool to `pool_visitors.rs`)*
- `v2/crates/sim-world/src/auctions/pool_visitors.rs` *(new, <= 180 LOC)*
- `v2/crates/sim-world/src/economy/barter.rs`
- `v2/crates/sim-world/src/economy/config_defaults.rs`
- `v2/crates/sim-world/src/economy/market_ops.rs`
- `v2/crates/sim-world/src/economy/market_ops_quote.rs`
- `v2/crates/sim-world/src/economy/mod.rs`
- `v2/crates/sim-world/src/economy/outbound.rs`
- `v2/crates/sim-world/src/economy/world_economy.rs` *(727 LOC — delegate `draw_inputs` + post-tick hooks to `world_economy_craft_inputs.rs`)*
- `v2/crates/sim-world/src/economy/world_economy_cal.rs`
- `v2/crates/sim-world/src/economy/world_economy_craft_inputs.rs` *(new, <= 350 LOC)*
- `v2/crates/sim-world/src/economy/world_economy_flows.rs` *(763 LOC — 2-line surgical edit only)*
- `v2/crates/sim-world/src/economy/world_economy_local.rs`
- `v2/crates/sim-world/src/economy/world_money_shares.rs`
- `v2/crates/sim-world/src/economy/world_money_treasury.rs`
- `v2/crates/sim-world/src/provinces/buildings.rs` *(726 LOC — remove dead `d3_group_priority`; new `tally_halls` lives in `buildings_halls.rs`)*
- `v2/crates/sim-world/src/provinces/buildings_halls.rs` *(new, <= 200 LOC)*
- `v2/crates/sim-world/src/provinces/cave_abode.rs`
- `v2/crates/sim-world/src/provinces/cave_abode_npc.rs`
- `v2/crates/sim-world/src/provinces/great_projects_ops.rs`
- `v2/crates/sim-world/src/provinces/great_projects_sim.rs`
- `v2/crates/sim-world/src/provinces/great_projects_tick.rs`
- `v2/crates/sim-world/src/provinces/map_production.rs`
- `v2/crates/sim-world/src/provinces/mod.rs`
- `v2/crates/sim-world/src/provinces/provinces_season.rs` *(753 LOC — 2-line `tally_halls(db)` call only)*
- `v2/crates/sim-world/src/provinces/provinces_season_steps.rs`
- `v2/crates/sim-world/tests/world_econ_w13.rs`
- `v2/crates/sim-world/tests/world_econ_w13_extra.rs`
- `v2/crates/sim-world/tests/world_econ_w14_extra.rs`
- `v2/crates/sim-world/tests/world_econ_w15.rs` *(new, <= 780 LOC)*
- `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` *(new, `M10`, <= 780 LOC)*
- `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` *(new, `M11`, <= 780 LOC)*

### Sub-Lane `3B` Writable Files (43 files)
- `v2/crates/sim-world/src/build_gen/alloc_profile.rs`
- `v2/crates/sim-world/src/build_gen/generator.rs`
- `v2/crates/sim-world/src/build_gen/generator_cache.rs`
- `v2/crates/sim-world/src/build_gen/mod.rs`
- `v2/crates/sim-world/src/build_gen/natal_pause.rs`
- `v2/crates/sim-world/src/demographics/admission.rs`
- `v2/crates/sim-world/src/demographics/beasts.rs`
- `v2/crates/sim-world/src/demographics/beasts_upkeep.rs`
- `v2/crates/sim-world/src/demographics/death_events.rs` *(new, <= 160 LOC)*
- `v2/crates/sim-world/src/demographics/duels.rs`
- `v2/crates/sim-world/src/demographics/mod.rs` *(708 LOC — delegate event logging to `death_events.rs`)*
- `v2/crates/sim-world/src/demographics/s2_people.rs`
- `v2/crates/sim-world/src/pruning/dead_strangers.rs`
- `v2/crates/sim-world/src/pruning/items_clutter.rs` *(750 LOC — small `pub(crate)` estate-sink helper)*
- `v2/crates/sim-world/src/rating_bg_compile/ephemeral_key.rs`
- `v2/crates/sim-world/src/rating_bg_compile/persist.rs`
- `v2/crates/sim-world/src/rating_bg_compile/service.rs` *(737 LOC — surgical edits only)*
- `v2/crates/sim-world/src/sects/economy.rs` *(771 LOC — 3-line cache priority fix only!)*
- `v2/crates/sim-world/src/sects/members.rs`
- `v2/crates/sim-world/src/sects/members_ops.rs`
- `v2/crates/sim-world/src/sects/mod.rs`
- `v2/crates/sim-world/src/sects/politics.rs` *(728 LOC — surgical edits only)*
- `v2/crates/sim-world/src/sects/politics_dials.rs`
- `v2/crates/sim-world/src/sects/politics_relations.rs`
- `v2/crates/sim-world/src/sects/politics_war_ai.rs`
- `v2/crates/sim-world/src/sects/succession.rs`
- `v2/crates/sim-world/src/sects/succession_cfg.rs`
- `v2/crates/sim-world/src/sects/succession_trial.rs`
- `v2/crates/sim-world/src/sects/wars.rs` *(753 LOC — delegate ledger recording to `wars_ledger.rs`)*
- `v2/crates/sim-world/src/sects/wars_diplomacy.rs`
- `v2/crates/sim-world/src/sects/wars_ledger.rs` *(new, <= 120 LOC)*
- `v2/crates/sim-world/src/sects/wars_resolve.rs`
- `v2/crates/sim-world/src/sects/works.rs`
- `v2/crates/sim-world/src/sects/works_eval.rs`
- `v2/crates/sim-world/src/tick_ctx.rs`
- `v2/crates/sim-world/src/ties/tie_tick.rs`
- `v2/crates/sim-world/src/ties/tie_tick_ops.rs`
- `v2/crates/sim-world/src/ties/ties_ops.rs`
- `v2/crates/sim-world/src/ties/ties_pin.rs`
- `v2/crates/sim-world/tests/world_sects_ties_w15.rs` *(new, <= 780 LOC — NEVER edit 779-LOC `world_sects_ties.rs`!)*
- `v2/crates/sim-world/tests/world_sects_ties_w15_b.rs` *(new, <= 780 LOC if overflow)*
- `v2/crates/sim-world/tests/v1_migrated_sects_compact_and_inheritance.rs` *(new, `M12`, <= 780 LOC)*
- `v2/crates/sim-world/tests/v1_migrated_build_preflight_analyzer.rs` *(new, `M13`, <= 780 LOC)*

### Sub-Lane `4A` Writable Files (37 files)
- `v2/crates/sim-story/src/cast_life/marriages.rs`
- `v2/crates/sim-story/src/cast_life/marriages_rules.rs`
- `v2/crates/sim-story/src/cast_life/natal_sync.rs`
- `v2/crates/sim-story/src/cast_life/scenario_effects.rs`
- `v2/crates/sim-story/src/cast_life/scenario_match.rs` *(755 LOC — surgical 2-line `soft_level` edit)*
- `v2/crates/sim-story/src/data_cache.rs` *(768 LOC — surgical edit, net 0 LOC growth)*
- `v2/crates/sim-story/src/events/binding.rs`
- `v2/crates/sim-story/src/events/claims.rs`
- `v2/crates/sim-story/src/events/conditions_custom.rs`
- `v2/crates/sim-story/src/events/convert.rs`
- `v2/crates/sim-story/src/events/effects_apply.rs`
- `v2/crates/sim-story/src/events/effects_artifact.rs`
- `v2/crates/sim-story/src/events/effects_budget.rs`
- `v2/crates/sim-story/src/events/effects_items.rs`
- `v2/crates/sim-story/src/events/effects_world.rs`
- `v2/crates/sim-story/src/events/engine.rs`
- `v2/crates/sim-story/src/events/engine_queue.rs`
- `v2/crates/sim-story/src/events/gates.rs`
- `v2/crates/sim-story/src/events/materialize.rs`
- `v2/crates/sim-story/src/events/mercy_perk.rs`
- `v2/crates/sim-story/src/events/pulse.rs` *(768 LOC — surgical edits only)*
- `v2/crates/sim-story/src/events/pulse_hooks.rs`
- `v2/crates/sim-story/src/events/resolver.rs` *(749 LOC — surgical 3-line guard)*
- `v2/crates/sim-story/src/events/resolver_checks.rs`
- `v2/crates/sim-story/src/events/stories.rs`
- `v2/crates/sim-story/src/lib.rs`
- `v2/crates/sim-story/src/scripted/actors.rs`
- `v2/crates/sim-story/src/scripted/extra_mutations.rs`
- `v2/crates/sim-story/src/scripted/mod.rs`
- `v2/crates/sim-story/src/scripted/mutations.rs`
- `v2/crates/sim-story/src/scripted/world_ops.rs`
- `v2/crates/sim-story/src/story_facts.rs` *(752 LOC — move `CANON_OLD_CAST` to `story_facts_cast.rs`)*
- `v2/crates/sim-story/src/story_facts_cast.rs` *(new, <= 140 LOC)*
- `v2/crates/sim-story/tests/wave15_4a_regressions.rs` *(new, <= 780 LOC)*
- `v2/crates/sim-story/tests/v1_migrated_event_graph_and_content_lint.rs` *(new, `M14`, <= 780 LOC)*
- `v2/crates/sim-story/tests/v1_migrated_special_branch_and_story_stages.rs` *(new, `M15`, <= 780 LOC)*
- `v2/crates/sim-story/tests/v1_migrated_cast_life_and_scripted_geopolitics.rs` *(new, `M16`, <= 780 LOC)*

### Sub-Lane `4B` Writable Files (46 files)
- `v2/crates/sim-story/src/agency/arcs.rs` *(733 LOC — surgical edits)*
- `v2/crates/sim-story/src/agency/arcs_store.rs` *(710 LOC — surgical edits)*
- `v2/crates/sim-story/src/agency/colocation.rs`
- `v2/crates/sim-story/src/agency/dao_lineages.rs` *(new, <= 550 LOC)*
- `v2/crates/sim-story/src/agency/dynamic_ages.rs`
- `v2/crates/sim-story/src/agency/dynamic_ages_gp.rs`
- `v2/crates/sim-story/src/agency/dynamic_ages_score.rs`
- `v2/crates/sim-story/src/agency/dynamic_ages_telemetry.rs` *(733 LOC — surgical edits)*
- `v2/crates/sim-story/src/agency/milestones.rs`
- `v2/crates/sim-story/src/agency/mod.rs` *(753 LOC — delegate travel target selection to `travel_targets.rs`)*
- `v2/crates/sim-story/src/agency/tier_sync.rs`
- `v2/crates/sim-story/src/agency/travel.rs`
- `v2/crates/sim-story/src/agency/travel_targets.rs` *(new, <= 240 LOC)*
- `v2/crates/sim-story/src/evergreen/auction.rs`
- `v2/crates/sim-story/src/evergreen/crisis.rs`
- `v2/crates/sim-story/src/evergreen/mod.rs`
- `v2/crates/sim-story/src/evergreen/select.rs`
- `v2/crates/sim-story/src/evergreen/state.rs`
- `v2/crates/sim-story/src/evergreen/tournament.rs`
- `v2/crates/sim-story/src/interaction/dialogue_voice.rs`
- `v2/crates/sim-story/src/interaction/mod.rs`
- `v2/crates/sim-story/src/interaction/season_tick.rs`
- `v2/crates/sim-story/src/interaction/service.rs`
- `v2/crates/sim-story/src/interaction/verb_effects.rs`
- `v2/crates/sim-story/src/interaction/verb_effects_ext.rs`
- `v2/crates/sim-story/src/interaction/verb_favour.rs` *(new, <= 220 LOC)*
- `v2/crates/sim-story/src/interaction/verb_loans.rs`
- `v2/crates/sim-story/src/interaction/verb_lore.rs`
- `v2/crates/sim-story/src/interaction/verb_prevalidate.rs`
- `v2/crates/sim-story/src/interaction/verbs.rs`
- `v2/crates/sim-story/src/quests/board.rs`
- `v2/crates/sim-story/src/quests/generator.rs`
- `v2/crates/sim-story/src/quests/generator_helpers.rs`
- `v2/crates/sim-story/src/quests/mod.rs`
- `v2/crates/sim-story/src/quests/rewards.rs`
- `v2/crates/sim-story/src/quests/service.rs` *(600 LOC — delegate outcomes/warscore to `service_outcomes.rs`)*
- `v2/crates/sim-story/src/quests/service_deadlines.rs`
- `v2/crates/sim-story/src/quests/service_offers.rs`
- `v2/crates/sim-story/src/quests/service_outcomes.rs` *(new, <= 280 LOC)*
- `v2/crates/sim-story/src/quests/stage_events.rs`
- `v2/crates/sim-story/src/quests/stages.rs`
- `v2/crates/sim-story/src/succession/abode.rs`
- `v2/crates/sim-story/src/succession/estate.rs`
- `v2/crates/sim-story/tests/wave15_4b_quests_inter.rs` *(new, <= 780 LOC)*
- `v2/crates/sim-story/tests/wave15_4b_agency_ev_succ.rs` *(new, <= 780 LOC)*
- `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` *(new, `M17`, <= 780 LOC)*

---

## 10. Complete 100% Raw-ID Accounting Ledger (All 186 Findings Across 9 Reports)

| # | Raw Finding ID | Source Report | Raw Sev | Disposition | Consolidated RC / Partner / Rejection |
|---:|---|---|---|---|---|
| 1 | `R8-N07-01` | `R8_N07.md` | P0 | MERGED | `RC15-3A-P0-01` |
| 2 | `R8-N07-02` | `R8_N07.md` | P0 | MERGED | `RC15-3A-P0-02` |
| 3 | `R8-N07-03` | `R8_N07.md` | P0 | MERGED | `RC15-3A-P0-03` |
| 4 | `R8-N07-04` | `R8_N07.md` | P1 | MERGED | `RC15-3A-P1-01` |
| 5 | `R8-N07-05` | `R8_N07.md` | P1 | MERGED | `RC15-3A-P1-02` |
| 6 | `R8-N07-06` | `R8_N07.md` | P1 | MERGED | `RC15-3A-P1-03` |
| 7 | `R8-N07-07` | `R8_N07.md` | P1 | MERGED | `RC15-3A-P1-04` |
| 8 | `R8-N07-08` | `R8_N07.md` | P1 | MERGED | `RC15-3A-P1-05` |
| 9 | `R8-N07-09` | `R8_N07.md` | P1 | MERGED | `RC15-3A-P1-06` |
| 10 | `R8-N07-10` | `R8_N07.md` | P1 | MERGED | `RC15-3A-P1-07` |
| 11 | `R8-N07-11` | `R8_N07.md` | P2 | MERGED | `RC15-3A-P2-01` |
| 12 | `R8-N07-12` | `R8_N07.md` | P2 | MERGED | `RC15-3A-P2-02` |
| 13 | `R8-N07-13` | `R8_N07.md` | P2 | MERGED | `RC15-3A-P2-03` |
| 14 | `R8-N07-14` | `R8_N07.md` | P2 | MERGED | `RC15-3A-P2-04` |
| 15 | `R8-N07-15` | `R8_N07.md` | P2 | MERGED | `RC15-3A-P2-05` |
| 16 | `R8-N07-16` | `R8_N07.md` | P2 | MERGED | `RC15-3A-P2-06` |
| 17 | `R8-N07-17` | `R8_N07.md` | P3 | MERGED | `RC15-3A-P3-01` |
| 18 | `R8-N07-18` | `R8_N07.md` | P3 | MERGED | `RC15-3A-P3-02` |
| 19 | `R8-N07-19` | `R8_N07.md` | P3 | MERGED | `RC15-3A-P1-03` *(test mask for `P1-03` & `P1-01`)* |
| 20 | `R8-H07-P1-01` | `R8_H07.md` | P1 | MERGED | `RC15-3A-P1-04` |
| 21 | `R8-H07-P1-02` | `R8_H07.md` | P1 | MERGED | `RC15-3A-P1-06` |
| 22 | `R8-H07-P1-03` | `R8_H07.md` | P1 | MERGED | `RC15-3A-P1-01` |
| 23 | `R8-H07-P2-01` | `R8_H07.md` | P2 | MERGED | `RC15-3A-P1-04` |
| 24 | `R8-H07-P2-02` | `R8_H07.md` | P2 | MERGED | `RC15-3A-P2-07` |
| 25 | `R8-H07-P2-03` | `R8_H07.md` | P2 | MERGED | `RC15-3A-P2-08` |
| 26 | `R8-H07-P2-04` | `R8_H07.md` | P2 | MERGED | `RC15-3A-P2-05` |
| 27 | `R8-H07-P2-05` | `R8_H07.md` | P2 | MERGED | `RC15-3A-P0-02` |
| 28 | `R8-H07-P2-06` | `R8_H07.md` | P2 | MERGED | `RC15-3A-P2-09` |
| 29 | `R8-H07-P3-01` | `R8_H07.md` | P3 | MERGED | `RC15-3A-P3-03` |
| 30 | `R8-H07-P3-02` | `R8_H07.md` | P3 | MERGED | `RC15-3A-P3-04` |
| 31 | `R8-H07-P3-03` | `R8_H07.md` | P3 | MERGED | `RC15-3A-P1-07` |
| 32 | `R8-H07-P3-04` | `R8_H07.md` | P3 | MERGED | `RC15-3A-P3-05` |
| 33 | `R8-N08-P0-1` | `R8_N08.md` | P0 | MERGED | `RC15-3B-P0-01` |
| 34 | `R8-N08-P1-1` | `R8_N08.md` | P1 | MERGED | `RC15-3B-P1-01` |
| 35 | `R8-N08-P1-2` | `R8_N08.md` | P1 | MERGED | `RC15-3B-P1-02` |
| 36 | `R8-N08-P1-3` | `R8_N08.md` | P1 | MERGED | `RC15-3B-P1-03` |
| 37 | `R8-N08-P1-4` | `R8_N08.md` | P1 | MERGED | `RC15-3B-P1-04` |
| 38 | `R8-N08-P1-5` | `R8_N08.md` | P1 | MERGED | `RC15-3B-P1-05` |
| 39 | `R8-N08-P2-1` | `R8_N08.md` | P2 | MERGED | `RC15-3B-P2-01` |
| 40 | `R8-N08-P2-2` | `R8_N08.md` | P2 | MERGED | `RC15-3B-P2-02` |
| 41 | `R8-N08-P2-3` | `R8_N08.md` | P2 | MERGED | `RC15-3B-P2-03` |
| 42 | `R8-N08-P2-4` | `R8_N08.md` | P2 | MERGED | `RC15-3B-P2-04` |
| 43 | `R8-N08-P2-5` | `R8_N08.md` | P2 | MERGED | `RC15-3B-P2-05` |
| 44 | `R8-N08-P2-6` | `R8_N08.md` | P2 | MERGED | `RC15-3B-P2-06` |
| 45 | `R8-N08-P2-7` | `R8_N08.md` | P2 | MERGED | `RC15-3B-P2-07` |
| 46 | `R8-N08-P2-8` | `R8_N08.md` | P2 | MERGED | `RC15-3B-P2-08` |
| 47 | `R8-N08-P2-9` | `R8_N08.md` | P2 | MERGED | `RC15-3B-P2-09` |
| 48 | `R8-N08-P3-1` | `R8_N08.md` | P3 | MERGED | `RC15-3B-P2-11` |
| 49 | `R8-N08-P3-2` | `R8_N08.md` | P3 | MERGED | `RC15-3B-P3-02` |
| 50 | `R8-N08-P3-3` | `R8_N08.md` | P3 | MERGED | `RC15-3B-P3-03` |
| 51 | `R8-N08-P3-4` | `R8_N08.md` | P3 | MERGED | `RC15-3B-P3-04` |
| 52 | `R8-H08-P1-01` | `R8_H08.md` | P1 | MERGED | `RC15-3B-P1-06` |
| 53 | `R8-H08-P1-02` | `R8_H08.md` | P1 | MERGED | `RC15-3B-P1-03` |
| 54 | `R8-H08-P1-03` | `R8_H08.md` | P1 | MERGED | `RC15-3B-P1-02` |
| 55 | `R8-H08-P1-04` | `R8_H08.md` | P1 | MERGED | `RC15-3B-P1-07` |
| 56 | `R8-H08-P1-05` | `R8_H08.md` | P1 | MERGED | `RC15-3B-P1-08` |
| 57 | `R8-H08-P1-06` | `R8_H08.md` | P1 | MERGED | `RC15-3B-P3-01` *(downgraded P1 -> P3)* |
| 58 | `R8-H08-P2-01` | `R8_H08.md` | P2 | MERGED | `RC15-3B-P1-01` |
| 59 | `R8-H08-P2-02` | `R8_H08.md` | P2 | MERGED | `RC15-3B-P2-07` |
| 60 | `R8-H08-P2-03` | `R8_H08.md` | P2 | MERGED | `RC15-3B-P2-10` |
| 61 | `R8-H08-P2-04` | `R8_H08.md` | P2 | MERGED | `RC15-3B-P2-05` |
| 62 | `R8-H08-P2-05` | `R8_H08.md` | P2 | MERGED | `RC15-3B-P2-11` |
| 63 | `R8-H08-P2-06` | `R8_H08.md` | P2 | MERGED | `RC15-3B-P2-12` |
| 64 | `R8-H08-P2-07` | `R8_H08.md` | P2 | MERGED | `RC15-3B-P3-04` |
| 65 | `R8-H08-P2-08` | `R8_H08.md` | P2 | MERGED | `RC15-3B-P2-13` |
| 66 | `R8-H08-P2-09` | `R8_H08.md` | P2 | MERGED | `RC15-3B-P2-09` |
| 67 | `R8-H08-P2-10` | `R8_H08.md` | P2 | MERGED | `RC15-3B-P2-14` |
| 68 | `R8-H08-P2-11` | `R8_H08.md` | P2 | MERGED | `RC15-3B-P2-15` |
| 69 | `R8-H08-P3-01` | `R8_H08.md` | P3 | REJECTED_FP | Exact v1 RNG parity (`sect_economy.gd:687`) |
| 70 | `R8-H08-P3-02` | `R8_H08.md` | P3 | MERGED | `RC15-3B-P3-05` |
| 71 | `R8-H08-P3-03` | `R8_H08.md` | P3 | MERGED | `RC15-3B-P3-04` |
| 72 | `R8-H08-P3-04` | `R8_H08.md` | P3 | MERGED | `RC15-3B-P3-06` |
| 73 | `R8-H08-P3-05` | `R8_H08.md` | P3 | MERGED | `RC15-3B-P3-07` |
| 74 | `R8-H08-P3-06` | `R8_H08.md` | P3 | REJECTED_FP | Exact v1 oracle parity (`world_ticker_pruning.gd:1412`) |
| 75 | `R8-H08-P3-07` | `R8_H08.md` | P3 | MERGED | `RC15-3B-P3-03` |
| 76 | `R8-H08-P3-08` | `R8_H08.md` | P3 | MERGED | `RC15-3B-P3-08` |
| 77 | `R8-H08-P3-09` | `R8_H08.md` | P3 | MERGED | `RC15-3B-P3-09` *(free-breeding sub-item in `RC15-3B-P1-02`)* |
| 78 | `R8-H08-P3-10` | `R8_H08.md` | P3 | MERGED | `RC15-3B-P3-09` |
| 79 | `R8-N09-P1-01` | `R8_N09.md` | P1 | MERGED | `RC15-4A-P1-01` |
| 80 | `R8-N09-P1-02` | `R8_N09.md` | P1 | MERGED | `RC15-4A-P1-02` |
| 81 | `R8-N09-P1-03` | `R8_N09.md` | P1 | MERGED | `RC15-4A-P1-03` |
| 82 | `R8-N09-P1-04` | `R8_N09.md` | P1 | MERGED | `RC15-4A-P1-04` |
| 83 | `R8-N09-P1-05` | `R8_N09.md` | P1 | MERGED | `RC15-4A-P1-05` |
| 84 | `R8-N09-P1-06` | `R8_N09.md` | P1 | MERGED | `RC15-4A-P1-06` |
| 85 | `R8-N09-P1-07` | `R8_N09.md` | P1 | MERGED | `RC15-4A-P1-07` |
| 86 | `R8-N09-P1-08` | `R8_N09.md` | P1 | MERGED | `RC15-4A-P1-08` |
| 87 | `R8-N09-P1-09` | `R8_N09.md` | P1 | MERGED | `RC15-4A-P1-09` |
| 88 | `R8-N09-P1-10` | `R8_N09.md` | P1 | MERGED | `RC15-4A-P1-10` |
| 89 | `R8-N09-P2-01` | `R8_N09.md` | P2 | MERGED | `RC15-4A-P2-01` |
| 90 | `R8-N09-P2-02` | `R8_N09.md` | P2 | MERGED | `RC15-4A-P2-02` |
| 91 | `R8-N09-P2-03` | `R8_N09.md` | P2 | MERGED | `RC15-4A-P2-03` |
| 92 | `R8-N09-P2-04` | `R8_N09.md` | P2 | MERGED | `RC15-4A-P2-04` |
| 93 | `R8-N09-P2-05` | `R8_N09.md` | P2 | MERGED | `RC15-4A-P2-05` |
| 94 | `R8-N09-P2-06` | `R8_N09.md` | P2 | MERGED | `RC15-4A-P2-06` |
| 95 | `R8-N09-P2-07` | `R8_N09.md` | P2 | MERGED | `RC15-4A-P2-07` |
| 96 | `R8-N09-P3-01` | `R8_N09.md` | P3 | MERGED | `RC15-4A-P3-01` |
| 97 | `R8-N09-P3-02` | `R8_N09.md` | P3 | MERGED | `RC15-4A-P3-02` |
| 98 | `R8-N09-P3-03` | `R8_N09.md` | P3 | MERGED | `RC15-4A-P3-03` |
| 99 | `R8-H09-P1-1` | `R8_H09.md` | P1 | MERGED | `RC15-4A-P1-04` |
| 100 | `R8-H09-P1-2` | `R8_H09.md` | P1 | MERGED | `RC15-4A-P1-02` |
| 101 | `R8-H09-P1-3` | `R8_H09.md` | P1 | MERGED | `RC15-4A-P1-01` |
| 102 | `R8-H09-P1-4` | `R8_H09.md` | P1 | MERGED | `RC15-4A-P1-03` |
| 103 | `R8-H09-P1-5` | `R8_H09.md` | P1 | MERGED | `RC15-4A-P1-06` |
| 104 | `R8-H09-P1-6` | `R8_H09.md` | P1 | MERGED | `RC15-4A-P1-05` |
| 105 | `R8-H09-P2-1` | `R8_H09.md` | P2 | MERGED | `RC15-4A-P2-03` |
| 106 | `R8-H09-P2-2` | `R8_H09.md` | P2 | MERGED | `RC15-4A-P1-02` |
| 107 | `R8-H09-P2-3` | `R8_H09.md` | P2 | MERGED | `RC15-4A-P1-09` |
| 108 | `R8-H09-P2-4` | `R8_H09.md` | P2 | MERGED | `RC15-4A-P1-08` |
| 109 | `R8-H09-P2-5` | `R8_H09.md` | P2 | MERGED | `RC15-4A-P2-08` |
| 110 | `R8-H09-P2-6` | `R8_H09.md` | P2 | MERGED | `RC15-4A-P2-09` |
| 111 | `R8-H09-P2-7` | `R8_H09.md` | P2 | MERGED | `RC15-4A-P2-06` |
| 112 | `R8-H09-P2-8` | `R8_H09.md` | P2 | MERGED | `RC15-4A-P2-10` |
| 113 | `R8-H09-P3-1` | `R8_H09.md` | P3 | MERGED | `RC15-4A-P3-04` |
| 114 | `R8-H09-P3-2` | `R8_H09.md` | P3 | MERGED | `RC15-4A-P2-05` |
| 115 | `R8-H09-P3-3` | `R8_H09.md` | P3 | MERGED | `RC15-4A-P3-05` |
| 116 | `R8-H09-P3-4` | `R8_H09.md` | P3 | MERGED | `RC15-4A-P3-06` |
| 117 | `R8-H09-P3-5` | `R8_H09.md` | P3 | MERGED | `RC15-4A-P3-07` |
| 118 | `R8-H09-P3-6` | `R8_H09.md` | P3 | MERGED | `RC15-4A-P1-06` |
| 119 | `R8-N10-P0-1` | `R8_N10.md` | P0 | MERGED | `RC15-4B-P0-01` |
| 120 | `R8-N10-P0-2` | `R8_N10.md` | P0 | MERGED | `RC15-4B-P0-02` |
| 121 | `R8-N10-P1-1` | `R8_N10.md` | P1 | MERGED | `RC15-4B-P1-01` |
| 122 | `R8-N10-P1-2` | `R8_N10.md` | P1 | MERGED | `RC15-4B-P1-02` |
| 123 | `R8-N10-P1-3` | `R8_N10.md` | P1 | MERGED | `RC15-4B-P1-03` |
| 124 | `R8-N10-P1-4` | `R8_N10.md` | P1 | MERGED | `RC15-4B-P1-04` |
| 125 | `R8-N10-P1-5` | `R8_N10.md` | P1 | MERGED | `RC15-4B-P1-06` |
| 126 | `R8-N10-P1-6` | `R8_N10.md` | P1 | MERGED | `RC15-4B-P1-08` |
| 127 | `R8-N10-P1-7` | `R8_N10.md` | P1 | MERGED | `RC15-4B-P1-09` |
| 128 | `R8-N10-P1-8` | `R8_N10.md` | P1 | MERGED | `RC15-4B-P1-10` |
| 129 | `R8-N10-P1-9` | `R8_N10.md` | P1 | MERGED | `RC15-4B-P1-11` |
| 130 | `R8-N10-P1-10` | `R8_N10.md` | P1 | MERGED | `RC15-4B-P1-12` |
| 131 | `R8-N10-P2-1` | `R8_N10.md` | P2 | MERGED | `RC15-4B-P0-02` |
| 132 | `R8-N10-P2-2` | `R8_N10.md` | P2 | MERGED | `RC15-4B-P2-04` |
| 133 | `R8-N10-P2-3` | `R8_N10.md` | P2 | MERGED | `RC15-4B-P2-05` |
| 134 | `R8-N10-P2-4` | `R8_N10.md` | P2 | MERGED | `RC15-4B-P2-06` |
| 135 | `R8-N10-P2-5` | `R8_N10.md` | P2 | MERGED | `RC15-4B-P2-07` |
| 136 | `R8-N10-P2-6` | `R8_N10.md` | P2 | MERGED | `RC15-4B-P2-08` |
| 137 | `R8-N10-P2-7` | `R8_N10.md` | P2 | MERGED | `RC15-4B-P2-01` |
| 138 | `R8-N10-P2-8` | `R8_N10.md` | P2 | MERGED | `RC15-4B-P2-09` |
| 139 | `R8-N10-P2-9` | `R8_N10.md` | P2 | MERGED | `RC15-4B-P2-10` |
| 140 | `R8-N10-P2-10` | `R8_N10.md` | P2 | MERGED | `RC15-4B-P2-11` |
| 141 | `R8-N10-P2-11` | `R8_N10.md` | P2 | MERGED | `RC15-4B-P2-12` |
| 142 | `R8-N10-P3-1` | `R8_N10.md` | P3 | MERGED | `RC15-4B-P3-01` |
| 143 | `R8-N10-P3-2` | `R8_N10.md` | P3 | MERGED | `RC15-4B-P3-02` |
| 144 | `R8-N10-P3-3` | `R8_N10.md` | P3 | MERGED | `RC15-4B-P3-03` |
| 145 | `R8-H10-01` | `R8_H10.md` | P1 | MERGED | `RC15-4B-P1-06` |
| 146 | `R8-H10-02` | `R8_H10.md` | P1 | MERGED | `RC15-4B-P1-06` |
| 147 | `R8-H10-03` | `R8_H10.md` | P1 | MERGED | `RC15-4B-P0-02` |
| 148 | `R8-H10-04` | `R8_H10.md` | P1 | MERGED | `RC15-4B-P1-07` |
| 149 | `R8-H10-05` | `R8_H10.md` | P1 | MERGED | `RC15-4B-P1-13` |
| 150 | `R8-H10-06` | `R8_H10.md` | P1 | MERGED | `RC15-4B-P1-14` |
| 151 | `R8-H10-07` | `R8_H10.md` | P1 | MERGED | `RC15-4B-P2-01` |
| 152 | `R8-H10-08` | `R8_H10.md` | P2 | MERGED | `RC15-4B-P0-02` |
| 153 | `R8-H10-09` | `R8_H10.md` | P2 | MERGED | `RC15-4B-P2-13` |
| 154 | `R8-H10-10` | `R8_H10.md` | P2 | MERGED | `RC15-4B-P2-14` |
| 155 | `R8-H10-11` | `R8_H10.md` | P2 | MERGED | `RC15-4B-P2-15` |
| 156 | `R8-H10-12` | `R8_H10.md` | P2 | MERGED | `RC15-4B-P2-16` |
| 157 | `R8-H10-13` | `R8_H10.md` | P2 | MERGED | `RC15-4B-P2-10` |
| 158 | `R8-H10-14` | `R8_H10.md` | P2 | MERGED | `RC15-4B-P1-03` |
| 159 | `R8-H10-15` | `R8_H10.md` | P2 | REJECTED_FP | Exact v1 oracle parity (`npc_traits.gd:1708`) |
| 160 | `R8-H10-16` | `R8_H10.md` | P2 | MERGED | `RC15-4B-P2-17` |
| 161 | `R8-H10-17` | `R8_H10.md` | P2 | MERGED | `RC15-4B-P2-18` |
| 162 | `R8-H10-18` | `R8_H10.md` | P2 | MERGED | `RC15-4B-P1-11` |
| 163 | `R8-H10-19` | `R8_H10.md` | P2 | MERGED | `RC15-4B-P2-19` |
| 164 | `R8-H10-20` | `R8_H10.md` | P3 | MERGED | `RC15-4B-P3-04` |
| 165 | `R8-H10-21` | `R8_H10.md` | P3 | MERGED | `RC15-4B-P3-01` |
| 166 | `R8-H10-22` | `R8_H10.md` | P3 | MERGED | `RC15-4B-P3-05` |
| 167 | `R8-H10-23` | `R8_H10.md` | P3 | MERGED | `RC15-4B-P3-06` |
| 168 | `R8-H10-24` | `R8_H10.md` | P3 | MERGED | `RC15-4B-P3-07` |
| 169 | `R8-H10-25` | `R8_H10.md` | P3 | MERGED | `RC15-4B-P2-08` |
| 170 | `R8-H10-26` | `R8_H10.md` | P3 | MERGED | `RC15-4B-P3-08` |
| 171 | `R8-H10-27` | `R8_H10.md` | P3 | REJECTED_FP | `enqueue_tie_op` writes both `op`+`kind`; 0 families set `requires_tie_or_hostility: true` |
| 172 | `R8-H10-28` | `R8_H10.md` | P3 | MERGED | `RC15-4B-P3-09` |
| 173 | `R8-H10-29` | `R8_H10.md` | P3 | MERGED | `RC15-4B-P3-10` |
| 174 | `R8-C03-P1-1` | `R8_C03.md` | P1 | ROUTED_PARTNER | M3 (`5B`, ACK #297) |
| 175 | `R8-C03-P1-2` | `R8_C03.md` | P1 | MERGED | `RC15-4B-P0-01` |
| 176 | `R8-C03-P1-3` | `R8_C03.md` | P1 | ROUTED_PARTNER | M3 (`5B`, ACK #297) |
| 177 | `R8-C03-P1-4` | `R8_C03.md` | P1 | MERGED | `RC15-4B-P1-01` |
| 178 | `R8-C03-P1-5` | `R8_C03.md` | P1 | MERGED | `RC15-4B-P1-05` |
| 179 | `R8-C03-P2-1` | `R8_C03.md` | P2 | MERGED | `RC15-4B-P1-04` |
| 180 | `R8-C03-P2-2` | `R8_C03.md` | P2 | ROUTED_PARTNER | M3 (`5A`/`5B`, ACK #297) |
| 181 | `R8-C03-P2-3` | `R8_C03.md` | P2 | MERGED | `RC15-4B-P2-02` *(paired with `3B` `RC15-3B-P2-05`)* |
| 182 | `R8-C03-P2-4` | `R8_C03.md` | P2 | MERGED | `RC15-4B-P2-03` |
| 183 | `R8-C03-P3-1` | `R8_C03.md` | P3 | ROUTED_PARTNER | M3 (`5A`/`5B`, ACK #297; `quests/service.rs:448` fixed under `RC15-4B-P1-05`) |
| 184 | `R8-C03-P3-2` | `R8_C03.md` | P3 | ROUTED_PARTNER | M3 (`5B`, ACK #297) |
| 185 | `R8-C03-P3-3` | `R8_C03.md` | P3 | ROUTED_PARTNER | M1 (`1B`, ACK #296) |
| 186 | `R8-C03-P3-4` | `R8_C03.md` | P3 | ROUTED_PARTNER | M3 (`5B`, ACK #297) |
