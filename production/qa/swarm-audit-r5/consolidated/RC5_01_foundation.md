# RC5_01: Consolidated Root-Cause Plan — Foundation Crates (Post-Wave 11)
RAW_INPUT: P0=12 P1=20 P2=26 P3=35
ROOT_CAUSES: P0=4 P1=9 P2=13 P3=21 FALSE_POSITIVES=3 DUPLICATES_MERGED=27

## Scope, Audit Accounting & Execution Guardrails

- **Crates & packages owned:** `v2/crates/sim-core`, `v2/crates/sim-api`, `v2/crates/sim-data`, `v2/crates/sim-state`, `v2/crates/sim-session/src/{save_sparse*.rs,save_world.rs}`, and `v2/packages/bridge-types/{src,dist}`.
- **v1 Oracle verified:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\` (`core/text_norm.gd`, `ui/tooltip/tooltip_chain.gd`, `gameplay/session/game_session.gd`, `gameplay/session/session_persistence.gd`, `gameplay/combat/ranking/rating_service.gd`, `gameplay/combat/fight/effect_compiler.gd`, `gameplay/events/event_template_source.gd`, `gameplay/game_data.gd`, `gameplay/items/equip_slots.gd`, `gameplay/world/world_db.gd`) plus live `assets/data/*.json` and `v2/tests/sim-oracle-tests/fixtures/y200_prestate.json`.
- **Sources interrogated (9 reports, 93 raw findings — 100% accounted for):**
  - Primary reports (all 75 findings): `R5_N01` (`P0=1 P1=2 P2=3 P3=2` = 8), `R5_H01` (`P0=0 P1=1 P2=0 P3=6` = 7), `R5_N02` (`P0=4 P1=5 P2=4 P3=4` = 17), `R5_H02` (`P0=0 P1=2 P2=6 P3=12` = 20), `R5_N06` (`P0=1 P1=3 P2=5 P3=4` = 13), `R5_H06` (`P0=1 P1=0 P2=3 P3=6` = 10).
  - Cross-cutting foundation/state/data/API slices (18 findings): `R5_X02` (`P1-05`, `P2-11`, `P3-03` = 3), `R5_X03` (`P0-01`, `P0-02`, `P0-05`, `P0-07`, `P1-03`, `P1-04`, `P1-13`, `P2-06`, `P2-09` = 9), `R5_X04` (`P0-07 [sim-api]`, `P1-05 [sim-api]`, `P1-06 [sim-api]`, `P1-07`, `P2-02 [ttd2]`, `P2-04 [sim-api]` = 6).
- **Accounting Reconciliation (`100%` of 93 raw findings):**
  - **Foundation Root Causes (`RC501-*`):** **47** (`P0=4, P1=9, P2=13, P3=21`) — **31** in Sub-Lane `1A` (`P0=3, P1=6, P2=8, P3=14`), **16** in Sub-Lane `1B` (`P0=1, P1=3, P2=5, P3=7`).
  - **Cross-Crate Handoffs (`HO501-01..HO501-16`):** **16** (`P0=4, P1=5, P2=4, P3=3`; covers 23 raw findings with 7 cross-report duplicates merged).
  - **Rejected False Positives (`RC501-FP-01..03`):** **3**.
  - **Duplicates Merged:** **27** (`20` merged into `RC501-*` + `7` merged into `HO501-*`).
  - **Conservation Check:** `47 + 16 + 3 + 27 = 93 == 93` (0 dropped, 0 double-counted).
- **Write-lock constraints (`v2/tools/v2_check.py:74-84`):**
  - **Keep `v2/crates/sim-api/Cargo.toml` write-locked** (14 lines; only `serde`, `sim-core`, `ts-rs`; zero `serde_json` or dev-deps).
  - Also write-locked without `ALLOW_LOCK_EDIT=1`: `v2/Cargo.toml`, `v2/crates/sim-data/Cargo.toml`, `v2/crates/sim-state/Cargo.toml`, `v2/crates/sim-core/Cargo.toml`, `v2/tests/sim-oracle-tests/**`.
  - Every `1A` and `1B` fix spec below is designed to require **zero locked-file edits** (with optional lock-approved follow-ups explicitly flagged).
- **Wire & Wave 12 Integration Guardrail:**
  - `RC501-P0-01`, `RC501-P0-02`, and `RC501-P0-03` unblock immediate workspace compilation with zero downstream breakage.
  - Adding fields to existing `sim-api` DTO structs (`RC501-P0-04`, `RC501-P1-01`, `RC501-P1-04`, `RC501-P1-05`, `RC501-P1-06`, `RC501-P2-08`) MUST use `#[serde(default)]`, zero bare `u64`/`i64`/`usize`/`isize` (use `f64`/`i32`/`u32`/`U64Str` to preserve `0 bigint` in `spike_s4.rs:88`), and zero `serde_json::Value`. Coordinate struct literal updates in `sim-session/src/{host_dispatch.rs,host_commands.rs,actions/economy.rs,views/*.rs}` before running workspace `cargo check`, then run `cargo test -p sim-api -p sim-core --lib export_bindings` and `pnpm --dir v2 --filter @ttd/bridge-types build`.

---

## Wave 12 Disjoint Sub-Lane Allocation & LOC Headroom Watchlist (`<= 780` LOC Cap)

- **Sub-Lane `1A` (`31` RCs):** Owns `v2/crates/sim-core/**`, `v2/crates/sim-api/src/**` (NOT `Cargo.toml`), `v2/crates/sim-data/{src,tests}/**` (NOT `Cargo.toml`), `v2/packages/bridge-types/{package.json,scripts/**,src/**,dist/**}`.
- **Sub-Lane `1B` (`16` RCs):** Owns `v2/crates/sim-state/{src,tests}/**` (NOT `Cargo.toml`) and `v2/crates/sim-session/src/{save_sparse*.rs,save_world.rs}`.
- **File intersection between `1A` and `1B`:** **0 files** (100% disjoint; `parse_godot_u64` lives in `sim-state/src/session_state.rs` so `1B` never touches `sim-core`).

| File | Sub-Lane | Current LOC | Headroom to 780 | Planned Split / Action Before Editing |
|---|---|---:|---:|---|
| `v2/crates/sim-data/tests/full_85_stems_parity.rs` | `1A` | **760** | 20 | **DO NOT APPEND** new tests here; place all new negative tests (`RC501-P2-04`/`P2-05`/`P2-07`/`P3-07`) in new `v2/crates/sim-data/tests/loader_and_validation_negatives.rs`. |
| `v2/packages/bridge-types/src/generated/Command.ts` | `1A` | **738** | 42 | Auto-generated (`ts-rs`); `RC501-P1-05` adds ~8 LOC (~746 LOC). Exempt from `v2_check.py` sizes. |
| `v2/crates/sim-state/src/world_db/indices.rs` | `1B` | **722** | 58 | **SPLIT FIRST:** Extract `WorldDb::audit` and `WorldDb::audit_ledger_parity` (`indices.rs:1-165`) into `v2/crates/sim-state/src/world_db/audit.rs` (~175 LOC) before implementing `RC501-P2-10` (drops `indices.rs` to ~560 LOC). |
| `v2/crates/sim-state/src/ledger/mod.rs` | `1B` | **717** | 63 | **SPLIT FIRST:** Place `deserialize_bounded_balance_vec` (`RC501-P3-19`, ~65 LOC) in new `v2/crates/sim-state/src/ledger/serde_bounds.rs` so `ledger/mod.rs` stays ~725 LOC. |
| `v2/crates/sim-core/tests/primitives_oracle.rs` | `1A` | **715** | 65 | `RC501-P3-04` removes 1 line -> 714 LOC. |
| `v2/crates/sim-api/src/view.rs` | `1A` | **706** (626 non-test) | 74 | `RC501-P0-01` (+~45 LOC test) + `RC501-P1-01` (+3 LOC) -> ~754 total / ~629 non-test. Move unit tests to `view_tests.rs` if total approaches 770. |
| `v2/crates/sim-state/src/world_db/mod.rs` | `1B` | **703** | 77 | `RC501-P3-15` (+0) + `RC501-P3-18` (+10) -> ~713 LOC. |
| `v2/crates/sim-api/src/command.rs` | `1A` | **695** | 85 | `RC501-P1-05` (+6 LOC) -> ~701 LOC. |
| `v2/crates/sim-data/src/ingest_world.rs` | `1A` | **682** | 98 | `RC501-P3-06` (+2 LOC) -> ~684 LOC. |
| `v2/crates/sim-session/src/save_sparse_world.rs` | `1B` | **653** | 127 | `RC501-P3-18` (+10 LOC) -> ~663 LOC. |
| `v2/crates/sim-state/src/import_tables.rs` | `1B` | **633** | 147 | `RC501-P1-09` + `RC501-P2-13` + `RC501-P3-20` (+~45 LOC) -> ~678 LOC. |
| `v2/crates/sim-data/src/ingest_dao.rs` | `1A` | **625** | 155 | `RC501-P3-07` (+~40 LOC) -> ~665 LOC. |
| `v2/crates/sim-session/src/save_sparse.rs` | `1B` | **625** | 155 | `RC501-P2-13` + `RC501-P3-18` (+~35 LOC) -> ~660 LOC. |
| `v2/crates/sim-data/src/loader.rs` | `1A` | **602** | 178 | `RC501-P2-05` + `RC501-P2-07` (+~55 LOC) -> ~657 LOC. |

---

## P0 Root Causes (4)

### RC501-P0-01 [Sub-Lane `1A`]: `sim-api` unit test `world_summary_defaults_music_flags_when_absent` panics unconditionally on `missing field 'year'`
- **Sources:** `R5_N01 P0-1` *(merged duplicate: `R5_H01 P1-01`)*
- **Location:** `v2/crates/sim-api/src/view.rs:224-267` (`WorldSummaryView`), `v2/crates/sim-api/src/view.rs:675-679` (failing test); write-locked `v2/crates/sim-api/Cargo.toml:1-14`
- **Root Cause:** `WorldSummaryView` intentionally omits struct-level `#[serde(default)]` so its 18 core wire fields remain required; only `player_at_war` (`view.rs:263`) and `in_calamity` (`view.rs:266`) carry `#[serde(default)]`. Wave 11 replaced the test with an empty `MapDeserializer` (`view.rs:675-677`), which unconditionally hits `missing_field("year")` and panics inside `.expect("old payload")`, failing `cargo test -p sim-api`.
- **Fix Spec:**
  1. Do **NOT** touch `v2/crates/sim-api/Cargo.toml` and do **NOT** add struct-level `#[serde(default)]` to `WorldSummaryView`.
  2. Replace lines `675-679` of `v2/crates/sim-api/src/view.rs` with a zero-dependency `serde::Deserializer` / `SeqAccess` (18-element legacy positional payload, following `PositionalNine` in `v2/crates/sim-api/src/frontend_block.rs:288-354`) that supplies all 18 core fields while omitting `player_at_war`, `in_calamity`, and `observer_mode` (`RC501-P1-01`), asserting all 3 trailing flags default to `false`.
  3. Add an explicit assertion that deserializing an empty `MapDeserializer` into `WorldSummaryView` returns `Err`.

### RC501-P0-02 [Sub-Lane `1A`]: `sim-data` crate root omits typed auxiliary record re-exports (`NpcTraitsRecord`, `HerbGroundEntry`), causing `E0432`/`E0412` compile breaks in `sim-world`
- **Sources:** `R5_N02 P0-1` *(merged duplicates: `R5_N02 P0-2`, `R5_X03 P0-02`)*
- **Location:** `v2/crates/sim-data/src/records.rs:1-9`, `v2/crates/sim-data/src/lib.rs:97-102` (unblocks `v2/crates/sim-world/src/demographics/s2_people.rs:20` and `v2/crates/sim-world/src/provinces/map_production.rs:244`)
- **Root Cause:** Wave 11 migrated downstream callers to typed `sim-data` auxiliary records (`NpcTraitsRecord`, `HerbGroundEntry`), which are publicly exported from `sim_data::records_entities` (`records_entities.rs:19-23`) and `sim_data::records_world` (`records_world.rs:16-24`), but omitted from the root re-export facade in `records.rs` and `lib.rs`.
- **Fix Spec:**
  1. In `v2/crates/sim-data/src/records.rs`, re-export `NpcTraitsRecord`, `GainedTraitRecord`, `TalentTraitRecord`, `CopingTraitRecord`, `ThienPhuRecord`, `PersonTechRecord`, `PersonTechDefRecord`, `PersonBondRecord`, `PersonDiagramRecord`, `BtFateRecord`, `DiagramSlotRecord`, `ItemAbilityEntry`, `ItemBonusEntry`, `SkillEntryRecord`, `TieRowRecord` from `records_entities`, plus `HerbGroundEntry` and `PlaceLocalRecord` from `records_world`.
  2. Re-export those same types from `v2/crates/sim-data/src/lib.rs:97-102`, resolving both `sim-world` compile breaks with zero edits outside `sim-data`.

### RC501-P0-03 [Sub-Lane `1B`]: Stray copy-pasted `on_settled(i, 0.0, 0.0)` inside `MoneyLedger::pay_out_npcs` causes `E0425` workspace compile failure
- **Sources:** `R5_N06 P0-01` *(merged duplicates: `R5_H06 P0-1`, `R5_X03 P0-01`)*
- **Location:** `v2/crates/sim-state/src/ledger/batch.rs:66-69` (inside `pay_out_npcs`, `:29-95`)
- **Root Cause:** Wave 11 pasted lines `66-69` (`if pid.get() > MAX_TABLE_ID { on_settled(i, 0.0, 0.0); continue; }`) verbatim from `settle_npc_baskets_and_stones_batch` (`batch.rs:183-186`) into `pay_out_npcs`, where neither `on_settled` nor `i` is in scope. Moreover, `pay_out_npcs` already pre-validates `pid.get() > MAX_TABLE_ID` for all finite positive payouts at `:36-42` and returns `Err(SimError::Invariant)`, making the inner branch both dead and uncompilable.
- **Fix Spec:** Delete lines `66-69` in `v2/crates/sim-state/src/ledger/batch.rs`.

### RC501-P0-04 [Sub-Lane `1A`]: `sim-api` `MarketView` and `QuestSummaryDto` omit required DTO fields, leaving Black Market Shadow Lots and Quest `Locate` permanently dead
- **Sources:** `R5_X04 P0-07` (`sim-api` slice; companion `sim-session` population & `SectActionDialogs` tracked in `## Cross-Crate Handoffs`)
- **Location:** `v2/crates/sim-api/src/view_world.rs:325-345` (`MarketView`), `v2/crates/sim-api/src/view_story.rs:9-24` (`QuestSummaryDto`), `v2/crates/sim-api/src/lib.rs:64-73, 103-246`, `v2/packages/bridge-types/src/index.ts`
- **Root Cause:** `apps/web` `MarketShadowDeskTab.tsx:131-169` and `QuestCards.tsx:26-28,98-100,207` read 7 market/shadow-desk fields and 3 quest-locate fields that were never declared on `MarketView` or `QuestSummaryDto`, so `shadow_lots` is always `[]` (`buy_shadow_lot` unreachable) and `hasLocateTarget` is always `false`.
- **Fix Spec:**
  1. In `v2/crates/sim-api/src/view_world.rs`, define `pub struct MarketShadowLotDto` (`lot_id: String`, `item_id: Option<String>`, `name: String`, `kind: String`, `grade: i32`, `price_lt: f64`, `heat_risk: f64`, with `#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)] #[ts(export)]`, zero `Value`/bare `i64`/`u64`) and append `#[serde(default)]` fields to `MarketView`: `is_local_market: bool`, `cargo_weight: f64`, `cargo_capacity: f64`, `claim_box_count: u32`, `has_shadow_desk: bool`, `shadow_fence_mult: f64`, `shadow_lots: Vec<MarketShadowLotDto>`.
  2. In `v2/crates/sim-api/src/view_story.rs`, append `#[serde(default)]` fields to `QuestSummaryDto`: `target_place_id: Option<String>`, `target_province_id: Option<String>`, `progress_pct: Option<f64>`.
  3. Export `MarketShadowLotDto` from `v2/crates/sim-api/src/lib.rs` (`pub use` + `export_all_bindings`) and `v2/packages/bridge-types/src/index.ts`, then regenerate bindings & rebuild `bridge-types/dist`. *(Coordinate `sim-session/src/views/{world_market,story}.rs` struct initialization in Wave 12.)*

---

## P1 Root Causes (9)

### RC501-P1-01 [Sub-Lane `1A`]: `WorldSummaryView` omits `observer_mode: bool`, causing `TravelerFilter` mortal-vs-observer slot divergence between host and UI
- **Sources:** `R5_N01 P1-2` *(companion `sim-session/src/{host_dispatch.rs:33-54, host_views.rs:355-359}` and `apps/web` updates tracked in Companion Wiring)*
- **Location:** `v2/crates/sim-api/src/view.rs:224-267`
- **v1 Oracle:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\session\game_session.gd:26-49` tracks observer state independently of `playthrough_mode` (`"continue"`/`"sandbox"` can detach to observer while keeping `playthrough_mode`, and non-detached observer keeps `player_id`).
- **Root Cause:** `WorldSummaryView` exposes `player_id: Option<String>` without `observer_mode: bool`, forcing `use_world_session.ts:335-338` and `App.tsx:318-324,377-378` to infer observer mode from `player_id === null`, which disagrees with `SimHost.observer_mode` (`host.rs:193-195`) and `host_views.rs:355-359`.
- **Fix Spec:** Append `#[serde(default)] pub observer_mode: bool` to `WorldSummaryView` in `v2/crates/sim-api/src/view.rs:267`, cover its default in `RC501-P0-01`'s unit test, and regenerate `bridge-types`. *(Populated by `sim-session/src/host_dispatch.rs` and consumed by `host_views.rs` + `apps/web` in Companion Wiring.)*

### RC501-P1-02 [Sub-Lane `1A`]: `ingest_traits_full` omits bare-ID aliases on `GameData::traits`, causing 100% `None` lookups across 6 downstream trait callers
- **Sources:** `R5_N02 P1-1` *(adjacent `"veteran"` vs `"battle_hardened"` bug in `sim-session/src/ticker/gd_bridge.rs:312` tracked in Companion Wiring)*
- **Location:** `v2/crates/sim-data/src/ingest_meta.rs:47-75`
- **v1 Oracle:** `game_data.gd` flat `_traits` dictionary indexes every trait by bare `id`. Verified live `assets/data/traits.json` has 151 traits across 10 categories with **0** cross-category bare-ID collisions.
- **Root Cause:** `ingest_traits_full` interns every trait solely under `format!("{cat}:{id}")` (`"personality:righteous"`, etc.) without registering `data.traits.alias(id, def_id)` (unlike `ingest_vfx_recipes` at `registry_ingest.rs:326-328`). Consequently, every `data.traits.get_by_key(bare_id)` call (`story_facts.rs:231`, `interaction/reqs.rs:89`, `interaction/verbs.rs:243,361`, `interaction/verb_loans.rs:528`, `views/character.rs:577`) returns `None` 100% of the time.
- **Fix Spec:** In `v2/crates/sim-data/src/ingest_meta.rs:53-74`, bind `let def_id = data.traits.try_intern_unique(key, TraitDef { id: id.clone(), ... }, "traits")?;` and call `if !data.traits.alias(id.clone(), def_id) { return Err(SimError::Invariant { reason: format!("duplicate bare trait id '{id}' in 'traits'") }); }`. Add a unit test verifying both `"personality:righteous"` and `"righteous"` resolve to the same `TraitDef`.

### RC501-P1-03 [Sub-Lane `1A`]: `GameData::release_template_library_duplicates()` lacks a `templates_released` guard, allowing reuse to poison process-wide `CachedStoryData`
- **Sources:** `R5_N02 P1-4` *(companion `sim-story/src/data_cache.rs:112-125` & `sim-session/src/actions/story.rs:86-87` guard in Companion Wiring)*
- **Location:** `v2/crates/sim-data/src/registry.rs:265-290`
- **Root Cause:** `release_template_library_duplicates()` empties 8 narrative tables (`stories`, `story_events`, `events_hooks`, `events_templates`, `events_cultivation`, `scripted_events`, `cast_life_events`, `npc_dialogue_lines`) while leaving `quest_templates` and `npc_interactions` populated, without recording that release occurred. Any subsequent `TemplateLibrary::from_game_data(gd)` call sees `has_any == true` in `data_cache::install_from_game_data` (`data_cache.rs:112-120`) and overwrites global `CachedStoryData` with empty narrative tables.
- **Fix Spec:** Add `pub templates_released: bool` (default `false`) to `GameData` in `v2/crates/sim-data/src/registry.rs` and set `self.templates_released = true;` inside `release_template_library_duplicates()`. Add a unit test asserting `gd.templates_released` transitions `false -> true`. *(Downstream `data_cache::install_from_game_data` checks `if gd.templates_released { return; }` in Companion Wiring.)*

### RC501-P1-04 [Sub-Lane `1A`]: `sim-api` omits `co_residing` (`CharacterView`, `TieRowDto`) and `public_access` (`GreatProjectSummaryDto`), locking toggles one-way
- **Sources:** `R5_X04 P1-05` (`sim-api` slice; `sim-session` & `apps/web` updates in Companion Wiring)
- **Location:** `v2/crates/sim-api/src/view_character.rs:94-156` (`CharacterView`), `v2/crates/sim-api/src/view_story.rs:71-95` (`TieRowDto`), `v2/crates/sim-api/src/view_world.rs:176-194` (`GreatProjectSummaryDto`)
- **Root Cause:** Without `co_residing: bool` on `CharacterView`/`TieRowDto` and `public_access: bool` on `GreatProjectSummaryDto`, UI clients default both to `false` (`TieCard.tsx:32,244`, `CharacterInteractTab.tsx:50`, `ProvinceWorksTab.tsx:248`), trapping Dao Lu separation and Great Project access toggling in one direction.
- **Fix Spec:** Append `#[serde(default)] pub co_residing: bool` to `CharacterView` and `TieRowDto`, and `#[serde(default)] pub public_access: bool` to `GreatProjectSummaryDto`, then regenerate `bridge-types`.

### RC501-P1-05 [Sub-Lane `1A`]: `Command::BarterCommit` omits spirit-stone boot fields (must use wire-safe `f64`, NOT bare `i64`)
- **Sources:** `R5_X04 P1-06` (`sim-api` slice; `sim-session/src/actions/economy.rs:175` & `apps/web/src/ui/windows/barter/route.tsx:153-165` in Companion Wiring)
- **Location:** `v2/crates/sim-api/src/command.rs:384-391` (`Command::BarterCommit`)
- **v1 Oracle:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\ui\windows\barter_window.gd:374-377, 1872-1909` supports real `player_boot` and `npc_boot`.
- **Root Cause:** `Command::BarterCommit` only sends `partner_id`, `give_item_ids`, and `take_item_ids`, forcing `economy.rs:175` to hardcode `barter_commit(..., 0, 0)` while `BarterPanel` unlocks under-offered trades client-side. **Critical wire-contract constraint:** `R5_X04` proposed `i64`, which violates `sim-api/src/lib.rs:5` and breaks `spike_s4.rs:88` (`0 bigint` gate); LT fields on the wire MUST be `f64` (matching `AuctionBid.bid_lt: f64`, `AuctionConsign.reserve_lt: f64`).
- **Fix Spec:** Add `#[serde(default)] player_boot_lt: f64` and `#[serde(default)] npc_boot_lt: f64` to `Command::BarterCommit` in `v2/crates/sim-api/src/command.rs:384-391` (clamping finite `>= 0.0` whole stones into `i64` in `sim-session/src/actions/economy.rs:175`), regenerate `bridge-types`, and verify zero `bigint` in `Command.ts`.

### RC501-P1-06 [Sub-Lane `1A`]: Missing `sim-api` View DTO fields break 7 live gameplay panels
- **Sources:** `R5_X04 P1-07` (`sim-api` slice; `sim-session` builders & `apps/web` cast cleanup in Companion Wiring)
- **Location:**
  - `v2/crates/sim-api/src/view_fight.rs:60-80` (`FormationBoardView`)
  - `v2/crates/sim-api/src/view_craft_abode.rs:29-43` (`AbodeWorkDto`), `:78-100` (`AuctionLotDto`), `:123-138` (`AuctionDetailView`), `:208-226` (`TalismanItemDto`), `:384-414` (`PlaceDetailView`)
  - `v2/crates/sim-api/src/view_dao.rs:124-151` (`DaoDoView`)
  - `v2/crates/sim-api/src/view_lifecycle.rs:105-150` (`HeirCandidateDto`, `SuccessionDetailView`)
  - `v2/crates/sim-api/src/view_character.rs:160-198` (`ItemCardDto`)
- **Root Cause:** Seven gameplay panels cast views to `Extended*` types reading fields absent from `sim-api`, breaking prep talisman rehydration, talisman utility context tracking, branch-hall sect joining, upgraded abode work levels, Dao Do pending-glimpse recovery, succession karma affordability, item consignment/heirloom lock filters, and auction entry/leader-name display.
- **Fix Spec:** Append `#[serde(default)]` fields across the 10 DTOs (all wire-safe, zero `Value`/bare `i64`/`u64`):
  1. `FormationBoardView`: `offense_talisman: Option<String>`, `defense_talisman: Option<String>`.
  2. `TalismanItemDto`: `use_kind: String`, `active_contexts: Vec<String>`, `template_id: Option<String>`.
  3. `PlaceDetailView`: `hall_of: Option<String>`.
  4. `AbodeWorkDto`: `level: i32`, `max_level: i32`.
  5. `DaoDoView`: `has_pending_glimpse: bool`.
  6. `SuccessionDetailView`: `karma_total: i32`, `can_retire_peacefully: bool`; `HeirCandidateDto`: `karma_cost: i32`.
  7. `ItemCardDto`: `reserved: bool`, `consigned: bool`, `is_natal: bool`, `is_phu_bao: bool`.
  8. `AuctionDetailView`: `player_entered: bool`; `AuctionLotDto`: `leader_name: Option<String>`.
  Regenerate `bridge-types/{src,dist}` after coordinated `sim-session` builder updates.

### RC501-P1-07 [Sub-Lane `1B`]: Wave 11 `audit_ledger_parity` breaks existing integration test `import_and_ledger.rs:413-439`
- **Sources:** `R5_N06 P1-01`
- **Location:** `v2/crates/sim-state/tests/import_and_ledger.rs:413-439` (triggered via `import_json.rs:269` -> `world_db/indices.rs:89, 140-147`)
- **v1 Oracle:** `character.gd:488` and `y200_prestate.json` confirm the active player record always has `"is_player": true`.
- **Root Cause:** The inline test JSON `json_with_gap` sets `"player_id": "p1"` (`:420`) while `"people": { "p1": { "id": "p1", "alive": true } }` (`:423`) omits `"is_player": true`. Wave 11's strict `audit_ledger_parity()` check rightly rejects `ledger.player_id == Some(p1)` when `p1.is_player == false`, causing `ttd2_roundtrip_and_json_import_preserve_next_id_floor_without_reuse` to panic at `:439`.
- **Fix Spec:** Add `"is_player": true` to `"p1"` at `v2/crates/sim-state/tests/import_and_ledger.rs:423`, and add a dedicated negative test verifying `import_godot_json_save` returns `Err(SimError::Invariant)` when `player_id` points to a record with `is_player: false`.

### RC501-P1-08 [Sub-Lane `1B`]: Signed 64-bit Godot `rng_state` parse bug resets RNG on 50% of Godot saves (incl. `y200_prestate.json` `"-936830831940579812"`), and packaged `y200_prestate.ttd2` has 7 parity failures
- **Sources:** `R5_N06 P1-02` *(merged duplicate: `R5_X04 P2-02` save-encoding slice; companion `host.rs:231`, `sim-cli/src/main.rs:429`, and `apps/desktop/scripts/pack-dir.mjs` rebuild tracked in Companion Wiring)*
- **Location:** `v2/crates/sim-state/src/session_state.rs` (new helper), `v2/crates/sim-session/src/save_world.rs:163, 224`
- **v1 Oracle:** `session_persistence.gd:466` serializes Godot's signed 64-bit `RandomNumberGenerator.state` as a signed decimal string; live `y200_prestate.json` carries `"rng_state": "-936830831940579812"` (two's-complement `u64 = 17_509_913_241_768_971_804`).
- **Root Cause:** `save_world.rs:224` (`imported.session.rng_state.parse::<u64>().unwrap_or(seed)`), `host.rs:231`, and `sim-cli/src/main.rs:429` parse `rng_state` strictly as unsigned `u64`. Any Godot save with bit 63 set (`50%` of saves) fails `.parse::<u64>()` and silently resets the PCG32 state to `from_seed(seed)`. In addition, packaged `y200_prestate.ttd2` predates Wave 11's `import_tables_norm` / `hydrate_godot` / `pool_reserve_floors` fixes (exhibiting 7 parity failures: un-normalized `provinces.buildings`, un-remapped `markets.classes`, empty `pool_reserve_floors`, 4,941 phantom empty `coping`, 21 un-hydrated `w_world_ledgers.eras`, 75 missing dead-stub `level`/`tree_baseline`, and corrupted `rng_state`).
- **Fix Spec:**
  1. In `v2/crates/sim-state/src/session_state.rs` (and re-export from `sim-state/src/lib.rs`), add:
     ```rust
     /// Parses a Godot 64-bit integer string (unsigned decimal or signed two's-complement `i64`).
     #[must_use]
     pub fn parse_godot_u64(raw: &str) -> Option<u64> {
         let s = raw.trim();
         s.parse::<u64>()
             .ok()
             .or_else(|| s.parse::<i64>().ok().map(|v| v as u64))
     }
     ```
  2. Use `sim_state::parse_godot_u64` in `v2/crates/sim-session/src/save_world.rs:157-168` (for `owned.seed` / `owned.rng_state`) and `:224`, and add a unit test asserting `"-936830831940579812"` decodes to `17_509_913_241_768_971_804_u64`.
  3. Hand off `host.rs:231`, `sim-cli/src/main.rs:429`, and `pack-dir.mjs` (call `sim.loadGameDataDir` + regenerate `y200_prestate.ttd2` after `1B` lands) in Companion Wiring.

### RC501-P1-09 [Sub-Lane `1B`]: `import_godot_json_save` scrambles all 22 tables from Godot insertion order into lexicographic `BTreeMap` order
- **Sources:** `R5_N06 P1-03`
- **Location:** `v2/crates/sim-state/src/import_json.rs:115-118`, `v2/crates/sim-state/src/import_tables.rs`
- **v1 Oracle:** `world_db.gd:2872` iterates living people and all 22 tables in strict JSON insertion order (`p1, p2, ..., p9, p10`); `money_ledger.gd:486` sums `total_m()` in insertion order.
- **Root Cause:** `v2/Cargo.toml:25` declares `serde_json` without `preserve_order` (intentionally, because `sim-data/src/data_val.rs:26` expects canonically sorted maps). Deserializing Godot saves directly into `serde_json::Map<String, Value>` (`import_json.rs:115-118`) re-sorts every table lexicographically (`p1, p10, p100, p1000...`), breaking `WorldDb::living()` order, all secondary indices (`by_sect`, `by_place`, `by_province`, `by_clan`, `items_by_owner`, `ties_pair`), and shifting `MoneyLedger::total_m()` on `y200_prestate.json` by `-1.86264514923095703e-9` (4 ULPs).
- **Fix Spec:**
  1. Do **NOT** edit write-locked `v2/Cargo.toml`.
  2. In `v2/crates/sim-state/src/import_json.rs`, introduce a targeted `serde::de::DeserializeSeed` / `Visitor` for the root envelope and `db.tables` that captures each of the 22 table maps as `OrdMap<String, Value>` (backed by `indexmap::IndexMap`, already in `sim-core`) while leaving nested record objects as `serde_json::Value`.
  3. Update `import_tables.rs` table-import signatures (`take_table`, `import_people`, `import_sects`, `import_items`, `import_places`, `import_regions`, `import_provinces`, `import_ties`, `import_events`, `import_auctions`, `import_money_table`, `import_misc_tables`, `import_world_named`) to consume `OrdMap<String, Value>`.
  4. Add an integration test asserting `import_godot_json_save` preserves `[p1, p2, ..., p10]` insertion order (never `[p1, p10, p2]`).

---

## P2 Root Causes (13)

### RC501-P2-01 [Sub-Lane `1A`]: `bridge-types/{src,dist}/generated/ViewReq.{ts,d.ts}` is stale relative to `sim-api/src/view.rs:51-52`
- **Sources:** `R5_N01 P2-1` *(merged duplicate: `R5_H01 P3-03`)*
- **Location:** `v2/crates/sim-api/src/view.rs:51-52` vs `v2/packages/bridge-types/{src/generated/ViewReq.ts:16, dist/generated/ViewReq.d.ts:22}`
- **Root Cause:** `view.rs:51-52` expanded the `MapSnapshot.lens` doc comment without re-running `ts-rs` export and `@ttd/bridge-types` build, so `gate_ts_rs_drift` dirties the checkout on the next binding export.
- **Fix Spec:** After all `1A` `sim-api` edits (`RC501-P0-01`/`P0-04`/`P1-01`/`P1-04`/`P1-05`/`P1-06`/`P2-08`), run `cargo test -p sim-api -p sim-core --lib export_bindings` and `pnpm --dir v2 --filter @ttd/bridge-types build` and commit all regenerated `{src,dist}/generated/*` files.

### RC501-P2-02 [Sub-Lane `1A`]: `bridge-types/dist/generated/*.d.ts` emit 141 extensionless relative imports inside `"type": "module"`, breaking `NodeNext` resolution in `apps/desktop`
- **Sources:** `R5_N01 P2-3`
- **Location:** `v2/packages/bridge-types/package.json:5`, `v2/packages/bridge-types/dist/generated/*.d.ts` (141 relative imports, e.g., `FrontendBlock.d.ts:1-4`), `v2/apps/desktop/tsconfig.json:4-5` (`moduleResolution: "NodeNext"`); `v2/tools/v2_check.py:467-487` (`gate_ts_rs_drift`)
- **Root Cause:** `ts-rs` in `v2/Cargo.toml:30` does not enable `import-esm`, so generated imports omit `.js`, and `tsc` copies them verbatim into `dist/generated/*.d.ts` inside an ESM package (`"type": "module"`). **Constraint:** Do NOT rewrite `src/generated/*.ts` in a JS script, because `gate_ts_rs_drift` (`v2_check.py:478`) compares `src/generated/` against raw `cargo test ... export_bindings` output!
- **Fix Spec:**
  - **Zero-lock-edit Wave 12 fix (preferred):** Leave `src/generated/*.ts` verbatim for `gate_ts_rs_drift`, add a small deterministic Node script `v2/packages/bridge-types/scripts/fix-dist-esm-imports.mjs` chained into `packages/bridge-types/package.json` `"build": "tsc -p tsconfig.json && node scripts/fix-dist-esm-imports.mjs"` that rewrites relative `from "./<Name>"` -> `from "./<Name>.js"` across `dist/generated/*.d.ts` (preserving LF endings), and verify `apps/desktop` can import `Command`/`WorldSummaryView`/`FrontendBlock` cleanly under `NodeNext`.
  - *(Optional future lock-approved fix: add `"import-esm"` to `ts-rs` in write-locked `v2/Cargo.toml:30` under `ALLOW_LOCK_EDIT=1` and remove the post-build script.)*

### RC501-P2-03 [Sub-Lane `1A`]: `check_cast_ratings_digest` only syntax-checks `asset_digest` (no SHA-256 content check) and uses `saturating_add`
- **Sources:** `R5_N02 P2-1` *(merged duplicates: `R5_H02 P1-01`, `R5_H02 P3-01`)*
- **Location:** `v2/crates/sim-data/src/load_checks.rs:142-217` (specifically `:186-198`, `:208`), `v2/crates/sim-data/Cargo.toml:1-16` (write-locked, no `sha2`)
- **v1 Oracle:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\combat\ranking\rating_service.gd:2043-2113` recomputes 16-hex SHA-256 over `CAST_ASSET_FILES` + conditional diagram/mastery files + selective `world_generation`, and returns `0` (disables precomputed cache) on mismatch rather than failing load.
- **Root Cause:** `load_checks.rs:186-198` checks only 16 lowercase hex chars (accepting any stale/forged digest such as `"0000000000000000"` after combat JSON edits), and `:208` uses `saturating_add` which masks `u32` overflow.
- **Fix Spec:**
  1. Replace `cr.cast_count.saturating_add(cr.beast_count) != cr.count` (`load_checks.rs:208`) with `cr.cast_count.checked_add(cr.beast_count) != Some(cr.count)`.
  2. Without editing write-locked `sim-data/Cargo.toml`: either add a tiny pure-Rust SHA-256 helper in `sim-data` (or `sim-core`, ~65 LOC, zero deps) to compute v1's `cast_asset_digest` over the loaded JSON stems and store `pub cast_ratings_digest_valid: bool` on `GameData` (or verify against `cr.asset_digest`), OR explicitly narrow the doc comment at `load_checks.rs:142-145` to metadata/format validation and expose a content-digest verifier in `sim-session`/`sim-cli` (which already depend on `sha2`). Explicitly document v2's fail-closed header policy vs v1's cache-bypass behavior.

### RC501-P2-04 [Sub-Lane `1A`]: `check_social_and_ages_configs` omits cross-field ordering, non-map container rejection, `tier_cadence`, and `dynamic_ages` archetype modifier bounds
- **Sources:** `R5_N02 P2-2` *(merged duplicate: `R5_H02 P2-02`)*
- **Location:** `v2/crates/sim-data/src/load_checks.rs:220-345`
- **v1 Oracle:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\game_data.gd:810-885, 985-1035, 1139-1158`.
- **Root Cause:** (1) `advance_floor`/`advance_cap` and `mortality.fatal_floor`/`fatal_cap` are checked independently, permitting inverted ranges (`advance_cap < advance_floor`, `fatal_cap < fatal_floor`); (2) `.and_then(DataVal::as_map)` silently skips validation when `tier_cadence_bounds`, `mortality`, or `power_weights` is present with a non-object value (`null`/string/array); (3) `npc_agency.tier_cadence[tier]` is never checked against `tier_cadence_bounds[tier]`; (4) `dynamic_ages.archetypes[*].modifiers[*]` is never checked against `[1.0 - era_modifier_cap, 1.0 + era_modifier_cap]`.
- **Fix Spec:**
  1. Reject present non-map values for `tier_cadence_bounds`, `tier_cadence`, `mortality`, and `power_weights` with `SimError::Invariant`.
  2. Enforce `advance_cap >= advance_floor` and `fatal_cap >= fatal_floor`.
  3. Validate each `npc_agency.tier_cadence[tier]` is a finite number within its validated `tier_cadence_bounds[tier]` `[lo, hi]`.
  4. Validate every `dynamic_ages.archetypes[*].modifiers[*]` is finite and within `[1.0 - cap, 1.0 + cap]` (using `era_modifier_cap`, default `0.15`), and document v2's fail-closed stance vs v1's clamp-with-warn.
  5. Add negative tests in new `v2/crates/sim-data/tests/loader_and_validation_negatives.rs`.

### RC501-P2-05 [Sub-Lane `1A`]: `load_sharded_stem` leaks base `_meta.json` when an override replaces a sharded manifest without `_meta.json`
- **Sources:** `R5_N02 P2-3` *(merged duplicate: `R5_H02 P2-04`)*
- **Location:** `v2/crates/sim-data/src/shard.rs:188-212`, `v2/crates/sim-data/src/loader.rs`
- **Root Cause:** `load_sharded_stem` reads `{stem}/_shard_manifest.json` from `source` (override-first), then calls `source.exists("{stem}/_meta.json")` across combined override+base layers. When `override_dir` replaces a sharded directory without providing `_meta.json`, stale `base_dir/{stem}/_meta.json` bleeds into the override (or triggers a spurious duplicate `schema_version` error).
- **Fix Spec:** Add a default-implemented layer-scoped method on `AssetSource` (`is_override_path(&self, path: &str) -> bool` + `exists_in_override` / `read_bytes_in_override`, implemented on both `FsAssetSource` and `MemoryAssetSource`), and in `load_sharded_stem`, when `manifest_path` came from the override layer, probe and read `{stem}/_meta.json` ONLY from the override layer. Add a regression test in `loader_and_validation_negatives.rs`.

### RC501-P2-06 [Sub-Lane `1A`]: Omitted positive config/weight defaults coerce to `0.0`/`0` instead of v1 defaults
- **Sources:** `R5_N02 P2-4`
- **Location:**
  - `v2/crates/sim-data/src/ingest_social.rs:95` (`QuestTemplateDef.weight`), `:344` (`ArcFamilyDef.base_weight`)
  - `v2/crates/sim-data/src/ingest_domain.rs:24-26` (`set_bonus_min_pieces`), `:274` (`TribulationBossDef.weight`)
  - `v2/crates/sim-data/src/ingest_story.rs:365` (`ScenarioOutcomeDef.weight`)
- **v1 Oracle:** `game_data.gd:1064` defaults omitted `ArcFamilyDef.base_weight` to `1.0`; `items_sets` defaults `set_bonus_min_pieces` to `2`; positive selection weights default to `1.0`.
- **Root Cause:** `opt_f64` returns `0.0` on absent keys (zeroing selection weight on partial overrides/fixtures), and `value.get("constants").map_or(2, |c| opt_u32(c, "set_bonus_min_pieces"))` returns `0` whenever `"constants": {}` omits the key (enabling 0-piece set bonuses).
- **Fix Spec:** Replace `opt_f64(..., "base_weight" | "weight")` with `opt_opt_f64(...).unwrap_or(1.0)` at all 4 weight sites, and change `ingest_domain.rs:24-26` to `value.get("constants").and_then(|c| opt_opt_u32(c, "set_bonus_min_pieces")).unwrap_or(2)`. Add unit tests in `loader_and_validation_negatives.rs`.

### RC501-P2-07 [Sub-Lane `1A`]: `FsAssetSource` loader hardening (swallowed `canonicalize(root)` errors, silent fallback on escaping `override_dir` symlinks, skipped `base_dir` dual-existence check)
- **Sources:** `R5_H02 P2-03` *(merged duplicates: `R5_N02 P3-4`, `R5_H02 P3-08`)*
- **Location:** `v2/crates/sim-data/src/loader.rs:106-118, 277-395, 470-496`
- **Root Cause:**
  1. `dir_candidates` (`:307-309`) and `scan_root_layer` (`:333-335`) silently swallow `std::fs::canonicalize(root)` errors, turning a typoed/unreadable `base_dir` into an empty root.
  2. When a symlink inside `override_dir` points outside `override_dir`, `canonical_file_within` (`:277-289`) returns `None`, and `resolve_read_path` (`:291-298`) silently falls back to `base_dir` instead of returning a path-escape error.
  3. `resolve_stem_kind` (`:472-496`) returns early on an `override_dir` match without checking whether `base_dir` has dual-existence (`foo.json` + `foo/_shard_manifest.json`).
  4. `MemoryAssetSource::insert` (`:106-118`) skips path validation until read (note: local `canonicalize`->`open` TOCTOU is OS-inherent and benign for local game data).
- **Fix Spec:**
  1. Fail with `Err(SimError::Invariant)` when `canonicalize(&self.base_dir)` fails in `dir_candidates` / `scan_root_layer` (permit only optional `override_dir` missing with `ErrorKind::NotFound`).
  2. Return `SimResult<Option<PathBuf>>` from `canonical_file_within`: return `Ok(None)` if `candidate` does not exist (`symlink_metadata` returns `NotFound`), and `Err(SimError::Invariant { reason: "symlink escapes asset root ..." })` if `candidate` exists in `override_dir` or `base_dir` but its canonical path falls outside `canon_root` (no silent fallback to `base_dir`).
  3. Check both `override_dir` and `base_dir` for dual-existence inside `resolve_stem_kind` before returning the winning layer's kind.
  4. Document deferred validation on `MemoryAssetSource::insert` (or add `try_insert`), and add unit tests covering escaping override symlinks and missing `base_dir` in `loader_and_validation_negatives.rs`.

### RC501-P2-08 [Sub-Lane `1A`]: Remaining phantom `sim-api` View DTO fields degrade 9 secondary views
- **Sources:** `R5_X04 P2-04` (`sim-api` slice; `sim-session` builders & `apps/web` consumers in Companion Wiring)
- **Location:**
  - `v2/crates/sim-api/src/view_character.rs:67-80` (`CharacterTieSummaryDto`)
  - `v2/crates/sim-api/src/view_craft_abode.rs:159-171` (`RefiningItemDto`), `:329-346` (`BarterDetailView`), `:365-380` (`EconomyDetailView`)
  - `v2/crates/sim-api/src/view_world.rs:20-35` (`NewsRowDto`), `:146-163` (`ProvincePlaceDto`), `:197-225` (`ProvinceDetailView`), `:228-251` (`RankingRowDto`)
  - `v2/crates/sim-api/src/view_observer_god.rs:80-110` (`LegendPersonDto`, `WorldLegendsView`)
  - `v2/crates/sim-api/src/view_lifecycle.rs:226-243` (`CodexStateView`)
  - `v2/crates/sim-api/src/lib.rs` & `v2/packages/bridge-types/src/index.ts`
- **Root Cause:** UI components cast these 11 DTOs to read fields absent from `sim-api`, causing deceased lineage nodes to display as alive/age 40, Economy Sects to collapse, unlinked news chips to disappear, province plates to show 0 residents and raw `region_id`, and refining items to fall back to generic icons.
- **Fix Spec:** Append `#[serde(default)]` typed fields (zero `Value`, zero bare `i64`/`u64`):
  - `CharacterTieSummaryDto`: `age: Option<f64>`, `realm_index: Option<i32>`, `alive: Option<bool>`, `sex: Option<String>`.
  - `RefiningItemDto`: `template_id: Option<String>`.
  - `ProvincePlaceDto`: `is_famous: bool`, `resident_count: u32`, `great_project_id: Option<String>`.
  - `ProvinceDetailView`: `region_name: String`.
  - `NewsRowDto`: `entity_labels: BTreeMap<String, String>`.
  - `EconomyDetailView`: add typed `SectTreasuryRowDto { sect_id: String, name: String, treasury_lt: f64, member_count: u32 }` and `sect_treasuries: Vec<SectTreasuryRowDto>`.
  - `BarterDetailView`: add typed `BarterPeerDto { person_id: String, name: String, age: f64, realm_index: i32 }` and `peers: Vec<BarterPeerDto>`, `partner_age: Option<f64>`, `partner_realm_index: Option<i32>`.
  - `RankingRowDto`: `age: Option<f64>`.
  - `LegendPersonDto`: `age: Option<f64>`; `WorldLegendsView`: `legends_total: u32`, `fallen_legends_total: u32`, plus typed `LegendWarDto` (`wars: Vec<LegendWarDto>`) and `LegendRelicDto` (`relics: Vec<LegendRelicDto>`).
  - `CodexStateView`: `achievements_total: u32`.
  Export all new DTO structs in `lib.rs` & `bridge-types/src/index.ts` and regenerate bindings.

### RC501-P2-09 [Sub-Lane `1B`]: `WorldDb::remove_person` allows `<= 1e-9` balance dust, `f64::NAN`, and `is_player == true`, causing self-inflicted `audit_ledger_parity` failures
- **Sources:** `R5_N06 P2-01` *(merged duplicate: `R5_H06 P2-1`)*
- **Location:** `v2/crates/sim-state/src/world_db/setters.rs:159-178` vs `v2/crates/sim-state/src/world_db/indices.rs:101-114`
- **Root Cause:** `remove_person` checks `if bal.abs() > 1e-9` (missing `<= 1e-9` dust and evaluating `false` for `f64::NAN`) and only checks `self.ledger.player_id() == Some(id)` (not `p.is_player`), whereas `audit_ledger_parity()` rejects **any** `bal != 0.0` (including `NaN` and `5e-10`) on a missing person slot.
- **Fix Spec:** In `v2/crates/sim-state/src/world_db/setters.rs:160-171`:
  1. Reject `self.ledger.player_id() == Some(id) || self.people.get(id).is_some_and(|p| p.is_player)`.
  2. Replace `if bal.abs() > 1e-9` with `if !bal.is_finite() || bal != 0.0` (exact parity with `audit_ledger_parity()`).
  3. Add unit tests covering `bal = 5e-10`, `bal = f64::NAN`, and `is_player = true`.

### RC501-P2-10 [Sub-Lane `1B`]: `WorldDb::audit_ledger_parity` omits `escrow_held` payer existence & active-player alias checks, and `parse_holder_token` accepts empty `"pool:"`/`"stash:"` keys
- **Sources:** `R5_N06 P2-02` *(merged duplicate: `R5_H06 P3-2`; also closes the escrow-payer sub-item of `R5_X03 P2-06`)*
- **Location:** `v2/crates/sim-state/src/world_db/indices.rs:95-157` (split to `world_db/audit.rs` first!), `v2/crates/sim-state/src/ledger/escrow.rs:94-126, 169-186`
- **Root Cause:** Neither `check_escrow_invariant()` nor `audit_ledger_parity()` checks that `"pN"`/`"sN"` escrow payers exist in `self.people`/`self.sects` (or that the active player has no non-canonical `"p<player_id>"` hold). On `release_fee`, a ghost `"p99999"` escrow hold credits `npc_balances[99999]`, which `WorldDb::total_m()` skips, breaking Formula H (`ledger_gap == -amt`). Separately, `parse_holder_token` (`escrow.rs:169-174`) accepts empty `"pool:"` / `"stash:"` keys.
- **Fix Spec:**
  1. **LOC Split First:** Extract `audit()` and `audit_ledger_parity()` from `v2/crates/sim-state/src/world_db/indices.rs` (`722` LOC) into `v2/crates/sim-state/src/world_db/audit.rs`.
  2. In `v2/crates/sim-state/src/ledger/escrow.rs:169-175`, reject `rest.is_empty()` for `"pool:"` and `"stash:"` in `parse_holder_token`, and expose `pub(crate) fn escrow_payers(&self) -> impl Iterator<Item = &str> + '_` on `MoneyLedger`.
  3. In `world_db/audit.rs::audit_ledger_parity()`, iterate `self.ledger.escrow_payers()`: for `"pN"` verify `self.people.get(pid).is_some()` AND `Some(pid) != ledger_pid`; for `"sN"` verify `self.sects.get(sid).is_some()`. Add unit tests for ghost `"p99999"` escrow, non-canonical active-player `"p1"` escrow, and `"pool:"` empty key.

### RC501-P2-11 [Sub-Lane `1B`]: `decode_world_ttd2` does not verify parity between `owned.session.player_id` and `owned.db.ledger.player_id()`
- **Sources:** `R5_N06 P2-03` *(merged duplicate: `R5_X03 P2-06`; also overlaps `R5_H06 P3-2`)*
- **Location:** `v2/crates/sim-session/src/save_world.rs:150-188`
- **Root Cause:** `decode_world_ttd2` checks `owned.db.audit_ledger_parity()?` (`:170`), which verifies `ledger.player_id()` against `people[*].is_player`, but never compares `owned.session.player_id` against `owned.db.ledger.player_id()`. A tampered or corrupt `.ttd2` with mismatched `session.player_id` loads cleanly into `SimHost` with split-brain player identity.
- **Fix Spec:** Immediately after `owned.db.audit_ledger_parity()?;` in `v2/crates/sim-session/src/save_world.rs:170`, assert:
  ```rust
  let expected_pid = owned
      .db
      .ledger
      .player_id()
      .map_or_else(String::new, |p| p.to_string());
  if owned.session.player_id != expected_pid {
      return Err(SimError::SaveCorrupt {
          reason: format!(
              "session.player_id '{}' does not match ledger.player_id '{}'",
              owned.session.player_id, expected_pid
          ),
      });
  }
  ```
  Add a unit test verifying mismatched `session.player_id` is rejected with `SimError::SaveCorrupt`.

### RC501-P2-12 [Sub-Lane `1B`]: `restore_dead_legend_header` still omits `milestone_founded_clan` and `signature_forged_item_name` despite both typed fields existing
- **Sources:** `R5_N06 P2-04` *(merged duplicate: `R5_H06 P2-2`; also closes item #7 of `R5_N02 P1-2` / `R5_H02 P1-02`)*
- **Location:** `v2/crates/sim-state/src/hydrate_godot/person.rs:236-304`
- **v1 Oracle:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\world\world_db.gd:3118-3195` (`_ledger_header_hints`, `_restore_dead_legend_header`).
- **Root Cause:** Wave 11 added both `milestone_founded_clan: Option<bool>` and `signature_forged_item_name: Option<String>` across `PersonRecord` (`records_entities.rs:389,392`), `PERSON_KEYS` (`import_keys.rs:193,235`), and `save_sparse_people.rs:198-199`, but `hydrate_godot/person.rs:239-240` retains the stale `RC01-P2-18` deferral note and never derives either field from `life_ledger`.
- **Fix Spec:** Inside `restore_dead_legend_header`'s `life_ledger` loop (`hydrate_godot/person.rs:254-272`):
  1. If `ek == "lineage_founded"`, compute `det_l = detail.trim().to_lowercase()`; if `!det_l.starts_with("su_mon:") && det_l != "su_mon"`, set `hint_founded = true`.
  2. Else if `ek == "relic_forged" && hint_sig.is_empty()`, extract non-empty trimmed `item_name` into `hint_sig`.
  3. After the loop, if `hint_founded` and `milestone_founded_clan` is not already `true`, insert `"milestone_founded_clan": true`; if `!hint_sig.is_empty()` and `signature_forged_item_name` is absent/empty, insert `"signature_forged_item_name": hint_sig`.
  4. Remove the stale `NOTE` at `:239-240` and add a unit test in `hydrate_godot/person.rs`.

### RC501-P2-13 [Sub-Lane `1B`]: `import_world_named` and `ENVELOPE_KEYS` fail closed on valid progressed v1 Godot saves
- **Sources:** `R5_N06 P2-05`
- **Location:** `v2/crates/sim-state/src/import_tables.rs:602-633`, `v2/crates/sim-state/src/import_json.rs:23-66, 272-285`, `v2/crates/sim-state/src/session_state.rs:220-278`, `v2/crates/sim-session/src/save_sparse.rs:40-180`
- **v1 Oracle:** `session_persistence.gd:104-107` emits optional `rating_mirror_pending` / `rating_mirror_current` at the envelope root; `session_succession.gd:15`, `evergreen_world_cycles.gd`, `world_ledgers.gd:20`, `interaction_service.gd`, `market_pavilion.gd`, and `market.gd:1112` write additional `w_*` progression tables under `db.tables.world`.
- **Root Cause:** `import_world_named` pushes any `db.tables.world` key outside 13 hardcoded names into `unconsumed` (which `import_json.rs:272-285` rejects fail-closed), even though v2's own `sim-world`/`sim-story` read/write `w_evergreen_cycles`, `w_living_eras`, `w_loans`, and `w_manual_leaks` in `db.world.extras`. Likewise, `ENVELOPE_KEYS` omits `rating_mirror_pending` and `rating_mirror_current`.
- **Fix Spec:**
  1. In `v2/crates/sim-state/src/import_tables.rs:626`, add an explicit allowlist match arm for known v1 progressed world keys (`"w_succession_escrow" | "w_evergreen_cycles" | "w_living_eras" | "w_loans" | "w_manual_leaks" | "w_par_manuals" | "w_ties" | "w_codex" | "w_lives" | "w_followups"`) that inserts into `db.world.extras` without pushing to `unconsumed`, keeping genuinely unknown keys fail-closed.
  2. Add `"rating_mirror_pending"` and `"rating_mirror_current"` to `ENVELOPE_KEYS` in `import_json.rs`, and append `#[serde(default)] pub rating_mirror_pending: Value` and `#[serde(default)] pub rating_mirror_current: Value` at the **trailing end** of `SessionState` (`session_state.rs:278`) and `SessionLightRef`/`SessionLightOwned` (`save_sparse.rs`) so existing positional `.ttd2` archives remain 100% backwards-compatible. Add a roundtrip test.

---

## P3 Root Causes (21)

### RC501-P3-01 [Sub-Lane `1A`]: `SettingsView::apply_patch` permits tooltip bounds outside v1 oracle limits (`tooltip_close_grace` down to `0.0` vs `0.3s`) and preserves `-0.0`
- **Sources:** `R5_N01 P3-2` *(companion `SettingsModal.tsx:388` slider min in Companion Wiring)*
- **Location:** `v2/crates/sim-api/src/settings.rs:144-160`
- **v1 Oracle:** `assets/data/ui_windows.json` (`settings`) and `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\ui\tooltip\tooltip_chain.gd:12-16` specify `tooltip_delay: [0.0, 2.0]`, `tooltip_lock_delay: [0.5, 3.0]`, `tooltip_close_grace: [0.3, 2.0]`.
- **Root Cause:** `apply_patch` clamps to wider bounds (`0.0..=5.0`, `0.1..=10.0`, `0.0..=5.0`, `0.0..=5.0`) and does not canonicalize `-0.0` via `sim_core::gmath::norm_zero`.
- **Fix Spec:** Tighten clamps in `v2/crates/sim-api/src/settings.rs:144-160` to `tooltip_delay` `0.0..=2.0`, `tooltip_lock_delay` `0.5..=3.0`, `tooltip_close_grace` `0.3..=2.0`, `tooltip_warm_window` `0.0..=2.0`, wrap each with `sim_core::gmath::norm_zero`, and add a unit test verifying `0.0` close grace clamps to `0.3` and `-0.0` normalizes to `+0.0`.

### RC501-P3-02 [Sub-Lane `1A`]: Stale crate-level wire enum contract doc comment in `sim-api/src/lib.rs:3-5`
- **Sources:** `R5_H01 P3-02`
- **Location:** `v2/crates/sim-api/src/lib.rs:3-5`
- **Root Cause:** Doc comment claims all enums use `#[serde(tag = "kind")]` with struct/unit variants only, omitting `TravelerScope` (plain `snake_case` string enum) and `Reply`'s 38 tuple variants wrapping `*View` structs with no top-level `kind` field.
- **Fix Spec:** Update `v2/crates/sim-api/src/lib.rs:3-5` to accurately state the `TravelerScope` string-enum exception and the `Reply` tuple-variant flattening invariant.

### RC501-P3-03 [Sub-Lane `1A`]: Fixture JSON parser edge hygiene in `sim-core/tests/common/mod.rs`
- **Sources:** `R5_H01 P3-04`
- **Location:** `v2/crates/sim-core/tests/common/mod.rs:194, 231-236`
- **Root Cause:** `parse_hex4` computes `self.pos + 4` without `checked_add`, and `parse_string` subtracts `0xDC00` from `low` without checking `(0xDC00..=0xDFFF).contains(&low)` (underflow on malformed surrogate pairs).
- **Fix Spec:** Use `let end = self.pos.checked_add(4).ok_or_else(...)?;` at `:194`, and validate `(0xDC00..=0xDFFF).contains(&low)` before computing `combined` at `:232`.

### RC501-P3-04 [Sub-Lane `1A`]: Redundant dead `let _ = BreakdownOp::Set;` in `sim-core/tests/primitives_oracle.rs:405`
- **Sources:** `R5_H01 P3-05` (`sim-core` slice; `sim-session/tests/adversarial_fuzz.rs:225-240` tracked in Companion Wiring)
- **Location:** `v2/crates/sim-core/tests/primitives_oracle.rs:405`
- **Root Cause:** Leftover `let _ = BreakdownOp::Set;` no-op inside the breakdown step assertion loop.
- **Fix Spec:** Delete line `405` in `v2/crates/sim-core/tests/primitives_oracle.rs`.

### RC501-P3-05 [Sub-Lane `1A`]: `ItemsArtifactsDef.equip["base_slots"]` key order is alphabetized rather than preserving authored JSON order
- **Sources:** `R5_N02 P3-1`
- **Location:** `v2/crates/sim-data/src/defs_items.rs:63-80`, `v2/crates/sim-data/src/ingest_items.rs`
- **v1 Oracle:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\items\equip_slots.gd:100-110, 229` iterates `equip.base_slots` in JSON order (`["weapon", "armour", "ring", "necklace"]`).
- **Root Cause:** `serde_json::Map` (`BTreeMap`) sorts `base_slots` alphabetically (`["armour", "necklace", "ring", "weapon"]`) before `DataVal` wraps it in `OrdMap`. Benign on current live `items_artifacts.json` (no base matches >1 slot), latent break on multi-role items.
- **Fix Spec:** Add canonical `pub base_slots_order: Vec<String>` (defaulting to `["weapon", "armour", "ring", "necklace"]` or extracted in source order without editing write-locked `v2/Cargo.toml`) onto `ItemsArtifactsDef` so `sim-rules/src/items/slots.rs:44-50` can iterate deterministically in v1 slot priority order.

### RC501-P3-06 [Sub-Lane `1A`]: `LegendaryItemDef.made_by` coerces 10/34 live JSON `null`s to `""`
- **Sources:** `R5_N02 P3-2`
- **Location:** `v2/crates/sim-data/src/defs_world.rs:232`, `v2/crates/sim-data/src/ingest_world.rs:372`
- **Root Cause:** `ingest_world.rs:372` calls `opt_str(it, "made_by")`, erasing `null` vs `""` on 10/34 live entries in `world_history.json` (inconsistent with Wave 11's `seat_kind_opt`/`main_good_opt` and sibling `made_year: Option<i32>` at `:234`).
- **Fix Spec:** Add `pub made_by_opt: Option<String>` via `opt_opt_str(it, "made_by")` alongside `made_by` (non-breaking), or change `made_by` directly to `Option<String>` if no external caller relies on `&str`.

### RC501-P3-07 [Sub-Lane `1A`]: `ingest_dao.rs` skips strict validation on `parse_dao_do_map` and pack parsers (`parse_dao_nodes_pack` / `parse_dao_edges_pack`)
- **Sources:** `R5_N02 P3-3` *(merged duplicate: `R5_H02 P3-10`)*
- **Location:** `v2/crates/sim-data/src/ingest_dao.rs:47-120, 285-420`
- **Root Cause:** `parse_dao_do_map` uses `opt_u32(n, "id")` (coercing missing/negative IDs to `0`), allows duplicate node IDs, and silently ignores malformed or dangling edges; `parse_dao_nodes_pack` / `parse_dao_edges_pack` silently default/skip malformed numeric fields via `.unwrap_or(0.0)` / `.and_then(ok)`.
- **Fix Spec:** In `parse_dao_do_map`, require an exact non-negative integer `id` per node, reject duplicate node IDs, reject malformed edge entries, and validate every `from`/`to` exists in the node ID set; in `parse_dao_nodes_pack`/`parse_dao_edges_pack`, return `SimResult` rejecting non-finite `x`/`y` and malformed integer edge tokens. Add negative tests in `loader_and_validation_negatives.rs`.

### RC501-P3-08 [Sub-Lane `1A`]: `CastRatingsDef` omits `data_version` field
- **Sources:** `R5_H02 P3-02`
- **Location:** `v2/crates/sim-data/src/defs_meta.rs:138-159`, `v2/crates/sim-data/src/ingest_meta.rs`
- **Root Cause:** `cast_ratings.json`'s `data_version` is saved only on `GameData::w_meta.cast_ratings_data_version`, leaving `CastRatingsDef` incomplete as a standalone typed representation.
- **Fix Spec:** Add `pub data_version: String` to `CastRatingsDef` in `defs_meta.rs:144` and populate it in `ingest_meta.rs` alongside `w_meta.cast_ratings_data_version`.

### RC501-P3-09 [Sub-Lane `1A`]: `StoryDef::{budget_mult, items_max}` `f32` precision drift, float-int fallback, and missing load-time bounds check
- **Sources:** `R5_H02 P3-04`
- **Location:** `v2/crates/sim-data/src/defs_story.rs`, `v2/crates/sim-data/src/ingest_story.rs:48-49`
- **v1 Oracle:** `event_data_validator.gd:389-410`.
- **Root Cause:** `budget_mult` cast to `f32` introduces binary32 drift on 7/11 live values (`2.2..=2.9`); `items_max` via `opt_opt_i32` falls back to `2` on whole-number floats (`0.0`); neither rejects non-positive/non-finite `budget_mult` at load time.
- **Fix Spec:** Widen `StoryDef::budget_mult` to `f64` (rejecting `!v.is_finite() || v <= 0.0` when present), and validate `items_max` accepts exact integer values `>= 0` (rejecting negative/malformed values).

### RC501-P3-10 [Sub-Lane `1A`]: `parse_text_and_lines` joins array `text` variants into one string with `"\n"` instead of preserving v1 variant-selection semantics
- **Sources:** `R5_H02 P3-05` *(companion `sim-story/src/events/convert.rs:256-259` fix tracked in Companion Wiring)*
- **Location:** `v2/crates/sim-data/src/ingest_util.rs:265-285`
- **v1 Oracle:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\events\event_template_source.gd:1771-1778` (`_pick_raw_text`): when JSON `"text"` is an `Array` (4 live entries in `assets/data/events_templates.json`), each element is an **alternative variant** selected via `RngUtils.keyed_index(seed_key, arr.size())`, NOT paragraphs to concatenate with `"\n"` or `"\n\n"`.
- **Root Cause:** `parse_text_and_lines` joins `Value::Array` elements with `lines.join("\n")` into `text` while also storing `text_lines`, causing `sim-story/src/events/convert.rs:256-259` to render all variants concatenated together (and its empty-`text` fallback joins `text_lines` with `"\n\n"`).
- **Fix Spec:** In `v2/crates/sim-data/src/ingest_util.rs:276-284`, for `Value::Array(arr)` preserve `lines` intact and set `text` to `lines.first().cloned().unwrap_or_default()` (defaulting to variant `0` matching `seed_key == ""` in `event_template_source.gd:1776`), and document that `text_lines` holds alternative variants so `sim-story` can select by `keyed_index` when `text_lines.len() > 1`.

### RC501-P3-11 [Sub-Lane `1A`]: `shard.rs` edge guards (`_meta.json` undeclared keys, multi-shard `_doc` scalar collision, conflicting `parse_merge_strategy` keys)
- **Sources:** `R5_H02 P3-07`
- **Location:** `v2/crates/sim-data/src/shard.rs:200-209, 236, 464-488`
- **Root Cause:** (1) `_meta.json` accepts arbitrary undeclared keys without checking `manifest.merge`; (2) undeclared `_doc` is mapped to `MergeStrategy::Scalar`, causing an error if two shards both carry `_doc` comments; (3) `parse_merge_strategy` silently accepts a merge object declaring both `"strategy"` and conflicting `"kind"`/`"type"` (`"strategy"` silently wins).
- **Fix Spec:** In `shard.rs`, validate `_meta.json` keys against `manifest.merge` (allowing `schema_version` and `_*` metadata), ignore/overwrite `_doc` keys cleanly across shards without triggering duplicate-scalar failure, and reject merge objects specifying more than one of `strategy`/`kind`/`type`.

### RC501-P3-12 [Sub-Lane `1A`]: `vfx_recipes` uses `.intern()` instead of `.try_intern_unique()` and `def_id.rs` doc omits shadowed-alias cleanup
- **Sources:** `R5_H02 P3-09`
- **Location:** `v2/crates/sim-data/src/registry_ingest.rs:326`, `v2/crates/sim-data/src/def_id.rs:119-133`
- **Root Cause:** `ingest_vfx_recipes` is the sole `sim-data` ingestor still calling `.intern(...)` instead of `.try_intern_unique(..., "vfx_recipes")?`, and `Interner::try_intern_unique`'s doc comment omits that inserting a canonical key removes any shadowed alias via `shift_remove`.
- **Fix Spec:** Switch `registry_ingest.rs:326` to `let def_id = data.vfx_recipes.try_intern_unique(key, recipe, "vfx_recipes")?;` (making `ingest_vfx_recipes` return `SimResult<()>`), and document shadowed-alias `shift_remove` on `def_id.rs:119`.

### RC501-P3-13 [Sub-Lane `1A`]: Stale `l10n.rs:84-86` doc comment regarding `DialogueOverlays::load` fallback merging
- **Sources:** `R5_H02 P3-06`
- **Location:** `v2/crates/sim-data/src/l10n.rs:84-86` (vs live `v2/crates/sim-rules/src/text/bilingual_overlay.rs:41-42`)
- **Root Cause:** Doc comment claims `DialogueOverlays::load` merges English fallback prose into partial `zh_CN` overlays, whereas `bilingual_overlay.rs:41-42` keeps `zh_CN` locale-pure (inheriting only missing `tone_by_trait` keys).
- **Fix Spec:** Update `v2/crates/sim-data/src/l10n.rs:84-86` to match `bilingual_overlay.rs:41-42`.

### RC501-P3-14 [Sub-Lane `1A`]: Stale `PlaceRecord` field count doc comment in `records_world.rs:189`
- **Sources:** `R5_H02 P3-11` *(note: `ingest_social.rs:246-247` 2-level `"generic"` fold is a benign defensive fallback on live 3-level `npc_dialogue_lines.json`)*
- **Location:** `v2/crates/sim-data/src/records_world.rs:189`
- **Root Cause:** Doc comment states `57` fields, whereas `PlaceRecord` now has `58` typed fields + `extras` (`59` pub fields).
- **Fix Spec:** Update `records_world.rs:189` from `57` to `58` typed fields (+ `extras`), and also clarify `tests/load_contracts.rs:384-385`'s `"cull"` comment to cite v1 `effect_compiler.gd:289` (`RC501-FP-03`).

### RC501-P3-15 [Sub-Lane `1B`]: `WorldDb::by_clan` and `normalized_clan_key` use ASCII-only `.to_ascii_lowercase()` vs v1 Unicode `.to_lower()`
- **Sources:** `R5_N06 P3-01` *(merged duplicate: `R5_H06 P3-1`)*
- **Location:** `v2/crates/sim-state/src/world_db/mod.rs:346`, `v2/crates/sim-state/src/world_db/indices.rs:383`
- **v1 Oracle:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\world\world_db.gd:5257, 5276, 5292, 5307` uses `.strip_edges().to_lower()`.
- **Root Cause:** `.to_ascii_lowercase()` fails to fold Vietnamese uppercase diacritics (e.g. `"Đỗ"` vs `"đỗ"`), splitting non-ASCII clan names into separate index buckets.
- **Fix Spec:** Replace `.to_ascii_lowercase()` with `.to_lowercase()` at `world_db/mod.rs:346` and `world_db/indices.rs:383`, and add a unit test verifying `"Đỗ"` and `"đỗ"` share one `by_clan` bucket.

### RC501-P3-16 [Sub-Lane `1B`]: `MoneyLedger` batch/floor helpers omit `check_attached_holder` for detached `Holder::Player`
- **Sources:** `R5_N06 P3-02`
- **Location:** `v2/crates/sim-state/src/ledger/batch.rs:9-26, 35, 244-282`
- **Root Cause:** `transfer_above_floor`, `pay_out_npcs`, `collect_in_npcs`, and `burn_many_npcs` short-circuit to `Ok(0.0)` (or check only `check_holder_id`) without calling `self.check_attached_holder(...)` when `Holder::Player` is detached or a slice contains an ID `> MAX_TABLE_ID` on zero/empty amounts.
- **Fix Spec:** Call `self.check_attached_holder(from)?` / `self.check_attached_holder(to)?` at function entry in `transfer_above_floor`, `pay_out_npcs`, and `collect_in_npcs`, and pre-check `pid.get() <= MAX_TABLE_ID` for positive entries in `collect_in_npcs`/`burn_many_npcs`.

### RC501-P3-17 [Sub-Lane `1B`]: `hydrate_godot` minor fail-closed & legacy parity gaps (`_ll_tk` OOB stringification & `hydrate_item` early return)
- **Sources:** `R5_N06 P3-03`
- **Location:** `v2/crates/sim-state/src/hydrate_godot/person.rs:313-334` (`hydrate_life_ledger`), `v2/crates/sim-state/src/hydrate_godot/mod.rs:297-305` (`hydrate_item`)
- **v1 Oracle:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\world\world_db.gd:8255-8277` expands `item.def._tref` even after expanding top-level `item._tref`.
- **Root Cause:** (1) `hydrate_life_ledger` falls through to `Value::String(other.to_string())` when a non-empty `ll_tk` pool receives an OOB integer index at `idx >= 4`, silently writing `"9999"` instead of failing closed; (2) `hydrate_item` executes `return Ok(())` at `:304` after top-level `_tref` expansion, skipping `expand_legacy_def_tref` at `:306-310`.
- **Fix Spec:** Make `hydrate_life_ledger` return `SimResult<()>` and fail closed with `SimError::SaveCorrupt` when `!ll_tk.is_empty()` and an integer token at `idx >= 4` is out of bounds; remove the early `return Ok(())` at `hydrate_godot/mod.rs:304` (keeping `CONG_PHAP_EMPTY_ARRS` idempotent after `expand_legacy_def_tref`).

### RC501-P3-18 [Sub-Lane `1B`]: Tag-3 / Tag-2 save codec & `WorldDb` deserialization hardening
- **Sources:** `R5_N06 P3-04` *(merged duplicate: `R5_H06 P3-4`; also covers the `RestOwned` non-finite float sub-item of `R5_X03 P2-06`)*
- **Location:**
  - `v2/crates/sim-session/src/save_world.rs:114, 143-147, 170-185`
  - `v2/crates/sim-session/src/save_sparse.rs:446-584`
  - `v2/crates/sim-session/src/save_sparse_io.rs:146-148, 197-200`
  - `v2/crates/sim-session/src/save_sparse_people.rs:413-427`, `save_sparse_items.rs:262-276`, `save_sparse_world.rs:367-380`
  - `v2/crates/sim-state/src/world_db/mod.rs:86-101`
- **Root Cause:** (1) `rmp_serde` decoding of `rest_slice` (`save_sparse.rs:580-583`) and tag-2 `raw` (`save_world.rs:143-147`) never asserts `de.position() as usize == slice.len()`; (2) `decode_world_sparse` and `WorldDb::deserialize` never assert embedded `rec.id == id.to_string()` on decoded typed records; (3) non-ledger `RestOwned` `f64` fields (`session.season_time_used`, `standing`, `great_projects`, `sects`) lack post-decode `.is_finite()` validation; (4) sparse record readers allow duplicate field indices / `cnt > N_FIELDS`; (5) `save_world.rs:114` `raw.len() >= 7` skips tag-3 dispatch for hypothetical tiny `bin8` payloads; (6) `Writer::put_f64` / `put_val` don't guard non-finite floats on write.
- **Fix Spec:**
  1. Assert `de.position() as usize == rest_slice.len()` (`save_sparse.rs:583`) and `de.position() as usize == raw.len()` (`save_world.rs:147`), returning `SimError::SaveCorrupt` on trailing bytes.
  2. Verify `rec.id == id.to_string()` across all 9 typed tables in `decode_world_sparse` / `fill_table` / `TableEntriesSeed` (`world_db/mod.rs:86-101`).
  3. Add a post-decode finiteness check over `session.season_time_used`, `db.standing`, `db.great_projects`, and `db.sects` `f64` fields inside `decode_world_ttd2`.
  4. Reject `cnt > N_FIELDS` and duplicate field indices (via a tiny stack `[bool; N]` or bitset) in `read_person`, `read_item`, and `impl_sparse_rec!`.
  5. Dispatch tag-3 in `save_world.rs:114` on `raw.len() >= 4 && raw[0] == 0x92 && raw[1] == WORLD_SAVE_TAG_SPARSE as u8` with explicit per-marker header-length checks (`0xc4` >= 4, `0xc5` >= 5, `0xc6` >= 7).
  6. Guard non-finite floats at encode time in `encode_world_ttd2` / `Writer::put_f64`.

### RC501-P3-19 [Sub-Lane `1B`]: `MoneyLedger` streaming `Vec<f64>` deserialize cap, direct `migrate_player` bound guard, and `release_fee` overflow check
- **Sources:** `R5_H06 P3-3`
- **Location:** `v2/crates/sim-state/src/ledger/mod.rs:95-100, 475-496` (extract helper to new `ledger/serde_bounds.rs`), `v2/crates/sim-state/src/ledger/escrow.rs:76-79`
- **Root Cause:** (1) Derived `Deserialize` for `npc_balances`/`sect_balances` lets a crafted zero-compressed `TTD2` allocate up to ~224 MiB before `check_finite()` rejects `len > MAX_TABLE_ID + 1`; (2) direct `migrate_player` with `old`/`to` `> MAX_TABLE_ID` silently drops `purse` inside `set_npc_slot`; (3) `release_fee` adds `self.balance(&payer) + amt` after `shift_remove` without checking `.is_finite()`.
- **Fix Spec:**
  1. Add `v2/crates/sim-state/src/ledger/serde_bounds.rs` with `deserialize_bounded_balance_vec` rejecting `seq` length `> MAX_TABLE_ID + 1` (and capping initial `Vec::with_capacity` at `4_096`), and wire it via `#[serde(deserialize_with = ...)]` on `npc_balances` and `sect_balances`.
  2. In `migrate_player` (`ledger/mod.rs:475-496`), bail out / guard `old_id.get() > MAX_TABLE_ID` and `new_id.get() > MAX_TABLE_ID` (keeping `try_switch_player` as the validated entry point).
  3. In `release_fee` (`escrow.rs:51-81`), validate `(self.balance(&payer) + amt).is_finite()` and `(self.escrow_released + amt).is_finite()` **before** `shift_remove(lot)`.

### RC501-P3-20 [Sub-Lane `1B`]: `import_tables.rs` `check_record_id` coverage on untyped tables & negative `pool_reserve_floor` rejection
- **Sources:** `R5_H06 P3-5`
- **Location:** `v2/crates/sim-state/src/import_tables.rs:44-114, 415-434, 530-633`, `v2/crates/sim-state/src/ledger/mod.rs:647-656`
- **Root Cause:** `check_record_id` (`rec.id == key`) runs on 16 typed tables but is skipped on `money`, `markets`, `event_meta`, `quests`, `quest_meta`, and `world`; and `import_tables.rs:425` passes negative JSON `pool_reserve_floor` values into `set_pool_reserve_floor`, which silently clamps them to `0.0` instead of rejecting corrupt input.
- **Fix Spec:** In `import_tables.rs`, verify any present `"id"` string field on `money`, `markets`, `event_meta`, `quests`, `quest_meta`, and `world` equals the map key (returning `SimError::SaveCorrupt` on mismatch), and reject `floor < 0.0` at `import_tables.rs:425` before calling `set_pool_reserve_floor`.

### RC501-P3-21 [Sub-Lane `1B`]: Document primitive-layer invariants on `WorldDb::remove_person` and `WorldDb::try_switch_player`
- **Sources:** `R5_H06 P3-6`
- **Location:** `v2/crates/sim-state/src/world_db/setters.rs:76-117, 159-179`
- **Root Cause:** Primitive `WorldDb` setters intentionally do not cascade-delete `ties`/`items.owner_id`/`sects.leader_id` (`remove_person`) and allow switching onto `alive == false` records (`try_switch_player`), which should be stated explicitly in public API doc comments so callers enforce domain rules.
- **Fix Spec:** Expand `///` doc comments on `try_switch_player` (`:75`) and `remove_person` (`:157`) to document both primitive-layer preconditions explicitly.

---

## Rejected False Positives (3)

### RC501-FP-01: `compose_pair` uses BMP-guarded `u32` instead of `u64`
- **Rejected Source:** `R5_H01 P3-01`
- **Line-Level Proof:** `v2/crates/sim-core/src/text_norm.rs:432-441` explicitly checks `if starter > 0xFFFF || mark > 0xFFFF { return None; }` before `(starter << 16) | mark`. All 244 entries in `COMPOSE` match v1 `text_norm.gd` byte-for-byte with `max starter = 0x1EE7` and `max mark = 0x0327` (strictly BMP). In v1 oracle `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\core\text_norm.gd:472`, `_COMPOSE.has((starter << 16) | m)` likewise returns `false` for all non-BMP code points. Covered by `non_bmp_starters_do_not_collide_in_compose_pair` (`text_norm.rs:638-642`). Zero functional defect.

### RC501-FP-02: `TravelerScope::All` 5-value extension & documented `TieRowDto::debt_lt` legacy name
- **Rejected Source:** `R5_H01 P3-06`
- **Line-Level Proof:** `TravelerScope::All` (`v2/crates/sim-api/src/frontend_block.rs:21-22`) is an intentional, already-approved v2 extension over v1's 4 filters (previously closed as `RC01-FP-03`, tested in `spike_s4.rs:45`, wired across `sim-session` and `apps/web`). `TieRowDto::debt_lt` (`v2/crates/sim-api/src/view_story.rs:90-92`) already carries an explicit doc comment stating it holds dimensionless `0..=100` favour/debt strength pending a coordinated wire-breaking rename. Informational note only, zero defect.

### RC501-FP-03: `combat_effects.json` verb `"cull"` absent from `combat_engine.json:ACTIONS`
- **Rejected Source:** `R5_H02 P2-06`
- **Line-Level Proof:** v1 Oracle `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\combat\fight\effect_compiler.gd:289` explicitly special-cases `"cull"` outside `ACTIONS`:
  ```gdscript
  if verb != "cull" and not _actions.has(verb):  # cull is read by the Down step, as in the sim
  ```
  Adding `"cull"` to `assets/data/combat_engine.json:ACTIONS` would **diverge** from v1 oracle! `v2/crates/sim-data/tests/load_contracts.rs:384-391` already allowlists `act.verb == "cull"`; only its stale comment `"pending assets/data/combat_engine.json sync"` is updated under `RC501-P3-14`.

---

## Cross-Crate Handoffs (`HO501-01..HO501-16` + Companion Wiring)

> All 16 non-foundation findings from our input reports (covering 23 raw findings with 7 cross-report duplicates merged) are routed cleanly to their owning crates/lanes below — **zero findings dropped**.

### Standalone Non-Foundation Handoffs (16)

| Handoff ID | Sev | Target Lane / Crate | Merged Raw Findings | Verified Location & Summary |
|---|---|---|---|---|
| **HO501-01** | **P0** | `sim-story` (RC5_04) | `R5_N02 P0-3` | `v2/crates/sim-story/src/cast_life/scenario_effects.rs:55-59` — `E0063` missing mandatory field `target: String::new()` on `GainedTraitRecord` literal. |
| **HO501-02** | **P0** | `sim-story` (RC5_04) | `R5_N02 P0-4` | `v2/crates/sim-story/src/interaction/verb_loans.rs:627-635` — `E0560` nonexistent `template_id`/`status` on `EventFollowupRecord`; replace with `event_id: "loan_collection".to_owned()` and `scheduled_at: ctx.abs_season`. |
| **HO501-03** | **P0** | `sim-story` (RC5_04) | `R5_X03 P0-05` | `dynamic_ages_ruins.rs:322`, `courtship.rs:523-524`, `story_facts.rs:552-553`, `succession.rs:294` — 4 `E0609` accesses to nonexistent `db.world.year`/`db.world.season`; read `db.world.w_clock` via helper or thread `year`/`season`. |
| **HO501-04** | **P0** | `sim-story` (RC5_04) | `R5_X03 P0-07` | `interaction/verb_loans.rs:483-508`, `interaction/verb_effects_ext.rs:96-114` — `E0308`/`E0599` calling `Value::as_object`/`.get()` on typed `Option<Arc<PersonTechDefRecord>>`; read typed fields & `d.extras`. |
| **HO501-05** | **P1** | `sim-session` (RC5_05) | `R5_N01 P1-1` | `v2/crates/sim-session/src/host_frontend.rs:199-203` — clamps `observer_map_lens` to 4 slugs, rejecting 5/9 UI lenses (`geography`, `great_projects`, `danger_beasts`, `trade_routes`, `diplomatic`) and 9/10 v1 oracle lenses (`game_session.gd:55-67`), trapping lens cycling on `"sect_realms"`. |
| **HO501-06** | **P1** | `sim-session`, `sim-world`, `sim-story` (RC5_03..05) | `R5_N02 P1-2` *(dups: `R5_H02 P1-02`, `R5_N02 P1-5`, `R5_X02 P1-05`, `R5_X02 P2-11`, `R5_X02 P3-03`, `R5_X03 P2-09`)* | Systemic typed-vs-`extras` split-brain on `PersonRecord` (`bonus_mastery_points` `actions/dao.rs:272-276`; `avatar_way_id` `actions/dao_helpers.rs:133`, `views/dao_helpers.rs:127`; `si_chosen_tag` `actions/world_misc.rs:167`; `gp_access_toggles` `actions/world_misc_ops.rs:312`; `prep_choice_presets` `actions/world_misc.rs:357`; `former_sect_id` `sects/politics.rs:338`, `story_facts.rs:534`; `family_id` `views/{character_sheet.rs:48,fight_companions.rs:182,fight_compile_beast.rs:241}`; `role`/`clan_id` `worldgen_history.rs:348-349`; `hoa_than_root_tier`/`bare_attempts` `actions/turn_cult.rs:434,454`, `views/lifecycle_codex.rs:677`; `deserted` `economy/world_money.rs:423`; `origin` `worldgen_player.rs:206`, `actions/story_life.rs:250`), `PlaceRecord` (`scars` `provinces/map_change.rs:419`; `slot` `events/effects_apply.rs:486`), and `ItemRecord.unique` (`actions/turn_cult_manuals.rs:59`). *(Item #7 `hydrate_godot/person.rs` is fixed in `RC501-P2-12`.)* |
| **HO501-07** | **P1** | `sim-world`, `sim-story` (RC5_03, RC5_04) | `R5_N02 P1-3` *(dup: `R5_X03 P1-13`)* | `WorldNamedRecords` typed-vs-`extras` dead reads disable S11 pruning & storyteller steering (`pruning/mod.rs:162,230`, `pruning/items_clutter.rs:93`, `agency/dynamic_ages.rs:532`, `evergreen/mod.rs:171-178` — switch from `db.world.extras.get("w_*")` to `db.world.w_*.as_ref()`), plus `ItemRecord` curio/gift checks (`verb_loans.rs:574-590`, `reqs.rs:495-509` — check typed `reserved`/`shelf_protected`/`charges`). |
| **HO501-08** | **P1** | `sim-story`, `sim-world`, `sim-session` (RC5_03..05) | `R5_X03 P1-03` *(+ `R5_N06` note)* | `succession.rs:368-394` mutates `is_player` before `story_life.rs:264` calls `switch_player` (desynchronizing `WorldDb::by_clan`) and orphans beast `owner_id`; `demographics/mod.rs:154-176` manually flips `np_rec.is_player` (corrupting `by_clan`) and skips `settle_death`, freezing dead predecessor purses. Delegate to `db.try_switch_player(...)`. |
| **HO501-09** | **P1** | `sim-world` (RC5_03) | `R5_X03 P1-04` | `ties/tie_tick.rs:430-433` mutates `pm.location_id` directly instead of `db.set_person_location(...)`; `provinces/cave_abode_npc.rs:190` calls `db.places.insert_with_id` instead of `db.upsert_place(...)`, corrupting `by_place`/`by_province`. |
| **HO501-10** | **P2** | `sim-session`, `apps/web` (RC5_05, RC5_08) | `R5_N01 P2-2` | `host_frontend.rs:190-193` allows only `1x|4x|10x` (matching v1 `game_session.gd:52`), silently resetting `"2x"` sent by `ObserverHudSuite.tsx:83`, `TurnControls.tsx:13`, `shell_host_helpers.ts:141`, `test-wasm-parity.mjs:40`, `spike_s4.rs:41`. Align canonical speed set. |
| **HO501-11** | **P2** | `sim-story` (RC5_04) | `R5_H02 P2-01` | `v2/crates/sim-story/src/events/convert.rs:82-135` drops `StoryDef::budget_mult` and `StoryDef::items_max` (69 authored stories have `items_max == 0`). Carry both onto `StoryTemplate` and enforce in story reward budgeting. |
| **HO501-12** | **P2** | `sim-world` (RC5_03) | `R5_H06 P2-3` | `v2/crates/sim-world/src/provinces/buildings.rs:144-162` keys duplicate building kinds as `"{kind}_{idx}"` (without `"ruined": true`) vs `sim-state/src/import_tables_norm.rs:108-145`'s `kind -> id -> "{kind}#{n}"`; and `v2/crates/sim-world/src/sects/works.rs:311-320` mutates `blds.get_mut(&bkind)` instead of the entry's map key (affecting 37 duplicate-kind provinces in `y200_prestate.json`). |
| **HO501-13** | **P2** | `assets/data` (Repo Hygiene) | `R5_H02 P2-05` | 39/88 `assets/data/*.json` and 92/147 `assets/data/l10n/**/*.json` have working-tree CRLF bytes despite `.gitattributes:33` (`text eol=lf`). Renormalize working tree to LF in a dedicated repo-hygiene commit. |
| **HO501-14** | **P3** | `apps/web` (RC5_08) | `R5_N01 P3-1` | `v2/apps/web/src/ui/overlays/MapContextMenu.tsx:194` sends excess `label` property on `OutlinerPinDto`; drop `label` or reuse `buildStructuredPin` (`app_shell_helpers.ts:24`). |
| **HO501-15** | **P3** | `sim-combat` (RC5_02) | `R5_H02 P3-03` | `v2/crates/sim-combat/src/compiler/constants.rs:163-179` rebuilds status JSON strictly from `CombatStatusDef::fields` without syncing `dur`/`cap`/`own_timers`. |
| **HO501-16** | **P3** | `assets/data` (Data Hygiene) | `R5_H02 P3-12` | `assets/data/combat_library.json` `items["hs-blunt-back-iron-blade"]` is the sole item of 754 with `0` `arts` and `1` `art_tags` group. *(Informational notes on `full_85_stems_parity.rs` 760 LOC and future-milestone unread fields `TraitDef::weight`/`ItemSetsDef::story_of` tracked in LOC Watchlist.)* |

### Paired Companion Wiring Required for `RC501-*` Foundation Fixes

| Foundation RC | Downstream Crate / Lane | Required Companion Change |
|---|---|---|
| `RC501-P0-04`, `RC501-P1-04`, `RC501-P1-05`, `RC501-P1-06`, `RC501-P2-08` | `sim-session` (RC5_05) + `apps/web` (RC5_08) | Populate all newly added `sim-api` DTO fields in `sim-session/src/views/{world_market,story,character,world,craft_abode*,dao,fight,lifecycle*,observer_god}.rs`; wire `player_boot_lt`/`npc_boot_lt` in `actions/economy.rs:175` & `barter/route.tsx:153-165`; remove `Extended*` UI casts; fix `SectActionDialogs.tsx:224-225` target-sect selector for `petition_thien_xu` (`R5_X04 P0-07` UI slice). |
| `RC501-P1-01` | `sim-session` (RC5_05) + `apps/web` (RC5_08) | Populate `observer_mode: self.observer_mode` in `host_dispatch.rs:33-54`; align `host_views.rs:355-359` to `self.observer_mode`; branch `use_world_session.ts:335-338` & `App.tsx:318-324,377-378` on `summary.observer_mode`. |
| `RC501-P1-02` | `sim-session` (RC5_05) | Verify `sim-session/src/ticker/gd_bridge.rs:312` (`"veteran"` is absent from live `traits.json`; live trait is `"battle_hardened"`). |
| `RC501-P1-03` | `sim-story` (RC5_04) + `sim-session` (RC5_05) | Guard `data_cache::install_from_game_data` (`data_cache.rs:112`) with `if gd.templates_released { return; }`, and ensure `actions/story.rs:86-87` always receives the host's live `TemplateLibrary`. |
| `RC501-P1-08` | `sim-session` (RC5_05), `sim-cli` (RC5_06), `apps/desktop` (RC5_06) | Use `sim_state::parse_godot_u64` in `sim-session/src/host.rs:231` and `v2/edge/sim-cli/src/main.rs:429`; call `sim.loadGameDataDir(...)` before pre-encoding in `apps/desktop/scripts/pack-dir.mjs:266-268` and regenerate `y200_prestate.ttd2`. |
| `RC501-P3-01` | `apps/web` (RC5_08) | Set `min={0.3}` on the Close Grace slider in `v2/apps/web/src/ui/settings/SettingsModal.tsx:388`. |
| `RC501-P3-04` | `sim-session` (RC5_05) | Remove unused `bad_fe_map` / `bad_fe_mp` (`let _ = bad_fe_mp;`) in `v2/crates/sim-session/tests/adversarial_fuzz.rs:225-240`. |
| `RC501-P3-10` | `sim-story` (RC5_04) | In `v2/crates/sim-story/src/events/convert.rs:256-259`, carry `t.text_lines` variants onto `EventTemplate` and select one variant deterministically via `RngUtils::keyed_index` matching `event_template_source.gd:1771-1778` (instead of joining with `"\n\n"`). |

---

## Complete Raw-Finding Traceability Matrix (93 / 93 Accounted)

| Report | Raw ID | Raw Sev | Disposition | Target ID |
|---|---|---|---|---|
| `R5_N01` | `P0-1` | P0 | Root Cause (`1A`) | `RC501-P0-01` |
| `R5_N01` | `P1-1` | P1 | Cross-Crate Handoff | `HO501-05` |
| `R5_N01` | `P1-2` | P1 | Root Cause (`1A`) | `RC501-P1-01` |
| `R5_N01` | `P2-1` | P2 | Root Cause (`1A`) | `RC501-P2-01` |
| `R5_N01` | `P2-2` | P2 | Cross-Crate Handoff | `HO501-10` |
| `R5_N01` | `P2-3` | P2 | Root Cause (`1A`) | `RC501-P2-02` |
| `R5_N01` | `P3-1` | P3 | Cross-Crate Handoff | `HO501-14` |
| `R5_N01` | `P3-2` | P3 | Root Cause (`1A`) | `RC501-P3-01` |
| `R5_H01` | `P1-01` | P1 | Duplicate Merged | `RC501-P0-01` |
| `R5_H01` | `P3-01` | P3 | False Positive | `RC501-FP-01` |
| `R5_H01` | `P3-02` | P3 | Root Cause (`1A`) | `RC501-P3-02` |
| `R5_H01` | `P3-03` | P3 | Duplicate Merged | `RC501-P2-01` |
| `R5_H01` | `P3-04` | P3 | Root Cause (`1A`) | `RC501-P3-03` |
| `R5_H01` | `P3-05` | P3 | Root Cause (`1A`) | `RC501-P3-04` |
| `R5_H01` | `P3-06` | P3 | False Positive | `RC501-FP-02` |
| `R5_N02` | `P0-1` | P0 | Root Cause (`1A`) | `RC501-P0-02` |
| `R5_N02` | `P0-2` | P0 | Duplicate Merged | `RC501-P0-02` |
| `R5_N02` | `P0-3` | P0 | Cross-Crate Handoff | `HO501-01` |
| `R5_N02` | `P0-4` | P0 | Cross-Crate Handoff | `HO501-02` |
| `R5_N02` | `P1-1` | P1 | Root Cause (`1A`) | `RC501-P1-02` |
| `R5_N02` | `P1-2` | P1 | Cross-Crate Handoff | `HO501-06` |
| `R5_N02` | `P1-3` | P1 | Cross-Crate Handoff | `HO501-07` |
| `R5_N02` | `P1-4` | P1 | Root Cause (`1A`) | `RC501-P1-03` |
| `R5_N02` | `P1-5` | P1 | Duplicate Merged | `HO501-06` |
| `R5_N02` | `P2-1` | P2 | Root Cause (`1A`) | `RC501-P2-03` |
| `R5_N02` | `P2-2` | P2 | Root Cause (`1A`) | `RC501-P2-04` |
| `R5_N02` | `P2-3` | P2 | Root Cause (`1A`) | `RC501-P2-05` |
| `R5_N02` | `P2-4` | P2 | Root Cause (`1A`) | `RC501-P2-06` |
| `R5_N02` | `P3-1` | P3 | Root Cause (`1A`) | `RC501-P3-05` |
| `R5_N02` | `P3-2` | P3 | Root Cause (`1A`) | `RC501-P3-06` |
| `R5_N02` | `P3-3` | P3 | Root Cause (`1A`) | `RC501-P3-07` |
| `R5_N02` | `P3-4` | P3 | Duplicate Merged | `RC501-P2-07` |
| `R5_H02` | `P1-01` | P1 | Duplicate Merged | `RC501-P2-03` |
| `R5_H02` | `P1-02` | P1 | Duplicate Merged | `HO501-06` |
| `R5_H02` | `P2-01` | P2 | Cross-Crate Handoff | `HO501-11` |
| `R5_H02` | `P2-02` | P2 | Duplicate Merged | `RC501-P2-04` |
| `R5_H02` | `P2-03` | P2 | Root Cause (`1A`) | `RC501-P2-07` |
| `R5_H02` | `P2-04` | P2 | Duplicate Merged | `RC501-P2-05` |
| `R5_H02` | `P2-05` | P2 | Cross-Crate Handoff | `HO501-13` |
| `R5_H02` | `P2-06` | P2 | False Positive | `RC501-FP-03` |
| `R5_H02` | `P3-01` | P3 | Duplicate Merged | `RC501-P2-03` |
| `R5_H02` | `P3-02` | P3 | Root Cause (`1A`) | `RC501-P3-08` |
| `R5_H02` | `P3-03` | P3 | Cross-Crate Handoff | `HO501-15` |
| `R5_H02` | `P3-04` | P3 | Root Cause (`1A`) | `RC501-P3-09` |
| `R5_H02` | `P3-05` | P3 | Root Cause (`1A`) | `RC501-P3-10` |
| `R5_H02` | `P3-06` | P3 | Root Cause (`1A`) | `RC501-P3-13` |
| `R5_H02` | `P3-07` | P3 | Root Cause (`1A`) | `RC501-P3-11` |
| `R5_H02` | `P3-08` | P3 | Duplicate Merged | `RC501-P2-07` |
| `R5_H02` | `P3-09` | P3 | Root Cause (`1A`) | `RC501-P3-12` |
| `R5_H02` | `P3-10` | P3 | Duplicate Merged | `RC501-P3-07` |
| `R5_H02` | `P3-11` | P3 | Root Cause (`1A`) | `RC501-P3-14` |
| `R5_H02` | `P3-12` | P3 | Cross-Crate Handoff | `HO501-16` |
| `R5_N06` | `P0-01` | P0 | Root Cause (`1B`) | `RC501-P0-03` |
| `R5_N06` | `P1-01` | P1 | Root Cause (`1B`) | `RC501-P1-07` |
| `R5_N06` | `P1-02` | P1 | Root Cause (`1B`) | `RC501-P1-08` |
| `R5_N06` | `P1-03` | P1 | Root Cause (`1B`) | `RC501-P1-09` |
| `R5_N06` | `P2-01` | P2 | Root Cause (`1B`) | `RC501-P2-09` |
| `R5_N06` | `P2-02` | P2 | Root Cause (`1B`) | `RC501-P2-10` |
| `R5_N06` | `P2-03` | P2 | Root Cause (`1B`) | `RC501-P2-11` |
| `R5_N06` | `P2-04` | P2 | Root Cause (`1B`) | `RC501-P2-12` |
| `R5_N06` | `P2-05` | P2 | Root Cause (`1B`) | `RC501-P2-13` |
| `R5_N06` | `P3-01` | P3 | Root Cause (`1B`) | `RC501-P3-15` |
| `R5_N06` | `P3-02` | P3 | Root Cause (`1B`) | `RC501-P3-16` |
| `R5_N06` | `P3-03` | P3 | Root Cause (`1B`) | `RC501-P3-17` |
| `R5_N06` | `P3-04` | P3 | Root Cause (`1B`) | `RC501-P3-18` |
| `R5_H06` | `P0-1` | P0 | Duplicate Merged | `RC501-P0-03` |
| `R5_H06` | `P2-1` | P2 | Duplicate Merged | `RC501-P2-09` |
| `R5_H06` | `P2-2` | P2 | Duplicate Merged | `RC501-P2-12` |
| `R5_H06` | `P2-3` | P2 | Cross-Crate Handoff | `HO501-12` |
| `R5_H06` | `P3-1` | P3 | Duplicate Merged | `RC501-P3-15` |
| `R5_H06` | `P3-2` | P3 | Duplicate Merged | `RC501-P2-10` |
| `R5_H06` | `P3-3` | P3 | Root Cause (`1B`) | `RC501-P3-19` |
| `R5_H06` | `P3-4` | P3 | Duplicate Merged | `RC501-P3-18` |
| `R5_H06` | `P3-5` | P3 | Root Cause (`1B`) | `RC501-P3-20` |
| `R5_H06` | `P3-6` | P3 | Root Cause (`1B`) | `RC501-P3-21` |
| `R5_X02` | `P1-05` | P1 | Duplicate Merged | `HO501-06` |
| `R5_X02` | `P2-11` | P2 | Duplicate Merged | `HO501-06` |
| `R5_X02` | `P3-03` | P3 | Duplicate Merged | `HO501-06` |
| `R5_X03` | `P0-01` | P0 | Duplicate Merged | `RC501-P0-03` |
| `R5_X03` | `P0-02` | P0 | Duplicate Merged | `RC501-P0-02` |
| `R5_X03` | `P0-05` | P0 | Cross-Crate Handoff | `HO501-03` |
| `R5_X03` | `P0-07` | P0 | Cross-Crate Handoff | `HO501-04` |
| `R5_X03` | `P1-03` | P1 | Cross-Crate Handoff | `HO501-08` |
| `R5_X03` | `P1-04` | P1 | Cross-Crate Handoff | `HO501-09` |
| `R5_X03` | `P1-13` | P1 | Duplicate Merged | `HO501-07` |
| `R5_X03` | `P2-06` | P2 | Duplicate Merged | `RC501-P2-11` |
| `R5_X03` | `P2-09` | P2 | Duplicate Merged | `HO501-06` |
| `R5_X04` | `P0-07` | P0 | Root Cause (`1A`) | `RC501-P0-04` |
| `R5_X04` | `P1-05` | P1 | Root Cause (`1A`) | `RC501-P1-04` |
| `R5_X04` | `P1-06` | P1 | Root Cause (`1A`) | `RC501-P1-05` |
| `R5_X04` | `P1-07` | P1 | Root Cause (`1A`) | `RC501-P1-06` |
| `R5_X04` | `P2-02` | P2 | Duplicate Merged | `RC501-P1-08` |
| `R5_X04` | `P2-04` | P2 | Root Cause (`1A`) | `RC501-P2-08` |
