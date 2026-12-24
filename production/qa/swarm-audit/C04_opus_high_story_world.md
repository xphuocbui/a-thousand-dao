# C04: Story engine and `sim-world` audit, v2 against v1

**Verdict: FAIL. 9 P0, 29 P1, 10 P2.** The season ticker runs all its steps, but much of what the steps should change in the world never happens. The 35/35 soak gate does not detect this (see P1-23).

## Scope and evidence

- **v2 baseline:** commit `57d19570b`. Live checks used the prebuilt `v2/target/release/sim-cli.exe` (built 13:17, after that commit) in `post` mode.
- **v1 baseline:** `my-game-oracle/src/gameplay/`, read-only. v1 numbers come from two seed-11 files: `reports/rebench_w10_clean_800s.json` and `v2/tests/sim-oracle-tests/fixtures/y200_prestate.json` (Y1202).
- **Limits:** one seed (11), `standard` preset, at most 400 seasons. No cargo build or test was run. No fix was tried.
- **Moving tree:** another session edited `soak_runner_metrics.rs`, `tier_cadence.rs` and `demographics/s2_people.rs` during the audit. The edits look like a performance refactor and do not touch any finding. Line numbers for `s2_people.rs` are from the edited file.

Each finding is tagged:

- **LIVE**: reproduced by running the game.
- **READ**: established from the code only.

v2 paths are relative to `v2/crates/`; `agency/`, `events/`, `cast_life/`, `interaction/`, `scripted/` and `evergreen/` are under `sim-story/src/`, and `demographics/`, `sects/`, `economy/`, `auctions/`, `provinces/` and `ties/` are under `sim-world/src/`. v1 paths are relative to `my-game-oracle/src/gameplay/`. A `~` marks an approximate line.

---

## P0

### P0-1. Nearly every relationship change from the story code is thrown away (LIVE)

- **v2:** `ties/tie_tick.rs:633-710`. `parse_tie_op` accepts `death, betrayal, end, repay, notability, soft, debt, pinned` and returns `None` for anything else. `drain_queue` (`:620-631`) silently filters those out.
- **Callers that send other names:**
  - `pin_dao_lu`: `events/resolver.rs:585`, `cast_life/marriages.rs:127`, `cast_life/arrivals.rs:325`, `cast_life/scenarios.rs:286`, `interaction/verbs.rs:358`
  - `pin_ket_nghia`: `interaction/service.rs:256,307`, `interaction/verbs.rs:359`
  - `pin_su_do`: `interaction/verbs.rs:360`, `scripted/mutations.rs:397`
  - `soft_friend`, `soft_enmity`, `soft_bond`, `soft_{kind}`: `interaction/verbs.rs:361,387`, `agency/colocation.rs:145`, `scripted/mutations.rs:398`, `events/convert.rs:494`
- **Second mismatch:** `scripted/mutations.rs:400` sends the amount as `"s"`; the parser reads `"delta"`.
- **v1:** `events/event_resolver.gd:2053` (`_apply`), `relationships/tie_tick.gd`.
- **Reproduced:** companion, sworn-sibling and Dao-companion (đạo lữ) verbs all returned success. Two seasons later the relationships view showed 0 pinned and 0 soft ties. `call_sworn_sibling_help` returned `not_ket_nghia`.
- **World effect:** ties fell from 2,546 to 305 in 100 years. v1 reports 5,535 at Y1200 and 5,958 at Y1300. The two totals may count different things; the trend is the evidence.
- **Fix:**
  1. In `enqueue_tie_op` (`ties/mod.rs:26`), turn `pin_X` into `kind:"pinned", pk:X` and `soft_X` into `kind:"soft", sk:X`. Rename `s` to `delta` and fill `a`/`b` in the payload.
  2. Better: take a `TieOp` enum so a wrong name cannot compile.
  3. Return an error or log on an unknown op.
  4. Test each real caller through `run_s8b_ties`. The present tests (`sim-world/tests/world_sects_ties.rs:188-214`) only use valid names.

### P0-2. Scripted world events change almost nothing (READ)

- **v2:** `sim-session/src/ticker/gd_bridge.rs:17-85`, used at `sim-session/src/ticker/mod.rs:122` and `:532`. The bridge copies text, one required flag, one forbidden flag, world flags and two sect numbers. `..ScriptedBranch::default()` (`:72`) drops the rest.
- **Content lost** (branches in `world_scripted_events.json`): `add_tech` 297, `market_shock` 296, `sect_relations` 251, `realm` 250, `ties_add` 246, `grant_traits` 178, `region_qi_shift` 174, `grant_gear` 160, `sect_diplomacy` 153, `vassal_loyalty` 153, `awaken_dao` 134, `trade_partnership` 109, `technique_dissemination` 51, `place_scar` 44, `great_project_start` 33, `sect_war_end` 14, `royal_marriage` 12, `sect_war_start` 10.
- **v1:** `world/scripted_world_events.gd:1070, 1172, 1195, 1221, 1240, 1287, 1342, 1379, 1456, 1515, 1542, 1664, 1709, 1740, 1781`.
- **Why tests pass:** `sim-session/tests/wave7a2_story_quests_prose.rs:271,292` passes `&[]`, which takes a different path from the live ticker.
- **Fix:** pass every mutation through, but **do not simply switch converters**. `scripted/mutations.rs` reads the wrong shapes:
  - `region_qi_shift` (`:290`) multiplies every place by 1.1 instead of the named region.
  - `sect_relations` (`:248`), `awaken_dao` (`:185`), `sect_war_start` (`:253`), `sect_war_end` (`:274`) and `vassal_loyalty` (`:302`) do not match the JSON.
  - `place_scar`, `great_project_start`, `trade_partnership`, `royal_marriage`, `technique_dissemination` and `sect_diplomacy` (`:312-317`) only set flags nothing reads.
  - Port each v1 handler first, then switch. Add one test per mutation key that checks the changed world row.

### P0-3. The player never receives an event or story (LIVE)

- **v2:** no equivalent of `raise_hook` or `roll_pulse` exists. `session.pending_event` is only filled by God Mode (`sim-session/src/god_mode/ops_world.rs:99`) and by follow-on story steps (`sim-session/src/actions/story.rs:169`).
- When the queue does yield an event, `events/engine.rs:758-769` turns its title into news and discards the event.
- **v1:** `events/event_engine.gd:115` (`roll_pulse`), `:155` (`raise_hook`), `:285`, `:490`. Called throughout `session/game_session.gd` (1262, 1742, 1900, 2832, 3167, 8736, 11755).
- **Reproduced:** 120 played seasons (30 years) gave 0 event prompts.
- **Fix:** port both functions, call them from the same session actions as v1 (season pass, travel, seclusion, breakthrough, market, greeting), and store the drained `LiveEvent` in `session.pending_event`.

### P0-4. Every event choice resolves as the first choice (LIVE through God Mode, READ for real events)

- **v2:** `sim-session/src/views/lifecycle.rs:511` names the choices `c0, c1, c2`. The UI sends that back unchanged (`v2/apps/web/src/ui/overlays/EventDialogueModal.tsx:365-377`). `match_choice_index` (`sim-session/src/actions/story.rs:273-293`) only understands a bare number, `choice_N` or the label text. Anything else becomes 0.
- **Real events are affected too:** they are stored as a serialised `LiveEvent` (`sim-session/src/actions/story.rs:169`), and `EventChoice` (`events/stories.rs:212-235`) has no `id` field, so the view always falls back to `c{i}`.
- **v1:** `events/event_resolver.gd:616` (`resolve`).
- **Reproduced, with events raised through God Mode:** in "Cướp tu chặn đường", sending `c2` ("Nộp linh thạch", hand over the stones) ran the fight: "Ngươi trọng thương… [vitality:-50%]". In "Động phủ cổ", choosing to withdraw looted the cave.
- Hidden today behind P0-3. It becomes visible as soon as events are delivered.
- **Fix:** accept `c{N}`, or give `EventChoice` a real `id` and compare against it, and return `Err("unknown_choice")` instead of 0. Add a test that takes the ID from the view and submits every choice.

### P0-5. Accepted quests cannot be completed in the game (LIVE)

- **v2:** `deliver_quest` requires `stage >= total_stages` (`sim-story/src/quests/service.rs:287`). Only `advance_quest_stage` (`:189`, write at `:227`) raises the stage; no other code in the three crates writes it. Its only game entry is the raw `advance` command (`sim-session/src/actions/story.rs:390`), and the UI sends only `accept | deliver | abandon` (`v2/apps/web/src/ui/windows/quests/route.tsx:60-66`).
- **v1:** real objectives advance quests: `quests/quest_service.gd:512` (`on_visit`), `:539` (`on_greet_npc`), `:592` (`submit_deliver`), `:656` (`on_mission`).
- **Reproduced:** an accepted patrol quest refused delivery with `quest_incomplete` for 8 seasons, then expired.
- **Related API-only exploit (LIVE):** `advance` has no checks. Accept, advance ×4 and deliver in one season, without moving, paid the reward (30 to 46 stones).
- **Fix:** store the objective type, target and count on the quest. Advance from travel, greeting, item hand-in and mission hooks. Remove `advance` from the public command or make it check the objective.

### P0-6. Market trades never move goods (LIVE)

- **v2:** `economy/market_ops.rs:80` (`bulk_buy`) and `:150` (`bulk_sell`) move stones and record volume only. `sim-session/src/actions/economy.rs:18-52` passes a fixed base value of 10.0 for every good and does not check that the player is present.
- **v1:** `economy/market.gd:1818` (`buy_bulk`), `:1989` (`sell_bulk`).
- **Reproduced:**
  - Buying one artifact cost 11 stones and delivered nothing. The UI Buy button sends the same command.
  - Selling goods never owned, in 7 markets without travelling, raised 30 stones to 261,030 in season 0. This drains the market pools; it does not mint stones.
- **UI selling (READ):** the Sell button sends `template_id ?? id` as `good_id` (`v2/apps/web/src/ui/windows/market/route.tsx:411-417`). The server only accepts class IDs such as `artifact1`, so selling a real item should fail with `not_for_sale`. The unlimited sale therefore needs a direct command.
- **Fix:** make the trade take an owned item ID and quantity, consume or create items in the same transaction, use the class or item value, and require presence. Have the UI send the item ID.

### P0-7. The market price model is dead (LIVE)

- **v2:** worldgen gives every class the same constants, `s 240, bs 120, d_scale 1.0` (`sim-session/src/worldgen.rs:793`). There is no calibration step, so demand far exceeds supply. Crafted goods get no supply: `"crafted"` is read at `economy/world_money.rs:687` but never written.
- **v1:** `economy/world_economy.gd:987` (`_calibrate`), `:2038`, `:2620`.

| Same seed, Y1202 | v1 | v2 |
|---|---|---|
| `herb1` price index, 7 markets | 0.65 to 1.04 | 1.99 in all 7 |
| `ore1` price index | 0.90 to 1.37 | 1.59 in all 7 |
| `herb1` stock | 2,284 to 14,328 | 0 in all 7 |

- **World effect:** no regional prices, no shortages and no trade opportunity. Stock is 0 from the first season and prices stay at their ceiling through Y1300. Workshop fuel use is also always 0.
- **Fix:** port `_calibrate`, seed per-market supply and stock from regional production, and write `crafted` output from the crafting step.

### P0-8. The player wins every auction lot at the reserve price (LIVE)

- **v2:** `auctions/bidding.rs:351-468`. `auction_bid` settles the lot on the first legal bid. `auction_proxy_bid` (`:512`) bids the full maximum. No rival ever answers.
- **v1:** `economy/market_auctions_clearing.gd:648` (`auction_bid`), `:823` (`auction_proxy_bid`), `:1426` (`_step_one_npc_response`).
- **Reproduced:** a bid at the reserve of 794 won at once. A proxy maximum of 20,000 on a lot with reserve 479 paid all **20,000**.
- **Fix:** store the bid, run NPC replies in turn, and settle only when all rivals pass. Step a proxy bid by the minimum raise. In `advance_live_lot` (`:603`), pick new rivals for each lot.

### P0-9. The 154 cast-life scenarios never run (READ; none seen LIVE)

- **v2:** `sim-session/src/ticker/mod.rs:537` calls the wrapper with loaded arrivals, so it takes the branch that passes `None` for scenarios (`cast_life/arrivals.rs:184`).
- **v1:** `world/cast_life_engine.gd:1623` (`_match_scenario_actors_fast`), `:1943` (`_execute_scenario_outcome`).
- **Live sign:** 100 years gave exactly 16 cast-life items, all "arrived on the continent".
- **Fix:** pass `Some(&gd.cast_life_events)`. Fix `cast_life/scenarios.rs:193-351` first: its placeholders, outcomes, ties (P0-1) and market shocks do not match v1 (`world/cast_life_engine.gd:2462`).

---

## P1

### World and people

**P1-1. Dead sect heads are not replaced (LIVE).** `force_succession` (`sects/succession.rs:81`) is called only by player claims and challenges (`:135,148,172`) and God Mode. v1 does it on death: `world/world_ticker_demographics.gd:319,434`, `world/inheritance.gd:340`. At Y1300, 16 of 45 active sects had a dead head, and 48 of 50 sects still had their Y1200 head. *Fix:* call it from `npc_death` when the dead person leads a sect, with a yearly repair pass.

**P1-2. `kill_npc` skips every consequence of death (READ).** `demographics/mod.rs:54-67`, used by co-location duels (`agency/colocation.rs:115`) and arc duels (`agency/arcs.rs:397`). No killer, estate, widow, tie or event. v1: `world/npc_arc_engine.gd:3946`. *Fix:* replace both calls with `npc_death(DeathRequest { killer: Some(winner), .. })` and make `kill_npc` private.

**P1-3. No inheritance (READ).** `npc_death` (`demographics/mod.rs:95`) never picks an heir. `settle_death` (`economy/world_money_late.rs:380`) has no caller, so stones stay with the dead. v1: `world/inheritance.gd:73`, `economy/world_money.gd:1915`, `world/world_db.gd:4733`. *Fix:* choose the heir, then settle money and items inside `npc_death`.

**P1-4. Population falls below the 5,000 target; no births (LIVE).** `spawn_replacement_disciples` (`demographics/s2_people.rs:782`) only acts below a floor of 4,200 and adds at most 18 a season, without parents. `births` is fixed at 0 (`sim-session/src/ticker/mod.rs:595`). v1: `world/world_ticker_demographics.gd:525` (`intake`).

| Living | Y1200 | mid-century | Y1300 |
|---|---|---|---|
| v1 | 5,000 | 4,996 (Y1230), 4,997 (Y1260) | 4,994 |
| v2 | 5,050 | 4,215 (Y1250) | 4,238 |

*Fix:* port `intake` with family links, traits and builds, and hold the target at 5,000.

**P1-5. Deaths, breakthroughs and world duels are never recorded (LIVE).** `agency/dynamic_ages.rs:430-456` waits for `tick_death`, `tick_breakthrough` and `tick_duel_kill`, which nothing emits. The 100-year news had none. v1: `world/world_ticker.gd:1251`. *Fix:* emit them from `npc_death`, `run_s2_people` and `run_s5_duels` (`demographics/duels.rs:178`).

### Sects and politics

**P1-6. Wars are a coin flip with no casualties (READ).** `sects/wars.rs:110-174` moves the score by ±15 a season. `conclude_war` (`:177-209`) gives the *first* region the loser holds, ignores the war goal, and leaves places, mines, projects and market links with the old owner. An attacker who loses also loses a region. v1: `sects/sect_politics.gd:3087` (`_war_losses`), `:3214`, `:3378` (`MapChange.transfer`). *Fix:* add losses through `npc_death`, use the stored goal, and call `map_change::transfer` (`provinces/map_change.rs:247`).

**P1-7. Almost no wars start (LIVE).** `sects/politics.rs:470-575` allows none before Y1250, one at a time, about 9 years apart, with an 8 % chance (`:472, 511`). `effective_war_odds` (`sects/wars.rs:36`) has no caller. v2: 5 declared and 7 ended in 100 years. v1's report lists 50 declared and 200 ended in 200 years. v1 code: `sects/sect_politics.gd:2760, 5247`. *Fix:* port `_declare_wars` with feud, border and strength checks.

**P1-8. Vassal loyalty never moves by itself (READ).** `run_s3_sects` (`sects/politics.rs:419`) only relabels it. There is no rebellion, secession, founding or sect state change. v1: `sects/sect_politics.gd:910, 925, 955, 3929, 5578, 6119`. *Fix:* port the loyalty step first, then rebellion.

**P1-9. Attitudes drift back to alignment (READ).** `attitude_target` (`sects/politics.rs:130`) uses alignment and region only, with a 15 % pull a season, so envoy and event changes fade in a few years. Feuds and pacts never form. Player truces are free and always accepted. v1: `sects/sect_politics.gd:6276, 6341, 6778`. *Fix:* include grudges, wars and pacts in the target, and add truce costs and refusal.

### Economy

**P1-10. Sects pay for development that never happens (READ; balances LIVE).** `run_treasury_rule` (`economy/world_money_late.rs:281`) burns the works money at `:363-368` but never raises a level. `seed_investment`, `invest_track`, `season_upkeep_and_tribute` (`sects/economy.rs:194, 215, 253`), `upkeep_works` and `apply_work_action` (`sects/works.rs:96, 126`) have no live caller. v1: `sects/sect_economy.gd:315`, `economy/world_money.gd:311, 313, 1890`.
- Total stones fell from 3.76 M to 1.18 M in 100 years, and 32 of 50 treasuries were 0 by season 16. How much of the fall comes from this burn was not measured.
- v1 also has empty treasuries at Y1202 (7 of 50), so zero balances alone do not prove the bug. The missing levels do.
- *Fix:* replace the plain burn with `build_best`. Seed `invested` at worldgen. Base tribute on gross income, as v1 does, not on 15 % of balance.

**P1-11. Sects never fund great projects (READ).** `economy/world_money_late.rs:353-358` burns the project share but never adds it to `pool_lt`. The only writers are the player contribution (`provinces/great_projects.rs:424,428`) and the player commission (`sim-session/src/actions/world_misc.rs:578`). No season step exists, so there are no setbacks, repairs or new NPC projects. v1: `world/great_projects_sim.gd:335, 444, 1695, 1868, 2031`, called from `world/provinces_season.gd:35`. *Fix:* credit the burned amount to the chosen project and port `season_step`.

**P1-12. Great-project commands can be abused (READ).** `sim-session/src/actions/world_misc.rs:538-587`: with an abode of grade 4, the player gets a stage 1 project even with no stones. The insert **overwrites any project already at that place**, and any place ID and kind is accepted. `toggle_great_project_access` (`:588`) has no owner check. v1: `world/great_projects_sim.gd:960, 1219`. *Fix:* check ownership, kind, empty ground and full deposit; start at stage 0. In `contribute_project` (`provinces/great_projects.rs:400`), set the next stage's cost and stop at the last stage.

**P1-13. Market shocks do nothing (READ).** Four places write `w_market_shocks`: `scripted/mutations.rs:228`, `evergreen/mod.rs:401`, `events/effects_apply.rs:193`, `cast_life/scenarios.rs:309`. The only reader checks expiry (`cast_life/scenarios.rs:47`). v1: `world/scripted_world_events.gd:1070`. *Fix:* apply unexpired shocks to supply and demand in `economy/world_economy.rs`.

**P1-14. All auction lots are placeholders (LIVE).** `auctions/bidding.rs:163-216` makes "House Treasure #N": artifact, grade 2, no stats. The two lots won had an empty `stat_labels` and no template. v1: `economy/market_auctions_bidding.gd:909, 1663, 1685`, `economy/market_auctions.gd:683`. *Fix:* create real items and NPC consignments by venue and region.

### Story, agency and ages

**P1-15. Dynamic Ages have no gameplay effect (READ).** `active_era_modifier` (`agency/dynamic_ages.rs:180`) has no live caller. v1 reads it for cultivation, breakthroughs, war, qi and markets (`world/world_ticker.gd:503`, `world/land_qi.gd:65`, `sects/sect_politics.gd:728, 1083`). Inputs are also fixed: turnover 0, auctions 0, cover 2.0 (`agency/dynamic_ages.rs:487-489`), and an age is forced to end at 52 years (`:804`). The timed ruins come only in 1245, 1295, 1345 and 1385 (`:853`). v1: `world/dynamic_ages_engine.gd:1204, 1760`. *Fix:* feed real season totals and apply the modifiers at each v1 site.

**P1-16. NPC arcs, milestones and ambitions are mostly text (LIVE for milestones, READ for the rest).** `agency/arcs.rs:128-331` resolves every arc kind with one generic roll. `agency/milestones.rs:187-318` announced 699 outcomes, such as "established a lineage seat", without the matching state. `agency/mod.rs:254-300` has no real goals. v1: `world/npc_arc_engine.gd:867, 4441`, `world/npc_milestones.gd:1976`, `world/npc_agency_engine.gd:2221`. *Fix:* port the per-kind resolvers. Do not print an outcome unless its change was applied.

**P1-17. Travel and co-location errors (READ).** `agency/travel.rs:108-111` treats an unreachable place as one season away, so NPCs teleport; v1 refuses (`world/npc_travel_resolver.gd:360`). In `agency/colocation.rs:114` the higher realm always wins duels, so the upset branch at `:122-126` can never run. v1: `world/npc_colocation_resolver.gd:2436`. *Fix:* return false on `None`; use the v1 duel odds.

**P1-18. Raw code names and the wrong language in the news (LIVE).** Players see `coloc_lethal:p597:p623`.
- Sources: `agency/colocation.rs:156`, `agency/dynamic_ages.rs:617, 647`, `agency/dynamic_ages_ruins.rs:58`, `interaction/service.rs:149, 157, 389`.
- 664 lines in 100 years (400 `duel`, 264 `coloc_duel`) had this form.
- The English locale also shows Vietnamese province news and quest titles. Quest titles show unfilled `{target_place}` and `{adversary}`.
- *Fix:* store a message key plus parameters and render it per locale. Add a test that fails on `\w+:p\d+` or `{word}` in shown text.

**P1-19. Event text and conditions (outcome text LIVE, rest READ).**
- Outcome text is copied without filling placeholders (`events/resolver.rs:222`), so players would read "{npc} quá mạnh". Event text fills only `root`, `player`, `other` and `npc` (`events/stories.rs:533-539`); `{place}`, used 3,108 times, stays raw.
- `show_conditions` on 1,391 choices are ignored (`events/convert.rs:~227, ~242`).
- Unknown conditions pass (`events/conditions.rs:337`). In v1 they fail (`events/event_conditions.gd:99`).
- 76 choices charge stones twice: once as `stone_cost` (`events/convert.rs:209-221`, `events/resolver.rs:182-197`) and again in `always` (`events/resolver.rs:212-214`).
- Combat checks are a flat 55 % (`events/convert.rs:271`). v1: `events/event_resolver.gd:544, 1484`.
- *Fix:* render all text through one function, default conditions to false, charge once, and use the fight check.

**P1-20. Many event effects only set unread flags (READ).** `events/effects_apply.rs:145-263`: clue, revealed place, scar, Dao glimpse, NPC Dao awakening, quest boon and ascension. Herb-planting and breakthrough-pill effects do nothing. v1: `events/event_resolver.gd:2053, 3384`. *Fix:* apply each one, and return an error for an effect with no handler.

**P1-21. Interactions: verbs without effects and missing limits (LIVE).**
- 17 effect types fall through to an empty arm (`interaction/verbs.rs:433`), including `ask_work`, `copy_manual`, `loan_issue`, `loan_repay`, `open_trade` and `share_news`. The verb still reports success.
- `check_requirements` (`:250-298`) passes unknown rules and never checks place.
- Greeting one person 40 times in one season from another place gave attitude 80.
- v1: `interaction/interaction_service.gd:103` (same place), `:503` (2 per person per season).
- Acceptance is a flat attitude threshold (`:138-144`). A wager moves no stones and always gains attitude (`:417`). A spar or threat starts no fight (`:403-416`).
- *Fix:* add the place and season checks before the verb runs; report an unhandled effect as an error.

**P1-22. Cast arrivals, courtships and evergreen cycles (READ; arrivals LIVE).**
- All 16 arrivals fall back to Y1202, because `sim-session/src/ticker/gd_bridge.rs:104-109` reads `trigger.year` while the data uses `year_min`/`year_max`. v1: `world/cast_life_engine.gd:544`.
- Courtships (`cast_life/arrivals.rs:277-346`) skip the v1 stages (`world/cast_life_engine.gd:837`, `can_pair_marry :2191`).
- Each secret realm raises place density by 25 % (`evergreen/mod.rs:281`) and each beast tide raises danger by 1 (`:316`). Expiry (`:204-228`) never undoes either. The v1 engine does not change density, and works out tide effects while the tide is active (`world/evergreen_world_cycles.gd:153`).
- *Fix:* read the year window, port the courtship stages, and compute cycle effects from the active list instead of writing them to places.

### Further story and politics findings

**P1-24. Quests are flattened to a title and a reward (READ).** `convert_template` (`sim-story/src/quests/generator.rs:146-207`) keeps only the first stage's title, counts the stages, and uses fixed rewards per tier. The rest of each authored stage is lost. Abandoning (`quests/service.rs:401-422`) or missing a deadline (`:425-448`) only changes the status, with no cost or reaction. v1: `quests/quest_generator.gd:109, 603`, `quests/quest_service.gd:496` (`_end_quest`). *Fix:* keep all stages and outcomes on the quest, and run failure outcomes on abandon and expiry.

**P1-25. Perk and mercy prompts do not match their commands (READ).** The view shows `perk_{i}` when an offer has no `id` (`sim-session/src/views/lifecycle.rs:549-575`), but `commit_perk` accepts only entries in `options` (`events/resolver.rs:307-314`), so the pick is refused. The mercy view reads `opponent_id`; the command reads `npc_id` (`sim-session/src/actions/story.rs:305`). "Rob" and "execute" both just mean "not spared" (`:325`). v1: `events/event_resolver.gd:1041`. *Fix:* use one typed struct for view and command, and give each option its own outcome.

**P1-26. NPC events are only a headline (LIVE).** `roll_npc_events` (`events/validator.rs:354-405`) picks a player event and prints "name: title". No choice is made and no effect applies. The news shows lines such as "Mạnh Dạ Vũ: Tàn Hỏa Đan Lô Cổ Nhân". v1: `events/event_resolver.gd:1846` (`resolve_npc`), `:3384`. *Fix:* choose by the NPC's traits and apply the result; log the outcome, not the title.

**P1-27. A scripted event is lost for good if one actor is busy (READ).** `resolve_required_actors` (`scripted/mod.rs:269-296`) returns `None` for a dead **or merely claimed** actor, and the event is then marked `skipped_dead` permanently (`:146-150`). v1 finds substitutes: `world/scripted_world_events.gd:473` (`_resolve_actors_or_fallback`). *Fix:* retry next season when an actor is claimed, and port the fallback for dead ones.

**P1-28. Marriages ignore family and sect rules (READ).** `cast_life/marriages.rs:67-104` pairs two random adults and checks only sworn ties and a realm gap of 1. Parents and children, siblings, enemies and masters with disciples can be paired. v1: `world/world_ticker_demographics.gd:1028`, `world/cast_life_engine.gd:2191` (`can_pair_marry`). *Fix:* port `can_pair_marry` and call it here and in courtships.

**P1-29. A fallen sect's market dies with it (READ).** `run_market_income` (`economy/world_money_late.rs:31`) skips a market whose sect is not active, and nothing moves its regions to another market. v1: `sects/sect_politics.gd:4030` (`_attach_region_to_active_market_db`). *Fix:* reattach the regions in `check_fall` (`sects/wars.rs:214`).

### Gate

**P1-23. The soak gate cannot see any of this (READ).**
- **Vietnamese:** `localize_category_vi` (`sim-session/src/soak_runner_metrics.rs:454-470`) adds a Vietnamese tag to the English line when no translation exists. `check_prose_hygiene_vi` (`:285`) then needs only one line with Vietnamese letters.
- **English:** `check_prose_hygiene_en` (`:272`) does not look for code names or `{placeholders}`.
- **War deaths** are set to the number of wars ended (`sim-session/src/ticker/mod.rs:458`).
- *Fix:* count missing translations as failures. Add gates for living ≥ 4,990, tie count, dead sect heads = 0, price spread between markets, and wars per century.

---

## P2

1. News from the opening `S0` step is cleared before it is shown (`sim-session/src/ticker/mod.rs:318`).
2. `run_s10_news` duplicates lines, then cuts to 24 (`sim-session/src/ticker/gd_bridge.rs:346`).
3. The ticker sets the open-tournament flag on a fixed 20-season cycle and overwrites the evergreen one (`sim-session/src/ticker/helpers.rs:408`).
4. `beast_tide_ready` is written but never read (`demographics/beasts.rs:182`).
5. `classify_good_class` guesses the class from the name (`provinces/provinces_season.rs:690`); v1 uses data.
6. No live caller for `map_change::scar` (`provinces/map_change.rs:347`), `curate_showcase_yearly` (`economy/pavilion.rs:211`), `construct_or_upgrade` (`provinces/buildings.rs:180`), `resolve_ruin_delve` (`agency/dynamic_ages_ruins.rs:69`) or project perks (`provinces/great_projects.rs:145, 162`).
7. Province raids, blights and tides made up 4,108 of about 8,000 news lines in 100 years.
8. `apply_intermarket_flows` links only neighbouring entries in the sorted market list (`economy/world_economy.rs:437`).
9. The quest view always shows stage 0, because it reads a number as text (`sim-session/src/views/story.rs:34-39`). The objective is also empty.
10. With no named heir and no living child, `succeed_life_cmd` hands the player the first living person in the world (`sim-session/src/actions/story.rs:627-633`).

---

## Suggested fix order

1. **Contained fixes:** P0-1 (tie names), P0-4 (choice IDs), P1-2 (`kill_npc`), P1-17 (teleport), P1-1 (succession).
2. **Gate:** P1-23, so later fixes are measured.
3. **Player loop:** P0-3, P0-5, P0-6, P0-8, P1-21.
4. **World:** P0-7 with P1-10 and P1-11, then P1-3 and P1-4, then P1-6 to P1-9.
5. **Content:** port the handlers for P0-2 and P0-9, then P1-13, P1-15 and P1-16.

Land P0-4 before or with P0-3. Otherwise players will receive events whose choices do not work.

## Reproducing

Send one JSON object per line to `sim-cli.exe post --seed 11`. A command is `{"kind":"command","command":{"kind":"pass_season","observer_only":false},"locale":"en"}`; a view is `{"kind":"view","view":{"kind":"quests_state"},"locale":"en"}`. Start with `load_game_data_files` (every file under `assets/data`), then `new_game` with preset `standard`.

| Finding | Commands |
|---|---|
| P0-1 | `interact_npc` with a bond verb, `pass_season` ×2, view `relationships` |
| P0-3 | `pass_season` ×120 as a played character, view `pending_modal` each time |
| P0-4 | `enable_sandbox_mode`, `god_mode_op` with `trigger_event`, view `pending_modal`, `resolve_event_choice` with the last `c{N}` |
| P0-5 | `pass_season`, `quest_action` `accept`, then `deliver` each season |
| P0-6 | `market_trade` with `side: sell`, `good_id: artifact1`, empty inventory |
| P0-7 | `pass_season` ×8 as observer, view `market_detail` for `mk:s1` to `mk:s7` |
| P0-8 | `god_mode_op` with `relocate_npc` to an open auction, `auction_enter`, `auction_bid` at reserve, then `auction_extra_op` with `auction_proxy_bid` |
