# Post-Wave B Review: Content, Gameplay and Code (Opus, clean room)

**Date:** 2026-12-13 · **Reviewer:** Claude Opus 5.5 (independent; no `WAVE-B-*` file in this folder was read)
**Scope:** the Wave-B working tree (B1–B5 lanes listed in the brief), audited against `HEAD 424313c4d`. Read-only: nothing was run in Godot and nothing was committed.

## Overall verdict: **NEEDS FIXES**

| Severity | Count |
|---|---|
| **P0** | **1** |
| **P1** | **4** |
| **P2** | **8** |
| **P3** | **6** |
| **Total** | **19** |

The one P0 is a regression with a small fix. With tribulation on (the default), **the Lv 110 ascension ending cannot be reached** in the current build.

The P1s are:
- a broken session-to-engine call that makes Post-Seclusion Emergence dead code;
- a repeatable stat and tree-point faucet in the pinnacle "stay" hook;
- a free item side-tree respec (consign, then cancel);
- the 19 "wired" K capstones, which were redesigned rather than wired. This needs a user ruling.

Wave B should not close until the P0 and the first three P1s are fixed and the capstone ruling is taken.

Why the 208/208 GdUnit pass does not cover this: the confirmed P0/P1 code defects all sit at seams where the Wave-B tests call the callee directly or pass a mock. Examples are `eng.trigger_post_seclusion_emergence(...)` in `tests/unit/events/wave_b5_capstones_and_events_test.gd:521-530`, and `{"session": mock_win}` at `:465/:475`. No session-level Wave-B test reaches the emergence call: the `multi_begin("closed_door", {"years": 3})` runs in `wave_b1_session_integration_test.gd:261-311` pause on wake stops at step 1, and the sync `closed_door(5)` at `:662` stops at the bottleneck after 1 season. The production caller path is never exercised.

Tags: **Confirmed** = traced in live code/data. **Plausible** = mechanism confirmed, impact size not measured. **Pre-existing** = the defect predates Wave B and Wave B extends it.

---

## P0

### P0-1 · Code/Gameplay · The Lv 110 ascension ending cannot be reached with tribulation on (regression) · Confirmed
**Evidence**
- `src/gameplay/events/event_resolver.gd:39` declares `session_ref` / `ascension_fn`. `_apply_ascend_upper_realm` (`event_resolver.gd:2619-2628`) routes to `sess.call("attempt_ascension")` only when one of them is set.
- A repo-wide grep finds nothing in `src/` that assigns `resolver.session_ref` or `ascension_fn` (the `*_session_ref` fields in `src/ui/greybox/map_screen.gd` are unrelated). `game_session.gd:522` wires only `kill_npc_fn`. `choose()`'s `resolve_opts` (`game_session.gd:8666-8669`) carries no `"session"`.
- With no session, the resolver falls back to `TribulationRules.is_enabled(_gd)`, which reads the **data config**, not the player's in-session `tribulation_enabled` toggle. The config default is true (`assets/data/tribulation_rules.json:4`, `tribulation_rules.gd:26-27`), so the resolver takes the `requires_trib_gate` branch. A player who turned tribulation off in-session is most likely blocked too. It returns only the line "initiate the Ascension Ritual". This affects both hook choices, now relabelled "Khởi Nghi Thức Phi Thăng" (`assets/data/events_hooks.json`, `ev_hook_pinnacle_hoa_than_110`, and `ev_hook_pinnacle_ascend_revisit` at `:132851`).
- `GameSession.attempt_ascension()` (`game_session.gd:7433`) has **no caller** in `src/ui`, in any command map or in `src/gameplay`. Nothing reads `result.ascension_requires_tribulation`.
- At `HEAD` the same choice ended the life as "ascended" (resolver `died = true` → `choose()` `_end_life`, `game_session.gd:8816-8818`). That ending path now fires only when tribulation is off.

**Root cause:** the routing seam was built and unit-tested with a mock session, but never connected in `GameSession`.

**Fix**
- Don't just assign `session_ref`. `attempt_ascension` uses `_guard(true)`, and `pending_event` is still set during `resolver.resolve` (it is cleared only at `game_session.gd:8798/8807`). A re-entrant call would therefore fail with `event_waiting`.
- Instead, in `choose()`: after `pending_event` is cleared, if `result.ascension_requires_tribulation` is true, call `attempt_ascension()` in the same action and merge its lines and events. Or set a `pending_ascension` flag that the Wave-C UI must consume.
- Add an integration test that drives `choose()` on `ev_hook_pinnacle_hoa_than_110` against a real session with tribulation on.
- Give Wave C an explicit "Phi Thăng" entry in the UI contract.

---

## P1

### P1-1 · Code · Post-Seclusion Emergence never fires in gameplay (wrong argument count) · Confirmed
**Evidence**
- `src/gameplay/session/session_multi_runner.gd:771-780` calls `s.event_engine.call("trigger_post_seclusion_emergence", s.player, s.sheet(), s.rng, s.year, s.season, elapsed_seasons, s._event_extras(...))`. That is 7 arguments.
- The callee is `func trigger_post_seclusion_emergence(player: Character, seasons_secluded: int, opts: Dictionary = {})` at `src/gameplay/events/event_engine.gd:273`.
- `Object.call` with too many arguments raises a call error and returns `null`. The `em_res is Dictionary` branch is skipped, so no event is ever activated.
- All three production callers go through this: sync `closed_door` at `game_session.gd:1955`, and `session_multi_runner.gd:1050/1702/2132`. The feature is dead code. The B5 tests call the engine directly (`wave_b5_capstones_and_events_test.gd:521-530`).

**Fix**

```gdscript
s.event_engine.trigger_post_seclusion_emergence(s.player, elapsed_seasons,
    s._event_extras({"seclusion_seasons": elapsed_seasons}).merged({
        "year": s.year, "season": s.season, "sheet": s.sheet(), "rng": s.rng,
        "has_pending": s.has_pending_event() or s.has_pending_mercy()}))
```

Call it directly, not through `.call`, so the parser checks the argument count. Add a session-level test (`closed_door(3)` → an emergence event is pending).

### P1-2 · Gameplay · The pinnacle "stay" choice is an unbounded faucet of stats and tree points · Confirmed
**Evidence**
- The stay choice of `ev_hook_pinnacle_ascend_revisit` (`assets/data/events_hooks.json:132851`) changed from `tu_vi` (worthless at the pinnacle) to a `quest_boon` with `dao_tam +2`, `khi_van +2` and `tree_points: 1`.
- The hook is `on_season_start`, weight 60, `cooldown_seasons: 12`. It has no `once` flag.
- `event_resolver.gd:2499-2512` **appends** a new boon on every firing (`c.quest_boons.append`, with no dedupe by `quest_id`). It also adds `c.tree_points += 1` every time.
- `StatSheet._add_quest_boon_mods` (`src/gameplay/character/stat_sheet.gd:1040-1052`) applies every boon row, and `add_mod` appends one line per row (`:1172-1174`), so the mods stack.
- The choice's `var_add dao_stele_karma_boons` is never read anywhere in `src/` or `assets/data`, so nothing gates or caps the boon.
- A Hóa Thần at Lv 110 has centuries of lifespan, so one boon every 3 years adds up to hundreds of Đạo Tâm, Khí Vận and tree points at zero cost.
- This breaks the "scale without caps — cost growth is the bound" ruling, because nothing grows in cost. Because of P0-1 the player cannot leave this loop by ascending, so it is the only loop left at Lv 110.

**Fix**
- Make the reward once per life: flag `dao_stele_pinnacle_110` and skip it if already granted.
- Or make `quest_boon` idempotent per `quest_id`: replace the existing boon, and grant `tree_points` only on first grant.
- If the revisit should keep paying out, give it a rising cost or a falling return.

### P1-3 · Gameplay/Code · Free item side-tree respec: consign, then cancel · Confirmed
**Evidence**
- `src/gameplay/economy/market_auctions.gd:370-381`: `consign_item` calls `SideTree.refund_item_tree(c, lot_iid)` as soon as the consignment succeeds. All shared points return to `tree_points` and the item's ranks are erased.
- `cancel_consignment` (`market_auctions_clearing.gd:465-505`) returns the item to the player while the auction is still `announced`, refunds the deposit, and charges **0 penalty**.
- The result is a full item-tree respec with no Linh Thạch fee and no Tẩy Mạch Đan, which skips the costed `side_tree_unallocate` path.
- The same hazard is built into `SideTree.reconcile_orphaned_item_trees` (`side_tree.gd:810-842`). It treats any `owner_id != c.id` as orphaned, and a consigned lot is owned by `auction:<id>`. Reconcile runs on every `interact` and `choose`, and on load (`session_persistence.gd` reconcile block), so the escrowed lot's tree is refunded even without the explicit call.
- The side-tree doc says refunds are for permanent ownership loss only; consignment is not permanent.

**Fix**
- Refund only when a lot settles as sold to someone else. That logic already exists in `_refund_sold_player_lot_trees` (`market_auctions.gd:338`); remove the refund from `consign_item`.
- In reconcile, treat `consigned == true and consignor_id == c.id` (and the `claim:<place>:<player>` unsold-return owner) as not orphaned.
- Add a regression test: consign → cancel → `tree_points` and ranks unchanged.

### P1-4 · Content · The 19 "newly wired" K capstones were redesigned, not wired · Confirmed (needs user ruling)
**Evidence:** in `assets/data/combat_effects.json`, every one of the 19 capstones had an **out-of-fight** designed rule at `HEAD` (`"not_run": true`, with a host of `alchemy`, `equip`, `travel`, `breakthrough`, `npc_ties`, `events`, `world_shrine`, `loot` or `refining`). Wave B **replaced both the rule and its Closes** with combat stat bundles:

| Capstone (line) | Designed rule at HEAD | Wave-B rule |
|---|---|---|
| Every Pill Is Perfect (`:10065`) | Brewing never fails; Closes yield = 1 | Combat pills double potency, cleanse; Closes arts +15% cost |
| Living Arsenal (`:19216`) | +1 artifact slot; Closes +30% thần thức | Per-weapon L5/pierce/art speed |
| Wanderer of Heaven and Earth (`:48547`) | Road encounters; Closes no abode | Art speed, evade, sure escape |
| Rewrite Fate (`:28716`) | Breakthrough rerolls; Closes +10 tâm ma | Once-per-fight refuse-down |
| Heaven's Craftsmanship (`:15015`) | +1 craft quality step | L5 +28, pierce +12, crit mult +35, 18% shield |
| The Student Surpasses You (`:91008`) | Pupil cap and comprehension | Per-active-art L4 and art speed |

The other 13 changed the same way: Carefree Immortal `:5404`, Everything Carried Is Self-Made `:10117`, Hands Stained with Ink `:13746`, Ask and Be Answered `:53246`, Bloodline Sovereign `:54859`, Cultivated among Mortals `:59142`, Every Bond a Root `:63302`, Heaven's Gambler `:68539`, Heaven's Secret `:68914`, Lineage Blessing `:72135`, The Avatar Walks `:88606`, The Faith Never Fades `:89084`, and Wondrous Hand `:96450`. Only Heaven's Rule and You Are the Law changed by read keys alone (`.first.` / `.second.`).

Why this matters:
- **Standing rulings:**
  - "Effects hand-designed, each its own rule" and "the user decides rewrites": hand-designed Effects were rewritten without a ruling.
  - "Modifier vs Effect": Heaven's Craftsmanship and Lineage Blessing are now mostly plain stat lines, i.e. Modifiers dressed as Effects.
  - "Builds are the game": the alchemy, crafting, travel and teacher Ways lost the out-of-fight capstone identity that set them apart.
  - Nine of the 19 now share one template: "trigger (cooldown) → L5 +14..18 for 4 s (+ small linh lực or health)".
- **Desync:** the player-facing Way node data in `assets/data/dao.json` still carries the **old** Closes. For example, `Đan Vô Phế (Every Pill Is Perfect) … Your pill yield per brew is always 1.`, `Vạn Binh Thân (Living Arsenal) … Your artifacts demand 30% more thần thức.`, and `Du Thiên Địa … You cannot own a cave abode or spirit fields.` So the tooltip and the engine disagree on what the player pays.
- Names no longer match effects. "Everything Carried Is Self-Made" now counts weapons, not self-crafted items, and "Every Pill Is Perfect" is no longer about brewing.
- **Compliant parts:**
  - No spatial or environment rules: a regex sweep over the 19 found only the temporal "within 4 s" in Heaven's Secret.
  - Cultivated among Mortals correctly uses Composed/Pressing.
  - All op, trigger and read names except one have engine consumers in `native/fight_core/src` or `src/gameplay/combat`. The exception is P2-1.
  - `site/data/wasm_lib.json` carries the new records.

**Fix**
- Revert the 19 records to their HEAD rules (`not_run: true`), or keep the combat versions only as a **proposal file** for the user to rule on.
- If out-of-fight hosts are wanted, implement them in their host systems (alchemy success, equip slot count, travel encounters, breakthrough reroll). Do not convert them into combat bundles.
- Whatever is chosen, regenerate `dao.json` node text so the Closes match the engine. Stop reporting "0 `not_run` across 954 K" as a completion metric.

Two notes on scope:
- `assets/data/dao.json` is listed in B5 scope but has **no diff** against HEAD.
- The "0 `not_run` across 954 K capstones" claim was not independently verified. `combat_effects.json` still holds 633 `not_run` effects in total, and the K-subset join against `dao.json` was not done.

---

## P2

### P2-1 · Code/Content · Bloodline Sovereign's main record cannot activate · Confirmed (pre-existing feed gap)
`eff:Bloodline Sovereign purity` (`combat_effects.json:54870`) scales on `own.life.blood_purity`. `FighterCompiler` builds `life` from `dao_tam`, `dan_doc`, `age_years` and `skill.*` only (`src/gameplay/combat/fight/fighter_compiler.gd:1266-1283`), and no `.gd` file in `src/` writes `blood_purity`. No generic bridge was found either: the sibling keys `calamity_marks` and `win_streak` are also never written, and the only data-keyed bridge is the `prep.*` one (`build_file_compiler.gd:720-800`), which does not cover Blood Purity. So in real fights the purity scale is always 0, and only the `art_fired` shield record works. "0 not_run" therefore overstates coverage. The older readers Awaken the Bloodline and Dragon Blood are inert for the same reason (pre-existing), as are the `merit`, `renown`, `kill_count` and `calamity_marks` life reads.
**Fix:** feed `blood_purity` (and the other `own.life.*` keys the library reads) in `fighter_compiler.gd`. Add a checker that fails when an effect reads a `life.*` key the compiler never writes.

### P2-2 · Gameplay/UI contract · `net_arbitrage_view` quotes prices with neutral player stats · Confirmed
`src/gameplay/session/query_market.gd:1616/1649/1666` call `EconomyRules.buy_price` / `sell_price` with a hardcoded `mi_luc = 50.0` and standing `0.0`, and pass no `s_pct` sell bonus. Real trades use the player's mị lực, standing and sell bonus (`market.gd:1947`, `EconomyRules.sell_price(..., mi, st, sf, tar, sl, s_pct)`). The view therefore advertises margins the player will not get: it hides real routes for a charismatic seller and shows break-even routes for a poor one. This contradicts its own docstring ("fake gross spreads are never advertised").
**Fix:** take `mi`, `st` and `s_pct` from the same `Market` helpers that `sell_bulk` uses.

### P2-3 · Gameplay (economy) · Sect Treasury turns Contribution into Linh Thạch · Plausible
Treasury slots are minted from nothing and priced at `stone_cost = 0.5 × value` and `contribution_cost = 0.35 × value` (`src/gameplay/sects/sect_economy.gd:515-528`, `sects_members.json treasury_catalog`). Raw goods (herbs, materials) sell back at up to `sr_raw ≈ 0.90 × p × value`. Each slot, each season (3–6 slots), nets roughly 0.4 × value in LT for 0.35 × value in CP. Wave B also adds yearly CP by rank (`session_actions.json sect.stipend_contribution_per_year_by_rank`). Money stays conserved (the sect treasury and market pools pay), but this is a repeatable player LT faucet. Its size is unmeasured.
**Fix:** either mark treasury items `sect_issue` (unsellable, or sold at ≤ `stone_share`), or set `stone_share` at or above the best player sell ratio. Run the economy property test with the treasury lane on.

### P2-4 · Gameplay · No-cooldown build-piece reward on fight end · Plausible
`ev_hook_fight_end_reflection` (`assets/data/events_hooks.json:5671`, `on_fight_end`, weight 10, **no `cooldown_seasons`**) now grants a `build_piece` (`pool: cong_phap`) on success. `_pick_build_piece_cong_phap` (`event_resolver.gd:3035`) rolls `_items.cong_phap` at the realm's top tier and does **not** skip manuals the player already knows. This contradicts the "duplicate-safe" claim, which holds only for the named-artifact pool. The hook is still one weighted roll among the `on_fight_end` pool and subject to the hook pacing, so the exact rate is unmeasured. But it can fire after any fight with no cooldown, so repeated cheap fights can farm top-tier manuals for selling or study. The other 35 retrofits all have cooldowns of 12–18.
**Fix:** add a cooldown (≥ 8 seasons), and skip known or held manuals in the `cong_phap` picker. Fall back to a lower tier or to nothing.

### P2-5 · Gameplay · Synchronous `closed_door(years)` skips the opt-in wake stops · Confirmed
`game_session.gd:1883-1960` stops only on death, companion alerts (`closed_door_stops`) and bottleneck. The new default-ON prefs (`quest_deadline`, `watched_auction`, `upkeep_shortfall`, `heart_demon`) are checked only in the stepped runner (`session_multi_runner.gd:593`, `_check_opt_in_wake_stops`). CLI, advisor and test calls to `closed_door 5` therefore sleep through quest deadlines, watched auctions and upkeep shortfalls, even though `retreat_wake_prefs` says ON.
**Fix:** route sync `closed_door` through `multi_begin` / `multi_step`. Or seed `_multi_run` and call `_check_opt_in_wake_stops` after each season.

### P2-6 · Gameplay (design question) · "Witnessed sect murder" expels the player almost every time · Confirmed
`_is_sect_murder_witnessed` (`game_session.gd:9975`) returns true when the place belongs to the victim's sect, or when **any** living non-beast person other than the player and victim is present. In any populated town this is always true. Combined with `choose_mercy` and `_kill_npc_from_event`, killing a sect-mate who provoked a duel means instant expulsion, with no self-defence context (`sect_members.gd:392-404`: `witnessed_sect_murder` → `expel_member`). The two calls also evaluate enforcement twice; the second is harmless because `sect_id` is cleared.
**Fix:** a witness must be a living member of the victim's sect, or the act must happen on sect ground. Exempt duels the victim started, or downgrade them to a standing penalty.

### P2-7 · Code/UI contract · `Families.register_player_child` is unguarded and has no caller · Confirmed
`src/gameplay/relationships/families.gd:215` has no caller in `src/`, so B4's "heir via child" path cannot be reached until Wave C wires it. Its guards are also too loose:
- no age or realm check: any living non-beast NPC, including a Nguyên Anh elder or a sect head, can be "adopted" as the player's child and so become an heir candidate;
- no relation check (disciple or orphan);
- re-parenting overwrites the child's single parent index (`world_db.gd:2644-2650`, `_kids_set(child_id, parent_id)`), so the previous parent silently loses the child. Their kin ties and lineage are left as they were.

**Fix:** require child age < parent age − N, a realm ≤ the player's, and an existing disciple or orphan tie. Refuse children who already have a living parent unless they are orphaned. Expose it as a costed GameSession action.

### P2-8 · Gameplay · Planted herbs pass to the heir outside the Formula D rules · Plausible (design question)
`_transfer_escrowed_planted_herbs` (`src/gameplay/session/session_succession.gd:1815`) gives **every** planted herb to the heir with no limit. The estate plan applies the breakthrough-main-herb exclusion and the heirloom and misc caps, but these herbs are passed in as `skip_item_ids` and so escape both. A Continue lineage can carry breakthrough herbs across generations by keeping them planted.
**Fix:** apply the `bt_herbs` exclusion (ruin or release those plots), or have the user rule that field crops go with the abode.

---

## P3

### P3-1 · Code · Hardcoded gameplay values (data-driven rule) · Confirmed
| Value | Location |
|---|---|
| `_POST_SECLUSION_EMERGENCE_MIN_SEASONS = 12`, `_HEART_DEMON_WAKE_THRESHOLD = 40.0` | `session_multi_runner.gd:9-10` (and the literal `12` at `game_session.gd:1954`) |
| `REALM_MATCHED_PULSE_WEIGHT_MULT = 3.0` and the `POST_SECLUSION_*` constants | `event_engine.gd:19-23` |
| Poor herb-fit threshold `0.45` | `advisor.gd:3249` |
| Tournament renown `35`, host standing `+6.0`, hostility gate `-30.0` | `evergreen_world_cycles.gd:1933/1949/1853` |
| Abode grade clamp `1..5` | `session_succession.gd` (`abode_reattune_fee`, `_apply_abode_escrow_to_heir`) |
| Build-piece weights `0.25 / 3.0 / 2.5` and grade clamp `1..4` | `event_resolver.gd`, `_pick_build_piece_named` |
| Benchmark realm clamp `0..4` | `game_query.gd:9066` |

The default wake prefs are also duplicated, in `session_multi_runner.gd:514` and `GameSession.DEFAULT_RETREAT_WAKE_PREFS`.
**Fix:** move these into `session_actions.json`, `events_*`, `meta_codex.json` and `sects_members.json`, and read the defaults from one place.

### P3-2 · Code · `choose()` re-runs sect enforcement after every event · Confirmed
`game_session.gd:8836-8839` calls `_evaluate_sect_enforcement()` unconditionally, while every other site gates on a standing drop. A member below the warning line gets the same "formal warning" line after **every** event choice, and `enforcement_warning_season` is rewritten each time.
**Fix:** gate it on a standing drop, as `_pass_season` and `interact` already do.

### P3-3 · Code/UI contract · Two different "power delta" numbers for the same swap · Confirmed
`ItemCard._compare_power_delta` (`item_card.gd:1237`) swaps without slot-capacity or displacement logic. `GameQuery.build_delta` (`game_query.gd:8848`) displaces the current slot holder through `EquipSlots.assign`. The item card and the build-delta panel can therefore show different deltas.
**Fix:** have ItemCard call `build_delta` when a session is available, or share one swap helper.

### P3-4 · Code · ADR-0006 nit: dirtying read in a read-only path · Confirmed, pre-existing
`advisor.gd:3247` (`ingredient_status`) uses `s.db.get_record("places", ...)`, which dirties SoA/colony state (`world_db.gd:1988`). The call predates Wave B, which only added the `, s.db` argument. The `places` lookup on the line after it also uses `get_record`.
**Fix:** use `peek_record` in both.

### P3-5 · Code/UI · Benchmark "win %" counts draws as half-wins · Confirmed
`_run_reference_benchmark_bucket` (`game_query.gd`, before `benchmark_vs_reference`) reports `win_pct = (wins + 0.5 × draws) / n` but labels it a win rate.
**Fix:** rename it `score_pct`, or expose `win_pct` and `draw_pct` separately.

### P3-6 · Code/UI contract (latent) · `attempt_ascension` trusts a sanctuary multiplier supplied by the caller · Confirmed
`src/gameplay/session/game_session.gd:7449-7452`: if `tk_prep` or `tribulation_prep` holds `sanctuary_prep_mult` / `sanctuary_bonus_mult`, its value (clamped to 1.0–1.5) is used as-is. The player need not stand at a `tinh_that` Great Project or pay its fee. The legitimate path is the `elif` branch at `:7453-7461`. There is no frontend caller yet (see P0-1), so this is latent: once Wave C wires the button, any frontend or console could pass `{"sanctuary_prep_mult": 1.5}` for the maximum bonus for free.
**Fix:** drop the caller override and always derive the value from `GreatProjects.breakthrough_pavilion_bonus`. If tests need it, inject it through a test-only seam.

## Wave-C UI contract gaps
A repo-wide grep of `src/ui` and `src/gameplay` finds **no caller** for any of these new Wave-B actions and helpers:
- `attempt_ascension` and `retire_peacefully`. This is what turns P0-1 into a P0;
- `watch_auction` and `set_retreat_wake_prefs`;
- `learn_sect_cong_phap` and `buy_sect_treasury_item`;
- `claim_sect_head_succession` and `challenge_for_sect_head`;
- the three `use_sect_lever_*` actions;
- `atone_sect_expulsion` and `enter_evergreen_tournament`;
- `corroborate_discovery_clue` and `discard_discovery_clue`;
- `unallocate_mastery`, `respec_subtree` and `unallocate_way_node`;
- `SessionSuccession.preview_heir_estate` and `escrow_ascension_heirlooms`. No Ascension reward path calls the second, so the heirloom pool is never filled;
- `Families.register_player_child`.

Until Wave C binds them, these B1/B4 features exist only through the API. Two notes for the binding:
- `GameSession.watch_auction` returns `MarketAuctions.set_watched`'s dict, which has a `message` but **no `lines`**. Every other action returns `lines`, so a generic action-result renderer will show nothing.
- The succession estate options (`priority_item_ids`, `inherit_abode_escrow`, `reattune_abode_escrow` in `succeed_heir` opts) need a picker, because the defaults silently decline re-attunement.

---

## Standing-rulings check
| Ruling | Result |
|---|---|
| PoE build-first / Effects hand-designed / Modifier vs Effect | **Breached** by P1-4 |
| Limitless scaling, cost growth is the bound | **Breached** by P1-2 (no cost growth); the soft-knee preview is labelled "uncapped" (compliant) |
| Hold macro targets / balance depth | Not measured; P2-3 and P2-4 add faucets |
| Weak `tan_tu` start | No Wave-B change observed |
| No spatial or environment combat | Compliant for the 19 capstones. `_run_nonlethal_fight_core_duel` accepts `ground_tags`, but every caller passes `[]` |
| Sustain is king, 30–60 s fights | Several new capstones add regen, cleanse or linh lực return (consistent). Not simulated |
| Fixed continent / seasonal turns / no LLM | Compliant; quest delivery at 0 seasons is consistent with turns |

## Verified OK (no finding)
- **Retained/discarded tu vi split:** `add_tu_vi` returns gross `gained` and a separate `wasted` (`cultivation_rules.gd`), so there is no double subtraction.
- **Closed-door bottleneck:** the early return and the stop at the bottleneck are correct.
- **Stipend:** paid through `MoneyLedger.player_take` from the sect treasury (conserved).
- **Abode re-attune fee:** paid through `player_pay(…, "")`, which burns (a sink).
- **Treasury purchase:** pays the sect through `MoneyLedger`.
- **`retreat_wake_prefs`:** saved additively and loaded with defaults; old saves load safely.
- **Tournament:** settles once per cycle (`player_challenged`); the duel uses a keyed seed and leaves session RNG untouched.
- **Head trial:** gated by the rank and realm checks. A failed trial costs `trial_contribution_cost × fail_contribution_share` (1,500 × 0.5 by default, `sect_members.gd:1234-1250`).
- **`build_piece`:** uses a keyed RNG and is skipped in NPC mode.
- **`ev_a7h_12` traitor gate:** wired through `requires_deserted_or_hostile` and the `sect_leave_hostile` flag.
- **Story `secondary_hooks`:** matching is additive and keeps `once_per_world` and the conditions.
- **`build_delta` and `benchmark_vs_reference`:** clone the Character and use keyed fight seeds (no session-RNG draw). The cache sits in the unserialized `_read_cache`.
- **Fresh-achievement Karma floor:** keys are per id and per stage, with a per-life cap of 6, and `heir_cost` is untouched.

## Coverage and limits
- **Read in full (diff):** `game_session.gd`, `session_persistence.gd`, the wake-stop and emergence parts of `session_multi_runner.gd`, `alchemy.gd`, `market.gd`, `market_auctions.gd`, `event_engine.gd`, `event_resolver.gd`, `karmic_rules.gd`, `families.gd`, and most of `session_succession.gd`.
- **Read in part:** `advisor.gd` (breakthrough soft knee, quest slack, herb fit, craft goals), `game_query.gd` (`build_delta`, benchmark, sect pavilion), `query_market.gd` (arbitrage, travel ETA), and `item_card.gd` (compare).
- **Not opened:**
  - `advisor_focus.diff`;
  - most of `game_query.diff`: `serialize_fight_view` Autopsy DTO, `fight_prep_context`, `diagram_view`, `sect_politics_detail`, `active_evergreen_cycles`;
  - `query_great_projects.gd`;
  - the `great_projects_perks.gd` hunk;
  - `meta_codex.json`;
  - the five Wave-B test files, beyond the seams cited.
- **ADR-0006 pure-peek:** checked by a pattern grep over the B2/B3 diffs (`db.put/add/remove`, `rng.`, purse and tree-point writes, `get_record`), not line by line.
- **Content:** the 19 capstones were diffed in full against HEAD. The event retrofits were inventoried (36 `build_piece` sites, 3 sampled in full); 3 of the 28 changed stories were sampled.
- No tests or Godot runs were made, so every finding is static evidence.
