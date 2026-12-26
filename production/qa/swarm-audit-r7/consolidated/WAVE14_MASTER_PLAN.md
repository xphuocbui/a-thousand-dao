# Wave 14 Master Remediation Plan — Round 7 Consolidated Blueprint (`1A`..`8C`)

- **Master Plan Synthesizer:** `@r7c-m3-sess-edge` (Gemini Neon XHigh)
- **Inputs Synthesized (4 Meta-Lane Blueprints, 44 Round 7 Blind Reports + 3 Post-Wave-13 E2E/Smoke Failures + 1 Sibling Sweep):**
  - **M1:** [M1_foundation_rules_combat.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/swarm-audit-r7/consolidated/M1_foundation_rules_combat.md) (`902` lines, `CR=0`)
  - **M2:** [M2_world_story.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/swarm-audit-r7/consolidated/M2_world_story.md) (`1,316` lines, `CR=0`)
  - **M3:** [M3_session_edge_desktop.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/swarm-audit-r7/consolidated/M3_session_edge_desktop.md) (`847` lines, `CR=0`)
  - **M4:** [M4_render_audio_ui.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/swarm-audit-r7/consolidated/M4_render_audio_ui.md) (`809` lines, `CR=0`)
- **Date:** `2026-12-25` | **Regression Baseline:** Git `HEAD 7e97463e8` (Wave 8 checkpoint) vs live Post-Wave-13 tree + v1 oracle (`C:/Users/xphuo/IdeaProjects/my-game-oracle`)
- **Global File-Disjointness Proof:** **`0` shared files** across all **17** Wave 14 sub-lanes (**136** pairwise intersections verified programmatically across **1,410** expanded paths), **`0`** write-locked tool files, **`0`** deferred files touched.
- **Cross-Crate Contract Closure:** **100% LOCKED & CLOSED** on both producer and consumer sides across Swarm board `#192`–`#203`.

---

## 1. Executive Dashboard & Grand Totals

### 1.1 Grand Total Summary (`608` Verified Root Causes Across `17` File-Disjoint Sub-Lanes)

| Severity | Verified RCs | `[REGRESSION]` (Post-`7e97463e8`) | `[PRE-EXISTING]` (At `7e97463e8`) | Regression Share | Mandatory Regression Tests |
|---|---:|---:|---:|---:|---:|
| **P0** (Hard Invariant / Showstopper) | **9** | 7 | 2 | 77.8% | **9 / 9 (100%)** |
| **P1** (High Parity / Economy / UX Lockout) | **177** | 129 | 48 | 72.9% | **177 / 177 (100%)** |
| **P2** (Moderate Parity / Edge / Stability) | **236** | 142 | 94 | 60.2% | Bundled per lane |
| **P3** (Low / Polish / Hygiene) | **186** | 69 | 117 | 37.1% | Static hygiene / unit |
| **GRAND TOTAL** | **608** | **347** | **261** | **57.1%** | **186 Mandatory P0+P1 Tests** |

> **Key Diagnostic Insight:** **73.1%** of all P0+P1 defects (`136 / 186`) are **`[REGRESSION]`** defects introduced during Waves 9–13! That directly validates the `#191` structural Root-Cause Diagnosis mandate: Wave 14 must eliminate recurring architectural failure classes (duplicate SSOTs, unhydrated runtime caches, client-side heuristic guessing, non-atomic mutations) rather than applying fragile local patches.

### 1.2 Per-Meta-Lane Conservation Ledger

> **Conservation Identity (exact in every meta-lane):** `LEDGER_IN == VERIFIED_IN_LANE + DUPS_MERGED + HANDED_OUT + FALSE_POSITIVES + DEFERRED`

| Meta-Lane | Primary Reports (Raw) | Cross-Cutting / E2E / Sweep In | Ledger Total | Verified RCs | Dups Merged | Handed Out (Resolved) | False Positives | Deferred | P0 | P1 | P2 | P3 | `[REG]` | `[PRE]` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **M1** (`1A,1B,2A,2B`) | 12 (`103`) | `9` | `112` | **81** | 29 | 1 | 1 | 0 | 0 | 18 | 30 | 33 | 34 | 47 |
| **M2** (`3A,3B,4A,4B`) | 8 (`188`) | `30` | `218` | **167** | 37 | 11 | 3 | 0 | 5 | 51 | 71 | 40 | 108 | 59 |
| **M3** (`5A,5B,5C,6`) | 8 (`162`) | `88` | `250` | **174** | 69 | 3 | 4 | 0 | 4 | 61 | 65 | 44 | 101 | 73 |
| **M4** (`7A,7B,8A,8B,8C`) | 14 (`259`) | `8` *(3 E2E + 5 CC)* | `267` | **186** | 71 | 8 | 2 | 0 | 0 | 47 | 70 | 69 | 104 | 82 |
| **Sum of Meta-Lane Ledgers** | **42 (`712`)** | **`135`** | **`847`** | **608** | **206** | **23** | **10** | **0** | **9** | **177** | **236** | **186** | **347** | **261** |

- **Global Disk Reconciliation Across ALL `44` Round 7 Reports:**
  - `42` primary reports (`103 + 188 + 162 + 259 = 712`) + `2` cross-cutting Opus reports (`R7_C02 = 35`, `R7_C03 = 16`, subtotal `51`) = **`763` raw findings across all 44 `R7_*.md` reports** (`P0=8, P1=185, P2=314, P3=256`).
  - Plus **`3`** mandatory post-Wave-13 E2E/Smoke failures (`W13-SMOKE-01`, `W13-E2E-02`, `W13-E2E-03`) + **`1`** M3 Sibling Sweep expansion (`N12-P0-04(5A-sibling)`) = **`767` distinct raw input records** reconciled with zero drops. (The `+80` delta between `767` distinct records and `847` sum-of-ledgers represents multi-crate boundary findings tracked on BOTH sides of a locked `IC-W14-*` contract and cross-lane handoffs counted outgoing in the source lane and incoming in the receiving lane.)
- **All `23 / 23` Handed-Out Items** were explicitly accepted and absorbed into their target sub-lanes on the Swarm board (`#192`–`#199`).

### 1.3 Complete 17-Sub-Lane Wave 14 Execution Matrix (`0` Shared Files)

| Sub-Lane | Meta | Stage | Owned Domain Scope | Paths | P0 | P1 | P2 | P3 | Total | `[REG]` | `[PRE]` | Recommended Model |
|---|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---|
| **`1A`** | M1 | **S0** | `sim-core`, `sim-api`, `@ttd/bridge-types`, `sim-data` | 736* | 0 | 4 | 6 | 10 | **20** | 9 | 11 | `gemini-4-neon` (`high`) |
| **`1B`** | M1 | **S0** | `sim-state`, `sim-session/src/{save_sparse*.rs,save_world.rs}` | 22 | 0 | 4 | 7 | 7 | **18** | 1 | 17 | `gemini-4-neon` (`high`; `xhigh` on retry) |
| **`2A`** | M1 | **S1a** | `sim-rules` (Char, Cult, Dao, Craft, Items, Text) | 29 | 0 | 7 | 13 | 13 | **33** | 23 | 10 | `gemini-4-neon` (`high`) |
| **`2B`** | M1 | **S1a** | `sim-combat` (Compiler, Engine, Ranking, Tribulation) | 18 | 0 | 3 | 4 | 3 | **10** | 1 | 9 | `gemini-4-neon` (`high`) |
| **`3A`** | M2 | **S1a** | `sim-world` Economy, Auctions, Provinces, Bilingual | 59 | **2** | 9 | 11 | 4 | **26** | 21 | 5 | `gemini-4-neon` (`xhigh`) |
| **`3B`** | M2 | **S1a** | `sim-world` Sects, Ties, Demographics, Pruning, BuildGen, Ratings, `tick_ctx` | 63 | 0 | 14 | 14 | 13 | **41** | 16 | 25 | `gemini-4-neon` (`xhigh`) |
| **`6`** | M3 | **S1a** | `v2/edge/**`, `v2/apps/desktop/**`, `v2/tools/**` (excl. locked tools) | 26 | 0 | 6 | 12 | 12 | **30** | 20 | 10 | `gemini-4-neon` (`high`) |
| **`7B`** | M4 | **S1a** | Fight VFX, Dao Do Render, Non-Combat FX, `ResourceScope`, Audio | 30 | 0 | 5 | 9 | 13 | **27** | 12 | 15 | `gemini-4-neon` (`high`) |
| **`4A`** | M2 | **S1b** | `sim-story` Events, Scripted, Cast-Life, `data_cache`, `story_facts`, `lib` | 51 | **1** | 12 | 17 | 12 | **42** | 35 | 7 | `gemini-4-neon` (`xhigh`) |
| **`4B`** | M2 | **S1b** | `sim-story` Quests, Interaction, Agency, Evergreen, Succession | 51 | **2** | 16 | 29 | 11 | **58** | 36 | 22 | `gemini-4-neon` (`xhigh`) |
| **`5C`** | M3 | **S2a** | `sim-session` Views, Map Snapshot, Tooltips, Fight Compile | 45 | 0 | 18 | 15 | 14 | **47** | 28 | 19 | `gemini-4-neon` (`high`) |
| **`8A`** | M4 | **S2a** | Web Shell, Client, L10n, Theme, HUD, Outliner, Components, Overlays, Settings, `{en,vi}.po` | 66 | 0 | 10 | 22 | 25 | **57** | 24 | 33 | `gemini-4-neon` (`high`) |
| **`5A`** | M3 | **S2b** | `sim-session` Actions & Host (`host*.rs`, `actions/**`) | 56 | 0 | 25 | 24 | 11 | **60** | 29 | 31 | `gemini-4-neon` (`high`) |
| **`5B`** | M3 | **S2b** | `sim-session` Worldgen, Ticker, Lifecycle, God Mode, Soak & Save | 42 | **4** | 12 | 14 | 7 | **37** | 24 | 13 | `gemini-4-neon` (`xhigh`) |
| **`7A`** | M4 | **S2b** | Map, `WebGLHost`, Map HUD (`MapBottomBar`/`MapLensPopover`), `MapContextMenu` | 22 | 0 | 9 | 9 | 8 | **26** | 22 | 4 | `gemini-4-neon` (`high`) |
| **`8B`** | M4 | **S2b** | 9 Core Windows (`abode`..`tribulation`) + `wave4_windows_2a.spec.ts` | 51 | 0 | 12 | 17 | 11 | **40** | 19 | 21 | `gemini-4-neon` (`high`) |
| **`8C`** | M4 | **S2b** | 15 World/Econ/Social Windows + `smoke_3browser_*` + `wave4_windows_2b.spec.ts` | 43 | 0 | 11 | 13 | 12 | **36** | 27 | 9 | `gemini-4-neon` (`high`) |
| **ALL** | **M1–M4** | **S0–S2b** | **`0` Overlaps Across 136 Pairs (`1,410` Paths)** | **1,410** | **9** | **177** | **236** | **186** | **608** | **347** | **261** | **All 17 lanes on Neon (`high`/`xhigh`)** |

*\*`1A` path count (`736`) includes `40` source/test entries + expanded regenerated files under `v2/packages/bridge-types/{src/generated/,dist/}`.*
*Read-only unedited files (`0` Wave 14 edits): `v2/crates/sim-world/src/{lib.rs,builder/mod.rs,memories/mod.rs}`, `v2/crates/sim-session/src/lib.rs`, `v2/tools/{v2_check*.py,oracle_diff.py}`, `assets/l10n/ui/zh_CN.po`, `assets/data/*.json`, `v2/tests/sim-oracle-tests/fixtures/combat_vectors.json`.*

---

## 2. All 9 Verified P0 Showstoppers (Zero-Tolerance Gate)

| P0 ID | Lane | Tag | File:Line | Showstopper Defect & Structural Fix |
|---|---|---|---|---|
| **`RC3A-P0-01`** | `3A` | `[REGRESSION]` | `sim-world/src/economy/world_money.rs:222`, `world_money_late.rs:184-320` | `run_works_upkeep` clobbers `state == "building"` upgrades and bypasses `sects::works::upkeep_works` Priority-4 GP gating -> delete legacy duplicate and route `world_money.rs:222` to `sects::works::upkeep_works` + `pay_player_own_ground_upkeep` (`IC-W14-M2-02`). |
| **`RC3A-P0-02`** | `3A` | `[REGRESSION]` | `sim-world/src/auctions/pool.rs:537-579` | `sweep_dead_npc_lots` releases escrow / refunds deposits directly onto dead NPCs (`dead_non_player_lt_nz > 0`, blocking `remove_person`) -> immediately settle released escrow via `economy::settle_death` and skip non-escrow refunds for dead consignors (`IC-W14-M2-07`). |
| **`RC4A-P0-01`** | `4A` | `[REGRESSION]` | `sim-story/src/events/{effects_world.rs:412,mercy_perk.rs:103}` | Dead-NPC purse trap (`dead_person_balance > 0`), unnecessary `source: "sect"` LT burns/zeroed rewards, and off-screen NPC empty-market mint/burn -> enforce `p.alive` check on all person transfers/rewards and route dead targets cleanly through settlement. |
| **`RC4B-P0-01`** | `4B` | `[REGRESSION]` | `sim-story/src/quests/stages.rs:519-530` | `submit_deliver` checks `cur >= total` (`"quest_already_complete"`) BEFORE `stage_kind != "deliver"` (`"stage_not_deliver"`), permanently blocking ALL quest turn-ins via `quest_action("deliver")` -> check stage kind before completion guard (`IC-W14-M2-01`). |
| **`RC4B-P0-02`** | `4B` | `[REGRESSION]` | `sim-story/src/interaction/service.rs` | `separate_dao_lu` allows any unrelated stranger to evict someone else's co-residing spouse, leaves `actor_id` co-residing, wipes independent `home_id`, and skips `mark_hook_dirty` -> verify marriage relationship, clear both endpoints, preserve unrelated `home_id`, mark dirty (`IC-W14-M2-06`). |
| **`RC14-5B-01`** | `5B` | `[REGRESSION]` | `sim-session/src/soak_runner_metrics.rs:139-157` | `compute_arc_timeout_pct` reads `w_npc_arcs["active"]` (which evicts `FALLBACK_RESOLVED`), permanently blinding `pass_arc_timeout_lt_10pct` to `0.0%` (or coercing empty `active` to `100.0%`) -> compute ratio strictly over closed arcs in `w_npc_arcs["arcs"]`. |
| **`RC14-5B-02`** | `5B` | `[REGRESSION]` | `sim-session/src/worldgen_history_events.rs:497-505,621-623`, `worldgen.rs:648-753` | `generate_world` wipes `db.world.w_clock` back to `None` instead of persisting `w_clock["season"] == 4800`, breaking all Y1200 S0 clock consumers -> persist `w_clock` in `seed_world_ledgers` and remove line-622 wipe. |
| **`RC14-5B-03`** | `5B` | `[PRE-EXISTING]` | `sim-session/src/god_mode/mod.rs:236-266,302-316,360-380`, `ops_*.rs` | Failed `god_mode_op` / Story Seed leaks partial DB mutations and evicts the previous valid Divine Checkpoint -> stage local checkpoint transactionally, restore on `Err` leaving prior checkpoint untouched, commit only on `Ok`. |
| **`RC14-5B-04`** | `5B` | `[PRE-EXISTING]` | `sim-session/src/ticker/turn_verbs.rs:423-428`, `turn_verbs_craft.rs:69-100`, `worldgen_{links,relics}.rs` (+ `5A` `RC14-5A-24`) | `tile_xy` uses `Value::as_i64()`, collapsing every float-serialized tile in `y200_prestate.json` (`[147.0, 95.0]`) to `[0, 0]`, enabling continent-wide Explore secret detection and 1-season travel collapse -> parse both `i64` and finite `f64` across all `5A`/`5B` tile parsers. |

---

## 3. Systemic Root-Cause Themes Across M1–M4 (`#191` Alignment Mandate)

Across all `608` verified root causes in `M1`–`M4`, **8 recurring structural anti-patterns** account for over 80% of P0/P1 failures. Every Wave 14 sub-lane MUST eliminate the underlying class rather than applying a local band-aid:

1. **Duplicate Parallel Implementations Bypassing Fixed SSOT Helpers (`M1`/`M2`/`M3`/`M4`):**
   - *Symptom class:* `world_money_late::run_works_upkeep` bypassing `sects::works::upkeep_works` (`RC3A-P0-01`); `start_ratings_batch` bypassing `start_ratings_batch_with_db` (`RC14-5B-06`); `views/craft_abode_extra.rs` reinventing barter attitude (`RC14-5C-10`); `actions/sects.rs` & `sects_shop.rs` & `SectTreasuryShop.tsx` each inventing separate Pavilion/branch-hall rules (`RC14-5A-09`/`21`); `refining_quotes.rs` vs `views/craft_abode_workshop.rs` diverging on `dan_lo` kiln math (`RC14-5A-16`/`RC14-5C-31`); web windows (`MarketSellTab`, `MarketShadowDeskTab`, `AuctionConsignBar`, `MapContextMenu`, `Beasts`, `Talismans`) guessing Rust eligibility from unserialized fields (`IC-W14-M1-02`).
   - *Wave 14 Structural Rule:* One authoritative SSOT helper per domain invariant (`sim-rules`/`sim-world`), projected over typed `sim-api` DTOs (`IC-W14-M1-02`), and delete every duplicated copy.
2. **Dead-NPC & Sub-Stone Ledger Conservation Leakage (`dead_non_player_lt_nz == 0` — `M1`/`M2`/`M3`):**
   - *Symptom class:* `sweep_dead_npc_lots` refunding escrow onto dead NPCs (`RC3A-P0-02`); `events/effects_world.rs` & `mercy_perk.rs` paying dead NPCs (`RC4A-P0-01`); `PossessNpc -> die -> finalize` stranding `< 1.0` fractional LT dust via `migrate_player` + `checked_player_whole_stones` (`IC-W14-M1-04`, `RC14-5B-09`/`5A-22`); `ht_fall` deferred estate not re-settled at end of `S10b` (`IC-W14-M2-05`).
   - *Wave 14 Structural Rule:* Every person-targeted credit/refund/escrow-release verifies `p.alive` or settles through `economy::settle_death`, and fractional player balances settle via `MoneyLedger::settle_player_fractional_remainder`.
3. **Ephemeral In-Memory Runtime State Dropped on Save/Load/Rollback (`M1`/`M2`/`M3`):**
   - *Symptom class:* `ActorClaims` (`w_npc_arcs["actor_claims"]`), Winter pending `RatingBatchState` (`session.rating_pending`), `WorldTickerRuntime` `GameData` caches (`ties_cfg`, `cached_econ_cfg`, `cached_build_gen`), and `SettingsView` (`settings.json` / `localStorage`) existed only in RAM and reset to defaults on save/load, rollback, crash restart, or relaunch (`IC-W14-M1-01`, `IC-W14-M1-03`, `RC14-5A-23`, `RC14-5B-16`, `RC14-6-05`).
   - *Wave 14 Structural Rule:* Every save/load/import/rollback path calls one `ticker_rt.hydrate_after_load(&db, &session, gd)` funnel, and every post-load test asserts `sim_hash()` parity across `save -> load -> step N` (not just at load time!).
4. **v1 Godot JSON Import Schema Drift & Float-Serialized Integers (`M1`/`M2`/`M3`):**
   - *Symptom class:* Godot v1 JSON exports store floats `[147.0, 95.0]` (`Value::as_i64() == None` collapsing tiles to `[0,0]`, `RC14-5B-04`/`5A-24`), store talisman slugs in `template` instead of `template_id` (`256/256` dead talismans, `RC14-5C-04`), store travelers as `origin_id`/`dest_id`/`eta_seasons` (`692` stuck travelers, `RC14-5C-03`), store `pending_perk_offer` as flat strings (softlock, `RC14-5C-08`), and repeat `lot_1` across auctions (`21/21` auctions).
   - *Wave 14 Structural Rule:* Normalize v1 schemas losslessly ONCE at import in `1B` (`import_tables_v1_compat.rs`) + keep defensive `f64`-tolerant / `template`-fallback helpers in `4B`/`5A`/`5B`/`5C` for pre-existing `.ttd2` saves.
5. **Typed Struct Field vs Legacy `extras` Split-Brain (`M1`/`M2`/`M3`):**
   - *Symptom class:* `GreatProjectRecord::owner_player_id` (`RC3A-P1-02`), `PersonRecord::{visual_age_band,born_year}` (`RC14-5C-28`), `SessionState::{season_time_used,start_realm_this_life}` (`RC14-5B-13`), `ItemRecord::rarity` vs catalog (`RC14-5B-12`), `RegionRecord::halls`, `PersonRecord::npc_traits` — Wave 13 readers checked `extras` or inline-only fields after Serde populated typed fields (or vice versa).
   - *Wave 14 Structural Rule:* Always read canonical typed struct field first with explicit fallback helper, never raw `extras.get(...)` alone.
6. **Non-Atomic / Non-Transactional Mutations & Persistence Races (`M3`/`M4`):**
   - *Symptom class:* `god_mode` eager checkpoint eviction without `Err` rollback (`RC14-5B-03`); `op_multi_step` clearing job & season before `alloc_id` (`RC14-5A-39`); `op_reattune_masterwork_art` drawing RNG before refusals (`RC14-5A-05`); Desktop shutdown port/autosave double-flush race (`RC14-6-01`), concurrent `writeSaveSlot` lacking per-slot lock (`RC14-6-02`), single `autosave.ttd2` clobbered on Load/New Game (`RC14-6-06`), `sim-persistence.js` copying corrupt live file over `.bak` (`RC14-6-09`).
   - *Wave 14 Structural Rule:* Validate -> allocate -> stage snapshot -> mutate -> commit atomically; serialize all file writes per target path; validate existing target before `.bak` overwrite; never clobber outgoing saves on load.
7. **Shared Singleton Ownership Collisions & Async Race Conditions (`M4`):**
   - *Symptom class:* `MapHost` stopping `WebGLHost` loop while `FightScene` is mounted (`RC7A-P1-06`); `useShellHotkeys` swallowing `Escape` ahead of popovers; `GameMenuOverlay` `MEMORY_SLOT_STORE` shadowing Desktop disk IPC (`IC-W14-M3-02`); `AudioContext.resume()` race (`R7_C01-06`); `CharacterFinder`/`FormationBoard`/`DaoDoScreen`/`FightScreen` stale async responses (`W13-E2E-03`, `R7_C01-05/09`).
   - *Wave 14 Structural Rule:* Explicit ownership checks (`host.isActiveScene(scene)`), monotonic `requestEpochRef` / `worldResetEpoch` tokens, and `await`-settled callbacks.
8. **Wave 13 Partial-Fix Regressions & Bug-Cementing Unit Tests (`M1`/`M2`/`M3`/`M4`):**
   - *Symptom class:* `73.1%` of P0+P1s are regressions where Wave 13 landed a partial fix and locked the broken behavior into a unit test (`soak_runner_metrics` `active` vs `arcs`, `arc_tempo_mult` squared, `world_econ_w13.rs` asserting removed `claim_season`, `world_sects_ties_w13_tdp.rs` asserting broken `ket_nghia` taboo bypass, `world_social_w13_tests.rs` asserting `debt_strength > 0.0` on non-hundredths fixtures, `craft_econ_tests.rs` locking 0-based `multi_begin` tier).
   - *Wave 14 Structural Rule:* Every P0+P1 regression test MUST assert exact numerical oracle parity (never weak `> 0.0` assertions) and update any Wave 13 test that cemented a defect.

---

## 4. Wave 14 Staged Execution Order (`S0 -> S1a -> S1b -> S2a -> S2b -> S3`)

Running Wave 14 in 5 dependency-respecting parallel waves eliminates ALL cross-crate compilation stalls while maximizing parallelism (up to 6 concurrent disjoint lanes):

```text
Stage S0 (Foundation Barrier — 2 parallel lanes):
  ├── 1A (sim-core, sim-api, @ttd/bridge-types, sim-data)         [20 RCs | Neon high]
  └── 1B (sim-state, save_sparse*.rs, save_world.rs)              [18 RCs | Neon high/xhigh]
        │  GATE S0: `cargo check --workspace` + `@ttd/bridge-types build` + 1A/1B tests green
        ▼
Stage S1a (Core Domain Engines + Edge/Desktop + VFX/Audio — 6 parallel lanes):
  ├── 2A (sim-rules)                                              [33 RCs | Neon high]
  ├── 2B (sim-combat)                                             [10 RCs | Neon high]
  ├── 3A (sim-world: economy, auctions, provinces, bilingual)     [26 RCs | 2 P0 | Neon xhigh]
  ├── 3B (sim-world: sects, ties, demo, prune, buildgen, ratings) [41 RCs | Neon xhigh]
  ├── 6  (v2/edge, v2/apps/desktop, v2/tools)                     [30 RCs | Neon high]
  └── 7B (render/fight, render/dao_do, render/fx, audio)          [27 RCs | Neon high]
        │  GATE S1a: `cargo nextest -p sim-rules -p sim-combat -p sim-world -p napi-sim -p napi-steam -p sim-cli`
        │            + `test-desktop-persistence.mjs` + `test_compare_gates.py` + `wave14_7b_vfx_audio.test.ts`
        ▼
Stage S1b (Story & Agency Engines — 2 parallel lanes, consumes 1A/2A/3A/3B exports):
  ├── 4A (sim-story: events, scripted, cast_life, data_cache)     [42 RCs | 1 P0 | Neon xhigh]
  └── 4B (sim-story: quests, interaction, agency, evergreen, suc) [58 RCs | 2 P0 | Neon xhigh]
        │  GATE S1b: `cargo nextest -p sim-story` green
        ▼
Stage S2a (Session Views + Web Shell Foundation — 2 parallel lanes, exports 5C & 8A internal APIs):
  ├── 5C (sim-session: host_dispatch, host_views, views/**)       [47 RCs | Neon high]
  └── 8A (web: shell, client, l10n/{en,vi}.po, overlays, settings)[57 RCs | Neon high]
        │  GATE S2a: `cargo check -p sim-session` + `pnpm --filter @ttd/web typecheck`
        ▼
Stage S2b (Session Actions/Ticker/Worldgen + Map & All 24 Windows — 5 parallel lanes):
  ├── 5A (sim-session: host*.rs, actions/**)                      [60 RCs | Neon high]
  ├── 5B (sim-session: worldgen, ticker, lifecycle, god, soak)    [37 RCs | 4 P0 | Neon xhigh]
  ├── 7A (web: WebGLHost, render/map, MapBottomBar/Lens/Context)  [26 RCs | Neon high]
  ├── 8B (web: 9 core windows + wave4_windows_2a.spec.ts)         [40 RCs | Neon high]
  └── 8C (web: 15 world/econ windows + smoke_3browser + 2b.spec)  [36 RCs | Neon high]
        │
        ▼
Stage S3 (Serial Workspace Verification, E2E, Soak & Release Gates):
  1. `python -I v2/tools/v2_check.py` (static hygiene, LOC <= 780/600, 0 CR, 0 #[allow], 0 as any, bridge-types sync)
  2. `cargo nextest run --workspace` (all Rust unit/integration/oracle tests incl. 379/379 `combat_vectors.json`)
  3. `pnpm --filter @ttd/web test` + `pnpm --filter @ttd/web build` + `node v2/apps/desktop/scripts/test-desktop-persistence.mjs`
  4. Playwright E2E (`wave4_windows_2a.spec.ts` + `wave4_windows_2b.spec.ts`) & `smoke_3browser_runner.mjs` (0 media-abort flakes)
  5. `sim-cli soak` 200-year `soak_35_checks` (verifying real `pass_arc_timeout_lt_10pct`, `dead_non_player_lt_nz == 0`, `h_headline >= 0.85`)
  6. `python -I v2/tools/compare_v1_v2.py --parity --visuals --electron` + `release-rss-check.mjs`
```

---

## 5. Master Cross-Crate Contract Register (`100%` Closed on Both Sides)

| Contract ID | Producer Lane(s) | Consumer Lane(s) | Status | Locked Interface |
|---|---|---|---|---|
| **`IC-W14-M1-01`** / **`IC-W14-M3-01`** | `1A`, `6` | `5A`, `5C`, `8A` | **LOCKED** | Pure ADR-0007 `SettingsView` (retreat fields moved to `WorldSummaryView`); local `settings.json` / `localStorage` + `ui_scale` (`75..=150`) + `window_mode` + OS locale + restart replay. |
| **`IC-W14-M1-02`** / **`IC-W14-M3-04`** | `1A`, `5C`, `5A` | `7A`, `8A`, `8B`, `8C` | **LOCKED** | 8 additive `sim-api` DTO fields (`ItemCardDto.{is_non_fungible,fence_eligible,consign_eligible}`, `CongPhapSlotDto.tech_kind`, `RefiningDetailView.active_multi_job_paused`, `TalismanDetailView.active_sealing_job_paused`, `ObserverDashboardView.{total_events_count,active_era_id}`, `QuestSummaryDto.current_stage_kind`, `DaoDoView.capabilities`, `Reply::SimFault.poisoned`); `Breakdown::sanitized_for_wire` serde wrappers in `1A`; 1-based `RefiningOp.tier` (`1..=5`) for `multi_begin`; `SetFightPrep` `""`=Clear/`null`=Keep; `AbodeDetailView.can_leave_abode = has_abode && !is_rented`; unit-denominated `max_buy_qty`; `host_frontend.rs` `focus_baselines_structured` precedence. |
| **`IC-W14-M1-03`** / **`IC-W14-M3-03`** | `1B`, `3B`, `4A`, `4B` | `5A`, `5B` | **LOCKED** | `RatingBgService::{export_pending_batch, restore_pending_batch}` using typed `sim_state::RatingBatchState` (`0` TTD2 bump); `hydrate_claims_from_db(db, &mut claims, abs_season)`; `ActorClaims::cleanup_stale` `< current_season`; `start_ratings_batch_with_db`; `full_ladder = true`; `for_ranking = true`. |
| **`IC-W14-M1-04`** | `1B` | `5A`, `5B`, `5C`, `4B`, `8C` | **LOCKED** | `MoneyLedger::{try_migrate_player, settle_player_fractional_remainder}` (`"possess_rounding"`, `dead_non_player_lt_nz == 0`); Godot v3 import normalization (`agent["travel"]`, `ItemRecord.template->template_id`, auction `lot_id` dedup + player/NPC escrow). |
| **`IC-W14-M1-05`** | `1A`, `2A`, `2B` | `4A`, `4B`, `5A` | **LOCKED** | `2A::{is_sealable_art, commission_success_chance, blessed_bloodline.bt_bonus}`, `2A` `bilingual.rs` `{sect}` fix, `1A` `CastLifeScenarioDef.once_per_pair`, `2B` `tribulation.rs:335` stock lookup (`tal:<tpl>:t<tier>`) & `sim_build.rs` `ward_layer = 1.0` / `crit_mult = 1.7`. |
| **`IC-W14-M1-INT-01..02`** | `1A` | `1B`, `2A` | **LOCKED** | Reject 1-byte `[0]`/`[1]` `tree_nodes` in both `1A` & `1B`; canonical `traits.json["personality"]` ordering of `tone_by_trait` in `1A` preserved by `2A`. |
| **`IC-W14-M2-01..07`** | `3A`, `3B`, `4A`, `4B` | `1A`, `1B`, `2A`, `5A`, `5B`, `5C`, `8C` | **LOCKED** | `submit_deliver` stage-kind order + `"offered"` decline (`M2-01`); `upkeep_works` unification + `prov.buildings` Object (`M2-02`); `3A::barter_partner_attitude` oracle SSOT (`M2-03`); `3B::{is_at_sect_seat_or_hall, pavilion_manual_terms}` (`M2-04`); `4B` sole `arc_tempo_mult` owner + `ht_fall` deferred estate & `S10b` re-settlement (`M2-05`); `3A` GP helpers, `attach_region_to_market`, `leave_abode`, `4B` `separate_dao_lu`, `resolve_player_tournament_challenge`, `settle_heir_estate` owner check (`M2-06`); `meta["pacing"]` & `3A`/`1B` auction escrow (`M2-07`). |
| **`IC-W14-M3-02`** | `6` | `8A` | **LOCKED** | Rotating `autosave_1..3.ttd2`, outgoing-world flush BEFORE `WORLD_REPLACE_COMMANDS` (incl. `world_misc_op` retire/end), stop autosave overwrite on Load/New Game, reject manual `writeSaveSlot` on `autosave*`; `8A` bypasses `MEMORY_SLOT_STORE` on Desktop, hides Overwrite on `is_autosave`, confirms Load/New Game. |
| **`IC-W14-M3-05`** / **`IC-W14-M4-01..05`** | `5A`, `5B`, `5C`, `8A` | `7A`, `7B`, `8A`, `8B`, `8C` | **LOCKED** | `debt_strength / 100.0` (`M4-01`); `trigger_arc` optional `secondary_id` + `forced_arc_family` (`M4-02`); Phù Bảo `default_guard = "hp_le_50"`, pool-only `reattune_masterwork_art`, `seal_phu_bao` art+materials (`M4-03`); clean wire errors + `formatUserCommandError` (`M4-04`); `AuctionLiveStage` composite key, aligned `SectTreasuryShop` quote, `DaoDoView.capabilities` (`M4-05`); `host_views.rs` `locale` + 4-tier `diplomatic` lens + `combat_belt:` prefix (`M3-05`). |
| **`IC-W14-M4-INT-01..05`** | `7A`, `8A` | `7A`, `8A`, `8B`, `8C` | **LOCKED** | `MapBottomBar` `onHeightChange`; shared `formatUserCommandError`; `syncFullScreenBackVisible(visible, kind?)`; sole `.po` write owner in `8A` (`assets/l10n/ui/{en,vi}.po`); `useWindowRuntimeEpoch()` external store. |

---

## 6. Consolidated Rejected False Positives (`10`) & Deferred Exclusions

### 6.1 All 10 Code-Proven False Positives Rejected Across M1–M4

| Meta | Raw ID | Rejected Claim & Verification Proof |
|---|---|---|
| **M1** | `R7_H04-P3-04` | `shares_kin_relation` checking `co_parent_id` is an intentional v2 incest-prevention invariant matching `ties_pin.rs:89` & `families.rs:232`. |
| **M2** | `R7_H07-F18` | Unassigned-region mine `gross_income` matches oracle `world_money.gd:1329-1334` verbatim. |
| **M2** | `R7_N08-16` | `hereditary_clan` kin bonus comparison matches oracle `inheritance.gd:193-216` verbatim. |
| **M2** | `R7_H10-P3-04` | Quest status `"expired"` is the canonical v2 token across all 5 quest modules, `sim-session`, and web UI (`0` `"lapsed"` readers). |
| **M3** | `R7_H11-P2-06` | `sim-rules/src/cultivation/rules.rs:328-331` already clamps `breakthrough_chance().total` to `[0.01, 0.95]`; `.clamp(0.0, 1.0)` at `turn_cult_bt.rs:293` is a no-op. |
| **M3** | `R7_H12-P3-04` | `flight_pool_arrive` is strictly a landing-log flavor metric in oracle `travel.gd:562` / `game_session.gd:2835-2841`, never a combat Qi drain. |
| **M3** | `R7_H12-P3-05` | `lz4_flex` sizing in `soak_runner_metrics.rs:117` is documented and strictly conservative vs gzip (cannot cause false passes). |
| **M3** | `R7_C04-P3-06` (Desktop) | `BrowserWindow({ backgroundColor: "#2A1A12" })` runs in Electron main before renderer CSS exists and cannot read web CSS custom properties. |
| **M4** | `R7_H20-12` | `views/lifecycle_codex.rs:93-115` emits only unlocked achievement names; `CodexTabs.tsx` legacy branch is unreachable in live play. |
| **M4** | `R7_H20-22` | `views/story.rs:649-653` unconditionally negates `"enmity"|"rival"` affinity; `TieCard.tsx`'s sign guard is harmless defensive normalization. |

### 6.2 Oracle-Locked & External Deferred Exclusions (`0` Wave 14 Edits)

- `v2/tests/sim-oracle-tests/fixtures/combat_vectors.json` (`379/379` parity-locked)
- Retired `ItemCardDto.sealed` / `unseal_item` (`dao_an`, Rule 6)
- `assets/data/*.json` CRLF line endings
- `assets/l10n/ui/zh_CN.po` (deferred to Gemini Batch API pipeline)
- Missing colorblind icons `assets/icons/elements/elem_{hu_khong,huyet}_cb.png`
- Write-locked tooling `v2/tools/{v2_check.py,v2_check_codemap.py,v2_check_scanners.py,oracle_diff.py}`
