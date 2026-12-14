# Phase 0 independent review — Living World, Observer & God Mode

14 December 2026 · Current working tree · Godot 4.7.1 · Standard workflow · Independent combined design, UX, architecture and consistency review

**Hold Phase 0 exit.** Keep ADR-0017 Proposed. First agree on the detached save and identity transaction, world fight playback and economic invariants. Then make the clock and agency tests executable against those decisions.

| Track | Verdict | Deciding issue |
|---|---|---|
| GDD #50 | **MAJOR REVISION NEEDED** | A replay can contradict the recorded winner. Detachment, accounting and sandbox entry have incompatible outcomes. |
| GDD #51 | **MAJOR REVISION NEEDED** | The concurrency guarantee fails from an empty start. Actor ownership, travel coverage and historical retention lack enforceable rules. |
| UX Spec | **NEEDS REVISION** | The seven surfaces address the core player needs. Combined layouts, focus, visibility and irreversible actions need revision. |
| ADR-0017 / Architecture | **FAIL** | Conflicting persistence, profile, tick and worker contracts block implementation. |
| Consistency | **CONFLICTS FOUND** | Different keys, enums, formulas, entry points and story dependencies would produce incompatible implementations. |

**Counts** — P0 10 · P1 25 · P2 8 · P3 4. Each numbered issue counts once, including its cross-document evidence. P0 blocks acceptance, P1 needs resolution in the affected contract or story, P2 and P3 are recommendations.

**Coverage and limits.** I reviewed both GDDs, all seven UX surfaces, ADR-0017 and the plan in full, the requested amendments and Art Bible §§1–4, 12 owned formula entries and 11 owned constants plus shared registry facts, and the relevant code and data paths. Both GDDs contain all six applicable standard sections. I checked the optional UX and feel sections too. This is a static review by one delegated reviewer. No additional director sign-off, engine run, screenshot validation or performance measurement is claimed. Code citations identify integration work in the existing game. Proposed APIs are assessed against the changes needed to support them.

**Traceability.** The sets of IDs at `design/gdd/observer-god-mode.md:259-276` and `design/gdd/npc-agency-and-arcs.md:276-291` match `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:362-390` and `production/plans/living-world-observer-god-mode.md:279-317` exactly, 18 OG plus 16 NA. All 34 have proposed mappings. None of those mappings by itself establishes passing evidence. The dependencies on the accepted RNG, facade, UI save, persistence and simulation decisions precede ADR-0017. Resolve their conflicts before acceptance. The system boundaries at `docs/architecture/architecture.md:50-105,139,190-206` still need an observer job path, an S8.3 owner and the new read contracts.

## P0 — Blockers

### P0-01 Detached sessions cannot use the prescribed Spring and HUD paths

`docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:81-89,120` `design/gdd/time-and-turn.md:251-256` `src/gameplay/session/game_session.gd:400-449,522-538,771-786,1653-1664,12829-12843` `src/gameplay/session/game_query.gd:185-196,1914,1982-1985,7866` `src/ui/greybox/map_screen.gd:2628-2635,2688-2689,3022-3045` `src/gameplay/world/world_ticker.gd:28-32,282-295,589-596`

A new game rolls a character, adds a person, grants perks and initializes discovery. The proposed observer loop calls `_yearly()`, which immediately reads `player.sect_id`. Ratings request a player sheet. Map refresh exits before updating the date when the player DTO is empty. Person and place queries still dereference the player. The ticker already gets its ID from `_db.player_id()` and checks nonempty beast ownership. Merely hoisting another ID cannot fix this.

**Fix.** Branch after world setup and before character creation. Separate world rollover from mortal stipends, pass null player and sheet to the world rating planner, rebind `ticker.player` on every transition and update the database player index. Provide an observer refresh path with no player anchor, omniscient visibility and disabled mortal actions. Verify fresh, released and bereaved starts through Winter → Spring, with ratings on/off, wild beasts, hidden sites, a person sheet and a save/load. Compare the four ticks to a playerless reference.

### P0-02 The detached save contradicts the mandatory player check

`docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:387-393` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:69-77,88-96,178` `design/gdd/save-load.md:141,168,196,214,224,280` `design/registry/entities.yaml:9508-9519` `src/gameplay/session/session_persistence.gd:33-43,121-128,164-193,247-253,314-369,486-517,548-600` `src/ui/greybox/map_save_coordinator.gd:117-122,289-318,361`

The registry omits `observer`, ADR-0017 shortens the old set by omitting `succession`, and the save spec still mandates an existing person. Serialization dereferences the player, disk save refuses null, loading requires the row and hydrates it unconditionally. The sidecar allowlist drops the new state. Two detached states share the same flags and the post-death discriminator conflicts with a live clock.

**Fix.** Define the complete status enum `active | succession | ended | observer`. Require observer status iff the typed flag is true, the ID is explicitly empty, there are no living player flags or pending decisions and the clock is runnable. Persist a detached origin such as `start | detach | post_death`. Keep old mortal validation, version and `w_meta` checks intact. Branch before person validation and skip every player-only initializer, migration and message. Round-trip all five modes through disk and sidecar, including sandbox indication, plus existing ended and succession saves. Reject contradictory tuples before replacing any live session or workers.

### P0-03 Post-death observation can strand an estate and stop ratings

`design/gdd/observer-god-mode.md:27,77-80,260` `design/ux/observer-and-chronicle.md:82` `design/gdd/codex-karmic-carryover.md:55-69` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:88` `src/gameplay/session/game_session.gd:808-817,12829-12832` `src/gameplay/session/session_succession.gd:283-319,999-1015,1227-1244`

Continue can hold assets for succession. Clearing the body first bypasses held estate, abode and companion settlement. Leaving `life_over` true makes the blocker report a finished life and inhibits rating starts. A possessed death must retain sandbox status even though the UX routes death to the non-sandbox state.

**Fix.** Finish eligible mortal death awards once, settle any held estate through the existing end-playthrough helpers while the old character exists, clear the former player flag and succession-only state, archive the deceased ID, then activate the detached clock. Route sandbox deaths to `OBSERVER_GOD`. Test both death modes, repeated requests and reload with held money, auction lots, companions and an abode. Assert exactly one distribution and no later heir claim.

### P0-04 Possession and release need a reversible identity and purse handoff

`design/gdd/observer-god-mode.md:64-68,187,272` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:89-96` `production/plans/living-world-observer-god-mode.md:165-171` `src/gameplay/session/session_succession.gd:749-765,793-816,1132-1152` `src/gameplay/session/game_session.gd:641-690` `src/gameplay/world/world_db.gd:1691-1731,1881-1899` `src/gameplay/economy/money_ledger.gd:12-14,56-90`

The heir path uses `Character.from_dict`, not the cited `Character.from_world_record`. It transfers a float NPC purse into whole player stones, handles the remainder and resets life fields. Sync rebuilds a row from the character and preserves selected fields. A flag flip alone changes world money and can discard travel, arc, watch or NPC-only metadata. Leaving both the player and agency in charge can move the same person twice.

**Fix.** Factor a neutral hydration helper. Flush deferred fields, snapshot NPC-only state, transfer money through the existing player boundary with a defined remainder policy and book the inverse on release. Define who advances the remaining ETA during mortal turns, resolve the active arc once, restore retained fields after sync and rebind indexes, knowledge, rating and ticker references atomically. Reject direct host-to-host possession. Test repeated release/repossess with a fractional purse, gear, live war, injury, travel and saves on both sides. Check world plus player totals and the number of living player flags after each step.

### P0-05 Formula B would fail conservation in an ordinary season

`design/gdd/observer-god-mode.md:94,124-142,190,268` `design/gdd/regional-economy-trade.md:539-565,615` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:107-110,272-274` `design/registry/entities.yaml:4157-4172` `src/gameplay/economy/money_ledger.gd:12-14,260-309,457-488` `src/gameplay/world/world_ticker.gd:275-285`

Formula H's equation still omits divine flows although its table adds them. Formula B substitutes `W_start/W_end`, `auction_net`, `burn_upkeep` and `burn_dead` for the actual books. It loses `player_net` and several burns. A transfer of 10 to the player alone yields a spurious −10. The registry gives a nonnegative inclusive range for a signed residual. Integer returns lose a drain of 0.75 from a 0.75 purse. The next S1 resets books, so follow-up checks alone can miss the edit.

**Fix.** Use one equation, `gap = (M_now − M_start) − (sum(minted) − sum(burned) − player_net)`. Use `mint(..., "divine_faucet")` and `burn(..., "divine_sink")` exactly once and return the realized float. Keep command inputs integral, clamp to 0…1,000,000 then to available funds, reject nonfinite values, and treat zero as a no-op. Check `abs(gap) < 1e-5` immediately before S1, after reload and for 20 ticks. Include fractional, empty and over-cap balances, a treasury, a player transfer, unrelated burns and repeated grants. The 500 → 1,000,500 → 500 example is correct but cancels opposing errors.

### P0-06 A world roll has no full combat transcript to replay

`design/gdd/observer-god-mode.md:46-47,267` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:139-146,322-326,347-348` `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:406` `design/ux/observer-and-chronicle.md:283-284,404` `src/gameplay/world/world_ticker.gd:995-1030` `src/gameplay/combat/ranking/rating_service.gd:1174-1195` `src/gameplay/combat/fight/combat_service.gd:31-34` `src/gameplay/world/cast_life_engine.gd:1641-1762`

S5 resolves a probability roll or a power duel. S8.3 explicitly prohibits full combat. Neither a winner nor the roll is a `FightRequest`. The current cast outcome path also needs an explicit duel producer. Later re-compilation can change the participants even within the same season after injury, death or loot. A winner badge cannot reconcile a contradictory animation. Two identical erroneous replays pass OG-09. A FIFO index or a pair and date can point to another fight.

**Fix.** Preserve O(1) world resolution. Give each duel an immutable event/replay ID and resolver type. For abstract fights animate a clearly labelled deterministic reconstruction constrained by frozen participants, recorded result and key beats. For live forced fights retain a bounded, versioned pre-resolution input or authoritative compact playback record. Obtain design approval for reconstruction semantics if exact full logs are required. Compare to the original outcome and, for full fights, original log hash after gear changes, death, reload, two same-season meetings and eviction. Never consume a further session draw. Expired IDs must fail harmlessly.

### P0-07 Rating throttling can change history and miss auction work

`design/gdd/observer-god-mode.md:35-36,148-160,265` `design/gdd/time-and-turn.md:254-256` `design/gdd/living-world-tick.md:86` `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:411-413` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:128-131` `src/gameplay/session/game_session.gd:12829-12843,12874-12919` `src/gameplay/combat/ranking/rating_service.gd:811-820,951-959,990-991,1175-1195` `src/gameplay/combat/ranking/season_batch.gd:370-403`

Speed and pause timing control batch planning. Ratings feed world duel odds, and the batch also schedules T−2 auction mirror evaluations. Skipping those plans can change the simulation. `_roll_ratings()` shifts current to previous and applies the old previous. Starting a catch-up alone neither applies it nor prevents replacing a pending handle. No save field defines the last applied season.

**Fix.** Separate authoritative seasonal ratings and auction work from optional display refresh. Apply the 1/4/12 stride only to work proven irrelevant to outcomes, or specify an approved deterministic simulation policy independent of UI speed. Track planned, pending and applied season IDs, drain in order, coalesce catch-up by season and apply before declaring freshness. Preserve the cursor and outstanding work on save. Compare world, auctions and RNG across Step, 1×, 4×, 10×, auto-pause and reload with identical simulation actions. Include ratings disabled and a drop with both batch slots occupied.

### P0-08 Action delivery and worker ownership conflict

`docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:54,93-96,102,120-135,242,284-285` `production/plans/living-world-observer-god-mode.md:151,232,329` `design/ux/observer-and-chronicle.md:321-324` `src/gameplay/session/game_session.gd:11311-11346` `src/ui/greybox/map_screen.gd:1171-1190,5304-5319,6107-6122` `src/ui/turn/turn_controller.gd:55,450-454` `src/ui/turn/background_call.gd:22-32,51-54` `src/gameplay/combat/ranking/rating_worker_pool.gd:45-70,98-117`

`GameSession.run` replaces returned `events` with its internal queue and bumps the revision. The illustrated direct return can silently lose the pause, possession or detach event. The plan has a headless kernel inspect UI busy state and emit signals. The UI uses `turn.resolving` and MapScreen job state, with no specified `is_resolving()` method. Blocking every click also blocks the advertised immediate pause.

**Fix.** Make the existing map job dispatcher the sole owner of desired speed, scheduling, busy state and queue. Snapshot `observer_step(speed_id, auto_pause_prefs)` and action data before launch. Publish through the session event queue exactly once and let the wrapper own revision changes. Keep Pause and cached pan/zoom live, defer fresh reads, reject stale target revisions and reconfirm destructive actions after joining. Stop dispatch on errors, load, close or cancellation. Join the session job and cancel/finish rating batches before teardown. Test failed start, rapid Pause/Step/Save, queued target death, close and release-worker failure with zero duplicate events or late writes.

### P0-09 Arc concurrency fails at startup and after large closures

`design/gdd/npc-agency-and-arcs.md:49,85-87,165-175,182,212,282` `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:388` `production/plans/living-world-observer-god-mode.md:30,232-240,265` `design/registry/entities.yaml:4273-4286`

An empty legacy collection can have at most 6 after one season, 54 after nine, 60 after ten and 70 after twelve with no closures. At 70, closing 17 and seeding six leaves 59. A target of 70 cannot reach 80 through this formula alone. No rule limits manual triggers, ripples or repeated paused commands against the same seasonal allowance.

**Fix.** Separate the hard maximum of 80, target of 70 and measured 60–80 operating band. Specify fresh-world initialization and a legacy warm-up, a persistent per-season admission counter shared by all sources, deterministic overflow deferral and a recovery window after mass closure. If the band must always hold, define an approved bootstrap and reserve mechanism first. Test counts at 0, 64, 69, 70, 80 and above, shortages, simultaneous losses and paused save/reload. Require at least one identified post-1349-born lead in each late run.

### P0-10 A shared actor lock has no producer or collision policy

`design/gdd/npc-agency-and-arcs.md:59,81-87,204,228,283` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:151-153,163` `production/plans/living-world-observer-god-mode.md:205,232-234,332` `src/gameplay/world/world_ticker.gd:1197-1278` `src/gameplay/world/cast_life_engine.gd:48-105,115-142,800-849,1032-1061,1403-1428`

CastLife creates a private context and returns event IDs. Its actor selection cannot reserve participants for another engine. Scripted events, procedural marriages, evergreen changes and co-location can also touch those actors. A late S8.3 check cannot undo conflicting commitments. A dead, courted or possessed actor may instead be skipped forever if locks suppress cleanup.

**Fix.** Create one tick-owned context before S8, pass it through all relevant writers and reserve every required actor atomically before commit. Give invalidation and death cleanup priority, then existing scripted/courtship commitments, due arc stages and new encounters in a stable ID order. Defer valid losers with a retry deadline. Resolve courtship using the real player ID, flags and absolute season. Persist active membership separately from seasonal locks. Test overlapping pairs, a shared secondary actor, a procedural wedding, a possessed lead and a death between checks. Require one compatible transition per actor, one fallback and one S8b drain.

## P1 — Concerns, inconsistencies and code-contract gaps

### P1-01 Unify the four frontend fields and their defaults

`docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:394-398` `design/gdd/save-load.md:12,228,248,402,521` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:179-185,292` `design/ux/observer-and-chronicle.md:66,81,87,171,214,245,447,512` `production/plans/living-world-observer-god-mode.md:120` `src/ui/greybox/map_screen.gd:9849-9897,10026,10666-10671` `src/ui/greybox/map_save_coordinator.gd:189-218`

ADR-0011 and Save/Load use `observer_autopause_prefs` and only three running speeds. ADR-0017 and UX use `observer_auto_pause`, also allow `pause` and add two fields. ADR-0017 defaults travelers to watched everywhere. The plan assigns preferences to session persistence.

**Fix.** Retain accepted `observer_autopause_prefs` as a map of allowlisted booleans. Persist `observer_clock_speed` as the last running speed from `1x | 4x | 10x`, default `1x`, and always start paused. Register `observer_drawer_open` (false, restore only in sandbox) and `map_traveler_filter` (`off | watched | arc_leads | elites`, absent → watched when detached, off otherwise) in both save contracts. Snapshot and validate in the UI coordinator. Test malformed values independently and preserve mortal pins. No pre-release alias migration is necessary unless those keys already shipped.

### P1-02 Normalize the simulation schema before two writers implement it

`docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:387-390` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:173-178,187` `production/plans/living-world-observer-god-mode.md:65,72-75` `design/gdd/save-load.md:248-249` `design/gdd/npc-agency-and-arcs.md:24,65-70,165` `design/gdd/observer-god-mode.md:31,90`

ADR-0011 nests `observer_watched` and `prior_observed_host` inside `agent`. Other consumers read person fields. The plan uses `active_arcs/resolved_summary` where the ADR uses `active/recent_closed_ids`. The milestone flag is absent from the ADR field list. #50 implies `cheated` is in the world record but it is already an envelope field.

**Fix.** Publish a single typed fixture. Keep flags and `has_ledger_or_biography_milestone` on people, only tier, ambitions, travel, last notable season and arc ID inside `agent`. Use `active`, `next_arc_seq` and bounded `recent_closed_ids` with summaries in histories. Treat `active_arcs` as a local alias. Specify stage, role IDs, cooldown, variant, stable ordering and fallback result. Keep `cheated` in the envelope and enforce sandbox implies cheated without changing legitimate cheated-only saves. Default absent optional records, reject malformed present records, duplicate IDs and invalid live references. These are three records, zero new tables.

### P1-03 Specify the precise sandbox commit and all profile write gates

`design/gdd/observer-god-mode.md:26-32,76-84,263,273` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:74-80,113-114,239-264` `design/ux/observer-and-chronicle.md:84-86,130-135,345,353` `design/gdd/achievements.md:47-51,304-320` `design/gdd/codex-karmic-carryover.md:171,200-201` `design/registry/entities.yaml:3765-3786` `src/gameplay/session/game_session.gd:11332-11344,13154,13339-13345` `src/gameplay/session/session_succession.gd:345-386`

Toggle, first invocation and successful mutation describe different moments. `enable_sandbox_mode()` is missing from Key Interfaces. A cancelled possession could taint a save before validating the target. Contextual Possess remains available for other NPCs while already possessed. The registry still evaluates just birth and cheating for the base gate.

**Fix.** Make explicit Accept a separate allowlisted command. For direct possession combine consent and target validation in one commit. No taint, audit entry, increment or revision on rejection, preview, transfer prompt or no-op. Disable possession while embodied and require release. Use the complete F1 predicate in the registry and one shared eligibility function before profile writes, settlement, bonuses and load reconciliation. Preserve already earned entries. Exercise all entry paths, sandbox death, debug-cheated mortal and read-only omniscience with instrumented stores.

### P1-04 Close every mortal blocker and specify action signatures

`production/plans/living-world-observer-god-mode.md:87-96,103,152,234` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:87-96,120,134,242-269,277-280` `design/gdd/npc-agency-and-arcs.md:234,285` `design/ux/observer-and-chronicle.md:83-86` `src/gameplay/session/game_session.gd:115,791-842`

`pending_event != null` is true even for the idle empty dictionary. The plan omits Way Glimpse and uses `enter_post_death_observer()`, `god_mode_ops()`, positional biography paging and `NpcArcEngine.seed_scripted_arc()`. ADR prose calls `observer_step(auto_pause_prefs)` with a dictionary where the signature expects speed. NA-10 calls ledgers without a tab.

**Fix.** Require a clean turn, no running multi-action and `pending_blocker().kind == "none"` for release. Explicitly cover event, mercy, perk, Way Glimpse and life over. Use `enter_observer_mode("post_death")`, `god_mode_op(op, params)`, `observer_step(speed_id, prefs)`, `biography(s,pid,opts)`, `world_ledgers(s,tab,opts)` and one public `NpcAgencyEngine.seed_arc_for` delegating internally to the arc engine. Define `wars` and `dynasties` as separate paginated NA-10 calls.

### P1-05 Use real keyed RNG inputs and canonical iteration

`docs/architecture/adr-0002-random-streams.md:77-95,146-147` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:112,158` `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:405` `design/gdd/npc-agency-and-arcs.md:141,289` `production/plans/living-world-observer-god-mode.md:195` `src/core/random/rng_utils.gd:108-116` `src/gameplay/world/world_db.gd:182-206,281-291,3127-3145`

The proposed hash accepts arrays in the examples. The implementation accepts a string. A person and tag alone cannot distinguish multiple slots, pairings or stages. Person slots derive from table iteration, and a cache rebuilt in another order can change cadence and candidate selection.

**Fix.** Use domain-prefixed unambiguous strings containing the decimal game seed, season, canonical pair or arc ID, stage, role/slot and ordinal. Use the saved pre-commit intervention count for divine draws. Seed a local generator, never direct hash modulo. Sort candidate IDs, snapshot the slot mapping or verify reconstruction, flush SoA mutations before saving and rebuild indexes after load. Compare uninterrupted and disk-reloaded futures, including a reordered candidate list, same-season repeated actions and forced GDScript/native parity. Measure zero session draws around S8.3 alone since S5 legitimately consumes RNG.

### P1-06 Separate permanent memorial protection from active attention

`design/gdd/observer-god-mode.md:28,38-39,68,192` `design/gdd/npc-agency-and-arcs.md:25-32,189-200,210` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:89,96,113,133,159` `design/ux/observer-and-chronicle.md:235-246` `production/plans/living-world-observer-god-mode.md:23,29`

Rotating 32 pins or editing many people can permanently promote the whole population. The cap applies to list entries only. Unpin behavior, automatic release into a full list and memorial retention compete. An ordinary mortal UI pin is also a presentation preference, yet #51 assigns simulation cadence from it.

**Fix.** Separate current watch membership from durable retention and prior-host status. Specify whether watching intentionally affects outcomes and disclose this before pinning. Keep presentation-only mortal pins out of simulation, or introduce an explicit persisted gameplay designation. For a full list offer a replacement choice before release with cancel leaving the body unchanged. Retain prior hosts, preserve fallen entries until explicit removal and test 33 sequential hosts, rotating pins and mass edits.

### P1-07 Complete the trigger vocabulary and retain overflow details

`design/gdd/observer-god-mode.md:40-44,166-180,193` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:134-135` `design/ux/observer-and-chronicle.md:214-231,274-289` `production/plans/living-world-observer-god-mode.md:118`

Thirteen checkboxes map to eight priorities. Arc stage, succession, rebellion, fall/founding and tide/incursion have no rank. Eight rows and a count cannot populate the promised overflow tooltip. Manual pause alone can produce an empty banner.

**Fix.** Define one ordered trigger catalog with the existing eight keys plus `pinned_arc_stage`, `sect_succession`, `vassal_rebellion`, `sect_fall_founding` and `beast_tide_incursion`. Specify subtypes, defaults, primary subject and fallback links. Deduplicate by stable event ID, break ties by season sequence, return overflow IDs or frozen titles and route News by those IDs. Test all categories, both fighters watched, an ascension that also matches a breakthrough, disabled categories, zero matches and manual pause.

### P1-08 Reconcile Formula A, C and D ranges and the actual frame budget

`design/gdd/observer-god-mode.md:35,109-120,148-160,166-180,228` `design/registry/entities.yaml:4141-4154,4175-4220` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:57,308,393-395` `design/gdd/time-and-turn.md:253` `design/ux/observer-and-chronicle.md:160-179` `project.yaml:64-70`

Default waits for elapsed 0/140/295/500 ms are 1200/1060/905/700 at 1×, 300/160/16/16 at 4× and 16 throughout at 10×. The declared 5000 ms option exceeds the registry maximum. Formula C omits `speed_id` from its registry inputs. With ratings enabled, −1 schedules immediately and 4800 → 4812 is correct. Disabled must also suppress catch-up. Formula D allows 16 rows while the UI and registry require eight. At 60 FPS a frame is 16.67 ms. A 16 ms timer cannot guarantee a presented frame, and 33 ms allows about 30 FPS.

**Fix.** Mark normal versus configured ranges or constrain configuration to the locked limits. Enforce eight rows, with 0/8/11 yielding 0/8/8 and 0/0/3 overflow. Define Step as one 1× job, exclude Pause from lookups and measure dispatch-to-finish time. Latch intent in the input handler, yield through a rendered frame and measure presentation separately from the 33 ms stall ceiling. At 150+16 ms, 400 steps take 66.4 s before other work. Label 10× as maximum throughput and measure it separately from the headless century gate.

### P1-09 Make Land Qi an absolute edit of a defined layer

`design/gdd/observer-god-mode.md:62,167-180,271` `production/plans/living-world-observer-god-mode.md:24,69,156` `design/registry/entities.yaml:4204-4220,9724-9734` `design/ux/observer-and-chronicle.md:343` `src/gameplay/world/talent_place.gd:6,71-93` `src/gameplay/world/land_qi.gd:189-224`

Formula D floors the base, not the result. For bases 0 and 1.2 with requests 0× and 10× the pairs are 0.025/0.5 and 0.3/6.0. The UX floor wording obscures this. The registry maximum 50 assumes an unstated base limit. Live density can include works, other layers and settlement caps.

**Fix.** Store an immutable authored base and separate override multiplier. Write the clamped base-layer value, invalidate scalar and packed place caches via `TalentPlace.invalidate_place_q`, and expose effective stacked density separately. Reject nonfinite requests. Test 3× then 3× again, reset, reload and a capped settlement. Specify a data-derived upper bound and distinguish raw input from post-clamp range.

### P1-10 Travel graph coverage and zero-distance rules conflict

`design/gdd/npc-agency-and-arcs.md:45-47,148-159,205-206,279` `design/registry/entities.yaml:4257-4271` `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:402` `design/ux/observer-and-chronicle.md:340` `production/plans/living-world-observer-god-mode.md:203` `assets/data/world_continent.json:2421,63835`

The catalog has 1,494 named places, not 254. Its 670 routes touch 654 distinct place IDs, leaving 840 without a direct route endpoint. An all-pairs table over those edges alone excludes many destinations. Formula C yields one at zero distance while the registry yields zero even for negative unreachable sentinels. An upper clamp cannot make a disconnected route valid.

**Fix.** Define eligible places and a validated abstract feeder link or explicit exclusion for each off-network place. Map authored IDs to runtime IDs. Test unreachable first, same place or legitimate zero distance second, then apply ceil and clamp. At 700 km/season, 1800 takes three ticks. A 20,000 km trip at 350×0.5 clamps to 12. Define first decrement, hop versus whole-route cap, clearing invalid goals, and one movement owner when two ambitions compete. Persist origin/total ETA for the trail or define the precise midpoint-only projection.

### P1-11 Cadence averages do not establish coverage or bounded tiers

`design/gdd/npc-agency-and-arcs.md:25-32,77-81,111-124,189-200,276-277` `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:399-408` `design/registry/entities.yaml:4222-4238,4308-4325` `assets/data/world_history.json:107467` `src/gameplay/sects/sect_members.gd:55-72`

550 + 1250/3 + 3200/10 = 1286.67 on average. The stated tier extrema imply about 1083–1583 at default cadence before constraining the population mix. The nominal high total of 1450 is no ceiling. A 12-season cadence misses NA-01's ten-season bound. A promotion can change residue before an agent's turn. The demotion predicate can fire at tier 2 or again at season 81, and ignores active prodigy, host and strong-tie floors and rank aliases.

**Fix.** Validate cadence as 1, 2–4 and 8–12. Test slot 104 at residue 8, zero-cadence fallback, negative/invalid tiers, uneven slots and changing tiers. Define a maximum time since last evaluation independent of rephasing. Compute strongest qualifying tier first, normalize ranks and cast keys, demote one eligible tier at 80 rather than 79 and reset the idle clock. Count actual tier sizes, including 1,851 authored living cast before overlap. Add the missing selecting and terminal dead states to the transition table.

### P1-12 Finish ambition selection, mortality and provenance formulas

`design/gdd/npc-agency-and-arcs.md:33-43,130-142,165-183,189-199,278,284-286` `production/plans/living-world-observer-god-mode.md:70-71,195` `design/registry/entities.yaml:4239-4255,4288-4306,4327-4340`

Goal score reaches 85 at 10×(1+2+3+2.5), 6 in the example and zero with gate off. Those bounds require clamping accumulated bonuses. The nine goals omit an explicit fallback definition and some ordinary intents. Fatality reaches 0.02 at 0.05×0.15 and at most 0.50 for valid inputs, though 0.65 is a safety cap. The example 0.2604 is correct. The cast buffer is 0.30/0.15/0 at 1200/1215/1230, and exceeds 0.30 before 1200. Counting events alone does not retain origin.

**Fix.** Specify weighted selection without replacement, stable ordering, two-goal arbitration, expiry and idle fallback. Clamp component sums and the early buffer, define trait stacking, talisman consumption and which participant faces one lethal roll. Exempt nonlethal spars. Validate the output cap separately using malformed config. For 40 transfers preserve origin plus transfers 10–40, ordered by immutable event sequence. Test no origin, 0/1/32/33 entries and repeated owners. Lock the 6/12/32 maxima or clearly separate configurable limits from default assertions.

### P1-13 Bound encounter selection work before rolling outcomes

`design/gdd/npc-agency-and-arcs.md:47,207,281` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:160-167` `production/plans/living-world-observer-god-mode.md:205-209`

A cap of three resolutions leaves 300 possible pairs at 25 arrivals and 12,497,500 at 5,000. It does not bound candidate work. NA-06 passes with zero encounters. A vendetta target already at home will never be another arrival.

**Fix.** Index occupants by place, faction and active hook. Intersect arrivals with eligible residents and select a bounded shortlist using stable watched/arc/feud priority and unique actor reservations. Define queue aging and tie-breaks. Require exactly three known compatible disjoint pairs in a forced-success fixture, none in a no-match fixture, and cap work as well as output in the crowd benchmark.

### P1-14 Use the existing death pipeline exactly once

`design/gdd/observer-god-mode.md:59,188,270` `design/gdd/npc-agency-and-arcs.md:63,213` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:105,291` `src/gameplay/world/world_ticker.gd:1644-1664` `src/gameplay/world/world_ticker_demographics.gd:200-253` `production/plans/living-world-observer-god-mode.md:155,161`

`npc_death` already cleans auctions, settles funds, releases beasts, queues death, distributes items and calls leader succession. A second unconditional succession or transfer risks duplicate effects. Outside a tick the queue may still be pending. A last-member sect cannot appoint a living member.

**Fix.** Inject the ticker instance, current ledger and event context into resolvers. Consume its outcomes once, supply cause and localized event data and call an idempotent postcondition check. Define no-successor dissolution or regency, immediate off-tick tie visibility and invalidation of pending arcs. Test a leader with and without heirs, no eligible successor, mixed estates and a second death request. Count one settlement, succession/fall and chronicle.

### P1-15 Enforce unique identity and all intervention bounds server-side

`design/gdd/observer-god-mode.md:50-63,189-191` `design/ux/observer-and-chronicle.md:334-345` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:104-106,261-264` `src/gameplay/world/world_db.gd:2191-2197` `src/gameplay/relationships/ties.gd:8-26` `src/gameplay/sects/sect_politics.gd:12-27`

Living-owner checks miss lost, auctioned, escrowed, equipped and claimed relics. `set_owner` updates an index and owner, with no provenance or equipment cleanup. Quantity 20 can overflow from 63 before the override appears. UI injury, stage, Way glimpse and story actions lack distinct operation parameters. Master/disciple is a directed `su_do` pin, enmity is directional and diplomacy also has war/truce.

**Fix.** Specify a typed request and validation table per operation, including actor count, allowed modes, stale owner/revision, pair orientation and side effects. Enforce unique catalog identity across all holders and atomically transfer, unequip and log once. Validate final item count, effective bonus versus lifespan delta, stage/realm compatibility, active war/truce transitions and the 0/100 loyalty bounds. Reject incompatible player-only templates and prevent editing a live host through its NPC shadow. Add invalid and success tests for every tab, not just the four highlighted ACs.

### P1-16 The save budget has unbounded contributors

`docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:142,187,350-352,395-396` `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:402-406` `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:364,416` `design/gdd/living-world-tick.md:56-59` `design/gdd/npc-agency-and-arcs.md:70,211,287` `src/gameplay/world/world_ticker_pruning.gd:89-111,180-183,296-317`

25 − 21.21 = 3.79 MiB, about 795 bytes per original person before extra events, births, ledgers or saved ratings. At six new arcs per season over 400 seasons, four stages each could produce 9,600 events. At an illustrative 400 bytes each that alone is 3.66 MiB. Permanently retained edits are unlimited. Marking every travel log as biography can exempt ordinary strangers. A 32-entry replay ring below 8 KiB requires less than 256 serialized bytes per entry on average.

**Fix.** Measure serialized UTF-8 bytes by section at years 0/60/100/200 with seeds 11 and 23, churned pins, many edits and pre/post-S11 saves. Store shared event IDs, bounded compact summaries and separate permanent milestones from transient travel. Specify an archive or explicit supported horizon when lossless unlimited history exceeds the cap. Never silently prune promised memorials. Verify load p95, index rebuild, read-cap safety and worst-case replay inputs.

### P1-17 Historical records need identity, chronology and visibility rules

`design/gdd/npc-agency-and-arcs.md:65-70,253-258` `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:389` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:175,191` `production/plans/living-world-observer-god-mode.md:105-108` `design/ux/observer-and-chronicle.md:437-440` `assets/data/world_history.json:6,1797,1933,83198,97538`

The plan seeds the entire timeline while the ADR also merges it on read. There is an authored Y1200 event. Live events at Y1200 could be duplicated or excluded. A current leader and founding year do not supply a complete historical dynasty. The war record lacks treaty transitions and commander links. A live tie list cannot reconstruct every deceased relationship.

**Fix.** Merge static history once by source ID and include live events from the first playable season. Persist season and sequence, crosswalk authored keys to entity IDs and supply archived-name fallbacks. Seed only supported tenures and label unknown intervals. Record treaty, commander, reign cause, final lineage and provenance references at mutation time. Mark pre-upgrade gaps explicitly. Compare complete filtered pages to independently logged events, including same-year successions and fallen sects.

### P1-18 Mortal visibility leaks through the map and linked history

`design/gdd/npc-agency-and-arcs.md:18,253,295` `design/gdd/observer-god-mode.md:70` `design/ux/observer-and-chronicle.md:402,413,447-458,523` `production/plans/living-world-observer-god-mode.md:35,214` `assets/data/ui_hud.json:44-69` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:190-191`

The UX allows pinning to reveal plans and calls 20 Friendly. The actual Friendly band starts at 30. The plan mentions only attitude or rumour. A hidden destination is still revealed by trail geometry, tooltip, travel events or a linked ledger. The elite filter adds realm 3 beyond `design/gdd/npc-agency-and-arcs.md:241` and has no cap.

**Fix.** Resolve the threshold as a named data value, with explicit rumour expiry and pin semantics. Recommend that pins aid navigation only. Apply one visibility predicate before producing rows, search counts, tooltips, routes or links. Hide redacted endpoints. Align the elite set to realm 4 and masters unless the addition is approved, and define caps, clustering and ordering. Test 19/20/29/30, unpin, expired rumour, possession and detached omniscience.

### P1-19 Resolve the actual 720p collisions

`design/ux/observer-and-chronicle.md:45-69,89,112,160,190,274,279,295,469,486-490` `design/ux/hud.md:213-219,282`

The compact clock sum is 754 px and fits. With a 62% panel and 300 px drawer, 1280 − 793.6 − 300 − 32 = 154.4 px before Z2 and margins. Eight link rows plus Spectate cannot fit. Even the 540 px modal exceeds the 486.4 px remaining beside Z6 alone. The 680 px banner cap is absent from the width expression. At 1080p and 150% scaling the same logical layout recurs.

**Fix.** Size against logical content width. Below a measured minimum corridor, collapse the banner to a summary button and open its scrollable list in the panel host, preserving focus and history. Swap the drawer with Z6 when needed and suspend underlying panels for confirmation. Pin footer actions, make the drawer body scroll and stack long tab labels. Capture combined states with 8+3 rows, long Vietnamese names, pseudo-locale, possessed resources and both scale endpoints.

### P1-20 Complete dual-focus input and accessibility behavior

`design/ux/observer-and-chronicle.md:166-184,237-246,287-288,454-475,481` `design/ux/interaction-patterns.md:18,174-182` `design/accessibility-requirements.md:37-44,91-100,124` `src/ui/greybox/map_screen.gd:11248-11299` `src/ui/input/input_guards.gd:60-83`

Space can activate a focused control, pause, or resume. Enter and Home can reach mortal commands. The no-argument text guard omits the viewport. The F6 list misses popovers, gamepad coverage is fragmentary and cluster click lacks a member selector. A 22–26 px disc at 75% yields 16.5–19.5 screen pixels.

**Fix.** Define one consumed action per press. Route composition/text → modal or picker → focused control → active zone → map shortcuts, with a remappable dedicated pause option. Use `InputGuards.is_text_input_active(get_viewport())` even without IME support. Specify reverse focus, Esc order, close/fold return, row fallback, controller navigation and a keyboard-accessible cluster list. Give discs at least 32 layout px hit areas. Verify mouse hover on A while keyboard activates B, modal Cancel, rebinding, first-Esc blur and AccessKit reading order.

### P1-21 Reconcile Rosewood styling and repeated effects

`design/art/art-bible.md:35-58,95,113-118,183-210` `design/gdd/observer-god-mode.md:222-224` `design/ux/observer-and-chronicle.md:26,108,135,326-328,341-345,470-475`

The quiet wood, parchment, printed numerals and dark traveler discs fit the direction. Section 4 limits cinnabar buttons to End Turn and selected event choices. The new design extends it to multiple commands, including a contextual launcher. A brass focus rim on parchment is explicitly banned at 1.5:1. Limiting each intervention to two flashes does not limit rapid repeated actions.

**Fix.** Keep launchers wood/brass and request an explicit exception for final irreversible confirmations only. Use a dark outer keyline on paper and brass on wood with distinct hover and keyboard focus. Apply one rolling flash and audio limit across commits. Use static feedback under reduced motion, including map jumps, and test rapid repeated grants and keyboard-only commits.

### P1-22 Match query cost and evidence to the promises

`design/ux/observer-and-chronicle.md:324,403-405,437-440,494-516` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:188-191,293,411` `src/gameplay/session/game_session.gd:693-710` `src/gameplay/session/game_query.gd:190-210` `production/plans/living-world-observer-god-mode.md:266-268`

A revision alone cannot separate pages, filters, locale or visibility. Repeated reads at high speed can invalidate the cache every season. A screenshot cannot prove clickable links, live-region speech, zero RNG mutation, owner focus or a latch deadline. Eight matrix IDs represent many states. Loading, failed reads, eviction and job recovery lack a complete action map.

**Fix.** Key bounded caches by revision, mode, subject, tab, normalized query, filter, sort, page, size and locale. Index event IDs before slicing and copying. Supply loading, empty, missing, stale and retry states, with action/result owners. Benchmark cold and warm opens, search and page flips. Pair screenshots with focus traces, real link traversal, reader announcements, input timing and state hashes. Cover mortal and post-death modes in the crawler and use per-state filenames.

### P1-23 Reorder the stories to make all 34 criteria testable

`docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:399-411` `production/plans/living-world-observer-god-mode.md:83-140,148-183,211-243,259-269,279-317,352` `design/gdd/npc-agency-and-arcs.md:282-291` `design/gdd/observer-god-mode.md:261-275`

The plan puts ledgers, replays and UI in Phase 1, possession and divine accounting in Phase 2, overlay in Phase 3 and arcs in Phase 4. ADR migration places several in different phases. Story 3.3 claims NA-15 and NA-16 before active arcs and lead markers exist. Story 4.1 needs the catalog delivered in 4.2. OG-15 points to integration for logic, OG-17 and NA-04/08 point to unit suites for integration. OG-03 conflates natural survival with protection after death.

**Fix.** Make the plan authoritative and synchronize ADR migration. Land sandbox guards before exposing any mutation. Persist travel in 3.2 and share locks before co-location. Put the schema, validator and minimum playable arc fixtures before 4.1. Make 3.3 a preliminary profile and repeat NA-15/16 after 4.2 with populated arcs and trigger UI. Move each mismatched test to its declared tier or add companion coverage. Kill the released host in a fixture and inspect it beyond S11. Serialize the shared GodModeOps writer as well as session files.

### P1-24 Instrument the real profile and rollback gates

`production/plans/living-world-observer-god-mode.md:215-222,265-269,327-342` `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:387-410` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:165-167,393-396,410` `tools/balance/world_sim.gd:7-9,51-68,153-168` `tools/perf/world_ticker_profiler.gd:28-31,346-361`

The simulator defaults ratings off and starts at the builder year. A 50-year invocation alone does not measure Y1350–1400. The profiler currently jumps from S8 to S8b. Adding 15 ms to the cited native means gives 87.75–102.55 ms with ratings and 125.03 ms without. The editor GDScript example reaches 164.84 ms. These are projections, not p99 or exported-client results. Disabling a hook can strand travel and active arcs, and older code may drop sandbox protection.

**Fix.** Add a separately timed S8.3 trace, include marriage and natal sync in the existing S8 boundary and reconcile S10 ownership with the session. For both seeds run 240 early seasons and a continuous 800-season trajectory sampling the last 200, with save at 400. Log backend, build, ratings, tick mean/p99, S8.3 mean, save bytes, load p95 and input latency. Add the Windows Desktop close/worker smoke. On rollback retain validation and sandbox barriers, freeze or migrate active state, reject unsupported saves safely and test re-enable.

### P1-25 Synchronize registry aliases and stale upstream values

`design/registry/entities.yaml:4175-4188,4222-4238,4257-4271,4327-4340,9522-9544,9681-9800` `production/plans/living-world-observer-god-mode.md:69-71,233` `design/gdd/living-world-tick.md:5,158-159` `assets/data/cast_life_events.json:3-5,3503` `design/gdd/npc-agency-and-arcs.md:25,49,266` `design/gdd/observer-god-mode.md:36,46`

The 11 owned scalar/default values agree numerically. Names differ between registry and runtime. The upstream GDD and shipped catalog retain 2/1 cast caps, and the header cites an older 60 scenarios while the catalog has 154. Changing only code defaults leaves the data overrides active.

**Fix.** Map `divine_qi_mult_bounds` → `qi_mult_min/qi_mult_max`, `npc_agent_tier_cadences` → `tier_cadence`, `npc_emergent_arc_target_max` → `arc_target_max`, `npc_max_travel_seasons` → `max_npc_travel_seasons`, `npc_demote_idle_seasons` → `demote_idle_seasons`, and `artifact_provenance_max_entries` → `max_provenance_per_item`. Choose arrays or string JSON keys consistently. Name `observer_replay_cap` in #50. Register shared stride, banner, admission and S8.3 defaults and actual consumers, including Time & Turn for stride and Save/Load for watch caps. Mark 2/1 as baseline and include the 4/2 catalog edit in 4.1.

## P2 — High-ROI design, simulation and UX improvements

### P2-01 Give the player a first person to care about

`design/ux/observer-and-chronicle.md:81-83,241-246` `design/gdd/npc-agency-and-arcs.md:25-27`

An empty watchlist asks a newcomer to choose from thousands without context. Offer three optional cards drawn from visible facts, such as a young outsider nearing a breakthrough, an aging master without an heir and two rivals heading to the same site. After death offer the former sect, heirs and close ties. Show one reason per suggestion. Previewing a card must never pin it or affect simulation.

### P2-02 Make following a life effortless

`design/ux/observer-and-chronicle.md:237-240,374-376,445-459` `design/gdd/npc-agency-and-arcs.md:245-249`

Locate loses the subject after the next hop. Add a temporary Follow action with a visible stop control. On arrival keep the subject inside a comfortable map margin and show destination, purpose and remaining seasons. Panning releases follow. Reduced motion uses a stationary locator and optional snap. On death offer the last place and the next linked life.

### P2-03 Turn a busy season into a readable story

`design/ux/observer-and-chronicle.md:214-231,256-289` `design/gdd/observer-god-mode.md:231`

One pause every season can still make 10× unusable. Offer optional presets for major turning points, all watched events and quiet digest. Group linked challenge, duel, death and succession under one expandable headline while retaining the raw count. Keep the last digest accessible after Resume and restore the chosen speed only on explicit input.

### P2-04 Let players discover the duel result themselves

`design/ux/observer-and-chronicle.md:260-262,282-284,388` `design/gdd/observer-god-mode.md:46-47`

The headline reveals the winner before Spectate. Offer a spoiler-safe title naming the participants and place. Defer linked death and succession spoilers in that group until playback ends or the player reveals the result. Return to the same paused row, with the consequence and biography links expanded.

### P2-05 Make history navigable across generations

`design/ux/observer-and-chronicle.md:385-405,413-440` `design/gdd/npc-agency-and-arcs.md:66-70`

A long sequence of isolated links loses the original question. Add a “Why did this happen?” link from each pivotal event to its recorded cause, then link to affected lives, the war or the relic. Restore tab, search, scroll, selection and keyboard focus on Back. Mark missing causes and elided provenance explicitly. Test a path from lost relic to duel to heir and back.

### P2-06 Give divine choices a visible before and after

`design/ux/observer-and-chronicle.md:112-135,304-328,334-345` `design/gdd/observer-god-mode.md:230,281`

A target can be correct while the player misunderstands the result. Show the realized delta, cap, target name and likely irreversible consequences before commit. Offer Save a Copy inside the first-use warning and wait for successful completion. Link the receipt to the affected biography and map. Keep an append-only history and avoid automatic rollback of world time.

### P2-07 Validate narrative variety separately from arc counts

`design/gdd/npc-agency-and-arcs.md:49-63,245-249,297` `production/plans/living-world-observer-god-mode.md:245-257,331`

Seventy live arcs can still repeat the same cast and leave watched people idle. Measure distinct leads, family share, repeated pairings, early-cast survival, time between meaningful watched turns and post-1349-born participation. Compare the observed interval distribution with the stated 3–8 years. Weight underrepresented eligible families and use deterministic recent-pair cooldowns only if the measurements show repetition.

### P2-08 Make fast-forward legible without chasing moving rows

`design/ux/observer-and-chronicle.md:173-179,244-246,399-405,437-440`

Refreshing a newest-first page on every tick shifts the row under the pointer. Hold the current reading position by event ID, accumulate a “new entries” count and refresh on request. Expose the snapshot date and rating freshness in text, including to screen readers. Keep the camera live and pause before opening a time-sensitive action.

## P3 — Minor polish and recommendations

### P3-01 Correct paths, status labels and stale section pointers

`production/plans/living-world-observer-god-mode.md:5,17,48` `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:4,414` `design/gdd/observer-god-mode.md:14,36,202-215,253-255,282` `design/gdd/npc-agency-and-arcs.md:220-221,235,272` `design/gdd/systems-index.md:104-105,326`

Use `design/registry/entities.yaml`, `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` and `docs/architecture/adr-0015-native-fight-core.md`. Replace “Section D, Formula C” with “Formulas → C”. Replace planned/undesigned/owed labels with Designed pending review, Draft or Proposed as applicable. Distinguish authored amendments from remaining approvals. Reconcile the index total with 51 numbered systems plus 21a/21b. Keep the arc-trigger question open until the schema is specified.

### P3-02 Remove internal terminology from player-facing copy

`design/ux/observer-and-chronicle.md:95-103,118-130,202-210,242-244,307-310` `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:399-402`

“2s” reads like seconds, while S11, Tier 0, MoneyLedger and engine flags distract from the choice. Use localized season plurals, “Watched lives keep their history” and a plain-language explanation of added or removed stones. Keep the exact amounts and advanced simulation details in optional tooltips.

### P3-03 Settle the remaining UX decisions in one place

`production/plans/living-world-observer-god-mode.md:32-37,49,243,353` `design/ux/observer-and-chronicle.md:324,442-443,522-524` `design/gdd/npc-agency-and-arcs.md:295-297` `design/gdd/observer-god-mode.md:280-282`

The plan treats proposals as settled in some sections. Record the optional sandbox-only Divine filter alongside ordinary streams and the explicit searchable picker as review recommendations. Track mortal reveal, undo and content-wave approval separately with named owners and dates. Distinguish the already specified GDScript-first approach from a later measured offload decision.

### P3-04 Keep the anti-pillar and performance examples current

`design/gdd/game-concept.md:5,365` `design/gdd/living-world-tick.md:22,31,313` `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:397-405` `src/gameplay/world/world_ticker.gd:288-295,589-596`

The dated exception is understandable but old references to player-beast work still point to a different loop. The illustrative 138 ms plus 15 ms would reach 153 ms before events. Replace stale line references with function names and mark the old additive estimate historical. State the allowed seasonal record hops and prohibited per-frame or per-tile simulation together.
