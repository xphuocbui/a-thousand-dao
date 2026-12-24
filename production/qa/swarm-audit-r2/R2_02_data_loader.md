# R2-02 — `sim-data` 88 JSONs, downstream field use and the 85-file client load

- **Auditor:** Round 2 adversarial hunter R2-02 (read-only), 2026-12-24
- **Tree:** `main` at `57d19570b` plus the uncommitted Wave 8 work, read around 19:00
- **Path short forms:** `crates/` = `v2/crates/`; `v1:` = `my-game-oracle/src/gameplay/`

## Verdict

| Question | Answer |
|---|---|
| Does the 85-file client load give a full world? | **Yes**, in the packed desktop addon and in the WASM package run under Node. Not run in a real browser. |
| Did `release_template_library_duplicates()` wipe data that is still needed? | **No regression found.** Every current reader uses `TemplateLibrary` or falls back to `CachedStoryData`. |
| Are the six F2 P0 fixes right? | **Five reach their consumer.** `host_dao` is parsed correctly but nothing reads it (P2: no v1 gameplay reader found either). |
| Are the F2 P1 fixes right? | **Parsed, but several stop there.** The new fields have no reader, so the game behaves as before. |
| New serious bugs? | **3 P0**, all in the step from parsed event data to running events. |

| Severity | Count |
|---|---:|
| P0 | 3 |
| P1 | 14 |
| P2 | 13 |

### How it was checked

- Script comparison of all 85 active JSONs with the Rust accessors, and of the `Def` fields with their readers in the five sim crates. The reader check matches on names, so it can miss a field that shares its name with another.
- Live runs of already-built binaries: packed desktop `napi-sim.node` (built 18:24) and `edge/sim-wasm/pkg` (built 18:55, newer than every crate source).
- A 24-season observer run in that WASM package. To repeat it: `load_game_data_files` with the 85 files, `new_game` (seed 11, `observer_start: true`), 24 x `pass_season` (`observer_only: true`), `save_snapshot`. Then LZ4-decode the `TTD2` body and count `npc_event`, `ev_cd_`, `ev_life_` and `ev_once_`.
- **No cargo build or test was run**, because it would write outside the one permitted path.

---

## P0

### P0-1 Event cooldowns and once-only limits are always off

- **Where:** `crates/sim-story/src/events/convert.rs:174-189`. `convert_event_template` reads `cooldown_seasons`, `once_per_life`, `once` and `once_per_world` from `t.extra_requires`.
- **Why it fails:** the parser never puts them there. `crates/sim-data/src/ingest_story.rs:421-431` copies only nine `requires_*` keys into `extra_requires`. The four limits go to typed fields at `ingest_story.rs:448-451`, which nothing reads. Every converted template gets `0` / `false`.
- **Data affected:** `events_templates.json`: 172 of 224 have a cooldown, 7 `once_per_life`, 5 `once`. `events_hooks.json`: 768 of 915 have a cooldown, 454 `once_per_life`, 4 `once_per_world` (masked today by P0-3).
- **Live proof:** after 24 seasons the save held 25 `npc_event` records, 22 of them from templates with a limit. It held **zero** `ev_cd_`, `ev_life_` or `ev_once_` flags. A `once` template and several 12-14 season cooldowns should have left flags.
- **v1:** `v1:events/event_store.gd:289-326` enforces all four, and uses `pacing.default_cooldown_seasons` (8) when the key is absent. v2 never reads that default.
- **Fix:**
  1. `ingest_story.rs:448`: parse `cooldown_seasons` with `opt_opt_i32`, and make `defs_story.rs:96` an `Option<i32>`. `opt_i32` turns "absent" into 0 and loses the default.
  2. `convert.rs:174-189`: use `t.cooldown_seasons.map_or(default_cd, i64::from)`, `t.once_per_life || t.once` and `t.once_per_world`. Take `default_cd` from `events_budgets.pacing.default_cooldown_seasons`.
  3. Test: convert the real JSON and assert the counts above, then fire one `once` template twice and assert the second is refused.

### P0-2 NPCs draw player-only, hook-only and gated events

- **Where:** `crates/sim-story/src/events/validator.rs:355`:
  `e.weight > 0.0 && (e.npc_capable || e.source_domain == "events_templates")`
- **Why it fails:** every template from `events_templates.json` has that domain, so the `npc_capable` test does nothing. The pool is all 224 templates in the file; only 24 of them are `npc_capable: true`.
- **Second cause:** `convert.rs:44-49` puts all 224 into `pulse_events`, including the 8 with `kind: "hook"` (5 `on_talk`, 3 `interaction`). They are never registered as hooks, and they can fire as random pulses for the player too (`pulse.rs:138`).
- **Live proof (same run):** of 25 NPC events, **3** came from `npc_capable: true` templates, 12 from `false`, 7 from pulse templates without the key, and 3 were hook-kind (`threat_ambush`, `on_talk_spared_rival`, `on_talk_thoi_khinh_hong_retreat`). Four were `co_duyen_*` events that v1 never gives NPCs, because they need an edge or a bottleneck.
- **v1:** `v1:events/event_template_source.gd:472-489` keeps only `npc_capable` pulse templates; `:640-670` then filters by place, sect, realm, edge, bottleneck and past ties. `pulse_templates` (`:445-455`) also takes the hookless pulse records in `events_hooks.json`: 40 of them, 6 `npc_capable`. v2 puts those in `hook_events`, where no pulse can reach them.
- **Fix:**
  1. `validator.rs:355`: `e.weight > 0.0 && e.npc_capable`.
  2. `convert.rs:37-49`: route **both** files the same way. A template with a `hook` goes to `register_hook` and `hook_events`; one with no hook and `kind == "pulse"` goes to `pulse_events`; the 5 `followup_only` ones stay findable by id only.
  3. Test with real data: `pulse_events` has 256 entries (216 + 40) and the NPC pool has 30 (24 + 6), as in v1.
  4. Apply together with P1-1, or the remaining gates still leak.

### P0-3 The events in `events_hooks.json` never fire in play

- **Where:** `raise_hook` (`crates/sim-story/src/events/pulse.rs:169`) has **no callers**. A search of `v2/crates` and `v2/edge`, tests included, finds only the definition and the re-export at `events/mod.rs:31`. Proof: `grep -rnE 'raise_hook|hook_events|\.templates\.hooks' --include=*.rs v2/crates v2/edge`. A search for the hook names (`"on_arrive"`, `"on_fight_end"`, `"on_join_sect"` and the rest) finds only a test.
- **Effect:** none of these fire in play: `on_arrive` 284, `on_discover` 102, `on_fight_end` 71, `on_breakthrough` 59, `on_tribulation_end` 49, `on_secret_realm` 47, `on_talk` 46, `on_season_start` 45, `on_travel_stretch` 43, `on_year_start` 31, `on_realm_enter` 24, `on_rank_change` 19, `on_known_death` 19, `on_join_sect` 17, `on_leave_sect` 14. The only other use found is God Mode `trigger_event` (`crates/sim-session/src/god_mode/ops_world.rs:87`). The other 45 of the 915 have no `hook` value: 40 are pulses lost through P0-2, 5 are follow-ups.
- **v1:** `v1:session/game_session.gd:1228` and `:3063`, `v1:events/event_engine.gd:987`.
- **Fix:** call `raise_hook` from the matching action and ticker points in `sim-session` (arrive, talk, fight end, breakthrough, join/leave sect, season and year start, and so on). Store the result with `store_pending_event`, respecting `has_pending_event_in_world` and the season cap of 2. Fix P0-1 first, or these events will repeat without limit.
- **Ownership:** this belongs to the story/session lane as much as to data loading.

---

## P1

### P1-1 Event gates parsed but never checked
- **No reader in v2:** `requires_capped`, `requires_deserted_or_hostile`, `requires_bottleneck`, `requires_edge`, `requires_npc_flags`, `requires_past_ties`, `requires_sect`, `requires_tam_ma`. The ninth, `requires_dao_lu_eligible`, is read only as an "offers Đạo lữ" marker (`convert.rs:168-173`).
- **Also ignored:** event `place_kinds` (`defs_story.rs:106`), which limits 199 of 224 pulse and 526 of 915 hook templates to certain places. `requires_realm_min` only changes a weight (`engine.rs:84-96`) and never blocks.
- **Effect:** "bottleneck" and "past-life" events can reach anyone, anywhere.
- **v1:** `event_template_source.gd:1023-1064`, `:1113`; `event_engine.gd:1738`.
- **Fix:** carry these fields on the runtime `EventTemplate`, and check them in `template_eligible` (`pulse.rs:259`) and in the NPC filter (`validator.rs:392`).

### P1-2 Event `weight_mods`, `build_piece` and `empty_text` dropped
- `weight_mods` (301 hook and 2 pulse templates) is parsed at `ingest_story.rs:447`. `build_piece` (36 outcomes) and `empty_text` (4) are parsed at `:513-514`. `convert_outcome` (`convert.rs:321-326`) copies only `text` and `effects`; `convert_event_template` skips `weight_mods`.
- **Effect:** all 36 outcomes grant no build piece (none of them also lists one in `effects`). H01 P1-6 is therefore only half fixed.
- **v1:** `event_conditions.gd:525`; `event_resolver.gd:864-877`.
- **Fix:** in `convert_outcome`, append a `build_piece` effect when the field is present and no such effect exists, and carry `empty_text`. Multiply the weight by each `weight_mods` entry whose conditions hold.

### P1-3 `fallback_actor` is a list but is parsed as a string
- **Where:** `ingest_story.rs:246` (`opt_str`), `defs_story.rs:230` (`String`). In `world_scripted_events.json` it is a list in all 25 events that have it, so the value is always `""`. New find; not in H01.
- **Effect:** when a required actor is dead, `scripted/mod.rs:156-161` marks the event skipped for good. v1 substitutes a disciple, successor, widow or elder.
- **v1:** `world/scripted_world_events.gd:259-272`, `:443-530`.
- **Fix:** use `Vec<String>` and accept a string or a list. In `resolve_required_actors` (`scripted/mod.rs:291`), try each role in order before returning `MissingOrDead`.

### P1-4 Dialogue ignores `exclude_cast_keys`
- **Where:** the `world_flag_lines` filter at `crates/sim-rules/src/text/bilingual.rs:450-471` checks verbs, results, tones, sects, regions and flags, but not `exclude_cast_keys`. The only references are the definition, the parser and a parity test.
- **Effect:** 202 lines can be spoken by the character they exclude. H01 P1-7 is only half fixed.
- **v1:** `interaction/dialogue_voice.gd:1038-1060`.
- **Fix:** add `speaker_cast_key` to `DialogueRenderReq` and drop lines whose list contains it.

### P1-5 Courtship stage conditions dropped
- **Where:** `crates/sim-story/src/cast_life/arrivals.rs:207-226` keeps only the earliest year and the stage count. The live tick then advances on a flat 45% roll (`:494`).
- **Dropped across 36 stages:** `requires_flags` (29), `min_seasons_since_prev` (24), `min_friend` (12), `requires_any_flags` (1), plus each later stage's own year and its branches.
- **Effect:** a multi-stage arc can finish in a few seasons without its story conditions.
- **v1:** `world/cast_life_engine.gd:935-985`.
- **Fix:** keep the stage list in `CourtshipArcDef`, store `last_season` beside `stage`, and check the conditions before the roll.

### P1-6 Quest stages accept any item
- **Where:** `crates/sim-story/src/quests/service.rs:311-315`: at the quest's place, "deliver" passes if the player owns anything at all. "craft" (`:324`) passes on any pill, artifact or talisman already owned.
- **Unread fields:** `item_class` (136 stages), `quality_min` (84), `deliver_share` (47), `place_slot` (853), `if_target_lost` (853), `amount_share` (305 outcomes), `fact_kinds` (225 templates).
- **v1:** `quests/quest_service.gd:611-627` checks owner, class, unique item and quality.
- **Fix:** store each stage's `item_class` and `quality_min` on the quest record and match an owned item against both. Resolve `place_slot` per stage.

### P1-7 Achievements ignore One Life and tribulation rules
- **Where:** `evaluate_achievements` (`crates/sim-session/src/ticker/helpers_cycles.rs:161-222`) and the codex `achievement_unlocked` (`views/lifecycle_codex.rs:214`). Neither reads `one_life` or `requires_tribulation` (`defs_meta.rs:207-209`).
- **Effect:** the four `one_life_*` badges have plain realm conditions, so an ordinary playthrough earns them. H01 P1-11 is only half fixed.
- **Also:** the persistent evaluator handles 3 of the 13 condition types in the JSON (`realm`, `bien_di`, `age`); its `nodes` branch matches none. The other 10, including all 19 `milestone` entries, fall to `_ => false` at `:210` and are never saved by it.
- **v1:** `meta/achievements.gd:46-83`.
- **Fix:** add both eligibility checks to one shared function, and have the ticker and codex call it.

### P1-8 An incomplete load succeeds, then New Game gives a stub world
- **Where:** `crates/sim-data/src/registry.rs:323-338` loads whatever is present. `host_commands.rs:308-322` acknowledges any count. `worldgen.rs:66-72` falls back to a stub if a core table is empty.
- **Live proof (WASM):** without `world_continent.json` or `world_history.json`, the load replied "loaded 84 JSON stem(s)" and New Game returned 16 people, 2 sects and 4 provinces with no error. Without `economy.json`, the world hash was unchanged and hardcoded values were used silently.
- **Reach:** the web client fetches all 85 and throws on an HTTP error, so ordinary play is safe. A packaging or data mistake would go unnoticed.
- **Fix:** list the missing required stems in `GameData::load` and return an error from both host load paths. Return an error instead of the stub when `active_file_count() > 0`. Compare the reply's count with `SHARED_CORE_DATA_FILES.length` after `shared_session.ts:339`.

### P1-9 The browser smoke never runs New Game in a browser
- **Where:** `v2/apps/web/scripts/smoke_3browser_wasm.mjs`. The 5,000 / 50 / 705 check runs only in native `sim-cli` (`computeNewGameReference`, `:138-202`, called at `:719`). Browsers import the Y200 save and pass seasons. If the data wait expires (`:481-482`), the run does not fail for that reason.
- **Fix:** in each browser, send `new_game` through the page's client, then assert the three counts, `active_json_count >= 85` and the native hash. Fail when `coreDataResponses < coreFileCount` at the deadline.

### P1-10 Continent map fields parsed but not shown
- `world_continent.routes` (`defs_domain.rs:297`), `features` and `feature_bits*` have no reader. H01 P1-3 is only half fixed.
- **Effect:** named routes and map features are missing from the v2 map views.
- **v1:** `session/game_query.gd:1197` (feature bits), `:1943` (routes); `session/query_market.gd:1171-1172` (features).
- **Fix:** add them to the map and place views in `sim-session/src/views/world.rs`.

### P1-11 Herb climate, travel terrain and pill-belt values ignored
- **Herbs:** `temp_ideal`, `temp_tol`, `rain_ideal`, `rain_tol` (`defs_items.rs:162-168`, 28 herbs). v1: `world/herb_fit.gd`.
- **Travel:** `biome_cost` and `mode_factor` (`defs_meta.rs:48-50`). v1: `world/travel_grid.gd:181`. v2's `travel_speed_params` (`ticker/turn_verbs.rs:506`) reads only speed, hazard and drain.
- **Pills:** `combat_belt` (`defs_items.rs:242`, 12 recipes). v1: `combat/fight/fighter_compiler.gd:433`.
- **Fix:** apply the herb fit in the growth step, the terrain cost in the travel step, and pass `combat_belt` to the fighter compiler.

### P1-12 Nothing tests the release path, or that parsed values reach the running game
- `release_template_library_duplicates` is called only at `host.rs:177`, and only if the host is the sole owner of the data. No test names it.
- `full_85_stems_parity.rs` checks parsed values only. That is how P0-1 and most of the P1 items above passed.
- **Fix:** add a `sim-session` test that loads through `load_game_data_files`, asserts the eight tables are empty, then runs New Game, talk, a scripted event and God Mode `trigger_event`. For each field fixed in F2, assert on the runtime template or the behaviour, not on the `Def`.

### P1-13 Late cast arrivals lose stage, gender, rank and romance setting
- **Where:** `crates/sim-story/src/cast_life/arrivals.rs:147-169` reads `stage`, `gender`, `romanceable` and `rank` from `a.fields`. The parser removes those keys from `fields` (`ingest_story.rs:267-279`) and stores them in typed fields (`:285-291`). Same mistake as P0-1. New find; not in H01.
- **Effect on the 16 timed arrivals:** all arrive with no gender and at stage 0 (11 should be higher), 13 lose their sect rank, and the 4 marked not romanceable arrive open to romance.
- **v1:** `world/cast_life_engine.gd:657-698`.
- **Fix:** read `a.stage`, `a.gender`, `a.romanceable` and `a.rank`. Test one arrival from the real data.

### P1-14 Two readers expect a different JSON key or shape
- **Insects:** `actions/beasts_colonies.rs:95-102` reads `creatures_linh_trung.species` as a list, but it is an object with 8 species. Every hatched colony gets the id `spirit_insect`, which does not exist in the data. **Fix:** take the species id from the egg item and look it up in the map.
- **Refining:** `actions/refining.rs:352-374` reads `min_skill_by_tier`, which is not in `crafting_refining.json`; the keys are `min_level` and `blueprint_min_level`. The fallback happens to match `min_level` for custom work, but named artifacts use `tier x 2 + grade` instead of v1's higher of the two tables (`crafting/refinery.gd:770-776`). **Fix:** read both real keys and use v1's rule.

---

## P2

1. `host_dao` / `host_dao_list` (`defs_combat.rs:190-192`): fixed parse, 0 readers. The v1 references found (`dao/dao_way.gd:1041`, `:4148`) build and validate Dao Way nodes, not `combat_effects.json`.
2. Whole `GameData` tables with no reader: `active_files`, `cast_ratings`, `cast_ratings_count`, `clans`, `combat_reference_fighters`, `dao_prep_choices`, `glossary_meta`, `history_people_count`, `l10n_config`, `land_element_means`, `npc_relationships`, `presentation`, `session_advisor`, `vfx_archetypes`, `world_map_config`. v1 does use `session_advisor` and `cast_ratings`.
3. Hardcoded copies that match the JSON today but will not follow edits: `ORIGIN_HOMES_*` (`worldgen_player.rs:12`), `TiesConfig::default()` (`ties_ops.rs:46`), capability rivals 16/17 (`tree.rs:646`).
4. `items_sets.stories` is parsed but unread.
5. History `tier_str` and `famous_label` are parsed but unread; `worldgen_history.rs:537-542` stores the number and the boolean. The news rule itself is fixed.
6. `items_named` has one entry with `npc: false`, still parsed as a string. Carried over from H01.
7. Metadata still dropped: `cast_ratings.world_data_version`, `dao.baseline`, `world_place_lore.status`, `npc_emergent_arcs.version`.
8. Effect counters: `start` (2 non-zero), `dur` (13) and `decay` (1) are not forwarded by `sim-combat/src/compiler/library_load.rs`. v1 does not forward them either (`native_pack.gd:708-715`), so this matches v1.
9. `attach_game_data` (`host.rs:158`) does not reset `ticker_rt.caches_initialized` (`ticker/mod.rs:142`). A second data load on the same host would keep old caches.
10. Released `events_hooks.hooks` (16 entries) and `events_templates.random_event_chance` are not kept in `TemplateLibrary`. Nothing reads them today, but P0-3 may need the first and v1 uses the second (`event_engine.gd:102`).
11. Place `black_market*` fields (`defs.rs:405-415`, 3 places) are unread. v1's map takes this text from `economy.json` `black_markets.hubs` instead (`query_market.gd:1072-1085`).
12. `StoryStageDef.wait_seasons` (669 of 1,112 stages) is not carried into the runtime `StoryStage`. No v1 runtime reader was found either.
13. `ticker/helpers.rs:564` looks for section `cultivation_rules`, but the JSON section is `cultivation`. The fallback of 4 seasons per year equals the JSON value today. New beasts are always named "Spirit Beast", because `creatures_linh_thu.json` has no `species` key (`beasts_colonies.rs:126-133`).

---

## What passed

### Client load

| Check | Result |
|---|---|
| `SHARED_CORE_DATA_FILES` | 85 names, 85 unique, all on disk. The only files left out are the 3 excluded ones. |
| Packed desktop addon, New Game seed 11 | 5,050 living, 61 sects, 705 provinces, 1,494 places, 535 items, 2,546 ties, 1,011 events |
| WASM package under Node, same seed | Same counts and the same state hash, `12371350472062782174` |
| Desktop after 8 seasons | 5,052 living, money gap 5.5e-9 |
| Second New Game on one host | Full world |
| Packed JSON files | Byte-identical to the repo |

### F2 P0 fixes at the consumer

| H01 item | Status | Consumer |
|---|---|---|
| P0-1 set bonuses | Fixed | `sim-rules/src/items/sets.rs:89` |
| P0-2 common wards | Fixed | `sim-session/src/views/fight_compile.rs:553` |
| P0-3 `host_dao` | Parsed, unread | none |
| P0-4 opposed traits | Fixed | `sim-rules/src/character/traits.rs:221` |
| P0-5 history tier / famous | Fixed | `sim-session/src/worldgen_history.rs:537` |
| P0-6 `sub_b_v` | Fixed | `sim-story/src/interaction/verbs.rs:167-172` |

`items_cong_phap.passives` (256 of 272 templates) and `effects` (35) both reach fights: copied at `sim-session/src/actions/turn_cult_trib.rs:454-468`, read in `views/fight_compile.rs:447-470`. `dao_do_capabilities` incompatibility (H01 P1-8) behaves correctly through the hardcoded pair in P2 item 3.

## Not verified

- New Game inside a real browser (see P1-9).
- `quest_rules` is now read, but by a name match 63 of the 79 keys v1 uses never appear in v2. Similar gaps show for `economy`, `great_projects`, `sects_members`, `creatures_*` and `npc_agency`. These are leads, not findings.
- Combat checks in events (454 choices): `mercy_allowed`, `no_heal` and `evade` are dropped by `convert_check` (`convert.rs:285`), and `base_prob` (`:299`) is in no JSON, so it is always 0.55. How far the results differ from v1 was not measured.
- JSON keys read with more than one type inside the same file.
- **Stale builds:** `target/release/sim-cli.exe` (18:27), the packed desktop addon (18:24) and `apps/web/dist` WASM (18:27) predate source edits made at 18:47-18:50. Rebuild them before relying on their results.

## Suggested fix order

1. P0-1, then P0-2 with P1-1, then P0-3.
2. P1-13 (a four-line fix), then P1-2 to P1-7 and P1-14.
3. P1-8, P1-9 and P1-12, so the same kind of gap is caught next time.
