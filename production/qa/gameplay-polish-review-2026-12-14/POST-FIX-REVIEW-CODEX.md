# Post-Fix Review — Gameplay & Game Feel Polish Campaign

**Review date:** 2026-12-14  
**Base:** `64b8fa496928260f3cc9c04f3f21a0d43923d4b6`  
**Target:** Live uncommitted working tree, Waves 1–4  
**Method:** Independent, read-only source and data review

## 1. Verdict — NEEDS FIXES

The campaign resolves most of the original findings. Several newly introduced features still fail at the boundary between gameplay execution, queries and their player-facing controls.

The most serious problems are lost War Room preparation changes, a treasury payment without a corresponding diplomatic action, reversed social debt, inaccessible Masterwork Art re-attunement, and unreliable breakthrough confirmation.

### Severity tally

| Severity | Outstanding prior findings | New findings | Total |
|---|---:|---:|---:|
| P0 — Critical | 0 | 0 | **0** |
| P1 — High | 1 | 4 | **5** |
| P2 — Medium | 4 | 11 | **15** |
| P3 — Low | 1 | 3 | **4** |
| **Total** | **6** | **18** | **24** |

### Prior finding closure

| Status | Count |
|---|---:|
| Closed | **13/19** |
| Partial | **6/19** |
| Still Open | **0/19** |

Partial findings retain their original severity. Related defects are grouped to avoid double counting.

**Recommendation:** Resolve all five P1 findings before shipping this campaign. Prioritize the P2 findings that affect build decisions, committed resources and deterministic combat outcomes immediately afterward.

---

## 2. Verification of all 19 prior Codex findings

### P1 findings

| ID | Status | Verified evidence |
|---|---|---|
| P1-01 — First Steps suppressed from campaign start | **Closed** | [game_query.gd:101–129](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:101) derives elapsed seasons from the authored world start. [map_screen.gd:13992–14000](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:13992) uses elapsed seasons for the twelve-season threshold. |
| P1-02 — Death refusal and last-act windows presented as defeat | **Closed** | [fight_playback.gd:459–473](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_playback.gd:459) distinguishes refusal, last-act windows and actual defeat. [fight_screen.gd:5598–5617](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:5598) supplies distinct choreography and callouts. |
| P1-03 — Discovery corroboration loses relationship information | **Closed** | [game_query.gd:11607–11621](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:11607) derives real attitude, accuracy, eligibility and price. [game_query.gd:11773–11777](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:11773) exposes contact-specific quotes to [places_panel.gd:1097–1106](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/places_panel.gd:1097). |
| P1-04 — Breakthrough confirmation disagrees with execution | **Partial** | Talisman selection and Great Project context improve. [advisor.gd:2189–2215](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/advisor.gd:2189) applies protector mitigation before calculating backlash. [game_session.gd:8078–8089](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:8078) applies it after resolution. Retry calculations also use different character states. |
| P1-05 — Autopsy attributes opponent fatigue to player | **Closed** | [fight_playback.gd:556–562](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_playback.gd:556) explicitly restricts incoming fatigue to side A. [game_query.gd:5561–5563](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:5561) attributes fatigue to its own side. |
| P1-06 — Burning Life capability lacks activation path | **Closed** | [character_window.gd:3152–3200](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/character_window.gd:3152) exposes the choice. [character_window.gd:3240–3245](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/character_window.gd:3240), [map_window_router.gd:645](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_window_router.gd:645) and [tribulation_screen.gd:1497–1505](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/tribulation_screen.gd:1497) preserve and submit it. Remaining probability issues belong to P1-04. |

### P2 findings

| ID | Status | Verified evidence |
|---|---|---|
| P2-01 — Failed escapes use successful escape choreography | **Closed** | [fight_screen.gd:5578–5597](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:5578) separates failed escape effects from successful disappearance. |
| P2-02 — Auto-Pace inherits disabled hit-stop | **Closed** | [fight_screen.gd:3389–3396](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:3389) synchronizes effective playback and VFX speed. [fight_screen.gd:3618–3624](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:3618) initializes the automatic speed explicitly. |
| P2-03 — Missed-Cast Jump attributes mixed causes to first reason | **Closed** | [fight_engine.hpp:6055–6067](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:6055) retains per-reason counts. [fight_playback.gd:704–721](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_playback.gd:704) calculates the dominant cause and preserves the first timestamp. [fight_playback.gd:778](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_playback.gd:778) handles cumulative sampled counts. |
| P2-04 — “Always” misrepresents automatic firing | **Partial** | [formation_board.gd:59–61](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/formations/formation_board.gd:59) now uses Automatic, with both [English](/C:/Users/xphuo/IdeaProjects/my-game/assets/l10n/ui/en.po:20143) and [Vietnamese](/C:/Users/xphuo/IdeaProjects/my-game/assets/l10n/ui/vi.po:20143) translations. However, [formation_board.gd:430–433](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/formations/formation_board.gd:430) expects innate and diagram conditions absent from [game_query.gd:7220–7240](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:7220). |
| P2-05 — Seclusion pauses lose their explanation | **Partial** | [session_multi_runner.gd:905–910](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_multi_runner.gd:905) and [961–984](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_multi_runner.gd:961) return detailed wake information. [map_screen.gd:15003–15032](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:15003) reads incompatible fields for deadlines, locations and upkeep. |
| P2-06 — Final seclusion digest repeats previous history | **Closed** | [session_multi_runner.gd:2354–2382](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_multi_runner.gd:2354) tracks emitted event identities. [map_screen.gd:15538–15566](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:15538) additionally deduplicates merged display lines. |
| P2-07 — Dual-furnace confirmation understates commitment | **Partial** | [game_query.gd:12413–12431](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:12413) and [12454–12465](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:12454) correctly calculate joint ingredient availability, fuel and Great Project fees. Both success percentages are multiplied by 100 a second time at [12291](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:12291) and [12314](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:12314). |
| P2-08 — Main-tree application silently skips rejected allocation | **Closed** | [game_session.gd:9150–9178](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:9150) validates the complete plan on a cloned character. [dao_do_screen.gd:2295–2317](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/dao_do/dao_do_screen.gd:2295) preserves the failed plan for correction. |
| P2-09 — Auction and tournament travel ignores blockers | **Partial** | [query_market.gd:2095–2106](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_market.gd:2095) and [2275–2288](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_market.gd:2275) add admission checks. However, [2088](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_market.gd:2088) and [2263–2273](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_market.gd:2263) permit zero-season nonlocal arrival, contradicting [travel.gd:186–188](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/travel.gd:186). |

### P3 findings

| ID | Status | Verified evidence |
|---|---|---|
| P3-01 — First-life preferences lack succession metadata | **Closed** | [game_query.gd:7999–8013](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:7999) reconciles generation, Codex lives and heir status. [map_screen.gd:9717–9718](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:9717) and [9749–9751](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:9749) propagate the metadata. |
| P3-02 — Character sheet misstates toxicity penalties | **Closed** | [game_query.gd:2520–2526](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:2520) distinguishes immunity, ordinary potency and cleansing floor consistently with [pill_effects.gd:66–72](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/items/pill_effects.gd:66). |
| P3-03 — Market links revert to awaiting first season | **Closed** | [query_economy.gd:1584–1592](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_economy.gd:1584) derives persistent initialization from elapsed time and market history. [economy_window.gd:1956](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/economy_window.gd:1956) consumes that state. |
| P3-04 — Price displays omit supply conditions | **Partial** | [query_economy.gd:1409–1422](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_economy.gd:1409) adds substantial supply information. [economy_window.gd:2051–2058](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/economy_window.gd:2051) still presents the ordinary price ceiling during shortages, although [world_economy.gd:1199](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/world_economy.gd:1199) switches to a higher ceiling. |

### Required corrections for the six partial findings

#### P1-04 — Breakthrough risk and retry state still diverge · M

Three discrepancies remain.

- **Protector timing.** The Advisor calculates backlash using a mitigated character. Actual execution rolls backlash inside [cultivation_rules.gd:655–669](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/cultivation/cultivation_rules.gd:655), then applies mitigation and potentially reverses death at [game_session.gd:7895–7914](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:7895).
- **Retry probability.** [advisor.gd:2232–2241](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/advisor.gd:2232) calculates the retry base from the original character. [game_session.gd:8095–8111](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:8095) calculates it after failure, state changes and lifespan consumption.
- **Lethal failures.** The combined preview at [advisor.gd:2242](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/advisor.gd:2242) credits every failed first attempt with a retry opportunity. Execution requires survival.

**Impact:** A player can commit a rare pill and years of lifespan against materially inaccurate odds.

**Fix:** Extract one pure failure-state projection shared by quote and resolution. Derive conditional survival, retry eligibility and retry probability from that state. Add a regression covering a protected character near the death threshold.

#### P2-04 — Formation guard explanations lack live inputs · S

**Impact:** The player sees Automatic but cannot reliably distinguish innate restrictions from diagram conditions.

**Fix:** Populate the live art pool with the guard layers consumed by the board. Exercise the real [character_window.gd:4830–4849](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/character_window.gd:4830) data path.

#### P2-05 — Wake explanation field mismatch · XS

| Runner emits | UI expects | Result |
|---|---|---|
| `seasons_until_deadline` | `seasons_left` | Incorrect zero-season deadline |
| `place_id` | `venue` or `place_name` | Missing auction venue name |
| `due_lt`, `have_lt` | `projected_lt`, `shortfall_lt` | Incorrect upkeep and shortfall |

**Fix:** Normalize the wake detail once. Resolve the venue name and calculate `max(0, due_lt - have_lt)` from the actual payload.

#### P2-07 — Dual-furnace odds are inflated by 100× · XS

[alchemy.gd:76–85](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/crafting/alchemy.gd:76) already represents probability in percentage points. [alchemy.gd:396–400](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/crafting/alchemy.gd:396) rolls against `randf() * 100`.

[abode_screen.gd:2872–2884](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/abode_screen.gd:2872) and [2983–2991](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/abode_screen.gd:2983) display the doubly converted value directly.

**Impact:** A 78% success chance can display as 7,800%.

**Fix:** Remove both extra multiplications and assert display/execution parity using a nontrivial probability.

#### P2-09 — Short journeys can falsely satisfy an expiring event window · S

[game_session.gd:2511–2519](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:2511) advances at least one season on travel. The new feasibility indicators at [economy_window.gd:3191](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/economy_window.gd:3191) and [3389](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/economy_window.gd:3389) can nevertheless report a valid window for a fractional journey.

**Fix:** Use `Travel.split()` for all nonlocal arrival calculations. Test a fractional trip to an auction closing this season and a tournament with one remaining season.

#### P3-04 — Shortage ceiling remains misleading · XS

The configured herb ceiling moves from 2.0× to 3.0×, and the special-resource ceiling moves from 2.5× to 4.0× under shortage conditions. See [economy.json:137–154](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/economy.json:137).

**Fix:** Expose the effective ceiling using the simulation's cover threshold and label the shortage band explicitly.

---

## 3. New in-scope findings

### P0 — Critical

**None established.** I found no demonstrated campaign-introduced save corruption, systemic currency creation or unavoidable crash in the inspected paths.

### P1 — High

#### NEW-P1-01 — Confirming War Room preparation can discard queued changes · S

**Evidence**

- [map_screen.gd:6357–6360](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:6357) queues changes when an inline worker is busy.
- [fight_screen.gd:1981–1993](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:1981) gates Begin Fight on preparation busy flags.
- [map_screen.gd:6985–7008](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:6985) clears the toggle queue on confirmation.
- [map_screen.gd:6576–6591](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:6576) dispatches deferred confirmation before draining queued changes.

**Impact:** A player rapidly changes two preparations and immediately starts combat. The first worker finishes, while subsequent accepted inputs can disappear. The resulting deterministic fight uses a different preparation from the player's intended configuration.

The 250 ms debounce also leaves a short interval in which the refreshed board can still contain previous odds. See [map_screen.gd:6615–6620](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:6615).

**Fix:** Process confirmation after all accepted preparation mutations. Alternatively, disable confirmation while the edit queue is nonempty. Preserve explicit cancellation semantics and mark odds stale as soon as a mutation is accepted.

#### NEW-P1-02 — Treasury co-pay spends actual funds without executing diplomacy · M

**Evidence**

- [game_query.gd:12635](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:12635) supplies a default sample cost of 400 LT.
- [sect_window.gd:3416](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/sect_window.gd:3416) submits `["diplomacy", total_lt, ""]`.
- [game_session.gd:11321–11350](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:11321) resolves the empty destination to a market pool and records a payment event.
- [sect_politics.gd:5184–5201](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd:5184) transfers player and sect funds, starts the cooldown and returns success.

No corresponding diplomatic target or diplomatic operation is executed by this path.

**Impact:** A sovereign can spend personal and treasury stones on a sample quote, receive no diplomatic benefit and consume the co-pay cooldown. The ledger can remain perfectly conserved while the player loses meaningful resources.

**Fix:** Bind co-payment to a concrete, validated sovereign action. Require the actual expense, recipient and resulting effect. Validate both transfers before applying the action and cooldown. Disable standalone sample payment until that integration exists.

#### NEW-P1-03 — Sworn-sibling aid reverses the favour obligation · S

**Evidence**

- [ties.gd:12](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/relationships/ties.gd:12) defines the favour field as the caller who owes the favour.
- [ties.gd:1213–1219](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/relationships/ties.gd:1213) transfers aid from the sibling to the player, then stores the sibling's ID as the debtor.
- [interaction_service.gd:344–348](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/interaction/interaction_service.gd:344) treats the player's ID as a payable obligation.
- [interaction_service.gd:387–390](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/interaction/interaction_service.gd:387) treats the sibling's ID as a callable favour.
- [game_query.gd:12838](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:12838) repeats the incorrect direction for the new aid path.

**Impact:** Receiving help can give the player another collectible benefit instead of creating the repayment obligation described by the resulting message.

**Fix:** Store `player.id` after successful assistance. Update the repeat-request guard and query to use the same direction. Test help, repayment and subsequent call-in eligibility as one sequence.

#### NEW-P1-04 — Mode-A Masterwork Art re-attunement is unreachable through the live window · S

**Evidence**

- [query_refining.gd:258–298](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_refining.gd:258) constructs artifact records without `arts`, `masterwork_art`, `has_masterwork_art` or `can_reattune_art`.
- [map_window_router.gd:260–264](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_window_router.gd:260) returns this view directly.
- [refining_window.gd:3024–3026](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/refining_window.gd:3024) checks visibility before constructing the card.
- [refining_window.gd:3145–3177](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/refining_window.gd:3145) requires one of the missing fields.

The new UI test supplies `arts` manually at [ui_craft_abode_and_refining_test.gd:121](/C:/Users/xphuo/IdeaProjects/my-game/tests/unit/ui/ui_craft_abode_and_refining_test.gd:121), masking the production integration failure.

**Impact:** An eligible bound Grade 3–4 artifact cannot expose the new action through the ordinary refining interface.

**Fix:** Include detached art information and eligibility in the live artifact query, or request the eligibility quote before deciding card visibility. Add an integration test that constructs the window from the actual `GameQuery.refining_view()` result.

---

### P2 — Medium

#### NEW-P2-01 — Ward reconstruction loses independent shield layers · M

**Evidence:** [fight_engine.hpp:4864–4869](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:4864) creates an independent shield bar with a unique ID, then emits a generic `ward_raise` without that ID. [fight_screen.gd:4908–4925](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_screen.gd:4908) selects the most recent generic shield and can replace its remaining amount. [fight_hud_telegraphs.gd:1233–1243](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/fight/fight_hud_telegraphs.gd:1233) instead adds the new amount.

Standing shield recharge at [fight_engine.hpp:2018–2024](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:2018) only emits the transition from depleted to positive.

**Impact:** Stacked wards can produce contradictory shield totals and misleading break markers. Partial recharge also becomes underrepresented.

**Fix:** Include the stable bar ID, current amount and expiry in shield events. Use one layer-aware reconstruction helper for playback and telegraphs. Test overlapping cast wards and standing recharge.

#### NEW-P2-02 — Two activated capstones apply opening haste too late · S

**Evidence:** Wanderer of Heaven and Earth at [combat_effects.json:48495–48500](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/combat_effects.json:48495) and Heaven's Secret at [68760–68765](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/combat_effects.json:68760) grant opening haste on `fight_start`.

The native engine calls `open()` at [fight_engine.hpp:334–335](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:334), calculates first readiness at [5922–5924](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:5922), and fires `EV_FIGHT_START` afterward at [348–351](/C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp:348).

**Impact:** These two capstones cannot influence the initial readiness calculation through their newly authored haste effects.

**Fix:** Make the opening modifiers available before `open()` calculates readiness, preferably through pre-existing unconditional modifier handling. Compare first-cast timestamps with identical fighter profiles and each capstone enabled or disabled.

#### NEW-P2-03 — Activated capstones retain contradictory sacrifice descriptions · S

**Evidence:** [dao.json:1](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/dao.json:1) still describes Rewrite Fate's sacrifice as gaining ten heart demon on every breakthrough attempt. Its activated closing effect is a 15% healing-received penalty at [combat_effects.json:28694–28701](/C:/Users/xphuo/IdeaProjects/my-game/assets/data/combat_effects.json:28694).

[dao_way.gd:4151–4152](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/dao/dao_way.gd:4151) loads the authored sacrifice. [way_graph_view.gd:1207–1221](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/dao_do/way_graph_view.gd:1207) and [2061–2062](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/dao_do/way_graph_view.gd:2061) display it.

**Impact:** A permanent build choice can be evaluated against a different drawback from the one implemented in combat.

**Fix:** Align all 19 activated capstones' displayed benefits and sacrifices with their implemented effects. Verify both language paths against the effective loaded descriptions.

#### NEW-P2-04 — Re-attunement quotes and execution disagree on materials and probability · S

**Evidence:** [refining_window.gd:3182](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/refining_window.gd:3182) requests a quote using selected materials. [refining_window.gd:3274](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/refining_window.gd:3274) submits only the artifact ID. [refinery.gd:1465–1470](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/crafting/refinery.gd:1465) automatically chooses materials when none are supplied.

Additionally, [game_query.gd:9101](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:9101) multiplies the percentage by 100, although [refinery.gd:3037](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/crafting/refinery.gd:3037) and [3065–3067](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/crafting/refinery.gd:3065) already use percentage points.

**Impact:** Once NEW-P1-04 is fixed, the exposed action can consume different materials from those selected and display dramatically inflated success odds.

**Fix:** Submit the same normalized material configuration to quote and execution. Remove the extra percentage conversion. Include re-attunement in the refining time preflight list at [map_screen.gd:7836–7866](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd:7836).

#### NEW-P2-05 — Refining build-delta ribbons evaluate the wrong operation · M

**Evidence:** [refining_window.gd:2037–2047](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/refining_window.gd:2037) submits a named-forge request. [2169–2179](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/refining_window.gd:2169) submits an upgrade request.

[game_query.gd:10155–10169](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:10155) recognizes tree allocations and equipment swaps. [10230–10257](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:10230) equips the existing item record. [10274–10291](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:10274) can return a successful `none` or `equip_swap` result.

**Impact:** A proposed forge can show a zero change. An upgrade can show the effect of equipping the unmodified artifact.

**Fix:** Project the proposed artifact on detached state before computing its build contribution. Where a random result prevents an exact projection, provide a range or suppress the misleading delta.

#### NEW-P2-06 — SectWorks priority pins have no construction effect · S

**Evidence:** [sect_window.gd:3317–3326](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/sect_window.gd:3317) promises to elevate the selected candidate. [sect_politics.gd:5068–5072](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd:5068) saves `pinned_work_key`.

The live construction selection at [sect_works.gd:837–859](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_works.gd:837) uses the normal candidate and savings order. A repository-wide source search found no simulation consumer of `pinned_work_key`.

**Impact:** The sovereign receives confirmation and persistent selection state without influencing what the sect builds.

**Fix:** Prioritize an eligible pinned candidate in both construction and savings selection. Explain infeasibility when requirements prevent construction.

#### NEW-P2-07 — Beast contribution preview ranks ineligible beasts · S

**Evidence:** [game_query.gd:13045–13050](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:13045) includes all living owned beasts. [13074–13094](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:13074) sorts them and assigns diminishing contribution multipliers.

Actual compilation at [fighter_compiler.gd:2504–2515](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd:2504) and [2538–2542](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd:2538) filters inactive, insufficiently loyal and excess higher-realm beasts first.

**Impact:** An inactive Natal Beast can occupy the first displayed slot, making the only active beast appear to contribute 75% when the compiler gives it the first slot.

**Fix:** Share the compiler's pure eligibility and ranking calculation with [beasts_window.gd:1477–1489](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/beasts_window.gd:1477). Show excluded beasts separately with their exclusion reasons.

#### NEW-P2-08 — Prepaid beast feed still triggers upkeep warnings and wakes · S

**Evidence:** The new prepaid mechanic credits seasons at [beast_keeper.gd:294](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/character/beast_keeper.gd:294). Actual upkeep charges zero while credit is available at [1561–1574](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/character/beast_keeper.gd:1561).

[session_multi_runner.gd:764–768](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_multi_runner.gd:764) continues charging the full estimated amount. That estimate drives the interruption at [972–984](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_multi_runner.gd:972).

**Impact:** A player who prepaid feed specifically to enter seclusion can still be interrupted for a nonexistent shortfall.

**Fix:** Subtract applicable prepaid seasons after accounting for hatch exemptions. Test zero purse with sufficient prepaid credit.

#### NEW-P2-09 — Vendetta ambushes consume cooldown without producing an encounter · M

**Evidence:** [ties.gd:1301–1317](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/relationships/ties.gd:1301) rolls the vendetta and consumes an eight-season cooldown.

[game_session.gd:2584–2619](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:2584) and [3020–3051](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:3020) append warning text and an event record. Neither path turns the chosen avenger into the encounter. Ordinary road encounters remain independently determined.

The companion tooltip at [relationships_window.gd:1287](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/relationships_window.gd:1287) promises reduced road ambush and vendetta risk. The new guard multiplier is consumed by the vendetta helper.

**Impact:** A named rival can supposedly ambush the player without initiating the promised encounter. Companion protection overstates its actual coverage.

**Fix:** Route triggered vendettas through the existing deterministic single-opponent encounter system. Consume cooldown on successful scheduling and apply the advertised protection to the relevant travel hazard calculation.

#### NEW-P2-10 — Discovery corroboration can bypass its seasonal time budget · S

**Evidence:** [game_session.gd:2782–2784](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:2782) enables charging without enabling season-cap enforcement. [discovery.gd:548–553](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/discovery.gd:548) defaults enforcement to false. [583–588](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/discovery.gd:583) clamps accumulated time to 1.0.

[game_query.gd:11693–11705](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:11693) exposes eligibility without checking the remaining time.

**Impact:** Additional eligible clues can be corroborated after insufficient seasonal time remains. The excess time cost disappears at the clamp.

**Fix:** Enforce the remaining time budget before payment or knowledge mutation. Return the same refusal in the query and action.

#### NEW-P2-11 — Sample Spar omits equipped Combat Belt pills · S

**Evidence:** [character_window.gd:6772–6775](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/character_window.gd:6772) and [6799–6804](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/character_window.gd:6799) send the consumable inclusion flag.

[game_query.gd:12059–12068](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:12059) constructs a preparation dictionary using scalar belt keys.

The actual session stores validated pill dictionaries at [game_session.gd:5002–5003](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:5002). [fighter_compiler.gd:732–747](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/combat/fight/fighter_compiler.gd:732) requires those dictionaries or an array of them.

**Impact:** A player selecting Include Consumables can receive a sample fight without the prepared belt triggers and an understated projected consumable budget.

**Fix:** Build the sample preparation from a detached copy of the validated live preparation, respecting the inclusion flag. Verify pill triggers without consuming inventory or changing campaign RNG.

---

### P3 — Low

#### NEW-P3-01 — Outbid auction proxies continue displaying Active · XS

**Evidence:** [market_auctions_clearing.gd:844–864](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market_auctions_clearing.gd:844) can stop with the ceiling retained and the player outbid. [query_market.gd:1443](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/query_market.gd:1443) correctly reports inactive status. [auction_house.gd:1501–1507](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/auction_house.gd:1501) displays Active whenever a positive ceiling exists.

**Impact:** Players can believe automatic bidding remains effective after being outbid.

**Fix:** Render Active exclusively from `proxy_active`. Present a retained ceiling as exhausted or outbid when appropriate.

#### NEW-P3-02 — Hegemony rank movement always defaults to unchanged · S

**Evidence:** [game_query.gd:12572](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:12572) reads `prev_hegemony_rank` or `hegemony_rank_prev`. [12613–12617](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd:12613) defaults missing history to zero delta.

A repository-wide source search found no writer for either field. [rankings_window.gd:1566–1568](/C:/Users/xphuo/IdeaProjects/my-game/src/ui/windows/rankings_window.gd:1566) renders the result.

**Impact:** Political changes can alter the standings while the movement indicator continues showing no change.

**Fix:** Snapshot the previous ranking at a defined simulation boundary. Show unavailable history until a comparison exists. Keep historical writes outside `GameQuery`.

#### NEW-P3-03 — Rejected diagram changes mutate saved layouts · S

**Evidence:** [game_session.gd:7306–7308](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:7306) persists the previous diagram before validating the replacement. [7237–7241](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:7237) writes both saved placement fields.

The operation can subsequently return failure at [7321–7322](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:7321) or [7343–7344](/C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd:7343).

**Impact:** An unsuccessful preparation action can still change persistent layout metadata without the normal successful state-revision sequence.

**Fix:** Validate the replacement first. Commit the outgoing and incoming layouts together after successful validation. Assert character-state equality across rejected actions.

---

## 4. Cross-system assessment

| Area | Assessment |
|---|---|
| Combat playback and VFX | Escape, refusal and Auto-Pace corrections are meaningful. Independent ward reconstruction remains unreliable. |
| War Room | The debounce reduces recomputation pressure. Confirmation ordering still permits accepted inputs to disappear. |
| Autopsy | Fatigue attribution and dominant missed-cast reasoning are corrected in the inspected implementation. |
| Session and ADR-0006 | The new detached allocation validation is a positive improvement. Several previews still duplicate execution calculations, and rejected diagram changes can mutate state. |
| Economy and MoneyLedger | Supplied macro evidence supports conservation. The treasury action demonstrates that conserved payments can still be semantically incorrect. |
| Crafting and refining | Combined resource calculations improve substantially. Probability units, selected-material propagation and build projections require correction. |
| Buildcraft | The 19 activated capstones received direct data inspection. Opening timing and sacrifice communication remain outstanding. |
| Living world and sects | Sovereign priority and social features have visible controls, with several missing or reversed simulation consequences. |
| Discovery and social | Relationship-aware corroboration is restored. Seasonal time enforcement and favour direction require fixes. |
| UI and localization | The inspected new literal keys have broadly consistent EN/VI coverage. Rendering success does not establish semantic correctness. |

### Supplied post-fix evidence

The permitted [60-year simulation report](/C:/Users/xphuo/IdeaProjects/my-game/production/qa/gameplay-polish-review-2026-12-14/world-sim-60y-post-fix.md:13) records approximately:

| Seed | NA | HT | Peak absolute ledger gap |
|---|---:|---:|---:|
| 11 | 51 | 4 | 2.97 × 10⁻⁷ |
| 23 | 53 | 5 | 3.50 × 10⁻⁷ |

These results are compatible with the accepted flexible macro census and economy range. I found no basis for imposing additional population targets or arbitrary scaling limits.

The supplied [UI crawl](/C:/Users/xphuo/IdeaProjects/my-game/production/qa/gameplay-polish-review-2026-12-14/ui-crawl-post-fix.json) records 714 screens with zero reported runtime, layout and text failures, and zero orphan delta.

That is useful rendering evidence. The inaccessible re-attunement card illustrates why it cannot establish that every eligible gameplay state reaches its intended interface.

---

## 5. Scope limits

### Inspected

- Live uncommitted working-tree changes against `64b8fa496`, including newly added campaign code, data and relevant test fixtures.
- All 19 original findings against their current implementations and surrounding call paths.
- Native combat event production, GDScript playback, VFX dispatch, shield reconstruction, missed-cast handling, preparation workers and confirmation ordering.
- Session actions, query construction, multi-season interruption and digest handling, breakthrough calculations, refining, alchemy, market actions, auctions, sect steering, social obligations, discovery and beast systems.
- Changed capstone records and their relevant native execution paths.
- Relevant UI routing, window handlers and EN/VI localization entries.
- The permitted baseline report, post-fix simulation evidence and UI crawl.

### Not executed

- Godot editor or game launch.
- Native C++ rebuild.
- GdUnit suites, fresh simulations or fresh UI crawls.
- Interactive human playtesting, screenshot comparison or audio evaluation.
- Instrumented concurrency stress testing, profiling or independent replay parity runs.

The concurrency and gameplay findings are based on traceable control flow and data contracts. Their runtime frequency remains unmeasured.

### Explicit exclusions respected

No severity was assigned for the accepted macro census ranges, limitless scaling, slightly overpowered builds, intended weak `tan_tu` start, automatic deterministic combat, or the explicitly deferred art, audio and gameplay scope. The 625 deferred non-capstone Way minors were excluded.

**No repository files were created, edited or deleted. No mutating Git commands were run. No other post-fix review or scratch material was consulted.**

## Final decision

**NEEDS FIXES — 0 P0 / 5 P1 / 15 P2 / 4 P3.**

The campaign has made substantial progress, closing 13 of the original 19 findings. The remaining release risk is concentrated in whether the game honors the build, preparation, resource and social decisions that its interface presents to the player.
