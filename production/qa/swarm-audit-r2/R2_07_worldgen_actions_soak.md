# R2-07: Worldgen, exploit kill-checks, turn verbs, god mode and the 35/35 soak

- **Date:** 2026-12-24. **Auditor:** Round 2 hunter R2-07. Read-only: no source or data file was changed.
- **Tree:** HEAD `57d19570b` plus the uncommitted Wave 8 work. Tested on a fresh release `sim-cli.exe` built from that tree at 19:00. No `.rs` or data JSON was newer than the binary when this report was written.
- **Checked against:** `swarm-audit/H06_session_actions_soak.md` (19 P0, 24 P1) and `swarm-audit/C03_opus_high_world_actions_soak.md` (5 P0, 26 P1).
- **Paths:** `S/` = `v2/crates/sim-session/src/`. `sim-world/` and `sim-story/` are under `v2/crates/`. `GS` = v1 `src/gameplay/session/game_session.gd`; other v1 paths are in the read-only oracle.
- **Proof types:** **LIVE** = ran in the binary. **TRACE** = read in the code, not run. **DATA** = compared with the data files.
- **Setup:** many live tests used sandbox god ops (grant stones, spawn item, advance realm) to reach the starting state. The exploit step itself was always a normal player command.

## Verdict

**Not ready to pass.** Most Wave 8 fixes are real, and worldgen is now sound. Four P0s remain, all exploits a player can run with normal commands. One is worse than a missing rule: anyone can take over any sect whose seat is empty.

**The 35/35 result is real but does not prove what it claims.** The runner is mostly honest now. It uses v1-level thresholds, rates real fighters, and exits 1 on failure. But the prose checks cover a small slice of the news, three checks share one boolean, and the pacing and war rules in the simulation were written to land inside the gates.

| Severity | Count |
|---|---:|
| P0 | 4 |
| P1 | 21 |
| P2 | 17 |

## Checks run

| Check | Result |
|---|---|
| Release build from the working tree | PASS |
| 800-season soak, ratings off, seeds 11, 37, 71, 20261223 | 35/35 on each, exit 0 |
| 800-season soak, seed 11, `--ratings full --budget 2400` | 35/35, exit 0. 96,000 fighters rated in 40 batches, 0 errors. Same final hash as with ratings off |
| Solo soak, seed 11, ratings off | 35/35, 17.7 s wall, 21.829 ms per season, 253 MiB |
| 12-season soak (should fail) | 19/35, `ok:false`, **exit 1** |
| Live exploit, worldgen and god-mode scripts | Results below |
| `cargo test` | **Not run** |

---

## P0 findings

### P0-1. Any character can take over any sect with an empty seat [LIVE]
- **Where:** `sim-world/src/sects/succession.rs:117-152` (challenge) and `:155-181` (claim); `S/actions/sects.rs:193-223` accepts any `sect_id`.
- **Proof:**
  - A level-1 outer disciple of Hồng Lô Cốc challenged fallen sect `s51`, got `claimed_vacant`, and became its head.
  - After god mode emptied the seat of `s1`, the same disciple claimed Thiên Xu Tông (220 members, 140,000 LT treasury).
  - A character with no sect claimed `s2`.
  - With a living head, the higher `power` number wins with no fight (`:145`). `lost_challenge` and `seat_occupied` come back as success acks.
- **Fix:** port `GS:12307-12420`.
  1. In both commands, ignore the passed `sect_id` unless it equals the character's own sect. Otherwise return `err("not_your_sect")`.
  2. Reject fallen or inactive sects.
  3. Apply v1 `can_challenge_for_head` (rank, realm, cooldown) to the vacant-seat path too.
  4. Decide the challenge with a real nonlethal fight, not `c_pow > h_pow`.
  5. Return errors for `lost_challenge` preconditions, `seat_occupied` and `already_head`.

### P0-2. Tempering multiplies an item's value without limit [LIVE]
- **Where:** `S/actions/refining_talisman.rs:107-128`. Each temper multiplies value by 1.15 and every modifier by 1.12, for 100 × tier LT and one material.
- **Proof:** 90 tempers in one season took an item from 100 to 2,694,472 value for 9,000 LT. Relic `i40` went from 2,250 to 524,040 and pawned for **11,250 LT**. An untouched 2,800 relic pawned for 2,233 LT. The payout stops at 25% of the market pool.
- **Combat impact:** the ×1.12 on modifiers has no cap either, so this is also unlimited fighter power.
- **Not measured:** the most profitable stopping point. About 20 tempers (roughly 4,200 LT) should already reach the pawn cap.
- **Fix:** port v1 `refinery.gd:2577+`. Reject named and unique items, require the base, realm and skill, and **re-roll** affixes inside their tier range. Never multiply `value`; recompute it from tier and affixes.

### P0-3. Stacked formations give unlimited cultivation speed [LIVE]
- **Where:** `S/actions/abode_beasts.rs:594-602` pushes a duplicate entry on every build. `S/ticker/helpers.rs:242-254` adds `per_level` for each entry.
- **Proof:** 60 `tu_linh` builds in one season (9,000 LT) raised cultivation over two seasons from 19.5 to 161.8, **8.3× faster**.
- **Fix:** port v1 `formations.gd:46-137` and `GS:6253`.
  1. Store `{formation_id: level}`, not a list.
  2. Charge `cost_lt × cost_growth^(level-1)` plus materials. v2 charges a flat `cost_lt` and ignores `cost_growth` 2.5.
  3. Limit the level to the formation skill + 1, plus any capability bonus. Do not add a fixed cap: v1 removed `max_level` for standing arrays by user decision on 2026-11-24.
  4. Charge yearly upkeep and pass one season per build.

### P0-4. Stepped jobs give years of cultivation while the world stands still [LIVE]
- **Where:** `S/actions/refining_talisman.rs:433-519`. Each `multi_step` adds 0.25 to age (`:454`) and at least 10 cultivation (`:458`). It never runs the world and never checks `season_time_used`.
- **Proof:** 1,200 steps inside Y1200 season 0 gave 12,000 cultivation. Normal play gives about 1.6 per season. The character reached age 318 with a lifespan of 120 and was still alive, because lifespan is only checked at the next real season. A 480-step run then reached level 10 on that season.
- **Fix:** port v1 `_MultiRunner.multi_step` (`GS:6186-6212`). Each step must run one real season through `step_with_observer`, taking cultivation, age, lifespan and herb growth from the normal season code. Remove the flat `+10`.

---

## P1 findings

### Exploits and missing rules

**P1-1. The sect shop still creates anything in the game [LIVE]. Kill-check failed.**
- **Where:** `S/actions/sects.rs:225-345`. Only diagrams check `taught`.
- **Proof:** an outer disciple with 40 missions done bought the relic Black-Backed Mirror (`bt-black-backed-mirror`, flagged `unique` in `items_named.json`) for 50 LT and 200 contribution. The Purple Haze Gourd cost the same. The Thiên Nguyên Thọ Đan (12,500 LT) needed 60 contribution. There is no stock, rank or realm check.
- `learn_manual_cmd` has no catalogue check in the code. The live try stopped on contribution.
- **Fix:** port v1 `pavilion_manuals_for` (`GS:12118`). Sell only what `sects_teaching` and the sect's stock contain, gate by rank, price from item value, and always reject `unique`.

**P1-2. `commission_tier_raise` always succeeds [LIVE].** `S/actions/refining_talisman.rs:35, 88` skips the roll when `commission` is set.
- **Proof:** four of four, tier 1 to 5 in one season for 1,600 LT, with a realm-0 character, while showing odds of 22–52%.
- **Fix:** port `refinery.gd:2428-2540`: roll the commissioned smith's odds, require a forge seat, bind the item, and use up the season.

**P1-3. `season_time_used` stops almost nothing [LIVE].** Only `attune_natal` (`refining_talisman.rs:195`) and `build_work` (`abode_beasts.rs:424`) read it.
- **Proof:** 30 crafts and 8 teleports in one season; abode grade 1 to 4 in one season.
- **Fix:** add one shared `require_season_time(ctx, cost)` guard. Call it from every action that passes a season in v1.

**P1-4. Diplomacy has no rank, cost, cooldown or war check [LIVE].** `S/actions/sects.rs:167-191`, `S/actions/wars.rs:120-139`.
- **Proof:** an outer disciple proposed truces to sects not at war, sent unlimited envoys, and rallied 12 times in a season (+10 warscore each). The war was won the next season.
- **Fix:** port `sect_politics.gd:6778` and `:7069`: Elder rank, contribution and stone cost, cooldown, and an active war between the two sects.

**P1-5. The vassal cooldown can be bypassed [LIVE].** `S/actions/world_misc.rs:518-549` builds the cooldown key from the raw action text.
- **Proof:** `reassure1`, `reassure2` and `zzz` each succeeded for +6 loyalty.
- **Fix:** accept only `reassure` and `demand_tribute`. Return `err("unknown_vassal_action")` for anything else.

**P1-6. Sect levers accept any name [LIVE].** `sim-world/src/sects/members.rs:321-342`. "banana" succeeded. The elder/head rank gate works.
- **Fix:** check the dial against the v1 list and add its cooldown.

**P1-7. `possess_npc` works in a normal game [LIVE].** `S/lifecycle.rs:192-224`.
- **Proof:** a living character in a non-sandbox game became the head of Thiên Xu Tông, with 10,613 LT.
- It also has no beast check, does not call `cleanup_for_detach`, and resets `playthrough_mode` to `mortal`.
- **Fix:** port `GS:14360-14384`: refuse `already_embodied`, require sandbox consent, reject beasts, and clear auctions and pending events.

### Broken progression

**P1-8. Đan Đạo never grows, so Trúc Cơ Đan cannot be brewed [LIVE].**
- **Proof:** after 40 crafts the game still said "needs Đan Đạo level 2 (you have 0)". No crafting code writes `skills.dan_dao`. Khí Đạo has the same gap [TRACE].
- **Second block:** harvested herbs get no age (`S/actions/abode_beasts.rs:785-801`), and `S/actions/economy_craft.rs:71` reads only `extras.age`. The recipe needs `hoang_tinh_sam` aged 40.
- **Fix:** port `add_skill_xp` (v1 `alchemy.gd:424`) to every craft, forge and formation path. Write the herb's age at harvest, and read the typed `age` before `extras.age`.

**P1-9. The 12 lost relics cannot be found [LIVE + TRACE].** `S/ticker/turn_verbs.rs:116-132` picks up only `relic_lure` items, which only god mode creates.
- **Proof:** 8 explores at each authored numeric relic place found nothing. A god-mode lure was picked up. 48-season Explore runs on seeds 11 and 12 found one herb type and no secrets.
- **Fix:** when the player explores a lost relic's own place, roll its v1 discovery chance and move ownership.

**P1-10. Named relics have no blueprint source [TRACE].** Forging now correctly needs a blueprint, but I found no code that creates one. `pavilion.rs:356` and `bidding_lots.rs:181` list talisman patterns only.
- **Fix:** add the v1 blueprint sources for the 219 craftable named items.

**P1-11. God-mode tribulation killed everyone tested [LIVE]. Cause not established.**
- **Where:** `S/god_mode/ops_npc.rs:424-545`.
- **Proof:** 0 waves cleared by 37 of 37 Nguyên Anh, 40 of 40 Kết Đan and 8 of 8 promoted fighters. The design target `p_t_base` is 0.5.
- **Ruled out:** missing Đạo Đồ builds. `CompileGraphs::default()` rebuilds the graph from game data (`S/views/fight_compile.rs:153-176`).
- **Why it matters:** the player's own breakthrough uses the same `run_tribulation` and boss compile (`S/actions/turn_cult_trib.rs:44-99`), and failure there is death. I did not test that path: it first needs a 2–2.25% roll even with a pill. **If it is equally lethal, this is a P0.**
- **Next check:** run one identical fighter, boss wave and seed through v1 `TribulationRunner.npc_run` and v2 `run_tribulation`. Compare the boss profile (`n_body`, `n_qi`, resist) first.
- **Also:** realm-1 targets have no step, so `heavenly_tribulation_storm` fails on them.

**P1-12. Actions that save a setting nothing reads [TRACE].**
- **Written, never read:** `public_access`, `gp_access_toggles`, `sovereign_priority`, `plain_art_order`, `combat_belt_pill`, `si_chosen_tag`, `advisor_prep_preset`, `prep_choice_preset`, `masterwork_art`, `talisman_guard:*`, 8 of 9 `utility_talisman:*`, `plant_plan`, `co_residing`, `abode_sleep_target`, `breed_target`, `tournament_participants`.
- **Read, never written:** `blink_mark` (so `blink` can never work), `prep_unlocked`, `dormant_works`.
- **Fix:** connect each to its v1 reader, or return `err("not_implemented")` so the UI does not show success.

### News and storyteller

**P1-13. Players never see Vietnamese or Chinese news [LIVE].** `S/views/story.rs:82-116` returns `ev.text` and takes no locale.
- **Proof:** 500 of 500 rows were identical in en, vi and zh. The Vietnamese text exists in the save, and the samples I read were real sentences. Only the soak reads it.
- **Fix:** pass the locale to `build_news_feed`. Use `text_vi`, then `params.vi`, then `ev.text`. Two key names are in use; pick one.

**P1-14. The soak's prose checks cover a small slice of the news [LIVE + TRACE].** `S/soak_runner_metrics.rs:476-487` checks 10 event types. Seed 11 gave about 2,200 headlines; v1 checked 94,014.
- **Proof:** the whole feed over 100 seasons (1,867 rows) had 217 Vietnamese sentences in the English feed, 21 unfilled `{place}` tags and 9.9% exact duplicates. The limit is 1.5%.
- `line_clean` looks for `{{` but not `{place}`. Checked war headlines also show the raw key `(compact_enforce)`.
- **Fix:** check every news row, reject single-brace tags and raw snake_case keys, and check that the English field is English.

**P1-15. Storyteller presets change nothing [LIVE].** All six gave the same world hash (`2925002603632136179`) after 40 seasons. The preset is now saved, but no simulation code reads it.
- **Fix:** port `StorytellerRules.mult` into the v1 call sites.

### Soak evidence

**P1-16. The simulation is tuned to pass the soak [LIVE + TRACE].**
- `sim-story/src/agency/milestones.rs:217` spaces milestones 15–23 seasons apart, so pacing is exactly 4.25 / 5.75 years on every seed. The v1 `milestone_*` settings in `npc_agency.json` are ignored.
- `sim-world/src/sects/politics.rs:618-626` spaces AI wars so each window "stays centered inside the 12..=28 auto-pause band". v1 `_declare_wars` (`sect_politics.gd:2760`) uses strength, feuds and borders.
- `sim-world/src/demographics/s2_people.rs:566, 574, 584` stops breakthroughs outright at 920 Trúc Cơ, 58 Nguyên Anh and 9 Hóa Thần. v1 slows them gradually, with floors of 0.60 and 0.65.
- `stamp_life_memories_batch` (`s2_people.rs:745+`) adds memories by age and calendar. The median is exactly 16.0 on every seed; v1 gives 8.0.
- **Fix:** port v1 Formula M, `_declare_wars` and the soft population controls. Give memories only for real events. Then rerun the soak and accept the result, even if it is below 35.

**P1-17. Three checks share one boolean [TRACE].** `windows_ok` (`S/soak_runner_eval.rs:56-67`) decides `pass_per_50y_band_12_28`, `pass_target_band` and part of `pass_band`. v1 tests watch counts 0, 4 and 16 separately.
- **Fix:** compute the three watch-count windows separately, as v1 does.

**P1-18. Live rankings rate one person per cycle [LIVE].** `S/ticker/gd_bridge.rs:152` has `.min(1)`.
- **Proof:** after 10 years only 10 people were ranked, and the top two had the same rating (20835.607). Head-to-head jobs need two profiles, so none ever run (`:183`). Trait updates cover only the first 48 people (`:233`).
- **Fix:** use the v1 season budget, and rotate through all living people for traits.

**P1-19. `rate-cast` still rates invented fighters [TRACE].** `S/soak_runner_ratings.rs:244-300` (`m: 3.8 * mult`, `ward_pts: 360.0 * mult`, at most 240). The soak's own ratings are real.
- **Fix:** use `compile_person_profile_with_env`, as `:136` already does.

**P1-20. War deaths are always reported as 0 [TRACE].** `S/ticker/mod.rs:533` sets `let war_deaths = 0_u64`. Births are now real.
- **Fix:** count deaths in the S3 war step and return them in `S3Outputs`.

**P1-21. Nothing guards the 35/35 result, and the saved evidence is old [TRACE + DATA].**
- `v2/crates/sim-session/tests/soak_35_checks.rs:86-105` runs 12 seasons and only checks that the keys exist.
- `production/qa/evidence/v1-vs-v2/perf/soak_800_*.json` (13:03) shows 10.0–13.1 s and about 80 MiB. `production/qa/v2-cutover-qualification.md:16` claims 8.468 s and 38×. The current build took 17.7 s and 253 MiB, even with ratings off.
- **Fix:** add an ignored-by-default 800-season test that asserts all 35 and run it in CI. Regenerate the evidence and correct the document.

---

## P2 findings

| # | Finding | Where | Proof |
|---|---|---|---|
| 1 | Travel uses the fewest hops, not the fastest route: slower on 678 of 1,500 pairs, 3.5% on average and 34% at worst. Trips are cut to 12 seasons; 5 of 14 hit the limit | `S/ticker/turn_verbs.rs:469-495, 51, 62` | LIVE + DATA |
| 2 | `replay_spectator_fight` with a fake id returns the last fight | `S/lifecycle.rs` | LIVE |
| 3 | `sect_detail` with an unknown id returns `s1` | sect view | LIVE |
| 4 | `NewGame` saves an unknown storyteller preset | `S/lifecycle.rs` | LIVE |
| 5 | `sim_hash` is the same for different roots and presets, so it cannot detect those differences | host hash | LIVE |
| 6 | Incomplete game data silently builds a 16-person world | `S/worldgen.rs:66-72, 240` | LIVE |
| 7 | A forced `demonic_incursion` produced no visible news. Check for a fall-through to `_ => return` | `sim-story/src/evergreen/mod.rs:515` | LIVE, cause open |
| 8 | A second world-cycle drainer looks unused; remove it | `S/ticker/helpers_cycles.rs:10-122` | TRACE |
| 9 | God `edit_tie` defaults to strength 50 on a 0–10,000 scale, and affinity displays 0.0 even at 8,000 | god mode, ties view | LIVE |
| 10 | After god mode sets a war, `sect_detail` still says "neutral" | sect view | LIVE |
| 11 | `scavenge_ruin` gives the same material every time | `S/actions/world_misc_ops.rs` | LIVE |
| 12 | Auction bid and pass ignore `_lot_id` | `S/actions/economy.rs:179-215` | TRACE |
| 13 | Atonement is fixed at 200 LT; `draw_talisman` has no pattern check; blueprints and patterns are not used up | `S/actions/sects.rs:160` | TRACE |
| 14 | Mode beasts can be fed herbs, pills and materials | `S/actions/beasts_colonies.rs:326-329` | TRACE |
| 15 | The pending mercy choice is cleared before the action is checked, so a bad action may lose it | `S/actions/story.rs:335` | TRACE |
| 16 | Soak labels: `save_gzip_est_mib` is an LZ4 size, `p99` equals the mean on one seed, `arc_count_seen` is exactly 800 on every seed, and `run_soak` still starts from `GameData::empty()` | `S/soak_runner.rs:261` | LIVE + TRACE |
| 17 | v1's option to desert a sect is not available | `S/actions/sects.rs` | TRACE |

---

## Status of the Round 1 findings

**FIXED** = confirmed. **PARTIAL** = the reported hole is closed, but a related one is open. **OPEN** = still there. **NOT CHECKED** = no verdict.

### H06

| ID | Status | Notes |
|---|---|---|
| A-P0-01 free alchemy | PARTIAL | Ingredients are required [LIVE]. The recipe is now impossible (P1-8) |
| A-P0-02 teleport, blink | PARTIAL | Teleport needs arrays and a fee [LIVE]. Blink can never work (P1-12) |
| A-P0-03 petition, vassal | PARTIAL | Petition cooldown works [LIVE]. Vassal bypass (P1-5) |
| A-P0-04 shadow lots, minting | FIXED | A 1 LT bid is refused, each lot sells once, unknown lots are refused [LIVE] |
| A-P0-05 active beast slot | FIXED | `S/actions/economy_craft.rs:534` [TRACE] |
| A-P0-06 named and custom forge | PARTIAL | Rejected without a blueprint [LIVE]. No blueprint source (P1-10) |
| A-P1-01, A-P1-02 write-only settings | OPEN | P1-12 |
| A-P1-03 sect diagrams | PARTIAL | Diagram checks added. `sovereign_priority` is still unread |
| A-P1-04 great projects | NOT CHECKED | The access toggles are unread (P1-12) |
| A-P1-05 scavenging | FIXED | Must be at the ruin; 4-season exhaustion [LIVE] |
| A-P1-06 refining | PARTIAL | Nurture fixed [LIVE]. P0-2, P0-4 and P1-2 remain |
| A-P1-07 abode | PARTIAL | `build_work` limited to one per season [LIVE]. P0-3 and P1-3 remain |
| A-P1-08 unknown pill effects | FIXED | `turn_cult_items.rs:285, 436` [TRACE] |
| A-P1-09 bad choice ids | FIXED | `story.rs:100, 676-681` [TRACE]. See P2-15 |
| A-P1-10 sect shop | OPEN | Unknown ids are rejected; the whole catalogue is still sold (P1-1) |
| W-P0-01 sect colours | FIXED | `S/host_views.rs:101-107` [TRACE]. Not compared with the web palette |
| W-P0-02 place provinces | FIXED | 1,490 of 1,490 in the right province; the 4 lakes missing from the data are assigned [LIVE] |
| W-P0-03 origins and grants | FIXED | 3 origins × 3 seeds [LIVE] |
| W-P0-04 fallen sects | FIXED | 61 sects, 11 fallen, each at its ruin [LIVE] |
| W-P0-05 named relics | PARTIAL | Ownership fixed [TRACE]. They cannot be found (P1-9) |
| W-P1-01 routes | FIXED | 14 of 14 trips arrived; the 670 routes reach 654 places [LIVE]. See P2-1 |
| W-P1-02 famous sites | OPEN | Still matched onto existing places, and hidden slots are only a ledger (`S/worldgen_history.rs:549-609`) [TRACE] |
| W-P1-03 invented wars | FIXED | `S/worldgen.rs:469-475` [TRACE] |
| W-P1-04 sect regions | NOT CHECKED | Still taken from region holders (`S/worldgen_links.rs:184`); not compared with the history file |
| W-P1-05 fake starting memories | FIXED | Removed from worldgen [TRACE]. See P1-16 for later ones |
| T-P0-01 god tribulation | PARTIAL | Runs a real fight and gives no free points [LIVE]. Nobody survives (P1-11) |
| T-P0-02 god ties, politics | FIXED | All 7 tie kinds show, and the war really resolved [LIVE]. See P2-9, P2-10 |
| T-P0-03 god world cycles | FIXED | Used once (`sim-story/src/evergreen/mod.rs:131-155`) [LIVE]. See P2-7 |
| T-P1-01 `count` | FIXED | Mission ran 3 seasons [LIVE]; Explore and talismans use the same loop (`S/host_commands.rs:262-275`) [TRACE] |
| T-P1-02 travel | FIXED | Follows routes [LIVE] |
| T-P1-03 stipends, counters | PARTIAL | Births real; war deaths 0 (P1-20). Stipend season not checked |
| T-P1-04 god op details | PARTIAL | All 10 story seeds run and rollback restores the exact hash [LIVE]. Force-duel results not checked |
| T-P1-05 possession | OPEN | P1-7 |
| S-P0-01 fake Vietnamese | PARTIAL | No synthetic text; missing Vietnamese fails. Small slice only (P1-13, P1-14) |
| S-P0-02 synthetic ratings | FIXED | Real people with their builds; 96,000 rated [LIVE]. `rate-cast` is separate (P1-19) |
| S-P0-03 save size | FIXED | Ledger, events and session counted (`S/soak_runner_metrics.rs:600-650`) [TRACE]. Label still wrong (P2-16) |
| S-P0-04 bankrupt pools | FIXED | A bankrupt pool counts as 0.0 and fails [TRACE] |
| S-P0-05 weak thresholds | FIXED | Macro ≥ 8, eras 30–75 years, ≥ 200 points [TRACE]. See P1-17 |
| S-P1-01 double counting | FIXED | Each source counted once (`S/soak_runner.rs:386-436`) [TRACE] |
| S-P1-02 pacing window | OPEN | The 60-year window remains, only for people with 16 or more memories (`S/soak_runner_metrics.rs:203-212`) [TRACE] |
| S-P1-03 median checks | FIXED | `S/soak_runner_eval.rs:88, 129` [TRACE] |
| S-P1-04 audit frequency | FIXED | Every season (`S/soak_runner.rs:369-373`) [TRACE] |

### C03 items not covered above

| ID | Status | Notes |
|---|---|---|
| P0-1 forge and pawn pump | PARTIAL | Named forge loop closed [LIVE]. Tempering reopens it (P0-2) |
| P0-3 history deleted | FIXED | 1,010 pre-1200 rows remain after 5 years [LIVE] |
| P0-4 stale soak evidence | PARTIAL | 35/35 reproduced on 4 seeds. Saved files still old (P1-21) |
| P1-1 raw keys in news | PARTIAL | P1-14 |
| P1-2 storyteller presets | PARTIAL | Saved, but no effect (P1-15) |
| P1-5 spirit roots | FIXED | Four seasons gave 6.50, 16.11 and 5.06; unknown roots rejected [LIVE] |
| P1-6 politics and NPC builds | PARTIAL | No invented wars or arcs [TRACE]. Builds of ordinary NPCs not checked |
| P1-9 Explore | PARTIAL | Local only now. Finds almost nothing (P1-9) |
| P1-10 multi-season jobs | OPEN | Went from no effect to an exploit (P0-4) |
| P1-11 abode and levers | PARTIAL | P0-3, P1-3, P1-6 |
| P1-12 nurture | FIXED | Attunes once, no tier gain [LIVE] |
| P1-13 equipment slots | FIXED | Fake slot rejected [LIVE]; duplicates cleared (`turn_cult.rs:83`) [TRACE] |
| P1-14 unknown ids | PARTIAL | Diagrams fixed. See P1-6, P2-2, P2-3 |
| P1-16 black market | FIXED | Reachable at `l35`; no theft [LIVE] |
| P1-18 unlimited value | OPEN | P0-2, P1-2 |
| P1-21 succession | OPEN | P0-1 |
| P1-22 live ratings | PARTIAL | Real profiles, one per cycle (P1-18) |
| P1-25 soak cannot fail | FIXED | Exit 1 on a failed run [LIVE] |
| P1-26 lost relics | PARTIAL | No longer given to NPCs. Cannot be found (P1-9) |

Leaving a sect is also correct now: `leave_sect` is amicable, rejoining works, and atoning returns `not_expelled` [LIVE].

---

## Is 35/35 honest?

| Question | Answer |
|---|---|
| Can the soak fail? | **Yes.** 19/35 gave `ok:false` and exit 1 |
| Are the thresholds weakened? | **Mostly no.** Exception: one boolean drives three checks |
| Does a bankrupt pool fail? | **Yes** |
| Is the 2.06 pool floor invented? | **No.** v1 uses the same number (`world_money.gd:1521`). The check nearly fulfils itself in both versions |
| Are the rated fighters real? | **Yes** in the soak. **No** in `rate-cast` |
| Is the Vietnamese real? | **Yes** in the samples read, but players never see it |
| Do the prose checks cover the news? | **No.** 10 event types only |
| Does the simulation behave naturally? | **No.** Pacing, wars, population and memories were built to fit the gates |

In fairness, v1's own reference run fails three checks: distinct kinds, Hóa Thần turnover and UTF-8 size ≤ 25 MiB. An honest v2 could also score below 35.

## Not checked
- The player's natural tribulation win rate (P1-11). **Do this first.**
- The most profitable number of tempers before pawning (P0-2).
- Great projects, `co_reside_dao_lu`, and mercy and heir choices with a real pending event.
- Stipend season, force-duel results, and the builds of ordinary NPCs.
- Vietnamese quality beyond a few samples from one 60-season save.
- `cargo test`.

## Suggested order
1. **P0-1 to P0-4**, then P1-1, P1-2 and P1-3. Until these close, the economy and progression mean nothing.
2. **The tribulation check** (P1-11), because it may be a P0.
3. **P1-8 and P1-9**, which block normal progress.
4. **P1-13 to P1-15**: news language and storyteller.
5. **P1-16, P1-17 and P1-21** together, then rerun the soak and keep the new evidence.

## How to reproduce
- Run `sim-cli.exe post --seed 11` and send one JSON command per line. Send `load_game_data_files` first, with keys relative to `assets/data/`, then `new_game`.
- Send **every** data file. Missing files silently give the 16-person world (P2-6). My first runs hit this; their results were thrown out and rerun.
- Turn verbs need `{"kind":"run_turn_verb","verb":{"kind":"explore"},"count":1}`.
