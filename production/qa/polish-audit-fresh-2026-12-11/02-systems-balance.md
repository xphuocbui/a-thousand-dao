# Systems, Buildcraft, Economy & Living World Polish Audit (Clean-Room)

**Auditor:** `@systems-balance-auditor`
**Scope:** Live code & data on current `HEAD` (read-only static + Python verification; zero prior audit docs or git polish history consulted).
**Standing Design Pillars Respected:** `builds-are-the-game.md`, `balance-depth.md` (no chasing minor build outliers or opening global rebalance loops), `difficulty-targets.md` (~27 NA / ~3 HT scarcity; 0.70/0.70/0.30/0.20 player edge), `weak-start-intended.md`, `no-spatial-fight.md`, `no-environment-conditions.md`, `scale-without-caps.md`, `linh-thach-money-only.md`.

---

## Executive Diagnosis

The architectural core of *Ten Thousand Daos* is remarkably solid: the unified C++17 `native/fight_core/` runtime (ADR-0015), 8,066-node Đạo Đồ graph, 301 Dao Ways, 731 named items / 173 sets, Great Projects systemic hooks, MoneyLedger conservation, and 36-verb NPC interaction/mercy loop are structurally clean and cross-reference-healthy. However, our clean-room audit uncovered **five P1 functional dead-ends** where shipped progression content silently fails to deliver its advertised mechanics to players: a pure-trap Đạo Đồ keystone (*Thousand Talismans* applies its `-30%` damage penalty while its upside remains `pending`), an entire family of non-talisman `free_slots` Way nodes (*Nine Furnaces*, *Heaven and Earth in a Sleeve*, *World in a Sleeve*, *Hundred Weapons Answer*, *Pill Belt*) whose slot budgets are never consumed by `FighterCompiler`, 7 named combat artifacts + 11 signature world-depth artifacts + 1 Way capstone (`carried_count`) whose promised effects have zero runtime implementation, 3 of the 5 apex Grade-4 Formation Diagrams locked behind unimplemented event gates, and a 2,340-line `SectPolitics` war/diplomacy simulation with zero player-facing visibility or agency in `SectWindow`. Below those five P1s sit high-ROI P2/P3 polish opportunities: adding Way-node respec to match the main tree/side-trees/masteries, fixing runaway Hóa Thần formation fuel costs (up to 69,752 LT per single fight), closing compiler/Compendium planner parity gaps, fixing broken weapon-base side-tree routing and starved weapon classes (`con`, `cung`, `thuong`, `bua_ren`), and replenishing the depleting 44-beast wilderness ecosystem.

---

## Ranked Findings

### `SB-01` — Đạo Đồ Keystone *Thousand Talismans* Applies Only Its `-30%` Penalty While Its Upside Remains `pending`
- **Proposed Severity:** `P1`
- **Player Impact:** *Thousand Talismans* is one of only 58 build-defining Keystones on the Đạo Đồ astrolabe. Its tooltip promises *"The talismans you draw before a fight cost no stock for their first two uses. Closes: arts that are not talismans deal 30 % less."* In live play—even though the Talismans system (`talismans.gd`) is fully shipped—the `-30% dmg_more` closing penalty runs unconditionally while the free-stock upside has zero implementation code. Any player who paths to this keystone permanently nerfs their own build for zero benefit.
- **Exact Verified Evidence:**
  - `assets/data/combat_effects.json` (`"Thousand Talismans"`): contains only `eff:Thousand Talismans closes` (`dmg_more: -0.3`, `not_tags: ["talisman"]`) and `"pending": "talisman stock: the rule switches on with the Talismans GDD (the closing runs now)"`.
  - Repo-wide recursive search across `src/` and `native/fight_core/src/`: `"Thousand Talismans"` appears **0 times** in combat or talisman logic (only in `src/gameplay/dao_do/native_dao_do_allocator.gd:221` inside `_KS_NEVER_GREEDY_SET`).
- **Concrete Fix Proposal:** Read held `"Thousand Talismans"` in `FighterCompiler` / `Talismans` post-fight stock consumption (and/or add a `free_uses_per_talisman` field on `ArtDef` / `fight_engine.hpp` so the first 2 firings of each slotted talisman per fight do not decrement `talisman_stock` or deduct inventory stock post-fight), then remove `"pending"` from `combat_effects.json`.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### `SB-02` — Non-Talisman `free_slots` Way Nodes (*Nine Furnaces*, *Heaven and Earth in a Sleeve*, *World in a Sleeve*, *Hundred Weapons Answer*, *Pill Belt*) Never Grant Free Slots to Live Characters
- **Proposed Severity:** `P1`
- **Player Impact:** Six major/keystone/capstone Way nodes—including Fire Way keystone *Nine Furnaces* (`hoa:148`, *"Up to 3 combat pills take no art slot and fire at your chosen guard"*), Heaven & Earth enabler capstone *Heaven and Earth in a Sleeve* (`can_khon:146`, *"+2 free artifact-active slots"*), *World in a Sleeve* (`can_khon:34`), Metal major *Hundred Weapons Answer* (`kim:64`, *"Up to 2 artifact actives with cooldown >= 10 s gain free artifact_active slots"*), *Pill Belt*, and *Thrown Pill*—grant **zero** extra artifact active slots or extra combat pills in live gameplay. Players spending 20+ shared Đạo Đồ points to reach these headline Way nodes receive nothing.
- **Exact Verified Evidence:**
  - `src/gameplay/combat/fight/fighter_compiler.gd:822-830` populates `d["free_slots"]` for `["artifact_active", "escape", "pill", "feint", "palm"]`, and `src/gameplay/combat/fight/build_file_compiler.gd:1049-1054, 1381-1402` accumulates effect `free_slots` and validates arts marked with `free_slot_kind`.
  - However, across all 2,454 lines of `src/gameplay/combat/fight/fighter_compiler.gd`, **`free_slot_kind` is never written onto any compiled art** (only read at lines `1514` and `1728`; only `talisman_free_slot` is ever set at lines `897`, `905`, `1802`).
  - `_compile_controlled_items_into()` (`fighter_compiler.gd:209, 224, 237`) hard-caps artifact arts at `arts.size() < slots`, discarding overflow artifact actives instead of tagging them `free_slot_kind = "artifact_active"`.
  - `compile_combat_belt_pill()` (`fighter_compiler.gd:391-486`) compiles strictly **one** `fight_prep["combat_belt_pill"]` inline trigger, ignoring `free_slots["pill"]`.
  - `free_slots_min_cd: 10.0` (on *Hundred Weapons Answer* in `combat_effects.json`) has **0 references** across all of `src/`, `native/fight_core/`, `tools/design/combat_sim/`, and `tools/site/`.
- **Concrete Fix Proposal:**
  1. In `fighter_compiler.gd`, compute effective `free_slots` budgets (including held Way effects) before `_compile_controlled_items_into()`; when ordinary `slots` are full, allow overflow artifact actives (and escape/feint/palm arts) to compile with `"free_slot_kind": <kind>`, enforcing `free_slots_min_cd` in both `fighter_compiler.gd` and `build_file_compiler.gd` / `build_compiler.hpp`.
  2. Extend `compile_combat_belt_pill()` + `FightPrepOverlay` to accept an array of up to `1 + free_slots["pill"]` belt pills (and apply *Nine Furnaces*'s `+50%` đan độc closing on burn).
- **Effort:** `M`
- **Cost:** `$0 in-repo`

---

### `SB-03` — 2,340-Line `SectPolitics` Simulation Is 100% Spectator-Only: Zero Diplomacy Visibility or War Participation for the Player
- **Proposed Severity:** `P1`
- **Player Impact:** Underneath the map, `SectPolitics` runs a rich grand-strategy simulation of sect attitudes, wars, truces, alliances, and territorial conquests every season. Yet for the player, this entire pillar is invisible and untouchable: `SectWindow` shows no active wars, enemies, allies, or truces, and even a player who rises to Elder (`Trưởng Lão`) or Sect Master (`Tông Chủ`) cannot take war-front sorties, defend besieged sect provinces, fund war coffers, or propose truces/alliances/wars. Sect membership feels like a static stipend/teaching vending machine rather than a living faction.
- **Exact Verified Evidence:**
  - `src/gameplay/sects/sect_politics.gd` (2,340 lines, 14 public static functions): external callers exist **only** in `world_builder.gd`, `world_ticker.gd`, `world_money.gd`, `province_buildings.gd`, `event_resolver.gd`, and `scripted_world_events.gd`.
  - `src/gameplay/session/game_session.gd`: **0 calls** to `SectPolitics` and **0 war/diplomacy/truce actions**.
  - `src/ui/windows/sect_window.gd` (1,346 lines): header actions are solely `"promote"`, `"join_sect"`, `"leave_sect"` (line 7); regex audit found **0 occurrences** of `war`, `truce`, `treaty`, `diplom`, `ally`, or `politics`.
  - `src/gameplay/session/game_query.gd:2789-2832`: `GameQuery.sect()` computes only a single boolean `"at_war": bool` (not enemy sect names, war goals, contested provinces, or truces) and `SectWindow` never renders even that boolean.
  - `src/gameplay/quests/quest_generator.gd:341`: only 1 indirect match mapping war news to generic board quests; `quest_service.gd`, `sect_members.gd`, and `sect_economy.gd` have **0** `SectPolitics` hits.
- **Concrete Fix Proposal:**
  1. Expand `GameQuery.sect()` to return structured `diplomacy` (`active_wars` with opponent/progress/contested places, `allies`, `truces`, `rivals`) and render a "Diplomacy & Wars" parchment inset in `SectWindow`.
  2. When the player's sect is at war, surface high-reward War-Front Missions (defend besieged province / raid supply line / duel enemy champion) whose outcomes move `SectPolitics` war strength and earn elevated contribution/standing.
  3. At Elder/Sect Master rank, unlock 2–3 bounded diplomatic actions (e.g., propose truce, rally war levy, designate rival) routed cleanly through `SectPolitics`.
- **Effort:** `L`
- **Cost:** `$0 in-repo`

---

### `SB-04` — Dead Signature Effects on 7 Combat Named Items, 11 World-Depth Unique Artifacts & Way Capstone *The Sky Is Your Array* (`carried_count`)
- **Proposed Severity:** `P1`
- **Player Impact:** Finding or crafting a signature named artifact or reaching a Way capstone is a peak buildcraft reward ("builds are the game"). Currently, 18 named artifacts advertise compelling unique rules on their Item Cards that do **literally nothing** in gameplay, and the capstone *The Sky Is Your Array* promises to carry 2 formations into every fight but no engine supports >1 carried formation:
  - **5 Escape-hook named items** (`general-mirror-of-second-seat`, `general-waking-lantern`, `thunder-lightning-step-charm`, `wind-cloud-walker-mantle` carrying *Cold Feet*; `earth-dust-veil-robe`, `wind-cloud-walker-mantle` carrying *Beneath Notice*) are still stubbed as `not_run: "escape is not in the engine (deferred)"` even though escape arts (`lantern-out`, `lightning-step`), `escape_failed`, and `fled_side` ARE now fully live!
  - **2 Combat-enabler named items** (`body-stone-answer-ring` carrying *Stone Answers*: reflect 25% of ward/shield-stopped damage; `metal-heaven-minted-coin` carrying *Seal of Full Payment*: pay arts/wards in carried spirit stones) have 0 combat records and 0 code.
  - **11 World-Depth signature artifacts** promise concrete out-of-fight mechanics on their cards with zero implementation in `src/`: `hs-purple-smoke-furnace` (*"+1 pill grade, đan độc halved"*), `pm-ash-seat-censer` (*"heart-demon odds cut by 25%, no meridian scar"*), `td-clear-sound-zither` (*"voice-taught arts learned 20% faster"*), `td-pine-heart-censer` (*"cultivate 10% faster"*), `tv-well-field-seal` (*"nine-square spirit field"*), `tx-touchstone` (*"know grade and whether forgery"*), `chc-first-weave-robe` (*"rewoven each season or decays"*), plus 4 exploration relics (`ln-old-bronze-lamp`, `ln-thawing-brazier`, `ls-false-cloud-seal`, `mf-peach-spring-painting`).
  - **Way capstone *The Sky Is Your Array*** sets `"carried_count": 2` in `combat_effects.json`, which zero engines read.
- **Exact Verified Evidence:**
  - `assets/data/combat_effects.json`: 15 non-Way effects carry `"not_run"` with `records: []`; `"The Sky Is Your Array"` carries `"carried_count": 2`.
  - Recursive search of all `.gd`, `.cpp`, `.hpp`, `.h`, `.py` files under `src/`, `native/fight_core/src/`, `native/world_core/src/`, `tools/design/combat_sim/`: **0 hits** for any of those 15 effect names, **0 hits** for any of the 11 world-depth item IDs in gameplay logic, and **0 hits** for `carried_count`.
  - Confirmed live escape support in `combat_library.json` (`lantern-out`, `lightning-step`), `native/fight_core/src/effect_runner.hpp:270` (`EV_ESCAPE_FAILED`), and `tools/design/combat_sim/test_engine.py:695`.
- **Concrete Fix Proposal:**
  1. Wire *Cold Feet* (set opening CD of `escape`-tagged arts to `cooldown_min`) and *Beneath Notice* (higher-realm escape bonus) into `build_file_compiler.gd` / `build_compiler.hpp` / `fight_engine.hpp` and remove `not_run`.
  2. Implement *Stone Answers* using the existing `ward_absorbed` + `shield_broken` events and `return_damage` action (capped at 6% max HP/pulse).
  3. Wire the highest-leverage craft/cultivation uniques into their host systems (`hs-purple-smoke-furnace` in `alchemy.gd`, `pm-ash-seat-censer` & `td-pine-heart-censer` in `cultivation_rules.gd`, `tx-touchstone` in `market_appraisal.gd`), and reclassify purely narrative story-key relics (`mf-peach-spring-painting`, `ls-false-cloud-seal`, etc.) as **Lore / Relic Note** rather than active mechanical Effects so Item Cards never lie.
  4. Either implement `carried_count: 2` (secondary carried formation slot or doubled carried-formation `carried_ground_share`) or update *The Sky Is Your Array* to a live rule (e.g., `carried_ground_shares` raised to 100% even in ambush/blind + `+25%` formation strength).
- **Effort:** `M`
- **Cost:** `$0 in-repo`

---

### `SB-05` — 3 of 5 Apex Grade-4 Formation Diagrams (60%) Plus 2 Mid/High Diagrams Are Permanently Unreachable
- **Proposed Severity:** `P1`
- **Player Impact:** `crafting_diagrams.json` ships 50 hand-crafted combat formation diagrams (Grades 0–4), with only **5 Grade-4 apex diagrams** in the entire game. Three of those five (`chu_thien`, `hon_don`, `luan_hoi`) plus Grade-3 `thai_cuc_vo_cuc` and Grade-2 `con_bang` are explicitly excluded from both sect teaching and manual loot drops and have **zero** granting events or quests. Formation-focused cultivators hit a hard endgame content cliff with 60% of Grade-4 diagrams unobtainable.
- **Exact Verified Evidence:**
  - `assets/data/sects_teaching.json:3, 26-32`: `"special": ["con_bang", "thai_cuc_vo_cuc", "hon_don", "luan_hoi", "chu_thien"]` — `_doc` literally notes *"the five one-off sources that wait for events (never taught or dropped yet)"*.
  - `src/gameplay/crafting/diagrams.gd:85`: `if special.has(did) or int(d.get("realm_min", 0)) > max_r or did == starter: continue` excludes all 5 from `manual_pick()`.
  - Static scan across `events_stories.json`, `events_hooks.json`, `events_templates.json`, `quest_templates.json`, `world_scripted_events.json`, and `src/gameplay/**/*.gd`: **0** diagram-granting references for any of the 5 IDs (`con_bang`/`hon_don`/`luan_hoi` hits in `events_hooks.json` are Dao Way glimpse trials, not formation diagrams; `thai_cuc_vo_cuc` and `chu_thien` have 0 hits anywhere outside `crafting_diagrams.json` and `sects_teaching.json`).
- **Concrete Fix Proposal:** Wire all 5 special diagrams into reachable endgame acquisition paths matching their authored `taught_by` lore: e.g., `chu_thien` at Thiên Xu / top formation-master sect at Elder/Master rank; `con_bang`, `thai_cuc_vo_cuc`, `hon_don`, and `luan_hoi` as rare rewards on high-realm ruin delves, Legendary quests, Heavenly Tribulation/stele encounters, or Great Auction rare lots.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### `SB-06` — The Way Has Zero Node Respec, Locking 2-Point Shared Investments Permanently Unlike Main Tree, Masteries, and Side-Trees
- **Proposed Severity:** `P2`
- **Player Impact:** Players can freely refine and pivot their builds across the main Đạo Đồ (`tree_unallocate`), Cluster Masteries (`allow_reallocate: true`), and Technique/Item Side-Trees (`side_tree_unallocate`) using Linh Thạch or a respec pill. By contrast, **The Way** (`dao_way.gd`, 301 Ways) spends **2 shared Đạo Đồ points per node** from the exact same point pool yet offers **zero unallocate/respec capability**. One misclick, a newly found named artifact, or a mid-life build pivot permanently strands shared Đạo Đồ points for the entire 100-year life.
- **Exact Verified Evidence:**
  - Respec exists in `src/gameplay/dao_do/dao_do_tree.gd:733, 844` (`tree_unallocate`, `RESPEC_COST_LT_BY_REALM = [20, 120, 800, 5000, 30000]`), `src/gameplay/dao_do/side_tree.gd:539, 624` (`side_tree_unallocate`), `assets/data/dao_do_masteries.json` (`allow_reallocate: true`, `reallocate_cost_lt_by_realm: [0, 500, 2000, 10000, 40000]`), and `src/gameplay/session/game_session.gd:7145, 7162`.
  - `src/gameplay/dao/dao_way.gd` (3,645 lines) and `src/gameplay/session/game_session.gd:7177-7350` expose `way_reroll_glimpse`, `way_pick_glimpse`, and `way_apply`, with **0 unallocate/respec methods**.
- **Concrete Fix Proposal:** Implement connectivity-safe leaf `DaoWay.can_unallocate_node()` / `DaoWay.unallocate_node()` and `GameSession.way_unallocate(way_id, node_id, use_pill)` mirroring `DaoDoTree.unallocate_node()` (refunding `dao_node_cost` = 2 shared points, burning `respec_cost_lt` as `burn_respec` or consuming a respec pill), and wire the leaf-refund button into the Way viewer UI.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### `SB-07` — Late-Realm Formation Lay Fuel Explodes to 21,000–69,752 LT per Single Fight at Hóa Thần (Exceeding Full Realm Reserve)
- **Proposed Severity:** `P2`
- **Player Impact:** While formation lay fuel is a great Linh Thạch sink at early realms (`1–2 LT` at Luyện Khí, `8–24 LT` at Trúc Cơ), its formula double-scales with realm because `linh_thach_max` (×3,750 across realms), `fuel_frac` (×5 across grades), `n` open nodes (3→7, ×2.33), and `fuel_growth^(level-1)` (×3.32 at L5) all multiply together. At Nguyên Anh (R3), laying a Grade-3 L5 diagram burns **5,581 LT per single fight** (140% of a 4,000 LT sect mission); at Hóa Thần (R4), laying a Grade-4 L5 diagram burns **69,752 LT per single fight** (233% of a 30,000 LT mission and **116% of the realm's entire `reserve_by_realm` of 60,000 LT**!). Raising a diagram's level—supposed to be a progression milestone—actively prices the player out of laying it, silently degrading `Diagrams.prepare()` to `0.7×` carried strength.
- **Exact Verified Evidence:**
  - `src/gameplay/crafting/diagrams.gd:1080-1107` (`Diagrams.fuel`, `Diagrams.prepare`, `Diagrams.pay_fuel`, called on live fights via `game_session.gd:6745`, `event_resolver.gd:1092`, `interaction_service.gd:1137`).
  - `assets/data/crafting_diagrams.json`: `fuel_frac = [0.002, 0.003, 0.0045, 0.007, 0.01]`, `fuel_growth = 1.35`.
  - `assets/data/events_budgets.json`: `linh_thach_max = [80, 600, 5000, 40000, 300000]`; `assets/data/economy.json`: `mission_pay = [10, 80, 600, 4000, 30000]`, `reserve_by_realm = [20, 160, 1200, 8000, 60000]`.
  - Verified Python fuel table (`ceil(n * fuel_frac[g] * 1.35^(L-1) * budget)`):
    - R0 Grade 0 (3 nodes): L1 = `1`, L3 = `1`, L5 = `2 LT` (10–20% of mission)
    - R1 Grade 1 (4 nodes): L1 = `8`, L3 = `14`, L5 = `24 LT` (10–30% of mission)
    - R2 Grade 2 (5 nodes): L1 = `113`, L3 = `206`, L5 = `374 LT` (19–62% of mission)
    - R3 Grade 3 (6 nodes): L1 = `1,680`, L3 = `3,062`, L5 = `5,581 LT` (42–140% of mission)
    - R4 Grade 4 (7 nodes): L1 = `21,000`, L3 = `38,273`, L5 = `69,752 LT` (70–233% of mission)
- **Concrete Fix Proposal:** Flatten `fuel_frac` across grades (since `budget` already scales 3,750× with realm!) to `[0.002, 0.0024, 0.0028, 0.0032, 0.0036]` and trim `fuel_growth` from `1.35` to `1.18`, keeping L5 lay fuel a meaningful ~15–45% of one realm mission per fight across every realm without bankrupting endgame Formation Masters.
- **Effort:** `XS`
- **Cost:** `$0 in-repo`

---

### `SB-08` — Cross-Engine Compiler & Compendium Planner Parity Gaps (`art_tag_grant`, `ART_KEYS`, Side-Trees, Combat Belt)
- **Proposed Severity:** `P2`
- **Player Impact:** While combat execution itself is unified in C++17 `native/fight_core/`, the front-end build compilers and Compendium web planner have drifted in three concrete ways:
  1. **Compendium Build Planner (`site/planner/engine.js`)** does not model **Side-Trees** (technique or item mini-trees), **Combat Belt Pills**, or **`art_tag_grant`** (*Petrified Heartwood*, *Gale-Edge Sword Heart*), so players planning builds in the browser get inaccurate stats and missing synergies compared to the live game.
  2. **Python combat sim (`tools/design/combat_sim/fight.py`)** lacks `art_tag_grant` and 3 live `ART_KEYS` (`adapted_copy`, `extra_elements`, `is_common_rolled`) present in GDScript `build_file_compiler.gd` and C++ `build_compiler.hpp`.
  3. **Python native packer (`tools/design/combat_sim/_native_pack.py`)** lacks packing for `extra_elements`, `is_common_rolled`, `adapted_copy`, and `burn_pill` Combat Belt payload (`belt_effect` / `soul_shield_pct`), risking silent divergence between design balance scripts and Godot runtime.
- **Exact Verified Evidence:**
  - `src/gameplay/combat/fight/build_file_compiler.gd:205-207` vs `tools/design/combat_sim/fight.py`: `GD - PY ART_KEYS = ['adapted_copy', 'extra_elements', 'is_common_rolled']`; `art_tag_grant` present in `build_file_compiler.gd` & `native/fight_core/src/build_compiler.hpp`, absent (`0` hits) in `fight.py` and `tools/site/export_planner.py`.
  - `tools/design/combat_sim/_native_pack.py`: `0` hits for `burn_pill`, `belt_effect`, `soul_shield`, `extra_elements`, `is_common_rolled`, `adapted_copy`.
  - `site/planner/engine.js` (149 KB): `0` occurrences of `side_tree` / `sideTree`, `belt_pill` / `beltPill` / `combat_belt`, and `art_tag_grant` (even though `tools/site/export_planner.py:66-78` already defines `BELT_PILL_MODES` & `BELT_PILL_TRIGGERS`).
- **Concrete Fix Proposal:** Port `art_tag_grant`, the 3 `ART_KEYS`, and `burn_pill` belt packing into `fight.py` + `_native_pack.py`; export `dao_do_side_trees.json` and `art_tag_grant` in `export_planner.py` and wire Side-Trees + Combat Belt Pill + `art_tag_grant` into `site/planner/engine.js` & `wasm_benchmark.js`.
- **Effort:** `M`
- **Cost:** `$0 in-repo`

---

### `SB-09` — Side-Tree Item Base Mapping Bug (`"dao"` Non-Existent Base) & Severe Weapon-Class Named-Item Starvation
- **Proposed Severity:** `P2`
- **Player Impact:**
  1. `dao_do_side_trees.json` maps `"dao": "item_blade"` in `item_base_templates`, but `"dao"` is **not one of the 32 artifact bases** in `items_artifacts.json`. Meanwhile, 15 real weapon bases—including Spear (`thuong`), Staff (`con`), Bow (`cung`), Hammer (`bua_ren`), Thunder Staff (`loi_truong`), Needles (`cham`), Scissors (`keo_cat`), Flute (`sao_do`), and Zither (`cam`)—are absent from `item_base_templates`, so rolled Grade 2+ weapons of those classes silently fall through `side_tree.gd:97` to the generic caster `"item_vessel"` side-tree instead of a weapon tree! Similarly, `item_family_templates` omits 4 live named families (`soul-song-seal`: 59 items, `thunder`: 31 items, `force-chaos`: 18 items, `talisman`: 1).
  2. Across the 731 named artifacts in `items_named.json`, weapon classes are heavily lopsided: Flying Sword (`phi_kiem`) has **59** named items and Seal (`an`) has **55**, while **Staff (`con`) has 0 named items**, Bow (`cung`) / `keo_cat` / `quat_so` / `chuong_rong` have **1** each, and Spear (`thuong`) / Hammer (`bua_ren`) / `sao_do` / `ban_tinh` have **2** each—even though `con` and `thuong` have dedicated Dao Ways (`dao.json` & `dao_way.gd:79-80`)!
- **Exact Verified Evidence:**
  - `assets/data/dao_do_side_trees.json`: `item_base_templates = {'phi_kiem': 'item_blade', 'dao': 'item_blade', 'phu': 'item_blade', 'mao': 'item_blade', 'giap': 'item_defence', 'dao_bao': 'item_defence', 'thuan': 'item_defence'}` vs `assets/data/items_artifacts.json` 32 bases (`'dao'` absent).
  - `src/gameplay/dao_do/side_tree.gd:89-97`: unmatched family + unmatched base falls back to `"item_vessel"`.
  - Python census of `assets/data/items_named.json` (731 items): `con: 0`, `cung: 1`, `keo_cat: 1`, `quat_so: 1`, `chuong_rong: 1`, `thuong: 2`, `bua_ren: 2`, `sao_do: 2`, `ban_tinh: 2`.
- **Concrete Fix Proposal:** Remove the invalid `"dao"` entry in `dao_do_side_trees.json`, map all martial weapon bases (`thuong`, `con`, `cung`, `bua_ren`, `loi_truong`, `cham`, `keo_cat`) to `item_blade` (or a new `item_arms` template) and map `thunder`/`force-chaos`/`soul-song-seal` families appropriately; author 2–4 signature named items each for Staff (`con`), Spear (`thuong`), Bow (`cung`), and Hammer (`bua_ren`) to eliminate dead-end weapon fantasies.
- **Effort:** `M`
- **Cost:** `$0 in-repo`

---

### `SB-10` — Wild Spirit Beast Ecosystem Monotonically Depletes Over 100 Years & Zero Wild Spirit Insect Presence
- **Proposed Severity:** `P2`
- **Player Impact:** Wild Spirit Beasts exist at world start (44 living wild beasts across 254 places, tamed post-fight via `EventResolver.build_tame_offer`), yet **no new wild beasts ever spawn** over a 100-year life or into Gen-2 succession. As wild beasts age out, get hunted, or get tamed, the continent empties out—leaving `taming_chance` bonuses on Đạo Đồ, Masteries, and Ways with nothing left to tame. Simultaneously, all 8 Spirit Insect species have **zero** wild map presence, **zero** story/hook entries, and **zero** quests—they are strictly shop/auction `insect_brood` items, making Insect Cultivation feel like a menu purchase rather than an adventurous living-world pillar.
- **Exact Verified Evidence:**
  - `assets/data/world_history.json`: `44` alive wild beasts total (`21` LK, `15` TC, `6` KD, `2` NA; `0` owned), seeded once in `src/gameplay/world/world_builder.gd:480-525`.
  - `src/gameplay/world/world_ticker_demographics.gd:121-168, 395`: cleans up dead beasts (`is_beast_rec`) but excludes beasts from population replenishment; `world_generator.gd:180, 246` creates only non-beast cultivators.
  - Content scan of narrative tables: `events_stories.json` (`beast_refs=7, insect_refs=0`), `events_hooks.json` (`beast_refs=2, insect_refs=0`), `quest_templates.json` (`beast_refs=0, insect_refs=0`).
- **Concrete Fix Proposal:**
  1. Add a lightweight wild-beast replenishment pass in `world_ticker_demographics.gd` maintaining a steady ~40–60 wild beasts in unsettled mountain/forest/swamp places across LK–NA realms.
  2. Add 4–6 repeatable exploration hooks / template quests for wild Spirit Insect nests & Spirit Beast dens (matching species to regional elements and rewarding `insect_brood` / wild beast tame encounters scaled by `taming_chance`).
- **Effort:** `M`
- **Cost:** `$0 in-repo`

---

### `SB-11` — 43 of 51 Authored `part_common` Combat Arts in `combat_library.json` Are Completely Unreachable
- **Proposed Severity:** `P2`
- **Player Impact:** `combat_library.json` ships 668 combat arts, including 51 authored `part_common` foundational arts (*Fire Bolt*, *Flame Lance*, *Broad Saber Sweep*, *Bleeding Slash*, *Ember Rain*, *Force Wave*, etc.). While the 459 `part_authored` arts are reachable via Grade-3+ masterwork artifact rolls (`item_factory.gd:417`), **43 of the 51 `part_common` arts** have zero acquisition paths anywhere in the game—meaning early/mid-realm players miss out on dozens of clean foundational arts that are already balanced and compiled in the library.
- **Exact Verified Evidence:**
  - Python cross-reference of all 668 arts in `assets/data/combat_library.json` against `items_named.json`, `items_cong_phap.json`, `dao.json`, `sects_teaching.json`, `events_stories.json`, `events_hooks.json`, `quest_templates.json`, `world_scripted_events.json`, `crafting_diagrams.json`, `world_history.json`, `combat_library.json["bases"]`, and all `src/gameplay/**/*.gd`: **43 `part_common` arts** have `0` references anywhere.
  - `src/gameplay/items/item_factory.gd:414-432`: `masterwork_authored_art()` pulls exclusively from `part_authored` (Grade >= 3), never `part_common`.
- **Concrete Fix Proposal:** Expose `part_common` arts as Grade-2 rolled weapon bonus arts (or inexpensive Outer-Disciple / town market basic art manuals matched by weapon/element) so early Luyện Khí / Trúc Cơ builds enjoy greater art variety before Grade-3 masterworks and named items come online.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### `SB-12` — Combat Belt Pill Roster Is Thin (Only 6 of 34 Recipes) with No High-Realm or Build-Enabling Variety
- **Proposed Severity:** `P2`
- **Player Impact:** Only 6 of 34 alchemy recipes (`tu_khi_dan`, `thanh_doc_dan`, `hoi_xuan_dan`, `hoang_long_dan`, `tinh_tam_dan`, `sinh_co_tao_hoa_dan`) can be slotted into the Combat Belt, offering only 4 reactive survival triggers (`heal_hp_pct`, `gain_qi_pct`, `cleanse_debuffs`, `soul_shield_pct`) and topping out at mid-game values. Once a cultivator reaches Nguyên Anh / Hóa Thần—or plays an aggressive/ward/alchemist archetype—the Combat Belt has no endgame upgrades or offensive/ward-sustain elixirs to craft.
- **Exact Verified Evidence:**
  - `assets/data/items_recipes.json`: `6 / 34` recipes define `combat_belt` (`tu_khi_dan`, `thanh_doc_dan`, `hoi_xuan_dan`, `hoang_long_dan`, `tinh_tam_dan`, `sinh_co_tao_hoa_dan`).
  - `src/gameplay/combat/fight/fighter_compiler.gd:448-473` & `tools/site/export_planner.py:66-76`: only 3 triggers (`hp_below`, `qi_below`, `debuffs_gte`) and 4 effects (`heal_hp_pct`, `gain_qi_pct`, `cleanse_debuffs`, `soul_shield_pct`).
- **Concrete Fix Proposal:** Add `combat_belt` specs to 4–6 existing mid/late-realm utility & recovery recipes in `items_recipes.json` (giving Nguyên Anh / Hóa Thần belt upgrades plus a ward-refill or temporary offensive surge mode), paired with `SB-02` so Alchemist builds (*Nine Furnaces*, *Pill Belt*) can run multi-pill belts.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### `SB-13` — 10 Legacy Way Effect Descriptions Still Cite Non-Existent Night / Weather / Terrain / Week Conditions
- **Proposed Severity:** `P3`
- **Player Impact:** Ten Dao Way notable/minor effect tooltips claim conditional bonuses that reference systems the game intentionally does not have (`no-environment-conditions.md`: no day/night cycle, no weather, no fight terrain, and turns are seasons, not weeks). Players reading *"+12% stealth during night exploration"*, *"Travel at night is 25% faster"*, *"Heart demon decays 2/week while drinking"*, or *"once a season choose the encounter terrain"* get misled about how their build actually works, when in reality those nodes grant unconditional `mods_pack` stat bonuses.
- **Exact Verified Evidence:**
  - `assets/data/combat_effects.json` + `assets/data/dao.json`:
    1. `am_tinh:139` (*Night Stalker*): `"+12% stealth during night exploration."`
    2. `tinh:55` (*Night Travel*): `"Travel at night is 25% faster."`
    3. `tinh_tu:139` (*Quiet Starlight*): `"Gain +10% breakthrough insight when meditating under night skies."`
    4. `mong:25` (*Dreamless Rest*): `"A night's sleep after a fight removes 3 heart demon."`
    5. `tuu:64` (*Drunk Is Enlightened*): `"Heart demon decays 2/week while drinking, and once per season a drunken night..."`
    6. `cau_vong:127` (*After-Rain Omen*): `"After rain or rainbow weather, gain +10% serendipity..."`
    7. `tu_thoi:139` (*Weather-Wise*): `"Weather events grant you an extra choice."`
    8. `can_khon:64` (*Fold the Earth*): `"...once a season choose the encounter terrain."`
    9. `trieu:127` (*Salt-Misted Shore*): `"When traveling across coastal or river regions, move 10% faster."`
    10. `van_kiep:127` (*Grounding Rod*): vague weather wording.
- **Concrete Fix Proposal:** Rewrite the rule text (and EN/VI/ZH_CN L10n overlays) on these 10 Way effects so they state their real unconditional stat/seasonal effects cleanly while keeping night/rain/shore imagery purely as flavor.
- **Effort:** `XS`
- **Cost:** `$0 in-repo`

---

### `SB-14` — Relationship Debt/Favour Call-Ins (`favour_call_seasons`) & Clan/Family Gameplay Hooks Are Thin
- **Proposed Severity:** `P3`
- **Player Impact:** While core NPC interactions (36 verbs, loans, spars, Mercy/Avenger feuds, Master & Đạo Lữ cultivation bonuses) work well, two configured relationship subsystems barely pay off in active play: (1) `favour_call_seasons` in `npc_relationships.json` is never executed as an active favour-call mechanic (only read once in `game_query.gd:2390`), and (2) `Families` (`families.gd`) is used for demographic births, succession, and 1 clan verb (`clan_invoke_bonus`), never driving family-wide attitude ripples, shared clan discounts, or family-feud/aid events during a normal life.
- **Exact Verified Evidence:**
  - `assets/data/npc_relationships.json` (`favour_call_seasons: 4`, `favour_cost_mult`); repo-wide search for `favour_call` finds **1 hit** (`src/gameplay/session/game_query.gd:2390`).
  - `src/gameplay/relationships/families.gd` (207 lines): external callers are solely `world_builder.gd`, `world_db.gd`, `world_ticker.gd`, `world_ticker_demographics.gd`, `session_succession.gd`, and `game_session.gd` (0 callers in `market.gd`, `quest_generator.gd`, or `event_engine.gd`).
- **Concrete Fix Proposal:** Add a "Call In Favour" interaction option when an NPC owes the player an open obligation/gratitude (using `favour_call_seasons` cooldown to grant a sect introduction, discounted trade, or breakthrough/quest aid), and propagate modest kin attitude ripples / clan market discounts when aiding or slaying a clan member.
- **Effort:** `M`
- **Cost:** `$0 in-repo`

---

## Verified Healthy Systems (Checked & Confirmed Solid)

To aid Wave 2 prioritization, the following areas were audited with static Python checks + source inspection and found **structurally healthy**:

1. **Đạo Đồ Main Graph (`assets/data/dao_do_map.json`, `dao_do_tree.gd`):** 8,066 nodes, 8,933 edges, 11 valid starts — **0 bad edges, 0 unreachable nodes, 0 missing effects, 0 unknown stat keys**. Connectivity-safe leaf respec works end-to-end (`tree_unallocate`, Linh Thạch `burn_respec` or respec pill).
2. **Đạo Đồ Cluster Masteries (`assets/data/dao_do_masteries.json`, `dao_do_mastery.gd`):** 19 groups covering all non-keystone clusters, **0 missing effects, 0 unknown stat keys**, `allow_reallocate: true` wired through `DaoDoScreen` with Linh Thạch burn.
3. **301 Dao Ways Graph Integrity (`assets/data/dao.json`, `dao_way.gd`):** 44,599 unpacked nodes across 301 Ways — **0 disconnected graphs, 0 missing effects, 0 missing arts, 0 unknown stats**; every sect ID and Way ID in `SECT_SIGNATURE_WAYS` and `_AFFINITY_TAG_WAYS` (`dao_way.gd:34-90`) resolves cleanly.
4. **Named Items, Item Sets & Công Pháp Cross-References (`items_named.json`, `items_sets.json`, `items_cong_phap.json`, `combat_library.json`):** 731 named items match `combat_library.items` 1:1 (**0 missing arts, 0 bad bases, 0 source-less items**); all 173 sets (74 2-piece, 99 3-piece) have **0 missing item pieces and 0 broken set-bonus effect lookups**; all 269 công pháp templates and 34 `tech_effects` resolve with **0 invalid abilities or stats**.
5. **Single-Source-of-Truth Combat Runtime (ADR-0015):** Godot (`fight.gd` → `FightBackend`), Python (`engine.py` → `_native_bridge.py`), and WASM (`fight_wasm_api.cpp`) all execute the exact same C++17 `native/fight_core/` simulation; **71/71 `combat_engine.json["K"]` constants** and **62/62 `STANDARD_TAGS`** match across C++/WASM/GDScript/Python; `"fixed"` closing records are stripped cleanly by all 3 compilers; `python -I tools/site/export_planner.py --check --selftest` passes (`1,833 cast presets, 15 benchmarks, 6,051 effects, 668 arts`).
6. **Macro Progression, Breakthrough Odds & Economy Conservation (`cultivation_realms.json`, `character_edges.json`, `items_recipes.json`, `money_ledger.gd`):** Realm lifespans (`120/200/500/1000/2000`), player edge bonuses, and NPC `gate_steps` (`0.123/0.078/0.059/0.032` with `edge_power: 6` and `max: 0.7/0.7/0.3/0.2`) faithfully encode the standing scarcity targets; all 34 alchemy recipes resolve valid herbs/elements (**0 missing herbs**) and breakthrough pill values are properly gated by aged rare herbs; `MoneyLedger` enforces strict mint/transfer/burn conservation across markets, quests, sects, and crafting.
7. **Great Projects (`assets/data/great_projects.json`, `great_projects*.gd`):** All 10 project kinds have live gameplay hooks across `land_qi.gd`, `herb_field.gd`, `travel.gd`, `world_economy.gd`, `market.gd`, `sect_politics.gd`, `cong_phap.gd`, `alchemy.gd`, `refinery.gd`, `cave_abode.gd`, and `cultivation_rules.gd`, plus full player actions (`pledge_great_project`, `start_great_project_work`, `commission_own_great_project`, `toggle_great_project_access`).
8. **Core NPC Interaction & Mercy Loops (`interaction_service.gd`, `ties.gd`, `tie_tick.gd`):** All 36 verbs (17 base + 19 trait verbs), loans, obligations, non-lethal spars, Mercy decisions (67 hooks in `game_session.gd`, 27 in `event_resolver.gd`), and Avenger / Master / Đạo Lữ tie hooks are thoroughly wired.
