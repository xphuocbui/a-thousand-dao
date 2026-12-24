# Wave 3 Technical Implementation Spec — World, Story, Live Ticker, Fight P4a, Dao Do & Windows Batch 1

- **Blueprint:** [ARCHITECTURE-BLUEPRINT.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/plans/v2-arch/ARCHITECTURE-BLUEPRINT.md) · **Oracle:** `../my-game-oracle` (`oracle-ref-v1`, `ec1fde9a9`)
- **Invariants:** 9-lib + 5-leaf DAG ([dag_purity.rs](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/tests/sim-oracle-tests/tests/dag_purity.rs)), `#![forbid(unsafe_code)]`, `WebGLRenderer` + GLSL only, zero mocks, zero `std::collections::Hash{Map,Set}` / `std::time` / `f64::powf` / `unwrap` outside tests, `<= 800` soft / `<= 1,200` hard LOC per `.rs` (excl. `#[cfg(test)]`), `<= 600` LOC per `.ts/.tsx`.
- **Two-Stage Dependency Order (Zero Thrash, Zero Mocks):**
  1. **Wave 3 Pre-Barrier (single-writer lock):** `Cargo.toml` deps, `sim-api` DTOs + `ts-rs`, `sim-state` helpers, `sim-world` cross-crate seam stubs, module roots, thin live read-only `sim-session::views` (over real Wave 1 Y200 `WorldDb` + Wave 2 `sim-rules`/`sim-combat`), `App.tsx` `<ShellWindowHosts>` + `WebGLContext`, Wave 2 carryover fixes.
  2. **Wave 3a (6 parallel `Helium XHigh` lanes, `slot-0..slot-5`):** `3A-1`, `3A-2`, `3B`, `3D`, `3E`, `3F` — zero overlapping files; `3D`/`3E`/`3F` run Playwright E2E against real Y200 `SimHost` data from minute 1.
  3. **Wave 3b (1 integration lane, `slot-0`):** `3C` runs immediately after `3A-1`+`3A-2`+`3B` land — wires live 32-hook `WorldTicker` + Observer loop + Wave 3 `action_vectors.json` handlers + `step_replay_deltas.json` harness without speculative mocking.

---

## 1. Wave 3 Pre-Barrier (Single-Writer Lock — Run First)

Run once before fan-out (`ALLOW_LOCK_EDIT=1` solely for `v2/crates/*/Cargo.toml`, then verify `dag_purity` immediately). No parallel Wave 3 lane may edit `Cargo.toml`, `lib.rs`, `sim-api`, `sim-state`, or `App.tsx`.

### 1.1 Exact `Cargo.toml` Dependencies (9-Lib Acyclic DAG)
- **`v2/crates/sim-world/Cargo.toml`:** add `sim-data`, `sim-rules`, `serde.workspace`, `serde_json.workspace`, `sha2.workspace`; add `rayon = { workspace = true, optional = true }` under `[features] parallel = ["sim-combat/parallel", "dep:rayon"]` (default OFF → `wasm32`-clean); `[dev-dependencies] proptest.workspace`.
- **`v2/crates/sim-story/Cargo.toml`:** add `sim-data`, `sim-rules`, `sim-combat`, `sim-state`, `serde.workspace`, `serde_json.workspace`; `[dev-dependencies] proptest.workspace`. *(Zero `sim-api`/`sim-session` deps.)*
- **`v2/crates/sim-session/Cargo.toml`:** add direct `sim-rules`, `sim-combat`, `sim-world` (already transitive via `sim-story`); add `[features] parallel = ["sim-world/parallel", "sim-combat/parallel"]`.

### 1.2 `sim-api` DTO Additions & `ts-rs` Binding Regeneration
- **Submodule split (`<= 500` LOC each):** `v2/crates/sim-api/src/{command,view,view_character,view_world,view_dao,view_fight,view_story}.rs`.
- **Wire rules:** `#[serde(tag = "kind", rename_all = "snake_case")]`, struct/unit variants only, `U64Str` for all 64-bit seeds/hashes/RNG states, `Option<T>` → `T | null`, **zero `serde_json::Value`**.
- **Binding export:** register every root type in `export_all_bindings()`, run `sim-cli export-bindings`, re-export in [packages/bridge-types/src/index.ts](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/packages/bridge-types/src/index.ts), assert `git diff --exit-code`.

- **Turn / Season / Observer (`command.rs`, `view_world.rs`):**
  - `Command::RunTurnVerb { verb: TurnVerb, count: u32, target_id: Option<String> }` (`cultivate | closed_door | explore | mission | travel | draw_talisman | retreat_until_ripe`)
  - `Command::SetObserverMode { enabled: bool, detach: bool }`, `Command::ObserverWatch { kind, target_id, watched }`, `Command::ObserverPinReplay { replay_id, pinned }`, `Command::SetStorytellerRules { preset, overrides }`
  - `Reply::SeasonReport { year, season, rng_state: U64Str, state_hash: U64Str, money_gap, blocker: Option<PendingBlockerDto>, highlights: Vec<NewsRowDto>, audio_cues }`
- **Character / Inventory / Cultivation (`view_character.rs`):**
  - `Command::{EquipItem, UnequipItem, UseItem, DiscardBoundArtifact, LearnManual, SetCongPhapSlot, AttemptBreakthrough, MeditateHeartDemon, ChooseTribulationReward, SetRetreatWakePrefs}`
  - `ViewReq::CharacterDetail { person_id: Option<String> }` → `Reply::CharacterDetail(CharacterView)` (identity, realm/stage, 8-phase `StatSheet` rows w/ `Breakdown`, Cong Phap slots, gear, traits, ties summary, formation summary)
  - `ViewReq::Inventory { filter: Option<String>, category: Option<String>, offset: u32, limit: u32 }` → `Reply::Inventory(InventoryView)` (cards, controlled/overflow flags, set bonuses, materials, pills)
- **Dao Do / Masteries / Side-Trees / 301-Way (`view_dao.rs`):**
  - `Command::{DaoChooseStart, DaoAllocatePlan, DaoRespecSubtree, DaoApplyMastery, DaoUnallocateMastery, SideTreeApply, SideTreeUnallocate, WayGlimpse, WayApply, WayUnallocate}`
  - `ViewReq::DaoDoState { person_id: Option<String> }` → `Reply::DaoDoState(DaoDoView)` (point budget `total/open/side/way/unspent`, `start_id`, `open_nodes: Vec<u32>`, masteries, side-trees, unlocked ways, glimpse offers, `chaos_gate_open`, build-delta preview)
  - `ViewReq::DaoDoTopology` → `Reply::DaoDoTopology(DaoDoTopologyView)` (columnar typed arrays for 8,066 nodes, 8,933 edges, 863+43 cluster hulls)
  - `ViewReq::DaoWayGraph { way_id: String }` → `Reply::DaoWayGraph(DaoWayGraphView)`
- **Fight Playback / Formation Board (`view_fight.rs`):**
  - `Command::{SetDiagram, SetDiagramLay, PlaceDiagramArt, RaiseDiagram, SetArtGuard, SetFightPrep, RunPracticeFight { opponent_id: Option<String>, seed: U64Str }}`
  - `ViewReq::FormationBoard { person_id: Option<String>, preset_slot: String }` → `Reply::FormationBoard(FormationBoardView)` (50 diagrams, unlocked nodes, `+/-`/condition slots, feed links, stone fuel & reservation preview, art pool)
  - `ViewReq::FightPlayback { fight_id: Option<String> }` → `Reply::FightPlayback(FightPlaybackView)` (side A/B fighter looks + HP/Qi caps, `LogRowDto` timeline, autopsy `Breakdown`s, missed casts, resolved `vfx_recipe_keys` & `sfx_cue_keys`)
- **Sects / Provinces / Rankings (`view_world.rs`):**
  - `Command::{JoinSect, LeaveSect, SectPromote, AtoneSectExpulsion, SectDiplomacy, ChallengeSectHead, ClaimSectSuccession, SectBuyItem, SectLearnManual, SectLever, AdoptDisciple, DispatchDiscipleErrand}`
  - `ViewReq::SectDetail { sect_id: Option<String> }` → `Reply::SectDetail(SectView)` (overview, treasury, wars/diplomacy, member rows, works, levers)
  - `ViewReq::ProvinceDetail { province_id: String }` → `Reply::ProvinceDetail(ProvinceDetailView)` (places, buildings, great projects, `Breakdown`s)
  - `ViewReq::Rankings { realm_filter: Option<i32>, offset: u32, limit: u32 }` → `Reply::Rankings(RankingsView)` (`T-1` ratings season + ranked rows)
- **Market / Auctions / Crafting (`view_world.rs`):**
  - `Command::{MarketTrade, MarketBuyShowcase, PawnItem, BarterCommit, AuctionEnter, AuctionBid, AuctionPass, AuctionLeave, AuctionConsign, AuctionCancelConsign, CollectClaimBox, CraftAction}`
  - `ViewReq::MarketDetail { market_id: Option<String> }` → `Reply::MarketDetail(MarketView)` (regional prices, bulk goods, showcase lots, pawn/barter quotes, active/upcoming auctions, player balance)
- **Events / Quests / Ties / Chronicle / Wiki (`view_story.rs`):**
  - `Command::{ResolveEventChoice, ChooseMercy, CommitPerk, QuestAction, InteractNpc, CoResideDaoLu, CallSwornSiblingHelp, GreatProjectAction, SucceedLife}`
  - `ViewReq::QuestsState` → `Reply::QuestsState(QuestsView)` · `ViewReq::NewsFeed { category, offset, limit }` → `Reply::NewsFeed(NewsView)`
  - `ViewReq::Relationships { person_id }` → `Reply::Relationships(RelationshipsView)` · `ViewReq::WikiIndex { query, category }` → `Reply::WikiIndex(WikiView)`

### 1.3 Module Roots, Cross-Crate Seams, `sim-state` Helpers & Shell Plumbing
- **`sim-state` non-breaking helpers** (preserve all Wave 1/2 `WorldDb` & `TTD2` roundtrip tests):
  - [ledger.rs](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-state/src/ledger.rs): add `transfer_above_floor`, `pay_out_npcs`, `collect_in_npcs`, `burn_many_npcs`, `book_npc_baskets_and_stones`, `refund_person_deposit` (non-player detach edge case), `begin_intervention_window` / `end_intervention_window`, `set_stipends_by_sect`, `pool_reserve_floor`.
  - [world_db.rs](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-state/src/world_db.rs): add `alloc_id(table)` monotonic allocator respecting `next_ids`, `upsert_sect` / `upsert_event` / `upsert_auction` / `remove_item` / `remove_event` / `remove_auction`, `hook_dirty_people: OrdMap<PersonId, ()>` (`mark_hook_dirty` / `take_hook_dirty`); [events.rs](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-state/src/events.rs): add `expire_flags`, `due_followups`, `active_stories`.
- **Pre-declared file-backed module roots (zero `lib.rs` edits by parallel lanes):**
  - `sim-world/src/lib.rs`: `pub mod tick_ctx; pub mod provinces; pub mod economy; pub mod auctions; pub mod sects; pub mod ties; pub mod memories; pub mod build_gen; pub mod rating_bg_compile; pub mod builder; pub mod demographics; pub mod pruning;`
  - `sim-story/src/lib.rs`: `pub mod events; pub mod quests; pub mod interaction; pub mod cast_life; pub mod scripted; pub mod evergreen; pub mod agency;` *(keeps exact 7 Blueprint folders; `S10b_dynamic_ages` lives in `agency/dynamic_ages.rs` so `v2/code-map.json` stays 100% synced!)*
  - `sim-session/src/lib.rs`: `pub mod ticker; pub mod actions; pub mod views; pub mod step_replay;`
- **Frozen `sim-world` ↔ `sim-story` cross-crate seam** (`sim-world/src/tick_ctx.rs` + thin stubs in `memories`, `ties`, `demographics`, `sects`, `build_gen` so `3B` compiles in parallel with `3A-1`/`3A-2`):
  ```rust
  pub enum StepName { S0Auctions, S0PreTick, S1, S2Spring, S2People, S3Sects, /* ... all 32 ... */ S11Prune }
  pub struct TickCtx { pub year: i32, pub season: u32, pub abs_season: i64, pub seed: u64, pub player_id: Option<PersonId>, pub observer_only: bool, pub news: Vec<NewsEntry> }
  pub trait StepObserver { fn on_step(&mut self, step: StepName, db: &WorldDb, rng: &GodotPcg32, ctx: &TickCtx); }
  ```
  - Stable helper functions (`3B` calls, `3A-2` implements): `ActorClaims::{cleanup_stale,is_claimed,try_claim,release}`, `memories::{record_memory,query_memories}`, `ties::enqueue_tie_op`, `demographics::kill_npc`, `sects::apply_sect_event_effect`, `build_gen::allocate_npc_build`.
- **Live Wave 3a `sim-session::views/`:** wire read-only builders over real Wave 1 Y200 `WorldDb` + Wave 2 `sim-rules`/`sim-combat` (`CharacterDetail`, `Inventory`, `DaoDoState`, `DaoDoTopology`, `DaoWayGraph`, `FormationBoard`, `FightPlayback`, `SectDetail`, `ProvinceDetail`, `Rankings`, `MarketDetail`, `QuestsState`, `NewsFeed`, `Relationships`, `WikiIndex`) plus live Wave 2-backed `Dao*` & `RunPracticeFight` commands so `3D`/`3E`/`3F` run with **zero mocks** in Wave 3a.
- **Web shell single-canvas & route host (`apps/web/src/`):**
  - Add `render/webgl_context.ts` sharing the single persistent `WebGLHost` so `MapScene`, `FightScene`, and `DaoDoScene` swap cleanly via `mountScene`/`attach` with zero extra WebGL contexts.
  - Add `ui/shell/ShellWindowHosts.tsx` mounting `windowRegistry` routes inside `WindowHost` drawer + `FullScreenHost` overlay + top-bar launchers + `F1` Wiki suspend/resume, wired once in [App.tsx](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/App.tsx).
- **Wave 2 Carryover Fixes (Pre-Barrier — ~35 LOC):**
  1. Add `pub rng_draws: u64` on [FightResult](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-combat/src/types/state_sub.rs#L356) (counted inside `Fight`, reset in `init`).
  2. Tighten `sim-combat/tests/{combat_dll_fuzz_oracle,combat_vectors_oracle,combat_mechanics_ranking_oracle}.rs` tolerance from `1e-6` → **`1e-9`** relative (`1e-9 * expected.abs().max(1.0)`) and assert `res.rng_draws == probe.rng_draws` on all `200/200` DLL fuzz cases.
  3. **Vietnamese Serif Fonts:** Add local `@font-face` rules in [rosewood.css](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/theme/rosewood.css) pointing to existing repo TTFs (`assets/fonts/literata/literata_vf.ttf`, `literata_italic_vf.ttf`, `cormorant_garamond/cormorant_garamond_vf.ttf`) for crisp Vietnamese diacritics now; defer `.ttf → .woff2` subsetting & CJK bundling to Wave 4/5 packaging.

---

## 2. Disjoint Parallel Lane Map & 32-Hook Step Ownership

| Wave | Lane | Target Slot | Exclusive Writable Paths |
|---|---|---|---|
| **3a** | **3A-1** | `v2/.targets/slot-0` | `v2/crates/sim-world/src/{provinces,economy,auctions,pruning}/`, `v2/crates/sim-world/tests/world_econ_prune.rs` |
| **3a** | **3A-2** | `v2/.targets/slot-1` | `v2/crates/sim-world/src/{sects,ties,memories,build_gen,rating_bg_compile,demographics,builder}/`, `v2/crates/sim-world/tests/world_sects_ties.rs` |
| **3a** | **3B** | `v2/.targets/slot-2` | `v2/crates/sim-story/src/**`, `v2/crates/sim-story/tests/story_engine.rs` |
| **3a** | **3D** | `v2/.targets/slot-3` | `v2/apps/web/src/render/fight/**`, `v2/apps/web/src/ui/windows/fight/**`, `v2/apps/web/tests/wave3_fight.spec.ts` |
| **3a** | **3E** | `v2/.targets/slot-4` | `v2/apps/web/src/render/dao_do/**`, `v2/apps/web/src/ui/windows/dao_do/**`, `v2/apps/web/tests/wave3_dao_do.spec.ts` |
| **3a** | **3F** | `v2/.targets/slot-5` | `v2/apps/web/src/ui/components/**`, `v2/apps/web/src/ui/windows/{character,inventory,sect,provinces,rankings,market,quests,news,relationships,wiki}/**`, `v2/apps/web/tests/wave3_windows.spec.ts` |
| **3b** | **3C** | `v2/.targets/slot-0` | `v2/crates/sim-session/src/{ticker,actions,views,step_replay,host,host_views}.rs`, `v2/crates/sim-session/tests/{step_replay_oracle,action_vectors_oracle}.rs` |

### Exact 32-Hook Season Pipeline (`step_replay_deltas.json` Order)

| # | Exact Hook Name | Owner Crate::Module | Lane | `session.rng` | Oracle Reference (`../my-game-oracle`) |
|---:|---|---|---|---|---|
| 1 | `S0_auctions` | `sim-session::ticker` → `sim-world::auctions` | `3C` / `3A-1` | yes | `game_session.gd:1702,15464` (BEFORE `season += 1`!) |
| 2 | `S0_pre_tick` | `sim-session::ticker` (+ `_roll_ratings` `T-1`) | `3C` / `3A-2` | yes | `game_session.gd:1756-1762,15477-15478` |
| 3 | `S1` | `sim-world::economy` (`MoneyLedger::begin_season`) | `3A-1` | no | `world_ticker.gd:468-497` |
| 4 | `S2_spring` | `sim-world::provinces` (lost decay + `TalentPlace`) | `3A-1` | yes | `world_ticker.gd:499-530` |
| 5 | `S2_people` | `sim-world::demographics::s2_people` | `3A-2` | yes | `world_ticker.gd:531-1139`, `world_ticker_s2.gd` |
| 6 | `S3_sects` | `sim-world::sects::politics` | `3A-2` | yes | `world_ticker.gd:1141-1204`, `sect_politics.gd` |
| 7 | `S4_admission` | `sim-world::demographics::admission` | `3A-2` | yes | `world_ticker.gd:1206-1242`, `sect_admission.gd` |
| 8 | `S4b_beasts` | `sim-world::demographics::beasts` (reserved slot) | `3A-2` | no | `world_ticker.gd:1244-1249` (AC-LW-19) |
| 9 | `S5_duels` | `sim-world::demographics::duels` (`sim-combat`) | `3A-2` | yes | `world_ticker.gd:1251-1364` |
| 10–12 | `S6_map_prod`, `S6_provinces`, `S6_abode` | `sim-world::provinces::{map_production,provinces_season,cave_abode}` | `3A-1` | yes | `world_ticker.gd:1366-1386`, `cave_abode.gd` |
| 13 | `S6_beasts` | `sim-world::demographics::beasts` | `3A-2` | yes | `world_ticker.gd:1389-1393`, `beast_keeper.gd` |
| 14 | `S6_map_change` | `sim-world::provinces::map_change` | `3A-1` | yes | `world_ticker.gd:1395-1399`, `map_change.gd` |
| 15–17 | `S7_economy`, `S7a_money`, `S7b_auctions` | `sim-world::{economy,auctions}` (**Stage 4b** `burn_craft`) | `3A-1` | yes | `world_ticker.gd:1419-1500`, `world_money.gd`, `market_auctions_clearing.gd` |
| 18–25 | `S8_claims_prepass`, `S8_interaction`, `S8_event_engine`, `S8_scripted`, `S8_cast_life`, `S8_living_era`, `S8_evergreen`, `S8_marriages` | `sim-story::{events,interaction,scripted,cast_life,evergreen}` | `3B` | yes (exact order) | `world_ticker.gd:1502-1563`, `event_engine.gd`, `cast_life_engine.gd`, `evergreen_world_cycles.gd` |
| 26 | `S8_3_agency` | `sim-story::agency` (3-tier cadence, travel, arcs) | `3B` | **0 draws (ADR-0017)** | `world_ticker.gd:1565-1611`, `npc_agency_engine.gd` |
| 27 | `S8_natal_sync` | `sim-story::cast_life::natal_sync` | `3B` | no | `world_ticker.gd:1612-1639` |
| 28 | `S8b_ties` | `sim-world::ties::tie_tick` (7-pass `_id_key`) | `3A-2` | yes | `world_ticker.gd:1641-1647`, `tie_tick.gd` |
| 29–30 | `S9_traits`, `S10_news` | `sim-story` empty markers (preserve names only) | `3B` | **0 draws** | `world_ticker.gd:1649-1659` |
| 31 | `S10b_dynamic_ages` | `sim-story::agency::dynamic_ages` | `3B` | FNV-1a keyed | `world_ticker.gd:1661-1697`, `dynamic_ages_engine.gd` |
| 32 | `S11_prune` | `sim-world::pruning` (4-season staggered) | `3A-1` | no | `world_ticker.gd:1699-1775`, `world_ticker_pruning.gd` |

---

## 3. Detailed Lane Contracts

### Lane 3A-1 (`sim-world` Core: Provinces, Economy, Auctions, Pruning)
- **Modules (`<= 800` LOC each):**
  - `provinces/{mod,map_production,provinces_season,buildings,cave_abode,map_change,great_projects}.rs` — `S2_spring`, `S6_{map_prod,provinces,abode,map_change}`; `CaveAbode` keeps Tụ Linh layer-1 `home_array_density`, free grade-1 starting room, NPC aggregate.
  - `economy/{mod,world_economy,world_money,market_eval,market_ops,barter,pavilion}.rs` — `S1`, `S7_economy`, and `S7a_money` 6-stage flow:
    1. Mines → stipends → upkeep → **Stage 4 baskets/stones** → **Stage 4b unified craft workshop fuel (`burn_craft`, strictly after baskets)** → market income → Stage 6 treasury invest `max(0, Tr - R) * inv_frac` (`R = (1 + reserve_mult) * (stipends + cash_costs)`).
    2. Maintain `pool_reserve_floors` (`_DEFAULT_POOL_RESERVE_SEASONS = 2.06`) on `pool:<sect_id>`.
  - `auctions/{mod,pool,bidding,clearing}.rs` — `S7b_auctions` (`tick_world_season`: fallen-sect/dead-consignor cancel, `stagger_mod = 16 / auction_mult`, `announce_lead = 4`, `announced → open`; **NEVER auto-resolve player-involved open auctions inside `WorldTicker`**) + `auto_resolve_open_auctions` (`S0_auctions`) + `reconcile_player_refunds` (post-tick).
  - `pruning/{mod,dead_strangers,items_clutter,events_auctions}.rs` — `S11_prune` staggered by `season % 4`:
    - **Spring (`0`):** dead-stranger stubbing (`compacted=true`), event pruning, watch-retained snapshot.
    - **Summer (`1`):** dead/unowned mundane item GC & `prune_expired_event_state`.
    - **Autumn (`2`):** living-NPC item clutter 4-bucket shard (`posmod(year, 4)`).
    - **Winter (`3`):** dead-cast compaction (**defer non-cast strangers to Spring** so Winter never stamps `cast_compacted=true` first!) + old auction pruning.
- **Hard invariants & tests (`world_econ_prune.rs`):**
  - Every currency mutation routes through `MoneyLedger` (`|gap| < 1e-5` always).
  - **Listing-fee escrow:** `consign_auction_item` calls `hold_fee` (`2%` appraisal, `player_reserve ∈ [listing_fee, max(listing_fee, floor(10 * v_app))]`, `consign_max_lots = 2`, `T-1` cutoff).
  - **Per-lot release & reserve re-check:** `clearing` calls `release_fee(lot)` **immediately after lot `i` bidding closes and BEFORE its sold/unsold transfer** (never bulk at auction start), AND **re-checks reserve floor at settle** (Mutation Bug #5, `64b8fa496`). Cover `refund_person_deposit` non-player detach edge case.
  - Proptest: 200 randomized multi-season economy/auction/consignment sequences asserting `|gap| < 1e-5`, `check_escrow_invariant() == Ok(())`, `WorldDb::audit() == Ok(())`.

### Lane 3A-2 (`sim-world` Core: Sects, Ties, Memories, Demographics, BuildGen, RatingBg)
- **Modules (`<= 800` LOC each):**
  - `demographics/{mod,s2_people,admission,beasts,duels}.rs` — `S2_people` (aging, `effective_lifespan_for_mortality`, mortality hazard, `kd_fated_bt_mult`, `ht_breakthrough_dampener`, `ht_floor_bt_mult`), `S4_admission` (`allocate_claims`), `S4b_beasts`, `S5_duels` (`sim_combat::engine::run_fight`, `duel_is_underdog`, `duel_kill_chance`, `capture_spectator_replay`), `S6_beasts` (`BeastKeeper` + `InsectColonyKeeper`), `npc_death` / `old_age_death` (always invoking `ledger.migrate_player` on player transitions — Mutation Bug #1, `64b8fa496`).
  - `sects/{mod,politics,wars,succession,economy,works,members}.rs` — `S3_sects` (`sect_politics` war/diplomacy/conquest/rebellion/succession, sect economy/works/members). **Preserve loyalist drift on conquest** (Mutation Bug #6, `64b8fa496`).
  - `ties/{mod,ties_ops,tie_tick,families}.rs` — `S8b_ties` (**7-pass numeric `_id_key` ordering** via `PersonId::cmp_numeric`, never lex string order), `Families::link`, `mark_hook_dirty` incremental hook pass, `harden`, `evict_to_limit` (6/16 caps), `close_ties` / `inherit` (`_eldest_first`). **Betrayal MUST end active spouse/sworn-sibling bonds** (Mutation Bug #9, `5e225e476`).
  - `memories/mod.rs` — NPC memory storage/decay/query (placed in `sim-world` to untie the legacy `agency` cycle).
  - `build_gen/{mod,generator,cast_builds,preflight}.rs` — NPC build generator using Wave 2 `sim-rules::dao::allocator` op-capped solver + `StatSheet`, plus `build_preflight_analyzer` (`art_tag_grant` / `root_lacks` parity — Mutation Bug #7, `64b8fa496`).
  - `rating_bg_compile/{mod,season_batch,service}.rs` — **`T-1` lag ratings batch** using `sim_combat::ranking` (`rayon` strictly behind `parallel` feature, `wasm32`-clean), indexed slot scatter + pair-ID order fold → **1T == 2T == 16T bit-identical** (live budget `2,400`, stress `6,000` configurable).
  - `builder/mod.rs` — deterministic world topology/sect/cast bootstrap helpers (composed with `sim-story::agency` in `sim-session::worldgen`).
- **Verification (`world_sects_ties.rs`):** `TieTick` proptest (100 random tie/betrayal/death/inheritance graphs asserting zero dangling spouse on betrayal & `WorldDb::audit() == Ok(())`), conquest loyalist-drift test, `build_preflight` test, 1T==2T==16T `rating_bg_compile` hash test.

### Lane 3B (`sim-story` Core: Events, Quests, Interaction, Cast Life, Agency & Dynamic Ages)
- **Zero-cycle rule:** depends ONLY on `sim-world` (and downstream pure/state crates); zero `sim-api`/`sim-session` deps.
- **Modules (`<= 800` LOC each):**
  - `events/{mod,conditions,engine,resolver,stories,validator}.rs` — `S8_claims_prepass`, `S8_event_engine` (342 stories / 1,112 events, `pulse_chance`, `pulse_realm_weight_multiplier`, `on_season_start`, `drain_queue`, `resolve_event`, `start_story`, `advance_story`). **Guard dead actors before firing follow-ups** (Mutation Bug #4, `64b8fa496`).
  - `interaction/{mod,service,dialogue_voice}.rs` — `S8_interaction` + NPC interaction verbs delegating pure math to `sim_rules::interaction_rules` and tie/memory writes to `sim_world`.
  - `scripted/mod.rs` (`S8_scripted`), `evergreen/mod.rs` (`S8_evergreen` tournaments/cycles), `quests/{mod,board,generator,service}.rs` (boards, generation, accept/deliver/abandon/stage, deadline checks).
  - `cast_life/{mod,arrivals,living_era,marriages,natal_sync}.rs` — `S8_cast_life`, `S8_living_era` (Dao Congress, Apex Cultivator, Spirit Vein Surge, Frontier Omen), `S8_marriages` (skip Y1200 S0 worldgen marriages), `S8_natal_sync`, plus empty `S9_traits` & `S10_news` markers.
  - `agency/{mod,tier_cadence,ambition,travel,colocation,arcs,milestones,dynamic_ages}.rs` — `S8_3_agency` (Formula A `agent_phase_id` FNV-1a cadence, Formula B ambition, Formula E/I sticky tiers + 80-season soft demotion, travel cost matrix/resolver, co-location, `NpcArcEngine`) + `S10b_dynamic_ages` (`collect_season_stats_and_ht_falls`, `tick_annual_spring`, `evaluate_era_scores`, `compute_coalition_friction`, Great Power promotion/demotion, `form_ruin` / `resolve_ruin_delve`, `downsample_annual_series`).
- **Hard invariants & tests (`story_engine.rs`):** `S8_3_agency` signature takes **NO `&mut GodotPcg32` `session.rng`** (ADR-0017; FNV-1a keyed local streams over sorted IDs only); **sworn siblings never kill each other in arc duels** (Mutation Bug #8, `1fc51d585`); dead-NPC follow-up refusal test; `S10b` Great Power shift & era transition unit tests.

### Lane 3C (Wave 3b — Runs After `3A-1`+`3A-2`+`3B` Merge) — `sim-session`: Live `WorldTicker`, Observer Loop, Actions & Step Replay
- **Exact `ticker.rs` pipeline (`game_session.gd:1550-1866,15455-15495`):**
  - **Mortal `pass_season(mode)`:** pre-tick (techniques → rent → cultivation → upkeep → natal/exhaustion) → **`S0_auctions`** → **`season += 1`** (roll `year` on `season == 4`) → expire flags → yearly/season-start hooks → `_roll_ratings()` (`T-1`) → **`S0_pre_tick`** → `WorldTicker::tick` (`S1..S11_prune`) → post-tick (reconcile sect/widow/refunds → companions → quests → `StatSheet` rebuild → old-age check → `_start_ratings()` for `T+1`).
  - **Observer `pass_world_only_season()`:** **`S0_auctions`** → `season += 1` → expire flags → `_roll_ratings()` → **`S0_pre_tick`** → `WorldTicker::tick` (`S1..S11_prune`) → par manuals / pavilion leaks → `_start_ratings()` *(never calls Mortal `_yearly()` or player hooks)*.
- **Step Replay Oracle (`sim-session/src/step_replay.rs` + `tests/step_replay_oracle.rs`):**
  - Loads read-only `v2/tests/sim-oracle-tests/fixtures/step_replay_deltas.json`: `2` mortal runs (`seeds [11, 23]` × `8` seasons = `512` records) + `2` observer runs (`seeds [11, 23]` × `2` seasons = `128` records) + `inertness_check` (`with_hook == without_hook` hash + `rng_state`).
  - Per-step schema verified: `{seq, step, y, s, abs, rng, h, c: {p,liv,dead,it,sc,pr,ti,ev,au,qu,ar,wr}, m: {now,mint,burn,pnet,gap}, d: {b,die,ev,ti,ar,wr,au,it,rc}}`.
  - **Tolerances (Blueprint §2.1 & §5.2):**
    1. **Hook order:** exact 32/32 per season (`order_mismatches == []`).
    2. **RNG state:** exact `rng` match (compare `u64` two's-complement against Godot's signed `i64` decimal string) & `d.rc` (`S8_3_agency` strictly `rc == false`).
    3. **Discrete counts/deltas (`c.*`, `d.*`):** exact match; any last-bit boundary flip requires printed margin `< 1e-12` + user-signed `parity/oracle_deviations.json`.
    4. **Money (`m.*`):** `now/mint/burn/pnet` within `<= 1e-9` rel (vs `0.0001`-snapped fixture) and **`|m.gap| < 1e-5`** on EVERY step.
    5. **Hashes & audit:** `sim_projection_hash` verified at `start`, `end`, and `S11_prune`; `WorldDb::audit() == Ok(())` after every season.
    6. **Dual coverage:** run BOTH seeded chains (`seeds [11, 23]` via `builder`) AND anchored Y200 multi-season chains (`8` mortal + `4` observer) verifying **0 unconsumed save paths** across `TTD2` roundtrip.
- **Wave 3 Action Handlers (`sim-session/src/actions/` + `tests/action_vectors_oracle.rs`):**
  - Wire & pass 100% of Wave 3 families from `action_vectors.json` over real pre-states (`mortal_base`, `mortal_hq`, `mortal_rich`, `observer_plain`):
    - Full families: `turn_verbs` (7), `cultivation_breakthrough` (6), `dao_do_way` (14), `loadout_items` (21), `economy_market_auction` (19), `sect_politics` (18), `quests_events_interactions` (27).
    - Core subsets: crafting (`craft`, `slot_talisman`, `tier_raise`), abode/beasts (`claim_abode`, `plant`, `harvest`, `set_beast_active`), observer (`enter_observer_mode`, `detach_to_observer`, `observer_set_watch`, `set_storyteller_rules`).
    - Assertions: exact `ok` parity, refusal code parity, `|money_ledger_gap| < 1e-5`, and `WorldDb::audit() == Ok(())`. *(Remaining 25 `god_mode_op` + full forging/colony workshops close in Wave 4.)*

### Lane 3D (`render/fight/` Fight P4a, 28-Archetype VFX, Formation Board & `FightScreen`)
- **4-Method `FighterVisual` Interface (`render/fight/fighter_visual.ts`, Blueprint §4.2):**
  ```ts
  export interface FighterVisual {
    load(art: FighterLook, scope: ResourceScope): Promise<void>;
    pose(p: Pose, t01: number): void;
    anchor(a: "head" | "hand" | "chest" | "feet"): Vec2;
    dispose(): void;
  }
  ```
  P4a renders portrait-frame cards (`vfx_portrait_juice` GLSL, lunge/recoil/hitstop/KO shatter) with exact semantic anchors so post-cutover P4b painted living fighters drop in with zero VFX/timeline edits.
- **Porting `vfx_census.json` Cleanly (~2k TS/GLSL LOC, NOT 17.1k LOC of Godot Boilerplate):**
  - `render/fight/shaders/`: port all **17** fight `.gdshader` files to WebGL GLSL (`duel_scroll_backdrop` + 16 `vfx_*`: `aura_column`, `blade_arc`, `dao_array`, `domain_wash`, `earth_fissure`, `energy_bolt`, `flipbook`, `flipbook_add`, `impact_bloom`, `ink_ribbon`, `ink_ring`, `portrait_juice`, `projectile_sprite`, `prop_burn`, `qi_beam`, `ward_mandala`).
  - `render/fight/{vfx_timeline,archetypes,rigs,persistent_layer,palette}.ts`: **1 pure scrub-exact `setTime(tMs)` beat interpreter** reading `assets/data/vfx_recipes.json` (28 archetypes, 668 arts, 57 wards, 27 talismans, 23 tribulation bosses) + compact data tables covering all 6 non-recipe buckets (`85.83%` of `fight_vfx_layer.gd`):
    1. **28-archetype choreography table** (`9.25%` bucket: `bagua_array_lock..vine_snare_bloom`) + **5 parametric signature keys** (`head_style`, `path_style`, `projectile_count`, `prop_id`, `volley_pattern`; 0 hardcoded art IDs outside `basic_attack`/`phu_bao`/`tribulation_strike`).
    2. **6 rig presets** (`12.87%` bucket: `support`, `curse`, `cleanse`, `temple_bell`, `ward_shatter`, `tribulation_boss`) over pooled `InstancedMesh` quads/ribbons + 15 prop textures & 56 layer-only asset paths (`companions/comp_*`, `flipbooks/imp_*`, `status_auras/aura_*`, `masks/domains/*`).
    3. **Persistent & juice layer** (`29.81%` bucket: status auras, ward mandalas, 8 companion strikes, chains/motes, `Composed`/`Pressing` stance badges, floating damage numbers, KO climax).
    4. **Single palette + safety limiter** (`11.48%` bucket: 229 color literals collapsed into semantic tokens; hard **`<= 3 flash/s`** photosensitive cap; `reduced_motion` disables flash/shake/ambient drift).
- **UI & Audio (`ui/windows/fight/{route,FightScreen,PlaybackBar,AutopsyPanel,FormationBoard}.tsx`):**
  - `route.tsx`: `kind: "fight"`, `surface: "full_screen"` (no colliding global single-letter hotkey; scoped playback shortcuts `Space`, `1/2/3/4` when active).
  - Playback bar (`0.5×/1×/2×/4×`, pause, step-beat, scrub, skip-to-result), autopsy `BreakdownTable`, missed-casts view, `CombatSfxMixer` (`stopAll()` + duck restore within `<= 30 ms` on pause/seek).
  - **`FormationBoard.tsx`** (mirroring `src/ui/formations/formation_board.gd`): 50 diagrams, unlocked nodes, `+/-`/condition slots, feed links, dual presets, stone fuel & reservation preview wired to live `SetDiagram`/`PlaceDiagramArt` commands.
- **Verification (`wave3_fight.spec.ts`):** live `RunPracticeFight` via `SimHost`, `0.5×/1×/2×/4×` + pause/step/skip, `<= 3 flash/s` + `reduced_motion`, Formation Board edit roundtrip, **30-cycle `ResourceScope` `Δgeometries = Δtextures = 0`**, retained screenshots `wave3_fight_p4a.png` & `wave3_formation_board.png`.

### Lane 3E (`render/dao_do/` 8,066-Node `InstancedMesh` + 301-Way Graph & `DaoDoScreen`)
- **`render/dao_do/{dao_scene,node_mesh,edge_mesh,halo_mesh,grid_picker,dao_camera,way_graph}.ts`:**
  - `ManagedScene` on the single persistent `WebGLHost` with **on-demand rendering (0 idle frames)**; all GPU resources registered in `ResourceScope`.
  - **1 `InstancedMesh`** rendering all **8,066** Dao Do v5 nodes + RGBA `DataTexture` state buffer (unallocated/reachable/planned/open/notable/keystone/dim-filtered; `< 0.5 ms` state upload on hover/plan edit).
  - **1 instanced edge-ribbon mesh** for all **8,933** edges (active/planned/Chaos-gate crossings) + cluster mastery halos (`863` non-keystone + `43` keystone clusters).
  - **O(1) spatial grid-hash CPU picking** + `<= 60` pooled DOM notable labels + pan/zoom/minimap/fit + `<UncontrolledTextInput>` search (`TextNorm.fold()`) + stat/element filter.
  - **Reused for 301-Way (`way_graph.ts`)** loading any Way from `DaoWayGraphView` + Side-Trees panel + Mastery popover + Glimpse modal + Build Delta Ribbon.
- **Live Wiring (`ui/windows/dao_do/{route,DaoDoScreen,MasteryPopover,WayPanel,SideTreePanel}.tsx`):**
  - `route.tsx`: `kind: "dao_do"`, `surface: "full_screen"`, `hotkey: "t"`.
  - Hover/click drives `TooltipChain` (`TooltipLayer` + `BreakdownTable`); path preview shows shortest BFS path; commit dispatches live `DaoAllocatePlan`, `DaoRespecSubtree` (`tay_mach_dan` pill), `DaoApplyMastery`, `SideTreeApply`, `WayApply`, `WayGlimpse` commands to `SimHost`.
- **Verification (`wave3_dao_do.spec.ts`):** 8,066 nodes + 8,933 edges live render, hover/search/path-preview/allocate/respec roundtrip, 301-Way tab + Mastery popover, **30-cycle `ResourceScope` `Δgeometries = Δtextures = 0`**, retained screenshots `wave3_dao_do.png` & `wave3_dao_way.png`.

### Lane 3F (First 10 Registered React Windows via `import.meta.glob` + Shared Components)
- **Shared components (`v2/apps/web/src/ui/components/`):** `ItemCardView.tsx`, `PlaceholderArt.tsx` (magenta stripes + `PLACEHOLDER`, never a finished stand-in), `VirtualList.tsx` (`@tanstack/react-virtual` for `> 100` rows), `EntityLink.tsx` (`WindowHost` push + `TooltipChain` hover).
- **10 auto-registered `WindowHost` side panels (`v2/apps/web/src/ui/windows/<kind>/route.tsx`, all `surface: "panel"`, verified non-colliding hotkeys vs `t/q/F2/0/Esc`):**

| # | `kind` (`ui_contract.json`) | Hotkey | Live View & Core Interactions |
|---:|---|---|---|
| 1 | `character` | `c` | `CharacterDetail`: identity, realm/stage, 8-phase `StatSheet` w/ `BreakdownTable`, Cong Phap, gear, traits, Formation Board button |
| 2 | `inventory` | `i` | `Inventory`: `UncontrolledTextInput` search (`TextNorm.fold()`), `ItemCardView`, controlled/overflow badges, sets, `Equip`/`Unequip`/`Use` |
| 3 | `sect` | `s` | `SectDetail`: overview, treasury (`MoneyLedger`), wars/diplomacy, virtualized roster, works, live `Join`/`Leave`/`Promote`/`Lever` |
| 4 | `provinces` | `p` | `ProvinceDetail`: places, population/qi/tax `BreakdownTable`, buildings, great-project progress, map camera-jump |
| 5 | `rankings` | `r` | `Rankings`: `T-1` ratings ladder (virtualized), realm filter, row click → pushes `character` in `WindowHost` history |
| 6 | `market` | `m` | `MarketDetail`: regional bulk buy/sell, showcase lots, auction schedule link, live player balance |
| 7 | `quests` | `j` | `QuestsState`: active quests, local quest boards, live `Accept`/`Deliver`/`Abandon` |
| 8 | `news` | `n` | `NewsFeed`: Tier-2 localized chronicle/news (`sim-rules::text`), category filters, clickable `[[key|shown]]` links |
| 9 | `relationships` | `l` | `Relationships`: 6/16 cap pinned ties, family/sworn/dao-lu/enmity filters, interaction verb buttons + affinity tooltips |
| 10 | `wiki` | `F1` | `WikiIndex`: glossary/traits/realms/arts/effects codex, `UncontrolledTextInput` search, **`F1` Wiki suspend/resume** over `FullScreenHost` & `TooltipChain` depth-5 overflow |

- **Strict UI rules:** Rosewood CSS vars only (zero raw hex), `L10nStore` (`en`/`vi` 0 `[MISSING:]`), zero `three` imports in `ui/`, `EscRouter` + `WindowHost` 20-entry history + scroll restore, zero mocks (live Y200 `SimHost`).
- **Verification (`wave3_windows.spec.ts`):** open all 10 windows against live Y200 data, test `WindowHost` back/forward history, Vietnamese `UncontrolledTextInput` filter, `F1` Wiki suspend/resume over `dao_do`, 0 console errors, retained screenshots `wave3_window_character.png`, `wave3_window_sect.png`, `wave3_window_market.png`, `wave3_window_wiki_f1.png`.

---

## 4. Wave 3 Hard Exit Gate Criteria (All Must Pass)

| Gate | Exact Runnable Command | Pass Criterion |
|---|---|---|
| **Rust Suite & Parallel Determinism** | `cargo nextest run --workspace` ; `cargo nextest run -p sim-combat --features parallel` ; `cargo nextest run -p sim-world --features parallel` | 100% pass; `sim-combat` `1e-9` tol + `rng_draws` 200/200; 1T==2T==16T ratings/duels bit-identical; `MoneyLedger`, escrow & `TieTick` proptests green |
| **Step Replay Oracle (640 Records)** | `cargo nextest run -p sim-session -- step_replay` | 32/32 hook order/season; `512` mortal + `128` observer records match (`rng` exact, `S8_3_agency` `rc=false`, `|gap| < 1e-5` every step); `WorldDb::audit() == Ok(())`; 0 unconsumed save paths |
| **Action Vectors (Wave 3 Core)** | `cargo nextest run -p sim-session -- action_vectors` | 100% pass across Wave 3 families (`turn_verbs`, `cultivation_breakthrough`, `dao_do_way`, `loadout_items`, `economy_market_auction`, `sect_politics`, `quests_events_interactions` + core craft/abode/observer), `|gap| < 1e-5` |
| **CI Static, WASM & Binding Gate** | `python -I v2/tools/v2_check.py --ci` | PASS: `clippy -D warnings`, `sim-wasm --target wasm32-unknown-unknown`, `dag_purity`, `ts-rs` diff clean, LOC caps, banned patterns, `code-map` in sync |
| **JS Units & Native==WASM Parity** | `pnpm --filter web test:unit` ; `pnpm --filter web test:wasm-parity` | 100% unit pass; multi-season `WorldTicker` `SimHost` state hash & `rng_state` bit-identical between native and `sim-wasm` |
| **Playwright E2E + Retained PNGs** | `pnpm --filter web test:e2e` | 0 console errors; 30-cycle `ResourceScope` `Δgeom=Δtex=0` on Map, Fight P4a, Dao Do; `<=3 flash/s` & `reduced_motion` green; PNGs saved in `production/qa/evidence/v2/`: `wave3_fight_p4a.png`, `wave3_formation_board.png`, `wave3_dao_do.png`, `wave3_dao_way.png`, `wave3_window_character.png`, `wave3_window_sect.png`, `wave3_window_market.png`, `wave3_window_wiki_f1.png` |
| **Desktop Spikes Regression** | `pnpm --filter desktop test:spikes` | `S1` (Steam) & `S2` (`utilityProcess` `p99 <= 4 ms`, cancel `<= 20 ms`, JSON trace parse `<= 4 ms`) PASS |
| **Holdout & Blind Audit** | Fresh OS-random seed `step_replay` + Blind Opus Gate 3 audit | 0 regressions on holdout seed (`|gap| < 1e-5`, `WorldTicker` mean `<= 10 ms` / p99 `<= 20 ms` ratchet check), Blind Opus Gate 3 PASS |
