# Wave 15 Master Execution Plan — Round 8 Deep-Audit Consolidation & v1 Historical Test Migration

- **Compiled By:** `r8c-m1-found-rules` (Mega-Domain 1 Consolidator & Wave 15 Master Plan Compiler)
- **Inputs Synthesized:**
  - `production/qa/swarm-audit-r8/consolidated/M1_found_rules_combat.md` (`684` lines, `97,714` bytes, `CR=0`) — `@r8c-m1-found-rules`
  - `production/qa/swarm-audit-r8/consolidated/M2_world_story.md` (`1,760` lines, `247,601` bytes, `CR=0`) — `@r8c-m2-world-story`
  - `production/qa/swarm-audit-r8/consolidated/M3_session_edge_desktop.md` (`1,253` lines, `204,435` bytes, `CR=0`) — `@r8c-m3-sess-edge`
  - `production/qa/swarm-audit-r8/consolidated/M4_render_audio_ui.md` (`1,269` lines, `212,770` bytes, `CR=0`) — `@r8c-m4-render-ui`
  - `production/qa/swarm-audit-r8/R8_T01_v1_test_gap.md` (`482` v1 GdUnit4 suites audited -> `172` `MIGRATE_HIGH_VALUE` suites -> `21` disjoint Rust files `M01–M21`)
  - All **`44` raw Round 8 audit reports** (`R8_N01..N20`, `R8_H01..H20`, `R8_C01..C04` = `758` raw findings on disk)
- **Global File-Disjointness Proof (Python-Verified):** **`0` shared writable files across all `136` sub-lane pairs (`17` sub-lanes, `1,488` expanded paths = `649` hand-written + `839` regenerated TS/binding/dist files), `0` write-locked/excluded violations, `21/21` `M01–M21` v1 test migration files uniquely assigned, `0` existing files over LOC caps.**
- **Read-Only Audit Guarantee:** Zero code, test, or data files were edited and zero `cargo`/`pnpm`/`npm` commands were run during consolidation.

---

## 1. Executive Dashboard & Exact Global Conservation Ledger

### 1.1 Grand Totals Across All 17 Wave 15 Sub-Lanes

| Metric | Verified Total | Exact Composition / Identity |
|---|---:|---|
| **Raw Round 8 Reports Audited** | **44** (+ `R8_T01`) | `12` M1 primary + `8` M2 primary + `8` M3 primary + `13` M4 primary + `3` cross-cutting (`R8_C02`, `R8_C03`, `R8_C04`) |
| **Raw Findings on Disk** | **758** | `11` raw P0 · `173` raw P1 · `303` raw P2 · `271` raw P3 |
| **Global Conservation Identity** | **EXACT (`758 == 758`)** | **`419` Verified RCs + `322` Duplicates Merged + `17` Rejected FPs / Exclusions / Not-In-Lane** |
| **Verified Canonical RCs** | **419** | **`10` P0 · `117` P1 · `177` P2 · `115` P3** (`10 + 117 + 177 + 115 = 419`) |
| **Mandatory P0 + P1 Regression Tests** | **127** | Every P0 (`10`) and P1 (`117`) RC carries an explicit named regression test spec in `M1..M4` |
| **Provenance Split (`419` RCs)** | **63.2% Reg-Linked / 36.8% Pre** | `228` pure `[REGRESSION]` + `37` `[MIXED REG/PRE]` (= **`265`**, `63.2%`) · `154` pure `[PRE-EXISTING]` (`36.8%`) |
| **v1 Test Migration Blueprint (`R8_T01`)** | **21 Files (`M01–M21`)** | `172` high-value v1 GdUnit4 suites -> `21` disjoint Rust integration files (`~12,920` est. LOC; max `~680 <= 780` LOC) |
| **Locked Cross-Lane Contracts** | **34 Total** | `24` cross-crate/cross-layer `IC-W15-*` contracts + `10` intra-domain contracts (100% producer/consumer closed on board `#292–#303`) |
| **Global File-Disjointness Proof** | **0 Overlaps / 136 Pairs** | `1,488` expanded paths (`649` hand-written + `839` generated `1A` bindings); `sum == union == 1,488`; `0` locked/excluded files |

### 1.2 Per-Meta-Lane Accounting & Exact 1-Owner Cross-Cutting Partition

| Meta-Lane | Report | Primary Reports (Raw) | Cross-Cutting Slice (1-Owner) | Total Owned Raw | Verified RCs (P0/P1/P2/P3) | Dups Merged | Rejected FPs / Excl | Identity Check |
|---|---|---:|---:|---:|---:|---:|---:|---|
| **M1 (`1A–2B`)** | `M1_found_rules_combat.md` | 12 (`111`) | `+2` (`C03-P3-3`, `C04-14`) | **113** | **57** (`0/14/23/20`) | 51 | 5 | `113 == 57+51+5` PASS |
| **M2 (`3A–4B`)** | `M2_world_story.md` | 8 (`173`) | `+6` (`R8_C03` 6/13) | **179** | **129** (`6/39/53/31`) | 46 | 4 | `179 == 129+46+4` PASS |
| **M3 (`5A–6`)** | `M3_session_edge_desktop.md` | 8 (`182`) | `+44` (`C02` 33, `C03` 6, `C04` 5) | **226** | **176** (`3/33/83/57`) | 44 | 6 | `226 == 176+44+6` PASS |
| **M4 (`7A–8C`)** | `M4_render_audio_ui.md` | 13 (`232`) | `+8` (`R8_C04` 8/14) | **240** | **57** (`1/31/18/7`) | 181 | 2 | `240 == 57+181+2` PASS |
| **TOTAL** | **All 4 Consolidated Docs** | **41 (`698`)** | **3 (`60`, 0 double-counts)** | **758** | **419 (`10/117/177/115`)** | **322** | **17** | **`758 == 419+322+17` PASS** |

**Cross-Cutting 1-Owner Lock Verification (`60` Findings, Board `#292–#299`):**
- **`R8_C02.md` (`33` findings):** `33` owned by M3 (`5A/5B/5C`); M1 supplies lower-crate API/rule producers (`IC-W15-M1-C02A/B/C`).
- **`R8_C03.md` (`13` findings):** `6` M2 (`3B/4B`: `P1-2, P1-4, P1-5, P2-1, P2-3, P2-4`) + `6` M3 (`5A/5B`: `P1-1, P1-3, P2-2, P3-1, P3-2, P3-4`) + `1` M1 (`1B`: `P3-3`).
- **`R8_C04.md` (`14` findings):** `8` M4 (`8A/8B/8C`: `C04-01, 03, 04, 06, 07, 08, 11, 13`) + `5` M3 (`6`: `C04-02, 05, 09, 10, 12`) + `1` M1 (`1A`: `C04-14`).

### 1.3 Complete 17-Sub-Lane Wave 15 Execution Matrix

| Sub-Lane | Stage | Crate / Surface Scope | P0 | P1 | P2 | P3 | Total RCs | Provenance (`REG / MIX / PRE`) | v1 Test Clusters (`R8_T01`) | Writable Files (Hand / Total) | Recommended Tier |
|---|---|---|---:|---:|---:|---:|---:|---|---|---:|---|
| **`1A`** | `S0` | `sim-core`, `sim-api`, `sim-data`, `@ttd/bridge-types` | 0 | 2 | 6 | 7 | **15** | `7 / 0 / 8` | `M01`, `M02`, `M03` (`21` suites) | `33 / 872` | Tier 0 (`neon-high`) |
| **`1B`** | `S0` | `sim-state`, `save_sparse*.rs`, `save_world.rs`, `adversarial_fuzz.rs` | 0 | 4 | 5 | 3 | **12** | `7 / 0 / 5` | `M21` (`4` suites) | `19 / 19` | Tier 0 (`neon-high`) |
| **`2A`** | `S1a` | `sim-rules` (Linh Căn, StatSheet, Cultivation, Dao, Crafting, Prose) | 0 | 3 | 8 | 9 | **20** | `15 / 0 / 5` | `M04`, `M05`, `M06`, `M07` (`35` suites) | `31 / 31` | Tier 0 (`neon-high`) |
| **`2B`** | `S1a` | `sim-combat` (Engine, Effects, Defence, Ranking, Tribulation, Compiler) | 0 | 5 | 4 | 1 | **10** | `1 / 0 / 9` | `M08`, `M09` (`11` suites) | `29 / 29` | Tier 0 (`neon-high`) |
| **`3A`** | `S1b` | `sim-world` Economy, Auctions & Provinces | **3** | 7 | 9 | 5 | **24** | `16 / 1 / 7` | `M10`, `M11` (`24` suites) | `37 / 37` | Tier 0 (`neon-high`) |
| **`3B`** | `S1b` | `sim-world` Sects, Ties, Demographics, Pruning, BuildGen, RatingBg | **1** | 8 | 15 | 9 | **33** | `21 / 5 / 7` | `M12`, `M13` (`9` suites) | `43 / 43` | Tier 0 (`neon-high`) |
| **`4A`** | `S1b` | `sim-story` Events, Scripted, CastLife, DataCache, StoryFacts | 0 | 10 | 10 | 7 | **27** | `21 / 2 / 4` | `M14`, `M15`, `M16` (`19` suites) | `37 / 37` | Tier 1 (`helium-high`) |
| **`4B`** | `S1b` | `sim-story` Quests, Interaction, Agency, Evergreen, Succession | **2** | 14 | 19 | 10 | **45** | `18 / 0 / 27` | `M17` (`13` suites) | `46 / 46` | Tier 0 (`neon-high`) |
| **`5A`** | `S2a` | `sim-session` Actions & Host (`actions/**`, `host*.rs`) | **2** | 13 | 39 | 15 | **69** | `36 / 0 / 33` | `M20` (`14` suites) | `73 / 73` | Tier 0 (`neon-high`) |
| **`5B`** | `S2a` | `sim-session` Worldgen, Ticker, Lifecycle, God Mode, Soak, `save.rs` | **1** | 8 | 15 | 16 | **40** | `15 / 0 / 25` | `M19` (`9` suites) | `49 / 49` | Tier 0 (`neon-high`) |
| **`5C`** | `S2a` | `sim-session` Views & Fight Compile (`views/**`, `host_{dispatch,views}.rs`) | 0 | 10 | 15 | 12 | **37** | `23 / 0 / 14` | `M18` (`13` suites) | `51 / 51` | Tier 1 (`helium-high`) |
| **`6`** | `S2a` | `v2/edge/**`, `v2/apps/desktop/**`, non-locked `v2/tools/**` | 0 | 2 | 14 | 14 | **30** | `27 / 0 / 3` | — | `22 / 22` | Tier 1 (`helium-high`) |
| **`7A`** | `S2b` | Web `WebGLHost`, `render/map/**`, Map HUD & `MapContextMenu` | 0 | 2 | 3 | 3 | **8** | `6 / 2 / 0` | — | `14 / 14` | Tier 1 (`helium-high`) |
| **`7B`** | `S2b` | Web Fight VFX, Dao Do Render, Non-Combat FX, `audio/**` | **1** | 3 | 5 | 1 | **10** | `2 / 7 / 1` | — | `30 / 30` | Tier 0 (`neon-high`) |
| **`8A`** | `S2b` | Web Shell, Client, Theme, `{en,vi}.po`, HUD, Overlays, Settings, Tooltip | 0 | 11 | 6 | 1 | **18** | `8 / 8 / 2` | — | `50 / 50` | Tier 1 (`helium-high`) |
| **`8B`** | `S2b` | 9 Core Cultivation/Combat/Craft Windows | 0 | 8 | 2 | 1 | **11** | `2 / 6 / 3` | — | `38 / 38` | Tier 1 (`helium-high`) |
| **`8C`** | `S2b` | 15 World/Economy/Politics Windows + 3-Browser Smoke Runner | 0 | 7 | 2 | 1 | **10** | `3 / 6 / 1` | — | `47 / 47` | Tier 1 (`helium-high`) |
| **TOTAL** | **`S0->S3`** | **All 17 Wave 15 Sub-Lanes** | **10** | **117** | **177** | **115** | **419** | **`228 / 37 / 154`** | **`M01–M21` (`172` suites)** | **`649 / 1,488`** | **9 Tier-0 · 8 Tier-1** |

---

## 2. All 10 Verified P0 Showstoppers (Zero-Tolerance Gate)

Every P0 below is verified against live `v2/` source and requires a dedicated automated regression test before Stage exit:

| # | Canonical RC | Sub-Lane | Tag | Exact Live Site | Root Defect & Structural Fix |
|---:|---|---|---|---|---|
| 1 | **`RC15-3A-P0-01`** | `3A` | `[REGRESSION]` | `sim-world/src/auctions/clearing_deliver.rs:304-325` | `cleanup_for_detach` resolves `active_open` live auctions unconditionally for every dying NPC (`demographics/mod.rs:247`), dropping the living player's leading bid and stamping stale `fire_s`. **Fix (`IC-W15-M2-03`):** Gate `active_open` resolution strictly on `is_detaching_player` (`ledger.player_id() == Some(pid) \|\| p.is_player`) using `w_clock` `abs_season`. |
| 2 | **`RC15-3A-P0-02`** | `3A` | `[PRE / PARTIAL REG]` | `sim-world/src/auctions/{clearing_settle.rs:292-681,bidding.rs:237}` | `settle_lot` lacks `alive` guards on non-player consignors (paying Step-3 proceeds into dead `Holder::Npc`, breaching `dead_non_player_lt_nz == 0`) and dead elder finalists (debiting living sect treasury & delivering items to corpses). **Fix:** Reject dead non-player winners, settle dead consignor proceeds via `settle_dead_npc_balance_if_needed`, and sweep dead lots in `auction_{bid,pass,leave}`. |
| 3 | **`RC15-3A-P0-03`** | `3A` | `[REGRESSION]` | `sim-world/src/provinces/great_projects_tick.rs:536-557` | `season_step` applies `pending_upkeep < 0` (`unpaid` -> decay -> `effective_stage == 0`) to permanent `upkept == false` Great Projects (6/10 kinds), permanently bricking wonders stamped by `turn_cult_death.rs:119`. **Fix (`IC-W15-M2-03`):** Skip upkeep transitions whenever `rec.stage <= 0 \|\| !cached_kind_spec(&rec.kind).upkept` (plus `5A` guard in `turn_cult_death.rs:114`). |
| 4 | **`RC15-3B-P0-01`** | `3B` | `[PRE-EXISTING]` | `sim-world/src/demographics/{mod.rs:274,duels.rs:418,s2_people.rs:532}` | `npc_death_inner` unconditionally defers Hóa Thần estates on mid-season kills (`mercy_perk`, `effects_world`, `god_mode`), breaching `dead_non_player_lt_nz > 0` before `S10b`; AND `S2`/`S5` never emit `"tick_death"`, `"tick_duel_kill"`, or `"tick_breakthrough"`, blinding `S10b` `ht_fall` ruins and ADR-0017 Observer Auto-Pause. **Fix (`IC-W15-M2-05`):** Settle immediately in `npc_death`, add `npc_death_deferred` for tick paths, emit all 3 canonical tick events via `death_events.rs`. |
| 5 | **`RC15-4B-P0-01`** | `4B` | `[REGRESSION]` | `sim-story/src/agency/{arcs.rs:334-469,arcs_store.rs:487-494}` | `arcs.rs` queues `claim_writes` renewals BEFORE rolling climax/lethal resolution, and `arcs_store.rs` applies `claim_clears` BEFORE `claim_writes`, permanently leaking zombie `actor_claims` for 16 seasons on 100% of closed arcs. **Fix (`IC-W15-M3-01`):** Defer renewals strictly until arcs remain active, key clears by `(pid, arc_id)` applied AFTER renewals for closed arcs, and persist `"fallback_reason"` + lifetime `"closed_total"` / `"fallback_timeout_total"`. |
| 6 | **`RC15-4B-P0-02`** | `4B` | `[REGRESSION]` | `sim-story/src/quests/{service_deadlines.rs:194-666,service.rs:246-441}` | Quest orphaning softlocks active slots on current-stage target death (`224/225` templates; violates AC-QS-94), never completes orphaned quests on current stage (Rule 10), auto-skips final stages (Rule 5), and lets dead non-board offerers drain town `Holder::Pool` (AC-QS-54). **Fix:** Drop on current-stage target loss, complete orphaned quests with proportional Rule 10 payout, guard `cur + 1 < stages.len()`, restrict pool fallback strictly to `source == "board"`. |
| 7 | **`RC15-5A-01`** | `5A` | `[REGRESSION]` | `sim-session/src/actions/{mod.rs:489-610,story.rs:165-425,turn_cult_items.rs:561}` | Mutual modal deadlock: all 5 modal closers fall into `SeasonSpending`, `UseItem(dao_glimpse_slip)` (`ZeroTimeLoadout`) opens `pending_way_glimpse` over `pending_event`/`pending_mercy`, and `story.rs` chains `wait_seasons <= 0` events over newly opened modals — locking both closers, `PassSeason`, and detach permanently. **Fix:** Add strict modal-precedence `GuardClass::ModalCloser`, block `dao_glimpse_slip` while `event`/`mercy` is active, defer `wait_seasons <= 0` follow-ups when a higher modal opens. |
| 8 | **`RC15-5A-02`** | `5A` | `[PRE-EXISTING]` | `sim-session/src/actions/observer.rs:75-186,336-368` | Living mortal toggles `SetObserverMode(true, false)` (keeping `player_id`), invokes `SetStorytellerRules("sandbox", bypass_caps=true)` bypassing `forbidden_in_mortal` and `cheated = true`, then toggles back to untainted mortal play. **Fix:** Require `is_detached_observer = session.player_id.is_empty() && (*observer_mode \|\| mode == "observer")` and latch `cheated = true` if resuming under `bypass_caps`/`sandbox`. |
| 9 | **`RC15-5B-01`** | `5B` | `[REGRESSION]` | `sim-session/src/lifecycle.rs:641-650` | `handle_finalize_sandbox_death` rejects `session.playthrough_status == "ended"` with `Err("no_player")`, even though both real death paths (`helpers_player.rs:625`, `turn_cult_death.rs:338`) set `"ended"` on sandbox death — deadlocking 100% of real sandbox deaths. **Fix:** Remove the `"ended"` guard and rely strictly on `ledger.player_id()` / `session.player_id.is_empty()`. |
| 10 | **`RC15-7B-P0-01`** | `7B` | `[REG / PRE]` | `apps/web/src/render/fight/{flash_safety.ts,vfx_timeline*.ts,fight_scene*.ts,shaders/backdrop_and_ui.ts}` | Photosensitive `<= 3 flash/s` limiter bypasses: overlapping envelopes admit Hit 4 while Hit 3 decays; admission reopens at `t+241ms` popping denied 560–640ms flipbooks/shatters onto screen; `wallFlashLimiter.reset()` wipes trailing 1000ms flashes on playback/toggle/mount; 76 additive afterglow-only recipes, early ward shatters, and tribulation bolt pillars emit outside the limiter. **Fix:** Per-event half-open `(t-W, t]` `admittedSet` pinned for full beat lifetime, never `.reset()` `wallFlashLimiter`, register all additive/shatter/pillar onsets, and pass `uFlashAllowed` into shaders. |

---

## 3. Systemic Root-Cause Themes Across M1–M4

Across all `419` verified RCs (`63.2%` regression-linked), **6 structural failure patterns** account for over `85%` of P0/P1 defects. Wave 15 fixes MUST close the invariant class — never apply another narrow patch:

1. **Wave 13/14 Fix-Interaction Regressions (`265/419 = 63.2%` of RCs, `7/10` P0s):** Localized point-fixes mutated one seam without checking neighboring invariants or existing callers (`cleanup_for_detach` shared by NPC deaths; `claim_writes` added before `claim_clears`; `pending_upkeep` ignoring `upkept`; `playthrough_status == "ended"` rejecting real sandbox deaths; `command_guard_class` listing stale op names; `w_world_ledgers.take()` starving `tick_great_powers_spring`; `restore_pending_batch` leaving `active_ratings` populated; `MapLensPopover` raw Tab trap conflicting with `MODAL_BLOCKER_SELECTOR`; `wallFlashLimiter.reset()` erasing trailing-second monitor history). **Remedy:** Every Wave 15 P0/P1 test exercises the **full end-to-end call path** (e.g., full `tick_annual_spring`, real `finalize_player_old_age_death`, real `demographics::npc_death`, multi-beat timeline sweeps), never synthetic isolated helpers that mask call-order bugs.
2. **Dual-Store & Schema Split-Brain:** Parallel state representations drifted silently across save/load, ticks, and Rust->TS views (`ActorClaims` vs `w_npc_arcs["actor_claims"]`; `RatingBgService::active_ratings` vs `db.ratings`; `SimHost.{active_diagram_preset, next_fight_seq}` omitted from `SessionState`; `SaveMeta` unverified against payload; `MemoryAssetSource` ASCII case split; `tier` vs `realm_index` on insect colonies; `renown` vs `renown_points` on Dao lineages; `p.formations` vs `pl.qi["abode"]["formations"]`; Desktop `settings.json` vs Web `localStorage`). **Remedy:** Single canonical store + explicit hydration/reconciliation helpers (`IC-W15-M2-04/06`, `IC-W15-M3-02/03`, `IC-W15-M4-07`).
3. **Hardcoded Rust Fallback Drift vs Shipped `assets/data/*.json`:** Multiple modules embedded stale numeric constants or bypassed `GameData` (`grow_minor_sites` 4x–128x low; `EquipConfig::from_game_data` defaulting Cap #2/#3 to `0.0`; `47/85` `sim-data` stems using infallible `parse_*` accepting empty stubs; `cong_phap::technique_entry` vs `technique_entry_with_gd`; `god_mode::op_edit_trait` missing 4/10 JSON trait categories; `succession` `BREAKTHROUGH_TEMPLATE_TOKENS` mismatch). **Remedy:** Deserialize directly from `GameData` with JSON-matching defaults and enforce cross-file lint via `M01–M03`, `M04`, `M08`, `M14`, `M17`.
4. **Unchecked Boundary Arithmetic, Casting & Conservation Guards:** Missing `alive`/`is_beast`/`bound`/`equipped`/`reserved` checks (`settle_lot` corpses, `collect_work_materials` consuming equipped natal artifacts, spirit beasts allowed in NPC interactions, `as i64` truncation instead of `gmath::floori`, unchecked denominators/NaN/overflow in `sim-state` ledger & `sim-combat` damage/clock paths, `pow(0.0, y)` GLSL lowering). **Remedy:** Shared checked helpers (`is_spendable_raw_material`, `gmath::floori`, `settle_dead_npc_balance_if_needed`, `checked_math.rs`) backed by property & fuzz tests (`M06`, `M11`, `M21`, `adversarial_fuzz.rs`).
5. **Non-Atomic Persistence, Lifecycle & Async UI Races:** Out-of-order state installation (`handle_new_game` hydrating ticker before replacing `host.session`), clean-quit autosave drops (`sim-process.js` `hasLoadedWorld == false`), unguarded async UI callbacks (`WebGLHost` microtask restore without `sceneGen`/`loopGen`, `MapProgressiveCache` stalled `reducedMotion` aborts, `updateFrontend` stale-ref coalescing, `DaoDo` stale `activeWay` closure, `MapContextMenu` stale `openSeqRef`). **Remedy:** Monotonic generation/revision counters (`sceneGen`, `loopControlGen`, `bump_state_revision`, `openSeqRef`) and strict atomic write/install ordering.
6. **Incomplete v1 Oracle Feature & DTO Wiring:** Shipped v1 mechanics partially wired or absent in Rust->Web DTOs (`tally_halls`, `CraftEconomy.draw_inputs`, `call_favour` + `tie.favour`, `DaoLineages`, Cap #23 `burn_life` & Cap #24 `awakening_pass`, `ItemCardDto` charges/appraised/planted/BT flags, `sealable_arts`, per-venue Claim Box counts, `SectView` contribution/standing, `GreatProjectSummaryDto` ownership/place). **Remedy:** Locked additive DTO contracts `IC-W15-M1-C02A..C`, `IC-W15-M1-SETTINGS`, and `IC-W15-M4-01..06` executed strictly bottom-up `S0 -> S1 -> S2`.

---

## 4. Complete Wave 15 v1 Historical Test Migration Matrix (`M01–M21`)

All **`172`** `MIGRATE_HIGH_VALUE` v1 GdUnit4 suites from `production/qa/swarm-audit-r8/R8_T01_v1_test_gap.md` (`482` audited = `141` `SKIP_GODOT_UI` + `169` `ALREADY_COVERED_V2` + `172` `MIGRATE_HIGH_VALUE`) are mapped 1:1 into **`21` strictly file-disjoint Rust integration tests** (`~12,920` est. LOC; max file `~680` LOC, strictly `<= 780` LOC cap):

| ID | Stage | Sub-Lane | Target v2 Crate | Exact Target Test File Path (`<= 780` LOC, pure LF) | v1 Suites | Est. LOC | Core Coverage Blind Spot Closed |
|---|---|---|---|---|---:|---:|---|
| **`M01`** | `S0` | `1A` | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_items_and_crafting_lint.rs` | 8 | ~620 | 754 named items, 50 diagrams, companions v2, Continent-11 supply, `character_stat_labels`, 25 capabilities |
| **`M02`** | `S0` | `1A` | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_l10n_and_provenance_lint.rs` | 6 | ~580 | 1,694 provenance lore IDs, 6,051 `combat_effects` overlays, 1,494 place lores, glossary rules C1–C10, achievements L10n |
| **`M03`** | `S0` | `1A` | `sim-data` | `v2/crates/sim-data/tests/v1_migrated_world_and_geo_lint.rs` | 7 | ~560 | Continent BFS connectivity, 28 named routes, `land_element_means == 1.0`, 80+14 tile secrets, 50 sect manuals, 10 GP kinds |
| **`M21`** | `S0` | `1B` | `sim-state` | `v2/crates/sim-state/tests/v1_migrated_world_db_property_and_compaction.rs` | 4 | ~480 | WorldDB secondary-index property tests, cyclic containment rejection, lossless dead-stub compaction |
| **`M04`** | `S1a` | `2A` | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_dao_graph_and_effects_lint.rs` | 8 | ~660 | Đạo Đồ v5 full reachability, 863 cluster masteries, 301-Way dead-node lint, out-of-fight tree effects (`#6496`, `Alchemist's Heart`, `Earth Vein Tap`) |
| **`M05`** | `S1a` | `2A` | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_linh_can_and_cultivation_rules.rs` | 11 | ~640 | Linh Căn birth RNG counts, `land_factor`, `road_purity`, Tẩy Tủy Đan draw order, Traits v2, C1 soft-knee overflow, Công Pháp harmony |
| **`M06`** | `S1a` | `2A` | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_crafting_and_formula_j.rs` | 11 | ~660 | Refining/Talisman Formula J anti-arbitrage ceilings, 50k conservation, telescoping parity, Herbs Formula B, EquipSlots |
| **`M07`** | `S1a` | `2A` | `sim-rules` | `v2/crates/sim-rules/tests/v1_migrated_prose_and_dialogue_lint.rs` | 5 | ~660 | ProseComposer EN/VI corpus parity, entropy & anti-leak lint, 12-row bilingual address register |
| **`M08`** | `S1a` | `2B` | `sim-combat` | `v2/crates/sim-combat/tests/v1_migrated_tribulation_lint_and_ascension.rs` | 9 | ~640 | Heavenly Tribulation AC-TK-68..79 boss lint (escape-art ban, power bounds), 4-wave Lv110 Ascension, HP/Qi carryover, 6 wave endings |
| **`M09`** | `S1a` | `2B` | `sim-combat` | `v2/crates/sim-combat/tests/v1_migrated_compiler_and_telemetry_regressions.rs` | 2 | ~520 | Combat compiler historical BUG-0008..0052 traps, telemetry truth, log-on/off bit-identity |
| **`M10`** | `S1b` | `3A` | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_provinces_land_and_production.rs` | 12 | ~620 | 705 provinces F1–F6, mortal pop, shocks/blight/walls, minor-site growth/demotion, `tally_halls`, seat moves, Land Qi |
| **`M11`** | `S1b` | `3A` | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_market_arbitrage_and_pavilion.rs` | 12 | ~640 | 10k–100k randomized `sell < buy` anti-arbitrage, Pavilion 25% cap & 2y vault FIFO, stock bans, `draw_inputs`, 30y lost-item decay |
| **`M12`** | `S1b` | `3B` | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_sects_compact_and_inheritance.rs` | 8 | ~600 | `compact_keeper` non-conquest doctrine, bankruptcy step-down, F20/F21 admission, Rule 28 head succession, inheritance priority, GP F4/F8 perks |
| **`M13`** | `S1b` | `3B` | `sim-world` | `v2/crates/sim-world/tests/v1_migrated_build_preflight_analyzer.rs` | 1 | ~360 | All 9 `_detect_clock_conflicts` preflight rules, `stance_cap`, scoped art `eff_cd`, zero-side-effect extraction |
| **`M14`** | `S1b` | `4A` | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_event_graph_and_content_lint.rs` | 6 | ~680 | Shipped `events_*.json` graph validator (342 stories, 1,112 events, 915 hooks, 224 pulses): 0 dangling refs, 50 sects, 69 cast Đạo, 93 way trials |
| **`M15`** | `S1b` | `4A` | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_special_branch_and_story_stages.rs` | 7 | ~660 | Full `visible_when_locked: true` contract (0 tests in v2 today!), free-exit anti-softlock, EventEngine Formula D cap, `market_shock` locality |
| **`M16`** | `S1b` | `4A` | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_cast_life_and_scripted_geopolitics.rs` | 6 | ~660 | CastLife courtship (`court_03`), `can_pair_marry`, scripted geopolitics (`border_clash`/`trade_partnership`), 10 Di Nguyện fallbacks, Evergreen |
| **`M17`** | `S1b` | `4B` | `sim-story` | `v2/crates/sim-story/tests/v1_migrated_quests_romance_and_cycle_gates.rs` | 13 | ~680 | Shipped `quest_templates.json` lint (AC-QS-76..149), Formula A–C item-share/outcomes/warscore, DialogueVoice, Cycles 4–12 gates (128-lineage cap) |
| **`M18`** | `S2a` | `5C` | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` | 13 | ~660 | 13 achievement evaluators, One-Life `death_reloaded` prestige block, Codex 10 books, Karma A–C, Continue 64-season rebirth tick, `rebirth_recognition` |
| **`M19`** | `S2a` | `5B` | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_observer_invariance_and_succession.rs` | 9 | ~660 | ADR-0017 Observer twin-world `sim_projection_hash` invariance, sandbox isolation, possess/detach roundtrip, save hardening, succession escrow |
| **`M20`** | `S2a` | `5A` | `sim-session` | `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` | 14 | ~680 | Time/Turn AC-TT-21..32, plant-plan/retreat, worldgen history/cast/admission/fates, travel/discovery, historical BUG-0004..0051 |
| **TOTAL** | **`S0->S2a`** | **11 Lanes** | **7 Crates** | **`21` Disjoint Rust Integration Test Files** | **172** | **~12,920** | **100% of `MIGRATE_HIGH_VALUE` v1 suites closed** |

---

## 5. Wave 15 Staged Execution DAG (`S0 -> S1a -> S1b -> S2a -> S2b -> S3`)

Every stage runs its sub-lanes **fully in parallel** (0 shared writable files) behind a strict compile & test gate before unlocking downstream consumers:

```text
Stage S0  (Foundations & Wire Contracts)   [ 1A || 1B ]                         (2 lanes:  27 RCs + M01..M03, M21)
   |  Gate S0: nextest (sim-core/api/data/state + 1B save/fuzz) + bridge-types build + v2_check.py
   v
Stage S1a (Rules & Combat Core)            [ 2A || 2B ]                         (2 lanes:  30 RCs + M04..M09)
   |  Gate S1a: nextest (sim-rules, sim-combat) + combat_parity (379/379 locked)
   v
Stage S1b (World & Story Simulation)       [ 3A || 3B || 4A || 4B ]             (4 lanes: 129 RCs, 6 P0 + M10..M17)
   |  Gate S1b: nextest (sim-world, sim-story) — zero shared files, 0 struct-sig conflicts
   v
Stage S2a (Session, Edge, Desktop, Tools)  [ 5A || 5B || 5C || 6 ]              (4 lanes: 176 RCs, 3 P0 + M18..M20)
   |  Gate S2a: cargo nextest --workspace + desktop persistence + pytest tools + WASM/NAPI rebuild
   v
Stage S2b (Web Render, Audio, Shell, UI)   [ 7A || 7B || 8A || 8B || 8C ]       (5 lanes:  57 RCs, 1 P0)
   |  (Note: 7B has 0 Rust DTO dependency and may optionally pre-start post-S0; 7A/8A/8B/8C run post-S2a)
   |  Gate S2b: pnpm --filter @ttd/web test + typecheck + build
   v
Stage S3  (Serial Global Verification)     Full Release, Parity, Soak & 3-Browser E2E Gate
```

### Stage S3 Mandatory Release Verification Checklist (Serial Barrier)

1. **Static & Hygiene Gate:** `python -I v2/tools/v2_check.py` -> `0` errors, `0` `#[allow]`, `0` CR bytes, `0` LOC cap breaches (`<= 780` `.rs`, `<= 600` Web/Desktop `.ts`/`.tsx`/`.js`/`.mjs`), `0` write-locked file touches.
2. **Full Rust Workspace Suite:** `cargo nextest run --workspace` -> 100% green across all pre-existing suites, all `127` new P0/P1 regression tests, and all `21` `v1_migrated_*.rs` suites (`M01–M21`).
3. **Oracle Parity & Action Vector Suite:** `cargo test -p sim-oracle-tests` -> `62/62` combat parity, `379/379` `combat_vectors.json` untouched, `234` action vectors, `32`-hook step replay.
4. **Multi-Seed 100-Season Soak Gate:** `cargo run --release -p sim-cli -- soak --seeds 1001,1002,1003,1004,1005 --seasons 100` -> `35/35` soak checks pass (`dead_non_player_lt_nz == 0`, `IC-W15-M3-01` lifetime arc timeout counters verified).
5. **Web Unit, Typecheck & Production Build:** `pnpm --filter @ttd/web test`, `pnpm --filter @ttd/web typecheck`, `pnpm --filter @ttd/web build` (covering `wave15_7a`, `wave15_7b`, `wave15_8a_*`, `wave15_8b`, `wave15_8c` + `40,960`-row `EscRouter`).
6. **Desktop & Tooling Verification:** `node v2/apps/desktop/scripts/test-desktop-persistence.mjs` + `python -I -m pytest v2/tools/tests/test_compare_gates.py`.
7. **Playwright L6 Matrix & 3-Browser WASM Smoke:** `wave4_windows_2a.spec.ts`, `wave4_windows_2b.spec.ts`, and `smoke_3browser_runner.mjs` (Chromium/Firefox/WebKit) green with `0` console/page errors and `0` photosensitive flash-limiter breaches.
8. **v1-vs-v2 Oracle Comparison:** `python -I v2/tools/compare_v1_v2.py` confirming zero parity regressions against `C:\Users\xphuo\IdeaProjects\my-game-oracle`.

---

## 6. Master Cross-Lane Contract Register (`IC-W15-*` — 100% Locked)

### 6.1 Cross-Crate & Cross-Layer Contracts (`24` Locked on Board `#292–#299`)

| Contract ID | Producer -> Consumer | Board Lock | Binding Wire / API / Behavioral Specification |
|---|---|---|---|
| **`IC-W15-M1-01`** | `2A` -> `1A`, `5A`, `5B` | `#296` | Single canonical personality-trait ordering SSOT in `sim-rules` (eliminates duplicate hardcoded order arrays). |
| **`IC-W15-M1-02` / `IC-W15-M1-BOUNDARY`** | `1B` / `2A` <-> `5A` / `5C` | `#296/#297` | `1B` exclusively owns `sim-session/tests/adversarial_fuzz.rs`. `5A` (`turn_cult_manuals.rs:421`) switches to `cong_phap::technique_entry_with_gd` when `ctx.game_data` is `Some`. `5C` (`fight_compile_sheet.rs:646`) uses `sim_core::gmath::floori(pre_sheet.total("artifact_slots"))`. |
| **`IC-W15-M1-C02A`** | `1A` -> `5A` + `8B` | `#293/#294/#297` | `1A` adds `#[serde(default)] #[ts(optional = nullable)] pub burn_life: Option<bool>` on `Command::AttemptBreakthrough` + regenerates `@ttd/bridge-types`. `5A` consumes it in `turn_cult_bt.rs` (keeping `extras["burn_life_retry"]` test compat); `8B` wires Cap #23 toggle in `TribulationPrepControls.tsx`. |
| **`IC-W15-M1-C02B`** | `2A` -> `5A` | `#293/#297` | `2A` adds `LinhCan::awakening_pass(&mut self, gd, rng) -> Vec<String>` + `to_json()` (`linh_can.gd:336-346`). `5A` calls it in `turn_cult_bt.rs` on player breakthrough with Cap #24. |
| **`IC-W15-M1-C02C`** | `1A` -> `5A` | `#293/#297/#299` | `1A` adds `#[serde(default)] #[ts(optional = nullable)] pub variant_elem: Option<String>` on `Command::RefiningOp` + `@ttd/bridge-types`. `5A` enforces `can_converge_variant` in `actions/refining.rs`. |
| **`IC-W15-M1-SETTINGS`** | `1A` -> `6` + `8A` | `#297/#299` | `1A` adds 7 ADR-0007-pure `#[serde(default)]` settings fields (`letter_hotkeys: true`, `vsync: true`, `fight_speed: 1.0`, `fight_auto_pace: true`, `spirit_stone_format: "plain"`, `new_player_hints: true`, `quiet_season_mode: "toast"`) to `SettingsView`/`SettingsPatch` (`C04-14`). `6` mirrors them in `settings-store.ts`; `8A` defaults `outliner_open: true` in `App.tsx:75` and mirrors/wires all 7 fields. |
| **`IC-W15-M1-CAST-DEFAULTS`** *(heads-up)* | `1A` -> `4A` | `#296` | `1A` restores `CastLifeEventsDef` defaults (`max_fires: 1`, `max_scenarios_per_season: 4`, `max_courtships_per_season: 2`) and adds `Default`-safe `same_sect: bool` & `season: i32` (`-1`) on `CastLifeScenarioDef`. |
| **`IC-W15-M2-01`** | `2A` -> `4A` (+ 11 callers) | `#295/#296` | `EquipConfig::from_game_data(gd)` defaults `cap2_slots` and `cap3_slots` to `1.0` when `gd.dao_do_capabilities` is empty. |
| **`IC-W15-M2-02`** | `1B` -> `3B` | `#295/#296` | Add `#[serde(default)] pub max_fights: i64` on `RatingPanelRecord`, add `"max_fights"` to `RATING_PANEL_KEYS`, encode in Tag-3 bit `0x08` (`rm & !0x0F`, backward-compat `0`). `3B` writes `panel_max_fights` to `max_fights` with legacy fallback `if rec.max_fights > 0 { rec.max_fights } else { rec.start_k }`. |
| **`IC-W15-M2-03`** | `3A` -> `5A`/`5B` | `#295/#297` | Keep `cleanup_for_detach(db, person_id) -> i64` signature unchanged; gate `active_open` strictly on detaching player; guard `upkept` in `great_projects_tick.rs:536` (`3A`) and `turn_cult_death.rs:114` (`5A`). |
| **`IC-W15-M2-04`** | `3B` -> `5B` | `#295/#297` | `RatingBgService::restore_pending_batch` clears `active_ratings`; add `hydrate_active_ratings_from_db(&mut self, db)`. `5B` (`ticker/runtime.rs`) invokes `configure_from_gd(gd)` and `hydrate_active_ratings_from_db(db)`. |
| **`IC-W15-M2-05`** | `3B` -> `4B` + `5B` | `#295/#297` | `npc_death` settles immediately (`defer_ht_estate = false`); additive `npc_death_deferred` defers Hóa Thần estates strictly on tick paths; emit `"tick_death"`, `"tick_duel_kill"`, and `"tick_breakthrough"` captured by `ticker/mod.rs:651` for `S10b`. |
| **`IC-W15-M2-06`** | `3B`/`4A`/`4B` <-> `5A`/`5B` | `#295/#297` | `3B` adds expiry-aware `ActorClaims::{is_claimed_at, try_claim_at, owner_of_at}`; `4A` reconciles `ActorClaims` unconditionally on every `S8` prepass; `4B` adds `resolve_player_tournament_challenge_with_claims`; `5A` threads `claims: Option<&mut ActorClaims>` on `ActionCtx`. |
| **`IC-W15-M2-07`** | `3B` -> `5A` | `#295/#297` | Preserve `apply_sect_lever(db, sect_id, dial, delta)` signature, persist `dial_bias` (`expires_season: abs_season + 8`), enforce `active`, cap `compact_keeper` `expansion <= 1`; `5A` makes `sects_politics.rs:468` debit atomic. |
| **`IC-W15-M3-01`** | `4B` -> `5B` | `#297/#298` | `4B` stamps `"fallback_reason"` (`"timeout"\|"actor_dead"\|"actor_missing"`) on `"FALLBACK_RESOLVED"` arcs and increments persisted lifetime `"closed_total"` & `"fallback_timeout_total"` in `w_npc_arcs`. `5B` consumes lifetime counters in `soak_runner_eval.rs` and marks possessed closures `"actor_possessed"`. |
| **`IC-W15-M3-02`** | `1B` <-> `5B` | `#297/#299` | Preserve TTD2 v1 `Sha256(compressed)` wire format unchanged. `5B` (`save.rs`) checks `meta.schema_version == 1` and `meta.year` parity; `1B` (`save_world.rs`) cross-checks `meta.{year, season, seed}` against authenticated payload. |
| **`IC-W15-M3-03`** | `1B` <-> `5A`/`5B` | `#297/#299` | `1B` appends `#[serde(default)] pub active_diagram_preset: String` and `next_fight_seq: u32` on `SessionState` (`save_sparse_session.rs` indices 39–40, backward-compat). `5A` (`host.rs`, `host_io.rs`) and `5B` (`lifecycle.rs`) sync both on save/load. |
| **`IC-W15-M4-01`** | `1A` + `5C` -> `8C` | `#294/#296/#297` | Add `charges`, `max_charges`, `appraised_lt`, `lost`, `planted`, `is_bt`, `tier` on `ItemCardDto`; `5C` populates; `8C` consumes in `market` and `succession`. |
| **`IC-W15-M4-02`** | `1A` + `5C` -> `8B` | `#294/#296/#297` | Add `SealableArtDto { id, name }` + `sealable_arts` on `RefiningDetailView` & `TalismanDetailView`, plus `affix_count: u32` on `RefiningItemDto`; `5C` populates via `is_sealable_art`; `8B` wires in `refining` & `talismans`. |
| **`IC-W15-M4-03`** | `1A` + `5C` -> `8C` | `#294/#296/#297` | Add `place_id`/`place_name` on `MarketShowcaseLotDto` and `claim_box_here_count`/`claim_box_place_ids` on `AuctionDetailView`; `5C` populates; `8C` gates regional Showcase & per-venue Claim Box. |
| **`IC-W15-M4-04`** | `1A` + `5C` -> `8C` | `#294/#296/#297` | Add `player_contribution`/`player_standing` on `SectView` and `compact_breach`/`sect_kind` on `SectWarDto`; `5C` populates and caps `compact_keeper` `expansion` lever `max` to `1.0`; `8C` consumes in `sect`. |
| **`IC-W15-M4-05`** | `1A` + `5C`/`5A` -> `8C`/`8A` | `#294/#296/#297` | Add `place_id`, `owner_player_id`, `founder_sect_id` on `GreatProjectSummaryDto`; `5C`/`5A` emit canonical building `kind` (and strip `#idx` defensively); `8C` gates GP sites & `fund_building`. |
| **`IC-W15-M4-06`** | `1A` + `5C` -> `8A`/`8B`/`8C` | `#294/#296/#297` | Add `target_sect_id`, `has_conflicting_pin` on `TieRowDto`; `5C` populates them, fixes formation `max_level = skill + 1 + cap15`, removes `it.bound`/dead `"beast_core"\|"core"`, dedups `(board_id, offer_id)`, filters `!p.is_beast` residents, and emits monotonic `total_events_count`. |
| **`IC-W15-M4-07`** | `6` <-> `8A` | `#294/#297` | `6` defaults `window_mode: "fullscreen"`, `audio_{master,sfx,ui}: 80`, fixes `sim-control.js:110` `patch:` -> `settings:`, updates `test-desktop-persistence.mjs:309`; `8A` mirrors fullscreen default and patch-merges Desktop IPC settings cache. |

### 6.2 Intra-Domain Zero-Overlap Contracts (`10` Total)

- **M2-Internal (`2`):** `IC-W15-M2-08` (`3B` `sects/works.rs` `res.track = "saving"` <-> `3A` `world_money_treasury.rs`), `IC-W15-M2-09` (`4A` strict `market_shock` locality <-> `4B` `evergreen/auction.rs:240` venue `"sect"`).
- **M3-Internal (`4`):** `IC-W15-M3-INT-01` (`5B` `mark_person_visited_and_known` -> `5A`/`5C`), `IC-W15-M3-INT-02` (`5A` `home_work_eff_level` + `natal_attuned_this_season` <-> `5B`), `IC-W15-M3-INT-03` (`5C` `FightCompileCtx.{pure_arena, exclude_belt_pills, prep_preset_override}` -> `5A`), `IC-W15-M3-INT-04` (`5B` `bump_state_revision` + `host.session` before `install_world_state` <-> `5A` `reset_transient_host_state`).
- **M4-Internal (`4`):** `IC-W15-M4-INT-01` (`8A` `ui.map.lens.legend_sparse_pop` + `"Sơn môn"` -> `7A`), `IC-W15-M4-INT-02` (`8A` monotonic z-index tokens in `rosewood.css` -> `7A`/`7B`), `IC-W15-M4-INT-03` (`8A` `--ttd-map-bottom-safe` -> `7A`), `IC-W15-M4-INT-04` (`7A` `MapHostHandle.resetWorldEffects()` -> `8A` `App.tsx`).

---

## 7. Python-Verified Global File-Disjointness Proof & LOC Headroom Guard

### 7.1 Automated Disjointness Verification Result (17 Sub-Lanes, 136 Pairs)

Every writable path and glob across `M1` §9 (`1A`, `1B`, `2A`, `2B`), `M2` §9 (`3A`, `3B`, `4A`, `4B`), `M3` §5.2 (`5A`, `5B`, `5C`, `6`), and `M4` §9 (`7A`, `7B`, `8A`, `8B`, `8C`) was parsed and expanded against the live `v2/` tree via `python -I`:

| Proof Check | Result | Verified Metric |
|---|---:|---|
| **Sub-Lanes Verified** | **PASS** | `17` (`1A, 1B, 2A, 2B, 3A, 3B, 4A, 4B, 5A, 5B, 5C, 6, 7A, 7B, 8A, 8B, 8C`) |
| **Pairwise Intersections Checked** | **PASS** | `136` pairs (`17 × 16 / 2`) -> **`0` overlapping pairs** |
| **Cardinality Identity** | **PASS** | `sum(len(lane_i)) == len(union) == 1,488` (`649` hand-written + `839` generated `1A` bindings/dist) |
| **Unexpanded Symbolic Globs** | **PASS** | `0` remaining |
| **Write-Locked / Excluded Violations** | **PASS** | **`0`** (`v2/tools/{v2_check*.py,oracle_diff.py,run_mutation_gate.py,run_rust_mutation_gate.py}`, `assets/l10n/ui/zh_CN.po`, `assets/data/*.json`, `combat_vectors.json`, `sim-session/src/lib.rs`, `sim-world/src/lib.rs` untouched) |
| **`M01–M21` v1 Test Migration Files** | **PASS** | **`21 / 21`** uniquely owned across `1A, 1B, 2A, 2B, 3A, 3B, 4A, 4B, 5A, 5B, 5C` |
| **Existing Files Currently Over LOC Cap** | **PASS** | **`0`** (`780` Rust / `600` Web & Desktop TS/JS) |

### 7.2 High-Pressure LOC Headroom Watchlist (`>= 760` Rust / `>= 575` Web & Desktop)

Total tight files flagged by the global scanner: **`99` Rust files (`700–780` LOC)** and **`35` Web/Desktop files (`550–600` LOC)**. Implementers touching the hottest files below MUST keep edits surgical/net-neutral or extract into the named new sibling modules already reserved in `M1..M4`:

- **Critical Rust (`761–778` LOC, cap `780`):** `[5A]` `actions/abode_misc_tests.rs` (778), `[2A]` `character/stat_sheet.rs` (776), `[5C]` `views/world.rs` (776), `[2B]` `engine/pulse.rs` (774), `[5B]` `worldgen_relics.rs` (772), `[3B]` `sects/economy.rs` (771), `[5C]` `tests/wave14_5c_views_p2p3.rs` (771), `[5A]` `actions/turn_cult_tests.rs` (770), `[5A]` `tests/wave14_5a_world_sect.rs` (770), `[5A]` `actions/beasts_colonies_ops.rs` (769), `[5B]` `worldgen.rs` (769), `[4A]` `data_cache.rs` (768), `[4A]` `events/pulse.rs` (768), `[5A]` `actions/abode_beasts.rs` (768), `[5A]` `tests/wave7a1_combat_trib_dao.rs` (767), `[5B]` `ticker/helpers.rs` (767), `[5A]` `actions/abode_ops.rs` (766), `[5C]` `tests/wave14_5c_fight_compile.rs` (764), `[1B]` `save_world.rs` (763), `[2A]` `text/bilingual.rs` (763), `[3A]` `economy/world_economy_flows.rs` (763), `[5A]` `actions/craft_econ_tests.rs` (763), `[5A]` `actions/sects_shop.rs` (761), `[5B]` `worldgen_player.rs` (761).
- **Critical Web/Desktop (`575–599` LOC, cap `600`):** `[7B]` `render/fx/non_combat_fx.ts` (599), `[7B]` `render/dao_do/medallion_atlas.ts` (597), `[8C]` `ui/windows/barter/route.tsx` (597 -> extract `barter_partner_panel.tsx`), `[7B]` `render/fight/fight_scene.ts` (592 -> helpers in `flash_safety.ts`), `[6]` `desktop/src/main/sim-process.js` (590), `[7B]` `audio/music_director.ts` (590), `[6]` `desktop/scripts/test-desktop-persistence.mjs` (587), `[8A]` `ui/components/window_runtime.ts` (587), `[7A]` `render/map/map_scene.ts` (585), `[8A]` `client/electron_client.ts` (584), `[8A]` `ui/overlays/GameMenuOverlay.tsx` (582), `[8B]` `ui/windows/talismans/TalismanArsenalTab.tsx` (578), `[6]` `desktop/src/main/save-slots.ts` (577), `[8A]` `ui/settings/SettingsModal.tsx` (575).
- **Strict Non-Touch Boundaries:** `v2/crates/sim-world/tests/world_sects_ties.rs` (779 LOC), `v2/apps/web/tests/wave4_windows_2a.spec.ts` (594 LOC), `v2/crates/sim-session/src/lib.rs`, `v2/crates/sim-world/src/lib.rs`, and all write-locked/excluded files remain strictly read-only.

---

## 8. Consolidated Rejected False Positives (`17`) & Deliberate Exclusions

All `17` rejected raw findings were disproved directly against live `v2/` code, `v2_check.py`, or the frozen v1 oracle (`C:\Users\xphuo\IdeaProjects\my-game-oracle`):

| Meta-Lane | Count | Rejected Raw IDs | Summary Proof Basis |
|---|---:|---|---|
| **M1** | **5** | `R8_N04-P2-5`, `R8_H05-P2-1`, `R8_H05-P2-2`, `R8_H06-P3-6`, `R8_H06-P3-7` | Exact v1 oracle parity (`linh_can.gd`, `combat_vectors.json` 379/379 locked, `cultivation.gd`, `talisman_rules.gd`), or already guarded live in `v2/`. |
| **M2** | **4** | `R8_H08-P3-01`, `R8_H08-P3-06`, `R8_H10-15`, `R8_H10-27` | Exact v1 RNG/pruning/Formula-F3 oracle parity (`sect_economy.gd:687`, `world_ticker_pruning.gd:1374`, `npc_traits.gd:1708`), plus `enqueue_tie_op` always emits both `"op"` and `"kind"`. |
| **M3** | **6** | `R8_H12-P2-8`, `R8-N14-11`, `R8-N14-12`, `R8_H14-P3-11`, `R8_H14-P3-12`, `R8_H14-P3-13` | `lz4_flex` locked in `v2/AGENTS.md` §2; no `.py` LOC cap in `v2_check.py:45-64`; `run_mutation_gate.py` & `run_rust_mutation_gate.py` are write-locked (`v2_check.py:76-77`). |
| **M4** | **2** | `R8_H17-P3-05`, `R8_H18-P3-14` | `R8_H17-P3-05`: literal `[i] ` info-icon badge (`markup.ts:138`). `R8_H18-P3-14` (`NOT-M4`): Web UI already renders `ObserverDashboardView.milestones`, Rust has no `observer_milestones` writer yet (non-blocking visibility note for post-Wave-15 backlog). *(Plus EN `"THIÊN PHÚ"`/`"LINH CĂN"` critique inside `H19-17` rejected per `han-viet-terminology.md`.)* |

**Deliberate Standing Exclusions Honored (`0` defects filed):** `combat_vectors.json` (`379/379` oracle-locked), `assets/data/*.json` CRLF & frozen data files, `assets/l10n/ui/zh_CN.po`, `elem_{hu_khong,huyet}_cb.png`, desktop RSS `< 1400 MiB`, generated `crates/sim-api/bindings/Command.ts` (746 LOC), and write-locked verification gates (`v2_check*.py`, `oracle_diff.py`, `run_mutation_gate.py`, `run_rust_mutation_gate.py`).
