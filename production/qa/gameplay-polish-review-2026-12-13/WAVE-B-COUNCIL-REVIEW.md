# Post-Wave B Council Review (`WAVE-B-COUNCIL-REVIEW.md`)

**Game:** *Ten Thousand Daos* (*Vạn Đạo Trường Sinh* — Godot 4.7.1)  
**Review Date:** 2026-12-13 (live working tree on disk, clean-room Swarm Council review)  
**Scope:** Full **Code, Gameplay, and Content** audit of Wave B (Lanes B1–B5 + Barrier Sync; `208/208` cases across 25 units PASS, `export_cast_ratings --check` PASS, `verify_wasm.cjs` PASS, `check_event_hooks` 0 orphaned, `check_world_flags` 0 errors, `lint_compiled_builds --check` 0 P0/P1, 0 dead `K` Way capstones).  
**Council Roster:**
- `@council-chair` — Chair, Adversarial Moderator & Working-Tree Verifier
- `@senior-designer` — Lanes B1 + B3 (Turn Clock, `quest_deliver`, `closed_door`, `session_multi_runner` Wake Stops & Emergence, `advisor` / `advisor_focus`)
- `@playtester-rpg` — Lanes B2 + B5 (`build_delta`, `item_card`, `combat_sustain_telemetry`, `SideTree` Ph7, 19 Wired `K` Capstones, `build_piece` Loot, `_db` Pass)
- `@playtester-battler` — Lanes B2 + B1 (`serialize_fight_view` Autopsy DTO, `fight_prep_context` War Room, `diagram_view`, 24-fight `benchmark_vs_reference`, FightCore Duels, Dual-Furnace Alchemy)
- `@playtester-xianxia` — Lanes B1 + B4 + B5 (Ascension Ritual & Peaceful Retirement, Pavilion/Treasury/Enforcement/Headship, Continue-Mode Abode Escrow & Heir Legacy, Lv 110 Hooks, `ev_a7h_12`, Post-Seclusion Stories)
- `@playtester-gsg` — Lanes B1/B2/B3 Integration (`watch_auction`, `continental_auctions_view`, `net_arbitrage_view`, `great_wonders_ledger`, `sect_politics_detail`, `stipend_rank_mult`, `SideTree` Refunds, `search` Guard)

*Verification Legend:* `✔` = Directly verified on disk in the live working tree by `@council-chair`.

---

## 1. Overall Verdict & Summary Counts

### Verdict: **`NEEDS FIXES`** *(Fast Wave B.5 Pre-Wave-C Stabilization Pass — Not `BLOCKED`)*

**Rationale (Unanimous 5–0 Council Consensus):**  
Wave B's session/query/advisor/succession/content architecture is remarkably clean: strict ADR-0006 pure-peek holds across all new `GameQuery` views, Wave A.5's `SideTree` Phase-7 split & ownership-loss refunds landed across every item-exit path, dual-furnace alchemy quotes atomically against `GreatProjects` + `MoneyLedger`, Continue-mode Cave Abode escrow & fresh-achievement Karma floor preserve save-load compatibility, and all 36 `build_piece` retrofits + 28 secondary story triggers compile cleanly.

However, the council verified **2 genuine P0 defects** (a broken live Lv-110 Ascension hook that aborts instead of launching `attempt_ascension()`, and 19/19 newly wired `K` Way capstones showing 100% stale deleted-rule L10n text across EN/VI/zh_CN) plus **16 surgical `XS–S` P1 bugs/exploits** (including 3 newly wired capstones failing/inverting at FightCore runtime, inverted player/foe `evade_count`, missing in-event companion toggle write paths for Wave C's Foreseen War Room, free consumables in nonlethal FightCore duels, double-applied diagrams on fight snapshots, `great_seat` hub misranking in `net_arbitrage_view`, 3 missing upkeep streams in `upkeep_shortfall`, and an infinite Lv-110 `quest_boon` farm). Fixing these **2 P0 + 16 P1s in a tight Wave B.5 pass** before Wave C starts ensures every Wave C UI screen binds to trustworthy, exploit-free contracts.

| Severity | Total | Code | Gameplay | Content | Gate Policy |
|---|---:|---:|---:|---:|---|
| **P0** | **2** | 1 | 0 | 1 | **Must fix before Wave C** |
| **P1** | **16** | 9 | 6 | 1 | **Fix in Wave B.5 pass before Wave C UI binding** |
| **P2** | **10** | 7 | 2 | 1 | Fix in Wave B.5 where `XS` or track explicitly in Wave C |
| **P3** | **1** | 1 | 0 | 0 | Wave B.5 regression test coverage |
| **Total** | **29** | **18** | **8** | **3** | — |

---

## 2. What Wave B Already Nailed (Verified Strengths — Preserve)

1. **Strict ADR-0006 Pure-Peek & Save-Load Safety (`@playtester-gsg`, `@playtester-rpg`, `@senior-designer`):** `continental_auctions_view()`, `net_arbitrage_view()`, `great_wonders_ledger()`, `sect_pavilion_and_treasury()`, `sect_politics_detail()`, `active_evergreen_cycles()`, `benchmark_vs_reference()` (Wilson 95% CI, keyed stream), `build_delta()`, and `combat_sustain_telemetry()` preserve bit-identical `to_dict()` and `rng.state`; `retreat_wake_prefs` and idempotent `SideTree.reconcile_orphaned_item_trees()` persist cleanly on save/load.
2. **Wave A.5 Closure Confirmed Live (`@playtester-rpg`, `@playtester-gsg`, `@playtester-xianxia`):** `SideTree` Phase-1/Phase-7 split (`stat_sheet.gd:520,648,666,758`) + full sell/auction/discard/pawn/barter/quest refund wiring; `game_session.gd:6929,6950` passes `rank` into `CultivationRules.resolve_attempt`; `game_session.gd:2216-2220` passes `current_abs_season` for live Beast Tide hazard; `quest_board.gd:133,239` fixes 1-season rumor lead eviction; `event_resolver.gd:2561` passes `_db` into `DaoWay.roll_glimpse_offer`.
3. **High-Craft Session, Advisor & Succession Core (`@senior-designer`, `@playtester-battler`, `@playtester-xianxia`):** `advisor_focus.gd` projects all 6 seclusion upkeep streams and mirrors `is_safe_seclusion_location()` / `fshare >= 0.50`; `advisor.gd` `dao_node_preview` mirrors the $C^1$ soft knee (`6.0pp`) + `>10pp` backlash mitigation and collapses `craft_group`/`equip_group` alerts; `alchemy.gd` dual-furnace `quote_batch()` prevents mid-batch starvation atomically; Continue-mode Cave Abode escrow, Heir Estate Priority Picker, partial `MapKnowledge`/ties/GP patronage, and Gen 2+ fresh-achievement Karma floor are cleanly architected.
4. **Content Hygiene (`@playtester-rpg`, `@playtester-xianxia`):** `0` remaining `not_run` `K` Way capstones in `dao.json`, `0` spatial/env words across all 19 capstones, all 36 `build_piece` retrofits (`14 named / 10 set_piece / 6 cong_phap / 6 diagram_manual`) cleanly wired, `ev_a7h_12` gated on hostile/deserted leave, and 28 `secondary_hooks` stories + Post-Seclusion Emergence cleanly live.

---

## 3. Master Wave B Findings (Categorized by Severity & Dimension)

### P0 — Ship-Blocking Defects Before Wave C (2 Items: 1 Code, 1 Content)

#### [WB-P0-01] `Code` (Lanes B1/B5) — Lv 110 Hook Choice *"Khởi Nghi Thức Phi Thăng"* NEVER Launches `attempt_ascension()` `✔`
- **Source:** `@playtester-xianxia` (#31)
- **Verified Evidence:**
  - `src/gameplay/session/game_session.gd` `✔` — **0 assignments** to `resolver.session_ref` or `resolver.ascension_fn`, and `choose()` (`L8666-8676`) never passes `session`/`ascension_fn` in `resolve_opts`.
  - `src/gameplay/events/event_resolver.gd:2627-2658` `✔` — When picking *"Khởi Nghi Thức Phi Thăng — Ứng Cửu Thiên Phi Thăng Kiếp"* in `ev_hook_pinnacle_hoa_than_110` or `ev_hook_pinnacle_ascend_revisit` with `tribulation_enabled == true`, `_apply_ascend_upper_realm()` falls through to `requires_trib_gate` (`L2653`), sets `ascension_requires_tribulation = true`, and aborts while `choose()` clears the event without running Ascension.
  - **Deadlock trap:** Even if `session_ref` were set, `attempt_ascension()` (`game_session.gd:7434` `✔`) calls `_guard(true)` which rejects while `has_pending_event() == true` — and `choose()` does not clear `pending_event` until `L8807` `✔` (after `resolver.resolve()` returns).
- **Concrete Fix (`S`):** In `GameSession.choose()`, right after clearing `pending_event = {}` (`L8808`), check `bool(result.get("ascension_requires_tribulation", false))` and invoke `attempt_ascension()`, merging its `lines`, `ascended`, `final_ending`, and `tribulation` into `choose()`'s return dict.

#### [WB-P0-02] `Content` (Lane B5) — All 19 Newly Wired `K` Way Capstones Have 100% Stale L10n Text (`en`, `vi`, `zh_CN`) `✔`
- **Source:** `@playtester-rpg` (#34)
- **Verified Evidence:** `assets/data/l10n/{en,vi,zh_CN}/combat_effects.json` `✔` were untouched when `assets/data/combat_effects.json` replaced the 19 `not_run` world/crafting rules with live FightCore combat rules. All 19/19 entries still display the **old deleted rules & Closes** (e.g., *Every Pill Is Perfect* still says *"Your pill brewing never fails. Closes: pill yield is always 1"*; *Living Arsenal* still says *"+1 artifact equipped beyond normal slot limit"*; *Bloodline Sovereign* still says *"Blood Purity adds 1:1 to highest element's stack purity"*).
- **Concrete Fix (`S`):** Update all 19 `records.<Capstone>.summary` strings across `assets/data/l10n/{en,vi,zh_CN}/combat_effects.json` to accurately describe the live FightCore rules & Closes (after fixing `WB-P1-16`).

---

### P1 — Must-Fix Before Wave C UI Wiring (16 Items: 9 Code, 6 Gameplay, 1 Content)

#### A. Code P1s (9)

1. **[WB-P1-01] `Code` (B2) — `_build_autopsy_summary()` Inverts `evade_count` ↔ `foe_evade_count` on Every Real Fight `✔`**
   - **Evidence:** `native/fight_core/src/fight_engine.hpp:3682,3693,3739` emits `LK_EVADE` with `side = dfn` and `other = ""`. `src/gameplay/session/game_query.gd:5441-5446` `✔` falls back to `ev_side = other_u` when `other` is empty — flipping A ↔ B on every live fight!
   - **Fix (`XS`):** Default `ev_side = side_u` (only honoring `other` if explicitly `"A"`/`"B"`) and add a real `FightBackend.run()` regression test.

2. **[WB-P1-02] `Code` (B2 / Wave C Blocker) — Foreseen War Room Companion Toggles Have ZERO In-Event Write Path `✔`**
   - **Evidence:** `game_query.gd:6051-6145,6277` exposes `companions` (`can_toggle: true`, `can_deploy: true`, `beast_active`, `deploy_overrides`) for `FightPrepOverlay` (which opens while `has_pending_event() == true`), yet `toggle_beast_active()` (`game_session.gd:5255`) and `set_colony_deploy()` (`L5466`) call `_guard_companion_action(false)` (`L5215-5234`), hard-refusing on `event_waiting`. No `set_fight_prep_beast_active` / `set_fight_prep_colony_deploy` actions exist.
   - **Fix (`S`):** Add `set_fight_prep_beast_active(beast_id, active)` and `set_fight_prep_colony_deploy(colony_id, count)` gated by `_guard_prep_context()`, storing per-fight overrides on `_fight_prep_talismans["beast_active"]` / `["deploy_overrides"]` (cleared on fight settlement).

3. **[WB-P1-03] `Code` (B2) — `serialize_fight_view()` Double-Applies `FORESEEN` Diagram Onto Snapshot Profiles `✔`**
   - **Evidence:** `src/gameplay/session/game_query.gd:5509-5512,5617,5840` `✔` calls `Diagrams.compile_read_info(s.gd, s.db, a_char, a, player_sheet)` — which mutates `a` via `Diagrams.apply()` with hardcoded `FORESEEN` even when called from `fight_view_from_snapshot()` on an already-compiled profile or during an `ambush`/`blind` fight (`L5617` hardcodes `player_foreseen_preset`).
   - **Fix (`S`):** Honor `extra.get("situation", fight_prep.get("situation", "foreseen"))` when resolving preset/situation, and read diagram info without re-mutating an already-compiled `FighterProfile`.

4. **[WB-P1-04] `Code` (B2) — `combat_sustain_telemetry()` Hides Negative `cost_red` Closes & Omits Effect-Granted Caps `✔`**
   - **Evidence:** `src/gameplay/session/game_query.gd:8647` `✔` clamps `cost_red_eff` with `clampf(..., 0.0, k.cost_red_cap)` (hiding `-0.15`/`-0.20` Close penalties that `fight_engine.hpp:3462` genuinely applies), and `L8676,8724,8726` `✔` omit `_profile_always_mod_sum` for `evade`, `crit`, and `L1..L5`.
   - **Fix (`XS`):** Use `minf(..., k.cost_red_cap)` (clamping `1.0 - cost_red_eff >= 0.0`) and add `_profile_always_mod_sum` for `evade`, `crit`, and `L1..L5`.

5. **[WB-P1-05] `Code` (B3) — `upkeep_shortfall` Wake Stop Misses 3 of 6 Upkeep Streams (`advisor_focus.gd` Drift) `✔`**
   - **Evidence:** `src/gameplay/session/session_multi_runner.gd:537-590` `✔` checks only Cave Abode, MapWorks, Formations, and Beasts — omitting **Residence rent**, **Own-Ground Great Project upkeep**, and **Insect Colony feed** (all included in `advisor_focus.gd:838-972`), gating Abode/MapWorks on `s.knowledge != null`, and ignoring `hatched_this_season`. Players see a red shortfall preview, yet seclusion never wakes before their GP lapses or colonies starve.
   - **Fix (`XS`):** Share a single upkeep-projection helper between `advisor_focus.gd` and `session_multi_runner.gd`.

6. **[WB-P1-06] `Code` (B1/B3) — Stepped `ClosedDoor` / `RetreatUntilRipe` Accumulate Raw Discarded `tu_vi` Instead of `retained_tu_vi` `✔`**
   - **Evidence:** `src/gameplay/session/session_multi_runner.gd:1005,1054-1056` `✔` still sums raw `p.get("tu_vi", 0.0)` and prints the untracked `"excess tu vi was lost"` line instead of tracking `retained_tu_vi`/`discarded_tu_vi` emitted by `_pass_season()`.
   - **Fix (`XS`):** Accumulate `retained_tu_vi` & `discarded_tu_vi` on `s._multi_run` in both `_multi_step_closed_door` and `_multi_step_retreat_until_ripe` and expose both in step/summary outputs.

7. **[WB-P1-07] `Code` (B3) — `RetreatUntilRipe` Ignores `companion_alert` & `watched_auction` Uses Unmasked `Travel.plan()` `✔`**
   - **Evidence:** `session_multi_runner.gd:1668-1671` omits `closed_door_stops` (`companion_alert`), and `L667-671` calls `Travel.plan(..., "ground")` ignoring `s.knowledge` & `season_time_used` (diverging from `advisor.gd:827`).
   - **Fix (`XS`):** Mirror `closed_door_stops` in `_multi_step_retreat_until_ripe` and switch `watched_auction` ETA to `Travel.estimate_journey_risk(..., s.knowledge, s.season_time_used)`.

8. **[WB-P1-08] `Code` (B1/B4) — `SessionSuccession.escrow_ascension_heirlooms()` Has 0 Callers in `src/` `✔`**
   - **Evidence:** Repo-wide grep `✔` confirms `escrow_ascension_heirlooms()` is defined in `session_succession.gd` with **0 callers**. `game_session.gd:7568-7589` never materializes `tk.reward_choices` on 4-wave Ascension victory, leaving all 8 hand-crafted Ascension boss treasures unreachable in live play.
   - **Fix (`S`):** Before `_end_life("ascended", ...)` in Continue mode on non-bypassed victory, materialize 1–2 items from `tk.reward_choices` into `db` and pass their IDs to `SessionSuccession.escrow_ascension_heirlooms(self, ids)`.

9. **[WB-P1-09] `Code` (B2) — Sect Query DTO/Action Drift (`sect_pavilion_and_treasury` & `sect_politics_detail` + Treasury Carry Cap) `✔`**
   - **Evidence:**
     - `src/gameplay/session/game_query.gd:9131-9138` `✔` computes `affordable` without `rank_ok`, `already_purchased` (`mrec["treasury_bought_slots"]`), or `hostile_or_expelled`, and `game_session.gd:9680-9762` calls `db.add("items", ...)` bypassing `Market.cargo_capacity` & `market.add_or_merge()`.
     - `src/gameplay/session/game_query.gd:9273-9295` `✔` evaluates `LEVER_VASSAL_DECREE` against `soothe`'s LT/CP cost — falsely locking free `"press"` (`0 LT / 0 CP`) — and `L9249-9271` lists targets already at `"war"`/`"truce"` with Thiên Xu Tông.
   - **Fix (`S`):** Expose `rank_ok`, `already_purchased`, `hostile_or_expelled`, and `can_purchase` on Treasury slots; enforce `Market.cargo_capacity` + `market.add_or_merge()` on Treasury buys; expose per-mode availability (`press` free, `soothe` priced) on `lever_vassal_decree`; filter Thiên Xu war/truce targets from `sect_politics_detail()`.

#### B. Gameplay P1s (6)

10. **[WB-P1-10] `Gameplay` (B1/B2) — `_run_nonlethal_fight_core_duel()` Grants Free Infinite Consumables + Free Laid Diagram & Discards `fight_view` `✔`**
    - **Evidence:** `src/gameplay/session/game_session.gd:10027-10055` `✔` compiles `fp_a = _effective_fight_prep("foreseen")` without `exclude_consumables: true`, never settles used talismans/Phù Bảo/belt pills, calls dry-run `Diagrams.compile_read` (`0 LT` for 100% Laid bonus), falls back to `sh_a` if `builds == null` (`L10028`), and discards `fres.log_rows` without returning `fight_view` for Wave C replay.
    - **Fix (`S`):** Enforce clean **pure-arena rules** (`exclude_consumables: true`, carried diagram — matching Power Rankings & `benchmark_vs_reference`, eliminating free-consumable abuse) OR settle consumables + lay fuel; build `StatSheet.build(enemy, ...)` fallback; and attach `fight_view = GameQuery.serialize_fight_view(...)`.

11. **[WB-P1-11] `Gameplay` (B2) — `_enemy_intel_summary()` Leaks Full Enemy Dossier on `ambush`/`blind` & Mislabels Formation Preset `✔`**
    - **Evidence:** `game_query.gd:5873-5936,6148-6220` never passes `sit` into `_enemy_intel_summary()` or `_fight_prep_formation_presets()`, leaking full Divine Sense combat breakdown on Ambushes and marking the **Foreseen** preset active when `diagram_preset_ambush` actually runs.
    - **Fix (`XS`):** Pass `sit` into both helpers (`hidden: true` on `blind`, veiled name/realm-only dossier on `ambush`, `can_switch: sit == "foreseen"`, active preset matching `sit`).

12. **[WB-P1-12] `Gameplay` (B1) — `claim_sect_head_succession()` Bypasses Combat Duel Against Living Contender `✔`**
    - **Evidence:** `src/gameplay/session/game_session.gd:9767-9787` `✔` calls `SectMembers.promote_to_head()` directly during `pending_head_succession`, dethroning a living `npc_elder` interim caretaker (`contender_id`) with zero combat trial and rendering `challenge_for_sect_head()` strictly dominated.
    - **Fix (`XS`):** Restrict `claim_sect_head_succession()` to genuinely uncontested/vacant seats (`leader_id == ""` and no living `contender_id`); otherwise require `challenge_for_sect_head()`.

13. **[WB-P1-13] `Gameplay` (B4) — `_transfer_escrowed_planted_herbs()` Smuggles Pre-Aged Breakthrough Main Herbs & Ignores Heir Plot Cap `✔`**
    - **Evidence:** `src/gameplay/session/session_succession.gd:1815-1856` `✔` transfers all non-bound planted herbs to the heir without checking `Market.breakthrough_main_herbs(s.gd)` (bypassing Formula D's breakthrough-herb exclusion by planting 60y/100y herbs before death) and assigns `next_plot += 1` unboundedly without clamping to `HerbField.plot_count(heir, gd)`.
    - **Fix (`S`):** Exclude `breakthrough_main_herbs` (or cap inherited breakthrough herbs to seedling age `<= 10y` so family gardens stay thematic without breaking aging scarcity) and clamp transferred plots to `HerbField.plot_count(heir, gd)`.

14. **[WB-P1-14] `Gameplay` (B2) — `net_arbitrage_view()` Misranks `great_seat` Below `town` & Ignores Settlement Shelf Caps / Pool Share `✔`**
    - **Evidence:** `src/gameplay/session/query_market.gd:1483-1484` `✔` checks invalid kind `"sect"` instead of `"great_seat"` (`rk = 0 < town = 1`), injecting a `10.5%` phantom spread penalty & `2×` excess slippage on every Great Sect market without a city. `L1607-1612` `✔` computes `avail_units` from the full multi-region pool `b_pool[gid]` ignoring `Market.restock_raw()`'s settlement `share = w_place / tot_w` and shelf caps (`herb_max = 6`, `material_max = 20`) — advertising up to `5×` phantom herb profit.
    - **Fix (`S`):** Rank hubs by `economy.json` `w_place`/`mg_buy` (`city`/`great_seat` top tier), cap `avail_units` with exact `restock_raw()` `share` + `herb_max`/`material_max`, and surface `wallet_blocked` when `wallet_units == 0`.

15. **[WB-P1-15] `Gameplay` (B5) — Repeatable Infinite Stat & Đạo Đồ Point Farm + Dead `dao_stele_karma_boons` Var in `ev_hook_pinnacle_ascend_revisit` `✔`**
    - **Evidence:** `assets/data/events_hooks.json:132898-132926` is repeatable every 12 seasons (`cooldown_seasons: 12`), and `src/gameplay/events/event_resolver.gd:2499-2512` `✔` appends `quest_boon` (`quest_id: "dao_stele_pinnacle_110"`) and adds `c.tree_points += 1` with **zero `quest_id` deduplication** — idling at Lv 110 farms infinite `+2 dao_tam`, `+2 khi_van`, and `+1 tree_point` every 3 years! Meanwhile `dao_stele_karma_boons` has `0` readers in `src/`.
    - **Fix (`XS`):** Deduplicate `quest_boon` by `quest_id` (skipping `tree_points` + `mods` on repeat, keeping `-6 tam_ma`) and wire `dao_stele_karma_boons >= 1` (`+1` capped Karma in `fresh_achievement_karma`) or remove the dead var.

#### C. Content P1 (1 Bundle — 3 Broken Capstones)

16. **[WB-P1-16] `Content` (B5) — 3 Newly Wired `K` Capstones Compile Cleanly Yet Fail or Invert at FightCore Runtime (`assets/data/combat_effects.json`) `✔`**
    - **Source:** `@playtester-rpg` (#34)
    - **Verified Evidence:**
      - **(a) `Hands Stained with Ink` (`ky_craft`):** Places `talisman_fast: 1` inside the same mod dict as `"kind": "art"` `✔`. `fight_engine.hpp:5948` `✔` queries `m(owner, MK_TALISMAN_FAST, nullptr)` (`ctx == nullptr`), which `effect_runner.hpp:1189-1192` rejects 100% of the time (`talisman_fast` is dead). **Fix (`XS`):** Split into `{"mod": {"talisman_fast": 1, "status_chance": 15}}` + `{"mod": {"L4": 15, "kind": "art"}}`.
      - **(b) `The Faith Never Fades` (`than`):** Sets `ward_bill: -20` `✔` claiming *"-20% ward linh lực upkeep"*, but `defence_path.hpp:224` `✔` ONLY reads `MK_WARD_BILL` on the **attacker** (`f.m(att, MK_WARD_BILL, nullptr)` multiplying the **defender's** `bill_up`) — **giving your opponent a 20% ward Qi discount when you hit them!** **Fix (`XS`):** Add defender-side ward-bill reduction in `defence_path.hpp` OR replace with a live self-sustain mod (e.g., `gain_qi` on `ward_absorbed`).
      - **(c) `Bloodline Sovereign` (`huyet`):** Scales `+0.6% stack_more` & `+0.08% leech_hp` off `own.life.blood_purity` `✔`, which has **0 code hits in `src/` and `native/`** `✔` (always `0.0`). **Fix (`XS`):** Scale off an active live signal (e.g., missing-HP share or an in-fight `hp_paid` counter) or populate `blood_purity` in `FighterCompiler`.

---

### P2 — Polish & Wave C Integration Seams (10 Items: 7 Code, 2 Gameplay, 1 Content)

1. **[WB-P2-01] `Code` (B2) — `benchmark_vs_reference()` Consumable Inconsistency & Cache Key (`game_query.gd:9068-9085`):** Pass `{"exclude_consumables": true}` (matching Power Rankings; surface `exclude_consumables: true` in DTO) and include `c.skill_level("tran_phap")` in `hash_input` (`XS`).
2. **[WB-P2-02] `Code` (B2) — `ItemCard._count_matching_mods()` Over-Counts `matched_art_count` & `build_delta()` Seams (`item_card.gd:1209-1234`, `game_query.gd:8765-8918`):** Deduplicate distinct matched art indices (3 mods on 4 arts should report `4`, not `12`); include `pending_masteries` mods and optional `replace_item_id` in `build_delta()` (`XS`).
3. **[WB-P2-03] `Code` (B5) — `build_piece` `cong_phap` Pool Duplicate Safety & Variant-Root Bias (`event_resolver.gd:2878-2890,3035-3054`):** Skip already-known/owned `cong_phap` templates and include `c.linh_can.variants` in `_extract_build_piece_signals` (`XS`).
4. **[WB-P2-04] `Code` (B1/B2) — `continental_auctions_view()` ETA & `watch_auction()` `"lines"` (`query_market.gd:1346-1350`, `game_session.gd:8351-8360`):** Account for `ceil(season_time_used + travel_s)` in `can_arrive_in_time` (matching `advisor.gd:827-831`) and include `"lines"` on `watch_auction()` return dict (`XS`).
5. **[WB-P2-05] `Code` (B1) — Tiny `game_session.gd` Config/Season Params (`L9698,9454`):** Read `hostile_threshold` from `sect_members.config()` (not `enforcement_config()`) in `buy_sect_treasury_item()`, and pass `season_index()` into `sect_members.leave()` in `leave_sect()` (`XS`).
6. **[WB-P2-06] `Code` (B1) — Sync `closed_door(years)` Opt-In Wake Stops (`game_session.gd:1887-1968`):** Run `_MultiRunner._check_opt_in_wake_stops()` inside sync `closed_door()` so scripted/CLI retreats match stepped UI retreats (`XS`).
7. **[WB-P2-07] `Code` (Mandatory Wave C UI Seams Checklist):**
   - Expose `Families.register_player_child()` (`adopt_disciple_as_child()` + opt-in `dao_lu` heir-birth event) and `GameQuery.preview_heir_estate()`.
   - Expose `QuestService.board_rumor_leads()` in `GameQuery` (`game_query.gd:8068`) so regional Major leads appear on Wave C Quest Boards.
   - Surface projected `yearly_stipend_lt` & `yearly_stipend_cp` in Sect Hall DTOs (`stipend_rank_mult`).
   - Add pure-peek `GameQuery.modal_action_preflight(s, action_id)` for Wave C's `⏳ N Seasons` modal badges & conflict guards.
   - Add EN/VI/zh_CN strings for `alert.craft_group.{title,body}` & `alert.equip_group.{title,body}` (`advisor.gd:3519,3613`) and label `ClosedDoor` `cost["linh_thach"]` as projected *"Upkeep"* in `map_screen.gd:12684`.
8. **[WB-P2-08] `Gameplay` (B1/B3) — `deliver` Stage Counted as 1 Season in `QuestRules.estimate_remaining_seasons()` (`quest_rules.gd:262-274`):** Set `rem_work = 0` for `kind == "deliver"` (matching 0-season `quest_deliver`) while keeping Formula A reward budgeting intact (`XS`).
9. **[WB-P2-09] `Gameplay` (B1) — Remote Sect Treasury / Scripture Pavilion Shopping (`game_session.gd:9603,9680-9762`):** Confirm/enforce sect-location check on `buy_sect_treasury_item()` and `learn_sect_cong_phap()` so players cannot shop their sect vault from across the continent (`XS`).
10. **[WB-P2-10] `Content` (B5) — Asymmetric `on_leave_sect` Hook Gating (`assets/data/events_hooks.json`):** Add `requires_deserted_or_hostile: true` to `ev_a7h_13` and `not has_flag("sect_leave_hostile")` to warm farewells (`ev_a7h_11`, `ev_b6_34`) so `-50` deserters stop receiving tearful 3-mile send-offs (`XS`).

---

### P3 — Wave B.5 Regression Test Additions (1 Item)

1. **[WB-P3-01] `Code` (B1–B5) — Targeted Regression Cases:** Add GdUnit4 tests covering: (a) Lv-110 hook choice launching `attempt_ascension()` + `escrow_ascension_heirlooms()` on 4-wave victory, (b) `evade_count` orientation on a real `FightBackend.run()` fight, (c) all 3 fixed capstones (`Hands Stained with Ink`, `The Faith Never Fades`, `Bloodline Sovereign`) firing live in FightCore, (d) `quest_boon` `quest_id` deduplication, (e) `upkeep_shortfall` wake on Residence/GP/Insect Colonies, (f) `great_seat` hub arbitrage + shelf cap, and (g) `vassal_decree("press")` available at `0 LT / 0 CP`.

---

## 4. Recommended Wave B.5 Fix Split (Fast Pre-Wave-C Pass)

All **2 P0 + 16 P1s** split cleanly into **3 non-overlapping parallel lanes** before Wave C starts:
- **Lane B5-Combat & Buildcraft:** `WB-P0-02` (sync 19 `K` capstone EN/VI/zh_CN L10n), `WB-P1-16` (fix 3 capstone FightCore rules), `WB-P1-01` (`evade_count` orientation), `WB-P1-02` (in-event `set_fight_prep_beast_active`/`colony_deploy`), `WB-P1-03` (`serialize_fight_view` snapshot situation/no double-apply), `WB-P1-04` (`combat_sustain_telemetry` negative `cost_red` + always-mod caps), `WB-P1-10` (pure-arena `_run_nonlethal_fight_core_duel` + `fight_view`), `WB-P1-11` (`_enemy_intel_summary` `ambush`/`blind` gating), `WB-P2-01..03`.
- **Lane B5-Session, Succession & Ascension:** `WB-P0-01` (wire Lv-110 hook → post-clear `attempt_ascension()`), `WB-P1-08` (materialize + `escrow_ascension_heirlooms()` on 4-wave victory), `WB-P1-12` (`claim_sect_head_succession` uncontested-only guard), `WB-P1-13` (`_transfer_escrowed_planted_herbs` bt-herb cap + `HerbField.plot_count` clamp), `WB-P1-15` (`quest_boon` `quest_id` dedupe + `dao_stele_karma_boons`), `WB-P2-05`, `WB-P2-09`, `WB-P2-10`.
- **Lane B5-MultiRunner, Market & Sect Queries:** `WB-P1-05` (shared 6-stream upkeep helper), `WB-P1-06` (stepped `retained_tu_vi`/`discarded_tu_vi`), `WB-P1-07` (`RetreatUntilRipe` `companion_alert` + `watched_auction` `estimate_journey_risk`), `WB-P1-09` (`sect_pavilion_and_treasury` + `sect_politics_detail` DTO/action parity + cargo cap), `WB-P1-14` (`net_arbitrage_view` `great_seat` rank + `restock_raw` shelf caps), `WB-P2-04`, `WB-P2-06`, `WB-P2-07` (Wave C helper seams), `WB-P2-08`.
