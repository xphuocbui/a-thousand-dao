# Ten Thousand Daos · Final Round 2 gameplay polish review

**NEEDS FIXES** · 13 December 2026 · Godot 4.7.1 · Live tree against `424313c4d`

| P0 | P1 | P2 | P3 | Total |
|---:|---:|---:|---:|---:|
| 0 | 3 | 12 | 1 | 16 |

**Hold release.** Real event and quest fights can report spent talismans and forecast companion losses without charging either cost. A separate threading defect lets two paths access the session preview cache concurrently. Address those three issues first, then test the complete prep → prediction → settlement → replay flow.

## Scope and evidence

Found the requested base, tracked and new game sources, native compiler and runner, content, EN and VI catalogs, ADR-0006, relevant tests, the earlier Codex Wave C review, the Wave C crawl and the 60-year seed-11 simulation. I inspected the live implementation and its callers independently. No other Round 2 review informed this report. Paths and line numbers below refer to the live tree. Evidence for each numbered issue is source or data verified. The suggested checks are regression cases, not claimed executions.

I did not launch Godot, rebuild native binaries, run the suite, generate catalogs or write test artifacts under the one-file constraint. The reported suite and localization passes are external receipts. I cannot independently confirm specific frame times, a crash, final rendered layout or play feel. P1 covers material progression exploits and unsafe shared-session access. P2 covers functional defects and consequential misleading feedback. P3 covers localized presentation. Each issue counts once, including related manifestations.

## P1 · Release blockers

### R01 · Real fights never debit fired talismans or Phù Bảo charges

Events and quest defeats converge at `src/gameplay/events/event_resolver.gd:795-802` and `src/gameplay/session/game_session.gd:9646-9662`. Native results report both usage maps at `native/fight_core/src/fight_core.cpp:519-525`, unpacked at `src/gameplay/combat/fight/native/native_unpack.gd:62-63`. After resolution, `src/gameplay/events/event_resolver.gd:1562-1583` applies meters, formation fuel, lifespan and belt pills, then records the fight. The ordinary settlement wrapper at `src/gameplay/combat/fight/combat_service.gd:140-154` has no production caller. The only other settlement is tribulation-specific at `src/gameplay/session/game_session.gd:7590,7980`. Clearing prep at lines 9311–9312 and 9681 only resets selections.

A one-charge treasure that fires can be armed again. The last-charge removal and unslot logic at `src/gameplay/crafting/talismans.gd:3293-3306` never runs here. Normal slips likewise bypass their keep rolls and deductions at lines 3246–3292.

**Fix and check** — Settle each eligible side once from the actual result and validated prep, in deterministic order. Preserve practice, spar, rating and preview exemptions. Fire a last charge and a normal slip in separate real fights. Check inventory, slots, save/reload and replay without any second deduction.

### R02 · Companion attrition is advertised but skipped in ordinary real fights

`src/gameplay/session/game_query.gd:6404-6419,6453-6456,6505-6512` forecasts injury and swarm losses. `src/ui/fight/fight_screen.gd:2921-2926` shows the projected number lost. A deployed colony with more than one insect, positive effective deployment and positive loss rate must lose at least one on defeat under `design/gdd/spirit-beasts.md:519-523`.

The real-fight path at `src/gameplay/events/event_resolver.gd:1559-1583` never invokes the outcome routine. The only production call to `apply_post_fight_outcomes` at `src/gameplay/character/beast_keeper.gd:2091-2119,2131-2158,2201-2208` is through the tribulation wrapper. Ordinary defeats skip both guaranteed attrition and keyed injury rolls. The same risk display is also built for friendly sparring, which is exempt under `design/gdd/spirit-beasts.md:558`.

**Fix and check** — Capture the deployed IDs and effective counts at compilation. Settle once on eligible real results before clearing overrides. Pass the encounter type to the risk display. Compare a defeat with a benched colony, a deployed colony and an exempt spar.

### R03 · The UI can read and write the session cache while a preview worker is active

After a normal prep action such as a belt change, `src/ui/greybox/map_screen.gd:7134-7151` starts the preview job at lines 13634–13646. The handler then falls through to lines 7202–7204 and calls `_show_event()` for the still-pending event. Lines 5537–5554 query the same choices and pouch on the main thread. The worker calls the same Advisor at `src/gameplay/session/game_session.gd:9780-9783`. Both can miss and populate the shared dictionary at `src/gameplay/session/advisor.gd:2223-2227,2414,2419-2423` and `src/gameplay/session/game_session.gd:678-682`.

Escape during a job also reaches `src/ui/greybox/map_screen.gd:2245-2268`. It reads the session and refreshes before line 5732 checks whether cleanup must wait. `_refresh()` reads live state at lines 2418–2425. This violates `docs/architecture/adr-0006-game-session-facade.md:171-175`. The interleaving is possible even though the idle cancellation ordering was improved. No actual crash is claimed.

**Fix and check** — Return immediately after scheduling a preview. Defer the entire cancel and redraw sequence until the worker is collected. Block a worker deliberately and assert zero frontend session reads until `finish()`, then one authoritative refresh.

## P2 · Gameplay, prediction and UI correctness

### R04 · Begin can close the War Room without starting the fight

`src/ui/greybox/map_screen.gd:5645-5694` starts a distinct `fight_prep_inline` job for a beast, swarm or preset. Begin and Enter check only odds activity at `src/ui/fight/fight_screen.gd:1858-1870,3506-3511`. Confirming before collection closes the overlay and moves the choice or action into a pending field at `src/ui/greybox/map_screen.gd:6126-6149`. A returned worker still counts as running until collected at `src/ui/turn/background_call.gd:37-55`.

The inline completion at `src/ui/greybox/map_screen.gd:1121-1122,5698-5701,5790-5803` neither consumes that confirmation nor reopens a closed overlay. The drains at lines 7096–7133 and 13659–13663 belong to other job kinds. **Fix** — Lock Begin and keyboard confirmation during edits or dispatch the queued confirmation exactly once from a common completion handler. Test same-frame toggle then Enter for both event and social combat.

### R05 · Several prep controls can still display an edit that was discarded

During recalculation the Phù Bảo latch and ordinary preparation buttons remain enabled at `src/ui/fight/fight_screen.gd:1755-1763,1891-1897`. They update local state before emitting at lines 1812–1814 and 1926–1941. Belt pills and Dao choices do likewise at lines 2060–2073 and 2129–2132. `src/ui/greybox/map_screen.gd:5645-5647` silently returns while busy. Completion at lines 13653–13658 updates only odds. `src/ui/fight/fight_screen.gd:1628-1633` rebuilds from the unacknowledged local selection.

**Fix** — Apply one pending-state guard to every editable control, or queue the latest change and reload the accepted state. Toggle the latch during a companion preview and compare the displayed state to the actual compiled latch.

### R06 · Cancelling the quest time warning leaks one-fight overrides

The defeat overlay opens before time preflight at `src/ui/greybox/map_screen.gd:6793-6811,6835-6867`. Begin clears the pending action and dispatches the confirmed quest at lines 6139–6157. With a watched auction or deadline conflict, Cancel only dismisses the warning at lines 6036–6040 and 5916–5925. Escape clears the modal holder at lines 9942–9946 and 12878–12886. Neither reaches the prep-close cleanup. A refused defeat stage also returns before cleanup at `src/gameplay/session/game_session.gd:9675-9681`.

A benched beast or armed latch remains in `_effective_fight_prep` at lines 4810–4825 and can affect a later encounter at line 9116. **Fix** — Run preflight before opening prep or retain encounter ownership through every refusal and dismissal. Cancel after Begin, then open a separate fight and verify defaults.

### R07 · Returning to an event after cancellation retains the cancelled odds

Even with no worker running, `src/ui/greybox/map_screen.gd:2245-2252` rebuilds the event before clearing transient prep. Lines 5542–5549 save those odds. `src/gameplay/session/game_session.gd:4653-4669` then clears the selections and invalidates the session cache. The completion at `src/ui/greybox/map_screen.gd:5743-5744` refreshes the HUD only. Reopening the choice reads the old array at lines 6100–6107.

**Fix** — After cleanup, rebuild all pending choice previews off-thread, then publish the event card and its stored odds together. Cancel after benching a companion and compare the reopened preview inputs to the restored defaults.

### R08 · Trial odds ignore armed combat-belt pills

`src/gameplay/session/game_session.gd:4524-4526,4810-4819` stores the belt and copies it into real prep. `src/gameplay/combat/fight/fighter_compiler.gd:1094-1112` compiles the corresponding effects. The normal preview builder at `src/gameplay/session/advisor.gd:2427-2454` copies companions, ordinary prep and the latch, then returns without either belt field. Trials compile that reduced dictionary at `src/gameplay/events/event_resolver.gd:1651-1655`.

**Fix** — Share the validated encounter snapshot between trials and settlement, including ordered pill stacks. Verify effect IDs and quantities in both profiles, including two copies of one recipe.

### R09 · No-Heal story fights are predicted with healing enabled

`assets/data/events_stories.json:127983-128000,135675-135680,136811-136816` contains Foreseen combat checks with `no_heal=true`. Live resolution reads and assigns it at `src/gameplay/events/event_resolver.gd:798-802,1515`. `src/gameplay/session/advisor.gd:2348-2353` passes situation, tags and options into trials, whose requests at `src/gameplay/events/event_resolver.gd:1683-1691` leave the flag at its default false from `src/gameplay/combat/fight/fight_request.gd:15`.

**Fix** — Resolve the rule once for both request builders and include it in preview identity. Use story `st_a7w_10_2` and a healing build to check the flag and healing log in every trial and the real encounter.

### R10 · The laid versus carried comparison drops the diagram

`src/ui/greybox/map_screen.gd:13609-13620,13627-13631` passes only `{lay: on}`. `src/gameplay/session/advisor.gd:2470-2473` treats it as a complete replacement. `src/gameplay/crafting/diagrams.gd:861-881,947-957,979-981` uses that single candidate, which lacks both an ID and a record. Both positions fall back to the default line. The advertised comparison at `assets/l10n/ui/en.po:6871-6872` therefore cannot measure the saved formation. The override also survives subsequent card openings at `src/ui/greybox/map_screen.gd:5542-5546`.

**Fix** — Merge the lay flag into a copy of the current Foreseen preset and scope it to that encounter. With adequate fuel, assert the same diagram ID and custom placement in both profiles, with the expected change in strength.

### R11 · Guard and priority changes leave the rated power current for an old build

`src/gameplay/session/game_session.gd:6962-6969,7021-7023` writes both preferences and calls `_sync_and_rate`. Lines 11107–11113 rerun the panel only if stale. `src/gameplay/combat/ranking/rating_service.gd:253-331,556-564` omits both preferences from the signature even though the panel at lines 602–613 now compiles them. The benchmark separately includes both at `src/gameplay/session/game_query.gd:9837-9861`.

**Fix** — Append canonical nonempty guard and ordered priority values to the rating signature. Start from a rated player, change just one field, then reset it. Verify invalidation and restoration of the original signature without changing unrelated NPC signatures.

### R12 · Raw build files accepted by GDScript fail native import

`src/gameplay/combat/fight/build_file_compiler.gd:154-155,661-674` accepts and lowers top-level `art_guards` and `plain_order`. The direct case is exercised at `tests/unit/combat/wave_a1_telemetry_parity_truth_test.gd:781-793`. Neither key appears in `native/fight_core/src/build_compiler.hpp:299-307`. Lines 4504–4517 reject either before compilation. The raw WASM route reaches this check at `native/fight_core/wasm/fight_wasm_api.cpp:868-875`.

This affects raw import. Godot's ordinary character and item-swap paths already lower those fields at `src/gameplay/combat/fight/fighter_compiler.gd:1121,2034`. **Fix** — Lower the fields identically at every raw import boundary. Exercise one common build through both compilers and compare order, mandatory guards, user flag and first eligible cast. Allowlisting alone would silently lose behavior.

### R13 · The live formation editor offers ineffective guards and ordering on talismans

`src/gameplay/session/game_query.gd:6988-7000,7080` puts special-slot flags into the name lookup but omits them from the returned pool. `src/ui/windows/character_window.gd:4500-4513,4555-4578` treats missing `is_talisman` as false and emits ordinary controls. `src/gameplay/session/game_session.gd:6607-6609,6953-6968,7000-7005` accepts these IDs. A real `tal:…:tN` entry carries its own guard and special flag at `src/gameplay/combat/fight/fighter_compiler.gd:2333-2348` and is skipped at lines 1202–1207, 1245–1249 and 1284–1287.

**Fix** — Preserve eligibility in the pool and use the same filter in the editor, setters and compiler. Test a real slotted talisman beside two normal arts. It must neither show an ineffective ordinary guard nor absorb a reorder step.

### R14 · Selecting one tier lights up every tier of that talisman

`src/gameplay/session/query_talismans.gd:1520-1532` emits distinct rows by template and tier. The session stores both at `src/gameplay/session/game_session.gd:4457-4469`. `src/ui/fight/fight_screen.gd:1532-1534,1888-1903,1926-1941` tracks only the template. With two tiers in the bag, selecting one makes both look active. Clicking the other sends Off and clears the slot at `src/gameplay/session/game_session.gd:4444-4448`.

**Fix** — Key selection and button identity by template and tier. Verify that selecting the second tier replaces the first in one click and only the selected tier reads On.

### R15 · Non-event trial batches still execute on the UI thread

`src/ui/greybox/map_screen.gd:4963-4975,4989-4992,6793-6800` calls Advisor synchronously when opening a spar, challenge or quest. Refresh repeats that work at lines 5813–5816 after an edit invalidates the cache. A Foreseen cache miss reaches `src/gameplay/session/advisor.gd:2348-2353` and the full trial loop at `src/gameplay/events/event_resolver.gd:1678-1693`. ADR-0006 at `docs/architecture/adr-0006-game-session-facade.md:138-141` places these trials off-thread. The asynchronous setter alone does not move its completion callback off the UI thread.

**Fix** — Use the existing job queue with a copied opponent and encounter identity, a pending indicator and stale-result rejection. Verify a cold open and a changed loadout on each route. No specific stall duration is inferred.

## P3 · Localization

### R16 · Named diagrams and swarms still use a fixed language in the War Room

Plain Row now uses the catalog. For named diagrams, `src/gameplay/session/game_query.gd:6594-6615` supplies both names without a translation key. `src/ui/fight/fight_screen.gd:2667-2680` always falls through to the English name. The starter is “Long Serpent Line” at `assets/data/crafting_diagrams.json:44-46` and “Trường Xà Trận” at `assets/data/l10n/vi/crafting_diagrams.json:5-6`. In the opposite direction, `src/gameplay/session/game_query.gd:6497-6500` prefers Vietnamese for swarms and `src/ui/fight/fight_screen.gd:2821,2851-2854` prints it directly. Compare `assets/data/creatures_linh_trung.json:142-144` with `assets/data/l10n/en/creatures_linh_trung.json:5-6`.

**Fix** — Resolve both stable IDs through the active data locale and verify the same saved build in EN and VI. UI key coverage cannot detect which data field a consumer chooses.

## Prior Wave C closure

| Earlier IDs | Result of the live spot-check |
|---|---|
| 01, 03 | Named selection, missing-field rejection, custom reselection and companion-only entry are wired at `src/ui/greybox/map_screen.gd:4935-4958,5673-5694` and `src/gameplay/session/game_session.gd:6649-6665`. |
| 02, 11 | Ordinary builds, swaps and refreshed regular-art controls now consume persisted choices. Native guard evaluation is present at `native/fight_core/src/fight_engine.hpp:2826-2828,2850-2854`. Remaining exceptions are R11–R13. |
| 04, 08 | Social and quest calls now pass prep and produce a replay at `src/gameplay/interaction/interaction_service.gd:1383-1449` and `src/gameplay/session/game_session.gd:9646-9691`. Target and situation survive refresh at `src/ui/greybox/map_screen.gd:5804-5816`. R01–R07 cover the remaining lifecycle defects. |
| 05, 17 | The new query helpers are present at `src/gameplay/session/game_query.gd:10650-11244`. Benchmark dispatch is asynchronous at `src/ui/greybox/map_screen.gd:5747-5759`. R03 and R15 still violate threading requirements. |
| 06, 07, 09, 10 | Trial fields survive sanitization at `src/gameplay/session/game_query.gd:6086-6147`. Companion overrides reach the preview and key at `src/gameplay/session/advisor.gd:2429-2438,2512-2518`. Event eligibility and settlement use effective situations at `src/gameplay/session/game_session.gd:4638-4646,9103-9116`. R04–R05 and R07–R10 remain. |
| 12, 13, 16 | Ward totals use a single amount at `src/ui/fight/fight_playback.gd:517-522` and `src/ui/fight/fight_screen.gd:7244-7245`. Signed war scores and live Way exceptions appear at `src/gameplay/session/game_query.gd:10685-10699,11209-11229`. |
| 14, 15, 18 | Watch state is shared at `src/gameplay/session/query_market.gd:819-820,917,1505,1530`. The sheet fallback at lines 46–53 and unreachable ETA at lines 1457–1470 are present. Travel posture and capped recipe duration reach `src/gameplay/session/game_query.gd:10426-10484`. Mixed and zero-season errors block Proceed at `src/ui/greybox/map_screen.gd:5845-5862,6014-6065`. R06 concerns dismissal. |
| 19, 20 | Autopsy labels use localization at `src/ui/fight/fight_playback.gd:497,521`. Locked swarms have zero current deployment and disabled increases at `src/gameplay/session/game_query.gd:6474-6493` and `src/ui/fight/fight_screen.gd:2839-2843`. R16 remains. |

## Other evidence and limits

- The retirement confirmation disarms before dispatch at `src/ui/windows/tribulation_screen.gd:2075-2114`. The succession fee, adoption strip and uncapped subtree calculation are visible at `src/ui/windows/succession_screen.gd:1704`, `src/ui/windows/relationships_window.gd:286-287` and `src/gameplay/dao_do/dao_do_tree.gd:972-994`.
- The supplied `ui-crawl-wave-c.json:2-32` records five intersections in one early English Abode monument view. Across 675 visits it reports no text or runtime findings and zero orphan delta. The crawl predates the final changes. I did not count those intersections as current defects.
- `world-sim-60y-seed11.md:147-150,167,171-177,186` shows 5,000 living, 51 Nascent Soul and 3 Spirit Transformation, with maximum ledger gap about 2.45 × 10⁻⁷. It also reports two annual money-band violations, a 236-season price ceiling streak and a 226 ms mean tick against `project.yaml:68` at 150 ms. The money band is a proposed ten-seed criterion at `design/gdd/regional-economy-trade.md:1139-1147`. These are follow-up measurements, excluded from the defect count. Preserve the existing macro targets.
- No balance change is recommended from this evidence. The review respects the weak independent cultivator baseline, deterministic auto-replay, build-first design and existing combat scope. It excludes custom sect founding, the deferred out-of-fight capstones and notable variety. Recheck sustain durations only after real costs and prediction inputs agree.

**Release check** — Exercise one real event and one quest through settlement, then inspect the same replay twice. Assert a single inventory and companion delta. Separately hold each worker open across Begin, Escape and a second edit. Compare the accepted build, trial profile, resolved profile and the next untouched encounter. These cases distinguish successful persistence from successful gameplay.
