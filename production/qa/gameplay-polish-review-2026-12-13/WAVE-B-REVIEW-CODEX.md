# Ten Thousand Daos · Vạn Đạo Trường Sinh
## Independent post-Wave B review · 13 December 2026

**NEEDS FIXES** · **P0 0 | P1 6 | P2 20 | P3 2** · 28 findings

The first fixes should connect the actual Lv 110 choice and long-retreat completion to their handlers. Then protect the player’s investment in auction lots and ascension rewards, and correct the build advice. A green isolated test can coexist with each of these failures.

### Scope and evidence

I reviewed the working tree against `424313c4d`. The five lane implementations, five targeted test files, shipped data, native FightCore sources, WASM library and ADR-0006 were present. This is a static review with in-memory JSON, diff and source checks. The reported 208/208 pass is supplied evidence. I did not run Godot, rerun GdUnit, read other Wave B reviews, or change the game. Runtime pacing, long-horizon economy totals and 30–60 second fight distributions remain unmeasured.

P0 denotes a general release blocker such as demonstrated save destruction. P1 denotes a broken core path, material exploit or misleading core build decision. P2 denotes narrower gameplay, data or interface errors. P3 denotes presentation or counting defects. All paths are repository-relative. Each numbered finding is counted once.

## P1 · Required before integrating Wave C

### 01 · P1 · Code · B1/B5 · The live pinnacle choice never starts the trial

Both choices emit `ascend_upper_realm` at `assets/data/events_hooks.json:132843` and `assets/data/events_hooks.json:132946`. The live caller supplies neither session, callback nor session difficulty at `src/gameplay/session/game_session.gd:8666-8676`. The engine adds only time and story handlers at `src/gameplay/events/event_engine.gd:859-865`. Both resolver defaults are empty at `src/gameplay/events/event_resolver.gd:39-40`. With the shipped enabled rule at `assets/data/tribulation_rules.json:4`, the fallback returns a trial-required message at `src/gameplay/events/event_resolver.gd:2627-2667`. The choice then clears at `src/gameplay/session/game_session.gd:8807`. Passing the session alone would trip the pending-event guard at `src/gameplay/session/game_session.gd:844-851` and `src/gameplay/session/game_session.gd:7434`.

Return a ritual request from the resolver. Let the session consume the current choice, run the guarded action exactly once before draining other events, and propagate the complete result. Restore the choice on refusal. Exercise both shipped hooks through real `choose()` with success, fatal failure and disabled trials. The mock at `tests/unit/events/wave_b5_capstones_and_events_test.gd:462-467` bypasses both seams.

### 02 · P1 · Code · B1/B5 · Emergence fails at the three-year boundary

`src/gameplay/session/session_multi_runner.gd:769-780` marks emergence fired and dynamically passes seven arguments. `src/gameplay/events/event_engine.gd:273-277` accepts three, with elapsed seasons second and an options dictionary third. The call cannot bind. Both synchronous and stepped exits reach it at `src/gameplay/session/game_session.gd:1954-1955`, `src/gameplay/session/session_multi_runner.gd:1050` and `src/gameplay/session/session_multi_runner.gd:1702`. The direct test at `tests/unit/events/wave_b5_capstones_and_events_test.gd:525` uses the correct signature.

Call the typed method with player, elapsed seasons and options containing sheet, RNG, year, season and pending state. Mark it fired only after delivery or queuing. Verify one event after 12 seasons, none after 11, and no lost pending choice.

### 03 · P1 · Gameplay · B1 · Consign and cancel gives a free full item respec

`src/gameplay/economy/market_auctions.gd:370-381` refunds a tree on consignment. `src/gameplay/dao_do/side_tree.gd:793-804` erases its ranks and credits all shared points. Before opening, cancellation returns both the same item and the full listing fee at `src/gameplay/economy/market_auctions_clearing.gd:487-504`. A player can repeatedly rebuild a valuable artifact without the pill or LT cost imposed at `src/gameplay/dao_do/side_tree.gd:719-741`.

Keep the ranks and points reserved while consigned. Exclude valid escrow from orphan reconciliation at `src/gameplay/dao_do/side_tree.gd:823-830`, restore on return, and refund exactly once on final ownership loss. Test cancel, unsold, save/load while listed and NPC sale with point and purse assertions.

### 04 · P1 · Gameplay · B1/B4 · A successful ascension loses the victory reward

An example treasure is defined at `assets/data/tribulation_bosses.json:2158-2164`. The runner builds reward choices at `src/gameplay/tribulation/tribulation_runner.gd:351-354` and returns them at `src/gameplay/tribulation/tribulation_runner.gd:399`. The session ends life at `src/gameplay/session/game_session.gd:7570-7579` without creating or escrowing a reward. The ordinary claim action rejects ended lives at `src/gameplay/session/game_session.gd:7128-7134` and `src/gameplay/session/game_session.gd:838-839`. Succession clears the result at `src/gameplay/session/session_succession.gd:601-603`. The escrow helper at `src/gameplay/session/session_succession.gd:89` has no production caller. The test seeds it directly at `tests/unit/session/wave_b4_succession_legacy_test.gd:339`.

Persist the earned choices for Continue, materialize the selected eligible reward once through the existing factory and move it to validated escrow before the estate picker. Verify survival → save/load → heir, plus no grants on defeat, disabled ritual or retirement.

### 05 · P1 · Code · B2 · Sustain advice drops the compiled modifiers

`src/gameplay/combat/fight/fighter_profile_loader.gd:349-351` indexes always-on entries as arrays of effect, value and arguments. `src/gameplay/session/game_query.gd:8578-8595` accepts only dictionaries and objects, so those entries contribute zero. The same calculation clamps negative cost reductions to zero and omits effect-based art speed at `src/gameplay/session/game_query.gd:8638-8659`. FightCore applies the signed modifier and contextual speed at `native/fight_core/src/fight_engine.hpp:3462` and `native/fight_core/src/fight_engine.hpp:5895`. The resulting sustainable flag and time to exhaustion can recommend the wrong build.

Use a shared FightCore evaluator for opening modifiers, conditions, scaling and per-art filters. Preserve negative costs. Compare a baseline, Carefree Immortal and a cost-increasing Way against deterministic burn and regeneration traces, including the 30–60 second window.

### 06 · P1 · Gameplay · B1/B3 · The two retreat entry points enforce different rules

The synchronous action at `src/gameplay/session/game_session.gd:1883-1931` checks the general guard and bottleneck, then advances seasons directly. It skips safety, active-job and focus requirements at `src/gameplay/session/session_multi_runner.gd:917-935` and `src/gameplay/session/advisor_focus.gd:362-371`, plus all six preference checks at `src/gameplay/session/session_multi_runner.gd:593-755`. Conversely, stepped entry accepts an existing bottleneck, records it as already present at `src/gameplay/session/session_multi_runner.gd:58-70` and stops only on a new transition at `src/gameplay/session/session_multi_runner.gd:822`. A player can bypass the location rule or lose years against an existing bottleneck.

Share one entry validator and boundary evaluator across both paths. Preserve an explicit override only for a separately intended herb retreat. Test identical saves at an unsafe location, under 50% focus, at a bottleneck and with a watched auction.

## P2 · Gameplay integrity and interface corrections

### 07 · P2 · Code · B1/B5 · Saving or teardown can dispatch a story

`src/gameplay/session/session_persistence.gd:34` and `src/gameplay/session/session_persistence.gd:409` call the same cleanup used by shutdown at `src/gameplay/session/game_session.gd:10143`. After 12 seasons, `src/gameplay/session/session_multi_runner.gd:2130-2134` attempts a gameplay event there. Once 02 is fixed, an interrupted save can draw from the session stream, start a story and set its cooldown at `src/gameplay/events/event_engine.gd:332-347`. The busy check in the caller comes after the draw at `src/gameplay/session/session_multi_runner.gd:781-785`.

Split passive cleanup from deliberate retreat completion and check blockers before generating an event. Compare world records, pending decisions and RNG across saving a paused 12-season run. ADR-0006 permits releasing transient handles at `docs/architecture/adr-0006-game-session-facade.md:93-100`.

### 08 · P2 · Code · B1/B2 · Sanctuary preview and settlement use different formulas

`src/gameplay/session/game_query.gd:7199-7212` takes the maximum of explicit prep and reciprocal backlash. `src/gameplay/session/game_session.gd:7449-7461` gives explicit input precedence, otherwise uses 1 plus the reduction and checks affordability. A 0.8 backlash multiplier yields 1.25 in preview and 1.20 in play. A caller can also supply 1.5 without paying or visiting the pavilion. This feeds rest pulses at `src/gameplay/tribulation/tribulation_rules.gd:237-242`.

Share a pure quote derived from entitlement, location and purse. Restrict overrides to test injection and settle the quoted fee once. Compare previews and actual waves with and without funds.

### 09 · P2 · Code · B1 · A refused ascension can still spend resources

At `src/gameplay/session/game_session.gd:7446-7459` prep is cleared and the fee can be charged before validation completes. The action overwrites the last result and returns failure at `src/gameplay/session/game_session.gd:7540-7545`. Concrete refusal paths include insufficient pool and draw failure at `src/gameplay/tribulation/tribulation_runner.gd:74-75` and `src/gameplay/tribulation/tribulation_runner.gd:89-91`. This violates the unchanged-on-refusal contract at `docs/architecture/adr-0006-game-session-facade.md:93-95`.

Stage the run using an immutable quote. Commit prep, ledger transfer and result only for accepted runs. Force a runner refusal and assert the purse, ledger, prep, RNG and previous result are unchanged.

### 10 · P2 · Gameplay · B1 · Competitive duels receive free consumable effects

The head trial and tournament use the same helper at `src/gameplay/session/game_session.gd:9835` and `src/gameplay/session/game_session.gd:9942`. It compiles the live foreseen loadout and read-only diagrams, resolves combat and returns without settlement at `src/gameplay/session/game_session.gd:10030-10059`. Belt pills enter through `src/gameplay/session/game_session.gd:4603-4615` and `src/gameplay/combat/fight/fighter_compiler.gd:723-736`. Ordinary fights have a settlement path at `src/gameplay/events/event_resolver.gd:1339-1350`.

Either exclude consumables for both competitors or settle actual uses and fuel after accepted results. Test with one armed pill and a charged diagram on both win and loss.

### 11 · P2 · Gameplay · B1/B3 · Upkeep warning can miss the bill that evicts the player

The wake calculation at `src/gameplay/session/session_multi_runner.gd:537-590` includes abode, works, formations and beasts. It omits rent, personal Great Projects and insect colonies, which the advisor prices at `src/gameplay/session/advisor_focus.gd:869-877`, `src/gameplay/session/advisor_focus.gd:919-930` and `src/gameplay/session/advisor_focus.gd:943-959`. Actual rent runs before cultivation and downgrades an unpaid lease at `src/gameplay/session/game_session.gd:1337-1341` and `src/gameplay/session/game_session.gd:3163-3186`. The first boundary check follows the first tick at `src/gameplay/session/session_multi_runner.gd:1003` and `src/gameplay/session/session_multi_runner.gd:1029`.

Use one next-season quote, respecting paid and prepaid exceptions, before the first bill and on subsequent boundaries. Test a rent-only shortfall and a prepaid colony.

### 12 · P2 · Code · B1/B3 · The stepped digest overstates progress

`src/gameplay/session/game_session.gd:1366-1370` separates raw, retained and wasted cultivation. The synchronous summary uses retained progress at `src/gameplay/session/game_session.gd:1937`. The stepped path adds gross gains at `src/gameplay/session/session_multi_runner.gd:1005-1009` and exposes only that total at `src/gameplay/session/session_multi_runner.gd:881`. The advisor projects the entire planned duration even when it forecasts a bottleneck at `src/gameplay/session/advisor_focus.gd:380-405`.

Carry both totals through pause, resume, completion and death. Label a gross projection explicitly and show the retained amount through the expected stop. Compare the same near-bottleneck character through both paths.

### 13 · P2 · Code · B2 · Autopsy credits evasion to the attacker

FightCore emits the defender as the side of each evade at `native/fight_core/src/fight_engine.hpp:3703`, `native/fight_core/src/fight_engine.hpp:3714` and `native/fight_core/src/fight_engine.hpp:3760`. The packer supplies no other side at `native/fight_core/src/fight_core.cpp:369-376`. The summary uses the opposite side at `src/gameplay/session/game_query.gd:5441-5446`. The test fabricates an explicit other side at `tests/unit/session/wave_b2_query_and_delta_test.gd:230-233`.

Accumulate on the logged defender and test an actual native evade row with no other field. Distinguish decoy and untargetable reasons if the label means rolled evasion.

### 14 · P2 · Code · B2 · Hidden boss identity escapes the redacted section

`src/gameplay/session/game_query.gd:5874-5890` clears the nested identity. The enclosing result still exports the raw enemy ID at `src/gameplay/session/game_query.gd:6259-6267` and copies arbitrary supplied odds at `src/gameplay/session/game_query.gd:6280-6281`. The resolver supplies the underlying ID at `src/gameplay/events/event_resolver.gd:1326-1329`. The secrecy test checks only the nested dictionary at `tests/unit/session/wave_b2_query_and_delta_test.gd:377-381`.

Compute secrecy once, redact the enclosing ID and whitelist safe odds fields. Assert no sentinel ID or name occurs anywhere in the serialized prep DTO.

### 15 · P2 · Code · B2/B3 · Quest journal and wake stops can give different departure dates

Offers and journal entries use a raw grid trip or graph path at `src/gameplay/session/game_query.gd:8096-8107`, `src/gameplay/session/game_query.gd:8135` and `src/gameplay/session/game_query.gd:8207`. Advisor checks visibility and calls the journey planner at `src/gameplay/session/advisor.gd:1827-1838`. Wakes call the full route planner at `src/gameplay/session/session_multi_runner.gd:613-631`. That planner applies project and beast-tide steps at `src/gameplay/world/travel.gd:992-998`. A modified road or unknown destination can therefore produce contradictory reachability or slack.

Share a pure leg planner with the same knowledge and season inputs. Assert identical remaining seasons on an affected route and matching unreachable status for a hidden destination.

### 16 · P2 · Gameplay · B2 · Arbitrage shows unaffordable trades as realized profit

When free capacity is zero, `src/gameplay/session/query_market.gd:1599-1601` substitutes full capacity. When the wallet buys zero units, `src/gameplay/session/query_market.gd:1654-1658` skips the wallet bound. Flags are present, but these batches still get realized profit, ranking and profitable counts at `src/gameplay/session/query_market.gd:1722-1758`. Prices also use fixed inputs at `src/gameplay/session/query_market.gd:1615-1616` and `src/gameplay/session/query_market.gd:1665-1667`, bypassing the character, price modifiers and VIP terms used at `src/gameplay/economy/market.gd:1534-1549` and `src/gameplay/economy/market.gd:1934-1947`.

Clamp executable batches to the actual minimum including zero. Separate hypothetical routes and share the live bulk quote. Compare a zero-LT case, full cargo and a merchant build against actual receipt totals.

### 17 · P2 · Code · B2 · Sect controls cannot distinguish available actions

Treasury rows expose only affordability at `src/gameplay/session/game_query.gd:9134-9138`, omitting hostility, rank and seasonal claims enforced at `src/gameplay/session/game_session.gd:9698-9714`. The vassal DTO applies one player cost gate to both modes at `src/gameplay/session/game_query.gd:9273-9314`. Only soothe charges the player at `src/gameplay/sects/sect_politics.gd:4204-4222`. Press moves funds between sects at `src/gameplay/sects/sect_politics.gd:4271-4279`.

Expose independent eligibility, cost and refusal reason for each slot and mode using shared pure checks. Test an already-claimed slot and a penniless elder who can press but cannot soothe.

### 18 · P2 · Gameplay · B4 · Older heir saves can receive unearned stage karma

New heirs record their stage at `src/gameplay/session/session_succession.gd:755`. Without that field, `src/gameplay/session/session_succession.gd:2203-2218` assumes zero. A generation-two heir loaded at stage 3 in their starting high realm can immediately die and receive two stage credits under `src/gameplay/meta/karmic_rules.gd:161-167`. Existing baselines at `src/gameplay/session/game_session.gd:10810-10826` contain no stage. The old-save test at `tests/unit/session/wave_b4_succession_legacy_test.gd:549-564` covers an estate awaiting succession.

On first load of an active legacy heir, recover a trustworthy starting stage or conservatively baseline the current stage once. Verify zero fresh credit without progress, then one credit after a real stage gain and reload.

### 19 · P2 · Code · B4 · Estate preview and settlement use different item pools

`src/gameplay/session/session_succession.gd:1182-1185` accepts any living person and previews with an empty skip set. On commit, the session validates the heir, transfers planted herbs and excludes them at `src/gameplay/session/session_succession.gd:646-653` and `src/gameplay/session/session_succession.gd:679-690`. An ordinary planted herb can consume a preview priority or miscellaneous slot at `src/gameplay/session/session_succession.gd:1249-1254` and `src/gameplay/session/session_succession.gd:1303-1304`, then disappear from that pool.

Make a single pure estate plan accept the actual candidate and abode choice. Compute protected IDs before picking, present them separately and commit that plan. Cover an ordinary planted herb, full item allowances and both abode choices.

### 20 · P2 · Code · B4 · Player child registration has no gameplay entry point or lineage safeguards

The only new registration entry at `src/gameplay/relationships/families.gd:215` has direct test callers at `tests/unit/session/wave_b4_succession_legacy_test.gd:238-256` and no production caller. Its child check at `src/gameplay/relationships/families.gd:244-263` accepts any living non-beast other than the player for adoption, including a spouse or ancestor. It rewrites parentage at `src/gameplay/relationships/families.gd:280-297`. The child index then feeds succession at `src/gameplay/meta/karmic_rules.gd:398-400`.

Expose a guarded session action with a candidate read. Enforce eligible adoption or birth provenance, reject cycles and conflicting parents, and preserve consistent co-parent indexes. Verify real registration through death and reload, including rejected attempts with unchanged records.

### 21 · P2 · Gameplay · B5 · New loot bypasses the authored outcome budget

The shipped limit is three at `assets/data/events_budgets.json:13`. The validator enforces it at `src/gameplay/events/event_validator.gd:406-418`. The engine appends a further item after validation at `src/gameplay/events/event_engine.gd:1681-1689`, `src/gameplay/events/event_engine.gd:1766-1773` and `src/gameplay/events/event_engine.gd:2112-2114`. Six successes already list three effects before the additional grant at `assets/data/events_templates.json:7012`, `assets/data/events_templates.json:7121`, `assets/data/events_templates.json:7636`, `assets/data/events_templates.json:9298`, `assets/data/events_hooks.json:108893` and `assets/data/events_hooks.json:136776`.

Normalize the reward before budget validation, give it an explicit item cost and make any intended exception data-driven. Check the six finalized outcomes for actual item and effect counts. The duplicate check at `src/gameplay/events/event_resolver.gd:861-870` mitigates double application of one specification.

### 22 · P2 · Content · B5 · The recurring stele promises inheritance but rewards the current life

The revisit has a 12-season cooldown at `assets/data/events_hooks.json:132851-132880`. Its stay text invokes future lives and descendants at `assets/data/events_hooks.json:132901`. Each success adds a boon, a tree point and a counter at `assets/data/events_hooks.json:132904-132924`. `src/gameplay/events/event_resolver.gd:2499-2512` appends the same boon every time, and `src/gameplay/character/stat_sheet.gd:1040-1052` sums each copy. The fresh-karma collector at `src/gameplay/session/session_succession.gd:2145-2225` never consumes the counter. Repeat visits thus farm permanent stats and points in the current life.

Define a durable lineage benefit and credit it once per intended achievement, or explicitly describe and budget repeatable current-life gains. Test two revisits followed by succession and reconcile both characters’ totals.

### 23 · P2 · Content · B5 · The Faith Never Fades discounts the opponent’s wards

`assets/data/combat_effects.json:89085` promises cheaper personal wards. The `ward_bill: -20` modifier at `assets/data/combat_effects.json:89101` is read from the attacker at `native/fight_core/src/defence_path.hpp:224-225` and charged to the defender at `native/fight_core/src/defence_path.hpp:234-252`. The equipped character therefore helps the opponent sustain.

Use a defender-side drain modifier or a supported self-refund on ward payment. In mirrored fights, verify only the equipped defender pays less for identical prevention.

### 24 · P2 · Content · B5 · Bloodline Sovereign has no live purity input

`assets/data/combat_effects.json:54870-54883` scales stack effect and leech from `own.life.blood_purity`. The character compiler builds the life dictionary without that key at `src/gameplay/combat/fight/fighter_compiler.gd:1265-1284`. Missing reads return zero at `native/fight_core/src/effect_runner.hpp:1573-1579`. The separate cast proc can operate while the main scaling remains inert.

Bridge an authoritative Blood Purity value into the character build or redesign around a measured blood mechanic. Compare zero and nonzero purity in live compiled profiles and verify actual leech.

### 25 · P2 · Content · B5 · Hands Stained with Ink filters out its talisman effect

`assets/data/combat_effects.json:13761-13765` puts `talisman_fast` in the same art-filtered modifier as L4. The compiler extracts the filter at `native/fight_core/src/build_compiler.hpp:810-811`. The only fast-talisman check calls with null context at `native/fight_core/src/fight_engine.hpp:5943-5948`, which fails a kind filter at `native/fight_core/src/effect_runner.hpp:1189-1192`.

Separate the unrestricted talisman modifier from the art bonuses and describe the actual stack behavior. Compare held talisman stack duration with and without the capstone.

### 26 · P2 · Gameplay · B5 · New scaling lines stop at fixed thresholds

`assets/data/combat_effects.json:10128-10134` and `assets/data/combat_effects.json:19227-19233` stop weapon scaling at eight and ten. `assets/data/combat_effects.json:53257-53262` stops Dao Heart at 150 and `assets/data/combat_effects.json:91019-91025` caps active arts at ten. FightCore takes the minimum at `native/fight_core/src/effect_runner.hpp:1681`. These independent cutoffs conflict with the supplied limitless-scaling ruling wherever the input can still grow.

Use a diminishing-return curve with a positive marginal gain for uncapped inputs. Derive finite slot bounds from the actual loadout rules. Check the last two increments on both sides of each threshold and rebalance against the existing macro targets.

## P3 · Accuracy and wording

### 27 · P3 · Content · B5 · Two capstone descriptions misstate proc frequency

`assets/data/combat_effects.json:10066` describes double-potency combat pills. `native/fight_core/src/effect_runner.hpp:2790-2805` doubles the first burn’s stack and event passes only. Heaven’s Secret promises the next strike at `assets/data/combat_effects.json:68915`, while `assets/data/combat_effects.json:68938-68948` grants four seconds of sure crit, evaluated per hit at `native/fight_core/src/fight_engine.hpp:3799-3800`.

Describe the first burn and full crit window precisely, or implement a consumed next-hit charge. Test two burns and two hits within one window.

### 28 · P3 · Code · B2 · ItemCard counts matches as distinct arts

`src/gameplay/items/item_card.gd:1217-1234` adds every matching art for every modifier, including at least one for an unscoped line when no art is active. The result is exposed as matched art count at `src/gameplay/items/item_card.gd:1117-1120`. Two modifiers on one art can therefore report two arts.

Track a set of matching active-art indices separately from modifier counts. Cover no active arts and several matching modifiers on one art.

## Content and coverage notes

**Capstone census.** I parsed the packed K rows of `assets/data/dao.json:1` and compared the effects to HEAD. All 954 references resolve and zero have `not_run`. Exactly 19 went from inactive to wired. Their executable records match `site/data/wasm_lib.json:1`. I checked trigger, operation and modifier names against native vocabulary and found no new spatial or environmental conditions in those 19. Registration alone cannot prove that the correct side or context receives the effect. Heaven’s Rule and You Are the Law in This Fight also changed and were already active.

| Way effects reviewed | Build value and remaining checks |
|---|---|
| Carefree Immortal, Cultivated among Mortals, Lineage Blessing, Every Bond a Root | Sustained recovery, composure, low-health protection and getting hit support longer fights. Verify the advertised tradeoffs and actual recovery under pressure. |
| Living Arsenal, Everything Carried Is Self-Made, Heaven’s Craftsmanship | Weapon count, block and an opening shield offer distinct incentives. Crafted provenance is especially weak in Self-Made, which rewards weapon count. See 26. |
| Every Pill Is Perfect, Hands Stained with Ink, The Faith Never Fades | Recognizable pill, talisman and ward identities. See 23, 25 and 27 for execution and text corrections. |
| Bloodline Sovereign, Ask and Be Answered, The Student Surpasses You | Blood spending, Dao Heart and active-art investment are clear build hooks. See 24 and 26. |
| Heaven’s Gambler, Heaven’s Secret, Rewrite Fate | Trial selection, counted crits and defeat refusal offer distinct risk profiles. Verify the crit window in 27. |
| The Avatar Walks, Wanderer of Heaven and Earth, Wondrous Hand | Companion support, dodge and art theft have distinct combat identities. Opening decoy, escape and copying remain non-spatial. |

**Events.** I counted 22 pulse and 14 hook successes with build pieces. Across them, 14 grant named items, 10 set pieces, six techniques and six diagram manuals. Three are post-fight choices with stat or no checks. The selection stream is keyed separately at `src/gameplay/events/event_resolver.gd:2833-2836`. The 28 secondary starts split into 13 breakthrough and 15 year-start hooks. The candidate collector retains once-per-world, living cast and condition checks at `src/gameplay/events/event_engine.gd:1793-1817`. The 3× weighting includes qualifying lower-realm minima at `src/gameplay/events/event_engine.gd:400-405`, as the test expects. The traitor path checks desertion or negative standing at `src/gameplay/events/event_engine.gd:450-458` and `src/gameplay/events/event_engine.gd:1734-1735`.

**Other lanes.** I checked the pill-rank seam, ownership reconciliation, zero-season delivery, discovery guard, sect and tournament actions, yearly stipend, respec, dual-furnace purse simulation, diagram and SideTree reads, market and project views, work and ink forecasts, HerbFit and alert grouping, and succession branches including map, ties and patronage. Positive checks include treasury-backed stipends at `src/gameplay/session/game_session.gd:1631`, sequential purse simulation at `src/gameplay/crafting/alchemy.gd:307-324`, and benchmark seeds independent of the session RNG at `src/gameplay/session/game_query.gd:8991-8997`. The benchmark runs 24 samples per opponent by default, 48 total. I found no direct session RNG draw in the new query paths or evidence of a changed Tán Tu start, world topology, seasonal unit or introduced LLM dependency. The resource and forecast issues above warrant regression checks before claiming macro balance or ledger conservation across a campaign.

**Recheck order.** Exercise real choices and retreat exits first, then test consignment and succession across save/load. Compare native combat rows and effective modifiers against the DTOs. Finally replay matched builds and fixed economic scenarios against the existing balance targets before accepting Wave C integration.
