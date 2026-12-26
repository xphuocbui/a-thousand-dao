RAW_INPUT: P0=18 P1=54 P2=39 P3=15
ROOT_CAUSES: P0=9 P1=44 P2=30 P3=15 FALSE_POSITIVES=1 DUPLICATES_MERGED=27

# Round 6 Consolidated Root-Cause Report — Lane `RC6_04` (`sim-story`)

- **Scope**: `v2/crates/sim-story/**` (all `74` `.rs` files: `71` `src/**`, `3` `tests/**`)
- **Primary Inputs Interrogated**: `R6_N09.md` (`29`), `R6_H09.md` (`19`), `R6_N10.md` (`29`), `R6_H10.md` (`42`)
- **Cross-Cutting `sim-story` Slices Interrogated**: `R6_X03.md` (`4`: `X03-01`, `X03-03`, `X03-14`, `X03-17`), `R6_X04.md` (`1`: `R6-X04-P0-04`), `R6_N02.md` (`1`: `R6-N02-05`), `R6_N20.md` (`1`: `R6_N20-P0-04`). Non-`sim-story` seam mentions (`X03-13`, `X03-19`, `X03-22`, plus downstream `sim-world`/`sim-session`/`apps/web` companions) are routed to **Section 7 (Cross-Crate Handoffs)**.
- **Verification Basis**: Live `v2/crates/sim-story/**`, `v2/crates/{sim-world,sim-session,sim-data,sim-rules}/**`, live `assets/data/*.json`, `v2/tests/sim-oracle-tests/fixtures/y200_prestate.json`, and v1 oracle (`C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\**`). Strictly read-only (no `cargo`/`npm`/`pnpm`/`git` run).
- **Regression Baseline**: Post-Wave 8 working tree (Waves 9–12 / `RC04` / `RC504` / Wave 12 Perf P1) vs Wave 8 checkpoint (`HEAD 7e97463e8`).

---

## 1. Accounting Summary & `[REGRESSION]` vs `[PRE-EXISTING]` Split

### 1.1 Raw-Input Reconciliation (`126 = 98 + 1 + 27`)

| Source | P0 | P1 | P2 | P3 | Total |
|---|---:|---:|---:|---:|---:|
| `R6_N09.md` (Primary 4A) | 3 | 13 | 11 | 2 | 29 |
| `R6_H09.md` (Primary 4A) | 2 | 5 | 7 | 5 | 19 |
| `R6_N10.md` (Primary 4B) | 5 | 18 | 6 | 0 | 29 |
| `R6_H10.md` (Primary 4B) | 4 | 16 | 14 | 8 | 42 |
| `R6_X03.md` (`sim-story` slice) | 2 | 2 | 0 | 0 | 4 |
| `R6_X04.md` (`sim-story` slice) | 1 | 0 | 0 | 0 | 1 |
| `R6_N02.md` (`sim-story` slice) | 0 | 0 | 1 | 0 | 1 |
| `R6_N20.md` (`sim-story` slice) | 1 | 0 | 0 | 0 | 1 |
| **RAW_INPUT Total** | **18** | **54** | **39** | **15** | **126** |

### 1.2 Verified Root Causes — `[REGRESSION]` vs `[PRE-EXISTING]` & Disjoint Lane Split

| Severity | `[REGRESSION]` | `[PRE-EXISTING]` | Total Root Causes | Lane `4A` | Lane `4B` |
|---|---:|---:|---:|---:|---:|
| **P0** | 8 | 1 | **9** | 3 | 6 |
| **P1** | 30 | 14 | **44** | 15 | 29 |
| **P2** | 12 | 18 | **30** | 16 | 14 |
| **P3** | 3 | 12 | **15** | 6 | 9 |
| **TOTAL** | **53** | **45** | **98** | **40** | **58** |

- **Rejected False Positives**: `1` (`FP-01`)
- **Duplicates Merged**: `27`
- **Conservation Check**: `98 + 1 + 27 = 126` (`100%` of raw inputs accounted for).
- **Disjoint Partition Check**: `4A` touches `34` files, `4B` touches `31` files, **`0` shared files**.

### 1.3 Key Forensic Severity Calibrations (Overriding Raw Auditor Grades)

| Raw ID(s) | Raw -> Final | Forensic Proof |
|---|---|---|
| `N09-P1-4` + `H09-P3-16` | `P1` -> `P3` (`RC6-04-P3-01`) | Live `world_scripted_events.json` (`swe_geo_19..22`) has **`0`** branches combining `royal_marriage` + `pact_fallback` (`rm_only=12`, `pf_only=12`). Each `royal_marriage` branch has an identical-flag sibling `pact_*` branch without `royal_marriage`, which `scripted/mod.rs:196-218` already selects via `deferred_blocked`. The `world_ops.rs:278-286` `continue;` vs `scripted/mod.rs:276-334` `:pact_only` text bug is a real latent `P3` contradiction, not a live `P1`. |
| `N09-P1-13` + `H09-P3-15` | `P3` -> `P1` (`RC6-04-P1-12`) | Live `events_stories.json` has `365` multi-actor stages where stage `npc` differs from `story.scopes["other"]`, and **`24` live `tie_add` effects with `"npc": "other"`** (including `mode: "none"` stages `st_a8o_01_5`, `st_a8o_03_4a` where `event.npc_id == ""` silently drops the climax bond). |
| `H09-P1-4` + `N09-P2-4` | `P2` -> `P1` (`RC6-04-P1-13`) | `grant_event_item` applies `artifact_grade_max` to all `9` item kinds (exceeding `cong_phap_tier_max`, `insect_brood_tier_max = 0`, `treasures = []` at Luyện Khí) and drops `element` filtering across `15` live elemental `herb` rewards. |
| `H09-P2-10` + `X03-14` | `P2` -> `P1` (`RC6-04-P1-15`) | Wave 12 Perf P1 regression in `SeasonMatchCache::build` reads `"ref"` instead of canonical `"ref_id"` (every valid persisted claim in `w_npc_arcs.actor_claims` uses `"ref_id"`). |
| `H09-P1-6` + `N09-P0-3` | `P1` -> `P0` (`RC6-04-P0-03`) | Merged into the `dao_lu` / `spouse_id` permanent desync P0 (`"authored": true` + `allow_vow_break` + `has_past_tie` parity + duplicate `"dao_lu_bond"` memory removal). |
| `H10-P0-1` + `N10-P1-5` | `P0` -> `P1` (`RC6-04-P1-20`) | Progressive board-pool starvation via `spent_pairs` and `cd::<tpl_id>` (severe Wave-12 `RC504-P1-28` regression, but does not break Turn 1 or corrupt hard DB/ledger invariants). |
| `H10-P0-3` | `P0` -> `P1` (`RC6-04-P1-34`) | Requires a Soul Formation (`realm_index >= 4`) duel winner to die from another cause in the exact same season; real `RC04` regression in `dynamic_ages_telemetry.rs:388-402` (plus missing `winner`/`loser` keys in `colocation.rs:291-297`), calibrated to `P1`. |
| `H10-P0-4` + `H10-P1-12` + `N10-P2-3` | `P0`/`P1` -> `P2` (`RC6-04-P2-19`) | Live `quest_rules.json` sets `board_major_rumor_leads_max = 1`, so `4 - leads.len()` never underflows on live data (`4 - 1 = 3`); grouped with hostile/hidden contact leaks, schema/TTL drift, and `has_board` place kinds at `P2`. |
| `N10-P2-4` | `P2` -> `P1` (`RC6-04-P1-44`) | Direct `y200_prestate.json` inspection proved **`70` live active emergent arcs** live under `w_npc_arcs["active"]` with keys `arc_id`, `variant_id`, `roles.lead_a`/`roles.lead_b`, and `stage_entered_season` — `arcs_climax.rs:481` reads `w_npc_arcs["arcs"]`, `id`, top-level `lead_a`/`lead_b`, `stage_started_season`, silently dropping `70/70` Y200 active arcs on load! |
| `H10-P2-2` | `P2` -> `P3` (`RC6-04-P3-07`) | Live `quest_templates.json` has `0/225` templates with empty `offer_kinds` and `2/2` `reach` stages (`qt_ordinary_cultivation_vow`, `qt_major_trial_ascent`) already define explicit `target_level` (`5`, `8`); defensive guard for synthetic/mod templates only. |

---

## 2. Rejected False Positives (With Proof)

### `FP-01` — `H10-P2-7`: "`collect_reloc_protected` ignores non-boolean truthy `tie.pin` values" (`src/agency/mod.rs:615-626`)
- **Verdict**: **REJECTED (FALSE POSITIVE)**.
- **Proof**:
  1. Live `v2/tests/sim-oracle-tests/fixtures/y200_prestate.json` scan of every record in `db.tables.ties` shows exact `tie.pin` value types: `dao_lu: bool`, `ket_nghia: bool`, `kin: bool`, `su_do: str` (`0` object/int/season-stamped values).
  2. Sole v2 writer `v2/crates/sim-world/src/ties/ties_pin.rs:210, 321-325` enforces `let val = if kind == "su_do" { Value::String(a.to_string()) } else { Value::Bool(true) };`.
  3. `src/agency/mod.rs:617-625` checks `as_bool() == Some(true)` for `dao_lu`/`ket_nghia`/`companion`/`kin` and `as_str().is_some_and(|s| !s.is_empty())` for `su_do`, matching `100%` of valid v1 and v2 tie records.

---

## 3. Cross-Worker Swarm Interface Contract Table (`4A` ↔ `4B` ↔ `sim-world` ↔ `sim-session`)

Both Wave 13 workers (`4A` and `4B`) execute in parallel on **strictly disjoint files**. Every cross-lane and cross-crate boundary below is **FROZEN** for signature compatibility so `4A` and `4B` compile cleanly in parallel without merge conflicts.

| # | Contract / Symbol | Owner | Consumers | Frozen Interface & Behavioral Contract |
|---|---|---|---|---|
| **IC-01** | `story_facts::abs_season_of_db(&WorldDb) -> i64` | **`4A`** (`story_facts.rs`) | **`4B`** (`quests/{stages,service_deadlines}.rs`, `succession.rs`, `interaction/dialogue_voice.rs`, `agency/dynamic_ages_ruins.rs`), `sim-world` (`s1_begin_season`), `sim-session` (`views::resolve_clock_abs_season`) | Signature unchanged. Must mirror `resolve_clock_abs_season`: `(Some(s), Some(_)) => s.max(0)`, `(Some(s), None) if s >= 4 => s.max(0)`, `(Some(s), None) => year*4 + s.clamp(0,3)`, `(None, Some(si)) => year*4 + si.clamp(0,3)`, `(None, None) => year*4`. At `w_clock = {"year": 1200, "season": 4800, "season_i": 0}` returns **`4800`** (never `9600`). |
| **IC-02** | Routed LT conservation (`Holder::Pool` / `Holder::Stash` / `Holder::Sect`) | **`4A`** (`events/{effects_world,resolver,mercy_perk}.rs`) & **`4B`** (`quests/{board,service_deadlines,stage_items}.rs`, `agency/dynamic_ages_ruins.rs`, `succession.rs`) | `sim-world` (`economy::world_economy::market_of_region`), `sim-state` (`MoneyLedger`) | All market pool keys MUST be bare sect ID `MarketKey("s<N>")` (never `"mk:s<N>"`). Default/omitted/`"event_reward"`/`"event_cost"`/`"commons"` event stone effects route to local active market `Holder::Pool` (above reserve floor + `Holder::Stash` overflow on grants; deposit to `Pool` on debits), minting/burning **only** when `db.markets.is_empty()` (bare synthetic unit tests). `4B` replaces raw `market_of_region` in `dynamic_ages_ruins.rs` and `succession.rs` with detached-aware `quests::stage_items::resolve_market_sect_for_place` (falling back to first non-detached `mk:*` market). |
| **IC-03** | `dao_lu` `"authored": true` + `allow_vow_break` + `"kin"` pin + `has_past_tie` | **`4A`** (`data_cache.rs`, `cast_life/marriages.rs`, `events/materialize.rs`) | **`4B`** (`agency/arcs_climax.rs`, `interaction/{verb_effects,service}.rs`), `sim-world` (`ties/{tie_parse,ties_pin}.rs`) | **Signature freeze**: `data_cache::enqueue_story_tie_op` keeps its exact 7-arg signature and emits `"authored": true` for `"pinned" | "pin_dao_lu" | "dao_lu"` (and supports `"pin_kin" | "kin"`), so `4B`'s `arcs_climax.rs` and `interaction/*` automatically pass `S8b` `notable` checks with zero signature edits. `StoryTieOpts` (used exclusively inside `4A`) adds `authored: bool` and `allow_vow_break: bool`. **Handoff to `sim-world`**: `tie_parse.rs` & `ties_pin.rs::pin_dao_lu_checked` must parse and honor `"allow_vow_break": true` (skipping `has_celibacy_or_widow_vow` when true). `4A` removes duplicate `"dao_lu_bond"` memory writes in `marriages.rs`/`courtship.rs` (`ties_pin.rs:193-214` is single owner) and adds `past_su_do`/`past_ket_nghia` checks to `can_pair_marry_ex`/`can_pair_dao_lu_ex`. |
| **IC-04** | `co_residing` multi-seam schema | **`4B`** (`interaction/service.rs`) | `sim-world` (`ties/tie_tick.rs:418-437`), `sim-session` (`actions/story_life.rs:15-43`, `views/{character,story}.rs`), `apps/web` (`TieCard.tsx`, `CharacterInteractTab.tsx`) | Canonical `enable = true` in `4B`'s `co_reside_dao_lu`: move spouse via `db.set_person_location` to `actor.home_id` (fallback `actor.location_id`), sync `spouse.home_id = actor.home_id.clone().or(actor.location_id.clone())`, set `extras["co_residing"] = Bool(true)` AND `extras["co_residing_with"] = String(actor_id)`. Also export `pub fn separate_dao_lu(db, actor_id, spouse_id)` (or let `sim-session` clear `co_residing = false`, remove `co_residing_with`, detach `spouse.home_id`). **Handoff to `sim-session`**: `actions/story_life.rs` clears `co_residing_with` + detaches `home_id`, and `views/{character,story}.rs` read explicit `extras["co_residing"]` / `co_residing_with` (never raw `location_id == location_id`). |
| **IC-05** | `trigger_stage_event` for `269` `"event"` quest stages | **`4B`** (`quests/stages.rs` / new `quests/stage_events.rs`) | `sim-session` (`actions/story.rs:223-228` & `Command` dispatch) | `4B` adds `pub fn trigger_stage_event(db: &mut WorldDb, actor_id: PersonId, quest_id: &str, abs_season: i64) -> QuestActionOutcome` (plus envelope helper `build_stage_event_pending(...)` storing `quest_id`, `stage_idx`, `title`, `text`, `place_id`, and `LiveEvent`-compatible choices in `db.world.extras["pending_event"]` with top-level `"quest_id": quest_id`). Existing `on_event_resolved` / `on_event_resolved_with_story` signatures stay backward-compatible and advance when `quest_id == qid` OR `stage_ev_id`/`stage_ev_tag` matches. **Handoff to `sim-session`**: wire Quest `"Engage Event"` / `QuestAction::AdvanceStage` for `"event"` stages to call `trigger_stage_event` and forward `pending["quest_id"]` into `on_event_resolved`. |
| **IC-06** | `SeasonMatchCache` `"ref_id"` claim key | **`4A`** (`cast_life/scenario_match_cache.rs`, `scripted/{mod,actors}.rs`, `events/validator.rs`) | **`4B`** (`agency/arcs_climax.rs:572`) | Canonical persisted claim record in `db.world.w_npc_arcs["actor_claims"][pid]` is `{"owner": <str>, "ref_id": <str>, "until_season": <i64>}`. `4A` reads `e.get("ref_id").or_else(|| e.get("ref")).or_else(|| e.get("owner"))` in `SeasonMatchCache::build` and mirrors active scripted claims into `w_npc_arcs.actor_claims` with the exact same `owner`/`ref_id`/`until_season` schema. |
| **IC-07** | `settle_heir_estate_ex` spatial index & `inherit_abode` order | **`4B`** (`succession.rs`) | `sim-state` (`WorldDb::set_person_location`, `db.audit()`), `sim-session` (`actions/story_life.rs:234-235`) | `4B` MUST relocate every inherited beast via `db.set_person_location(bid, heir_place_id)` (never mutating `b.location_id` directly), compute `eff_abode_grade = if abode_inherited { heir_abode_grade.max((prev_grade - 1).max(1)) } else { heir_abode_grade }` so `settle_heir_estate` works regardless of call order with `inherit_abode`, and verify `abode.owner` before overwriting `places[home_id].qi["abode"]`. Public signatures of `settle_heir_estate`, `settle_heir_estate_ex`, `inherit_abode` remain unchanged. |
| **IC-08** | `select_ambition_fast_with_travel` & FNV hash helpers | **`4B`** (`agency/{ambition,mod}.rs`) | **`4A`** (`cast_life/scenarios.rs`, `events/validator.rs` call `agency::ambition::{hash_i64_dec, hash_u64_dec}`) | `4B` restores `cultivate_diligently` in `select_ambition_fast_with_travel` weighted roulette whenever `base_weight > 0.0 && tier_gate > 0.0` (matching v1 `include_fallback = true`), keeping `GOAL_CULTIVATE_DILIGENTLY` as `total_w <= 0.0` fallback. **Signature freeze**: `pub(crate) fn hash_i64_dec` and `pub(crate) fn hash_u64_dec` in `agency/ambition.rs` MUST remain untouched. |
| **IC-09** | `QuestTemplate` & `templates_from_game_data` | **`4B`** (`quests/generator.rs`) | **`4A`** (`data_cache.rs:188,243`) | `4B` may add fields (e.g., `pub rare_reward: Option<Value>`) to `QuestTemplate` with `#[serde(default)]` and `Default`, keeping `pub fn templates_from_game_data(gd: &GameData) -> Vec<QuestTemplate>` unchanged (`4A` never constructs `QuestTemplate` literals). |
| **IC-10** | Marriage policy vs high-rank blocking | **`4A`** (`cast_life/marriages.rs`) | **`4B`** (`interaction/reqs.rs`) | **Signature freeze**: `4A` keeps `pub fn is_high_rank_or_celibate_blocked`, `pub fn can_pair_marry_ex`, `pub fn master_id_of`, `pub fn master_id_str`, `pub fn has_living_dao_lu_tie`, `pub fn has_pending_dao_lu_or_ket_nghia` intact. To guarantee zero cross-lane compile dependency during parallel execution, `4B` implements player-side `is_celibate_only_blocked(db, actor)` directly in `interaction/reqs.rs` (checking `sect.marriage_policy` only) while continuing to call `is_high_rank_or_celibate_blocked(db, npc)` for NPCs. |
| **IC-11** | `GameData::templates_released` guard | **`4A`** (`data_cache.rs`, `cast_life/arrivals.rs`, `scripted/mod.rs`) | `sim-data` (`registry.rs:271,290`), `sim-session` (`host.rs:247`, `god_mode/ops_world.rs:101-119`) | `4A` returns immediately from `install_from_game_data` if `gd.templates_released`, and falls back to `get_cached_story_data()` in `tick_s8_cast_life_from_gd` / `tick_s8_scripted_from_gd` when `gd.templates_released`. **Handoff to `sim-session`**: remove emptied `gd.story_events`/`gd.events_templates` fallback in `god_mode/ops_world.rs:101-119`. |
| **IC-12** | `w_npc_arcs` `"active"` schema & `arc_tempo_mult` | **`4B`** (`agency/{arcs,arcs_climax}.rs`) | `sim-session` (`worldgen`, `y200_prestate.json`, `actions/observer.rs:194`, `god_mode/ops_world_sects.rs:303`) | `4B` reads `w_npc_arcs["active"]` (fallback legacy `"arcs"`), supports both v1/Y200 shape (`arc_id`, `variant_id`, `roles.{lead_a,lead_b}`, `stage_entered_season`) and legacy v2 shape (`id`, `lead_a`/`lead_b`, `stage_started_season`), writes canonical `"active"` with `arc_id` + `roles` + `variant_id` + `stage_entered_season`, and reads `db.world.w_storyteller_rules["arc_tempo_mult"]` (`clamp(0.5, 2.5)`, default `1.0`). |

---

## 4. Disjoint Wave 13 Swarm Partition — Sub-Lane `4A` (`40` Root Causes)

**Owned Paths (strictly disjoint from `4B`)**:
`src/events/**`, `src/scripted/**`, `src/cast_life/**`, `src/data_cache.rs`, `src/story_facts.rs`, `src/lib.rs`, `tests/story_engine_*.rs` (+ any new `4A` helper modules under `src/events/`, `src/scripted/`, `src/cast_life/`).

### 4A — P0 (`3`: `3 [REGRESSION]`, `0 [PRE-EXISTING]`)

- **`RC6-04-P0-01`** `[REGRESSION]` *(Sources: `N09-P0-1`; merged `H09-P0-1`, `X03-01`)* — **`abs_season_of_db` double-counts `abs_season` (`2x`, Year 2400 at Year 1200) on live `w_clock`**
  - **Location**: `src/story_facts.rs:595-604` (test blind spot `tests/story_engine_events.rs:570`)
  - **Proof**: `sim-world/src/economy/mod.rs:64-68` (`s1_begin_season`) writes `w_clock = {"year": 1200, "season": 4800, "season_i": 0}` and `y200_prestate.json` stores `{"id": "w_clock", "season": 4808}` (`season` IS already absolute). `story_facts.rs:600-603` computes `year * 4 + clock["season"] = 9600`. Corrupts all `13` callers (`materialize.rs:296`, `marriages.rs:367`, `arrivals.rs:184`, `quests/stages.rs:544,632,658`, `service_deadlines.rs:158`, `succession.rs:364`, `dialogue_voice.rs:248,387`, `dynamic_ages_ruins.rs:342`).
  - **Fix Spec**: Mirror `sim-session::views::resolve_clock_abs_season` (`IC-01`) inside `story_facts::abs_season_of_db`.

- **`RC6-04-P0-02`** `[REGRESSION]` *(Sources: `N09-P0-2`; merged `H09-P0-2`)* — **LT conservation violation: `62` omitted-source `linh_thach` effects (`7` pos, `55` neg), `StonesDelta` debits, and `mercy_perk` costs net-mint/net-burn stones**
  - **Location**: `src/events/effects_world.rs:78-200`, `src/events/convert_effects.rs:76-107`, `src/events/convert.rs:344-354`, `src/events/materialize.rs:370`, `src/events/resolver.rs:514-521`, `src/events/mercy_perk.rs:108`
  - **Proof**: Oracle `event_resolver.gd:3651-3679` (`_money_holder` / `_npc_money_counterparty`) maps default/omitted/unmatched `source` to `"pool:%s" % m_sect`. Live `assets/data/events_*.json` has `7` positive (`budget_frac`) and `55` negative (`12` fixed, `43` `budget_frac`) `linh_thach` effects omitting `"source"`, defaulted to `"event_reward"` / `"event_cost"`, which hit `db.ledger.mint(...)` and `db.ledger.burn(...)`. `EventEffect::StonesDelta` (`< 0`) and `choose_mercy` unconditionally call `burn(...)`.
  - **Fix Spec**: In `resolve_payee_holder`, route wildcard `_` (`""`, `"event_reward"`, `"event_cost"`, `"commons"`, unknown) to local active market `Holder::Pool(MarketKey)` (fallback first non-detached `db.markets` pool, returning `None` only when `db.markets.is_empty()`). Route ALL positive grants through `resolve_payee_holder` (`transfer_above_floor` + `Stash` overflow), route negative `EventEffect::StonesDelta` through `charge_event_stones`, and route `mercy_perk.rs:108` to counterparty `Holder::Npc` or local `Holder::Pool` (burning only if no market/counterparty exists).

- **`RC6-04-P0-03`** `[REGRESSION]` *(Sources: `N09-P0-3`; merged `H09-P1-6`)* — **Permanent `spouse_id` / `dao_lu` tie desync: missing `"authored": true` & `"allow_vow_break"`, missing `past_su_do`/`past_ket_nghia` guards, and duplicate `"dao_lu_bond"` memories**
  - **Location**: `src/data_cache.rs:321-383`, `src/cast_life/marriages.rs:321-370, 647-671`, `src/cast_life/courtship.rs:196-209`, `src/cast_life/courtship_ops.rs:55`, `src/scripted/world_ops.rs:297-298`, `src/scripted/mutations.rs:453-474`, `src/events/resolver.rs:589, 647-649, 723`, `src/events/convert_effects.rs:193-212`, `src/events/materialize.rs:107-165`, `src/story_facts.rs:619-639`
  - **Proof**: `set_synchronous_dao_lu` / `marriages.rs` immediately writes `spouse_id` & `marital_status = "married"`, then enqueues a `dao_lu` pin with NO `"authored"` or `"allow_vow_break"` key (`data_cache.rs:321-333`). `sim-world` `tie_parse.rs:155` defaults `authored = false` and `ties_pin.rs:124` rejects non-notable pairs (`!authored && !notable(a) && !notable(b)`), leaving both NPCs permanently married with zero `dao_lu` tie. Live `events_stories.json` also has `25` `"authored": true` `tie_add` effects stripped by `convert_effects.rs:193-212`. `can_pair_marry_ex` and `can_pair_dao_lu_ex` omit `past_su_do`/`past_ket_nghia` checks enforced by `ties_pin.rs:158`. Accepted marriages/courtships also emit duplicate `"dao_lu_bond"` memories (`marriages.rs:650-666`, `courtship.rs:198-208` + `ties_pin.rs:193-214`).
  - **Fix Spec**: Emit `"authored": true` on `dao_lu` pins in `enqueue_story_tie_op`, extend `StoryTieOpts` (and `EventEffect::TieOp`) with `authored: bool` and `allow_vow_break: bool` (`IC-03`), parse `"authored"` in `convert_effects.rs`, mirror `has_past_tie` (`past_su_do`/`past_ket_nghia`) in `can_pair_marry_ex` & `can_pair_dao_lu_ex`, and remove duplicate `"dao_lu_bond"` memory pushes from `marriages.rs` and `courtship.rs`. (Coordinate `allow_vow_break` support in `sim-world` — see Section 7 `CC-01`.)

### 4A — P1 (`15`: `12 [REGRESSION]`, `3 [PRE-EXISTING]`)

- **`RC6-04-P1-01`** `[REGRESSION]` *(Source: `N09-P1-1`)* — **Wave 12 Perf P1: `war_s0` checks `!slots[0].war_side.is_empty()` instead of `sc.requires_sect_war`, firing `11/14` war scenarios on peaceful sects**
  - **Location**: `src/cast_life/scenario_match.rs:467, 478-487`
  - **Proof**: Oracle `s8_fast_cache.gd:418` enforces `req_war_unary = req_war && (s_i == 0 || (ws != "same" && ws != "enemy"))`. In live `cast_life_events.json`, all `14/14` `requires_sect_war: true` scenarios have `actors[0].war_side == ""` (`5` have slot 1 `"same"`, `6` have `""`, `3` have `"enemy"`), so `war_s0` is always `false`.
  - **Fix Spec**: Enforce `req_war_unary` inside `slot_matches_base` (passing `slot_idx`): when `sc.requires_sect_war && (slot_idx == 0 || !matches!(slot.war_side, "same" | "ally" | "enemy"))`, reject candidates with empty `sect_id` or `war_enemies_of(sect_id).is_empty()`.

- **`RC6-04-P1-02`** `[REGRESSION]` *(Source: `N09-P1-2`)* — **Wave 12 Perf P1: `sc.regions` filter applied to ALL actor slots instead of only slot `0`, breaking `96` cross-region scenarios**
  - **Location**: `src/cast_life/scenario_match.rs:299-310`
  - **Proof**: Oracle `s8_fast_cache.gd:606` guards `check_reg = slot_idx == 0 && has_regions`. Live `cast_life_events.json` has `96` multi-actor scenarios with non-empty `regions` and `same_region == false`.
  - **Fix Spec**: Pass `slot_idx: usize` into `slot_matches_base` and apply `sctx.sc.regions` strictly when `slot_idx == 0 && !sctx.sc.regions.is_empty()`.

- **`RC6-04-P1-03`** `[REGRESSION]` *(Source: `N09-P1-3`)* — **`EventCheck::Stat` adds `than_hon * stealth_per_point` (`+0.50..+0.90` raw prob) to all `48` live `evade` checks**
  - **Location**: `src/events/resolver.rs:413-418`
  - **Proof**: Oracle `event_resolver.gd:556-566` adds equipped `sheet.total("stealth") * stealth_per_point` (`"hide"`) or `sheet.total("flee_score") * flee_per_point` (`"evade"`). `events_budgets.json` sets `stealth_per_point = 0.01`; multiplying raw `thien_phu.than_hon` (`50..90`) pins all `48` live `evade` checks to `0.95`.
  - **Fix Spec**: Compute `evade_bonus` strictly from equipped/derived stealth/flee bonuses (`0.0` default when unequipped), never raw `thien_phu.than_hon`.

- **`RC6-04-P1-04`** `[REGRESSION]` *(Sources: `N09-P1-5`; merged `H09-P1-5`)* — **`tick_s8_natal_sync` uses dead `should_pause = !p.alive || p.is_beast` (always `false`), breaking natal treasure pause/unpause**
  - **Location**: `src/cast_life/natal_sync.rs:106-119`
  - **Proof**: Line `72` already skips `!alive`; living human cultivators always get `should_pause = false`, never pausing overflowed natal items and actively unpausing `was_paused == true` items. Oracle `build_generator.gd:3467-3504` pauses whenever `natal_item_id` loses its active non-overflow equipment slot.
  - **Fix Spec**: Compute active base/extra equipment slot assignment for `p.realm_index` (matching `build_generator.gd:3467-3504`) and set `should_pause = true` when `natal_item_id` is unslotted or overflows `EXTRA` (`limit <= 0`).

- **`RC6-04-P1-05`** `[REGRESSION]` *(Source: `N09-P1-6`)* — **`scenario_effects.rs` defaults `grant_traits` `permanent` to `true`, making all `125` temporary scenario traits permanent**
  - **Location**: `src/cast_life/scenario_effects.rs:40-53, 73-88`
  - **Proof**: Oracle `cast_life_engine.gd:1991, 2305` defaults `permanent` to `false`. Live `cast_life_events.json` has `125` `grant_traits` entries across `117` outcomes with **`0`** setting `permanent: true` (`cold_toxin`, `battle_hardened`, `forge_scarred`, etc.). Lines `41` and `50-52` default to `true`.
  - **Fix Spec**: Default `permanent` to `effects.get("permanent").and_then(DataVal::as_bool).unwrap_or(false)` (overridable per entry), so temporary grants expire at `abs_season + 40`, set `authored: false`, and do not pollute flat `p.traits`.

- **`RC6-04-P1-06`** `[REGRESSION]` *(Source: `N09-P1-7`)* — **`cast_life/arrivals.rs` scans all `~2,014` cast NPCs instead of the `246`-entry `featured_cast ∪ arrived_featured` roster**
  - **Location**: `src/cast_life/arrivals.rs:306-326, 620-642`
  - **Proof**: Oracle `cast_life_engine.gd:522, 583, 1222` restricts both `or_pool_refill_below: 16` counting and autonomous scenario candidate pools to `featured_cast` (`246` keys) union `arrived_featured`. Live `world_history.json` has `2,014` cast keys, killing the refill safeguard (`~900 < 16` never true) and diluting featured scenarios ~8x.
  - **Fix Spec**: Build `featured_set = featured_cast ∪ arrived_featured` and filter both `unattached_young_female` and `all_cast_sorted` by `featured_set.contains(ck)` (keeping `cast_index` populated for explicitly referenced `cast_keys`).

- **`RC6-04-P1-07`** `[PRE-EXISTING]` *(Source: `N09-P1-8`)* — **All `4,044` `tu_vi`/`tu_vi_budget` event effects mutate `p.tu_vi` directly without `tu_vi_step_plan` (no level-ups, `tree_points`, or bottleneck clamp)**
  - **Location**: `src/events/effects_apply.rs:124-132`, `src/events/resolver.rs:524-529`
  - **Proof**: Oracle `event_resolver.gd:2112` uses `CultivationRules.add_tu_vi`. Live `events_*.json` has `4,044` `tu_vi` effects; v2 only executes `p.tu_vi = (p.tu_vi + gain).max(0.0)` instead of `sim_rules::cultivation::rules::tu_vi_step_plan`.
  - **Fix Spec**: Add shared `apply_tu_vi_delta(db, gd, pid, amount)` using `tu_vi_step_plan` for `amount > 0.0` (updating `level`, `stage`, `tu_vi`, `level_peak`, `tree_points`, `extras["at_bottleneck"]`, `db.mark_hook_dirty(pid)`) and clamping negative deltas to `>= 0.0`; call from both sites.

- **`RC6-04-P1-08`** `[PRE-EXISTING]` *(Sources: `N09-P1-9`; merged `H09-P1-3`)* — **`plan_herb` grants `0`-year herbs (`age: None`) unusable for breakthrough pills while spending `co_duyen`**
  - **Location**: `src/events/effects_apply.rs:648-657`, `src/events/effects_items.rs:97-123`
  - **Proof**: Oracle `event_resolver.gd:2288-2323` sets `age = min_age + 1.0` for main herbs and steps elemental herb age from `mature_years` up to `plan_herb_age_search_cap = 500.0` until `Alchemy.value_at >= ing.value - held`. v2 passes `json!({"herb": herb_id})` with no `age`, failing `conditions_items.rs:101-104` while spending `co_duyen` (`2` live `plan_herb` effects).
  - **Fix Spec**: Have `resolve_plan_herb` return `Option<(String, f64)>` `(herb_id, target_age)` matching oracle and pass `"age": target_age` to `grant_event_item`.

- **`RC6-04-P1-09`** `[REGRESSION]` *(Source: `N09-P1-10`)* — **`raise_hook_with_engine` / `drain_player_hooks` drop hooks when `engine.busy` instead of enqueueing at `PRIO_HOOK`**
  - **Location**: `src/events/pulse.rs:413-415, 553`, `src/events/engine.rs` (`drain_queue`)
  - **Proof**: Oracle `event_engine.gd:160-181` enqueues `{"priority": PRIO_HOOK, "kind": "hook", ...}` when `busy || has_pending`. `pulse.rs:413-415` immediately returns `None`, permanently dropping one-shot lifecycle hooks (`on_breakthrough`, `on_realm_enter`, `on_join_sect`, `on_known_death`).
  - **Fix Spec**: When `engine.busy` (or `has_pending_event_in_world(db)`), enqueue a `kind: "hook"` entry into `db.event_store.queue` at `PRIO_HOOK = 100` and dispatch `"hook"` entries in `EventEngine::drain_queue` once free.

- **`RC6-04-P1-10`** `[REGRESSION]` *(Source: `N09-P1-11`)* — **`enqueue_story_tie_op_opts` silently drops `"kin"` pinned ties**
  - **Location**: `src/data_cache.rs:321-383`, `src/events/convert_effects.rs:193-197`
  - **Proof**: `sim-world/src/ties/tie_parse.rs:144` supports `"kin"`, and live `cast_life_events.json` `timed_arrivals` authors `2` `"kin"` ties (`khang_kim_uyen -> khang_thien_chuy`, `hang_tinh_sa -> hang_minh_sa`). `data_cache.rs` hits `_ => return;`, dropping blood-kinship pins and disabling kin-marriage guards.
  - **Fix Spec**: Add `"pin_kin" | "kin"` arm in `enqueue_story_tie_op_opts` emitting `"pk": "kin"` (with `"authored": opts.authored`) and map `"kin" => "pin_kin"` in `convert_effects.rs`.

- **`RC6-04-P1-11`** `[REGRESSION]` *(Source: `N09-P1-12`)* — **Scripted events release actor claims immediately and never check persisted `w_npc_arcs.actor_claims`**
  - **Location**: `src/scripted/mod.rs:414-416`, `src/scripted/actors.rs:99, 152, 209`
  - **Proof**: Oracle `scripted_world_events.gd:199-231` persists scripted claims into `w_npc_arcs.actor_claims` through `abs_season + claim_span` (`>= 1`). v2 releases `claims` immediately at `scripted/mod.rs:414-416` before `S8_cast_life`/`S8_3_agency` run in the same season and ignores persisted `w_npc_arcs.actor_claims` in `scripted/actors.rs`.
  - **Fix Spec**: Retain scripted claims for `until = ctx.abs_season + claim_span.max(1)` without mid-season release, mirror them into `w_npc_arcs.actor_claims` (`IC-06`), and check persisted `w_npc_arcs.actor_claims` alongside `claims.is_claimed` in `scripted/actors.rs`.

- **`RC6-04-P1-12`** `[REGRESSION]` *(Sources: `N09-P1-13`; merged `H09-P3-15`)* — **Story anchor `scopes["other"]` conflated with stage `event.npc_id`, misdirecting or dropping `24` live `"npc": "other"` `tie_add` effects**
  - **Location**: `src/events/stories.rs` (`LiveEvent`), `src/events/engine.rs:265-289`, `src/events/materialize.rs:299-307`, `src/events/effects_world.rs:34`, `src/events/convert_effects.rs:198-204`, `src/events/resolver.rs:638`, `src/events/conditions.rs:234-241`
  - **Proof**: Oracle `event_resolver.gd:3681-3700` resolves `"other"` to `event.story_anchor_id` (from `srec.scopes["other"]`, fallback `npc_id`) vs `"npc"` to `event.npc_id`. Live `events_stories.json` has `365` multi-actor stages with distinct stage `npc`, and **`24` live `tie_add` effects with `"npc": "other"`** (`story_a8h_01/02/04/05/06`, `story_a8o_01/02/03`, `story_a8w_09`, etc., including `mode: "none"` stages where `event.npc_id == ""` completely drops the bond).
  - **Fix Spec**: Add `pub story_anchor_id: String` to `LiveEvent` (populated from `srec.scopes["other"]`), preserve `"other"` in `convert_effects.rs:201`, and resolve `"other"` via `story_anchor_id` (fallback `npc_id`) in `resolve_event_scope`, `resolver.rs:638`, `materialize.rs:299`, and `conditions::scope_id`.

- **`RC6-04-P1-13`** `[REGRESSION]` *(Sources: `H09-P1-4`; merged `N09-P2-4`)* — **`grant_event_item` ignores per-realm kind caps/offsets (`events_budgets.json`) and ignores `herb` `element` filter across `15` live effects**
  - **Location**: `src/events/effects_items.rs:146-185, 325-390`
  - **Proof**: `events_budgets.json` defines per-kind caps (`herb_rarity_max`, `herb_age_max`, `material_rarity_max`, `cong_phap_tier_max`, `pill_price_max`, `beast_egg_rarity_max`, `insect_brood_tier_max`, `treasures` allowlist) plus `default_artifact_grade_offset: -1` and `default_cong_phap_tier_offset: -1`. `grant_event_item` only reads `artifact_grade_max` for all `9` item kinds (overshooting `cong_phap` tier by `+1` at realms `0..2`, allowing `insect_brood`/`treasure` at `luyen_khi`), omits `talisman` qty clamp `1..=2`, and omits `element` filtering in `pick_catalogue_id` across `15` live elemental `herb` effects (`events_stories.json` + `events_hooks.json`).
  - **Fix Spec**: Look up kind-specific budget keys & default offsets per `kind`, clamp herb `age <= herb_age_max`, filter random `treasure` by `per_realm[slug].treasures`, clamp `talisman` `qty` to `1..=2`, and pass `element: Option<&str>` into `pick_catalogue_id` to filter `d.herbs`/`d.materials`.

- **`RC6-04-P1-14`** `[PRE-EXISTING]` *(Source: `H09-P1-7`)* — **`bind_npc` (`"new"`/`"beast"`, `336` live bindings) leaks orphan NPCs into `db.people` and `MoneyLedger` when post-bind gates/caps fail**
  - **Location**: `src/events/pulse.rs:239-256, 339-363, 510-527`, `src/events/pulse_hooks.rs:86-114`, `src/events/validator.rs:486-520`, `src/events/binding.rs:240-275`
  - **Proof**: `create_event_person` inserts a new `PersonRecord` and calls `db.ledger.seed_balance(&Holder::Npc(pid), 0.0)` before callers check post-bind `eligible_weight <= 0.0`, `ev.choices.is_empty()`, `unlocked.is_empty()`, `!out.ok`, or `start_story` cap rejection.
  - **Fix Spec**: Track whether `bind_npc` freshly spawned a `PersonId` (`BindResult { npc_id, spawned: Option<PersonId> }`) and roll back (`db.remove_person(pid)`) on every post-bind rejection path (or defer spawning until all non-counterpart gates pass).

- **`RC6-04-P1-15`** `[REGRESSION]` *(Sources: `X03-14`; merged `H09-P2-10`)* — **Wave 12 `SeasonMatchCache` reads `actor_claims` key `"ref"` instead of canonical `"ref_id"`**
  - **Location**: `src/cast_life/scenario_match_cache.rs:26-34`
  - **Proof**: All writers/validators (`agency/arcs_climax.rs:572`, `events/validator.rs:124-129`, oracle `world_ticker.gd:199-205`) store `"ref_id"`. Line `31` reads `e.get("ref").or_else(|| e.get("owner"))`, always storing `"owner"` so `is_persisted_claimed(pid, sctx.claim_ref)` rejects a scenario's own claim.
  - **Fix Spec**: Change line `31` to `e.get("ref_id").or_else(|| e.get("ref")).or_else(|| e.get("owner"))` (`IC-06`).

### 4A — P2 (`16`: `8 [REGRESSION]`, `8 [PRE-EXISTING]`)

- **`RC6-04-P2-01`** `[PRE-EXISTING]` *(Source: `N09-P2-1`)* — `scripted/mutations.rs:226-250` (`178` branches) and `events/effects_apply.rs:189-205` (`16` effects) write `grant_traits`/`grant_trait` only to flat `p.traits`, never typed `p.npc_traits`. Fix: share helper populating `p.npc_traits.gained` (with TTL or `-1` permanent) and syncing flat `p.traits` for permanent traits only.
- **`RC6-04-P2-02`** `[REGRESSION]` *(Source: `N09-P2-2`)* — `events/resolver.rs:280-296` `promised_grants` excludes positive `StonesDelta`, `linh_thach_routed`, and `linh_thach_budget`, breaking all `4` live `empty_text` outcomes (`ev_p3_high_realm_03/08/13/21`). Fix: include positive stone grants in `promised_grants`.
- **`RC6-04-P2-03`** `[PRE-EXISTING]` *(Source: `N09-P2-3`)* — `scripted/extra_mutations.rs:436-501` (`153` `sect_diplomacy` branches) overwrites `s.relation[dst]` without an `at_war` guard, omits `pact >= 45.0` / `feud <= -45.0` attitude floors & stale-truce clearing, and `scripted/mutations.rs:350-355` runs `sect_war_start` before `sect_diplomacy`. Fix: check active war before relation writes, enforce floors & truce clearing, execute `sect_diplomacy` before `sect_war_start`.
- **`RC6-04-P2-04`** `[PRE-EXISTING]` *(Source: `N09-P2-5`)* — `cast_life/arrivals.rs:414` (`6` arrivals) and `scripted/mutations.rs:195-205` (`100` mentions) write raw `"chan_truyen"` to `sect_rank` instead of mapping via `world_generation.json:continent.authored_rank` (`"noi_mon"`) and storing raw in `authored_rank`. Fix: map through `authored_rank` table and preserve `authored_rank`.
- **`RC6-04-P2-05`** `[REGRESSION]` *(Source: `N09-P2-6`)* — `cast_life/scenario_match.rs:331, 506-532` & `scenarios.rs:153-157`: `pair_not_done` lacks `once_per_pair == false` fallback (`38` `max_fires > 1` scenarios, `0` `once_per_pair: true`) & keys by `PersonId` instead of sorted `cast_key`; `different_sect` rejects rogue NPCs (`39` scenarios). Fix: track repeat `fallback`, key by `cast_key` fallback `PersonId`, allow `sc_id.is_empty()` when `s0` is non-empty (`sc_id == s0`).
- **`RC6-04-P2-06`** `[PRE-EXISTING]` *(Sources: `N09-P2-7`; merged `H09-P2-13`)* — `cast_life/marriages.rs:464, 575-588, 632` clamps `proc_max_couples_per_year = 6` to `MAX_MARRIAGES_PER_SPRING = 3` and draws from caller `session.rng` instead of keyed `GodotPcg32`. Fix: remove the `3` clamp (read `world_generation.json`, default `6`) and use `GodotPcg32::keyed(ctx.seed, &format!("proc_marriage:{}:{}", ctx.year, ctx.season))`.
- **`RC6-04-P2-07`** `[REGRESSION]` *(Source: `N09-P2-8`)* — `cast_life/courtship.rs:117-155, 175-188`: `arc.sect_a`/`arc.sect_b` slug fallback skips `SectId` resolution, and multi-year claim horizon ignores `next_stage.min_year` (`year_wait`). Fix: resolve sect slugs to `SectId` and compute `until = ctx.abs_season + next_wait.max(year_wait.min(24)).max(4) + 2`.
- **`RC6-04-P2-08`** `[REGRESSION]` *(Source: `N09-P2-9`)* — `scripted/mod.rs:372-386` ignores `legacy_summary_{vi,en}` (`25` live fallback events) and omits `{fallback_actor}`/`{original_actor}` substitution on `body_{vi,en}`. Fix: parse `legacy_summary_{vi,en}` into `ScriptedEventDef`, prefer them when `is_legacy && pf_body_*.is_empty()`, and run `sub_legacy` on body strings.
- **`RC6-04-P2-09`** `[PRE-EXISTING]` *(Source: `N09-P2-10`)* — `scripted/mutations.rs:176-194` omits `aged_old = true` (`!is_beast && age >= 0.92 * cur_r_life`) and `bt_fate` cleanup on scripted realm breakthroughs. Fix: check lifespan ratio and remove `extras["bt_fate"]` on `target_r > cur_r`.
- **`RC6-04-P2-10`** `[REGRESSION]` *(Source: `N09-P2-11`)* — `events/{engine,effects_apply,stories}.rs`: per-story `budget_mult` and `items_max` ceilings (authored on all `342/342` live stories; enforced in oracle `event_budget.gd:26,48,116`) are never enforced. Fix: track `stones_granted` and `items_granted` on `StoryInstanceRecord` and enforce caps during story effect resolution.
- **`RC6-04-P2-11`** `[REGRESSION]` *(Source: `H09-P2-8`)* — `events/conditions_custom.rs:191-195` ignores `wanted(payload)` (`value: false`) on `Condition::Custom { cond_type: "has_flag" }` routed from `convert_effects.rs:36,52`. Fix: return `has_flag_active(db, &sid, flag, env.abs_season) == wanted(payload)`.
- **`RC6-04-P2-12`** `[PRE-EXISTING]` *(Source: `H09-P2-9`)* — `events/effects_apply.rs:316-347` `sect_attitude` (`147` live effects) mutates both directions symmetrically instead of oracle one-way `sa.attitude[sb]` (`event_resolver.gd:2529-2547`), drops `npc.sect_id` fallback when `other_sect` is empty, and writes dead `extras["event_attitude"]`. Fix: match oracle one-way `sa.attitude[sb]` with `npc.sect_id` fallback and drop `extras["event_attitude"]`.
- **`RC6-04-P2-13`** `[REGRESSION]` *(Source: `H09-P2-11`)* — `events/effects_world.rs:208-209` `remove_trait_everywhere` misses object-form `{ "id": tr }` entries in `p.traits` (`9` live `remove_trait` effects). Fix: retain where `v.as_str().or_else(|| v.get("id").and_then(Value::as_str)) != Some(tr)`.
- **`RC6-04-P2-14`** `[PRE-EXISTING]` *(Source: `H09-P2-12`)* — `events/conditions_custom.rs:543-552` `eval_items` (`has_item`/`has_item_tag`, `3` live templates) does not exclude `it.lost == Some(true)`. Fix: add `!it.lost.unwrap_or(false)` filter.
- **`RC6-04-P2-15`** `[PRE-EXISTING]` *(Source: `H09-P2-14`)* — `scripted/extra_mutations.rs:217-229` `apply_price_shock_to_markets` pushes to `mk.fields["event_shocks"]` without pruning expired entries. Fix: retain entries with `expires_season >= spec.abs_season` before push.
- **`RC6-04-P2-16`** `[REGRESSION]` *(Source: `N02-05`)* — `data_cache.rs:115-160`, `cast_life/arrivals.rs:227`, `scripted/mod.rs:125`: `GameData::templates_released` is unread, so a cold `install_from_game_data` on a released `GameData` poisons the global `OnceLock` cache with empty narrative tables (`IC-11`). Fix: `if gd.templates_released { return; }` at top of `install_from_game_data`, and fall back to `get_cached_story_data()` in `*_from_gd` helpers when released.

### 4A — P3 (`6`: `2 [REGRESSION]`, `4 [PRE-EXISTING]`)

- **`RC6-04-P3-01`** `[REGRESSION]` *(Sources: `H09-P3-16`; merged downgraded `N09-P1-4`)* — `scripted/world_ops.rs:278-286` vs `scripted/mod.rs:276-334`: latent contradiction when a single branch combines `royal_marriage` and `pact_fallback` (`0` live branches do so today because `swe_geo_19..22` use separate sibling `pact_*` branches selected via `deferred_blocked`). Fix: resolve `sect_a`/`sect_b` before the marriage check and execute war-end/pact on blocked `royal_marriage` when `pact_fallback` applies (or gate `:pact_only` output on committed diplomatic pacts).
- **`RC6-04-P3-02`** `[PRE-EXISTING]` *(Source: `N09-P3-1`)* — `cast_life/living_era.rs:144-158, 236-240`: incomplete `w_world_ledgers["eras"]` schema (colliding `era_id = payload.ev_type`, missing `tier`/`title`/`text`/`start_year`/`end_year`/`people`/`places`/`event_id`) & numeric vs lexicographic apex tie-break (`cmp_lex`).
- **`RC6-04-P3-03`** `[REGRESSION]` *(Source: `N09-P3-2`)* — `events/conditions_custom.rs:407-413, 617-618`: `eval_tie_kind` bypasses `soft_s > 0` for `"enmity"` (matching decayed zero-strength enmity), and numeric `sect_rank_min` maps `0 => 0, 1 => 1` instead of `0 => 1 (ngoai_mon), 1 => 2 (noi_mon)` (live hooks currently use `2 => 6`).
- **`RC6-04-P3-04`** `[PRE-EXISTING]` *(Source: `H09-P3-17`)* — `cast_life/scenario_effects.rs:106-156, 188-204, 318-344`: latent parity gaps (`0` live occurrences today) — `grant_gear` skips unique `named_items` dedup, `sect_relations` `"pact"` leaves stale `truce[dst]`, `ties_add` `"su_do"` skips feud/enmity rejection.
- **`RC6-04-P3-05`** `[PRE-EXISTING]` *(Source: `H09-P3-18`)* — `events/validator.rs:604-619` drops `live.log` for `line_vi` in NPC events; `data_cache.rs:208-216` `merge_snapshot` skips `out.facts` rebuild on partial updates to `items_recipes`/`world_history.people`/`economy.sections`.
- **`RC6-04-P3-06`** `[PRE-EXISTING]` *(Source: `H09-P3-19`)* — `story_facts.rs:607-615`: `is_in_mourning` short-circuits on expired `mourning_until`, shadowing an active `mourning_cd_until`. Fix: take `max(mourning_until, mourning_cd_until) > abs_season`. (Mirror in `sim-world/src/ties/ties_pin.rs:144-149` — see Section 7.)

---

## 5. Disjoint Wave 13 Swarm Partition — Sub-Lane `4B` (`58` Root Causes)

**Owned Paths (strictly disjoint from `4A`)**:
`src/quests/**`, `src/interaction/**`, `src/agency/**`, `src/evergreen/**`, `src/succession.rs`, `tests/wave8_f5_story_parity.rs`, plus new `tests/wave13_4b_*.rs` (+ any new `4B` helper modules under `src/quests/`, `src/interaction/`, `src/agency/`, `src/evergreen/`, `src/succession/`).

### 5B — P0 (`6`: `5 [REGRESSION]`, `1 [PRE-EXISTING]`)

- **`RC6-04-P0-04`** `[PRE-EXISTING]` *(Source: `N10-P0-1`)* — **All `269` authored `"event"` quest stages (across `204/225` templates) are permanently softlocked**
  - **Location**: `src/quests/stages.rs:318, 477-513`, `src/quests/generator.rs:293-305` (companion `sim-session/src/actions/story.rs:223-228`)
  - **Proof**: Live `assets/data/quest_templates.json` has `269` `"event"` stages across `204` templates and **`0/269`** specify `event_id` or `event_tag`. `stage_objective_met` returns `false` for `"event"`, and `on_event_resolved_with_story` requires `want == qid` or `stage_ev_id`/`stage_ev_tag` match. Oracle `quest_service.gd:745` (`trigger_stage_event`) synthesizes a quest-bound event stamped with `quest_id`; v2 lacks `trigger_stage_event` completely.
  - **Fix Spec**: Implement `trigger_stage_event(db, actor_id, quest_id, abs_season)` in `quests/stages.rs` (split into `quests/stage_events.rs`) mirroring `quest_service.gd:745-780` (`IC-05`), validating owner/active/deadline/stage-kind/co-location and storing a `quest_id`-stamped pending event (or resolving directly when auto-passed), and coordinate `sim-session` wiring (`CC-02`).

- **`RC6-04-P0-05`** `[REGRESSION]` *(Sources: `N10-P0-2`; merged `H10-P1-1`)* — **Infinite Evergreen Beast Tide Defense Bounty farming exploit**
  - **Location**: `src/quests/board.rs:146-218`
  - **Proof**: Oracle `quest_generator.gd:171-180` checks `!bt_exclude.has(tid) && !bt_spent.has(format!("{tid}|{def_tag}"))`. `board.rs:167-169` only checks `!offers.iter().any(|o| o.template_id == "evergreen_beast_tide_defense")`, completely ignoring `rec.spent_pairs`, `open_tpls`, and active player defense quests. Players can repeatedly complete and re-accept the 1-season defense bounty for unbounded stones, `tu_vi`, standing, contribution, and instant crisis deletion.
  - **Fix Spec**: Check `rec.spent_pairs` for the canonical defense pair (`evergreen_beast_tide_defense|<def_tag>` aligned with `RC6-04-P2-23`), `open_tpls`, AND whether the player already has an active defense quest for `reg_id` before injecting.

- **`RC6-04-P0-06`** `[REGRESSION]` *(Sources: `N10-P0-3`; merged `H10-P0-2`, `H10-P1-5`)* — **NPC-to-NPC overdue loans corrupt player-facing `attitude` and `interaction_flags`, and `refresh_lender_loan_flags` clobbers multi-borrower state**
  - **Location**: `src/interaction/season_tick.rs:163-196, 212-235`, `src/interaction/verb_loans.rs:47-91`, `src/interaction/verbs.rs:212-235`
  - **Proof**: `season_tick.rs:182-191` runs unconditionally BEFORE `if debtor_is_player`, subtracting `-30` from `lender.attitude` (toward the player!) and stamping `owes_loan`/`owes_loan_overdue` on `lender` when an unrelated NPC defaults to `lender`. Meanwhile `refresh_lender_loan_flags` (`verb_loans.rs:71-90`) filters by a single `(borrower, lender)` pair and overwrites lender-global flags, wiping flags for other overdue borrowers on single repayment/write-off or leaking Borrower A's flags onto Borrower C in `verbs.rs:212-235`.
  - **Fix Spec**: Move `lender.attitude -= overdue_pen` and `refresh_lender_loan_flags` strictly inside `if debtor_is_player`; guard `refresh_lender_loan_flags` (including write-off) to aggregate strictly over loans where `debtor_id == active_player_id`; keep pair-scoped `soft_enmity` for NPC-to-NPC overdue loans; evaluate `owes_loan`/`owes_loan_overdue` `flag_mods` per `(actor_id, npc_id)` pair in `verbs.rs:212-235`.

- **`RC6-04-P0-07`** `[REGRESSION]` *(Source: `N10-P0-4`)* — **`select_ambition_fast_with_travel` skips `cultivate_diligently`, eliminating idle cultivation and triggering continent-wide runaway NPC travel**
  - **Location**: `src/agency/ambition.rs:306-308`, `src/agency/mod.rs:395`
  - **Proof**: Live `assets/data/npc_agency.json:694-705` gives `cultivate_diligently` `base_weight: 7.5, tier_gates: {"0": 1.25, "1": 4.0, "2": 18.0}` (`135.0` at Tier 2) and oracle `npc_agency_engine.gd:1096-1097, 1656-1680` includes it in the live seasonal weighted roulette (`include_fallback = true`). Wave 12's `select_ambition_fast_with_travel` hardcodes `if amb.is_fallback || amb.id == GOAL_CULTIVATE_DILIGENTLY || amb.base_weight <= 0.0 { continue; }`, driving ~0% idle cultivation, breaking zero-byte Tier-2 `agent = None` omission, and triggering continent-wide travel churn.
  - **Fix Spec**: Include `cultivate_diligently` in `select_ambition_fast_with_travel`'s weighted roulette whenever `amb.base_weight > 0.0` and `tier_gate > 0.0` (`IC-08`), retaining `GOAL_CULTIVATE_DILIGENTLY` as fallback when `total_w <= 0.0`.

- **`RC6-04-P0-08`** `[REGRESSION]` *(Sources: `N10-P0-5`; merged `X03-03`)* — **Direct `b.location_id` mutation in `settle_heir_estate_ex` corrupts `WorldDb::by_place` / `by_province` (`db.audit()` fails)**
  - **Location**: `src/succession.rs:547-557`
  - **Proof**: Line `554` executes `b.location_id = heir_loc.clone();` directly inside `db.people.get_mut(bid)`, bypassing `db.set_person_location(...)` so `WorldDb::by_place` and `by_province` leave inherited living spirit beasts indexed at the predecessor's location.
  - **Fix Spec**: Remove `b.location_id = heir_loc.clone();` and call `let _ = db.set_person_location(bid, heir_place_id);` after releasing the mutable borrow (`IC-07`).

- **`RC6-04-P0-09`** `[REGRESSION]` *(Sources: `R6-X04-P0-04`; merged `R6_N20-P0-04`)* — **`co_reside_dao_lu` omits `spouse.home_id` and `extras["co_residing_with"]`, breaking `S8b` relocation and co-residing UI toggle**
  - **Location**: `src/interaction/service.rs:373-417` (companions: `sim-world/src/ties/tie_tick.rs:418-437`, `sim-session/src/actions/story_life.rs:15-43`, `sim-session/src/views/{character,story}.rs`)
  - **Proof**: `co_reside_dao_lu` moves spouse to `actor.location_id` (not `actor.home_id`) and sets only `extras["co_residing"] = true`, leaving `spouse.home_id` unsynced and `extras["co_residing_with"]` absent — so `tie_tick.rs:418-437` never relocates co-residing spouses when the player moves, and `sim-session` views/separate-toggle contradict it.
  - **Fix Spec**: In `interaction/service.rs:373-417`, target `actor.home_id` (fallback `actor.location_id`), sync `spouse.home_id` to match, set BOTH `extras["co_residing"] = true` and `extras["co_residing_with"] = actor_id.to_string()`, and expose `separate_dao_lu(db, actor_id, spouse_id)` clearing both keys and detaching `home_id` (`IC-04`, `CC-03`).

### 5B — P1 (`29`: `18 [REGRESSION]`, `11 [PRE-EXISTING]`)

- **`RC6-04-P1-16`** `[REGRESSION]` *(Sources: `N10-P1-1`; merged `H10-P1-2`)* — **`settle_heir_estate_ex` uses pre-inheritance `heir_abode_grade` (`0`) for `max_plots`, leaks non-inherited planted herbs, and overwrites `destroyed_year`**
  - **Location**: `src/succession.rs:189-201, 255-263, 291-297, 330-375`
  - **Proof**: Live succession calls `settle_heir_estate` before `inherit_abode`, so `heir_abode_grade` is `0` instead of `(prev_grade - 1).max(1)`; reversing order zeroes `old.abode_grade`. Uninherited planted herbs hit `continue;` at `L342` instead of `lost = true`. Disposal loop at `L348-375` fails to skip items with non-null `extras["destroyed_year"]`, overwriting historical destruction metadata.
  - **Fix Spec**: Compute `eff_abode_grade = if abode_inherited { heir_abode_grade.max((prev_grade - 1).max(1)) } else { heir_abode_grade }` for `max_plots`, fall through to `lost = true` disposal for untransferred planted herbs, and skip items with non-null `extras["destroyed_year"]` at `L348`.

- **`RC6-04-P1-17`** `[REGRESSION]` *(Sources: `N10-P1-2`; merged `H10-P1-7`)* — **`on_mission_tick_at` ignores its explicit `_abs_season` parameter and overwrites it from `w_clock`**
  - **Location**: `src/quests/stages.rs:637-657`
  - **Proof**: `_abs_season: i64` is unused; line `657` unconditionally shadows it with `abs_season_of_db(db)`.
  - **Fix Spec**: Rename `_abs_season` -> `abs_season` and delete line `657` (falling back to `abs_season_of_db(db)` only if `abs_season < 0`).

- **`RC6-04-P1-18`** `[PRE-EXISTING]` *(Source: `N10-P1-3`)* — **Quest cash, `tu_vi`, and `reward_standing` (`4` adversary `-5` templates) violate Formula A (`quest_rules.json`)**
  - **Location**: `src/quests/generator.rs:338-348, 617-655`
  - **Proof**: `reward_standing` sums negative `adversary_sect` standing outcomes (`4` live templates) against the player; cash uses `reward_wealth_share`/`tier_frac` (`0.25..2.0 * E_r`) overpaying 2.5x–3.8x vs oracle Formula A (`B = min(reward_mult * I_r * S_plan, cap_mult * E_r)`, `cash_max = floor(0.20 * B)`); `tu_vi` ignores `quest_tu_vi_share = 0.50`, over-granting 2x–4x.
  - **Fix Spec**: Filter `reward_standing` to `role.is_empty() || matches!(role, "player" | "offerer_sect")`; implement Formula A from `quest_rules.json` (`quest_cash_share = 0.20`, `quest_tu_vi_share = 0.50`, `S_plan`, `I_r`, `E_r`).

- **`RC6-04-P1-19`** `[PRE-EXISTING]` *(Source: `N10-P1-4`)* — **All `147` typed rare quest rewards (`98 quest_boon`, `18 tree_point`, `6 insight`, `25 above_cap_item`) collapsed into one generic treasure**
  - **Location**: `src/quests/generator.rs:375`, `src/quests/service.rs:666`, `src/quests/service_deadlines.rs:14-78`
  - **Proof**: Live `quest_templates.json` verified: `98` `quest_boon`, `18` `tree_point`, `6` `insight`, `25` `above_cap_item` (`147` total). `generator.rs:375` strips `rare_reward` to `has_rare_reward: bool`, and `grant_rare_quest_reward` always spawns the highest-rarity `items_treasures` item.
  - **Fix Spec**: Preserve `rare_reward: Option<Value>` on `QuestTemplate`/`QuestOffer`/`QuestRecord` (`IC-09`) and dispatch by `type`: `quest_boon` (cap `quest_gain_cap_w = 48.0`), `tree_point` (cap `quest_tree_point_cap = 3`), `insight` (`has_insight = Some(true)` for Nascent Soul+), and `above_cap_item`.

- **`RC6-04-P1-20`** `[REGRESSION]` *(Sources: `N10-P1-5`; merged `H10-P0-1`)* — **Global quest-template lockout via `spent_pairs` (discarding `fact_id`) and board `cd::<tpl_id>`**
  - **Location**: `src/quests/board.rs:119-146`, `src/quests/service.rs:656-665`, `src/quests/service_deadlines.rs:113, 155, 213`, `src/quests/generator.rs`
  - **Proof**: Board quests have `issuer_id == ""`, so `record_reoffer_cooldown` writes `cd::{tpl_id}` into `w_quest_meta`, which `board.rs:138-145` turns into a global multi-season ban across all boards. Separately, `board.rs:119-133` discards `fact_id` from `spent_pairs` (`"<tpl_id>|<fact_id>"`) and pushes `tpl_id` into `open_tpls`, banning the template permanently on that board.
  - **Fix Spec**: Skip `record_reoffer_cooldown` for `source == "board"` (or key board cooldowns by `place_id:tpl_id`), pass `&rec.spent_pairs` into `QuestOfferParams`, and filter only matching `(tpl.id, fact_id)` pairs inside `generate_offer` (matching oracle `quest_generator.gd:223`).

- **`RC6-04-P1-21`** `[PRE-EXISTING]` *(Source: `N10-P1-6`)* — **Missing alive/location/target validation on `accept_quest` & direct `"offered"` accepts, plus `ask_work` ignores `offers_per_season` (`3`)**
  - **Location**: `src/quests/service.rs:150-198, 215-323`
  - **Proof**: `accept_quest` never checks `actor.alive`, `actor_loc == offer.place_id`, or `offer.target_id` alive; direct `"offered"` accept omits `actor.alive` and `target_id` alive; `ask_work` never enforces `quest_rules.json["offers_per_season"]` (`3`).
  - **Fix Spec**: Validate `actor.alive`, co-location (`place_id`), and living `target_id` on both accept paths; track `offers_count_{abs_season}` in `w_quest_meta` inside `ask_work` capped at `rule_i64("offers_per_season", 3)`.

- **`RC6-04-P1-22`** `[PRE-EXISTING]` *(Source: `N10-P1-7`)* — **Board quests hardcode `sect_id: ""`, skipping holding sect treasury before tapping regional market pools**
  - **Location**: `src/quests/board.rs:226`, `src/quests/service_deadlines.rs:282-320`
  - **Proof**: Oracle `quest_generator.gd:149-155` populates `offerer_sect_id = place.holder` so holding sects fund their settlement's board bounties before `Holder::Pool` is tapped.
  - **Fix Spec**: Resolve `holder_sect` from `db.places[place_id].holder` once in `refresh_place_board` and pass `sect_id: &holder_sect` into `QuestOfferParams`.

- **`RC6-04-P1-23`** `[PRE-EXISTING]` *(Source: `N10-P1-8`)* — **Timed interaction verbs (`7` verbs) never check or deduct `season_time_used` (`vdef.time`)**
  - **Location**: `src/interaction/verbs.rs:1-564` (`vdef.time` has `0` references in `src/interaction/`)
  - **Proof**: Live `npc_interactions.json` defines `time: 0.25` (`teach`, `propose_dual_cultivation`) and `0.10` (`spar`, `challenge`, `counsel`, `counsel_deviation`, `play_go`). Oracle `interaction_service.gd:506-520, 3225` refuses with `"insufficient_focus_time"` when `season_time_used + vdef.time > 1.0 + 1e-6` and increments `season_time_used`.
  - **Fix Spec**: Enforce `actor.season_time_used.unwrap_or(0.0) + vdef.time <= 1.0 + 1e-6` before executing timed verbs and increment `actor.season_time_used` on execution.

- **`RC6-04-P1-24`** `[REGRESSION]` *(Sources: `N10-P1-9`; merged `H10-P2-4`)* — **Broken romance & dual-cultivation eligibility gates: blocks open-sect player leaders/elders & elderly player, skips spouse check on `dual_cultivation` & `charm`**
  - **Location**: `src/interaction/reqs.rs:228-303`
  - **Proof**: `is_high_rank_or_celibate_blocked(db, actor)` and `is_elderly_visage(..., actor)` wrongly ban open-sect player `tong_chu`/elders and elderly players (oracle `interaction_rules.gd:790,832,879` checks high-rank/elderly on target NPC only, celibacy on both). Lines `277-286` end with `&& rt == "romance_eligible"`, making `|| rt == "dual_cultivation_eligible"` dead code and skipping living-spouse checks on `propose_dual_cultivation` and `charm`.
  - **Fix Spec**: Check celibacy-only on `actor` (`IC-10`), high-rank & elderly on `npc` only, drop trailing `&& rt == "romance_eligible"`, and enforce `!are_spouses` living-spouse rejection for `dao_lu`, `charm`, and `dual_cultivation_eligible`.

- **`RC6-04-P1-25`** `[REGRESSION]` *(Source: `N10-P1-10`)* — **Sworn-sibling `favour` (`t.pin["favour"]`) obligations cannot be repaid, and loan repay/write-off never cancels pending `loan_collection` follow-ups**
  - **Location**: `src/interaction/verb_loans.rs:221-260, 359-450`, `src/interaction/season_tick.rs:212-235`
  - **Proof**: `reqs.rs:436-443` accepts sworn-sibling `t.pin["favour"] == actor.id` as an open obligation, yet `check_loan_repay_precond` and `apply_loan_repay` only inspect `w_loans` and `t.debt` (returning `"no_open_obligation"` for every favour). Neither `apply_loan_repay` nor `season_tick.rs` write-off cancels pending `loan_collection` records in `db.event_store.followups` (oracle `interaction_service.gd:1787, 2504`).
  - **Fix Spec**: Handle `t.pin["favour"] == actor.id` in `check_loan_repay_precond` & `apply_loan_repay` (clearing the favour pin and applying attitude/tie update), and add `cancel_loan_followups(db, loan_id, debtor, lender)` called from both `apply_loan_repay` and `season_tick.rs` write-off.

- **`RC6-04-P1-26`** `[REGRESSION]` *(Source: `N10-P1-11`)* — **All `9` permanent deed flags expire after `8` seasons and `clan_invoke_bonus` reads wrong JSON key (`8` vs `4` seasons)**
  - **Location**: `src/interaction/verb_effects.rs:467-512, 599-616`, `src/interaction/season_tick.rs:47-66`
  - **Proof**: Verified in live `npc_interactions.json`: `9` `set_flag` effects (`taught`, `sparred`, `threatened_by` ×2, `charmed`, `tempted`, `grudge`, `challenged`, `counseled_deviation`) omit TTL because they are permanent, yet `verb_effects.rs:472` defaults `ttl` to `8`. `invoke_clan` defines `"duration_seasons": 4`, yet `verb_effects.rs:600` reads nonexistent `"seasons"`, falling back to `8`.
  - **Fix Spec**: Default `set_flag` `ttl` to `-1` (permanent) when `ttl_seasons`/`expires_seasons`/`duration_seasons` are omitted; read `eff.get("duration_seasons").or_else(|| eff.get("seasons")).unwrap_or(4)` in `clan_invoke_bonus`.

- **`RC6-04-P1-27`** `[REGRESSION]` *(Source: `N10-P1-12`)* — **`check_trait_side` fails closed on uninitialized global cache before checking `vdef.source_trait`**
  - **Location**: `src/interaction/reqs.rs:46-75`
  - **Proof**: Line `51-53` returns `false` when `get_cached_story_data()` is `None`, blocking all `19` trait-locked verbs even when `interact_npc_with_gd` is used and `vdef.source_trait` is already held.
  - **Fix Spec**: Check `vdef.source_trait` against `held_trait_ids(p)` unconditionally first; consult `get_cached_story_data()` only to expand `td.opens` when populated.

- **`RC6-04-P1-28`** `[REGRESSION]` *(Source: `N10-P1-13`)* — **Interaction verb effect & clamping parity bugs (`wager_stones`, `charm_tier`, `share_news`/`about`/`ask_history`/`drink_with`, `tempt`, `threaten`)**
  - **Location**: `src/interaction/verb_effects_ext.rs:327, 357-369`, `src/interaction/verb_effects.rs:198-206, 583-590`, `src/interaction/verbs.rs:450-460, 549-555`
  - **Proof**: Live `npc_interactions.json` verified: (1) `wager_stones` clamps `p_win` to `[0.15, 0.85]` instead of `[0.25, 0.75]` and adds `+3 + (-3) = 0` for greedy NPC loss instead of `-3`; (2) `charm_tier` reads nonexistent `eff.get("tier")` (`7`) instead of `base + per_tier * (comely_tier - 1)`; (3) `share_news`/`describe_person`/`ask_history_lore`/`drink_rumour` inject an unauthored `+1` attitude; (4) `tempt` refuse (`amount: -12, righteous_amount: -18`) is clamped to `-10` and ignores `righteous_amount`/`demonic_amount`; (5) `threaten` failure (`result_override = Some("refuse" | "ambush")`) leaves `accepted = true`, returning `reason: ""` instead of `"refused"`.
  - **Fix Spec**: Clamp `wager_stones` to `[0.25, 0.75]` and replace `+att_gain` with `greedy_loss_att` when `won && is_greedy`; compute `charm_tier` from `actor`'s `comely` tier; remove `*delta_att += 1` at `verb_effects.rs:589`; honor `righteous_amount`/`demonic_amount` and exempt `"tempt"` refuse penalties from `att_cap`; set `reason = "refused"` when `result_key` is `"refuse" | "ambush"`.

- **`RC6-04-P1-29`** `[REGRESSION]` *(Sources: `N10-P1-14`; merged `H10-P1-10`)* — **Emergent arc mortality (`compute_loser_fatal_prob`): dead `"escape"` talisman check (`0/12` live), broken injury lookup, and wrong reckless traits**
  - **Location**: `src/agency/arcs_climax.rs:297-356`
  - **Proof**: Live `crafting_talismans.json` has `0/12` IDs containing `"escape"` and all `4` oracle IDs (`than_hanh`, `kim_cuong`, `an_than`, `huyen_thuan_phu`). Lines `338-355` inspect `loser.extras` instead of typed `loser.injured_seasons`/`injured_this_season`. Lines `320-325` check `"bold"`/`"hot_headed"` instead of oracle `"bloodthirsty"`, `"wrathful"`, `"warlike"`.
  - **Fix Spec**: Match `["than_hanh", "kim_cuong", "an_than", "huyen_thuan_phu"]` (checking `template_id` or `template`, excluding `is_phu_bao`/`reserved`), check typed `injured_seasons`/`injured_this_season` plus `extras["severe_injury" | "severely_injured"]`, and add `"bloodthirsty"`, `"wrathful"`, `"warlike"`.

- **`RC6-04-P1-30`** `[PRE-EXISTING]` *(Source: `N10-P1-15`)* — **`agency` travel includes hidden/closed places, tier floor omits Top-50/prodigy/player-tie floors, and `goal_cooldowns` are never written**
  - **Location**: `src/agency/mod.rs:352, 411-432, 510-590`, `src/agency/tier_cadence.rs:25`, `src/agency/tier_sync.rs`
  - **Proof**: `all_places` at `mod.rs:412` never filters `!pl.hidden.unwrap_or(false) && pl.open.unwrap_or(true)`; `TOP_RATING_FLOOR_CUTOFF = 50` is unused, and active prodigies / direct player ties are omitted from `derived_floor_fast`; `apply_eval_state` never writes `amb.cooldown_seasons` to `agent["goal_cooldowns"]`.
  - **Fix Spec**: Filter `all_places` by visible & open; pass Top-50, active prodigy, and player-tie sets into `derived_floor_fast`; persist `goal_cooldowns[goal] = abs_season + amb.cooldown_seasons` when `> 0`.

- **`RC6-04-P1-31`** `[PRE-EXISTING]` *(Sources: `N10-P1-16`; merged `H10-P1-16`)* — **Dynamic Ages GP ranking ignores `gp_entry_hysteresis_margin` (`0.12`) & v1 `gp_exit_season`, and GP demotion blocks demoting landless/elderless Great Sects**
  - **Location**: `src/agency/dynamic_ages.rs:325, 366, 407, 414`, `src/agency/dynamic_ages_gp.rs:94-99`
  - **Proof**: `gp_entry_hysteresis_margin` (`0.12`) is loaded into `DynamicAgesConfig` but never read (`dynamic_ages.rs` has `0` logic reads); `tick_annual_spring` ignores `gp["gp_exit_season"]`; line `407` requires `*members < 45`, preventing demotion of `0`-region / `0`-high-elder Great Sects (oracle `dynamic_ages_engine.gd:2133-2140` uses `high_elders == 0 || regs == 0 || (mems < 45 && high_elders <= 1) || (regs <= 1 && score < dem_thresh * 0.80)`).
  - **Fix Spec**: Implement `_build_top_ranked_with_hysteresis` in `dynamic_ages_gp.rs`, enforce `max(last_shift_yr*4, gp_exit_season)` cooldown, and implement exact oracle demotion disjunction using `high_elders` (`realm_index >= 3`) and `regions_held`.

- **`RC6-04-P1-32`** `[REGRESSION]` *(Sources: `N10-P1-17`; merged `H10-P1-14`)* — **`form_ruin_with_cfg` writes `status = "ruin"` instead of `"ruined"`/`"scarred_landmark"`, and ruin/succession sweeps use unguarded `market_of_region` (detached markets + stranded ruin stashes)**
  - **Location**: `src/agency/dynamic_ages_ruins.rs:216, 260-310`, `src/succession.rs:384-396`
  - **Proof**: Oracle `dynamic_ages_engine.gd:1429-1497` stamps `"ruined"` (or `"scarred_landmark"` when protected as HQ/last market). Both `dynamic_ages_ruins.rs:293` and `succession.rs:390` call `market_of_region` without skipping `detached == true` markets; when no market exists during `ledger_cap` eviction (`dynamic_ages_ruins.rs:263-310`), the ruin row is deleted while its non-zero `stash:ruin:*` balance is permanently stranded.
  - **Fix Spec**: Stamp `"ruined"` (and `"scarred_landmark"` when `is_hq || is_last_mk`), route both sweeps through detached-aware `resolve_market_sect_for_place` with fallback to first active continental market (`IC-02`), and retain ruin rows if `bal > 0.0` and zero active markets exist.

- **`RC6-04-P1-33`** `[REGRESSION]` *(Sources: `N10-P1-18`; merged `H10-P2-13`)* — **`evergreen` prodigy waves leak `ActorClaims` on overlap/expiry and freeze stale era-scaled `next_years` across era shifts**
  - **Location**: `src/evergreen/mod.rs:246-260, 531-546`, `src/evergreen/state.rs:233-242`
  - **Proof**: `clear_active_prodigies` strips `extras["evergreen_prodigy"]` without calling `claims.release(pid, Some(CLAIM_OWNER))`. `next_years` is computed once at `start_year` and never adapts when era or Storyteller multipliers change mid-cycle (oracle `evergreen_world_cycles.gd:278-297`).
  - **Fix Spec**: Pass `claims: &mut ActorClaims` into `clear_active_prodigies` and release `CLAIM_OWNER` claims; recompute due years against current `eff_mult` (or `cycle_index_for_year`).

- **`RC6-04-P1-34`** `[REGRESSION]` *(Source: `H10-P0-3`)* — **`collect_season_stats_and_ht_falls_with_cfg` scans all `ev.people` instead of victim, risking draining a Soul Formation duel winner's estate**
  - **Location**: `src/agency/dynamic_ages_telemetry.rs:388-405`, `src/agency/colocation.rs:291-297`
  - **Proof**: `arc_climax` and `coloc_duel` put both `[winner, loser]` in `ev.people` (and `colocation.rs:294` omits `"winner"`/`"loser"` from `ev.data`). Line `388` iterates every `raw_pid in &ev.people` and treats any `!p.alive && realm_index >= 4` as an `ht_fall` from that duel, diverting full ledger balance even if the winner died from another cause later that season.
  - **Fix Spec**: Emit `"winner"` and `"loser"` in `colocation.rs:294` `ev.data` on lethal duels; in `dynamic_ages_telemetry.rs:388`, resolve victim strictly from `ev.data["loser" | "victim_id" | "dead"]` (falling back to `ev.people` only when `ev.people.len() == 1`).

- **`RC6-04-P1-35`** `[PRE-EXISTING]` *(Source: `H10-P1-3`)* — **`equipped_item_ids` in `succession.rs:594-617` ignores `person.equip_slots`**
  - **Location**: `src/succession.rs:594-617`
  - **Proof**: Only inspects `p.equipped`, dropping items equipped solely in `p.equip_slots` out of priority-1 heirloom protection (contrast `quests/stage_items.rs:10-19`).
  - **Fix Spec**: Append `p.equip_slots.values()` (or reuse `crate::quests::stage_items::is_item_equipped`).

- **`RC6-04-P1-36`** `[REGRESSION]` *(Source: `H10-P1-4`)* — **`inherit_abode` overwrites `places[home_id].qi["abode"]["owner"]` without checking existing ownership**
  - **Location**: `src/succession.rs:737-756`
  - **Proof**: `RC04-P0-11` writes `abode["owner"] = new_pid` unconditionally without verifying existing `owner` is absent/empty or equals `old_pid` (oracle `session_succession.gd:232`).
  - **Fix Spec**: Verify existing `abode.owner` is absent/empty or `== old_pid.to_string()` before transferring abode fields and mutating `places[home_id].qi["abode"]`.

- **`RC6-04-P1-37`** `[REGRESSION]` *(Source: `H10-P1-6`)* — **`ask_work` effect in `interaction/verb_effects.rs:637-680` skips `active_quest_cap()`, skips hostility, forces `source = "person"`, and reports false `ok: true`**
  - **Location**: `src/interaction/verb_effects.rs:637-680`
  - **Proof**: Diverges from `quests/service.rs:252-265`: never checks `active_quest_cap()` (`3`), never checks `attitude <= -30`, hardcodes `source: "person"` even for sect NPCs, and returns `ok: true` with zero offer when `generate_offer` returns `None`.
  - **Fix Spec**: Delegate to shared `quests::service::ask_work` logic enforcing cap, `offers_per_season`, hostility, and `npc_sect`-based `source`, setting `result_override = Some("no_work")` when no offer is produced.

- **`RC6-04-P1-38`** `[REGRESSION]` *(Source: `H10-P1-8`)* — **`avg_world_qi_ratio` ignores typed `pl.density` / `pl.qi["land_density"]` and always returns `1.0` across all `1,536` Y200 places**
  - **Location**: `src/agency/dynamic_ages_telemetry.rs:108-132`
  - **Proof**: Verified on `y200_prestate.json`: `1,536/1,536` places have typed `density` (e.g., `1.798`) and `qi["land_density"]` (`1.838`), while `0/1,536` have `qi["ratio"]` or `qi["density"]`. `avg_world_qi_ratio` returns `1.0`, making `waning_qi` era scoring blind to world qi depletion.
  - **Fix Spec**: Fall back to `pl.density / base` where `base = qi["base_density"].or(qi["land_density"]).or(extras["base_density"])` (matching oracle `dynamic_ages_engine.gd:2861`).

- **`RC6-04-P1-39`** `[REGRESSION]` *(Source: `H10-P1-9`)* — **`tick_annual_spring` double-counts every active Beast Tide / Demonic Incursion**
  - **Location**: `src/agency/dynamic_ages.rs:562-578`
  - **Proof**: A single crisis writes both `w_evergreen_cycles.active_cycles` (`evergreen/mod.rs:438`) and `regions.extras["crisis_pressure"]` (`evergreen/mod.rs:388`); `dynamic_ages.rs:562-578` adds both counts together (`1` crisis = `2`, maxing `demon_tide` score).
  - **Fix Spec**: Deduplicate active crises by `region_id` across `active_cycles` and `regions.extras["crisis_pressure"]`.

- **`RC6-04-P1-40`** `[REGRESSION]` *(Source: `H10-P1-11`)* — **`stage4_spec_for_family` hardcodes `fam.variants.first()`, dropping `75%` of authored arc variants (`v2`–`v4`)**
  - **Location**: `src/agency/arcs.rs:41-56`, `src/agency/arcs_climax.rs:60-85`
  - **Proof**: Live `npc_emergent_arcs.json` has `4` variants on all `8` families (`32` variants, with distinct `lethal_cause`/`tie_effect`, e.g., `extreme_execution` `0.50` vs `vendetta_ambush` `0.28`), and `y200_prestate.json` persists `variant_id` (e.g., `blood_vendetta_v3`). `ArcRecord` omits `variant_id` and `arcs_climax.rs:63` always picks `variants.first()`.
  - **Fix Spec**: Add `pub variant_id: String` to `ArcRecord`, deterministically select a variant at seed time, preserve `variant_id` on load/save, and look up the matching variant in `stage4_spec_for_family`.

- **`RC6-04-P1-41`** `[REGRESSION]` *(Source: `H10-P1-13`)* — **`evergreen/mod.rs` mislabels `demonic_incursion` as `"evergreen_beast_tide"` and leaves `beast_tide_active` untrimmed on defense completion**
  - **Location**: `src/evergreen/mod.rs:113-168, 447-457`
  - **Proof**: Lines `447-457` unconditionally pass `CYCLE_BEAST_TIDE` and `"evergreen_beast_tide"` even when `is_demon == true`. `record_defense_bounty_completed` trims `crisis_pressure`, `active_cycles`, and `evergreen_defense_quest_region_*`, but leaves `flag:world|beast_tide_active` at its original un-trimmed expiry.
  - **Fix Spec**: Branch `ProseComposer` key and event type on `is_demon` (`"demonic_incursion"` / `"evergreen_demonic_incursion"`), and recompute `flag:world|beast_tide_active` expiry from max remaining active tide expiry in `record_defense_bounty_completed`.

- **`RC6-04-P1-42`** `[PRE-EXISTING]` *(Source: `H10-P1-15`)* — **`reqs.rs:492` blocks `trade_curio` natal `confirm:<id>` and `prevalidate_effects` omits `"trade_curio_debt"`**
  - **Location**: `src/interaction/reqs.rs:487-505`, `src/interaction/verb_effects.rs:63-170`, `src/interaction/verb_effects_ext.rs:427-470`
  - **Proof**: `reqs.rs:492` passes `check_natal = true` to `is_item_protected_or_bound`, rejecting `"no_curio"` before `apply_trade_curio_debt` can process `"confirm:<natal_id>"`. `prevalidate_effects` omits `"trade_curio_debt"`, allowing partial mutation on failure.
  - **Fix Spec**: Pass `param` (or `confirm_natal`) into `player_has_giftable` (skipping natal exclusion when `param` starts with `"confirm:"`) and prevalidate `"trade_curio_debt"` inside `prevalidate_effects`.

- **`RC6-04-P1-43`** `[PRE-EXISTING]` *(Source: `X03-17`)* — **Storyteller dial `w_storyteller_rules["arc_tempo_mult"]` is never read by `sim-story`**
  - **Location**: `src/agency/arcs.rs:285-305`
  - **Proof**: Zero references to `arc_tempo_mult` across `v2/crates/sim-story/src/`. Oracle `npc_arc_engine.gd:326, 348, 944, 1461` multiplies stage advance probability and soft-pivot rate by `arc_tempo_mult` (`tranquil_era = 0.85`, `turbulent_age = 1.5`, `cataclysmic_chaos = 2.2`).
  - **Fix Spec**: Read `w_storyteller_rules["arc_tempo_mult"]` (`clamp(0.5, 2.5)`, default `1.0`) in `arcs.rs` and scale stage advance (`clamp(0.0, 0.95)`) accordingly (`IC-12`).

- **`RC6-04-P1-44`** `[PRE-EXISTING]` *(Source: `N10-P2-4`, upgraded to P1 by Y200 proof)* — **`w_npc_arcs` schema mismatch drops all `70/70` Y200 active emergent arcs on load, caps organic seeding at `1`/season, and omits `STATE_IN_ARC`**
  - **Location**: `src/agency/arcs.rs:39, 240-470`, `src/agency/arcs_climax.rs:478-545`
  - **Proof**: Verified on `y200_prestate.json`: `w_npc_arcs` stores **`70` active arcs** under `"active"` (no `"arcs"` key) with schema `{arc_id, family, variant_id, stage, state, roles: {lead_a, lead_b}, stage_entered_season, ...}`. `arcs_climax.rs:481` reads only `"arcs"` with `{id, lead_a, lead_b, stage_started_season}`, dropping `100%` of Y200 arcs. Organic seeding caps at `1`/season instead of `max_new_arcs_per_season = 6` / `arc_warmup_cap = 10` (`npc_emergent_arcs.json`), and never sets `agent["state"] = STATE_IN_ARC`.
  - **Fix Spec**: Load from `w_npc_arcs["active"]` (fallback `"arcs"`), parse both v1/Y200 (`arc_id`, `roles.lead_a/b`, `stage_entered_season`, `variant_id`) and legacy v2 shapes, write canonical `"active"` (`IC-12`), loop organic seeding up to `max_new_arcs_per_season` / `arc_warmup_cap`, and sync `agent["state"] = STATE_IN_ARC` on open/close.

### 5B — P2 (`14`: `4 [REGRESSION]`, `10 [PRE-EXISTING]`)

- **`RC6-04-P2-17`** `[PRE-EXISTING]` *(Source: `N10-P2-1`)* — `quests/generator.rs:583-587` & `stages.rs:256-267`: `deliver` stages ignore `target_slot == "target_person"` (`10` live templates) and deliver items back to `issuer_id`. Fix: set `s.target_id = target_id` for `"deliver"` when `target_slot` is non-empty, and prefer stage `target_id` over `issuer_id` in `consume_deliver_requirement`.
- **`RC6-04-P2-18`** `[REGRESSION]` *(Source: `N10-P2-2`)* — `quests/service_deadlines.rs:116-198`: `"orphaned"` quests abandoned/expired incur failure attitude penalty and `16`-season cooldown instead of penalty-free `"dropped"` (`reoffer_cooldown_dropped = 8`). Fix: branch on `status == "orphaned"` before mutating status.
- **`RC6-04-P2-19`** `[REGRESSION]` *(Sources: `N10-P2-3`; merged `H10-P0-4`, `H10-P1-12`)* — `quests/board.rs:32-44, 250-308`: unchecked `4 - leads.len()` underflow (live `max = 1`), hostile (`attitude <= -30`) & hidden-place contact leaks, schema/TTL drift (`contact_id`/`major_contact`/`+8` vs oracle `contact_npc_id`/`major_rumor_lead`/`+4`, lowest-PID bias), and hardcoded `has_board` place kinds (`fortress`/`hub` vs `quest_rules.json["board_place_kinds"]`). Fix: use `4usize.saturating_sub(leads.len())`, filter hostile/hidden, pick via keyed RNG, align oracle schema & `+4` TTL, read `board_place_kinds` from config.
- **`RC6-04-P2-20`** `[PRE-EXISTING]` *(Source: `N10-P2-5`)* — `succession.rs:364, 412-418, 505-540`: hardcodes `heir_holder = Holder::Npc(new_pid)` without checking `db.ledger.player_id() == Some(new_pid)` and gathers predecessor beasts only from `old.beasts` (missing stray `owner_id == old_pid` beasts). Fix: resolve `heir_holder` via `player_id()` and union `old.beasts` with living owned beasts.
- **`RC6-04-P2-21`** `[PRE-EXISTING]` *(Sources: `N10-P2-6`; merged `H10-P2-14`)* — `tests/wave8_f5_story_parity.rs:146-661`: strips `"stages"`, dead `let _ = resolve_choice;`, empty-market succession, zero regression coverage for P0/P1 paths. Fix: clean up dead statement and add real-data tests in `wave8_f5_story_parity.rs` + `tests/wave13_4b_*.rs` (Section 6).
- **`RC6-04-P2-22`** `[PRE-EXISTING]` *(Source: `H10-P2-1`)* — `interaction/service.rs:135, 162-295`: allows empty `location_id` interactions (`!a_loc.is_empty() && !n_loc.is_empty()`), and typed `InteractionVerb` variants bypass 36-verb season limits, cooldowns, trait hooks, and Formula B gift curves. Fix: reject empty locations and route typed variants through `exec_verb_from_data` when `npc_interactions` is cached.
- **`RC6-04-P2-23`** `[REGRESSION]` *(Source: `H10-P2-3`)* — `quests/board.rs:171-173, 214` vs `evergreen/mod.rs:444`: `evergreen_beast_tide_defense` stores `fact_id: "defense:{reg_id}"` instead of the active defense flag's `"tag"` (`"evergreen_defense_{reg_id}"`), and evicts `offers[0]` even on same-season non-rotating refresh. Fix: read `tag` from `evergreen_defense_quest_region_{reg_id}` flag payload and avoid evicting slot `0` when already injected/same season.
- **`RC6-04-P2-24`** `[REGRESSION]` *(Source: `H10-P2-5`)* — `interaction/verb_loans.rs:209-214, 287-292` & `verb_effects_ext.rs:302-307`: invalid/negative/`NaN` `param` strings silently coerce to max loan/wager cap. Fix: reject non-empty unparseable/non-finite/`<= 0.0` `param` (except `"loan"` sentinel on `"help"`) with `"invalid_amount"`.
- **`RC6-04-P2-25`** `[PRE-EXISTING]` *(Source: `H10-P2-6`)* — `interaction/verb_loans.rs:248-255, 403-415, 569-585`: tie-debt repayment ignores `debt_s > 0` decay check (allowing direct repayment of decayed debts), and `teachable_manuals` scans layer `names` for bare ASCII element slugs instead of typed manual metadata. Fix: check `sim_world::ties::debt_s > 0` and inspect `cp_opt` element metadata.
- **`RC6-04-P2-26`** `[PRE-EXISTING]` *(Source: `H10-P2-8`)* — `agency/arcs_climax.rs:455-465`: `has_pending_ket_nghia_tie` only inspects top-level `obj["a"]`/`obj["b"]`, missing `payload.a`/`payload.b` shape. Fix: fall back to `obj.get("payload").and_then(|p| p.get("a"|"b"))`.
- **`RC6-04-P2-27`** `[PRE-EXISTING]` *(Source: `H10-P2-9`)* — `agency/dynamic_ages_gp.rs:47-69`: `apply_gp_demotion` assigns `lord_id = fallback_lord` without checking that `fallback_lord` is an existing active `"great"` sect. Fix: validate target sect exists, is `"active"`, and `kind == Some("great")`.
- **`RC6-04-P2-28`** `[PRE-EXISTING]` *(Source: `H10-P2-10`)* — `agency/dynamic_ages_ruins.rs:133, 163-167, 180, 416-430`: omits `.max(0.0)` on `balance(&src_holder)`, seeds `ruin_seq` from `ruins.len()` (collision risk on v1 saves post-pruning), and `resolve_ruin_delve` skips checking `salvage_eligible == true` before `from_pool` salvage (oracle `dynamic_ages_engine.gd:1673` checks `salvage_eligible` and falls back to nearest active market, keeping salvage repeatable per v1). Fix: add `.max(0.0)`, initialize `ruin_seq` from max existing numeric suffix, and gate pool salvage on `salvage_eligible == true`.
- **`RC6-04-P2-29`** `[PRE-EXISTING]` *(Source: `H10-P2-11`)* — `agency/travel.rs:12-83` & `config_loader.rs:41`: `TravelCostMatrix` hardcodes speeds/Euclidean distance (ignoring `travel_rules.json`, roads, Beast Tides) and `config_loader.rs` hardcodes `max_encounters_per_season = max_coloc_per_place * 4`. Fix: load speeds from `travel_rules.json` (fallback defaults) and configure encounter cap from data.
- **`RC6-04-P2-30`** `[PRE-EXISTING]` *(Source: `H10-P2-12`)* — `agency/milestones.rs:301-327`: resolves milestones instantaneously in 1 tick without `milestone_dur_min..max` (`3..6`) or `ActorClaims` locking (note: refreshing `last_notable_season` upon milestone completion matches oracle `npc_milestones.gd:2389,2696`, so keep that refresh on completion once multi-season duration is modeled).

### 5B — P3 (`9`: `1 [REGRESSION]`, `8 [PRE-EXISTING]`)

- **`RC6-04-P3-07`** `[REGRESSION]` *(Source: `H10-P2-2`, calibrated to P3)* — `quests/generator.rs:410-415, 592`: `board_ok` runs even when `!strict_source`, and fallback `reach` stage sets `target_realm = Some(params.applicant_realm + 1)` without `.min(4)` (`0` live templates affected today). Fix: gate `board_ok` on `strict_source` and clamp `target_realm` to `<= 4`.
- **`RC6-04-P3-08`** `[PRE-EXISTING]` *(Source: `H10-P3-1`)* — `evergreen/state.rs:169-176, 200-228`: `save_state` omits syncing `last_champion_id` back to `cycles.grand_gathering.previous_winner`.
- **`RC6-04-P3-09`** `[PRE-EXISTING]` *(Source: `H10-P3-2`)* — `interaction/dialogue_voice.rs:537-546`: unresolved `late_dao_lu`/`late_spouse` falls back to raw entity ID (`"p42"`). Fix: return `""` when raw string parses as `PersonId`.
- **`RC6-04-P3-10`** `[PRE-EXISTING]` *(Source: `H10-P3-3`)* — `agency/colocation.rs:242, 291-297`: passes ambiguous `"soft"` instead of `"soft_friend"` and omits `"upset"` in `coloc_duel` event `data`.
- **`RC6-04-P3-11`** `[PRE-EXISTING]` *(Source: `H10-P3-4`)* — `agency/dynamic_ages_ruins.rs:565-618`: `fold_series_slice` assumes equal column lengths on legacy saves missing `high_bt_4s`. Fix: left-pad shorter columns to `years.len()` before folding.
- **`RC6-04-P3-12`** `[PRE-EXISTING]` *(Source: `H10-P3-5`)* — `agency/arcs.rs:289-294`: replaces magic `0.30` sentinel with explicit `base_advance_override: Option<f64>`.
- **`RC6-04-P3-13`** `[PRE-EXISTING]` *(Source: `H10-P3-6`)* — `agency/arcs.rs:409-413`: forced-arc partner picker always picks lowest `PersonId` globally. Fix: prefer co-located/same-region/tied partner via keyed RNG.
- **`RC6-04-P3-14`** `[PRE-EXISTING]` *(Source: `H10-P3-7`)* — `agency/dynamic_ages_telemetry.rs:199-207`: `sect_can_promote_to_gp` allows vacant `leader_id` to promote, contradicting oracle `dynamic_ages_engine.gd:2054-2058` (`if lid != ""`). Fix: fail closed when `leader_id` is empty/absent.
- **`RC6-04-P3-15`** `[PRE-EXISTING]` *(Source: `H10-P3-8`)* — `interaction/season_tick.rs:231-242`: deceased loan write-off enqueues `"repay"` tie op (oracle `interaction_service.gd:2500-2505` relies on `S8b` `"death"` cleanup instead of `"repay"`). Fix: drop misleading `"repay"` enqueue on dead-actor write-off.

---

## 6. Mandatory Regression Test Spec (All `9` P0 + All `44` P1 = `53` Mandatory Tests)

Every P0 and P1 root cause MUST ship with a deterministic automated regression test asserting the exact pre-fix failure mode now passes (`db.audit().is_ok()` and `db.ledger_gap().abs() < 1e-5` on every stateful test).

### 6.1 Sub-Lane `4A` Tests (`18` Tests — `tests/story_engine_events.rs` & `tests/story_engine_stories.rs` or new `tests/wave13_4a_regressions.rs`)

| RC ID | Test Function Name | Target File | Exact Deterministic Setup & Assertions |
|---|---|---|---|
| `RC6-04-P0-01` | `w13_4a_abs_season_clock_parity` | `tests/story_engine_events.rs` | Call `sim_world::economy::s1_begin_season(&mut db, 1205, 1, 4821)` (plus Y200-style `{"season": 4808}` and relative `{"year": 1205, "season": 1}`). Assert `abs_season_of_db(&db) == 4821`, active mourning (`mourning_until = 4830`) blocks `can_pair_marry` & `can_pair_dao_lu`, timed romance flag (`expires = 4825`) stays active, and `materialize_event` `show_conditions` evaluates at Year `1205`. |
| `RC6-04-P0-02` | `w13_4a_omitted_source_lt_and_mercy_conservation` | `tests/story_engine_events.rs` | Seed market `mk:s1` (`Pool("s1") = 500`, `Stash("s1") = 200`, floor `100`), player `300`, NPC `200`. Resolve omitted-source positive `linh_thach_budget`, omitted-source negative `stone_cost`, negative `EventEffect::StonesDelta`, and `choose_mercy(..., cost_stones: 40.0, grant: true)`. Assert `Pool`/`Stash`/`Npc` exact deltas, `0` net mint/burn, and `db.ledger_gap().abs() < 1e-5`. |
| `RC6-04-P0-03` | `w13_4a_dao_lu_authored_bijection_and_single_memory` | `tests/story_engine_stories.rs` | Marry two ordinary non-notable NPCs via `tick_s8_marriages` + authored courtship + `OfferDaoLu`, then flush `S8b_ties`. Assert `dao_lu` tie exists in `db.ties`, `spouse_id`/`marital_status == "married"` biject, `"dao_lu_bond"` memory count on each spouse is **exactly `1`** (no duplicate), and `can_pair_marry_ex` / `can_pair_dao_lu_ex` reject `past_su_do`/`past_ket_nghia` pairs. |
| `RC6-04-P1-01` | `w13_4a_war_scenario_requires_sect_war_s0` | `tests/story_engine_stories.rs` | Seed 2 warring sects (`s1`, `s2`) and 2 peaceful sects (`s3`, `s4`) with cast actors in `s3`/`s4`; run a `requires_sect_war: true` scenario with `slots[0].war_side == ""` and `slots[1].war_side == "same"`. Assert peaceful `s3`/`s4` actors are NEVER picked; warring `s1` actors match. |
| `RC6-04-P1-02` | `w13_4a_scenario_regions_only_constrains_slot0` | `tests/story_engine_stories.rs` | Seed scenario with `regions: [1]`, `same_region: false`, actor 0 in region `1` and actor 1 in region `2`. Assert `resolve_scenario_actors` matches `(a0, a1)` (and rejects when actor 0 is in region `2`). |
| `RC6-04-P1-03` | `w13_4a_evade_check_ignores_raw_than_hon` | `tests/story_engine_events.rs` | Create unequipped cultivator with `thien_phu.than_hon = 90.0`, `stat = "than_hon"` vs `difficulty = 90.0` (or low stat `30.0` vs `difficulty = 80.0`, `evade = true`, `stealth_per_point = 0.01`). Roll 200 seeds and assert pass rate matches `base + (val - diff)*0.01` (~`0.05..0.15`), NOT pinned at `0.95`. |
| `RC6-04-P1-04` | `w13_4a_natal_sync_pauses_on_slot_overflow` | `tests/story_engine_stories.rs` | Give living Core Formation NPC a natal artifact pushed out of active equipment slots (overflow) and run `tick_s8_natal_sync`. Assert `natal_paused == Some(true)` and `natal_base_seasons` accumulates elapsed seasons; restore slot and assert unpause sets `natal_paused == Some(false)` and `natal_anchor_season == Some(abs_season)`. |
| `RC6-04-P1-05` | `w13_4a_scenario_grant_traits_temporary_default` | `tests/story_engine_stories.rs` | Execute scenario outcome with `grant_traits: [{"trait": "cold_toxin", "actor_idx": 0}]` (no `permanent` key) at `abs_season = 4800`. Assert `p.traits` does NOT gain `"cold_toxin"` and `p.npc_traits.gained` has `{id: "cold_toxin", expires: 4840, authored: false}`; assert explicit `"permanent": true` sets `expires: -1, authored: true`. |
| `RC6-04-P1-06` | `w13_4a_cast_life_restricts_to_featured_roster` | `tests/story_engine_stories.rs` | Seed `50` non-featured background `cast_key` females + `2` featured females (`featured_cast`) with `or_pool_refill_below: 16`. Assert refill triggers and autonomous scenario pools exclude non-featured background cast. |
| `RC6-04-P1-07` | `w13_4a_event_tu_vi_uses_step_plan` | `tests/story_engine_events.rs` | Grant large `EventEffect::TuViDelta` and `tu_vi_budget` exceeding current level/stage cost to a Luyện Khí actor. Assert `level` / `stage` climb, `level_peak` & `tree_points` increase, and overflow clamps at realm bottleneck with `extras["at_bottleneck"] == true`. |
| `RC6-04-P1-08` | `w13_4a_plan_herb_grants_aged_breakthrough_herb` | `tests/story_engine_events.rs` | Run `plan_herb` for Luyện Khí actor missing a main herb (`min_age = 40`) and an elemental herb. Assert granted `ItemRecord.age >= Some(41.0)` (or required potency age `<= 500.0`) and `missing_breakthrough_herb` no longer reports that ingredient missing. |
| `RC6-04-P1-09` | `w13_4a_raise_hook_queues_when_engine_busy` | `tests/story_engine_events.rs` | Set `engine.busy = true`, call `raise_hook_with_engine(..., "on_breakthrough", ...)`. Assert `db.event_store.queue` holds a `PRIO_HOOK` `"hook"` entry; clear `engine.busy = false` and call `drain_queue`, asserting the hook event delivers. |
| `RC6-04-P1-10` | `w13_4a_enqueue_story_tie_preserves_kin_pin` | `tests/story_engine_stories.rs` | Fire timed arrival with `ties_add: [{"other": ..., "kind": "kin"}]` and flush `S8b_ties`. Assert `has_pin(db, a, b, "kin") == true` and `can_pair_marry(db, a, b, None) == false`. |
| `RC6-04-P1-11` | `w13_4a_scripted_claims_persist_same_season` | `tests/story_engine_stories.rs` | Fire a scripted event on actor `p1` in `S8_scripted`; assert `claims.is_claimed(p1, None)` AND `w_npc_arcs.actor_claims["p1"]["ref_id"]` remain active during the same season (blocking `S8_cast_life`), and verify a pre-existing persisted `actor_claims` entry causes `S8_scripted` to defer (`Busy`). |
| `RC6-04-P1-12` | `w13_4a_story_anchor_other_vs_stage_cameo` | `tests/story_engine_stories.rs` | Run a story stage whose `srec.scopes["other"] = p2` while stage binds cameo `p3` (and a second test with stage `npc = mode: "none"`), resolving `{"type": "tie_add", "npc": "other", "kind": "friend", "delta": 26}`. Assert tie op targets `(p2, player)`, NEVER `p3` or dropped. |
| `RC6-04-P1-13` | `w13_4a_grant_event_item_per_realm_caps_and_herb_element` | `tests/story_engine_events.rs` | Load real `events_budgets.json`; at `luyen_khi` grant `cong_phap` (`tier_offset: 0`), `herb` (`element: "hoa"`), `talisman` (`qty: 5`), and `treasure`. Assert `cong_phap.tier <= 1`, granted herb has `"hoa"` element, `talisman.qty <= 2`, and `treasure` respects `per_realm.luyen_khi.treasures`. |
| `RC6-04-P1-14` | `w13_4a_bind_npc_rolls_back_orphan_on_gate_fail` | `tests/story_engine_events.rs` | Roll a pulse/hook/NPC template with `npc.mode = "new"` whose post-bind condition fails (or choices filter to empty). Assert `db.people.len()` and `db.ledger` holder count are unchanged after rejection (`db.audit().is_ok()`). |
| `RC6-04-P1-15` | `w13_4a_season_match_cache_reads_ref_id` | `tests/story_engine_stories.rs` | Insert `w_npc_arcs.actor_claims["p2"] = {"owner": "cast_life", "ref_id": "cast_life:sc_1", "until_season": 4810}`. Build `SeasonMatchCache` at `4800` and assert `is_persisted_claimed(p2, "cast_life:sc_1") == false` while `is_persisted_claimed(p2, "cast_life:sc_2") == true`. |

### 6.2 Sub-Lane `4B` Tests (`35` Tests — `tests/wave13_4b_quests.rs`, `tests/wave13_4b_interaction.rs`, `tests/wave13_4b_agency_evergreen.rs`, `tests/wave13_4b_succession.rs`)

| RC ID | Test Function Name | Target File | Exact Deterministic Setup & Assertions |
|---|---|---|---|
| `RC6-04-P0-04` | `w13_4b_quest_event_stage_completes_end_to_end` | `tests/wave13_4b_quests.rs` | Accept real `qt_errand_patrol_duty` from `quest_templates.json` WITHOUT removing `stages`, advance stage 0, call `trigger_stage_event` at stage 1 (`kind == "event"`), resolve pending event via `on_event_resolved(..., Some(&qid))`, and assert quest reaches `"completed"`. |
| `RC6-04-P0-05` | `w13_4b_evergreen_defense_bounty_not_farmable` | `tests/wave13_4b_quests.rs` | Activate `evergreen_defense_quest_region_r1`, refresh board, accept & complete `evergreen_beast_tide_defense`, refresh board again while crisis flag is still active. Assert `evergreen_beast_tide_defense` is NOT re-posted and `spent_pairs` blocks it. |
| `RC6-04-P0-06` | `w13_4b_npc_to_npc_overdue_loan_preserves_player_attitude` | `tests/wave13_4b_interaction.rs` | Seed NPC-to-NPC overdue loan (`p2 -> p3`, player `p1` uninvolved) + separate multi-borrower loans (`p1 -> p3`, `p4 -> p3`). Tick `tick_s8_interaction`. Assert `p3.attitude` toward `p1` is UNCHANGED, `p3.interaction_flags["owes_loan_overdue"]` is NOT set from `p2`, and `soft_enmity(p3, p2)` IS enqueued. Verify repaying `p4` never clears `p1`'s `owes_loan` flag. |
| `RC6-04-P0-07` | `w13_4b_tier2_ambition_selects_cultivate_diligently` | `tests/wave13_4b_agency_evergreen.rs` | Load live `npc_agency.json` ambitions; evaluate `200` Tier-2 cultivators via `tick_s8_3_agency`. Assert `> 60%` pick `cultivate_diligently` and clear `person.agent = None` (zero-byte idle omission). |
| `RC6-04-P0-08` | `w13_4b_succession_beast_transfer_keeps_by_place_audit_clean` | `tests/wave13_4b_succession.rs` | Place predecessor `p1` + living beast `p9` at `l1`, heir `p2` at `l2`. Run `settle_heir_estate(&mut db, p1, p2)`. Assert `db.audit().is_ok()`, `p9` is in `by_place[l2]` and absent from `by_place[l1]`. |
| `RC6-04-P0-09` | `w13_4b_co_reside_syncs_home_id_and_co_residing_with` | `tests/wave13_4b_interaction.rs` | Call `co_reside_dao_lu` for married `(p1, p2)` where `p1.home_id = Some("l3")`, `p1.location_id = Some("l1")`. Assert `p2.home_id == Some("l3")`, `p2.extras["co_residing"] == true`, `p2.extras["co_residing_with"] == "p1"`, and `separate_dao_lu` clears both and detaches `p2.home_id`. |
| `RC6-04-P1-16` | `w13_4b_succession_planted_herbs_both_orders_and_destroyed_year` | `tests/wave13_4b_succession.rs` | Give predecessor grade-3 abode with `3` planted herbs and `1` historical item with `destroyed_year: 1180`; heir has grade `0`. Test BOTH `settle_heir_estate` -> `inherit_abode` and `inherit_abode` -> `settle_heir_estate` (or `settle_heir_estate_ex`). Assert planted herbs transfer up to grade-2 plot cap, overflow herbs are marked `lost = true`, and historical `destroyed_year: 1180` is untouched. |
| `RC6-04-P1-17` | `w13_4b_mission_tick_at_honors_explicit_abs_season` | `tests/wave13_4b_quests.rs` | Leave `w_clock = None` (or at `4800`), call `on_mission_tick_at(&mut db, p1, &qid, 4805)` then `on_mission_tick_at(&mut db, p1, &qid, 4806)` on a 2-season mission. Assert both ticks succeed (no false `mission_already_worked_this_season`), while repeating `4806` refuses. |
| `RC6-04-P1-18` | `w13_4b_quest_formula_a_rewards_and_standing` | `tests/wave13_4b_quests.rs` | Generate offers from live `quest_templates.json` + `quest_rules.json` (including an `adversary_sect` `-5` standing template and a Legendary quest). Assert `reward_standing >= 0.0`, `reward_stones <= floor(0.20 * B)`, and `reward_tu_vi <= 0.50 * tv_b`. |
| `RC6-04-P1-19` | `w13_4b_rare_quest_rewards_all_four_kinds` | `tests/wave13_4b_quests.rs` | Complete 4 quests carrying `quest_boon`, `tree_point`, `insight` (at Nascent Soul), and `above_cap_item`. Assert `quest_boon` stat cap (`48.0`), `tree_points` increment (cap `3`), `p.has_insight == Some(true)`, and `above_cap_item` spawns rarity `<= realm_cap + 1`. |
| `RC6-04-P1-20` | `w13_4b_spent_pairs_and_board_cd_no_global_lockout` | `tests/wave13_4b_quests.rs` | Complete board quest `(tpl_A, fact_1)` at `l1`. Assert `l2`'s board CAN still roll `tpl_A` (no global `cd::tpl_A`), and `l1`'s board CAN roll `(tpl_A, fact_2)` while rejecting `(tpl_A, fact_1)`. |
| `RC6-04-P1-21` | `w13_4b_accept_quest_guards_and_ask_work_season_cap` | `tests/wave13_4b_quests.rs` | Assert `accept_quest` & direct `"offered"` accept refuse dead actor, wrong place, and dead target; call `ask_work` 4 times in one season and assert the 4th returns `None` (`offers_per_season = 3`). |
| `RC6-04-P1-22` | `w13_4b_board_quest_pays_from_holding_sect_before_pool` | `tests/wave13_4b_quests.rs` | Place `l1` held by sect `s1` (`Holder::Sect(s1) = 1000`, `Holder::Pool("s1") = 1000`). Refresh board, accept & complete regular board quest. Assert `Holder::Sect(s1)` pays first (`Pool` untouched) and `db.ledger_gap().abs() < 1e-5`. |
| `RC6-04-P1-23` | `w13_4b_timed_verbs_enforce_season_time_used` | `tests/wave13_4b_interaction.rs` | Execute `teach` (`time: 0.25`) 4 times in one season; assert `season_time_used` reaches `1.0` and a 5th timed verb (`spar`, `0.10`) refuses with `"insufficient_focus_time"`. |
| `RC6-04-P1-24` | `w13_4b_romance_open_sect_leader_and_dual_cult_spouse_gate` | `tests/wave13_4b_interaction.rs` | Make player `tong_chu` of an `"open"` sect (`age` elderly): assert `dao_lu`/`charm` with eligible NPC succeeds. Marry player to `p2` and attempt `propose_dual_cultivation` / `charm` with non-spouse `p3`: assert refused with `"already_has_dao_lu"`. |
| `RC6-04-P1-25` | `w13_4b_favour_repay_and_cancel_loan_followups` | `tests/wave13_4b_interaction.rs` | Seed tie with `pin["favour"] = "p1"`: assert `repay_obligation` succeeds and clears favour. Seed overdue `w_loans` + pending `loan_collection` followup: assert BOTH `apply_loan_repay` and deceased write-off remove the followup from `db.event_store.followups`. |
| `RC6-04-P1-26` | `w13_4b_permanent_deed_flags_and_clan_invoke_4s` | `tests/wave13_4b_interaction.rs` | Execute `threaten` (`threatened_by`) and `invoke_clan` (`duration_seasons: 4`) at `abs_season = 4800`. Advance `10` seasons via `tick_s8_interaction`. Assert `threatened_by` persists (`expires = -1`), while `clan_invoked` expires at `4804` (NOT `4808`). |
| `RC6-04-P1-27` | `w13_4b_trait_verb_works_without_global_cache` | `tests/wave13_4b_interaction.rs` | On a clean test with `source_trait` present on actor, invoke `check_trait_side` / `interact_npc_with_gd` without pre-calling `install_from_game_data` (or test `check_trait_side` directly with `source_trait`). Assert trait verb passes. |
| `RC6-04-P1-28` | `w13_4b_interaction_verb_parity_wager_charm_news_tempt_threaten` | `tests/wave13_4b_interaction.rs` | Assert: (a) greedy NPC losing `wager` gets `-3` net attitude (`0` is wrong) and `p_win` clamps to `[0.25, 0.75]`; (b) `charm_tier` scales by `comely` tier (`4 + 2*(tier-1)`); (c) `news`/`about` add `0` attitude; (d) `tempt` refuse on righteous NPC applies `-18` (not clamped to `-10`); (e) failed `threaten` returns `reason == "refused"`. |
| `RC6-04-P1-29` | `w13_4b_arc_mortality_talisman_typed_injury_reckless` | `tests/wave13_4b_agency_evergreen.rs` | Test `compute_loser_fatal_prob` with: (a) `than_hanh` talisman -> `+0.25` escape reduction; (b) typed `injured_seasons = Some(2)` (empty `extras`) -> `-0.15` escape penalty; (c) `"bloodthirsty"` trait -> `-0.15` escape penalty. |
| `RC6-04-P1-30` | `w13_4b_agency_skips_hidden_places_and_writes_cooldowns` | `tests/wave13_4b_agency_evergreen.rs` | Mark `l2` `hidden = Some(true)` and `l3` `open = Some(false)`: assert `tick_s8_3_agency` never routes travel to `l2`/`l3`. Verify Top-50 / prodigy / player-tie NPCs hold floor tier `<= 1`, and goals with `cooldown_seasons > 0` write `agent["goal_cooldowns"][goal]`. |
| `RC6-04-P1-31` | `w13_4b_dynamic_ages_gp_hysteresis_and_demotion_disjunction` | `tests/wave13_4b_agency_evergreen.rs` | Test challenger at `1.05x` rank-6 score blocked by `+12%` hysteresis (`1.15x` succeeds); test `gp_exit_season` blocks early re-entry; test `0`-region / `0`-elder Great Sect with `60` disciples (`>= 45`) demotes after sustain years. |
| `RC6-04-P1-32` | `w13_4b_ruin_status_ruined_and_detached_market_sweep` | `tests/wave13_4b_agency_evergreen.rs` | Form ruin on normal place -> assert `extras["status"] == "ruined"`; form ruin on active HQ -> `"scarred_landmark"`. Mark regional market `detached = true` and active fallback `mk:s2`; trigger `ledger_cap` eviction and `settle_heir_estate` tax sweep -> assert funds land in `Pool("s2")`, `0` stranded on detached pool, `db.ledger_gap().abs() < 1e-5`. |
| `RC6-04-P1-33` | `w13_4b_evergreen_prodigy_releases_claims_and_era_cadence` | `tests/wave13_4b_agency_evergreen.rs` | Fire forced `prodigy_wave` #1 claiming `p2`, then forced `prodigy_wave` #2; assert `claims.is_claimed(p2, None) == false`. Verify era shift from `1.0` -> `2.0` `crisis_mult` shortens remaining wait without waiting for stale cached `next_years`. |
| `RC6-04-P1-34` | `w13_4b_ht_fall_uses_victim_not_winner` | `tests/wave13_4b_agency_evergreen.rs` | Seed lethal `arc_climax` and `coloc_duel` between Soul Formation `p1` (winner) and `p2` (loser); then kill `p1` naturally in the same season. Run `collect_season_stats_and_ht_falls_with_cfg`. Assert ONLY `p2` forms an `ht_fall` ruin (`p1`'s balance is untouched). |
| `RC6-04-P1-35` | `w13_4b_succession_protects_equip_slots_as_heirlooms` | `tests/wave13_4b_succession.rs` | Equip `3` artifacts exclusively via `p.equip_slots` (with `p.equipped = None`) plus `8` misc items; run `settle_heir_estate`. Assert all `3` `equip_slots` artifacts inherit as priority-1 heirlooms (`heirlooms_moved == 3`). |
| `RC6-04-P1-36` | `w13_4b_inherit_abode_verifies_place_owner` | `tests/wave13_4b_succession.rs` | Point `old_pid.home_id` at `l1` whose `qi["abode"]["owner"] == "p99"` (another NPC). Call `inherit_abode(db, old_pid, new_pid)`. Assert returns `0` and `l1.qi["abode"]["owner"]` remains `"p99"`. |
| `RC6-04-P1-37` | `w13_4b_dialogue_ask_work_enforces_cap_and_sect_source` | `tests/wave13_4b_interaction.rs` | Fill `3` active quests and invoke dialogue `"work"` verb on a sect NPC -> assert refused/no new offer. With `0` active quests, invoke `"work"` on sect NPC -> assert stored offer has `source == "sect"`; with empty template pool -> assert `result_override == "no_work"`. |
| `RC6-04-P1-38` | `w13_4b_avg_world_qi_ratio_reads_typed_density` | `tests/wave13_4b_agency_evergreen.rs` | Populate places with Y200 shape (`pl.density = Some(0.9)`, `pl.qi = {"land_density": 1.8}` and no `qi["ratio"]`). Assert `avg_world_qi_ratio(&db)` is `~0.50` (not `1.0`) and `waning_qi` score rises accordingly. |
| `RC6-04-P1-39` | `w13_4b_dynamic_ages_dedupes_active_crises_by_region` | `tests/wave13_4b_agency_evergreen.rs` | Trigger 1 `beast_tide` in `r1` (populating both `active_cycles` and `r1.extras["crisis_pressure"]`). Run `tick_annual_spring` and assert crisis count fed to era scoring is `1` (not `2`). |
| `RC6-04-P1-40` | `w13_4b_arc_persists_and_uses_selected_variant_id` | `tests/wave13_4b_agency_evergreen.rs` | Seed `blood_vendetta` arc with `variant_id = "blood_vendetta_v2"` (`extreme_execution`, `0.50` fatal base) and verify `stage4_spec_for_family` resolves `v2`'s `lethal_cause` rather than `v1`'s `vendetta_ambush`. |
| `RC6-04-P1-41` | `w13_4b_demonic_incursion_label_and_trim_beast_tide_flag` | `tests/wave13_4b_agency_evergreen.rs` | Trigger forced `demonic_incursion` in `r1`: assert logged event has `event_type == Some("evergreen_demonic_incursion")`. Call `record_defense_bounty_completed(&mut db, "r1", abs_season)`: assert `flag:world|beast_tide_active` expiry shrinks to match `new_exp`. |
| `RC6-04-P1-42` | `w13_4b_trade_curio_natal_confirm_and_prevalidation` | `tests/wave13_4b_interaction.rs` | Give actor ONLY a rarity-3 natal item `i5`: invoke `trade_curio` without confirm -> `"natal_confirm_required"` with `0` side-effects; invoke with `param = "confirm:i5"` -> succeeds and transfers `i5`. |
| `RC6-04-P1-43` | `w13_4b_arc_engine_honors_storyteller_arc_tempo_mult` | `tests/wave13_4b_agency_evergreen.rs` | Seed identical active arcs under `arc_tempo_mult = 0.5` vs `2.5` across `100` deterministic seeds; assert high `arc_tempo_mult` advances significantly more arcs than low `arc_tempo_mult`. |
| `RC6-04-P1-44` | `w13_4b_arc_engine_loads_y200_active_schema_and_warmup_cap` | `tests/wave13_4b_agency_evergreen.rs` | Seed `w_npc_arcs["active"]` with Y200-shaped records (`arc_id`, `variant_id`, `roles.{lead_a,lead_b}`, `stage_entered_season`). Run `tick_season_precollected`: assert all active records load, step, set `agent["state"] = STATE_IN_ARC`, persist back to `"active"`, and organic seeding admits `> 1` arc/season when below warmup cap. |

---

## 7. Cross-Crate Handoffs (Non-`sim-story` Items)

These items touch `sim-story` seams but live in other crates. Wave 13 `4A`/`4B` MUST NOT edit files outside `v2/crates/sim-story/**`.

| Handoff ID | Target Crate / Lane | Source Finding(s) | Exact Required Change in Target Crate |
|---|---|---|---|
| **CC-01** | `sim-world` (`RC6_03`) | `RC6-04-P0-03`, `RC6-04-P3-06` | (1) `v2/crates/sim-world/src/ties/tie_parse.rs:144-165` & `ties_pin.rs:114-135`: parse `"allow_vow_break"` on `TieOp::Pinned` and bypass `has_celibacy_or_widow_vow` when `allow_vow_break == true`. (2) `ties_pin.rs:144-149`: take `max(mourning_until, mourning_cd_until) > season` matching `RC6-04-P3-06`. |
| **CC-02** | `sim-session` (`RC6_05`) | `RC6-04-P0-04` (`N10-P0-1`) | `v2/crates/sim-session/src/actions/story.rs:223-228` & quest action dispatch: wire `"event"` quest stage activation to call `sim_story::quests::stages::trigger_stage_event` and forward `pending["quest_id"]` into `on_event_resolved` on choice resolution. |
| **CC-03** | `sim-session` (`RC6_05`) & `apps/web` (`RC6_06`) | `RC6-04-P0-09` (`X04-P0-04`, `N20-P0-04`) | `v2/crates/sim-session/src/actions/story_life.rs:33-36`: on `enable = false`, call `sim_story::interaction::service::separate_dao_lu` (clearing `co_residing`, removing `co_residing_with`, detaching `home_id`). `views/character.rs:205-220` & `views/story.rs:630-642`: read explicit `extras["co_residing"]` / `co_residing_with` instead of raw `location_id == location_id`. |
| **CC-04** | `sim-session` (`RC6_05`) | `X03-13` (non-`sim-story` reader) | `v2/crates/sim-session/src/actions/turn_cult_manuals.rs:274`: read typed `it.adapted_copy.or_else(|| it.extras.get("adapted_copy").and_then(Value::as_bool))` (matching `sim-story/src/interaction/verb_effects_ext.rs:124` canonical typed write). |
| **CC-05** | `sim-session` (`RC6_05`) & `sim-state` (`RC6_02`) | `X03-19` (cache key) | `v2/crates/sim-session/src/ticker/mod.rs:582-586` & `WorldDb::upsert_place`: add monotonic `places_tile_epoch` to invalidate `cached_travel_matrix_sig` when `cave_abode_npc::place_or_recycle_ruin` recycles a ruin `PlaceId` in place (`sim-story/src/agency/travel.rs` builds cleanly from `db`). |
| **CC-06** | `sim-world` (`RC6_03`) | `X03-22` (pruning) | `v2/crates/sim-world/src/pruning/mod.rs:247`: add `"issuer_id"` and `"player_id"` to active-quest protected person keys (matching `sim-story/src/quests/service.rs`). |
| **CC-07** | `sim-session` (`RC6_05`) | `RC6-04-P2-16` (`N02-05`) | `v2/crates/sim-session/src/god_mode/ops_world.rs:101-119`: remove emptied `gd.story_events`/`gd.events_templates` fallback after `attach_game_data` sets `templates_released = true`, reading `TemplateLibrary` / `sim_story::data_cache` instead. |

---

## 8. Tight-LOC Split Watchlist (`<= 780` Rust Hard Ceiling)

All `74` files currently pass `<= 780` LOC, LF endings (`0` CRLF), `0` unapproved `#[allow]`, and `0` clippy deny-lint violations. The following files have `< 130` lines of headroom and are touched by Wave 13 root causes; **MUST SPLIT** files will breach `780` LOC if edited in place.

| Priority | Lane | File | Current LOC | Headroom | Touched By | Mandatory Split Plan |
|---|---|---|---:|---:|---|---|
| **MUST SPLIT** | `4A` | `src/cast_life/marriages.rs` | **768** | `12` | `P0-03`, `P2-06` | Extract `src/cast_life/marriages_rules.rs` (`can_pair_marry*`, celibacy/kin/past-tie helpers) from `tick_s8_marriages`. |
| **MUST SPLIT** | `4A` | `src/events/engine.rs` | **762** | `18` | `P1-09`, `P1-12`, `P2-10` | Extract `src/events/engine_queue.rs` (`drain_queue`, `"hook"` dispatch, followup enqueueing). |
| **MUST SPLIT** | `4B` | `src/succession.rs` | **761** | `19` | `P0-08`, `P1-16`, `P1-32`, `P1-35`, `P1-36`, `P2-20` | Split into `src/succession/mod.rs` + `src/succession/estate.rs` + `src/succession/abode.rs` (preserving public re-exports in `succession::*`). |
| **MUST SPLIT** | `4A` | `src/events/resolver.rs` | **759** | `21` | `P0-02`, `P0-03`, `P1-03`, `P1-07`, `P1-12`, `P2-02` | Extract `src/events/resolver_checks.rs` (`evaluate_check` + stealth/flee stat bonus lookup) and `apply_tu_vi_delta` into `effects_world.rs`. |
| **MUST SPLIT** | `4B` | `src/agency/dynamic_ages.rs` | **738** | `42` | `P1-31`, `P1-39` | Move GP ranking hysteresis & demotion evaluation into `src/agency/dynamic_ages_gp.rs` (`154` LOC -> ~`260` LOC). |
| **MUST SPLIT** | `4B` | `src/interaction/verb_loans.rs` | **734** | `46` | `P0-06`, `P1-25`, `P2-24`, `P2-25` | Extract `src/interaction/verb_manuals.rs` (`teachable_manuals`, `trait_weight_min`, `gift_delta_formula_b`) so `verb_loans.rs` owns loans/favours/followups cleanly. |
| **MUST SPLIT** | `4B` | `src/quests/service.rs` | **727** | `53` | `P1-19`, `P1-20`, `P1-21` | Move `ask_work` / `offers_per_season` and `offer_to_fields` helpers into `src/quests/service_deadlines.rs` (`350` LOC) or new `src/quests/service_offers.rs`. |
| **MUST SPLIT** | `4B` | `src/quests/stages.rs` | **721** | `59` | `P0-04`, `P1-17`, `P2-17` | Extract `src/quests/stage_events.rs` (`trigger_stage_event`, `on_event_resolved*`, `build_stage_event_pending`). |
| **MUST SPLIT** | `4B` | `src/quests/generator.rs` | **700** | `80` | `P0-04`, `P1-18`, `P1-19`, `P1-20`, `P2-17`, `P3-07` | Extract `src/quests/rewards.rs` (Formula A cash/`tu_vi`/standing & rare-reward payload conversion). |
| **WATCH** | `4A` | `src/story_facts.rs` | **721** | `59` | `P0-01`, `P0-03`, `P3-06` | Keep under `750` LOC; if exceeded, split clock/mourning/visage helpers into `src/story_facts_clock.rs`. |
| **WATCH** | `4A` | `src/cast_life/scenario_match.rs` | **715** | `65` | `P1-01`, `P1-02`, `P2-05` | Keep under `755` LOC; if exceeded, move `ParsedSlot` parsing into `scenario_match_cache.rs` (`116` LOC). |
| **WATCH** | `4B` | `src/interaction/verb_effects.rs` | **697** | `83` | `P1-26`, `P1-28`, `P1-37`, `P1-42` | Move `prevalidate_effects` into `src/interaction/verb_prevalidate.rs` before adding `trade_curio_debt` & `ask_work` delegation. |
| **WATCH** | `4A` | `src/events/pulse.rs` | **694** | `86` | `P1-09`, `P1-14` | Keep under `750` LOC; move hook-queue enqueue helper into `pulse_hooks.rs` (`144` LOC). |
| **WATCH** | `4A` | `src/events/conditions_custom.rs` | **691** | `89` | `P2-11`, `P2-14`, `P3-03` | Small targeted edits (~15 LOC net); safe. |
| **WATCH** | `4A` | `src/cast_life/arrivals.rs` | **684** | `96` | `P1-06`, `P2-04`, `P2-16` | Keep under `750` LOC; `cast_life/convert.rs` (`264` LOC) can absorb `authored_rank` mapping. |
| **WATCH** | `4A` | `src/events/effects_apply.rs` | **680** | `100` | `P1-07`, `P1-08`, `P2-01`, `P2-10`, `P2-12` | Move `apply_tu_vi_delta` and typed `grant_trait` helper into `effects_world.rs` (`460` LOC) to keep `effects_apply.rs <= 710`. |
| **WATCH** | `4B` | `src/agency/mod.rs` | **670** | `110` | `P0-07`, `P1-30` | Keep under `730` LOC; move Top-50/prodigy/player-tie floor collectors into `tier_cadence.rs` (`367` LOC). |
| **WATCH** | `4B` | `src/agency/arcs.rs` | **668** | `112` | `P1-40`, `P1-43`, `P1-44`, `P3-12`, `P3-13` | Move Y200/`"active"` serde & `STATE_IN_ARC` helpers into `src/agency/arcs_store.rs` so `arcs.rs` and `arcs_climax.rs` (`578` LOC) stay `<= 700`. |
| **WATCH** | `4B` | `tests/wave8_f5_story_parity.rs` | **661** | `119` | `P2-21` | Put new Wave 13 4B tests in 4 dedicated files (`tests/wave13_4b_{quests,interaction,agency_evergreen,succession}.rs`) rather than growing `wave8_f5_story_parity.rs` past `780`. |
| **WATCH** | `4B` | `src/evergreen/state.rs` | **652** | `128` | `P1-33`, `P3-08` | Minor edits (~15 LOC net); safe. |
| **WATCH** | `4A` | `src/events/validator.rs` | **650** | `130` | `P1-14`, `P3-05` | Minor edits (~20 LOC net); safe. |

---

## 9. Complete Raw-Input Traceability Index (`126/126`)

| Raw ID | Disposition | Target RC / FP | Raw ID | Disposition | Target RC / FP |
|---|---|---|---|---|---|
| `N09-P0-1` | Root Cause | `RC6-04-P0-01` | `N10-P1-14` | Root Cause | `RC6-04-P1-29` |
| `N09-P0-2` | Root Cause | `RC6-04-P0-02` | `N10-P1-15` | Root Cause | `RC6-04-P1-30` |
| `N09-P0-3` | Root Cause | `RC6-04-P0-03` | `N10-P1-16` | Root Cause | `RC6-04-P1-31` |
| `N09-P1-1` | Root Cause | `RC6-04-P1-01` | `N10-P1-17` | Root Cause | `RC6-04-P1-32` |
| `N09-P1-2` | Root Cause | `RC6-04-P1-02` | `N10-P1-18` | Root Cause | `RC6-04-P1-33` |
| `N09-P1-3` | Root Cause | `RC6-04-P1-03` | `N10-P2-1` | Root Cause | `RC6-04-P2-17` |
| `N09-P1-4` | Merged (P1->P3) | `RC6-04-P3-01` | `N10-P2-2` | Root Cause | `RC6-04-P2-18` |
| `N09-P1-5` | Root Cause | `RC6-04-P1-04` | `N10-P2-3` | Root Cause | `RC6-04-P2-19` |
| `N09-P1-6` | Root Cause | `RC6-04-P1-05` | `N10-P2-4` | Root Cause (P2->P1) | `RC6-04-P1-44` |
| `N09-P1-7` | Root Cause | `RC6-04-P1-06` | `N10-P2-5` | Root Cause | `RC6-04-P2-20` |
| `N09-P1-8` | Root Cause | `RC6-04-P1-07` | `N10-P2-6` | Root Cause | `RC6-04-P2-21` |
| `N09-P1-9` | Root Cause | `RC6-04-P1-08` | `H10-P0-1` | Merged (P0->P1) | `RC6-04-P1-20` |
| `N09-P1-10` | Root Cause | `RC6-04-P1-09` | `H10-P0-2` | Duplicate | `RC6-04-P0-06` |
| `N09-P1-11` | Root Cause | `RC6-04-P1-10` | `H10-P0-3` | Root Cause (P0->P1) | `RC6-04-P1-34` |
| `N09-P1-12` | Root Cause | `RC6-04-P1-11` | `H10-P0-4` | Merged (P0->P2) | `RC6-04-P2-19` |
| `N09-P1-13` | Root Cause | `RC6-04-P1-12` | `H10-P1-1` | Duplicate | `RC6-04-P0-05` |
| `N09-P2-1` | Root Cause | `RC6-04-P2-01` | `H10-P1-2` | Duplicate | `RC6-04-P1-16` |
| `N09-P2-2` | Root Cause | `RC6-04-P2-02` | `H10-P1-3` | Root Cause | `RC6-04-P1-35` |
| `N09-P2-3` | Root Cause | `RC6-04-P2-03` | `H10-P1-4` | Root Cause | `RC6-04-P1-36` |
| `N09-P2-4` | Merged (P2->P1) | `RC6-04-P1-13` | `H10-P1-5` | Duplicate | `RC6-04-P0-06` |
| `N09-P2-5` | Root Cause | `RC6-04-P2-04` | `H10-P1-6` | Root Cause | `RC6-04-P1-37` |
| `N09-P2-6` | Root Cause | `RC6-04-P2-05` | `H10-P1-7` | Duplicate | `RC6-04-P1-17` |
| `N09-P2-7` | Root Cause | `RC6-04-P2-06` | `H10-P1-8` | Root Cause | `RC6-04-P1-38` |
| `N09-P2-8` | Root Cause | `RC6-04-P2-07` | `H10-P1-9` | Root Cause | `RC6-04-P1-39` |
| `N09-P2-9` | Root Cause | `RC6-04-P2-08` | `H10-P1-10` | Duplicate | `RC6-04-P1-29` |
| `N09-P2-10` | Root Cause | `RC6-04-P2-09` | `H10-P1-11` | Root Cause | `RC6-04-P1-40` |
| `N09-P2-11` | Root Cause | `RC6-04-P2-10` | `H10-P1-12` | Duplicate | `RC6-04-P2-19` |
| `N09-P3-1` | Root Cause | `RC6-04-P3-02` | `H10-P1-13` | Root Cause | `RC6-04-P1-41` |
| `N09-P3-2` | Root Cause | `RC6-04-P3-03` | `H10-P1-14` | Duplicate | `RC6-04-P1-32` |
| `H09-P0-1` | Duplicate | `RC6-04-P0-01` | `H10-P1-15` | Root Cause | `RC6-04-P1-42` |
| `H09-P0-2` | Duplicate | `RC6-04-P0-02` | `H10-P1-16` | Duplicate | `RC6-04-P1-31` |
| `H09-P1-3` | Duplicate | `RC6-04-P1-08` | `H10-P2-1` | Root Cause | `RC6-04-P2-22` |
| `H09-P1-4` | Root Cause | `RC6-04-P1-13` | `H10-P2-2` | Root Cause (P2->P3) | `RC6-04-P3-07` |
| `H09-P1-5` | Duplicate | `RC6-04-P1-04` | `H10-P2-3` | Root Cause | `RC6-04-P2-23` |
| `H09-P1-6` | Duplicate (P1->P0) | `RC6-04-P0-03` | `H10-P2-4` | Duplicate | `RC6-04-P1-24` |
| `H09-P1-7` | Root Cause | `RC6-04-P1-14` | `H10-P2-5` | Root Cause | `RC6-04-P2-24` |
| `H09-P2-8` | Root Cause | `RC6-04-P2-11` | `H10-P2-6` | Root Cause | `RC6-04-P2-25` |
| `H09-P2-9` | Root Cause | `RC6-04-P2-12` | `H10-P2-7` | False Positive | `FP-01` |
| `H09-P2-10` | Duplicate (P2->P1) | `RC6-04-P1-15` | `H10-P2-8` | Root Cause | `RC6-04-P2-26` |
| `H09-P2-11` | Root Cause | `RC6-04-P2-13` | `H10-P2-9` | Root Cause | `RC6-04-P2-27` |
| `H09-P2-12` | Root Cause | `RC6-04-P2-14` | `H10-P2-10` | Root Cause | `RC6-04-P2-28` |
| `H09-P2-13` | Duplicate | `RC6-04-P2-06` | `H10-P2-11` | Root Cause | `RC6-04-P2-29` |
| `H09-P2-14` | Root Cause | `RC6-04-P2-15` | `H10-P2-12` | Root Cause | `RC6-04-P2-30` |
| `H09-P3-15` | Duplicate (P3->P1) | `RC6-04-P1-12` | `H10-P2-13` | Duplicate | `RC6-04-P1-33` |
| `H09-P3-16` | Root Cause | `RC6-04-P3-01` | `H10-P2-14` | Duplicate | `RC6-04-P2-21` |
| `H09-P3-17` | Root Cause | `RC6-04-P3-04` | `H10-P3-1` | Root Cause | `RC6-04-P3-08` |
| `H09-P3-18` | Root Cause | `RC6-04-P3-05` | `H10-P3-2` | Root Cause | `RC6-04-P3-09` |
| `H09-P3-19` | Root Cause | `RC6-04-P3-06` | `H10-P3-3` | Root Cause | `RC6-04-P3-10` |
| `N10-P0-1` | Root Cause | `RC6-04-P0-04` | `H10-P3-4` | Root Cause | `RC6-04-P3-11` |
| `N10-P0-2` | Root Cause | `RC6-04-P0-05` | `H10-P3-5` | Root Cause | `RC6-04-P3-12` |
| `N10-P0-3` | Root Cause | `RC6-04-P0-06` | `H10-P3-6` | Root Cause | `RC6-04-P3-13` |
| `N10-P0-4` | Root Cause | `RC6-04-P0-07` | `H10-P3-7` | Root Cause | `RC6-04-P3-14` |
| `N10-P0-5` | Root Cause | `RC6-04-P0-08` | `H10-P3-8` | Root Cause | `RC6-04-P3-15` |
| `N10-P1-1` | Root Cause | `RC6-04-P1-16` | `X03-01` | Duplicate | `RC6-04-P0-01` |
| `N10-P1-2` | Root Cause | `RC6-04-P1-17` | `X03-03` | Duplicate | `RC6-04-P0-08` |
| `N10-P1-3` | Root Cause | `RC6-04-P1-18` | `X03-14` | Root Cause | `RC6-04-P1-15` |
| `N10-P1-4` | Root Cause | `RC6-04-P1-19` | `X03-17` | Root Cause | `RC6-04-P1-43` |
| `N10-P1-5` | Root Cause | `RC6-04-P1-20` | `R6-X04-P0-04` | Root Cause | `RC6-04-P0-09` |
| `N10-P1-6` | Root Cause | `RC6-04-P1-21` | `R6-N02-05` | Root Cause | `RC6-04-P2-16` |
| `N10-P1-7` | Root Cause | `RC6-04-P1-22` | `R6_N20-P0-04` | Duplicate | `RC6-04-P0-09` |
| `N10-P1-8` | Root Cause | `RC6-04-P1-23` | | | |
| `N10-P1-9` | Root Cause | `RC6-04-P1-24` | | | |
| `N10-P1-10` | Root Cause | `RC6-04-P1-25` | | | |
| `N10-P1-11` | Root Cause | `RC6-04-P1-26` | | | |
| `N10-P1-12` | Root Cause | `RC6-04-P1-27` | | | |
| `N10-P1-13` | Root Cause | `RC6-04-P1-28` | | | |
