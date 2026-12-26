# Round 5 Root-Cause Consolidation — Lane RC5_04 (`sim-story`)

RAW_INPUT: P0=21 P1=47 P2=37 P3=21
ROOT_CAUSES: P0=17 P1=32 P2=30 P3=18 FALSE_POSITIVES=1 DUPLICATES_MERGED=28

> **Scope**: Direct interrogation of all `sim-story` findings from `R5_N09.md`, `R5_H09.md`, `R5_N10.md`, `R5_H10.md`, and cross-cutting `sim-story` items from `R5_X03.md`, `R5_N02.md`, and `R5_N20.md` against live `v2/crates/sim-story/`, sibling crate definitions (`sim-data`, `sim-state`, `sim-world`, `sim-rules`, `sim-session`), live `assets/data/*.json`, `v2/tests/sim-oracle-tests/fixtures/y200_prestate.json`, and the v1 GDScript oracle (`C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\`).
> **Conservation Check**: `97` unique verified root causes + `1` rejected false positive + `28` merged duplicates = `126` raw `sim-story`-owned inputs (`P0=21, P1=47, P2=37, P3=21`). Non-`sim-story` items from cross-cutting reports are routed in [Cross-Crate Handoffs](#cross-crate-handoffs).

---

## Executive Summary & Wave 12 Partition

### Raw Input Accounting (`sim-story`-Owned Findings)

| Input Report | P0 | P1 | P2 | P3 | Total | Notes |
|---|---:|---:|---:|---:|---:|---|
| `R5_N09.md` | 2 | 12 | 7 | 3 | 24 | Primary (`events`, `scripted`, `cast_life`, `data_cache`, `story_facts`) |
| `R5_H09.md` | 0 | 8 | 11 | 6 | 25 | Primary (`events`, `scripted`, `cast_life`, `data_cache`, `story_facts`) |
| `R5_N10.md` | 10 | 12 | 9 | 4 | 35 | Primary (`quests`, `interaction`, `agency`, `evergreen`, `succession`) |
| `R5_H10.md` | 2 | 8 | 9 | 6 | 25 | Primary (`quests`, `interaction`, `agency`, `evergreen`, `succession`) |
| `R5_X03.md` | 4 | 4 | 1 | 2 | 11 | `P0-04..07`, `P1-01,03,11,13`, `P2-09`, `P3-03,04` (other items in Handoffs) |
| `R5_N02.md` | 2 | 3 | 0 | 0 | 5 | `P0-3,P0-4`, `P1-2,P1-3,P1-4` (`P1-1` rooted in `sim-data` -> Handoffs) |
| `R5_N20.md` | 1 | 0 | 0 | 0 | 1 | `P0-01` (`quests/service.rs` half; `sim-session/views/story.rs` -> Handoffs) |
| **Total** | **21** | **47** | **37** | **21** | **126** | **97 RCs + 1 FP + 28 Merged Duplicates** |

### Disjoint Wave 12 Sub-Lane Partition

| Sub-Lane | Owned Paths (`v2/crates/sim-story/`) | P0 | P1 | P2 | P3 | Total RCs |
|---|---|---:|---:|---:|---:|---:|
| **`4A`** | `src/events/*`, `src/scripted/*`, `src/cast_life/*`, `src/data_cache.rs`, `src/story_facts.rs`, `src/lib.rs`, `tests/story_engine_*.rs` | 4 | 19 | 16 | 9 | **48** |
| **`4B`** | `src/quests/*`, `src/interaction/*`, `src/agency/*`, `src/evergreen/*`, `src/succession.rs`, `tests/wave8_f5_story_parity.rs` | 13 | 13 | 14 | 9 | **49** |
| **Total** | **Zero overlapping writable files between `4A` and `4B`** | **17** | **32** | **30** | **18** | **97** |

> **Cross-Lane Contract Note**: `4B`'s `RC504-P0-13` calls the already-public `crate::story_facts::abs_season_of_db(db)` (`story_facts.rs:549`, fixed by `4A` in `RC504-P0-03`). `4B`'s `RC504-P1-27` fixes `quests/generator.rs:default_templates()`, unblocking `tests/story_engine_stories.rs:122-124` without `4B` touching `4A`'s test file. Any new `4B` integration tests should go in `tests/wave8_f5_story_parity.rs` (or a new `tests/wave12_4b_*.rs`) so `4A` and `4B` remain 100% file-disjoint.

### Severity Reclassifications & Newly Exposed Defects

- **Upgraded P1 -> P0**: `H10:P1-01` (`quests/stages.rs` `"mk:mk:<sid>"`) + `H10:P1-02` (`dynamic_ages_ruins.rs` + `succession.rs` `"pool:mk:<sid>"`) -> **`RC504-P0-15`** (`4B`), matching `RC504-P0-04` (`4A`) because both silently black-hole linh thạch into nonexistent ledger pools and break quest/ruin/estate conservation.
- **Upgraded P2 -> P1**: `N10:P2-06` merged into **`RC504-P1-24`** (`4B`, alongside `H10:P1-03`) — succession marks auction-consigned items `lost = true` and transfers planted herbs without abode/bound/plot-cap guards.
- **Upgraded P3 -> P1**: `N10:P3-01` merged into **`RC504-P1-28`** (`4B`, alongside `H10:P1-06`) — empty `fact_id` poisons board `spent_pairs` as `"{tpl_id}|"` on every completed quest.
- **Downgraded P1 -> P2**:
  - `H09:R5-H09-05` -> **`RC504-P2-01`** (`4A`): `events/engine.rs:241-247` drops `on_scope_death` transition events; live `assets/data/events_stories.json` has `111` `""`, `6` `"fail"`, and `0` stage-ID death transitions (latent until content authors one).
  - `H10:P1-05` -> merged with `N10:P2-02` into **`RC504-P2-18`** (`4B`): `assets/data/quest_templates.json` has only `2` `reach` stages, both using `target_level` (`0` live uses of `target_stage`/`target_stat`).
- **Newly Exposed Defects (discovered during interrogation, folded into parent RCs)**:
  1. `interaction/verb_effects.rs:127` (`gift_cnt_*`), `interaction/verbs.rs:420` (`greet_cnt_*`), and `interaction/verbs.rs:449` (`talk_cnt_*`) all write `kind: "var"` with `expires_season: Some(...)`; `EventStore::expire_flags` (`sim-state/src/events.rs:60`) skips `kind != "flag"`, so all three leak forever (folded into **`RC504-P2-29`**).
  2. `events/convert_effects.rs:76` only routes `"other_purse" | "sect" | "commons"` to `"linh_thach_routed"`, omitting `"victim"` (78 live positive effects) and `"stash"` (26 live positive effects) (folded into **`RC504-P1-01`**).
  3. `events/convert.rs:433` (`is_dao_lu_effect_val`) only checks `ty == "tie_add"`, missing `ty == "tie_strengthen"` with `kind == "dao_lu"` (folded into **`RC504-P1-06`**).
  4. Corrected type spec from `N10:P1-02`: `ItemRecord.charges` is `Option<f64>` (`records_entities_item_sect.rs:98`), NOT `Option<i64>`, and `reserved`/`shelf_protected` are `Option<bool>` (`:126-127`) (fixed in **`RC504-P1-21`**).

### Repo Hygiene & `<= 780` LOC Guardrails

All 69 files in `v2/crates/sim-story` currently satisfy `<= 780` LOC, `0` CRLF endings, and `0` `#[allow(...)]` attributes. Wave 12 implementers **must keep every file `<= 780` LOC and add zero unapproved `#[allow(...)]`**. The following high-water files must extract helper submodules *before* adding logic:

| Sub-Lane | File (`v2/crates/sim-story/`) | Live LOC | Headroom | Required Extraction Plan |
|---|---|---:|---:|---|
| `4A` | `src/scripted/mod.rs` | 776 | 4 | Split `pact_fallback` / actor-resolution helpers into `src/scripted/actors.rs` |
| `4A` | `src/events/conditions_custom.rs` | 774 | 6 | Move breakthrough-herb helper into `src/events/conditions_items.rs` (or trim dead branches) |
| `4A` | `src/events/resolver.rs` | 771 | 9 | Extract mercy-choice / routed-LT / tie-dispatch helpers into `src/events/effects_apply.rs` or `effects_world.rs` |
| `4A` | `src/cast_life/courtship.rs` | 739 | 41 | Split `leave_sect` / `apply_courtship_ties` into `src/cast_life/courtship_ops.rs` |
| `4A` | `src/events/pulse.rs` | 727 | 53 | Extract `raise_hook_with_engine` dry-run validation into `src/events/pulse_hooks.rs` |
| `4A` | `src/events/engine.rs` | 689 | 91 | Keep edits compact; extract queue hygiene if >740 |
| `4A` | `src/events/effects_apply.rs` | 674 | 106 | Watch LOC when adding conserved LT routing |
| `4B` | `src/agency/mod.rs` | 772 | 8 | Split tier-decay / travel sync into `src/agency/tier_sync.rs` |
| `4B` | `src/interaction/service.rs` | 747 | 33 | Split seasonal rollover (`heart_demon_used`, loan expiry) into `src/interaction/season_tick.rs` |
| `4B` | `src/quests/stages.rs` | 741 | 39 | Extract item-eligibility / market-payout helpers into `src/quests/stage_items.rs` |
| `4B` | `src/quests/generator.rs` | 732 | 48 | Extract `default_templates()` into `src/quests/default_templates.rs` |
| `4B` | `src/quests/service.rs` | 716 | 64 | Watch LOC when fixing reward/cooldown logic |
| `4B` | `src/interaction/verb_loans.rs` | 680 | 100 | Watch LOC when updating `PersonTechDefRecord` + lender-flag refresh |
| `4B` | `src/agency/dynamic_ages.rs` | 678 | 102 | Watch LOC when adding storyteller era steering & `hegemon_overextension` |
| `4B` | `src/agency/arcs.rs` | 662 | 118 | Keep climax fixes in `src/agency/arcs_climax.rs` (currently 306 LOC) |

---

## P0 Root Causes (17: 4 in `4A`, 13 in `4B`)

### `RC504-P0-01` [Sub-Lane: `4A`] — `E0515` closure returns `&GameData` borrowing temporary `Arc<CachedStoryData>`
- **Sources**: `N09:P0-01`, `X03:P0-06` (1 duplicate merged)
- **Location**: `v2/crates/sim-story/src/events/effects_items.rs:291-294`
- **True Root Cause & Proof**: Inside `if let Some(gd) = gd_opt.or_else(|| crate::data_cache::get_cached_story_data().as_ref().map(|c| c.game_data.as_ref()))`, `get_cached_story_data()` returns a fresh `Option<Arc<CachedStoryData>>` local to the closure; returning `c.game_data.as_ref()` returns a reference to data owned by that temporary `Arc` (`E0515`). `sim-story` does not compile.
- **Fix Spec**: Hoist `let cached = crate::data_cache::get_cached_story_data();` above the `if` and bind `let resolved_gd = gd_opt.or_else(|| cached.as_ref().map(|c| c.game_data.as_ref())); if let Some(gd) = resolved_gd { ... }`.

### `RC504-P0-02` [Sub-Lane: `4A`] — `E0063` missing mandatory field `target` on `GainedTraitRecord`
- **Sources**: `N02:P0-3`
- **Location**: `v2/crates/sim-story/src/cast_life/scenario_effects.rs:55-59`
- **True Root Cause & Proof**: `sim_data::GainedTraitRecord` (`sim-data/src/records_entities_person_aux.rs:104-116`) defines mandatory `pub target: String` (no `#[serde(default)]` Rust struct default for struct literals). `scenario_effects.rs:55-59` constructs `GainedTraitRecord { trait_id, season, source, .. }` omitting `target`.
- **Fix Spec**: Populate `target: String::new(),` (or the counterpart's ID string when target-scoped; see `RC504-P2-12` for full trait-effect parity).

### `RC504-P0-03` [Sub-Lane: `4A`] — `E0609` nonexistent `db.world.year` / `db.world.season` on `WorldNamedRecords` (`4A` sites)
- **Sources**: `X03:P0-05` (paired `4B` sites in `RC504-P0-13`)
- **Location**: `v2/crates/sim-story/src/story_facts.rs:552-553`, `v2/crates/sim-story/src/cast_life/courtship.rs:523-524`
- **True Root Cause & Proof**: `sim_data::WorldNamedRecords` (`sim-data/src/records_world_aux.rs:342-372`) stores clock state solely in `pub w_clock: Option<WorldClockRecord>` (`{ year, season }`); it has no `.year` or `.season` fields. Both `story_facts.rs:552-553` (fallback when `w_clock` is `None`) and `courtship.rs:523-524` (`apply_courtship_leave_sect`) access `db.world.year` and `db.world.season` directly.
- **Fix Spec**:
  1. In `story_facts.rs:549-556`, return `0` when `db.world.w_clock` is `None` (no fallback to nonexistent fields).
  2. In `cast_life/courtship.rs:523-524`, pass `year: i64, season: i64` from `ctx` (or read `db.world.w_clock.as_ref().map(|c| (c.year, c.season)).unwrap_or((0, 0))`) into `apply_courtship_leave_sect`.

### `RC504-P0-04` [Sub-Lane: `4A`] — `"commons"` event payee double-prefixes `MarketKey` (`"pool:mk:<sid>"`)
- **Sources**: `N09:P0-02`, `X03:P1-01` (1 duplicate merged; paired `4B` sites in `RC504-P0-15`, `sim-world` site in Cross-Crate Handoffs)
- **Location**: `v2/crates/sim-story/src/events/effects_world.rs:94-100`
- **True Root Cause & Proof**: `sim_world::economy::world_economy::market_of_region(db, &reg)` returns the `w_markets` table key `"mk:<sid>"` (e.g. `"mk:s1"`), whereas `MoneyLedger` (`sim-state/src/money.rs`) indexes regional pools under `Holder::Pool(MarketKey("<sid>"))` -> `"pool:<sid>"` (`"pool:s1"`). `resolve_payee_holder` wraps the raw `"mk:<sid>"` into `MarketKey(mk_s)`, routing all `110` live `"commons"` event costs (`events_hooks.json` + `events_templates.json`) into orphan `"pool:mk:<sid>"` accounts that `S7a` and regional trade never touch (oracle `event_resolver.gd:3640` strips `"mk:"` via `_market_pool_key`).
- **Fix Spec**: Strip `"mk:"` before constructing `MarketKey`: `let sid = mk_s.strip_prefix("mk:").unwrap_or(&mk_s).to_owned(); Holder::Pool(MarketKey(sid))`. Add a unit test asserting `"commons"` debit credits `Holder::Pool(MarketKey("s1"))` rather than `"pool:mk:s1"`.

### `RC504-P0-05` [Sub-Lane: `4B`] — `E0583` unresolved sibling module `mod arcs_climax;` missing `#[path]`
- **Sources**: `N10:P0-01`, `X03:P0-04` (1 duplicate merged)
- **Location**: `v2/crates/sim-story/src/agency/arcs.rs:20`
- **True Root Cause & Proof**: Because `arcs.rs` is a non-`mod.rs` module under `src/agency/`, bare `mod arcs_climax;` searches `src/agency/arcs/arcs_climax.rs`, whereas the file lives at `src/agency/arcs_climax.rs`.
- **Fix Spec**: Annotate `#[path = "arcs_climax.rs"] mod arcs_climax;` at `src/agency/arcs.rs:20` (or declare `mod arcs_climax;` in `src/agency/mod.rs` and import via `super::arcs_climax`).

### `RC504-P0-06` [Sub-Lane: `4B`] — `E0061` `ActorClaims::try_claim` called with 2 arguments instead of 3
- **Sources**: `N10:P0-02`, `H10:P0-01` (1 duplicate merged)
- **Location**: `v2/crates/sim-story/src/evergreen/mod.rs:534`
- **True Root Cause & Proof**: `ActorClaims::try_claim(&mut self, pid: PersonId, owner: &str, expires_season: i64)` (`sim-state/src/tick_ctx.rs:203`) takes 3 arguments. `evergreen/mod.rs:534` calls `claims.try_claim(pid, CLAIM_OWNER)`.
- **Fix Spec**: Pass `claims.try_claim(pid, CLAIM_OWNER, ctx.abs_season + 40)` (matching the 10-year / 40-season prodigy-wave lifetime or `end_season` of the active cycle; verify against `evergreen_world_cycles.gd`).

### `RC504-P0-07` [Sub-Lane: `4B`] — `E0599` nonexistent method `DataVal::as_u64`
- **Sources**: `N10:P0-03`
- **Location**: `v2/crates/sim-story/src/interaction/verb_loans.rs:160`
- **True Root Cause & Proof**: `sim_data::DataVal` (`sim-data/src/data_val.rs:65-132`) exposes `as_i64` and `as_f64`, not `as_u64`. Line 160 calls `.and_then(DataVal::as_u64)`.
- **Fix Spec**: Replace with `.and_then(DataVal::as_i64).map(|v| v.max(1) as usize).unwrap_or(2)`.

### `RC504-P0-08` [Sub-Lane: `4B`] — `E0308`/`E0599` `PersonTechRecord.def` treated as `Value` + `apply_copy_manual` writes manual stats to `ItemRecord.extras`
- **Sources**: `N10:P0-04`, `X03:P0-07`, `N10:P1-03` (2 duplicates merged)
- **Location**: `v2/crates/sim-story/src/interaction/verb_loans.rs:483-509`, `v2/crates/sim-story/src/interaction/verb_effects_ext.rs:72-116`
- **True Root Cause & Proof**: `PersonTechRecord.def` (`sim-data/src/records_entities_person_aux.rs:184-261`) is `Option<Arc<PersonTechDefRecord>>` (typed struct with `origin: String`, `names: BTreeMap<String, String>`, `element: String`, `tier: i64`, `category: String`, `layers`, `bonuses`, `passives`, `effects`, `abilities`, `seal_clusters`, `cp_opt`, etc.).
  1. `verb_loans.rs:483-509` treats `t.def` as `serde_json::Value` (calling `.get("origin")`, `.get("names")`, etc. -> compile fail).
  2. `verb_effects_ext.rs:72-116` (`apply_copy_manual`) reads `t.def` as `Value` (compile fail) AND copies `tech_kind`, `layers`, `bonuses`, `passives`, `effects`, `abilities`, `seal_clusters` into `rec.extras` instead of the first-class typed `ItemRecord` fields (`records_entities_item_sect.rs:44,82,135-160`), so copied manuals would have zero combat/cultivation stats even after fixing the compile error.
- **Fix Spec**:
  1. In `verb_loans.rs:483-509`, access typed `PersonTechDefRecord` fields directly (`d.origin.starts_with("sect:")`, `d.names`, `d.cp_opt`, `d.element`, `d.tier`).
  2. In `verb_effects_ext.rs:72-116`, populate typed `ItemRecord` fields (`tech_kind`, `layers`, `bonuses`, `passives`, `effects`, `abilities`, `seal_clusters`, `element`, `tier`, `rarity`, `names`, `origin`) directly from `PersonTechDefRecord` instead of inserting into `rec.extras`.

### `RC504-P0-09` [Sub-Lane: `4B`] — `E0560` nonexistent `template_id` and `status` fields on `EventFollowupRecord`
- **Sources**: `N10:P0-05`, `N02:P0-4` (1 duplicate merged)
- **Location**: `v2/crates/sim-story/src/interaction/verb_loans.rs:627-635`
- **True Root Cause & Proof**: `sim_data::EventFollowupRecord` (`sim-data/src/records_world_aux.rs:219-245`) defines `event_id: String`, `due_season: i64`, `scheduled_at: i64`, `root_id: String`, `other_id: String`, `meta: Option<Map<String, Value>>`, `extras: IndexMap<String, Value>` — it has NO `template_id` or `status` fields.
- **Fix Spec**: Construct `EventFollowupRecord` with `event_id: "loan_collection".to_owned()`, `scheduled_at: ctx.abs_season`, `due_season`, `root_id`, `other_id`, `meta` (carrying `loan_id`), and `extras: Default::default()`, removing `template_id` and `status`.

### `RC504-P0-10` [Sub-Lane: `4B`] — `E0609` nonexistent field `TreasureDef.fields`
- **Sources**: `N10:P0-06`
- **Location**: `v2/crates/sim-story/src/interaction/reqs.rs:53-60`
- **True Root Cause & Proof**: `sim_data::TreasureDef` (`sim-data/src/defs_items.rs:258-271`) has typed `pub rarity: i32` and no `fields` map. `reqs.rs:53-60` accesses `tr.fields.get("rarity")`.
- **Fix Spec**: Replace the lookup with `i64::from(tr.rarity.max(1))`.

### `RC504-P0-11` [Sub-Lane: `4B`] — Missing `serde_json::json` macro import in `interaction/verb_effects.rs`
- **Sources**: `N10:P0-07`
- **Location**: `v2/crates/sim-story/src/interaction/verb_effects.rs:3, 367, 435`
- **True Root Cause & Proof**: Line 3 imports `use serde_json::Value;` only, while lines 367 and 435 invoke `json!(...)`.
- **Fix Spec**: Change line 3 to `use serde_json::{Value, json};`.

### `RC504-P0-12` [Sub-Lane: `4B`] — `E0609` nonexistent field `PlaceRecord.status`
- **Sources**: `N10:P0-08`
- **Location**: `v2/crates/sim-story/src/agency/dynamic_ages_ruins.rs:204`, `v2/crates/sim-story/src/agency/dynamic_ages_score.rs:289`
- **True Root Cause & Proof**: `sim_data::PlaceRecord` (`sim-data/src/records_world.rs:195-315`) has no `status` field (dynamic status lives in `pl.extras["status"]`, whereas `PlaceRecord.kind` holds `"ruin"`/`"sect_hq"`/etc.).
- **Fix Spec**: Write `pl.extras.insert("status".to_owned(), Value::String("ruin".to_owned()))` at `dynamic_ages_ruins.rs:204` and read `pl.extras.get("status").and_then(Value::as_str).is_some_and(|s| s == "ruin" || s == "ruined")` at `dynamic_ages_score.rs:289` (consistent with `import_keys.rs`).

### `RC504-P0-13` [Sub-Lane: `4B`] — `E0609` nonexistent `db.world.year` / `db.world.season` on `WorldNamedRecords` (`4B` sites)
- **Sources**: `N10:P0-09` (paired `4A` sites in `RC504-P0-03`)
- **Location**: `v2/crates/sim-story/src/agency/dynamic_ages_ruins.rs:322`, `v2/crates/sim-story/src/succession.rs:294`
- **True Root Cause & Proof**: Same `WorldNamedRecords` API mismatch as `RC504-P0-03`: both call sites access nonexistent `db.world.year` and `db.world.season`.
- **Fix Spec**: Replace `dynamic_ages_ruins.rs:322` with `crate::story_facts::abs_season_of_db(db)` and `succession.rs:294` with `crate::story_facts::abs_season_of_db(db).div_euclid(4)` (or `db.world.w_clock.as_ref().map_or(0, |c| c.year)`).

### `RC504-P0-14` [Sub-Lane: `4B`] — `E0599` `ItemId::from_raw` called without `sim_core::IdKey` in scope (5 sites)
- **Sources**: `N10:P0-10`
- **Location**: `v2/crates/sim-story/src/quests/service.rs:620`, `v2/crates/sim-story/src/quests/stages.rs:301`, `v2/crates/sim-story/src/interaction/verb_effects.rs:84`, `v2/crates/sim-story/src/interaction/verb_effects_ext.rs:32, 404`
- **True Root Cause & Proof**: `from_raw` is a trait method on `sim_core::IdKey`, which is not imported in these 4 files, whereas `ItemId::from_u32` is an inherent constructor.
- **Fix Spec**: Replace all 5 calls with `ItemId::from_u32(...)` (no extra trait import needed; avoids unused-import lints).

### `RC504-P0-15` [Sub-Lane: `4B`] — `"mk:mk:<sid>"` double-prefix in quests & `"pool:mk:<sid>"` phantom pool in ruins/succession
- **Sources**: `H10:P1-01`, `H10:P1-02` (1 duplicate merged; **upgraded P1 -> P0**; paired `4A` site in `RC504-P0-04`)
- **Location**: `v2/crates/sim-story/src/quests/stages.rs:192-218`, `v2/crates/sim-story/src/agency/dynamic_ages_ruins.rs:280-292`, `v2/crates/sim-story/src/succession.rs:343-355`
- **True Root Cause & Proof**:
  1. `quests/stages.rs:192-218` (`resolve_market_sect_for_place`) receives `reg_mk = "mk:<sid>"` from `market_of_region` and passes `&reg_mk` to `is_active_mk`, which prepends `"mk:"` a second time (`"mk:mk:<sid>"`) -> always returns `false`, causing quest LT payouts to pay `0` and `"deliver"` quests to lose delivered stones.
  2. `agency/dynamic_ages_ruins.rs:280-292` and `succession.rs:343-355` pass raw `"mk:<sid>"` from `market_of_region` into `Holder::Pool(MarketKey(mk))`, creating phantom `"pool:mk:<sid>"` ledger accounts that silently swallow ruin/estate linh thạch.
- **Fix Spec**: Strip `"mk:"` (`mk.strip_prefix("mk:").unwrap_or(&mk)`) before calling `is_active_mk` in `quests/stages.rs` and before constructing `MarketKey(...)` in `dynamic_ages_ruins.rs` and `succession.rs`. Add conservation tests proving `Holder::Pool(MarketKey("<sid>"))` balances change on quest payouts, ruin dumps, and estate liquidation.

### `RC504-P0-16` [Sub-Lane: `4B`] — Accepted quests written with `"status": "accepted"` instead of v1 canonical `"active"`, making 100% of quests vanish from UI
- **Sources**: `N20:P0-01` (`sim-session/src/views/story.rs` consumer half in Cross-Crate Handoffs)
- **Location**: `v2/crates/sim-story/src/quests/service.rs:173, 183, 294, 311`
- **True Root Cause & Proof**: v1 oracle `quest_service.gd:140, 451` sets `q["status"] = "active"` upon accepting a board or `ask_work` quest. `quests/service.rs:173, 183, 294, 311` writes `"accepted"`, whereas `sim-session/src/views/story.rs:103` filters `status != "active"` — making every accepted quest immediately disappear from `QuestsView`. Verified zero existing tests in `v2/` assert `status == "accepted"`.
- **Fix Spec**: Write `"active".to_owned()` at `quests/service.rs:173, 183, 294, 311`. Keep `is_active_status` tolerant of `"accepted"` for backwards compatibility with any existing saves.

### `RC504-P0-17` [Sub-Lane: `4B`] — Stale test assertion guaranteed to fail after Wave 11 `ask_work` persistence change
- **Sources**: `H10:P0-02`
- **Location**: `v2/crates/sim-story/tests/wave8_f5_story_parity.rs:465-469`
- **True Root Cause & Proof**: Wave 11 changed `ask_work` (`quests/service.rs:268`) to persist the offered quest record with `status = "offered"` in `db.quests` so the player can later accept it. The pre-Wave-11 parity test at `wave8_f5_story_parity.rs:465-469` still asserts `assert!(db.quests.is_empty())` right after `ask_work`.
- **Fix Spec**: Update the test to assert `db.quests.len() == 1`, `status == "offered"`, `0` active quests, and that subsequently accepting transitions it to `status == "active"`.

---

## P1 Root Causes (32: 19 in `4A`, 13 in `4B`)

### `RC504-P1-01` [Sub-Lane: `4A`] — Positive `linh_thach` event rewards unconditionally `mint` instead of conserving from counterparty (`commons`/`sect`/`other_purse`/`victim`/`stash`)
- **Sources**: `N09:P1-01` (+ newly exposed `convert_effects.rs:76` omission of `"victim"` & `"stash"`)
- **Location**: `v2/crates/sim-story/src/events/effects_apply.rs:78-120`, `src/events/resolver.rs:460-474`, `src/events/effects_world.rs:64-101`, `src/events/convert_effects.rs:73-90`
- **True Root Cause & Proof**: Oracle `event_resolver.gd:2083-2104, 3636-3666` transfers positive `linh_thach` rewards *from* the authored counterparty (`commons` regional pool, `sect` treasury, `other_purse` NPC, `victim`, or `stash` account) and clamps the gain to the source's available balance (zero net mint). Live JSON contains `395` positive routed `linh_thach` effects (`commons: 146`, `sect: 110`, `victim: 78`, `other_purse: 35`, `stash: 26`). In v2:
  1. `convert_effects.rs:76` only maps `"other_purse" | "sect" | "commons"` to `"linh_thach_routed"`, silently dropping `"victim"` and `"stash"` routing.
  2. `effects_apply.rs:78-120` calls `ledger.mint(...)` on every positive `linh_thach` amount regardless of source, creating infinite LT inflation on every story/hook payout.
  3. `effects_world.rs:64-101` (`resolve_payee_holder`) omits `"victim"` (target/other NPC or sect) and `"stash"` (place/ruin stash holder).
- **Fix Spec**: Route all 5 counterparty sources (`commons`, `sect`, `other_purse`, `victim`, `stash`) in `convert_effects.rs:76` and `resolve_payee_holder`, and for positive routed rewards transfer `amt.min(source_balance)` via `ledger.transfer(source_holder, root_holder, actual)` (falling back to mint ONLY for explicit unrouted `"mint"` / wilderness-find sources matching `event_resolver.gd:2092-2104`).

### `RC504-P1-02` [Sub-Lane: `4A`] — `CLOSED_HIGH_RANKS` breaks NPC courtships; `authored_rank` read from `extras`; `leave_sect` leaves stale `authored_rank` & omits `former_sect_id`
- **Sources**: `N09:P1-02` *(note: `mac_tam_phong` sub-claim refuted — see Refuted Sub-Claims; `thang_vo_ta` and `van_thanh_le` confirmed)*
- **Location**: `v2/crates/sim-story/src/cast_life/marriages.rs:28, 88-111, 179-185, 265`, `src/cast_life/courtship.rs:205, 495-525`
- **True Root Cause & Proof**:
  1. Oracle `cast_life_engine.gd:2220-2240` NEVER applies `CLOSED_HIGH_RANKS` (`thai_thuong`, `retired_head`, `tong_chu`) to NPC-to-NPC marriage checks — it is a player-proposal gate only. `marriages.rs:88-111` applies it inside `can_pair_marry_ex`, permanently blocking live courtship `court_04_sleeve_and_sunset` (`thang_vo_ta`, `p21`, `sect_rank: "tong_chu"`).
  2. `marriages.rs:179-185, 265` reads `p.extras.get("authored_rank")` instead of typed `p.authored_rank`, missing all `1,773` people with typed `authored_rank` in `y200_prestate.json`.
  3. `courtship.rs:495-525` (`apply_courtship_leave_sect`) never clears `p.authored_rank = None` and never sets `p.former_sect_id = Some(old_sect)` (oracle `cast_life_engine.gd:2165-2168`), leaving `van_thanh_le` (`p1978`, `court_03`) with orphaned `authored_rank: "chan_truyen"`.
- **Fix Spec**: Remove `CLOSED_HIGH_RANKS` from NPC-to-NPC `can_pair_marry_ex`; inspect typed `p.authored_rank.as_deref()` (falling back to `extras` only if absent); clear `p.authored_rank = None` and set `p.former_sect_id = Some(old_sect)` in `apply_courtship_leave_sect`.

### `RC504-P1-03` [Sub-Lane: `4A`] — Timed arrivals set `romance_open: Some(arr.romanceable)`, granting celibacy/rank/realm overrides to 12/16 arrivals
- **Sources**: `N09:P1-03`, `H09:R5-H09-01` (1 duplicate merged)
- **Location**: `v2/crates/sim-story/src/cast_life/arrivals.rs:409`
- **True Root Cause & Proof**: In `assets/data/cast_life_events.json`, `12/16` timed arrivals set `romanceable: true` (meaning eligible for ordinary romance) and `0/16` set `romance_open`. Oracle `cast_life_engine.gd:749` initializes `romance_open = bool(arr.get("romance_open", false))` (a strict opt-in override bypassing celibacy/rank/realm rules) and stores `romanceable` separately. Setting `romance_open: Some(arr.romanceable)` wrongly turns on the override for 12 characters.
- **Fix Spec**: Set `romance_open: Some(arr.romance_open)` (defaulting `false`), and store `romanceable` in `p.extras["romanceable"]` (or typed field if present) matching `cast_life_engine.gd:749`.

### `RC504-P1-04` [Sub-Lane: `4A`] — `requires_deserted_or_hostile` & `secret_realm_*` gates permanently block 13 live `events_hooks.json` templates + `former_sect_of` omits typed `p.former_sect_id`
- **Sources**: `N09:P1-04`, `N02:P1-2` (1 duplicate merged; non-`sim-story` sites of `N02:P1-2` in Cross-Crate Handoffs)
- **Location**: `v2/crates/sim-story/src/events/gates.rs:362-403`, `src/events/pulse.rs:274-336`, `src/story_facts.rs:529-539`
- **True Root Cause & Proof**: Verified in `assets/data/events_hooks.json` (`915` templates):
  1. `ev_a7h_12` and `ev_a7h_13` (`requires_deserted_or_hostile: true`) fail because `gates.rs:362-375` checks `p.extras["deserted_sect"]`, wrong flag `"deserted_sect"`, and `sect.attitude`, whereas v1 (`event_engine.gd:1730-1740`) checks typed `root.deserted == Some(true)`, event flag `"sect_leave_hostile"`, or negative standing against `former_sect_of(root)`.
  2. `story_facts.rs:529-539` (`former_sect_of`) reads only `p.extras["former_sect_id"]` and ignores typed `p.former_sect_id` (populated on imported saves by `sim-state/src/import_keys.rs:135`).
  3. All `11` `secret_realm_*` hook templates fail because `gates.rs:380-403` / `pulse.rs:274-336` look for unset world flags/extras instead of reading `realm_id` / `stage` / `tier` directly from the incoming hook payload (`event_engine.gd:1741-1751`).
- **Fix Spec**: Update `former_sect_of` to read `p.former_sect_id.as_deref().or_else(|| p.extras.get("former_sect_id")...)`; check typed `p.deserted == Some(true)`, `"sect_leave_hostile"`, and `standing < 0` on `former_sect_of` in `requires_deserted_or_hostile`; pass the hook payload map into `gates.rs` for `secret_realm_*` checks.

### `RC504-P1-05` [Sub-Lane: `4A`] — Double realm-relevance weight multiplication (`2.5 * 3.0 = 7.5x`) on player pulses
- **Sources**: `N09:P1-05`
- **Location**: `v2/crates/sim-story/src/events/pulse.rs:225-226`, `src/events/gates.rs:446-447`
- **True Root Cause & Proof**: Oracle `event_engine.gd:1676` applies a single `3.0x` realm-relevance boost when an event matches the actor's realm tier. In v2, `gates.rs:446-447` multiplies template weight by `3.0` AND `pulse.rs:225-226` multiplies the returned weight by `2.5` again (`7.5x`), starving out-of-tier general events.
- **Fix Spec**: Remove the duplicate `2.5` multiplier in `pulse.rs:225-226` so realm-relevant events receive the single v1 `3.0x` boost from `gates.rs:446-447`.

### `RC504-P1-06` [Sub-Lane: `4A`] — `tie_strengthen` with `kind: "dao_lu"` bypasses `OfferDaoLu` eligibility checks, `is_dao_lu_effect_val`, and `spouse_id` sync
- **Sources**: `N09:P1-06` (+ newly exposed `convert.rs:433`)
- **Location**: `v2/crates/sim-story/src/events/convert_effects.rs:183-199`, `src/events/convert.rs:431-434`, `src/events/resolver.rs:562-580`
- **True Root Cause & Proof**: Live story `st_h2_tcl_2` creates a `dao_lu` bond via `type: "tie_strengthen", kind: "dao_lu"`. Oracle `event_resolver.gd:2166-2181` routes BOTH `tie_add` and `tie_strengthen` with `kind == "dao_lu"` through the same `dao_lu` eligibility/marriage-sync path. In v2: `convert_effects.rs:183-199` emits plain `TieStrengthen` instead of `OfferDaoLu`; `convert.rs:431-434` (`is_dao_lu_effect_val`) checks `ty == "tie_add"` only; and `resolver.rs:562-580` skips eligibility guards and synchronous `spouse_id` / `marital_status` updates.
- **Fix Spec**: Treat `(ty == "tie_add" || ty == "tie_strengthen") && kind == "dao_lu"` identically in `is_dao_lu_effect_val` (`convert.rs:433`) and `convert_effects.rs:183-199` (emitting `OfferDaoLu`), and synchronize `spouse_id` / `marital_status = "married"` / `mark_hook_dirty` on accept.

### `RC504-P1-07` [Sub-Lane: `4A`] — Template-level `mercy_choice: true` is parsed and discarded (`provoke_duel` never offers mercy)
- **Sources**: `N09:P1-07`
- **Location**: `v2/crates/sim-story/src/events/gates.rs:97`, `src/events/convert.rs:319-322`, `src/events/materialize.rs`, `src/events/resolver.rs:316-341`
- **True Root Cause & Proof**: Live template `provoke_duel` sets template-level `mercy_choice: true` (oracle `event_resolver.gd:3979` reads it from the template/instance and attaches the spare/mercy branch on duel win). `convert.rs:319-322` parses `mercy_choice` onto the template struct, then drops it during materialization so `resolver.rs:316-341` never sees it.
- **Fix Spec**: Propagate `mercy_choice: bool` from `EventTemplate` into the materialized `EventInstance` (or `meta`) and honor it in `resolver.rs:316-341` matching `event_resolver.gd:3979`.

### `RC504-P1-08` [Sub-Lane: `4A`] — `raise_hook_with_engine` commits `start_story` before validating stage 0; rollback leaks `var:*` flags & leaves evicted victim `timed_out`
- **Sources**: `N09:P1-08`, `H09:R5-H09-18` (1 duplicate merged)
- **Location**: `v2/crates/sim-story/src/events/pulse.rs:499-601`, `src/events/engine.rs:554-573`
- **True Root Cause & Proof**: `raise_hook_with_engine` calls `engine.start_story(...)` (which may evict an existing active story as `timed_out` at `engine.rs:554-573` and writes `var:*` flags to `db.event_store`) *before* checking whether stage 0 materializes and passes conditions. On stage-0 failure, the rollback removes only the newly inserted `StoryRecord` — leaving leaked `var:*` flags and permanently killing the evicted story.
- **Fix Spec**: Extract a read-only `can_materialize_stage0` pre-flight check (in a new `src/events/pulse_hooks.rs` to protect `pulse.rs`'s LOC headroom) and run it *before* calling `engine.start_story(...)`, so failed hooks mutate nothing.

### `RC504-P1-09` [Sub-Lane: `4A`] — `enqueue_item` dedup omits `root_id`, and NPC events enqueued into `event_meta["queue"]` leak forever
- **Sources**: `H09:R5-H09-06`
- **Location**: `v2/crates/sim-story/src/events/engine.rs:675-683`, `src/events/pulse.rs:689-726`
- **True Root Cause & Proof**:
  1. `engine.rs:675-683` deduplicates `event_meta["queue"]` solely on `(template_id, story_id, stage_id)`, omitting `root_id` — so two different actors receiving the same template collide and drop the second actor's event.
  2. `pulse.rs:689-726` (`tick_s8_event_engine`) pushes NPC events into the shared `event_meta["queue"]`, but only the player UI drains `event_meta["queue"]`, so NPC queue items accumulate unboundedly across centuries and pollute player dedup keys.
- **Fix Spec**: Include `root_id` in queue dedup keys, resolve NPC pulses directly without pushing into the player-only `event_meta["queue"]` (or drain & prune non-player entries at the end of `tick_s8_event_engine` matching `event_engine.gd`).

### `RC504-P1-10` [Sub-Lane: `4A`] — Repeatable cast-life scenarios stall after 1 fire + `same_sect`, `active_war_pairs`, `has_shock`, and 2-season claim bugs
- **Sources**: `N09:P1-09`
- **Location**: `v2/crates/sim-story/src/cast_life/scenarios.rs:44, 99-120, 206, 250-296, 528-535, 573-644`
- **True Root Cause & Proof**:
  1. Repeatable scenarios always test the same first pair (`pairs_done` never advances/backtracks across candidates), stalling after firing once.
  2. `same_sect` (`:250-260`) returns `true` for two sectless (`None == None`) NPCs (oracle `cast_life_engine.gd:1831` requires non-empty `sect_id`).
  3. `active_war_pairs` (`:44, 528-535`) ignores war `status` and sect `status == "fallen"`, treating ended/fallen wars as active.
  4. `has_shock` is computed once before the loop and becomes stale after intra-season shock mutations.
  5. Claims pass `ctx.abs_season + 1` (lasting 2 seasons) instead of `ctx.abs_season` (single-season claim, oracle `cast_life_engine.gd:1380`).
- **Fix Spec**: Require `a.sect_id.is_some() && a.sect_id == b.sect_id`; filter `active_war_pairs` by active war status and living sects; refresh `has_shock` on shock write; use `expires_season = ctx.abs_season`; rotate/skip `pairs_done` pairs cleanly across candidate lists.

### `RC504-P1-11` [Sub-Lane: `4A`] — `has_pending_dao_lu_or_ket_nghia` misses queue wire variants & `tick_s8_marriages` omits courtship-arc, story-`dao_lu`, `CANON_OLD_CAST`, and `proc_target_married_share` guards
- **Sources**: `N09:P1-10`
- **Location**: `v2/crates/sim-story/src/cast_life/marriages.rs:117-155, 344-525`, `src/story_facts.rs:560-570`
- **True Root Cause & Proof**:
  1. `story_facts.rs:560-570` checks only `op == "pinned"`, missing `"kind": "pinned"` and `"pin_dao_lu"` / `"pin_ket_nghia"` wire forms parsed by `sim-world/src/ties/tie_parse.rs:24, 51`.
  2. `tick_s8_marriages` omits 4 v1 guards: active courtship-arc exclusion (`cast_life_engine.gd:2270`), active story-`dao_lu` exclusion, `CANON_OLD_CAST` exclusion (`query_common.gd:376`), and `proc_target_married_share` saturation cap (`cast_life_engine.gd:2310`), causing procedural weddings to marry off authored courtship cast and overshoot marriage rates.
- **Fix Spec**: Match all `tie_parse.rs` wire forms in `has_pending_dao_lu_or_ket_nghia`; port all 4 v1 eligibility/cap guards into `tick_s8_marriages`.

### `RC504-P1-12` [Sub-Lane: `4A`] — Missing synchronous `spouse_id` / `marital_status` update when scenarios or scripted events enqueue `dao_lu` (same-season bigamy race)
- **Sources**: `H09:R5-H09-07`
- **Location**: `v2/crates/sim-story/src/cast_life/scenario_effects.rs:118-146`, `src/scripted/mutations.rs:429-439`
- **True Root Cause & Proof**: Both sites push a `dao_lu` op onto `pending_tie_ops` without synchronously setting `spouse_id`, `marital_status = "married"`, and `mark_hook_dirty` on both people. Because `S8b` tie processing runs *after* `S8` marriages/scenarios, a second marriage in the same season sees `spouse_id == None` and creates bigamy.
- **Fix Spec**: Call a shared helper (`set_synchronous_dao_lu(db, a, b)`) setting both `spouse_id`, `marital_status = "married"`, and `mark_hook_dirty` immediately when enqueueing `dao_lu` (after validating `mourning_until` and single status per `RC504-P2-08`).

### `RC504-P1-13` [Sub-Lane: `4A`] — Scenario `sect_relations` writes `sec.relation[dst]` directly for `"war"`/`"truce"` without `open_war` or `s.truce` timer
- **Sources**: `X03:P1-11` (`sim-session/src/views/mod.rs` truce-view half in Cross-Crate Handoffs)
- **Location**: `v2/crates/sim-story/src/cast_life/scenario_effects.rs:229-237`
- **True Root Cause & Proof**: Writing `"war"` directly into `sec.relation[dst]` creates a ghost war with no `WarRecord` in `w_wars` (never ticks, never resolves); writing `"truce"` without populating `sec.truce[dst] = seasons` leaves an unexpiring truce with zero countdown.
- **Fix Spec**: Route `"war"` through `sim_world::sects::wars::open_war` (or shared scripted war helper) and `"truce"` through `apply_pairwise_sect_change_ex` setting symmetric `s.truce[dst] = default_truce_seasons (16)`.

### `RC504-P1-14` [Sub-Lane: `4A`] — `resolve_market_id_for_sect` reads nonexistent `m.fields["region_id"]` instead of `regions` map
- **Sources**: `N09:P1-11`
- **Location**: `v2/crates/sim-story/src/scripted/extra_mutations.rs:158-166`
- **True Root Cause & Proof**: Verified in `y200_prestate.json`: `0/10` `w_markets` entries contain `"region_id"`, while `7/10` use `"regions"` maps (and `sim_world::economy::world_economy::market_of_region` is the canonical resolver). `resolve_market_id_for_sect` always returns `None`, silently dropping sect-targeted scripted market shocks.
- **Fix Spec**: Replace the manual scan with `sim_world::economy::world_economy::market_of_region(db, &region_id)`.

### `RC504-P1-15` [Sub-Lane: `4A`] — `apply_pairwise_sect_change_ex` inverts `SectRecord.grudge` sign and clamps to `[0.0, 100.0]` instead of `[-100.0, 0.0]`
- **Sources**: `H09:R5-H09-02`
- **Location**: `v2/crates/sim-story/src/scripted/extra_mutations.rs:418-426`
- **True Root Cause & Proof**: Canonical `SectRecord.grudge` is non-positive (`-100.0..=0.0`, where `-100.0` is max blood-feud; oracle `sect_politics.gd:1529-1530` computes `clampf(cur - grudge_delta, -100.0, 0.0)`). Live `world_scripted_events.json` uses positive `grudge_delta` (`4..36`) to deepen grudge and `-25.0` to heal (`world_ops.rs:331` / `scripted_world_events.gd:1336`). Line 424 computes `(cur + grudge_delta).clamp(0.0, 100.0)`, clamping every valid negative grudge back to `0.0` and turning hostilities into positive values.
- **Fix Spec**: Change line 424 to `(cur - grudge_delta).clamp(-100.0, 0.0)` and verify `world_ops.rs:331` healing passes negative `grudge_delta = -25.0` (which subtracts `-25.0` -> adds `+25.0` toward `0.0`).

### `RC504-P1-16` [Sub-Lane: `4A`] — Scripted events omit optional-cast `def.cast_key` legacy fallback (87 live events affected)
- **Sources**: `H09:R5-H09-03`
- **Location**: `v2/crates/sim-story/src/scripted/mod.rs:410-494`
- **True Root Cause & Proof**: Oracle `scripted_world_events.gd:497-500` resolves `def.cast_key` as a single-actor fallback whenever `requires_alive` is empty. Verified `87` live entries in `assets/data/world_scripted_events.json` declare `cast_key` with empty `requires_alive`; `scripted/mod.rs:410-494` ignores `def.cast_key`, leaving `actor` unbound (`None`) so actor-targeted mutations/news no-op.
- **Fix Spec**: In actor resolution (extracting helper into `src/scripted/actors.rs` to stay `<= 780` LOC), if `requires_alive` is empty and `!def.cast_key.is_empty()`, resolve `def.cast_key` to its living `PersonId` (with optional fallback matching `scripted_world_events.gd:497-500`).

### `RC504-P1-17` [Sub-Lane: `4A`] — `scripted/mod.rs` breaks `pact_fallback` deferral and expects JSON object schema when all 12 live `pact_fallback` fields are `bool: true`
- **Sources**: `H09:R5-H09-04`
- **Location**: `v2/crates/sim-story/src/scripted/mod.rs:186-196, 242-285`, `src/scripted/world_ops.rs:255-335`
- **True Root Cause & Proof**: Oracle `scripted_world_events.gd:680-687, 1896-1910` defers a pact-gated scripted event when the pact fails and triggers a built-in fallback when `pact_fallback == true` (verified all `12/12` live `pact_fallback` entries in `assets/data/world_scripted_events.json` are JSON booleans `true`, not objects). v2 checks `pact_fallback.as_object()`, silently failing all 12 fallback paths and never deferring properly.
- **Fix Spec**: Support `pact_fallback: bool` (`true` -> invoke built-in `apply_pact_fallback` per `scripted_world_events.gd:1896-1910`) in addition to object payloads, and preserve deferral semantics when `pact_fallback` is absent/false (`:680-687`).

### `RC504-P1-18` [Sub-Lane: `4A`] — Scripted mutation parity: wrong war/diplomacy order, missing `truce_seasons = 16` default & `w_wars` `Value::Object` cleanup, `rank` omits `authored_rank`, `dao_lu` ignores `allow_vow_break`
- **Sources**: `N09:P1-12`, `H09:R5-H09-08` (1 duplicate merged)
- **Location**: `v2/crates/sim-story/src/scripted/mutations.rs:201-213, 346-358, 428-441`, `src/scripted/extra_mutations.rs:303-343`, `src/scripted/mod.rs:546-556`
- **True Root Cause & Proof**:
  1. `scripted/mod.rs:546-556` executes `sect_war_start` *before* `sect_war_end` and `sect_diplomacy`, reversing oracle `scripted_world_events.gd:928-932` (`sect_war_end` -> `sect_diplomacy` -> `sect_war_start`) so same-event peace-then-war transitions clobber each other.
  2. `extra_mutations.rs:303-343` (`apply_sect_war_end`) defaults omitted `truce_seasons` to `0` instead of v1's `16` (`scripted_world_events.gd:1234`; affects `8` live `sect_war_end` entries) and only strips wars from `Value::Array` `w_wars`, missing `Value::Object` war tables.
  3. `mutations.rs:201-213` updates `sect_rank` without syncing `authored_rank` (when specified/promoted).
  4. `mutations.rs:428-441` drops `allow_vow_break` when enqueueing `dao_lu` ties.
- **Fix Spec**: Reorder execution to `sect_war_end` -> `sect_diplomacy` -> `sect_war_start`; default `truce_seasons` to `16` and handle both `Value::Object` and `Value::Array` `w_wars`; mirror `authored_rank` on scripted rank change; propagate `allow_vow_break` onto `pending_tie_ops`.

### `RC504-P1-19` [Sub-Lane: `4A`] — `data_cache::install_from_game_data` clobbers global `CachedStoryData` with empty narrative tables after `release_template_library_duplicates()`
- **Sources**: `N02:P1-4` (paired `sim-data`/`sim-session` fix in Cross-Crate Handoffs)
- **Location**: `v2/crates/sim-story/src/data_cache.rs:112-125`
- **True Root Cause & Proof**: `GameData::release_template_library_duplicates()` (`sim-data/src/registry.rs:278-287`) clears 8 narrative template fields while leaving `quest_templates` and `npc_interactions` populated. If `TemplateLibrary::from_game_data(gd)` is subsequently invoked on that `GameData`, `install_from_game_data` sees `has_any == true` (via `quest_templates`/`npc_interactions`) and overwrites the process-wide `CachedStoryData` with empty `scripted_events`, `cast_life_events`, `npc_dialogue_lines`, and `events_hooks`.
- **Fix Spec**: Guard `install_from_game_data` so it returns early without overwriting an existing populated cache when `gd.templates_released` is `true` (or when all 8 core narrative tables are empty while a non-empty cache is already installed).

### `RC504-P1-20` [Sub-Lane: `4B`] — Storyteller rules read from `db.world.extras` instead of typed `db.world.w_storyteller_rules` + nonexistent `"era_weights"` key in `dynamic_ages.rs`
- **Sources**: `N10:P1-01`, `X03:P1-13`, `N02:P1-3` (2 duplicates merged; `sim-world` pruning sites in Cross-Crate Handoffs)
- **Location**: `v2/crates/sim-story/src/evergreen/mod.rs:170-178`, `src/agency/dynamic_ages.rs:531-540`
- **True Root Cause & Proof**: `worldgen.rs:541` and `import_tables.rs:624` store storyteller rules strictly in typed `db.world.w_storyteller_rules` (leaving `db.world.extras` empty for that key). Both `evergreen/mod.rs:170-178` and `dynamic_ages.rs:531-540` query `db.world.extras.get("w_storyteller_rules")`, always getting `None`. Moreover, `dynamic_ages.rs:531-540` looks for a nonexistent `"era_weights"` sub-object instead of v1's `war_mult`, `crisis_freq_mult`, `qi_mult`, and `breakthrough_mult` steering keys (`dynamic_ages_engine.gd:768-870`).
- **Fix Spec**: Read `db.world.w_storyteller_rules.as_ref()` directly in both files, and port `dynamic_ages_engine.gd:768-870`'s `war_mult` / `crisis_freq_mult` / `qi_mult` / `breakthrough_mult` era weight adjustments.

### `RC504-P1-21` [Sub-Lane: `4B`] — Item protection & charge guards read `it.extras` instead of typed `ItemRecord` fields; quest `"deliver"` lacks equipped/natal/protected/planted/destroyed exclusions
- **Sources**: `N10:P1-02`, `H10:P2-05` (1 duplicate merged)
- **Location**: `v2/crates/sim-story/src/interaction/reqs.rs:495-525`, `src/interaction/verb_loans.rs:574-592`, `src/quests/stages.rs:50-95`
- **True Root Cause & Proof**: Verified on `sim_data::ItemRecord` (`sim-data/src/records_entities_item_sect.rs:98, 126-127`): `charges` is typed `Option<f64>`, `reserved` is typed `Option<bool>`, and `shelf_protected` is typed `Option<bool>` (all stripped out of `extras` on import).
  1. `reqs.rs:495-525` (`player_has_giftable`) and `verb_loans.rs:574-592` check `it.extras.get("reserved" | "shelf_protected" | "charges")`, missing every typed protection flag and allowing reserved/shelf-protected/depleted items to be gifted or pledged; `reqs.rs:511` also checks integer `plot` only, missing string/non-null planted markers.
  2. `quests/stages.rs:50-95` (`item_matches_stage`) omits equipped, natal, `reserved == Some(true)`, `shelf_protected == Some(true)`, planted, and `destroyed`/`lost` exclusions on `"deliver"`, letting players deliver equipped/natal/locked items.
- **Fix Spec**: Inspect typed `it.reserved == Some(true)`, `it.shelf_protected == Some(true)`, `it.charges.is_some_and(|c| c <= 0.0)` (plus `it.consigned`, `it.lost`, `it.destroyed`, planted/plot presence, equipped/natal check against `person`) via a shared `is_item_protected_or_bound` helper across `reqs.rs`, `verb_loans.rs`, and `quests/stages.rs`.

### `RC504-P1-22` [Sub-Lane: `4B`] — Emergent Arc Stage-4 climax ignores `is_nonlethal_spar`, miscomputes escape odds, drops `ket_nghia`/`rival`/`blood_vendetta` tie/feud effects, dead `advance_prob` & 1/season seed cap
- **Sources**: `N10:P1-04`, `H10:P1-07` (1 duplicate merged)
- **Location**: `v2/crates/sim-story/src/agency/arcs.rs:288-292, 438`, `src/agency/arcs_climax.rs:68-90, 140-175, 186-248`
- **True Root Cause & Proof**: Against `assets/data/npc_emergent_arcs.json` and oracle `npc_arc_engine.gd:229-290`:
  1. `prodigy_rivalry` stage 4 sets `is_nonlethal_spar: true`, which `arcs_climax.rs:68-90` ignores — lethally killing named prodigies in sparring climaxes!
  2. Lethal escape chance uses a wrong multiplicative formula instead of v1's loser-side additive formula clamped to `[0.02, 0.65]` (`npc_arc_engine.gd:255-268`).
  3. Climax resolution drops `ket_nghia` / `rival` tie effects and omits spawning a `blood_vendetta` `feud` after a lethal climax (`:275-290`).
  4. `arcs.rs:288-292, 438` ignores configured `advance_prob` and omits v1's 1-arc-per-season organic seeding cap.
- **Fix Spec**: Honor `is_nonlethal_spar` (never kill on spar; emit spar win/draw outcome); port the exact loser-side additive `[0.02, 0.65]` escape formula; emit `ket_nghia`/`rival` ties and `blood_vendetta` feud on lethal climax; wire `advance_prob` and the 1/season organic seed cap.

### `RC504-P1-23` [Sub-Lane: `4B`] — Succession corrupts `WorldDb::by_clan` via pre-switch `is_player` mutation and orphans transferred beasts (`owner_id`, caps, bond, loyalty)
- **Sources**: `N10:P1-05`, `X03:P1-03` (1 duplicate merged; `sim-world/src/demographics/mod.rs` half in Cross-Crate Handoffs)
- **Location**: `v2/crates/sim-story/src/succession.rs:368-394`
- **True Root Cause & Proof**:
  1. `succession.rs:368-374` mutates `old.is_player = false; heir.is_player = true;` *before* calling `db.switch_player(heir_id)`. `WorldDb::switch_player` (`sim-state/src/world_db/indices.rs:374-383`) uses the prior `is_player` state to maintain `by_clan` / player indices, leaving `db.by_clan` desynchronized.
  2. `succession.rs:380-394` moves `BeastId`s from `old.beasts` to `heir.beasts` without updating `beast.owner_id = Some(heir_id)`, `location_id`, `is_natal = false`, `bond_years = 0.0`, `loyalty`, or enforcing v1's alive / realm / beast-slot caps (`session_succession.gd:1737-1806`).
- **Fix Spec**: Let `db.switch_player(heir_id)` perform the `is_player` flag swap exclusively (do not pre-flip `is_player`); port `session_succession.gd:1737-1806` beast transfer rules (alive filter, heir realm/slot cap, updating `owner_id`/`location_id`/`is_natal`/`bond_years`/`loyalty` on each transferred `BeastRecord`, releasing excess beasts cleanly).

### `RC504-P1-24` [Sub-Lane: `4B`] — Succession marks consigned/bound/breakthrough items `lost = true`, moves planted herbs unconditionally, and mangles heirloom selection/sorting
- **Sources**: `H10:P1-03`, `N10:P2-06` (1 duplicate merged; `N10:P2-06` **upgraded P2 -> P1**; also covers `H10:P2-09` `succession.rs:244,277` sub-item)
- **Location**: `v2/crates/sim-story/src/succession.rs:235-315`
- **True Root Cause & Proof**: Verified against oracle `session_succession.gd:1519-1558, 2083-2105`:
  1. `settle_heir_estate` marks auction-`consigned`, bound, and breakthrough items `lost = true`, breaking live auction escrow claims and destroying active auction lots.
  2. Planted herbs move to the heir unconditionally without checking `abode_inherited`, bound/breakthrough exclusions, or heir garden plot capacity (`:2083-2105`).
  3. Heirloom filtering puts plain `kind == "artifact"` items into the 3-item heirloom cap, matches any item kind with `named` instead of requiring `kind == "artifact"` + `named_id`/`unique`/`phu_bao` tag (`:1530`), and sorts by `rarity` without `tier` ahead of `rarity` (`:1549`).
- **Fix Spec**: Never mark `consigned` items `lost = true` (skip or settle escrow cleanly); gate planted herb inheritance on `abode_inherited`, non-bound, and heir plot capacity; port exact `session_succession.gd:1519-1558` heirloom predicate (`kind == "artifact"` with `named`/`named_id`/`unique`/`phu_bao`) and `(tier, rarity)` descending tiebreak sort.

### `RC504-P1-25` [Sub-Lane: `4B`] — `dialogue_voice` spouse resolution ignores `sp.alive`, `listener_pid`, `dao_lu_of` ties, `late_dao_lu`, and string `late_spouse`
- **Sources**: `N10:P1-06`
- **Location**: `v2/crates/sim-story/src/interaction/dialogue_voice.rs:180-196, 382-395`
- **True Root Cause & Proof**: Oracle `dialogue_voice.gd:921-982` resolves spouse/widowhood tokens by checking living `spouse_id` *and* living `dao_lu` ties, suppressing 3rd-person spouse references when `spouse == listener_pid`, and inspecting both `late_dao_lu` and string-typed `late_spouse` for widow/widower phrasing. `dialogue_voice.rs:180-196, 382-395` reads `spouse_id` without checking `sp.alive` or `listener_pid`, causing NPCs to speak about the player-spouse in 3rd person or refer to dead spouses as alive.
- **Fix Spec**: Port `dialogue_voice.gd:921-982`: verify `sp.alive`, exclude `sp.id == listener_pid` from 3rd-person spouse slots (marking `is_speaking_to_spouse = true` instead), fall back to living `dao_lu` ties, and check `late_dao_lu` / string `late_spouse` for bereaved lines.

### `RC504-P1-26` [Sub-Lane: `4B`] — `on_event_resolved_with_story` checks nonexistent `event_id`/`event_tag` on `QuestStageMeta`, always failing when `event_template_id` is `Some`
- **Sources**: `N10:P1-07`, `H10:P1-04` (1 duplicate merged)
- **Location**: `v2/crates/sim-story/src/quests/stages.rs:522-553`, `src/quests/generator.rs:10-55, 235-282`
- **True Root Cause & Proof**: `QuestStageMeta` omits `event_id` and `event_tag` (reading them as `None` or falling back to `extras` that `generator.rs` never populates). Whenever `on_event_resolved_with_story` receives `event_template_id: Some(...)`, stage matching always returns `false`, deadlocking all event-driven quest stages.
- **Fix Spec**: Add `event_id: Option<String>` and `event_tag: Option<String>` to `QuestStageMeta` (and serialize/deserialize them cleanly on `QuestStageRecord`), populate them from `quest_templates.json` in `generator.rs:235-282`, and match against them in `stages.rs:522-553`.

### `RC504-P1-27` [Sub-Lane: `4B`] — `default_templates()` omits `offer_kinds`, emitting 0 board quests and breaking `story_engine_stories` test
- **Sources**: `N10:P1-08`, `H10:P1-08` (1 duplicate merged)
- **Location**: `v2/crates/sim-story/src/quests/generator.rs:356-410, 455-456`
- **True Root Cause & Proof**: `refresh_place_board` filters templates by `tpl.offer_kinds.contains("board")` (`generator.rs:455-456`). Fallback `default_templates()` (`:356-410`) leaves `offer_kinds` empty on all built-in templates, yielding 0 quests whenever `GameData` uses defaults and breaking `tests/story_engine_stories.rs:122-124`.
- **Fix Spec**: Extract `default_templates()` into `src/quests/default_templates.rs` (for `generator.rs` LOC headroom) and populate `offer_kinds: vec!["board".into(), "npc".into()]` (matching each template's intended source).

### `RC504-P1-28` [Sub-Lane: `4B`] — Empty `fact_id` poisons board `spent_pairs` as `"{tpl_id}|"` on every completed quest & `w_quest_meta` issuer cooldown is write-only dead code
- **Sources**: `H10:P1-06`, `N10:P3-01` (1 duplicate merged; `N10:P3-01` **upgraded P3 -> P1**)
- **Location**: `v2/crates/sim-story/src/quests/service.rs:597-619`, `src/quests/board.rs:118-128`, `src/quests/generator.rs:660-685`
- **True Root Cause & Proof**:
  1. `generator.rs` never populates `offer.fact_id` (leaving it `""`). On quest completion, `service.rs:597-619` inserts `format!("{tpl_id}|{fact_id}")` -> `"{tpl_id}|"` into `spent_pairs`; `board.rs:118-128` then rejects every subsequent offer of `tpl_id` because its empty `fact_id` collides with `"{tpl_id}|"`, permanently burning out each template after 1 completion.
  2. `w_quest_meta` per-issuer cooldowns are written on completion/failure but never checked in `board.rs` or `generator.rs`.
- **Fix Spec**: Populate `offer.fact_id` from the bound world-fact/target key (and skip inserting into `spent_pairs` when `fact_id.is_empty()`, matching `quest_service.gd`); enforce `w_quest_meta` issuer cooldowns during offer generation in `board.rs` and `ask_work`.

### `RC504-P1-29` [Sub-Lane: `4B`] — `dual_cultivation_eligible` omits internal `band_min` gate & both romance/dual-cultivation omit living `dao_lu` tie check
- **Sources**: `N10:P1-09`
- **Location**: `v2/crates/sim-story/src/interaction/reqs.rs:280-347`
- **True Root Cause & Proof**: Oracle `interaction_rules.gd:918-928` requires relationship band `>= friendly` (or `close` per rule config) inside `dual_cultivation_eligible`, and checks living `dao_lu` ties in addition to `spouse_id` in both `romance_eligible` and `dual_cultivation_eligible`. `reqs.rs:280-347` skips the band check (allowing strangers/hostiles to dual-cultivate) and ignores `dao_lu` ties when `spouse_id` is unset/secondary.
- **Fix Spec**: Enforce `band_min` inside `dual_cultivation_eligible` and add a shared `has_living_dao_lu_tie(db, pid)` check to both `romance_eligible` and `dual_cultivation_eligible`.

### `RC504-P1-30` [Sub-Lane: `4B`] — `trait_weight_min` caps every trait weight at `1.0` and turns `<= 0.0` "never" weights into `1.0`
- **Sources**: `N10:P1-10`
- **Location**: `v2/crates/sim-story/src/interaction/verb_loans.rs:522-540`
- **True Root Cause & Proof**: Oracle `interaction_rules.gd:174-179` initializes `best = null` (or multiplies/takes extreme weights cleanly) and returns `0.0` immediately when any trait has weight `<= 0.0` ("never"). `verb_loans.rs:522-540` initializes `let mut min_w = 1.0_f64;`, skips `if w <= 0.0 { continue; }`, and takes `min_w = min_w.min(w)` — silently ignoring every `<= 0.0` veto AND clamping every `> 1.0` bonus trait weight down to `1.0`! (Note: bare trait-ID lookup itself also depends on `sim-data` handoff `N02:P1-1`.)
- **Fix Spec**: Port `interaction_rules.gd:174-179` verbatim: return `0.0` immediately on any `w <= 0.0`; accumulate matched positive weights without an artificial `1.0` ceiling (returning `1.0` only if no trait weights matched).

### `RC504-P1-31` [Sub-Lane: `4B`] — Evergreen sect tournament never clears `tournament_participants` (permanent player lockout) and excludes participants from champion selection
- **Sources**: `N10:P1-11`
- **Location**: `v2/crates/sim-story/src/evergreen/mod.rs:470-474`, `src/evergreen/state.rs:278-341, 458-495`
- **True Root Cause & Proof**: `sim-session/src/actions/world_misc_ops.rs:622, 656` records player tournament entry in `w_world_ledgers["tournament_participants"]` and rejects re-entry if already listed. `evergreen/state.rs:278-341, 458-495` never clears `tournament_participants` when a tournament concludes/expires (permanently locking the player out of all future tournaments!) AND draws the champion exclusively from NPC sect rosters while ignoring `tournament_participants` (so an entered player can never win).
- **Fix Spec**: Include living `tournament_participants` in the champion-resolution pool (comparing power/roll parity with `evergreen_world_cycles.gd`), and clear `w_world_ledgers["tournament_participants"]` whenever the tournament concludes or expires.

### `RC504-P1-32` [Sub-Lane: `4B`] — `person.heart_demon_used` is never reset on season rollover (seasonal cap becomes permanent lifetime cap)
- **Sources**: `N10:P1-12`
- **Location**: `v2/crates/sim-story/src/interaction/service.rs:82-120`, `src/interaction/verbs.rs:384-394`
- **True Root Cause & Proof**: Oracle `interaction_service.gd:2462-2463` resets `heart_demon_used = 0.0` every season rollover (`S8_interaction` / turn start) so the `6.0` heart-demon gain cap applies per season. `service.rs:82-120` never resets `heart_demon_used`, turning `verbs.rs:384-394`'s `6.0` cap into a lifetime freeze after a single season of conflicting interactions.
- **Fix Spec**: In `interaction/service.rs` seasonal rollover (extracted to `src/interaction/season_tick.rs` for LOC headroom), reset `p.heart_demon_used = 0.0` for all living people (or track `heart_demon_used_season` and reset on rollover).

---

## P2 Root Causes (30: 16 in `4A`, 14 in `4B`)

### `RC504-P2-01` [Sub-Lane: `4A`] — `drain_queue` drops `on_scope_death` transition events
- **Sources**: `H09:R5-H09-05` (**downgraded P1 -> P2**: live `assets/data/events_stories.json` has `111` `""`, `6` `"fail"`, `0` stage-ID death transitions)
- **Location**: `v2/crates/sim-story/src/events/engine.rs:241-247`
- **True Root Cause & Proof**: When a story stage specifies a non-`"fail"` `on_scope_death` stage ID, `drain_queue` drops the queued death-transition event because its `required_living_scope` check rejects the just-deceased scope actor.
- **Fix Spec**: Tag death-transition queue items (e.g., `allow_dead_scope: true` or matching `story.stage_id == on_scope_death`) so `drain_queue` delivers them instead of discarding them.

### `RC504-P2-02` [Sub-Lane: `4A`] — `reveal_place` checks `pl.extras["slot"]` instead of typed `PlaceRecord.slot`
- **Sources**: `N09:P2-01`, `X03:P2-09` (1 duplicate merged; non-`sim-story` sites of `X03:P2-09` in Cross-Crate Handoffs)
- **Location**: `v2/crates/sim-story/src/events/effects_apply.rs:480-497`
- **True Root Cause & Proof**: Verified in `y200_prestate.json`: `28/28` hidden places store their slot in typed `PlaceRecord.slot` (`import_keys.rs` strips `"slot"` from `extras`). `effects_apply.rs:480-497` queries `pl.extras.get("slot")`, always failing to match slot-targeted `reveal_place` effects.
- **Fix Spec**: Match `pl.slot.as_deref().or_else(|| pl.extras.get("slot").and_then(Value::as_str))`.

### `RC504-P2-03` [Sub-Lane: `4A`] — Negative `budget_frac` `linh_thach` scales by `linh_thach_loss_max` without `c_kv` (2x underestimate) + mixed-sign/`0.0` clamp bugs
- **Sources**: `H09:R5-H09-10`
- **Location**: `v2/crates/sim-story/src/events/materialize.rs:316-368`, `src/events/effects_apply.rs:97-105`
- **True Root Cause & Proof**: Oracle `event_template_source.gd:2242`, `event_context.gd:110`, and `event_validator.gd:443-446` scale negative `budget_frac` by the actor's realm-adjusted `c_kv` before applying `linh_thach_loss_max` (`64` live entries affected, currently ~2x too small), and preserve sign boundaries when `min`/`max` span `0.0`.
- **Fix Spec**: Apply `c_kv` scaling to negative `budget_frac` before capping at `linh_thach_loss_max`, and fix the sign-preserving clamp at `materialize.rs:316-368` and `effects_apply.rs:97-105`.

### `RC504-P2-04` [Sub-Lane: `4A`] — `missing_breakthrough_herb` omits elemental `value` potency check and can return `Some("")`; `breakthrough_main_herbs` skips herb check on `ing.usual`
- **Sources**: `N09:P2-03` (plus `story_facts.rs:593-615` sub-item from `H10:P2-09`)
- **Location**: `v2/crates/sim-story/src/events/conditions_custom.rs:631-669`, `src/story_facts.rs:593-615`
- **True Root Cause & Proof**:
  1. Oracle `event_conditions.gd:488-503` validates that a candidate herb satisfies the breakthrough recipe's elemental `value` / potency threshold; `conditions_custom.rs:631-669` accepts any matching-kind herb regardless of potency and can return `Some("")` when a template ID is blank.
  2. `story_facts.rs:593-615` (`breakthrough_main_herbs`) falls back to `ing.usual` without checking `is_herb_entry`, a latent bug if a non-herb `usual` ingredient with large `qty` is authored.
- **Fix Spec**: Add the elemental `value` potency threshold check and guard `!id.is_empty()` in `conditions_custom.rs:631-669` (extracting helper if needed to stay `<= 780` LOC); gate `ing.usual` by `is_herb_entry` in `story_facts.rs:593-615`.

### `RC504-P2-05` [Sub-Lane: `4A`] — Per-season `hook_cnt_*` cap flags use `kind: "var"`, skipped by `EventStore::expire_flags`
- **Sources**: `N09:P2-04`
- **Location**: `v2/crates/sim-story/src/events/pulse.rs:359-376`
- **True Root Cause & Proof**: `EventStore::expire_flags` (`sim-state/src/events.rs:60`) explicitly skips entries with `kind != "flag"`. Writing `hook_cnt_*` counters with `kind: "var"` and `expires_season: Some(...)` causes them to leak in `db.event_store` forever and accumulate unboundedly in saves.
- **Fix Spec**: Write `kind: "flag".to_owned()` (storing the integer count in `value`, which `EventFlagRecord` supports) or prune expired `hook_cnt_*` entries on season rollover.

### `RC504-P2-06` [Sub-Lane: `4A`] — `read_var_bounds` & `seed_story_vars` mishandle imported v1 plain-integer `srec.variables` and float JSON numbers
- **Sources**: `N09:P2-05`
- **Location**: `v2/crates/sim-story/src/events/story_helpers.rs:85-98, 123-144`
- **True Root Cause & Proof**: Verified in `y200_prestate.json`: `event_stories` contains plain integer maps (`"a1": {"bond": 2}`), and Godot exports whole numbers as JSON floats (`2.0`). `story_helpers.rs:85-98, 123-144` expects nested bound objects and uses `.as_i64()` (which returns `None` for `2.0`), silently resetting imported story vars.
- **Fix Spec**: Accept both plain numeric values (`v.as_i64().or_else(|| v.as_f64().map(|f| f.round() as i64))`) and `{ value, min, max }` objects in `read_var_bounds` and `seed_story_vars`.

### `RC504-P2-07` [Sub-Lane: `4A`] — `install_from_game_data` skips partial bundles; `enqueue_story_tie_op` clamps negative debt deltas, drops `allow_taboo`, and coerces unknown ops to `"friend"`
- **Sources**: `N09:P2-06`, `H09:R5-H09-17` (1 duplicate merged)
- **Location**: `v2/crates/sim-story/src/data_cache.rs:112-120, 195-275`
- **True Root Cause & Proof**:
  1. `install_from_game_data` skips caching valid partial `GameData` bundles in tests/overrides that supply only a subset of tables.
  2. `enqueue_story_tie_op` (`:195-275`) applies `strength.max(1)` to `"debt"` ops (turning negative debt repayments into `+1` debt increases!), hardcodes `allow_taboo: false` instead of forwarding the authored flag, and falls through unknown tie kinds to `"friend"`.
- **Fix Spec**: Merge non-empty tables instead of skipping partial bundles (respecting `RC504-P1-19`'s `templates_released` guard); preserve signed deltas for `"debt"`, forward `allow_taboo`, and reject/ignore unknown tie kinds instead of coercing to `"friend"`.

### `RC504-P2-08` [Sub-Lane: `4A`] — `mourning_until` / `mourning_cd_until` pre-check missing in `marriages.rs` and `materialize.rs`, risking half-married state
- **Sources**: `H09:R5-H09-09`
- **Location**: `v2/crates/sim-story/src/cast_life/marriages.rs:202`, `src/events/materialize.rs:59`
- **True Root Cause & Proof**: `sim-world/src/ties/ties_pin.rs:144-152` rejects `dao_lu` pinning when either person has `mourning_until > abs_season` or `mourning_cd_until > abs_season`. Because `marriages.rs:202` and `materialize.rs:59` omit this pre-check, they set `spouse_id` / emit wedding events only for `S8b` to reject the tie, leaving half-married actors with `spouse_id` set and no `dao_lu` tie.
- **Fix Spec**: Add a shared `is_in_mourning(person, abs_season)` check matching `ties_pin.rs:144-152` to `can_pair_marry_ex` (`marriages.rs:202`) and `OfferDaoLu` materialization (`materialize.rs:59`).

### `RC504-P2-09` [Sub-Lane: `4A`] — `tick_s8_natal_sync` mutates dead/player records, pauses unequipped natal items instead of clearing bonds, writes `None` instead of `Some(-1)`, and mishandles `anchor == Some(-1)`
- **Sources**: `N09:P2-02`
- **Location**: `v2/crates/sim-story/src/cast_life/natal_sync.rs:71-112`
- **True Root Cause & Proof**: Oracle `build_generator.gd:3467-3498` runs natal-bond sync only on living NPCs (skipping dead people and the player), clears broken bonds on unequipped natal items instead of merely pausing them, records `natal_anchor_season = -1` (not `null`/`None`) for unbonded state, and treats `anchor == -1` distinctly from `0`.
- **Fix Spec**: Port `build_generator.gd:3467-3498` directly: skip `!p.alive || p.is_player`, clear unequipped natal bindings, write `Some(-1)` sentinel on reset, and handle `Some(-1)` explicitly.

### `RC504-P2-10` [Sub-Lane: `4A`] — `cast_life/courtship.rs` branch war-string, empty-branch, sect-key, solitary-vow, `force_succession`, and `dao_lu` guard parity gaps
- **Sources**: `N09:P2-07`, `H09:R5-H09-11` (1 duplicate merged)
- **Location**: `v2/crates/sim-story/src/cast_life/courtship.rs:126-162, 239, 402-430, 498-534`
- **True Root Cause & Proof**:
  1. `select_courtship_branch` (`:126-162`) expects boolean `requires_sect_war`, ignoring string `"war"` and `"peace"` values used in `cast_life_events.json` (`cast_life_engine.gd:1106-1109`).
  2. Proceeds on `BranchPick::Empty` instead of aborting/stalling (`cast_life_engine.gd:972`).
  3. Compares raw `arc.sect_a`/`arc.sect_b` instead of current live `sect_id`s.
  4. Clears `"solitary"` trait/flag alongside `"vowed"` when only `"vowed"` should clear.
  5. Passes mismatched arguments to `force_succession` when a sect leader leaves.
  6. `apply_courtship_ties` omits `dao_lu` single/mourning guard.
- **Fix Spec**: Split `leave_sect`/`apply_courtship_ties` into `src/cast_life/courtship_ops.rs` (for `courtship.rs` 739 LOC headroom) and fix all 6 parity items against `cast_life_engine.gd:972, 1106-1109, 2140-2210`.

### `RC504-P2-11` [Sub-Lane: `4A`] — `cast_life/scenarios.rs` RNG key, `min_avg_realm`/`triumph`/`once_per_pair`, `min_friend` integer division, `.take(24)` cap, claim owner, and event metadata gaps
- **Sources**: `H09:R5-H09-12` *(note: enmity `soft_s` sub-claim refuted via `cast_life_engine.gd:1855` — see Refuted Sub-Claims)*
- **Location**: `v2/crates/sim-story/src/cast_life/scenarios.rs:118-184, 341-356, 418, 612`
- **True Root Cause & Proof**:
  1. Drops `pair_key` from the outcome RNG seed, causing identical rolls across distinct pairs in the same season.
  2. Omits `min_avg_realm`, `triumph`, and `once_per_pair` scenario gates.
  3. Computes `min_friend` with integer `/ 100` truncation (`50 / 100 == 0`) instead of `f64 / 100.0`.
  4. `.take(24)` truncates candidate backtracking prematurely.
  5. `is_persisted_claimed` ignores claim owner (blocking legitimate co-ownership/self-reclaim).
  6. Emitted chronicle/event metadata drops participant/place tags.
- **Fix Spec**: Include `pair_key` in the RNG sub-key; implement `min_avg_realm`/`triumph`/`once_per_pair`; use `f64` division for `min_friend`; remove the `.take(24)` cap (bounding work via deterministic pair iteration); check claim owner in `is_persisted_claimed`; populate full event metadata.

### `RC504-P2-12` [Sub-Lane: `4A`] — `cast_life/scenario_effects.rs` trait array/permanent/bucket routing, `grant_gear` value/named, `ties_add` `allow_vow_break`, and `clear_world_flags`
- **Sources**: `H09:R5-H09-13`
- **Location**: `v2/crates/sim-story/src/cast_life/scenario_effects.rs:31-145`
- **True Root Cause & Proof**: Scenario effect application misses array-valued trait specs, permanent vs temporary bucket routing (`traits` vs `gained_traits`), `grant_gear` value/named fields, `allow_vow_break` on `ties_add`, and `clear_world_flags` cleanup.
- **Fix Spec**: Support both string and array trait specs with proper permanent/gained bucket routing, forward `grant_gear` value/named fields, pass `allow_vow_break` on `ties_add`, and process `clear_world_flags`.

### `RC504-P2-13` [Sub-Lane: `4A`] — `scripted` `add_tech` array/layer clamp, `technique_dissemination` `"tech"` alias/cap/claims, and `grant_or_upgrade_tech` parity gaps
- **Sources**: `H09:R5-H09-14`
- **Location**: `v2/crates/sim-story/src/scripted/mutations.rs:214-224`, `src/scripted/world_ops.rs:345-450`
- **True Root Cause & Proof**: Against oracle `scripted_world_events.gd:1591-1690`:
  1. `add_tech` ignores array inputs and fails to clamp `.layer` within valid technique layer bounds.
  2. `technique_dissemination` misses the `"tech"` field alias, omits `recipients.clamp(0, 8)`, and skips `ActorClaims` check.
  3. `grant_or_upgrade_tech` omits `tech_templates` lookup, manual creation, typed `PersonTechDefRecord` attachment, and `mark_hook_dirty`.
- **Fix Spec**: Port `scripted_world_events.gd:1591-1690` for all three helpers (`add_tech`, `technique_dissemination`, `grant_or_upgrade_tech`) using typed `PersonTechDefRecord`.

### `RC504-P2-14` [Sub-Lane: `4A`] — `scripted` truce overwrite/fallen-sect skip, `royal_marriage` stale `s.truce[dst]`, and `market_shock` default duration `8` vs `4`
- **Sources**: `H09:R5-H09-15`
- **Location**: `v2/crates/sim-story/src/scripted/extra_mutations.rs:100, 303-343`, `src/scripted/world_ops.rs:299-332`
- **True Root Cause & Proof**:
  1. `apply_sect_war_end` overwrites a longer existing truce with a shorter one (`max` required) and fails to skip fallen sects.
  2. `royal_marriage` calls `set_pact` without clearing stale `s.truce[dst]` (`sect_politics.gd:1540-1543`).
  3. `market_shock` defaults omitted `duration` to `8` seasons instead of v1's `4` (`scripted_world_events.gd:1134`).
- **Fix Spec**: Use `cur.max(truce_seasons)` and skip fallen sects in `apply_sect_war_end`; remove `s.truce[dst]` symmetrically on `royal_marriage` pact creation; change default shock duration to `4`.

### `RC504-P2-15` [Sub-Lane: `4A`] — `scripted` numeric `realm`/unknown slug -> `0`, string `home`, `clear_world_flags`, and `find_fallback_actor` `authored_rank`/`has_later_elder`
- **Sources**: `H09:R5-H09-16`
- **Location**: `v2/crates/sim-story/src/scripted/mutations.rs:168, 211, 313`, `src/scripted/mod.rs:665-715`
- **True Root Cause & Proof**: Against oracle `scripted_world_events.gd:412-419, 1650-1661`:
  1. `realm` mutation ignores numeric values and coerces unknown realm slugs to `0` (demoting cultivators to Luyện Khí 0!).
  2. `home` mutation fails on string place IDs.
  3. `clear_world_flags` is ignored in scripted event execution.
  4. `find_fallback_actor` ignores typed `authored_rank` and omits the `has_later_elder` check (`:412-419`).
- **Fix Spec**: Parse numeric & canonical slug realms (skipping mutation on unknown slug instead of writing `0`); parse string `home` via `parse_place_id_any`; execute `clear_world_flags`; update `find_fallback_actor` (in new `src/scripted/actors.rs`) to check `authored_rank` and `has_later_elder`.

### `RC504-P2-16` [Sub-Lane: `4A`] — Misc event/arrival edges: `housekeeping.rs` `active_stage`/`on_root_death`, `materialize.rs` `(1200,0)` clock fallback, and `arrivals.rs` `age <= 35.0` / `spouse_id`-only filter
- **Sources**: `H09:R5-H09-19`
- **Location**: `v2/crates/sim-story/src/events/housekeeping.rs:124`, `src/events/materialize.rs:293`, `src/cast_life/arrivals.rs:272-286`
- **True Root Cause & Proof**:
  1. `housekeeping.rs:124` omits `active_stage != ds` guard and `on_root_death` handling when cleaning up stories with dead actors.
  2. `materialize.rs:293` falls back to hardcoded `(1200, 0)` when clock is absent instead of `(0, 0)` / `abs_season_of_db`.
  3. `arrivals.rs:272-286` filters marriage candidates by `age <= 35.0` and `spouse_id.is_none()`, diverging from oracle `cast_life_engine.gd:536` which has no `<= 35.0` age cap and checks `_has_any_dao_lu` (both `spouse_id` and `dao_lu` ties).
- **Fix Spec**: Add `active_stage != ds` and `on_root_death` check in `housekeeping.rs:124`; use `abs_season_of_db` in `materialize.rs:293`; remove the `age <= 35.0` cap and check `_has_any_dao_lu` in `arrivals.rs:272-286`.

### `RC504-P2-17` [Sub-Lane: `4B`] — Great-Power score reads nonexistent `sect.extras["track_sum"]` instead of summing typed `sect.levels`
- **Sources**: `N10:P2-01`
- **Location**: `v2/crates/sim-story/src/agency/dynamic_ages_score.rs:301-304`
- **True Root Cause & Proof**: Oracle `dynamic_ages_engine.gd:960-966` computes a sect's development score by summing `sect.levels.values()`. `dynamic_ages_score.rs:301-304` reads `sect.extras.get("track_sum")`, which never exists in `SectRecord`, zeroing the development component of every sect's Great-Power score.
- **Fix Spec**: Sum `sect.levels.values().copied().sum::<i64>() as f64` (falling back to `extras["track_sum"]` only if `levels` is empty).

### `RC504-P2-18` [Sub-Lane: `4B`] — Quest `"reach"` stage ignores `target_stage` and `target_stat`
- **Sources**: `N10:P2-02`, `H10:P1-05` (1 duplicate merged; `H10:P1-05` **downgraded P1 -> P2**: live `quest_templates.json` has `2` `reach` stages, both using `target_level`)
- **Location**: `v2/crates/sim-story/src/quests/stages.rs:377-400`, `src/quests/generator.rs:631-633`
- **True Root Cause & Proof**: Oracle `quest_rules.gd:511-531` evaluates `"reach"` stages against `target_stage` (minor realm stage), `target_stat` (named cultivation/body/soul stat threshold), and `target_level` (major realm). `stages.rs:377-400` and `generator.rs:631-633` only wire `target_level`, forcing a major-realm breakthrough for any future `target_stage`/`target_stat` quest.
- **Fix Spec**: Carry `target_stage: Option<i64>` and `target_stat: Option<(String, f64)>` (or structured fields) on `QuestStageMeta` and evaluate all three conditions in `stages.rs:377-400` matching `quest_rules.gd:511-531`.

### `RC504-P2-19` [Sub-Lane: `4B`] — Quest completion double-counts defense bounty standing, applies Formula E on `"board"` quests & peaceful `target_id`s, and drops `legendary_rarity_bonus`
- **Sources**: `N10:P2-03`
- **Location**: `v2/crates/sim-story/src/quests/board.rs:185`, `src/quests/service.rs:555-642`
- **True Root Cause & Proof**:
  1. Defense bounties grant `+6` standing both via stage reward and completion bonus (`6 + 6 = 12` vs v1 `6`).
  2. `service.rs:555-642` applies Formula E (combat/hostile enmity ripple) on `"board"` quests and peaceful `target_id`s (courier/social quests), fabricating unearned hatred.
  3. When `cfg_cap` is `Some(...)`, `legendary_rarity_bonus` is skipped instead of added prior to clamping.
- **Fix Spec**: Award defense bounty standing once; restrict Formula E to hostile/combat targets (`!is_board_peaceful`); apply `legendary_rarity_bonus` before final rarity cap.

### `RC504-P2-20` [Sub-Lane: `4B`] — Board `major_contact` rumor leads cap `2` vs config `1`, and `reoffer_cooldown_failed: 16` never applied on abandon/expiry
- **Sources**: `H10:P2-09` (`quests/` half; `succession.rs:60` refuted, `succession.rs:244,277` in `RC504-P1-24`, `story_facts.rs:593-615` in `RC504-P2-04`)
- **Location**: `v2/crates/sim-story/src/quests/board.rs:225`, `src/quests/service_deadlines.rs`
- **True Root Cause & Proof**: `assets/data/quest_rules.json` defines `board_major_rumor_leads_max: 1` and `reoffer_cooldown_failed: 16`. `board.rs:225` hardcodes `2`, and `service_deadlines.rs` never writes the failed/abandoned re-offer cooldown into `w_quest_meta`.
- **Fix Spec**: Read `board_major_rumor_leads_max` from `quest_rules` (default `1`) in `board.rs:225`, and write `abs_season + reoffer_cooldown_failed` into `w_quest_meta` on both `abandon_quest` and deadline expiration in `service_deadlines.rs`.

### `RC504-P2-21` [Sub-Lane: `4B`] — `dialogue_voice` misroutes `cold` register (`rank <= 1 -> "hostile"`), drops `region_id`/`world_flags`/`bond_ties`, ignores `visual_age_band`, and `verbs.rs` leaves `target_cast_key` empty
- **Sources**: `N10:P2-04`, `H10:P2-04` (1 duplicate merged)
- **Location**: `v2/crates/sim-story/src/interaction/dialogue_voice.rs:55-71, 209, 325-420`, `src/interaction/verbs.rs:509`
- **True Root Cause & Proof**:
  1. `dialogue_voice.rs:55-71` collapses `rank <= 1` to `"hostile"`, making `tone:cold:{senior|peer|junior}` (`sim-rules/src/text/bilingual.rs:607`) unreachable.
  2. `select_greeting_line_ex` omits `region_id`, `world_flags`, and `bond_ties` from the scoring context, disabling regional, world-event, and tie-specific greetings.
  3. `speaker_looks_young` (`:209`) checks raw age only and ignores `visual_age_band`.
  4. `verbs.rs:509` passes `""` as `target_cast_key` instead of `target.cast_key`, disabling authored-character custom dialogue lines.
- **Fix Spec**: Map `rank == 0 -> "hostile"`, `rank == 1 -> "cold"` matching `bilingual.rs:607`; pass `region_id`, `world_flags`, and `bond_ties` into `select_greeting_line_ex`; honor `visual_age_band` in `speaker_looks_young`; pass `target.cast_key.as_deref().unwrap_or("")` at `verbs.rs:509`.

### `RC504-P2-22` [Sub-Lane: `4B`] — Agency soft-demotion fails to refresh `last_notable_season` (2-tier collapse in 2 seasons) & travel branch skips `tier`/`sticky_tier`/`ambitions` sync
- **Sources**: `N10:P2-05`
- **Location**: `v2/crates/sim-story/src/agency/mod.rs:368-378, 510-529, 564-588`
- **True Root Cause & Proof**:
  1. When an NPC soft-demotes one agency tier (`:368-378`), `last_notable_season` is not refreshed to `abs_season`, so on the very next tick the staleness threshold fires again and drops them a second tier immediately (collapsing 2 tiers in 2 seasons).
  2. When launching travel (`:510-529, 564-588`), the early return skips syncing `tier`, `sticky_tier`, and `ambitions` onto the agency record.
- **Fix Spec**: Extract tier-decay and state-sync helpers into `src/agency/tier_sync.rs` (keeping `src/agency/mod.rs <= 780` LOC, currently 772); refresh `last_notable_season = abs_season` on soft-demotion; invoke state sync before returning from the travel branch.

### `RC504-P2-23` [Sub-Lane: `4B`] — Dynamic Ages era seed rotation omits `epoch_bucket` and includes `"great_compact"`; `resolve_ruin_delve` skips alive check
- **Sources**: `N10:P2-07`
- **Location**: `v2/crates/sim-story/src/agency/dynamic_ages_score.rs:178-199`, `src/agency/dynamic_ages_ruins.rs:314-365`
- **True Root Cause & Proof**:
  1. Oracle `dynamic_ages_engine.gd:793-799` mixes `epoch_bucket` into the deterministic era seed and excludes `"great_compact"` from the initial/rotated pool. `dynamic_ages_score.rs:178-199` omits `epoch_bucket` (repeating identical sequences across epochs) and includes `"great_compact"`.
  2. `resolve_ruin_delve` (`dynamic_ages_ruins.rs:314-365`) never verifies `delver.alive`, letting dead actors delve ruins and claim loot.
- **Fix Spec**: Add `epoch_bucket` to the era RNG key and exclude `"great_compact"` from the seed pool; reject `!delver.alive` at the top of `resolve_ruin_delve`.

### `RC504-P2-24` [Sub-Lane: `4B`] — `dynamic_ages_gp` war key mismatch (`"a"`/`"d"` only), `form_ruin_with_cfg` player-HT `Holder::Npc` bug, and missing `"stash:"` prefix on persisted `stash_acct`
- **Sources**: `H10:P2-08`
- **Location**: `v2/crates/sim-story/src/agency/dynamic_ages_gp.rs:78-94`, `src/agency/dynamic_ages_ruins.rs:128-135, 165-176, 213`
- **True Root Cause & Proof**:
  1. `dynamic_ages_gp.rs:78-94` inspects only `"a"`/`"d"` war keys, missing `"attacker"`/`"defender"` / `"side_a"`/`"side_b"` forms stored in `w_wars`.
  2. `form_ruin_with_cfg` (`:128-135, 165-176`) accesses `Holder::Npc(pid)` unconditionally instead of checking `db.ledger.player_id() == Some(pid)` -> `Holder::Player` (unlike `resolve_ruin_delve:379-383`), failing to move a fallen Hóa Thần player's LT into the ruin stash.
  3. Line 213 persists `"stash_acct": "ruin:<id>"` without v1's `"stash:"` prefix (`dynamic_ages_engine.gd:1349`), breaking v1-schema consumers/exports.
- **Fix Spec**: Accept all canonical war-side keys in `dynamic_ages_gp.rs:78-94`; use `Holder::for_person(db, pid)` (checking `player_id`) in `form_ruin_with_cfg`; write `"stash:ruin:<id>"` at `:213` (readers already strip `"stash:"`).

### `RC504-P2-25` [Sub-Lane: `4B`] — `forced_arc_family` consumes marker when capped and checks `is_protected_sworn_sibling_pair` instead of `is_protected_close_bond_pair`
- **Sources**: `H10:P2-07`
- **Location**: `v2/crates/sim-story/src/agency/arcs.rs:399-412`
- **True Root Cause & Proof**: When active arcs are already at cap, `arcs.rs:399-412` clears the pending `forced_arc_family` marker anyway (silently losing player/sandbox-triggered arcs), and filters pairs with `is_protected_sworn_sibling_pair` instead of `is_protected_close_bond_pair` (allowing hostile arcs between spouses/masters/close kin).
- **Fix Spec**: Consume `forced_arc_family` only after an arc is actually spawned (or defer until a slot opens), and gate hostile forced arcs with `is_protected_close_bond_pair`.

### `RC504-P2-26` [Sub-Lane: `4B`] — Evergreen forced cycles collide with natural `st.counts`, `scale_gap` omits `grand_gathering`/`prodigy_wave`, and `beast_tide_active` flag is never cleared/trimmed
- **Sources**: `N10:P2-08`
- **Location**: `v2/crates/sim-story/src/evergreen/mod.rs:116-168, 180-235`, `src/evergreen/state.rs:251-276`
- **True Root Cause & Proof**:
  1. Forced cycles increment `st.counts` using the same counter as natural cycles, suppressing subsequent natural cycles.
  2. `scale_gap` (`mod.rs:180-235`) omits `"grand_gathering"` and `"prodigy_wave"` (oracle `evergreen_world_cycles.gd:400-404`), leaving them unscaled by storyteller cadence rules.
  3. `beast_tide_active` world flag and defense-bounty state in `state.rs:251-276` are never cleared when a beast tide ends, leaving permanent beast-tide effects active.
- **Fix Spec**: Track forced triggers separately from natural `st.counts`; include `"grand_gathering"` and `"prodigy_wave"` in `scale_gap`; clear `beast_tide_active` and stale defense-bounty metadata when the tide expires.

### `RC504-P2-27` [Sub-Lane: `4B`] — `refresh_lender_loan_flags` is dead code; loan write-offs leak `owes_loan`/`owes_loan_overdue` forever & repay clears them unconditionally
- **Sources**: `N10:P2-09`, `H10:P2-01` (1 duplicate merged)
- **Location**: `v2/crates/sim-story/src/interaction/service.rs:185-205`, `src/interaction/verb_loans.rs:42-81, 370-371`
- **True Root Cause & Proof**: `refresh_lender_loan_flags` (`verb_loans.rs:42-81`) exists to recompute `owes_loan` and `owes_loan_overdue` from all remaining open loans between borrower and lender, but is never called:
  1. Loan write-offs (`service.rs:185-205`) never clear `owes_loan` / `owes_loan_overdue`, leaving NPCs permanently treating the borrower as in default.
  2. Single-loan repayment (`verb_loans.rs:370-371`) unconditionally removes both flags even when the borrower still holds a second unpaid/overdue loan with the same lender.
- **Fix Spec**: Call `refresh_lender_loan_flags(db, borrower, lender)` after every loan creation, repayment, overdue transition, and write-off, removing the unconditional flag clears.

### `RC504-P2-28` [Sub-Lane: `4B`] — No pre-validation or rollback on partial transactional failure in `exec_verb_from_data`
- **Sources**: `H10:P2-02`
- **Location**: `v2/crates/sim-story/src/interaction/verbs.rs:315-355`
- **True Root Cause & Proof**: `exec_verb_from_data` applies effects sequentially in a loop and returns `Err` mid-way if a later effect fails (e.g. insufficient LT or invalid item), leaving earlier side effects (attitude shifts, flags, cooldowns, talk slots) committed.
- **Fix Spec**: Pre-validate all cost/transfer/item preconditions before mutating state (especially LT transfers, item removals, and talk-slot consumption), so failed verbs abort cleanly with zero partial mutations.

### `RC504-P2-29` [Sub-Lane: `4B`] — Temporary `set_flag` effects become permanent on `npc.interaction_flags` AND `gift_cnt_*`/`greet_cnt_*`/`talk_cnt_*` use `kind: "var"` so `expire_flags` leaks them forever
- **Sources**: `H10:P2-03` (+ newly exposed `verb_effects.rs:127`, `verbs.rs:420, 449`)
- **Location**: `v2/crates/sim-story/src/interaction/verb_effects.rs:124-134, 339-358`, `src/interaction/verbs.rs:209-231, 417-458`
- **True Root Cause & Proof**:
  1. `verb_effects.rs:339-358` writes temporary `set_flag` effects with `ttl_seasons` as bare `Value::Bool(true)` on `npc.interaction_flags` without storing an expiry season, so `verbs.rs:209-231` treats them as permanent forever.
  2. Newly verified during interrogation: `gift_cnt_*` (`verb_effects.rs:127`), `greet_cnt_*` (`verbs.rs:420`), and `talk_cnt_*` (`verbs.rs:449`) all write `EventFlagRecord { kind: "var", expires_season: Some(...), .. }` into `db.event_store`. Because `EventStore::expire_flags` (`sim-state/src/events.rs:60`) ignores `kind != "flag"`, all three per-season interaction counters leak unboundedly across the entire playthrough (identical root cause to `RC504-P2-05`).
- **Fix Spec**:
  1. Store `{ "value": true, "expires_season": abs_season + ttl }` (or write timed `kind: "flag"` records in `db.event_store`) for temporary `set_flag` effects and check/prune expiry in `verbs.rs:209-231` and `season_tick.rs`.
  2. Switch `gift_cnt_*`, `greet_cnt_*`, and `talk_cnt_*` to `kind: "flag"` (storing the count in `value`) so `EventStore::expire_flags` automatically prunes them each season.

### `RC504-P2-30` [Sub-Lane: `4B`] — `teach_yr_` flag check ignores `expires_season`
- **Sources**: `H10:P2-06` (`sim-rules/src/character/stat_sheet_phases.rs:388-406` `interaction_buffs` half in Cross-Crate Handoffs)
- **Location**: `v2/crates/sim-story/src/interaction/verb_effects.rs:269`, `src/interaction/verb_effects_ext.rs:25`
- **True Root Cause & Proof**: Both sites test only whether a `teach_yr_*` flag key exists in `db.event_store` without checking `rec.expires_season.is_none_or(|exp| exp > abs_season)`, so an unpruned expired flag still blocks teaching until the next `expire_flags` pass.
- **Fix Spec**: Check `expires_season` (`exp > abs_season`) whenever querying `teach_yr_*` flags in `verb_effects.rs:269` and `verb_effects_ext.rs:25`.

---

## P3 Root Causes (18: 9 in `4A`, 9 in `4B`)

### `RC504-P3-01` [Sub-Lane: `4A`] — Legacy `"pl<N>"` place IDs rejected in 3 lookups instead of using `parse_place_id_any`
- **Sources**: `N09:P3-01`
- **Location**: `v2/crates/sim-story/src/cast_life/scenarios.rs:237`, `src/events/materialize.rs:216`, `src/scripted/extra_mutations.rs:154`
- **True Root Cause & Proof**: All 3 sites parse place IDs strictly as `"l<N>"`, rejecting legacy v1 `"pl<N>"` place IDs supported elsewhere via `parse_place_id_any`.
- **Fix Spec**: Replace strict `"l"` parsing with `parse_place_id_any` at all 3 sites.

### `RC504-P3-02` [Sub-Lane: `4A`] — `StoryFacts.cast_dao` built on every `from_game_data` snapshot but never consulted
- **Sources**: `N09:P3-02`
- **Location**: `v2/crates/sim-story/src/story_facts.rs:47, 101-114, 147, 241-261`
- **True Root Cause & Proof**: `StoryFacts::from_game_data` allocates and populates `cast_dao` on every snapshot, yet `scripted_way` (`:241-261`) never consults it.
- **Fix Spec**: Either consult `cast_dao` in `scripted_way` (if v1 uses it as a fallback way map) or delete the dead field and construction loop.

### `RC504-P3-03` [Sub-Lane: `4A`] — `events/validator.rs:550` deep-clones full `EventEngine` inside NPC loop & stale `<= 500` LOC doc comment
- **Sources**: `N09:P3-03`, `H09:R5-H09-20` (1 duplicate merged)
- **Location**: `v2/crates/sim-story/src/events/validator.rs:550`, `tests/story_engine_events.rs:2`
- **True Root Cause & Proof**: `validator.rs:550` calls `engine.clone()` (deep-cloning all template maps and active story tables) per NPC-started story; `tests/story_engine_events.rs:2` carries a stale `<= 500` LOC header comment (project limit is `<= 780`).
- **Fix Spec**: Pass `&EventEngine` / `&TemplateLibrary` by reference (or hoist `Arc`) out of the loop in `validator.rs:550`, and update the stale comment in `tests/story_engine_events.rs:2`.

### `RC504-P3-04` [Sub-Lane: `4A`] — `scripted/extra_mutations.rs:80-82` never prunes expired `w_market_shocks["items"]`
- **Sources**: `H09:R5-H09-21`
- **Location**: `v2/crates/sim-story/src/scripted/extra_mutations.rs:80-82`
- **True Root Cause & Proof**: New shocks are appended to `w_market_shocks["items"]`, but expired entries (`until_season < abs_season`) are never pruned on write, causing unbounded save growth.
- **Fix Spec**: Retain only entries with `until_season >= abs_season` when pushing a new market shock.

### `RC504-P3-05` [Sub-Lane: `4A`] — Misleading `truce_until` parameter name in `apply_pairwise_sect_change_ex`
- **Sources**: `X03:P3-04`
- **Location**: `v2/crates/sim-story/src/scripted/extra_mutations.rs:395, 427-436`
- **True Root Cause & Proof**: Parameter is named `truce_until`, implying an absolute season timestamp, while callers pass (and `s.truce` stores) a relative countdown `truce_seasons`.
- **Fix Spec**: Rename parameter to `truce_seasons` and document its relative countdown semantics.

### `RC504-P3-06` [Sub-Lane: `4A`] — Redundant war/shock scans in `scenarios.rs` & unseeded queue RNG in `events/engine.rs`
- **Sources**: `H09:R5-H09-22`
- **Location**: `v2/crates/sim-story/src/cast_life/scenarios.rs:43, 329, 548, 623`, `src/events/engine.rs:256, 309`
- **True Root Cause & Proof**: `scenarios.rs` re-scans war/shock tables per candidate instead of caching per tick (updating only on mutation), and `engine.rs:256, 309` uses a fixed seed instead of seeding from `(world_seed, abs_season, event_id)`.
- **Fix Spec**: Cache war/shock lookup sets once per `tick_s8_scenarios` (invalidating on write); derive deterministic per-event RNG seeds in `engine.rs:256, 309`.

### `RC504-P3-07` [Sub-Lane: `4A`] — Ignored `clear_world_flags` in `courtship.rs`/`arrivals.rs` & `convert.rs:55` clamps `season: -1` to `0`
- **Sources**: `H09:R5-H09-23`
- **Location**: `v2/crates/sim-story/src/cast_life/courtship.rs:249`, `src/cast_life/arrivals.rs:469`, `src/cast_life/convert.rs:55`
- **True Root Cause & Proof**: `clear_world_flags` fields on courtship/arrival defs are parsed and ignored; `convert.rs:55` clamps `season: -1` ("any season" sentinel) to `0` (Spring only).
- **Fix Spec**: Process `clear_world_flags` in `courtship.rs` and `arrivals.rs`; store `season: Option<i64>` (`None` for `< 0`) in `convert.rs:55`.

### `RC504-P3-08` [Sub-Lane: `4A`] — `end_story` omits `other` in `people` & `resolver.rs:407,417` stat evade approximation
- **Sources**: `H09:R5-H09-24`
- **Location**: `v2/crates/sim-story/src/events/engine.rs:634`, `src/events/resolver.rs:407, 417`
- **True Root Cause & Proof**: `end_story` emits history/chronicle records with only `root` in `people`, omitting `other`; `resolver.rs:407,417` approximates stat evade checks without the v1 scale factor.
- **Fix Spec**: Include `other` in `end_story`'s `people` vector when present; align evade formula at `resolver.rs:407,417` with `event_resolver.gd`.

### `RC504-P3-09` [Sub-Lane: `4A`] — Hardcoded `seasons_per_year = 4` across 4 `4A` sites & discarded `set_person_sect` `Result` in `courtship.rs:498`
- **Sources**: `H09:R5-H09-25`
- **Location**: `v2/crates/sim-story/src/story_facts.rs:554`, `src/scripted/mod.rs:164`, `src/events/materialize.rs:293`, `src/events/conditions_custom.rs:665`, `src/cast_life/courtship.rs:498`
- **True Root Cause & Proof**: Four sites hardcode `4` instead of using a single `SEASONS_PER_YEAR` constant/helper, and `courtship.rs:498` silently discards `let _ = db.set_person_sect(...)`.
- **Fix Spec**: Centralize `pub const SEASONS_PER_YEAR: i64 = 4;` (or config helper) and inspect/guard the `Result` of `db.set_person_sect` in `courtship.rs:498`.

### `RC504-P3-10` [Sub-Lane: `4B`] — Unused import `sim_core::IdKey` in `quests/service_deadlines.rs` (fails `-D warnings`)
- **Sources**: `N10:P3-02`
- **Location**: `v2/crates/sim-story/src/quests/service_deadlines.rs:129`
- **True Root Cause & Proof**: `use sim_core::IdKey;` at line 129 is unused and triggers a compiler warning that fails CI `-D warnings`.
- **Fix Spec**: Remove the unused `use sim_core::IdKey;` import.

### `RC504-P3-11` [Sub-Lane: `4B`] — Omitted JSON tuning knobs `ambush_weight_min` and `greedy_loss_att: -3` in `verb_effects_ext.rs`
- **Sources**: `N10:P3-03`
- **Location**: `v2/crates/sim-story/src/interaction/verb_effects_ext.rs:202-207, 305`
- **True Root Cause & Proof**: `apply_run_threat` ignores `ambush_weight_min` from `npc_interactions.json`, and `apply_wager_stones` omits `greedy_loss_att` (`-3`).
- **Fix Spec**: Read both tuning knobs from `npc_interactions.json` (with v1 defaults) in `verb_effects_ext.rs:202-207, 305`.

### `RC504-P3-12` [Sub-Lane: `4B`] — `past_su_do` succession check inspects only `master_id` object entries
- **Sources**: `N10:P3-04`
- **Location**: `v2/crates/sim-story/src/succession.rs:139-147`
- **True Root Cause & Proof**: `sim-world/src/ties/ties_pin.rs:24-29` stores `past_su_do` entries as plain strings or objects with `master_id`/`id`/`other_id`. `succession.rs:139-147` checks only `obj["master_id"]`, missing string and `id`/`other_id` forms.
- **Fix Spec**: Extract candidate ID from `Value::String`, `obj["master_id"]`, `obj["id"]`, or `obj["other_id"]` matching `ties_pin.rs:24-29`.

### `RC504-P3-13` [Sub-Lane: `4B`] — Fallback `interact_npc` reads unwired `w_locale` (always `"en"`)
- **Sources**: `X03:P3-03` (`sim-session/src/actions/story.rs:517-520` `season_time_used` mirror half in Cross-Crate Handoffs)
- **Location**: `v2/crates/sim-story/src/interaction/service.rs:326-331`
- **True Root Cause & Proof**: `interact_npc` looks up `db.world.extras.get("w_locale")` (which is never populated by `sim-session`), silently falling back to `"en"` for non-English sessions.
- **Fix Spec**: Accept an explicit `locale: &str` parameter (or default via `interact_npc_with_locale`, wired from `sim-session` in Handoff #6).

### `RC504-P3-14` [Sub-Lane: `4B`] — Unported `dynamic_ages.json` sections (`hegemon_overextension`, `era_soft_jitter_min/max`)
- **Sources**: `H10:P3-02`
- **Location**: `v2/crates/sim-story/src/agency/dynamic_ages.rs`, `src/agency/dynamic_ages_score.rs`
- **True Root Cause & Proof**: `assets/data/dynamic_ages.json` and v1 `dynamic_ages_engine.gd:66-67, 110-124` configure `hegemon_overextension` (`extra_coalition_friction`, `coalition_friction_cap_overext`, schism bonuses) and `era_soft_jitter_min/max`, neither of which is wired into `dynamic_ages*.rs`.
- **Fix Spec**: Parse and wire `hegemon_overextension` and `era_soft_jitter_min/max` into `dynamic_ages.rs` / `dynamic_ages_score.rs` (keeping both `<= 780` LOC).

### `RC504-P3-15` [Sub-Lane: `4B`] — Stale v1 `cycles.<cid>.last_year` on save & legacy `open_tournament` expiry without timestamp
- **Sources**: `H10:P3-03`
- **Location**: `v2/crates/sim-story/src/evergreen/state.rs:150-170, 330-338`
- **True Root Cause & Proof**: `save_state` preserves v1 `cycles.<cid>.last_year` without updating it on new v2 triggers; `open_tournament` only expires when `open_tournament_until` or `open_tournament_expires` is present (legacy saves without either keep it open forever).
- **Fix Spec**: Keep `cycles.<cid>.last_year` updated on every trigger in `save_state`, and expire timestamp-less legacy `open_tournament` after default tournament duration.

### `RC504-P3-16` [Sub-Lane: `4B`] — Minor quest edge cases (`submit_deliver` deadline, direct-accept co-location, generic rare reward, hardcoded English defense bounty)
- **Sources**: `H10:P3-04`
- **Location**: `v2/crates/sim-story/src/quests/stages.rs:561`, `src/quests/service.rs:134, 649`, `src/quests/board.rs:180`
- **True Root Cause & Proof**: `submit_deliver` omits `deadline_season <= abs_season` check; accepting an `"offered"` quest directly skips co-location validation; `has_rare_reward` synthesizes a bare `"Quest Reward: {title}"` item without template/localization; defense bounty strings at `board.rs:180` are hardcoded English.
- **Fix Spec**: Guard `submit_deliver` against expired deadlines; verify issuer co-location on direct `"offered"` accept; pull rare reward defs from `GameData` templates; localize defense bounty strings via bilingual keys.

### `RC504-P3-17` [Sub-Lane: `4B`] — Minor loan & gift edge cases (swallowed transfer `Err`, NPC-to-NPC overdue loan, `give_gift` `invalid_amount` on excluded `ItemId`)
- **Sources**: `H10:P3-05`
- **Location**: `v2/crates/sim-story/src/interaction/verb_loans.rs:228`, `src/interaction/service.rs:146-149`, `src/interaction/verb_effects.rs:97-105`
- **True Root Cause & Proof**: `apply_loan_issue` swallows `ledger.transfer` `Err` via `.unwrap_or(0.0)` while still consuming talk slot/cooldown; NPC-to-NPC overdue loans skip attitude penalty/follow-up; `give_gift` falls through to `parse::<f64>()` and returns `"invalid_amount"` when given an excluded/protected `ItemId`.
- **Fix Spec**: Propagate `ledger.transfer` `Err` cleanly in `apply_loan_issue`; apply NPC-to-NPC overdue attitude/follow-up rules in `season_tick.rs`; return a distinct `"item_protected"` / `"not_giftable"` error before falling through to numeric LT parsing in `give_gift`.

### `RC504-P3-18` [Sub-Lane: `4B`] — `resolve_ruin_delve` returns caller's `place_id` instead of actual `ruin_id`, `deaths_viol` `.max()` undercount, & `agency/mod.rs` 772 LOC headroom
- **Sources**: `H10:P3-06`
- **Location**: `v2/crates/sim-story/src/agency/dynamic_ages_ruins.rs:334-345`, `src/agency/dynamic_ages_telemetry.rs:375`, `src/agency/mod.rs`
- **True Root Cause & Proof**: When matched by `place_id` fallback, `resolve_ruin_delve` echoes the caller's `place_id` in `ruin_id` instead of the resolved ruin record ID; `deaths_viol` computes `event_duel_kills.max(input.agency_deaths)` which undercounts when non-agency duel kills coincide with agency deaths; `agency/mod.rs` sits at `772` LOC.
- **Fix Spec**: Return the resolved ruin record's actual `ruin_id`; track agency vs non-agency duel deaths without collapsing via `.max()`; split `agency/mod.rs` per `RC504-P2-22`'s `tier_sync.rs` extraction.

---

## Cross-Crate Handoffs

Items from the cross-cutting reports (`R5_N02`, `R5_X03`, `R5_N20`, `R5_H10`) whose root causes live outside `v2/crates/sim-story/` are routed to their owning crates below:

| # | Owning Crate | Source IDs | Exact File:Line | Handoff Summary & Coupling with `sim-story` |
|---:|---|---|---|---|
| 1 | **`sim-data`** | `N02:P1-1` | `v2/crates/sim-data/src/ingest_meta.rs:47-75` | Register bare-ID trait aliases (`data.traits.alias(id, def_id)`) — all 151 live trait IDs are globally unique; omission currently returns `None` at 5 `sim-story` call sites (`story_facts.rs:231`, `interaction/reqs.rs:89`, `verbs.rs:243,361`, `verb_loans.rs:528`) + `sim-session/views/character.rs:577`. |
| 2 | **`sim-data` + `sim-session`** | `N02:P1-4` | `v2/crates/sim-data/src/registry.rs:278-287`, `v2/crates/sim-session/src/actions/story.rs:86-87` | Add `pub templates_released: bool` on `GameData` (set in `release_template_library_duplicates()`) and always supply `ctx.template_lib` in `actions/story.rs`. Pairs with `RC504-P1-19`. |
| 3 | **`sim-session`** | `N20:P0-01` | `v2/crates/sim-session/src/views/story.rs:89-105` | Accept `"active" \| "accepted" \| "open" \| "orphaned" \| "completed" \| "failed" \| "expired" \| "abandoned"` in `QuestsView` and surface player `"offered"` quests in `board_offers`. Pairs with `RC504-P0-16`. |
| 4 | **`sim-session`** | `X03:P1-06`, `X03:P2-08` | `v2/crates/sim-session/src/actions/story.rs:111-252` | Consume `ResolveOutcome.{root_lethal, pending_ascension, pending_unseal}` and route event-choice story chaining through `EventEngine::resolve_event_with_gd` (instead of bypassing `wait_seasons`, stage conditions, and `required_living_scope`). |
| 5 | **`sim-session`** | `X03:P1-11` | `v2/crates/sim-session/src/views/mod.rs:115-127` | Fix `is_truce_active` to treat numeric `sect.truce` as relative countdown `v > 0` (not absolute season `v > abs_season`). Pairs with `RC504-P1-13`. |
| 6 | **`sim-session`** | `X03:P3-02`, `X03:P3-03` | `v2/crates/sim-session/src/actions/world_misc_ops.rs:487-567`, `actions/story.rs:517-520` | Wire `op_scavenge_ruin` to `dynamic_ages_ruins::resolve_ruin_delve` + cargo cap; mirror `person.season_time_used` onto `ctx.session.season_time_used` and pass active session locale to `interact_npc`. Pairs with `RC504-P3-13`. |
| 7 | **`sim-world`** | `X03:P1-01`, `X03:P1-03`, `X03:P1-13`, `X03:P2-09`, `N02:P1-2`, `N02:P1-3`, `N02:P1-5` | `sects/wars_resolve.rs:488-501`, `demographics/mod.rs:154-176`, `pruning/mod.rs:162,230`, `pruning/items_clutter.rs:93`, `sects/politics.rs:338`, `economy/world_money.rs:423`, `provinces/map_change.rs:419-425` | Strip `"mk:"` in `charge_war_cost` (pairs with `RC504-P0-04`/`P0-15`); use `db.switch_player` & always run `settle_death` in `npc_death` (pairs with `RC504-P1-23`); migrate typed-vs-`extras` reads/writes (`w_observer_state`, `w_world_ledgers`, `former_sect_id`, `deserted`, `scars`). |
| 8 | **`sim-rules`** | `H10:P2-06` | `v2/crates/sim-rules/src/character/stat_sheet_phases.rs:388-406` | Check `expires_season > abs_season` when evaluating `interaction_buffs` rather than relying solely on `S8_interaction` pruning. Pairs with `RC504-P2-30`. |
| 9 | **`sim-session` + `sim-state`** | `N02:P1-2`, `N02:P1-5`, `X03:P1-13`, `X03:P2-09` | `actions/dao.rs:272`, `actions/dao_helpers.rs:133`, `views/dao_helpers.rs:127`, `actions/world_misc.rs:167,357`, `actions/world_misc_ops.rs:312`, `worldgen_history.rs:348`, `actions/turn_cult.rs:434,454`, `views/lifecycle_codex.rs:677`, `hydrate_godot/person.rs:239` | Migrate remaining non-`sim-story` `PersonRecord` typed-vs-`extras` sites (`bonus_mastery_points`, `avatar_way_id`, `si_chosen_tag`, `gp_access_toggles`, `prep_choice_presets`, `role`/`clan_id`, `hoa_than_root_tier`/`bare_attempts`, dead-legend milestone hydration). |

---

## Rejected False Positives & Refuted Sub-Claims

### Rejected False Positive (`FALSE_POSITIVES=1`)

- **`H10:P3-01` — `std::fs::File::open` in `tests/story_engine_stories.rs:108` bypasses `clippy.toml` `disallowed-methods`** -> **REJECTED (FALSE POSITIVE)**
  - **Line-Level Proof**: `v2/crates/sim-story/tests/story_engine_stories.rs:107-112` is an integration test binary loading disk fixtures (`y200_prestate.json`, `assets/data/`) to validate simulation parity. `v2/clippy.toml:42-44` bans `std::fs::{read, read_to_string, write}` globally across all crate targets without a `#[cfg(test)]` carve-out, so `File::open` in `tests/` is the intentional fixture-loader idiom, NOT a determinism defect in simulation library code (`src/` has zero `std::fs` calls).

### Refuted Sub-Claims (Documented Inside Parent RCs, Not Counted as Separate FPs)

1. **`H10:P2-09` (`succession.rs:60` allowing `playthrough_mode == "mortal"`)**: **REFUTED**. Verified in `sim-state/src/session_state.rs:242`, `sim-api/src/view_lifecycle.rs:57`, and `sim-session/src/lifecycle.rs:330` that v2 uses `"mortal"` as the canonical non-sandbox/non-observer Continue alias (commented `RC04-P0-09`). Keeping `"mortal" | "continue"` is intentional and required for v2 Karma accrual.
2. **`N09:P1-02` (`mac_tam_phong` blocked by `CLOSED_HIGH_RANKS`)**: **REFUTED**. Verified in `y200_prestate.json` that `mac_tam_phong` (`p1989`, `court_03_glacier_cairn`) has `sect_rank: "truong_lao"` (`authored_rank: "khach_khanh"`, `policy: "sect_restricted"`), whereas `CLOSED_HIGH_RANKS` (`marriages.rs:28`) contains only `["thai_thuong", "retired_head", "tong_chu"]`. The core `RC504-P1-02` defect remains valid via `thang_vo_ta` (`p21`, `court_04`, `tong_chu`) and `van_thanh_le` (`p1978`, `court_03`, stale `authored_rank: "chan_truyen"`).
3. **`H09:R5-H09-12` (claim that v1 skips `Ties.soft_s(...) <= 0` for `"enmity"`)**: **REFUTED**. Verified in oracle `cast_life_engine.gd:1853-1856`: v1 skips only the raw `sd0["s"] <= 0` check for `"enmity"` (line 1853) and STILL enforces `Ties.soft_s(...) <= 0` at line 1855. All other sub-items of `H09:R5-H09-12` are verified in `RC504-P2-11`.

---

## Raw-Input Traceability Matrix (All 126 `sim-story` Inputs)

| Raw Finding ID | Raw Sev | Disposition | Target RC / Status | Sub-Lane |
|---|---|---|---|---|
| `N09:P0-01` | P0 | Root Cause | `RC504-P0-01` | `4A` |
| `N09:P0-02` | P0 | Root Cause | `RC504-P0-04` | `4A` |
| `N09:P1-01` | P1 | Root Cause | `RC504-P1-01` | `4A` |
| `N09:P1-02` | P1 | Root Cause | `RC504-P1-02` | `4A` |
| `N09:P1-03` | P1 | Root Cause | `RC504-P1-03` | `4A` |
| `N09:P1-04` | P1 | Root Cause | `RC504-P1-04` | `4A` |
| `N09:P1-05` | P1 | Root Cause | `RC504-P1-05` | `4A` |
| `N09:P1-06` | P1 | Root Cause | `RC504-P1-06` | `4A` |
| `N09:P1-07` | P1 | Root Cause | `RC504-P1-07` | `4A` |
| `N09:P1-08` | P1 | Root Cause | `RC504-P1-08` | `4A` |
| `N09:P1-09` | P1 | Root Cause | `RC504-P1-10` | `4A` |
| `N09:P1-10` | P1 | Root Cause | `RC504-P1-11` | `4A` |
| `N09:P1-11` | P1 | Root Cause | `RC504-P1-14` | `4A` |
| `N09:P1-12` | P1 | Root Cause | `RC504-P1-18` | `4A` |
| `N09:P2-01` | P2 | Root Cause | `RC504-P2-02` | `4A` |
| `N09:P2-02` | P2 | Root Cause | `RC504-P2-09` | `4A` |
| `N09:P2-03` | P2 | Root Cause | `RC504-P2-04` | `4A` |
| `N09:P2-04` | P2 | Root Cause | `RC504-P2-05` | `4A` |
| `N09:P2-05` | P2 | Root Cause | `RC504-P2-06` | `4A` |
| `N09:P2-06` | P2 | Root Cause | `RC504-P2-07` | `4A` |
| `N09:P2-07` | P2 | Root Cause | `RC504-P2-10` | `4A` |
| `N09:P3-01` | P3 | Root Cause | `RC504-P3-01` | `4A` |
| `N09:P3-02` | P3 | Root Cause | `RC504-P3-02` | `4A` |
| `N09:P3-03` | P3 | Root Cause | `RC504-P3-03` | `4A` |
| `H09:R5-H09-01` | P1 | Merged Duplicate | `RC504-P1-03` | `4A` |
| `H09:R5-H09-02` | P1 | Root Cause | `RC504-P1-15` | `4A` |
| `H09:R5-H09-03` | P1 | Root Cause | `RC504-P1-16` | `4A` |
| `H09:R5-H09-04` | P1 | Root Cause | `RC504-P1-17` | `4A` |
| `H09:R5-H09-05` | P1 | Root Cause (P1->P2) | `RC504-P2-01` | `4A` |
| `H09:R5-H09-06` | P1 | Root Cause | `RC504-P1-09` | `4A` |
| `H09:R5-H09-07` | P1 | Root Cause | `RC504-P1-12` | `4A` |
| `H09:R5-H09-08` | P1 | Merged Duplicate | `RC504-P1-18` | `4A` |
| `H09:R5-H09-09` | P2 | Root Cause | `RC504-P2-08` | `4A` |
| `H09:R5-H09-10` | P2 | Root Cause | `RC504-P2-03` | `4A` |
| `H09:R5-H09-11` | P2 | Merged Duplicate | `RC504-P2-10` | `4A` |
| `H09:R5-H09-12` | P2 | Root Cause | `RC504-P2-11` | `4A` |
| `H09:R5-H09-13` | P2 | Root Cause | `RC504-P2-12` | `4A` |
| `H09:R5-H09-14` | P2 | Root Cause | `RC504-P2-13` | `4A` |
| `H09:R5-H09-15` | P2 | Root Cause | `RC504-P2-14` | `4A` |
| `H09:R5-H09-16` | P2 | Root Cause | `RC504-P2-15` | `4A` |
| `H09:R5-H09-17` | P2 | Merged Duplicate | `RC504-P2-07` | `4A` |
| `H09:R5-H09-18` | P2 | Merged Duplicate | `RC504-P1-08` | `4A` |
| `H09:R5-H09-19` | P2 | Root Cause | `RC504-P2-16` | `4A` |
| `H09:R5-H09-20` | P3 | Merged Duplicate | `RC504-P3-03` | `4A` |
| `H09:R5-H09-21` | P3 | Root Cause | `RC504-P3-04` | `4A` |
| `H09:R5-H09-22` | P3 | Root Cause | `RC504-P3-06` | `4A` |
| `H09:R5-H09-23` | P3 | Root Cause | `RC504-P3-07` | `4A` |
| `H09:R5-H09-24` | P3 | Root Cause | `RC504-P3-08` | `4A` |
| `H09:R5-H09-25` | P3 | Root Cause | `RC504-P3-09` | `4A` |
| `N10:P0-01` | P0 | Root Cause | `RC504-P0-05` | `4B` |
| `N10:P0-02` | P0 | Root Cause | `RC504-P0-06` | `4B` |
| `N10:P0-03` | P0 | Root Cause | `RC504-P0-07` | `4B` |
| `N10:P0-04` | P0 | Root Cause | `RC504-P0-08` | `4B` |
| `N10:P0-05` | P0 | Root Cause | `RC504-P0-09` | `4B` |
| `N10:P0-06` | P0 | Root Cause | `RC504-P0-10` | `4B` |
| `N10:P0-07` | P0 | Root Cause | `RC504-P0-11` | `4B` |
| `N10:P0-08` | P0 | Root Cause | `RC504-P0-12` | `4B` |
| `N10:P0-09` | P0 | Root Cause | `RC504-P0-13` | `4B` |
| `N10:P0-10` | P0 | Root Cause | `RC504-P0-14` | `4B` |
| `N10:P1-01` | P1 | Root Cause | `RC504-P1-20` | `4B` |
| `N10:P1-02` | P1 | Root Cause | `RC504-P1-21` | `4B` |
| `N10:P1-03` | P1 | Merged Duplicate | `RC504-P0-08` | `4B` |
| `N10:P1-04` | P1 | Root Cause | `RC504-P1-22` | `4B` |
| `N10:P1-05` | P1 | Root Cause | `RC504-P1-23` | `4B` |
| `N10:P1-06` | P1 | Root Cause | `RC504-P1-25` | `4B` |
| `N10:P1-07` | P1 | Root Cause | `RC504-P1-26` | `4B` |
| `N10:P1-08` | P1 | Root Cause | `RC504-P1-27` | `4B` |
| `N10:P1-09` | P1 | Root Cause | `RC504-P1-29` | `4B` |
| `N10:P1-10` | P1 | Root Cause | `RC504-P1-30` | `4B` |
| `N10:P1-11` | P1 | Root Cause | `RC504-P1-31` | `4B` |
| `N10:P1-12` | P1 | Root Cause | `RC504-P1-32` | `4B` |
| `N10:P2-01` | P2 | Root Cause | `RC504-P2-17` | `4B` |
| `N10:P2-02` | P2 | Root Cause | `RC504-P2-18` | `4B` |
| `N10:P2-03` | P2 | Root Cause | `RC504-P2-19` | `4B` |
| `N10:P2-04` | P2 | Root Cause | `RC504-P2-21` | `4B` |
| `N10:P2-05` | P2 | Root Cause | `RC504-P2-22` | `4B` |
| `N10:P2-06` | P2 | Merged Duplicate (P2->P1) | `RC504-P1-24` | `4B` |
| `N10:P2-07` | P2 | Root Cause | `RC504-P2-23` | `4B` |
| `N10:P2-08` | P2 | Root Cause | `RC504-P2-26` | `4B` |
| `N10:P2-09` | P2 | Root Cause | `RC504-P2-27` | `4B` |
| `N10:P3-01` | P3 | Merged Duplicate (P3->P1) | `RC504-P1-28` | `4B` |
| `N10:P3-02` | P3 | Root Cause | `RC504-P3-10` | `4B` |
| `N10:P3-03` | P3 | Root Cause | `RC504-P3-11` | `4B` |
| `N10:P3-04` | P3 | Root Cause | `RC504-P3-12` | `4B` |
| `H10:P0-01` | P0 | Merged Duplicate | `RC504-P0-06` | `4B` |
| `H10:P0-02` | P0 | Root Cause | `RC504-P0-17` | `4B` |
| `H10:P1-01` | P1 | Root Cause (P1->P0) | `RC504-P0-15` | `4B` |
| `H10:P1-02` | P1 | Merged Duplicate (P1->P0) | `RC504-P0-15` | `4B` |
| `H10:P1-03` | P1 | Root Cause | `RC504-P1-24` | `4B` |
| `H10:P1-04` | P1 | Merged Duplicate | `RC504-P1-26` | `4B` |
| `H10:P1-05` | P1 | Merged Duplicate (P1->P2) | `RC504-P2-18` | `4B` |
| `H10:P1-06` | P1 | Root Cause | `RC504-P1-28` | `4B` |
| `H10:P1-07` | P1 | Merged Duplicate | `RC504-P1-22` | `4B` |
| `H10:P1-08` | P1 | Merged Duplicate | `RC504-P1-27` | `4B` |
| `H10:P2-01` | P2 | Merged Duplicate | `RC504-P2-27` | `4B` |
| `H10:P2-02` | P2 | Root Cause | `RC504-P2-28` | `4B` |
| `H10:P2-03` | P2 | Root Cause | `RC504-P2-29` | `4B` |
| `H10:P2-04` | P2 | Merged Duplicate | `RC504-P2-21` | `4B` |
| `H10:P2-05` | P2 | Merged Duplicate | `RC504-P1-21` | `4B` |
| `H10:P2-06` | P2 | Root Cause | `RC504-P2-30` | `4B` |
| `H10:P2-07` | P2 | Root Cause | `RC504-P2-25` | `4B` |
| `H10:P2-08` | P2 | Root Cause | `RC504-P2-24` | `4B` |
| `H10:P2-09` | P2 | Root Cause | `RC504-P2-20` | `4B` |
| `H10:P3-01` | P3 | **FALSE POSITIVE** | Rejected (`tests/` fixture loader) | — |
| `H10:P3-02` | P3 | Root Cause | `RC504-P3-14` | `4B` |
| `H10:P3-03` | P3 | Root Cause | `RC504-P3-15` | `4B` |
| `H10:P3-04` | P3 | Root Cause | `RC504-P3-16` | `4B` |
| `H10:P3-05` | P3 | Root Cause | `RC504-P3-17` | `4B` |
| `H10:P3-06` | P3 | Root Cause | `RC504-P3-18` | `4B` |
| `X03:P0-04` | P0 | Merged Duplicate | `RC504-P0-05` | `4B` |
| `X03:P0-05` | P0 | Root Cause | `RC504-P0-03` | `4A` |
| `X03:P0-06` | P0 | Merged Duplicate | `RC504-P0-01` | `4A` |
| `X03:P0-07` | P0 | Merged Duplicate | `RC504-P0-08` | `4B` |
| `X03:P1-01` | P1 | Merged Duplicate | `RC504-P0-04` | `4A` |
| `X03:P1-03` | P1 | Merged Duplicate | `RC504-P1-23` | `4B` |
| `X03:P1-11` | P1 | Root Cause | `RC504-P1-13` | `4A` |
| `X03:P1-13` | P1 | Merged Duplicate | `RC504-P1-20` | `4B` |
| `X03:P2-09` | P2 | Merged Duplicate | `RC504-P2-02` | `4A` |
| `X03:P3-03` | P3 | Root Cause | `RC504-P3-13` | `4B` |
| `X03:P3-04` | P3 | Root Cause | `RC504-P3-05` | `4A` |
| `N02:P0-3` | P0 | Root Cause | `RC504-P0-02` | `4A` |
| `N02:P0-4` | P0 | Merged Duplicate | `RC504-P0-09` | `4B` |
| `N02:P1-2` | P1 | Merged Duplicate | `RC504-P1-04` | `4A` |
| `N02:P1-3` | P1 | Merged Duplicate | `RC504-P1-20` | `4B` |
| `N02:P1-4` | P1 | Root Cause | `RC504-P1-19` | `4A` |
| `N20:P0-01` | P0 | Root Cause | `RC504-P0-16` | `4B` |
