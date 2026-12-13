# Gameplay Polish Review — Min-Maxing RPG Playtester (`@playtester-rpg`)

**Focus:** Buildcraft, character progression, itemization, and theorycrafting loop on live `HEAD` (Đạo Đồ, Cluster Masteries, Side-Trees, 301 Dao Ways, Công Pháp, Named Items / Sets / Rolled Artifacts & Refining, `BuildPreflightAnalyzer`, stat/formula transparency, and endgame chase).

---

## 1. What Delights a Min-Maxer Today (Do Not Break)

1. **Genuine PoE-Scale Multiplicative Build Architecture:** Five damage layers (`L1..L5`), four defense layers, scoped modifiers (`element`, `dtype`, `tags`, `kind`), damage conversion with automatic tag propagation (`convert_pct >= 15%`, `src/gameplay/combat/fight/fighter_compiler.gd:425-487`), elemental weapon tag inheritance (`fighter_compiler.gd:383-409`), and a deterministic `Breakdown` / `StatSheet` quantization pipeline (`src/gameplay/character/stat_sheet.gd`).
2. **Hand-Crafted 8,066-Node Đạo Đồ With True Keystones & Purity Scaling:** `assets/data/dao_do_map.json` ships **8,066 nodes** (`11` starts, `751` roads, `5,487` small, `1,759` notables, `58` keystones, `70` Effects, `25` capabilities), with **0 missing and 0 `not_run` Đạo Đồ Effects** in `combat_effects.json`. Land-affinity scaling by `LinhCan` purity (`0.5 + purity/100`, `src/gameplay/dao_do/dao_do_tree.gd:479-557`) plus road purity grants make routing across element borders genuinely strategic.
3. **All 182 Full-Set Effects & 754 Named Items Live in `combat_library.json`:** Every one of the **173 item sets** (`182` full-set Effects, `0` missing, `0` `not_run`) and **754 named artifacts** (`330` with Effects, `116` with Arts, `53` with Wards, `566` with scoped modifiers) compiles into the fight engine (`src/gameplay/combat/fight/build_file_compiler.gd:501-580, 1120-1164`).
4. **Uncapped `Thần Thức` Extra-Slot Scaling (`EquipSlots`):** Base 5 slots (`1 weapon, 1 armour, 2 rings, 1 necklace`) plus uncapped extra slots scaling with `Thần Thức` (`src/gameplay/items/equip_slots.gd:297-309`) creates an awesome attribute-stacking axis (e.g., multi-flying-sword builds with *Sword Chorus* or single-natal-artifact builds with `single_artifact` × `2.5`).
5. **High-Craft Refining Math & Knapsack QoL:** `src/gameplay/crafting/refinery.gd` has a genuinely crunchy risk/reward system — F1 failure-divider odds, F2 asymptotic Fire/Furnace fuel cuts, F4 material-driven affix bias & variant convergence, Rule 7 Tier Raising (`Thăng Giai`) that preserves named/set/natal identity, and a two-stage minimal-overshoot knapsack material picker (`refinery.gd:730-800`).
6. **Pre-Flight Build Diagnostics (`BuildPreflightAnalyzer`) Already Exists:** Checking keystone overrides (`only_tag`, `no_ward`, `no_block`, `no_crit`), stance coexistence, sequence breakers, and impossible CD > decay windows before a fight (`src/gameplay/combat/fight/build_preflight_analyzer.gd`) is a dream QoL feature for deep buildcraft games — it just needs parity fixes to be trustworthy.

---

## 2. Ranked Gameplay Polish Findings

### P0 — Critical Gameplay Traps & Broken Buildcraft Loops

#### P0-1: `SideTree` Backpack/Unslotted Stat-Stick Exploit, 3.5× W/pt Distortion, and Permanent Point Black Hole
- **Evidence:**
  - `src/gameplay/dao_do/side_tree.gd:728-740`: Technique side trees apply whenever `c.techniques.has(tech_key)` — **never checking `CongPhap.slotted(c)`**. Paired with `free_mastery_allowance` (`+1` free point at Layer 3, `+2` at Layer 6 per technique, `side_tree.gd:147-168`), every learned manual becomes permanent free passive stats even when unslotted.
  - `src/gameplay/dao_do/side_tree.gd:741-754`: Item side trees apply whenever `str(item.get("owner_id", "")) == c.id` and `not item.has("destroyed_year")` — **never checking `c.equipped` or `EquipSlots`**.
  - `assets/data/dao_do_side_trees.json`: Only **10 templates** (`7` technique, `3` item), **95 nodes, 0 Effects** — pure linear stat sticks whose W/pt efficiency averages **6.25–9.18 W/pt** (`tech_moc`: `9.18 W/pt`, `tech_hoa`: `8.30 W/pt`, apex nodes up to **25.65 W/pt**) and **3.77–5.97 W/pt** (`item_vessel`: `5.97 W/pt`, apex **25.60 W/pt**), compared to Main Đạo Đồ's **2.58 W/pt** target (`dao_way.gd:11`, `dao_do_map.json` small `1.20 W` / notable `7.92 W`) and Ways' **~1.86–2.58 W/pt** (`dao_node_cost: 2`).
  - Global grep of `side_tree_ranks` across `src/`: **0 cleanup/refund hooks** when an item is sold, gifted, lost, or destroyed. `SideTree.can_unallocate_step` (`side_tree.gd:553-555`) fails when `tree_for` can no longer locate the item, permanently stranding any shared Đạo Đồ points invested in that item's tree.
- **Root Cause:** Side-trees were wired to character ownership rather than active loadout state, tuned at ~3× the W/pt of the shared point pool without mechanical effects, and lack an item-departure refund hook.
- **Concrete Polish Proposal:**
  1. **Gate activation on active loadout:** Technique side-tree mods apply **only while slotted** (`CongPhap.slotted(c)`); item side-tree mods apply **only while equipped and controlled** (`CombatPower.controlled`).
  2. **Fix the permanent point black hole:** Automatically refund shared points (and clear `c.side_tree_ranks["item:<id>"]`) whenever an item leaves `owner_id == c.id` or is destroyed, OR attach item side-tree progression to the **equip slot / base family** instead of an item instance ID.
  3. **Re-anchor W/pt & add build identity:** Bring shared-point side-tree nodes down to **~2.5–3.2 W/pt** parity with the main tree, and give each of the 10 template apex nodes a genuine **rule-changing Effect** (not +25 W of flat stats) so side trees are exciting build specializations rather than a degenerate bag-stuffing / manual-cycling chore.
- **Effort:** `M`

#### P0-2: 642 `not_run` Effects Across 272 / 301 Dao Ways (Including 18 Permanent Capstones With Zero Runtime Code) + 11 Stale `pending` Đạo Đồ Notables
- **Evidence:**
  - `assets/data/dao.json` cross-checked against `assets/data/combat_effects.json`: out of `5,468` Way Effect nodes (`1,505` Major, `3,009` Minor, `940` Keystone, `14` Enabler), **642 are marked `"not_run": true`** (`566` minor, `58` major, `17` keystone, `1` enabler), affecting **272 / 301 Ways (90.4%)** and **14 / 301 Ways' capstones** (e.g., `kim` enabler *Living Arsenal*, `dan` keystone *Every Pill Is Perfect*, `huyet` keystone *Bloodline Sovereign*, `ky_craft` keystones *Everything Carried Is Self-Made* / *Heaven's Craftsmanship* / *Hands Stained with Ink*, `kiep` keystone *Heaven's Gambler*, `hong_tran` keystones *Cultivated among Mortals* / *Every Bond a Root*, `hieu` keystone *Lineage Blessing*).
  - Grep across `src/`: **0 GDScript runtime references** for all 10 sampled `not_run` capstones/majors (excluding `wiki_data.gd` / VFX labels). `build_file_compiler.gd:988-990` skips `not_run` silently into `unmodelled`.
  - Worse, Way nodes cost **2 shared points each** (`dao.json:constants.dao_node_cost = 2`), capstones require depth >= 10 (**>=20 shared points**), and **Way nodes have zero respec** (`src/gameplay/dao/dao_way.gd:1160-1167`).
  - `assets/data/dao_do_map.json`: **11 Main Đạo Đồ notables** still carry dead `pending` lines (`#2302, #2349` `pill_quality_chance`; `#3105` `formation_upkeep_pct`; `#3258` `recharge_delay_pct`; `#4427, #4463` `refine_grade_chance`; `#4843, #5189` `talisman_power_pct`; `#4996` `cultivation_speed_pct[travelling]`; `#6585, #6607` `taming_chance`), even though **`refine_grade_chance`** (`refinery.gd:651`) and **`talisman_power_pct`** (`fighter_compiler.gd:1937`) are ALREADY live engine stats!
  - `assets/data/combat_library.json`: 1 named item reserve art (`fire-undying-ember-lantern`, *Lantern of the Long Burn*) has empty `grants: []`, so `build_file_compiler.gd:520-540` reserves the player's linh lực while running **nothing**.
- **Root Cause:** Out-of-fight/campaign-layer Way Effects were exported into `combat_effects.json` as `not_run: true` without wiring their out-of-fight GDScript hosts or flagging them in the Way UI, and 4 Đạo Đồ `pending` lines were never promoted after their target stats shipped.
- **Concrete Polish Proposal:**
  1. **Immediate safety gate (`XS`):** In `WayGraphView` / `DaoDoScreen`, show an explicit **"Not yet active in this build"** badge on any `not_run` Effect node (or replace the 18 `not_run` Way capstones with active combat/out-of-fight implementations before shipping) so players never burn 20+ irreversible points on a dead keystone.
  2. **Wire the 18 `not_run` capstones & top out-of-fight Way hooks (`M`–`L`):** Prioritize the 14 Ways whose headline capstones are dead (`kim`, `dan`, `huyet`, `ky_craft`, `kiep`, `hong_tran`, `hieu`, etc.) and wire `fire-undying-ember-lantern`'s Burn-batch reserve rule.
  3. **Promote the 11 Đạo Đồ `pending` lines (`S`):** Immediately move `#4427/#4463` (`refine_grade_chance`) and `#4843/#5189` (`talisman_power_pct`) from `pending` to live `mods`, and wire or swap the remaining 7 lines.
- **Effort:** `S` (badge + 11 Đạo Đồ pending + lantern) / `L` (wiring all 18 capstones & 624 minors/majors)

---

### P1 — High-Impact Buildcraft, Respec, Itemization & Chase Elevation

#### P1-1: Respec & Pivot Friction Punishes Build Experimentation (Permanent Mastery Branch-Lock + Single-Leaf Respec Tax + Zero Way Respec)
- **Evidence:**
  - **Cluster Masteries cannot be unallocated:** `src/gameplay/dao_do/dao_do_mastery.gd:665-883` allows overwriting a mastery option *within the same cluster* (`reallocate_cost_lt_by_realm: [0, 500, 2000, 10000, 40000]`), but has **no `unallocate_mastery` method**. Because `src/gameplay/dao_do/dao_do_tree.gd:767-786` blocks unallocating the last notable in any cluster holding a Mastery (`would_orphan_mastery`), **allocating a Mastery permanently locks that entire Đạo Đồ branch and Mastery Point to that cluster for the rest of the run**.
  - **Punitive 1-by-1 leaf respec:** `Ladder.points_total` (`src/gameplay/cultivation/ladder.gd:118-133`, `assets/data/cultivation_realms.json`) awards **2–51 pts (R0), 82–120 (R1), 161–216 (R2), 278–357 (R3), 458–566 (R4)**. At `RESPEC_COST_LT_BY_REALM = [20, 120, 800, 5000, 30000]` LT (`dao_do_tree.gd:29`), pivoting 30% of a tree costs **535,000 LT at R3** or **5,070,000 LT at R4** (or 107–169 individual `tay_tuy_dan` pills) AND requires clicking 100+ leaf nodes one-by-one.
  - **Zero Way respec:** `dao_way.gd:1160-1167` locks every 2-point Way node permanently once awakened.
- **Root Cause:** Respec was added as an incremental leaf-refund patch (`MP-16`) without branch/full-respec ergonomics, mastery unallocation, or a Way-node refund sink.
- **Concrete Polish Proposal:**
  1. Add `DaoDoMastery.unallocate_mastery(c, gd, cluster_id, db)` (charging `reallocate_cost_lt` to free both the Mastery Point and the branch).
  2. Add **Branch / Subtree Respec** (right-click a node to refund it + its disconnected downstream subtree in one confirmation, or a craftable/sect-purchased **Tẩy Đạo Đan / Full Tree Reset** with realm-scaled LT cost capped at ~15–20× single-node cost instead of linear ×150).
  3. Allow **Way-node respec** (at `2×` Đạo Đồ node respec cost, while keeping the chosen Way slot itself committed for xianxia identity) so players can actually iterate across a Way's 5 facets and capstones.
- **Effort:** `M`

#### P1-2: Rolled Artifact & Refining Itemization Ceiling Is Too Shallow (10 Affixes, Non-Scaling Tier Rolls, Dead Jewelry Affix)
- **Evidence:**
  - `assets/data/items_artifacts.json`: Only **10 affixes total** exist for ALL non-named / crafted artifacts (`liet`, `kien`, `linh`, `tu_khi`, `ho_than`, `duong_sinh`, `tinh_tam`, `phuc_duyen`, `nguyen_to`, `thiet_bich`). Zero combat-build affixes exist for crit, art speed, resist penetration, pierce, health/qi regen, leech, healing, ward efficiency, block, evade, status/stack duration, art cost, or companion/talisman/formation power.
  - **Zero tier scaling on affixes:** `ItemFactory._roll_affix_entry` (`src/gameplay/items/item_factory.gd:51-57`) rolls raw `[a.min, a.max]` independent of `realm_tier`. A `T0` (Qi Refining) Trung phẩm artifact rolls identical affix numbers (`ho_than` 5–15%, `linh` 7–18%) to a `T4` (Hóa Thần) Trung phẩm artifact!
  - **0/0 Jewelry (`nhan`, `ngoc_boi`) dead-end + dead affix:** Rings and necklaces have `attack: 0, defense: 0`, exclude `liet`/`kien` (leaving only 8 affixes for 4-affix Grade-4 rolls), cannot roll Grade-3+ masterwork arts (`item_factory.gd:394`), and cannot be Tier-Raised (`item_factory.gd:542-550`). Worse, they **can still roll `nguyen_to` (`element_affinity_pct: 10–25%`)**, which is in `StatSheet.ARTIFACT_LOCAL_STATS` (`stat_sheet.gd:6`) and ONLY multiplies `art.attack` and `art.defense` in `CombatPower._collect_artifact_numbers` (`src/gameplay/combat/combat_power.gd:523, 529-530`) — meaning `nguyen_to` on a ring or necklace multiplies `0.0` by `1.25 = 0.0` (a **100% dead affix**!).
- **Root Cause:** Rolled artifacts still use the early 10-affix prototype pool (`schema_version 3`), while named items moved ahead to the full 60+ combat-stat vocabulary.
- **Concrete Polish Proposal:**
  1. **Immediate bugfix (`XS`):** Add `"exclude_roles": ["ring", "necklace"]` to `nguyen_to` (OR make `element_affinity_pct` on jewelry grant scoped elemental `attack_pct` / `resist_pct`).
  2. **Expand the rolled affix pool from 10 to ~24–30 build-relevant affixes (`M`):** Add scoped elemental attack/resist, crit chance/damage, art speed, ward efficiency, block, evade, health/qi regen, pierce/pen, and status/stack duration — mapped into `crafting_refining.json:f4_element_affixes` so material-driven deterministic crafting (`F4`) becomes a real PoE-style craft-your-own-BiS loop!
  3. **Add gentle tier-scaled affix brackets (`S`):** Scale affix roll ranges by tier (`1.0 / 1.15 / 1.35 / 1.6 / 1.9` across `T0..T4`) and allow jewelry to roll Tier-Raiseable / Grade-3+ utility/aura wards or implicit bonuses so upgrading a T0 ring at T4 actually matters.
- **Effort:** `M`

#### P1-3: Build-Defining Endgame Chase Friction — 75.4% of Dao Ways Are Wild-Card-Only & 96.5% of Sets Require Unsearchable World-Uniques
- **Evidence:**
  - **Way Glimpse targeting:** In `src/gameplay/dao/dao_way.gd:34-90, 1565-1892`, standard realm glimpses offer `5` choices (`2` build-affinity + `1` sect-signature + `2` wild-card) across only `4` realms (`R1..R4`, `dao_glimpses_per_realm: 1`). Cross-checking `_AFFINITY_TAG_WAYS` (`52` Ways), `SECT_SIGNATURE_WAYS` (`32` Ways), and `req`-gated Ways (`31` Ways) against `dao.json` reveals only **74 / 301 Ways** can ever appear in affinity/sect slots — leaving **227 / 301 Ways (75.4%)** trapped exclusively in the 2 wild-card slots (`< 3%` cumulative odds across a full run to organically see a specific Way you want!).
  - **Item Set chase dead-end:** In `assets/data/items_sets.json` & `items_named.json`, **562 / 754 named items (74.5%)** are world-unique (`unique: true` or `grade >= 4`), and **167 / 173 item sets (96.5%)** require at least one world-unique piece — only **5 / 173 sets** are fully craftable! In a 5,000-NPC, 705-province world, there is no deterministic "rumor/bounty tracking" or set-piece chase loop for targeting the 2nd or 3rd piece of a set you partially own.
- **Root Cause:** Massive content breadth (301 Ways, 754 Named Items, 173 Sets) outgrew the deterministic discovery/targeting loops (`52`-entry affinity map, random world distribution of uniques).
- **Concrete Polish Proposal:**
  1. **Expand `_AFFINITY_TAG_WAYS` & add Category/Focus Attunement on Glimpses (`S`):** Tag all 301 Ways by combat/playstyle tags (from each Way's `theme_stats` + `category` dynamically instead of a hardcoded 52-ID table!) AND let the player pick a **Dao Category Focus** (e.g., `arms`, `arts`, `defense`, `soul`, `craft`, `companion`) before rolling a realm glimpse (plus allow studying a sect elder / Dao Stele / auctioned `dao_slip` to deterministically attune a target Way).
  2. **Add a Set & Unique Rumor Chase Loop (`M`):** Once the player owns 1 piece of a set, surface **"Set Echoes / Rumors"** (via tavern/sect intel or Thiên Cơ Pavilion) revealing the province/holder/sect of missing pieces, AND allow players to **study/blueprint** non-unique sect treasures via sect contribution so set-building is an intentional goal rather than accidental RNG.
- **Effort:** `S` (dynamic Way affinity + category focus) / `M` (set rumor chase)

#### P1-4: `BuildPreflightAnalyzer` Has a False-Positive Purity Padlock and 4 Major Parity Blind Spots
- **Evidence:**
  - **False-positive E8 root-purity padlock:** `src/gameplay/combat/fight/build_preflight_analyzer.gd:97, 246` hardcodes `_VARIANT_ROOT_MIN_PURITY = 40.0` and flags any art with `requires.root_has` as a red **root-locked error** when `cur_p < 40.0`. However, the real fight compiler `BuildFileCompiler._root_gate` (`src/gameplay/combat/fight/build_file_compiler.gd:368`) checks `float(purity[k]) > 0.0`! Result: a cultivator with Ice 30 or Thunder 38 gets a false red error claiming their live art won't fire.
  - **4 blind spots in `_extract_from_character` (`build_preflight_analyzer.gd:645-735`):**
    1. **Ignores 3 of 4 passive systems:** Only scans `c.tree_nodes` for scoped/unscoped mods — completely omitting `c.way_nodes_open`, `c.dao_do_masteries`, and `c.side_tree_ranks`.
    2. **Ignores `EquipSlots` control limits:** Loops raw `c.equipped` (`line 679`) instead of `CombatPower.controlled`, counting overflow/unslotted items as active.
    3. **Ignores Item Sets:** Neither set modifiers nor full-set Effects are extracted (`lines 678-735`), missing set-granted heals/free-hits/overrides.
    4. **Ignores Masterwork Arts, Elemental Weapon Inheritance, and `convert_pct >= 15%` Tag Propagation:** For non-named items (`lines 713-734`), ignores `rec["arts"]` (`MP-17`, `fighter_compiler.gd:367`) and weapon element tag merging (`fighter_compiler.gd:392-409`), and never runs `_apply_sheet_convert_tags` (`fighter_compiler.gd:425-487`) — producing false E9 "Matches 0 Arts" warnings on valid conversion and elemental-weapon builds.
- **Root Cause:** `BuildPreflightAnalyzer` re-implemented a partial copy of `FighterCompiler.character_build_file` instead of inspecting the compiled build file directly.
- **Concrete Polish Proposal:** Refactor `BuildPreflightAnalyzer._extract_from_character` to consume `FighterCompiler.character_build_file(c, gd, db, sheet)` (or share its controlled-items, Ways/Mastery/Set, weapon-tag, and convert-tag helpers) and align `_root_gate` threshold with `BuildFileCompiler._root_gate` (`> 0.0`, or unify both to the intended design constant).
- **Effort:** `S`

---

### P2 — Medium-Impact Theorycrafting Transparency & Progression Polish

#### P2-1: Combat Math & Sustain Telemetry Are Opaque in `CharacterWindow` (Hidden Caps, Missing Qi Economy, No Per-Art Breakdown)
- **Evidence:**
  - `src/ui/windows/character_window.gd:3814-3830`: `COMBAT_GROUPS` displays only **9 metrics** (`Defence`: `ward_pts, ward_layer, block, body_shield, evade, soul_res`; `Offence`: `crit, crit_mult`; `Sustain`: `hregen`) plus typed resistances.
  - UI-wide grep across `src/ui/`: **0 references** to `l1_soft` (`[200, 0.5]`), `layer_caps` (`[400, 300, 250, 150, 100]`), `pierce_cap` (`0.75`), or `evade_cap` (`0.4`); **0 references** in `CharacterWindow` to `linh_luc_regen` or `ward_bill`.
  - Despite **Sustain being king** (30–60s fights, fatigue at 60s+), the Sustain group omits **Qi regen/s**, **projected Qi burn/s** (slotted arts + ward drain), **net Qi balance**, and **overcap resistance** (`> 300`). The Offence group omits **L1..L5 layer totals**, **art speed**, **resist pen**, **pierce**, and **per-art compiled stats** (effective CD, effective Qi cost, matching scoped modifiers).
- **Root Cause:** The Combat tab was designed around a compact 9-tile overview before the full 5-layer + sustain + overcap combat model matured.
- **Concrete Polish Proposal:**
  1. Expand `COMBAT_GROUPS` with an **Offence Layers (L1–L5)** strip showing soft-cap/hard-cap progress (`L1: 185/200 soft`, `Crit: 42%/50%`, `Evade: 38%/40%`, `Pierce: 60%/75%`) and **Art Speed / Pen**.
  2. Expand **Sustain** with **Qi Regen/s**, **Art+Ward Qi Burn/s**, and **Estimated Seconds-to-OOM** (instant feedback for the 30–60s sustain meta!).
  3. Add a **hover/click breakdown on each slotted Art** showing compiled `effective CD`, `effective Qi cost`, `total L1–L5 mult`, and every active scoped modifier hitting that art.
- **Effort:** `M`

#### P2-2: Endgame Công Pháp Gaps for Body (`Thể Tu`) & Variant Roots + Stat-Stick Cluster Masteries
- **Evidence:**
  - `assets/data/items_cong_phap.json`: Body techniques (`tech_kind: "body"`) have only **9 templates total across all 4 tiers** (`T0: 3, T1: 5, T2: 1, T3: 0`) — **ZERO Thiên-tier body manuals** exist!
  - At Tier 3 (`Thiên giai`, 20 templates total), `am`, `loi`, `quang`, and `hon_don` each have only **1** manual (so a variant-root build has literally 1 endgame choice).
  - `assets/data/dao_do_masteries.json`: Across all **19 groups / 95 options**, **0 / 95 options carry a mechanical `effect`** (`effect: ""` on all 95); 19 are `+25% cluster_amp_pct`, and 76 are flat stat lines (mostly generic `%` stats, with only a small handful granting build-shaping stats like `stack_grant: 1` or `bonus_ward_slots`).
- **Root Cause:** Body/variant manual catalogues were front-loaded into T0–T2, and Cluster Masteries were shipped in v1 strictly as numeric stat/amp lines.
- **Concrete Polish Proposal:**
  1. Author **3–4 Thiên-tier Body (`Thể Tu`) manuals** and **1–2 additional T2/T3 manuals** per underrepresented variant (`am`, `loi`, `quang`, `hon_don`).
  2. Upgrade **1–2 options in each of the 19 Cluster Mastery groups** from flat stat sticks to build-around mechanical hooks (e.g., conversion toggles, trigger-on-ward-break, overcap-resist synergy, companion/talisman interactions) so the `8` Mastery Points feel like real PoE Mastery spikes.
- **Effort:** `M`

#### P2-3: No In-Game "Build Test Dummy" Against Reference Fighters or Planned-Build Draft Saving
- **Evidence:**
  - `FighterCompiler.from_data("typical" / "top_end" / "top_end_the_tu", realm, gd)` (`src/gameplay/combat/fight/fighter_compiler.gd:51-68`) already ships realm-calibrated reference fighters (`combat_reference_fighters.json`), and `DaoDoScreen` already supports multi-node `_plan` staging + `plan_summary_reader` (`src/ui/dao_do/dao_do_screen.gd:25, 204`).
  - Yet a player theorycrafting in `DaoDoScreen` or `CharacterWindow` has **no 1-click "Spar Reference Dummy (Same Realm Par / Top-End)"** button to test DPS, sustain, and OOM timing before paying respec/forging costs, and **no saved tree-route bookmarks / build planner** across sessions.
- **Root Cause:** Reference fighters are currently wired only for headless/rating benchmarks rather than exposed as a player theorycrafting tool.
- **Concrete Polish Proposal:** Add a **"Test Build vs Realm Par Dummy"** button in `CharacterWindow` (Combat tab) that runs 1 instant fight (zero injury, zero consumable burn, zero season time) against `FighterCompiler.from_data("typical", realm)` / `"top_end"` and opens the fight breakdown, plus allow saving/pinning a **Target Path** on `DaoDoScreen`.
- **Effort:** `S`

---

### P3 — Nice-to-Have Depth & Polish

#### P3-1: Elevate Pure Stat-Stick Named Items (`319 / 754`) With Minor Build Hooks
- **Evidence:** `assets/data/items_named.json` has **319 / 754 (42.3%)** named artifacts with no Effect, no Art, and no Ward (relying purely on fixed modifiers).
- **Root Cause:** Breadth export filled out regional/sect named catalogues with stat-only items for lower grades (`grade 1–2`).
- **Concrete Polish Proposal:** Gradually enrich grade-3+ stat-only named artifacts with lightweight build hooks (e.g., scoped tag grants, minor counter synergies, or unique implicit stats like `+1 free_slots` / `stack_grant`) so finding a named treasure always asks *"Could I build around this?"*
- **Effort:** `L`

---

## 3. Debate Questions for Council Peers

1. **For `@playtester-battler` (Combat Readability vs Build Complexity):** In a sustain-is-king autobattler (30–60s fights), should the **1-click "Test Build vs Realm Par Dummy"** (P2-3) and **Sustain/L1–L5 telemetry** (P2-1) live on the Character Sheet before fights, or is a live post-fight **DPS / Qi-Burn / Mitigation Breakdown** more valuable — or do we need both so min-maxers can diagnose *why* a build ran OOM at 42s?
2. **For `@senior-designer` & `@playtester-xianxia` (Respec Cost vs Xianxia Permanence):** Right now **Đạo Đồ** respec costs up to `30,000 LT/node` (5M+ LT for a 30% pivot at R4), **Cluster Masteries** can't be unallocated at all, and **Ways** have zero respec — *while 642 Way effects (and 18 capstones) are `not_run`*. How far should we loosen respec/pivot ergonomics (e.g., subtree respec, Mastery unallocation, Way-node respec) without eroding the xianxia fantasy that your Dao choices carry real weight?
3. **For `@playtester-gsg` & `@senior-designer` (Deterministic Chase vs Living-World Scarcity):** **96.5% of Item Sets (167/173)** require world-unique artifacts owned by random NPCs across 705 provinces, and **75.4% of Ways (227/301)** are wild-card-only across 4 realm glimpses. Should we bridge min-max build chasing into the GSG layer (e.g., **Set Rumor Tracking** via sects/taverns to hunt/trade/auction missing unique pieces, and **Sect/Stele Dao Attunement** to target specific Ways), or make more sets craftable via blueprints?
