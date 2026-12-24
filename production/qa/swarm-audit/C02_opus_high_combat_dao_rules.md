# C02: Combat, Tribulation, Đạo Đồ, StatSheet and Crafting parity audit (v2 vs v1)

**Auditor:** Independent Adversarial Hunter C02 (Claude Opus 5.6 High). **Date:** 2026-12-24.
**Base:** working tree on `57d19570b`. **Oracle:** `my-game-oracle/src` (read-only).

## 0. Method and limits

- **Static reading only.** No cargo build, test or game run was made. "Would" and percentages below come from code plus data, not from a run.
- Every numbered finding was read on both sides, unless its text marks a part as unread. Section 9 lists leads that were not verified and claims that were refuted.
- `assets/data/*.json` is semantically identical in both repos, so every difference here is a code difference.
- Severity: **P0** = a core system gives wrong results in normal play, or an exploit voids a system. **P1** = a real rule or effect is missing or wrong. **P2** = narrow or low impact.

Path shorthand:

| Prefix | Full path |
|---|---|
| `views/`, `actions/`, `ticker/` | `v2/crates/sim-session/src/...` |
| `rules/` | `v2/crates/sim-rules/src/...` |
| `combat/` | `v2/crates/sim-combat/src/...` |
| `v1 session` | `my-game-oracle/src/gameplay/session/game_session.gd` |
| `v1 compiler`, `v1 fast` | `.../gameplay/combat/fight/fighter_compiler.gd`, `fighter_compiler_fast.gd` |
| `v1 cult`, `v1 ladder`, `v1 cong_phap` | `.../gameplay/cultivation/{cultivation_rules,ladder,cong_phap}.gd` |
| `v1 refinery`, `v1 alchemy`, `v1 talismans` | `.../gameplay/crafting/*.gd` |
| `v1 mastery`, `v1 way` | `.../gameplay/dao_do/dao_do_mastery.gd`, `.../gameplay/dao/dao_way.gd` |
| `v1 slots`, `v1 sheet` | `.../gameplay/items/equip_slots.gd`, `.../gameplay/character/stat_sheet.gd` |
| `v1 trib`, `v1 runner` | `.../gameplay/tribulation/{tribulation_rules,tribulation_runner}.gd` |

## 1. The five root causes

1. **A fighter's build barely reaches the fight.** The stat filter uses the wrong key list (F1), worn gear is refused by invented slot rules (F2), and weapon attack is never read (F3). Health hides this by being inflated up to the clamp (F4).
2. **Breakthrough has no stakes.** Failing a tribulation or a breakthrough costs a little vitality, no season and no life. Retry is unlimited (A1, A2).
3. **Actions reimplement rules with invented formulas**, while a correct port sits unused in `sim-rules` (mastery, refinery odds, stage multiplier).
4. **Errors are swallowed.** `if let Ok`, `.unwrap_or(default)`, `_ =>` and `..default()` turn a missing rule into a silent success.
5. **Tests assert that something happened, not that it was right** (section 8).

---

## 2. Fight build compile (F)

### F1. P0: almost every combat stat is dropped before the fight
- **v2:** `views/fight_compile.rs:389-407` (sheet and scoped lines) and `:471-485` (item affixes) keep only stats in `gd.combat_engine.mod_keys`. That is `MOD_KEYS` (`v2/crates/sim-data/src/ingest_combat.rs:238`), the engine-internal names (`crit`, `evade`, `L2`).
- **v1:** `v1 fast:124-140` builds the list from `CHARACTER_MODS.passive` plus `.static`; used at `v1 compiler:856-885` and `:293`.
- **Effect:** of 47 character combat stats only `stack_grant`, `status_chance_pct` and `x_soul` pass. `attack_pct`, `crit_chance_pct`, `crit_damage_pct`, `evade_pct`, `resist_pct`, `resist_pen_pct`, `art_speed_pct`, `art_cost_pct`, `damage_more`, `defense_pct`, `block_rating`, healing, leech and regen are discarded. Đạo Đồ, masteries, Ways, side trees, traits and affixes therefore do nothing for these stats in duels and tribulations. The data holds about 1,635 `attack_pct`, 462 `crit_chance_pct`, 328 `art_speed_pct` and 274 `resist_pct` lines.
- The engine side already understands the right names (`combat/compiler/library.rs:331-405, 571-615`). Technique `passives` (`fight_compile.rs:437-439`) and named-item records bypass the filter and still work.
- **Fix:** build `combat_keys` from `character_mods["passive"]` keys followed by `character_mods["static"]`, in file order. Use it at all three sites.
- **Do F3 to F7 in the same change.** `khi_huyet_pct`, `than_thuc_pct` and `ward_efficiency_pct` are already folded into `n_body`, `divine_sense` and `we` (`combat/compiler/build_compile.rs:184-217` applies them again). They would double-count once the filter is right.
- **Test:** one person with a single +50 `attack_pct` node; assert the line is in the build JSON and the profile's L1 changes.

### F2. P0: worn artifacts are refused by invented slot rules
- **v2:** `rules/items/slots.rs:36-87` `EquipConfig::default()`. Nothing builds it from data: `rules/character/stat_sheet_phases.rs:398` uses `unwrap_or_default()`, and `views/fight_compile.rs:293` uses the default.
- **v1:** `v1 slots:99-172, 198-265, 297-370`, reading `equip` in `items_artifacts.json`.

| Value | v2 default | Data |
|---|---|---|
| weapon / armour roles | attack, offense, weapon / defense, armour, guard | `weapon` / `body_gear` |
| base to roles map | empty | `bases[].roles` |
| `extra_slots_by_realm` | 0,1,2,3,4 | 2,3,4,5,6 |
| sense step, first realm | 100 | 1.75 × 45 = 78.75 |

- With no role map, a real item (`kind = "artifact"`) matches no base slot in `can_equip_in_slot` (`slots.rs:110-143`) unless its tags happen to match. It falls to the extra pool, whose realm allowance at Luyện Khí is 0. A piece then lands in `unslotted` and gives no stats, art, named effect or defense (`fight_compile.rs:207-210, 447`).
- Also different: capability 3's slot is ungated (`slots.rs:294-298`; v1 needs a natal item, `v1 slots:216, 307`), and v1 puts the natal item first in the extra pool (`:312-316`).
- **Fix:** add `EquipConfig::from_game_data(gd)` (roles, base map, realm slots, step × `sense_ref_talent` × realm mult) and use it inside phase 7 and in `fight_compile`. Remove `Default`, so a missing config cannot compile. Gate capability 3 on `natal_item_id`.
- **Test:** a Luyện Khí character with one weapon and one `giap`; assert slots `weapon` and `armour`, nothing unslotted.

### F3. P0: weapon attack is never used
- **v2:** `views/fight_compile.rs:447-460` sums only `defense`; `:548` sets `layers[2] = 100 * layer_gear_scale * (a_w + a_b)`.
- **v1:** `v1 fast:550, 585`: `layer2 = 100 * atk / unit`.
- **Effect:** a stronger sword does not hit harder. Armour raises damage instead.
- **Fix:** sum `it.attack` and set `layers[2] = 100 * atk / unit`, with `unit` from F7.

### F4. P0: player and NPC health is inflated from Trúc Cơ up
- **v2:** `views/fight_compile.rs:384-386` divides by `45 * 10 * stage_mult * (r + 1)`.
- **v1:** `v1 fast:513-523` divides by `ref_talent * khi_huyet_per_can_cot * khi_huyet_mult(realm)`, and leaves the stage multiplier in the numerator.
- **Effect:** the realm multipliers are 1, 4, 15, 50, 150 but v2 divides by 1, 2, 3, 4, 5. An average body is about 2x too large at Trúc Cơ, 5x at Kết Đan, and hits the `n_max = 8` clamp above that. Tribulation bosses are not inflated, so tribulations become far too easy. At the clamp, body stats stop mattering. Dividing by `stage_mult` also removes v1's stage growth.
- **Fix:** port `pool_sizes_from_ck` exactly.

### F5. P1: linh lực pool is invented
- **v2:** `:387` `(level * 0.05 + 1) * ref_tech_power`. **v1:** `v1 fast:514-520, 523`: realm base × stage × `CongPhap.tech_power`, plus capability 4's conversion.
- **Effect:** công pháp quality and ngộ tính do not change the pool.
- **Fix:** port with F4.

### F6. P1: soul contests are decided by raw thần thức
- **v2:** `:578` emits `than_thuc / 100`. v1 never emits it; the engine default is 1.0. Consumers: `combat/` `act_fire.rs:389`, `act_pay.rs:205`, `hit_dot_soul.rs:452-453`, `effects/read.rs:258-259`.
- **Effect:** about 45 at Hóa Thần against a boss at 1.0.
- **Fix:** stop emitting `divine_sense`.

### F7. P1: stage multiplier is linear, and gear is scaled by the wrong unit
- **v2:** `:640-649` `1 + stage * step`; `:544` `power_base * stage_mult`.
- **v1:** `v1 ladder:67-70` `(1 + step)^stage`; `v1 fast:542` `power_base * sqrt(stage_m)`.
- **Effect:** at great perfection 2.11 against 2.57.
- **Fix:** delete the local helper, call `rules/cultivation/ladder.rs:101-105`, and use the square root for the gear unit.

### F8. P0: ordinary armour and ward gear never create a ward
- **v2:** `v2/crates/sim-data/src/ingest_combat.rs:179` parses `common_ward` with `opt_string` (field type at `defs_combat.rs:418`). In `combat_library.json` it is an object (`chuong`, `dao_bao`, `giap`, `thuan`), so it is always `None` and `views/fight_compile.rs:499-503` never fires. Even if it did, it emits no `fields`, and `combat/compiler/build_compile.rs:518-525` drops wards without them.
- **v1:** `v1 compiler:352` onward copies the ward object when `roles[0]` is `body_gear` or `ward_gear`.
- **Fix:** store `common_ward` as `Option<DataVal>`; emit the full object plus `own_slot`; gate on `roles[0]`.

### F9. P1: no cap on arts
- **v2:** `push_lib_art` (`views/fight_compile.rs:606-621`) pushes without a limit; `combat/compiler/build_finalize.rs:343` stores `max_art_slots` and never enforces it.
- **v1:** `v1 compiler:258-287, 345-351, 962-985`, and the C++ core refuses an over-cap build (`native/fight_core/src/build_compiler.hpp:5436-5439`). Data `slots_by_realm` is 3,4,5,6,7.
- **Fix:** port the ordinary-slot count plus the free-slot overflow rule; make `finalize_profile` return an error over the cap.

### F10. P0: companions deal zero damage
- **v2:** `views/fight_compile.rs:725-761` emits only id, name, realm and `n_body`. `combat/compiler/build_finalize.rs:459-490` reads `c`, `dtype`, `cd`, `comp_id` and `tags`, with `c` defaulting to 0.0. `active_in_combat` also defaults to false (`:734`; v1 true).
- **v1:** `compile_companions`, `v1 compiler:2373` onward (loyalty, share, realm cap, injury, hooks, swarms).
- **Fix:** port `compile_companions`. Make a missing `c` a compile error, not 0.0.

### F11 to F20. P1: other compile gaps

| ID | v2 | v1 | Defect and fix |
|---|---|---|---|
| F11 | `fight_compile.rs:550-555, 580-600` | `v1 fast:569-583` | With no gear v2 grants the typical ward strength; v1 gives 0. `we` is set to `ward_efficiency_pct`; must equal `ws_base`. `ward.layers` is missing. Body layer value is at index 0, not 1. Body `resistance` and 0.1 shield are invented. Port the block. |
| F12 | `:461-504` | `v1 compiler:267-288` | v1 stops after a named item; v2 also adds its affixes, base art and ward. Also, a named item with no combat record is skipped in v1 but treated as ordinary in v2. Add `continue`. |
| F13 | `:494-498` | `v1 compiler:326-348` | The base attack art does not inherit the weapon's element or tags. |
| F14 | `:425-446` | `v1 compiler:930-960`, `v1 cong_phap:161` | No `usable` gate, no ×0.90 for adapted copies, no effect `unlock_layer`, no library effect fallback, `tech_layers` keyed by slot. |
| F15 | absent | `v1 compiler:842-846, 997, 1012` | Own L2 is not deducted from the typical +40, so it double-counts once F1 is fixed. `DaoWay.npc_power_mult` missing. |
| F16 | absent | `v1 compiler:821-822, 1410-1535` | No beast branch: a beast opponent is compiled as a person. |
| F17 | `:516-526` | `v1 compiler:1052, 2031` onward | Slotted talismans become permanent free arts: no stock, tier, power or phù bảo. |
| F18 | `:418-424` | `Diagrams.compile_for` | Diagram arts are pushed loosely: no conditions, feeds, reservation or fuel. |
| F19 | absent | `v1 compiler:1025-1071` | Never emitted: `counts`, `tags`, `life`, `meters`, free and bonus slots, prep, belt pills, capability 16 and 17 effects, convert tags, art guards and order. Effects that read them see nothing. |
| F20 | `:194-205`; `stat_sheet_phases.rs:266-307` | `v1 sheet:1140-1156` | No caller sets `cap2_than_thuc_pct`, `cap13_talisman_keep_pct` or `cap17_bonus_slots`, so three capabilities do nothing (capability 2 is +20% thần thức). Sect halls, beasts and at-home are also omitted. Read the capability params from `gd` inside the phase. |

### F21. P2: opponent handling
`resolve_opponent` accepts dead opponents. Each profile is compiled with its own cloned `Constants`, then the fight runs on the base `k` (`actions/turn_cult.rs:482-507`, `views/lifecycle.rs:385-414`, `views/fight.rs:116-139`). Whether tag ids can collide is not verified. **Fix:** refuse dead opponents; compile both sides against one `Constants` and run with it.

---

## 3. Breakthrough and tribulation (A)

### A1. P0: failing a Heavenly Tribulation does not kill
- **v2:** `actions/turn_cult.rs:517-531`: vitality -0.35 (floor 0.05), tâm ma +12, `failed_pills + 1`. Cultivation is kept.
- **v1:** `v1 session:9157`: `_end_life(..., "tribulation")`.
- **Fix:** end the life through the normal death path, with the log event (`:9130-9157`) and the wave and boss names.

### A2. P0: breakthrough attempts are free and unlimited
- **v2:** `actions/turn_cult.rs:598-602` on failure: tâm ma +8, vitality -0.15. No season, no `tu_vi` loss, no backlash death, no bare-attempt cap. `failed_pills` also rises on bare failures, so free clicks farm failure insight. The command flow (`host_commands.rs::dispatch_domain_command`) never passes a season.
- **v1:** season at `v1 session:8721`; bare cap `:8505` and `v1 cult:583`; penalties and death `v1 cult:636, 664-706`.
- **Fix:** port `CultivationRules` failure resolution, count bare and pill failures separately, pass the season.

### A3. P0: breakthroughs pay 2 Đạo Đồ points instead of the ladder amount
- **v2:** `:584` `tree_points + 2`, while `:582` raises `level_peak`, so the difference can never be claimed later.
- **v1:** `v1 cult:160-175, 718-732` pays `points_total(new) - points_total(peak)`. Data great bonuses are 30, 40, 61 and 100.
- **Fix:** compute the delta with the existing `rules/cultivation/ladder.rs:210` before writing `level_peak`.

### A4. P1: success does not reset the attempt state
v2 `:578-585` resets only `tu_vi`. v1 `v1 cult:720-730` also resets vitality, `failed_pills`, bare attempts, attempt log, talisman and capability use. Failure insight therefore carries into the next realm. **Fix:** port the reset.

### A5. P0: the NPC build allocator spends the player's tree
- **v2:** `:586-592` calls `on_breakthrough` / `on_stage_up` for the player. `v2/crates/sim-world/src/build_gen/generator.rs:150-178, 200-210` opens up to 4 (or 1) nodes by itself, without deducting points or recording capabilities.
- **v1:** the player chooses; the generator serves NPCs only.
- **Fix:** delete the call for the player.

### A6. P1: realm conditions are not checked
v1 `v1 cult:205-228` and `v1 session:8503-8517` check qi density, tâm ma and insight. v2 has no check. **Fix:** port the condition check and return its reason.

### A7. P1: almost any item works as the breakthrough pill
v2 `:393-417` rejects only a known non-breakthrough recipe. A herb, an artifact or the wrong realm's pill passes, and a missing quality becomes the realm index. Reserved and consigned items are not refused. v1 `v1 session:8499`. **Fix:** require the pill whose `effect.tag` matches the current realm gate.

### A8. P1: the breakthrough talisman bonus is free
v2 `:354, :434` trusts the flag. v1 `v1 session:8524, 8558-8566` needs and uses up a talisman. **Fix:** check, consume, record.

### A9. P1: related systems are absent
Capabilities 22 and 23, the Great Project pavilion, the Hộ Pháp protector, event hooks, awakening and the world log (`v1 session:8472-8769`) have no v2 counterpart.

### A10. P0: any compile error skips the tribulation and still grants the realm
- **v2:** `:459-473` is an `if !drawn.is_empty() && let Ok(..) && let Ok(..)` chain with no `else`; `:483` drops a boss whose compile fails; `:496` skips if no wave is left. Control then reaches `:578` and the realm advances.
- **v1:** `v1 session:8983-8985` returns an error with no advance.
- **Fix:** `return err("tribulation_compile_failed", ..)` in each case; require `waves.len() == drawn.len()`.

### A11. P1: tribulation preparation is ignored
v2 `:500-506` uses `..default()`. Diagram, talisman stock, phù bảo, prep, place tags, fuel, end meters, companions and sanctuary are dropped. v1 `v1 session:8901-9018, 13559-13618`, `v1 trib:214-272`, `v1 runner:182-203`. **Fix:** fill every field of `TribulationRunParams`, remove the default spread, and settle used stock afterwards.

### A12. P0: the Ascension ending cannot be reached
v1 has `attempt_ascension` (`v1 session:9263-9496`, `v1 trib:55-73`). v2 has no command for it; `EndPlaythrough` (`host_commands.rs:86-88`) only retires. `views/lifecycle.rs:334-342` still displays the ascension step. **Fix:** add the command and port the flow, including `wave_slots` (`v1 trib:483-514`), which only this step uses.

### A13. P0: tribulation rewards are empty shells
- **v2:** `actions/turn_cult_items.rs:320-388` creates an `ItemRecord` without base, grade, attack, defense, affixes, technique definition, herb age, talisman tier or pill quality. `material` rewards are looked up among named items, and an unknown template still creates an item.
- **v1:** `v1 session:13621-13685` builds each kind through the item factory and fails on an unknown template.
- **Fix:** route each kind through the matching factory; return an error for unknown templates before clearing the pending reward.

### A14. P1: `meditate_heart_demon` is a free button
v2 `actions/turn_cult.rs:610-639`: tâm ma -12, no season, no location check. v1 `v1 session:2367-2400`: a full season, a safe place, 6 to 10 scaled by đạo tâm and abode. **Fix:** port it.

### A15. P2: smaller tribulation differences
- The tempered buff has no `step_id` and can stack twice (`turn_cult.rs:558-563`; `v1 session:9022-9033`).
- With no choices left, any reward id pays +1 point (`:665-687`; `v1 session:9069`).
- The draw uses other hash strings, an id-sorted pool and no setup hash (`v2 tribulation_rules.rs:127-176`; `v1 trib:437-438, 459-476`).

---

## 4. Realm numbers and dropped stat sources (B, C)

### B1. P0: breakthrough odds and climb costs are hardcoded and stale
- **v2:** `rules/cultivation/rules.rs:17-20`, used at `:161, 246, 254`; `rules/cultivation/ladder.rs:10-12, 248-268`. `bar_cost` (`:141-158`) looks up a `raw_realms_meta` section that nothing in the workspace creates, so it always returns the constant.
- **v1:** `v1 cult:238-242, 424-434`, `v1 ladder:79-102`, reading `cultivation_realms.json`.

| Value (by realm) | v2 | Data |
|---|---|---|
| `pill_chance` | .04 / .032 / .026 / .0225 | .04 / .045 / .02 / .0225 |
| `gate_factor` | 1 / .7 / .4 / .2 | 1 / 1 / .32 / .2 |
| `base_chance` | .004 / .0037 / .0033 / .003 | .004 / .0037 / .0037 / .003 |
| Nguyên Anh `climb_total` | 260000 | 276000 |
| Nguyên Anh `bottleneck_bar` | 88000 | 65821 |

- **Effect:** Trúc Cơ to Kết Đan with 8 pp of extras is about 7.8% instead of 12.5%. This hits NPCs as well, so realm populations drift.
- **Fix:** read the realm record; delete the constants; fail loading if a field is missing.

### B2. P1: breakthrough bonuses are combined in the wrong order
The perk bonus is inside the diminishing-returns knee (`rules.rs:206`); v1 adds it after (`v1 cult:479-483`). The talisman's 0.05 is hardcoded (`rules.rs:265`). **Fix:** move the term; read the talisman value from data.

### C1. P1: breakthrough and pill actions see items only
`actions/turn_cult.rs:425-433` and `actions/turn_cult_items.rs:73-81` build `SheetContext { items, ..default }`. Tree, mastery, Way, side-tree and trait lines are missing, so `breakthrough_chance` and `pill_effect_pct` from them are always 0. v1 uses the full `sheet()` (`v1 session:8472` onward). **Fix:** one `player_sheet(ctx)` helper that fills every source, used by all actions and views.

### C2. P1: seasonal cultivation ignores the build
`ticker/helpers.rs:67` passes no context and `:85` fixes `land_match` at 1.0. v1 uses the full sheet (`v1 session:1610-1665`). **Fix:** use the same helper and the real land match.

### C3. P1: seasonal recovery rates are invented
`ticker/helpers.rs:117-120` uses đan độc -1.5, tâm ma -1.0, vitality +0.05. v1 `v1 session:1671-1674` uses `CharacterRules.dan_doc_decay` and data values 0.25 and 0.25. Tâm ma therefore fades 4x too fast and wounds heal 5x too slowly. **Fix:** read `character_attributes.json` `derived`.

---

## 5. Items, techniques and pills (D, E)

### D1. P0: four kinds of treasure are eaten for nothing
- **v2:** `actions/turn_cult_items.rs:311-315`: `variant_catalyst`, `abode_vein_core`, `craft_catalyst` and `unseal_item` reach the `_` arm, which consumes the item and reports success.
- **v1:** `treasure_effects.gd:79-88, 109-128, 312-396, 506-558, 608-629`.
- **Fix:** port each effect. The `_` arm must return an error before consuming.

### D2. P1: other treasures have made-up effects

| Effect | v2 (`turn_cult_items.rs`) | v1 (`treasure_effects.gd`) |
|---|---|---|
| `dao_tea` | `:258-270` flat +40 / -8 | `:479-503` +1 point, +3 ngộ tính, -15 tâm ma, 15% of stage cost |
| `soul_longevity` | `:271-279` +20 years | `:561-588` |
| `targeted_purity`, `add_element` | `:280-299` default `moc`, invents a root, no cap | `:70-78, 399-438, 636-669` |
| `cleanse_tolerance` | `:300-306` flat -25 | `:441-476` |
| `dao_glimpse_slip` | `:307-310` always +1 | `:138-231` |
| `max_uses` | never checked | `:60-65, 129-130` |

### D3. P1: pill rules are missing
v2 `actions/turn_cult.rs:100-208`; v1 `pill_effects.gd:27-130`.
- The cleanse floor is 0.35 (`:104-108`), data 0.25 (v1 `:67-72`).
- `purity` raises the first element (`:191-197`), v1 the weakest (`:104-107`).
- A pill for a root you lack, or with no possible effect, is consumed (`:199-208`); v1 refuses (`:46-61`).
- Eating a herb gives `value * 1.5` cultivation plus healing (`:151-172`); v1 refuses non-pills (`:29`). Expensive herbs become a cultivation shortcut.
- `consumable` and `talisman` items are consumed for nothing (`:173-195`).

### E1. P0: learned techniques are empty
- **v2:** `actions/turn_cult.rs:310-317` stores the technique with `def: None`, so it gives no arts, passives or effects. Reading the manual again resets it to layer 1.
- **v1:** `v1 cong_phap:129-156` copies the definition; `:131` refuses a known technique; `v1 session:7642-7643`.
- **Fix:** copy the listed fields and `adapted_copy`, start at layer 1, refuse a duplicate. Do the same for a known diagram (`turn_cult.rs:295`; `v1 session:7636-7638`).

### E2. P1: `equip_item` accepts any slot
v2 `:32-72` accepts any string and defaults to `"weapon"`, so armour equipped without a slot replaces the weapon. One item can hold several slots. v1 `v1 session:7542-7548` uses `EquipSlots.slot_for`. **Fix:** port `slot_for`, using F2's config.

### E3. P1: technique slots have no rules
v2 `:325-350`. v1 `v1 cong_phap:213-242`, `v1 session:7656-7681` checks root, kind, duplicates, the second-main capability and the aux count, and asks for confirmation if the change would end the life. **Fix:** port it.

### E4. P2
`unequip_item` (`:74-98`) keeps the natal bond (`v1 session:7620-7621`). `discard_bound_artifact` (`:210-236`) destroys any owned item (`v1 session:4759-4760`).

---

## 6. Đạo Đồ and Ways (H), NPC builds (G)

### H1. P0: masteries can be taken without limit
- **v2:** `actions/dao.rs:197-220` checks only that the mastery id exists. Cluster 999999, the wrong group, duplicates and any number of picks are accepted at no cost.
- **v1:** `v1 session:9955-9985` calls `v1 mastery:665-742` (invalid cluster, group mismatch, cluster locked, insufficient points, already taken).
- The rules are already ported and unused: `rules/dao/mastery.rs:233 can_allocate`, `:313 plan_allocate_batch`.
- `views/fight_compile.rs:261-277` applies every stored mastery. Today F1 hides most of it. **Fixing F1 without H1 gives unlimited combat stats.**
- **Fix:** call `plan_allocate_batch`, refuse on its error, and refuse when `mastery_idx` is `None`.

### H2. P1: removing a mastery is free
v2 `actions/dao.rs:222-246`; v1 `v1 mastery:976-1037` charges stones or a pill. **Fix:** port the charge.

### H3. P1: `choose_start` gives extra starts
v2 `:25-50` adds a free start node after others are open, and never checks the root allows it. v1 `v1 session:9911-9924` refuses both. The unit test at `actions/dao.rs:763-773` asserts the wrong behaviour. **Fix:** port both refusals and rewrite that test.

### H4. P1: the Avatar's fifth Way is full strength
`avatar_way_id` is always `None` (`actions/dao.rs:691`, `views/fight_compile.rs:177`), so the 0.5 scale (`rules/dao/way.rs:454-460`) never applies. v1 `v1 way:1408`, `v1 session:10232-10265`. **Fix:** save the id on pick and pass it in both places.

### H5. P1: glimpse choice is incomplete
v2 `actions/dao.rs:352-426` has no focus, reroll or decline, and a pick only happens through `way_apply`, which requires buying a node. v1 `v1 session:10132-10250`: the pick is its own free action. **Fix:** split pick from apply; add the three choices.

### H6. P2
Đạo actions skip v1's pending-event guard. `views/fight_compile.rs:173` passes an empty sect key.

### G1. P1: NPC trees grow by a fixed count
- **v2:** `build_gen/generator.rs:150-178` opens 1 node per stage and 4 per realm; `:200-210` neither deducts points nor saves capabilities. Called from `v2/crates/sim-world/src/demographics/mod.rs:207, 225`.
- **v1:** `build/build_generator.gd:3643-3644, 3799-3800` spends the `points_total` delta (dozens of points at a realm).
- **Effect:** NPCs that advance in play fall far behind their realm.
- **Fix:** loop until the owed points are spent, then save points and capabilities.

### G2. P1: NPC power is an invented formula
v2 `generator.rs:228-266` uses `1 + 0.25 * stage`, with no artifact attack or defense, công pháp share, companions, injury or beast multiplier. v1 `combat/combat_power.gd:115-192`. **Fix:** port `CombatPower.compute` and share it with the player's sheet.

### G3. P2
`rating_bg_compile/season_batch.rs:82-97` sorts by id and then truncates, so high ids are never rated when over budget. v1's rule was not checked. **Fix:** rotate the starting point each season.

---

## 7. Crafting (I)

### I1. P0: custom forging can never fail
- **v2:** `actions/refining.rs:262-291`. `min_success` and `max_success` are percentage points in the data (5.0 and 95.0), but the odds are 0 to 1: `.clamp(5.0, 95.0)` gives at least 5.0, and `randf() > 5.0` is never true. `difficulty` is a list in the data, so it silently becomes 45.
- **v1:** `v1 refinery:1692-1696`.
- **Fix:** call `rules` `refinery::success_chance`, which the view already uses, and divide by 100 once.

### I2. P0: forging needs no materials, skill, realm or season
- **v2:** `op_custom_forge` `:232-322`. An empty material list works. If materials are listed, `:215-230` deletes the whole stack of anything owned, including unrelated artifacts.
- **v1:** `v1 refinery:1494-1612`; season through `_finish_forge`, `v1 session:4438`.
- **Fix:** port the plan step and consume exact quantities.

### I3. P0: forged artifacts are empty
- **v2:** `:301-313` sets `template_id` but no `base`, `element`, `attack`, `defense` or `affixes`. Rolled lines go to `extras["modifiers"]`, which `rules/items/stats.rs:43-78` does not read.
- **v1:** `v1 refinery:1722-1737` uses the item factory.
- **Effect:** the crafted item gives no stats, art, defense or power.
- **Fix:** create it through the item factory.

### I4. P0: any named artifact costs 60 linh thạch per tier
- **v2:** `:324-393`: no blueprint, craftable, uniqueness, realm, skill, material or failure check.
- **v1:** `v1 refinery:1830-1864` (`is_craftable_named` `:1840`, `has_blueprint` `:1842`).
- The named id reaches the fight compiler, so this is a direct route to the best effects in the game.
- **Fix:** port the gates.

### I5. P0: pills, artifacts, talismans and formations are crafted without ingredients
- **v2:** `actions/economy.rs:402-422` consumes ingredients only "if player carries them", and then the whole stack. No skill or season. Pills have no quality, and the odds are invented (`:434`). The handler also makes combat items, talismans, diagram manuals and formations for 25 linh thạch.
- **v1:** `v1 session:4177-4298`; `v1 alchemy:352-439`: skill level `:357`, ingredients required `:366-368`, quality by potency `:411-416`, yield, crit and experience.
- **Effect:** unlimited breakthrough pills (market price 400 to 40,000) for fuel only.
- **Fix:** port `Alchemy.craft`; refuse anything that is not a recipe; pass a season.

### I6. P1: talismans can be slotted without owning them
v2 `actions/economy.rs:465-512` skips the ownership check when no item id is given and has no slot limit; `views/fight_compile.rs:516-526` turns each into a free art. v1 `v1 session:5222-5290` passes the request to `Talismans.slot_combat_talisman`, which can refuse it (body not read). **Fix:** port that function; store tier and guard.

### I7. P1: artifact upgrades always work
- `op_artifact_upgrade` (`refining.rs:461-520`): no failure, materials, skill, realm or season. Tier goes to 5 (v1 tiers are 0 to 4). Attack and defense are not rescaled. v1 `v1 refinery:2011-2045`, `v1 session:4601-4722`.
- A second path, `economy.rs:514-544`, raises tier for 100 linh thạch with no cap at all.
- **Fix:** port one path; delete the second.

### I8. P1: `nurture` is a free tier button
v2 `refining.rs:576-609`. In v1 `nurture` is an alias of `attune_natal` (`v1 session:7606-7607`), and natal growth is +1% per year up to 50% (`v1 refinery:3161-3178, 3341`). **Fix:** make it the alias and grow the bond in the season tick.

### I9. P1: other refining gaps
- `reattune` (`:522-556`) is free and writes a field nothing reads (`v1 refinery:2980-3098`).
- `attune_natal` (`:558-574`) accepts any owned item and takes no season (`v1 refinery:3212-3234`, `v1 session:7575-7601`).
- Multi-season jobs (`:773-849`) finish with no product; `seal_phu_bao` yields nothing.
- Learning a blueprint or pattern does not use up the scroll (`:611-657`). P2.

### I10. P1: `draw_talisman` has no gates
v2 `ticker/turn_verbs.rs:309-388` checks no pattern, material or skill. v1 `v1 session:4912-4970`, `v1 talismans:1480-1540` previews, consumes materials, rolls, pays ink and gives experience. **Fix:** port `draw`.

### I11. P1: the screen shows different odds from the action
`views/craft_abode.rs:303-346` shows odds and fuel from the correct `sim-rules` functions, while the actions use I1 and I5's formulas. **Fix:** make the actions call the same functions. This also fixes most of I1.

---

## 8. Why the tests stay green

`v2/crates/sim-session/tests/wave7a1_combat_trib_dao.rs`:

| Test | What it asserts | What it misses |
|---|---|---|
| Fight `:148-250` | arts differ; `n_body` and `hp_max` are larger | It equips a `giap` with defense 120 and never checks slots, modifiers, attack or ward. The larger `n_body` also passes with F4's inflated number. |
| Tribulation `:253-313` | a result exists; one more item | failure, death, points, item contents, compile errors |
| Pill `:316-383` | one pill, `thanh_doc_dan` | treasures, refusals, other effects |
| Đạo | respec, invalid input | mastery rules, starts, Avatar |

**Best new gate:** export about 20 v1 characters across realms with v1's build dictionary (`character_build_file`) and compare v2's build JSON field by field. It would catch F1 to F20 at once. Add a second table test: each action with missing requirements must return an error and leave the state hash unchanged.

## 9. Not verified, and refuted

**Not verified (leads only):** `CongPhapConfig::default()` against data; `speed_factor` when `def` is missing; shared-minor handling in Way validation; `views/lifecycle.rs:347-420` tribulation preview (3 samples; counts a boss compile failure as a loss while the action skips it); which profiles feed background ratings (`ticker/gd_bridge.rs`); the closed-door ageing constant in `ticker/helpers.rs`.

**Refuted:**
- "`khi_huyet_pct`, `than_thuc_pct` and `ward_efficiency_pct` are double-counted today." F1's filter removes them. It becomes true once F1 is fixed alone.
- "`way_unallocate` for one pill is wrong." It matches `v1 way:3083-3092`.
- `production/qa/v2-full-regression-audit-sim.md` claims the tribulation has no callers and fighters are fake. Both are out of date.

## 10. Suggested fix order

1. **H1 first**, then **F1 to F8 with F15** in one change, behind the build-JSON comparison test.
2. **A1, A2, A3, A5, A10**: breakthrough stakes.
3. **B1**, then C1 to C3. Re-check realm populations afterwards.
4. **I1 to I5**, using the existing `sim-rules` functions.
5. **E1, D1, A13**: empty items and techniques.
6. **A12**, F10, then the remaining P1s.
