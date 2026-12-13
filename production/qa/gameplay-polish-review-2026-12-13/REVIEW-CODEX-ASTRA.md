# Ten Thousand Daos · Gameplay Polish Review

*Vạn Đạo Trường Sinh* · 13 December 2026 · Independent review of `424313c4dcfbe04bcd5a647d322e91abb6b71c28` · Godot 4.7.1 and native C++17

## Executive verdict

**Make the consequences of a build as dependable as its construction.** In a game where a season costs lifespan and a permanent Way choice shapes a life, a misleading recommendation can cost more than a difficult encounter. Start with the healing rules at ascension, the order of binding laws, the route a weak cultivator must survive, and the time actually gained in seclusion. Then connect desired items to people and give late lives a say in who makes history.

**20 findings · P0 0 · P1 7 · P2 11 · P3 2.** P0 means a verified systemic progression blocker or irreversible corruption. P1 means a substantial decision can be invalidated. P2 means a recurring loss of agency or an opportunity to deepen an existing loop. P3 means a larger optional design experiment. Rank combines breadth, stakes, and implementation cost. XS and S are local changes, M crosses systems, L requires new persistent behavior or substantial simulation work.

**Scope and confidence.** Static review of live code and structured data, including the native fight engine behind the Godot boundary. No game launch, runtime tests, simulated win rates, or comparisons with other reviews. Examples are calculations and proposed verification cases. Counts describe authored records, never encounter frequencies. Paths are relative to the repository root. The live fight screen is `src/ui/fight/fight_screen.gd`. Gameplay recommendations assume the existing seasonal clock, fixed continent, autonomous 1v1 fights and fighter-owned conditions.

### Strengths to preserve

- **Build choices already interact across systems.** In `assets/data/dao_do_map.json` I counted 8,066 nodes, including 1,759 notables and 58 keystones. The 19 groups in `assets/data/dao_do_masteries.json` contain 95 options, with paid reallocation. Mastery effects enter the stat sheet alongside tree and Way effects at `src/gameplay/character/stat_sheet.gd:516-532`. Preserve reversible experimentation alongside permanent Way commitments at `src/gameplay/dao/dao_way.gd:1164-1168`.
- **The combat economy gives time meaning.** Actual payment depends on cost, curses, alternative pools, health and qi. Diagram placement can alter costs. Fatigue starts at 60 seconds with exponent 2 in `assets/data/combat_engine.json` under K. See `native/fight_core/src/fight_engine.hpp:1701-1704,3411-3478` and `src/gameplay/crafting/diagrams.gd:903-938`. Preserve the 30–60 second same-realm target and the value of outlasting the opponent.
- **Craft has meaningful investment protection.** Materials bias affix weights, and raising a treasured item preserves its identity on failure. See `src/gameplay/crafting/refinery.gd:1186-1193,2026-2027`. Field growth, harvesting and transplanting already support planning across seasons at `src/gameplay/crafting/herb_field.gd:155-204,232-235`.
- **The world can pay off personal commitments.** Auctions evaluate candidate upgrades through mirror duels, ties can support cultivation, and a rebirth can outlive its sponsoring lineage. See `src/gameplay/economy/market_auctions_bidding.gd:76-95,375-376`, `src/gameplay/relationships/tie_tick.gd:600-608`, and `src/gameplay/session/session_succession.gd:645-654,722-734`. Keep that uncertainty and the distinction between an heir and a fresh life.

## Top 10 highest-ROI gameplay polish wins

| Rank | ID | Title | Pillar | Player impact | Effort |
|---:|---|---|---|---|:---:|
| 1 | GP01 | Explain the actual healing lock before tribulation | Cultivation | Prevents a sustain build entering a life-changing fight under a false assumption | S |
| 2 | GP02 | Price travel from the planned route | Seasonal survival | Makes scarce travel talismans and safer roads comparable | M |
| 3 | GP03 | Count retained cultivation and the warm-up | Pacing | Makes years-to-bottleneck trustworthy | S |
| 4 | GP04 | Preserve first and second Heaven’s Rules | Buildcraft | Restores a precise asymmetric counterplay choice | M |
| 5 | GP05 | Replay the engine’s Composed and Pressing clocks | Combat | Makes timing builds learnable from fights | M |
| 6 | GP06 | Include travel in quest slack | Quests | Gives a useful last chance to leave for a deadline | M |
| 7 | GP07 | Give false rumours a way to be investigated | Discovery | Avoids spending a life repeating a zero-chance search | M |
| 8 | GP08 | Show the first missed cast and its cost | Combat | Explains why a rotation stalled | M |
| 9 | GP09 | Count deployed swarms in build checks | Companions | Removes misleading advice for two specialist archetypes | S |
| 10 | GP10 | Match Way offers to the build being played | Buildcraft | Makes unusual builds easier to pursue without guaranteed offers | M |

## Deep gameplay polish findings

### P0 · No verified systemic blocker

No static evidence met the P0 definition. The review does not certify save safety, population balance or actual combat duration.

### P1 · Consequential decisions

#### GP01 · Healing is suppressed inside the trial

**Player problem.** A healer can reasonably expect to recover during combat and carry the resulting health forward. That distinction changes which arts are worth bringing.

**Evidence and cause.** `assets/l10n/ui/en.po:9705-9706` and `src/gameplay/session/advisor.gd:955` describe the interval between waves. Every wave sets `no_heal` at `src/gameplay/tribulation/tribulation_runner.gd:224-232`. It reaches the native setup via `src/gameplay/combat/fight/combat_service.gd:52-60` and `native/fight_core/src/fight_engine.hpp:299,2667-2673`. The shared heal path returns early for regeneration, art healing and leech at lines 1643, 3072 and 4023. Health carry and qi recovery are separate at `src/gameplay/tribulation/tribulation_rules.gd:167-174`. The two enabled-by-default steps have 2 and 3 waves in `assets/data/tribulation_rules.json`.

**Change and check.** Keep current difficulty initially. Before the breakthrough roll, identify the affected sources in the equipped loadout and distinguish health suppression from qi recovery. Reuse the escape warning pattern at `src/gameplay/session/game_session.gd:6919-6949`. Verify with a healer and a ward build, preserving boss secrecy. **S · low risk** for accurate guidance. Changing healing itself would require a separate survival study.

#### GP02 · The same journey has three risk calculations

**Player problem.** A vulnerable tán tu choosing between a longer road, speed and concealment needs the chance of trouble on that journey. Safe endpoints can conceal a dangerous middle stretch.

**Evidence and cause.** `src/gameplay/session/advisor_focus.gd:310-334` uses maximum endpoint danger and a single exponential with a fallback array of 0.05, 0.12, 0.25, 0.45. `assets/data/travel_rules.json` supplies `hazard_per_season` of 0.15, 0.35, 0.70, 1.20 instead of the queried `hazard_by_danger`. The picker defaults to 1.5 seasons, three stretches and 25% at `src/ui/greybox/map_screen.gd:4744-4746`, then estimates reductions at `src/ui/windows/focus_comparison.gd:841-851`. Execution uses the route’s stretch chances at `src/gameplay/world/travel.gd:442-456,517-531` and `src/gameplay/session/game_session.gd:2107-2139`.

**Change and check.** Feed both decisions from the existing read-only plan at `src/gameplay/world/travel.gd:783-792`. Compute the chance of at least one encounter as 1 − Π(1 − pᵢ), include time already spent when rounding arrival, and hide undiscovered detail. Test a dangerous middle stretch and all four talisman combinations. For two independent 20% stretches the aggregate should be 36%. **M · medium risk** around route caching and hidden information.

#### GP03 · Seclusion overstates progress twice

**Player problem.** The player may stop short of the desired breakthrough or mistake discarded cultivation for progress.

**Evidence and cause.** `src/gameplay/session/advisor_focus.gd:349-363` applies the enhanced rate to the first share. The live stepper sends a warm-up on season one at `src/gameplay/session/session_multi_runner.gd:665-672`. With a flat base rate R and four full seasons, the 1.2 multiplier in `assets/data/cultivation_realms.json:208` gives 4.8R forecast and 4.6R earned before waste. The duration picker divides remaining need by the one-year estimate at `src/ui/greybox/map_screen.gd:12639-12655`. The session reports gross gain at `src/gameplay/session/game_session.gd:1338-1343` even though `src/gameplay/cultivation/cultivation_rules.gd:120-137` returns waste. The direct years command also omits warm-up at `src/gameplay/session/game_session.gd:1828-1837`.

**Change and check.** Share a first-season plus steady-rate projection, apply warm-up once per run, and report retained and discarded amounts separately. Keep the existing bottleneck stop. Verify 4.6R, a partly used first season, resume after a pause, and a bar with only 0.1R remaining. **S · medium risk** if legacy command semantics change.

#### GP04 · The second Heaven’s Rule loses its privileged position

**Player problem.** A player who wants mutual slowing and enemy-only healing suppression cannot reliably express the reverse of a player who wants mutual healing suppression and enemy-only slowing.

**Evidence and cause.** `assets/data/combat_effects.json:95814-95933` promises a foe-only second rule. The base records at lines 68162–68257 apply Withering or Slowed Time to both sides by membership. The upgrade tests count ≥ 2 and membership again. Selection preserves insertion order at `src/gameplay/dao/dao_way.gd:3081-3093`, but both compilers expose option flags and count at `native/fight_core/src/build_compiler.hpp:5512-5529` and `src/gameplay/combat/fight/build_file_compiler.gd:754-767`. The advisor actually pairs No Mending with Measured Haste at `src/gameplay/session/advisor.gd:1309-1312`.

**Change and check.** Compile explicit first and second picks. Scope the first rule to its normal effect and the second to the foe exactly once. Keep the existing −20 L2 trade at `assets/data/combat_effects.json:95963`. Reverse the pair and compare each side’s statuses on the first pulse in both backends. Cover one pick and No Refusal separately. **M · high risk** around old presets and compiler parity.

#### GP05 · Basic attacks can mask Composed in replay

**Player problem.** A player watching a quiet rotation can conclude that a working Composed build never activates. A dodge can produce the opposite error.

**Evidence and cause.** Native rhythm uses an action clock, movement clock and stance overrides at `native/fight_core/src/fight_engine.hpp:2528-2547,3095-3100,3680-3683`. Basic attacks have their own schedule at lines 3258–3263. Playback resets last action on every art and every non-companion hit at `src/ui/fight/fight_playback.gd:204-220`. The crest infers Composed from that timestamp at `src/ui/fight/fight_hud_telegraphs.gd:543-558`. Default basic cooldown is 1 second, Composed 2 seconds and Pressing 1 second in `assets/data/combat_engine.json`. I counted 25 effect definitions containing at least one exact own/foe read of composed, composed_time or pressing in `assets/data/combat_effects.json`.

**Change and check.** Record native rhythm transitions or clock changes in logged fights only. Show the triggering action or evade when inspecting a transition. A basic-only sequence with hits each second and no evades should permit Composed at two seconds. Verify movement, stance overrides and seeking backward. **M · medium risk** to log volume and old replay compatibility.

#### GP06 · A quest can look comfortable after the last viable departure

**Player problem.** A visit stage can show zero remaining work even when arriving in time is impossible.

**Evidence and cause.** Quest creation prices travel in the deadline at `src/gameplay/quests/quest_rules.gd:204-216`. Both `src/gameplay/session/advisor.gd:1721-1729` and `src/gameplay/session/game_query.gd:7301-7312,7335` sum stage work only. Visit costs zero in `assets/data/quest_rules.json`, and 169 of 225 templates contain a visit in `assets/data/quest_templates.json`. The season tick lapses a quest at or after deadline at `src/gameplay/quests/quest_service.gd:1043-1050`. Travel ticks before arrival callbacks at `src/gameplay/session/game_session.gd:2132-2146,2043-2048`.

**Change and check.** Share a remaining-route estimate based on known mandatory stops, partial mission progress and current travel options. Respect defeat holds at `src/gameplay/quests/quest_service.gd:1012-1021`. Distinguish an inaccessible destination from a zero-length leg. Test a two-season visit with one, two and three seasons left, including arrival on the expiry boundary. **M · medium risk** for moving targets and uncertain routes.

#### GP07 · False rumours can consume unlimited search seasons

**Player problem.** A misleading rumour can be a good story. Repeatedly paying lifespan and facing danger for a displayed positive chance that is actually zero teaches the player to distrust all clues.

**Evidence and cause.** `assets/data/travel_rules.json` sets rumour chance 0.25, false share 0.20 and quality 0.5–1.0. At `src/gameplay/world/discovery.gd:55-76` an empty local pool also forces selection from elsewhere if available. The actual probability is zero for a false clue at lines 124–125. Lines 185–197 calculate the printed percentage after explicitly clearing that flag. Search spends a season and may trigger danger at `src/gameplay/session/game_session.gd:2314-2328`.

**Change and check.** Label the number as conditional on a true lead. Let a known local contact corroborate or contradict it for time, favour or money, and retain prior searches in the clue record. Avoid revealing hidden tiles or guaranteeing discovery. Test a false-only region, a real but elusive site and conflicting leads. **M · medium risk** to discovery pacing.

### P2 · Recurring friction and opportunities for deeper play

#### GP08 · Explain the first missed cast

**Player problem.** A cheap attack can keep firing while the expensive enabler that makes the build work never fires. An end-of-fight low-qi percentage does little to explain that loss.

**Evidence and cause.** `src/ui/fight/fight_log.gd:247-258,271-279,295-310` tests the cheapest positive qi cost and reports a time share. `src/ui/fight/fight_screen.gd:6121-6136` requests three reasons. Native resolution skips a failed payment at `native/fight_core/src/fight_engine.hpp:2950-2952`. The real calculation includes diagram node cost, one-shot adjustments, alternative pools, blood casting and a spend restriction at lines 3416–3479. Low qi and a refused cast are different observations.

**Change and check.** For logged fights, retain the first missed payment per art and summarize repeated misses by reason. Let the player jump to the first gap, inspect required versus available resources and see which cast went through instead. Avoid counting every simulation update as a separate missed cast. Verify with a cheap filler plus costly enabler and with successful blood casting. **M · medium risk** to recording overhead. Keep ranking simulations uninstrumented.

#### GP09 · Companion advice mistakes ownership for deployment

**Player problem.** A swarm-only specialist can receive a phantom companion warning. Owning an inactive or disloyal beast can suppress the same warning.

**Evidence and cause.** `src/gameplay/combat/fight/build_preflight_analyzer.gd:372-386,779-781` checks beast count and summon arts. That flag reaches `src/ui/windows/build_preflight_strip.gd:508-516`. Actual eligibility checks owner, life, deployment and loyalty at `src/gameplay/combat/fight/fighter_compiler.gd:2299-2309`, then evaluates swarm trimming and emits companion-tagged swarms at lines 2455–2477 and 2493–2512. The swarm budget already has a breakdown at `src/gameplay/character/insect_colony_keeper.gd:91-131`.

**Change and check.** Feed effective combat participants into preflight and distinguish generic companion effects from beast-only conditions. Explain disabled, disloyal and trimmed-to-zero cases. Test a deployed swarm alone, an inactive beast alone, a summon art and a mixed pack. **S · low risk** if the existing eligibility computation is reused.

#### GP10 · Affinity offers overlook many build concepts

**Player problem.** A character defined by a specialist item, mastery or swarm has little influence over the two supposedly build-matched Way slots. A future manual unlock can already influence them.

**Evidence and cause.** `src/gameplay/dao/dao_way.gd:1564-1637,1734-1757` collects slotted manual elements, all listed abilities and strong roots, then shuffles candidates for two slots. Joining the explicit table at lines 54–90 against `assets/data/dao.json` yields 52 distinct valid IDs. **231 of 301** Ways have both an empty requirement and no entry in that table, including 47 rules and 12 companion Ways. They cannot enter through this affinity function. Wildcards, themed offers and sect picks remain available. In `assets/data/items_cong_phap.json`, 202 of 269 templates contain a later-layer ability.

**Change and check.** Give one affinity slot evidence from currently enabled effects, active art tags, mastery and deployed companions. Let the other represent roots or future manual potential. Retain the five-choice base, deterministic keyed draws, eligibility, wildcards and reroll. Compare otherwise identical characters before and after a swarm or keystone becomes active. **M · medium risk** to seeded offers. Version the draw policy for existing saves.

#### GP11 · Work is hard to compare with cultivating or exploring

**Player problem.** A weak rogue needs a credible income route. Later, the same base estimate badly understates the value of a season and gives no warning about a short-paying client.

**Evidence and cause.** The focus estimate at `src/gameplay/session/advisor_focus.gd:280-295` uses base, mission stat and time share. The map option at `src/ui/greybox/map_screen.gd:4690-4696` presents a generic work note and risk. Execution applies realm scale, Metal affinity and the actual payer’s balance at `src/gameplay/session/game_session.gd:1891-1913`, then rolls injury at lines 1925–1927. `assets/data/session_actions.json` has 8 LT bounty base, 10 LT sect base, multipliers 1/8/60/400/3,000 and a 10% injury roll for 20 percentage points of vitality before the floor. A neutral full-season Core Formation bounty asks for **480 LT**, while the focus calculation gives **8**. The nearest-work finder checks known open sites at `src/gameplay/session/advisor.gd:2685-2719`.

**Change and check.** Share the gross calculation and give a payment-confidence hint using only disclosed client information. Compare a local bounty and reachable sect work after journey time, injury exposure and contribution. Verify Metal affinity, a half season and an underfunded pool. **S · low risk**. Keep starting power and payments unchanged.

#### GP12 · The generic ink estimate misses pattern-free talismans

**Player problem.** The first usable crafting route can look locked until the player learns a pattern. A generic price can then point them at an unaffordable craft.

**Evidence and cause.** `src/gameplay/session/advisor_focus.gd:421-433` requires a nonempty pattern list and queries an absent `base_ink_by_tier` with a 10 LT tier-zero fallback. In `assets/data/crafting_talismans.json`, 11 of 12 definitions require no pattern, four of those have minimum level zero. Fireball has base value 4 and yield 6. At tier zero and no discount, actual ink is ceil(0.625 × 4 × 6) = **15 LT** at `src/gameplay/crafting/talismans.gd:159-168,426-439,471-476`. The actual attempt validates skill, pattern when required, and materials at lines 1375–1403.

**Change and check.** Run the same read-only check for the chosen template, or find a feasible known or pattern-free example for a generic focus. Test Fireball with no learned patterns, materials in hand and 14 versus 15 LT. Keep the distinction between an advisor defect and the actual crafting gate. **S · low risk**.

#### GP13 · A second furnace can lose its budget after the first brew

**Player problem.** A player who planned two attempts can pay for the first, lose the second and still spend the season. Conversely, a discounted pair can fail the upfront check.

**Evidence and cause.** `src/gameplay/session/game_session.gd:3099-3117,3138-3149` reserves separate ingredients but adds two character-free fuel quotes. `src/gameplay/crafting/alchemy.gd:243-254,276-299` recalculates kiln fuel, conditionally pays a per-use fee and falls back to regular fuel. `src/gameplay/world/great_projects_perks.gd:1076-1115` supplies both fee and multiplier. When a paid first use costs more than its fuel saving, exact base-pair funds can leave too little for the second. The single Brew estimate at `src/gameplay/session/advisor_focus.gd:377-387` also uses base fuel.

**Change and check.** Quote both attempts in order using a simulated remaining purse. Offer ordinary brewing when it preserves both attempts, and confirm fees before consuming anything. Test exact base money, a patron discount, zero-fuel breakthrough recipes and ordinary failure. Preserve ingredient loss on a legitimate failed roll. **M · medium risk** to fees, transaction order and the seeded roll stream.

#### GP14 · Patrols can be worked from a distant home

**Player problem.** A posted frontier patrol and a local job can cost exactly the same travel effort, even when the quest names a distant destination and prices the journey.

**Evidence and cause.** All 133 mission stages in `assets/data/quest_templates.json` specify a place slot, 84 target and 49 offer. Examples include `qt_errand_patrol_duty` and `qt_ordinary_ruin_survey`. `src/gameplay/quests/quest_generator.gd:1124-1138` binds places and accumulates travel. The action at `src/ui/windows/quests_window.gd:703-707` calls through `src/gameplay/session/game_session.gd:8444-8458` to `src/gameplay/quests/quest_service.gd:635-654`, which increments progress without checking location. Deliveries check location at lines 577–584. The design question is which contracts actually require travel.

**Change and check.** Distinguish field duty from remote support in the template. Require presence for physical patrols, exclude unnecessary travel for remote work, and recalculate deadlines together with GP06. Honour outstanding contracts. Verify one nearby and one remote patrol, cancellation before spending time and freely placed support work. **M · medium risk** to existing quest feasibility.

#### GP15 · Seclusion can pass a watched auction or a critical bill

**Player problem.** A player can make careful preparations, enter seclusion, then miss a target auction or lose an important formation level before the next decision.

**Evidence and cause.** The advisor knows about auction dates and consignments at `src/gameplay/session/advisor.gd:810-829,847-868`. Open auctions clear before the next season at `src/gameplay/session/game_session.gd:1404-1411`. Annual shortfalls reduce a formation at `src/gameplay/crafting/formations.gd:201-222`. The stepper checks major events, battles, breakthroughs, bottlenecks, lifespan, health, explicit stops and companion warnings at `src/gameplay/session/session_multi_runner.gd:486-509,692-702`. Those checks do not directly test auction windows or upcoming shortfalls. `assets/data/economy.json` specifies a four-season announcement for a four-year periodic auction.

**Change and check.** Let players nominate an auction, quest or essential upkeep payment before a long retreat. Offer one boundary stop at the last actionable season, including travel to the venue. Provide a deliberate “continue through” choice. Compute cash needs in existing order, including residence, abode, works and companion costs at `src/gameplay/session/game_session.gd:1312-1316,1380-1387,1512-1522,1592`. Test a watched sale, a routine unwatched sale and two simultaneous warnings. **M · medium risk** of excessive interruptions.

#### GP16 · A centennial opening can advertise a relic somewhere else

**Player problem.** A late-life pilgrimage may be impossible to complete at the announced site, even when the player wins the race to get there.

**Evidence and cause.** `src/gameplay/world/evergreen_world_cycles.gd:343-358,366-398` rotates sites and names a relic. The selector at lines 511–540 scores the entire lost-item list, with same-site and same-region bonuses but no geographic requirement. Lines 443–460 store an eight-season flag and a winner immediately. Ordinary exploration checks the independent gate cycle and searches items owned by the current place at `src/gameplay/session/game_session.gd:1945-1953,1970-1986`. The announcement alone neither relocates a relic nor proves the gate open.

**Change and check.** Select an accessible site against the actual opening schedule. Name a local relic only when its current owner is that site. Turn a regional rumour into a traceable lead, and record the eventual finder at resolution. Test an empty site with a distant legendary, a sealed site, and an NPC who claims the relic first. **M · medium risk** to event memory. Preserve unique ownership.

#### GP17 · Turn an incomplete set into a social objective

**Player problem.** Knowing the next piece’s name and bonus is only half the game. A nonviolent collector needs a reason to cultivate a relationship with a holder who may never sell equipped gear.

**Evidence and cause.** Joining `assets/data/items_sets.json` pieces to `assets/data/items_named.json` by ID resolves every piece. **161 of 173 sets** have a holder and exactly the source list [npc] on every piece. In 146 of those, all pieces name the same authored holder. These counts describe authored provenance. Current possession may change. The card lists pieces and thresholds at `src/ui/windows/item_card_view.gd:1425-1458`. `src/gameplay/interaction/interaction_rules.gd:442-453,471-483` excludes equipped and protected items before attitude unlocks trade. Generic equipment advice checks open slots at `src/gameplay/session/advisor.gd:3375-3397`.

**Change and check.** Let a discovered piece sponsor an inquiry through a teacher, sect contact or broker. A known owner could request a replacement commission, offer first refusal when upgrading, or decline. Recheck ownership at completion, respect binding and avoid revealing unseen inventories. Test a living wearer, a deceased holder and a legitimately unavailable piece. **M · medium risk** to rarity and narrative spoilers.

#### GP18 · Patron standing depends on how the payment is split

**Player problem.** Two supporters can fund the same work with the same total in the same season and receive different political credit.

**Evidence and cause.** `assets/data/great_projects.json` sets minimum pledge 100 LT, standing unit 1,000 LT and member contribution 0.5 per LT. `src/gameplay/world/great_projects_sim.gd:731-751,782-818` accumulates patronage but converts each receipt independently to whole standing units. With enough room, neutral standing and unused eligibility, a single 1,000 yields one raw point. Two 500s give zero, while a member gets 500 contribution either way. Provincial funding uses the mission reward path at `src/gameplay/session/game_session.gd:1205-1209` and `src/gameplay/sects/sect_members.gd:526-532`.

**Change and check.** Track eligible LT and credited standing per holder per season. Award the difference from the season’s cumulative entitlement with consistent diminishing returns. Show the next recognition threshold and patron access separately. Verify 1,000, 500 + 500 and 10 × 100, including save/load and a change of holder. **S · medium risk** around persisted political credit.

### P3 · Optional endgame and replay experiments

#### GP19 · Let an heir inherit a build idea

**Player problem.** A defining enabler can lose out to a higher-tier collectible when the player chooses a successor. That can sever the connection between the life just played and the next one.

**Evidence and cause.** `src/gameplay/meta/karmic_rules.gd:326-359` describes candidates through talents, roots, perks, ties and cost. At `src/gameplay/session/session_succession.gd:512-524,970-975,1003-1049` a held estate is settled automatically. Bound gear, breakthrough supplies and certain advanced manuals are excluded. Remaining heirlooms are ordered by named status, Phù Bảo, equipped status, tier, rarity and ID. The default heirloom count is three. Karma already distinguishes fresh advancement from merely inheriting a realm at `src/gameplay/meta/karmic_rules.gd:39-49`.

**Change and check.** Preview the eligible estate against each candidate. Let a player prioritize a legal heirloom within the existing allocation and show what it displaces. Leave default settlement intact for quick continuation. Test a weaker successor, a bound signature piece and declining the choice. **M · medium risk** to estate consistency. No additional items, inherited stats or karma.

#### GP20 · Make the late tournament a contest the player can enter

**Player problem.** A mature character can read about a champion crowned by the world without a way to challenge the result through that cycle. A specialist built to upset a stronger rival has a natural reason to attend.

**Evidence and cause.** `src/gameplay/world/world_ticker.gd:1227` ticks the evergreen cycles. `src/gameplay/world/evergreen_world_cycles.gd:739-742,1077-1095,1123-1145` alternates auctions and tournaments, picks contender zero as victor and writes the result and active flag together. Lines 1149–1182 exclude the player and sort by realm, stage, power and ID. Existing nonlethal sparring starts at `src/gameplay/interaction/interaction_service.gd:1347`.

**Change and check.** Announce a host and incumbent before settlement. Allow an eligible entrant to travel for one optional nonlethal 1v1 challenge, or sponsor an existing disciple. Record the outcome and a future rivalry. Use the existing autonomous outcome when no one intervenes. Test absence, a deceased incumbent, a challenger upset and save/load during registration. **L · high risk** to event scheduling and long-world determinism. Begin with a single challenge and no new power currency.

## Verification priorities

1. **Fix decision accuracy first.** Compare forecast and resolution on identical fixtures for GP01–GP06, GP09 and GP11–GP14. Preserve seeds, ledger balance, preview purity and visibility of hidden information. For GP04 inspect actual status recipients. For GP05 check transition timestamps in a recorded fight.
2. **Observe choices in short playtests.** Can a new rogue explain why they chose work over exploration, how they will check a rumour and which trip is survivable? Can a specialist identify the payment or timing event that broke their rotation and choose one meaningful adjustment? Record the answer before offering a hint.
3. **Protect the existing balance envelope.** Keep player-edge targets 0.70 / 0.70 / 0.30 / 0.20 and roughly 27 Nguyên Anh and 3 Hóa Thần in 5,000 cultivators as director-supplied guardrails. Use comparable cohorts for rule changes. `tools/balance/autoplay.gd:2-20,61-64` supports origin, policy, edge, Way, ratings and tribulation controls. Its documented default disables rankings. Record those flags explicitly and assess population separately. Strong specialist wins alone are no reason to retune.

## Strategic open questions for the Game Director

1. **How much agency belongs inside a fight?** Keep all tactics in preparation and let players study failed casts, or allow a precommitted contingency such as conserving qi after a failed payment? I would test the diagnostic first. Playback currently supports pausing, stepping, speed and skipping at `src/ui/fight/fight_screen.gd:13,741-768`.
2. **What should tribulation demand from healers?** Should they convert to another form of sustain for the trial, or retain in-wave healing while carrying health between waves? The existing rule is a major build test. Change it only after comparing survival by archetype.
3. **How much control should a player have over permanent Way offers?** Prefer one mechanically influenced affinity slot with room for surprise, or let players explicitly declare an intended specialization? Either can preserve the current number of offers and keyed draws.
4. **Who should write late history?** Should the longest-lived player have a personal right to challenge for a title, or should a chosen disciple become the main vehicle for that ambition? That choice determines whether to prototype GP19 or GP20 first.
