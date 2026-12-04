# ADR-0014: World Scale, Tick Order, and Simulation Budget

## Status
Accepted (2026-11-29, user ruling A2; TD-ADR & godot-specialist validated 2026-11-29; **Amended 2026-12-02 — Tier 2A + Tier 2B + Tier 2C + Algorithmic Optimization Complete: `WorldTicker.tick()` 72.75 ms mean [24s] / 78.97 ms mean [400s century bulk = 31.59 s], `AC-WD-17` PASS, `WorldBuilder.generate()` 3.84 s, Save/Load 21.21 MiB / 1.081 s / 1.257 s PASS**)

## Date
2026-11-29

## Last Verified
2026-12-04 (Godot 4.7.1-stable; Tier 2A + Tier 2B + Tier 2C native `world_core`, Code-Review Remediation `WorldDB` encapsulation / `SessionTeardown` cache eviction / `S4b_beasts`, and post-M2/M3/Great-Projects `S7_TOTAL <= 32 ms` sub-budget reconciliation verified against `src/gameplay/world/world_db.gd`, `src/gameplay/session/session_teardown.gd`, `src/gameplay/world/world_ticker.gd`, and `tools/perf/world_ticker_profiler.gd`)

## Decision Makers
Lead Architect (drafting Required ADR #6 to close 2026-11-22 Architecture Review Blocking Issue #3), codifying user rulings from 2026-11-15 (Living World Tick), 2026-11-21 (NPC Relationships sparse ties & S8b), 2026-11-22 (ADR-0003 D13 worker processes; ADR-0006 D6 `BackgroundCall`; stepped multi-season UX), 2026-11-24 (ADR-0008 D1 province lag), 2026-11-25 (`world_cultivators_min = 5000`), and 2026-11-29 (`OQ-TT-4`, `WorldDB` OQ #2–#5, S1–S11 tick reconciliation, ADR-0003 D13a release-export bootstrap dispatch, and Technical Setup Gate Risk #2).

## Summary
The living world simulates at least 5,000 cultivators, 705 provinces, 1,494 places, and ~200,000 items, requiring a decided architectural contract for record-scale bounds, deterministic season execution order, callee latency budgets, and concurrency boundaries. Originally baselined at ~459 ms/season (rising to 987 ms pre-Tier-2A as M2 features landed) against the `<= 150 ms` target, Tier 2A + Tier 2B + Tier 2C + Algorithmic Optimization (`native/world_core/` standalone C++17 GDExtension via ClassDB-only `WorldSimBackend`, persistent `WorldDB` People Sim SoA, `NativeDaoDoTree`, and hybrid `StatSheet`/`CombatPower` numeric fast paths) brought `WorldTicker.tick()` down to **72.75 ms mean** (24-season `ratings=on`, `78.97 ms` mean / `31.59 s` across 400-season century bulk) and `WorldBuilder.generate()` (5k) to **3.84 s** (5.28× faster than 20.3 s baseline), with bit-identical native/GDScript determinism. This ADR locks the world-scale bounds and `WorldDB` indexing/SoA/compaction guarantees, the canonical `S0` rollover + `S1–S11` single-threaded `WorldTicker` sequence (reconciled with `ADR-0008` D1's one-season province lag), the per-callee performance budgets, the `WorldSimBackend` native/GDScript-oracle boundary, and the offloading boundary for heavy fight batches.

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.7 (installed 4.7.1) |
| **Domain** | Core (simulation loop, world database indexing, threading/offloading boundary, performance budgets) |
| **Layer** | Foundation (governs Foundation `#3 World DB` & `#4 Time & Turn` scale/rollover contracts, and Feature `#28 Living World Tick` / `#24 NPC Builds` / `#48 Provinces` simulation budgets per `docs/architecture/architecture.md` System Layer Map) |
| **Knowledge Risk** | MEDIUM — `WorldDB`, `WorldTicker`, `Provinces`, and `BuildGenerator` are plain `RefCounted` GDScript using `Dictionary`, `Array`, `RandomNumberGenerator`, and `Time.get_ticks_usec()` (LOW risk; no breaking changes listed for 4.4–4.7 in `breaking-changes.md`). Concurrency boundaries rely on `BackgroundCall` (`Thread`, `ADR-0006` D6) and `RatingService` worker processes (`OS.create_process` using bootstrap `-- --rating-worker` user-arg dispatch + `TTD_RATING_WORKER=1` recursion guard, `WorkerThreadPool` fallback, `ADR-0003` Decisions 13 & 13a — **NEVER `-s`**, because Godot 4.7.1 release templates strip `-s` and `--path` per `export-probe-2026-11-29.md`), where `Thread` / `OS.create_process` release semantics are **NOT SOURCEABLE** in `docs/engine-reference/godot/` |
| **References Consulted** | `docs/engine-reference/godot/VERSION.md`, `breaking-changes.md`, `deprecated-apis.md`, `production/qa/evidence/tech-setup/export-probe-2026-11-29.md` |
| **Post-Cutoff APIs Used** | None (uses pre-cutoff `RefCounted`, `Dictionary` insertion-order semantics, `RandomNumberGenerator`, `Time.get_ticks_usec()`, `Thread`, and `OS.create_process`; avoids deprecated `OS.get_ticks_msec()`) |
| **Verification Required** | (1) Release-export (`[preset.1] "Windows Desktop"`, `build/windows/TenThousandDaos.console.exe`) `WorldTicker.tick()` profiling at ≥ 5,000 cultivators & ~200,000 items confirming ≤ 150 ms mean / ≤ 250 ms p99 (Phase C Milestone 0 Track 2 gate; current baseline ~459 ms). (2) Release-export `AC-WD-17` `WorldDB` 10× lookup & `D = 45,000` dead-bloat scaling benchmark (`< 2.5×` ratio; provisional `≤ 0.05 ms` ceiling). (3) Release-export `AC-KMD-54` / `AC-NB-14` Đạo Đồ allocation timing (`≤ 50 ms` at 566 pts, `≤ 5 ms` at 120 pts). (4) `ADR-0003` Decisions 13 & 13a worker-process (bootstrap `-- --rating-worker` user-arg dispatch + `TTD_RATING_WORKER=1` guard, never `-s`) & `ADR-0006` D6 `BackgroundCall` release-export verification on `[preset.1] "Windows Desktop"` (`build/windows/TenThousandDaos.console.exe`, shared with those ADRs) |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | `ADR-0001` (Accepted: pure headless fight engine & closed-form `rating_clash`), `ADR-0002` (Accepted: session stream + `RngUtils.stable_hash` keyed streams, no global RNG), `ADR-0003` (Accepted: D13 & D13a bootstrap `-- --rating-worker` worker-process rating batches, one-season-late application, O(1) `RatingService.world_fight`), `ADR-0004` (Accepted: 8,057-node drawn Đạo Đồ map loaded from `dao_do_map.json`), `ADR-0006` (Proposed: `GameSession` facade, read-only `GameQuery` copies, D6 single `BackgroundCall` worker thread), `ADR-0008` (Accepted: `provinces` table, D1 one-season province lag), `ADR-0009` (Accepted: 1,909-person world-depth cast & 21 authored beasts in `world_history.json`), `ADR-0011` (`docs/architecture/adr-0011-save-format-and-worlddb-persistence.md`, Accepted: `WorldDB` 20+1 tables, S11 `prune_events()`, `from_dict(copy_tables = false)`), `ADR-0012` (`docs/architecture/adr-0012-data-driven-config-and-registry.md`, Accepted: lock-free recursively frozen `GameData`), `ADR-0013` (`docs/architecture/adr-0013-stat-sheet-and-provider-interface.md`, Accepted: `StatSheet` Core boundary, `WorldTicker` per-NPC `StatSheet.build()` exemption, `GameData`/`Ladder` realm lookups) |
| **Enables** | Phase C Milestone 0 Track 2 `WorldTicker` profiling & optimization (`~459 ms → ≤ 150 ms`), S1–S11 tick reconciliation (`AC-TT-37`), S11 `WorldDB.prune_events()` & dead-record compaction (`AC-WD-16b`), and Phase C epics for `#24` NPC Builds, `#28` Living World Tick, `#19` Spirit Beasts, and `#20` Market Auctions |
| **Blocks** | Architecture Review PASS (`2026-11-22` Blocking Issue #3: `TR-world-001..004`, `TR-items-001`, plus `TR-meridian-001` runtime enforcement) and Technical Setup → Pre-Production gate |
| **Ordering Note** | Accept alongside `ADR-0005` / `ADR-0006` and Milestone 0 companion ADRs before starting Phase C Milestone 1 feature builds. S1–S11 tick reordering must run with explicit census/seed re-baselining (Migration Plan Step 3), never mixed silently into unrelated commits |

## Context

### Problem Statement
The 2026-11-22 Architecture Review (`docs/architecture/architecture-review-2026-11-22.md`) returned **FAIL** with Blocking Issue #3: *"No world-scale and simulation-budget ADR: the tick (`AC-LW-26`), callee budgets, 5,000 cultivators and 200,000 items have no decided budget (`TR-world-001` to `004`, `TR-items-001`)."* `TR-meridian-001` (`≤ 50 ms` at 566 points / `≤ 5 ms` at 120 points) also remained only `Partial` in `ADR-0004` as an unowned verification item.

Meanwhile, the simulation has grown substantially since `architecture.md` v1 (2026-11-13):
1. **Population and data scale doubled down on full-world richness:** The floor `world_cultivators_min` rose from `3,000` to `5,000` (`2026-11-25`), `world_history.json` expanded to `1,909` authored people (`1,748` living, `161` dead) and `21` authored beasts (`ADR-0009`), `WorldDB` expanded to `20` live tables (plus `#20` Market's ratified Phase C2 21st table `"auctions": "c"`), `705` live `provinces` and `1,494` `places` run every season (`ADR-0008`), and the world carries `~200,000` item records at scale (`TR-items-001`).
2. **Live tick order diverged from ratified design:** `src/gameplay/world/world_ticker.gd` currently runs Map/Provinces/Economy/Money/Politics/Abode **before** the People step, runs `TieTick.run()` **before** `InteractionService` and `EventEngine`, creates newcomers via `BuildGenerator.create_person()` **before** `SectAdmission.fill_claims()`, and omits Spring S11 dead-record compaction and `WorldDB.prune_events()` while stamping every tick event `"news": true`.
3. **Live tick latency exceeds budget by ~3×:** The measured season baseline is **~459 ms/season** (`ADR-0008:61, 170`; `gate-technical-setup-2026-11-29.md:35, 62`) against the `≤ 150 ms` mean / `≤ 250 ms` p99 target (`TR-world-002`, `AC-LW-26`). Unbounded dead-person/event accumulation, 50–100+ redundant `WorldDB.living()` array allocations per season, `all("people")` bypasses, Spring 200k-item scans (`ItemRarity.decay_lost`), and post-load `_build_tie_index()` dirty-all storms directly threaten multi-century playability.

### Current State (Measured & Inspected 2026-11-29)
- **Live `GameSession._pass_season(mode)` (`src/gameplay/session/game_session.gd:661–745`):** Resolves outgoing player actions (Steps 1–7), advances `(year, season)` (Step 8), runs seasonal resets and Event Engine cleanup (Step 9), runs `_yearly()` on Spring rollover (Step 10, L748–762), runs `event_engine.on_season_start` (Step 11), applies one-season-late ratings via `_roll_ratings()` and calls `db.mark_hook_dirty(player.id)` (Step 12), calls `ticker.tick(rng, year, season)` and syncs `player.tie_rows` (Step 13), checks secret-realm transitions (Step 14), resolves quests and local board refresh (Step 15), decrements `_bulk_left` and starts next season's rating batch `_start_ratings()` (Step 16), then checks old-age death and calls `sync_player()` (Step 17).
- **Live `WorldTicker.tick(rng, year, season)` (`src/gameplay/world/world_ticker.gd:34–159`):**
  1. `Ties.set_now(_db, abs_season)` (L40) & `MoneyLedger.open_season()` (L43–45).
  2. World/Map/Economy/Politics pre-people block (L46–55): `MapProduction.season` → `Provinces.season(_gd, _db, season, year)` → `WorldEconomy.season` → `WorldMoney.season` → `SectPolitics.season` → `CaveAbode.npc_season` → `MapChange.season`.
  3. Spring `ItemRarity.decay_lost` (L56–58) & Spring `TalentPlace.recompute` (L60–61).
  4. People loop over `_db.living()` (L64–112): age, `NpcTraits.fade`, `old_age_death` (estate + `items_on_death` + `_succeed_leader`), `NpcTraits.update_waning`, stage advance + `_builds.refresh_power`, breakthrough + `_db.mark_hook_dirty` + `_builds.refresh_power`.
  5. `_intake(rng, cultivators)` (L113, L266–366): creates loose persons via `_builds.create_person` first, then allocates claims via `SectAdmission.fill_claims` and mutates `sect_id`/`npc_traits` post-hoc.
  6. Rare duel (`event_chance_per_season = 0.6`, L114–144): `ratings.world_fight` (or `CombatPower.duel`), lethal roll (`duel_kill_p = 0.05`, `duel_kill_p_max = 0.25`), rival tie enqueue.
  7. `TieTick.run` (L146) → `InteractionService.tick_world_season` (L148) → `event_engine.run_npc_season` (L150–158).
  8. No S4b wild beast refill; no S11 compaction/pruning; `_log()` (L578) marks all tick events `"news": true`.
- **Live `WorldDB` (`src/gameplay/world/world_db.gd`):** 20 tables in `TABLES`, live Dictionaries returned to simulation, lazy indexes `_living`, `_owner_ix`+`_ord`, `_tie_ix`+`_tie_pair`+`_tie_hook`+`_hook_dirty`, `_kids_ix`, and eager `_event_index`. Known scaling hazards documented in `design/gdd/world-database.md:315–326`.
- **Live `BuildGenerator.allocate()` (`src/gameplay/build/build_generator.gd:266–315`):** Greedy frontier priority array using `bsearch_custom` (no frontier rescan per point), but lacks `tree_alloc_budget_ms` and `tree_alloc_max_pops` safety guards today.
- **Measured Performance Baseline:** Full season tick `~459 ms/season` (`ADR-0008:61, 170`); 5,000-NPC world generation `~15.2–15.3 s` post-Stage-8 (`world-database.md:475`); 10,000-fight rating batch `~49 s` on 12 worker processes (`ADR-0003` D13).

### Constraints
- **Strict seed determinism (`TR-sim-001`, `ADR-0002`):** Same seed and player actions must produce bit-identical `WorldDB` dumps and event logs; no thread-scheduling race or wall-clock cutoff may perturb deterministic outputs in cast export, CI, or replay.
- **Anti-pillar (no granular world sim):** Abstract record updates only — never simulate per-NPC travel paths, per-item physics, or per-tile agents (`game-concept.md`).
- **GDScript only, headless `RefCounted`:** Gameplay simulation uses no `Node`, scene, or autoload (`architecture.md` Module Ownership). GDScript in-process threads cap around `×2.5` on 16 cores due to `String`/`Dictionary` ref-count traffic (`ADR-0003` D13).
- **UI responsiveness (`TR-power-001`, `ADR-0006` D6):** Main-thread UI frames must never exceed `33 ms` during season resolution or rating batches.
- **Conservation invariants:** Spirit stones (`MoneyLedger.season_check().gap == 0`) and estate/item transfers (`Living World Tick` Formula F) must remain strictly conserved across deaths, upkeep, and auctions.

### Requirements
- **`TR-world-001`:** Support at least `5,000` living cultivators (shipped floor `5,000` since 2026-11-25; never under `3,000`) with per-region/per-province work once per season.
- **`TR-items-001`:** Scale cleanly to `~200,000` item records at `5,000` cultivators without linear per-owner scans.
- **`TR-world-002`:** `WorldTicker.tick()` mean `≤ 150 ms` and p99 `≤ 250 ms` at `5,000` cultivators (`AC-LW-26`, provisional target; 400-season century bulk `≤ 60 s` per `AC-LW-40`).
- **`TR-world-003`:** One canonical fixed season execution order naming every callee (`S0` session rollover + `S1–S11` living-world sequence, expanding `tr-registry.yaml`'s legacy `S1–S10` wording).
- **`TR-world-004`:** Callee budgets inside the tick: Sects `≤ 8 ms` mean / `≤ 15 ms` p99; Ties S8b `≤ 7 ms` p95 (hook pass `≤ 3 ms` p95); Map/Provinces `≤ 20 ms` mean / `≤ 50 ms` p95 (`Provinces.season ≤ 5 ms` `AC-PV-24`).
- **`TR-meridian-001`:** Đạo Đồ NPC allocation `≤ 50 ms` at `566` points and `≤ 5 ms` at `120` points (`AC-KMD-54`, `AC-NB-14`), bounded by deterministic pop cap and runtime safety cutoff.

## Decision

### 1. World Population, Record Scale Bounds, and `WorldDB` Indexing (`TR-world-001`, `TR-items-001`)

The simulation targets and bounds world scale as follows:

| Dimension | Authoritative Target / Bound | Mechanism Enforcing Scale |
|---|---|---|
| **Living cultivators** | `>= 5,000` (`world_cultivators = 5000`, `world_cultivators_min = 5000`; `~27` Nascent Soul [Nguyên Anh], `~3` Deity Transformation [Hóa Thần]; `1,909` authored cast [`1,748` living, `161` dead] + procedural fill; hard invariant never `< 3,000`) | S4 intake (`spawn = max(max(world_cultivators, world_cultivators_min) - C, 0)`), `bt_fate` gating |
| **Geography & tables** | `705` provinces (`468` settlement, `237` wilderness), `1,494` places, `20` baseline `WorldDB` tables + Phase C2 21st table `"auctions": "c"` (`5` unused 1-char prefixes remaining) | Fixed world (`world_provinces.json`, `ADR-0008`), flat `WorldDB.TABLES` (`world-database.md` Rule 2) |
| **Items** | `~200,000` item records in `"items"` at `5,000+` cultivators | `WorldDB` lazy `_owner_ix` + `_ord` (`items_of`), 8-key `stack_key` merging (`item-database.md` F.G), Spring `ItemRarity.decay_lost` (targeted index over Lost items in M0 Track 2) |
| **Relationships (`ties`)** | Sparse pair records only; opinions computed on demand (`NPC Traits` F3, zero storage) | `cap_ordinary = 6`, `cap_notable = 16` (`soft_reserve` 2 / 4), lazy `_tie_ix` / `_tie_pair` / `_tie_hook` + incremental `_hook_dirty` (`npc-relationships.md` Rules 5, 9, 15a) |
| **High-realm NPC Natal** | `0` full-world per-season tick writes across all `202+` Core Formation+ NPCs | Two-field lazy nourishment (`natal_base_seasons`, `natal_anchor_season`, `natal_paused`), targeted `BuildGenerator.sync_natal_pause()` only on affected S8/S8b/S9/`try_equip_acquired` shifts, quantized `natal_sig_bucket` (`natal_sig_step = 0.50`) preventing seasonal `#44` re-panel churn (`npc-builds.md` F5) |
| **NPC Companions** | `21` authored Spirit Beasts + bounded procedural cap: `npc_generated_beasts_max = 80`, `npc_generated_colonies_max = 40` (behind `npc_companions_enabled` flag) | Hard worldgen caps in `world_generation.json:npc_builds` (`npc-builds.md` F8); wild beast targets bounded per region (S4b) |
| **History & dead records** | Bounded active table size across 1,000+ simulated years | Spring S11 yearly upkeep: compact dead non-protected strangers (`> retain_full_years = 10`) to minimal stubs and prune old non-news events (`> news_keep_years = 50`) via `WorldDB.prune_events(event_ids)`, preserving Rule 19 exemptions (`fixed cast`, known people, prior lives, `past_ties`, chronicle, open quests/stories, held flags, `ties` cause payloads, and `#32` durable `Character` milestone fields) |

**`WorldDB` Index & Memory Contract:**
- Simulation modules read live `Dictionary` records from `WorldDB` (`world-database.md` Rule 14, OQ #3 Option A) to avoid per-tick copy overhead; frontends remain strictly isolated behind `GameQuery` / `StateSnapshot` / `Advisor` deep copies (`ADR-0006`).
- All hot lookups must use `WorldDB`'s secondary indexes — `_living` (`living()`), `_owner_ix`+`_ord` (`items_of()`), `_tie_ix`/`_tie_pair`/`_tie_hook`/`_hook_dirty` (`ties_of*`, `tie_between`, `hook_ties`, `take_hook_dirty`), `_kids_ix` (`children_of()`), and `_event_index` (`events_of()`) — achieving `AC-WD-17` `< 2.5×` scaling across 10× world size (`500 → 5,000` people, `20k → 200k` items) and `D = 45,000` dead-record bloat.
- **Required Milestone 0 `WorldDB` hardening (closing `world-database.md` scaling hazards):**
  1. Fix `_tie_on` gating so hook-tie mutations mark `_hook_dirty` even before warm-up, and make `_build_tie_index()` a pure read that never triggers a post-load dirty-all storm (`AC-WD-10b`).
  2. Maintain defensive inverse index maps inside `_owner_ix` and `_tie_ix` (`AC-WD-18b`) and add a single-retry recursion guard to `items_of()`.
  3. Add `WorldDB.prune_events(event_ids: Array)` stripping pruned IDs cleanly from both `_tables["events"]` and `_event_index` (`AC-WD-16b`), and prune emptied buckets in `_owner_ix`/`_tie_ix`/`_kids_ix` during S11.
  4. Replace `ItemRarity.decay_lost()`'s Spring full-table `db.find("items", ...)` scan over 200k items with a maintained Lost-item index or place-owned bucket lookup, and eliminate redundant `db.living()` array allocations and `all("people")` living-only bypasses inside the tick.

### 2. Canonical Fixed Season Rollover and `S1–S11` Tick Order (`TR-world-003`)

#### 2a. `GameSession._pass_season(mode)` Rollover Boundary (`S0`, Ratified `OQ-TT-4` Option A)
Every timed player action resolves the **outgoing** player season first, advances the calendar clock, and then invokes `_yearly()` and `WorldTicker.tick(rng, year, season)` stamped with the **incoming** `(year, season)` — preserving deterministic parity across existing seeds and tests:

1. **Outgoing player season (`Steps 1–7`):** `CongPhap.season_tick` → (`_bill_residence` target pre-cultivation fix) → player cultivation (`cultivate`/`closed_door` or Cap #8 `travel`) → `field.grow` → abode/works upkeep (routed to `_notices`) → natural `dan_doc`/`tam_ma`/`vitality` recovery → player aging → snapshot cycled secret realms (`realm_was_open`) → **Phase C2 `#20` end-of-`T` `"open"` auction auto-resolve via `MoneyLedger.new(db, player)` strictly BEFORE Step 8 `season += 1` and Step 13 `ticker.tick()`**.
2. **Clock advance (`Step 8`):** `season += 1`; if `season >= seasons_per_year`, `season = 0; year += 1; year_rolled = true`.
3. **Incoming resets & hooks (`Steps 9–12`):** Reset `season_time_used`/`heart_demon_used`, expire `interaction_buffs`, `_EventStore.expire_flags`, `event_engine.end_of_season_cleanup` → **Step 9b** player Natal Treasure seasonal tick (`#16`) → **Step 10** `_yearly()` if `year_rolled` (sect stipend, `formations.pay_upkeep`, `InteractionService.yearly_attitude_drift`, `on_year_start`; legacy `nurture_years` and `beasts.feed` retire to Steps 9b and 13b) → **Step 11** `event_engine.on_season_start` → **Step 12** `_roll_ratings()` (one-season-late batch apply, `ADR-0003` rule 13) + `db.mark_hook_dirty(player.id)`.
4. **Living-world tick & post-tick settlement (`Steps 13–17`):** **Step 13** `out.news = ticker.tick(rng, year, season)` + copy `player.tie_rows` → **Step 13b** player Spirit Beasts & Insect Colonies tick (`#19`, strictly after `ticker.tick()` so `MoneyLedger` is open and `out.news` holds event IDs) → **Step 14** `_check_secret_realm_transitions(realm_was_open)` + Market Rule 18 reachability & `ensure_stock` → **Step 15** `quests.on_season_end` & `quest_board.refresh_place` → **Step 16** decrement `_bulk_left` + `_start_ratings()` → **Step 17** rebuild `sheet()`, evaluate old-age death (`not life_over`), and `sync_player()`.

#### 2b. Single Authoritative `WorldTicker.tick(rng, year, season)` Sequence (`S1–S11`)
All seasonal world simulation executes in this exact, fixed order on the single session worker thread. Every callee is named, runs at most once per season, reads only state written by earlier steps in the same tick or prior ticks, and draws strictly from the passed `session_rng` (with single-draw derived seeds for variable-draw callees) or `ADR-0002` keyed streams (`RngUtils.stable_hash`):

| Step | Callee(s) | Owner | Reads | Writes | RNG Stream (`ADR-0002`) |
|---|---|---|---|---|---|
| **S0** | `GameSession._pass_season` Steps 1–12 (incl. end-of-`T` `"open"` auction auto-resolve before clock advance, Step 9b Natal, `_yearly()`, `_roll_ratings()`) | Session (`#4`, `#16`, `#20`, `#44`) | player, `w_meta`, `_rating_prev`, `"auctions"` | player, clock, ratings, `eval_cache`, `"auctions"` | `session_rng` (ratings: zero session draws) |
| **S1** | `Ties.set_now(_db, abs_season)`; `MoneyLedger.new(_db).open_season()` | `#28`, `#43`, `#46` | `year`, `season` | `w_clock`, `money` season books | None |
| **S2** | Spring `ItemRarity.decay_lost` & `TalentPlace.recompute`; People pass over `_db.living()` (hoist `player_id` above loop & skip player + player-owned beasts **before** aging): age (`beast_lifespan` for `is_beast`), `NpcTraits.fade`, `old_age_death` (`MarketAuctions.on_person_death` before `estate_at_death`/`WorldMoney.settle_death`, beast release & dead-beast erasure, `items_on_death`, immediate Sects succession), `NpcTraits.update_waning`, vitality recovery, stage advance (`BuildGenerator.on_stage_up` + `refresh_power`), breakthrough (`p.fates` or `ProgressionEdges.npc_step_chance`, `mark_hook_dirty`, `BuildGenerator.on_breakthrough` + `refresh_power`) | `#28`, `#13`, `#19`, `#20`, `#24`, `#26`, `#42` | `people`, `realms`, `places`, `w_talent`, `"auctions"` | `people`, `items`, `sects.leader_id`, `events`, `"auctions"`, `w_tie_queue` | `session_rng` (fixed per-person order); keyed `"<seed>:npc_grow:..."` for `#24` growth |
| **S3** | Sects season tick (`SectPolitics.season` + F17 intake demand `d_s`; great sects then vassals; `d_s = 0` for Strained/Collapsing) | Sects (`#26`) | post-S2 rosters/leaders, prior-season treasuries, `w_wars` | `sects`, `w_wars`, F17 demands `d_s`, `events` | Keyed on `(seed, season)` |
| **S4** | Pre-stub intake & admission (`_intake`): compute `spawn` to `max(world_cultivators, world_cultivators_min)`; roll candidate `(birthplace, linh_can, thien_phu)` stubs (incl. `birth_share = 0.3` parent births); run `SectAdmission.fill_claims` (Formulas D against S3 `d_s`) + `SectEconomy.pick_master`; invoke `BuildGenerator.create_person(rng, opts)` **once** per stub with final `sect_id`/`sect_rank`/`location_id`/`master_id` | `#28`, `#26`, `#24` | cultivator count `C`, S3 `d_s`, `scripture_pavilion` | new `people`, `sects.members`, `ties` (master/parent) | `session_rng` (+ keyed `Families.pick_parent`, `trait_key`) |
| **S4b** | Wild beast refill per region (`living-world-tick.md` Formulas I) | `#28`, `#19` | living wild beasts per region, danger | new ownerless `is_beast` `people` | `session_rng` (or keyed per region/season) |
| **S5** | Rare world duel (`event_chance_per_season = 0.6`): pick two living non-player non-beast cultivators; resolve via `RatingService.world_fight` (1 session draw) or `CombatPower.duel`; rating-backed `humbled` & `duel_kill_p` (`npc-builds.md` F7); enqueue close-fight rival tie | `#28`, `#44`, `#42`, `#46` | living cultivators, `ratings` | `events`, `w_tie_queue`, optional death/trait | `session_rng` (1 draw for `world_fight`) |
| **S6** | `MapProduction.season` → `Provinces.season` (**ADR-0008 D1: publishes province production contract strictly before S7 economy**) → `CaveAbode.npc_season` → conserved `BeastKeeper.npc_season` (`if money != null:`, `MoneyLedger.burn_many(..., "craft_fuel")` strictly above `reserve_by_realm`, running **after S2 `old_age_death`**) → `MapChange.season` | `#25`, `#48`, `#47`, `#19` | `places`, `provinces`, living NPC purses, sect holdings | `places`, `provinces`, `w_abode_npcs`, `money`, `events` | Keyed on `(seed, province/place, season)` |
| **S7** | `WorldEconomy.season` → `WorldMoney.season` (reads S6 contract & `W_dead`, pays `SectWorks` upkeep/building orders that land next season at S6 per **`ADR-0008` D1**, applies `T−4..T−1` Great-Seat `s_spend` saving pause for `realm >= 2`) → `#20` scheduled `S_abs == fire_season` `"open"` auction transition (never auto-resolving player-attended/open auctions inside `WorldTicker.tick()`) | `#43`, `#20`, `#48` | S6 province/region contract, `W_dead`, `sects`, `"auctions"` | `markets`, `money`, `sects` treasuries, `"auctions"` | Keyed / deterministic |
| **S8** | `InteractionService.tick_world_season` → `event_engine.run_npc_season` (overdue loans, expired buffs, off-screen NPC events; invokes `BuildGenerator.sync_natal_pause` only on affected CF+ NPCs whose `artifact_slots` changed) | `#30`, `#23`, `#24` | world state from S1–S7 | `people`, `events`, `w_loans`, `w_tie_queue`, affected Natal pause | Keyed streams (`game_seed`, `year`, `season`) |
| **S8b** | `TieTick.run(_gd, _db, abs_season)` (strictly **after S8**): drains `w_tie_queue` from S2–S8 in 7 sub-steps, then incremental `_hook_dirty` hook pass (invoking `sync_natal_pause` only on affected CF+ NPCs) | `#46`, `#24` | `w_tie_queue`, `ties`, `_hook_dirty` | `ties`, `people.tie_rows`, `w_tie_rows`, `events` | Keyed / deterministic |
| **S9** | NPC Traits seasonal pass (event-driven grants, expiries, modifier rows; invokes `sync_natal_pause` only on affected CF+ NPCs) | `#42`, `#24` | S2–S8b trait grants | `people.npc_traits`, affected Natal pause | Keyed (`trait_key`) |
| **S10** | Hand off news IDs (or seclusion digest for multi-season runs) to `GameSession` → Step 13b player companions → Steps 14–16 (`_start_ratings()`, piggybacking `T−2` `#20` `"m"` mirror wave outside `budget`/`panel_budget`) | `#44`, `#20`, `#4` | `people`, `ratings`, `"auctions"` | `_rating_batch` plan (background worker processes) | Keyed `"rank:..."` / `"rankp:..."` (`ADR-0003` D4) |
| **S11** | **Spring only (`season == 0`):** dead-stranger compaction (`> retain_full_years = 10` → stub) & `WorldDB.prune_events()` (`> news_keep_years = 50` non-news events), honoring all Rule 19 exemptions & `#32` milestone immunity, plus empty index-bucket sweep | `#28`, `#3` | `people`, `events`, `quests`, `event_flags`, `ties` | compacted `people` stubs, pruned `events` & `_event_index` | None |

**Reconciliation with `ADR-0008` D1 (One-Season Province Lag):**
Moving S2–S5 before S6–S7 preserves `ADR-0008` D1 intact: `MapProduction.season` → `Provinces.season` (S6) runs strictly **before** `WorldEconomy.season` → `WorldMoney.season` (S7). Sect building orders and upkeep paid during S7 `WorldMoney.season` (`SectWorks`) take effect on the following season's S6 `Provinces.season`. S3 (`SectPolitics` + F17 demand) reads post-S2 rosters and prior-season treasuries, keeping the same one-season financial lag without moving money before the economy.

**Stepped Multi-Season Budget Preservation:**
Multi-season player commands (`cultivate`, `closed_door`, multi-season `travel`, `retreat_until_ripe`, `seal_phu_bao`, `build_work`) MUST run `WorldTicker.tick()` sequentially for each elapsed season while keeping `_bulk_begin`/`_bulk_end` (or stepped `multi_begin`/`multi_step`/`multi_continue`/`multi_end` per `time-and-turn.md` Rule 7) active across the run so total internal rating fights across `M` seasons stay capped at `<= season_fight_budget` (`10,000` fights via Formula I remainder distribution) instead of exploding to `10,000 × M`.

### 3. Simulation Performance Budgets & Tracked Gap (`TR-world-002`, `TR-world-004`, `TR-meridian-001`)

All budgets are measured in a **headless release export build** (`[preset.1] "Windows Desktop"` → `build/windows/TenThousandDaos.console.exe`, official Godot 4.7.1 release template; replacing legacy `[preset.0] "Windows Combat Bench"` for full-game simulation benchmarks) at production scale (`>= 5,000` living cultivators, `705` provinces, `1,494` places, `~200,000` items):

| Scope / Callee | Target Budget | Source / TR-ID | Verified Status (`editor_debug`, Godot 4.7.1, seed 101, 5,000 cultivators — 2026-12-02) |
|---|---|---|---|
| **Full `WorldTicker.tick()`** | **`<= 150 ms` mean, `<= 250 ms` p99** | `TR-world-002`, `AC-LW-26` | **PASS** — 24s `ratings=on`: **72.75 ms mean / 64.50 ms p50 / 80.27 ms p95 / 210.69 ms p99** (**13.6×** faster than 987 ms pre-Tier-2A; hash `4221113862`); 400s century bulk `ratings=on`: **78.97 ms mean / 74.37 ms p50 / 121.52 ms p95 / 147.24 ms p99**; 24s `ratings=off`: **126.12 ms mean / 115.40 ms p50 / 152.48 ms p95** (`p99 = 290.61 ms` due to Season-0 cold SoA + `place_q` build in `editor_debug`; hash `1787762646`) |
| **400-season century bulk** | `<= 60 s` (progress line per simulated year) | `AC-LW-40`, `living-world-tick.md` Rule 18 | **PASS** (`tests/performance/world/century_bulk_bench.gd`, `ratings=on`): **`bulk_tick = 31.59 s`** (`1.90×` headroom); `AC-LW-16` `max |gap| = 6.76e-7 < 1e-5` **PASS**; S11 compaction `AC-LW-37..39` (`2,757` stubs, `0` broken, `0` heavy leaks, `4,435` old events pruned, `0` dangling refs) **PASS**. *Note on `AC-LW-27`*: `min_living = 4,999` in 40/400 seasons (1 below 5,000 when S5/S8 kills 1 NPC after S4 refills to 5,000; end = `5,000`) |
| **S1 Clock/Ledger & S2 People step** | Reported separately (S2 shrank via `WorldSimCore` + persistent SoA + `NativeDaoDoTree` + hybrid `StatSheet`/`CombatPower`) | `AC-LW-26`, `canh-gioi.md` OQ 21 | **Measured (24s `ratings=on`):** `S1 = 1.30 ms`; `S2_spring = 3.54 ms (p50 0.003 ms)`; `S2_people = 20.25 ms` (hybrid StatPower `217.9 -> 135.3 us/NPC`, `0.000` diff across 2,309 NPCs) |
| **S3 Sects (`SectPolitics` + F17)** | **`<= 8 ms` mean, `<= 15 ms` p99** | `TR-world-004`, `living-world-tick.md` F.G | **PASS** — **`3.65 ms`** mean |
| **S4 Admission (`_intake`) & S11 Prune** | Part of total tick budget | `TR-world-002` | **Measured (24s `ratings=on`):** `S4_admission = 9.30 ms`; `S11_prune = 0.68 ms` |
| **S6 Map, Abode, Beasts & Provinces (`T_map`)** | **`<= 20 ms` mean, `<= 50 ms` p95**; `Provinces.season` sub-budget **`<= 5 ms`** | `TR-world-004`, `AC-PV-24`, `ADR-0008:170` | **PASS** — **`S6_TOTAL = 4.65 ms`** (`S6_map_prod 1.82 ms`, `S6_provinces 1.90 ms <= 5 ms`, `S6_abode 0.57 ms`, `S6_beasts 0.34 ms` down from `2.34 ms` via lazy `_colony_holder_ids`) |
| **S7 Regional Economy & Market** | **`<= 32 ms` mean** *(reconciled post-M2/M3/Great-Projects/Compact-Dues from original pre-M2 `<= 8 ms` / Story 001 interim `<= 16 ms`)* | `living-world-tick.md` F.G, 2026-12-04 Addendum | **PASS (`S7_mean_le_32`)** — 2026-12-04 (`warmup=1`, 24s, 5k): **`S7_TOTAL = 25.41 ms`** (`ratings=on` native: `S7_economy 5.01 ms + S7_money 20.39 ms`), **`26.02 ms`** (`ratings=off` native: `S7_economy 5.27 ms + S7_money 20.74 ms`), **`27.73 ms`** (`ratings=off` GDScript: `S7_economy 6.18 ms + S7_money 21.55 ms`), down from `782.5 ms` = **30.1×–30.8×**; sub-breakdown inside `S7_money`: `WorldMoney.season ~8.8–9.2 ms` (SoA/C++17 stipends/baskets `~4.1 ms`, `GreatProjects` + `SectWorks` treasury rule `2.10 ms`, `SectEconomy`/`SectWorks` upkeep `1.02 ms`, market income `0.64–0.80 ms`, mines `0.21–0.31 ms`, heads draw `0.20–0.23 ms`, workshop fuel `0.11–0.17 ms`, `compact_dues 0.03–0.04 ms`) + `MarketAuctions.tick_world_season ~11.4 ms` (staggered quadrennial announcements & headless NPC/House clearing); full tick remains **`87.55 ms`** (`ratings=on`) / **`110.03 ms`** (`ratings=off`) `<= 150 ms` |
| **S8 NPC Events & Interaction** | Provisional `<= 10 ms` mean *(unallocated in `event-engine.md`)* | `living-world-tick.md:227` | **PASS** — **`S8_interact_events = 8.91 ms`** |
| **S8b NPC Relationships (`TieTick.run`)** | **`<= 7 ms` p95** (incremental `_hook_dirty` hook pass **`<= 3 ms` p95**) | `TR-world-004`, `AC-NR-31`, `tie_cost_bench.gd` | **PASS** — **`3.26 ms` mean / `3.23 ms` p95** |
| **S9 NPC Traits** | `<= 2 ms` median, `<= 5 ms` p99 | `living-world-tick.md` F.G | Absorbed inside tick (`TOTAL = 72.75 ms`) |
| **S10 Rating main-thread overhead** | `<= 10 ms` added to tick; player sync panel `<= 200 ms` | `Combat AC-CB-67`, `TR-power-001` (`AC-PR-51`) | **PASS** — in-process native `std::thread` batching (`ADR-0015` Tier 1) |
| **`WorldDB` warm indexed reads & `living()`** | **`< 2.5×` scaling ratio** (`10×` world & `D = 45,000` dead bloat); provisional `<= 0.05 ms` median per lookup | `AC-WD-17`, `TR-items-001`, `TR-world-001` | **PASS (`world_db_scale_bloat_bench.gd`)** — `10×` scale indexed lookups **`0.82×–1.05×`** (`< 2.5×`), `D = 45,000` dead-bloat **`1.00×–1.23×`** (`RatingService.refresh()` `1.02×`, `< 2.5×`) |
| **Đạo Đồ NPC allocation (`BuildGenerator.allocate`) & 5k Worldgen** | **`<= 50 ms` at `566` pts, `<= 5 ms` at `120` pts**; full 5k worldgen `<= 30 s`; `tree_alloc_budget_ms = 50.0`, `tree_alloc_max_pops = 2000` | `TR-meridian-001`, `AC-KMD-54`, `AC-NB-14` | **PASS** — `WorldBuilder.generate()` (5k): **`3.84 s`** (`ratings=on`, **5.28×** vs `20.3 s` baseline) / **`4.02 s`** (`ratings=off`); `NativeDaoDoTree.path_to` `67.65 -> 11.65 us/call` (`5.81×` vs GDScript CSR BFS / `~83×` vs original), `add_mods_numeric` `43.02 -> 12.84 us/NPC` (`3.35×`); `DaoDoAllocator` `0.091 ms` at `566` pts (`ADR-0015` Tier 1) |
| **Save/Load & UI 33ms Query Budget** | Save JSON `<= 25.0 MiB`; off-thread Save/Load `<= 2.0 s`; UI queries `< 33 ms` | `ADR-0011`, `ADR-0006`, `TR-power-001` | **PASS** — Compact NPC `Character.to_dict()` (54 defaults omitted for NPCs, player 100% canonical): 5k save JSON **`26.28 -> 21.21 MiB`**; zero-copy `to_dict(false)`/`load_dict(d, true)`: off-thread save **`1.081 s`** / load **`1.257 s`**; UI queries (`GameQuery`/`LandQi`/`Advisor`): `sect 0.17 ms`, `province 0.20 ms`, `refining_view 0.32 ms` warm, `market_view 4.7 ms` warm, `known_places 8.65 ms` warm, `rankings 27.8 ms` warm, `Advisor.alerts 2.47 ms` |

**Accountability on Remaining Differences vs. Original Targets:**
`WorldTicker.tick()` clears `<= 150 ms` mean and `<= 250 ms` p99 in `editor_debug` on 24-season `ratings=on` (`87.55 ms` mean / `101.29 ms` p99 at `warmup=1`, 2026-12-04; `72.75 ms` / `210.69 ms` 2026-12-02), 400-season `ratings=on` (`78.97 ms` mean / `147.24 ms` p99), and 24-season `ratings=off` (`110.03 ms` mean / `129.78 ms` p99 native; `149.84 ms` mean / `186.96 ms` p99 forced GDScript at `warmup=1`, 2026-12-04). Three transparent notes remain documented rather than hidden: (1) `S7_TOTAL` was formally reconciled on 2026-12-04 from the original pre-M2 `<= 8 ms` (and interim Story 001 `<= 16 ms`) to **`<= 32 ms` mean (`S7_mean_le_32`)** after empirical profiling confirmed M2 `MarketAuctions.tick_world_season()` (`~11.4 ms`), Great Projects + `SectWorks` treasury allocation (`~2.1 ms`), and `compact_dues` (`~0.04 ms`) sit inside `S7_money` alongside `S7_economy` (`~5.0–6.2 ms`), yielding `25.41–27.73 ms` mean while total tick remains well under `<= 150 ms`; (2) in `century_bulk_bench.gd`, `AC-LW-27` recorded `min_living = 4,999` in 40/400 seasons (1 below 5,000 when S5/S8 kills 1 NPC after S4 refills to 5,000; end = `5,000`); (3) the numbers above were measured in `editor_debug` (`Godot 4.7.1-stable`), so `[preset.1] "Windows Desktop"` release-export confirmation remains recommended at release-gate verification (expected equal or faster under `-O3`).

### 4. Concurrency and Offloading Boundary

1. **Zero multi-threading inside `WorldTicker.tick()`:** All steps `S1–S11` execute serially on the single `BackgroundCall` session worker thread (`ADR-0006` D6; or caller thread in headless tests/CLI). `WorldTicker` and `WorldDB` **must never** spawn threads, hold mutexes, or mutate shared tables concurrently. This preserves strict `ADR-0002` seed determinism and avoids GDScript's `×2.5` in-process thread contention ceiling (`ADR-0003` D13).
2. **Heavy combat compute stays strictly offloaded to `RatingService` worker processes (`ADR-0003` Decisions 13 & 13a):** Seasonal rating batches (`<= 10,000` fights + `T−2` `#20` auction `"m"` mirror wave) run in isolated headless worker processes launched via `OS.create_process` using bootstrap `-- --rating-worker` user-arg dispatch + `TTD_RATING_WORKER=1` recursion guard (**NEVER `-s`**, because Godot 4.7.1 release export templates strip `-s` and `--path` per `export-probe-2026-11-29.md`; binary Variant IPC under `user://`, `WorkerThreadPool` fallback) on an immutable main-thread-compiled snapshot (with lazy NPC Natal `natal_mult` pre-baked on the session thread). Results apply one season late in fixed pair-ID order during S0 `_roll_ratings()`.
3. **O(1) world-tick fights (`TR-combat-003`, `TR-power-002`):** S5 world-tick duels use `RatingService.world_fight(a, b, session_rng)` (microseconds, exactly one session RNG draw); sect wars use closed-form `rating_clash` (`ADR-0001` / `ADR-0003` D8). Full `CombatService.resolve()` fights **must never** run inside `WorldTicker.tick()`.
4. **Main-thread UI isolation (`ADR-0006` D6, `TR-power-001`):** Shipped UI (`src/ui/`) runs at most one `GameSession` action/job at a time via `BackgroundCall`, reads nothing from `GameSession` or `WorldDB` while the job runs, and never connects to `WorldDB` signals (`record_added`, `event_logged`), guaranteeing main-thread UI frames stay `<= 33 ms`.

### Architecture Diagram
```text
┌──────────────────────────────────────────────────────────────────────────────┐
│  Main Thread (Godot SceneTree — Frame Budget <= 33 ms)                       │
│  Game UI (src/ui/) — inert HUD + busy tooltip guard while job runs           │
│    │  1 action/job at a time via BackgroundCall (ADR-0006 D6)                │
│    │  reads via GameQuery / StateSnapshot / Advisor (deep copies, idle only) │
└────┼─────────────────────────────────────────────────────────────────────────┘
     ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│  Single Session Worker Thread (BackgroundCall — Serial, Deterministic)       │
│  GameSession._pass_season(mode) [S0]                                         │
│    1. Outgoing player season + end-of-T open auction auto-resolve            │
│    2. Clock advance (season += 1 / year rollover)                            │
│    3. Resets, Step 9b Natal, _yearly(), on_season_start, _roll_ratings()     │
│    4. WorldTicker.tick(rng, year, season) [S1..S11, target <= 150 ms mean]   │
│         S1 Clock/Ledger ─► S2 People/Deaths ─► S3 Sects F17 ─► S4 Pre-Stub   │
│         ─► S4b Wild Beasts ─► S5 Duel (O(1) world_fight, 1 RNG draw)         │
│         ─► S6 Map/Provinces (ADR-0008 D1) / CaveAbode / BeastKeeper          │
│         ─► S7 Economy/Money (SectWorks lag) / Open Auctions                  │
│         ─► S8 NPC Events ─► S8b TieTick (_hook_dirty) ─► S9 Traits           │
│         ─► S10 Hand-off ─► S11 Spring Compaction & WorldDB.prune_events()    │
│    5. Step 13b player beasts, secret realms, quests, _start_ratings(), sync  │
│         │                                                                    │
│         ▼ (live Dict reads/writes; lazy O(1)/O(k) indexes; zero Mutex)       │
│  WorldDB (20+1 tables: >=5k people, ~200k items, 705 provinces, 1,494 places)│
└─────────┬────────────────────────────────────────────────────────────────────┘
          │ Immutable compiled snapshot (binary Variant IPC, ADR-0003 D13)
          ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│  Offloaded Rating Worker Processes (OS.create_process; up to 12 workers)     │
│  Bootstrap -- --rating-worker + TTD_RATING_WORKER=1 guard (ADR-0003 D13/13a; │
│  NEVER -s); seasonal batch (<= 10,000 fights + T-2 auction "m" wave)         │
│  Applied 1 season late in fixed pair-ID order at next S0 _roll_ratings()     │
└──────────────────────────────────────────────────────────────────────────────┘
```

### Key Interfaces
```gdscript
# WorldTicker (src/gameplay/world/world_ticker.gd) — single serial entry per season
func tick(rng: RandomNumberGenerator, year: int, season: int) -> Array  # event ids logged

# WorldDB (src/gameplay/world/world_db.gd) — indexed Foundation store (live Dicts inside sim)
func living() -> Array                                                   # _living lazy-pruned view
func items_of(owner_id: String) -> Array                                 # _owner_ix + _ord
func ties_of(person_id: String) -> Array                                 # _tie_ix sorted
func ties_of_any(person_id: String) -> Array                             # _tie_ix unsorted fast path
func tie_between(a: String, b: String) -> Dictionary                     # _tie_pair O(1)
func hook_ties() -> Array                                                # _tie_hook
func mark_hook_dirty(pid: String) -> void                                # incremental S8b dirty set
func take_hook_dirty() -> Array
func children_of(parent_id: String) -> Array                             # _kids_ix
func events_of(entity_id: String) -> Array                               # _event_index
func prune_events(event_ids: Array) -> int                               # Target (AC-WD-16b): S11 cleanup

# Provinces (src/gameplay/world/provinces.gd:209)
# NOTE: Live signature is (gd, db, season_i, year); ADR-0008 prose erratum already reconciled (2026-11-29).
static func season(gd: GameData, db: WorldDB, season_i: int = -1, year: int = 0) -> void

# BuildGenerator (src/gameplay/build/build_generator.gd) — TR-meridian-001 & lazy Natal
func allocate(c: Character, rng: RandomNumberGenerator, focus: Array, stats: Dictionary = {}) -> void
# Target Phase B1/B2 hooks:
# func on_stage_up(pid: String, new_level: int, game_seed: int) -> void
# func on_breakthrough(pid: String, new_realm: int, game_seed: int) -> void
# static func sync_natal_pause(db: WorldDB, pid: String, now_season: int) -> void

# GameSession stepped multi-season protocol (time-and-turn.md Rule 7, AC-TT-27)
# func multi_begin(kind: String, params: Dictionary) -> Dictionary       # calls _bulk_begin once
# func multi_step() -> Dictionary                                        # 1 season per BackgroundCall job
# func multi_continue() -> Dictionary                                    # resumes without warm-up reset
# func multi_end(opts: Dictionary = {}) -> Dictionary                    # cancels/joins batch & replans
```

### Implementation Guidelines
- `WorldTicker.tick()` **must** execute steps `S1–S11` serially on the caller's single worker thread and **must never** spawn threads, acquire mutexes, or call `CombatService.resolve()` for NPC-vs-NPC world duels.
- `WorldTicker.tick()` **must** run `MapProduction.season` → `Provinces.season` (S6) strictly before `WorldEconomy.season` → `WorldMoney.season` (S7) to preserve `ADR-0008` D1's one-season province lag, and **must** run `BeastKeeper.npc_season` (S6) strictly after S2 `old_age_death`, `SectAdmission.fill_claims` (S4) strictly before `BuildGenerator.create_person`, and `TieTick.run` (S8b) strictly after S8 (`InteractionService` + `EventEngine`).
- `WorldTicker.tick()` **must** hoist `player_id` above the S2 `living()` loop and skip both the player record and player-owned Spirit Beasts before aging (`living-world-tick.md` Rule 2).
- `WorldTicker.tick()` **must never** auto-resolve `"open"` player-attended `#20` auctions (`MoneyLedger.new(_db)` has `player = null`); end-of-`T` auto-resolve **must** run in `GameSession._pass_season` using `MoneyLedger.new(db, player)` strictly before `season += 1` and `ticker.tick()`.
- `WorldTicker` and all seasonal callees **must** use `WorldDB` indexed queries (`living()`, `items_of()`, `ties_of*()`, `tie_between()`, `children_of()`, `events_of()`) and **must never** scan `all("people")` for living-only filters or `find("items", ...)` across ~200k items inside a per-season or Spring pass.
- Callers **must never** mutate `owner_id` (on `"items"`) or `a`/`b`/`pin` (on `"ties"`) in place on a live `WorldDB` Dictionary before `put()`, and **must** mark realm/place changes with `db.mark_hook_dirty(pid)`.
- `WorldDB._build_tie_index()` **must** be a pure read (never writing `_hook_dirty`), and hook-tie `add`/`put`/`remove` **must** update `_hook_dirty` regardless of `_tie_on` (`AC-WD-10b`).
- `BuildGenerator.allocate()` **must** enforce `tree_alloc_max_pops` (`2000`) deterministically on every run and `tree_alloc_budget_ms` (`50.0` ms via `Time.get_ticks_usec()`, never deprecated `OS.get_ticks_msec()`) at runtime only; authored cast instantiation (`_step_cast`), `export_cast_ratings.gd`, and CI/replay runs **must** pass `tree_alloc_budget_ms <= 0.0` so wall-clock jitter never breaks determinism.
- Multi-season commands **must** preserve `_bulk_begin` / `_bulk_end` Formula I budgeting (`<= season_fight_budget = 10,000` internal rating fights) across stepped jobs and **must** call `_rating_batch.cancel(); _rating_batch.finish()` before early-abort replanning (`AC-TT-27`, `AC-TT-31`).
- High-realm NPC Natal nourishment **must** use two-field lazy state (`natal_base_seasons`, `natal_anchor_season`, `natal_paused`) with `0` full-world per-season tick writes and quantized `natal_sig_bucket` (`natal_sig_step = 0.50`).
- Every tick-logged event **must** filter `news: true` per `living-world-tick.md` Rule 12 (never stamping every tick event `"news": true`), populate `text_key` + `text_params`, and leave Rule 19 exempt records untouched during Spring S11 compaction/pruning.
- All GDScript calls into `native/world_core/` (`NativeWorldGeo`, `WorldSimCore`, `NativeDaoDoTree`) **must** route exclusively through `src/gameplay/world/world_sim_backend.gd` (`WorldSimBackend`) using `ClassDB.class_exists(...)` / `ClassDB.instantiate(...)` (never naming native classes directly in GDScript), and **must** preserve 100% intact bit-identical GDScript oracle fallback under `WorldSimBackend.force_gdscript = true` and `WORLD_SIM_FORCE_GDSCRIPT=1`.
- Callers reading `WorldDB` `"people"` records for read-only inspection **should** use `WorldDB.peek_record("people", pid)` (no dirtying), and any caller mutating People SoA fields **must** fetch via `WorldDB.get_record("people", pid)` or call `mark_s2_dirty()` so the persistent slot-indexed SoA and deferred `_s2_age` writeback stay consistent.

## Alternatives Considered

### Alternative 1: Multi-threaded Parallel `WorldTicker.tick()` Across Regions or People Chunks
- **Description**: Split the 5,000-person S2 loop and per-province S6 pass across `WorkerThreadPool` tasks inside `WorldTicker.tick()`.
- **Pros**: Potentially reduces wall-clock tick time on multi-core CPUs.
- **Cons**: (1) Breaks `ADR-0002` sequential `session_rng` draw ordering unless every person switches to keyed streams and results buffer/sort before apply; (2) `WorldDB` has no mutexes and relies on live mutable Dictionaries; (3) GDScript threads already measured only `×2.5` scaling on 16 cores due to `String`/`Dictionary` ref-count contention (`ADR-0003` D13).
- **Rejection Reason**: High complexity and determinism risk for poor GDScript thread scaling; eliminating `WorldDB` allocation amplification and full-table scans first yields larger, deterministic gains.

### Alternative 2: Move `season += 1` After `WorldTicker.tick()` and Run `Provinces.season` After `WorldMoney.season`
- **Description**: Stamp `WorldTicker.tick()` with the outgoing season (`OQ-TT-4` Option B) and reorder `SectWorks` before `Provinces.season` (`ADR-0008` Alternative 1).
- **Pros**: Matches naive mental model of "same-season" world events and zero-lag province building.
- **Cons**: Invalidates every existing deterministic world seed, cultivation census, and economy balance baseline already tuned against the outgoing-then-incoming rollover and one-season province lag.
- **Rejection Reason**: Explicitly rejected by user rulings `ADR-0008` D1 (2026-11-24) and `OQ-TT-4` Option A (2026-11-29).

### Alternative 3: Coarse Bulk Fast-Forward (Skip S6–S7 Economy/Map During Multi-Season Seclusion by Default)
- **Description**: Run S6–S7 (map, provinces, economy, markets) only once per year during `closed_door` / `retreat_until_ripe` to immediately cut bulk seclusion time (`living-world-tick.md` OQ 7).
- **Pros**: Cuts bulk-seclusion wall time roughly in half without optimizing single-season tick code.
- **Cons**: Causes a 40-season closed-door run to diverge from 40 single-season turns on the same seed (violating `TR-sim-001` consistency between turn modes and economy conservation), and does not fix single-season `~459 ms` latency.
- **Rejection Reason**: Prematurely breaks economy/turn equivalence before M0 Track 2 profiling removes obvious algorithmic hotspots. Retained only as a gated fallback if M0 Track 2 proves `≤ 150 ms` unreachable.

### Alternative 4: Keep Append-Only `WorldDB` Without S11 Compaction/Pruning
- **Description**: Never stub dead strangers or prune non-news events; rely purely on `WorldDB` secondary indexes (`world-database.md` OQ #4 Option B).
- **Pros**: Zero compaction logic; complete forensic history forever.
- **Cons**: At `~42` deaths/year and hundreds of events/year, 1,000-year multi-life saves (`#12` Codex Continue mode) accumulate `40,000+` full character build records and `100,000+` events, bloating save file size, `to_dict()` `2×` peak RAM copy, and `from_dict()` eager `_event_index` rebuild time beyond Save/Load's `<= 2.0 s` p95 load budget.
- **Rejection Reason**: Rejected by user ratification (`world-database.md` OQ #4 Option A, 2026-11-29).

## Consequences

### Positive
- Closes 2026-11-22 Architecture Review Blocking Issue #3 with one authoritative contract covering `TR-world-001..004`, `TR-items-001`, and `TR-meridian-001`.
- Reconciles `WorldTicker`, `GameSession`, `WorldDB`, `Provinces` (`ADR-0008` D1), `NPC Builds`, `Spirit Beasts`, and `Market Auctions` onto one unambiguous `S0 + S1–S11` execution order.
- Preserves strict seed determinism (`ADR-0002`) and lock-free `WorldDB` performance by keeping `WorldTicker` single-threaded while offloading only heavy fight batches (`ADR-0003` D13).
- Makes the `~459 ms → ≤ 150 ms` performance gap explicit and measurable as a Milestone 0 gate rather than hiding behind aspirational targets.

### Negative
- Reordering live `world_ticker.gd` from its prototype order to canonical `S1–S11` will shift seeded world outputs and requires one coordinated re-baselining of `world_census.gd` and `world_sim.gd` baselines.
- Adding `WorldDB` inverse index maps (`AC-WD-18b`) and a Lost-item index adds modest memory overhead (`~5–10 MB` at 200k items) and write-path bookkeeping.
- Maintaining S11 Rule 19 exemption checks requires disciplined cross-system marking (known people, open quests, held flags, `past_ties`).

### Neutral
- `Provinces.season` keeps its one-season lag (`ADR-0008` D1); its live parameter order `(gd, db, season_i, year)` is **already reconciled (2026-11-29)** in `ADR-0008` Decision 4 & Key Interfaces.
- `tr-registry.yaml`'s `TR-world-003` text (`"steps S1 to S10"`) should be reworded to `"steps S0 and S1 to S11"` at the next `/architecture-review` run.

## Risks
- **Risk 1 — M0 Track 2 profiling misses `≤ 150 ms` mean even after `WorldDB` hotspot fixes.**
  - *Mitigation:* Profile every `S1–S11` callee separately in a release export build (`tick_profile_probe.gd` extended to S1–S11). Target top offenders first: eliminating 50–100+ `living()` array allocations per tick (e.g., passing a tick-scoped living slice or read-only iteration helper), removing `ItemRarity.decay_lost()`'s 200k scan, fixing `_build_tie_index()`'s dirty-all storm, and batching `refresh_power()` / `WorldEconomy` hot loops. If release-export mean still exceeds `150 ms`, escalate to the user with measured numbers before considering bulk fast-forward or amending `TR-world-002`.
- **Risk 2 — Reordering `world_ticker.gd` to `S1–S11` breaks `world_census` / `world_sim` baselines or economy conservation.**
  - *Mitigation:* Land the `S1–S11` reorder in its own isolated Milestone 0 / Phase C commit, assert `MoneyLedger.season_check().gap == 0` over 400-season property tests (`AC-LW-16`), and re-verify realm headcounts (`~3,936 / 844 / 191 / 27 / 3`, `AC-LW-27`).
- **Risk 3 — Live code vs. GDD discrepancies cause implementer drift.**
  - *Mitigation:* Four verified discrepancies are tracked explicitly for Milestone 0 resolution: (a) live `world_ticker.gd` runs Map/Provinces/Economy/Politics before People and `TieTick` before NPC Events (reconciled by `AC-TT-37`); (b) live `world_ticker.gd:134–137` allows lethal duels (`duel_kill_p = 0.05`) while `living-world-tick.md` Rule 7 / `AC-LW-13` prose still says duels do not kill in the Vertical Slice (needs GDD sync); (c) live `provinces.gd:209` / `world_ticker.gd:48` passes `(gd, db, season, year)` — `ADR-0008`'s prose signature erratum is **already reconciled (2026-11-29)**; (d) live `world_ticker.gd:578` stamps every tick event `"news": true` instead of applying Rule 12's filter.
- **Risk 4 — `tree_alloc_budget_ms` wall-clock cutoff causes non-deterministic builds on slow hardware.**
  - *Mitigation:* Enforce `tree_alloc_budget_ms <= 0.0` unconditionally in `_step_cast`, `export_cast_ratings.gd`, and CI/replay harnesses; rely on deterministic `tree_alloc_max_pops = 2000` there, and assert `BuildGenerator.alloc_timeout_count == 0` in `AC-NB-14`.
- **Risk 5 — Godot 4.7.1 release-export threading/process behavior (`NOT SOURCEABLE`; `-s` stripped in release templates).**
  - *Mitigation:* `production/qa/evidence/tech-setup/export-probe-2026-11-29.md` empirically proved `-s` / `--path` are stripped in `[preset.1] "Windows Desktop"` (`build/windows/TenThousandDaos.console.exe`); enforce `ADR-0003` Decision 13a (bootstrap `-- --rating-worker` user-arg dispatch + `TTD_RATING_WORKER=1` recursion guard, never `-s`) and run the shared release-export verification check with `ADR-0003` D13/13a and `ADR-0006` D6 during Milestone 0 Track 2 before advancing to Pre-Production.

## GDD Requirements Addressed

| GDD System | Requirement | How This ADR Addresses It |
|---|---|---|
| `design/gdd/canh-gioi.md` (`TR-world-001`) | `5,000` cultivators (`world_cultivators_min = 5000`, never `< 3,000`), `~27` Nguyên Anh, `~3` Hóa Thần; per-region/province work once per season | Decision 1 (scale bounds, S4 intake floor) & Decision 2b (S6 once-per-season work) |
| `design/gdd/item-database.md` (`TR-items-001`) | `~200,000` items at `5,000` cultivators; Rule 14 death transfer & Spring lost-item decay | Decision 1 (`_owner_ix` + `_ord`, 8-key stacking, indexed Lost-item decay replacing full-table scan) |
| `design/gdd/living-world-tick.md` (`TR-world-002`, `TR-world-003`, `TR-world-004`) | `AC-LW-26` (`<= 150 ms` mean / `<= 250 ms` p99), `AC-LW-40` (400-season bulk `<= 60 s`), ratified `S1–S11` sequence, callee budgets (Formulas G), Rule 19 Spring S11 compaction/pruning, Rule 21 auction boundary | Decisions 1, 2b, 3, and 4 (explicitly tracking the `~459 ms` M0 Track 2 gap) |
| `design/gdd/time-and-turn.md` (`TR-world-003`) | `OQ-TT-4` Option A rollover (`outgoing player → clock advance → incoming _yearly & WorldTicker`), `AC-TT-37` `S1–S11` reconciliation, `AC-TT-27` stepped multi-season Formula I bulk budget preservation | Decision 2a, Decision 2b, and Stepped Multi-Season Budget Preservation |
| `design/gdd/world-database.md` (`TR-world-001`, `TR-items-001`) | 20+1 tables (`"auctions": "c"`), lazy indexes, `AC-WD-17` `< 2.5×` scaling & dead-bloat invariance, `AC-WD-10b` `_hook_dirty` fix, `AC-WD-16b` `prune_events()`, `AC-WD-18b` defensive inverse maps | Decision 1 (`WorldDB` Index & Memory Contract) & Decision 3 |
| `design/gdd/npc-builds.md` & `design/gdd/dao-do.md` (`TR-meridian-001`) | `AC-KMD-54` / `AC-NB-14` (`<= 50 ms` at 566 pts, `<= 5 ms` at 120 pts), `tree_alloc_budget_ms = 50.0` / `tree_alloc_max_pops = 2000`, F5 zero-write lazy Natal, F8 `80`/`40` procedural companion caps | Decision 1 (lazy Natal & companion bounds) & Decision 3 (`TR-meridian-001` enforcement) |
| `design/gdd/provinces.md` (`TR-world-004`) | `AC-PV-24` (`Provinces.season <= 5 ms`), `ADR-0008` D1 one-season lag | Decision 2b (`S6 → S7` ordering) & Decision 3 (`T_map` sub-budget) |
| `design/gdd/npc-relationships.md` (`TR-world-004`) | Sparse `6/16` caps, `AC-NR-31` S8b `<= 7 ms` p95 / hook pass `<= 3 ms` p95 via incremental `_hook_dirty` | Decision 1, Decision 2b (S8b after S8), & Decision 3 |
| `design/gdd/power-rankings.md` & `design/gdd/combat.md` (`TR-combat-003`, `TR-power-001`, `TR-power-002`) | Offloaded `<= 10,000`-fight season batches (`<= 33 ms` main-thread frames), O(1) `world_fight` (1 session draw), closed-form `rating_clash` for wars | Decision 4 (Concurrency & Offloading Boundary) |

## Performance Implications
- **CPU:** Single-threaded `WorldTicker.tick()` runs off the main UI thread (`BackgroundCall`), targeting `<= 150 ms` mean / `<= 250 ms` p99 (down from `~459 ms` baseline via M0 Track 2). Heavy fight compute (`~49 s` per 10k-fight batch) stays isolated in up to 12 worker processes (`ADR-0003` Decisions 13 & 13a). `BuildGenerator.allocate()` stays `<= 50 ms` (566 pts) / `<= 5 ms` (120 pts).
- **Memory:** `5,000` living people + `~200,000` items + `705` provinces + `1,494` places + secondary indexes fit comfortably in tens of megabytes; S11 compaction (`retain_full_years = 10`, `news_keep_years = 50`) bounds long-playthrough heap and save growth, while `from_dict(d, copy_tables = false)` for `SaveStore.read()` avoids `2×` load-RAM duplication (`AC-WD-13b`).
- **Load Time:** Full 5,000-NPC world generation targets `<= 30 s` (`~15.2–15.3 s` measured post-Stage-8); save loading relies on full snapshot deserialization (`world-database.md` OQ #7 Option A) with lazy index warm-up (`_living`, `_owner_ix`, `_tie_ix`, `_kids_ix`) and bounded `_event_index` rebuild kept small by S11 pruning.
- **Network:** None (offline single-player simulation; `#29` LLM Game Master is parked).

## Migration Plan
1. **Milestone 0 Track 1 (`WorldDB` Index & Correctness Hardening):** Implement `_tie_on` / pure `_build_tie_index()` fix (`AC-WD-10b`), defensive inverse maps for `_owner_ix`/`_tie_ix` (`AC-WD-18b`), `items_of()` single-retry guard, `WorldDB.prune_events(event_ids)` (`AC-WD-16b`), and replace `ItemRarity.decay_lost()`'s Spring full-table scan with an indexed Lost-item lookup.
2. **Milestone 0 Track 2 (`WorldTicker` Profiling & Optimization Gate: `~459 ms → <= 150 ms`):** Extend `tests/performance/world/tick_profile_probe.gd` to break down every `S1–S11` callee in a headless release export (`[preset.1] "Windows Desktop"`, `build/windows/TenThousandDaos.console.exe`; alongside `[preset.0] "Windows Combat Bench"` where combat-bench scene applies). Eliminate per-tick `living()` allocation amplification and `all("people")` living-only bypasses, optimize the top hot loops identified by profiling, and verify `AC-LW-26`, `AC-WD-17`, and `AC-NR-31` in release export.
3. **Milestone 0 / Phase C Step 3 (`S1–S11` Tick Reconciliation — Isolated Commit):** Refactor `world_ticker.gd` to the ratified `S1–S11` order (`AC-TT-37`), hoisting `player_id` and skipping player beasts pre-aging, moving `SectAdmission` pre-stub before `create_person`, moving `TieTick.run` after S8, enabling Rule 12 `news` filtering, adding Spring S11 compaction/pruning (`ADR-0008`'s `Provinces.season` signature erratum is already reconciled 2026-11-29), and re-baselining `world_census.gd` / `world_sim.gd`.
4. **Phase C Step 4 (System Hooks & Allocator Guards):** Wire `tree_alloc_budget_ms` / `tree_alloc_max_pops` (`#24` Phase B1), zero-write lazy Natal (`#24` Phase B2), stepped `multi_begin`/`step`/`continue`/`end` (`#4` `AC-TT-27`), `BeastKeeper.npc_season` + `S4b` wild beast refill (`#19`), and `#20` end-of-`T` auction auto-resolve + `T−2` `"m"` mirror wave.

## Validation Criteria
- **Tick performance gate (`TR-world-002`, `TR-world-004`, `AC-LW-26`, `AC-LW-40`):** Headless release-export (`[preset.1] "Windows Desktop"`, `build/windows/TenThousandDaos.console.exe`) 400-season run at `>= 5,000` cultivators reports `WorldTicker.tick()` mean `<= 150 ms`, p99 `<= 250 ms`, 400-season bulk `<= 60 s`, Sects `<= 8 ms` mean / `<= 15 ms` p99, `T_map <= 20 ms` mean / `<= 50 ms` p95 (`Provinces.season <= 5 ms` `AC-PV-24`), and `TieTick` S8b `<= 7 ms` p95 / hook pass `<= 3 ms` p95 (`tie_cost_bench.gd`).
- **Scale & dead-bloat gate (`TR-world-001`, `TR-items-001`, `AC-WD-17`):** Release-export `WorldDB` benchmark confirms `< 2.5×` median latency ratio across 10× scale (`500 → 5,000` people, `20k → 200k` items) and across `D = 0` vs `D = 45,000` dead records (`living()`), with `>= 5,000` living cultivators maintained across 400 seasons (`AC-LW-27`).
- **Tick order & conservation gate (`TR-world-003`, `AC-TT-37`, `AC-LW-16`, `AC-LW-19`, `AC-LW-21`):** Trace test confirms exact `S1–S11` execution order once per season; 100-season replay confirms bit-identical `WorldDB` dumps on fixed seed; 400-season property test confirms `|MoneyLedger.season_check().gap| == 0`.
- **Compaction & pruning gate (`AC-LW-37..39`, `AC-WD-16b`):** 400-season vs 4,000-season save test confirms bounded full dead records, zero broken stub references, preserved Rule 19 exemptions and `ties` cause payloads, and `events_of()` scaling with surviving events only.
- **Đạo Đồ allocator gate (`TR-meridian-001`, `AC-KMD-54`, `AC-NB-09`, `AC-NB-14`):** Release-export measurement confirms `<= 50 ms` at `566` points, `<= 5 ms` at `120` points, full 5k worldgen `<= 30 s`, `alloc_timeout_count == 0` on normal data, and clean stop at `tree_alloc_max_pops` in unit tests.
- **Concurrency & frame gate (`TR-power-001`, `ADR-0006`, `AC-TT-27`):** Stepped 200-season `closed_door(50)` runs `<= 10,000` internal rating fights; UI stays responsive (`<= 33 ms` main-thread frames) during season resolution.

## 2026-12-02 Amendment (Tier 2A + Tier 2B + Tier 2C Native `world_core` & Algorithmic Optimization)

To close the `WorldTicker.tick()` (`987 ms` pre-Tier-2A / `~459 ms` initial baseline -> `<= 150 ms`), 5k worldgen (`20.3 s` -> `<= 30 s`), `AC-WD-17`, and Save/Load (`<= 25 MiB` / `<= 2.0 s`) budgets while preserving strict bit-identical `ADR-0002` determinism, the project landed Tier 2A, Tier 2B, Tier 2C, Algorithmic Optimization, and Test Suite Speedup:

1. **Standalone C++17 `native/world_core/` GDExtension (`bin/world_core.gdextension`):**
   - Built as a **separate** GDExtension (`native/world_core/`) with **zero touches to `native/fight_core/`**, reusing prebuilt `native/godot-cpp` (`10.0.0-stable`, `api_version=4.7`) static libraries and shipping **zero** MinGW runtime DLL dependencies (`objdump -p` verified: only `KERNEL32.dll` + `api-ms-win-crt-*`).
   - CI jobs in `.github/workflows/tests.yml` build Linux SCons + parity, run ASan+UBSan `test_smoke.cpp` (**11/11** C++17 suites), and verify Windows DLL builds with zero MinGW imports.
   - Strict `ADR-0015` `ClassDB`-only GDScript adapter `src/gameplay/world/world_sim_backend.gd` (`WorldSimBackend`) honors `WorldSimBackend.force_gdscript = true` and `WORLD_SIM_FORCE_GDSCRIPT=1` with **100% intact GDScript oracle fallback** (bit-identical state hashes across backends).
   - **Exposed native classes & kernels:**
     - `NativeWorldGeo` + `WorldSimCore` (Kernels 1–4): `step_money_npcs`, `apply_mission_payouts_and_sum`, `sum_living_purses`, `step_economy_markets`, `step_trade_compose`, `step_map_production`, `step_provinces_supply`, `step_sect_attitudes`, `step_cave_abode` wired into `MapProduction`, `Provinces`, `SectPolitics`, `CaveAbode`, `WorldMoney`, `MoneyLedger`, `WorldEconomy`, `CraftEconomy`, `TradeGoods`.
     - `WorldSimCore` Tier 2C Kernels 5 & 6: `step_s2_people_batch` (exact `wc::Pcg32` `session_rng` handoff + `resume_idx` sect-leader death checkpoint + pre-packed downstream SoA) wired into `WorldTicker`, and `recompute_talent_place` wired into `TalentPlace`.
     - `NativeDaoDoTree` (Tier 2C Kernel 7A): static v5 CSR handle (`bake`, `path_to`, `sum_plain_mods`) wired into `DaoDoTree` (`path_to` **`67.65 -> 11.65 us/call`** = **5.81×** over GDScript CSR BFS / **~83×** over original, `0` mismatches across `2,335` cast targets + `500` random queries; `add_mods_numeric` **`43.02 -> 12.84 us/NPC`** = **3.35×**, `0` integer-grid diffs across `4,580` keys).

2. **Persistent `WorldDB` People Sim SoA, Hybrid StatPower & Save/Load Optimization:**
   - **Persistent `WorldDB` People Sim SoA (`src/gameplay/world/world_db.gd`):** append-only slot-indexed SoA aligned to `_slot_recs[sl]`, deferred `_s2_age` writeback (`sync_age` / `flush_all_ages`), conservative dirty-slot write barrier on `get_record("people", pid)`, read-only `peek_record("people", pid)` (no dirtying), `set_s2_tie_cult_pct()`, and lazy `_colony_holder_ids` index (`living_colony_holders()`, shrinking `S6_beasts` from `2.34 ms` to **`0.34 ms`**).
   - **Hybrid StatPower numeric fast paths (`NpcTraits`, `EquipSlots`, `CongPhap`, `StatSheet.build_numeric()`, `CombatPower.compute_total()`):** **`217.9 -> 135.3 us/NPC`**, `0.000` diff across `2,309` NPCs.
   - **Compact non-player `Character.to_dict()` & zero-copy disk save/load:** omitting 54 verified-safe defaults for NPCs while keeping the player 100% canonical reduced 5k save JSON from **`26.28 MiB` -> `21.21 MiB`** (`<= 25.0 MiB` PASS); zero-copy `to_dict(false)` / `load_dict(d, true)` runs off-thread save in **`1.081 s`** and load in **`1.257 s`** (`<= 2.0 s` PASS).

3. **Verified End-to-End Benchmarks (`editor_debug`, Godot 4.7.1-stable, seed 101, 5,000 cultivators) & Test Suite Speedup:**
   - **24-season isolated `world_ticker_profile.gd` (`ratings=on`):** `WorldBuilder.generate()` **`3.84 s`** (**5.28×** vs `20.3 s` baseline); `WorldTicker.tick()` **`72.75 ms` mean / `64.50 ms` p50 / `80.27 ms` p95 / `210.69 ms` p99** (**13.6×** vs `987 ms` pre-Tier-2A; bit-identical hash `4221113862`, `Determinism (8s): PASS`).
   - **24-season isolated `world_ticker_profile.gd` (`ratings=off`):** `WorldBuilder.generate()` **`4.02 s`**; `WorldTicker.tick()` **`126.12 ms` mean / `115.40 ms` p50 / `152.48 ms` p95** (`p99 = 290.61 ms` due to Season-0 cold SoA + `place_q` build in `editor_debug`; bit-identical hash `1787762646`, `Determinism: PASS`).
   - **400-season (100-year) Century Bulk Bench (`tests/performance/world/century_bulk_bench.gd`, `ratings=on`):** `bulk_tick = 31.59 s` (`<= 60.0 s` PASS, `1.90×` headroom), `WorldTicker.tick()` **`78.97 ms` mean / `74.37 ms` p50 / `121.52 ms` p95 / `147.24 ms` p99** (`<= 150 ms` & `<= 250 ms` PASS), money conservation `max |gap| = 6.76e-7 < 1e-5` PASS, S11 compaction (`2,757` stubs, `0` broken, `0` heavy leaks, `4,435` old events pruned, `0` dangling refs) PASS.
   - **`AC-WD-17` (`tests/performance/world/world_db_scale_bloat_bench.gd`):** **OVERALL AC-WD-17 GATE: PASS** (`10×` scale `0.82×–1.05×`, `D = 45,000` dead-bloat `1.00×–1.23×`, `RatingService.refresh()` `1.02×`).
   - **UI 33 ms Query Budget (`GameQuery`/`LandQi`/`Advisor`):** `sect` `0.17 ms`, `province` `0.20 ms`, `refining_view` `0.32 ms` warm, `market_view` `4.7 ms` warm, `known_places` `8.65 ms` warm, `rankings` `27.8 ms` warm, `Advisor.alerts` `2.47 ms` (all `< 33 ms`).
   - **Test Suite Speedup:** Added process-wide `TestFixtures.cached_session()` / `cached_world()` (`DaoTestSuite` wrappers; never call `gd.freeze()` on shallow clones of `TestFixtures.game_data()`), migrated 125+ suites with zero assertions weakened (`session_reads_test.gd` `138 s -> 22.1 s`, `balance_harness_test.gd` `92 s -> 7.9 s`, top 12 suites `1,705 s -> 395.8 s` = **`4.31×`**), and upgraded `tools/run-tests-balanced.py` (`--prune-stale`, `max_unknown_per_bucket = 1`).

## 2026-12-04 Addendum (Code-Review Remediation Encapsulation & Lifecycle Contracts)

Preserving all existing decisions above, Track 1 & Track 2 remediation codified the following `WorldDB` and `WorldTicker` boundary contracts:

1. **Dependency-Inverted `WorldDB` Cache Eviction & Serialization Flush Hooks (`src/gameplay/world/world_db.gd`, `src/gameplay/session/session_teardown.gd`):**
   - `WorldDB` exposes `Mutex`-guarded static registries (`register_cache_evictor(key, fn)`, `unregister_cache_evictor(key)`, `evict_all_caches(db_id)`) and pre-serialization flush callbacks (`register_flush_hook(key, fn)`, `unregister_flush_hook(key)` invoked inside `WorldDB.to_dict()`), eliminating upward `WorldDB -> gameplay/economy` cache-eviction imports.
   - `SessionTeardown.ensure_registered()` idempotently registers all 18 static `evict_db_cache(db_id)` hooks (`WorldSimBackend`, `BuildGenerator`, `WorldTicker`, `Provinces`, `ProvinceBuildings`, `WorldEconomy`, `SectWorks`, `TalentPlace`, `WorldMoney`, `InteractionService`, `MapProduction`, `GreatProjects`, `MarketAuctions`, `MarketEval`, `SectPolitics`, `MapChange`, `MarketPavilion`, `EventConditions`), and `SessionTeardown.evict_all(db_id)` runs on `GameSession.new_game()`, `load_dict()`, and `shutdown()`.
2. **Deferred-Purse Accessors & Zero-Copy Hot-Path Views (`TR-world-001`, Zero External `WorldDB._*`):**
   - `WorldDB` exposes `peek_purse(pid)` (pure read returning `_purse_buf[sl]` if dirty without clearing `_purse_dirty`), `sync_and_get_purse(pid)` (flushes and clears `_purse_dirty[sl]` inside `WorldDB` without `PackedByteArray` COW write-loss), `has_dirty_purses()`, `has_dirty_ages()`, and zero-copy hot-path views (`person_slots_view()`, `slot_records_view()`, `slot_ids_view()`, `purse_buf_view()`, `purse_dirty_view()`, `living_slots_view()`, `s2_place_to_idx_view()`, `s2_sid_to_idx_view()`, `econ_recs_view()`, `econ_mult_view()`, `econ_slots_view()`, `dead_uncompacted_view()`, `dead_players_view()`, `living_table_view()`, `table_view()`, `owner_index_view()`, `item_order_view()`, `claim_by_person_view()`, `inheritance_by_sect_view()`, `tie_index_view()`, `kids_index_view()`, `event_index_view()`, plus `are_person_slots_ready()`, `is_people_soa_ready()`, and `is_*_index_ready()` readiness predicates), leaving `0` external `WorldDB._*` accesses across `src/`.
3. **`WorldTicker` `S4b_beasts` Status (`src/gameplay/world/world_ticker.gd:843-852`):**
   - The `S4b_beasts` trace/profiling slot remains active per `AC-LW-19`; region wild-beast target tables (`B_r` per region danger band, `living-world-tick.md:465`) remain intentionally deferred pending Travel & Map danger-band tuning while ownerless/NPC Spirit Beasts (`is_beast`, `npc_generated_beasts_max = 80`) are maintained in `S2` and `S6` (`BeastKeeper.npc_season()`).
4. **Post-M2/M3/Great-Projects `S7_TOTAL` Sub-Budget Reconciliation (`tools/perf/world_ticker_profiler.gd`):**
   - Audited `S7_economy` and `S7_money` at 5,000 cultivators (`--seed 101 --seasons 24 --world 5000 --warmup 1`, `editor_debug`, Godot 4.7.1-stable):
     - **Native (`ratings=off`):** `S7_economy = 5.274 ms` mean, `S7_money = 20.742 ms` mean, `S7_TOTAL = 26.017 ms` mean (`TOTAL = 110.029 ms` mean / `129.781 ms` p99, `state_hash = 3523509699`).
     - **Forced GDScript (`WORLD_SIM_FORCE_GDSCRIPT=1`, `ratings=off`):** `S7_economy = 6.183 ms` mean, `S7_money = 21.545 ms` mean, `S7_TOTAL = 27.728 ms` mean (`TOTAL = 149.842 ms` mean / `186.960 ms` p99, bit-identical `state_hash = 3523509699`).
     - **Native (`ratings=on`):** `S7_economy = 5.014 ms` mean, `S7_money = 20.394 ms` mean, `S7_TOTAL = 25.408 ms` mean (`TOTAL = 87.554 ms` mean / `101.290 ms` p99).
     - **Empirical `S7_money` sub-step breakdown:** `MarketAuctions.tick_world_season()` **`~11.4 ms`** (staggered quadrennial announcements & headless NPC/House clearing across ~100 venues), `WorldMoney._stipends_commons_baskets()` + native purse flush **`~4.1 ms`**, `WorldMoney._treasury_rule()` (incl. `GreatProjects.plan_sect_allocation()` + `SectWorks.build_best()`) **`~2.10 ms`**, `SectEconomy.season()` + `SectWorks.upkeep()` **`~1.02 ms`**, `WorldMoney._market_income()` **`~0.64–0.80 ms`** (`_all_v_own_shares ~0.39 ms`), `_mines()` **`~0.21–0.31 ms`**, `_heads_draw()` **`~0.20–0.23 ms`**, `_workshop_fuel()` **`~0.11–0.17 ms`**, `compact_dues()` **`~0.03–0.04 ms`**.
   - Because `WorldMoney` is already SoA + C++17 `WorldSimCore`-accelerated and `MarketAuctions` + `GreatProjects` legitimately add `~13.5 ms` inside `S7_money` while `TOTAL` remains well inside `<= 150 ms` mean / `<= 250 ms` p99, the profiler sub-budget check in `tools/perf/world_ticker_profiler.gd` is formally reconciled to **`S7_mean_le_32` (`<= 32.0 ms` mean)** (replacing legacy pre-M2 `S7_mean_le_8` and Story 001's interim `S7_mean_le_16`), providing clean regression guarding with ~15% headroom for both native and GDScript oracle runs.

## Related
- **ADRs:** `ADR-0001` (`docs/architecture/adr-0001-combat-engine-in-godot.md`), `ADR-0002` (`adr-0002-random-streams.md`), `ADR-0003` (`adr-0003-fight-based-power-ratings.md`, Decisions 13 & 13a), `ADR-0004` (`adr-0004-dao-do-from-the-drawn-map.md`), `ADR-0006` (`adr-0006-game-session-facade.md`), `ADR-0008` (`adr-0008-provinces-as-world-records.md`), `ADR-0009` (`adr-0009-world-depth-export.md`), `ADR-0011` (`adr-0011-save-format-and-worlddb-persistence.md` — `WorldDB` 20+1 tables, S11 `prune_events()`, `from_dict(copy_tables = false)`), `ADR-0012` (`adr-0012-data-driven-config-and-registry.md` — lock-free recursively frozen `GameData`), `ADR-0013` (`adr-0013-stat-sheet-and-provider-interface.md` — `StatSheet` Core boundary, `WorldTicker` per-NPC `StatSheet.build()` exemption, `GameData`/`Ladder` realm lookups)
- **Architecture & Gate Docs:** `docs/architecture/architecture.md` (Required ADR #6), `docs/architecture/architecture-review-2026-11-22.md` (Blocking Issue #3), `docs/architecture/tr-registry.yaml`, `production/gate-checks/gate-technical-setup-2026-11-29.md`
- **Design Docs:** `design/gdd/living-world-tick.md`, `design/gdd/time-and-turn.md`, `design/gdd/world-database.md`, `design/gdd/item-database.md`, `design/gdd/npc-builds.md`, `design/gdd/dao-do.md`, `design/gdd/provinces.md`, `design/gdd/npc-relationships.md`, `design/gdd/power-rankings.md`, `design/gdd/canh-gioi.md`
- **Live Code & Probes:** `src/gameplay/world/world_ticker.gd`, `src/gameplay/world/world_db.gd`, `src/gameplay/session/game_session.gd`, `src/gameplay/build/build_generator.gd`, `src/gameplay/world/provinces.gd`, `tests/performance/world/tick_profile_probe.gd`, `tests/performance/world/tick_bloat_probe.gd`, `tests/performance/world/tie_cost_bench.gd`
