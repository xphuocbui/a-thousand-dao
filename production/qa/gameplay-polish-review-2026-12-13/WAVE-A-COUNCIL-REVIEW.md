# Post-Wave A Council Review (`WAVE-A-COUNCIL-REVIEW.md`)

**Game:** *Ten Thousand Daos* (*Vạn Đạo Trường Sinh* — Godot 4.7.1)  
**Review Date:** 2026-12-13 (live working tree `git diff` against `HEAD`, clean-room Swarm Council review)  
**Scope:** Full **Code, Gameplay, and Content** audit of Wave A (Lanes A1–A5 + Barrier Sync: 116 changed files; 163/167 GdUnit4 suites / 1,245+ cases green; `verify_wasm.cjs` PASS; `export_cast_ratings --check` PASS; `compile_parity_export --check` same).  
**Council Roster:**
- `@council-chair` — Chair, Adversarial Moderator & `HEAD`/Working-Tree Verifier
- `@playtester-battler` — Lane A1 (Combat Telemetry, Native/WASM/C Parity, Preflight, Diagrams, Artifacts)
- `@playtester-rpg` — Lane A2 (SideTree, Respec, Dynamic 301-Way Affinity, `tay_mach_dan`, Đạo Đồ `pending` Notables)
- `@playtester-xianxia` — Lane A3 (C¹ Soft-Knee `q_extras`, Ascension Tribulation & 8 Bosses) + A4 Xianxia Authenticity
- `@playtester-gsg` — Lanes A4 + A5 (Sect Politics/Economy/Great Projects, Evergreen Cycles, Quests, Discovery, Travel)
- `@senior-designer` — Cross-Cutting Cohesion, Progression/Pacing & Wave B Integration Seams

*Verification Legend:* `✔` = Directly verified on disk in the live working tree by `@council-chair`.

---

## 1. Overall Verdict & Summary Counts

### Verdict: **`NEEDS FIXES`** *(Fast Wave A.5 Pre-Wave-B Cleanup Pass — Not `BLOCKED`)*

**Rationale (Unanimous 5–0 Council Consensus):**  
Wave A's core architecture across all five lanes is genuinely strong and requires **zero structural rework**. Native/WASM/C 3-backend combat telemetry parity (`log_enabled` determinism preserved), the user's smooth $C^1$ soft-knee `q_extras` log curve (`knee = 6.0pp` + `>10pp` backlash mitigation), all 8 Ascension Tribulation bosses (0 missing arts/effects, authentic Dao Heart & `tam_ma` scaling), all 11 resolved Đạo Đồ `pending` notables, cumulative Great Project patronage, `Discovery` auto-debunk + `MoneyLedger`-conserved corroboration, and `Travel` Safe Roads A* routing are all well-engineered.

However, the council verified **1 genuine Code P0** (live `StatSheet` Phase-1 ordering bug breaking extra-slot item Side-Trees and item-swap previews right now) and **15 surgical `XS–S` P1 bugs/exploits/content leaks** (including Sect Treasury leaking pre-aged breakthrough main herbs, free Rule-28 challenge spam, preview-only Beast Tide hazard, infinite `corroborate_clue` stacking, wiped Tournament reputation, dead hostility gate, dead `DaoWay` scopes, dead `insect_colonies` preflight branch, and duplicate warscore mutators). Fixing these **1 P0 + 15 P1s in a tight Wave A.5 pass before Wave B begins** prevents Wave B `GameSession`/UI wiring from baking double-writes, exploits, and stale caches into the frontend.

| Severity | Total | Code | Gameplay | Content | Gate Policy |
|---|---:|---:|---:|---:|---|
| **P0** | **1** | 1 | 0 | 0 | **Must fix before Wave B** |
| **P1** | **15** | 8 | 4 | 3 | **Fix in Wave A.5 cleanup pass before Wave B wiring** |
| **P2** | **10** | 6 | 2 | 2 | Fix in Wave A.5 where trivial (`XS`) or hand off explicitly to Wave B |
| **P3** | **2** | 2 | 0 | 0 | Wave A.5 / Wave B hygiene & regression tests |
| **Total** | **28** | **17** | **6** | **5** | — |

---

## 2. What Wave A Already Nailed (Verified Strengths — Preserve)

1. **Lane A1 — Strict 3-Backend Native Telemetry Parity & `log_enabled` Determinism (`@playtester-battler`):** `fight_engine.hpp` emits `LK_FATIGUE`, `LK_EVADE`, `LK_RHYTHM`, capped `LK_MISS` + `art_miss_summary`, and 15-col `LK_HIT` with zero RNG/sim writes under `if (log_enabled)`. C++, C API (`fight_c_internal.hpp`), and WASM (`fight_wasm_api.cpp`) export identical fields; `has_user_guard` cleanly bypasses all 6 hardcoded AI heuristics without altering default behavior; `fire-undying-ember-lantern` (`long-burn-light`) leaves `0` unmodelled `reserve_arts`; `nguyen_to` `exclude_roles: ["ring", "necklace"]` is enforced natively; `_VARIANT_ROOT_MIN_PURITY = 0.0` matches `BuildFileCompiler._root_gate`.
2. **Lane A2 — Clean `tay_mach_dan` Decoupling & Zero Pending Đạo Đồ Notables (`@playtester-rpg`):** All 11 `pending` notables in `dao_do_map.json` resolved (`0` pending remain) with all 7 target stats live; `tay_mach_dan` cleanly separated from `tay_tuy_dan` with `consume()` guard (`pill_effects.gd:41-42`) and EN/VI/zh_CN L10n; clean respec & orphan-refund domain APIs.
3. **Lane A3 — Smooth $C^1$ Soft-Knee `q_extras` & Authentic 4-Wave Ascension (`@playtester-xianxia`, `@senior-designer`):** `cultivation_rules.gd:240-262` implements $C^1$ `knee = 6.0pp` (`9.06pp` at raw 10, `11.50pp` + `33.3%` backlash mitigation at raw 15 — honoring Rulings #2 & #3 with zero flat wall); `inspect_loadout_warnings()` delivers boss-secret omen checklists (`tribulation_rules.gd:575-754`); all 8 Ascension bosses compile with 0 missing arts/effects and 0 spatial/env mechanics.
4. **Lanes A4 & A5 — Systemic GSG & Sect Foundations (`@playtester-gsg`, `@playtester-xianxia`):** Cumulative seasonal Great Project patronage (`great_projects_sim.gd:799-840`), JSON-scaled diplomacy costs + 3 strategic levers, Enforcement Hall expulsion, Scripture Pavilion catalog, `Discovery` auto-debunk with conserved fees, `Travel` `safe_roads` A* + fog-of-war masking, and live Evergreen Auction/Tournament architecture.

---

## 3. Master Wave A Findings (Categorized by Severity & Dimension)

### P0 — Ship-Blocking Regression (1 Item)

#### [WA-P0-01] `Code` (Lane A2) — `SideTree` Active-Loadout Gate Breaks in `StatSheet` Phase-1 Ordering, Item-Swap Previews & `sheet == null` Queries `✔`
- **Source:** `@playtester-rpg` (#22)
- **Verified Evidence:**
  - `src/gameplay/character/stat_sheet.gd:519-520` `✔` — `SideTree.add_mods_to_sheet(c, gd, db, sheet)` runs in **Phase 1**, *before* Masteries, Ways, Perks, Formations, Traits, Techniques, Capabilities (Cap #2 `than_thuc_pct`), Sect Halls (Ph2–6), and Ph7 base-slot gear. `SideTree.collect_mods` (`src/gameplay/dao_do/side_tree.gd:892` `✔`) evaluates `_controlled_item_set` on that incomplete sheet, falsely treating Ph2–7 extra-slot treasures as overflow and silently dropping their item Side-Tree mods. Conversely, `item_blade`/`item_vessel` `than_thuc_pct` tagged `KIND_TREE` (`side_tree.gd:930`) bypasses `EquipSlots`'s `KIND_ITEM` anti-self-slot rule.
  - `src/gameplay/character/stat_sheet.gd:588-595` `✔` — `build_combat_pre_item` freezes Phase-1 item Side-Tree mods into `_num_sums_no_item`; `clone_and_apply_items` (`stat_sheet.gd:707-755`, used by `FighterCompiler.character_build_file_with_item_swap`) never recomputes item Side-Trees on item swap.
  - `src/gameplay/dao_do/side_tree.gd:260-261, 398` `✔` — `_controlled_item_set` creates an empty `StatSheet.new()` when `sheet == null` (and `tree_for` omits `sheet`), falsely flagging Đạo-Đồ/gear-enabled extra-slot treasures as *"Overflow Treasure — dormant"* in UI/inspectors.
- **Concrete Fix (`S`):** Split `SideTree.add_mods_to_sheet` by `kind_filter`: keep `KIND_TECHNIQUE` in Phase 1, move `KIND_ITEM` into **Phase 7 + `_apply_items_and_post_combat`** *after* `CombatPower.controlled` populates `cached_control()` (tagged post-control `KIND_ITEM`). When `sheet == null`, build a real `StatSheet.build_numeric` and accept an optional `sheet` parameter in `tree_for`.

---

### P1 — Must-Fix Before Wave B Wiring (15 Items: 8 Code, 4 Gameplay, 3 Content)

#### A. Code P1s (8)

1. **[WA-P1-01] `Code` (A1) — Dead-Code Registry Typo `"insect_colonies"` in `BuildPreflightAnalyzer` `✔`**
   - **Evidence:** `src/gameplay/combat/fight/build_preflight_analyzer.gd:807` `✔` checks `gd.registry.has_file("insect_colonies")` (nonexistent; real key is `"creatures_linh_trung"` per `insect_colony_keeper.gd:18,1659`). Lines `808–814` (`evaluate_swarm_combat_metrics` + `trim.n_eff_by_id`) are 100% dead code on live `Character` inputs.
   - **Fix (`XS`):** Change `"insect_colonies"` → `"creatures_linh_trung"` and add a live-`Character` test where an active beast trims a colony to `n_eff == 0`.

2. **[WA-P1-02] `Code` (A1) — Partial-Fill `Diagrams.placed_count()` Self-Bricks With Free-Slot Arts or `pb_id` `✔`**
   - **Evidence:** `src/gameplay/crafting/diagrams.gd:235-249, 929-938` `✔` counts every unique non-empty ID except `"phu_bao"`, failing to exclude `talisman_free_slot`, `free_slot_kind != ""`, zero-stock talismans, or `pb_id` (`diagrams.gd:602`). Since `game_session.gd:6229-6231` puts all `prof.arts` in `_diagram_pool()`, a Realm-0 player with 3 regular arts + 1 free-slot talisman in a 4-node diagram gets `placed_count == 4 > 3` and silently drops to Plain Row.
   - **Fix (`XS`):** Pass optional `profile: FighterProfile = null` into `placed_count()` to exclude free-slot arts, `pb_id`, and unknown/zero-stock IDs (mirroring `diagrams.gd:602-612`); exclude free-slot arts from `_diagram_pool()` in Wave B.

3. **[WA-P1-03] `Code` (A1) — 3-Way Compiler Drift on Heaven's Rule in Python `combat_sim` `✔`**
   - **Evidence:** `assets/data/combat_effects.json:68166, 95833` reads `own.life.prep.thien_dao_rule.first.<opt>` and `.second.<opt>` (synced in GDScript `build_file_compiler.gd:746,772-774` and C++ `build_compiler.hpp:5507,5536-5541`), but `tools/design/combat_sim/fight.py:828-851` was not updated — silently breaking Heaven's Rule / *You Are the Law* in Python `combat_sim`.
   - **Fix (`XS`):** Mirror `.first.` / `.second.` emission in `fight.py:828-851`.

4. **[WA-P1-04] `Code` (A2) — `DaoWay` Dynamic 301-Way Affinity Emits Dead Scopes & Unused Stats `✔`**
   - **Evidence:** `src/gameplay/dao/dao_way.gd:97-152, 1787, 1876-1906` `✔` — 12/22 `_ITEM_BASE_SIGNALS` scopes (`alchemy`, `axe`, `blade`, `hammer`, `needle`, `song`, `spear`, `spirit`, `staff`, `talisman`, `thrown`, `ward`) and 7 `_MASTERY_GROUP_SIGNALS` scopes (`companion`, `heal`, `quick`, `slow`, `stealth`, `talisman`, `ward`) do not exist in `assets/data/dao.json` (plus 4 unused `theme_stats`, and `L1787` scans all `c.equipped` instead of controlled items). Non-sword weapon, ward, talisman, and companion builds miss the `+2.4×` scope match (`L1943`).
   - **Fix (`S`):** Map all signal tables to real `dao.json` scopes (`beast`/`creature`, `weapon`, `physical`, `pierce`, `formation`, `seal`, `buff`, `debuff`, `art`, `basic`), filter on controlled items, and add a data-invariant test validating every emitted scope/stat against `dao.json`.

5. **[WA-P1-05] `Code` (A5) — Broken Hostility/Expulsion Gate in Evergreen Tournaments `✔`**
   - **Evidence:** `src/gameplay/world/evergreen_world_cycles.gd:1745-1748` `✔` reads `hrec.get("standing", null)` from the `sects` record, whereas standing & `expelled_from_sect` live in `WorldDB` table `"standing"` (`SectMembers.TABLE`, key `"%s:%s" % [host_sid, player.id]`). Expelled or `-100` standing enemies can freely enter a sect's Great Tournament and earn `+6.0` standing (`L1838`).
   - **Fix (`XS`):** Read `db.peek_record("standing", "%s:%s" % [host_sid, player.id])` and block when `expelled_from_sect == true` or `standing <= -30.0`.

6. **[WA-P1-06] `Code` (A5) — Tournament Victory `+35.0` Reputation Silently Wiped on Next `sync_player()` `✔`**
   - **Evidence:** `src/gameplay/world/evergreen_world_cycles.gd:1832-1835` `✔` writes `prec["reputation"] += 35.0` onto the DB `"people"` row, but `Character` has no `reputation` field and `GameSession.sync_player()` (`game_session.gd:626-644`) overwrites the row from `player.to_dict()` without preserving `old["reputation"]`.
   - **Fix (`XS`):** Preserve `old["reputation"]` in `sync_player()` (or promote `reputation: float` onto `Character` + `to_dict`/`from_dict`).

7. **[WA-P1-07] `Code` (A4/A5) — Duplicate Warscore Mutators + Missing Active-War Guard + Wave B Double-Apply Trap `✔`**
   - **Evidence:** Both `src/gameplay/quests/quest_service.gd:1227-1315` and `src/gameplay/sects/sect_politics.gd:4031-4085` mutate `w_wars`. `sect_politics.gd:4051-4065` `✔` lacks the `ended`/`status != "active"` guard present in `quest_service.gd:1280-1283` `✔`, and any Wave B hook calling `SectPolitics.apply_war_quest_warscore()` will double-apply `+10/+16` on top of `QuestService.apply_outcomes()`.
   - **Fix (`XS`):** Add `ended`/`status` guards to `SectPolitics.apply_war_quest_warscore` and have `quest_service.gd:_apply_war_quest_warscore` delegate directly to it (single source of truth).

8. **[WA-P1-08] `Code` (A3 / Wave B Seam) — Live `GameSession.attempt_breakthrough` Omits `pill_rank` on `resolve_attempt` `✔`**
   - **Evidence:** `src/gameplay/session/game_session.gd:6760-6762, 6781-6783` `✔` call `CultivationRules.resolve_attempt(...)` without passing `rank` (`pill_rank` defaults to `-1` → `0` in `cultivation_rules.gd:583, 620`), silently dropping up to `+7.5pp` pill quality from overflow backlash mitigation on live breakthrough failures.
   - **Fix (`XS`):** Pass `rank` into both `resolve_attempt` calls now (or enforce as a Day-1 Wave B blocker).

#### B. Gameplay P1s (4)

9. **[WA-P1-09] `Gameplay` (A4) — Sect Treasury Leaks Pre-Aged Breakthrough MAIN Herbs Across Slots 1, 4 & 5 `✔`**
   - **Sources:** `@playtester-xianxia` (#20 P1-1) + `@playtester-gsg` (#23 P1-5)
   - **Verified Evidence:**
     - `assets/data/sects_members.json:418-444` `✔` (`breakthrough_sub_ingredients`, Slot 4) stocks pre-aged **breakthrough MAIN herbs**: `hoang_tinh_sam` at `age: 40.0` (`truc_co_dan` min 40, `min_institutions: 1`!), `kim_tuy_qua` at `age: 45.0` (`ngung_nguyen_dan` min 42, `min_institutions: 3`), and `anh_tam_lien` at `age: 60.0` (`hoa_anh_dan` min 60, `min_institutions: 5`) at `0.5` stones + `0.35` contrib.
     - `src/gameplay/sects/sect_economy.gd:534-565` `✔` (`_pick_specialty_herb()` for Slots 1 & 5) samples all `gd.herbs()` without filtering `Market.breakthrough_main_herbs(gd)`, also spawning `50–90y` breakthrough main herbs.
   - **Impact:** Directly undermines *Phàm Nhân* herb-aging scarcity and renders Cave Abode `HerbFit` fields obsolete once joining any sect.
   - **Fix (`XS`):** Exclude `Market.breakthrough_main_herbs(gd)` in `_pick_specialty_herb()`, and replace Slot 4 entries with true sub-ingredients (`hoa_linh_chi`, `xich_huyet_dang`, `bang_tam_thao`, `bach_kim_hoa`) — or if main herbs ever appear in Treasury, stock only young seedlings (`age: 5–15y`) requiring Cave Abode cultivation.

10. **[WA-P1-10] `Gameplay` (A4) — Rule 28 Free Challenge Spam + Dead `expires_season` + Eligibility Drift `✔`**
    - **Source:** `@playtester-xianxia` (#20 P1-3), endorsed by `@senior-designer` & `@playtester-gsg`
    - **Verified Evidence:**
      - `src/gameplay/sects/sect_members.gd:1101-1127` `✔` — `resolve_head_trial(..., won = false)` deducts `0` contribution, sets no challenge cooldown, and applies no standing penalty; an Elder can lose and immediately re-challenge every season for free.
      - `src/gameplay/sects/sect_members.gd:923-958` `✔` never checks `pending_head_succession["expires_season"]` (written by `inheritance.gd:1140` as `season_idx + 4`).
      - `src/gameplay/world/inheritance.gd:282` `✔` (`find_eligible_player_successor`) checks raw `sect_rank != req_rank` (skipping `canonical_ladder_rank`), omits `SectAdmission.admits_head(...)`, and omits `min_contribution` — creating invalid pending offers.
    - **Fix (`S`):** Deduct trial contribution (or set a 4–8 season challenge cooldown + `-10` standing) on defeat; check `season_idx <= expires_season`; align `find_eligible_player_successor` with `canonical_ladder_rank` + `SectAdmission.admits_head`.

11. **[WA-P1-11] `Gameplay` (A5) — Beast Tide Travel Hazard Is Preview-Only & Misses Transit Regions `✔`**
    - **Source:** `@playtester-gsg` (#23 P1-1)
    - **Verified Evidence:** Repo-wide grep `✔` confirms `EvergreenWorldCycles.beast_tide_modifiers_for_region()` has only **1 caller** (`src/gameplay/world/travel.gd:1090`, inside `estimate_journey_risk()`). `Travel._plan_between()` (`travel.gd:888-960`) and `GameSession.travel()` (`game_session.gd:2107,2138`) never apply it, so Beast Tides have **0 live encounter impact**. Even `estimate_journey_risk()` only checks `[from_id, to_id]` (skipping intermediate transit regions), and `_fire_beast_tide()` writes unread `prov["beast_tide_hazard"]` (`evergreen_world_cycles.gd:915-921`, never cleaned on expiry).
    - **Fix (`S`):** Apply `beast_tide_modifiers_for_region()` inside `Travel._plan_between()` across all traversed route regions (passing `current_abs_season` from `GameSession.travel()`), delete unread `prov["beast_tide_hazard"]`, and wire `evergreen_defense_quest_region_*` consumption in Wave B.

12. **[WA-P1-12] `Gameplay` (A5) — `Discovery.corroborate_clue()` Infinite Free Quality-Stacking Exploit `✔`**
    - **Source:** `@playtester-gsg` (#23 P1-2)
    - **Verified Evidence:** `src/gameplay/world/discovery.gd:315-318, 374-376` `✔` guards `debunked` and `already_found`, but never checks `str(clue.get("corroborated", "")) == "verified"`. Repeated calls with any friendly local NPC (`att >= 30`, `0 LT`, `0` seasons) stack `+0.15` quality straight to `1.25` for free.
    - **Fix (`XS`):** Return `{"ok": false, "reason": "already_verified"}` when `str(clue.get("corroborated", "")) == "verified"`.

#### C. Content & Economy P1s (3)

13. **[WA-P1-13] `Content` (A2/A4) — `tay_mach_dan` Omitted From Sect Treasury + `666×` R4 Subtree Respec Pill Arbitrage `✔`**
    - **Sources:** `@senior-designer` (#21 P1-3) + `@playtester-rpg` (#22 P1-3), calibrated 2–0 in `#26–#27`
    - **Verified Evidence:** `src/gameplay/sects/sect_economy.gd:460-467` `✔` labels Slot 2 *"Cleansing / respec pill"* yet still stocks `tay_tuy_dan` (root purity) and omits `tay_mach_dan`. Meanwhile, 1 single `450 LT` `tay_mach_dan` waives an entire `300,000 LT` Hóa Thần subtree respec (`dao_do_tree.gd:923, 1054-1064`), rendering single-node pill usage strictly dominated and late-game LT respec sinks irrelevant.
    - **Council Calibrated Fix (`S`):** (1) Add `tay_mach_dan` to `sect_economy.gd:460-467` `cleansing_pills` (`min_institutions: 1..2`, `qty: 1`, `quality: 1`) so non-alchemists earn it via contribution. (2) Scale `respec_subtree` pill cost to **`mini(ceili(pruned_nodes / 4.0), 3)` pills** (`1` pill for 1–4 marks, `2` for 5–8, capped at `3` for 9+ marks; **do NOT gate on `pill_quality >= realm_index`** so `quality: 1` Treasury pills work at all realms).

14. **[WA-P1-14] `Content` (A5) — Evergreen Grand Auction Chronicle Advertises Unconsigned Relic Instead of Live Auction Lot `✔`**
    - **Source:** `@playtester-gsg` (#23 P1-4)
    - **Verified Evidence:** `src/gameplay/world/evergreen_world_cycles.gd:1419-1425, 1467-1468` `✔` schedules a real `MarketAuctions` auction (`live_feat_id`, `live_feat_name`), then overrides `lot_name` with `_pick_local_site_relic(db, mk_id)` (an unconsigned ground/lost item) while keeping `featured_lot_id = live_feat_id`. Players traveling across the continent for the named chronicle relic won't find it in the auction.
    - **Fix (`XS`):** Prefer `live_feat_name` whenever non-empty; fall back to `_pick_local_site_relic` only if live scheduling returned empty.

15. **[WA-P1-15] `Content` (A3) — Ascension Tribulation Spatial/Environment Terminology Hygiene `✔`**
    - **Source:** `@playtester-xianxia` (#20 P1-2)
    - **Verified Evidence:** All 8 Ascension bosses use 100% non-spatial, non-environmental combat mechanics, **but** `assets/data/tribulation_rules.json:189-191` `✔` labels Wave 4 `"domain": "spatial_rift"` / `"Spatial-Rift Apex Crucible"`, mirrored in `tk_asc_khong_gian_liet_kiep` / `tk_asc_cuu_thien_pha_gioi` `tactical_note`, and `tk_asc_thai_hu_hon_kiep` lore says `"hushed silver wind"`.
    - **Fix (`XS`):** Rename Wave 4 domain/label to `"realm_barrier"` / `"Realm-Seam Apex Crucible"` (*Giới Bích Phá Kiếp* / *Giới Bích Liệt Kiếp*) and change `"silver wind"` → `"silver astral breath"` (*hàn khí Thái Hư*) for strict Standing Ruling #5 terminology hygiene.

---

### P2 — Medium Polish & Wave B Handoff Seams (10 Items: 6 Code, 2 Gameplay, 2 Content)

1. **[WA-P2-01] `Code` (A1) — `pay()` Refusals All Labeled `"oom"` (`native/fight_core/src/fight_engine.hpp:2990, 3474-3541`):** Conflates Tâm Ma, Thần Thức, HP keep-health floor, *Sealed Qi*, and true Qi OOM into `"oom"`. Add an optional `const char **fail_reason` distinguishing `"oom"`, `"low_hp"`, `"sealed_qi"`, `"pool_empty"` (`XS`).
2. **[WA-P2-02] `Code` (A2) — `DaoDoTree.respec_subtree` Bypasses `DaoDoMastery.allow_reallocate(gd)` & Mastery Fee + Chaos-Gate Edge Case (`dao_do_tree.gd:1004-1031, 1098-1131`):** Respect `allow_reallocate(gd)`, price orphaned Mastery unallocation consistently, and guard road-purity reversal if Chaos-land nodes remain allocated (`S`).
3. **[WA-P2-03] `Code` (A3) — `TribulationRunner.run_ascension` Minor Guards (`tribulation_runner.gd:85-89, 1190-1252`):** Enforce `can_attempt_ascension(c, gd)` in Wave B `GameSession.attempt_ascension()`; avoid mutating `prep["sanctuary_prep_mult"]` before `setup_hash()` (prevents deterministic boss-draw peeking); note `tempered_buff` populates even when `tribulation_enabled == false` (`XS`).
4. **[WA-P2-04] `Code` (A4) — Expelling a Sitting `tong_chu` Leaves Sect Headless (`sect_members.gd:403-405`):** Call `Inheritance.sect_successor` when clearing `sect["leader_id"]` on expulsion (`XS`).
5. **[WA-P2-05] `Code` (A4) — `SectPolitics` Raw `sect_rank` Checks & Un-Enforceable `lever_petition_thien_xu()` (`sect_politics.gd:3328-3885, 4409-4433`):** Normalize `player.sect_rank` via `canonical_ladder_rank()` across legacy diplomacy methods (so `chan_truyen` isn't blocked from `rally_war_banner`), and guard `lever_petition_thien_xu()` on `kind == "great"` + no existing Thiên Xu war/truce (`XS`).
6. **[WA-P2-06] `Code` (Wave B Mandatory Integration Checklist):**
   - Wire `SideTree.refund_item_tree` / `reconcile_orphaned_item_trees` on sell/auction/gift/destroy/save-load (`side_tree.gd:864-900`).
   - Pass `current_abs_season` into `Travel` (`travel.gd:1085`) and live `year`/`season_i` into `SectPolitics.lever_*` (`sect_politics.gd:4144,4282,4365`).
   - Switch `advisor.gd:1385-1391` (`dao_node_preview`) to `CultivationRules.breakthrough_extras_breakdown()` (showing the `6.0pp` soft knee & `>10pp` backlash mitigation; also keep UI copy specific to *"Tu Vi & Heart Demon backlash"* since `khi_huyet` recoil stays unmitigated).
   - Emit `row.is_crit / ward_sh / body_sh / ward_drain` (`native_unpack.gd:155-165`) + `dry_at_ms` + `art_miss_summary` + `talisman_usages` + `a_end`/`b_end` in Wave B fight serializers (`game_query.gd:5286-5297`, `map_screen.gd:10159`, `tribulation_screen.gd:476`).
   - Add a `SectEconomy` Treasury purchase transaction method alongside `treasury_stock_for()` and a `DaoWay.is_node_not_run(gd, way_id, node_id)` UI helper.
7. **[WA-P2-07] `Gameplay` (A5) — 1-Season Eviction of Regional Major Rumor Leads (`quest_board.gd:134-135`):** `refresh_place()` pops `leads[0]` on every season advance when `max_leads == 1`, erasing leads while players travel 2 seasons to reach the NPC. Stamp `expires_season = season_idx + offer_seasons` (4 seasons) (`XS`).
8. **[WA-P2-08] `Gameplay` (A3) — Ascension Boss Mortal Loot Drops Vanish on Mortal-Life End (`tribulation_bosses.json`, `tribulation_runner.gd:416-490`):** Wave B should route Ascension victory treasure rewards into Continue-Mode heirloom escrow or convert them into Karma/Lineage boons so beating the 4-wave climax grants lasting multi-life payoff (`S`).
9. **[WA-P2-09] `Content` (A5) — ~14/49 `"remote"` Mission Stages Are Physically On-Site Tasks + Dead `material_weight_mult` Knob (`quest_templates.json`, `session_actions.json:146`):** Re-tag ~14 on-site escort/guard/ward/report stages (`qt_errand_steward_escort`, `qt_ordinary_talisman_ward`, `qt_ordinary_sect_mediation`, `qt_a7_29/55/61/64/72/77/104/114/117/118/122`) from `"remote"` → `"field"`, and wire or remove unread `session_actions.json:146` `"material_weight_mult": 1.35` (`S`).
10. **[WA-P2-10] `Content` (A2) — Stale *"Way Nodes Are Permanent (No Respec)"* Copy (`dao_way.gd:1254`, `assets/l10n/ui/{en,vi}.po:16114`):** Update copy to clarify that chosen Way slots are permanent while individual leaf nodes can be respec'd (`XS`).

---

### P3 — Hygiene & Wave A.5 Regression Tests (2 Items)

1. **[WA-P3-01] `Code` (A1) — `ArtDef.copy()` Meta Parity (`art_def.gd:99-104`):** Copies script property `has_user_guard` only (not meta); Wave B should always set the `ArtDef.has_user_guard` property directly.
2. **[WA-P3-02] `Code` (A1–A5) — Wave A.5 Regression Test Additions:** Add targeted GdUnit4 cases for: (a) `SideTree` Ph7 extra-slot control & item-swap recompute, (b) live-`Character` swarm trim in `BuildPreflightAnalyzer`, (c) `DaoWay` signal-to-`dao.json` data invariant, (d) Sect Treasury breakthrough main herb exclusion across Slots 1/4/5, (e) repeated `corroborate_clue` rejection, (f) hostile/expelled tournament entry block & `sync_player` reputation survival, (g) live Beast Tide hazard in `Travel._plan_between`, and (h) Rule 28 failed-trial penalty + `expires_season`.

---

## 4. Recommended Wave A.5 Fix Sequence (Fast Pre-Wave-B Pass)

All 1 P0 + 15 P1s partition cleanly into **3 tiny parallel lanes** (estimated `< 1` compact pass before launching Wave B):
- **Lane A5-Combat & Buildcraft:** `WA-P0-01` (`SideTree` Ph1/Ph7 split), `WA-P1-01` (`creatures_linh_trung`), `WA-P1-02` (`Diagrams.placed_count`), `WA-P1-03` (`fight.py` Heaven's Rule), `WA-P1-04` (`DaoWay` real scopes), `WA-P1-13` (`tay_mach_dan` subtree cap `mini(ceili(n/4), 3)`), `WA-P2-01` (`pay()` reasons), `WA-P2-02` (`respec_subtree` mastery check).
- **Lane A5-Cultivation & Sects:** `WA-P1-08` (`attempt_breakthrough` `pill_rank`), `WA-P1-09` (Treasury breakthrough main herb exclusion across `sects_members.json` + `sect_economy.gd`), `WA-P1-10` (Rule 28 failed-trial penalty + `expires_season` + `inheritance.gd` alignment), `WA-P1-13` (add `tay_mach_dan` to `sect_economy.gd`), `WA-P1-15` (Ascension `realm_barrier` / astral breath prose), `WA-P2-04` (`expel_member` caretaker), `WA-P2-05` (`SectPolitics` canonical rank + Thiên Xu guards).
- **Lane A5-World, Quests & Evergreen:** `WA-P1-05` (tournament standing lookup), `WA-P1-06` (`sync_player` reputation preservation), `WA-P1-07` (single warscore mutator + active-war guard), `WA-P1-11` (live Beast Tide hazard in `Travel._plan_between`), `WA-P1-12` (`corroborate_clue` `already_verified`), `WA-P1-14` (Grand Auction chronicle `live_feat_name`), `WA-P2-07` (4-season rumor lead expiry), `WA-P2-09` (re-tag 14 on-site `"remote"` mission stages).
