# Ten Thousand Daos · Independent post-Wave A review

**NEEDS FIXES** · 13 December 2026 · Working tree against `424313c4d`

P0 **0** · P1 **8** · P2 **19** · P3 **1** · **28 findings**

P1 affects a material outcome or persisted progression. P2 covers narrower defects, reproducibility gaps and quantified risks. P3 covers misleading copy.

The most consequential problems occur where the new rules meet existing state. The live Ascension event still grants success directly, losing an item can strand invested points, and the same lantern build heals differently in the distributed planner. Correct the progression and state transitions before balancing around the new outputs.

## Scope and evidence

- Reviewed the 116 tracked changes, eight untracked test suites, relevant unchanged callers and generated data. No other Wave A report was used. Findings describe the current tree. Entries marked **integration** include seams that may be scheduled for Wave B. They are acceptance conditions for the playable feature, not claims that an unchanged caller regressed in this diff.
- All 65 changed JSON files parsed. Whitespace checks passed on the code, data, tests and tools. All 49 changed fight expectations matched fresh in-memory Python fixture outputs. Their outcome fields remained stable against HEAD. The existing WASM verifier passed its four fight fixtures and five DLL comparisons. The additional checks below used in-memory inputs without regenerating files.
- In 172 paired WASM fights with logging enabled and disabled, winners, duration and both end states agreed. This covers the 164 compile cases and eight raw Ascension builds against a typical opponent. It tests sampled combat determinism, including the new telemetry. It does not prove identical downstream world RNG or validate actual four-wave HP carry, sanctuary preparation or suppression.
- The checked-in WASM changed. Local Windows debug, release and Python binaries are ignored by Git. No clean rebuild, Godot execution, save round trip, GUI capture or season simulation was performed under the report-only write constraint. Static review identified no confirmed money creation or destruction outside the ledger. Exact zero gap across seasons, macro targets and the 30–60 second sustain target remain unverified.

## Findings

### 01 · P1 · Code · A1 · The planner loads stale combat definitions

**Evidence** `site/planner/wasm_benchmark.js:174,196–201` · `site/data/wasm_lib.json:1` · `assets/data/combat_effects.json:68169,95836` · `assets/data/combat_library.json:63177–63205` · `native/fight_core/wasm/verify_wasm.cjs:98–107`

**Root cause and impact** The verifier uses authoring data. The deployed library still has two unqualified `prep.thien_dao_rule.no_mending` entries, no ordered first/second definitions and the old reserve-only lantern. With fixed order, seed 55, compile case 2 against its typical opponent and only the lantern equipped, swapping just the old lantern for the current one changed healing from 909.889629 to 1103.930604.

**Fix** Regenerate the planner payload with `tools/site/export_planner.py:1056` and test the actual browser payload against the DLL for the lantern and both Heaven’s Rule pick orders.

### 02 · P1 · Code · A2 · Selling a ranked item can strand its points · integration

**Evidence** `src/gameplay/dao_do/side_tree.gd:625–627,782–825` · `src/gameplay/economy/market.gd:2049–2055` · `src/gameplay/session/game_session.gd:7750–7753` · `tests/unit/dao_do/wave_a_buildcraft_core_test.gd:160–169`

**Root cause and impact** The new refund and reconciliation methods have no production caller. Sale removes ownership, so manual unallocation subsequently fails while ranks remain booked. Direct helper tests miss this. Old saves can already contain such orphaned allocations.

**Fix** Refund on finalized sale, destruction or transfer. Reconcile once after loading all ownership records. Test sale → save → reload → reconcile twice, including an unequipped but owned item that must retain ranks.

### 03 · P1 · Gameplay · A2 · An actively controlled treasure can lose its side-tree bonuses

**Evidence** `src/gameplay/character/stat_sheet.gd:520–531,600–603` · `src/gameplay/dao_do/side_tree.gd:253–261,891–895` · `assets/data/dao_do_masteries.json:601–610` · `src/gameplay/items/equip_slots.gd:198–212` · `src/gameplay/session/game_query.gd:4763`

**Root cause and impact** Side-tree eligibility is decided before mastery effects establish capacity. The later artifact pass can use the extra slot from `metal_extra_slot` while the earlier pass discarded its ranks. Queries without a sheet compute control from a blank one.

**Fix** Resolve non-item capacity first, compute the controlled set once and share it with side-tree application, artifact compilation and queries. Test a ranked item in the mastery-only slot before and after removing the mastery.

### 04 · P1 · Code · A3 · A spent pill contributes to odds but disappears from failure mitigation

**Evidence** `src/gameplay/session/game_session.gd:6710,6721–6723,6760–6762,6771,6781–6783` · `src/gameplay/cultivation/cultivation_rules.gd:584,615–629,641`

**Root cause and impact** Both attempt resolution calls omit the pill rank used for their odds. The default −1 contributes zero when reconstructing raw extras. With 10 other percentage points and 5 from quality, the expected 5 / (5 + 10) mitigation becomes zero.

**Fix** Pass the same rank into both calls or hand resolution an immutable breakdown of that attempt’s odds and overflow. Force failure for a normal pill, a retry and a bare attempt across the 10-point boundary.

### 05 · P1 · Gameplay · A3 · The live ending bypasses all four Ascension waves · integration

**Evidence** `assets/data/events_hooks.json:132777` · `src/gameplay/events/event_resolver.gd:891–894,2590–2598,2634` · `src/gameplay/tribulation/tribulation_rules.gd:38–39` · `src/gameplay/tribulation/tribulation_runner.gd:416–422,436–456,479–488`

**Root cause and impact** The ordinary breakthrough path excludes Ascension. The ending action writes the milestone, chronicle and success context directly without invoking `run_ascension`. Enabling tribulations therefore cannot enforce the finale on that route.

**Fix** Route initial and repeat entry through one session action. Commit the ending only on successful survival or the explicitly disabled ritual. Verify fatal wave, invalid setup, disabled mode and repeated resolution without duplicate rewards.

### 06 · P1 · Gameplay · A5 · A quest can score a different war

**Evidence** `src/gameplay/quests/quest_service.gd:1258–1303` · `src/gameplay/sects/sect_politics.gd:1633,4041–4085`

**Root cause and impact** The completion path reimplements scoring, choosing the first ongoing war if the adversary does not match. Accept against B, end that war, then complete while fighting C and the +3/+5/+8 can move C’s score. A rematch against B is also ambiguous.

**Fix** Bind the war ID and opponent when generating or accepting the quest. Use `apply_war_quest_warscore` with that identity, skip ended or ambiguous conflicts and report the actual clamped delta. Test both sides, concurrent wars and a rematch.

### 07 · P1 · Gameplay · A5 · Beast Tide changes the travel forecast without changing the journey

**Evidence** `src/gameplay/world/travel.gd:1082–1102,1125` · `src/gameplay/session/game_session.gd:2107,2117,2138` · `src/gameplay/world/evergreen_world_cycles.gd:151–159,912`

**Root cause and impact** The estimate multiplies stretches using the maximum endpoint tide. The session rolls the original plan. A dangerous endpoint can inflate unrelated legs, and the default negative season bypasses the expiry check on persisted crisis records.

**Fix** Calculate each leg’s hazard in the shared plan with its region, absolute season and safe-road state. Roll those probabilities and display one minus the product of their complements. Test mixed regions and the first season after expiry without introducing preview RNG draws.

### 08 · P1 · Gameplay · A5 · Player tournaments can settle by a power lottery instead of a duel

**Evidence** `src/gameplay/world/evergreen_world_cycles.gd:1762–1769,1792–1817,1831–1844` · `src/gameplay/combat/fight/native/native_unpack.gd:47,82–91`

**Root cause and impact** The resolver expects strings or `result`/`code`. Native summaries expose `win`/`winner`, so a valid win can become a draw awarded to the incumbent. A typed FightResult or missing result takes the power fallback, with a 5–95% clamp and a possible draw from the caller’s RNG. The challenge is then closed.

**Fix** Require a validated nonlethal FightCore outcome mapped to the player’s side. Keep the window open on absent or invalid input. Use a dedicated fight seed and assert that resolving the challenge does not advance the world stream.

### 09 · P2 · Code · A1 · The DLL comparison discards sword count

**Evidence** `native/fight_core/wasm/verify_wasm.cjs:154,161–171,199` · `tools/design/combat_sim/engine.py:201–202` · `tests/parity/compile/compile_cases.json:144051–144055,144207`

**Root cause and impact** Expanding the verifier to indices 0–163 gave 163 matches. In `tree_07` (158, seed 259), B ended at 24405.639834 vs 24407.267174 HP. Hit row 39 at 5000 ms was 514.069445 vs 411.255556. Filtering to dataclass fields drops `sword_count` and changes the One Sword Only bonus. Restoring it in memory reconciled all 50 rows.

**Fix** Use the canonical build adapter preserving dynamic fields. Include case 158 in the default sample and run all cases in CI. This mismatch was in the comparison input.

### 10 · P2 · Code · A1 · Python drops the extended combat telemetry

**Evidence** `native/fight_core/c_api/fight_c_internal.hpp:525–531` · `tools/design/combat_sim/_native_bridge.py:371–374,628–651` · `native/fight_core/wasm/verify_wasm.cjs:54–79`

**Root cause and impact** The C API emits per-art miss summaries. Python reconstructs a fixed result without that map and normalizes away extended hit columns. The WASM shape and range checks cannot establish exact numerical agreement for those fields.

**Fix** Preserve the legacy rows and expose lossless extended rows and summaries separately. Compare the same seeded evade, fatigue, hit, rhythm, miss and dry-time cases across all adapters, including absence of log-only data when disabled.

### 11 · P2 · Code · A1 · Direct profile input can silently change a golden outcome

**Evidence** `native/fight_core/wasm/fight_wasm_api.cpp:519–525,827–828,840–847` · `native/fight_core/src/pack_common.hpp:1410–1412` · `native/fight_core/wasm/verify_wasm.cjs:120–129` · `tests/parity/expected/t36_talismans_exact.json:143–145` · `tests/parity/expected/t4b_mechanics_exact.json:164–175,643–644`

**Root cause and impact** Using the verifier’s fixed-order direct-profile route on all 49 changed goldens, 34 were rejected, 6 matched and 9 differed, including 3 winner changes. `t4b_mechanics_exact` yielded B at 50000 ms versus A at 28308 ms. Raw `do` actions and string talismans are different from packed input. This is an inherited schema and coverage limitation, separate from the planner compile path.

**Fix** Normalize fixtures into the supported profile schema before comparing. Reject unsupported action forms with a field-specific error instead of silently running a different fight. Count rejected and skipped fixtures explicitly.

### 12 · P2 · Code · A2 · Subtree removal can retain purchased purity

**Evidence** `src/gameplay/dao_do/dao_do_tree.gd:723–727,939–945,1039–1047,1088–1105`

**Root cause and impact** The new public API accepts null GameData. Preview can succeed and removal returns the points, but the subtraction of road purity is conditional on GameData. A caller using the default can buy the same grants again. This is an API defect ahead of integration.

**Fix** Require GameData for grant-bearing removals before fees or mutations. Test allocate → prune → reallocate against the initial road dictionary, with and without context.

### 13 · P2 · Content · A2/A4 · The treasury and wiki still direct players to the old pill

**Evidence** `assets/data/sects_members.json:373,380–417` · `src/gameplay/sects/sect_economy.gd:463,642–656` · `src/ui/windows/wiki_data.gd:52–53,86` · `src/gameplay/dao_do/dao_do_tree.gd:34–35,831`

**Root cause and impact** The rotating stock promises respec pills but contains `tay_tuy_dan` and no `tay_mach_dan`. Both help entries instruct players to use the former, which now serves a separate purity purpose.

**Fix** Add Tẩy Mạch Đan to eligible stock and fallback data, preserve Tẩy Tủy Đan for its own effect, and update help and translations. Test a purchased pill through respec and verify the old one is never consumed.

### 14 · P2 · Content · A3 · The final wave breaks the explicit language restriction

**Evidence** `assets/data/tribulation_rules.json:168,189–190` · `assets/data/tribulation_bosses.json:2881–2890,3018–3024`

**Root cause and impact** The authored name “Không Gian Liệt Kiếp”, the instruction to “step through the rift”, both Spatial-Rift labels and the `spatial_rift` domain explicitly invoke space. The actual damage and ward mechanics reviewed do not require positioning.

**Fix** Use a nonspatial trial such as Thiên Luật Phán Kiếp (Heavenly Verdict). Update the lore, both tactics, display label and domain references together. Preserve an ID alias for persisted draws if identifiers change.

### 15 · P2 · Gameplay · A3 · The authored baseline predicts depletion on every draw

**Evidence** `assets/data/tribulation_rules.json:198–213` · `assets/data/tribulation_bosses.json:2033–2035,2179–2181,2329–2331,2433–2435,2565–2567,2729–2731,2893–2895,3027–3029` · `src/gameplay/tribulation/tribulation_rules.gd:270–278` · `tests/unit/tribulation/tribulation_preflight_and_ascension_test.gd:242–263`

**Root cause and impact** Across all 16 legal draws, summing each boss’s estimated offense × EHP divided by (42000 × 650000), ramped by 1.35 to the wave index starting at zero, gives 134.47–136.08% baseline HP loss before individual boss multipliers and 150.28–154.81% with them. The repeated top-end seed does not measure the 45% baseline or 85% edge targets. This is a model warning, not an observed clear rate.

**Fix** Run the configured 4,000-sample calibration for baseline and edge cohorts with real carry, no-heal, resistances and representative builds. Report wave deaths, duration, and clear rates against ±5 points and the 75% edge floor. Adjust the estimates or pool only after measuring.

### 16 · P2 · Code · A3 · The omen preview omits sanctuary recovery and disabled mode

**Evidence** `src/gameplay/tribulation/tribulation_rules.gd:472,493–510,651–671` · `src/gameplay/tribulation/tribulation_runner.gd:83–88,436–456` · `assets/data/tribulation_rules.json:200`

**Root cause and impact** The preview uses base rest pulses and unconditionally describes combat restrictions. At 1.25× sanctuary preparation the runner adds two pulses, giving ten where the omen says eight. The disabled ritual has zero waves.

**Fix** Derive the effective rules once from step, overrides, preparation and enablement. Use them for preview and execution, with explicit tests for 1×, 1.25× and disabled mode.

### 17 · P2 · Code · A4 · A departing player can remain the old sect’s head

**Evidence** `src/gameplay/sects/sect_members.gd:684–688,805–828,1037–1047` · `src/gameplay/session/game_session.gd:8885–8888`

**Root cause and impact** Winning writes `leader_id`. Leaving, deserting and transferring remove membership and change the character’s rank without vacating that field. The prior sect can retain a leader now serving another faction.

**Fix** Centralize departure handling, clear the matching office and appoint an eligible interim NPC or open a valid vacancy. Verify membership, head ID, rank and lever access after each departure and reload. Keep player succession opt-in.

### 18 · P2 · Code · A4 · The four-season succession window can stay open indefinitely

**Evidence** `assets/data/sects_members.json:307` · `src/gameplay/world/world_ticker_demographics.gd:299` · `src/gameplay/world/inheritance.gd:318–320,337,350–352` · `src/gameplay/sects/sect_members.gd:862–873,966–974`

**Root cause and impact** The death caller omits the absolute season, producing expiry −1. Even when a deadline is present, the opportunity checks rely on open status without comparing the clock.

**Fix** Pass the season at creation and enforce the deadline on query and settlement. Expire invalid legacy entries and revalidate the contender. Test immediately before and at expiry across a year boundary and reload.

### 19 · P2 · Gameplay · A4 · Enforcement stops at warnings in live standing changes · integration

**Evidence** `src/gameplay/sects/sect_members.gd:335–345,373–379,392–414,470–473` · `src/gameplay/world/great_projects_sim.gd:828–837`

**Root cause and impact** Standing changes toggle a warning but do not invoke the new expulsion evaluator. There is no production transition for the witnessed-murder option. Patronage writes standing separately, allowing the saved warning to persist after recovery. Missing season context can also date sanctions from zero.

**Fix** Route standing changes and witnessed offenses through a single enforcement transition with the actual clock. Verify a drop below −50, a witnessed offense, recovery by patronage, expulsion and the full atonement cooldown after reload.

### 20 · P2 · Gameplay · A4/A5 · New pay and stock weights have no consumer · integration

**Evidence** `assets/data/session_actions.json:146,242–262` · `src/gameplay/session/game_session.gd:1582–1592` · `tests/unit/world/lane_a5_world_polish_test.gd:317`

**Root cause and impact** The yearly payout reads only realm. With adequate treasury funds a Hóa Thần head gets 10,000 stones from this path instead of 30,000 plus 100 contribution. The material weight multiplier likewise has no production reader. Checking configuration alone misses both.

**Fix** Apply the rank multiplier before the treasury-limited ledger transfer and credit contribution once per year. Consume the material weight in stock generation. Test full and depleted treasuries, repeat processing, deterministic inventory differences and exact zero ledger gap.

### 21 · P2 · Content · A2 · A clean map export reinstates all eleven pending lines

**Evidence** `assets/data/dao_do_map.json:3,9,66819–66841` · `design/dao-do/content/water.json:4116–4140` · `tools/design/dao_do_rework/content/export_game.py:173–176,199–201,210,226`

**Root cause and impact** Running the declared exporter’s `build()` in memory restored pending lines on 2302, 2349, 3105, 3258, 4427, 4463, 4843, 4996, 5189, 6585 and 6607. The source hash starts `5ed09a1c`, while the runtime file has `719be464`. Node 4996 also changes from travel-specific intent to unconditional cultivation speed. Matching W alone does not preserve the condition.

**Fix** Update the canonical authoring inputs or codify a reproducible post-export step. Decide and document the intended scope of 4996. Verify all eleven final modifiers after regeneration and preserve unrelated existing map changes.

### 22 · P2 · Gameplay · A2 · Dormant companions and excess equipment skew Way offers

**Evidence** `src/gameplay/dao/dao_way.gd:1786–1795,1874–1888` · `src/gameplay/combat/fight/build_preflight_analyzer.gd:786–814`

**Root cause and impact** Affinity reads all equipped items and awards full companion and poison signals for nonempty ownership lists. A dead or inactive beast, zero deployed insects or an uncontrolled treasure can bias recommendations while contributing nothing to the fighting build.

**Fix** Use controlled items and the same effective companion and swarm calculations as preflight for combat affinity. Keep deliberate husbandry preferences separate. Compare offers at the same seed before and after storing an inactive companion.

### 23 · P2 · Code · A5 · Tournament hostility and incumbent checks use inconsistent state

**Evidence** `src/gameplay/world/evergreen_world_cycles.gd:1715–1723,1740–1748,1823–1828,1924–1938` · `src/gameplay/sects/sect_members.gd:299–311,383–385,630–631`

**Root cause and impact** Eligibility reads a standing map on the host record instead of the member relationship. A hostile entrant can pass. If the incumbent dies, the query selects a substitute locally while settlement can use the deceased label and timeout can still award the deceased ID.

**Fix** Use the canonical hostility and expulsion queries. Resolve the living incumbent once for both settlement routes and persist matching ID, name and label. Cancel cleanly when no valid contender remains.

### 24 · P2 · Code · A5 · Major rumors can point to an impossible offer

**Evidence** `src/gameplay/quests/quest_board.gd:267–275,281–309,314–327` · `src/gameplay/quests/quest_generator.gd:211–227`

**Root cause and impact** The board selects a regional person and major template independently, bypassing normal giver and fact eligibility. A sect-only wartime lead can point to a random person during peace. The returned name is also unbound. Of 109 major templates scanned, 95 names contain placeholders and 16 templates are sect-only.

**Fix** Generate a valid contact, template and source-fact combination through the normal eligibility logic using the board’s local seed. Bind display slots, persist the reference and revalidate on contact. Return no lead if none qualifies.

### 25 · P2 · Content · A5 · Several on-site duties are marked remote

**Evidence** `assets/data/quest_templates.json:14403–14407,20953–20957,21960–21964,22479–22483` · `src/gameplay/quests/quest_generator.gd:1129–1146` · `src/gameplay/quests/quest_service.gd:665–680`

**Root cause and impact** All 133 mission stages have a tag, with 84 field and 49 remote. The four cited remote stages explicitly demand standing guard at a foundation for a season, escorting delegates, reinstalling a tomb bell or guarding a resealed vault at the named place. Remote handling skips the travel leg and the presence gate.

**Fix** Retag physical duties as field or rewrite them as delegated tasks. Check one away-from-site attempt and its time estimate for each. Backfill old accepted stages by stable template and stage identity where available.

### 26 · P2 · Gameplay · A5 · Debunked rumors can still cost a season and trigger danger

**Evidence** `src/gameplay/world/discovery.gd:186–195,230–234` · `src/gameplay/session/game_query.gd:4330–4334` · `src/ui/greybox/map_screen.gd:4086` · `src/gameplay/session/game_session.gd:2294–2315,2321–2325`

**Root cause and impact** Auto-debunk leaves the clue in the list. The map query sees an unfound local slot and still enables search. Discovery skips the clue, but the session advances a season and processes hazard even if there were no eligible clues.

**Fix** Share one searchable-clue predicate between map, session and discovery. Return before advancing time or consuming RNG when the last local clue has been debunked. Test the 0.85 crossing and a repeat search after reload.

### 27 · P2 · Gameplay · A5 · One friendly witness can repeatedly improve the same clue for free

**Evidence** `src/gameplay/world/discovery.gd:29,315–319,337–345,374–376`

**Root cause and impact** At attitude 30 or higher the fee is zero. The same contact may be used repeatedly because `corroborated_by` is written but never tested for duplication. Each success adds 0.15 quality up to 1.25.

**Fix** Persist a set of witnesses per clue, migrate the existing single ID and reject repeats before charging or awarding quality. Test consecutive repeats, alternating contacts and save/load.

### 28 · P3 · Content · A3 · The fragile-heart omen can print a false comparison

**Evidence** `src/gameplay/tribulation/tribulation_rules.gd:525–535` · `assets/data/tribulation_rules.json:193–197`

**Root cause and impact** The fragile branch uses OR, but its message always asserts an elevated Heart Demon. A Dao Heart below 55 and Heart Demon of zero produces “Heart Demon 0 >= 20”.

**Fix** Build the message from the conditions that actually fired, using the same thresholds as the classification. Test each trigger independently and both together.

## Additional checks and handoff

- **FightCore.** The two compilers emit the first and second Heaven’s Rule keys in pick order (`native/fight_core/src/build_compiler.hpp:5535–5540`, `src/gameplay/combat/fight/build_file_compiler.gd:772–774`). The updated lantern reserves 20% and supplies duration, regeneration and resistance. Partial diagram fill and positive-purity preflight are present. For Wave B, test a guard created in the actual editor through save/load. Standalone user guards require an explicit flag (`src/gameplay/combat/fight/native/native_pack.gd:1445–1449`, `native/fight_core/src/fight_engine.hpp:2850`). Diagram gates only append conditions (`src/gameplay/crafting/diagrams.gd:695–697`). Keep that distinction intentional.
- **Buildcraft.** The eleven replacements preserve 31 W in aggregate and the individual line costs, nine at 3 W and two at 2 W. The recipe uses water and wood ingredients, yields one pill and has matching EN, VI and Simplified Chinese records (`assets/data/items_recipes.json:1043–1063`, `assets/data/l10n/en/items_recipes.json:176`, `assets/data/l10n/vi/items_recipes.json:176`, `assets/data/l10n/zh_CN/items_recipes.json:54`). The general-use guard and dedicated respec identity are consistent. Exercise mastery removal, branch billing and within-Way refunds through the session before shipping.
- **Cultivation and bosses.** The knee at 6 pp is continuous with slope 1 on both sides. The logarithm grows without a flat ceiling and the nonnegative overflow fraction approaches one smoothly (`src/gameplay/cultivation/cultivation_rules.gd:249–260,319–322`). All eight level-110 bosses have four resolvable library arts each. Two choices per wave cover body, elemental Qi, soul and mixed final pressure. Dao Heart, demonic interference, meridians and heavenly judgment fit the setting. The final-wave wording and baseline calibration need the changes above. No positional mechanic was identified.
- **Sects and world.** Traced the rank and realm cost function, three leadership actions, Pavilion and treasury selection, and cumulative patronage (`src/gameplay/sects/sect_politics.gd:3255,4144,4282,4394`, `src/gameplay/sects/sect_members.gd:1165`, `src/gameplay/sects/sect_economy.gd:608`, `src/gameplay/world/great_projects_sim.gd:807–837`). Secret Realm relics check site ownership and Grand Auctions write the auction table (`src/gameplay/world/evergreen_world_cycles.gd:730,1239–1298`). The board config sets three offers (`assets/data/quest_rules.json:102`). The remaining acceptance checks are duplicate settlement, reload and ledger conservation across a season boundary.
- **Balance boundary.** No new continent generation, real-time turn loop or LLM dependency surfaced. Keep the weak Tán Tu start and macro targets fixed while validating the rank economy and the 301-Way recommendation changes. Compare a weak starter, a typical sustain build and an optimized build before changing any W prices or global pacing. A clean static diff cannot establish those outcomes.
