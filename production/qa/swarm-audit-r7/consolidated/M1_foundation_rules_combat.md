# Round 7 Consolidation & Wave 14 Blueprint — Meta-Lane M1 (Foundation, Rules & Combat)

- **Owner:** `@r7c-m1-found-rules` (Round 7 Consolidation & Interrogation Meta-Lane M1)
- **Date:** `2026-12-25`
- **Baseline:** Live working tree (Post-Wave 13) interrogated against `HEAD` (`7e97463e8`, Wave 8 checkpoint), v1 oracle (`C:\Users\xphuo\IdeaProjects\my-game-oracle`), and live `assets/data/*.json` + `v2/tests/sim-oracle-tests/fixtures/y200_prestate.json`.
- **Owned Crates / Paths:**
  - `1A`: `v2/crates/sim-core/**`, `v2/crates/sim-api/**`, `v2/packages/bridge-types/**`, `v2/crates/sim-data/**`
  - `1B`: `v2/crates/sim-state/**`, `v2/crates/sim-session/src/{save_sparse*.rs,save_world.rs}`
  - `2A`: `v2/crates/sim-rules/**`
  - `2B`: `v2/crates/sim-combat/**`
- **Primary R7 Reports Audited (`12`):** `R7_{N01,H01,N02,H02,N03,H03,N04,H04,N05,H05,N06,H06}.md`
- **Cross-Cutting Reports Scanned (`5`) + Peer Handoffs:** `R7_{C02,C03,C04,C11,C13}.md` + Swarm board handoffs `#192` (`@r7c-m3-sess-edge`), `#193` (`@r7c-m4-render-ui`), `#195`/`#197` (`@r7c-m2-world-story`), `#196` (`@r7c-m3-sess-edge` full lock).
- **Board Status:** All cross-crate contracts `IC-W14-M1-01..05` and peer handoffs (`IC-W14-M2-06/07`, `IC-W14-M3-01..05`, `IC-W14-M4-01..05`) **100% LOCKED** on the Swarm board (`#194`, `#196`, `#197`, `#198`, `#199`).

---

## 1. Executive Summary & Conservation Accounting

### 1.1 Exact Conservation Table

$$\text{RAW\_INPUT} \;=\; \text{VERIFIED\_IN\_LANE} + \text{HANDED\_OUT} + \text{DEFERRED} + \text{FALSE\_POSITIVES} + \text{DUPLICATES\_MERGED}$$

$$112 \;=\; 81 + 1 + 0 + 1 + 29$$

| Source Report / Input Stream | Raw | Verified in M1 | Handed Out | Deferred | False Positives | Duplicates Merged | Notes |
|---|---:|---:|---:|---:|---:|---:|---|
| `R7_N01` (`sim-core`/`sim-api`/`bridge-types`, Neon) | 4 | 3 | 1 | 0 | 0 | 0 | `N01-3` (`FrontendBlock`) handed out to M3 `5A` (`IC-W14-M1-02`) |
| `R7_H01` (`sim-core`/`sim-api`/`bridge-types`, Helium) | 7 | 5 | 0 | 0 | 0 | 2 | `H01-P2-01` -> `N01-3`; `H01-P2-03` -> `RC1A-P2-01` |
| `R7_N02` (`sim-data` & 88-JSON, Neon) | 7 | 7 | 0 | 0 | 0 | 0 | `N02-06` upgraded P3->P2 merged with `H02-01` (`0 #[allow]` gate) |
| `R7_H02` (`sim-data` & `save_sparse`, Helium) | 7 | 2 | 0 | 0 | 0 | 5 | `H02-01/02/03/05` -> `1A` RCs; `H02-06` -> `RC1B-P2-05`; `H02-04/07` verified in `1A` |
| `R7_N03` (`sim-rules` Char/Cult/Dao, Neon) | 8 | 8 | 0 | 0 | 0 | 0 | All 8 verified in `2A` |
| `R7_H03` (`sim-rules` Char/Cult/Dao, Helium) | 8 | 5 | 0 | 0 | 0 | 3 | `H03-01/02/03` merged into `RC2A-P1-01/P2-02/P3-02` |
| `R7_N04` (`sim-rules` Craft/Items/Text, Neon) | 12 | 12 | 0 | 0 | 0 | 0 | All 12 verified in `2A` (`N04-04` root-caused to `serde_json` `BTreeMap`) |
| `R7_H04` (`sim-rules` Craft/Items/Text, Helium) | 15 | 7 | 0 | 0 | 1 | 7 | `H04-P3-04` rejected as `FP-M1-01`; 7 merged into `2A` RCs |
| `R7_N05` (`sim-combat`, Neon) | 8 | 8 | 0 | 0 | 0 | 0 | All 8 verified in `2B` |
| `R7_H05` (`sim-combat`, Helium) | 8 | 1 | 0 | 0 | 0 | 7 | 7 merged into `2B` RCs (`P1-02`/`P2-02`/`P2-03`/`P3-02`); `H05-P3-04` verified |
| `R7_N06` (`sim-state` & `save_world`/`save_sparse`, Neon) | 9 | 9 | 0 | 0 | 0 | 0 | All 9 verified in `1B` (`N06-7` upgraded P3->P2 merged with `H06-3`) |
| `R7_H06` (`sim-state` & `save_world`/`save_sparse`, Helium) | 10 | 5 | 0 | 0 | 0 | 5 | 5 merged into `1B` RCs; 5 unique P3s verified in `1B` |
| **Subtotal — 12 Primary M1 Reports** | **103** | **72** | **1** | **0** | **1** | **29** | `103 == 72 + 1 + 0 + 1 + 29` |
| `R7_C02-P1-06` (`2B` half: `tribulation.rs:335` stock precedence) | 1 | 1 | 0 | 0 | 0 | 0 | `RC2B-P1-03` (`IC-W14-M1-05`) |
| `R7_C03-P1-4` (`1B` half: `migrate_player` fractional purse) | 1 | 1 | 0 | 0 | 0 | 0 | `RC1B-P1-02` (`IC-W14-M1-04`) |
| `R7_C13-P1-3` (`1B` half: imported `agent["travel"]` keys) | 1 | 1 | 0 | 0 | 0 | 0 | `RC1B-P1-03` (`IC-W14-M2-06`) |
| `R7_C13-P1-4` (`1B` half: imported talismans `template`->`template_id`) | 1 | 1 | 0 | 0 | 0 | 0 | `RC1B-P1-04` (`#192`/`#194`) |
| `R7_C13-P2-10` (`1B` half: imported auction `lot_id` dedup) | 1 | 1 | 0 | 0 | 0 | 0 | `RC1B-P2-07` (`#192`/`#194`) |
| `R7_H13-14` (M3 `#192` -> `1A`: `view_dao.rs:227` doc) | 1 | 1 | 0 | 0 | 0 | 0 | `RC1A-P3-09` |
| `R7_H12-P2-04` (M3 `#192` -> `2A`: `blessed_bloodline.bt_bonus`) | 1 | 1 | 0 | 0 | 0 | 0 | `RC2A-P2-13` |
| `R7_N09-P3-05` (M2 `#195` -> `1A`: `CastLifeScenarioDef.once_per_pair`) | 1 | 1 | 0 | 0 | 0 | 0 | `RC1A-P3-10` (`IC-W14-M2-07`) |
| `IC-W14-M1-02` Additive DTO Bundle (M3 `#192` + M4 `#193` -> `1A`) | 1 | 1 | 0 | 0 | 0 | 0 | `RC1A-P1-04` (7 additive fields across 5 `sim-api` views + `bridge-types`) |
| **Subtotal — Cross-Cutting & Peer Handoffs** | **9** | **9** | **0** | **0** | **0** | **0** | `9 == 9 + 0 + 0 + 0 + 0` |
| **GRAND TOTAL (M1)** | **112** | **81** | **1** | **0** | **1** | **29** | **`112 == 81 + 1 + 0 + 1 + 29` (EXACT)** |

> **Oracle-Locked Exclusions Verified Honored (`0` re-reported -> `DEFERRED = 0`):** `combat_vectors.json` 379/379 oracle-locked semantics (`raw_expr.rs` alternate keys, `has_buff_batch_ended_listener` `!fl.has_kind`), retired `ItemCardDto.sealed` (`dao_an` Rule 6), `assets/data/*.json` CRLF, `f32 -> f64` static field widening, `zh_CN.po` Batch API, write-locked `v2_check*.py`/`oracle_diff.py`.
> **Other Cross-Cutting Items (`R7_C02`, `R7_C03`, `R7_C04`, `R7_C11`, `R7_C13`):** All remaining items live in `sim-world`/`sim-story` (M2), `sim-session/src/{actions,views,host*,ticker,lifecycle,god_mode}`/`edge`/`desktop` (M3), or `apps/web` (M4) and are accounted in those lanes' conservation tables; every shared boundary is locked under Section 2.

### 1.2 Verified Root Causes — `[REGRESSION]` vs `[PRE-EXISTING]` Split

| Severity | Total | `[REGRESSION]` (post-`7e97463e8`) | `[PRE-EXISTING]` (at `7e97463e8`) | Lane `1A` | Lane `1B` | Lane `2A` | Lane `2B` |
|---|---:|---:|---:|---:|---:|---:|---:|
| **P0** | **0** | 0 | 0 | 0 | 0 | 0 | 0 |
| **P1** | **18** | 12 | 6 | 4 | 4 | 7 | 3 |
| **P2** | **30** | 16 | 14 | 6 | 7 | 13 | 4 |
| **P3** | **33** | 6 | 27 | 10 | 7 | 13 | 3 |
| **TOTAL** | **81** | **34** | **47** | **20** | **18** | **33** | **10** |

### 1.3 Rejected False Positives (`1`), Handed-Out Items (`1`), and Merged Duplicates (`29`)

#### False Positives (`1`)
- **`FP-M1-01` (`R7_H04-P3-04` — `sim-rules/src/interaction_rules/mod.rs:147-148` `shares_kin_relation` checks `co_parent_id`):**
  - **Code Proof:** `a_rec.co_parent_id.as_deref() == Some(b_id) || b_rec.co_parent_id.as_deref() == Some(a_id)` is an intentional v2 kin-graph safety invariant consistent with `v2/crates/sim-world/src/ties/ties_pin.rs:89` and `v2/crates/sim-world/src/demographics/families.rs:232`. Because v2 explicitly tracks both parents (`parent_id` + `co_parent_id`), checking `co_parent_id` prevents a child from marrying or romancing their second parent. Reverting to v1's `parent_id`-only check would introduce an incest bug. **REJECTED.**

#### Handed-Out Items (`1`)
- **`HO-M1-01` (`R7_N01-3`, with duplicate `R7_H01-P2-01` merged) -> Handed out to M3 (`5A`, `v2/crates/sim-session/src/host_frontend.rs:210-233`):**
  - **Contract Lock (`IC-W14-M1-02` / `IC-W14-M3-05`, `#192`/`#194`/`#196`):** The published `FrontendBlock` wire contract (`sim-api/src/frontend_block.rs:149-150`, exported verbatim to `FrontendBlock.ts:11-12`) states `focus_baselines_structured` overwrites `focus_baselines` on matching keys. `sim-api` is canonical; `M3/5A` fixes `host_frontend.rs:210-233` to remove `allow_fb_keys` filtering of structured-only keys and prioritize `dto.risk_band` over flat `focus_baselines[k]`.

#### Duplicates Merged (`29`)
| Canonical RC / Target | Merged Duplicate Raw IDs | Count | Key Incremental Detail Folded |
|---|---|---:|---|
| `HO-M1-01` (`R7_N01-3`) | `R7_H01-P2-01` | 1 | Unmentioned `allow_fb_keys` structured-only drop |
| `RC1A-P2-01` (`R7_N01-2`) | `R7_H01-P2-03` | 1 | Confirmed 0 callers across `v2/crates` + `v2/edge` |
| `RC1A-P2-03` (`R7_N02-03`) | `R7_H02-03` | 1 | Confirmed 0 malformed live rows across 44,599 nodes |
| `RC1A-P2-04` (`R7_N02-04`) | `R7_H02-02`, `R7_H02-05` | 2 | Folded exact `list.len() == 2` check on `tier_cadence_bounds` |
| `RC1A-P2-06` (`R7_N02-06`) | `R7_H02-01` | 1 | Kept P2 severity + `active_files` `Vec` vs `OrdMap` drift |
| `RC1B-P2-01` (`R7_N06-2`) | `R7_H06-10` | 1 | Folded `check_escrow_invariant()` into encode guard |
| `RC1B-P2-04` (`R7_N06-5`) | `R7_H06-2` | 1 | Folded pre-player flush & player `.unwrap_or(0.0)` error handling |
| `RC1B-P2-05` (`R7_N06-6`) | `R7_H06-1`, `R7_H02-06` | 2 | Folded `SessionLightOwned::visit_map` one-sided `rating_mirror_*` + `save_sparse_people_nested.rs` 1-byte `tree_nodes` |
| `RC1B-P2-06` (`R7_N06-7`) | `R7_H06-3` | 1 | Kept P2 severity + fractional/non-numeric `reserved_listing_fee` |
| `RC1B-P3-01` (`R7_N06-8`) | `R7_H06-5` | 1 | Folded `id > MAX_TABLE_ID` silent no-op -> `try_migrate_player` |
| `RC2A-P1-01` (`R7_N03-01`) | `R7_H03-01` | 1 | 3-part composite overlapping `RC2A-P1-01`/`P1-02`/`P2-01` |
| `RC2A-P1-03` (`R7_N04-01`) | `R7_H04-P1-01` | 1 | Confirmed T0/T1/T2 refusal arithmetic |
| `RC2A-P1-04` (`R7_N04-02`) | `R7_H04-P1-02` | 1 | Confirmed 37 Ice arts vs 82 Water arts |
| `RC2A-P1-05` (`R7_N04-03`) | `R7_H04-P2-01` | 1 | Confirmed `requires_pattern: false` + missing `is_sealable_art` |
| `RC2A-P2-02` (`R7_N03-04`) | `R7_H03-02` | 1 | Confirmed 151/151 `traits.json` rows have distinct `name_vi` |
| `RC2A-P2-06` (`R7_N04-08`) | `R7_H04-P2-04`, `R7_H04-P2-06`, `R7_H04-P3-02` | 3 | Folded `prose.rs:428` `mem_kind` shadowing, `winner_sect_id` in `prose.rs:325,360`, and `npc_event` in `prose_cause_select.rs:10` |
| `RC2A-P2-08` (`R7_N04-10`) | `R7_H04-P2-02` | 1 | Folded empty `base_id` refusal |
| `RC2A-P3-02` (`R7_N03-07`) | `R7_H03-03` | 1 | Confirmed `cultivation_rules.gd:317-322` |
| `RC2B-P1-02` (`R7_N05-02`) | `R7_H05-P2-01` | 1 | Folded `side`/`kind` validation (also covered in `RC2B-P2-03`) |
| `RC2B-P2-02` (`R7_N05-04`) | `R7_H05-P2-02` | 1 | Folded `tick_type`/`elem_type`/`tick_c`/status `kind`/`dtype` |
| `RC2B-P2-03` (`R7_N05-05`) | `R7_H05-P2-03`, `R7_H05-P2-04`, `R7_H05-P3-01`, `R7_H05-P3-02` | 4 | Unified all packed & raw compiler domain/vocab/bounds gaps |
| `RC2B-P3-02` (`R7_N05-08`) | `R7_H05-P3-03` | 1 | Confirmed `tribulation_runner.gd:872-908` |
| **Total Merged** | | **29** | |

---

## 2. Locked Cross-Crate & Internal Contracts (`IC-W14-M1-*`)

All contracts below were negotiated and LOCKED live on the Swarm board (`#192`–`#198`):

| Contract ID | Parties | Locked Specification |
|---|---|---|
| **`IC-W14-M1-01`** (locks `IC-W14-M3-01`) | M1 `1A` <-> M3 `5A`/`5C`/`6` <-> M4 `8A` | **Settings ADR-0007 Purity & Retreat Wake Prefs:** `1A` removes `retreat_wake_on_event`, `retreat_wake_on_season_cap`, `retreat_max_seasons` from BOTH `SettingsView` and `SettingsPatch` (`sim-api/src/settings.rs`) so `SettingsView` is 100% pure global non-sim prefs safe to persist to `<userData>/settings.json` / `localStorage`. `1A` adds `retreat_wake_on_event: bool` (default `true`), `retreat_wake_on_season_cap: bool` (default `true`), `retreat_max_seasons: u32` (default `20`) with `#[serde(default = ...)]` to **`WorldSummaryView`** (`sim-api/src/view.rs`). `5C` (`host_dispatch.rs`) hydrates them from `session.retreat_wake_prefs` + `player.extras["retreat_max_seasons"]`/`session.knowledge`; `5A` (`host_turn_verbs.rs`, `host_commands.rs`) removes `self.settings.retreat_*` fallback; `8A` (`SettingsModal`) reads from `WorldSummaryView` and mutates solely via `Command::SetRetreatWakePrefs`. Display options (`ui_scale`, `window_mode`) stay in local shell persistence outside `SimHost`/`SettingsView`. |
| **`IC-W14-M1-02`** (locks `IC-W14-M3-04` + `#193`) | M1 `1A` <-> M3 `5A`/`5C`/`6` <-> M4 `7A`/`8A`/`8B`/`8C` | **Additive `sim-api` DTOs, `Breakdown` Wire Sanitization, `SimFault`, `FrontendBlock`:** `1A` adds `#[serde(default)]` fields: `ItemCardDto.{is_non_fungible: bool, fence_eligible: bool, consign_eligible: bool}`, `CongPhapSlotDto.tech_kind: Option<String>` (`#[ts(optional = nullable)]`, backing `CharacterView.known_manuals`), `RefiningDetailView.active_multi_job_paused: bool`, `TalismanDetailView.active_sealing_job_paused: bool`, `ObserverDashboardView.{total_events_count: u32, active_era_id: Option<String>}`, `QuestSummaryDto.current_stage_kind: Option<String>`, `DaoDoView.capabilities: Vec<u32>`, and `Reply::SimFault.poisoned: Option<bool>` (`#[serde(default)] #[ts(optional = nullable)]`). `1A` wires `#[serde(serialize_with = ...)]` (`breakdown_wire.rs`) calling `Breakdown::sanitized_for_wire()` on ALL 5 `sim-api` `Breakdown` DTO fields (`TooltipView.breakdown`, `StatSheetRowDto.breakdown`, `EconomyDetailView.conservation`, `FightPlaybackView.autopsy`, `ProvinceDetailView.breakdowns`) — `5C` needs zero per-builder calls. `1A` fixes `DaoWayGraphNodeDto.kind` doc (`R7_H13-14`). `1A` regenerates `@ttd/bridge-types` (`src/generated/*.ts` + `fix_generated_extensions.mjs` + `dist/` + `src/index.ts`). `5A` aligns `host_frontend.rs` to `FrontendBlock` doc (`HO-M1-01`). |
| **`IC-W14-M1-03`** (clarifies `IC-W14-M3-03`) | M1 `1B` <-> M2 `3B`/`4A`/`4B` <-> M3 `5A`/`5B` | **`ActorClaims` & Winter Ratings Persistence (Zero TTD2 Schema Bump):** `SessionState.rating_pending` (`sim-state/src/session_state.rs:230`) is strongly typed **`sim_state::RatingBatchState`** (NOT `Option<Value>`) and is ALREADY serialized by `save_sparse.rs:272`. `3B` (`RatingService`) exposes `export_pending_batch(&self) -> sim_state::RatingBatchState` and `restore_pending_batch(&mut self, batch: &sim_state::RatingBatchState)`. `db.world.w_npc_arcs["actor_claims"]` is ALREADY persisted by `save_sparse.rs` (`write_world_named`). `0` TTD2 schema changes in `1B`; `5A`/`5B` sync `session.rating_pending` and call `hydrate_claims_from_db` on load/import/rollback. |
| **`IC-W14-M1-04`** (`R7_C03-P1-4`, `R7_C13-P1-3/4/P2-10`, `IC-W14-M2-06/07`) | M1 `1B` <-> M2 `3A`/`4B` <-> M3 `5A`/`5B`/`5C` <-> M4 `8C` | **Possession Fractional Remainder & Godot v3 Import Normalization:** (1) `1B` adds `MoneyLedger::try_migrate_player` + `MoneyLedger::settle_player_fractional_remainder(&mut self, pool_key: Option<&MarketKey>, cause: &MoneyCause) -> SimResult<f64>` (routes `player_balance - floor(player_balance)` to `Holder::Pool` or burns when `None`, preserving `ledger_gap() == 0` matching v1 `session_succession.gd:1230-1240`); `5B` (`lifecycle.rs:404`) calls it at possession (`"possess_rounding"`) and `5A` (`turn_cult_death.rs:220`) clears post-detach NPC dust. (2) `1B` (`import_tables_v1_compat.rs`) normalizes imported `agent["travel"]` (`origin_id`->`origin`, `dest_id`->`dest`, `eta_seasons`->`arrive_season = abs_season + eta_seasons`), copies string `ItemRecord.template` -> `template_id` when `None`, deduplicates auction `lot_id`s BEFORE escrow seeding, and seeds escrow for both player and NPC consignors with `reserved_listing_fee > 0` (`3A` handles dead-NPC refund settlement). |
| **`IC-W14-M1-05`** (`R7_C02`, `R7_C11`, `IC-W14-M2-07`) | M1 `1A`/`2A`/`2B` <-> M2 `4A`/`4B` <-> M3 `5A`/`5C` | **Shared `sim-rules`/`sim-combat`/`sim-data` SSOT Helpers:** (1) `2A` (`talismans_sealable.rs` + `talismans.rs`) exports `pub fn is_sealable_art(art: &CombatArtDef) -> Result<(), (&'static str, String)>`, fixes `"ice"->"bang"` + `art.tags`, sets `requires_pattern: true` for Phù Bảo (`5A` calls `is_sealable_art`). (2) `2A` (`refinery.rs`) fixes `avg_rarity: 0.0` sentinel, adds `"zero_stat_jewellery"` + empty `base_id` refusals, and exports `pub fn commission_success_chance(gd, target_tier, forge_level, rho) -> Breakdown` (`5A` consumes). (3) `2A` (`bilingual.rs`) stops falling back to raw `req.speaker_sect` into `{sect}` (`4B` stops passing raw `"s<N>"`). (4) `2A` (`cultivation/rules.rs`) reads `extras["blessed_bloodline"]["bt_bonus"]` clamped `0.0..=0.03` (`* 100.0` pp into `other_pp`). (5) `1A` (`defs_story.rs`/`ingest_story.rs`) adds `CastLifeScenarioDef.once_per_pair: bool` (`4A` enforces). (6) `2B` (`tribulation.rs:335`) fixes `stock.get(aid).or_else(|| stock.get(tpl))` (`5A` populates `run_remaining["tal:<tpl>:t<tier>"]`; `end_meters` already returned at `tribulation.rs:610`). (7) `2B` (`sim_build.rs:60,81`) fixes omitted `ward_layer = 1.0`, `crit_mult = 1.7`. |
| **`IC-W14-M1-INT-01`** (internal M1) | M1 `1A` <-> M1 `1B` | **Non-Canonical 1-Byte `tree_nodes` Rejection:** `1A` (`sim-data/src/records_entities.rs:458,468`, `RC1A-P3-08`) and `1B` (`sim-session/src/save_sparse_people_nested.rs:37,43`, `RC1B-P2-05`) BOTH require `!rest.is_empty()` for tags `0` and `1` so `[0]`/`[1]` fail closed. |
| **`IC-W14-M1-INT-02`** (internal M1) | M1 `1A` <-> M1 `2A` | **Canonical `tone_by_trait` Ordering (`RC2A-P1-06`):** Because `serde_json` lacks `preserve_order` (`BTreeMap`), `1A` (`sim-data/src/registry.rs` post-ingest finalize) reorders `GameData.npc_dialogue_lines.tone_by_trait` in exact `traits.json["personality"]` array order (`brave`, `cautious`, `calm`, ...). `2A` (`bilingual_overlay.rs` + `bilingual.rs`) preserves base `dl.tone_by_trait` order across EN/ZH overlays and supports personality name aliases in `resolve_dialogue_tone`. |

---

## 3. Strictly File-Disjoint Wave 14 Sub-Lane Partition (`0` Shared Files)

All **109** paths below (97 existing + 12 new reserved helper/test files) have **0 overlap** across `1A`, `1B`, `2A`, `2B` AND **0 overlap** with M2 (`sim-world`, `sim-story`), M3 (`sim-session` excl. `save_sparse*.rs`/`save_world.rs`, `edge`, `desktop`, `tools`), and M4 (`apps/web`).

### Execution Order & Recommended Models

| Sub-Lane | Stage | Owned Scope | RCs (`P0/P1/P2/P3`) | Recommended Model | Rationale |
|---|---|---|---:|---|---|
| **`1A`** | **S0** (Foundation) | `sim-core`, `sim-api`, `@ttd/bridge-types`, `sim-data` | `20` (`0/4/6/10`) | **`gemini-4-neon` (`high`)** | Must land first in Stage S0: wire DTO contract changes (`IC-W14-M1-01/02`) unblock `5A`/`5C`/`8A`/`8B`/`8C`, security-critical `FsAssetSource` NTFS junction prefix walk, `CastLifeScenarioDef.once_per_pair` unblocks `4A`, and `tone_by_trait` canonical ordering unblocks `2A`. |
| **`1B`** | **S0** (Foundation) | `sim-state`, `sim-session/src/{save_sparse*.rs,save_world.rs}` | `18` (`0/4/7/7`) | **`gemini-4-neon` (`high`; `xhigh` on retry)** | Must land in Stage S0: Formula H conservation (`2^53` exactness, `try_migrate_player`, `settle_player_fractional_remainder`) unblocks `5A`/`5B`, Tag-2/Tag-3 MessagePack strictness & finiteness security, Godot v3 save import normalizers (`agent["travel"]`, talismans `template_id`, auction `lot_id` + NPC escrow). |
| **`2A`** | **S1** (Domain Rules) | `sim-rules` | `33` (`0/7/13/13`) | **`gemini-4-neon` (`high`)** | Broad 33-RC surface with deep v1 oracle parity: `*_with_gd` cultivation/mana sweeps, Phù Bảo `is_sealable_art` + element mapping, `commission_success_chance` + `avg_rarity` sentinel, `tone_by_trait` ordering, and 11 `prose_composer.gd` parity RCs. Exports SSOT helpers consumed by `5A` in Stage S2. |
| **`2B`** | **S1** (Combat Engine) | `sim-combat` | `10` (`0/3/4/3`) | **`gemini-4-neon` (`high`)** | Invariant-critical combat compiler & runtime parity (`sim_build` `ward_layer`/`crit_mult`, `consume.per == 0.0`, `Fight::m` `DisableFullSet`, `tribulation` stock precedence, packed/raw validation) with strict 379/379 `combat_vectors.json` non-regression constraint. |

### Exact Disjoint File Lists & LOC Headroom Guards (`<= 780` LOC Hard Cap)

#### Sub-Lane `1A` (`37` existing + `3` new = `40` paths)
- **Existing (`sim-core`):**
  - `v2/crates/sim-core/src/gmath.rs`
  - `v2/crates/sim-core/src/rng.rs`
  - `v2/crates/sim-core/tests/primitives_oracle.rs` *(714 LOC — keep additions concise)*
- **Existing (`sim-api` & `@ttd/bridge-types`):**
  - `v2/crates/sim-api/src/audio_cue.rs`
  - `v2/crates/sim-api/src/lib.rs`
  - `v2/crates/sim-api/src/settings.rs`
  - `v2/crates/sim-api/src/view.rs`
  - `v2/crates/sim-api/src/view_character.rs`
  - `v2/crates/sim-api/src/view_craft_abode.rs`
  - `v2/crates/sim-api/src/view_dao.rs`
  - `v2/crates/sim-api/src/view_fight.rs`
  - `v2/crates/sim-api/src/view_lifecycle.rs`
  - `v2/crates/sim-api/src/view_observer_god.rs`
  - `v2/crates/sim-api/src/view_story.rs`
  - `v2/crates/sim-api/src/view_tests.rs` *(716 LOC — remove `export_all_bindings()` call here; put new W14 tests in `view_w14_tests.rs`)*
  - `v2/crates/sim-api/src/view_world.rs`
  - `v2/packages/bridge-types/src/index.ts`
  - `v2/packages/bridge-types/src/generated/` *(regenerated via `ts-rs` + `fix_generated_extensions.mjs`)*
  - `v2/packages/bridge-types/dist/` *(rebuilt via `pnpm --filter @ttd/bridge-types build`)*
- **Existing (`sim-data`):**
  - `v2/crates/sim-data/src/defs_story.rs`
  - `v2/crates/sim-data/src/ingest_combat.rs`
  - `v2/crates/sim-data/src/ingest_dao.rs`
  - `v2/crates/sim-data/src/ingest_dao_pack.rs`
  - `v2/crates/sim-data/src/ingest_domain.rs`
  - `v2/crates/sim-data/src/ingest_items.rs`
  - `v2/crates/sim-data/src/ingest_meta.rs`
  - `v2/crates/sim-data/src/ingest_social.rs`
  - `v2/crates/sim-data/src/ingest_story.rs`
  - `v2/crates/sim-data/src/ingest_world.rs` *(683 LOC)*
  - `v2/crates/sim-data/src/load_checks.rs`
  - `v2/crates/sim-data/src/loader.rs`
  - `v2/crates/sim-data/src/loader_fs.rs`
  - `v2/crates/sim-data/src/records_entities.rs`
  - `v2/crates/sim-data/src/registry.rs`
  - `v2/crates/sim-data/src/registry_ingest.rs`
  - `v2/crates/sim-data/src/shard.rs`
  - `v2/crates/sim-data/tests/loader_and_validation_negatives.rs` *(728 LOC — put new W14 tests in `wave14_loader_and_ingest_tests.rs`)*
- **New Reserved Files (`1A`):**
  - `v2/crates/sim-api/src/breakdown_wire.rs` *(wire-sanitizing serde helpers for `Breakdown` / `Option<Breakdown>` / `Vec<Breakdown>`)*
  - `v2/crates/sim-api/src/view_w14_tests.rs` *(Wave 14 `sim-api` contract & regression tests)*
  - `v2/crates/sim-data/tests/wave14_loader_and_ingest_tests.rs` *(Wave 14 `sim-data` symlink/junction, stem validation, ingest negative tests)*

#### Sub-Lane `1B` (`17` existing + `5` new = `22` paths)
- **Existing (`sim-state` & `sim-session` save codecs):**
  - `v2/crates/sim-state/src/hydrate_godot/mod.rs`
  - `v2/crates/sim-state/src/import_json.rs`
  - `v2/crates/sim-state/src/import_tables.rs` *(752 LOC — extract v1 compat normalizers to `import_tables_v1_compat.rs`)*
  - `v2/crates/sim-state/src/ledger/batch.rs`
  - `v2/crates/sim-state/src/ledger/checked_math.rs`
  - `v2/crates/sim-state/src/ledger/escrow.rs`
  - `v2/crates/sim-state/src/ledger/mod.rs` *(766 LOC — extract player migration & fractional settlement to `ledger/migrate.rs`)*
  - `v2/crates/sim-state/src/world_db/audit.rs`
  - `v2/crates/sim-state/src/world_db/mod.rs` *(757 LOC — keep duplicate-key checks concise)*
  - `v2/crates/sim-state/src/world_db/setters.rs`
  - `v2/crates/sim-state/tests/import_and_ledger.rs`
  - `v2/crates/sim-state/tests/ledger_hardening.rs`
  - `v2/crates/sim-state/tests/ledger_player_identity.rs`
  - `v2/crates/sim-session/src/save_sparse.rs` *(declares `#[path = "save_sparse_strict.rs"] pub(crate) mod strict;` — **ZERO edits to `sim-session/src/lib.rs`!**)*
  - `v2/crates/sim-session/src/save_sparse_people_nested.rs`
  - `v2/crates/sim-session/src/save_sparse_session.rs`
  - `v2/crates/sim-session/src/save_world.rs` *(749 LOC — delegates MsgPack strict pre-scan to `save_sparse::strict`)*
- **New Reserved Files (`1B`):**
  - `v2/crates/sim-state/src/ledger/migrate.rs` *(checked `try_migrate_player`, `absorb_player_aliases`, `settle_player_fractional_remainder`)*
  - `v2/crates/sim-state/src/import_tables_v1_compat.rs` *(Godot v3 `agent["travel"]`, `ItemRecord.template->template_id`, auction `lot_id` dedup + strict player/NPC escrow)*
  - `v2/crates/sim-state/tests/wave14_state_tests.rs` *(Wave 14 `sim-state` P1/P2/P3 tests)*
  - `v2/crates/sim-session/src/save_sparse_strict.rs` *(strict MsgPack duplicate-key & non-finite `f32`/`f64` pre-scanner for Tag-2 and Tag-3 `RestOwned`)*
  - `v2/crates/sim-session/tests/wave14_save_codec_tests.rs` *(Wave 14 Tag-2/Tag-3 codec & finiteness regression tests)*

#### Sub-Lane `2A` (`27` existing + `2` new = `29` paths)
- **Existing (`sim-rules`):**
  - `v2/crates/sim-rules/src/character/linh_can.rs`
  - `v2/crates/sim-rules/src/character/rules.rs`
  - `v2/crates/sim-rules/src/character/stat_sheet.rs` *(762 LOC — minimal additions only)*
  - `v2/crates/sim-rules/src/character/stat_sheet_phases.rs` *(732 LOC)*
  - `v2/crates/sim-rules/src/character/traits.rs`
  - `v2/crates/sim-rules/src/crafting/alchemy.rs`
  - `v2/crates/sim-rules/src/crafting/herbs.rs`
  - `v2/crates/sim-rules/src/crafting/mod.rs` *(pub mod + re-export `is_sealable_art`)*
  - `v2/crates/sim-rules/src/crafting/refinery.rs`
  - `v2/crates/sim-rules/src/crafting/talismans.rs` *(extract `is_sealable_art` + element resolver to `talismans_sealable.rs`)*
  - `v2/crates/sim-rules/src/cultivation/cong_phap.rs` *(693 LOC)*
  - `v2/crates/sim-rules/src/cultivation/cong_phap_progress.rs`
  - `v2/crates/sim-rules/src/cultivation/rules.rs`
  - `v2/crates/sim-rules/src/dao/tree_ops.rs`
  - `v2/crates/sim-rules/src/dao/tree_path.rs`
  - `v2/crates/sim-rules/src/dao/way_glimpse.rs`
  - `v2/crates/sim-rules/src/items/slots.rs`
  - `v2/crates/sim-rules/src/text/bilingual.rs` *(771 LOC — keep edits tight, `<= 780`)*
  - `v2/crates/sim-rules/src/text/bilingual_overlay.rs`
  - `v2/crates/sim-rules/src/text/chronicle_prose.rs`
  - `v2/crates/sim-rules/src/text/prose.rs`
  - `v2/crates/sim-rules/src/text/prose_cause_select.rs`
  - `v2/crates/sim-rules/src/text/prose_core_select.rs`
  - `v2/crates/sim-rules/src/text/prose_overlay.rs` *(711 LOC — keep edits `<= 780`)*
  - `v2/crates/sim-rules/src/text/prose_tables.rs`
  - `v2/crates/sim-rules/tests/rules_wave13_p2_p3_tests.rs` *(fix vacuous `"bold"` test)*
  - `v2/crates/sim-rules/tests/rules_wave13_tests.rs`
- **New Reserved Files (`2A`):**
  - `v2/crates/sim-rules/src/crafting/talismans_sealable.rs` *(v1 `is_sealable_art` whitelist + `art.tags` + `"ice"->"bang"` element resolver)*
  - `v2/crates/sim-rules/tests/rules_wave14_tests.rs` *(all Wave 14 `2A` P1/P2/P3 regression tests)*

#### Sub-Lane `2B` (`16` existing + `2` new = `18` paths)
- **Existing (`sim-combat`):**
  - `v2/crates/sim-combat/src/compiler/build_compile.rs` *(691 LOC)*
  - `v2/crates/sim-combat/src/compiler/constants.rs` *(702 LOC)*
  - `v2/crates/sim-combat/src/compiler/mod.rs` *(declare `sim_build_helpers`)*
  - `v2/crates/sim-combat/src/compiler/pack_action.rs`
  - `v2/crates/sim-combat/src/compiler/pack_override.rs`
  - `v2/crates/sim-combat/src/compiler/pack_profile.rs`
  - `v2/crates/sim-combat/src/compiler/raw_art.rs`
  - `v2/crates/sim-combat/src/compiler/raw_expr.rs`
  - `v2/crates/sim-combat/src/compiler/sim_build.rs` *(777 LOC — MUST extract state/counter dedup + validation helper to `sim_build_helpers.rs` to stay `< 750` LOC!)*
  - `v2/crates/sim-combat/src/engine/mod.rs`
  - `v2/crates/sim-combat/src/ranking_walk.rs`
  - `v2/crates/sim-combat/src/tribulation.rs`
  - `v2/crates/sim-combat/src/tribulation_rules.rs`
  - `v2/crates/sim-combat/src/types/profile.rs`
  - `v2/crates/sim-combat/tests/combat_dll_fuzz_oracle.rs`
  - `v2/crates/sim-combat/tests/combat_mechanics_ranking_oracle.rs`
- **New Reserved Files (`2B`):**
  - `v2/crates/sim-combat/src/compiler/sim_build_helpers.rs` *(state/counter dedup & validation helpers keeping `sim_build.rs` comfortably under 780 LOC)*
  - `v2/crates/sim-combat/tests/wave14_combat_tests.rs` *(all Wave 14 `2B` P1/P2/P3 regression tests)*

---

## 4. Detailed Root-Cause Blueprints by Sub-Lane (All `81/81` Verified RCs)

---

### Sub-Lane `1A` — `sim-core`, `sim-api`, `@ttd/bridge-types`, `sim-data` (`20` RCs: `0 P0, 4 P1, 6 P2, 10 P3`)

#### `RC1A-P1-01` — P1 `[REGRESSION]` — `SettingsView`/`SettingsPatch` mix simulation-state `retreat_*` fields into ADR-0007 non-sim settings contract (`R7_N01-1`, `IC-W14-M1-01`)
- **Locations:** `v2/crates/sim-api/src/settings.rs:1-4,45-50,134-142,218-226`, `v2/crates/sim-api/src/view.rs:240-303` (`WorldSummaryView`), `v2/packages/bridge-types/src/generated/{SettingsView,SettingsPatch,WorldSummaryView}.ts`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 added `retreat_wake_on_event`, `retreat_wake_on_season_cap`, and `retreat_max_seasons` onto `SettingsView` and `SettingsPatch` to make `SettingsModal` reflect them, violating ADR-0007 (which forbids `Command::UpdateSettings` from touching `sim_hash`-covered simulation state) and creating a dual-writer split-brain with `Command::SetRetreatWakePrefs` (`SessionState.retreat_wake_prefs`, `player.extras["retreat_max_seasons"]`). Once global settings persistence (`settings.json` / `localStorage`) ships in Wave 14, keeping save-scoped retreat fields inside `SettingsView` would also leak one save's sim state into unrelated saves.
  2. **Sibling sweep:** Checked all remaining 16 fields of `SettingsView` (`locale`, `audio_*`, `tooltip_*`, `reduced_motion`, `colorblind`, `fighter_style`): 100% are purely local presentation/audio/accessibility prefs with zero `sim_hash` or simulation-step reads.
  3. **Structural fix design:** Remove `retreat_wake_on_event`, `retreat_wake_on_season_cap`, and `retreat_max_seasons` from `SettingsView`, `SettingsPatch`, `SettingsView::default()`, and `SettingsView::apply_patch()`. Add them with `#[serde(default = ...)]` (`true`, `true`, `20`) onto `WorldSummaryView` in `v2/crates/sim-api/src/view.rs` as the canonical save-scoped read view (paired with `M3/5C` hydration in `host_dispatch.rs`, `M3/5A` removing `self.settings.retreat_*` fallback, and `M4/8A` routing `SettingsModal` strictly through `Command::SetRetreatWakePrefs`). Regenerate `@ttd/bridge-types`.
- **Mandatory Regression Test (`v2/crates/sim-api/src/view_w14_tests.rs`):**
  - `settings_view_excludes_retreat_sim_state_and_world_summary_carries_defaults`: Assert serialized `SettingsView::default()` JSON object has NO `retreat_wake_on_event`, `retreat_wake_on_season_cap`, or `retreat_max_seasons` keys; assert `WorldSummaryView` deserialized from a legacy JSON payload omitting those 3 keys defaults to `(true, true, 20)` and round-trips `(false, false, 75)` cleanly; assert generated TS string for `SettingsPatch` does not contain `"retreat_"`.

#### `RC1A-P1-02` — P1 `[REGRESSION]` — `FsAssetSource` intermediate directory symlink / NTFS junction escape bypassed on `NotFound` (`R7_N02-01`)
- **Locations:** `v2/crates/sim-data/src/loader_fs.rs:69-95` (`canonical_file_within`), `v2/crates/sim-data/src/loader_fs.rs:125-146` (`dir_candidates`).
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 extracted `loader_fs.rs` and used `std::fs::symlink_metadata(&candidate)` on the full joined path `root.join(normalized)`, returning `Ok(None)` immediately on `ErrorKind::NotFound`. Because `symlink_metadata` only suppresses symlink following on the *final* component, the OS silently follows escaping intermediate directory symlinks/NTFS junctions (`ov/l10n/vi -> <outside>`), probes `<outside>/<missing>`, sees `NotFound`, and returns `Ok(None)` instead of `Err(SimError::Invariant)` — creating both an outside-root existence oracle and silent fallback to base assets/EN locale.
  2. **Sibling sweep:** Audited every filesystem path entry point in `loader_fs.rs`: `canonical_file_within` (feeds `resolve_read_path`, `read_bytes*`, `try_exists*`, `try_is_override_path`, `resolve_stem_kind`) AND `dir_candidates` (feeds `list_json_files`, `list_subdirs`) share the exact same leaf-only `symlink_metadata` flaw; `scan_root_layer` (`loader_fs.rs:155-230`) walks direct children of `canon_root` and calls `canonical_entry_within` per entry, which is safe at depth 1 but benefits from the same shared prefix validator.
  3. **Structural fix design:** Introduce one shared private helper `FsAssetSource::walk_canonical_within(root: &Path, normalized: &str, optional_root: bool) -> SimResult<Option<PathBuf>>` that canonicalizes `root` first (returning `Ok(None)` if `optional_root && NotFound`), then walks each `/` segment of `normalized` incrementally (`cur.push(seg)`): at every segment, run `symlink_metadata(&cur)` -> if `NotFound`, return `Ok(None)` (now guaranteed inside an already-verified in-root parent!); otherwise `canonicalize(&cur)` and assert `canon.starts_with(&canon_root)` before advancing (also catching dangling intermediate symlinks via `canonicalize` failure!). Route BOTH `canonical_file_within` and `dir_candidates` through `walk_canonical_within`.
- **Mandatory Regression Test (`v2/crates/sim-data/tests/wave14_loader_and_ingest_tests.rs`):**
  - `fs_asset_source_rejects_escaping_intermediate_symlink_or_junction_even_on_missing_leaf`: Create temp `base/`, `ov/`, and sibling `<outside>/`; create directory symlink/NTFS junction `ov/l10n/vi -> <outside>` (where `missing.json` does NOT exist in `<outside>`); assert `try_exists("l10n/vi/missing.json")`, `try_exists_in_override("l10n/vi/missing.json")`, `read_bytes("l10n/vi/missing.json")`, `list_json_files("l10n/vi/missing_sub")`, and `resolve_stem_kind("esc")` (with `ov/esc -> <outside>` lacking `_shard_manifest.json`) ALL return `Err(SimError::Invariant { .. })` (never `Ok(false)` / `Ok(None)` / `Ok(vec![])`).

#### `RC1A-P1-03` — P1 `[REGRESSION]` — `resolve_stem_kind` and `load_logical_stem` bypass `validate_logical_path` (`R7_N02-02`)
- **Locations:** `v2/crates/sim-data/src/loader_fs.rs:329-356`, `v2/crates/sim-data/src/loader.rs:329-357`, `v2/crates/sim-data/src/shard.rs:149-166`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 hardened `validate_logical_path` (`loader.rs:110-156`) with trailing-dot, trailing-space, and Windows reserved device-name guards, and `AssetSource::resolve_stem_kind`'s default impl inherited it via `try_exists`. However, both concrete overrides (`FsAssetSource::resolve_stem_kind`, `MemoryAssetSource::resolve_stem_kind`) bypassed `validate_logical_path` and passed raw `format!("{stem}.json")` / `format!("{stem}/_shard_manifest.json")` directly into `root.join(...)` (where on Windows `"C:/Windows/win.json"` replaces `root` completely!), while `load_logical_stem` retained an older hand-rolled filter missing trailing-dot/space and reserved-name checks (`"foo."` resolves `foo/_shard_manifest.json` on NTFS).
  2. **Sibling sweep:** Checked all `AssetSource` trait methods in `loader.rs` and `loader_fs.rs`: `read_bytes`, `read_bytes_in_override`, `try_exists`, `try_is_override_path`, `try_exists_in_override`, `list_json_files`, `list_subdirs` all invoke `validate_logical_path`; ONLY `resolve_stem_kind` (both impls) and `load_logical_stem` bypassed it.
  3. **Structural fix design:** Extract a single `pub(crate) fn validate_stem(stem: &str) -> SimResult<(String, String)>` helper in `loader.rs` that rejects empty stems or path separators (`/` / `\` / `:`), builds `mono_path = validate_logical_path(&format!("{stem}.json"))?` and `manifest_path = validate_logical_path(&format!("{stem}/{SHARD_MANIFEST_FILE}"))?`, and call `validate_stem(stem)?` at the entry of `load_logical_stem`, `FsAssetSource::resolve_stem_kind`, and `MemoryAssetSource::resolve_stem_kind`.
- **Mandatory Regression Test (`v2/crates/sim-data/tests/wave14_loader_and_ingest_tests.rs`):**
  - `resolve_stem_kind_and_load_logical_stem_reject_traversal_drive_and_win32_reserved_stems`: Assert `FsAssetSource::resolve_stem_kind`, `MemoryAssetSource::resolve_stem_kind`, and `load_logical_stem` ALL return `Err(SimError::InvalidRequest { .. })` for `"../outside"`, `"C:/Windows/win"`, `"foo."`, `"foo "`, `"CON"`, `"NUL"`, `"a/b"`, and `""`, including when a valid `foo/_shard_manifest.json` exists on disk.

#### `RC1A-P1-04` — P1 `[REGRESSION]` — Additive `sim-api` DTO Contract Bundle for Wave 14 M3/M4 Wiring (`IC-W14-M1-02`, from `#192`/`#193`)
- **Locations:** `v2/crates/sim-api/src/{view_character.rs, view_craft_abode.rs, view_observer_god.rs, view_story.rs, view_dao.rs}` + `v2/packages/bridge-types/{src/generated/, dist/, src/index.ts}`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 web windows (`MarketSellTab`, `MarketShadowDeskTab`, `AuctionConsignBar`, `CharacterCongPhapTab`, `RefiningWindow`, `TalismansWindow`, `HudOverlaysMount`, `QuestsWindow`, `MapContextMenu`) had to guess server-side eligibility, paused-job state, event cursors, quest stage kind, manual kind, and Dao capability `21` via brittle client heuristics (e.g., hardcoded node ID `5365`, slicing a 12-item newest-first headline ring, misclassifying `is_non_fungible`/`fence_eligible`/`consign_eligible`).
  2. **Sibling sweep:** Audited all 5 requested DTOs against `@ttd/bridge-types` rules (no `Value`, no bare `u64`/`i64`/`usize`, no top-level `kind` on `Reply` tuple structs, `#[serde(default)]` for backwards compatibility, `#[ts(optional = nullable)]` on nullable `Option<T>`).
  3. **Structural fix design:** Add these exact additive `#[serde(default)]` fields to `sim-api` and cleanly regenerate `@ttd/bridge-types` (`src/generated/*.ts` + `fix_generated_extensions.mjs` + `dist/`):
     - `ItemCardDto` (`view_character.rs`): `pub is_non_fungible: bool`, `pub fence_eligible: bool`, `pub consign_eligible: bool`
     - `CongPhapSlotDto` (`view_character.rs`): `#[ts(optional = nullable)] pub tech_kind: Option<String>`
     - `RefiningDetailView` (`view_craft_abode.rs`): `pub active_multi_job_paused: bool`
     - `TalismanDetailView` (`view_craft_abode.rs`): `pub active_sealing_job_paused: bool`
     - `ObserverDashboardView` (`view_observer_god.rs`): `pub total_events_count: u32`, `#[ts(optional = nullable)] pub active_era_id: Option<String>`
     - `QuestSummaryDto` (`view_story.rs`): `#[ts(optional = nullable)] pub current_stage_kind: Option<String>`
     - `DaoDoView` (`view_dao.rs`): `pub capabilities: Vec<u32>`
- **Mandatory Regression Test (`v2/crates/sim-api/src/view_w14_tests.rs`):**
  - `w14_additive_dto_fields_default_on_legacy_json_and_export_without_bigint`: Deserialize legacy JSON omitting all 10 new fields across all 7 DTOs -> assert defaults (`false`/`None`/`0`/`vec![]`); round-trip populated JSON -> assert exact equality; verify `ts-rs` export for every touched DTO emits valid TS with zero `bigint`/`any`/`unknown` and NodeNext `.js` extensions intact.

#### `RC1A-P2-01` — P2 `[REGRESSION]` — `Breakdown::sanitized_for_wire()` is dead/unwired, leaving JSON `null` for non-finite `f64` (`R7_N01-2`, merged `R7_H01-P2-03`, `IC-W14-M1-02`)
- **Locations:** `v2/crates/sim-api/src/{breakdown_wire.rs (new), lib.rs, view.rs:482, view_character.rs:20, view_craft_abode.rs:476, view_fight.rs:192, view_world.rs:277}`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 added `Breakdown::sanitized_for_wire(&self)` in `sim-core/src/breakdown.rs:258` with a unit test, but never wired it at the `sim-api` serialization boundary or in any `sim-session` view builder (0 production callers across `v2/`). Any `NaN`/`±Inf` inside `Breakdown.total` or `BreakdownStep.value` still serializes as JSON `null`, breaking `Breakdown.ts` (`total: number`) and failing Rust JSON deserialization.
  2. **Sibling sweep:** Exhaustive scan of all `sim-api` DTOs confirmed exactly 5 `Breakdown` fields across the entire wire schema: `TooltipView.breakdown` (`Option<Breakdown>`), `StatSheetRowDto.breakdown` (`Breakdown`), `EconomyDetailView.conservation` (`Breakdown`), `FightPlaybackView.autopsy` (`Vec<Breakdown>`), `ProvinceDetailView.breakdowns` (`Vec<Breakdown>`).
  3. **Structural fix design:** Create `v2/crates/sim-api/src/breakdown_wire.rs` exposing `serialize_breakdown`, `serialize_opt_breakdown`, and `serialize_vec_breakdown` delegating to `Breakdown::sanitized_for_wire()`, and annotate all 5 `sim-api` fields with `#[serde(serialize_with = "...")]`. Internal `Breakdown` NaN oracle semantics remain untouched; wire JSON can never emit `null` regardless of view builder. Add round-trip test with `NaN`/`±Inf`/`-0.0` in `view_w14_tests.rs`.

#### `RC1A-P2-02` — P2 `[REGRESSION]` — `sim-api` unit tests mutate `packages/bridge-types/src/generated/*.ts` and strip all 151 `.js` import extensions (`R7_H01-P2-02`)
- **Locations:** `v2/crates/sim-api/src/lib.rs:254-257`, `v2/crates/sim-api/src/view_tests.rs:567`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `v2/.cargo/config.toml:13` points `TS_RS_EXPORT_DIR` at `packages/bridge-types/src/generated`. Running `cargo test -p sim-api` executes `export_bindings_all` (`lib.rs:255`) AND Wave 13 added a second `crate::export_all_bindings()` call inside `pending_modal_serializes_way_glimpse_and_tribulation_reward` (`view_tests.rs:567`), overwriting all 138 generated `.ts` files with raw extensionless `ts-rs` output and stripping the `.js` specifiers required by `NodeNext` (`apps/desktop/tsconfig.json:4-5`).
  2. **Sibling sweep:** Searched `v2/crates/sim-{core,api}` for `export_all_bindings` and `export_all`: only `lib.rs:255` and `view_tests.rs:567` perform disk writes during unit tests (`export_ts_string::<T>()` is pure in-memory).
  3. **Structural fix design:** Mark `export_bindings_all` `#[ignore = "writes TS bindings to disk; run via explicit bridge-types export script + fix_generated_extensions.mjs"]` (or gate disk writes behind an explicit env var while testing `export_all_bindings_to(temp_dir)` in normal unit tests!), and remove `crate::export_all_bindings()` from `view_tests.rs:567` (it already tests `export_ts_string::<PendingModalPayload>()`). Keep `packages/bridge-types/src/generated` + `dist/` cleanly synced via `fix_generated_extensions.mjs` + build. *(Do NOT delete `sim-api/bindings` unless verified unused by `v2_check.py`; if kept, sync it or verify `v2_check.py` first.)*

#### `RC1A-P2-03` — P2 `[REGRESSION]` — `parse_dao_nodes_pack` silently drops malformed/overflowing `facet`/`mod_row`/empty `kind`, and `ingest_dao` coerces invalid `start_id` (`R7_N02-03`, merged `R7_H02-03`)
- **Locations:** `v2/crates/sim-data/src/ingest_dao_pack.rs:134-139`, `v2/crates/sim-data/src/ingest_dao.rs:192`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 extracted `ingest_dao_pack.rs` and hardened coordinate/edge/mod parsing to fail closed, but left `facet` and `mod_row` using `.and_then(|s| s.parse::<u8/u16>().ok())`, conflating intentionally blank CSV cells (`""`) with corrupted/overflowing tokens (`"abc"`, `"-1"`, `"256"`, `"65536"`), silently stripping facet/modifier bindings and bypassing `ingest_dao.rs:215-235` bounds checks. Similarly, `ingest_dao.rs:192` uses `opt_u32(w, "start_id")`, silently coercing `"-1"`/`"bad"` to `0`, and `kind` accepts `""`.
  2. **Sibling sweep:** Checked `parse_dao_edges_pack`, `parse_dao_mods_pack`, and `parse_dao_facets` in `ingest_dao_pack.rs`: `edges_pack` and `mods_pack` already fail closed on every numeric token; only `parse_dao_nodes_pack` (`kind`, `facet`, `mod_row`) and `ingest_dao.rs:192` (`start_id`) remained lossy.
  3. **Structural fix design:** Parse optional CSV integer tokens via a shared `parse_opt_int<T: FromStr>(tok: Option<&str>, field: &str, ...)` helper returning `Ok(None)` strictly on `None | Some("")` and `Err(SimError::Invariant)` on any parse failure; require non-empty valid `kind` (`"S"|"R"|"s"|"N"|"K"`); parse `start_id` via `req_u32` (all 301 live Ways define it).

#### `RC1A-P2-04` — P2 `[REGRESSION]` — `cast_ratings` and `social`/`ages` validators bypassed by silent `opt_*` coercion (`R7_N02-04`, merged `R7_H02-02`, `R7_H02-05`)
- **Locations:** `v2/crates/sim-data/src/ingest_meta.rs:339-366`, `v2/crates/sim-data/src/ingest_social.rs:296-388`, `v2/crates/sim-data/src/load_checks.rs:220-235, 298-368`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 added post-ingest validators (`check_cast_ratings_digest`, `check_social_and_ages_configs`), but ran them *after* lossy `opt_f64`/`opt_u32`/`opt_dataval_map`/`opt_dataval_vec` parsers had already collapsed malformed types (`"realm": -1/"bad"`, `"base": "bad"`, `"entries": []`, `"config": []`, `"ambitions": {}`) into default `0`/`0.0`/empty containers — making the validators pass vacuously. Additionally `load_checks.rs:298` accepted `list.len() >= 3`, skipped `tier_cadence` range checks when `tier_cadence_bounds` omitted a tier, and skipped `0..=4` + type checks on `ambitions[*].{realm_min,realm_max}`.
  2. **Sibling sweep:** Audited all parsers feeding `load_checks.rs`: `cast_ratings`, `npc_agency`, `npc_emergent_arcs`, and `dynamic_ages` were the 4 stems using lossy `opt_*` coercion before semantic validation.
  3. **Structural fix design:** Change `parse_cast_ratings` to return `SimResult<CastRatingsDef>`, using `req_object` for `entries` and strict finite `f64` (`base`) + exact integer `u32` (`fights`, `realm <= 4`) + non-empty `sig` per entry. Validate container shapes (`req_object` / `req_array`) in `parse_npc_agency`, `parse_npc_emergent_arcs`, `parse_dynamic_ages` (returning `SimResult`). In `check_social_and_ages_configs`: enforce `list.len() == 2`, validate every `tier_cadence[tier]` against `[1.0, 12.0]` even when absent from `tier_cadence_bounds`, and validate present `realm_min`/`realm_max` via `check_range(..., 0.0, 4.0)`.

#### `RC1A-P2-05` — P2 `[PRE-EXISTING]` — 22 required gameplay stems silently yield empty tables on missing/mistyped primary collections (`R7_N02-05`)
- **Locations:** `v2/crates/sim-data/src/{ingest_combat.rs:123,143,177; registry_ingest.rs:129,153,295; ingest_world.rs:176,225,274,299,317,348,402,434,448,471,484,496,599; ingest_domain.rs:31,167,195,231,266,302; ingest_items.rs:134,186,221,247,297; ingest_meta.rs:46,370,409,528; ingest_social.rs:307; ingest_story.rs:372}`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Earlier ingest modules used defensive `if let Some(arr) = value.get("...").and_then(Value::as_array)` instead of `req_array` / `req_object` (unlike the 13 newer fail-closed stems). A corrupted override or mis-merged shard renaming/mistyping `arts`, `places`, `people`, `sects`, `recipes`, etc. silently loads 0 entries instead of failing `GameData::load`.
  2. **Sibling sweep:** Exhaustive scan of all 85 `REQUIRED_STEMS` identified all 22 remaining stems using `if let Some` on their primary collection.
  3. **Structural fix design:** Replace `if let Some(...)` with `req_array` / `req_object` across all 22 primary top-level collections (all 88 live JSONs verified to satisfy these keys 100%).

#### `RC1A-P2-06` — P2 `[PRE-EXISTING]` — `#[allow(dead_code)]` violates `0 #[allow]` hygiene gate & `GameDataSchemaStub::active_files` type drifts (`R7_N02-06`, merged `R7_H02-01`)
- **Locations:** `v2/crates/sim-data/src/registry.rs:304-311` (vs `registry.rs:84`).
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `GameDataSchemaStub` was written as a private `#[derive(schemars::JsonSchema)]` helper whose fields are never read, silenced with `#[allow(dead_code)]` (the lone `#[allow]` across all 49 audited `sim-data`/`save_sparse` files), and drifted to `active_files: Vec<ActiveFileSummary>` while `GameData::active_files` is `OrdMap<String, ActiveFileSummary>`.
  2. **Sibling sweep:** Verified 0 other `#[allow]` / `#[expect]` attributes exist across `sim-core`, `sim-api`, `sim-data`.
  3. **Structural fix design:** Remove `#[allow(dead_code)]` and either emit the schema via `schemars::json_schema!` / a `pub(crate)` schema struct whose `active_files` matches `OrdMap<String, ActiveFileSummary>` (or `BTreeMap<String, ActiveFileSummary>` if `OrdMap` lacks `JsonSchema`) and exercise its construction in a unit test.

#### `RC1A-P3-01` — P3 `[PRE-EXISTING]` — `Reply::SimFault` wire schema omits `poisoned` emitted by `napi-sim` (`R7_N01-4`, `IC-W14-M1-02`)
- **Locations:** `v2/crates/sim-api/src/view.rs:663-667`, `v2/packages/bridge-types/src/generated/Reply.ts`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `napi-sim/src/lib.rs:228` hand-formatted `{"kind":"sim_fault","poisoned":true,"reason":"..."}` and `apps/desktop/src/main/sim-persistence.js:201` checks `value.poisoned === true`, without adding `poisoned` to `sim-api`'s `Reply::SimFault`.
  2. **Sibling sweep:** Checked all other `Reply` variants (`Error`, `ActionAck`, etc.): only `SimFault` had an undocumented edge-emitted field.
  3. **Structural fix design:** Add `#[serde(default)] #[ts(optional = nullable)] poisoned: Option<bool>` to `Reply::SimFault` (keeping backwards compatibility with any `SimFault` frame omitting `poisoned`) and regenerate `Reply.ts` + `dist/`.

#### `RC1A-P3-02` — P3 `[PRE-EXISTING]` — `GodotPcg32::randf()` doc claims `[0.0, 1.0)`, but rounding can return `1.0_f32` (`R7_H01-P3-01`)
- **Locations:** `v2/crates/sim-core/src/rng.rs:162-174`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `RandomPCG::randf()` casts `sig | 0x8000_0001` (`u32`) to `f32`; for the 64 odd values `0xFFFF_FF81..=0xFFFF_FFFF` with `leading_zeros() == 0`, IEEE-754 rounds to `2^32`, yielding `ldexpf(2^32, -32) == 1.0_f32`.
  2. **Sibling sweep:** `randf_range` (`rng.rs:176`) already documents `[from, to]` inclusive.
  3. **Structural fix design:** Keep the formula **bit-identical** for Godot 4.7.1 parity; update the doc comment to `[0.0, 1.0]` inclusive and note callers must not assume `< 1.0` without clamping.

#### `RC1A-P3-03` — P3 `[PRE-EXISTING]` — `gmath::round`/`roundf` bypass `libm::round`, and `clamp_f64` inverts when `lo > hi` (`R7_H01-P3-02`)
- **Locations:** `v2/crates/sim-core/src/gmath.rs:125-135, 210-218`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `round`/`roundf` called `x.round()` (target CRT/LLVM intrinsic) instead of pure-Rust `libm::round(x)` used by every other wrapper in `gmath.rs`, risking native-vs-`wasm32` drift on edge inputs. `clamp_f64` checks `x < lo` then `x > hi` without normalizing `lo > hi`.
  2. **Sibling sweep:** Audited all functions in `gmath.rs`: `floor`, `ceil`, `trunc`, `sin`, `cos`, `sqrt`, `pow`, `exp`, `log`, `ldexpf` all use `libm::*`; only `round`/`roundf` bypassed `libm`.
  3. **Structural fix design:** Switch `round` and `roundf` to `libm::round(x)` (and `libm::roundf(x)` / `(libm::round(f64::from(x)))` matching exact f32/f64 half-away-from-zero semantics; verify existing `primitives_oracle.rs` passes 100%). Normalize `let (lo, hi) = if lo <= hi { (lo, hi) } else { (hi, lo) };` (or document exact Godot `clampf` behavior matching `clamp_f64` callers).

#### `RC1A-P3-04` — P3 `[PRE-EXISTING]` — Contradictory `season` doc comments across `sim-api` DTOs (`R7_H01-P3-03`)
- **Locations:** `v2/crates/sim-api/src/view.rs:243-244`, `v2/crates/sim-api/src/view_lifecycle.rs:62-63`, `v2/crates/sim-api/src/audio_cue.rs:17-19`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** One `host.season` register feeds all three DTOs, but each doc comment independently claimed a different convention (`0..=3 in imported saves, 1+ in fresh hosts` vs `0..=3` vs `1-indexed`).
  2. **Sibling sweep:** Checked `HudSummary`, `MapSnapshotView`, `ObserverDashboardView`, `SeasonReport`, `SaveSlotDto`: all simply say `"Current/Saved season index."`
  3. **Structural fix design:** Align doc comments across `WorldSummaryView.season`, `TitleStateView.current_season`, and `AudioCue::SeasonAdvance.season` to the single actual wire convention (`0..=3` seasonal index in imported/generated worlds, `u32` counter on fresh uninitialized skeleton hosts) and regenerate TS bindings.

#### `RC1A-P3-05` — P3 `[PRE-EXISTING]` — `SettingsView::apply_patch` trims `locale` but not `fighter_style` (`R7_H01-P3-04`)
- **Locations:** `v2/crates/sim-api/src/settings.rs:213-217`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `locale` normalized via `.trim()` (`settings.rs:149`), while `fighter_style` matched raw `style.as_str()`, silently dropping `" chibi "`.
  2. **Sibling sweep:** Checked `tooltip_lock` entries (`settings.rs:198-206`): also trim `m.trim()` for full consistency across all string settings fields.
  3. **Structural fix design:** Apply `.trim()` to `fighter_style` (and `tooltip_lock` tokens) before allowlist matching.

#### `RC1A-P3-06` — P3 `[REGRESSION]` — `AssetSource::exists_in_override` default contradicts contract & `MemoryAssetSource::resolve_stem_kind` misses cross-case dual-existence (`R7_N02-07`)
- **Locations:** `v2/crates/sim-data/src/loader.rs:29-47, 329-357`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Default `AssetSource::exists_in_override` delegated to `self.exists(logical_path)` instead of `self.is_override_path(logical_path)`, returning `true` for base files on custom single-layer impls. `MemoryAssetSource::resolve_stem_kind` used exact case-sensitive `map.contains_key` unlike `discover_active_stems` (`shard.rs:95-130`), missing `"Foo.json"` + `"foo/_shard_manifest.json"` case collisions.
  2. **Sibling sweep:** Checked `try_exists_in_override`: delegates to `exists_in_override` -> fixed together.
  3. **Structural fix design:** Default `exists_in_override` to `self.is_override_path(logical_path)` and `try_exists_in_override` to `self.try_is_override_path(logical_path)`; make `MemoryAssetSource::resolve_stem_kind` check case-insensitively per layer (after `validate_stem`).

#### `RC1A-P3-07` — P3 `[PRE-EXISTING]` — `ingest_dao` silently defaults omitted `node_count`/`edge_count` to `0` (`R7_H02-04`)
- **Locations:** `v2/crates/sim-data/src/ingest_dao.rs:239-265`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 added `req_u32` validation only inside `if w.get("node_count").is_some()`, leaving the `else` branch defaulting to `0` even when `nodes`/`edges` are non-empty.
  2. **Sibling sweep:** Checked `edge_count` right below (lines 253-265): identical pattern.
  3. **Structural fix design:** Default omitted `node_count` / `edge_count` to `u32::try_from(nodes.len())` / `u32::try_from(edges.len())` (or require them via `req_u32` if all test fixtures supply them; defaulting to parsed length guarantees `node_count == nodes.len()` invariant without breaking minimal unit fixtures).

#### `RC1A-P3-08` — P3 `[PRE-EXISTING]` — Non-canonical 1-byte empty `tree_nodes` blobs (`[0]`/`[1]`) accepted by `records_entities.rs` (`R7_H02-07`, `IC-W14-M1-INT-01`)
- **Locations:** `v2/crates/sim-data/src/records_entities.rs:458, 468`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `0.is_multiple_of(2)` and `0.is_multiple_of(4)` are both `true`, so 1-byte tag-only blobs `[0]` and `[1]` (which neither serializer ever emits) decode as `Ok(Vec::new())`.
  2. **Sibling sweep:** Paired identically with `v2/crates/sim-session/src/save_sparse_people_nested.rs:37,43` (fixed in `1B` `RC1B-P2-05` per `IC-W14-M1-INT-01`).
  3. **Structural fix design:** Require `!rest.is_empty()` for tags `0` and `1` in `tree_nodes_wire::deserialize`.

#### `RC1A-P3-09` — P3 `[PRE-EXISTING]` — `DaoWayGraphNodeDto.kind` doc contradicts emitted full kind words (`R7_H13-14`, M3 `#192`)
- **Locations:** `v2/crates/sim-api/src/view_dao.rs:227`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Doc comment documented raw packed single-char codes (`"S"`, `"R"`, `"s"`, `"N"`, `"K"`) while `sim-session/src/views/dao.rs:424` emits normalized `kind_name` strings (`"start"`, `"road"`, `"small"`, `"notable"`, `"keystone"`).
  2. **Sibling sweep:** Checked `DaoDoTopologyView.node_kinds` (`view_dao.rs:186`): already correctly documents full kind names.
  3. **Structural fix design:** Update `view_dao.rs:227` doc comment to match `views/dao.rs:424` and regenerate `DaoWayGraphNodeDto.ts`.

#### `RC1A-P3-10` — P3 `[PRE-EXISTING]` — `CastLifeScenarioDef` omits `once_per_pair: bool` needed by `sim-story` (`R7_N09-P3-05`, `IC-W14-M2-07`)
- **Locations:** `v2/crates/sim-data/src/defs_story.rs:360-384`, `v2/crates/sim-data/src/ingest_story.rs:410-430`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `CastLifeScenarioDef` did not define `once_per_pair`, preventing `sim-story/src/cast_life/scenario_match.rs:552` from enforcing pair-dedup on scenarios that declare it.
  2. **Sibling sweep:** Checked all other `CastLifeScenarioDef` flags (`requires_sect_war`, `requires_market_shock`, `same_region`): all parsed via `opt_bool`.
  3. **Structural fix design:** Add `pub once_per_pair: bool` to `CastLifeScenarioDef` and populate via `opt_bool(s, "once_per_pair")` in `ingest_story.rs`.

*(Internal Sync Note — `IC-W14-M1-INT-02` in `1A`: In `v2/crates/sim-data/src/registry.rs`, right after loading all stems in `GameData::load`, reorder `data.npc_dialogue_lines.tone_by_trait` into exact `data.traits` (`personality` category) insertion order so downstream `2A` `RC2A-P1-06` receives canonical catalogue order instead of `serde_json::Map` alphabetical order.)*

---

### Sub-Lane `1B` — `sim-state` & `sim-session/src/{save_sparse*.rs,save_world.rs}` (`18` RCs: `0 P0, 4 P1, 7 P2, 7 P3`)

#### `RC1B-P1-01` — P1 `[PRE-EXISTING]` — Tag-2 `rmp-serde` decode accepts spoofed `tag == 3`, bypassing `check_hot_tables_finiteness` (`R7_N06-1`)
- **Locations:** `v2/crates/sim-session/src/save_world.rs:363-437`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 added `check_hot_tables_finiteness` gated on `if owned.tag == WORLD_SAVE_TAG`, assuming Tag-3 payloads came exclusively from `decode_world_sparse` (which validates finiteness via `Reader::f64`). However, the `else` (`rmp-serde`) branch at lines 405-419 never verified `decoded.tag == WORLD_SAVE_TAG`, and line 421 accepted both `2` and `3`. A Tag-2 MessagePack array/map carrying `tag = 3` enters `rmp-serde`, skips `check_hot_tables_finiteness`, and injects `NaN`/`Infinity` into `people`, `items`, `places`, `provinces`, `ratings`, and `RatingBatchState`.
  2. **Sibling sweep:** Checked `decode_world_sparse`: hardcodes `tag: WORLD_SAVE_TAG_SPARSE`, so Tag-3 branch cannot spoof Tag-2. The bug is strictly in `save_world.rs`'s `else` branch + tag-based dispatch.
  3. **Structural fix design:** Return `(owned, is_tag2)` from the decoder branch match; inside the `else` (`rmp-serde`) branch, enforce `if decoded.tag != WORLD_SAVE_TAG { return Err(SimError::SaveCorrupt { .. }); }`; gate `check_hot_tables_finiteness` on `is_tag2` (and pre-scan raw Tag-2 MessagePack bytes via `save_sparse::strict`, `RC1B-P2-05`).
- **Mandatory Regression Test (`v2/crates/sim-session/tests/wave14_save_codec_tests.rs`):**
  - `decode_world_ttd2_rejects_tag2_payload_spoofing_sparse_tag3_with_nan`: Construct a Tag-2 `rmp-serde` `WorldSave` archive with `tag = WORLD_SAVE_TAG_SPARSE (3)` and `person.age = f64::NAN` (and a second variant with finite fields); assert BOTH return `Err(SimError::SaveCorrupt { .. })`.

#### `RC1B-P1-02` — P1 `[REGRESSION]` — Possess -> die -> finalize strands fractional stones on dead NPC (`dead_non_player_lt_nz != 0`) (`R7_C03-P1-4`, `IC-W14-M1-04`)
- **Locations:** `v2/crates/sim-state/src/ledger/mod.rs:512` (extracted to `v2/crates/sim-state/src/ledger/migrate.rs`).
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `MoneyLedger::migrate_player` transfers an NPC's fractional purse (e.g., `123.4` — 4,817/5,001 living NPCs in `y200_prestate.json` hold fractional purses) verbatim into `self.player_balance`, while `checked_player_whole_stones` floors every player `transfer` and `burn`. On death/finalize, burning `Holder::Player` leaves `0.4` behind, and `switch_player(None)` deposits `0.4` into the dead NPC's slot — violating `dead_non_player_lt_nz == 0` and blocking `WorldDb::remove_person`.
  2. **Sibling sweep:** Checked v1 `session_succession.gd:1230-1240` (`possess_rounding`): v1 immediately routes the fractional remainder `< 1.0` to the local market pool (or burns it if no market pool exists) upon player takeover, guaranteeing `player_balance` stays whole-stone at all times.
  3. **Structural fix design:** Extract migration helpers into `v2/crates/sim-state/src/ledger/migrate.rs` and add `pub fn settle_player_fractional_remainder(&mut self, pool_key: Option<&MarketKey>, cause: &MoneyCause) -> SimResult<f64>`: computes `frac = self.player_balance - self.player_balance.floor()`; if `frac > 0.0`, deducts `frac` from `self.player_balance` and `self.player_net`, and either credits `Holder::Pool(mk)` (`moved[cause] += frac`) or burns it (`burned[cause] += frac`), preserving exact `ledger_gap() == 0.0` (verified by `checked_f64_*` math). Paired with `M3/5B` calling it in `handle_possess_npc` (`lifecycle.rs:404`) and `M3/5A` burning any post-detach dust (`turn_cult_death.rs:220`).
- **Mandatory Regression Test (`v2/crates/sim-state/tests/wave14_state_tests.rs`):**
  - `settle_player_fractional_remainder_keeps_player_whole_and_formula_h_zero`: Give NPC `p2` `123.4` LT; migrate player to `p2`; call `settle_player_fractional_remainder(Some(&MarketKey("s1")), &MoneyCause::Moved("possess_rounding"))`; assert `balance(&Holder::Player) == 123.0`, `pool["s1"]` increased by `0.4`, `|ledger_gap()| < 1e-9`; repeat with `pool_key = None` (burns `0.4`) and verify after burning whole player balance + `switch_player(None)` that `balance(&Holder::Npc(p2)) == 0.0` and `remove_person(p2)` succeeds.

#### `RC1B-P1-03` — P1 `[PRE-EXISTING]` — Imported v1 travelers drop `origin_id`/`dest_id`/`eta_seasons`, leaving 692 NPCs permanently in transit (`R7_C13-P1-3`, `IC-W14-M2-06`)
- **Locations:** `v2/crates/sim-state/src/import_json.rs`, `v2/crates/sim-state/src/import_tables.rs:131-180`, `v2/crates/sim-state/src/import_tables_v1_compat.rs` (new).
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Godot v3 saves store active NPC travel in `person.agent["travel"]` as `{"origin_id", "dest_id", "route_step_id", "eta_seasons", "total_seasons", ...}` (692 living travelers in `y200_prestate.json`), whereas v2's `sim-story/src/agency/travel.rs` and `sim-session/src/views/map_snapshot.rs` read `origin`, `dest`, and `arrive_season` (defaulting to `i64::MAX`). `import_people` never received `abs_season` and never normalized v1 travel keys.
  2. **Sibling sweep:** Inspected `y200_prestate.json` `agent["travel"]` records across all 692 travelers: every record carries `origin_id`, `dest_id`, `eta_seasons`, `route_step_id`, `total_seasons`.
  3. **Structural fix design:** Pass `abs_season = year * 4 + season` from `import_json.rs` into `import_people`, and call `normalize_v1_agent_travel(&mut obj, abs_season)` in `import_tables_v1_compat.rs`: non-destructively mirror `origin_id -> origin`, `dest_id -> dest`, and `eta_seasons -> arrive_season = abs_season + eta_seasons.max(0)` when the v2 keys are absent (preserving original v1 keys for lossless inspection).
- **Mandatory Regression Test (`v2/crates/sim-state/tests/wave14_state_tests.rs`):**
  - `import_godot_json_normalizes_v1_agent_travel_keys`: Import `y200_prestate.json` (or synthetic v1 JSON with `year=200, season=3`, `p1.agent.travel = {origin_id:"l11", dest_id:"l72", eta_seasons:1}`); assert `p1.agent["travel"]["origin"] == "l11"`, `["dest"] == "l72"`, and `["arrive_season"] == 200 * 4 + 3 + 1` (and for `y200_prestate.json`, all 692 travelers have valid `origin`, `dest`, and finite `arrive_season`).

#### `RC1B-P1-04` — P1 `[PRE-EXISTING]` — Imported v1 talismans store slug in `template`, leaving `template_id: None` across all 256 talismans (`R7_C13-P1-4`, `#192`/`#194`)
- **Locations:** `v2/crates/sim-state/src/import_tables.rs:243-275`, `v2/crates/sim-state/src/import_tables_v1_compat.rs` (new).
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `ItemRecord` stores `template: Option<Value>` and `template_id: Option<String>` as separate fields (`sim-data/src/records_entities_item_sect.rs:38-40`). Godot v3 saves store talisman (and pill/herb/scroll) slugs in `"template"` (256/256 talismans in `y200_prestate.json` have `template` and zero have `template_id`). `import_items` copied `template` without backfilling `template_id`, causing `fight_compile_talismans.rs`, `lifecycle.rs` (`pha_canh_count`), `turn_cult.rs`, and `refining_talisman_ops.rs` to treat all 256 imported talismans as non-existent.
  2. **Sibling sweep:** Checked all item kinds in `y200_prestate.json` carrying string `"template"`: talismans, herbs, pills, manuals, materials. Backfilling `rec.template_id` whenever `rec.template_id.is_none()` and `rec.template` is a non-empty `Value::String(s)` fixes talismans AND every sibling item kind consistently without clobbering `rec.template` or dict-valued `template` objects.
  3. **Structural fix design:** In `import_tables_v1_compat::normalize_imported_item(&mut rec)`, when `rec.template_id.is_none()`, if `let Some(s) = rec.template.as_ref().and_then(Value::as_str).map(str::trim).filter(|s| !s.is_empty())`, set `rec.template_id = Some(s.to_owned())`.
- **Mandatory Regression Test (`v2/crates/sim-state/tests/wave14_state_tests.rs`):**
  - `import_items_backfills_template_id_from_v1_string_template`: Import `y200_prestate.json` (and a unit JSON fixture containing `i64: {kind:"talisman", template:"than_hanh"}` and `i15825: {kind:"talisman", template:"pha_canh"}`); assert `rec.template_id.as_deref() == Some("than_hanh")` / `Some("pha_canh")` while `rec.template` is preserved, and assert 256/256 talismans in `y200_prestate.json` have `template_id.is_some()`.

#### `RC1B-P2-01` — P2 `[PRE-EXISTING]` — `encode_world_ttd2` omits `MoneyLedger::check_finite()` & `check_escrow_invariant()` (`R7_N06-2`, merged `R7_H06-10`)
- **Locations:** `v2/crates/sim-session/src/save_world.rs:73-122, 322-351`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `encode_world_ttd2` validates `check_rest_finiteness` and hot tables via `Writer::put_f64`, but `db.ledger` is serialized via `rmp_serde` inside `RestRef` with no `check_finite()` or `check_escrow_invariant()` call, emitting corrupted `.ttd2` archives that fail on subsequent load.
  2. **Sibling sweep:** Checked `decode_world_ttd2`: runs `audit_ledger_parity()` -> `check_escrow_invariant()` -> `check_finite()`. Encode and decode gates were asymmetric.
  3. **Structural fix design:** Call `input.db.ledger.check_escrow_invariant().map_err(|e| SimError::SaveCorrupt { reason: e.to_string() })?;` inside `check_rest_finiteness` / `encode_world_ttd2` (which invokes `check_finite()` too; do NOT reject `session.player_id` mismatch inside `encode_world_ttd2` so negative decode test `decode_world_ttd2_rejects_mismatched_session_player_id_and_non_finite_rest` keeps working).

#### `RC1B-P2-02` — P2 `[PRE-EXISTING]` — Empty `MarketKey("")` still accepted by `settle_npc_baskets_and_stones_batch` and `MoneyLedger::check_finite` (`R7_N06-3`)
- **Locations:** `v2/crates/sim-state/src/ledger/batch.rs:230-309`, `v2/crates/sim-state/src/ledger/mod.rs:570-578`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 added `check_holder_id` rejecting empty `MarketKey("")` in `transfer`/`mint`/`burn`/`hold_fee`/import, but left the NPC fast path in `settle_npc_baskets_and_stones_batch` writing directly into `pool_balances[MarketKey("")]` (stranding stones permanently) and omitted `k.0.is_empty()` in `MoneyLedger::check_finite()` (allowing crafted saves with `pool_balances: {"": 500}` to load).
  2. **Sibling sweep:** Checked `pool_balances`, `stash_balances`, `pool_reserve_floors` in `check_finite` and all batch functions in `batch.rs` (`pay_out_npcs`, `collect_in_npcs`, `burn_many_npcs` delegate through `check_holder_id` or `PersonId`).
  3. **Structural fix design:** Skip empty `pool_key.0.is_empty()` in `settle_npc_baskets_and_stones_batch` NPC fast path (matching player branch), and reject `k.0.is_empty()` in `MoneyLedger::check_finite()` across all three `MarketKey` maps.

#### `RC1B-P2-03` — P2 `[PRE-EXISTING]` — `2^53` whole-stone exactness ceiling bypassed on deserialized `EscrowHold` and cumulative `player_balance`/`player_net` (`R7_N06-4`)
- **Locations:** `v2/crates/sim-state/src/ledger/escrow.rs:90-101,158-165`, `v2/crates/sim-state/src/ledger/mod.rs:341-425`, `v2/crates/sim-state/src/ledger/checked_math.rs:5-10,58-89`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `checked_escrow_whole_stones` only ran on `hold_fee`/`seed_escrow_hold`, not on deserialized `EscrowHold` in `check_escrow_invariant`/`release_fee` (allowing `i64::MAX as f64` = `2^63` round-up). Similarly, `checked_player_whole_stones` checked only the per-call delta `<= 2^53`, not the resulting `player_balance` or `|player_net|`, letting cumulative adds past `2^53` round silently and break Formula H (`ledger_gap() != 0`).
  2. **Sibling sweep:** Audited all player balance mutators (`transfer`, `mint`, `burn`, `hold_fee`, `release_fee`, `migrate_player`).
  3. **Structural fix design:** Enforce `checked_escrow_whole_stones(hold.whole_stones, ...)?` inside `check_escrow_invariant` and `release_fee`; add `checked_player_post_balance(next_bal, next_net, label)` rejecting resulting `player_balance > MAX_EXACT_WHOLE_STONES_F64` or `player_net.abs() > MAX_EXACT_WHOLE_STONES_F64` (and exact delta round-trip check).

#### `RC1B-P2-04` — P2 `[PRE-EXISTING]` — `settle_npc_baskets_and_stones_batch` stale pool/counter checks on player interleave & duplicate `pool_keys` overflow, unclamped `res_floor`, `excess - spend` (`R7_N06-5`, merged `R7_H06-2`)
- **Locations:** `v2/crates/sim-state/src/ledger/batch.rs:170-318`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `pending_pool_credits` was indexed by `ms_idx` instead of canonical `MarketKey`, was not flushed before the active-player branch (unlike `pay_out_npcs`), and ignored `Err` on final flush (`if let Ok(...)`) after NPC purses were already debited — breaking Formula H on overflow. Additionally, `res_floor` was unclamped (`0.0 * inf = NaN`), NPC stone burn used `excess - spend` instead of `excess - paid`, and player errors were swallowed with `.unwrap_or(0.0)`.
  2. **Sibling sweep:** Checked `pay_out_npcs` (`batch.rs:60-71`), which properly flushes before delegating to the player.
  3. **Structural fix design:** Map each `ms_idx` to its deduplicated canonical `MarketKey` index (aggregating duplicate keys cleanly), flush `pending_pool_credits`/`fast_baskets`/`fast_stones` before executing the player branch, clamp `res_floor = raw_floor.max(0.0)`, guard `eff_s_spend > 0.0` before multiplying, compute `(excess - paid).max(0.0)`, and propagate or conservatively preflight flush checks so NPCs are never debited for an unflushable credit.

#### `RC1B-P2-05` — P2 `[PRE-EXISTING]` — Duplicate map keys overwritten & non-finite `Value` floats coerced to `null` across Tag-2, Tag-3 `RestOwned`, `visit_map`, `dirty`, and 1-byte `tree_nodes` (`R7_N06-6`, merged `R7_H06-1`, `R7_H02-06`, `IC-W14-M1-INT-01`)
- **Locations:** `v2/crates/sim-session/src/{save_sparse_strict.rs (new), save_sparse.rs:444-497, save_sparse_session.rs:384-441,502-503, save_sparse_people_nested.rs:37,43, save_world.rs:405-419}`, `v2/crates/sim-state/src/world_db/mod.rs:144-156`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Tag-3's custom binary `Reader` rejects duplicate keys and non-finite `Value` floats, whereas Tag-2 and Tag-3's `RestOwned` tail go through `rmp-serde` -> `serde_json::Value` (`ValueVisitor::visit_f64` silently turns `NaN`/`±Inf` into `Value::Null`, and `IndexMap`/`serde_json::Map` overwrite duplicate map keys). Hand-written `visit_map` impls in `deserialize_table` (`world_db/mod.rs`) and `SessionLightOwned` (`save_sparse_session.rs`) also overwrite duplicate fields, `SessionLightOwned::visit_map` accepts one-sided `rating_mirror_*`, `decode_world_sparse` allows duplicate `dirty` IDs, and `save_sparse_people_nested.rs` accepts 1-byte `[0]`/`[1]` `tree_nodes`.
  2. **Sibling sweep:** Audited every Tag-2/Tag-3 decode boundary across `save_world.rs`, `save_sparse*.rs`, and `world_db/mod.rs`.
  3. **Structural fix design:** Create `save_sparse_strict.rs` (`#[path = "save_sparse_strict.rs"] pub(crate) mod strict;` in `save_sparse.rs`) implementing a zero-allocation, depth-bounded (`MAX_MSGPACK_DEPTH`) MessagePack scanner that walks the raw bytes BEFORE `rmp-serde` runs on both Tag-2 (`save_world.rs`) and Tag-3 `RestOwned` (`save_sparse.rs`), failing with `SimError::SaveCorrupt` on ANY non-finite `f32`/`f64` marker (`0xca`/`0xcb`) OR ANY duplicate map key at any nesting depth! Add `if slot.is_some() { return Err(de::Error::duplicate_field(...)); }` in `deserialize_table::visit_map` and `SessionLightOwned::visit_map`, enforce `rating_mirror_pending.is_some() == rating_mirror_current.is_some()` in `SessionLightOwned::visit_map`, reject duplicate `PersonId`s in `decode_world_sparse` `dirty`, and require `!rest.is_empty()` for tags `0`/`1` in `save_sparse_people_nested.rs:37,43`.

#### `RC1B-P2-06` — P2 `[PRE-EXISTING]` — `import_auctions` silently drops malformed/negative `reserved_listing_fee`, empty `lot_id`, stale `escrow_held: true`, and NPC consignor escrow (`R7_N06-7`, merged `R7_H06-3`, `IC-W14-M2-07`)
- **Locations:** `v2/crates/sim-state/src/import_tables.rs:467-505`, `v2/crates/sim-state/src/import_tables_v1_compat.rs` (new).
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Unlike `currency()` (fail-closed on non-numeric values), `import_auctions` coerced corrupt/fractional/negative/`> 2^53` `reserved_listing_fee` to `0`, skipped positive fees with empty `lot_id`, skipped `escrow_held == true` without backing hold (causing later `release_fee` `NotFound` forfeiture), and seeded holds only for `consignor == Some(pid)` while `sim-world::auctions` holds escrow for NPC consignors too.
  2. **Sibling sweep:** Verified `y200_prestate.json` has `reserved_listing_fee == 0` on all 21 auctions (clean saves unaffected).
  3. **Structural fix design:** In `import_tables_v1_compat::seed_imported_auction_escrow`, fail closed with `SimError::SaveCorrupt` on any present `reserved_listing_fee` that is not a whole non-negative integer `<= 2^53`, on `reserved_fee > 0` with empty `lot_id`, or on `escrow_held == true` with `reserved_fee > 0` lacking a hold; seed `Holder::Player` for player consignor and `Holder::Npc(cid)` for non-player consignors with `reserved_fee > 0`.

#### `RC1B-P2-07` — P2 `[PRE-EXISTING]` — Imported auction lots repeat `lot_1`/`lot_2` across all 21/21 auctions in `y200_prestate.json` (`R7_C13-P2-10`, `#192`/`#194`)
- **Locations:** `v2/crates/sim-state/src/import_tables.rs:455-512`, `v2/crates/sim-state/src/import_tables_v1_compat.rs` (new).
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Godot v3 exports repeated `lot_1` (19/21 auctions) or `lot_2` (2/21 auctions) across every lot inside an auction, breaking both unique `FeeLotKey("{auction_id}:{lot_id}")` escrow keys and `AuctionLiveStage.tsx` UI spotlight/bid keying.
  2. **Sibling sweep:** Confirmed all 21/21 auctions in `y200_prestate.json` have duplicate `lot_id`s; v2-native auctions generate monotonically unique `lot_1`, `lot_2`, ...
  3. **Structural fix design:** In `import_tables_v1_compat::dedup_imported_auction_lot_ids`, scan `rec.lots` BEFORE escrow seeding (`RC1B-P2-06`): track seen `lot_id`s per auction and deterministically rename collisions (e.g., `format!("{base}__{n}")` using the first unused suffix `2, 3, ...`) so every lot in an auction has a unique `lot_id`.

#### `RC1B-P3-01` — P3 `[PRE-EXISTING]` — `migrate_player` / `absorb_player_aliases` use unchecked `f64` math & silently no-op on `id > MAX_TABLE_ID` (`R7_N06-8`, merged `R7_H06-5`)
- **Locations:** `v2/crates/sim-state/src/ledger/{mod.rs:274-284,475-517, migrate.rs (new)}`, `v2/crates/sim-state/src/world_db/setters.rs:81-132`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Every other ledger mutator uses `checked_math`, whereas `migrate_player` and `absorb_player_aliases` used raw `+=`/`-=` and returned `()` silently on out-of-range IDs.
  2. **Sibling sweep:** Checked `WorldDb::try_switch_player` (`setters.rs:81-132`): calls infallible `migrate_player` after clearing `is_player` flags.
  3. **Structural fix design:** Implement fallible `pub fn try_migrate_player(&mut self, from: Option<PersonId>, to: Option<PersonId>) -> SimResult<()>` in `ledger/migrate.rs` preflighting all `MAX_TABLE_ID`, finiteness, and `checked_f64_add`/`sub` checks atomically before mutating; wire `WorldDb::try_switch_player` to call `try_migrate_player` BEFORE mutating `is_player` flags; keep `migrate_player` delegating cleanly for legacy callers.

#### `RC1B-P3-02` — P3 `[PRE-EXISTING]` — `WorldDb::verify_non_table_map_ids` omits embedded `fields["id"]` and `WorldNamedRecords` `"id"` parity (`R7_N06-9`)
- **Locations:** `v2/crates/sim-state/src/world_db/audit.rs:30-57`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** JSON import enforced `check_optional_id_str` on embedded `"id"` inside `markets`, `event_meta`, `quests`, `quest_meta`, and `db.world` (`w_clock`..`extras`), while `verify_non_table_map_ids` on `TTD2` decode checked only outer `rec.id`.
  2. **Sibling sweep:** Checked all non-table maps in `WorldDb`: `markets`, `event_store.meta`, `quests`, `quest_meta`, and `db.world` (`13` named + `extras`).
  3. **Structural fix design:** Extend `verify_non_table_map_ids` to reject any present embedded `"id"` inside those maps that is non-string or differs from its map key.

#### `RC1B-P3-03` — P3 `[PRE-EXISTING]` — `checked_f64_add` / `checked_f64_sub` overflow guard asymmetric at `f64::MAX` (`R7_H06-4`)
- **Locations:** `v2/crates/sim-state/src/ledger/checked_math.rs:23-41`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `f64::MAX - lhs < rhs` evaluates `f64::MAX - 1.0 == f64::MAX` when `lhs = 1.0, rhs = f64::MAX`, returning `Ok(f64::MAX)` instead of `Err`, whereas `(f64::MAX, 1.0)` returns `Err`.
  2. **Sibling sweep:** `checked_f64_sub` delegates to `checked_f64_add(lhs, -rhs, label)`, inheriting the asymmetry.
  3. **Structural fix design:** Order operands symmetrically (`let (hi, lo) = if lhs.abs() >= rhs.abs() { (lhs, rhs) } else { (rhs, lhs) };`) before testing `f64::MAX - hi < lo` / `-f64::MAX - hi > lo`.

#### `RC1B-P3-04` — P3 `[PRE-EXISTING]` — `MoneyLedger::check_finite` allows `-1e-6` tolerance on non-balance counters & `pool_reserve_floors` (`R7_H06-6`)
- **Locations:** `v2/crates/sim-state/src/ledger/mod.rs:570-596`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `check_finite` reused the `-NEGATIVE_BALANCE_TOLERANCE` (`-1e-6`) helper for monotonic counters (`minted`, `burned`, `moved`, `stipends_by_sect`), `season_start_m`, and `pool_reserve_floors`, unlike `check_escrow_invariant` (strict `>= 0.0`).
  2. **Sibling sweep:** Mutable purses (`npc_balances`, `player_balance`, `pool_balances`, `stash_balances`) legitimately retain `-1e-6` subtraction-dust tolerance; the 6 monotonic/config fields never subtract.
  3. **Structural fix design:** Add a strict `non_negative(label, key, v)` (`v.is_finite() && v >= 0.0`) check for `pool_reserve_floors`, `season_start_m`, `minted`, `burned`, `moved`, and `stipends_by_sect`.

#### `RC1B-P3-05` — P3 `[PRE-EXISTING]` — Cumulative `escrow_deposited`/`escrow_released` can drift past `2^53` (`R7_H06-7`)
- **Locations:** `v2/crates/sim-state/src/ledger/escrow.rs:35,68,99-107,174-177`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Individual holds are capped at `2^53`, but cumulative `escrow_deposited`/`escrow_released` (`f64`, persisted in Tag-2/Tag-3 `MoneyLedger`) had no `2^53` guard; past `2^53`, whole-stone increments round away and break `check_escrow_invariant()`.
  2. **Sibling sweep:** Checked `escrow_deposited` and `escrow_released` in `hold_fee`, `seed_escrow_hold`, `release_fee`, `check_escrow_invariant`.
  3. **Structural fix design:** Without breaking `MoneyLedger` `f64` wire compatibility, reject any hold/release whose resulting `escrow_deposited` or `escrow_released` exceeds `MAX_EXACT_WHOLE_STONES_F64` (`(1_i64 << 53) as f64`), and verify `<= MAX_EXACT_WHOLE_STONES_F64` in `check_escrow_invariant`.

#### `RC1B-P3-06` — P3 `[PRE-EXISTING]` — `hydrate_event_tp_keys`/`hydrate_event_rf_keys` leave `_tp_d`/`_rf_d` unremoved if paired with `_tp_i`/`_rf_i` (`R7_H06-8`)
- **Locations:** `v2/crates/sim-state/src/hydrate_godot/mod.rs:322-334, 377-389`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `if let Some(v) = ed_data.remove("_tp_i") ... else if let Some(v) = ed_data.remove("_tp_d")` never checked for the mutually exclusive companion key, leaving `_tp_d`/`_rf_d` silently embedded in `event.data`.
  2. **Sibling sweep:** Checked `hydrate_event_tp_keys` and `hydrate_event_rf_keys` — identical pair.
  3. **Structural fix design:** Return `Err(SimError::SaveCorrupt)` if both `_tp_i` and `_tp_d` (or both `_rf_i` and `_rf_d`) are present simultaneously.

#### `RC1B-P3-07` — P3 `[PRE-EXISTING]` — `pay_out_npcs`, `collect_in_npcs`, `burn_many_npcs` commit partial mutations before returning `Err` (`R7_H06-9`)
- **Locations:** `v2/crates/sim-state/src/ledger/batch.rs:90-106, 340-353, 370-382`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Single-op `transfer`/`mint`/`burn` validate all arithmetic before mutating, whereas the three batch helpers mutate each NPC slot inline before hitting an error on a later entry.
  2. **Sibling sweep:** Checked all 4 batch helpers in `batch.rs` (`settle_npc_baskets_and_stones_batch` covered in `RC1B-P2-04`).
  3. **Structural fix design:** Add a lightweight preflight validation pass over the input slice (checking holder bounds, finiteness, `2^53` player ceiling, and cumulative `checked_f64_add` bounds) before mutating any slot so all three helpers are strictly atomic on `Err`.

---

### Sub-Lane `2A` — `sim-rules` (`33` RCs: `0 P0, 7 P1, 13 P2, 13 P3`)

#### `RC2A-P1-01` — P1 `[PRE-EXISTING]` — `cultivation::rules::cultivation_rate` calls `speed_factor` instead of `speed_factor_with_gd` (`R7_N03-01`, merged `R7_H03-01`)
- **Locations:** `v2/crates/sim-rules/src/cultivation/rules.rs:88`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 added `cong_phap::speed_factor_with_gd` for unhydrated `PersonTechRecord { def: None, .. }` entries, but left `cultivation_rate` (which already takes `gd: &GameData`) calling legacy `speed_factor`. Inside `speed_factor_inner(..., None)`, `technique_entry` fabricates a dummy Tier-0 1-layer elementless manual (`names: []`), causing up to **5.04x speed loss** on Tier-3 `thien_kim` at Core Formation and **6.67x inflation** on unusable manuals (`dia_kim` on a Fire root).
  2. **Sibling sweep:** Exhaustive sweep of all non-`_with_gd` `cong_phap` calls across `sim-rules/src/**` identified ALL 3 missed callers: `cultivation/rules.rs:88` (`RC2A-P1-01`), `character/rules.rs:214` (`RC2A-P1-02`), and `cultivation/cong_phap_progress.rs:308` (`RC2A-P2-01`) — plus `season_tick` (`RC2A-P3-03`).
  3. **Structural fix design:** Replace `cong_phap::speed_factor(person, &lc, no_cp, cp_cfg)` with `cong_phap::speed_factor_with_gd(person, &lc, no_cp, cp_cfg, gd)` at `cultivation/rules.rs:88`.
- **Mandatory Regression Test (`v2/crates/sim-rules/tests/rules_wave14_tests.rs`):**
  - `cultivation_rate_resolves_unhydrated_techniques_via_gd`: Load live `GameData`; construct (a) Core Formation (`realm_index=2`), `kim=80`, `main_tech="thien_kim"`, `techniques["thien_kim"] = { def: None, layer: Some(9) }` -> assert `cultivation_rate` multiplier matches `speed_factor_with_gd` (`~2.017391`, NOT `0.40`, label `"Canh Kim Thiên Kinh (layer 9/15)"`); (b) Foundation (`realm_index=1`), `hoa=80`, unhydrated `dia_kim` (`names: ["kim"]`) -> assert crude fallback (`0.24`, label `"No main method (crude)"`, NOT `1.60`).

#### `RC2A-P1-02` — P1 `[REGRESSION]` — `character::rules::linh_luc` calls `tech_power` instead of `tech_power_with_gd` (`R7_N03-02`, also in `R7_H03-01`)
- **Locations:** `v2/crates/sim-rules/src/character/rules.rs:214`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `character::rules::linh_luc` was introduced post-HEAD accepting `gd: &GameData`, yet called `cong_phap::tech_power` instead of `tech_power_with_gd` (which `sim-session/src/views/fight_compile.rs:228` uses). Unhydrated Tier-3 `thien_kim` at layer 12 yields `1.0` instead of `2.011429` (**2.01x lower max `Linh lực`** vs combat compile and v1 oracle), and unusable manuals inflate `2.0x`.
  2. **Sibling sweep:** Covered by the `sim-rules/src` sweep in `RC2A-P1-01`; `character/rules.rs` has no other `cong_phap` calls.
  3. **Structural fix design:** Call `crate::cultivation::cong_phap::tech_power_with_gd(person, &lc, &cp_cfg, ngo, gd)` at `character/rules.rs:214`.
- **Mandatory Regression Test (`v2/crates/sim-rules/tests/rules_wave14_tests.rs`):**
  - `linh_luc_resolves_unhydrated_techniques_via_gd`: Load live `GameData`; verify unhydrated `thien_kim` at layer 12 (`ngo_tinh=45`) applies `tech_power ≈ 2.011429` (matching `tech_power_with_gd`), and unhydrated unusable `dia_kim` on `hoa=80` applies `no_tech_power = 0.50` (NOT `1.0`).

#### `RC2A-P1-03` — P1 `[REGRESSION]` — `refinery::plan_refine` (`OP_TEMPER_B`) passes sentinel `avg_rarity = 0.0` directly into `grade_cap` (`R7_N04-01`, merged `R7_H04-P1-01`)
- **Locations:** `v2/crates/sim-rules/src/crafting/refinery.rs:416-432`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 changed `RefineRequest::default().avg_rarity` from `1.0` to `0.0` with doc contract `"0.0 = the tier's minimum rarity"`. `custom_fuel` (`refinery_fuel.rs:365-369`) normalized `0.0 -> min_rarity(gd, req.tier)`, but `plan_refine` passed raw `req.avg_rarity` into `grade_cap`, subtracting `-min_rarity` and collapsing `grade_cap` by `-2..-5` across Tiers `1..4` (falsely refusing even Grade `0 -> 1` tempering with `"grade_cap_reached"`).
  2. **Sibling sweep:** Checked all readers of `req.avg_rarity` in `crafting/refinery*.rs`: `refinery_fuel.rs:365` normalizes it; `refinery.rs:420` (`plan_refine`) was the sole unnormalized call site.
  3. **Structural fix design:** Extract `pub(crate) fn effective_avg_rarity(gd: &GameData, req: &RefineRequest) -> f64` (`if req.avg_rarity > 0.0 { req.avg_rarity } else { min_rarity(gd, req.tier) }`) and call it in BOTH `plan_refine` (`refinery.rs:420`) and `custom_fuel` (`refinery_fuel.rs:365`).
- **Mandatory Regression Test (`v2/crates/sim-rules/tests/rules_wave14_tests.rs`):**
  - `plan_refine_temper_b_resolves_zero_avg_rarity_sentinel_to_tier_min_rarity`: With live `GameData`, call `plan_refine` for `OP_TEMPER_B` at Tier `2` (`min_rarity=3.0`), `skill_level=4`, `grade=0`, `avg_rarity=0.0` (default), `purse_lt=100_000`; assert `plan.ok == true` (cap = `3`, NOT refused with `"grade_cap_reached"`) and matches explicit `avg_rarity=3.0`.

#### `RC2A-P1-04` — P1 `[REGRESSION]` — Phù Bảo `map_engine_element` maps `"ice"` to `"thuy"` instead of `"bang"` and ignores `art.tags` (`R7_N04-02`, merged `R7_H04-P1-02`, `IC-W14-M1-05`)
- **Locations:** `v2/crates/sim-rules/src/crafting/talismans.rs:268-294` (extracted to `talismans_sealable.rs`).
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 hand-wrote `map_engine_element` grouping `"ice" | "water" | "thuy" => "thuy"` (contradicting `talismans.gd:54` `"ice": "bang"` and `combat_engine.json` `scope_element.bang == "ice"`, corrupting all 37 Ice arts / 22 sealable Ice arts) and inspected only `&art.element`, ignoring `art.tags` (causing all 12 tag-only-element arts including every Light `"quang"` sealable art to seal elementless `""`).
  2. **Sibling sweep:** Checked all element mappings in `sim-rules/src/crafting/`: only `talismans.rs` mapped English combat-engine elements to HV slugs.
  3. **Structural fix design:** In `talismans_sealable.rs`, map `"water" | "thuy" => "thuy"` and `"ice" | "bang" => "bang"`, and export `pub fn resolve_art_sealed_element(art: &CombatArtDef) -> String` iterating `art.tags.iter().map(String::as_str).chain(std::iter::once(art.element.as_str()))` returning the first non-empty mapped HV element (matching `talismans.gd:1994-2009`).
- **Mandatory Regression Test (`v2/crates/sim-rules/tests/rules_wave14_tests.rs`):**
  - `phu_bao_element_maps_ice_to_bang_and_reads_art_tags_for_quang`: With live `GameData`, call `plan_draw` (`is_phu_bao: true`, `known_pattern: Some(true)`) on Ice art `black-frost-seal` -> assert `output.element == "bang"`; call on Light tag-only art `dawn-ray-palm` (or `crescent-corona-arc`) -> assert `output.element == "quang"`; call on Water art -> assert `"thuy"`.

#### `RC2A-P1-05` — P1 `[REGRESSION]` — Phù Bảo `plan_draw` bypasses `pattern_required` gate and omits `is_sealable_art` direct-hit whitelist (`R7_N04-03`, merged `R7_H04-P2-01`, `IC-W14-M1-05`)
- **Locations:** `v2/crates/sim-rules/src/crafting/{talismans_sealable.rs (new), talismans.rs:286-315,481-490, mod.rs}`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 added `known_pattern: Option<bool>` and `gd.combat_arts` lookup to `template_facts`, but hardcoded `requires_pattern: false` for `is_phu_bao: true` (contradicting `talismans.gd:2092-2095`) and checked only key existence instead of porting `is_sealable_art` (`talismans.gd:1906-1990`), approving 338/668 forbidden live arts (wards, heals, escapes, soul/body-cost/suite/self-sacrifice/restricted-source arts).
  2. **Sibling sweep:** `sim-session/src/actions/refining_sealing.rs` (`R7_C02-P1-05`, `R7_C11-P1-03`) also lacked an art whitelist because `sim-rules` did not export one. Exporting `is_sealable_art` from `sim-rules` gives both crates one SSOT.
  3. **Structural fix design:** Create `v2/crates/sim-rules/src/crafting/talismans_sealable.rs` porting the complete v1 `talismans.gd:1906-1990` `pub fn is_sealable_art(art: &CombatArtDef) -> Result<(), (&'static str, String)>` (excluded sources `basic`/`talisman`/`artifact`/`common_arts`/`item`, soul, body_cost/hp_cost, escape, heal, ward, basic/talisman/artifact/formation/companion tags, non-qi `pool`, suite/movements/group_dependent, self_sacrifice effects/actions, standing_status, `c_art <= 0`). In `talismans.rs`: set `requires_pattern: true` when `is_phu_bao`, and validate `is_sealable_art(art)` inside `plan_draw` (returning `CraftPlan::refused(code, reason, ...)`). Re-export `is_sealable_art` in `crafting/mod.rs`.
- **Mandatory Regression Test (`v2/crates/sim-rules/tests/rules_wave14_tests.rs`):**
  - `phu_bao_enforces_pattern_required_and_is_sealable_art_whitelist`: With live `GameData` (668 arts): (a) assert `plan_draw` with `is_phu_bao: true, known_pattern: Some(false)` returns `ok == false, refusal_code == "pattern_required"`; (b) assert `is_sealable_art` rejects `ambush-talisman`, `apricot-second-spring`, soul/ward/heal/escape/body-cost/suite arts and accepts direct-hit arts like `black-frost-seal`; (c) assert live sealable count across `gd.combat_arts` matches v1 `330 / 668` (338 rejected).

#### `RC2A-P1-06` — P1 `[REGRESSION]` — `resolve_dialogue_tone` uses alphabetical `serde_json::Map` order instead of `traits.json["personality"]` catalogue order (`R7_N04-04`, `IC-W14-M1-INT-02`)
- **Locations:** `v2/crates/sim-rules/src/text/{bilingual.rs:88-99, bilingual_overlay.rs:84-120}` (paired with `1A` `sim-data/src/registry.rs` post-ingest reorder).
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 rewrote `resolve_dialogue_tone` to iterate `dl.tone_by_trait.iter()` assuming `OrdMap` preserved JSON insertion order. While `OrdMap` IS `IndexMap`, `v2/Cargo.toml:25` does **NOT** enable `serde_json`'s `preserve_order` feature, so `parse_json_strict` -> `serde_json::Value::Object` (`BTreeMap`) sorts all keys of `tone_by_trait` alphabetically (`ambitious, arbitrary, arrogant, brave, ...`) BEFORE `OrdMap` ever receives them! Against live `world_history.json`, **511 / 1,851 (27.6%)** people (and **171 / 569 (30.1%)** named cast NPCs, e.g., `doan_ngoc_hanh`, `hoa_trieu_duong`) receive the wrong dialogue tone — and flipping to `"haughty"` cascades into hostile address forms (`ngươi`/`ta`) in `bilingual_address.rs:91`.
  2. **Sibling sweep:** Checked `bilingual_overlay.rs:84-120` (`L10nOverlay` -> `DataVal::from_json` ALSO passes through `serde_json::Value` alphabetical `BTreeMap`!) and `traits.json["personality"]` (JSON **array**, so `GameData.traits` preserves exact catalogue order!). Also verified v1 `dialogue_voice.gd:142-151` matches both `id` AND `name` (case-insensitive) in `traits.json["personality"]` order.
  3. **Structural fix design:** (a) In `1A` (`IC-W14-M1-INT-02`), `GameData::load` reorders `npc_dialogue_lines.tone_by_trait` into exact `traits.json["personality"]` array order (`brave, cautious, calm, wrathful, ...`, appending any extra keys after). (b) In `2A` (`bilingual_overlay.rs`), `from_overlays` / `inherit_missing_tones` preserve the base VI `dl.tone_by_trait` key order (or canonical personality order constant fallback when `dl` is loaded standalone in tests) so EN/ZH overlays never revert to alphabetical order. (c) In `bilingual.rs:88-99`, `resolve_dialogue_tone` iterates `dl.tone_by_trait` in canonical order (and fallback-scans `held` as in `dialogue_voice.gd:150`).
- **Mandatory Regression Test (`v2/crates/sim-rules/tests/rules_wave14_tests.rs`):**
  - `resolve_dialogue_tone_matches_traits_personality_catalogue_order`: Load live `GameData`; assert `gd.npc_dialogue_lines.tone_by_trait` starts with `["brave", "cautious", "calm", "wrathful", "content", "ambitious"]`; assert `doan_ngoc_hanh` traits `["arbitrary", "cautious", "calm"]` resolve to `"cold"` (NOT `"haughty"`) and `hoa_trieu_duong` traits `["arrogant", "ambitious", "brave"]` resolve to `"wild"` (NOT `"haughty"`) across VI, EN, and ZH overlays.

#### `RC2A-P1-07` — P1 `[REGRESSION]` — `prose_overlay::filter_slot` applies `martial_coda` blacklists to `stalemate` and `setback` coda banks (`R7_N04-05`)
- **Locations:** `v2/crates/sim-rules/src/text/prose_overlay.rs:107-113`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `filter_slot` matched `"somber"`, `"martial"`, `"guarded"`, then fell through to `_ if coda_cat == "martial" => format!("martial_coda{suffix}")` without checking `mood.is_empty()`. When `theme == "martial"` and `mood` is `"stalemate"` (drawn `war_ended`) or `"setback"` (non-fatal betrayal / `duel_loss`), `select_coda_pool` draws from `codas["stalemate"]` (16 entries) or `codas["setback"]` (18 entries), NOT `codas["martial"]`, yet `allowed_indices` applied `martial_coda` indices (`[2,3,4,6,8]` / `[2,3,14]`), falsely blacklisting **5/16 (31.3%)** stalemate codas and **3/18 (16.7%)** setback codas (`prose_composer.gd:1357,1446` checks `coda_pool_tag == "martial"`).
  2. **Sibling sweep:** Checked all other mood banks (`somber`, `martial`, `guarded`, `stalemate`, `setback`) in `prose_overlay.rs`: only `stalemate` and `setback` hit the unguarded `_ if coda_cat == "martial"` wildcard.
  3. **Structural fix design:** Derive `coda_pool_tag` directly from the actual bank chosen by `select_coda_pool` (matching `prose_composer.gd:1357`), or gate the fallback arm strictly on `"" if coda_cat == "martial"` (so `"stalemate"` and `"setback"` route to `format!("coda{suffix}")`, never `"martial_coda"`).
- **Mandatory Regression Test (`v2/crates/sim-rules/tests/rules_wave14_tests.rs`):**
  - `prose_overlay_stalemate_and_setback_codas_do_not_apply_martial_exclusions`: With live `en`/`vi` `prose_composer.json` overlay, verify `war_ended` with drawn `outcome="truce"` (`theme="martial"`, `mood="stalemate"`) and non-fatal `betrayal` (`theme="martial"`, `mood="setback"`) can select indices `[2, 3, 4, 6, 8]` from `codas.stalemate` and `[2, 3, 14]` from `codas.setback` (zero martial-coda blacklist bleed).

#### `RC2A-P2-01` — P2 `[REGRESSION]` — `cong_phap_progress::unlocked_abilities` lacks `*_with_gd` fallback, hardcodes Cap #6, ignores `entry.level` (`R7_N03-03`, also in `R7_H03-01`)
- **Locations:** `v2/crates/sim-rules/src/cultivation/cong_phap_progress.rs:308-329`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 added `*_with_gd` to `add_mastery`, `season_tick`, `speed_factor`, `set_slot`, but missed `unlocked_abilities`, which skips `entry.def == None` (dropping abilities on 271/272 templates), calls `slotted` instead of `slotted_with_gd`, and ignores `entry.level`.
  2. **Sibling sweep:** All other `cong_phap_progress` helpers already read `entry.layer.or(entry.level).unwrap_or(1).max(1)` and accept `gd`.
  3. **Structural fix design:** Add `pub fn unlocked_abilities_with_gd(person: &PersonRecord, cfg: &CongPhapConfig, gd: &GameData) -> Vec<UnlockedAbility>` using `slotted_with_gd`, `entry.layer.or(entry.level).unwrap_or(1).max(1)`, and `gd.items_cong_phap.templates.get_by_key(&key)` fallback (and fix `.or(entry.level)` in `unlocked_abilities`).

#### `RC2A-P2-02` — P2 `[REGRESSION]` — `character::traits` emits mixed VI/EN labels (`"Tính tình: Brave"`) across all 139 non-talent traits & skips clamping `talent_tier_names` (`R7_N03-04`, merged `R7_H03-02`)
- **Locations:** `v2/crates/sim-rules/src/character/traits.rs:202-209, 416-423, 492-503`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 switched `TraitRow::source` prefixes to Vietnamese (`KIND_LABELS`) and talent tiers to `tier_names_vi`, but left `effects_from_game_data` and `resolve_trait_name` preferring English `t.name` over `t.name_vi` (producing `"Tính tình: Brave"` across 139/139 non-talent traits), and indexed `talent_tier_names.get(ti)` without clamping `ti` (unlike `talent_tiers` at line 433).
  2. **Sibling sweep:** Checked all 10 trait categories in `traits.rs`: talents already preferred `tier_names_vi`; non-talents and `resolve_trait_name` were inverted.
  3. **Structural fix design:** Prefer `!t.name_vi.is_empty()` before `t.name` in both `effects_from_game_data` and `resolve_trait_name`, and clamp `ti` to `names.len().saturating_sub(1)` before indexing `talent_tier_names`.

#### `RC2A-P2-03` — P2 `[REGRESSION]` — Wave 13 `traits` regression test uses nonexistent `"bold"` inside `if let Some` (`R7_N03-05`)
- **Locations:** `v2/crates/sim-rules/tests/rules_wave13_p2_p3_tests.rs:483-500`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Test inserted `"bold"` (nonexistent in `traits.json`, which defines `"brave"`) and wrapped its assertion in `if let Some(first) = rows.first()`, causing the assertion to silently never execute and masking `RC2A-P2-02`.
  2. **Sibling sweep:** Audit `rules_wave13_p2_p3_tests.rs` and `rules_wave13_tests.rs` for any other vacuous `if let Some` assertions over empty collections.
  3. **Structural fix design:** Replace `"bold"` with `"brave"`, replace `if let Some` with `assert!(!rows.is_empty())` + exact `assert_eq!(rows[0].source, "Tính tình: dũng mãnh")`.

#### `RC2A-P2-04` — P2 `[REGRESSION]` — `alchemy::plan_craft` gates `seat_craft_divider_pts` on `kiln.active` instead of `q.use_gp_kiln` (`R7_N04-06`)
- **Locations:** `v2/crates/sim-rules/src/crafting/alchemy.rs:313-329`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 hoisted `quote_attempt` and gated `alchemy_rho_bonus` on `q.use_gp_kiln`, matching `refinery.rs:456` and execution in `sim-session/src/actions/economy_craft.rs:303`, but left `seat_craft_divider_pts` gated on `if kiln.active`, inflating workshop preview odds over execution whenever `fuel_no_gp <= purse_lt < fuel_gp + kiln.fee`.
  2. **Sibling sweep:** Checked `refinery.rs:456` and `economy_craft.rs:303`: both already gate on `use_gp_kiln`.
  3. **Structural fix design:** Replace `if kiln.active` with `if q.use_gp_kiln` at `alchemy.rs:323`.

#### `RC2A-P2-05` — P2 `[REGRESSION]` — `bilingual::build_tokens` leaks raw `req.speaker_sect` key into `{sect}` when `speaker_sect_name` is empty (`R7_N04-07`, `IC-W14-M2-07`)
- **Locations:** `v2/crates/sim-rules/src/text/bilingual.rs:523-527`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 added `DialogueExtras::speaker_sect_name` because `req.speaker_sect` is an internal key/ID, yet fell back to `req.speaker_sect` when `speaker_sect_name` was empty — bypassing `apply_default_tokens` and leaking raw snake_case keys/`"s12"` into player dialogue.
  2. **Sibling sweep:** Checked all other tokens in `build_tokens` (`npc`, `player`, `place`, `target`, `item`, `spouse`, `late_spouse`): none fall back to internal ID keys.
  3. **Structural fix design:** Set `let sect_display = extras.speaker_sect_name.trim();` (never falling back to `req.speaker_sect`) so empty display names cleanly receive localized `default_tokens["sect"]` (`"tán tu"`/`"a rogue cultivator"`/`"散修"`, matching `dialogue_voice.gd:1367-1403`).

#### `RC2A-P2-06` — P2 `[REGRESSION]` — `prose_tables::{theme_of,mood_of}`, `prose.rs` `mem_kind`/`winner_sect_id`, & `prose_cause_select` `npc_event` diverge from v1 (`R7_N04-08`, merged `R7_H04-P2-04`, `R7_H04-P2-06`, `R7_H04-P3-02`)
- **Locations:** `v2/crates/sim-rules/src/text/{prose_tables.rs:171-199,288-293; prose.rs:325,360,428-432; prose_cause_select.rs:10}`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 port of `prose_composer.gd` omitted several branches from `_theme_category` (`arc_stage`/`arc_climax` `family_id`, `milestone_outcome`/`milestone_complete` `outcome`-first + `SETBACK_KINDS`, `artifact_chronicle` `"looted"` -> `"martial"`, `coloc_bond`/`bond_formed` `slots["tie_kind"]`, `memory_entry` `"sought_protege"`, `npc_event` setback), let `raw_kind` shadow `mem_kind` at `prose.rs:428`, omitted `slots.get("winner_sect_id")` in drawn-war detection (`prose_tables.rs:290` & `prose.rs:325,360`), and omitted `"npc_event"` from `CAUSE_ELIGIBLE_COMP_IDS`.
  2. **Sibling sweep:** Audited every branch of `_theme_category`, `_is_drawn_war_outcome`, and `CAUSE_ELIGIBLE_COMP_IDS` against `prose_composer.gd:494, 2237-2350`.
  3. **Structural fix design:** Pass `slots` into `theme_of`, introduce shared `is_drawn_war_outcome(comp_id, ctx, slots)` checking `slots.get("winner_sect_id")` first (used by both `mood_of` and `prose.rs`), resolve `mem_kind` before `raw_kind` for `memory_entry`, align all `theme_of` branches 1:1 with `prose_composer.gd:2237-2340`, and add `"npc_event"` to `CAUSE_ELIGIBLE_COMP_IDS`.

#### `RC2A-P2-07` — P2 `[REGRESSION]` — `prose_core_select` omits 3 v1 core post-filters (`L252` technique-as-relic, redundant ruin wording, solo non-`{target}`) (`R7_N04-09`)
- **Locations:** `v2/crates/sim-rules/src/text/prose_core_select.rs:263-275, 432-478`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `select_milestone_outcome` returned `bank_get(bank, oc)` early before checking `is_technique_name(item)` for `oc == "forged_relic"` (bypassing `L252`), and `core_from_bank` omitted `_is_redundant_ruin_core_tpl` and the solo non-`{target}` filter when `slots["target"]` is empty (`prose_composer.gd:2912-2954`).
  2. **Sibling sweep:** Checked all other core banks in `prose_core_select.rs`: applying solo non-`{target}` filtering centrally inside `core_from_bank` fixes all mixed solo/target banks (`cores_memory_entry.*`, `cores_milestone_outcome.*`) at once.
  3. **Structural fix design:** Redirect `oc == "forged_relic"` to `"forged_art"` when `name_part_kind == "art" || is_technique_name(item)` before the early return; port `_is_redundant_ruin_core_tpl` for `ruin_formed`/`ruin_deepened`; prefer non-`{target}` templates in `core_from_bank` whenever `slots["target"]` is empty.

#### `RC2A-P2-08` — P2 `[PRE-EXISTING]` — `refinery::plan_refine` omits empty `base_id` refusal, `"zero_stat_jewellery"` guard (`nhan`/`ngoc_boi`), & Master Refiner `OP_COMMISSION` odds (`R7_N04-10`, merged `R7_H04-P2-02`, `IC-W14-M1-05`)
- **Locations:** `v2/crates/sim-rules/src/crafting/refinery.rs:327-393, 456, 575`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `plan_refine` guarded `!req.base_id.is_empty()` before `unknown_base` (letting `""` pass), never checked `attack <= 0 && defense <= 0` for `nhan`/`ngoc_boi` (`refinery.gd:2023,3000`), and evaluated `OP_COMMISSION` with player stats instead of the sect Master Refiner's stats (`refinery.gd:2405`).
  2. **Sibling sweep:** Checked `recipe_quote_gd` (`refinery.rs:575`) and `sim-session/src/actions/refining_talisman.rs:223` (`R7_C02-P1-01`/`P2-14`): both share the same missing SSOT helper.
  3. **Structural fix design:** Refuse empty `req.base_id` with `"unknown_base"` (when `bases` is non-empty); check resolved base `attack <= 0 && defense <= 0` and refuse `OP_TIER_RAISE`, `OP_COMMISSION`, `OP_REATTUNE_ART` with `"zero_stat_jewellery"`; export `pub fn master_level(gd, target_tier, forge_level) -> i64` and `pub fn commission_success_chance(gd, target_tier, forge_level, rho) -> Breakdown` (using `master_comprehension=40`, `master_kim_purity=30`, `master_hoa_purity=20`, `forge_level * per_lv_rs`) and use it for `OP_COMMISSION` in `plan_refine` / `recipe_quote_gd` (and expose to `M3/5A`).

#### `RC2A-P2-09` — P2 `[REGRESSION]` — `prose_tables::mood_of` evaluates `SETBACK_KINDS` before `lethal`, mis-mooding lethal setbacks as `"setback"` (`R7_H04-P2-03`)
- **Locations:** `v2/crates/sim-rules/src/text/prose_tables.rs:324-352`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `mood_of` checked `SETBACK_KINDS` before `if lethal`, inverting `prose_composer.gd:2376-2386` so lethal defeats (`duel_loss`/`duel_defeat`/`repelled` with `lethal=true`) received `"setback"` instead of `"somber"` mortality codas.
  2. **Sibling sweep:** Checked the preceding `memory_entry` branch (`prose_tables.rs:317-323`): also ensure `lethal` takes priority over `duel_loss`/`duel_defeat`.
  3. **Structural fix design:** Move the `if lethal || ...` (`"somber"`) check strictly BEFORE the `SETBACK_KINDS` (`"setback"`) check (matching `prose_composer.gd:2376-2386`).

#### `RC2A-P2-10` — P2 `[REGRESSION]` — `prose::render_event` over-triggers `sky_scene` (and `inland_scene`) on any `kind.contains("pilgrimage")` (`R7_H04-P2-05`)
- **Locations:** `v2/crates/sim-rules/src/text/prose.rs:457-460`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Used broad substring `kind.contains("pilgrimage")` instead of `prose_composer.gd:1224-1228`'s exact match (`outcome == "holy_pilgrimage" || kind == "pilgrimage_holy_peak" || mem_kind == "holy_pilgrimage"`), falsely suppressing sky/water openings on `"ruin_pilgrimage"`, `"pilgrimage_insight"`, `"pilgrimage_repelled"`.
  2. **Sibling sweep:** Checked `prose_overlay.rs:60-66`: already uses the exact 3-predicate rule! The over-broad predicate lived only in `prose.rs:457-460`.
  3. **Structural fix design:** Align `prose.rs:457-460` to the exact 3 predicates in `prose_composer.gd:1224-1228` / `prose_overlay.rs:60-66`.

#### `RC2A-P2-11` — P2 `[REGRESSION]` — `prose_overlay::inflection_pool` falls back `mem_kind` to `ctx.kind`, breaking pool parity across 13 keys (`R7_H04-P2-07`)
- **Locations:** `v2/crates/sim-rules/src/text/prose_overlay.rs:487-490`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `inflection_pool` fell back from empty `slots["mem_kind"]` to `ctx.kind`, injecting `inflections_memory` clauses into milestone beats across 13 overlapping keys (`prose_composer.gd:3476` reads `tokens["mem_kind"]` strictly).
  2. **Sibling sweep:** Checked `motive_id`, `trait_id`, `realm_id` right above (`lines 475-486`): none fall back to `ctx.kind`.
  3. **Structural fix design:** Set `let raw_mk = slot("mem_kind");` without falling back to `ctx.kind`.

#### `RC2A-P2-12` — P2 `[REGRESSION]` — `prose_overlay::assemble` omits `core_has_fronted` opener/frame stripping (`R7_H04-P2-08`)
- **Locations:** `v2/crates/sim-rules/src/text/prose_overlay.rs:205-225`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Port of `assemble` omitted `prose_composer.gd:1201,1808,3340`, which strips leading `{frame}`, `{open}, `, or `{open_low}, ` when the chosen core already begins with a fronted clause (18 EN fronted templates in `prose_composer.json`).
  2. **Sibling sweep:** Verified `core_has_fronted` detection in `prose_composer.gd:3340` applies cleanly to both EN and VI grammars before `substitute_tokens(&grammar, &clauses)`.
  3. **Structural fix design:** Port `core_has_fronted(&core)` and strip leading `{frame}`/`{open}`/`{open_low}` clause tokens from `grammar` when true (matching `prose_composer.gd:1808`).

#### `RC2A-P2-13` — P2 `[REGRESSION]` — `breakthrough_extras_breakdown` ignores God Mode `extras["blessed_bloodline"]["bt_bonus"]` (`R7_H12-P2-04`, M3 `#192`, `IC-W14-M1-05`)
- **Locations:** `v2/crates/sim-rules/src/cultivation/rules.rs:219`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 `god_mode/ops_world_forge.rs:406-410` wrote `person.extras["blessed_bloodline"] = { "cult_bonus": 0.08, "bt_bonus": 0.03 }`, and `helpers_player.rs:70` + `agency/mod.rs:540` read `cult_bonus`, but zero code anywhere in `v2/` read `bt_bonus`.
  2. **Sibling sweep:** Checked `cultivation/rules.rs` (`breakthrough_extras_breakdown` and `breakthrough_chance`): wiring `bt_bonus` into `other_pp` in `breakthrough_extras_breakdown` flows automatically into both UI breakdown telemetry AND `breakthrough_chance` (curved via `soft_knee_extras_pp` cleanly).
  3. **Structural fix design:** Read `person.extras.get("blessed_bloodline").and_then(|v| v.get("bt_bonus")).and_then(Value::as_f64).unwrap_or(0.0).clamp(0.0, 0.03) * 100.0` into `other_pp` at `cultivation/rules.rs:219` (zero effect when key is absent).

#### `RC2A-P3-01` — P3 `[REGRESSION]` — `ManualAffinity::from_person` reads templates for unowned slotted keys (`R7_N03-06`)
- **Locations:** `v2/crates/sim-rules/src/dao/way_glimpse.rs:63-98`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `slotted_with_gd` returns non-empty `main_tech`/`aux_tech` without checking `person.techniques.contains_key`; `way_glimpse.rs:65` fell into `else if let Some(tpl) = gd.items_cong_phap.templates.get_by_key(&key)` even when `person.techniques.get(&key)` was `None` (unlike `dao_way.gd:2131` `if not c.techniques.has(tk): continue`).
  2. **Sibling sweep:** `cong_phap::technique_entry_with_gd` (`cong_phap.rs:312`) already starts with `let val = person.techniques.get(key)?;`.
  3. **Structural fix design:** Bind `let Some(entry) = person.techniques.get(&key) else { continue; };` before branching on `entry.def.as_deref()` vs template fallback.

#### `RC2A-P3-02` — P3 `[PRE-EXISTING]` — `breakthrough_extras_breakdown` omits `next.entry_requirement.is_none()` guard (`R7_N03-07`, merged `R7_H03-03`)
- **Locations:** `v2/crates/sim-rules/src/cultivation/rules.rs:195-210`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 13 added `!gd.realms.is_empty() && next_er.is_none()` to `breakthrough_chance` (`rules.rs:286-289`), omitting the matching guard in `breakthrough_extras_breakdown` (`cultivation_rules.gd:317-322`).
  2. **Sibling sweep:** Both functions live in `cultivation/rules.rs`.
  3. **Structural fix design:** Extract `fn next_entry_requirement(gd: &GameData, realm_index: i64) -> Option<&DataVal>` and return the zeroed `is_pill: false` struct when `!gd.realms.is_empty() && next_entry_requirement(gd, person.realm_index).is_none()`.

#### `RC2A-P3-03` — P3 `[REGRESSION]` — `cong_phap_progress::season_tick` (non-`gd`) increments `seal_seasons` on unhydrated unusable manuals & leaks empty `def.name` (`R7_N03-08`)
- **Locations:** `v2/crates/sim-rules/src/cultivation/cong_phap_progress.rs:240-303`, `v2/crates/sim-rules/src/cultivation/cong_phap.rs:272-304`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Non-`gd` `season_tick` called `main_entry` -> `technique_entry` (which fabricated a usable dummy for `def: None`), incrementing `seal_seasons` even though `add_mastery` gained `0`; line 288 also omitted `.filter(|s| !s.is_empty())` on `def.name`.
  2. **Sibling sweep:** `season_tick_with_gd` properly resolves templates; adding `.filter(|s| !s.is_empty())` fixes both.
  3. **Structural fix design:** Add `.filter(|s| !s.is_empty())` at `cong_phap_progress.rs:288`, and guard `seal_seasons` increment when `gd.is_none() && entry.def.is_none()`.

#### `RC2A-P3-04` — P3 `[PRE-EXISTING]` — `AREA_*` constants mis-numbered vs doc comment and `dao_do_tree.gd` (`R7_H03-04`)
- **Locations:** `v2/crates/sim-rules/src/character/linh_can.rs:6-13`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Rust omitted `AREA_VARIANT = 2`, shifting `AREA_BORDER` (`2` vs `3`) and `AREA_CHAOS` (`3` vs `4`) while claiming `"matching dao_do_tree.gd"`.
  2. **Sibling sweep:** Checked all callers of `AREA_*` across `v2/`: all use the named constants (zero raw integer literals).
  3. **Structural fix design:** Add `pub const AREA_VARIANT: u8 = 2;`, renumber `AREA_BORDER = 3`, `AREA_CHAOS = 4` (aligning 1:1 with `dao_do_tree.gd:11-15`), and ensure `area_scales` handles `AREA_VARIANT` cleanly.

#### `RC2A-P3-05` — P3 `[PRE-EXISTING]` — `StatSheet::total_except_kind` lacks numeric-mode `debug_assert!` (`R7_H03-05`)
- **Locations:** `v2/crates/sim-rules/src/character/stat_sheet.rs:464-486`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Sibling `total_except_kinds` (`stat_sheet.rs:493-501`) asserts `matches!(k, ModKind::Item | ModKind::ItemSideTree)` in numeric mode, whereas `total_except_kind` silently fell through to empty `_mods` returning `0.0`.
  2. **Sibling sweep:** Checked all `total_except_*` methods in `stat_sheet.rs`: only `total_except_kind` lacked the assert.
  3. **Structural fix design:** Add `if self.numeric { debug_assert!(matches!(kind, ModKind::Item | ModKind::ItemSideTree), ...); }` at `stat_sheet.rs:464`.

#### `RC2A-P3-06` — P3 `[PRE-EXISTING]` — Mastery held effects attributed to `"Đạo Đồ: <base>"` instead of `"Đạo Đồ Mastery: <base>"` (`R7_H03-06`)
- **Locations:** `v2/crates/sim-rules/src/character/{stat_sheet.rs:167-169, stat_sheet_phases.rs:252-256,623-627}`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `SheetContext` exposed only `held_effects` and `way_held_effects`, merging Mastery effect labels under `"Đạo Đồ"` instead of `stat_sheet.gd:598,696`'s `"Đạo Đồ Mastery: %s"`.
  2. **Sibling sweep:** Checked `stat_sheet_phases.rs`: both static lines (L252) and `sheet_from` lines (L623) share the prefix match.
  3. **Structural fix design:** Add `pub mastery_held_effects: Vec<String>` (default empty) to `SheetContext` and emit `"Đạo Đồ Mastery"` (with `ModKind::Tree`) when `sheet.is_mastery_held_effect(&ename)`.

#### `RC2A-P3-07` — P3 `[PRE-EXISTING]` — `reconstruct_best_path` uses fixed `CMP_EPSILON` instead of magnitude-scaled `is_equal_approx` (`R7_H03-07`)
- **Locations:** `v2/crates/sim-rules/src/dao/tree_path.rs:222-226`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Compared `(cand - chosen_val).abs() >= gmath::CMP_EPSILON` instead of Godot's magnitude-scaled `CMP_EPSILON * 1.0_f64.max(cand.abs()).max(chosen_val.abs())` (`dao_do_tree.gd:1531`).
  2. **Sibling sweep:** Checked `tree_path.rs` DP comparisons: line 222 is the only tie-break comparison.
  3. **Structural fix design:** Use `let tol = gmath::CMP_EPSILON * 1.0_f64.max(cand.abs()).max(chosen_val.abs());` at `tree_path.rs:222`.

#### `RC2A-P3-08` — P3 `[PRE-EXISTING]` — `RespecRequest::mastery_idx` accepted in public API but never read (`R7_H03-08`)
- **Locations:** `v2/crates/sim-rules/src/dao/tree_ops.rs:51-52, 230-310`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `RespecRequest` included `pub mastery_idx: Option<&'a MasteryIndex>` (passed by `sim-session/src/actions/dao.rs:187` and `dao_tests.rs:220`), but `preview_respec_subtree` ignored it.
  2. **Sibling sweep:** Verified all 4 callers pass `Some(&mastery_idx)` or `ctx.mastery_idx` — keeping the field and wiring it avoids breaking callers.
  3. **Structural fix design:** Wire `req.mastery_idx` into `preview_respec_subtree` to compute orphaned masteries via `mastery_idx.orphaned_clusters(graph, &remaining_open, active_masteries)` (reporting/reusing prebuilt `MasteryIndex` cleanly).

#### `RC2A-P3-09` — P3 `[REGRESSION]` — Prose parity slips: `actor_name` slot copy, `exclude_sect_elders`, inline/lead RNG salts (`R7_N04-11`)
- **Locations:** `v2/crates/sim-rules/src/text/{prose.rs:445-449,487-508; prose_overlay.rs:197-207}`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `render_event` recognized `"actor_name"` for `actor` detection but never copied it into `resolved_slots["actor"]` (causing `"a wandering cultivator"` fallback); `exclude_sect_elders` omitted `ruin_formed`/`ruin_deepened`, `outcome` checks, and 3 `mem_kind` values; `prose_overlay.rs:197-207` passed `"loc_inline"`/`"loc_lead"`/`"sect_inline"`/`"sect_lead"` instead of v1 salts `"loc_in"`/`"loc_ld"`/`"sec_in"`/`"sec_ld"` (`prose_composer.gd:1680-1742`).
  2. **Sibling sweep:** Checked all other RNG tags in `prose_overlay.rs` (`"open"`, `"frame"`, `"coda"`, `"coda_lead"`): all match v1.
  3. **Structural fix design:** Copy `"actor_name"` into `resolved_slots["actor"]` when `"actor"` is absent/empty; align `exclude_sect_elders` with `prose_composer.gd:1703-1716`; restore `"loc_in"`/`"loc_ld"`/`"sec_in"`/`"sec_ld"` RNG tags.

#### `RC2A-P3-10` — P3 `[PRE-EXISTING]` — Hardcoded `Default` fallbacks drift from live JSON (`HerbEquivParams` & `EquipConfig`) (`R7_N04-12`)
- **Locations:** `v2/crates/sim-rules/src/crafting/herbs.rs:21-31`, `v2/crates/sim-rules/src/items/slots.rs:144-177`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `HerbEquivParams::default()` set `k_y: 0.0, d_y: 0.0` (live `items_herbs.json`: `K_y: 30, D_y: 10`), and `EquipConfig::default()` included legacy roles `"utility"`, `"defense"`, `"armour"`, `"guard"` absent from live `items_artifacts.json`.
  2. **Sibling sweep:** Checked `CongPhapConfig::default()` and `AlchemyConfig::default()`: match live JSON.
  3. **Structural fix design:** Set `HerbEquivParams::default()` to `k_y: 30.0, d_y: 10.0` and align `EquipConfig::default()` `slot_roles` to live `items_artifacts.json` (`weapon: ["weapon"]`, `armour: ["body_gear"]`, `ring: ["ring"]`, `necklace: ["necklace"]`).

#### `RC2A-P3-11` — P3 `[REGRESSION]` — `prose_overlay::sanitize` omits grammar repairs & fills `defaults` before `pseudo_transform` (`R7_H04-P3-01`)
- **Locations:** `v2/crates/sim-rules/src/text/{prose_overlay.rs:249-306, prose.rs:514-525}`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `sanitize` omitted `prose_composer.gd:1827-1848` EN article/preposition repairs (`"of Ruined Abode"` -> `"of the Ruined Abode"` + `at`/`near`/`within`/`outside`/`in`/`beside`, `"for their own"` -> `"as their own"`), and `assemble` substituted `defaults` before `prose.rs:516` ran `pseudo_transform`.
  2. **Sibling sweep:** Checked `sanitize` punctuation loop: clean apart from these grammar rules and Step B/C order.
  3. **Structural fix design:** Add the v1 EN grammar repair replacements in `sanitize` and apply `defaults` fallback substitution after `pseudo_transform` (preserving `{token}` protection cleanly).

#### `RC2A-P3-12` — P3 `[REGRESSION]` — Dialogue overlay doc contradiction & hardcoded `high_realm_idx = 3` (`R7_H04-P3-03`)
- **Locations:** `v2/crates/sim-rules/src/text/bilingual.rs:180, 434`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Doc at `bilingual.rs:180` claimed zero cross-locale fallback while lines `303-335` intentionally fall back from `zh_CN` to `en` for missing specific entries; line `434` passed `None` for `gd` into `resolve_address_forms_with_mode_lang`, hardcoding `high_realm_idx = 3` instead of dynamic `"nguyen_anh"` lookup.
  2. **Sibling sweep:** `inherit_missing_tones` order drift is structurally closed by `RC2A-P1-06` (`IC-W14-M1-INT-02`).
  3. **Structural fix design:** Update `bilingual.rs:180` doc comment to accurately state the `zh_CN -> en` specific-entry fallback rule, and add a `gd: Option<&GameData>` parameter (or `render_dialogue_localized_gd` / optional field on `DialogueExtras`) so `resolve_address_forms_with_mode_lang` receives `gd` when available.

#### `RC2A-P3-13` — P3 `[PRE-EXISTING]` — Minor Slice 04 parity & grammar polish (`chronicle_prose.rs:73-76`, `alchemy.rs:475`, `talismans.rs:192`) (`R7_H04-P3-05`)
- **Locations:** `v2/crates/sim-rules/src/text/chronicle_prose.rs:73-76`, `v2/crates/sim-rules/src/crafting/alchemy.rs:475`, `v2/crates/sim-rules/src/crafting/talismans.rs:192`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** EN fallback templates in `chronicle_prose.rs:73-76` omitted prepositions (`"{subject_en} frontier skies..."`), `convert_recipe_def` lacked doc steering toward `convert_recipe_def_gd`, and `talismans.rs:192` lacked a doc note on its `min_ink_mult` floor guard. *(Note: `tier2.rs:277` `zh_* -> zh_CN` and `prose_core_select.rs:130` `"violent"` are intentional v2 improvements — do NOT revert.)*
  2. **Sibling sweep:** Checked all other templates in `chronicle_prose.rs`: lines `59-61` and `85+` are grammatical; only lines `73-76` lacked prepositions.
  3. **Structural fix design:** Polish `chronicle_prose.rs:73-76` to `"Across {subject_en}, frontier skies..."` / `"Star-readers at {subject_en}..."` / `"Ancient bells along {subject_en}'s marches..."`; document `convert_recipe_def_gd` preference in `alchemy.rs` and `min_ink_mult` floor note in `talismans.rs`.

---

### Sub-Lane `2B` — `sim-combat` (`10` RCs: `0 P0, 3 P1, 4 P2, 3 P3`)

#### `RC2B-P1-01` — P1 `[PRE-EXISTING]` — `compile_sim_build_json` defaults omitted `ward_layer` to `0.0` (`0/0 = NaN` ward billing) and `crit_mult` to `1.0` (`R7_N05-01`, `IC-W14-M1-05`)
- **Locations:** `v2/crates/sim-combat/src/compiler/sim_build.rs:60, 81`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `compile_sim_build_json` defaulted omitted `"ward_layer"` to `0.0` and `"crit_mult"` to `1.0`, contradicting `Profile::default()` (`ward_layer: 1.0`, `crit_mult: 1.7`) and v1 `fighter_profile.gd:31,41`. Live caller `sim-session/src/views/fight_compile_loadout.rs:263` (`minimal_sim_build_json`) omits both keys — zeroing all ward resistance (`defence.rs:133,213`), dividing `0.0 / 0.0 = NaN` in ward billing (`defence.rs:265`), and disabling crit bonus damage (`1.0x`).
  2. **Sibling sweep:** Audited all other defaults in `sim_build.rs:45-100` against `Profile::default()`: `bs_mult: 1.0`, `divine_sense: 1.0`, `stage_mult: 1.0`, `refusals: 1` all match `Profile::default()`; ONLY `ward_layer` and `crit_mult` drifted.
  3. **Structural fix design:** Change `sim_build.rs:60` to `j_f64(d, "ward_layer", 1.0)` (and reject explicit `ward_layer <= 0.0` or clamp safely if non-positive) and `sim_build.rs:81` to `j_f64(d, "crit_mult", 1.7)`. *(Verify 379/379 `combat_vectors.json` remain bit-identical.)*
- **Mandatory Regression Test (`v2/crates/sim-combat/tests/wave14_combat_tests.rs`):**
  - `compile_sim_build_json_omitted_ward_layer_and_crit_mult_use_profile_defaults_and_no_nan`: Compile a `minimal_sim_build_json`-shaped payload omitting `ward_layer` and `crit_mult` (with `ward_pts: 50.0, drain: 10.0, crit: 0.25`); assert `profile.ward_layer == 1.0`, `profile.crit_mult == 1.7`, and running `Fight::run` produces strictly finite HP/Qi/damage/log totals (zero `NaN` in ward billing).

#### `RC2B-P1-02` — P1 `[PRE-EXISTING]` — Unvalidated `consume.per == 0.0` in `unpack_action` & `compile_raw_action` divides by zero (`NaN`/`+Inf`) in `exec_consume` (`R7_N05-02`, merged `R7_H05-P2-01`)
- **Locations:** `v2/crates/sim-combat/src/compiler/pack_action.rs:321`, `v2/crates/sim-combat/src/compiler/raw_expr.rs:429` (runtime `effects/actions_advanced.rs:320-322`).
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Both `unpack_scale` (`pack_expr.rs:549`) and `compile_raw_effect` (`raw_art.rs:51`) reject `per == 0.0`, but both `VerbId::Consume` compilers omitted the C++ oracle check (`pack_common.hpp:1892`, `build_compiler.hpp:1210`), allowing `got / 0.0` (`NaN`/`+Inf`) to poison `then_actions`.
  2. **Sibling sweep:** Audited all other division-by-`per` sites across `pack_action.rs`, `pack_expr.rs`, `raw_expr.rs`, `raw_art.rs`: only `VerbId::Consume` missed the `per == 0.0` check (also check `!out.per.is_finite()`).
  3. **Structural fix design:** Reject `out.per == 0.0 || !out.per.is_finite()` with `Err("consume action per cannot be 0".to_owned())` in both `pack_action.rs:321` and `raw_expr.rs:429`.
- **Mandatory Regression Test (`v2/crates/sim-combat/tests/wave14_combat_tests.rs`):**
  - `consume_action_per_zero_rejected_in_both_packed_and_raw_compilers`: Feed a `consume` action with `"per": 0.0` into both `unpack_profile_json` (packed path) and `compile_sim_build_json` / `compile_build_json` (raw path); assert BOTH return `Err` mentioning `"per cannot be 0"`.

#### `RC2B-P1-03` — P1 `[REGRESSION]` — `run_tribulation_arc` wave-stock lookup checks template-pooled `stock.get(tpl)` before tier-specific `stock.get(aid)` (`R7_C02-P1-06`, `IC-W14-M1-05`)
- **Locations:** `v2/crates/sim-combat/src/tribulation.rs:333-341` (contrast `tribulation.rs:274-281`).
- **Root-Cause Diagnosis:**
  1. **Why it happened:** At initialization (`tribulation.rs:274-278`), `run_tribulation_arc` checks `stock.get(&aid).or_else(|| stock.get(&tpl))` (tier-specific `aid` first), whereas inside the per-wave loop (`tribulation.rs:335`), it inverted precedence to `stock.get(tpl).or_else(|| stock.get(aid))`. Whenever a caller supplies both tier-specific keys and a template-pooled count, line 335 prefers the pooled template key over the tier-specific key (compounding `actions/turn_cult_trib.rs`'s cross-tier pooling exploit).
  2. **Sibling sweep:** Checked `tribulation.rs:274-281` (init) and `tribulation.rs:476-488` (post-wave decrement): only line 335 had inverted `tpl`-before-`aid` precedence.
  3. **Structural fix design:** Change `tribulation.rs:335` to `stock.get(aid).or_else(|| stock.get(tpl)).copied()` so tier-specific `aid` (`tal:<tpl>:t<tier>`) always wins consistently in both init and wave loops (paired with `M3/5A` passing tier-keyed `run_remaining`).
- **Mandatory Regression Test (`v2/crates/sim-combat/tests/wave14_combat_tests.rs`):**
  - `tribulation_arc_prefers_tier_specific_aid_stock_over_pooled_template_stock`: Build a player profile with a slotted Tier-4 talisman (`id="tal:hoa_cau:t4"`, `talisman_template="hoa_cau"`, `talisman_tier=4`); pass `stock` containing `{"hoa_cau": 100, "tal:hoa_cau:t4": 1}` (and empty `run_remaining`, plus a second case with `run_remaining: {"tal:hoa_cau:t4": 1}`); assert the fighter fires at most `1` Tier-4 talisman across a multi-wave tribulation (never capped up to `fight_stock_cap` using the `100` pooled count).

#### `RC2B-P2-01` — P2 `[PRE-EXISTING]` — `Fight::m` fast-path bypasses `ModKeyId::DisableFullSet` for unconditional `set:<id>:full` always-on modifiers (`R7_N05-03`)
- **Locations:** `v2/crates/sim-combat/src/engine/mod.rs:338-345`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `Fight::m` skipped `mod_value` whenever `has_live` was false for the queried `key`, ignoring whether `s.profile.has_full_set_bonus` and `ModKeyId::DisableFullSet` were active (`effects/mod_eval.rs:30-43` explicitly guards `all_unfiltered_fixed`/`all_fixed` on `!disable_full_set`). Dynamic `DisableFullSet` (via `temp_mod`/stance/banked) or unpacked profiles with unconditional `set:<id>:full` always-on modifiers (12 live records in `combat_effects.json`) therefore escaped suppression.
  2. **Sibling sweep:** Checked `effects/fire.rs:27-30` and `effects/mod_eval.rs:30-43`: both already honor `DisableFullSet`; only `Fight::m`'s shortcut bypassed it.
  3. **Structural fix design:** Gate the `Fight::m` fast-path on `if !has_live && (!has_full_set_bonus || !self.may_mod(side_idx, ModKeyId::DisableFullSet))` (zero overhead when no full-set bonus or `DisableFullSet` is present; preserves 379/379 `combat_vectors.json` parity).

#### `RC2B-P2-02` — P2 `[PRE-EXISTING]` — `unpack_constants_json` omits oracle validation for `pulse_ms <= 0`, realm curves, `tick_type`/`elem_type`/`tick_c`, status fields, and 12 core statuses (`R7_N05-04`, merged `R7_H05-P2-02`)
- **Locations:** `v2/crates/sim-combat/src/compiler/constants.rs:260, 283-286, 402-564`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `unpack_constants_json` defaulted `pulse_ms` to `0` (infinite loop in `Fight::run` at `engine/mod.rs:205-232`) and skipped `pack_common.hpp:2877-2883, 3084-3118, 3244-3249` checks on `k.u`, matching lengths for `realm_def`/`supp`/`block_unit`, invalid `tick_type`/`elem_type`, ticking elements missing `tick_dt`, invalid status `kind`/`dtype`, and missing 12 core statuses (`sid_sundered..=sid_bound`).
  2. **Sibling sweep:** Checked `constants_from_game_data`: loads live `GameData` cleanly; `unpack_constants_json` is the untrusted packed-JSON entry point.
  3. **Structural fix design:** Restore all oracle validations in `unpack_constants_json`: `k.pulse_ms > 0`, `!k.u.is_empty()`, equal lengths for `realm_def`/`supp`/`block_unit`, reject unknown `tick_type`/`elem_type` or `tick_c[e] != 0.0 && tick_dt[e] < 0`, validate status `kind`/`dtype`, and require all 12 core status indices `>= 0`.

#### `RC2B-P2-03` — P2 `[PRE-EXISTING]` — Packed & raw JSON compilers omit oracle bounds and vocabulary checks (`R7_N05-05`, merged `R7_H05-P2-03`, `P2-04`, `P3-01`, `P3-02`)
- **Locations:** `v2/crates/sim-combat/src/compiler/{pack_profile.rs, pack_override.rs, pack_action.rs, raw_expr.rs, raw_art.rs, sim_build.rs, build_compile.rs}`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Ports of `pack_common.hpp` and `build_compiler.hpp` stored unchecked `-1` from `index_of_name` and omitted range checks, causing unknown `"el"` in `Strip`/`Refresh`/`Cleanse` to strip largest buff or match ALL elements, unknown `"dtype"` to coerce to `0` (`phys`), negative `phu_bao.tier` to wrap to `usize`, `LastActWindow` `every <= 0` to fail silently, and out-of-range `realm` to clamp silently.
  2. **Sibling sweep:** Consolidated all 7 compiler modules from both Neon and Helium audits into one cohesive validation pass (strictly honoring the oracle-locked exclusion on `raw_expr.rs` alternate action keys and keeping `has_worn_gear` as an intentional v2 field).
  3. **Structural fix design:** Add shared helper `req_vocab_idx(names: &[String], raw: &str, ctx: &str) -> Result<i32, String>` and restore oracle error returns across: `pack_profile.rs` (`realm`, `feeds` slot bounds, `companions.dtype`, `phu_bao.tier`/`element`, `upkeep.pool`, `layers.len()`, `stack_alias`, `untaught_variant_elem`, `override_element`, `shields.stops`, `wards.payload`); `pack_override.rs` (`convert.to`, `dtype`/`kind`, non-empty `keys` without `values`/`fields`, `talisman_tier`, `charges`, `soul_part`); `pack_action.rs` & `raw_expr.rs` (checked `el`/`dtype`/`side`/`kind`/`tag` on present fields + `LastActWindow` `every <= 0.0 || ms(every) <= 0`); `raw_art.rs` (`upkeep.pool`, `|cost_red| <= 1.0`, `override_element`, `convert.to`, `extra_elements`); `sim_build.rs` (`phu_bao.tier`); `build_compile.rs` (`realm` range check instead of silent clamp). Verify 379/379 `combat_vectors.json` + 200-case fuzz oracle stay 100% GREEN.

#### `RC2B-P2-04` — P2 `[PRE-EXISTING]` — `compile_sim_build_json` pushes duplicate `states` and `counters` IDs without deduplication (`R7_N05-06`)
- **Locations:** `v2/crates/sim-combat/src/compiler/{sim_build.rs:131-155, sim_build_helpers.rs (new), mod.rs}`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Unlike `build_compile.rs:299-319` (`add_counter_dedup`, `add_state_dedup`) and `fighter_profile_loader.gd:246,271`, `sim_build.rs` appended duplicate state/counter IDs raw into `p.states`/`p.counter_defs`. `bind_all_indices` mapped `id_hash` to the *last* duplicate while linear lookups (`read_counter`, `state_start_idx`) hit the *first*, splitting reads and writes.
  2. **Sibling sweep:** Checked `build_compile.rs` (already deduplicates) and `pack_profile.rs` (pre-packed arrays). Only `sim_build.rs` lacked deduplication.
  3. **Structural fix design:** Extract `sim_build_helpers.rs` (bringing `sim_build.rs` safely below `750` LOC) with `add_state_dedup` / `add_counter_dedup` by `id_hash` (first wins, matching `build_compile.rs`, or deterministic overwrite keeping `state_start_idx` aligned).

#### `RC2B-P3-01` — P3 `[PRE-EXISTING]` — Dead `Profile::natal_patch` / `NatalPatchState` scaffolding (`R7_N05-07`)
- **Locations:** `v2/crates/sim-combat/src/types/profile.rs:51-79,146,332-353`, `v2/crates/sim-combat/src/ranking_walk.rs:22`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Ported from C++ `build_compiler.hpp:6450`, `NatalPatchState` is exposed publicly on `Profile` and cleared in `scale_profile_rung`, yet never constructed (`Some(...)`) anywhere in `v2/`.
  2. **Sibling sweep:** Confirmed 0 other files in `v2/` reference `NatalPatchState` or `natal_patch`.
  3. **Structural fix design:** Remove unused `NatalPatchState` and `Profile::natal_patch` (and the clearing line in `ranking_walk.rs:22`), simplifying `Profile` cleanly.

#### `RC2B-P3-02` — P3 `[PRE-EXISTING]` — `reward_choices_from_bosses` fallback defaults diverge from v1 (`rarity=3` vs `1`, `kind="treasure"` vs `""`, missing `boss_id`) (`R7_N05-08`, merged `R7_H05-P3-03`)
- **Locations:** `v2/crates/sim-combat/src/tribulation_rules.rs:367-420`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Fallback defaults drifted from `tribulation_runner.gd:872-908` (`rarity` defaulted to `3` instead of `1`, `kind` to `"treasure"` instead of `""`, and `boss_id` was not captured on `TribulationRewardChoice`).
  2. **Sibling sweep:** Verified all 23 live bosses in `tribulation_bosses.json` set `kind` and `rarity`; latent on synthetic/future bosses.
  3. **Structural fix design:** Change fallback `rarity` to `1` and `kind` to `""` (matching `tribulation_runner.gd:872-908`) and add `pub boss_id: String` (defaulting to `""`) to `TribulationRewardChoice` if non-breaking to `sim-session` callers (verify `sim-session` constructs or reads `TribulationRewardChoice` via fields/methods cleanly — only `tribulation_rules.rs` constructs it).

#### `RC2B-P3-03` — P3 `[PRE-EXISTING]` — `combat_dll_fuzz_oracle.rs` dead-binds `unpack_constants_json` (`R7_H05-P3-04`)
- **Locations:** `v2/crates/sim-combat/tests/combat_dll_fuzz_oracle.rs:147`.
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Test imported `unpack_constants_json`, then silenced unused-import warnings with `let _ = unpack_constants_json;` while loading `constants_from_game_data(&gd)`, leaving packed constants parsing uncovered by the 200-case fuzz suite.
  2. **Sibling sweep:** Checked `combat_vectors_oracle.rs`: exercises `unpack_constants_json` on packed fixtures.
  3. **Structural fix design:** Remove `let _ = unpack_constants_json;` and exercise `unpack_constants_json` directly (or remove the dead import cleanly if `wave14_combat_tests.rs` covers packed constants negative/roundtrip tests).

---

## 5. Wave 14 Verification Gates for M1 Sub-Lanes

Before closing any M1 sub-lane (`1A`, `1B`, `2A`, `2B`), the assigned agent MUST verify:
1. `cargo clippy --manifest-path v2/Cargo.toml -p <crate> --all-targets -- -D warnings` -> **0 errors, 0 warnings**.
2. `cargo nextest run --manifest-path v2/Cargo.toml -p <crate>` -> **100% PASS** (including all **18** mandatory P1 regression tests listed above, and **379/379** `combat_vectors_oracle` + 200-case fuzz for `2B`).
3. For `1A`: run the explicit `@ttd/bridge-types` binding export + `fix_generated_extensions.mjs` + `pnpm --filter @ttd/bridge-types build`, and verify `cargo nextest run -p sim-api` does **NOT** dirty `packages/bridge-types/src/generated/*.ts` (`git diff --name-only` clean after test run!).
4. Static hygiene across every touched/created file: `<= 780` LOC (`<= 600` non-generated TS/MJS), strict LF (`0` CR bytes), `0` `#[allow]`/`#[expect]`, `0` `unsafe`, `0` `HashMap`/`HashSet`/`sort_unstable`, `0` non-test `.unwrap()`/`.expect()`/`panic!()`.
