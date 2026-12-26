# RC_05: Consolidated Root-Cause Plan — sim-session
RAW_INPUT: P0=38 P1=109 P2=85 P3=43
ROOT_CAUSES: P0=19 P1=53 P2=25 P3=20 FALSE_POSITIVES=4 DUPLICATES_MERGED=154

## Executive Summary & Accounting

Every finding across P0–P3 in the 6 primary `sim-session` reports (`R4_N11`, `R4_H11`, `R4_N12`, `R4_H12`, `R4_N13`, `R4_H13`) and all `sim-session`-scoped findings in the 4 cross-lane reports (`R4_C02`, `R4_C03`, `R4_C04`, `R4_H02`) was directly interrogated against current v2 Rust source (`v2/crates/sim-session/**`), cross-crate consumers (`sim-data`, `sim-combat`, `sim-story`, `sim-world`, `apps/web`), live `assets/data/*.json`, and the v1 Godot oracle (`C:\Users\xphuo\IdeaProjects\my-game-oracle\src\`).

| Source Report | Raw P0 | Raw P1 | Raw P2 | Raw P3 | Raw Total | Scope Notes |
|---|---:|---:|---:|---:|---:|---|
| `R4_N11.md` | 7 | 18 | 12 | 4 | 41 | Full report (`sim-session` actions/host) |
| `R4_H11.md` | 5 | 13 | 7 | 4 | 29 | Full report (`sim-session` actions/host) |
| `R4_N12.md` | 7 | 14 | 7 | 5 | 33 | Full report (`sim-session` worldgen/ticker/god/soak/tests) |
| `R4_H12.md` | 3 | 13 | 14 | 7 | 37 | Full `sim-session` report (`P3-08` explicitly labeled outside `sim-session` -> routed to `RC_03`/`RC_04`) |
| `R4_N13.md` | 6 | 12 | 9 | 4 | 31 | Full report (`sim-session` views/fight compile) |
| `R4_H13.md` | 1 | 8 | 10 | 6 | 25 | Full report (`sim-session` views/fight compile) |
| `R4_C02.md` | 2 | 15 | 6 | 5 | 28 | All `sim-session` items (`P0-03..04`, `P1-01..15`, `P2-01,05..09`, `P3-02,04..07`) |
| `R4_C03.md` | 4 | 13 | 17 | 6 | 40 | All `sim-session` items (`P0-1,3..5`, `P1-1..4,8..16`, `P2-1..16,18`, `P3-3..6,8..9`) |
| `R4_C04.md` | 2 | 2 | 3 | 1 | 8 | All `sim-session` items (`P0-2,5`, `P1-2,10`, `P2-3,4,12`, `P3-7`) |
| `R4_H02.md` | 1 | 1 | 0 | 1 | 3 | All `sim-session` items (`P0-1`, `P1-2`, `P3-1` `host.rs:185`) |
| **Total** | **38** | **109** | **85** | **43** | **275** | **Exact identity: `117 RCs + 4 FPs + 154 Duplicates Merged = 275`** |

### Key Cross-Report Disagreements & New Findings Uncovered During Interrogation
1. **Unreported 8th compile error found (`worldgen_cast_builds.rs:589`)**: `R4_H02 P0-1` reported `gd.items_artifacts.sections.get("equip")` at `worldgen_cast_builds.rs:364`; direct code inspection uncovered a **second identical `E0609` compile failure** at `worldgen_cast_builds.rs:589` (`ItemsArtifactsDef` has `pub equip`, no `sections` field).
2. **`cultivation_realms.json` section key mismatch across 4 modules**: Direct JSON inspection confirmed `seasons_per_year = 4` lives under top-level `"cultivation"`, NOT `"cultivation_rules"` (nor `.rules`). `views/fight_compile_gear.rs:284-286` fails to compile (`.rules`), while `god_mode/mod.rs:556`, `ticker/helpers.rs:495`, and `soak_runner.rs:254` silently miss `"cultivation_rules"` and fall back to `4`.
3. **`worldgen_relics.rs` typed fields vs `R4_C03` "clean"**: Verified `ItemRecord` (`sim-data/src/records_entities_item_sect.rs:10-128`) has typed `element`, `base`, `modifiers`, `arts`, `wards`. `worldgen_relics.rs:41-97` dumps them into `extras`, dropping 100% of relic combat stats (**CONFIRMED REAL P0**, `RC05-P0-11`; `R4_C03` wrong).
4. **`op_trigger_tribulation` `defer_ht_estate = true` vs `R4_C03` "clean"**: Verified `world_money_late.rs:568-575` defers sectless Hóa Thần purses into `_ht_heirless_estate`, and `dynamic_ages.rs:235-296` sweeps ONLY events with `event_type` in `["tick_duel_kill","npc_agency_death","arc_climax","coloc_duel"]` + `lethal: true`. `ops_npc.rs:587-619` logs `event_type: None` without `lethal: true`, freezing the purse forever (**CONFIRMED REAL P0**, `RC05-P0-14`; `R4_C03` wrong).
5. **`op_formation_build` `max_level = 5` (`R4_H11 P1-9` vs `R4_C02`)**: Verified v1 `formations.gd:74-81` (`user decision 2026-11-24: no static max_level in JSON; cap is skill_level("tran_phap") + 1 + (cap15.extra_levels if has_cap(15) else 0)`). v2's hardcoded `max_level = 5` BOTH lets a skill-0 player build to L5 AND caps a skill-10+Cap15 master at L5 (**CONFIRMED REAL P1**, `RC05-P1-18`).
6. **`handle_run_turn_verb` `on_explore` trigger (`R4_H11 P1-10` vs `R4_N11 P2-01` / `R4_C03 P1-15`)**: Verified `host_commands.rs:446-466`: for `Explore`, `done` is `out.blocker.is_some() || out.died`, so `on_explore` does NOT double-fire on unblocked steps (`R4_H11`'s diagnosis was off), but line 462 DOES fire `on_explore` when `out.blocker.is_some()` AND returns stale `sim_hash`/drops hook-induced blockers (**CONFIRMED REAL P1**, `RC05-P1-22`).
7. **`CharacterView.sect_rank` contract (`R4_C04 P0-5`)**: Verified ALL THREE web consumers (`sect/route.tsx:120-121`, `CharacterTabs.tsx:84`, `CharacterInteractTab.tsx:255`) expect the raw canonical slug (`"tong_chu"`, `"truong_lao"`, etc.) and format it client-side with `formatSectRank()`. `views/character.rs:170-173` emits humanized display strings, locking leaders out of diplomacy/levers (**CONFIRMED REAL P0**, `RC05-P0-19`).

---

## P0 Root Causes

### RC05-P0-01 [5C] — Six Hard Compile Errors in Views & Fight Compile (`E0308`, `E0382`, `E0609`, `E0603`)
- **Sources (6 -> 1 RC + 5 merged):** `R4_N13 P0-1`, `R4_N13 P0-2`, `R4_N13 P0-3`, `R4_N13 P0-4`, `R4_N13 P0-5`, `R4_N13 P0-6`.
- **Locations:**
  1. `v2/crates/sim-session/src/host_views.rs:647, 660` (`E0308`): `pl.kind.clone()` and `s.kind.clone()` are `Option<String>`, passed to `tip_view` expecting `String`.
  2. `v2/crates/sim-session/src/views/craft_abode.rs:420, 449` (`E0382`): `lot_id` moved into `AuctionLotDto { lot_id, ... }` at L420, then borrowed at L449 `watched_targets.contains_key(&lot_id)`.
  3. `v2/crates/sim-session/src/views/fight_companions.rs:556` (`E0609`): `art_def.extra_elements.clone()` does not exist on `CombatArtDef` (`sim-data/src/defs_combat.rs:344-366`).
  4. `v2/crates/sim-session/src/views/fight_compile_gear.rs:284-286` (`E0609`): `gd.cultivation_realms_meta.rules` does not exist on `CultivationRealmsMetaDef` (`sim-data/src/defs_domain.rs:116-120` has `pub sections: OrdMap<String, DataVal>`).
  5. `v2/crates/sim-session/src/views/fight_companions.rs:265, 344` vs `views/dao.rs:32` & `views/dao_helpers.rs:14` (`E0603`): `pub(super) fn slotted_tech_keys` and `pub(super) fn parse_side_tree_ranks` are private to `views::fight::fight_compile`, invisible to sibling `views::dao`.
  6. `v2/crates/sim-session/src/views/world_market.rs:10` (`E0603`): imports private re-export `sim_world::economy::pavilion::showcase_buy_price` (`pavilion.rs:10-13` is private `use super::market_eval::...`).
- **v1 / Schema Proof:** Live `assets/data/cultivation_realms.json` stores `seasons_per_year: 4` under section `"cultivation"`; `CombatArtDef` stores `extra_elements` inside `art_def.fields`.
- **Root-Cause Fix Spec (5C):**
  1. `host_views.rs:647, 660` (moved into `host_views_tooltips.rs` for LOC budget): unwrap with `.unwrap_or_else(|| "Place".to_owned())` / `.unwrap_or_else(|| "Sect".to_owned())`.
  2. `views/craft_abode.rs:418-450`: compute `let watched = watched_targets.contains_key(&lot_id);` BEFORE constructing `AuctionLotDto`.
  3. `views/fight_companions.rs:556`: extract `extra_elements` from `art_def.fields.get("extra_elements").and_then(DataVal::as_list)` (mapping string elements to `Vec<String>`).
  4. `views/fight_compile_gear.rs:284-286`: read `gd.cultivation_realms_meta.sections.get("cultivation").and_then(DataVal::as_map).and_then(|m| m.get("seasons_per_year")).and_then(DataVal::as_i64)` (also fix `"cultivation_rules"` -> `"cultivation"` in `5B` `god_mode/mod.rs:556`, `ticker/helpers.rs:495`, `soak_runner.rs:254`).
  5. `views/fight_companions.rs:265, 344`: widen both helpers to `pub(crate) fn`.
  6. `views/world_market.rs:10`: import `showcase_buy_price` from `sim_world::economy::market_eval::showcase_buy_price` (or `sim_world::economy::showcase_buy_price`).

### RC05-P0-02 [5B] — Hard Compile Error in `worldgen_cast_builds.rs` (`gd.items_artifacts.sections` at BOTH L364 and Unreported L589, `E0609`)
- **Sources (1):** `R4_H02 P0-1` (+ unreported duplicate site at L589 uncovered in RC_05 audit).
- **Locations:** `v2/crates/sim-session/src/worldgen_cast_builds.rs:364, 589`; `v2/crates/sim-data/src/defs_items.rs:63`.
- **Proof:** `ItemsArtifactsDef` defines `pub equip: OrdMap<String, DataVal>` with no `sections` field. Both `canonical_base_slot` (L364) and `apply_cast_build` (L589) call `gd.items_artifacts.sections.get("equip")`.
- **Root-Cause Fix Spec (5B):** Replace both `gd.items_artifacts.sections.get("equip").and_then(DataVal::as_map)` calls at L364 and L589 with `&gd.items_artifacts.equip` directly (`gd.items_artifacts.equip.get(...)`).

### RC05-P0-03 [5A] — `SimHost` `#[derive(Clone)]` Shares `host_uid` While `Drop` Evicts Live Divine Checkpoints
- **Sources (5 -> 1 RC + 4 merged):** `R4_N11 P0-01`, `R4_H11 P0-1`, `R4_N12 P0-6`, `R4_H12 P0-03`, `R4_C03 P0-1`.
- **Locations:** `v2/crates/sim-session/src/host.rs:32-34, 66-70`; `v2/crates/sim-session/src/god_mode/mod.rs:155-159`; demonstrated in `tests/god_mode_rollback.rs:348` (`let mut tmp = host.clone();`).
- **Proof:** `#[derive(Clone)]` copies `host_uid` verbatim; dropping any clone executes `SimHost::drop` -> `clear_checkpoints_for_host(self.host_uid)`, destroying the parent host's live Divine Checkpoint in the global `DIVINE_CHECKPOINTS` store.
- **Root-Cause Fix Spec (5A):** Remove `Clone` from `#[derive(...)]` on `SimHost` and write a manual `impl Clone for SimHost` that allocates a fresh `host_uid: crate::god_mode::alloc_host_uid()`, strips `__divine_checkpoint_id` from the cloned `session.knowledge`, and clears `cached_*` or clones `Arc` references cleanly. Also evict `slot_registry` entries for `self.host_uid` in `Drop` (coordinating with `RC05-P0-16` / `5B`).

### RC05-P0-04 [5A] — `DialogueOverlays` Never Loaded at Boot Anywhere in `v2/`
- **Sources (1):** `R4_H11 P0-2`.
- **Locations:** `v2/crates/sim-session/src/host.rs:120-128, 167-189`; `v2/crates/sim-session/src/host_commands.rs:482-499`; `v2/crates/sim-story/src/data_cache.rs:63-90`.
- **Proof:** Workspace-wide search across `v2/{crates,edge,tests}/**/*.rs` confirmed **0 callers** of `load_and_install_dialogue_overlays`, `install_dialogue_overlays`, or `DialogueOverlays::load`. Every EN and `zh_CN` NPC dialogue falls back to empty overlays / raw VI text.
- **Root-Cause Fix Spec (5A):** Add `pub fn attach_dialogue_overlays(&mut self, overlays: sim_rules::text::DialogueOverlays)` and `pub fn load_game_data_from_source(&mut self, source: &dyn sim_data::AssetSource) -> SimResult<()>` on `SimHost` (calling `sim_story::data_cache::load_and_install_dialogue_overlays(source)` alongside `GameData::load(source)`), and document/wire `install_dialogue_overlays` in `sim-session`'s boot contract so edge hosts (`sim-cli`, `napi-sim`, `sim-wasm`, tests) install overlays atomically with `GameData`.

### RC05-P0-05 [5A] — `PassSeason { observer_only: true }` & `SetObserverMode` Bypass Mortal Modal/Death Guards and Corrupt `playthrough_mode`
- **Sources (3 -> 1 RC + 2 merged):** `R4_N11 P0-02`, `R4_H11 P0-4`, `R4_C04 P0-2` (`sim-session` side).
- **Locations:** `v2/crates/sim-session/src/host_commands.rs:34-42`; `v2/crates/sim-session/src/actions/mod.rs:416-426`; `v2/crates/sim-session/src/actions/observer.rs:21-47`.
- **v1 Oracle Proof:** `game_session.gd:1075-1100, 15171-15185` — `_guard` blocks all time-advancing commands when `life_over`, `pending_perk_offer`, `pending_way_glimpse`, `pending_event`, or `pending_mercy` is active; `_detach_to_observer_internal` forbids detaching while any `pending_blocker()`, `_multi_run`, or `pending_tribulation_reward` is active.
- **Root-Cause Fix Spec (5A):**
  1. In `host_commands.rs:34-42` (`Command::PassSeason`), ignore client `observer_only` override whenever `!self.observer_mode && !self.session.player_id.is_empty()` — enforce `self.pending_blocker_reply()` and `if self.session.life_over { return err("life_ended", ...); }` unconditionally for embodied mortal sessions.
  2. In `actions/observer.rs::set_observer_mode`, reject detaching while `pending_blocker()` is non-empty, `pending_tribulation_reward` is non-empty, or `sealing_job`/`multi_job` is active (canceling or rejecting per v1 `_detach_to_observer_internal`), AND never overwrite `"sandbox"` or `"continue"` on `session.playthrough_mode` (track observer view state via `playthrough_status` / `observer_mode` without clobbering `playthrough_mode`).

### RC05-P0-06 [5A] — Action-Layer Lifecycle Split-Brain (`end_playthrough`, `retire_peacefully`, `succeed_life_cmd`, `SimHost::step`) Destroys `"sandbox"`/`"continue"` Mode, Skips Cleanup, & Enables Heir Karma Farming
- **Sources (7 -> 1 RC + 6 merged):** `R4_N11 P0-03`, `R4_H11 P0-3`, `R4_H11 P0-5`, `R4_C03 P0-4`, `R4_C03 P1-11`, `R4_C03 P2-2`, `R4_N11 P2-12`.
- **Locations:** `v2/crates/sim-session/src/actions/world_misc.rs:157-203`; `v2/crates/sim-session/src/actions/story_life.rs:178-277`; `v2/crates/sim-session/src/host.rs:339-350`. (Co-fixes `lifecycle.rs` & `ticker/helpers.rs` in `5B` under `RC05-P1-34`.)
- **v1 Oracle Proof:** `session_succession.gd:767-773, 1070-1095` — `succeed_heir` requires `playthrough_mode == MODE_CONTINUE`, preserves `"continue"` across generations, snapshots `heir_baselines["start_realm"]` at succession so Karma awards ONLY delta realms gained by the heir; `end_playthrough` settles escrowed abode/heirlooms/companions and preserves `"sandbox"` irreversibly once latched.
- **Root-Cause Fix Spec (5A):**
  1. Route `WorldMiscOp("end_playthrough")` and `WorldMiscOp("retire_peacefully")` through the single canonical lifecycle helper (`crate::lifecycle::handle_end_playthrough` / unified teardown): enforce `pending_blocker_reply()`, enforce Hóa Thần Lv 110 (`realm_index >= 4 && level >= 110`) for `retire_peacefully`, cancel `sealing_job`/auctions/escrow, settle estate & companions, credit Karma (unless cheated/sandbox/observer), set `life_over = true` / `playthrough_status = "ended"`, and NEVER clear `playthrough_mode == "sandbox"`.
  2. In `actions/story_life.rs::succeed_life_cmd`, require `playthrough_mode == "continue"` (when not sandbox), preserve `session.playthrough_mode` (`"continue"` or `"sandbox"` — never hardcode `"mortal"`), record `heir_baselines["start_realm"] = heir.realm_index` (and `start_year`, `start_age`, `start_tree_nodes`) on `session`, and sync `Holder::Player` cleanly.
  3. In `host.rs:339-350` (`SimHost::step()`), check `self.pending_blocker_reply()` when `!observer` before stepping.

### RC05-P0-07 [5A] — `WayGlimpse` / `WayApply` / `dao_glimpse_slip` Failure & Exploit Cluster
- **Sources (4 -> 1 RC + 3 merged):** `R4_N11 P0-04`, `R4_N11 P0-05`, `R4_H11 P1-2`, `R4_C02 P1-08`.
- **Locations:** `v2/crates/sim-session/src/host_commands.rs:241-251`; `v2/crates/sim-session/src/actions/dao.rs:497-500, 534-546, 598-635`; `v2/crates/sim-session/src/actions/mod.rs:455, 473-481`; `v2/crates/sim-session/src/actions/turn_cult_treasures.rs:475-510`.
- **v1 Oracle Proof:** `game_session.gd:7405-7445, 10220-10275` — non-avatar `pending_way_glimpse` stores `"realm"` with no `"slot_key"`, defaulting `slot_key = str(realm_i)` on both pick AND decline; `dao_glimpse_slip` rolls deterministic keyed offer through `DaoWay.roll_glimpse_offer` checking `meets_requirement` & `way_exclusions`; `_guard(false)` blocks `WayUnallocate` while a glimpse is pending and permits utility talisman toggle during an active event.
- **Root-Cause Fix Spec (5A):**
  1. In `host_commands.rs:241-251`: lazily initialize `self.cached_way_catalog` for `Command::UseItem { .. }` (or eagerly/on-demand whenever `gd.dao_ways` is non-empty and `cached_way_catalog.is_none()`).
  2. In `actions/dao.rs:534-546` (decline) & `626-635` (pick): resolve `slot_key` as `pending.get("slot_key").filter(!empty)` -> `pending.get("realm").map(to_string)` -> `p.realm_index.to_string()`, and record `way_glimpses_used[slot_key] = true` in both branches (except for slip-sourced offers that carry their own slip allowance per v1).
  3. In `actions/dao.rs:497-500`: remove caller-controlled `slot_index` from `seed_key` (match `views/dao.rs:601-614` deterministic key + include `ManualAffinity` weights) so preview == roll and seed-shopping is impossible.
  4. In `actions/turn_cult_treasures.rs:475-510` (`dao_glimpse_slip`): enforce `DaoWay::meets_requirement` and `way_exclusions` / `rival_conflict` and do NOT burn the player's regular realm glimpse slot when declining a slip if v1 preserves it (or follow `game_session.gd:7408` `glimpse_slot_key` check BEFORE consuming the slip).
  5. In `actions/mod.rs:455, 473-481` (`guard_wave3_command`): block `WayUnallocate` and already-unlocked `WayApply` while `pending_way_glimpse` is active; allow `TalismanOp("toggle_utility_talisman")` for context `"event"` while `pending_event` is active.

### RC05-P0-08 [5A] — Event Template Substitution Exploit, Synthetic No-Op Fallback, & Missing `store_pending_event` Mirror in `actions/story.rs`
- **Sources (3 -> 1 RC + 2 merged):** `R4_N11 P0-06`, `R4_H11 P2-5`, `R4_C03 P2-13`.
- **Locations:** `v2/crates/sim-session/src/actions/story.rs:70-78, 200-226, 247-325`.
- **Proof:** When `pending` fails `from_value::<LiveEvent>` (e.g., imported v1 saves), `resolve_event_choice_cmd` trusts caller-supplied `event_id` to look up ANY template in `TemplateLibrary` (arbitrary reward injection); if `tlib.get_event` returns `None`, `build_live_event` synthesizes a no-op choice (`effects: Vec::new()`); and `advance_stages` writes chained events to `session.pending_event` without mirroring to `db.world.extras[PENDING_EVENT_EXTRAS_KEY]`.
- **Root-Cause Fix Spec (5A):** Derive `expected_id` strictly from `pending.get("template_id").or_else(|| pending.get("id"))`; reject with `err("event_mismatch", ...)` if caller supplies a non-empty mismatched `event_id`; return `err("unknown_event_template", ...)` instead of fabricating a no-op choice when template lookup fails; mirror every chained event written by `advance_stages` via `store_pending_event(ctx.db, ctx.session, &next)`.

### RC05-P0-09 [5A] — Herb Plot Split-Brain (`db.items` vs `extras["herb_plots"]`), Realm-Bypassing Rare Replant, Un-Aged Imported Herbs, & Index Shifting
- **Sources (3 -> 1 RC + 2 merged):** `R4_N11 P0-07`, `R4_H11 P1-8`, `R4_C02 P2-06`.
- **Locations:** `v2/crates/sim-session/src/actions/abode_herbs.rs:85-166, 213-225`; `v2/crates/sim-session/src/actions/economy_craft.rs:384-550` (and `5B` `ticker/helpers.rs:212-227`, `ticker/turn_verbs.rs:504-530`).
- **Proof:** Imported/replanted herbs live in `db.items` (`plot >= 0`) while player-planted herbs live in `person.extras["herb_plots"]`, causing: (1) `op_harvest_and_replant` on `db.items` skips realm rarity & seed ownership checks (Realm 0 can replant top-tier rare herbs for free), (2) `ticker/helpers.rs` only ages `extras["herb_plots"]` so `db.items` herbs never grow, (3) plot cap is checked independently on each store (2× plot cap), (4) `handle_harvest_herb` uses `plots.remove(idx)` shifting all subsequent plot indices, and (5) fallback path ignores requested `herb_id`.
- **Root-Cause Fix Spec (5A, with 5B ticker alignment):** Unify herb plot storage into `person.extras["herb_plots"]` by migrating any legacy `db.items` (`kind == "herb" && plot >= 0`) on `import_godot_json_bytes` / `load_ttd2_bytes` (or reading/aging both through one canonical helper); enforce realm rarity gate (`hdef.min_realm <= person.realm_index`) and `find_usable_seed` consumption on every replant; honor requested `herb_id` (reject if unowned/unmatched); keep stable slot indices (`Option`/tombstone or explicit `slot_idx`) instead of shifting via `Vec::remove`.

### RC05-P0-10 [5A] — Stepped `sealing_job` / `multi_job` Permanent Talisman Lock & Zombie Cancel Execution
- **Sources (3 -> 1 RC + 2 merged):** `R4_C02 P0-03`, `R4_N11 P1-03`, `R4_H11 P1-5`.
- **Locations:** `v2/crates/sim-session/src/actions/refining_talisman.rs:397-413, 522-717`.
- **Proof:** `op_multi_begin` does not reject when `p.sealing_job` is already active (overwriting it without releasing `reserved = Some(true)` on the old talisman); `op_cancel_sealing_job` clears `sealing_job` without un-reserving the locked talisman or clearing `multi_job`; and `op_multi_end` / step handlers execute stale `sealing_job` completion even after cancel.
- **Root-Cause Fix Spec (5A):** (1) Extract sealing/multi-job helpers into `actions/refining_sealing.rs` (keeping `refining_talisman.rs <= 600` LOC). (2) Reject `op_multi_begin` with `err("sealing_job_active", ...)` if `p.sealing_job` is non-empty. (3) Add a single atomic `cancel_sealing_job_inner(db, pid)` called by `op_cancel_sealing_job`, `op_multi_cancel`, death, and detach: clears `it.reserved = Some(false)` on the escrowed talisman (restoring split stack/item cleanly), clears BOTH `p.sealing_job` and `p.extras["multi_job"]`, and refunds escrowed stone fee per v1 `_cancel_sealing_job_internal`.

### RC05-P0-11 [5B] — Worldgen Spawns 502 Duplicate `unique: true` Named Artifacts, Drops Typed `modifiers`/`arts`/`wards`/`element` Into `extras`, & Never Equips Held Relics
- **Sources (3 -> 1 RC + 2 merged):** `R4_N12 P0-1`, `R4_H12 P0-01`, `R4_N12 P1-4`.
- **Locations:** `v2/crates/sim-session/src/worldgen_relics.rs:41-97, 212-316`; `v2/crates/sim-data/src/records_entities_item_sect.rs:10-128`.
- **Proof:** (1) `seed_real_named_relics` iterates all `named_items` without checking `db.items_by_named` or tracking already-spawned unique keys across history/cast/lure passes, spawning **502 duplicate** `unique: true` relics at Y1200. (2) `build_relic_record` inserts `element`, `base`, `modifiers`, `arts`, `wards` into `it.extras` while leaving `ItemRecord`'s typed fields (`it.element`, `it.base`, `it.modifiers`, `it.arts`, `it.wards`) as `None`, causing combat & stat-sheet compilers to drop 100% of relic power. (3) Relics assigned to living holders are never slotted into `person.equipped` / `equip_slots`.
- **Root-Cause Fix Spec (5B):** (1) Track a `BTreeSet<String>` of already-spawned `unique` named IDs initialized from `db.items` before seeding and skip any `ndef.unique` already present. (2) Populate `ItemRecord`'s typed fields (`element`, `base`, `modifiers`, `arts`, `wards`, `named`, `unique`, `rarity`, `tier`, `grade`, `slot`) directly from `NamedItemDef` instead of dumping them into `extras`. (3) Equip held relics onto their living owner via `EquipSlots` / `equip_item_array` (respecting slot capacity).

### RC05-P0-12 [5B] — Invalid Tie JSON Schemas & Scales in `worldgen_history.rs` & `god_mode::op_edit_tie`
- **Sources (5 -> 1 RC + 4 merged):** `R4_N12 P0-2`, `R4_C03 P0-3`, `R4_H12 P1-07`, `R4_C03 P1-13`, `R4_H12 P2-04`.
- **Locations:** `v2/crates/sim-session/src/worldgen_history.rs:480, 562, 582-599`; `v2/crates/sim-session/src/god_mode/ops_world.rs:239, 256-270`; `v2/crates/sim-world/src/ties/ties_ops.rs:47, 68-78, 178-188`.
- **Proof:** Every authored historical tie and every God-Mode tie violates `sim_world::ties::ties_ops`:
  - `feud` (4 authored): writes flat dict instead of `{"dir": {p_id: {"s": i64, ...}}}` -> evaluates to `0`.
  - `debt` (118 authored): writes `"to"` instead of `"debtor"` (reversing creditor/debtor opinion!) and unscaled `ht.s` instead of `ht.s * 100` (100× too weak -> fades to `0` on tick 1).
  - `enmity` (76 authored + God Mode): writes flat `{"kind": "enmity", "s": ...}` omitting `"dir"` -> `soft_s()` / `soft_level()` always return `0`.
  - `friend` / `rival` (1,740 authored): scales by `* 70` instead of v1's `* 100`; `ops_world.rs:260, 265` writes JSON float `50.0` so `as_i64()` returns `None` (`0`).
  - Both files only pre-check `dao_lu` mutual exclusion, omitting `ket_nghia` <-> `su_do`.
- **Root-Cause Fix Spec (5B):** Sort authored `world_history.ties` in v1 order (`master` -> `pinned` -> `soft` descending by `s`), check both `dao_lu` and `ket_nghia`/`su_do` mutual exclusions, and route ALL tie writes in `worldgen_history.rs` and `god_mode/ops_world.rs` through `sim_world::ties::{add_pinned, set_feud, write_debt, write_soft}` using integer hundredths (`ht.s * 100` / `(s_val.round() as i64) * 100`).

### RC05-P0-13 [5B] — `god_mode` Non-Finite / `NaN` Injection Across Multiple Ops
- **Sources (2 -> 1 RC + 1 merged):** `R4_C03 P0-5`, `R4_H12 P3-03`.
- **Locations:** `v2/crates/sim-session/src/god_mode/ops_npc.rs:117` (`op_spawn_item`); `v2/crates/sim-session/src/god_mode/ops_world_sects.rs:159, 456` (`set_vassal_loyalty`, `op_found_sect`); `v2/crates/sim-session/src/god_mode/ops_world.rs:260` (`op_edit_tie`).
- **Proof:** `f64::NAN.clamp(lo, hi)` returns `NaN` in Rust; passing `NaN`/`Infinity` as `amount` injects `NaN` into `ItemRecord.qty`, `SectRecord.vassal_loyalty`, `op_found_sect` treasury (silently skipped), or tie strength, poisoning JSON serialization and `WorldDb::audit()`.
- **Root-Cause Fix Spec (5B):** Add a centralized `if let Some(a) = args.amount && !a.is_finite() { return err("invalid_amount", "amount must be finite"); }` guard at the top of `god_mode::dispatch_god_mode_op` (in `god_mode/mod.rs`) PLUS per-op finite/range guards in `ops_npc.rs`, `ops_world.rs`, and `ops_world_sects.rs`.

### RC05-P0-14 [5B] — `god_mode::op_trigger_tribulation` Permanently Freezes Sectless Hóa Thần Purses & Demotes Dying Leaders Before Marking Dead
- **Sources (4 -> 1 RC + 3 merged):** `R4_H12 P0-02`, `R4_N12 P1-11`, `R4_H12 P1-03`, `R4_H12 P3-01`.
- **Locations:** `v2/crates/sim-session/src/god_mode/ops_npc.rs:581-619`; `v2/crates/sim-session/src/god_mode/mod.rs:568-588`; `v2/crates/sim-world/src/economy/world_money_late.rs:568-575`; `v2/crates/sim-story/src/agency/dynamic_ages.rs:235-296`.
- **Proof:** (1) `op_trigger_tribulation` passes `defer_ht_estate = true` to `settle_death`, parking sectless Hóa Thần purses in `dead.extras["_ht_heirless_estate"]`, then calls `log_divine_event` which sets `kind: Some("divine_trigger_tribulation")` and `event_type: None` with no `lethal: true`. `dynamic_ages.rs:235-296` only sweeps `_ht_heirless_estate` for `event_type` in `["tick_duel_kill","npc_agency_death","arc_climax","coloc_duel"]` + `lethal: true` -> purse is frozen in a dead NPC holder forever! (2) `settle_death` & `force_succession` run BEFORE `set_person_alive(pid, false)`, causing `force_succession` to demote the dying leader to `retired_head`/`truong_lao` instead of clearing them. (3) `log_divine_event` leaving `event_type: None` also makes `run_s10_news` fall back to `"chronicle"`.
- **Root-Cause Fix Spec (5B):** (1) Call `db.set_person_alive(pid, false)` and set `death_cause`/`death_year`/`death_season` BEFORE `settle_death` and `force_succession`. (2) Pass `defer_ht_estate = false` (or immediately call `form_ruin_with_cfg` for sectless HT tribulation deaths, matching v1) so no purse is ever stranded in a dead NPC. (3) Set `ev.event_type = Some(kind.to_owned())` in `god_mode/mod.rs::log_divine_event` (and set `data["lethal"] = true` for lethal divine ops).

### RC05-P0-15 [5A] — `VALID_STORYTELLER_PRESETS` Rejects v1's Canonical Storyteller Presets (`"standard"`, `"peaceful_dao"`, `"cataclysmic_chaos"`)
- **Sources (2 -> 1 RC + 1 merged):** `R4_N12 P0-7`, `R4_H12 P2-09`.
- **Locations:** `v2/crates/sim-session/src/actions/observer.rs:11-19`; `v2/crates/sim-session/src/god_mode/ops_world_sects.rs:241-251`; `v2/crates/sim-session/src/ticker/helpers_cycles.rs:11-23`.
- **v1 / Data Proof:** Live `assets/data/observer_mode.json` (`storyteller_rules.presets`) and v1 `storyteller_rules.gd:33-69` define the 4 canonical presets: `["standard", "peaceful_dao", "turbulent_jianghu", "cataclysmic_chaos"]`. `VALID_STORYTELLER_PRESETS` omits 3 of the 4 (`"standard"`, `"peaceful_dao"`, `"cataclysmic_chaos"`), causing `god_mode:set_storyteller_rules` and `Command::SetStorytellerRules` to return `Err("invalid_preset")`.
- **Root-Cause Fix Spec (5A):** Update `VALID_STORYTELLER_PRESETS` in `actions/observer.rs` to accept the 4 canonical IDs (`"standard"`, `"peaceful_dao"`, `"turbulent_jianghu"`, `"cataclysmic_chaos"`) plus legacy aliases normalized to canonical IDs (`"story"|"classic"|"balanced"` -> `"standard"`, `"peaceful"` -> `"peaceful_dao"`, `"turbulent"` -> `"turbulent_jianghu"`, `"chaotic"` -> `"cataclysmic_chaos"`), and sync `db.world.w_storyteller_rules` when `SetStorytellerRules` runs. (Co-fix `ops_world_sects.rs` overrides persistence in `5B` `RC05-P3-12` and `views/lifecycle.rs` title screen presets in `5C` `RC05-P1-45`.)

### RC05-P0-16 [5B] — Guaranteed Test-Suite Panics & Clippy Deny Failure Blocking `cargo test` / `cargo clippy --tests`
- **Sources (3 -> 1 RC + 2 merged):** `R4_N12 P0-3`, `R4_N12 P0-4`, `R4_N12 P0-5`.
- **Locations:**
  1. `v2/crates/sim-session/tests/soak_35_checks.rs:38, 64-67`: asserts `db1.places.len() == 1_494` (actual post-hydration count is `1_531`: `1_494` continent + `9` unmatched `famous_sites` + `28` `hidden_slots`) AND asserts `(20..=35).contains(&na)` (actual is `50`: `35` authored + `15` deficit fill from `world_generation.json:realm_distribution`).
  2. `v2/crates/sim-session/tests/lifecycle_saves.rs:368-370` + `v2/crates/sim-session/src/lifecycle.rs:19`: `all_18_wave4_view_builders_return_live_data` queries `ViewReq::SaveSlots` on `seed = 4242` without saving any slot and asserts `!v.slots.is_empty()` -> guaranteed panic in `--exact` runs and data race in parallel runs because `slot_registry()` is keyed by `(seed, slot_id)` instead of `(host_uid, slot_id)`.
  3. `v2/crates/sim-session/tests/perf_ratchet.rs:22, 85`: `struct TimingObserver { last: Instant }` (L22, all OSes) and `std::fs::read_to_string` (L85, Linux) violate workspace `#[deny(clippy::disallowed_types, clippy::disallowed_methods)]` (`v2/Cargo.toml:55-56`, `v2/clippy.toml:8,50`).
- **Root-Cause Fix Spec (5B):**
  1. `soak_35_checks.rs`: assert base non-hidden continent places `== 1_494` and total places `== 1_531`; reconcile `na` range `(45..=55)` with `world_generation.json:realm_distribution` (or v1 `world_builder.gd:972` targets).
  2. `lifecycle.rs:19`: key `slot_registry()` by `(u64 /* host_uid */, String)` and expose `pub(crate) fn clear_slots_for_host(host_uid: u64)` (called by `SimHost::drop`); in `lifecycle_saves.rs:365`, save one test slot via `Command::SaveToSlot` before asserting `!v.slots.is_empty()`.
  3. `perf_ratchet.rs`: hoist `#![allow(clippy::disallowed_types, clippy::disallowed_methods)]` to crate/file top (matching `soak_35_checks.rs:3` & `v2/tools/v2_check.py:67-68`) and remove redundant per-item `#[allow]` attrs.

### RC05-P0-17 [5C] — `views/lifecycle_codex.rs` vs `CodexTabs.tsx` Achievement Contract Break (100% Achievements Render Locked)
- **Sources (1):** `R4_H13 P0-1`.
- **Locations:** `v2/crates/sim-session/src/views/lifecycle_codex.rs:94-105` vs `v2/apps/web/src/ui/windows/codex/CodexTabs.tsx:23-40`.
- **Proof:** `CodexTabs.tsx:26` determines unlocked state by checking `entry.summary.includes("[unlocked]")` (or status tag); `lifecycle_codex.rs:94-105` sets `status: "unlocked"` on the DTO without appending `" [unlocked]"` (or aligning the DTO contract), causing EVERY earned achievement to render locked in the Codex UI.
- **Root-Cause Fix Spec (5C):** Append `" [unlocked]"` to `summary` for unlocked achievement entries in `lifecycle_codex.rs:94-105` (matching `CodexTabs.tsx` immediately with zero wire break) and verify `status` is `"unlocked"`/`"locked"` cleanly.

### RC05-P0-18 [5C] — Item Side-Tree Combat Modifiers (`side_tree_item_mods`) Silently Dropped From Combat
- **Sources (1):** `R4_C02 P0-04`.
- **Locations:** `v2/crates/sim-session/src/views/fight_compile.rs:299, 424-444, 538-555`.
- **Proof:** `compile_person_profile_with_env` computes/passes side-tree modifiers onto `StatSheet`, but `build_sim_build_json` omits `side_tree_item_mods` (weapon/armor/jewelry side-tree bonuses such as crit, speed, pierce, ward) when emitting fighter gear & stat payloads to `sim-combat`, silently dropping all item side-tree combat power.
- **Root-Cause Fix Spec (5C):** Merge `collect_side_tree_mods` item-scoped modifiers into the fighter's compiled gear/combat-mod payload in `views/fight_compile.rs` (moving helper into `views/fight_compile_loadout.rs` to stay `<= 780` LOC) matching v1 `combat_power.gd` / `build_compiler`.

### RC05-P0-19 [5C] — `CharacterView.sect_rank` Emits Localized Display Titles Instead of Canonical Slug, Locking Sect Leaders Out of Diplomacy & Levers
- **Sources (1):** `R4_C04 P0-5`.
- **Locations:** `v2/crates/sim-session/src/views/character.rs:170-173`; `v2/crates/sim-session/src/views/mod.rs:92-108` vs `v2/apps/web/src/ui/windows/sect/route.tsx:120-121`, `CharacterTabs.tsx:84`, `CharacterInteractTab.tsx:255`.
- **Proof:** `sect/route.tsx:120-121` gates `canLeadSect` on `playerRank === "truong_lao" || playerRank === "tong_chu"`, and both `CharacterTabs.tsx:84` and `CharacterInteractTab.tsx:255` pass `data.sect_rank` into `formatSectRank(data.sect_rank)`. `views/character.rs:173` passes `person.sect_rank` through `sect_rank_label()` (`"Tông Chủ"` / `"Trưởng Lão"`), making `canLeadSect` **always `false`** and breaking rank formatting.
- **Root-Cause Fix Spec (5C):** Return the canonical raw rank slug (`person.sect_rank.clone()` normalized lowercase, e.g. `"tong_chu"`, `"truong_lao"`, `"chan_truyen"`, `"noi_mon"`, `"ngoai_mon"`) in `CharacterView.sect_rank` at `views/character.rs:170-173` (removing `sect_rank_label()` from the wire field; keep `sect_rank_label` only for localized prose/tooltips if needed).

---

## P1 Root Causes

### Sub-Lane 5A (`Actions / Host`) — `RC05-P1-01` .. `RC05-P1-23`

#### RC05-P1-01 [5A] — Cross-Save / NewGame State & Divine Checkpoint Leaks + Corrupted `observer_mode` on Load
- **Sources (7 -> 1 RC + 6 merged):** `R4_N11 P1-01`, `R4_N11 P1-02`, `R4_H11 P1-11`, `R4_N12 P1-8`, `R4_H12 P1-01`, `R4_H13 P2-8`, `R4_C03 P1-1`.
- **Locations:** `host.rs:133-219`; `host_commands.rs:577-625`; `lifecycle.rs:62-75` (5B caller).
- **Fix Spec (5A):** Add `pub(crate) fn reset_transient_host_state(&mut self)` on `SimHost` that calls `crate::god_mode::clear_checkpoints_for_host(self.host_uid)`, clears `LAST_OP_SUMMARY_KEY` if orphaned, resets `last_fight`, `practice_fights`, `next_fight_seq`, `watched_targets`, `pinned_replays`, `active_diagram_preset`, `storyteller_overrides`, `storyteller_preset`, and `ticker_rt` (clearing pending ratings batch, claims, event engine); call it at the start of `install_world_state`, `import_godot_json_bytes`, `load_ttd2_bytes`, and `lifecycle::handle_new_game` (5B). Derive `self.observer_mode` from `session.playthrough_mode == "observer" || session.playthrough_status == "observer" || (session.playthrough_mode == "sandbox" && session.player_id.is_empty())`.

#### RC05-P1-02 [5A] — Player-Sealed Phù Bảo Always Bound (Blocking Collector Resale) + Spent Phù Bảo Payout Exploit & Whole-Stack Deletion
- **Sources (2 -> 1 RC + 1 merged):** `R4_N11 P1-04`, `R4_C03 P1-2`.
- **Locations:** `actions/refining_talisman.rs:647-663`; `actions/world_misc_auction.rs:325-355`.
- **Fix Spec (5A):** Do not set `bound = Some(true)` on freshly sealed Phù Bảo (only bind when equipped/attuned per v1 `phu_bao.gd`). In `op_sell_phu_bao`, reject spent Phù Bảo (`charges <= 0`), scale payout by remaining `charges / max_charges`, and decrement stack `qty` by `1.0` instead of removing the entire multi-unit stack.

#### RC05-P1-03 [5A] — `refining.rs` `validate_materials` Bypass & `grant_refining_xp` Curve / Roll / Tier-Clamp Drift
- **Sources (2 -> 1 RC + 1 merged):** `R4_C02 P1-02`, `R4_C02 P3-06`.
- **Locations:** `actions/refining.rs:234-309, 320, 364, 567, 636, 742`; `actions/refining_talisman.rs:20-47, 153`.
- **Fix Spec (5A):** In `validate_materials`, enforce `kind == "material" | "ore" | "herb"` (per recipe), `min_rarity`, forbidden-ore exclusion, `V_req` material-value floor, and `max_success = 95.0` from `crafting_refining.json` (not `98.0`). Drive `grant_refining_xp` from `crafting_refining.json` (`max_level: 9`, `xp_per_level: 100.0`, `xp_base: [40,80,140,220,320]`, `fail_xp_fraction: 0.5`), unify roll checks to `< odds`, and reject out-of-range `tier` instead of silently clamping.

#### RC05-P1-04 [5A] — `op_named_forge` Writes `ndef.modifiers` With `"key"` Into `it.affixes` & Dead `extras["modifiers"]`
- **Sources (1):** `R4_C02 P1-05`.
- **Locations:** `actions/refining.rs:649-695`.
- **Fix Spec (5A):** Write `ndef.modifiers` directly into typed `ItemRecord.modifiers` (using v1's `{stat, op, val}` schema matching `records_entities_item_sect.rs`), populate typed `arts`, `wards`, `element`, `base`, `named`, and stop pushing `"key"` dicts into `it.affixes` or dead `extras["modifiers"]`.

#### RC05-P1-05 [5A] — Refining Exploits Bundle: Natal Tenure Transfer, Free `op_reattune_masterwork_art`, & Uncapped/Ungated `op_artifact_upgrade`
- **Sources (7 -> 1 RC + 6 merged):** `R4_N11 P1-10`, `R4_N11 P1-11`, `R4_N11 P1-12`, `R4_H11 P1-6`, `R4_C02 P1-01`, `R4_C02 P1-03`, `R4_C02 P1-04`.
- **Locations:** `actions/refining_talisman.rs:49-310`; `actions/turn_cult_equip.rs:157-166`; `actions/turn_cult_manuals.rs:64-72`.
- **Fix Spec (5A):**
  1. `op_attune_natal`, `unequip_item_array`, and `discard_bound_artifact`: reset `natal_seasons = 0`, `natal_base_seasons = 0`, `natal_anchor_season = None`, `natal_paused = Some(false)` whenever the natal item is changed, unequipped, or discarded; require the target artifact to be currently equipped and have combat stats (`op_attune_natal`).
  2. `op_reattune_masterwork_art`: enforce masterwork eligibility (`tier >= 2` / masterwork flag), refining skill gate, stone/material fee, odds roll, and write the chosen art into typed `it.arts` (not dead `extras["masterwork_art"]`).
  3. `op_artifact_upgrade`: enforce refining skill gate (for self-upgrade) and require being at a forge/sect hall for commissioned upgrade; replace unbounded multiplicative `1.4x`/`1.25x` scaling and uncapped affixes with v1's tier-table scaling + affix cap; do NOT award refining XP on commissioned upgrades.

#### RC05-P1-06 [5A] — Utility Talisman Toggle, Guard Spec, & Combat Pouch Slot Validation/Schema Gaps
- **Sources (6 -> 1 RC + 5 merged):** `R4_H11 P1-3`, `R4_H11 P2-3`, `R4_C03 P2-5`, `R4_C02 P2-07`, `R4_H11 P3-3`, `R4_N11 P3-04` (guard portion; `petition_thien_xu` -> `RC05-P1-14`, `apply_mastery` -> `RC05-P1-07`).
- **Locations:** `actions/refining_talisman.rs:334-379, 414-446`; `actions/economy_craft.rs:256-315`; `actions/abode_beasts.rs` (`abode_sleep_target`).
- **Fix Spec (5A):** (1) In `op_toggle_utility_talisman`, verify `it.kind == Some("talisman")`, validate template matches requested utility context (`breakthrough` / `event` / `travel`), check `!talisman_used`, check active `pending_event` for `"event"` context, and validate teleport/travel precondition. (2) In `op_set_talisman_guard`, verify `kind == "talisman"`, `!reserved && !consigned && destroyed_year.is_none()`, validate guard spec against `VALID_GUARD_MODES`, and write into the live combat-read key (`combat_talisman_guards` read by `fight_compile` in `5C`). (3) In `handle_slot_talisman`, enforce combat-pouch slot cap from `crafting_talismans.json`, require `qty > 0.0`, store canonical `{slot, item_id, template_id}` schema read by `fight_compile`, and mark reservation cleanly. (4) Wire or remove write-only keys (`phu_bao_safety_latch`, `phu_bao_blind_auto_arm`, `abode_sleep_target`).

#### RC05-P1-07 [5A] — Dao Side-Tree (`gd = None`), Mastery Bonus Points (`0`), & Destroyed Respec Pills
- **Sources (2 -> 1 RC + 1 merged):** `R4_N11 P1-05`, `R4_C02 P1-14`.
- **Locations:** `actions/dao.rs:275, 382, 426`; `actions/dao_helpers.rs:20-34`.
- **Fix Spec (5A):** Pass `ctx.game_data` (not `None`) in `side_tree_apply` (L382) and `side_tree_unallocate` (L426) so sect-learned techniques resolve their side-trees; compute `bonus_mastery_points` from character state/perks/milestones in `apply_mastery` (L275); filter out `destroyed_year.is_some()` / `reserved` / `consigned` items in `consume_respec_pills` (`dao_helpers.rs:20-34`).

#### RC05-P1-08 [5A] — `commit_perk_cmd` Never Applies Perk Effects & Leaves `pending_perk_context` Dirty
- **Sources (1):** `R4_N11 P1-06`.
- **Locations:** `actions/story.rs:428-436`.
- **Fix Spec (5A):** Look up `perk_def` in `gd.progression_edges` / `gd.perks`, apply its one-time birth/succession effects (starting stats/items/stones/bonuses per v1 `game_session.gd:1115-1180`), clear `session.pending_perk_context = None` alongside `pending_perk_offer`, and record achievements/variants.

#### RC05-P1-09 [5A] — Quest `"mission"` Instant-Complete Spam & Unrelated Events Advancing All `"event"` Quests
- **Sources (1):** `R4_C03 P1-8`.
- **Locations:** `actions/story.rs:151, 451-452`.
- **Fix Spec (5A):** Reject `quest_action_cmd("mission")` unless the player has fulfilled the stage objective/turn verb (never instant-complete on raw button spam), and pass `Some(resolved_event_id)` instead of `None` to `on_event_resolved` so unrelated events cannot advance every active `"event"` quest simultaneously.

#### RC05-P1-10 [5A] — Sect Diplomacy Alias Cooldown Bypass, `atone_cmd` Hardcoded 200 LT, & `challenge_head_cmd` Unchecked Execution
- **Sources (5 -> 1 RC + 4 merged):** `R4_N11 P1-18`, `R4_H11 P1-1`, `R4_C03 P2-3`, `R4_C03 P2-16`, `R4_C03 P3-5` (`sim-session` part).
- **Locations:** `actions/sects.rs:158-255, 299-355`.
- **Fix Spec (5A):** Normalize diplomacy action aliases to canonical action keys BEFORE reading/writing the 4-season cooldown map in `diplomacy_cmd`; compute `atone_cmd` fee & expulsion cooldown from `gd.sects_members.config["enforcement"]` (v1 default `500` LT, never hardcoded `200.0`); enforce cooldown, duel resolution, and loss penalty in `challenge_head_cmd`.

#### RC05-P1-11 [5A] — Disciple Actions Missing Validation (`dispatch_errand_cmd` `su_do` Directionality & `adopt_disciple_cmd` Target Checks)
- **Sources (2 -> 1 RC + 1 merged):** `R4_N11 P1-07`, `R4_N11 P1-08`.
- **Locations:** `actions/sects.rs:470-507`.
- **Fix Spec (5A):** In `dispatch_errand_cmd`, check `pin["su_do"].as_str() == Some(pid_str)` (confirming player is the master, not the disciple). In `adopt_disciple_cmd`, verify target exists, `alive == true`, `!is_beast`, `target != pid`, colocated with player, meets realm/sect/tie preconditions (not already `dao_lu`/`ket_nghia`/`kin`), and sets `pin["su_do"] = pid_str` cleanly.

#### RC05-P1-12 [5A] — Sect Shop & Library Gaps (`buy_item_cmd` Missing Fields/Cargo/Pricing & `learn_sect_manual` `def: None`)
- **Sources (3 -> 1 RC + 2 merged):** `R4_C03 P1-16`, `R4_H11 P2-2`, `R4_C03 P2-4`.
- **Locations:** `actions/sects_shop.rs:64-292`.
- **Fix Spec (5A):** In `buy_item_cmd`, derive prices from `gd` treasury/item pricing tables (not hardcoded `60*grade`/`80*tier`/`25.0`), enforce cargo cap before minting/transferring, and set `sect_owner_id`, `market_bought`, and `shelf_protected` on purchased treasury goods. In `learn_sect_manual`, check realm & spiritual-root usability (`cong_phap::usable`) and populate `PersonTechRecord.def = Some(Arc::new(build_tech_def_from_template(...)))`.

#### RC05-P1-13 [5A] — `op_blink` / `op_teleport` Broken Cap #21 Check, Missing `blink_year`/`visited`/Beast Relocation, & Stale `travel_job`
- **Sources (2 -> 1 RC + 1 merged):** `R4_N11 P1-09`, `R4_C03 P3-6`.
- **Locations:** `actions/world_misc_ops.rs:15-156, 524`.
- **v1 Oracle Proof:** `game_session.gd:4150-4176` — `blink` checks `player.has_capability(21)`, `player.blink_year != year`, `player.visited.has(dest_id)`, sets `blink_year = year`, moves player, calls `Travel.relocate_owned_beasts(db, player)`, and `_ensure_market_and_pavilion(dest_id)`.
- **Fix Spec (5A):** Replace dead `extras["blink_mark"]` with `person_capabilities(p).contains(&21)`, enforce `blink_year != ctx.year`, `dest != current_loc`, `visited.contains(dest)`, clear any active `p.travel_job` in both `op_blink` and `op_teleport`, relocate owned beasts, and fire arrival/market setup. (See also `RC05-P2-02` for `op_enter_tournament` location/realm/fee gates.)

#### RC05-P1-14 [5A] — Great Project & Sect Lever Authority Exploits (`op_toggle_gp_access`, `op_commission_gp`, `op_sect_lever_vassal`, `op_petition_thien_xu`)
- **Sources (3 -> 1 RC + 2 merged):** `R4_N11 P1-17`, `R4_H11 P1-12`, `R4_C03 P2-14`.
- **Locations:** `actions/world_misc_ops.rs:240-305`; `actions/world_misc.rs:543-650`.
- **Fix Spec (5A):** (1) `op_toggle_gp_access`: require player is the personal founder (`founder_person_id == pid`) OR an Elder/Head (`tong_chu`/`pho_tong_chu`/`thai_thuong`/`truong_lao`) of `founder_sect_id` (rejecting outsiders when `founder_sect_id.is_none()`). (2) `op_commission_gp`: when commissioned at player's personal abode, set `founder_sect_id = None` & `founder_person_id = Some(pid)`. (3) `op_sect_lever_vassal`: require `vassal.status.as_deref() == Some("active")`. (4) `op_petition_thien_xu`: validate `aux_id` target aggressor sect (`!= self_sect` and `!= thien_xu`), enforce cost/contribution, and refuse if player's sect IS Thiên Xu Tông.

#### RC05-P1-15 [5A] — Shadow Market Relic Duplication (`op_buy_shadow_lot`) & Whole-Stack Fence Destruction (`op_fence_shadow_item`)
- **Sources (4 -> 1 RC + 3 merged):** `R4_N11 P1-16`, `R4_C03 P1-3`, `R4_N11 P2-05`, `R4_C03 P2-10`.
- **Locations:** `actions/world_misc_auction.rs:115-169, 242-292`.
- **Fix Spec (5A):** (1) `op_buy_shadow_lot`: resolve named items through `gd.named_items`, reject/reroll if `ndef.unique` already exists in `db.items_by_named`, and populate all typed `ItemRecord` fields (`named`, `unique`, `element`, `base`, `modifiers`, `arts`, `wards`). (2) `op_fence_shadow_item`: decrement `qty` by `1.0` (only removing item when `qty <= 1.0`), call `release_outbound_refs`, and enforce the F16 bound/quest/locked-item leak guard.

#### RC05-P1-16 [5A] — `pay_from_local_market_pool` Fails on Object `regions` + `op_barter_tier1` Guards & Stack-Split Order
- **Sources (3 -> 1 RC + 2 merged):** `R4_C03 P1-4`, `R4_C03 P2-9`, `R4_C03 P3-4`.
- **Locations:** `actions/world_misc_auction.rs:42-115, 422-436`.
- **Fix Spec (5A):** (1) Support BOTH `Value::Array` and `Value::Object` (`map.contains_key(rid)`) when inspecting `market.fields["regions"]` in `pay_from_local_market_pool`. (2) In `op_barter_tier1`, enforce partner attitude floor, player cargo limit, reject planted herbs (`plot >= 0`), call `release_outbound_refs`, and allocate/validate `ItemId::from_u32(db.alloc_id("items"))` BEFORE decrementing the source stack's `qty`.

#### RC05-P1-17 [5A] — Abode, Residence, & Province Building Ownership/Pricing/Grade Exploits
- **Sources (6 -> 1 RC + 5 merged):** `R4_N11 P1-13`, `R4_H11 P1-7`, `R4_C02 P2-09`, `R4_N11 P2-09`, `R4_H11 P2-6`, `R4_N11 P2-10`.
- **Locations:** `actions/abode_beasts.rs:318-451, 582-672`.
- **Fix Spec (5A):** (1) `op_open_abode`: charge real `grade_cost(1)` from `map_works.json` (no `.max(100)` distortion), set canonical `kind = Some("abode")` (matching `op_raise_abode`), enforce single-abode / `leave_abode` cleanup, validate terrain, relocate owned beasts to the new abode, and set real terrain density & `place.qi["abode"]`. (2) `op_take_residence_inner`: enforce `grade <= max_grade` & `grade_realm_min`, and do NOT write `person.abode_grade` for rented fixed residences (preventing `op_raise_abode` bypass). (3) `op_fund_building`: require `holder == sid_s` (reject unclaimed/neutral provinces), debit `Holder::Sect(sid)` (or documented co-pay), and award sect contribution per v1.

#### RC05-P1-18 [5A] — `op_formation_build` Hardcoded `max_level = 5`, Phantom `"dan_coc"`, Missing Skill+Cap15/Abode-Slot/Materials/`price_mult`/XP Curve & Season Advance
- **Sources (3 -> 1 RC + 2 merged):** `R4_H11 P1-9`, `R4_C02 P1-15`, `R4_C02 P3-02`.
- **Locations:** `actions/abode_beasts.rs:37-49, 514-575`; `host_commands.rs` (host-level season advance).
- **v1 Oracle Proof:** `formations.gd:46-145` — no static `max_level = 5`; `max_level(c) = c.skill_level("tran_phap") + 1 + (cap15.extra_levels if has_cap(15) else 0)`; enforces `CaveAbode.can_raise`, `CaveAbode.price_mult`, `MaterialBag.spend`, `CaveAbode.reconcile`, XP `xp_per_level_built * lv`, and advances 1 season.
- **Fix Spec (5A):** Extract formation building into `actions/abode_formations.rs` (keeping `abode_beasts.rs <= 600` LOC). Sync `VALID_FORMATIONS` fallback to all 12 live IDs in `crafting_formations.json` (removing `"dan_coc"`, adding `"dan_van_tran"`, `"ngu_hanh_dinh"`), reject unknown IDs whenever `ctx.game_data.is_some()`, compute exact v1 `max_level`, check `CaveAbode::can_raise`, apply `price_mult`, spend materials, reconcile abode, grant `xp_per_level_built * lv`, and trigger host-level 1-season advance in `host_commands.rs`.

#### RC05-P1-19 [5A] — Spirit Beast & Insect Colony Action Exploits (`op_hatch_egg`, `tend_beast`, Dead Beasts, `op_advance_beast`, `feed_beast_core`, Natal Rebind, Colony `deploy_count`)
- **Sources (4 -> 1 RC + 3 merged):** `R4_N11 P1-14`, `R4_C02 P1-06`, `R4_C02 P1-11`, `R4_C02 P3-07`.
- **Locations:** `actions/abode_beasts.rs:99-275`; `actions/beasts_colonies.rs:12-455`.
- **Fix Spec (5A):** (1) `op_hatch_egg`: parse `creatures_linh_thu` / `creatures_linh_trung` species as `DataVal::Map` (not `.as_list()`) so hatched beasts/insects get real species, element, family, and stats. (2) `require_owned_beast`: require `b.alive`. (3) `tend_beast`: charge `tend_cost_frac * feed_lt` and enforce once-per-season per beast. (4) `op_advance_beast`: cap at `max_stage` (preventing wrap/skip at `stage >= 3`). (5) `feed_beast_core`: validate core tier vs beast realm and reject `qty <= 0`. (6) Natal beast rebind/release: enforce `natal_peaceful_tam_ma` / `natal_violent_tam_ma` & `natal_violent_tu_vi_loss_frac` costs. (7) Colonies: clamp `deploy_count <= population` in `cull_colony`/`evolve_swarm` (clearing `deployed` at 0), sync `mode` and `deploy_count`, and remove dead `|| (tx == 0 && ty == 0)` at `abode_beasts.rs:275`.

#### RC05-P1-20 [5A] — Tribulation Runtime Disconnect, Reward Materialization Gaps, & `AttemptBreakthrough` Dual-Modal Race
- **Sources (5 -> 1 RC + 4 merged):** `R4_C02 P1-07`, `R4_N11 P1-15`, `R4_N11 P2-02`, `R4_H11 P2-7`, `R4_C02 P3-04`.
- **Locations:** `actions/turn_cult_trib.rs:148-206, 251, 326-545`; `host_commands.rs:135-155`.
- **v1 Oracle Proof:** `game_session.gd:13615-13690` — wires combat talismans, Phù Bảo, sanctuary prep, bonus rest pulses, and `settle_talismans` into tribulation execution; `_create_tribulation_reward_item` passes `way_id` on `treasure`, handles `cong_phap` and generic `artifact_base`, and never opens an empty reward modal.
- **Fix Spec (5A):** (1) Pass player's slotted talismans, Phù Bảo charges, sanctuary prep, and rest pulses into `run_tribulation_step` and call `settle_talismans` post-tribulation. (2) In `materialize_tribulation_reward`, preserve `choice.way_id` on `treasure` (`dao_glimpse_slip`), implement `"cong_phap"` (`items_cong_phap.templates`), fallback to generic `artifact_base` for non-named artifacts, add `"way"` handler, and skip setting `pending_tribulation_reward` when `choices.is_empty()`. (3) In `host_commands.rs:135-155`, include `pending_tribulation_reward` in `modal_open` and skip `fire_player_hook("on_breakthrough")` when any pending modal is open.

#### RC05-P1-21 [5A] — Alchemy `handle_craft` Parity & Stat Disconnect + Zero-Quantity Guards
- **Sources (4 -> 1 RC + 3 merged):** `R4_C02 P1-13`, `R4_N11 P2-04`, `R4_C03 P2-6`, `R4_C02 P3-05`.
- **Locations:** `actions/economy_craft.rs:15-17, 130-220`; `actions/turn_cult.rs:148-155`.
- **Fix Spec (5A):** Reject `qty == 0` in `handle_craft` and `qty <= 0.0` in `use_item`; compute real `alchemy_success_stat` from `build_full_sheet`, `seat_craft_divider_pts`, and Formula B age-based `ElementValue` from herb ages (not item stone value); apply active Great Project `dan_lo` kiln bonus/fee, set pill `quality` tier metadata, and enforce player cargo cap before crafting.

#### RC05-P1-22 [5A] — `handle_run_turn_verb` Fires `on_explore` With Blocker Open, Drops Hook-Induced Blockers, & Returns Stale `state_hash`
- **Sources (3 -> 1 RC + 2 merged):** `R4_C03 P1-15`, `R4_N11 P2-01`, `R4_H11 P1-10` (note: corrected diagnosis — `done` is `out.blocker.is_some() || out.died` for `Explore`, so line 462 fires when blocked, not on unblocked final step).
- **Locations:** `host_commands.rs:446-475`.
- **Fix Spec (5A):** Remove the `else if matches!(verb, TurnVerb::Explore) && !out.died` branch inside `if done` (L462-464). After `fire_player_hook("on_explore" | "on_arrive", "")`, refresh `out.blocker = self.pending_blocker_kind()` and call `self.recompute_sim_hash()` so `outcome_to_season_report` returns the true post-hook blocker and fresh `state_hash`.

#### RC05-P1-23 [5A] — `SimHost::recompute_sim_hash` Omits `rng.inc()`, `cheated`, & Mutable Entity Fields
- **Sources (1):** `R4_H12 P1-02`.
- **Locations:** `host.rs:412-448`.
- **Fix Spec (5A):** Include `self.rng.inc()`, `self.session.cheated`, `self.session.playthrough_mode`, `self.session.playthrough_status`, `self.session.life_over`, `self.session.karma`, and key mutable person/item/sect/tie state digests (location, realm, stage, tu_vi, hp/vitality, equipped, sect_id, status, tie pin/soft/feud) in `recompute_sim_hash` so rollback and determinism tests detect every mutation.

---

### Sub-Lane 5B (`Worldgen / Ticker / Lifecycle / GodMode / Soak / Tests`) — `RC05-P1-24` .. `RC05-P1-40`

#### RC05-P1-24 [5B] — `worldgen_topo.rs` Overwrites `PlaceRecord.qi.shares` (1,489/1,494), Drops `qi.variants`/`settled`/`prebuilt`, Clamps `density >= 0.5`, Hardcodes Wrong `market`/`bounties`/`sect_capacity`; `worldgen_links.rs` Omits `hq.sect_id` & Authored `routes`
- **Sources (3 -> 1 RC + 2 merged):** `R4_N12 P1-1`, `R4_H12 P1-06`, `R4_N12 P1-3`.
- **Locations:** `worldgen_topo.rs:51-80, 437-569`; `worldgen_links.rs:13-87, 160-174`.
- **v1 Oracle Proof:** `world_builder.gd:190-228` preserves full per-place `p.qi` (`shares`, `variants`, `land_density`, `part`, `part_biome`, `land_danger`), sets `qi.settled`/`qi.prebuilt` from `map_works.json`, preserves raw `density` (11 places `< 0.5`), derives `market`/`bounties`/`sect_capacity` from JSON definitions (preventing 454 lost markets), sets `hq.sect_id`, and wires authored `routes`.
- **Fix Spec (5B):** Hydrate `PlaceRecord.qi` from `pldef.qi` (falling back to province `land_qi` only when `shares` absent), populate `settled`/`prebuilt` from `gd.map_works`, drop `.max(0.5)` on `density`, derive `market`/`bounties`/`sect_capacity` from `gd` definitions, set `hq.sect_id` on sect HQ places, and import authored `routes` in `worldgen_links.rs`.

#### RC05-P1-25 [5B] — `worldgen_sites.rs` Ignores `no_site: true` for `herb_site` (232 Illegal Sites) & `worldgen.rs` Skips Initial `s6_map_prod`
- **Sources (1):** `R4_N12 P1-2`.
- **Locations:** `worldgen_sites.rs:197-237`; `worldgen.rs:63-195`.
- **v1 Oracle Proof:** `world_builder.gd:74, 862-880` gates `herb_site` on `!no_site && !herb_grounds.is_empty()`, hashes with `"herb_reserve"`, and runs `MapProduction.season(gd, db, true, false)` during worldgen.
- **Fix Spec (5B):** Gate `herb_site` creation on `!inp.no_site && is_herb_ground_kind(gd, inp.kind)`, hash reserve with `"{seed}:herb_reserve:{cid}"`, and invoke `sim_world::provinces::map_production::s6_map_prod(&mut db, true, false)` during `generate_world`.

#### RC05-P1-26 [5B] — Authored Cast Build & History Parity Gaps (`npc_traits = None`, Dead `sect_id` Stripped, `tree_points`, `bt_fate`, `ways_unlocked`, `calling` Floors, `EquipSlots::slot_for`)
- **Sources (5 -> 1 RC + 4 merged):** `R4_N12 P1-5`, `R4_H12 P1-05`, `R4_H12 P1-08`, `R4_H02 P1-2`, `R4_H12 P2-05`.
- **Locations:** `worldgen_history.rs:108-125, 175, 212, 242-244`; `worldgen_cast_builds.rs:451-643`.
- **v1 Oracle Proof:** `cast_builds.gd:106-215`, `world_builder_cache.gd:445-492`, `world_builder.gd:455-510`.
- **Fix Spec (5B):** (1) Populate `rec.npc_traits` from authored tiered traits in `worldgen_history.rs` and preserve `sect_id` on the 131 dead historical figures. (2) In `worldgen_cast_builds.rs`: emit `authored: None` for rolled `bt_fate` (`Some(true)` only for authored `fates`), gate on `(is_peak || is_mature) && realm_index < max_realm`, and fall back to `fate_start_share[realm_index]`. (3) Initialize `rec.tree_points` from `DaoWay.npc_point_split` + spend leftovers, call `npc_roll_way` / populate `ways_unlocked`, enforce `calling` skill floors, and use `EquipSlots::slot_for` fallback for overflow gear.

#### RC05-P1-27 [5B] — `ticker/helpers.rs` Sets `reached_pinnacle = true` at Realm 0 Bottleneck
- **Sources (1):** `R4_N12 P1-6`.
- **Locations:** `ticker/helpers.rs:181`; `ticker/mod.rs:214-222`.
- **Fix Spec (5B):** Set `reached_pinnacle = true` ONLY when `plan.capped` at maximum realm/level (Hóa Thần Lv 110 cap), NOT when `plan.at_bottleneck` at Realm 0–3.

#### RC05-P1-28 [5B] — `ticker/helpers.rs` `detect_blocker` `{}` Modal Soft-Lock & Omission of 3 of 5 Blocking Modals
- **Sources (2 -> 1 RC + 1 merged):** `R4_H11 P1-4`, `R4_C03 P1-14`.
- **Locations:** `ticker/helpers.rs:527-559`.
- **Fix Spec (5B):** Treat empty JSON objects (`{}` / `Value::Null`) as non-blocking via `has_pending_value`, and check all 5 v1 blocking modals in exact v1 precedence: `pending_perk_offer`, `pending_way_glimpse`, `pending_tribulation_reward`, `pending_event`, `pending_mercy`.

#### RC05-P1-29 [5B] — `exec_draw_talisman_turn_verb` Inverted `known_talisman_patterns.is_empty()` Bypass + Travel Flight Drain/Cost & Overwrite
- **Sources (4 -> 1 RC + 3 merged):** `R4_N12 P1-7`, `R4_C03 P1-9`, `R4_H12 P2-07`, `R4_C03 P3-8`.
- **Locations:** `ticker/turn_verbs.rs:42-77, 367-417` (+ `host_commands.rs:391` confirm note in 5A).
- **Fix Spec (5B):** Reject `exec_draw_talisman_turn_verb` whenever `!p.known_talisman_patterns.contains(tpl)` (NEVER treat empty `known_talisman_patterns` as wildcard access to all patterns!). In `start_travel_turn_verb`, apply flight LT cost consistently on routed BFS edges as well as direct fallback, reject with `insufficient_stones` when `balance < cost_lt` (no free flight via `.min(balance)`), and reject/guard overwriting an active `travel_job` without cancellation.

#### RC05-P1-30 [5B] — `travel_job` Ticks Down Regardless of Turn `mode` (Free Teleport While Cultivating)
- **Sources (1):** `R4_C03 P1-10`.
- **Locations:** `ticker/helpers.rs:248-274`.
- **Fix Spec (5B):** Advance `person.travel_job` ONLY when `mode == "travel"` (matching v1 `game_session.gd` turn-verb execution).

#### RC05-P1-31 [5B] — `ticker/helpers_cycles.rs` `evaluate_achievements` Implements Only 3 of 13 Condition Types & Misspells `"dao_do"` as `"nodes"`
- **Sources (1):** `R4_N12 P1-14`.
- **Locations:** `ticker/helpers_cycles.rs:230-248`.
- **Fix Spec (5B):** Share ONE canonical achievement evaluator between `ticker/helpers_cycles.rs` and `views/lifecycle_codex.rs` (via a `pub(crate)` evaluator in `sim-session` or `sim-rules`), fixing `"nodes"` -> `"dao_do"` and supporting all 13 condition types from `meta_achievements.json` (while gating off in `cheated || sandbox || observer`).

#### RC05-P1-32 [5B] — `ticker/helpers_player.rs` `resolve_disciple_errands` & `pay_player_sect_stipend` Parity Bugs
- **Sources (4 -> 1 RC + 3 merged):** `R4_H12 P1-09`, `R4_C03 P2-7`, `R4_N12 P2-2`, `R4_C03 P2-8`.
- **Locations:** `ticker/helpers_player.rs:106-227`.
- **Fix Spec (5B):** In `resolve_disciple_errands`: verify `d.alive` and same-sect membership (or rogue master allowance paying from market pool/reward table, not 0 LT), read real JSON keys from `gd.sects_members` / `gd.items_herbs`, restore herb drop rolls, and use data-driven tu_vi rewards. In `pay_player_sect_stipend`: require `sect.status.as_deref() == Some("active")` before paying stipend or awarding standing.

#### RC05-P1-33 [5B] — `open_tournament` Split Ownership & Conflicting Expiry Keys (`open_tournament_until` vs `open_tournament_expires`)
- **Sources (2 -> 1 RC + 1 merged):** `R4_H12 P1-10`, `R4_C03 P2-12`.
- **Locations:** `ticker/helpers_cycles.rs:87` vs `sim-story` `tick_s8_evergreen`.
- **Fix Spec (5B):** Unify on the single canonical key `open_tournament_until` (reading `open_tournament_expires` only as legacy migration fallback and clearing both on expiry) so `S8_evergreen` and `helpers_cycles.rs` agree on tournament lifecycle.

#### RC05-P1-34 [5B] — `lifecycle.rs::handle_end_playthrough` & `handle_finalize_sandbox_death` Broken Retirement Gate, Stale `playthrough_status`, & Missing Karma
- **Sources (2 -> 1 RC + 1 merged):** `R4_N12 P1-9`, `R4_C03 P2-1`.
- **Locations:** `lifecycle.rs:149-296`; `ticker/helpers.rs:586-590`.
- **Fix Spec (5B):** In `handle_end_playthrough`: enforce `pending_blocker_reply()`, enforce `realm_index >= 4 && level >= 110` for `retire_peacefully`, clear pending modals, set `life_over = true` & `playthrough_status = "ended"`, credit Karma using `heir_baselines["start_realm"]` delta (aligned with `ticker/helpers.rs:586-590`), and preserve `playthrough_mode == "sandbox"`. In `handle_finalize_sandbox_death`: clear stale pending modals and settle `Holder::Player` cleanly.

#### RC05-P1-35 [5B] — `god_mode::op_shatter_sect` Incomplete Destruction (Missing Guards, Dangling Wars/Vassals, No Ruin/Treasury/Market/Auction Cleanup)
- **Sources (2 -> 1 RC + 1 merged):** `R4_N12 P1-10`, `R4_H12 P1-13`.
- **Locations:** `god_mode/ops_world_sects.rs:468-565`.
- **v1 Oracle Proof:** `god_mode_ops.gd:5985-6075` delegates to `DynamicAgesEngine.form_ruin()`.
- **Fix Spec (5B):** Require `sect.status == Some("active")`, forbid shattering the last active sect, clear reciprocal `wars` & `"war"` relations on every opponent sect, free/migrate vassals (`lord_id == sid`), record a permanent ruin in `w_world_ledgers["ruins"]`, sweep `Holder::Sect(sid)` treasury cleanly (0 ledger gap), detach `db.markets["mk:<sid>"]` / `Pool` / `Stash`, and cancel active sect/HQ auctions.

#### RC05-P1-36 [5B] — `god_mode::op_edit_sect_politics` Sends Pact Envoy on `"feud"` & Uses `"independence"` Instead of `"rebellion"`
- **Sources (2 -> 1 RC + 1 merged):** `R4_H12 P1-12`, `R4_C03 P1-12`.
- **Locations:** `god_mode/ops_world_sects.rs:62-84, 138-147`.
- **Fix Spec (5B):** Route `set_relation:feud` to feud/hostility mutation (NEVER `DiplomacyAction::SendPactEnvoy`), and use canonical war goal `"rebellion"` instead of `"independence"`.

#### RC05-P1-37 [5B] — `god_mode::op_grant_technique` Accepts `combat_arts` With `def: None` & Omits `main_tech`
- **Sources (1):** `R4_H12 P1-04`.
- **Locations:** `god_mode/ops_npc.rs:285-330`.
- **Fix Spec (5B):** Accept only valid `gd.items_cong_phap.templates` keys (or build full `TechDef` for granted manuals), always populate `PersonTechRecord.def = Some(Arc::new(...))`, and assign `p.main_tech` if empty.

#### RC05-P1-38 [5B] — `soak_runner` Synthetic `run_cast_ratings` (0-Art, 240 Cap), Silent Panicked-Thread Drop, & Unmeasured `measure_ttd2_decode_s`
- **Sources (3 -> 1 RC + 2 merged):** `R4_N12 P1-12`, `R4_N12 P1-13`, `R4_H12 P2-10`.
- **Locations:** `soak_runner_ratings.rs:283-312, 544-559`; `soak_runner_eval.rs:16-22`.
- **Fix Spec (5B):** (1) Compile real authored cast profiles via `generate_world` + `compile_person_profile_with_env` in `run_cast_ratings` (removing the 0-art synthetic `m: 3.8 * mult` loop and `.min(240)` cap). (2) In `run_fight_batch`, propagate `h.join()` errors as `Err(SimError::Invariant)` instead of silently dropping panicked chunks (note: `std::thread::scope` is not banned by `clippy.toml` and is gated behind `#[cfg(feature = "parallel")]`, unlike `std::thread::spawn`). (3) In `measure_ttd2_decode_s`, propagate `decode_world_ttd2` errors instead of `let _ = ...` and document/wire real load timing cleanly so `run_soak()` can validate `pass_load_le_2s`.

#### RC05-P1-39 [5B] — `ticker/runtime.rs`, `god_mode/ops_npc.rs`, & `soak_runner_ratings.rs` Duplicate Graph Caches & Deep-Clone `LibraryData`
- **Sources (1):** `R4_H12 P1-11`.
- **Locations:** `ticker/runtime.rs`; `god_mode/ops_npc.rs:475`; `soak_runner_ratings.rs:115`.
- **Fix Spec (5B):** Switch `ops_npc.rs:475` and `soak_runner_ratings.rs:115` from `get_or_compile_combat_env(gd)` to `get_or_compile_combat_env_arc(gd)` (zero `LibraryData` clone), and reuse `Arc`-shared `dao_graph`/`mastery_idx`/`way_catalog` from `SimHost` inside `WorldTickerRuntime` instead of rebuilding duplicate copies per ticker/batch.

---

### Sub-Lane 5C (`Views / FightCompile`) — `RC05-P1-40` .. `RC05-P1-53`

#### RC05-P1-40 [5C] — `COMBAT_ENV_CACHE` Dead `clear_combat_env_cache` (~60 MiB RSS Leak), Deep-Clone in `compile_person_profile`, & Uncached `CompileGraphs::default()`
- **Sources (3 -> 1 RC + 2 merged):** `R4_C02 P1-09`, `R4_H11 P1-13`, `R4_H13 P3-4`.
- **Locations:** `views/fight_compile.rs:112-138`; `views/fight.rs:117, 148, 376`; `host_commands.rs:517` (note for 5A caller).
- **Fix Spec (5C):** Switch `compile_person_profile` to `get_or_compile_combat_env_arc(gd)` (eliminating `(*lib).clone()` and avoiding cloning `k` until mutable compiler pass needs it); wire `clear_combat_env_cache()` on `GameData` detach / bounded 1-entry cache eviction so RSS never leaks across reloads; pass host-cached `CompileGraphs` into `views/fight.rs:117, 148, 376`.

#### RC05-P1-41 [5C] — `collect_art_guards_json` Emits Invalid `"self.hp_pct"`/`"self.qi_pct"`/`"foe.hp_pct"` Readables Silently Dropped by `sim-combat`
- **Sources (1):** `R4_N13 P1-1`.
- **Locations:** `views/fight_compile_gear.rs:607-626` vs `sim-combat/src/compiler/vocab.rs:365-455`.
- **Proof:** `sim-combat::compiler::vocab::compile_raw_read` only accepts sides `"own" | "foe"` (never `"self"`) and keys `"hp_share" | "qi_share"` (never `"hp_pct" | "qi_pct"`). Six of seven user art guard modes silently fail to compile.
- **Fix Spec (5C):** Emit canonical `"own.hp_share"`, `"own.qi_share"`, `"foe.hp_share"` (with `0.0..=1.0` thresholds) and implement missing `hp_lt_50`, `hp_lt_25`, and `cleanse_any` (`own.cleansable > 0`) guard modes.

#### RC05-P1-42 [5C] — Standalone Spirit Beast Compiler Reads Nonexistent Key From Wrong JSON (Up to 387.5× Power Nerf) & Omits Family/Element/Strikes/Hooks/Injury
- **Sources (3 -> 1 RC + 2 merged):** `R4_N13 P1-2`, `R4_C02 P1-12`, `R4_N13 P3-3`.
- **Locations:** `views/fight_compile_gear.rs:304-415`.
- **Data Proof:** `creatures_linh_thu.json` has NO `beast_power_mult_by_realm` key; real `power_mult_by_realm = [0.7, 3.0, 60.0, 1000.0, 155000.0]` lives in `combat_rules.json["beast"]` (v2 falls back to `[0.7, 3.0, 20.0, 120.0, 400.0]` -> **387.5× nerf at R4**!).
- **Fix Spec (5C):** Read `power_mult_by_realm` from `gd.combat_rules` (`beast.power_mult_by_realm`), add `infer_family` fallback via `family_inference_order`, wire `default_element`, `ELEM_TYPE`, `BEAST_STANDALONE_STRIKES`, `fdef.hooks` inline effects, and `injured_power_mult` when `injured_seasons > 0`.

#### RC05-P1-43 [5C] — Formation Diagram Compilation Defects (`diagram_level_eff`, Stale `diag.placement`, NPC `known_diagrams` Gate, `free_slots` & `diagram_always`/`blind`/Dual-Preset)
- **Sources (6 -> 1 RC + 5 merged):** `R4_N13 P1-3`, `R4_N13 P1-4`, `R4_H13 P1-1`, `R4_H13 P1-2`, `R4_C02 P2-01`, `R4_H13 P2-2`.
- **Locations:** `views/fight_compile_extra.rs:248-277, 399-445`; `views/fight_companions.rs:567`.
- **Data Proof:** Live `assets/data/dao_do_capabilities.json` Cap #15 params are `{"extra_levels": 2, "upkeep_mult": 2}` (NOT `"diagram_level_bonus"`).
- **Fix Spec (5C):** (1) In `diagram_level_eff`: compute `base_max = skill_lv + 1` (not `skill_lv.max(1)`), read `"extra_levels"` from Cap #15, and add Cap #15 bonus AFTER `base_max` (clamping to diagram max only after bonus per v1). (2) In `build_diagram_panel_payload`: prefer live `diag.slots` over legacy `diag.placement`, do NOT gate NPCs (`!person.is_player`) on `known_diagrams`, and honor `diagram_always`, `blind`, and dual-preset fallback. (3) Include `free_slots` overflow in `fight_companions.rs:567`.

#### RC05-P1-44 [5C] — `fight_compile.rs` Combat Parity Gaps (`npc_power_mult`, Talismans/PB/Belt/`convert_pct`, Clock Anchor `0,0`, `Flesh Beats Treasure`, Cap #17 Key)
- **Sources (6 -> 1 RC + 5 merged):** `R4_N13 P1-5`, `R4_H13 P1-3`, `R4_C02 P1-10`, `R4_N13 P2-6`, `R4_H13 P2-1`, `R4_C02 P2-05`.
- **Locations:** `views/fight_compile.rs:485, 527-537, 688`.
- **Data Proof:** Live `assets/data/dao_do_capabilities.json` Cap #17 params are `{"share_mult": 2.0, "natal_bonus_pct": 20.0, "max_combat_companions": 1, "bonus_slots": -1}` (NOT `"max_companions"`).
- **Fix Spec (5C):** Extract loadout helpers to `views/fight_compile_loadout.rs` (keeping `fight_compile.rs <= 650` LOC): (1) apply `DaoWay.npc_power_mult` (affects 193 NPCs in Y200), (2) wire combat talismans, Phù Bảo, pill belt, and `convert_pct` tags, (3) pass actual `(year, season)` instead of `(0, 0)` to `resolve_clock_abs_season` (or fallback from `db.world.w_clock`), (4) set `"has_worn_gear"` for custom crafted weapons/armor (not just named items) so `Flesh Beats Treasure` (`body_as_l3`) obeys v1, and (5) read `"max_combat_companions"` on Cap #17 and apply truncation consistently outside `for_ranking`.

#### RC05-P1-45 [5C] — `build_title_state_with_data` Reads Auto-Pause Presets Instead of Storyteller Presets
- **Sources (1):** `R4_N13 P1-6`.
- **Locations:** `views/lifecycle.rs:145-167`.
- **Data Proof:** Live `assets/data/observer_mode.json` has `presets = ["story", "quiet", "everything"]` (auto-pause) vs `storyteller_rules.presets = ["standard", "peaceful_dao", "turbulent_jianghu", "cataclysmic_chaos"]`.
- **Fix Spec (5C):** Read `gd.observer_mode.sections.get("storyteller_rules").and_then(|s| s.get("presets"))` in `build_title_state_with_data`.

#### RC05-P1-46 [5C] — Inventory `"manual"` Category Filter Hides `cong_phap`, `artifact_blueprint`, & `talisman_pattern`
- **Sources (1):** `R4_N13 P1-7`.
- **Locations:** `views/character.rs:273-277`.
- **Fix Spec (5C):** Match `"manual" | "cong_phap" | "diagram" | "diagram_manual" | "blueprint" | "artifact_blueprint" | "pattern" | "talisman_pattern"` under the `"manual"` inventory category filter (matching `turn_cult_manuals.rs:124-127`).

#### RC05-P1-47 [5C] — `host_views.rs::collect_arc_role_ids` Reads Legacy v1 Keys (0 Arc Leads in v2) & `build_traveler_clusters` Ignores `watched_targets` + Leaks Beasts
- **Sources (3 -> 1 RC + 2 merged):** `R4_N13 P1-8`, `R4_H13 P1-6`, `R4_N13 P2-3`.
- **Locations:** `host_views.rs:360-490`.
- **Fix Spec (5C):** Read BOTH v2 (`w_npc_arcs["arcs"]` -> `"lead_a"`, `"lead_b"`, `"actors"`) and legacy v1 (`"active"`/`"roles"`) in `collect_arc_role_ids`. In `build_traveler_clusters`, honor `SimHost::watched_targets` under `TravelerScope::Watched` and filter out `p.is_beast`.

#### RC05-P1-48 [5C] — `build_rankings` & `build_world_legends` Leak Spirit Beasts / `"gone"` Records & Omit `rec.prev` / `ratings_season` Fallback
- **Sources (2 -> 1 RC + 1 merged):** `R4_N13 P1-9`, `R4_N13 P3-4` (plus Hall of Legends beast leak noted in `R4_N13 P2-8`).
- **Locations:** `views/world.rs:365-414`; `views/observer_god.rs:127`.
- **Fix Spec (5C):** Filter out `p.is_beast` and `state == "gone"` in `build_rankings` and `build_world_legends`; preserve `rec.prev` rank-delta fallback; resolve `ratings_season` from `ratings["~season"].n` with fallback to `db.world.w_clock` / `kd_year` on v1 saves.

#### RC05-P1-49 [5C] — `compute_player_at_war`, `build_sect_detail_with_data`, & `compute_in_calamity` Ignore `w.status`, Truce Expiry, God-Mode Cycles, & `expires_season`
- **Sources (3 -> 1 RC + 2 merged):** `R4_H13 P1-4`, `R4_H13 P1-5`, `R4_N13 P2-8`.
- **Locations:** `host_dispatch.rs:71-139`; `views/world.rs:64-125`.
- **Fix Spec (5C):** Filter `w_wars.wars` by `w.status == "active"` (ignoring ended/truce wars) in both `compute_player_at_war` and `build_sect_detail_with_data`; exclude expired `sect.truce` entries (`expires_season <= cur_abs`); in `compute_in_calamity`, check `w_world_ledgers["active_*"]` / God-Mode-triggered calamity flags AND enforce `expires_season > cur_abs` on `w_evergreen_cycles`.

#### RC05-P1-50 [5C] — `build_quests_state` Drops v1 Quest-Board Fields & Mixes Non-Player / `"offered"` Quests
- **Sources (1):** `R4_N13 P1-10`.
- **Locations:** `views/story.rs:14-66`.
- **Fix Spec (5C):** Scope `active_quests` strictly to player-accepted quests (`q.person_id == player_id && q.status == "active"`), and populate v1 board offer fields (`name`, `tier`/`offer_kind`, `budget.B`, `deadline`, `stake_text`) from `quest_boards` + `gd.quest_templates`.

#### RC05-P1-51 [5C] — `build_relationships` `debt_lt` Dimensionless Unit Bug, One-Way Feuds, Positive `"rival"`, `TiesConfig::default()`, & `text_zh_CN`
- **Sources (3 -> 1 RC + 2 merged):** `R4_C04 P1-2`, `R4_H13 P2-6`, `R4_H13 P3-5`.
- **Locations:** `views/story.rs:176, 202, 285-315`; `views/character.rs:607`.
- **Fix Spec (5C):** Load `TiesConfig::from_game_data(gd)` instead of `Default`; check directional feud ownership so one-way feuds only badge the aggrieved/target direction accurately; do not render positive `"rival"` opinion as hostile; fix `debt_lt` (expose real LT debt if stored or label/scale as favour strength without `LT` currency semantics in coordination with `TieCard.tsx`); check `ev.data["text_zh_CN"].or_else(|| ev.data["text_zh"])` at `views/story.rs:176`.

#### RC05-P1-52 [5C] — `views/world_market.rs` Stock/Showcase Bugs (`stock: 0.0`, 157× Pool Inflation, Sold-Out In-Stock, Dead `extras["par_key"]`, Hardcoded Vietnamese)
- **Sources (4 -> 1 RC + 3 merged):** `R4_N13 P1-11`, `R4_H13 P2-5`, `R4_N13 P2-4`, `R4_C04 P2-4`.
- **Locations:** `views/world_market.rs:150-386`.
- **Fix Spec (5C):** (1) Read market stock from canonical `s` before `stock` so crafted classes do not display `0.0`. (2) Report per-good pool stock accurately (do not inflate individual pool goods to aggregate class stock and mark `stock <= 0.0` classes as sold-out). (3) Check typed `it.par_key.is_some()` instead of dead `it.extras.contains_key("par_key")`. (4) Pass `locale: &str` into `build_market_detail_for` and localize display names/class labels for `"en"`, `"vi"`, and `"zh_CN"`.

#### RC05-P1-53 [5C] — `views/lifecycle_codex.rs` Codex Discovery & Achievement Parity Gaps (Turn-0 `"seen"`, Herbs `template`, `van_dinh`, `hoa_than_root_tiers`, `heir_baselines`)
- **Sources (5 -> 1 RC + 4 merged):** `R4_N13 P1-12`, `R4_H13 P1-7`, `R4_H13 P1-8`, `R4_N13 P2-5`, `R4_H13 P2-7`.
- **Locations:** `views/lifecycle_codex.rs:104-516`.
- **Fix Spec (5C):** (1) Mark entries `"discovered"`/`"seen"` ONLY when recorded in player discovery state or owned/encountered (not unconditionally on Turn 0 for 8/10 books). (2) Check `it.template` alongside `it.template_id` for Herbs book. (3) Match v1 `achievements.gd` on `van_dinh` ranking (`top_realms`, `RATED` & `!GONE`, exact tie-breakers), enforce `session.heir_baselines` anti-inherit guards, and deduplicate `tree_nodes`. (4) Wire `hoa_than_root_tiers` writer on Hóa Thần breakthrough (`actions/turn_cult.rs` in 5A) and read it consistently in `lifecycle_codex.rs`.

---

## P2 Root Causes

### Sub-Lane 5A (`Actions / Host`) — `RC05-P2-01` .. `RC05-P2-06`

#### RC05-P2-01 [5A] — `raise_diagram` Capability #15 Overflows `max_level` Cap & Hardcodes Cost Formula
- **Sources (1):** `R4_N11 P2-03`.
- **Locations:** `actions/refining_talisman.rs` / `actions/dao.rs` (`raise_diagram`).
- **Fix Spec (5A):** Enforce `target_lv <= diagram_def.max_level + cap15_extra_levels` using `crafting_diagrams.json` cost table instead of hardcoded math.

#### RC05-P2-02 [5A] — `op_search` & `op_enter_tournament` Are Incomplete Stubs vs v1
- **Sources (1):** `R4_N11 P2-06`.
- **Locations:** `actions/world_misc_ops.rs:400-550`.
- **Fix Spec (5A):** Wire `op_search` to real place search/rumor/discovery logic with season budget; enforce open-tournament active check, location, realm bracket, and entry fee on `op_enter_tournament`.

#### RC05-P2-03 [5A] — Unvalidated Dead-Key Writers in `world_misc.rs`
- **Sources (1):** `R4_N11 P2-07`.
- **Locations:** `actions/world_misc.rs:117-129, 255-277` (`apply_advisor_prep_preset`, `set_combat_belt_pill`, `set_si_chosen_tag`, `set_prep_choice_preset`).
- **Fix Spec (5A):** Validate preset IDs / owned pill item IDs / tag IDs against `GameData` & inventory, and write to the canonical fields consumed by `fight_compile` (`5C`).

#### RC05-P2-04 [5A] — Pill & Treasure Edge Bugs (`already_clear` Waste, Stale Derived Variants, Uncapped `add_element`, Blanket `cleanse_tolerance`)
- **Sources (2 -> 1 RC + 1 merged):** `R4_N11 P2-08`, `R4_H11 P2-4`.
- **Locations:** `actions/turn_cult_items.rs:247-276, 348-360`; `actions/turn_cult_treasures.rs:173-190, 230-310`.
- **Fix Spec (5A):** Add pre-consume zero-effect guards on `dan_doc`, `tam_ma`, `heal_pct` pills; call `recompute_derived` after purity/catalyst mutations; clamp `add_element` fallback `next_p <= 100.0`; scope `cleanse_tolerance` to v1 `reset_pill_uses` semantics.

#### RC05-P2-05 [5A] — `merge_frontend_block` Drops `first_steps_*` Preservation & `frontend_block_to_state` Does Not Validate `observer_map_lens`
- **Sources (2 -> 1 RC + 1 merged):** `R4_N11 P2-11`, `R4_H11 P2-1`.
- **Locations:** `host_frontend.rs:227-275`.
- **Fix Spec (5A):** Preserve `first_steps_done` and `first_steps_dismissed` in `merge_frontend_block` when incoming legacy payloads omit them, and validate `observer_map_lens` against allowed lens slugs in `frontend_block_to_state`.

#### RC05-P2-06 [5A] — `turn_cult_items.rs` `build_player_sheet` Omits Beasts, Side-Trees, `at_home`, & `at_sect_seat`
- **Sources (1):** `R4_C02 P2-08`.
- **Locations:** `actions/turn_cult_items.rs`.
- **Fix Spec (5A):** Replace the partial `build_player_sheet` with `crate::views::fight::fight_compile::build_full_sheet` (or `character_sheet::build_full_character_sheet`) so pill/item effects use the full 8-phase `StatSheet`.

---

### Sub-Lane 5B (`Worldgen / Ticker / Lifecycle / GodMode / Soak / Tests`) — `RC05-P2-07` .. `RC05-P2-16`

#### RC05-P2-07 [5B] — `ticker/runtime.rs` & `ticker/mod.rs` Missing Config Hydration (`DuelConfig`, `s3_cfg.admission`), `war_deaths = 0`, Stale `auction_mult`, & Unwired `rung_div`
- **Sources (3 -> 1 RC + 2 merged):** `R4_N12 P2-1`, `R4_C03 P2-18`, `R4_H12 P3-06`.
- **Locations:** `ticker/runtime.rs`; `ticker/mod.rs:459`; `soak_runner_ratings.rs:384`.
- **Fix Spec (5B):** Hydrate `DuelConfig::from_game_data(gd)` and `s3_cfg.admission` in `ensure_gd_caches`; pass real seasonal `war_deaths` count from war/battle resolution; refresh `rt.auction_mult` from active storyteller rules each season; read `rung_div` from `gd.combat_rankings` instead of hardcoding `32`.

#### RC05-P2-08 [5B] — `ticker/turn_verbs.rs` Explore Never Un-Hides Discovered Places or Rolls Formula K Herb Age
- **Sources (1):** `R4_N12 P2-3`.
- **Locations:** `ticker/turn_verbs.rs`.
- **Fix Spec (5B):** Mark discovered hidden `PlaceRecord`s un-hidden (`hidden = Some(false)`) and roll Formula K wild herb ages from `gd.items_herbs` during `exec_explore_turn_verb`.

#### RC05-P2-09 [5B] — `worldgen_history_events.rs` Omits `qi.layer3` for 25 Blessed Lands & `slot_pick` for `tile_secrets`
- **Sources (1):** `R4_N12 P2-4`.
- **Locations:** `worldgen_history_events.rs`.
- **Fix Spec (5B):** Populate `place.qi["layer3"]` for all 25 blessed lands and set deterministic `slot_pick` on `tile_secrets` matching v1 `world_builder.gd`.

#### RC05-P2-10 [5B] — `god_mode` Disconnected / Lossy Mutations (`divine_qi_mult`, `bt_bonus`, `op_spawn_item`, `op_advance_realm`, `op_transfer_artifact`)
- **Sources (2 -> 1 RC + 1 merged):** `R4_N12 P2-5`, `R4_H12 P2-02`.
- **Locations:** `god_mode/ops_npc.rs:117, 199-231`; `god_mode/ops_world.rs`.
- **Fix Spec (5B):** (1) Wire `divine_qi_mult` into place density readout and `bt_bonus` into breakthrough chance (or remove dead writes). (2) In `op_spawn_item`, hydrate named item stats/typed fields from `gd.named_items`. (3) In `op_advance_realm`, clamp/reset `level` cleanly on demotion. (4) In `op_transfer_artifact`, guard `old_pid == pid`, reset `op.natal_seasons = 0`, clear `it.lost`/`extras["place_id"]`, and call `mark_hook_dirty` for both source and recipient.

#### RC05-P2-11 [5B] — `ticker/gd_bridge.rs` `build_static_ratings_ladder` Uses 0-Art Dummy `Profile`s for Live `T-1` Ratings
- **Sources (1):** `R4_N12 P2-6`.
- **Locations:** `ticker/gd_bridge.rs:95-108`.
- **Fix Spec (5B):** Compile `gd.combat_reference_fighters` (`fighters.typical`) through `compile_sim_build_json` for the 5-realm reference ladder (matching `soak_runner_ratings.rs:395-408`), falling back to synthetic profiles only when `gd.combat_reference_fighters` is empty.

#### RC05-P2-12 [5B] — LOC (`> 780`) & CRLF Hygiene Violations (`tests/action_vectors_oracle.rs` = 1,005 LOC; `src/step_replay.rs` = 405 CRLF)
- **Sources (2 -> 1 RC + 1 merged):** `R4_N12 P2-7`, `R4_H12 P2-12`.
- **Locations:** `tests/action_vectors_oracle.rs` (1,005 LOC); `src/step_replay.rs` (405 CRLF).
- **Fix Spec (5B):** Split `tests/action_vectors_oracle.rs` into `tests/action_vectors_oracle.rs` (runner + assertions, `<= 450` LOC) + `tests/common/action_vectors_map.rs` (vector->command mapper, `<= 600` LOC). Convert `src/step_replay.rs` line endings to LF.

#### RC05-P2-13 [5B] — `soak_runner` Metric Approximations, Per-Season Timings, Final Ongoing Era, & `db.ratings` Writeback
- **Sources (3 -> 1 RC + 2 merged):** `R4_H12 P2-11`, `R4_N12 P3-4`, `R4_C04 P2-12`.
- **Locations:** `soak_runner.rs:422-437, 521`; `soak_runner_metrics.rs:109, 413`.
- **Fix Spec (5B):** (1) Record per-season step durations in `SeedSoakReport` (optional telemetry callback/timing passed from CLI so deterministic `sim-session` stays `Instant`-free) to populate `p99_ms_per_season` in `soak_cmd.rs`. (2) Use `spy * 50` instead of hardcoded `200` for 50-year windows; exclude beasts from `living_end` (matching `living_by_realm_end`); fail `pass_war_ended_in_top50` honestly if a long run produces zero wars when required; check final ongoing era duration `> 75y` at run end; cache rating `CompileGraphs` outside the season loop; align prose leak regexes with v1.

#### RC05-P2-14 [5B] — `god_mode` Checkpoint Atomicity & Rollback Verification Leaks
- **Sources (2 -> 1 RC + 1 merged):** `R4_H12 P2-03`, `R4_C03 P2-11`.
- **Locations:** `god_mode/ops_world.rs:241-256`; `god_mode/mod.rs:358-419`.
- **Fix Spec (5B):** Capture checkpoints AFTER fallible pre-validation (`add_pinned` in `op_edit_tie`, duel compilation in `op_force_duel`); in `restore_latest_checkpoint`, peek-and-validate (checking `audit()`, `ledger_gap()`, `sim_hash`) on a clone or transactional swap BEFORE removing the checkpoint, and reset `ticker_rt.event_engine` on rollback.

#### RC05-P2-15 [5B] — Player Old-Age Death in `ticker/helpers.rs` Omits Cleanup Hooks
- **Sources (1):** `R4_H12 P2-06`.
- **Locations:** `ticker/helpers.rs:384-410`.
- **Fix Spec (5B):** Route player old-age death through the canonical death helper: set `death_cause = "old_age"`, `death_year`, `death_season`, cancel `sealing_job`/auctions, run `force_succession` if sect leader, enqueue `"death"` tie op, and enter `life_over` / succession cleanly.

#### RC05-P2-16 [5B] — Masked / Vacuous / Weak Assertions Across `action_vectors_oracle`, `lifecycle_saves`, `soak_35_checks`, `perf_ratchet`, `god_mode_rollback`, & `wave7a2`
- **Sources (2 -> 1 RC + 1 merged):** `R4_H12 P2-13`, `R4_H12 P2-14`.
- **Locations:** `tests/action_vectors_oracle.rs:931-935`; `tests/lifecycle_saves.rs:135, 304-306`; `tests/soak_35_checks.rs:47`; `tests/perf_ratchet.rs:219`; `tests/god_mode_rollback.rs:321`; `tests/wave7a2_story_quests_prose.rs:324, 514`.
- **Fix Spec (5B):** Remove the 6 masked mismatch bypasses in `action_vectors_oracle.rs` (assert exact expected outcomes); require `Reply::WorldSummary(_)` on `NewGame` in `lifecycle_saves.rs:135`; fix `soak_35_checks.rs:47` typo (`assert_ne!(s1.rng_state, s3.rng_state)`); assert real field restoration & array-unequip in `god_mode_rollback.rs` (and stop cloning `host` for `CodexState` lookup); fix `pin: json!({"su_do": "p1"})` in `wave7a2_story_quests_prose.rs:514`.

---

### Sub-Lane 5C (`Views / FightCompile`) — `RC05-P2-17` .. `RC05-P2-25`

#### RC05-P2-17 [5C] — `portrait_age_stage` Wrong `100 * (realm + 1)` Lifespan Formula & Cast `base_stage` Ignored
- **Sources (1):** `R4_N13 P2-1`.
- **Locations:** `views/mod.rs:270-358`.
- **Fix Spec (5C):** Compute lifespan from `person.lifespan` / `gd.realms[realm_index].lifespan` (not `100 * (realm + 1)`, which ages R2–R4 cultivators up to 4× too early) and honor cast `base_stage` on authored cast portraits.

#### RC05-P2-18 [5C] — `build_refining_detail` Exposes 578 Uncraftable Unique/Drop Items in `named_forge` Recipes
- **Sources (1):** `R4_N13 P2-2`.
- **Locations:** `views/craft_abode_workshop.rs:157-218`.
- **Fix Spec (5C):** Filter `named_forge` recipe list to exclude `ndef.unique` / non-craftable drop-only items and gate blueprint-required items on `person.known_blueprints`.

#### RC05-P2-19 [5C] — `build_place_detail` Omits `pl.territory` Fallback for `owner_sect_id`
- **Sources (1):** `R4_N13 P2-7`.
- **Locations:** `views/craft_abode_extra.rs:197-205`.
- **Fix Spec (5C):** Fallback `pl.sect_id.or(pl.territory)` (and province `holder_sect_id`) when resolving `owner_sect_id` in `build_place_detail`.

#### RC05-P2-20 [5C] — `build_abode_detail_with_data` Ignores v1 `place.qi["layer1"][person_id]` Built Work Levels
- **Sources (1):** `R4_N13 P2-9`.
- **Locations:** `views/craft_abode.rs:174-247`.
- **Fix Spec (5C):** Read `place.qi["layer1"][person_id]` work levels (in addition to `person.extras["abode_works"]`) so imported v1 abodes display their built Layer-1 works and next-level costs accurately.

#### RC05-P2-21 [5C] — Companion Beast `dtype`/`hooks` & Insect Swarm Overload Trim Parity Gaps
- **Sources (1):** `R4_H13 P2-3`.
- **Locations:** `views/fight_companions.rs:62-172`; `views/fight_compile_gear.rs:30-175`.
- **Fix Spec (5C):** Propagate companion beast `dtype` from `ELEM_TYPE` + family `hooks`, and match v1's insect swarm overload trim order & cap calculation.

#### RC05-P2-22 [5C] — `DaoSideTreeDto` Drops `desc.active` (Dormant Trees Mislabeled Active)
- **Sources (1):** `R4_H13 P2-4`.
- **Locations:** `views/dao.rs:326-334`.
- **Fix Spec (5C):** Populate `active` from `desc.active` on `DaoSideTreeDto` (or expose active flag cleanly) so `SideTreePanel.tsx` distinguishes active vs dormant trees.

#### RC05-P2-23 [5C] — `NewsFeed` Tabs `sects`/`cast`/`eras` Filter Client-Side Post-Pagination
- **Sources (1):** `R4_H13 P2-9`.
- **Locations:** `views/story.rs:140-195`.
- **Fix Spec (5C):** Filter by `category` / `tab` (`"sects"`, `"cast"`, `"eras"`, `"all"`) on the Rust host BEFORE applying `offset`/`limit` pagination so tabs never return sparse/empty pages.

#### RC05-P2-24 [5C] — `WikiIndex` Omits `way.summary`, Truncates Unfiltered Queries to 500, & Forces 13 Full-Corpus Scans
- **Sources (2 -> 1 RC + 1 merged):** `R4_H13 P2-10`, `R4_C04 P2-3`.
- **Locations:** `views/story.rs:340-765`.
- **Fix Spec (5C):** Extract `build_wiki_index` into `views/story_wiki.rs` (keeping `views/story.rs <= 500` LOC): include `way.summary` in `dao_way` `body_markup`, compute and return lightweight `category_counts: BTreeMap<String, u32>` in a single pass (eliminating 13 parallel scans), and honor explicit `limit: None` / large pagination cleanly.

#### RC05-P2-25 [5B] — `worldgen_player.rs` Tags Starting `cong_phap` Manual as `kind: Some("manual")`
- **Sources (1):** `R4_C03 P2-15`.
- **Locations:** `worldgen_player.rs:278`.
- **Fix Spec (5B):** Tag generated starting technique manuals as `kind: Some("cong_phap".to_owned())` matching `items_cong_phap` and v1 `items.manual_from_template`.

---

## P3 Root Causes

### Sub-Lane 5A (`Actions / Host`) — `RC05-P3-01` .. `RC05-P3-05`

- **`RC05-P3-01` [5A]** (`R4_N11 P3-01`): Banned `.unwrap_or_default()` on entity lookup at `actions/refining_talisman.rs:649`. **Fix:** Replace with `let Some(mut cloned) = ctx.db.items.get(iid).cloned() else { return err("not_owned", ...); };`.
- **`RC05-P3-02` [5A]** (`R4_N11 P3-02`): Unclamped negative-to-`usize` cast on `ddef.grade` at `actions/sects_shop.rs:292` and `actions/world_misc.rs:474`. **Fix:** Use `ddef.grade.max(0) as usize`.
- **`RC05-P3-03` [5A]** (`R4_N11 P3-03`): `unequip_item_array` (`actions/turn_cult_equip.rs:130-173`) mutates `person.equip_slots` / `person.equipped` on `not_equipped` error; `rename_beast` (`actions/abode_beasts.rs:110-124`) allows empty/unbounded names. **Fix:** Check presence before mutating in `unequip_item_array`; reject empty beast names and cap to 40 Unicode chars.
- **`RC05-P3-04` [5A]** (`R4_H11 P3-1`): Compiler/Clippy hygiene warnings — unused parens at `actions/refining_talisman.rs:119` (`let tier_mult = (cur_tier.max(0) + 1);`) and redundant bool at `actions/abode_beasts.rs:275`. **Fix:** Remove unused parens and redundant clause.
- **`RC05-P3-05` [5A]** (`R4_H11 P3-4`): Minor action parity notes: `avatar_way_id` stored in `extras` (`actions/dao.rs:645`), `op_blink` missing `require_season_budget` & `already_there` (`actions/world_misc_ops.rs:15-48`), `op_quest_ask_work` missing slot-cap guard (`actions/world_misc_ops.rs:463-500`), `op_open_abode` hardcoded `density: Some(1.15)` (`actions/abode_beasts.rs:341-352`). **Fix:** Add missing budget/same-place/board-cap guards and read terrain density.

### Sub-Lane 5B (`Worldgen / Ticker / Lifecycle / GodMode / Soak / Tests`) — `RC05-P3-06` .. `RC05-P3-15`

- **`RC05-P3-06` [5B]** (`R4_N12 P3-1`, `R4_H12 P2-01` — 2 raw -> 1 RC + 1 merged): Unreachable dead `"utility_talisman:cultivate"` 1.15× boost in `ticker/helpers.rs:164-169` (`VALID_UTILITY_CONTEXTS` only has `breakthrough`/`event`/`travel`). **Fix:** Remove dead `"utility_talisman:cultivate"` branch.
- **`RC05-P3-07` [5B]** (`R4_N12 P3-2`): `worldgen_player.rs` hardcodes `ORIGIN_HOMES_*` instead of reading `gd.world_map_meta.origin_homes`, and `spawn_clan_family` parents lack `linh_can` / `thien_phu`. **Fix:** Read `gd.world_map_meta.origin_homes` and initialize parents' `linh_can`/`thien_phu`.
- **`RC05-P3-08` [5B]** (`R4_N12 P3-3`): `god_mode/seeds.rs` picks first-by-ID sects instead of strength-ranked hegemon/rivals; `op_force_duel` captures checkpoint before validating duel compilation. **Fix:** Sort candidate sects by strength/realm rank and move `capture_checkpoint` after `compile_person_profile_with_env` succeeds.
- **`RC05-P3-09` [5B]** (`R4_N12 P3-5`, `R4_H12 P2-08` — 2 raw -> 1 RC + 1 merged): Hardcoded `abs_s / 4` offset in `ticker/gd_bridge.rs:169-172` diverges from `cur_abs / spy_i64` in `ticker/mod.rs:300` when `spy != 4` (and `god_mode/mod.rs:556`, `ticker/helpers.rs:495`, `soak_runner.rs:254` query `"cultivation_rules"` instead of `"cultivation"`). **Fix:** Pass `spy` into `build_live_ratings_batch` and query `"cultivation"` -> `"seasons_per_year"` consistently.
- **`RC05-P3-10` [5B]** (`R4_H12 P3-02`): Hardcoded realm max `4` across `lifecycle.rs:173`, `ops_world_sects.rs:285`, `helpers_player.rs:187`, `turn_verbs.rs:321` (note `slot_registry()` key fix is in `RC05-P0-16`). **Fix:** Derive `max_realm = gd.realms.len().saturating_sub(1)` with fallback `4`.
- **`RC05-P3-11` [5B]** (`R4_H12 P3-04`): `worldgen_cast_builds.rs:116` hardcodes 6 `thien_phu` fields instead of iterating `gd.thien_phu_defs()` and ignores `build.fields.get("stage")`. **Fix:** Iterate `gd.thien_phu_defs()` and apply `build.fields.get("stage")` when present.
- **`RC05-P3-12` [5B]** (`R4_H12 P3-05`): `worldgen_history.rs:344-415` omits `is_natal`, `tu_vi`, `nickname`, `portrait_path`, and `refresh_power(owner_id)` on authored beasts vs v1 `world_builder.gd:550`. **Fix:** Hydrate all 5 fields on authored beasts.
- **`RC05-P3-13` [5B]** (`R4_H12 P3-07`): `tests/perf_ratchet.rs:73` spawns 5 PowerShell subprocesses on Windows (keep `#![allow(clippy::disallowed_types, clippy::disallowed_methods)]` per `v2_check.py:67-68`); `tests/lifecycle_saves.rs:333` has dead `let _ = Value::Null;`. **Fix:** Remove dead `let _ = Value::Null;` and reduce redundant PowerShell calls in `perf_ratchet.rs`.
- **`RC05-P3-14` [5B]** (`R4_C03 P3-3`): `god_mode::op_set_storyteller_rules` (`ops_world_sects.rs:237-249`) does not persist `"storyteller_overrides"` in `w_world_ledgers`. **Fix:** Persist `host.storyteller_overrides` alongside `"storyteller_preset"` (and clear overrides when switching preset without overrides).
- **`RC05-P3-15` [5B]** (`R4_C03 P3-9`): `exec_mission_turn_verb` (`ticker/turn_verbs.rs:350-375`) drains sect treasury without per-year cap/cooldown/standing check. **Fix:** Enforce seasonal/annual mission limit and sect standing gate before transferring from `Holder::Sect(sid)`.

### Sub-Lane 5C (`Views / FightCompile`) + `host.rs` Comment — `RC05-P3-16` .. `RC05-P3-20`

- **`RC05-P3-16` [5C]** (`R4_N13 P3-1`, `R4_H13 P3-1` — 2 raw -> 1 RC + 1 merged): Unused imports failing `-D warnings` / Clippy CI in `views/dao.rs:24`, `views/fight_companions.rs:7` (`LinhCan`, `StatSheet`), and `views/world.rs:13` (`IdKey`). **Fix:** Remove all 3 unused import lines.
- **`RC05-P3-17` [5C]** (`R4_N13 P3-2`): Dead `extras.get(...)` fallbacks for serde-consumed typed fields (e.g., `views/character_sheet.rs:45, 71`, `views/world_market.rs`). **Fix:** Remove unreachable `extras.get(...)` fallbacks where the typed field consumes the JSON key during deserialization.
- **`RC05-P3-18` [5C]** (`R4_H13 P3-3`): Tooltip `wiki_slug` mismatches in `host_views.rs:610-656` (`province/v*`, `person/p*`, `place/l*`, `stat/*`, `sect/s*` vs `WikiIndex` `sect/{sect.key}`). **Fix:** Emit `sect/{sect.key}` and `None` for entity types absent from `WikiIndex`.
- **`RC05-P3-19` [5C]** (`R4_H13 P3-6`): `views/dao.rs:344-393` fallback emits stale all-zero `all_ranks` maps; `views/lifecycle_codex.rs:104-117` marks every origin unlocked; `host_views.rs` sits at `778/780` LOC. **Fix:** Compute real `all_ranks` in fallback, check origin unlock requirements, and split `host_views_tooltips.rs` out of `host_views.rs`.
- **`RC05-P3-20` [5A]** (`R4_H02 P3-1` `sim-session` item): Stale doc comment at `host.rs:185` says `"drop the 5 event/story tables"` while `release_template_library_duplicates()` clears **8** tables. **Fix:** Update comment to `"8 event/story tables"`.

---

## Sub-Lane Split (5A/5B/5C)

The three implementation sub-lanes have **100% disjoint file ownership** so all 3 can execute in parallel with zero merge conflicts after agreeing on the 5 small `pub(crate)` seams below.

### Sub-Lane 5A — Actions & Host Core
- **Owned Files:** `v2/crates/sim-session/src/{host.rs, host_commands.rs, host_frontend.rs}`, `v2/crates/sim-session/src/actions/*.rs`
- **Root Causes Owned:**
  - **P0 (9):** `RC05-P0-03`, `RC05-P0-04`, `RC05-P0-05`, `RC05-P0-06`, `RC05-P0-07`, `RC05-P0-08`, `RC05-P0-09`, `RC05-P0-10`, `RC05-P0-15`
  - **P1 (23):** `RC05-P1-01` .. `RC05-P1-23`
  - **P2 (6):** `RC05-P2-01` .. `RC05-P2-06`
  - **P3 (6):** `RC05-P3-01` .. `RC05-P3-05`, `RC05-P3-20`
- **LOC Budget Splits Required (`<= 780` LOC hard cap):**
  - `actions/refining_talisman.rs` (currently **770 LOC**): extract `sealing_job` & `multi_job` ops into `actions/refining_sealing.rs` (`~250` LOC), leaving `refining_talisman.rs <= 560` LOC.
  - `actions/abode_beasts.rs` (currently **681 LOC**): extract `op_formation_build` & `op_fund_building` into `actions/abode_formations.rs` (`~240` LOC), keeping both `<= 550` LOC.
  - Watch `actions/refining.rs` (743), `actions/dao.rs` (718), `actions/world_misc.rs` (716) — extract helper submodule if any edit pushes past 750 LOC.
- **Cross-Lane Seams Exported by 5A:**
  - `SimHost::reset_transient_host_state(&mut self)` (`pub(crate)` in `host.rs`, called by 5B `lifecycle::handle_new_game`).
  - `actions/observer.rs::VALID_STORYTELLER_PRESETS` + `normalize_storyteller_preset(&str) -> Option<&'static str>` (`pub(crate)`, called by 5B `god_mode::op_set_storyteller_rules`).
  - `host.rs::Drop` calls `crate::lifecycle::clear_slots_for_host(self.host_uid)` (exported by 5B).

### Sub-Lane 5B — Worldgen, Ticker, Lifecycle, God Mode, Soak & Tests
- **Owned Files:** `v2/crates/sim-session/src/{lifecycle.rs, worldgen*.rs, soak_runner*.rs, step_replay.rs}`, `v2/crates/sim-session/src/ticker/*.rs`, `v2/crates/sim-session/src/god_mode/*.rs`, `v2/crates/sim-session/tests/*.rs`
- **Root Causes Owned:**
  - **P0 (6):** `RC05-P0-02`, `RC05-P0-11`, `RC05-P0-12`, `RC05-P0-13`, `RC05-P0-14`, `RC05-P0-16`
  - **P1 (16):** `RC05-P1-24` .. `RC05-P1-39`
  - **P2 (11):** `RC05-P2-07` .. `RC05-P2-16`, `RC05-P2-25`
  - **P3 (10):** `RC05-P3-06` .. `RC05-P3-15`
- **LOC & Hygiene Splits Required (`<= 780` LOC hard cap, LF only):**
  - `tests/action_vectors_oracle.rs` (currently **1,005 LOC**): split mapper into `tests/common/action_vectors_map.rs` (`~560` LOC) + runner `tests/action_vectors_oracle.rs` (`~440` LOC).
  - `src/step_replay.rs`: normalize **405 CRLF -> LF**.
  - Watch `worldgen_cast_builds.rs` (650), `soak_runner_metrics.rs` (654), `god_mode/ops_npc.rs` (627), `soak_runner.rs` (623) — keep all `<= 750` LOC.
- **Cross-Lane Seams Exported by 5B:**
  - `lifecycle::clear_slots_for_host(host_uid: u64)` (`pub(crate)` in `lifecycle.rs`, called by 5A `SimHost::drop`).
  - `lifecycle::handle_end_playthrough` (`pub(crate)`, called by 5A `WorldMiscOp("end_playthrough"|"retire_peacefully")`).
  - `god_mode/ops_npc.rs:475` and `soak_runner_ratings.rs:115` switch to `get_or_compile_combat_env_arc` (already exported by 5C).

### Sub-Lane 5C — Views & Fight Compile
- **Owned Files:** `v2/crates/sim-session/src/{host_views.rs, host_dispatch.rs}`, `v2/crates/sim-session/src/views/*.rs`
- **Root Causes Owned:**
  - **P0 (4):** `RC05-P0-01`, `RC05-P0-17`, `RC05-P0-18`, `RC05-P0-19`
  - **P1 (14):** `RC05-P1-40` .. `RC05-P1-53`
  - **P2 (8):** `RC05-P2-17` .. `RC05-P2-24`
  - **P3 (4):** `RC05-P3-16` .. `RC05-P3-19`
- **LOC Budget Splits Required (`<= 780` LOC hard cap):**
  - `src/host_views.rs` (currently **778 LOC**, 2 lines headroom!): extract `build_tooltip_with_data` & `tip_view` into `src/host_views_tooltips.rs` (`~220` LOC), leaving `host_views.rs <= 580` LOC.
  - `src/views/fight_compile.rs` (currently **767 LOC**): extract `side_tree_item_mods`, combat talismans/PB/pill belt, `npc_power_mult`, and `has_worn_gear` helpers into `src/views/fight_compile_loadout.rs` (`~260` LOC), leaving `fight_compile.rs <= 620` LOC.
  - `src/views/story.rs` (currently **765 LOC**): extract `build_wiki_index` + `category_counts` into `src/views/story_wiki.rs` (`~430` LOC), leaving `views/story.rs <= 380` LOC.
  - Watch `src/views/character.rs` (735 LOC) — keep edits compact (`<= 750` LOC).

### Recommended Execution & Verification Order
1. **Wave 1 (Unblock Build — parallel 5B + 5C):** Land `RC05-P0-01` (5C), `RC05-P0-02` (5B), `RC05-P3-16` (5C unused imports), and `RC05-P0-16` (5B test/clippy fixes) first so `cargo clippy --workspace --all-targets -- -D warnings` and `cargo test -p sim-session` go green.
2. **Wave 2 (Parallel P0+P1 Core Fixes across 5A, 5B, 5C):** Execute 5A, 5B, and 5C in parallel against disjoint file sets with the 5 seams frozen.
3. **Wave 3 (P2+P3 Polish, LOC/LF Split, & Regression Suite):** Land P2/P3 parity fixes, verify every `.rs` file in `sim-session/{src,tests}` is `<= 780` LOC with 0 CRLF, and run full `cargo test -p sim-session` + `action_vectors_oracle` + `god_mode_rollback` + `soak_35_checks` + `perf_ratchet --release`.

---

## Rejected False Positives

| FP ID | Source Finding | Claimed Issue | Code / Data Proof of Rejection |
|---|---|---|---|
| **FP-01** | `R4_C04 P1-10` | `MeditateHeartDemon` returns stale pre-step `state_hash` in `ActionAck` (`host_commands.rs:167-186`) | **Already fixed in code.** `host_commands.rs:169` calls `self.step_with_observer(false, "", None)` (which calls `self.recompute_sim_hash()` at `host.rs:373`), and `host_commands.rs:171-185` explicitly reconstructs `Reply::ActionAck` with fresh `state_hash: U64Str::from_u64(self.sim_hash())`. |
| **FP-02** | `R4_C04 P3-7` (`sim-session` part) | `views/craft_abode.rs:219-247` risks duplicate `work_id` React keys by appending `crafting_formations.formations` after `map_works` | **Zero overlap in live data.** Verified against live `assets/data/map_works.json` (11 keys: `beast_pen`, `earth_fire_furnace`, `focus_array`, `private_spring`, `qi_channel`, `sect_array`, `spirit_grove`, `talisman_altar`, `tended_abode`, `vein_dressing`, `worked_mine`) and `assets/data/crafting_formations.json` (12 IDs: `tu_linh`..`ngu_hanh_dinh`): intersection is **empty (`∅`)**. |
| **FP-03** | `R4_H11 P3-2` | LOC headroom watch (`<= 780` gate passes for all 27 files in scope) | **Not a defect.** Informational pass report confirming 0/27 files in 5A scope exceed the 780-line ceiling (`refining_talisman.rs` is 770 LOC; split proactively in 5A's LOC plan above). |
| **FP-04** | `R4_H13 P3-2` | Cap #1 `atk`+`def` parity quirk (`fight_compile_gear.rs:251-258`) & destroyed item exclusion (`fight_compile.rs:486-494`) | **Confirmed v1 parity / intentional safety.** Applies Cap #1 `attack_pct` to `mult` matching v1 `combat_power.gd:529-534` verbatim; excluding destroyed items from `base_counts` prevents counting destroyed gear. |

> **Out-of-crate note (excluded from `RAW_INPUT`):** `R4_H12 P3-08` explicitly documents issues *outside* `sim-session` (`sim-story/src/events/{effects_apply.rs,resolver.rs}`, `sim-story/src/quests/service.rs`, `sim-story/src/scripted/`, `sim-world/src/sects/members.rs`) and belongs to `RC_03`/`RC_04`.
