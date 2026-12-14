# Final pre-commit review — NEEDS FIXES

**Outstanding defects: 0 P0 / 3 P1 / 7 P2 / 3 P3**

Three release-blocking issues remain. Ordinary War Room edits can leave confirmation permanently disabled, Treasury Co-Pay is lost during lever dispatch, and breakthrough confirmation still calculates different probabilities from execution.

The automated gate results are encouraging, but these defects are visible in the live control flow.

## 1. Review scope and closure tally

I reviewed the live working tree against the requested `64b8fa496` baseline. The checkout's actual HEAD is `7ba54bce1d40338f25434adb1433016addc093c9`, so I used the explicitly requested baseline for comparison.

The [previous Codex review](/C:/Users/xphuo/IdeaProjects/my-game/production/qa/gameplay-polish-review-2026-12-14/POST-FIX-REVIEW-CODEX.md:13) contains 18 new findings and six partial original findings. Those six are already included in its 24 outstanding findings.

| Prior severity | Closed | Partial | Still Open | Total |
|---|---:|---:|---:|---:|
| P1 | 2 | 3 | 0 | 5 |
| P2 | 11 | 4 | 0 | 15 |
| P3 | 3 | 1 | 0 | 4 |
| **Total** | **16** | **8** | **0** | **24** |

Five additional defects were identified during this pass. Related issues within an existing finding are grouped to avoid double counting.

| Severity | Residual findings | Additional findings | Outstanding |
|---|---:|---:|---:|
| P0 | 0 | 0 | **0** |
| P1 | 3 | 0 | **3** |
| P2 | 4 | 3 | **7** |
| P3 | 1 | 2 | **3** |
| **Total** | **8** | **5** | **13** |

## 2. P1 closure audit and release blockers

### P1-04 — Breakthrough confirmation and execution parity — Partial

The new projection accounts for protector mitigation, failed-pill progression, age consumption and conditional survival. Two consequential discrepancies remain.

**Backlash is still rolled against the unmitigated character.**

- [advisor.gd:2117–2135](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/advisor.gd:2117) applies mitigated heart-demon gain before calculating backlash probability.
- [cultivation_rules.gd:655–673](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/cultivation/cultivation_rules.gd:655) adds the full failure penalty and rolls backlash immediately.
- [game_session.gd:8269–8280](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:8269) invokes protector mitigation afterward.
- [game_session.gd:8077–8088](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:8077) reverses backlash when its recomputed probability is zero or reverses death below the threshold. It retains the original roll outcome at intermediate positive probabilities.

For example, reducing backlash probability from 60% to 55% should save an attempt whose backlash roll is 57%. The current resolution retains that backlash.

**The projected retry omits the first attempt from the attempt log.**

[Advisor:2123–2126](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/advisor.gd:2123) increments `failed_pills`, but [CultivationRules:615–617](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/cultivation/cultivation_rules.gd:615) also appends the first attempt's chance to `attempt_log`. That log feeds [guard_success:533–539](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/cultivation/cultivation_rules.gd:533) and therefore the retry calculation at [advisor.gd:2368–2373](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/advisor.gd:2368).

**Impact.** Players can still commit scarce pills and lifespan against incorrect survival and retry odds.

**Fix.** Apply the shared projected failure state before the backlash draw, retaining deterministic RNG ordering. Include the actual first-attempt probability in the projected attempt log. Add a controlled intermediate-probability backlash test and a retry-parity test with existing attempt history.

### NEW-P1-01 — War Room confirmation and queued edits — Partial

The dedicated inline completion path now drains queued changes correctly at [map_screen.gd:6653–6671](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:6653). The ordinary window completion path still violates the contract.

1. [map_screen.gd:6426–6435](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:6426) sets `_fight_prep_edits_in_flight = true`.
2. Beast, colony and diagram edits use the dedicated inline worker. Other edits fall through to `_on_window_action` at [6483](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:6483).
3. [map_screen.gd:8291–8325](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:8291) processes ordinary preparation actions without clearing `_fight_prep_edits_in_flight`. It also checks deferred confirmation before draining the queue.
4. [map_screen.gd:6377–6383](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:6377) consequently continues reporting pending edits.
5. [fight_screen.gd:2045–2053](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:2045) and [3964](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:3964) block both button and keyboard confirmation.

**Impact.** Changing a Combat Belt pill, preparation talisman, Phù Bảo latch or Dao preparation can leave Begin Fight disabled after the worker and odds refresh finish. The player may need to cancel or perform another kind of edit to recover.

**Fix.** Route every `_FIGHT_PREP_ACTIONS` completion through one queue-draining handler. Clear the in-flight flag on success, refusal and cancellation, then dispatch deferred confirmation. Preserve the encounter's pure-arena flag during every refresh.

### NEW-P1-02 — Treasury Co-Pay execution — Partial

The standalone sample payment is correctly refused at [game_session.gd:11684–11695](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:11684), and real diplomacy calls are connected at [11522–11544](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:11522).

**Lever dispatch discards the co-pay option.**

| Lever | UI submission | Router binding |
|---|---|---|
| Vassal Soothe | [sect_window.gd:3900–3901](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/sect_window.gd:3900) | [map_window_router.gd:79, 386–387](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_window_router.gd:386) binds two strings |
| Dial ±1 | [sect_window.gd:3965–3966](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/sect_window.gd:3965) | [map_window_router.gd:97, 390–391](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_window_router.gd:390) binds a string and integer |
| Petition | [sect_window.gd:4121–4122](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/sect_window.gd:4121) | [map_window_router.gd:25, 378–379](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_window_router.gd:378) binds one string |

The session methods expect an optional boolean at [game_session.gd:12104, 12126, 12146](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:12104). The UI sends an additional dictionary that never reaches them.

**Affordability also remains based on full personal payment.**

[game_query.gd:10914–10934](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:10914) and [10965–10969](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:10965) require the full personal amount. Diplomacy has corresponding checks at [sect_politics.gd:4006–4009](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd:4006), [4053–4056](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd:4053) and [4109–4112](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd:4109). The checkbox at [sect_window.gd:3442](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/sect_window.gd:3442) only changes a local boolean.

**Impact.** An eligible sovereign can authorize a split and pay the full amount personally. Players possessing only their intended share can be prevented from initiating the action.

**Fix.** Bind the boolean explicitly in all three router branches. Generate action-specific co-pay quotes and refresh affordability when toggled. Consolidate the session reimbursement wrapper and the existing [SectPolitics split-payment helper](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd:5417) into one authoritative payment path.

The existing [inline co-pay regression test](/C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/living_world_traits_and_wars_test.gd:763) calls `SectPolitics.send_pact_envoy` directly, bypassing the failing router.

### Remaining P1 findings

| ID | Status | Direct evidence |
|---|---|---|
| NEW-P1-03 — Reversed sibling favour | **Closed** | [ties.gd:1302–1325, 1348–1351](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/relationships/ties.gd:1302) uses the player's ID as debtor and enforces cooldown. [game_query.gd:13040–13076](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:13040) agrees with [interaction_service.gd:344–348](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/interaction/interaction_service.gd:344). |
| NEW-P1-04 — Unreachable Masterwork Art card | **Closed** | [query_refining.gd:239–250, 283–298](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_refining.gd:239) exposes the required fields. [map_window_router.gd:260–264](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_window_router.gd:260) and [refining_window.gd:3037–3040](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/refining_window.gd:3037) establish the live path for eligible bound artifacts. |

## 3. P2 closure audit

| ID | Status | Direct evidence |
|---|---|---|
| P2-04 — Formation guard explanations | **Partial** | [game_query.gd:7211–7238, 7248–7270](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:7211) supplies innate and Foreseen gates. [character_window.gd:4893–4896](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/character_window.gd:4893) changes the Ambush node without changing its gate. |
| P2-05 — Seclusion wake explanations | **Closed** | [session_multi_runner.gd:915, 974–981, 994–1001](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_multi_runner.gd:974) and [map_screen.gd:15190–15238](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:15190) agree on deadline, venue, amount due and shortfall. |
| P2-07 — Dual-furnace commitment | **Closed** | [game_query.gd:12485–12486, 12508–12509](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:12485) preserves percentage points, matching [alchemy.gd:396–397](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/crafting/alchemy.gd:396). |
| P2-09 — Auction and tournament arrival | **Closed** | [query_market.gd:2074–2091](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_market.gd:2074) and [2258–2274](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_market.gd:2258) use `Travel.split` with accumulated seasonal time, matching [game_session.gd:2530–2533](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:2530). |
| NEW-P2-01 — Independent ward reconstruction | **Partial** | [fight_engine.hpp:2023–2026, 4870–4872](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:2023) emits stable IDs and partial recharge. [fight_hud_telegraphs.gd:1303–1316](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_hud_telegraphs.gd:1303) drains in reverse native order. |
| NEW-P2-02 — Opening haste timing | **Closed** | [combat_effects.json:48495–48500](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/combat_effects.json:48495) and [68760–68765](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/combat_effects.json:68760) use unconditional modifiers consumed by [fight_engine.hpp:5924–5927](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:5924). |
| NEW-P2-03 — Contradictory capstone sacrifices | **Closed** | All 19 activated capstones' packed `closes` fields in [dao.json:1](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/dao.json:1) match their combat-effect rules. Corresponding EN/VI records exist, including [English Rewrite Fate](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/l10n/en/combat_effects.json:2122) and [Vietnamese Rewrite Fate](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/l10n/vi/combat_effects.json:2122). |
| NEW-P2-04 — Re-attunement materials and odds | **Closed** | [refining_window.gd:3194–3213, 3314–3318](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/refining_window.gd:3194) shares selected materials. [game_query.gd:9111–9131](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:9111) preserves percentage units. [map_screen.gd:7947](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:7947) includes preflight. |
| NEW-P2-05 — Refining build-delta operation | **Partial** | [game_query.gd:10268–10305](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:10268) adds detached named-forge and upgrade projections. Mode A still falls through to the generic equipment calculation. |
| NEW-P2-06 — SectWorks priority pins | **Closed** | [sect_works.gd:851–880](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_works.gd:851) prioritizes eligible pinned construction and savings. [914–921](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_works.gd:914) consumes the resulting order. |
| NEW-P2-07 — Beast contribution eligibility | **Closed** | [game_query.gd:13273–13361, 13386–13404](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:13273) filters eligibility before ranking, matching [fighter_compiler.gd:2502–2526, 2538–2569](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd:2502). [beasts_window.gd:1551](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/beasts_window.gd:1551) displays exclusions. |
| NEW-P2-08 — Prepaid beast upkeep | **Closed** | [session_multi_runner.gd:764–770, 824–838](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_multi_runner.gd:764) subtracts hatch exemption and prepaid seasons before the wake check, matching [beast_keeper.gd:1561–1574](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/character/beast_keeper.gd:1561). |
| NEW-P2-09 — Vendetta ambush encounter | **Partial** | [game_session.gd:2690–2750](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:2690) constructs real combat and evasion choices. [ties.gd:1451–1457](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/relationships/ties.gd:1451) consumes cooldown too early and automatically detects every defensive-preset trigger. |
| NEW-P2-10 — Corroboration season cap | **Closed** | [game_session.gd:2918–2919](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:2918) explicitly enables enforcement. [discovery.gd:549–564](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/discovery.gd:549) rejects before payment. [game_query.gd:11836–11848](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:11836) exposes the refusal. |
| NEW-P2-11 — Sample Spar Combat Belt | **Closed** | [game_query.gd:12206–12226, 12343–12376](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:12206) copies effective preparation and matches triggered pill records. [fighter_compiler.gd:727–769](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd:727) consumes the expected dictionaries. |

### Required corrections for the four partial P2 findings

#### P2-04 — Ambush guard descriptions inherit Foreseen conditions

The gate map is built exclusively from the Foreseen diagram. Switching to Ambush updates `a_view["node"]` but leaves `diagram_guard` and `node_gate` unchanged. [FormationBoard:430–446](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/formations/formation_board.gd:430) then displays the inherited condition.

**Fix.** Build independent gate maps for both presets and select the corresponding gate whenever the active placement changes.

#### NEW-P2-01 — Shield absorption order remains incorrect

[defence_path.hpp:347–388](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/defence_path.hpp:347) consumes shields in forward insertion order. Standing shields are initialized first at [fight_engine.hpp:5835–5854](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:5835), followed by cast shields at [4866–4868](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:4866).

The shared UI tracker consumes the newest layer first.

The new [ward regression fixture:219–240](/C:/Users/xphuo/IdeaProjects/my-game/tests/unit/combat/combat_feel_and_autopsy_test.gd:219) actually encodes the conflicting interpretation.

| State | Native resolution | HUD reconstruction |
|---|---:|---:|
| Standing shield | 70 | 70 |
| Cast shield | 80 | 80 |
| After a fully absorbable 50-point hit | 20 + 80 | 70 + 30 |
| After cast shield expires | **20** | **70** |

**Impact.** The HUD can overstate remaining protection by 50 points in this example. Break markers can also move to the wrong timestamp.

**Fix.** Emit per-bar remaining amounts on absorption and shield wear. Consume those updates by ID in the shared tracker. At minimum, correct the default drain order and replace the synthetic expectation with a native-produced overlapping-shield fixture.

#### NEW-P2-05 — Mode-A and grade-elevation ribbons remain misleading

[refining_window.gd:2183–2194](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/refining_window.gd:2183) requests a delta for every upgrade mode, including `temper_a`.

[game_query.gd:10282](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:10282) recognizes only tier raise, `temper_b` and elevation. An affix reroll therefore reaches the successful equipment-swap result at [10412–10434](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:10412).

Grade elevation also omits the added affix and Masterwork Art changes performed by [refinery.gd:2863–2899](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/crafting/refinery.gd:2863).

**Fix.** Suppress exact deltas for random rerolls. Label deterministic base-stat projections explicitly or calculate an outcome range. Include deterministic Masterwork Art changes where the proposed result is known.

#### NEW-P2-09 — Ordinary vendetta encounters remain suppressed

The two-choice encounter itself is valid. [event_resolver.gd:776–802](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/events/event_resolver.gd:776) supports both check formats and the named opponent.

Three remaining conditions undermine that integration.

- [game_session.gd:7345–7346](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:7345) initializes a nonempty Ambush preset for new characters.
- [game_session.gd:2599–2604](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:2599) interprets any nonempty Ambush preset as defensive. [ties.gd:1457](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/relationships/ties.gd:1457) guarantees early detection whenever that value is present. Ordinary travel with the starter preset therefore never reaches the two-choice encounter.
- [ties.gd:1451](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/relationships/ties.gd:1451) commits cooldown before [game_session.gd:2690](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:2690) checks whether an encounter can be scheduled.

The companion tooltip at [relationships_window.gd:1286–1287](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/relationships_window.gd:1286) still promises ordinary road protection, while [game_session.gd:2544–2545](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:2544) rolls the existing stretch probability without the companion multiplier.

**Fix.** Separate preset availability from detection, commit cooldown only after successful activation or a genuine foiled encounter, and apply the companion modifier to both travel risk previews and execution.

## 4. P3 closure audit

| ID | Status | Direct evidence |
|---|---|---|
| P3-04 — Shortage ceiling | **Closed** | [query_economy.gd:1412–1430](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_economy.gd:1412) and [economy_window.gd:2052–2063](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/economy_window.gd:2052) expose and label the effective shortage ceiling used at [world_economy.gd:1199](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/world_economy.gd:1199). |
| NEW-P3-01 — Outbid proxies | **Closed** | [query_market.gd:1443](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_market.gd:1443) supplies leader-aware status. [auction_house.gd:1379, 1501–1507](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/auction_house.gd:1501) uses it. |
| NEW-P3-02 — Hegemony movement | **Partial** | [sect_politics.gd:825, 885–890](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd:885) now records history but substitutes current rank when no previous rank exists. [game_query.gd:12816–12818](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:12816) then treats that first comparison as available. |
| NEW-P3-03 — Rejected diagram changes | **Closed** | [game_session.gd:7453–7482](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:7453) validates knowledge and placement before persisting either layout. |

**NEW-P3-02 fix.** Preserve zero or missing history on the first snapshot. Populate `prev_hegemony_rank` only after a genuine previous observation. The availability-aware rendering at [rankings_window.gd:1568–1572](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/rankings_window.gd:1568) already supports this.

## 5. Additional regression findings

### R5-P2-01 — Pure-arena Dao preparation remains active behind hidden controls

The [English arena rules](/C:/Users/xphuo/IdeaProjects/my-game/assets/l10n/ui/en.po:21029) and [Vietnamese arena rules](/C:/Users/xphuo/IdeaProjects/my-game/assets/l10n/ui/vi.po:21029) explicitly exclude Dao preparation.

However:

- [game_session.gd:5430–5432](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:5430) inserts effective `prep_choices`.
- Both [preview:12345–12355](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:12345) and [execution:12436–12441](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:12436) retain those choices.
- [fighter_compiler.gd:1344–1352](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd:1344) applies them even when consumables are excluded, with a fallback to persistent character presets.
- [build_file_compiler.gd:742–776](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/build_file_compiler.gd:742) converts applicable choices into live modifiers.

**Impact.** A hidden preparation choice can affect tournaments and head trials despite the displayed rules.

**Fix.** Introduce an explicit pure-arena preparation policy in the compiler that also suppresses the persistent-preset fallback. Share that policy between preview and execution.

### R5-P2-02 — Shadow Showcase understates heat-adjusted scandal risk

[market.gd:2739–2757](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market.gd:2739) adds the configured heat surcharge. [economy.json:770–772](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/economy.json:770) specifies five percentage points per stack, with a 30-point maximum surcharge.

Shadow Showcase lots still use the base risk at [market.gd:3056, 3097](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market.gd:3056). [query_market.gd:923](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_market.gd:923) passes that value to [market_window.gd:2966–2976](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/market_window.gd:2966). Actual purchases use the heat-adjusted roll at [market.gd:2791, 3152](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market.gd:3152).

A hub with 15% base risk and three heat stacks can display 15% while charging a 30% scandal probability.

There is also a state-contract inconsistency. [game_session.gd:671–674, 1684–1688](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:671) uses `thien_xu_heat_year`, while [market.gd:2718–2733](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market.gd:2718) uses `thien_xu_heat_last_decay_year`.

**Fix.** Share a pure heat-adjusted calculation for all Shadow Desk quotes and actual rolls. Consolidate yearly decay under one persisted timestamp and one mutation path.

### R5-P2-03 — Localized corroboration reports uncertain evidence as definitive

[discovery.gd:608–636](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/discovery.gd:608) correctly distinguishes uncertain witness reports from confirmed truth.

The uncertain branch returns the same definitive localization keys at [657](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/discovery.gd:657) and [690](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/discovery.gd:690).

[map_screen.gd:238–253, 3935–3939](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:3935) prefers those localized strings over the accurate fallback message.

Both [en.po:19314–19318](/C:/Users/xphuo/IdeaProjects/my-game/assets/l10n/ui/en.po:19314) and [vi.po:19314–19318](/C:/Users/xphuo/IdeaProjects/my-game/assets/l10n/ui/vi.po:19314) describe confirmation or definitive rejection.

**Impact.** A single unreliable witness can appear to have conclusively debunked a valid clue, even though a second witness remains available.

**Fix.** Provide separate tentative-positive and tentative-negative localized messages containing confidence and the remaining corroboration requirement.

### R5-P3-01 — Pure-arena formation buttons advertise excluded fuel costs

[game_query.gd:6726, 6807–6810](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:6807) returns an **array** of formation presets containing normal fuel and laying values.

[map_screen.gd:5576–5580](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:5576) attempts to normalize `formation_presets` only when it is a dictionary. The branch does not execute for the live query result.

[FightScreen:2980–2997](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:2980) displays the positive fuel values even though [game_session.gd:12444–12451](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:12444) forces carried diagrams.

**Fix.** Normalize each detached preset entry to zero fuel, affordable and `lay = false` for pure arenas.

### R5-P3-02 — Unbound Masterwork Art eligibility differs between UI and execution

[ItemFactory:452–457](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/items/item_factory.gd:452) assigns Masterwork Arts to Grade 3+ combat artifacts. [Refinery:1731–1734](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/crafting/refinery.gd:1731) supports producing them unbound.

The query and card require binding at [query_refining.gd:248–250](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_refining.gd:248) and [refining_window.gd:3181–3182](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/refining_window.gd:3181). [Refinery.check_reattune_art:2952–2989](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/crafting/refinery.gd:2952) accepts qualifying unbound items.

**Impact.** The command and UI disagree about which artifacts support the operation.

**Fix.** Establish one eligibility predicate. If binding is intended, enforce it in the refinery. Otherwise, expose eligible unbound artifacts in the window.

## 6. Other R1–R5 boundary checks

| Contract | Assessment |
|---|---|
| Stance Dial bounds | Normal `0..4` bounds and the current Compact Keeper expansion cap are respected at [sect_politics.gd:4923–4935](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd:4923) and [sect_window.gd:3934–3937](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/sect_window.gd:3934). |
| Set Rumor lookup | [discovery.gd:696–730, 845–854](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/discovery.gd:696) resolves named identifiers and actual auction items. [game_session.gd:2962–2979](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:2962) enforces the seasonal budget. |
| Hắc Thị outbound guards | [market.gd:1335–1382, 1402–1417, 2884–2899](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market.gd:1402) rejects protected, equipped, bound, reserved, consigned, quest and slotted items before fencing. Heat quotation remains covered by R5-P2-02. |
| Ruin scavenging | [game_session.gd:3600–3605](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:3600) enforces location. [cave_abode.gd:1051–1058, 1070–1102](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/cave_abode.gd:1051) materializes loot and persists one-time scavenging. |
| Alarm Array | [cave_abode.gd:1142–1183](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/cave_abode.gd:1142) checks standing formations, nested layer-one entries and dormancy. The risk query at [game_query.gd:12935](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:12935) should pass the same explicit player context used by [ties.gd:1433](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/relationships/ties.gd:1433). Included in the vendetta finding. |
| NPC trait permanence | [npc_traits.gd:1797–1801, 1823–1829, 1999–2018](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/character/npc_traits.gd:1797) preserves authored expiry on repeat grants and protects permanent entries during ordinary capacity eviction. Opposed-trait replacement remains a separate rule. |
| EN/VI placeholder parity | Independently parsed all **7,028** context-qualified keys in both [en.po](/C:/Users/xphuo/IdeaProjects/my-game/assets/l10n/ui/en.po:1) and [vi.po](/C:/Users/xphuo/IdeaProjects/my-game/assets/l10n/ui/vi.po:1), including plural forms. **Zero key differences and zero placeholder differences** found. Semantic certainty wording remains covered by R5-P2-03. |

## 7. Post-remediation evidence

The permitted [60-year world simulation report](/C:/Users/xphuo/IdeaProjects/my-game/production/qa/gameplay-polish-review-2026-12-14/world-sim-60y-post-fix.md:13) records:

| Metric | Seed 11 | Seed 23 |
|---|---:|---:|
| Peak absolute ledger gap | 3.42 × 10⁻⁷ | 3.36 × 10⁻⁷ |
| Nguyên Anh | 51 | 51 |
| Hóa Thần | 4 | 5 |
| Active gained-trait kinds | 16/16 | 16/16 |
| Great-seat auction sell-through | 63.7% | 72.8% |

Both simulations satisfy the accepted macro census range and ledger tolerance.

The [UI crawl evidence](/C:/Users/xphuo/IdeaProjects/my-game/production/qa/gameplay-polish-review-2026-12-14/ui-crawl-post-fix.json:751) confirms 714 screens with zero recorded layout, runtime and text findings and zero orphan delta.

I accepted the remaining automated gate results as supplied. I did not rerun Godot, GdUnit, native builds, WASM verification, simulations or UI crawls.

The War Room completion path and the ward test fixture demonstrate why passing these gates does not establish full gameplay contract parity.

## 8. Final sign-off

**NEEDS FIXES — 0 P0 / 3 P1 / 7 P2 / 3 P3.**

**Closure: 16/24 Closed · 8/24 Partial · 0/24 Still Open.**

The three mandatory corrections before pre-commit approval are:

1. Unify War Room preparation completion and queue draining.
2. Preserve Treasury Co-Pay through lever routing and affordability checks.
3. Align breakthrough backlash resolution and retry history with the confirmation projection.

I recommend correcting the ward absorption, vendetta scheduling and pure-arena preparation discrepancies in the same remediation pass.

All standing design exclusions were respected. No repository files were created, edited or deleted. No mutating Git commands were executed. No other reviewers' reports, council documents or scratch summaries were consulted.