# Lower-Realm NPC Breakthrough & Growth Path Audit (2026-12-10)

> **Scope:** Ground-truth code inspection + headless Godot 4.7.1 breakthrough simulation (`LK → TC → KD` and `TC → KD → NA`) across **366** lower-realm living cast characters (`11` LK/TC Heroines, all `266` Tier-A/B LK/TC cast, and a deterministic `100`-character stratified Tier-C sample of `50` LK + `50` TC), evaluated with live native combat Elo (`FightBackend.run_panels_batch`) and the static CI linter/scorer (`tools/design/world/lint_compiled_builds.py` + `tools/design/world/assign_build_levels.py`).
> **Repro runner:** `tools/qa/audit_npc_breakthrough_growth.gd` (`seed = 0`, zero random cultivators, wall-clock tree budget disabled).
> **Raw artifacts:** `production/qa/npc_breakthrough_growth_snapshots.json`, `production/qa/npc_breakthrough_growth_analysis.json`.

---

## Executive Summary

Lower-realm authored builds (`Luyện Khí` and `Trúc Cơ`) look clean on paper (`0.0%` P0, `0.0%` P1, mean Craft `7.50`, `11/11` Heroines at `apex` with `9.31` mean Craft), **but degrade catastrophically in live runtime — starting immediately on Year-0 spawn (`CastBuilds.make` leftover tree allocation) and compounding sharply through `+1` and `+2` realm breakthroughs**:

| Metric (All 366 Audited Cast) | Authored Y0 | Live Y0 (Post-`CastBuilds`) | `+1` Realm (`s0`) | `+2` Realms (`s0`) |
|---|---:|---:|---:|---:|
| **Characters with P0 Lint Trap** | **0 (0.0%)** | **53 (14.5%)** | **77 (21.0%)** | **93 (25.4%)** |
| **Characters with P1 Warning** | **0 (0.0%)** | **129 (35.2%)** | **206 (56.3%)** | **279 (76.2%)** |
| **Mean `v3_craft_score`** (median) | **7.50** (7.58) | **6.89** (7.03) | **6.10** (5.83) | **5.21** (4.80) |
| **Mean `eff_elo_pct` (Realm/Stage %)** | **65.3%** | **65.3%** | **37.6%** | **17.1%** |
| **`apex` / `trap` Tier Count** | **86 / 14** | **61 / 64** | **35 / 135** | **11 / 182 (49.7%)** |
| **Greedy Unauthored Keystones Taken** | 0 | 7 (1.9%) | 105 (28.7%) | 116 (31.7%) |
| **Authored `main_tech` Overwritten** | 0 | 0 | 27 (7.4%) | **277 (75.7%)** |
| **`canonical_dao` Preserved (`n = 28`)** | n/a | n/a | **0 / 14 (0.0%)** at KD | **0 / 28 (0.0%)** |
| **Hard Combat Compile Crash** | 0 | 0 | 0 | **1 (`ta_thanh_loan`)** |

**Six verified root causes drive nearly 100% of the damage:**

1. **`canonical_dao` is completely ignored on Kết Đan breakthrough (`0 / 28` preserved — including `0 / 11` Heroines):** `BuildGenerator.on_breakthrough()` checks `c.scripted_dao` (empty on all 28 LK/TC `canonical_dao` cast) and otherwise calls `DaoWay.npc_roll_way()`, which rolls a 50% coin flip and picks a **random** eligible Way. Result at KD: `13/28` awaken **no Way** and `15/28` awaken a **wrong Way** (`0/28` correct; at `+2`: `9/28` missing, `19/28` wrong).
2. **Hard compile crash on multi-beast breakthrough (`ta_thanh_loan`):** The greedy Đạo Đồ allocator does not check `c.beasts.size() > 1` before opening **Capability #17** (`max_combat_companions = 1`). When Tier-A `Tạ Thanh Loan` (who owns 3 bonded birds) breaks through to Nguyên Anh, `FightBackend.compile_build_file` fails with `3 companions exceed max_companions 1`.
3. **Blind greedy Đạo Đồ allocation (`CastBuilds.make` leftover + `on_stage_up` / `on_breakthrough`):** Both GDScript `BuildGenerator.allocate()` and native C++ `DaoDoAllocator::allocate()` score nodes purely by `kind_score × focus_weight × purity_scale + jitter` (`notable = 4.0`, `keystone = 1.5`, `small = 1.0`) with **zero** awareness of keystone `closes` / `only_tag` / prerequisites, active art tags/elements, companion/heal/curse ownership, or authored `tree.start` (dropped by `_focus_of(c)` on stage-up). Even at **Live Year-0**, leftover points already inject P0 traps into **53/366 (14.5%)** characters (including Heroines `ly_hong_sa` and `yen_thinh_dang`). By `+2`, **116/366 (31.7%)** pick unauthored Keystones (up to 4–5 per character), generating `31` `LINT-B08`, `27` `LINT-B19`, `17` `LINT-B02`, `16` `LINT-B10` P0, `10` `LINT-B03` P0, and `159` new `LINT-B10` P1 warnings.
4. **`_baseline_refresh_on_breakthrough()` overwrites authored `main_tech` on `277 / 366 (75.7%)` cast:** Any LK/TC cast member whose bespoke `main_tech` has `tier < max(0, r' - 1)` gets their signature canon overwritten at KD/NA — **94** downgraded to 1-art generic vanilla manuals (`51` `gen_*` + `43` `dia_*` legacy templates with `abilities: []`), and **183** overwritten with mismatched lineage/random canons (e.g., Fire Lamp-Seal Heroine `Yến Thính Đăng` overwritten to Wood-heal `shang-mountain-lingzhi-canon`; Tier-A `Tần Đảo Ảnh` losing `cloud-in-the-pool`, breaking `Figure on the Clouds` via `LINT-B04` + `LINT-B06`).
5. **`_unlock_aux_on_breakthrough()` has zero synergy/clash guards:** Adds random element/sect aux manuals without checking `stance_group` collisions (`LINT-B12`), `LINT-B17` cross-art counter wipes (**13** new `LINT-B17` P0s at `+1` on `the-handle-points-east` builds), `only_tag` compatibility, or element/tag alignment.
6. **Gear tier freeze + Natal hijack + latent displacement risk:** `16/16` LK held-gear items equipped cleanly on TC breakthrough and `0/366` lost named/unique/ward gear today (extra slots absorbed rolled pieces). However:
   - Authored named gear remains frozen at Year-0 `tier = r0` (`t0`/`t1`), causing post-breakthrough KD/NA Elo medians (`27,875` LK→KD; `51,294` TC→NA) to lag native KD/NA `s0` medians (`35,683` / `57,645`) by **−10% to −22%**.
   - `pick_natal_target()` prioritizes `weapons` before `named` relics, causing **300 / 366 (82.0%)** to attune a vanilla rolled artifact (including Heroines `yen_thinh_dang` → `cham(t2)` and `ly_hong_sa` → `ho_lo(t1)` instead of their signature named relics).
   - `_try_displace_for_equip()` leaves non-unique named relics/wards unprotected in `buckets[0]` and allows higher-tier vanilla breakthrough rolls to displace even `unique`/set pieces in `buckets[1]` whenever slots fill up.

---

## Step 1: Code-Level Audit of the Live Breakthrough Pipeline

### 1.1 `on_stage_up` & `on_breakthrough` Entrypoints
- **`src/gameplay/build/build_generator.gd:2664-2873` (`on_stage_up`)** and **`:2885-2938` (`on_breakthrough`)**:
  - `on_stage_up` takes a native fast path (`L2697-2854`) calling `_NativeDaoDoAllocator.allocate_record_packed(...)` with `_focus_packed_of_rec(rec)` (`L2582-2610`), then advances slotted technique layers by `+1` up to `tech_layers_per_realm * (realm_index + 1)`.
  - `on_breakthrough` (`L2885-2938`) executes in strict order:
    1. Way awakening (`L2901-2908`)
    2. `_apply_stage_up_steps` (`L2909` → `L2534-2570`): allocates `Δpts` on Đạo Đồ via `allocate(c, step_rng, _focus_of(c), ...)`, allocates masteries, advances slotted technique layers.
    3. `_equip_held_gear_on_breakthrough(c)` (`L2910` → `L3256-3329`)
    4. `_unlock_aux_on_breakthrough(c, bt_rng, exception)` (`L2912` → `L3332-3393`)
    5. `_advance_skills_on_breakthrough(c)` (`L2913` → `L3396-3416`)
    6. `_baseline_refresh_on_breakthrough(c, bt_rng, ...)` (`L2914` → `L3428-3504`)
    7. `attune_npc_natal(...)` at `realm_index >= 2` (`L2915-2916`)
    8. `refresh_npc_diagram` + `populate_talisman_pouch` + `_write_build_fields` + `sync_natal_pause` (`L2917-2929`).

### 1.2 Critical Bug: `canonical_dao` Ignored at Kết Đan (`0 / 28` Preserved)
- **`src/gameplay/world/cast_builds.gd:132-140`**: Loads `c.canonical_dao`, `c.dao_facet`, and `c.scripted_dao` from `world_history.json` (`cast_builds` / `people`). For all **28** LK/TC cast with `canonical_dao` (`14` LK + `14` TC, including all **11** LK/TC Heroines), `scripted_dao` is empty `{}` and `ways_unlocked` is empty `[]`.
- **`src/gameplay/build/build_generator.gd:2901-2908`**:
  ```gdscript
  var had_way_before: bool = not c.ways_unlocked.is_empty()
  if c.realm_index >= 2 and not had_way_before:
      if not c.scripted_dao.is_empty():
          DaoWay.try_awaken_scripted(c, _gd, _db, bt_year, bt_season, false)
      else:
          DaoWay.npc_roll_way(c, _gd, _db, eff_seed, null, bt_year, bt_season)
  ```
- **`src/gameplay/dao/dao_way.gd:2210-2243` (`npc_roll_way`)**: Never reads `c.canonical_dao`. It checks `RngUtils.chance(r, npc_dao_chance)` (`0.5`), then picks a uniform random element from `eligible_ways(c, gd)`. Thus any LK/TC character with `canonical_dao` has a **50% chance of getting no Way** at Kết Đan and a **50% chance of getting a random wrong Way** (and if they miss at KD, they roll randomly again at NA).

### 1.3 Đạo Đồ Allocator (`BuildGenerator.allocate` & C++ `DaoDoAllocator::allocate`)
- **`src/gameplay/world/cast_builds.gd:171-177`**: Opens `tb.targets` via `open_tree_targets`, then `sect.lineage.tree_route`, then immediately spends all leftover `c.tree_points` via `builds.allocate(c, rng, leftover_focus(gd, c, start_id), {}, 0.0)`.
  - At Trúc Cơ `s2` (`~109` points), authored `targets` only spend `~25–45` points, leaving **`60–85` leftover points** spent greedily *before Year 0 ends* (giving `ly_hong_sa` +19 extra notables, `yen_thinh_dang` +24 extra notables, and `lam_chieu_loan` +23 extra notables + `Keen Edge` block sabotage on Turn 0).
- **`src/gameplay/build/build_generator.gd:2435-2441` (`_focus_of`) & `:2582-2610` (`_focus_packed_of_rec`)**: `tb.targets` and `tb.start` are never persisted on `Character`/`WorldDB`. On `on_stage_up` and `on_breakthrough`, focus falls back solely to `_gd.archetype(c.archetype).tree_focus` (dropping the character's authored `tree.start` element/variant whenever `archetype.tree_focus` is non-empty).
- **`src/gameplay/build/build_generator.gd:2054-2154` & `native/fight_core/src/dao_do_allocator.cpp:1091-1252`**:
  - Scoring formula: `tree_kind_scores[kind] * (focus_weight if matches else 1.0) * area_scale + jitter`.
  - In `assets/data/world_generation.json`: `notable = 4.0`, `keystone = 1.5`, `small = 1.0`, `road = 1.0`.
  - Only three blocks exist: `cap_realm_min` (`2`), `is_cap_incompatible` (`16 ↔ 17`), and `combat_effects[ef].npc == false` (currently only *Seal of Full Payment*).
  - **Missing guards:**
    1. **Zero Keystone gating:** Any keystone adjacent to the frontier scores `1.5` (`> small = 1.0`), so NPCs automatically open keystones with severe `closes` / `only_tag` / prerequisite traps (`Keen Edge`, `Layered Earth`, `Hidden Moon`, `Frost Seal`, `Ageless Pine`, `Strangling Vines`, `Fire Feeds Fire`, `Iron Covenant`, `Glass Meridians`, `Metal Begets Water`, etc.) and stack 3–5 keystones.
    2. **Zero Capability `#17` companion-count guard:** `FighterCompiler` (`src/gameplay/combat/fight/fighter_compiler.gd:500-501`) sets `d["max_companions"] = 1` when `c.has_capability(17)`, which hard-fails compilation if the NPC owns `>= 2` beasts (`ta_thanh_loan` owns 3).
    3. **Zero notable build-synergy scoring:** Companion notables (`companion_*`), healing notables (`healing_pct`), curse notables (`curse_effect_pct`), status notables (`status_duration_pct`), ward/reserve notables, and weapon/element-scoped notables score `4.0 × focus_w × scale` regardless of whether the NPC has any matching arts, beasts, heals, curses, or wards.

### 1.4 `_unlock_aux_on_breakthrough` (`build_generator.gd:3332-3393`)
- Unconditionally fills empty `aux_tech` slots up to `aux_techniques_by_realm[r']` (`[1, 2, 2, 2, 2]`). Even intentionally lean single-canon builds with 0–1 aux get forced to 2 aux at TC+.
- Candidate filter `bad_aux` (`L3383-3385`) checks **only** `c.techniques.has(tech_id)`, `is_record_npc_forbidden`, and `CongPhap.usable(c, x)`.
- `CongPhap.usable` (`src/gameplay/cultivation/cong_phap.gd:161-170`) checks only whether `c.linh_can.has(id)` for any element in `def.names` — it does **not** check:
  - `stance_group` / `coexists_with` collisions (`LINT-B12`)
  - `only_tag` compatibility (`LINT-B01`)
  - `LINT-B17` sequence-breaker resets (`the-handle-points-east` non-Metal wipes; `remnant-next-movement` non-self `[song]` wipes)
  - `requires.root_has` variant purity `>= 40` (`LINT-B07`)
  - Element/weapon/school synergy with `c.main_tech` (it picks uniformly from `c.linh_can.elements.keys()`, often adding an off-element aux).

### 1.5 `_baseline_refresh_on_breakthrough` (`build_generator.gd:3428-3504`)
- **Main technique overwrite (`L3437-3478`):**
  - First checks `_pick_lineage_main_id(c, lineage)` (`L3439`) and upgrades if `tpl_tier > cur_tier`.
  - Next computes `target_tier = clampi(maxi(0, c.realm_index - 1), 0, tier_max)` (`0` at TC, `1` at KD, `2` at NA). Whenever `cur_tier < target_tier`, it rolls a replacement via `pick_accepted_variant_template` or `_roll_cp_with_retries(bt_rng, target_tier, [strongest_el], ...)` and overwrites `c.main_tech` (`L3477`).
  - **Two severe bugs here:**
    1. **Destroys authored multi-art builds:** Overwrites bespoke LK/TC canons (tier 0–1) with mismatched sect/random canons or **1-art generic vanilla manuals** (`51` `gen_*` + `43` legacy `dia_kim`/`dia_moc`/`dia_thuy`/`dia_hoa`/`dia_tho` templates whose `abilities: []` in `assets/data/items_cong_phap.json` fall back to a single `common_ability` at `src/gameplay/items/item_factory.gd:784-789`).
    2. **Breaks item/set art dependencies (`LINT-B04`/`B06`):** Never checks whether equipped named items or active sets depend on an art granted by `c.main_tech` (e.g., `cloud-in-the-pool`, `reel-in`, `the-blade-answers`, `laid-ward`).
- **Gear refresh & displacement (`L3479-3503`, `L3019-3075`):**
  - Named artifacts created at Year-0 have `tier = c.realm_index` (`src/gameplay/items/item_factory.gd:450`), so `max_worn_tier < c.realm_index` is **always true** on breakthrough.
  - Rolls 1 vanilla artifact (`tier = r'`, random `base` from `archetype.artifact_bases`, 60% strongest element / 40% `"none"`) with zero check for weapon/shield/element alignment.
  - `_try_displace_for_equip` (`L3044-3047`):
    - `buckets[0]`: non-unique, non-set-completing, non-natal → **non-unique named relics & Sprint 2A–3 wards are unprotected!**
    - `buckets[1]`: `elif allow_protected_upgrade and (inc_tier > vtier or inc_unique)` → because `allow_protected_upgrade` defaults to `true` and `inc_tier == r' > vtier`, **even `unique` and set-completing relics can be displaced by a vanilla rolled breakthrough item** once slots fill up! (In this simulation, `0/366` lost named gear only because `extra_slots` grew fast enough to absorb the 1–2 rolled pieces.)
- **Natal target selection (`L2255-2325`):** `pick_natal_target()` partitions `weapons` strictly ahead of other combat pieces; because a rolled breakthrough weapon has role `"weapon"` while signature Heroine lanterns/bells/shields often do not, a vanilla rolled weapon hijacks the Natal slot ahead of signature named relics.

### 1.6 GDD Alignment (`design/gdd/npc-builds.md`)
- **Rule 1 ("One Ruleset for Everyone"):** All proposed fixes must remain 100% legal under player rules — no secret stat cheats.
- **Rule 4c (Cast Tree Leftover Focus):** Explicitly mandates `[start_id] + archetype.tree_focus`, which is currently violated on `on_stage_up` / `on_breakthrough` because `_focus_of(c)` drops `start_id`.
- **Rule 5a–5d (Đạo Đồ Allocator):** Already establishes legality/exclusivity filtering (`cap_realm_min`, `npc: false`, `16 ↔ 17`). Extending this with Cap `#17` multi-beast checks, keystone contradiction/prerequisite guards, and notable tag-synergy weighting stays completely within Rule 5.
- **Rule 6b Step 5 (Baseline Technique Refresh):** Was authored to keep *procedural* NPCs from stagnating on generic tier-0 `gen_*` manuals; applying it unconditionally to *authored cast* (`created_by == "cast"`) and allowing 1-art `dia_*`/`gen_*` manuals to overwrite multi-art authored canons is an unintended regression that warrants a targeted Rule 6b refinement.

---

## Step 2: Quantitative Breakthrough Simulation Results (`Seed = 0`, Godot 4.7.1)

### 2.1 Cohort-by-Cohort Summary (`Authored Y0` → `Live Y0` → `+1` Realm → `+2` Realms)

> Note: Primary table evaluates allocated `notable + keystone` nodes (100% apples-to-apples with `world_history.json`'s `tree.targets`). Live `abilities` of `gen_*` and `dia_*` manuals were exported directly from Godot `c.techniques[tk].def.abilities` so `LINT-B05` has zero false positives.

| Cohort (`n`) | Snapshot | P0 Chars (%) | P1 Chars (%) | Mean Craft (Med) | Mean Elo % | `apex` | `high` | `solid` | `partial` | `trap` | Greedy KS Chars | `main` Overwritten |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **All Audited (`366`)** | Authored Y0 | 0 (0.0%) | 0 (0.0%) | 7.50 (7.58) | 65.3% | 86 | 147 | 73 | 46 | 14 | 0 | 0 |
| | Live Y0 | 53 (14.5%) | 129 (35.2%) | 6.89 (7.03) | 65.3% | 61 | 118 | 76 | 47 | 64 | 7 | 0 |
| | `+1` Realm | 77 (21.0%) | 206 (56.3%) | 6.10 (5.83) | 37.6% | 35 | 61 | 58 | 77 | 135 | 105 | 27 |
| | **`+2` Realms** | **93 (25.4%)** | **279 (76.2%)** | **5.21 (4.80)** | **17.1%** | **11** | **32** | **57** | **84** | **182** | **116** | **277** |
| **Cohort 1: Heroines (`11`)** | Authored Y0 | 0 (0.0%) | 0 (0.0%) | 9.31 (9.40) | 91.0% | 11 | 0 | 0 | 0 | 0 | 0 | 0 |
| | Live Y0 | 2 (18.2%) | 1 (9.1%) | 8.23 (8.99) | 91.0% | 6 | 3 | 0 | 0 | 2 | 2 | 0 |
| | `+1` Realm | 2 (18.2%) | 4 (36.4%) | 7.39 (8.01) | 59.8% | 4 | 3 | 1 | 0 | 3 | 5 | 0 |
| | **`+2` Realms** | **1 (9.1%)** | **7 (63.6%)** | **6.56 (6.63)** | **29.7%** | **3** | **2** | **0** | **1** | **5** | **6** | **3** |
| **Cohort 2: Tier-A/B (`266`)** | Authored Y0 | 0 (0.0%) | 0 (0.0%) | 7.90 (7.92) | 70.5% | 86 | 113 | 43 | 22 | 2 | 0 | 0 |
| | Live Y0 | 42 (15.8%) | 99 (37.2%) | 7.15 (7.36) | 70.5% | 59 | 90 | 49 | 24 | 44 | 5 | 0 |
| | `+1` Realm | 57 (21.4%) | 152 (57.1%) | 6.23 (6.10) | 39.7% | 30 | 48 | 43 | 47 | 98 | 74 | 25 |
| | **`+2` Realms** | **75 (28.2%)** | **201 (75.6%)** | **5.42 (4.80)** | **19.5%** | **8** | **31** | **43** | **54** | **130** | **81** | **197** |
| **Cohort 3: Tier-C (`100`)** | Authored Y0 | 0 (0.0%) | 0 (0.0%) | 6.42 (6.42) | 51.5% | 0 | 34 | 30 | 24 | 12 | 0 | 0 |
| | Live Y0 | 11 (11.0%) | 30 (30.0%) | 6.19 (6.17) | 51.5% | 2 | 28 | 27 | 23 | 20 | 2 | 0 |
| | `+1` Realm | 20 (20.0%) | 54 (54.0%) | 5.75 (5.46) | 32.1% | 5 | 13 | 15 | 30 | 37 | 31 | 2 |
| | **`+2` Realms** | **18 (18.0%)** | **78 (78.0%)** | **4.66 (4.39)** | **10.7%** | **3** | **1** | **14** | **30** | **52** | **35** | **80** |
| **Start LK → TC → KD (`88`)** | Authored Y0 → `+2` | 0% → **20.5%** | 0% → **62.5%** | 6.65 → **4.91** | 61.2% → **17.0%** | 7 → 6 | 29 → 3 | 30 → 5 | 15 → 23 | 7 → **51** | 0 → 36 | 51 (58%) |
| **Start TC → KD → NA (`278`)** | Authored Y0 → `+2` | 0% → **27.0%** | 0% → **80.6%** | 7.76 → **5.31** | 66.6% → **17.1%** | 79 → 5 | 118 → 29 | 43 → 52 | 31 → 61 | 7 → **131** | 0 → 80 | 226 (81%) |

- **Mimic Tier Drops (`Authored Y0 → +2`):**
  - **Heroines:** **8 / 11 (72.7%)** dropped tier — **`5` `apex → trap`**, `2` `apex → high`, `1` `apex → partial`, only `3` stayed `apex`.
  - **Tier-A/B:** **233 / 266 (87.6%)** dropped tier — **`35` `apex → trap`**, **`55` `high → trap`**, `24` `solid → trap`, `15` `partial → trap`, `30` `high → partial`, `19` `apex → high`, `16` `apex → solid`.
- **Full-Tree Check (including `small` nodes):** P0 characters rise further to **67** at Live Y0 and **102 (27.9%)** at `+2`; mean dead scoped mods jump from **3.45** (Live Y0) → **8.64** (`+2`).

### 2.2 Breakdown of New `LINT-B*` Warnings Across Breakthroughs (All 366)

| Rule ID | Severity | Live Y0 (Greedy Leftover) | `+1` Realm | `+2` Realms | New (`Y0 → +2`) | Primary Root Cause |
|---|---|---:|---:|---:|---:|---|
| **`LINT-B08`** | **P0** | 9 | 14 | **31** | **+22** | Greedy Đạo Đồ picks `companion_*` notables on 0-beast/0-summon builds |
| **`LINT-B19`** | **P0** | 13 | 18 | **27** | **+25** | Greedy Đạo Đồ picks `+healing_pct` / `+curse_effect_pct` / `+status_duration_pct` on 0-producer builds |
| **`LINT-B02`** | **P0** | 3 | 16 | **17** | **+14** | Greedy Keystones (`Keen Edge` vs block, `Hidden Moon`, `Layered Earth`, etc.) |
| **`LINT-B10`** | **P0** | 31 | 16 | **16** | **+10** | Dead scoped mods collapse (`>=5` dead & coherence `<50%`) from greedy notables + `main_tech` swap |
| **`LINT-B03`** | **P0** | 1 | 12 | **10** | **+9** | Greedy Keystones lacking prerequisites (`Ageless Pine`, `Frost Seal`, `Strangling Vines`, `Metal Begets Water`) |
| **`LINT-B17`** | **P0** | 0 | **13** | **4** | **+4** | `_unlock_aux_on_breakthrough` adds non-Metal aux to `the-handle-points-east` builds (9 of 13 masked at `+2` only because `main_tech` was overwritten!) |
| **`LINT-B04`** | **P0** | 0 | 0 | **4** | **+4** | `_baseline_refresh_on_breakthrough` overwrites `main_tech`, deleting art required by signature item/set (`tan_dao_anh`, `than_van_cam`, `tieu_van_phong`, `van_han_dang`) |
| **`LINT-B06`** | **P0** | 0 | 0 | **1** | **+1** | `tan_dao_anh` loses `cloud-in-the-pool` when `idle-cloud-reflection-canon` → `washing-waves-canon` |
| **`LINT-B10`** | **P1** | 109 | 173 | **248** | **+159** | Unmatched scoped tree notables from greedy allocation & main/aux drift |
| **`LINT-B14`** | **P1** | — | — | — | **+26** | Greedy tree opens `reserve_eff_pct` / ward stats with 0 reserves/wards |
| **`LINT-B23`** | **P1** | — | — | — | **+25** | Greedy tree opens `attack_pct[el]` matching only zero-damage arts |
| **`LINT-B03`** | **P1** | — | — | — | **+21** | Dormant greedy keystones (`Ageless Pine`, `Rising Tide`, `Metal Begets Water`, etc.) |
| **`LINT-B12`** | **P1** | 0 | 1 | 1 | **+1** | Multi-stance friction from added aux (`ung_trieu_hong`) / overwritten main (`thang_phuc_tuyet`) |
| **Compile Crash** | **FATAL** | 0 | 0 | **1** | **+1** | `ta_thanh_loan`: greedy Cap `#17` (`max_companions = 1`) vs 3 bonded beasts |

### 2.3 Top Unauthored Greedy Keystones Picked by `+2` (`116 / 366` Characters)

`Ageless Pine` (**36**), `Frost Seal` (**19**), `Ebb Tide` (**19**), `Rising Tide` (**15**), `Never Drawn Blood` (**13**), `Keen Edge` (**12**), `Fire Feeds Fire` (**11**), `Unbroken Measure` (**11**), `Wood Begets Fire` (**10**), `Layered Earth` (**10**), `Endless Road, Steady Pace` (**9**), `Strangling Vines` (**8**), `Nirvana` (**8**), `Steeped to Saturation` (**7**), `Water Begets Wood` (**7**), `Hundred Refinements` (**6**), `Iron Covenant` (**6**), `Hidden Moon` (**5**), `Fire Lotus` (**5**), `Glass Meridians` (**4**).

### 2.4 `canonical_dao` Preservation Audit (`n = 28` LK/TC Cast)

- **At Kết Đan (`+1` for TC, `+2` for LK):** **0 / 28 preserved (0.0%)** — `15` rolled a **wrong random Way**, `13` awakened **no Way at all**.
- **At Final (`+2` Realms):** **0 / 28 preserved (0.0%)** — `19` hold a **wrong random Way**, `9` still hold **no Way at all**.
- **All 11 / 11 Heroines failed:** `bach_ngung_lo` (`suong` → `tuoc_doat`), `do_thanh_tieu` (`dan` → `bich_thuy`), `hua_thai_diep` (`y_med` → `tuoc_doat`), `kim_ngoc_khe` (`giam_thach` → `ky_go`), `lieu_binh_lan` (`bich_thuy` → `tan_parasol`), `ly_hong_sa` (`thu` → none at KD → `trao` at NA), `ninh_da_dang` (`tam_dang` → **none**), `tham_chieu_anh` (`nhat_thuc` → `ho_phach`), `trieu_xich_ha` (`kiem` → **none**), `vuong_kim_tri` (`tu_bao` → `tan_parasol`), `yen_thinh_dang` (`chiem_omen` → `am`).

### 2.5 Full Audit Table — All 11 LK/TC Heroines

| Heroine (`key`, Start) | Auth Y0 | Live Y0 | `+1` Realm | `+2` Realms | `canonical_dao` → Final | Key Breakthrough Regressions |
|---|---|---|---|---|---|---|
| **Yến Thính Đăng** (`yen_thinh_dang`, TC s2) | `apex` (8.92) | `trap` (4.80) | `trap` (4.80, 40%) | **`trap` (4.73, 2%)** | `chiem_omen` → `am` | Live Y0 +24 greedy notables (`B10`/`B19`); NA overwrote `lamp-ward-seal-canon` → Wood heal `shang-mountain-lingzhi-canon` (`28` dead mods, 39% coh); Natal hijacked by vanilla `cham(t2)` |
| **Liễu Bình Lan** (`lieu_binh_lan`, TC s2) | `apex` (9.39) | `high` (7.53) | `solid` (5.76, 58%) | **`trap` (3.98, 2%)** | `bich_thuy` → `tan_parasol` | Greedy allocator stacked **4 Keystones** (`Ebb Tide`, `Frost Seal`, `Rising Tide`, `Steeped to Saturation`) + `10` dead mods; Elo collapsed to `50,530` (2%) |
| **Thẩm Chiếu Ảnh** (`tham_chieu_anh`, TC s0) | `apex` (9.78) | `apex` (9.43) | `trap` (5.77, 1%) | **`trap` (4.53, 2%)** | `nhat_thuc` → `ho_phach` | Overwrote `tinh_quang_xu_kinh` → `nhat_nguyet_phan_hanh_kinh`, added `am_anh_bi_thuat` (1-art), stacked 3 Keystones (`+Ever-Burning Furnace`, `+Sun That Never Sets`), `10` dead mods; Elo collapsed to 1% at KD |
| **Ninh Dạ Đăng** (`ninh_da_dang`, LK s2) | `apex` (8.80) | `high` (8.76) | `high` (7.35, 65%) | **`trap` (5.59, 6%)** | `tam_dang` → **NONE** | Picked greedy `Hidden Moon` KS; missed 50% Dao Way roll; added `gen_*` aux; `t0` signature gear lagged KD Elo (`6%`) |
| **Vương Kim Tri** (`vuong_kim_tri`, LK s2) | `apex` (9.72) | `apex` (9.72) | `apex` (8.70, 53%) | **`trap` (6.63, 2%)** | `tu_bao` → `tan_parasol` | Added `gen_*` aux; `t0` signature brush (`s2c-d2-shadow-ledger-brush`) stayed Tier-0 at KD → Elo fell to 2% (`severe_elo_collapse`) |
| **Kim Ngọc Khê** (`kim_ngoc_khe`, TC s2) | `apex` (8.70) | `apex` (9.05) | `high` (8.01, 20%) | **`partial` (5.51, 0%)** | `giam_thach` → `ky_go` | Stacked **3 greedy Keystones** (`Iron Covenant` killing crits, `Layered Earth` killing evade, `Mountain's Weight`); Elo fell to `48,836` (**0%**) |
| **Lý Hồng Sa** (`ly_hong_sa`, TC s2) | `apex` (9.40) | `trap` (4.80) | `trap` (4.80, 73%) | `high` (7.04, 31%) | `thu` → `trao` | Live Y0 +19 greedy notables (`B10` 44% coh); NA overwrote `sand-holding-sabre-canon` → `night-glow-blood-sabre-canon`; Natal hijacked by vanilla `ho_lo(t1)` |
| **Triệu Xích Hà** (`trieu_xich_ha`, LK s2) | `apex` (8.99) | `apex` (8.99) | `high` (8.07, 78%) | `high` (7.00, 41%) | `kiem` → **NONE** | Picked greedy `Fire Lotus`; missed 50% Dao Way roll at KD; `t0` signature blade lagged KD |
| **Bạch Ngưng Lộ** (`bach_ngung_lo`, LK s2) | `apex` (9.72) | `apex` (9.84) | `apex` (9.54, 100%) | `apex` (8.85, 91%) | `suong` → `tuoc_doat` | Held ward equipped cleanly; wrong Way (`tuoc_doat`), greedy `Frost Seal`, `gen_*` aux |
| **Đỗ Thanh Tiêu** (`do_thanh_tieu`, LK s1) | `apex` (9.54) | `high` (8.11) | `apex` (9.54, 100%) | `apex` (8.98, 79%) | `dan` → `bich_thuy` | Held pendant equipped cleanly; wrong Way (`bich_thuy`), `gen_*` aux |
| **Hứa Thải Điệp** (`hua_thai_diep`, TC s2) | `apex` (9.46) | `apex` (9.46) | `apex` (9.00, 71%) | `apex` (9.30, 69%) | `y_med` → `tuoc_doat` | Cleanest survivor (kept `shang-mountain-lingzhi-canon`, 0 greedy KS), still got wrong Way (`tuoc_doat`) |

### 2.6 Top 15 Worst Breakthrough Regressions (Ranked by `Auth Y0 → +2` Craft Drop)

| # | Character (`key`, Tier, Start) | Auth Y0 → Live Y0 → `+1` → `+2` (ΔAuth) | Exact Root Causes |
|---:|---|---|---|
| 1 | **Lâm Chiếu Loan** (`lam_chieu_loan`, A, TC s2) | `apex (10.0)` → `trap (4.8)` → `trap (4.8)` → **`trap (4.45)`** (−5.55) | Live Y0 +23 greedy notables (`B02`: `Keen Edge` vs block=36); NA overwrote `singing-luan-bell-canon` → `buried-vault-coin-canon`; `kinh_guong` → `khai_thien` |
| 2 | **Hà Tĩnh Cần** (`ha_tinh_can`, B, TC s2) | `apex (8.66)` → `trap (4.8)` → `trap (4.8)` → **`trap (3.20)`** (−5.46) | Greedy tree grabbed 6 companion mods (`LINT-B08` P0); NA overwrote `good-rain-canon` → `purple-smoke-furnace-canon` |
| 3 | **Liễu Bình Lan** (`lieu_binh_lan`, **Heroine**, TC s2) | `apex (9.39)` → `high (7.53)` → `solid (5.76)` → **`trap (3.98)`** (−5.41) | 4 greedy Keystones (`Ebb Tide`, `Frost Seal`, `Rising Tide`, `Steeped to Saturation`), 10 dead mods, `bich_thuy` → `tan_parasol`, Elo 2% |
| 4 | **Đỗ Sương Nhi** (`do_suong_nhi`, B, TC s2) | `apex (9.67)` → `trap (4.8)` → `trap (4.8)` → **`trap (4.41)`** (−5.26) | NA overwrote `winter-toll-canon` → 1-art `dia_thuy`; greedy `Frost Seal` (`B03` P0 clash w/ Fire aux `water-over-fire-canon`) + `B08` companion mods |
| 5 | **Thẩm Chiếu Ảnh** (`tham_chieu_anh`, **Heroine**, TC s0) | `apex (9.78)` → `apex (9.43)` → `trap (5.77)` → **`trap (4.53)`** (−5.25) | Overwrote `tinh_quang_xu_kinh` → `nhat_nguyet_phan_hanh_kinh`, added 1-art `am_anh_bi_thuat`, 3 Keystones, 10 dead mods, `nhat_thuc` → `ho_phach`, Elo 1–2% |
| 6 | **Hứa Vãn Cung** (`hua_van_cung`, A, TC s1) | `apex (10.0)` → `apex (9.32)` → `trap (4.8)` → **`trap (4.80)`** (−5.20) | NA overwrote `pine-warden-staff-and-bow-canon` → 1-art `dia_moc`; **5 greedy Keystones** (`Frost Seal` `B03` P0, `Metal Begets Water` `B03` P0, `Ageless Pine`, `Bare Rack`, `Unbroken Measure`) + `B08` |
| 7 | **Đàm Vãn Chung** (`dam_van_chung`, B, TC s2) | `high (7.88)` → `solid (6.83)` → `partial (3.90)` → **`partial (2.76)`** (−5.12) | NA overwrote `rain-chain-sword-scripture` → `bich-ngoc-chisel-canon` (Earth chisel!), dead sword mods, Elo collapse |
| 8 | **Tào Mộ Tử** (`tao_mo_tu`, A, TC s2) | `apex (9.70)` → `apex (9.70)` → `apex (9.68)` → **`trap (4.80)`** (−4.90) | NA overwrote `verdant-cycle-scripture` → `five-virtue-phoenix-canon`; greedy `LINT-B08` (2 companion mods, 0 beasts) |
| 9 | **Cung Mặc Sương** (`cung_mac_suong`, A, TC s2) | `apex (9.50)` → `apex (9.50)` → `trap (4.80)` → **`trap (4.61)`** (−4.89) | KD/NA greedy `LINT-B08` (3 companion mods, 0 beasts); NA overwrote `winter-toll-canon` → `moon-holding-scripture` |
| 10 | **Đậu Tiễn Xuân** (`dau_tien_xuan`, B, TC s1) | `apex (9.54)` → `trap (4.80)` → `trap (4.80)` → **`trap (4.80)`** (−4.74) | Live Y0 greedy `LINT-B08` (6 companion mods); NA overwrote `verdant-cycle-scripture` → 1-art `dia_moc` |
| 11 | **Trương Vọng Thành** (`truong_vong_thanh`, C, TC s2) | `high (8.09)` → `high (7.57)` → `solid (6.45)` → **`trap (3.39)`** (−4.70) | NA overwrote `mountain-heart-canon` → `bich-ngoc-chisel-canon`, added off-theme aux (`pine-rain-canon`, `old-reflection-art`), Elo collapse |
| 12 | **Yến Hồi Độ** (`yen_hoi_do`, A, TC s2) | `apex (9.40)` → `apex (8.42)` → `partial (6.90)` → **`trap (4.80)`** (−4.60) | KD overwrote `ferry-pole-primer` → 1-art `gen_*` → NA `five-virtue-phoenix-canon`; greedy `LINT-B19` (+30% `status_duration_pct`, 0 statuses) |
| 13 | **Đoàn Tố Ba** (`doan_to_ba`, B, TC s2) | `apex (8.15)` → `solid (6.97)` → `partial (4.86)` → **`partial (3.58)`** (−4.57) | **5 greedy Keystones** (`Ebb Tide`, `Frost Seal`, `Metal Begets Water`, `Rising Tide`, `Water Begets Wood`), 8 dead mods |
| 14 | **Mi Túc Thụ** (`mi_tuc_thu`, B, TC s2) | `apex (9.33)` → `apex (9.33)` → `trap (4.80)` → **`trap (4.80)`** (−4.53) | KD/NA greedy `LINT-B19` (+20% `curse_effect_pct`, 0 curses); NA overwrote `verdant-cycle-scripture` → `five-virtue-phoenix-canon` |
| 15 | **Tần Đảo Ảnh** (`tan_dao_anh`, A, TC s1) *(honorable #20, + `ta_thanh_loan` compile crash)* | `apex (9.21)` → `apex (8.23)` → `trap (6.13)` → **`trap (4.80)`** (−4.41) | NA overwrote `idle-cloud-reflection-canon` → `washing-waves-canon`, deleting `cloud-in-the-pool` and triggering **`LINT-B04` + `LINT-B06`** |

*(Plus **Fatal #0**: Tier-A **Tạ Thanh Loan** (`ta_thanh_loan`, TC s2) — `FightBackend.compile_build_file` **crashes** at Nguyên Anh because greedy allocation picks Capability `#17` `max_companions = 1` on a 3-beast character.)*

### 2.7 Post-Breakthrough Real Combat Elo vs. Native Realm Medians

| Target Realm | Native Cast `s0` Median (All Med) | Post-BT Median (`n`) | Kept `main` Med (`n`) vs Overwritten `main` Med (`n`) | Primary Gap Drivers |
|---|---:|---:|---:|---|
| `truc_co s0` (`+1` from LK) | 9,538.2 (12,864.4) | **8,467.1** (88) | 8,467.1 (88) vs — (0) | Stale `t0` named gear + greedy tree noise |
| `ket_dan s0` (`+1` from TC) | 35,683.2 (37,049.1) | **32,193.6** (278) | **32,718.9** (251) vs **29,253.1** (27) | `t1` named gear + `0` Natal tenure + 50% missed Dao Way + `main` overwrite (−3,466) |
| `ket_dan s0` (`+2` from LK) | 35,683.2 (37,049.1) | **27,875.2** (88) | **29,524.7** (37) vs **27,186.7** (51) | `t0` named gear (2 realms stale!) + `main` overwrite (−2,338) + missed Way |
| `nguyen_anh s0` (`+2` from TC) | 57,645.1 (60,209.7) | **51,293.8** (277) | 51,155.4 (52) vs 51,293.8 (225) | `t1` named gear (2 realms stale!) + `0` Natal tenure + 4-KS / dead-notable bloat |

---

## Step 3: Ranked Concrete Improvement Proposal

All proposals below are strictly player-legal ("one ruleset for everyone"), low-risk, deterministic, and ordered by impact-to-effort ratio:

### Rank 1 (P0 — Immediate, 15 lines): Preserve `canonical_dao` on Kết Đan Breakthrough
- **Files:** `src/gameplay/build/build_generator.gd:2901-2908`, `src/gameplay/dao/dao_way.gd`
- **Fix:** In `BuildGenerator.on_breakthrough()` (when `c.realm_index >= 2 and not had_way_before`), add an `elif c.canonical_dao != "":` branch between `scripted_dao` and `npc_roll_way`:
  - Resolve `DaoWay.resolve_live_way_id(_gd, c.canonical_dao, "")`; if non-empty, set `c.ways_unlocked = [live_id]` (100% deterministic — no 50% coin flip, no random override!) and call `DaoWay.log_npc_way_fact(...)`.
- **Impact:** Raises `canonical_dao` preservation from **0/28 (0%) → 28/28 (100%)** (including **11/11 Heroines**) and eliminates missed-Way Elo loss on all 28 special cast.

### Rank 2 (P0 — Immediate, 10 lines): Block Capability `#17` When `c.beasts.size() > 1` (Fixes Compile Crash)
- **Files:** `src/gameplay/build/build_generator.gd` (`_node_blocked_for_npc`, `allocate`), `src/gameplay/dao_do/native_dao_do_allocator.gd`, `native/fight_core/src/dao_do_allocator.cpp`
- **Fix:** Pass `companion_count` (or pre-seed `17` as blocked when `c.beasts.size() + c.insect_colonies.size() > 1`, or dynamically forbid `cap_id == 17` whenever `beasts_count > 1`). Also guard `FighterCompiler` to defensively cap compiled companions to `max_companions` rather than hard-failing compilation.
- **Impact:** Eliminates the `ta_thanh_loan` hard compile crash permanently.

### Rank 3 (P0 — High Impact, Medium Risk): Stop `_baseline_refresh_on_breakthrough` from Destroying Authored `main_tech`
- **Files:** `src/gameplay/build/build_generator.gd:3428-3478`, `design/gdd/npc-builds.md` (Rule 6b Step 5)
- **Fix:**
  1. **Never downgrade a multi-art technique to a 1-art generic manual:** In `_baseline_refresh_on_breakthrough`, refuse to replace `c.main_tech` with any `gen_*` manual or any template with `abilities.is_empty()` (`dia_*`, `thien_*`, etc.) when the current `main_tech` has `>= 2` authored abilities or tech effects.
  2. **Preserve authored cast `main_tech` (`created_by == "cast"`):** Authored cast members' `main_tech` is the thesis of their build (often referenced by named items, sets, and tree targets). Do **not** overwrite an authored cast member's `main_tech` unless an explicit `growth_plan.main_by_realm` upgrade is authored (instead, keep advancing its layer up to `def.layers`; at KD+/NA+, optionally allow a synergistic `second_tech` if unlocked, or refine Rule 6b Step 5 to scope automatic `main_tech` replacement strictly to procedural NPCs or `gen_*`/0-art stubs).
  3. **Hard dependency guard:** Never overwrite `c.main_tech` if any currently equipped named item or active set effect references an `art_id` granted solely by `c.main_tech`.
- **Impact:** Eliminates **277/366** unwanted `main_tech` overwrites, **100%** of `LINT-B04` (4/4) and `LINT-B06` (1/1) breakthrough regressions, and recovers `~2,300–3,500` Elo on overwritten KD builds (including Heroines `yen_thinh_dang`, `ly_hong_sa`, `tham_chieu_anh`).

### Rank 4 (P0 — Highest Structural Impact): Build-Aware Đạo Đồ Allocator Guardrails (Keystones + Dead Notables + `tree.start` Preservation)
- **Files:** `src/gameplay/build/build_generator.gd`, `src/gameplay/dao_do/native_dao_do_allocator.gd`, `native/fight_core/src/dao_do_allocator.cpp`, `src/gameplay/world/cast_builds.gd`
- **Fix:**
  1. **Persist authored `tree_start` / `tree_focus` on `Character`:** Preserve `start_id` (and optional `growth_targets`) from `CastBuilds.make` so `_focus_of(c)` / `_focus_packed_of_rec(rec)` always honor `[start_id] + archetype.tree_focus` (closing the Rule 4c mismatch).
  2. **Keystone Hard Guardrail:** For greedy allocation (`allocate`), **forbid opening unauthored Keystones** by default for authored cast (`created_by == "cast"`), OR gate every Keystone on an explicit precomputed compatibility bitmask (`closes` vs invested block/evade/heal/ward/shield/art_speed/HP-cost, `only_tag` vs active arts, prerequisite stack/status producers, and `max_keystones <= 1` unless authored).
  3. **Build-Profile Notable Filtering / Weighting:** Compute a tiny per-character `build_tags` bitmask once before `allocate()` (active art elements, weapon/form tags, `has_heal`, `has_curse`, `has_status`, `has_companion`, `has_ward`, `has_reserve`) and pass it to `allocate()` / `NativeDaoDoAllocator`:
     - **Hard-skip (or `0.05×` weight)** notables whose primary mods require missing mechanics: `companion_*` when `not has_companion`, `healing_pct` when `not has_heal`, `curse_effect_pct` when `not has_curse`, `status_duration_pct` when `not has_status`, `reserve_eff_pct` when `not has_reserve`, `ward_*` when `not has_ward`.
     - **Down-weight (`0.15×`)** scoped offensive notables (`attack_pct[scope]`, `crit_pct[scope]`, etc.) whose scope matches **0** active arts, and **boost (`1.5×`)** notables matching active art tags/elements.
- **Impact:** Eliminates the root cause of **Live Y0 P0s (53 chars)** AND breakthrough **`LINT-B08` (31), `LINT-B19` (27), `LINT-B02` (17), `LINT-B03` (10 P0 + 21 P1), `LINT-B10` (16 P0 + 159 P1), `LINT-B14` (26 P1), and `LINT-B23` (25 P1)** — plus fixes Heroines `lieu_binh_lan`, `kim_ngoc_khe`, `ninh_da_dang`, `ly_hong_sa`, `yen_thinh_dang`, `lam_chieu_loan`, and `hua_van_cung`.

### Rank 5 (P1 — Medium Effort): Synergy- & Clash-Aware `_unlock_aux_on_breakthrough`
- **Files:** `src/gameplay/build/build_generator.gd:3332-3393`
- **Fix:**
  1. Extend `bad_aux` and `_pick_lineage_aux_id` with four deterministic checks:
     - **Stance check (`LINT-B12`):** Reject any aux whose unlocked abilities add a non-coexisting `StateDef` stance against existing slotted arts.
     - **Sequence-breaker check (`LINT-B17`):** If the bar contains `the-handle-points-east`, accept only `metal` aux; if `remnant-next-movement` (without `protect_counter`), reject `[song]` aux.
     - **`only_tag` check (`LINT-B01`):** If any active effect sets `only_tag`, reject aux whose abilities lack that tag.
     - **Root-gate check (`LINT-B07`):** Reject aux templates whose abilities have `requires.root_has` unsatisfied (`purity < 40`) unless `adapted_copy`.
  2. Prefer aux manuals whose element/tags overlap `c.main_tech` (instead of picking a random element from `c.linh_can.elements.keys()`), and allow authored cast builds to optionally set `aux_locked: true` (or skip forced `gen_*` aux bloat when an authored cast build already has `>= 4` active arts).
- **Impact:** Eliminates all **13** `+1` `LINT-B17` P0s, `LINT-B12` stance clashes, and random `gen_*` aux dilution.

### Rank 6 (P1 — Gear & Natal Integrity): Protect Signature Relics/Wards, Fix Natal Priority, & Address Stale Relic Tiers
- **Files:** `src/gameplay/build/build_generator.gd` (`pick_natal_target`, `_try_displace_for_equip`, `_baseline_refresh_on_breakthrough`)
- **Fix:**
  1. **`pick_natal_target` (`L2255-2325`):** Rank `unique == true` (weapons first, then other combat pieces) → `named != ""` (weapons first, then other combat pieces) → rolled weapons → other rolled combat pieces. Prevents vanilla rolled weapons from hijacking Heroine signature Natal slots (`yen_thinh_dang`, `ly_hong_sa`).
  2. **`_try_displace_for_equip` (`L3019-3075`):** Protect `named != ""` and ward/reserve pieces in `buckets[1]` (never `buckets[0]`), and pass `allow_protected_upgrade = false` for non-unique rolled `"breakthrough"` baseline artifacts so a random rolled piece can never displace a signature/unique/set/ward relic even when all slots are full.
  3. **Rolled Breakthrough Gear Alignment:** Match rolled artifact `element` to `main_tech` / strongest root element (`100%` if mono-element) and avoid rolling `thuan` (shield) if `Keen Edge` / `Hidden Moon` is active or `base:mao`/`base:cham` homographs (`LINT-B20`).
  4. **Stale Named Relic Tier Scaling (Design Proposal — check GDD `#13`/`#16`):** To close the remaining `-10% to -22%` KD/NA Elo gap for lower-realm Heroines & Tier-A/B cast who break through into higher realms, consider allowing Natal/signature named relics to **reforge/ascend tier (`tier = min(tier + 1, c.realm_index)`) on owner breakthrough** (using the player's own Artifact Refining `#16` upgrade mechanics, or via an optional authored `growth_plan.gear_by_realm` for Heroines/Tier-A).

### Rank 7 (P1 — Permanent Regression Gate): Author Optional `growth_plan` for Heroines + Add GdUnit4 Breakthrough Regression Test
- **Files:** `tests/integration/build/test_npc_breakthrough_growth_regression.gd` (new), optional `growth_plan` schema in `world_history.json` (`tree_targets_by_realm`, `aux_by_realm`, `canonical_dao`).
- **Permanent CI Gate:** Add a fast headless GdUnit4 test (runs in `<10s` using the `WorldBuilder` cast-only pattern) asserting on all `11` LK/TC Heroines + a deterministic Tier-A/B/C sample across `LK → TC → KD` and `TC → KD → NA`:
  1. `0` combat compile errors (`ta_thanh_loan` regression guard);
  2. `100%` `canonical_dao` preservation at Kết Đan (`28/28`);
  3. `0` displaced named/unique/ward relics;
  4. `0` unauthored keystone self-sabotage (`LINT-B01`/`B02`/`B03`) or phantom companion/heal/curse P0s (`LINT-B08`/`B19`);
  5. `0` authored `main_tech` overwrites breaking item/set art triggers (`LINT-B04`/`B06`).
