# Ten Thousand Daos — Gameplay & Game Feel Polish Review

**Vạn Đạo Trường Sinh · Godot 4.7.1 · Independent clean-room review**

**Review basis:** Live working-tree source identified in the brief as `64b8fa496` plus current changes.  
**Method:** Read-only implementation tracing across native combat, gameplay services, player-facing queries, UI handlers, and authored data.  
**Findings:** 0 P0 · 6 P1 · 9 P2 · 4 P3.

## 1. Executive verdict

The strongest opportunity is **making the game accurately communicate the consequences of the player's build and decisions**.

The underlying systems already support unusually expressive character construction, consequential seasonal decisions, and a reactive world. Several important player-facing paths lose information that the simulation already computes. This creates situations where a successful build interaction looks like a failure, a seemingly available strategy cannot be selected, or a costly decision is presented with incomplete information.

The clearest examples are a first-life onboarding card that cannot appear at the authored starting date, an inaccessible lifespan-burning breakthrough capability, incorrect death-refusal presentation, and breakthrough confirmation probabilities that can disagree with resolution.

These are particularly valuable fixes because they improve the existing design without requiring combat rebalance, additional encounter mechanics, increased starting power, or a larger simulation budget.

### Top 8 highest-ROI opportunities

Ranked by estimated player impact relative to implementation effort.

| Rank | Opportunity | Category | Priority | Effort |
|---:|---|---|---|---|
| 1 | Restore First Steps at the actual starting date | Both | P1 | XS |
| 2 | Correct death-refusal and last-stand playback | Both | P1 | S |
| 3 | Restore real relationship attitudes to clue corroboration | Both | P1 | S |
| 4 | Make breakthrough odds match the selected attempt and failure consequences | Both | P1 | M |
| 5 | Correct opponent fatigue attribution in the Autopsy | Both | P1 | XS |
| 6 | Expose Thiêu Thọ Phá Cảnh's lifespan-burning retry | Gameplay | P1 | S |
| 7 | Distinguish failed escape attempts from successful escapes | Game Feel | P2 | XS |
| 8 | Explain seclusion interruptions with the actual quest, auction, or upkeep details | Both | P2 | S |

**Suggested first delivery:** Bundle the deterministic UI and telemetry corrections first. Follow with the progression and seasonal decision improvements. Retain the current macro balance targets throughout.

---

## 2. Detailed findings

The implementation observations below are source-confirmed. Descriptions of how they may feel during play are explicitly inferred from those paths.

### P0 — Release-blocking

**None established.** I found no verified catastrophic progression blocker, save corruption path, or systemic combat failure in the inspected implementation.

### P1 — High-impact gameplay and feedback defects

#### P1-01 — First Steps is suppressed from the beginning of an authored campaign

**Both · First-hour onboarding · XS**

**Evidence**

- [world_history.json:5](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/world_history.json:5) sets the starting year to 1200.
- [world_builder.gd:59](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/world_builder.gd:59) initializes the world to that year.
- [game_session.gd:336–352](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:336) starts the session in that year, season zero.
- [game_session.gd:775–776](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:775) defines the absolute seasonal index as `year × seasons_per_year + season`.
- [game_query.gd:92–99](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:92) passes that absolute index to the UI.
- [map_screen.gd:13034–13051](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:13034) hides First Steps whenever the index is at least 12.

The authored game begins at seasonal index **4,800**, already beyond the visibility window.

**Player impact — inferred:** The intended orientation path through seasonal focus, the abode, markets, and safe practice combat is unavailable precisely when the deliberately weak `tan_tu` character benefits most from it.

**Proposal:** Use elapsed playable seasons relative to the campaign's starting index. Preserve the 12-season duration and existing dismiss behavior. Verify visibility at elapsed seasons 0, 1, 11, and 12 on a real authored-world start.

No starting-stat changes are necessary.

---

#### P1-02 — Death refusal and last-act windows are presented as actual defeat

**Both · Combat replay, sustain builds, KO choreography · S**

**Evidence**

The native engine emits three distinct meanings through the same row kind.

- [fight_engine.hpp:5408–5419](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:5408) restores health and emits `LK_DOWN` with `"refused"`.
- [fight_engine.hpp:5437–5449](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:5437) opens a last-act window and emits `"window"`.
- [fight_engine.hpp:5458–5462](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:5458) emits `"down"` for genuine defeat.
- [native_unpack.gd:147–150](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/native/native_unpack.gd:147) retains the distinction in `art_id`.
- [fight_playback.gd:414–415](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_playback.gd:414) marks the fighter down for every `down` row.
- [fight_screen.gd:5747–5757](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:5747) treats that flag as defeated.
- [fight_screen.gd:7794–7796](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:7794) describes all three outcomes as being down.

This is reachable authored content. For example, [combat_library.json:1896–1909](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/combat_library.json:1896) contains a once-per-fight refusal followed by healing.

**Player impact — inferred:** A player who builds around surviving lethal damage can see their fighter marked defeated while the character continues fighting. One of the strongest possible sustain-build payoffs becomes confusing.

**Proposal:** Interpret the existing native subtype throughout playback.

| Native subtype | Presentation |
|---|---|
| `refused` | Restore fighting state, show the refusal cue and recovered health |
| `window` | Show a distinct last-stand state while the window remains active |
| `down` | Apply genuine defeated presentation |

Use the same distinction in the log, portraits, act transitions, and KO handling. Preserve native outcomes and RNG consumption.

---

#### P1-03 — Discovery corroboration loses the NPC relationship information

**Both · Discovery, social relationships, economy · S**

**Evidence**

- [game_query.gd:276–295](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:276) constructs `people_at()` records without an `attitude` field.
- [game_query.gd:11057–11083](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:11057) consumes those records and defaults the missing attitude to zero.
- [map_screen.gd:3604–3611](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:3604) passes these contacts into the Places panel.
- [places_panel.gd:826–851](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/places_panel.gd:826) attempts to prefer friendly witnesses and exclude hostile ones using the missing attitude.
- [discovery.gd:452–495](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/discovery.gd:452) resolves the action using the NPC's actual attitude.
- [session_actions.json:270–272](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/session_actions.json:270) specifies the 5 LT cost and friendly/hostile thresholds.

The visible contact-selection path consequently treats local NPCs as neutral even when their actual relationships differ substantially.

**Player impact — inferred:** Trusted friends can appear to charge for information. A hostile witness can be selected despite a valid alternative. Players receive inconsistent feedback about the value of their social network.

**Proposal:** Populate the actual attitude in the contact DTO. Let the query determine eligibility and quoted cost once, then have the panel select from `eligible_contact_ids`. Show the selected witness and why the service is free, paid, or unavailable.

---

#### P1-04 — Breakthrough confirmation can disagree with the actual attempt

**Both · Cultivation, Great Projects, talismans, heart demons · M**

**Evidence**

Several discrepancies converge on the same confirmation screen.

1. [advisor.gd:2031–2039](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/advisor.gd:2031) defaults the talisman choice to enabled and calculates success without the Great Project database context.
2. [game_query.gd:2635–2655](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:2635) uses that Advisor result for the bottleneck display.
3. [character_window.gd:2903–2908](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/character_window.gd:2903) allows the player to turn the talisman off. [Lines 2972–2977](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/character_window.gd:2972) pass the selected value into resolution.
4. [game_session.gd:7292–7309](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:7292) charges eligible Tĩnh Thất fees and includes the actual location-specific bonus.
5. [game_query.gd:2450](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:2450) calculates Qi deviation from current tâm ma without location context.
6. [cultivation_rules.gd:642–668](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/cultivation/cultivation_rules.gd:642) applies failure consequences, including additional tâm ma, before rolling deviation.
7. [character_window.gd:2916–2935](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/character_window.gd:2916) presents the pre-attempt value specifically as deviation risk **if the attempt fails**.

The tribulation confirmation inherits these displayed values through [map_window_router.gd:577–596](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_window_router.gd:577).

**Player impact — inferred:** The most consequential progression decision can misrepresent both success and catastrophic failure risk. Players may incorrectly evaluate talismans, Đạo tâm investment, overflow mitigation, or the value of a Great Wonder.

**Proposal:** Consolidate these calculations into one read-only attempt quote shared by Advisor, Character, Tribulation, and execution.

Include:

- Selected pill and talisman.
- Affordable pavilion effects and fee.
- Effective success chance after all modifiers.
- Projected tâm ma, cultivation loss, and vitality after failure.
- Conditional deviation probability after that projected failure.
- Explicit warning when the projected failure crosses the lethal threshold.

Keep the existing probability curves and progression economics.

---

#### P1-05 — The Autopsy counts the opponent's fatigue as incoming damage

**Both · Combat diagnostics and sustain tuning · XS**

**Evidence**

- [fight_engine.hpp:1714–1724](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:1714) records fatigue against the fighter suffering it.
- [combat_engine.json:5–7](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/combat_engine.json:5) defines the 60-second onset and quadratic growth.
- [fight_log.gd:22](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_log.gd:22) recognizes fatigue as damage at value index zero.
- [fight_playback.gd:494–513](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_playback.gd:494) explicitly handles fatigue for side A only. Side B's fatigue falls through to the generic damage branch, which infers the target as side A.
- [fight_log.gd:284–288](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_log.gd:284) already demonstrates the correct self-targeting interpretation.

For an isolated replay containing 100 fatigue damage to A and 150 to B, this branch attributes 250 incoming damage to A.

**Player impact — inferred:** The diagnostic screen becomes least reliable in long fights where sustain, reserves, and fatigue management matter most.

**Proposal:** Handle fatigue before generic attacker/defender inference for both sides. Share a canonical damage-target helper between Fight Log and Autopsy. Add asymmetric fatigue fixtures to prevent recurrence.

---

#### P1-06 — A real Đạo Đồ capability has no normal player-facing activation path

**Gameplay · Buildcraft and breakthrough agency · S**

**Evidence**

- [dao_do_map.json:115852–115870](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/dao_do_map.json:115852) grants capability 23 through the Burning Life to Break Through notable.
- [dao_do_capabilities.json:327–340](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/dao_do_capabilities.json:327) defines the lifespan cost and immediate retry.
- [advisor.gd:2055–2084](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/advisor.gd:2055) calculates availability, age cost, retry chance, and combined chance.
- [game_session.gd:7347–7366](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:7347) implements the retry when `burn_life` is true.
- [character_window.gd:2972–2977](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/character_window.gd:2972) emits only the bare-attempt and talisman arguments.
- [map_window_router.gd:385–386](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_window_router.gd:385) defaults the missing third argument to false. The tribulation route repeats that default at [line 595](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_window_router.gd:595).

I found no normal UI control supplying an affirmative value.

**Player impact — inferred:** Players invest in a build-defining notable and cannot exercise its signature decision. Its underlying numerical modifier can still work, making the missing capability particularly difficult to diagnose.

**Proposal:** Add an explicit, default-off precommitment to burn lifespan after a surviving failure. Display the exact cost, lifespan remaining, retry odds, and combined success chance. Carry that choice through the tribulation confirmation.

---

### P2 — Meaningful polish and decision-quality improvements

#### P2-01 — Failed escapes play the successful escape choreography

**Game Feel · Combat VFX and audio · XS**

**Evidence**

- [fight_engine.hpp:5335–5341](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:5335) distinguishes `"fled"` from `"failed"`.
- [fight_core.cpp:389–399](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_core.cpp:389) preserves the escape result.
- [game_query.gd:5665–5672](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:5665) exposes it as `art`.
- [fight_screen.gd:5262–5265](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:5262) unconditionally plays vanish VFX, escape audio, and the `ESCAPE` callout.

**Player impact — inferred:** A desperate escape can look successful immediately before the fighter receives another attack.

**Proposal:** Reserve the full vanish for `fled`. Give failures an interrupted escape effect, a short contrasting sound, and a localized failure callout. Preserve combat resolution exactly.

---

#### P2-02 — Auto-Pace can inherit disabled hit-stop from the previous manual speed

**Game Feel · Replay pacing and impact · XS**

**Evidence**

- [fight_screen.gd:3492–3502](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:3492) enables Auto-Pace while preserving `_speed`.
- [fight_screen.gd:3295–3304](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:3295) advances playback using the effective dynamic speed.
- [fight_screen.gd:3326–3334](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:3326) suppresses hit-stop based on `_speed`.
- [fight_playback.gd:170–193](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_playback.gd:170) defines Auto-Pace's 1× action and 2.5× quiet speeds.

**Player impact — inferred:** Switching from 4× to Auto-Pace can leave major impacts without their intended temporal emphasis. Switching from 1× produces a different experience despite selecting the same final mode.

**Proposal:** Use one effective playback speed for clock dilation, VFX, audio, and callout budgets. Keep all accessibility and manual high-speed exemptions.

---

#### P2-03 — Missed-Cast Jump attributes mixed causes to the first reason

**Both · Autopsy, War Room, guard diagnostics · S**

**Evidence**

- [fight_engine.hpp:6026–6043](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:6026) records counts by reason and remembers the initial reason.
- [fight_core.cpp:485–493](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_core.cpp:485) exports the reason breakdown.
- [fight_playback.gd:572–586](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_playback.gd:572) sums all reasons into `total_count`.
- [fight_screen.gd:7448–7477](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:7448) displays that total beside only the first reason.

An art with one guard hold and nine insufficient-Qi holds can therefore appear as a guard problem ten times.

**Player impact — inferred:** Players may remove a useful guard or unnecessarily change a Diagram when the dominant constraint is Qi availability.

**Proposal:** Show the dominant reason and its own count, followed by a compact mixed-reasons indicator. Display the complete breakdown in the tooltip. Preserve the existing first-occurrence seek action and label it explicitly.

---

#### P2-04 — “Always” does not accurately describe the default firing policy

**Both · Art guards, Plain Row, build ergonomics · S**

**Evidence**

- [en.po:18024–18025](/C:/Users/xphuo/IdeaProjects/my-game/assets/l10n/ui/en.po:18024) calls the default option “Always (default).”
- [formation_board.gd:56–62](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/formations/formation_board.gd:56) maps this option to an empty guard.
- [game_session.gd:7004–7010](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:7004) removes the user-configured guard when that selection is made.
- [fighter_compiler.gd:1255–1266](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd:1255) sets `has_user_guard` on explicit configurations and combines them with existing conditions.
- [fight_engine.hpp:2849–2856](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:2849) applies automatic conservation rules when no explicit user guard exists.
- [fight_engine.hpp:2895–2900](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:2895) provides a concrete healing-art example.

**Player impact — inferred:** An apparently unconditional action still waits for automatic conservation behavior. Equipping an explicit condition also changes the underlying automatic policy in a way that the current tooltip does not explain.

**Proposal:** Rename the default to **Automatic**. Show applicable automatic holds, innate requirements, Diagram gates, and explicit player conditions as separate lines. Add a read-only firing-priority summary to Foreseen preparation.

Keep the guard and priority mechanics precommitted.

---

#### P2-05 — Seclusion pauses discard the useful explanation already returned by gameplay

**Both · Seasonal cadence, quests, economy, companions · S**

**Evidence**

- [session_multi_runner.gd:876–889](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_multi_runner.gd:876) returns the quest ID, deadline distance, and remaining travel-inclusive work.
- [session_multi_runner.gd:935–945](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_multi_runner.gd:935) returns auction identity, venue, opening distance, and required travel lead.
- [session_multi_runner.gd:1196–1197](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_multi_runner.gd:1196) forwards `wake_detail`.
- [map_screen.gd:14421–14430](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:14421) retains only the stop reason and basic progress state.
- [map_screen.gd:14046–14057](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:14046) feeds that internal reason directly into `Paused ({p0})`.

**Player impact — inferred:** An interruption such as `quest_deadline` requires the player to leave the flow and investigate why it happened. The interruption is mechanically useful but poorly explained.

**Proposal:** Render the existing structured payload in a compact intervention card.

> **Quest deadline approaching**  
> Three seasons remain. Travel and remaining work require three seasons.  
> **View quest · End retreat · Continue anyway**

Apply the same treatment to watched auctions, upkeep shortfalls, ripe herbs, secret realms, and heart-demon alerts.

---

#### P2-06 — The final seclusion digest can repeat previously presented history

**Game Feel · Late-game turn friction and world narrative · S**

**Evidence**

- [session_multi_runner.gd:1322–1325](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_multi_runner.gd:1322) accumulates event IDs while also emitting ordinary seasonal news lines.
- [session_multi_runner.gd:1345–1356](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_multi_runner.gd:1345) compiles and appends the cumulative digest at a pause.
- [session_multi_runner.gd:1359–1373](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_multi_runner.gd:1359) appends the cumulative digest again at completion.
- [map_screen.gd:14411–14412](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:14411) accumulates every returned line.
- [map_screen.gd:14439–14445](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:14439) displays the combined history.
- [centre_window.gd:403–411](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/centre_window.gd:403) renders those lines without deduplication.

**Player impact — inferred:** Repeated interruptions during long cultivation periods can produce a recap dominated by duplicated headlines, making meaningful changes to friends, rivals, and sects harder to find.

**Proposal:** Maintain one structured digest throughout the retreat. At completion show cultivation retained, discarded overflow, stages gained, important relationship changes, and unique world developments. Keep the full chronological history expandable.

---

#### P2-07 — Dual-furnace alchemy confirmation understates the committed resources

**Both · Alchemy, abode, Great Wonders · M**

**Evidence**

- [game_query.gd:4209–4250](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:4209) computes craftability and batch maximum from an individual recipe's fuel and ingredients.
- [abode_screen.gd:2474–2522](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/abode_screen.gd:2474) selects a second recipe but builds confirmation from the primary recipe's success chance and fuel.
- [abode_screen.gd:2524–2534](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/abode_screen.gd:2524) passes both recipes into execution.
- [game_session.gd:3321–3345](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:3321) verifies both ingredient sets and obtains a combined quote.
- [alchemy.gd:260–280](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/crafting/alchemy.gd:260) calculates actual Master Kiln fees and ordinary-fuel fallback.
- [great_projects.json:402–417](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/great_projects.json:402) specifies the Master Kiln's fee-bearing configuration.

**Player impact — inferred:** The player can confirm an apparently affordable recipe and encounter a second-furnace refusal or a higher combined charge. Batch quantity becomes difficult to plan around scarce ingredients and multiple fees.

**Proposal:** Reuse `quote_attempt()` and `quote_batch()` for a pure crafting preview. Include both recipes, individual odds, joint ingredient competition, combined fuel, applicable Wonder fees, and the number of jointly viable attempts.

Keep the existing automatic stopping behavior.

---

#### P2-08 — Main-tree plan application can silently skip a rejected allocation

**Gameplay · Đạo Đồ planning and late-game responsiveness · M**

**Evidence**

- [dao_do_screen.gd:2140–2149](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/dao_do/dao_do_screen.gd:2140) emits a plan containing marks and optional mastery picks.
- [map_screen.gd:7089–7095](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:7089) converts it into an individual-node queue.
- [game_session.gd:8283–8288](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:8283) breaks out of its allocation loop when `can_allocate()` rejects a node.
- [game_session.gd:8315–8316](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:8315) nevertheless returns `ok: true`.
- [map_screen.gd:7176–7201](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:7176) uses that success flag to advance the queue and eventually retains only the last three output lines.
- [game_session.gd:11201–11207](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:11201) also permits a rating-panel refresh on each stale intermediate build.

**Player impact — inferred:** A rejected mark can be followed by further attempted allocations and an apparent success response. Large build changes may pay for repeated rating refreshes.

**Proposal:** Validate the complete staged plan against a temporary character state, including mastery dependencies, then commit it together with a single rating refresh. Return a precise failing node and reason when validation fails. Preserve the uncommitted plan for correction.

The existing [SideTree allocation implementation](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/dao_do/side_tree.gd:579) provides a useful local pattern.

---

#### P2-09 — Auction and tournament travel can appear worthwhile despite known admission blockers

**Both · World cycles, travel, sect politics, markets · S**

**Evidence**

- [query_market.gd:1455–1473](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_market.gd:1455) independently computes arrival feasibility and market access.
- [query_market.gd:1524–1535](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_market.gd:1524) returns the access object and attendance eligibility.
- [economy_window.gd:2952–2965](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/economy_window.gd:2952) renders a positive arrival badge based on ETA.
- [economy_window.gd:3024–3035](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/economy_window.gd:3024) offers travel whenever the venue is reachable.
- [market.gd:868–876](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market.gd:868) can embargo outsiders. [market_auctions_clearing.gd:582–587](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market_auctions_clearing.gd:582) enforces that admission rule.
- [evergreen_world_cycles.gd:1837–1858](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/evergreen_world_cycles.gd:1837) checks tournament expiry, incumbent availability, host survival, expulsion, and standing.
- [economy_window.gd:3107–3169](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/economy_window.gd:3107) primarily gates tournament participation on travel and challenge state.

**Player impact — inferred:** A player can spend several seasons traveling toward a politically inaccessible opportunity or one whose challenge window expires before arrival.

**Proposal:** Give each destination three independent indicators for travel feasibility, admission, and remaining opportunity window. Surface host hostility, embargo, and expiry before departure. Keep travel available when the player deliberately wants to visit for another purpose.

---

### P3 — Targeted quality improvements

#### P3-01 — First-life hint preferences receive incomplete succession metadata

**Game Feel · Continue mode, onboarding, persistence · S**

**Evidence**

- [map_screen.gd:13039–13043](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:13039) and [map_screen.gd:13780–13792](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:13780) read `lives_completed` with a zero fallback.
- [game_query.gd:7796–7813](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:7796) does not return that field.
- [player_settings.gd:139–143](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/settings/player_settings.gd:139) defaults new-player hints to enabled when the completed-life count is zero.
- [session_persistence.gd:513–517](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_persistence.gd:513) already restores generation information.
- [map_screen.gd:8888–8907](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:8888) and [lines 8943–8944](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:8943) show that First Steps completion and dismissal are cleared without being included in the frontend save block.

**Player impact — inferred:** Later lives can continue receiving default beginner hints when undisclosed hints remain. Once P1-01 is corrected, early save/load can also resurrect completed First Steps tasks.

**Proposal:** Expose the actual completed-life count through the query, retain existing settings overrides, and persist the orientation card's completion and dismissal state.

---

#### P3-02 — The character sheet can misstate pill toxicity penalties

**Both · Alchemy and character feedback · XS**

**Evidence**

- [game_query.gd:2480–2486](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:2480) creates the penalty note from `int(c.dan_doc)`.
- [character_window.gd:3770–3776](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/character_window.gd:3770) displays it on the vital tile.
- [pill_effects.gd:66–72](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/items/pill_effects.gd:66) honors toxicity immunity, the configured divisor, and potency floors.
- [advisor.gd:367–380](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/advisor.gd:367) already handles immunity in its guidance.

**Player impact — inferred:** A build designed to circumvent pill toxicity can appear to retain a penalty it has successfully eliminated.

**Proposal:** Derive the character-sheet note from the gameplay potency calculation. Show immunity explicitly and explain special cleansing-pill floors in the tooltip.

---

#### P3-03 — Market links can return to “Awaiting first season” every year

**Game Feel · Economy legibility · XS**

**Evidence**

- [game_session.gd:1475–1479](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:1475) resets the season ordinal to zero at each new year.
- [query_economy.gd:1185–1188](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_economy.gd:1185) returns this ordinal.
- [economy_window.gd:1812–1829](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/economy_window.gd:1812) interprets zero as the initial turn for zero-flow links.
- [en.po:11630–11631](/C:/Users/xphuo/IdeaProjects/my-game/assets/l10n/ui/en.po:11630) renders “Awaiting first season.”

**Player impact — inferred:** An inactive route can appear uninitialized decades into a mature world, confusing players investigating declining trade.

**Proposal:** Use an explicit market-initialization flag or elapsed campaign seasons. Show “No trade this season” for initialized links with zero activity.

---

#### P3-04 — Market price displays omit the supply conditions needed to interpret high prices

**Both · Economy simulation and trade planning · M**

**Evidence**

- [world_economy.gd:1196–1206](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/world_economy.gd:1196) derives target prices from cover and switches the effective upper price bound under shortage conditions.
- [world_economy.gd:1227–1236](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/world_economy.gd:1227) records shortfall, smoothed price, cover, supply, demand, imports, and exports.
- [query_economy.gd:1052–1060](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_economy.gd:1052) reduces market-class presentation to price multipliers.
- [economy_window.gd:1795–1803](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/economy_window.gd:1795) presents those multipliers as class-price pills.

**Player impact — inferred:** A strategically minded player sees an expensive resource class but has limited ability to distinguish persistent scarcity, temporary disruption, and a market approaching its configured pricing boundary.

**Proposal:** Add a class-price tooltip with current cover, demand, shortage, net trade, and applicable price-bound information. Link it to the existing trade-route and production views.

**Macro qualification:** The pricing mechanism is confirmed. Persistent saturation rates, the distribution of affected classes, and the current magnitude of any historical anomaly remain unverified. I recommend instrumentation and legibility before considering any economic parameter changes.

---

## 3. What already feels great — do not regress

These are implementation-backed strengths. Their moment-to-moment sensory quality still requires interactive observation.

### 1. Combat already has a coherent dramatic structure

The native fatigue implementation and the authored 60-second quadratic onset establish a meaningful late-fight deadline. The playback system recognizes major casts, rhythm changes, exhaustion, and act transitions.

- [fight_engine.hpp:1714–1724](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:1714)
- [fight_playback.gd:85–119](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_playback.gd:85)
- [fight_screen.gd:3307–3319](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:3307)

The delayed verdict allows a KO climax to play uncovered. Preserve that choreography and the deterministic separation between simulation and presentation.

### 2. Build control is genuinely expressed through preparation

Regular-art ordering is stable, explicit guards are combined with existing art requirements, and Diagram compilation preserves user guard metadata.

- [fighter_compiler.gd:1255–1303](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd:1255)
- [diagrams.gd:726–728](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/crafting/diagrams.gd:726)
- [diagrams.gd:797–798](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/crafting/diagrams.gd:797)
- [map_screen.gd:5016–5036](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:5016)

The design has room for considerable mastery while retaining pure automatic resolution.

### 3. The layered build system has meaningful activation rules

I independently counted **301 Ways** in [dao.json](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/dao.json), under `ways`.

Technique and item SideTrees participate in character compilation, while controlled items and distinct named set pieces determine active bonuses.

- [stat_sheet.gd:520–540](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/character/stat_sheet.gd:520)
- [stat_sheet.gd:650–666](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/character/stat_sheet.gd:650)
- [stat_sheet.gd:941–963](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/character/stat_sheet.gd:941)
- [side_tree.gd:579–610](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/dao_do/side_tree.gd:579)

The separation between permanent investments, currently active loadouts, and refundable allocations supports long-term experimentation.

### 4. Breakthrough overflow retains value beyond the ordinary success curve

The smooth diminishing-return formula and overflow mitigation give additional investment an ongoing use.

- [cultivation_rules.gd:264–273](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/cultivation/cultivation_rules.gd:264)
- [cultivation_rules.gd:319–356](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/cultivation/cultivation_rules.gd:319)
- [tribulation_rules.json:168–171](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/tribulation_rules.json:168)
- [map_screen.gd:11565–11569](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:11565)

The level-110 four-wave Ascension and interactive wave-reveal path are strong foundations for a climactic culmination of a build.

### 5. The living world already contains consequential strategic choices

The Elder/Head actions operate on actual vassals, stance dials, and Great Sect petitions. Tournament participation checks the continued existence of its host and champion, plus the player's relationship with the host.

- [game_session.gd:10543–10588](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:10543)
- [evergreen_world_cycles.gd:1816–1858](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/evergreen_world_cycles.gd:1816)
- [game_session.gd:10625–10639](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:10625)

These interactions make sect politics matter to personal development. Additional feedback connecting political changes to affected player opportunities would amplify this strength.

### 6. Continue mode preserves meaningful player authorship

The heir estate picker allows priority items and abode choices. The succession implementation plans protected planted herbs before settling the estate and transferring the inherited abode.

- [succession_screen.gd:1627–1631](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/succession_screen.gd:1627)
- [session_succession.gd:730–742](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_succession.gd:730)
- [session_succession.gd:788–796](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_succession.gd:788)

This gives death and succession continuity across generations while preserving the consequences of estate selection and resource investment.

---

## 4. Scope limits

### Audited

- Native combat resolution, battle log serialization, playback reconstruction, Auto-Pace, hit-stop, KO, ward feedback, and Autopsy.
- Foreseen odds, art guard compilation, Plain Row priority, Diagram handling, and combat preparation.
- Đạo Đồ allocation, Way and SideTree integration, item control, set activation, and respec paths.
- Breakthrough success, overflow mitigation, heart demons, tribulation presentation, and Ascension configuration.
- Alchemy, refining previews, talisman selection, companion preparation, abode and estate handling.
- First-life guidance, seasonal progression, seclusion, interruptions, quest deadlines, and persistence.
- Discovery corroboration, NPC interactions, sect controls, Evergreen tournaments, auction access, trade prices, and barter appraisal paths.

### Not run or independently established

- Interactive Godot sessions, retained screenshots, audio playback, camera-motion observation, or controller testing.
- Automated suites, native compilation, performance profiling, or seeded fight distributions.
- A fresh 5,000-NPC macro simulation or reproduction of historical seed-11 market anomalies.
- Exhaustive validation of every Way, affix, item, sect, event, or generated quest.
- Independent Git verification of the supplied revision or identification of the four uncommitted files, in accordance with the read-only restriction.

Consequently, I make **no claim that the current 30–60-second combat target, realm demographics, player-edge targets, or economy-wide averages are broken**. The report's pacing and sensory conclusions are implementation-informed observations awaiting runtime validation.

No repository files were created, modified, or deleted. No Git operations were performed.

**Final recommendation:** Prioritize the six P1 corrections before expanding mechanics. Together they restore onboarding, expose existing build agency, and make the game more trustworthy at the moments when players are deciding whether their character-building choices worked.
