# Round 8 Consolidation & Interrogation — Meta-Lane M3 (`sim-session`, Edge, Desktop & Tooling)

- **Consolidator:** `@r8c-m3-sess-edge`
- **Scope:** `v2/crates/sim-session/**` (EXCLUDING `src/save_sparse*.rs`, `src/save_world.rs`, `tests/adversarial_fuzz.rs`, and `tests/wave14_save_codec_tests.rs` owned by M1 `1B`, and untouched `src/lib.rs`), `v2/edge/**`, `v2/apps/desktop/**`, and non-locked `v2/tools/**` (EXCLUDING write-locked `v2_check*.py`, `oracle_diff.py`, `run_mutation_gate.py`, and `run_rust_mutation_gate.py`).
- **Primary R8 Inputs (8 reports, 182 raw):** `R8_C11` (30), `R8_H11` (26), `R8_N12` (17), `R8_H12` (28), `R8_C13` (17), `R8_H13` (25), `R8_N14` (20), `R8_H14` (19).
- **Cross-Cutting R8 Inputs Owned by M3 (3 reports, 44 M3-owned of 60 total):** `R8_C02` (33/33 M3), `R8_C03` (6/13 M3; 6 M2 + 1 M1), `R8_C04` (5/14 M3; 8 M4 + 1 M1).
- **v1 Historical Test Migration Blueprint Folded In:** `R8_T01_v1_test_gap.md` clusters **`M18–M20`** (`36` v1 GdUnit4 suites -> `3` strictly file-disjoint Rust integration suites `<= 780` LOC each across `5C`, `5B`, `5A`).
- **Verification Basis:** Every raw finding verified directly against live `v2/` source, `assets/data/*.json`, `v2/tests/sim-oracle-tests/fixtures/y200_prestate.json`, `v2/tools/v2_check.py`, `v2/AGENTS.md`, and the frozen v1 oracle (`C:/Users/xphuo/IdeaProjects/my-game-oracle`). Read-only audit: zero code/test files edited, zero `cargo`/`pnpm`/`npm` commands executed.

---

## 1. Exact Conservation & Severity Summary

> **Conservation Identity:** `RAW_M3_OWNED == VERIFIED_IN_LANE + DUPLICATES_MERGED + REJECTED_FP_EXCL`

| Source Pool | Raw M3-Owned | Verified RCs (Anchors) | Duplicates Merged | Rejected `[FP]` / `[EXCL]` | Check |
|---|---:|---:|---:|---:|---|
| Primary 8 (`R8_C11`, `H11`, `N12`, `H12`, `C13`, `H13`, `N14`, `H14`) | 182 | 144 | 32 | 6 | `182 == 182` |
| Cross-Cutting M3 Slices (`R8_C02` 33, `R8_C03` 6, `R8_C04` 5) | 44 | 32 | 12 | 0 | `44 == 44` |
| **Combined M3 Ledger** | **226** | **176** | **44** | **6** | **`226 == 226`** |

### Per-Report Accounting (`226` M3-Owned + `16` Partitioned to M1/M2/M4 = `242` Total Across All 11 Reports)

| Report | Total Raw | M3-Owned | Anchors (RCs) | Merged into Other RC | Rejected `[FP]`/`[EXCL]` | Partitioned Out (1-Owner) |
|---|---:|---:|---:|---:|---:|---|
| `R8_C11` | 30 | 30 | 24 | 6 | 0 | 0 |
| `R8_H11` | 26 | 26 | 22 | 4 | 0 | 0 |
| `R8_N12` | 17 | 17 | 17 | 0 | 0 | 0 |
| `R8_H12` | 28 | 28 | 16 | 11 | 1 | 0 |
| `R8_C13` | 17 | 17 | 14 | 3 | 0 | 0 |
| `R8_H13` | 25 | 25 | 23 | 2 | 0 | 0 |
| `R8_N14` | 20 | 20 | 18 | 0 | 2 | 0 |
| `R8_H14` | 19 | 19 | 10 | 6 | 3 | 0 |
| `R8_C02` | 33 | 33 | 27 | 6 | 0 | 0 (`#293` ACK) |
| `R8_C03` | 13 | 6 | 3 | 3 | 0 | 7 (`6` M2 + `1` M1 `#295/#296`) |
| `R8_C04` | 14 | 5 | 2 | 3 | 0 | 9 (`8` M4 + `1` M1 `#292/#299`) |
| **Total** | **242** | **226** | **176** | **44** | **6** | **16** |

### Verified In-Lane Severity & Provenance Breakdown (`176` RCs)

| Sub-Lane | Total RCs | P0 | P1 | P2 | P3 | `[REGRESSION]` | `[PRE-EXISTING]` | v1 Test Cluster |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| **`5A`** (`sim-session` Actions & Host) | 69 | 2 | 13 | 39 | 15 | 36 | 33 | `M20` (14 suites) |
| **`5B`** (`sim-session` Worldgen/Ticker/Lifecycle/God/Soak/Save) | 40 | 1 | 8 | 15 | 16 | 15 | 25 | `M19` (9 suites) |
| **`5C`** (`sim-session` Views & Fight Compile) | 37 | 0 | 10 | 15 | 12 | 23 | 14 | `M18` (13 suites) |
| **`6`** (`v2/edge`, `v2/apps/desktop`, non-locked `v2/tools`) | 30 | 0 | 2 | 14 | 14 | 27 | 3 | — |
| **M3 Total** | **176** | **3** | **33** | **83** | **57** | **101** | **75** | **`M18–M20` (36 suites)** |

### Severity Recalibrations Applied During Interrogation

1. **`R8_H11-P0-3` (`host_hash.rs` omitted typed fields) -> Recalibrated `P0` -> `P1` (`RC15-5A-08`):** Live gameplay does not deadlock, corrupt, or exploit; the defect is a replay/save-roundtrip verification blindspot (matching `R8_C11-P2-16`), elevated to **P1** because unhashed `pending_perk_offer` contents, `fight_meters`, `compact_breach`, `npc_traits`, `ItemRecord.{modifiers,effects}`, `PersonTechRecord.layer`, and `EventFollowupRecord.event_id` allow false-pass parity hashes on diverged states. Note: observer-only fields (`watched_targets`, `pinned_replays`, `playthrough_id`, `rating_mirror_*`) must NOT break ADR-0017 twin-world `sim_projection_hash` invariance.
2. **`C04-02` + `R8_H14-P2-01` (`sim-process.js` clean-quit autosave drop) -> Elevated `P2` -> `P1` (`RC15-6-02`):** Combined, they cause silent data loss on clean quit after world-replacing commands (`new_game`, `succeed_life`, `possess_npc`, `set_observer_mode`, `finalize_sandbox_death`) AND after mutating/advancing seasons via `post` on the default world (`hasLoadedWorld == false`).

---

## 2. Rejected False Positives & Write-Lock Exclusions (`6` Raw IDs)

| Raw ID | Verdict | Exact Live Code & Policy Proof |
|---|---|---|
| `R8_H12-P2-8` | **REJECTED `[FP]`** | `v2/AGENTS.md` §2 explicitly locks `lz4_flex` everywhere and forbids `flate2` in `v2/` (and `soak_runner_metrics.rs:117` documents this deliberately). LZ4 output is strictly larger / more conservative than gzip against the `< 25600` byte budget, so it cannot cause a false soak pass (same ruling as Round 7 `R7_H12-P3-05`). |
| `R8-N14-11` | **REJECTED `[FP]`** | Claims `v2/tools/compare_preview.py` (875 LOC) violates a `<= 600` Python LOC cap. Verified `v2/tools/v2_check.py:45-64,180-198` (`SIZE_EXTS = {".rs", ".ts", ".tsx", ".css"}` + `v2/apps/desktop/src/*.js`; `SOFT_LOC_LIMIT = 800`, `HARD_LOC_LIMIT = 1200`) and `v2/AGENTS.md` §3: **no LOC cap applies to `.py` files**. Functional bugs in `compare_preview.py` ARE accepted in `RC15-6-23`. |
| `R8-N14-12` | **REJECTED `[FP]` / `[EXCL]`** | Same `.py` LOC proof as `R8-N14-11` for `compare_v1_v2.py` (864L), `export_inventories.py` (1111L), and `run_mutation_gate.py` (1021L) — PLUS `v2/tools/run_mutation_gate.py` is explicitly **write-locked** in `v2/tools/v2_check.py:76` (`LOCKED_PATTERNS`). |
| `R8_H14-P3-11` | **REJECTED `[EXCL]`** | `v2/tools/run_rust_mutation_gate.py:493-506` is explicitly **write-locked** in `v2/tools/v2_check.py:77` (`LOCKED_PATTERNS`) and cannot be edited without `ALLOW_LOCK_EDIT=1`. |
| `R8_H14-P3-12` | **REJECTED `[FP]`** | Duplicate of `R8-N14-11` (`compare_preview.py` 875 LOC; no `.py` LOC cap in `v2_check.py` / `v2/AGENTS.md`). |
| `R8_H14-P3-13` | **REJECTED `[FP]` / `[EXCL]`** | Duplicate of `R8-N14-12` (`compare_v1_v2.py`, `export_inventories.py`, write-locked `run_mutation_gate.py`; no `.py` LOC cap in `v2_check.py` / `v2/AGENTS.md`). |

---

## 3. Cross-Cutting Report 1-Owner Partition (`R8_C02`, `R8_C03`, `R8_C04`)

| Report | Exact 1-Owner Split | Board Lock |
|---|---|---|
| **`R8_C02.md`** (`33`) | **M3 owns all 33** (`5A`: 22 anchors + 5 merged; `5B`: 5 anchors; `5C`: 1 merged `P3-06`). M1 provides lower-crate producers via `IC-W15-M1-C02A/B/C`. | `#293` / `#297` / `#299` |
| **`R8_C03.md`** (`13`) | **M3 owns 6:** `P1-1`, `P1-3`, `P2-2`, `P3-1` (`world_misc_search.rs:517` + `helpers_player.rs:419`), `P3-2`, `P3-4`. **M2 owns 6:** `P1-2`, `P1-4`, `P1-5`, `P2-1`, `P2-3`, `P2-4`. **M1 (`1B`) owns 1:** `P3-3` (`save_world.rs`). | `#295` / `#296` / `#297` |
| **`R8_C04.md`** (`14`) | **M3 owns 5:** `C04-02`, `C04-05`, `C04-09`, `C04-10`, `C04-12`. **M4 owns 8:** `C04-01`, `C04-03`, `C04-04`, `C04-06`, `C04-07`, `C04-08`, `C04-11`, `C04-13`. **M1 (`1A`) owns 1:** `C04-14` (`sim-api/src/settings.rs`). | `#292` / `#297` / `#299` |

---

## 4. Locked Cross-Crate & M3-Internal Contracts (`IC-W15-*`)

### 4.1 Cross-Crate Contracts Involving M3 (All Locked on Board)

| Contract ID | Producer -> Consumer | Board Lock | Binding Specification |
|---|---|---|---|
| **`IC-W15-M1-C02A`** | M1 (`1A`) -> M3 (`5A`) + M4 (`8B`) | `#293/#294/#297` | `1A` adds `#[serde(default)] #[ts(optional = nullable)] pub burn_life: Option<bool>` on `Command::AttemptBreakthrough` (`sim-api/src/command.rs:161-166`) + regenerates `@ttd/bridge-types`. `5A` consumes `burn_life` in `turn_cult_bt.rs` (preserving legacy `extras["burn_life_retry"]` compatibility for existing unit tests). |
| **`IC-W15-M1-C02B`** | M1 (`2A`) -> M3 (`5A`) | `#293/#297` | `2A` implements `LinhCan::awakening_pass(&mut self, gd, rng) -> Vec<String>` + `to_json()` in `sim-rules/src/character/linh_can.rs` (matching oracle `linh_can.gd:336-346`). `5A` invokes it in `turn_cult_bt.rs` on player realm breakthrough when holding Cap #24. |
| **`IC-W15-M1-C02C`** | M1 (`1A`) -> M3 (`5A`) | `#293/#297/#299` | `1A` adds `#[serde(default)] #[ts(optional = nullable)] pub variant_elem: Option<String>` on `Command::RefiningOp` + regenerates `@ttd/bridge-types`. `5A` validates `can_converge_variant` in `actions/refining.rs` custom forge (`RC15-5A-69`). |
| **`IC-W15-M1-SETTINGS`** | M1 (`1A`) -> M3 (`6`) + M4 (`8A`) | `#297/#299` | `1A` adds 7 ADR-0007-pure `#[serde(default)]` fields to `SettingsView`/`SettingsPatch` (`letter_hotkeys: true`, `vsync: true`, `fight_speed: 1.0`, `fight_auto_pace: true`, `spirit_stone_format: "plain"`, `new_player_hints: true`, `quiet_season_mode: "toast"`). `6` mirrors them cleanly in `settings-store.ts` (`sanitizeDesktopSettings` + `buildDefaultDesktopSettings` + `buildSimSettingsPatch`, `RC15-6-16`). |
| **`IC-W15-M1-BOUNDARY`** | M1 (`1B`/`2A`) <-> M3 (`5A`/`5C`) | `#296/#297` | `1B` exclusively owns `v2/crates/sim-session/tests/adversarial_fuzz.rs`. `5A` updates `actions/turn_cult_manuals.rs:421` to `cong_phap::technique_entry_with_gd` when `ctx.game_data` is `Some`. `5C` updates `views/fight_compile_sheet.rs:646` from `as i64` to `sim_core::gmath::floori(pre_sheet.total("artifact_slots"))`. |
| **`IC-W15-M2-03`** | M2 (`3A`) -> M3 (`5A`/`5B`) | `#295/#297` | `sim_world::auctions::cleanup_for_detach(db, person_id) -> i64` signature stays unchanged; `5A` `actions/turn_cult_death.rs:114` also guards non-upkept GPs cleanly. |
| **`IC-W15-M2-04`** | M2 (`3B`) -> M3 (`5B`) | `#295/#297` | `RatingBgService::restore_pending_batch` clears `active_ratings`; `3B` adds `hydrate_active_ratings_from_db(&mut self, db)`. `5B` (`ticker/runtime.rs`) calls `rating_service.configure_from_gd(gd)` in `ensure_gd_caches` and `hydrate_active_ratings_from_db(db)` in `hydrate_after_load`. |
| **`IC-W15-M2-05`** | M2 (`3B`) -> M3 (`5B`) | `#295/#297` | `3B` logs `"tick_death"` and `"tick_duel_kill"` events into `db.events`; confirmed `5B` `ticker/mod.rs:651` (`collect_new_event_ids`) captures all `(year, season)` events for `S10b`. |
| **`IC-W15-M2-06`** | M2 (`3B`/`4A`/`4B`) <-> M3 (`5A`/`5B`) | `#295/#297` | `4A` reconciles `ActorClaims` from `w_npc_arcs["actor_claims"]` unconditionally on every `S8` prepass; `4B` adds `resolve_player_tournament_challenge_with_claims(db, Option<&mut ActorClaims>, ...)`. `5A` threads `claims: Option<&mut ActorClaims>` on `ActionCtx` (`actions/mod.rs`, `host_commands.rs`) and passes it in `actions/world_misc_ops.rs:435`. |
| **`IC-W15-M2-07`** | M2 (`3B`) -> M3 (`5A`) | `#295/#297` | `apply_sect_lever` signature preserved (`dial_bias` persisted, `active` check, `compact_keeper` `expansion <= 1`); `5A` `sects_politics.rs:468` makes debit atomic. |
| **`IC-W15-M3-01`** | M2 (`4B`) -> M3 (`5B`) | `#297/#298` | `4B` (`arcs.rs`, `arcs_store.rs`) stamps `"fallback_reason"` (`"timeout"` / `"actor_dead"` / `"actor_missing"`) on `"FALLBACK_RESOLVED"` arcs and persists lifetime `"closed_total"` + `"fallback_timeout_total"` in `w_npc_arcs`. `5B` (`soak_runner_eval.rs`, `ticker/helpers_cycles.rs`) reads lifetime counters (fallback filtered strictly by `fallback_reason == "timeout"`) and marks possessed closures `"actor_possessed"`. |
| **`IC-W15-M3-02`** | M1 (`1B`) <-> M3 (`5B`) | `#297/#299` | Keep TTD2 v1 `Sha256(compressed)` wire format unchanged (`napi-steam` / `save-slots.ts` / write-locked tests). `5B` (`save.rs`) validates `meta.schema_version == 1` in `decompress_and_verify_ttd2` and adds `meta.year` parity in `decode_ttd2`; `1B` (`save_world.rs`) cross-checks `meta.{year, season, seed}` against the authenticated payload. |
| **`IC-W15-M3-03`** | M1 (`1B`) <-> M3 (`5A`/`5B`) | `#297/#299` | `1B` appends `#[serde(default)] pub active_diagram_preset: String` and `#[serde(default)] pub next_fight_seq: u32` on `SessionState` (`save_sparse_session.rs` indices 39–40, backward-compat with 37/39-element saves). `5A` (`host.rs`, `host_io.rs`) and `5B` (`lifecycle.rs:handle_save_to_slot`) sync both fields on save/load (defaults `"default"` and `1`). |
| **`IC-W15-M4-01`** | M1 (`1A`) + M3 (`5C`) -> M4 (`8C`) | `#294/#296/#297` | `1A` adds `charges`, `max_charges`, `appraised_lt`, `lost`, `planted`, `is_bt`, `tier` on `ItemCardDto`. `5C` (`views/character_inventory.rs`) populates all 7 fields cleanly. |
| **`IC-W15-M4-02`** | M1 (`1A`) + M3 (`5C`) -> M4 (`8B`) | `#294/#296/#297` | `1A` adds `SealableArtDto { id, name }` + `sealable_arts` on `RefiningDetailView` & `TalismanDetailView`, plus `affix_count: u32` on `RefiningItemDto`. `5C` (`views/craft_abode_workshop.rs`, `views/craft_abode.rs`) populates `sealable_arts` from `collect_known_art_ids(&p)` filtered by `sim_rules::crafting::talismans::is_sealable_art`. |
| **`IC-W15-M4-03`** | M1 (`1A`) + M3 (`5C`) -> M4 (`8C`) | `#294/#296/#297` | `1A` adds `place_id`/`place_name` on `MarketShowcaseLotDto` and `claim_box_here_count`/`claim_box_place_ids` on `AuctionDetailView`. `5C` (`views/world_market.rs`, `views/craft_abode_auction.rs`) populates host venue & per-venue claim counts (`claim:<loc>:<pid>` + legacy `claim:<pid>`). |
| **`IC-W15-M4-04`** | M1 (`1A`) + M3 (`5C`) -> M4 (`8C`) | `#294/#296/#297` | `1A` adds `player_contribution`, `player_standing` on `SectView` and `compact_breach`, `sect_kind` on `SectWarDto`. `5C` (`views/world.rs`) populates all 4 fields and caps `SectLeverDto.max` for `expansion` on `compact_keeper` sects to `1.0`. |
| **`IC-W15-M4-05`** | M1 (`1A`) + M3 (`5C`/`5A`) -> M4 (`8C`) | `#294/#296/#297` | `1A` adds `place_id`, `owner_player_id`, `founder_sect_id` on `GreatProjectSummaryDto`. `5C` (`views/world.rs`) populates them and emits canonical building `kind` (`ProvinceBuildingDto.id` without `#idx` mismatch); `5A` (`actions/abode_formations.rs:342`) also strips any `#idx` suffix defensively. |
| **`IC-W15-M4-06`** | M1 (`1A`) + M3 (`5C`) -> M4 (`8A`/`8B`/`8C`) | `#294/#296/#297` | `1A` adds `target_sect_id`, `has_conflicting_pin` on `TieRowDto`. `5C` populates them, fixes `views/craft_abode.rs:420` formation `max_level = skill + 1 + cap15`, removes `it.bound` & dead `"beast_core"|"core"` in `views/craft_abode.rs:660-690`, dedups `(board_id, offer_id)` in `views/story.rs:250-355`, filters `!p.is_beast` in `views/craft_abode_extra.rs:301`, and computes monotonic `total_events_count` via `db.events.next_id().saturating_sub(1).max(db.events.len() as u32)` in `views/observer_god.rs:599`. |
| **`IC-W15-M4-07`** | M3 (`6`) <-> M4 (`8A`) | `#294/#297` | `6` defaults `window_mode: "fullscreen"` & `audio_{master,sfx,ui}: 80` in `settings-store.ts`, fixes `sim-control.js:110` `patch:` -> `settings:`, and updates `test-desktop-persistence.mjs:309`. `8A` mirrors fullscreen default & syncs desktop IPC settings cache. |

### 4.2 M3-Internal Sub-Lane Contracts (Zero Shared Files Across `5A`/`5B`/`5C`)

- **`IC-W15-M3-INT-01` (`5B` -> `5A`/`5C`, Map Knowledge & `person.visited`):** `5B` exports `pub(crate) fn mark_person_visited_and_known(db: &mut WorldDb, session: &mut SessionState, pid: PersonId, place_id: &str)` in `ticker/helpers.rs`, seeds initial `MapKnowledge.start` + `p.visited` in `worldgen_player.rs`, and calls it on travel completion in `ticker/{turn_verbs,helpers}.rs`. `5A` calls it on `teleport`, `blink`, `open_abode`, and `op_search_impl` (seeding baseline first if empty on synthetic fixtures). `5C` (`views/mod.rs`) keeps `is_place_visible` consistent so search discovery never collapses pins.
- **`IC-W15-M3-INT-02` (`5A` <-> `5B`, Home Works & Natal Attunement):** `5A` exports `pub(crate) fn home_work_eff_level(db: &WorldDb, pid: PersonId, work_id: &str) -> i64` in `actions/refining_quotes.rs` (re-exported via `actions::refining`) enforcing `at_home`, `!left`, `!dormant`; `5A` (`refining_talisman_guards.rs`) stamps `natal_attuned_this_season` on `attune_natal`. `5B` calls `home_work_eff_level(..., "talisman_altar")` in `ticker/turn_verbs_craft.rs` and enforces Cap #3 x2 / attunement-skip / pause / sever in `ticker/helpers_player.rs`.
- **`IC-W15-M3-INT-03` (`5C` -> `5A`, `FightCompileCtx` Pure Arena & Tribulation):** `5C` adds `#[serde(default)]` / `Default`-safe `pub pure_arena: bool`, `pub exclude_belt_pills: bool`, and `pub prep_preset_override: Option<&'a str>` to `FightCompileCtx` (`views/fight_compile_slots.rs`), honoring them in `fight_compile_{loadout,extra,talismans,phu_bao}.rs`. `5A` passes `pure_arena: true` for tournaments (`world_misc_ops.rs`) and `exclude_belt_pills: true, prep_preset_override: Some("foreseen")` for tribulations (`turn_cult_trib.rs`).
- **`IC-W15-M3-INT-04` (`5B` -> `5A`, Monotonic `bump_state_revision` & `NewGame` Ordering):** `5B` exports `pub(crate) fn bump_state_revision(db: &mut WorldDb)` in `ticker/helpers.rs` (called on season end, lifecycle transitions, and Divine Checkpoint commit/rollback with `max(prev, restored) + 1`). `5B` (`lifecycle.rs`, `soak_runner.rs`) sets `host.session = session` BEFORE `host.install_world_state(...)`, and `5A` (`host.rs::reset_transient_host_state`) defensively clears `self.session.rating_pending = Default::default()`.

---

## 5. Strictly File-Disjoint Wave 15 Sub-Lane Manifest & v1 Test Migration (`M18–M20`)

> **Zero-Overlap Invariant:** `files(5A) ∩ files(5B) ∩ files(5C) ∩ files(6) == ∅`. None intersects M1 (`save_sparse*.rs`, `save_world.rs`, `tests/adversarial_fuzz.rs`, `tests/wave14_save_codec_tests.rs`), untouched `sim-session/src/lib.rs`, or write-locked `v2/tools/{v2_check*.py,oracle_diff.py,run_mutation_gate.py,run_rust_mutation_gate.py}`.

### 5.1 v1 Historical Test Migration Allocation (`R8_T01` Clusters `M18–M20`, `36` v1 Suites)

| Cluster | Assigned Sub-Lane | Exact v2 Test File Path (`<= 780` LOC, pure LF) | Source v1 Suites | Est. LOC |
|---|---|---|---:|---:|
| **`M18`** | **`5C`** | `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` | 13 (`achievements_{rules,,query}`, `one_life_*`, `codex_knowledge`, `karmic_rules`, `playthrough_modes`, `succession_flow`, `rebirth_recognition`, `achievements_{milestones,session}_integration`, `world_chronicle_and_ascension_checks`) | ~660 |
| **`M19`** | **`5B`** | `v2/crates/sim-session/tests/v1_migrated_observer_invariance_and_succession.rs` | 9 (`observer_readonly_isolation`, `sandbox_isolation`, `observer_{speed_invariance,lifecycle}`, `possess_{detach_roundtrip,validation}`, `succession_escrow_and_legacy`, `succession_and_save_roundtrip`, `save_load_hardening`) | ~660 |
| **`M20`** | **`5A`** | `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` | 14 (`time_and_turn_hardening`, `plant_plan_and_retreat_until_ripe`, `world_builder`, `world_generator_history`, `cast_builds`, `world_gen_admission`, `progression_edges_{npc_fate,co_duyen}`, `session_and_world_regressions`, `discovery`, `travel{_grid,}`, `beast_power_mult_by_realm`, `tribulation_run`) | ~680 |

### 5.2 Exclusive Writable File Lists by Sub-Lane

- **Sub-Lane `5A` (`sim-session` Actions & Host):**
  - `v2/crates/sim-session/src/host.rs`
  - `v2/crates/sim-session/src/host_commands.rs`
  - `v2/crates/sim-session/src/host_frontend.rs`
  - `v2/crates/sim-session/src/host_hash.rs`
  - `v2/crates/sim-session/src/host_hash_records.rs` *(new private submodule loaded via `#[path = "host_hash_records.rs"] mod host_hash_records;` inside `host_hash.rs` to stay `<= 780` LOC without editing `lib.rs`)*
  - `v2/crates/sim-session/src/host_io.rs`
  - `v2/crates/sim-session/src/host_turn_verbs.rs`
  - `v2/crates/sim-session/src/host_tests.rs`
  - `v2/crates/sim-session/src/actions/**` (all 50 files under `src/actions/`)
  - `v2/crates/sim-session/tests/action_vectors_oracle.rs`
  - `v2/crates/sim-session/tests/wave7a1_combat_trib_dao.rs`
  - `v2/crates/sim-session/tests/wave7a2_story_quests_prose.rs`
  - `v2/crates/sim-session/tests/wave14_5a_actions_host.rs`
  - `v2/crates/sim-session/tests/wave14_5a_cult_dao.rs`
  - `v2/crates/sim-session/tests/wave14_5a_refining.rs`
  - `v2/crates/sim-session/tests/wave14_5a_refining_b.rs`
  - `v2/crates/sim-session/tests/wave14_5a_refining_c.rs`
  - `v2/crates/sim-session/tests/wave14_5a_world_sect.rs`
  - `v2/crates/sim-session/tests/wave14_5a_world_sect_b.rs`
  - `v2/crates/sim-session/tests/wave14_5a_world_sect_c.rs`
  - `v2/crates/sim-session/tests/wave15_5a_host_guards.rs` *(new)*
  - `v2/crates/sim-session/tests/wave15_5a_combat_craft.rs` *(new)*
  - `v2/crates/sim-session/tests/wave15_5a_world_abode.rs` *(new)*
  - `v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs` *(new, `M20`)*
- **Sub-Lane `5B` (`sim-session` Worldgen, Ticker, Lifecycle, God Mode, Soak, Save):**
  - `v2/crates/sim-session/src/worldgen.rs`
  - `v2/crates/sim-session/src/worldgen_cast_builds.rs`
  - `v2/crates/sim-session/src/worldgen_cast_helpers.rs`
  - `v2/crates/sim-session/src/worldgen_history.rs`
  - `v2/crates/sim-session/src/worldgen_history_events.rs`
  - `v2/crates/sim-session/src/worldgen_links.rs`
  - `v2/crates/sim-session/src/worldgen_npc_builds.rs`
  - `v2/crates/sim-session/src/worldgen_player.rs`
  - `v2/crates/sim-session/src/worldgen_relics.rs`
  - `v2/crates/sim-session/src/worldgen_sites.rs`
  - `v2/crates/sim-session/src/worldgen_topo.rs`
  - `v2/crates/sim-session/src/ticker/**` (all 8 files under `src/ticker/`)
  - `v2/crates/sim-session/src/lifecycle.rs`
  - `v2/crates/sim-session/src/god_mode/**` (all 9 files under `src/god_mode/`)
  - `v2/crates/sim-session/src/soak_runner.rs`
  - `v2/crates/sim-session/src/soak_runner_eval.rs`
  - `v2/crates/sim-session/src/soak_runner_metrics.rs`
  - `v2/crates/sim-session/src/soak_runner_ratings.rs`
  - `v2/crates/sim-session/src/step_replay.rs`
  - `v2/crates/sim-session/src/save.rs`
  - `v2/crates/sim-session/tests/god_mode_rollback.rs`
  - `v2/crates/sim-session/tests/lifecycle_saves.rs`
  - `v2/crates/sim-session/tests/soak_35_checks.rs`
  - `v2/crates/sim-session/tests/step_replay_oracle.rs`
  - `v2/crates/sim-session/tests/wave13_rc6_05_5b_core.rs`
  - `v2/crates/sim-session/tests/wave13_rc6_05_5b_ticker.rs`
  - `v2/crates/sim-session/tests/wave13_rc6_05_5b_world.rs`
  - `v2/crates/sim-session/tests/wave14_5b_god_lifecycle.rs`
  - `v2/crates/sim-session/tests/wave14_5b_lifecycle.rs`
  - `v2/crates/sim-session/tests/wave14_5b_soak_ticker.rs`
  - `v2/crates/sim-session/tests/wave14_5b_worldgen.rs`
  - `v2/crates/sim-session/tests/wave15_5b_lifecycle_god.rs` *(new)*
  - `v2/crates/sim-session/tests/wave15_5b_ratings_worldgen.rs` *(new)*
  - `v2/crates/sim-session/tests/v1_migrated_observer_invariance_and_succession.rs` *(new, `M19`)*
- **Sub-Lane `5C` (`sim-session` Views & Fight Compile):**
  - `v2/crates/sim-session/src/host_dispatch.rs`
  - `v2/crates/sim-session/src/host_views.rs`
  - `v2/crates/sim-session/src/views/**` (all 40 files under `src/views/`)
  - `v2/crates/sim-session/tests/market_view_regression.rs`
  - `v2/crates/sim-session/tests/wave3_prebarrier_views.rs`
  - `v2/crates/sim-session/tests/wave14_5c_fight_compile.rs`
  - `v2/crates/sim-session/tests/wave14_5c_views_contracts.rs`
  - `v2/crates/sim-session/tests/wave14_5c_views_fight.rs`
  - `v2/crates/sim-session/tests/wave14_5c_views_p2p3.rs`
  - `v2/crates/sim-session/tests/wave15_5c_views_fog.rs` *(new)*
  - `v2/crates/sim-session/tests/wave15_5c_fight_compile.rs` *(new)*
  - `v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs` *(new, `M18`)*
- **Sub-Lane `6` (`v2/edge`, `v2/apps/desktop`, non-locked `v2/tools`):**
  - `v2/edge/napi-steam/src/lib.rs`
  - `v2/edge/sim-cli/src/main.rs`
  - `v2/edge/sim-cli/src/soak_cmd.rs`
  - `v2/apps/desktop/src/main/index.ts`
  - `v2/apps/desktop/src/main/ipc-handlers.ts`
  - `v2/apps/desktop/src/main/save-slots.ts`
  - `v2/apps/desktop/src/main/security.ts`
  - `v2/apps/desktop/src/main/settings-store.ts`
  - `v2/apps/desktop/src/main/sim-broker.ts`
  - `v2/apps/desktop/src/main/sim-control.js`
  - `v2/apps/desktop/src/main/sim-persistence.js`
  - `v2/apps/desktop/src/main/sim-process.js`
  - `v2/apps/desktop/src/main/sim-protocol.js`
  - `v2/apps/desktop/src/main/steam-controller.ts`
  - `v2/apps/desktop/scripts/measure_desktop_rss.mjs`
  - `v2/apps/desktop/scripts/pack-dir.mjs`
  - `v2/apps/desktop/scripts/release-rss-check.mjs`
  - `v2/apps/desktop/scripts/test-desktop-persistence.mjs`
  - `v2/tools/compare_gates.py`
  - `v2/tools/compare_preview.py`
  - `v2/tools/export_combat_oracle.gd`
  - `v2/tools/tests/test_compare_gates.py`

---

## 6. Sub-Lane `5A` Blueprint — `sim-session` Actions & Host (`69` RCs: `2` P0, `13` P1, `39` P2, `15` P3)

> **Cross-Lane Obligations Included in `5A`:** Consume `IC-W15-M1-C02A` (`burn_life`), `IC-W15-M1-C02B` (`LinhCan::awakening_pass`), `IC-W15-M1-C02C` (`variant_elem`), `IC-W15-M1-BOUNDARY` (`actions/turn_cult_manuals.rs:421` `technique_entry_with_gd`), `IC-W15-M2-03` (`turn_cult_death.rs:114` `upkept` GP guard), `IC-W15-M2-06` (`ActionCtx.claims` -> `resolve_player_tournament_challenge_with_claims`), `IC-W15-M3-03` (`SessionState.{active_diagram_preset,next_fight_seq}` sync in `host.rs`/`host_io.rs`), `IC-W15-M4-05` (`abode_formations.rs:342` `#idx` strip), `IC-W15-M3-INT-01/02/03/04`, plus v1 test migration cluster **`M20`** (`v2/crates/sim-session/tests/v1_migrated_time_turn_worldgen_and_regressions.rs`, `<= 780` LOC).

### 6.1 `5A` P0 Root Causes (`2`)

#### `RC15-5A-01` `[P0]` `[REGRESSION]` — Mutual modal deadlock across `pending_event` × `{pending_tribulation_reward, pending_mercy, pending_perk_offer, pending_way_glimpse}`
- **Sources:** `R8_H11-P0-1`
- **Locations:** `v2/crates/sim-session/src/actions/mod.rs:489-536,579-610`, `v2/crates/sim-session/src/actions/story.rs:165-204,330-425`, `v2/crates/sim-session/src/actions/turn_cult_items.rs:561`
- **Why it happened:** Wave 14 `RC14-5A-01` introduced `command_guard_class`, letting all 5 modal-closing commands (`ResolveEventChoice`, `ChooseTribulationReward`, `ChooseMercy`, `CommitPerk`, `WayApply`) fall through `_ => GuardClass::SeasonSpending`. Simultaneously, `UseItem` was placed in `GuardClass::ZeroTimeLoadout`, so using a `dao_glimpse_slip` while any `pending_event` or `pending_mercy` is active populates `pending_way_glimpse` — and an event choice in `story.rs:165-204,420-421` can yield `mercy_offer`/`perk_offer`/`pending_dao_glimpse` while chaining a `wait_seasons <= 0` stage event. Once two modals coexist, `event_waiting` blocks closing the secondary modal while the secondary modal blocks `ResolveEventChoice`, permanently locking `PassSeason` and `SetObserverMode(detach=true)`.
- **Sibling sweep:** Checked `host_commands.rs:464-510` (`pending_blocker_kind` vs `pending_blocker_reply` — folded into `RC15-5A-60`), `actions/observer.rs:88-105` (detach modal checks), and `actions/turn_cult_items.rs:540-570` (`apply_dao_glimpse_slip`).
- **Structural fix design:** (1) Add `GuardClass::ModalCloser` (or enforce strict precedence matching v1 `game_session.gd:1075-1093`: `life_over > pending_perk_offer > pending_way_glimpse > pending_tribulation_reward > pending_mercy > pending_event`) so the highest-priority open modal's closer ALWAYS passes `guard_wave3_command` even when a lower-priority modal is also queued. (2) In `apply_dao_glimpse_slip` (`turn_cult_items.rs:561`), refuse `event_waiting`/`mercy_waiting` when `pending_event` or `pending_mercy` is open so a zero-time item cannot open a competing modal. (3) In `story.rs:420-421`, defer chaining a `wait_seasons <= 0` follow-up event if a higher-priority modal (`mercy`/`perk`/`way_glimpse`) was just opened (drain on modal close via `drain_pending_breakthrough_followup`).
- **Writable files:** `src/actions/mod.rs`, `src/actions/story.rs`, `src/actions/turn_cult_items.rs`, `tests/wave15_5a_host_guards.rs`
- **Mandatory Regression Test (`wave15_5a_host_guards.rs`):** (a) With `pending_event` active, assert `UseItem(dao_glimpse_slip)` refuses cleanly; (b) synthesize coexisting `pending_event` + `pending_way_glimpse` / `pending_perk_offer` / `pending_mercy` / `pending_tribulation_reward`, assert the highest-priority modal closer succeeds and clears sequentially down to normal play with zero deadlock.

#### `RC15-5A-02` `[P0]` `[PRE-EXISTING]` — Mortal -> reversible `SetObserverMode(true, false)` -> `SetStorytellerRules("sandbox", bypass_caps=true)` -> resume mortal with `cheated == false`
- **Sources:** `R8_H11-P0-2`
- **Locations:** `v2/crates/sim-session/src/actions/observer.rs:75-186,336-368`, `v2/crates/sim-session/src/actions/mod.rs:489-493`
- **Why it happened:** `SetObserverMode { enabled: true, detach: false }` (used by `GameMenuOverlay.tsx:352` and `ObserverJournalOverlay.tsx:239`) sets `*ctx.observer_mode = true` while keeping the living mortal `session.player_id` embodied. `set_storyteller_rules` checked `let is_observer = *ctx.observer_mode || ctx.session.playthrough_mode == "observer"`, letting an embodied mortal toggle observer mode on, set `preset = "sandbox"` + `bypass_caps = true` (or arbitrary multipliers) bypassing BOTH `forbidden_in_mortal` AND `ctx.session.cheated = true`, and then toggle observer mode off to resume mortal play untainted.
- **Sibling sweep:** Audited all `*ctx.observer_mode` checks in `actions/observer.rs`, `actions/mod.rs`, `host.rs:441`, and `host_commands.rs:35` (found `SimHost::step`/`PassSeason` dead-player sibling in `RC15-5A-10`).
- **Structural fix design:** In `actions/observer.rs:336-368`, redefine `is_detached_observer = ctx.session.player_id.is_empty() && (*ctx.observer_mode || ctx.session.playthrough_mode == "observer")`! Any embodied mortal (`!player_id.is_empty() && playthrough_mode != "sandbox"`) is ALWAYS subject to `forbidden_in_mortal` for `sandbox`/`bypass_caps` AND ALWAYS latches `ctx.session.cheated = true` on post-Year-1 or custom overrides regardless of temporary `*ctx.observer_mode`. Also, in `set_observer_mode(enabled=false, detach=false)`, if `w_storyteller_rules["bypass_caps"] == true` or `playthrough_mode == "sandbox"`, latch `session.cheated = true` and `playthrough_mode = "sandbox"` so no legacy/imported state can ever resume untainted mortal play under `bypass_caps`.
- **Writable files:** `src/actions/observer.rs`, `tests/wave15_5a_host_guards.rs`
- **Mandatory Regression Test (`wave15_5a_host_guards.rs`):** Living mortal (`cheated == false`) calls `SetObserverMode(true, false)` -> `SetStorytellerRules("sandbox", {bypass_caps: "true"})` -> MUST return `forbidden_in_mortal`; calling `SetStorytellerRules("turbulent_jianghu", {arc_tempo_mult: "2.0"})` while temporarily in observer view MUST set `session.cheated == true` and persist after `SetObserverMode(false, false)`. Detached observer (`detach: true`, `player_id.is_empty()`) CAN still set `sandbox` rules freely.

### 6.2 `5A` P1 Root Causes (`13`)

#### `RC15-5A-03` `[P1]` `[REGRESSION]` — `command_guard_class` stale op names & inverse modal split (`take_residence`, `apply_plant_plan`, `set_talisman_guard`)
- **Sources:** `R8_C11-P1-01`, `R8_H11-P1-2`, `R8_C11-P2-01`
- **Locations:** `v2/crates/sim-session/src/actions/mod.rs:500-536`, `src/actions/abode_beasts.rs:48-60`, `src/actions/refining.rs:133-155`, `src/actions/economy.rs:495-505`
- **Why it happened:** Wave 14 `RC14-5A-01` listed non-existent verb strings (`"sleep"`, `"harvest_herb"`, `"plant_herb"`, `"slot"`, `"unslot"`, `"unslot_phu_bao"`, `"set_phu_bao_safety"`, `"set_phu_bao_auto_arm"`) instead of the actual dispatched op strings (`"abode_sleep"`, `"harvest_and_replant"`, `"unslot_talisman"`, `"set_phu_bao_safety_latch"`, `"set_phu_bao_blind_auto_arm"`, `CraftAction("slot_talisman"|"plant")`), blocking legal prep/abode ops under pending events, while wrongly placing season-spending `"take_residence"` (`1.0` season + rent) and mutating `"apply_plant_plan"` / `"set_talisman_guard"` (blocked under event/mercy in v1 `game_session.gd:7152,5294`) in allow-lists.
- **Sibling sweep:** Cross-checked EVERY string literal in `handle_abode_op`, `handle_talisman_op`, and `handle_craft_action` against `command_guard_class`.
- **Structural fix design:** Align `command_guard_class` 1:1 with live dispatcher op names and v1 `_guard(false)` / `_guard_prep_context()` / `_guard_mutating()`: (a) `ZeroTimeLoadout`: `AbodeOp("abode_sleep" | "harvest_and_replant" | "set_work_order")`, `CraftAction("plant" | "harvest")`; (b) `FightPrep`: `TalismanOp("slot_phu_bao" | "unslot_talisman" | "set_phu_bao_safety_latch" | "set_phu_bao_blind_auto_arm" | "toggle_utility_talisman" | "clear_slot")`, `CraftAction("slot_talisman")`; (c) Move `"take_residence"`, `"apply_plant_plan"`, and `"set_talisman_guard"` strictly to `SeasonSpending` (blocked by `pending_event` and `pending_mercy`).
- **Writable files:** `src/actions/mod.rs`, `tests/wave15_5a_host_guards.rs`
- **Mandatory Regression Test (`wave15_5a_host_guards.rs`):** Under active `pending_event`, assert `AbodeOp("abode_sleep")`, `AbodeOp("harvest_and_replant")`, `TalismanOp("set_phu_bao_safety_latch")`, `TalismanOp("unslot_talisman")`, and `CraftAction("slot_talisman")` pass modal guard, while `AbodeOp("take_residence")`, `AbodeOp("apply_plant_plan")`, and `TalismanOp("set_talisman_guard")` return `event_waiting`.

#### `RC15-5A-04` `[P1]` `[REGRESSION]` — `build_work` `collect_work_materials` consumes bound, equipped, natal, unique, planted, and non-material items
- **Sources:** `R8_C11-P1-02`, `R8_H11-P1-1`
- **Locations:** `v2/crates/sim-session/src/actions/abode_ops.rs:713-765`, `v2/crates/sim-session/src/actions/mod.rs:642-658`
- **Why it happened:** Wave 14 added material consumption to `op_build_work` using only `is_usable_craft_material(it)`, which checks `reserved`/`consigned`/`lost`/`destroyed_year`/`qty`/`linh_thach_khoang` but NEVER checks `kind == "material"`, `bound != Some(true)`, equipped, natal, unique, or planted herb. Because 7/10 works in `assets/data/map_works.json` have no element/resource filter, `build_work` destroys the player's equipped/natal artifacts, breakthrough pills, talismans, or planted herbs.
- **Sibling sweep:** Checked `abode_formations.rs:301` (`collect_formation_materials` — properly checks `bound` and `kind`) and all callers of `is_usable_craft_material` across `actions/`.
- **Structural fix design:** Require `it.kind.as_deref() == Some("material")`, `it.bound != Some(true)`, `it.unique != Some(true)`, `!is_item_equipped(person, iid)`, `person.natal_item_id != Some(iid_str)`, and `!is_planted_herb(it)` inside `collect_work_materials` (and strengthen `is_usable_craft_material` or add `is_spendable_raw_material(person, it)` shared with `collect_formation_materials`).
- **Writable files:** `src/actions/abode_ops.rs`, `src/actions/mod.rs`, `tests/wave15_5a_world_abode.rs`
- **Mandatory Regression Test (`wave15_5a_world_abode.rs`):** Player holding ONLY an equipped rarity-3 natal artifact, a bound rarity-3 pill, a rarity-3 talisman, and a planted herb calls `AbodeOp("build_work", "tended_abode")` -> MUST fail `insufficient_materials` leaving all 4 items intact; adding a real rarity-2 `kind: "material"` stack succeeds and consumes only that material.

#### `RC15-5A-05` `[P1]` `[REGRESSION]` — `sync_person_home_works` deletes formations when re-taking or upgrading a rented residence
- **Sources:** `R8_C11-P1-03`
- **Locations:** `v2/crates/sim-session/src/actions/abode_beasts.rs:340-370`, `v2/crates/sim-session/src/actions/abode_ops.rs:545`, `src/actions/abode_formations.rs`
- **Why it happened:** `formation_build` persists formations into `pl.qi["abode"]["formations"]` only for `kind == "abode"`, leaving `p.formations` as the sole copy for rented residences. Wave 14 `RC14-5A-30` wired `sync_person_home_works` onto `take_residence` (`abode_ops.rs:545`), which unconditionally overwrote `p.formations = None` whenever `pl.kind != Some("abode")`, wiping formations on same-place residence upgrades.
- **Sibling sweep:** Checked all callers of `sync_person_home_works` (`open_abode`, `leave_abode`, `take_residence`, `claim_abode`) and `abode_formations.rs`.
- **Structural fix design:** Persist residence formations per-owner under `pl.qi["layer1"][pid]["formations"]` (or preserve `p.formations` in `sync_person_home_works` when `same_home && pl.kind != Some("abode")`, and sync from `pl.qi["layer1"][pid]["formations"]` when switching places) so same-place upgrades preserve all built formations while moving homes cleanly detaches old-home formations.
- **Writable files:** `src/actions/abode_beasts.rs`, `src/actions/abode_ops.rs`, `src/actions/abode_formations.rs`, `tests/wave15_5a_world_abode.rs`
- **Mandatory Regression Test (`wave15_5a_world_abode.rs`):** Rent grade-1 residence, build a formation (`dia_hoa_dan`), upgrade to grade-2 residence in the same town -> assert `p.formations["dia_hoa_dan"] == 1` is preserved; relocating to a different town clears/switches cleanly.

#### `RC15-5A-06` `[P1]` `[REGRESSION]` — Blink Mark (Cap #21) refuses every place the player walked to
- **Sources:** `R8_C11-P1-04`
- **Locations:** `v2/crates/sim-session/src/actions/world_misc_travel.rs:64,224-234`, `src/actions/abode_ops.rs` (`IC-W15-M3-INT-01`)
- **Why it happened:** Wave 14 added the `if !is_visited` check in `op_blink`, but `p.visited` was only ever written by `op_teleport`, never by walking/traveling (`ticker/turn_verbs.rs`, `ticker/helpers.rs`), `open_abode`, or `worldgen_player.rs`.
- **Sibling sweep:** Grepped `.visited` across all crates — only `world_misc_travel.rs:224` wrote it and `dead_strangers.rs:413` cleared it. Paired with `R8_C13-P1-2` (`MapKnowledge.start`) via `IC-W15-M3-INT-01`.
- **Structural fix design:** Consume `5B`'s `crate::ticker::helpers::mark_person_visited_and_known` (`IC-W15-M3-INT-01`) in `op_teleport`, `op_blink`, `op_open_abode`, and `op_search_impl` (while `5B` calls it in `worldgen_player.rs`, `ticker/turn_verbs.rs`, and `ticker/helpers.rs` on every travel arrival).
- **Writable files:** `src/actions/world_misc_travel.rs`, `src/actions/abode_ops.rs`, `src/actions/world_misc_search.rs`, `tests/wave15_5a_world_abode.rs`
- **Mandatory Regression Test (`wave15_5a_world_abode.rs`):** Player walks to place `B` via `RunTurnVerb(Travel)` (no teleport), walks to `C`, then calls `WorldMiscOp("blink", target=B)` with Cap #21 -> succeeds and moves to `B`; blinking to an unvisited place `D` still refuses `not_visited`.

#### `RC15-5A-07` `[P1]` `[REGRESSION]` — Thiên Xu petition reads/writes `extras["compact_breach"]` instead of typed `SectRecord.compact_breach`
- **Sources:** `R8_C11-P1-05`
- **Locations:** `v2/crates/sim-session/src/actions/world_misc_sect.rs:411,556`
- **Why it happened:** Wave 14 `RC14-5A-11` added the breach gate in `op_petition_thien_xu`, reading/writing `s.extras.get("compact_breach")` even though `SectRecord` has typed `pub compact_breach: Option<f64>` (`sim-data/src/records_entities_item_sect.rs:295`) written by `sim-world/src/sects/wars.rs:462` and read by `politics_relations.rs:192` / `politics_war_ai.rs:158`.
- **Sibling sweep:** Grepped `compact_breach` across all crates; `world_misc_sect.rs:411,556` and `tests/wave14_5a_world_sect_b.rs:242` were the ONLY sites using `extras["compact_breach"]`.
- **Structural fix design:** Read `s.compact_breach.or_else(|| s.extras.get("compact_breach").and_then(Value::as_f64)).unwrap_or(0.0)` and write the updated value to `s.compact_breach = Some(new_br)` (removing any stale `s.extras.shift_remove("compact_breach")`), updating `tests/wave14_5a_world_sect_b.rs:242`.
- **Writable files:** `src/actions/world_misc_sect.rs`, `tests/wave14_5a_world_sect_b.rs`, `tests/wave15_5a_world_abode.rs`
- **Mandatory Regression Test (`wave15_5a_world_abode.rs`):** Set typed `agg.compact_breach = Some(2.0)` (leaving `extras` empty) -> `use_sect_lever_petition_thien_xu` succeeds and writes updated value back to typed `agg.compact_breach` visible to war AI.

#### `RC15-5A-08` `[P1]` `[PRE-EXISTING]` — `host_hash.rs` omits critical mutable typed gameplay fields (recalibrated from `R8_H11-P0-3`)
- **Sources:** `R8_H11-P0-3`, `R8_C11-P2-16`
- **Locations:** `v2/crates/sim-session/src/host_hash.rs:177,225-232,299-657`
- **Why it happened:** `host_hash.rs` was written incrementally against a subset of struct fields; dozens of mutable typed gameplay fields added across Waves 8–14 (and `pending_perk_offer` element contents, `PersonTechRecord.layer`, `EventFollowupRecord.{event_id,root_id,scopes,chain_id}`, `SectRecord.{compact_breach,wars,grudge}`, `ItemRecord.{quality,modifiers,effects,reserve_arts,origin_market,blind_auto_arm}`, `PersonRecord.{lifespan_bonus,level_peak,failed_pills,injured_seasons,fight_meters,cap_used,npc_traits,visited,blink_year,natal_paused,...}`) were never mixed into `recompute_sim_hash`.
- **Sibling sweep:** Full struct-field audit across `SessionState`, `PersonRecord`, `PersonTechRecord`, `PersonDiagramRecord`, `ItemRecord`, `SectRecord`, `GreatProjectRecord`, `AuctionRecord`, `QuestBoardRecord`, `EventFlagRecord`, `EventFollowupRecord`, `RatingRecord`, `PlaceRecord`, `ProvinceRecord`. **CRITICAL ADR-0007/0017 GUARD:** Exclude `frontend`, `playthrough_id`, `rating_mirror_*`, and process-local `__divine_*` keys; keep `host_hash.rs` `<= 780` LOC by extracting record hashers into `src/host_hash_records.rs` via `#[path = "host_hash_records.rs"] mod host_hash_records;` (zero edit to `lib.rs`).
- **Structural fix design:** Hash every mutable gameplay field across all 14 record structs + `SessionState` (`pending_perk_offer` contents, `edge`, `co_duyen_used`, `continue_generation`, `is_heir_life`, `death_reloaded`, `tribulation_enabled`, `pending_meta`, `pending_perk_context`, `epitaph`, `last_death`) deterministically using `host_hash_records.rs`.
- **Writable files:** `src/host_hash.rs`, `src/host_hash_records.rs` *(new)*, `tests/wave15_5a_host_guards.rs`
- **Mandatory Regression Test (`wave15_5a_host_guards.rs`):** Mutate each of 12 previously unhashed fields (`pending_perk_offer[0]`, `p.fight_meters`, `p.npc_traits`, `p.visited`, `p.injured_seasons`, `tech.layer`, `diag.placement`, `item.modifiers`, `item.quality`, `sect.compact_breach`, `gp.owner_player_id`, `followup.event_id`) individually and assert `sim_hash()` changes on every single mutation while remaining identical across save/load roundtrip.

#### `RC15-5A-09` `[P1]` `[PRE-EXISTING]` — `handle_slot_talisman` skips category & realm/tier gates (and `.template` fallback)
- **Sources:** `R8_H11-P1-3`, `R8_C02-P1-07`
- **Locations:** `v2/crates/sim-session/src/actions/economy_craft.rs:495-652`
- **Why it happened:** Original port checked only `gd.crafting_talismans.talismans.get_by_key(template_id).is_some()`, omitting oracle `talismans.gd:2732-2742` checks for `category == "slotted_combat" || dual_use_combat` and `!is_fixed && eff_tier > person.realm_index`. Also read `it.template_id` directly at lines 509, 522, 554 without `item_template_id(it)` fallback (found in sibling sweep 5).
- **Sibling sweep:** Checked `views/fight_compile_talismans.rs:344` (`5C` adds matching defense-in-depth clamp in `RC15-5C-07`) and `actions/economy_craft.rs:509-560`.
- **Structural fix design:** Validate `category == "slotted_combat" || dual_use_combat` (refuse `invalid_talisman_category`) and `!is_fixed && eff_tier > person.realm_index` (refuse `realm_too_low`) before slotting; use `crate::actions::item_template_id(it)` across all item lookups in `handle_slot_talisman`.
- **Writable files:** `src/actions/economy_craft.rs`, `tests/wave15_5a_combat_craft.rs`
- **Mandatory Regression Test (`wave15_5a_combat_craft.rs`):** Realm-0 player slotting Tier-4 `hoa_cau` returns `realm_too_low`; slotting a `fight_prep` or `utility` talisman into combat pouch returns `invalid_talisman_category`; slotting Tier-0 `slotted_combat` talisman succeeds.

#### `RC15-5A-10` `[P1]` `[PRE-EXISTING]` — `SimHost::step` and `PassSeason` omit `!person.alive` and `strict_player_id` guards when `session.life_over == false`
- **Sources:** `R8_H11-P1-4`
- **Locations:** `v2/crates/sim-session/src/host.rs:441-445`, `v2/crates/sim-session/src/host_commands.rs:32-50,484-510`
- **Why it happened:** `guard_wave3_command` (`actions/mod.rs:549-578`) and `handle_run_turn_verb` (`host_turn_verbs.rs:202`) validate `!person.alive` and `strict_player_id`, but `SimHost::step`, `PassSeason`, and `pending_blocker_reply` checked only `self.session.life_over`.
- **Sibling sweep:** Paired with `5B` `detect_blocker` (`RC15-5B-14`) and `5A` `pending_blocker_kind`/`pending_blocker_reply` unification (`RC15-5A-60`).
- **Structural fix design:** Centralize embodied-mortal liveness check in `SimHost::check_embodied_mortal_ready()` called by both `SimHost::step` and `PassSeason` (refusing `no_player` if `strict_player_id` fails and `life_over` if `session.life_over || playthrough_status == "ended" || !person.alive`).
- **Writable files:** `src/host.rs`, `src/host_commands.rs`, `tests/wave15_5a_host_guards.rs`
- **Mandatory Regression Test (`wave15_5a_host_guards.rs`):** With `p.alive = false` and `session.life_over = false`, assert BOTH `host.step()` and `Command::PassSeason` return `life_over` without advancing `year`/`season`; with invalid `session.player_id = "p999999"` and `observer_mode = false`, assert `no_player`.

#### `RC15-5A-11` `[P1]` `[PRE-EXISTING]` — Capability #23 (Burning Life to Break Through) cannot be triggered via `Command::AttemptBreakthrough`
- **Sources:** `R8_C02-P1-05`, `R8_C11-P2-06` (`IC-W15-M1-C02A`)
- **Locations:** `v2/crates/sim-session/src/actions/turn_cult_bt.rs:102,372-383`, `src/actions/mod.rs`
- **Why it happened:** Wave 14 `RC14-5A-18` made Cap #23 opt-in via `working.extras.shift_remove("burn_life_retry")`, but `Command::AttemptBreakthrough` had no `burn_life` parameter, so zero production UI/API callers could ever activate it.
- **Sibling sweep:** Checked `actions/turn_cult_tests.rs:449` (preserve legacy `extras["burn_life_retry"]` fallback alongside the new command field so existing unit tests stay green).
- **Structural fix design:** Consume `burn_life: Option<bool>` added on `Command::AttemptBreakthrough` by M1 `1A` (`IC-W15-M1-C02A`), setting `burn_retry_opt_in = burn_life.unwrap_or(false) || working.extras.shift_remove("burn_life_retry")...`.
- **Writable files:** `src/actions/mod.rs`, `src/actions/turn_cult.rs`, `src/actions/turn_cult_bt.rs`, `tests/wave15_5a_combat_craft.rs`
- **Mandatory Regression Test (`wave15_5a_combat_craft.rs`):** Holder of Cap #23 failing initial pill breakthrough with `Command::AttemptBreakthrough { burn_life: Some(true), .. }` burns lifespan (`age` increases by `burn_cost`), marks `cap_used["23"]`, and executes the retry roll; `burn_life: Some(false)` / `None` does not burn lifespan.

#### `RC15-5A-12` `[P1]` `[PRE-EXISTING]` — Capability #24 (Mutation Awakening) not implemented on player realm breakthrough
- **Sources:** `R8_C02-P1-06` (`IC-W15-M1-C02B`)
- **Locations:** `v2/crates/sim-session/src/actions/turn_cult_bt.rs:431-475`
- **Why it happened:** Original port omitted oracle `_on_breakthrough_succeeded` (`game_session.gd:~9583`) calling `player.linh_can.awakening_pass(gd, rng)` when holding Capability #24.
- **Sibling sweep:** Checked `actions/turn_cult_bt.rs` and `god_mode/ops_npc.rs` (Cap #24 applies to natural breakthrough success in `turn_cult_bt.rs`).
- **Structural fix design:** On `p.realm_index > prev_realm` when `caps.contains(&24)`, parse `LinhCan::from_person(p)`, call M1 `2A`'s `lc.awakening_pass(gd, ctx.rng)` (`IC-W15-M1-C02B`), write updated `p.linh_can = Some(lc.to_json())`, and report any newly awakened variant roots in the breakthrough ack message.
- **Writable files:** `src/actions/turn_cult_bt.rs`, `tests/wave15_5a_combat_craft.rs`
- **Mandatory Regression Test (`wave15_5a_combat_craft.rs`):** Player with Cap #24 and eligible base roots completes a realm breakthrough across deterministic seeds -> assert `linh_can.variants` awakens at least one eligible unowned variant root (and never fires without Cap #24).

#### `RC15-5A-13` `[P1]` `[REGRESSION]` — Armed combat belt pill is never consumed and fires in tribulations
- **Sources:** `R8_C02-P1-01` (`IC-W15-M3-INT-03`)
- **Locations:** `v2/crates/sim-session/src/actions/story_ops.rs:545-576`, `src/actions/world_misc_ops.rs:397`, `src/actions/turn_cult_trib.rs:133`, `src/actions/world_misc.rs:167-197`
- **Why it happened:** Wave 14 wired live fight compilation to read `extras["combat_belt_pill"]`, but no fight-settlement path ever decremented the pill item, cleared the slot when stock hits 0, or added `dan_doc` (unlike v1 `event_resolver.gd:1586` `_settle_combat_belt_pill` & `interaction_service.gd:1445`), and tribulations compiled belt pills unlike v1 `game_session.gd:8903-8925`.
- **Sibling sweep:** Checked all live fight callers in `actions/`: `story_ops.rs` (spar), `story.rs` (event combat), `world_misc_ops.rs` (tournament -> pure arena `RC15-5A-49`), `turn_cult_trib.rs` (tribulation -> `exclude_belt_pills: true` via `IC-W15-M3-INT-03`).
- **Structural fix design:** Add shared helper `settle_combat_belt_pill(db, gd, pid, used_pill_ids_or_fired)` matching v1 `_settle_combat_belt_pill` (consumes 1 unit of each fired belt pill, removes empty stack & clears `combat_belt_pill` if depleted, applies `CharacterRules::add_dan_doc`), call it after spars (`story_ops.rs`) and event fights (`story.rs`), and pass `exclude_belt_pills: true` for tribulations (`turn_cult_trib.rs`) and `pure_arena: true` for tournaments (`world_misc_ops.rs`).
- **Writable files:** `src/actions/story_ops.rs`, `src/actions/story.rs`, `src/actions/turn_cult_trib.rs`, `src/actions/world_misc_ops.rs`, `tests/wave15_5a_combat_craft.rs`
- **Mandatory Regression Test (`wave15_5a_combat_craft.rs`):** Own 1 combat belt pill (`qty = 1`), arm it, run a spar where the pill triggers -> assert pill `qty` drops to 0 / removed, `combat_belt_pill` cleared, and `dan_doc > 0`; run a tribulation with an armed belt pill -> assert pill is NOT compiled into tribulation profile and stays unconsumed.

#### `RC15-5A-14` `[P1]` `[REGRESSION]` — `dia_hoa_dan` counted as Earth-Fire Furnace, `thanh_mac_phu` counted as Spirit-Brush Altar in sealing, and dormant works still count
- **Sources:** `R8_C02-P1-02`, `R8_C02-P3-01` (plus `5A` half of `R8_C02-P1-03`; `IC-W15-M3-INT-02`)
- **Locations:** `v2/crates/sim-session/src/actions/refining_quotes.rs:420-450`, `v2/crates/sim-session/src/actions/refining_sealing.rs:540-549`
- **Why it happened:** `furnace_level_for` took `formations["dia_hoa_dan"].max(home_lv)` even though `dia_hoa_dan` is an alchemy-success formation (`crafting_formations.json`), and `refining_sealing.rs:543` read `formations["thanh_mac_phu"]` (already applied via `StatSheet` `talisman_success`!) instead of layer-1 work `talisman_altar`, while both omitted `dormant` checks (`CaveAbode.eff_level`).
- **Sibling sweep:** Checked `ticker/turn_verbs_craft.rs:358-368` (`5B` `RC15-5B-08`) and `actions/craft_econ_tests{,_b}.rs` (update fixtures that seeded `dia_hoa_dan` instead of `earth_fire_furnace`).
- **Structural fix design:** Export `pub(crate) fn home_work_eff_level(db: &WorldDb, pid: PersonId, work_id: &str) -> i64` in `actions/refining_quotes.rs` (re-exported via `actions::refining`) that enforces `at_home`, reads `pl.qi["layer1"][pid][work_id]`, requires `left != true`, and returns `0` when `work_id` or `w:{work_id}` is listed in `pl.qi["abode"]["dormant"]`. Use it in `furnace_level_for(..., "earth_fire_furnace")` and `refining_sealing.rs` (`"talisman_altar"`), removing `dia_hoa_dan` and `thanh_mac_phu` from those helpers!
- **Writable files:** `src/actions/refining_quotes.rs`, `src/actions/refining.rs`, `src/actions/refining_sealing.rs`, `src/actions/craft_econ_tests.rs`, `src/actions/craft_econ_tests_b.rs`, `tests/wave15_5a_combat_craft.rs`
- **Mandatory Regression Test (`wave15_5a_combat_craft.rs`):** Player with Lv.5 `dia_hoa_dan` and no `earth_fire_furnace` gets `furnace_level_for == 0`; building Lv.3 `earth_fire_furnace` gives `3`, putting it dormant gives `0`; same for `thanh_mac_phu` vs `talisman_altar` in Phù Bảo sealing.

#### `RC15-5A-15` `[P1]` `[REGRESSION]` — Pavilion sanctuary weakens ordinary realm tribulations
- **Sources:** `R8_C02-P1-04`
- **Locations:** `v2/crates/sim-session/src/actions/turn_cult_bt.rs:433`, `v2/crates/sim-session/src/actions/turn_cult_trib.rs:120-124,157-163,253-263`
- **Why it happened:** `turn_cult_bt.rs:433` passed `Some(pavilion_active)` into `run_tribulation_step`, causing ordinary realm tribulations (`ket_dan`, `nguyen_anh`, `hoa_than`) to divide every boss's `m_eff` by `sanctuary_prep_mult` (up to `1.5x`) and add sanctuary rest pulses — whereas oracle `game_session.gd:8899-8990` applies sanctuary mitigation ONLY in `attempt_ascension` (`:9351,9367`), never in `_run_tribulation`.
- **Sibling sweep:** Checked `attempt_ascension_inner` (`turn_cult_trib.rs`) — Ascension retains `prepaid_sanctuary = None` (so sanctuary applies strictly to Ascension).
- **Structural fix design:** Pass `apply_sanctuary: false` (distinct from `prepaid_sanctuary`) from `turn_cult_bt.rs:433` into `run_tribulation_step` so `sanctuary_prep_mult = 1.0` and `computed_bonus_pulses = 0` for ordinary realm tribulations, while `attempt_ascension_inner` preserves full `tinh_that` sanctuary mitigation.
- **Writable files:** `src/actions/turn_cult_bt.rs`, `src/actions/turn_cult_trib.rs`, `tests/wave15_5a_combat_craft.rs`
- **Mandatory Regression Test (`wave15_5a_combat_craft.rs`):** At an active `tinh_that` pavilion, assert ordinary realm tribulation passes `sanctuary_prep_mult == 1.0` and `bonus_rest_pulses == 0`, while Lv110 `AttemptAscension` applies `sanctuary_prep_mult > 1.0`.

### 6.3 `5A` P2 Root Causes (`39`)

- **`RC15-5A-16` `[P2]` `[REGRESSION]` (`R8_C11-P2-02`) — Sect members get free housing at any grade in `op_take_residence`:**
  - *Why:* Wave 14 `RC14-5A-13` set `rent_cost = 0.0` when `is_sect_housing` instead of refusing rental per v1 `game_session.gd:3991` ("Your sect houses you here by your realm; there is nothing to rent.").
  - *Sibling sweep:* Checked `abode_ops.rs:435-445` and `tests/wave14_5a_world_sect.rs` (update W14 test assertion).
  - *Fix:* Return `err("sect_houses_you", "Your sect houses you here by your realm; there is nothing to rent.")` when `is_sect_housing` (`src/actions/abode_ops.rs`, `tests/wave14_5a_world_sect.rs`).
- **`RC15-5A-17` `[P2]` `[PRE-EXISTING]` (`R8_C11-P2-03`) — Active-beast toggle skips cross-realm cap and Cap #17 auto-bench:**
  - *Why:* `beasts_colonies.rs:210` and `economy_herbs.rs:409` both blindly set `b.active_in_combat = Some(val)` without oracle `toggle_beast_active` (`game_session.gd:6426-6480`) checks.
  - *Sibling sweep:* Both toggle entrypoints (`beasts_colonies.rs` & `economy_herbs.rs`) share the defect.
  - *Fix:* Route both through one `set_beast_active_checked(db, pid, bid, active)` enforcing max 1 active higher-realm beast (`cross_realm_beast_cap_reached`) and Cap #17 auto-benching all other active companions when activating (`src/actions/beasts_colonies.rs`, `src/actions/economy_herbs.rs`).
- **`RC15-5A-18` `[P2]` `[REGRESSION]` (`R8_C11-P2-04`, `R8_H11-P2-4`, `R8_C02-P2-18`) — Tribulation swarm losses update `count` without `population`:**
  - *Why:* Wave 14 `apply_tribulation_companion_outcomes` (`turn_cult_rewards.rs:456-468`) read/wrote `"count"` while colony readers (`beasts_colonies.rs:457`, `abode_beasts.rs:116,257`, `fight_compile_gear.rs:125`) prefer `"population"`.
  - *Sibling sweep:* Checked all `"insect_colonies"` writers in `actions/` (`abode_beasts.rs`, `beasts_colonies_ops.rs`, `turn_cult_rewards.rs`).
  - *Fix:* Read `population.or(count)` and write BOTH `"population"` and `"count"` (plus clamped `"deploy_count"`) in `turn_cult_rewards.rs:456-468` (`src/actions/turn_cult_rewards.rs`).
- **`RC15-5A-19` `[P2]` `[PRE-EXISTING]` (`R8_C11-P2-05`) — Bound-artifact discard ignores active quest targets:**
  - *Why:* `turn_cult_manuals.rs:41` only checks item-local `quest_token`/`is_quest_item`/`quest_id` extras, omitting v1 `_is_item_required_by_active_quest` (`game_session.gd:4370`).
  - *Sibling sweep:* Checked `discard_bound_artifact` and `refining_sealing.rs` source-item checks.
  - *Fix:* Scan active `ctx.db.quests` (`status == "active"`) checking `item_id`, `unique_item_id`, `target_item_id`, and stage/slot requirements against `iid_str` before discarding (`src/actions/turn_cult_manuals.rs`).
- **`RC15-5A-20` `[P2]` `[PRE-EXISTING]` (`R8_C11-P2-07`, `R8_C02-P2-07`) — Alchemy allows 4 brews/season (`0.25 * qty`), making Cap #10 redundant:**
  - *Why:* `economy_craft.rs:103` used `0.25 * qty` instead of oracle `craft()` (`game_session.gd:4177-4183`) full-season cost (`1.0`, or `0.5` / 2 brews per season only when holding Capability #10).
  - *Sibling sweep:* Checked `economy_craft.rs` and `actions/mod.rs` for any other `0.25 * qty` craft budget; none other found.
  - *Fix:* Charge `1.0` season per craft (`0.5` per craft / up to 2 per season when `person_capabilities(p).contains(&10)`, rejecting `qty > 1` without Cap #10 or `qty > 2` with Cap #10) (`src/actions/economy_craft.rs`).
- **`RC15-5A-21` `[P2]` `[PRE-EXISTING]` (`R8_C11-P2-08`) — `meditate_heart_demon` & `attempt_breakthrough` stack on already-spent `season_time_used` (plus missing post-step `recompute_sim_hash`):**
  - *Why:* Because v2 buffers `build_work`/`craft` in `season_time_used <= 1.0` without stepping a season while `host_commands.rs:181` auto-steps a season on `MeditateHeartDemon`/`AttemptBreakthrough`/`formation_build`, calling them after `season_time_used > 0.0` packs two full-season acts into one calendar season; additionally `host_commands.rs:190` omitted `self.recompute_sim_hash()` after `MeditateHeartDemon`'s idle step.
  - *Sibling sweep:* Audited all 3 auto-stepping commands in `host_commands.rs` (`formation_build`, `MeditateHeartDemon`, `AttemptBreakthrough`).
  - *Fix:* Require `season_time_used <= 1e-6` (refuse `season_time_exhausted`) before auto-stepping full-season actions (or advance the spent season cleanly first), and call `self.recompute_sim_hash()` after `MeditateHeartDemon`'s `step_with_observer` (`src/actions/turn_cult.rs`, `src/actions/turn_cult_bt.rs`, `src/host_commands.rs`).
- **`RC15-5A-22` `[P2]` `[PRE-EXISTING]` (`R8_C11-P2-09`) — `pin_sovereign_priority` is a no-op:**
  - *Why:* `world_misc_sect.rs:329` writes unread `extras["sovereign_priority"]` and rejects real Wonder IDs / work keys while `sim-world` reads `pinned_wonder_id` (`great_projects_sim.rs:316`) and `pinned_work_key` (`sects/works.rs:118`).
  - *Sibling sweep:* Grepped both `pinned_wonder_id` and `pinned_work_key` — zero non-test writers exist.
  - *Fix:* Accept Wonder/GP IDs (writing `pinned_wonder_id`) and valid sect work keys (writing `pinned_work_key`, plus clearing on empty string) in `op_pin_sovereign_priority` (`src/actions/world_misc_sect.rs`).
- **`RC15-5A-23` `[P2]` `[REGRESSION]` (`R8_C11-P2-10`) — Clue corroboration & set-rumor tracking charge LT + season for unread stubs:**
  - *Why:* Wave 14 added LT + 0.15 season charges to `op_corroborate_clue` and `op_track_set_rumor` (`world_misc_ops.rs:110-230`) without porting verdict/debunk/lead generation or preventing repeat billing on the same clue.
  - *Sibling sweep:* Checked `world_misc_ops.rs` and `world_misc_search.rs` (`clues` schema).
  - *Fix:* Refuse `already_corroborated` on repeat calls; evaluate `clue["false"]` to either debunk+remove the false clue or confirm the real clue with verdict text in `op_corroborate_clue`; in `op_track_set_rumor`, resolve a real holding place/market/auction lead for the requested set ID (refusing if none exists without charging) and persist the lead in `knowledge["set_rumor_leads"]` (`src/actions/world_misc_ops.rs`).
- **`RC15-5A-24` `[P2]` `[REGRESSION]` (`R8_C11-P2-11`) — Mercy execution standing loss ignores witnesses & enforcement is missing:**
  - *Why:* `story.rs:547` used `(killer_sect == Some(vs) || witnessed)` instead of `&&`, penalizing unwitnessed same-sect kills and out-of-sect witnessed kills, ignoring `-15` for victim-initiated duels, and writing unread `sect_murder_witnessed`.
  - *Sibling sweep:* Checked `story.rs:518-580` against oracle `game_session.gd:11160-11215`.
  - *Fix:* Require `killer_sect == Some(vs) && witnessed` for same-sect murder penalty (`-15` if victim-initiated duel else `-40`) and invoke `sim_world::sects::enforcement` warning/expulsion evaluation directly (`src/actions/story.rs`).
- **`RC15-5A-25` `[P2]` `[REGRESSION]` (`R8_C11-P2-12`) — Tournament with no living incumbent auto-wins:**
  - *Why:* `world_misc_ops.rs:390-433` fell into `} else { true };` when `inc_pid` was `None`, awarding a free victory instead of refusing `no_incumbent` per v1 `evergreen_world_cycles.gd:2523-2525,2571`.
  - *Sibling sweep:* Checked `world_misc_ops.rs:370-445` (paired with `RC15-5A-33` pre-check atomicity and `RC15-5A-49` pure arena).
  - *Fix:* Refuse `err("no_incumbent", "No living incumbent is holding the tournament arena.")` BEFORE charging any fee whenever `inc_pid` is `None` or dead (`src/actions/world_misc_ops.rs`).
- **`RC15-5A-26` `[P2]` `[PRE-EXISTING]` (`R8_C11-P2-13`) — Travel accepts hidden and undiscovered places:**
  - *Why:* `host_turn_verbs.rs:290` checked only `self.db.places.get(pl_id).is_some()`, allowing hand-crafted `RunTurnVerb(Travel)` commands to jump straight to `hidden == Some(true)` secret realms or undiscovered places.
  - *Sibling sweep:* Checked `op_teleport` (`world_misc_travel.rs`) and `host_turn_verbs.rs:285-315`.
  - *Fix:* Gate `host_turn_verbs.rs:290` on `crate::views::is_place_visible(pl, Some(&self.session), &self.db, self.observer_mode)` (or clue-covered place) refusing `"unknown_place"` ("You have not heard of such a place.") (`src/host_turn_verbs.rs`).
- **`RC15-5A-27` `[P2]` `[PRE-EXISTING]` (`R8_C11-P2-14`) — Share & layer-2 works stored in `layer1` without element/hold validation:**
  - *Why:* `abode_ops.rs:699` wrote every work into `qi.layer1[pid]` with no `element` and no `layer == 2` routing or place-holder check, leaving `private_spring`/`focus_array` and all 5 layer-2 production works (`spirit_grove`, `qi_channel`, `vein_dressing`, `sect_array`, `worked_mine`) inert.
  - *Sibling sweep:* Checked `assets/data/map_works.json` (`layer: 1` vs `layer: 2`, `stat: "share"`) and `sim-world/src/provinces/provinces_season_steps.rs:49` (reads `layer2`).
  - *Fix:* Enforce holding-sect / place-holder check for `layer == 2` works and write them to `qi.layer2[work_id]`; for `stat == "share"` works (`private_spring`, `focus_array`, `qi_channel`), require/record target element (defaulting to player's dominant root element when omitted) so cultivation share applies (`src/actions/abode_ops.rs`).
- **`RC15-5A-28` `[P2]` `[PRE-EXISTING]` (`R8_C11-P2-15`) — `open_abode` skips travel cost & distance gate, copies nearest place's qi density, and leaves `travel_job` active:**
  - *Why:* `abode_ops.rs:124-160` skipped distance validation when `cur_tile` was `None`, teleported up to 20 tiles for 0 travel seasons, copied density from the nearest place instead of the target tile, and never cleared `travel_job`.
  - *Sibling sweep:* Checked `abode_ops.rs:115-210`.
  - *Fix:* Refuse when `cur_tile` is `None` (unless same tile), compute tile qi density from continent grid/region baseline instead of nearest seat density, enforce travel distance/season cost, clear `p.extras.shift_remove("travel_job")`, and call `mark_person_visited_and_known` (`src/actions/abode_ops.rs`).
- **`RC15-5A-29` `[P2]` `[REGRESSION]` (`R8_H11-P2-5`, `R8_C11-P3-02`) — `op_scavenge_ruin_impl` mutates `p.tu_vi += tu_vi_gained` directly:**
  - *Why:* Wave 14 `RC14-5A-35` added raw `p.tu_vi += tu_vi_gained` (`world_misc_search.rs:517`), bypassing `tu_vi_step_plan` level-ups, stage-ups, bottleneck clamping, `level_peak`, and tree points.
  - *Sibling sweep:* Sweep 2 found only one other `sim-session` site: `ticker/helpers_player.rs:419` (fixed in `5B` `RC15-5B-34`).
  - *Fix:* Route `tu_vi_gained` through `sim_rules::cultivation::rules::tu_vi_step_plan` / `apply_tu_vi_gain` (`src/actions/world_misc_search.rs`).
- **`RC15-5A-30` `[P2]` `[REGRESSION]` (`R8_H11-P2-1`) — `op_unslot_talisman` / `handle_slot_talisman` reindex `slotted_talismans` without shifting `combat_talisman_guards`:**
  - *Why:* Wave 14 stored per-slot guards in `extras["combat_talisman_guards"]` keyed by `"0"`, `"1"`, ..., but `reindex_slotted_talismans` (`refining_talisman_guards.rs:32-37`) and `economy_craft.rs:477-482` shifted slots without updating guard keys.
  - *Sibling sweep:* Checked all callers of `reindex_slotted_talismans` and `slotted_talismans.remove`.
  - *Fix:* Add `remove_slotted_talisman_at(p, idx)` that removes slot `idx`, reindexes `slot` fields, AND removes/shifts keys in `extras["combat_talisman_guards"]` in lockstep (`src/actions/refining_talisman_guards.rs`, `src/actions/economy_craft.rs`).
- **`RC15-5A-31` `[P2]` `[REGRESSION]` (`R8_H11-P2-2`) — `debit_kiln_quote` skips `dan_lo` GP fee when `holding_sect` is `None`:**
  - *Why:* Wave 14 `RC14-5A-16` added `if fee_need > 0 && let Some(sid) = holding_sect` (`refining_quotes.rs:234-272`), silently skipping the fee debit when `holding_sect` is `None` despite reporting it paid.
  - *Sibling sweep:* Checked `debit_commission_fee` (`refining_commission.rs:344-350`) — already burns when `payee` is `None`.
  - *Fix:* Fall back to `ctx.db.ledger.burn(&payer, fee_f, &MoneyCause::Custom("dan_lo_fee".to_owned()))` (or local market pool transfer) when `fee_need > 0 && holding_sect.is_none()` (`src/actions/refining_quotes.rs`).
- **`RC15-5A-32` `[P2]` `[REGRESSION]` (`R8_H11-P2-3`) — `attempt_ascension_inner` free laid-formation window:**
  - *Why:* `turn_cult_trib.rs:133-194` compiled `player_prof` (checking `laid` affordability against pre-pavilion-fee purse), then debited `pav.fee_lt`, then ignored `charge_formation_lay_fuel == false`.
  - *Sibling sweep:* Checked `turn_cult_trib.rs` and `world_misc_ops.rs` (`RC15-5A-49` disables formation lay for pure-arena tournaments).
  - *Fix:* Reserve/account for `pav.fee_lt` BEFORE evaluating formation-lay affordability (debit pavilion fee after pre-check or pass effective post-fee purse into `FightCompileCtx`, refunding cleanly on compile error) (`src/actions/turn_cult_trib.rs`).
- **`RC15-5A-33` `[P2]` `[REGRESSION]` (`R8_H11-P2-11`, `R8_C11-P3-09`) — Non-atomic debit-before-apply in `lever_cmd` & `op_enter_tournament`:**
  - *Why:* `sects_politics.rs:466-468` deducted stones & contribution before `apply_sect_lever` without refunding on `Err`/`!res.ok`; `world_misc_ops.rs:376-441` burned entry fee & formation fuel before `resolve_player_tournament_challenge` could refuse (`window_expired`, `hostile_to_host_sect`, `host_sect_fallen`).
  - *Sibling sweep:* Checked `op_petition_thien_xu` and `op_sect_lever_vassal` (already validate before debit).
  - *Fix:* Validate preconditions (`window_expired`, `hostile`, `fallen`, `no_incumbent`, `sect.status == "active"`, `compact_keeper` cap) BEFORE debiting, and refund stones/contribution if `apply_sect_lever` or `resolve_player_tournament_challenge` returns `!ok` (`src/actions/sects_politics.rs`, `src/actions/world_misc_ops.rs`).
- **`RC15-5A-34` `[P2]` `[PRE-EXISTING]` (`R8_H11-P2-6`) — `op_raise_abode` omits `at_home` co-location check:**
  - *Why:* `abode_ops.rs:300-355` never verified `p.location_id == Some(home)` (unlike oracle `game_session.gd:3729`).
  - *Sibling sweep:* Checked `op_abode_sleep` and `op_build_work` (already enforce `at_home`).
  - *Fix:* Reject with `err("not_at_home", "The abode is raised at your home.")` when `p.location_id.as_deref() != Some(home.as_str())` (`src/actions/abode_ops.rs`).
- **`RC15-5A-35` `[P2]` `[REGRESSION]` (`R8_H11-P2-7`, `IC-W15-M4-05`) — `op_fund_building` ignores bare-integer building entries, omits expelled/hostile standing check, and mismatches `#idx` IDs:**
  - *Why:* `abode_formations.rs:422-426` read only `e.get("level")`, overwriting bare-integer Lv.2+ province buildings with Lv.1, omitted standing checks before awarding `+2.0` standing / `+250` contrib, and rejected `#idx`-suffixed building IDs from `ProvinceBuildingDto.id`.
  - *Sibling sweep:* Checked `refining_commission.rs:64-66` (already uses `e.as_i64().or_else(|| e.get("level").and_then(Value::as_i64))`).
  - *Fix:* Strip any `#idx` suffix from `bid` defensively (`IC-W15-M4-05`), parse bare-integer building levels cleanly, and refuse expelled/hostile members (`standing < 0` or `sect_id != owner_sect`) (`src/actions/abode_formations.rs`).
- **`RC15-5A-36` `[P2]` `[PRE-EXISTING]` (`R8_H11-P2-8`) — `set_diagram_lay` inserts blank `PersonDiagramRecord::default()`, allows `lay=true` on `"ambush"`, and `set_diagram` accepts arbitrary `preset_slot`:**
  - *Why:* `observer_diagrams.rs:102-177` initialized `PersonDiagramRecord::default()` (`id: ""`, `level: 0`) when toggling lay on an unpopulated `"foreseen"` preset instead of cloning `p.diagram` (oracle `game_session.gd:8077`), allowed `lay=true` on `"ambush"` (oracle `:8084`), and stored unvalidated `preset_slot` strings into `ctx.active_diagram_preset`.
  - *Sibling sweep:* Checked all preset slot handlers in `observer_diagrams.rs`.
  - *Fix:* Whitelist `preset_slot` to `"default" | "foreseen" | "ambush"`, clone `p.diagram` when initializing `"foreseen"`/`"ambush"`, and refuse `lay = true` on `"ambush"` (`src/actions/observer_diagrams.rs`).
- **`RC15-5A-37` `[P2]` `[REGRESSION]` (`R8_H11-P2-9`, `R8_C02-P2-17`) — Shield-ward gate divergence for `huyen_thuan_phu`:**
  - *Why:* `observer_diagrams.rs:449-455,582` accepted any non-empty `wards` list while ignoring base `common_ward.fields.shield > 0` (rejecting forged `thuan` shields!), and `turn_cult_equip.rs:255-336` (`has_active_ward_gear`) ignored slotted shield-payload talismans (`art_spec.s_tal > 0`) and diverged on `use_kind` aliases.
  - *Sibling sweep:* Checked `views/fight_compile_phu_bao.rs:519-595` (`has_slotted_shield_ward` — ALREADY implements oracle `common_ward.fields.shield > 0` correctly!).
  - *Fix:* Delegate BOTH `observer_diagrams.rs` (`set_fight_prep`) and `turn_cult_equip.rs` (tribulation settlement) to one shared SSOT `has_slotted_shield_ward` matching `fighter_compiler.gd:2022-2026` (`fields.shield > 0` on item wards OR base `common_ward`, plus slotted shield-payload talismans), and normalize `use_kind` strictly to `"prep_offense"` / `"prep_defense"` (`src/actions/observer_diagrams.rs`, `src/actions/turn_cult_equip.rs`).
- **`RC15-5A-38` `[P2]` `[REGRESSION]` (`R8_C02-P2-09`, `R8_C11-P3-01`) — Holding the right pill with unmet condition silently spends a bare breakthrough attempt:**
  - *Why:* `turn_cult_bt.rs:222-232` skipped auto-picking the held pill when `!cond.met` and fell straight into a bare attempt, burning one of the capped bare attempts instead of returning `needs_confirm` (oracle `game_session.gd:8507-8517`).
  - *Sibling sweep:* Checked `turn_cult_bt.rs:155-240` (explicit `pill_item_id` already returned `needs_confirm`).
  - *Fix:* When `pill_item_id.is_none() && !cond.met` and `auto_pick_breakthrough_pill` finds a held pill, return `err("needs_confirm", ...)` with bare-attempt chance rather than silently executing a bare attempt (`src/actions/turn_cult_bt.rs`).
- **`RC15-5A-39` `[P2]` `[REGRESSION]` (`R8_H11-P2-10`) — `cancel_sealing_job_inner` merges split materials into `orig` without checking locked/destroyed state:**
  - *Why:* `refining_sealing.rs:82-90` merged refunded qty back into `orig` checking only `owner_id`, silently merging into consigned/reserved/lost/destroyed stacks.
  - *Sibling sweep:* Checked `refining_sealing_mats.rs` for any other split-refund merge.
  - *Fix:* Require `!orig.consigned && !orig.reserved && orig.lost != Some(true) && orig.destroyed_year.is_none()` before merging into `orig`, else unreserve the split item in place (`src/actions/refining_sealing.rs`).
- **`RC15-5A-40` `[P2]` `[REGRESSION]` (`R8_H11-P2-12`) — Missing `it.lost != Some(true)` across 4 `5A` handlers + `usable_treasury` skipping Pavilion gates:**
  - *Why:* `sects_shop.rs:345-353` and `dao_helpers.rs:21-28` omitted `it.lost != Some(true)`, and `usable_treasury` bypassed the rank/standing/realm/skill gates enforced on `seasonal_stock`.
  - *Sibling sweep:* Sweep 1 caught 2 additional `5A` siblings omitting `.lost`: `actions/economy.rs:133` and `actions/turn_cult_manuals.rs:51`!
  - *Fix:* Add `it.lost != Some(true)` to all 4 sites (`sects_shop.rs:349`, `dao_helpers.rs:22`, `economy.rs:133`, `turn_cult_manuals.rs:51`), and enforce Pavilion rank/standing/realm/skill gates uniformly on direct `sect:<sid>` treasury purchases (`src/actions/sects_shop.rs`, `src/actions/dao_helpers.rs`, `src/actions/economy.rs`, `src/actions/turn_cult_manuals.rs`).
- **`RC15-5A-41` `[P2]` `[REGRESSION]` (`R8_H11-P2-13`) — `materialize_tribulation_reward` and `build_shadow_named_item` drop named-artifact combat fields:**
  - *Why:* `turn_cult_rewards.rs:226-237` copied only 7 metadata fields from `NamedItemDef` (dropping `unique`, `modifiers`, `effects`, `arts`, `reserve_arts`, `wards`, `rarity`, `lore`), and `world_misc_auction_helpers.rs:11-101` omitted `effects` and `rarity`.
  - *Sibling sweep:* Checked `refining.rs:582-615` (`op_named_forge` — copies all fields cleanly).
  - *Fix:* Extract a shared `hydrate_named_item_fields(&mut ItemRecord, &NamedItemDef)` helper copying all combat/metadata fields and call it from `op_named_forge`, `materialize_tribulation_reward`, and `build_shadow_named_item` (`src/actions/refining.rs`, `src/actions/turn_cult_rewards.rs`, `src/actions/world_misc_auction_helpers.rs`).
- **`RC15-5A-42` `[P2]` `[PRE-EXISTING]` (`R8_C02-P2-01`) — Road purity ignored in alchemy, refining, and sealing:**
  - *Why:* `economy_craft.rs:75`, `refining_quotes.rs:489-494`, and `refining_sealing.rs:529-534` read raw `linh_can["elements"][el]` instead of `LinhCan::from_person(p).purity(el)` (which adds Dao Do road purity per `linh_can.gd:412-416`).
  - *Sibling sweep:* Checked `turn_verbs_craft.rs` (already uses `lc.purity(...)`).
  - *Fix:* Replace all 3 raw element reads with `LinhCan::from_person(p).purity(...)` (`src/actions/economy_craft.rs`, `src/actions/refining_quotes.rs`, `src/actions/refining_sealing.rs`).
- **`RC15-5A-43` `[P2]` `[REGRESSION]` (`R8_C02-P2-02`) — Great Furnace (`dan_lo`) below final stage gives nothing:**
  - *Why:* Wave 14 `RC14-5A-16` gated ALL of `active_dan_lo_terms` (`refining_quotes.rs:56-61`) on `is_gp_complete_active(rec)` instead of gating only the completion perk bonuses while granting `seat_craft_divider` at any intact `s_eff = (stage - damaged_stage) > 0` (oracle `great_projects_perks.gd:1068-1095`).
  - *Sibling sweep:* Verified `tinh_that` (`great_projects_perks.gd:1154`) IS complete-only (clean!).
  - *Fix:* Compute `s_eff = if rec.standing_state == "intact" { (rec.stage - rec.damaged_stage).max(0) } else { 0 }`; apply `seat_craft_divider` for any `s_eff > 0` and gate `fuel_mult`/`unbound_fuel_cut_bonus`/`grade_heat_bonus`/`alchemy_rho_bonus` on `is_gp_complete_active(rec)` (`src/actions/refining_quotes.rs`).
- **`RC15-5A-44` `[P2]` `[REGRESSION]` (`R8_C02-P2-03`) — Temper/elevate affix weights use materials' element instead of target item's element:**
  - *Why:* `refining_talisman.rs:252-255` called `resolve_custom_element_and_weights(ctx, gd, &item_base, &vm.structural)`, letting material elements override the existing item's `element` (oracle `refinery.gd:~2749`).
  - *Sibling sweep:* Checked `refining.rs` custom forge (materials DO determine element on fresh forge; only temper/elevate must preserve `item.element`).
  - *Fix:* Pass the target item's existing `element` into `compute_affix_weights` during temper/elevate (`src/actions/refining_talisman.rs`).
- **`RC15-5A-45` `[P2]` `[PRE-EXISTING]` (`R8_C02-P2-04`) — Crafted goods lose `origin_market`:**
  - *Why:* `refining.rs:400-420,600-620` (and `5B` `turn_verbs_craft.rs:583-598` in `RC15-5B-16`) left `origin_market: None` instead of deriving it from structural materials (`refinery.gd:1332`).
  - *Sibling sweep:* Checked `economy_craft.rs` (alchemy pills) and `refining_sealing.rs` (Phù Bảo) too — derive dominant/first material `origin_market` cleanly across all crafted outputs.
  - *Fix:* Add `origin_market_of_materials(db, mats)` helper and populate `origin_market` on forged artifacts, named artifacts, Phù Bảo, and brewed pills (`src/actions/refining.rs`, `src/actions/refining_sealing.rs`, `src/actions/economy_craft.rs`).
- **`RC15-5A-46` `[P2]` `[PRE-EXISTING]` (`R8_C02-P2-06`, `IC-W15-M3-INT-02`) — `op_reattune_masterwork_art` allows picking exact art via `extra_key` (+ `attune_natal` timestamp):**
  - *Why:* Wave 14 `RC14-5A-05` constrained `extra_key` to `masterwork_art_pool` instead of rejecting explicit choice; oracle `refinery.gd:3119-3124` ALWAYS rolls randomly from `pool` (and Web UI `RefiningItemsTab.tsx:123` already sends `extra_key: null`).
  - *Sibling sweep:* Verified `wave14_5a_refining.rs:610-710` needs updating for random-only roll; also stamp `p.extras.insert("natal_attuned_this_season", json!(ctx.abs_season()))` in `refining_talisman_guards.rs:113-141` for `IC-W15-M3-INT-02`.
  - *Fix:* Reject non-empty `extra_key` in `op_reattune_masterwork_art` (or ignore and always roll via `ctx.rng` from `pool` excluding `old_art`), and stamp `natal_attuned_this_season` on `attune_natal` (`src/actions/refining_talisman.rs`, `src/actions/refining_talisman_guards.rs`, `tests/wave14_5a_refining.rs`).
- **`RC15-5A-47` `[P2]` `[PRE-EXISTING]` (`R8_C02-P2-08`) — Breakthrough ages `p.breakthrough_ages` are never recorded:**
  - *Why:* `turn_cult_bt.rs:431` never wrote `p.breakthrough_ages[realm_index] = age` on player realm breakthrough (oracle `game_session.gd:~9561`), forcing `views/lifecycle_achievements.rs:183,235` onto fallbacks.
  - *Sibling sweep:* Checked `turn_cult_bt.rs` and `god_mode/ops_npc.rs` (natural breakthrough in `turn_cult_bt.rs` is canonical).
  - *Fix:* On `p.realm_index > prev_realm`, record `p.breakthrough_ages[p.realm_index.to_string()] = json!(p.age)` (`src/actions/turn_cult_bt.rs`).
- **`RC15-5A-48` `[P2]` `[REGRESSION]` (`R8_C02-P2-10`) — Kết Đan density check omits stacked density layers:**
  - *Why:* `turn_cult_bt.rs:128-153` summed only `local_density + density_bonus + home_array_density`, omitting layer 3, shared works, residence grade (`furnish * grade`), Great Projects, settled cap, and world/divine multipliers (oracle `game_session.gd:8282-8306` `LandQi.stacked_density`), contradicting `abode_ops.rs:475-476`.
  - *Sibling sweep:* Checked `abode_ops.rs:475` and `sim-world/src/provinces/land_qi.rs` (`stacked_density` helper).
  - *Fix:* Compute `eff_density` via `sim_world::provinces::land_qi::stacked_density` (including layer 3, shared works, abode/residence grade, GP, settled cap, and divine mult) (`src/actions/turn_cult_bt.rs`).
- **`RC15-5A-49` `[P2]` `[REGRESSION]` (`R8_C02-P2-13`, `IC-W15-M3-INT-03`, `IC-W15-M2-06`) — Tournament duel is not a pure arena (and misses live `ActorClaims` release):**
  - *Why:* `world_misc_ops.rs:384-402` compiled tournament fighters with default options (allowing talismans, armed Phù Bảo, preps, belt pills, and laid formations with fuel burn), whereas oracle `_run_nonlethal_fight_core_duel` (`game_session.gd:12763-12792`) enforces `pure_arena`, `exclude_consumables`, `exclude_dao_prep`, `lay = false`, disarmed Phù Bảo, and zero belt pills.
  - *Sibling sweep:* Checked `actions/mod.rs` & `host_commands.rs` to thread `claims: Option<&mut ActorClaims>` on `ActionCtx` for `resolve_player_tournament_challenge_with_claims` (`IC-W15-M2-06`).
  - *Fix:* Compile both sides with `FightCompileCtx { pure_arena: true, ..Default::default() }` (`IC-W15-M3-INT-03`), remove `charge_formation_lay_fuel` from `op_enter_tournament`, and call `resolve_player_tournament_challenge_with_claims(ctx.db, ctx.claims.as_deref_mut(), ...)` (`src/actions/world_misc_ops.rs`, `src/actions/mod.rs`, `src/host_commands.rs`).
- **`RC15-5A-50` `[P2]` `[REGRESSION]` (`R8_C02-P2-14`) — Spars and tournaments overwrite saved `person.fight_meters`:**
  - *Why:* Wave 14 `RC14-5A-45` wrote `save_fight_meters_on_person` on spars (`story_ops.rs:568-569`) and tournaments (`world_misc_ops.rs:414-415`), directly violating oracle `interaction_service.gd:1440` (`"intentionally do NOT write back Character.fight_meters"`).
  - *Sibling sweep:* Verified tribulations (`turn_cult_trib.rs`) SHOULD still save `fight_meters` (real fights); only non-real spars and tournaments must NOT.
  - *Fix:* Remove `save_fight_meters_on_person` calls from `story_ops.rs:568-569` and `world_misc_ops.rs:414-415`, updating `tests/wave14_5a_world_sect_c.rs` (`src/actions/story_ops.rs`, `src/actions/world_misc_ops.rs`, `tests/wave14_5a_world_sect_c.rs`).
- **`RC15-5A-51` `[P2]` `[PRE-EXISTING]` (`R8_C02-P2-15`) — Losing a spar costs no vitality:**
  - *Why:* `story_ops.rs:568-577` emitted a text note on spar loss without applying oracle `injury_khi_huyet_loss_pct * spar_loss_share` (`0.50`, `interaction_service.gd:1395,1489`) down to the non-lethal vitality floor.
  - *Sibling sweep:* Checked `story_ops.rs` spar winner vs loser branches (apply to whichever side lost!).
  - *Fix:* Deduct `injury_khi_huyet_loss_pct * spar_loss_share` vitality (clamped above non-lethal floor) from the losing participant in `story_ops.rs` (`src/actions/story_ops.rs`).
- **`RC15-5A-52` `[P2]` `[REGRESSION]` (`R8_C02-P2-16`, `IC-W15-M3-INT-03`) — Fight-prep talismans compiled from `"foreseen"` but settled from `active_diagram_preset`:**
  - *Why:* `views/fight_compile_talismans.rs:426-440` reads `diagram_preset_foreseen`, while `turn_cult_trib.rs:286-289` and `turn_cult_equip.rs:239-252` read `ctx.active_diagram_preset` (which `set_diagram("ambush", ...)` mutates), allowing free foreseen prep buffs or draining ambush preps never applied.
  - *Sibling sweep:* Checked all callers of `resolve_fight_prep_slot`.
  - *Fix:* Lock tribulation compile AND settlement both to `"foreseen"` (`prep_preset_override: Some("foreseen")` via `IC-W15-M3-INT-03`) (`src/actions/turn_cult_trib.rs`, `src/actions/turn_cult_equip.rs`).
- **`RC15-5A-53` `[P2]` `[PRE-EXISTING]` (`R8_C02-P2-19`) — `on_tribulation_end` hook is never raised:**
  - *Why:* `turn_cult_trib.rs:518-526` and `host_commands.rs:337-339` fired only `"on_breakthrough"`, never `"on_tribulation_end"` (required by 3 events in `events_hooks.json` and 2 story starts in `events_stories.json`).
  - *Sibling sweep:* Checked `host_commands.rs` post-hook dispatch for `AttemptBreakthrough` and `AttemptAscension`.
  - *Fix:* Record tribulation completion metadata and fire `self.fire_player_hook("on_tribulation_end", "")` after any completed tribulation run (including Ascension) when the player survives (`src/actions/turn_cult_trib.rs`, `src/host_commands.rs`).
- **`RC15-5A-54` `[P2]` `[REGRESSION]` (`R8_C03-P2-2`, `IC-W15-M3-03`) — `active_diagram_preset` hashed and affects play, but resets to `"default"` on load:**
  - *Why:* `host_hash.rs:208` hashes `self.active_diagram_preset`, yet `host.rs:185` reset it to `"default"` on load and it was not persisted in `SessionState`.
  - *Sibling sweep:* Paired with `next_fight_seq` (`RC15-5B-40`) via `IC-W15-M3-03` Option B (`SessionState.{active_diagram_preset, next_fight_seq}`).
  - *Fix:* Sync `self.session.active_diagram_preset` and `self.session.next_fight_seq` on `SaveSnapshot` (`host_io.rs`) and restore both in `install_world_state` / `load_ttd2` (`host.rs`, `host_io.rs`) (`src/host.rs`, `src/host_io.rs`).

### 6.4 `5A` P3 Root Causes (`15`)

- **`RC15-5A-55` `[P3]` `[PRE-EXISTING]` (`R8_C11-P3-03`) — `op_scavenge_ruin_impl` `grant_simple_item` passes no `rarity` or `element`:** *Why:* `world_misc_search.rs:577` omitted catalog rarity/element on relic materials. *Sibling sweep:* Checked all `grant_simple_item` callers in `world_misc_search.rs`. *Fix:* Hydrate `rarity` and `element` from `gd.items_materials` on granted relic materials (`src/actions/world_misc_search.rs`).
- **`RC15-5A-56` `[P3]` `[PRE-EXISTING]` (`R8_C11-P3-04`) — `op_teleport` burns entire fee instead of paying array holder:** *Why:* `world_misc_travel.rs:215` burned 100% of fee instead of v1's burn/holder split. *Sibling sweep:* Checked `world_misc_travel.rs`. *Fix:* Split teleport fee into burned focus fuel + transfer to the origin/dest array holding sect (`Holder::Sect`), burning only if unheld (`src/actions/world_misc_travel.rs`).
- **`RC15-5A-57` `[P3]` `[PRE-EXISTING]` (`R8_C11-P3-05`) — `watch_auction` skips watchlist cap and `sync_observer_state_to_db`:** *Why:* `world_misc.rs:115` inserted directly into `ctx.watched_targets`. *Sibling sweep:* Checked `observer_watch` (`actions/observer.rs:200-270`). *Fix:* Delegate `watch_auction` to `observer::observer_watch("auction", auction_id, watched, ctx)` (`src/actions/world_misc.rs`).
- **`RC15-5A-58` `[P3]` `[PRE-EXISTING]` (`R8_C11-P3-06`) — `op_commission_gp` `!starts_with('l')` misclassifies `linh_mach_cu`/`linh_dien`:** *Why:* `world_misc_travel.rs:324` checked `!s.starts_with('l')` instead of `parse_place_id(s).is_none()`. *Sibling sweep:* Checked other `starts_with('l')` heuristics in `actions/`. *Fix:* Replace `!s.trim().starts_with('l')` with `parse_place_id(s).is_none()` (`src/actions/world_misc_travel.rs`).
- **`RC15-5A-59` `[P3]` `[PRE-EXISTING]` (`R8_C11-P3-07`) — `set_prep_choice_preset` reads unwritten `prep_unlocked:{slot}`:** *Why:* `world_misc.rs:293` checked an extra nobody writes instead of checking player's unlocked Dao/way prep choices from `GameData` + `person.tree_nodes`/`ways_unlocked`. *Sibling sweep:* Checked `prep_choice_presets` readers in `views/`. *Fix:* Validate `slot` against unlocked prep choices derived from `gd` + `person` (retaining `prep_unlocked:{slot}` override for tests) (`src/actions/world_misc.rs`).
- **`RC15-5A-60` `[P3]` `[REGRESSION]` (`R8_C11-P3-08`, `R8_H11-P3-1`) — `pending_blocker_kind` vs `pending_blocker_reply` priority & error-code split:** *Why:* `host_commands.rs:464-510` drifted into two mismatched orders and code strings (`perk_pick_waiting`/`way_glimpse_waiting` vs `perk_waiting`/`glimpse_waiting`, missing `life_over` in `pending_blocker_kind`). *Sibling sweep:* Checked `actions/mod.rs` and `ticker/helpers.rs` (`detect_blocker`). *Fix:* Unify `pending_blocker_kind` and `pending_blocker_reply` on one canonical helper matching v1 order `[life_over, perk_pick_waiting, way_glimpse_waiting, tribulation_reward_waiting, event_waiting, mercy_waiting]` (`src/host_commands.rs`).
- **`RC15-5A-61` `[P3]` `[REGRESSION]` (`R8_H11-P3-2`) — `op_apply_plant_plan` increments `planted += 1` when replant fails:** *Why:* `abode_herbs.rs:158-162` treated every `ActionAck` from `op_harvest_and_replant` as a successful replant even on harvest-only partial failures. *Sibling sweep:* Checked `op_harvest_and_replant` return messages/flags. *Fix:* Return explicit `(harvested_ok, replanted_ok)` from an internal helper and increment `planted` only when `replanted_ok` (`src/actions/abode_herbs.rs`).
- **`RC15-5A-62` `[P3]` `[REGRESSION]` (`R8_H11-P3-3`) — `temper_affixes` silently drops affix slots on short roll:** *Why:* `refining_talisman.rs:346-354` skipped pushing when `r_iter.next()` returned `None`. *Sibling sweep:* Checked `elevate_grade` affix rolls. *Fix:* Preserve the existing affix entry (`next_affs.push(old_a.clone())`) whenever `r_iter.next()` is `None` (`src/actions/refining_talisman.rs`).
- **`RC15-5A-63` `[P3]` `[PRE-EXISTING]` (`R8_H11-P3-4`) — Post-debit `alloc_id` checks across 10 item/place creation handlers:** *Why:* 10 handlers deducted LT/materials/seasons before `ItemId::from_u32(ctx.db.alloc_id(...))`. *Sibling sweep:* Listed all 10 sites (`refining.rs:326,527`, `abode_ops.rs:184`, `economy_craft.rs:344`, `economy_herbs.rs:187,325`, `sects_shop.rs:629`, `turn_cult_rewards.rs:265`, `world_misc_sect.rs:116`, `world_misc_auction.rs:451`). *Fix:* Pre-check `can_alloc_table_ids(db, "items"|"places", count)` before committing any debit across all 10 sites (`src/actions/{mod,refining,abode_ops,economy_craft,economy_herbs,sects_shop,turn_cult_rewards,world_misc_sect,world_misc_auction}.rs`).
- **`RC15-5A-64` `[P3]` `[PRE-EXISTING]` (`R8_H11-P3-5`) — `quest_action_cmd("mission")` uses `require_season_budget` instead of `check_season_budget`:** *Why:* `story_ops.rs:340` read `person.season_time_used` without falling back to `ctx.session.season_time_used`. *Sibling sweep:* Grepped `require_season_budget` across `actions/`. *Fix:* Replace with `check_season_budget(ctx, pid, 1.0)` (`src/actions/story_ops.rs`).
- **`RC15-5A-65` `[P3]` `[PRE-EXISTING]` (`R8_H11-P3-6`) — Commission `payee` `ctrl_sid`, `merge_frontend_block` `focus_baselines` wipe, and `place_diagram_art` open-node bound:** *Why:* `refining_commission.rs:317` parsed `holder_sect_id` instead of `ctrl_sid`; `host_frontend.rs:331-351` cleared `focus_baselines` when empty alongside `focus_baselines_structured`; `observer_diagrams.rs:238-244` bounded `slot_index` by total `base_nodes` instead of open nodes at `level_eff`. *Sibling sweep:* Checked all 3 modules. *Fix:* Use `ctrl_sid` for commission payee, preserve structured `focus_baselines` when raw map is empty, and bound `slot_index` by open nodes at `level_eff` (`src/actions/refining_commission.rs`, `src/host_frontend.rs`, `src/actions/observer_diagrams.rs`).
- **`RC15-5A-66` `[P3]` `[PRE-EXISTING]` (`R8_C02-P3-03`) — Belt slot accepts non-combat pills, allows only 1 pill, and misses `item_template_id` fallback:** *Why:* `world_misc.rs:167-197` checked only `kind == "pill"` and `it.template_id`. *Sibling sweep:* Checked `fight_compile_loadout.rs:342` (already supports `combat_belt_pills` array!). *Fix:* Validate combat-pill eligibility against `gd.items_recipes`, use `item_template_id(it)`, and support multi-pill list up to `1 + free_slots.pill` (`src/actions/world_misc.rs`).
- **`RC15-5A-67` `[P3]` `[PRE-EXISTING]` (`R8_C02-P3-04`) — Tribulation `setup_h` is always `0`:** *Why:* `turn_cult_trib.rs:73-78` read unwritten `fight_prep["setup_h"]` instead of hashing the compiled profile + prep (`tribulation_rules.gd:362`). *Sibling sweep:* Checked `attempt_ascension_inner` and `run_tribulation_step`. *Fix:* Compute deterministic `setup_h` from compiled `player_prof` + prep when `fight_prep["setup_h"]` is absent before calling `compute_tribulation_id_with_setup` (`src/actions/turn_cult_trib.rs`).
- **`RC15-5A-68` `[P3]` `[REGRESSION]` (`R8_C02-P3-05`) — `has_held_effect(..., "diagram_always")` looks up flag ID as effect name:** *Why:* `turn_cult_trib.rs:186` queried `has_held_effect` instead of `sheet.has_flag("diagram_always")`. *Sibling sweep:* Checked `world_misc_ops.rs` and `story_ops.rs`. *Fix:* Replace with `sheet.has_flag("diagram_always")` (`src/actions/turn_cult_trib.rs`).
- **`RC15-5A-69` `[P3]` `[PRE-EXISTING]` (`R8_C02-P3-07`, `IC-W15-M1-C02C`) — Custom forge lacks `variant_elem` option:** *Why:* `Command::RefiningOp` lacked `variant_elem` and `actions/refining.rs:404-420` could not converge variant elements. *Sibling sweep:* Checked `sim_rules::crafting::refinery::can_converge_variant`. *Fix:* Accept `variant_elem: Option<String>` from `IC-W15-M1-C02C` and validate with `can_converge_variant` in custom forge (`src/actions/mod.rs`, `src/actions/refining.rs`).

---

## 7. Sub-Lane `5B` Blueprint — `sim-session` Worldgen, Ticker, Lifecycle, God Mode, Soak & Save (`40` RCs: `1` P0, `8` P1, `15` P2, `16` P3)

> **Cross-Lane Obligations Included in `5B`:** Consume `IC-W15-M2-04` (`RatingBgService::{configure_from_gd, hydrate_active_ratings_from_db}`), `IC-W15-M2-05` (`tick_death`/`tick_duel_kill` -> `S10b`), `IC-W15-M3-01` (arc `fallback_reason` + lifetime `closed_total`/`fallback_timeout_total`), `IC-W15-M3-02` (`save.rs` `schema_version == 1` & `meta.year` parity), `IC-W15-M3-03` (`lifecycle.rs:handle_save_to_slot` syncing `active_diagram_preset`/`next_fight_seq`), `IC-W15-M3-INT-01` (`worldgen_player.rs` `MapKnowledge.start` + `ticker/helpers.rs` `mark_person_visited_and_known`), `IC-W15-M3-INT-02` (`talisman_altar` + `natal_attuned_this_season`), `IC-W15-M3-INT-04` (`bump_state_revision` + `NewGame` ordering), plus v1 test migration cluster **`M19`** (`v2/crates/sim-session/tests/v1_migrated_observer_invariance_and_succession.rs`, `<= 780` LOC).

### 7.1 `5B` P0 Root Causes (`1`)

#### `RC15-5B-01` `[P0]` `[REGRESSION]` — `handle_finalize_sandbox_death` deadlocks (`Err("no_player")`) after every real sandbox death
- **Sources:** `R8_N12-P0-1`
- **Locations:** `v2/crates/sim-session/src/lifecycle.rs:641-650` (cross-refs: `ticker/helpers_player.rs:625`, `actions/turn_cult_death.rs:338-342`)
- **Why it happened:** Wave 14 `RC14-5B-10` added `if host.session.playthrough_status == "ended" { return err("no_player", ...); }` before checking `host.db.ledger.player_id()`, assuming `"ended"` meant "already detached". However, BOTH real death paths (`finalize_player_old_age_death` at `helpers_player.rs:625` and `end_player_life` at `turn_cult_death.rs:338-342`) set `playthrough_status = "ended"` for every non-`continue` playthrough — including `"sandbox"` (matching oracle `session_succession.gd:416-420`). Thus 100% of real sandbox deaths deadlock `Command::FinalizeSandboxDeath` with `Err("no_player")`.
- **Sibling sweep:** Checked `tests/wave14_5b_lifecycle.rs:223-276` (test had synthesized dead sandbox host with `playthrough_status == "active"`, masking the real-death `"ended"` path!) and `lifecycle.rs:handle_end_playthrough` (which clears `player_id` & detaches `ledger.player_id()`).
- **Structural fix design:** Remove the broken `playthrough_status == "ended"` guard at `lifecycle.rs:645-647`! Already-detached sandbox state is cleanly and accurately rejected by `let Some(old_pid) = host.db.ledger.player_id() else { return err("no_player", ...); }` + `if host.session.player_id.is_empty()` (matching oracle `game_session.gd:15374-15426`). Also call `bump_state_revision(&mut host.db)` (`RC15-5B-12`).
- **Writable files:** `src/lifecycle.rs`, `tests/wave14_5b_lifecycle.rs`, `tests/wave15_5b_lifecycle_god.rs`
- **Mandatory Regression Test (`wave15_5b_lifecycle_god.rs`):** Run a real sandbox old-age death (`finalize_player_old_age_death`) AND a real sandbox tribulation/backlash death (`end_player_life` setting `playthrough_status = "ended"`), call `Command::FinalizeSandboxDeath` -> MUST succeed, set `prior_player = true`, detach `ledger.player_id() == None`, set `observer_mode = true`, `life_over = false`, `playthrough_status = "observer"`; calling `FinalizeSandboxDeath` a second time returns `Err("no_player")`.

### 7.2 `5B` P1 Root Causes (`8`)

#### `RC15-5B-02` `[P1]` `[REGRESSION]` — `handle_new_game` hydrates `WorldTickerRuntime` before replacing `host.session`, leaking prior game's Winter `rating_pending` batch
- **Sources:** `R8_N12-P1-1`, `R8_H12-P1-1`, `R8_C03-P1-1` (`IC-W15-M3-INT-04`)
- **Locations:** `v2/crates/sim-session/src/lifecycle.rs:254-272`, `src/soak_runner.rs:304-305`
- **Why it happened:** Wave 14 `RC14-5B-16` added `self.ticker_rt.hydrate_after_load(&self.db, &self.session, ...)` inside `SimHost::install_world_state` (`host.rs:318-319`), exposing that `handle_new_game` called `host.install_world_state(...)` at line 263 BEFORE replacing `host.session = session` at line 271. Consequently, `rating_service.restore_pending_batch(&self.session.rating_pending)` loaded the PREVIOUS world's Winter ratings batch into the brand-new world, corrupting Turn 1 ratings and `sim_hash`.
- **Sibling sweep:** Audited every caller of `install_world_state`: `lifecycle.rs:263` and `soak_runner.rs:304` both assigned `host.session = session` AFTER `install_world_state`! (`host_io.rs` already assigns `self.session` before `hydrate_after_load`.)
- **Structural fix design:** Assign `host.session = session;` BEFORE calling `host.install_world_state(...)` in both `lifecycle.rs:263` and `soak_runner.rs:304` (paired with `5A` clearing `self.session.rating_pending` inside `reset_transient_host_state` per `IC-W15-M3-INT-04`).
- **Writable files:** `src/lifecycle.rs`, `src/soak_runner.rs`, `tests/wave15_5b_lifecycle_god.rs`
- **Mandatory Regression Test (`wave15_5b_lifecycle_god.rs`):** Advance World A through Winter so `session.rating_pending` is non-empty, start World B via `Command::NewGame` with seed `S`, advance 1 season -> assert World B's `db.ratings` and `sim_hash()` are bit-identical to a fresh host started directly on seed `S`.

#### `RC15-5B-03` `[P1]` `[REGRESSION]` — `god_mode::op_edit_trait` misroutes 4/10 trait categories into `nt.personality`, never removes `nt.coping`, and ignores per-trait `TraitDef.opposed`
- **Sources:** `R8_N12-P1-2`
- **Locations:** `v2/crates/sim-session/src/god_mode/ops_npc.rs:629-721`
- **Why it happened:** Post-base rewrite to `p.npc_traits` matched `"calling"` (singular — dead arm vs `"callings"` plural in `assets/data/traits.json`), omitted `"talent"`, `"gained"`, and `"coping"` arms (misrouting 50 traits = 32% of catalog into `nt.personality`), omitted `nt.coping.retain(...)` in `remove_from_nt`, and scanned only `gd.traits_meta.opposed_v2` ignoring per-trait `TraitDef.opposed` on the 4 `gained` pairs (`battle_hardened <-> shaken`, `renowned <-> disgraced`).
- **Sibling sweep:** Checked all 10 canonical `TraitDef.category` values in `assets/data/traits.json` (`personality`, `callings`, `fate`, `gained`, `upbringing`, `talent`, `path`, `lifestyle`, `health`, `coping`) and `god_mode/ops_npc.rs:640-725`.
- **Structural fix design:** Match all 10 canonical categories cleanly (`"callings" | "calling" => nt.calling = Some(...)`, `"talent" => nt.talent` with `TraitEntry`, `"gained" => nt.gained` with `GainedTraitEntry { expires: -1, .. }`, `"coping" => nt.coping`), remove from `nt.coping` inside `remove_from_nt`, and union `gd.traits_meta.opposed_v2` with per-trait `TraitDef.opposed` (matching oracle `god_mode_ops.gd:2474-2523`).
- **Writable files:** `src/god_mode/ops_npc.rs`, `tests/wave15_5b_lifecycle_god.rs`
- **Mandatory Regression Test (`wave15_5b_lifecycle_god.rs`):** Add & remove traits from each of `"callings"`, `"talent"`, `"gained"`, and `"coping"` via `GodModeOp("edit_trait")` -> assert each lands in its exact `npc_traits` field (never `personality`), removing `coping` clears `nt.coping`, and adding `"shaken"` removes `"battle_hardened"`.

#### `RC15-5B-04` `[P1]` `[REGRESSION]` — `release_possessed_npc_arcs` scans closed historical `"arcs"` and wipes former co-leads' unrelated live claims/arc pointers
- **Sources:** `R8_N12-P1-3`, `R8_H12-P3-3` (`IC-W15-M3-01`)
- **Locations:** `v2/crates/sim-session/src/ticker/helpers_cycles.rs:383-495`, `src/lifecycle.rs:593`
- **Why it happened:** Wave 14 `RC14-5B-09` iterated both `["active", "arcs"]` (where `"arcs"` holds already-closed historical arcs), deleted historical rows, unconditionally wiped every former co-lead `B`'s `actor_claims`, `claims.release(B, None)` (no `ref_id` filter), and `B.agent["arc_id"]` — severing `B`'s live unrelated arc with `C`! It also deleted active arcs instead of closing them as `FALLBACK_RESOLVED` (`fallback_reason: "actor_possessed"`) and hardcoded `year * 4 + season` and `+ 16` instead of `seasons_per_year` and `pair_arc_cooldown_seasons` (`40`).
- **Sibling sweep:** Checked all `w_npc_arcs` readers/writers (Sweep 7) and `seasons_per_year` `* 4` sites (Sweep 3).
- **Structural fix design:** Operate STRICTLY on `w_npc_arcs["active"]` (never deleting closed history in `"arcs"`): transition matching active arcs to `state = "FALLBACK_RESOLVED"`, `fallback_reason = "actor_possessed"`, append to closed archive & increment `closed_total` (`IC-W15-M3-01`), release ONLY claims matching that closed `arc_id`, clear `agent["arc_id"]` ONLY if `agent["arc_id"] == closed_arc_id`, and compute `abs_s` / `pair_cooldowns` using `seasons_per_year` and `npc_emergent_arcs.json:pair_arc_cooldown_seasons` (`40`) from `GameData`!
- **Writable files:** `src/ticker/helpers_cycles.rs`, `src/lifecycle.rs`, `tests/wave15_5b_lifecycle_god.rs`
- **Mandatory Regression Test (`wave15_5b_lifecycle_god.rs`):** NPC `A` and `B` have a closed historical arc `arc_old`, while `B` and `C` have a live active arc `arc_live`. Possessing `A` MUST leave `arc_old` intact in history, MUST leave `B`'s `actor_claims`, `ActorClaims`, and `B.agent["arc_id"] == "arc_live"` untouched; an active arc involving `A` transitions to `FALLBACK_RESOLVED` with `fallback_reason == "actor_possessed"`.

#### `RC15-5B-05` `[P1]` `[PRE-EXISTING]` — `build_live_ratings_batch` permanently locks all fighters in `state == "stale"` (`coarse: true`, `start_k: 0`, 1 pair job, wrong `PanelKnobs`) and `WorldTickerRuntime` never calls `configure_from_gd`
- **Sources:** `R8_N12-P1-4`, `R8_H12-P1-2`, `R8_H12-P1-3`, `R8_C03-P1-3`, `R8_C03-P3-4` (`IC-W15-M2-04`)
- **Locations:** `v2/crates/sim-session/src/ticker/gd_bridge.rs:293-391`, `src/ticker/runtime.rs:111-178,255-262`
- **Why it happened:** `build_live_ratings_batch` hardcoded `coarse: true`, `start_k: 0`, 1 `PairJob`, and `PanelKnobs(4, 8, 1, 1, 2)` instead of reading `assets/data/combat_rankings.json` (`16, 64, 8, 4, 32`) and `observer_mode.json:observer_provisional_coarse_below_realm` (`2`), while `ensure_gd_caches` never called `self.rating_service.configure_from_gd(gd)`. Because `RatingBgService::roll_ratings_into_db` writes `"stale"` for every coarse job, zero live fighters can ever reach `state == "rated"` (breaking `van_dinh_thap_cuong`/`van_dinh_de_nhat` achievements and `tier_cadence` sorting).
- **Sibling sweep:** Checked `soak_runner_ratings.rs:253,283-288` (`RC15-5B-06` shares the same hardcoded `PanelKnobs`/`coarse`/`start_k` bug!).
- **Structural fix design:** (1) In `ticker/runtime.rs`: call `self.rating_service.configure_from_gd(gd)` in `ensure_gd_caches`, and call `self.rating_service.hydrate_active_ratings_from_db(db)` in `hydrate_after_load` (`IC-W15-M2-04`). (2) In `ticker/gd_bridge.rs`: load `PanelKnobs` from `gd.combat_rankings.config`, run full non-coarse panels (`coarse = observer_mode && !p.is_player && r < provisional_below_realm`), compute `warm = !coarse && prev.realm == r` and `start_k = nearest_rung(r, base + offset)` when warm, and build per-realm matchmade `pair_jobs` up to `match_fights[r]` / budget (capped safely for fast tests).
- **Writable files:** `src/ticker/gd_bridge.rs`, `src/ticker/runtime.rs`, `tests/wave15_5b_ratings_worldgen.rs`
- **Mandatory Regression Test (`wave15_5b_ratings_worldgen.rs`):** Advance a mortal session through rating roll -> assert player and rated cultivators reach `rec.state == Some("rated")` (never permanently `"stale"`), `PanelKnobs` matches `combat_rankings.json` (`16/64/8/4/32`), and `rating_service` uses `gd.combat_rankings` `data_version` and Elo knobs.

#### `RC15-5B-06` `[P1]` `[PRE-EXISTING]` — `soak_runner_ratings::build_ladder_and_version` ignores `gd.combat_reference_fighters` when `ref_fighters_json` is `None`
- **Sources:** `R8_N12-P1-5` (plus soak half of `R8_H12-P1-3`)
- **Locations:** `v2/crates/sim-session/src/soak_runner_ratings.rs:253-290,438-525`
- **Why it happened:** Unlike `ticker/gd_bridge.rs:154-165`, `build_ladder_and_version` read only the optional `ref_fighters_json` argument (which `run_soak` and `soak_35_checks` pass as `None`), silently falling back to 5 zero-art wooden dummy `Profile`s, and repeated the hardcoded `coarse: true`, `start_k: 0`, `PanelKnobs(4, 8, 1, 1, 2)`, and `(-16, 16, 16)` fallback bugs.
- **Sibling sweep:** Checked `ticker/gd_bridge.rs:154-165` (already compiles `gd.combat_reference_fighters.fighters.get("typical")` cleanly!).
- **Structural fix design:** Reuse `gd.combat_reference_fighters.fighters.get("typical")` directly when `ref_fighters_json` is `None` (falling back to synthetic stubs only if `gd` has no reference fighters), read `PanelKnobs` and full `k_min..=k_max` ladder bounds from `gd.combat_rankings`, and set `coarse`/`warm`/`start_k` via the same shared logic as `gd_bridge.rs` (`RC15-5B-05`).
- **Writable files:** `src/soak_runner_ratings.rs`, `tests/wave15_5b_ratings_worldgen.rs`
- **Mandatory Regression Test (`wave15_5b_ratings_worldgen.rs`):** Call `build_ladder_and_version` / soak ratings with `ref_fighters_json = None` and real `GameData` -> assert all 5 typical reference profiles have non-empty compiled `arts`, ladder spans `k_min..=k_max` (`673` rungs), and `PanelKnobs` matches `combat_rankings.json`.

#### `RC15-5B-07` `[P1]` `[PRE-EXISTING]` — `compute_arc_timeout_pct` truncates to 64-entry `"arcs"`, conflates dead/possessed closures with timeouts, and fails `100%` on v1 saves
- **Sources:** `R8_N12-P1-6`, `R8_H12-P1-4` (`IC-W15-M3-01`)
- **Locations:** `v2/crates/sim-session/src/soak_runner_eval.rs:15-46`, `src/soak_runner.rs:551-552`
- **Why it happened:** `compute_arc_timeout_pct` ran once at soak end over `w_npc_arcs["arcs"]` (which `arcs_store.rs` caps at 64 entries and `y200_prestate.json` lacks entirely!) and counted EVERY `FALLBACK_RESOLVED` (including actor deaths and possessions) as a timeout.
- **Sibling sweep:** Coordinated directly with M2 `4B` via `IC-W15-M3-01` (`#297/#298`), where `arcs.rs` records `fallback_reason` and `arcs_store.rs` maintains lifetime `closed_total` and `fallback_timeout_total`.
- **Structural fix design:** Read lifetime `w_npc_arcs["closed_total"]` and `w_npc_arcs["fallback_timeout_total"]` first (`IC-W15-M3-01`); when falling back to scanning `w_npc_arcs["arcs"]` on legacy snapshots, count ONLY entries with `state == "FALLBACK_RESOLVED" && fallback_reason == "timeout"`, and when `closed_total == 0` with no `"arcs"` key (like `y200_prestate.json` at turn 0), return `(Some(0.0), 0)` instead of forcing `100.0%` failure.
- **Writable files:** `src/soak_runner_eval.rs`, `src/soak_runner.rs`, `tests/wave15_5b_ratings_worldgen.rs`
- **Mandatory Regression Test (`wave15_5b_ratings_worldgen.rs`):** (a) 100 closed arcs (70 `RESOLVED`, 25 `FALLBACK_RESOLVED` with `fallback_reason = "actor_dead"`, 5 with `"timeout"`) beyond the 64-entry cap -> `compute_arc_timeout_pct` returns exact `5.0%` (`Some(5.0), 100`); (b) `y200_prestate.json` with no `"arcs"` key returns `(Some(0.0), 0)` rather than `100%`.

#### `RC15-5B-08` `[P1]` `[REGRESSION]` — `exec_draw_talisman_turn_verb` counts `"thanh_mac_phu"` as Spirit-Brush Altar while `talisman_altar` does nothing
- **Sources:** `R8_C02-P1-03` (`IC-W15-M3-INT-02`, paired with `RC15-5A-14`)
- **Locations:** `v2/crates/sim-session/src/ticker/turn_verbs_craft.rs:358-368`
- **Why it happened:** Wave 14 `RC14-5B-12` replaced a nonexistent `"phu_dan"` key with `"thanh_mac_phu"`, double-counting the `thanh_mac_phu` formation (already applied via `sheet.total("talisman_success")` at line 399!) as the Spirit-Brush Altar while leaving the 800 LT `talisman_altar` abode work completely dead (oracle `talismans.gd:195-218` reads `qi.layer1[pid]["talisman_altar"]`).
- **Sibling sweep:** Checked `actions/refining_sealing.rs:543` (fixed in `5A` `RC15-5A-14`) and `actions/refining_quotes.rs:427` (`dia_hoa_dan` fixed in `5A` `RC15-5A-14`).
- **Structural fix design:** Call `crate::actions::refining::home_work_eff_level(&host.db, pid, "talisman_altar")` (`IC-W15-M3-INT-02`) for `altar_lv` in `exec_draw_talisman_turn_verb`, removing the `"thanh_mac_phu"` lookup (`src/ticker/turn_verbs_craft.rs`).
- **Writable files:** `src/ticker/turn_verbs_craft.rs`, `tests/wave15_5b_ratings_worldgen.rs`
- **Mandatory Regression Test (`wave15_5b_ratings_worldgen.rs`):** Player with Lv.5 `thanh_mac_phu` and no `talisman_altar` gets `altar_level_eff == 0` (only the `+40` sheet bonus, zero altar ink discount); building Lv.3 `talisman_altar` applies `altar_level_eff == 3`, and putting it dormant returns `0`.

#### `RC15-5B-09` `[P1]` `[REGRESSION]` — Worldgen leaves all 42 famous/hidden sites without climate or herb sites, ignores `qi.layer3` on herbs, fabricates hidden `cycle`, and `main_herb` ignores `herb_grounds` (+ `MapKnowledge.start`)
- **Sources:** `R8_N12-P1-7`, `R8_H12-P3-12` (`IC-W15-M3-INT-01`)
- **Locations:** `v2/crates/sim-session/src/worldgen.rs:104,188`, `src/worldgen_history_events.rs:132,146-189,260-303`, `src/worldgen_sites.rs:228-236,323-380`, `src/worldgen_player.rs`, `src/ticker/helpers.rs`, `src/ticker/turn_verbs.rs`
- **Why it happened:** Worldgen ran `seed_places_and_provinces` (climate + herb grounds) BEFORE `hydrate_history_events_and_secrets` (which creates the 14 famous sites, 28 hidden slots, and `qi.layer3` blessed lands), leaving 0/42 special sites with `temp_c`/`rain_mm`/`herb_grounds`/`herb_site` (vs 42/42 in `y200_prestate.json`) and 0/39 `layer3` places reflected in herb fits. Wave 14 `RC14-5B-17` also fabricated a default 80-season `cycle` on hidden `secret_realm`s (0/28 in `y200_prestate.json`), and `worldgen_sites.rs:230-235` picked `main_herb` by `dom_el` ignoring `herb_grounds`. Separately, `worldgen_player.rs` never seeded `MapKnowledge.start` or `p.visited` (`IC-W15-M3-INT-01`).
- **Sibling sweep:** Verified `y200_prestate.json` (14/14 famous & 28/28 hidden have `temp_c`; 0/28 hidden have `cycle`) and oracle `world_builder.gd:65-71,694-882`.
- **Structural fix design:** (1) Derive climate (`temp_c`, `rain_mm`) for all 14 famous + 28 hidden sites and run herb-ground + `herb_site` derivation AFTER `qi.layer3` blessed lands are stamped (factoring `l3_d` and `l3_pushes` into `d_eff`, picking `main_herb` from the place's actual `herb_grounds`). (2) Remove fabricated default `cycle` on hidden `secret_realm`s (and unscheduled famous sites) — copy `cycle` ONLY when authored in JSON (`world_builder.gd:746-785`), updating `wave14_5b_worldgen.rs`. (3) In `worldgen_player.rs` + `ticker/{helpers,turn_verbs}.rs`, implement `seed_initial_map_knowledge` (`MapKnowledge.start`: cities, sect seats, famous non-hidden sites, home-region non-hidden places, start/home `p.visited`) and export `mark_person_visited_and_known` (`IC-W15-M3-INT-01`).
- **Writable files:** `src/worldgen.rs`, `src/worldgen_history_events.rs`, `src/worldgen_sites.rs`, `src/worldgen_player.rs`, `src/ticker/helpers.rs`, `src/ticker/turn_verbs.rs`, `tests/wave14_5b_worldgen.rs`, `tests/wave15_5b_ratings_worldgen.rs`
- **Mandatory Regression Test (`wave15_5b_ratings_worldgen.rs`):** Fresh `generate_world` -> assert 14/14 famous & 28/28 hidden places have `temp_c.is_some()` & `rain_mm.is_some()`, `herb_site.main_herb` is a member of `herb_grounds`, 0/28 hidden places have fabricated `cycle`, `session.knowledge["places"]` is pre-seeded with cities/sect seats/famous/home-region places, and `p.visited` includes start location and expands on travel.

### 7.3 `5B` P2 Root Causes (`15`)

- **`RC15-5B-10` `[P2]` `[PRE-EXISTING]` (`R8_N12-P2-1`, `R8_H12-P2-4`) — `run_s9_traits` enforces opposed traits only on empty legacy `p.traits` and skips `sync_natal_pause`:**
  - *Why:* `ticker/gd_bridge.rs:410-455` checked `p.traits.len() >= 2` (0/5,112 in `y200_prestate.json`!), restricted to `is_player || cast_key.is_some()` and binary pairs, and never called `sync_natal_pause` when fading `gained`/`coping` traits (`npc_traits.gd:2049`).
  - *Sibling sweep:* Checked `sim-rules/src/character/traits.rs:98,156`.
  - *Fix:* Enforce full `opposed_v2` groups (including 3+ groups) and per-trait `TraitDef.opposed` across `p.npc_traits` (all living people) as well as legacy `p.traits`, and call `sync_natal_pause` whenever gained/coping traits expire (`src/ticker/gd_bridge.rs`).
- **`RC15-5B-11` `[P2]` `[PRE-EXISTING]` (`R8_N12-P2-2`) — `god_mode::op_found_sect` allows embodied player as founder and leaves `sect.capacity = None`:**
  - *Why:* `god_mode/ops_world_shatter.rs:34-155` omitted oracle `god_mode_ops.gd:5445-5446` (`player_cannot_found_sect`) and omitted initial `sect.capacity`.
  - *Sibling sweep:* Checked `ops_world_sects.rs` and `ops_world_shatter.rs`.
  - *Fix:* Reject `("player_cannot_found_sect", "Detach from embodied host before founding a sect via God Mode.")` when `host.db.ledger.player_id() == Some(founder_pid) || p.is_player`, and initialize `sect.capacity` from minor-sect defaults (`src/god_mode/ops_world_shatter.rs`).
- **`RC15-5B-12` `[P2]` `[REGRESSION]` (`R8_N12-P2-3`, `R8_H12-P2-3`, `IC-W15-M3-INT-04`) — `state_revision` reverts backwards on rollback and never bumps on season end or lifecycle transitions:**
  - *Why:* `god_mode/checkpoint.rs:227,326` stored `state_revision` inside `db.world.w_observer_state` and replaced `host.db` on rollback without advancing the counter; `execute_season` (`ticker/mod.rs:365-380`) and `lifecycle.rs` (`possess_npc`, `end_playthrough`, `finalize_sandbox_death`, `enable_sandbox_mode`) never called `bump_state_revision` (oracle `game_session.gd:1866,14499,15420`).
  - *Sibling sweep:* Checked every caller of `bump_state_revision`.
  - *Fix:* Export `pub(crate) fn bump_state_revision(db: &mut WorldDb)` in `ticker/helpers.rs`; call it at end of `execute_season`, on all 4 lifecycle transitions, and after `restore_latest_checkpoint` setting `state_revision = prev_rev.max(restored_rev).saturating_add(1)` (`src/ticker/helpers.rs`, `src/ticker/mod.rs`, `src/lifecycle.rs`, `src/god_mode/checkpoint.rs`).
- **`RC15-5B-13` `[P2]` `[PRE-EXISTING]` (`R8_N12-P2-4`) — `soak_runner_eval` decouples `pass_prose_en`/`pass_prose_vi` from entropy/dup/top-10 gates and omits entity masking/normalization:**
  - *Why:* `soak_runner_eval.rs:98-102,294-295` split unmasked case-sensitive headlines on whitespace only and passed `pass_prose_{en,vi}` on hygiene alone instead of composite gates (`phase4_gate2_soak.gd:1170-1290,8267-8282`).
  - *Sibling sweep:* Checked `soak_runner_metrics.rs` headline collection.
  - *Fix:* Normalize headlines (lowercase, split on `' , ; : — . ( )'`, mask known person/sect/place names) in `compute_headline_stats` and gate `pass_prose_en`/`pass_prose_vi` on hygiene + `pass_entropy_ge_0_85` + `pass_top10_stem_le_0_08` + `pass_exact_dup_le_0_015` (`src/soak_runner_eval.rs`, `src/soak_runner.rs`).
- **`RC15-5B-14` `[P2]` `[PRE-EXISTING]` (`R8_N12-P2-5`, `R8_H12-P2-5`) — `detect_blocker` omits `!player.alive` and `playthrough_status == "ended"`:**
  - *Why:* `ticker/helpers.rs:677-679` checked only `session.life_over`, diverging from `views/lifecycle_modals.rs:42` and oracle `is_life_over()` (`game_session.gd:1015`).
  - *Sibling sweep:* Aligned with `5A` `RC15-5A-10` & `RC15-5A-60`.
  - *Fix:* Check `session.life_over || session.playthrough_status == "ended" || player_opt.is_some_and(|p| !p.alive)` in `detect_blocker` (`src/ticker/helpers.rs`).
- **`RC15-5B-15` `[P2]` `[PRE-EXISTING]` (`R8_C02-P2-05`, `IC-W15-M3-INT-02`) — Player Natal Treasure growth ignores Cap #3 x2, attunement-season skip, unslotted pause, and lost-item severance (+8 TM):**
  - *Why:* `ticker/helpers_player.rs:173-199` always added `1.0` instead of porting oracle `step_natal_nourishment` (`refinery.gd:3325-3373`).
  - *Sibling sweep:* Paired with `5A` `RC15-5A-46` stamping `natal_attuned_this_season` on `attune_natal`.
  - *Fix:* Skip when `natal_attuned_this_season == cur_abs`, add `2.0` when holding Cap #3 (else `1.0`), pause (`natal_paused = true`) when unslotted/unequipped, and sever with `+8.0` `tam_ma` when the natal item is lost or destroyed (`src/ticker/helpers_player.rs`).
- **`RC15-5B-16` `[P2]` `[REGRESSION]` (`R8_C02-P2-11`, plus `5B` half of `R8_C02-P2-04`) — Every failed talisman draw receives Calligrapher refund & loses `origin_market`:**
  - *Why:* `ticker/turn_verbs_craft.rs:536-547` applied `calligrapher_fail_refund` (`0.5`) unconditionally on failure without checking the Calligrapher trait (`talismans.gd:1519-1523`), and line 583 left `origin_market: None`.
  - *Sibling sweep:* Checked `actions/refining_sealing.rs:568` (already checks Calligrapher!).
  - *Fix:* Gate `refund_frac` strictly on holding the Calligrapher trait (`calligrapher`), and propagate `origin_market` from consumed crafting materials onto the drawn talisman (`src/ticker/turn_verbs_craft.rs`).
- **`RC15-5B-17` `[P2]` `[PRE-EXISTING]` (`R8_C02-P2-12`) — Talisman drawing never gives bonus yield:**
  - *Why:* `ticker/turn_verbs_craft.rs:425` hardcoded `out_spec.qty.max(1)`, omitting oracle `+1` for Calligrapher, `+1` on `p_altar`, and `+1` on `p_crit` (`talismans.gd:1512-1517`).
  - *Sibling sweep:* Checked `plan_draw` output fields in `sim-rules/src/crafting/talismans.rs`.
  - *Fix:* Apply Calligrapher `+1`, `p_altar` roll `+1`, and `p_crit` (`khi_van`) roll `+1` on successful draw (`src/ticker/turn_verbs_craft.rs`).
- **`RC15-5B-18` `[P2]` `[PRE-EXISTING]` (`R8_N12-P2-6`, `R8_H12-P2-11`, `IC-W15-M3-02`) — `save.rs` never validates `meta.schema_version` and omits `meta.year` parity in `decode_ttd2`:**
  - *Why:* `decompress_and_verify_ttd2` (`save.rs:232-243`) accepted any `meta.schema_version` (`0`, `999`), and `decode_ttd2` (`save.rs:162-169`) checked `meta.season` & `meta.seed` but omitted `meta.year`. (Note: per `IC-W15-M3-02`, `Sha256(compressed)` stays unchanged to preserve TTD2 v1 format compatibility across `napi-steam`, `save-slots.ts`, and write-locked tests; `1B` cross-checks `meta.{year,season,seed}` against the authenticated payload in `save_world.rs`!)
  - *Sibling sweep:* Checked `save.rs:143-268`.
  - *Fix:* Reject `meta.schema_version != 1` as `SimError::SaveCorrupt` in `decompress_and_verify_ttd2`, and validate `meta.year == payload.year` in `decode_ttd2` (`src/save.rs`).
- **`RC15-5B-19` `[P2]` `[REGRESSION]` (`R8_H12-P2-1`) — `execute_season` schedules live ratings only in Winter even in mortal mode:**
  - *Why:* `ticker/mod.rs:302` gated ratings on `cur_abs % spy_i64 == spy_i64 - 1` unconditionally, whereas oracle `game_session.gd:1853,13164-13181` runs ratings every season in mortal mode and applies `observer_rating_stride: 4` (`observer_mode.json:18`) ONLY in observer mode.
  - *Sibling sweep:* Checked `soak_runner.rs:484` (runs in observer mode, so stride 4 preserves soak performance!).
  - *Fix:* Schedule ratings every season when `!observer_only`, and every `observer_rating_stride` (default 4, Winter) when `observer_only` (`src/ticker/mod.rs`).
- **`RC15-5B-20` `[P2]` `[PRE-EXISTING]` (`R8_H12-P2-2`) — `S10b_dynamic_ages` runs after `S10_news` and discards returned event IDs:**
  - *Why:* `ticker/mod.rs:648-667` ignored `collected.event_ids` (`ht_fall` ruins) and `tick_annual_spring` era/great-power event IDs, preventing them from reaching `SeasonOutcome.highlights` (oracle `world_ticker.gd:1679-1691`).
  - *Sibling sweep:* Checked `ticker/mod.rs` highlight collection and `StepName::ALL` (keep `StepName::ALL` exact 32-hook order!).
  - *Fix:* Append returned `collected.event_ids` and `tick_annual_spring` event IDs into `SeasonOutcome.highlights` right after `S10b_dynamic_ages` without altering `StepName::ALL` order (`src/ticker/mod.rs`, `src/ticker/gd_bridge.rs`).
- **`RC15-5B-21` `[P2]` `[PRE-EXISTING]` (`R8_H12-P2-6`) — `god_mode::op_set_storyteller_rules` clears `bypass_caps` when switching named presets:**
  - *Why:* `god_mode/ops_world_forge.rs:119-145` cleared `storyteller_overrides` and rebuilt from preset defaults, dropping an active `bypass_caps: true` contrary to oracle `storyteller_rules.gd:200`.
  - *Sibling sweep:* Checked `actions/observer.rs:set_storyteller_rules` (mortal vs god_mode).
  - *Fix:* Preserve existing `bypass_caps` (`w_storyteller_rules["bypass_caps"]`) when switching between named non-sandbox presets unless explicitly overridden in `args` (`src/god_mode/ops_world_forge.rs`).
- **`RC15-5B-22` `[P2]` `[PRE-EXISTING]` (`R8_H12-P2-7`) — `worldgen_sites` never records `"reserve:<cid>"` entries in `w_meta["ledger"]`:**
  - *Why:* `worldgen_sites.rs:58-72,168-169` computed keyed reserve picks locally and discarded ledger provenance (oracle `world_builder.gd:824-826`).
  - *Sibling sweep:* Checked `worldgen_history_events.rs` & `worldgen_links.rs` `w_meta["ledger"]` writes.
  - *Fix:* Record `"reserve:{cid}"` (`family`, `candidate`, `place_id`) into `w_meta["ledger"]` for every non-hidden site (`src/worldgen_sites.rs`, `src/worldgen.rs`).
- **`RC15-5B-23` `[P2]` `[PRE-EXISTING]` (`R8_H12-P2-9`) — `top50_war_stats` & `collect_vi_en_events` diverge from oracle headline audit rules:**
  - *Why:* `soak_runner_metrics.rs:385-391` failed any 50y+ run with 0 ended wars (oracle `phase4_gate2_soak.gd:8425`: `y1350_war_ended_count == 0 || top50_war_ended_count >= 1`), and line 442 filtered `ev.news == true` down to 10 hardcoded event types.
  - *Sibling sweep:* Checked `soak_runner_metrics.rs` and `soak_runner_eval.rs`.
  - *Fix:* Align `war_ok` with `total_war_ended == 0 || top50_war_ended >= 1` and audit all `ev.news == Some(true)` headlines in `collect_vi_en_events` (`src/soak_runner_metrics.rs`).
- **`RC15-5B-24` `[P2]` `[PRE-EXISTING]` (`R8_H12-P2-10`) — `run_seed_soak` discards `run_season_batch` results while double-computing alongside Winter ticker ratings:**
  - *Why:* `soak_runner.rs:484-489` computed an extra ratings batch on its own stride and threw away `res` after hashing while `host.step_with_observer` already rolled Winter ratings.
  - *Sibling sweep:* Checked `soak_runner.rs` ratings digest & `ratings_batches_run` counters.
  - *Fix:* Read live ratings batches directly from `host.ticker_rt.rating_service` / `db.ratings` (or roll `res` into `db.ratings` without redundant double-computation) so soak metrics reflect real live-rolled ratings (`src/soak_runner.rs`, `src/soak_runner_ratings.rs`).

### 7.4 `5B` P3 Root Causes (`16`)

- **`RC15-5B-25` `[P3]` `[REGRESSION]` (`R8_N12-P3-1`) — `hydrate_after_load` queries non-existent `world_generation.sections["calendar"]` for `seasons_per_year`:** *Why:* `ticker/runtime.rs:210-220` queried `world_generation.sections["calendar"]` (missing in `world_generation.json`) instead of `cultivation_realms_meta.sections["cultivation"]["seasons_per_year"]`. *Sibling sweep:* Sweep 3 checked all `seasons_per_year` readers. *Fix:* Read `cultivation_realms_meta.sections.get("cultivation").and_then(|c| c.get("seasons_per_year"))` (`src/ticker/runtime.rs`).
- **`RC15-5B-26` `[P3]` `[PRE-EXISTING]` (`R8_N12-P3-2`) — Worldgen omits `region.{centre_tile,population}` and Turn-1 market fields (`hub_place_id`, `hub_tile`, `primary_market_place_id`, dict `regions`, 9 raw classes):** *Why:* `worldgen_topo.rs:24,243-276` and `worldgen_links.rs:412-436` seeded 4 stub classes (`MARKET_CLASSES`) and array `regions`. *Sibling sweep:* Checked `y200_prestate.json` (20/20 regions have `centre_tile`/`population`; markets have all 9 raw classes & hub fields). *Fix:* Populate `region.centre_tile`, `region.population`, market `hub_place_id`/`hub_tile`/`primary_market_place_id`, dict `regions`, and all 9 raw classes (`beast1..2`, `herb1..3`, `ore1..2`, `special1..2`) (`src/worldgen_topo.rs`, `src/worldgen_links.rs`).
- **`RC15-5B-27` `[P3]` `[PRE-EXISTING]` (`R8_N12-P3-3`) — `handle_possess_npc` omits `home_id = location_id` fallback; `handle_new_game` omits `sandbox_latched = true` on non-observer sandbox starts:** *Why:* `lifecycle.rs:258-262,575-591` omitted oracle `game_session.gd:14450` `home_id` fallback and `sync_observer_state(&mut db, "POSSESSED_SANDBOX", Some(true))` on non-observer sandbox starts. *Sibling sweep:* Checked `handle_enable_sandbox_mode` (`lifecycle.rs:628`, already syncs). *Fix:* Set `p.home_id = p.location_id.clone()` when `p.home_id` is empty on `possess_npc`, and call `sync_observer_state(&mut db, "POSSESSED_SANDBOX", Some(true))` on non-observer `canon_preset == "sandbox"` `NewGame` (`src/lifecycle.rs`).
- **`RC15-5B-28` `[P3]` `[REGRESSION]` (`R8_C02-P3-02`, `R8_H12-P3-8`) — `turn_verbs_craft.rs` caps `phu_luc` skill at 10 instead of 9, hardcodes XP curve, and passes empty `materials` to `plan_draw`:** *Why:* `turn_verbs_craft.rs:299-300,403` hardcoded `< 10` (vs `crafting_talismans.json:max_level = 9`) and `100.0 * (lv + 1)` and passed `materials: Vec::new()`. *Sibling sweep:* Checked `crafting_talismans.json`. *Fix:* Read `max_level` (`9`) and XP curve from `gd.crafting_talismans`, and pass resolved inventory materials into `plan_draw` (`src/ticker/turn_verbs_craft.rs`).
- **`RC15-5B-29` `[P3]` `[REGRESSION]` (`R8_H12-P3-1`) — `pass_pool_cover_ge_2s` lacks `- 1e-6` epsilon and fails when unsampled:** *Why:* `soak_runner_eval.rs:292` omitted `- 1e-6` and rejected `!r.pool_cover_sampled` (unlike `soak_runner.rs:405` and oracle `phase4_gate2_soak.gd:8167`). *Sibling sweep:* Checked `soak_runner.rs:405`. *Fix:* Use `(!r.pool_cover_sampled) || (r.pool_below_2s_dips == 0 && r.pool_min_cover_seasons + 1e-6 >= 2.0)` (`src/soak_runner_eval.rs`).
- **`RC15-5B-30` `[P3]` `[REGRESSION]` (`R8_H12-P3-2`) — `ht_turnover` auto-pause uses `max` instead of sum:** *Why:* `soak_runner.rs:447` computed `died_n.max(ascended_n)`. *Sibling sweep:* Checked `soak_runner.rs` auto-pause counters. *Fix:* Use `died_n.saturating_add(ascended_n)` (`src/soak_runner.rs`).
- **`RC15-5B-31` `[P3]` `[REGRESSION]` (`R8_H12-P3-4`) — `is_stale_revision_request` silently accepts malformed integer suffixes:** *Why:* `god_mode/mod.rs:342-349` fell through to `false` on `parse::<i64>().is_err()`. *Sibling sweep:* Checked `god_mode/mod.rs`. *Fix:* Return `true` (reject as stale/invalid) when `strip_prefix("expected_state_revision:")` has an unparseable integer suffix (`src/god_mode/mod.rs`).
- **`RC15-5B-32` `[P3]` `[REGRESSION]` (`R8_H12-P3-5`) — `worldgen_links` seeds `w_npc_arcs` with legacy `"arcs"` key instead of canonical `"active"`:** *Why:* `worldgen_links.rs:560` inserted `"arcs": []` instead of `"active": []` (matching `y200_prestate.json`). *Sibling sweep:* Checked `arcs_store.rs` and `worldgen_links.rs`. *Fix:* Seed `"active": []` alongside `"recent_closed_ids": []`, `"closed_total": 0`, `"fallback_timeout_total": 0` (`IC-W15-M3-01`) (`src/worldgen_links.rs`).
- **`RC15-5B-33` `[P3]` `[PRE-EXISTING]` (`R8_H12-P3-6`) — `pay_from_sect` & rogue-master errand assume `Holder::Player` without checking `ledger.player_id()`:** *Why:* `ticker/helpers_player.rs:382,424` transferred unconditionally to `Holder::Player`. *Sibling sweep:* Checked `helpers_player.rs` (other functions check `ledger.player_id() == Some(pid)`). *Fix:* Resolve `Holder::Player` iff `db.ledger.player_id() == Some(pid)`, else `Holder::Npc(pid)` (`src/ticker/helpers_player.rs`).
- **`RC15-5B-34` `[P3]` `[PRE-EXISTING]` (`R8_C03-P3-1` `5B` half) — `helpers_player.rs:419` mutates `d.tu_vi +=` directly bypassing `tu_vi_step_plan`:** *Why:* Rogue-master errand reward bypassed level-up, tree points, and bottleneck clamping. *Sibling sweep:* Sweep 2 confirmed this is the only remaining `5B` raw `tu_vi +=` site (`5A` fixed in `RC15-5A-29`). *Fix:* Route `tu_vi_gain` through `tu_vi_step_plan` / `apply_tu_vi_gain` (`src/ticker/helpers_player.rs`).
- **`RC15-5B-35` `[P3]` `[PRE-EXISTING]` (`R8_H12-P3-7`) — `run_s10_news` caps promoted headlines at 16 vs 24 in `news_to_dtos`:** *Why:* `ticker/gd_bridge.rs:479` had `added < 16`. *Sibling sweep:* Checked `news_to_dtos` cap (`24`). *Fix:* Align cap to `24` (`src/ticker/gd_bridge.rs`).
- **`RC15-5B-36` `[P3]` `[PRE-EXISTING]` (`R8_H12-P3-9` + Sweeps 1 & 5) — `reset_and_hydrate_ticker_rt` resets `EventEngineConfig::default()` (+ swept `god_mode/ops_npc.rs:226,236` `.lost` & `item_template_id`):** *Why:* `god_mode/checkpoint.rs:201` discarded the host's prior `EventEngineConfig`; sibling sweeps 1 & 5 also found `god_mode/ops_npc.rs:226` missing `it.lost != Some(true)` and `:236` missing `.template` fallback (note: non-mirroring of `op_edit_trait` into legacy empty `p.traits` matches `y200_prestate.json` `0/5,112` and is intentionally kept). *Sibling sweep:* Checked `checkpoint.rs` and `ops_npc.rs`. *Fix:* Clone existing `host.ticker_rt.event_cfg` across `reset_and_hydrate_ticker_rt`, and harden `ops_npc.rs:226,236` with `.lost != Some(true)` and `item_template_id` (`src/god_mode/checkpoint.rs`, `src/god_mode/ops_npc.rs`).
- **`RC15-5B-37` `[P3]` `[PRE-EXISTING]` (`R8_H12-P3-10`) — Empty `pending_event` normalized to `Value::Null` instead of `{}`:** *Why:* `ticker/mod.rs:265` wrote `Value::Null` vs `y200_prestate.json` `{}`. *Sibling sweep:* Checked `lifecycle.rs:clear_all_pending_modals` (`has_real_pending_event` accepts both). *Fix:* Normalize empty pending modal maps to `json!({})` for schema parity with `y200_prestate.json` (`src/ticker/mod.rs`, `src/lifecycle.rs`).
- **`RC15-5B-38` `[P3]` `[PRE-EXISTING]` (`R8_H12-P3-11`) — Multiple living authored `"tong_chu"` members overwrite `sect.leader_id` in table order:** *Why:* `worldgen_history.rs:562-566` overwrote `sect.leader_id` unconditionally when multiple living records mapped to `"tong_chu"`. *Sibling sweep:* Checked `worldgen.rs:151-161` fallback leader picker. *Fix:* Prefer exact `"tong_chu"` > `"last_head"` > `"founder"` and highest `(realm_index, level)` tie-break (`src/worldgen_history.rs`).
- **`RC15-5B-39` `[P3]` `[PRE-EXISTING]` (`R8_H12-P3-13`) — `starter_diag` stores string IDs in `known_diagrams` while achievement check reads object `"level"`:** *Why:* `worldgen_player.rs:198` pushed `Value::String(d.id)` while `ticker/helpers_cycles.rs:181` read `d.get("level")`. *Sibling sweep:* Checked all readers of `known_diagrams` in `5B`. *Fix:* Handle both string (`level = 1`) and object entries in `eval_achievement_condition` (`helpers_cycles.rs:181`) and store `{ "id": d.id, "level": 1 }` (or canonical format) consistently (`src/worldgen_player.rs`, `src/ticker/helpers_cycles.rs`).
- **`RC15-5B-40` `[P3]` `[PRE-EXISTING]` (`R8_C03-P3-2`, `IC-W15-M3-03`) — Forced-duel seed & replay ID (`host.next_fight_seq`) repeat after load:** *Why:* `god_mode/ops_world.rs:531,537` used `host.next_fight_seq`, which `host.rs:182` reset to `1` on load without saving. *Sibling sweep:* Paired with `5A` `RC15-5A-54` (`IC-W15-M3-03` Option B). *Fix:* Sync `host.session.next_fight_seq = host.next_fight_seq` and `host.session.active_diagram_preset = host.active_diagram_preset.clone()` in `lifecycle.rs:handle_save_to_slot` before `encode_world_ttd2`, and sync `host.session.next_fight_seq` whenever `ops_world.rs` increments `host.next_fight_seq` (`src/lifecycle.rs`, `src/god_mode/ops_world.rs`).

---

## 8. Sub-Lane `5C` Blueprint — `sim-session` Views & Fight Compile (`37` RCs: `0` P0, `10` P1, `15` P2, `12` P3)

> **Cross-Lane Obligations Included in `5C`:** Implement all 6 additive M4 view contracts (`IC-W15-M4-01`: `ItemCardDto.{charges,max_charges,appraised_lt,lost,planted,is_bt,tier}` in `views/character_inventory.rs`; `IC-W15-M4-02`: `sealable_arts` & `affix_count` in `views/craft_abode_workshop.rs` & `views/craft_abode.rs`; `IC-W15-M4-03`: `MarketShowcaseLotDto.{place_id,place_name}` in `views/world_market.rs` & `AuctionDetailView.{claim_box_here_count,claim_box_place_ids}` in `views/craft_abode_auction.rs`; `IC-W15-M4-04`: `SectView.{player_contribution,player_standing}`, `SectWarDto.{compact_breach,sect_kind}`, `compact_keeper` `expansion` `max = 1.0` in `views/world.rs`; `IC-W15-M4-05`: `GreatProjectSummaryDto.{place_id,owner_player_id,founder_sect_id}` & canonical `ProvinceBuildingDto.id` in `views/world.rs`; `IC-W15-M4-06`: `TieRowDto.{target_sect_id,has_conflicting_pin}`, formation `max_level = skill + 1 + cap15`, `feed_item_ids` `!bound` & drop `"beast_core"|"core"`, dedup `(board_id, offer_id)` in `views/story.rs`, `!p.is_beast` in `views/craft_abode_extra.rs`, monotonic `total_events_count` via `db.events.next_id().saturating_sub(1).max(db.events.len() as u32)` in `views/observer_god.rs`), `IC-W15-M1-BOUNDARY` (`views/fight_compile_sheet.rs:646` `gmath::floori`), `IC-W15-M3-INT-01/03`, plus v1 test migration cluster **`M18`** (`v2/crates/sim-session/tests/v1_migrated_achievements_codex_and_karma.rs`, `<= 780` LOC). *(Informational watch item from `#300` M4: `R8_H18-P3-14` notes `ObserverDashboardView.milestones` currently has no Rust writer; keep schema intact for future milestone population.)*

### 8.1 `5C` P1 Root Causes (`10`)

#### `RC15-5C-01` `[P1]` `[PRE-EXISTING]` — Imported v1 companion beasts with `hatched: false` never fight (and display unhatched)
- **Sources:** `R8_C13-P1-1`
- **Locations:** `v2/crates/sim-session/src/views/fight_companions.rs:98`, `v2/crates/sim-session/src/views/craft_abode.rs:566`
- **Why it happened:** `fight_companions.rs:98` rejected `!b.hatched.unwrap_or(true)` even though v1 writes `"hatched": false` on worldgen companions (`beast_keeper.gd:2032`, confirmed 57/92 active owned beasts in `y200_prestate.json` have `hatched == false`) and v1 `fighter_compiler.gd:2420-2433` never checks `hatched` because living beast records are never eggs (`sim-rules/src/character/beasts.rs:109-111`).
- **Sibling sweep:** Checked `views/craft_abode.rs:566` (displays `hatched` on living beasts — living `PersonRecord` beasts are always hatched!).
- **Structural fix design:** Remove the `!b.hatched.unwrap_or(true)` filter in `views/fight_companions.rs:98` (keep `b.is_beast && b.alive && active_in_combat` + loyalty gate), and report `hatched: true` for living beast `PersonRecord`s in `views/craft_abode.rs:566`.
- **Writable files:** `src/views/fight_companions.rs`, `src/views/craft_abode.rs`, `tests/wave15_5c_fight_compile.rs`
- **Mandatory Regression Test (`wave15_5c_fight_compile.rs`):** Compile `p2210` (owning `p5208` with `hatched: Some(false)`, `alive: true`, `loyalty: 80`) from `y200_prestate.json` -> assert companion `p5208` is compiled into combat profile and `BeastsDetailView` shows it hatched/active.

#### `RC15-5C-02` `[P1]` `[REGRESSION]` — Mortal map collapses to a few pins after the first search discovery
- **Sources:** `R8_C13-P1-2` (`IC-W15-M3-INT-01`)
- **Locations:** `v2/crates/sim-session/src/views/mod.rs:380-405` (callers: `host_views.rs:640`, `views/world.rs:597`, `views/craft_abode_extra.rs:272`, `views/tooltips.rs:96,203`)
- **Why it happened:** Wave 14 `RC14-5C-01` added `if !has_place_knowledge(sess) { return true; }` in `is_place_visible` (`views/mod.rs:391`). Because new v2 games started with empty `knowledge["places"]`, all non-hidden places were visible initially — then the first search discovery wrote `knowledge["places"] = [discovered_id]`, making `has_place_knowledge` flip `true` and collapsing the entire continent map to only that single place + location + home!
- **Sibling sweep:** Audited all 4 callers of `is_place_visible` (`host_views.rs`, `views/world.rs`, `views/craft_abode_extra.rs`, `views/tooltips.rs`) plus outliner & traveler fog (`RC15-5C-05`, `RC15-5C-06`).
- **Structural fix design:** Paired with `5B`'s `seed_initial_map_knowledge` (`MapKnowledge.start` in `worldgen_player.rs` + travel reveal in `ticker/{helpers,turn_verbs}.rs`, `IC-W15-M3-INT-01`): in `views/mod.rs:is_place_visible`, also always treat public baseline places (`city`, `sect_seat`, `famous` non-hidden, plus player's home region non-hidden places when `knowledge["places"]` is non-empty without a full baseline flag) OR rely on seeded `knowledge["places"]` once `worldgen_player.rs` populates it, guaranteeing that discovering 1 secret site strictly EXPANDS visible pins (`after >= before + 1`) and never collapses the map.
- **Writable files:** `src/views/mod.rs`, `tests/wave15_5c_views_fog.rs`
- **Mandatory Regression Test (`wave15_5c_views_fog.rs`):** Start a fresh Mortal game via `generate_world`, count visible pins in `MapSnapshotView`, trigger a search discovery that adds 1 newly discovered place to `knowledge["places"]` -> assert visible pins increase by 1 (never collapsing to 1–3 pins) while undiscovered wild/hidden places stay hidden.

#### `RC15-5C-03` `[P1]` `[REGRESSION]` — `build_world_legends` leaks `secret: true`/`hidden` rows, emits 1,038 rows (incl. 21 arrays) as eras, drops `great_compact`, and `active_era_id` fallback ignores `dynamic_eras` / `end_year: -1`
- **Sources:** `R8_H13-P1-01`, `R8_H13-P2-07`
- **Locations:** `v2/crates/sim-session/src/views/observer_god.rs:259-303,558-575`
- **Why it happened:** Post-base parser read `w_world_ledgers["eras"]`, which in `y200_prestate.json` holds 1,038 mixed chronicle/boundary rows (21 JSON arrays, 39 `secret: true` / `kind: "hidden"` entries, 1,000 non-era events with `end_year: 0`), emitting every non-era & secret row as a concluded era while skipping `dynamic_eras` (`end_year: -1`) and `active_era_id: "great_compact"`.
- **Sibling sweep:** Checked `observer_god.rs:558-575` (`build_observer_dashboard` `active_era_id` fallback had the exact same `eras` + `end_year.is_none()` bug!) and `observer_god.rs:599` (`IC-W15-M4-06(d)` monotonic `total_events_count`).
- **Structural fix design:** Prefer `ledgers.get("dynamic_eras").or_else(|| ledgers.get("era_history"))` before ever falling back to `eras`; filter strictly to JSON objects with `secret != true && kind != "hidden" && kind != "secret"` and valid era fields (`archetype_id`/`era_id` or `ordinal`); treat `end_year < 0` (`-1`) or `None` as currently active (`end_year: None` in DTO), never `0` as a concluded era; and fall back cleanly to `active_era_id` when no structured era array exists.
- **Writable files:** `src/views/observer_god.rs`, `tests/wave15_5c_views_fog.rs`
- **Mandatory Regression Test (`wave15_5c_views_fog.rs`):** Import `y200_prestate.json`, call `WorldLegends` and `ObserverDashboard` -> assert 0 `secret: true` / `hidden` rows appear, 0 `"era_N"` array artifacts appear, active era `"great_compact"` (`start_year: 1200, end_year: None`) is emitted cleanly, and `total_events_count` never shrinks after S11 event pruning.

#### `RC15-5C-04` `[P1]` `[REGRESSION]` — `collect_legend_relics` expects `w_world_ledgers.artifacts` as Array and silently drops all 37 dict relics
- **Sources:** `R8_H13-P1-02`
- **Locations:** `v2/crates/sim-session/src/views/observer_god_helpers.rs:153-204`
- **Why it happened:** Newly split `observer_god_helpers.rs` called `.and_then(Value::as_array)` on `w_world_ledgers["artifacts"]`, which in `y200_prestate.json` is a JSON Object (dict) of 37 relics keyed by `item_id` with holder provenance inside `events.last()`.
- **Sibling sweep:** Checked other `w_world_ledgers` readers in `observer_god_helpers.rs` and `observer_god.rs`.
- **Structural fix design:** Support BOTH `Value::Object` (iterating `(key, entry)` deterministically sorted by `key`) AND `Value::Array` in `collect_legend_relics`, extracting current holder from `holder_name`/`person_name` or falling back to `events.last()`'s `person_name`/`person_id` (`src/views/observer_god_helpers.rs`).
- **Writable files:** `src/views/observer_god_helpers.rs`, `tests/wave15_5c_views_fog.rs`
- **Mandatory Regression Test (`wave15_5c_views_fog.rs`):** Import `y200_prestate.json`, query `WorldLegends` -> assert `relics` includes `"bac_than_an"` (`"Bắc Thần Ấn"`) with holder `"Doãn Ngọc Hành"` and all 37 dict relics parse cleanly.

#### `RC15-5C-05` `[P1]` `[PRE-EXISTING]` — `resolve_outliner_entry` leaks hidden/undiscovered places and unrevealed Mortal NPC coordinates
- **Sources:** `R8_H13-P1-03`, `R8_C13-P3-4`
- **Locations:** `v2/crates/sim-session/src/views/map_snapshot.rs:660-723`, `src/host_views.rs:147`
- **Why it happened:** `resolve_outliner_entry` received neither `session` nor `is_observer` and performed raw lookups on `place_tiles` and `gd.places` (leaking hidden secret realms like `l1509` and raw NPC `location_id` tiles in Mortal mode, violating v1 `game_query.gd:18571`: `"Mortal Outliner pins NEVER unlock visibility"`).
- **Sibling sweep:** Checked `resolve_player_and_abode_tiles` (`RC15-5C-34`) and `build_traveler_clusters` (`RC15-5C-06`) in the same file.
- **Structural fix design:** Pass `session: Option<&SessionState>` and `is_observer: bool` into `resolve_outliner_entry`: omit/mask `tile` (and hidden place entries) whenever `!is_place_visible(pl, session, db, is_observer)`, and for NPC pins in Mortal mode gate `tile` on `can_see_npc_agency(...) && is_place_visible(loc)` (`src/views/map_snapshot.rs`, `src/host_views.rs`).
- **Writable files:** `src/views/map_snapshot.rs`, `src/host_views.rs`, `tests/wave15_5c_views_fog.rs`
- **Mandatory Regression Test (`wave15_5c_views_fog.rs`):** Pin hidden secret realm `l1509` and an agency-hidden distant NPC in Mortal mode -> `MapSnapshotView.outliner` MUST NOT expose `l1509`'s real name/tile or the hidden NPC's tile; in Observer mode, hidden `l1509` stays hidden while non-hidden places resolve.

#### `RC15-5C-06` `[P1]` `[REGRESSION]` — `build_traveler_clusters` omits `is_place_visible` on traveler positions/routes and falls back `place_id` to `dest_str`
- **Sources:** `R8_H13-P1-04`
- **Locations:** `v2/crates/sim-session/src/views/map_snapshot.rs:475-523`
- **Why it happened:** `origin_tile`, `step_tile`, `dest_tile`, and `route_tiles` read unfiltered `all_place_tiles` without `is_place_visible`, leaking hidden secret realms or undiscovered Mortal places on traveler routes, and line 495 fell back `place_id` to `dest_str` even when refusing to teleport `travel_tile` onto `dest_tile`.
- **Sibling sweep:** Checked all tile lookups in `views/map_snapshot.rs`.
- **Structural fix design:** Gate `origin_tile`, `step_tile`, `dest_tile`, and every `route_tiles` waypoint through `is_place_visible(pl, session, db, is_observer)` (suppressing travelers currently inside hidden places and stripping hidden/undiscovered endpoints from `route_tiles`), and remove `.or(dest_str)` from `place_id` (`src/views/map_snapshot.rs`).
- **Writable files:** `src/views/map_snapshot.rs`, `tests/wave15_5c_views_fog.rs`
- **Mandatory Regression Test (`wave15_5c_views_fog.rs`):** Traveler en route to a `hidden: Some(true)` secret realm or undiscovered Mortal place -> `MapSnapshotView.travelers` MUST NOT leak the hidden destination tile in `route_tiles` or `place_id`.

#### `RC15-5C-07` `[P1]` `[REGRESSION]` — `read_fight_prep::resolve_val` skips ownership/realm/category/`scope_gate` validation, and player shield-ward gate is skipped at compile
- **Sources:** `R8_H13-P1-07`, `R8_C13-P3-2`, `R8_C02-P3-06` (plus compiler clamp defense-in-depth for `R8_C02-P1-07`; `IC-W15-M3-INT-03`)
- **Locations:** `v2/crates/sim-session/src/views/fight_compile_talismans.rs:124-125,344,478-497`
- **Why it happened:** `read_fight_prep::resolve_val` blindly accepted any `{template, tier}` object without oracle `Talismans.validate_fight_prep` (`talismans.gd:3050-3069`) checks (`category == "fight_prep"`, matching `use`, `tier <= realm_index`, `scope_gate == "has_slotted_shield_ward"`, and `owned_talisman_qty > 0`), line 124 skipped `has_slotted_shield_ward` when `person.is_player`, and line 344 clamped slotted combat talismans to `max_r` instead of `person.realm_index` for scaled templates.
- **Sibling sweep:** Checked `collect_npc_pouch` (`:641-648`, already checks `scope_gate`) and `fight_compile_phu_bao.rs:306-310`.
- **Structural fix design:** Validate every resolved fight-prep entry (both string token and `{template, tier}` object) against `category == "fight_prep"`, expected `use` (`prep_offense` / `prep_defense`), `tier <= person.realm_index`, `owned_talisman_qty > 0` (for players), and `has_slotted_shield_ward` for BOTH player and NPC (`remove !person.is_player` guard at line 124); also cap scaled combat talismans at `person.realm_index` in `fight_compile_talismans.rs:344` (`src/views/fight_compile_talismans.rs`).
- **Writable files:** `src/views/fight_compile_talismans.rs`, `tests/wave15_5c_fight_compile.rs`
- **Mandatory Regression Test (`wave15_5c_fight_compile.rs`):** Player with forged `{template: "huyen_thuan_phu", tier: 4}` on Realm 0 or without a slotted shield ward -> compiler MUST reject and emit `shield_prep_pts == 0`; unequipping shield ward after arming `huyen_thuan_phu` drops `shield_prep_pts` to `0`; unowned prep object is ignored.

#### `RC15-5C-08` `[P1]` `[REGRESSION]` — `completed_year.is_some()` misclassifies v1 sentinel `0` as completed across 7/12 Great Projects
- **Sources:** `R8_H13-P1-05`
- **Locations:** `v2/crates/sim-session/src/host_views.rs:393-395,423-427,664-665`
- **Why it happened:** Wave 14 added `gp.completed_year.is_some()`, treating v1's unset sentinel `completed_year: 0` (verified on 7/12 uncompleted GPs in `y200_prestate.json`: `l12`, `l33`, `l34`, `l39`, `l47`, `l214`, `l874`) as completed — setting `project_completed = Some(true)` and adding `+2.0` completion weight in the `great_projects` map lens.
- **Sibling sweep:** Sweep 4 scanned every `completed_year` reference in `sim-session/src/` — `host_views.rs:394,423,665` are the exact 3 sites.
- **Structural fix design:** Replace all 3 occurrences of `gp.completed_year.is_some()` with `gp.completed_year.is_some_and(|y| y > 0)` (extracted into `fn is_gp_completed(gp: &GreatProjectRecord) -> bool`) (`src/host_views.rs`).
- **Writable files:** `src/host_views.rs`, `tests/wave15_5c_views_fog.rs`
- **Mandatory Regression Test (`wave15_5c_views_fog.rs`):** Import `y200_prestate.json`, build `MapSnapshotView` -> assert `l12`, `l33`, `l34`, `l39`, `l47`, `l214`, `l874` (`completed_year: 0`) have `project_completed == Some(false)` while `l5`, `l21`, `l181`, `l449`, `l1110` (`completed_year: 1200`) have `project_completed == Some(true)`.

#### `RC15-5C-09` `[P1]` `[REGRESSION]` — `build_sect_detail_with_data` duplicates scalar `sect.works_due` onto every active building across held provinces
- **Sources:** `R8_H13-P1-06`
- **Locations:** `v2/crates/sim-session/src/views/world.rs:256-289`
- **Why it happened:** Wave 14 added a province-building fallback in `build_sect_detail_with_data` using `bld.due_lt.unwrap_or(scalar_due)` and `bld.saved_lt.unwrap_or(scalar_saving)`, stamping the sect's entire aggregate scalar `works_due` (e.g., `s1: 7517.97`) onto every single building in every held province, multiplying reported due LT dozens of times.
- **Sibling sweep:** Checked `views/world.rs:240-335` (also implementing `IC-W15-M4-04` in the same function!).
- **Structural fix design:** When `bld.due_lt`/`bld.saved_lt` are absent on individual province buildings, emit `0.0` per building (or attach the sect-level aggregate `scalar_saving`/`scalar_due` as a single dedicated sect-works treasury summary entry, never duplicating `scalar_due` onto N individual buildings!) (`src/views/world.rs`).
- **Writable files:** `src/views/world.rs`, `tests/wave15_5c_views_fog.rs`
- **Mandatory Regression Test (`wave15_5c_views_fog.rs`):** Import `y200_prestate.json`, query `SectDetail("s1")` -> assert `works.iter().map(|w| w.due_lt).sum::<f64>()` does NOT exceed `s1.works_due + 1e-3` (never multiplied by building count).

#### `RC15-5C-10` `[P1]` `[REGRESSION]` — `build_province_detail_for` omits `is_place_visible` on `great_projects` and `seat_place_id` / `seat_tile`
- **Sources:** `R8_H13-P1-08` (plus `IC-W15-M4-05` GP fields & canonical `ProvinceBuildingDto.id`)
- **Locations:** `v2/crates/sim-session/src/views/world.rs:624-663`
- **Why it happened:** Wave 14 gated `places` in `build_province_detail_for` with `is_place_visible` (`:597`) but left `great_projects` (`:624-646`) and `seat_place_id`/`seat_tile` (`:662-663`) unfiltered, leaking hidden/undiscovered places in Mortal mode.
- **Sibling sweep:** Checked `views/world.rs:485-670` and `host_dispatch.rs:216` (`RC15-5C-32`).
- **Structural fix design:** Filter `great_projects` by `db.places.get(gp_place_id).is_some_and(|p| super::is_place_visible(p, session, db, is_observer))`, mask `seat_place_id` and `seat_tile` to `None` when the seat place is not visible, populate `IC-W15-M4-05` fields (`place_id`, `owner_player_id`, `founder_sect_id`), and emit canonical building `kind` for `ProvinceBuildingDto.id` (`src/views/world.rs`).
- **Writable files:** `src/views/world.rs`, `tests/wave15_5c_views_fog.rs`
- **Mandatory Regression Test (`wave15_5c_views_fog.rs`):** In Mortal mode with an undiscovered province seat and a hidden-place Great Project, query `ProvinceDetail` -> assert `great_projects` excludes the hidden-place GP and `seat_place_id`/`seat_tile` are `None` until discovered.

### 8.2 `5C` P2 Root Causes (`15`)

- **`RC15-5C-11` `[P2]` `[REGRESSION]` (`R8_C13-P2-1`, `IC-W15-M3-INT-03`) — Ambush/blind diagram compilation rules diverge from v1 & `FightCompileCtx` needs `pure_arena`/`exclude_belt_pills`:**
  - *Why:* `views/fight_compile_extra.rs:521-535,580` picked the ambush preset before foreseen even when `diagram_always == true` (oracle `diagrams.gd:856-898` uses **foreseen laid** when ambush + `diagram_always`), fell back to foreseen when ambush preset was absent (oracle uses no diagram), and lacked `pure_arena` / `exclude_belt_pills` / `prep_preset_override` flags for `5A`.
  - *Sibling sweep:* Checked `views/fight_compile_slots.rs:410-416` and `fight_compile_loadout.rs:302`.
  - *Fix:* Add `pure_arena`, `exclude_belt_pills`, and `prep_preset_override` to `FightCompileCtx` (`IC-W15-M3-INT-03`); in `fight_compile_extra.rs`, use foreseen preset laid on `ambush && diagram_always`, use no diagram on `ambush && !diagram_always && ambush_preset.is_none()`, and suppress consumables/preps/Phù Bảo/laid diagram under `pure_arena` (`src/views/fight_compile_slots.rs`, `src/views/fight_compile_extra.rs`, `src/views/fight_compile_loadout.rs`, `src/views/fight_compile_phu_bao.rs`, `src/views/fight_compile_talismans.rs`).
- **`RC15-5C-12` `[P2]` `[PRE-EXISTING]` (`R8_C13-P2-2`) — Imported per-art guards in `interaction_flags["art_guards"]` dropped:**
  - *Why:* `views/fight_compile_gear.rs:650-666` and `views/fight.rs:507` read only `person.extras["guard:<aid>"]`, omitting v1 `interaction_flags["art_guards"]` (`fighter_compiler.gd:1259-1270`).
  - *Sibling sweep:* Verified sibling `plain_order` (`fight_compile_slots.rs:643-651`) already reads `interaction_flags`.
  - *Fix:* Fall back to `person.interaction_flags["art_guards"]` in both `fight_compile_gear.rs` and `views/fight.rs` (`src/views/fight_compile_gear.rs`, `src/views/fight.rs`).
- **`RC15-5C-13` `[P2]` `[REGRESSION]` (`R8_C13-P2-3`) — Beast element ignores `combat.strikes` and variant priority:**
  - *Why:* `views/fight_companions.rs:240-256` picked highest element directly instead of calling `resolve_beast_primary_vi` (`:338` in the same file!), misclassifying 3/92 beasts in `y200_prestate.json` (`p2050` ice->wood/chaos, `p2020`/`p2037` ice->water).
  - *Sibling sweep:* Checked `fight_companions.rs:240-355`.
  - *Fix:* Reuse `resolve_beast_primary_vi` (checking `combat.strikes`, then highest variant, then highest base element per `companion_rules.gd:237-258`) for primary element & damage type (`src/views/fight_companions.rs`).
- **`RC15-5C-14` `[P2]` `[REGRESSION]` (`R8_C13-P2-4`) — NPC pill belt left out of power rankings:**
  - *Why:* Wave 14 `RC14-5C-05/06` added `if for_ranking { return; }` at `views/fight_compile_phu_bao.rs:434`, whereas oracle `fighter_compiler.gd:720-769,1916-1942` invokes `_apply_npc_pill_belt` unconditionally OUTSIDE `if not for_ranking`!
  - *Sibling sweep:* Checked `tests/wave14_5c_fight_compile.rs:265,332` (update test assertion to match v1 oracle: player consumables excluded in `for_ranking`, virtual NPC pill belt included!).
  - *Fix:* Remove `if for_ranking { return; }` from `append_npc_pill_belt` (keeping `if is_blind` / `pure_arena` exclusions) and update `wave14_5c_fight_compile.rs` (`src/views/fight_compile_phu_bao.rs`, `tests/wave14_5c_fight_compile.rs`).
- **`RC15-5C-15` `[P2]` `[PRE-EXISTING]` (`R8_C13-P2-5`) — Province breakdowns add unlike quantities (`bd_pop.add("capacity")`, `bd_tax.add("infra")`):**
  - *Why:* `views/world.rs:650,653` called `Breakdown::add` for capacity and infra, summing population+capacity and tax+infra into the breakdown totals contradicting headline DTO fields.
  - *Sibling sweep:* Checked `views/tooltips.rs:82` and all other `Breakdown::add` calls in `views/`.
  - *Fix:* Record `capacity` and `infra` as non-additive notes/separate breakdowns (or `Breakdown::new("province.capacity")` / `Breakdown::new("province.infra")`) so `province.population.total == prov.population` and `province.tax_base.total == prov.production_total` (`src/views/world.rs`).
- **`RC15-5C-16` `[P2]` `[PRE-EXISTING]` (`R8_H13-P2-01`) — `build_place_pins` empty-`db.places` fallback exposes `secret` places unconditionally:**
  - *Why:* `host_views.rs:688-705` did not filter `p.kind != "secret"` and marked `secret` places `is_famous: true`.
  - *Sibling sweep:* Checked live `db.places` branch above it (`:640`, already filtered).
  - *Fix:* Filter out `p.kind == "secret"` in the static `gd.places` fallback and set `is_famous: p.kind == "famous"` (`src/host_views.rs`).
- **`RC15-5C-17` `[P2]` `[REGRESSION]` (`R8_H13-P2-02`) — `npc_pouch_slots` spends free talisman slots before ordinary art slots are full:**
  - *Why:* `views/fight_compile_talismans.rs:388-397` set `used_free = free_tal_rem > 0` before checking `ord_count >= art_cap`, unlike oracle `fighter_compiler.gd:2202-2206`.
  - *Sibling sweep:* Checked player slotted talismans loop immediately above it.
  - *Fix:* Only consume `free_tal_rem` (or set `is_free = true`) for `_from_npc_pouch` slips once `ord_count >= art_cap` (`src/views/fight_compile_talismans.rs`).
- **`RC15-5C-18` `[P2]` `[REGRESSION]` (`R8_H13-P2-03`) — `collect_npc_pouch` omits `item_id`-only `slotted_talismans` entries from `seen_tpls`:**
  - *Why:* `views/fight_compile_talismans.rs:563-578` checked only inline `template_id`/`template` keys without resolving `item_id` against `owned_items`, allowing a different-tier copy of the same template in `talisman_pouch` to double-slot.
  - *Sibling sweep:* Checked lines 322-337 (already resolves `item_id` via `owned_items`).
  - *Fix:* Resolve `item_id`-only entries through `owned_items` + `item_template_id` when building `seen_tpls` (`src/views/fight_compile_talismans.rs`).
- **`RC15-5C-19` `[P2]` `[REGRESSION]` (`R8_H13-P2-04`) — `lifecycle_achievements.rs` consults `player_event_tags` on heir lives & inside `h_up`/`h_rank`, and truncates `event_bt_ages` to integer years:**
  - *Why:* `views/lifecycle_achievements.rs:75-78,165-172,202,485` did not gate `player_event_tags` behind `!session.is_heir_life`, consulted it inside `h_up`/`h_rank` (violating `achievements.gd:165-171,319-325`), and dropped `ev.season / spy` on `event_bt_ages` (`achievements.gd:251-255`).
  - *Sibling sweep:* Checked all milestone helpers in `views/lifecycle_achievements.rs`.
  - *Fix:* Gate legacy event-tag fallback strictly on `!session.is_heir_life`, exclude `player_event_tags` inside `h_up`/`h_rank`, and include fractional `(ev.season as f64) / spy` in `event_bt_ages` (`src/views/lifecycle_achievements.rs`).
- **`RC15-5C-20` `[P2]` `[PRE-EXISTING]` (`R8_H13-P2-05` + Sweep 1) — Missing `it.lost != Some(true)` across 13 fight compiler & item-projection view paths:**
  - *Why:* 10 view/compiler paths listed in `R8_H13-P2-05` (`fight_compile.rs:189,410`, `fight_compile_loadout.rs:290`, `fight_compile_talismans.rs:38,589`, `fight_compile_phu_bao.rs:82,525`, `fight_compile_slots.rs:53,321`, `fight.rs:476`, `character.rs:108`, `character_inventory.rs:115`, `craft_abode_extra.rs:79`, `craft_abode_workshop.rs:150,188,507`) PLUS 3 newly swept siblings from Sweep 1 (`views/character_sheet.rs:228`, `views/fight_compile_extra.rs:649`, `views/lifecycle.rs:411,501`) omitted `it.lost != Some(true)`.
  - *Sibling sweep:* Sweep 1 scanned every `.consigned` site in `views/` and caught all 3 extra siblings.
  - *Fix:* Add a shared `pub(crate) fn is_item_not_lost_or_destroyed(it: &ItemRecord) -> bool` helper in `views/mod.rs` and apply `it.lost != Some(true)` across all 13 view/compiler modules (`src/views/{mod,fight_compile,fight_compile_loadout,fight_compile_talismans,fight_compile_phu_bao,fight_compile_slots,fight_compile_extra,fight,character,character_inventory,character_sheet,craft_abode_extra,craft_abode_workshop,lifecycle}.rs`).
- **`RC15-5C-21` `[P2]` `[REGRESSION]` (`R8_H13-P2-06`) — Direct `.template_id` reads missing v1 `.template` fallback in `lifecycle_codex.rs` & `world_market.rs`:**
  - *Why:* `lifecycle_codex.rs:413,427` and `world_market.rs:468` bypassed `item_template_id(it)`, missing 333 `template`-only items in `y200_prestate.json`.
  - *Sibling sweep:* Sweep 5 verified no other `views/` item `.template_id` reads omit `.template`.
  - *Fix:* Use `super::item_template_id(...)` at all 3 sites (`src/views/lifecycle_codex.rs`, `src/views/world_market.rs`).
- **`RC15-5C-22` `[P2]` `[REGRESSION]` (`R8_H13-P2-08`) — Incomplete `zh_CN` and BCP-47 locale handling in `WorldLegends` & `WikiIndex`:**
  - *Why:* `observer_god.rs:240-290` accepted only `is_vi: bool` (zero `zh_CN`), and `story_wiki.rs:36-356` used exact `"vi" | "zh_CN" | "zh"` matches (breaking `"vi-VN"`/`"zh-CN"`/`"zh-Hans"`), appended English-only glossary stats, and missed `zh_CN` titles on traits/talismans.
  - *Sibling sweep:* Checked `views/tooltips.rs` (folded into `RC15-5C-29`).
  - *Fix:* Normalize BCP-47 prefixes (`starts_with("vi")`, `starts_with("zh")`) across `observer_god.rs` and `story_wiki.rs`, add localized era/summary/glossary-count labels for `vi`/`zh_CN`, and resolve `zh_cn`/`name_zh` fallback where present (`src/views/observer_god.rs`, `src/views/story_wiki.rs`).
- **`RC15-5C-23` `[P2]` `[REGRESSION]` (`R8_H13-P2-09`) — Pinned `"companion"` ties misclassified as `category: "soft"` in `RelationshipsView`:**
  - *Why:* `views/story.rs:585,643-667` listed `"companion"` in `PIN_PRIORITY` but omitted `label_low == "companion"` in the category classifier.
  - *Sibling sweep:* Checked all 6 `PIN_PRIORITY` labels (`dao_lu`, `spouse`, `su_do`, `ket_nghia`, `kin`, `companion`).
  - *Fix:* Add explicit `label_low == "companion" => "companion"` branch in `views/story.rs` (plus populate `IC-W15-M4-06` `TieRowDto.{target_sect_id, has_conflicting_pin}`) (`src/views/story.rs`).
- **`RC15-5C-24` `[P2]` `[REGRESSION]` (`R8_H13-P2-10`) — `world_summary()` ignores all 6 imported v1 `retreat_wake_prefs` keys:**
  - *Why:* `host_dispatch.rs:85-96` read only `"wake_on_event"` and `"wake_on_season_cap"`, silently defaulting both to `true` on `y200_prestate.json` saves carrying v1's 6 keys (`quest_deadline`, `watched_auction`, `upkeep_shortfall`, `heart_demon`, `open_secret_realm`, `ripe_herb`).
  - *Sibling sweep:* Checked `host_dispatch.rs:80-110`.
  - *Fix:* Derive `wake_on_event` fallback from imported v1 event-wake keys (`quest_deadline || watched_auction || upkeep_shortfall || heart_demon || open_secret_realm`) when `"wake_on_event"` is absent, preserving imported `false` preferences (`src/host_dispatch.rs`).
- **`RC15-5C-25` `[P2]` `[REGRESSION]` (`R8_H13-P2-11`, `R8_C13-P3-6`) — `normalize_map_lens` omits aliases for v1's 4 Grand-Sim lens slugs:**
  - *Why:* `host_views.rs:20-35` mapped `"live_dramas"`, `"titans_relics"`, `"legacy_ruins"`, and `"market_auctions"` (accepted by `host_frontend.rs:20-28`) onto `_ => "sect_realms"`.
  - *Sibling sweep:* Checked `host_frontend.rs:20-35` and `host_views.rs:20-35`.
  - *Fix:* Map all 4 v1 Grand-Sim slugs onto their nearest canonical lenses (`live_dramas -> calamity`, `titans_relics -> great_projects`, `legacy_ruins -> danger_beasts`, `market_auctions -> trade_routes`) instead of silently resetting to `sect_realms` (`src/host_views.rs`).

### 8.3 `5C` P3 Root Causes (`12`)

- **`RC15-5C-26` `[P3]` `[REGRESSION]` (`R8_C13-P3-1` + Sweep) — `collect_observer_arcs` leaks all active NPC arcs in Mortal play and misses uppercase `"RESOLVED"`/`"FALLBACK_RESOLVED"`:** *Why:* `observer_god_helpers.rs:249-323` had no Mortal agency gate and matched only lowercase `"resolved"` at `:288` (whereas `arcs.rs` writes uppercase `"RESOLVED"`/`"FALLBACK_RESOLVED"`). *Sibling sweep:* Caught `:288` case-sensitivity bug during live code read! *Fix:* Case-insensitively skip closed states (`"closed"|"ended"|"resolved"|"fallback_resolved"|"cancelled"`) and filter arcs in Mortal mode by `can_see_npc_agency` on leads (`src/views/observer_god_helpers.rs`, `src/views/observer_god.rs`).
- **`RC15-5C-27` `[P3]` `[REGRESSION]` (`R8_C13-P3-3`) — Library pill tags (`second-brewing`) trigger NPC pill belt:** *Why:* `fight_compile_phu_bao.rs:471-477` checked `inline_pill_tag || lib_pill_tag` instead of build entry tags only (`fighter_compiler.gd:740`). *Sibling sweep:* Checked `fight_compile_phu_bao.rs:455-490`. *Fix:* Match `aid == "pill-smoke"` or `inline_pill_tag` only (`src/views/fight_compile_phu_bao.rs`).
- **`RC15-5C-28` `[P3]` `[PRE-EXISTING]` (`R8_C13-P3-5`) — `"Watched"` traveler filter in Mortal play omits tie partners & agency-visible travelers:** *Why:* `map_snapshot.rs:442` filtered `TravelerScope::Watched => is_watched`, narrower than v1 `game_query.gd:19020-19105`. *Sibling sweep:* Checked `map_snapshot.rs:430-465`. *Fix:* In Mortal mode, include watched targets, tie partners, and `can_see_npc_agency`-visible travelers under `TravelerScope::Watched` (`src/views/map_snapshot.rs`).
- **`RC15-5C-29` `[P3]` `[PRE-EXISTING]` (`R8_C13-P3-7`, `R8_H13-P3-01`) — English-only text & missing `zh_CN` titles in tooltips, outliner subtitle, codex, and modals:** *Why:* `tooltips.rs:189,355-520`, `map_snapshot.rs:673`, `lifecycle_codex.rs:218-379`, and `lifecycle_modals.rs` hardcoded English strings and omitted `locale` / `zh_CN`. *Sibling sweep:* Checked all 4 view modules. *Fix:* Thread `locale` cleanly into `lifecycle_codex.rs`, `lifecycle_modals.rs`, `map_snapshot.rs`, and `tooltips.rs`, localizing subtitles/summaries and honoring `vi`/`zh_CN` titles (`src/views/{tooltips,map_snapshot,lifecycle_codex,lifecycle_modals}.rs`, `src/host_dispatch.rs`).
- **`RC15-5C-30` `[P3]` `[PRE-EXISTING]` (`R8_C13-P3-8`) — Codex shows titles and lore of `unknown` recipes, blueprints, techniques, and named items:** *Why:* `lifecycle_codex.rs:195,275,403,419` emitted full title & lore for `state == "unknown"` entries (v1 `codex.gd:266-289` returns only recorded entries / masks unknown). *Sibling sweep:* Checked all 10 books in `lifecycle_codex.rs`. *Fix:* Mask `title` (`"???"` / localized unknown) and redact `summary` whenever `state == "unknown"` across recipes, blueprints, techniques, and named items (`src/views/lifecycle_codex.rs`).
- **`RC15-5C-31` `[P3]` `[PRE-EXISTING]` (`R8_C13-P3-9`) — Companion `nickname` ignored in `fight_companions.rs:309`:** *Why:* Emitted `ent.rec.name` without checking `nickname` (`fighter_compiler.gd:2523-2525`). *Sibling sweep:* Checked `views/craft_abode.rs` beast display. *Fix:* Prefer non-empty `ent.rec.extras.get("nickname")` over `ent.rec.name` (`src/views/fight_companions.rs`).
- **`RC15-5C-32` `[P3]` `[PRE-EXISTING]` (`R8_C13-P3-10`) — Province list `place_count` counts hidden/undiscovered places:** *Why:* `host_dispatch.rs:216` returned raw `prov.places.len()`, leaking hidden secret realms (unlike `views/tooltips.rs:91-97`). *Sibling sweep:* Checked `host_dispatch.rs:205-230`. *Fix:* Count only places satisfying `views::is_place_visible(pl, Some(&self.session), &self.db, self.observer_mode)` (`src/host_dispatch.rs`).
- **`RC15-5C-33` `[P3]` `[REGRESSION]` (`R8_H13-P3-02`) — `build_beasts_detail_with_data` ignores insect `name_vi`:** *Why:* `views/craft_abode.rs:613-618` read only `s.get("name")` without locale-aware `name_vi` fallback (unlike `fight_compile_gear.rs:163`). *Sibling sweep:* Checked `views/craft_abode.rs:605-695` (also implementing `IC-W15-M4-06` `feed_item_ids` & formation `max_level`). *Fix:* Pick `name_vi` when `locale.starts_with("vi")` (fallback `name`), else `name_en`/`name` (`src/views/craft_abode.rs`).
- **`RC15-5C-34` `[P3]` `[PRE-EXISTING]` (`R8_H13-P3-03`) — `resolve_player_and_abode_tiles` skips `is_place_visible` for `abode_tile`:** *Why:* `map_snapshot.rs:640-657` resolved `abode_tile` from unfiltered `all_place_tiles`. *Sibling sweep:* Checked `map_snapshot.rs:635-660`. *Fix:* Gate `abode_tile` lookup on `is_place_visible` (`src/views/map_snapshot.rs`).
- **`RC15-5C-35` `[P3]` `[REGRESSION]` (`R8_H13-P3-04`) — `build_quests_state_for` recomputes `player_loc` inside `db.quests.iter()` loop:** *Why:* `views/story.rs:294-296` resolved `player_loc` per offered quest despite resolving it again at line 321. *Sibling sweep:* Checked `views/story.rs:250-360` (also implementing `IC-W15-M4-06` `(board_id, offer_id)` dedup!). *Fix:* Hoist `player_loc` once above both loops (`src/views/story.rs`).
- **`RC15-5C-36` `[P3]` `[PRE-EXISTING]` (`R8_H13-P3-05`) — `collect_showcase_lots` scans all `db.places` per region `O(R * P)`:** *Why:* `views/world_market.rs:420-427` nested `db.places.iter()` inside `for rv in regions`. *Sibling sweep:* Checked `views/world_market.rs` (also implementing `IC-W15-M4-03` `place_id`/`place_name`!). *Fix:* Collect region IDs into a `BTreeSet<&str>` and scan `db.places` once (`src/views/world_market.rs`).
- **`RC15-5C-37` `[P3]` `[PRE-EXISTING]` (`R8_H13-P3-06` + `IC-W15-M1-BOUNDARY`) — `build_character_detail_with_graphs` secret-realm `location_id` defense-in-depth + `fight_compile_sheet.rs:646` `gmath::floori`:** *Why:* `views/character.rs:246-247` emitted `location_id` without checking `place.hidden == Some(true)` (secret-realm defense-in-depth while preserving non-hidden oracle parity); `views/fight_compile_sheet.rs:646` truncated `pre_sheet.total("artifact_slots") as i64` instead of `gmath::floori` (`#296`). *Sibling sweep:* Checked `views/character.rs` and `views/fight_compile_sheet.rs`. *Fix:* Mask `location_id`/`location_name` to `None` when the NPC's current place has `hidden == Some(true)` in Mortal mode, and switch `fight_compile_sheet.rs:646` to `sim_core::gmath::floori(...)` (`src/views/character.rs`, `src/views/fight_compile_sheet.rs`).

---

## 9. Sub-Lane `6` Blueprint — `v2/edge/**`, `v2/apps/desktop/**`, Non-Locked `v2/tools/**` (`30` RCs: `0` P0, `2` P1, `14` P2, `14` P3)

> **Cross-Lane Obligations Included in `6`:** Implement `IC-W15-M4-07` (`sim-control.js:110` `patch:` -> `settings:`, `settings-store.ts` `window_mode: "fullscreen"` & `audio_{master,sfx,ui}: 80`) and `IC-W15-M1-SETTINGS` (mirror the 7 additive `SettingsView` fields cleanly in `settings-store.ts` defaults/sanitizer/sim-patch). **STRICT EXCLUSION:** NEVER edit write-locked `v2/tools/{v2_check*.py,oracle_diff.py,run_mutation_gate.py,run_rust_mutation_gate.py}`.

### 9.1 `6` P1 Root Causes (`2`)

#### `RC15-6-01` `[P1]` `[REGRESSION]` — Desktop `init-port` settings replay sends `"patch"` instead of `"settings"` and silently swallows `Reply::Error`
- **Sources:** `R8-N14-01`, `R8_H14-P1-01`, `C04-09` (`IC-W15-M4-07`)
- **Locations:** `v2/apps/desktop/src/main/sim-control.js:107-120`, `v2/apps/desktop/scripts/test-desktop-persistence.mjs`
- **Why it happened:** Wave 14 `RC14-6-05` constructed `{ kind: "update_settings", patch: msg.initialSettingsPatch }` in `sim-control.js:110`, whereas `sim-api/src/command.rs:77-80` defines `Command::UpdateSettings { settings: SettingsPatch }` (no `alias = "patch"`). Every `sim.post(settingsReq)` returned `Reply::Error { code: "bad_request" }`, which lines 114-120 silently discarded because they checked only `isPoisonedFault(settingsReply)`. `test-desktop-persistence.mjs` never tested `initialSettingsPatch` against a schema-checking stub.
- **Sibling sweep:** Audited all `update_settings` senders across `v2/apps/desktop/` and `v2/apps/web/` — only `sim-control.js:110` had `"patch"`.
- **Structural fix design:** Change `patch: msg.initialSettingsPatch` to `settings: msg.initialSettingsPatch`, log a structured warning whenever `settingsReply?.kind !== "settings"`, and add an `init-port` replay test validating the exact `command.settings` field shape in `test-desktop-persistence.mjs`.
- **Writable files:** `v2/apps/desktop/src/main/sim-control.js`, `v2/apps/desktop/scripts/test-desktop-persistence.mjs`
- **Mandatory Regression Test (`test-desktop-persistence.mjs`):** Send `init-port` with `initialSettingsPatch` against a mock `sim.post` asserting `parsed.command.kind === "update_settings" && typeof parsed.command.settings === "object" && !("patch" in parsed.command)` and verifying `Reply::Error` emits a warning instead of silent drop.

#### `RC15-6-02` `[P1]` `[REGRESSION]` — `sim-process.js` loses saves on immediate clean quit after world-replacing commands AND default-world `post` mutations (elevated from P2)
- **Sources:** `C04-02`, `R8_H14-P2-01`
- **Locations:** `v2/apps/desktop/src/main/sim-process.js:186-202,352-377,420-436`, `v2/apps/desktop/src/main/sim-protocol.js:12-24`
- **Why it happened:** Two interacting Wave 14 `RC14-6-06` defects in `sim-process.js`: (1) World-replacing commands (`new_game`, `succeed_life`, `possess_npc`, `set_observer_mode`, `finalize_sandbox_death`) set `worldDirtySinceAutosave = false` and wrote only `crash-recovery.ttd2` (which `finishQuit` deletes on clean exit!), so quitting immediately after character creation or heir succession drops the new world (violating ADR-0011:174 & v1 `autosave_on_quit`); (2) `post` mutations / season-advancing commands on the default `SimHost::new(seed)` world called `markWorldDirty()` without setting `hasLoadedWorld = true`, so `flushAutosaveOnShutdown()` and `flushOutgoingAutosaveBeforeReplace()` returned early and silently dropped seasons 1–3!
- **Sibling sweep:** Checked both `rawBytes === true` (`:352-377`) and JSON (`:420-436`) paths in `sim-process.js` and `WORLD_REPLACE_COMMANDS` in `sim-protocol.js` (`load_ttd2` is already on disk and `end_playthrough` is ended — those two legitimately stay clean; `new_game`, `succeed_life`, `possess_npc`, `set_observer_mode`, `finalize_sandbox_death` produce new unsaved state!).
- **Structural fix design:** (1) Set `hasLoadedWorld = true` inside `markWorldDirty()` (so any mutating/season-advancing `post` on a default world is flushed on shutdown & pre-replace). (2) Distinguish `LOAD_FROM_DISK_COMMANDS` (`load_ttd2`, `end_playthrough` -> `worldDirtySinceAutosave = false`) from state-creating world-replace commands (`new_game`, `succeed_life`, `possess_npc`, `set_observer_mode`, `finalize_sandbox_death` -> keep `worldDirtySinceAutosave = true` so `flushAutosaveOnShutdown` rotates an on-quit autosave without clobbering the pre-replace ring during the command itself!).
- **Writable files:** `v2/apps/desktop/src/main/sim-process.js`, `v2/apps/desktop/src/main/sim-protocol.js`, `v2/apps/desktop/scripts/test-desktop-persistence.mjs`
- **Mandatory Regression Test (`test-desktop-persistence.mjs`):** (a) Dispatch `new_game` / `succeed_life`, then immediately send `shutdown` -> assert a rotating `autosave_N.ttd2` is written for the new world; (b) on a fresh default world (without prior `new_game`/`step`), dispatch `pass_season` via `post`, then `shutdown` -> assert `flushAutosaveOnShutdown` writes `autosave_N.ttd2`; (c) `load_ttd2` followed by immediate `shutdown` still does NOT clobber the ring.

### 9.2 `6` P2 Root Causes (`14`)

- **`RC15-6-03` `[P2]` `[REGRESSION]` (`R8-N14-02`) — `before-quit` does not drain in-flight `save-slots.ts` / `settings-store.ts` atomic writes before `verifyCloudSaves` & `app.quit()`:**
  - *Why:* Neither `save-slots.ts` (`slotOpQueues`) nor `settings-store.ts` (`settingsQueues`) exported a drain barrier, so `index.ts:365-450` called `steam.verifyCloudSaves(savesDir)` and `app.quit()` while manual saves or `settings.json` writes were mid-rename/backoff.
  - *Sibling sweep:* Checked both `slotOpQueues` (`save-slots.ts:30`) and `settingsQueues` (`settings-store.ts:237`).
  - *Fix:* Export `drainAllSaveSlotOps(): Promise<void>` and `drainAllSettingsWrites(): Promise<void>` (bounded by timeout) and `await Promise.allSettled([drainAllSaveSlotOps(), drainAllSettingsWrites()])` in `before-quit` BEFORE `verifyCloudSaves` and `app.quit()` (`apps/desktop/src/main/{index,save-slots,settings-store}.ts`).
- **`RC15-6-04` `[P2]` `[REGRESSION]` (`R8-N14-03`) — `pendingRestartDelivery` 15 s timeout emits `ttd:sim-crashed` without killing/clearing wedged `simProcess` or resetting `simPortBrokered`:**
  - *Why:* `sim-broker.ts:233-245` cleared only `pendingRestartDelivery`, leaving the hung utilityProcess assigned to `simProcess` and `simPortBrokered = true`, stranding all retry attempts.
  - *Sibling sweep:* Checked `clearSimProcess()` and `brokerSimPort()` (`sim-broker.ts:166-265`).
  - *Fix:* Inside the 15 s timeout callback, kill `simProcess`, clear `simProcess = null`, reset `simPortBrokered = false`, and mark recovery pending before emitting `ttd:sim-crashed` (`apps/desktop/src/main/sim-broker.ts`).
- **`RC15-6-05` `[P2]` `[REGRESSION]` (`R8-N14-04`) — `isExistingTargetValidForBackup` runs outside Windows `EPERM`/`EBUSY`/`EACCES` retry loop in `save-slots.ts`:**
  - *Why:* `save-slots.ts:316` awaited `isExistingTargetValidForBackup(targetPath)` once before entering the retry loop at line 318 (unlike `sim-persistence.js:66-79`, which runs it inside the retry loop).
  - *Sibling sweep:* Checked `settings-store.ts` (rename only, no `.bak` read) and `sim-persistence.js` (already inside retry loop).
  - *Fix:* Move `isExistingTargetValidForBackup(targetPath)` inside the retry loop (`EPERM`/`EBUSY`/`EACCES` retryable) in `writeAtomicBytes` (`apps/desktop/src/main/save-slots.ts`).
- **`RC15-6-06` `[P2]` `[REGRESSION]` (`R8-N14-05`) — Shallow top-level spread in `writeSettingsFile` wipes sibling `profile` fields on partial writes:**
  - *Why:* `settings-store.ts:271-274` spread `{ ...existing.settings, ...incoming }`, causing `{ profile: { completed_runs: 3 } }` to erase `profile.achievements` and vice versa.
  - *Sibling sweep:* Checked all nested fields in `sanitizeDesktopSettings` (`profile` is the only nested object; `tooltip_lock` is an array replaced atomically).
  - *Fix:* Deep-merge `profile`: when both `existing.settings.profile` and `incoming.profile` are objects, merge `{ ...existingProfile, ...incomingProfile }` before `sanitizeDesktopSettings` (`apps/desktop/src/main/settings-store.ts`).
- **`RC15-6-07` `[P2]` `[REGRESSION]` (`R8-N14-06`) — `ttd:settings-write` applies unvalidated `window_mode`; `ttd:window-mode-set` ignores `writeSettingsFile` failure:**
  - *Why:* `ipc-handlers.ts:133-162` checked `"window_mode" in rawSettings` on the unsanitized input (coercing invalid strings to `"windowed"` while disk kept `"fullscreen"`) and ignored `await writeSettingsFile(...)` returning `false` in `ttd:window-mode-set`.
  - *Sibling sweep:* Checked all IPC handlers in `ipc-handlers.ts`.
  - *Fix:* Sanitize first (`const clean = sanitizeDesktopSettings(rawSettings)`), apply `window_mode` only if `"window_mode" in clean`, and in `ttd:window-mode-set` require `const persisted = await writeSettingsFile(...)` to succeed (or return `persisted && applied`) (`apps/desktop/src/main/ipc-handlers.ts`).
- **`RC15-6-08` `[P2]` `[REGRESSION]` (`R8-N14-07`) — `copyDirClean` and Electron dist copy drop all symlinks, breaking macOS `.app` and Linux `.so` packaging:**
  - *Why:* `pack-dir.mjs:107-125,175-199` checked only `entry.isDirectory()` and `entry.isFile()`, silently skipping `entry.isSymbolicLink()`, which breaks macOS `Electron.app` framework symlinks and Linux versioned `.so` symlinks.
  - *Sibling sweep:* Checked both `copyDirClean` and the top-level Electron copy loop in `pack-dir.mjs`.
  - *Fix:* Handle `else if (entry.isSymbolicLink()) { fs.symlinkSync(fs.readlinkSync(s), d); }` in both loops (removing existing target if present) (`apps/desktop/scripts/pack-dir.mjs`).
- **`RC15-6-09` `[P2]` `[REGRESSION]` (`R8-N14-08`, `R8_H14-P3-07`) — `pack-dir.mjs` silently skips writing `y200_prestate.ttd2` on `save_snapshot` error:**
  - *Why:* `pack-dir.mjs:293-300` lacked an `else { throw new Error(...); }` on the `snap.kind === "save_snapshot"` check, bypassing `--allow-missing-ttd2` fail-closed enforcement.
  - *Sibling sweep:* Checked `impRes` check right above it (already has `else { throw ... }`).
  - *Fix:* Add explicit `else { throw new Error(\`save_snapshot failed during pre-encode: ${JSON.stringify(snap)}\`); }` so `--allow-missing-ttd2` gates all failure modes uniformly (`apps/desktop/scripts/pack-dir.mjs`).
- **`RC15-6-10` `[P2]` `[REGRESSION]` (`R8-N14-09`) — Case-insensitive `.TTD2` discovery in `listSaveSlots` vs hardcoded lowercase `.ttd2` in `readSaveSlot`/`deleteSaveSlot`:**
  - *Why:* `save-slots.ts:460-471` matched `toLowerCase().endsWith(".ttd2")` while `readSaveSlot` (`:481`) and `deleteSaveSlot` (`:566`) hardcoded `${slotId}.ttd2`, breaking uppercase `.TTD2` files on Linux/case-sensitive APFS and allowing duplicate `slot_id` rows.
  - *Sibling sweep:* Checked `readSaveSlot`, `deleteSaveSlot`, and `listSaveSlots` in `save-slots.ts`.
  - *Fix:* Add `resolveSlotFilePath(savesDir, slotId)` scanning matching case-variant `.ttd2` filenames when exact `${slotId}.ttd2` is absent, and deduplicate `listSaveSlots` by `slot_id` (preferring exact lowercase `.ttd2` then newest mtime) (`apps/desktop/src/main/save-slots.ts`).
- **`RC15-6-11` `[P2]` `[REGRESSION]` (`R8-N14-10`) — `_max_source_mtime` checks `_SKIP_SOURCE_DIRS` against full absolute `p.parts`:**
  - *Why:* `v2/tools/compare_gates.py:132-143` checked `p.parts` (including ancestor directories above the repo root like `/build/` or `/dist/`), skipping 100% of source files under such CI workspace paths while still reading `config_files`.
  - *Sibling sweep:* Checked `apps/desktop/scripts/release-rss-check.mjs` mtime walker (walks via relative recursion — unaffected).
  - *Fix:* Check `any(part in _SKIP_SOURCE_DIRS for part in p.relative_to(root).parts)` and add unit test in `v2/tools/tests/test_compare_gates.py` (`v2/tools/compare_gates.py`, `v2/tools/tests/test_compare_gates.py`).
- **`RC15-6-12` `[P2]` `[REGRESSION]` (`R8_H14-P2-02`) — `finishQuit()` deletes `crash-recovery.ttd2` unconditionally even after forced `proc.kill()` timeout:**
  - *Why:* `index.ts:383,435-443` always called `cleanupCrashRecoveryFiles()` inside `finishQuit()`, wiping the last recovery snapshot even when `sim-process` hung and was forcibly killed before finishing its shutdown autosave.
  - *Sibling sweep:* Checked `index.ts` startup recovery cleanup (`:467` — leave intact only when clean exit succeeded).
  - *Fix:* Track `let cleanSimExit = false` (set `true` only when `proc.once("exit", (code) => ...)` fires before `killTimer` with `code === 0`, or when `proc === null`), and call `cleanupCrashRecoveryFiles()` ONLY when `cleanSimExit` (`apps/desktop/src/main/index.ts`).
- **`RC15-6-13` `[P2]` `[REGRESSION]` (`R8_H14-P2-03`) — Packaged retail binary accepts ambient `TTD_ALLOW_PACKAGED_SMOKE=1` without build-time smoke marker:**
  - *Why:* `index.ts:36-38,87-90` and `security.ts:29-41` let any retail packaged binary accept ambient `TTD_ALLOW_PACKAGED_SMOKE=1` to redirect `userData` or `TTD_STEAM_APP_ID`.
  - *Sibling sweep:* Checked `pack-dir.mjs` `--with-smoke-fixtures` build path.
  - *Fix:* Stamp `ttdSmokeBuild: true` into `app.asar/package.json` ONLY when `pack-dir.mjs` is invoked with `--with-smoke-fixtures`, and require BOTH `pkg.ttdSmokeBuild === true` AND `TTD_ALLOW_PACKAGED_SMOKE === "1"` (and `--smoke-exit` for `userData` override!) when `app.isPackaged === true` (`apps/desktop/scripts/pack-dir.mjs`, `apps/desktop/src/main/{index,security}.ts`).
- **`RC15-6-14` `[P2]` `[REGRESSION]` (`R8_H14-P2-04`) — `writeSaveSlot()` validates a zero-copy `Uint8Array` view before async queue execution (TOCTOU):**
  - *Why:* `save-slots.ts:505` wrapped `payload` with `Buffer.from(payload.buffer, payload.byteOffset, payload.byteLength)` sharing caller memory across the async queue boundary.
  - *Sibling sweep:* Checked all payload decoders in `save-slots.ts`.
  - *Fix:* Copy via `Buffer.from(payload)` so the validated bytes are immutable before enqueueing (`apps/desktop/src/main/save-slots.ts`).
- **`RC15-6-15` `[P2]` `[PRE-EXISTING]` (`R8_H14-P2-05`) — `export_combat_oracle.gd` `_export_not_run_skips()` matches `"not run"` without verifying effect key `ek`:**
  - *Why:* `v2/tools/export_combat_oracle.gd:730-734` checked only `str(um).contains("not run")`, allowing any unrelated `not run` entry in `bfc.unmodelled` to satisfy the check vacuously.
  - *Sibling sweep:* Checked other `_export_*` checks in `export_combat_oracle.gd`.
  - *Fix:* Require `str(um).contains(str(ek)) and str(um).contains("not run")` (`v2/tools/export_combat_oracle.gd`).
- **`RC15-6-16` `[P2]` `[REGRESSION]` (`C04-05`, `C04-10`, `R8_H14-P3-06`, `IC-W15-M4-07`, `IC-W15-M1-SETTINGS`) — Desktop `window_mode: "windowed"` and audio defaults `100` diverge from v1 (`"fullscreen"`, `80`) and Rust (`80`):**
  - *Why:* `settings-store.ts:62-77` defaulted `window_mode` to `"windowed"` (vs v1 `ui_windows.json:22` `"fullscreen"`) and `audio_{master,sfx,ui}` to `100` (vs v1 `ui_windows.json:42` & Rust `sim-api/src/settings.rs:51-55` `80`). Confirmed `index.ts:133` already skips `applyWindowMode` in `IS_SPIKE_MODE || IS_SMOKE_EXIT_MODE`.
  - *Sibling sweep:* Also mirror the 7 additive `IC-W15-M1-SETTINGS` fields in `settings-store.ts` defaults/sanitizer/sim-patch cleanly.
  - *Fix:* Set `window_mode: "fullscreen"`, `audio_master: 80`, `audio_sfx: 80`, `audio_ui: 80`, add sanitization/defaults/patch forwarding for the 7 `IC-W15-M1-SETTINGS` fields, and update `test-desktop-persistence.mjs:309` (`apps/desktop/src/main/settings-store.ts`, `apps/desktop/scripts/test-desktop-persistence.mjs`).

### 9.3 `6` P3 Root Causes (`14`)

- **`RC15-6-17` `[P3]` `[REGRESSION]` (`R8-N14-13`) — Crash-recovery restore never falls back to `crash-recovery.ttd2.bak`:** *Why:* `sim-control.js:68-95` checked only `recoveryPath`, ignoring `${recoveryPath}.bak` written by `sim-persistence.js:67-78`. *Sibling sweep:* Checked `cleanupCrashRecoveryFiles` (`index.ts:160`, cleans both). *Fix:* Try `recoveryPath` first; if missing or `loadTtd2Bytes` fails (non-poisoned), fall back to `${recoveryPath}.bak` (`apps/desktop/src/main/sim-control.js`).
- **`RC15-6-18` `[P3]` `[REGRESSION]` (`R8-N14-14`, `R8_H14-P3-02`) — `deleteSaveSlot` allows deleting reserved `autosave_1..3` without cross-process guard:** *Why:* `save-slots.ts:562-577` omitted `isReservedAutosaveSlotId(slotId)` enforced in `writeSaveSlot` (`:533`), risking races against `sim-process` autosave rotations. *Sibling sweep:* Checked `writeSaveSlot` & `deleteSaveSlot`. *Fix:* Reject `isReservedAutosaveSlotId(slotId)` in `deleteSaveSlot` (`apps/desktop/src/main/save-slots.ts`).
- **`RC15-6-19` `[P3]` `[REGRESSION]` (`R8-N14-15`, `R8_H14-P3-05`) — `CloudSaveDigest` in `steam-controller.ts` omits `ioError?: boolean`:** *Why:* `cloud_sync.rs:47` & `preload/index.ts:33` emit/declare `ioError`, forcing an ad-hoc cast in `security.ts:219-221`. *Sibling sweep:* Checked `steam-controller.ts` and `security.ts`. *Fix:* Add `ioError?: boolean;` to `CloudSaveDigest` and simplify `security.ts:220` to `entry.ioError === true` (`apps/desktop/src/main/{steam-controller,security}.ts`).
- **`RC15-6-20` `[P3]` `[REGRESSION]` (`R8-N14-16`, `R8_H14-P3-01`) — `rawBytes` fast-path `looksLikeFault` false-positives on non-whitelisted valid reply kinds:** *Why:* `sim-process.js:336-354` skipped command bookkeeping whenever `looksLikeFault` matched without checking `faultVal.kind === "error" || faultVal.kind === "sim_fault"`. *Sibling sweep:* Checked `sim-protocol.js:58-59`. *Fix:* Expand `NON_FAULT_REPLY_KIND_RE` (`action_ack|settings|frontend_state`) AND check `const isActualFault = faultVal?.kind === "error" || faultVal?.kind === "sim_fault"` before skipping command bookkeeping (`apps/desktop/src/main/{sim-process,sim-protocol}.js`).
- **`RC15-6-21` `[P3]` `[REGRESSION]` (`R8-N14-17`) — macOS `peak_rss_mib()` shells out to `ps -o rss=` with no timeout:** *Why:* `v2/edge/sim-cli/src/soak_cmd.rs:355-373` called `.output()` with no timeout (note: `sim-cli` enforces `#![forbid(unsafe_code)]`, precluding raw `unsafe { libc::getrusage }`). *Sibling sweep:* Checked Windows `peak_rss_mib` (`:310-352`, already uses 5 s bounded polling). *Fix:* Add the same 5 s bounded `try_wait` + `kill()` guard on macOS `ps` and document the `#![forbid(unsafe_code)]` constraint (`v2/edge/sim-cli/src/soak_cmd.rs`).
- **`RC15-6-22` `[P3]` `[PRE-EXISTING]` (`R8-N14-18`) — `Promise.race([measureFlow(), childExitPromise])` leaves losing rejected promise unhandled:** *Why:* `measure_desktop_rss.mjs:139-145,422-427` rejects both promises on early Electron exit, leaving the loser unobserved (`UnhandledPromiseRejection`). *Sibling sweep:* Checked other `Promise.race` calls in `apps/desktop/scripts/`. *Fix:* Attach `.catch(() => {})` on both promises (or settle via a single shared abort/race controller) so no losing rejection escapes (`apps/desktop/scripts/measure_desktop_rss.mjs`).
- **`RC15-6-23` `[P3]` `[REGRESSION]` (`R8-N14-19`) — `compare_preview.py` `_wait_cdp_ws_url` ignores `proc.poll()` and `_capture_v1_godot` isolates `APPDATA` only:** *Why:* `compare_preview.py:173-175,322-329` stalled 30 s on Electron launch crash and omitted `XDG_DATA_HOME`/`HOME` isolation on Linux/macOS. *Sibling sweep:* Checked `wait_http_ok` in the same file (already accepts `proc`). *Fix:* Pass `proc` into `_wait_cdp_ws_url` failing fast with exit code + stderr tail if `proc.poll() is not None`, and set `XDG_DATA_HOME` + `HOME` alongside `APPDATA` in `_capture_v1_godot` (`v2/tools/compare_preview.py`).
- **`RC15-6-24` `[P3]` `[REGRESSION]` (`R8-N14-20`) — RSS validators skip `maxProcessTreePeakMiB <= 1400` when `null`/omitted:** *Why:* `compare_gates.py:201-205` and `release-rss-check.mjs:259-267` treated `None`/`null` as passing despite `measure_desktop_rss.mjs:403` always emitting a positive finite number. *Sibling sweep:* Checked both validators and `test_compare_gates.py`. *Fix:* Require `maxProcessTreePeakMiB` to be present, finite, positive, and `<= RSS_BUDGET_MIB` in both validators (`v2/tools/compare_gates.py`, `v2/tools/tests/test_compare_gates.py`, `apps/desktop/scripts/release-rss-check.mjs`).
- **`RC15-6-25` `[P3]` `[REGRESSION]` (`R8_H14-P3-03`) — Non-atomic `.bak` copy and `.autosave-ring` write in `sim-persistence.js`:** *Why:* `sim-persistence.js:67-79,287` used raw `copyFileSync` and `writeFileSync`, risking truncated `.bak`/ring files on power loss. *Sibling sweep:* Checked `writeTempFileSynced` in the same file. *Fix:* Write `.bak` and `.autosave-ring` via `writeTempFileSynced` + atomic `renameSync` (`apps/desktop/src/main/sim-persistence.js`).
- **`RC15-6-26` `[P3]` `[REGRESSION]` (`R8_H14-P3-04`) — `load_from_slot` triggers outgoing rotating autosave before returning `host_storage_required`:** *Why:* `sim-protocol.js:12-23` included `load_from_slot` in `WORLD_REPLACE_COMMANDS` even though Rust `lifecycle.rs:342` unconditionally returns `host_storage_required`. *Sibling sweep:* Checked all 10 entries in `WORLD_REPLACE_COMMANDS`. *Fix:* Remove `"load_from_slot"` from `WORLD_REPLACE_COMMANDS` (`apps/desktop/src/main/sim-protocol.js`).
- **`RC15-6-27` `[P3]` `[REGRESSION]` (`R8_H14-P3-08`) — `sim-cli` `is_step_request()` rejects `"command"`/`"view"` substrings before JSON parsing:** *Why:* `v2/edge/sim-cli/src/main.rs:241-255` rejected valid JSON containing `"command"`/`"view"` inside string values before parsing. *Sibling sweep:* Checked JSON pre-filters in `sim-cli/src/main.rs`. *Fix:* Keep only `!trimmed.contains("\"step\"")` as fast pre-filter and rely on parsed `obj.contains_key(...)` (`v2/edge/sim-cli/src/main.rs`).
- **`RC15-6-28` `[P3]` `[PRE-EXISTING]` (`R8_H14-P3-09`) — Three `napi-steam` entrypoints hold `STEAM_STATE` mutex across Steamworks FFI calls:** *Why:* `v2/edge/napi-steam/src/lib.rs:314-400` (`steam_cloud_verify_and_sync`, `steam_input_poll`, `steam_unlock_achievement`) held `STEAM_STATE` across FFI, unlike `steam_run_callbacks` (`:242`). *Sibling sweep:* Checked all `with_state` FFI calls in `napi-steam/src/lib.rs`. *Fix:* Apply the same busy-flag take-unlock-call-relock pattern used in `steam_run_callbacks` (`v2/edge/napi-steam/src/lib.rs`).
- **`RC15-6-29` `[P3]` `[REGRESSION]` (`R8_H14-P3-10`) — Source-staleness mtime scanners omit packaged non-data `assets/*`; truthy `isRealGpu` check:** *Why:* `compare_gates.py:96-125,193` and `release-rss-check.mjs:45-66` scanned only `assets/data` (missing `assets/{l10n,audio,fonts,icons,portraits,map}`) and checked `not rss_report.get("isRealGpu")` (truthy `"false"` passes!). *Sibling sweep:* Checked both scanners. *Fix:* Add packaged `assets/*` subdirectories to both scanners and tighten `compare_gates.py:193` to `rss_report.get("isRealGpu") is not True` (`v2/tools/compare_gates.py`, `v2/tools/tests/test_compare_gates.py`, `apps/desktop/scripts/release-rss-check.mjs`).
- **`RC15-6-30` `[P3]` `[REGRESSION]` (`C04-12`) — After crash cap in `sim-broker.ts`, later respawn is not asked to restore recovery snapshot:** *Why:* `sim-broker.ts:165-176,348-356` left `pendingEarlyCrash = null` when hitting the 3/60s restart cap, so a later respawn after the cooldown window passed `restoreRecovery: false` even though `crash-recovery.ttd2` remained on disk. *Sibling sweep:* Checked `sim-broker.ts` crash/restart state machine alongside `RC15-6-04`. *Fix:* Set `pendingCrashRecovery = true` whenever an unexpected `sim-process` exit occurs (independent of restart-cap throttling) and pass `restoreRecovery: true` on the next successful respawn (`apps/desktop/src/main/sim-broker.ts`).

---

## 10. Complete 100% Raw-ID Accounting Ledger (`226` M3-Owned + `16` Partitioned = `242` Total)

### 10.1 Primary Reports (`182` Raw IDs)

| Report | Raw ID | Status | Target RC / Proof |
|---|---|---|---|
| `R8_C11` | `R8_C11-P1-01` | ANCHOR | `RC15-5A-03` |
| `R8_C11` | `R8_C11-P1-02` | ANCHOR | `RC15-5A-04` |
| `R8_C11` | `R8_C11-P1-03` | ANCHOR | `RC15-5A-05` |
| `R8_C11` | `R8_C11-P1-04` | ANCHOR | `RC15-5A-06` |
| `R8_C11` | `R8_C11-P1-05` | ANCHOR | `RC15-5A-07` |
| `R8_C11` | `R8_C11-P2-01` | MERGED | `RC15-5A-03` |
| `R8_C11` | `R8_C11-P2-02` | ANCHOR | `RC15-5A-16` |
| `R8_C11` | `R8_C11-P2-03` | ANCHOR | `RC15-5A-17` |
| `R8_C11` | `R8_C11-P2-04` | ANCHOR | `RC15-5A-18` |
| `R8_C11` | `R8_C11-P2-05` | ANCHOR | `RC15-5A-19` |
| `R8_C11` | `R8_C11-P2-06` | MERGED | `RC15-5A-11` |
| `R8_C11` | `R8_C11-P2-07` | ANCHOR | `RC15-5A-20` |
| `R8_C11` | `R8_C11-P2-08` | ANCHOR | `RC15-5A-21` |
| `R8_C11` | `R8_C11-P2-09` | ANCHOR | `RC15-5A-22` |
| `R8_C11` | `R8_C11-P2-10` | ANCHOR | `RC15-5A-23` |
| `R8_C11` | `R8_C11-P2-11` | ANCHOR | `RC15-5A-24` |
| `R8_C11` | `R8_C11-P2-12` | ANCHOR | `RC15-5A-25` |
| `R8_C11` | `R8_C11-P2-13` | ANCHOR | `RC15-5A-26` |
| `R8_C11` | `R8_C11-P2-14` | ANCHOR | `RC15-5A-27` |
| `R8_C11` | `R8_C11-P2-15` | ANCHOR | `RC15-5A-28` |
| `R8_C11` | `R8_C11-P2-16` | MERGED | `RC15-5A-08` |
| `R8_C11` | `R8_C11-P3-01` | MERGED | `RC15-5A-38` |
| `R8_C11` | `R8_C11-P3-02` | MERGED | `RC15-5A-29` |
| `R8_C11` | `R8_C11-P3-03` | ANCHOR | `RC15-5A-55` |
| `R8_C11` | `R8_C11-P3-04` | ANCHOR | `RC15-5A-56` |
| `R8_C11` | `R8_C11-P3-05` | ANCHOR | `RC15-5A-57` |
| `R8_C11` | `R8_C11-P3-06` | ANCHOR | `RC15-5A-58` |
| `R8_C11` | `R8_C11-P3-07` | ANCHOR | `RC15-5A-59` |
| `R8_C11` | `R8_C11-P3-08` | ANCHOR | `RC15-5A-60` |
| `R8_C11` | `R8_C11-P3-09` | MERGED | `RC15-5A-33` |
| `R8_H11` | `R8_H11-P0-1` | ANCHOR | `RC15-5A-01` |
| `R8_H11` | `R8_H11-P0-2` | ANCHOR | `RC15-5A-02` |
| `R8_H11` | `R8_H11-P0-3` | ANCHOR | `RC15-5A-08` (recalibrated P0->P1) |
| `R8_H11` | `R8_H11-P1-1` | MERGED | `RC15-5A-04` |
| `R8_H11` | `R8_H11-P1-2` | MERGED | `RC15-5A-03` |
| `R8_H11` | `R8_H11-P1-3` | ANCHOR | `RC15-5A-09` |
| `R8_H11` | `R8_H11-P1-4` | ANCHOR | `RC15-5A-10` |
| `R8_H11` | `R8_H11-P2-1` | ANCHOR | `RC15-5A-30` |
| `R8_H11` | `R8_H11-P2-2` | ANCHOR | `RC15-5A-31` |
| `R8_H11` | `R8_H11-P2-3` | ANCHOR | `RC15-5A-32` |
| `R8_H11` | `R8_H11-P2-4` | MERGED | `RC15-5A-18` |
| `R8_H11` | `R8_H11-P2-5` | ANCHOR | `RC15-5A-29` |
| `R8_H11` | `R8_H11-P2-6` | ANCHOR | `RC15-5A-34` |
| `R8_H11` | `R8_H11-P2-7` | ANCHOR | `RC15-5A-35` |
| `R8_H11` | `R8_H11-P2-8` | ANCHOR | `RC15-5A-36` |
| `R8_H11` | `R8_H11-P2-9` | ANCHOR | `RC15-5A-37` |
| `R8_H11` | `R8_H11-P2-10` | ANCHOR | `RC15-5A-39` |
| `R8_H11` | `R8_H11-P2-11` | ANCHOR | `RC15-5A-33` |
| `R8_H11` | `R8_H11-P2-12` | ANCHOR | `RC15-5A-40` |
| `R8_H11` | `R8_H11-P2-13` | ANCHOR | `RC15-5A-41` |
| `R8_H11` | `R8_H11-P3-1` | MERGED | `RC15-5A-60` |
| `R8_H11` | `R8_H11-P3-2` | ANCHOR | `RC15-5A-61` |
| `R8_H11` | `R8_H11-P3-3` | ANCHOR | `RC15-5A-62` |
| `R8_H11` | `R8_H11-P3-4` | ANCHOR | `RC15-5A-63` |
| `R8_H11` | `R8_H11-P3-5` | ANCHOR | `RC15-5A-64` |
| `R8_H11` | `R8_H11-P3-6` | ANCHOR | `RC15-5A-65` |
| `R8_N12` | `R8_N12-P0-1` | ANCHOR | `RC15-5B-01` |
| `R8_N12` | `R8_N12-P1-1` | ANCHOR | `RC15-5B-02` |
| `R8_N12` | `R8_N12-P1-2` | ANCHOR | `RC15-5B-03` |
| `R8_N12` | `R8_N12-P1-3` | ANCHOR | `RC15-5B-04` |
| `R8_N12` | `R8_N12-P1-4` | ANCHOR | `RC15-5B-05` |
| `R8_N12` | `R8_N12-P1-5` | ANCHOR | `RC15-5B-06` |
| `R8_N12` | `R8_N12-P1-6` | ANCHOR | `RC15-5B-07` |
| `R8_N12` | `R8_N12-P1-7` | ANCHOR | `RC15-5B-09` |
| `R8_N12` | `R8_N12-P2-1` | ANCHOR | `RC15-5B-10` |
| `R8_N12` | `R8_N12-P2-2` | ANCHOR | `RC15-5B-11` |
| `R8_N12` | `R8_N12-P2-3` | ANCHOR | `RC15-5B-12` |
| `R8_N12` | `R8_N12-P2-4` | ANCHOR | `RC15-5B-13` |
| `R8_N12` | `R8_N12-P2-5` | ANCHOR | `RC15-5B-14` |
| `R8_N12` | `R8_N12-P2-6` | ANCHOR | `RC15-5B-18` |
| `R8_N12` | `R8_N12-P3-1` | ANCHOR | `RC15-5B-25` |
| `R8_N12` | `R8_N12-P3-2` | ANCHOR | `RC15-5B-26` |
| `R8_N12` | `R8_N12-P3-3` | ANCHOR | `RC15-5B-27` |
| `R8_H12` | `R8_H12-P1-1` | MERGED | `RC15-5B-02` |
| `R8_H12` | `R8_H12-P1-2` | MERGED | `RC15-5B-05` |
| `R8_H12` | `R8_H12-P1-3` | MERGED | `RC15-5B-05` (+ soak in `RC15-5B-06`) |
| `R8_H12` | `R8_H12-P1-4` | MERGED | `RC15-5B-07` |
| `R8_H12` | `R8_H12-P2-1` | ANCHOR | `RC15-5B-19` |
| `R8_H12` | `R8_H12-P2-2` | ANCHOR | `RC15-5B-20` |
| `R8_H12` | `R8_H12-P2-3` | MERGED | `RC15-5B-12` |
| `R8_H12` | `R8_H12-P2-4` | MERGED | `RC15-5B-10` |
| `R8_H12` | `R8_H12-P2-5` | MERGED | `RC15-5B-14` |
| `R8_H12` | `R8_H12-P2-6` | ANCHOR | `RC15-5B-21` |
| `R8_H12` | `R8_H12-P2-7` | ANCHOR | `RC15-5B-22` |
| `R8_H12` | `R8_H12-P2-8` | REJECTED `[FP]` | `v2/AGENTS.md` §2 forbids `flate2`; LZ4 strictly conservative |
| `R8_H12` | `R8_H12-P2-9` | ANCHOR | `RC15-5B-23` |
| `R8_H12` | `R8_H12-P2-10` | ANCHOR | `RC15-5B-24` |
| `R8_H12` | `R8_H12-P2-11` | MERGED | `RC15-5B-18` |
| `R8_H12` | `R8_H12-P3-1` | ANCHOR | `RC15-5B-29` |
| `R8_H12` | `R8_H12-P3-2` | ANCHOR | `RC15-5B-30` |
| `R8_H12` | `R8_H12-P3-3` | MERGED | `RC15-5B-04` |
| `R8_H12` | `R8_H12-P3-4` | ANCHOR | `RC15-5B-31` |
| `R8_H12` | `R8_H12-P3-5` | ANCHOR | `RC15-5B-32` |
| `R8_H12` | `R8_H12-P3-6` | ANCHOR | `RC15-5B-33` |
| `R8_H12` | `R8_H12-P3-7` | ANCHOR | `RC15-5B-35` |
| `R8_H12` | `R8_H12-P3-8` | MERGED | `RC15-5B-28` |
| `R8_H12` | `R8_H12-P3-9` | ANCHOR | `RC15-5B-36` |
| `R8_H12` | `R8_H12-P3-10` | ANCHOR | `RC15-5B-37` |
| `R8_H12` | `R8_H12-P3-11` | ANCHOR | `RC15-5B-38` |
| `R8_H12` | `R8_H12-P3-12` | MERGED | `RC15-5B-09` |
| `R8_H12` | `R8_H12-P3-13` | ANCHOR | `RC15-5B-39` |
| `R8_C13` | `R8_C13-P1-1` | ANCHOR | `RC15-5C-01` |
| `R8_C13` | `R8_C13-P1-2` | ANCHOR | `RC15-5C-02` |
| `R8_C13` | `R8_C13-P2-1` | ANCHOR | `RC15-5C-11` |
| `R8_C13` | `R8_C13-P2-2` | ANCHOR | `RC15-5C-12` |
| `R8_C13` | `R8_C13-P2-3` | ANCHOR | `RC15-5C-13` |
| `R8_C13` | `R8_C13-P2-4` | ANCHOR | `RC15-5C-14` |
| `R8_C13` | `R8_C13-P2-5` | ANCHOR | `RC15-5C-15` |
| `R8_C13` | `R8_C13-P3-1` | ANCHOR | `RC15-5C-26` |
| `R8_C13` | `R8_C13-P3-2` | MERGED | `RC15-5C-07` |
| `R8_C13` | `R8_C13-P3-3` | ANCHOR | `RC15-5C-27` |
| `R8_C13` | `R8_C13-P3-4` | MERGED | `RC15-5C-05` |
| `R8_C13` | `R8_C13-P3-5` | ANCHOR | `RC15-5C-28` |
| `R8_C13` | `R8_C13-P3-6` | MERGED | `RC15-5C-25` |
| `R8_C13` | `R8_C13-P3-7` | ANCHOR | `RC15-5C-29` |
| `R8_C13` | `R8_C13-P3-8` | ANCHOR | `RC15-5C-30` |
| `R8_C13` | `R8_C13-P3-9` | ANCHOR | `RC15-5C-31` |
| `R8_C13` | `R8_C13-P3-10` | ANCHOR | `RC15-5C-32` |
| `R8_H13` | `R8_H13-P1-01` | ANCHOR | `RC15-5C-03` |
| `R8_H13` | `R8_H13-P1-02` | ANCHOR | `RC15-5C-04` |
| `R8_H13` | `R8_H13-P1-03` | ANCHOR | `RC15-5C-05` |
| `R8_H13` | `R8_H13-P1-04` | ANCHOR | `RC15-5C-06` |
| `R8_H13` | `R8_H13-P1-05` | ANCHOR | `RC15-5C-08` |
| `R8_H13` | `R8_H13-P1-06` | ANCHOR | `RC15-5C-09` |
| `R8_H13` | `R8_H13-P1-07` | ANCHOR | `RC15-5C-07` |
| `R8_H13` | `R8_H13-P1-08` | ANCHOR | `RC15-5C-10` |
| `R8_H13` | `R8_H13-P2-01` | ANCHOR | `RC15-5C-16` |
| `R8_H13` | `R8_H13-P2-02` | ANCHOR | `RC15-5C-17` |
| `R8_H13` | `R8_H13-P2-03` | ANCHOR | `RC15-5C-18` |
| `R8_H13` | `R8_H13-P2-04` | ANCHOR | `RC15-5C-19` |
| `R8_H13` | `R8_H13-P2-05` | ANCHOR | `RC15-5C-20` |
| `R8_H13` | `R8_H13-P2-06` | ANCHOR | `RC15-5C-21` |
| `R8_H13` | `R8_H13-P2-07` | MERGED | `RC15-5C-03` |
| `R8_H13` | `R8_H13-P2-08` | ANCHOR | `RC15-5C-22` |
| `R8_H13` | `R8_H13-P2-09` | ANCHOR | `RC15-5C-23` |
| `R8_H13` | `R8_H13-P2-10` | ANCHOR | `RC15-5C-24` |
| `R8_H13` | `R8_H13-P2-11` | ANCHOR | `RC15-5C-25` |
| `R8_H13` | `R8_H13-P3-01` | MERGED | `RC15-5C-29` |
| `R8_H13` | `R8_H13-P3-02` | ANCHOR | `RC15-5C-33` |
| `R8_H13` | `R8_H13-P3-03` | ANCHOR | `RC15-5C-34` |
| `R8_H13` | `R8_H13-P3-04` | ANCHOR | `RC15-5C-35` |
| `R8_H13` | `R8_H13-P3-05` | ANCHOR | `RC15-5C-36` |
| `R8_H13` | `R8_H13-P3-06` | ANCHOR | `RC15-5C-37` |
| `R8_N14` | `R8-N14-01` | ANCHOR | `RC15-6-01` |
| `R8_N14` | `R8-N14-02` | ANCHOR | `RC15-6-03` |
| `R8_N14` | `R8-N14-03` | ANCHOR | `RC15-6-04` |
| `R8_N14` | `R8-N14-04` | ANCHOR | `RC15-6-05` |
| `R8_N14` | `R8-N14-05` | ANCHOR | `RC15-6-06` |
| `R8_N14` | `R8-N14-06` | ANCHOR | `RC15-6-07` |
| `R8_N14` | `R8-N14-07` | ANCHOR | `RC15-6-08` |
| `R8_N14` | `R8-N14-08` | ANCHOR | `RC15-6-09` |
| `R8_N14` | `R8-N14-09` | ANCHOR | `RC15-6-10` |
| `R8_N14` | `R8-N14-10` | ANCHOR | `RC15-6-11` |
| `R8_N14` | `R8-N14-11` | REJECTED `[FP]` | No `.py` LOC cap in `v2_check.py`/`v2/AGENTS.md` |
| `R8_N14` | `R8-N14-12` | REJECTED `[FP]/[EXCL]` | No `.py` LOC cap + `run_mutation_gate.py` write-locked |
| `R8_N14` | `R8-N14-13` | ANCHOR | `RC15-6-17` |
| `R8_N14` | `R8-N14-14` | ANCHOR | `RC15-6-18` |
| `R8_N14` | `R8-N14-15` | ANCHOR | `RC15-6-19` |
| `R8_N14` | `R8-N14-16` | ANCHOR | `RC15-6-20` |
| `R8_N14` | `R8-N14-17` | ANCHOR | `RC15-6-21` |
| `R8_N14` | `R8-N14-18` | ANCHOR | `RC15-6-22` |
| `R8_N14` | `R8-N14-19` | ANCHOR | `RC15-6-23` |
| `R8_N14` | `R8-N14-20` | ANCHOR | `RC15-6-24` |
| `R8_H14` | `R8_H14-P1-01` | MERGED | `RC15-6-01` |
| `R8_H14` | `R8_H14-P2-01` | ANCHOR | `RC15-6-02` (elevated P2->P1 with `C04-02`) |
| `R8_H14` | `R8_H14-P2-02` | ANCHOR | `RC15-6-12` |
| `R8_H14` | `R8_H14-P2-03` | ANCHOR | `RC15-6-13` |
| `R8_H14` | `R8_H14-P2-04` | ANCHOR | `RC15-6-14` |
| `R8_H14` | `R8_H14-P2-05` | ANCHOR | `RC15-6-15` |
| `R8_H14` | `R8_H14-P3-01` | MERGED | `RC15-6-20` |
| `R8_H14` | `R8_H14-P3-02` | MERGED | `RC15-6-18` |
| `R8_H14` | `R8_H14-P3-03` | ANCHOR | `RC15-6-25` |
| `R8_H14` | `R8_H14-P3-04` | ANCHOR | `RC15-6-26` |
| `R8_H14` | `R8_H14-P3-05` | MERGED | `RC15-6-19` |
| `R8_H14` | `R8_H14-P3-06` | MERGED | `RC15-6-16` |
| `R8_H14` | `R8_H14-P3-07` | MERGED | `RC15-6-09` |
| `R8_H14` | `R8_H14-P3-08` | ANCHOR | `RC15-6-27` |
| `R8_H14` | `R8_H14-P3-09` | ANCHOR | `RC15-6-28` |
| `R8_H14` | `R8_H14-P3-10` | ANCHOR | `RC15-6-29` |
| `R8_H14` | `R8_H14-P3-11` | REJECTED `[EXCL]` | `v2/tools/run_rust_mutation_gate.py` write-locked (`v2_check.py:77`) |
| `R8_H14` | `R8_H14-P3-12` | REJECTED `[FP]` | No `.py` LOC cap in `v2_check.py`/`v2/AGENTS.md` |
| `R8_H14` | `R8_H14-P3-13` | REJECTED `[FP]/[EXCL]` | No `.py` LOC cap + `run_mutation_gate.py` write-locked |

### 10.2 Cross-Cutting Reports (`44` M3-Owned + `16` Partitioned to M1/M2/M4 = `60` Total)

| Report | Raw ID | Owner | Status | Target RC / Partner Lane |
|---|---|---|---|---|
| `R8_C02` | `R8_C02-P1-01` | M3 | ANCHOR | `RC15-5A-13` |
| `R8_C02` | `R8_C02-P1-02` | M3 | ANCHOR | `RC15-5A-14` |
| `R8_C02` | `R8_C02-P1-03` | M3 | ANCHOR | `RC15-5B-08` (`5A` sealing half in `RC15-5A-14`) |
| `R8_C02` | `R8_C02-P1-04` | M3 | ANCHOR | `RC15-5A-15` |
| `R8_C02` | `R8_C02-P1-05` | M3 | ANCHOR | `RC15-5A-11` (`IC-W15-M1-C02A`) |
| `R8_C02` | `R8_C02-P1-06` | M3 | ANCHOR | `RC15-5A-12` (`IC-W15-M1-C02B`) |
| `R8_C02` | `R8_C02-P1-07` | M3 | MERGED | `RC15-5A-09` (`5C` clamp in `RC15-5C-07`) |
| `R8_C02` | `R8_C02-P2-01` | M3 | ANCHOR | `RC15-5A-42` |
| `R8_C02` | `R8_C02-P2-02` | M3 | ANCHOR | `RC15-5A-43` |
| `R8_C02` | `R8_C02-P2-03` | M3 | ANCHOR | `RC15-5A-44` |
| `R8_C02` | `R8_C02-P2-04` | M3 | ANCHOR | `RC15-5A-45` (`5B` sibling in `RC15-5B-16`) |
| `R8_C02` | `R8_C02-P2-05` | M3 | ANCHOR | `RC15-5B-15` (`5A` timestamp in `RC15-5A-46`) |
| `R8_C02` | `R8_C02-P2-06` | M3 | ANCHOR | `RC15-5A-46` |
| `R8_C02` | `R8_C02-P2-07` | M3 | MERGED | `RC15-5A-20` |
| `R8_C02` | `R8_C02-P2-08` | M3 | ANCHOR | `RC15-5A-47` |
| `R8_C02` | `R8_C02-P2-09` | M3 | ANCHOR | `RC15-5A-38` |
| `R8_C02` | `R8_C02-P2-10` | M3 | ANCHOR | `RC15-5A-48` |
| `R8_C02` | `R8_C02-P2-11` | M3 | ANCHOR | `RC15-5B-16` |
| `R8_C02` | `R8_C02-P2-12` | M3 | ANCHOR | `RC15-5B-17` |
| `R8_C02` | `R8_C02-P2-13` | M3 | ANCHOR | `RC15-5A-49` |
| `R8_C02` | `R8_C02-P2-14` | M3 | ANCHOR | `RC15-5A-50` |
| `R8_C02` | `R8_C02-P2-15` | M3 | ANCHOR | `RC15-5A-51` |
| `R8_C02` | `R8_C02-P2-16` | M3 | ANCHOR | `RC15-5A-52` |
| `R8_C02` | `R8_C02-P2-17` | M3 | MERGED | `RC15-5A-37` |
| `R8_C02` | `R8_C02-P2-18` | M3 | MERGED | `RC15-5A-18` |
| `R8_C02` | `R8_C02-P2-19` | M3 | ANCHOR | `RC15-5A-53` |
| `R8_C02` | `R8_C02-P3-01` | M3 | MERGED | `RC15-5A-14` |
| `R8_C02` | `R8_C02-P3-02` | M3 | ANCHOR | `RC15-5B-28` |
| `R8_C02` | `R8_C02-P3-03` | M3 | ANCHOR | `RC15-5A-66` |
| `R8_C02` | `R8_C02-P3-04` | M3 | ANCHOR | `RC15-5A-67` |
| `R8_C02` | `R8_C02-P3-05` | M3 | ANCHOR | `RC15-5A-68` |
| `R8_C02` | `R8_C02-P3-06` | M3 | MERGED | `RC15-5C-07` |
| `R8_C02` | `R8_C02-P3-07` | M3 | ANCHOR | `RC15-5A-69` (`IC-W15-M1-C02C`) |
| `R8_C03` | `R8_C03-P1-1` | M3 | MERGED | `RC15-5B-02` |
| `R8_C03` | `R8_C03-P1-2` | M2 | PARTITIONED | M2 (`4B` `#295`) |
| `R8_C03` | `R8_C03-P1-3` | M3 | MERGED | `RC15-5B-05` |
| `R8_C03` | `R8_C03-P1-4` | M2 | PARTITIONED | M2 (`4B` `#295`) |
| `R8_C03` | `R8_C03-P1-5` | M2 | PARTITIONED | M2 (`4B` `#295`) |
| `R8_C03` | `R8_C03-P2-1` | M2 | PARTITIONED | M2 (`4B` `#295`; `5A` caller in `RC15-5A-49`) |
| `R8_C03` | `R8_C03-P2-2` | M3 | ANCHOR | `RC15-5A-54` (`IC-W15-M3-03`) |
| `R8_C03` | `R8_C03-P2-3` | M2 | PARTITIONED | M2 (`3B`/`4B` `#295`) |
| `R8_C03` | `R8_C03-P2-4` | M2 | PARTITIONED | M2 (`#295`) |
| `R8_C03` | `R8_C03-P3-1` | M3 | ANCHOR | `RC15-5B-34` (`5A` site in `RC15-5A-29`) |
| `R8_C03` | `R8_C03-P3-2` | M3 | ANCHOR | `RC15-5B-40` (`IC-W15-M3-03`) |
| `R8_C03` | `R8_C03-P3-3` | M1 | PARTITIONED | M1 (`1B` `save_world.rs` `#296`) |
| `R8_C03` | `R8_C03-P3-4` | M3 | MERGED | `RC15-5B-05` (`IC-W15-M2-04`) |
| `R8_C04` | `R8_C04-01` | M4 | PARTITIONED | M4 (`8B`/`8C` `#292/#300`) |
| `R8_C04` | `R8_C04-02` | M3 | MERGED | `RC15-6-02` |
| `R8_C04` | `R8_C04-03` | M4 | PARTITIONED | M4 (`8A` `#292/#300`) |
| `R8_C04` | `R8_C04-04` | M4 | PARTITIONED | M4 (`8A` `#292/#300`) |
| `R8_C04` | `R8_C04-05` | M3 | ANCHOR | `RC15-6-16` (`IC-W15-M4-07`) |
| `R8_C04` | `R8_C04-06` | M4 | PARTITIONED | M4 (`8A` `#292/#300`) |
| `R8_C04` | `R8_C04-07` | M4 | PARTITIONED | M4 (`8A` `#292/#300`) |
| `R8_C04` | `R8_C04-08` | M4 | PARTITIONED | M4 (`8B` `#292/#300`) |
| `R8_C04` | `R8_C04-09` | M3 | MERGED | `RC15-6-01` (`IC-W15-M4-07`) |
| `R8_C04` | `R8_C04-10` | M3 | MERGED | `RC15-6-16` (`IC-W15-M4-07`) |
| `R8_C04` | `R8_C04-11` | M4 | PARTITIONED | M4 (`8A` `#292/#300`) |
| `R8_C04` | `R8_C04-12` | M3 | ANCHOR | `RC15-6-30` |
| `R8_C04` | `R8_C04-13` | M4 | PARTITIONED | M4 (`8A` `#292/#300`) |
| `R8_C04` | `R8_C04-14` | M1 | PARTITIONED | M1 (`1A` `sim-api/src/settings.rs` `#299`; `6` mirrors via `IC-W15-M1-SETTINGS`) |
