# Wave 4 & Wave 5 Technical Spec — Final Parity, Perf Ratchets, Packaging & v1-vs-v2 Cutover

- **Blueprint:** [ARCHITECTURE-BLUEPRINT.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/plans/v2-arch/ARCHITECTURE-BLUEPRINT.md) · **Prior Wave:** [wave3-spec.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/plans/v2-arch/wave3-spec.md) · **Oracle:** `../my-game-oracle` (`oracle-ref-v1`, `ec1fde9a9`)
- **Live Entry Baseline (End of Wave 3):** `171/171` `cargo nextest`, `6/6` Playwright E2E (Map, Fight P4a + 17 GLSL shaders + Formation Board, Dao Do 8,066n + 301-Way, first 10 panels), `13/13` multi-season WASM parity, desktop S1+S2 spikes green.
- **Invariants (Unchanged):** 9-lib + 5-leaf DAG ([dag_purity.rs](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/tests/sim-oracle-tests/tests/dag_purity.rs)), `#![forbid(unsafe_code)]`, `WebGLRenderer` + GLSL only, zero mocks, zero in-app `TTDB`/`TKV2`/`ruzstd`/`flate2` decoders (JSON-only legacy import), `<= 800` soft / `<= 1,200` hard LOC per `.rs` (excl. `#[cfg(test)]`), `<= 600` LOC per `.ts/.tsx`.
- **Two-Wave Execution Order:**
  1. **Wave 4 Pre-Barrier (Single-Writer Lock):** `sim-api` remaining DTOs + `ts-rs`, shared `PortGameClient` unification (eliminating 3 duplicate WASM worker spawns), `world_db.rs` & `host.rs` LOC splits (`<= 800`), hot `records_*` typing for `TTD2` decode `<= 100 ms`, `sim-session` module roots, `overlayRegistry` auto-discovery.
  2. **Wave 4 (5 parallel `Helium XHigh` lanes, `slot-0..slot-4`):** `4A` (Perf Ratchets + Y1200 Worldgen + 35-Check Soak + `sim-cli` Balance Tools + Fuzz), `4B` (101 Remaining Actions + 25 God Ops + Legacy Exporter + 471-Suite Manifest), `4C` (Windows Batch 2A), `4D` (Windows Batch 2B + 4 Shared Components), `4E` (Electron Packaging + Real Steam + Web `<= 5 MiB` Bundle + Fonts).
  3. **Wave 5 (3 parallel `Helium XHigh` lanes, `slot-0..slot-2`):** `5A` (Full L6 Playwright Matrix + Visual Polish), `5B` (Live v1-vs-v2 Benchmark & Visual Comparison Harness + Report), `5C` (Packaged Desktop/Steam + Real-GPU RSS + 3-Browser WASM + 5-Mutant Rust Audit).

---

## 1. Wave 4 Pre-Barrier (Single-Writer Lock — Run First)

Run once before Wave 4 fan-out (`ALLOW_LOCK_EDIT=1` solely if `v2/edge/sim-cli/Cargo.toml` wires `sim-session/parallel`; re-run `dag_purity` immediately). No parallel Wave 4 lane may edit `sim-api`, `sim-state`, `sim-data`, `host.rs`, `App.tsx`, or `ShellWindowHosts.tsx`.

### 1.1 `sim-api` Additions & `ts-rs` Regeneration
Add `v2/crates/sim-api/src/{view_lifecycle,view_craft_abode,view_observer_god}.rs` (`<= 450` LOC each; `#[serde(tag = "kind", rename_all = "snake_case")]`, struct/unit variants only, `U64Str` for all 64-bit ints, **zero `serde_json::Value`**). Register every root type in `export_all_bindings()`, regenerate via **`cargo test -p sim-api -p sim-core --lib export_bindings`** (matching `v2_check.py:gate_ts_rs_drift`), re-export in [packages/bridge-types/src/index.ts](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/packages/bridge-types/src/index.ts), and assert `git diff --exit-code -- packages/bridge-types/src/generated/`.

- **Title / New Game / Save Slots / Life End (`view_lifecycle.rs`, `command.rs`):**
  - `Command::NewGame { seed: U64Str, name: String, origin_id: String, root_id: String, observer_start: bool, storyteller_preset: String }`
  - `Command::SaveToSlot { slot_id: String, label: String }` · `Command::LoadFromSlot { slot_id: String }` · `Command::DeleteSaveSlot { slot_id: String }` *(sim emits/consumes `TTD2` base64 bytes; host persists via `tmp -> fsync -> rename + .bak` on desktop or OPFS on web — sim NEVER touches disk)*
  - `Command::EndPlaythrough { retire_peacefully: bool }` · `Command::PossessNpc { person_id: String }` · `Command::EnableSandboxMode` · `Command::FinalizeSandboxDeath`
  - `ViewReq::{TitleState, SaveSlots, SuccessionDetail, TribulationDetail, CodexState, PendingModal}` → typed `Reply::*` DTOs (`PendingModalView` surfaces pending narrative event/choices, mercy prompt, perk offers, or life-over state).
- **Crafting / Refining / Talismans / Abode / Beasts / Auction / Barter (`view_craft_abode.rs`, `command.rs`):**
  - `Command::RefiningOp { op: String, item_id: Option<String>, recipe_id: Option<String>, tier: Option<u32>, material_ids: Vec<String>, extra_key: Option<String> }` (`custom_forge`, `named_forge`, `multi_{begin,step,continue,end}`, `commission_tier_raise`, `temper_affixes`, `elevate_grade`, `reattune_masterwork_art`, `nurture`, `attune_natal`, `learn_blueprint`)
  - `Command::TalismanOp { op: String, pattern_id: Option<String>, item_id: Option<String>, slot_index: Option<u32>, flag: Option<bool> }` (`learn_talisman_pattern`, `cancel_sealing_job`, `set_talisman_guard`, `toggle_utility_talisman`, `set_phu_bao_{blind_auto_arm,safety_latch}`)
  - `Command::AbodeOp { op: String, place_id: Option<String>, work_id: Option<String>, herb_id: Option<String>, plot_index: Option<u32>, seasons: Option<u32> }` (`open_abode`, `raise_abode`, `take_residence`, `abode_sleep`, `build_work`, `fund_building`, `formation_build`, `apply_plant_plan`, `harvest_and_replant`)
  - `Command::BeastColonyOp { op: String, entity_id: String, target_id: Option<String>, value_i32: Option<i32>, value_bool: Option<bool>, material_ids: Vec<String> }` (all 19 beast/colony actions)
  - `Command::AuctionExtraOp { op: String, auction_id: String, lot_id: Option<String>, bid_lt: Option<f64> }` (`auction_proxy_bid`, `auction_jump_bid`, `watch_auction`, `barter_tier1`, `fence_shadow_item`, `buy_shadow_lot`, `sell_phu_bao_collector`)
  - `Command::WorldMiscOp { op: String, target_id: Option<String>, aux_id: Option<String>, flag: Option<bool> }` (loadout presets/belt/guard, sect levers/companion/diagram, travel `blink`/`teleport`, `search`, `scavenge_ruin`, `enter_evergreen_tournament`, `quest_ask_work`, clues/rumors, Great Project commission/access)
  - `ViewReq::{AbodeDetail, AuctionDetail, RefiningDetail, TalismanDetail, BeastsDetail, BarterDetail, EconomyDetail, PlaceDetail { place_id: String }}` → typed `Reply::*` DTOs.
- **Directory / World Legends / Observer / God Mode (`view_observer_god.rs`, `command.rs`):**
  - `Command::GodModeOp { op: String, target_id: Option<String>, secondary_id: Option<String>, amount: Option<f64>, text: Option<String>, flag: Option<bool> }` (all 25 `god_mode_op`) · `Command::RunStorySeed { seed_id: String, target_id: Option<String> }` (10 seeds) · `Command::RollbackDivineCheckpoint` · `Command::ReplaySpectatorFight { replay_id: String }`
  - `ViewReq::{CharacterFinder { query, realm_filter, sect_filter, alive_only, offset, limit }, WorldLegends, ObserverDashboard, GodModeState}` → typed `Reply::*` DTOs.

### 1.2 Shared `PortGameClient` Unification & `overlayRegistry` (`apps/web/src/`)
Currently **4 separate `createGameClient()` sites** spawn redundant WASM Workers ([use_world_session.ts:97](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/hud/use_world_session.ts#L97), [window_runtime.ts:190](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/src/ui/components/window_runtime.ts#L190), `dao_data_client.ts:240`, `game_data_loader.ts:75`). Fix once in Pre-Barrier:
1. **`use_world_session.ts`:** own the **single** `PortGameClient` (Desktop `MessagePort` or Web single WASM Worker); load core `assets/data/*.json` once on Web boot (Desktop `napi-sim` loads from disk); expose `{ client, revision, bumpRevision, postCommand, openOverlay, closeOverlay }` via React `SimSessionContext` and bind into `window_runtime.ts` (`bindSharedSession`).
2. **`window_runtime.ts`, `dao_data_client.ts`, `game_data_loader.ts`:** delete all local `createGameClient()` calls; route every `ViewReq` and `Command` through the shared client so HUD balance, Map, Dao Do, Fight, all 23 routed windows, and all 8 overlays stay instantaneously synchronized on ONE `SimHost` (`activeWorkers <= 1`).
3. **`ShellWindowHosts.tsx`, `full_screen_host.ts`, `ui/shell/overlay_registry.ts`:**
   - Add `import.meta.glob("../overlays/*.tsx")` auto-discovery for overlays (`game_menu`, `title_new_game`, `event_modal`, `material_picker`, `god_mode`, `observer_journal`, `perk_picker`, `places_panel`, `map_context`) hooked into `EscRouter` (`modal_open` / `z7_open`).
   - Allow `surface: "full_screen"` route `"fight"` to mount cleanly inside `FullScreenHost` alongside the 7 Godot `FULL_SCREEN_KINDS` (`abode`, `dao_do`, `tribulation`, `succession`, `refining`, `talismans`, `auction`) without breaking the 7-kind contract unit test.
   - Respect `ui_windows_config` (`compact_width: 1500`, `panel_share: 0.33`, 12 `width_override_kinds`, `history_max: 20`, `outliner_pins_max: 12`, `refusal_seconds: 2.0`).

### 1.3 `sim-state` LOC Split, `TTD2` Fast-Path Typing & `sim-session` Module Roots
- **Split [world_db.rs](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-state/src/world_db.rs) (`1,065L` → `<= 600L` each):** `world_db/mod.rs` (struct, tables, setters, serde) + `world_db/indices.rs` (`SlotOrderCache`, `BuiltIndices`, `rebuild_indices`, `audit`).
- **Trim [host.rs](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/host.rs) (`939L` → `<= 700L`):** move command/lifecycle handlers into `host_dispatch.rs` & `lifecycle.rs`; pre-declare `pub mod worldgen; pub mod god_mode; pub mod lifecycle; pub mod soak_runner;` in `sim-session/src/lib.rs` with typed seam stub `worldgen::generate_world(gd, seed, opts) -> SimResult<(SessionState, WorldDb)>` so `4A` and `4B` compile in parallel with zero conflict.
- **`TTD2` Decode `206 ms → <= 100 ms` & Headless RSS `<= 300 MiB`:**
  1. In `sim-data/src/records_{entities,world}.rs`, replace the hottest untyped `Option<Value>` / `OrdMap<String, Value>` fields on `PersonRecord` (`root`, `linh_can`, `thien_phu`, `bt_fate`, `bond`, `attitude`, `abode_slot`, `visited`), `ItemRecord` (`bonuses`, `affixes`, `stats`), and `EventRecord` with compact typed Rust structs/enums (`#[serde(default)]`) so positional `rmp-serde` avoids tens of thousands of `serde_json::Map` heap allocations while preserving `0` unconsumed save paths via tail `extras`.
  2. In [save_world.rs:156](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session/src/save_world.rs#L156), remove the duplicate full-table `compute_indices()` pass inside `decode_world_ttd2` (`rebuild_indices()` already constructs `BuiltIndices` cleanly from deserialized tables; keep `WorldDb::audit()` in `#[cfg(test)]` & explicit CLI `--audit`, and ALWAYS keep the O(1) Formula H `|ledger_gap()| < 1e-5` guard on every load).

---

## 2. Wave 4 Disjoint Parallel Lanes (`slot-0..slot-4`, 5× `Helium XHigh`)

| Lane | Slot | Exclusive Writable Paths |
|---|---|---|
| **4A** | `slot-0` | `v2/crates/sim-world/src/**`, `v2/crates/sim-story/src/**`, `v2/crates/sim-session/src/{worldgen,soak_runner}.rs`, `v2/crates/sim-session/tests/{soak_35_checks,perf_ratchet,adversarial_fuzz}.rs`, `v2/edge/sim-cli/src/**` |
| **4B** | `slot-1` | `v2/crates/sim-session/src/{actions/**,views/**,god_mode.rs,lifecycle.rs}`, `v2/crates/sim-session/tests/{action_vectors_oracle,god_mode_rollback,lifecycle_saves}.rs`, `v2/tools/export_godot_save_to_json.gd`, `v2/parity/{coverage_summary,query_map_v2}.json` *(requires `ALLOW_LOCK_EDIT=1` at Lane 4B merge)* |
| **4C** | `slot-2` | `v2/apps/web/src/ui/windows/{abode,auction,barter,beasts,refining,talismans}/**`, `v2/apps/web/src/ui/overlays/{GameMenuOverlay,TitleNewGameModal,EventDialogueModal,CompanionMaterialPicker}.tsx`, `v2/apps/web/tests/wave4_windows_2a.spec.ts` |
| **4D** | `slot-3` | `v2/apps/web/src/ui/windows/{character_finder,codex,economy,succession,tribulation,world_legends}/**`, `v2/apps/web/src/ui/overlays/{GodModeDrawer,ObserverJournalOverlay,PerkPickerOverlay,PlacesPanelOverlay,MapContextMenu}.tsx`, `v2/apps/web/src/ui/components/{BuildPreflightStrip,FocusComparison,PlaceLandPlate,IllustratedFrame,TextPanel}.tsx`, `v2/apps/web/src/render/fx/non_combat_fx.ts`, `v2/apps/web/tests/wave4_windows_2b.spec.ts` |
| **4E** | `slot-4` | `v2/edge/napi-steam/src/**`, `v2/apps/desktop/{electron-builder.yml,package.json,src/**,scripts/**}`, `v2/apps/web/{package.json,vite.config.ts,src/theme/rosewood.css,public/fonts/**,scripts/check_bundle_budget.mjs}`, `v2/tools/package_fonts.py` |

### Lane 4A — Perf Ratchets, Y1200 Worldgen, 35-Check Soak & `sim-cli` Balance Tools
1. **Delete All 11 Redundant `db.rebuild_indices()` Calls (`~100+ ms/s` Immediate Savings):**
   - Verified redundant call sites now maintained incrementally by `WorldDb` (`SlotOrderCache`):
     `sim-world/src/auctions/clearing_settle.rs:214,336` · `sim-world/src/auctions/mod.rs:270,401,576` · `sim-story/src/agency/travel.rs:181` · `sim-story/src/interaction/service.rs:327` · `sim-world/src/economy/world_money.rs:329` · `sim-world/src/sects/politics.rs:326` · `sim-world/src/ties/tie_tick.rs:220` · `sim-world/src/ties/ties_pin.rs:40,106`.
   - Ensure every mutation preceding each deleted call uses `WorldDb` setters (`upsert_person`, `set_person_{location,sect,alive}`, `set_item_owner`, `upsert_tie`, `remove_tie`) — verified by `WorldDb::audit() == Ok(())` after every season in `step_replay_oracle` & `soak_35_checks`.
2. **Hot-Step Optimizations (Y200 `--release` Budget: Mean `<= 10 ms`, p99 `<= 20 ms`, RSS `<= 300 MiB`):**
   - **`S0_auctions` (`60.9 ms/s` → `<= 2.0 ms/s`):** replace per-lot full `db.people.iter()` / `db.items.iter()` scans in `regional_bidder_pool` & `bidding.rs` with indexed `by_province` / `items_by_owner` lookups and a per-season precomputed `FxHashMap` bidder pool; avoid cloning `Value` lot maps per bid round.
   - **`S8_3_agency` (`12.3 ms/s` → `<= 2.0 ms/s`):** prebuild region adjacency & place lookup slices once per season; eliminate `PersonId::to_string()` heap formatting inside inner tier-cadence loops (operate on `PersonId`/`PlaceId`).
   - **`S8b_ties` (`9.1 ms/s` → `<= 1.5 ms/s`) & `S7a_money` (`8.3 ms/s` → `<= 1.5 ms/s`):** reuse scratch `Vec` buffers across the 7 tie passes, avoid string roundtrips in `ties_by_person`, and hoist sect stipend/upkeep totals once per season in `world_money.rs`.
   - **`perf_ratchet.rs` (`--release`):** assert Y200 40-season mean `<= 10.0 ms`, p99 `<= 20.0 ms`, Y200 `TTD2` encode `<= 100 ms` & decode `<= 100 ms`, headless peak RSS `<= 300 MiB`.
3. **Full Procedural Y1200 Worldgen (`sim-session/src/worldgen.rs` + `sim-world/src/builder/`):**
   - Deterministic for any `seed: u64`: builds fixed continent (705 provinces, 1,494 places, 50 sects, authored special cast + ordinary cultivators to **`>= 5,000` living**, targeting ~27 Nguyên Anh / ~3 Hóa Thần), initial ties/families/markets/abodes, `NpcArcEngine` init, and zero-gap `MoneyLedger` (`audit() == Ok(())`, `|gap| < 1e-5`).
4. **`sim-cli` 35-Check Soak & Legacy Balance-Tool Replacements (`v2/edge/sim-cli/src/`):**
   - **`sim-cli soak`** (`--seeds 16 --seasons 160 --ratings off|compact|full --budget 2400|6000 --out report.json`, plus `--seasons 800` single-seed mode): evaluates & reports all **35 `pass_*` checks** from [soak_envelope.json](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/tests/sim-oracle-tests/fixtures/soak_envelope.json):

| Group (#) | Exact `soak_envelope.json` Checks | Threshold / Enforcement Rule |
|---|---|---|
| **Narrative & Cast (13)** | `pass_all_cast_pacing`, `pass_watched_cast_pacing`, `pass_distinct_kinds_ge_6`, `pass_arc_timeout_lt_10pct`, `pass_memories_ge_6`, `pass_prose_en`, `pass_prose_vi`, `pass_entropy_ge_0_85`, `pass_exact_dup_le_0_015`, `pass_top10_stem_le_0_08`, `pass_macro_floor`, `pass_war_decl_repeat_le_1`, `pass_war_ended_in_top50` | Exact bounds (`>=6` kinds/memories, `<10%` timeout, `>=0.85` entropy, `<=0.015` dup, `<=0.08` top10 stem, `<=1` war-decl repeat) |
| **Dynamic Eras & World (10)** | `pass_all_phase2_gates`, `pass_annual_series_gz_lt_25600`, `pass_dynamic_eras_cadence`, `pass_dynamic_eras_distinct_ge_3`, `pass_dynamic_eras_ge_3`, `pass_dynamic_eras_post_1350_ge_1`, `pass_great_power_shifts_ge_2`, `pass_great_sect_cap_le_9`, `pass_permanent_ruins_ge_2`, `pass_ht_turnover_ge_2` | Exact bounds (`<25,600 B`, `>=3` eras/distinct, `>=1` post-1350, `>=2` GP shifts/ruins/HT turnover, `<=9` Great Sects) |
| **Census & Invariants (6)** | `pass_band`, `pass_per_50y_band_12_28`, `pass_target_band`, `pass_pool_cover_ge_2s`, `pass_zero_relationship_violations`, `pass_zero_violations` | Hard-fail on `pool_cover < 2.0`, `|money_gap| >= 1e-5`, any relationship/ledger violation (`pass_per_50y_band_12_28` informational as in v1 cycle-15) |
| **Save Budgets (6)** | `pass_all_checkpoints_utf8_le_45mib`, `pass_utf8_le_45mib`, `pass_utf8_le_25mib`, `pass_ttdb_stored_le_25mib`, `pass_gzip_le_12mib`, `pass_load_le_2s` | Enforce `<=45 MiB` UTF-8, `<=25 MiB` stored, `<=12 MiB` gzip, plus strict v2 `TTD2 <= 100 ms` (`pass_utf8_le_25mib` informational as in v1 cycle-15) |

   - Solo 800-season `--release` budgets: `ratings=off <= 2.0 s` | `compact <= 5.0 s` | `full @ 6,000 <= 12–15 s` (`2,400` live reported separately). Log & verify 1 fresh OS-random holdout seed against `../my-game-oracle`.
   - **Legacy Balance-Tool Replacements:**
     - `sim-cli soak` replaces `tools/qa/phase4_gate2_soak.gd`, `tools/qa/run_soak_parallel.py`, `tools/balance/world_sim.gd`, `tools/qa/run_sim_cli.py`.
     - `sim-cli rate-cast --data-dir <dir> --out <json> [--check] [--workers N]` replaces `export_cast_ratings.gd` & `export_rankings_calibration.py` (1T==NT bit-identical).
     - `sim-cli fight-batch --input <jsonl> --out <jsonl> [--parallel]` replaces `tools/design/combat_sim/{fight,round_robin,sweep}.py` & C++ `native/sim_cli`.
     - `sim-cli validate-data --data-dir assets/data` (existing, keep 88-JSON & `w_meta` checks green).
   - **`adversarial_fuzz.rs`:** `proptest` 200 multi-season random action/tick chains (`|gap| < 1e-5`, `audit() == Ok(())`) + 10 adversarial `TTD2` payloads (truncated, bad SHA-256, `>64 MiB`, LZ4 zip-bomb `>256 MiB`, depth `>128`, bad tag, corrupt `FrontendBlock` fallback, NaN/Inf) returning `Err(SaveCorrupt)` with zero panics.

### Lane 4B — Remaining 101 Actions, 25 God Ops, Legacy Save Exporter & 100% Parity Mapping
1. **Wire ALL 101 Remaining Actions (`196/196` actions, `234/234` vectors in [action_vectors.json](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/tests/sim-oracle-tests/fixtures/action_vectors.json)):**
   - **25 `god_mode_op` (`sim-session/src/god_mode.rs`) + 10 Story Seeds + Divine Checkpoint Rollback:**
     - *Sculpt NPC (10):* `grant_stones`, `drain_stones`, `spawn_item`, `transfer_artifact`, `advance_realm`, `grant_technique`, `restore_vitality`, `adjust_lifespan`, `edit_trait`, `trigger_tribulation`.
     - *Weave Fate (5):* `trigger_event`, `trigger_arc`, `edit_tie`, `relocate_npc`, `force_duel`.
     - *World & Sects (4):* `trigger_world_cycle`, `shift_land_qi`, `edit_sect_politics`, `edit_sect_treasury`.
     - *Creative Forge (6):* `set_storyteller_rules`, `create_cultivator`, `drop_relic_lure`, `found_sect`, `shatter_sect`, `bless_bloodline`.
     - *10 Story Seeds:* `anoint_underdog`, `spark_great_war`, `awaken_rival_prodigies`, `ancient_relic_awakening`, `heavenly_tribulation_storm`, `spark_coalition`, `rise_of_new_dynasty`, `shatter_the_hegemon`, `relic_bloodbath`, `age_of_cataclysm`.
     - **Mutation Bug #11 (`7923300e9`):** `RollbackDivineCheckpoint` MUST restore full `WorldDb` + `MoneyLedger` + purge every cached index/rating/pending slot (`god_mode_rollback.rs`). Wire `enable_sandbox_mode`, `finalize_sandbox_death`, `possess_npc`, `replay_spectator_fight`.
   - **Crafting / Refining / Talismans (19):** `attune_natal`, `cancel_sealing_job`, `commission_tier_raise`, `custom_forge`, `elevate_grade`, `learn_blueprint`, `learn_talisman_pattern`, `multi_{begin,step,continue,end}`, `named_forge`, `nurture`, `reattune_masterwork_art`, `set_phu_bao_{blind_auto_arm,safety_latch}`, `set_talisman_guard`, `temper_affixes`, `toggle_utility_talisman` (enforce kiln-fee pre-check — Mutation Bug #2!).
   - **Abode / Herbs / Beasts / Colonies (27):** `abode_sleep`, `advance_beast`, `apply_plant_plan`, `bind_natal_beast`, `build_work`, `cull_colony`, `disband_colony`, `evolve_swarm`, `feed_beast_core`, `formation_build`, `fund_building`, `harvest_and_replant`, `hatch_beast`, `hatch_insect`, `open_abode`, `raise_abode`, `release_beast`, `rename_beast`, `reorder_colony`, `set_colony_{breed_target,deploy,mode,stone_substitute}`, `take_residence`, `tend_beast`, `toggle_beast_active`, `unbind_natal_beast`.
   - **Economy / Loadout / Sects / World (30):** `barter_tier1`, `buy_shadow_lot`, `fence_shadow_item`, `sell_phu_bao_collector`, `watch_auction`, `apply_advisor_prep_preset`, `reorder_plain_art`, `set_combat_belt_pill`, `set_prep_choice_preset`, `set_si_chosen_tag`, `buy_sect_starter_companion`, `learn_sect_diagram`, `pin_sovereign_priority`, `use_sect_lever_{petition_thien_xu,vassal}`, `use_sovereign_treasury_copay`, `blink`, `commission_own_great_project`, `corroborate_discovery_clue`, `discard_discovery_clue`, `end_playthrough`, `enter_evergreen_tournament`, `quest_ask_work`, `retire_peacefully`, `scavenge_ruin`, `search`, `teleport`, `toggle_great_project_access`, `track_set_rumor`.
2. **Lifecycle & New View Builders (`sim-session/src/{lifecycle.rs,views/*.rs}`):** implement `NewGame`, `SaveToSlot`/`LoadFromSlot`/`DeleteSaveSlot`, and all 18 new `ViewReq` builders over live `WorldDb` + `GameData`.
3. **One-Shot Legacy Godot Save Exporter (`v2/tools/export_godot_save_to_json.gd`):** standalone frozen-Godot `SceneTree` script (`--in=<legacy.sav|ttdb> --out=<export.json>`) using oracle's `SaveStore` to emit full-precision JSON consumable by `Command::ImportGodotJson` (`0` unconsumed paths; keeps `v2` 100% free of `TTDB`/`TKV2`).
4. **100% Manifest Closure:** update [coverage_summary.json](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/parity/coverage_summary.json) mapping all **471/471** legacy GdUnit4 suites (incl. the 17 unmapped `unit/balance` + `unit/ui` files) to concrete v2 test paths or `retired:<reason>` (`0` `"pending"`), and emit `v2/parity/query_map_v2.json` mapping all **276/276** `query_map.json` methods (`143` UI-called + `133` unreferenced) to `sim-api` DTO fields or `dropped:<reason>`.

### Lane 4C & Lane 4D — Complete 42-File / 23-Routed-Kind React UI Coverage (Zero Mocks)

Accounting for **100% of [ui_contract.json](file:///C:/Users/xphuo/IdeaProjects/my-game/v2/tests/sim-oracle-tests/fixtures/ui_contract.json)** (`16` side panels + `7` full screens + `8` overlays + `6` components + `6` host helpers = all `42` `src/ui/windows/*.gd` + `dao_do` + `fight`; Wave 3 already built 10 panels + `dao_do` + `fight` + 2 components + 5 host helpers). Non-colliding hotkeys reserved against existing `{c, i, s, p, r, m, j, n, l, F1, t, q, F2, 0, Esc}`:

| Lane | Surface | `kind` / Overlay | Hotkey | Legacy `src/ui/windows/*.gd` | Live `ViewReq` / `Command` Scope |
|---|---|---|---|---|---|
| **4C** | Full | `abode` | `a` | `abode_screen.gd` | `AbodeDetail` · Tụ Linh array, herb plots, plant plans, works, sleep/retreat (`AbodeOp`) |
| **4C** | Full | `auction` | `u` | `auction_house.gd` | `AuctionDetail` · Live bidding, proxy/jump/pass, consignment w/ 2% escrow, claim box |
| **4C** | Full | `refining` | `f` | `refining_window.gd` | `RefiningDetail` · Alchemy, custom/named forge, multi-step kiln, tier-raise, temper, elevate |
| **4C** | Full | `talismans` | `y` | `talisman_screen.gd` | `TalismanDetail` · Drawing, patterns, Phù Bảo sealing, guard/safety latch, utility toggles |
| **4C** | Panel | `beasts` | `b` | `beasts_window.gd` | `BeastsDetail` · Spirit beasts, natal bind, feed/advance, insect colonies, swarm evolve |
| **4C** | Panel | `barter` | `v` | `barter_window.gd` | `BarterDetail` · Peer appraisal balance meter, tier-1 & item-for-item `BarterCommit` |
| **4C** | Overlay | `game_menu`, `title_new_game`, `event_modal`, `material_picker` | — (`Esc` opens menu) | `game_menu.gd`, `centre_window.gd`, `companion_material_picker.gd` | Title/Origin/NewGame (`NewGame`), Save/Load `TTD2` slots + JSON import, Help/Hotkeys/Credits, Z7 Event/Dialogue/Mercy modal (`ResolveEventChoice`/`ChooseMercy`), material/companion picker |
| **4D** | Full | `tribulation` | — | `tribulation_screen.gd` | `TribulationDetail` · Tribulation prep, boss preview, strike playback link, `ChooseTribulationReward` |
| **4D** | Full | `succession` | — | `succession_screen.gd` | `SuccessionDetail` · Life summary, heir picker, rebirth, detach to observer (`SucceedLife`, Back hidden post-death) |
| **4D** | Panel | `character_finder` | `k` | `character_finder_window.gd` | `CharacterFinder` · Virtualized 5,000+ NPC directory (`UncontrolledTextInput` + realm/sect/alive filters) |
| **4D** | Panel | `codex` | `x` | `codex_window.gd` | `CodexState` · Achievements, milestones, past-lives chronicle, unlocked origins |
| **4D** | Panel | `economy` | `e` | `economy_window.gd` | `EconomyDetail` · Regional price spreads, ledger conservation charts (SVG/Canvas), trade flow |
| **4D** | Panel | `world_legends` | `w` | `world_legends_window.gd` | `WorldLegends` · Great powers, dynamic eras timeline, historical SVG charts, fallen dynasties |
| **4D** | Overlay | `god_mode`, `observer_journal`, `perk_picker`, `places_panel`, `map_context` | `g` (god), `o` (obs) | `god_mode_drawer.gd`, `observer_journal_window.gd`, `perk_picker_overlay.gd`, `places_panel.gd`, `map_context_menu.gd` | All 25 `GodModeOp` (4 tabs) + 10 Story Seeds + Divine Rollback; Observer Dashboard/Watchlist/Storyteller; `CommitPerk`; Place Land Plate + Great Projects; Map right-click context menu |
| **4D** | Shared | Components & FX | — | `build_preflight_strip.gd`, `focus_comparison.gd`, `place_land_plate.gd`, `illustrated.gd`, `text_panel.gd`, `non_combat_vfx_fx.gd` | Reusable Rosewood components (zero raw hex, `PlaceholderArt` for missing art, `non_combat_fx.ts` respecting `reduced_motion`) |

- **E2E (`wave4_windows_2a.spec.ts`, `wave4_windows_2b.spec.ts`):** open every new window/overlay on the **single shared `PortGameClient`** (`activeWorkers <= 1`), verify >=1 live command roundtrip per screen, `EscRouter` unwind, `F1` Wiki suspend/resume on full screens, `0` console errors, Vietnamese `UncontrolledTextInput` in `character_finder` & `title_new_game`.

### Lane 4E — Electron Packaging, Real Steamworks, Fonts & Web Production Bundle
1. **Electron Unpacked Production Build (`v2/apps/desktop/electron-builder.yml` + `pack:dir` script):**
   - `dir` target (`productName: "Ten Thousand Daos"`, `appId: "com.tenthousanddaos.game"`), `asar: true` (JS-only) + `@electron/fuses` (`runAsNode: false`, `onlyLoadAppFromAsar: true`), `extraResources` staging `native/{napi-sim.node,napi-steam.node,steam_api64.dll}` and `assets/**` (excluding superseded portrait sets per Blueprint §3.3; **no `steam_appid.txt`**, **no `electron-updater`**).
   - Add `--smoke-exit` boot check verifying `app://` index, HTTP Range audio streaming, `utilityProcess` roundtrip, and `NullSteam` fallback in packaged mode.
2. **Real Steamworks Integration (`v2/edge/napi-steam/src/`):**
   - Keep zero `sim-*` deps & `catch_unwind` + 3-panic circuit-breaker on every FFI call; export `steam_cloud_verify_and_sync(saves_dir)` (pre-exit SHA-256 verification preventing blank Proton uploads), `steam_input_poll()` (~14 named actions), `steam_unlock_achievement(id)`, and `steam_is_overlay_active()`, wired in `apps/desktop/src/main/index.ts`.
3. **Local Font Asset Packaging (`v2/tools/package_fonts.py` + `rosewood.css`):**
   - Stage clean local `.woff2` (falling back to existing TTF/OTF if `fonttools` absent) under `v2/apps/web/public/fonts/` from `assets/fonts/{literata,cormorant_garamond,cjk/noto_serif_cjk_subset.otf,symbols/noto_symbols2_subset.ttf}` and add `@font-face` rules for Vietnamese Latin, CJK (`zh_CN`), and symbols — zero external CDN fetches.
4. **Web Production Bundle & Real-GPU Desktop RSS Harness:**
   - Build `--profile release-wasm` (`sim-wasm`) + `pnpm --filter web build`; `v2/apps/web/scripts/check_bundle_budget.mjs` enforces total gzipped JS + CSS + `.wasm` core bundle **`<= 5.0 MiB`**.
   - `v2/apps/desktop/scripts/measure_desktop_rss.mjs`: launches packaged Electron with real GPU, loads Y200 save, navigates Map → Dao Do → Fight → Character → Sect, sums main + renderer + GPU + `utilityProcess` working sets, asserts **`<= 1,400 MiB`** (vs v1 `1,637.93 MiB`).

---

## 3. Wave 5 Qualification & Live v1-vs-v2 Comparison (`slot-0..slot-2`, 3× `Helium XHigh`)

| Lane | Slot | Exclusive Writable Paths |
|---|---|---|
| **5A** | `slot-0` | `v2/apps/web/tests/wave5_l6_matrix.spec.ts`, targeted UI polish edits in `v2/apps/web/src/ui/**`, `production/qa/evidence/v2/wave5/**` |
| **5B** | `slot-1` | `v2/tools/compare_v1_v2.py`, `production/qa/v2-vs-v1-comparison-report.md`, `production/qa/evidence/v1-vs-v2/**` |
| **5C** | `slot-2` | `v2/apps/desktop/scripts/verify_packaged_release.mjs`, `v2/apps/web/scripts/smoke_3browser_wasm.mjs`, `v2/tools/run_rust_mutation_gate.py`, `production/qa/v2-cutover-qualification.md` |

### Lane 5A — Full L6 Playwright Matrix & Visual Polish
- **`wave5_l6_matrix.spec.ts`** qualifies ALL **23 routed kinds** + `fight` + **8 overlays** + Title/NewGame/SaveLoad against live `SimHost`:
  - **Dual Resolution (`1280×720` & `1920×1080`):** assert `0` console/page errors, `0` horizontal overflow (`scrollWidth <= clientWidth + 1`), zero clipped headers/buttons, legible text floor (`>= 10px`).
  - **Tri-Locale Hygiene:** **`en`** & **`vi`** strict **`0` `[MISSING:]`** & **`0` raw `{token}`** in rendered DOM text; **`zh_CN`** Beta allowlist (`<=` baseline missing, `Noto Serif CJK SC` loaded, `0` crashes or raw tokens).
  - **Photosensitivity & Zero-Leak Gate:** hard **`<= 3 flash/s`** limiter + **`reduced_motion`** check; **30-cycle `ResourceScope` `Δgeometries = Δtextures = 0`** across **Map**, **Fight P4a**, **Dao Do**, and **301-Way**; `F1` Wiki suspend/resume; `EscRouter` unwind.
  - Remediate every layout, contrast, clipping, or l10n defect surfaced before Gate 5.

### Lane 5B — Automated Live v1 (`../my-game-oracle`) vs v2 Comparison Harness & Report
- **Script:** `v2/tools/compare_v1_v2.py` (`--all | --perf | --parity | --visuals --out production/qa/v2-vs-v1-comparison-report.md --evidence production/qa/evidence/v1-vs-v2/`) comparing **live v2** against **frozen v1** (`../my-game-oracle` + `reports/rebench_w10_clean_800s.json`):
  1. **Performance Table (Measured v1 vs v2):**
     - `WorldTicker` Y200 / 800s mean & p99 ms/season (`181.49 / 333.68 ms` v1 vs `<= 10 / <= 20 ms` v2).
     - 800-season soak wall time (`off`, `compact`, `full @ 6,000`, `live @ 2,400`) vs v1 `322.08 s`.
     - Y200 save/load latency & size (`TTD2` `<= 100 ms` vs v1 `TTDB` `1,217 ms` load / `4.6 MiB`).
     - Startup / 88-JSON data load time; headless `sim-cli` RSS (`<= 300 MiB`) & real-GPU Desktop tree RSS (`<= 1,400 MiB` vs v1 `1,637.93 MiB`).
     - Combat fight throughput (`sim-cli fight-batch` vs v1 `native/sim_cli` / `fight_core_py.dll`); full test suite wall time (`cargo nextest <= 15 s` vs v1 `458.4 s`).
  2. **Parity & Correctness Scorecard:**
     - Combat exactness (`1e-9` rel + `rng_draws` 200/200 DLL fuzz + 62 vectors + 1T==2T==16T); Dao Do (8,066/8,933/70) & 301-Way (44,599/60,251/301); 32-hook `WorldTicker` (`640/640` + holdout); `196/196` actions (`234/234` vectors); 35-check 16-seed soak + holdout; `MoneyLedger` `|gap| < 1e-5`; `EscRouter` `40,960/40,960`; L10n `.po` (`8,574` `en`/`vi` `0` missing, `5,012` `zh_CN` Beta); `coverage_summary.json` `471/471`; `query_map` `276/276`.
  3. **Visuals & UX Side-by-Side Capture (`production/qa/evidence/v1-vs-v2/`):**
     - Runs ONE batched windowed launch of `../my-game-oracle/tools/qa/capture_screen.gd --targets=map,character,dao_do,combat,sect,market,wiki --res=1920x1080 --locale=en --seed=7` (obeying `batch-test-windows.md`) plus `1280x720`, paired with matched v2 captures (Playwright + packaged Electron) across those **7 matched screens**: **(1) Title/Map + HUD**, **(2) Character**, **(3) Dao Do (8,066n)**, **(4) Fight P4a + Formation Board**, **(5) Sect**, **(6) Market / Auction**, **(7) Wiki (`F1`)**.
     - Stitches side-by-side contact sheets (`<screen>_v1_vs_v2.png`) and writes a frank per-screen audit in `production/qa/v2-vs-v1-comparison-report.md`: parity verdict ("at least as good as v1"), concrete wins where v2 beats v1 (vector typography, smooth WebGL pan/zoom, zero-stall turns, instant window switches), and any visual regression flagged & resolved before cutover.

### Lane 5C — Packaged Desktop/Steam, 3-Browser WASM & 5-Mutant Rust Audit
- **`verify_packaged_release.mjs`:** boots unpacked Electron dir, asserts `app.asar` fuses (`runAsNode=false`, `onlyLoadAppFromAsar=true`), zero `steam_appid.txt`, `app://` HTTP Range audio streaming, `utilityProcess` roundtrip, `NullSteam` fallback, and real-GPU RSS `<= 1,400 MiB`.
- **`smoke_3browser_wasm.mjs`:** runs production `vite preview` + release WASM smoke across Chromium, Firefox, and WebKit (verifying Y200 import, 4-season step, native==WASM hash parity, `<= 5.0 MiB` gzip core bundle).
- **`run_rust_mutation_gate.py`:** injects **5 independent Rust mutants** in a scratch copy (ledger conservation bypass, auction reserve re-check skip, `S8_3_agency` RNG contamination, `EscRouter` branch flip, `TTD2` SHA-256 bypass) and proves **5/5 turn CI red** (Blueprint §5.3 Gate 4). Summarizes all Wave 5 results in `production/qa/v2-cutover-qualification.md`.

---

## 4. Hard Gate Exit Criteria

### Hard Gate 2 — Wave 4 Exit Gate (Blocks Wave 5)

| Gate | Exact Runnable Command | Pass Criterion |
|---|---|---|
| **Full Workspace + Parallel** | `cargo nextest run --workspace` ; `cargo nextest run -p sim-session --features parallel` | 100% pass; `<= 15 s` warm suite; 1T==2T==16T bit-identical |
| **Perf & `TTD2` Ratchet (`--release`)** | `cargo nextest run --release -p sim-session -- perf_ratchet` ; `sim-cli import-save --in v2/tests/sim-oracle-tests/fixtures/y200_prestate.json --ttd2-bench` | Y200 mean `<= 10 ms`, p99 `<= 20 ms`; `TTD2` encode & decode `<= 100 ms`; headless RSS `<= 300 MiB`; `0` redundant `rebuild_indices()` in `sim-world`/`sim-story` |
| **196/196 Actions & God Rollback** | `cargo nextest run -p sim-session -- action_vectors god_mode_rollback lifecycle_saves` | `196/196` actions (`234/234` vectors) green, `0` stubs, `|gap| < 1e-5`, `audit() == Ok(())`; Divine Checkpoint rollback clean |
| **35-Check 16-Seed Soak + Holdout** | `sim-cli soak --seeds 16 --seasons 160 --ratings full --out soak16.json` ; `sim-cli soak --seeds 1 --seasons 800 --ratings off\|compact\|full` | All active cycle-15 checks green; solo 800s `off <= 2s`, `compact <= 5s`, `full@6000 <= 12-15s` (`2400` reported); fresh OS-random holdout matches `../my-game-oracle` |
| **Adversarial Fuzz & Legacy Export** | `cargo nextest run -p sim-session -- adversarial_fuzz` + frozen Godot smoke of `export_godot_save_to_json.gd` | 200 proptest chains `|gap| < 1e-5`; 10/10 corrupt `TTD2` return `Err(SaveCorrupt)`; exported legacy JSON imports with `0` unconsumed paths |
| **UI 42-File / 23-Kind + 1 Client** | `pnpm --filter web test:unit` ; `pnpm --filter web test:wasm-parity` ; `pnpm --filter web test:e2e` | All 23 routed kinds + `fight` + 8 overlays pass; `activeWorkers <= 1`; `0` console errors; `471/471` `coverage_summary.json` & `276/276` `query_map` mapped |
| **Packaging, CI & Blind Audit** | `pnpm --filter desktop pack:dir` ; `pnpm --filter web build && node v2/apps/web/scripts/check_bundle_budget.mjs` ; `python -I v2/tools/v2_check.py --ci` | Unpacked desktop bundle boots cleanly; Web gzip core `<= 5.0 MiB`; `v2_check.py --ci` PASS; Blind Opus Gate 4 audit PASS |

### Final Cutover Gate — Wave 5 Exit Gate (Blocks Cutover Tag)

| Gate | Exact Runnable Command | Pass Criterion |
|---|---|---|
| **Full L6 Playwright Matrix** | `pnpm --filter web test:e2e -- wave5_l6_matrix.spec.ts` | 23 kinds + `fight` + 8 overlays × `720p`/`1080p` × `en`/`vi` (`0` `[MISSING:]`/`{token}`) + `zh_CN` Beta; `<= 3 flash/s` + `reduced_motion`; 30-cycle `0` WebGL leak across Map/Fight/DaoDo/Way |
| **Live v1-vs-v2 Comparison** | `python -I v2/tools/compare_v1_v2.py --all --out production/qa/v2-vs-v1-comparison-report.md` | All perf & parity budgets beat/match v1; 7 matched side-by-side PNG contact sheets retained & visually audited (`0` unfixed visual regressions) |
| **Packaged Desktop, Steam & RSS** | `node v2/apps/desktop/scripts/verify_packaged_release.mjs` ; `node v2/apps/desktop/scripts/measure_desktop_rss.mjs` | Real-GPU tree RSS `<= 1,400 MiB` (`< v1 1,637.93 MiB`); fuses + `app://` Range audio + Steam Cloud SHA-256 guard verified |
| **3-Browser WASM & 5-Mutant Gate** | `node v2/apps/web/scripts/smoke_3browser_wasm.mjs` ; `python -I v2/tools/run_rust_mutation_gate.py` | 3-browser WASM smoke green; **5/5 Rust mutants red**; `v2_check.py --ci` green; Blind Opus Final Cutover audit PASS |
| **Manual & Cutover Sign-Off** | Manual Windows Unikey/EVKey IME + Steam Deck / Steam Overlay check + User sign-off on `v2-vs-v1-comparison-report.md` | Explicit user approval → tag **`legacy-godot-4.7.1-final`** → cut over primary dev to `v2/` (P4b living fighters ship post-cutover into `FighterVisual`) |
