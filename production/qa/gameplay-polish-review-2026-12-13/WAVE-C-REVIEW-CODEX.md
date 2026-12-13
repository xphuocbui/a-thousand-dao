# Ten Thousand Daos · Independent post-Wave C review

**NEEDS FIXES** · 2026-12-13 · Live working tree against `424313c4d` · Godot 4.7.1

| P0 | P1 | P2 | P3 | Total |
|---:|---:|---:|---:|---:|
| 0 | 5 | 13 | 2 | 20 |

**Release recommendation** — Hold Wave C. Selecting a named Foreseen formation can erase the saved layout. Two other visible build controls never affect combat. Several fight paths bypass or discard the player's preparation, and the UI violates the existing frontend integration gate.

## Scope and evidence

Found the baseline, live UI and gameplay sources, native combat implementation, packed Way data, both UI catalogs, ADR-0005/0006, relevant tests and the supplied [crawl](ui-crawl-wave-c.json). Reviewed the working tree directly, including unchanged consumers reached by the changed code. No other review reports were used. Findings below are verified by source or data inspection. Reproduction steps are proposed regression cases. No game, test runner, exporter or catalog generator was launched during this read-only review. Runtime timing, screenshots, physical save reloads and the reported CI results were not independently reproduced.

The crawl records 675 visits, zero text and runtime findings, zero orphan delta and five layout intersections. All five are the onboarding hint against section tabs in the same early English 1920×1080 Abode monument view. This evidence does not establish their introduction in Wave C. They are excluded from the counts. A screen visit does not exercise a button through settlement.

Paths below are repository-relative. P0 denotes a demonstrated catastrophic failure, P1 a release-blocking core behavior or existing gate violation, P2 a material correctness or usability defect, and P3 a localized presentation defect. Each numbered item counts once.

## P1 · Required before release

### 01 · Selecting a named formation clears the saved Foreseen preset

`src/ui/fight/fight_screen.gd:2665,2704-2710` sends `{"preset_id": pid}`. `src/ui/greybox/map_screen.gd:5709-5722` accepts only `diagram_id` or `id`, defaulting to an empty string. That is a valid, successful request for Plain Row. `src/gameplay/session/game_session.gd:6611-6620` clears both `diagram_preset_foreseen` and `diagram`, including custom placement. The refresh reads this cleared selection back at `src/ui/fight/fight_screen.gd:1586-1590`.

**Fix and verify** — Use one field across emitter and handler. Reject an absent ID and reserve an explicitly empty ID for Plain Row. Avoid rebuilding a saved custom placement when reselecting it at `game_session.gd:6632-6641`. Exercise a named preset, a missing field, reselection, cancel and explicit Plain Row through the actual signal. Assert saved placement and the fight's applied diagram.

### 02 · Guard and Plain-Row priority stop at persistence

`src/ui/windows/character_window.gd:4501-4515` emits both actions. `src/gameplay/session/game_session.gd:6920-6935,6961-6984` writes `interaction_flags`. `src/ui/greybox/map_window_router.gd:122-126` reads them back. Neither key has a consumer in the combat compilation path. The ordinary and item-swap builders assemble arts in `src/gameplay/combat/fight/fighter_compiler.gd:1019-1028,1109-1118,1744-1764,1818`. `src/gameplay/combat/fight/build_file_compiler.gd:1635,1687-1688` passes through guards already on an art. Native combat actually checks those conditions and the user flag at `native/fight_core/src/fight_engine.hpp:2826-2828,2850-2854`. A saved low-health guard therefore cannot hold a cast at full health. Reordering also leaves the compiled order unchanged.

**Fix and verify** — Apply validated per-art overrides and stable eligible Plain-Row ordering in one shared build step. Preserve diagram assignments, mandatory conditions and automatic defaults. Enforce the allowed condition count and refresh ratings after build changes. Extend `tests/unit/ui/wave_c4a_live_router_wiring_test.gd:160-190` beyond its readback assertions. Check compiled guard, user flag, first eligible cast, guard miss reason, reset, item preview and reload.

### 03 · Events can skip the only opportunity to change companions or formation

`src/ui/greybox/map_screen.gd:5003-5018` checks consumables, Dao choices and charged Phù Bảo only. At `5952-5968`, cached odds plus a false result dispatch the choice immediately. A player with only a controllable beast, a swarm or another selectable formation loses the preparation step even though `src/gameplay/session/game_query.gd:6552-6556` supplies those options.

**Fix and verify** — Include enabled beast and swarm rows and a selectable alternative preset in the predicate. Keep Blind and the single inert Plain Row case fast. Test each option alone with an already populated `fight_odds` dictionary. No fight should start before confirmation when a choice exists.

### 04 · Spar, challenge and quest fights ignore accepted preparation and can leak it into a later fight

The non-event overlays open at `src/ui/greybox/map_screen.gd:5048-5061,6641-6657`. Their toggles update session state at `src/gameplay/session/game_session.gd:4710-4714,4768-4772`. Yet the quest call at `9600-9608` stops at `no_heal`, leaving `fight_prep` empty at `src/gameplay/events/event_resolver.gd:1455-1464,1485-1487`. Both social verbs use `src/gameplay/interaction/interaction_service.gd:592-593,1380-1387`, which compiles without prep. That path returns only a spar summary at `1494-1506`, so the replay branch at `map_screen.gd:5141-5164` has no `fight_view`.

Quest cleanup clears only belt fields at `game_session.gd:9624-9628`. Cancel clears UI bookkeeping at `map_screen.gd:2224-2246`. The unresolved overrides remain available to a later event at `game_session.gd:4790-4798,9075-9078` or sect duel at `10596-10600`.

**Fix and verify** — Scope prep to the pending encounter. Supply the same effective snapshot to the quest and social compilers, serialize the actual spar result once, and clear one-fight overrides on settlement or cancellation. Keep nonlethal meter rules. Bench a beast and change a swarm separately in all three routes. Compare participants and replay against the next untouched encounter.

### 05 · New UI reads violate the GameSession facade and its integration test

`src/ui/greybox/map_screen.gd:2143-2148,3527-3561,3589-3619,4419-4428,4481-4488,4621-4623,5358,13750` reads live tree, player, database, knowledge, time and preference fields. `src/ui/greybox/map_window_router.gd:554-563` reaches into the membership service and database. These are outside ADR-0006 decisions 2–4 (`docs/architecture/adr-0006-game-session-facade.md:119-123,145-153`). The existing test derives its allowlist from documented methods and rejects other member names at `tests/integration/ui/ui_frontend_rule_test.gd:14-26,70-83,123-145`. Even a direct `session.db.peek_record` fails that rule. This is a source-level gate failure prediction, not a claimed test run.

**Fix and verify** — Move these reads behind focused GameQuery functions returning copied, visibility-filtered data. Retain the busy guards. Run the existing frontend test unchanged and compare serialized state and RNG before and after each query, including empty and post-death states.

## P2 · Correctness and usability

### 06 · Initial Foreseen odds lose their probability and can display “Even”

`src/gameplay/session/advisor.gd:2361-2377,2398-2411` sends `mode=trial_fights`, `chance`, wins, sample count and interval fields. `src/gameplay/session/game_query.gd:6030-6067,6558-6561` retains `samples` but strips the mode, chance, `p_hat`, wins and interval fields. The remaining nonempty object reaches the qualitative branch at `src/ui/fight/fight_screen.gd:2327-2338,2356-2358,2384-2393`. `src/ui/hud/hud_readouts.gd:191-200` defaults to even. Recalculation instead pushes raw odds at `src/ui/greybox/map_screen.gd:13484-13489`.

**Fix and verify** — Normalize both initial and refreshed odds with one safe schema. Allow validated trial mode, numeric probability, sample and interval fields. Derive display text locally and retain the secrecy filter. Pass a real 2/24 Advisor payload through both paths and check the same percentage and interval before and after refresh.

### 07 · Recomputed odds do not simulate the selected companions

`src/gameplay/session/advisor.gd:2427-2445` copies talismans and the safety latch, then returns without adding the session's beast or colony overrides. The optional explicit prep at `2478-2479` is absent from the normal map job at `src/ui/greybox/map_screen.gd:13465-13477`. Trial compilation reads `opts.fight_prep` at `src/gameplay/events/event_resolver.gd:1254-1256,1620-1623`. Actual event combat receives the overrides at `src/gameplay/session/game_session.gd:9075-9078`.

**Fix and verify** — Feed a copied effective prep snapshot to the trial and its cache key. Compare compiled companion IDs and deployed counts for prediction and combat. An unchanged win percentage alone cannot prove equivalence.

### 08 · Non-event opponent intel lacks its target and refresh can upgrade an Ambush

`src/ui/greybox/map_screen.gd:5049-5057,6644-6653` calls the query with index −1 and appends the enemy ID afterward. At `src/gameplay/session/game_query.gd:6507,6534-6556` the query has already determined visibility and built intel. An empty target produces unavailable intel at `6124-6135`. `src/ui/fight/fight_screen.gd:2496-2507` then describes an unknown Ambush even for a known Foreseen opponent. The pending dictionaries do not store the expected `enemy_id` or situation. Refresh at `map_screen.gd:5741-5752` defaults to Foreseen and drops non-event odds. This also bypasses target-aware redaction at the DTO boundary. No visible secret boss name was demonstrated.

**Fix and verify** — Store encounter identity and situation together, pass the target into GameQuery before redaction, and refresh through that same path. Test a known spar, secret quest target and Ambush quest before and after changing preparation. Verify the secret DTO omits identity and the Ambush retains its restrictions.

### 09 · A second edit during odds calculation can appear saved while being dropped

Beast and swarm handlers change local state before emitting at `src/ui/fight/fight_screen.gd:2779-2784,2828-2832`. While odds recalculate, Begin is disabled at `1870`, but formation and companion controls still use only their normal predicates at `2684,2762,2810,2864`. `src/ui/greybox/map_screen.gd:5687-5689` silently returns while the job runs. Completion only updates odds at `13488-13489`. The overlay rebuild at `fight_screen.gd:1628-1633` can therefore retain an unaccepted edit.

**Fix and verify** — Disable edits while pending or queue the latest change, then rebuild from authoritative prep. Rapidly change two colonies during one preview and compare both displayed counts with the fight snapshot.

### 10 · Alarm-upgraded Foreseen encounters use inconsistent eligibility

`src/gameplay/events/event_resolver.gd:584-591,1324-1334` upgrades a home Ambush to Foreseen. The overlay uses that effective situation at `src/ui/greybox/map_screen.gd:5952-5961`. The setter gate at `src/gameplay/session/game_session.gd:4643-4655,4666,4739` scans raw situations across all choices. A lone raw Ambush is refused. With another Foreseen choice the gate can pass, but `9064-9069,9077,4794-4797` strips overrides using the raw selected situation.

**Fix and verify** — Use the selected choice's effective situation throughout UI, validation, prediction and settlement. Test with and without an alarm, and with a second unrelated Foreseen choice.

### 11 · Formation controls can show the previous build after reload or refusal

`src/ui/windows/character_window.gd:238-239,4461-4478,4490-4492,4501-4515` seeds order only once, accumulates IDs and gives local guard choices precedence over the refreshed DTO. Both local caches change before acknowledgement and are never cleared in this window. A removed middle art can absorb a reorder step. A reused window can show another save's guard for the same art.

**Fix and verify** — Derive both controls from each refreshed DTO, prune absent IDs and separate temporary edits from committed state. Reuse the same window across two saves with different orders and guards, then reject an edit and remove an art.

### 12 · Both autopsy tabs double-count Ward Qi

`native/fight_core/src/defence_path.hpp:245-255` adds the same payment to cumulative `ward_paid` and the hit's `ward_drain`. `src/gameplay/session/game_query.gd:5451,5475,5494-5495,5662-5668` exposes both. `src/ui/fight/fight_screen.gd:7203-7208` and `src/ui/fight/fight_playback.gd:512-520` add the two. A single fully logged 20-Qi payment becomes 40 on the verdict and in the expenditure chart.

**Fix and verify** — Use the final counter when available and the sum of hits only as a fallback. Share the calculation across tabs. Test one hit, partial logging, zero spend and an older replay without the final counter.

### 13 · Two implemented Way effects are labeled inactive

The data scan matched 625 notable and 19 capstone rows to `not_run` effects. All 19 packed capstone rows match HEAD exactly. However, the flag describes combat-engine execution. `assets/data/combat_effects.json:16281-16292,87913-87924` marks Innate Understanding and The Avatar Walks. `src/gameplay/dao/dao_way.gd:28-32,1377-1404,2373-2375,1641-1643` recognizes these outside combat, increases the offer size and allows a fifth Way. `src/ui/dao_do/way_graph_view.gd:725-744,1187-1188,1238-1239,1969-1970` still renders “not yet active” from `assets/l10n/ui/en.po:18843-18847` and the corresponding Vietnamese text at `assets/l10n/ui/vi.po:18843-18847`.

**Fix and verify** — Keep the restored data. Distinguish implemented out-of-combat rules, partial support and unimplemented effects in the view. Exercise both live effects and one genuinely inactive capstone in EN and VI.

### 14 · The current auction's Watch button cannot unwatch it

`src/gameplay/economy/market_auctions.gd:311-331` writes the auction record. The continental query reads that bit at `src/gameplay/session/query_market.gd:1395,1420`, but the single-auction DTO at `847-878` omits it. `src/ui/greybox/map_window_router.gd:192-224` adds continental rows only. `src/ui/windows/auction_house.gd:666-683` therefore always defaults the current auction to false and requests true. The same auction's continental row at `1909-1922` can disagree.

**Fix and verify** — Supply the same resolved watch state on both DTOs and refresh both after mutation. Watch in the list, open the detail, unwatch there, reload, and confirm the warning and wake behavior agree.

### 15 · Travel and ripening warnings use the wrong time horizon

`src/ui/greybox/map_screen.gd:5464-5482` supplies the travel posture or recipe ID. `src/gameplay/session/game_query.gd:10227-10237` drops the posture, passes only the season to travel estimation, and substitutes a default year for recipe-specific retreat duration. Actual travel uses the posture and utility flags at `src/gameplay/session/game_session.gd:2250-2257`. The retreat runner uses `min(projected, cap)` at `src/gameplay/session/session_multi_runner.gd:1735,1784-1786,1805-1816`. The incorrect duration feeds deadlines, auctions and upkeep at `game_query.gd:10264-10268,10299-10302,10322-10329`.

**Fix and verify** — Reuse the committed travel options and the read-only recipe preview's invocation duration. Test a deadline between the fastest and safest arrivals, a travel talisman and a watched auction after one year but inside a longer retreat.

### 16 · The war lens always reports a zero score for live wars

`src/gameplay/sects/sect_politics.gd:1649-1658,1965,2010-2016` initializes, updates and resolves wars with `ws`. `src/ui/greybox/map_screen.gd:4433-4444` reads `score` with a zero fallback and displays it from both sides.

**Fix and verify** — Project the signed live `ws` in the diplomacy query. A war with +7 for the attacker should show +7 and −7 on the corresponding territories, then update after a simulation step.

### 17 · New action callbacks execute synchronously on the UI thread

`src/ui/greybox/map_screen.gd:3634,3646,5693-5698,5702-5707,5721-5722,5758` invokes `session.run(...)` directly. `src/gameplay/session/game_session.gd:9745-9748,9766-9773` executes the callable and checks achievements inline. Diagram changes also call `_sync_and_rate` at `6615,6641`. The normal job path at `map_screen.gd:6724-6729` is bypassed, including its completion handling. This violates ADR-0006 decision 6 at `docs/architecture/adr-0006-game-session-facade.md:170-176`. No frame-time estimate is inferred.

**Fix and verify** — Dispatch these commands through BackgroundCall and refresh after finish. Preserve warning, achievement and overlay handling. Test input while a job is pending and assert that no session reads occur before completion.

### 18 · Structured conflicts can hide harder preflight errors

`src/gameplay/session/game_query.gd:10238-10246,10341-10365` emits unreachable, unsafe and insufficient-time errors alongside warnings. `src/ui/greybox/map_screen.gd:5775-5783` excludes zero-season failures, and `5855-5898` suppresses every remaining warning after rendering any quest, auction or upkeep row. The same Proceed Anyway button at `5909-5918` is used even for an error. For example, a deadline conflict can mask insufficient focus time.

**Fix and verify** — Deduplicate by warning code, preserve each independent reason, and separate action-blocking errors from overridable risks. Test a combined deadline and insufficient-time case and an unreachable destination. Check the message against the action's actual refusal.

## P3 · Presentation

### 19 · Live strings bypass the Vietnamese catalog

`src/gameplay/session/game_query.gd:6421-6424,6474-6477` supplies both names, but `src/ui/fight/fight_screen.gd:2665-2669` selects only `name`. The supplied English “Plain Row” prevents fallback to the translated key at `assets/l10n/ui/vi.po:5654-5655`. `src/ui/fight/fight_playback.gd:493,520` inserts literal “Fatigue” and “Ward” into chart rows displayed verbatim at `fight_screen.gd:7457-7464`. `src/ui/greybox/map_screen.gd:5895-5898` displays English warning text directly from `game_query.gd:10346,10356,10364`.

**Fix and verify** — Pass stable IDs and parameters to the UI, resolve names and warnings through Loc, and reuse the localized Plain Row key. Switch EN → VI with a preset list, both chart entries and a standalone warning visible.

### 20 · Locked colony deployment offers controls that the session will refuse

`src/gameplay/session/game_query.gd:6368-6389` permits deployment whenever a non-Blind colony is awake and populated. `src/ui/fight/fight_screen.gd:2810,2856-2876` enables increase and Max from that flag. `src/gameplay/session/game_session.gd:4750-4754` rejects a positive deployment for an heirloom lock or excessive tier. The player learns the reason only by trying.

**Fix and verify** — Share eligibility logic and expose a localized reason via TooltipLayer. Allow clearing to zero where legal. Check an awake locked colony, an over-tier colony, a dormant colony and an eligible one.

## Checks that held and limitations

- **Succession and endings.** `src/ui/windows/succession_screen.gd:437-445,1563-1573` carries priority, inheritance and reattunement options. `src/ui/greybox/map_window_router.gd:86,369-370` binds the ID and dictionary intact. `src/gameplay/session/game_session.gd:9664-9665` forwards both to `src/gameplay/session/session_succession.gd:707-718`. The preview callback at `src/ui/greybox/map_screen.gd:2149-2156` is busy-guarded. Ascension victory, failure and retirement reach life settlement at `game_session.gd:7975,8011,8075,9651-9652`. Continue and One-Life branch at `session_succession.gd:401-404`. Direct and post-wave UI transitions exist at `map_screen.gd:7004-7022,11185-11200`. No missing branch was found by inspection. Verify both modes with ritual enabled and bypassed, failure, retirement and a pinned heir in a live run.
- **Persistence.** `src/gameplay/character/character.gd:675-676,1610` serializes and restores the interaction flags. `src/gameplay/session/session_persistence.gd:44,75,405,483,523-528` saves the database and wake preferences and reconstructs the player and preferences. Wake keys match `src/ui/windows/focus_comparison.gd:51-58` and `src/gameplay/session/session_multi_runner.gd:14-21,605-618,887-906`. The watch bit lives on the auction record. These paths support persistence. Findings 02, 11 and 14 explain why correct storage can still produce incorrect play or display.
- **Replay and secrecy.** Native rhythm rows and missed-cast summaries have consumers at `native/fight_core/src/fight_engine.hpp:6020-6042`, `src/ui/fight/fight_playback.gd:299-318,545-585` and `src/ui/fight/fight_screen.gd:7324-7345`. The seek button changes playback time. No manual mid-fight cast or new spatial combat rule was found. Sect and tournament results attach replays at `game_session.gd:10371-10381,10484-10492` and dispatch at `map_screen.gd:6922-6935`. The event query masks known secret IDs and returns veiled intel at `game_query.gd:6006-6027,6081-6102,6537-6555`. Finding 08 concerns the separate non-event path.
- **Localization and tooltip checks.** Compared with HEAD, both UI PO files add **523 distinct nonempty msgids** and remove none. This is the entire working-tree difference, not a lane-specific count. EN/VI placeholder sets matched on the additions. A static scan of direct literal calls found no missing named parameter in the checked additions. Dynamic calls and rendered truncation still need live inspection. No new built-in `tooltip_text` assignment or raw emoji was found in the UI/catalog additions. This agrees with the TooltipLayer approach in `docs/architecture/adr-0005-tooltip-layer.md:75-90`.
- **Test priority.** Start with findings 01–05. Use real UI signal payloads and the production compiler, compare preview and settled participants, then check save/load using a reused window. Include paired EN/VI 1280×720 captures of War Room, scorecard, conflict warnings and both endings. Re-run the frontend rule and the balanced suite before approval. No implementation or test changes were made as part of this review.
