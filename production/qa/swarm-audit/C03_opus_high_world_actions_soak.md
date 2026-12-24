# C03: Worldgen, ticker, turn verbs, actions, god mode and soak honesty

Independent adversarial audit, Claude Opus 5.6 high, 2026-12-24.

- **v2:** `my-game` HEAD `57d19570b` plus the uncommitted working tree. Other agents were editing `s2_people.rs`, `tier_cadence.rs` and `soak_runner_metrics.rs` during the audit. The binary was rebuilt at 13:29, so I re-ran P0-1, P0-2, P0-3, P1-3 and the three soaks on that build. The other [LIVE] findings come from the 13:17 build.
- **v1:** `my-game-oracle` HEAD `ec1fde9a9`, read only.
- **Not read:** the other reports in this folder, so agreement with them is independent.
- **Not run:** cargo, the v2 test suites, any v1 session. v1 behaviour is from code and from the retained v1 soak report.

**Verdict: FAIL.** 5 P0 and 26 P1. v2 is not at v1 parity in economy, worldgen or actions, and the retained "35/35" soak evidence does not describe the current code, which scores 30-31/35.

## How to read this

- **[LIVE]**: reproduced on the release `sim-cli`, seed 11.
- **[DATA]**: computed from the shipped data files with v2's rule.
- **[TRACE]**: read in code on both sides, not executed.
- Path shorthand:
  - `S/` = `v2/crates/sim-session/src/`
  - `GS` = v1 `src/gameplay/session/game_session.gd`
  - `V1/` = v1 `src/gameplay/`
- A `~` before a line number means the location is approximate.

## Summary

| ID | Sev | Finding | Proof |
|---|---|---|---|
| P0-1 | P0 | Forge and pawn money pump: 120 to 20,805 LT with no season passing | LIVE |
| P0-2 | P0 | Alchemy needs no ingredients, skill or time | LIVE |
| P0-3 | P0 | Pruning deletes 85% of authored history in the first year | LIVE |
| P0-4 | P0 | "35/35" soak evidence is stale; the current build scores 30-31/35 | LIVE |
| P0-5 | P0 | Soak builds fake Vietnamese prose, then checks it for Vietnamese | TRACE |
| P1-1 | P1 | About 30% of the news feed is raw machine keys | LIVE |
| P1-2 | P1 | Storyteller presets change nothing and are lost on load | LIVE |
| P1-3 | P1 | 1,303 of 1,313 non-seat places go to the wrong province | LIVE |
| P1-4 | P1 | The 670 authored routes are ignored | TRACE + DATA |
| P1-5 | P1 | Every spirit root on the title screen gives the same character | TRACE |
| P1-6 | P1 | Wars and arcs invented at game start; ordinary NPCs have no builds | TRACE |
| P1-7 | P1 | Teleport is free and instant | LIVE |
| P1-8 | P1 | `count` on turn verbs runs the work once | LIVE |
| P1-9 | P1 | Explore finds secrets anywhere in the world, gives no real loot | LIVE |
| P1-10 | P1 | Multi-season jobs are a counter with no effect | LIVE |
| P1-11 | P1 | Abode, building and sect-lever actions charge or pay without rules | LIVE |
| P1-12 | P1 | Artifact nurture: tier 1 to 5 in one season, free | LIVE |
| P1-13 | P1 | One artifact fills every slot, including slot "banana" | LIVE |
| P1-14 | P1 | Unvalidated IDs accepted (diagrams, companions) | LIVE |
| P1-15 | P1 | God-mode tribulation gives tree points with no fight | LIVE |
| P1-16 | P1 | Black market unreachable; its code would allow item theft | LIVE + TRACE |
| P1-17 | P1 | Actions that write state nothing reads | TRACE |
| P1-18 | P1 | Unlimited value: tier raise, talismans, beast cores, herbs | TRACE |
| P1-19 | P1 | Sect shop mints items; manuals not validated | TRACE |
| P1-20 | P1 | Ruin scavenging works from anywhere, unlimited | TRACE |
| P1-21 | P1 | Succession accepts any living person | TRACE |
| P1-22 | P1 | Live NPC ratings use an invented fighter profile | TRACE |
| P1-23 | P1 | Soak ratings are synthetic too | TRACE |
| P1-24 | P1 | Soak thresholds weakened against v1 | TRACE |
| P1-25 | P1 | Soak CLI reports `ok: true` for failed or crashed runs | LIVE + TRACE |
| P1-26 | P1 | 12 lost legendary relics handed to arbitrary NPCs | TRACE + DATA |

---

## Coverage of the named hunt items

| Item | Result |
|---|---|
| No-op `ack()` actions | P1-10, P1-11, P1-16, P1-17 |
| Write-only `extras` | P1-17, P2 list |
| Economy and item transfers | P0-1, P0-2, P1-11, P1-12, P1-13, P1-16, P1-18, P1-19 |
| Instant teleport | P1-7 |
| `host_dispatch.rs` verbs | **No unwired verb found.** The file holds only view routing (:123-390); every arm calls a builder. The no-op commands are in `actions/**`. I did not check every field of every view. |
| Cast | Count sound; builds of ordinary NPCs P1-6; ties P2 |
| Sects | 50 active sects sound; fallen sects P2 |
| Province territories | P1-3 |
| Player spawn | P1-5 |
| Relics | P1-26 |
| Place lore | Present and read from `place_lore`; text not compared line by line |
| Borders | Province neighbours load; border geometry not compared with v1 |
| Soak: fake `prose_vi` | P0-5 |
| Soak: thresholds | P1-24 |
| Soak: real NPC ratings | P1-22, P1-23 |
| Soak: real save size | Sound |
| 196 actions | Economy, crafting, sect, abode, beast, story and god-mode handlers read. Only the findings marked [LIVE] were executed. |

## P0 findings

### P0-1. Infinite money: forge a named relic, pawn it, repeat [LIVE]

**Repro.** Origin `gia_toc`, 120 LT. Send `refining_op named_forge bt-black-backed-mirror`, then `pawn_item`. At tier 2 the forge costs 120 LT and the pawn pays 330. At tier 5 it costs 300 and pays 825. After 40 cycles the balance is **20,805 LT**, still Year 1200 Season 0. The ledger gap stays 0 because the LT drains real market pools, so the conservation audit cannot see it.

The same unique relic can be forged any number of times (`i534`, `i535`, ...). All 535 named items are forgeable. The pawn accepted a market far from the player.

| | Evidence |
|---|---|
| v2 forge | `S/actions/refining.rs:324-392`: cost `60*tier` at :346, value `250*tier*...` at :384. No blueprint, craftable, material, skill, realm or odds check. Never sets `bound`. |
| v2 pawn | `S/actions/economy.rs:78-97` with `resolve_market_place` (:683), no co-location check; `v2/crates/sim-world/src/economy/pavilion.rs:34-113` |
| v1 | `V1/crafting/refinery.gd:1830-1852` (`check_named`: craftable, blueprint, tier range), :1964-1965 (fuel and materials), :1993 (`bound = true`); wrapper `GS:4586-4594`; pawn `GS:10427-10431` ("Pavilion Desk here") |

**Fix**
1. Port `check_named` in full: `is_craftable_named`, `has_blueprint`, minimum tier, realm, skill, materials.
2. Consume the materials, roll success, spend the season, set `bound = true` and the maker.
3. Refuse bound items in `pawn_item`, and require the player's `location_id` to be the desk's place.
4. Add a property test: no sequence of zero-season actions may raise player LT plus resale value.

### P0-2. Alchemy needs no ingredients [LIVE]

**Repro.** New 30 LT game, empty inventory, Season 0: `craft_action craft truc_co_dan` returns "crafted 1/1x Trúc Cơ Đan (paid 20 LT)". That is the Foundation breakthrough pill, valued at 400 LT. A batch of 50 is also accepted.

| | Evidence |
|---|---|
| v2 | `S/actions/economy.rs:344-462`. The comment at :402 states the bug: "Consume matching recipe ingredients **if player carries them**". Nothing fails when they are missing (:403-422). One item per ingredient is removed whatever the batch size. No minimum level, no season. Non-recipe templates cost a flat 25 LT (:396). |
| v1 | `V1/crafting/alchemy.gd:352-382`: `min_level`, `find_ingredients` ("Missing: ..."), fuel quote; `GS:4177-4240` spends the season |

**Fix**
1. Return `err("missing_ingredients", ...)` unless every ingredient is present in the needed quantity times batch. Decrement stacks by quantity.
2. Add the `min_level` check, success roll and season cost.
3. Reject any id that is not a recipe.

### P0-3. The world's authored history is deleted after one year [LIVE]

**Repro.** Observer run, seed 11:

| Date | Events dated before 1200 | All events |
|---|---:|---:|
| Y1200, all four seasons | 1,010 | 1,173 |
| Y1201 S0 | **156** | 343 |
| Y1220 | 108 | - |

| | Evidence |
|---|---|
| v2 prune | `v2/crates/sim-world/src/pruning/events_auctions.rs:53-69`: the only protections are "involves the player" and `news == true` |
| v2 writer | `S/worldgen_history.rs:710` marks only tier 2+ or famous events as news; :713-714 writes `authored: true`, which the prune never reads |
| v1 | `V1/world/world_ticker_pruning.gd:385-395` and :403-426 protect chronicle, authored, secret, biography, divine, and anything with a `tier` or `id` |

**Fix.** Port v1's predicate and call it before `to_remove.push(eid)` at `events_auctions.rs:66`. Also port v1's protection for watched entities and active arcs (`prune_old_events`, `world_ticker_pruning.gd:1684+`). Test: after 40 seasons, every event with `data.authored == true` still exists.

### P0-4. The "35/35" soak evidence is stale and wrong for the current build [LIVE]

`production/qa/v2-cutover-qualification.md:16` claims 35/35 checks in four modes, with `full_6000` at 8.468 s and 38.0x faster. I ran the current release build for 800 seasons with ratings off:

| Seed | Checks passed | ms/season |
|---|---|---:|
| 11 | **30/35** | 41.6 |
| 37 | **31/35** | 46.4 |
| 71 | **30/35** | 41.9 |

- These scores describe the **working tree**, not provably the commit: the uncommitted edits touch population and cast cadence, which feed the failing checks. Treat timings as indicative.
- All three fail `pass_all_cast_pacing`, `pass_band`, `pass_per_50y_band_12_28` and `pass_target_band`. Seeds 11 and 71 also fail `pass_watched_cast_pacing`.
- 800 seasons now take about 33-37 s **with ratings off**, against the 8.5 s claimed for the heavier `full_6000` mode. The 38.0x figure does not describe this build. (Seeds 37 and 71 ran side by side; an earlier run on a busy machine took about twice as long.)
- The four retained files, `production/qa/evidence/v1-vs-v2/perf/soak_800_{off,compact,live_2400,full_6000}.json`, predate the current metrics code. They hold the old fabricated `pool_min_cover` of 2.06, a `gzip_est` that is 0.9 x the TTD2 size, no VI or pacing fields, and the same ratings digest for `live_2400` and `full_6000`.
- **In fairness:** v1's own reference, `reports/rebench_w10_clean_800s.json`, is not 35/35 either. It fails distinct kinds and HT turnover.

**Fix**
1. Withdraw the 35/35 and 38x claims from the qualification document.
2. Re-run all four modes and store build hash, git SHA and timestamp in each JSON.
3. Fix the pacing and band failures in the simulation, not in the thresholds. The uncommitted edits may already be doing this, so re-measure once they land.

### P0-5. The soak writes its own Vietnamese, then checks for Vietnamese [TRACE]

`S/soak_runner_metrics.rs:454-470` (`localize_category_vi`) returns `"{fallback_en} · {tag} (năm {year}, mùa {season})"`: the English sentence with a Vietnamese suffix. It is used at `soak_runner_metrics.rs:412` and `S/soak_runner.rs:402`. `check_prose_hygiene_vi` (`soak_runner_metrics.rs:285-352`) needs only one line with a diacritic (`.any()` at :304). The authored history already contains real Vietnamese, so the check cannot fail for missing translations.

It hides real gaps in the game:
- `v2/crates/sim-world/src/sects/wars.rs:378-383` and :424-428 write war news with an English `text` only.
- `wars.rs:299` puts Vietnamese ("diệt vong.") in that same `text` field.
- `v2/crates/sim-story/src/agency/dynamic_ages_ruins.rs:205-222` logs machine keys.

v1's check, `tools/qa/phase4_gate2_soak.gd:8267-8282`, requires entropy, top-10 share, duplicates, language switch, hygiene and grammar.

**Fix**
1. Delete `localize_category_vi`. Feed the soak only the text a player would see.
2. Give every news writer `text_en` and `text_vi`.
3. Require **every** generated VI line to pass, and exclude authored rows from the corpus.

---

## P1: news and storyteller

### P1-1. Raw machine keys in the news feed [LIVE]

After 80 seasons, **495 of 1,670 news rows (about 30%)** read like `coloc_bond:p491:p4859` or `coloc_lethal:p1374:p1656`.

- v2 `v2/crates/sim-story/src/agency/colocation.rs:156` builds the key; :169 stores it as `text`; :182-185 pushes it as `text_markup`.
- Also `dynamic_ages_ruins.rs:58` (`ruin_formed:...`) and `dynamic_ages.rs:617, 647` (`sect_promoted:`, `sect_demoted:`).
- v1 builds sentences with its prose composer.

**Fix.** Compose EN and VI text with names at these four sites and keep the key in `data`. Add a soak check that fails on any news row matching `^[a-z_]+:`; the current hygiene check misses these.

### P1-2. Storyteller presets do nothing and are not saved [LIVE]

- 12 observer seasons with `quiet`, `story` and `everything` end with the **same RNG state**, 10268452599733250985.
- A game saved as `quiet` loads as `story`. The watch list loads empty.
- v2: the setter is `S/actions/observer.rs:101-115`. No code in sim-story or sim-world reads the preset. `S/host_commands.rs:344-400` restores no preset, overrides or watched targets.
- v1: `V1/world/storyteller_rules.gd:197-245` stores the rules and serves `mult()`, read for example at `V1/sects/sect_politics.gd:747, 1082, 2767, 5261-5262`.

**Fix.** Store the rules in `db.world.w_storyteller_rules` so they save with the world. Port `mult(key)` and apply it at each v1 reader. Restore watched targets, pinned replays and the active diagram preset on load. Test: the three presets must diverge.

---

## P1: worldgen

v1's live path is `V1/world/world_builder.gd` (chosen at `GS:437-444`). `world_generator.gd` is only the fallback, so compare against the builder.

### P1-3. Places scattered into the wrong provinces [LIVE]

`S/worldgen.rs:525-530` gives a seat place its own province, then deals every other place **round-robin** across the region's provinces. The right answer is already in `world_provinces.json` under `provinces[].places[].id`. I asked a live game for the province of every place with an authored province and compared names:

| | Correct | Wrong |
|---|---:|---:|
| Seat places | 177 | 0 |
| Other places | 10 | **1,303** |

Each place then takes its qi shares from that wrong province (`worldgen.rs:531-542`), which decides herb and ore sites and which province `fund_building` targets. The authored `qi` on each place is ignored. v1 copies the authored fields (`world_builder.gd:186-226`).

**Fix.** Build `place_id -> province` from `provinces[].places[]`, with seats as fallback. Read `qi`, `territory`, `river` and `coast` from the place record. Test: all 1,490 authored pairs match.

### P1-4. Authored routes ignored [TRACE + DATA]

`world_continent.json` has 670 named routes with km and kind. v2 has no reader for them. `S/worldgen.rs:676-733` links only neighbouring province seats, by straight line, all as "road". Only 177 provinces have a seat place, so other places get no links. v1 links both ways from the authored routes: `world_builder.gd:229-248`.

**Fix.** Ingest `routes` in sim-data and port `_link`, keeping the shortest trip. Then delete `wire_place_links_from_provinces`.

### P1-5. Character creation choices ignored [TRACE]

- `S/worldgen.rs:1052-1056` recognises only the five element ids. The title screen offers `balanced`, `dual_earth_wood` and `single_metal` (`S/views/lifecycle.rs:159-169`, confirmed in live `title_state` output), so **every offered root becomes wood 55, water 50**.
- `origin_cong_phap_tier` (:1067) has no reader, so the origin's starting technique is never granted.
- The start is the first city, town or market in the list (:1044-1048).
- v1 `GS:535-575`: rolls or customises the character with gender, purities and variants, grants the edge perk, chooses the start, teaches a starter diagram and gives starting items.

**Fix.** Map the three title ids to real root sets now and return an error for unknown ids. Then port `CharacterFactory.roll_player/custom_player`, `_choose_start` and `_teach_starter_diagram`.

### P1-6. Invented starting politics and hollow ordinary NPCs [TRACE]

- `S/worldgen.rs:1159-1171` creates generic arcs (`arc_init_...`) between NPCs paired by list position. :1174-1188 starts two "conquest" wars with random war scores. The project rule is that the start is authored and the same every game.
- Ordinary people (`worldgen.rs:833-932`) come from formulas, with no techniques, tree or items. v1 `world_builder.gd:1028+` fills to per-realm targets and sect capacity and uses the build generator.

**Fix.** Remove both seeding blocks and take starting wars from `world_history.json`. Port `_step_random_fill`.

### P1-26. Lost legendary relics given to arbitrary NPCs [TRACE + DATA]

`S/worldgen_history.rs:593-605` looks for a holder, then a numeric `place`, then takes `fallback_holders[idx]`: whoever sits at the relic's list position in a fallback NPC list. **12 of the 34 legendary relics reach that fallback. All 12 are `lost`, and all 12 have an authored `slot`, `famous_site` or `tile`** (for example `tram_sa_kich`, `thiet_ma_phu`, `soc_khi`). v1 gives relics only to living authored holders with status `held` (`world_builder.gd:1494-1552`) and places lost ones by slot, place, famous site, then nearest tile (:1555+, :1777-1812).

**Fix.** Port `_resolve_legendary_place` and delete `fallback_holders`. Test: no relic with status `lost` has a person as owner.

---

## P1: turn verbs and actions

### P1-7. Teleport is free and instant [LIVE]

`l30` to `l32`: balance 30 to 30, same season. v2 `S/actions/world_misc.rs:509-540`. v1 `GS:3352-3370` charges a share of the realm's LT budget by distance and spends `jump_seasons`; :3376-3467 handles beasts, companions and arrival events.

**Fix.** Port the fee formula, pay through the ledger with the burn split, add the season cost, and call the same arrival function as travel.

### P1-8. Repeating a turn verb does the work once [LIVE]

Mission with `count: 8` goes 65 to **99 LT**; eight single missions go 65 to **169 LT**. v2 `S/host_commands.rs:168-186, 200-208, 236-248` runs the work before the season loop. The mission also has no presence check, while v1 `GS:2454-2475` requires the sect HQ or a place with bounties.

**Fix.** Move the work call inside the loop, stop on a blocker or failure, and port the location check.

### P1-9. Explore reaches the whole world and gives no loot [LIVE]

From the start city, explore uncovered two traces that are not local to it. v2 `S/ticker/turn_verbs.rs:132-153` rolls 15% per secret over the whole list, then returns early. v1 `GS:2562-2637` pays LT from the local stash through the ledger and rolls materials, lost items, herbs, rumours, sealed realms and events.

**Fix.** Filter secrets to the player's place or tile, port the loot steps, draw from the stash, and remove the early return.

### P1-10. Multi-season jobs do nothing [LIVE]

`multi_begin 'banana'` and four `multi_step` calls return "completed multi-season job (4/4)". No season, cost or reward. v2 `S/actions/refining.rs:773-849`. v1 `V1/session/session_multi_runner.gd:284-330` supports only `closed_door`, `retreat_until_ripe` and `seal_phu_bao`, rejects anything else, and calls `talismans.begin_sealing`.

**Fix.** Reject unknown kinds and port the three real ones. Each step must advance a season and finish by producing the item.

### P1-11. Abode, building and sect-lever actions without rules [LIVE]

| Action | What happened | v2 | v1 |
|---|---|---|---|
| `open_abode "7,7"` | 1,145 to 1,045 LT; home, density and grade unchanged | `S/actions/abode_beasts.rs:292-312` | `GS:3561-3640` |
| `fund_building "banana"` | "funded building 'banana' Lv.1", 50 LT taken; also charges with no province | `abode_beasts.rs:413-478` | `GS:1430-1475` |
| `build_work sect_array` x3 | All accepted in one season; duplicates **stack** the cultivation bonus | `abode_beasts.rs:383-411`, `S/ticker/helpers.rs:227-243` | `GS:3496-3510` |
| `demand_tribute` on a non-vassal | 100 LT per click into the player's sect, no limit | `world_misc.rs:464-489` | `GS:12424-12438`, `V1/sects/sect_politics.gd:7365` |
| `petition_thien_xu` x60 | +2 standing every time, no cooldown | `world_misc.rs:452-463` | `V1/sects/sect_politics.gd:7677-7740`: needs a great-sect target with enough Compact breach and no war or truce |

**Fix.** Validate the target before charging. Store works as `{id: level}` with the authored max level, materials and build seasons. Require a real vassal tie and limit tribute and petitions to once per period (`last_petition_season` is already written at :460 but never read).

### P1-12. Nurture is a free tier ladder [LIVE]

100 free calls in Season 0 raise a tier 1 artifact to tier 5 (value 250 to 610). v2 `S/actions/refining.rs:576-609`. In v1 `nurture` is only an alias for natal attunement, which costs a season (`GS:7575-7607`). **Fix.** Route `nurture` to `op_attune_natal`, and give that (:558-574) the season cost and kind check.

### P1-13. One artifact in every slot [LIVE]

The same item was accepted in `weapon`, `banana` and `ring`. v2 `S/actions/turn_cult.rs:32-72`. v1 `GS:7535-7567` refuses "Already equipped" and derives the slot from the item. **Fix.** Derive the slot from the template, reject unknown slots, and unequip from any other slot first.

### P1-14. Unvalidated IDs [LIVE]

- `learn_sect_diagram "banana"` succeeds, twice, free: `world_misc.rs:422-437`. v1 `GS:7945-7984` checks sect list, rank, realm, skill and contribution.
- `buy_sect_starter_companion` accepts `artifact_blueprint` for 50 LT: `world_misc.rs:375-421`. v1 `V1/economy/market.gd:2523-2560` allows only an egg or brood, once per life, with standing, cargo and a real price.

**Fix.** Port both guard lists. Add one table-driven test that sends "banana" to every id-taking action and expects an error.

### P1-15. God-mode tribulation gives points with no fight [LIVE]

Trigger, then `choose_tribulation_reward "banana"`: accepted, +1 tree point. The trigger also adds a point, and `S/ticker/helpers.rs:557-570` later queues another reward. v2 `S/actions/turn_cult.rs:665-687`, `S/god_mode/ops_npc.rs:418-421` (`pending_tribulation_boss` has no reader). v1 runs the fight at `GS:8899+` and accepts a claim only from the offer at :8895.

**Fix.** Make the trigger start the real tribulation. Create a reward only on a win, and accept only an offered choice.

### P1-16. Black market dead, with theft behind it [LIVE + TRACE]

- **Dead [LIVE]:** no place has kind `black_market`, so `is_at_black_market` (`world_misc.rs:815-823`) is always false. v1 uses hub ids from `economy.json` (`V1/economy/market.gd:2636-2680`).
- **Unsafe once opened [TRACE]:** `world_misc.rs:193-219` takes `lot_id = i<N>` for **any item from any owner**, at a price the caller sets (floor 20 LT). v1 `market.gd:3093-3224` sells only generated lots at the lot's price.

**Fix.** Do both together. Port the hubs and lot generation, then look up lot and price in `shadow_lots` only. Opening the hub without the second fix creates a P0.

### P1-17. Actions that write state nothing reads [TRACE]

| Action | v2 | Effect lost | v1 |
|---|---|---|---|
| `set_beast_active` | `S/actions/economy.rs:678` writes `extras.active_in_combat`; the reader uses the typed field (`sim-rules/src/character/beasts.rs:128`) | Toggle does nothing | `GS:6426-6473` |
| `raise_diagram` | `S/actions/observer.rs:207-265` | Costs 50 x level LT; fights never see the level | `GS:7915-7938` |
| `set_art_guard` | `observer.rs:267-283` | Guard rules never apply | `GS:8126-8160` |
| `set_talisman_guard` | `S/actions/refining.rs:692-717` | Same | `GS:5294-5330` |
| God `force_rebellion`, `set_vassal_loyalty` | `S/god_mode/ops_world.rs:478, 491` write extras; typed fields are used | No rebellion, no loyalty change | `V1/sects/sect_politics.gd:2056, 2173` |
| Tournament entry | `world_misc.rs:706-737` | Entry does nothing | `V1/world/evergreen_world_cycles.gd:2470` |
| `quest_ask_work` | `world_misc.rs:738-777` | Never yields a quest | `GS:11495-11496` |
| `blink` | `world_misc.rs:493-508`: `blink_mark` is never granted | Always refused | `GS:4153-4172` |
| Abode sleep | `S/actions/abode_beasts.rs:377`: `dormant_works` is never written | Always refused | `GS:3956` |
| Prep choice | `world_misc.rs:356`: `prep_unlocked:*` is never written | Always locked | `GS:5825` |

**Fix.** Write the typed field where one exists; otherwise wire the reader or remove the action. Add a CI check that lists `extras` keys with a writer and no reader. Further write-only keys are in the P2 list.

### P1-18. Unlimited value from upgrades and items [TRACE]

- **Tier raise** (`S/actions/economy.rs:514-544`): flat 100 LT, always succeeds, no maximum tier. v1 `V1/crafting/refinery.gd:2011-2149` has maximum tier, realm, skill, materials and odds.
- **Talismans** (`economy.rs:465-512`): slots any known talisman without owning one, and fights use it (`S/fight_compile.rs:516`). v1 `GS:5222`.
- **Beast cores** (`abode_beasts.rs:856-889`): accepts any item and adds `15 x qty` cultivation, with `qty` supplied by the caller and not capped to the stack. v1 `V1/character/beast_keeper.gd:226-311`. This would be a P0 if it reproduces; I had no owned beast to run it.
- **Herbs** (`economy.rs:546-578`): planting needs no seed, cost or plot limit. v1 `V1/crafting/herb_field.gd:121`.

**Fix.** Port each v1 guard. Cap `qty` to the stack first; it is a one-line change.

### P1-19. Sect shop mints anything [TRACE]

`S/actions/sects.rs:179-247` creates a "misc" item from any string, in any quantity, with no stock, rank or HQ check. Contribution was the only thing that stopped my live attempts. `sects.rs:249-265` does not validate manual ids. v1 `GS:12118-12262` uses a rotating treasury and a pavilion catalogue.

**Fix.** Port the treasury slots and catalogue, and delete the "misc" fallback.

### P1-20. Ruin scavenging from anywhere [TRACE]

`world_misc.rs:674-705` checks that the target is a ruin, not that the player is there. It takes no season and has no limit. v1 `GS:3881-3925` says "must be at the ancient ruin". **Fix.** Compare `location_id`, spend the season, and mark the ruin as searched.

### P1-21. Succession accepts a stranger [TRACE]

`S/actions/story.rs:611-633` does check that the life is over, but then accepts **any living person** as `heir_id`. An unknown id is silently replaced by the eldest child, or failing that by the first living person in the world. There is no karma cost. v1 `V1/session/session_succession.gd:767-795` requires Continue mode, the succession state, a listed heir and karma. I could not reach a player death in the live test. **Fix.** Port the mode, heir-list and karma checks, and return an error for an unlisted heir. With no heir, offer v1's rebirth path.

---

## P1: ratings and soak

### P1-22. Live NPC ratings are invented [TRACE]

`S/ticker/gd_bridge.rs:182-300` samples at most **two** fighters per batch and builds each from `4 x multiplier x vitality`, not from the person's build. The real compiler, `compile_person_profile_with_env` in `S/fight_compile.rs`, is not used. v1 rates the compiled sheet (`GS:670-672`).

**Fix.** Use the real compiler and restore v1's sample size and panel choice.

### P1-23. Soak ratings are synthetic [TRACE]

The runner's comment says "Rate REAL living `WorldDb` fighters" (`S/soak_runner.rs:421`). The people are real, but the profiles are not.

- `S/soak_runner_ratings.rs:96-119` computes each profile from realm, stage, talent and the **number** of techniques and tree nodes. Which techniques, items or nodes they have makes no difference.
- `soak_runner.rs:296-297` caps the sample at 240. A 2,400 and a 6,000 budget therefore rate the same people, which fits the identical digests in P0-4.
- `soak_runner.rs:425` uses `let Ok`, so an error skips the batch without failing a check.
- The separate `run_cast_ratings` path (`soak_runner_ratings.rs:246-296`) is cruder: everyone in a realm and stage gets the same profile.

**Fix.** Compile real profiles with `compile_person_profile_with_env`, scale the sample with the budget, and fail the run on any error.

### P1-24. Checks weaker than v1 [TRACE]

v1 lines are in `tools/qa/phase4_gate2_soak.gd`. v2 lines are in `S/soak_runner.rs` (R) and `S/soak_runner_metrics.rs` (M).

| Check | v1 | v2 now |
|---|---|---|
| Prose EN and VI | :8267-8282, six tests | Hygiene only (M:272-302, R:677-678) |
| Macro floor | :5051, at least 8 | More than 0 (R:664-665) |
| Entropy | :1357, evenness and at least 250 stems | No stem floor (M:231-269) |
| Series | :3914, at least 200 points | Missing series passes as 0 (M:120-131, R:586) |
| Memories and kinds | :3686-3689, median **and** mean | Mean only (M:153-180) |
| Arc timeout | - | Missing data returns 0.0 and passes (M:133-151) |
| Pool cover | - | A drained pool returns 0.0 and is **skipped** (R:334) |
| War repeat | :5000-5055, per sect pair | Exact text match (M:417) |
| Pacing | :7946-8012 | 28-year window, living cast only (M:185-229) |
| Relationships | :8511-8520, eight categories | One combined mask (M:472-510) |
| Load time | measured | Defaults to 0.0 and passes (R:550, 662) |
| Era cadence | :3956 | One era per 260 seasons, none needed under 240 (R:581-582) |
| War ended in top 50 | :8425, tied to the Y1350 headlines | Any war ending at any time (M:421-424) |
| Audit | - | Only every 20 seasons (R:326) |
| Bands | :8295-8366 | One 12-28 band stands in for three checks (R:602-611) |

**Fix.** Restore v1's numbers. Make every metric an `Option` where `None` fails. Change R:334 so a drained pool counts as 0 cover.

### P1-25. The soak cannot fail [LIVE + TRACE]

- [LIVE] All three failing runs printed `"ok": true` and exited 0.
- `v2/edge/sim-cli/src/soak_cmd.rs:148, 178` hard-codes `ok`. Line :114 drops seeds that **panicked** (`unwrap_or_else(|_| Vec::new())`).
- :140-143 computes p99 over per-seed means, which is not a season p99. With one seed it prints p99 = mean (41.634 for both).
- `v2/crates/sim-session/tests/soak_35_checks.rs:80` runs 12 seasons, and :101-106 asserts only a handful of the 35 checks.

**Fix.** Set `ok` to "all checks passed and no seed lost" and exit 1 otherwise. Report panics by seed. Pool the season samples for p99. Assert `pass_all` in a nightly 800-season test.

### What the soak does honestly

- The TTD2 save size is a real encode, and `gzip` means stored bytes, as in v1.
- v2 requires both EN and VI for entropy, duplicates and top-10 share, which is stricter than v1.
- The current code reports its own 30-31/35 truthfully per check. The false claims are in the retained files, the document and the `ok` flag.

---

## P2 findings

- **Fallen sects:** the 11 fallen sects go into a ledger (`S/worldgen_history.rs:757-768`), not sect records as in v1 (`world_builder.gd:318-342`). Live `sect_count` is 50.
- **Unknown event choice falls back to option 0:** `S/actions/story.rs:273-293`. `choose_mercy` treats anything except "spare" as refusal.
- **Barter:** charges `qty x 10` LT and gives one item (`world_misc.rs:64-139`).
- **`pay_from_local_market_or_mint`** mints LT when the pool is short (`world_misc.rs:857-885`).
- **Errands:** kind not validated (`sects.rs:305-340`).
- **Take residence:** no realm or ownership check, and home is not set (`abode_beasts.rs:340-354`; v1 `GS:3983-4060`).
- **Travel:** straight-line distance, no encounters or companions (`S/ticker/turn_verbs.rs:10-88`; v1 `GS:2721-2860`). Multi-season travel itself is a real job.
- **S9 traits:** covers only the first 48 people (`S/ticker/gd_bridge.rs:233-300`). S10b always reports `births: 0` (`S/ticker/mod.rs`).
- **Replay:** an unknown fight id returns the last fight.
- **`trigger_event`:** an unknown id still succeeds.
- **More write-only keys:** `advisor_prep_preset`, `combat_belt_pill`, `si_chosen_tag`, `tracked_set_rumor`, `breed_target`, `stone_substitute`, `plant_plan`, `co_residing`, `custom_name`, `masterwork_art`, `tempered`, `public_access`, `last_trib_reward`, `famous_lore`, `veteran_since_year`, `evergreen_champion`.

- **History ties:** a second tie kind between the same pair is dropped (`hydrate_history_ties`, `S/worldgen_history.rs`).
- **Breakthrough:** no season cost and mild failure compared with v1 (`GS:8472-8674`).
- **`promote_cmd`:** a `target_id` promotes any person (`S/actions/sects.rs`).
- **`draw_talisman`:** no pattern, material or realm check, and it fails silently (`S/ticker/turn_verbs.rs:309-388`; v1 `GS:4912-4971`).
- **`learn_manual`:** the manual is not consumed.
- **`run_soak`:** this library function uses `GameData::empty()` (`S/soak_runner.rs:221-222`). Nothing calls it, so delete it.

## Speculative (not proven, do not schedule)

- `quiet` produced 581 events against 580 for the other presets with the same RNG state. Cause unknown.
- Custom forge at tier 5 in any realm, sealing cancelled with no refund, a zero down payment on great projects, and `possess_npc` outside the sandbox: seen in code, not compared fully with v1.

## Checked and sound

- World counts: 705 provinces, 1,494 places, 50 sects, 5,050 living people, 1,011 history events with Vietnamese text, 533 items, ledger gap 0.
- All 32 ticker hooks are called in order, and the event engine is installed (`S/host.rs:130`).
- `load_from_slot` returning `host_storage_required` is by design: the host reads the bytes.
- `forced_cycles`, `forced_arc_family`, `relic_lure`, `blessed_bloodline`, `land_density`, `active_errand` and `slotted_talismans` are all read.

## Suggested order

1. **P0-1, P0-2, P1-12, P1-18:** the economy means nothing until these close.
2. **P0-3, P1-3, P1-4, P1-26:** they corrupt every new world, and saves made now keep the damage.
3. **P0-4, P0-5, P1-24, P1-25:** make the soak able to fail before trusting it on later fixes.
4. **P1-1, P1-2, P1-5:** the most visible to a player.
5. The remaining actions, with the "banana" test and the write-only key check first so they cannot return.

## Reproduce

Soak:

```bash
v2/target/release/sim-cli.exe soak --data-dir assets/data --seeds 1 --seasons 800 --seed 11 --ratings off --out NUL
```

Actions: start `sim-cli.exe post` (absolute path) and send one JSON object per line.

1. `load_game_data_files` with every `assets/data/**/*.json` except `l10n`.
2. `new_game` with seed "11", name, `origin_id`, `root_id`, `observer_start`, `storyteller_preset`.
3. The action, in this envelope:

```json
{"kind":"command","command":{"kind":"..."},"locale":null}
{"kind":"view","view":{"kind":"..."},"locale":null}
```

Province count (P1-3): for each id in `world_provinces.json` `provinces[].places[].id`, request `place_detail` for `l<id>`, then `province_detail` for its `province_id`, and compare the province name.
