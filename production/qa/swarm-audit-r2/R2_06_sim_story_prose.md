# R2-06: `sim-story`, quests, prose, succession and wiki — check of Wave 8 F5

**Date:** 2026-12-24. **Tree:** HEAD `57d19570b` plus the uncommitted Wave 8 work. All v2 line numbers are working-tree lines and may drift as others edit.
**v1 paths** are under `my-game-oracle/src/gameplay/`. v2 paths are under `v2/crates/` unless they start with `apps/`.

**Verdict: F5 is not complete.** The Rust helpers are mostly sound, but several are never called or never reach the player. Events are still invisible, most quests still cannot be finished, and heirs still cannot be paid for.

## 1. Answers to the brief

| Question | Answer |
|---|---|
| Does the ticker mirror `extras["pending_event"]` into the session? | **No.** Players see no events (P0-A). LIVE |
| Does `is_empty_pending_event` stop `{}` from blocking? | **Only in `resolve_event_choice` and `choose_mercy`.** Six other guards still use `.is_null()` (P1-1). CODE |
| Does `match_choice_index` resolve every choice? | **Yes**, from reading the code. |
| Do perks work between Rust and the UI? | **No.** The view never expands `options`, and the UI disables the button (P1-2). CODE |
| Do `spare`/`rob`/`execute` work? | **The command path does.** Nothing raises a mercy prompt after a fight, and the prompt names the wrong person (P1-2). CODE |
| Do all 154 cast-life scenarios run? | **No.** The ticker reaches them now, but 45 can never match (P1-12). CODE |
| Are the scripted-event schemas right? | `region_qi_shift` (named-region scope), `sect_relations` and `sect_war_start` keys: **yes**. `sect_war_end`: runs, ignores two fields. `market_shock`: parsed, then **does nothing** (P1-8). |
| Is the travel teleport gone? | **Yes.** A new fault re-routes people already on the road (P1-17). |
| Do `secret_realm` and `beast_tide` expire cleanly? | **Yes**, apart from a small danger drift above 9 (P2). |
| Can quests be completed with real objective checks? | **No** for 216 of 225 templates (P0-B). LIVE |
| Are raw `coloc_*` keys gone? | **Yes.** None in 3,046 news rows. LIVE |
| Is EN/VI/ZH text clean? | **No** (P1-5, P1-13, P1-20, P1-21). LIVE |
| Does `succeed_life_cmd` enforce Karma, tax, heir and heirloom rules? | **It enforces them, but Karma is never earned**, so only a realm-0 heir is affordable (P0-C). CODE |
| Does the wiki serve all 15,779 entries? | It holds **17,002**. Category filters return everything; unfiltered browsing stops at 500 (P1-22). LIVE |

## 2. Method and limits

- Labels: **LIVE** = seen in a fresh build of this tree. **CODE** = shown by reading or searching the code or data. **SPECULATIVE** = not proven.
- I built `sim-cli` with a target folder outside the repo and drove `sim-cli post --seed 11` with JSON commands, preset `standard`, for up to 200 seasons.
- The host reads the language from `settings.locale` (`sim-session/src/host_commands.rs:142`, `host_dispatch.rs:266`) and **ignores the `locale` sent with each request**. Language results below were taken after `update_settings`.
- The `zh_CN` overlay files were not loaded in my runs (project rule), so ZH results only show what the code does without them.
- **Not run:** the cargo test suites, clippy and the UI itself. F5's claimed 23/23, 3/3 and clean clippy are not confirmed here. UI findings come from reading the source.
- `sim-story/tests/wave8_f5_story_parity.rs` uses small hand-made records, so it misses the real-data shape faults below.

## 3. F5's four follow-ups

| # | Follow-up | State |
|---|---|---|
| 1 | Mirror `pending_event` in the ticker | **Not done.** No `pending_event` in `sim-session/src/ticker/mod.rs` (step at `:598-603`). |
| 2 | Replace the `.is_null()` guards | **Not done.** Six remain (P1-1). |
| 3 | Fix the mercy and perk views | **Not done.** `sim-session/src/views/lifecycle.rs:462-495`. |
| 4 | Route `quest_ask_work` through `ask_work` | **Done wrongly.** It throws the offer away and reports "accepted" (P1-3). LIVE |

## 4. P0

### P0-A. Players never see an event (LIVE)
- **Proof:** `deliver_player_event` writes only to `db.world.extras["pending_event"]` (`sim-story/src/events/pulse.rs:219-256`, `:246`). The modal view and all blockers read `session.pending_event`. The only code that copies it across is inside the resolve command (`sim-session/src/actions/story.rs:32-46`).
- **Seen:** 120 seasons, 120 times no prompt and no block. Then `resolve_event_choice` with an empty event ID **succeeded**, so an event had been waiting unseen.
- **Knock-on:** once one event is stored, `has_pending_event_in_world` (`pulse.rs:240`) stops every later queue drain and pulse.
- **Fix:** in the session code that calls `run_world_ticker_steps`, after it returns and before `detect_blocker`: if `is_empty_pending_event(&session.pending_event)`, copy `extras["pending_event"]["event"]` into the session. Do the same on save load. Test: pass seasons until `pending_modal` shows an event, submit each choice ID it lists, then check that a later event arrives.

### P0-B. 216 of 225 quest templates cannot be finished (LIVE)
- **Proof:** `deliver_quest` needs `stage >= total_stages` (`sim-story/src/quests/service.rs:354-396`). `event` and `mission` stages pass only if a flag is set (`:270-331`), and the only writer, `mark_quest_stage_progress` (`:335`), is called **only from tests**. Those stages occur 269 and 133 times.
- The UI sends only accept, deliver and abandon (`apps/web/src/ui/windows/quests/route.tsx:84, 274-299`), never `advance`. So even the 9 templates with no `event`, `mission` or `reach` stage cannot progress from the UI.
- **Seen:** three accepted quests answered `quest_incomplete` to deliver and `objective_not_met` to advance. `objective` is empty in the view.
- **Checks that are too weak:** `visit` tests the place that offered the quest, not a target. `deliver` accepts any owned item and takes nothing. `craft` accepts any pill, artifact or talisman already owned.
- **Fix:** store each stage's target, item and count on the quest at accept. Call `mark_quest_stage_progress` from arrival, greeting, item hand-in, fight win, event resolution and mission completion, then advance automatically. Consume delivered items. v1: `quests/quest_service.gd:512, 539, 592, 656`.

### P0-C. Karma is never earned (CODE)
- **Proof:** in the Rust crates `.karma` appears only where it is spent (`sim-session/src/actions/story.rs:696-702`) and in save code (`save_sparse.rs:98, 191`). v1 adds it on death: `session/session_succession.gd:409-410`.
- **Effect:** heir costs are `[0,1,3,6,10]`, so every heir at realm 1 or above is refused with `insufficient_karma`. F5 removed the old, wrong credit and did not add the right one.
- **Fix:** port v1's death credit (base, ascension and fresh-karma parts, credited once per life) into the end-of-life path. Test: die, check Karma rose, then succeed to a realm-1 heir.

### P0-D. Hook events and stories cannot start (CODE)
- **Proof:** `raise_hook` (`sim-story/src/events/pulse.rs:169`) has no caller, tests included. The one hook check uses the name `"season_pass"` (`:239`), which the data does not contain. `StoryTemplate` drops the authored `start` and `scopes` (`sim-story/src/events/convert.rs:95-107`).
- **Effect:** 870 hook events and all 342 stories are unreachable in normal play.
- **Fix:** port `_dispatch_hook_now` and `_ordered_hook_story_candidates` (`events/event_engine.gd:185, 1889`). Call `raise_hook` from season pass, travel, seclusion, breakthrough, market and greeting, as v1 does. Keep `start` and `scopes` in the converter.

## 5. P1

### Events, perks and mercy

**P1-1. An empty `{}` event still blocks play (CODE).** `.is_null()` guards remain at `sim-session/src/host_commands.rs:174`, `actions/sects.rs:59`, `actions/economy.rs:330`, `actions/turn_cult.rs:441` and `:682`, `ticker/helpers.rs:599`. The pending view uses `as_object()` (`views/lifecycle.rs:419`, `:462`), so `{}` shows a fake "Pending Event" or mercy prompt. I found no step that turns `{}` into null on import. *Fix:* use `!is_empty_pending_event(..)` in all eight places, and normalise on load.

**P1-2. Perk and mercy prompts do not work end to end (CODE).**
- The perk view reads `id`, but offers carry `offer_id` and `options`; it falls back to `perk_{i}` (`views/lifecycle.rs:480-495`). The UI disables the button for exactly that pattern (`apps/web/src/ui/overlays/EventDialogueModal.tsx:517`, `PerkPickerOverlay.tsx:213`).
- The mercy view reads `fight_id`, `opponent_id` and `opponent_name` (`lifecycle.rs:466-474`); the stored record has `npc_id` and `reason`. It always says "Defeated Foe".
- Nothing raises either prompt. `convert_effect` never makes a perk or mercy offer, and no fight-end code sets `pending_mercy`.
- *Fix:* expand each entry of `options` against the perk data into its own row with the real ID. Read `npc_id` and look up the name. Raise mercy after a won fight and perks where v1 does.

**P1-3. "Ask for work" loses the job (LIVE).** `sim-session/src/actions/world_misc_ops.rs:491-515` answers "accepted quest …" and stores nothing. After three such replies the active list was `[]`. The separate `work` verb writes an `offered_quest_*` flag that nothing reads (`sim-story/src/interaction/verbs.rs:635`). *Fix:* save the offer, show it with accept and decline, and say "offered".

**P1-4. Pulse events ignore most of their own rules (CODE; blank names LIVE).** `template_eligible` (`pulse.rs:259-281`) checks once, cooldown and `conditions` only. For the 224 templates in that pool:
- `cooldown_seasons` (172), `once_per_life` (7) and `once` (5) always read as 0 or false. `convert.rs:174-189` looks in `extra_requires`, but these are typed fields and `sim-data/src/ingest_story.rs:421-431` does not copy them. *Fix:* read the typed fields directly.
- `place_kinds` (216) is dropped. `requires_realm_min` (27) only changes the weight (`engine.rs:88`). Gates for edge, bottleneck, past ties, sect, tâm ma (inner demon) and NPC flags (14 in total) are dropped.
- No NPC is ever created or attached (`pulse.rs:165` passes `""`), though 115 templates name one. Seen: `Ngươi ghi nhớ khí tức của .`
- 40 pulse events stored in the hooks file are left out, and 8 hook events in the templates file are wrongly in.
- *Fix:* carry these fields on `EventTemplate`, check them, and bind or create the NPC before filling text. v1: `events/event_engine.gd:115` (which also skips closed-door seasons).

**P1-5. NPC events are published as if they happened to the player (LIVE).** `roll_npc_events` now picks and applies a choice, which is a real improvement. It then prints the player's "you" text as world news, with a blank opponent (`sim-story/src/events/validator.rs:448-449, 506-530`). It is Vietnamese under English, for example `Kiếm khí của  tản đi sau chiêu cuối…`. Player results also end in debug tags such as `[item:material:i2704, tu_vi:+5.2]`. *Fix:* write a third-person line with the NPC's name in both languages, and show gains as separate localised text. v1: `events/event_resolver.gd:1846`.

**P1-6. Conditions that give the wrong answer (CODE).** Mostly hidden behind P0-D today; fix them with it.

| Condition | Uses | Fault (`sim-story/src/events/conditions.rs`) |
|---|---|---|
| `region_id` | 876 (457 in events) | `:238-249` reads a number, data has strings; **always true** |
| `has_flag` scope `story` / `root` | 161 / 4 | `:715-717` uses the word itself as the ID; **always false** |
| `has_event_hook` | 108 | `:397` tests trait names, not opened hooks |
| `cast_key` | 89 | no handler, so always false |
| `place_kind` | 64 | `:225` cannot read lists; most always false |
| `npc_has_scripted_dao` | 69 | `:427` true for every cast member |
| `season_of_year` | 5 lists | `:165` lists always pass |
| `has_sect: false` | 7 | the `false` is ignored |
| `sect_id` | 5 | compares `s1` with a sect key |
| `sect_at_war`, `tie_kind`, `person_alive` | — | ignore `value`, `cast_key` and `scope` respectively |
| `person_at_bottleneck` | — | `:614-621` uses `level >= (realm+1)*3`; realm 0 has more levels than that, so nearly always true |

**P1-7. Event effects that do nothing or do harm (CODE).**
- `npc_dao_awaken` (207 uses) **wipes real progress**: `effects_apply.rs:390-412` treats `ways_unlocked` as an object, but the game stores a list (`sim-session/src/actions/dao.rs:604`). The list is replaced, usually by a made-up way called `awakened_dao`. v1: `events/event_resolver.gd:2742-2768`.
- `dao_glimpse` (about 860) gives free tree points and writes a `pending_dao_glimpse` nothing reads (`:371-389`).
- `revealed_places` has no reader. `quest_boon` writes `extras`, while the typed `quest_boons` is what gets read (`:414-433`). `sect_loyalty` also writes `extras` (`:219-237`).
- Event items ignore quantity, element and age (`:480`).
- `{other_realm}` (350), `{npc_realm}` (37), `{paid}`, `{story_name}` and `{npc_history}` are never filled (`stories.rs:576-582`).

### Scripted world events (256 events, 780 branches)

**P1-8. Market shocks never move a price (CODE).** 296 scripted branches, 24 scenarios and some event effects append to `extras["w_market_shocks"]` (`scripted/extra_mutations.rs:78`, `cast_life/scenarios.rs:354`, `events/effects_apply.rs:250`, `evergreen/mod.rs:452`). The only reader is a scenario gate (`scenarios.rs:47`). *Fix:* apply the change to the market's class and crafted prices and record the expiry there. v1: `world/scripted_world_events.gd:1070-1137`.

**P1-9. A scripted event with a busy actor is lost for good (CODE).** The comment says "retry next season" (`scripted/mod.rs:153-155`), but `:140` requires the exact year **and** season, so it never runs again and is never marked. *Fix:* treat an event as due when its date is now or past, as v1 does.

**P1-10. Scripted changes with the wrong shape or missing parts (CODE).**
- `awaken_dao` (134): data is `{way_id, facet}`; code expects a string (`scripted/mutations.rs:197`), so none apply. If it did run, it would replace the list with an object, as in P1-7.
- `vassal_loyalty` (153): writes `extras.loyalty` from a default of 50 (`extra_mutations.rs:218-222`). The real field is `SectRecord.loyalty` (`sim-data/src/records_entities_item_sect.rs:257`), v1 default 60.
- Realm-ups set `level = target*3+1` (`mutations.rs:131-136`). Realm 1 starts near level 11. Lifespan, tu vi cap and build are not refreshed.
- `fallback_actor` (25 events) is missing, so they are skipped when the actor is dead (v1 `:444`). `chronicle` text (780) and `pact_fallback` (12) are dropped.
- `trade_partnership` always forces a pact at +12 (`extra_mutations.rs:292`). v1 forms a pact only if `set_pact` is true, defaults the attitude change to 18, and shocks both markets (`:1240-1271`).

### Cast life

**P1-11. Rewards and ties go to the wrong place or vanish (CODE).** In `cast_life/scenarios.rs`:
- `grant_traits` (125) is a list of `{trait, actor_idx}`; `:291-300` reads strings, so all are dropped.
- `grant_gear` (22) is a list; `:302` reads one object, so each becomes a "Cast Relic" with no base or element, for actor 0.
- `a_idx`/`b_idx` are ignored (`:333-346`), so 58 of 361 ties join the wrong pair. Index-form sect relations (13) and `actor_idx` market shocks (6) fail too.

**P1-12. 45 of 154 scenarios can never run (CODE).** `scenarios.rs:207` gives up when a slot has no `cast_keys`. Those slots choose by `realm_min`, `war_side`, `tie_to_first`, `traits_any` or `sects`. Examples: `cl_exp_08`, `cl_war_01` to `cl_war_07`. `same_sect` and `different_sect` are ignored. *Fix:* port `_match_scenario_actors_fast` and `_candidate_matches_slot_pair` (`world/cast_life_engine.gd:1623, 1809`).

**P1-13. Raw placeholders in headlines (LIVE).** Templates are copied unfilled at `scenarios.rs:132-145`; 280 of 281 outcomes use them. 30 rows in 120 seasons, such as `Sharing Bandages Inside a Ridge Shelter Outside {place}`. Body text is dropped. *Fix:* fill `{place}`, `{a}`, `{b}`, `{sect_a}` and `{sect_b}` in both languages.

**P1-14. Courtships are a coin flip (CODE).** `arrivals.rs:494` rolls 45% a season after the first `min_year`. Stage years, waits, friendship minimums, flags, 84 branches, partings, leaving a sect and stage news are ignored. v1: `world/cast_life_engine.gd:837-1120`.

**P1-15. Arrivals are still thin records (CODE).** F5 added stage, gender, rank, romance and flags. Every arrival is still aged 20 and gets no level, root, attributes, techniques or lifespan from this code (`arrivals.rs:354-371`). v1: `_spawn_arrival_person` (`:645`).

### Evergreen, agency and ages

**P1-16. Evergreen cycles are overwritten or lost (CODE).**
- `ticker/helpers.rs:408-416` resets `open_tournament` every season from a fixed 20-season clock, undoing the evergreen tournament. This is C04 P2-3, **not fixed**.
- The evergreen step empties `forced_cycles` first, so the second consumer (`ticker/helpers_cycles.rs:10`) never sees it. A forced `demonic_incursion` then hits `_ => return` (`evergreen/mod.rs:515`) and disappears.
- `load_state` (`:592-600`) reads only a `state` key. v1 saves keep these fields at the top level, so an imported world loses its schedule and active cycles.

**P1-17. Travellers are sent somewhere new mid-journey (CODE).** `agency/mod.rs:240-262` handles arrivals but does not skip people still on the road. At `:494-515` they get a new random destination and a new arrival date. *Fix:* `continue` while `agent.travel` exists and has not arrived. v1: `world/npc_agency_engine.gd:1570, 4078`.

**P1-18. World ages still have no effect (CODE).** `active_era_modifier` (`agency/dynamic_ages_score.rs:11`) has no caller. C04 P1-15, **half fixed**: the inputs and age length are repaired, the effects are not. *Fix:* apply it in cultivation, breakthroughs, war, qi and markets, as v1 does.

### Interactions and language

**P1-19. Verbs that report success and do little (CODE).**
- Acceptance is only attitude plus two constants against −5 (`interaction/verbs.rs:168-178`). v1 also uses charm, realm gap, traits, sect standing and past deeds, with a threshold of 0 (`interaction/interaction_rules.gd:184`).
- `help` gives the loan, the guide **and** the introduction, whichever was asked for.
- `spar` starts no fight (`:428`) and `threaten` always works (`:434`). `trade` and `provoke` set a flag nothing reads (`:669`); the same goes for haggling and season buffs.
- A loan moves stones and queues a debt tie (`:579-608`), but there is no due date or overdue record. Repayment is a fixed 50.
- The `dao_lu` (Dao companion) verb marks both people married **before** the bond is queued. Its rules (`interaction/reqs.rs:76-94`) do not exclude sworn siblings or kin, but `pin_dao_lu` refuses those (`sim-world/src/ties/ties_pin.rs:21-26`). The result is a marriage with no bond. *Fix:* reject both cases first.

**P1-20. English and Chinese dialogue ignores the authored lines (LIVE for EN).** `sim-rules/src/text/bilingual.rs:173` passes `None, None` for the overlays, so the 1.1 MB English file is unused. English players get lines like "Cupping a fist in courtesy, …"; Chinese falls back to the same English. The final fallback prints an internal table name (`:675`). **Vietnamese works and reads well.** *Fix:* load the overlays and pass them in.

**P1-21. News ignores the language setting (LIVE).** `sim-session/src/views/story.rs:113` always returns `ev.text`. With Vietnamese set, news stays English. With English set, about 190 of 3,046 rows are Vietnamese (an estimate from common words): 163 are raids and blights, e.g. `Cướp phá ở Dã Mật (Raid (cướp phá)).`, whose label comes from `assets/data/provinces.json` through `sim-world/src/provinces/provinces_season.rs:492`; the rest are P1-5. *Fix:* pass the locale to the view and use `text_params[locale]`, falling back to `text`. Write both languages for province events.

**P1-22. Wiki browsing and translation gaps (LIVE).**
- Unfiltered browsing returns 500 of 17,002 (`views/story.rs:632-636`), and the request has no offset or limit (`sim-api/src/view.rs:142-147`). *Fix:* add both.
- With Vietnamese set, trait, glossary, element, tie and formation titles are translated. Realm and guide text, art, effect and item titles, and nearly all bodies stay English.

| Category | Entries | Category | Entries |
|---|---|---|---|
| dao_node | 8,066 | sect | 50 |
| effect | 6,051 | formation | 50 |
| item | 1,561 | tie | 6 |
| art | 668 | element | 5 |
| dao_way | 301 | realm | 5 |
| trait | 151 | guide | 4 |
| glossary | 84 | **Total** | **17,002** |

### Succession

**P1-23. The estate rules are in, but the handover is incomplete (CODE).**
- The resets in `sim-story/src/succession.rs:247-249` remove keys from `extras`. `breakthrough_ages`, `hoa_than_root_tier` and `player_milestones` are typed fields (`sim-data/src/records_entities.rs:605, 468, 629`), so nothing resets. *Fix:* set the fields to `None`.
- `last_death_killer` is read (`actions/story.rs:670`) but never written, so the killer is not excluded as an heir.
- `inherit_abode` (`:256`) leaves the abode with the predecessor too.
- The heir gets up to 5 free Dao points (`actions/story.rs:712, 723`), which v1 does not give.
- Spouse, sibling and parent heirs are allowed; v1 allows only children and disciples.
- Still missing: successor perk offer, beasts and colonies, map knowledge, project patronage, abode re-attune fee, planted herbs, and the Continue-mode check.

## 6. P2

1. `abandon_quest` (`quests/service.rs:508`) does not check that the quest is active.
2. Rewards are a generic "Quest Reward". Authored `failed` outcomes are unused. Quest titles stay Vietnamese in English.
3. `sect_war_end` always sets "truce" and ignores `relation` and `truce_seasons` (`extra_mutations.rs:186`).
4. Scripted `home` sets only the location, not the home, and does not end a journey (`mutations.rs:218`).
5. `great_project_start` inserts a bare record (`extra_mutations.rs:278`).
6. 74 of 224 `region_qi_shift` entries use `delta`, which neither v1 nor v2 reads. This is a data fault.
7. `beast_tide` adds 1 danger capped at 10, then removes 1, so high-danger places drift down.
8. `secret_realm` opens at any random place (`evergreen/mod.rs:570`).
9. Scenario order follows the file, which favours early entries; v1 rotates.
10. War news shows the slug `(compact_enforce)`. LIVE
11. `sim-world/src/sects/succession.rs:65` writes `Succession in {sect_id}`. None appeared in 80 seasons.
12. Partner-specific bond lines cannot match, because `target_cast_key` is always empty.
13. `commons_min_cover` is now the lowest place density in the world (`agency/dynamic_ages.rs:285-294`), which does not look like the commons-cover measure. SPECULATIVE
14. Wiki bodies are one-line metadata. There are no entries for people, places, recipes or creatures, although tooltips link to `person/…` and `place/…` (`host_views.rs:608, 624`).

## 7. F5 against H05 and C04

"Fixed" means the code reads correctly unless marked LIVE.

| Item | State |
|---|---|
| H05 P0-1 / C04 P0-1, tie names | **Fixed.** All shapes are normalised (`data_cache.rs:113-228`). Ties went 2,546 to 2,552 over 30 years; before, they fell to 305 in 100. LIVE |
| H05 P0-2 / C04 P0-9, scenarios off | **Partly.** They run (LIVE); see P1-11 to P1-13 |
| H05 P0-3 / C04 P0-2, scripted schemas | **Partly.** P1-8, P1-10 |
| H05 P0-4, relationships view | **Fixed** |
| H05 P0-5, quest stage and reward | **Fixed**; objective still empty |
| H05 P0-6 / C04 P0-4, choice always 0 | **Fixed** for events; perk and mercy **not** (P1-2) |
| H05 P0-7, conditions | **Partly.** Unknown types now fail; P1-6 |
| H05 P0-8, succession | **Partly.** P0-C, P1-23 |
| H05 P0-9 / C04 P0-3, event delivery | **Not fixed for the player** (P0-A, P0-D). NPC sampling now covers the whole world |
| H05 P1-1 / C04 P1-19, P1-20, effects | **Partly.** `start_stories`, `show_conditions`, delay ranges, `npc` key, stone charge and power-based fights fixed; P1-7 remains |
| H05 P1-2, dropped mutations | **Partly.** P1-10 |
| H05 P1-3 / C04 P1-22, P1-28, cast life | **Partly.** Year windows and marriage rules fixed; P1-11 to P1-15 |
| H05 P1-4 / C04 P0-5, P1-24, quests | **Not fixed** for completion (P0-B, P1-3). Active cap, offer life and boards fixed |
| H05 P1-5 / C04 P1-21, verbs | **Partly.** Place, season limit and requirements fixed (limit LIVE); P1-19 |
| H05 P1-6, dialogue overlays | **Not fixed** (P1-20) |
| H05 P1-7 / C04 P1-17, travel, duel odds | **Fixed**; new fault P1-17 |
| H05 P1-8 / C04 P1-15, world ages | **Partly.** Inputs, length and ruin years fixed; no effects (P1-18) |
| H05 P1-9, evergreen | **Partly.** Expiry fixed; P1-16 |
| H05 P1-10, wiki | **Partly.** P1-22 |
| H05 M1, validator pools | **Fixed** |
| H05 M2, template metadata | **Not fixed** (P1-4) |
| H05 M4 / C04 P1-18, raw keys | **Fixed** for `coloc_*` (LIVE), ruins and loans; language part not (P1-21) |
| H05 M6, marriage news | **Fixed** |
| C04 P1-25, perk and mercy | **Not fixed** (P1-2); rob and execute now differ |
| C04 P1-26, NPC events | **Partly.** P1-5 |
| C04 P1-27, busy actors | **Not fixed** (P1-9) |
| H05 M3, M5; C04 P1-16 | **Not verified** |
| C04 P0-6, P0-7, P0-8, P1-23, P1-29 | Out of scope for this seat |

## 8. Suggested order

1. **P0-A with P1-1**, small and in `sim-session` only. Ship **P1-4 and P1-7** (`npc_dao_awaken`) with it: once events appear, blank names, missing cooldowns and wiped Dao ways reach the player.
2. **P0-C**, one missing credit.
3. **P0-B with P1-3**.
4. **P1-8 to P1-12**, data-shape faults. Add tests that run every real entry in `world_scripted_events.json` and `cast_life_events.json` and check the changed record.
5. **P0-D with P1-6**, then P1-2.
6. Language: P1-5, P1-13, P1-20, P1-21, P1-22.
