# Standardized Character Build Depth Levels (0–10) & `v3.1` Synergy-First Craft — Pass 3

> **Status:** Approved & Enforced (Pass 3 / `v3.1` Synergy-First Build Scoring System — Three-Layer Separation of Concerns)  
> **Single Source of Truth:** [`tools/design/world/assign_build_levels.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/assign_build_levels.py) & [`tools/design/world/lint_compiled_builds.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/lint_compiled_builds.py)  
> **Target Data:** [`assets/data/world_history.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/world_history.json) (`2,015` authored entries: `1,833` living people, `161` historical/dead figures, `21` spirit beasts)  
> **Scoring Spec & `n = 502` Proof:** [`design/builds/cast-reviews/v2/REDESIGNED-SCORING-CRITERIA.md`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/builds/cast-reviews/v2/REDESIGNED-SCORING-CRITERIA.md)  
> **Unit Test Gate:** [`tests/unit/tools/test_v3_build_scoring.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/tools/test_v3_build_scoring.py) (`10/10` PASS)  
> **Companion Spec:** [`design/world/character-content-levels.md`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/character-content-levels.md) (Narrative & World Content Level `0..10`)

---

## 1. Overview & Pass 3 (`v3.1` Synergy-First) Architecture

Pass 3 replaces Pass 2's monolithic checklist with a **strict Three-Layer Separation of Concerns** ratified across the `n = 502` build-review corpus (`2,510` independent advisor reviews):

1. **Layer 1 — Decoupled Authoring Depth (`build_depth` / `build_level 0..10` — explicitly *NOT* Build Quality):**
   - Stored as the backward-compatible integer field `build_level` immediately after `content_level` in `assets/data/world_history.json`.
   - Measures **authoring completeness** (hand-authored `thien_phu`, Đạo Đồ route, Named Artifacts, active/unlocked Way, build thesis, encounter breadth, Combat Formation Diagram) via inspectable cumulative `[x] / [ ]` gates.
   - **Retires all legacy bloat gates** (`lv5_multi_tech`, `lv6_tag_baseline`, `lv7_mechanic_kit`, `lv8_deep_dao_do` Keystone quota, `lv8_mechanic_depth`, `lv9_interactive_loop`) so lean single-canon specialists (`cung_mac_suong`, `bao_te_hai`, `luc_thuong_lam`) and `0`-Keystone jewels (`yen_boi_ngoc`) are never trapped in `BL 4` or forced to bloat their bar.
2. **Layer 2 — Synergy-First Mechanical Craft (`v3_craft_score 0.0–10.0`) & Player Mimicability (`v3_mimic_tier`):**
   - **Synergy is the #1 weight (`4.0 / 10`)**, above **Viability (`2.5 / 10`)**, **Loop Integrity (`2.0 / 10`)**, and **Readability/Clarity (`1.5 / 10`)**:
     $$\text{Craft}_{\text{raw}} = S_{\text{syn}}\,[0..4.0] + S_{\text{elo}}\,[0..2.5] + S_{\text{loop}}\,[0..2.0] + S_{\text{ux}}\,[0..1.5] - \min(1.20,\, 0.30 \cdot N_{\text{P1}})$$
   - **`S_syn` (`0.0–4.0`):** Alignment & smooth dead-mod SNR (`0.0–1.5`, permanently retiring Pass 2's `coherence < 65%` cliff) + **True Engine Synergy (`A → B → C`) Causal Link Detector (`0.0–2.5`)**, verifying actual DSL setup→payoff chains (intra-canon vs. cross-scripture), live non-dead cross-layer bridges (Set Bonuses, Named Uniques, Keystones, Spirit Beasts, Tech Passive Effects), and feedback loops (Qi/HP economy, echo/recast combos, coexisting stances, reactive defense-to-offense). Plain single-scripture stat-sticks (`0` cross-scripture chains and `0` live cross-layer bridges) are capped at `1.15 / 2.50` so generic clones cannot masquerade as `apex` engines.
   - **`S_elo` (`0.0–2.5`):** Stage-normalized `(realm, stage)` viability floor (`eff_elo_pct = max(realm_elo_pct, stage_elo_pct)`), saturating at `92%` so overtuned cheese gains zero advantage over honest S-tiers, plus tiny-realm global Top-5 protection (`max(eff_elo_pct, 0.85)` for `global_rank <= 5`, protecting Hóa Thần `N = 3`) and `ARTISAN` `+0.35` allowance.
   - **`S_loop` (`0.0–2.0`) & `S_ux` (`0.0–1.5`):** Goldilocks `3–7` art sweet spot + `2`-art closed-loop exception (`chuc_du_am`), active rule word budget (`<= 450w` / `451–650w`), Keystone clarity (`<= 1`), and multi-Keystone dilution guard.
   - **Normalized 3-Bar Compendium Readout (`0.0–10.0` each):** `synergy_score`, `viability_score`, `clarity_score`.
   - **Hard P0 Caps (ALWAYS override raw Elo):** All 25 deterministic static rules (`LINT-B01..B25`) live in `lint_compiled_builds.py` with mandatory `fix_layer` (`BUILD_AUTHOR_BUG` vs. `ENGINE_SYSTEM_GAP`) and bilingual EN/VI Pre-Flight Warning JSON. Any `LINT-B22` stub caps `Craft <= 3.5`; any other P0 trap caps `Craft <= 4.8` and forces `v3_mimic_tier = "trap"`.
3. **Layer 3 — Stature/Role Badges & Internal Dev QA Axis 3 (`axis3_world_integrity 0.0–10.0`):**
   - Separates patch balance / world-stature outliers (`stature_badge`: `OVERTUNED`, `HOT`, `HONEST`, `UNDERSTATURED`, `UNDERPOWERED`; `role_tag`: `COMBAT`, `ARTISAN`, `PACIFIST`) and dev QA alerts (`dev_badges`: `CLONE_CLUSTER`, `ENGINE_SYSTEM_GAP`, `DORMANT_CLAUSE`, `POLARIZED`) from mechanical loop craft.

---

## 2. The Five Build Design Axes

| Axis ID | English | Vietnamese | What It Measures |
|---|---|---|---|
| `foundation` | **Foundation & Stats** | **Căn Cơ & Thiên Phú** | Linh Căn `root` (elements & variants), hand-authored 6-stat `thien_phu`, `archetype`, combat traits (`path`/`talent`/`fate_given`/`gained`), authored build thesis `note`, `player_buildable` catalog compliance |
| `techniques` | **Technique & Combat Kit** | **Công Pháp & Chiêu Thức** | `main` + `aux` techniques (`items_cong_phap.json`), active non-vanilla combat arts, `mechanic_arts_count`, `combat_roles_count`, `distinct_mechanics_count`, `art_effects_count`, `only_tag` survival, `active_rule_words`, calling/craft `skills` |
| `gear` | **Gear & Artifact Synergy** | **Pháp Bảo & Bộ Trang Bị** | Gear slots, `items_named.json` artifacts, `holder`-bound items, custom item mechanics (`effects`/`arts`/`wards`/`reserve_arts`), active/complete Artifact Sets (`items_sets.json`), `synergy_links`, `synergy_score`, `scoped_mods_dead`, `focal_tag`/`focal_layers`, `enabler_layers` |
| `dao` | **Đạo Đồ & The Way** | **Đạo Đồ & Đại Đạo** | `tree.start`, `tree.targets`, Keystones (`keystone_tradeoffs_count` with `closes`) & Notables (`dao_do_map.json`, incl. `craft_notables_count`), `canonical_dao`, `ways_unlocked`, `scripted_dao` (`dao.json`) |
| `tactics` | **Tactical Formation & Companions** | **Trận Đồ & Linh Thú** | Stage-normalized combat viability (`stage_elo_pct`, `elo_vs_stage_median`, `eff_elo_pct`, `viable_floor_ok`, `viable_strong_ok`, `global_rank`), `LINT-B01..B25` pre-flight traps, hand-authored Combat Formation Diagram (`cast_builds.diagram`), authored Spirit Beast companions (`people.beasts` / `beasts[*].combat`), `held_gear`, `perks` |

---

## 3. Data Sources & Engine Integration (11 Sources)

`tools/design/world/lint_compiled_builds.py` and `tools/design/world/assign_build_levels.py` load **11 build, combat-engine, and telemetry sources** (plus `events_stories.json` / `cast_life_events.json` / `pack_heroines.json` for canonical Heroine tagging):

| # | Source Path | Live Records | Signals Extracted |
|---|---|---|---|
| 1 | `assets/data/world_history.json` | `1,833` `cast_builds`, `1,994` `people`, `21` `beasts`, `50` `sects` (`7` Great Sects) | `root`, `archetype`, `stage`, `thien_phu`, `main`, `aux`, `gear`, `held_gear`, `tree`, `skills`, `canonical_dao`, `dao_facet`, `ways_unlocked`, `scripted_dao`, `diagram`, `perks`, `note`, combat `traits`, owned `beasts`, beast `combat` |
| 2 | `assets/data/items_cong_phap.json` | `269` templates | Technique `tier`, `layers`, unlocked `abilities`, scoped/unscoped `passives`, `effects`, player-buildability |
| 3 | `assets/data/items_named.json` | `666` named items | `grade`, `unique`, `holder == key`, `base`, `element`, scoped/unscoped `modifiers`, `effects`, `arts`, `wards`, `reserve_arts`, `stack_grant`, player-buildability |
| 4 | `assets/data/items_sets.json` | `166` sets (`67` 2-pc, `99` 3-pc) | Active `2+`-piece sets, complete sets, set bonus scoped `modifiers` & custom `effect` triggers |
| 5 | `assets/data/dao_do_map.json` | `8,051` nodes (`43` `keystone`, `1,759` `notable`) | Valid `tree.start`, `area`, scoped/unscoped `mods`, `effect`, Keystone `closes` tradeoffs, `craft_notables_count` |
| 6 | `assets/data/dao.json` | `301` Ways | Way ID validation for `canonical_dao`, `ways_unlocked`, `scripted_dao.way_id` |
| 7 | `assets/data/crafting_diagrams.json` | `50` formation diagrams | Validation for hand-authored `cast_builds.diagram` (`cast_builds.gd:236`) |
| 8 | `assets/data/cast_ratings.json` | `1,854` precomputed ratings | `elo`, `global_rank`, `realm_elo_pct`, `elo_vs_median`, `stage_elo_pct`, `elo_vs_stage_median`, `eff_elo_pct`, `viable_floor_ok`, `viable_strong_ok` |
| 9 | `assets/data/combat_library.json` | `634` arts, item combat records, `tech_effects`, weapon `bases` | Full art mechanic fields (`cooldown`, `c_art`, `c_heal`, `cost_share`, `soul_pct`, `effects`, `counters`, `empower`, `steps`, `states`, `statuses`, `debuff`, `buff`, `guards`, `convert`, `hp_cost`, `cleanse`, `bypass`, `charges`, `qi_restore`, `requires`, `rule`) |
| 10 | `assets/data/combat_engine.json` + `combat_effects.json` | `CHARACTER_MODS`, `ELEM_TYPE`, `STATUS`, DSL effect records | Exact engine scopes, DSL producer/consumer/trigger extraction for `A → B → C` synergy links, `art_tag_grant`, `stack_alias`, `only_tag` |
| 11 | `assets/data/traits.json` (+ optional `cast_sim_telemetry.json`) | Health & talent trait rows + optional `4A`/`4C` live sim sidecar | Trait stat penalties (e.g., `meridian_scar` `-4%` `art_speed_pct` for `LINT-B21` clock math) & optional live sim P0 escalations (`SIM_DORMANT_RULE`, `SIM_OOM_LOCK`, `LINT-B12`) |

---

## 4. Exact Cumulative Authoring Depth Gates (`build_depth 0–10`)

Each level requires **all previous levels** plus every gate listed below. Remember: **`build_depth` measures authoring completeness, NOT build quality** (use `v3_craft_score`, `synergy_score / viability_score / clarity_score`, and `v3_mimic_tier` for mechanical quality!).

### Level 0 — Unauthored Build (`Chưa biên soạn lối tu`)
- No authored `cast_build` (and not a Spirit Beast with an authored combat profile): all `3,167` procedural world-fill NPCs outside `world_history.json` plus all `161` historical/dead figures inside `world_history.json`.

### Level 1 — Skeleton Build (`Lối Tu Sơ Khai`)
- `lv1_build_skeleton` *(Foundation & Stats)*: Authored `cast_builds` entry (`root`, `archetype`, `main`, `gear >= 1`, valid `tree.start`) **OR** Spirit Beast (`root` + `combat.strikes`).

### Level 2 — Archetype-Fitted (`Lối Tu Định Hình`)
- `lv2_archetype_customization` *(Foundation & Stats)*: `>= 1` customization beyond bare skeleton (`aux >= 1`, `gear >= 2`, `skills >= 1`, `note_len > 0`, variant Linh Căn, or `combat_traits_count >= 2`) **OR** Spirit Beast `combat.power_share > 0`.

### Level 3 — Multi-Piece Kit (`Bộ Lối Tu Cơ Bản`)
- `lv3_multi_piece_kit` *(Technique & Combat Kit)*: `>= 2` customization layers (`aux`, `gear >= 2`, `skills`, `note >= 20`, variant root, named item, Đạo, tree targets, 6-stat `thien_phu`) **OR** Spirit Beast `strikes` + `combat.note` *(natural ceiling for Spirit Beasts)*.

### Level 4 — Stat & Tree Crafted (`Lối Tu Biên Soạn`)
- `lv4_thien_phu` *(Foundation & Stats)*: Hand-authored 6-stat `thien_phu` (`thien_phu_count == 6`).
- `lv4_tree_route` *(Đạo Đồ & The Way)*: Explicit Đạo Đồ target route (`tree_targets_count >= 3`).

### Level 5 — Authored Kit (`Bộ Chiêu Biên Soạn`)
- `lv5_build_focus` *(Foundation & Stats)*: `note_len >= 20` **OR** `skills_count >= 1` **OR** `has_any_dao`.
- `lv5_active_arts` *(Technique & Combat Kit)*: `unlocked_arts_count >= 2` *(Pass 2's `lv5_multi_tech` `aux >= 1` gate retired — lean single-canon specialists fully qualify!)*.

### Level 6 — Signature Identity (`Lối Tu Bản Sắc`)
- `lv6_signature_pillar` *(Gear & Artifact Synergy)*: `named_gear_count >= 1` **OR** `active_sets_count >= 1` **OR** `has_any_dao` **OR** `keystones_count >= 1` **OR** `beasts_owned_count >= 1` *(Pass 2's `lv6_tag_baseline` `coherence >= 65%` cliff retired!)*.

### Level 7 — Deep Custom Authoring (`Biên Soạn Chuyên Sâu`)
- `lv7_custom_authoring_layers` *(Gear & Artifact Synergy)*: `>= 2` deep custom authoring layers (`named_gear >= 2`, `active_sets >= 1`, `tree.targets >= 5`, `has_canonical_dao`, `note_len >= 40`, `wards + reserve_arts >= 1`, `beasts_owned >= 1`).

### Level 8 — Boss / Flagship Breadth (`Tầm Vóc Thủ Lĩnh / Tiêu Biểu`)
- `lv8_named_artifacts` *(Gear & Artifact Synergy)*: `named_gear_count >= 2` AND `custom_gear_mechanics_count >= 1`.
- `lv8_tree_depth` *(Đạo Đồ & The Way)*: `tree_targets_count >= 6` *(zero Keystone bloat quota!)*.
- `lv8_active_way` *(Đạo Đồ & The Way)*: `has_canonical_dao` AND (`ways_unlocked_count >= 1` **OR** `has_scripted_dao`).
- `lv8_build_thesis` *(Foundation & Stats)*: `note_len >= 40` chars.
- `lv8_boss_breadth` *(Tactical Formation & Companions)*: `(wards + reserve_arts) >= 1` **OR** `set_bonus_effects_count >= 1` **OR** `custom_item_features_count >= 2`.
- `lv8_player_buildable` *(Foundation & Stats)*: `player_buildable == True`.

### Level 9 — Full Armory & Lore Completeness (`Biên Soạn Trọn Vẹn`)
- `lv9_full_armory` *(Gear & Artifact Synergy)*: `named_gear_count >= 3` **OR** intentional partial-regalia (`named_gear_count >= 2` AND `active_sets_count >= 1` AND `holder_bound_count >= 2`).
- `lv9_unlocked_way` *(Đạo Đồ & The Way)*: `ways_unlocked_count >= 1`.
- `lv9_detailed_thesis` *(Foundation & Stats)*: `note_len >= 80` chars.
- `lv9_zero_p0_lints` *(Tactical Formation & Companions)*: `p0_count == 0` (`LINT-B01..B25`).

### Level 10 — Complete Masterwork Build (`Lối Tu Chí Tôn`)
- `lv10_authored_diagram` *(Tactical Formation & Companions)*: Hand-authored Combat Formation Diagram (`cast_builds.diagram` validated against `crafting_diagrams.json`, consumed by `cast_builds.gd:236`).

---

## 5. Live `2,015`-Cast Distribution (Pass 3 / `v3.1` Synergy-First)

Snapshot computed directly from `assets/data/world_history.json` (`2,015` cast entries) + `3,167` procedural world-start NPCs (`5,182` total world-start cultivators/beasts).

### 5.1 Decoupled Authoring Depth (`build_depth 0–10`) & Pass 2 → Pass 3 Delta

| Lv | Name (EN) | Name (VI) | Living | Dead | Beast | WH Total | % of WH | Pass 2 → Pass 3 Δ | Tier A | Tier B | Tier C | Other |
|---:|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **0** | Unauthored Build | Chưa biên soạn lối tu | 0 *(+3,167 proc)* | 161 | 0 | **161** *(3,328 world)* | 8.0% | `0` | 12 | 93 | 38 | 18 |
| **1** | Skeleton Build | Lối Tu Sơ Khai | 481 | 0 | 0 | **481** | 23.9% | `0` | 0 | 1 | 480 | 0 |
| **2** | Archetype-Fitted | Lối Tu Định Hình | 598 | 0 | 0 | **598** | 29.7% | `0` | 0 | 0 | 598 | 0 |
| **3** | Multi-Piece Kit | Bộ Lối Tu Cơ Bản | 252 | 0 | 21 | **273** | 13.5% | `0` | 0 | 0 | 252 | 21 |
| **4** | Stat & Tree Crafted | Lối Tu Biên Soạn | 42 | 0 | 0 | **42** | 2.1% | `-98` *(140 → 42)* | 1 | 41 | 0 | 0 |
| **5** | Authored Kit | Bộ Chiêu Biên Soạn | 130 | 0 | 0 | **130** | 6.5% | `+37` *(93 → 130)* | 0 | 130 | 0 | 0 |
| **6** | Signature Identity | Lối Tu Bản Sắc | 20 | 0 | 0 | **20** | 1.0% | `-69` *(89 → 20)* | 1 | 19 | 0 | 0 |
| **7** | Deep Custom Authoring | Biên Soạn Chuyên Sâu | 205 | 0 | 0 | **205** | 10.2% | `+63` *(142 → 205)* | 96 | 109 | 0 | 0 |
| **8** | Boss / Flagship Breadth | Tầm Vóc Thủ Lĩnh / Tiêu Biểu | 51 | 0 | 0 | **51** | 2.5% | `+23` *(28 → 51)* | 47 | 4 | 0 | 0 |
| **9** | Full Armory & Lore Completeness | Biên Soạn Trọn Vẹn | 54 | 0 | 0 | **54** | 2.7% | `+44` *(10 → 54)* | 52 | 2 | 0 | 0 |
| **10** | Complete Masterwork Build | Lối Tu Chí Tôn | 0 | 0 | 0 | **0** | 0.0% | `0` | 0 | 0 | 0 | 0 |
| **0–10** | **World History Total** | **Tổng World History** | **1,833** | **161** | **21** | **2,015** | **100.0%** | **Decoupled** | **209** | **399** | **1,368** | **39** |

### 5.2 `v3.1` Synergy-First Mimicability Tier (`v3_mimic_tier`, `2,015` WH Entries)

| Tier | EN Label | VI Label | Count | Share |
|---|---|---|---:|---:|
| **`apex`** | Apex Mimicable | Đỉnh Phong Đáng Học | **101** | 5.0% |
| **`high`** | High Mimicability | Rất Đáng Học | **451** | 22.4% |
| **`solid`** | Solid Mimicable | Ổn Định Đáng Học | **390** | 19.4% |
| **`partial`** | Partial / Under-Tuned | Khung Sơ Bộ | **287** | 14.2% |
| **`trap`** | Anti-Synergy / Trap | Cạm Bẫy / Lệch Khớp | **625** | 31.0% |
| **`unauthored`** | Unauthored | Chưa Biên Soạn | **161** | 8.0% |

### 5.3 Stature Badges & Role Tags (`1,833` Living Authored Cast)

| Stature Badge | Count | Share | Role Tag | Count | Share |
|---|---:|---:|---|---:|---:|
| **`HONEST`** | **1,030** | 56.2% | **`COMBAT`** | **1,809** | 98.7% |
| **`UNDERPOWERED`** | **473** | 25.8% | **`PACIFIST`** | **14** | 0.8% |
| **`HOT`** | **169** | 9.2% | **`ARTISAN`** | **10** | 0.5% |
| **`UNDERSTATURED`** | **89** | 4.9% | | | |
| **`OVERTUNED`** | **72** | 3.9% | | | |

### 5.4 Living Cast Breakdown by Realm (`build_depth` & `v3_mimic_tier`)

| Realm | Total | BL 1 | BL 2 | BL 3 | BL 4 | BL 5 | BL 6 | BL 7 | BL 8 | BL 9 | BL 10 | `apex` | `high` | `solid` | `partial` | `trap` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **Hóa Thần** (`hoa_than`) | `3` | 0 | 0 | 0 | 0 | 0 | 0 | 0 | **1** | **2** | 0 | **1** | **1** | 0 | 0 | **1** |
| **Nguyên Anh** (`nguyen_anh`) | `40` | 0 | 0 | 0 | 0 | 0 | 0 | **6** | **15** | **19** | 0 | **4** | **15** | **4** | **2** | **15** |
| **Kết Đan** (`ket_dan`) | `198` | 0 | 0 | 4 | 1 | 0 | 1 | **124** | **35** | **33** | 0 | **48** | **49** | **21** | **27** | **53** |
| **Trúc Cơ** (`truc_co`) | `656` | 49 | 187 | 192 | 38 | 114 | 17 | **59** | 0 | 0 | 0 | **47** | **212** | **145** | **100** | **152** |
| **Luyện Khí** (`luyen_khi`) | `936` | 432 | 411 | 56 | 3 | 16 | 2 | **16** | 0 | 0 | 0 | **1** | **174** | **220** | **137** | **404** |

*(Note: The `404` `trap` count in `luyen_khi` is predominantly `LINT-B22` single-art Tier C filler stubs (`374` total across the world), cleanly separated from handcrafted builds while flagging real `LINT-B01..B24` bugs in higher realms.)*

---

## 6. Top `v3.1` Apex Showcase, Flagship Leaders & Heroine Audit

### 6.1 Top 15 `v3.1` Synergy-First Apex Builds (`101` Total Across Living Cast)

| Character | Key | Realm | BL | CL | `v3.1 Craft` | 3-Bar (`Syn / Via / Clr`) | Arts | Badges (`Stature / Role`) | Causal Synergy Links (`cross / intra / bridges / loops`) |
|---|---|---|---:|---:|---:|---|---:|---|---|
| **Yến Bội Ngọc** | `yen_boi_ngoc` | `ket_dan s1` | `8` | `5` | **`10.00`** | `10.0 / 10.0 / 10.0` | `6` | `HOT / COMBAT` | `9 / 3 / 2 / 1` |
| **Lục Thương Lẫm** | `luc_thuong_lam` | `ket_dan s0` | `7` | `7` | **`10.00`** | `10.0 / 10.0 / 10.0` | `4` | `HOT / COMBAT` | `2 / 8 / 3 / 1` |
| **Bào Tế Hải** | `bao_te_hai` | `ket_dan s0` | `8` | `6` | **`10.00`** | `10.0 / 10.0 / 10.0` | `4` | `HONEST / COMBAT` | `4 / 9 / 2 / 3` |
| **Giả Hồi Xuân** | `gia_hoi_xuan` | `ket_dan s1` | `9` | `8` | **`9.93`** | `10.0 / 9.7 / 10.0` | `6` | `HONEST / COMBAT` | `5 / 8 / 3 / 1` |
| **Văn Hàn Đăng** | `van_han_dang` | `truc_co s2` | `7` | `6` | **`9.80`** | `10.0 / 9.2 / 10.0` | `7` | `HOT / COMBAT` | `6 / 0 / 2 / 2` |
| **Cung Mặc Sương** | `cung_mac_suong` | `truc_co s2` | `7` | `5` | **`9.76`** | `9.4 / 10.0 / 10.0` | `4` | `HOT / COMBAT` | `3 / 9 / 1 / 1` |
| **Đàm Thanh Giang** | `dam_thanh_giang` | `truc_co s2` | `7` | `7` | **`9.76`** | `9.4 / 10.0 / 10.0` | `3` | `HOT / ARTISAN` | `4 / 4 / 1 / 1` |
| **Ninh Trúc Thực** | `ninh_truc_thuc` | `ket_dan s1` | `9` | `7` | **`9.70`** | `10.0 / 10.0 / 9.1` | `6` | `HOT / COMBAT` | `9 / 9 / 3 / 1` |
| **Tào Mộ Tử** | `tao_mo_tu` | `truc_co s2` | `7` | `5` | **`9.70`** | `10.0 / 10.0 / 9.1` | `6` | `OVERTUNED / COMBAT` | `6 / 9 / 2 / 1` |
| **Hám Tàn Chung** | `ham_tan_chung` | `ket_dan s2` | `9` | `7` | **`9.70`** | `9.2 / 10.0 / 10.0` | `3` | `HOT / COMBAT` | `7 / 2 / 3 / 1` |
| **Dương Hảo Vũ** | `duong_hao_vu` | `ket_dan s1` | `9` | `6` | **`9.68`** | `9.8 / 9.1 / 10.0` | `3` | `HONEST / PACIFIST` | `6 / 1 / 5 / 0` |
| **Liễu Ngư Ca** | `lieu_ngu_ca` | `truc_co s0` | `7` | `6` | **`9.63`** | `9.4 / 9.5 / 10.0` | `5` | `HOT / COMBAT` | `9 / 5 / 1 / 1` |
| **Sở Hàn Y** | `so_han_y` | `truc_co s1` | `7` | `6` | **`9.62`** | `9.4 / 9.5 / 10.0` | `5` | `HOT / COMBAT` | `6 / 5 / 1 / 1` |
| **Hứa Vãn Quang** | `hua_van_quang` | `truc_co s2` | `7` | `6` | **`9.54`** | `8.8 / 10.0 / 10.0` | `6` | `OVERTUNED / COMBAT` | `4 / 9 / 1 / 1` |
| **Hứa Thải Điệp** | `hua_thai_diep` | `truc_co s2` | `7` | `6` | **`9.46`** | `8.7 / 10.0 / 10.0` | `6` | `HOT / COMBAT` | `11 / 3 / 1 / 1` |

### 6.2 Hóa Thần & Great Sect Masters (`10`) — Decoupled Depth vs. `v3.1` Craft

| Character | Key | Realm | Affiliation | CL | BL | `v3.1 Craft` (`Syn / Via / Clr`) | `v3_mimic_tier` | Stature | P0 / P1 Lints | Next Depth Gap |
|---|---|---|---|---:|---:|---|---|---|---|---|
| **Hàn Tử Ngưu** | `han_tu_nguu` | `hoa_than` | Hóa Thần | `9` | `9` | **`8.35`** (`8.7 / 9.3 / 7.3`) | **`apex`** | `HONEST` | Clean (`0 / 0`) | `lv10_authored_diagram` |
| **Thôi Khinh Hồng** | `thoi_khinh_hong` | `hoa_than` | Hóa Thần | `8` | `9` | **`7.97`** (`9.2 / 9.3 / 8.1`) | **`high`** | `HONEST` | `P1: B03, B10, B23` | `lv10_authored_diagram` |
| **Mạc Quy Khư** | `mac_quy_khu` | `hoa_than` | Hóa Thần | `9` | `8` | **`4.80`** (`9.8 / 10.0 / 1.3`) | **`trap`** | `HONEST` | **`P0: B03`** (`Ageless Pine` w/ 0 Wood) | `lv9_zero_p0_lints` |
| **Sở Ngọc Hồ** | `so_ngoc_ho` | `nguyen_anh` | Băng Tâm Các | `9` | `9` | **`9.11`** (`10.0 / 7.6 / 9.1`) | **`apex`** | `HONEST` | Clean (`0 / 0`) | `lv10_authored_diagram` |
| **Ngu Lam Sơn** | `ngu_lam_son` | `nguyen_anh` | Thúy Vi Tông | `7` | `9` | **`8.12`** (`8.5 / 8.5 / 9.1`) | **`apex`** | `HONEST` | `P1: B10, B23` | `lv10_authored_diagram` |
| **Hoa Triêu Dương** | `hoa_trieu_duong` | `nguyen_anh` | Phượng Minh Cung | `8` | `7` | **`8.15`** (`10.0 / 10.0 / 4.7`) | **`high`** | `HONEST` | Clean (`0 / 0`) | `lv8_tree_depth` |
| **Doãn Ngọc Hành** | `doan_ngoc_hanh` | `nguyen_anh` | Thiên Xu Tông | `8` | `9` | **`7.66`** (`10.0 / 7.6 / 5.0`) | **`high`** | `HONEST` | Clean (`0 / 0`) | `lv10_authored_diagram` |
| **Đàm Tùng Lại** | `dam_tung_lai` | `nguyen_anh` | Tùng Đào Cung | `8` | `9` | **`7.38`** (`10.0 / 7.7 / 5.0`) | **`high`** | `HONEST` | `P1: B23` | `lv10_authored_diagram` |
| **Tô Vãn Chiếu** | `to_van_chieu` | `nguyen_anh` | Lạc Hà Tông | `8` | `9` | **`6.10`** (`7.6 / 6.8 / 4.7`) | **`solid`** | `HONEST` | `P1: B10` | `lv10_authored_diagram` |
| **Mạnh Dạ Vũ** | `manh_da_vu` | `nguyen_anh` | Thính Vũ Lâu | `9` | `8` | **`4.80`** (`9.2 / 6.4 / 2.9`) | **`trap`** | `HONEST` | **`P0: B07`** (unsatisfied root gate), `P1: B10, B23` | `lv9_zero_p0_lints` |

### 6.3 All Canonical Heroines (`22`) — Decoupled Depth vs. `v3.1` Craft

| Heroine | Key | Realm | CL | BL | `v3.1 Craft` (`Syn / Via / Clr`) | `v3_mimic_tier` | Stature | P0 / P1 Lints |
|---|---|---|---:|---:|---|---|---|---|
| **Hứa Thải Điệp** | `hua_thai_diep` | `truc_co` | `6` | `7` | **`9.46`** (`8.7 / 10.0 / 10.0`) | **`apex`** | `HOT` | Clean (`0 / 0`) |
| **Hạ Triều Dao** | `ha_trieu_dao` | `ket_dan` | `7` | `7` | **`9.12`** (`8.9 / 9.7 / 9.0`) | **`apex`** | `HONEST` | Clean (`0 / 0`) |
| **Vương Kim Tri** | `vuong_kim_tri` | `luyen_khi` | `8` | `7` | **`8.29`** (`6.5 / 10.0 / 10.0`) | **`high`** | `HONEST` | `P1: B23` |
| **Kim Ngọc Khê** | `kim_ngoc_khe` | `truc_co` | `8` | `7` | **`7.98`** (`7.5 / 5.9 / 10.0`) | **`high`** | `HONEST` | Clean (`0 / 0`) |
| **Bạch Ngưng Lộ** | `bach_ngung_lo` | `luyen_khi` | `9` | `7` | **`7.63`** (`4.1 / 10.0 / 10.0`) | **`high`** | `HONEST` | Clean (`0 / 0`) |
| **Liễu Bình Lan** | `lieu_binh_lan` | `truc_co` | `6` | `7` | **`7.52`** (`5.8 / 9.2 / 10.0`) | **`high`** | `HOT` | `P1: B12, B23` |
| **Tần Tuyết Cầm** | `tan_tuyet_cam` | `ket_dan` | `8` | `7` | **`7.33`** (`8.1 / 5.4 / 7.9`) | **`high`** | `HONEST` | Clean (`0 / 0`) |
| **Đỗ Thanh Tiêu** | `do_thanh_tieu` | `luyen_khi` | `8` | `7` | **`7.27`** (`3.9 / 10.0 / 10.0`) | **`high`** | `HONEST` | `P1: B10` |
| **Triệu Xích Hà** | `trieu_xich_ha` | `luyen_khi` | `8` | `7` | **`7.24`** (`3.9 / 9.9 / 10.0`) | **`high`** | `HONEST` | `P1: B12` |
| **Hứa Thanh Đào** | `hua_thanh_dao` | `nguyen_anh` | `8` | `7` | **`6.82`** (`8.5 / 9.3 / 5.7`) | **`solid`** | `HONEST` | `P1: B03, B10, B23` |
| **Ninh Dạ Đăng** | `ninh_da_dang` | `luyen_khi` | `8` | `7` | **`6.70`** (`2.7 / 9.6 / 10.0`) | **`solid`** | `HONEST` | `P1: B10` |
| **Ngu Tịch Nguyệt** | `ngu_tich_nguyet` | `ket_dan` | `8` | `7` | **`6.20`** (`5.4 / 4.5 / 10.0`) | **`solid`** | `HONEST` | `P1: B12, B23` |
| **Lý Hồng Sa** | `ly_hong_sa` | `truc_co` | `6` | `7` | **`5.92`** (`1.1 / 9.0 / 10.0`) | **`solid`** | `HOT` | `P1: B10` |
| **Mạc Vân Thư** | `mac_van_thu` | `ket_dan` | `6` | `7` | **`5.66`** (`6.0 / 0.1 / 10.0`) | **`trap`** | `UNDERSTATURED` | Severe Elo collapse (`1%`), `P1: B10` |
| **Thẩm Chiếu Ảnh** | `tham_chieu_anh` | `truc_co` | `9` | `7` | **`4.80`** (`6.0 / 5.6 / 10.0`) | **`trap`** | `HONEST` | **`P0: B03`** |
| **Tô Cẩm Loan** | `to_cam_loan` | `ket_dan` | `9` | `7` | **`4.80`** (`9.4 / 5.2 / 4.7`) | **`trap`** | `HONEST` | **`P0: B17`** |
| **Lâm Thúy Uyển** | `lam_thuy_uyen` | `ket_dan` | `8` | `7` | **`4.80`** (`6.9 / 10.0 / 7.0`) | **`trap`** | `HOT` | **`P0: B08`**, `P1: B03, B10` |
| **Thẩm Tịch Vũ** | `tham_tich_vu` | `ket_dan` | `8` | `7` | **`4.80`** (`7.5 / 5.5 / 4.7`) | **`trap`** | `HONEST` | **`P0: B07`**, `P1: B23` |
| **Tiêu Lạc Anh** | `tieu_lac_anh` | `ket_dan` | `8` | `7` | **`4.80`** (`6.2 / 6.4 / 4.7`) | **`trap`** | `HONEST` | **`P0: B03`**, `P1: B10` |
| **Lăng Hồng Tiêu** | `lang_hong_tieu` | `nguyen_anh` | `7` | `7` | **`4.80`** (`2.3 / 6.0 / 10.0`) | **`trap`** | `HONEST` | **`P0: B03, B05, B10, B24`** |
| **Yến Thính Đăng** | `yen_thinh_dang` | `truc_co` | `6` | `7` | **`4.80`** (`5.1 / 3.6 / 10.0`) | **`trap`** | `UNDERSTATURED` | **`P0: B24`**, `P1: B10` |
| **Vệ Tinh Hàn** | `ve_tinh_han` | `nguyen_anh` | `8` | `7` | **`4.64`** (`8.5 / 0.9 / 3.7`) | **`trap`** | `UNDERSTATURED` | Severe Elo collapse (`2%`), `P1: B10` |

> **Actionable Pass 3 Heroine Insights:**
> 1. All `22/22` canonical Heroines now accurately sit at `BL 7` (Deep Custom Authoring) rather than being artificially penalized by Pass 2's art/coherence bloat gates, yet `0/22` equip Named Artifacts (`lv8_named_artifacts` remains the next depth step).
> 2. **`2` Heroines already hit `v3.1 apex` (`hua_thai_diep` `9.46`, `ha_trieu_dao` `9.12`)**, while **`9` Heroines are caught in `v3.1 trap`** with pinpoint `LINT-B03/B05/B07/B08/B10/B17/B24` or severe Elo collapse (`ve_tinh_han`, `mac_van_thu`) diagnostics ready for targeted repair.

---

## 7. Tooling, CI Gates & Exported Python API

```bash
# 1. Run standalone LINT-B01..B25 self-tests, full cast check, report, or Pre-Flight JSON export
python -I tools/design/world/lint_compiled_builds.py --selftest
python -I tools/design/world/lint_compiled_builds.py --check
python -I tools/design/world/lint_compiled_builds.py --report

# 2. Recompute and write decoupled build_level (0..10) into assets/data/world_history.json
python -I tools/design/world/assign_build_levels.py --write

# 3. Verify zero drift between computed build_depth and world_history.json (CI gate)
python -I tools/design/world/assign_build_levels.py --check

# 4. Print full Pass 3 / v3.1 distribution tables, Top Apex roster, and P0 trap diagnostics
python -I tools/design/world/assign_build_levels.py --report

# 5. Run the v3.1 unit & backtest regression test suite (10 tests)
python -I -m unittest discover -s tests/unit/tools -p test_v3_build_scoring.py -v
```

### Exported Python API (`tools/design/world/assign_build_levels.py`)
Self-contained module (zero circular imports, 100% backward-compatible with `export_characters.py` & `verify_site.py`):
- `BUILD_DESIGN_AXES`: tuple of the 5 Build Design Axes (`id`, `name_en`, `name_vi`).
- `BUILD_LEVEL_RUBRIC` / `BUILD_LEVEL_BY_NUM`: bilingual EN/VI rubric (`0..10`, labeled *Authoring Depth — NOT Build Quality*).
- `MIMIC_RATING_LABELS`: bilingual EN/VI labels for `"apex"`, `"high"`, `"solid"`, `"partial"`, `"trap"`, `"unauthored"`.
- `PROCEDURAL_WORLD_START_COUNT`: `3167`.
- `evaluate_build_checklist(metrics)` / `assign_build_level(metrics)`: decoupled cumulative `0..10` authoring depth evaluator.
- `compute_cast_build_metrics(repo_root)`: returns `dict[cast_key, metrics]` exporting all legacy fields PLUS full Pass 3 / `v3.1` Synergy-First telemetry:
  - **Decoupled Depth:** `build_level`, `build_depth`, `checklist`, `next_level_gaps`.
  - **Synergy-First Craft & 3-Bar Readout:** `v3_craft_score`, `synergy_score`, `viability_score`, `clarity_score`, `v3_score_breakdown`, `synergy_links`, `synergy_link_counts`, `v3_mimic_tier`, `mimic_rating` (synced to `v3_mimic_tier`), `synergy_summary` (EN) & `synergy_summary_vi` (VI).
  - **Stage-Normalized Viability:** `realm_elo_pct`, `elo_vs_median`, `stage_elo_pct`, `elo_vs_stage_median`, `eff_elo_pct`, `eff_vs_median`, `viable_floor_ok`, `viable_strong_ok`, `combat_proven`, `combat_strong`.
  - **Linter & Layer 3 Badges:** `preflight_warnings`, `p0_count`, `p1_count`, `badge_count`, `stature_badge`, `role_tag`, `dev_badges`, `axis3_world_integrity`.
