# R2-03: Combat, tribulation, items and ratings (verification of Wave 8 `F3`)

- **Auditor:** Round 2 Adversarial Hunter R2-03 (Opus 5.6, high). Read-only.
- **Baseline:** `57d19570b` plus the uncommitted working tree, 2026-12-24. Another agent may edit the tree later, so line numbers can drift; function names are given too.
- **Reference:** v1 at `my-game-oracle/src/` (not modified).
- **Checked against:** `C02_opus_high_combat_dao_rules.md` and `H02_combat_trib_ratings.md`.

## 1. Verdict

**`F3` is not complete.** Most of the fight-build rewrite and the item guards are right, but 7 P0 and 17 P1 problems remain. Three of the P0s break the main path of play, and one empties the opposition:

1. The only breakthrough button in the UI always returns an error (N1).
2. Dying in a tribulation does not end the life: succession and endings refuse, and the dead player can keep acting (N2).
3. Ascension cannot be started from anywhere (N3).
4. In a new v2 game no NPC has a technique, a Đạo Đồ node or equipped gear. All 5,006 people fight with the same three default arts, and the player starts with five of seven talents at 0 (N24).

### How each finding was proven

| Label | Meaning |
|---|---|
| RUNTIME (x) | Reproduced with probe `x` in the appendix, a scratch crate outside the repo |
| TRACE | Both sides read, with `file:line` |
| ABSENCE | A search of `v2/crates` found no implementation |
| SPECULATIVE | Possible, not proven; do not schedule work on it alone |

Limits: the repo's own test suite, the UI and full v1 were not run. Probes a to p use small hand-made worlds; q, r and s use a real `NewGame` world (seed 7), as does t. `ticker/helpers.rs` was read only where a finding cites it. In probes `d` and `f`, `roll=0.000` comes from my setup: the fourth argument of `install_world_state` is a raw RNG register, and I passed a small number. It is not game behaviour. The repo test `breakthrough_runs_real_tribulation_and_materializes_reward` passes `42` the same way, so its 0.1% roll probably passes for the same reason.

Path shorthand: `SS` = `v2/crates/sim-session/src`, `SC` = `v2/crates/sim-combat/src`, `GS` = v1 `src/gameplay/session/game_session.gd`, `FC` = v1 `src/gameplay/combat/fight/fighter_compiler.gd`.

## 2. P0 findings

### N1. The "Attempt Breakthrough" button can never work (new)

- **Proof, RUNTIME (d):** `ERR talisman_requires_pill`.
- **v2:** `v2/apps/web/src/ui/windows/tribulation/route.tsx:343-347` always sends `pill_item_id: null, use_talisman: true`. It is the only sender of `attempt_breakthrough` in the web app. `SS/actions/turn_cult.rs:549-555` refuses a talisman without a pill.
- **v1:** `GS:8472-8524` picks the best matching pill itself and silently ignores the talisman when the attempt is not a pill attempt (`talisman = is_pill and want_tal and talisman_available()`).
- **Fix:**
  1. In `attempt_breakthrough`, replace the three talisman errors with v1's rule: use it only if it is a pill attempt, one is owned, and it has not been used on this step.
  2. When `pill_item_id` is `None`, choose the best owned pill whose template equals the next realm's `item_tag`. Add an explicit "bare" flag to the command for a deliberate bare attempt.
  3. Web side (owner of R2_09): offer the pill choice and the talisman toggle.
  4. Test the exact payload the UI sends.

### N2. A tribulation death does not end the life, and the dead player can still act (new)

- **Proof, RUNTIME (e, p):** after death, `life_over=false`; `end_playthrough` returns `no_succession_waiting`; `succeed_life` returns `life_not_over`; `finalize_sandbox_death` returns `not_sandbox`. Another breakthrough attempt and `meditate_heart_demon` are both accepted for the dead player. Detaching to observer and possessing an NPC still work (p), so those are the only ways out.
- **v2:** `SS/actions/turn_cult_trib.rs:102-114` sets `alive=false` directly and nothing else. `life_over` is set only by old age (`SS/ticker/helpers.rs:465-468`) and by the sandbox finaliser (`SS/lifecycle.rs:243`). The gates are `SS/actions/story.rs:660`, `SS/actions/world_misc.rs:142` and `SS/lifecycle.rs:177`. `resolve_person_id` (`SS/views/mod.rs:383-400`) does not check `alive`.
- **v1:** `GS:11502` `_end_life(cause, killer, cause_key)`, plus a `player_tribulation_failed` event.
- **Fix:** add one `end_player_life(session, db, pid, cause, killer, cause_key)` helper used by old age, tribulation, Ascension and breakthrough backlash. It calls `db.set_person_alive(pid, false)`, sets `life_over` and `epitaph`, records the death year and logs the event. Name the boss, not its id. In `handle_wave3_command`, refuse player actions while the player is dead, apart from succession, ending and view commands.

### N3. Ascension is still unreachable (C02 A12, H02 P0-09)

- **Proof, ABSENCE:** `attempt_ascension` exists only at `SS/actions/turn_cult.rs:677` and `SS/actions/turn_cult_trib.rs:163`. There is no `Command` variant, dispatch arm, `host_commands.rs` arm or UI call. `tests/action_vectors_oracle.rs:314` maps the v1 vector to `AttemptBreakthrough`, which hides the gap.
- **Also wrong once it is wired (TRACE):** `turn_cult_trib.rs:185-198` only writes `extras.ascended`. The life does not end, so the player could repeat it for unlimited rewards. v1 `GS:9263-9496` ends the life with cause `ascended`, records `player_ascended`, escrows rewards in Continue mode, supports the sanctuary multiplier and fee, and completes without a fight when tribulations are disabled.
- **Fix:** add `Command::AttemptAscension` to `sim-api`, route it in `SS/actions/mod.rs` (`dispatch_domain_command` then carries it, so `host_commands.rs` needs no arm), regenerate the TS bindings, and add a UI button at Lv 110. Block it while an event or reward is pending. On success call the N2 helper with `ascended`; escrow the rewards instead of setting `pending_tribulation_reward`. Point the oracle vector at the new command.

### N4. 8 of the 47 character stats still never reach a fight (C02 F1, H02 P0-01)

- **Proof, RUNTIME (a):** an artifact with +80 in each stat gives the same `n_body` (1.333) and `n_qi` (0.5) as one without. Dropped: `khi_huyet_pct`, `linh_luc_pct`, `defense_pct`, `than_thuc_pct`, `ward_efficiency_pct`, `body_shield_pct`, `stack_effect_pct`, `stack_duration_pct`.
- **v2:** `SS/views/fight_companions.rs:496-516` reads both sections with `as_map`. In `combat_engine.json`, `passive` is an object of 39 keys but `static` is a **list** of 8, so the list is skipped.
- **v1:** `fighter_compiler_fast.gd:124-139` loops over the array.
- **Effect:** health, linh lực, defence and ward bonuses from gear, Đạo Đồ, Ways and traits do nothing in fights, tribulations or ratings. The only trace is `khi_huyet_pct` in ward block (`fight_compile.rs:359`).
- **Fix:** read `static` with `as_list`. Assert that `character_mod_keys(gd).len() == 47` and that a `khi_huyet_pct` affix raises the compiled `n_body`. The current test (`wave7a1_combat_trib_dao.rs`, `evade_pct`) covers only a passive key. After the fix, recheck that no static stat is applied twice: `n_body` and `n_qi` are correctly emitted before these lines.

### N5. Breakthrough failure is still invented, and attempts cost no time (C02 A2, H02 P0-09)

- **Proof, RUNTIME (k) and TRACE:** one failure gave tu vi ×0.85, tâm ma +8, vitality -0.15, no backlash at tâm ma 94, and the season did not advance.

| Penalty | v2 `turn_cult.rs:654-667` | Data and v1 (`cultivation_realms.json:199-204`, `cultivation_rules.gd:593-703`) |
|---|---|---|
| Tu vi | -15% | -30%, reduced by pill overflow |
| Tâm ma | +8 | +15, reduced by overflow, `safe_failure`, protector |
| Vitality | -0.15 | -0.40, floor 0.05 |
| Backlash | none | (tâm ma - đạo tâm/2)% chance; death at tâm ma ≥ 90 |
| Time | none | one season (`GS:8721`) |

- **Fix:** port `resolve_attempt` into `sim-rules` reading every value from data. Roll success first, then backlash, to keep v1's RNG order. Run one season after every attempt. `ActionCtx` cannot step a season, so handle the command in `SS/host_commands.rs`, as `handle_run_turn_verb` does, and call `step_with_observer` after the action. `meditate_heart_demon` needs the same. Send backlash death through the N2 helper.

### N6. `equip_item` allows one item per slot and does nothing for v1 saves (C02 E2)

- **Proof, RUNTIME (c):** equipping `i1` then `i2` in `extra` leaves only `i2`, with two success messages. With an array-shaped `equipped`, both calls say "equipped" and the list stays empty.
- **v2:** `SS/actions/turn_cult.rs:80-86` stores one id per slot name; `unequip_item` (`:96-98`) also needs an object. The fight reader was fixed for arrays, the writers were not.
- **v1:** `GS:7535-7558` appends to a list and calls `EquipSlots.slot_for` (`equip_slots.gd:564-593`), which counts slot capacity and extra slots and refuses when full.
- **Effect:** never more than one extra item or one ring. Imported v1 saves cannot change gear at all. In new v2 games the first `equip_item` creates the object shape.
- **Fix:** use v1's `equipped` list plus an `equip_slots` map everywhere, and convert the object shape on load. Port `slot_for` with its "slot is full" refusal. Unequipping the natal treasure must also break the bond (`GS:7612-7624`).

### N24. A new v2 world has no NPC builds, and the player's talents are 0 (C03 mentioned the ordinary NPCs in one line; still open)

- **Proof, RUNTIME (q, r, s, t)**, `NewGame` with seed 7, 5,006 living people including the player:

| Measured | Result |
|---|---|
| People with equipped gear | 0, still 0 after 8 seasons, though 535 artifacts are owned |
| People with a technique | 1 (the player) |
| People with Đạo Đồ nodes | 1 (the player) |
| Different art sets in the compiled fight builds | 1: `quick+main+big` for everyone |
| Compiled artifact attack above 0 | 0 |
| Player and ordinary people with `n_body` at the 0.25 floor | 3,155 of 3,155 |
| Player's `ngo_tinh`, `can_cot`, `than_hon`, `dao_tam`, `mi_luc` | all 0 |
| People with `dao_tam` 0 or missing | all 5,006 |
| Authored cast whose skills sit only in `extras.authored_skills` | 1,851 of 1,851 |

- **Cause 1, authored cast (TRACE).** `world_history.json` has 1,851 `cast_builds`, all for living people. `apply_cast_build` (`SS/worldgen_history.rs:125-191`) reads the wrong shapes:
  - `main.id`, but the data has `main.tech`, so no technique is added.
  - `tree` as a list, but the data has `{start, targets}`, so no nodes are added.
  - `aux` and `gear` are never read. `skills` goes to `extras.authored_skills`, not the typed `skills` field.
  - `dao_tam` and `mi_luc` are not copied and become 0.
- **Cause 2, ordinary people (TRACE).** `fill_ordinary_population` (`SS/worldgen.rs:329-370`) sets only `khi_van` and `nghi_luc`; the other five talents are 0, which puts `n_body` at the floor. It gives one element root at 60 and no technique, tree or gear.
- **Cause 3, the player (RUNTIME t).** `SS/worldgen_player.rs:322-326` also sets only `khi_van` and `nghi_luc`. v1 passes the chosen or rolled talents into character creation (`GS:541-543`). Zero talents also weaken cultivation speed, divine sense and breakthrough resistance, not just fights.
- **Cause 4, NPC level (TRACE).** Both NPC paths set `level = realm * 4 + stage + 1`. v1 uses `stage_first_level` (`build_generator.gd:1055`). A Hóa Thần NPC is level 18 or 19 in v2.
- **Cause 5 (ABSENCE).** `build_gen::allocate_npc_build` and `apply_cast_build_to_person` have no production caller (R2-05 found the same).
- **v1:** every person goes through `BuildGenerator.create_person` (`build_generator.gd:1034-1188`: techniques, tree, gear, natal treasure, diagram) or `CastBuilds.make` (`world_builder.gd:437-441`).
- **Effect:** practice fights, NPC combat, tribulation companions and live ratings all compare near-identical empty builds. Imported v1 saves keep their real builds, so a test on such a save, for example the `y200_prestate` fixture, cannot show this.
- **Fix:** (1) correct the keys and shapes above, path the tree from `start` to each target, and create the gear items with `equipped` and `equip_slots`. (2) Port `create_person` and call it for ordinary people, newcomers and unauthored cast. (3) Give the player all the talents from character creation, or v1's roll. (4) Set `level` from `stage_first_level`. (5) Add a test on a `NewGame` world: every living cultivator has a main technique, more than one art set exists, and no more than a few are at the `n_body` floor. Worldgen is R2-07's area, so agree on one owner.

## 3. P1 findings

### Fight build

**N7. Companions ignore loyalty, natal bond and injury (H02 P0-04, partly fixed).** RUNTIME (b, m), TRACE.
- `SS/views/fight_companions.rs:68-72, 98-107, 130-151, 195` reads `loyalty`, `is_natal`, `injured_seasons` and `tags` from `extras`, but they are typed fields (`records_entities.rs:440, 474, 484, 591`). Loyalty is therefore always 80, and beasts are never natal or injured.
- A loyalty-0 beast one realm above its owner still fought with `c = 0.84`; the minimum there is 60. Being injured changed nothing.
- `natal_bond_pct` and `combat_dtype` are looked up in `extras`; v1 calculates them (`beast_keeper.gd:1105, 2050`).
- **Fix:** read the typed fields, default loyalty 0. Port both functions and `beast_tags`.

**N8. Insect swarm power is invented and companion effects are missing (H02 P0-04).** TRACE. `fight_companions.rs:220-262` uses `ratio × share × sqrt(pop/40)`; v1 uses `evaluate_swarm_combat_metrics` (`insect_colony_keeper.gd:1596`) with overload limits. The id and kind are also wrong: v1 uses `colony:<id>` and `swarm` (`FC:2617-2642`). No beast-family or insect hook effects are emitted. **Fix:** port `FC:2373-2700`.

**N9. Artifact attack and defence use raw item numbers (new).** TRACE. `SS/views/fight_compile.rs:500-505` sums `it.attack` and `it.defense`. v1 uses `CombatPower.artifact_numbers` (`FC:826-830`, `combat_power.gd:447-550`): natal growth, `artifact_power_pct`, `artifact_attack_pct`, `artifact_defense_pct`, element match, the single-artifact multiplier and capability 1. All of those do nothing in v2 fights. **Fix:** port `_collect_artifact_numbers` and use it for `atk_total`, `def_w` and `def_b`.

**N10. Talismans, Phù Bảo, prep and belt pills are absent (H02 P1-01, C02 F17).** ABSENCE. `F3` stopped slotted talismans being permanent free arts, but nothing replaced them. v1: `FC:2031` (`_compile_talismans_and_prep`), `FC:655` (`compile_combat_belt_pills`), `FC:720` (NPC belts). **Fix:** port these. The engine already has the talisman art fields and `settle_talismans`.

**N11. Diagrams are still a loose list of arts (C02 F18).** TRACE. `fight_compile.rs:408-414` adds them first, so they use up the ordinary art slots. No conditions, feeds, reservation or fuel apply. v1 runs `Diagrams.compile_for` on the compiled profile (`GS:12690`). **Fix:** remove the block and port `compile_for`.

**N12. Other build fields are never emitted (C02 F16, F19; H02 P1-01).** TRACE, ABSENCE. Missing: `counts`, `meters`, `max_companions`, `alt_arts`, art guards and order, prep choices, stored jade art, Si Dao tag, the beast branch (`FC:819, 1410`) and `npc_power_mult` (`FC:840-844`). `set_art_guard` saves a value that only the UI pool reads. **Fix:** port in this order: beast branch, guards and order, `counts`, `npc_power_mult`, then the rest.

**N13. Art slot limits differ (C02 F9, partly fixed).** TRACE. The cap now exists, but overflow arts never move to escape, feint, palm or artifact slots (`FC:220-246`). `fight_compile.rs:395` uses `floori(...).max(0)`; v1 rounds and allows negatives (`FC:903-910`), so capability 17's -1 slot has no effect. **Fix:** port `_try_overflow_art`; use `round` and cap at `max(1, slots + bonus)`.

**N14. `sim-combat` ignores prep choices and the Si Dao tag, and drops some art overrides (H02 P1-05, P1-06).** TRACE. `prep_choices` is loaded (`SC/compiler/constants.rs:306`) but never applied. `unscoped_to_scope` appears only as a field (`SC/compiler/library.rs:128`). `apply_lib_art_overrides` (`SC/compiler/build_finalize.rs:94-214`) ends in `_ => {}`, which drops `buff`, `debuff` and `statuses`. v1: `build_file_compiler.gd:644-651`. **Fix:** implement both steps and return an error for unknown override keys.

### Breakthrough and tribulation

**N15. A pill attempt keeps its pill odds when the realm condition is not met (C02 A6).** RUNTIME (o, f), TRACE. `SS/actions/turn_cult_trib.rs:474-508`:
- Realm 3 to Hóa Thần with `has_insight=false`: chance 0.001 bare, 0.014 with the pill. `insight` falls into `_ => Ok(())`.
- Realm 1 to Kết Đan with no location: 0.004 bare, 0.090 with the pill. `density_min` reads `extras.local_density`, which nothing writes, and defaults to the required value.
- v1 (`GS:8504`): a pill attempt needs `cond.met`. Otherwise the player confirms a bare attempt and keeps the pill. Bare attempts with an unmet condition are allowed in v1 too, so that part is not a defect.
- `tam_ma_max` is the opposite error: v2 refuses even the bare attempt that v1 allows (`GS:8506-8520`), RUNTIME (f).
- **Fix:** check the typed `has_insight`, calculate density from the place, and turn every unmet condition, `tam_ma_max` included, into "bare attempt, needs confirmation, pill not used".

**N16. The bare-attempt counter ignores the real field (C02 A2, A4).** RUNTIME (d). With typed `bare_attempts = 3`, the cap, an attempt was still accepted, and the typed value stayed 3 after success. `turn_cult.rs:528-545, 642, 661-666` uses `extras`. The cap is read from section `breakthrough`; the data has it in `ladder` and works only through the default 3. `talisman_used` is bypassed the same way. **Fix:** use the typed fields and reset all step fields as v1 does (`cultivation_rules.gd:718-738`): `bare_attempts`, `failed_pills`, `talisman_used`, `attempt_log`, `cap_used`, `sun_dao_tam_realm_gained`.

**N17. Tribulation preparation is ignored, and boss draws differ from v1 (C02 A11, H02 P0-08).** TRACE.
- `turn_cult_trib.rs:85-91` leaves talisman stock, Phù Bảo and place tags at their defaults. `settle_talismans` is never called. No diagram or sanctuary effect applies.
- `turn_cult_trib.rs:34` passes `setup_h = 0`; v1 hashes the profile and prep (`tribulation_rules.gd:362`).
- `SC/tribulation_rules.rs:179-181` seeds the draw from `stable_hash("tk_draw:…")` after sorting by id. v1 seeds with the tribulation id itself and keeps file order (`tribulation_rules.gd:459-476`). The same id therefore gives different bosses.
- **Fix:** port `setup_hash`, seed with `from_seed(tribulation_id)`, remove the sort, and fill in the run parameters. Then settle talismans after the run.

**N18. An error after the items are consumed loses them (C02 A10, partly fixed).** TRACE. `turn_cult.rs:585-599` consumes the pill and talisman and advances the RNG. If the tribulation then fails to compile, `:626` returns `Err`. `dispatch_domain_command` (`SS/host_commands.rs:159`) updates the state hash only on `ActionAck`, so the hash is stale too. **Fix:** compile the player and bosses before consuming anything.

**N19. Breakthrough support systems are absent (C02 A9).** ABSENCE. Capabilities 22 and 23, the Great Project pavilion (hardcoded 0.0 at `turn_cult.rs:581`), the Hộ Pháp protector, the talisman keep roll, milestones and world events. v1 `GS:8524-8760`. **Fix:** port after N5.

### Items

**N20. `dao_slip` opens any Way the caller names (C02 D2).** RUNTIME (g). A realm-0 player used a slip carrying one `way_id` to get a glimpse of a different Way. `SS/actions/turn_cult_treasures.rs:451-492` never reads the item's `way_id`, minimum realm, Way cap, requirement or glimpse slot, and it overwrites a waiting glimpse. The first-resonance +1 point is missing. v1 `treasure_effects.gd:138-232`. **Fix:** port `_use_dao_slip`; consume the slip only when the glimpse is taken.

**N21. Three treasures are still wasted or wrong (C02 D1, D2).** RUNTIME (g).
- `abode_vein_core` (`:361-404`) writes `extras.abode_vein_cores`, which nothing reads. It was consumed even though the home place did not exist. v1 appends to the home's `qi.layer3` (`treasure_effects.gd:506-558`).
- `variant_catalyst` (`:310-360`) was consumed at purity 100 for no gain. Derived variants (`bang`, `loi`) should raise their weakest parent, and `hu_khong` has a maximum-elements rule (`:312-396`).
- `add_element` (`:255-309`) picks a random root when no target is given; v1 asks the player. New variants are never rolled.
- **Fix:** port the three v1 functions. Return `needs_element` without consuming.

**N22. Learned manuals lose data (C02 E1, partly fixed).** RUNTIME (j). Template manuals now work. An item with typed `adapted_copy = true` was learned as `false`, because `turn_cult.rs:334-338` reads `extras`. A generated manual outside the templates was learned with no definition, so it gives nothing. v1 `cong_phap.gd:129-156` copies from the item. **Fix:** read the typed field and build the definition from the `ItemRecord` when no template exists.

### Ratings

**N23. Live ratings cover one fighter per year and use a made-up ladder (H02 P0-11, partly fixed).** RUNTIME (h, q), TRACE.
- After five years, 5 of about 60 people were rated, one per year. In a full 5,006-person world, 2 were rated after two years. (Probe h prints one more because `service.rs:195` stores a `~season` marker row in the same table.)
- `SS/ticker/gd_bridge.rs:152` sets `slice_len` to at most 1, and `SS/ticker/mod.rs:408` runs only in Winter. The panel list is sorted by number and cut at 2,400 (`mod.rs:423-424`), so the live path never reaches people past the cut, and the player has no priority.
- `gd_bridge.rs:78-106` measures against five art-less dummy profiles on a ±8 rung ladder. The data has a calibrated ladder (rungs -256 to 416, `rung_div` 32) and 8 probe fights; v2 uses 1 (`:203-210`). Head-to-head fights never run because a batch always has one profile (`:183-194`).
- v1 budgets 60,000 fights each season, half for panels (`combat_rankings.json`). The 2,400 is v2's own constant (`season_batch.rs:14`).
- `cast_ratings.json` (1,895 precomputed ratings) is loaded by `sim-data`, but no code outside that crate reads it, so named characters start unrated.
- `slice_len = 1` may be a deliberate frame-time limit. Even so, at one per year most of a 5,000-person world is never rated by the live path. v1 saves import their ratings; new worlds start with none.
- **Fix:** load the ladder and knobs from `combat_rankings.json`. Rate the player and named cast first, then rotate through everyone without the cut. Raise the slice to a measured time budget, using worker threads.

## 4. P2 findings

- **God mode tribulation (H02 P0-07, partly fixed).** RUNTIME (k). It now runs a real fight. But v1 refuses the embodied player (`god_mode_ops.gd:2608-2617`), while v2 runs it with a non-lethal penalty and can grant rewards. NPC survivors do not advance a realm, NPC deaths skip the normal death path, and the season is fixed at 0, so repeats give the same bosses (`SS/god_mode/ops_npc.rs:458-463, 500-533`).
- **Tribulation preview.** `SS/views/lifecycle.rs:356` shows a constant 50% survival estimate. Boss secrecy itself is fixed.
- **`meditate_heart_demon`** (`turn_cult.rs:681-711`): costs no season, has no safe-place check and no abode bonus (`GS:2367-2401`).
- **`artifact` tribulation reward** gets no attack, defence or affixes (`turn_cult_trib.rs:381-397`). No current boss gives one.
- **Technique slots** (`turn_cult.rs:359-431`): emptying one auxiliary slot clears all of them, and there is no confirmation when a change would end the life (`GS:7656-7681`; C02 E3).
- **`targeted_purity`** does not auto-pick when only one root qualifies.
- **Practice fight:** a dead or unknown opponent is silently replaced with the first living person (`SS/views/fight.rs:215-223`; C02 F21).
- **Weapon element:** `weapon_element_art_override` replaces the base art's `extra_elements` instead of adding to them, and does not check the element name (`fight_companions.rs:533-537`; v1 `FC:329-345`).
- **Side trees:** `side_tree_template` is still `None` (`fight_companions.rs:316, 330`; H02 P1-03).
- **Sect halls, beasts and home bonuses** never reach a fight: `fight_compile.rs:226-253` builds the sheet with `..SheetContext::default()` for those fields (TRACE; C02 C1).
- **`dao_slip` tribulation reward** never stores a `way_id` on the item (`turn_cult_trib.rs`). This matters once N20 reads it.
- **Purity raises** in `turn_cult_treasures.rs` never call `RootState::recompute_derived` (`sim-rules/src/dao/mod.rs:235`), so derived variants stay out of date.
- **`craft_catalyst`** loses its buff, with a success message, when `interaction_buffs` is not an array (`turn_cult_treasures.rs:440-445`).
- **Codex:** `views/lifecycle_codex.rs:127-225` marks every recipe, technique, item, herb and cast entry `seen` from the start. v1 tracks discovery per entry (`codex_store.gd:77-121`).
- **For R2-04:** `way_glimpses_used` is a typed field, but the code uses `extras["way_glimpse_used:..."]` (`actions/dao.rs:596`, `views/dao.rs:567`).
- **Ratings after loading:** fighters are marked `gone` only from in-memory state, so deaths across a load are missed.

**SPECULATIVE:** a pill `quality` stored as `2.0` may read as rank 0 (`turn_cult.rs:520-525`). Interned tag ids may collide because each profile and boss is compiled on its own copy of `Constants`, then fought on the base one (`fight_compile.rs:124`, `turn_cult_trib.rs:62`).

## 5. Status of every earlier finding in scope

### C02

| ID | Status | Note |
|---|---|---|
| F1 | PARTIAL | 39 of 47 stats; N4. New-world NPCs have no build to compile, N24 |
| F2, F3, F5, F6, F7, F8 | FIXED | Slot rules, weapon attack, qi pool, divine sense, stage multiplier, ward objects |
| F4 | FIXED | Formula right; the health % line is lost through N4 |
| F9 | PARTIAL | N13 |
| F10 | PARTIAL | Damage is real; N7, N8 |
| F11, F12, F14, F15 | FIXED | `npc_power_mult` part of F15 open, N12 |
| F13 | PARTIAL | Extra elements, §4 |
| F16, F18, F19 | OPEN | N12, N11 |
| F17 | PARTIAL | Exploit removed, feature absent; N10 |
| F20 | FIXED | Values now read through `capability_param_f64`; the -1 slot is lost in N13 |
| F21 | PARTIAL | §4 |
| A1 | PARTIAL | Lethal, but N2 |
| A2 | PARTIAL | N5, N16 |
| A3 | FIXED | 30/40/61/100 exact; probes gave +31 and +41 including the level point |
| A4 | PARTIAL | N16 |
| A5 | FIXED | The NPC allocator no longer runs on the player |
| A6 | PARTIAL | N15; only `tam_ma_max` is checked, and too strictly |
| A7, A8 | FIXED | Pill tag checked; `pha_canh` owned and consumed. See N1 |
| A9, A11 | OPEN | N19, N17 |
| A10 | PARTIAL | No free realm; N18 |
| A12 | OPEN | N3 |
| A13 | FIXED | Real templates; `artifact` in §4 |
| A14 | PARTIAL | Once a season; §4 |
| A15 | PARTIAL | Buff stacking and the free point fixed; draw order and seed open, N17 |
| B1, B2 | FIXED | Data-driven; perk added after the knee |
| C1 | PARTIAL | Side trees, halls, beasts and home bonuses still missing |
| C2, C3 | NOT VERIFIED | In `ticker/helpers.rs`, outside the R2-03 file list |
| D1 | PARTIAL | N21 |
| D2 | PARTIAL | `dao_tea`, `soul_longevity`, `cleanse_tolerance` right; N20, N21 |
| D3 | FIXED | Limits, guards, `weakest_element`, tu vi steps |
| E1 | PARTIAL | N22 |
| E2 | PARTIAL | Slot type checked, capacity not; N6 |
| E3 | PARTIAL | Root, duplicate, capability and count checks work; rest in §4 |
| E4 | OPEN | Natal bond part checked; N6 |

C02 sections G, H and I (NPC builds, Đạo Đồ, crafting) are outside R2-03.

### H02

| ID | Status | Note |
|---|---|---|
| P0-01 | PARTIAL | N4 |
| P0-02, P0-03 | FIXED | |
| P0-04 | PARTIAL | N7, N8 |
| P0-05 | PARTIAL | Reader fixed, writers not; N6 |
| P0-06 | PARTIAL | N2 |
| P0-07 | PARTIAL | §4 |
| P0-08 | PARTIAL | Wave slots fixed; seed and setup hash open, N17 |
| P0-09 | PARTIAL | N1, N3, N5 |
| P0-10 | FIXED | Matched by each result's own id |
| P0-11 | PARTIAL | Real records now, but empty builds in a new world; N23, N24 |
| P0-12 | PARTIAL | `max_uses` enforced; N20, N21 |
| P0-13 | FIXED | |
| P1-01 | OPEN | N10 to N12 |
| P1-02 | FIXED | Overflow in N13 |
| P1-03 | PARTIAL | §4 |
| P1-04 | FIXED | |
| P1-05, P1-06 | PARTIAL | N14 |
| P1-07 | PARTIAL | `art_elements` fixed; unknown named items not verified |
| P1-08 | PARTIAL | §4 |
| P1-09 | FIXED | |
| P1-10 | PARTIAL | `prev_realm` and `gone` work; no `build_sig`, and `offset` 0.0 and state `ok` are still hardcoded (`service.rs:176-190`) |
| P1-11 | FIXED | |
| P1-12 | PARTIAL | Full art pool; guards do not reach the fight, N12 |

## 6. Suggested order

1. N1, N2, N3 (play is blocked).
2. N24, N4, then N9, N7 and N13; rerun balance checks afterwards, because every fight changes.
3. N5, N15, N16, N18 as one breakthrough change.
4. N6, N22, N20, N21.
5. N10, N11, N12, N14, N17, N8, N19.
6. N23.

**Recurring cause:** typed record fields read through `extras`. A search for `extras.get`, `insert` or `shift_remove` on a typed field name finds N7, N16 and N22, plus a few places to review: `refining_talisman.rs:110, 126` (`modifiers`), `economy_craft.rs:71` (`age`), `worldgen_history.rs:180` (`archetype`) and `world_money.rs:405` (`deserted`). A CI check for this pattern would stop it coming back.

## Appendix: probe source and output

A scratch crate outside the repo with path dependencies on `v2/crates/*` and its own target directory. `Cargo.lock` and `rust-toolchain.toml` were copied from `v2/`. Run: `cargo test --offline --test probe -- --nocapture --test-threads=1`. The probes print results; they do not assert, so "ok" only means they ran.

`Cargo.toml`:

```toml
[package]
name = "r2probe"
version = "0.0.0"
edition = "2024"
[workspace]
[dependencies]
serde_json = "1"
sim-api = { path = "C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-api" }
sim-combat = { path = "C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-combat" }
sim-core = { path = "C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-core" }
sim-data = { path = "C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-data" }
sim-rules = { path = "C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-rules" }
sim-session = { path = "C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-session" }
sim-state = { path = "C:/Users/xphuo/IdeaProjects/my-game/v2/crates/sim-state" }
[profile.dev]
opt-level = 1
debug = false
```

`tests/probe.rs`:

```rust
use std::sync::Arc;
use serde_json::{json, Value};
use sim_api::{Command, Reply, WireRequest};
use sim_core::{IdKey, ItemId, PersonId};
use sim_data::{records_entities::ThienPhuRecord, FsAssetSource, GameData, ItemRecord, PersonRecord};
use sim_session::{views::fight::{person_to_sim_build_full, compile_person_profile, CompileGraphs}, SimHost};
use sim_state::WorldDb;

fn gd() -> Arc<GameData> {
    Arc::new(GameData::load(&FsAssetSource::new("C:/Users/xphuo/IdeaProjects/my-game/assets/data", None)).map_err(|e| e.to_string()).unwrap())
}
fn send(h: &mut SimHost, c: Command) -> Reply {
    let b = serde_json::to_vec(&WireRequest::Command { command: c, locale: Some("en".into()) }).unwrap();
    serde_json::from_slice(&h.post(&b)).unwrap()
}
fn show(r: &Reply) -> String { match r { Reply::Error{error} => format!("ERR {}: {}", error.code, error.message), Reply::ActionAck{action,message,..} => format!("ACK {action}: {message}"), _ => "OTHER".into() } }
fn person(id: u32, realm: i64, stage: i64, level: i64) -> (PersonId, PersonRecord) {
    let pid = PersonId::from_raw(id).unwrap();
    (pid, PersonRecord { id: pid.to_string(), name: format!("P{id}"), alive: true, is_player: id == 1, age: 35.0, realm_index: realm, stage, level, level_peak: level, vitality: 1.0,
        thien_phu: Some(ThienPhuRecord { ngo_tinh: 60.0, can_cot: 60.0, than_hon: 60.0, khi_van: 55.0, dao_tam: 60.0, mi_luc: 50.0, nghi_luc: 50.0 }),
        linh_can: Some(json!({"elements": {"kim": 75.0, "hoa": 40.0}})), tree_points: Some(20), ..PersonRecord::default() })
}
fn item(id: u32, owner: PersonId, kind: &str) -> (ItemId, ItemRecord) {
    let i = ItemId::from_raw(id).unwrap();
    (i, ItemRecord { id: i.to_string(), owner_id: Some(owner.to_string()), kind: Some(kind.into()), qty: Some(1.0), ..ItemRecord::default() })
}
fn host(seed: u64, g: &Arc<GameData>, db: WorldDb) -> SimHost {
    let mut h = SimHost::new(seed); h.attach_game_data(g.clone()); let mut db = db;
    db.ledger.set_player_id_raw(PersonId::from_raw(1));
    h.install_world_state(1200, 0, seed, seed, db, false); h.session_mut().tribulation_enabled = true; h
}
fn treasure(id: u32, o: PersonId, t: &str) -> (ItemId, ItemRecord) { let (i, mut r) = item(id, o, "treasure"); r.template_id = Some(t.into()); r.name=Some(t.into()); (i, r) }

#[test]
fn a_static_mods() {
    let g = gd();
    let base = g.combat_bases.iter().find(|(_, _, b)| b.roles.iter().any(|r| r == "weapon")).map(|(_, k, _)| k.to_string()).unwrap();
    let mut out = vec![];
    let keys = ["khi_huyet_pct","linh_luc_pct","defense_pct","than_thuc_pct","ward_efficiency_pct","body_shield_pct","stack_effect_pct","stack_duration_pct","crit_chance_pct","evade_pct"];
    for with in [false, true] {
        let mut db = WorldDb::new(); let (pid, mut p) = person(1, 2, 0, 60);
        let (iid, mut it) = item(1, pid, "artifact");
        it.base = Some(base.clone()); it.attack = Some(100.0); it.grade = Some(3);
        if with { it.affixes = Some(Value::Array(keys.iter().map(|k| json!({"stat": k, "value": 80.0})).collect())); }
        p.equipped = Some(json!([iid.to_string()]));
        db.upsert_item(iid, it); db.upsert_person(pid, p.clone());
        let b = person_to_sim_build_full(&p, &db, &g, CompileGraphs::default());
        let got: Vec<String> = b["modifiers"].as_array().unwrap().iter().filter_map(|m| m["key"].as_str().map(str::to_owned)).collect();
        let pr = compile_person_profile(&p, &db, &g, CompileGraphs::default()).unwrap();
        out.push((pr.n_body, pr.n_qi, pr.crit));
        println!("affixes={with} emitted keys={got:?} -> n_body={} n_qi={} crit={}", pr.n_body, pr.n_qi, pr.crit);
        if with { for k in keys { println!("  {k}: {}", if got.iter().any(|x| x == k) {"emitted"} else {"DROPPED"}); } }
    }
}
#[test]
fn b_companion_loyalty() {
    let g = gd();
    for (loy, natal, inj) in [(100.0, true, 0), (100.0, false, 0), (0.0, false, 0), (0.0, false, 9)] {
        let mut db = WorldDb::new(); let (pid, p) = person(1, 2, 0, 60); let (bid, mut b) = person(2, 2, 0, 60);
        b.is_beast = true; b.owner_id = Some(pid.to_string()); b.hatched = Some(true); b.active_in_combat = Some(true);
        b.loyalty = Some(loy); b.is_natal = Some(natal); b.injured_seasons = Some(inj);
        db.upsert_person(pid, p.clone()); db.upsert_person(bid, b);
        let v = person_to_sim_build_full(&p, &db, &g, CompileGraphs::default());
        println!("typed loyalty={loy} natal={natal} injured={inj} -> companions={}", v["companions"]);
    }
}
#[test]
fn c_equip() {
    let g = gd();
    for arr in [false, true] {
        let mut db = WorldDb::new(); let (pid, mut p) = person(1, 2, 0, 60);
        p.equipped = Some(if arr { json!([]) } else { json!({}) }); db.upsert_person(pid, p);
        for i in 1..=2 { let (iid, mut it) = item(i, pid, "artifact"); it.name = Some(format!("I{i}")); it.base = g.combat_bases.iter().next().map(|(_, k, _)| k.to_string()); db.upsert_item(iid, it); }
        let mut h = host(3, &g, db);
        for i in ["i1", "i2"] { println!("array={arr} equip {i} extra: {}", show(&send(&mut h, Command::EquipItem { item_id: i.into(), slot: Some("extra".into()) }))); }
        println!("  equipped now = {:?}", h.db().people.get(pid).unwrap().equipped);
    }
}
#[test]
fn d_ui_breakthrough_button_and_failure() {
    let g = gd();
    let mut db = WorldDb::new(); let (pid, mut p) = person(1, 0, 0, 10);
    // Luyen Khi great perfection with a full bar
    p.stage = 12; for s in (0..13).rev() { p.stage = s; p.tu_vi = 1e12; if sim_rules::cultivation::ladder::at_bottleneck(&p, &g) { break; } }
    println!("stage at bottleneck {} {}", p.stage, sim_rules::cultivation::ladder::at_bottleneck(&p, &g));
    p.tu_vi = 1000.0_f64.max(sim_rules::cultivation::ladder::stage_total_cost(&g, 0, p.stage) * 1.0) * 1000.0;
    p.bare_attempts = 3; // typed cap already spent
    db.upsert_person(pid, p);
    let mut h = host(5, &g, db);
    println!("UI payload: {}", show(&send(&mut h, Command::AttemptBreakthrough { pill_item_id: None, use_talisman: true })));
    let b = h.db().people.get(pid).unwrap().clone();
    println!("typed bare_attempts=3, bare attempt: {}", show(&send(&mut h, Command::AttemptBreakthrough { pill_item_id: None, use_talisman: false })));
    let a = h.db().people.get(pid).unwrap();
    println!("tu_vi x{:.3} tam_ma {}->{} vit {}->{} typed bare={} extras={:?} season now={:?}", a.tu_vi / b.tu_vi, b.tam_ma, a.tam_ma, b.vitality, a.vitality, a.bare_attempts, a.extras.get(&"bare_attempts".to_owned()), (h.session().year, h.session().season));
}
#[test]
fn e_trib_death_softlock() {
    let g = gd();
    let mut hit = false;
    let t0 = std::time::Instant::now(); for seed in 1..4000u64 { if t0.elapsed().as_secs() > 50 { println!("time box at seed {seed}"); break; }
        let mut db = WorldDb::new(); let (pid, mut p) = person(1, 2, 3, 80); p.tu_vi = 1e7;
        for s in 0..13 { p.stage = s; if sim_rules::cultivation::ladder::at_bottleneck(&p, &g) { break; } }
        let (hid, he) = person(2, 1, 0, 30);
        db.upsert_person(pid, p); db.upsert_person(hid, he);
        let mut h = host(seed, &g, db);
        let r = send(&mut h, Command::AttemptBreakthrough { pill_item_id: None, use_talisman: false });
        if !h.db().people.get(pid).unwrap().alive {
            hit = true;
            println!("seed {seed}: {}", show(&r));
            println!("alive=false life_over={} epitaph={:?}", h.session().life_over, h.session().epitaph);
            println!("end_playthrough: {}", show(&send(&mut h, Command::EndPlaythrough { retire_peacefully: false })));
            println!("succeed_life: {}", show(&send(&mut h, Command::SucceedLife { heir_id: None })));
            println!("finalize_sandbox: {}", show(&send(&mut h, Command::FinalizeSandboxDeath)));
            let y = h.session().year; let _ = send(&mut h, Command::PassSeason { observer_only: false });
            println!("after PassSeason year {y}->{} s{} life_over={}", h.session().year, h.session().season, h.session().life_over);
            println!("dead man retries: {}", show(&send(&mut h, Command::AttemptBreakthrough { pill_item_id: None, use_talisman: false })));
            println!("dead man meditates: {}", show(&send(&mut h, Command::MeditateHeartDemon)));
            break;
        }
    }
    println!("hit={hit}");
}
#[test]
fn f_hoa_than_gate() {
    let g = gd();
    let mut db = WorldDb::new(); let (pid, mut p) = person(1, 3, 0, 100); p.tu_vi = 1e12; p.has_insight = Some(false);
    for s in 0..13 { p.stage = s; if sim_rules::cultivation::ladder::at_bottleneck(&p, &g) { break; } }
    db.upsert_person(pid, p); let mut h = host(8, &g, db);
    println!("NA->HT no insight: {}", show(&send(&mut h, Command::AttemptBreakthrough { pill_item_id: None, use_talisman: false })));
    let mut db = WorldDb::new(); let (pid, mut p) = person(1, 2, 0, 80); p.tu_vi = 1e12; p.tam_ma = 50.0;
    for s in 0..13 { p.stage = s; if sim_rules::cultivation::ladder::at_bottleneck(&p, &g) { break; } }
    db.upsert_person(pid, p); let mut h = host(8, &g, db);
    println!("KD->NA tam_ma 50 bare: {}", show(&send(&mut h, Command::AttemptBreakthrough { pill_item_id: None, use_talisman: false })));
    let mut db = WorldDb::new(); let (pid, mut p) = person(1, 1, 0, 40); p.tu_vi = 1e12;
    for s in 0..13 { p.stage = s; if sim_rules::cultivation::ladder::at_bottleneck(&p, &g) { break; } }
    db.upsert_person(pid, p); let mut h = host(8, &g, db);
    println!("TC->KD no place at all (density_min 1.4): {}", show(&send(&mut h, Command::AttemptBreakthrough { pill_item_id: None, use_talisman: false })));
}
#[test]
fn g_treasures() {
    let g = gd();
    let mut db = WorldDb::new(); let (pid, mut p) = person(1, 0, 0, 1);
    p.home_id = Some("l1".into()); p.location_id = Some("l1".into()); p.linh_can = Some(json!({"elements": {"kim": 75.0}, "variants": {"loi": 100.0}}));
    db.upsert_person(pid, p);
    for (i, t) in [(1, "dao_slip"), (2, "dia_mach_linh_tam"), (3, "thien_loi_dao_tuy"), (4, "linh_can_qua")] { let (iid, mut r) = treasure(i, pid, t); if t == "dao_slip" { r.extras.insert("way_id".into(), json!("some_other_way")); } db.upsert_item(iid, r); }
    let mut h = host(4, &g, db);
    let way = g.dao_ways.iter().next().map(|(_, k, _)| k.to_string()).unwrap();
    println!("dao_slip realm 0 -> caller-picked {way}: {} pending={}", show(&send(&mut h, Command::UseItem { item_id: "i1".into(), target_id: Some(way.clone()) })), h.session().pending_way_glimpse);
    println!("vein core, NO place l1 exists: {}", show(&send(&mut h, Command::UseItem { item_id: "i2".into(), target_id: Some("kim".into()) })));
    println!("loi catalyst at 100: {}", show(&send(&mut h, Command::UseItem { item_id: "i3".into(), target_id: None })));
    println!("linh_can_qua no target: {}", show(&send(&mut h, Command::UseItem { item_id: "i4".into(), target_id: None })));
    println!("items left: {}", h.db().items.len());
}
#[test]
fn h_ratings() {
    let g = gd();
    let mut db = WorldDb::new();
    for i in 1..=60u32 { let (pid, mut p) = person(i, 1, 0, 30); p.age = 20.0; db.upsert_person(pid, p); }
    let mut h = host(4, &g, db);
    for y in 1..=5 { for _ in 0..4 { let _ = send(&mut h, Command::PassSeason { observer_only: false }); } println!("year {y}: living={} rated={}", h.db().living().len(), h.db().ratings.len()); }
}
#[test]
fn i_god_trib_on_player() {
    let g = gd(); let mut db = WorldDb::new(); let (pid, p) = person(1, 2, 0, 60); db.upsert_person(pid, p); let mut h = host(4, &g, db);
    for _ in 0..2 { let r = send(&mut h, Command::GodModeOp { op: "trigger_tribulation".into(), target_id: Some(pid.to_string()), secondary_id: None, amount: None, text: None, flag: None });
    println!("god op on embodied player: {} alive={} realm={} pending={}", show(&r), h.db().people.get(pid).unwrap().alive, h.db().people.get(pid).unwrap().realm_index, !h.session().pending_tribulation_reward.is_null()); }
}
#[test]
fn j_learn_adapted() {
    let g = gd(); let mut db = WorldDb::new(); let (pid, p) = person(1, 2, 0, 60); db.upsert_person(pid, p);
    let (i, mut r) = item(1, pid, "cong_phap"); r.tech_id = g.items_cong_phap.templates.iter().next().map(|(_, k, _)| k.to_string()); r.adapted_copy = Some(true); db.upsert_item(i, r);
    let (i, mut r) = item(2, pid, "cong_phap"); r.tech_id = Some("t_generated_77".into()); r.name = Some("Gen".into()); db.upsert_item(i, r);
    let mut h = host(4, &g, db);
    for x in ["i1", "i2"] { println!("learn {x}: {}", show(&send(&mut h, Command::LearnManual { item_id: x.into() }))); }
    for (k, t) in h.db().people.get(pid).unwrap().techniques.iter() { println!("  {k}: adapted={:?} def_present={}", t.adapted_copy, t.def.is_some()); }
}
#[test]
fn k_fail_penalty_and_god() {
    let g = gd();
    let mut db = WorldDb::new(); let (pid, mut p) = person(1, 0, 12, 10); p.tu_vi = 1e6; p.tam_ma = 95.0; db.upsert_person(pid, p);
    let mut h = host(5, &g, db); let _ = send(&mut h, Command::MeditateHeartDemon);
    let r0 = send(&mut h, Command::PassSeason { observer_only: false }); let _ = r0;
    for n in 0..4 { let b = h.db().people.get(pid).unwrap().clone(); let r = send(&mut h, Command::AttemptBreakthrough { pill_item_id: None, use_talisman: false }); let a = h.db().people.get(pid).unwrap();
        println!("try {n}: {} | tu_vi x{:.3} tam_ma {:.0}->{:.0} vit {:.2}->{:.2} alive={} season={}", show(&r), a.tu_vi / b.tu_vi, b.tam_ma, a.tam_ma, b.vitality, a.vitality, a.alive, h.session().season); }
    let mut db = WorldDb::new(); let (pid, p) = person(1, 2, 0, 60); db.upsert_person(pid, p); let mut h = host(4, &g, db);
    let _ = send(&mut h, Command::EnableSandboxMode);
    for _ in 0..3 { let r = send(&mut h, Command::GodModeOp { op: "trigger_tribulation".into(), target_id: Some(pid.to_string()), secondary_id: None, amount: None, text: None, flag: None });
    let p = h.db().people.get(pid).unwrap(); println!("god op on embodied player: {} alive={} vit={:.2} realm={} pending={}", show(&r), p.alive, p.vitality, p.realm_index, !h.session().pending_tribulation_reward.is_null()); }
}
#[test]
fn l_pinnacle_and_natal() {
    let g = gd();
    for (r, lv) in [(4i64, 100i64), (4, 110)] {
        let (pid, mut p) = person(1, r, 0, lv); p.tu_vi = 1e15; let mut any = None;
        for s in 0..13 { p.stage = s; if sim_rules::cultivation::ladder::at_bottleneck(&p, &g) { any = Some(s); break; } }
        println!("realm {r} level {lv}: at_bottleneck stage={any:?}");
        if any.is_some() { let mut db = WorldDb::new(); db.upsert_person(pid, p); let mut h = host(987654321987, &g, db);
            println!("  -> {}", show(&send(&mut h, Command::AttemptBreakthrough { pill_item_id: None, use_talisman: false }))); }
    }
    let (_, p) = person(1, 0, 12, 10);
    println!("loyalty_min_for(realm 0..4, beast realm 0..4):");
    for o in 0..5i64 { let v: Vec<i64> = (0..5i64).map(|r| sim_rules::character::beasts::loyalty_min_for(&g, o, &sim_rules::character::beasts::BeastRecordView { id: p.id.clone(), realm_index: r, ..Default::default() }) as i64).collect(); println!("  owner {o}: {v:?}"); }
}
#[test]
fn m_disloyal_min() {
    let g = gd(); let mut db = WorldDb::new(); let (pid, p) = person(1, 2, 0, 60); let (bid, mut b) = person(2, 3, 0, 90);
    b.is_beast = true; b.owner_id = Some(pid.to_string()); b.hatched = Some(true); b.active_in_combat = Some(true); b.loyalty = Some(0.0);
    db.upsert_person(pid, p.clone()); db.upsert_person(bid, b);
    println!("beast +1 realm, loyalty 0 -> {}", person_to_sim_build_full(&p, &db, &g, CompileGraphs::default())["companions"]);
}
#[test]
fn n_profile_diff() {
    let g = gd(); let mut dbg = vec![];
    let base = g.combat_bases.iter().find(|(_, _, b)| b.roles.iter().any(|r| r == "weapon")).map(|(_, k, _)| k.to_string()).unwrap();
    for with in [false, true] {
        let mut db = WorldDb::new(); let (pid, mut p) = person(1, 2, 0, 60); let (iid, mut it) = item(1, pid, "artifact");
        it.base = Some(base.clone()); it.attack = Some(100.0); it.grade = Some(3);
        if with { it.affixes = Some(json!([{"stat": "crit_chance_pct", "value": 80.0}])); }
        p.equipped = Some(json!([iid.to_string()])); db.upsert_item(iid, it); db.upsert_person(pid, p.clone());
        dbg.push(format!("{:#?}", compile_person_profile(&p, &db, &g, CompileGraphs::default()).unwrap()));
    }
    let (a, b): (Vec<_>, Vec<_>) = (dbg[0].lines().collect(), dbg[1].lines().collect());
    println!("crit affix only: lines {} vs {}", a.len(), b.len());
    for (x, y) in a.iter().zip(b.iter()).filter(|(x, y)| x != y).take(6) { println!("  {} => {}", x.trim(), y.trim()); }
}
#[test]
fn o_pill_condition() {
    let g = gd();
    for (r, lv, tag_i) in [(3i64, 100i64, 4usize), (1, 40, 2)] {
        let tag = g.realms.iter().nth(tag_i).and_then(|(_, _, x)| x.entry_requirement.as_ref()).and_then(|e| e.get("item_tag")).and_then(|t| t.as_str().map(str::to_owned)).unwrap();
        for pill in [false, true] {
            let mut db = WorldDb::new(); let (pid, mut p) = person(1, r, 0, lv); p.tu_vi = 1e12; p.has_insight = Some(false);
            for s in 0..13 { p.stage = s; if sim_rules::cultivation::ladder::at_bottleneck(&p, &g) { break; } }
            db.upsert_person(pid, p); let (iid, mut it) = item(1, pid, "pill"); it.template_id = Some(tag.clone()); it.quality = Some(json!(0)); db.upsert_item(iid, it);
            let mut h = host(9_000_000_000_000_000_000, &g, db);
            println!("realm {r}, condition unmet, pill={pill} ({tag}): {}", show(&send(&mut h, Command::AttemptBreakthrough { pill_item_id: pill.then(|| "i1".into()), use_talisman: false })));
        }
    }
}
#[test]
fn p_dead_possess() {
    let g = gd(); let mut db = WorldDb::new(); let (pid, mut p) = person(1, 2, 0, 80); p.alive = false; let (hid, he) = person(2, 1, 0, 30);
    db.upsert_person(pid, p); db.upsert_person(hid, he); let mut h = host(4, &g, db);
    println!("dead player, detach to observer: {}", show(&send(&mut h, Command::SetObserverMode { enabled: true, detach: true })));
    println!("dead player, possess NPC: {}", show(&send(&mut h, Command::PossessNpc { person_id: hid.to_string() })));
}

#[test]
fn q_new_world_gear() {
    let g = gd(); let mut h = SimHost::new(7); h.attach_game_data(g.clone());
    let r = send(&mut h, Command::NewGame { seed: sim_api::U64Str::from_u64(7), name: "T".into(), origin_id: "wandering_scholar".into(), root_id: "balanced".into(), observer_start: false, storyteller_preset: "story".into() });
    println!("new game: {}", if matches!(r, Reply::Error{..}) { show(&r) } else { "ok".into() });
    let t0 = std::time::Instant::now();
    for n in 0..=8 {
        let (mut living, mut geared, mut techs, mut own, mut beasts, mut arts) = (0, 0, 0, 0, 0, 0);
        for &id in h.db().living().iter() { let p = h.db().people.get(id).unwrap(); if p.is_beast { beasts += 1; continue; } living += 1;
            if p.equipped.as_ref().is_some_and(|e| e.as_array().is_some_and(|a| !a.is_empty()) || e.as_object().is_some_and(|o| !o.is_empty())) { geared += 1; }
            if !p.techniques.is_empty() { techs += 1; } }
        for id in 1..200_000u32 { if let Some(i) = ItemId::from_raw(id).and_then(|i| h.db().items.get(i)) { if i.kind.as_deref() == Some("artifact") { arts += 1; if i.owner_id.is_some() { own += 1; } } } }
        println!("season {n}: people={living} with_equipped={geared} with_techniques={techs} beasts={beasts} artifacts={arts} owned_artifacts={own} ratings_people={}", h.db().ratings.keys().filter(|k| k.starts_with('p')).count());
        if n == 8 || t0.elapsed().as_secs() > 40 { break; }
        let _ = send(&mut h, Command::PassSeason { observer_only: true });
    }
    let lv: Vec<_> = h.db().living().iter().copied().filter(|&i| !h.db().people.get(i).unwrap().is_beast).take(400).collect();
    let mut no_art = 0; let mut l3 = 0; for &i in &lv { let p = h.db().people.get(i).unwrap(); let b = person_to_sim_build_full(p, h.db(), &g, CompileGraphs::default());
        if b["arts"].as_array().is_none_or(|a| a.is_empty()) { no_art += 1; } if b["artifact_attack"].as_f64().unwrap_or(0.0) > 0.0 { l3 += 1; } }
    println!("of {} compiled: no arts={no_art}, artifact_attack>0={l3}", lv.len());
}

#[test]
fn r_new_world_builds() {
    let g = gd(); let mut h = SimHost::new(7); h.attach_game_data(g.clone());
    let _ = send(&mut h, Command::NewGame { seed: sim_api::U64Str::from_u64(7), name: "T".into(), origin_id: "wandering_scholar".into(), root_id: "balanced".into(), observer_start: false, storyteller_preset: "story".into() });
    let lv: Vec<_> = h.db().living().iter().copied().filter(|&i| !h.db().people.get(i).unwrap().is_beast).collect();
    let (mut tree, mut ways, mut cast) = (0, 0, 0); let mut arts_n = std::collections::BTreeMap::<String, usize>::new(); let mut l3 = std::collections::BTreeMap::<String, usize>::new();
    for &i in &lv { let p = h.db().people.get(i).unwrap(); if !p.tree_nodes.is_empty() { tree += 1; } if p.extras.iter().any(|(k, _)| k.starts_with("way")) { ways += 1; } if serde_json::to_value(p).unwrap().get("cast_id").is_some_and(|v| !v.is_null()) { cast += 1; }
        let b = person_to_sim_build_full(p, h.db(), &g, CompileGraphs::default());
        *arts_n.entry(b["arts"].as_array().map(|a| a.iter().map(|x| x["name"].as_str().or(x["id"].as_str()).unwrap_or("?").to_owned()).collect::<Vec<_>>().join("+")).unwrap_or_default()).or_default() += 1;
        *l3.entry(b["layers"].to_string().chars().take(0).collect::<String>() + &b["layers"].get(2).map(|v| v.to_string()).unwrap_or("nolayers".into())).or_default() += 1; }
    println!("people={} tree_nodes={tree} way-extras={ways} cast={cast}", lv.len());
    let mut v: Vec<_> = arts_n.into_iter().collect(); v.sort_by_key(|x| std::cmp::Reverse(x.1)); println!("art sets: {} distinct; top {:?}", v.len(), &v[..v.len().min(6)]); println!("layer3: {:?}", l3.into_iter().take(6).collect::<Vec<_>>());
    let s = person_to_sim_build_full(h.db().people.get(lv[100]).unwrap(), h.db(), &g, CompileGraphs::default()); println!("sample keys {:?}\nsample {}", s.as_object().unwrap().keys().collect::<Vec<_>>(), s.to_string().chars().take(900).collect::<String>());
}

#[test]
fn s_new_world_bodies() {
    let g = gd(); let mut h = SimHost::new(7); h.attach_game_data(g.clone());
    let _ = send(&mut h, Command::NewGame { seed: sim_api::U64Str::from_u64(7), name: "T".into(), origin_id: "wandering_scholar".into(), root_id: "balanced".into(), observer_start: false, storyteller_preset: "story".into() });
    let mut m = std::collections::BTreeMap::<(bool, i64), (usize, i64, i64, f64, f64, usize, usize)>::new(); let mut unk = 0;
    for &i in h.db().living().iter() { let p = h.db().people.get(i).unwrap(); if p.is_beast { continue; }
        let b = person_to_sim_build_full(p, h.db(), &g, CompileGraphs::default()); let nb = b["n_body"].as_f64().unwrap();
        let e = m.entry((p.cast_key.is_some(), p.realm_index)).or_insert((0, i64::MAX, 0, f64::MAX, 0.0, 0, 0)); e.0 += 1; e.1 = e.1.min(p.level); e.2 = e.2.max(p.level); e.3 = e.3.min(nb); e.4 = e.4.max(nb); if nb <= 0.25 { e.5 += 1; }
        if p.thien_phu.as_ref().is_none_or(|t| t.dao_tam == 0.0) { e.6 += 1; }
        if p.extras.get(&"authored_skills".to_owned()).is_some() && p.skills.is_none() { unk += 1; } }
    for ((c, r), v) in m { println!("cast={c} realm {r}: n={} level {}..{} n_body {:.3}..{:.3} at_floor={} dao_tam_zero_or_missing={}", v.0, v.1, v.2, v.3, v.4, v.5, v.6); }
    println!("skills only in extras.authored_skills: {unk}");
}

#[test]
fn t_new_player_talents() {
    let g = gd(); let mut h = SimHost::new(7); h.attach_game_data(g.clone());
    let _ = send(&mut h, Command::NewGame { seed: sim_api::U64Str::from_u64(7), name: "T".into(), origin_id: "wandering_scholar".into(), root_id: "balanced".into(), observer_start: false, storyteller_preset: "story".into() });
    for &i in h.db().living().iter() { let p = h.db().people.get(i).unwrap(); if !p.is_player { continue; }
        let b = person_to_sim_build_full(p, h.db(), &g, CompileGraphs::default());
        println!("player {} level={} thien_phu={:?} equipped={:?} n_body={} n_qi={} arts={}", p.id, p.level, p.thien_phu, p.equipped, b["n_body"], b["n_qi"], b["arts"]); }
}
```

Raw output:

```text
running 19 tests
test a_static_mods ... affixes=false emitted keys=[] -> n_body=1.3333333333333333 n_qi=0.5 crit=0.15
affixes=true emitted keys=["crit_chance_pct", "evade_pct"] -> n_body=1.3333333333333333 n_qi=0.5 crit=0.15
  khi_huyet_pct: DROPPED
  linh_luc_pct: DROPPED
  defense_pct: DROPPED
  than_thuc_pct: DROPPED
  ward_efficiency_pct: DROPPED
  body_shield_pct: DROPPED
  stack_effect_pct: DROPPED
  stack_duration_pct: DROPPED
  crit_chance_pct: emitted
  evade_pct: emitted
ok
test b_companion_loyalty ... typed loyalty=100 natal=true injured=0 -> companions=[{"c":0.33499999999999996,"cd":1.0,"comp_id":"beast:p2","comp_kind":"beast","comp_name":"P2","count":1,"dtype":"phys","share_dr_applied":true,"tags":["companion","beast","beast:p2"]}]
typed loyalty=100 natal=false injured=0 -> companions=[{"c":0.33499999999999996,"cd":1.0,"comp_id":"beast:p2","comp_kind":"beast","comp_name":"P2","count":1,"dtype":"phys","share_dr_applied":true,"tags":["companion","beast","beast:p2"]}]
typed loyalty=0 natal=false injured=0 -> companions=[{"c":0.33499999999999996,"cd":1.0,"comp_id":"beast:p2","comp_kind":"beast","comp_name":"P2","count":1,"dtype":"phys","share_dr_applied":true,"tags":["companion","beast","beast:p2"]}]
typed loyalty=0 natal=false injured=9 -> companions=[{"c":0.33499999999999996,"cd":1.0,"comp_id":"beast:p2","comp_kind":"beast","comp_name":"P2","count":1,"dtype":"phys","share_dr_applied":true,"tags":["companion","beast","beast:p2"]}]
ok
test c_equip ... array=false equip i1 extra: ACK equip_item: equipped i1 in extra
array=false equip i2 extra: ACK equip_item: equipped i2 in extra
  equipped now = Some(Object {"extra": String("i2")})
array=true equip i1 extra: ACK equip_item: equipped i1 in extra
array=true equip i2 extra: ACK equip_item: equipped i2 in extra
  equipped now = Some(Array [])
ok
test d_ui_breakthrough_button_and_failure ... stage at bottleneck 12 true
UI payload: ERR talisman_requires_pill: Phá Cảnh Phù can only be used on a pill attempt.
typed bare_attempts=3, bare attempt: ACK attempt_breakthrough: succeeded (chance=0.004, roll=0.000, +31 pts)
tu_vi x0.000 tam_ma 0->0 vit 1->1 typed bare=3 extras=None season now=(1200, 0)
ok
test e_trib_death_softlock ... seed 1: ACK attempt_breakthrough: tribulation failed and claimed your life at 'Minor Nascent-Soul Tribulation'
alive=false life_over=false epitaph=""
end_playthrough: ERR no_succession_waiting: No succession is waiting to end.
succeed_life: ERR life_not_over: Succession is only available after death.
finalize_sandbox: ERR not_sandbox: not_sandbox
after PassSeason year 1200->1200 s1 life_over=false
dead man retries: ACK attempt_breakthrough: failed (chance=0.001, roll=0.803)
dead man meditates: ACK meditate_heart_demon: tam_ma 8.0 -> 0.0
hit=true
ok
test f_hoa_than_gate ... NA->HT no insight: ACK attempt_breakthrough: tribulation failed and claimed your life at 'Grand Deity-Transformation Tribulation'
KD->NA tam_ma 50 bare: ERR condition_unmet: Heart demon (tam_ma 50) must be <= 20.
TC->KD no place at all (density_min 1.4): ACK attempt_breakthrough: succeeded (chance=0.004, roll=0.000, +41 pts)
ok
test g_treasures ... dao_slip realm 0 -> caller-picked am: ACK use_item: unsealed Đạo Giản resonance for Way 'am' pending={"offers":["am"],"slot_key":"dao_slip_res:am","way_id":"am"}
vein core, NO place l1 exists: ACK use_item: anchored Địa Mạch Linh Tâm: +0.25 density, +20 kim
loi catalyst at 100: ACK use_item: absorbed Thiên Lôi Đạo Tủy: loi variant purity 100
linh_can_qua no target: ACK use_item: consumed Linh Căn Quả: grew new root moc (26)
items left: 0
ok
test h_ratings ... year 1: living=60 rated=2
year 2: living=60 rated=3
year 3: living=60 rated=4
year 4: living=60 rated=5
year 5: living=59 rated=6
ok
test i_god_trib_on_player ... god op on embodied player: ERR needs_sandbox_consent: Enable Sandbox mode before invoking divine operations. alive=true realm=2 pending=false
god op on embodied player: ERR needs_sandbox_consent: Enable Sandbox mode before invoking divine operations. alive=true realm=2 pending=false
ok
test j_learn_adapted ... learn i1: ACK learn_manual: learned dia_kim
learn i2: ACK learn_manual: learned t_generated_77
  dia_kim: adapted=Some(false) def_present=true
  t_generated_77: adapted=Some(false) def_present=false
ok
test k_fail_penalty_and_god ... try 0: ACK attempt_breakthrough: failed (chance=0.004, roll=0.430) | tu_vi x0.850 tam_ma 86->94 vit 1.00->0.85 alive=true season=1
try 1: ERR not_at_bottleneck: You are not at a bottleneck (realm 0, stage 3). | tu_vi x1.000 tam_ma 94->94 vit 0.85->0.85 alive=true season=1
try 2: ERR not_at_bottleneck: You are not at a bottleneck (realm 0, stage 3). | tu_vi x1.000 tam_ma 94->94 vit 0.85->0.85 alive=true season=1
try 3: ERR not_at_bottleneck: You are not at a bottleneck (realm 0, stage 3). | tu_vi x1.000 tam_ma 94->94 vit 0.85->0.85 alive=true season=1
god op on embodied player: ACK god_mode:trigger_tribulation: tribulation (ket_dan_to_nguyen_anh) on p1: struck down (0/2 waves) alive=true vit=0.45 realm=2 pending=false
god op on embodied player: ACK god_mode:trigger_tribulation: tribulation (ket_dan_to_nguyen_anh) on p1: struck down (0/2 waves) alive=true vit=0.05 realm=2 pending=false
god op on embodied player: ACK god_mode:trigger_tribulation: tribulation (ket_dan_to_nguyen_anh) on p1: struck down (0/2 waves) alive=true vit=0.05 realm=2 pending=false
ok
test l_pinnacle_and_natal ... realm 4 level 100: at_bottleneck stage=None
realm 4 level 110: at_bottleneck stage=None
loyalty_min_for(realm 0..4, beast realm 0..4):
  owner 0: [30, 60, 60, 60, 60]
  owner 1: [30, 30, 60, 60, 60]
  owner 2: [30, 30, 30, 60, 60]
  owner 3: [30, 30, 30, 30, 60]
  owner 4: [30, 30, 30, 30, 30]
ok
test m_disloyal_min ... beast +1 realm, loyalty 0 -> [{"c":0.8414971112785731,"cd":1.0,"comp_id":"beast:p2","comp_kind":"beast","comp_name":"P2","count":1,"dtype":"phys","share_dr_applied":true,"tags":["companion","beast","beast:p2"]}]
ok
test n_profile_diff ... crit affix only: lines 1320 vs 1593
  effects: [], => effects: [
  culls: [], => EffectDef {
  tags: [], => id: "tech:character",
  life: [], => id_hash: 5452481000078052996,
  weapon_count: 0, => eff_state_idx: 0,
  sword_count: 0, => on: Always,
ok
test o_pill_condition ... realm 3, condition unmet, pill=false (hoa_than_dan): ACK attempt_breakthrough: failed (chance=0.001, roll=0.810)
realm 3, condition unmet, pill=true (hoa_than_dan): ACK attempt_breakthrough: failed (chance=0.014, roll=0.810)
realm 1, condition unmet, pill=false (ngung_nguyen_dan): ACK attempt_breakthrough: failed (chance=0.004, roll=0.810)
realm 1, condition unmet, pill=true (ngung_nguyen_dan): ACK attempt_breakthrough: failed (chance=0.090, roll=0.810)
ok
test p_dead_possess ... dead player, detach to observer: ACK set_observer_mode: observer=true detach=true
dead player, possess NPC: ACK possess_npc: Possessed p2
ok
test q_new_world_gear ... new game: ok
season 0: people=5006 with_equipped=0 with_techniques=1 beasts=44 artifacts=535 owned_artifacts=535 ratings_people=0
season 1: people=5001 with_equipped=0 with_techniques=1 beasts=44 artifacts=541 owned_artifacts=541 ratings_people=0
season 2: people=5000 with_equipped=0 with_techniques=1 beasts=44 artifacts=547 owned_artifacts=547 ratings_people=0
season 3: people=5001 with_equipped=0 with_techniques=1 beasts=44 artifacts=554 owned_artifacts=554 ratings_people=0
season 4: people=5001 with_equipped=0 with_techniques=1 beasts=48 artifacts=555 owned_artifacts=555 ratings_people=1
season 5: people=4999 with_equipped=0 with_techniques=1 beasts=48 artifacts=556 owned_artifacts=556 ratings_people=1
season 6: people=5000 with_equipped=0 with_techniques=1 beasts=48 artifacts=564 owned_artifacts=564 ratings_people=1
season 7: people=5001 with_equipped=0 with_techniques=1 beasts=48 artifacts=576 owned_artifacts=576 ratings_people=1
season 8: people=5001 with_equipped=0 with_techniques=1 beasts=52 artifacts=580 owned_artifacts=580 ratings_people=2
of 400 compiled: no arts=0, artifact_attack>0=0
ok
test r_new_world_builds ... people=5006 tree_nodes=1 way-extras=269 cast=0
art sets: 1 distinct; top [("quick+main+big", 5006)]
layer3: [("0.0", 5006)]
sample keys ["arts", "bonus_slots", "companions", "items", "layers", "modifiers", "n_body", "n_qi", "name", "purity", "realm", "stage_mult", "tech_effects", "tech_layers", "tree_effects", "tree_lines_on_sheet", "ward", "wards"]
sample {"arts":[{"c_art":1.773,"cooldown":2.0,"cost_share":0.03,"id":"quick"},{"c_art":2.6550000000000002,"cooldown":4.0,"cost_share":0.05,"id":"main"},{"c_art":4.203,"cooldown":8.0,"cost_share":0.08000000000000002,"id":"big"}],"bonus_slots":0,"companions":[],"items":[],"layers":[0.0,40.0,0.0,20.0,10.0],"modifiers":[],"n_body":0.25,"n_qi":0.685,"name":"Diêu Hàn Đàm","purity":{"ice":46.0,"water":64.0,"wood":32.0},"realm":1,"stage_mult":1.37,"tech_effects":[],"tech_layers":{},"tree_effects":[],"tree_lines_on_sheet":true,"ward":{"block":1.1,"layers":[40.0,0.0,20.0,10.0],"we":0.0,"ws_base":0.0},"wards":[]}
ok
test s_new_world_bodies ... cast=false realm 0: n=2602 level 1..4 n_body 0.250..0.250 at_floor=2602 dao_tam_zero_or_missing=2602
cast=false realm 1: n=553 level 5..8 n_body 0.250..0.250 at_floor=553 dao_tam_zero_or_missing=553
cast=true realm 0: n=945 level 1..4 n_body 0.250..3.420 at_floor=907 dao_tam_zero_or_missing=945
cast=true realm 1: n=665 level 5..7 n_body 0.250..3.504 at_floor=437 dao_tam_zero_or_missing=665
cast=true realm 2: n=203 level 9..12 n_body 0.250..4.914 at_floor=4 dao_tam_zero_or_missing=203
cast=true realm 3: n=35 level 13..16 n_body 1.156..5.028 at_floor=0 dao_tam_zero_or_missing=35
cast=true realm 4: n=3 level 18..19 n_body 2.436..3.587 at_floor=0 dao_tam_zero_or_missing=3
skills only in extras.authored_skills: 1851
ok

test result: ok. 19 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 15.38s

(probe t, added and run separately)
test t_new_player_talents ... player p5213 level=1 thien_phu=Some(ThienPhuRecord { ngo_tinh: 0.0, can_cot: 0.0, than_hon: 0.0, khi_van: 60.0, dao_tam: 0.0, mi_luc: 0.0, nghi_luc: 55.0 }) equipped=None n_body=0.25 n_qi=0.78 arts=[{"c_art":1.773,"cooldown":2.0,"cost_share":0.03,"id":"quick"},{"c_art":2.6550000000000002,"cooldown":4.0,"cost_share":0.05,"id":"main"},{"c_art":4.203,"cooldown":8.0,"cost_share":0.08000000000000002,"id":"big"}]
```
